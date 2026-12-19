"""Synthesizes per-family monster grunts and pained yelps (monster sounds slice 2, 2026-12-20).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples; the
helpers (voice, env, thud, band, finish) come from synth_monster_deaths.py so
the vocals sit in the same timbre as the death sounds. Same five families
(AudioCueDispatcher.monster_sound_family), three variants each:

monster_grunt_<family>_v1..v3.wav: an attack landing on the hero, short and
punchy, rising effort rather than the falling death cry.
- march: a clipped "hup!" bark.
- stomp: a deep chesty "hrrah" with a little growl.
- hop: a gloopy "blorp" with a wet slap.
- scurry: a sharp chitter, two quick chirps.
- flutter: a wing snap and a short hiss-shriek.

monster_hurt_<family>_v1..v3.wav: a heavy hit that doesn't kill, a quick
pained yelp, higher and shorter than the grunt.
- march: "ow"-like yip gliding up then down.
- stomp: a low bellow grunt of pain.
- hop: a jelly wobble, a squelch with a quivering pitch.
- scurry: a squeal.
- flutter: a startled squawk.

Output: 44.1 kHz mono 16-bit wav, peak -4 dBFS.

Usage (repo root): python tools/audio/synth_monster_vocals.py [out_dir]
"""
import sys

import numpy as np

from synth_monster_deaths import SR, band, env, finish, sweep_phase, thud, voice

SEED = 20261221
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
VARIANTS = 3


def rising_voice(n: int, f_start: float, f_peak: float, f_end: float, peak_at: float,
                 formants: list, rng: np.random.Generator, rough: float) -> np.ndarray:
    """voice() with a rise-then-fall pitch contour (effort, not dying)."""
    t = np.arange(n) / SR
    length = n / SR
    f0 = np.interp(t, [0.0, peak_at, length], [f_start, f_peak, f_end])
    f0 *= 1.0 + rough * 0.04 * np.sin(2.0 * np.pi * 29.0 * t + rng.uniform(0, 6.28))
    phase = sweep_phase(f0)
    saw = 2.0 * ((phase / (2.0 * np.pi)) % 1.0) - 1.0
    saw += rough * 0.3 * rng.standard_normal(n)
    out = np.zeros(n)
    for lo, hi, gain in formants:
        out += band(saw, lo, hi) * gain
    return out


# --- grunts -----------------------------------------------------------------

def grunt_march(rng: np.random.Generator) -> np.ndarray:
    n = int(rng.uniform(0.16, 0.2) * SR)
    p = rng.uniform(0.9, 1.12)
    v = rising_voice(n, 220.0 * p, 330.0 * p, 250.0 * p, 0.05,
                     [(500.0, 900.0, 1.0), (1000.0, 1400.0, 0.5), (2300.0, 2800.0, 0.2)], rng, 1.0)
    return v * env(n, 0.006, 0.06)


def grunt_stomp(rng: np.random.Generator) -> np.ndarray:
    n = int(rng.uniform(0.3, 0.36) * SR)
    p = rng.uniform(0.88, 1.08)
    v = rising_voice(n, 80.0 * p, 125.0 * p, 95.0 * p, 0.09,
                     [(220.0, 480.0, 1.0), (550.0, 850.0, 0.55), (1300.0, 1800.0, 0.15)], rng, 1.8)
    return v * env(n, 0.02, 0.12) + thud(n, 0.0, 110.0, 45.0, 0.08) * 0.35


def grunt_hop(rng: np.random.Generator) -> np.ndarray:
    n = int(rng.uniform(0.18, 0.22) * SR)
    t = np.arange(n) / SR
    f = 180.0 + rng.uniform(250.0, 380.0) * np.sin(np.pi * np.clip(t / 0.12, 0.0, 1.0))
    blorp = np.sin(sweep_phase(f)) * env(n, 0.01, 0.07)
    slap = band(rng.standard_normal(n), 400.0, 2200.0) * env(n, 0.002, 0.025) * 0.6
    return blorp + slap


def grunt_scurry(rng: np.random.Generator) -> np.ndarray:
    n = int(rng.uniform(0.15, 0.18) * SR)
    out = np.zeros(n)
    for start in (0.0, rng.uniform(0.06, 0.08)):
        i = int(start * SR)
        m = min(int(0.06 * SR), n - i)
        t = np.arange(m) / SR
        f = rng.uniform(2400.0, 3000.0) * (1.0 - 0.25 * t / 0.06)
        out[i:i + m] += (np.sin(sweep_phase(f)) + 0.25 * np.sin(2.0 * sweep_phase(f))) * env(m, 0.003, 0.02)
    return out


