"""Synthesizes what the Sanctuary town sounds like (2026-12-30).

Built by the auto-improve agent (backlog "Sanctuary town ambience and building
sounds"). Pure numpy/scipy synthesis, no samples.

One loop per time of day (TownTimeResource.ambience), 48 s, seamless stereo,
-40 LUFS like the map loops, whose helpers and birds this script reuses:

- town_day: a breeze, sparrows, neighbours talking, hens, a handcart passing.
- town_evening: a blackbird on a roof, talk by the fire, the first crickets.
- town_night: crickets and an owl, fires crackling, a dog far away.
- town_morning: every bird at once, a cockerel and its rival, dripping roofs.

Two takes of a building at work (SanctuaryBuildingResource.work_sounds), mono,
heard from across the square: town_work_<building_id>_v1/_v2.wav:

- blacksmith: a run of hammer blows, the hammer bouncing on the anvil between.
- armoury: a blade drawn over a whetstone.
- training_hall: wooden practice swords.
- menagerie: a creature calling, another answering.
- seers_tower: a wind chime.
- keep: a saw, and mallet taps.
- castle: the tower bell. It also strikes when the time of day moves on.

Usage (repo root): python tools/audio/synth_town_ambience.py [out_root [names]]
(out_root holds ambient/ and sfx/, default assets/audio)
"""
import os
import sys

import numpy as np
from scipy.signal import fftconvolve, sosfilt

import synth_map_ambience as maps
from synth_map_ambience import SR, LOOP_S, band, bed, bell, echo, low, seconds, silence, times_every, tone, warble
from synth_supply_cache import finish, knock
from synth_town_buildings import hiss, metal, timeline
from synth_weather_ambience import add_event, env_decay

OUT_ROOT = sys.argv[1] if len(sys.argv) > 1 else "assets/audio"
SEED = 20261231
VOWELS = ((700, 1150), (450, 1900), (320, 2200), (520, 900), (360, 750))

Rng = np.random.Generator


# --- Loops -------------------------------------------------------------------

def syllable(rng: Rng, pitch: float) -> np.ndarray:
    """A voice on one vowel: harmonics shaped by the vowel's two resonances."""
    dur = rng.uniform(0.09, 0.2)
    t = seconds(dur)
    phase = 2 * np.pi * np.cumsum(pitch * (1 + rng.uniform(-0.12, 0.08) * t / dur)) / SR
    first, second = VOWELS[rng.integers(0, len(VOWELS))]
    out = np.zeros(len(t))
    for n in range(1, int(2600 / pitch)):
        hz = n * pitch
        level = 1 / (1 + ((hz - first) / 110) ** 2) + 0.5 / (1 + ((hz - second) / 160) ** 2) + 0.03
        out += level * np.sin(n * phase)
    return out * np.sin(np.pi * t / dur) ** 0.7


def talk(rng: Rng, mean_gap: float, gain: float) -> np.ndarray:
    """People chatting across the square, too far off to make out a word."""
    buf = silence()
    folk = [(118, -0.6), (205, -0.45), (136, 0.5), (228, 0.65), (170, 0.1)]
    for at in times_every(rng, mean_gap, 0.8):
        pitch, pan = folk[rng.integers(0, len(folk))]
        for _ in range(int(rng.integers(3, 9))):
            voice = syllable(rng, pitch * rng.uniform(0.9, 1.2))
            add_event(buf, at, voice, pan, gain * rng.uniform(0.5, 1.0))
            at += len(voice) / SR + rng.uniform(0.0, 0.06)
    return echo(sosfilt(low(1500), buf, axis=0), rng, 0.3, 0.8, 200, 1800)


def fires(rng: Rng, level: float) -> np.ndarray:
    """Hearths and lamps: a low flutter with crackles."""
    buf = bed(rng, 60, 260, 0.1, 0.5, (5, 7, 11))
    for at in times_every(rng, 0.28, 0.01):
        t = seconds(rng.uniform(0.004, 0.014))
        crack = sosfilt(band(900, 5500), rng.standard_normal(len(t))) * env_decay(len(t), 0.003)
        add_event(buf, at, crack, rng.uniform(-0.7, 0.7), rng.uniform(0.3, 1.3))
    return buf * level


def chorus(rng: Rng, singers: list, mean_gap: float) -> np.ndarray:
    """Birds: (pitch, pan, gain) singers taking turns at random."""
    buf = silence()
    for at in times_every(rng, mean_gap, 0.25):
        centre, pan, gain = singers[rng.integers(0, len(singers))]
        add_event(buf, at, warble(rng, centre), pan, gain * rng.uniform(0.6, 1.0))
    return buf + echo(buf, rng, 0.3, 0.25)


