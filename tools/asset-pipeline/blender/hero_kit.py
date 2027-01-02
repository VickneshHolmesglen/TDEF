"""Tailoring for the MakeHuman hero: a real human body and pieces that fit it.

human_body() makes an MPFB (MakeHuman) man, poses him onto the hero's joints
and renames his hand-made skin weights to the hero rig's bones. wrap() cuts a
garment or a plate around a limb or the torso: it measures the body outward
from an axis, evens the measurements out, and lays a clean grid at a given
clearance, so a piece has its own shape instead of the muscles below it.

Needs the MPFB extension (blender_org.mpfb, 2.0.18) enabled. Loaded by
hero_model.py. Conventions as in rigged_monster.py: metres, faces +X, Y is
the left, Z up.
"""
import numpy as np
from mathutils.bvhtree import BVHTree


def stuff(key, kind):
    """The painted_kit material `key` marked as metal, leather, cloth, skin or
    hair: bake_lit(detail=True) paints wear, hammer marks or weave by it."""
    mat(key)["kind"] = kind
    return key


# ---------------------------------------------------------------- the body
FINGERS = ("index", "middle", "ring", "pinky")


def _turn(a, b):
    """Shortest rotation taking direction a to b, as a numpy 3x3."""
    return np.array(Vector(a).rotation_difference(Vector(b)).to_matrix())


def _axis(axis, angle):
    return np.array(Matrix.Rotation(angle, 3, Vector(axis)))


def _unit(v):
    return np.asarray(v, float) / np.linalg.norm(v)


