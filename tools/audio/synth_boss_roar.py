"""Synthesizes the boss phase-2 roar (assets/audio/sfx/boss_phase_changed.wav).

Built 2026-12-07 by the auto-improve agent (backlog "Boss phases"). Pure
numpy/scipy synthesis, no samples:

- Throat: a low pulse train (~95 Hz rising to ~120 Hz, then sagging to ~70 Hz)
  with random pitch jitter, so it growls instead of humming.
- Vocal tract: the pulse train and a noise "breath" pass through three
  band-pass formants that open up at the peak (an "aa" shape), then close.
- Grit: soft-clip saturation and a slow amplitude flutter (vocal fry).
- Space: the same short synthetic hall as the war horn.

Output: 44.1 kHz mono 16-bit wav, peak -3 dBFS, loud-part RMS matched to the
war horn so the two sit together in the mix.

Usage (repo root): python tools/audio/synth_boss_roar.py [out.wav]
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

SR = 44100
SEED = 20261208
OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx/boss_phase_changed.wav"
PEAK_DBFS = -3.0
TARGET_LOUD_RMS_DBFS = -14.1  # war horn's loud-part target
LENGTH_S = 1.5
TAIL_S = 0.6
# (time s, pitch Hz) breakpoints of the throat pitch
PITCH = [(0.0, 90.0), (0.35, 120.0), (0.9, 105.0), (1.5, 68.0)]
# formant centre Hz, bandwidth Hz, gain
FORMANTS = [(650.0, 260.0, 1.0), (1100.0, 300.0, 0.6), (2500.0, 500.0, 0.25)]


def envelope(n: int) -> np.ndarray:
    t = np.arange(n) / SR
    attack = np.clip(t / 0.12, 0.0, 1.0) ** 1.5
    decay = np.clip((LENGTH_S - t) / 0.7, 0.0, 1.0) ** 1.4
    swell = 0.7 + 0.3 * np.exp(-((t - 0.45) / 0.3) ** 2)
    return attack * decay * swell


def throat(n: int, rng: np.random.Generator) -> np.ndarray:
    t = np.arange(n) / SR
    pts = np.array(PITCH)
    f = np.interp(t, pts[:, 0], pts[:, 1])
    jitter = sosfilt(butter(2, 30, btype="lowpass", fs=SR, output="sos"), rng.standard_normal(n))
    f *= 1.0 + 0.6 * jitter / max(np.max(np.abs(jitter)), 1e-9) * 0.12
    phase = np.cumsum(f) / SR
    # narrow pulse train: rich in harmonics like a glottal source
    saw = (phase % 1.0)
    pulse = np.exp(-saw * 9.0) - 0.11
    return pulse


def formant_filter(x: np.ndarray, openness: np.ndarray) -> np.ndarray:
    out = np.zeros_like(x)
    for centre, bw, gain in FORMANTS:
        # two fixed bands (closed / open mouth) cross-faded by openness
        lo = sosfilt(butter(2, [centre * 0.6 - bw / 2, centre * 0.6 + bw / 2], btype="bandpass", fs=SR, output="sos"), x)
        hi = sosfilt(butter(2, [centre - bw / 2, centre + bw / 2], btype="bandpass", fs=SR, output="sos"), x)
        out += gain * ((1.0 - openness) * lo + openness * hi)
    return out


def hall_ir(rng: np.random.Generator) -> np.ndarray:
    n = int(1.4 * SR)
    t = np.arange(n) / SR
    ir = rng.standard_normal(n) * np.exp(-t / 0.35)
    ir = sosfilt(butter(2, 2500, btype="lowpass", fs=SR, output="sos"), ir)
    ir[: int(0.02 * SR)] = 0.0
    return ir / np.sqrt(np.sum(ir ** 2))


def main() -> None:
    rng = np.random.default_rng(SEED)
    n = int(LENGTH_S * SR)
    t = np.arange(n) / SR
    env = envelope(n)
    openness = np.clip(np.exp(-((t - 0.5) / 0.4) ** 2), 0.0, 1.0)
    source = throat(n, rng) + 0.35 * rng.standard_normal(n)
    voiced = formant_filter(source, openness)
    body = sosfilt(butter(2, 220, btype="lowpass", fs=SR, output="sos"), throat(n, rng)) * 1.2
    flutter = 1.0 + 0.25 * np.sin(2 * np.pi * 23.0 * t + 2.0 * np.sin(2 * np.pi * 3.0 * t))
    dry = (voiced + body) * env * flutter
    dry = np.tanh(2.5 * dry / max(np.max(np.abs(dry)), 1e-9))  # saturate for grit
    dry = np.concatenate([dry, np.zeros(int(TAIL_S * SR))])
    dry = sosfilt(butter(2, 45, btype="highpass", fs=SR, output="sos"), dry)
    dry = sosfilt(butter(2, 7000, btype="lowpass", fs=SR, output="sos"), dry)
    wet = fftconvolve(dry, hall_ir(rng))[: len(dry)]
    mix = dry + 0.25 * wet * np.max(np.abs(dry)) / max(np.max(np.abs(wet)), 1e-9)
    win = int(0.05 * SR)
    rms = np.sqrt(np.convolve(mix ** 2, np.ones(win) / win, mode="same"))
    loud = rms[rms > 0.5 * rms.max()]
    gain = 10 ** (TARGET_LOUD_RMS_DBFS / 20) / np.sqrt(np.mean(loud ** 2))
    gain = min(gain, 10 ** (PEAK_DBFS / 20) / np.max(np.abs(mix)))
    mix *= gain
    fade = int(0.05 * SR)
    mix[-fade:] *= np.linspace(1.0, 0.0, fade)
    pcm = np.clip(mix * 32767, -32768, 32767).astype("<i2")
    with wave.open(OUT, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(f"wrote {OUT}: {len(pcm) / SR:.2f} s, peak {20 * np.log10(np.max(np.abs(mix))):.1f} dBFS")


if __name__ == "__main__":
    main()
