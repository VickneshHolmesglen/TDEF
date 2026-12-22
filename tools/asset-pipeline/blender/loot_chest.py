"""Boss loot chest: a banded treasure chest with a hinged lid (2026-12-23).

Run headless from the repo root (it renders previews and exports the model):

    blender --background --factory-startup --python tools/asset-pipeline/blender/loot_chest.py -- <preview_dir>

Built with tower_kit.py's helpers and palette. The exported gltf points at the
tower kit's shared textures (assets/art/towers3d/textures), so it adds none.

Conventions: 1 unit = one kit unit (TowerModel3D.PX_PER_UNIT), stands on z = 0,
front faces -Y (toward the game camera). `Lid` is an empty on the back hinge
that carries every lid part: rotate it about X to open the chest.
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
TEX_DIR = f"{PREVIEW_DIR}/textures"  # tower_kit writes its texture PNGs here

W, D, H = 1.3, 0.84, 0.5  # body width, depth, height
WALL = 0.07


def arc_slab(name, width, radius, x, mat, parent, flat=0.82, bevel=0.01, steps=12):
    """Half-round bar along X: the barrel lid (and, wider, its bands). The
    hinge is at the local origin; the arc's centre sits `D / 2` in front."""
    verts, faces = [], []
    n = steps + 1
    for sx in (x - width / 2, x + width / 2):
        for i in range(n):
            a = math.pi * i / steps
            verts.append((sx, -D / 2 + math.cos(a) * radius, math.sin(a) * radius * flat))
    for i in range(steps):
        faces.append((i, i + 1, n + i + 1, n + i))
    faces.append((0, n, 2 * n - 1, n - 1))
    faces.append(tuple(reversed(range(n))))
    faces.append(tuple(range(n, 2 * n)))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    _finish(obj, mat, bevel, parent)
    return obj


def build_chest():
    root = _root("loot_chest")
    z = 0.06 + H / 2
    # Hollow body on a dark plinth.
    box("plinth", (W + 0.06, D + 0.06, 0.08), (0, 0, 0.04), 0, "iron", root)
    box("floor", (W, D, 0.06), (0, 0, 0.1), 0, "wood", root)
    for side in (-1, 1):
        box(f"wall_x{side}", (WALL, D, H), (side * (W - WALL) / 2, 0, z), 0, "wood", root)
        box(f"wall_y{side}", (W, WALL, H), (0, side * (D - WALL) / 2, z), 0, "wood", root)
        box(f"plank_{side}", (W + 0.01, 0.012, 0.02), (0, -D / 2 - 0.002, z + side * 0.085), 0, "iron", root, 0)
        box(f"rim_y{side}", (W + 0.06, 0.1, 0.07), (0, side * (D / 2 - 0.02), 0.06 + H - 0.02), 0, "gold", root)
        box(f"rim_x{side}", (0.1, D + 0.06, 0.07), (side * (W / 2 - 0.02), 0, 0.06 + H - 0.02), 0, "gold", root)
        # Corner posts and the two front straps.
        for back in (-1, 1):
            box(f"post_{side}_{back}", (0.12, 0.12, H + 0.02), (side * (W / 2 - 0.03), back * (D / 2 - 0.03), z), 0, "gold", root, 0.015)
        box(f"strap_{side}", (0.11, 0.03, H), (side * 0.34, -D / 2 - 0.01, z), 0, "gold", root)
        for k in (-1, 1):
            cylinder(f"stud_{side}_{k}", 0.03, 0.04, (side * 0.34, -D / 2 - 0.03, z + k * 0.13),
                     (math.pi / 2, 0, 0), "iron", root, 10, 0.004)
        cylinder(f"handle_{side}", 0.035, 0.3, (side * (W / 2 + 0.05), 0, z + 0.04), (math.pi / 2, 0, 0), "iron", root, 10)
    # Heap of treasure, seen once the lid is up.
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=1.0, location=(0, 0, 0))
    heap = bpy.context.active_object
    heap.name = "heap"
    heap.scale = (W / 2 - WALL, D / 2 - WALL, 0.2)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    heap.location = (0, 0, 0.42)
    _finish(heap, "gold", 0, root)
    for i in range(16):
        a = i * 2.39996
        r = 0.1 + 0.027 * i
        x, y = math.cos(a) * r, math.sin(a) * r * 0.55
        top = 0.42 + 0.2 * math.sqrt(max(0.05, 1 - (x / 0.58) ** 2 - (y / 0.35) ** 2))
        cylinder(f"coin_{i}", 0.075, 0.022, (x, y, top + 0.012),
                 (0.5 * math.sin(i * 1.7), 0.5 * math.cos(i * 2.3), 0), "gold", root, 12, 0.004)
    _crystal("gem_a", root, (-0.22, -0.04, 0.55), 0.24, 0.07, "rune", (0.35, -0.3))
    _crystal("gem_b", root, (0.26, 0.04, 0.54), 0.2, 0.06, "amber", (-0.2, 0.4))
    # Barrel lid.
    lid = empty("Lid", root, (0, D / 2, 0.06 + H + 0.015))
    arc_slab("lid_wood", W - 0.02, D / 2, 0, "wood", lid)
    for x in (-W / 2 + 0.05, -0.34, 0.34, W / 2 - 0.05):
        arc_slab(f"lid_band_{x:.2f}", 0.12, D / 2 + 0.025, x, "gold", lid)
    box("lid_lip", (W + 0.05, 0.06, 0.07), (0, -D - 0.005, 0.03), 0, "gold", lid)
    box("lock_plate", (0.24, 0.05, 0.26), (0, -D - 0.035, -0.02), 0, "gold", lid, 0.015)
    cylinder("lock_gem", 0.065, 0.05, (0, -D - 0.065, 0.0), (math.pi / 2, 0, 0), "rune", lid, 12, 0.01)
    return root, lid


def export(root):
    path = f"{PREVIEW_DIR}/loot_chest.gltf"
    bpy.ops.object.select_all(action="DESELECT")
    for obj in [root] + list(root.children_recursive):
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_yup=True,
                              export_format="GLTF_SEPARATE", export_texture_dir="exported_textures")
    doc = json.load(open(path))
    for image in doc.get("images", []):
        image["uri"] = "../towers3d/textures/" + os.path.basename(image["uri"])
    os.makedirs(OUT_DIR, exist_ok=True)
    with open(f"{OUT_DIR}/loot_chest.gltf", "w") as out:
        json.dump(doc, out, indent="\t")
    shutil.copyfile(f"{PREVIEW_DIR}/loot_chest.bin", f"{OUT_DIR}/loot_chest.bin")


def join_by_material(parent):
    """One mesh per parent empty (its materials become surfaces): fewer draws."""
    parts = [c for c in parent.children if c.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for c in parts:
        c.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.convert(target="MESH")  # bakes the bevel modifiers before joining
    bpy.ops.object.join()
    parts[0].name = parent.name + "_mesh"


if "Cube" in bpy.data.objects:  # the factory startup scene's cube
    bpy.data.objects.remove(bpy.data.objects["Cube"], do_unlink=True)
chest, chest_lid = build_chest()
join_by_material(chest)
join_by_material(chest_lid)
render_piece(chest, f"{PREVIEW_DIR}/chest_closed.png", None, CAMERA_PITCH_DEG, 24.0)
chest_lid.rotation_euler.x = math.radians(-105)
render_piece(chest, f"{PREVIEW_DIR}/chest_open.png", None, CAMERA_PITCH_DEG, 24.0)
chest_lid.rotation_euler.x = 0.0
export(chest)
print("chest exported")
