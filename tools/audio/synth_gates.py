"""Synthesizes the two-gate mission sounds (2026-12-26). Pure numpy, no samples.

- gate_marked.wav: a war horn, two rising notes.
- gate_struck.wav: a ram-like blow on a heavy door, its iron rattling.
- gate_lost.wav: doors bursting, then masonry coming down.
- gate_failing.wav (2027-01-02): timber groaning, then an alarm bell struck three times.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_gates.py [out_dir]
"""
import sys

import numpy as np

from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def horn_note(t: np.ndarray, at: float, length: float, freq: float) -> np.ndarray:
    """A brassy tone: overtones open up with the swell, a slight scoop into pitch."""
    u = np.clip((t - at) / length, 0.0, 1.0)
    swell = np.sin(np.pi * u ** 0.6) ** 0.8 * ((t >= at) & (t <= at + length))
    pitch = freq * (1.0 - 0.05 * np.exp(-np.maximum(t - at, 0.0) / 0.05) + 0.004 * np.sin(2 * np.pi * 5.2 * t))
    phase = 2 * np.pi * np.cumsum(pitch) / SR
    return swell * sum(np.sin(k * phase) * swell ** (0.35 * k) / k ** 0.9 for k in range(1, 9))


def marked(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.9 * SR)) / SR
    out = horn_note(t, 0.0, 0.5, 146.8) + 1.15 * horn_note(t, 0.42, 1.3, 220.0)
    out += 0.04 * band(rng.standard_normal(len(t)), 400, 1500) * np.abs(out)
    return out


def struck(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(0.6 * SR)) / SR
    out = 1.6 * knock(t, 0.0, 120.0, 52.0, 0.11, rng) + 0.5 * knock(t, 0.012, 420.0, 200.0, 0.04, rng)
    for k in range(5):
        out += 0.16 * 0.7 ** k * knock(t, 0.06 + 0.045 * k, 1500.0 + 170.0 * (k % 2), 1100.0, 0.02, rng)
    return out


def lost(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(2.4 * SR)) / SR
    out = 1.7 * knock(t, 0.0, 130.0, 38.0, 0.2, rng)
    out += band(rng.standard_normal(len(t)), 500, 4200) * np.exp(-t / 0.1)
    out += 0.7 * band(rng.standard_normal(len(t)), 60, 420) * np.exp(-((t - 0.55) / 0.45) ** 2)
    for _ in range(26):
        at = 0.15 + 1.5 * rng.random() ** 1.3
        out += rng.uniform(0.25, 0.7) * np.exp(-at) * knock(t, at, rng.uniform(110, 420), 80.0, 0.06, rng)
    return out


def failing(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(2.6 * SR)) / SR
    # Timber under load: a rough, sagging creak.
    creak = np.exp(-((t - 0.22) / 0.16) ** 2)
    phase = 2 * np.pi * np.cumsum(95.0 - 45.0 * np.clip(t / 0.5, 0, 1) + 6.0 * np.sin(2 * np.pi * 11.0 * t)) / SR
    out = 0.5 * creak * sum(np.sin(k * phase) / k for k in range(1, 12))
    out += 0.25 * creak * band(rng.standard_normal(len(t)), 300, 1400)
    # The bell: a hum, a minor third and two sour partials on top.
    partials = ((0.5, 0.5, 0.9), (1.0, 1.0, 0.6), (1.19, 0.7, 0.5), (1.5, 0.35, 0.35), (2.02, 0.6, 0.3), (2.74, 0.3, 0.16))
    for at, level in ((0.45, 1.0), (0.87, 0.85), (1.29, 1.0)):
        local = np.clip(t - at, 0.0, None)
        ring = sum(a * np.sin(2 * np.pi * 392.0 * r * local) * np.exp(-local / d) for r, a, d in partials)
        out += 0.6 * level * ring * np.clip(local / 0.002, 0, 1) + 0.3 * level * knock(t, at, 900.0, 700.0, 0.02, rng)
    return out


if __name__ == "__main__":
    generator = np.random.default_rng(20261226)
    finish(marked(generator), f"{OUT_DIR}/gate_marked.wav")
    finish(struck(generator), f"{OUT_DIR}/gate_struck.wav")
    finish(lost(generator), f"{OUT_DIR}/gate_lost.wav")
    finish(failing(generator), f"{OUT_DIR}/gate_failing.wav")
