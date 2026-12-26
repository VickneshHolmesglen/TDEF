"""Crowns of the towers that bosses give up (boss-blueprints spec 2026-12-27).

Run headless from the repo root (it renders previews and exports the models):

    blender --background --factory-startup --python tools/asset-pipeline/blender/boss_towers.py -- <preview_dir>

Built with tower_kit.py's palette, scale and rules: a `Crown` pivot facing -Y
and `Tier2`..`Tier4` detail groups. The gltfs use the kit's shared textures.
A crown may also hold a `Slam` node, which TowerModel3D lifts and drops on
every blow (TowerCrownMotion.slam_node).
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
OUT_DIR = f"{ROOT}/assets/art/towers3d"
PREVIEW_DIR = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else tempfile.mkdtemp()

exec(open(f"{ROOT}/tools/asset-pipeline/blender/tower_kit.py").read())
TEX_DIR = f"{PREVIEW_DIR}/textures"
CONTAINER_NAMES = CONTAINER_NAMES + ("Slam",)


def plate(name, outline, thickness, mat, parent, loc=(0, 0, 0), tilt=0.0):
    """A flat shape cut from `outline` (x, z points), standing up and facing -Y."""
    mesh = bpy.data.meshes.new(name)
    n = len(outline)
    verts = [(x, s * thickness / 2, z) for s in (-1, 1) for x, z in outline]
    faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
    faces += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    _finish(obj, mat, 0.008, None)
    obj.location, obj.rotation_euler, obj.parent = loc, (tilt, 0, 0), parent
    return obj


def horn(prefix, side, root_at, mat, parent, size=1.0):
    """A tusk curving up and out of the deck in three shrinking pieces."""
    at, lean = Vector(root_at), 0.75
    for k, (length, wide, tip) in enumerate(((0.15, 0.055, 0.045), (0.14, 0.045, 0.03), (0.13, 0.03, 0.003))):
        axis = Vector((side * math.sin(lean), 0, math.cos(lean)))
        mid = at + axis * length * size * 0.48
        bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=wide * size, radius2=tip * size, depth=length * size,
                                        location=mid, rotation=(0, side * lean, 0))
        _finish(bpy.context.active_object, mat, 0, parent).name = f"{prefix}{k}"
        at += axis * length * size * 0.94
        lean -= 0.5


def build_weapon_headsman(x=0.0):
    """The Warlord's executioner's axe, stuck in its block between two tusks."""
    root = _root("weapon_headsman")
    crown = empty("Crown", root)
    n, r = 10, 0.47
    prism("rim", n, r * 1.04, 0.0, 0.035, "iron", crown)
    prism("deck", n, r, 0.03, 0.06, "wood", crown)
    cylinder("block", 0.2, 0.17, (0, 0.02, 0.17), (0, 0, 0), "wood", crown, verts=12, bevel=0.015)
    cylinder("block_hoop", 0.207, 0.035, (0, 0.02, 0.2), (0, 0, 0), "iron", crown, verts=12)
    lean = 0.3  # the haft leans back, so the blades face the high camera
    up = Vector((0, math.sin(lean), math.cos(lean)))
    foot = Vector((0, -0.03, 0.2))
    haft = 0.72
    cylinder("haft", 0.034, haft, tuple(foot + up * haft / 2), (-lean, 0, 0), "wood", crown, verts=8)
    cylinder("grip", 0.041, 0.13, tuple(foot + up * 0.16), (-lean, 0, 0), "pennant", crown, verts=8)
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.045, radius2=0.0, depth=0.13,
                                    location=tuple(foot + up * (haft + 0.06)), rotation=(-lean, 0, 0))
    _finish(bpy.context.active_object, "iron", 0, crown).name = "spike"
    head = foot + up * (haft - 0.14)
    for side in (-1, 1):
        # A bearded crescent: narrow at the haft, sweeping out to a long edge.
        cheek = [(0.02, 0.06), (0.12, 0.085), (0.21, 0.2), (0.29, 0.1), (0.315, 0.0), (0.29, -0.13), (0.21, -0.25),
                 (0.13, -0.1), (0.02, -0.06)]
        edge = [(0.21, 0.2), (0.265, 0.2), (0.345, 0.11), (0.37, 0.0), (0.345, -0.14), (0.265, -0.26), (0.21, -0.25),
                (0.29, -0.13), (0.315, 0.0), (0.29, 0.1)]
        plate(f"cheek{side}", [(side * a, b) for a, b in cheek], 0.05, "iron", crown, tuple(head), -lean)
        plate(f"edge{side}", [(side * a, b) for a, b in edge], 0.03, "stone_lite", crown, tuple(head), -lean)
        horn(f"horn{side}", side, (side * 0.3, -0.1, 0.07), "stone_lite", crown)
    cylinder("socket", 0.06, 0.16, tuple(head), (-lean, 0, 0), "brass", crown, verts=8)
    # The warlord's colours hang over the front of the block.
    plate("cloth", [(-0.09, 0.1), (0.09, 0.1), (0.09, -0.06), (0.0, -0.13), (-0.09, -0.06)], 0.02, "pennant", crown,
          (0, -0.2, 0.18), 0.12)
    _weapon_tiers(crown, n, r, 0.09)
    root.location.x = x
    return root


def build_weapon_maul(x=0.0):
    """The Cairn Ogre's stone maul in a timber frame, ready to drop."""
    root = _root("weapon_maul")
    crown = empty("Crown", root)
    rng = random.Random(5)
    n, r = 8, 0.52
    prism("rim", n, r * 1.03, 0.0, 0.05, "stone_dark", crown)
    prism("deck", n, r, 0.04, 0.06, "stone", crown)
    prism("anvil", n, 0.29, 0.1, 0.035, "stone_dark", crown)
    for i, (a, rad) in enumerate(corners(n, r * 0.93)):
        s = rng.uniform(0.07, 0.11)
        box(f"rock{i}", (s, s * 0.8, s), (math.cos(a) * rad, math.sin(a) * rad, 0.11), rng.uniform(0, 3), "stone_lite", crown,
            bevel=0.018)
    for side in (-1, 1):
        box(f"post{side}", (0.075, 0.1, 0.84), (side * 0.4, 0.08, 0.5), 0, "wood", crown)
        box(f"shoe{side}", (0.1, 0.13, 0.1), (side * 0.4, 0.08, 0.14), 0, "iron", crown)
        horn(f"tusk{side}", side, (side * 0.4, 0.08, 0.93), "stone_lite", crown, 0.7)
    for k, y in enumerate((-0.01, 0.17)):  # two beams, the haft slides between them
        box(f"beam{k}", (0.94, 0.05, 0.09), (0, y, 0.88), 0, "wood", crown)
    slam = empty("Slam", crown)
    cylinder("haft", 0.045, 0.78, (0, 0.08, 0.76), (0, 0, 0), "wood", slam, verts=8)
    cylinder("wrap", 0.053, 0.14, (0, 0.08, 1.04), (0, 0, 0), "pennant", slam, verts=8)
    cylinder("knob", 0.065, 0.06, (0, 0.08, 1.14), (0, 0, 0), "brass", slam, verts=8)
    # The head: a rough boulder block strapped with iron, sitting on the anvil.
    box("head", (0.5, 0.36, 0.28), (0, 0.04, 0.28), 0, "stone_lite", slam, bevel=0.05)
    for side in (-1, 1):
        box(f"strap{side}", (0.055, 0.385, 0.305), (side * 0.15, 0.04, 0.28), 0, "iron", slam)
        box(f"cap{side}", (0.05, 0.27, 0.2), (side * 0.255, 0.04, 0.28), 0, "stone", slam, bevel=0.02)
    box("rune", (0.09, 0.02, 0.1), (0, -0.145, 0.28), math.pi / 1, "rune", slam, bevel=0)
    _weapon_tiers(crown, n, r, 0.1)
    root.location.x = x
    return root


def export(root):
    name = root.name
    for group in root.children_recursive:  # preview the tier the towers ship at
        if group.name in ("Tier3", "Tier4"):
            for c in group.children_recursive:
                c.hide_render = True
    render_piece(root, f"{PREVIEW_DIR}/{name}.png", None, CAMERA_PITCH_DEG, -20.0)
    for c in root.children_recursive:
        c.hide_render = False
    bake_piece(root)
    path = f"{PREVIEW_DIR}/{name}.gltf"
    export_gltf_shared(root, path)
    doc = json.load(open(path))
    for image in doc.get("images", []):
        assert os.path.exists(f"{OUT_DIR}/{image['uri']}"), image["uri"]
    shutil.copyfile(path, f"{OUT_DIR}/{name}.gltf")
    shutil.copyfile(f"{PREVIEW_DIR}/{name}.bin", f"{OUT_DIR}/{name}.bin")
    print(name, "exported", [n["name"] for n in doc["nodes"]])


for builder in (build_weapon_headsman, build_weapon_maul):
    clear_scene_objects()
    export(builder())
