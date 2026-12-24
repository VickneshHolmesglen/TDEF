"""Destructible scenery: a rubble pile and the old foundation under it (2026-12-25).

Run headless from the repo root (it renders previews and exports both models):

    blender --background --factory-startup --python tools/asset-pipeline/blender/rubble.py -- <preview_dir>

Built with tower_kit.py's palette and scale (1 unit = one cell, standing on
z = 0); the gltfs point at the tower kit's shared textures
(assets/art/towers3d/textures), so they add none.
"""
import json
import math
import os
import random
import shutil
import sys
import tempfile

import bpy

ROOT = os.getcwd().replace("\\", "/")
OUT_DIR = f"{ROOT}/assets/art/props3d"
PREVIEW_DIR = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else tempfile.mkdtemp()

exec(open(f"{ROOT}/tools/asset-pipeline/blender/tower_kit.py").read())
TEX_DIR = f"{PREVIEW_DIR}/textures"


def block(name, size, loc, rot, mat, root):
    """A tumbled masonry block."""
    obj = box(name, size, (0, 0, 0), 0, mat, None, bevel=0.018)
    obj.location = loc
    obj.rotation_euler = rot
    obj.parent = root
    return obj


def build_pile():
    rng = random.Random(11)
    root = _root("rubble_pile")
    mats = ("stone_lite", "stone", "stone_lite", "stone", "stone_dark")
    # Rings of blocks from the rim to the top, each ring smaller and higher.
    for ring, (count, radius, z, size) in enumerate(((9, 0.36, 0.07, 0.2), (6, 0.2, 0.2, 0.21), (3, 0.08, 0.34, 0.19))):
        for i in range(count):
            a = math.tau * (i + rng.uniform(-0.25, 0.25)) / count + ring
            r = radius * rng.uniform(0.88, 1.08)
            dims = [size * rng.uniform(0.75, 1.35), size * rng.uniform(0.7, 1.0), size * rng.uniform(0.55, 0.85)]
            tilt = 0.25 + 0.2 * ring
            block(f"block{ring}_{i}", dims, (r * math.cos(a), r * math.sin(a), z),
                  (rng.uniform(-tilt, tilt), rng.uniform(-tilt, tilt), rng.uniform(0, math.pi)),
                  mats[(i + ring) % len(mats)], root)
    # A broken column drum leaning on the heap, and two charred beams.
    for i, (loc, rot) in enumerate((((0.17, -0.27, 0.2), (1.15, 0.0, 0.55)), ((-0.33, -0.2, 0.1), (1.57, 0.0, -0.8)))):
        drum = cylinder(f"drum{i}", 0.105, 0.3, (0, 0, 0), (0, 0, 0), "stone_lite", None, verts=10, bevel=0.012)
        drum.location, drum.rotation_euler, drum.parent = loc, rot, root
    block("beam0", (0.72, 0.075, 0.075), (-0.06, -0.12, 0.34), (0.1, 0.5, 0.5), "wood", root)
    block("beam1", (0.5, 0.07, 0.07), (0.2, 0.16, 0.36), (0.0, -0.65, -0.5), "wood", root)
    for i in range(9):
        a = rng.uniform(0, math.tau)
        s = rng.uniform(0.045, 0.08)
        block(f"chip{i}", (s, s, s * 0.8), (0.46 * math.cos(a), 0.46 * math.sin(a), s * 0.35),
              (rng.random(), rng.random(), rng.random()), mats[i % len(mats)], root)
    return root


def build_foundation():
    """Worn flagstones in a kerb: low enough that any tower base covers them."""
    rng = random.Random(5)
    root = _root("old_foundation")
    box("bed", (0.9, 0.9, 0.03), (0, 0, 0.015), 0, "stone_dark", root)
    for row in range(3):
        for col in range(3):
            if (row, col) == (0, 2):
                continue  # one flag is long gone
            w = 0.245 * rng.uniform(0.92, 1.0)
            box(f"flag{row}{col}", (w, w, 0.045), ((col - 1) * 0.262, (row - 1) * 0.262, 0.04 + rng.uniform(-0.006, 0.006)),
                rng.uniform(-0.05, 0.05), "stone_lite" if (row + col) % 2 == 0 else "stone", root, bevel=0.012)
    for side in range(4):
        a = side * math.pi / 2
        box(f"kerb{side}", (0.78, 0.075, 0.085), (math.sin(a) * 0.43, -math.cos(a) * 0.43, 0.04), a, "stone", root, bevel=0.014)
    for x in (-0.43, 0.43):
        for y in (-0.43, 0.43):
            box(f"corner{x}{y}", (0.13, 0.13, 0.12), (x, y, 0.06), 0, "stone_lite", root, bevel=0.018)
            box(f"stud{x}{y}", (0.055, 0.055, 0.03), (x, y, 0.13), math.pi / 4, "brass", root)
    return root


def export(root):
    name = root.name
    render_piece(root, f"{PREVIEW_DIR}/{name}.png", None, CAMERA_PITCH_DEG, 0.0)
    # One mesh per model, so it costs one draw call per material.
    bpy.ops.object.select_all(action="DESELECT")
    parts = [c for c in root.children_recursive if c.type == "MESH"]
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name + "_mesh"
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    path = f"{PREVIEW_DIR}/{name}.gltf"
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_yup=True,
                              export_format="GLTF_SEPARATE", export_texture_dir="exported_textures")
    doc = json.load(open(path))
    for image in doc.get("images", []):
        image["uri"] = "../towers3d/textures/" + os.path.basename(image["uri"])
    with open(f"{OUT_DIR}/{name}.gltf", "w") as out:
        json.dump(doc, out, indent="\t")
    shutil.copyfile(f"{PREVIEW_DIR}/{name}.bin", f"{OUT_DIR}/{name}.bin")
    print(name, "exported", tuple(round(d, 2) for d in joined.dimensions))


if "Cube" in bpy.data.objects:
    bpy.data.objects.remove(bpy.data.objects["Cube"], do_unlink=True)
for piece in (build_pile(), build_foundation()):
    export(piece)
