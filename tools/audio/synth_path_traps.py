"""Synthesizes the three path-trap trigger cues (backlog 2026-12-13, path traps slice 3).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples:

- trap_triggered_spikes.wav (~0.35 s): Spike Trap. A woody low thunk (pitch-dropping
  sine body + filtered knock) under a quick metallic "shhk" of spikes sliding out
  (band-passed noise burst with a short ring at two inharmonic partials).
- trap_triggered_tar.wav (~0.45 s): Tar Pit. A wet squelch: low-passed noise whose
  cutoff wobbles, plus two bubble "blorps" (sine chirps rising in pitch).
- trap_triggered_snare.wav (~0.4 s): Bear Trap. A sharp iron jaw snap: a hard click
  transient, a bright clang with inharmonic partials that decays fast, and a short
  chain rattle (sparse clicks through a band-pass).

Output: 44.1 kHz mono 16-bit wav, loud-part RMS -18 dBFS (peak capped at -4 dBFS).

Usage (repo root): python tools/audio/synth_path_traps.py [out_dir]
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
SEED = 20261213
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
PEAK_DBFS = -4.0
TARGET_LOUD_RMS_DBFS = -18.0


def band(x: np.ndarray, lo: float, hi: float) -> np.ndarray:
    return sosfilt(butter(2, [lo, hi], btype="band", fs=SR, output="sos"), x)


def decay(t: np.ndarray, rate: float, start: float = 0.0) -> np.ndarray:
    return np.where(t >= start, np.exp(-np.clip(t - start, 0.0, None) * rate), 0.0)


def spikes(rng: np.random.Generator) -> np.ndarray:
    length = 0.35
    t = np.arange(int(SR * length)) / SR
    freq = 70.0 + 110.0 * np.exp(-t * 40.0)
    body = np.sin(2 * np.pi * np.cumsum(freq) / SR) * decay(t, 22.0)
    knock = band(rng.uniform(-1, 1, t.size), 300, 1400) * decay(t, 60.0) * 0.8
    shhk = band(rng.uniform(-1, 1, t.size), 3000, 9000) * decay(t, 30.0, 0.01) * 0.5
    ring = (np.sin(2 * np.pi * 2350 * t) + 0.6 * np.sin(2 * np.pi * 3710 * t)) * decay(t, 18.0, 0.015) * 0.18
    return body + knock + shhk + ring


def tar(rng: np.random.Generator) -> np.ndarray:
    length = 0.45
    n = int(SR * length)
    t = np.arange(n) / SR
    noise = rng.uniform(-1, 1, n)
    # Wobbling low-pass: process in short blocks with a moving cutoff.
    out = np.zeros(n)
    block = 512
    for start in range(0, n, block):
        mid = (start + block / 2) / SR
        cutoff = 350 + 250 * np.sin(2 * np.pi * 9.0 * mid)
        sos = butter(2, cutoff, btype="low", fs=SR, output="sos")
        out[start:start + block] = sosfilt(sos, noise[start:start + block])
    squelch = out * 3.0 * np.clip(t / 0.03, 0, 1) * decay(t, 7.0, 0.05)

    def blorp(at: float, f0: float) -> np.ndarray:
        local = np.clip(t - at, 0.0, None)
        f = f0 * (1.0 + 2.2 * np.clip(local / 0.06, 0, 1))
        return np.sin(2 * np.pi * np.cumsum(f) / SR) * decay(t, 45.0, at) * 0.6

    return squelch + blorp(0.08, 180.0) + blorp(0.22, 240.0)


def snare(rng: np.random.Generator) -> np.ndarray:
    length = 0.4
    n = int(SR * length)
    t = np.arange(n) / SR
    click = band(rng.uniform(-1, 1, n), 1500, 8000) * decay(t, 250.0) * 1.6
    partials = [(1180, 1.0), (2630, 0.7), (4170, 0.45), (5590, 0.3)]
    clang = sum(a * np.sin(2 * np.pi * f * t) for f, a in partials) * decay(t, 16.0, 0.002) * 0.35
    thud = np.sin(2 * np.pi * 95 * t) * decay(t, 30.0) * 0.6
    density = 0.012 * decay(t, 10.0, 0.06)
    rattle_clicks = (rng.random(n) < density) * rng.uniform(-1, 1, n)
    rattle = band(rattle_clicks, 2000, 6000) * 4.0
    return click + clang + thud + rattle


def write(name: str, mix: np.ndarray) -> None:
    t_end = mix.size / SR
    t = np.arange(mix.size) / SR
    mix = mix * np.clip((t_end - t) / 0.02, 0.0, 1.0)  # no click at the end
    loud = np.abs(mix) > 0.1 * np.max(np.abs(mix))
    rms = np.sqrt(np.mean(mix[loud] ** 2))
    mix = mix * 10 ** (TARGET_LOUD_RMS_DBFS / 20) / rms
    peak = np.max(np.abs(mix))
    cap = 10 ** (PEAK_DBFS / 20)
    if peak > cap:
        mix *= cap / peak
    data = (mix * 32767).astype(np.int16)
    with wave.open(f"{OUT_DIR}/{name}.wav", "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(SR)
        out.writeframes(data.tobytes())
    print(f"wrote {OUT_DIR}/{name}.wav ({t_end:.2f} s)")


def main() -> None:
    rng = np.random.default_rng(SEED)
    write("trap_triggered_spikes", spikes(rng))
    write("trap_triggered_tar", tar(rng))
    write("trap_triggered_snare", snare(rng))


if __name__ == "__main__":
    main()
