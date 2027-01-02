"""The rest of the monster roster as rigged 3D models (ADR-0045 creatures).

Built on rigged_monster.py: exact primitives fused into one body
(union_body), an armature with heat weights, rigid props on bones, a walk
keyed from a pose function. These creatures have no reference turnaround,
so they are designed here from their role and the old 2D art's palette, and
painted with bake_lit (ref_paint.py): flat colours under banded painted
light, baked into one texture with an unlit material, like the goblin's
reference paint. The goblin variants reuse the runner's body and paint.

    exec(open(r"G:/TDef/tools/asset-pipeline/blender/bestiary.py").read())
    make_monster("rift_hound")      # build, paint, sprite frames, glb, copy to assets/art/units3d

Conventions as in rigged_monster.py: metres, the creature faces +X, Y is its
left, Z up; ".L" parts and bones are mirrored to ".R".
"""
import shutil

exec(open(r"G:/TDef/tools/asset-pipeline/blender/rigged_monster.py").read())

ART = r"G:/TDef/assets/art/units3d/"


def mirror_bones(bones):
    """Adds the .R twin (y negated) of every .L bone; parents follow."""
    out = list(bones)
    for name, parent, h, t in bones:
        if name.endswith(".L"):
            flip = lambda v: (v[0], -v[1], v[2])
            p = parent[:-2] + ".R" if parent and parent.endswith(".L") else parent
            out.append((name[:-2] + ".R", p, flip(h), flip(t)))
    return out


def paint_faces(body, pred, key):
    """Gives the body's faces where pred(centre, normal) holds the colour `key`
    (a second material slot): bellies, stripes, plates without new geometry."""
    me = body.data
    me.materials.append(mat(key))
    slot = len(me.materials) - 1
    for p in me.polygons:
        if pred(p.center, p.normal):
            p.material_index = slot


def no_sculpt(o):
    pass


def no_dress(body, arm):
    pass


def make_monster(mid, art=True):
    """Build, paint, render the sprite frames, export the glb and copy it to
    the game's model folder. Returns the glb path."""
    spec = SPECS[mid]
    _, body = build_rigged(mid)
    if spec.get("trim"):
        spec["trim"](body)
    if "paint" in spec:
        paint_rigged(mid)
        if spec.get("post_paint"):
            spec["post_paint"]()
    if spec.get("lit"):
        coll = bpy.data.collections[COLL]
        parts = [o for o in coll.objects if o.type == "MESH"
                 and not o.data.materials[0].name.endswith("_paint")
                 and not spec.get("lit_skip", lambda o: False)(o)]
        bake_lit(mid, parts, size=spec.get("lit_size", 1024), detail=spec.get("lit_detail", False))
    render_rigged(mid)
    path = export_rigged(mid)
    if art:
        shutil.copyfile(path, ART + mid + ".glb")
    return path


# ---------------------------------------------------------------- rift hound
# A lean, fast rift-touched hound (tier 0): long low body, head carried
# forward, a ridge of glowing rift crystals down the spine, whip tail.
# Palette from the old sprite: crimson hide, pale belly; violet rift glow.
HOUND_HIDE = "#8e2f2f"
HOUND_BELLY = "#c97a5e"
HOUND_DARK = "#4a1a1e"
RIFT_GLOW = "#b070ff"

HOUND_PARTS = [
    ("ell", (0.2, 0, 0.48), (0.22, 0.15, 0.17)),          # deep chest
    ("ell", (-0.08, 0, 0.5), (0.18, 0.1, 0.11)),          # tucked waist
    ("ell", (-0.3, 0, 0.51), (0.14, 0.11, 0.12)),         # haunch
    ("cap", (0.3, 0, 0.56), (0.45, 0, 0.64), 0.09, 0.07),  # neck, carried forward
    ("ell", (0.52, 0, 0.64), (0.12, 0.095, 0.09)),        # skull
    ("cap", (0.56, 0, 0.62), (0.76, 0, 0.58), 0.065, 0.038),  # long snout
    ("ell", (0.6, 0, 0.56), (0.09, 0.05, 0.03)),          # jaw
    # front legs: straight, paws under the chest
    ("ell", (0.24, 0.1, 0.45), (0.08, 0.05, 0.08)),       # shoulder
    ("cap", (0.24, 0.1, 0.44), (0.26, 0.1, 0.24), 0.068, 0.045),
    ("cap", (0.26, 0.1, 0.24), (0.24, 0.1, 0.05), 0.042, 0.034),
    ("ell", (0.28, 0.1, 0.03), (0.055, 0.035, 0.03)),
    # hind legs: muscled thigh, backward hock
    ("cap", (-0.3, 0.1, 0.48), (-0.2, 0.11, 0.28), 0.09, 0.05),
    ("cap", (-0.2, 0.11, 0.28), (-0.33, 0.11, 0.13), 0.046, 0.036),
    ("cap", (-0.33, 0.11, 0.13), (-0.29, 0.11, 0.04), 0.036, 0.032),
    ("ell", (-0.25, 0.11, 0.03), (0.055, 0.035, 0.03)),
    ("cap", (-0.42, 0, 0.55), (-0.68, 0, 0.64), 0.045, 0.016),  # whip tail
    ("ell", (0.05, 0, 0.6), (0.2, 0.1, 0.06)),            # back ridge under the crystals
]
HOUND_BONES = mirror_bones([
    ("hips", None, (-0.3, 0, 0.51), (-0.05, 0, 0.5)),
    ("spine", "hips", (-0.05, 0, 0.5), (0.22, 0, 0.52)),
    ("neck", "spine", (0.22, 0, 0.52), (0.45, 0, 0.63)),
    ("head", "neck", (0.45, 0, 0.63), (0.74, 0, 0.58)),
    ("tail", "hips", (-0.42, 0, 0.55), (-0.68, 0, 0.64)),
    ("upper_front.L", "spine", (0.24, 0.1, 0.45), (0.26, 0.1, 0.24)),
    ("lower_front.L", "upper_front.L", (0.26, 0.1, 0.24), (0.24, 0.1, 0.05)),
    ("paw_front.L", "lower_front.L", (0.24, 0.1, 0.05), (0.32, 0.1, 0.02)),
    ("thigh.L", "hips", (-0.3, 0.1, 0.48), (-0.2, 0.11, 0.28)),
    ("hock.L", "thigh.L", (-0.2, 0.11, 0.28), (-0.33, 0.11, 0.13)),
    ("paw_hind.L", "hock.L", (-0.33, 0.11, 0.13), (-0.22, 0.11, 0.02)),
])


def hound_dress(body, arm):
    paint_faces(body, lambda c, n: n.z < -0.45 and c.z > 0.2, HOUND_BELLY)   # pale underside
    paint_faces(body, lambda c, n: n.z > 0.55 and c.z > 0.5, "#6a2024")     # dark saddle
    paint_faces(body, lambda c, n: c.z < 0.08, HOUND_DARK)                   # dark paws


def hound_props(arm):
    body = bpy.data.objects["body"]
    for s in (-1, 1):
        # swept-back ears
        on_bone(arm, "head", lambda s=s: cone_at((0.47, s * 0.06, 0.7), 0.035, 0.13, HOUND_DARK,
                                                 axis=(-0.8, s * 0.35, 0.5), n=6))
        # glowing slit eyes
        p, _ = _ray_out(body, (1.0, s * 0.05, 0.655), (0.5, s * 0.05, 0.655))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.018, 0.012, 0.01, "#ffd060", glow=True))
        # fangs
        on_bone(arm, "head", lambda s=s: cone_at((0.7, s * 0.025, 0.565), 0.008, 0.03, "#efe6d0",
                                                 axis=(0.1, 0, -1), n=5))
        # claws
        for bone, x in (("paw_front", 0.33), ("paw_hind", -0.2)):
            for dy in (-0.02, 0.0, 0.02):
                on_bone(arm, "%s.%s" % (bone, "L" if s > 0 else "R"),
                        lambda x=x, dy=dy, s=s: cone_at((x, s * 0.1 + dy + (0.01 if bone == "paw_hind" else 0), 0.02),
                                                        0.008, 0.03, "#2a1418", axis=(1, 0, -0.4), n=5))
    # rift crystals down the spine, tallest over the shoulders
    for i, (x, h) in enumerate(((0.3, 0.1), (0.2, 0.13), (0.1, 0.11), (0.0, 0.09), (-0.1, 0.08), (-0.2, 0.07),
                                 (-0.3, 0.06))):
        p, _ = _ray_out(body, (x, 0, 1.0), (x, 0, 0.3))
        bone = "spine" if x > -0.05 else "hips"
        on_bone(arm, bone, lambda p=p, h=h, i=i: cone_at((p.x, 0.0, p.z - 0.01), 0.03, h, RIFT_GLOW,
                                                         axis=(-0.35, 0.15 * (1 if i % 2 else -1), 1), n=5, glow=True))
    for x in (-0.5, -0.6):  # tail tip crystals
        on_bone(arm, "tail", lambda x=x: cone_at((x, 0.0, 0.6 + (x + 0.5) * -0.3), 0.018, 0.05, RIFT_GLOW,
                                                 axis=(-0.3, 0, 1), n=5, glow=True))


def hound_pose(phase):
    """A loping trot: diagonal pairs (front left with hind right)."""
    if phase is None:
        return {"neck": -0.05, "tail": 0.1}
    s, c = math.sin(phase), math.cos(phase)
    return {
        "spine": 0.05 * c, "neck": -0.06 * c, "head": 0.05 * c, "tail": 0.25 * s,
        "upper_front.L": 0.55 * s, "lower_front.L": -0.6 * max(0.0, -c), "paw_front.L": 0.3 * s,
        "upper_front.R": -0.55 * s, "lower_front.R": -0.6 * max(0.0, c), "paw_front.R": -0.3 * s,
        "thigh.R": 0.55 * s, "hock.R": 0.5 * max(0.0, -c), "paw_hind.R": -0.2 * s,
        "thigh.L": -0.55 * s, "hock.L": 0.5 * max(0.0, c), "paw_hind.L": 0.2 * s,
    }


SPECS["rift_hound"] = dict(parts=HOUND_PARTS, bones=HOUND_BONES, skin=HOUND_HIDE, sculpt=no_sculpt,
                           dress=hound_dress, props=hound_props, size=1.7, target=(0.0, 0.0, 0.38),
                           lit=True)
POSES["rift_hound"] = hound_pose


# ---------------------------------------------------------------- shared gaits
def biped_pose(phase, stride=0.6, knee=1.0, arm=0.6, sway=0.04, idle=None):
    """Walk for the rigged_monster biped bone names (thigh/shin/foot,
    upper_arm/forearm, spine, head). phase None = idle (optional overrides)."""
    if phase is None:
        return dict(idle or {})
    s, c = math.sin(phase), math.cos(phase)
    return {
        "spine": sway * c, "head": -sway * c,
        "thigh.R": stride * s, "thigh.L": -stride * s,
        "shin.R": -(0.15 + knee * max(0.0, c)), "shin.L": -(0.15 + knee * max(0.0, -c)),
        "foot.R": 0.3 * stride * s, "foot.L": -0.3 * stride * s,
        "upper_arm.R": -arm * s, "upper_arm.L": arm * s,
        "forearm.R": 0.25 + 0.2 * s, "forearm.L": 0.25 - 0.2 * s,
    }


def heavy_bob(arm, phase):
    arm.location.z = 0.02 * abs(math.cos(phase)) if phase is not None else 0.0


def biped_bones(pelvis, chest, neck_head, shoulder, elbow, wrist, fist, hip, knee, ankle, toe):
    """Biped armature from joint positions (.L sides given, y > 0)."""
    return mirror_bones([
        ("hips", None, pelvis, chest[0]),
        ("spine", "hips", chest[0], chest[1]),
        ("chest", "spine", chest[1], chest[2]),
        ("head", "chest", neck_head[0], neck_head[1]),
        ("upper_arm.L", "chest", shoulder, elbow),
        ("forearm.L", "upper_arm.L", elbow, wrist),
        ("hand.L", "forearm.L", wrist, fist),
        ("thigh.L", "hips", hip, knee),
        ("shin.L", "thigh.L", knee, ankle),
        ("foot.L", "shin.L", ankle, toe),
    ])


# ---------------------------------------------------------------- armored brute
# Squat, wide brute (~1.05 m) in rusted iron plates: tiny head sunk forward
# between the shoulders, huge forearms and fists, short legs. Old sprite:
# earthy brown body, rust-orange cracks.
BRUTE_SKIN = "#7a6650"
BRUTE_IRON = "#5c5a5e"
BRUTE_RUST = "#9a5a30"
BRUTE_PARTS = [
    ("ell", (0.0, 0, 0.45), (0.18, 0.22, 0.14)),
    ("ell", (0.05, 0, 0.6), (0.24, 0.28, 0.2)),
    ("ell", (0.08, 0, 0.8), (0.25, 0.34, 0.2)),
    ("ell", (-0.04, 0, 0.92), (0.2, 0.28, 0.12)),          # shoulder hump
    ("ell", (0.33, 0, 0.99), (0.11, 0.1, 0.11)),           # small head, thrust forward
    ("ell", (0.39, 0, 0.92), (0.08, 0.1, 0.06)),           # underbite jaw
    ("cap", (0.18, 0, 0.92), (0.3, 0, 0.98), 0.09, 0.08),  # bull neck
    ("ell", (0.08, 0.36, 0.88), (0.13, 0.13, 0.13)),
    ("cap", (0.08, 0.38, 0.85), (0.12, 0.45, 0.6), 0.1, 0.09),
    ("cap", (0.12, 0.45, 0.6), (0.2, 0.46, 0.33), 0.1, 0.12),
    ("ell", (0.23, 0.46, 0.25), (0.11, 0.1, 0.1)),
    ("cap", (0.0, 0.13, 0.42), (0.06, 0.17, 0.22), 0.11, 0.09),
    ("cap", (0.06, 0.17, 0.22), (0.02, 0.18, 0.06), 0.085, 0.08),
    ("cap", (0.0, 0.18, 0.04), (0.14, 0.19, 0.04), 0.07, 0.06),
]
BRUTE_BONES = biped_bones((0.0, 0, 0.45), ((0.05, 0, 0.62), (0.08, 0, 0.82), (0.1, 0, 0.92)),
                          ((0.22, 0, 0.96), (0.45, 0, 0.97)),
                          (0.08, 0.38, 0.85), (0.12, 0.45, 0.6), (0.2, 0.46, 0.33), (0.26, 0.46, 0.18),
                          (0.0, 0.13, 0.42), (0.06, 0.17, 0.22), (0.02, 0.18, 0.06), (0.16, 0.19, 0.03))


def brute_dress(body, arm):
    paint_faces(body, lambda c, n: c.z < 0.1, "#4a3a2c")                       # wrapped feet
    shell(body, arm, "plate", lambda c, n: 0.62 < c.z < 0.98 and abs(c.y) < 0.3 and n.x > 0.3,
          BRUTE_IRON, push=0.015, thick=0.03)                                  # breastplate
    shell(body, arm, "belt", lambda c, n: 0.47 < c.z < 0.56 and abs(c.y) < 0.3, "#3e2e22", push=0.02, thick=0.02)


def brute_props(arm):
    body = bpy.data.objects["body"]
    for s in (-1, 1):
        side = "L" if s > 0 else "R"
        on_bone(arm, "upper_arm." + side, lambda s=s: (
            rot_obj(ellipsoid(0.06, s * 0.4, 0.93, 0.13, 0.12, 0.08, BRUTE_IRON), rx=s * 0.4),
            ellipsoid(0.06, s * 0.43, 0.97, 0.09, 0.08, 0.04, BRUTE_RUST)))
        on_bone(arm, "forearm." + side, lambda s=s: limb((0.13, s * 0.45, 0.55), (0.19, s * 0.46, 0.38),
                                                        0.125, 0.135, BRUTE_IRON))
        p, _ = _ray_out(body, (1.0, s * 0.045, 1.0), (0.3, s * 0.045, 1.0))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.016, 0.014, 0.012, "#ffb040", glow=True))
        on_bone(arm, "head", lambda s=s: cone_at((0.45, s * 0.05, 0.94), 0.014, 0.05, "#e8dcc0", axis=(0.2, 0, 1), n=5))
        for i, x in enumerate((0.27, 0.2, 0.13)):  # knuckle spikes
            on_bone(arm, "hand." + side, lambda x=x, s=s, i=i: cone_at((x + 0.05, s * (0.44 + 0.02 * i), 0.3),
                                                                       0.02, 0.06, "#8a8890", axis=(1, 0, 0.3), n=5))
    # iron helmet over the head, rust trim
    on_bone(arm, "head", lambda: (ellipsoid(0.32, 0, 1.04, 0.115, 0.11, 0.07, BRUTE_RUST),
                                  ellipsoid(0.33, 0, 1.02, 0.12, 0.115, 0.02, "#3e3a3a"),
                                  cone_at((0.3, 0, 1.08), 0.025, 0.09, BRUTE_IRON, n=6)))
    for x, y, z in ((0.25, 0.0, 0.82), (0.25, 0.15, 0.78), (0.25, -0.15, 0.78), (0.28, 0.0, 0.68)):
        on_bone(arm, "chest", lambda x=x, y=y, z=z: ellipsoid(x + 0.06, y, z, 0.015, 0.015, 0.015, "#c8c0b0"))


SPECS["armored_brute"] = dict(parts=BRUTE_PARTS, bones=BRUTE_BONES, skin=BRUTE_SKIN, sculpt=no_sculpt,
                              dress=brute_dress, props=brute_props, size=1.6, target=(0.08, 0, 0.55), lit=True)
POSES["armored_brute"] = lambda ph: biped_pose(ph, stride=0.45, knee=0.7, arm=0.35, sway=0.06,
                                               idle={"upper_arm.L": 0.1, "upper_arm.R": 0.1})
BOBS["armored_brute"] = heavy_bob


# ---------------------------------------------------------------- forest troll
# Tall, stooped troll (~1.6 m, elite): long arms hanging to the knees, a long
# drooping nose, tusks, moss on the shoulders, a log club. Old sprite:
# yellow-olive skin.
TROLL_SKIN = "#86883c"
TROLL_MOSS = "#5a7a2e"
TROLL_BARK = "#5e4128"
TROLL_PARTS = [
    ("ell", (0.0, 0, 0.8), (0.16, 0.2, 0.14)),
    ("ell", (0.06, 0, 0.98), (0.22, 0.24, 0.2)),            # pot belly
    ("ell", (0.12, 0, 1.2), (0.2, 0.3, 0.2)),
    ("ell", (0.02, 0, 1.32), (0.18, 0.26, 0.12)),           # stooped back
    ("cap", (0.2, 0, 1.3), (0.34, 0, 1.36), 0.09, 0.085),
    ("ell", (0.42, 0, 1.39), (0.13, 0.11, 0.12)),
    ("cap", (0.5, 0, 1.41), (0.64, 0, 1.3), 0.05, 0.028),   # long drooping nose
    ("ell", (0.47, 0, 1.28), (0.1, 0.1, 0.07)),             # heavy jaw
    ("ell", (0.14, 0.32, 1.27), (0.11, 0.11, 0.11)),
    ("cap", (0.14, 0.34, 1.25), (0.16, 0.42, 0.95), 0.08, 0.07),
    ("cap", (0.16, 0.42, 0.95), (0.24, 0.44, 0.62), 0.07, 0.08),
    ("ell", (0.27, 0.44, 0.52), (0.09, 0.07, 0.1)),         # big hands
    ("cap", (0.0, 0.12, 0.78), (0.1, 0.18, 0.45), 0.1, 0.08),
    ("cap", (0.1, 0.18, 0.45), (0.0, 0.19, 0.1), 0.075, 0.065),
    ("cap", (-0.02, 0.19, 0.05), (0.18, 0.21, 0.04), 0.07, 0.055),
]
TROLL_BONES = biped_bones((0.0, 0, 0.8), ((0.06, 0, 1.0), (0.12, 0, 1.22), (0.2, 0, 1.3)),
                          ((0.3, 0, 1.34), (0.62, 0, 1.36)),
                          (0.14, 0.34, 1.25), (0.16, 0.42, 0.95), (0.24, 0.44, 0.62), (0.3, 0.44, 0.44),
                          (0.0, 0.12, 0.78), (0.1, 0.18, 0.45), (0.0, 0.19, 0.1), (0.2, 0.21, 0.03))


def troll_dress(body, arm):
    paint_faces(body, lambda c, n: n.z < -0.5 and c.z > 0.85, "#c2b46a")     # pale belly
    shell(body, arm, "loin", lambda c, n: 0.66 < c.z < 0.86 and abs(c.y) < 0.24, TROLL_BARK, push=0.02, thick=0.025)


