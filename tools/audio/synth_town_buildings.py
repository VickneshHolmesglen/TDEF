"""Synthesizes the Sanctuary buildings' press sounds (2026-12-26). Pure numpy.

One short sound per building, town_building_<id>.wav:
castle (brass fanfare), seers_tower (chimes), armoury (rattling steel),
blacksmith (three anvil blows), training_hall (sword clash), menagerie
(chirps, wings and a small growl), keep (a stone block thudding home).
merchant (2026-12-28): a hand bell rung twice and a purse of coins shaken.
And two for the Trophy Court (2026-12-27): town_trophy_raised (a statue lands
on its plinth and rings) and town_trophy_woken (metal cracks and a beast roars).

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_town_buildings.py [out_dir]
"""
import sys

import numpy as np

from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
STEEL = [(1.0, 1.0), (2.32, 0.7), (4.25, 0.45), (6.63, 0.25), (9.38, 0.12)]


def timeline(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * SR)) / SR


def metal(t: np.ndarray, start: float, pitch: float, decay: float) -> np.ndarray:
    """Struck metal: inharmonic partials, the high ones dying first."""
    local = np.clip(t - start, 0.0, None)
    out = np.zeros_like(t)
    for ratio, amp in STEEL:
        if pitch * ratio < 0.45 * SR:
            out += amp * np.sin(2 * np.pi * pitch * ratio * local) * np.exp(-local * ratio ** 0.6 / decay)
    return out * (t >= start)


def hiss(t: np.ndarray, start: float, lo: float, hi: float, decay: float, rng: np.random.Generator) -> np.ndarray:
    local = np.clip(t - start, 0.0, None)
    return band(rng.standard_normal(t.size), lo, hi) * np.exp(-local / decay) * (t >= start)


def castle(rng: np.random.Generator) -> np.ndarray:
    t = timeline(1.5)
    out = np.zeros_like(t)
    notes = [(0.0, 0.13, 392.0), (0.14, 0.13, 392.0), (0.28, 0.16, 523.25), (0.45, 0.85, 659.25)]
    for start, length, pitch in notes:
        local = np.clip(t - start, 0.0, None)
        env = np.minimum(local / 0.025, 1.0) * np.clip((start + length + 0.12 - t) / 0.12, 0.0, 1.0) * (t >= start)
        for voice, level in ((1.0, 1.0), (0.75, 0.55)):
            vibrato = 0.012 * np.sin(2 * np.pi * 5.5 * local) * np.clip(local - 0.25, 0.0, 0.3) / 0.3
            phase = 2 * np.pi * pitch * voice * (local + vibrato / 25.0)
            # Brass opens up as it is blown harder: higher harmonics lag the swell.
            for n in range(1, 9):
                out += level * np.sin(n * phase) / n * env ** (1.0 + 0.35 * n)
    return out + 0.08 * band(rng.standard_normal(t.size), 500, 2500) * np.exp(-t / 0.05)


def seers_tower(rng: np.random.Generator) -> np.ndarray:
    t = timeline(1.5)
    out = np.zeros_like(t)
    for i, pitch in enumerate((784.0, 880.0, 1046.5, 1174.7, 1568.0, 2093.0)):
        local = np.clip(t - 0.065 * i, 0.0, None)
        on = t >= 0.065 * i
        for ratio, amp, decay in ((1.0, 1.0, 0.45), (2.01, 0.35, 0.25), (3.98, 0.15, 0.1)):
            out += amp * np.sin(2 * np.pi * pitch * ratio * local) * np.exp(-local / decay) * on * (0.6 + 0.1 * i)
    return out + 0.3 * hiss(t, 0.1, 5000, 11000, 0.35, rng)


def armoury(rng: np.random.Generator) -> np.ndarray:
    t = timeline(1.0)
    out = 0.8 * metal(t, 0.0, 1150.0, 0.35)
    for start in np.sort(rng.uniform(0.02, 0.38, 9)):
        out += metal(t, start, rng.uniform(1400, 3000), 0.06) * rng.uniform(0.25, 0.5)
    return out + 0.5 * knock(t, 0.0, 300, 150, 0.05, rng)


def blacksmith(rng: np.random.Generator) -> np.ndarray:
    # Blows 0.17 s apart, like the sparks (TownBuildingReaction.HAMMER_GAP_S).
    t = timeline(1.15)
    out = np.zeros_like(t)
    for i, level in enumerate((1.0, 0.8, 1.15)):
        start = 0.17 * i
        out += level * (0.8 * metal(t, start, 930.0 + 25.0 * i, 0.22) + 0.9 * knock(t, start, 240, 110, 0.05, rng))
        out += 0.35 * level * hiss(t, start, 3000, 9000, 0.05, rng)
    return out


