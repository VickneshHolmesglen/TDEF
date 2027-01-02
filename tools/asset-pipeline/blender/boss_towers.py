"""Crowns of the towers that bosses give up (boss-blueprints spec 2026-12-27).

Run headless from the repo root (it renders previews and exports the models):

    blender --background --factory-startup --python tools/asset-pipeline/blender/boss_towers.py -- <preview_dir> [piece ...]

Name pieces (`rockslide wraithwood`, `moth` for the loose ember moth) to build only those.
Built with tower_kit.py's palette, scale and rules: a `Crown` pivot facing -Y
and `Tier2`..`Tier4` detail groups. The gltfs use the kit's shared textures.
A crown may also hold a `Slam` node, which TowerModel3D lifts and drops on
every blow (TowerCrownMotion.slam_node), or a `Load` node, which is gone after a
shot and grows back (TowerCrownMotion.load_node), or `Egg0`.. nodes, which
TowerModel3D.show_parts shows one by one (`Glow0`.. on the Prism Horn).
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
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW_DIR = ARGS[0] if ARGS else tempfile.mkdtemp()

exec(open(f"{ROOT}/tools/asset-pipeline/blender/tower_kit.py").read())
TEX_DIR = f"{PREVIEW_DIR}/textures"
CONTAINER_NAMES = CONTAINER_NAMES + ("Slam", "Load", "Spin", "WingL", "WingR", "Body") + tuple(f"Egg{k}" for k in range(10)) + tuple(f"Glow{k}" for k in range(6))
# Colours only the boss towers use; export() ships their textures.
PALETTE.update({
    "slime":      ((0.36, 0.56, 0.20), 0.05, 0.0, 0.35, 0.0),
    "slime_lite": ((0.62, 0.78, 0.36), 0.05, 0.0, 0.35, 0.0),
    "ember":      ((0.98, 0.42, 0.10), 0.05, 0.0, 0.5, 0.0),
    "chitin":     ((0.40, 0.20, 0.31), 0.06, 0.0, 0.45, 0.0),
    "brood":      ((0.74, 0.42, 0.54), 0.05, 0.0, 0.4, 0.0),
    "egg":        ((1.00, 0.72, 0.62), 0.04, 0.0, 0.4, 0.0),
    "shadow":     ((0.36, 0.30, 0.58), 0.05, 0.0, 0.8, 0.0),
    "bone":       ((0.86, 0.80, 0.66), 0.04, 0.0, 0.7, 0.0),
    "gloam":      ((0.55, 0.97, 0.86), 0.03, 0.0, 0.4, 0.0),
    "hide":       ((0.46, 0.49, 0.56), 0.05, 0.0, 0.7, 0.0),
    "clay":       ((0.56, 0.32, 0.25), 0.05, 0.0, 0.7, 0.0),
    "warden":     ((0.32, 0.50, 0.80), 0.05, 0.0, 0.6, 0.0),
    "toad":       ((0.32, 0.44, 0.27), 0.07, 0.0, 0.6, 0.0),
    "cap":        ((0.78, 0.35, 0.17), 0.05, 0.0, 0.5, 0.0),
    "cap_dark":   ((0.54, 0.24, 0.15), 0.05, 0.0, 0.5, 0.0),
    "gill":       ((0.92, 0.86, 0.66), 0.04, 0.0, 0.7, 0.0),
    "spore":      ((0.78, 0.96, 0.36), 0.03, 0.0, 0.4, 0.0),
    "geode":      ((0.25, 0.20, 0.32), 0.06, 0.0, 0.6, 0.0),
    "prism":      ((0.28, 0.66, 0.78), 0.05, 0.0, 0.2, 0.1),
    "prism_deep": ((0.50, 0.36, 0.82), 0.05, 0.0, 0.2, 0.1),
    "prism_hot":  ((0.66, 0.96, 1.00), 0.02, 0.0, 0.2, 0.0),
    "sandstone":  ((0.54, 0.46, 0.31), 0.06, 0.0, 0.8, 0.0),
    "rift":       ((0.42, 0.40, 1.00), 0.04, 0.0, 0.3, 0.0),
    "void":       ((0.10, 0.06, 0.24), 0.05, 0.0, 0.4, 0.0),
})
EMISSIVE.update({"ember": 1.2, "egg": 0.7, "gloam": 2.2, "spore": 1.4, "prism": 0.35, "prism_deep": 0.35, "prism_hot": 1.3, "rift": 1.8, "void": 0.3})
OWN_TEXTURES = ("slime", "slime_lite", "ember", "chitin", "brood", "egg", "shadow", "gloam", "bone",
                "hide", "clay", "warden", "toad", "cap", "cap_dark", "gill", "spore",
                "geode", "prism", "prism_deep", "prism_hot", "sandstone", "rift", "void")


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


def limb(name, start, end, r0, r1, mat, parent, verts=7):
    """A tapering round bar from `start` to `end` (branches, spikes, chains)."""
    start, end = Vector(start), Vector(end)
    axis = end - start
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r0, radius2=r1, depth=axis.length,
                                    location=(start + end) / 2, rotation=axis.to_track_quat("Z", "Y").to_euler())
    obj = _finish(bpy.context.active_object, mat, 0, parent)
    obj.name = name
    return obj


def lump(name, loc, radius, mat, parent, rng, rough=0.16, squash=1.0):
    """A rough round lump: a boulder, a bush."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=radius, location=loc)
    obj = bpy.context.active_object
    for v in obj.data.vertices:
        v.co *= 1 + rng.uniform(-rough, rough)
        v.co.z *= squash
    _finish(obj, mat, 0, parent).name = name
    return obj


