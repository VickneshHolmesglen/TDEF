"""Synthesizes the tower firing sounds (2026-12-30). Pure numpy/scipy, no samples.

One sound per shot family, three takes each: tower_fired_<family>_v1..v3.wav.
The families are AudioCueDispatcher.tower_shot_cue()'s: the looks of AttackStyle,
with magic split by element.

- arrow:     a plucked bowstring, the arrow's rush and a wooden tick
- cannon:    a short powder thump with a crack on top
- siege:     a deep boom with a rolling tail and a creak of timber
- fire:      a whoomp of flame that sputters out
- frost:     a glassy ping cluster over a cold breath
- lightning: a hard snap and a buzzing crackle
- poison:    a wet spit with two bubbles
- arcane:    two bent bell tones sliding up
- axe:       a heavy blade turning through the air, three passes
- spirit:    a hollow, sighing moan
- spore:     a soft cork pop and a puff
- ray:       a thin humming glass tone
- shadow:    a swallowed, backwards rush that shuts with a thud

Every take is levelled to the same A-weighted loudness (LOUDNESS_DB) with peaks
under PEAK_DBFS, so the cue files' volume_db_offset alone sets the balance.

Output: 44.1 kHz mono 16-bit wav.

Usage (repo root): python tools/audio/synth_tower_shots.py [out_dir]
"""
import sys
import wave
import zlib

import numpy as np

from synth_monster_deaths import SR, band, env, low, sweep_phase, thud

SEED = 20261230
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
PEAK_DBFS = -4.0
LOUDNESS_DB = -20.0
PITCHES = (1.0, 0.93, 1.07)  # one per take


