"""Synthesizes the sounds of events that were silent (2027-01-02). Pure numpy, no samples.

Monster moves (monster_feat_*): dive, surface, charge, charge_boss, crystal, split,
tremor, swoop, blow_broken; also monster_blinked, monster_ward_broken, monster_finished.
Hero and towers: hero_skill_landed (plain, _fire, _ice), tower_moth_hatched.
Mission: final_kill_slowed, mission_star_landed_1..3, objective_met, objective_lost,
endless_record_broken, boon_picked. Book: page_turned.

Output: 44.1 kHz mono 16-bit wav, levelled by synth_supply_cache.finish.

Usage (repo root): python tools/audio/synth_event_gaps.py [out_dir]
"""
import sys

import numpy as np

from synth_gates import horn_note
from synth_hero_roll import swell
from synth_supply_cache import SR, band, finish, knock

OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
BELL = [(1.0, 1.0), (2.0, 0.45), (3.01, 0.22), (4.2, 0.1)]
GLASS = [(1.0, 1.0), (2.32, 0.6), (4.25, 0.35), (6.63, 0.2)]
SIDE_IRON = [(1.0, 1.0), (1.52, 0.8), (2.41, 0.6), (3.77, 0.4), (5.2, 0.25)]


def clock(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * SR)) / SR


def ring(t: np.ndarray, at: float, pitch: float, decay: float, partials: list) -> np.ndarray:
    """A struck tone whose high partials die first."""
    local = np.clip(t - at, 0.0, None)
    out = np.zeros_like(t)
    for ratio, amp in partials:
        if pitch * ratio < 0.4 * SR:
            out += amp * np.sin(2 * np.pi * pitch * ratio * local) * np.exp(-local * ratio ** 0.7 / decay)
    return out * np.clip(local / 0.002, 0.0, 1.0)


def noise(t: np.ndarray, lo: float, hi: float, rng: np.random.Generator) -> np.ndarray:
    return band(rng.standard_normal(len(t)), lo, hi)


def glide(t: np.ndarray, pitch: np.ndarray) -> np.ndarray:
    return np.sin(2 * np.pi * np.cumsum(pitch) / SR)


def crumbs(t: np.ndarray, start: float, span: float, count: int, lo: float, hi: float,
           rng: np.random.Generator) -> np.ndarray:
    """Clods or stones falling, thinning out."""
    out = np.zeros_like(t)
    for _ in range(count):
        out += rng.uniform(0.1, 0.3) * knock(t, start + span * rng.random() ** 1.5, rng.uniform(lo, hi), lo * 0.6, 0.025, rng)
    return out


def shards(t: np.ndarray, start: float, span: float, count: int, rng: np.random.Generator) -> np.ndarray:
    out = np.zeros_like(t)
    for _ in range(count):
        out += rng.uniform(0.15, 0.5) * ring(t, start + span * rng.random() ** 1.6, rng.uniform(1700, 4200), 0.07, GLASS)
    return out


def dive(rng):
    t = clock(0.75)
    out = noise(t, 120, 1100, rng) * swell(t, 0.0, 0.5) * (0.6 + 0.4 * np.sin(2 * np.pi * 17 * t))
    return out + 0.7 * knock(t, 0.3, 140.0, 48.0, 0.12, rng) + crumbs(t, 0.3, 0.35, 9, 200, 600, rng)


def surface(rng):
    t = clock(0.85)
    out = 1.3 * knock(t, 0.06, 150.0, 50.0, 0.12, rng)
    out += noise(t, 200, 2200, rng) * np.exp(-np.clip(t - 0.06, 0.0, None) / 0.11) * (t >= 0.06)
    return out + crumbs(t, 0.15, 0.55, 16, 250, 800, rng)


def snort(t, at, rng, low=300.0):
    return noise(t, low, low * 6, rng) * swell(t, at, 0.2) * (0.65 + 0.35 * np.sin(2 * np.pi * 42 * t))


def charge(rng):
    t = clock(0.8)
    out = 0.9 * snort(t, 0.0, rng) + 0.7 * snort(t, 0.22, rng)
    return out + 0.9 * knock(t, 0.42, 170.0, 65.0, 0.06, rng) + 1.1 * knock(t, 0.6, 170.0, 60.0, 0.07, rng)


