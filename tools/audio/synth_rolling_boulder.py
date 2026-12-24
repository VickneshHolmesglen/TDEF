"""Synthesizes the rolling boulder sounds (2026-12-25). Pure numpy, no samples.

- boulder_announced.wav: a growing rumble with pebbles skittering down.
- boulder_released.wav: a heavy landing, then stone grinding away in bumps.
- boulder_ended.wav: a crack and rubble settling.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_rolling_boulder.py [out_dir]
"""
import sys

import numpy as np

from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def announced(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(2.3 * SR)) / SR
    swell = np.clip(t / 1.8, 0.0, 1.0) ** 1.5 * np.clip((2.3 - t) / 0.4, 0.0, 1.0)
    out = 1.6 * band(rng.standard_normal(len(t)), 35, 190) * swell
    for _ in range(22):  # pebbles, thicker toward the end
        at = 2.1 * rng.random() ** 0.6
        out += rng.uniform(0.1, 0.3) * knock(t, at, rng.uniform(700, 1900), 500.0, 0.014, rng)
    return out


def released(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.9 * SR)) / SR
    out = 1.7 * knock(t, 0.0, 105.0, 38.0, 0.2, rng)
    out += 0.9 * band(rng.standard_normal(len(t)), 80, 1100) * np.exp(-t / 0.12)
    grind = band(rng.standard_normal(len(t)), 50, 520) * (0.55 + 0.45 * np.sin(2 * np.pi * 5.5 * t))
    out += 1.0 * grind * np.clip(t / 0.15, 0.0, 1.0) * np.clip((1.9 - t) / 0.8, 0.0, 1.0)
    for k in range(7):  # bumps over the ground
        out += (0.7 - 0.06 * k) * knock(t, 0.24 + 0.21 * k, rng.uniform(85, 125), 48.0, 0.07, rng)
    return out


def ended(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.3 * SR)) / SR
    out = 1.5 * knock(t, 0.0, 170.0, 55.0, 0.12, rng)
    out += 1.1 * band(rng.standard_normal(len(t)), 700, 4200) * np.exp(-t / 0.045)
    for _ in range(24):
        out += rng.uniform(0.12, 0.34) * knock(t, 0.05 + 0.95 * rng.random() ** 1.7,
                                               rng.uniform(260, 1100), 160.0, 0.022, rng)
    return out


if __name__ == "__main__":
    generator = np.random.default_rng(20261225)
    finish(announced(generator), f"{OUT_DIR}/boulder_announced.wav")
    finish(released(generator), f"{OUT_DIR}/boulder_released.wav")
    finish(ended(generator), f"{OUT_DIR}/boulder_ended.wav")
