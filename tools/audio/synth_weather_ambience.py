"""Synthesizes the weather ambience loops (weather slice 4, 2026-12-12).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples. Each
loop plays on the Ambient bus over the shared wind bed while its map's weather
particles drift (Hd2dScenery.WEATHER_AMBIENCE):

- weather_embers.ogg (Ashfields): a smouldering field. Low fire roar (brown
  noise under 220 Hz, slowly swelling), a soft hiss, and crackles: short
  decaying noise clicks at ~7/s, some in quick clusters, a few bigger pops.
- weather_fog.ogg (Mirefen): a still marsh. A hollow low wind (band-passed
  noise 140-480 Hz on a slow swell), water drips ("plips": fast rising sine
  blips 700-1500 Hz) and a distant frog now and then (a 300 Hz tone gated
  into a ~22 Hz rattle, muffled).
- weather_leaves.ogg (Duskwood): a dusk wood. Leaf rustle (band-passed noise
  1.5-7 kHz) in slow gusts, a soft low breeze, a few distant two-note bird
  whistles and an owl's double hoot.
- weather_rain.ogg (Coilmarsh, 2026-12-29): steady marsh rain. A soft wash
  (band-passed noise 500-7000 Hz) that thickens and thins a little, a low
  murmur under it, ~45 drops/s pattering, and fat drops plopping into water.

Every event is mixed into a circular buffer (anything running past the end
wraps to the start) and the noise beds are filtered over 1.5x the loop length,
then the tail is cross-faded into the head, so each loop is seamless.
Gain-matched to -40 LUFS (the wind bed sits at -43, so weather reads over it
but stays under the music). 44.1 kHz stereo, Ogg Vorbis q4.

Usage (repo root): python tools/audio/synth_weather_ambience.py [out_dir [loop names]]
"""
import os
import re
import subprocess
import sys
import tempfile
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
LOOP_S = 24.0
SEED = 20261212
TARGET_LUFS = -40.0
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/ambient"
FFMPEG = os.environ.get("FFMPEG", "C:/ffmpeg-8.0.1-full_build/bin/ffmpeg")
N = int(LOOP_S * SR)


