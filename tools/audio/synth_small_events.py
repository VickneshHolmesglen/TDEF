"""Synthesizes footsteps, emotes and the small sounds that were still missing or borrowed
(2027-01-02). Pure numpy, no samples; building blocks from synth_event_gaps.py.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_small_events.py [out_dir]
"""
import sys

import numpy as np

from synth_event_gaps import BELL, GLASS, SIDE_IRON, clock, crumbs, glide, noise, notes, ring, shards
from synth_gates import horn_note
from synth_hero_roll import swell
from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"


def step(pitch: float):
    """A boot on earth: a soft heel, then the grit under the sole."""
    def make(rng):
        t = clock(0.2)
        out = 0.9 * knock(t, 0.0, pitch, 55.0, 0.03, rng) + 0.35 * noise(t, 400, 2600, rng) * np.exp(-t / 0.022)
        return out + 0.25 * noise(t, 900, 4200, rng) * swell(t, 0.05, 0.08)
    return make


def splash(pitch: float):
    def make(rng):
        t = clock(0.36)
        out = 0.9 * noise(t, 350, 3200, rng) * swell(t, 0.0, 0.2)
        for _ in range(5):
            at = 0.05 + 0.2 * rng.random()
            local = np.clip(t - at, 0.0, None)
            out += 0.3 * np.sin(2 * np.pi * (pitch * rng.uniform(0.8, 1.5) * (1 + 3.0 * local)) * local) * np.exp(-local / 0.02) * (t >= at)
        return out
    return make


def boss_step(rng):
    t = clock(0.8)
    return 1.5 * knock(t, 0.0, 95.0, 32.0, 0.17, rng) + 0.35 * noise(t, 60, 320, rng) * np.exp(-t / 0.2) + 0.5 * crumbs(t, 0.06, 0.5, 9, 220, 600, rng)


def voice(t, at, length, f0, f1, vowel, rng):
    """A short sung or spoken syllable: buzz through two formants."""
    u = np.clip((t - at) / length, 0.0, 1.0)
    pitch = f0 + (f1 - f0) * u + 2.0 * np.sin(2 * np.pi * 5.5 * t)
    phase = 2 * np.pi * np.cumsum(pitch) / SR
    buzz = sum(np.sin(k * phase) / k for k in range(1, 18)) + 0.15 * rng.standard_normal(len(t))
    low, high = vowel
    out = band(buzz, low * 0.8, low * 1.25) + 0.55 * band(buzz, high * 0.88, high * 1.14)
    return out * np.sin(np.pi * u) ** 0.6 * ((t >= at) & (t <= at + length))


AH, OH, EH, EE = (720, 1150), (480, 850), (530, 1750), (310, 2150)


def laugh(rng):
    t = clock(1.15)
    return sum((1.0 - 0.12 * k) * voice(t, 0.2 * k, 0.13, 190.0 - 9 * k, 150.0 - 8 * k, AH, rng) for k in range(5))


def hail(rng):
    t = clock(0.65)
    return voice(t, 0.0, 0.16, 150.0, 190.0, EH, rng) + 1.1 * voice(t, 0.19, 0.38, 210.0, 150.0, OH, rng)


def salute(rng):
    t = clock(0.5)
    out = 0.9 * knock(t, 0.0, 240.0, 110.0, 0.025, rng) + 1.1 * knock(t, 0.16, 260.0, 110.0, 0.03, rng)
    return out + 0.25 * ring(t, 0.17, 1650.0, 0.1, SIDE_IRON)


def dance(rng):
    """A clap and tambourine bar that fits the dance's two steps a second."""
    t = clock(1.5)
    out = np.zeros_like(t)
    for k, at in enumerate([0.0, 0.25, 0.5, 0.75, 1.0]):
        local = np.clip(t - at, 0.0, None) * (t >= at)
        out += (0.9 if k % 2 == 0 else 0.5) * noise(t, 900, 3000, rng) * np.exp(-local / 0.02) * (t >= at)
        out += 0.35 * shards(t, at, 0.06, 5, rng)
    return out + 0.45 * sum(ring(t, 0.25 * k, p, 0.1, BELL) for k, p in enumerate([587.3, 740.0, 880.0, 740.0, 587.3]))


