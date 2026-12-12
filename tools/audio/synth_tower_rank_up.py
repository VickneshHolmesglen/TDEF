"""Synthesizes the tower rank-up chime (tower veterancy, 2026-12-13).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples:

- tower_ranked_up.wav: a bright anvil "ting", then a quick rising three-note
  bell arpeggio (G5, C6, E6) with a soft brass-like body under the last
  note and a short shimmer tail. ~0.75 s; reads as a small promotion, not a
  level-up fanfare (the Hero's level-up owns that).

Output: 44.1 kHz mono 16-bit wav, loud-part RMS -20 dBFS (peak capped at -6 dBFS).

Usage (repo root): python tools/audio/synth_tower_rank_up.py [out_dir]
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
SEED = 20261213
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
PEAK_DBFS = -6.0
TARGET_LOUD_RMS_DBFS = -20.0
BELL_PARTIALS = [(1.0, 1.0, 0.32), (2.0, 0.4, 0.16), (3.01, 0.22, 0.09), (4.2, 0.1, 0.05)]
ANVIL_PARTIALS = [(1.0, 1.0, 0.05), (2.71, 0.6, 0.03), (5.13, 0.35, 0.02)]


def partials(t: np.ndarray, start: float, f0: float, gain: float, table: list) -> np.ndarray:
    local = np.clip(t - start, 0.0, None)
    on = t >= start
    attack = np.clip(local / 0.003, 0.0, 1.0)
    out = np.zeros_like(t)
    for ratio, amp, decay in table:
        out += amp * np.sin(2 * np.pi * f0 * ratio * local) * np.exp(-local / decay)
    return gain * out * attack * on


def brass(t: np.ndarray, start: float, f0: float, gain: float) -> np.ndarray:
    local = np.clip(t - start, 0.0, None)
    env = np.clip(local / 0.04, 0.0, 1.0) * np.exp(-local / 0.22) * (t >= start)
    out = np.zeros_like(t)
    for k in range(1, 7):
        out += np.sin(2 * np.pi * f0 * k * local) / k ** 1.3
    return gain * out * env


def main() -> None:
    rng = np.random.default_rng(SEED)
    dur = 0.78
    t = np.arange(int(dur * SR)) / SR
    tick = sosfilt(butter(2, [4000, 10000], btype="bandpass", fs=SR, output="sos"), rng.standard_normal(t.size))
    tick *= np.exp(-t / 0.004) * 0.4
    out = tick + partials(t, 0.0, 2637.0, 0.45, ANVIL_PARTIALS)
    for i, f in enumerate([783.99, 1046.5, 1318.5]):
        out += partials(t, 0.05 + 0.075 * i, f, 0.7 + 0.1 * i, BELL_PARTIALS)
    out += brass(t, 0.2, 523.25, 0.35)
    shimmer = sosfilt(butter(2, 7000, btype="highpass", fs=SR, output="sos"), rng.standard_normal(t.size))
    shimmer *= 0.04 * np.exp(-np.clip(t - 0.22, 0, None) / 0.18) * (t >= 0.22) * (1 + 0.5 * np.sin(2 * np.pi * 14 * t))
    out += shimmer
    out = sosfilt(butter(2, 140, btype="highpass", fs=SR, output="sos"), out)
    out = np.tanh(1.2 * out / max(np.max(np.abs(out)), 1e-9))
    win = int(0.02 * SR)
    rms = np.sqrt(np.convolve(out ** 2, np.ones(win) / win, mode="same"))
    loud = rms[rms > 0.5 * rms.max()]
    gain = 10 ** (TARGET_LOUD_RMS_DBFS / 20) / np.sqrt(np.mean(loud ** 2))
    gain = min(gain, 10 ** (PEAK_DBFS / 20) / np.max(np.abs(out)))
    out *= gain
    fade = int(0.06 * SR)
    out[-fade:] *= np.linspace(1.0, 0.0, fade)
    pcm = np.clip(out * 32767, -32768, 32767).astype("<i2")
    path = f"{OUT_DIR}/tower_ranked_up.wav"
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(f"wrote {path}: {len(pcm) / SR:.2f} s, peak {20 * np.log10(np.max(np.abs(out))):.1f} dBFS")


if __name__ == "__main__":
    main()
