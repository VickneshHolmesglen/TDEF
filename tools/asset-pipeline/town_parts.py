"""Building parts for town_buildings.py: walls, roofs, windows, cloth and yard props.

Sizes are in town px at tier 5 before the final fit. A part that hangs on a wall
faces +Z in its own frame: put it there with `m.at(x, y, z, turn)`.
"""
import math

from town_kit import *

GOLD, WOOD, WOOD_DARK, IRON = "#e8b04a", "#8f6238", "#5b3b24", "#4a4a55"
STONE, STONE_DARK, STONE_LITE = "#b5a78e", "#83786a", "#d2c5a8"
GLOW, SHADOW, CANVAS, HAY = "#ffb040", "#33262b", "#d8c49c", "#d3a94e"
GREEN, BRICK = "#4f7a3a", "#a4482f"


# -- walls and roofs -------------------------------------------------------
def wall(m, x, y, z, w, h, d, color=STONE, kind=MASONRY, quoins=True, band=True):
    m.box(x, y, z, w, h, d, color, kind, foot=0.72)
    if quoins:
        for sx in (-1, 1):
            for sz in (-1, 1):
                m.box(x + sx * w / 2, y, z + sz * d / 2, 4.5, h - 4.5, 4.5, STONE_LITE, MASONRY, foot=0.75)
    if band:
        m.box(x, y, z, w + 5, 4, d + 5, STONE_DARK, MASONRY)
        m.box(x, y + h - 4.5, z, w + 1.6, 3, d + 1.6, STONE_LITE)  # under any roof's slope


def deck(m, y, w, d, color="#8d8272"):
    """Flagstones between the battlements of a w x d wall that ends at y."""
    m.box(0, y, 0, w - 3, 0.8, d - 3, color, COBBLE)


def gable(m, x, y, z, w, d, h, color, over=5.0, trim=GOLD, wall_color=STONE, wall_kind=MASONRY, turn=0.0, kind=TILES):
    """Ridge roof along Z of its own frame: its gable end faces the viewer."""
    with m.at(x, y, z, turn):
        a, b, t = w / 2 + over, d / 2 + over * 0.7, 2.2
        drop = h * over / (w / 2)
        for s in (-1, 1):
            q = [(s * a, -drop, b * s), (s * a, -drop, -b * s), (0, h, -b * s), (0, h, b * s)]
            m.poly([(px, py + t, pz) for px, py, pz in q], color, kind)
            m.poly([(px, py, pz) for px, py, pz in q[::-1]], WOOD_DARK)
            m.poly([(s * a, -drop, -b * s), (s * a, -drop, b * s), (s * a, -drop + t, b * s), (s * a, -drop + t, -b * s)][::-1], shade(color, 0.7))
            for e in (-1, 1):  # barge boards
                m.beam((s * a, -drop + t * 0.6, e * b), (0, h + t * 0.6, e * b), 2.6, trim or WOOD, METAL if trim == GOLD else PLANKS)
        for e in (-1, 1):
            tri = [(-w / 2, 0, e * d / 2), (w / 2, 0, e * d / 2), (0, h, e * d / 2)]
            m.poly(tri if e > 0 else tri[::-1], wall_color, wall_kind)
        m.beam((0, h + t, -b), (0, h + t, b), 2.6, trim or shade(color, 0.75), METAL if trim == GOLD else PLAIN)
        if trim == GOLD:
            for e in (-1, 1):
                finial(m, 0, h + t, e * b, 0.8)


def hip(m, x, y, z, w, d, h, color, over=4.0, trim=GOLD, kind=TILES):
    """Four-sided pointed roof."""
    m.box(x, y - 1.5, z, w + 2 * over, 2, d + 2 * over, shade(color, 0.65))
    m.box(x, y + 0.5, z, w + 2 * over, h, d + 2 * over, color, kind, top=(0, 0), foot=0.85)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.beam((x + sx * (w / 2 + over), y + 1, z + sz * (d / 2 + over)), (x, y + h + 1, z), 1.6, trim or shade(color, 0.7), METAL if trim == GOLD else PLAIN)
    if trim == GOLD:
        finial(m, x, y + h, z)


