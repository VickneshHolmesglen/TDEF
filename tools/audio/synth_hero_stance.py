"""Synthesizes the hero's Longshot stance (2026-12-24). Pure numpy, no samples.

- hero_bolt_shot.wav: a string twang, a wooden clack and a thin whistle.
- hero_bolt_pierce.wav: a deeper twang with a kick and a long ringing whistle.
- hero_stance_changed.wav: two ratchet clicks and a leather creak.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_hero_stance.py [out_dir]
"""
import sys

import numpy as np

from synth_boss_chest import ring
from synth_hero_roll import swell
from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def twang(t: np.ndarray, freq: float, decay: float) -> np.ndarray:
    """A slack bowstring: harmonics that die faster the higher they are."""
    wobble = 1.0 + 0.03 * np.exp(-t / 0.03)
    phase = 2 * np.pi * np.cumsum(freq * wobble) / SR
    return sum(np.sin(n * phase) / n * np.exp(-t * n / decay) for n in range(1, 7))


def shot(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.32 * SR)) / SR
    whistle = band(rng.standard_normal(len(t)), 2200, 5200) * swell(t, 0.01, 0.16)
    return 0.6 * twang(t, 150.0, 0.09) + 0.8 * knock(t, 0.0, 420.0, 190.0, 0.03, rng) + 0.4 * whistle


def pierce(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.7 * SR)) / SR
    whistle = band(rng.standard_normal(len(t)), 1500, 4200) * swell(t, 0.01, 0.4)
    return (0.9 * twang(t, 92.0, 0.2) + 1.0 * knock(t, 0.0, 190.0, 60.0, 0.09, rng)
            + 0.5 * whistle + 0.1 * ring(t, 0.03, 880.0, 0.8))


def stance(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.3 * SR)) / SR
    creak = band(rng.standard_normal(len(t)) * (rng.random(len(t)) < 0.1), 300, 1500) * swell(t, 0.0, 0.16)
    return knock(t, 0.02, 900.0, 520.0, 0.012, rng) + 1.2 * knock(t, 0.12, 620.0, 300.0, 0.025, rng) + 1.2 * creak


if __name__ == "__main__":
    generator = np.random.default_rng(20261224)
    finish(shot(generator), f"{OUT_DIR}/hero_bolt_shot.wav")
    finish(pierce(generator), f"{OUT_DIR}/hero_bolt_pierce.wav")
    finish(stance(generator), f"{OUT_DIR}/hero_stance_changed.wav")