def a_weighted_loudness(x: np.ndarray) -> float:
    """The loudest 50 ms of `x` in dBFS after A-weighting."""
    padded = np.pad(x, SR // 10)
    f = np.maximum(np.fft.rfftfreq(padded.size, 1.0 / SR), 1e-3)
    gain = 1.2589 * (12194.0 ** 2 * f ** 4) / ((f ** 2 + 20.6 ** 2) * (f ** 2 + 12194.0 ** 2)
            * np.sqrt((f ** 2 + 107.7 ** 2) * (f ** 2 + 737.9 ** 2)))
    heard = np.fft.irfft(np.fft.rfft(padded) * gain, padded.size)
    win = int(0.05 * SR)
    power = np.convolve(heard ** 2, np.ones(win) / win, mode="same")
    return 10.0 * np.log10(max(power.max(), 1e-12))


def finish(out: np.ndarray, path: str) -> None:
    fade = min(int(0.04 * SR), out.size)
    out = np.tanh(1.2 * out / max(np.max(np.abs(out)), 1e-9))
    out[-fade:] *= np.linspace(1.0, 0.0, fade)
    out *= 10.0 ** ((LOUDNESS_DB - a_weighted_loudness(out)) / 20.0)
    out *= min(1.0, 10.0 ** (PEAK_DBFS / 20.0) / np.max(np.abs(out)))
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((out * 32767.0).astype("<i2").tobytes())
    print(f"{path}: {out.size / SR:.2f} s, peak {20 * np.log10(np.max(np.abs(out))):.1f}, "
          f"loudness {a_weighted_loudness(out):.1f}")


def secs(s: float) -> int:
    return int(s * SR)


def noise(n: int, rng: np.random.Generator) -> np.ndarray:
    return rng.standard_normal(n)


def at(n: int, start: float, sound: np.ndarray) -> np.ndarray:
    """`sound` moved to `start` seconds in a buffer of `n` samples."""
    out = np.zeros(n)
    i = secs(start)
    m = min(n - i, sound.size)
    out[i:i + m] = sound[:m]
    return out


def tone(n: int, f0: float, f1: float, glide: float) -> np.ndarray:
    """A sine gliding from f0 to f1 with time constant `glide`."""
    t = np.arange(n) / SR
    return np.sin(sweep_phase(f1 + (f0 - f1) * np.exp(-t / glide)))


def pluck(n: int, freq: float, damping: float, rng: np.random.Generator) -> np.ndarray:
    """A Karplus-Strong string: a burst of noise ringing round a short delay."""
    period = int(SR / freq)
    line = list(low(noise(period + 1, rng), 3500.0))
    for i in range(period + 1, n):
        line.append(damping * 0.5 * (line[i - period] + line[i - period - 1]))
    out = np.array(line[:n])
    return out / max(np.max(np.abs(out)), 1e-9)


def arrow(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(0.3)
    string = pluck(n, 165.0 * p, 0.955, rng) * env(n, 0.001, 0.07)
    rush = band(noise(n, rng), 1800.0, 6500.0) * env(n, 0.02, 0.05)
    tick = band(noise(n, rng), 900.0, 2600.0) * env(n, 0.0005, 0.006)
    return string + 0.35 * rush + 0.8 * tick


def cannon(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(0.42)
    body = thud(n, 0.0, 210.0 * p, 62.0 * p, 0.09)
    crack = band(noise(n, rng), 700.0, 4200.0) * env(n, 0.0008, 0.018)
    smoke = low(noise(n, rng), 900.0) * env(n, 0.004, 0.08)
    return body + 0.9 * crack + 0.7 * smoke


def siege(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(0.95)
    body = thud(n, 0.03, 150.0 * p, 40.0 * p, 0.22)
    blast = at(n, 0.03, low(noise(n, rng), 1300.0) * env(n, 0.002, 0.11))
    roll = low(noise(n, rng), 260.0) * env(n, 0.06, 0.28)
    creak = band(np.sign(tone(n, 95.0 * p, 150.0 * p, 0.05)) * (rng.random(n) < 0.5), 500.0, 1500.0)
    return 1.2 * body + 1.2 * blast + 1.5 * roll + 0.4 * creak * env(n, 0.01, 0.03)


def fire(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(0.5)
    t = np.arange(n) / SR
    flutter = 0.65 + 0.35 * np.sin(2 * np.pi * (24.0 * p * t - 12.0 * t * t))
    whoomp = band(noise(n, rng), 110.0 * p, 900.0 * p) * env(n, 0.035, 0.12) * flutter
    sputter = band(noise(n, rng) * (rng.random(n) < 0.012), 1800.0, 6000.0) * env(n, 0.05, 0.14)
    return whoomp + 0.35 * tone(n, 170.0 * p, 80.0 * p, 0.05) * env(n, 0.01, 0.08) + 1.6 * sputter


def frost(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(0.5)
    out = 0.35 * band(noise(n, rng), 3000.0, 9000.0) * env(n, 0.03, 0.09)
    for i, f in enumerate((2100.0, 3150.0, 2650.0, 4200.0)):
        start = 0.02 * i + rng.uniform(0.0, 0.012)
        f *= p * rng.uniform(0.98, 1.02)
        ping = tone(n, f, f, 1.0) + 0.4 * tone(n, 2.76 * f, 2.76 * f, 1.0)
        out += at(n, start, ping * env(n, 0.0008, 0.06)) * 0.5
    return out


def lightning(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(0.36)
    t = np.arange(n) / SR
    snap = band(noise(n, rng), 1500.0, 9000.0) * env(n, 0.0004, 0.014)
    stutter = rng.random(n // 160 + 1).repeat(160)[:n] > 0.4
    buzz = np.sign(np.sin(2 * np.pi * 118.0 * p * t)) * stutter
    sparks = noise(n, rng) * (rng.random(n) < 0.06)
    crackle = band(buzz + 0.6 * sparks, 900.0, 5500.0) * env(n, 0.002, 0.085)
    return 1.6 * snap + crackle + 0.5 * thud(n, 0.0, 260.0, 90.0, 0.03)


def poison(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(0.34)
    out = 0.9 * band(noise(n, rng), 700.0 * p, 2600.0 * p) * env(n, 0.004, 0.028)
    for start, f in ((0.035, 330.0), (0.105, 520.0)):  # bubbles rise in pitch
        bubble = tone(n, f * p, 2.1 * f * p, 0.06) * env(n, 0.005, 0.028)
        out += at(n, start + rng.uniform(0.0, 0.02), bubble)
    return out


def arcane(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(0.5)
    out = 0.12 * band(noise(n, rng), 2500.0, 7000.0) * env(n, 0.06, 0.08)
    for start, f, gain in ((0.0, 392.0, 1.0), (0.045, 587.0, 0.8)):
        ring = tone(n, 0.8 * f * p, f * p, 0.03) + 0.5 * tone(n, 1.606 * f * p, 2.007 * f * p, 0.03)
        out += at(n, start, ring * env(n, 0.008, 0.12)) * gain
    return out


def axe(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(0.46)
    t = np.arange(n) / SR
    out = 0.5 * band(noise(n, rng), 300.0, 1100.0) * env(n, 0.002, 0.02)
    for i in range(3):  # each turn passes the ear a little further away
        passing = np.exp(-((t - 0.07 - 0.115 * i / p) / 0.026) ** 2)
        out += band(noise(n, rng), 480.0 * p, 1900.0 * p) * passing * 0.72 ** i
    return out + 0.12 * tone(n, 1480.0 * p, 1480.0 * p, 1.0) * env(n, 0.002, 0.1)


def spirit(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(0.62)
    t = np.arange(n) / SR
    swell = np.sin(np.pi * np.clip(t / 0.6, 0.0, 1.0)) ** 1.5
    f = (330.0 + 70.0 * np.sin(np.pi * t / 0.6) + 7.0 * np.sin(2 * np.pi * 6.5 * t)) * p
    moan = np.sin(sweep_phase(f)) + 0.35 * np.sin(sweep_phase(2.0 * f)) + 0.12 * np.sin(sweep_phase(3.0 * f))
    return (0.6 * moan + 0.5 * band(noise(n, rng), 500.0, 1500.0)) * swell


def spore(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(0.36)
    pop = tone(n, 240.0 * p, 560.0 * p, 0.02) * env(n, 0.002, 0.03)
    puff = band(noise(n, rng), 600.0, 3200.0) * env(n, 0.03, 0.07)
    return pop + 0.4 * at(n, 0.03, puff)


def ray(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(0.55)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for ratio, gain in ((1.0, 1.0), (1.005, 0.8), (2.0, 0.3), (3.01, 0.15)):
        out += gain * np.sin(2 * np.pi * 740.0 * p * ratio * t + rng.uniform(0.0, 6.28))
    return out * np.sin(np.pi * np.clip(t / 0.54, 0.0, 1.0)) ** 1.2


def shadow(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(0.5)
    t = np.arange(n) / SR
    shut = 0.26
    rush = band(noise(n, rng), 180.0 * p, 1300.0 * p) * np.where(t < shut, (t / shut) ** 3, 0.0)
    drone = tone(n, 150.0 * p, 95.0 * p, 0.12) * np.minimum(t / shut, 1.0)
    drone *= np.exp(-np.maximum(t - shut, 0.0) / 0.05)
    return rush + 0.5 * drone + 0.8 * thud(n, shut, 130.0 * p, 55.0 * p, 0.06)


FAMILIES = (arrow, cannon, siege, fire, frost, lightning, poison, arcane, axe, spirit, spore, ray, shadow)


def main() -> None:
    for make in FAMILIES:
        # Seeded by name, so changing one family leaves the others' files alone.
        rng = np.random.default_rng(SEED + zlib.crc32(make.__name__.encode()))
        for take, pitch in enumerate(PITCHES, start=1):
            finish(make(rng, pitch), f"{OUT_DIR}/tower_fired_{make.__name__}_v{take}.wav")


if __name__ == "__main__":
    main()
