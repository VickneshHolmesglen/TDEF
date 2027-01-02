"""The hero's equipment as 3D pieces fitted to the rigged Warden-Smith.

Every equippable item with a fitted 2D overlay (assets/art/characters/gear/
<id>_worn.png) gets a glb here, plus "hero_hammer", the default main-hand
piece. Designed from those overlays (palette, silhouette) and the item
names; each piece is an archetype (open helm, cuirass, gauntlet, kite
shield...) with the item's colours. Garments (cuirass, coat, leggings,
boot shells) are cut from the hero body with shell(), so they copy its
skin weights and bend with it; rigid pieces (helm, pauldrons, weapon,
shield) are weighted to one bone. Each glb holds the hero armature and one
skinned mesh painted with bake_lit; UnitModel3D.set_attachments binds it to
the hero model's own skeleton by bone name.

    exec(open(r"G:/TDef/tools/asset-pipeline/blender/gear_model.py").read())
    build_gear_base()          # the hero body + rig to fit against
    make_gear("iron_helm")     # one item -> assets/art/units3d/gear/iron_helm.glb
    # or every item, one per timer tick, logging to GEAR_LOG:
    queue_gear(list(GEAR))

Conventions as in rigged_monster.py: metres, faces +X, Y is the left, Z up.
"""
exec(open(r"G:/TDef/tools/asset-pipeline/blender/hero_model.py").read())

import bmesh

GEAR_ART = ART + "gear/"
GEAR_RAW = RAW + "gear/"
GEAR_LOG = RAW + "gear/gear_log.txt"

# ---------------------------------------------------------------- palettes
# (main, dark, trim) per item family, read off the worn overlays. Plate
# families are metal over leather, the others are made of their main stuff.
def _family(main, dark, trim, kind="metal", trim_kind="metal"):
    return stuff(main, kind), stuff(dark, "leather" if kind == "metal" else kind), stuff(trim, trim_kind)


PAL = {
    "smith":       (HERO_PLATE, HERO_LEATHER, HERO_BRASS),
    "iron":        _family("#77787a", "#443830", "#5f4329", trim_kind="leather"),
    "reinforced":  _family("#7a7a7c", "#4f3b28", "#8a6a36"),
    "steel":       _family("#63789a", "#2f3a50", "#a3b0c0"),
    "brute":       _family("#6f6961", "#433e39", "#5f5244"),
    "warlord":     _family("#56524f", "#2c2727", "#8c4826"),
    "ascendant":   _family("#a8904f", "#5c4a2a", "#d8c68c"),
    "sentinel":    _family("#737680", "#30323a", "#a9702a"),
    "leather":     _family("#85532a", "#553419", "#3a2a1e", "leather", "leather"),
    "goblin":      _family("#85501f", "#46301f", "#7c8084", "leather"),
    "rift":        _family("#57458a", "#2e2452", "#9a86c4", "cloth"),
    "troll":       _family("#6b5f50", "#463b30", "#8f8370", "leather", "hair"),
    "lurker":      _family("#8a4522", "#4d2416", "#4f868c", "leather"),
    "wood":        _family("#7d5630", "#4a3019", "#a8501c", "leather"),
}
BONE_WHITE = stuff("#e6dcc4", "leather")
VISOR_DARK = "#1c1a1a"