def chat(syllables, base):
    """Villagers murmur in no known language."""
    def make(rng):
        t = clock(0.17 * len(syllables) + 0.2)
        out = np.zeros_like(t)
        for k, vowel in enumerate(syllables):
            lift = base * (1.0 + 0.12 * np.sin(1.7 * k + base))
            out += voice(t, 0.17 * k, 0.15, lift, lift * (1.18 if k == len(syllables) - 1 else 0.94), vowel, rng)
        return out
    return make


def coin(rng):
    t = clock(0.14)
    return ring(t, 0.0, 2350.0, 0.03, SIDE_IRON) + 0.3 * knock(t, 0.0, 900.0, 600.0, 0.006, rng)


def aura(rng):
    t = clock(0.9)
    hum = glide(t, 220.0 + 110.0 * np.clip(t / 0.5, 0, 1)) + 0.5 * glide(t, 330.0 + 165.0 * np.clip(t / 0.5, 0, 1))
    return hum * swell(t, 0.0, 0.8) + 0.12 * noise(t, 900, 3500, rng) * swell(t, 0.1, 0.6)


def level_up(rng):
    t = clock(1.9)
    out = horn_note(t, 0.0, 0.16, 392.0) + horn_note(t, 0.14, 0.16, 493.9) + 1.2 * horn_note(t, 0.28, 1.2, 587.3) + 0.8 * horn_note(t, 0.28, 1.2, 784.0)
    for k in range(7):
        out += 0.22 * ring(t, 0.3 + 0.07 * k, 1174.7 * 2 ** (k / 7.0), 0.35, BELL)
    return out


def ultimate(rng):
    """Power drawn in, then let go."""
    t = clock(2.0)
    rise = np.clip(t / 0.34, 0.0, 1.0)
    out = 0.7 * noise(t, 300, 3200, rng) * rise ** 2 * (t < 0.34) + 0.4 * glide(t, 110.0 + 500.0 * rise ** 2) * rise * (t < 0.34)
    after = np.clip(t - 0.34, 0.0, None)
    hit = (t >= 0.34)
    out += 1.7 * knock(t, 0.34, 120.0, 34.0, 0.3, rng) + 0.9 * noise(t, 90, 1400, rng) * np.exp(-after / 0.3) * hit
    return out + 0.35 * ring(t, 0.34, 196.0, 0.8, SIDE_IRON) + 0.4 * crumbs(t, 0.5, 1.0, 14, 200, 700, rng)


def dare_taken(rng):
    t = clock(0.9)
    return 1.1 * knock(t, 0.0, 170.0, 60.0, 0.09, rng) + 1.1 * knock(t, 0.2, 170.0, 60.0, 0.09, rng) + 0.9 * horn_note(t, 0.22, 0.55, 196.0)


def dare_won(rng):
    t = clock(1.5)
    out = horn_note(t, 0.0, 0.14, 392.0) + horn_note(t, 0.13, 0.14, 392.0) + 1.1 * horn_note(t, 0.26, 0.9, 587.3)
    return out + 0.35 * shards(t, 0.3, 0.7, 14, rng)


def stars_join(rng):
    t = clock(1.5)
    out = sum((0.8 - 0.06 * k) * ring(t, 0.13 * k, p, 0.45, GLASS) for k, p in enumerate([880.0, 1108.7, 1318.5, 1760.0]))
    return out + 0.3 * glide(t, np.full_like(t, 440.0)) * swell(t, 0.3, 1.1)


def stars_part(rng):
    t = clock(0.9)
    return sum((0.8 - 0.15 * k) * ring(t, 0.11 * k, p, 0.16, GLASS) for k, p in enumerate([1318.5, 1046.5, 784.0]))


def rune_found(rng):
    t = clock(1.7)
    out = sum(0.6 * ring(t, 0.09 * k, p, 0.5, BELL) for k, p in enumerate([523.3, 784.0, 1046.5, 1568.0]))
    return out + 0.35 * glide(t, np.full_like(t, 261.6)) * swell(t, 0.1, 1.3) + 0.2 * shards(t, 0.35, 0.8, 9, rng)


