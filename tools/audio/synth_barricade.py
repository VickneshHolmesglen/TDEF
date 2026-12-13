"""Synthesizes the Barricade strike cue (backlog 2026-12-14, "Barricade piece").

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples. Reuses the
band-pass, decay and loudness-normalising writer from synth_path_traps.py so the
cue sits at the same level as the other trap cues.

- trap_triggered_barricade.wav (~0.45 s): monsters striking a wooden palisade. A
  heavy low wood thud (pitch-dropping sine body + low-passed knock), a hollow plank
  ring (two damped mid partials) and a short dry splinter crackle (sparse clicks
  through a band-pass).

Usage (repo root): python tools/audio/synth_barricade.py
"""
import numpy as np

from synth_path_traps import SR, band, decay, write

SEED = 20261214


def barricade(rng: np.random.Generator) -> np.ndarray:
    """One strike on the barricade: thud, plank ring, splinter crackle."""
    t = np.arange(int(SR * 0.45)) / SR
    pitch = 95.0 * np.exp(-t * 6.0) + 55.0
    body = np.sin(2.0 * np.pi * np.cumsum(pitch) / SR) * decay(t, 16.0)
    knock = band(rng.standard_normal(t.size), 80.0, 700.0) * decay(t, 45.0)
    ring = (np.sin(2.0 * np.pi * 310.0 * t) + 0.6 * np.sin(2.0 * np.pi * 517.0 * t)) * decay(t, 22.0)
    clicks = np.zeros(t.size)
    for _ in range(14):
        at = int(rng.uniform(0.01, 0.22) * SR)
        clicks[at] += rng.uniform(0.4, 1.0) * rng.choice([-1.0, 1.0])
    crackle = band(clicks, 1500.0, 6000.0) * decay(t, 12.0, 0.01)
    return 1.0 * body + 0.7 * knock + 0.25 * ring + 0.9 * crackle


def main() -> None:
    rng = np.random.default_rng(SEED)
    write("trap_triggered_barricade", barricade(rng))


if __name__ == "__main__":
    main()