def filtered_noise(rng: np.random.Generator, sos: np.ndarray) -> np.ndarray:
    """Seamless stereo filtered noise: filter 1.5 loops, fold the extra half into the head."""
    extra = N // 2
    out = np.zeros((N, 2))
    for ch in range(2):
        x = rng.standard_normal(N + extra)
        y = sosfilt(sos, x)[extra // 2:]
        body, tail = y[:N].copy(), y[N:N + extra // 2]
        fade = np.linspace(0.0, 1.0, len(tail))
        body[:len(tail)] = body[:len(tail)] * fade + tail * (1.0 - fade)
        out[:, ch] = body / max(np.std(body), 1e-9)
    return out


def slow_swell(rng: np.random.Generator, depth: float, periods: tuple) -> np.ndarray:
    """A loop-periodic amplitude envelope in [1 - depth, 1] (whole cycles per loop)."""
    t = np.arange(N) / N
    env = np.zeros(N)
    for cycles in periods:
        env += np.sin(2 * np.pi * (cycles * t + rng.uniform(0, 1)))
    env = (env - env.min()) / max(env.max() - env.min(), 1e-9)
    return 1.0 - depth + depth * env


def add_event(buf: np.ndarray, start_s: float, mono: np.ndarray, pan: float, gain: float) -> None:
    """Mixes a mono event into the circular stereo buffer at pan in [-1, 1]."""
    i0 = int(start_s * SR) % N
    idx = (i0 + np.arange(len(mono))) % N
    left = np.cos((pan + 1) * np.pi / 4)
    right = np.sin((pan + 1) * np.pi / 4)
    np.add.at(buf[:, 0], idx, mono * gain * left)
    np.add.at(buf[:, 1], idx, mono * gain * right)


def env_decay(n: int, tau_s: float) -> np.ndarray:
    return np.exp(-np.arange(n) / (tau_s * SR))


def embers(rng: np.random.Generator) -> np.ndarray:
    roar = filtered_noise(rng, butter(2, 220, btype="lowpass", fs=SR, output="sos"))
    roar *= slow_swell(rng, 0.45, (2, 3, 5))[:, None] * 0.55
    hiss = filtered_noise(rng, butter(2, [3000, 9000], btype="bandpass", fs=SR, output="sos")) * 0.05
    buf = roar + hiss
    crack_band = butter(2, [900, 6500], btype="bandpass", fs=SR, output="sos")
    t = 0.0
    while t < LOOP_S:
        burst = 1 if rng.random() > 0.25 else int(rng.integers(3, 7))
        for _ in range(burst):
            n = int(rng.uniform(0.004, 0.018) * SR)
            click = sosfilt(crack_band, rng.standard_normal(n)) * env_decay(n, rng.uniform(0.002, 0.006))
            big = rng.random() < 0.06
            add_event(buf, t, click, rng.uniform(-0.8, 0.8), rng.uniform(0.6, 1.6) * (3.0 if big else 1.0))
            t += rng.uniform(0.012, 0.05)
        t += rng.exponential(1.0 / 7.0)
    return buf


def fog(rng: np.random.Generator) -> np.ndarray:
    wind = filtered_noise(rng, butter(2, [140, 480], btype="bandpass", fs=SR, output="sos"))
    buf = wind * slow_swell(rng, 0.6, (1, 2, 3))[:, None] * 0.5
    t = rng.uniform(0.2, 1.0)
    while t < LOOP_S:
        n = int(0.06 * SR)
        tt = np.arange(n) / SR
        f0 = rng.uniform(700, 1100)
        freq = f0 * (1.0 + 0.8 * (1 - np.exp(-tt / 0.012)))
        plip = np.sin(2 * np.pi * np.cumsum(freq) / SR) * env_decay(n, 0.014)
        add_event(buf, t, plip, rng.uniform(-0.9, 0.9), rng.uniform(0.35, 0.7))
        t += rng.exponential(1.6)
    muffle = butter(2, 900, btype="lowpass", fs=SR, output="sos")
    t = rng.uniform(1.0, 3.0)
    while t < LOOP_S:
        for croak in range(int(rng.integers(1, 4))):
            dur = rng.uniform(0.18, 0.3)
            n = int(dur * SR)
            tt = np.arange(n) / SR
            carrier = np.sign(np.sin(2 * np.pi * rng.uniform(260, 340) * tt)) * 0.5 + np.sin(2 * np.pi * 300 * tt)
            rattle = (0.5 + 0.5 * np.sin(2 * np.pi * rng.uniform(18, 26) * tt)) ** 2
            shape = np.sin(np.pi * tt / dur) ** 0.7
            frog = sosfilt(muffle, carrier * rattle * shape)
            add_event(buf, t + croak * (dur + 0.12), frog, rng.uniform(-0.7, 0.7), rng.uniform(0.3, 0.45))
        t += rng.uniform(3.5, 7.0)
    return buf


def leaves(rng: np.random.Generator) -> np.ndarray:
    rustle = filtered_noise(rng, butter(2, [1500, 7000], btype="bandpass", fs=SR, output="sos"))
    gust = slow_swell(rng, 0.85, (3, 4, 7)) ** 2
    breeze = filtered_noise(rng, butter(2, [120, 400], btype="bandpass", fs=SR, output="sos"))
    buf = rustle * gust[:, None] * 0.35 + breeze * slow_swell(rng, 0.5, (1, 2))[:, None] * 0.35
    t = rng.uniform(1.0, 3.0)
    while t < LOOP_S:
        f0 = rng.uniform(2400, 3400)
        for note, ratio in enumerate((1.0, rng.choice([0.8, 1.2]))):
            dur = rng.uniform(0.12, 0.22)
            n = int(dur * SR)
            tt = np.arange(n) / SR
            freq = f0 * ratio * (1.0 + 0.06 * np.sin(np.pi * tt / dur))
            call = np.sin(2 * np.pi * np.cumsum(freq) / SR) * np.sin(np.pi * tt / dur) ** 2
            add_event(buf, t + note * (dur + 0.06), call, rng.uniform(-0.9, 0.9), 0.1)
        t += rng.uniform(3.0, 6.5)
    owl_band = butter(2, 900, btype="lowpass", fs=SR, output="sos")
    for owl_t in (rng.uniform(4.0, 8.0), rng.uniform(15.0, 20.0)):
        for hoot, (f, dur) in enumerate(((410, 0.32), (380, 0.55))):
            n = int(dur * SR)
            tt = np.arange(n) / SR
            tone = np.sin(2 * np.pi * f * tt) + 0.2 * np.sin(4 * np.pi * f * tt)
            shape = np.minimum(1.0, tt / 0.05) * np.exp(-np.maximum(0.0, tt - dur * 0.5) / (dur * 0.25))
            add_event(buf, owl_t + hoot * 0.42, sosfilt(owl_band, tone * shape), rng.uniform(-0.5, 0.5), 0.3)
    return buf


def rain(rng: np.random.Generator) -> np.ndarray:
    wash = filtered_noise(rng, butter(2, [500, 7000], btype="bandpass", fs=SR, output="sos"))
    murmur = filtered_noise(rng, butter(2, 320, btype="lowpass", fs=SR, output="sos"))
    buf = wash * slow_swell(rng, 0.3, (2, 3, 5))[:, None] * 0.3 + murmur * 0.16
    patter = butter(2, [1400, 5500], btype="bandpass", fs=SR, output="sos")
    t = 0.0
    while t < LOOP_S:
        n = int(rng.uniform(0.006, 0.014) * SR)
        tap = sosfilt(patter, rng.standard_normal(n)) * env_decay(n, rng.uniform(0.0015, 0.004))
        add_event(buf, t, tap, rng.uniform(-0.9, 0.9), rng.uniform(0.4, 1.3))
        t += rng.exponential(1.0 / 45.0)
    t = rng.uniform(0.1, 0.4)
    while t < LOOP_S:
        n = int(0.07 * SR)
        tt = np.arange(n) / SR
        freq = rng.uniform(450, 950) * (1.0 + 0.7 * (1 - np.exp(-tt / 0.015)))
        plop = np.sin(2 * np.pi * np.cumsum(freq) / SR) * env_decay(n, 0.016) * np.minimum(1.0, tt / 0.002)
        add_event(buf, t, plop, rng.uniform(-0.9, 0.9), rng.uniform(0.25, 0.6))
        t += rng.exponential(0.45)
    return buf


def lufs(x: np.ndarray) -> float:
    with tempfile.NamedTemporaryFile(suffix=".f32", delete=False) as tmp:
        tmp.write(x.astype(np.float32).tobytes())
        path = tmp.name
    try:
        err = subprocess.run([FFMPEG, "-hide_banner", "-nostats", "-f", "f32le", "-ar", str(SR), "-ac", "2",
                              "-i", path, "-af", "ebur128", "-f", "null", "-"], capture_output=True, text=True).stderr
    finally:
        os.remove(path)
    return float(re.findall(r"I:\s+(-?[\d.]+) LUFS", err)[-1])


def write(name: str, x: np.ndarray) -> None:
    x = x - x.mean(axis=0)
    x *= 10 ** ((TARGET_LUFS - lufs(x)) / 20)
    peak = np.max(np.abs(x))
    if peak > 0.5:
        x *= 0.5 / peak
    wav_path = os.path.join(tempfile.gettempdir(), f"{name}.wav")
    with wave.open(wav_path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(np.clip(x * 32767, -32768, 32767).astype("<i2").tobytes())
    out = os.path.join(OUT_DIR, f"{name}.ogg")
    subprocess.run([FFMPEG, "-v", "error", "-y", "-i", wav_path, "-c:a", "libvorbis", "-q:a", "4", out], check=True)
    os.remove(wav_path)
    print(f"wrote {out}: {LOOP_S:.0f} s, {lufs(x):.1f} LUFS, peak {20 * np.log10(np.max(np.abs(x))):.1f} dBFS")


def main() -> None:
    only = sys.argv[2:]
    for name, build in (("weather_embers", embers), ("weather_fog", fog), ("weather_leaves", leaves), ("weather_rain", rain)):
        if only and name not in only:
            continue
        write(name, build(np.random.default_rng(SEED + len(name))))


if __name__ == "__main__":
    main()
