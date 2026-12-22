"""Synthesizes the dodge roll sounds (2026-12-23). Pure numpy, no samples.

- hero_rolled.wav: a cloth whoosh, then a soft shoulder thud and a scuff of dirt.
- hero_dodged_blow.wav: a blade-like swish past the ear and a bright two-note chime.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_hero_roll.py [out_dir]
"""
import sys

import numpy as np

from synth_boss_chest import ring
from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def swell(t: np.ndarray, start: float, length: float) -> np.ndarray:
    return np.sin(np.pi * np.clip((t - start) / length, 0.0, 1.0)) ** 2


def rolled(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.5 * SR)) / SR
    noise = rng.standard_normal(len(t))
    out = 0.9 * band(noise, 350, 1600) * swell(t, 0.0, 0.22)
    out += 0.7 * knock(t, 0.17, 130.0, 60.0, 0.06, rng)
    return out + 0.45 * band(noise, 900, 3800) * swell(t, 0.24, 0.2)


def dodged(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.8 * SR)) / SR
    out = 1.1 * band(rng.standard_normal(len(t)), 2200, 7500) * swell(t, 0.0, 0.16)
    return out + 0.3 * ring(t, 0.07, 1174.66, 0.8) + 0.35 * ring(t, 0.15, 1760.0, 1.0)


if __name__ == "__main__":
    generator = np.random.default_rng(20261223)
    finish(rolled(generator), f"{OUT_DIR}/hero_rolled.wav")
    finish(dodged(generator), f"{OUT_DIR}/hero_dodged_blow.wav")
