"""Synthesizes the war totem sounds (2027-01-03). Pure numpy, no samples.

- war_totem_rose.wav: the ground tearing open under two low war horns.
- war_totem_broken.wav: the post splitting, and its spirit sighing away.

Usage (repo root): python tools/audio/synth_war_totems.py [out_dir]
"""
import numpy as np

from synth_event_gaps import BELL, OUT_DIR, clock, crumbs, glide, noise, ring
from synth_gates import horn_note
from synth_hero_roll import swell
from synth_supply_cache import finish, knock


def rose(rng):
    t = clock(2.2)
    shake = 0.6 + 0.4 * np.sin(2 * np.pi * 9 * t)
    out = 1.2 * noise(t, 45, 300, rng) * shake * swell(t, 0.0, 1.5) + crumbs(t, 0.1, 1.3, 22, 180, 600, rng)
    out += horn_note(t, 0.35, 1.5, 98.0) + 0.8 * horn_note(t, 0.35, 1.5, 146.8) + 0.6 * horn_note(t, 0.95, 1.0, 155.6)
    return out + 1.1 * knock(t, 1.4, 120.0, 45.0, 0.16, rng)


def broken(rng):
    t = clock(1.5)
    out = 1.3 * knock(t, 0.0, 300.0, 90.0, 0.07, rng) + noise(t, 500, 4000, rng) * np.exp(-t / 0.05)
    for at in (0.05, 0.1, 0.17):  # the grain tears
        out += 0.7 * knock(t, at, rng.uniform(350, 600), 180.0, 0.03, rng)
    out += crumbs(t, 0.1, 0.6, 16, 300, 900, rng) + 0.9 * knock(t, 0.28, 130.0, 50.0, 0.14, rng)
    out += 0.35 * glide(t, 620.0 * np.exp(-t / 1.1) + 12.0 * np.sin(2 * np.pi * 6 * t)) * swell(t, 0.12, 1.1)
    return out + 0.35 * sum(ring(t, 0.3 + 0.1 * k, p, 0.35, BELL) for k, p in enumerate([587.3, 880.0]))


if __name__ == "__main__":
    for index, (name, make) in enumerate({"war_totem_rose": rose, "war_totem_broken": broken}.items()):
        finish(make(np.random.default_rng(20270103 + index)), f"{OUT_DIR}/{name}.wav")
