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


def make_creature(cid, art=True):
    """Build, paint, render frames, export the glb and copy it to the game."""
    return make_monster(cid, art)


if __name__ == "__main__" and "--" in sys.argv:
    for cid in sys.argv[sys.argv.index("--") + 1:]:
        print("menagerie_model:", make_creature(cid))
