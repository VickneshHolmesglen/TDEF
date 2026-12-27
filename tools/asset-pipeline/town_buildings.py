"""The Sanctuary's buildings as 3D models (ADR-0047): 7 buildings x 5 tiers, the
bounty board and the merchant's wagon, modelled after the paintings in assets/art/sanctuary/town.

    python tools/asset-pipeline/town_buildings.py [building_id ...]

Writes assets/art/sanctuary/town3d/<id>_tier_<n>.glb (reimport with the Godot editor
afterwards). Every tier is a composition of town_parts.py; fit() then turns it to the
town's three-quarter view and sizes it so that, seen by the town camera, it fills
TIER_SHARE of the footprint in assets/data/sanctuary_buildings with its front edge on
the building's `position`. The model's origin is that point.
"""
import re
import sys
from pathlib import Path

from town_parts import *

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/art/sanctuary/town3d"
CAMERA_PITCH = math.radians(50.0)  # Hd2dSceneryProfile.camera_pitch_deg
YAW = math.radians(-30.0)          # front to the lower left, right flank in view
TIER_SHARE = {1: 0.62, 2: 0.74, 3: 0.84, 4: 0.93, 5: 1.0}

BLUE, PURPLE, RED, TEAL, COPPER = "#3f68b4", "#7443b0", "#b22f30", "#1f8790", "#4c9a76"
LIFT = 1.6  # the slab's top above the grass, town px
SLATE, CLAY = "#4c5b78", "#b04a34"


