"""Synthesizes heavy footfalls for the stomp family (monster sounds slice 3, 2026-12-20).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples; the
helpers come from synth_monster_deaths.py so the footfalls share the death and
vocal timbre. Only the STOMP gait (brutes, elites, bosses,
AudioCueDispatcher.monster_sound_family) gets footsteps, so big monsters are
heard coming while the small fry stay quiet.

monster_footstep_stomp_v1..v3.wav: a low sub thump (pitch dropping 95 -> 38 Hz),
a short earthy body knock and a gravel crunch tail, about 0.32 s.

Output: 44.1 kHz mono 16-bit wav, peak -4 dBFS.

Usage (repo root): python tools/audio/synth_monster_footsteps.py [out_dir]
"""
import sys

import numpy as np

from synth_monster_deaths import SR, band, env, finish, low, thud

SEED = 20261222
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
VARIANTS = 3


def footstep_stomp(rng: np.random.Generator) -> np.ndarray:
    n = int(rng.uniform(0.3, 0.34) * SR)
    p = rng.uniform(0.9, 1.1)
    sub = thud(n, 0.0, 95.0 * p, 38.0 * p, 0.11)
    knock = low(rng.standard_normal(n), 420.0) * env(n, 0.002, 0.03) * 0.8
    crunch = np.zeros(n)
    i = int(rng.uniform(0.012, 0.02) * SR)
    m = n - i
    grains = rng.standard_normal(m) * (rng.random(m) < 0.08)
    crunch[i:] = band(grains, 900.0, 4200.0) * env(m, 0.004, 0.05) * 0.5
    return sub + knock + crunch


def main() -> None:
    rng = np.random.default_rng(SEED)
    for v in range(1, VARIANTS + 1):
        finish(footstep_stomp(rng), f"{OUT_DIR}/monster_footstep_stomp_v{v}.wav")


if __name__ == "__main__":
    main()
