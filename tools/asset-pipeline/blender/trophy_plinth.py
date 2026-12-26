"""The plinths of the Sanctuary's Trophy Court (trophy-court spec 2026-12-27).

Run headless from the repo root (it renders a preview and exports the model):

    blender --background --factory-startup --python tools/asset-pipeline/blender/trophy_plinth.py -- <preview_dir>

Built with tower_kit.py's palette, one unit wide, standing on z = 0 with its
brass plaque toward the viewer (-Y). A statue stands on top at TOP_Z, which
TownTrophies.PLINTH_TOP repeats. The gltf points at the tower kit's shared
textures (assets/art/towers3d/textures), so it adds none.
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
PREVIEW_DIR = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else tempfile.mkdtemp()

exec(open(f"{ROOT}/tools/asset-pipeline/blender/tower_kit.py").read())
TEX_DIR = f"{PREVIEW_DIR}/textures"
TOP_Z = 0.56


def build_plinth():
    root = _root("trophy_plinth")
    box("step", (1.0, 1.0, 0.1), (0, 0, 0.05), 0, "stone", root, bevel=0.02)
    box("foot", (0.86, 0.86, 0.08), (0, 0, 0.14), 0, "stone_lite", root, bevel=0.02)
    box("body", (0.7, 0.7, 0.3), (0, 0, 0.31), 0, "stone", root, bevel=0.012)
    box("cap", (0.86, 0.86, TOP_Z - 0.45), (0, 0, (TOP_Z + 0.45) / 2), 0, "stone_lite", root, bevel=0.02)
    for x in (-0.33, 0.33):
        for y in (-0.33, 0.33):
            box(f"pilaster{x}{y}", (0.11, 0.11, 0.29), (x, y, 0.31), 0, "stone_lite", root, bevel=0.01)
    # The plaque, on a dark inlay.
    box("inlay", (0.44, 0.03, 0.22), (0, -0.355, 0.315), 0, "stone_dark", root, bevel=0.0)
    box("plaque", (0.36, 0.03, 0.15), (0, -0.37, 0.315), 0, "brass", root, bevel=0.008)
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
export(build_plinth())
