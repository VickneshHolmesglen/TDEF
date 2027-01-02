"""Gatehouse of two-gate missions (2026-12-26).

Run headless from the repo root (it renders previews and exports the model):

    blender --background --factory-startup --python tools/asset-pipeline/blender/gatehouse.py -- <preview_dir>

Built with tower_kit.py's palette plus a red cloth (its texture joins the tower
kit's shared ones). Two round towers with an arch between them, about 1.7 units
wide along Y, the road running through along X; monsters arrive from -X. It
stands on z = 0. Nodes of their own, for the game to move or hide:

- "leaf_l", "leaf_r": the door leaves, origin on the hinge.
- "banner_main", "banner_second": roofs and trim; "flags_main", "flags_second": the cloth that
  moves in the wind. The game shows one of each, so the two gates of a map can be told apart.
- "gatehouse_body": everything else.
"""
import json
import math
import os
import shutil
import sys
import tempfile

import bpy
from mathutils import Matrix

ROOT = os.getcwd().replace("\\", "/")
OUT_DIR = f"{ROOT}/assets/art/props3d"
SHARED_TEXTURES = f"{ROOT}/assets/art/towers3d/textures"
PREVIEW_DIR = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else tempfile.mkdtemp()

exec(open(f"{ROOT}/tools/asset-pipeline/blender/tower_kit.py").read())
TEX_DIR = f"{PREVIEW_DIR}/textures"
PALETTE["pennant_red"] = ((0.62, 0.12, 0.10), 0.04, 0.0, 0.8, 0.0)
TOWER_Y = 0.6
TOWER_R = 0.23
WALL_H = 0.95
LEAF_W = 0.35
LEAF_H = 0.62


def join(parts, name):
    for part in parts:
        bpy.ops.object.select_all(action="DESELECT")
        part.select_set(True)
        bpy.context.view_layer.objects.active = part
        bpy.ops.object.convert(target="MESH")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    parts[0].name = name
    return parts[0]


def build_tower(side):
    y = side * TOWER_Y
    b = [
        cylinder("plinth", TOWER_R + 0.06, 0.14, (0, y, 0.07), (0, 0, 0), "stone_dark", None, verts=14),
        cylinder("tower", TOWER_R, WALL_H, (0, y, WALL_H / 2), (0, 0, 0), "stone", None, verts=14),
        cylinder("band", TOWER_R + 0.02, 0.05, (0, y, 0.55), (0, 0, 0), "stone_dark", None, verts=14),
        cylinder("deck", TOWER_R + 0.07, 0.1, (0, y, WALL_H + 0.03), (0, 0, 0), "stone_lite", None, verts=14),
    ]
    for i in range(7):  # merlons
        a = math.tau * i / 7
        b.append(box("merlon", (0.09, 0.11, 0.13),
                     (math.cos(a) * (TOWER_R + 0.02), y + math.sin(a) * (TOWER_R + 0.02), WALL_H + 0.14),
                     a, "stone_lite", None))
    for i in range(9):  # odd stones standing out of the wall
        a = 0.7 + i * 2.4
        z = 0.2 + (i * 0.19) % 0.66
        b.append(box("block", (0.05, 0.13, 0.075), (math.cos(a) * TOWER_R, y + math.sin(a) * TOWER_R, z), a,
                     "stone_lite" if i % 2 else "stone_dark", None))
    # A short lantern room; its roof is part of the banner nodes.
    b.append(cylinder("room", 0.14, 0.2, (0, y, WALL_H + 0.16), (0, 0, 0), "wood", None, verts=10))
    b.append(cylinder("ball", 0.035, 0.07, (0, y, WALL_H + 0.61), (0, 0, 0), "gold", None, verts=8))
    b.append(cylinder("staff", 0.014, 0.34, (0, y, WALL_H + 0.76), (0, 0, 0), "wood", None, verts=6, bevel=0.0))
    for x in (-1, 1):  # slits with light behind them, on both faces of the gate
        b.append(box("slit", (0.02, 0.05, 0.15), (x * (TOWER_R + 0.002), y, 0.74), 0, "flame", None, bevel=0.0))
    return b


def build_leaf(side):
    """Planks, two iron bands and a ring. Origin on the hinge, the leaf reaches to the middle."""
    b = []
    for i in range(4):
        w = LEAF_W / 4
        b.append(box("plank", (0.05, w - 0.008, LEAF_H - 0.012 * (i % 2)), (0, -side * w * (i + 0.5), LEAF_H / 2),
                     0, "wood", None))
    for z in (0.14, 0.48):
        b.append(box("iron", (0.075, LEAF_W - 0.02, 0.05), (0, -side * LEAF_W / 2, z), 0, "iron", None, bevel=0.0))
    b.append(cylinder("ring", 0.035, 0.09, (0, -side * (LEAF_W - 0.07), 0.31), (0, math.pi / 2, 0), "brass", None, verts=8))
    leaf = join(b, "leaf_l" if side > 0 else "leaf_r")
    leaf.location = (-0.03, side * LEAF_W, 0.02)
    return leaf


