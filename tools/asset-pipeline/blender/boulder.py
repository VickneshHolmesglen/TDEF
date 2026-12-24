"""Rolling boulder map hazard: a chipped, faceted rock (2026-12-25).

Run headless from the repo root (it renders a preview and exports the model):

    blender --background --factory-startup --python tools/asset-pipeline/blender/boulder.py -- <preview_dir>

Built with tower_kit.py's palette; the gltf points at the tower kit's shared
textures (assets/art/towers3d/textures), so it adds none. Radius ~1 unit around
the origin, so the game can spin it about its centre. Dark and light facets
make the spin readable from the game camera.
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


def build_boulder():
    rng = random.Random(7)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=1.0, location=(0, 0, 0))
    rock = bpy.context.active_object
    rock.name = "boulder"
    # Cut flat chips: push every vertex beyond a plane back onto it.
    planes = []
    for _ in range(15):
        z = rng.uniform(-1, 1)
        a = rng.uniform(0, math.tau)
        r = math.sqrt(1 - z * z)
        planes.append((Vector((r * math.cos(a), r * math.sin(a), z)), rng.uniform(0.76, 0.9)))
    for v in rock.data.vertices:
        for normal, limit in planes:
            over = v.co.dot(normal) - limit
            if over > 0:
                v.co -= normal * over
        v.co *= 1.0 + rng.uniform(-0.012, 0.012)
    for name in ("stone_lite", "stone", "stone_dark"):
        rock.data.materials.append(material(name))
    dark = [Vector(d).normalized() for d in ((0.2, -1, 0.35), (-0.9, 0.5, 0.2), (0.6, 0.5, -0.8))]
    chips = set(range(0, len(planes), 3))
    for p in rock.data.polygons:
        n = p.center.normalized()
        flat = max(range(len(planes)), key=lambda i: p.normal.dot(planes[i][0]))
        p.material_index = 1 if flat in chips else 0
        if any(n.dot(d) > 0.955 for d in dark):
            p.material_index = 2
        p.use_smooth = False
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.cube_project(cube_size=1.0)
    bpy.ops.object.mode_set(mode="OBJECT")
    return rock


def export(obj):
    path = f"{PREVIEW_DIR}/boulder.gltf"
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_yup=True,
                              export_format="GLTF_SEPARATE", export_texture_dir="exported_textures")
    doc = json.load(open(path))
    for image in doc.get("images", []):
        image["uri"] = "../towers3d/textures/" + os.path.basename(image["uri"])
    with open(f"{OUT_DIR}/boulder.gltf", "w") as out:
        json.dump(doc, out, indent="\t")
    shutil.copyfile(f"{PREVIEW_DIR}/boulder.bin", f"{OUT_DIR}/boulder.bin")


if "Cube" in bpy.data.objects:
    bpy.data.objects.remove(bpy.data.objects["Cube"], do_unlink=True)
rock = build_boulder()
root = _root("boulder_root")
rock.parent = root
render_piece(root, f"{PREVIEW_DIR}/boulder.png", None, CAMERA_PITCH_DEG, 24.0)
export(rock)
print("boulder exported")