def human_body(macro, targets, joints, skin, grip=None):
    """An MPFB man posed onto `joints` ({"shoulder","elbow","wrist","fist",
    "hip","knee","ankle"}: left side), hands closed to fists (the right one
    around direction `grip`). Returns the mesh object "body", with hero bone
    names as vertex groups and the groups eyes, scalp, lips, ears kept."""
    from bl_ext.blender_org.mpfb.services import HumanService, TargetService
    info = TargetService.get_default_macro_info_dict()
    info.update(macro)
    h = HumanService.create_human(mask_helpers=False, detailed_helpers=True, extra_vertex_groups=True,
                                  feet_on_ground=True, scale=0.1, macro_detail_dict=info)
    for name, value in targets.items():
        path = TargetService.target_full_path(name)
        TargetService.load_target(h, path, weight=value, name=TargetService.filename_to_shapekey_name(path))
    rig = HumanService.add_builtin_rig(h, "game_engine")
    turn = np.array([[0, -1, 0], [1, 0, 0], [0, 0, 1]], float)     # MPFB faces -Y, the hero +X
    bones = {b.name: (turn @ np.array(b.head_local), turn @ np.array(b.tail_local)) for b in rig.data.bones}
    for md in h.modifiers:
        md.show_viewport = False
    bpy.context.view_layer.update()
    ev = h.evaluated_get(bpy.context.evaluated_depsgraph_get())
    co = np.array([v.co for v in ev.data.vertices]) @ turn.T
    names = [g.name for g in h.vertex_groups]
    W = np.zeros((len(co), len(names)))
    for v in h.data.vertices:
        for g in v.groups:
            W[v.index, g.group] = g.weight
    col = {n: i for i, n in enumerate(names)}
    # --- pose: one affine map per MPFB bone (rotation, origin, new origin)
    J = {k: np.array(v, float) for k, v in joints.items()}
    maps = {n: (np.eye(3), h0, h0) for n, (h0, _) in bones.items()}
    twist = {}
    for s, side in ((1, "l"), (-1, "r")):
        j = {k: v * np.array([1, s, 1]) for k, v in J.items()}
        chain = (("upperarm_", "lowerarm_", "shoulder", "elbow"), ("lowerarm_", "hand_", "elbow", "wrist"),
                 ("thigh_", "calf_", "hip", "knee"), ("calf_", "foot_", "knee", "ankle"))
        for a, b, p, q in chain:
            h0, h1 = bones[a + side][0], bones[b + side][0]
            R = _turn(h1 - h0, j[q] - j[p])
            d = _unit(h1 - h0)
            S = np.eye(3) + (np.linalg.norm(j[q] - j[p]) / np.linalg.norm(h1 - h0) - 1.0) * np.outer(d, d)
            maps[a + side] = (R @ S, h0, j[p])
        # shoulders give a little toward the lowered arm
        h0 = bones["clavicle_" + side][0]
        maps["clavicle_" + side] = (_turn(bones["upperarm_" + side][0] - h0, j["shoulder"] - h0), h0, h0)
        # foot: turned out a little, flat
        f0 = bones["foot_" + side][0]
        for n in ("foot_", "ball_"):
            maps[n + side] = (_axis((0, 0, 1), s * 0.12), f0, j["ankle"])
        # hand: along the forearm's end, thumb forward, palm to the thigh
        w0 = bones["hand_" + side][0]
        mid, idx, pin = (bones[f + "_01_" + side][0] for f in ("middle", "index", "pinky"))
        along, across = _unit(mid - w0), idx - pin
        across = _unit(across - along * (across @ along))
        t_along = _unit(j["fist"] - j["wrist"])
        thumb = np.array(grip if grip is not None and s < 0 else (0.95, 0.0, -0.3), float)
        t_across = _unit(thumb - t_along * (thumb @ t_along))
        A = np.stack([along, across, np.cross(along, across)], 1)
        B = np.stack([t_along, t_across, np.cross(t_along, t_across)], 1)
        H = B @ A.T * 1.08                                         # hands read at game size
        maps["hand_" + side] = (H, w0, j["wrist"])
        # what the hand turns beyond the forearm is spread along the forearm
        F = maps["lowerarm_" + side][0]
        rest = B @ A.T @ np.linalg.inv(_turn(bones["hand_" + side][0] - bones["lowerarm_" + side][0],
                                             j["wrist"] - j["elbow"]))
        d = _unit(j["wrist"] - j["elbow"])
        skew = np.array([rest[2, 1] - rest[1, 2], rest[0, 2] - rest[2, 0], rest[1, 0] - rest[0, 1]])
        twist[side] = (2.0 * math.atan2(skew @ d, 1.0 + np.trace(rest)), d, j["elbow"],
                       np.linalg.norm(j["wrist"] - j["elbow"]))
        # fingers close around the thumbward axis; the thumb folds over them
        curl = t_across
        palm = np.cross(t_along, t_across) * s                    # out of the palm, toward the body
        sign = 1.0 if (np.cross(curl, t_along) @ palm) > 0 else -1.0
        for f in FINGERS:
            M, o0, o1 = maps["hand_" + side]
            for k, a in ((1, 1.25), (2, 1.45), (3, 0.9)):
                b = bones["%s_0%d_%s" % (f, k, side)][0]
                at = o1 + M @ (b - o0)
                M = _axis(curl, sign * a) @ M
                o0, o1 = b, at
                maps["%s_0%d_%s" % (f, k, side)] = (M, b, at)
        M, o0, o1 = maps["hand_" + side]
        for k, a in ((1, 0.35), (2, 0.75), (3, 0.7)):
            b = bones["thumb_0%d_%s" % (k, side)][0]
            at = o1 + M @ (b - o0)
            M = _axis(_unit(t_along * 0.8 + palm * 0.3), (1.0 if (np.cross(t_along, t_across) @ palm) > 0 else -1.0) * a) @ M
            o0, o1 = b, at
            maps["thumb_0%d_%s" % (k, side)] = (M, b, at)
    n0 = bones["neck_01"][0]
    maps["head"] = (np.eye(3) * 1.1, n0, n0)                       # the face reads at game size
    w = W[:, [col[n] for n in maps if n in col]]
    used = [n for n in maps if n in col]
    total = np.maximum(w.sum(1, keepdims=True), 1e-9)
    out = np.zeros_like(co)
    for i, n in enumerate(used):
        M, o0, o1 = maps[n]
        p = (co - o0) @ M.T + o1
        if n.startswith("lowerarm_"):
            ang, d, e, ln = twist[n[-1]]
            t = np.clip((p - e) @ d / ln, 0, 1) * ang
            r = p - e
            p = (e + r * np.cos(t)[:, None] + np.cross(d, r) * np.sin(t)[:, None]
                 + np.outer(r @ d, d) * (1 - np.cos(t))[:, None])
        out += w[:, i:i + 1] / total * p
    # --- weights under the hero rig's names
    hero = {}

    def give(name, arr):
        hero[name] = hero.get(name, 0) + arr

    z = out[:, 2]
    low = np.clip((1.33 - z) / 0.1, 0, 1)
    up = np.clip((z - 1.5) / 0.09, 0, 1)
    for i, n in enumerate(used):
        a = w[:, i] / total[:, 0]
        base, side = (n[:-2], "." + n[-1].upper()) if n[-2] == "_" and n[-1] in "lr" else (n, "")
        if base in ("pelvis", "spine_01"):
            give("hips", a)
        elif base == "spine_02":
            give("spine", a)
        elif base == "spine_03":
            give("spine", a * low)
            give("chest", a * (1 - low))
        elif base == "clavicle":
            give("chest", a)
        elif base == "neck_01":
            give("head", a * up)
            give("chest", a * (1 - up))
        elif base == "head":
            give("head", a)
        else:
            to = {"upperarm": "upper_arm", "lowerarm": "forearm", "thigh": "thigh", "calf": "shin",
                  "foot": "foot", "ball": "foot"}.get(base, "hand")
            give(to + side, a)
    keep = W[:, col["body"]] > 0.5
    eyes = (W[:, col["helper-l-eye"]] + W[:, col["helper-r-eye"]]) > 0.5
    faces = [tuple(p.vertices) for p in h.data.polygons
             if all(keep[i] for i in p.vertices) or all(eyes[i] for i in p.vertices)]
    marks = {n: W[:, col[n]] > 0.5 for n in ("scalp", "lips", "ears")}
    marks["eyes"] = eyes
    bpy.data.objects.remove(h, do_unlink=True)
    bpy.data.objects.remove(rig, do_unlink=True)
    ids = sorted({i for f in faces for i in f})
    at = {i: k for k, i in enumerate(ids)}
    body = _obj("body", [tuple(out[i]) for i in ids], [tuple(at[i] for i in f) for f in faces], skin, smooth=True)
    body = _attach(body)
    body.name = "body"
    for name, arr in list(hero.items()) + [("_" + k, v.astype(float)) for k, v in marks.items()]:
        g = body.vertex_groups.new(name=name)
        for k, i in enumerate(ids):
            if arr[i] > 0.01:
                g.add([k], float(arr[i]), "REPLACE")
    return body


