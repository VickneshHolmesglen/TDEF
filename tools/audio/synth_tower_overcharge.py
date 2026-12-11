"""Synthesizes the tower Overcharge cue (backlog 2026-12-12).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples:

- tower_overcharged.wav (~0.75 s): a power surge as a tower starts firing at
  double rate. A sawtooth hum that sweeps up (110 -> 440 Hz) through a
  resonant band-pass, a bright sine "charge" whine rising an octave above
  it, and a burst of electric crackle (sparse clicks through a high-pass)
  that peaks with the sweep, then a short shimmering tail.

Output: 44.1 kHz mono 16-bit wav, loud-part RMS -18 dBFS (peak capped at -4 dBFS).

Usage (repo root): python tools/audio/synth_tower_overcharge.py [out_dir]
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
SEED = 20261212
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
PEAK_DBFS = -4.0
TARGET_LOUD_RMS_DBFS = -18.0
LENGTH = 0.75


def envelope(t: np.ndarray, attack: float, hold: float, release: float) -> np.ndarray:
    env = np.clip(t / attack, 0.0, 1.0)
    tail = np.clip(1.0 - (t - attack - hold) / release, 0.0, 1.0)
    return env * np.where(t > attack + hold, tail, 1.0)


def main() -> None:
    rng = np.random.default_rng(SEED)
    n = int(SR * LENGTH)
    t = np.arange(n) / SR
    sweep_t = np.clip(t / 0.45, 0.0, 1.0)
    # Exponential pitch sweep 110 -> 440 Hz over 0.45 s, then holds.
    freq = 110.0 * (4.0 ** sweep_t)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    saw = 2.0 * ((phase / (2 * np.pi)) % 1.0) - 1.0
    hum = sosfilt(butter(2, [180, 2400], btype="band", fs=SR, output="sos"), saw)
    hum *= envelope(t, 0.04, 0.4, 0.3)
    whine = np.sin(2 * phase) * 0.35 * envelope(t, 0.15, 0.3, 0.3)
    # Crackle: sparse random clicks, denser toward the sweep's peak.
    density = 0.004 + 0.03 * np.exp(-((t - 0.42) / 0.12) ** 2)
    clicks = (rng.random(n) < density) * rng.uniform(-1.0, 1.0, n)
    crackle = sosfilt(butter(2, 2500, btype="high", fs=SR, output="sos"), clicks) * 3.0
    crackle *= envelope(t, 0.1, 0.45, 0.2)
    # Shimmer tail: a fading high chord.
    shimmer = (np.sin(2 * np.pi * 880 * t) + 0.6 * np.sin(2 * np.pi * 1320 * t)) * 0.18
    shimmer *= np.clip((t - 0.35) / 0.08, 0.0, 1.0) * np.exp(-np.clip(t - 0.43, 0.0, None) * 9.0)
    mix = hum + whine + crackle + shimmer
    mix *= np.clip((LENGTH - t) / 0.03, 0.0, 1.0)  # no click at the end
    loud = np.abs(mix) > 0.1 * np.max(np.abs(mix))
    rms = np.sqrt(np.mean(mix[loud] ** 2))
    mix *= 10 ** (TARGET_LOUD_RMS_DBFS / 20) / rms
    peak = np.max(np.abs(mix))
    cap = 10 ** (PEAK_DBFS / 20)
    if peak > cap:
        mix *= cap / peak
    data = (mix * 32767).astype(np.int16)
    with wave.open(f"{OUT_DIR}/tower_overcharged.wav", "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(SR)
        out.writeframes(data.tobytes())
    print(f"wrote {OUT_DIR}/tower_overcharged.wav ({n / SR:.2f} s)")


if __name__ == "__main__":
    main()