def troll_props(arm):
    body = bpy.data.objects["body"]
    for s in (-1, 1):
        on_bone(arm, "head", lambda s=s: cone_at((0.52, s * 0.06, 1.27), 0.018, 0.08, "#efe3c2", axis=(0.3, s * 0.2, 1), n=6))
        on_bone(arm, "head", lambda s=s: cone_at((0.36, s * 0.1, 1.42), 0.04, 0.12, TROLL_SKIN, axis=(-0.4, s * 1, 0.4), n=6))
        p, _ = _ray_out(body, (1.0, s * 0.05, 1.42), (0.4, s * 0.05, 1.42))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.018, 0.016, 0.014, "#ffcc40", glow=True))
        # moss mats on the shoulders and back
        for dx, dz, r in ((0.12, 1.36, 0.11), (0.0, 1.4, 0.1), (0.18, 1.33, 0.08)):
            on_bone(arm, "chest", lambda dx=dx, dz=dz, r=r, s=s: ellipsoid(dx, s * 0.2, dz, r, r * 0.9, r * 0.45, TROLL_MOSS))
        for dz in (0.75, 0.68):
            on_bone(arm, "hips", lambda dz=dz, s=s: _solid(poly([(0.18, s * 0.05, 0.82), (0.18, s * 0.2, 0.82),
                                                                  (0.2, s * 0.17, dz - 0.12), (0.2, s * 0.07, dz - 0.15)],
                                                                 TROLL_BARK), 0.01))
    # log club in the right hand, hanging forward
    on_bone(arm, "hand.R", lambda: (limb((0.24, -0.44, 0.6), (0.48, -0.46, 0.12), 0.04, 0.085, TROLL_BARK),
                                    ellipsoid(0.47, -0.46, 0.14, 0.08, 0.08, 0.06, "#7a5634")))


SPECS["forest_troll_elite"] = dict(parts=TROLL_PARTS, bones=TROLL_BONES, skin=TROLL_SKIN, sculpt=no_sculpt,
                                   dress=troll_dress, props=troll_props, size=2.1, target=(0.12, 0, 0.82), lit=True)
POSES["forest_troll_elite"] = lambda ph: biped_pose(ph, stride=0.5, knee=0.9, arm=0.4, sway=0.05)
BOBS["forest_troll_elite"] = heavy_bob


# ---------------------------------------------------------------- iron colossus
# Walking furnace (~1.5 m, elite, armored): dark iron body in riveted plates,
# a glowing core in the chest, a small helm with an eye slit, huge fists.
IRON = "#45464e"
IRON_PLATE = "#6b6c74"
FURNACE = "#ff9a30"
COLOSSUS_PARTS = [
    ("ell", (0.0, 0, 0.72), (0.18, 0.22, 0.12)),
    ("ell", (0.04, 0, 1.0), (0.26, 0.32, 0.26)),
    ("ell", (0.2, 0, 1.36), (0.1, 0.1, 0.09)),
    ("ell", (0.04, 0.4, 1.16), (0.14, 0.14, 0.14)),
    ("cap", (0.04, 0.42, 1.12), (0.08, 0.5, 0.82), 0.1, 0.1),
    ("cap", (0.08, 0.5, 0.82), (0.16, 0.52, 0.5), 0.11, 0.13),
    ("ell", (0.18, 0.52, 0.42), (0.12, 0.11, 0.11)),
    ("cap", (0.0, 0.14, 0.66), (0.06, 0.18, 0.38), 0.12, 0.1),
    ("cap", (0.06, 0.18, 0.38), (0.02, 0.19, 0.08), 0.1, 0.11),
    ("cap", (0.02, 0.19, 0.05), (0.18, 0.2, 0.05), 0.08, 0.08),
]
COLOSSUS_BONES = biped_bones((0.0, 0, 0.72), ((0.03, 0, 0.9), (0.05, 0, 1.12), (0.1, 0, 1.22)),
                             ((0.14, 0, 1.24), (0.3, 0, 1.38)),
                             (0.04, 0.42, 1.12), (0.08, 0.5, 0.82), (0.16, 0.52, 0.5), (0.2, 0.52, 0.32),
                             (0.0, 0.14, 0.66), (0.06, 0.18, 0.38), (0.02, 0.19, 0.08), (0.2, 0.2, 0.03))


def colossus_props(arm):
    on_bone(arm, "chest", lambda: (box(0.2, 0, 0.82, 0.16, 0.5, 0.38, IRON_PLATE),          # breastplate
                                   ellipsoid(0.29, 0, 1.0, 0.04, 0.09, 0.09, FURNACE, glow=True),
                                   box(-0.02, 0, 1.17, 0.34, 0.5, 0.08, IRON_PLATE)))        # shoulder yoke
    on_bone(arm, "head", lambda: (box(0.2, 0, 1.27, 0.24, 0.22, 0.2, IRON_PLATE),
                                  box(0.325, 0, 1.36, 0.01, 0.15, 0.03, FURNACE)))          # eye slit
    on_bone(arm, "hips", lambda: box(0.04, 0, 0.6, 0.34, 0.42, 0.16, IRON_PLATE))
    for s in (-1, 1):
        side = "L" if s > 0 else "R"
        on_bone(arm, "upper_arm." + side, lambda s=s: box(0.04, s * 0.42, 1.1, 0.34, 0.32, 0.24, IRON_PLATE))
        on_bone(arm, "forearm." + side, lambda s=s: box(0.12, s * 0.51, 0.52, 0.26, 0.26, 0.24, IRON_PLATE))
        on_bone(arm, "shin." + side, lambda s=s: box(0.05, s * 0.185, 0.12, 0.24, 0.22, 0.24, IRON_PLATE))
        # furnace seams glowing between the plates
        on_bone(arm, "forearm." + side, lambda s=s: box(0.12, s * 0.51, 0.76, 0.2, 0.2, 0.02, FURNACE))
        for z in (0.9, 1.08):
            on_bone(arm, "chest", lambda z=z, s=s: ellipsoid(0.29, s * 0.2, z, 0.012, 0.012, 0.012, "#c8c4bc"))


SPECS["iron_colossus_elite"] = dict(parts=COLOSSUS_PARTS, bones=COLOSSUS_BONES, skin=IRON, sculpt=no_sculpt,
                                    dress=no_dress, props=colossus_props, size=1.9, target=(0.06, 0, 0.75), lit=True)
POSES["iron_colossus_elite"] = lambda ph: biped_pose(ph, stride=0.38, knee=0.6, arm=0.3, sway=0.05)
BOBS["iron_colossus_elite"] = heavy_bob


# ---------------------------------------------------------------- rift sentinel (boss)
# A stone guardian woken by the rift: a hulking biped of carved sandstone with
# a beast head, gold trim, and rift crystals bursting from its back and
# shoulders. Old sprite: gold-brown stone with blue-violet. The game draws a
# boss 1.75x a standard monster.
SENT_STONE = "#8a7650"
SENT_GOLD = "#d4a640"
SENT_CRYSTAL = "#7a8cff"
SENTINEL_PARTS = [
    ("ell", (0.0, 0, 0.7), (0.18, 0.22, 0.13)),
    ("ell", (0.05, 0, 0.98), (0.26, 0.32, 0.27)),
    ("ell", (-0.04, 0, 1.18), (0.2, 0.3, 0.14)),
    ("cap", (0.16, 0, 1.16), (0.3, 0, 1.2), 0.1, 0.09),
    ("ell", (0.36, 0, 1.24), (0.13, 0.11, 0.11)),            # beast skull
    ("cap", (0.4, 0, 1.22), (0.58, 0, 1.18), 0.08, 0.05),     # muzzle
    ("ell", (0.46, 0, 1.12), (0.1, 0.07, 0.04)),              # jaw
    ("ell", (0.04, 0.4, 1.12), (0.15, 0.15, 0.15)),
    ("cap", (0.04, 0.42, 1.08), (0.1, 0.5, 0.8), 0.1, 0.09),
    ("cap", (0.1, 0.5, 0.8), (0.2, 0.52, 0.52), 0.09, 0.11),
    ("ell", (0.23, 0.52, 0.44), (0.11, 0.1, 0.11)),
    ("cap", (0.0, 0.14, 0.66), (0.08, 0.18, 0.38), 0.12, 0.1),
    ("cap", (0.08, 0.18, 0.38), (0.02, 0.19, 0.08), 0.09, 0.1),
    ("cap", (0.02, 0.19, 0.05), (0.2, 0.2, 0.05), 0.08, 0.07),
]
SENTINEL_BONES = biped_bones((0.0, 0, 0.7), ((0.03, 0, 0.9), (0.05, 0, 1.1), (0.14, 0, 1.16)),
                             ((0.26, 0, 1.2), (0.58, 0, 1.18)),
                             (0.04, 0.42, 1.08), (0.1, 0.5, 0.8), (0.2, 0.52, 0.52), (0.25, 0.52, 0.34),
                             (0.0, 0.14, 0.66), (0.08, 0.18, 0.38), (0.02, 0.19, 0.08), (0.22, 0.2, 0.03))


def sentinel_dress(body, arm):
    paint_faces(body, lambda c, n: abs(c.y) < 0.28 and (abs(c.z - 0.86) < 0.025 or abs(c.z - 1.02) < 0.02), SENT_GOLD)   # carved bands
    paint_faces(body, lambda c, n: c.z < 0.09, "#6e5c3c")


def sentinel_props(arm):
    body = bpy.data.objects["body"]
    for s in (-1, 1):
        side = "L" if s > 0 else "R"
        p, _ = _ray_out(body, (1.0, s * 0.06, 1.28), (0.3, s * 0.06, 1.28))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.022, 0.018, 0.015, SENT_CRYSTAL, glow=True))
        on_bone(arm, "head", lambda s=s: cone_at((0.3, s * 0.08, 1.32), 0.035, 0.2, SENT_GOLD, axis=(-0.7, s * 0.4, 0.6), n=6))
        on_bone(arm, "upper_arm." + side, lambda s=s: (ellipsoid(0.04, s * 0.42, 1.2, 0.16, 0.14, 0.07, SENT_GOLD),
                                                     cone_at((0.0, s * 0.46, 1.22), 0.05, 0.22, SENT_CRYSTAL,
                                                             axis=(-0.2, s * 0.5, 1), n=5, glow=True)))
        on_bone(arm, "forearm." + side, lambda s=s: limb((0.12, s * 0.51, 0.72), (0.18, s * 0.52, 0.6), 0.105, 0.115, SENT_GOLD))
    # crystal spires bursting from the back
    for (x, y, z, h, ax, ay) in ((-0.1, 0.0, 1.25, 0.45, -0.3, 0.0), (-0.12, 0.14, 1.18, 0.34, -0.4, 0.5),
                                 (-0.12, -0.14, 1.18, 0.34, -0.4, -0.5), (-0.18, 0.06, 1.0, 0.26, -1, 0.3),
                                 (-0.18, -0.07, 1.02, 0.24, -1, -0.3)):
        on_bone(arm, "chest", lambda x=x, y=y, z=z, h=h, ax=ax, ay=ay:
                cone_at((x, y, z), 0.06, h, SENT_CRYSTAL, axis=(ax, ay, 1), n=6, glow=True))
    on_bone(arm, "hips", lambda: _solid(poly([(0.2, -0.18, 0.74), (0.2, 0.18, 0.74), (0.24, 0.12, 0.44), (0.24, -0.12, 0.44)],
                                             SENT_GOLD), 0.012))


SPECS["rift_sentinel_boss"] = dict(parts=SENTINEL_PARTS, bones=SENTINEL_BONES, skin=SENT_STONE, sculpt=no_sculpt,
                                   dress=sentinel_dress, props=sentinel_props, size=2.0, target=(0.08, 0, 0.8), lit=True)
POSES["rift_sentinel_boss"] = lambda ph: biped_pose(ph, stride=0.4, knee=0.6, arm=0.3, sway=0.05)
BOBS["rift_sentinel_boss"] = heavy_bob


# ---------------------------------------------------------------- bog lurker (elite)
# Amphibian ambusher (~0.6 m high, 1.1 m long): a broad frog head with a wide
# mouth and bulging eyes on top, long webbed front arms, folded hind legs,
# a crest of fins down the back. Old sprite: murky olive green.
LURK_SKIN = "#4a6630"
LURK_BELLY = "#b8b070"
LURK_DARK = "#3a4f26"
LURKER_PARTS = [
    ("ell", (0.0, 0, 0.38), (0.3, 0.2, 0.16)),
    ("ell", (0.22, 0, 0.45), (0.2, 0.2, 0.17)),
    ("ell", (-0.05, 0, 0.5), (0.22, 0.15, 0.08)),            # humped back
    ("ell", (0.48, 0, 0.5), (0.16, 0.17, 0.1)),              # flat broad head
    ("ell", (0.52, 0, 0.42), (0.15, 0.16, 0.06)),            # wide jaw
    ("ell", (0.26, 0.18, 0.45), (0.08, 0.08, 0.08)),
    ("cap", (0.26, 0.2, 0.44), (0.36, 0.3, 0.25), 0.07, 0.055),
    ("cap", (0.36, 0.3, 0.25), (0.42, 0.3, 0.05), 0.05, 0.045),
    ("ell", (0.47, 0.3, 0.03), (0.08, 0.065, 0.025)),         # webbed hand
    ("cap", (-0.2, 0.18, 0.38), (0.0, 0.3, 0.25), 0.11, 0.07),
    ("cap", (0.0, 0.3, 0.25), (-0.2, 0.3, 0.12), 0.06, 0.045),
    ("cap", (-0.2, 0.3, 0.06), (0.02, 0.32, 0.03), 0.045, 0.04),
    ("ell", (0.02, 0.32, 0.02), (0.1, 0.075, 0.02)),          # webbed foot
    ("cap", (-0.28, 0, 0.36), (-0.5, 0, 0.3), 0.08, 0.02),    # stub tail
]
LURKER_BONES = mirror_bones([
    ("hips", None, (-0.2, 0, 0.38), (0.05, 0, 0.42)),
    ("spine", "hips", (0.05, 0, 0.42), (0.3, 0, 0.46)),
    ("head", "spine", (0.3, 0, 0.46), (0.62, 0, 0.48)),
    ("tail", "hips", (-0.28, 0, 0.36), (-0.5, 0, 0.3)),
    ("upper_front.L", "spine", (0.26, 0.2, 0.44), (0.36, 0.3, 0.25)),
    ("lower_front.L", "upper_front.L", (0.36, 0.3, 0.25), (0.42, 0.3, 0.05)),
    ("paw_front.L", "lower_front.L", (0.42, 0.3, 0.05), (0.54, 0.3, 0.02)),
    ("thigh.L", "hips", (-0.2, 0.18, 0.38), (0.0, 0.3, 0.25)),
    ("hock.L", "thigh.L", (0.0, 0.3, 0.25), (-0.2, 0.3, 0.1)),
    ("paw_hind.L", "hock.L", (-0.2, 0.3, 0.1), (0.08, 0.32, 0.02)),
])


def lurker_dress(body, arm):
    paint_faces(body, lambda c, n: n.z < -0.4 and c.z > 0.15, LURK_BELLY)
    paint_faces(body, lambda c, n: n.z > 0.6 and ((c.x * 13.0) % 2.0 < 0.55) and abs(c.y) > 0.04, LURK_DARK)  # back mottling


def lurker_props(arm):
    for s in (-1, 1):
        # bulging eyes on top of the head
        on_bone(arm, "head", lambda s=s: (ellipsoid(0.5, s * 0.1, 0.59, 0.05, 0.05, 0.045, LURK_SKIN),
                                          ellipsoid(0.535, s * 0.105, 0.6, 0.025, 0.03, 0.028, "#f0d040", glow=True),
                                          ellipsoid(0.555, s * 0.105, 0.6, 0.008, 0.012, 0.022, "#141008")))
        for bone, x in (("paw_front", 0.53), ("paw_hind", 0.1)):
            for dy in (-0.04, 0.0, 0.04):
                on_bone(arm, "%s.%s" % (bone, "L" if s > 0 else "R"),
                        lambda x=x, dy=dy, s=s: cone_at((x, s * 0.31 + dy, 0.02), 0.01, 0.04, "#d8d0a8", axis=(1, 0, -0.2), n=5))
    on_bone(arm, "head", lambda: [cone_at((0.62, dy, 0.43), 0.008, 0.025, "#e8e0c8", axis=(0.2, 0, -1), n=5)
                                  for dy in (-0.1, -0.05, 0.05, 0.1)])
    # dorsal fin crest
    for i, x in enumerate((0.3, 0.18, 0.06, -0.06, -0.18)):
        on_bone(arm, "spine" if x > 0.05 else "hips",
                lambda x=x, i=i: _solid(poly([(x + 0.05, 0, 0.56 - 0.01 * i), (x - 0.06, 0, 0.56 - 0.01 * i),
                                              (x - 0.04, 0, 0.66 - 0.012 * i)], "#7e5a8a"), 0.008))


def lurker_pose(phase):
    if phase is None:
        return {"head": -0.05}
    s, c = math.sin(phase), math.cos(phase)
    return {
        "spine": 0.04 * c, "head": -0.05 * c, "tail": 0.2 * s,
        "upper_front.L": 0.4 * s, "lower_front.L": -0.4 * max(0.0, -c),
        "upper_front.R": -0.4 * s, "lower_front.R": -0.4 * max(0.0, c),
        "thigh.R": 0.35 * s, "hock.R": 0.3 * max(0.0, -c), "thigh.L": -0.35 * s, "hock.L": 0.3 * max(0.0, c),
    }


SPECS["bog_lurker_elite"] = dict(parts=LURKER_PARTS, bones=LURKER_BONES, skin=LURK_SKIN, sculpt=no_sculpt,
                                 dress=lurker_dress, props=lurker_props, size=1.5, target=(0.05, 0, 0.32), lit=True)
POSES["bog_lurker_elite"] = lurker_pose
BOBS["bog_lurker_elite"] = heavy_bob


# ---------------------------------------------------------------- many-legged bugs
def bug_legs(hips, length, height, reach):
    """Leg parts + bones for a bug: hips = [(x, y)] root points on the .L side,
    each leg rising to a knee then out and down to the foot."""
    parts, bones = [], []
    for i, (x, y) in enumerate(hips):
        root = (x, y, height * 0.7)
        knee = (x + 0.3 * reach[i], y + length * 0.55, height)
        foot = (x + reach[i], y + length, 0.0)
        parts += [("cap", root, knee, 0.025, 0.02), ("cap", knee, foot, 0.02, 0.012)]
        bones += [("leg%da.L" % i, "body", root, knee), ("leg%db.L" % i, "leg%da.L" % i, knee, foot)]
    return parts, bones


def bug_pose(n, swing=0.35, lift=0.35):
    """Alternating gait for n legs per side: even legs on the left step with
    odd legs on the right."""
    def f(phase):
        if phase is None:
            return {}
        out = {"body": 0.03 * math.cos(2 * phase)}
        for i in range(n):
            for side, sg in (("L", 1), ("R", -1)):
                g = 1 if (i + (0 if side == "L" else 1)) % 2 == 0 else -1
                s = math.sin(phase) * g
                up = max(0.0, math.cos(phase) * g)
                out["leg%da.%s" % (i, side)] = (0.0, sg * lift * up, -sg * swing * s)
                out["leg%db.%s" % (i, side)] = (0.0, -sg * 0.3 * up, 0.0)
        return out
    return f


def tiny_bob(arm, phase):
    arm.location.z = 0.012 * abs(math.cos(2 * phase)) if phase is not None else 0.0


# spore skitterling: a scuttling bug under a mushroom cap (tier 0, swarms).
SPORE_BODY = "#8a7458"
SPORE_CAP = "#ddc89a"
SPORE_GLOW = "#c8f070"
_sl_parts, _sl_bones = bug_legs([(0.12, 0.06), (0.02, 0.07), (-0.08, 0.06)], 0.26, 0.24, (0.12, 0.0, -0.12))
SKITTER_PARTS = [
    ("ell", (-0.02, 0, 0.2), (0.17, 0.14, 0.09)),
    ("ell", (0.13, 0, 0.17), (0.09, 0.08, 0.07)),
    ("ell", (0.23, 0, 0.16), (0.06, 0.06, 0.05)),
] + _sl_parts
SKITTER_BONES = mirror_bones([("body", None, (-0.12, 0, 0.2), (0.16, 0, 0.17)),
                              ("head", "body", (0.16, 0, 0.17), (0.3, 0, 0.15))] + _sl_bones)


def skitter_props(arm):
    on_bone(arm, "body", lambda: (ellipsoid(-0.02, 0, 0.3, 0.27, 0.25, 0.1, SPORE_CAP),
                                  ellipsoid(-0.02, 0, 0.27, 0.25, 0.23, 0.04, "#a88a62")))      # cap + gills
    for (x, y, r) in ((0.05, 0.1, 0.04), (-0.1, -0.08, 0.05), (-0.05, 0.14, 0.03), (0.1, -0.12, 0.03),
                      (-0.16, 0.05, 0.035), (0.0, -0.01, 0.045)):
        on_bone(arm, "body", lambda x=x, y=y, r=r: ellipsoid(x, y, 0.385 - 0.25 * (x * x + y * y), r, r, 0.015, "#f4ead0"))
    for (x, y) in ((0.12, 0.18), (-0.18, -0.14), (-0.2, 0.12)):  # glowing spore puffs on the rim
        on_bone(arm, "body", lambda x=x, y=y: ellipsoid(x, y, 0.3, 0.025, 0.025, 0.025, SPORE_GLOW, glow=True))
    for s in (-1, 1):
        on_bone(arm, "head", lambda s=s: (ellipsoid(0.27, s * 0.03, 0.18, 0.015, 0.015, 0.015, "#ff6040", glow=True),
                                          cone_at((0.28, s * 0.025, 0.13), 0.01, 0.05, "#3a2a1a", axis=(1, -s * 0.4, -0.3), n=5)))


