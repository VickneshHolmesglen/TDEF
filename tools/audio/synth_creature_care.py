"""Synthesizes the Menagerie care sounds (2026-12-28). Pure numpy, no samples:

- creature_fed.wav: silence while the treat flies over (0.45 s, CreatureCareView.FLIGHT_S), then three soft bites and a small swallow, 0.28 s apart like
  the bites in CreatureMotions.nibble().
- creature_petted_<species>.wav: the creature's own contented voice.
- creature_bond_rank_up.wav: a warm three-note rise after 0.5 s (CreatureCareView.RANK_UP_DELAY_S).

Usage (repo root): python tools/audio/synth_creature_care.py [out_dir]
"""
import sys

import numpy as np

from synth_supply_cache import SR, band, finish

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def times(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * SR)) / SR


def window(t: np.ndarray, start: float, length: float, power: float = 0.7) -> np.ndarray:
    k = np.clip((t - start) / length, 0.0, 1.0)
    return np.sin(np.pi * k) ** power * ((t >= start) & (t < start + length))


def voice(freq: np.ndarray, partials: tuple[float, ...]) -> np.ndarray:
    phase = 2 * np.pi * np.cumsum(freq) / SR
    return sum(a * np.sin((i + 1) * phase) for i, a in enumerate(partials))


def fed(rng: np.random.Generator) -> np.ndarray:
    t = times(1.6) - 0.45
    out = np.zeros_like(t)
    for i in range(3):
        start = 0.02 + 0.28 * i
        crunch = band(rng.standard_normal(len(t)), 700, 2600)
        grain = 0.5 + 0.5 * np.sin(2 * np.pi * 46 * (t - start))
        out += crunch * grain * np.exp(-np.clip(t - start, 0, None) / 0.045) * (t >= start)
    swallow = window(t, 0.88, 0.16)
    return out + 0.7 * voice(np.interp(t, [0.88, 1.04], [330, 150]), (1.0, 0.3)) * swallow


def purr(rng: np.random.Generator, seconds: float, low: float, rate: float, top: float) -> np.ndarray:
    t = times(seconds)
    pulse = np.clip(np.sin(2 * np.pi * rate * t), 0, None) ** 2
    body = voice(np.full_like(t, low), (1.0, 0.6, 0.35, 0.2))
    return (body + 0.5 * band(rng.standard_normal(len(t)), 150, top)) * pulse * window(t, 0, seconds, 0.5)


def hare(rng: np.random.Generator) -> np.ndarray:  # two tiny coos
    t = times(0.5)
    out = np.zeros_like(t)
    for start, f in ((0.0, 780.0), (0.2, 930.0)):
        k = np.clip((t - start) / 0.17, 0, 1)
        out += voice(f * (1 + 0.16 * np.sin(np.pi * k)), (1.0, 0.18)) * window(t, start, 0.17)
    return out


def toad(rng: np.random.Generator) -> np.ndarray:  # a slow happy croak
    return purr(rng, 0.7, 98.0, 24.0, 900.0)


def fox(rng: np.random.Generator) -> np.ndarray:  # a whimper rising into a yip
    t = times(0.48)
    f = np.interp(t, [0, 0.26, 0.3, 0.38, 0.48], [430, 560, 700, 980, 720])
    return voice(f, (1.0, 0.45, 0.2)) * (0.55 * window(t, 0, 0.28) + window(t, 0.29, 0.17))


def moth(rng: np.random.Generator) -> np.ndarray:  # a papery trill over a hum
    t = times(0.65)
    flap = np.clip(np.sin(2 * np.pi * 19 * t), 0, None)
    hum = voice(500 + 18 * np.sin(2 * np.pi * 19 * t), (1.0, 0.2))
    return (0.5 * hum + 0.7 * band(rng.standard_normal(len(t)), 1800, 4200) * flap) * window(t, 0, 0.65, 0.6)


def stag(rng: np.random.Generator) -> np.ndarray:  # a low breath and a soft bell
    t = times(0.95)
    breath = voice(np.interp(t, [0, 0.4, 0.6], [165, 215, 180]), (1.0, 0.5, 0.25)) * window(t, 0, 0.6)
    bell = np.clip(t - 0.28, 0, None)
    ring = sum(np.sin(2 * np.pi * f * bell) * np.exp(-bell / 0.2) for f in (880, 1320)) * (bell > 0)
    return breath + 0.22 * ring


def rank_up(rng: np.random.Generator) -> np.ndarray:
    t = times(1.8) - 0.5
    out = np.zeros_like(t)
    for i, f in enumerate((392.0, 523.25, 659.25)):
        local = np.clip(t - 0.14 * i, 0, None)
        tone = np.sin(2 * np.pi * f * local) + 0.3 * np.sin(4 * np.pi * f * local)
        out += tone * np.minimum(local / 0.012, 1.0) * np.exp(-local / 0.34)
    return out


if __name__ == "__main__":
    finish(fed(np.random.default_rng(1)), f"{OUT_DIR}/creature_fed.wav")
    voices = {"glimmer_hare": hare, "mossback_toad": toad, "duskfang_fox": fox, "emberwing_moth": moth, "aurora_stag": stag}
    for n, (species, make) in enumerate(voices.items()):
        finish(make(np.random.default_rng(10 + n)), f"{OUT_DIR}/creature_petted_{species}.wav")
    finish(rank_up(np.random.default_rng(2)), f"{OUT_DIR}/creature_bond_rank_up.wav")
