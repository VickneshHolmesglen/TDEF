"""Sanctuary villagers as rigged painted models (2026-12-26).

Eight townsfolk for the Sanctuary town (TownVillagers): farmer, goodwife,
smith, elder, boy, girl, and a second colourway of the farmer and goodwife.
They share one stocky biped rig (children are the same build, scaled, with a
bigger head) and read by silhouette at about 45 px: straw hat, headscarf and
long skirt, apron, bent robe with a staff, small and quick.

Run headless from the repo root; previews and raw exports go to <work_dir>,
the models to assets/art/units3d/<id>.glb:

    blender --background --factory-startup --python tools/asset-pipeline/blender/villagers.py -- <work_dir> [id ...]

Conventions as in rigged_monster.py: metres, faces +X, Y is the left, Z up.
"""
import builtins
import io
import os
import sys

_ARGS = sys.argv[sys.argv.index("--") + 1:]
WORK = _ARGS[0].replace("\\", "/").rstrip("/") + "/"
ROOT = os.getcwd().replace("\\", "/") + "/"


def open(path, *args, **kwargs):  # noqa: A001
    """The shared scripts name G:/TDef; point them at this checkout instead."""
    if isinstance(path, str) and path.endswith(".py"):
        text = builtins.open(path.replace("G:/TDef/", ROOT), encoding="utf-8").read()
        return io.StringIO(text.replace("G:/TDef/", ROOT))
    return builtins.open(path, *args, **kwargs)


exec(open(ROOT + "tools/asset-pipeline/blender/bestiary.py").read())
RAW = WORK
_bake_full = bake_lit


def bake_lit(mid, parts=None):
    """They are drawn about 45 px tall, so a 512 px texture is plenty."""
    return _bake_full(mid, parts, size=512)


SKIN = "#d3a27a"
SKIN_OLD = "#c79c7c"
STRAW = "#d8b45a"
STRAW_DK = "#a57f35"
WOOD = "#7a5433"
BOOT = "#4a3322"
LINEN = "#e6d9bd"
EYE = "#2a1e16"


def _scaled(v, k):
    return tuple(c * k for c in v) if isinstance(v, tuple) else v * k


def townsfolk(k=1.0, head=1.0, girth=1.0):
    """(parts, bones) of a stocky 1.55 m adult, scaled by k. head enlarges the
    head (children), girth widens the torso."""
    h = 1.33  # neck base; the head grows up from here
    parts = [
        ("ell", (0.0, 0, 0.78), (0.14 * girth, 0.18 * girth, 0.13)),
        ("ell", (0.01, 0, 0.96), (0.15 * girth, 0.19 * girth, 0.16)),
        ("ell", (0.0, 0, 1.15), (0.14, 0.22, 0.13)),
        ("cap", (0.0, 0, 1.2), (0.02, 0, 1.36), 0.065, 0.06),
        ("ell", (0.03, 0, h + 0.13 * head), (0.125 * head, 0.115 * head, 0.14 * head)),
        ("ell", (0.15 * head, 0, h + 0.1 * head), (0.03 * head, 0.025 * head, 0.025 * head)),
        ("cap", (0.0, 0.21, 1.17), (-0.02, 0.3, 0.95), 0.07, 0.055),
        ("cap", (-0.02, 0.3, 0.95), (0.06, 0.32, 0.75), 0.055, 0.045),
        ("ell", (0.08, 0.32, 0.69), (0.055, 0.05, 0.06)),
        ("cap", (0.0, 0.1, 0.72), (0.02, 0.12, 0.4), 0.1, 0.075),
        ("cap", (0.02, 0.12, 0.4), (-0.02, 0.13, 0.09), 0.072, 0.06),
        ("cap", (-0.04, 0.13, 0.05), (0.14, 0.14, 0.045), 0.06, 0.052),
    ]
    out = []
    for p in parts:
        out.append((p[0],) + tuple(_scaled(v, k) for v in p[1:]))
    s = lambda *v: _scaled(v, k)
    bones = biped_bones(s(0.0, 0, 0.76), (s(0.01, 0, 0.92), s(0.01, 0, 1.08), s(0.0, 0, 1.22)),
                        (s(0.01, 0, h - 0.03), s(0.04, 0, h + 0.27 * head)),
                        s(0.0, 0.21, 1.17), s(-0.02, 0.3, 0.95), s(0.06, 0.32, 0.75), s(0.09, 0.32, 0.65),
                        s(0.0, 0.1, 0.72), s(0.02, 0.12, 0.4), s(-0.02, 0.13, 0.09), s(0.14, 0.14, 0.04))
    return out, bones


