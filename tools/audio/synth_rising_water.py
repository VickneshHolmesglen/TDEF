"""Synthesizes the rising water sounds (2026-12-25). Pure numpy, no samples.

- flood_warned.wav: a swelling rush of water with gurgling.
- flood_risen.wav: a broad wave breaking over the banks.
- flood_receded.wav: water draining away with sinking gurgles.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_rising_water.py [out_dir]
"""
import sys

import numpy as np

from synth_lava_vents import bubble
from synth_supply_cache import SR, band, finish

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def rush(rng: np.random.Generator, t: np.ndarray) -> np.ndarray:
    """Running water: two noise bands that slowly wash in and out."""
    wash = 0.8 + 0.2 * np.sin(2 * np.pi * 1.7 * t + 1.5 * np.sin(2 * np.pi * 0.6 * t))
    low = band(rng.standard_normal(t.size), 180, 900)
    return (low * 1.4 + band(rng.standard_normal(t.size), 1200, 4200) * 0.45) * wash


def warned(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(2.8 * SR)) / SR
    out = rush(rng, t) * (0.1 + 0.9 * (t / t[-1]) ** 1.5)
    for start in rng.uniform(0.1, 2.5, 20):
        out += bubble(t, start, rng.uniform(220, 520), rng.uniform(0.05, 0.11)) * 0.4
    return out * np.minimum(1.0, (t[-1] - t) / 0.25)


def risen(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.9 * SR)) / SR
    wave = np.minimum(t / 0.28, 1.0) ** 2 * np.exp(-np.maximum(t - 0.28, 0.0) / 0.5)
    out = rush(rng, t) * 1.3 * wave
    out += band(rng.standard_normal(t.size), 50, 180) * 1.6 * wave
    out += band(rng.standard_normal(t.size), 4000, 9000) * 0.35 * wave ** 2
    return out * np.minimum(1.0, (t[-1] - t) / 0.2)


def receded(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.8 * SR)) / SR
    out = rush(rng, t) * np.minimum(t / 0.1, 1.0) * np.exp(-t / 0.6)
    for k, start in enumerate(np.linspace(0.2, 1.5, 9)):
        out += bubble(t, start, 420 - 32 * k, 0.12) * 0.45
    return out * np.minimum(1.0, (t[-1] - t) / 0.15)


if __name__ == "__main__":
    generator = np.random.default_rng(20261227)
    finish(warned(generator), f"{OUT_DIR}/flood_warned.wav")
    finish(risen(generator), f"{OUT_DIR}/flood_risen.wav")
    finish(receded(generator), f"{OUT_DIR}/flood_receded.wav")