SPECS["spore_skitterling"] = dict(parts=SKITTER_PARTS, bones=SKITTER_BONES, skin=SPORE_BODY, sculpt=no_sculpt,
                                  dress=no_dress, props=skitter_props, size=0.9, target=(0.0, 0, 0.2), lit=True)
POSES["spore_skitterling"] = bug_pose(3)
BOBS["spore_skitterling"] = tiny_bob


# brood sac: a swollen egg sac carried on eight short legs (tier 0; bursts into
# young). Old sprite: fleshy pink.
SAC_SKIN = "#c07090"
SAC_LIGHT = "#e8a8c0"
SAC_GLOW = "#ff7ab0"
_bs_parts, _bs_bones = bug_legs([(0.16, 0.08), (0.06, 0.1), (-0.04, 0.1), (-0.14, 0.08)], 0.26, 0.22,
                                (0.14, 0.05, -0.05, -0.14))
SAC_PARTS = [
    ("ell", (-0.04, 0, 0.36), (0.28, 0.25, 0.22)),            # the sac
    ("ell", (0.2, 0, 0.24), (0.1, 0.1, 0.08)),                # front body
    ("ell", (0.29, 0, 0.22), (0.05, 0.06, 0.045)),
] + _bs_parts
SAC_BONES = mirror_bones([("body", None, (-0.2, 0, 0.3), (0.2, 0, 0.24)),
                          ("head", "body", (0.2, 0, 0.24), (0.34, 0, 0.21))] + _bs_bones)


def sac_dress(body, arm):
    paint_faces(body, lambda c, n: c.z > 0.4 and (c.x * 9 + c.y * 7) % 1.0 < 0.18, "#8a3a5a")   # veins


def sac_props(arm):
    import random
    rng = random.Random(5)
    body = bpy.data.objects["body"]
    for i in range(16):  # eggs pressing through the skin, some glowing
        a, b = rng.uniform(0, math.tau), rng.uniform(0.25, 1.2)
        d = (math.cos(a) * math.sin(b), math.sin(a) * math.sin(b), math.cos(b))
        p, _ = _ray_out(body, (-0.04 + d[0] * 0.8, d[1] * 0.8, 0.36 + d[2] * 0.8), (-0.04, 0, 0.36))
        r = rng.uniform(0.03, 0.05)
        glow = i % 4 == 0
        on_bone(arm, "body", lambda p=p, r=r, glow=glow: ellipsoid(p.x, p.y, p.z, r, r, r * 0.8,
                                                                   SAC_GLOW if glow else SAC_LIGHT, glow=glow))
    for s in (-1, 1):
        on_bone(arm, "head", lambda s=s: (cone_at((0.32, s * 0.03, 0.2), 0.012, 0.06, "#4a1a2a", axis=(1, -s * 0.5, -0.4), n=5),
                                          ellipsoid(0.32, s * 0.025, 0.24, 0.012, 0.012, 0.012, "#ffe060", glow=True)))


SPECS["brood_sac"] = dict(parts=SAC_PARTS, bones=SAC_BONES, skin=SAC_SKIN, sculpt=no_sculpt,
                          dress=sac_dress, props=sac_props, size=1.0, target=(0.0, 0, 0.26), lit=True)
POSES["brood_sac"] = bug_pose(4, swing=0.3, lift=0.3)
BOBS["brood_sac"] = tiny_bob


# ---------------------------------------------------------------- bog slime
# A wobbling dome of bog jelly (tier 0, splits on death: Great Bog Slime ->
# two Bog Slimes -> two Slimelets each). One model, drawn at three sizes in
# game (UnitModel3D.MODEL_SCALE). Moss-green jelly with a dark skirt, a glossy
# crown, goggle eyes, glowing marsh-gas bubbles and a lily pad riding on top.
SLIME_SKIN = "#6fb84a"
SLIME_DARK = "#3c7a2e"
SLIME_SHEEN = "#b8ec8a"
SLIME_GLOW = "#d8ff7a"
SLIME_PARTS = [
    ("ell", (0.0, 0, 0.2), (0.3, 0.27, 0.21)),       # the dome
    ("ell", (0.0, 0, 0.07), (0.36, 0.32, 0.07)),     # skirt spreading on the ground
    ("ell", (0.12, 0, 0.16), (0.16, 0.2, 0.13)),     # front bulge (its face)
    ("ell", (-0.02, 0, 0.36), (0.16, 0.14, 0.09)),   # wobbly crown
]
SLIME_BONES = [
    ("base", None, (-0.2, 0, 0.08), (0.2, 0, 0.08)),
    ("top", "base", (0.0, 0, 0.14), (0.0, 0, 0.44)),
]


def slime_dress(body, arm):
    paint_faces(body, lambda c, n: c.z < 0.075, SLIME_DARK)                       # wet skirt
    paint_faces(body, lambda c, n: c.z > 0.33 and c.x < 0.04 and c.y > -0.06, SLIME_SHEEN)  # glossy crown


def slime_props(arm):
    for s in (-1, 1):  # goggle eyes on the front of the dome
        on_bone(arm, "top", lambda s=s: (ellipsoid(0.2, s * 0.09, 0.3, 0.06, 0.06, 0.065, "#f6f4e8"),
                                         ellipsoid(0.252, s * 0.095, 0.3, 0.022, 0.028, 0.032, "#1a2012")))
    on_bone(arm, "base", lambda: ellipsoid(0.27, 0, 0.17, 0.03, 0.1, 0.022, "#244a1c"))   # wide mouth
    for (x, y, z, r) in ((-0.12, 0.14, 0.27, 0.035), (0.02, -0.17, 0.24, 0.028), (-0.2, -0.06, 0.24, 0.03),
                         (0.08, 0.18, 0.2, 0.022), (-0.08, -0.12, 0.36, 0.024)):          # marsh-gas bubbles
        on_bone(arm, "top" if z > 0.3 else "base",
                lambda x=x, y=y, z=z, r=r: ellipsoid(x, y, z, r, r, r, SLIME_GLOW, glow=True))
    on_bone(arm, "top", lambda: (ellipsoid(-0.06, 0.03, 0.445, 0.1, 0.09, 0.012, "#3f8a3a"),     # lily pad
                                 ellipsoid(-0.02, 0.05, 0.462, 0.03, 0.03, 0.022, "#f0a8c8")))  # its flower


def slime_pose(phase):
    """A jelly hop: the crown leans back as the body lifts, forward as it lands."""
    if phase is None:
        return {"top": 0.0}
    return {"top": 0.22 * math.cos(phase)}


def slime_bob(arm, phase):
    arm.location.z = 0.06 * abs(math.sin(phase)) if phase is not None else 0.0


SPECS["bog_slime"] = dict(parts=SLIME_PARTS, bones=SLIME_BONES, skin=SLIME_SKIN, sculpt=no_sculpt,
                          dress=slime_dress, props=slime_props, size=1.0, target=(0.0, 0, 0.22), lit=True)
POSES["bog_slime"] = slime_pose
BOBS["bog_slime"] = slime_bob


# ---------------------------------------------------------------- ashwing moth (flying)
# A big ash-grey moth with ember eye-spots, a furry thorax and feathered
# antennae (tier 0, flying). Modelled hovering: the body sits 0.5 m up and
# the wings flap in the walk cycle.
MOTH_FUR = "#8c7c6a"
MOTH_WING = "#9a8a76"
MOTH_EMBER = "#ff7a30"
MOTH_PARTS = [
    ("ell", (0.0, 0, 0.55), (0.1, 0.085, 0.085)),
    ("cap", (-0.06, 0, 0.54), (-0.3, 0, 0.49), 0.075, 0.03),
    ("ell", (0.12, 0, 0.56), (0.05, 0.055, 0.05)),
]
MOTH_BONES = mirror_bones([
    ("body", None, (-0.08, 0, 0.55), (0.1, 0, 0.56)),
    ("head", "body", (0.1, 0, 0.56), (0.18, 0, 0.56)),
    ("abdomen", "body", (-0.06, 0, 0.54), (-0.3, 0, 0.49)),
    ("wing_f.L", "body", (0.03, 0.06, 0.58), (0.06, 0.45, 0.6)),
    ("wing_b.L", "body", (-0.05, 0.06, 0.56), (-0.15, 0.35, 0.54)),
])


def moth_props(arm, wing=MOTH_WING, hind="#857563", ember=MOTH_EMBER, collar="#b8a88e"):
    for s in (-1, 1):
        side = "L" if s > 0 else "R"
        fw = [(0.06, 0.06, 0.58), (0.22, 0.25, 0.6), (0.14, 0.5, 0.62), (-0.04, 0.46, 0.6), (-0.07, 0.12, 0.57)]
        hw = [(-0.04, 0.06, 0.56), (-0.05, 0.3, 0.55), (-0.2, 0.38, 0.54), (-0.27, 0.18, 0.53), (-0.12, 0.06, 0.55)]
        f = lambda pts: [(x, s * y, z) for x, y, z in pts]
        on_bone(arm, "wing_f." + side, lambda f=f, fw=fw: _solid(poly(f(fw), wing), 0.008))
        on_bone(arm, "wing_b." + side, lambda f=f, hw=hw: _solid(poly(f(hw), hind), 0.008))
        # eye-spots: dark ring, ember centre (fore and hind wing)
        for bone, (x, y, z, r) in (("wing_f", (0.06, 0.32, 0.611, 0.07)), ("wing_b", (-0.15, 0.24, 0.552, 0.05))):
            on_bone(arm, "%s.%s" % (bone, side), lambda x=x, y=y, z=z, r=r, s=s: (
                ellipsoid(x, s * y, z, r, r, 0.006, "#3a2a22"),
                ellipsoid(x, s * y, z + 0.003, r * 0.55, r * 0.55, 0.006, ember, glow=True)))
        on_bone(arm, "head", lambda s=s: (cone_at((0.15, s * 0.03, 0.59), 0.02, 0.2, "#5a4a3a", axis=(0.6, s * 0.5, 0.6), n=4),
                                          ellipsoid(0.165, s * 0.035, 0.565, 0.022, 0.022, 0.022, "#1a1410")))
        for x in (0.06, 0.0, -0.06):  # dangling legs
            on_bone(arm, "body", lambda x=x, s=s: cone_at((x, s * 0.05, 0.5), 0.008, 0.12, "#4a3a2c", axis=(0.2, s * 0.3, -1), n=4))
    on_bone(arm, "body", lambda: ellipsoid(0.04, 0, 0.6, 0.08, 0.09, 0.05, collar))       # pale fur collar


def moth_pose(phase):
    if phase is None:
        return {"wing_f.L": (0.0, 0.3), "wing_f.R": (0.0, -0.3), "wing_b.L": (0.0, 0.2), "wing_b.R": (0.0, -0.2)}
    f = 0.7 * math.sin(phase)
    return {"wing_f.L": (0.0, f), "wing_f.R": (0.0, -f), "wing_b.L": (0.0, f * 0.8), "wing_b.R": (0.0, -f * 0.8),
            "abdomen": 0.1 * math.cos(phase)}


def moth_bob(arm, phase):
    arm.location.z = 0.04 * math.sin(phase + 1.0) if phase is not None else 0.0


SPECS["ashwing_moth"] = dict(parts=MOTH_PARTS, bones=MOTH_BONES, skin=MOTH_FUR, sculpt=no_sculpt,
                             dress=no_dress, props=moth_props, size=1.3, target=(0.0, 0, 0.5), lit=True)
POSES["ashwing_moth"] = moth_pose
BOBS["ashwing_moth"] = moth_bob


# ---------------------------------------------------------------- ashwing broodmother (flying carrier)
# The carrier (2026-12-18): the moth body in sooty violet with amber
# eye-spots, hauling a silk cocoon sac under its belly. Amber larvae glow
# through slits in the sac; silk strands tie it to the thorax and legs. In
# game it drops Spore Skitterlings onto the lane as it flies over.
BROOD_FUR = "#6e5a66"


def broodmother_props(arm):
    moth_props(arm, wing="#6a566a", hind="#584658", ember="#ffb040", collar="#a8909a")
    on_bone(arm, "body", lambda: (
        ellipsoid(-0.03, 0, 0.32, 0.12, 0.105, 0.13, "#d8ccb4"),                     # cocoon sac
        ellipsoid(-0.03, 0, 0.215, 0.06, 0.055, 0.04, "#c4b69c"),                    # knotted bottom
        limb((0.02, 0.03, 0.5), (-0.01, 0.04, 0.43), 0.008, 0.008, "#e8e0cc"),       # silk strands
        limb((0.02, -0.03, 0.5), (-0.01, -0.04, 0.43), 0.008, 0.008, "#e8e0cc"),
        limb((-0.07, 0, 0.5), (-0.06, 0, 0.44), 0.008, 0.008, "#e8e0cc")))
    for (x, y, z) in ((0.06, 0.06, 0.34), (0.03, -0.08, 0.3), (-0.06, 0.09, 0.28), (-0.1, -0.05, 0.36), (0.08, -0.02, 0.27)):
        on_bone(arm, "body", lambda x=x, y=y, z=z: ellipsoid(x, y, z, 0.03, 0.03, 0.018, "#ffb040", glow=True))   # larvae glow


SPECS["ashwing_broodmother"] = dict(parts=MOTH_PARTS, bones=MOTH_BONES, skin=BROOD_FUR, sculpt=no_sculpt,
                                    dress=no_dress, props=broodmother_props, size=1.3, target=(0.0, 0, 0.45), lit=True)
POSES["ashwing_broodmother"] = moth_pose
BOBS["ashwing_broodmother"] = moth_bob


