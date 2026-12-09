"""Synthesizes the loot pickup chime (loot burst, 2026-12-10).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples:

- loot_pickup.wav: a soft glassy tick, then two quick rising bell tones
  (inharmonic partials, E6 then B6) with a short airy sparkle tail. Short
  (~0.3 s) because several play in a row as a burst's gems arrive; the cue
  randomizes pitch so a cascade doesn't sound mechanical.

Output: 44.1 kHz mono 16-bit wav, loud-part RMS -20 dBFS (peak capped at -6 dBFS).

Usage (repo root): python tools/audio/synth_loot_pickup.py [out_dir]
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
SEED = 20261210
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
PEAK_DBFS = -6.0
TARGET_LOUD_RMS_DBFS = -20.0
BELL_PARTIALS = [(1.0, 1.0, 0.16), (2.0, 0.35, 0.09), (2.76, 0.3, 0.06), (5.4, 0.12, 0.03)]


def bell(t: np.ndarray, start: float, f0: float, gain: float) -> np.ndarray:
    local = np.clip(t - start, 0.0, None)
    on = t >= start
    attack = np.clip(local / 0.003, 0.0, 1.0)
    out = np.zeros_like(t)
    for ratio, amp, decay in BELL_PARTIALS:
        out += amp * np.sin(2 * np.pi * f0 * ratio * local) * np.exp(-local / decay)
    return gain * out * attack * on


def main() -> None:
    rng = np.random.default_rng(SEED)
    dur = 0.32
    t = np.arange(int(dur * SR)) / SR
    tick = sosfilt(butter(2, [3500, 9000], btype="bandpass", fs=SR, output="sos"), rng.standard_normal(t.size))
    tick *= np.exp(-t / 0.006) * 0.5
    out = tick + bell(t, 0.004, 1318.5, 0.8) + bell(t, 0.055, 1975.5, 0.65)
    air = sosfilt(butter(2, 6000, btype="highpass", fs=SR, output="sos"), rng.standard_normal(t.size))
    out += air * 0.05 * np.exp(-np.clip(t - 0.06, 0, None) / 0.08) * (t >= 0.06)
    out = sosfilt(butter(2, 120, btype="highpass", fs=SR, output="sos"), out)
    out = np.tanh(1.2 * out / max(np.max(np.abs(out)), 1e-9))
    win = int(0.02 * SR)
    rms = np.sqrt(np.convolve(out ** 2, np.ones(win) / win, mode="same"))
    loud = rms[rms > 0.5 * rms.max()]
    gain = 10 ** (TARGET_LOUD_RMS_DBFS / 20) / np.sqrt(np.mean(loud ** 2))
    gain = min(gain, 10 ** (PEAK_DBFS / 20) / np.max(np.abs(out)))
    out *= gain
    fade = int(0.03 * SR)
    out[-fade:] *= np.linspace(1.0, 0.0, fade)
    pcm = np.clip(out * 32767, -32768, 32767).astype("<i2")
    path = f"{OUT_DIR}/loot_pickup.wav"
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(f"wrote {path}: {len(pcm) / SR:.2f} s, peak {20 * np.log10(np.max(np.abs(out))):.1f} dBFS")


if __name__ == "__main__":
    main()
