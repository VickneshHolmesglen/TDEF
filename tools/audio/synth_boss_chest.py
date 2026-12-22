"""Synthesizes the boss loot chest sounds (2026-12-23).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples; uses
synth_supply_cache.py's helpers so the two chests sound related:

- boss_chest_landed.wav: a heavy wooden slam with an iron clank and a bounce.
- boss_chest_opened.wav: a latch crack and deep lid knock, then a rising major
  chord of bells over a coin spill and a sparkle tail.

Output: 44.1 kHz mono 16-bit wav, peak -4 dBFS, loud-part RMS -18 dBFS.

Usage (repo root): python tools/audio/synth_boss_chest.py [out_dir]
"""
import sys

import numpy as np

from synth_supply_cache import COIN_PARTIALS, SR, band, finish, knock

SEED = 20261223
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def ring(t: np.ndarray, start: float, freq: float, scale: float = 1.0) -> np.ndarray:
    """A struck piece of metal at `start`; `scale` stretches its decay."""
    local = np.clip(t - start, 0.0, None)
    return sum(a * np.sin(2 * np.pi * freq * ratio * local) * np.exp(-local / (decay * scale))
               for ratio, a, decay in COIN_PARTIALS) * (t >= start)


def landed(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.8 * SR)) / SR
    out = 1.2 * knock(t, 0.0, 130.0, 42.0, 0.14, rng)
    out += 0.22 * ring(t, 0.004, 620.0, 0.6) + 0.12 * ring(t, 0.004, 930.0, 0.5)
    out += 0.45 * knock(t, 0.17, 170.0, 65.0, 0.07, rng) + 0.08 * ring(t, 0.172, 700.0, 0.4)
    return out + 0.18 * band(rng.standard_normal(len(t)), 500, 3000) * np.exp(-t / 0.16)


def opened(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(2.0 * SR)) / SR
    out = 0.9 * knock(t, 0.0, 420.0, 160.0, 0.05, rng) + 0.8 * knock(t, 0.05, 180.0, 70.0, 0.12, rng)
    # Rising bells: D major with the octave and tenth on top.
    for i, freq in enumerate((587.33, 739.99, 880.0, 1174.66, 1479.98)):
        out += 0.34 * ring(t, 0.08 + 0.075 * i, freq, 3.2 if i < 3 else 4.0)
    # Coins spilling, thinning out.
    for _ in range(18):
        start = 0.12 + 0.8 * rng.random() ** 1.6
        out += (0.2 - 0.12 * start) * ring(t, start, rng.uniform(1900, 3400), 0.8)
    sparkle = band(rng.standard_normal(len(t)) * (rng.random(len(t)) < 0.02), 5000, 10000) * 3.0
    return out + 0.12 * sparkle * np.exp(-np.clip(t - 0.4, 0.0, None) / 0.45) * (t > 0.1)


if __name__ == "__main__":
    generator = np.random.default_rng(SEED)
    finish(landed(generator), f"{OUT_DIR}/boss_chest_landed.wav")
    finish(opened(generator), f"{OUT_DIR}/boss_chest_opened.wav")
