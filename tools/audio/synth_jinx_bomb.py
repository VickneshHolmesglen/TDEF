"""Synthesizes the saboteur's jinx bomb (assets/audio/sfx/tower_sabotaged.wav).

Built 2026-12-07 by the auto-improve agent (backlog "New monster roles",
slice 2: Goblin Saboteur). Pure numpy/scipy synthesis, no samples:

- Fuse (0-0.26 s): hissing high-passed noise with sparse spark crackles,
  swelling as it burns down.
- Pop (0.26 s): a short low thump (pitch drop 110 -> 45 Hz) under a dull
  noise burst, a small bomb rather than an explosion.
- Jam (0.28-0.95 s): a struck-metal clank (inharmonic partials, like a
  wrench in the gears) and a sputtering electric crackle that gates on and
  off and dies away: the tower seizing up.

Output: 44.1 kHz mono 16-bit wav, peak -4 dBFS, loud-part RMS -18 dBFS
(quieter than the horn/roar: several saboteurs can throw per wave).

Usage (repo root): python tools/audio/synth_jinx_bomb.py [out.wav]
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
SEED = 20261209
OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx/tower_sabotaged.wav"
PEAK_DBFS = -4.0
TARGET_LOUD_RMS_DBFS = -18.0
LENGTH_S = 1.05
POP_S = 0.26
CLANK_PARTIALS = [(523.0, 1.0, 0.35), (1371.0, 0.55, 0.22), (2207.0, 0.35, 0.14), (3120.0, 0.2, 0.09)]


def band(x: np.ndarray, lo: float, hi: float) -> np.ndarray:
    return sosfilt(butter(2, [lo, hi], btype="bandpass", fs=SR, output="sos"), x)


def main() -> None:
    rng = np.random.default_rng(SEED)
    n = int(LENGTH_S * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)

    # Fuse: hiss swelling toward the pop, plus sparse crackles
    fuse_env = np.where(t < POP_S, (t / POP_S) ** 1.5, 0.0)
    hiss = sosfilt(butter(2, 3500, btype="highpass", fs=SR, output="sos"), rng.standard_normal(n))
    clicks = (rng.random(n) < 0.0016).astype(float) * rng.uniform(0.5, 1.0, n)
    clicks = band(clicks, 1500, 6000) * 6.0
    out += (0.35 * hiss + clicks) * fuse_env

    # Pop: low thump with a falling pitch, under a dull noise burst
    tp = np.clip(t - POP_S, 0.0, None)
    on = (t >= POP_S).astype(float)
    freq = 45.0 + 65.0 * np.exp(-tp / 0.05)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    out += 1.3 * np.sin(phase) * np.exp(-tp / 0.11) * on
    burst = sosfilt(butter(2, 1400, btype="lowpass", fs=SR, output="sos"), rng.standard_normal(n))
    out += 0.9 * burst * np.exp(-tp / 0.045) * on

    # Jam: metal clank (inharmonic, slightly detuned) ...
    tc = np.clip(t - (POP_S + 0.02), 0.0, None)
    on_c = (t >= POP_S + 0.02).astype(float)
    for f, g, d in CLANK_PARTIALS:
        f2 = f * (1.0 + rng.uniform(-0.004, 0.004))
        out += 0.32 * g * np.sin(2 * np.pi * f2 * tc + rng.uniform(0, 6.28)) * np.exp(-tc / d) * on_c
    # ... and a sputtering crackle that gates on and off and dies away
    gate = np.zeros(n)
    pos = int((POP_S + 0.05) * SR)
    while pos < n:
        length = int(rng.uniform(0.02, 0.06) * SR)
        if rng.random() < 0.6:
            gate[pos:pos + length] = 1.0
        pos += length
    gate = sosfilt(butter(1, 60, btype="lowpass", fs=SR, output="sos"), gate)
    crackle = band(rng.standard_normal(n) * (rng.random(n) < 0.08), 1800, 5500) * 3.0
    sputter_env = np.exp(-np.clip(t - POP_S, 0.0, None) / 0.28) * (t >= POP_S + 0.05)
    out += 0.5 * crackle * gate * sputter_env

    out = sosfilt(butter(2, 35, btype="highpass", fs=SR, output="sos"), out)
    out = np.tanh(1.4 * out / max(np.max(np.abs(out)), 1e-9))
    win = int(0.05 * SR)
    rms = np.sqrt(np.convolve(out ** 2, np.ones(win) / win, mode="same"))
    loud = rms[rms > 0.5 * rms.max()]
    gain = 10 ** (TARGET_LOUD_RMS_DBFS / 20) / np.sqrt(np.mean(loud ** 2))
    gain = min(gain, 10 ** (PEAK_DBFS / 20) / np.max(np.abs(out)))
    out *= gain
    fade = int(0.05 * SR)
    out[-fade:] *= np.linspace(1.0, 0.0, fade)
    pcm = np.clip(out * 32767, -32768, 32767).astype("<i2")
    with wave.open(OUT, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(f"wrote {OUT}: {len(pcm) / SR:.2f} s, peak {20 * np.log10(np.max(np.abs(out))):.1f} dBFS")


if __name__ == "__main__":
    main()