def build_banner(name, mat):
    """Trim over the arch on both faces and a coloured roof on each tower."""
    b = []
    for x in (-0.175, 0.175):
        b.append(box("trim", (0.02, 0.32, 0.03), (x, 0, 0.97), 0, "gold", None, bevel=0.0))
    # They read from the side too.
    for side in (-1, 1):
        y = side * TOWER_Y
        roof = prism("roof", 10, 0.25, WALL_H + 0.25, 0.34, mat, None, top_radius=0.02)
        roof.location.y = y
        b.append(roof)
    return join(b, name)


def build_flags(name, mat):
    """The cloths over the arch, on both faces, and a flag on each tower. The cloth shader moves
    a mesh along one axis only, so this one stands turned by 45 degrees: that bends the cloths
    (facing X) and the flags (facing Y) alike, in one draw."""
    b = []
    for x in (-1, 1):
        sheet = cloth("cloth", [(-0.15, -z, 0.15, -z) for z in (0, 0.07, 0.14, 0.21, 0.28)] + [(-0.09, -0.37, 0.09, -0.37)],
                      mat, None, (x * 0.185, 0, 0.96), x * math.pi / 2)
        b.append(flutter(sheet, (0, 0, 0), (0, 0, -1), 0.37, 0.045, 0.8))
    for side in (-1, 1):
        flag = cloth("flag", [(k * 0.065, -0.06 + 0.008 * k, k * 0.065, 0.06 - 0.008 * k) for k in range(5)], mat, None,
                     (0.01, side * TOWER_Y, WALL_H + 0.85))
        b.append(flutter(flag, (0, 0, 0), (1, 0, 0), 0.26, 0.05, 0.9))
    flags = join(b, name)
    flags.data.transform(Matrix.Rotation(-math.pi / 4, 4, "Z"))
    flags.rotation_euler.z = math.pi / 4
    return flags


def build_gatehouse():
    root = _root("gatehouse")
    b = build_tower(-1) + build_tower(1)
    b.append(box("lintel", (0.3, 0.86, 0.26), (0, 0, 0.8), 0, "stone", None))
    for i in range(5):  # arch stones under the lintel
        a = math.pi * (i + 0.5) / 5
        stone = box("arch", (0.34, 0.12, 0.09), (0, math.cos(a) * 0.36, 0.62 + math.sin(a) * 0.07), 0, "stone_lite", None)
        stone.rotation_euler.x = (a - math.pi / 2) * 0.35
        b.append(stone)
    b.append(box("walk", (0.38, 0.86, 0.05), (0, 0, 0.955), 0, "stone_lite", None))
    for y in (-0.27, -0.09, 0.09, 0.27):
        for x in (-0.15, 0.15):
            b.append(box("merlon", (0.07, 0.1, 0.12), (x, y, 1.03), 0, "stone_lite", None))
    b.append(box("sill", (0.36, 0.8, 0.03), (0, 0, 0.015), 0, "stone_dark", None))
    for side in (-1, 1):  # torches beside the doors
        b.append(box("arm", (0.12, 0.03, 0.03), (-0.2, side * 0.38, 0.5), 0, "iron", None, bevel=0.0))
        b.append(cylinder("torch", 0.022, 0.13, (-0.26, side * 0.38, 0.52), (0, 0, 0), "wood", None, verts=6, bevel=0.0))
        b.append(cylinder("fire", 0.035, 0.07, (-0.26, side * 0.38, 0.62), (0, 0, 0), "flame", None, verts=6, bevel=0.0))
    for piece in [join(b, "gatehouse_body"), build_leaf(-1), build_leaf(1),
                  build_banner("banner_main", "pennant"), build_banner("banner_second", "pennant_red"),
                  build_flags("flags_main", "pennant"), build_flags("flags_second", "pennant_red")]:
        piece.parent = root
    return root


def export(root):
    path = f"{PREVIEW_DIR}/gatehouse.gltf"
    bpy.ops.object.select_all(action="DESELECT")
    for obj in [root] + list(root.children_recursive):
        obj.hide_render = False
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_yup=True,
                              export_format="GLTF_SEPARATE", export_texture_dir="exported_textures")
    doc = json.load(open(path))
    for image in doc.get("images", []):
        image["uri"] = "../towers3d/textures/" + os.path.basename(image["uri"])
    with open(f"{OUT_DIR}/gatehouse.gltf", "w") as out:
        json.dump(doc, out, indent="\t")
    shutil.copyfile(f"{PREVIEW_DIR}/gatehouse.bin", f"{OUT_DIR}/gatehouse.bin")
    shutil.copyfile(f"{TEX_DIR}/pennant_red.png", f"{SHARED_TEXTURES}/pennant_red.png")


if "Cube" in bpy.data.objects:
    bpy.data.objects.remove(bpy.data.objects["Cube"], do_unlink=True)
gatehouse = build_gatehouse()
for name in ("banner_second", "flags_second"):
    bpy.data.objects[name].hide_render = True
render_piece(gatehouse, f"{PREVIEW_DIR}/gatehouse_a.png", 2.6, CAMERA_PITCH_DEG, 60.0)
render_piece(gatehouse, f"{PREVIEW_DIR}/gatehouse_b.png", 2.6, CAMERA_PITCH_DEG, 0.0)
export(gatehouse)
print("gatehouse exported")
