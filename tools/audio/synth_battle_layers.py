"""Synthesizes the three layers that join the battle music as a wave gets dangerous.

Built 2026-12-30 by the auto-improve agent (backlog "Music that layers up with
wave pressure"). Pure numpy/scipy synthesis, no samples:

- urgent_drums.ogg: low war drums in a 3-3-2 pulse, with a lighter hand drum.
- urgent_fury.ogg: rolling toms, a snare on the half-time beat, low strings
  chugging in eighths and a cymbal that swells into every eighth bar.
- urgent_dread.ogg (2027-01-02): a heartbeat and high shivering strings, for a gate
  that is close to breaking.

All are cut to fit assets/audio/music/urgent.ogg: same sample count, same 160
BPM grid, and the strings play the root of the chord found in each bar of the
music. MusicAmbientController plays the
four in one AudioStreamSynchronized. Run this again if urgent.ogg changes, and
check BPM and BEAT_OFFSET_S first.

Usage (repo root): python tools/audio/synth_battle_layers.py
Needs: ffmpeg on PATH or FFMPEG env var; numpy, scipy.
"""
import os
import subprocess

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

FFMPEG = os.environ.get("FFMPEG", "C:/ffmpeg-8.0.1-full_build/bin/ffmpeg")
SR = 48000
SEED = 20261230
MUSIC_DIR = "assets/audio/music"
BPM = 160.0
BEAT = 60.0 / BPM
BEATS_PER_BAR = 4
BARS = 72
# build_music_stems.py blends 60 ms of the loop's end into its start, so the first
# beat lies 60 ms before the file's start (at its very end); hits land a touch late.
BEAT_OFFSET_S = -0.060 + 0.008
# Loudness of each layer's loud part, dB below the music's own.
DRUMS_BELOW_MUSIC_DB = 2.0
FURY_BELOW_MUSIC_DB = 3.0
DREAD_BELOW_MUSIC_DB = 5.0

rng = np.random.default_rng(SEED)


def decode(path: str) -> np.ndarray:
    raw = subprocess.run([FFMPEG, "-v", "error", "-i", path, "-ac", "2", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).reshape(-1, 2).astype(np.float64)


def encode(x: np.ndarray, path: str) -> None:
    subprocess.run([FFMPEG, "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", path], input=x.astype(np.float32).tobytes(), check=True)


def band(x: np.ndarray, lo: float, hi: float) -> np.ndarray:
    return sosfilt(butter(2, [lo, hi], "band", fs=SR, output="sos"), x)


def times(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * SR)) / SR


def drum(freq: float, bend: float, decay: float, slap: float, seconds: float) -> np.ndarray:
    """A skin: a sine falling from freq * bend to freq, an overtone and a stick slap."""
    t = times(seconds)
    f = freq * (1.0 + (bend - 1.0) * np.exp(-t / 0.035))
    phase = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(phase) * np.exp(-t / decay) + 0.35 * np.sin(1.59 * phase) * np.exp(-t / (decay * 0.45))
    stick = band(rng.standard_normal(len(t)), 300, 2600) * np.exp(-t / 0.012)
    return (body + slap * stick) * np.clip(t / 0.002, 0, 1)


def snare() -> np.ndarray:
    t = times(0.4)
    wires = band(rng.standard_normal(len(t)), 900, 7000) * np.exp(-t / 0.075)
    return (0.9 * wires + 0.6 * np.sin(2 * np.pi * 185 * t) * np.exp(-t / 0.06)) * np.clip(t / 0.001, 0, 1)


def cymbal_swell() -> tuple[np.ndarray, float]:
    """Two beats of rising wash that burst on the bar line. Returns it and its lead-in."""
    lead = 4 * BEAT
    t = times(lead + 2.2)
    wash = band(rng.standard_normal(len(t)), 3500, 13000)
    env = np.where(t < lead, (t / lead) ** 3 * 0.55, np.exp(-(t - lead) / 0.6))
    return wash * env, lead