def build_weapon_rockslide(x=0.0):
    """Boulderback's own trick: a spiked stone on top of a timber slide."""
    root = _root("weapon_rockslide")
    crown = empty("Crown", root)
    rng = random.Random(9)
    n, r = 8, 0.5
    prism("rim", n, r * 1.03, 0.0, 0.05, "stone_dark", crown)
    prism("deck", n, r, 0.04, 0.06, "stone", crown)
    # The slide falls from back (+Y) to front (-Y).
    back, front = Vector((0, 0.34, 0.5)), Vector((0, -0.6, 0.15))
    way = back - front
    pitch = math.atan2(way.z, way.y)
    middle = (back + front) / 2

    def beam(name, size, off, mat, bevel=0.01):
        obj = box(name, size, (0, 0, 0), 0, mat, crown, bevel=bevel)
        obj.rotation_euler = (pitch, 0, 0)
        obj.location = middle + Vector((off[0], off[1] * math.cos(pitch) - off[2] * math.sin(pitch),
                                        off[1] * math.sin(pitch) + off[2] * math.cos(pitch)))

    for k in range(6):
        beam(f"plank{k}", (0.5, way.length / 6 * 0.9, 0.035), (0, way.length * ((k + 0.5) / 6 - 0.5), 0), "wood")
    for side in (-1, 1):
        beam(f"rail{side}", (0.07, way.length * 1.04, 0.13), (side * 0.27, 0, 0.04), "wood")
        beam(f"cap{side}", (0.09, 0.07, 0.16), (side * 0.27, -way.length / 2, 0.04), "iron")
        beam(f"band{side}", (0.09, 0.05, 0.15), (side * 0.27, 0.05, 0.04), "iron")
        limb(f"post{side}", (side * 0.25, 0.36, 0.08), (side * 0.25, 0.36, 0.56), 0.05, 0.05, "wood", crown)
        limb(f"brace{side}", (side * 0.25, 0.02, 0.08), (side * 0.25, 0.33, 0.4), 0.032, 0.032, "wood", crown)
        horn(f"horn{side}", side, (side * 0.3, 0.38, 0.5), "stone_lite", crown, 0.75)
    # A plate of its shell closes the top of the slide.
    plate("shell", [(-0.3, -0.12), (0.3, -0.12), (0.34, 0.14), (0.2, 0.34), (0.0, 0.42), (-0.2, 0.34), (-0.34, 0.14)], 0.07,
          "stone_dark", crown, (0, 0.44, 0.56), -0.25)
    for k, (a, b) in enumerate(((-0.2, 0.2), (0.0, 0.28), (0.2, 0.2), (-0.1, 0.04), (0.1, 0.04))):
        limb(f"thorn{k}", (a, 0.42, 0.56 + b), (a * 1.1, 0.28, 0.63 + b), 0.045, 0.002, "stone_lite", crown, verts=6)
    load = empty("Load", crown, (0, 0.17, 0.72))  # it grows back from its own middle
    lump("ball", (0, 0, 0), 0.235, "stone", load, rng, 0.07)
    for k in range(16):  # evenly spread spikes
        z = 1 - 2 * (k + 0.5) / 16
        a = k * 2.39996
        out = Vector((math.cos(a) * math.sqrt(1 - z * z), math.sin(a) * math.sqrt(1 - z * z), z))
        limb(f"spike{k}", out * 0.2, out * 0.31, 0.05, 0.004, "stone_lite", load, verts=5)
    _weapon_tiers(crown, n, r, 0.1)
    root.location.x = x
    return root


def lantern(name, top, drop, parent, size=1.0):
    """An amber lantern hanging `drop` below a branch."""
    top = Vector(top)
    at = top - Vector((0, 0, drop))
    limb(f"{name}_chain", top, at, 0.008, 0.008, "iron", parent, verts=5)
    limb(f"{name}_roof", at - Vector((0, 0, 0.05 * size)), at + Vector((0, 0, 0.02)), 0.075 * size, 0.012, "iron", parent, verts=6)
    cylinder(f"{name}_light", 0.05 * size, 0.1 * size, tuple(at - Vector((0, 0, 0.1 * size))), (0, 0, 0), "flame", parent, verts=6)
    cylinder(f"{name}_foot", 0.06 * size, 0.02, tuple(at - Vector((0, 0, 0.155 * size))), (0, 0, 0), "iron", parent, verts=6)


def build_weapon_wraithwood(x=0.0):
    """A cutting of the Hollowbark Elder: a hollow old tree with a face, hung with lanterns."""
    root = _root("weapon_wraithwood")
    crown = empty("Crown", root)
    rng = random.Random(4)
    n, r = 10, 0.46
    prism("rim", n, r * 1.04, 0.0, 0.04, "stone_dark", crown)
    prism("deck", n, r, 0.03, 0.05, "wood", crown)
    # A twisted trunk of four pieces, each leaning another way.
    joints = [(0, 0.03, 0.06), (0.03, 0.02, 0.3), (-0.02, 0.03, 0.5), (0.03, 0.05, 0.68), (0.0, 0.07, 0.8)]
    girth = [0.25, 0.185, 0.17, 0.13, 0.09]
    for k in range(4):
        limb(f"trunk{k}", joints[k], Vector(joints[k + 1]) + Vector((0, 0, 0.02)), girth[k], girth[k + 1], "wood", crown, verts=9)
    for k in range(7):  # roots
        a = k * math.tau / 7 + 0.3
        out = Vector((math.cos(a), math.sin(a), 0))
        limb(f"root{k}", out * 0.15 + Vector((0, 0.03, 0.17)), out * rng.uniform(0.4, 0.47) + Vector((0, 0, 0.09)), 0.07, 0.012,
             "wood", crown, verts=6)
    # The face: two glowing eyes under a brow and a hollow mouth.
    for side in (-1, 1):
        lump(f"socket{side}", (side * 0.075, -0.125, 0.45), 0.052, "stone_dark", crown, rng, 0.05)
        lump(f"eye{side}", (side * 0.075, -0.17, 0.45), 0.03, "rune", crown, rng, 0.0)
        limb(f"brow{side}", (side * 0.015, -0.17, 0.475), (side * 0.16, -0.13, 0.54), 0.03, 0.012, "wood", crown, verts=5)
    lump("mouth", (0.0, -0.15, 0.29), 0.075, "stone_dark", crown, rng, 0.05, 1.35)
    limb("nose", (0.0, -0.15, 0.44), (0.01, -0.22, 0.37), 0.02, 0.028, "wood", crown, verts=5)
    # Branches: three bends each, a leaf bush or a lantern at the tip.
    for k, (side, y, z, reach, up) in enumerate(((-1, 0.0, 0.62, 0.42, 0.24), (1, 0.02, 0.58, 0.44, 0.3), (-1, 0.12, 0.72, 0.26, 0.42),
                                                 (1, 0.14, 0.74, 0.22, 0.46))):
        a = Vector((side * 0.06, y + 0.03, z))
        b = a + Vector((side * reach * 0.5, -0.02, up * 0.25))
        c = a + Vector((side * reach, -0.05 if k < 2 else 0.05, up))
        limb(f"branch{k}a", a, b, 0.055, 0.038, "wood", crown, verts=6)
        limb(f"branch{k}b", b, c, 0.04, 0.012, "wood", crown, verts=6)
        limb(f"twig{k}", b, b + Vector((side * 0.13, -0.06, -0.01)), 0.022, 0.006, "wood", crown, verts=5)
        for j in range(5):
            lump(f"leaves{k}{j}", c + Vector((rng.uniform(-0.12, 0.12), rng.uniform(-0.08, 0.1), rng.uniform(-0.03, 0.09))),
                 rng.uniform(0.07, 0.1), "pennant" if (k + j) % 3 == 0 else "leaf", crown, rng, 0.22, 0.7)
        if k < 2:
            lantern(f"lamp{k}", b + Vector((side * 0.12, -0.06, 0.0)), 0.07, crown)
    _weapon_tiers(crown, n, r, 0.08)
    root.location.x = x
    return root