def cast_poison(rng):
    t = clock(0.9)
    out = 0.7 * noise(t, 250, 1400, rng) * swell(t, 0.0, 0.7)
    for _ in range(14):
        at = 0.7 * rng.random()
        local = np.clip(t - at, 0.0, None)
        out += 0.4 * np.sin(2 * np.pi * rng.uniform(180, 520) * (1 + 6 * local) * local) * np.exp(-local / 0.03) * (t >= at)
    return out


def cast_arcane(rng):
    t = clock(1.0)
    u = np.clip(t / 0.5, 0, 1)
    return 0.7 * glide(t, 330.0 + 330.0 * u ** 2) * swell(t, 0.0, 0.8) + 0.5 * ring(t, 0.3, 987.8, 0.3, GLASS) + 0.2 * noise(t, 1500, 6000, rng) * swell(t, 0.0, 0.6)


def cast_blessing(rng):
    t = clock(1.3)
    chord = sum(glide(t, np.full_like(t, p)) for p in (392.0, 493.9, 587.3)) / 3.0
    return chord * swell(t, 0.0, 1.1) + 0.5 * ring(t, 0.08, 1174.7, 0.45, BELL) + 0.3 * ring(t, 0.2, 1568.0, 0.4, BELL)


def dead_rise(rng):
    t = clock(1.3)
    moan = voice(t, 0.0, 1.1, 95.0, 70.0, OH, rng) + 0.7 * voice(t, 0.15, 1.0, 118.0, 84.0, OH, rng)
    return moan + 0.5 * crumbs(t, 0.1, 0.9, 18, 200, 700, rng)


def bond(rng):
    t = clock(0.9)
    beat = 1.1 * knock(t, 0.0, 90.0, 42.0, 0.09, rng) + 0.8 * knock(t, 0.2, 84.0, 40.0, 0.08, rng)
    return beat + 0.35 * glide(t, 420.0 - 200.0 * np.clip(t / 0.7, 0, 1)) * swell(t, 0.05, 0.7)


def road(rng):
    """Small stones laid one after another along the road."""
    t = clock(1.3)
    return sum(rng.uniform(0.5, 0.9) * knock(t, 0.1 * k, rng.uniform(380, 620), 200.0, 0.018, rng) for k in range(11))


def chest_rattle(rng):
    t = clock(0.6)
    return sum(rng.uniform(0.5, 1.0) * knock(t, at, rng.uniform(260, 360), 130.0, 0.025, rng) + 0.15 * ring(t, at, 2100.0, 0.05, SIDE_IRON)
               for at in (0.0, 0.07, 0.13, 0.24, 0.31, 0.42))


SOUNDS = {
    "hero_step_v1": step(150.0), "hero_step_v2": step(172.0), "hero_step_v3": step(136.0),
    "hero_step_wade_v1": splash(420.0), "hero_step_wade_v2": splash(520.0), "hero_step_wade_v3": splash(360.0),
    "monster_footstep_boss": boss_step,
    "hero_emoted_wave": hail, "hero_emoted_salute": salute, "hero_emoted_dance": dance, "hero_emoted_laugh": laugh,
    "villager_chat_v1": chat([EH, OH, AH], 165.0), "villager_chat_v2": chat([AH, EE, OH, EH], 225.0),
    "villager_chat_v3": chat([OH, AH], 140.0), "merchant_greeting": chat([AH, OH, EE, AH], 118.0),
    "gold_tick": coin, "tower_aura_pulse": aura, "hero_leveled_up": level_up, "hero_ultimate_activated": ultimate,
    "dare_taken": dare_taken, "dare_won": dare_won, "constellation_activated": stars_join,
    "constellation_deactivated": stars_part, "constellation_rune_discovered": rune_found,
    "hero_skill_activated_poison": cast_poison, "hero_skill_activated_arcane": cast_arcane,
    "hero_skill_activated_blessing": cast_blessing, "monster_feat_raise": dead_rise, "monster_feat_bond": bond,
    "campaign_road_laid": road, "boss_chest_rattled": chest_rattle,
    "dare_lost": notes([(0.0, 293.7), (0.14, 233.1)], 0.2, 0.7),
}

if __name__ == "__main__":
    for index, (name, make) in enumerate(SOUNDS.items()):
        finish(make(np.random.default_rng(20270200 + index)), f"{OUT_DIR}/{name}.wav")
