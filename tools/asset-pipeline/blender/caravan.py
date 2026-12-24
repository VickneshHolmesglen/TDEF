"""Escort caravan: a covered wagon with loose wheels (2026-12-25).

Run headless from the repo root (it renders a preview and exports the model):

    blender --background --factory-startup --python tools/asset-pipeline/blender/caravan.py -- <preview_dir>

Built with tower_kit.py's palette plus a canvas colour (its texture joins the
tower kit's shared ones). About 1 unit long, facing +X, standing on z = 0. The
four wheels are nodes of their own ("wheel_*", origin on the hub, axle along
Blender Y) so the game can turn them. The game hitches the Aurora Stag to it.
"""
import json
import math
import os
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
PALETTE["canvas"] = ((0.86, 0.78, 0.60), 0.05, 0.3, 0.9, 0.0)
WHEEL_R = 0.19
ALONG_X = (0, math.pi / 2, 0)
ALONG_Y = (math.pi / 2, 0, 0)


def join(parts, name):
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    parts[0].name = name
    return parts[0]


def build_wheel(name, x, y, root):
    """Rim with a dark gap, six spokes and a brass hub."""
    parts = []
    for i in range(12):
        a = math.tau * i / 12
        rim = box("rim", (0.105, 0.05, 0.035), (0, 0, 0), 0, "wood", None, bevel=0.0)
        rim.rotation_euler.y = -a - math.pi / 2
        rim.location = (math.cos(a) * (WHEEL_R - 0.02), 0, math.sin(a) * (WHEEL_R - 0.02))
        parts.append(rim)
    for i in range(3):
        spoke = box("spoke", (WHEEL_R * 1.85, 0.03, 0.028), (0, 0, 0), 0, "stone_lite", None, bevel=0.0)
        spoke.rotation_euler.y = math.pi * i / 3
        parts.append(spoke)
    parts.append(cylinder("hub", 0.045, 0.085, (0, 0, 0), ALONG_Y, "brass", None, verts=10, bevel=0.0))
    for part in parts:
        bpy.ops.object.select_all(action="DESELECT")
        part.select_set(True)
        bpy.context.view_layer.objects.active = part
        bpy.ops.object.transform_apply(location=True, rotation=True)
    wheel = join(parts, name)
    wheel.location = (x, y, WHEEL_R)
    wheel.parent = root
    return wheel


def build_caravan():
    root = _root("caravan")
    b = []
    b.append(box("bed", (0.92, 0.46, 0.06), (0, 0, 0.27), 0, "wood", None))
    for side in (-1, 1):
        b.append(box("board", (0.94, 0.04, 0.17), (0, side * 0.25, 0.37), 0, "wood", None))
        b.append(box("rail", (0.98, 0.055, 0.03), (0, side * 0.25, 0.46), 0, "iron", None, bevel=0.0))
        for x in (-0.3, 0.0, 0.3):
            b.append(box("stake", (0.04, 0.06, 0.2), (x, side * 0.265, 0.37), 0, "iron", None, bevel=0.0))
    b.append(box("tail", (0.04, 0.5, 0.17), (-0.46, 0, 0.37), 0, "wood", None))
    b.append(box("seat", (0.12, 0.5, 0.05), (0.42, 0, 0.47), 0, "wood", None))
    # The cover: five hoops with the cloth sagging between them.
    for x, r in ((-0.36, 0.275), (-0.18, 0.262), (0.0, 0.262), (0.18, 0.275)):
        b.append(cylinder("cloth", r, 0.185, (x, 0, 0.5), ALONG_X, "canvas", None, verts=20, bevel=0.0))
    for x in (-0.45, -0.27, -0.09, 0.09, 0.27):
        b.append(cylinder("hoop", 0.292, 0.03, (x, 0, 0.5), ALONG_X, "pennant", None, verts=20, bevel=0.0))
    b.append(cylinder("mouth", 0.235, 0.01, (0.288, 0, 0.5), ALONG_X, "stone_dark", None, verts=20, bevel=0.0))
    b.append(cylinder("back", 0.235, 0.01, (-0.468, 0, 0.5), ALONG_X, "stone_dark", None, verts=20, bevel=0.0))
    # Load on the seat and at the back, a lantern on its pole.
    b.append(box("crate", (0.13, 0.17, 0.13), (0.4, -0.11, 0.56), 0.2, "stone_lite", None))
    b.append(cylinder("keg", 0.075, 0.14, (0.4, 0.12, 0.57), (0, 0, 0), "wood", None, verts=12))
    b.append(cylinder("keg_band", 0.08, 0.025, (0.4, 0.12, 0.57), (0, 0, 0), "brass", None, verts=12, bevel=0.0))
    b.append(cylinder("pole", 0.015, 0.62, (0.5, 0.24, 0.72), (0, 0, 0), "wood", None, verts=6, bevel=0.0))
    b.append(box("arm", (0.13, 0.02, 0.02), (0.55, 0.24, 1.0), 0, "wood", None, bevel=0.0))
    b.append(box("lantern", (0.075, 0.075, 0.1), (0.6, 0.24, 0.92), 0, "flame", None))
    b.append(box("lantern_cap", (0.1, 0.1, 0.025), (0.6, 0.24, 0.985), 0, "iron", None, bevel=0.0))
    # Axles, and the shafts the animal walks between.
    for x in (-0.28, 0.3):
        b.append(cylinder("axle", 0.022, 0.64, (x, 0, WHEEL_R), ALONG_Y, "iron", None, verts=8, bevel=0.0))
    for side in (-1, 1):
        b.append(box("shaft", (0.62, 0.028, 0.03), (0.76, side * 0.14, 0.27), 0, "wood", None, bevel=0.0))
    body = join(b, "caravan_body")
    body.parent = root
    for x, end in ((-0.28, "back"), (0.3, "front")):
        for side in (-1, 1):
            build_wheel(f"wheel_{end}_{'l' if side > 0 else 'r'}", x, side * 0.335, root)
    return root


def export(root):
    path = f"{PREVIEW_DIR}/caravan.gltf"
    bpy.ops.object.select_all(action="DESELECT")
    for obj in [root] + list(root.children_recursive):
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_yup=True,
                              export_format="GLTF_SEPARATE", export_texture_dir="exported_textures")
    doc = json.load(open(path))
    for image in doc.get("images", []):
        image["uri"] = "../towers3d/textures/" + os.path.basename(image["uri"])
    with open(f"{OUT_DIR}/caravan.gltf", "w") as out:
        json.dump(doc, out, indent="\t")
    shutil.copyfile(f"{PREVIEW_DIR}/caravan.bin", f"{OUT_DIR}/caravan.bin")
    canvas = f"{SHARED_TEXTURES}/canvas.png"
    shutil.copyfile(f"{TEX_DIR}/canvas.png", canvas)


if "Cube" in bpy.data.objects:
    bpy.data.objects.remove(bpy.data.objects["Cube"], do_unlink=True)
caravan = build_caravan()
render_piece(caravan, f"{PREVIEW_DIR}/caravan_a.png", None, CAMERA_PITCH_DEG, -35.0)
render_piece(caravan, f"{PREVIEW_DIR}/caravan_b.png", None, CAMERA_PITCH_DEG, 0.0)
export(caravan)
print("caravan exported")