def ember_moth(parent, at=(0, 0, 0), size=1.0, spread=0.25):
    """An ember moth facing -Y, its wings on WingL/WingR hinges, raised by `spread` radians."""
    rng = random.Random(3)
    body = empty("Body", parent, at)
    body.scale = (size,) * 3
    lump("thorax", (0, -0.03, 0), 0.075, "wood", body, rng, 0.05)
    limb("abdomen", (0, 0.0, 0), (0, 0.2, -0.03), 0.06, 0.02, "ember", body)
    lump("ruff", (0, -0.075, 0.01), 0.062, "flame", body, rng, 0.12)
    lump("head", (0, -0.13, 0.0), 0.045, "wood", body, rng, 0.04)
    for side, hinge in ((-1, "WingL"), (1, "WingR")):
        limb(f"feeler{side}", (side * 0.02, -0.16, 0.02), (side * 0.1, -0.27, 0.07), 0.01, 0.004, "flame", body, verts=5)
        lump(f"eye{side}", (side * 0.03, -0.155, 0.015), 0.016, "flame", body, rng, 0)
        wing = empty(hinge, body, (side * 0.03, -0.02, 0.02))
        wing.rotation_euler = (0, -side * spread, 0)
        # Outlines are (x, z) lying flat: +z points at the head (-Y).
        fore = [(0.0, 0.05), (0.16, 0.2), (0.36, 0.27), (0.47, 0.2), (0.4, 0.05), (0.24, -0.05), (0.0, -0.04)]
        hind = [(0.0, 0.0), (0.24, -0.03), (0.35, -0.12), (0.3, -0.25), (0.17, -0.3), (0.05, -0.17)]
        for name, outline, inner, z in (("fore", fore, 0.68, 0.006), ("hind", hind, 0.66, -0.006)):
            mid = (sum(a for a, _ in outline) / len(outline), sum(b for _, b in outline) / len(outline))
            glow = [(mid[0] + (a - mid[0]) * inner, mid[1] + (b - mid[1]) * inner) for a, b in outline]
            plate(f"{name}{side}", [(side * a, b) for a, b in outline], 0.016, "pennant", wing, (0, 0, z), math.pi / 2)
            plate(f"{name}_glow{side}", [(side * a, b) for a, b in glow], 0.03, "ember", wing, (0, 0, z), math.pi / 2)
            lump(f"{name}_spot{side}", (side * mid[0], -mid[1], z + 0.014), 0.036, "flame", wing, rng, 0, 0.4)
    return body


def build_weapon_emberwing(x=0.0):
    """Pyrewing's brood: an ember moth on a charred snag over a bed of coals."""
    root = _root("weapon_emberwing")
    crown = empty("Crown", root)
    rng = random.Random(12)
    n, r = 10, 0.46
    prism("rim", n, r * 1.04, 0.0, 0.05, "stone_dark", crown)
    prism("deck", n, r, 0.04, 0.05, "stone", crown)
    for k in range(9):  # a ring of rough stones round the coals
        a = k * math.tau / 9
        lump(f"stone{k}", (math.cos(a) * 0.37, math.sin(a) * 0.37, 0.13), rng.uniform(0.075, 0.1), "stone_dark", crown, rng, 0.12, 0.8)
    for k in range(15):
        a, d = k * 2.4, 0.3 * math.sqrt((k + 0.5) / 15)
        lump(f"coal{k}", (math.cos(a) * d, math.sin(a) * d, 0.12), rng.uniform(0.045, 0.07), ("ember", "stone_dark", "ember", "flame", "ember")[k % 5],
             crown, rng, 0.2, 0.8)
    joints = [(0, 0.05, 0.08), (0.03, 0.06, 0.27), (-0.01, 0.05, 0.44), (0.0, 0.02, 0.55)]
    for k in range(3):
        limb(f"snag{k}", joints[k], joints[k + 1], (0.1, 0.08, 0.065)[k], (0.08, 0.065, 0.05)[k], "stone_dark", crown)
    for k, (side, z, out, up) in enumerate(((-1, 0.3, 0.3, 0.24), (1, 0.36, 0.33, 0.2), (1, 0.22, 0.24, 0.05))):
        elbow = Vector((side * out * 0.6, 0.06, z + up * 0.3))
        limb(f"arm{k}a", (0, 0.06, z), elbow, 0.045, 0.03, "stone_dark", crown, verts=6)
        limb(f"arm{k}b", elbow, (side * out, 0.02, z + up), 0.03, 0.006, "stone_dark", crown, verts=6)
        lump(f"tip{k}", (side * out, 0.02, z + up), 0.024, "flame", crown, rng, 0.1)
    limb("perch", (-0.17, 0.0, 0.56), (0.17, 0.0, 0.56), 0.024, 0.024, "stone_dark", crown, verts=6)
    ember_moth(empty("Load", crown, (0, 0.0, 0.64)), size=1.05)
    _weapon_tiers(crown, n, r, 0.09)
    root.location.x = x
    return root


def build_ember_moth(x=0.0):
    """The moth on its own, for the hunt (TowerMothVisual flaps WingL and WingR)."""
    root = _root("ember_moth")
    ember_moth(root, spread=0.0)
    root.location.x = x
    return root