def sparrows(rng: Rng) -> np.ndarray:
    """Short flat chirps in untidy bunches."""
    buf = silence()
    for at in times_every(rng, 3.4, 1.0):
        pan = rng.uniform(-0.9, 0.9)
        for _ in range(int(rng.integers(3, 10))):
            t = seconds(rng.uniform(0.04, 0.08))
            freq = rng.uniform(3300, 4600) * (1 + 0.25 * np.sin(np.pi * t / t[-1]))
            add_event(buf, at, tone(freq) * np.sin(np.pi * t / t[-1]), pan, rng.uniform(0.1, 0.26))
            at += rng.uniform(0.09, 0.3)
    return buf


def hens(rng: Rng) -> np.ndarray:
    buf = silence()
    for at in (6.0, 21.0, 36.5):
        for _ in range(int(rng.integers(4, 8))):  # clucks, the last one drawn out
            t = seconds(rng.uniform(0.05, 0.09))
            cluck = sum(tone(rng.uniform(480, 560) * h * (1 + 0.3 * t / t[-1])) / h for h in range(1, 6))
            add_event(buf, at, cluck * np.sin(np.pi * (t / t[-1])) ** 0.8, -0.8, 0.22)
            at += rng.uniform(0.14, 0.42)
    return sosfilt(low(2600), buf, axis=0)


def handcart(rng: Rng, start: float) -> np.ndarray:
    """Wheels over cobbles from the left to the right, with an axle that squeaks."""
    buf = silence()
    length = 9.0
    for at in np.arange(0.0, length, 0.085):
        near = np.exp(-((at - length / 2) / 2.2) ** 2)
        t = seconds(0.07)
        rattle = knock(t, 0.0, rng.uniform(260, 420), rng.uniform(120, 180), 0.02, rng)
        add_event(buf, start + at + rng.uniform(0, 0.03), rattle, 2 * at / length - 1, 0.3 * near * rng.uniform(0.4, 1))
    for at in np.arange(0.4, length, 1.1):
        near = np.exp(-((at - length / 2) / 2.2) ** 2)
        t = seconds(0.22)
        squeak = tone(1250 + 260 * np.sin(np.pi * t / 0.22)) * np.sin(np.pi * t / 0.22)
        add_event(buf, start + at, squeak, 2 * at / length - 1, 0.07 * near)
    return buf


def crow(rng: Rng, pitch: float) -> np.ndarray:
    """Cock-a-doodle-doo: two short notes, a high one and a long falling one."""
    parts = []
    for dur, lo, hi in ((0.14, 0.8, 1.0), (0.12, 1.0, 1.05), (0.26, 1.2, 1.45), (0.85, 1.4, 0.85)):
        t = seconds(dur)
        glide = pitch * (lo + (hi - lo) * (t / dur) ** (1.0 if dur < 0.5 else 1.8))
        phase = 2 * np.pi * np.cumsum(glide * (1 + 0.012 * np.sin(2 * np.pi * 23 * t))) / SR
        note = sum(level * np.sin(n * phase) for n, level in ((1, 0.7), (2, 1.0), (3, 0.7), (4, 0.35), (5, 0.18)))
        parts += [note * np.minimum(1, t / 0.02) * np.clip((dur - t) / (0.25 * dur), 0, 1), np.zeros(int(0.035 * SR))]
    return np.concatenate(parts)


def bark(rng: Rng) -> np.ndarray:
    t = seconds(0.17)
    phase = 2 * np.pi * np.cumsum(330 + 190 * np.sin(np.pi * np.minimum(1, t / 0.12))) / SR
    voice = sum(np.sin(n * phase) / n ** 0.6 for n in range(1, 8))
    rough = sosfilt(band(500, 1800), rng.standard_normal(len(t)))
    return (voice + 1.2 * rough) * np.minimum(1, t / 0.008) * np.exp(-t / 0.055)


def day(rng: Rng) -> np.ndarray:
    return (bed(rng, 900, 4200, 0.045, 0.8, (3, 5, 7)) + bed(rng, 140, 460, 0.06, 0.5, (2, 3))
            + talk(rng, 2.3, 0.22) + sparrows(rng) + hens(rng) + handcart(rng, 25.0))