def finial(m, x, y, z, s=1.0, star=None):
    m.cyl(x, y, z, 0.8 * s, 0.5 * s, 7 * s, GOLD, METAL, n=5)
    m.ball(x, y + 3 * s, z, 1.7 * s, GOLD, METAL, n=6, rows=4)
    if star:
        for a in range(0, 180, 45):
            r = (5.5 if a % 90 == 0 else 3.4) * s
            dx, dy = math.sin(math.radians(a)) * r, math.cos(math.radians(a)) * r
            m.beam((x - dx, y + 9 * s - dy, z), (x + dx, y + 9 * s + dy, z), 1.1 * s, star, METAL)


def spire(m, x, y, z, r, h, color, n=12, trim=GOLD, star=None):
    m.cyl(x, y - 1.5, z, r * 1.05, r * 1.05, 2, trim, METAL, n=n)
    m.cyl(x, y + 0.5, z, r, r * 0.52, h * 0.42, color, TILES, n=n, cap=False, foot=0.8)
    m.cyl(x, y + 0.5 + h * 0.42, z, r * 0.52, 0, h * 0.58, color, TILES, n=n)
    finial(m, x, y + h - 1, z, 0.9, star)


def merlons(m, x, y, z, w, d, color=STONE, size=5.0, gate=()):
    """Crenels round the top of a w x d wall. `gate` sides (n, s, e, w) stay open."""
    m.box(x, y - 3, z, w + 5, 3, d + 5, STONE_DARK)
    for side, length, along in (("s", w, 0), ("n", w, 0), ("e", d, 1), ("w", d, 1)):
        if side in gate:
            continue
        n = max(2, round(length / (size * 1.9)))
        for i in range(n + 1):
            t = -length / 2 + length * i / n
            s = 1 if side in "se" else -1
            px, pz = (x + s * w / 2, z + t) if along else (x + t, z + s * d / 2)
            m.box(px, y, pz, size, size * 1.1, size, color, MASONRY)
            m.box(px, y + size * 1.1, pz, size + 1, 1.2, size + 1, STONE_LITE)


def turret(m, x, y, z, r, h, roof=None, roof_h=0.0, color=STONE, slits=2, crown=True, star=None, facing=(0, 60, -50), glow=WINDOW):
    """Round tower with a corbelled crown and a spire, or crenels without `roof`."""
    m.cyl(x, y, z, r * 1.18, r * 1.05, 6, STONE_DARK, MASONRY, n=14)
    m.cyl(x, y, z, r * 1.04, r * 0.94, h, color, MASONRY, n=14, foot=0.7)
    for j in range(slits):
        for a in facing:
            with m.at(x, y, z, a):
                with m.at(0, h * (j + 0.55) / (slits + 0.15), r * 0.97):
                    window(m, r * 0.42, r * 0.95, kind=glow)
    top = y + h
    if crown:
        m.cyl(x, top - 5, z, r * 0.96, r * 1.25, 5, STONE_DARK, n=14)
        m.cyl(x, top, z, r * 1.25, r * 1.25, 3, STONE_LITE, MASONRY, n=14)
        top += 3
    if roof is not None:
        spire(m, x, top, z, r * 1.42, roof_h or r * 2.8, roof, star=star)
        return top + (roof_h or r * 2.8)
    n = max(6, round(r * 1.1))
    for i in range(n):
        a = math.tau * i / n
        m.box(x + math.sin(a) * r * 1.1, top, z + math.cos(a) * r * 1.1, r * 0.34, r * 0.42, r * 0.3, color, MASONRY, turn=math.degrees(a))
    return top


def chimney(m, x, y, z, h, w=11, color=STONE):
    m.box(x, y, z, w, h, w, color, MASONRY)
    m.box(x, y + h, z, w + 4, 3, w + 4, STONE_DARK)
    m.box(x, y + h + 3, z, w - 1, 3, w - 1, STONE_LITE, MASONRY)
    m.box(x, y + h + 6, z, w - 5, 0.4, w - 5, SHADOW)