def clothes(k, shirt, trousers, sleeves=None):
    """Painted shirt, sleeves, trousers and boots over the body."""
    def dress(body, arm):
        arm_y = lambda c: abs(c.y) > 0.235 * k
        paint_faces(body, lambda c, n: 0.8 * k < c.z < 1.27 * k and not arm_y(c), shirt)
        paint_faces(body, lambda c, n: 0.82 * k < c.z < 1.27 * k and arm_y(c), sleeves or shirt)
        paint_faces(body, lambda c, n: c.z <= 0.8 * k and not (c.z > 0.6 * k and arm_y(c)), trousers)
        paint_faces(body, lambda c, n: c.z < 0.2 * k, BOOT)
    return dress


def face(arm, k, head):
    hz = 1.33 + 0.15 * head
    for s in (-1, 1):
        on_bone(arm, "head", lambda s=s: ellipsoid((0.032 + 0.115 * head) * k, s * 0.045 * head * k, hz * k,
                                                   0.014 * k * head, 0.017 * k * head, 0.022 * k * head, EYE))


def hair(arm, k, head, key, long=False):
    top = (1.33 + 0.17 * head) * k
    on_bone(arm, "head", lambda: ellipsoid(-0.01 * k, 0, top, 0.135 * head * k, 0.13 * head * k, 0.13 * head * k, key))
    if long:
        for s in (-1, 1):  # two plaits
            on_bone(arm, "head", lambda s=s: limb((-0.03 * k, s * 0.13 * head * k, top - 0.03 * k),
                                                  (-0.06 * k, s * 0.17 * head * k, top - 0.27 * k),
                                                  0.045 * k, 0.03 * k, key))


def skirt(arm, k, key, hem=0.31, foot=0.13, trim=None):
    """A bell skirt on the hips: the feet peep out in front as they step."""
    on_bone(arm, "hips", lambda: (prism(0, 0, foot * k, hem * k, 0.165 * k, (0.93 - foot) * k, key, n=18, smooth=True),
                                  prism(0, 0, foot * k, (hem + 0.006) * k, (hem - 0.007) * k, 0.07 * k, trim or key,
                                        n=18, smooth=True)))


def farmer_props(scarf):
    def props(arm):
        face(arm, 1, 1)
        hair(arm, 1, 0.94, "#6b4a2c")
        on_bone(arm, "head", lambda: (  # wide straw hat
            prism(0.0, 0, 1.545, 0.31, 0.27, 0.025, STRAW, n=20, smooth=True),
            prism(0.0, 0, 1.56, 0.155, 0.12, 0.13, STRAW, n=16, smooth=True),
            prism(0.0, 0, 1.57, 0.163, 0.158, 0.035, scarf, n=16, smooth=True)))
        on_bone(arm, "chest", lambda: ellipsoid(0.01, 0, 1.26, 0.125, 0.14, 0.055, scarf))
        on_bone(arm, "hips", lambda: prism(0, 0, 0.8, 0.2, 0.2, 0.05, BOOT, n=16))
        on_bone(arm, "hand.R", lambda: (  # hay rake on the shoulder side
            limb((0.09, -0.33, 0.12), (0.09, -0.33, 1.62), 0.017, 0.017, WOOD),
            box(0.09, -0.33, 1.6, 0.035, 0.3, 0.04, WOOD),
            *[limb((0.09, -0.33 + d, 1.6), (0.18, -0.33 + d, 1.56), 0.012, 0.008, STRAW_DK)
              for d in (-0.12, -0.04, 0.04, 0.12)]))
    return props


def goodwife_props(dress_key, scarf, trim):
    def props(arm):
        face(arm, 1, 1)
        hair(arm, 1, 0.9, "#8a5a30")
        skirt(arm, 1, dress_key, trim=trim)
        on_bone(arm, "hips", lambda: ellipsoid(0.13, 0, 0.62, 0.13, 0.15, 0.27, LINEN))  # apron
        on_bone(arm, "head", lambda: (  # headscarf, knotted behind
            ellipsoid(-0.03, 0, 1.51, 0.142, 0.137, 0.14, scarf),
            ellipsoid(-0.15, 0, 1.4, 0.05, 0.075, 0.06, scarf)))
        on_bone(arm, "forearm.L", lambda: (  # basket of apples on the arm
            prism(0.1, 0.36, 0.6, 0.1, 0.14, 0.12, STRAW_DK, n=14, smooth=True),
            ellipsoid(0.13, 0.33, 0.73, 0.05, 0.05, 0.045, "#b8402e"),
            ellipsoid(0.05, 0.38, 0.73, 0.05, 0.05, 0.045, "#c65a34"),
            ellipsoid(0.12, 0.42, 0.73, 0.05, 0.05, 0.045, "#8fa03c"),
            limb((0.1, 0.24, 0.72), (0.1, 0.3, 0.9), 0.012, 0.012, WOOD),
            limb((0.1, 0.3, 0.9), (0.1, 0.42, 0.9), 0.012, 0.012, WOOD),
            limb((0.1, 0.42, 0.9), (0.1, 0.48, 0.72), 0.012, 0.012, WOOD)))
    return props


