"""The hero (the Warden-Smith) as a rigged 3D model, like the monsters.

Designed from design/art/characters/hero-visual-profile.md and the old 2D
sprite (assets/art/characters/hero_warden_smith.png): a lean, wide-planted
craftsperson-sentinel. Close-wrap hood that finishes in a rounded dome
with a low plate crest-fin (the profile's apex rule), hardened leather
jerkin (HSL 30/35/28), hammered plate at the impact zones (left pauldron,
forearm bracers, shin guards; Fieldstone Grey #7E8590), amber cord grips,
a tool satchel on the belt; the war hammer is gear_model.py's default
main-hand piece, so an equipped weapon replaces it.
No cape or loose cloth (idle rule). Painted with bake_lit like the
bestiary. Exported as assets/art/units3d/hero_warden.glb.

    exec(open(r"G:/TDef/tools/asset-pipeline/blender/hero_model.py").read())
    make_monster("hero_warden")

Conventions as in rigged_monster.py: metres, faces +X, Y is the left, Z up.
"""
exec(open(r"G:/TDef/tools/asset-pipeline/blender/bestiary.py").read())

HERO_SKIN = "#c99a72"        # weathered; lightest lit value nears Parchment Cream
HERO_LEATHER = "#614a2e"     # hardened leather, HSL 30 35 28
HERO_LEATHER_DK = "#46341f"  # hood, boots
HERO_CLOTH = "#4a4038"       # trousers
HERO_PLATE = "#7e8590"       # Fieldstone Grey
HERO_PLATE_DK = "#5a5f68"
HERO_CORD = "#8a6c3a"        # desaturated Sanctum Amber, HSL 38 40 38
HERO_BEARD = "#4a3424"
HERO_IRON = "#55575c"

# 1.76 m to the crown. Lean torso, square shoulders, feet wide-planted.
HERO_PARTS = [
    ("ell", (0.0, 0, 0.97), (0.12, 0.165, 0.12)),        # pelvis
    ("ell", (0.01, 0, 1.12), (0.115, 0.155, 0.12)),      # waist
    ("ell", (0.02, 0, 1.29), (0.135, 0.195, 0.14)),      # chest
    ("ell", (0.0, 0, 1.41), (0.105, 0.215, 0.065)),      # shoulder yoke
    ("cap", (0.0, 0, 1.42), (0.02, 0, 1.56), 0.058, 0.052),  # neck
    ("ell", (0.03, 0, 1.635), (0.1, 0.083, 0.115)),      # head
    ("ell", (0.07, 0, 1.565), (0.07, 0.068, 0.05)),      # jaw
    ("cap", (0.11, 0, 1.645), (0.135, 0, 1.605), 0.019, 0.012),  # nose
    ("ell", (0.105, 0, 1.675), (0.03, 0.07, 0.02)),      # brow
    # arms
    ("ell", (0.0, 0.21, 1.41), (0.072, 0.07, 0.07)),
    ("cap", (0.0, 0.21, 1.41), (-0.02, 0.29, 1.15), 0.058, 0.048),
    ("cap", (-0.02, 0.29, 1.15), (0.04, 0.32, 0.93), 0.05, 0.04),
    ("ell", (0.07, 0.33, 0.87), (0.05, 0.04, 0.055)),
    # legs, wide-planted
    ("cap", (0.0, 0.1, 0.92), (0.03, 0.14, 0.5), 0.09, 0.062),
    ("cap", (0.03, 0.14, 0.5), (-0.02, 0.16, 0.09), 0.06, 0.045),
    ("cap", (-0.05, 0.165, 0.045), (0.17, 0.175, 0.035), 0.052, 0.042),
]
HERO_BONES = biped_bones((0.0, 0, 0.97), ((0.01, 0, 1.12), (0.02, 0, 1.29), (0.0, 0, 1.42)),
                         ((0.01, 0, 1.5), (0.06, 0, 1.76)),
                         (0.0, 0.21, 1.41), (-0.02, 0.29, 1.15), (0.04, 0.32, 0.93), (0.08, 0.335, 0.83),
                         (0.0, 0.1, 0.92), (0.03, 0.14, 0.5), (-0.02, 0.16, 0.09), (0.17, 0.175, 0.03))


