"""Synthesizes the hero's basic attack combo (2026-12-23). Pure numpy, no samples.

- hero_combo_swing.wav: a short hammer whoosh and a dull, light knock.
- hero_combo_slam.wav: a rising whoosh cut off by a deep ground thump, an iron
  clank and falling gravel.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_hero_combo.py [out_dir]
"""
import sys

import numpy as np

from synth_boss_chest import ring
from synth_hero_roll import swell
from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def swing(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.3 * SR)) / SR
    out = 0.8 * band(rng.standard_normal(len(t)), 500, 2600) * swell(t, 0.0, 0.14)
    return out + 0.55 * knock(t, 0.05, 240.0, 110.0, 0.035, rng)


def slam(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.75 * SR)) / SR
    noise = rng.standard_normal(len(t))
    out = 1.3 * knock(t, 0.02, 120.0, 40.0, 0.13, rng) + 0.16 * ring(t, 0.022, 540.0, 0.5)
    gravel = band(noise * (rng.random(len(t)) < 0.05), 900, 4500) * 3.0
    out += 0.4 * band(noise, 400, 1800) * swell(t, 0.0, 0.08)
    return out + 0.3 * gravel * np.exp(-np.clip(t - 0.05, 0.0, None) / 0.18) * (t > 0.05)


if __name__ == "__main__":
    generator = np.random.default_rng(20261223)
    finish(swing(generator), f"{OUT_DIR}/hero_combo_swing.wav")
    finish(slam(generator), f"{OUT_DIR}/hero_combo_slam.wav")
