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
# (main, dark, trim) per item family, read off the worn overlays.
PAL = {
    "iron":        ("#8a8d92", "#4c4f55", "#6b4a2c"),
    "reinforced":  ("#8e9096", "#5a4632", "#b08a4a"),
    "steel":       ("#7f9cc4", "#3c4a66", "#c9d6e6"),
    "brute":       ("#8c857c", "#55504a", "#7a6a58"),
    "warlord":     ("#6e6a68", "#3a3434", "#b0582c"),
    "ascendant":   ("#d8c27a", "#8a7440", "#f3e6b0"),
    "sentinel":    ("#8f9198", "#3e4048", "#d8902e"),
    "leather":     ("#c8782a", "#7a4a1e", "#4a3424"),
    "goblin":      ("#c66a1e", "#5a3a22", "#9aa0a4"),
    "rift":        ("#7a5cc4", "#3c2a70", "#c9b0f2"),
    "troll":       ("#8a7a66", "#5a4c3e", "#b4a68e"),
    "lurker":      ("#c4561e", "#6a2e18", "#6ab0b8"),
    "wood":        ("#9a6a3a", "#5a3a1e", "#e0641a"),
}
BONE_WHITE = "#e6dcc4"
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


def dome(c, r, key, keep, thick=0.014):
    """Ellipsoid shell trimmed by keep(world point): helms, hoods."""
    o = ellipsoid(c[0], c[1], c[2], r[0], r[1], r[2], key, seg=24, rings=16)
    keep_verts(o, keep)
    return _solid(o, thick)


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


def sides(make):
    """make(s, side) for s = +1 (left, .L) and -1 (right, .R)."""
    for s in (1, -1):
        make(s, "L" if s > 0 else "R")


def torso(c, n):
    return abs(c.y) < 0.225


def no_crotch(c):
    return not (c.z < 0.95 and abs(c.y) < 0.035)


# ---------------------------------------------------------------- helmets
HEAD_C = (0.0, 0, 1.665)


def open_helm(p, crest=False, cheeks=False, nasal=True, horns=False):
    main, dark, trim = p

    def make():
        dome(HEAD_C, (0.152, 0.135, 0.165), main,
             lambda q: q.z > 1.585 and not (q.x > 0.035 and q.z < 1.7))
        ring((-0.002, 0, 1.69), (0.15, 0.134), 0.012, trim)
        if nasal:
            box(0.15, 0, 1.6, 0.018, 0.026, 0.1, dark)
        if crest:
            box(-0.01, 0, 1.79, 0.24, 0.024, 0.06, trim)
        if cheeks:
            for s in (1, -1):
                rot_obj(ellipsoid(0.085, s * 0.118, 1.6, 0.045, 0.014, 0.075, main), rz=s * 0.5)
        if horns:
            for s in (1, -1):
                cone_at((0.0, s * 0.13, 1.74), 0.035, 0.14, BONE_WHITE, axis=(0.15, s * 0.8, 0.6), n=8)
    return lambda arm, body: on_bone(arm, "head", make)


def closed_helm(p, crest=False, horns=False):
    main, dark, trim = p

    def make():
        dome((0.01, 0, 1.655), (0.168, 0.14, 0.175), main, lambda q: q.z > 1.53)
        ring((0.008, 0, 1.56), (0.162, 0.135), 0.013, dark)
        box(0.172, 0, 1.628, 0.02, 0.16, 0.024, VISOR_DARK)       # eye slit
        box(0.168, 0, 1.655, 0.03, 0.17, 0.012, trim)            # brow band
        if crest:
            box(0.0, 0, 1.805, 0.25, 0.026, 0.065, trim)
        if horns:
            for s in (1, -1):
                cone_at((0.0, s * 0.13, 1.72), 0.04, 0.17, BONE_WHITE, axis=(0.25, s * 0.75, 0.6), n=8)
    return lambda arm, body: on_bone(arm, "head", make)


