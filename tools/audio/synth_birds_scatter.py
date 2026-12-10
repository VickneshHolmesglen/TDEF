"""Synthesizes the bird scatter flutter (living scenery, 2026-12-10).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples:

- birds_scatter.wav: a perched flock bursting up. Wing beats are short
  band-passed noise puffs (~1.2-3.5 kHz) at a fast, slowing flap rate from
  several overlapping birds, plus two or three quick chirps (sine sweeps
  around 3.5-5 kHz with a little vibrato). ~0.8 s, fading as they fly off.

Output: 44.1 kHz mono 16-bit wav, loud-part RMS -20 dBFS (peak capped at -5 dBFS).

Usage (repo root): python tools/audio/synth_birds_scatter.py [out_dir]
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
SEED = 20261210
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
PEAK_DBFS = -5.0
TARGET_LOUD_RMS_DBFS = -20.0


def main() -> None:
    rng = np.random.default_rng(SEED)
    dur = 0.85
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    band = butter(2, [1200, 3500], btype="bandpass", fs=SR, output="sos")
    for bird in range(4):
        start = rng.uniform(0.0, 0.12)
        rate = rng.uniform(14.0, 19.0)
        beat_t = start
        k = 0
        while beat_t < dur - 0.05:
            puff_len = int(0.03 * SR)
            i0 = int(beat_t * SR)
            i1 = min(n, i0 + puff_len)
            env = np.sin(np.linspace(0, np.pi, i1 - i0)) ** 2
            amp = np.exp(-(beat_t - start) / 0.35) * rng.uniform(0.7, 1.0)
            out[i0:i1] += rng.standard_normal(i1 - i0) * env * amp
            k += 1
            beat_t += 1.0 / (rate * (1.0 - 0.25 * min(1.0, k / 10)))
    out = sosfilt(band, out)
    for c in range(3):
        c0 = rng.uniform(0.02, 0.4)
        clen = rng.uniform(0.05, 0.09)
        i0, i1 = int(c0 * SR), int((c0 + clen) * SR)
        ct = np.arange(i1 - i0) / SR
        f0 = rng.uniform(3500, 4500)
        freq = f0 + 1200 * np.sin(np.pi * ct / clen) + 120 * np.sin(2 * np.pi * 55 * ct)
        chirp = np.sin(2 * np.pi * np.cumsum(freq) / SR) * np.sin(np.pi * ct / clen) ** 1.5
        out[i0:i1] += chirp * 0.35 * np.max(np.abs(out))
    out = np.tanh(1.2 * out / max(np.max(np.abs(out)), 1e-9))
    win = int(0.02 * SR)
    rms = np.sqrt(np.convolve(out ** 2, np.ones(win) / win, mode="same"))
    loud = rms[rms > 0.5 * rms.max()]
    gain = 10 ** (TARGET_LOUD_RMS_DBFS / 20) / np.sqrt(np.mean(loud ** 2))
    gain = min(gain, 10 ** (PEAK_DBFS / 20) / np.max(np.abs(out)))
    out *= gain
    fade = int(0.12 * SR)
    out[-fade:] *= np.linspace(1.0, 0.0, fade)
    pcm = np.clip(out * 32767, -32768, 32767).astype("<i2")
    path = f"{OUT_DIR}/birds_scatter.wav"
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(f"wrote {path}: {len(pcm) / SR:.2f} s, peak {20 * np.log10(np.max(np.abs(out))):.1f} dBFS")


if __name__ == "__main__":
    main()
