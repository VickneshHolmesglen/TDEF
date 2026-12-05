"""The Menagerie's creatures as rigged 3D models (ADR-0045 creatures).

Same pipeline as the monster roster (bestiary.py on rigged_monster.py):
exact primitives fused into one body, an armature with heat weights, rigid
props on bones, a walk keyed from a pose function, painted with bake_lit.
The creatures are designed from their old 2D art (assets/art/species/).

Run headless (writes to the checkout this file lives in):

    blender --background --python tools/asset-pipeline/blender/menagerie_model.py -- aurora_stag

or from the Blender MCP:

    exec(open(r"G:/TDef/tools/asset-pipeline/blender/menagerie_model.py").read())
    make_creature("aurora_stag")

Conventions as in rigged_monster.py: metres, the creature faces +X, Y is its
left, Z up; ".L" parts and bones are mirrored to ".R".
"""
import os
import random
import sys

_HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() \
    else r"G:/TDef/tools/asset-pipeline/blender"
exec(open(os.path.join(_HERE, "bestiary.py")).read())

# bestiary/rigged_monster point at the main checkout; write next to this file
_ROOT = os.path.normpath(os.path.join(_HERE, "..", "..", "..")).replace("\\", "/") + "/"
RAW = _ROOT + "assets/source/3d/units/"
ART = _ROOT + "assets/art/units3d/"


def glowing(make):
    """Runs make() and gives every object it created the glow variant of its
    material (limb() caps its ends with plain spheres)."""
    def run():
        before = set(_COLL.objects)
        make()
        for o in set(_COLL.objects) - before:
            for i, m in enumerate(o.data.materials):
                key = m.name[3:].rstrip("*")
                o.data.materials[i] = mat("#" + key if not key.startswith("#") else key, True)
    return run


# ---------------------------------------------------------------- aurora stag
# A tall, slender stag (species tier 3): pale cream hide, warm brown saddle
# and shading, dark hooves; crystal antlers that glow with the aurora's cold
# cyan and violet. Palette from assets/art/species/aurora_stag.png.
STAG_HIDE = "#d9c2ab"
STAG_SADDLE = "#9c7a62"
STAG_BELLY = "#efe3d4"
STAG_DARK = "#3c2c2a"
AURORA_CYAN = "#9fe8f0"
AURORA_VIOLET = "#b49cff"

STAG_PARTS = [
    ("ell", (0.22, 0, 0.95), (0.24, 0.15, 0.2)),           # deep chest
    ("ell", (-0.04, 0, 0.96), (0.22, 0.13, 0.15)),         # waist
    ("ell", (-0.3, 0, 0.98), (0.18, 0.13, 0.17)),          # haunch
    ("cap", (0.3, 0, 1.04), (0.48, 0, 1.36), 0.1, 0.065),  # upright neck
    ("ell", (0.52, 0, 1.42), (0.1, 0.075, 0.08)),          # skull
    ("cap", (0.56, 0, 1.42), (0.73, 0, 1.35), 0.06, 0.034),  # long muzzle
    ("ell", (-0.46, 0, 1.06), (0.06, 0.04, 0.07)),         # short tail
    # front legs: long and straight, hooves under the chest
    ("ell", (0.24, 0.11, 0.9), (0.09, 0.05, 0.12)),        # shoulder
    ("cap", (0.24, 0.11, 0.86), (0.26, 0.11, 0.5), 0.065, 0.035),
    ("cap", (0.26, 0.11, 0.5), (0.25, 0.11, 0.07), 0.03, 0.022),
    ("ell", (0.27, 0.11, 0.035), (0.04, 0.028, 0.035)),    # hoof
    # hind legs: muscled thigh, backward hock, long cannon
    ("cap", (-0.32, 0.11, 0.95), (-0.22, 0.12, 0.6), 0.1, 0.05),
    ("cap", (-0.22, 0.12, 0.6), (-0.36, 0.12, 0.33), 0.045, 0.03),
    ("cap", (-0.36, 0.12, 0.33), (-0.33, 0.12, 0.07), 0.028, 0.022),
    ("ell", (-0.31, 0.12, 0.035), (0.04, 0.028, 0.035)),   # hoof
]
STAG_BONES = mirror_bones([
    ("hips", None, (-0.3, 0, 0.98), (-0.05, 0, 0.96)),
    ("spine", "hips", (-0.05, 0, 0.96), (0.22, 0, 0.98)),
    ("neck", "spine", (0.22, 0, 0.98), (0.48, 0, 1.38)),
    ("head", "neck", (0.48, 0, 1.38), (0.73, 0, 1.35)),
    ("tail", "hips", (-0.42, 0, 1.04), (-0.52, 0, 1.0)),
    ("upper_front.L", "spine", (0.24, 0.11, 0.88), (0.26, 0.11, 0.5)),
    ("lower_front.L", "upper_front.L", (0.26, 0.11, 0.5), (0.25, 0.11, 0.07)),
    ("paw_front.L", "lower_front.L", (0.25, 0.11, 0.07), (0.31, 0.11, 0.02)),
    ("thigh.L", "hips", (-0.32, 0.11, 0.95), (-0.22, 0.12, 0.6)),
    ("hock.L", "thigh.L", (-0.22, 0.12, 0.6), (-0.36, 0.12, 0.33)),
    ("paw_hind.L", "hock.L", (-0.36, 0.12, 0.33), (-0.33, 0.12, 0.04)),
])