# -- wall fittings (own frame, facing +Z) ----------------------------------
def arch_points(w, h, n=5):
    """Pointed arch standing on y = 0, counter-clockwise from the bottom left."""
    spring = max(h - w * 0.8, h * 0.35)
    right = [(w / 2 * math.cos(math.pi / 2 * i / n) ** 0.8 if i < n else 0.0,
              spring + (h - spring) * math.sin(math.pi / 2 * i / n)) for i in range(n + 1)]
    return [(-w / 2, 0), (w / 2, 0)] + right + [(-px, py) for px, py in right[-2::-1]]


def arch(m, w, h, color, kind=PLAIN, z=0.0):
    pts = arch_points(w, h)
    clean = [p for i, p in enumerate(pts) if i == 0 or math.dist(p, pts[i - 1]) > 1e-6]
    if math.dist(clean[0], clean[-1]) < 1e-6:
        clean.pop()
    m.poly([(px, py, z) for px, py in clean], color, kind)


def window(m, w, h, frame=STONE_LITE, kind=WINDOW, color=GLOW):
    with m.at(0, -1.2, 0):
        arch(m, w + 3, h + 3.2, frame, METAL if frame == GOLD else PLAIN, 0.5)
    arch(m, w, h, color, kind, 0.8)
    if w > 4.5:
        m.box(0, 0, 0.9, 0.7, h * 0.93, 0.5, WOOD_DARK)
        m.box(0, h * 0.45, 0.9, w * 0.95, 0.7, 0.5, WOOD_DARK)
    m.box(0, -2.4, 0.9, w + 4, 1.6, 2.2, frame, METAL if frame == GOLD else PLAIN)


def door(m, w, h, frame=STONE_LITE, lit=False):
    arch(m, w + 7, h + 5, frame, METAL if frame == GOLD else MASONRY, 0.8)
    arch(m, w + 1.5, h + 1, SHADOW, PLAIN, 1.0)
    arch(m, w, h, GLOW if lit else WOOD, WINDOW if lit else PLANKS, 1.3)
    if not lit:
        for y in (0.25, 0.62):
            m.box(0, h * y, 1.4, w * 0.96, 1.3, 0.6, IRON, METAL)
        m.box(0, 0, 1.4, 0.6, h * 0.96, 0.5, WOOD_DARK)


def banner(m, w, h, color, emblem=GOLD):
    """Cloth hanging down from y = 0."""
    m.beam((-w / 2 - 1.5, 0.5, 1.6), (w / 2 + 1.5, 0.5, 1.6), 1.5, GOLD, METAL)
    for grow, z, c, k in ((0.9, 1.2, GOLD, METAL), (0.0, 1.7, color, CLOTH)):
        a = w / 2 + grow
        m.poly([(-a, 0, z), (-a, -h * 0.8 - grow, z), (0, -h - grow * 1.6, z), (a, -h * 0.8 - grow, z), (a, 0, z)], c, k)
    e = w * 0.27
    m.poly([(0, -h * 0.42 - e * 1.5, 2.0), (e, -h * 0.42, 2.0), (0, -h * 0.42 + e * 1.5, 2.0), (-e, -h * 0.42, 2.0)], emblem, METAL)


def flag(m, x, y, z, color, h=18.0, length=13.0):
    m.cyl(x, y, z, 0.7, 0.6, h, GOLD, METAL, n=5)
    m.ball(x, y + h, z, 1.3, GOLD, METAL, n=6, rows=4)
    n = 5
    pt = lambda i, top: (x + length * i / n, y + h - 1 - (0 if top else 7 - 3 * i / n) - i * 0.35, z + math.sin(i * 1.5) * 1.5)
    for i in range(n):
        q = [pt(i, False), pt(i + 1, False), pt(i + 1, True), pt(i, True)]
        k = [0.85 + 0.15 * math.cos(j * 1.5) for j in (i, i + 1, i + 1, i)]
        m.poly(q, color, CLOTH, shades=k)
        m.poly(q[::-1], color, CLOTH, shades=k[::-1])


