"""Synthesizes the boss Wrath sounds (2026-12-23). Pure numpy, no samples.

- boss_wrath_started.wav: rumble and grinding stone that swells, then dies away (short, so a
  Wrath broken early never leaves it droning on).
- boss_wrath_landed.wav: a huge ground slam with a rubble tail.
- boss_wrath_broken.wav: a bright crack and falling shards over a deep stagger.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_boss_wrath.py [out_dir]
"""
import sys

import numpy as np

from synth_boss_chest import ring
from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def started(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.7 * SR)) / SR
    swell = np.clip(t / 0.5, 0.05, 1.0) * np.clip((1.7 - t) / 0.9, 0.0, 1.0)
    throb = 0.65 + 0.35 * np.sin(2 * np.pi * (3.0 * t + 1.6 * t ** 2))
    rumble = 2.0 * band(rng.standard_normal(len(t)), 35, 140) * throb
    drone = 0.5 * np.sin(2 * np.pi * (48.0 * t + 7.0 * t ** 2))
    out = rumble + drone
    for _ in range(16):  # cracks in the ground
        start = 1.4 * rng.random()
        out += 0.6 * knock(t, start, rng.uniform(260, 520), 110.0, 0.03, rng)
    return out * swell


def landed(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.6 * SR)) / SR
    out = 1.6 * knock(t, 0.0, 95.0, 30.0, 0.3, rng) + 0.7 * knock(t, 0.02, 210.0, 60.0, 0.12, rng)
    out += 0.6 * band(rng.standard_normal(len(t)), 60, 900) * np.exp(-t / 0.35)
    for _ in range(16):
        out += 0.22 * knock(t, 0.15 + 0.9 * rng.random() ** 1.4, rng.uniform(300, 700), 150.0, 0.03, rng)
    return out


def broken(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.3 * SR)) / SR
    out = 0.9 * knock(t, 0.0, 700.0, 190.0, 0.06, rng) + 0.8 * knock(t, 0.12, 130.0, 48.0, 0.2, rng)
    out += 0.35 * ring(t, 0.0, 987.77, 1.6) + 0.3 * ring(t, 0.05, 1318.51, 1.8)
    for _ in range(12):
        out += 0.12 * ring(t, 0.05 + 0.6 * rng.random(), rng.uniform(1700, 3300), 0.6)
    return out


if __name__ == "__main__":
    generator = np.random.default_rng(20261223)
    finish(started(generator), f"{OUT_DIR}/boss_wrath_started.wav")
    finish(landed(generator), f"{OUT_DIR}/boss_wrath_landed.wav")
    finish(broken(generator), f"{OUT_DIR}/boss_wrath_broken.wav")
