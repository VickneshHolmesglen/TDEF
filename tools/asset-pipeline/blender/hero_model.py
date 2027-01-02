"""The hero (the Warden-Smith) as a rigged 3D model on a real human body.

Designed from design/art/characters/hero-visual-profile.md and the 2D sprite
(assets/art/characters/hero_warden_smith.png). The body comes from MakeHuman
(MPFB extension, see hero_kit.py), posed onto the joints below. This model is
the smith undressed for work: linen tunic, trousers, soft boots, belt. The
helm, leather cuirass, bracers, greaves and war hammer are gear_model.py's
default pieces (hero_helm, hero_cuirass...), so equipped items replace them.
No cape or loose cloth (idle rule). Painted with bake_lit like the
bestiary. Exported as assets/art/units3d/hero_warden.glb.

    exec(open(r"G:/TDef/tools/asset-pipeline/blender/hero_model.py").read())
    make_monster("hero_warden")

Conventions as in rigged_monster.py: metres, faces +X, Y is the left, Z up.
"""
exec(open(r"G:/TDef/tools/asset-pipeline/blender/bestiary.py").read())
import bmesh
exec(open(r"G:/TDef/tools/asset-pipeline/blender/hero_kit.py").read())

HERO_SKIN = stuff("#c99a72", "skin")          # weathered; lightest lit value nears Parchment Cream
HERO_LEATHER = stuff("#553a22", "leather")    # hardened leather, HSL 30 35 28
HERO_LEATHER_DK = stuff("#35261a", "leather")  # straps, boots, gloves
HERO_LINEN = stuff("#7a6b55", "cloth")        # tunic
HERO_CLOTH = stuff("#4b443e", "cloth")        # trousers
HERO_PLATE = stuff("#74726d", "metal")        # Fieldstone Grey
HERO_PLATE_DK = stuff("#4d4c4a", "metal")
HERO_CORD = stuff("#8a6c3a", "cloth")         # desaturated Sanctum Amber, HSL 38 40 38
HERO_BRASS = stuff("#80602f", "metal")
HERO_HAIR = stuff("#3a281b", "hair")
HERO_IRON = stuff("#504f4c", "metal")

# Left side; the body is posed onto these, gear_model.py builds around them.
HERO_JOINTS = dict(shoulder=(0.01, 0.205, 1.43), elbow=(-0.02, 0.285, 1.18), wrist=(0.045, 0.325, 0.935),
                   fist=(0.075, 0.335, 0.83), hip=(0.0, 0.11, 0.95), knee=(0.035, 0.145, 0.52),
                   ankle=(-0.01, 0.165, 0.085), toe=(0.17, 0.185, 0.03))
HERO_BONES = biped_bones((0.0, 0, 0.97), ((0.01, 0, 1.12), (0.0, 0, 1.29), (0.0, 0, 1.42)),
                         ((0.0, 0, 1.53), (0.03, 0, 1.79)),
                         *(HERO_JOINTS[k] for k in ("shoulder", "elbow", "wrist", "fist",
                                                    "hip", "knee", "ankle", "toe")))
# A working man in his forties, strong rather than huge.
HERO_MACRO = dict(gender=1.0, age=0.64, muscle=0.8, weight=0.52, proportions=0.85, height=0.55,
                  race=dict(asian=0.1, caucasian=0.75, african=0.15))
HERO_TARGETS = {"chin-width-incr": 0.5, "chin-prominent-incr": 0.4, "head-square": 0.35,
                "torso-vshape-incr": 0.35, "l-hand-scale-incr": 0.5, "r-hand-scale-incr": 0.5}
HAFT = (0.8, 0.0, -0.6)   # the way a held weapon points, through the right fist

ARM = ("upper_arm.", "forearm.")
LEG = ("thigh.", "shin.")
TRUNK = ("hips", "spine", "chest")


def arm_line(s, first="shoulder", last="wrist"):
    """Axis points of an arm (s = 1 left, -1 right) between two joints."""
    names = ("shoulder", "elbow", "wrist")
    return [(x, y * s, z) for x, y, z in (HERO_JOINTS[n] for n in names[names.index(first):names.index(last) + 1])]


def leg_line(s, first="hip", last="ankle"):
    names = ("hip", "knee", "ankle")
    return [(x, y * s, z) for x, y, z in (HERO_JOINTS[n] for n in names[names.index(first):names.index(last) + 1])]