def stag_dress(body, arm):
    paint_faces(body, lambda c, n: n.z < -0.4 and 0.6 < c.z < 1.0, STAG_BELLY)          # pale underside
    paint_faces(body, lambda c, n: n.z > 0.5 and c.z > 1.0 and c.x < 0.3, STAG_SADDLE)  # brown saddle
    paint_faces(body, lambda c, n: c.z < 0.075, STAG_DARK)                               # hooves
    paint_faces(body, lambda c, n: c.x > 0.7, STAG_DARK)                                 # nose


def _antler(s):
    """One crystal antler (s = +1 left, -1 right): a beam sweeping up and
    back with three forward tines, alternating aurora colours."""
    y = lambda v: v * s
    beam = [(0.47, y(0.05), 1.48), (0.42, y(0.15), 1.66), (0.36, y(0.23), 1.84), (0.33, y(0.27), 2.0)]
    for i in range(len(beam) - 1):
        limb(beam[i], beam[i + 1], 0.026 - 0.006 * i, 0.02 - 0.006 * i, AURORA_CYAN, n=8)
    tines = [((0.43, y(0.13), 1.62), (0.55, y(0.17), 1.74), AURORA_VIOLET),
             ((0.38, y(0.21), 1.79), (0.48, y(0.27), 1.92), AURORA_CYAN),
             ((0.34, y(0.25), 1.93), (0.28, y(0.36), 2.06), AURORA_VIOLET)]
    for a, b, key in tines:
        limb(a, b, 0.014, 0.006, key, n=6)


def stag_props(arm):
    body = bpy.data.objects["body"]
    for s in (-1, 1):
        on_bone(arm, "head", glowing(lambda s=s: _antler(s)))
        # ears, angled out
        on_bone(arm, "head", lambda s=s: cone_at((0.47, s * 0.07, 1.45), 0.035, 0.12, STAG_SADDLE,
                                                 axis=(-0.4, s * 0.9, 0.35), n=6))
        # dark eyes
        p, _ = _ray_out(body, (0.58, s * 0.5, 1.45), (0.58, 0.0, 1.45))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.018, 0.012, 0.016, STAG_DARK))
    # white tail flag
    on_bone(arm, "tail", lambda: ellipsoid(-0.5, 0.0, 1.03, 0.04, 0.035, 0.05, STAG_BELLY))
    # a few aurora motes on the withers
    for x, key in ((0.22, AURORA_CYAN), (0.12, AURORA_VIOLET), (0.02, AURORA_CYAN)):
        p, _ = _ray_out(body, (x, 0, 2.0), (x, 0, 0.8))
        bone = "spine" if x > -0.05 else "hips"
        on_bone(arm, bone, lambda p=p, key=key: cone_at((p.x, 0.0, p.z - 0.01), 0.018, 0.05, key,
                                                        axis=(-0.3, 0, 1), n=5, glow=True))


def stag_pose(phase):
    """A light, high-stepping walk: diagonal pairs, head held high."""
    if phase is None:
        return {"neck": 0.05, "tail": 0.05}
    s, c = math.sin(phase), math.cos(phase)
    return {
        "spine": 0.03 * c, "neck": -0.04 * c, "head": 0.04 * c, "tail": 0.15 * s,
        "upper_front.L": 0.4 * s, "lower_front.L": -0.7 * max(0.0, -c), "paw_front.L": 0.25 * s,
        "upper_front.R": -0.4 * s, "lower_front.R": -0.7 * max(0.0, c), "paw_front.R": -0.25 * s,
        "thigh.R": 0.4 * s, "hock.R": 0.45 * max(0.0, -c), "paw_hind.R": -0.2 * s,
        "thigh.L": -0.4 * s, "hock.L": 0.45 * max(0.0, c), "paw_hind.L": 0.2 * s,
    }


def stag_bob(arm, phase):
    arm.location.z = 0.02 * abs(math.cos(phase)) if phase is not None else 0.0


SPECS["aurora_stag"] = dict(parts=STAG_PARTS, bones=STAG_BONES, skin=STAG_HIDE, sculpt=no_sculpt,
                            dress=stag_dress, props=stag_props, size=2.6, target=(0.0, 0.0, 1.0),
                            lit=True)