def build_weapon_miremaw(x=0.0):
    """A daughter of the Mire Matriarch: a fat bog slime, all mouth, in a stone tub."""
    root = _root("weapon_miremaw")
    crown = empty("Crown", root)
    rng = random.Random(21)
    n, r = 10, 0.5
    prism("rim", n, r * 1.03, 0.0, 0.05, "stone_dark", crown)
    prism("deck", n, r, 0.04, 0.08, "stone", crown)
    for k in range(n):  # the tub's staves and a hoop of slime over the edge
        a = (k + 0.5) * math.tau / n
        box(f"stave{k}", (0.24, 0.07, 0.17), (math.cos(a) * 0.43, math.sin(a) * 0.43, 0.18), a + math.pi / 2, "wood", crown)
        if k % 2:
            lump(f"drip{k}", (math.cos(a) * 0.45, math.sin(a) * 0.45, 0.22), 0.07, "slime", crown, rng, 0.1, 1.2)
    lump("body", (0, 0.05, 0.36), 0.38, "slime", crown, rng, 0.03, 0.9)
    lump("belly", (0, -0.03, 0.25), 0.36, "slime_lite", crown, rng, 0.03, 0.55)
    # The mouth gapes at the front and a little up, so the high camera looks in.
    look = Vector((0, -math.cos(0.5), math.sin(0.5)))
    side_way, up_way = Vector((1, 0, 0)), Vector((0, math.sin(0.5), math.cos(0.5)))
    mouth = Vector((0, 0.05, 0.37)) + look * 0.29

    def on_lip(angle, wide, tall, out=0.0):
        return mouth + side_way * math.cos(angle) * wide + up_way * math.sin(angle) * tall + look * out

    lips = [on_lip(k * math.tau / 18, 0.245, 0.17, 0.02) for k in range(18)]
    for k in range(18):
        limb(f"lip{k}", lips[k], lips[(k + 1) % 18], 0.05, 0.05, "slime_lite", crown, verts=7)
    outline = [(math.cos(k * math.tau / 18) * 0.24, math.sin(k * math.tau / 18) * 0.165) for k in range(18)]
    plate("gullet", outline, 0.1, "stone_dark", crown, tuple(mouth + look * 0.035), -0.5)
    limb("tongue", on_lip(-1.5, 0, 0.09, 0.04), on_lip(-1.5, 0, 0.17, 0.17), 0.085, 0.07, "pennant", crown)
    lump("tongue_tip", tuple(on_lip(-1.5, 0, 0.21, 0.18)), 0.082, "pennant", crown, rng, 0.05, 0.8)
    for k, angle in enumerate((0.5, 1.05, 1.57, 2.09, 2.64, 3.75, 4.2, 5.22, 5.67)):
        inward = 0.42 if angle < math.pi else 0.5
        limb(f"tooth{k}", on_lip(angle, 0.225, 0.155, 0.07), on_lip(angle, 0.225 * (1 - inward), 0.155 * (1 - inward), 0.11), 0.036, 0.003,
             "stone_lite", crown, verts=5)
    for side in (-1, 1):
        stalk = Vector((side * 0.17, 0.03, 0.62))
        limb(f"stalk{side}", (side * 0.13, 0.08, 0.55), stalk, 0.075, 0.06, "slime", crown)
        lump(f"eye{side}", tuple(stalk + Vector((0, -0.01, 0.05))), 0.085, "flame", crown, rng, 0.0)
        lump(f"pupil{side}", tuple(stalk + Vector((side * -0.008, -0.07, 0.085))), 0.036, "stone_dark", crown, rng, 0.0, 1.3)
    for k, (a, h) in enumerate(((0.5, 0.42), (0.85, 0.55), (2.35, 0.5), (2.75, 0.36))):  # bulrushes behind it
        foot = Vector((math.cos(a) * 0.4, math.sin(a) * 0.4, 0.12))
        tip = foot + Vector((math.cos(a) * 0.05, 0.03, h))
        limb(f"reed{k}", foot, tip, 0.014, 0.01, "leaf", crown, verts=5)
        limb(f"rush{k}", tip - Vector((0, 0, 0.13)), tip - Vector((0, 0, 0.01)), 0.03, 0.026, "wood", crown, verts=6)
    for k in range(6):
        a = rng.uniform(0.3, 2.8)
        lump(f"wart{k}", (math.cos(a) * 0.33, 0.05 + math.sin(a) * 0.3, rng.uniform(0.4, 0.52)), rng.uniform(0.035, 0.055), "slime_lite",
             crown, rng, 0.1)
    _weapon_tiers(crown, n, r, 0.12)
    root.location.x = x
    return root


def build_weapon_broodnest(x=0.0):
    """A clutch of the Warren Queen: ten egg places in a bowl of chitin claws."""
    root = _root("weapon_broodnest")
    crown = empty("Crown", root)
    rng = random.Random(17)
    n, r = 10, 0.5
    prism("rim", n, r * 1.03, 0.0, 0.05, "stone_dark", crown)
    prism("deck", n, r, 0.04, 0.05, "stone", crown)
    lump("bed", (0, 0, 0.13), 0.38, "brood", crown, rng, 0.05, 0.32)
    for k in range(16):  # the padded lip of the bowl
        a = k * math.tau / 16
        lump(f"lip{k}", (math.cos(a) * 0.37, math.sin(a) * 0.37, 0.19), rng.uniform(0.085, 0.1), "brood", crown, rng, 0.08, 0.85)
    # Claws grip the bowl from outside, low in front so the eggs stay in view.
    for k in range(9):
        a = -math.pi / 2 + (k + 0.5) * math.tau / 9
        back = (math.sin(a) + 1) / 2
        out = Vector((math.cos(a), math.sin(a), 0))
        tall = 0.12 + 0.34 * back
        foot, knee = out * 0.47 + Vector((0, 0, 0.07)), out * 0.52 + Vector((0, 0, 0.16 + tall * 0.55))
        limb(f"claw{k}a", foot, knee, 0.06, 0.048, "chitin", crown)
        limb(f"claw{k}b", knee, out * 0.35 + Vector((0, 0, 0.2 + tall)), 0.05, 0.006, "chitin", crown)
        lump(f"knuckle{k}", tuple(knee), 0.055, "chitin", crown, rng, 0.05)
    # Her hood behind: overlapping plates and the crown of bone horns.
    for k, (wide, z, y) in enumerate(((0.3, 0.3, 0.42), (0.25, 0.46, 0.44), (0.18, 0.6, 0.43))):
        plate(f"hood{k}", [(-wide, -0.08), (wide, -0.08), (wide * 0.92, 0.07), (0.0, 0.15), (-wide * 0.92, 0.07)], 0.06, "chitin",
              crown, (0, y, z), -0.2)
    for side in (-1, 1):
        for k, (out, tall) in enumerate(((0.05, 0.27), (0.14, 0.22), (0.22, 0.15))):
            foot = Vector((side * out, 0.42, 0.66 - 0.07 * k))
            limb(f"horn{side}{k}", foot, foot + Vector((side * out * 0.9, 0.02, tall)), 0.035, 0.003, "stone_lite", crown, verts=6)
        for k, (dx, z) in enumerate(((0.075, 0.52), (0.13, 0.45))):  # her four eyes, watching over them
            lump(f"eye{side}{k}", (side * dx, 0.365 + 0.01 * k, z), 0.034 - 0.006 * k, "flame", crown, rng, 0.0)
        lump(f"cap{side}", (side * 0.4, -0.3, 0.23), 0.075, "pennant", crown, rng, 0.05, 0.5)  # rust-capped fungus
        limb(f"stem{side}", (side * 0.4, -0.3, 0.09), (side * 0.4, -0.3, 0.22), 0.026, 0.022, "stone_lite", crown, verts=6)
    # Six eggs lie in the bowl; four more (Fat Clutch) are stacked on them.
    places = [(0.0, 0.0, 0.29)] + [(math.cos(a) * 0.205, math.sin(a) * 0.205, 0.27) for a in (k * math.tau / 5 - math.pi / 2 for k in range(5))]
    places += [(math.cos(a) * 0.115, math.sin(a) * 0.115, 0.45) for a in (k * math.tau / 3 + math.pi / 2 for k in range(3))] + [(0, 0, 0.58)]
    for k, at in enumerate(places):
        egg = empty(f"Egg{k}", crown, at)
        lump(f"egg{k}", (0, 0, 0), 0.098, "egg", egg, rng, 0.02, 1.3)
        for j in range(4):  # spots
            a, z = rng.uniform(0, math.tau), rng.uniform(-0.02, 0.08)
            wide = 0.093 * math.sqrt(max(0.05, 1 - (z / 0.127) ** 2))
            lump(f"spot{k}{j}", (math.cos(a) * wide, math.sin(a) * wide, z), 0.02, "chitin", egg, rng, 0.1)
    _weapon_tiers(crown, n, r, 0.09)
    root.location.x = x
    return root