def along(p, q, t):
    return tuple(Vector(p).lerp(Vector(q), t))


def side_bones(names, side):
    return tuple(n + side for n in names)


def yoke(body, arm, key, push, thick=0.006, low=1.33, reach=0.3, middle=1.4):
    """The shoulders of a garment, from the neck to the upper arms, cut from
    the skin so the shoulder joint stays covered when the arm swings."""
    return shell(body, arm, "yoke", lambda c, n: low < c.z < 1.52 and abs(c.y) < reach
                 and (c.z < 1.43 or math.hypot(c.x + 0.01, c.y) > 0.085) and not (c.z < middle and abs(c.y) < 0.12),
                 key, push=push, thick=thick)


def shoe(body, arm, side, key, sole, out=0.008, top=0.13, front=None):
    """A boot foot: the foot's own shape without the toes, on a flat sole.
    front: keep only what lies ahead of that x (toe caps, no sole)."""
    s = 1 if side == "L" else -1
    _, co, faces, _ = _region(body, ("foot." + side, "shin." + side))
    pts = [co[i] for i in {i for f in faces for i in f} if co[i].z < top
           and (front is None or co[i].x > front)]
    mid = sum((Vector(p) for p in pts), Vector()) / len(pts)
    bm = bmesh.new()
    for p in pts:
        d = Vector((p.x - mid.x, p.y - mid.y, 0))
        bm.verts.new(p + d.normalized() * out + Vector((0, 0, out if p.z > 0.03 else 0)))
    hull = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    me = bpy.data.meshes.new("shoe")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("shoe", me)
    _COLL.objects.link(o)
    me.materials.append(mat(key))
    rm = o.modifiers.new("v", "REMESH")
    rm.mode, rm.voxel_size, rm.use_smooth_shade = "VOXEL", 0.011, True
    sm = o.modifiers.new("s", "SMOOTH")
    sm.factor, sm.iterations = 0.5, 4
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        bpy.ops.object.modifier_apply(modifier="v")
        bpy.ops.object.modifier_apply(modifier="s")
    bind(o, arm, "foot." + side)
    if sole is None:
        return o
    # sole: the outline pressed flat
    low = [(v.co.x, v.co.y) for v in o.data.vertices if v.co.z < 0.06]
    c = (sum(x for x, _ in low) / len(low), sum(y for _, y in low) / len(low))
    rim = []
    for k in range(26):
        a = math.tau * k / 26
        d = (math.cos(a), math.sin(a))
        r = max((x - c[0]) * d[0] + (y - c[1]) * d[1] for x, y in low
                if abs((x - c[0]) * d[1] - (y - c[1]) * d[0]) < 0.02)
        rim.append((c[0] + d[0] * (r + 0.006), c[1] + d[1] * (r + 0.006)))
    n = len(rim)
    so = _attach(_obj("sole", [(x, y, 0.0) for x, y in rim] + [(x, y, 0.022) for x, y in rim],
                      [tuple(range(n))[::-1], tuple(range(n, 2 * n))]
                      + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], sole))
    bind(so, arm, "foot." + side)
    return o


def hero_body(spec):
    return human_body(HERO_MACRO, HERO_TARGETS, HERO_JOINTS, HERO_SKIN, grip=HAFT)