def marked(body, name):
    """Vertex indices of a marker group ("_scalp", "_lips", "_ears", "_eyes")."""
    g = body.vertex_groups[name].index
    return {v.index for v in body.data.vertices if any(e.group == g and e.weight > 0.5 for e in v.groups)}


# ---------------------------------------------------------------- fitting
_FIT = {}


def _region(body, bones):
    """(BVH, vertex weights) of the body faces that mostly follow `bones`."""
    k = (body.name, tuple(bones))
    if k not in _FIT:
        gn = {g.index: g.name for g in body.vertex_groups if not g.name.startswith("_")}
        ws = [{gn[e.group]: e.weight for e in v.groups if e.group in gn} for v in body.data.vertices]
        top = [max(w, key=w.get) if w else "" for w in ws]
        co = [v.co.copy() for v in body.data.vertices]
        faces = [tuple(p.vertices) for p in body.data.polygons if sum(top[i] in bones for i in p.vertices) >= 2]
        _FIT[k] = (BVHTree.FromPolygons(co, faces), co, faces, ws)
    return _FIT[k]


def skin_weights(region, p):
    """Bone weights of the body surface nearest to p."""
    tree, co, faces, ws = region
    _, _, i, _ = tree.find_nearest(p)
    out, total = {}, 0.0
    for v in faces[i]:
        k = 1.0 / ((co[v] - Vector(p)).length + 1e-4)
        total += k
        for n, w in ws[v].items():
            out[n] = out.get(n, 0.0) + w * k
    return {n: w / total for n, w in out.items()}


def _blur(r, closed, n):
    for _ in range(n):
        up, dn = np.vstack([r[:1], r[:-1]]), np.vstack([r[1:], r[-1:]])
        if closed:
            lf, rt = np.roll(r, 1, 1), np.roll(r, -1, 1)
        else:
            lf, rt = np.hstack([r[:, :1], r[:, :-1]]), np.hstack([r[:, 1:], r[:, -1:]])
        r = r * 0.4 + (up + dn + lf + rt) * 0.15
    return r