POSES["aurora_stag"] = stag_pose
BOBS["aurora_stag"] = stag_bob


# ---------------------------------------------------------------- duskfang fox
# A sly dusk fox (species tier 2): low and lean, pointed snout, tall ears and
# a big brush of a tail. Slate-violet fur with mauve-cream cheeks, chest and
# tail tip, dark socks; amber eyes and two small fangs give it the name.
# Palette from assets/art/species/duskfang_fox.png.
FOX_FUR = "#4f4860"
FOX_CREAM = "#cbb0aa"
FOX_MAUVE = "#8a6680"
FOX_DARK = "#231b26"
FOX_EYE = "#ffb347"

FOX_PARTS = [
    ("ell", (0.15, 0, 0.4), (0.18, 0.12, 0.13)),           # chest
    ("ell", (-0.07, 0, 0.41), (0.16, 0.09, 0.1)),          # waist
    ("ell", (-0.25, 0, 0.42), (0.13, 0.1, 0.11)),          # haunch
    ("cap", (0.22, 0, 0.46), (0.33, 0, 0.56), 0.075, 0.06),  # neck
    ("ell", (0.39, 0, 0.58), (0.1, 0.085, 0.08)),          # skull, wide cheeks
    ("cap", (0.43, 0, 0.56), (0.6, 0, 0.53), 0.05, 0.018),  # pointed snout
    # front legs: slim, paws under the chest
    ("cap", (0.18, 0.08, 0.36), (0.2, 0.08, 0.18), 0.05, 0.032),
    ("cap", (0.2, 0.08, 0.18), (0.19, 0.08, 0.04), 0.03, 0.024),
    ("ell", (0.22, 0.08, 0.025), (0.042, 0.028, 0.025)),   # paw
    # hind legs: thigh, backward hock
    ("cap", (-0.26, 0.08, 0.4), (-0.18, 0.09, 0.22), 0.075, 0.04),
    ("cap", (-0.18, 0.09, 0.22), (-0.28, 0.09, 0.1), 0.035, 0.027),
    ("cap", (-0.28, 0.09, 0.1), (-0.25, 0.09, 0.035), 0.027, 0.024),
    ("ell", (-0.22, 0.09, 0.025), (0.042, 0.028, 0.025)),  # paw
    # the brush: thickens, then tapers to a pale tip
    ("cap", (-0.34, 0, 0.45), (-0.55, 0, 0.47), 0.045, 0.1),
    ("cap", (-0.55, 0, 0.47), (-0.8, 0, 0.44), 0.1, 0.03),
]
FOX_BONES = mirror_bones([
    ("hips", None, (-0.25, 0, 0.42), (-0.04, 0, 0.41)),
    ("spine", "hips", (-0.04, 0, 0.41), (0.17, 0, 0.42)),
    ("neck", "spine", (0.17, 0, 0.42), (0.33, 0, 0.56)),
    ("head", "neck", (0.33, 0, 0.56), (0.6, 0, 0.53)),
    ("tail", "hips", (-0.34, 0, 0.45), (-0.55, 0, 0.47)),
    ("tail_tip", "tail", (-0.55, 0, 0.47), (-0.8, 0, 0.44)),
    ("upper_front.L", "spine", (0.18, 0.08, 0.36), (0.2, 0.08, 0.18)),
    ("lower_front.L", "upper_front.L", (0.2, 0.08, 0.18), (0.19, 0.08, 0.04)),
    ("paw_front.L", "lower_front.L", (0.19, 0.08, 0.04), (0.25, 0.08, 0.015)),
    ("thigh.L", "hips", (-0.26, 0.08, 0.4), (-0.18, 0.09, 0.22)),
    ("hock.L", "thigh.L", (-0.18, 0.09, 0.22), (-0.28, 0.09, 0.1)),
    ("paw_hind.L", "hock.L", (-0.28, 0.09, 0.1), (-0.19, 0.09, 0.015)),
])


def fox_dress(body, arm):
    paint_faces(body, lambda c, n: n.z > 0.55 and c.z > 0.45 and -0.4 < c.x < 0.25, FOX_MAUVE)  # back
    paint_faces(body, lambda c, n: (n.z < -0.3 or n.x > 0.5) and 0.25 < c.z < 0.5
                and 0.05 < c.x < 0.35, FOX_CREAM)                                             # chest ruff
    paint_faces(body, lambda c, n: c.x > 0.36 and c.z < 0.57 and n.z < 0.2, FOX_CREAM)        # cheeks, jaw
    paint_faces(body, lambda c, n: c.x < -0.68, FOX_CREAM)                                    # tail tip
    paint_faces(body, lambda c, n: c.z < 0.13 and c.x > -0.4, FOX_DARK)                       # socks
    paint_faces(body, lambda c, n: c.x > 0.57, FOX_DARK)                                      # nose


