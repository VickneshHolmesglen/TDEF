"""Synthesizes the ambush sounds (mission events slice 2, 2026-12-08).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples:

- ambush_announced.wav: a warning: three low war-drum hits (pitch-dropping
  sine + band-passed skin noise) under a short, rough two-note horn blat
  (detuned sawtooths through a low-pass), rising a fourth.
- ambush_sprung.wav: the pack breaking in: a crunchy brush-crash (band-passed
  noise burst with a fast decay), a deep body thud and a short growl
  (low saw with tremolo) fading out.

Output: 44.1 kHz mono 16-bit wav, peak -4 dBFS.

Usage (repo root): python tools/audio/synth_ambush.py [out_dir]
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
SEED = 20261209
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
PEAK_DBFS = -4.0


def band(x: np.ndarray, lo: float, hi: float) -> np.ndarray:
    sos = butter(4, [lo, hi], btype="band", fs=SR, output="sos")
    return sosfilt(sos, x)


def lowpass(x: np.ndarray, hi: float) -> np.ndarray:
    sos = butter(4, hi, btype="low", fs=SR, output="sos")
    return sosfilt(sos, x)


def saw(t: np.ndarray, f: float) -> np.ndarray:
    return 2.0 * ((t * f) % 1.0) - 1.0


def drum(t: np.ndarray, start: float, rng: np.random.Generator) -> np.ndarray:
    local = t - start
    on = local >= 0.0
    lt = np.where(on, local, 0.0)
    freq = 55.0 + 60.0 * np.exp(-lt * 30.0)
    phase = 2.0 * np.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * np.exp(-lt * 9.0)
    skin = band(rng.standard_normal(t.size), 150.0, 900.0) * np.exp(-lt * 35.0) * 0.5
    return np.where(on, body + skin, 0.0)


def finish(out: np.ndarray, path: str) -> None:
    fade = min(int(0.02 * SR), out.size)
    out[-fade:] *= np.linspace(1.0, 0.0, fade)
    out = out / max(np.max(np.abs(out)), 1e-9) * (10.0 ** (PEAK_DBFS / 20.0))
    pcm = (out * 32767.0).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def announced(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.5 * SR)) / SR
    out = np.zeros_like(t)
    for start in (0.0, 0.22, 0.44):
        out += drum(t, start, rng) * 0.9
    for start, length, f in ((0.5, 0.28, 147.0), (0.8, 0.55, 196.0)):
        local = t - start
        on = (local >= 0.0) & (local < length)
        env = np.clip(local / 0.04, 0.0, 1.0) * np.clip((length - local) / 0.12, 0.0, 1.0)
        tone = saw(t, f) + saw(t, f * 1.006) + 0.5 * saw(t, f * 2.0)
        out += np.where(on, lowpass(tone, 1400.0) * env * 0.35, 0.0)
    return out


def sprung(rng: np.random.Generator) -> np.ndarray:
    t = np.arange(int(1.1 * SR)) / SR
    crash = band(rng.standard_normal(t.size), 600.0, 6000.0) * np.exp(-t * 7.0) * 0.8
    out = crash + drum(t, 0.0, rng) * 1.1
    growl_t = t - 0.12
    on = growl_t >= 0.0
    env = np.where(on, np.clip(growl_t / 0.05, 0.0, 1.0) * np.exp(-np.where(on, growl_t, 0.0) * 3.5), 0.0)
    trem = 0.7 + 0.3 * np.sin(2.0 * np.pi * 23.0 * t)
    growl = lowpass(saw(t, 82.0) + saw(t, 83.5), 700.0) * env * trem * 0.5
    return out + growl


def main() -> None:
    rng = np.random.default_rng(SEED)
    finish(announced(rng), f"{OUT_DIR}/ambush_announced.wav")
    finish(sprung(rng), f"{OUT_DIR}/ambush_sprung.wav")


if __name__ == "__main__":
    main()