def build_weapon_gloamhart(x=0.0):
    """The Gloamhart's shade: a stag's skull on a neck of shadow, lights caught in its antlers."""
    root = _root("weapon_gloamhart")
    crown = empty("Crown", root)
    rng = random.Random(8)
    n, r = 8, 0.48
    prism("rim", n, r * 1.04, 0.0, 0.05, "stone_dark", crown)
    prism("deck", n, r, 0.04, 0.06, "stone", crown)
    for k in range(9):  # shadow wells up around it
        a = k * math.tau / 9
        lump(f"pool{k}", (math.cos(a) * 0.25, 0.08 + math.sin(a) * 0.22, 0.1), rng.uniform(0.08, 0.12), "shadow", crown, rng, 0.12, 0.5)
    joints = [Vector(p) for p in ((0, 0.2, 0.08), (0, 0.18, 0.32), (0, 0.1, 0.54), (0, 0.0, 0.68))]
    for k in range(3):
        limb(f"neck{k}", joints[k], joints[k + 1], (0.25, 0.19, 0.15)[k], (0.19, 0.15, 0.12)[k], "shadow", crown, verts=9)
    lump("heart", (0, -0.03, 0.27), 0.085, "gloam", crown, rng, 0.04, 1.35)  # the hollow chest glows
    for k in range(6):  # a ragged mane fans out behind the skull
        t = k / 5
        at = joints[3].lerp(joints[1], t) + Vector((0, 0.07, 0.03))
        for side in (-1, 1):
            limb(f"mane{k}{side}", at, at + Vector((side * (0.24 + 0.08 * t), 0.06, 0.12 - 0.2 * t)), 0.07, 0.004, "shadow", crown, verts=5)
    # The skull looks down over the edge, so the high camera sees its brow and muzzle.
    lump("skull", (0, -0.08, 0.72), 0.17, "bone", crown, rng, 0.03, 0.85)
    limb("muzzle", (0, -0.13, 0.7), (0, -0.42, 0.47), 0.135, 0.07, "bone", crown)
    lump("nose", (0, -0.41, 0.48), 0.07, "stone_dark", crown, rng, 0.05, 0.9)
    limb("ridge", (0, -0.17, 0.84), (0, -0.37, 0.58), 0.03, 0.02, "stone_lite", crown, verts=5)
    for side in (-1, 1):
        lump(f"socket{side}", (side * 0.115, -0.2, 0.735), 0.066, "stone_dark", crown, rng, 0.04)
        lump(f"eye{side}", (side * 0.122, -0.242, 0.752), 0.045, "gloam", crown, rng, 0.0)
        limb(f"ear{side}", (side * 0.13, 0.0, 0.76), (side * 0.36, 0.03, 0.72), 0.06, 0.004, "shadow", crown, verts=6)
        beam = [Vector((side * a, b, c)) for a, b, c in ((0.08, -0.03, 0.84), (0.25, 0.04, 0.97), (0.43, 0.08, 1.13), (0.45, 0.06, 1.36))]
        for k in range(3):
            limb(f"antler{side}{k}", beam[k], beam[k + 1], 0.056 - 0.011 * k, 0.046 - 0.011 * k, "bone", crown, verts=6)
            lump(f"joint{side}{k}", tuple(beam[k + 1]), 0.044 - 0.01 * k, "bone", crown, rng, 0.0)
        tines = [(beam[3], beam[3])]
        for a, b in ((beam[1], (-0.03, -0.04, 0.27)), (beam[1].lerp(beam[2], 0.7), (0.24, -0.03, 0.06)), (beam[2], (0.2, 0.0, 0.16))):
            tines.append((a, a + Vector((side * b[0], b[1], b[2]))))
        for k, (a, b) in enumerate(tines):
            if k:
                limb(f"tine{side}{k}", a, b, 0.034, 0.012, "bone", crown, verts=5)
            lump(f"wisp{side}{k}", tuple(b), 0.056, "gloam", crown, rng, 0.0)
    _weapon_tiers(crown, n, r, 0.1)
    root.location.x = x
    return root


def ogre_head(at, mat, parent, rng, eye, size=1.0):
    """One head of the Twinhead Warden, looking out over the front: jaw, tusks, brow."""
    def p(x, y, z):
        return tuple(Vector(at) + Vector((x, y, z)) * size)

    lump("head", p(0, 0, 0), 0.17 * size, mat, parent, rng, 0.03, 1.02)
    lump("jaw", p(0, -0.08, -0.1), 0.14 * size, mat, parent, rng, 0.03, 0.62)
    limb("brow", p(-0.13, -0.145, 0.05), p(0.13, -0.145, 0.05), 0.045 * size, 0.045 * size, mat, parent)
    lump("nose", p(0, -0.19, -0.01), 0.045 * size, mat, parent, rng, 0.05, 0.9)
    limb("mouth", p(-0.09, -0.2, -0.085), p(0.09, -0.2, -0.085), 0.02 * size, 0.02 * size, "stone_dark", parent, verts=5)
    for side in (-1, 1):
        lump("eye", p(side * 0.07, -0.165, 0.01), 0.033 * size, eye, parent, rng, 0.0)
        limb("tusk", p(side * 0.085, -0.2, -0.1), p(side * 0.11, -0.25, 0.04), 0.03 * size, 0.003, "bone", parent, verts=6)
        limb("ear", p(side * 0.15, 0.0, 0.0), p(side * 0.27, 0.03, 0.05), 0.05 * size, 0.004, mat, parent, verts=5)