def fox_props(arm):
    body = bpy.data.objects["body"]
    for s in (-1, 1):
        # tall pointed ears with dark backs
        on_bone(arm, "head", lambda s=s: cone_at((0.36, s * 0.06, 0.63), 0.045, 0.16, FOX_FUR,
                                                 axis=(-0.15, s * 0.3, 1), n=6))
        on_bone(arm, "head", lambda s=s: cone_at((0.375, s * 0.062, 0.65), 0.028, 0.11, FOX_CREAM,
                                                 axis=(-0.05, s * 0.3, 1), n=6))
        # glowing amber eyes
        p, _ = _ray_out(body, (0.9, s * 0.05, 0.6), (0.4, s * 0.05, 0.6))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.016, 0.011, 0.01, FOX_EYE, glow=True))
        # the dusk fangs
        on_bone(arm, "head", lambda s=s: cone_at((0.55, s * 0.018, 0.515), 0.007, 0.028, "#efe6d0",
                                                 axis=(0.1, 0, -1), n=5))


def fox_pose(phase):
    """A quick, light trot: diagonal pairs, the brush swaying behind."""
    if phase is None:
        return {"neck": -0.03, "tail": 0.08, "tail_tip": -0.1}
    s, c = math.sin(phase), math.cos(phase)
    return {
        "spine": 0.04 * c, "neck": -0.05 * c, "head": 0.05 * c,
        "tail": 0.1 + 0.12 * s, "tail_tip": -0.1 + 0.18 * s,
        "upper_front.L": 0.5 * s, "lower_front.L": -0.6 * max(0.0, -c), "paw_front.L": 0.3 * s,
        "upper_front.R": -0.5 * s, "lower_front.R": -0.6 * max(0.0, c), "paw_front.R": -0.3 * s,
        "thigh.R": 0.5 * s, "hock.R": 0.45 * max(0.0, -c), "paw_hind.R": -0.2 * s,
        "thigh.L": -0.5 * s, "hock.L": 0.45 * max(0.0, c), "paw_hind.L": 0.2 * s,
    }


def fox_bob(arm, phase):
    arm.location.z = 0.015 * abs(math.cos(phase)) if phase is not None else 0.0


SPECS["duskfang_fox"] = dict(parts=FOX_PARTS, bones=FOX_BONES, skin=FOX_FUR, sculpt=no_sculpt,
                             dress=fox_dress, props=fox_props, size=1.6, target=(-0.1, 0.0, 0.32),
                             lit=True)
POSES["duskfang_fox"] = fox_pose
BOBS["duskfang_fox"] = fox_bob


# ---------------------------------------------------------------- glimmer hare
# A small fawn hare (species tier 1): crouched round body, big haunches,
# long hind feet, upright head with tall ears. Warm tan fur, grey-brown back,
# cream chest, muzzle and cotton tail, peach inner ears; a few golden glints
# on the back and in the eyes give it the name. It hops: both front legs
# together, then both hind legs. Palette from assets/art/species/glimmer_hare.png.
HARE_FUR = "#c4a27a"
HARE_BACK = "#8c7a68"
HARE_CREAM = "#efdcb6"
HARE_PEACH = "#e3a978"
HARE_DARK = "#2e1e16"
HARE_GLINT = "#ffe08a"

HARE_PARTS = [
    ("ell", (-0.1, 0, 0.22), (0.16, 0.13, 0.15)),          # round haunch
    ("ell", (0.07, 0, 0.25), (0.12, 0.1, 0.13)),           # chest
    ("cap", (0.1, 0, 0.3), (0.17, 0, 0.4), 0.075, 0.06),    # short neck
    ("ell", (0.2, 0, 0.43), (0.085, 0.07, 0.075)),         # skull
    ("ell", (0.27, 0, 0.41), (0.05, 0.048, 0.042)),        # round muzzle
    # front legs: short and slim
    ("cap", (0.12, 0.055, 0.2), (0.14, 0.055, 0.06), 0.032, 0.022),
    ("cap", (0.14, 0.055, 0.06), (0.15, 0.055, 0.025), 0.022, 0.02),
    ("ell", (0.17, 0.055, 0.018), (0.035, 0.022, 0.018)),  # front paw
    # hind legs: big thigh, shin back to the hock, long foot flat on the ground
    ("cap", (-0.1, 0.09, 0.22), (-0.02, 0.1, 0.11), 0.08, 0.045),
    ("cap", (-0.02, 0.1, 0.11), (-0.14, 0.1, 0.05), 0.035, 0.026),
    ("cap", (-0.14, 0.1, 0.035), (0.05, 0.1, 0.02), 0.028, 0.02),  # long foot
]
HARE_BONES = mirror_bones([
    ("hips", None, (-0.2, 0, 0.22), (0.0, 0, 0.24)),
    ("spine", "hips", (0.0, 0, 0.24), (0.1, 0, 0.28)),
    ("neck", "spine", (0.1, 0, 0.28), (0.18, 0, 0.4)),
    ("head", "neck", (0.18, 0, 0.4), (0.31, 0, 0.41)),
    ("tail", "hips", (-0.24, 0, 0.27), (-0.3, 0, 0.3)),
    ("upper_front.L", "spine", (0.12, 0.055, 0.2), (0.14, 0.055, 0.06)),
    ("lower_front.L", "upper_front.L", (0.14, 0.055, 0.06), (0.15, 0.055, 0.025)),
    ("paw_front.L", "lower_front.L", (0.15, 0.055, 0.025), (0.2, 0.055, 0.01)),
    ("thigh.L", "hips", (-0.1, 0.09, 0.22), (-0.02, 0.1, 0.11)),
    ("hock.L", "thigh.L", (-0.02, 0.1, 0.11), (-0.14, 0.1, 0.05)),
    ("paw_hind.L", "hock.L", (-0.14, 0.1, 0.05), (0.05, 0.1, 0.015)),
])


