"""Synthesizes the failing gate's heartbeat (2027-01-02). Pure numpy/scipy, no samples.

gate_heartbeat.wav: two soft drum-like thuds, the second lower and quieter. An
overtone around 150 Hz keeps it audible on small speakers.

Output: 44.1 kHz mono 16-bit wav, levelled like the tower shots.

Usage (repo root): python tools/audio/synth_gate_heartbeat.py [out_dir]
"""
import numpy as np

from synth_monster_deaths import SR, band, env, thud
from synth_tower_shots import OUT_DIR, finish, noise, secs

SEED = 20270102
LENGTH_S = 0.55
SECOND_AT_S = 0.2


def beat(n: int, start: float, pitch: float, rng: np.random.Generator) -> np.ndarray:
    out = thud(n, start, 105.0 * pitch, 54.0 * pitch, 0.075)
    out += 0.55 * thud(n, start, 230.0 * pitch, 150.0 * pitch, 0.045)
    i = secs(start)
    out[i:] += 0.10 * band(noise(n - i, rng), 200.0, 700.0) * env(n - i, 0.003, 0.02)
    ramp = secs(0.004)
    out[i:i + ramp] *= np.linspace(0.0, 1.0, ramp)
    return out


if __name__ == "__main__":
    generator = np.random.default_rng(SEED)
    length = secs(LENGTH_S)
    finish(beat(length, 0.0, 1.0, generator) + 0.7 * beat(length, SECOND_AT_S, 0.88, generator),
           f"{OUT_DIR}/gate_heartbeat.wav")
