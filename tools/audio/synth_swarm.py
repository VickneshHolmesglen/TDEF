"""Synthesizes the swarm-wave sound (swarm waves, 2026-12-15).

Built by the auto-improve agent. Pure numpy/scipy synthesis, no samples:

- swarm_released.wav: a swarm pouring out: a dense patter of tiny chitin
  clicks (short band-passed noise ticks with random pitch) that builds from
  sparse to thick over the first second, over a low rustling hiss and a soft
  wing drone, then thins out.

Output: 44.1 kHz mono 16-bit wav, peak -4 dBFS.

Usage (repo root): python tools/audio/synth_swarm.py [out_dir]
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
SEED = 20261215
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else "assets/audio/sfx"
PEAK_DBFS = -4.0
LENGTH = 1.8


def band(x: np.ndarray, lo: float, hi: float) -> np.ndarray:
    sos = butter(4, [lo, hi], btype="band", fs=SR, output="sos")
    return sosfilt(sos, x)


def finish(out: np.ndarray, path: str) -> None:
    fade = min(int(0.05 * SR), out.size)
    out[-fade:] *= np.linspace(1.0, 0.0, fade)
    out = out / max(np.max(np.abs(out)), 1e-9) * (10.0 ** (PEAK_DBFS / 20.0))
    pcm = (out * 32767.0).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def released(rng: np.random.Generator) -> np.ndarray:
    n = int(LENGTH * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    # Click density: ramps up over the first second, then thins out.
    density = np.interp(t, [0.0, 0.25, 1.0, LENGTH], [12.0, 60.0, 110.0, 10.0])
    clock = 0.0
    tick_len = int(0.012 * SR)
    noise = rng.standard_normal(tick_len * 8)
    shaped = [band(noise, lo, lo * 2.2) for lo in (1800.0, 2600.0, 3600.0, 5000.0)]
    while clock < LENGTH - 0.02:
        i = int(clock * SR)
        src = shaped[rng.integers(0, len(shaped))]
        off = rng.integers(0, src.size - tick_len)
        env = np.exp(-np.arange(tick_len) / (0.0025 * SR))
        end = min(n, i + tick_len)
        out[i:end] += src[off:off + end - i] * env[:end - i] * rng.uniform(0.4, 1.0)
        clock += rng.exponential(1.0 / density[min(i, n - 1)])
    # Rustling bed and a soft wing drone under the clicks.
    swell = np.interp(t, [0.0, 0.4, 1.2, LENGTH], [0.0, 1.0, 0.8, 0.0])
    out += band(rng.standard_normal(n), 400.0, 2400.0) * swell * 0.18
    drone = np.sin(2.0 * np.pi * 180.0 * t + 3.0 * np.sin(2.0 * np.pi * 23.0 * t))
    out += drone * swell * 0.06
    return out


def main() -> None:
    rng = np.random.default_rng(SEED)
    finish(released(rng), f"{OUT_DIR}/swarm_released.wav")


if __name__ == "__main__":
    main()