def hare_dress(body, arm):
    paint_faces(body, lambda c, n: n.z > 0.5 and c.z > 0.3 and c.x < 0.12, HARE_BACK)       # grey-brown back
    paint_faces(body, lambda c, n: (n.z < -0.3 and c.z > 0.08)
                or (n.x > 0.5 and 0.05 < c.x < 0.22 and 0.12 < c.z < 0.36), HARE_CREAM)    # chest, belly
    paint_faces(body, lambda c, n: c.x > 0.25 and c.z < 0.43, HARE_CREAM)                    # muzzle
    paint_faces(body, lambda c, n: c.x > 0.31 and c.z > 0.405, HARE_DARK)                    # nose


def hare_props(arm):
    body = bpy.data.objects["body"]
    for s in (-1, 1):
        # tall ears, leaning back and a little apart, with peach insides and dark tips
        on_bone(arm, "head", lambda s=s: limb((0.19, s * 0.035, 0.48), (0.12, s * 0.085, 0.72),
                                              0.032, 0.02, HARE_FUR, n=8))
        on_bone(arm, "head", lambda s=s: limb((0.2, s * 0.037, 0.5), (0.135, s * 0.083, 0.69),
                                              0.022, 0.013, HARE_PEACH, n=8))
        on_bone(arm, "head", lambda s=s: ellipsoid(0.118, s * 0.086, 0.725, 0.02, 0.02, 0.024, HARE_DARK))
        # big dark eyes on the sides of the head, each with a golden glint
        p, _ = _ray_out(body, (0.22, s * 0.5, 0.45), (0.22, 0.0, 0.45))
        on_bone(arm, "head", lambda p=p: ellipsoid(p.x, p.y, p.z, 0.022, 0.012, 0.02, HARE_DARK))
        on_bone(arm, "head", lambda p=p, s=s: ellipsoid(p.x + 0.006, p.y + s * 0.008, p.z + 0.007,
                                                        0.006, 0.004, 0.006, HARE_GLINT, glow=True))
    # white cotton tail
    on_bone(arm, "tail", lambda: ellipsoid(-0.27, 0.0, 0.29, 0.05, 0.045, 0.05, HARE_CREAM))
    # golden glints along the back
    for x in (0.02, -0.08, -0.17):
        p, _ = _ray_out(body, (x, 0, 0.8), (x, 0, 0.1))
        bone = "spine" if x > 0.0 else "hips"
        on_bone(arm, bone, lambda p=p: ellipsoid(p.x, 0.0, p.z + 0.004, 0.016, 0.016, 0.01,
                                                 HARE_GLINT, glow=True))


def hare_pose(phase):
    """A bounding hop: front legs reach together while the hind legs push."""
    if phase is None:
        return {"neck": 0.03, "tail": 0.1}
    s = math.sin(phase)
    return {
        "spine": 0.06 * s, "neck": -0.05 * s, "head": 0.04 * s, "tail": 0.1 + 0.1 * s,
        "upper_front.L": 0.45 * s, "lower_front.L": -0.4 * max(0.0, -s), "paw_front.L": 0.25 * s,
        "upper_front.R": 0.45 * s, "lower_front.R": -0.4 * max(0.0, -s), "paw_front.R": 0.25 * s,
        "thigh.L": -0.45 * s, "hock.L": 0.4 * max(0.0, s), "paw_hind.L": 0.3 * s,
        "thigh.R": -0.45 * s, "hock.R": 0.4 * max(0.0, s), "paw_hind.R": 0.3 * s,
    }


def hare_bob(arm, phase):
    arm.location.z = 0.04 * max(0.0, math.sin(phase)) if phase is not None else 0.0


SPECS["glimmer_hare"] = dict(parts=HARE_PARTS, bones=HARE_BONES, skin=HARE_FUR, sculpt=no_sculpt,
                             dress=hare_dress, props=hare_props, size=1.1, target=(0.0, 0.0, 0.3),
                             lit=True)