def string_note(freq: float) -> np.ndarray:
    """One short down-bow of a low string section: three detuned saws, dull towards the end."""
    t = times(BEAT * 0.5)
    out = np.zeros(len(t))
    for cents in (-7.0, 0.0, 6.0):
        f = freq * 2 ** (cents / 1200)
        start = rng.uniform(0, 2 * np.pi)
        for h in range(1, int(2600 / f) + 1):
            out += np.sin(2 * np.pi * f * h * t + start * h) / h * np.exp(-t * h * 0.5)
    env = np.clip(t / 0.012, 0, 1) * np.exp(-t / 0.13) * np.clip((t[-1] - t) / 0.02, 0, 1)
    return out * env


def hall(x: np.ndarray, wet: float) -> np.ndarray:
    """Adds a short hall whose tail wraps round the loop."""
    t = times(1.3)
    out = x.copy()
    for side in range(2):
        ir = band(rng.standard_normal(len(t)), 150, 5000) * np.exp(-t / 0.28)
        ir /= np.sqrt(np.sum(ir ** 2))
        tail = fftconvolve(x[:, side], ir)
        tail[: len(tail) - len(x)] += tail[len(x):]
        out[:, side] += wet * tail[: len(x)]
    return out


class Loop:
    """A stereo buffer as long as the music; whatever runs over its end wraps to its start."""

    def __init__(self, samples: int) -> None:
        self.audio = np.zeros((samples, 2))

    def hit(self, sound: np.ndarray, beat: float, gain: float, pan: float = 0.0, loose: float = 0.004) -> None:
        at = beat * BEAT + BEAT_OFFSET_S + rng.uniform(-loose, loose)
        index = (int(at * SR) + np.arange(len(sound))) % len(self.audio)
        level = gain * rng.uniform(0.9, 1.05)
        self.audio[index, 0] += sound * level * np.sqrt((1 - pan) / 2)
        self.audio[index, 1] += sound * level * np.sqrt((1 + pan) / 2)


def chord_roots(music: np.ndarray) -> list[int]:
    """The root (0 = C) of the major or minor chord that fits each bar best."""
    mono = music.mean(axis=1)
    length = int(BEATS_PER_BAR * BEAT * SR)
    roots = []
    for bar in range(BARS):
        start = max(0, int((bar * BEATS_PER_BAR * BEAT - 0.06) * SR))
        chunk = mono[start:start + length]
        power = np.abs(np.fft.rfft(chunk * np.hanning(len(chunk)), 1 << 18)) ** 2
        freqs = np.fft.rfftfreq(1 << 18, 1 / SR)
        use = (freqs > 130) & (freqs < 1000)
        classes = np.round(12 * np.log2(freqs[use] / 440) + 69).astype(int) % 12
        share = np.sqrt(np.bincount(classes, power[use], 12))  # sqrt: one loud melody note must not decide alone
        fits = [share[root] * 1.2 + max(share[(root + 3) % 12], share[(root + 4) % 12]) + share[(root + 7) % 12]
                for root in range(12)]
        roots.append(int(np.argmax(fits)))
    return roots


def war_drums(samples: int) -> np.ndarray:
    loop = Loop(samples)
    big, low, hand = drum(52, 1.9, 0.30, 0.25, 1.0), drum(74, 1.7, 0.22, 0.3, 0.8), drum(175, 1.25, 0.07, 0.5, 0.3)
    for bar in range(BARS):
        at = bar * BEATS_PER_BAR
        loop.hit(big, at, 1.0, -0.1)
        loop.hit(low, at + 1.5, 0.62, 0.2)
        loop.hit(low, at + 3.0, 0.72, 0.2)
        if bar % 2 == 1:
            loop.hit(big, at + 2.5, 0.6, -0.1)
        if bar % 8 == 7:  # a run into the next phrase
            for step in range(4):
                loop.hit(low, at + 2.0 + step * 0.5, 0.45 + 0.13 * step, 0.2)
        for eighth in range(8):
            loop.hit(hand, at + eighth * 0.5, 0.2 if eighth % 2 else 0.11, 0.45)
    return hall(loop.audio, 0.35)


