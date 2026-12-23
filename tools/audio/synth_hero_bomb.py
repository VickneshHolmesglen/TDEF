"""Synthesizes the thrown bomb sounds (2026-12-24). Pure numpy, no samples.

- hero_bomb_thrown.wav: an arm whoosh and a spitting fuse.
- hero_bomb_exploded.wav: a chesty boom with a crackling, dirt-raining tail.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_hero_bomb.py [out_dir]
"""
import sys

import numpy as np

from synth_hero_roll import swell
from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def thrown(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.6 * SR)) / SR
    out = 1.0 * band(rng.standard_normal(len(t)), 400, 1900) * swell(t, 0.0, 0.2)
    fizz = band(rng.standard_normal(len(t)), 3500, 9000) * (0.5 + 0.5 * rng.random(len(t)))
    return out + 0.35 * fizz * np.clip(t / 0.05, 0.0, 1.0) * np.clip((0.58 - t) / 0.1, 0.0, 1.0)


def exploded(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.3 * SR)) / SR
    out = 1.6 * knock(t, 0.0, 120.0, 34.0, 0.24, rng)
    out += 1.3 * band(rng.standard_normal(len(t)), 60, 1400) * np.exp(-t / 0.16)
    out += 0.6 * band(rng.standard_normal(len(t)), 1500, 6000) * np.exp(-t / 0.05)
    for _ in range(18):  # clods raining down
        out += 0.16 * knock(t, 0.2 + 0.8 * rng.random() ** 1.3, rng.uniform(280, 800), 150.0, 0.025, rng)
    return out


if __name__ == "__main__":
    generator = np.random.default_rng(20261224)
    finish(thrown(generator), f"{OUT_DIR}/hero_bomb_thrown.wav")
    finish(exploded(generator), f"{OUT_DIR}/hero_bomb_exploded.wav")