def awning(m, w, d, drop, color):
    """Striped cloth roof leaning out from the wall at y = 0."""
    n = max(4, round(w / 5))
    for i in range(n):
        x0, x1 = -w / 2 + w * i / n, -w / 2 + w * (i + 1) / n
        c = color if i % 2 else shade(color, 1.35)
        q = [(x0, -drop, d), (x1, -drop, d), (x1, 0, 0), (x0, 0, 0)]
        m.poly(q, c, CLOTH)
        m.poly(q[::-1], shade(color, 0.6), CLOTH)
        m.poly([(x0, -drop, d), ((x0 + x1) / 2, -drop - 3.6, d), (x1, -drop, d)], c, CLOTH)
    for s in (-1, 1):
        m.beam((s * w / 2, -drop, d), (s * w / 2, 0, 0), 1.2, WOOD_DARK)


def lantern(m, x, y, z, color=GLOW, kind=WINDOW, s=1.0, hang=False):
    m.cyl(x, y, z, 1.9 * s, 1.9 * s, 4.4 * s, color, kind, n=6, smooth=False)
    m.cyl(x, y + 4.4 * s, z, 2.8 * s, 0, 2.6 * s, IRON, METAL, n=6)
    m.cyl(x, y - 0.9 * s, z, 2.3 * s, 2.3 * s, 0.9 * s, IRON, METAL, n=6)
    if hang:
        m.cyl(x, y + 6 * s, z, 0.4, 0.4, 5, IRON, n=4)


# -- yard props ------------------------------------------------------------
def plinth(m, w, d, color="#a59680", h=4.0, cut=0.16, soil=False):
    """The slab a building stands on: a chamfered rectangle, its top at y = 0."""
    a, b, c = w / 2, d / 2, min(w, d) * cut
    pts = [(-a + c, b), (a - c, b), (a, b - c), (a, -b + c), (a - c, -b), (-a + c, -b), (-a, -b + c), (-a, b - c)]
    kind = PLAIN if soil else COBBLE
    if soil:  # trodden earth: an uneven rim, almost flush with the grass
        pts = [(math.sin(t) * a * k, math.cos(t) * b * k) for t, k in
               ((-math.tau * i / 22 , m.rng.uniform(0.93, 1.05)) for i in range(22))][::-1]
        h = 1.6
    m.poly([(px, 0, pz) for px, pz in pts], color, kind)
    for i in range(len(pts)):
        (x0, z0), (x1, z1) = pts[i], pts[(i + 1) % len(pts)]
        g = 1.03
        m.poly([(x0 * g, -h, z0 * g), (x1 * g, -h, z1 * g), (x1, 0, z1), (x0, 0, z0)], shade(color, 0.9 if soil else 0.72), MASONRY if not soil else PLAIN,
               shades=(1, 1, 1, 1) if soil else (0.7, 0.7, 1, 1))


def steps(m, x, z, w, n=4, rise=2.6, run=4.0, color=STONE_LITE):
    """Stairs climbing away from the viewer; the top step ends at z."""
    for i in range(n):
        m.box(x, 0, z + run * (n - i - 0.5), w + (n - i) * 1.4, rise * (i + 1), run, color, foot=0.85)


def cypress(m, x, z, h=30.0, y=0.0):
    m.cyl(x, y, z, 1.4, 1.2, 4, WOOD_DARK, n=5)
    r = h * 0.17
    m.cyl(x, y + 3, z, r * 0.75, r, h * 0.22, GREEN, LEAF, n=9, cap=False, foot=0.6)
    m.cyl(x, y + 3 + h * 0.22, z, r, r * 0.62, h * 0.38, GREEN, LEAF, n=9, cap=False)
    m.cyl(x, y + 3 + h * 0.6, z, r * 0.62, 0, h * 0.4, "#64914a", LEAF, n=9)


def bush(m, x, z, r=5.0, y=0.0, bloom=None):
    m.ball(x, y + r * 0.5, z, r, "#58843f", LEAF, n=9, rows=5, squash=0.8, bumps=0.12)
    if bloom:
        for _ in range(8):
            a, t = m.rng.uniform(0, math.tau), m.rng.uniform(0.3, 1.2)
            m.ball(x + math.sin(a) * math.cos(t) * r, y + r * 0.5 + math.sin(t) * r * 0.8, z + math.cos(a) * math.cos(t) * r,
                   r * 0.2, bloom, n=5, rows=3)


