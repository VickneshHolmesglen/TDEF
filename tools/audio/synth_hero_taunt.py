"""Synthesizes the hero's Taunt (2026-12-24). Pure numpy, no samples.

- hero_taunted.wav: a rough, open-throated war cry over a clang on the shield.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_hero_taunt.py [out_dir]
"""
import sys

import numpy as np

from synth_boss_chest import ring
from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
LENGTH = 0.95


def taunted(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(LENGTH * SR)) / SR
    # Pitch leaps up into the shout, holds, then falls off.
    pitch = np.interp(t, [0.0, 0.09, 0.5, LENGTH], [115.0, 205.0, 190.0, 110.0])
    jitter = np.convolve(rng.standard_normal(len(t)), np.ones(300) / 300, mode="same")
    phase = np.cumsum(pitch * (1.0 + 0.5 * jitter)) / SR
    throat = 2.0 * (phase % 1.0) - 1.0
    throat *= 1.0 + 0.45 * np.sin(2 * np.pi * 47.0 * t)  # growl
    breath = rng.standard_normal(len(t))
    # Formants of an open "aah".
    voice = 1.0 * band(throat, 560, 860) + 0.7 * band(throat, 1020, 1380) + 0.25 * band(throat, 2300, 2900)
    voice += 0.12 * band(breath, 900, 3200)
    envelope = np.interp(t, [0.0, 0.05, 0.5, 0.85, LENGTH], [0.0, 1.0, 0.8, 0.0, 0.0])
    clang = 0.35 * knock(t, 0.0, 240.0, 110.0, 0.05, rng) + 0.1 * ring(t, 0.0, 932.0, 0.6)
    return voice * envelope + clang


if __name__ == "__main__":
    finish(taunted(np.random.default_rng(20261224)), f"{OUT_DIR}/hero_taunted.wav")