POSES["glimmer_hare"] = hare_pose
BOBS["glimmer_hare"] = hare_bob


# ---------------------------------------------------------------- mossback toad
# A squat old toad (species tier 1): wide flat body, broad head with big
# golden eyes on top, folded hind legs and splayed toed feet. Warm brown
# warty skin, tan-orange throat and belly; its back is crusted with clumps of
# olive moss and pale lichen. It hops in short squats.
# Palette from assets/art/species/mossback_toad.png.
TOAD_SKIN = "#8a5a28"
TOAD_BELLY = "#c98a3c"
TOAD_WART = "#5e3c1a"
TOAD_DARK = "#2a1c0e"
TOAD_EYE = "#e0b040"
TOAD_MOSS = "#8a8a3a"
TOAD_MOSS_DARK = "#5a5a24"
TOAD_LICHEN = "#e0d488"

TOAD_PARTS = [
    ("ell", (-0.05, 0, 0.15), (0.22, 0.19, 0.12)),         # wide squat body
    ("ell", (0.13, 0, 0.18), (0.13, 0.16, 0.09)),          # broad flat head
    ("ell", (0.15, 0, 0.12), (0.1, 0.13, 0.06)),           # throat pouch
    # front legs: short, elbows out, hands under the head
    ("cap", (0.08, 0.14, 0.12), (0.14, 0.2, 0.05), 0.05, 0.034),
    ("cap", (0.14, 0.2, 0.05), (0.17, 0.2, 0.015), 0.034, 0.026),
    # hind legs folded beside the body: thigh forward, shin back, long foot forward
    ("cap", (-0.14, 0.14, 0.13), (-0.02, 0.21, 0.08), 0.085, 0.05),
    ("cap", (-0.02, 0.21, 0.08), (-0.16, 0.23, 0.035), 0.045, 0.03),
    ("cap", (-0.16, 0.23, 0.025), (-0.02, 0.27, 0.016), 0.03, 0.022),
]
TOAD_BONES = mirror_bones([
    ("hips", None, (-0.22, 0, 0.15), (0.0, 0, 0.16)),
    ("spine", "hips", (0.0, 0, 0.16), (0.08, 0, 0.17)),
    ("head", "spine", (0.08, 0, 0.17), (0.26, 0, 0.18)),
    ("upper_front.L", "spine", (0.08, 0.14, 0.12), (0.14, 0.2, 0.05)),
    ("lower_front.L", "upper_front.L", (0.14, 0.2, 0.05), (0.17, 0.2, 0.015)),
    ("paw_front.L", "lower_front.L", (0.17, 0.2, 0.015), (0.22, 0.21, 0.01)),
    ("thigh.L", "hips", (-0.14, 0.14, 0.13), (-0.02, 0.21, 0.08)),
    ("hock.L", "thigh.L", (-0.02, 0.21, 0.08), (-0.16, 0.23, 0.035)),
    ("paw_hind.L", "hock.L", (-0.16, 0.23, 0.035), (-0.02, 0.27, 0.012)),
])


def toad_dress(body, arm):
    paint_faces(body, lambda c, n: n.z < -0.25 and c.z > 0.05 and c.x > -0.2, TOAD_BELLY)  # throat, belly
    paint_faces(body, lambda c, n: n.x > 0.4 and c.x > 0.18 and 0.16 <= c.z < 0.172, TOAD_DARK)  # mouth line
    paint_faces(body, lambda c, n: n.z > 0.45 and c.z > 0.22 and c.x < 0.12, TOAD_MOSS_DARK)  # mossy back


def _toes(p, s, length):
    """Three splayed toes from point p, pointing forward and out (s = side)."""
    for a in (-0.5, 0.0, 0.5):
        d = (math.cos(a + s * 0.35), math.sin(a + s * 0.35), 0.0)
        limb(p, (p[0] + d[0] * length, p[1] + d[1] * length, 0.012), 0.014, 0.01, TOAD_SKIN, n=6)


