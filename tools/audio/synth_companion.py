"""Synthesizes the Menagerie companion's ability sound (2026-12-24). Pure
numpy, no samples: a small animal's rising yip into a short magical shimmer.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_companion.py [out_dir]
"""
import sys

import numpy as np

from synth_supply_cache import SR, band, finish

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def ability(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.65 * SR)) / SR
    k = np.clip(t / 0.13, 0.0, 1.0)
    phase = 2 * np.pi * np.cumsum(520 + 620 * np.sin(np.pi * 0.65 * k)) / SR
    env = np.sin(np.pi * k) ** 0.6 * (t < 0.13)
    out = 0.8 * (np.sin(phase) + 0.45 * np.sin(2 * phase) + 0.2 * np.sin(3 * phase)) * env
    out += 0.25 * band(rng.standard_normal(len(t)), 900, 3200) * env
    for i, freq in enumerate((1320, 1760, 2217)):  # shimmer, one bell after another
        local = np.clip(t - 0.11 - 0.05 * i, 0.0, None)
        out += 0.3 * np.sin(2 * np.pi * freq * local) * np.exp(-local / 0.14) * (local > 0)
    return out


if __name__ == "__main__":
    finish(ability(np.random.default_rng(20261224)), f"{OUT_DIR}/companion_ability_used.wav")