# -- castle ----------------------------------------------------------------
def castle(m, t):
    if t == 1:
        plinth(m, 104, 88, "#a08355", soil=True)
        for a, b in (((-42, 32), (-13, 32)), ((13, 32), (42, 32)), ((42, 32), (42, -32)), ((42, -32), (-42, -32)), ((-42, -32), (-42, 32))):
            palisade(m, a, b)
        m.box(0, 0, 32, 24, 21, 3, WOOD, PLANKS, foot=0.75)
        m.beam((-13, 23, 32), (13, 23, 32), 4, WOOD_DARK)
        for sx in (-1, 1):
            with m.at(sx * 25, 22, 35):
                banner(m, 10, 19, BLUE, )
        with m.at(12, 0, -12):
            frame_posts(m, 20, 20, 44)
            m.box(0, 30, 0, 24, 3, 24, WOOD, PLANKS)
            m.box(0, 33, 11, 24, 6, 1.5, WOOD, PLANKS)
            m.box(11, 33, 0, 1.5, 6, 24, WOOD, PLANKS)
            hip(m, 0, 45, 0, 22, 22, 17, "#c08b4a", 5, None, THATCH)
            flag(m, 0, 60, 0, BLUE)
        with m.at(-22, 0, -12):
            wall(m, 0, 0, 0, 26, 14, 24, WOOD, PLANKS, False, False)
            gable(m, 0, 14, 0, 26, 24, 12, "#c08b4a", 4, WOOD_DARK, WOOD, PLANKS, kind=THATCH)
        crate(m, -30, 42), crate(m, -21, 43, 6, 30)
        brazier(m, 20, 0, 42)
        return
    g = {2: 0, 3: 1, 4: 2, 5: 3}[t]
    w, d = 88 + 6 * g, 72 + 6 * g
    plinth(m, w + 24, d + 40, "#a09078")
    hw = 30 + 4 * g
    # Curtain wall with its gate.
    wall(m, 0, 0, 0, w, hw, d, quoins=False)
    merlons(m, 0, hw, 0, w, d)
    deck(m, hw, w, d)
    with m.at(0, 0, d / 2):
        m.box(0, 0, 1, 26, hw * 0.94, 5, STONE_LITE, MASONRY, foot=0.8)
        with m.at(0, 0, 3.6):
            door(m, 15, 21)
        for sx in (-1, 1):
            with m.at(sx * w * 0.31, hw * 0.9, 0.6):
                banner(m, 11, 24 + g, BLUE)
    with m.at(w / 2, 0, 0, 90):
        for sx in (-1, 0, 1):
            with m.at(sx * d * 0.29, 12, 0.3):
                window(m, 5, 11)
    steps(m, 0, d / 2 + 3, 18, 2 + g // 2)
    if t == 2:
        with m.at(-10, hw, -6):
            wall(m, 0, 0, 0, 46, 18, 38, "#a87443", PLANKS, False)
            with m.at(0, 3, 19):
                timbers(m, 46, 15, 4)
                for x in (-12, 12):
                    with m.at(x, 3, 0.6):
                        window(m, 5, 8)
            gable(m, 0, 18, 0, 38, 46, 20, BLUE, turn=90, wall_color="#a87443", wall_kind=PLANKS)
        with m.at(26, hw, -14):
            m.box(0, 0, 0, 18, 32, 18, "#a87443", PLANKS)
            with m.at(0, 20, 9.2):
                window(m, 5, 8)
            hip(m, 0, 32, 0, 18, 18, 14, BLUE)
            flag(m, 0, 48, 0, BLUE)
        for x in (-w / 2, w / 2):
            brazier(m, x, hw + 5, d / 2, 1.2)
    else:
        # The keep's hall behind the wall.
        kw, kd, kh = 58 + 6 * g, 40 + 3 * g, hw + 20 + 9 * g
        for x in (-kw / 2 - 3, kw / 2 + 2):
            crate(m, x, d / 2 - 11, 7, 15, hw)
            barrel(m, x + 7, d / 2 - 9, 3, 7, hw)
            bush(m, x, 10, 4, hw)
        wall(m, 0, 0, -8, kw, kh, kd, STONE_LITE)
        gable(m, 0, kh, -8, kd, kw, 18 + 2 * g, BLUE, turn=90)
        with m.at(0, kh - 24 - 3 * g, kd / 2 - 8):
            m.box(0, 0, 1.5, 23, 22 + 3 * g, 7, STONE_LITE, MASONRY)
            gable(m, 0, 22 + 3 * g, 0, 23, 12, 17, BLUE, 3)
            with m.at(0, 1, 5.2):
                window(m, 12, 26 + 3 * g, GOLD)
        for sx in (-1, 1):
            with m.at(sx * (kw * 0.36), kh - 17, kd / 2 - 7.6):
                window(m, 5, 11, GOLD)
        with m.at(kw / 2, kh - 19, -8, 90):
            for x in (-9, 9):
                with m.at(x, 0, 0.4):
                    window(m, 6, 13, GOLD)
        # Corner towers of the wall.
        for i, (sx, sz) in enumerate(((-1, 1), (1, 1), (1, -1), (-1, -1))):
            tall = hw + (14 if sz > 0 else 26) + 4 * g
            roofed = t == 5 or (t == 4 and i != 1) or (t == 3 and i == 3)
            top = turret(m, sx * w / 2, 0, sz * d / 2, 9 + g * 0.5, tall, BLUE if roofed else None, 27 + g)
            if roofed and (t >= 4 or i == 3):
                flag(m, sx * w / 2, top, sz * d / 2, BLUE, 11, 10)
        # The great tower.
        th = kh + 24 + 14 * g
        with m.at(-4 if t < 5 else 0, 0, -d / 2 + 8):
            r = 10 + g
            m.box(0, 0, 0, r * 2, th, r * 2, STONE_LITE, MASONRY)
            for y in (th * 0.62, th * 0.84):
                for a in (0, 90):
                    with m.at(0, y, 0, a):
                        with m.at(0, 0, r + 0.3):
                            window(m, 5.5, 12, GOLD)
            merlons(m, 0, th + 3, 0, r * 2 + 3, r * 2 + 3, STONE_LITE, 4.4)
            hip(m, 0, th + 4, 0, r * 2 - 4, r * 2 - 4, 32 + 4 * g, BLUE, 2)
            flag(m, 0, th + 38 + 4 * g, 0, BLUE)
            if t >= 4:
                with m.at(0, th * 0.82, r + 1.4):
                    banner(m, 9, 24, BLUE)
        if t == 5:
            for sx in (-1, 1):
                top = turret(m, sx * kw / 2, 0, -8 + kd / 2, 6.5, kh + 16, BLUE, 24, STONE_LITE)
                turret(m, sx * kw / 2, 0, -8 - kd / 2, 6.5, kh + 26, BLUE, 26, STONE_LITE)
    if t >= 4:
        for sx in (-1, 1):
            post(m, sx * 16, d / 2 + 16, 13)
            with m.at(sx * 16, 12, d / 2 + 19.8):
                banner(m, 5.5, 10, BLUE)
            for i in range(3):
                cypress(m, sx * (w / 2 - 6 - i * 9), d / 2 + 9 + i % 2 * 3, 24 + 3 * (i % 2))
        for z in (-20, 0, 20):
            cypress(m, w / 2 + 8, z, 25)
    else:
        for x, z in ((-w / 2 + 8, d / 2 + 9), (w / 2 - 6, d / 2 + 8)):
            bush(m, x, z, 5)
        crate(m, -w / 2 + 20, d / 2 + 11), crate(m, w / 2 - 18, d / 2 + 10, 7, -20)
        for sx in (-1, 1):
            lantern(m, sx * 14, 7, d / 2 + 10)
            m.box(sx * 14, 0, d / 2 + 10, 1.4, 7, 1.4, IRON)


# -- seer's tower ----------------------------------------------------------
def observatory(m, y, r, t):
    m.cyl(0, y - 5, 0, r * 0.96, r * 1.3, 5, STONE_DARK, n=18)
    m.cyl(0, y, 0, r * 1.3, r * 1.3, 5, STONE_LITE, MASONRY, n=18)
    m.ring(0, y + 5, 0, r * 1.28, 0.9, GOLD)
    m.ball(0, y + 3, 0, r * 1.02, PURPLE, TILES, n=18, rows=7, half=True, squash=1.15)
    for a in range(0, 180, 45):
        m.ring(0, y + 3, 0, r * 1.04, 0.8, GOLD, n=28, pitch=90, turn=a)
    m.ring(0, y + 4, 0, r * 1.05, 1.2, GOLD)
    if t < 5:
        finial(m, 0, y + 2 + r * 1.17, 0, 1.6, "#d9d2ff")
    else:  # the crystal's mount
        m.cyl(0, y + 1 + r * 1.17, 0, 3.4, 1.6, 4.5, GOLD, METAL, n=8)
    with m.at(0, y, 0, -40):
        m.box(0, 3, r * 0.9, r * 0.55, r * 0.8, r * 0.5, GLOW, WINDOW)
        m.beam((0, y * 0 + r * 0.55, r * 0.5), (0, r * 1.25, r * 1.75), 4.4, "#c98f42", METAL)
        m.beam((0, r * 1.2, r * 1.68), (0, r * 1.32, r * 1.86), 6, GOLD, METAL)


def seers_tower(m, t):
    pale = "#c9b8b0"
    if t == 1:
        plinth(m, 92, 80, "#a093a0")
        with m.at(-8, 0, -6):
            wall(m, 0, 0, 0, 44, 24, 40, "#a87443", PLANKS, False)
            with m.at(0, 0, 20.2):
                timbers(m, 44, 24, 3)
                with m.at(-12, 7, 0.6):
                    window(m, 9, 13)
                with m.at(8, 0, 0.2):
                    door(m, 11, 18, WOOD_DARK)
            with m.at(22.2, 0, 0, 90):
                timbers(m, 40, 24, 3)
                with m.at(0, 7, 0.6):
                    window(m, 9, 13)
            gable(m, 0, 24, 0, 40, 44, 15, "#b08a58", turn=90, trim=WOOD_DARK, wall_color="#a87443", wall_kind=PLANKS, kind=PLANKS)
        with m.at(24, 0, -10):
            m.box(0, 0, 0, 24, 40, 24, "#a87443", PLANKS, foot=0.75)
            m.box(0, 40, 0, 29, 3, 29, WOOD_DARK, PLANKS)
            for s in (-1, 1):
                fence_y = 43
                m.beam((s * 13.5, fence_y + 5, -13.5), (s * 13.5, fence_y + 5, 13.5), 1.8, WOOD)
                m.beam((-13.5, fence_y + 5, s * 13.5), (13.5, fence_y + 5, s * 13.5), 1.8, WOOD)
                for q in (-1, 1):
                    m.box(s * 13.5, fence_y, q * 13.5, 2.4, 7, 2.4, WOOD_DARK)
            telescope(m, 0, 43, -2, -35, 1.25)
            with m.at(0, 38, 12.4):
                banner(m, 13, 28, PURPLE, "#cfc4ff")
        fence(m, (18, 34), (40, 34)), fence(m, (41, 32), (41, 6))
        crate(m, 14, 26), barrel(m, -36, 24), lantern(m, 41, 10, 33)
        return
    if t == 5:
        plinth(m, 104, 92, "#a093a0")
        # Three storeys, each slimmer than the one below, with roofs between them.
        m.cyl(0, 0, 0, 27, 26, 28, pale, MASONRY, n=20, foot=0.7)
        m.cyl(0, 26, 0, 28, 28, 2.4, STONE_LITE, n=20)
        m.cyl(0, 28, 0, 31, 17, 13, PURPLE, TILES, n=20, cap=False, foot=0.8)
        m.ring(0, 28.4, 0, 30.6, 0.7, GOLD)
        m.cyl(0, 38, 0, 18, 16, 50, pale, MASONRY, n=20)
        m.cyl(0, 86, 0, 16, 20, 4, STONE_DARK, n=20, cap=False)
        m.cyl(0, 90, 0, 21, 12, 10, PURPLE, TILES, n=20, cap=False, foot=0.8)
        m.ring(0, 90.4, 0, 20.6, 0.7, GOLD)
        m.cyl(0, 98, 0, 12.6, 12, 34, pale, MASONRY, n=18)
        observatory(m, 132, 14, t)
        # The seer's crystal over the dome, in two thin hoops.
        for k, h in ((1, 12), (-1, 7)):
            with m.at(0, 161, 0, 20, pitch=0 if k > 0 else 180):
                m.cyl(0, 0, 0, 4.6, 0, h, "#6a3fd0", MAGIC, n=6, smooth=False)
        for turn in (25, 115):
            m.ring(0, 163, 0, 10, 0.45, GOLD, n=28, pitch=90, turn=turn)
        with m.at(0, 0, 0, -4):
            with m.at(0, 0, 26.4):
                door(m, 12, 19, GOLD)
        for a, y, r, h in ((-42, 7, 26.4, 15), (32, 7, 26.4, 15), (66, 7, 26.4, 15), (-30, 44, 17.6, 18), (52, 60, 17.2, 18)):
            with m.at(0, y, 0, a):
                with m.at(0, 0, r):
                    window(m, 6.5, h, GOLD)
        for a in (-52, 52):
            with m.at(0, 105, 0, a):
                with m.at(0, 0, 12.5):
                    window(m, 5, 16, GOLD)
        with m.at(0, 126, 0):
            with m.at(0, 0, 13.2):
                banner(m, 9.5, 28, PURPLE, "#d9d2ff")
        # The stair from the lower roof round the middle storey.
        n = 44
        for i in range(n):
            f = i / n
            with m.at(0, 41 + 40 * f, 0, -78 + 400 * f):
                r = 20.4 - 1.6 * f
                m.box(0, -3, r, 4.4, 3, 7.5, STONE_LITE)
                m.box(0, -5, r - 1, 4.4, 2, 5, STONE_DARK)
                m.box(0, 0, r + 3.4, 4.4, 3.4, 1.3, "#e2d6c8")
                if i % 5 == 0:
                    m.box(0, 0, r + 3.4, 2, 6, 2, GOLD, METAL)
        # Turrets hanging from the walls, one standing at the foot.
        for a, dist, y, r, h in ((74, 18, 62, 5.6, 22), (-70, 13, 104, 4.8, 18), (150, 15, 100, 5, 26)):
            x, z = math.sin(math.radians(a)) * dist, math.cos(math.radians(a)) * dist
            m.cyl(x, y - 11, z, 0.8, r * 1.1, 11, STONE_DARK, n=12, cap=False)
            turret(m, x, y, z, r, h, PURPLE, 20, pale, slits=1, star=GOLD)
        turret(m, -31, 0, 6, 8, 56, PURPLE, 27, pale, slits=3, star=GOLD)
        # The study, as at the lower tiers.
        with m.at(29, 0, 4):
            wall(m, 0, 0, 0, 24, 26, 30, pale)
            gable(m, 0, 26, 0, 24, 30, 15, PURPLE, 4, GOLD, pale)
            with m.at(0, 6, 15.2):
                window(m, 9, 20, GOLD)
            with m.at(12.2, 6, 0, 90):
                for x in (-7, 7):
                    with m.at(x, 0, 0):
                        window(m, 6, 15, GOLD)
        with m.at(0, 0, 0, -62):
            ivy_at(m, 0, 3, 26.6, 10, 24, 13)
        ivy_at(m, 38, 2, 19.4, 4, 18, 7)
        for x, z, h in ((-38, 26, 26), (-24, 34, 19), (22, 34, 20), (44, 28, 24)):
            cypress(m, x, z, h)
        for x, z in ((-31, 33), (31, 33), (-43, 14), (14, 37)):
            bush(m, x, z, 4.6, bloom="#d8b8f0")
        steps(m, -2, 27, 15, 3)
        return
    g = t - 2
    plinth(m, 98 + 5 * g, 88 + 4 * g, "#a093a0")
    # The house round the tower's foot, one floor more from tier 3.
    floors = 1 if t == 2 else 2
    h = 25 * floors
    wall(m, -14, 0, 4, 46, h, 46, pale)
    with m.at(-14, 0, 27):
        for f in range(floors):
            for x in (-14, 14):
                if f or x < 0:
                    with m.at(x, 8 + 25 * f, 0.4):
                        window(m, 7, 12, STONE_LITE if t < 4 else GOLD)
        with m.at(8, 0, 0.2):
            door(m, 12, 19)
        if floors == 2:
            with m.at(0, 25, 0):
                timbers(m, 46, 24, 4)
    gable(m, -14, h, 4, 46, 46, 20 + 2 * g, PURPLE, wall_color=pale)
    rw = 30 + 2 * g
    wall(m, 24, 0, 6, rw, h - 6 * (floors - 1) - 3, 36, pale)
    hip(m, 24, h - 6 * (floors - 1) - 3, 6, rw, 36, 17, PURPLE)
    with m.at(24 + rw / 2, 0, 6, 90):
        for x in (-9, 9):
            for f in range(floors):
                with m.at(x, 8 + 22 * f, 0.4):
                    window(m, 6, 11, STONE_LITE if t < 4 else GOLD)
    with m.at(24, 7, 24.4):
        window(m, 8, 12)
    th = 62 + 17 * g
    with m.at(6, 0, -14):
        r = 17 + g
        m.cyl(0, 0, 0, r * 1.08, r * 0.94, th, pale, MASONRY, n=18, foot=0.7)
        for a in (0, 50, -45):
            with m.at(0, th - 26, 0, a):
                with m.at(0, 0, r * 0.98):
                    window(m, 6, 13, GOLD) if a else banner_at(m, 11, 27, PURPLE)
        observatory(m, th, r, t)
    if t == 4:
        turret(m, -39, 0, -14, 8, 66, PURPLE, 32, pale, star=GOLD)
        turret(m, 42, 0, -14, 8, 74, PURPLE, 32, pale, star=GOLD)
        for x, z, k in ((-44, 28, 28), (-24, 38, 22), (46, 26, 28), (24, 38, 20)):
            cypress(m, x, z, k)
        for x, z in ((-34, 36), (34, 36), (14, 40)):
            bush(m, x, z, 4.6, bloom="#eee6fb")
    else:
        fence(m, (12, 38), (42, 38))
        barrel(m, -40, 34), crate(m, 34, 33, 7), bush(m, -30, 37, 4.5, bloom="#e8c84a")
        lantern(m, 43, 11, 38), lantern(m, -6, 14, 32, s=0.9)
    steps(m, -6, 27, 15, 2)


def banner_at(m, w, h, color):
    with m.at(0, 16, 0.4):
        banner(m, w, h, color, "#d9d2ff")


# -- armoury ---------------------------------------------------------------
def shop_front(m, w, h, awn, color=RED):
    """Lit shop opening with shelves and an awning (own frame, on a wall)."""
    arch(m, w + 7, h + 6, STONE_LITE, MASONRY, 0.6)
    arch(m, w, h, "#ffb347", WINDOW, 1.0)
    for y in (0.3, 0.55):
        m.box(0, h * y, 1.1, w * 0.9, 1.2, 1.2, WOOD_DARK)
        for i in range(4):
            m.box(-w * 0.34 + w * 0.22 * i, h * y + 1.2, 1.1, 2, 3.4, 1, "#7a4a2a")
    m.box(0, 0, 3, w * 0.62, 6, 4, WOOD, PLANKS)
    with m.at(0, h * 0.86, 1.5):
        awning(m, w + 8, awn, 6, color)


def armoury(m, t):
    if t == 1:
        plinth(m, 100, 76, "#a59270")
        frame_posts(m, 76, 48, 30)
        m.box(0, 0, -23, 74, 29, 2, "#a87443", PLANKS)
        m.box(36, 0, -8, 2, 29, 30, "#a87443", PLANKS)
        for y in (8, 16, 23):
            m.box(4, y, -19, 58, 1.4, 6, WOOD, PLANKS)
            for i in range(7):
                m.box(-20 + i * 8, y + 1.4, -18, 4, 4, 4, "#c9a56a" if i % 2 else "#7a4a2a")
        m.box(0, 12, -21.6, 50, 14, 0.5, GLOW, WINDOW)
        gable(m, 0, 32, 0, 50, 78, 17, "#b98a55", turn=90, trim=WOOD_DARK, wall_color="#a87443", wall_kind=PLANKS, kind=PLANKS)
        with m.at(-20, 30, 25):
            awning(m, 32, 13, 9, RED)
        m.box(-2, 0, 20, 20, 9, 9, WOOD, PLANKS)
        rack(m, -36, 30), barrel(m, 40, 28), crate(m, 24, 22)
        shield(m, -30, 5, 34, 4, RED)
        return
    g = t - 2
    roof = CLAY if t < 4 else SLATE
    trim = WOOD_DARK if t < 4 else GOLD
    w, d = 62 + 4 * g, 54 + 2 * g
    h = (34, 50, 50, 54)[g]
    plinth(m, w + 48, d + 40, "#ab9a7e")
    wall(m, -8, 0, 0, w, h, d, "#c4b08a")
    gable(m, -8, h, 0, w, d, 27 + 2 * g, roof, 5, trim, "#c4b08a" if t > 3 else "#d8c49a")
    with m.at(-8, 0, d / 2 + 0.3):
        with m.at(0, 0, 0):
            shop_front(m, 27, 28, 13, RED)
        if t == 3:
            with m.at(0, 33, 0):
                timbers(m, w, 17, 4)
        if t < 4:
            with m.at(0, h, 0):
                m.beam((-w * 0.3, 0, 0.6), (0, 24, 0.6), 2, WOOD_DARK)
                m.beam((w * 0.3, 0, 0.6), (0, 24, 0.6), 2, WOOD_DARK)
                m.box(0, 0, 0.6, 2, 24, 1.4, WOOD_DARK)
            with m.at(0, h - 13, 0.6) if t == 3 else m.at(0, h + 5, 1.2):
                window(m, 8, 10)
        else:
            with m.at(0, h - 12, 0.6):
                window(m, 15, 30, GOLD)
    with m.at(-8 + w / 2, 0, 0, 90):
        for x in (-14, 12):
            for y in ((10,) if t == 2 else (30,) if t == 3 else (12, 33)):
                with m.at(x, y, 0.4):
                    window(m, 7, 13, STONE_LITE if t < 4 else GOLD)
    chimney(m, 6, h, -14, 32 + g * 2, 11)
    if t >= 3:  # the side workshop under its lean-to
        lx = -8 + w / 2 + 13
        m.box(lx, 0, -4, 26, 21, d - 14, "#c4b08a" if t > 3 else "#a87443", MASONRY if t > 3 else PLANKS, foot=0.75)
        with m.at(lx + 13, 0, -4, 90):
            for x in (-10, 10):
                with m.at(x, 6, 0.4):
                    window(m, 7, 11)
        with m.at(-8 + w / 2, 34, -4, 90):
            q = [(-d / 2 + 3, -13, 31), (d / 2 - 3, -13, 31), (d / 2 - 3, 0, 0), (-d / 2 + 3, 0, 0)]
            m.poly(q, roof if t < 5 else RED, TILES if t < 5 else CLOTH)
            m.poly(q[::-1], WOOD_DARK)
            m.beam(q[0], q[1], 2.2, trim, METAL if trim == GOLD else PLAIN)
        for z in (-d / 2 + 4, d / 2 - 10):
            m.box(lx + 16, 0, z, 3, 21, 3, WOOD_DARK)
    if t >= 4:  # flanking buttress towers with banners
        for sx in (-1, 1):
            bx = -8 + sx * (w / 2 - 3)
            m.box(bx, 0, d / 2 + 3, 14, h + 9, 11, "#c4b08a", MASONRY, foot=0.75)
            merlons(m, bx, h + 12, d / 2 + 3, 13, 10, "#c4b08a", 3.6)
            with m.at(bx, h + 5, d / 2 + 9):
                banner(m, 11, 32, RED)
            if t == 5:
                spire(m, bx, h + 14, d / 2 + 3, 6, 17, SLATE, 4)
            elif sx < 0:
                flag(m, bx, h + 14, d / 2 + 3, RED, 16)
    if t == 5:  # lantern cupola and a chapel-like flank
        with m.at(-8, h + 27, -6):
            m.cyl(0, 0, 0, 9, 9, 6, "#c4b08a", MASONRY, n=8, smooth=False)
            m.cyl(0, 6, 0, 7.4, 7.4, 11, GLOW, WINDOW, n=8, smooth=False)
            for i in range(8):
                a = math.tau * (i + 0.5) / 8
                m.box(math.sin(a) * 7.6, 6, math.cos(a) * 7.6, 1.4, 11, 1.4, GOLD, METAL)
            m.cyl(0, 17, 0, 9.4, 9.4, 1.6, GOLD, METAL, n=8)
            m.ball(0, 18, 0, 8.4, SLATE, TILES, n=8, rows=5, half=True, squash=1.1)
            finial(m, 0, 27, 0, 1.5)
        with m.at(-8 + w / 2 - 2, 0, -16):
            wall(m, 6, 0, 0, 34, h - 8, 28, "#c4b08a")
            gable(m, 6, h - 8, 0, 28, 34, 24, SLATE, turn=90)
            with m.at(23.4, 14, 0, 90):
                window(m, 12, 32, GOLD)
    rack(m, -8 - w / 2 + 5, d / 2 + 14, 0, 18, 6, RED if t > 2 else None)
    rack(m, 20, d / 2 + 14, 0, 22, 8, RED if t > 3 else None)
    if t < 4:
        barrel(m, 8, d / 2 + 13), crate(m, w / 2 + 6, d / 2 + 4), barrel(m, w / 2 + 14, d / 2 - 2, 3)
    else:
        for x in (-24, 6):
            post(m, x, d / 2 + 14, 13, 6)
        post(m, w / 2 + 12, d / 2 + 14, 13, 6)
    with m.at(-8 - w / 2, 30, d / 2 + 2, -90):
        m.beam((0, 3, 0), (0, 3, 11), 1.3, IRON, METAL)
        lantern(m, 0, -5, 9, hang=True)


# -- blacksmith ------------------------------------------------------------
def hearth(m, w, h, hood=True):
    """The burning forge mouth (own frame, on a wall)."""
    arch(m, w + 8, h + 7, STONE_LITE, MASONRY, 0.8)
    arch(m, w, h, "#ff7a22", FIRE, 1.2)
    arch(m, w * 0.62, h * 0.6, "#ffd061", FIRE, 1.5)
    m.box(0, 0, 4, w + 4, 6, 8, STONE_DARK, MASONRY)
    m.box(0, 6, 4, w - 2, 1.6, 5.6, "#ffb347", FIRE)
    for i in range(4):
        m.cyl(-w * 0.3 + w * 0.2 * i, 7, 4, 2.2, 0, 7 + 3 * (i % 2), "#ffa53a", FIRE, n=6)
    if hood:
        m.box(0, h * 0.95, 6, w + 6, h * 0.32, 12, "#6a5a52", METAL, top=(0.5, 0.4))
        m.box(0, h * 0.92, 6, w + 7, 2, 13, "#b0713a", METAL)


def blacksmith(m, t):
    dark = "#9a8d7c"
    if t == 1:
        plinth(m, 104, 80, "#94836d")
        frame_posts(m, 76, 50, 30)
        m.box(0, 0, -22, 74, 29, 4, dark, MASONRY, foot=0.7)
        with m.at(8, 0, -20):
            hearth(m, 28, 22, False)
        gable(m, 0, 31, 0, 54, 80, 19, "#a8713f", turn=90, trim=WOOD_DARK, wall_color="#8f6238", wall_kind=PLANKS, kind=PLANKS)
        chimney(m, 24, 0, -20, 66, 16, dark)
        with m.at(-26, 30, 26):
            awning(m, 26, 12, 9, CANVAS)
        anvil(m, 8, 24), barrel(m, 40, 28)
        for i in range(3):
            for j in range(3 - i):
                with m.at(-40 + j * 6 + i * 3, 3 + i * 5, 30, pitch=90):
                    m.cyl(0, 0, 0, 2.8, 2.8, 12, "#b07a45", PLANKS, n=8)
        return
    g = t - 2
    trim = WOOD_DARK if t < 5 else GOLD
    w, d, h = 60 + 5 * g, 52 + 2 * g, (32, 46, 48, 52)[g]
    plinth(m, w + 46, d + 40, "#94836d")
    wall(m, 0, 0, 0, w, h, d, dark)
    if t >= 3:
        with m.at(0, 27, d / 2 + 0.3):
            timbers(m, w, h - 28, 5)
            for x in (-w * 0.34, w * 0.34):
                with m.at(x, 4, 0.5):
                    window(m, 7, 12, color="#ff9c3a")
    gable(m, 0, h, 0, d, w, 26, SLATE, turn=90, trim=trim, wall_color="#8f6238", wall_kind=PLANKS)
    with m.at(w / 2, 0, 0, 90):
        for y in ((10,) if t == 2 else (9, 30)):
            for x in (-13, 13):
                with m.at(x, y, 0.4):
                    window(m, 7, 12, color="#ff9c3a", frame=STONE_LITE if t < 5 else GOLD)
        with m.at(0, h + 5, 0.6):
            window(m, 7, 11, color="#ff9c3a")
    if t < 5:
        with m.at(6, 0, d / 2 + 0.4):
            hearth(m, 25, 23)
        with m.at(-12, h - 1, d / 2 - 6):
            m.box(0, 0, 0, 14, 11, 12, "#8f6238", PLANKS)
            gable(m, 0, 11, 0, 14, 12, 9, SLATE, 2.5, trim, "#8f6238", PLANKS)
            with m.at(0, 2, 6.2):
                window(m, 6, 8, color="#ff9c3a")
        chimney(m, 14, h - 4, -12, 48, 15, dark)
    else:  # the great forge hall: one tall arch between two chimneys
        with m.at(0, 0, d / 2):
            m.box(0, 0, 3, 42, h + 8, 12, "#ab9d88", MASONRY, foot=0.75)
            gable(m, 0, h + 8, 3, 42, 12, 23, SLATE, 3, GOLD, "#ab9d88")
            with m.at(0, 0, 9.4):
                arch(m, 33, 48, GOLD, METAL, 0.2)
                hearth(m, 28, 42, False)
                m.beam((-11, 35, 5), (11, 35, 5), 1.6, IRON, METAL)
                m.box(0, 26, 5, 13, 3, 4, "#a9b1bc", METAL)
                m.box(0, 22, 5, 5, 4, 3, "#a9b1bc", METAL)
                with m.at(0, h + 17, 0.4):
                    m.poly([(0, -7, 0), (5, 0, 0), (0, 7, 0), (-5, 0, 0)], GOLD, METAL)
                    m.poly([(0, -5, 0.3), (3.4, 0, 0.3), (0, 5, 0.3), (-3.4, 0, 0.3)], "#ff5a2a", MAGIC)
        for sx in (-1, 1):
            chimney(m, sx * 25, 0, d / 2 - 9, h + 46, 14, "#ab9d88")
            with m.at(sx * 27, h - 2, d / 2 + 4):
                pass
    if t >= 4:
        for sx in (-1, 1):
            bx = sx * (w / 2 - (1 if t == 4 else -3))
            m.box(bx, 0, d / 2 + 2, 11, h + 4, 9, "#ab9d88", MASONRY, foot=0.75)
            spire(m, bx, h + 4, d / 2 + 2, 7, 16, SLATE if t == 4 else GOLD, 4, trim=GOLD)
            with m.at(bx, h - 3, d / 2 + 6.8):
                banner(m, 9.5, 29, "#a8322a")
    # Open workshop on the left, chains and tools on the right.
    with m.at(-w / 2 - 11, 0, 4):
        for z in (-16, 16):
            m.box(-8, 0, z, 3, 22, 3, WOOD, PLANKS)
        q = [(-13, 20, -20), (-13, 20, 20), (12, 31, 20), (12, 31, -20)]
        m.poly(q, SLATE if t > 2 else "#a8713f", TILES if t > 2 else PLANKS)
        m.poly(q[::-1], WOOD_DARK)
        for i in range(4):
            m.box(2, 3 + i * 4, 0, 6, 3.4, 24 - i * 4, "#b07a45", PLANKS)
        lantern(m, -8, 13, 18, "#ff9c3a", hang=True)
    m.cyl(-14, 0, d / 2 + 15, 8, 9, 8, "#8a5a32", PLANKS, n=14, cap=False)
    m.cyl(-14, 6.4, d / 2 + 15, 8.4, 8.4, 0.6, "#4f86a0", GLASS, n=14)
    m.cyl(-14, 5, d / 2 + 15, 9, 9.1, 1.2, IRON, METAL, n=14, cap=False)
    anvil(m, 10, d / 2 + 16, 1.15), barrel(m, w / 2 + 9, d / 2 + 4), crate(m, w / 2 + 10, 8, 8)
    if t >= 3:
        rack(m, 32, d / 2 + 13, 0, 16, 4)
        m.beam((w / 2, h * 0.7, 10), (w / 2 + 17, h * 0.7, 10), 2.4, WOOD, PLANKS)
        m.beam((w / 2 + 14, h * 0.7, 10), (w / 2 + 14, h * 0.7 - 14, 10), 1.0, IRON, METAL)
    if t == 5:
        for x in (-w / 2 - 4, w / 2 + 6):
            post(m, x, d / 2 + 15, 13, 7)


# -- training hall ---------------------------------------------------------
def tile_wing(m, x, z, w, d, h, color="#d5c6a6"):
    wall(m, x, 0, z, w, h, d, color)
    hip(m, x, h, z, w, d, 15, CLAY, 3)


def training_hall(m, t):
    pale = "#d5c6a6"
    if t == 1:
        plinth(m, 112, 92, "#b3905c", soil=True)
        with m.at(14, 0, -16):
            for x in (-28, 28):
                for z in (-18, 18):
                    m.box(x, 0, z, 3, 30, 3, WOOD, PLANKS)
            m.box(0, 0, -18, 56, 27, 1.5, CANVAS, CLOTH)
            m.box(28, 0, 0, 1.5, 27, 36, CANVAS, CLOTH)
            m.box(-28, 0, 0, 1.5, 27, 36, CANVAS, CLOTH)
            m.box(0, 26, 0, 62, 20, 42, "#e6d5ae", CLOTH, top=(0.12, 0.12))
            m.box(0, 22, 21, 62, 5, 1, "#cdb88c", CLOTH)
            for sx in (-1, 1):
                m.poly([(sx * 28, 0, 18), (sx * 12, 0, 18), (sx * 24, 26, 18), (sx * 28, 26, 18)][::1 if sx < 0 else -1], CANVAS, CLOTH)
            m.box(0, 0, -16, 50, 22, 0.6, "#a8743a", WINDOW)
            finial(m, 0, 45, 0, 1.2)
            with m.at(0, 24, 22):
                banner(m, 11, 20, RED)
        with m.at(44, 0, -34):
            m.box(0, 0, 0, 2.4, 52, 2.4, WOOD_DARK)
            m.beam((-9, 48, 0), (9, 48, 0), 1.8, WOOD)
            with m.at(0, 47, 0.4):
                banner(m, 12, 19, RED)
        dummy(m, -28, 18, RED, 1.5), dummy(m, -6, 26, RED, 1.3)
        fence(m, (-48, 6), (-44, 36)), fence(m, (-40, 40), (-6, 43)), fence(m, (14, 42), (46, 30))
        rack(m, 32, 24)
        return
    if t in (2, 3):
        plinth(m, 116, 104, "#b3905c", soil=True)
        w = 70 if t == 2 else 78
        h = 32 if t == 2 else 38
        wall(m, 8, 0, -20, w, h, 42, pale)
        gable(m, 8, h, -20, 42, w, 20, CLAY, turn=90, trim=WOOD_DARK, wall_color=pale)
        with m.at(8, 0, 1.2):
            for x in (-w * 0.36, w * 0.36):
                with m.at(x, 9 if t == 2 else 20, 0.2):
                    window(m, 7, 13)
        with m.at(8 + w / 2, 0, -20, 90):
            for x in (-11, 11):
                with m.at(x, 10, 0.4):
                    window(m, 7, 14)
        with m.at(4, 0, 4):  # timber porch with a curtain
            for sx in (-1, 1):
                m.box(sx * 13, 0, 6, 3.4, 25, 3.4, WOOD, PLANKS)
            m.box(0, 0, -2, 22, 24, 0.6, "#8d2424", CLOTH)
            gable(m, 0, 25, 1, 28, 14, 12, CLAY, 3, WOOD_DARK, WOOD, PLANKS)
            with m.at(0, 23, 0):
                banner(m, 11, 19, RED)
        if t == 3:
            wall(m, -28, 0, -14, 26, 56, 26, pale)
            hip(m, -28, 56, -14, 26, 26, 16, CLAY, 4, WOOD_DARK)
            for a in (0, 90):
                with m.at(-28, 38, -14, a):
                    with m.at(0, 0, 13.4):
                        window(m, 8, 13)
            flag(m, 16, 58, -20, RED, 26, 18)
            with m.at(34, 26, 1.4):
                awning(m, 24, 12, 7, RED)
            for a, b in (((-48, 0), (-48, 42)), ((-48, 44), (-10, 44)), ((10, 44), (48, 44)), ((48, 44), (48, 8))):
                low_wall(m, a, b, 9, pale, RED)
            for x, z in ((-48, 44), (-10, 44), (10, 44), (48, 44)):
                post(m, x, z, 12, 7, False, pale)
            dummy(m, -28, 24, RED, 1.25), dummy(m, 2, 32, RED, 1.25)
            cypress(m, -48, -20, 26)
        else:
            chimney(m, 34, h, -26, 28, 12, pale)
            with m.at(-34, 25, -4, -20):
                awning(m, 24, 14, 6, CANVAS)
            fence(m, (-48, -4), (-48, 36)), fence(m, (-44, 42), (-12, 44)), fence(m, (12, 44), (46, 38))
            for x in (-30, 28):
                with m.at(x, 8, 45):
                    banner(m, 7, 8, RED)
            dummy(m, -26, 22, RED, 1.5)
            barrel(m, 48, -4)
        rack(m, 32, 16, 0, 20, 6)
        return
    g = t - 4
    plinth(m, 122 + 6 * g, 112, "#ab9468")
    h = 42 + 6 * g
    wall(m, 0, 0, -28, 66, h, 40, pale)
    gable(m, 0, h, -28, 66, 40, 20, CLAY, 3, GOLD, pale)
    # The columned front.
    with m.at(0, 0, -8):
        m.box(0, 0, 4, 50, 5, 14, STONE_LITE, MASONRY)
        m.box(0, 5, 0.6, 26, h - 6, 0.6, SHADOW)
        with m.at(0, 5, 1):
            arch(m, 22, h - 10, GOLD, METAL, 0.2)
            arch(m, 19, h - 12, "#ffbe5c", WINDOW, 0.6)
        for x in (-22, -14, 14, 22):
            column(m, x, 8, h - 5, 2.7, 5)
        m.box(0, h, 4, 54, 5, 14, STONE_LITE)
        gable(m, 0, h + 5, 4, 52, 14, 18, CLAY, 2, GOLD, STONE_LITE, PLAIN)
        shield(m, 0, h + 12, 11.4, 5.5, RED)
        steps(m, 0, 11, 34, 2, 2.5, 4)
    if t == 5:
        m.ball(0, h + 13, -30, 19, CLAY, TILES, n=16, rows=6, half=True, squash=0.75)
        finial(m, 0, h + 26, -30, 2)
    # Wings reaching forward to their towers.
    ww = 50 + 3 * g
    for sx in (-1, 1):
        wall(m, sx * ww, 0, -14, 17, 34 + 5 * g, 50, pale)
        hip(m, sx * ww, 34 + 5 * g, -14, 17, 50, 10, CLAY, 3)
        with m.at(sx * (ww - 8.6), 30 + 5 * g, -4, -90 * sx):
            for x in (-13, 5):
                with m.at(x, 0, 0.3):
                    banner(m, 9, 24, RED)
        if sx > 0:
            with m.at(ww + 8.7, 0, -14, 90):
                for x in (-15, 0, 15):
                    with m.at(x, 9, 0.3):
                        window(m, 6.5, 16, GOLD) if x else banner_red(m)
        tz, th = 14, 48 + 7 * g
        wall(m, sx * ww, 0, tz, 21, th, 21, pale)
        merlons(m, sx * ww, th + 3, tz, 20, 20, pale, 4.4)
        with m.at(sx * ww, th - 5, tz + 10.8):
            banner(m, 12, 34, RED)
        with m.at(ww * sx + 10.8, th - 5, tz, 90):
            if sx > 0:
                banner(m, 12, 34, RED)
        if t == 5:
            flag(m, sx * ww, th + 3, tz, RED, 26, 18)
        else:
            hip(m, sx * ww, th + 4, tz, 13, 13, 12, CLAY, 2)
    flag(m, 0, h + (24 if t == 4 else 34), -20, RED, 22, 18)
    # The yard: a ring of dummies behind its draped wall.
    if t == 5:
        pts = [(math.sin(a) * 43, 8 + math.cos(a) * 38) for a in (math.radians(v) for v in range(-78, 79, 26))]
        for a, b in zip(pts, pts[1:]):
            low_wall(m, a, b, 10, pale, RED)
        m.cyl(0, 0, 14, 11, 10, 3, STONE_LITE, MASONRY, n=14)
        m.box(0, 3, 14, 11, 9, 11, pale, MASONRY)
        with m.at(0, 12, 14):  # the bronze champion
            for sx in (-1, 1):
                m.beam((sx * 2.4, 0, 0), (sx * 1.6, 9, 0), 3, "#c68a3c", METAL)
            m.cyl(0, 8, 0, 3.6, 5, 9, "#d79a45", METAL, n=8)
            m.ball(0, 20, 0, 3, "#e0a850", METAL, n=8, rows=5)
            m.beam((5, 15, 0), (8, 6, 4), 2.2, "#d79a45", METAL)
            m.beam((-5, 15, 0), (-9, 20, 2), 2.2, "#d79a45", METAL)
            m.beam((-9, 14, 2), (-9, 36, 2), 1.4, GOLD, METAL)
            shield(m, 5, 9, 4.4, 5, RED)
        for a in (-66, -34, 34, 66):
            r = math.radians(a)
            dummy(m, math.sin(r) * 27, 12 + math.cos(r) * 22, RED, 1.05, a)
        for sx in (-1, 1):
            post(m, sx * 45, 34, 15, 9, True, pale)
    else:
        for a, b in (((-52, 28), (-52, 46)), ((-52, 48), (-12, 48)), ((12, 48), (52, 48)), ((52, 46), (52, 28))):
            low_wall(m, a, b, 9, pale, RED)
        for x in (-52, -12, 12, 52):
            post(m, x, 48, 13, 8, True, pale)
        for x, z in ((-28, 24), (0, 32), (27, 24)):
            dummy(m, x, z, RED, 1.2)
        rack(m, 34, 12, 0, 16, 5)
    for sx in (-1, 1):
        cypress(m, sx * (ww + 13), 32, 24)


def banner_red(m):
    with m.at(0, 23, 0):
        banner(m, 10, 26, RED)


# -- menagerie -------------------------------------------------------------
def paddock(m, w, d, z, stone=None, gate=14):
    a, b, e = w / 2, z + d / 2, gate / 2
    runs = (((-a, z - d / 2), (-a, b)), ((-a, b), (-e, b)), ((e, b), (a, b)), ((a, b), (a, z - d / 2)))
    for p, q in runs:
        fence(m, p, q, 10, "#a9773f")
    m.beam((-e, 2, b), (e, 8, b), 1.6, "#a9773f", PLANKS)
    m.beam((-e, 8, b), (e, 8, b), 1.6, "#a9773f", PLANKS)
    if stone:
        for x in (-a, -e, e, a):
            post(m, x, b, 12, 6.5, False, stone)
            lantern(m, x, 15, b, s=1.2)


def shelter(m, x, z, w, d, h, color, kind=TILES, trim=WOOD_DARK):
    with m.at(x, 0, z):
        frame_posts(m, w, d, h, 2.2)
        gable(m, 0, h + 1, 0, d, w, 13, color, 4, trim, WOOD, PLANKS, 90, kind)
        trough(m, 0, 2, w * 0.7)


def menagerie(m, t):
    cream = "#d3c39d"
    if t == 1:
        plinth(m, 108, 92, "#a88d58", soil=True)
        with m.at(4, 0, -18):
            frame_posts(m, 54, 34, 34)
            gable(m, 0, 35, 0, 38, 58, 15, "#d9b25e", 6, WOOD_DARK, WOOD, PLANKS, 90, THATCH)
            m.box(0, 0, -17, 52, 22, 1.6, "#a87443", PLANKS)
            m.box(33, 14, 2, 1, 20, 22, CANVAS, CLOTH)
        hay(m, 18, -12, 12), hay(m, -12, -16, 9), trough(m, -4, 14, 22, 8)
        paddock(m, 92, 76, 0)
        bush(m, -48, 34, 4), bush(m, 48, -20, 5)
        return
    if t in (2, 3):
        plinth(m, 114, 100, "#a99568", soil=(t == 2))
        r, h = 27 + (t - 2) * 2, 32 + (t - 2) * 16
        roof = "#8a9a45" if t == 2 else "#7da05a"
        with m.at(18, 0, -14):
            m.cyl(0, 0, 0, r, r * 0.97, h, cream, MASONRY, n=16, foot=0.72)
            for a in (-60, -15, 30, 75):
                with m.at(0, 0, 0, a):
                    with m.at(0, 0, r * 0.985):
                        if t == 3 and a in (-15, 30):
                            door(m, 13, 20, STONE_LITE, True)
                        else:
                            door(m, 12, 20) if a == -15 else window_up(m, 8, 8, 13)
                        if t == 3:
                            window_up(m, 29, 7, 12)
            m.cyl(0, h - 1, 0, r * 1.22, r * 0.42, 22, roof, TILES, n=16, cap=False, foot=0.8)
            m.cyl(0, h - 1.4, 0, r * 1.22, r * 1.22, 0.6, WOOD_DARK, n=16)
            m.cyl(0, h + 20, 0, r * 0.42, r * 0.4, 6, WOOD, PLANKS, n=10)
            m.cyl(0, h + 26, 0, r * 0.56, 0, 11, "#a8683a", TILES, n=10)
            finial(m, 0, h + 36, 0, 1.2)
            if t == 3:
                with m.at(0, h - 4, 0, 60):
                    with m.at(0, 0, r):
                        banner(m, 11, 24, "#2f7a55")
        shelter(m, -28, -8, 38, 30, 24, roof if t == 2 else COPPER)
        if t == 3:
            with m.at(-14, 30, -4):
                m.box(0, 0, 0, 26, 2.4, 16, WOOD, PLANKS)
                for x in (-12, 0, 12):
                    m.box(x, 2, 7.6, 1.6, 8, 1.6, WOOD_DARK)
                m.beam((-13, 9, 7.6), (13, 9, 7.6), 1.6, WOOD)
            chimney(m, 40, 0, -34, 62, 10, cream)
            ivy_at(m, 18, 8, r - 13, 24, 20)
        hay(m, 14, 26, 9), hay(m, -20, 22, 6)
        paddock(m, 98, 62, 14, cream if t == 3 else None)
        barrel(m, 50, -16), bush(m, -50, -16, 5), bush(m, 50, 0, 4.5)
        return
    g = t - 4
    plinth(m, 122, 110, "#b0a07c")
    # The rotunda: a copper roof at tier 4, a glass dome at tier 5.
    r, h = 28, 52 + 4 * g
    with m.at(4, 0, -20):
        m.cyl(0, 0, 0, r, r, h, cream, MASONRY, n=16, foot=0.72)
        for i in range(8):
            a = 45 * i
            with m.at(0, 0, 0, a):
                m.box(0, 0, r, 6, h, 5, STONE_LITE, MASONRY, foot=0.8)
                m.box(0, h, r, 7, 3, 6, GOLD, METAL)
            with m.at(0, 0, 0, a + 22.5):
                with m.at(0, h - 25, r - 0.6):
                    window(m, 9, 20, GOLD)
        with m.at(0, h - 4, r + 3):
            banner(m, 10, 28, "#2f7a55")
        m.cyl(0, h, 0, r * 1.14, r * 1.14, 3.4, GOLD, METAL, n=20)
        if t == 4:
            m.cyl(0, h + 3, 0, r * 1.1, r * 0.3, 26, COPPER, TILES, n=16, foot=0.8)
            for i in range(8):
                a = math.radians(45 * i)
                m.beam((math.sin(a) * r * 1.1, h + 3.6, math.cos(a) * r * 1.1), (math.sin(a) * r * 0.3, h + 29.6, math.cos(a) * r * 0.3), 1.8, GOLD, METAL)
            top = h + 29
        else:
            m.ball(0, h + 3, 0, r * 1.04, "#7db39a", GLASS, n=20, rows=8, half=True, squash=1.05)
            for i in range(6):
                m.ring(0, h + 3, 0, r * 1.05, 0.8, GOLD, n=36, turn=30 * i, pitch=90)
            m.ring(0, h + 18, 0, r * 0.9, 0.8, GOLD)
            top = h + 32
        m.cyl(0, top - 1, 0, 6, 4, 6, GOLD, METAL, n=10)
        with m.at(0, top + 5, 0):  # the golden stag
            m.beam((-5, 6, 0), (5, 6.6, 0), 3.4, GOLD, METAL)
            for x in (-4, 4):
                m.beam((x, 0, 0), (x, 6, 0), 1.2, GOLD, METAL)
            m.beam((5, 7, 0), (8, 13, 0), 2, GOLD, METAL)
            for s in (-1, 1):
                m.beam((8, 13, 0), (6, 20, s * 5), 0.9, GOLD, METAL)
                m.beam((7, 16.5, s * 2.4), (10, 20, s * 4), 0.8, GOLD, METAL)
    # Arcaded wings with corner pavilions.
    for sx in (-1, 1):
        x, wh = sx * 38 + 2, 30
        wall(m, x, 0, -10, 32, wh, 38, cream)
        hip(m, x, wh, -10, 32, 38, 13, COPPER, 3)
        with m.at(x, 0, 9.2):
            for k in (-8, 8):
                with m.at(k, 0, 0.2):
                    door(m, 10, 18, GOLD, True)
        if sx > 0:
            with m.at(x + 16.2, 0, -10, 90):
                for k in (-10, 8):
                    with m.at(k, 6, 0.2):
                        window(m, 8, 16, GOLD)
        with m.at(sx * 50 + 2, 0, 12):
            m.cyl(0, 0, 0, 8.5, 8.5, 36, cream, MASONRY, n=12, foot=0.75)
            for a in (0, 70, -60):
                with m.at(0, 14, 0, a):
                    with m.at(0, 0, 8.4):
                        window(m, 5.5, 13, GOLD)
            m.cyl(0, 36, 0, 10, 10, 2, GOLD, METAL, n=12)
            m.ball(0, 38, 0, 9.4, COPPER, GLASS if t == 5 else TILES, n=12, rows=6, half=True, squash=1.1)
            finial(m, 0, 47, 0, 1.5)
        ivy_at(m, x + sx * 2, 6, 9.6, 22, 24, 16)
    ivy_at(m, -14, 24, 9, 14, 28, 12)
    with m.at(-26, 0, 30):
        for a in (-1, 1):
            for b in (-1, 1):
                m.box(a * 15, 0, b * 9, 2.6, 20, 2.6, WOOD, PLANKS)
        gable(m, 0, 20, 0, 20, 34, 9, COPPER, 3, GOLD if t == 5 else WOOD_DARK, WOOD, PLANKS, 90)
        trough(m, 0, 0, 22)
    if t == 5:  # the planted fountain
        m.cyl(22, 0, 32, 12, 12, 6, STONE_LITE, MASONRY, n=16)
        m.cyl(22, 6, 32, 10, 10, 0.6, "#5aa0b4", GLASS, n=16)
        bush(m, 22, 32, 6, 7, "#ffffff")
    else:
        hay(m, 18, 30, 8)
    paddock(m, 106, 42, 28, cream, 16)
    for x, z in ((-56, 40), (56, 40), (58, 20), (-34, 50), (34, 50)):
        cypress(m, x, z, 22)
    for x in (-44, -22, 22, 44):
        bush(m, x, 51, 4, bloom="#fdf6e6")


def window_up(m, y, w, h):
    with m.at(0, y, 0.2):
        window(m, w, h)


def ivy_at(m, x, y, z, w, h, n=12):
    with m.at(x, y, z):
        ivy(m, w, h, n)


# -- keep ------------------------------------------------------------------
def keep(m, t):
    grey = "#a9a192"
    if t == 1:
        plinth(m, 104, 92, "#9c9182")
        for a, b in (((-44, 34), (-10, 34)), ((44, 34), (44, -34)), ((44, -34), (-44, -34)), ((-44, -34), (-44, 34)), ((22, 34), (44, 34))):
            palisade(m, a, b, 25)
        with m.at(-18, 0, -14):
            frame_posts(m, 24, 24, 52)
            m.box(0, 18, 0, 25, 2, 25, WOOD, PLANKS)
            m.box(0, 34, 0, 30, 3, 30, WOOD, PLANKS)
            for a in (0, 90, 180, 270):
                with m.at(0, 37, 0, a):
                    m.box(0, 0, 14.4, 30, 7, 1.6, WOOD, PLANKS)
            hip(m, 0, 53, 0, 24, 24, 21, "#c08b4a", 5, None, TILES)
            flag(m, 0, 73, 0, TEAL)
            with m.at(6, 33, 15.6):
                banner(m, 10, 22, TEAL, "#d8f4ee")
        crane(m, 20, 6, -8, -10, 0.95)
        m.box(20, 0, -8, 26, 6, 24, STONE_DARK, MASONRY)
        drawing_board(m, 6, 40, -4)
        crate(m, 30, 41), barrel(m, -36, 42)
        return
    g = t - 2
    w, d, h = 86 + 5 * g, 66 + 5 * g, 34 + 5 * g
    plinth(m, w + 26, d + 40, "#9c9182")
    wall(m, 0, 0, 0, w, h, d, grey, quoins=False)
    merlons(m, 0, h, 0, w, d, grey)
    deck(m, h, w, d)
    if t > 2:
        for x, z in ((-w * 0.3, d * 0.3), (w * 0.33, -d * 0.1), (-w * 0.32, -d * 0.12)):
            crate(m, x, z, 7, 20, h)
            barrel(m, x + 8, z + 2, 3, 7, h)
    with m.at(-w * 0.12 if t < 5 else -w * 0.05, 0, d / 2):
        m.box(0, 0, 2, 26, h - 2, 7, STONE_LITE, MASONRY, foot=0.75)
        with m.at(0, 0, 5.8):
            door(m, 15, 23, GOLD if t == 5 else STONE_LITE, t == 5)
    with m.at(w / 2, 0, 0, 90):
        for x in (-d * 0.25, d * 0.22):
            with m.at(x, 10, 0.4):
                window(m, 6, 14, STONE_LITE if t < 5 else GOLD)
        with m.at(0, h - 3, 0.4):
            banner(m, 11, 25, TEAL, "#d8f4ee")
    # Corner towers.
    for i, (sx, sz) in enumerate(((-1, 1), (1, 1), (1, -1), (-1, -1))):
        if t == 2 and i not in (0, 2):
            continue
        s, th = 19 + g, h + 11 + 4 * g + (6 if i in (0, 2) else 0)
        x, z = sx * w / 2, sz * d / 2
        wall(m, x, 0, z, s, th, s, grey)
        merlons(m, x, th + 3, z, s + 2, s + 2, grey, 4.6)
        with m.at(x, th - 5, z + s / 2 + 0.4):
            banner(m, 11, 28, TEAL, "#d8f4ee")
        if sx > 0:
            with m.at(x + s / 2 + 0.3, th - 22, z, 90):
                window(m, 5, 12, STONE_LITE if t < 5 else GOLD)
        if t >= 4 and i in (0, 1):
            lantern(m, x, th + 5, z, "#4fe6ea", MAGIC, 2.1)
        elif t == 5:  # ballistae
            with m.at(x, th + 3, z, -30 if sx < 0 else 35):
                m.box(0, 0, 0, 6, 6, 6, WOOD, PLANKS)
                m.beam((0, 6, -9), (0, 12, 13), 2.8, "#a9743f", PLANKS)
                m.beam((-11, 9, 2), (0, 11, 9), 2, GOLD, METAL)
                m.beam((11, 9, 2), (0, 11, 9), 2, GOLD, METAL)
        if i == 3 and t < 5 or i == 0 and t == 2:
            flag(m, x, th + 3, z, TEAL, 24, 17)
    if t >= 3:  # slits, banners and buttresses break up the front wall
        for x in (-w * 0.33, w * 0.17, w * 0.33):
            with m.at(x, 13, d / 2 + 0.3):
                window(m, 4.5, 13, STONE_LITE if t < 5 else GOLD)
        with m.at(w * 0.25, h - 3, d / 2 + 0.4):
            banner(m, 10, 24, TEAL, "#d8f4ee")
        for x in (-w * 0.25, w * 0.41):
            m.box(x, 0, d / 2 + 1.5, 6, h - 7, 6, STONE_LITE, MASONRY, foot=0.75, top=(1, 0.4))
        for x0, x1 in ((-w / 2, -w * 0.22), (w * 0.09, w / 2)):
            m.box((x0 + x1) / 2, 8, d / 2 + 0.4, x1 - x0, 2, 1.6, STONE_DARK)
    # The house inside the walls.
    if t < 5:
        hx = 10 if t == 2 else -4
        hh = h + 14 + 5 * g
        wall(m, hx, 0, -6, 46, hh, 40, "#b8ab94" if t > 2 else "#c9b48c")
        gable(m, hx, hh, -6, 46, 40, 24, SLATE, trim=WOOD_DARK if t < 4 else GOLD, wall_color="#b8ab94")
        with m.at(hx, hh - 13, 14.4):
            for x in (-12, 12):
                with m.at(x, 0, 0.2):
                    window(m, 7, 12, STONE_LITE if t < 4 else GOLD)
            with m.at(0, 16, 0.2):
                window(m, 8, 12)
        with m.at(hx + 23, hh - 14, -6, 90):
            for x in (-9, 9):
                with m.at(x, 0, 0.4):
                    window(m, 6, 11)
        chimney(m, hx + 12, hh, -18, 30, 10, grey)
        if t < 4:
            crane(m, 26 if t == 3 else -22, h, 16 if t == 3 else -10, -20, 1.0)
            if t == 3:
                m.box(26, h - 1, 16, 26, 1.6, 26, WOOD, PLANKS)
        else:
            m.box(28, h, 12, 26, 8, 22, WOOD, PLANKS)
            hip(m, -34, h + 12, 6, 18, 26, 14, PURPLE, 2)
            m.box(-34, h, 6, 17, 12, 25, grey, MASONRY)
    else:
        with m.at(6, 0, -12):  # the great tower with its blue beacon
            th = h + 52
            wall(m, 0, 0, 0, 33, th, 33, "#b8ab94")
            merlons(m, 0, th + 3, 0, 35, 35, "#b8ab94", 5.4)
            for a in (0, 90):
                with m.at(0, 0, 0, a):
                    with m.at(0, th - 5, 17):
                        banner(m, 14, 36, TEAL, "#d8f4ee")
                    for x in (-11.5, 11.5):
                        with m.at(x, th - 30, 16.8):
                            window(m, 5, 14, GOLD)
            m.cyl(0, th + 3, 0, 12, 12, 4, GOLD, METAL, n=8, smooth=False)
            m.cyl(0, th + 7, 0, 9, 9, 17, "#46e4ea", MAGIC, n=8, smooth=False)
            for i in range(8):
                a = math.tau * (i + 0.5) / 8
                m.box(math.sin(a) * 9.4, th + 7, math.cos(a) * 9.4, 1.8, 17, 1.8, IRON, METAL)
            m.cyl(0, th + 24, 0, 13, 0, 13, SLATE, TILES, n=8, smooth=False)
            finial(m, 0, th + 36, 0, 1.5)
        # Timber galleries over the yard.
        for z in (12, 24):
            m.beam((-w / 2 + 8, h + 7, z), (w / 2 - 8, h + 7, z), 3.4, "#a9743f", PLANKS)
        m.box(0, h + 8, 18, w - 18, 2, 15, "#a9743f", PLANKS)
        for x in (-24, 0, 24):
            m.beam((x, h, 24), (x, h + 8, 24), 3, WOOD_DARK)
            m.beam((x - 7, h + 1, 24), (x, h + 8, 24), 1.8, GOLD, METAL)
        crane(m, -26, h + 10, 16, 200, 0.75)
        lantern(m, -10, h + 10, 23, "#4fe6ea", MAGIC, 1.8)
        flag(m, -w / 2, h + 32, -d / 2, TEAL, 32, 22)
    # The forecourt.
    drawing_board(m, 17, d / 2 + 13, 6)
    steps(m, -w * 0.12 if t < 5 else -w * 0.05, d / 2 + 5, 17, 2)
    for x in (-w / 2 + 4, w / 2 - 6):
        post(m, x, d / 2 + 15, 12, 7, False, grey)
        lantern(m, x, 15, d / 2 + 15, "#4fe6ea", MAGIC, 1.7)
    if t < 4:
        crate(m, 34, d / 2 + 14), barrel(m, 42, d / 2 + 4)
        rack(m, 30, d / 2 + 5, 0, 15, 4)
    else:
        rack(m, 34, d / 2 + 9, 0, 16, 5)
        for x, z in ((26, d / 2 + 15), (29.5, d / 2 + 16.5), (27.6, d / 2 + 13)):
            m.ball(x, 2, z, 2, "#5a5d66", METAL, n=7, rows=5)


# -- bounty board ----------------------------------------------------------
def bounty_board(m, _t):
    plinth(m, 74, 34, "#a08355", soil=True)
    for sx in (-1, 1):
        m.box(sx * 25, 0, 0, 8, 5, 8, STONE, MASONRY)
        m.box(sx * 25, 4, 0, 4.4, 50, 4.4, WOOD, PLANKS)
        m.beam((sx * 25, 42, 0), (sx * 14, 52, 0), 2.4, WOOD_DARK)
    for sx in (-1, 1):
        m.beam((sx * 25, 50, 0), (sx * 25, 57, -7), 3, WOOD_DARK)
    m.box(0, 13, 0, 48, 32, 3, "#a87443", PLANKS)
    for y in (12, 44):
        m.box(0, y, 0.4, 53, 2.6, 4.4, WOOD_DARK, PLANKS)
    for x, y, w, h, roll, seal in ((-15, 17, 12, 19, 4, RED), (0.5, 15.5, 13, 21, -3, "#3a6bb0"), (15.5, 18, 11.5, 18, -6, RED)):
        with m.at(x, y, 2, roll=roll):
            m.poly([(-w / 2, 0, 0.2), (w / 2, 0, 0.2), (w / 2, h, 0.2), (-w / 2, h, 0.2)], "#f0ddb0", CLOTH)
            m.poly([(-w * 0.3, h * 0.42, 0.5), (w * 0.3, h * 0.42, 0.5), (w * 0.3, h * 0.88, 0.5), (-w * 0.3, h * 0.88, 0.5)], "#6a4a34")
            m.ball(0, h * 0.66, 0.5, w * 0.16, "#c79a68", n=6, rows=4)
            for k in (0.28, 0.17):
                m.box(0, h * k, 0.4, w * 0.62, 0.9, 0.3, "#6a4a34")
            m.ball(w * 0.3, 1.6, 0.8, 1.7, seal, n=7, rows=4)
    gable(m, 0, 57, -7, 11, 60, 7, CLAY, 2.5, WOOD_DARK, WOOD, PLANKS, 90)
    m.beam((25, 40, 0), (35, 40, 0), 1.4, IRON, METAL)
    lantern(m, 34, 29, 0, s=1.5, hang=True)
    for x in (-8, 8):  # and two over the posters, so they can be read at night
        m.beam((x, 48, 0), (x, 48, 11), 1.2, IRON, METAL)
        lantern(m, x, 40, 10.5, s=1.1, hang=True)
    barrel(m, -34, 8, 4, 10), crate(m, 33, 9, 7)
    bush(m, -26, 13, 4), bush(m, 24, 13, 3.6)


# -- travelling merchant -----------------------------------------------------
def wheel(m, x, z, r):
    """A spoked cart wheel standing at the wagon's side."""
    for t in (1.1, -1.1):
        m.ring(x, r, z + t * 0.4, r - 0.8, 1.1, WOOD_DARK, PLANKS, n=16, pitch=90)
    m.ring(x, r, z, r + 0.2, 0.5, IRON, METAL, n=16, pitch=90)
    for k in range(4):
        a = math.pi * k / 4 + 0.3
        m.beam((x + math.cos(a) * r, r + math.sin(a) * r, z), (x - math.cos(a) * r, r - math.sin(a) * r, z), 1.2, WOOD)
    m.ball(x, r, z, 2.0, GOLD, METAL, n=8, rows=4)


def merchant_wagon(m, _t):
    """A covered wagon with its long side let down as a counter, goods laid out before it."""
    w, d, deck_y = 58, 26, 11
    for z in (-d / 2 - 1.5, d / 2 + 1.5):
        wheel(m, -19, z, 8.5), wheel(m, 19, z, 8.5)
    for x in (-19, 19):
        m.beam((x, 8.5, -d / 2 - 2), (x, 8.5, d / 2 + 2), 2.2, WOOD_DARK)
    m.box(0, deck_y, 0, w, 3, d, WOOD_DARK, PLANKS)
    m.box(0, deck_y + 3, -d / 2 + 1, w, 12, 2, "#2f7a72", PLANKS)
    for sx in (-1, 1):
        m.box(sx * (w / 2 - 1), deck_y + 3, 0, 2, 12, d, "#2f7a72", PLANKS)
        m.box(sx * (w / 2 - 1), deck_y + 14.5, 0, 3, 1.6, d + 1, GOLD, METAL)
    m.box(0, deck_y + 3, d / 2 - 1, w, 7, 2, "#2f7a72", PLANKS)
    m.box(0, deck_y + 10, d / 2 + 3, w - 4, 1.5, 11, WOOD, PLANKS)  # the counter
    for x in (-22, 22):
        m.beam((x, deck_y + 3, d / 2), (x, deck_y + 10, d / 2 + 7), 1.4, WOOD_DARK)
    # The tilt: striped cloth over hoops, open to the front above the counter.
    n, r, foot = 10, d / 2 + 1, deck_y + 15
    bays = 8
    arc = lambda k: (-math.cos(math.pi * k / n) * r, foot + 8 + math.sin(math.pi * k / n) * 14)
    for i in range(bays):
        x0, x1 = -w / 2 - 2 + (w + 4) * i / bays, -w / 2 - 2 + (w + 4) * (i + 1) / bays
        c = "#c9482f" if i % 2 else "#f0dfb8"
        back = [(-r, foot)] + [arc(k) for k in range(n - 1)]
        for (z0, y0), (z1, y1) in zip(back, back[1:]):
            q = [(x0, y0, z0), (x0, y1, z1), (x1, y1, z1), (x1, y0, z0)]
            m.poly(q, c, CLOTH), m.poly(q[::-1], shade(c, 0.55), CLOTH)
    for x in (-w / 2 - 1, w / 2 + 1):
        pts = [(x, y, z) for z, y in [(-r, foot)] + [arc(k) for k in range(n + 1)] + [(r, foot)]]
        for a, b in zip(pts, pts[1:]):
            m.beam(a, b, 1.8, WOOD_DARK)
    z, y = arc(n - 2)
    with m.at(0, y, z):
        awning(m, w + 4, 13, 6, "#c9482f")
    # On the counter and hanging over it.
    cy = deck_y + 11.5
    for x, c in ((-22, "#7443b0"), (-17, "#46b0c8"), (-12, "#c84a6a")):
        m.cyl(x, cy, d / 2 + 4, 1.9, 1.5, 3.4, c, GLASS, n=8)
        m.cyl(x, cy + 3.4, d / 2 + 4, 0.7, 0.9, 1.6, GOLD, METAL, n=6)
    m.box(-2, cy, d / 2 + 4, 9, 4.5, 5.5, "#8a4a2c", PLANKS)
    m.box(-2, cy + 4.5, d / 2 + 4, 8, 1.2, 4.5, GOLD, METAL)
    for x, z, c in ((8, 3, GOLD), (10.5, 5, GOLD), (9, 5.6, GOLD)):
        m.cyl(x, cy, d / 2 + z, 1.5, 1.5, 1.6, c, METAL, n=8)
    with m.at(20, cy, d / 2 + 3.5):
        m.ball(0, 2.6, 0, 2.7, "#8fd8f0", MAGIC, n=10, rows=6)
        m.cyl(0, 0, 0, 2.2, 1.4, 1.0, GOLD, METAL, n=8)
    for x, c in ((-25, "#d9a441"), (25, "#b0663a")):
        m.cyl(x, foot + 1, d / 2 + 6, 2.6, 2.0, 3.4, c, METAL, n=8)
        m.beam((x, foot + 4, d / 2 + 6), (x, foot + 12, d / 2 + 4), 0.6, IRON)
    lantern(m, 0, foot + 2, d / 2 + 9, s=1.5, hang=True)
    # Roof load, pennant and the goods on the ground.
    m.cyl(-14, foot + 20, 0, 4.2, 4.2, 5, "#5f7d3a", CLOTH, n=10)
    crate(m, 6, -1, 8, 14, foot + 20)
    flag(m, w / 2 - 3, foot + 18, -4, "#2f9a8c", 18, 15)
    m.box(w / 2 + 9, 4, -4, 20, 2, 2.4, WOOD_DARK, PLANKS)  # shafts, let down
    m.box(w / 2 + 9, 4, 5, 20, 2, 2.4, WOOD_DARK, PLANKS)
    m.poly([(-24, 0.3, 37), (4, 0.3, 37), (4, 0.3, 24), (-24, 0.3, 24)], "#7a3f6a", CLOTH)
    m.poly([(-22, 0.5, 35.4), (2, 0.5, 35.4), (2, 0.5, 25.6), (-22, 0.5, 25.6)], "#c79a4a", CLOTH)
    barrel(m, -17, 30, 3.4, 7), m.box(-7, 0.6, 30, 7, 5, 5, "#46566b", PLANKS)
    m.cyl(-1.5, 0.6, 31, 2.4, 1.8, 5, "#b0663a", METAL, n=8)
    crate(m, -32, 24, 9), crate(m, -31, 23, 6, 30, 9), barrel(m, -40, 17, 4, 10, top="#b8402e")


# -- street lamp -------------------------------------------------------------
def lamp_post(m):
    """Stands at every lamp spot of town_day.tres, at town size: one unit is one town px."""
    m.cyl(0, 0, 0, 5.4, 4.6, 3.2, STONE_LITE, MASONRY, n=8, foot=0.7, smooth=False)
    m.cyl(0, 3.2, 0, 2.3, 1.5, 34, WOOD_DARK, PLANKS, n=8, foot=0.8)
    m.cyl(0, 24, 0, 2.6, 2.6, 1.6, IRON, METAL, n=8)
    m.cyl(0, 36.4, 0, 2.6, 4.6, 2.6, IRON, METAL, n=8)
    lantern(m, 0, 40.4, 0, s=2.3)
    for k in range(4):
        a = math.tau * (k + 0.5) / 4
        m.beam((math.sin(a) * 4.7, 39, math.cos(a) * 4.7), (math.sin(a) * 4.7, 51, math.cos(a) * 4.7), 0.9, IRON, METAL)
    m.ball(0, 57, 0, 1.5, IRON, METAL, n=6, rows=4)


BUILDERS = {f.__name__: f for f in (castle, seers_tower, armoury, blacksmith, training_hall, menagerie, keep)}


def footprint(path):
    return tuple(float(v) for v in re.search(r"^footprint = Vector2\(([\d.]+), ([\d.]+)\)", path.read_text(), re.M).groups())


def fit(m, size, share):
    """Turns the model to the town's view; returns the scale and offset that seat it."""
    c, s = math.cos(YAW), math.sin(YAW)
    turn = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    m.pos = list(np.array(m.pos) @ turn.T)
    m.nor = list(np.array(m.nor) @ turn.T)
    p = np.array(m.pos)
    x, y = p[:, 0], p[:, 2] * math.sin(CAMERA_PITCH) - p[:, 1] * math.cos(CAMERA_PITCH)
    k = min(size[0] / np.ptp(x), size[1] / np.ptp(y)) * share
    return k, (-(x.max() + x.min()) / 2 * k, LIFT, (LIFT * math.cos(CAMERA_PITCH) - y.max() * k) / math.sin(CAMERA_PITCH))


def export(name, builder, tier, size, share):
    m = Mesh(seed=sum(map(ord, name)) + tier)
    builder(m, tier)
    scale, offset = fit(m, size, share)
    verts, tris = m.write(OUT / f"{name}_tier_{tier}.glb", name, scale, offset)
    print(f"{name}_tier_{tier}: {tris} triangles, {verts} vertices, scale {scale:.2f}")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    wanted = sys.argv[1:]
    for name, builder in BUILDERS.items():
        if not wanted or name in wanted:
            size = footprint(ROOT / f"assets/data/sanctuary_buildings/{name}.tres")
            for tier, share in TIER_SHARE.items():
                export(name, builder, tier, size, share)
    if not wanted or "bounty_board" in wanted:
        export("bounty_board", bounty_board, 1, footprint(ROOT / "assets/data/bounties/bounty_board_plot.tres"), 1.0)
    if not wanted or "merchant_wagon" in wanted:
        export("merchant_wagon", merchant_wagon, 1, footprint(ROOT / "assets/data/merchant/merchant_pitch.tres"), 1.0)
    if not wanted or "lamp_post" in wanted:
        m = Mesh(seed=3)
        lamp_post(m)
        verts, tris = m.write(OUT / "lamp_post.glb", "lamp_post", 1.0, (0, 0, 0))
        print(f"lamp_post: {tris} triangles, {verts} vertices")


if __name__ == "__main__":
    main()
