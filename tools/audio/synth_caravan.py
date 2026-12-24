"""Synthesizes the escort caravan sounds (2026-12-25). Pure numpy, no samples.

- caravan_struck.wav: a dull blow on planks with a short creak.
- caravan_camped.wav: two harness bells and the wagon settling.
- caravan_lost.wav: a splintering crash, then planks and a wheel falling.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_caravan.py [out_dir]
"""
import sys

import numpy as np

from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def creak(t: np.ndarray, at: float, length: float, pitch: float) -> np.ndarray:
    """Wood under strain: a buzzing tone that slides up."""
    u = np.clip((t - at) / length, 0.0, 1.0)
    phase = 2 * np.pi * np.cumsum(pitch * (1.0 + 0.5 * u)) / SR
    return np.sign(np.sin(phase)) * np.sin(np.pi * u) ** 2


def bell(t: np.ndarray, at: float, freq: float) -> np.ndarray:
    u = np.maximum(t - at, 0.0)
    tone = sum(g * np.sin(2 * np.pi * freq * m * u) * np.exp(-u * d)
               for m, g, d in ((1.0, 1.0, 5.0), (2.76, 0.5, 9.0), (5.4, 0.25, 16.0)))
    return tone * (t >= at)


def struck(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.45 * SR)) / SR
    out = 1.4 * knock(t, 0.0, 240.0, 110.0, 0.06, rng)
    out += 0.6 * band(rng.standard_normal(len(t)), 500, 2600) * np.exp(-t / 0.018)
    return out + 0.35 * band(creak(t, 0.09, 0.22, 95.0), 250, 1600)


def camped(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.4 * SR)) / SR
    out = 0.5 * bell(t, 0.0, 1318.5) + 0.5 * bell(t, 0.17, 1760.0) + 0.3 * bell(t, 0.36, 1318.5)
    out += 0.5 * knock(t, 0.05, 150.0, 80.0, 0.07, rng)
    return out + 0.15 * band(creak(t, 0.12, 0.35, 70.0), 200, 1300)


def lost(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.7 * SR)) / SR
    out = 1.6 * knock(t, 0.0, 180.0, 50.0, 0.14, rng)
    out += 1.2 * band(rng.standard_normal(len(t)), 600, 4800) * np.exp(-t / 0.09)
    out += 0.5 * band(creak(t, 0.05, 0.4, 120.0), 250, 2200)
    for _ in range(16):  # planks
        out += rng.uniform(0.2, 0.5) * knock(t, 0.12 + 0.9 * rng.random() ** 1.5,
                                              rng.uniform(260, 720), 170.0, 0.035, rng)
    for k in range(6):  # a wheel coming to rest, faster and faster
        out += (0.5 - 0.06 * k) * knock(t, 1.0 + 0.32 * (1 - 0.72 ** k) / 0.5, 210.0, 150.0, 0.03, rng)
    return out


if __name__ == "__main__":
    generator = np.random.default_rng(20261225)
    finish(struck(generator), f"{OUT_DIR}/caravan_struck.wav")
    finish(camped(generator), f"{OUT_DIR}/caravan_camped.wav")
    finish(lost(generator), f"{OUT_DIR}/caravan_lost.wav")