def evening(rng: Rng) -> np.ndarray:
    crickets = silence()
    for beat in range(int(LOOP_S * 1.25)):
        if rng.random() < 0.35:
            continue
        for pulse in range(3):
            t = seconds(0.022)
            add_event(crickets, beat / 1.25 + pulse * 0.034, tone(4400 + 0 * t) * np.sin(np.pi * t / t[-1]), 0.7, 0.09)
    return (bed(rng, 160, 520, 0.09, 0.6, (2, 3, 5)) + chorus(rng, [(1950, -0.45, 0.3), (2150, -0.45, 0.3)], 4.6)
            + talk(rng, 3.4, 0.2) + fires(rng, 0.55) + crickets)


def night(rng: Rng) -> np.ndarray:
    dogs = silence()
    for at, pan in ((17.0, 0.75), (18.9, 0.75), (42.0, -0.8)):
        for _ in range(int(rng.integers(2, 4))):
            add_event(dogs, at, bark(rng), pan, 0.24)
            at += rng.uniform(0.26, 0.42)
    return (0.75 * maps.night(rng) + fires(rng, 0.6)
            + echo(sosfilt(low(1400), dogs, axis=0), rng, 0.6, 1.0, 200, 1600))


def morning(rng: Rng) -> np.ndarray:
    choir = [(2900, -0.8, 0.26), (3600, 0.7, 0.22), (2250, 0.2, 0.26), (4100, -0.3, 0.14), (3150, 0.95, 0.18)]
    yard = silence()
    for at, pitch, pan, gain in ((5.0, 540, -0.7, 0.3), (8.2, 480, 0.85, 0.1), (29.0, 540, -0.7, 0.3), (32.0, 480, 0.85, 0.1)):
        add_event(yard, at, crow(rng, pitch), pan, gain)
    drips = silence()
    for at in times_every(rng, 1.5, 0.3):
        t = seconds(0.05)
        plip = tone(rng.uniform(900, 1500) * (1 + 0.7 * (1 - np.exp(-t / 0.01)))) * env_decay(len(t), 0.011)
        add_event(drips, at, plip, rng.uniform(-0.9, 0.9), rng.uniform(0.06, 0.2))
    return (bed(rng, 200, 700, 0.08, 0.7, (2, 3, 5)) + chorus(rng, choir, 1.3)
            + yard + echo(yard, rng, 0.5, 0.6) + drips)


# --- Buildings at work -------------------------------------------------------

def across_the_square(out: np.ndarray, rng: Rng, dull_hz: float = 4200) -> np.ndarray:
    """Distance takes the edge off and brings the walls' echo in."""
    t = seconds(0.45)
    room = sosfilt(band(250, 3500), rng.standard_normal(len(t))) * np.exp(-t / 0.13)
    room /= np.sqrt(np.sum(room ** 2))
    near = sosfilt(low(dull_hz), out)
    return near + 0.35 * fftconvolve(near, room)[: len(out)]


def blacksmith(rng: Rng) -> np.ndarray:
    t = timeline(3.6)
    out, at = np.zeros_like(t), 0.0
    for blow in range(int(rng.integers(4, 6))):
        level = rng.uniform(0.75, 1.0)
        out += level * (0.7 * metal(t, at, rng.uniform(900, 960), 0.2) + 0.8 * knock(t, at, 230, 110, 0.045, rng))
        if blow % 2:
            for bounce in (0.2, 0.31):
                out += 0.22 * metal(t, at + bounce, 1010.0, 0.1)
        at += rng.uniform(0.5, 0.58)
    return across_the_square(out, rng)


def armoury(rng: Rng) -> np.ndarray:
    t = timeline(3.0)
    out, at = np.zeros_like(t), 0.05
    for _ in range(3):
        dur = rng.uniform(0.5, 0.65)
        span = np.clip((t - at) / dur, 0, 1)
        stroke = np.sin(np.pi * span) ** 0.6 * (0.8 + 0.2 * np.sin(2 * np.pi * 47 * t))
        out += stroke * (0.7 * band_noise(rng, t, 2200, 4200) + 0.12 * tone(2300 + 900 * span))
        out += 0.12 * metal(t, at + dur * 0.92, 2450.0, 0.25)
        at += dur + rng.uniform(0.18, 0.3)
    return across_the_square(out, rng, 5000)


def band_noise(rng: Rng, t: np.ndarray, lo: float, hi: float) -> np.ndarray:
    return sosfilt(band(lo, hi), rng.standard_normal(t.size))


