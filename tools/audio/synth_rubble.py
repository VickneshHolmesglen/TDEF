"""Synthesizes the rubble pile sounds (2026-12-25). Pure numpy, no samples.

- rubble_struck.wav: a hammer cracking stone, chips skittering off.
- rubble_cleared.wav: the heap collapsing and settling with a low thud.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_rubble.py [out_dir]
"""
import sys

import numpy as np

from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def chip(rng: np.random.Generator, t: np.ndarray, start: float, pitch: float) -> np.ndarray:
    """One small stone clicking on another."""
    local = np.clip(t - start, 0.0, None)
    ring = np.sin(2 * np.pi * pitch * local) + 0.6 * np.sin(2 * np.pi * pitch * 1.83 * local)
    grit = band(rng.standard_normal(t.size), 1500, 6000)
    return (0.5 * ring + 0.6 * grit) * np.exp(-local / 0.014) * (t >= start)


def struck(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.55 * SR)) / SR
    out = knock(t, 0.0, 260, 120, 0.06, rng)
    out += band(rng.standard_normal(t.size), 700, 5000) * np.exp(-t / 0.03) * 1.1
    for start in rng.uniform(0.07, 0.4, 7):
        out += chip(rng, t, start, rng.uniform(900, 2200)) * rng.uniform(0.15, 0.35)
    return out


def cleared(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.5 * SR)) / SR
    slide = np.minimum(t / 0.05, 1.0) * np.exp(-t / 0.38)
    out = band(rng.standard_normal(t.size), 120, 1100) * 1.5 * slide
    out += band(rng.standard_normal(t.size), 2000, 6500) * 0.3 * slide
    for start in np.sort(rng.uniform(0.0, 1.05, 24)):
        out += knock(t, start, rng.uniform(180, 380), rng.uniform(80, 150), 0.05, rng) * 0.6 * np.exp(-start / 0.7)
        out += chip(rng, t, start, rng.uniform(700, 1800)) * 0.3
    return out + knock(t, 0.3, 110, 48, 0.2, rng) * 1.3


if __name__ == "__main__":
    generator = np.random.default_rng(20261228)
    finish(struck(generator), f"{OUT_DIR}/rubble_struck.wav")
    finish(cleared(generator), f"{OUT_DIR}/rubble_cleared.wav")