# ---------------------------------------------------------------- goblin variants
# The runner body and its reference paint, re-tinted (skin hues only) with
# their own gear. The old sprites were recolours of one goblin too.
def _hsv_recolour(img, hue_deg, sat_k, val_k, band=(40.0, 135.0)):
    """Skin-hued pixels (hue inside `band`, saturated) moved to `hue_deg`."""
    import numpy as np
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    rgb = px[:, :, :3]
    mx, mn = rgb.max(2), rgb.min(2)
    d = mx - mn + 1e-6
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    hue = np.where(mx == r, (g - b) / d % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60.0
    sat = np.where(mx > 0, d / (mx + 1e-6), 0)
    sel = (hue > band[0]) & (hue < band[1]) & (sat > 0.1)
    nh = np.full(hue.shape, hue_deg, np.float32)
    ns = np.clip(sat * sat_k, 0, 1)
    nv = np.clip(mx * val_k, 0, 1)
    c = nv * ns
    x = c * (1 - np.abs((nh / 60.0) % 2 - 1))
    m = nv - c
    k = (nh // 60).astype(int) % 6
    lut = [(c, x, 0 * c), (x, c, 0 * c), (0 * c, c, x), (0 * c, x, c), (x, 0 * c, c), (c, 0 * c, x)]
    out = rgb.copy()
    for i, (a0, a1, a2) in enumerate(lut):
        mk = sel & (k == i)
        out[mk] = np.dstack([a0 + m, a1 + m, a2 + m])[mk]
    px[:, :, :3] = out
    img.pixels[:] = px.ravel()
    img.pack()


def goblin_variant(mid, hue, sat_k, val_k, extra, keep_knife=True, size=1.5):
    base = SPECS["goblin_runner"]
    paint = dict(base["paint"])
    bskip, bdrop = paint["skip"], paint["drop"]
    paint["skip"] = lambda o: bool(o.get("variant")) or bskip(o)
    paint["drop"] = lambda o: not o.get("variant") and bdrop(o)

    def props(arm):
        base["props"](arm)
        if not keep_knife:
            for o in [o for o in _COLL.objects if o.parent_type == "BONE" and o.parent_bone == "hand.R"]:
                bpy.data.objects.remove(o, do_unlink=True)
        before = set(_COLL.objects)
        extra(arm)
        for o in set(_COLL.objects) - before:
            o["variant"] = 1

    spec = dict(base, props=props, paint=paint, size=size, lit=True,
                post_paint=lambda: _hsv_recolour(bpy.data.images[mid + "_paint"], hue, sat_k, val_k))
    SPECS[mid] = spec
    POSES[mid] = goblin_pose


def _knife_left(arm):
    """A mirror of the runner's curved knife for the left fist."""
    h0, h1 = Vector((0.04, 0.425, 0.26)), Vector((0.2, 0.43, 0.248))
    on_bone(arm, "hand.L", lambda: limb(h0, h1, 0.017, 0.017, "#3a2a3a", n=8))

    def knife():
        b0, b1 = h1 + Vector((0.005, 0, 0.0)), Vector((0.5, 0.47, 0.12))
        dv = b1 - b0
        up = Vector((-dv.z, 0.0, dv.x)).normalized()
        outer, inner = [], []
        for i in range(11):
            u = i / 10
            c = b0 + dv * u + up * (0.06 * math.sin(math.pi * u ** 0.8))
            w = 0.03 * (1.0 - u) ** 0.6
            outer.append(c + up * w * 0.5)
            inner.append(c - up * w * 0.5)
        return _solid(poly(outer + list(reversed(inner)), "#b8b0d8"), 0.008)
    on_bone(arm, "hand.L", knife)


def drummer_extra(arm):
    on_bone(arm, "hips", lambda: (prism(0.22, 0.04, 0.24, 0.11, 0.11, 0.15, "#8a4a22", n=18, smooth=True),
                                  prism(0.22, 0.04, 0.39, 0.112, 0.112, 0.012, "#e8d8b0", n=18),
                                  prism(0.22, 0.04, 0.24, 0.115, 0.115, 0.018, GOBLIN_RED, n=18),
                                  prism(0.22, 0.04, 0.372, 0.115, 0.115, 0.018, GOBLIN_RED, n=18)))
    on_bone(arm, "chest", lambda: limb((0.18, -0.15, 0.56), (0.24, 0.12, 0.38), 0.012, 0.012, GOBLIN_LEATHER))
    for side, s in (("R", -1), ("L", 1)):
        on_bone(arm, "hand." + side, lambda s=s: (limb((0.12, s * 0.425, 0.26), (0.32, s * 0.33, 0.4), 0.011, 0.011, "#c8a878"),
                                                  ellipsoid(0.32, s * 0.33, 0.4, 0.022, 0.022, 0.022, "#f0e8d8")))


def mender_extra(arm):
    on_bone(arm, "hand.R", lambda: (limb((0.12, -0.43, 0.02), (0.16, -0.43, 0.92), 0.016, 0.014, "#6a4a2a"),
                                    ellipsoid(0.16, -0.43, 0.96, 0.035, 0.035, 0.045, "#80ff90", glow=True),
                                    prism(0.16, -0.43, 0.9, 0.03, 0.0, 0.03, "#c8b890", n=6)))
    on_bone(arm, "hips", lambda: (box(-0.04, 0.2, 0.22, 0.1, 0.08, 0.12, "#7a5a3a"),
                                  box(-0.04, 0.2, 0.34, 0.11, 0.09, 0.025, "#e8e0c8")))   # satchel + bandage roll
    on_bone(arm, "chest", lambda: [ellipsoid(0.27 + 0.02 * math.cos(a), 0.1 * math.sin(a), 0.57 - 0.03 * abs(math.sin(a)),
                                             0.012, 0.012, 0.016, "#eee6d0") for a in (-1.2, -0.6, 0.0, 0.6, 1.2)])


def stalker_extra(arm):
    _knife_left(arm)
    on_bone(arm, "chest", lambda: (ellipsoid(0.2, 0, 0.6, 0.16, 0.2, 0.06, "#2a1f3a"),
                                   _solid(poly([(0.1, -0.16, 0.6), (0.1, 0.16, 0.6), (-0.12, 0.2, 0.3), (-0.12, -0.2, 0.3)],
                                               "#2a1f3a"), 0.01)))      # cowl and short cape
    for s in (-1, 1):
        on_bone(arm, "head", lambda s=s: ellipsoid(0.47, s * 0.07, 0.665, 0.02, 0.022, 0.012, "#c070ff", glow=True))


def warlord_extra(arm):
    on_bone(arm, "head", lambda: (ellipsoid(0.33, 0, 0.8, 0.18, 0.155, 0.09, "#5c5a5e"),
                                  ellipsoid(0.34, 0, 0.775, 0.185, 0.16, 0.025, "#9a5a30")))
    for s in (-1, 1):
        on_bone(arm, "head", lambda s=s: cone_at((0.3, s * 0.12, 0.83), 0.035, 0.22, "#efe3c2", axis=(-0.2, s * 1, 0.9), n=7))
    on_bone(arm, "upper_arm.L", lambda: ellipsoid(0.17, 0.25, 0.55, 0.125, 0.075, 0.078, GOBLIN_METAL))
    on_bone(arm, "chest", lambda: (limb((-0.1, 0.0, 0.42), (-0.2, 0.0, 1.45), 0.018, 0.016, "#5e3a22"),
                                   _solid(poly([(-0.2, 0, 1.42), (-0.55, 0, 1.4), (-0.5, 0, 1.25), (-0.56, 0, 1.08),
                                                (-0.19, 0, 1.1)], "#8a2020"), 0.008),
                                   ellipsoid(-0.37, 0.006, 1.26, 0.06, 0.004, 0.06, "#e8dcc0")))   # war banner
    on_bone(arm, "hand.R", lambda: (limb((0.04, -0.43, 0.25), (0.24, -0.44, 0.26), 0.02, 0.02, "#3e2a1a"),
                                    _solid(poly([(0.24, -0.44, 0.34), (0.56, -0.45, 0.37), (0.6, -0.45, 0.19), (0.24, -0.44, 0.2)],
                                                "#a8a49c"), 0.012)))      # cleaver


def sapper_extra(arm):
    """Goblin Sapper (burrower, 2026-12-07): dented miner's helmet with a lit
    candle lamp, a pickaxe carried upright, a dirt-stained satchel."""
    on_bone(arm, "head", lambda: (ellipsoid(0.33, 0, 0.79, 0.165, 0.145, 0.085, "#7a6a4a"),
                                  ellipsoid(0.34, 0, 0.765, 0.2, 0.175, 0.02, "#5a4a30"),     # brim
                                  prism(0.49, 0, 0.8, 0.035, 0.03, 0.05, "#c8b070", n=10),     # lamp
                                  ellipsoid(0.52, 0, 0.83, 0.025, 0.025, 0.03, "#ffd070", glow=True)))
    on_bone(arm, "hand.R", lambda: (limb((0.06, -0.43, 0.02), (0.12, -0.44, 0.72), 0.018, 0.016, "#6a4a2a"),
                                    cone_at((0.12, -0.44, 0.7), 0.035, 0.26, "#9a968c", axis=(1, 0, -0.25), n=8),
                                    cone_at((0.12, -0.44, 0.7), 0.03, 0.2, "#9a968c", axis=(-1, 0, -0.35), n=8),
                                    ellipsoid(0.12, -0.44, 0.7, 0.04, 0.03, 0.035, "#5c5a5e")))   # pickaxe
    on_bone(arm, "hips", lambda: (box(-0.06, 0.2, 0.2, 0.11, 0.08, 0.13, "#6a4a2a"),
                                  box(-0.06, 0.2, 0.33, 0.12, 0.09, 0.02, "#4a3420")))   # satchel


def saboteur_extra(arm):
    """Goblin Saboteur (jams towers, 2026-12-07): a dark hood with brass
    goggles, a bandolier of round black jinx bombs across the chest, and a
    lit bomb held up in the right fist, fuse glowing green."""
    on_bone(arm, "head", lambda: (ellipsoid(0.31, 0, 0.77, 0.17, 0.16, 0.1, "#3a2e44"),       # hood
                                  cone_at((0.2, 0, 0.82), 0.07, 0.16, "#3a2e44", axis=(-1, 0, 0.6), n=8)))
    for s in (-1, 1):
        on_bone(arm, "head", lambda s=s: (prism(0.46, s * 0.065, 0.675, 0.032, 0.032, 0.03, "#b08a3a", n=12),
                                          ellipsoid(0.48, s * 0.065, 0.675, 0.024, 0.024, 0.01, "#a8ff70", glow=True)))
    on_bone(arm, "head", lambda: limb((0.45, -0.12, 0.69), (0.45, 0.12, 0.69), 0.008, 0.008, "#2a2018"))  # goggle strap
    on_bone(arm, "chest", lambda: [limb((0.22, -0.14, 0.62), (0.16, 0.16, 0.36), 0.014, 0.014, "#5a3a22")]
            + [ellipsoid(0.235 - 0.02 * t, -0.11 + 0.24 * t, 0.59 - 0.21 * t, 0.034, 0.034, 0.034, "#1e1826")
               for t in (0.1, 0.4, 0.7)])                                                     # bandolier of bombs
    on_bone(arm, "hand.R", lambda: (ellipsoid(0.16, -0.44, 0.3, 0.06, 0.06, 0.06, "#1e1826"),
                                    limb((0.16, -0.44, 0.36), (0.19, -0.44, 0.42), 0.01, 0.008, "#8a6a40"),
                                    ellipsoid(0.195, -0.44, 0.43, 0.022, 0.022, 0.022, "#c0ff60", glow=True)))


def shieldbearer_extra(arm):
    """Goblin Shieldbearer (guards the monsters behind it, 2026-12-07): a tall
    planked tower shield held out at its right side (iron rim, steel
    boss, a blue chevron matching the in-game guard pip) and an iron cap."""
    on_bone(arm, "head", lambda: (ellipsoid(0.33, 0, 0.79, 0.17, 0.15, 0.09, "#5c5e66"),
                                  ellipsoid(0.34, 0, 0.765, 0.19, 0.17, 0.018, "#3e4048"),     # cap rim
                                  prism(0.34, 0, 0.86, 0.02, 0.0, 0.06, "#7a7c84", n=8)))       # spike
    # The shield faces the goblin's right side (-Y, the camera side when it
    # walks right), held out from the right fist, so it reads from any angle.
    rim = [(-0.06, -0.5, 0.06), (0.5, -0.5, 0.06), (0.52, -0.5, 0.66), (0.38, -0.5, 0.82),
           (0.08, -0.5, 0.82), (-0.08, -0.5, 0.66)]
    face = [(-0.03, -0.515, 0.09), (0.47, -0.515, 0.09), (0.49, -0.515, 0.645), (0.365, -0.515, 0.785),
            (0.095, -0.515, 0.785), (-0.05, -0.515, 0.645)]
    on_bone(arm, "hand.R", lambda: (_solid(poly(rim, "#3e4048"), 0.03),
                                    _solid(poly(face, "#8a5a30"), 0.02),
                                    box(0.13, -0.53, 0.09, 0.012, 0.006, 0.69, "#5e3a1e"),     # plank seams
                                    box(0.29, -0.53, 0.09, 0.012, 0.006, 0.69, "#5e3a1e"),
                                    _solid(poly([(0.0, -0.535, 0.62), (0.21, -0.535, 0.5), (0.42, -0.535, 0.62),
                                                 (0.42, -0.535, 0.52), (0.21, -0.535, 0.4), (0.0, -0.535, 0.52)],
                                                "#5a7ab0"), 0.008),                           # blue chevron
                                    ellipsoid(0.21, -0.55, 0.25, 0.07, 0.035, 0.07, "#b8b4a8")))   # boss


def cutpurse_extra(arm):
    """Goblin Cutpurse (thief, 2026-12-16): a dark bandit mask across the
    eyes and a huge patched loot sack slung over its back on a shoulder
    strap, gold coins spilling out of the tied neck. Keeps the runner's knife."""
    on_bone(arm, "head", lambda: limb((0.45, -0.13, 0.69), (0.45, 0.13, 0.69), 0.03, 0.03, "#1e1a18"))  # mask
    on_bone(arm, "chest", lambda: (limb((0.22, -0.15, 0.62), (-0.12, 0.14, 0.74), 0.016, 0.016, "#5a3a22"),  # strap
                                   ellipsoid(-0.26, 0.02, 0.66, 0.2, 0.19, 0.22, "#a8814e"),                # sack
                                   ellipsoid(-0.3, 0.1, 0.56, 0.12, 0.11, 0.12, "#9a7444"),                 # lump
                                   box(-0.33, -0.16, 0.62, 0.09, 0.02, 0.09, "#6e5434"),                    # patch
                                   prism(-0.2, 0.0, 0.86, 0.06, 0.04, 0.06, "#8a6a3e", n=10),               # tied neck
                                   limb((-0.23, -0.07, 0.88), (-0.17, 0.07, 0.88), 0.014, 0.014, "#4a2a18"),  # cord
                                   ellipsoid(-0.21, -0.04, 0.94, 0.055, 0.055, 0.018, "#ffd040", glow=True),
                                   ellipsoid(-0.15, 0.05, 0.96, 0.05, 0.05, 0.016, "#ffd040", glow=True),
                                   ellipsoid(-0.26, 0.06, 0.95, 0.045, 0.045, 0.016, "#ffe070", glow=True),
                                   ellipsoid(-0.19, 0.0, 1.0, 0.045, 0.045, 0.016, "#ffe070", glow=True)))   # coins


def necromancer_extra(arm):
    """Goblin Necromancer (raises the fallen, 2026-12-16): a deep violet
    pointed hood with a shoulder cowl, green witch-light eyes, a tall
    bone staff topped with a horned skull cradling a glowing green orb, and
    a string of small skulls at the hip."""
    on_bone(arm, "head", lambda: (ellipsoid(0.29, 0, 0.74, 0.2, 0.19, 0.14, "#3a2450"),          # hood
                                  cone_at((0.2, 0, 0.82), 0.1, 0.2, "#3a2450", axis=(-1, 0, 1.1), n=8)))
    for s in (-1, 1):
        on_bone(arm, "head", lambda s=s: ellipsoid(0.47, s * 0.065, 0.675, 0.022, 0.022, 0.014, "#80ff9a", glow=True))
    on_bone(arm, "chest", lambda: ellipsoid(0.2, 0, 0.6, 0.17, 0.21, 0.07, "#3a2450"))      # hood's shoulder cowl
    on_bone(arm, "hand.R", lambda: (limb((0.1, -0.43, -0.02), (0.18, -0.44, 1.0), 0.016, 0.014, "#d8ccb0"),
                                    ellipsoid(0.185, -0.44, 1.06, 0.07, 0.06, 0.065, "#e8e0c8"),          # skull
                                    ellipsoid(0.24, -0.44, 1.05, 0.02, 0.03, 0.02, "#1e1826"),            # eye socket band
                                    cone_at((0.17, -0.48, 1.1), 0.02, 0.1, "#d8ccb0", axis=(0, -1, 0.8), n=6),
                                    cone_at((0.17, -0.40, 1.1), 0.02, 0.1, "#d8ccb0", axis=(0, 1, 0.8), n=6),
                                    ellipsoid(0.2, -0.44, 1.17, 0.045, 0.045, 0.045, "#70ff90", glow=True)))   # soul orb
    on_bone(arm, "hips", lambda: [ellipsoid(0.02 + 0.05 * i, 0.21, 0.26 - 0.02 * abs(i - 1), 0.03, 0.03, 0.032, "#e8e0c8")
                                  for i in range(3)])                                           # skull charms


def charger_extra(arm):
    """Goblin Charger (winds up, then bolts in bursts, 2026-12-16): a heavy
    iron ram helm with a forward battering brow and two big curled bone
    horns, an iron pauldron and a red war-paint stripe, so it reads as
    "this one rams" from the game camera."""
    on_bone(arm, "head", lambda: (ellipsoid(0.33, 0, 0.79, 0.19, 0.165, 0.1, "#4e5058"),          # helm
                                  ellipsoid(0.47, 0, 0.75, 0.07, 0.14, 0.06, "#6e7078"),           # battering brow
                                  ellipsoid(0.52, 0, 0.75, 0.025, 0.1, 0.035, "#8a8c94"),          # brow edge
                                  ellipsoid(0.34, 0, 0.765, 0.2, 0.175, 0.02, "#34363c")))         # helm rim
    for s in (-1, 1):
        pts = []
        for i in range(9):
            t = i / 8.0
            ang = math.radians(100.0 + 300.0 * t)       # up, back, down, forward and round
            r = 0.13 * (1.0 - 0.55 * t)
            pts.append(Vector((0.3 + r * math.cos(ang), s * (0.17 + 0.07 * t), 0.8 + r * math.sin(ang))))
        for i in range(8):
            r0 = 0.048 * (1.0 - 0.6 * i / 8.0)
            r1 = 0.048 * (1.0 - 0.6 * (i + 1) / 8.0)
            on_bone(arm, "head", lambda a=pts[i], b=pts[i + 1], r0=r0, r1=r1: limb(a, b, r0, r1, "#e0d0a8", n=8))
    on_bone(arm, "upper_arm.L", lambda: (ellipsoid(0.17, 0.25, 0.55, 0.13, 0.08, 0.08, "#4e5058"),
                                         cone_at((0.17, 0.3, 0.6), 0.025, 0.09, "#8a8c94", axis=(0, 0.5, 1), n=6)))
    on_bone(arm, "chest", lambda: limb((0.24, -0.12, 0.66), (0.24, 0.12, 0.66), 0.02, 0.02, "#b02a1e"))  # war paint

def wallbreaker_extra(arm):
    """Goblin Wallbreaker (slams towers beside the lane, 2026-12-18): a huge
    iron-banded stone maul carried upright in the right fist, a dented iron
    helm with a nose guard and a leather shoulder pad, so "this one breaks
    towers" reads from the game camera."""
    on_bone(arm, "head", lambda: (ellipsoid(0.33, 0, 0.79, 0.175, 0.155, 0.095, "#5a5c62"),      # helm
                                  ellipsoid(0.34, 0, 0.76, 0.2, 0.175, 0.02, "#3c3e44"),          # helm rim
                                  box(0.5, 0, 0.66, 0.03, 0.035, 0.13, "#7a7c84")))               # nose guard
    on_bone(arm, "upper_arm.R", lambda: ellipsoid(0.17, -0.25, 0.55, 0.13, 0.08, 0.08, "#6a4a2a"))  # leather pad
    on_bone(arm, "hand.R", lambda: (limb((0.06, -0.43, 0.0), (0.1, -0.44, 0.78), 0.024, 0.02, "#6a4a2a"),   # haft
                                    box(0.1, -0.44, 0.66, 0.36, 0.22, 0.22, "#76726a"),           # stone head
                                    box(0.1, -0.44, 0.67, 0.38, 0.24, 0.04, "#3e4048"),           # iron bands
                                    box(0.1, -0.44, 0.83, 0.38, 0.24, 0.04, "#3e4048"),
                                    box(0.1, -0.44, 0.88, 0.2, 0.12, 0.012, "#8e897e")))          # worn top

goblin_variant("goblin_drummer", 33.0, 1.25, 0.95, drummer_extra, keep_knife=False)
goblin_variant("goblin_mender", 105.0, 0.55, 0.95, mender_extra, keep_knife=False)
goblin_variant("shade_stalker", 268.0, 0.9, 0.72, stalker_extra)
goblin_variant("goblin_warlord_boss", 82.0, 0.8, 0.72, warlord_extra, keep_knife=False, size=1.9)
goblin_variant("goblin_sapper", 42.0, 0.7, 0.8, sapper_extra, keep_knife=False)
goblin_variant("goblin_saboteur", 300.0, 0.45, 0.85, saboteur_extra, keep_knife=False)
goblin_variant("goblin_shieldbearer", 160.0, 0.35, 0.75, shieldbearer_extra, keep_knife=False, size=1.6)
goblin_variant("goblin_cutpurse", 68.0, 0.6, 0.9, cutpurse_extra)
goblin_variant("goblin_necromancer", 150.0, 0.3, 0.72, necromancer_extra, keep_knife=False)
goblin_variant("goblin_charger", 18.0, 0.8, 0.85, charger_extra, keep_knife=False)
goblin_variant("goblin_wallbreaker", 95.0, 0.5, 0.7, wallbreaker_extra, keep_knife=False, size=1.6)


# ---------------------------------------------------------------- cragcurl (The Narrows)
# A squat canyon crawler under rows of overlapping slate plates (tier 0). When
# it takes a burst of damage it rolls up into a stone ball (done in game, not
# keyed here). Low arched back, small pointed snout, four stubby clawed legs,
# a plated tail; amber eyes and ochre lichen on the plates.
CRAG_SKIN = "#5a4e46"
CRAG_BELLY = "#c2a888"
CRAG_PLATE = "#6c6a66"
CRAG_PLATE_DARK = "#45434a"
CRAG_LICHEN = "#c8902c"
CRAG_PARTS = [
    ("ell", (0.0, 0, 0.26), (0.3, 0.2, 0.19)),            # arched body
    ("ell", (-0.22, 0, 0.24), (0.18, 0.18, 0.16)),        # rump
    ("ell", (0.3, 0, 0.2), (0.1, 0.085, 0.085)),          # head
    ("cap", (0.36, 0, 0.19), (0.48, 0, 0.14), 0.05, 0.022),  # snout
    ("cap", (0.15, 0.13, 0.2), (0.17, 0.14, 0.04), 0.05, 0.04),   # front leg
    ("ell", (0.2, 0.14, 0.025), (0.05, 0.035, 0.025)),
    ("cap", (-0.2, 0.13, 0.2), (-0.2, 0.14, 0.04), 0.055, 0.042),  # hind leg
    ("ell", (-0.17, 0.14, 0.025), (0.05, 0.035, 0.025)),
    ("cap", (-0.36, 0, 0.22), (-0.62, 0, 0.08), 0.085, 0.03),     # plated tail
]
CRAG_BONES = mirror_bones([
    ("hips", None, (-0.3, 0, 0.24), (0.0, 0, 0.26)),
    ("spine", "hips", (0.0, 0, 0.26), (0.25, 0, 0.23)),
    ("head", "spine", (0.25, 0, 0.21), (0.48, 0, 0.14)),
    ("tail", "hips", (-0.36, 0, 0.22), (-0.62, 0, 0.08)),
    ("front.L", "spine", (0.15, 0.13, 0.2), (0.17, 0.14, 0.04)),
    ("hind.L", "hips", (-0.2, 0.13, 0.2), (-0.2, 0.14, 0.04)),
])


def crag_dress(body, arm):
    paint_faces(body, lambda c, n: n.z < -0.4 and c.z > 0.08, CRAG_BELLY)   # soft underside
    paint_faces(body, lambda c, n: c.z < 0.06, "#3e3832")                    # dark feet


def _plate(p, nrm, rx, ry, key):
    """One flat scale lying on the surface at p, its face turned to nrm."""
    from mathutils import Vector
    o = ellipsoid(p.x, p.y, p.z, rx, ry, 0.022, key, seg=10, rings=6)
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(Vector(nrm).normalized())
    return o


def crag_props(arm):
    from mathutils import Vector
    body = bpy.data.objects["body"]
    # Rows of slate plates over the back, front to rump, each row overlapping
    # the one behind it; alternate rows darker, a few lichen-spotted.
    for row, x in enumerate((0.22, 0.13, 0.04, -0.05, -0.14, -0.23, -0.32)):
        for k, a in enumerate((-1.15, -0.6, 0.0, 0.6, 1.15)):
            d = Vector((0.0, math.sin(a), math.cos(a)))
            centre = Vector((x, 0.0, 0.2))
            p, _ = _ray_out(body, centre + d * 1.0, centre)
            nrm = Vector((0.25, 0.0, 0.0)) + d
            key = CRAG_PLATE_DARK if row % 2 else CRAG_PLATE
            bone = "spine" if x > 0.0 else "hips"
            on_bone(arm, bone, lambda p=p + d * 0.012, nrm=nrm, key=key: _plate(p, nrm, 0.075, 0.085, key))
            if (row * 5 + k) % 7 == 3:
                q = p + d * 0.034
                on_bone(arm, bone, lambda q=q: ellipsoid(q.x, q.y, q.z, 0.022, 0.022, 0.01, CRAG_LICHEN))
    for i, x in enumerate((-0.4, -0.48, -0.56)):   # tail plates
        z = 0.22 - (x + 0.36) * -0.54
        on_bone(arm, "tail", lambda x=x, z=z, i=i: _plate(Vector((x, 0.0, z + 0.07 - i * 0.012)),
                                                          (0.35, 0.0, 1.0), 0.06, 0.06,
                                                          CRAG_PLATE if i % 2 == 0 else CRAG_PLATE_DARK))
    on_bone(arm, "head", lambda: _plate(Vector((0.3, 0.0, 0.28)), (0.4, 0.0, 1.0), 0.08, 0.075, CRAG_PLATE))  # brow plate
    for s in (-1, 1):
        p, _ = _ray_out(body, (0.6, s * 0.06, 0.22), (0.3, s * 0.06, 0.22))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.016, 0.014, 0.014, "#ffb040", glow=True))
        on_bone(arm, "head", lambda s=s: cone_at((0.47, s * 0.012, 0.13), 0.006, 0.025, "#2e2620",
                                                 axis=(0.3, s * 0.4, -1), n=5))   # whiskers / feelers
        for leg, x in (("front", 0.22), ("hind", -0.15)):
            for dy in (-0.02, 0.0, 0.02):   # digging claws
                on_bone(arm, "%s.%s" % (leg, "L" if s > 0 else "R"),
                        lambda x=x, dy=dy, s=s: cone_at((x, s * 0.14 + dy, 0.02), 0.009, 0.04, "#e6dcc4",
                                                        axis=(1, 0, -0.35), n=5))


def crag_pose(phase):
    """A low waddle: diagonal legs step together, body and tail rock."""
    if phase is None:
        return {"tail": 0.05}
    s, c = math.sin(phase), math.cos(phase)
    return {"spine": 0.04 * c, "head": -0.06 * c, "tail": 0.18 * s,
            "front.L": 0.6 * s, "hind.R": 0.6 * s, "front.R": -0.6 * s, "hind.L": -0.6 * s}


