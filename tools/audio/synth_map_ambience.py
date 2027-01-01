"""Synthesizes an ambient loop for every map that has no weather (2026-12-30).

Built by the auto-improve agent (backlog "Ambient sound loop per map"). Pure
numpy/scipy synthesis, no samples. The four weather maps have theirs already
(synth_weather_ambience.py, whose helpers and loudness this script reuses); the
others name theirs in Hd2dSceneryProfile.ambience:

- map_gap: a summer meadow. Grass in a light breeze, warblers, a passing bee.
- map_foothills: pines in a slow wind, goat bells, a buzzard circling.
- map_narrows: a stream rushing through a gorge, pebbles falling with an echo.
- map_twinpass: mountain wind that whistles, a whistle from the left pass and
  its answer from the right (the Aldren brothers, LORE_THE_TWINPASS_LOG).
- map_hollow: a hush where sound does not carry. Slow breath of air, crystals
  humming, a muffled creak of old wood.
- map_shardplain: thin cold wind and crystals chiming like glass.
- map_broodwarrens: a cave. Air in the tunnels, echoing drips, things that
  skitter, and three knocks from below (LORE_THE_BROODWARRENS_LOG).
- map_riftgate: the open rift. A beating drone, sparks, breaths drawn backwards.
- map_night: crickets, a slow breeze and an owl; replaces the daytime birds on
  night missions (Hd2dSceneryProfile.ambience_night).

Loops last 48 s, twice the weather loops, because calls and knocks are easier to
recognise when they come round again. Every event wraps round the end.

Usage (repo root): python tools/audio/synth_map_ambience.py [out_dir [loop names]]
"""
import sys

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

import synth_weather_ambience as base
from synth_weather_ambience import SR, add_event, env_decay, filtered_noise, slow_swell

LOOP_S = 48.0
SEED = 20261230
base.LOOP_S = LOOP_S  # the shared helpers read the loop length from their module
base.N = int(LOOP_S * SR)

Rng = np.random.Generator


def band(lo: float, hi: float) -> np.ndarray:
    return butter(2, [lo, hi], btype="bandpass", fs=SR, output="sos")


def low(hz: float) -> np.ndarray:
    return butter(2, hz, btype="lowpass", fs=SR, output="sos")


def seconds(dur: float) -> np.ndarray:
    return np.arange(int(dur * SR)) / SR


def silence() -> np.ndarray:
    return np.zeros((base.N, 2))


def bed(rng: Rng, lo: float, hi: float, level: float, depth: float, periods: tuple) -> np.ndarray:
    """Band-passed noise at `level`, swelling by `depth` in whole cycles per loop."""
    return filtered_noise(rng, band(lo, hi)) * slow_swell(rng, depth, periods)[:, None] * level


def tone(freq: np.ndarray) -> np.ndarray:
    """A sine following a frequency curve."""
    return np.sin(2 * np.pi * np.cumsum(freq) / SR)


def times_every(rng: Rng, mean_gap: float, least: float) -> list[float]:
    """Event times over the loop, at least `least` apart also across its end."""
    at, out = rng.uniform(0.3, 0.3 + mean_gap), []
    while at < LOOP_S - least:
        out.append(at)
        at += least + rng.exponential(max(mean_gap - least, 0.01))
    return out


def echo(buf: np.ndarray, rng: Rng, decay: float, wet: float, lo: float = 200, hi: float = 4000) -> np.ndarray:
    """Adds a hall whose tail wraps round the loop."""
    t = seconds(decay * 4)
    out = buf.copy()
    for side in range(2):
        ir = sosfilt(band(lo, hi), rng.standard_normal(len(t))) * np.exp(-t / decay)
        ir /= np.sqrt(np.sum(ir ** 2))
        tail = fftconvolve(buf[:, side], ir)
        tail[: len(tail) - base.N] += tail[base.N:]
        out[:, side] += wet * tail[: base.N]
    return out


def bell(freq: float, partials: tuple, decay: float, dur: float) -> np.ndarray:
    """A struck body: (ratio, level) partials, the higher ones dying sooner."""
    t = seconds(dur)
    out = sum(level * np.sin(2 * np.pi * freq * ratio * t) * np.exp(-t * ratio / decay) for ratio, level in partials)
    return out * np.clip(t / 0.002, 0, 1)


def warble(rng: Rng, centre: float) -> np.ndarray:
    """A bird phrase of five to nine quick notes that rise, fall or trill."""
    notes = []
    for _ in range(int(rng.integers(5, 10))):
        dur = rng.uniform(0.05, 0.15)
        t = seconds(dur)
        slide = rng.choice([-0.22, -0.1, 0.12, 0.25])
        freq = centre * rng.uniform(0.85, 1.25) * (1 + slide * t / dur)
        if rng.random() < 0.3:
            freq = freq * (1 + 0.07 * np.sin(2 * np.pi * 38 * t))
        notes.append(tone(freq) * np.sin(np.pi * t / dur) ** 1.4 * rng.uniform(0.6, 1.0))
        notes.append(np.zeros(int(rng.uniform(0.02, 0.09) * SR)))
    return np.concatenate(notes)