def wrap(body, arm, name, line, bones, key, clear=0.01, thick=0.008, span=None, shape=None, slant=None,
         res=(12, 36), rmax=0.3, blur=6, rigid=None, weights=None, rim=None, rim_r=0.006, bevel=0.0025):
    """A piece around `line` (points the axis runs through, first = start).
    span: (from, to) radians about the axis, 0 = front (+X), + toward the left;
    None goes all the way round. clear: metres above the body, or a function
    of (t, a); shape(t, a) adds to the radius; slant(a) moves each end along
    the axis: returns (start shift, end shift) in t. rigid: the one bone that
    carries the piece, else it bends with the skin (or weights(point)). rim:
    colour of a rolled edge along its start, end and open sides."""
    nt, na = res
    tree = _region(body, bones)
    pts = [Vector(p) for p in line]
    cum = [0.0]
    for a, b in zip(pts, pts[1:]):
        cum.append(cum[-1] + (b - a).length)

    def on(t):
        d = min(max(t, 0.0), 1.0) * cum[-1]
        i = next((i for i in range(len(pts) - 1) if d <= cum[i + 1] + 1e-9), len(pts) - 2)
        u = (pts[i + 1] - pts[i]).normalized()
        return pts[i] + u * (d - cum[i]) + u * ((t - min(max(t, 0.0), 1.0)) * cum[-1]), u

    closed = span is None
    angles = [math.tau * j / na for j in range(na)] if closed else \
        [span[0] + (span[1] - span[0]) * j / (na - 1) for j in range(na)]
    R = np.full((nt + 1, len(angles)), np.nan)
    C, D, T = {}, {}, {}
    for i in range(nt + 1):
        for j, a in enumerate(angles):
            s0, s1 = slant(a) if slant else (0.0, 0.0)
            t = s0 + (1.0 + s1 - s0) * i / nt
            c, u = on(t)
            f = Vector((1, 0, 0)) - u * u.x
            f = f.normalized() if f.length > 0.2 else (Vector((0, 0, 1)) - u * u.z).normalized()
            l = u.cross(f)
            l = l if l.y >= 0 else -l
            d = f * math.cos(a) + l * math.sin(a)
            C[i, j], D[i, j], T[i, j] = c, d, t
            at, far = c, None
            for _ in range(6):
                hit = tree[0].ray_cast(at, d)
                if hit[0] is None or (hit[0] - c).length > rmax:
                    break
                far = (hit[0] - c).length
                at = hit[0] + d * 1e-4
            if far:
                R[i, j] = far
    fill = np.nanmedian(R)
    for _ in range(40):
        gap = np.isnan(R)
        if not gap.any():
            break
        P = np.pad(R, 1, mode="edge")
        if closed:
            P[1:-1, 0], P[1:-1, -1] = R[:, -1], R[:, 0]
        near = np.stack([P[:-2, 1:-1], P[2:, 1:-1], P[1:-1, :-2], P[1:-1, 2:]])
        have = ~np.isnan(near)
        mean = np.where(have.any(0), np.nansum(near, 0) / np.maximum(have.sum(0), 1), np.nan)
        R = np.where(gap, mean, R)
    R = np.where(np.isnan(R), fill, R)
    smooth = _blur(R, closed, blur)
    R = np.maximum(smooth, _blur(np.maximum(R, smooth), closed, 2))
    V = []
    for i in range(nt + 1):
        for j, a in enumerate(angles):
            c = clear(T[i, j], a) if callable(clear) else clear
            V.append(C[i, j] + D[i, j] * (R[i, j] + c + (shape(T[i, j], a) if shape else 0.0)))
    m = len(angles)
    F = []
    for i in range(nt):
        for j in range(m if closed else m - 1):
            q = (i * m + j, i * m + (j + 1) % m, (i + 1) * m + (j + 1) % m, (i + 1) * m + j)
            F.append(q)
    n = (V[F[0][1]] - V[F[0][0]]).cross(V[F[0][3]] - V[F[0][0]])
    if n.dot(D[0, 0]) < 0:
        F = [f[::-1] for f in F]
    o = _attach(_obj(name, [tuple(v) for v in V], F, key, smooth=True))
    so = o.modifiers.new("solid", "SOLIDIFY")
    so.thickness, so.offset = thick, 1.0
    if bevel:
        bv = o.modifiers.new("bevel", "BEVEL")
        bv.width, bv.segments, bv.limit_method, bv.angle_limit = bevel, 1, "ANGLE", 0.9
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        for md in [x.name for x in o.modifiers]:
            bpy.ops.object.modifier_apply(modifier=md)
    made = [o]
    if rim:
        loops = [[V[j] + D[0, j] * thick * 0.6 for j in range(m)], [V[nt * m + j] + D[nt, j] * thick * 0.6 for j in range(m)]]
        if not closed:
            loops = [loops[0] + [V[i * m + m - 1] + D[i, m - 1] * thick * 0.6 for i in range(1, nt)]
                     + loops[1][::-1] + [V[i * m] + D[i, 0] * thick * 0.6 for i in range(nt - 1, 0, -1)]]
        made += [cord(l, rim_r, rim, closed=True) for l in loops]
    for o in made:
        bind(o, arm, rigid, weights or (lambda p: skin_weights(tree, p)))
    return made


