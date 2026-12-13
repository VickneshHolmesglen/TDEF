"""Synthesizes the two elemental-reaction cues (backlog 2026-12-13, elemental reactions slice 2).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples:

- elemental_reaction_combust.wav (~0.75 s): Combust. A rising "fwoosh" (band-passed
  noise whose band sweeps up over 0.15 s) into a deep boom (pitch-dropping sine plus
  low-passed noise rumble) with a crackle tail (sparse bright clicks).
- elemental_reaction_shatter.wav (~0.6 s): Shatter. A glassy crack: a hard bright
  transient, a cluster of high inharmonic pings that decay at different rates (ice
  shards), and a tinkle tail of tiny randomly timed pings.
- elemental_reaction_scald.wav (~0.7 s): Scald (slice 3). A soft low "fwump", then a
  bright steam hiss (high band-passed noise, fast attack, slow fade) with a sizzle of
  sparse crackles on top.

Output: 44.1 kHz mono 16-bit wav, loud-part RMS -18 dBFS (peak capped at -4 dBFS),
same loudness rules as synth_path_traps.py (whose helpers it reuses).

Usage (repo root): python tools/audio/synth_elemental_reactions.py [out_dir]
"""
import numpy as np
from scipy.signal import butter, sosfilt

from synth_path_traps import SR, band, decay, write

SEED = 20261214


def combust(rng: np.random.Generator) -> np.ndarray:
    length = 0.75
    n = int(SR * length)
    t = np.arange(n) / SR
    noise = rng.uniform(-1, 1, n)
    # Whoosh: noise through a band that sweeps 400 -> 2500 Hz over the first 0.15 s.
    whoosh = np.zeros(n)
    block = 256
    for start in range(0, n, block):
        mid = (start + block / 2) / SR
        centre = 400 + 2100 * min(mid / 0.15, 1.0)
        sos = butter(2, [centre * 0.6, centre * 1.4], btype="band", fs=SR, output="sos")
        whoosh[start:start + block] = sosfilt(sos, noise[start:start + block])
    whoosh *= np.clip(t / 0.12, 0, 1) * np.where(t < 0.16, 1.0, decay(t, 25.0, 0.16)) * 0.9
    boom_t = 0.14
    local = np.clip(t - boom_t, 0.0, None)
    freq = 45.0 + 120.0 * np.exp(-local * 18.0)
    boom = np.sin(2 * np.pi * np.cumsum(freq) / SR) * decay(t, 7.0, boom_t) * 1.3
    rumble = sosfilt(butter(2, 220, btype="low", fs=SR, output="sos"), noise) * decay(t, 6.0, boom_t) * 2.0
    density = 0.004 * decay(t, 5.0, 0.18)
    crackle = band((rng.random(n) < density) * rng.uniform(-1, 1, n), 2500, 8000) * 3.0
    return whoosh + boom + rumble + crackle


def shatter(rng: np.random.Generator) -> np.ndarray:
    length = 0.6
    n = int(SR * length)
    t = np.arange(n) / SR
    crack = band(rng.uniform(-1, 1, n), 2500, 12000) * decay(t, 180.0) * 1.8
    shards = np.zeros(n)
    for f, a, rate in [(2960, 1.0, 14.0), (4310, 0.8, 20.0), (5870, 0.6, 26.0),
                       (7240, 0.45, 32.0), (3550, 0.5, 11.0)]:
        shards += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * decay(t, rate, 0.003)
    shards *= 0.3
    tinkle = np.zeros(n)
    for _ in range(9):
        at = rng.uniform(0.06, 0.4)
        f = rng.uniform(5000, 9500)
        tinkle += np.sin(2 * np.pi * f * t) * decay(t, 60.0, at) * rng.uniform(0.15, 0.35)
    thump = np.sin(2 * np.pi * 140 * t) * decay(t, 40.0) * 0.4
    return crack + shards + tinkle + thump


def scald(rng: np.random.Generator) -> np.ndarray:
    length = 0.7
    n = int(SR * length)
    t = np.arange(n) / SR
    fwump = np.sin(2 * np.pi * (90 + 60 * np.exp(-t * 30)) * t) * decay(t, 22.0) * 0.6
    hiss_env = np.clip(t / 0.03, 0, 1) * decay(t, 4.5, 0.05)
    hiss = band(rng.uniform(-1, 1, n), 3000, 11000) * hiss_env * 1.4
    density = 0.006 * decay(t, 6.0, 0.02)
    sizzle = band((rng.random(n) < density) * rng.uniform(-1, 1, n), 4000, 12000) * 2.5
    return fwump + hiss + sizzle


def main() -> None:
    rng = np.random.default_rng(SEED)
    write("elemental_reaction_combust", combust(rng))
    write("elemental_reaction_shatter", shatter(rng))
    write("elemental_reaction_scald", scald(rng))


if __name__ == "__main__":
    main()