def gap(rng: Rng) -> np.ndarray:
    buf = bed(rng, 1800, 6500, 0.13, 0.8, (5, 7, 11)) + bed(rng, 150, 500, 0.08, 0.5, (2, 3))
    birds = silence()
    singers = [(2900, -0.7, 0.5), (3700, 0.6, 0.38), (2300, 0.15, 0.3)]
    for at in times_every(rng, 2.6, 1.2):
        centre, pan, gain = singers[rng.integers(0, 3)]
        add_event(birds, at, warble(rng, centre), pan, gain * rng.uniform(0.6, 1.0))
    buf += echo(birds, rng, 0.25, 0.25)
    for at in (9.0, 33.0):  # a bee: a buzz that passes from one side to the other
        t = seconds(3.2)
        near = np.exp(-((t - 1.6) / 0.6) ** 2)
        pitch = 215 * (1 + 0.05 * np.tanh((1.6 - t) / 0.4) + 0.015 * np.sin(2 * np.pi * 3.1 * t))
        phase = 2 * np.pi * np.cumsum(pitch) / SR
        buzz = sum(np.sin(h * phase) / h for h in range(1, 9)) * near
        side = np.clip((t - 1.6) / 1.6, -1, 1) * (1 if at < 20 else -1)
        start = int(at * SR)
        buf[start:start + len(t), 0] += 0.16 * buzz * np.sqrt((1 - side) / 2)
        buf[start:start + len(t), 1] += 0.16 * buzz * np.sqrt((1 + side) / 2)
    return buf


def foothills(rng: Rng) -> np.ndarray:
    buf = bed(rng, 350, 1500, 0.2, 0.75, (2, 3, 5)) + bed(rng, 2200, 6000, 0.05, 0.9, (3, 5, 7))
    far = silence()
    herd = [(620, -0.55), (710, -0.35), (540, -0.7)]
    for at in times_every(rng, 4.5, 2.0):
        for _ in range(int(rng.integers(2, 6))):
            pitch, pan = herd[rng.integers(0, 3)]
            clank = bell(pitch, ((1, 1), (1.51, 0.7), (2.32, 0.55), (3.17, 0.35), (4.6, 0.2)), 0.22, 0.7)
            add_event(far, at, clank, pan, rng.uniform(0.35, 0.8))
            at += rng.uniform(0.16, 0.6)
    for at in (13.0, 15.1, 38.5):  # the buzzard's falling mew
        t = seconds(0.95)
        freq = 2550 - 1050 * (t / 0.95) ** 0.7 + 180 * np.exp(-t / 0.05)
        mew = (tone(freq) + 0.35 * tone(2 * freq)) * np.clip(t / 0.05, 0, 1) * np.exp(-t / 0.4)
        add_event(far, at, mew, 0.55, 0.42)
    return buf + echo(sosfilt(low(4200), far, axis=0), rng, 0.45, 0.6)


def stream(rng: Rng, level: float) -> np.ndarray:
    """Running water: a rush, and hundreds of small rising bubbles in it."""
    buf = bed(rng, 380, 2600, 0.3, 0.25, (5, 7, 11)) + bed(rng, 90, 320, 0.2, 0.3, (3, 4))
    for at in np.arange(0.0, LOOP_S, 1.0 / 34.0) + rng.uniform(0, 0.03, int(np.ceil(LOOP_S * 34))):
        t = seconds(rng.uniform(0.02, 0.06))
        freq = rng.uniform(420, 1700) * (1 + rng.uniform(0.1, 0.5) * t / t[-1])
        add_event(buf, at, tone(freq) * np.sin(np.pi * t / t[-1]), rng.uniform(-0.8, 0.8), rng.uniform(0.05, 0.4))
    return buf * level


def narrows(rng: Rng) -> np.ndarray:
    stones = silence()
    for at in times_every(rng, 7.5, 4.0):
        gap_s, gain, pan = rng.uniform(0.16, 0.26), rng.uniform(1.8, 2.8), rng.uniform(-0.8, 0.8)
        for _ in range(int(rng.integers(3, 7))):  # each bounce sooner and softer than the last
            t = seconds(0.06)
            knock = (np.sin(2 * np.pi * rng.uniform(900, 1900) * t)
                     + 0.5 * sosfilt(band(1200, 5000), rng.standard_normal(len(t)))) * env_decay(len(t), 0.009)
            add_event(stones, at, knock, pan, gain)
            at += gap_s
            gap_s *= 0.72
            gain *= 0.78
    return stream(rng, 0.8) + bed(rng, 180, 520, 0.14, 0.7, (2, 3)) + echo(stones, rng, 0.55, 0.9)


