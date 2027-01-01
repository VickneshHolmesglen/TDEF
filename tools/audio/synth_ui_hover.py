"""Synthesizes the button hover tick (2026-12-30). Pure numpy/scipy, no samples.

ui_hover_v1..v3.wav: a fingertip on a wooden plaque. Three short damped knocks'
partials and a breath of noise, with no ring, so sweeping along a row of buttons
patters instead of beeping. Levelled like the tower shots (LOUDNESS_DB there);
the cue file's volume_db_offset alone puts it far under the click.

Output: 44.1 kHz mono 16-bit wav.

Usage (repo root): python tools/audio/synth_ui_hover.py [out_dir]
"""
import numpy as np

from synth_monster_deaths import SR, band, env
from synth_tower_shots import OUT_DIR, PITCHES, finish, noise, secs

SEED = 20261231
LENGTH_S = 0.06


def tick(rng: np.random.Generator, p: float) -> np.ndarray:
    n = secs(LENGTH_S)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for hz, gain, decay in ((620.0, 1.0, 0.011), (1480.0, 0.45, 0.006), (2650.0, 0.2, 0.0035)):
        out += gain * np.sin(2 * np.pi * hz * p * t) * env(n, 0.0008, decay)
    return out + 0.18 * band(noise(n, rng), 900.0, 3800.0) * env(n, 0.0005, 0.003)


def main() -> None:
    rng = np.random.default_rng(SEED)
    for take, pitch in enumerate(PITCHES, start=1):
        finish(tick(rng, pitch), f"{OUT_DIR}/ui_hover_v{take}.wav")


if __name__ == "__main__":
    main()