def ivy(m, w, h, n=10):
    """Leaf clumps climbing a wall (own frame, facing +Z)."""
    for _ in range(n):
        m.ball(m.rng.uniform(-w / 2, w / 2), m.rng.uniform(0, h), 0.6, m.rng.uniform(2.2, 4.0), "#5d8c40", LEAF, n=6, rows=4, bumps=0.2)


def crate(m, x, z, s=8.0, turn=12.0, y=0.0):
    m.box(x, y, z, s, s, s, "#a06f3f", PLANKS, turn=turn, foot=0.8)
    with m.at(x, y, z, turn):
        for sx in (-1, 1):
            for sz in (-1, 1):
                m.box(sx * s / 2, 0, sz * s / 2, 1.3, s + 0.6, 1.3, WOOD_DARK)
        for yy in (0, s - 0.8):
            m.box(0, yy, 0, s + 1, 1.2, s + 1, WOOD_DARK)


def barrel(m, x, z, r=3.6, h=9.0, y=0.0, top=WOOD):
    m.cyl(x, y, z, r * 0.86, r, h / 2, "#9c6a3a", PLANKS, n=10, cap=False, foot=0.8)
    m.cyl(x, y + h / 2, z, r, r * 0.86, h / 2, "#9c6a3a", PLANKS, n=10)
    for t in (0.18, 0.76):
        m.cyl(x, y + h * t, z, r * 1.04, r * 1.04, 1.1, IRON, METAL, n=10)
    m.cyl(x, y + h, z, r * 0.7, r * 0.7, 0.3, top, n=10)


def brazier(m, x, y, z, s=1.0, color="#ff9a34"):
    m.cyl(x, y, z, 1.4 * s, 3.4 * s, 3.2 * s, IRON, METAL, n=8)
    m.cyl(x, y + 2.6 * s, z, 2.8 * s, 0, 7.5 * s, color, FIRE, n=7)
    m.cyl(x + 0.6 * s, y + 2.8 * s, z + 0.6 * s, 1.6 * s, 0, 5 * s, "#ffe08a", FIRE, n=6)


def post(m, x, z, h=14.0, w=7.0, fire=True, color=STONE):
    m.box(x, 0, z, w, h, w, color, MASONRY, foot=0.75)
    m.box(x, h, z, w + 2.4, 2, w + 2.4, STONE_LITE)
    if fire:
        brazier(m, x, h + 2, z, 0.9)


def fence(m, a, b, h=9.0, color=WOOD, gap=8.0):
    (x0, z0), (x1, z1) = a, b
    n = max(1, round(math.dist(a, b) / gap))
    for i in range(n + 1):
        t = i / n
        m.box(x0 + (x1 - x0) * t, 0, z0 + (z1 - z0) * t, 2.2, h, 2.2, WOOD_DARK)
    for y in (0.35, 0.78):
        m.beam((x0, h * y, z0), (x1, h * y, z1), 1.6, color, PLANKS)


def palisade(m, a, b, h=24.0, gap=5.0):
    (x0, z0), (x1, z1) = a, b
    n = max(1, round(math.dist(a, b) / gap))
    for i in range(n + 1):
        t, k = i / n, h * m.rng.uniform(0.88, 1.08)
        x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
        c = shade(WOOD, m.rng.uniform(0.85, 1.15))
        m.cyl(x, 0, z, 2.6, 2.5, k, c, PLANKS, n=7, foot=0.7, cap=False)
        m.cyl(x, k, z, 2.5, 0, 5, "#c99a5c", n=7)
    m.beam((x0, h * 0.6, z0), (x1, h * 0.6, z1), 6.0, WOOD_DARK)