def toad_props(arm):
    body = bpy.data.objects["body"]
    rng = random.Random(11)
    for s in (-1, 1):
        # big golden eyes on top of the head, a dark slit across each
        on_bone(arm, "head", lambda s=s: ellipsoid(0.17, s * 0.1, 0.25, 0.045, 0.042, 0.04, TOAD_EYE))
        on_bone(arm, "head", lambda s=s: ellipsoid(0.2, s * 0.126, 0.255, 0.022, 0.018, 0.008, TOAD_DARK))
        # splayed toes on all four feet
        on_bone(arm, "paw_front.L" if s > 0 else "paw_front.R",
                lambda s=s: _toes((0.18, s * 0.2, 0.012), s, 0.06))
        on_bone(arm, "paw_hind.L" if s > 0 else "paw_hind.R",
                lambda s=s: _toes((-0.03, s * 0.27, 0.012), s, 0.075))
        # warts on the flanks
        for _ in range(6):
            x, z = rng.uniform(-0.2, 0.1), rng.uniform(0.09, 0.2)
            p, _n = _ray_out(body, (x, s * 0.6, z), (x, 0.0, z))
            bone = "spine" if x > 0.0 else "hips"
            on_bone(arm, bone, lambda p=p: ellipsoid(p.x, p.y, p.z, 0.016, 0.016, 0.014, TOAD_WART))
    # the moss crust: clumps of olive moss with pale lichen on top, a few sprouts
    for i in range(16):
        x, y = rng.uniform(-0.24, 0.1), rng.uniform(-0.13, 0.13)
        p, _n = _ray_out(body, (x, y, 0.8), (x, y, 0.0))
        key = (TOAD_MOSS, TOAD_LICHEN, TOAD_MOSS_DARK)[i % 3]
        r = rng.uniform(0.03, 0.05)
        bone = "spine" if x > 0.0 else "hips"
        on_bone(arm, bone, lambda p=p, r=r, key=key: ellipsoid(p.x, p.y, p.z + r * 0.2, r, r * 0.9, r * 0.55, key))
    for x, y in ((-0.08, 0.02), (-0.15, -0.05), (0.0, -0.03)):
        p, _n = _ray_out(body, (x, y, 0.8), (x, y, 0.0))
        bone = "spine" if x > 0.0 else "hips"
        on_bone(arm, bone, lambda p=p: cone_at((p.x, p.y, p.z + 0.015), 0.016, 0.04, TOAD_LICHEN,
                                               axis=(-0.2, 0, 1), n=5))


def toad_pose(phase):
    """A short squat hop: the hind legs push, the front legs reach."""
    if phase is None:
        return {}
    s = math.sin(phase)
    return {
        "spine": 0.05 * s, "head": -0.05 * s,
        "upper_front.L": 0.35 * s, "lower_front.L": -0.3 * max(0.0, -s),
        "upper_front.R": 0.35 * s, "lower_front.R": -0.3 * max(0.0, -s),
        "thigh.L": -0.35 * s, "hock.L": 0.35 * max(0.0, s), "paw_hind.L": 0.2 * s,
        "thigh.R": -0.35 * s, "hock.R": 0.35 * max(0.0, s), "paw_hind.R": 0.2 * s,
    }


def toad_bob(arm, phase):
    arm.location.z = 0.035 * max(0.0, math.sin(phase)) if phase is not None else 0.0


SPECS["mossback_toad"] = dict(parts=TOAD_PARTS, bones=TOAD_BONES, skin=TOAD_SKIN, sculpt=no_sculpt,
                              dress=toad_dress, props=toad_props, size=0.85, target=(0.0, 0.0, 0.14),
                              lit=True)
POSES["mossback_toad"] = toad_pose
BOBS["mossback_toad"] = toad_bob


# ---------------------------------------------------------------- emberwing moth
# A big ember moth (species tier 2, flying): pointed forewings and rounded
# hindwings in smouldering orange with a dark brown border and dark eye-spots
# around a glowing ember centre; a brown furry body with a golden collar and
# feathered antennae. Modelled hovering like the ashwing moth (bestiary.py):
# the body sits 0.5 m up and the wings flap in the walk cycle.
# Palette from assets/art/species/emberwing_moth.png.
EMBER_BODY = "#7a4a22"
EMBER_EDGE = "#5a3a22"
EMBER_WING = "#e0761c"
EMBER_HOT = "#ff9a2a"
EMBER_GOLD = "#f2b440"
EMBER_DARK = "#2a1420"

EMBER_PARTS = [
    ("ell", (0.0, 0, 0.55), (0.09, 0.075, 0.075)),                 # thorax
    ("cap", (-0.05, 0, 0.54), (-0.27, 0, 0.5), 0.065, 0.026),      # abdomen
    ("ell", (0.11, 0, 0.56), (0.045, 0.05, 0.045)),               # head
]
EMBER_BONES = mirror_bones([
    ("body", None, (-0.08, 0, 0.55), (0.1, 0, 0.56)),
    ("head", "body", (0.1, 0, 0.56), (0.17, 0, 0.56)),
    ("abdomen", "body", (-0.05, 0, 0.54), (-0.27, 0, 0.5)),
    ("wing_f.L", "body", (0.03, 0.05, 0.58), (0.12, 0.5, 0.6)),
    ("wing_b.L", "body", (-0.05, 0.05, 0.56), (-0.12, 0.34, 0.54)),
])


def _inset(pts, k):
    """pts pulled towards their centre by factor k (the wing's bright inner panel)."""
    cx = sum(p[0] for p in pts) / len(pts)
    cy = sum(p[1] for p in pts) / len(pts)
    return [(cx + (x - cx) * k, cy + (y - cy) * k, z) for x, y, z in pts]