def twinpass(rng: Rng) -> np.ndarray:
    buf = bed(rng, 220, 800, 0.2, 0.8, (2, 3, 5)) + stream(rng, 0.22)
    for freq, pan_left, periods in ((640, 0.8, (3, 5)), (860, 0.3, (2, 7))):  # wind singing in the rocks
        whistle = filtered_noise(rng, butter(2, [freq * 0.96, freq * 1.04], btype="bandpass", fs=SR, output="sos"))
        whistle *= (slow_swell(rng, 1.0, periods) ** 3)[:, None] * 0.26
        buf += whistle * np.array([pan_left, 1.1 - pan_left])
    calls = silence()
    for at in (11.0, 35.0):
        for pan, wait, last in ((-0.9, 0.0, 1.22), (0.9, 3.1, 0.84)):
            for start, dur, ratio in ((0.0, 0.32, 1.0), (0.4, 0.62, last)):
                t = seconds(dur)
                pitch = 1480 * ratio * (1 + 0.03 * np.sin(np.pi * t / dur) + 0.006 * np.sin(2 * np.pi * 5.5 * t))
                blow = tone(pitch) + 0.05 * sosfilt(band(1200, 3000), rng.standard_normal(len(t)))
                add_event(calls, at + wait + start, blow * np.sin(np.pi * t / dur) ** 0.6, pan, 0.26)
    return buf + echo(calls, rng, 0.7, 0.9)


def hollow(rng: Rng) -> np.ndarray:
    buf = bed(rng, 110, 330, 0.26, 0.85, (4, 6)) + bed(rng, 600, 1100, 0.05, 0.9, (4, 6))
    t = np.arange(base.N) / SR
    for freq, cycles, pan in ((293.66, 5, -0.6), (440.0, 7, 0.5), (659.25, 4, 0.0), (554.37, 3, -0.2)):
        whole = round(freq * LOOP_S) / LOOP_S  # a whole number of cycles, so the hum has no seam
        hum = np.sin(2 * np.pi * whole * t) + 0.6 * np.sin(2 * np.pi * (whole + 1 / 3) * t)
        swell = np.clip(np.sin(2 * np.pi * cycles * t / LOOP_S + rng.uniform(0, 6.28)), 0, 1) ** 2
        buf += (hum * swell * 0.11)[:, None] * np.array([np.sqrt((1 - pan) / 2), np.sqrt((1 + pan) / 2)])
    wood = silence()
    for at in (8.0, 24.5, 41.0):
        dur = rng.uniform(0.8, 1.3)
        tt = seconds(dur)
        rate = 26 + 34 * np.sin(np.pi * tt / dur)  # stick and slip, faster in the middle of the groan
        ticks = (np.diff(np.floor(np.cumsum(rate) / SR), prepend=0) > 0).astype(float)
        creak = sosfilt(band(240, 700), ticks) * 9 * np.sin(np.pi * tt / dur)
        add_event(wood, at, creak, rng.uniform(-0.5, 0.5), 3.0)
    return buf + sosfilt(low(700), wood, axis=0)


def shardplain(rng: Rng) -> np.ndarray:
    buf = bed(rng, 700, 2400, 0.13, 0.85, (2, 5, 7)) + bed(rng, 160, 480, 0.09, 0.6, (2, 3))
    glass = silence()
    scale = 1174.66 * 2 ** (np.array([0, 2, 5, 7, 9, 12, 14, 17]) / 12)
    for at in times_every(rng, 3.2, 1.0):
        for _ in range(int(rng.integers(1, 6))):  # a gust brushes a few crystals
            chime = bell(rng.choice(scale), ((1, 1), (2.76, 0.4), (5.4, 0.14)), 1.1, 2.6)
            add_event(glass, at, chime, rng.uniform(-0.9, 0.9), rng.uniform(0.08, 0.34))
            at += rng.exponential(0.22)
    return buf + echo(glass, rng, 0.8, 0.5, 800, 9000)