def gate_slab(parent, wide, tall, foot, tilt=0.0):
    """The Warden's shield, a slab torn from a gate: planks, iron rim and bands, his blue chevron."""
    w, h = wide / 2, tall
    turn = lambda x, y, z: tuple(Vector(foot) + Vector((x, y * math.cos(tilt) - z * math.sin(tilt), y * math.sin(tilt) + z * math.cos(tilt))))
    outline = [(-w, 0), (w, 0), (w * 1.05, h * 0.78), (w * 0.72, h), (-w * 0.72, h), (-w * 1.05, h * 0.78)]
    plate("slab", outline, 0.09, "wood", parent, tuple(foot), tilt)
    for k in range(6):  # the iron rim
        (ax, az), (bx, bz) = outline[k], outline[(k + 1) % 6]
        limb(f"rim{k}", turn(ax, 0, az), turn(bx, 0, bz), 0.052, 0.052, "iron", parent, verts=6)
    for k in range(1, 5):  # gaps between the planks
        x = (k / 5 - 0.5) * wide
        plate(f"seam{k}", [(x - 0.008, 0.03), (x + 0.008, 0.03), (x + 0.008, h * 0.95), (x - 0.008, h * 0.95)], 0.1, "stone_dark",
              parent, tuple(foot), tilt)
    for z in (0.16, 0.84):
        plate(f"band{z}", [(-w, h * z - 0.03), (w, h * z - 0.03), (w, h * z + 0.03), (-w, h * z + 0.03)], 0.13, "iron", parent, tuple(foot), tilt)
        for k in range(4):
            lump(f"rivet{z}{k}", turn((k / 3 - 0.5) * wide * 0.82, -0.07, h * z), 0.026, "stone_lite", parent, random.Random(k), 0.0)
    for k, z in enumerate((0.36, 0.54)):
        z *= h
        chevron = [(-w * 0.72, z + 0.13), (0, z), (w * 0.72, z + 0.13), (w * 0.72, z + 0.045), (0, z - 0.09), (-w * 0.72, z + 0.045)]
        # Two halves: the outline is hollow above.
        for side in (0, 1):
            half = [chevron[0], chevron[1], chevron[4], chevron[5]] if side == 0 else [chevron[1], chevron[2], chevron[3], chevron[4]]
            plate(f"chevron{k}{side}", half, 0.125, "warden", parent, tuple(foot), tilt)
    return turn


def build_weapon_wardenwall(x=0.0):
    """The Twinhead Warden's two heads, watching over his gate-slab shield."""
    root = _root("weapon_wardenwall")
    crown = empty("Crown", root)
    rng = random.Random(12)
    n, r = 8, 0.5
    prism("rim", n, r * 1.03, 0.0, 0.05, "iron", crown)
    prism("deck", n, r, 0.04, 0.06, "stone", crown)
    lump("shoulders", (0, 0.14, 0.27), 0.33, "hide", crown, rng, 0.03, 0.72)
    limb("strap", (-0.31, 0.02, 0.36), (0.31, 0.02, 0.36), 0.05, 0.05, "wood", crown)
    for side, mat, eye in ((-1, "clay", "flame"), (1, "hide", "rune")):
        at = Vector((side * 0.2, -0.02, 0.63))
        limb(f"neck{side}", (side * 0.13, 0.12, 0.34), at, 0.13, 0.11, mat, crown)
        ogre_head(at, mat, crown, rng, eye, 1.12)
        lump(f"pauldron{side}", (side * 0.38, 0.13, 0.34), 0.135, "iron", crown, rng, 0.02, 0.75)
        limb(f"spike{side}", (side * 0.4, 0.13, 0.4), (side * 0.47, 0.13, 0.56), 0.045, 0.003, "stone_lite", crown, verts=6)
        lump(f"fist{side}", (side * 0.36, -0.34, 0.36), 0.075, mat, crown, rng, 0.05)  # holding on to the slab
        limb(f"arm{side}", (side * 0.4, 0.08, 0.3), (side * 0.39, -0.3, 0.3), 0.075, 0.065, mat, crown)
    # His horned helm on one head, a topknot on the other.
    lump("helm", (0.2, 0.01, 0.75), 0.17, "iron", crown, rng, 0.0, 0.62)
    for side in (-1, 1):
        limb(f"helmhorn{side}a", (0.2 + side * 0.13, 0.02, 0.8), (0.2 + side * 0.23, 0.0, 0.92), 0.04, 0.03, "bone", crown, verts=6)
        limb(f"helmhorn{side}b", (0.2 + side * 0.23, 0.0, 0.92), (0.2 + side * 0.22, -0.02, 1.05), 0.03, 0.003, "bone", crown, verts=6)
    lump("knot", (-0.2, 0.04, 0.83), 0.055, "stone_dark", crown, rng, 0.0)
    limb("topknot", (-0.2, 0.04, 0.85), (-0.24, 0.16, 0.98), 0.045, 0.004, "stone_dark", crown, verts=6)
    gate_slab(crown, 0.68, 0.36, (0, -0.43, 0.07), -0.12)
    _weapon_tiers(crown, n, r, 0.1)
    root.location.x = x
    return root


def build_road_wall(x=0.0):
    """What the tower raises across the road: a wide gate slab on a sill, spikes towards the monsters (-Y)."""
    root = _root("road_wall")
    turn = gate_slab(root, 1.0, 0.62, (0, 0, 0.0), 0.0)
    for side in (-1, 1):  # posts it slides up between
        limb(f"post{side}", (side * 0.56, 0, 0), (side * 0.56, 0, 0.74), 0.075, 0.065, "iron", root, verts=8)
        limb(f"tip{side}", (side * 0.56, 0, 0.74), (side * 0.56, 0, 0.9), 0.07, 0.004, "stone_lite", root, verts=8)
        limb(f"stay{side}", (side * 0.3, 0.3, 0.0), (side * 0.3, 0.05, 0.42), 0.045, 0.04, "wood", root)
    for k in range(5):
        for z in (0.12, 0.5):
            if z > 0.4 and k % 2 == 0 or z < 0.4 and k % 2 == 1:
                continue
            at = ((k - 2) * 0.2, -0.05, z)
            limb(f"spike{k}{z}", at, (at[0], -0.3, z + 0.05), 0.05, 0.003, "stone_lite", root, verts=6)
    # Two small faces look out over the top.
    rng = random.Random(3)
    for side, mat, eye in ((-1, "clay", "flame"), (1, "hide", "rune")):
        ogre_head((side * 0.23, 0.0, 0.7), mat, root, rng, eye, 0.62)
    root.location.x = x
    return root