SPECS["cragcurl"] = dict(parts=CRAG_PARTS, bones=CRAG_BONES, skin=CRAG_SKIN, sculpt=no_sculpt,
                         dress=crag_dress, props=crag_props, size=1.0, target=(0.0, 0, 0.24), lit=True)
POSES["cragcurl"] = crag_pose
BOBS["cragcurl"] = tiny_bob


# ---------------------------------------------------------------- shardback (The Shardplain)
# A broad, low crystal beetle (tier 0) from the shard fields. Under rapid fire
# it grows more crystals (drawn round it in game); here it carries its resting
# crown of pale aqua shards on a dark plum shell, with a blunt horned head and
# six short legs. Faint aqua glow in the shard roots and the eyes.
SHARD_SHELL = "#3e3448"
SHARD_SHELL_DARK = "#2a2232"
SHARD_BELLY = "#7a6a78"
SHARD_CRYSTAL = "#9ae8e2"
SHARD_CRYSTAL_DEEP = "#5ab8c8"
SHARD_PARTS = [
    ("ell", (0.0, 0, 0.22), (0.32, 0.24, 0.16)),           # domed shell
    ("ell", (0.27, 0, 0.18), (0.11, 0.13, 0.09)),           # pronotum
    ("ell", (0.38, 0, 0.15), (0.08, 0.085, 0.07)),          # head
    ("cap", (0.42, 0, 0.17), (0.56, 0, 0.24), 0.04, 0.015),  # horn
    ("cap", (0.18, 0.16, 0.16), (0.24, 0.27, 0.03), 0.032, 0.022),   # front leg
    ("cap", (0.0, 0.18, 0.16), (0.0, 0.3, 0.03), 0.032, 0.022),      # mid leg
    ("cap", (-0.18, 0.16, 0.16), (-0.26, 0.27, 0.03), 0.032, 0.022),  # hind leg
]
SHARD_BONES = mirror_bones([
    ("hips", None, (-0.3, 0, 0.22), (0.0, 0, 0.22)),
    ("spine", "hips", (0.0, 0, 0.22), (0.27, 0, 0.18)),
    ("head", "spine", (0.3, 0, 0.16), (0.56, 0, 0.24)),
    ("front.L", "spine", (0.18, 0.16, 0.16), (0.24, 0.27, 0.03)),
    ("mid.L", "hips", (0.0, 0.18, 0.16), (0.0, 0.3, 0.03)),
    ("hind.L", "hips", (-0.18, 0.16, 0.16), (-0.26, 0.27, 0.03)),
])


def shard_dress(body, arm):
    paint_faces(body, lambda c, n: n.z < -0.3 and c.z > 0.07, SHARD_BELLY)
    paint_faces(body, lambda c, n: c.z < 0.06, "#1e1824")
    paint_faces(body, lambda c, n: abs(c.y) < 0.018 and c.z > 0.3 and c.x < 0.2, SHARD_SHELL_DARK)  # wing seam


def shard_props(arm):
    from mathutils import Vector
    body = bpy.data.objects["body"]
    # A crown of shards along the shell: tall ones on the ridge, shorter ones
    # leaning out to the sides, each rooted in a glowing socket.
    for (x, a, h) in ((0.12, 0.0, 0.2), (-0.02, 0.0, 0.26), (-0.16, 0.0, 0.18),
                      (0.06, 0.7, 0.14), (0.06, -0.7, 0.13), (-0.1, 0.75, 0.16), (-0.1, -0.75, 0.15),
                      (-0.24, 0.5, 0.1), (-0.24, -0.5, 0.1), (0.18, 0.45, 0.09), (0.18, -0.45, 0.09)):
        d = Vector((0.0, math.sin(a), math.cos(a)))
        centre = Vector((x, 0.0, 0.18))
        p, _ = _ray_out(body, centre + d * 1.0, centre)
        lean = Vector((-0.25, 0.0, 0.0)) + d * 1.4
        key = SHARD_CRYSTAL if h >= 0.14 else SHARD_CRYSTAL_DEEP
        bone = "spine" if x > 0.05 else "hips"
        on_bone(arm, bone, lambda p=p - d * 0.01, h=h, lean=lean, key=key:
                cone_at((p.x, p.y, p.z), 0.04 if h > 0.15 else 0.03, h, key, axis=tuple(lean), n=5))
        on_bone(arm, bone, lambda p=p: ellipsoid(p.x, p.y, p.z, 0.03, 0.03, 0.012, SHARD_CRYSTAL, glow=True))
    for s in (-1, 1):
        p, _ = _ray_out(body, (0.6, s * 0.05, 0.17), (0.38, s * 0.05, 0.17))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.016, 0.014, 0.014, "#c8fff8", glow=True))
        on_bone(arm, "head", lambda s=s: cone_at((0.44, s * 0.06, 0.12), 0.008, 0.05, "#d8d0e0",
                                                 axis=(1, s * 0.6, -0.4), n=5))   # mandibles


def shard_pose(phase):
    """A tripod scuttle: front/hind of one side step with the middle leg of the other."""
    if phase is None:
        return {}
    s, c = math.sin(phase), math.cos(phase)
    return {"spine": 0.03 * c, "head": -0.05 * c,
            "front.L": 0.55 * s, "hind.L": 0.55 * s, "mid.R": 0.55 * s,
            "front.R": -0.55 * s, "hind.R": -0.55 * s, "mid.L": -0.55 * s}


SPECS["shardback"] = dict(parts=SHARD_PARTS, bones=SHARD_BONES, skin=SHARD_SHELL, sculpt=no_sculpt,
                          dress=shard_dress, props=shard_props, size=1.0, target=(0.0, 0, 0.22), lit=True)
POSES["shardback"] = shard_pose
BOBS["shardback"] = tiny_bob

# ---------------------------------------------------------------- rift warper (The Riftgate)
# A gaunt rift strider (tier 0) that blinks ahead along the lane. A small
# hunched indigo body high up on four long stilt legs, a hooded head with one
# violet eye, a glowing rift slit down its chest and a few rift shards
# floating over its back. Reads tall and spidery next to the low Rift Hound.
WARP_HIDE = "#3a2c5c"
WARP_DARK = "#1e1630"
WARP_CHALK = "#8a7aa8"
WARP_EYE = "#e2b8ff"
WARP_PARTS = [
    ("ell", (0.0, 0, 0.62), (0.2, 0.13, 0.14)),             # hunched body
    ("ell", (-0.16, 0, 0.6), (0.12, 0.1, 0.1)),             # rump
    ("ell", (0.24, 0, 0.72), (0.1, 0.085, 0.09)),           # hooded head
    ("cap", (0.2, 0, 0.78), (0.06, 0, 0.92), 0.06, 0.018),  # hood point, swept back
    ("cap", (-0.22, 0, 0.6), (-0.46, 0, 0.5), 0.05, 0.01),  # wisp tail
    # stilt legs: up and out to a high knee, then a long shin to the ground
    ("cap", (0.12, 0.09, 0.62), (0.22, 0.24, 0.8), 0.04, 0.03),
    ("cap", (0.22, 0.24, 0.8), (0.3, 0.32, 0.02), 0.03, 0.012),
    ("cap", (-0.12, 0.09, 0.62), (-0.22, 0.24, 0.8), 0.04, 0.03),
    ("cap", (-0.22, 0.24, 0.8), (-0.3, 0.32, 0.02), 0.03, 0.012),
]
WARP_BONES = mirror_bones([
    ("hips", None, (-0.2, 0, 0.62), (0.0, 0, 0.62)),
    ("spine", "hips", (0.0, 0, 0.62), (0.18, 0, 0.68)),
    ("head", "spine", (0.18, 0, 0.7), (0.34, 0, 0.72)),
    ("tail", "hips", (-0.22, 0, 0.6), (-0.46, 0, 0.5)),
    ("front_up.L", "spine", (0.12, 0.09, 0.62), (0.22, 0.24, 0.8)),
    ("front_lo.L", "front_up.L", (0.22, 0.24, 0.8), (0.3, 0.32, 0.02)),
    ("hind_up.L", "hips", (-0.12, 0.09, 0.62), (-0.22, 0.24, 0.8)),
    ("hind_lo.L", "hind_up.L", (-0.22, 0.24, 0.8), (-0.3, 0.32, 0.02)),
])


def warp_dress(body, arm):
    paint_faces(body, lambda c, n: n.z < -0.4 and c.z > 0.45, WARP_CHALK)   # pale underside
    paint_faces(body, lambda c, n: c.z < 0.3, WARP_DARK)                    # dark shins
    paint_faces(body, lambda c, n: n.z > 0.5 and c.z > 0.8, WARP_DARK)       # hood crown


def warp_props(arm):
    body = bpy.data.objects["body"]
    # one big eye under the hood
    p, _ = _ray_out(body, (0.6, 0.0, 0.72), (0.24, 0.0, 0.72))
    on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.035, 0.045, 0.035, WARP_EYE, glow=True))
    # the rift slit down its chest
    p, _ = _ray_out(body, (0.6, 0.0, 0.56), (0.0, 0.0, 0.58))
    on_bone(arm, "spine", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.03, 0.035, 0.12, RIFT_GLOW, glow=True))
    # rift shards hanging over the back
    for i, (x, z, h) in enumerate(((0.04, 0.86, 0.09), (-0.1, 0.84, 0.12), (-0.24, 0.8, 0.08))):
        bone = "spine" if x > 0.0 else "hips"
        on_bone(arm, bone, lambda x=x, z=z, h=h, i=i: cone_at((x, 0.0, z), 0.025, h, RIFT_GLOW,
                                                          axis=(-0.3, 0.2 * (1 if i % 2 else -1), 1), n=5, glow=True))
    # needle toes
    for s in (-1, 1):
        for bone, x in (("front_lo", 0.3), ("hind_lo", -0.3)):
            on_bone(arm, "%s.%s" % (bone, "L" if s > 0 else "R"),
                    lambda x=x, s=s: cone_at((x, s * 0.32, 0.03), 0.012, 0.05, WARP_DARK,
                                             axis=(0.2 * (1 if x > 0 else -1), 0, -1), n=5))


def warp_pose(phase):
    """A high stilt walk: diagonal pairs, knees lifting, body barely bobbing."""
    if phase is None:
        return {"head": -0.05, "tail": 0.1}
    s, c = math.sin(phase), math.cos(phase)
    return {
        "spine": 0.03 * c, "head": -0.04 * c, "tail": 0.3 * s,
        "front_up.L": 0.4 * s, "front_lo.L": -0.35 * max(0.0, -c),
        "front_up.R": -0.4 * s, "front_lo.R": -0.35 * max(0.0, c),
        "hind_up.R": 0.4 * s, "hind_lo.R": 0.35 * max(0.0, -c),
        "hind_up.L": -0.4 * s, "hind_lo.L": 0.35 * max(0.0, c),
    }


SPECS["rift_warper"] = dict(parts=WARP_PARTS, bones=WARP_BONES, skin=WARP_HIDE, sculpt=no_sculpt,
                            dress=warp_dress, props=warp_props, size=1.0, target=(0.0, 0, 0.45), lit=True)
POSES["rift_warper"] = warp_pose
BOBS["rift_warper"] = tiny_bob

# ---------------------------------------------------------------- runeling (The Gap)
# A small, round stone critter (tier 0) from the pass: a mossy grey boulder
# of a body on four stubby legs, two blunt horn nubs, amber eyes and a glowing
# amber rune carved on its front. In game an amber ward ring is drawn round
# it that swallows the first hit; the model itself stays friendly and simple,
# since The Gap is the first map.
RUNE_STONE = "#6e685e"
RUNE_STONE_DARK = "#4a453e"
RUNE_MOSS = "#5a7434"
RUNE_AMBER = "#ffb84a"
RUNE_PARTS = [
    ("ell", (0.0, 0, 0.24), (0.22, 0.2, 0.19)),            # boulder body
    ("ell", (0.16, 0, 0.22), (0.1, 0.12, 0.1)),             # brow / face block
    ("ell", (-0.04, 0, 0.37), (0.13, 0.12, 0.06)),          # moss cap
    # four stubby legs
    ("cap", (0.1, 0.12, 0.14), (0.13, 0.15, 0.02), 0.055, 0.045),
    ("cap", (-0.1, 0.12, 0.14), (-0.13, 0.15, 0.02), 0.055, 0.045),
]
RUNE_BONES = mirror_bones([
    ("hips", None, (-0.15, 0, 0.24), (0.0, 0, 0.24)),
    ("spine", "hips", (0.0, 0, 0.24), (0.16, 0, 0.24)),
    ("head", "spine", (0.16, 0, 0.24), (0.27, 0, 0.26)),
    ("front.L", "spine", (0.1, 0.12, 0.14), (0.13, 0.15, 0.02)),
    ("hind.L", "hips", (-0.1, 0.12, 0.14), (-0.13, 0.15, 0.02)),
])


def rune_dress(body, arm):
    paint_faces(body, lambda c, n: c.z > 0.38 and n.z > 0.5, RUNE_MOSS)
    paint_faces(body, lambda c, n: c.z < 0.1, RUNE_STONE_DARK)
    paint_faces(body, lambda c, n: n.z < -0.4 and c.z > 0.1, RUNE_STONE_DARK)


def rune_props(arm):
    body = bpy.data.objects["body"]
    # Amber eyes under the brow.
    for s in (-1, 1):
        p, _ = _ray_out(body, (0.5, s * 0.07, 0.27), (0.1, s * 0.07, 0.27))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.022, 0.02, 0.024, RUNE_AMBER, glow=True))
        # Blunt horn nubs.
        on_bone(arm, "head", lambda s=s: cone_at((0.12, s * 0.1, 0.34), 0.035, 0.09, RUNE_STONE_DARK,
                                                 axis=(0.3, s * 0.5, 1.0), n=6))
    # The rune: a glowing amber mark (a bar and two ticks) on the chest.
    p, _ = _ray_out(body, (0.6, 0.0, 0.17), (0.1, 0.0, 0.17))
    on_bone(arm, "spine", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.016, 0.022, 0.06, RUNE_AMBER, glow=True))
    for s in (-1, 1):
        p, _ = _ray_out(body, (0.6, s * 0.05, 0.2), (0.1, s * 0.05, 0.2))
        on_bone(arm, "spine", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.014, 0.03, 0.016, RUNE_AMBER, glow=True))
    # A few moss tufts and pebbles on the back.
    for (x, y, r) in ((-0.06, 0.06, 0.04), (0.02, -0.07, 0.035), (-0.12, -0.02, 0.03)):
        p, _ = _ray_out(body, (x, y, 0.9), (x, y, 0.2))
        on_bone(arm, "hips", lambda p=p, r=r: ellipsoid(p.x, p.y, p.z, r, r, r * 0.6, RUNE_MOSS))


def rune_pose(phase):
    """A stubby trot: diagonal leg pairs swing together, body rocks a little."""
    if phase is None:
        return {}
    s, c = math.sin(phase), math.cos(phase)
    return {"spine": 0.05 * c, "head": -0.06 * c,
            "front.L": 0.6 * s, "hind.R": 0.6 * s,
            "front.R": -0.6 * s, "hind.L": -0.6 * s}


SPECS["runeling"] = dict(parts=RUNE_PARTS, bones=RUNE_BONES, skin=RUNE_STONE, sculpt=no_sculpt,
                         dress=rune_dress, props=rune_props, size=1.0, target=(0.0, 0, 0.22), lit=True)
POSES["runeling"] = rune_pose
BOBS["runeling"] = tiny_bob


# ---------------------------------------------------------------- mire matriarch (The Mirefen boss)
# The mother of every bog slime (tier 2, The Mirefen's own boss): a huge
# murky dome of bog jelly, half again the slime's size, with a crown of
# gnarled bog-wood roots dripping moss, three glowing marsh-gas eyes, a wide
# drooling maw, old bones sunk in the jelly and slimelet "eggs" glowing in
# its skirt. Phase 2 it spawns slimelets; on death it bursts into two Great
# Bog Slimes. Reuses the slime hop rig (base + top bones).
MATRIARCH_SKIN = "#3f7348"
MATRIARCH_DARK = "#22402a"
MATRIARCH_SHEEN = "#9fd08a"
MATRIARCH_WOOD = "#4a3626"
MATRIARCH_MOSS = "#6f8a3a"
MATRIARCH_PARTS = [
    ("ell", (0.0, 0, 0.3), (0.45, 0.41, 0.31)),       # the great dome
    ("ell", (0.0, 0, 0.09), (0.55, 0.5, 0.09)),       # skirt spreading on the ground
    ("ell", (0.18, 0, 0.24), (0.24, 0.3, 0.19)),      # front bulge (its face)
    ("ell", (-0.04, 0, 0.54), (0.24, 0.21, 0.12)),    # wobbly crown
    ("ell", (-0.24, 0.2, 0.2), (0.16, 0.14, 0.13)),   # side lobes: lumpy, not a ball
    ("ell", (-0.22, -0.22, 0.18), (0.15, 0.13, 0.12)),
]
MATRIARCH_BONES = [
    ("base", None, (-0.3, 0, 0.1), (0.3, 0, 0.1)),
    ("top", "base", (0.0, 0, 0.2), (0.0, 0, 0.66)),
]


def matriarch_dress(body, arm):
    paint_faces(body, lambda c, n: c.z < 0.1, MATRIARCH_DARK)                           # wet skirt
    paint_faces(body, lambda c, n: c.z > 0.5 and c.x < 0.06 and c.y > -0.1, MATRIARCH_SHEEN)  # glossy crown


def matriarch_props(arm):
    # three marsh-gas eyes across the face, the middle one higher and larger
    for (y, z, r) in ((-0.15, 0.44, 0.07), (0.0, 0.5, 0.09), (0.15, 0.44, 0.07)):
        on_bone(arm, "top", lambda y=y, z=z, r=r: (
            ellipsoid(0.34 - abs(y) * 0.35, y, z, r * 0.8, r, r, "#e8ff7a", glow=True),
            ellipsoid(0.34 - abs(y) * 0.35 + r * 0.7, y, z, r * 0.2, r * 0.32, r * 0.62, "#1a2012")))
    on_bone(arm, "base", lambda: (
        ellipsoid(0.42, 0, 0.22, 0.05, 0.2, 0.05, "#16301c"),                               # wide maw
        ellipsoid(0.45, 0.08, 0.15, 0.02, 0.02, 0.05, MATRIARCH_SHEEN),                     # drool
        ellipsoid(0.44, -0.1, 0.16, 0.018, 0.018, 0.04, MATRIARCH_SHEEN)))
    # crown of gnarled bog-wood roots: three branching prongs, moss hanging off
    for (y, lean) in ((0.0, 0.0), (0.14, 0.5), (-0.14, -0.5)):
        def prong(y=y, lean=lean):
            root = (-0.06, y, 0.6)
            tip = (-0.12, y + lean * 0.2, 0.98 if y == 0 else 0.88)
            fork = (-0.02, y + lean * 0.26 + (0.06 if lean >= 0 else -0.06), 0.8)
            mid = ((root[0] + tip[0]) / 2, (root[1] + tip[1]) / 2, (root[2] + tip[2]) / 2)
            return (limb(root, tip, 0.06, 0.018, MATRIARCH_WOOD),
                    limb(mid, fork, 0.034, 0.012, MATRIARCH_WOOD),
                    ellipsoid(mid[0] - 0.02, mid[1], mid[2] - 0.04, 0.035, 0.03, 0.06, MATRIARCH_MOSS))
        on_bone(arm, "top", prong)
    # old bones sunk in the jelly: a skull and a rib on its flank
    on_bone(arm, "base", lambda: (
        ellipsoid(0.1, -0.4, 0.3, 0.06, 0.05, 0.065, "#e6dcc0"),
        ellipsoid(0.15, -0.43, 0.31, 0.014, 0.016, 0.018, "#2a2418"),
        ellipsoid(0.07, -0.445, 0.31, 0.014, 0.016, 0.018, "#2a2418"),
        limb((-0.3, -0.34, 0.32), (-0.1, -0.4, 0.22), 0.018, 0.014, "#e6dcc0")))
    # glowing slimelet eggs in the skirt and gas bubbles on the dome
    for (x, y, z, r) in ((0.3, 0.36, 0.1, 0.05), (-0.2, 0.44, 0.09, 0.045), (0.12, -0.44, 0.1, 0.05),
                         (-0.42, -0.1, 0.1, 0.045), (-0.16, -0.18, 0.5, 0.03), (0.06, 0.28, 0.5, 0.028),
                         (-0.3, 0.06, 0.42, 0.034)):
        on_bone(arm, "top" if z > 0.3 else "base",
                lambda x=x, y=y, z=z, r=r: ellipsoid(x, y, z, r, r, r, SLIME_GLOW, glow=True))
    on_bone(arm, "base", lambda: (ellipsoid(-0.18, -0.3, 0.38, 0.12, 0.1, 0.012, "#3f8a3a"),   # lily pad
                                  ellipsoid(-0.15, -0.28, 0.4, 0.035, 0.035, 0.025, "#f0a8c8")))