def broodwarrens(rng: Rng) -> np.ndarray:
    buf = bed(rng, 70, 240, 0.24, 0.6, (2, 3, 5)) + bed(rng, 420, 640, 0.07, 0.9, (3, 4))
    cave = silence()
    for at in times_every(rng, 2.4, 0.5):
        t = seconds(0.09)
        plip = tone(rng.uniform(750, 1300) * (1 + 0.8 * (1 - np.exp(-t / 0.012)))) * env_decay(len(t), 0.02)
        add_event(cave, at, plip, rng.uniform(-0.9, 0.9), rng.uniform(0.3, 0.7))
    for at in times_every(rng, 6.0, 3.0):  # many small legs, crossing over
        pan, drift = rng.uniform(-0.9, 0.9), rng.uniform(-0.05, 0.05)
        count = int(rng.integers(14, 30))
        for step in range(count):
            t = seconds(0.012)
            tick = sosfilt(band(2200, 6500), rng.standard_normal(len(t))) * env_decay(len(t), 0.0025)
            add_event(cave, at, tick, np.clip(pan + drift * step, -1, 1),
                      1.5 * np.sin(np.pi * (step + 1) / (count + 1)) * rng.uniform(0.6, 1))
            at += rng.uniform(0.028, 0.06)
    for knock in range(3):
        t = seconds(0.3)
        thud = np.sin(2 * np.pi * 118 * t) * env_decay(len(t), 0.05) \
            + 0.4 * sosfilt(band(250, 900), rng.standard_normal(len(t))) * env_decay(len(t), 0.012)
        add_event(cave, 27.0 + 0.62 * knock, thud, 0.3, 2.2)
    return buf + echo(cave, rng, 0.6, 1.0)


def riftgate(rng: Rng) -> np.ndarray:
    t = np.arange(base.N) / SR
    buf = bed(rng, 60, 200, 0.3, 0.5, (3, 5))
    for freq, level in ((73.5, 0.3), (74.0, 0.3), (110.25, 0.18), (155.5, 0.12), (233.0, 0.07)):  # D, A, and a sour E flat
        whole = round(freq * LOOP_S) / LOOP_S
        wave = np.tanh(2.2 * np.sin(2 * np.pi * whole * t))
        buf[:, 0] += level * wave
        buf[:, 1] += level * np.roll(wave, int(0.011 * SR))
    odd = silence()
    for at in times_every(rng, 6.5, 4.5):  # a breath drawn backwards, then nothing
        tt = seconds(rng.uniform(1.6, 2.6))
        rise = (tt / tt[-1]) ** 3 * np.clip((tt[-1] - tt) / 0.03, 0, 1)
        gasp = sosfilt(band(500, 2200), rng.standard_normal(len(tt)))
        add_event(odd, at, gasp * rise, rng.uniform(-0.7, 0.7), 0.85)
    for at in times_every(rng, 1.7, 0.2):
        for _ in range(int(rng.integers(2, 9))):
            tt = seconds(rng.uniform(0.003, 0.012))
            add_event(odd, at, sosfilt(band(1800, 8000), rng.standard_normal(len(tt))) * env_decay(len(tt), 0.003),
                      rng.uniform(-0.8, 0.8), rng.uniform(0.4, 1.1))
            at += rng.uniform(0.01, 0.06)
    return buf + echo(odd, rng, 0.5, 0.4)


def night(rng: Rng) -> np.ndarray:
    buf = bed(rng, 160, 520, 0.1, 0.6, (2, 3, 5))
    for pitch, rate, pan, gain in ((4300, 1.55, -0.75, 0.2), (4750, 1.3, 0.7, 0.16), (3950, 2.05, 0.1, 0.09)):
        chirps = round(LOOP_S * rate)
        rests = set(rng.integers(0, chirps, chirps // 6).tolist())
        for chirp in range(chirps):
            if chirp in rests:
                continue
            for pulse in range(3):
                t = seconds(0.022)
                add_event(buf, chirp / rate + pulse * 0.034 + rng.uniform(0, 0.01),
                          tone(pitch * (1 - 0.02 * t / t[-1])) * np.sin(np.pi * t / t[-1]), pan, gain)
    owl = silence()
    for at, pan in ((7.5, -0.4), (30.0, 0.5)):
        for start, dur, freq in ((0.0, 0.3, 392), (0.62, 0.14, 380), (0.84, 0.14, 385), (1.08, 0.7, 392)):
            t = seconds(dur)
            hoot = (tone(freq * (1 - 0.05 * t / dur)) + 0.12 * tone(2 * freq + 0 * t)) * np.sin(np.pi * t / dur) ** 0.8
            add_event(owl, at + start, hoot, pan, 0.33)
    return buf + echo(owl, rng, 0.6, 0.6)


LOOPS = {
    "map_gap": gap, "map_foothills": foothills, "map_narrows": narrows, "map_twinpass": twinpass,
    "map_hollow": hollow, "map_shardplain": shardplain, "map_broodwarrens": broodwarrens,
    "map_riftgate": riftgate, "map_night": night,
}


def main() -> None:
    for index, (name, build) in enumerate(LOOPS.items()):
        if not sys.argv[2:] or name in sys.argv[2:]:
            base.write(name, build(np.random.default_rng(SEED + index)))


if __name__ == "__main__":
    main()