# ---------------------------------------------------------------- helpers
def keep_verts(o, keep):
    """Deletes the vertices of `o` (located, unrotated) whose world point
    fails keep(co); open shells are made solid by the caller."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    loc = o.location
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep(v.co + loc)], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()
    return o


def ring(c, r, rmin, key, axis="z", n=28, m=8):
    """Torus around `axis` centred on c (its origin, so rot_obj turns it in
    place): radius r, or (ra, rb) for an oval."""
    ra, rb = (r, r) if not isinstance(r, tuple) else r
    v, f = [], []
    for i in range(n):
        a = math.tau * i / n
        ca, sa = math.cos(a), math.sin(a)
        for j in range(m):
            b = math.tau * j / m
            rr = 1.0 + rmin * math.cos(b) / max(ra, rb)
            h = rmin * math.sin(b)
            p, q = ra * ca * rr, rb * sa * rr
            if axis == "z":
                v.append((p, q, h))
            elif axis == "y":
                v.append((p, h, q))
            else:
                v.append((h, p, q))
    for i in range(n):
        for j in range(m):
            a0, a1 = i * m + j, i * m + (j + 1) % m
            b0, b1 = ((i + 1) % n) * m + j, ((i + 1) % n) * m + (j + 1) % m
            f.append((a0, b0, b1, a1))
    o = _obj("ring", v, f, key, smooth=True)
    o.location = c
    return _attach(o)


def straight_blade(root, tip, width, thick, face, key, taper=0.22):
    """Straight sword blade, diamond section, parallel edges then a point."""
    r, t = Vector(root), Vector(tip)
    d = (t - r)
    ln = d.length
    d.normalize()
    nrm = Vector(face) - d * Vector(face).dot(d)
    nrm.normalize()
    side = d.cross(nrm)
    v, f = [], []
    steps = [0.0, 0.5, 1.0 - taper, 1.0 - taper * 0.45]
    for u in steps:
        w = width * (1.0 if u <= 1.0 - taper else 0.55)
        c = r + d * (ln * u)
        v += [tuple(c + side * w * 0.5), tuple(c + nrm * thick * 0.5),
              tuple(c - side * w * 0.5), tuple(c - nrm * thick * 0.5)]
    for i in range(len(steps) - 1):
        for j in range(4):
            a0, a1 = i * 4 + j, i * 4 + (j + 1) % 4
            f.append((a0, a1, a1 + 4, a0 + 4))
    v.append(tuple(t))
    tip_i = len(v) - 1
    last = (len(steps) - 1) * 4
    f += [(last + j, last + (j + 1) % 4, tip_i) for j in range(4)]
    f.append((3, 2, 1, 0))
    return _attach(_obj("blade", v, f, key))


def lighten(o, keep):
    """Thins a piece cut from the dense skin to `keep` of its triangles."""
    m = o.modifiers.new("dec", "DECIMATE")
    m.ratio = keep
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        bpy.ops.object.modifier_move_to_index(modifier="dec", index=0)
        bpy.ops.object.modifier_apply(modifier="dec")


def sides(make):
    """make(s, side) for s = +1 (left, .L) and -1 (right, .R)."""
    for s in (1, -1):
        make(s, "L" if s > 0 else "R")


# ---------------------------------------------------------------- helmets
# Every helm is a skin over one egg around the head and hair.
HEAD_C, HEAD_R = Vector((0.004, 0, 1.672)), Vector((0.121, 0.098, 0.148))   # set by fit_head()
NECK_Z, HEAD_SCALE = 1.538, 1.1


def fit_head(body):
    """Fits the egg to the head: skin above the brows plus the hair."""
    g = body.vertex_groups["head"].index
    co = np.array([v.co for v in body.data.vertices if any(e.group == g and e.weight > 0.9 for e in v.groups)])
    top = co[co[:, 2] > head_z(1.7)]
    lo, hi = top.min(0), top.max(0)
    HEAD_R[:] = ((hi[0] - lo[0]) / 2 + 0.024, hi[1] + 0.022, 0.15 * HEAD_SCALE)
    HEAD_C[:] = ((hi[0] + lo[0]) / 2, 0.0, hi[2] + 0.018 - HEAD_R[2])


def head_z(z):
    """Heights below are written for a life-size head; this one is larger."""
    return NECK_Z + (z - NECK_Z) * HEAD_SCALE


def egg(a, e, grow=0.0, peak=0.0):
    """Point of the helm egg at heading a (0 = front) and elevation e."""
    r = HEAD_R + Vector((grow, grow, grow + peak * max(0.0, math.sin(e)) ** 6))
    return HEAD_C + Vector((r.x * math.cos(e) * math.cos(a), r.y * math.cos(e) * math.sin(a), r.z * math.sin(e)))


def at_height(z, grow=0.0):
    """Elevation where the egg stands at height z."""
    return math.asin(max(-0.95, min(0.95, (head_z(z) - HEAD_C.z) / (HEAD_R.z + grow))))


def skull(arm, key, low, high=None, grow=0.0, peak=0.0, span=None, ridge=0.0, thick=0.007, rim=None, rim_r=0.006,
          res=(12, 40)):
    """Part of the egg from height low(a) up to high(a) (None = the crown)."""
    n, m = res
    closed = span is None
    hs = [math.tau * j / m for j in range(m)] if closed else [span[0] + (span[1] - span[0]) * j / (m - 1) for j in range(m)]
    V, F = [], []
    for i in range(n + 1):
        for a in hs:
            e0, e1 = at_height(low(a), grow), at_height(high(a), grow) if high else math.pi / 2 - 0.02
            e = e0 + (e1 - e0) * i / n
            p = egg(a, e, grow, peak)
            if ridge:
                p += (p - HEAD_C).normalized() * ridge * math.exp(-(p.y / 0.014) ** 2) * (1 if e > 0.1 else 0)
            V.append(p)
    for i in range(n):
        for j in range(m if closed else m - 1):
            F.append((i * m + j, i * m + (j + 1) % m, (i + 1) * m + (j + 1) % m, (i + 1) * m + j))
    if closed and high is None:
        F.append(tuple(n * m + j for j in range(m)))
    o = _attach(_obj("skull", [tuple(v) for v in V], F, key, smooth=True))
    so = o.modifiers.new("solid", "SOLIDIFY")
    so.thickness, so.offset = thick, 1.0
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        bpy.ops.object.modifier_apply(modifier="solid")
    bind(o, arm, "head")
    if rim:
        out = lambda q: q + (q - HEAD_C).normalized() * thick * 0.6
        edge = [out(v) for v in V[:m]]
        if not closed:
            edge += [out(V[i * m + m - 1]) for i in range(1, n)] + [out(v) for v in V[n * m:]][::-1] \
                + [out(V[i * m]) for i in range(n - 1, 0, -1)]
        bind(cord(edge, rim_r, rim, closed=True), arm, "head")


def fin(arm, key, grow, peak, tall=0.03, wide=0.008, back=2.5, front=0.42):
    """The low crest along the crown, from the brow to the nape."""
    V, F, n = [], [], 22
    for i in range(n + 1):
        t = i / n
        e = front + (back - front) * t
        p = HEAD_C + Vector(((HEAD_R.x + grow) * math.cos(e), 0, (HEAD_R.z + grow + peak * max(0, math.sin(e)) ** 6) * math.sin(e)))
        d = (p - HEAD_C).normalized()
        h = tall * math.sin(math.pi * min(1.0, 0.12 + t * 0.95)) ** 0.6
        V += [tuple(p + Vector((0, -wide, 0))), tuple(p + d * h + Vector((0, -wide * 0.45, 0))),
              tuple(p + d * h + Vector((0, wide * 0.45, 0))), tuple(p + Vector((0, wide, 0)))]
    for i in range(n):
        F += [(i * 4 + k, i * 4 + k + 1, i * 4 + k + 5, i * 4 + k + 4) for k in range(3)]
    F += [(3, 2, 1, 0), tuple(n * 4 + k for k in range(4))]
    bind(_attach(_obj("fin", V, F, key)), arm, "head")


def horn(arm, key, big=1.0):
    for s in (1, -1):
        p = egg(s * 1.35, 0.55, 0.01)
        pts = [p, p + Vector((0.01, s * 0.045, 0.02)) * big, p + Vector((0.03, s * 0.075, 0.07)) * big,
               p + Vector((0.065, s * 0.07, 0.125)) * big]
        o = strand([tuple(q) for q in pts], 0.026 * big, key)
        bind(o, arm, "head")
        bind(ring(tuple(p), 0.027 * big, 0.006, HERO_IRON, axis="y"), arm, "head")


def rivets(arm, pts, key, bone, r=0.0055):
    for p in pts:
        bind(stud(p, r, key), arm, bone)


def ease(a, at, soft=0.16):
    """0 in front of heading `at`, 1 behind it."""
    x = min(1.0, max(0.0, (abs((a + math.pi) % math.tau - math.pi) - at) / soft + 0.5))
    return x * x * (3 - 2 * x)


def open_helm(p, crest=False, cheeks=False, nasal=True, horns=False):
    main, dark, trim = p

    def build(arm, body):
        fit_head(body)
        low = lambda a: 1.712 - 0.075 * ease(a, 1.0, 0.5) - 0.03 * ease(a, 2.2, 0.8)
        skull(arm, main, low, grow=0.006, peak=0.012, ridge=0.005, rim=trim)
        skull(arm, trim, low, lambda a: low(a) + 0.024, grow=0.0145, res=(2, 40), thick=0.005)
        rivets(arm, [egg(a, at_height(low(a) + 0.012, 0.0145), 0.0205) for a in
                     (math.tau * (k + 0.5) / 14 for k in range(14))], main, "head", 0.0045)
        if cheeks:
            for s in (1, -1):
                skull(arm, main, lambda a: 1.575 + 0.05 * abs(abs(a) - 1.2), lambda a: low(a) + 0.01, grow=0.01,
                      span=(s * 0.78, s * 1.62), res=(6, 8), rim=trim, rim_r=0.0045)
        if nasal:
            q = egg(0, at_height(1.7, 0.01), 0.014)
            bind(plate([(-0.01, -0.062), (0.01, -0.062), (0.016, 0.0), (0.011, 0.03), (-0.011, 0.03), (-0.016, 0.0)],
                       q, (1, 0, 0.02), trim, thick=0.006), arm, "head")
        if crest:
            fin(arm, trim, 0.012, 0.012, tall=0.026)
        if horns:
            horn(arm, BONE_WHITE)
    return build


def closed_helm(p, crest=False, horns=False):
    main, dark, trim = p

    def build(arm, body):
        fit_head(body)
        skull(arm, main, lambda a: 1.555 - 0.02 * ease(a, 1.9, 0.8), grow=0.014, peak=0.014, ridge=0.006, rim=trim)
        skull(arm, VISOR_DARK, lambda a: 1.668, lambda a: 1.69, grow=0.0185, span=(-0.95, 0.95), res=(1, 16), thick=0.004)
        skull(arm, main, lambda a: 1.57, lambda a: 1.67 - 0.012 * abs(a), grow=0.022, span=(-1.1, 1.1), res=(6, 20),
              rim=trim, rim_r=0.005, thick=0.005)
        skull(arm, trim, lambda a: 1.69, lambda a: 1.712, grow=0.022, span=(-1.25, 1.25), res=(1, 18), thick=0.005)
        for s in (1, -1):
            rivets(arm, [egg(s * a, at_height(z, 0.02), 0.029) for a in (0.28, 0.42, 0.56) for z in (1.6, 1.625, 1.65)],
                   VISOR_DARK, "head", 0.0045)
            rivets(arm, [egg(s * 1.15, at_height(1.69, 0.02), 0.028)], trim, "head", 0.011)
        if crest:
            fin(arm, trim, 0.018, 0.014, tall=0.036)
        if horns:
            horn(arm, BONE_WHITE, 1.25)
    return build


def crown(p, fangs=False):
    main, dark, trim = p

    def build(arm, body):
        fit_head(body)
        band = main if not fangs else dark
        low = lambda a: 1.716 - 0.02 * ease(a, 1.6, 1.6)
        skull(arm, band, low, lambda a: low(a) + 0.03, grow=0.008, res=(2, 40), thick=0.006, rim=trim, rim_r=0.004)
        n = 9 if not fangs else 7
        for i in range(n):
            a = math.tau * i / n
            q = egg(a, at_height(low(a) + 0.028, 0.008), 0.012)
            out = Vector((math.cos(a), math.sin(a), 0))
            if fangs:
                bind(cone_at(tuple(q), 0.012, 0.06, BONE_WHITE, axis=tuple(out * 0.3 + Vector((0, 0, 1))), n=7), arm, "head")
            else:
                h = 0.075 if i == 0 else 0.045
                bind(plate([(-0.02, -0.006), (0.02, -0.006), (0.009, h * 0.55), (0.0, h), (-0.009, h * 0.55)], q - out * 0.006,
                           out, band, thick=0.007), arm, "head")
        if not fangs:
            q = egg(0, at_height(low(0) + 0.018, 0.01), 0.02)
            bind(ellipsoid(q.x, q.y, q.z, 0.008, 0.014, 0.018, stuff("#5aa9d8", "metal"), seg=6, rings=4), arm, "head")
    return build


def hood(p):
    main, dark, trim = p

    def build(arm, body):
        fit_head(body)
        low = lambda a: 1.737 - 0.19 * ease(a, 0.95, 0.35)
        skull(arm, main, low, grow=0.016, peak=0.012, ridge=0.003, thick=0.009, rim=trim, rim_r=0.007)
        collar(body, arm, main, trim, 0.03)
    return build


# ---------------------------------------------------------------- chest
def collar(body, arm, key, trim, clear, top=1.56, flare=0.02):
    """A standing neck piece over the shoulders."""
    wrap(body, arm, "collar", [(-0.012, 0, 1.462), (-0.004, 0, top)], ("chest", "head"), key, rmax=0.125,
         clear=lambda t, a: clear * 0.55 + flare * t + 0.022 * (1 - t) ** 2, thick=0.008, res=(6, 30), blur=10, rim=trim,
         slant=lambda a: (0.0, -0.3 * math.cos(a) - 0.05), weights=lambda q: {"chest": 1.0})


def pauldrons(arm, main, trim, big=1.0, spikes=False, strap=None):
    """Three overlapping plates per shoulder, riding on the upper arm."""
    for s in (1, -1):
        bone = "upper_arm." + ("L" if s > 0 else "R")
        c0 = Vector((0.006, s * 0.212, 1.425))
        ax = Vector((0, s * 0.78, 0.62)).normalized()
        down = Vector((-0.03, s * 0.3, -0.95)).normalized()
        u = Vector((1, 0, 0))
        v = ax.cross(u) * s                         # toward the arm's outside, downward
        v = v if v.z < 0 else -v
        for k, (lo, hi, r, shift, half) in enumerate(((0.0, 1.42, 0.094, 0.0, math.pi), (1.1, 1.5, 0.094, 0.032, 1.7),
                                                       (1.15, 1.52, 0.09, 0.062, 1.55))):
            r *= big
            c = c0 + down * shift * big
            m, n = (28 if k == 0 else 18), 7
            V, F = [], []
            for i in range(n + 1):
                e = lo + (hi - lo) * i / n
                for j in range(m):
                    a = math.tau * j / m if k == 0 else -half + 2 * half * j / (m - 1)
                    flat = 1.0 - 0.2 * max(0.0, -math.cos(a)) * math.sin(e)      # cut short at the neck
                    d = ax * math.cos(e) * 0.92 + (u * math.sin(a) * 1.05 + v * math.cos(a)) * math.sin(e) * flat
                    V.append(c + d * (r + 0.007 * (i / n) ** 3))
            for i in range(n):
                for j in range(m if k == 0 else m - 1):
                    F.append((i * m + j, i * m + (j + 1) % m, (i + 1) * m + (j + 1) % m, (i + 1) * m + j))
            f = F[len(F) // 2]
            if (V[f[1]] - V[f[0]]).cross(V[f[3]] - V[f[0]]).dot(V[f[0]] - c) < 0:
                F = [q[::-1] for q in F]
            o = _attach(_obj("lame", [tuple(q) for q in V], F, main, smooth=True))
            so = o.modifiers.new("solid", "SOLIDIFY")
            so.thickness, so.offset = 0.007, 1.0
            with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
                bpy.ops.object.modifier_apply(modifier="solid")
            bind(o, arm, bone)
            edge = [q + (q - c).normalized() * 0.004 for q in V[n * m:]]
            bind(cord(edge, 0.0042, trim, closed=k == 0), arm, bone)
            pick = range(3, m, 5) if k == 0 else (1, m - 2)
            rivets(arm, [V[(n - 1) * m + j] + (V[(n - 1) * m + j] - c).normalized() * 0.008 for j in pick], trim, bone)
        if spikes:
            for d, h in ((ax, 0.085), (ax + u * 0.55, 0.06), (ax - u * 0.55, 0.06)):
                d = d.normalized()
                bind(cone_at(tuple(c0 + d * 0.094 * big), 0.02, h * big, BONE_WHITE, axis=tuple(d), n=8), arm, bone)


def skirt_weights(q):
    """Hips at the belt, more of the nearer thigh toward the hem."""
    k = min(0.75, max(0.0, (0.95 - q.z) / 0.35))
    left = min(1.0, max(0.0, 0.5 + q.y / 0.16))
    return {"hips": 1 - k, "thigh.L": k * left, "thigh.R": k * (1 - left)}


def panel(body, arm, key, trim, span, z, clear, top=0.965, flare=0.03, thick=0.007):
    """One hanging piece of a skirt or tabard, between two headings."""
    wrap(body, arm, "panel", [(0.0, 0, top), (0.0, 0, z)], ("hips", "thigh.L", "thigh.R"), key, span=span,
         clear=lambda t, a: clear + 0.01 + flare * t, thick=thick, res=(8, 12), rmax=0.27, blur=20,
         weights=skirt_weights, rim=trim, rim_r=0.0045)


def cuirass(p, big=1.0, spikes=False, skirt=True, extra=None):
    main, dark, trim = p

    def build(arm, body):
        yoke(body, arm, dark, 0.017, thick=0.008, reach=0.27, middle=1.3, low=1.3)
        k = 0.02 + 0.03 * (big - 1.0)
        wrap(body, arm, "breast", [(0.0, 0, 1.0), (0.0, 0, 1.43)], TRUNK, main, clear=k, thick=0.009, res=(16, 44),
             rmax=0.26, blur=12, rim=trim, rim_r=0.0065,
             shape=lambda t, a: 0.02 * big * max(0.0, math.cos(a)) ** 2 * math.sin(math.pi * min(1, max(0, t))) ** 1.5
             + 0.007 * math.exp(-(a if a < math.pi else a - math.tau) ** 2 / 0.006),
             slant=lambda a: (0.0, -0.16 * math.cos(a) ** 2 - 0.1 * math.sin(a) ** 2))
        if skirt:
            for i in range(3):                         # faulds, overlapping downward
                wrap(body, arm, "fauld", [(0, 0, 0.99 - 0.055 * i), (0, 0, 0.915 - 0.055 * i)],
                     ("hips", "thigh.L", "thigh.R"), main, clear=k + 0.016 + 0.009 * i, thick=0.007, res=(3, 40),
                     rmax=0.27, blur=20, weights=skirt_weights, rim=trim if i == 2 else None, rim_r=0.005)
        belt(body, arm, 1.0, dark, trim, clear=k + 0.016, wide=0.04)
        collar(body, arm, dark, trim, k)
        pauldrons(arm, main, trim, big, spikes)
        if extra:
            extra(arm, body)
    return build


def smith_cuirass(arm, body):
    """The Warden-Smith's own leathers: a laced leather cuirass with the
    hammer badge, tabard and side panels, tools on a double belt."""
    steel, lea, brass = P["smith"]
    dk = HERO_LEATHER_DK
    yoke(body, arm, lea, 0.016, thick=0.008, reach=0.27, middle=1.3, low=1.3)
    wrap(body, arm, "breast", [(0.0, 0, 0.97), (0.0, 0, 1.43)], TRUNK, lea, clear=0.018, thick=0.008, res=(16, 44),
         rmax=0.26, blur=12, rim=dk, slant=lambda a: (0.0, -0.1 * math.cos(a) ** 2 - 0.1 * math.sin(a) ** 2),
         shape=lambda t, a: 0.012 * max(0.0, math.cos(a)) ** 2 * math.sin(math.pi * min(1, max(0, t))))
    # seams of the shaped panels
    for a in (0.62, -0.62, 2.5, -2.5):
        d = Vector((math.cos(a), math.sin(a), 0))
        bind(cord([surface(body, TRUNK, (0, 0, 1.03 + 0.045 * i), d, 0.028) for i in range(8)], 0.0045, dk), arm, None,
             lambda q: skin_weights(_region(body, TRUNK), q))
    collar(body, arm, lea, dk, 0.016)
    panel(body, arm, lea, dk, (-0.62, 0.62), 0.6, 0.03)
    panel(body, arm, lea, dk, (math.pi - 0.7, math.pi + 0.7), 0.62, 0.028)
    for s in (1, -1):
        panel(body, arm, dk, lea, (s * 0.66, s * 2.4) if s > 0 else (-2.4, -0.66), 0.74, 0.028, flare=0.035)
    belt(body, arm, 1.005, dk, brass, clear=0.034, wide=0.042)
    belt(body, arm, 0.945, dk, brass, clear=0.045, wide=0.03)
    # badge: a steel shield with the smith's hammer
    b = surface(body, TRUNK, (0, 0.03, 1.255), (1, 0, 0), 0.05)
    b.y = 0.0
    f = (1, 0, 0.08)
    for o in (plate([(-0.042, 0.05), (0, 0.058), (0.042, 0.05), (0.042, -0.005), (0.026, -0.042), (0, -0.062),
                     (-0.026, -0.042), (-0.042, -0.005)], b, f, steel, thick=0.01, bulge=0.004),
              plate([(-0.006, -0.036), (0.006, -0.036), (0.006, 0.02), (-0.006, 0.02)], b + Vector((0.012, 0, 0)), f, brass, 0.007),
              plate([(-0.026, 0.008), (0.026, 0.008), (0.026, 0.032), (-0.026, 0.032)], b + Vector((0.012, 0, 0)), f, brass, 0.009)):
        bind(o, arm, "chest")
    # straps from the collar to the pauldrons
    for s in (1, -1):
        pts = [surface(body, TRUNK, (0, s * y, z), (1, 0, 0), 0.032) for y, z in ((0.1, 1.39), (0.112, 1.31), (0.12, 1.22))]
        bind(cord(pts, 0.013, dk, n=8, flat=0.35), arm, "chest")
        bind(cord([pts[1] + Vector((0.006, s * y, z)) for y, z in ((-0.016, -0.014), (0.016, -0.014), (0.016, 0.014), (-0.016, 0.014))],
                  0.0035, brass, closed=True), arm, "chest")
    # tools: two pouches, tongs, a chisel
    hang = ("hips", "thigh.L", "thigh.R")
    for a, w, h in ((0.95, 0.075, 0.09), (-1.0, 0.085, 0.1), (-2.0, 0.07, 0.085)):
        d = Vector((math.cos(a), math.sin(a), 0))
        q = surface(body, hang, (0, 0, 0.9), d, 0.05, rmax=0.27)
        for o in (plate([(-w / 2, -h), (w / 2, -h), (w / 2, 0.012), (-w / 2, 0.012)], q, d, dk, thick=0.04, bevel=0.01),
                  plate([(-w / 2 - 0.004, -h * 0.45), (0, -h * 0.62), (w / 2 + 0.004, -h * 0.45), (w / 2 + 0.004, 0.018),
                         (-w / 2 - 0.004, 0.018)], q + d * 0.038, d, lea, thick=0.008),
                  stud(q + d * 0.049 - Vector((0, 0, h * 0.42)), 0.007, brass)):
            bind(o, arm, "hips")
    d = Vector((math.cos(1.5), math.sin(1.5), 0))
    q = surface(body, hang, (0, 0, 0.92), d, 0.056, rmax=0.27)
    for k in (1, -1):
        bind(cord([q + Vector((k * 0.016, 0, -0.19)), q + Vector((k * 0.02, 0.004, -0.09)), q + Vector((-k * 0.006, 0.006, -0.03)),
                   q + Vector((-k * 0.016, 0.004, 0.02)), q + Vector((-k * 0.006, 0.004, 0.045))], 0.005, HERO_IRON), arm, "hips")
    d = Vector((math.cos(1.85), math.sin(1.85), 0))
    q = surface(body, hang, (0, 0, 0.92), d, 0.056, rmax=0.27)
    bind(cord([q + Vector((0, 0, 0.05)), q + Vector((0, 0, -0.02))], 0.011, HERO_CORD, n=8), arm, "hips")
    bind(cord([q + Vector((0, 0, -0.02)), q + Vector((0, 0, -0.13))], 0.006, steel), arm, "hips")
    pauldrons(arm, steel, brass, 0.97)


def coat(p, length=0.62, collar_on=True):
    main, dark, trim = p

    def build(arm, body):
        yoke(body, arm, main, 0.016, thick=0.008, middle=1.3, low=1.3)
        wrap(body, arm, "coat", [(0.0, 0, 0.94), (0.0, 0, 1.43)], TRUNK, main, clear=0.019, thick=0.008, res=(16, 44),
             rmax=0.26, blur=8, rim=trim, rim_r=0.005, slant=lambda a: (0.0, -0.08))
        panel(body, arm, main, trim, (0.06, math.pi - 0.06), length, 0.028, flare=0.05)
        panel(body, arm, main, trim, (-math.pi + 0.06, -0.06), length, 0.028, flare=0.05)
        for s in (1, -1):
            side = "L" if s > 0 else "R"
            wrap(body, arm, "g_sleeve", arm_line(s), side_bones(ARM, side), main, clear=lambda t, a: 0.016 + 0.004 * t,
                 thick=0.006, res=(14, 18), rmax=0.11, rim=trim, rim_r=0.005, slant=lambda a: (0.0, -0.3),
                 shape=lambda t, a: 0.003 * math.sin(t * 40 + 2 * math.sin(a)))
            bind(cord([surface(body, TRUNK, (0, s * 0.035, 1.03 + 0.05 * i), (1, 0, 0), 0.031) for i in range(7)], 0.005, trim),
                 arm, None, lambda q: skin_weights(_region(body, TRUNK), q))
        rivets(arm, [surface(body, TRUNK, (0, 0, z), (1, 0, 0), 0.032) for z in (1.08, 1.15, 1.22, 1.29)], trim, "chest", 0.009)
        belt(body, arm, 0.99, dark, trim, clear=0.035, wide=0.05)
        if collar_on:
            collar(body, arm, main, trim, 0.02)
        else:
            collar(body, arm, dark, trim, 0.012, top=1.52)
    return build


def mantle(p):
    main, dark, trim = p

    def build(arm, body):
        cuirass((stuff("#6e6152", "leather"), dark, main), 1.0, skirt=False)(arm, body)
        for row, (r, z, n) in enumerate(((0.235, 1.4, 22), (0.19, 1.45, 18))):
            for i in range(n):
                a = math.tau * (i + 0.5 * row) / n
                x, y = -0.015 + r * 0.68 * math.cos(a), r * 1.12 * math.sin(a)
                o = strand([(x * 0.8, y * 0.8, z + 0.045), (x * 1.0, y * 1.0, z + 0.04), (x * 1.14, y * 1.1, z - 0.02),
                            (x * 1.12, y * 1.1, z - 0.09)], 0.032, (main, trim, dark)[(i + row) % 3], flat=0.5, seg=7, n=6)
                bind(o, arm, "chest")
        for s in (1, -1):
            panel(body, arm, dark, main, (0.3, math.pi - 0.3) if s > 0 else (-math.pi + 0.3, -0.3), 0.72, 0.03, flare=0.04)
    return build


# ---------------------------------------------------------------- gloves
def gauntlets(p, big=1.0, claws=None, plate_on=True):
    main, dark, trim = p
    lea = dark

    def build(arm, body):
        def make(s, side):
            fore, hand = "forearm." + side, "hand." + side
            shell(body, arm, "glove", lambda c, n: c.y * s > 0.27 and c.z < 0.955, lea, push=0.002, thick=0.004, relax=2)
            lighten(bpy.data.objects[[o.name for o in _COLL.objects if o.name.startswith("glove")][-1]], 0.4)
            m = Vector(HERO_JOINTS["fist"])
            bind(ellipsoid(m.x + 0.012, s * (m.y - 0.022), m.z + 0.012, 0.034, 0.022, 0.026, lea), arm, hand)   # no hole in the fist
            c = 0.014 * big + (big - 1) * 0.04
            line = arm_line(s, "elbow", "wrist")
            wrap(body, arm, "bracer", line, (fore,), main, clear=lambda t, a: c + 0.012 * max(0.0, 1 - 2.2 * (t - 0.12)),
                 thick=0.007, res=(12, 22), rmax=0.11, blur=8, rigid=fore, rim=trim, rim_r=0.0055,
                 slant=lambda a: (0.14 + 0.1 * math.sin(a) * s * -1, -0.1),
                 shape=(lambda t, a: 0.006 * math.exp(-((a - s * math.pi / 2 + math.pi) % math.tau - math.pi) ** 2 / 0.02))
                 if plate_on else None)
            for t in (0.42, 0.72):
                q = along(line[0], line[1], t)
                q2 = along(line[0], line[1], t + 0.055)
                wrap(body, arm, "strap", [q, q2], (fore,), lea if plate_on else trim, clear=c + 0.006, thick=0.006, res=(1, 20),
                     rmax=0.11, blur=8, rigid=fore)
            wrap(body, arm, "cuff", [along(line[0], line[1], 0.86), along(line[0], line[1], 1.06)], (fore, hand), lea,
                 clear=c * 0.8, thick=0.006, res=(3, 20), rmax=0.07, blur=10, rigid=hand, rim=trim, rim_r=0.0045)
            w, f = Vector(HERO_JOINTS["wrist"]), Vector(HERO_JOINTS["fist"])
            w.y, f.y = w.y * s, f.y * s
            out = Vector((0.1, s, 0)).normalized()
            if plate_on:                                # back of the hand in three lames
                for k in range(3):
                    q = surface(body, (hand,), w.lerp(f, 0.28 + 0.3 * k), out, 0.006, rmax=0.07)
                    wd = 0.038 * big
                    bind(plate([(-wd, -0.021), (wd, -0.021), (wd * 0.9, 0.02), (-wd * 0.9, 0.02)], q, out + Vector((0, 0, 0.12)),
                               main, thick=0.007, bulge=0.005), arm, hand)
                    rivets(arm, [q + out * 0.013 + Vector((x, 0, 0)) for x in (-wd * 0.7, wd * 0.7)], trim, hand, 0.0042)
            if claws:
                key = stuff(claws, "metal")
                for k in range(4):
                    q = f + Vector((0.035 - 0.024 * k, s * 0.03, -0.0))
                    o = strand([tuple(q), tuple(q + Vector((0.012, s * 0.03, -0.03))), tuple(q + Vector((0.02, s * 0.034, -0.06))),
                                tuple(q + Vector((0.03, s * 0.02, -0.085)))],
                               0.0095, key, seg=7, n=6)
                    bind(o, arm, hand)
        sides(make)
    return build


# ---------------------------------------------------------------- legs
def knee_cop(body, arm, s, side, key, trim, big=1.0):
    k = Vector(HERO_JOINTS["knee"])
    k.y *= s
    bones = ("thigh." + side, "shin." + side)
    wrap(body, arm, "cop", [k + Vector((-0.005, 0, 0.075 * big)), k + Vector((0.0, 0, -0.07 * big))], bones, key,
         span=(-1.35, 1.35), rmax=0.13, blur=10, rigid="shin." + side, res=(10, 16), rim=trim, rim_r=0.005,
         clear=lambda t, a: 0.016 + 0.026 * big * math.sin(math.pi * min(1, max(0, t))) * math.cos(a * 0.75), thick=0.007)
    q = surface(body, bones, k, (0.1, s, 0), 0.026, rmax=0.13)           # the fan outside the knee
    bind(plate([(math.cos(a) * 0.042 * big, math.sin(a) * 0.042 * big) for a in (math.tau * i / 12 for i in range(12))], q,
               (0.15, s, 0), key, thick=0.007, bulge=0.012), arm, "shin." + side)
    rivets(arm, [q + Vector((0.02 * 0.15, s * 0.02, 0))], trim, "shin." + side, 0.008)


def leggings(p, plates=False, knees=True, tassets=False, pads=None):
    main, dark, trim = p

    def build(arm, body):
        def make(s, side):
            th, sh = "thigh." + side, "shin." + side
            if pads is not False:
                wrap(body, arm, "g_leg", leg_line(s), (th, sh), main if not plates else dark, clear=0.017, thick=0.006,
                     res=(20, 20), rmax=0.15, slant=lambda a: (0.06, -0.3),
                     shape=lambda t, a: 0.0035 * math.sin(t * 34 + 2 * math.sin(a + 1)))
            if knees:
                knee_cop(body, arm, s, side, main if plates else trim, trim if plates else dark)
            kn, an = (Vector((v[0], v[1] * s, v[2])) for v in (HERO_JOINTS["knee"], HERO_JOINTS["ankle"]))
            if plates:
                wrap(body, arm, "greave", [kn.lerp(an, 0.14), kn.lerp(an, 0.84)], (sh,), main, span=(-1.75, 1.75), rigid=sh,
                     clear=lambda t, a: 0.036 - 0.006 * t, thick=0.007, res=(12, 20), rmax=0.12, blur=8, rim=trim,
                     shape=lambda t, a: 0.009 * math.exp(-a * a / 0.03))
                for t in (0.35, 0.65):
                    wrap(body, arm, "strap", [kn.lerp(an, t), kn.lerp(an, t + 0.045)], (sh,), dark, clear=0.034, thick=0.006,
                         res=(1, 20), rmax=0.12, blur=8, rigid=sh, span=(1.6, math.tau - 1.6))
            if tassets or (plates and pads is not False):
                hp = Vector(HERO_JOINTS["hip"])
                hp.y *= s
                for i in range(2):
                    wrap(body, arm, "tasset", [hp.lerp(kn, 0.18 + 0.2 * i), hp.lerp(kn, 0.44 + 0.2 * i)], (th,), main, rigid=th,
                         span=(s * 0.35 - 1.1, s * 0.35 + 1.1), clear=0.031 - 0.006 * i, thick=0.007, res=(5, 14), rmax=0.16, blur=10,
                         rim=trim if i or not plates else None, rim_r=0.005)
        sides(make)
    return build


def boots(p, plates=False, fur=False, cuff=True):
    main, dark, trim = p
    upper = dark if plates else main

    def build(arm, body):
        sole = stuff("#2a1f16", "leather")

        def make(s, side):
            sh, ft = "shin." + side, "foot." + side
            kn, an = (Vector((v[0], v[1] * s, v[2])) for v in (HERO_JOINTS["knee"], HERO_JOINTS["ankle"]))
            shoe(body, arm, side, upper, sole, out=0.016)
            wrap(body, arm, "g_boot", [kn.lerp(an, 0.38), kn.lerp(an, 1.02)], (sh,), upper, clear=lambda t, a: 0.024 - 0.007 * t,
                 thick=0.007, res=(8, 20), rmax=0.12, blur=8, rim=trim)
            if cuff:
                wrap(body, arm, "g_cuff", [kn.lerp(an, 0.36), kn.lerp(an, 0.52)], (sh,), dark if not plates else upper,
                     clear=lambda t, a: 0.034 - 0.008 * t, thick=0.007, res=(3, 20), rmax=0.12, blur=8, rim=trim, rim_r=0.005)
            for t in (0.66, 0.84):
                wrap(body, arm, "strap", [kn.lerp(an, t), kn.lerp(an, t + 0.045)], (sh,), dark if not plates else trim, clear=0.025,
                     thick=0.006, res=(1, 20), rmax=0.12, blur=8)
                q = surface(body, (sh,), kn.lerp(an, t + 0.022), (0.5, s, 0), 0.033, rmax=0.12)
                bind(plate([(-0.011, -0.012), (0.011, -0.012), (0.011, 0.012), (-0.011, 0.012)], q, (0.5, s, 0), trim, 0.005), arm, sh)
            if fur:
                for i in range(16):
                    a = math.tau * i / 16
                    c, d = kn.lerp(an, 0.4), Vector((math.cos(a), math.sin(a), 0))
                    q = surface(body, (sh,), c, d, 0.036, rmax=0.12)
                    o = strand([tuple(q + Vector((0, 0, 0.03))), tuple(q + d * 0.018 + Vector((0, 0, 0.01))), tuple(q + d * 0.02 - Vector((0, 0, 0.03))),
                                tuple(q + d * 0.016 - Vector((0, 0, 0.07)))], 0.022, (trim, main)[i % 2], flat=0.5, seg=6, n=6)
                    bind(o, arm, sh)
            if plates:
                shoe(body, arm, side, main, None, out=0.022, front=0.1, top=0.1)
                wrap(body, arm, "g_shin", [kn.lerp(an, 0.42), kn.lerp(an, 0.92)], (sh,), main, span=(-1.1, 1.1), rigid=sh, rmax=0.12,
                     clear=0.033, thick=0.007, res=(8, 14), blur=8, rim=trim, rim_r=0.005,
                     shape=lambda t, a: 0.008 * math.exp(-a * a / 0.03))
        sides(make)
    return build


# ---------------------------------------------------------------- weapons
GRIP = Vector((0.075, -0.335, 0.86))
DOWN = Vector((0.8, 0, -0.6)).normalized()       # blade held low, point forward
UP = Vector((0.45, 0, 0.89)).normalized()        # a lance carried point high
SIDE = Vector((0, 1, 0))


def sword(p, length=0.75, width=0.06, guard=0.1, pommel=True, core=None):
    main, dark, trim = p

    def make():
        g = GRIP
        limb(tuple(g - DOWN * 0.09), tuple(g + DOWN * 0.07), 0.018, 0.018, dark)
        if pommel:
            ellipsoid(*(g - DOWN * 0.11), 0.026, 0.026, 0.026, trim)
        cg = g + DOWN * 0.075
        limb(tuple(cg - SIDE * guard), tuple(cg + SIDE * guard), 0.016, 0.016, trim)
        straight_blade(tuple(g + DOWN * 0.08), tuple(g + DOWN * (0.08 + length)), width, 0.016,
                       (0.6, 0, 0.8), main)
        if core:
            straight_blade(tuple(g + DOWN * 0.1), tuple(g + DOWN * (0.06 + length * 0.8)), width * 0.35,
                           0.02, (0.6, 0, 0.8), core)
    return lambda arm, body: on_bone(arm, "hand.R", make)


def fang_blade(p):
    main, dark, trim = p

    def make():
        g = GRIP
        limb(tuple(g - DOWN * 0.08), tuple(g + DOWN * 0.06), 0.02, 0.02, dark)
        a = g + DOWN * 0.06
        strand([tuple(a), tuple(a + Vector((0.16, 0, -0.08))), tuple(a + Vector((0.32, 0, -0.06))),
                tuple(a + Vector((0.44, 0, 0.05)))], 0.075, BONE_WHITE, flat=0.55)
        ellipsoid(*a, 0.03, 0.05, 0.03, trim)
    return lambda arm, body: on_bone(arm, "hand.R", make)


def lance(p):
    main, dark, trim = p

    def make():
        g = GRIP
        limb(tuple(g - UP * 0.45), tuple(g + UP * 1.05), 0.017, 0.015, dark)
        cone_at(tuple(g + UP * 0.12), 0.075, 0.16, main, axis=tuple(UP), n=12)   # vamplate
        ring(tuple(g + UP * 1.02), 0.024, 0.008, trim, axis="z")
        cone_at(tuple(g + UP * 1.05), 0.036, 0.22, main, axis=tuple(UP), n=6)
    return lambda arm, body: on_bone(arm, "hand.R", make)


def hammer(arm, body):
    hero_hammer(arm)


def crossbow(arm, body):
    """The Longshot stance's heavy crossbow (GDD hero.md Rule 6b): stock along
    the hanging fist like the hammer's haft, bow across the front. The bolt
    lies on the -X side, which turns up when the arm levels it."""
    wood, dark, iron, glow = "#7a4f2a", "#4a3018", HERO_IRON, "#ffb03a"
    x, y = 0.09, -0.335

    def make():
        limb((x, y, 0.62), (x, y, 0.74), 0.045, 0.03, dark)                  # butt
        limb((x, y, 0.72), (x, y, 1.24), 0.03, 0.036, wood)                  # stock
        limb((x, y, 0.8), (x, y, 0.92), 0.035, 0.035, HERO_CORD)             # grip wrap
        box(x, y, 1.14, 0.1, 0.12, 0.08, iron)                               # bow clamp
        box(x, y, 1.0, 0.075, 0.075, 0.035, HERO_PLATE)
        for s in (1, -1):
            tip = (x, y + s * 0.4, 1.1)
            strand([(x, y + s * 0.02, 1.19), (x, y + s * 0.16, 1.2),
                    (x, y + s * 0.3, 1.18), tip], 0.05, iron, flat=0.7)
            ellipsoid(*tip, 0.024, 0.024, 0.024, HERO_PLATE)
            limb(tip, (x - 0.05, y, 0.94), 0.011, 0.011, "#efe4c8")         # string
        limb((x - 0.05, y, 0.92), (x - 0.05, y, 1.3), 0.012, 0.012, "#efe4c8")
        cone_at((x - 0.05, y, 1.29), 0.034, 0.12, glow, axis=(0, 0, 1), n=6)
        for r in (0.0, 0.05):
            box(x - 0.05, y, 0.93 + r, 0.06, 0.012, 0.04, "#c8482a")         # fletching
    on_bone(arm, "hand.R", make)


# ---------------------------------------------------------------- shields
SHIELD = (0.03, 0.4, 1.03)       # outside the left forearm
SHIELD_TURN = -0.6               # face turned from +Y toward the front (+X)


def round_shield(p, r=0.2, boss=True, face=None):
    main, dark, trim = p

    def make():
        x, y, z = SHIELD
        for o in (ellipsoid(x, y, z, r, 0.026, r, face or dark, seg=24, rings=12),
                  ring((x, y, z), r, 0.016, main, axis="y"),
                  boss and ellipsoid(x, y, z, r * 0.26, 0.055, r * 0.26, trim)):
            if o:
                rot_obj(o, rz=SHIELD_TURN)
    return lambda arm, body: on_bone(arm, "forearm.L", make)


def kite_shield(p, h=0.56, w=0.36):
    main, dark, trim = p

    def flat(pts, key, dy, thick):
        o = _obj("kite", [(px, dy, pz) for px, pz in pts], [tuple(range(len(pts)))], key)
        _solid(o, thick)
        o.location = SHIELD
        rot_obj(o, rz=SHIELD_TURN)
        return _attach(o)

    def make():
        top = h * 0.42
        pts = [(-w / 2, top), (-w / 2, top - h * 0.3), (0.0, top - h), (w / 2, top - h * 0.3),
               (w / 2, top), (0.0, top + 0.04)]
        flat(pts, main, 0.0, 0.03)
        flat([(px * 0.72, 0.02 + pz * 0.72) for px, pz in pts], dark, 0.02, 0.012)
        rot_obj(ellipsoid(SHIELD[0], SHIELD[1], SHIELD[2] + 0.05, 0.035, 0.05, 0.035, trim), rz=SHIELD_TURN)
    return lambda arm, body: on_bone(arm, "forearm.L", make)


# ---------------------------------------------------------------- the table
P = PAL
GEAR = {
    "hero_hammer": hammer,
    "hero_crossbow": crossbow,
    # what the smith wears where no item is equipped (Hero.MODEL_DEFAULT_GEAR)
    "hero_helm": open_helm(P["smith"], crest=True, cheeks=True, nasal=False),
    "hero_cuirass": smith_cuirass,
    "hero_gauntlets": gauntlets(P["smith"]),
    "hero_greaves": leggings(P["smith"], plates=True, pads=False),
    "hero_boots": boots((HERO_LEATHER_DK, HERO_LEATHER, HERO_LEATHER), cuff=False),
    # helmets
    "iron_helm": open_helm(P["iron"]),
    "reinforced_helm": open_helm(P["reinforced"], crest=True, cheeks=True),
    "steelwrought_helm": open_helm(P["steel"], crest=True, cheeks=True, nasal=False),
    "brutes_war_helm": closed_helm(P["brute"], horns=True),
    "sentinel_visor": closed_helm(P["sentinel"], crest=True),
    "ascendant_crown": crown(P["ascendant"]),
    "goblin_fang_circlet": crown(P["goblin"], fangs=True),
    "riftrunner_hood": hood(P["rift"]),
    # chest
    "leather_jerkin": coat(P["leather"], length=0.8, collar_on=False),
    "riftrunner_coat": coat(P["rift"], length=0.6),
    "reinforced_plate": cuirass(P["reinforced"]),
    "steelwrought_cuirass": cuirass(P["steel"], big=1.08),
    "brutes_bulwark_plate": cuirass(P["brute"], big=1.2, spikes=True),
    "warlords_battleplate": cuirass(P["warlord"], big=1.22, spikes=True),
    "ascendant_cuirass": cuirass(P["ascendant"], big=1.12),
    "troll_hide_mantle": mantle(P["troll"]),
    # gloves
    "leather_gloves": gauntlets(P["leather"], big=0.92, plate_on=False),
    "reinforced_gauntlets": gauntlets(P["reinforced"]),
    "steelwrought_gauntlets": gauntlets(P["steel"], big=1.05),
    "brute_gauntlets": gauntlets(P["brute"], big=1.2),
    "goblin_claw_gauntlets": gauntlets(P["goblin"], claws="#9aa0a4", plate_on=False),
    "lurker_claw_gauntlets": gauntlets(P["lurker"], claws="#6ab0b8"),
    "ascendant_grips": gauntlets(P["ascendant"], big=1.05),
    # legs
    "leather_leggings": leggings(P["leather"], knees=False),
    "goblin_raider_leggings": leggings(P["goblin"], tassets=True),
    "iron_greaves": leggings(P["iron"], plates=True),
    "steelwrought_legplates": leggings(P["steel"], plates=True),
    "brute_legguards": leggings(P["brute"], plates=True),
    "warlords_legguards": leggings(P["warlord"], plates=True),
    "ascendant_greaves": leggings(P["ascendant"], plates=True),
    # boots
    "traveler_boots": boots(P["leather"]),
    "reinforced_boots": boots(P["reinforced"], plates=True),
    "riftrunner_striders": boots(P["rift"]),
    "sentinels_striders": boots(P["sentinel"], plates=True),
    "steelwrought_sabatons": boots(P["steel"], plates=True),
    "trollhide_striders": boots(P["troll"], fur=True, cuff=False),
    "warlords_greaves": boots(P["warlord"], plates=True),
    "ascendant_treads": boots(P["ascendant"], plates=True),
    # weapons
    "iron_sword": sword(P["iron"], 0.66, 0.055),
    "steelwrought_longsword": sword(P["steel"], 0.82, 0.058, 0.11),
    "steel_greatsword": sword(("#c4c8cc", "#3a3a40", "#8a8d92"), 0.95, 0.085, 0.15),
    "warlords_greatblade": sword(P["warlord"], 0.95, 0.095, 0.15, core="#b0582c"),
    "ascendant_blade": sword(P["ascendant"], 0.85, 0.09, 0.13),
    "lurker_fang_blade": fang_blade(P["lurker"]),
    "sentinels_lance": lance(P["sentinel"]),
    # shields
    "wooden_buckler": round_shield(P["wood"], 0.17, face="#9a6a3a"),
    "iron_buckler": round_shield(P["iron"], 0.18, face="#6b4a2c"),
    "trollhide_buckler": round_shield(P["troll"], 0.19, face="#5a4c3e"),
    "sentinel_ward": round_shield(P["sentinel"], 0.21),
    "sentinels_aegis": kite_shield(P["sentinel"], 0.5, 0.34),
    "steelwrought_kite_shield": kite_shield(P["steel"]),
    "ascendant_aegis": round_shield(P["ascendant"], 0.26, face="#b89a52"),
}


# ---------------------------------------------------------------- build / export
def build_gear_base():
    """The hero to fit against (body, rig, its own props). Returns the rig."""
    arm, body = build_rigged("hero_warden")
    for o in _COLL.objects:
        o["gear_base"] = True   # survives between exec() namespaces
    return arm


def _gear_parts():
    use_collection(COLL)
    return [o for o in _COLL.objects if not o.get("gear_base")]


def clear_gear():
    for o in _gear_parts():
        bpy.data.objects.remove(o, do_unlink=True)


def make_gear(gid, art=True):
    """Builds one item on the base hero, paints it, exports armature + one
    skinned mesh, removes the item again. Returns the glb path."""
    import os
    os.makedirs(GEAR_RAW, exist_ok=True)
    clear_gear()
    arm = bpy.data.objects["rig"]
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
    arm.location = (0, 0, 0)
    bpy.context.view_layer.update()
    GEAR[gid](arm, bpy.data.objects["body"])
    parts = [o for o in _gear_parts() if o.type == "MESH"]
    bake_lit(gid, parts, detail=True)
    for o in parts:
        if o.data.users > 1:
            o.data = o.data.copy()
        if o.parent_type == "BONE":
            bone, mw = o.parent_bone, o.matrix_world.copy()
            o.parent_type = "OBJECT"
            o.parent = arm
            o.matrix_parent_inverse = arm.matrix_world.inverted()
            o.matrix_world = mw
            for g in list(o.vertex_groups):
                o.vertex_groups.remove(g)
            vg = o.vertex_groups.new(name=bone)
            vg.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
            o.modifiers.new("rig", "ARMATURE").object = arm
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    gear = bpy.context.view_layer.objects.active
    gear.name = "gear_" + gid
    arm.animation_data_clear()
    for o in bpy.context.selected_objects:
        o.select_set(False)
    gear.select_set(True)
    arm.select_set(True)
    path = GEAR_RAW + gid + ".glb"
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_animations=False,
                              export_skins=True, export_apply=False)
    if art:
        os.makedirs(GEAR_ART, exist_ok=True)
        shutil.copyfile(path, GEAR_ART + gid + ".glb")
    return path


def queue_gear(ids, delay=0.5):
    """Exports `ids` one per timer tick (an MCP call would time out on the
    whole list); progress and errors go to GEAR_LOG."""
    import os
    import traceback
    os.makedirs(GEAR_RAW, exist_ok=True)
    todo = list(ids)
    open(GEAR_LOG, "w").write("start %d\n" % len(todo))

    def tick():
        if not todo:
            open(GEAR_LOG, "a").write("done\n")
            return None
        gid = todo.pop(0)
        try:
            make_gear(gid)
            open(GEAR_LOG, "a").write("ok %s\n" % gid)
        except Exception:
            open(GEAR_LOG, "a").write("FAIL %s\n%s\n" % (gid, traceback.format_exc()))
        return delay
    bpy.app.timers.register(tick, first_interval=delay)
