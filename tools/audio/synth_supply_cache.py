"""Synthesizes the supply cache sounds (mission events slice 1, 2026-12-08).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples:

- supply_cache_dropped.wav: a short falling whistle (pitch sweep down)
  ending in a wooden thud (low pitch-dropping sine + band-passed knock) and a
  little dust hiss.
- supply_cache_opened.wav: a creaky lid pop (short noise click + resonant
  wood knock), then a bright cascade of eight coin chimes (inharmonic metal
  partials, rising then scattering) and a soft sparkle tail.

Output: 44.1 kHz mono 16-bit wav, peak -4 dBFS, loud-part RMS -18 dBFS.

Usage (repo root): python tools/audio/synth_supply_cache.py [out_dir]
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
SEED = 20261208
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
PEAK_DBFS = -4.0
TARGET_LOUD_RMS_DBFS = -18.0
COIN_PARTIALS = [(1.0, 1.0, 0.18), (2.76, 0.5, 0.09), (5.4, 0.25, 0.05), (8.93, 0.12, 0.03)]


def band(x: np.ndarray, lo: float, hi: float) -> np.ndarray:
    return sosfilt(butter(2, [lo, hi], btype="bandpass", fs=SR, output="sos"), x)


def finish(out: np.ndarray, path: str) -> None:
    out = sosfilt(butter(2, 35, btype="highpass", fs=SR, output="sos"), out)
    out = np.tanh(1.3 * out / max(np.max(np.abs(out)), 1e-9))
    win = int(0.05 * SR)
    rms = np.sqrt(np.convolve(out ** 2, np.ones(win) / win, mode="same"))
    loud = rms[rms > 0.5 * rms.max()]
    gain = 10 ** (TARGET_LOUD_RMS_DBFS / 20) / np.sqrt(np.mean(loud ** 2))
    gain = min(gain, 10 ** (PEAK_DBFS / 20) / np.max(np.abs(out)))
    out *= gain
    fade = int(0.04 * SR)
    out[-fade:] *= np.linspace(1.0, 0.0, fade)
    pcm = np.clip(out * 32767, -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(f"wrote {path}: {len(pcm) / SR:.2f} s, peak {20 * np.log10(np.max(np.abs(out))):.1f} dBFS")


def knock(t: np.ndarray, start: float, f0: float, f1: float, decay: float, rng: np.random.Generator) -> np.ndarray:
    """A wooden knock at `start`: pitch-dropping sine plus a band-passed noise click."""
    local = np.clip(t - start, 0.0, None)
    on = t >= start
    freq = f1 + (f0 - f1) * np.exp(-local / 0.03)
    phase = 2 * np.pi * np.cumsum(freq * on) / SR
    body = np.sin(phase) * np.exp(-local / decay) * on
    click = band(rng.standard_normal(len(t)), 400, 2500) * np.exp(-local / 0.012) * on
    return body + 0.6 * click


def dropped(rng: np.random.Generator) -> np.ndarray:
    length, land = 0.75, 0.32
    t = np.arange(int(length * SR)) / SR
    out = np.zeros_like(t)
    # Falling whistle: 1400 -> 500 Hz, swelling into the landing.
    fall = t < land
    freq = 1400.0 - 900.0 * np.clip(t / land, 0.0, 1.0)
    whistle = np.sin(2 * np.pi * np.cumsum(freq) / SR) * (t / land) ** 2 * fall
    out += 0.25 * whistle
    out += 0.15 * band(rng.standard_normal(len(t)), 2000, 6000) * (t / land) ** 3 * fall
    # Thud and a second smaller bounce.
    out += 1.0 * knock(t, land, 150.0, 55.0, 0.09, rng)
    out += 0.35 * knock(t, land + 0.13, 190.0, 80.0, 0.05, rng)
    # Dust hiss.
    local = np.clip(t - land, 0.0, None)
    out += 0.2 * band(rng.standard_normal(len(t)), 800, 4000) * np.exp(-local / 0.12) * (t >= land)
    return out


def opened(rng: np.random.Generator) -> np.ndarray:
    length = 1.1
    t = np.arange(int(length * SR)) / SR
    out = np.zeros_like(t)
    # Lid pop: a creak burst then a resonant knock.
    creak_env = ((t > 0.0) & (t < 0.07)).astype(float) * np.sin(np.pi * np.clip(t / 0.07, 0.0, 1.0))
    out += 0.35 * band(rng.standard_normal(len(t)) * (rng.random(len(t)) < 0.15), 300, 1800) * creak_env * 4.0
    out += 0.7 * knock(t, 0.06, 260.0, 120.0, 0.06, rng)
    # Coin cascade: eight chimes, rising then scattering in pitch.
    base_freqs = [1900, 2150, 2400, 2700, 2300, 2950, 2550, 3200]
    for i, f in enumerate(base_freqs):
        start = 0.1 + 0.055 * i + rng.uniform(-0.01, 0.01)
        local = np.clip(t - start, 0.0, None)
        on = t >= start
        amp = 0.55 * (0.85 ** i) + 0.15
        for ratio, a, decay in COIN_PARTIALS:
            out += amp * a * np.sin(2 * np.pi * f * ratio * local) * np.exp(-local / decay) * on
    # Sparkle tail.
    sparkle = band(rng.standard_normal(len(t)) * (rng.random(len(t)) < 0.02), 5000, 10000) * 3.0
    out += 0.12 * sparkle * np.exp(-np.clip(t - 0.3, 0.0, None) / 0.3) * (t > 0.15)
    return out


def main() -> None:
    rng = np.random.default_rng(SEED)
    finish(dropped(rng), f"{OUT_DIR}/supply_cache_dropped.wav")
    finish(opened(rng), f"{OUT_DIR}/supply_cache_opened.wav")


if __name__ == "__main__":
    main()