def charge_boss(rng):
    t = clock(1.5)
    pitch = 92.0 + 26.0 * np.sin(np.pi * np.clip(t / 0.95, 0, 1)) + 3.0 * np.sin(2 * np.pi * 23 * t)
    phase = 2 * np.pi * np.cumsum(pitch) / SR
    throat = sum(np.sin(k * phase) / k ** 0.8 for k in range(1, 14))
    out = 0.7 * band(throat, 130, 1300) * swell(t, 0.0, 1.0) + 0.5 * noise(t, 250, 1500, rng) * swell(t, 0.0, 1.0)
    for k, at in enumerate([0.8, 0.98, 1.12, 1.24]):
        out += (0.8 + 0.12 * k) * knock(t, at, 150.0, 48.0, 0.08, rng)
    return out


def crystal(rng):
    t = clock(1.1)
    return 0.9 * knock(t, 0.0, 420.0, 180.0, 0.03, rng) + 0.8 * ring(t, 0.0, 1180.0, 0.22, GLASS) + shards(t, 0.01, 0.6, 20, rng)


def split(rng):
    t = clock(0.6)
    out = noise(t, 180, 900, rng) * np.exp(-t / 0.07)
    for at, lo, hi in [(0.02, 180, 520), (0.14, 240, 700), (0.24, 300, 880)]:
        u = np.clip((t - at) / 0.1, 0.0, 1.0)
        out += 0.8 * glide(t, lo + (hi - lo) * u ** 2) * np.sin(np.pi * u) ** 1.5
    return out


def tremor(rng):
    t = clock(1.0)
    shake = 0.55 + 0.45 * np.sin(2 * np.pi * 11 * t + np.sin(2 * np.pi * 2.3 * t))
    out = (noise(t, 45, 260, rng) + 0.3 * noise(t, 300, 1200, rng)) * shake * np.clip(t / 0.75, 0, 1) ** 1.3
    return out + 0.6 * crumbs(t, 0.25, 0.7, 12, 250, 700, rng)


def swoop(rng):
    t = clock(1.2)
    rise = np.clip(t / 1.1, 0.0, 1.0)
    cry = glide(t, 1250.0 - 500.0 * rise + 30.0 * np.sin(2 * np.pi * 14 * t)) * swell(t, 0.0, 0.45)
    return 0.3 * cry + noise(t, 350, 2400, rng) * rise ** 2.2 * np.clip((1.2 - t) / 0.08, 0, 1)


def blow_broken(rng):
    t = clock(0.9)
    return knock(t, 0.0, 260.0, 90.0, 0.06, rng) + 0.8 * ring(t, 0.0, 523.0, 0.2, SIDE_IRON) + 0.45 * ring(t, 0.09, 392.0, 0.25, SIDE_IRON)


def blinked(rng):
    t = clock(0.55)
    u = np.clip(t / 0.3, 0.0, 1.0)
    out = 0.6 * glide(t, 260.0 + 1500.0 * u ** 2) * np.sin(np.pi * u) + 0.9 * noise(t, 700, 5000, rng) * swell(t, 0.02, 0.3)
    return out + 0.7 * knock(t, 0.28, 320.0, 90.0, 0.05, rng) + 0.3 * ring(t, 0.28, 1568.0, 0.1, GLASS)


def ward(rng):
    t = clock(0.5)
    return 0.8 * ring(t, 0.0, 1396.9, 0.14, GLASS) + 0.5 * ring(t, 0.045, 1864.7, 0.1, GLASS) + 0.3 * noise(t, 2500, 8000, rng) * np.exp(-t / 0.02)


def finished(rng):
    t = clock(0.7)
    out = 1.3 * knock(t, 0.05, 190.0, 45.0, 0.13, rng) + 0.5 * noise(t, 600, 2600, rng) * swell(t, 0.0, 0.1)
    return out + 0.5 * noise(t, 900, 4000, rng) * np.exp(-np.clip(t - 0.05, 0, None) / 0.035) * (t >= 0.05)


def landed(rng):
    t = clock(0.6)
    return 1.2 * knock(t, 0.0, 150.0, 48.0, 0.13, rng) + 0.5 * noise(t, 200, 1800, rng) * np.exp(-t / 0.08)


def landed_fire(rng):
    t = clock(1.0)
    flame = noise(t, 150, 1500, rng) * np.exp(-t / 0.2) + 0.25 * noise(t, 1500, 5000, rng) * np.exp(-t / 0.3) * (rng.random(len(t)) > 0.5)
    out = 1.2 * knock(t, 0.0, 130.0, 42.0, 0.16, rng) + flame
    for _ in range(12):
        out += 0.12 * knock(t, 0.15 + 0.7 * rng.random(), rng.uniform(900, 2200), 700.0, 0.008, rng)
    return out