def hero_dress(body, arm):
    # the face: eyes, brows, hair, a short beard
    eyes, scalp, lips, ears = (marked(body, "_" + n) for n in ("eyes", "scalp", "lips", "ears"))
    me = body.data
    for key in (stuff("#e9e0cf", "skin"), "#3a2817", stuff("#b07f62", "skin"), HERO_CLOTH):
        me.materials.append(mat(key))
    eye_c = {s: np.mean([me.vertices[i].co for i in eyes if me.vertices[i].co.y * s > 0], 0) for s in (1, -1)}
    lip_c = np.mean([me.vertices[i].co for i in lips], 0)
    for p in me.polygons:
        if all(i in eyes for i in p.vertices):
            c = eye_c[1 if p.center.y > 0 else -1]
            d = math.hypot(p.center.y - c[1], p.center.z - c[2])
            p.material_index = 2 if d < 0.0092 and p.center.x > c[0] else 1
        elif all(i in lips for i in p.vertices):
            p.material_index = 3
        elif p.center.z < 1.0 and abs(p.center.y) < 0.27:
            p.material_index = 4
    hair = {tuple(round(x, 5) for x in p.center) for p in me.polygons if all(i in scalp for i in p.vertices)}
    shell(body, arm, "hair", lambda c, n: tuple(round(x, 5) for x in c) in hair, HERO_HAIR, push=0.004, thick=0.006)
    ear_x = np.mean([me.vertices[i].co.x for i in ears])
    chin = min(me.vertices[i].co.z for i in range(len(me.vertices))
               if me.vertices[i].co.x > lip_c[0] - 0.03 and me.vertices[i].co.z > 1.5)

    def beard(i, co):
        if i in lips or i in eyes or i in ears or co.z < chin - 0.012 or co.x < ear_x + 0.006:
            return False
        cheek = lip_c[2] - 0.006 + 0.5 * max(0.0, abs(co.y) - 0.022)       # climbs to the sideburns
        return co.z < cheek or (abs(co.y) < 0.034 and co.z < lip_c[2] + 0.017)
    face = {tuple(round(x, 5) for x in p.center) for p in me.polygons
            if all(beard(i, me.vertices[i].co) for i in p.vertices)}
    shell(body, arm, "beard", lambda c, n: tuple(round(x, 5) for x in c) in face, HERO_HAIR, push=0.002, thick=0.007)
    for s in (1, -1):
        c = eye_c[s]
        pts = [surface(body, ("head",), (c[0] - 0.06, c[1] + s * dy, c[2] + dz), (1, 0, 0), 0.001)
               for dy, dz in ((-0.017, 0.016), (-0.004, 0.02), (0.01, 0.02), (0.022, 0.013))]
        bind(cord(pts, 0.0045, HERO_HAIR, flat=0.7), arm, "head")
    # clothes
    wrap(body, arm, "tunic", [(0.0, 0, 0.93), (0.0, 0, 1.39)], TRUNK, HERO_LINEN, clear=0.007, thick=0.006,
         res=(16, 40), rmax=0.26)
    yoke(body, arm, HERO_LINEN, 0.007, thick=0.005, middle=1.36)
    wrap(body, arm, "hem", [(0.0, 0, 0.95), (0.0, 0, 0.76)], ("hips", "thigh.L", "thigh.R"), HERO_LINEN,
         clear=lambda t, a: 0.016 + 0.01 * t, thick=0.005, res=(7, 40), rmax=0.26, blur=14,
         shape=lambda t, a: 0.006 * t * math.sin(a * 9))
    for s in (1, -1):
        side = "L" if s > 0 else "R"
        wrap(body, arm, "sleeve", arm_line(s), side_bones(ARM, side), HERO_LINEN, res=(16, 18), rmax=0.11,
             clear=lambda t, a: 0.006 + 0.007 * math.sin(math.pi * min(t, 1.0)), thick=0.005,
             shape=lambda t, a: 0.0025 * math.sin(t * 46 + 2 * math.sin(a)))
        wrap(body, arm, "trouser", leg_line(s), side_bones(LEG, side), HERO_CLOTH, res=(18, 20), rmax=0.15,
             clear=0.01, thick=0.005, shape=lambda t, a: 0.003 * math.sin(t * 38 + 2 * math.sin(a + 1)))
        boot = [along(HERO_JOINTS["knee"], HERO_JOINTS["ankle"], t) for t in (0.42, 1.0)]
        wrap(body, arm, "boot", [(x, y * s, z) for x, y, z in boot], ("shin." + side,), HERO_LEATHER_DK, res=(8, 18),
             rmax=0.12, clear=lambda t, a: 0.016 - 0.006 * t, thick=0.005, rim=HERO_LEATHER, rim_r=0.005)
        shoe(body, arm, side, HERO_LEATHER_DK, stuff("#2a1f16", "leather"))


def hero_props(arm):
    body = bpy.data.objects["body"]
    belt(body, arm, 0.985, HERO_LEATHER_DK, HERO_BRASS)


