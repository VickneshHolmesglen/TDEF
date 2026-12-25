"""The Sanctuary's bounty board (bounty-board-2026-12-26.md): a roofed notice
board with three bounties pinned to it, painted-vector style like the town
buildings it stands between.

Run headless from the repo root:
    blender --background --python tools/asset-pipeline/blender/bounty_board.py
Writes the cropped render straight to assets/art/sanctuary/town/bounty_board.png.
"""
import os

import bpy
import math

HERE = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(HERE, "painted_kit.py")).read())

OUT = os.path.normpath(os.path.join(HERE, "../../../assets/art/sanctuary/town/bounty_board.png"))
RES = 420
ORTHO = 2.5
PITCH_DEG = 30.0
YAW_DEG = 24.0
PAPER = "#f3e3b8"
INK = "#6a4a34"
ROOF = "#a8483a"


def roof(z):
    """Shingled gable, ridge along X."""
    hw, hd, h = 1.0, 0.36, 0.36
    v = [(-hw, -hd, z), (hw, -hd, z), (hw, hd, z), (-hw, hd, z), (-hw, 0, z + h), (hw, 0, z + h)]
    _obj("roof", v, [(0, 1, 5, 4), (2, 3, 4, 5), (0, 4, 3), (1, 2, 5), (0, 3, 2, 1)], ROOF)
    for i in range(1, 3):  # shingle courses
        t = i / 3.0
        box(0, -hd * (1 - t) - 0.012, z + h * t - 0.012, 2 * hw, 0.03, 0.03, "#873628")
    box(0, 0, z + h - 0.02, 2 * hw + 0.08, 0.09, 0.07, "timber")


def note(x, z, w, h, tilt, seal):
    """One pinned bounty: paper, a dark portrait, two lines of writing, a seal."""
    y = -0.115
    for dx, dz, dw, dh, dy, key in (
            (0, 0, w, h, 0.0, PAPER), (0, h * 0.14, w * 0.56, h * 0.42, 0.012, INK),
            (0, -h * 0.2, w * 0.66, 0.022, 0.012, INK), (-w * 0.08, -h * 0.32, w * 0.5, 0.022, 0.012, INK)):
        c, s = math.cos(tilt), math.sin(tilt)
        o = box(0, 0, -dh / 2, dw, 0.012, dh, key)
        o.location = (x + dx * c - dz * s, y - dy, z + dx * s + dz * c)
        o.rotation_euler = (0, -tilt, 0)
    ellipsoid(x + w * 0.32, y - 0.03, z - h * 0.36, 0.05, 0.025, 0.05, seal, seg=10, rings=6)
    ellipsoid(x, y - 0.03, z + h * 0.44, 0.025, 0.025, 0.025, "gold", seg=8, rings=6)


def build():
    prism(0, 0, -0.05, 1.12, 1.12, 0.06, "cobble", n=18).scale = (1.0, 0.52, 1.0)
    for sx in (-0.78, 0.78):
        box(sx, 0, 0, 0.24, 0.24, 0.14, "stone_dark")
        box(sx, 0, 0.1, 0.13, 0.13, 1.5, "timber")
    for i in range(4):  # planks of the back panel
        box(0, 0, 0.46 + i * 0.25, 1.5, 0.08, 0.235, "wood" if i % 2 else "#a5703c")
    box(0, -0.03, 0.4, 1.66, 0.13, 0.08, "timber")
    box(0, -0.03, 1.44, 1.66, 0.13, 0.08, "timber")
    note(-0.47, 0.98, 0.38, 0.58, 0.07, "#b3342f")
    note(0.02, 0.93, 0.4, 0.64, -0.04, "#4a78b8")
    note(0.48, 0.99, 0.36, 0.55, -0.09, "#b3342f")
    roof(1.58)
    # A lantern under the eave, and a barrel and crate at the foot.
    box(0.97, -0.02, 1.42, 0.3, 0.04, 0.04, "iron")
    box(1.08, -0.02, 1.2, 0.03, 0.03, 0.22, "iron")
    prism(1.08, -0.02, 1.04, 0.075, 0.075, 0.17, "glow", n=6)
    prism(1.08, -0.02, 1.2, 0.1, 0.02, 0.08, "iron", n=6)
    prism(-1.0, -0.2, 0, 0.13, 0.13, 0.3, "wood", n=10)
    prism(-1.0, -0.2, 0.07, 0.136, 0.136, 0.03, "iron", n=10)
    prism(-1.0, -0.2, 0.22, 0.136, 0.136, 0.03, "iron", n=10)


def crop(path):
    """Trims the transparent border, so the picture's size is the board's."""
    img = bpy.data.images.load(path)
    w, h = img.size
    px = list(img.pixels)
    xs = [x for y in range(h) for x in range(w) if px[(y * w + x) * 4 + 3] > 0.02]
    ys = [y for y in range(h) for x in range(w) if px[(y * w + x) * 4 + 3] > 0.02]
    x0, x1, y0, y1 = min(xs), max(xs) + 1, min(ys), max(ys) + 1
    out = bpy.data.images.new("board", x1 - x0, y1 - y0, alpha=True)
    out.pixels = [v for y in range(y0, y1) for v in px[(y * w + x0) * 4:(y * w + x1) * 4]]
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()
    print("bounty board", x1 - x0, "x", y1 - y0)


use_collection("BountyBoard")
solo_collections(["BountyBoard"])
build()
setup_render(RES, RES, line_px=1.6)
ortho_camera(PITCH_DEG, YAW_DEG, (0.0, 0.0, 0.92), ORTHO)
render_to(OUT)
crop(OUT)