def hero_dress(body, arm):
    paint_faces(body, lambda c, n: c.z < 0.93, HERO_CLOTH)                       # trousers
    paint_faces(body, lambda c, n: c.z < 0.3, HERO_LEATHER_DK)                   # boots
    paint_faces(body, lambda c, n: 0.95 < c.z < 1.17 and abs(c.y) > 0.25, HERO_LEATHER_DK)  # gloves
    # hardened leather jerkin over the torso, skirt to mid-thigh
    shell(body, arm, "jerkin", lambda c, n: 0.72 < c.z < 1.47 and abs(c.y) < 0.235
          and not (c.z < 0.93 and abs(c.y) < 0.03), HERO_LEATHER, push=0.014, thick=0.022)
    shell(body, arm, "sleeves", lambda c, n: 1.13 < c.z < 1.46 and abs(c.y) >= 0.2, HERO_LEATHER,
          push=0.01, thick=0.015)
    shell(body, arm, "belt", lambda c, n: 0.95 < c.z < 1.02 and abs(c.y) < 0.235, "#3a2a1c",
          push=0.03, thick=0.02)


def hero_props(arm):
    body = bpy.data.objects["body"]
    # hood: a close wrap behind the face, rounded dome, low plate crest-fin
    on_bone(arm, "head", lambda: (
        ellipsoid(-0.012, 0, 1.668, 0.118, 0.105, 0.128, HERO_LEATHER_DK),
        box(-0.005, 0, 1.75, 0.15, 0.026, 0.035, HERO_PLATE),
        ellipsoid(-0.045, 0, 1.56, 0.1, 0.1, 0.085, HERO_LEATHER_DK)))
    on_bone(arm, "chest", lambda: ellipsoid(-0.005, 0, 1.47, 0.135, 0.17, 0.065, HERO_LEATHER_DK))  # cowl
    # face: eyes, beard
    for s in (-1, 1):
        p, _ = _ray_out(body, (0.6, s * 0.036, 1.645), (0.0, s * 0.036, 1.645))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.008, 0.012, 0.008, "#2a1e16"))
    on_bone(arm, "head", lambda: (ellipsoid(0.1, 0, 1.55, 0.05, 0.062, 0.045, HERO_BEARD),
                                  ellipsoid(0.115, 0, 1.585, 0.03, 0.05, 0.012, HERO_BEARD)))
    # left pauldron, hammered plate in two lames
    on_bone(arm, "upper_arm.L", lambda: (
        rot_obj(ellipsoid(0.0, 0.25, 1.45, 0.125, 0.11, 0.07, HERO_PLATE), rx=0.45),
        rot_obj(ellipsoid(0.0, 0.3, 1.37, 0.105, 0.075, 0.05, HERO_PLATE_DK), rx=0.75)))
    for s in (-1, 1):
        side = "L" if s > 0 else "R"
        on_bone(arm, "forearm." + side, lambda s=s: limb((-0.005, s * 0.3, 1.09), (0.03, s * 0.315, 0.97),
                                                        0.054, 0.048, HERO_PLATE))
        on_bone(arm, "shin." + side, lambda s=s: limb((0.065, s * 0.145, 0.43), (0.045, s * 0.155, 0.2),
                                                     0.04, 0.034, HERO_PLATE))
        on_bone(arm, "shin." + side, lambda s=s: ellipsoid(0.07, s * 0.14, 0.5, 0.05, 0.05, 0.045, HERO_PLATE_DK))
    # tool satchel and a cord knot on the belt
    on_bone(arm, "hips", lambda: (box(-0.03, 0.175, 0.86, 0.11, 0.06, 0.11, HERO_LEATHER_DK),
                                  ellipsoid(0.125, 0.04, 0.985, 0.025, 0.02, 0.025, HERO_CORD)))
    # chest strap from the right hip to the left shoulder
    on_bone(arm, "chest", lambda: limb((0.135, -0.13, 1.02), (0.12, 0.15, 1.4), 0.012, 0.012, "#3a2a1c"))
    # The war hammer is not part of the body: it is the default main-hand
    # piece in gear_model.py (hero_hammer), so an equipped weapon replaces it.


def hero_hammer(arm):
    """The smith's war hammer in the right fist: cord-wrapped haft, iron
    head, a spike. Shown when nothing is equipped in the main hand."""
    on_bone(arm, "hand.R", lambda: (
        limb((0.07, -0.335, 0.74), (0.13, -0.335, 1.26), 0.019, 0.019, "#6b4a2c"),
        limb((0.075, -0.335, 0.78), (0.095, -0.335, 0.95), 0.024, 0.024, HERO_CORD),
        box(0.135, -0.335, 1.2, 0.24, 0.11, 0.12, HERO_IRON),
        box(0.135, -0.335, 1.2, 0.26, 0.12, 0.025, HERO_PLATE),
        cone_at((0.255, -0.335, 1.26), 0.04, 0.09, HERO_PLATE, axis=(1, 0, 0), n=6)))


SPECS["hero_warden"] = dict(parts=HERO_PARTS, bones=HERO_BONES, skin=HERO_SKIN, sculpt=no_sculpt,
                            dress=hero_dress, props=hero_props, size=2.3, target=(0.02, 0, 0.9), lit=True)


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