def crown(p, fangs=False):
    main, dark, trim = p

    def make():
        ring((-0.012, 0, 1.705), (0.124, 0.112), 0.016, main if not fangs else dark)
        n = 7 if not fangs else 6
        for i in range(n):
            a = math.tau * (i + 0.5) / n
            x, y = -0.012 + 0.124 * math.cos(a), 0.112 * math.sin(a)
            if fangs:
                cone_at((x, y, 1.712), 0.014, 0.065, BONE_WHITE, axis=(math.cos(a) * 0.3, math.sin(a) * 0.3, 1), n=6)
            else:
                cone_at((x, y, 1.712), 0.022, 0.06, main, axis=(math.cos(a) * 0.15, math.sin(a) * 0.15, 1), n=4)
        if not fangs:
            ellipsoid(0.11, 0, 1.712, 0.012, 0.022, 0.022, trim)   # brow gem
    return lambda arm, body: on_bone(arm, "head", make)


def hood(p):
    main, dark, trim = p

    def make():
        dome((-0.015, 0, 1.672), (0.14, 0.126, 0.15), main,
             lambda q: not (q.x > 0.04 and 1.5 < q.z < 1.72))
    on_hood = lambda arm, body: (on_bone(arm, "head", make),
                                 on_bone(arm, "chest", lambda: ellipsoid(-0.03, 0, 1.49, 0.15, 0.19, 0.07, main)))
    return on_hood


# ---------------------------------------------------------------- chest
def pauldrons(arm, main, trim, big=1.0, spikes=False):
    for s in (1, -1):
        side = "L" if s > 0 else "R"
        on_bone(arm, "upper_arm." + side, lambda s=s: (
            rot_obj(ellipsoid(0.0, s * 0.255, 1.46, 0.14 * big, 0.125 * big, 0.085 * big, main), rx=s * 0.45),
            rot_obj(ellipsoid(0.0, s * 0.3, 1.38, 0.115 * big, 0.085 * big, 0.055 * big, trim), rx=s * 0.75),
            spikes and cone_at((0.0, s * (0.27 + 0.06 * big), 1.52), 0.03, 0.1 * big, BONE_WHITE,
                               axis=(0, s * 0.5, 1), n=6)))


def cuirass(p, big=1.0, spikes=False, skirt=True):
    main, dark, trim = p

    def build(arm, body):
        shell(body, arm, "g_cuirass", lambda c, n: 0.97 < c.z < 1.45 and torso(c, n), main,
              push=0.045, thick=0.02)
        shell(body, arm, "g_rim", lambda c, n: 0.94 < c.z < 0.99 and torso(c, n), trim,
              push=0.062, thick=0.016)
        if skirt:
            shell(body, arm, "g_faulds", lambda c, n: 0.8 < c.z < 0.95 and abs(c.y) < 0.235 and no_crotch(c),
                  dark, push=0.05, thick=0.014)
        pauldrons(arm, main, trim, big, spikes)
    return build


def coat(p, length=0.62, collar=True):
    main, dark, trim = p

    def build(arm, body):
        shell(body, arm, "g_coat", lambda c, n: length < c.z < 1.46 and abs(c.y) < 0.235 and no_crotch(c),
              main, push=0.044, thick=0.018)
        shell(body, arm, "g_sleeves", lambda c, n: 1.08 < c.z < 1.46 and abs(c.y) >= 0.2, main,
              push=0.03, thick=0.014)
        shell(body, arm, "g_belt", lambda c, n: 0.95 < c.z < 1.01 and abs(c.y) < 0.235, dark,
              push=0.064, thick=0.016)
        if collar:
            on_bone(arm, "chest", lambda: ellipsoid(-0.01, 0, 1.47, 0.15, 0.19, 0.06, trim))
    return build


def mantle(p):
    main, dark, trim = p

    def build(arm, body):
        shell(body, arm, "g_hide", lambda c, n: 0.9 < c.z < 1.45 and torso(c, n), dark,
              push=0.044, thick=0.018)

        def fur():
            for i in range(14):
                a = math.tau * i / 14
                x, y = -0.01 + 0.15 * math.cos(a), 0.215 * math.sin(a)
                ellipsoid(x, y, 1.45 + 0.02 * math.sin(3 * a), 0.07, 0.07, 0.06,
                          main if i % 2 else trim)
        on_bone(arm, "chest", fur)
        pauldrons(arm, main, trim, 1.05)
    return build