def matriarch_bob(arm, phase):
    arm.location.z = 0.05 * abs(math.sin(phase)) if phase is not None else 0.0


SPECS["mire_matriarch_boss"] = dict(parts=MATRIARCH_PARTS, bones=MATRIARCH_BONES, skin=MATRIARCH_SKIN,
                                    sculpt=no_sculpt, dress=matriarch_dress, props=matriarch_props,
                                    size=1.5, target=(0.0, 0, 0.38), lit=True)
POSES["mire_matriarch_boss"] = slime_pose
BOBS["mire_matriarch_boss"] = matriarch_bob


# ---------------------------------------------------------------- cairn ogre (boss)
# The Foothills' own boss (2026-12-21): a hunched hill ogre (~1.55 m) in ruddy
# hide with a leather kilt, a heavy brow, tusks and amber eyes. A cairn of
# stacked field stones is strapped to its back, the top stone glowing with an
# amber rune, and it drags a boulder maul it slams into towers (siege role).
OGRE_SKIN = "#7f7556"
OGRE_BELLY = "#ab9e74"
OGRE_LEATHER = "#5a3e28"
CAIRN_STONE = "#8f8b80"
CAIRN_DARK = "#6c695f"
OGRE_MOSS = "#667a34"
OGRE_GLOW = "#ffb040"
OGRE_PARTS = [
    ("ell", (0.0, 0, 0.72), (0.2, 0.24, 0.14)),
    ("ell", (0.08, 0, 0.92), (0.28, 0.3, 0.24)),             # pot belly
    ("ell", (0.08, 0, 1.12), (0.26, 0.36, 0.2)),
    ("ell", (-0.06, 0, 1.24), (0.22, 0.3, 0.14)),            # hunched back
    ("cap", (0.2, 0, 1.2), (0.32, 0, 1.26), 0.1, 0.09),      # bull neck
    ("ell", (0.39, 0, 1.33), (0.14, 0.135, 0.135)),          # head
    ("ell", (0.46, 0, 1.23), (0.11, 0.12, 0.065)),           # underbite jaw
    ("ell", (0.47, 0, 1.4), (0.065, 0.12, 0.04)),            # heavy brow
    ("ell", (0.06, 0.42, 1.16), (0.15, 0.15, 0.15)),
    ("cap", (0.06, 0.44, 1.12), (0.12, 0.5, 0.84), 0.11, 0.1),
    ("cap", (0.12, 0.5, 0.84), (0.22, 0.52, 0.56), 0.1, 0.12),
    ("ell", (0.25, 0.52, 0.47), (0.12, 0.11, 0.11)),         # big fists
    ("cap", (0.0, 0.15, 0.68), (0.08, 0.19, 0.38), 0.12, 0.1),
    ("cap", (0.08, 0.19, 0.38), (0.02, 0.2, 0.08), 0.09, 0.1),
    ("cap", (0.02, 0.2, 0.05), (0.2, 0.21, 0.05), 0.08, 0.07),
]
OGRE_BONES = biped_bones((0.0, 0, 0.72), ((0.04, 0, 0.92), (0.08, 0, 1.12), (0.16, 0, 1.22)),
                         ((0.28, 0, 1.26), (0.5, 0, 1.3)),
                         (0.06, 0.44, 1.12), (0.12, 0.5, 0.84), (0.22, 0.52, 0.56), (0.28, 0.52, 0.42),
                         (0.0, 0.15, 0.68), (0.08, 0.19, 0.38), (0.02, 0.2, 0.08), (0.22, 0.21, 0.03))


def ogre_dress(body, arm):
    paint_faces(body, lambda c, n: n.x > 0.4 and 0.8 < c.z < 1.05 and abs(c.y) < 0.2, OGRE_BELLY)
    shell(body, arm, "loin", lambda c, n: 0.6 < c.z < 0.82 and abs(c.y) < 0.26, OGRE_LEATHER, push=0.02, thick=0.025)


def ogre_props(arm):
    body = bpy.data.objects["body"]
    for s in (-1, 1):
        side = "L" if s > 0 else "R"
        on_bone(arm, "head", lambda s=s: cone_at((0.53, s * 0.075, 1.25), 0.026, 0.12, "#efe3c2", axis=(0.3, s * 0.15, 1), n=6))
        p, _ = _ray_out(body, (1.0, s * 0.06, 1.35), (0.4, s * 0.06, 1.35))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.02, 0.018, 0.014, OGRE_GLOW, glow=True))
        # flat stone pauldrons with a moss cap
        on_bone(arm, "upper_arm." + side, lambda s=s: (ellipsoid(0.05, s * 0.43, 1.25, 0.17, 0.15, 0.07, CAIRN_STONE),
                                                     ellipsoid(0.02, s * 0.43, 1.3, 0.1, 0.09, 0.03, OGRE_MOSS)))
        on_bone(arm, "forearm." + side, lambda s=s: limb((0.14, s * 0.505, 0.76), (0.18, s * 0.51, 0.66), 0.115, 0.12, OGRE_LEATHER))
    # the cairn strapped to its back: stones getting smaller to the top
    for (x, y, z, rx, ry, rz, col) in ((-0.28, 0.0, 1.14, 0.15, 0.22, 0.12, CAIRN_DARK),
                                       (-0.3, 0.03, 1.33, 0.14, 0.18, 0.1, CAIRN_STONE),
                                       (-0.29, -0.03, 1.5, 0.11, 0.15, 0.09, CAIRN_DARK),
                                       (-0.27, 0.01, 1.65, 0.09, 0.11, 0.075, CAIRN_STONE)):
        on_bone(arm, "chest", lambda x=x, y=y, z=z, rx=rx, ry=ry, rz=rz, col=col: ellipsoid(x, y, z, rx, ry, rz, col))
    on_bone(arm, "chest", lambda: (ellipsoid(-0.19, 0.0, 1.66, 0.012, 0.05, 0.035, OGRE_GLOW, glow=True),   # rune on the top stone
                                   ellipsoid(-0.28, 0.0, 1.74, 0.07, 0.08, 0.025, OGRE_MOSS),
                                   ellipsoid(0.08, 0, 1.17, 0.275, 0.37, 0.03, OGRE_LEATHER)))               # strap round the chest
    # boulder maul in the right fist, its head resting low and forward
    on_bone(arm, "hand.R", lambda: (limb((0.26, -0.52, 0.62), (0.5, -0.56, 0.12), 0.035, 0.04, OGRE_LEATHER),
                                    ellipsoid(0.52, -0.56, 0.12, 0.17, 0.14, 0.13, CAIRN_STONE),
                                    ellipsoid(0.47, -0.56, 0.15, 0.05, 0.15, 0.14, "#4a4640")))             # iron band


SPECS["cairn_ogre_boss"] = dict(parts=OGRE_PARTS, bones=OGRE_BONES, skin=OGRE_SKIN, sculpt=no_sculpt,
                                dress=ogre_dress, props=ogre_props, size=2.1, target=(0.08, 0, 0.85), lit=True)
POSES["cairn_ogre_boss"] = lambda ph: biped_pose(ph, stride=0.42, knee=0.65, arm=0.3, sway=0.06,
                                                 idle={"upper_arm.L": 0.1, "upper_arm.R": 0.1})
BOBS["cairn_ogre_boss"] = heavy_bob


# ---------------------------------------------------------------- boulderback (boss)
# The Narrows' own boss (2026-12-22): the old bull of the Cragcurl herd, about
# twice their size. Same low plated build, but its back has grown into a
# boulder hump studded with field stones and moss, a ridge of jagged slate
# spikes runs from brow to tail, two curled horns sweep back from its head and
# amber light glows from four eyes and the cracks between its plates. In game
# it rolls up into a stone ball under burst damage (curl role, not keyed here).
BOULDER_K = 1.9
BOULDER_SKIN = "#4a3f3a"
BOULDER_BELLY = "#b39a7c"
BOULDER_PLATE = "#5e5c62"
BOULDER_PLATE_DARK = "#3a3840"
BOULDER_RUST = "#b0582c"
BOULDER_MOSS = "#5f7232"
BOULDER_GLOW = "#ff9a30"


def _k(v):
    return tuple(c * BOULDER_K for c in v)


BOULDER_PARTS = [
    ("ell", _k((0.0, 0, 0.26)), _k((0.3, 0.21, 0.2))),           # arched body
    ("ell", _k((-0.22, 0, 0.25)), _k((0.19, 0.19, 0.17))),       # rump
    ("ell", _k((-0.04, 0, 0.36)), _k((0.24, 0.17, 0.14))),       # boulder hump
    ("ell", _k((0.31, 0, 0.2)), _k((0.11, 0.095, 0.09))),        # head
    ("cap", _k((0.37, 0, 0.19)), _k((0.47, 0, 0.14)), 0.06 * BOULDER_K, 0.03 * BOULDER_K),  # blunt snout
    ("cap", _k((0.15, 0.14, 0.2)), _k((0.18, 0.16, 0.04)), 0.065 * BOULDER_K, 0.05 * BOULDER_K),  # front leg
    ("ell", _k((0.21, 0.16, 0.025)), _k((0.065, 0.045, 0.028))),
    ("cap", _k((-0.2, 0.14, 0.2)), _k((-0.2, 0.15, 0.04)), 0.07 * BOULDER_K, 0.052 * BOULDER_K),  # hind leg
    ("ell", _k((-0.17, 0.15, 0.025)), _k((0.065, 0.045, 0.028))),
    ("cap", _k((-0.36, 0, 0.22)), _k((-0.6, 0, 0.07)), 0.095 * BOULDER_K, 0.04 * BOULDER_K),  # club tail
    ("ell", _k((-0.6, 0, 0.07)), _k((0.07, 0.07, 0.06))),        # tail club
]
BOULDER_BONES = mirror_bones([
    ("hips", None, _k((-0.3, 0, 0.24)), _k((0.0, 0, 0.26))),
    ("spine", "hips", _k((0.0, 0, 0.26)), _k((0.25, 0, 0.23))),
    ("head", "spine", _k((0.25, 0, 0.21)), _k((0.48, 0, 0.14))),
    ("tail", "hips", _k((-0.36, 0, 0.22)), _k((-0.62, 0, 0.07))),
    ("front.L", "spine", _k((0.15, 0.14, 0.2)), _k((0.18, 0.16, 0.04))),
    ("hind.L", "hips", _k((-0.2, 0.14, 0.2)), _k((-0.2, 0.15, 0.04))),
])


def boulder_dress(body, arm):
    paint_faces(body, lambda c, n: n.z < -0.4 and c.z > 0.15, BOULDER_BELLY)   # soft underside
    paint_faces(body, lambda c, n: c.z < 0.1, "#2e2824")                        # dark feet


def boulder_props(arm):
    from mathutils import Vector
    body = bpy.data.objects["body"]
    K = BOULDER_K
    # Rows of big slate plates over the back; glowing cracks in a few seams.
    for row, x in enumerate((0.24, 0.15, 0.06, -0.03, -0.12, -0.21, -0.3)):
        for k, a in enumerate((-1.2, -0.62, 0.0, 0.62, 1.2)):
            d = Vector((0.0, math.sin(a), math.cos(a)))
            centre = Vector((x * K, 0.0, 0.26 * K))
            p, _ = _ray_out(body, centre + d * 2.0, centre)
            nrm = Vector((0.25, 0.0, 0.0)) + d
            key = BOULDER_PLATE_DARK if row % 2 else BOULDER_PLATE
            bone = "spine" if x > 0.0 else "hips"
            on_bone(arm, bone, lambda p=p + d * 0.02, nrm=nrm, key=key: _plate(p, nrm, 0.15, 0.17, key))
            if (row * 5 + k) % 6 == 2:
                q = p + d * 0.05
                on_bone(arm, bone, lambda q=q: ellipsoid(q.x, q.y, q.z, 0.04, 0.04, 0.016, BOULDER_RUST))
            if (row * 5 + k) % 4 == 1:
                q = p + d * 0.03
                on_bone(arm, bone, lambda q=q: ellipsoid(q.x, q.y, q.z, 0.07, 0.016, 0.018, BOULDER_GLOW, glow=True))
    # Field stones grown into the hump, moss-capped.
    for (x, y, rx, col) in ((0.02, 0.1, 0.13, "#7d776c"), (-0.14, -0.08, 0.11, "#6b665d"), (-0.02, -0.12, 0.09, "#8a8478")):
        centre = Vector((x * K, 0.0, 0.3 * K))
        d = Vector((0.0, y * 4.0, 1.0)).normalized()
        p, _ = _ray_out(body, centre + d * 2.0, centre)
        on_bone(arm, "hips" if x < 0 else "spine",
                lambda p=p, rx=rx, col=col: (ellipsoid(p.x, p.y, p.z + 0.04, rx, rx * 0.9, rx * 0.75, col),
                                             ellipsoid(p.x - 0.01, p.y, p.z + 0.04 + rx * 0.6, rx * 0.7, rx * 0.6, rx * 0.25, BOULDER_MOSS)))
    # Jagged spike ridge from brow to tail.
    for i, x in enumerate((0.2, 0.08, -0.04, -0.16, -0.28)):
        centre = Vector((x * K, 0.0, 0.3 * K))
        p, _ = _ray_out(body, centre + Vector((0, 0, 2.0)), centre)
        h = (0.3, 0.42, 0.48, 0.38, 0.28)[i]
        on_bone(arm, "spine" if x > 0 else "hips",
                lambda p=p, h=h, i=i: cone_at((p.x, 0.0, p.z - 0.02), 0.085, h, BOULDER_PLATE_DARK if i % 2 else BOULDER_PLATE,
                                              axis=(-0.35, 0, 1), n=5))
    for i, x in enumerate((-0.44, -0.52)):   # tail spikes
        on_bone(arm, "tail", lambda x=x: cone_at((x * K, 0.0, (0.22 - (x + 0.36) * -0.6) * K + 0.06), 0.05, 0.13,
                                                 BOULDER_PLATE_DARK, axis=(-0.5, 0, 1), n=5))
    on_bone(arm, "tail", lambda: _plate(Vector((-0.6 * K, 0.0, 0.07 * K + 0.1)), (0.0, 0.0, 1.0), 0.12, 0.12, BOULDER_PLATE))
    on_bone(arm, "head", lambda: _plate(Vector((0.31 * K, 0.0, 0.29 * K)), (0.4, 0.0, 1.0), 0.17, 0.16, BOULDER_PLATE))  # brow plate
    for s in (-1, 1):
        side = "L" if s > 0 else "R"
        # two curled horns sweeping back and out
        on_bone(arm, "head", lambda s=s: (limb((0.3 * K, s * 0.07 * K, 0.27 * K), (0.2 * K, s * 0.19 * K, 0.36 * K), 0.06, 0.04, "#d8ccb0"),
                                          cone_at((0.2 * K, s * 0.19 * K, 0.36 * K), 0.04, 0.22, "#d8ccb0",
                                                  axis=(-0.6, s * 0.3, -0.5), n=6)))
        # four amber eyes, the upper pair smaller
        for (x, y, z, r) in ((0.62, 0.075, 0.225, 0.022), (0.62, 0.045, 0.255, 0.015)):
            p, _ = _ray_out(body, (x * K, s * y * K, z * K), (0.3 * K, s * y * K, z * K))
            on_bone(arm, "head", lambda p=p, r=r: ellipsoid(p.x, p.y, p.z, r * K, r * K * 0.85, r * K * 0.85, BOULDER_GLOW, glow=True))
        for leg, x in (("front", 0.23), ("hind", -0.15)):
            for dy in (-0.035, 0.0, 0.035):   # digging claws
                on_bone(arm, "%s.%s" % (leg, side),
                        lambda x=x, dy=dy, s=s: cone_at((x * K, s * 0.16 * K + dy, 0.03), 0.02, 0.09, "#e6dcc4",
                                                        axis=(1, 0, -0.35), n=5))


SPECS["boulderback_boss"] = dict(parts=BOULDER_PARTS, bones=BOULDER_BONES, skin=BOULDER_SKIN, sculpt=no_sculpt,
                                 dress=boulder_dress, props=boulder_props, size=2.3, target=(-0.15, 0, 0.5), lit=True)
POSES["boulderback_boss"] = crag_pose
BOBS["boulderback_boss"] = heavy_bob


# ---------------------------------------------------------------- gloamhart (boss)
# The Duskwood's own boss (2026-12-22): a tall shadow stag that walks the
# wood unseen. Ink-dark hide fading to violet, a ragged mane of shadow
# spikes down its neck, antlers like dead branches with pale wisp lights
# caught in their tips, teal ghost-light eyes and a hollow chest that glows
# from inside. In game it is stealthed (towers can't target it unless the
# Hero is close or a Seer's Lantern sees it); not keyed here.
GLOAM_K = 1.45
GLOAM_HIDE = "#2b2740"
GLOAM_DARK = "#15121f"
GLOAM_BELLY = "#4a4266"
GLOAM_ANTLER = "#c9bfa6"
GLOAM_GLOW = "#9af2dc"


def _g(v):
    return tuple(c * GLOAM_K for c in v)


GLOAM_PARTS = [
    ("ell", _g((0.22, 0, 0.78)), _g((0.25, 0.16, 0.2))),           # deep chest
    ("ell", _g((-0.05, 0, 0.78)), _g((0.22, 0.13, 0.15))),         # waist
    ("ell", _g((-0.3, 0, 0.8)), _g((0.17, 0.14, 0.17))),           # haunch
    ("cap", _g((0.3, 0, 0.88)), _g((0.42, 0, 1.12)), 0.11 * GLOAM_K, 0.07 * GLOAM_K),  # neck
    ("ell", _g((0.47, 0, 1.15)), _g((0.11, 0.075, 0.085))),        # skull
    ("cap", _g((0.5, 0, 1.13)), _g((0.67, 0, 1.06)), 0.06 * GLOAM_K, 0.035 * GLOAM_K),  # long muzzle
    ("ell", _g((0.25, 0.1, 0.72)), _g((0.08, 0.05, 0.09))),        # shoulder
    ("cap", _g((0.25, 0.1, 0.7)), _g((0.27, 0.1, 0.38)), 0.06 * GLOAM_K, 0.035 * GLOAM_K),
    ("cap", _g((0.27, 0.1, 0.38)), _g((0.26, 0.1, 0.06)), 0.032 * GLOAM_K, 0.025 * GLOAM_K),
    ("ell", _g((0.28, 0.1, 0.03)), _g((0.04, 0.03, 0.035))),       # front hoof
    ("cap", _g((-0.3, 0.1, 0.8)), _g((-0.22, 0.11, 0.46)), 0.1 * GLOAM_K, 0.05 * GLOAM_K),  # thigh
    ("cap", _g((-0.22, 0.11, 0.46)), _g((-0.36, 0.11, 0.22)), 0.045 * GLOAM_K, 0.03 * GLOAM_K),
    ("cap", _g((-0.36, 0.11, 0.22)), _g((-0.33, 0.11, 0.05)), 0.03 * GLOAM_K, 0.025 * GLOAM_K),
    ("ell", _g((-0.31, 0.11, 0.03)), _g((0.04, 0.03, 0.035))),     # hind hoof
    ("cap", _g((-0.44, 0, 0.88)), _g((-0.56, 0, 0.8)), 0.045 * GLOAM_K, 0.02 * GLOAM_K),  # short tail
]
GLOAM_BONES = mirror_bones([
    ("hips", None, _g((-0.3, 0, 0.8)), _g((-0.05, 0, 0.78))),
    ("spine", "hips", _g((-0.05, 0, 0.78)), _g((0.25, 0, 0.82))),
    ("neck", "spine", _g((0.25, 0, 0.85)), _g((0.43, 0, 1.13))),
    ("head", "neck", _g((0.43, 0, 1.13)), _g((0.67, 0, 1.06))),
    ("tail", "hips", _g((-0.44, 0, 0.88)), _g((-0.56, 0, 0.8))),
    ("upper_front.L", "spine", _g((0.25, 0.1, 0.7)), _g((0.27, 0.1, 0.38))),
    ("lower_front.L", "upper_front.L", _g((0.27, 0.1, 0.38)), _g((0.26, 0.1, 0.06))),
    ("paw_front.L", "lower_front.L", _g((0.26, 0.1, 0.06)), _g((0.32, 0.1, 0.02))),
    ("thigh.L", "hips", _g((-0.3, 0.1, 0.8)), _g((-0.22, 0.11, 0.46))),
    ("hock.L", "thigh.L", _g((-0.22, 0.11, 0.46)), _g((-0.36, 0.11, 0.22))),
    ("paw_hind.L", "hock.L", _g((-0.36, 0.11, 0.22)), _g((-0.3, 0.11, 0.02))),
])


def gloam_dress(body, arm):
    paint_faces(body, lambda c, n: n.z < -0.4 and c.z > 0.5, GLOAM_BELLY)   # violet underside
    paint_faces(body, lambda c, n: c.z < 0.3, GLOAM_DARK)                    # ink-dark legs
    paint_faces(body, lambda c, n: n.z > 0.5 and c.z > 1.1, GLOAM_DARK)      # dark saddle


