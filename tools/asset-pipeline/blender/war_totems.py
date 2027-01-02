"""War totems: one carved post per kind (fury, mending, stone), 2027-01-03.

Run headless from the repo root (it renders previews and exports the models):

    blender --background --factory-startup --python tools/asset-pipeline/blender/war_totems.py -- <preview_dir>

Built with tower_kit.py's palette and scale (1 unit = one cell, standing on z = 0). The gltfs
point at the shipped kit textures (assets/art/towers3d/textures), so they add none.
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
TEXTURES = f"{ROOT}/assets/art/towers3d/textures"
PREVIEW_DIR = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else tempfile.mkdtemp()

exec(open(f"{ROOT}/tools/asset-pipeline/blender/tower_kit.py").read())
PALETTE.update({
    "bone":  ((0.84, 0.78, 0.64), 0.05, 0.0, 0.7, 0.0),
    "ember": ((0.98, 0.42, 0.10), 0.05, 0.0, 0.5, 0.0),
    "spore": ((0.78, 0.96, 0.36), 0.03, 0.0, 0.4, 0.0),
    "bramble": ((0.24, 0.36, 0.13), 0.05, 0.0, 0.8, 0.0),
    "pennant_red": ((0.62, 0.12, 0.10), 0.04, 0.0, 0.8, 0.0),
})
EMISSIVE.update({"ember": 1.2, "spore": 1.4})


def _make_texture(name, rgb, amp, streak, size=256, seed=0):  # the shipped paintings
    return bpy.data.images.load(f"{TEXTURES}/{name}.png", check_existing=True)


def spike(name, base, tip, radius, mat, root):
    """A horn or fang: a cone from `base` to `tip`."""
    a, b = Vector(base), Vector(tip)
    bpy.ops.mesh.primitive_cone_add(vertices=7, radius1=radius, radius2=0.0, depth=(b - a).length, location=(a + b) / 2,
                                    rotation=(b - a).to_track_quat("Z", "Y").to_euler())
    obj = bpy.context.active_object
    bpy.ops.object.transform_apply(rotation=True)
    _finish(obj, mat, 0, root).name = name


def slab(name, size, loc, rot, mat, root, bevel=0.012):
    obj = box(name, size, (0, 0, 0), 0, mat, None, bevel=bevel)
    obj.location, obj.rotation_euler, obj.parent = loc, rot, root


def face(prefix, z, size, glow, root, wood="wood"):
    """A carved head looking at the camera (-Y): brow, eyes, nose and a mouth full of fangs."""
    s = size
    box(f"{prefix}_head", (s, s * 0.92, s), (0, 0, z + s / 2), 0, wood, root, bevel=0.03)
    front = -s * 0.46
    for side in (-1, 1):
        slab(f"{prefix}_brow{side}", (s * 0.5, s * 0.2, s * 0.16), (side * s * 0.24, front - 0.01, z + s * 0.77),
             (0, side * -0.35, 0), "stone_dark", root)
        box(f"{prefix}_eye{side}", (s * 0.24, s * 0.1, s * 0.17), (side * s * 0.25, front - 0.012, z + s * 0.58), 0, glow, root, bevel=0.008)
        slab(f"{prefix}_ear{side}", (s * 0.12, s * 0.5, s * 0.4), (side * s * 0.55, 0, z + s * 0.62), (0, side * 0.3, 0), "stone_dark", root)
        for i in (0, 1):
            x = side * s * (0.1 + 0.2 * i)
            spike(f"{prefix}_fang{side}{i}", (x, front - 0.02, z + s * 0.3), (x, front - 0.03, z + s * (0.06 + 0.06 * i)), s * 0.07, "bone", root)
    box(f"{prefix}_nose", (s * 0.18, s * 0.22, s * 0.24), (0, front - 0.02, z + s * 0.48), 0, "stone_dark", root, bevel=0.01)
    box(f"{prefix}_mouth", (s * 0.66, s * 0.06, s * 0.2), (0, front - 0.004, z + s * 0.2), 0, "stone_dark", root, bevel=0.0)


def post(name, glow):
    """What every totem has: earth-breaking stones, two heads and a hide band. Returns (root, top z)."""
    root = _root(name)
    for i in range(7):
        a = math.tau * i / 7 + 0.3
        slab(f"rock{i}", (0.2, 0.15, 0.16 + 0.05 * (i % 3)), (0.3 * math.cos(a), 0.3 * math.sin(a), 0.07),
             (0.35 * math.sin(a), -0.35 * math.cos(a), a), ("stone", "stone_lite", "stone_dark")[i % 3], root, bevel=0.02)
    prism("stump", 8, 0.2, 0, 0.16, "wood", root, bevel=0.02)
    face("low", 0.14, 0.42, glow, root)
    prism("band", 8, 0.235, 0.55, 0.08, "pennant_red", root, bevel=0.012)
    face("high", 0.62, 0.36, glow, root)
    return root, 0.98


def build_fury():
    """Great horns and a burning crown."""
    root, top = post("war_totem_fury", "ember")
    for side in (-1, 1):
        cylinder(f"horn_root{side}", 0.06, 0.2, (side * 0.24, 0, top - 0.08), (0, side * 1.15, 0), "bone", root, verts=8)
        spike(f"horn{side}", (side * 0.32, 0, top - 0.06), (side * 0.47, -0.02, top + 0.34), 0.062, "bone", root)
    prism("bowl", 8, 0.12, top, 0.1, "iron", root, top_radius=0.19)
    for i, (x, y, h) in enumerate(((0, 0, 0.42), (0.09, 0.03, 0.27), (-0.09, 0.02, 0.3), (0.01, -0.08, 0.22))):
        spike(f"flame{i}", (x, y, top + 0.08), (x * 1.3, y, top + 0.08 + h), 0.085, "flame" if i == 0 else "ember", root)
    return root


def build_mending():
    """A glowing bud in a bowl of thorny leaves."""
    root, top = post("war_totem_mending", "spore")
    for i in range(7):
        a = math.tau * (i + 0.5) / 7
        out = Vector((math.cos(a), math.sin(a), 0))
        slab(f"leaf{i}", (0.17, 0.035, 0.34), tuple(out * 0.19 + Vector((0, 0, top + 0.13))), (-0.6, 0, a - math.pi / 2), "bramble", root)
        spike(f"thorn{i}", tuple(out * 0.27 + Vector((0, 0, top + 0.24))), tuple(out * 0.37 + Vector((0, 0, top + 0.4))), 0.05, "bramble", root)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.17, location=(0, 0, top + 0.24))
    bud = bpy.context.active_object
    bud.scale.z = 1.25
    bpy.ops.object.transform_apply(scale=True)
    _finish(bud, "spore", 0, root).name = "bud"
    return root


def build_stone():
    """A broad slab of rune stone, like a shield held overhead."""
    root, top = post("war_totem_stone", "rune")
    box("plinth", (0.34, 0.3, 0.07), (0, 0, top + 0.03), 0, "stone_dark", root, bevel=0.015)
    box("shield", (0.62, 0.16, 0.36), (0, 0, top + 0.25), 0, "stone_lite", root, bevel=0.035)
    slab("peak", (0.34, 0.15, 0.34), (0, 0, top + 0.42), (0, math.pi / 4, 0), "stone_lite", root, bevel=0.03)
    for side in (-1, 1):
        slab(f"rune{side}", (0.06, 0.03, 0.3), (side * 0.11, -0.085, top + 0.31), (0, side * 0.62, 0), "rune", root, bevel=0.0)
        box(f"stud{side}", (0.07, 0.19, 0.07), (side * 0.24, 0, top + 0.15), 0, "iron", root, bevel=0.01)
    return root


def export(root):
    """Rubble.py's export: one mesh, its images pointed at the kit's textures."""
    name = root.name
    render_piece(root, f"{PREVIEW_DIR}/{name}.png", None, CAMERA_PITCH_DEG, 0.0)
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
    bpy.data.objects.remove(joined, do_unlink=True)


if "Cube" in bpy.data.objects:
    bpy.data.objects.remove(bpy.data.objects["Cube"], do_unlink=True)
for build in (build_fury, build_mending, build_stone):
    export(build())