def low_wall(m, a, b, h=8.0, color=STONE, drape=None):
    (x0, z0), (x1, z1) = a, b
    length = math.dist(a, b)
    turn = math.degrees(math.atan2(-(z1 - z0), x1 - x0))
    with m.at((x0 + x1) / 2, 0, (z0 + z1) / 2, turn):
        m.box(0, 0, 0, length, h, 4, color, MASONRY, foot=0.75)
        m.box(0, h, 0, length + 1, 1.6, 5.6, STONE_LITE)
        if drape:
            n = max(1, int(length / 11))
            for i in range(n):
                with m.at(-length / 2 + length * (i + 0.5) / n, h, 1.4):
                    banner(m, 5.5, h * 0.78, drape)


def rack(m, x, z, turn=0.0, w=18.0, spears=6, shields=None):
    with m.at(x, 0, z, turn):
        for s in (-1, 1):
            m.box(s * w / 2, 0, 0, 1.8, 11, 3, WOOD_DARK)
        for y in (4, 9.5):
            m.box(0, y, 0, w, 1.4, 1.6, WOOD, PLANKS)
        for i in range(spears):
            px = -w / 2 + w * (i + 0.7) / (spears + 0.4)
            m.beam((px, 0, 2.2), (px, 17, -0.4), 0.9, WOOD)
            m.cyl(px, 16.5, -0.4, 1.5, 0, 5, "#c9d2dc", METAL, n=4)
        if shields:
            for i in range(2):
                shield(m, -w * 0.25 + w * 0.5 * i, 5, 2.6, 3.6, shields)


def shield(m, x, y, z, r, color):
    with m.at(x, y, z, pitch=90):
        m.cyl(0, 0, 0, r, r, 0.8, GOLD, METAL, n=12)
        m.cyl(0, 0.8, 0, r * 0.8, r * 0.8, 0.4, color, n=12)
        m.ball(0, 1.2, 0, r * 0.28, GOLD, METAL, n=6, rows=4, half=True)


def dummy(m, x, z, color, s=1.0, turn=0.0):
    with m.at(x, 0, z, turn, s):
        m.cyl(0, 0, 0, 0.9, 0.9, 6, WOOD_DARK, n=5)
        m.cyl(0, 5, 0, 2.6, 3.2, 7, "#cf9f58", THATCH, n=8)
        m.ball(0, 14.6, 0, 2.6, "#dcb06a", THATCH, n=8, rows=5)
        m.beam((-6, 10.6, 0), (6, 10.6, 0), 2.0, "#c08f4c", THATCH)
        with m.at(0, 8.6, 3.0, pitch=90):
            m.cyl(0, 0, 0, 2.3, 2.3, 0.4, color, n=10)
            m.cyl(0, 0.4, 0, 1.1, 1.1, 0.2, "#f2e3bd", n=8)


def anvil(m, x, z, s=1.0):
    m.cyl(x, 0, z, 4.4 * s, 4 * s, 5 * s, "#7c5531", PLANKS, n=9)
    m.box(x, 5 * s, z, 5 * s, 2.2 * s, 3.4 * s, "#6c727c", METAL)
    m.box(x, 7.2 * s, z, 11 * s, 2.6 * s, 4 * s, "#8b929d", METAL)
    m.cyl(x + 5 * s, 7.6 * s, z, 1.6 * s, 0.8 * s, 1.8 * s, "#8b929d", METAL, n=6)


def trough(m, x, z, w=16.0, turn=0.0, fill="#5f8a3c"):
    with m.at(x, 0, z, turn):
        m.box(0, 1.5, 0, w, 4, 6, WOOD, PLANKS)
        m.box(0, 5.5, 0, w - 2, 0.6, 4, fill, LEAF)
        for s in (-1, 1):
            m.box(s * w * 0.35, 0, 0, 1.8, 2, 6, WOOD_DARK)


def hay(m, x, z, r=7.0):
    m.cyl(x, 0, z, r, r * 0.55, r * 0.5, HAY, THATCH, n=10, cap=False, foot=0.8)
    m.cyl(x, r * 0.5, z, r * 0.55, 0, r * 0.35, "#e4c067", THATCH, n=10)