def belt(body, arm, z, key, metal, clear=0.022, wide=0.045):
    """A strap round the waist at height z with a square buckle in front."""
    wrap(body, arm, "belt", [(0.0, 0, z - wide / 2), (0.0, 0, z + wide / 2)], TRUNK, key, clear=clear, thick=0.008,
         res=(2, 40), rmax=0.26, blur=10, rigid="hips")
    p = surface(body, TRUNK, (0, 0, z), (1, 0, 0), clear + 0.012)
    h = wide * 0.72
    for o in [cord([p + Vector((0, y, dz)) for y, dz in ((-h, -h), (h, -h), (h, h), (-h, h))], 0.006, metal,
                   closed=True, n=6),
              cord([p + Vector((0.002, -h, 0)), p + Vector((0.006, h * 0.9, 0))], 0.004, metal)]:
        bind(o, arm, "hips")


def hero_trim(body):
    """Drops the skin that the clothes hide for good."""
    gn = {g.index: g.name for g in body.vertex_groups if not g.name.startswith("_")}
    bare = {"head", "hand.L", "hand.R"}
    shown = set()
    for v in body.data.vertices:
        w = {gn[e.group]: e.weight for e in v.groups if e.group in gn}
        if (w and max(w, key=w.get) in bare) or v.co.z > 1.44 or (v.co.z < 1.0 and abs(v.co.y) > 0.28):
            shown.add(v.index)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not any(v.index in shown for v in f.verts)], context="FACES")
    bm.to_mesh(body.data)
    bm.free()


def hero_hammer(arm):
    """The smith's war hammer in the right fist: cord-wrapped haft, iron
    head, a spike. Shown when nothing is equipped in the main hand."""
    d, g = Vector(HAFT).normalized(), Vector((0.075, -0.335, 0.86))
    up = Vector((d.z * -1, 0, d.x))          # across the haft, upward
    wood = stuff("#6b4a2c", "leather")
    at = lambda t: tuple(g + d * t)

    def slab(t, size, key):
        """A bevelled block on the haft: size along the haft, across Y, along `up`."""
        a, b, c = (x / 2 for x in size)
        return plate([(-b, -c), (b, -c), (b, c), (-b, c)], g + d * (t - a), d, key, thick=2 * a, up=up, bevel=0.008)

    on_bone(arm, "hand.R", lambda: (
        limb(at(-0.2), at(0.52), 0.015, 0.015, wood),
        cord([g + d * (-0.17 + 0.0052 * k) + up * (0.0165 * math.cos(k * 1.57))
              + Vector((0, 0.0165 * math.sin(k * 1.57), 0)) for k in range(50)], 0.0042, HERO_CORD, n=5),
        slab(-0.215, (0.03, 0.045, 0.045), HERO_IRON),
        slab(0.47, (0.1, 0.1, 0.2), HERO_IRON),
        *[slab(0.47, (0.116, 0.116, 0.02), HERO_PLATE) for _ in (0,)],
        *[plate([(-0.046, -0.046), (0.046, -0.046), (0.046, 0.046), (-0.046, 0.046)], g + d * 0.47 + up * (k * 0.1),
                up * k, HERO_PLATE, thick=0.028, up=d, bevel=0.007) for k in (1, -1)],
        slab(0.535, (0.03, 0.05, 0.05), HERO_PLATE)))


SPECS["hero_warden"] = dict(body=hero_body, bones=HERO_BONES, skin=HERO_SKIN, sculpt=no_sculpt, trim=hero_trim,
                            dress=hero_dress, props=hero_props, size=2.3, target=(0.02, 0, 0.9), lit=True,
                            lit_size=1024, lit_detail=True)


def hero_pose(phase):
    """Measured, weight-forward walk; the hammer arm swings less."""
    if phase is None:
        return {"spine": 0.04, "head": -0.04, "thigh.L": -0.05, "thigh.R": 0.05,
                "upper_arm.L": 0.05, "forearm.L": 0.2, "upper_arm.R": 0.05, "forearm.R": 0.3}
    p = biped_pose(phase, stride=0.5, knee=0.9, arm=0.45, sway=0.035)
    p["upper_arm.R"] *= 0.4
    p["forearm.R"] = 0.3
    p["spine"] += 0.05
    return p


def hero_bob(arm, phase):
    arm.location.z = 0.022 * abs(math.cos(phase)) if phase is not None else 0.0


POSES["hero_warden"] = hero_pose
BOBS["hero_warden"] = hero_bob
