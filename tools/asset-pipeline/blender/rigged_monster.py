"""Rigged painted monsters (ADR-0045 phase 2), Blender built-ins only.

One bone list drives everything:
  1. the body mesh: a vertex at every bone end, joined by edges, with the
     Skin modifier wrapping a hull of the given radii, then Subdivision; both
     applied, so it is one smooth closed mesh;
  2. the armature: the same bones, parented as listed;
  3. skinning: the mesh is bound with automatic (heat) weights. Rigid props
     (eyes, dagger, belt) are parented to a single bone.
Poses are rotations about the world Y axis per bone (side view, the creature
faces +X), keyframed into one action ("idle" at frame 1, "walk" at 2-5), so
the same rig renders the sprite frames and exports as a rigged, animated glb
for a later 3D unit pass (ADR-0043 roadmap: towers -> terrain -> units).

    exec(open(r"G:/TDef/tools/asset-pipeline/blender/rigged_monster.py").read())
    build_rigged("goblin_runner")
    paint_rigged("goblin_runner")          # reference paint baked in (ref_paint.py)
    render_rigged("goblin_runner")        # frames to assets/source/3d/units/monsters
    export_rigged("goblin_runner")        # assets/source/3d/units/rigged/goblin_runner.glb
"""
import bpy, math
from mathutils import Vector, Matrix

exec(open(r"G:/TDef/tools/asset-pipeline/blender/painted_kit.py").read())
exec(open(r"G:/TDef/tools/asset-pipeline/blender/ref_paint.py").read())

RAW = r"G:/TDef/assets/source/3d/units/"
COLL = "Rigged"


# ---------------------------------------------------------------- skin graph
# A body is a graph of shaped nodes, denser than the rig (2026-11-08 rebuild):
# calves, elbows, a belly, palms with fingers, heel/ball/toes, a skull with
# brow, snout and jaw. One Skin hull wraps it all, so hands, ears and face
# are one closed mesh. nodes: name -> (position, radius); radius is a float
# or (rx, ry). Names ending ".L" are mirrored to ".R" (y negated), and so are
# edges touching them. The creature faces +X, Y is its left, Z is up.

def _mirror(nodes, edges):
    out = dict(nodes)
    for k, (p, r) in nodes.items():
        if k.endswith(".L"):
            out[k[:-2] + ".R"] = ((p[0], -p[1], p[2]), r)
    e = list(edges)
    for a, b in edges:
        if a.endswith(".L") or b.endswith(".L"):
            e.append((a.replace(".L", ".R"), b.replace(".L", ".R")))
    return out, e


def skin_body(nodes, edges, key, root, levels=2):
    """The Skin hull over the node graph, subdivided and applied: one smooth
    closed mesh named "body"."""
    nodes, edges = _mirror(nodes, edges)
    names = list(nodes)
    idx = {k: i for i, k in enumerate(names)}
    me = bpy.data.meshes.new("body")
    me.from_pydata([nodes[k][0] for k in names], [(idx[a], idx[b]) for a, b in edges], [])
    o = bpy.data.objects.new("body", me)
    _COLL.objects.link(o)
    sk = o.modifiers.new("skin", "SKIN")
    sk.use_smooth_shade = True
    sk.branch_smoothing = 0.5
    for k in names:
        r = nodes[k][1]
        me.skin_vertices[0].data[idx[k]].radius = (r, r) if isinstance(r, (int, float)) else r
    me.skin_vertices[0].data[idx[root]].use_root = True
    sub = o.modifiers.new("sub", "SUBSURF")
    sub.levels = levels
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        bpy.ops.object.modifier_apply(modifier="skin")
        bpy.ops.object.modifier_apply(modifier="sub")
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.materials.append(mat(key))
    return o


