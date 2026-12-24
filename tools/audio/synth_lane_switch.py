"""Synthesizes the lane switch sound (2026-12-25). Pure numpy, no samples.

lane_switched.wav: a wooden lever clacks over, a chain runs, the barrier thuds down.
Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_lane_switch.py [out_dir]
"""
import sys

import numpy as np

from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def switched(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.95 * SR)) / SR
    out = knock(t, 0.0, 520, 300, 0.04, rng) + knock(t, 0.07, 430, 240, 0.05, rng) * 0.8
    for start in np.arange(0.13, 0.42, 0.036):
        local = np.clip(t - start, 0.0, None)
        pitch = rng.uniform(2300, 3100)
        link = np.sin(2 * np.pi * pitch * local) + 0.5 * np.sin(2 * np.pi * pitch * 2.41 * local)
        out += 0.16 * link * np.exp(-local / 0.018) * (t >= start)
    out += knock(t, 0.45, 190, 70, 0.13, rng) * 1.5
    dust = np.clip(t - 0.45, 0.0, None)
    out += 0.5 * band(rng.standard_normal(t.size), 250, 1800) * np.exp(-dust / 0.1) * (t >= 0.45)
    return out


if __name__ == "__main__":
    finish(switched(np.random.default_rng(20261229)), f"{OUT_DIR}/lane_switched.wav")