def smith_props(arm):
    face(arm, 1, 1)
    on_bone(arm, "head", lambda: (  # bald, big red beard and moustache
        ellipsoid(0.07, 0, 1.36, 0.1, 0.11, 0.1, "#9a4a22"),
        ellipsoid(0.09, 0, 1.29, 0.07, 0.08, 0.09, "#9a4a22"),
        ellipsoid(-0.02, 0, 1.44, 0.12, 0.125, 0.06, "#8a401d")))
    on_bone(arm, "hips", lambda: ellipsoid(0.12, 0, 0.62, 0.12, 0.2, 0.26, "#6e4526"))  # leather apron
    on_bone(arm, "spine", lambda: ellipsoid(0.07, 0, 1.0, 0.135, 0.16, 0.18, "#6e4526"))
    on_bone(arm, "hand.R", lambda: (limb((0.0, -0.32, 0.66), (0.34, -0.32, 0.72), 0.02, 0.02, WOOD),
                                    box(0.33, -0.32, 0.64, 0.1, 0.19, 0.12, "#6c7078")))


def elder_props(arm):
    face(arm, 1, 1)
    robe = "#5d6f86"
    skirt(arm, 1, robe, hem=0.27, foot=0.08, trim=STRAW)
    on_bone(arm, "head", lambda: (
        ellipsoid(-0.035, 0, 1.49, 0.135, 0.135, 0.12, "#e9e6dc"),
        ellipsoid(0.09, 0, 1.35, 0.075, 0.09, 0.075, "#efece2"),
        cone_at((0.1, 0, 1.35), 0.085, 0.34, "#efece2", axis=(0.12, 0, -1), n=12)))
    on_bone(arm, "chest", lambda: ellipsoid(0.0, 0, 1.25, 0.15, 0.2, 0.07, "#46566b"))
    on_bone(arm, "hand.R", lambda: (limb((0.12, -0.33, 0.0), (0.12, -0.33, 1.4), 0.02, 0.024, WOOD),
                                    ellipsoid(0.12, -0.33, 1.44, 0.05, 0.05, 0.06, WOOD)))


def merchant_props(arm):
    """The travelling merchant: big, feathered hat, moustache, long coat, a pack taller than his head."""
    face(arm, 1, 1)
    hair(arm, 1, 0.95, "#8d8478")
    skirt(arm, 1, "#7a3560", hem=0.29, foot=0.3, trim=STRAW)
    on_bone(arm, "head", lambda: (
        prism(-0.01, 0, 1.55, 0.25, 0.27, 0.03, "#3f7a3a", n=20, smooth=True),
        prism(-0.02, 0, 1.57, 0.15, 0.11, 0.16, "#3f7a3a", n=16, smooth=True),
        prism(-0.02, 0, 1.575, 0.158, 0.152, 0.04, STRAW, n=16, smooth=True),
        limb((-0.03, 0.14, 1.6), (-0.2, 0.22, 1.9), 0.03, 0.045, "#e0582f"),
        limb((0.155, 0.01, 1.4), (0.13, 0.14, 1.41), 0.032, 0.012, "#a89c8c"),
        limb((0.155, -0.01, 1.4), (0.13, -0.14, 1.41), 0.032, 0.012, "#a89c8c")))
    on_bone(arm, "chest", lambda: (
        ellipsoid(0.01, 0, 1.27, 0.13, 0.15, 0.06, "#e0b04a"),
        box(-0.27, 0, 1.0, 0.24, 0.4, 0.5, "#8a5a33"),
        limb((-0.27, -0.27, 1.57), (-0.27, 0.27, 1.57), 0.085, 0.085, "#b8462f"),
        limb((-0.27, -0.29, 1.0), (-0.27, 0.29, 1.0), 0.07, 0.07, "#4f7f9a"),
        ellipsoid(-0.25, 0.26, 1.24, 0.07, 0.05, 0.08, "#c98a3a")))
    on_bone(arm, "hips", lambda: (prism(0, 0, 0.8, 0.215, 0.215, 0.06, BOOT, n=16),
                                  ellipsoid(0.1, 0.18, 0.74, 0.05, 0.05, 0.07, STRAW)))


