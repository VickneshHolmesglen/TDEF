"""Synthesizes the tower repair sounds (2026-12-24). Pure numpy, no samples.

- tower_repair_blow.wav: a hammer on timber and iron.
- tower_repair_done.wav: the last blow, then a rising two-note ring.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_tower_repair.py [out_dir]
"""
import sys

import numpy as np

from synth_boss_chest import ring
from synth_supply_cache import SR, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def blow(length: float, rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(length * SR)) / SR
    return knock(t, 0.0, 520.0, 210.0, 0.035, rng) + 0.12 * ring(t, 0.0, 1480.0, 0.35)


def done(rng: np.random.Generator) -> np.ndarray:
    out = blow(0.9, rng)
    t = np.arange(len(out)) / SR
    return out + 0.22 * ring(t, 0.08, 784.0, 0.9) + 0.22 * ring(t, 0.2, 1175.0, 1.0)


if __name__ == "__main__":
    generator = np.random.default_rng(20261224)
    finish(blow(0.28, generator), f"{OUT_DIR}/tower_repair_blow.wav")
    finish(done(generator), f"{OUT_DIR}/tower_repair_done.wav")