def bind(o, arm, rigid, weights=None):
    """Weights `o` to one bone, or to weights(world point)."""
    groups = {}
    for v in o.data.vertices:
        for n, w in ({rigid: 1.0} if rigid else weights(o.matrix_world @ v.co)).items():
            if w > 0.01:
                if n not in groups:
                    groups[n] = o.vertex_groups.new(name=n)
                groups[n].add([v.index], w, "REPLACE")
    o.parent = arm
    o.modifiers.new("rig", "ARMATURE").object = arm
    return o


def cord(pts, r, key, closed=False, n=6, flat=1.0):
    """A tube through pts: rolled rims, straps (flat < 1), rope."""
    P = [Vector(p) for p in pts]
    m = len(P)
    V, F = [], []
    side = None
    for i, p in enumerate(P):
        a, b = (P[i - 1], P[(i + 1) % m]) if closed else (P[max(i - 1, 0)], P[min(i + 1, m - 1)])
        t = (b - a).normalized()
        if side is None:
            side = t.cross(Vector((0.3, 0.2, 1))).normalized()
        side = (side - t * side.dot(t)).normalized()
        up = t.cross(side)
        V += [tuple(p + side * (r * math.cos(math.tau * k / n)) + up * (r * flat * math.sin(math.tau * k / n)))
              for k in range(n)]
    for i in range(m if closed else m - 1):
        for k in range(n):
            a, b = i * n, ((i + 1) % m) * n
            F.append((a + k, a + (k + 1) % n, b + (k + 1) % n, b + k))
    if not closed:
        F += [tuple(range(n))[::-1], tuple((m - 1) * n + k for k in range(n))]
    o = _obj("cord", V, F, key, smooth=True)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    return _attach(o)


def plate(outline, at, facing, key, thick=0.01, up=(0, 0, 1), bulge=0.0, bevel=0.003):
    """A flat shape standing on a surface: outline [(across, up)], its middle
    `at`, its face toward `facing`. Badges, buckles, flaps, blades of a crest."""
    n = Vector(facing).normalized()
    u = (Vector(up) - n * Vector(up).dot(n)).normalized()
    s = u.cross(n)
    c = Vector(at)
    m = len(outline)
    V = [tuple(c + s * x + u * y) for x, y in outline] + [tuple(c + n * thick + s * x + u * y) for x, y in outline]
    V.append(tuple(c + n * (thick + bulge)))
    F = [tuple(range(m))[::-1]] + [(i, (i + 1) % m, m + (i + 1) % m, m + i) for i in range(m)] \
        + [(m + i, m + (i + 1) % m, 2 * m) for i in range(m)]
    o = _obj("plate", V, F, key)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    o = _attach(o)
    if bevel:
        bv = o.modifiers.new("bevel", "BEVEL")
        bv.width, bv.segments, bv.limit_method, bv.angle_limit = bevel, 2, "ANGLE", 0.9
    return o


def stud(p, r, key):
    return ellipsoid(p[0], p[1], p[2], r, r, r, key, seg=8, rings=6)


def surface(body, bones, origin, direction, out=0.0, rmax=0.35):
    """The body's outermost point from `origin` along `direction`, `out` above it."""
    o, d = Vector(origin), Vector(direction).normalized()
    at, far = o, None
    for _ in range(6):
        hit = _region(body, bones)[0].ray_cast(at, d)
        if hit[0] is None or (hit[0] - o).length > rmax:
            break
        far, at = hit[0], hit[0] + d * 1e-4
    return (far if far is not None else o) + d * out
