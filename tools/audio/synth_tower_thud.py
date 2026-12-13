"""Synthesizes the tower build thud (tower build animation, 2026-12-10).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples:

- tower_piece_thud.wav: a heavy stone-on-stone thump as each tower piece
  (base, shaft, crown) lands. A low sine body that drops in pitch
  (120 -> 52 Hz), a short low-passed gravel crunch and a woody knock
  (band-passed noise around 450 Hz). Short (~0.26 s) because three play in
  a row; the cue randomizes pitch so the three landings differ.

Output: 44.1 kHz mono 16-bit wav, loud-part RMS -18 dBFS (peak capped at -4 dBFS).

Usage (repo root): python tools/audio/synth_tower_thud.py [out_dir]
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
SEED = 20261211
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
PEAK_DBFS = -4.0
TARGET_LOUD_RMS_DBFS = -18.0


def main() -> None:
    rng = np.random.default_rng(SEED)
    dur = 0.26
    t = np.arange(int(dur * SR)) / SR
    freq = 52.0 + (120.0 - 52.0) * np.exp(-t / 0.035)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * np.exp(-t / 0.075) * np.clip(t / 0.002, 0.0, 1.0)
    noise = rng.standard_normal(t.size)
    crunch = sosfilt(butter(2, 900, btype="lowpass", fs=SR, output="sos"), noise) * np.exp(-t / 0.028) * 1.6
    knock = sosfilt(butter(2, [320, 620], btype="bandpass", fs=SR, output="sos"), noise) * np.exp(-t / 0.018) * 2.2
    out = body + crunch + knock
    out = sosfilt(butter(2, 35, btype="highpass", fs=SR, output="sos"), out)
    out = np.tanh(1.5 * out / max(np.max(np.abs(out)), 1e-9))
    win = int(0.02 * SR)
    rms = np.sqrt(np.convolve(out ** 2, np.ones(win) / win, mode="same"))
    loud = rms[rms > 0.5 * rms.max()]
    gain = 10 ** (TARGET_LOUD_RMS_DBFS / 20) / np.sqrt(np.mean(loud ** 2))
    gain = min(gain, 10 ** (PEAK_DBFS / 20) / np.max(np.abs(out)))
    out *= gain
    fade = int(0.04 * SR)
    out[-fade:] *= np.linspace(1.0, 0.0, fade)
    pcm = np.clip(out * 32767, -32768, 32767).astype("<i2")
    path = f"{OUT_DIR}/tower_piece_thud.wav"
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(f"wrote {path}: {len(pcm) / SR:.2f} s, peak {20 * np.log10(np.max(np.abs(out))):.1f} dBFS")


if __name__ == "__main__":
    main()
