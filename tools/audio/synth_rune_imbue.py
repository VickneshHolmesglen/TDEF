"""Synthesizes the sound of a rune going into an item (2026-12-28). Pure numpy.

item_rune_imbued.wav follows the strike on the Forge's anvil (ForgeAnvil's
HIT_AT and SET_AT): a breath as the rune rises, steel on steel and breaking
stone at 0.45 s, the essence gathering, and a warm low chord as the mark lights
at 1.15 s.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_rune_imbue.py [out_dir]
"""
import sys

import numpy as np

from synth_supply_cache import band, finish, knock
from synth_town_buildings import hiss, metal, timeline

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
HIT_AT = 0.45
SET_AT = 1.15


def imbued(rng: np.random.Generator) -> np.ndarray:
    t = timeline(2.5)
    # The rune rises, then drops.
    rise = np.clip(t / HIT_AT, 0.0, 1.0)
    out = 0.35 * band(rng.standard_normal(t.size), 900, 4200) * rise ** 3 * (t < HIT_AT)
    # The blow: an anvil's thud and ring, and stone flying apart.
    out += 1.2 * knock(t, HIT_AT, 210, 64, 0.10, rng) + 0.62 * metal(t, HIT_AT, 392.0, 0.30)
    out += 0.7 * hiss(t, HIT_AT, 1200, 5200, 0.05, rng)
    for start in HIT_AT + np.sort(rng.uniform(0.03, 0.42, 9)):
        out += 0.16 * knock(t, start, rng.uniform(1300, 2600), rng.uniform(700, 1200), 0.012, rng)
    # The essence gathers: a tone climbing to the chord.
    span = np.clip((t - HIT_AT - 0.1) / (SET_AT - HIT_AT - 0.1), 0.0, 1.0)
    climb = 2 * np.pi * np.cumsum(196.0 * 2.0 ** span) / 44100
    out += 0.22 * (np.sin(climb) + 0.4 * np.sin(2.0 * climb)) * span ** 2 * (t < SET_AT)
    # The mark lights: G, D, G, B over a soft strike.
    out += 0.5 * knock(t, SET_AT, 150, 98, 0.12, rng)
    local = np.clip(t - SET_AT, 0.0, None)
    for pitch, level in ((196.0, 0.5), (293.66, 0.36), (392.0, 0.32), (493.88, 0.22)):
        for ratio, amp, decay in ((1.0, 1.0, 0.62), (2.0, 0.30, 0.34), (3.01, 0.12, 0.18)):
            out += level * amp * np.sin(2 * np.pi * pitch * ratio * local) * np.minimum(local / 0.012, 1.0) * np.exp(-local / decay)
    return out + 0.10 * hiss(t, SET_AT, 5000, 10000, 0.35, rng)


if __name__ == "__main__":
    finish(imbued(np.random.default_rng(20261228)), f"{OUT_DIR}/item_rune_imbued.wav")