def toadstool(parent, foot, tall, wide, cap, rng, lean=(0.0, 0.0), sacs=0):
    """A mushroom of the Sporemaw's garden: pale stalk and gills, spotted cap, glowing spore sacs under it."""
    foot = Vector(foot)
    top = foot + Vector((lean[0], lean[1], tall))
    limb("stalk", foot, top, wide * 0.36, wide * 0.24, "gill", parent, verts=8)
    lump("frill", tuple(foot.lerp(top, 0.66)), wide * 0.36, "gill", parent, rng, 0.06, 0.3)
    lump("gills", tuple(top), wide * 0.94, "gill", parent, rng, 0.02, 0.22)
    lump("cap", tuple(top + Vector((0, 0, wide * 0.1))), wide, cap, parent, rng, 0.03, 0.55)
    for k in range(9):
        a, out = k * 2.4 - 1.3, wide * 0.86 * math.sqrt((k + 0.4) / 9)
        z = 0.55 * math.sqrt(max(0.0, wide * wide - out * out))
        lump(f"dot{k}", tuple(top + Vector((math.cos(a) * out, math.sin(a) * out, wide * 0.1 + z))), wide * (0.17 - 0.03 * (k % 3)), "gill",
             parent, rng, 0.1, 0.5)
    for k in range(sacs):
        a = k * math.tau / sacs - 1.2
        lump(f"sac{k}", tuple(top + Vector((math.cos(a) * wide * 0.78, math.sin(a) * wide * 0.78, -wide * 0.2))), wide * 0.17, "spore",
             parent, rng, 0.03, 1.15)


def build_weapon_sporecap(x=0.0):
    """A garden off the Sporemaw's back: one great cap among small ones, over its toothy maw."""
    root = _root("weapon_sporecap")
    crown = empty("Crown", root)
    rng = random.Random(5)
    n, r = 10, 0.5
    prism("rim", n, r * 1.03, 0.0, 0.05, "stone_dark", crown)
    prism("deck", n, r, 0.04, 0.05, "wood", crown)
    lump("hump", (0, 0.05, 0.17), 0.41, "toad", crown, rng, 0.05, 0.5)
    for k in range(7):  # warts and mottling
        a = rng.uniform(0.2, 2.9)
        lump(f"wart{k}", (math.cos(a) * 0.36, 0.05 + math.sin(a) * 0.32, rng.uniform(0.2, 0.28)), rng.uniform(0.04, 0.06), "toad", crown, rng, 0.1)
    # The maw at the front, half sunk in the deck.
    limb("lip_top", (-0.27, -0.32, 0.22), (0.27, -0.32, 0.22), 0.06, 0.06, "toad", crown)
    limb("lip_low", (-0.24, -0.41, 0.11), (0.24, -0.41, 0.11), 0.06, 0.06, "toad", crown)
    limb("throat", (-0.22, -0.35, 0.165), (0.22, -0.35, 0.165), 0.055, 0.055, "stone_dark", crown)
    for k in range(6):
        limb(f"tooth{k}", ((k - 2.5) * 0.083, -0.39, 0.215), ((k - 2.5) * 0.083, -0.42, 0.13), 0.028, 0.003, "bone", crown, verts=5)
    for side in (-1, 1):
        lump(f"lid{side}", (side * 0.2, -0.27, 0.32), 0.085, "toad", crown, rng, 0.02)
        lump(f"eye{side}", (side * 0.2, -0.315, 0.345), 0.066, "spore", crown, rng, 0.0)
        lump(f"pupil{side}", (side * 0.195, -0.372, 0.37), 0.026, "stone_dark", crown, rng, 0.0, 1.5)
    toadstool(crown, (0, 0.1, 0.3), 0.5, 0.36, "cap", rng, (0.02, 0.0), 6)
    for foot, tall, wide, cap, lean in (((-0.33, 0.1, 0.2), 0.3, 0.16, "cap_dark", (-0.1, 0.0)), ((0.34, 0.0, 0.2), 0.24, 0.15, "cap", (0.09, -0.03)),
                                        ((0.24, 0.33, 0.2), 0.36, 0.14, "cap_dark", (0.12, 0.05)), ((-0.18, 0.36, 0.2), 0.3, 0.12, "cap", (-0.12, 0.05)),
                                        ((-0.36, -0.14, 0.14), 0.16, 0.1, "cap", (-0.05, -0.04)), ((0.38, -0.2, 0.1), 0.14, 0.085, "cap_dark", (0.03, -0.04))):
        toadstool(crown, foot, tall, wide, cap, rng, lean)
    _weapon_tiers(crown, n, r, 0.09)
    root.location.x = x
    return root


def build_toadstool(x=0.0):
    """What grows where an infected monster falls."""
    root = _root("toadstool")
    rng = random.Random(31)
    toadstool(root, (0, 0, 0), 0.5, 0.42, "cap", rng, (0.03, 0.0), 7)
    toadstool(root, (0.32, -0.12, 0), 0.24, 0.17, "cap_dark", rng, (0.05, -0.02))
    toadstool(root, (-0.27, -0.18, 0), 0.17, 0.13, "cap", rng, (-0.04, -0.03))
    root.location.x = x
    return root


def shard(name, foot, tip, wide, mat, parent):
    """A six-sided crystal from `foot` to its point at `tip`."""
    foot, tip = Vector(foot), Vector(tip)
    waist = foot.lerp(tip, 0.62)
    limb(name, foot, waist, wide * 0.8, wide, mat, parent, verts=6)
    limb(f"{name}_tip", foot.lerp(tip, 0.61), tip, wide, 0.002, mat, parent, verts=6)


