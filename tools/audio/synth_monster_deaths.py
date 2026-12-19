"""Synthesizes per-family monster death sounds (monster sounds slice 1, 2026-12-20).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples. One
family per UnitModel3D gait (AudioCueDispatcher.monster_sound_family), three
variants each (monster_died_<family>_v1..v3.wav):

- march (goblins and other two-legged walkers): a short throaty yelp, a buzzy
  glottal pulse falling in pitch through "ah" -> "uh" formants, then a light
  body thump.
- stomp (brutes, trolls, colossi): a deep falling groan and a heavy body crash
  (sub thud plus gravel crunch).
- hop (slimes and sacs): a wet splat: a resonant bloop dropping in pitch, a
  squelchy noise burst and a few popping bubbles.
- scurry (small critters): a high squeak that rises then drops, and a tiny
  pat on the ground.
- flutter (flyers): a papery wing flurry dying away under a thin wavering
  screech.

Output: 44.1 kHz mono 16-bit wav, peak -4 dBFS.

Usage (repo root): python tools/audio/synth_monster_deaths.py [out_dir]
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
SEED = 20261220
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
PEAK_DBFS = -4.0
VARIANTS = 3


def band(x: np.ndarray, lo: float, hi: float, order: int = 2) -> np.ndarray:
    sos = butter(order, [lo, hi], btype="band", fs=SR, output="sos")
    return sosfilt(sos, x)


def low(x: np.ndarray, hz: float) -> np.ndarray:
    sos = butter(4, hz, btype="low", fs=SR, output="sos")
    return sosfilt(sos, x)


def finish(out: np.ndarray, path: str) -> None:
    fade = min(int(0.03 * SR), out.size)
    out[-fade:] *= np.linspace(1.0, 0.0, fade)
    out = out / max(np.max(np.abs(out)), 1e-9) * (10.0 ** (PEAK_DBFS / 20.0))
    pcm = (out * 32767.0).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def sweep_phase(f0: np.ndarray) -> np.ndarray:
    return 2.0 * np.pi * np.cumsum(f0) / SR


def env(n: int, attack: float, decay: float) -> np.ndarray:
    t = np.arange(n) / SR
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    return a * np.exp(-np.maximum(t - attack, 0.0) / decay)


def thud(n: int, start: float, f_hi: float, f_lo: float, decay: float) -> np.ndarray:
    out = np.zeros(n)
    i = int(start * SR)
    m = n - i
    t = np.arange(m) / SR
    f = f_lo + (f_hi - f_lo) * np.exp(-t / 0.04)
    out[i:] = np.sin(sweep_phase(f)) * np.exp(-t / decay)
    return out


def voice(n: int, f_start: float, f_end: float, formants: list, rng: np.random.Generator,
          rough: float) -> np.ndarray:
    """A glottal-ish pulse train gliding f_start -> f_end, shaped by vowel formants."""
    t = np.arange(n) / SR
    f0 = f_end + (f_start - f_end) * np.exp(-t / (0.35 * n / SR))
    f0 *= 1.0 + rough * 0.04 * np.sin(2.0 * np.pi * 31.0 * t + rng.uniform(0, 6.28))
    phase = sweep_phase(f0)
    saw = 2.0 * ((phase / (2.0 * np.pi)) % 1.0) - 1.0
    saw += rough * 0.3 * rng.standard_normal(n)
    out = np.zeros(n)
    for lo, hi, gain in formants:
        out += band(saw, lo, hi) * gain
    return out


def march(rng: np.random.Generator) -> np.ndarray:
    length = rng.uniform(0.42, 0.52)
    n = int(length * SR)
    pitch = rng.uniform(0.88, 1.15)
    v = voice(n, 420.0 * pitch, 170.0 * pitch,
              [(600.0, 1000.0, 1.0), (1100.0, 1500.0, 0.6), (2300.0, 2900.0, 0.25)], rng, 1.0)
    v *= env(n, 0.01, 0.13)
    fall = rng.uniform(0.24, 0.3)
    body = thud(n, fall, 140.0, 60.0, 0.06) * 0.5
    i = int(fall * SR)
    grit = np.zeros(n)
    grit[i:] = low(rng.standard_normal(n - i), 1200.0) * env(n - i, 0.002, 0.03) * 0.25
    return v + body + grit


def stomp(rng: np.random.Generator) -> np.ndarray:
    length = rng.uniform(0.85, 1.0)
    n = int(length * SR)
    pitch = rng.uniform(0.85, 1.1)
    v = voice(n, 150.0 * pitch, 62.0 * pitch,
              [(250.0, 500.0, 1.0), (600.0, 900.0, 0.5), (1400.0, 1900.0, 0.15)], rng, 1.6)
    v *= env(n, 0.04, 0.3)
    fall = rng.uniform(0.42, 0.5)
    crash = thud(n, fall, 90.0, 34.0, 0.22) * 1.1
    i = int(fall * SR)
    gravel = np.zeros(n)
    g = low(rng.standard_normal(n - i), 900.0) * env(n - i, 0.003, 0.12)
    gravel[i:] = g * 0.6
    return v * 0.9 + crash + gravel


def hop(rng: np.random.Generator) -> np.ndarray:
    length = rng.uniform(0.38, 0.46)
    n = int(length * SR)
    t = np.arange(n) / SR
    f = 140.0 + rng.uniform(450.0, 650.0) * np.exp(-t / 0.05)
    bloop = np.sin(sweep_phase(f)) * env(n, 0.004, 0.09)
    splat = band(rng.standard_normal(n), 300.0, 2500.0) * env(n, 0.002, 0.05) * 0.8
    out = bloop + splat
    for _ in range(rng.integers(3, 6)):
        s = rng.uniform(0.06, length - 0.06)
        i = int(s * SR)
        m = int(0.04 * SR)
        tb = np.arange(m) / SR
        fb = rng.uniform(500.0, 1100.0) * (1.0 + 2.5 * tb / 0.04)
        out[i:i + m] += np.sin(sweep_phase(fb)) * np.exp(-tb / 0.01) * rng.uniform(0.15, 0.35)
    return out


def scurry(rng: np.random.Generator) -> np.ndarray:
    length = rng.uniform(0.26, 0.32)
    n = int(length * SR)
    t = np.arange(n) / SR
    peak = rng.uniform(2000.0, 2600.0)
    f = np.interp(t, [0.0, 0.05, 0.18, length], [1300.0, peak, 900.0, 800.0])
    f *= 1.0 + 0.03 * np.sin(2.0 * np.pi * 45.0 * t)
    squeak = (np.sin(sweep_phase(f)) + 0.3 * np.sin(2.0 * sweep_phase(f))) * env(n, 0.006, 0.07)
    pat = thud(n, rng.uniform(0.15, 0.19), 260.0, 120.0, 0.03) * 0.4
    return squeak + pat


def flutter(rng: np.random.Generator) -> np.ndarray:
    length = rng.uniform(0.6, 0.72)
    n = int(length * SR)
    t = np.arange(n) / SR
    beat = rng.uniform(26.0, 34.0) * np.exp(-t / 0.5)
    flap = np.clip(np.sin(sweep_phase(beat)), 0.0, 1.0) ** 3
    wings = band(rng.standard_normal(n), 600.0, 4500.0) * flap * np.exp(-t / 0.25) * 0.7
    f = np.interp(t, [0.0, 0.08, length], [rng.uniform(1900.0, 2300.0), 1700.0, 1000.0])
    f *= 1.0 + 0.05 * np.sin(2.0 * np.pi * 9.0 * t)
    cry = band(np.sin(sweep_phase(f)) + 0.4 * np.sin(3.0 * sweep_phase(f)), 800.0, 6000.0)
    cry *= env(n, 0.01, 0.16) * 0.6
    return wings + cry


FAMILIES = {
    "march": march,
    "stomp": stomp,
    "hop": hop,
    "scurry": scurry,
    "flutter": flutter,
}


def main() -> None:
    rng = np.random.default_rng(SEED)
    for family, make in FAMILIES.items():
        for v in range(1, VARIANTS + 1):
            finish(make(rng), f"{OUT_DIR}/monster_died_{family}_v{v}.wav")


if __name__ == "__main__":
    main()