def grunt_flutter(rng: np.random.Generator) -> np.ndarray:
    n = int(rng.uniform(0.22, 0.26) * SR)
    t = np.arange(n) / SR
    snap = band(rng.standard_normal(n), 900.0, 5000.0) * env(n, 0.002, 0.03) * 0.9
    hiss = band(rng.standard_normal(n), 2500.0, 7000.0) * env(n, 0.02, 0.08) * 0.35
    f = np.interp(t, [0.0, 0.05, n / SR], [1500.0, rng.uniform(2100.0, 2500.0), 1800.0])
    cry = band(np.sin(sweep_phase(f)) + 0.4 * np.sin(3.0 * sweep_phase(f)), 900.0, 6000.0) * env(n, 0.01, 0.07) * 0.5
    return snap + hiss + cry


# --- pained yelps -----------------------------------------------------------

def hurt_march(rng: np.random.Generator) -> np.ndarray:
    n = int(rng.uniform(0.2, 0.24) * SR)
    p = rng.uniform(0.9, 1.15)
    v = rising_voice(n, 380.0 * p, 560.0 * p, 300.0 * p, 0.04,
                     [(700.0, 1100.0, 1.0), (1200.0, 1700.0, 0.6), (2500.0, 3100.0, 0.25)], rng, 0.7)
    return v * env(n, 0.004, 0.07)


def hurt_stomp(rng: np.random.Generator) -> np.ndarray:
    n = int(rng.uniform(0.32, 0.38) * SR)
    p = rng.uniform(0.88, 1.1)
    v = voice(n, 170.0 * p, 85.0 * p, [(260.0, 520.0, 1.0), (620.0, 950.0, 0.5), (1400.0, 1900.0, 0.15)], rng, 1.5)
    return v * env(n, 0.01, 0.12)


def hurt_hop(rng: np.random.Generator) -> np.ndarray:
    n = int(rng.uniform(0.24, 0.28) * SR)
    t = np.arange(n) / SR
    f = (320.0 + rng.uniform(80.0, 140.0) * np.exp(-t / 0.08)) * (1.0 + 0.12 * np.sin(2.0 * np.pi * 22.0 * t))
    wobble = np.sin(sweep_phase(f)) * env(n, 0.005, 0.09)
    squelch = band(rng.standard_normal(n), 250.0, 1800.0) * env(n, 0.003, 0.04) * 0.5
    return wobble + squelch


def hurt_scurry(rng: np.random.Generator) -> np.ndarray:
    n = int(rng.uniform(0.14, 0.17) * SR)
    t = np.arange(n) / SR
    f = np.interp(t, [0.0, 0.03, n / SR], [2200.0, rng.uniform(3000.0, 3400.0), 2600.0])
    f *= 1.0 + 0.04 * np.sin(2.0 * np.pi * 60.0 * t)
    return (np.sin(sweep_phase(f)) + 0.3 * np.sin(2.0 * sweep_phase(f))) * env(n, 0.003, 0.045)


def hurt_flutter(rng: np.random.Generator) -> np.ndarray:
    n = int(rng.uniform(0.18, 0.22) * SR)
    t = np.arange(n) / SR
    f = np.interp(t, [0.0, 0.02, n / SR], [rng.uniform(2300.0, 2700.0), 2900.0, 1600.0])
    rasp = 1.0 + 0.3 * np.sign(np.sin(2.0 * np.pi * 70.0 * t))
    cry = band((np.sin(sweep_phase(f)) + 0.5 * np.sin(3.0 * sweep_phase(f))) * rasp, 900.0, 7000.0)
    flap = band(rng.standard_normal(n), 700.0, 4000.0) * env(n, 0.002, 0.03) * 0.5
    return cry * env(n, 0.004, 0.06) + flap


SOUNDS = {
    "grunt": {"march": grunt_march, "stomp": grunt_stomp, "hop": grunt_hop,
              "scurry": grunt_scurry, "flutter": grunt_flutter},
    "hurt": {"march": hurt_march, "stomp": hurt_stomp, "hop": hurt_hop,
             "scurry": hurt_scurry, "flutter": hurt_flutter},
}


def main() -> None:
    rng = np.random.default_rng(SEED)
    for kind, families in SOUNDS.items():
        for family, make in families.items():
            for v in range(1, VARIANTS + 1):
                finish(make(rng), f"{OUT_DIR}/monster_{kind}_{family}_v{v}.wav")


if __name__ == "__main__":
    main()