KID, KID_HEAD = 0.66, 1.4


def boy_props(arm):
    face(arm, KID, KID_HEAD)
    hair(arm, KID, KID_HEAD * 0.95, "#b5652b")
    on_bone(arm, "head", lambda: (cone_at((-0.03, 0, 1.13), 0.035, 0.1, "#b5652b", axis=(-0.5, 0.2, 1), n=8),
                                  cone_at((0.02, 0.02, 1.13), 0.03, 0.08, "#b5652b", axis=(0.4, 0.2, 1), n=8)))
    on_bone(arm, "chest", lambda: tuple(limb((0.1, s * 0.07, 0.56), (0.07, s * 0.075, 0.8), 0.014, 0.014, BOOT)
                                        for s in (-1, 1)))


def girl_props(arm):
    face(arm, KID, KID_HEAD)
    hair(arm, KID, KID_HEAD * 0.95, "#e0b85c", long=True)
    skirt(arm, KID, "#d9912f", hem=0.33, foot=0.24, trim=LINEN)
    on_bone(arm, "head", lambda: tuple(ellipsoid(-0.03, s * 0.05, 1.18, 0.03, 0.05, 0.035, "#c2483a") for s in (-1, 1)))


def _add(mid, body, dress, props, pose_fn, skin=SKIN, k=1.0):
    parts, bones = body
    SPECS[mid] = dict(parts=parts, bones=bones, skin=skin, sculpt=no_sculpt, dress=dress, props=props,
                      size=2.0 * k, target=(0.0, 0, 0.82 * k), lit=True, voxel=0.016 * k)
    POSES[mid] = pose_fn
    BOBS[mid] = heavy_bob


def stroll(stride=0.5, arm=0.5, carry=None, lean=0.0):
    """A walk; carry pins the arms that hold something: {bone: radians}."""
    def pose_fn(phase):
        p = biped_pose(phase, stride=stride, knee=0.7, arm=arm, sway=0.03)
        p["spine"] = p.get("spine", 0.0) + lean
        p["head"] = p.get("head", 0.0) - lean * 0.6
        p.update(carry or {})
        return p
    return pose_fn


ADULT = townsfolk()
RAKE = {"upper_arm.R": 0.0, "forearm.R": 0.0}
BASKET = {"upper_arm.L": 0.1, "forearm.L": 0.35}
_add("villager_farmer", ADULT, clothes(1, "#c9b48a", "#5b6b3a"), farmer_props("#b5432f"), stroll(carry=RAKE))
_add("villager_farmer_b", ADULT, clothes(1, "#6f93a8", "#6a4c30"), farmer_props("#e0c060"), stroll(carry=RAKE))
_add("villager_goodwife", ADULT, clothes(1, "#a8473a", "#7a2f2a", LINEN), goodwife_props("#a8473a", "#e8cf8a", "#7a2f2a"),
     stroll(0.35, 0.35, BASKET))
_add("villager_goodwife_b", ADULT, clothes(1, "#4f8a6a", "#35604a", LINEN), goodwife_props("#4f8a6a", "#d8e0d0", "#35604a"),
     stroll(0.35, 0.35, BASKET))
_add("villager_smith", townsfolk(girth=1.2), clothes(1, "#8a8f96", "#4a4038", SKIN), smith_props,
     stroll(0.5, 0.3, {"upper_arm.R": 0.1}))
_add("villager_elder", ADULT, clothes(1, "#5d6f86", "#46566b"), elder_props,
     stroll(0.25, 0.2, {"upper_arm.R": 0.0, "forearm.R": 0.0}, lean=0.12), skin=SKIN_OLD)
_add("villager_merchant", townsfolk(girth=1.25), clothes(1, "#7a3560", "#4a4038", "#e6d9bd"), merchant_props,
     stroll(0.4, 0.35, lean=0.04))
_add("villager_boy", townsfolk(KID, KID_HEAD), clothes(KID, "#4d86b8", "#7a5a38"), boy_props, stroll(0.7, 0.8), k=KID)
_add("villager_girl", townsfolk(KID, KID_HEAD), clothes(KID, "#d9912f", "#d9912f", LINEN), girl_props,
     stroll(0.55, 0.7), k=KID)

VILLAGERS = [m for m in SPECS if m.startswith("villager_")]
for _mid in _ARGS[1:] or VILLAGERS:
    print("VILLAGER", make_monster(_mid))