def column(m, x, z, h, r=2.6, y=0.0):
    m.box(x, y, z, r * 3, 2.4, r * 3, STONE_LITE)
    m.cyl(x, y + 2.4, z, r, r * 0.86, h - 5, "#e2d6ba", n=10, foot=0.85, cap=False)
    m.cyl(x, y + h - 3.4, z, r, r * 1.5, 1.4, GOLD, METAL, n=10)
    m.box(x, y + h - 2, z, r * 3.2, 2, r * 3.2, STONE_LITE)


def crane(m, x, y, z, turn=0.0, s=1.0):
    """Builder's crane with its load, on a deck at y."""
    with m.at(x, y, z, turn, s):
        m.box(0, 0, 0, 15, 4, 12, WOOD, PLANKS)
        for sz in (-3, 3):
            m.beam((-4, 4, sz), (0, 17, sz), 2, WOOD_DARK)
            m.beam((4, 4, sz), (0, 17, sz), 2, WOOD_DARK)
        with m.at(0, 13, 0, pitch=90):
            m.cyl(0, -4.5, 0, 4, 4, 9, "#a9743f", PLANKS, n=10)
        m.beam((-7, 10, 0), (22, 33, 0), 3.2, "#a9743f", PLANKS)
        m.beam((-7, 10, 0), (-7, 19, 0), 5, IRON, METAL)
        m.beam((22, 33, 0), (22, 14, 0), 0.8, IRON)
        m.box(22, 7, 0, 7, 7, 7, STONE, MASONRY)


def telescope(m, x, y, z, turn=0.0, s=1.0):
    with m.at(x, y, z, turn, s):
        for a in (0, 120, 240):
            m.beam((math.sin(math.radians(a)) * 5, 0, math.cos(math.radians(a)) * 5), (0, 9, 0), 1.3, WOOD_DARK)
        m.beam((0, 6, -6), (0, 14, 6), 4.4, "#b87f38", METAL)
        m.beam((0, 13.4, 5), (0, 22, 18), 5.8, "#c98f42", METAL)
        m.beam((0, 21.4, 17), (0, 22.6, 18.8), 7.2, GOLD, METAL)


def drawing_board(m, x, z, turn=0.0):
    with m.at(x, 0, z, turn):
        for s in (-1, 1):
            m.beam((s * 7, 0, 3), (s * 6, 15, -2), 1.5, WOOD_DARK)
            m.beam((s * 6, 13, -2), (s * 6, 0, -8), 1.3, WOOD_DARK)
        m.poly([(-9, 4, 2.6), (9, 4, 2.6), (9, 17, -1.8), (-9, 17, -1.8)], WOOD, PLANKS)
        m.poly([(-7.6, 5.2, 2.7), (7.6, 5.2, 2.7), (7.6, 15.8, -1.0), (-7.6, 15.8, -1.0)], "#f0ddae", CLOTH)
        for a, b in (((-4, 7.4), (4, 13)), ((4, 7.4), (-4, 13)), ((-5, 10.2), (5, 10.2))):
            f = lambda p: (p[0], p[1], 2.9 - (p[1] - 5.2) * 0.349 + 0.2)
            m.beam(f(a), f(b), 0.8, "#7c5a3a")


def frame_posts(m, w, d, h, r=2.6):
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box(sx * w / 2, 0, sz * d / 2, r * 1.6, h, r * 1.6, WOOD, PLANKS, foot=0.75)
            m.beam((sx * w / 2, h * 0.7, sz * d / 2), (sx * (w / 2 - h * 0.3), h, sz * d / 2), r * 0.8, WOOD_DARK)
    for sz in (-1, 1):
        m.beam((-w / 2, h, sz * d / 2), (w / 2, h, sz * d / 2), r * 1.5, WOOD_DARK)
    for sx in (-1, 1):
        m.beam((sx * w / 2, h, -d / 2), (sx * w / 2, h, d / 2), r * 1.5, WOOD_DARK)


def timbers(m, w, h, bays=3):
    """Half-timbering on a wall w wide (own frame, facing +Z)."""
    for y in (0.8, h - 1):
        m.box(0, y - 1, 0.4, w, 2.2, 1.2, WOOD_DARK)
    for i in range(bays + 1):
        m.box(-w / 2 + w * i / bays, 0, 0.4, 2, h, 1.2, WOOD_DARK)
