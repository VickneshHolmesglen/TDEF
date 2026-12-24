"""Synthesizes the lava vent sounds (2026-12-25). Pure numpy, no samples.

- lava_vents_warned.wav: a rising rumble with bubbling and escaping steam.
- lava_vents_erupted.wav: a deep burst, then a roaring gush and spatter.
- lava_vents_cooled.wav: a long dying sizzle with a few cracks.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_lava_vents.py [out_dir]
"""
import sys

import numpy as np

from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def bubble(t: np.ndarray, start: float, f0: float, length: float) -> np.ndarray:
    """A round blip whose pitch rises as the bubble breaks the surface."""
    u = np.clip((t - start) / length, 0.0, 1.0)
    phase = 2 * np.pi * f0 * np.cumsum(1.0 + 1.4 * u) / SR
    return np.sin(phase) * np.sin(np.pi * u) ** 2


def warned(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(2.3 * SR)) / SR
    rise = (t / t[-1]) ** 1.4
    noise = rng.standard_normal(t.size)
    out = band(noise, 35, 120) * 3.0 * rise
    out += band(rng.standard_normal(t.size), 2500, 7000) * 0.5 * rise ** 2
    for start in np.sort(rng.uniform(0.1, 2.0, 16)):
        out += bubble(t, start, rng.uniform(90, 240), rng.uniform(0.07, 0.14)) * (0.3 + 0.5 * start / 2.0)
    return out * np.minimum(1.0, (t[-1] - t) / 0.08)


def erupted(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.8 * SR)) / SR
    out = knock(t, 0.0, 95, 32, 0.28, rng) * 1.6
    gush = np.minimum(t / 0.05, 1.0) * np.exp(-t / 0.55)
    out += band(rng.standard_normal(t.size), 120, 900) * 1.7 * gush
    out += band(rng.standard_normal(t.size), 1500, 5000) * 0.5 * gush
    for start in rng.uniform(0.45, 1.4, 12):
        out += knock(t, start, rng.uniform(220, 420), 110, 0.03, rng) * 0.25
    return out * np.minimum(1.0, (t[-1] - t) / 0.1)


def cooled(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.3 * SR)) / SR
    flutter = 0.75 + 0.25 * np.sin(2 * np.pi * 17 * t + 2 * np.sin(2 * np.pi * 3 * t))
    out = band(rng.standard_normal(t.size), 3000, 9000) * flutter * np.minimum(t / 0.06, 1.0) * np.exp(-t / 0.4)
    for start in rng.uniform(0.15, 1.0, 5):
        out += knock(t, start, 900, 500, 0.012, rng) * 0.3
    return out * np.minimum(1.0, (t[-1] - t) / 0.1)


if __name__ == "__main__":
    generator = np.random.default_rng(20261226)
    finish(warned(generator), f"{OUT_DIR}/lava_vents_warned.wav")
    finish(erupted(generator), f"{OUT_DIR}/lava_vents_erupted.wav")
    finish(cooled(generator), f"{OUT_DIR}/lava_vents_cooled.wav")