def union_body(parts, key, voxel=0.009, smooth=4, keep=0.45):
    """Exact primitives fused into one closed mesh named "body": voxel
    remesh, light smooth, decimate. ".L" parts (y > 0) are mirrored."""
    made = []
    for part in parts:
        pos = [part[1]] if part[0] == "ell" else [part[1], part[2]]
        for s in ((1, -1) if any(abs(v[1]) > 1e-6 for v in pos) else (1,)):
            f = lambda v: (v[0], v[1] * s, v[2])
            before = set(_COLL.objects)
            if part[0] == "ell":
                ellipsoid(*f(part[1]), *part[2], key, seg=24, rings=14)
            else:
                limb(f(part[1]), f(part[2]), part[3], part[4], key, n=16)
            made += list(set(_COLL.objects) - before)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in made:
        o.select_set(True)
    bpy.context.view_layer.objects.active = made[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = "body"
    rm = o.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = voxel
    sm = o.modifiers.new("smooth", "SMOOTH")
    sm.factor = 0.5
    sm.iterations = smooth
    dc = o.modifiers.new("dec", "DECIMATE")
    dc.ratio = keep
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        for m in ("remesh", "smooth", "dec"):
            bpy.ops.object.modifier_apply(modifier=m)
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.materials.clear()
    o.data.materials.append(mat(key))
    return o


# ---------------------------------------------------------------- sculpt brushes
# Scripted stand-ins for sculpt mode: each moves the body's vertices within
# `radius` of `center` with a smooth falloff. mask(co, side) limits which
# vertices a brush may touch; mirror=True repeats it on the right side
# (side = -1 there, so masks and directions can flip y).

def _falloff(d, radius):
    t = max(0.0, 1.0 - d / radius)
    return t * t * (3.0 - 2.0 * t)


def _brush(o, center, radius, mask, mirror, move):
    centers = [(Vector(center), 1.0)]
    if mirror:
        centers.append((Vector((center[0], -center[1], center[2])), -1.0))
    for c, side in centers:
        for v in o.data.vertices:
            if mask is not None and not mask(v.co, side):
                continue
            w = _falloff((v.co - c).length, radius)
            if w > 0.0:
                v.co = move(v.co.copy(), c, w, side)


def brush_scale(o, center, radius, scale, mask=None, mirror=False):
    """Scales around `center` per axis (x, y, z), fading out to `radius`."""
    s = Vector(scale)

    def move(co, c, w, side):
        d = co - c
        return co + Vector((d.x * (s.x - 1.0), d.y * (s.y - 1.0), d.z * (s.z - 1.0))) * w
    _brush(o, center, radius, mask, mirror, move)


def brush_flatten(o, center, radius, normal, keep, mask=None, mirror=False):
    """Squashes toward the plane through `center` with `normal`, keeping
    `keep` of the thickness (ears, feet, palms)."""
    def move(co, c, w, side):
        n = Vector((normal[0], normal[1] * side, normal[2])).normalized()
        return co - n * (co - c).dot(n) * (1.0 - keep) * w
    _brush(o, center, radius, mask, mirror, move)


def brush_move(o, center, radius, offset, mask=None, mirror=False):
    """Pushes by `offset` (a belly forward, a hunch up)."""
    def move(co, c, w, side):
        return co + Vector((offset[0], offset[1] * side, offset[2])) * w
    _brush(o, center, radius, mask, mirror, move)


def surface_point(o, origin, direction):
    """First hit on `o` from `origin` along `direction` (object space)."""
    hit, loc, normal, _ = o.ray_cast(Vector(origin), Vector(direction).normalized())
    return (loc, normal) if hit else (Vector(origin), -Vector(direction))


# ---------------------------------------------------------------- fitted clothes
def shell(body, arm, name, keep_face, key, push=0.012, thick=0.018, relax=4):
    """A garment cut from the body's own faces (keep_face(center, normal)),
    pushed out along the normals and given thickness. It copies the body's
    weights, so it moves with the rig instead of clipping through it.
    relax: passes that straighten the cut edge (it zigzags along the body's
    triangles), each snapping the edge back onto the body."""
    import bmesh
    me = body.data.copy()
    me.name = name
    o = bpy.data.objects.new(name, me)
    _COLL.objects.link(o)
    for g in body.vertex_groups:
        o.vertex_groups.new(name=g.name)
    bm = bmesh.new()
    bm.from_mesh(me)
    kill = [f for f in bm.faces if not keep_face(f.calc_center_median(), f.normal)]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    edge = [v for v in bm.verts if v.is_boundary]
    for _ in range(relax):
        moved = {}
        for v in edge:
            nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
            if len(nb) == 2:
                moved[v] = v.co * 0.4 + (nb[0].co + nb[1].co) * 0.3
        for v, co in moved.items():
            v.co = body.closest_point_on_mesh(co)[1]
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * push
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    me.materials.append(mat(key))
    sol = o.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = thick
    sol.offset = 1.0
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        bpy.ops.object.modifier_apply(modifier="solid")
    o.parent = arm
    o.modifiers.new("rig", "ARMATURE").object = arm
    return o


def on_bone(arm, bone, make):
    """Runs `make()` and parents every object it created to `bone`, keeping
    world placement (a bone parent's frame is the bone's rest matrix moved
    to its tail, rotation included)."""
    before = set(_COLL.objects)
    make()
    b = arm.data.bones[bone]
    inv = (arm.matrix_world @ b.matrix_local @ Matrix.Translation((0.0, b.length, 0.0))).inverted()
    for o in set(_COLL.objects) - before:
        if o.parent is None:
            o.parent = arm
            o.parent_type = "BONE"
            o.parent_bone = bone
            o.matrix_parent_inverse = inv


# ---------------------------------------------------------------- goblin runner
# Modelled against assets/source/reference/goblin_runner/ (the "Goblin Rogue"
# turnaround; asset-brief.md there lists every measurement). Scale: topknot
# tip 1.10 m, so 1 reference px = 2.9 mm. Front view gives Y/Z, right view
# X/Z (the goblin faces +X, Y is its left). Values marked "inferred" are not
# shown by the sheet's front/right views.
GOBLIN_SKIN = "#929c3a"       # front view, mid cheek (the painted ramp lifts it)
GOBLIN_INNER = "#b8935e"      # inner ear
GOBLIN_LEATHER = "#7a4a26"    # boot wraps, straps
GOBLIN_DARK = "#4a3020"       # vest
GOBLIN_HIDE = "#8e5228"       # leaf skirt
GOBLIN_RED = "#a5432c"        # wrist wraps, topknot band
GOBLIN_HAIR = "#5a3a22"
GOBLIN_METAL = "#8c8780"      # pauldron, buckle
GOBLIN_BLADE = "#d9d2c2"
GOBLIN_NAIL = "#d8c8a0"

# body as exact primitives (fused by union_body): ("ell", centre, radii) or
# ("cap", p0, p1, r0, r1). ".L" parts are mirrored. Sizes are the measured
# sizes; voxel fusing keeps them (the Skin hull shrank forms to 50-65 %).
GOBLIN_PARTS = [
    # torso (v2 sheet, right view): hunched, hips well back (skirt reaches
    # x -0.24), back hump at 0.62, neck reaching forward to the head
    ("ell", (-0.06, 0, 0.36), (0.14, 0.15, 0.11)),
    ("ell", (0.04, 0, 0.45), (0.15, 0.165, 0.12)),
    ("ell", (0.15, 0, 0.52), (0.14, 0.18, 0.11)),
    ("ell", (0.15, 0, 0.58), (0.11, 0.16, 0.06)),
    ("cap", (0.2, 0, 0.56), (0.32, 0, 0.61), 0.08, 0.075),
    # head (v2 front + right views): skull from x 0.17 (back) to 0.51
    # (forehead), scalp 0.85, a long heart-shaped jaw to the chin at 0.47.
    # Front view half-widths: 0.15 temples, 0.14 cheekbones (eyes 0.66),
    # 0.1 mouth (0.545), 0.06 chin.
    ("ell", (0.34, 0, 0.71), (0.17, 0.13, 0.14)),
    ("ell", (0.42, 0.085, 0.65), (0.06, 0.06, 0.045)),
    ("ell", (0.485, 0, 0.58), (0.07, 0.1, 0.045)),
    ("ell", (0.425, 0, 0.54), (0.09, 0.095, 0.06)),
    ("ell", (0.48, 0, 0.5), (0.045, 0.06, 0.035)),
    # nose base: a broad wedge
    ("ell", (0.5, 0, 0.62), (0.04, 0.05, 0.035)),
    # big hooked nose, drooping (right view: tip 0.6 fwd at 0.6 up)
    ("cap", (0.45, 0, 0.68), (0.6, 0, 0.598), 0.046, 0.015),
    # brow shelf jutting over sunken eyes (right view)
    ("ell", (0.505, 0, 0.71), (0.045, 0.11, 0.04)),
    # arms (front view): elbows out to +-0.38 at 0.45, fists +-0.44 at 0.27;
    # right view: elbow x 0.06, fist x 0.13. Wiry upper arms.
    ("ell", (0.2, 0.21, 0.56), (0.075, 0.075, 0.075)),
    ("cap", (0.2, 0.21, 0.56), (0.06, 0.345, 0.44), 0.058, 0.046),
    ("cap", (0.06, 0.345, 0.44), (0.12, 0.41, 0.29), 0.046, 0.05),
    ("ell", (0.135, 0.425, 0.25), (0.065, 0.055, 0.06)),
    ("cap", (0.16, 0.39, 0.28), (0.2, 0.4, 0.265), 0.02, 0.018),
    # legs: knees splayed to +-0.22 at 0.22, feet +-0.27 turned out
    # (front view); heel x -0.14, toes 0.18 (right view)
    ("cap", (-0.05, 0.09, 0.33), (0.065, 0.22, 0.22), 0.1, 0.075),
    ("cap", (0.065, 0.22, 0.22), (-0.055, 0.26, 0.075), 0.075, 0.062),
    ("cap", (-0.105, 0.265, 0.045), (0.075, 0.32, 0.035), 0.05, 0.045),
    ("cap", (0.065, 0.28, 0.03), (0.12, 0.28, 0.025), 0.022, 0.018),
    ("cap", (0.075, 0.32, 0.03), (0.135, 0.33, 0.025), 0.024, 0.019),
    ("cap", (0.065, 0.36, 0.03), (0.115, 0.385, 0.025), 0.022, 0.018),
    # muscle forms, set off the limb axes so each bulges ~2 cm
    ("ell", (0.2, 0.25, 0.58), (0.06, 0.055, 0.055)),       # deltoid
    ("ell", (0.17, 0.1, 0.61), (0.07, 0.07, 0.04)),         # trapezius
    ("ell", (0.165, 0.285, 0.505), (0.035, 0.04, 0.05)),      # biceps
    ("ell", (0.09, 0.285, 0.52), (0.035, 0.04, 0.05)),        # triceps
    ("ell", (0.08, 0.37, 0.4), (0.045, 0.045, 0.045)),   # forearm bulge
    ("ell", (0.185, 0.425, 0.25), (0.03, 0.05, 0.035)),     # knuckle ridge
    ("ell", (0.24, 0.08, 0.51), (0.06, 0.08, 0.06)),        # pectoral
    ("ell", (0.005, 0.16, 0.3), (0.06, 0.065, 0.06)),        # quadriceps
    ("ell", (0.12, 0.225, 0.235), (0.04, 0.04, 0.04)),     # kneecap
    ("ell", (-0.075, 0.24, 0.16), (0.05, 0.055, 0.06)),      # calf
]
# ears: root at the head side, tip out, back and a little up. The right view
# puts the tip 0.54 back, the top view barely behind the head; this splits it
# (inferred: the right view puts the tip 0.54 back, the top and iso views
# nearly lateral; the front view, which matches, is kept). Root -> tip.
GOBLIN_EAR = ((0.33, 0.14, 0.7), (-0.07, 0.37, 0.78))
GOBLIN_BONES = [
    ("hips", None, (-0.06, 0, 0.36), (0.04, 0, 0.45)),
    ("spine", "hips", (0.04, 0, 0.45), (0.15, 0, 0.52)),
    ("chest", "spine", (0.15, 0, 0.52), (0.2, 0, 0.57)),
    ("neck", "chest", (0.2, 0, 0.57), (0.3, 0, 0.6)),
    ("head", "neck", (0.3, 0, 0.6), (0.5, 0, 0.68)),
    ("ear.L", "head", GOBLIN_EAR[0], GOBLIN_EAR[1]),
    ("ear.R", "head", (GOBLIN_EAR[0][0], -GOBLIN_EAR[0][1], GOBLIN_EAR[0][2]),
     (GOBLIN_EAR[1][0], -GOBLIN_EAR[1][1], GOBLIN_EAR[1][2])),
    ("thigh.L", "hips", (-0.05, 0.09, 0.33), (0.065, 0.22, 0.22)),
    ("shin.L", "thigh.L", (0.065, 0.22, 0.22), (-0.055, 0.26, 0.075)),
    ("foot.L", "shin.L", (-0.055, 0.26, 0.075), (0.115, 0.32, 0.025)),
    ("thigh.R", "hips", (-0.05, -0.09, 0.33), (0.065, -0.22, 0.22)),
    ("shin.R", "thigh.R", (0.065, -0.22, 0.22), (-0.055, -0.26, 0.075)),
    ("foot.R", "shin.R", (-0.055, -0.26, 0.075), (0.115, -0.32, 0.025)),
    ("upper_arm.L", "chest", (0.2, 0.21, 0.56), (0.06, 0.345, 0.44)),
    ("forearm.L", "upper_arm.L", (0.06, 0.345, 0.44), (0.12, 0.41, 0.29)),
    ("hand.L", "forearm.L", (0.12, 0.41, 0.29), (0.17, 0.43, 0.23)),
    ("upper_arm.R", "chest", (0.2, -0.21, 0.56), (0.06, -0.345, 0.44)),
    ("forearm.R", "upper_arm.R", (0.06, -0.345, 0.44), (0.12, -0.41, 0.29)),
    ("hand.R", "forearm.R", (0.12, -0.41, 0.29), (0.17, -0.43, 0.23)),
]


def goblin_sculpt(o):
    # flat soles
    brush_flatten(o, (0.005, 0.27, 0.03), 0.16, (0, 0, 1), 0.5,
                  mask=lambda co, side: co.z < 0.07 and co.y * side > 0.1, mirror=True)
    # jaw as a block: stated underside and side planes, chin front plane
    jaw_zone = lambda co, side: co.x > 0.28 and co.z < 0.58 and abs(co.y) < 0.18
    brush_flatten(o, (0.42, 0, 0.47), 0.13, (0, 0, 1), 0.4, mask=jaw_zone)
    brush_flatten(o, (0.4, 0.09, 0.55), 0.08, (0, 1, 0), 0.6,
                  mask=lambda co, side: jaw_zone(co, side) and co.y * side > 0.05, mirror=True)
    brush_flatten(o, (0.525, 0, 0.51), 0.06, (1, 0, 0.1), 0.45,
                  mask=lambda co, side: co.z < 0.58 and co.x > 0.44)
    # broad flat forehead, cheekbones out under the eyes
    brush_flatten(o, (0.535, 0, 0.74), 0.1, (1, 0, 0.25), 0.5,
                  mask=lambda co, side: co.z > 0.67 and co.x > 0.4)
    brush_move(o, (0.44, 0.1, 0.65), 0.045, (0.008, 0.006, 0.0), mirror=True)
    # hunched trapezius, pot belly
    brush_move(o, (0.1, 0, 0.6), 0.1, (-0.01, 0.0, 0.03))
    brush_move(o, (0.08, 0, 0.42), 0.1, (0.025, 0.0, -0.01))
    # face wrinkles (front view): frown furrows between the brows, two
    # forehead lines, nose-to-mouth folds with a cheek roll, bags under the eyes
    o.data.update()
    for s in (-1, 1):
        crease(o, [(s * 0.016, 0.688), (s * 0.02, 0.735)], 0.006, 0.011)
        crease(o, [(s * 0.042, 0.634), (s * 0.075, 0.6), (s * 0.098, 0.572)], 0.007, 0.013)
        brush_move(o, (0.45, s * 0.095, 0.61), 0.03, (0.006, s * 0.004, 0.0))
        crease(o, [(s * 0.055, 0.648), (s * 0.085, 0.64), (s * 0.115, 0.648)], 0.004, 0.01)
    for z in (0.762, 0.787):
        crease(o, [(-0.07, z - 0.008), (-0.03, z), (0.03, z), (0.07, z - 0.008)], 0.004, 0.01)


def crease(o, yz, depth, radius, step=0.006):
    """Presses a line into the face: yz points are projected onto the
    surface from the front (+X), each sample pushed in along the normal."""
    pts = []
    for (y0, z0), (y1, z1) in zip(yz[:-1], yz[1:]):
        n = max(1, int(math.hypot(y1 - y0, z1 - z0) / step))
        pts += [(y0 + (y1 - y0) * i / n, z0 + (z1 - z0) * i / n) for i in range(n)]
    pts.append(yz[-1])
    for y, z in pts:
        hit, loc, nrm, _ = o.ray_cast(Vector((1.0, y, z)), Vector((-1.0, 0.0, 0.0)))
        if hit:
            brush_move(o, loc, radius, tuple(-nrm * depth))


def blade(root, tip, width, thick, face, key, n=10, bowl=0.0):
    """Lofted leaf from root to tip: widest near the root, pointed tip.
    face: rough direction the flat side faces (made perpendicular to the
    blade). bowl > 0 dishes the face side (an ear's cup)."""
    r, t = Vector(root), Vector(tip)
    d = t - r
    ln = d.length
    d.normalize()
    nrm = Vector(face) - d * Vector(face).dot(d)
    nrm.normalize()
    side = d.cross(nrm)
    seg = 8
    verts = []
    for i in range(n):
        u = i / (n - 1)
        w = width * (1.0 - u) ** 0.9 * min(1.0, 0.55 + u * 3.0)
        th = thick * (1.0 - 0.7 * u)
        c = r + d * (ln * u)
        for j in range(seg):
            a = math.tau * j / seg
            ca, sa = math.cos(a), math.sin(a)
            dish = -bowl * w * (1.0 - ca * ca) if sa > 0 else 0.0
            verts.append(tuple(c + side * (w * ca) + nrm * (th * sa + dish)))
    verts.append(tuple(t + d * 0.004))
    verts.append(tuple(r - d * 0.01))
    tip_i, root_i = len(verts) - 2, len(verts) - 1
    faces = []
    for i in range(n - 1):
        for j in range(seg):
            a0, a1 = i * seg + j, i * seg + (j + 1) % seg
            faces.append((a0, a1, a1 + seg, a0 + seg))
    last = (n - 1) * seg
    faces += [(last + j, last + (j + 1) % seg, tip_i) for j in range(seg)]
    faces += [((j + 1) % seg, j, root_i) for j in range(seg)]
    o = _obj("blade", verts, faces, key, smooth=True)
    return _attach(o)


def strand(ctrl, r0, key, n=8, seg=14, flat=0.75):
    """Tapered round clump along a cubic Bezier (4 control points): thickest
    a little after the root, pointed tip. Hair clumps, tufts."""
    P = [Vector(c) for c in ctrl]

    def bez(t):
        a = 1.0 - t
        return P[0] * a ** 3 + P[1] * 3 * a * a * t + P[2] * 3 * a * t * t + P[3] * t ** 3
    pts = [bez(i / seg) for i in range(seg + 1)]
    verts, faces = [], []
    for i in range(seg):
        d = (pts[i + 1] - pts[max(i - 1, 0)]).normalized()
        ref = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
        s1 = d.cross(ref).normalized()
        s2 = d.cross(s1)
        u = i / seg
        r = r0 * (1.0 - u) ** 0.8 * min(1.0, 0.65 + u * 4.0)
        for j in range(n):
            a = math.tau * j / n
            verts.append(tuple(pts[i] + s1 * (r * math.cos(a)) + s2 * (r * flat * math.sin(a))))
    verts.append(tuple(pts[seg]))
    tip = len(verts) - 1
    for i in range(seg - 1):
        for j in range(n):
            a0, a1 = i * n + j, i * n + (j + 1) % n
            faces.append((a0, a1, a1 + n, a0 + n))
    last = (seg - 1) * n
    faces += [(last + j, last + (j + 1) % n, tip) for j in range(n)]
    faces.append(tuple(range(n - 1, -1, -1)))
    return _attach(_obj("strand", verts, faces, key, smooth=True))


def _solid(o, thick):
    m = o.modifiers.new("solid", "SOLIDIFY")
    m.thickness = thick
    m.offset = 0.0
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        bpy.ops.object.modifier_apply(modifier="solid")
    return o


def goblin_dress(body, arm):
    head_c = Vector((0.34, 0, 0.71))

    def hair(c, n):
        if (c - head_c).length > 0.27 or c.x < 0.12:
            return False
        # hairline: in front of the ears it stays high, a widow's peak at
        # 0.745 rising to 0.79 at the temples (front view); behind the ears it
        # drops to the nape, 0.59 at x 0.26 (right view)
        if c.x >= 0.3:
            line = 0.765 + 0.035 * min(1.0, abs(c.y) / 0.06)
        else:
            line = 0.6 + 3.5 * (c.x - 0.26)
        return c.z > line
    shell(body, arm, "hair", hair, GOBLIN_HAIR, push=0.01, thick=0.022, relax=10)
    # dark vest over the chest and back, off the arms
    shell(body, arm, "vest", lambda c, n: 0.4 < c.z < 0.62 and c.x < 0.36 and abs(c.y) < 0.165
          and not (c.x > 0.3 and c.z > 0.58), GOBLIN_DARK, push=0.012, thick=0.02)
    shell(body, arm, "belt", lambda c, n: 0.338 < c.z < 0.378 and abs(c.y) < 0.19 and c.x < 0.26,
          "#5e3a22", push=0.03, thick=0.014)
    # red wrist wraps and brown boot wraps as overlapping bands of
    # alternating height and shade, so they read as wound strips (front view);
    # the top boot band is a thicker turned cuff
    for i, (z0, z1) in enumerate(((0.345, 0.367), (0.362, 0.385), (0.38, 0.403), (0.398, 0.42))):
        shell(body, arm, "wrap%d" % i, lambda c, n, z0=z0, z1=z1: abs(c.y) > 0.33 and z0 < c.z < z1 and c.x < 0.26,
              GOBLIN_RED if i % 2 == 0 else "#86331f", push=0.017 if i % 2 == 0 else 0.011, thick=0.014)
    for i, (z0, z1) in enumerate(((0.055, 0.097), (0.092, 0.132), (0.127, 0.167), (0.162, 0.207))):
        shell(body, arm, "boot%d" % i, lambda c, n, z0=z0, z1=z1: abs(c.y) > 0.13 and z0 < c.z < z1 and c.x < 0.2,
              ("#8a5530" if i == 3 else GOBLIN_LEATHER if i % 2 == 0 else "#65391c"),
              push=(0.028 if i == 3 else 0.014 if i % 2 == 0 else 0.02), thick=0.016)


def _on_surface(body, p, push):
    """Nearest point on the body to p, pushed out along the normal."""
    ok, loc, nrm, _ = body.closest_point_on_mesh(Vector(p))
    return loc + nrm * push


def _ray_out(body, origin, toward):
    """Surface point hit from `origin` aimed at `toward` (both world)."""
    o, t = Vector(origin), Vector(toward)
    return surface_point(body, o, t - o)


def goblin_props(arm):
    """Face, hair, gear and knife, each rigid on one bone."""
    body = bpy.data.objects["body"]
    for s in (-1, 1):
        # ears: lofted blades with a lighter dished inner ear
        er, et = Vector(GOBLIN_EAR[0]), Vector(GOBLIN_EAR[1])
        er.y *= s
        et.y *= s
        face = (0.45, 0.7 * s, 0.45)
        on_bone(arm, "ear.L" if s > 0 else "ear.R",
                lambda er=er, et=et, face=face: (blade(er, et, 0.092, 0.02, face, GOBLIN_SKIN, bowl=0.25),
                                                 blade(er + Vector(face).normalized() * 0.012 + (et - er) * 0.08,
                                                       et - (et - er) * 0.12 + Vector(face).normalized() * 0.006,
                                                       0.054, 0.008, face, GOBLIN_INNER)))
        # eyes (front view): amber sclera, big dark-brown iris, black pupil
        p, _ = _ray_out(body, (1.0, s * 0.07, 0.663), (0.3, s * 0.07, 0.663))
        on_bone(arm, "head", lambda p=p: (ellipsoid(p.x - 0.008, p.y, p.z, 0.026, 0.031, 0.022, "#ecd9a6"),
                                         ellipsoid(p.x + 0.012, p.y - s * 0.003, p.z - 0.003, 0.009, 0.016, 0.016, "#5a2e16"),
                                         ellipsoid(p.x + 0.019, p.y - s * 0.003, p.z - 0.003, 0.005, 0.008, 0.008, "eye")))
        # heavy angry brow: a ridge over each eye, low at the nose, that also
        # lids the top of the eye (front view V)
        b, _ = _ray_out(body, (1.0, s * 0.07, 0.69), (0.3, s * 0.07, 0.69))
        on_bone(arm, "head", lambda b=b: rot_obj(ellipsoid(b.x + 0.004, b.y, b.z - 0.004, 0.036, 0.062, 0.026,
                                                           GOBLIN_SKIN), rx=s * 0.5))
        # boots: toenails
        for ty in (0.28, 0.33, 0.385):
            on_bone(arm, "foot.L" if s > 0 else "foot.R",
                    lambda ty=ty: cone_at((0.145 if ty == 0.33 else 0.127, s * ty, 0.03), 0.013, 0.025,
                                          GOBLIN_NAIL, (1, 0, -0.3), n=6))
    # wide grimace (front view: corners at +-0.09, rising): a dark band that
    # follows the face, a row of upper teeth and two lower fangs
    for i in range(11):
        u = (i - 5) / 5.0
        ty, tz = u * 0.09, 0.548 + 0.014 * u * u
        q, _ = _ray_out(body, (1.0, ty, tz), (0.3, ty * 0.6, tz))
        on_bone(arm, "head", lambda q=q, u=u: ellipsoid(q.x - 0.006, q.y, q.z, 0.012, 0.014,
                                                       0.016 - 0.006 * abs(u), "#3a1e1e"))
    for i in range(8):
        u = (i - 3.5) / 3.5
        ty, tz = u * 0.07, 0.56 + 0.012 * u * u
        q, _ = _ray_out(body, (1.0, ty, tz), (0.3, ty * 0.6, tz))
        on_bone(arm, "head", lambda q=q: cone_at(q + Vector((0.002, 0, 0.004)), 0.007, 0.018, "#f2ead6",
                                               (0.2, 0, -1), n=6))
    for s in (-1, 1):
        q, _ = _ray_out(body, (1.0, s * 0.055, 0.53), (0.3, s * 0.03, 0.53))
        on_bone(arm, "head", lambda q=q: cone_at(q + Vector((0.0, 0, -0.006)), 0.011, 0.034, "#f2ead6",
                                               (0.2, s * 0.1, 1), n=6))
    # topknot: two red rings on the crown, tilted back (front + right view)
    k = Vector((0.2, 0, 0.87))
    on_bone(arm, "head", lambda: (rot_obj(prism(k.x, k.y, k.z, 0.05, 0.047, 0.032, GOBLIN_RED, n=14, smooth=True),
                                          ry=-0.6),
                                  rot_obj(prism(k.x - 0.016, k.y, k.z + 0.029, 0.046, 0.043, 0.028, "#86331f",
                                                n=14, smooth=True), ry=-0.6)))
    # ponytail: lofted clumps from the rings. Right view: up to 1.1, then
    # back and drooping to x -0.29 at about 0.97; front view: fans +-0.1 with
    # spiky tips on top. (dy, ctrl1, ctrl2, tip, radius, shade)
    B = Vector((0.18, 0, 0.91))
    dark, lite = "#46301c", "#6e4a2c"
    clumps = [
        (0.0, (0.3, 0.0, 1.0), (0.12, 0.0, 1.1), (-0.29, 0.0, 0.97), 0.06, GOBLIN_HAIR),
        (0.03, (0.29, 0.03, 0.99), (0.1, 0.06, 1.08), (-0.26, 0.09, 0.93), 0.052, dark),
        (-0.03, (0.29, -0.03, 0.99), (0.1, -0.06, 1.08), (-0.26, -0.09, 0.93), 0.052, lite),
        (0.0, (0.28, 0.0, 0.96), (0.08, 0.0, 1.0), (-0.24, 0.0, 0.88), 0.05, dark),
        (0.04, (0.32, 0.04, 1.02), (0.24, 0.07, 1.1), (0.08, 0.11, 1.11), 0.04, lite),
        (-0.04, (0.32, -0.04, 1.02), (0.24, -0.07, 1.1), (0.08, -0.11, 1.11), 0.04, GOBLIN_HAIR),
        (0.0, (0.33, 0.0, 1.03), (0.27, 0.0, 1.12), (0.16, 0.0, 1.12), 0.038, lite),
        (0.05, (0.3, 0.06, 0.98), (0.12, 0.13, 1.03), (-0.14, 0.15, 0.95), 0.045, GOBLIN_HAIR),
        (-0.05, (0.3, -0.06, 0.98), (0.12, -0.13, 1.03), (-0.14, -0.15, 0.95), 0.045, dark),
        (0.02, (0.3, 0.02, 1.01), (0.16, 0.04, 1.1), (-0.12, 0.06, 1.04), 0.05, lite),
        (-0.02, (0.3, -0.02, 1.01), (0.16, -0.04, 1.1), (-0.12, -0.06, 1.04), 0.05, GOBLIN_HAIR),
        (0.03, (0.29, 0.05, 0.97), (0.06, 0.1, 1.0), (-0.2, 0.12, 0.9), 0.045, GOBLIN_HAIR),
        (-0.03, (0.29, -0.05, 0.97), (0.06, -0.1, 1.0), (-0.2, -0.12, 0.9), 0.045, lite),
    ]
    B0 = Vector((0.31, 0, 0.9))

    def rebase(p):
        d = Vector(p) - B0
        return (B.x + d.x * 0.55, d.y, B.z + d.z * 0.8)
    # the back tips droop lower (v2 face close-up, right profile)
    clumps = [(dy, rebase(c1), rebase(c2), Vector(rebase(tp)) + Vector((0, 0, -0.05 if tp[0] < 0.1 else 0.0)), r, key)
              for dy, c1, c2, tp, r, key in clumps]
    for dy, c1, c2, tp, r, key in clumps:
        on_bone(arm, "head", lambda dy=dy, c1=c1, c2=c2, tp=tp, r=r, key=key:
                strand((B + Vector((0, dy * 0.5, 0)), c1, c2, tp), r * 1.7, key, flat=0.8))
    # pauldron on the right shoulder (right and back views)
    on_bone(arm, "upper_arm.R", lambda: rot_obj(ellipsoid(0.17, -0.25, 0.55, 0.125, 0.075, 0.078, GOBLIN_METAL),
                                                rx=0.5))
    for rx, rz in ((0.09, 0.57), (0.25, 0.57), (0.17, 0.615)):
        on_bone(arm, "upper_arm.R", lambda rx=rx, rz=rz: ellipsoid(rx, -0.315, rz, 0.009, 0.009, 0.009, "#d8d0c0"))
    # crossed chest straps (front view): shoulder to opposite hip
    for s in (-1, 1):
        p0, p1 = Vector((0.25, s * 0.13, 0.58)), Vector((0.13, -s * 0.15, 0.37))
        pts = [_on_surface(body, p0 + (p1 - p0) * (i / 6), 0.03) for i in range(7)]
        on_bone(arm, "chest", lambda pts=pts: [limb(pts[i], pts[i + 1], 0.013, 0.013, GOBLIN_LEATHER, n=6)
                                               for i in range(6)])
    # buckle
    bk, _ = _ray_out(body, (0.6, 0.0, 0.358), (0.0, 0.0, 0.358))
    on_bone(arm, "hips", lambda: box(bk.x + 0.03, 0, bk.z - 0.022, 0.016, 0.07, 0.044, GOBLIN_METAL))
    # leaf skirt (front, right, back views): two layers of ragged hide
    # flaps, widest mid-length, 3-4 jagged teeth, longest and flared at the
    # back. Seeded, so rebuilds match.
    import random
    rng = random.Random(11)
    layers = ((15, 0.345, 1.0, (GOBLIN_HIDE, "#7e4620", "#9a5c2e"), 0.012),
              (13, 0.36, 0.72, ("#6e3c1c", "#7e4620"), 0.022))
    for layer, (n, z, lscale, keys, push) in enumerate(layers):
        for i in range(n):
            a = math.tau * (i + 0.5 * layer + rng.uniform(-0.2, 0.2)) / n
            ca, sa = math.cos(a), math.sin(a)
            top, _ = _ray_out(body, (-0.02 + ca * 0.6, sa * 0.6, z), (-0.02, 0.0, z))
            rad = Vector((ca, sa, 0.0))
            top = top + rad * push
            back = max(0.0, -ca)
            ln = (0.12 + 0.08 * back) * lscale * rng.uniform(0.85, 1.15)
            w = 0.05 * rng.uniform(0.85, 1.2)
            tang = Vector((-sa, ca, 0.0))
            flare = 0.05 + 0.12 * back

            def at(t, side, top=top, rad=rad, ln=ln, w=w, tang=tang, flare=flare):
                width = w * (0.55 + 0.45 * math.sin(math.pi * min(1.0, t * 1.4)))
                return top + rad * (flare * t ** 1.3) + Vector((0, 0, -ln * t)) + tang * (side * width)
            pts = [at(0.0, -1), at(0.0, 1), at(0.45, 1.05)]
            teeth = rng.choice((3, 4))
            for k in range(teeth * 2 + 1):
                side = 1 - 2 * k / (teeth * 2)
                t = rng.uniform(0.9, 1.05) if k % 2 == 0 else rng.uniform(0.7, 0.82)
                pts.append(at(t, side * 0.9))
            pts.append(at(0.45, -1.05))
            key = keys[i % len(keys)]
            on_bone(arm, "hips", lambda pts=pts, key=key: _solid(poly(pts, key), 0.008))
    # curved knife in the right fist: handle through the fist, blade forward and down
    h0, h1 = Vector((0.04, -0.425, 0.26)), Vector((0.2, -0.43, 0.248))
    on_bone(arm, "hand.R", lambda: limb(h0, h1, 0.017, 0.017, "#5e3a22", n=8))

    def knife():
        b0, b1 = h1 + Vector((0.005, 0, 0.0)), Vector((0.56, -0.48, 0.09))
        dv = b1 - b0
        up = Vector((-dv.z, 0.0, dv.x)).normalized()
        outer, inner = [], []
        for i in range(11):
            u = i / 10
            c = b0 + dv * u + up * (0.075 * math.sin(math.pi * u ** 0.8))
            w = 0.034 * (1.0 - u) ** 0.6
            outer.append(c + up * w * 0.5)
            inner.append(c - up * w * 0.5)
        return _solid(poly(outer + list(reversed(inner)), GOBLIN_BLADE), 0.008)
    on_bone(arm, "hand.R", knife)


# reference paint (ref_paint.py, user-approved illustrated look 2026-11-30):
# the reference views projected onto the model and baked. v2 sheet ("Goblin
# Runner Character Reference Sheet", matted to v2/): front and right are the
# true-scale orthographic pair (topknot 1.10 m = 233 px, ground row 236,
# centre columns 120 / 77.4); back and left come from the 8-angle
# turnaround, drawn 1.34x smaller (columns fitted by silhouette).
_K = 1.1 / 233.0
_KT = _K * 1.34
GOBLIN_PAINT = dict(
    dir=r"G:/TDef/assets/source/reference/goblin_runner/v2/", k=_K, erode=2, sharp=5.0, floor=0.004,
    views={"front": ("front.png", 236, "y", 1, 120.0, (1, 0, 0)),
           "right": ("right.png", 236, "x", 1, 77.4, (0, -1, 0)),
           "back": ("t180.png", 177, "y", -1, 84.0, (-1, 0, 0), _KT),
           "left": ("t270.png", 175, "x", -1, 116.0, (0, 1, 0), _KT),
           # face close-ups (~1.7x the ortho scale), registered onto the
           # ortho views and trimmed to the head by reference_mattes.py
           # register; boosted so they win over the body views on the head.
           # The side close-up is the left profile; mirrored, it also
           # paints the right side of the head.
           "face_front": ("face_front_reg.png", 400.0, "y", 1, 203.4, (1, 0, 0), 0.0027854, 8.0),
           "face_right": ("face_right_reg.png", 386.9, "x", 1, 126.9, (0, -1, 0), 0.0028798, 8.0),
           "face_left": ("face_left_reg.png", 386.9, "x", -1, 292.1, (0, 1, 0), 0.0028798, 8.0)},
    # the knife keeps its own blade colour
    skip=lambda o: o.parent_type == "BONE" and o.parent_bone == "hand.R",
    # modelled eyes, brows, mouth and teeth: the paint shows them
    drop=lambda o: (o.parent_type == "BONE" and o.parent_bone == "head"
                    and (o.name.startswith("ell") or (o.name.startswith("prism") and o.dimensions.x < 0.05))),
)


SPECS = {
    "goblin_runner": dict(parts=GOBLIN_PARTS, bones=GOBLIN_BONES,
                          skin=GOBLIN_SKIN, sculpt=goblin_sculpt, dress=goblin_dress, props=goblin_props,
                          size=1.5, target=(0.08, 0.0, 0.55), paint=GOBLIN_PAINT),
}

# ---------------------------------------------------------------- build
def _armature(bones):
    ad = bpy.data.armatures.new("rig")
    arm = bpy.data.objects.new("rig", ad)
    _COLL.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    for o in bpy.context.selected_objects:
        o.select_set(False)
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, parent, h, t in bones:
        eb = ad.edit_bones.new(name)
        eb.head, eb.tail = Vector(h), Vector(t)
        eb.roll = 0.0
        if parent:
            eb.parent = ad.edit_bones[parent]
            eb.use_connect = (Vector(h) - ad.edit_bones[parent].tail).length < 1e-4
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def build_rigged(mid):
    """Skin hull -> sculpt brushes -> rig with heat weights -> fitted clothes
    -> rigid props."""
    spec = SPECS[mid]
    clear_collection(COLL)
    solo_collections([COLL])
    for a in list(bpy.data.armatures):
        if a.users == 0:
            bpy.data.armatures.remove(a)
    if "body" in spec:      # brings its own mesh and skin weights (hero_kit.py)
        body = spec["body"](spec)
    elif "parts" in spec:
        body = union_body(spec["parts"], spec["skin"], voxel=spec.get("voxel", 0.009))
    else:
        body = skin_body(spec["nodes"], spec["edges"], spec["skin"], spec["root"])
    spec["sculpt"](body)
    body.data.update()
    arm = _armature(spec["bones"])
    for o in bpy.context.selected_objects:
        o.select_set(False)
    body.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    if "body" in spec:
        body.parent = arm
        body.modifiers.new("rig", "ARMATURE").object = arm
    else:
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    spec["dress"](body, arm)
    spec["props"](arm)
    return arm, body


# ---------------------------------------------------------------- poses
def _rest(arm, name):
    return arm.data.bones[name].matrix_local.to_3x3()


def pose(arm, angles):
    """angles: {bone: radians about world Y; + swings the bone's tip toward +X
    when it points down}, or (about Y, about X[, about Z]): X swings about
    the body's long axis (wing flaps, legs lifting sideways), Z turns about
    the vertical (sideways legs stepping fore and aft). Child angles are
    relative to the posed parent."""
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        a = angles.get(pb.name, 0.0)
        ay, ax, az = (tuple(a) + (0.0, 0.0))[:3] if isinstance(a, tuple) else (a, 0.0, 0.0)
        r = _rest(arm, pb.name)
        basis = (r.inverted() @ Matrix.Rotation(az, 3, "Z") @ Matrix.Rotation(ax, 3, "X")
                 @ Matrix.Rotation(-ay, 3, "Y") @ r)
        pb.rotation_quaternion = basis.to_quaternion()
    bpy.context.view_layer.update()


def goblin_pose(phase):
    """Low, hunched run (the old art's lunge). phase None = idle."""
    if phase is None:
        return {"thigh.L": -0.05, "thigh.R": 0.1, "shin.L": -0.15, "shin.R": -0.15,
                "upper_arm.L": -0.2, "upper_arm.R": 0.15, "forearm.L": 0.2, "forearm.R": 0.3}
    s = math.sin(phase)
    c = math.cos(phase)
    return {
        "spine": 0.04 * c,
        "thigh.R": 0.7 * s, "thigh.L": -0.7 * s,
        "shin.R": -(0.2 + 1.0 * max(0.0, c)), "shin.L": -(0.2 + 1.0 * max(0.0, -c)),
        "foot.R": 0.25 * s, "foot.L": -0.25 * s,
        "upper_arm.R": -0.8 * s, "upper_arm.L": 0.6 * s - 0.5,
        "forearm.R": 0.4, "forearm.L": 0.2,
        "head": -0.06 * c, "ear.L": 0.12 * c, "ear.R": 0.12 * c,
    }


POSES = {"goblin_runner": goblin_pose}
WALK = [0.0, math.pi / 2, math.pi, 3 * math.pi / 2]


BOBS = {}  # mid -> bob(arm, phase); default _bob (a runner's bounce)


def _bob(arm, phase):
    arm.location.z = 0.035 * abs(math.cos(phase)) if phase is not None else 0.0


# ---------------------------------------------------------------- render/export
def render_rigged(mid, frame_px=360, still_px=900):
    import os
    os.makedirs(RAW + "monsters", exist_ok=True)
    arm = bpy.data.objects["rig"]
    size = SPECS[mid]["size"]
    contour = "paint" in SPECS[mid] or SPECS[mid].get("lit", False)
    out = []
    for i, ph in enumerate([None] + WALK):
        setup_render(frame_px, frame_px, line_px=2.0, sun_rot=(48, -10, -40), contour_only=contour)
        ortho_camera(16.0, 18.0, SPECS[mid]["target"], size)
        pose(arm, POSES[mid](ph))
        BOBS.get(mid, _bob)(arm, ph)
        out.append(render_to(RAW + "monsters/%s_f%02d.png" % (mid, i)))
    setup_render(still_px, still_px, line_px=4.0, sun_rot=(48, -10, -40), contour_only=contour)
    pose(arm, POSES[mid](None))
    BOBS.get(mid, _bob)(arm, None)
    out.append(render_to(RAW + "monsters/%s_still.png" % mid))
    return out


def merge_for_export(arm):
    """One skinned mesh per creature (a draw call per material, not per part):
    every bone-parented prop becomes a part weighted fully to its bone, then
    all meshes join into the body. Done at rest pose; separate parts are gone
    afterwards (rebuild to render again)."""
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
    arm.location = (0, 0, 0)
    bpy.context.view_layer.update()
    meshes = [o for o in _COLL.objects if o.type == "MESH"]
    for o in meshes:
        if o.data.users > 1:
            o.data = o.data.copy()
        if o.parent_type == "BONE":
            bone, mw = o.parent_bone, o.matrix_world.copy()
            o.parent_type = "OBJECT"
            o.parent = arm
            o.matrix_parent_inverse = arm.matrix_world.inverted()
            o.matrix_world = mw
            vg = o.vertex_groups.new(name=bone)
            vg.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
            o.modifiers.new("rig", "ARMATURE").object = arm
    body = bpy.data.objects["body"]
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    return body


def export_rigged(mid):
    """Keyframes idle (1) and the walk (2-5, looping at 6) into one action and
    writes a rigged glb."""
    import os
    os.makedirs(RAW + "rigged", exist_ok=True)
    use_collection(COLL)
    bpy.data.objects["body"].data.validate()  # the skin hull can carry degenerate faces
    arm = bpy.data.objects["rig"]
    merge_for_export(arm)
    arm.animation_data_clear()
    for a in [a for a in bpy.data.actions if a.name.startswith(mid + "_walk")]:
        bpy.data.actions.remove(a)
    arm.animation_data_create()
    act = bpy.data.actions.new(mid + "_walk")
    arm.animation_data.action = act
    for f, ph in zip(range(1, 7), [None] + WALK + [0.0]):
        pose(arm, POSES[mid](ph))
        BOBS.get(mid, _bob)(arm, ph)
        for pb in arm.pose.bones:
            pb.keyframe_insert("rotation_quaternion", frame=f)
        arm.keyframe_insert("location", frame=f)
    objs = [o for o in _COLL.objects]
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    path = RAW + "rigged/%s.glb" % mid
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_animations=True,
                              export_skins=True, export_apply=False)
    return path