def landed_ice(rng):
    """Crystals crackle up, then burst when the painted ones do (SHATTER_AT of ICE_SECONDS)."""
    t = clock(1.15)
    out = 0.5 * knock(t, 0.0, 300.0, 120.0, 0.05, rng)
    for k in range(14):
        out += 0.25 * ring(t, 0.02 * k, 1300.0 + 130.0 * k + rng.uniform(-60, 60), 0.03, GLASS)
    return out + 0.7 * knock(t, 0.475, 500.0, 220.0, 0.03, rng) + shards(t, 0.475, 0.45, 18, rng)


def hatched(rng):
    t = clock(0.5)
    wings = noise(t, 500, 2600, rng) * np.clip(np.sin(2 * np.pi * 24 * t), 0, 1) ** 2 * swell(t, 0.0, 0.48)
    return wings + 0.12 * glide(t, 1700.0 + 500.0 * t) * swell(t, 0.05, 0.14)


def final_kill(rng):
    t = clock(1.5)
    fall = np.clip(t / 1.4, 0.0, 1.0)
    out = 1.0 * glide(t, 130.0 * (1.0 - fall) + 38.0) * np.exp(-t / 0.55)
    return out + 0.7 * noise(t, 120, 900, rng) * swell(t, 0.0, 1.3) + 0.5 * knock(t, 0.0, 160.0, 50.0, 0.12, rng)


def star(number: int):
    """Each star a step up the major chord; the third adds the octave and a sparkle."""
    pitch = [784.0, 987.8, 1174.7][number - 1]

    def make(rng):
        t = clock(0.9 if number == 3 else 0.6)
        out = ring(t, 0.0, pitch, 0.22, BELL) + 0.3 * knock(t, 0.0, 300.0, 150.0, 0.03, rng)
        if number == 3:
            out += 0.6 * ring(t, 0.07, 1568.0, 0.3, BELL) + 0.35 * ring(t, 0.15, 2349.3, 0.25, BELL)
        return out
    return make


def notes(steps, decay, length):
    def make(rng):
        t = clock(length)
        return sum(ring(t, at, pitch, decay, BELL) for at, pitch in steps)
    return make


def record(rng):
    t = clock(1.5)
    out = horn_note(t, 0.0, 0.2, 261.6) + horn_note(t, 0.16, 0.2, 329.6) + 1.2 * horn_note(t, 0.32, 1.1, 392.0)
    return out + 0.7 * horn_note(t, 0.32, 1.1, 523.3) + 0.5 * ring(t, 0.34, 1568.0, 0.4, BELL)


def boon(rng):
    t = clock(1.0)
    out = 0.5 * noise(t, 1500, 6000, rng) * swell(t, 0.0, 0.35) * 0.4
    for k, pitch in enumerate([587.3, 740.0, 880.0, 1174.7]):
        out += 0.7 * ring(t, 0.06 * k, pitch, 0.3, BELL)
    return out


def page(rng):
    t = clock(0.42)
    out = noise(t, 1200, 5500, rng) * (swell(t, 0.0, 0.3) + 0.5 * swell(t, 0.2, 0.1))
    return out * (0.7 + 0.3 * np.abs(band(rng.standard_normal(len(t)), 20, 90))) + 0.3 * knock(t, 0.27, 320.0, 160.0, 0.02, rng)


SOUNDS = {
    "monster_feat_dive": dive, "monster_feat_surface": surface, "monster_feat_charge": charge,
    "monster_feat_charge_boss": charge_boss, "monster_feat_crystal": crystal, "monster_feat_split": split,
    "monster_feat_tremor": tremor, "monster_feat_swoop": swoop, "monster_feat_blow_broken": blow_broken,
    "monster_blinked": blinked, "monster_ward_broken": ward, "monster_finished": finished,
    "hero_skill_landed": landed, "hero_skill_landed_fire": landed_fire, "hero_skill_landed_ice": landed_ice,
    "tower_moth_hatched": hatched, "final_kill_slowed": final_kill,
    "mission_star_landed_1": star(1), "mission_star_landed_2": star(2), "mission_star_landed_3": star(3),
    "objective_met": notes([(0.0, 659.3), (0.11, 880.0), (0.22, 1318.5)], 0.28, 0.9),
    "objective_lost": notes([(0.0, 392.0), (0.16, 311.1)], 0.22, 0.75),
    "endless_record_broken": record, "boon_picked": boon, "page_turned": page,
}

if __name__ == "__main__":
    for index, (name, make) in enumerate(SOUNDS.items()):
        finish(make(np.random.default_rng(20270102 + index)), f"{OUT_DIR}/{name}.wav")