def ember_props(arm):
    for s in (-1, 1):
        side = "L" if s > 0 else "R"
        # forewing: long and pointed, swept forward; hindwing: rounded lobe
        fw = [(0.05, 0.05, 0.58), (0.2, 0.2, 0.6), (0.3, 0.46, 0.62), (0.12, 0.54, 0.62),
              (-0.05, 0.42, 0.6), (-0.07, 0.12, 0.57)]
        hw = [(-0.04, 0.05, 0.56), (-0.02, 0.24, 0.55), (-0.1, 0.36, 0.54), (-0.24, 0.32, 0.53),
              (-0.28, 0.14, 0.53), (-0.12, 0.05, 0.55)]
        f = lambda pts: [(x, s * y, z) for x, y, z in pts]
        lift = lambda pts, dz: [(x, y, z + dz) for x, y, z in pts]
        for bone, pts in (("wing_f." + side, fw), ("wing_b." + side, hw)):
            # dark brown border, orange panel on top of it
            on_bone(arm, bone, lambda f=f, pts=pts: _solid(poly(f(pts), EMBER_EDGE), 0.008))
            on_bone(arm, bone, lambda f=f, pts=pts: _solid(
                poly(f(lift(_inset(pts, 0.78), 0.005)), EMBER_WING), 0.006))
        # eye-spots: dark ring, glowing ember centre
        for bone, (x, y, z, r) in (("wing_f", (0.09, 0.33, 0.618, 0.06)),
                                   ("wing_b", (-0.15, 0.2, 0.552, 0.045))):
            on_bone(arm, "%s.%s" % (bone, side), lambda x=x, y=y, z=z, r=r, s=s: (
                ellipsoid(x, s * y, z, r, r, 0.006, EMBER_DARK),
                ellipsoid(x, s * y, z + 0.003, r * 0.55, r * 0.55, 0.006, EMBER_HOT, glow=True)))
        # a hot glowing streak near the forewing root
        on_bone(arm, "wing_f." + side, lambda s=s: ellipsoid(0.07, s * 0.18, 0.614, 0.06, 0.035, 0.005,
                                                             EMBER_HOT, glow=True))
        # feathered antennae and big dark eyes
        on_bone(arm, "head", lambda s=s: (
            cone_at((0.14, s * 0.025, 0.59), 0.022, 0.22, EMBER_EDGE, axis=(0.6, s * 0.55, 0.6), n=4),
            ellipsoid(0.15, s * 0.032, 0.565, 0.02, 0.02, 0.02, EMBER_DARK)))
        for x in (0.05, 0.0, -0.05):  # dangling legs
            on_bone(arm, "body", lambda x=x, s=s: cone_at((x, s * 0.045, 0.5), 0.008, 0.11, EMBER_DARK,
                                                          axis=(0.2, s * 0.3, -1), n=4))
    on_bone(arm, "body", lambda: ellipsoid(0.04, 0, 0.6, 0.075, 0.085, 0.045, EMBER_GOLD))   # golden collar
    for i, x in enumerate((-0.1, -0.16, -0.22)):                                             # abdomen bands
        on_bone(arm, "abdomen", lambda x=x, i=i: ellipsoid(x, 0, 0.525 - i * 0.012, 0.018,
                                                            0.055 - i * 0.01, 0.05 - i * 0.01, EMBER_GOLD))


def ember_pose(phase):
    if phase is None:
        return {"wing_f.L": (0.0, 0.3), "wing_f.R": (0.0, -0.3), "wing_b.L": (0.0, 0.2), "wing_b.R": (0.0, -0.2)}
    f = 0.7 * math.sin(phase)
    return {"wing_f.L": (0.0, f), "wing_f.R": (0.0, -f), "wing_b.L": (0.0, f * 0.8), "wing_b.R": (0.0, -f * 0.8),
            "abdomen": 0.1 * math.cos(phase)}


def ember_bob(arm, phase):
    arm.location.z = 0.04 * math.sin(phase + 1.0) if phase is not None else 0.0


SPECS["emberwing_moth"] = dict(parts=EMBER_PARTS, bones=EMBER_BONES, skin=EMBER_BODY, sculpt=no_sculpt,
                               dress=no_dress, props=ember_props, size=1.3, target=(0.0, 0, 0.5), lit=True)
POSES["emberwing_moth"] = ember_pose
BOBS["emberwing_moth"] = ember_bob


def make_creature(cid, art=True):
    """Build, paint, render frames, export the glb and copy it to the game."""
    return make_monster(cid, art)


if __name__ == "__main__" and "--" in sys.argv:
    for cid in sys.argv[sys.argv.index("--") + 1:]:
        print("menagerie_model:", make_creature(cid))