def training_hall(rng: Rng) -> np.ndarray:
    t = timeline(2.8)
    out, at = np.zeros_like(t), 0.0
    for _ in range(int(rng.integers(5, 8))):
        pitch = rng.uniform(620, 900)
        out += rng.uniform(0.6, 1.0) * (knock(t, at, pitch, pitch * 0.6, 0.03, rng) + 0.5 * knock(t, at + 0.012, pitch * 1.5, pitch, 0.018, rng))
        at += float(rng.choice([0.2, 0.32, 0.55]))
    return across_the_square(out, rng)


def menagerie(rng: Rng) -> np.ndarray:
    t = timeline(2.6)
    out = np.zeros_like(t)
    for at, pitch, level in ((0.05, rng.uniform(420, 520), 1.0), (1.15, rng.uniform(640, 760), 0.55)):
        dur = rng.uniform(0.55, 0.8)
        span = np.clip((t - at) / dur, 0, 1)
        phase = 2 * np.pi * np.cumsum(pitch * (1 + 0.35 * np.sin(np.pi * span ** 0.7)) * (1 + 0.02 * np.sin(2 * np.pi * 7 * t))) / SR
        out += level * np.sin(np.pi * span) ** 0.8 * sum(np.sin(n * phase) / n ** 1.3 for n in range(1, 5))
    return across_the_square(out, rng, 2600)


def seers_tower(rng: Rng) -> np.ndarray:
    t = timeline(3.6)
    out = np.zeros_like(t)
    at = 0.0
    for _ in range(int(rng.integers(4, 7))):
        pitch = rng.choice((784.0, 880.0, 1046.5, 1174.7, 1568.0))
        ring = bell(pitch, ((1, 1), (2.76, 0.35), (5.4, 0.1)), 0.7, 2.0)
        start = int(at * SR)
        piece = ring[: len(out) - start]
        out[start:start + len(piece)] += rng.uniform(0.4, 1.0) * piece
        at += rng.uniform(0.12, 0.5)
    return across_the_square(out, rng, 6000)


def keep(rng: Rng) -> np.ndarray:
    t = timeline(3.4)
    out, at = np.zeros_like(t), 0.02
    for stroke in range(6):  # the push bites deeper than the pull
        dur = 0.24 if stroke % 2 else 0.28
        span = np.clip((t - at) / dur, 0, 1)
        teeth = 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * (75 + 30 * span) * t))
        centre = (700, 2100) if stroke % 2 else (500, 1600)
        out += np.sin(np.pi * span) ** 0.7 * teeth * band_noise(rng, t, *centre) * (0.5 if stroke % 2 else 0.8)
        at += dur + 0.04
    for tap in range(3):
        out += 0.8 * knock(t, at + 0.25 + 0.3 * tap, 420, 210, 0.04, rng)
    return across_the_square(out, rng)


def castle(rng: Rng) -> np.ndarray:
    t = timeline(5.0)
    out = np.zeros_like(t)
    hum = 196.0 * (1 + 0.002 * rng.uniform(-1, 1))
    for at, level in ((0.0, 1.0), (1.7, 0.85)):
        local = np.clip(t - at, 0, None)
        # A bell's own partials: hum, prime, tierce, quint, nominal and above.
        for ratio, amp, decay in ((1, 0.6, 1.5), (2, 0.8, 1.1), (2.4, 0.7, 0.9), (3, 0.35, 0.6), (4, 0.7, 0.5), (5.33, 0.25, 0.25), (6.7, 0.15, 0.15)):
            out += level * amp * np.sin(2 * np.pi * hum * ratio * local) * np.exp(-local / decay) * (t >= at)
        out += 0.25 * level * hiss(t, at, 800, 3000, 0.02, rng)
    return across_the_square(out * np.clip((5.0 - t) / 1.2, 0, 1), rng, 3000)


LOOPS = {"town_day": day, "town_evening": evening, "town_night": night, "town_morning": morning}
WORK = (blacksmith, armoury, training_hall, menagerie, seers_tower, keep, castle)


def main() -> None:
    only = sys.argv[2:]
    maps.base.OUT_DIR = os.path.join(OUT_ROOT, "ambient")
    for index, (name, build) in enumerate(LOOPS.items()):
        if not only or name in only:
            maps.base.write(name, build(np.random.default_rng(SEED + index)))
    for index, build in enumerate(WORK):
        for take in (1, 2):
            name = f"town_work_{build.__name__}"
            if not only or name in only:
                rng = np.random.default_rng(SEED + 100 + 10 * index + take)
                finish(build(rng), os.path.join(OUT_ROOT, "sfx", f"{name}_v{take}.wav"))


if __name__ == "__main__":
    main()
