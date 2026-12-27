"""Generate the tiling PBR surface textures of the painted style (ADR-0046).

One packed RGBA texture per surface, so a shader needs a single read:
    R, G = tangent-space normal x, y (OpenGL, +Y up the texture)
    B    = roughness
    A    = cavity (1 = open surface, darker in cracks)
Colour is left out on purpose: it comes from each map's painted palette.

Run from the repo root:
    python tools/asset-pipeline/hd2d/generate_pbr_surfaces.py
Output: assets/art/hd2d/pbr/*.png (deterministic -- same seed, same pixels).
"""
from __future__ import annotations

import os

import numpy as np
from PIL import Image

OUT_DIR = os.path.join("assets", "art", "hd2d", "pbr")
SIZE = 512
RNG = np.random.default_rng(20261227)
YY, XX = np.mgrid[0:SIZE, 0:SIZE] / SIZE


def noise(cells_x: int, cells_y: int, octaves: int = 4) -> np.ndarray:
    """Seamless value noise in [0, 1]."""
    out = np.zeros((SIZE, SIZE))
    amp = 1.0
    for _ in range(octaves):
        grid = RNG.random((cells_y, cells_x))
        fy, fx = YY * cells_y, XX * cells_x
        iy, ix = fy.astype(int), fx.astype(int)
        ty, tx = fy - iy, fx - ix
        ty, tx = ty * ty * (3 - 2 * ty), tx * tx * (3 - 2 * tx)
        jy, jx = (iy + 1) % cells_y, (ix + 1) % cells_x
        out += amp * ((grid[iy, ix] * (1 - tx) + grid[iy, jx] * tx) * (1 - ty)
                      + (grid[jy, ix] * (1 - tx) + grid[jy, jx] * tx) * ty)
        amp *= 0.5
        cells_x, cells_y = cells_x * 2, cells_y * 2
    return (out - out.min()) / (out.max() - out.min())


def cells(count: int) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Seamless Worley noise on a jittered grid: nearest, second nearest, cell id."""
    pts = [((i + RNG.uniform(0.15, 0.85)) / count, (j + RNG.uniform(0.15, 0.85)) / count, RNG.random())
           for j in range(count) for i in range(count)]
    f1 = np.full((SIZE, SIZE), 9.0)
    f2 = np.full((SIZE, SIZE), 9.0)
    ident = np.zeros((SIZE, SIZE))
    for px, py, val in pts:
        dx = np.abs(XX - px)
        dy = np.abs(YY - py)
        d = np.hypot(np.minimum(dx, 1 - dx), np.minimum(dy, 1 - dy)) * count
        near = d < f1
        f2 = np.where(near, f1, np.minimum(f2, d))
        ident = np.where(near, val, ident)
        f1 = np.where(near, d, f1)
    return f1, f2, ident


def strokes(count: int, length: float, width: float, angle: float, spread: float) -> np.ndarray:
    """Overlapping rounded strokes (blades, leaves), each a little higher than the last."""
    h = np.zeros((SIZE, SIZE))
    for k in range(count):
        cx, cy = RNG.random(2)
        a = angle + RNG.normal(0, spread)
        dx = (XX - cx + 0.5) % 1.0 - 0.5
        dy = (YY - cy + 0.5) % 1.0 - 0.5
        u = (dx * np.cos(a) + dy * np.sin(a)) / length
        v = (-dx * np.sin(a) + dy * np.cos(a)) / width
        d = u * u + v * v
        bump = np.sqrt(np.clip(1 - d, 0, 1)) * 0.5 + 0.5 * k / count
        h = np.where(d < 1, np.maximum(h * 0.6, bump), h)
    return h


def save(name: str, height: np.ndarray, rough: np.ndarray, bump: float) -> None:
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * bump
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * bump
    inv = 1.0 / np.sqrt(gx * gx + gy * gy + 1)
    blurred = height
    for step in (2, 4, 8):
        blurred = sum(np.roll(blurred, s, ax) for ax in (0, 1) for s in (-step, step)) / 4
    cavity = np.clip(1.0 - np.clip(blurred - height, 0, 1) * 3.0, 0.35, 1.0)
    img = np.stack([-gx * inv * 0.5 + 0.5, gy * inv * 0.5 + 0.5, np.clip(rough, 0.04, 1), cavity], -1)
    Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT_DIR, name + ".png"))


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    grass = strokes(1500, 0.035, 0.007, -np.pi / 2, 0.5) * 0.7 + noise(6, 6) * 0.3
    save("grass", grass, 0.92 - 0.14 * grass, 5.0)

    pebbles, _, ident = cells(18)
    stones = np.clip(1 - pebbles * 2.4, 0, 1) ** 0.5 * (ident > 0.6)
    dirt = noise(5, 5, 6) * 0.6 + stones * 0.35
    save("dirt", dirt, 0.95 - 0.3 * stones, 6.0)

    f1, f2, ident = cells(5)
    slab = np.clip((f2 - f1) * 7.0, 0, 1)
    slab = slab * slab * (3 - 2 * slab)
    flag = slab * (0.75 + 0.2 * ident) + noise(12, 12) * 0.12
    save("flagstone", flag, 0.9 - 0.52 * slab + 0.12 * noise(8, 8), 6.0)

    f1, f2, ident = cells(6)
    crack = np.clip((f2 - f1) * 10.0, 0, 1)
    rock = noise(4, 4, 7) * 0.65 + ident * 0.2 + crack * 0.15
    save("rock", rock, 0.86 - 0.25 * rock, 8.0)

    warp = noise(2, 3, 3) * 0.12
    rings = 0.5 + 0.5 * np.sin((XX + warp) * 2 * np.pi * 16)
    wood = rings * 0.4 + noise(48, 3, 3) * 0.5
    save("wood", wood, 0.82 - 0.2 * wood, 4.0)

    f1, _, _ = cells(14)
    dents = np.clip(f1, 0, 1) ** 2
    metal = dents * 0.5 + noise(3, 60, 2) * 0.12
    save("metal", metal, 0.32 + 0.22 * noise(6, 6, 5), 3.0)

    leaf = strokes(900, 0.045, 0.024, 0.0, 3.0)
    save("leaf", leaf, 0.72 - 0.2 * leaf, 5.0)


if __name__ == "__main__":
    main()