def gloam_props(arm):
    from mathutils import Vector
    body = bpy.data.objects["body"]
    K = GLOAM_K
    # Ragged mane of shadow spikes down the neck and spine.
    for i, t in enumerate((0.0, 0.15, 0.3, 0.45, 0.6, 0.75, 0.9)):
        x = 0.42 - t * 0.5
        z = 1.12 - t * 0.3
        p, _ = _ray_out(body, (x * K, 0.0, (z + 1.0) * K), (x * K, 0.0, z * K - 0.3))
        h = 0.2 + 0.1 * (1.0 - abs(t - 0.3))
        for s in (-1, 1):
            on_bone(arm, "neck" if t < 0.5 else "spine",
                    lambda p=p, h=h, s=s, i=i: cone_at((p.x, s * 0.03, p.z - 0.02), 0.05, h,
                                                       GLOAM_DARK if i % 2 else GLOAM_HIDE,
                                                       axis=(-0.9, s * 0.35, 0.6), n=5))
    # Hollow chest glowing from inside.
    p, _ = _ray_out(body, (1.2 * K, 0.0, 0.8 * K), (0.2 * K, 0.0, 0.8 * K))
    on_bone(arm, "spine", lambda p=p: ellipsoid(p.x - 0.03, p.y, p.z, 0.06, 0.09, 0.13, GLOAM_GLOW, glow=True))
    for s in (-1, 1):
        side = "L" if s > 0 else "R"
        # teal ghost-light eyes
        p, _ = _ray_out(body, (0.56 * K, s * 0.3 * K, 1.17 * K), (0.56 * K, 0.0, 1.17 * K))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.04, 0.025, 0.025, GLOAM_GLOW, glow=True))
        # long ears
        on_bone(arm, "head", lambda s=s: cone_at((0.44 * K, s * 0.07 * K, 1.2 * K), 0.04, 0.17, GLOAM_HIDE,
                                                 axis=(-0.5, s * 0.9, 0.3), n=6))
        # antlers: a main beam swept up and back, dead-branch tines, wisp tips
        b0 = Vector((0.45 * K, s * 0.05 * K, 1.22 * K))
        b1 = Vector((0.36 * K, s * 0.2 * K, 1.5 * K))
        b2 = Vector((0.22 * K, s * 0.3 * K, 1.78 * K))
        on_bone(arm, "head", lambda b0=b0, b1=b1: limb(b0, b1, 0.06, 0.048, GLOAM_ANTLER))
        on_bone(arm, "head", lambda b1=b1, b2=b2: limb(b1, b2, 0.048, 0.032, GLOAM_ANTLER))
        tips = [b2]
        for (base, ax, h) in ((b0.lerp(b1, 0.5), (0.8, s * 0.3, 0.6), 0.22),
                              (b1, (0.6, s * 0.2, 0.9), 0.3),
                              (b1.lerp(b2, 0.55), (0.3, s * 0.6, 0.8), 0.26),
                              (b1.lerp(b2, 0.3), (-0.6, s * 0.4, 0.8), 0.22)):
            on_bone(arm, "head", lambda base=base, ax=ax, h=h: cone_at(tuple(base), 0.04, h, GLOAM_ANTLER,
                                                                       axis=ax, n=5))
            tips.append(base + Vector(ax).normalized() * h)
        for q in tips:
            on_bone(arm, "head", lambda q=q: ellipsoid(q.x, q.y, q.z, 0.075, 0.075, 0.075, GLOAM_GLOW, glow=True))
        # wisps trailing off the haunch
        for (x, z, r) in ((-0.42, 0.95, 0.07), (-0.52, 1.04, 0.055), (-0.36, 1.06, 0.045)):
            on_bone(arm, "hips", lambda x=x, z=z, r=r, s=s: ellipsoid(x * K, s * 0.12 * K, z * K, r, r, r,
                                                                      GLOAM_GLOW, glow=True))


SPECS["gloamhart_boss"] = dict(parts=GLOAM_PARTS, bones=GLOAM_BONES, skin=GLOAM_HIDE, sculpt=no_sculpt,
                               dress=gloam_dress, props=gloam_props, size=3.6, target=(0.0, 0, 1.25), lit=True)
POSES["gloamhart_boss"] = hound_pose
BOBS["gloamhart_boss"] = heavy_bob


# ---------------------------------------------------------------- sporemaw (boss)
# The Coilmarsh's own boss (2026-12-22): a huge old bog toad on the Bog
# Lurker's build (x2.1) whose back has rotted into a garden of rust-capped
# fungus with pale gills and spots, glowing spore sacs swelling between them.
# A wide toothy maw, four sickly-green eyes on top of the head. In game it
# dives under the mud every few seconds (burrow role) and hatches Spore
# Skitterlings when enraged; not keyed here.
SPORE_K = 2.1
SPORE_SKIN = "#3d5636"
SPORE_BELLY = "#a89a68"
SPORE_DARK = "#26361f"
SPORE_CAP = "#b5582e"
SPORE_CAP_DARK = "#7e3a22"
SPORE_GILL = "#e6d7a0"
SPORE_GLOW = "#c6f25a"


def _s(v):
    return tuple(c * SPORE_K for c in v)


SPORE_PARTS = [(p[0], _s(p[1]), _s(p[2])) if p[0] == "ell" else
               (p[0], _s(p[1]), _s(p[2]), p[3] * SPORE_K, p[4] * SPORE_K) for p in LURKER_PARTS] + [
    ("ell", _s((-0.08, 0, 0.52)), _s((0.26, 0.19, 0.1))),        # broader, rotting hump
]
SPORE_BONES = [(n, par, _s(a), _s(b)) for (n, par, a, b) in LURKER_BONES]


def spore_dress(body, arm):
    paint_faces(body, lambda c, n: n.z < -0.4 and c.z > 0.3, SPORE_BELLY)
    paint_faces(body, lambda c, n: n.z > 0.6 and ((c.x * 6.0) % 2.0 < 0.6) and abs(c.y) > 0.1, SPORE_DARK)  # mottling
    paint_faces(body, lambda c, n: c.z < 0.12, SPORE_DARK)                                                # muddy feet


def _mushroom(base, up, h, r, cap, spots):
    """A stalk from `base` along `up`, a domed cap with pale gills and spots."""
    from mathutils import Vector
    up = Vector(up).normalized()
    top = Vector(base) + up * h
    parts = [limb(tuple(base), tuple(top), r * 0.35, r * 0.28, SPORE_GILL),
             ellipsoid(top.x, top.y, top.z - r * 0.05, r * 0.95, r * 0.95, r * 0.18, SPORE_GILL),
             ellipsoid(top.x, top.y, top.z + r * 0.08, r, r, r * 0.45, cap)]
    for k in range(spots):
        a = k * 2.4
        q = top + Vector((math.cos(a) * r * 0.55, math.sin(a) * r * 0.55, r * 0.33))
        parts.append(ellipsoid(q.x, q.y, q.z, r * 0.14, r * 0.14, r * 0.08, SPORE_GILL))
    return tuple(parts)


def spore_props(arm):
    from mathutils import Vector
    body = bpy.data.objects["body"]
    K = SPORE_K
    # The fungal garden: big caps up the hump, smaller ones around them.
    for (x, y, h, r, cap) in ((-0.06, 0.0, 0.34, 0.2, SPORE_CAP), (0.1, 0.09, 0.22, 0.13, SPORE_CAP_DARK),
                              (-0.2, -0.1, 0.24, 0.14, SPORE_CAP_DARK), (0.12, -0.11, 0.17, 0.1, SPORE_CAP),
                              (-0.24, 0.1, 0.16, 0.09, SPORE_CAP), (0.02, -0.15, 0.13, 0.08, SPORE_CAP),
                              (-0.32, -0.02, 0.12, 0.07, SPORE_CAP_DARK)):
        centre = Vector((x * K, 0.0, 0.4 * K))
        d = Vector((0.0, y * 5.0, 1.0)).normalized()
        p, _ = _ray_out(body, centre + d * 3.0, centre)
        on_bone(arm, "spine" if x > 0.0 else "hips",
                lambda p=p, d=d, h=h, r=r, cap=cap: _mushroom(p - d * 0.03, d + Vector((0, 0, 0.6)), h * 1.25, r * 1.3, cap, 5))
    # Glowing spore sacs swelling between the caps and down the flanks.
    for (x, y, z, r) in ((0.04, 0.16, 0.5, 0.07), (-0.14, -0.17, 0.48, 0.08), (-0.3, 0.14, 0.44, 0.06),
                         (0.18, -0.06, 0.55, 0.05), (-0.1, 0.2, 0.42, 0.055), (0.22, 0.17, 0.46, 0.05)):
        p, _ = _ray_out(body, (x * K, y * K * 4.0, z * K + 1.0), (x * K, 0.0, 0.38 * K))
        p = p + (p - Vector((x * K, 0.0, 0.38 * K))).normalized() * r * 1.2   # swell out of the skin
        r *= 1.6
        on_bone(arm, "spine" if x > 0.0 else "hips",
                lambda p=p, r=r: ellipsoid(p.x, p.y, p.z, r, r, r * 0.85, SPORE_GLOW, glow=True))
    for s in (-1, 1):
        side = "L" if s > 0 else "R"
        # four sickly-green eyes on top of the head, the back pair smaller
        for (x, y, r) in ((0.52, 0.11, 0.05), (0.44, 0.07, 0.035)):
            p, _ = _ray_out(body, (x * K, s * y * K, 2.5), (x * K, s * y * K, 0.3))
            on_bone(arm, "head", lambda p=p, r=r: (
                ellipsoid(p.x, p.y, p.z + r * K * 0.3, r * K * 1.1, r * K * 1.1, r * K, SPORE_SKIN),
                ellipsoid(p.x + r * K * 0.45, p.y, p.z + r * K * 0.55, r * K * 0.75, r * K * 0.8, r * K * 0.7,
                          SPORE_GLOW, glow=True),
                ellipsoid(p.x + r * K * 1.0, p.y, p.z + r * K * 0.6, r * K * 0.2, r * K * 0.3, r * K * 0.45,
                          "#141008")))
        # webbed claws
        for bone, x in (("paw_front", 0.53), ("paw_hind", 0.1)):
            for dy in (-0.05, 0.0, 0.05):
                on_bone(arm, "%s.%s" % (bone, side),
                        lambda x=x, dy=dy, s=s: cone_at((x * K, s * 0.31 * K + dy, 0.04), 0.025, 0.1, "#d8d0a8",
                                                        axis=(1, 0, -0.2), n=5))
    # a wide maw: a row of crooked teeth along the jaw
    for dy in (-0.13, -0.08, -0.03, 0.03, 0.08, 0.13):
        on_bone(arm, "head", lambda dy=dy: cone_at((0.64 * K, dy * K, 0.45 * K), 0.05, 0.16 + abs(dy) * 0.3,
                                                   "#ece2c4", axis=(0.25, 0, -1), n=5))
    # drooping moss beard under the chin
    for dy in (-0.08, 0.0, 0.08):
        on_bone(arm, "head", lambda dy=dy: cone_at((0.56 * K, dy * K, 0.38 * K), 0.07, 0.26, "#5d7a2e",
                                                   axis=(0, 0, -1), n=5))


SPECS["sporemaw_boss"] = dict(parts=SPORE_PARTS, bones=SPORE_BONES, skin=SPORE_SKIN, sculpt=no_sculpt,
                              dress=spore_dress, props=spore_props, size=2.8, target=(0.0, 0, 0.75), lit=True,
                              voxel=0.009 * SPORE_K)   # same density as the Bog Lurker
POSES["sporemaw_boss"] = lurker_pose
BOBS["sporemaw_boss"] = heavy_bob


# ---------------------------------------------------------------- hollowbark elder (boss)
# The Hollow's own boss (2026-12-22): the oldest Forest Troll, so old it has
# half turned into a tree. The troll build (scaled up in game), but its hide is
# grey-brown bark, a crown of dead branches grows from its shoulders with a
# few autumn leaf clumps and pale spirit lanterns hanging from the twigs, a
# long moss beard hangs from its jaw and it leans on a twisted root staff
# tipped with a spirit light. Necromancer role: it calls fallen monsters back
# up, so the spirit glow (pale green) is its accent colour.
ELDER_BARK = "#6a5a48"
ELDER_DARK = "#3e3228"
ELDER_MOSS = "#4a6a28"
ELDER_LEAF = "#c08a2e"
ELDER_LEAF_DARK = "#8a5a22"
ELDER_GLOW = "#a8ffc0"


def elder_dress(body, arm):
    paint_faces(body, lambda c, n: n.z < -0.5 and c.z > 0.85, "#8a7a62")     # paler underside
    paint_faces(body, lambda c, n: n.x < -0.5 and c.z > 0.9, ELDER_DARK)     # deep bark on the back
    shell(body, arm, "loin", lambda c, n: 0.66 < c.z < 0.86 and abs(c.y) < 0.24, ELDER_MOSS, push=0.02, thick=0.025)


def elder_props(arm):
    body = bpy.data.objects["body"]
    for s in (-1, 1):
        side = "L" if s > 0 else "R"
        # glowing spirit eyes under a heavy bark brow
        p, _ = _ray_out(body, (1.0, s * 0.05, 1.42), (0.4, s * 0.05, 1.42))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.024, 0.02, 0.018, ELDER_GLOW, glow=True))
        on_bone(arm, "head", lambda s=s: ellipsoid(0.49, s * 0.06, 1.45, 0.05, 0.065, 0.022, ELDER_DARK))
        # tusks
        on_bone(arm, "head", lambda s=s: cone_at((0.52, s * 0.06, 1.27), 0.02, 0.09, "#e6dcbc", axis=(0.3, s * 0.2, 1), n=6))
        # bark plates on the shoulders and forearms
        on_bone(arm, "upper_arm." + side, lambda s=s: ellipsoid(0.12, s * 0.34, 1.3, 0.13, 0.12, 0.06, ELDER_DARK))
        on_bone(arm, "forearm." + side, lambda s=s: limb((0.17, s * 0.425, 0.88), (0.21, s * 0.435, 0.7), 0.085, 0.09, ELDER_DARK))
        # the branch crown: two big forks per side rising from the shoulders
        for (bx, by, bz, ax, ay, az, h) in ((0.02, 0.22, 1.36, -0.25, 0.45, 1.0, 0.62),
                                            (-0.1, 0.12, 1.36, -0.55, 0.2, 1.0, 0.52)):
            tip = (bx + ax * h * 0.75, s * (by + ay * h * 0.75), bz + az * h * 0.75)
            on_bone(arm, "chest", lambda bx=bx, by=by, bz=bz, tip=tip, s=s: limb((bx, s * by, bz), tip, 0.045, 0.018, ELDER_BARK))
            for (tx, ty, tz) in ((0.18, 0.2, 0.22), (-0.2, 0.12, 0.2)):
                end = (tip[0] + tx, tip[1] + s * ty, tip[2] + tz)
                on_bone(arm, "chest", lambda tip=tip, end=end: limb(tip, end, 0.018, 0.008, ELDER_BARK))
            # an autumn leaf clump on each fork, and a spirit lantern hanging under it
            for (lx, ly, lz, lr, col) in ((0.0, 0.0, 0.06, 0.15, ELDER_LEAF), (-0.08, 0.07, 0.12, 0.11, ELDER_LEAF_DARK),
                                          (0.07, -0.06, 0.13, 0.1, ELDER_LEAF), (0.1, 0.12, 0.2, 0.08, ELDER_LEAF_DARK),
                                          (-0.12, -0.1, 0.22, 0.08, ELDER_LEAF)):
                on_bone(arm, "chest", lambda tip=tip, lx=lx, ly=ly, lz=lz, lr=lr, col=col, s=s:
                        ellipsoid(tip[0] + lx, tip[1] + s * ly, tip[2] + lz, lr, lr, lr * 0.7, col))
            on_bone(arm, "chest", lambda tip=tip: (limb((tip[0] + 0.06, tip[1], tip[2] - 0.02), (tip[0] + 0.06, tip[1], tip[2] - 0.12), 0.004, 0.004, ELDER_DARK),
                                                   ellipsoid(tip[0] + 0.06, tip[1], tip[2] - 0.17, 0.05, 0.05, 0.065, ELDER_GLOW, glow=True)))
    # moss mats on the back and a long moss beard
    for dx, dz, r in ((0.0, 1.4, 0.12), (-0.1, 1.3, 0.1)):
        on_bone(arm, "chest", lambda dx=dx, dz=dz, r=r: ellipsoid(dx, 0, dz, r, r * 1.6, r * 0.45, ELDER_MOSS))
    for dy in (-0.06, 0.0, 0.06):
        on_bone(arm, "head", lambda dy=dy: cone_at((0.5, dy, 1.24), 0.05, 0.3, ELDER_MOSS, axis=(0.1, 0, -1), n=5))
    # twisted root staff in the right hand, a spirit light at its top
    on_bone(arm, "hand.R", lambda: (limb((0.36, -0.46, 0.04), (0.3, -0.44, 0.62), 0.045, 0.04, ELDER_BARK),
                                    limb((0.3, -0.44, 0.62), (0.34, -0.42, 0.98), 0.04, 0.032, ELDER_BARK),
                                    limb((0.34, -0.42, 0.98), (0.4, -0.38, 1.05), 0.02, 0.012, ELDER_BARK),
                                    limb((0.34, -0.42, 0.98), (0.28, -0.48, 1.06), 0.02, 0.012, ELDER_BARK),
                                    ellipsoid(0.34, -0.43, 1.07, 0.08, 0.08, 0.09, ELDER_GLOW, glow=True)))
    # the hollow in its chest: a dark knot-hole with a spirit light inside
    p, _ = _ray_out(body, (1.0, 0.0, 1.12), (0.0, 0.0, 1.12))
    on_bone(arm, "chest", lambda p=p: (ellipsoid(p.x, p.y, p.z, 0.03, 0.11, 0.13, ELDER_DARK),
                                       ellipsoid(p.x + 0.015, p.y, p.z, 0.025, 0.07, 0.085, ELDER_GLOW, glow=True)))


SPECS["hollowbark_elder_boss"] = dict(parts=TROLL_PARTS, bones=TROLL_BONES, skin=ELDER_BARK, sculpt=no_sculpt,
                                      dress=elder_dress, props=elder_props, size=2.7, target=(0.05, 0, 1.0), lit=True)
POSES["hollowbark_elder_boss"] = lambda ph: biped_pose(ph, stride=0.4, knee=0.7, arm=0.25, sway=0.05)
BOBS["hollowbark_elder_boss"] = heavy_bob


# ---------------------------------------------------------------- pyrewing (boss)
# The Ashfields' own boss (2026-12-22): a great ember moth, the queen the
# ashwing swarms rise from. The moth build (scaled up in game, flying), its
# wings charred black with glowing ember veins and burning eye-spots, a crown
# of flame-tipped antlers on its head, a shaggy ash mane round the thorax and
# a smouldering abdomen tip. Haste role: its wingbeats fan the flames and
# speed up every monster around it, so ember orange is its accent colour.
PYRE_FUR = "#4a3e38"
PYRE_WING = "#2e2622"
PYRE_HIND = "#3a2e28"
PYRE_EMBER = "#ff8a2a"
PYRE_HOT = "#ffd060"
PYRE_ASH = "#8a8078"


def _vein(p0, p1, w, z_lift, key):
    """A thin flat glowing strip from p0 to p1 lying on a wing."""
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    ln = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / ln * w, dx / ln * w
    pts = [(p0[0] + nx, p0[1] + ny, p0[2] + z_lift), (p1[0] + nx * 0.3, p1[1] + ny * 0.3, p1[2] + z_lift),
           (p1[0] - nx * 0.3, p1[1] - ny * 0.3, p1[2] + z_lift), (p0[0] - nx, p0[1] - ny, p0[2] + z_lift)]
    return poly(pts, key, glow=True)