# ---------------------------------------------------------------- gloves
def gauntlets(p, big=1.0, claws=None, plate=True):
    main, dark, trim = p

    def build(arm, body):
        def make(s, side):
            on_bone(arm, "forearm." + side, lambda: (
                limb((0.0, s * 0.302, 1.07), (0.036, s * 0.318, 0.95), 0.064 * big, 0.058 * big, main),
                ring((0.0, s * 0.302, 1.07), 0.064 * big, 0.01, trim, axis="x")))
            on_bone(arm, "hand." + side, lambda: (
                ellipsoid(0.072, s * 0.332, 0.87, 0.06 * big, 0.05 * big, 0.064 * big, main if plate else dark),
                plate and box(0.105, s * 0.332, 0.86, 0.03, 0.09 * big, 0.04, trim)))
            if claws:
                on_bone(arm, "hand." + side, lambda: [
                    cone_at((0.11, s * 0.332 + k * 0.022, 0.84), 0.012, 0.09, claws, axis=(0.7, 0, -0.7), n=6)
                    for k in (-1, 0, 1)])
        sides(make)
    return build


# ---------------------------------------------------------------- legs
def leggings(p, plates=False, knees=True, tassets=False):
    main, dark, trim = p

    def build(arm, body):
        shell(body, arm, "g_legs", lambda c, n: 0.3 < c.z < 0.76, main if not plates else dark,
              push=0.02, thick=0.014)

        def make(s, side):
            if knees:
                on_bone(arm, "shin." + side, lambda: ellipsoid(0.08, s * 0.14, 0.5, 0.058, 0.06, 0.052,
                                                               main if plates else trim))
            if plates:
                on_bone(arm, "shin." + side, lambda: limb((0.08, s * 0.145, 0.44), (0.06, s * 0.155, 0.22),
                                                          0.05, 0.043, main))
            if tassets or plates:
                on_bone(arm, "thigh." + side, lambda: ellipsoid(0.1, s * 0.12, 0.8, 0.03, 0.09, 0.11, main))
        sides(make)
    return build


def boots(p, plates=False, fur=False, cuff=True):
    main, dark, trim = p

    def build(arm, body):
        shell(body, arm, "g_boots", lambda c, n: c.z < 0.34, main, push=0.022, thick=0.016)

        def make(s, side):
            if cuff:
                on_bone(arm, "shin." + side, lambda: ring((-0.018, s * 0.159, 0.33), 0.066, 0.016,
                                                          trim if not fur else main, axis="z"))
            if fur:
                on_bone(arm, "shin." + side, lambda: [
                    ellipsoid(-0.018 + 0.06 * math.cos(a), s * 0.159 + 0.06 * math.sin(a), 0.34,
                              0.04, 0.04, 0.045, trim if i % 2 else main)
                    for i, a in enumerate(math.tau * k / 8 for k in range(8))])
            if plates:
                on_bone(arm, "foot." + side, lambda: ellipsoid(0.1, s * 0.172, 0.06, 0.08, 0.05, 0.035, trim))
                on_bone(arm, "shin." + side, lambda: limb((0.05, s * 0.155, 0.31), (0.06, s * 0.165, 0.12),
                                                          0.045, 0.04, trim))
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
    "leather_jerkin": coat(P["leather"], length=0.8, collar=False),
    "riftrunner_coat": coat(P["rift"], length=0.6),
    "reinforced_plate": cuirass(P["reinforced"]),
    "steelwrought_cuirass": cuirass(P["steel"], big=1.08),
    "brutes_bulwark_plate": cuirass(P["brute"], big=1.2, spikes=True),
    "warlords_battleplate": cuirass(P["warlord"], big=1.22, spikes=True),
    "ascendant_cuirass": cuirass(P["ascendant"], big=1.12),
    "troll_hide_mantle": mantle(P["troll"]),
    # gloves
    "leather_gloves": gauntlets(P["leather"], big=0.92, plate=False),
    "reinforced_gauntlets": gauntlets(P["reinforced"]),
    "steelwrought_gauntlets": gauntlets(P["steel"], big=1.05),
    "brute_gauntlets": gauntlets(P["brute"], big=1.2),
    "goblin_claw_gauntlets": gauntlets(P["goblin"], claws="#9aa0a4", plate=False),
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
    bake_lit(gid, parts)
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
