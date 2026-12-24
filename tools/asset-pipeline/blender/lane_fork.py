"""The fork in the lane: signpost, barrier and brambles (2026-12-25).

Run headless from the repo root (it renders previews and exports the models):

    blender --background --factory-startup --python tools/asset-pipeline/blender/lane_fork.py -- <preview_dir>

Built with tower_kit.py's palette and scale (1 unit = one cell, standing on
z = 0). The signpost's arrow and the way through the barrier point along +X.
The gltfs use the tower kit's shared textures plus one of their own,
bramble.png, kept beside those (assets/art/towers3d/textures).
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
SHARED_TEXTURES = f"{ROOT}/assets/art/towers3d/textures"
PREVIEW_DIR = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else tempfile.mkdtemp()

exec(open(f"{ROOT}/tools/asset-pipeline/blender/tower_kit.py").read())
TEX_DIR = f"{PREVIEW_DIR}/textures"
PALETTE["bramble"] = ((0.24, 0.36, 0.13), 0.07, 0.0, 0.9, 0.0)


def block(name, size, loc, rot, mat, root):
    """A box turned on all three axes."""
    obj = box(name, size, (0, 0, 0), 0, mat, None, bevel=0.012)
    obj.location, obj.rotation_euler, obj.parent = loc, rot, root
    return obj


def spike(name, radius, height, loc, rot, mat, root, sides=6):
    """A cone standing on `loc`, leaning by `rot`."""
    obj = prism(name, sides, radius, 0.0, height, mat, None, bevel=0.0, top_radius=0.004)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True)
    obj.location, obj.rotation_euler, obj.parent = loc, rot, root
    return obj


def build_signpost():
    root = _root("lane_signpost")
    prism("foot", 8, 0.15, 0.0, 0.1, "stone", root, bevel=0.02, top_radius=0.12)
    prism("post", 8, 0.048, 0.08, 0.98, "wood", root)
    prism("cap", 8, 0.075, 1.05, 0.05, "brass", root)
    prism("finial", 8, 0.05, 1.1, 0.1, "gold", root, top_radius=0.006)
    # The arrow board: a big red pointer that reads from the game camera.
    box("board", (0.44, 0.07, 0.2), (0.1, 0, 0.84), 0, "pennant", root, bevel=0.012)
    box("board_flat", (0.44, 0.2, 0.05), (0.1, 0, 0.95), 0, "pennant", root, bevel=0.012)
    bpy.ops.mesh.primitive_cylinder_add(vertices=3, radius=0.24, depth=0.09, location=(0.42, 0, 0.92),
                                        rotation=(0, 0, -math.pi / 2))
    head = bpy.context.active_object
    head.name = "head"
    _finish(head, "gold", 0.014, root)
    cylinder("band", 0.062, 0.05, (0, 0, 0.7), (0, 0, 0), "iron", root)
    return root


def build_barrier():
    """Crossed, sharpened stakes on a beam, laid across the lane (along Y)."""
    root = _root("lane_barrier")
    rng = random.Random(4)
    cylinder("beam", 0.05, 0.94, (0, 0, 0.27), (math.pi / 2, 0, 0), "wood", root, verts=8)
    for i in range(5):
        y = -0.38 + i * 0.19
        for lean in (-1, 1):
            tilt = lean * (0.72 + rng.uniform(-0.05, 0.05))
            # Each stake runs through the beam at height 0.27.
            half = 0.38
            loc = (-math.sin(tilt) * half * 0.9, y + lean * 0.03, 0.27 - math.cos(tilt) * half * 0.9)
            stake = prism(f"stake{i}{lean}", 6, 0.036, 0.0, 0.62, "wood", None)
            tip = prism(f"tip{i}{lean}", 6, 0.036, 0.62, 0.14, "stone_lite", None, bevel=0.0, top_radius=0.003)
            for part in (stake, tip):
                bpy.ops.object.select_all(action="DESELECT")
                part.select_set(True)
                bpy.context.view_layer.objects.active = part
                bpy.ops.object.transform_apply(location=True)
                part.location, part.rotation_euler, part.parent = loc, (0, tilt, 0), root
    for y in (-0.42, 0.42):
        cylinder(f"rope{y}", 0.066, 0.05, (0, y, 0.27), (math.pi / 2, 0, 0), "brass", root, verts=8)
    # A red board on the beam says "closed" from the game camera.
    block("board", (0.05, 0.42, 0.15), (0.0, 0.0, 0.42), (0, -0.7, 0), "pennant", root)
    return root


def build_bramble():
    """Low thorny runners arching over one lane cell."""
    root = _root("lane_bramble")
    rng = random.Random(21)
    for i in range(9):
        a = math.tau * i / 9 + rng.uniform(-0.3, 0.3)
        r = rng.uniform(0.1, 0.36)
        cx, cy = r * math.cos(a), r * math.sin(a)
        size = rng.uniform(0.13, 0.2)
        bpy.ops.mesh.primitive_torus_add(major_radius=size, minor_radius=0.022, major_segments=12, minor_segments=5,
                                         location=(0, 0, 0), rotation=(math.pi / 2 + rng.uniform(-0.45, 0.45), 0, 0))
        hoop = bpy.context.active_object
        hoop.name = f"runner{i}"
        bpy.ops.object.transform_apply(rotation=True)
        _finish(hoop, "wood" if i % 3 == 0 else "bramble", 0.0, None)
        turn = rng.uniform(0, math.pi)
        hoop.location, hoop.rotation_euler, hoop.parent = (cx, cy, 0.02), (0, 0, turn), root
        for k in range(4):
            t = math.pi * (k + 0.7) / 4.4
            x, z = size * math.cos(t), size * math.sin(t)
            spike(f"thorn{i}_{k}", 0.018, 0.08, (cx + x * math.cos(turn), cy + x * math.sin(turn), z + 0.02),
                  (rng.uniform(-0.8, 0.8), rng.uniform(-0.8, 0.8), 0), "stone_lite", root, sides=4)
    for i in range(16):
        a, r = rng.uniform(0, math.tau), rng.uniform(0.08, 0.44)
        s = rng.uniform(0.09, 0.15)
        block(f"leaf{i}", (s, s * 0.6, 0.02), (r * math.cos(a), r * math.sin(a), rng.uniform(0.03, 0.14)),
              (rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), a), "bramble", root)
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
        file = os.path.basename(image["uri"])
        if not os.path.exists(f"{SHARED_TEXTURES}/{file}"):
            shutil.copyfile(f"{PREVIEW_DIR}/exported_textures/{file}", f"{SHARED_TEXTURES}/{file}")
        image["uri"] = "../towers3d/textures/" + file
    with open(f"{OUT_DIR}/{name}.gltf", "w") as out:
        json.dump(doc, out, indent="\t")
    shutil.copyfile(f"{PREVIEW_DIR}/{name}.bin", f"{OUT_DIR}/{name}.bin")
    print(name, "exported", tuple(round(d, 2) for d in joined.dimensions))


if "Cube" in bpy.data.objects:
    bpy.data.objects.remove(bpy.data.objects["Cube"], do_unlink=True)
for piece in (build_signpost(), build_barrier(), build_bramble()):
    export(piece)