def pyrewing_props(arm):
    moth_props(arm, wing=PYRE_WING, hind=PYRE_HIND, ember=PYRE_HOT, collar=PYRE_ASH)
    for s in (-1, 1):
        side = "L" if s > 0 else "R"
        fore = [((0.05, 0.08, 0.585), (0.2, 0.27, 0.605)), ((0.05, 0.08, 0.585), (0.13, 0.47, 0.62)),
                ((0.03, 0.08, 0.582), (-0.03, 0.43, 0.6)), ((0.2, 0.27, 0.605), (0.13, 0.47, 0.62))]
        for p0, p1 in fore:
            on_bone(arm, "wing_f." + side, lambda p0=p0, p1=p1, s=s: _vein(
                (p0[0], s * p0[1], p0[2]), (p1[0], s * p1[1], p1[2]), 0.012, 0.009, PYRE_EMBER))
        hind = [((-0.05, 0.08, 0.565), (-0.18, 0.35, 0.545)), ((-0.05, 0.08, 0.565), (-0.25, 0.18, 0.535))]
        for p0, p1 in hind:
            on_bone(arm, "wing_b." + side, lambda p0=p0, p1=p1, s=s: _vein(
                (p0[0], s * p0[1], p0[2]), (p1[0], s * p1[1], p1[2]), 0.01, 0.009, PYRE_EMBER))
        # flame-tipped antlers: a dark tine with a glowing tip, swept back
        for i, (ay, az, h) in enumerate(((0.6, 0.8, 0.2), (1.2, 0.5, 0.16), (0.25, 1.0, 0.14))):
            base = (0.15 - 0.03 * i, s * (0.03 + 0.012 * i), 0.6)
            ax = (-0.4, s * ay, az)
            ln = math.sqrt(ax[0] ** 2 + ax[1] ** 2 + ax[2] ** 2)
            tip = tuple(base[k] + ax[k] / ln * h for k in range(3))
            on_bone(arm, "head", lambda base=base, ax=ax, h=h, tip=tip: (
                cone_at(base, 0.014, h, "#2a201c", axis=ax, n=5),
                ellipsoid(tip[0], tip[1], tip[2], 0.011, 0.011, 0.018, PYRE_HOT, glow=True)))
        # shaggy ash mane tufts round the thorax
        for x, y, z in ((0.08, 0.07, 0.6), (0.0, 0.085, 0.6), (-0.06, 0.07, 0.58), (0.05, 0.06, 0.52)):
            on_bone(arm, "body", lambda x=x, y=y, z=z, s=s: ellipsoid(x, s * y, z, 0.05, 0.04, 0.045, PYRE_ASH))
    on_bone(arm, "head", lambda: ellipsoid(0.17, 0, 0.6, 0.02, 0.05, 0.015, PYRE_EMBER, glow=True))  # brow flame
    on_bone(arm, "abdomen", lambda: (
        ellipsoid(-0.29, 0, 0.49, 0.04, 0.035, 0.035, PYRE_EMBER, glow=True),                 # smouldering tip
        ellipsoid(-0.2, 0, 0.515, 0.03, 0.065, 0.02, PYRE_EMBER, glow=True),                  # ember bands
        ellipsoid(-0.11, 0, 0.535, 0.03, 0.075, 0.02, PYRE_EMBER, glow=True),
        cone_at((-0.31, 0, 0.49), 0.03, 0.09, PYRE_HOT, axis=(-0.6, 0, 0.8), n=6, glow=True)))  # flame lick


SPECS["pyrewing_boss"] = dict(parts=MOTH_PARTS, bones=MOTH_BONES, skin=PYRE_FUR, sculpt=no_sculpt,
                              dress=no_dress, props=pyrewing_props, size=1.3, target=(0.0, 0, 0.5), lit=True)
POSES["pyrewing_boss"] = moth_pose
BOBS["pyrewing_boss"] = moth_bob


# ---------------------------------------------------------------- warren queen (boss)
# The Broodwarrens' own boss (2026-12-22): the queen the brood sacs come from.
# A six-legged chitin bug with a plated thorax, a crown of bone horns, heavy
# mandibles and four glowing eyes, dragging a huge swollen egg abdomen behind
# it: eggs press through the skin and some glow, rust-capped fungus grows on
# the abdomen's back, and a glowing ovipositor at the tail drops the sacs she
# lays on the lane. Egg-layer role (a ground carrier), so the egg pink glow is
# its accent colour.
QUEEN_CHITIN = "#4a2a3a"
QUEEN_PLATE = "#6a3a50"
QUEEN_BELLY = "#b0607e"
QUEEN_BONE = "#e0d0a8"
_wq_parts, _wq_bones = bug_legs([(0.34, 0.1), (0.22, 0.12), (0.1, 0.11)], 0.36, 0.34, (0.22, 0.04, -0.16))
_wq_parts = [(k, a, b, r0 * 1.9, r1 * 1.9) for k, a, b, r0, r1 in _wq_parts]   # sturdier legs for her bulk
QUEEN_PARTS = [
    ("ell", (0.22, 0, 0.36), (0.2, 0.15, 0.13)),             # thorax
    ("ell", (0.44, 0, 0.36), (0.1, 0.11, 0.09)),             # head
    ("ell", (0.02, 0, 0.36), (0.09, 0.1, 0.09)),             # waist
    ("ell", (-0.32, 0, 0.36), (0.34, 0.27, 0.25)),           # egg abdomen
    ("ell", (-0.62, 0, 0.3), (0.08, 0.08, 0.07)),            # ovipositor base
] + _wq_parts
QUEEN_BONES = mirror_bones([("abdomen", None, (-0.6, 0, 0.32), (0.0, 0, 0.36)),
                            ("body", "abdomen", (0.0, 0, 0.36), (0.38, 0, 0.36)),
                            ("head", "body", (0.38, 0, 0.36), (0.56, 0, 0.34))] + _wq_bones)


def queen_dress(body, arm):
    paint_faces(body, lambda c, n: c.x < -0.04 and c.z < 0.3, QUEEN_BELLY)                   # pale egg belly
    paint_faces(body, lambda c, n: c.x < -0.04 and c.z > 0.4 and (c.x * 8) % 1.0 < 0.16, "#7a3050")  # bands


def queen_props(arm):
    import random
    rng = random.Random(11)
    body = bpy.data.objects["body"]
    for i in range(30):  # eggs pressing through the abdomen, every third glowing
        a, b = rng.uniform(0, math.tau), rng.uniform(0.4, 1.9)
        d = (math.cos(a) * math.sin(b), math.sin(a) * math.sin(b), math.cos(b))
        p, _ = _ray_out(body, (-0.32 + d[0] * 0.9, d[1] * 0.9, 0.36 + d[2] * 0.9), (-0.32, 0, 0.36))
        r = rng.uniform(0.04, 0.065)
        glow = i % 3 == 0
        on_bone(arm, "abdomen", lambda p=p, r=r, glow=glow: ellipsoid(
            p.x, p.y, p.z, r, r, r * 0.8, SAC_GLOW if glow else SAC_LIGHT, glow=glow))
    for x, y, h in ((-0.2, 0.08, 0.1), (-0.38, -0.1, 0.08), (-0.28, -0.02, 0.12)):  # fungus on her back
        on_bone(arm, "abdomen", lambda x=x, y=y, h=h: (
            cone_at((x, y, 0.56), 0.015, h, "#e8dcc0", n=6),
            ellipsoid(x, y, 0.56 + h, 0.07, 0.07, 0.03, "#b0502a"),
            ellipsoid(x + 0.02, y + 0.02, 0.58 + h, 0.015, 0.015, 0.008, "#f4ead0")))
    on_bone(arm, "abdomen", lambda: (
        cone_at((-0.64, 0, 0.3), 0.08, 0.2, QUEEN_BELLY, axis=(-0.8, 0, -0.6), n=8),          # ovipositor
        ellipsoid(-0.8, 0, 0.17, 0.07, 0.07, 0.06, SAC_GLOW, glow=True)))                      # egg about to drop
    for x in (0.3, 0.2, 0.1):  # dorsal plates down the thorax
        on_bone(arm, "body", lambda x=x: ellipsoid(x, 0, 0.47, 0.07, 0.11, 0.035, QUEEN_PLATE))
    for s in (-1, 1):
        for i, (ay, h) in enumerate(((0.3, 0.32), (0.7, 0.24), (1.2, 0.17))):  # bone horn crown
            base = (0.42 - 0.035 * i, s * (0.03 + 0.03 * i), 0.42)
            on_bone(arm, "head", lambda base=base, ay=ay, h=h, s=s: cone_at(
                base, 0.04, h, QUEEN_BONE, axis=(-0.6, s * ay, 1.0), n=6))
        on_bone(arm, "head", lambda s=s: (
            cone_at((0.5, s * 0.07, 0.3), 0.04, 0.2, QUEEN_BONE, axis=(1.0, -s * 0.5, -0.3), n=6),   # mandible
            ellipsoid(0.51, s * 0.055, 0.4, 0.028, 0.028, 0.028, "#ffe060", glow=True),                # eyes
            ellipsoid(0.48, s * 0.09, 0.37, 0.022, 0.022, 0.022, "#ffe060", glow=True)))


SPECS["warren_queen_boss"] = dict(parts=QUEEN_PARTS, bones=QUEEN_BONES, skin=QUEEN_CHITIN, sculpt=no_sculpt,
                                  dress=queen_dress, props=queen_props, size=1.6, target=(-0.1, 0, 0.35),
                                  lit=True, voxel=0.011)
POSES["warren_queen_boss"] = bug_pose(3, swing=0.3, lift=0.3)
BOBS["warren_queen_boss"] = heavy_bob


# ---------------------------------------------------------------- prismhorn (boss)
# The Shardplain's own boss (2026-12-22): the old matriarch of the Shardback
# beds, a great geode beetle. The shardback build (scaled up in game), its
# shell split open along the ridge into a forest of tall aqua and violet
# crystals, a single huge crystal horn on its head, four glowing eyes, crystal
# spurs on its legs and glowing seams down its flanks. Shardback role: under
# rapid fire it grows more crystals (drawn round it in game); one heavy blow
# shatters them.
PRISM_SHELL = "#352c40"
PRISM_VIOLET = "#b48cff"


def prism_props(arm):
    from mathutils import Vector
    body = bpy.data.objects["body"]
    # Crown: three rows of crystals, the ridge row tallest, the outer rows
    # leaning out; every few a violet one for depth.
    rows = []
    for i, x in enumerate((0.2, 0.1, 0.0, -0.1, -0.2)):
        rows.append((x, 0.0, (0.26, 0.34, 0.38, 0.32, 0.22)[i]))
        for s in (-1, 1):
            rows.append((x + 0.03, s * 0.55, (0.16, 0.22, 0.24, 0.2, 0.14)[i]))
            rows.append((x - 0.02, s * 1.0, (0.1, 0.13, 0.14, 0.12, 0.09)[i]))
    for j, (x, a, h) in enumerate(rows):
        d = Vector((0.0, math.sin(a), math.cos(a)))
        centre = Vector((x, 0.0, 0.18))
        p, _ = _ray_out(body, centre + d * 1.0, centre)
        lean = Vector((-0.2, 0.0, 0.0)) + d * 1.3
        key = PRISM_VIOLET if j % 4 == 1 else (SHARD_CRYSTAL if h >= 0.16 else SHARD_CRYSTAL_DEEP)
        bone = "spine" if x > 0.05 else "hips"
        on_bone(arm, bone, lambda p=p - d * 0.012, h=h, lean=lean, key=key:
                cone_at((p.x, p.y, p.z), 0.05 if h > 0.2 else 0.035, h, key, axis=tuple(lean), n=5))
        on_bone(arm, bone, lambda p=p: ellipsoid(p.x, p.y, p.z, 0.035, 0.035, 0.014, SHARD_CRYSTAL, glow=True))
    for s in (-1, 1):
        # four eyes
        for (y, z, r) in ((0.04, 0.18, 0.017), (0.065, 0.145, 0.013)):
            p, _ = _ray_out(body, (0.6, s * y, z), (0.36, s * y, z))
            on_bone(arm, "head", lambda p=p, r=r: ellipsoid(p.x, p.y, p.z, r, r, r, "#c8fff8", glow=True))
        on_bone(arm, "head", lambda s=s: cone_at((0.45, s * 0.06, 0.12), 0.01, 0.07, "#d8d0e0",
                                                 axis=(1, s * 0.6, -0.4), n=5))   # mandibles
        # crystal spurs on the legs
        for bone, base in (("front.", (0.22, 0.24, 0.07)), ("mid.", (0.0, 0.27, 0.07)),
                           ("hind.", (-0.24, 0.24, 0.07))):
            on_bone(arm, bone + ("L" if s > 0 else "R"), lambda base=base, s=s: cone_at(
                (base[0], s * base[1], base[2]), 0.018, 0.08, SHARD_CRYSTAL_DEEP, axis=(0, s * 0.5, 1), n=5))
    # the great horn: one long crystal sweeping up from the brow
    on_bone(arm, "head", lambda: (
        cone_at((0.44, 0, 0.2), 0.055, 0.26, SHARD_CRYSTAL, axis=(0.7, 0, 1.0), n=6),
        cone_at((0.42, 0.04, 0.2), 0.03, 0.14, PRISM_VIOLET, axis=(0.5, 0.6, 1.0), n=5),
        cone_at((0.42, -0.04, 0.2), 0.03, 0.14, PRISM_VIOLET, axis=(0.5, -0.6, 1.0), n=5),
        ellipsoid(0.44, 0, 0.21, 0.04, 0.045, 0.02, SHARD_CRYSTAL, glow=True)))


SPECS["prismhorn_boss"] = dict(parts=SHARD_PARTS, bones=SHARD_BONES, skin=PRISM_SHELL, sculpt=no_sculpt,
                               dress=shard_dress, props=prism_props, size=1.3, target=(0.05, 0, 0.25), lit=True)
POSES["prismhorn_boss"] = shard_pose
BOBS["prismhorn_boss"] = heavy_bob


# ---------------------------------------------------------------- twinhead warden (boss)
# The Twinpass's own boss (2026-12-22): a two-headed mountain ogre that holds
# the pass. Slate hide and two heads on their own necks (the near one clay red
# and bald with amber eyes and a nose ring, the far one in a horned iron helm
# with ice blue eyes), tusks on both. It carries a slab torn from the pass gate as a
# shield (iron bands, a blue chevron like the Shieldbearer's guard pip) and an
# iron-bound log club. Roles: guards the monsters behind it and charges.
TWIN_SKIN = "#6f7480"
TWIN_BELLY = "#9a9ca3"
TWIN_LEATHER = "#4b3626"
TWIN_IRON = "#4a4d55"
TWIN_WOOD = "#7a5232"
TWIN_WOOD_DARK = "#553620"
TWIN_AMBER = "#ffb040"
TWIN_ICE = "#8fe8ff"
TWIN_CLAY = "#7d4a3a"
TWIN_HEAD_Y = 0.25
TWIN_PARTS = OGRE_PARTS[:3] + [
    ("ell", (-0.05, 0, 1.2), (0.2, 0.3, 0.12)),                   # flat shoulders, no hump
    ("cap", (0.12, 0.13, 1.2), (0.27, TWIN_HEAD_Y, 1.48), 0.11, 0.085),   # necks (mirrored)
    ("ell", (0.34, TWIN_HEAD_Y, 1.6), (0.145, 0.135, 0.145)),     # heads
    ("ell", (0.43, TWIN_HEAD_Y, 1.49), (0.11, 0.11, 0.065)),      # underbite jaws
    ("ell", (0.43, TWIN_HEAD_Y, 1.67), (0.065, 0.11, 0.045)),     # brows
] + OGRE_PARTS[8:]
TWIN_BONES = biped_bones((0.0, 0, 0.72), ((0.04, 0, 0.92), (0.08, 0, 1.12), (0.14, 0, 1.24)),
                         ((0.24, 0, 1.4), (0.5, 0, 1.55)),
                         (0.06, 0.44, 1.12), (0.12, 0.5, 0.84), (0.22, 0.52, 0.56), (0.28, 0.52, 0.42),
                         (0.0, 0.15, 0.68), (0.08, 0.19, 0.38), (0.02, 0.2, 0.08), (0.22, 0.21, 0.03))


def twin_dress(body, arm):
    paint_faces(body, lambda c, n: n.x > 0.4 and 0.8 < c.z < 1.05 and abs(c.y) < 0.2, TWIN_BELLY)
    paint_faces(body, lambda c, n: c.y < -0.05 and c.z > 1.36 and c.x > 0.05, TWIN_CLAY)
    shell(body, arm, "loin", lambda c, n: 0.6 < c.z < 0.82 and abs(c.y) < 0.26, TWIN_LEATHER, push=0.02, thick=0.025)


def twin_props(arm):
    body = bpy.data.objects["body"]
    for s in (-1, 1):
        y = s * TWIN_HEAD_Y
        eye = TWIN_ICE if s > 0 else TWIN_AMBER
        for t in (-1, 1):
            on_bone(arm, "head", lambda y=y, t=t: cone_at((0.49, y + t * 0.06, 1.5), 0.024, 0.11, "#efe3c2",
                                                          axis=(0.3, t * 0.15, 1), n=6))   # tusks
            p, _ = _ray_out(body, (1.0, y + t * 0.055, 1.6), (0.36, y + t * 0.055, 1.6))
            on_bone(arm, "head", lambda p=p, eye=eye: ellipsoid(p.x, p.y, p.z, 0.022, 0.021, 0.017, eye, glow=True))
        side = "L" if s > 0 else "R"
        on_bone(arm, "upper_arm." + side, lambda s=s: (ellipsoid(0.05, s * 0.43, 1.25, 0.16, 0.14, 0.065, TWIN_IRON),
                                                     ellipsoid(0.05, s * 0.43, 1.3, 0.05, 0.05, 0.05, "#8a8c94")))
        on_bone(arm, "forearm." + side, lambda s=s: limb((0.14, s * 0.505, 0.76), (0.18, s * 0.51, 0.66), 0.115, 0.12, TWIN_LEATHER))
    # far head: horned iron helm
    on_bone(arm, "head", lambda: (ellipsoid(0.32, TWIN_HEAD_Y, 1.7, 0.15, 0.14, 0.09, TWIN_IRON),
                                  ellipsoid(0.33, TWIN_HEAD_Y, 1.68, 0.165, 0.15, 0.018, "#34363c"),
                                  prism(0.31, TWIN_HEAD_Y, 1.77, 0.03, 0.0, 0.12, "#8a8c94", n=8),
                                  cone_at((0.3, TWIN_HEAD_Y + 0.12, 1.73), 0.035, 0.22, "#d8ccb0", axis=(0.3, 0.7, 0.9), n=6),
                                  cone_at((0.3, TWIN_HEAD_Y - 0.12, 1.73), 0.035, 0.22, "#d8ccb0", axis=(0.3, -0.3, 1.0), n=6)))
    # near head: bald with a topknot and a nose ring
    on_bone(arm, "head", lambda: (ellipsoid(0.29, -TWIN_HEAD_Y, 1.75, 0.045, 0.045, 0.055, "#2e2a28"),
                                  cone_at((0.28, -TWIN_HEAD_Y, 1.78), 0.035, 0.15, "#2e2a28", axis=(-0.6, 0, 1), n=6),
                                  ellipsoid(0.5, -TWIN_HEAD_Y, 1.55, 0.012, 0.03, 0.03, "#c8a040")))
    on_bone(arm, "chest", lambda: ellipsoid(0.08, 0, 1.17, 0.275, 0.37, 0.03, TWIN_LEATHER))   # chest strap
    # the gate-slab shield, held out at its right side (-Y, the camera side when it walks right)
    yy = -0.66
    rim = [(0.0, yy, 0.14), (0.44, yy, 0.14), (0.46, yy, 0.62), (0.36, yy, 0.74), (0.08, yy, 0.74), (-0.02, yy, 0.62)]
    face = [(0.03, yy - 0.015, 0.17), (0.41, yy - 0.015, 0.17), (0.43, yy - 0.015, 0.605), (0.345, yy - 0.015, 0.71),
            (0.095, yy - 0.015, 0.71), (0.01, yy - 0.015, 0.605)]
    on_bone(arm, "hand.R", lambda: (_solid(poly(rim, TWIN_IRON), 0.035),
                                    _solid(poly(face, TWIN_WOOD), 0.025),
                                    box(0.16, yy - 0.035, 0.17, 0.014, 0.008, 0.54, TWIN_WOOD_DARK),
                                    box(0.29, yy - 0.035, 0.17, 0.014, 0.008, 0.54, TWIN_WOOD_DARK),
                                    box(0.22, yy - 0.04, 0.26, 0.46, 0.01, 0.035, TWIN_IRON),   # iron bands
                                    box(0.22, yy - 0.04, 0.58, 0.46, 0.01, 0.035, TWIN_IRON),
                                    _solid(poly([(0.05, yy - 0.045, 0.5), (0.225, yy - 0.045, 0.4), (0.4, yy - 0.045, 0.5),
                                                 (0.4, yy - 0.045, 0.42), (0.225, yy - 0.045, 0.32), (0.05, yy - 0.045, 0.42)],
                                                "#5a7ab0"), 0.008)))                           # blue chevron
    # iron-bound log club in the left fist, head low and forward
    on_bone(arm, "hand.L", lambda: (limb((0.26, 0.52, 0.6), (0.52, 0.56, 0.14), 0.04, 0.085, TWIN_WOOD),
                                    limb((0.44, 0.545, 0.28), (0.47, 0.55, 0.22), 0.078, 0.08, TWIN_IRON),
                                    cone_at((0.52, 0.64, 0.18), 0.02, 0.06, "#8a8c94", axis=(0, 1, 0), n=5),
                                    cone_at((0.6, 0.56, 0.2), 0.02, 0.06, "#8a8c94", axis=(1, 0, 0.3), n=5)))


SPECS["twinhead_warden_boss"] = dict(parts=TWIN_PARTS, bones=TWIN_BONES, skin=TWIN_SKIN, sculpt=no_sculpt,
                                     dress=twin_dress, props=twin_props, size=2.4, target=(0.08, -0.05, 0.95), lit=True)
POSES["twinhead_warden_boss"] = lambda ph: biped_pose(ph, stride=0.42, knee=0.65, arm=0.3, sway=0.06,
                                                      idle={"upper_arm.L": 0.1, "upper_arm.R": 0.1})
BOBS["twinhead_warden_boss"] = heavy_bob