def fury(samples: int, notes: list[int]) -> np.ndarray:
    loop = Loop(samples)
    toms = [drum(f, 1.35, 0.11, 0.45, 0.45) for f in (98, 124, 150)]
    crack = snare()
    swell, lead = cymbal_swell()
    bows = {note: [string_note(65.406 * 2 ** (note / 12)) for _ in range(3)] for note in set(notes)}
    accents = {0: 0.75, 3: 0.6, 6: 0.6, 8: 0.7, 11: 0.6, 14: 0.65}
    for bar in range(BARS):
        at = bar * BEATS_PER_BAR
        loop.hit(crack, at + 2.0, 0.55, 0.05)
        for step in range(16):
            tom = toms[(step + bar) % 3] if step in accents else toms[2]
            loop.hit(tom, at + step * 0.25, accents.get(step, 0.2), -0.35 + 0.35 * (step % 3))
        note = notes[bar]
        for eighth in range(8):
            loop.hit(bows[note][eighth % 3], at + eighth * 0.5, 0.42 if eighth % 4 == 0 else 0.3, -0.25)
        if bar % 8 == 0:
            loop.hit(swell, at - lead / BEAT, 0.5, 0.15)
    return hall(loop.audio, 0.28)


def shiver(freq: float) -> np.ndarray:
    """A bar of high strings bowed fast and short, rubbing against a half step above."""
    t = times(BEATS_PER_BAR * BEAT + 0.12)
    out = np.zeros(len(t))
    for cents, level in ((-8.0, 1.0), (7.0, 1.0), (100.0, 0.45)):
        f = freq * 2 ** (cents / 1200)
        wander = 2 * np.pi * np.cumsum(f * (1 + 0.003 * np.sin(2 * np.pi * rng.uniform(4.5, 6) * t))) / SR
        for h in range(1, int(7000 / f) + 1):
            out += level * np.sin(h * wander + rng.uniform(0, 2 * np.pi)) / h ** 1.3
    bow = 0.45 + 0.55 * np.abs(np.sin(np.pi * t / (BEAT / 4)))  # sixteenths
    return out * bow * np.clip(t / 0.12, 0, 1) * np.clip((t[-1] - t) / 0.12, 0, 1)


def dread(samples: int, notes: list[int]) -> np.ndarray:
    loop = Loop(samples)
    lub, dub = drum(58, 1.5, 0.16, 0.06, 0.6), drum(72, 1.4, 0.10, 0.05, 0.4)
    bows = {note: [shiver(523.25 * 2 ** (note / 12)) for _ in range(2)] for note in set(notes)}
    for bar in range(BARS):
        at = bar * BEATS_PER_BAR
        for beat in (0.0, 2.0):  # 80 a minute
            loop.hit(lub, at + beat, 1.0)
            loop.hit(dub, at + beat + 0.75, 0.7)
        swell = 0.10 + 0.05 * (bar % 4)  # leans in over four bars, then lets go
        loop.hit(bows[notes[bar]][0], at, swell, -0.5)
        loop.hit(bows[notes[bar]][1], at, swell, 0.5)
    return hall(loop.audio, 0.3)


def loud_part_db(x: np.ndarray) -> float:
    """RMS of the louder half of the 100 ms blocks."""
    block = SR // 10
    power = (x[: len(x) // block * block] ** 2).reshape(-1, block * 2).mean(axis=1)
    return 10 * np.log10(np.sort(power)[len(power) // 2:].mean())


def main() -> None:
    music = decode(os.path.join(MUSIC_DIR, "urgent.ogg"))
    layers = {
        "urgent_drums": (war_drums(len(music)), DRUMS_BELOW_MUSIC_DB),
        "urgent_fury": (fury(len(music), chord_roots(music)), FURY_BELOW_MUSIC_DB),
        "urgent_dread": (dread(len(music), chord_roots(music)), DREAD_BELOW_MUSIC_DB),
    }
    total = music.copy()
    for name, (audio, below) in layers.items():
        audio *= 10 ** ((loud_part_db(music) - below - loud_part_db(audio)) / 20)
        audio = 0.6 * np.tanh(audio / 0.6)  # rounds off the tallest peaks
        path = os.path.join(MUSIC_DIR, name + ".ogg")
        encode(audio, path)
        written = decode(path)
        assert len(written) == len(music), f"{name}: {len(written)} samples, the music has {len(music)}"
        total += written
        print(f"{name}: peak {np.abs(written).max():.2f}, all so far peak {np.abs(total).max():.2f}, "
              f"loud part {loud_part_db(total) - loud_part_db(music):+.1f} dB over the music alone")


if __name__ == "__main__":
    main()
