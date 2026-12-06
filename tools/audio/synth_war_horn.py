"""Synthesizes the wave-start war horn (assets/audio/sfx/wave_started.wav).

Built 2026-12-07 by the auto-improve agent to replace the placeholder Kenney
jingle (backlog "Wave start", slice 2). Pure numpy/scipy synthesis, no samples:

- Two blasts: a short low call (G2) then a long held note a fourth up (C3)
  that sags slightly as the player runs out of breath.
- Brass tone: additive band-limited sawtooth whose upper harmonics open up
  with loudness (brass gets brighter as it gets louder), plus a detuned
  second horn and a soft sub-octave for weight.
- Lip scoop: each blast starts ~70 cents flat and slides up into pitch.
- Breath: band-passed noise riding the envelope.
- Space: a short synthetic hall (decaying filtered noise impulse response).

Output: 44.1 kHz mono 16-bit wav, peak -3 dBFS, then gain-matched to the old
jingle's loudness (RMS of the loud part) so the mix balance stays the same.

Usage (repo root): python tools/audio/synth_war_horn.py [out.wav]
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

SR = 44100
SEED = 20261207
OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx/wave_started.wav"
PEAK_DBFS = -3.0
TARGET_LOUD_RMS_DBFS = -14.1  # old jingle's loud-part RMS, measured: keeps the mix balance

# (start s, length s, frequency Hz, end sag in cents)
BLASTS = [
    (0.00, 0.42, 98.00, -10.0),   # G2, short call
    (0.52, 1.55, 130.81, -35.0),  # C3, long answer
]
ATTACK_S = 0.09
RELEASE_S = 0.22
SCOOP_CENTS = -70.0
SCOOP_S = 0.09
VIBRATO_HZ = 5.2
VIBRATO_CENTS = 9.0
TAIL_S = 0.8


def envelope(n: int) -> np.ndarray:
    t = np.arange(n) / SR
    a = np.clip(t / ATTACK_S, 0.0, 1.0) ** 1.6
    r = np.clip((n / SR - t) / RELEASE_S, 0.0, 1.0) ** 1.3
    swell = 0.85 + 0.15 * np.clip(t / 0.5, 0.0, 1.0)  # breath pushes harder after the attack
    return a * r * swell


def blast(length: float, freq: float, sag_cents: float, rng: np.random.Generator) -> np.ndarray:
    n = int(length * SR)
    t = np.arange(n) / SR
    env = envelope(n)
    cents = SCOOP_CENTS * np.exp(-t / SCOOP_S * 3.0)
    cents += sag_cents * np.clip((t - length * 0.6) / (length * 0.4), 0.0, 1.0)
    vib_depth = VIBRATO_CENTS * np.clip((t - 0.25) / 0.3, 0.0, 1.0)
    cents += vib_depth * np.sin(2 * np.pi * VIBRATO_HZ * t)
    out = np.zeros(n)
    for voice_cents, voice_gain, mult in ((0.0, 1.0, 1.0), (7.0, 0.55, 1.0), (-4.0, 0.35, 0.5)):
        f = freq * mult * 2.0 ** ((cents + voice_cents) / 1200.0)
        phase = 2 * np.pi * np.cumsum(f) / SR
        nmax = int(7000 / (freq * mult))
        for h in range(1, nmax + 1):
            # brightness: harmonic h fades in as the envelope rises
            bright = np.exp(-h / (2.0 + 16.0 * env))
            out += voice_gain * bright * np.sin(h * phase) / h
    breath = rng.standard_normal(n)
    breath = sosfilt(butter(2, [700, 2600], btype="bandpass", fs=SR, output="sos"), breath)
    out = out * env + 0.05 * breath * env
    return out


def hall_ir(rng: np.random.Generator) -> np.ndarray:
    n = int(1.4 * SR)
    t = np.arange(n) / SR
    ir = rng.standard_normal(n) * np.exp(-t / 0.35)
    ir = sosfilt(butter(2, 2500, btype="lowpass", fs=SR, output="sos"), ir)
    ir[: int(0.02 * SR)] = 0.0  # pre-delay
    return ir / np.sqrt(np.sum(ir ** 2))


def main() -> None:
    rng = np.random.default_rng(SEED)
    total = max(s + l for s, l, _, _ in BLASTS) + TAIL_S
    dry = np.zeros(int(total * SR))
    for start, length, freq, sag in BLASTS:
        b = blast(length, freq, sag, rng)
        i = int(start * SR)
        dry[i : i + len(b)] += b
    dry = sosfilt(butter(2, 40, btype="highpass", fs=SR, output="sos"), dry)
    dry = sosfilt(butter(2, 6000, btype="lowpass", fs=SR, output="sos"), dry)
    wet = fftconvolve(dry, hall_ir(rng))[: len(dry)]
    mix = dry + 0.22 * wet * np.max(np.abs(dry)) / max(np.max(np.abs(wet)), 1e-9)
    # gain: loud-part RMS to the target, never above the peak ceiling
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