def training_hall(rng: np.random.Generator) -> np.ndarray:
    t = timeline(1.0)
    swish = np.exp(-((t - 0.06) / 0.035) ** 2)
    out = 0.8 * band(rng.standard_normal(t.size), 900, 4000) * swish
    out += metal(t, 0.14, 1480.0, 0.3) + 0.8 * metal(t, 0.145, 1910.0, 0.25)
    out += 0.7 * hiss(t, 0.14, 2500, 9000, 0.06, rng) + 0.5 * hiss(t, 0.34, 300, 1500, 0.09, rng)
    return out


def menagerie(rng: np.random.Generator) -> np.ndarray:
    t = timeline(1.25)
    out = np.zeros_like(t)
    for start, pitch in ((0.0, 2600.0), (0.09, 3100.0), (0.2, 2800.0), (0.42, 3300.0)):
        local = np.clip((t - start) / 0.075, 0.0, 1.0)
        sweep = pitch * (1.0 + 0.35 * np.sin(np.pi * local))
        out += 0.45 * np.sin(2 * np.pi * np.cumsum(sweep) / SR) * np.sin(np.pi * local)
    for i in range(9):
        flap = np.exp(-((t - 0.05 - 0.062 * i) / 0.014) ** 2)
        out += 0.6 * band(rng.standard_normal(t.size), 350, 1800) * flap * 0.87 ** i
    # A small sleepy growl from inside.
    span = np.clip((t - 0.5) / 0.6, 0.0, 1.0)
    throat = 2 * np.pi * np.cumsum(105.0 - 30.0 * span) / SR
    growl = sum(np.sin(n * throat) / n ** 0.7 for n in range(1, 10))
    out += 0.3 * growl * np.sin(np.pi * span) * (0.65 + 0.35 * np.sin(2 * np.pi * 27.0 * t))
    return out


def keep(rng: np.random.Generator) -> np.ndarray:
    t = timeline(1.0)
    out = 1.3 * knock(t, 0.0, 170, 52, 0.16, rng) + 0.9 * hiss(t, 0.0, 150, 1200, 0.09, rng)
    for start in np.sort(rng.uniform(0.1, 0.6, 12)):
        out += 0.3 * knock(t, start, rng.uniform(350, 700), rng.uniform(180, 300), 0.02, rng) * np.exp(-start / 0.35)
    return out + 0.25 * hiss(t, 0.05, 1500, 5000, 0.25, rng)


def merchant(rng: np.random.Generator) -> np.ndarray:
    t = timeline(1.2)
    out = np.zeros_like(t)
    for start, level in ((0.0, 1.0), (0.17, 0.8), (0.3, 0.45)):
        out += level * (0.5 * metal(t, start, 1180.0, 0.3) + 0.3 * metal(t, start, 1770.0, 0.2))
    for start in np.sort(rng.uniform(0.42, 0.8, 9)):
        out += 0.28 * metal(t, start, rng.uniform(2600, 4200), 0.05)
    return out


def raised(rng: np.random.Generator) -> np.ndarray:
    t = timeline(1.4)
    out = 1.4 * knock(t, 0.0, 150, 42, 0.18, rng) + 0.7 * hiss(t, 0.0, 200, 1500, 0.08, rng)
    return out + 0.45 * metal(t, 0.01, 311.0, 0.7) + 0.2 * metal(t, 0.01, 415.0, 0.5)


def woken(rng: np.random.Generator) -> np.ndarray:
    t = timeline(1.3)
    out = 0.35 * metal(t, 0.0, 520.0, 0.12)
    for start in np.sort(rng.uniform(0.0, 0.22, 7)):  # the metal skin cracking
        out += 0.4 * knock(t, start, rng.uniform(900, 1800), rng.uniform(400, 700), 0.012, rng)
    # The roar: a rough throat rising, then falling away.
    span = np.clip((t - 0.12) / 0.85, 0.0, 1.0)
    pitch = 78.0 + 55.0 * np.sin(np.pi * span ** 0.6) + 5.0 * np.sin(2 * np.pi * 31.0 * t)
    throat = 2 * np.pi * np.cumsum(pitch) / SR
    roar = sum(np.sin(n * throat) / n ** 0.55 for n in range(1, 16))
    swell = np.sin(np.pi * span ** 0.7)
    out += 0.42 * roar * swell * (0.7 + 0.3 * np.sin(2 * np.pi * 24.0 * t))
    return out + 0.8 * band(rng.standard_normal(t.size), 300, 1800) * swell ** 2


if __name__ == "__main__":
    for index, build in enumerate((castle, seers_tower, armoury, blacksmith, training_hall, menagerie, keep)):
        finish(build(np.random.default_rng(20261226 + index)), f"{OUT_DIR}/town_building_{build.__name__}.wav")
    for index, build in enumerate((raised, woken)):
        finish(build(np.random.default_rng(20261234 + index)), f"{OUT_DIR}/town_trophy_{build.__name__}.wav")
    finish(merchant(np.random.default_rng(20261228)), f"{OUT_DIR}/town_building_merchant.wav")