def build_weapon_prismhorn(x=0.0):
    """The Prismhorn's head on a geode: one great crystal horn over the front, a crown of crystals behind it."""
    root = _root("weapon_prismhorn")
    crown = empty("Crown", root)
    rng = random.Random(8)
    n, r = 10, 0.5
    prism("rim", n, r * 1.03, 0.0, 0.05, "brass", crown)
    prism("deck", n, r, 0.04, 0.06, "stone_dark", crown)
    lump("neck", (0, 0.16, 0.2), 0.32, "geode", crown, rng, 0.08, 0.7)
    lump("head", (0, -0.1, 0.3), 0.27, "geode", crown, rng, 0.05, 0.75)
    lump("brow", (0, -0.24, 0.35), 0.15, "geode", crown, rng, 0.04, 0.6)
    for side in (-1, 1):
        limb(f"jaw{side}a", (side * 0.13, -0.26, 0.2), (side * 0.2, -0.45, 0.17), 0.055, 0.045, "geode", crown, verts=6)
        limb(f"jaw{side}b", (side * 0.2, -0.45, 0.17), (side * 0.07, -0.57, 0.16), 0.045, 0.004, "bone", crown, verts=6)
        for k, (ex, ey, ez, size) in enumerate(((0.17, -0.3, 0.33, 0.05), (0.23, -0.2, 0.36, 0.036))):
            lump(f"eye{side}{k}", (side * ex, ey, ez), size, "prism_hot", crown, rng, 0.0)
        limb(f"seam{side}", (side * 0.12, 0.02, 0.485), (side * 0.27, 0.2, 0.36), 0.016, 0.01, "prism", crown, verts=5)
    # The horn, tilted up over the road, in a collar of gold.
    horn_foot, horn_tip = Vector((0, -0.16, 0.4)), Vector((0, -0.3, 1.22))
    limb("collar", horn_foot, horn_foot.lerp(horn_tip, 0.14), 0.145, 0.125, "gold", crown, verts=8)
    shard("horn", horn_foot, horn_tip, 0.115, "prism", crown)
    # Six crystals round the back; each has a white-hot twin that TowerModel3D shows with the heat.
    places = (((-0.12, 0.1, 0.36), (-0.2, 0.17, 0.98), 0.085), ((0.13, 0.12, 0.36), (0.2, 0.2, 0.9), 0.08),
              ((-0.24, 0.16, 0.28), (-0.46, 0.24, 0.72), 0.07), ((0.25, 0.14, 0.28), (0.47, 0.2, 0.68), 0.068),
              ((-0.02, 0.28, 0.3), (0.0, 0.42, 1.08), 0.09), ((0.0, 0.02, 0.42), (0.02, 0.06, 0.82), 0.06))
    for k, (foot, tip, wide) in enumerate(places):
        shard(f"crystal{k}", foot, tip, wide, "prism_deep" if k in (1, 2, 4) else "prism", crown)
        glow = empty(f"Glow{k}", crown, foot)
        shard(f"glow{k}", (0, 0, 0), tuple((Vector(tip) - Vector(foot)) * 1.05), wide * 1.14, "prism_hot", glow)
    for k in range(9):
        a = 0.2 + k * 0.35
        at = Vector((math.cos(a) * 0.4, math.sin(a) * 0.4, 0.09))
        shard(f"small{k}", at, at + Vector((math.cos(a) * 0.08, math.sin(a) * 0.08, rng.uniform(0.12, 0.22))), 0.032,
              ("prism", "prism_deep")[k % 2], crown)
    _weapon_tiers(crown, n, r, 0.1)
    root.location.x = x
    return root


def build_weapon_riftsentinel(x=0.0):
    """The Rift Sentinel's gate: a broken stone ring round a rift, between two obelisks, shards circling over it."""
    root = _root("weapon_riftsentinel")
    crown = empty("Crown", root)
    rng = random.Random(21)
    n, r = 8, 0.5
    prism("rim", n, r * 1.03, 0.0, 0.05, "gold", crown)
    prism("deck", n, r, 0.04, 0.06, "sandstone", crown)
    prism("step", n, r * 0.7, 0.09, 0.05, "sandstone", crown)
    middle, lean = Vector((0, 0.06, 0.58)), -0.3  # leans back to face the high camera
    turn = lambda a, out, y=0.0: middle + Vector((
        math.cos(a) * out, y * math.cos(lean) - math.sin(a) * out * math.sin(lean), y * math.sin(lean) + math.sin(a) * out * math.cos(lean)))
    disc = [(math.cos(k * math.tau / 20) * 0.33, math.sin(k * math.tau / 20) * 0.33) for k in range(20)]
    plate("rift", disc, 0.03, "void", crown, tuple(middle), lean)
    for k in range(3):  # a swirl of light in it
        for j in range(7):
            a, out = k * math.tau / 3 + j * 0.42, 0.29 - j * 0.04
            b, out2 = a + 0.42, out - 0.04
            limb(f"swirl{k}{j}", turn(a, out, -0.03), turn(b, out2, -0.03), 0.026 - j * 0.0025, 0.0235 - j * 0.0025, "rift", crown, verts=5)
    for k in range(12):  # the ring; two stones at the top right are missing
        if k in (1, 2):
            continue
        a = k * math.tau / 12 + math.tau / 24
        limb(f"stone{k}", turn(a - 0.235, 0.42), turn(a + 0.235, 0.42), 0.092, 0.092, "sandstone", crown, verts=6)
        if k % 3 == 0:
            limb(f"band{k}", turn(a - 0.06, 0.42), turn(a + 0.06, 0.42), 0.106, 0.106, "gold", crown, verts=6)
        else:
            lump(f"rune{k}", tuple(turn(a, 0.42, -0.088)), 0.026, "rift", crown, rng, 0.0)
    for side in (-1, 1):
        foot = Vector((side * 0.42, -0.1, 0.08))
        limb(f"obelisk{side}", foot, foot + Vector((0, 0, 0.5)), 0.085, 0.06, "sandstone", crown, verts=4)
        limb(f"cap{side}", foot + Vector((0, 0, 0.5)), foot + Vector((0, 0, 0.62)), 0.066, 0.002, "gold", crown, verts=4)
        limb(f"glyph{side}", foot + Vector((0, -0.062, 0.12)), foot + Vector((0, -0.05, 0.4)), 0.016, 0.013, "rift", crown, verts=4)
    spin = empty("Spin", crown, (0, 0.06, 0.0))
    for k in range(5):  # what is left of the missing stones, and crystals off its back
        a = k * math.tau / 5
        at = Vector((math.cos(a) * 0.36, math.sin(a) * 0.36, 1.16 + 0.08 * (k % 2)))
        if k % 2:
            lump(f"debris{k}", tuple(at), 0.07, "sandstone", spin, rng, 0.2)
        else:
            shard(f"crystal{k}", at - Vector((0, 0, 0.11)), at + Vector((0, 0, 0.13)), 0.05, "rift", spin)
    _weapon_tiers(crown, n, r, 0.1)
    root.location.x = x
    return root


def export(root):
    name = root.name
    for group in root.children_recursive:  # preview the tier the towers ship at
        if group.name in ("Tier3", "Tier4") or group.name.startswith("Glow"):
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
        if os.path.splitext(os.path.basename(image["uri"]))[0] in OWN_TEXTURES:
            shutil.copyfile(f"{PREVIEW_DIR}/{image['uri']}", f"{OUT_DIR}/{image['uri']}")
        assert os.path.exists(f"{OUT_DIR}/{image['uri']}"), image["uri"]
    shutil.copyfile(path, f"{OUT_DIR}/{name}.gltf")
    shutil.copyfile(f"{PREVIEW_DIR}/{name}.bin", f"{OUT_DIR}/{name}.bin")
    print(name, "exported", [n["name"] for n in doc["nodes"]])


for builder in (build_weapon_headsman, build_weapon_maul, build_weapon_rockslide, build_weapon_wraithwood,
                build_weapon_emberwing, build_ember_moth, build_weapon_miremaw, build_weapon_broodnest,
                build_weapon_gloamhart, build_weapon_wardenwall, build_road_wall, build_weapon_sporecap, build_toadstool,
                build_weapon_prismhorn, build_weapon_riftsentinel) if globals().get("BUILD_BOSSES", True) else ():  # ordinary_towers.py only wants the shapes
    if ARGS[1:] and builder.__name__.rsplit("_", 1)[1] not in ARGS[1:]:
        continue
    clear_scene_objects()
    export(builder())
