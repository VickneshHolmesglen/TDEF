"""Paints the campaign map behind Mission Select's route
(design/quick-specs/campaign-map-2026-12-26.md).

Reads each mission's `map_position` and its painted ground/leaf palette from
assets/data, so the country around a stop has the colours of the map you play.
Flat vector shapes over banded, hand-painted-looking ground (ADR-0045).

Usage: python tools/asset-pipeline/campaign_map.py
Writes assets/art/campaign_map/campaign_map.png
"""
import math
import random
import re
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/art/campaign_map/campaign_map.png"
W, H = 1400, 956  # twice the size it is shown at in a 720p window
SS = 2  # shapes are drawn at SS times the size, then shrunk
SEED = 26
SANCTUARY = (0.062, 0.80)  # the gate is 22 px lower: CampaignMap.SANCTUARY_POSITION
BEND = 0.13  # CampaignMap.BEND

# What grows or stands around each stop, with how often it is picked.
PROPS = {
    "the_gap": {"tree": 5, "pine": 2, "bush": 3},
    "the_foothills": {"hill": 4, "tree": 3, "rock": 2},
    "the_narrows": {"peak": 5, "rock": 3, "pine": 1},
    "the_hollow": {"hill": 3, "pine": 4, "rock": 2},
    "the_ashfields": {"volcano": 2, "dead": 3, "rock": 3},
    "the_mirefen": {"pool": 4, "reed": 5, "tree": 1},
    "the_broodwarrens": {"mound": 6, "rock": 2, "bush": 1},
    "the_duskwood": {"pine": 8, "tree": 2},
    "the_twinpass": {"peak": 5, "pine": 3},
    "the_coilmarsh": {"pool": 5, "reed": 5, "bush": 1},
    "the_shardplain": {"crystal": 6, "rock": 2},
    "the_riftgate": {"spire": 5, "dead": 2, "rock": 2},
}
SPACING = {"peak": 64, "volcano": 150, "hill": 50, "pool": 74, "mound": 58, "spire": 46, "crystal": 36}
LARGE = ("volcano", "peak", "hill", "pool", "mound")  # placed first, while there is room

rng = random.Random(SEED)
nrng = np.random.default_rng(SEED)


def noise(scale, octaves=4):
    """Smooth noise in 0..1 over the whole map; `scale` = blob size in px."""
    total = np.zeros((H, W))
    amp = 1.0
    for _ in range(octaves):
        layer = gaussian_filter(nrng.standard_normal((H, W)), scale, mode="wrap")
        total += amp * layer / layer.std()
        amp *= 0.5
        scale = max(scale / 2, 0.8)
    lo, hi = np.percentile(total, [1, 99])
    return np.clip((total - lo) / (hi - lo), 0, 1)


def colour(text, key):
    match = re.search(rf"^{key} = Color\(([^)]*)\)", text, re.M)
    return np.array([float(v) for v in match[1].split(",")[:3]]) * 255


def load_stops():
    stops = {}
    for name in PROPS:
        entry = (ROOT / f"assets/data/missions/entries/{name}_entry.tres").read_text(encoding="utf8")
        look = (ROOT / f"assets/data/hd2d/{name}_scenery.tres").read_text(encoding="utf8")
        x, y = re.search(r"map_position = Vector2\(([^,]*), ([^)]*)\)", entry).groups()
        stops[name] = {
            "pos": (float(x) * W, float(y) * H),
            "low": colour(look, "painted_tier_low"),
            "high": colour(look, "painted_tier_high"),
            "leaf": colour(look, "painted_leaf_top"),
            "leaf_dark": colour(look, "painted_leaf_bottom"),
            "order": int(re.search(r"campaign_order = (\d+)", entry)[1]),
        }
    return stops


def ground(stops):
    """Each point takes the palette of the nearest stop; borders wander and
    blend, light falls in three soft-edged bands."""
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    xx = xx + (noise(46) - 0.5) * 190
    yy = yy + (noise(46) - 0.5) * 190
    weights = []
    for stop in stops.values():
        d = np.hypot(xx - stop["pos"][0], yy - stop["pos"][1])
        weights.append(d)
    weights = np.exp(-(np.array(weights) - np.min(weights, axis=0)) / 9.0)
    weights /= weights.sum(axis=0)
    low = np.einsum("nhw,nc->hwc", weights, np.array([s["low"] for s in stops.values()]))
    high = np.einsum("nhw,nc->hwc", weights, np.array([s["high"] for s in stops.values()]))
    height = noise(38)
    band = np.zeros((H, W))
    for edge in (0.3, 0.5, 0.72):
        band += np.clip((height - edge) / 0.02 + 0.5, 0, 1) / 3
    band = 0.08 + band * 0.5 + (noise(3, 2) - 0.5) * 0.09
    img = low + (high - low) * np.clip(band, 0, 1)[..., None]
    # A lit rim along each band's upper-left edge, as in the missions.
    smooth = gaussian_filter(height, 2)
    slope = -(np.gradient(smooth, axis=0) + np.gradient(smooth, axis=1))
    img += np.clip(slope * 900, -13, 13)[..., None]
    return np.clip(img * 0.94, 0, 255)


def rgb(c, k=1.0):
    return tuple(int(max(0, min(255, v * k))) for v in c)


class Painter:
    def __init__(self, base):
        self.img = base.resize((W * SS, H * SS), Image.BICUBIC).convert("RGBA")
        self.shadow = Image.new("L", self.img.size, 0)
        self.draw = ImageDraw.Draw(self.img)

    def poly(self, points, fill):
        self.draw.polygon([(x * SS, y * SS) for x, y in points], fill=fill)

    def oval(self, x, y, rx, ry, fill):
        self.draw.ellipse([(x - rx) * SS, (y - ry) * SS, (x + rx) * SS, (y + ry) * SS], fill=fill)

    def line(self, points, fill, width):
        self.draw.line([(x * SS, y * SS) for x, y in points], fill=fill, width=int(width * SS), joint="curve")

    def cast(self, shapes):
        """Soft contact shadows, laid on the ground before any prop."""
        layer = Image.new("L", self.img.size, 0)
        d = ImageDraw.Draw(layer)
        for x, y, rx in shapes:
            d.ellipse([(x - rx * 0.8) * SS, (y - rx * 0.3) * SS, (x + rx * 1.35) * SS, (y + rx * 0.42) * SS], fill=95)
        layer = layer.filter(ImageFilter.GaussianBlur(3 * SS))
        self.img.paste(Image.new("RGBA", self.img.size, (22, 26, 46, 255)), (0, 0), layer)
        self.draw = ImageDraw.Draw(self.img)


def blob(x, y, rx, ry, wobble=0.12, n=18):
    phase = rng.random() * 6.28
    return [(x + math.cos(a) * rx * (1 + wobble * math.sin(3 * a + phase)),
             y + math.sin(a) * ry * (1 + wobble * math.sin(2 * a + phase)))
            for a in (i * math.tau / n for i in range(n))]


def p_tree(p, x, y, s, c):
    r = 15 * s
    p.line([(x, y), (x, y - r)], (92, 66, 48, 255), 4 * s)
    p.poly(blob(x, y - r * 1.6, r, r * 0.95), rgb(c["leaf_dark"]))
    p.poly(blob(x - r * 0.18, y - r * 1.78, r * 0.76, r * 0.66), rgb((c["leaf"] + c["leaf_dark"]) / 2))
    p.poly(blob(x - r * 0.3, y - r * 1.98, r * 0.42, r * 0.34), rgb(c["leaf"]))


def p_bush(p, x, y, s, c):
    r = 9 * s
    p.poly(blob(x, y - r * 0.6, r * 1.2, r * 0.8), rgb(c["leaf_dark"]))
    p.poly(blob(x - r * 0.25, y - r * 0.85, r * 0.75, r * 0.45), rgb(c["leaf"], 0.92))


def p_pine(p, x, y, s, c):
    h = 40 * s
    w = 13 * s
    p.line([(x, y), (x, y - h * 0.3)], (84, 60, 46, 255), 4 * s)
    for i in range(3):
        base = y - h * (0.16 + 0.24 * i)
        half = w * (1 - 0.24 * i)
        top = base - h * 0.42
        p.poly([(x - half, base), (x + half, base), (x, top)], rgb(c["leaf_dark"], 0.92 + 0.06 * i))
        p.poly([(x - half, base), (x - half * 0.05, base), (x, top)], rgb((c["leaf"] + c["leaf_dark"] * 1.4) / 2.4, 1.0))


def p_dead(p, x, y, s, _c):
    dark = (62, 48, 52, 255)
    p.line([(x, y), (x + 1, y - 26 * s)], dark, 4 * s)
    p.line([(x, y - 12 * s), (x - 11 * s, y - 24 * s)], dark, 2.6 * s)
    p.line([(x + 1, y - 16 * s), (x + 11 * s, y - 29 * s)], dark, 2.6 * s)


def p_rock(p, x, y, s, c):
    base = c["low"] * 0.35 + np.array([128, 126, 136]) * 0.65
    r = 11 * s
    p.poly([(x - r, y), (x - r * 0.7, y - r * 0.8), (x + r * 0.1, y - r * 1.15), (x + r * 0.9, y - r * 0.5), (x + r, y)], rgb(base, 0.72))
    p.poly([(x - r, y), (x - r * 0.7, y - r * 0.8), (x + r * 0.1, y - r * 1.15), (x - r * 0.05, y - r * 0.4)], rgb(base, 1.18))


def p_hill(p, x, y, s, c):
    r = 34 * s
    arc = [(x + math.cos(a) * r, y - math.sin(a) * r * 0.62) for a in np.linspace(math.pi, 0, 20)]
    p.poly(arc, rgb(c["low"], 0.82))
    lit = [(x - r * 0.12 + math.cos(a) * r * 0.86, y - r * 0.04 - math.sin(a) * r * 0.56) for a in np.linspace(math.pi, 0.75, 16)]
    p.poly(lit + [(x + r * 0.1, y - r * 0.05)], rgb((c["low"] + c["high"]) / 2, 1.0))


def p_peak(p, x, y, s, c, stone=None):
    h = 66 * s
    w = 36 * s
    stone = stone if stone is not None else c["low"] * 0.3 + np.array([124, 122, 140]) * 0.7
    tip = (x + rng.uniform(-3, 3), y - h)
    ridge = [tip, (x + w * 0.12, y - h * 0.62), (x - w * 0.04, y - h * 0.36), (x + w * 0.14, y)]
    p.poly([tip, (x + w * 0.42, y - h * 0.5), (x + w, y), (x - w, y), (x - w * 0.5, y - h * 0.46)], rgb(stone, 0.64))
    p.poly(ridge + [(x - w, y), (x - w * 0.5, y - h * 0.46)], rgb(stone, 1.08))
    p.poly([tip, (x + w * 0.27, y - h * 0.68), (x + w * 0.12, y - h * 0.6), (x, y - h * 0.7), (x - w * 0.13, y - h * 0.6), (x - w * 0.31, y - h * 0.67)], (240, 243, 250, 255))
    p.poly([tip, (x + w * 0.27, y - h * 0.68), (x + w * 0.12, y - h * 0.6)], (186, 198, 226, 255))


def p_volcano(p, x, y, s, _c):
    h, w = 52 * s, 46 * s
    p.poly([(x - w * 0.3, y - h), (x + w * 0.3, y - h), (x + w, y), (x - w, y)], (70, 52, 60, 255))
    p.poly([(x - w * 0.3, y - h), (x + w * 0.02, y - h), (x + w * 0.05, y), (x - w, y)], (108, 80, 80, 255))
    p.oval(x, y - h, w * 0.3, h * 0.09, (255, 178, 70, 255))
    p.line([(x + w * 0.05, y - h), (x - w * 0.06, y - h * 0.6), (x + w * 0.12, y - h * 0.3), (x + w * 0.05, y - h * 0.05)], (240, 96, 40, 255), 5 * s)
    for i, (dx, r) in enumerate(((2, 9), (9, 12), (20, 15))):
        p.oval(x + dx * s, y - h - (10 + 14 * i) * s, r * s, r * 0.75 * s, (118 + 14 * i, 104 + 14 * i, 108 + 14 * i, 255))


def p_pool(p, x, y, s, _c):
    p.poly(blob(x, y, 31 * s, 14 * s, 0.16), (52, 92, 92, 255))
    p.poly(blob(x, y + 1.5, 28 * s, 11.5 * s, 0.16), (92, 158, 152, 255))
    p.line([(x - 13 * s, y - 2 * s), (x - 2 * s, y - 3 * s)], (188, 226, 206, 255), 2 * s)
    p.line([(x + 3 * s, y + 4 * s), (x + 14 * s, y + 3 * s)], (150, 204, 190, 255), 2 * s)


def p_reed(p, x, y, s, c):
    for dx in (-7, -3, 1, 5):
        top = (x + dx * 1.5 * s, y - rng.uniform(15, 25) * s)
        p.line([(x + dx * s * 0.6, y), top], rgb(c["leaf_dark"], 0.95), 2.4 * s)
        p.oval(top[0], top[1], 2.2 * s, 4.6 * s, (124, 82, 52, 255))


def p_mound(p, x, y, s, _c):
    r = 24 * s
    arc = [(x + math.cos(a) * r, y - math.sin(a) * r * 0.95) for a in np.linspace(math.pi, 0, 18)]
    p.poly(arc, (112, 82, 72, 255))
    p.poly([(x + (px - x) * 0.82 - r * 0.13, y + (py - y) * 0.88) for px, py in arc[:14]] + [(x, y)], (152, 114, 92, 255))
    p.oval(x + r * 0.08, y - r * 0.32, r * 0.36, r * 0.34, (44, 28, 40, 255))
    p.oval(x - r * 0.42, y - r * 0.62, r * 0.13, r * 0.12, (206, 226, 140, 255))


def p_crystal(p, x, y, s, _c):
    for dx, h, lean in ((-9, 24, -7), (9, 28, 7), (0, 42, 1)):
        w = 6.5 * s
        bx, tx, ty = x + dx * s, x + (dx + lean) * s, y - h * s
        p.poly([(bx - w, y), (bx + w, y), (tx + w * 0.8, ty + 9 * s), (tx, ty), (tx - w * 0.8, ty + 9 * s)], (82, 116, 196, 255))
        p.poly([(bx - w, y), (bx, y), (tx, ty), (tx - w * 0.8, ty + 9 * s)], (170, 214, 250, 255))


def p_spire(p, x, y, s, _c):
    h, w = 50 * s, 13 * s
    p.poly([(x - w, y), (x + w, y), (x + w * 0.6, y - h * 0.55), (x + w * 0.9, y - h), (x - w * 0.4, y - h * 0.6)], (62, 48, 88, 255))
    p.poly([(x - w, y), (x, y), (x + w * 0.05, y - h * 0.5), (x + w * 0.9, y - h), (x - w * 0.4, y - h * 0.6)], (112, 90, 146, 255))
    p.line([(x - w * 0.2, y - h * 0.12), (x + w * 0.1, y - h * 0.36)], (214, 130, 255, 255), 2.5 * s)


def castle(p, x, y):
    stone, shade = (206, 200, 196, 255), (150, 146, 160, 255)
    roof, roof_dark = (66, 112, 196, 255), (42, 72, 142, 255)

    def tower(tx, ty, w, h, cap):
        p.poly([(tx - w, ty), (tx + w, ty), (tx + w, ty - h), (tx - w, ty - h)], shade)
        p.poly([(tx - w, ty), (tx + w * 0.2, ty), (tx + w * 0.2, ty - h), (tx - w, ty - h)], stone)
        p.poly([(tx - w * 1.35, ty - h), (tx + w * 1.35, ty - h), (tx, ty - h - cap)], roof_dark)
        p.poly([(tx - w * 1.35, ty - h), (tx + w * 0.25, ty - h), (tx, ty - h - cap)], roof)
        p.oval(tx - w * 0.1, ty - h * 0.68, w * 0.2, w * 0.36, (70, 56, 70, 255))

    tower(x - 20, y - 14, 10, 50, 28)
    tower(x + 22, y - 14, 10, 50, 28)
    tower(x + 1, y - 18, 14, 74, 36)
    p.poly([(x - 40, y), (x + 40, y), (x + 40, y - 34), (x - 40, y - 34)], shade)
    p.poly([(x - 40, y), (x + 26, y), (x + 26, y - 34), (x - 40, y - 34)], stone)
    for i in range(7):
        bx = x - 40 + i * 12
        p.poly([(bx, y - 33), (bx + 7, y - 33), (bx + 7, y - 41), (bx, y - 41)], stone if i < 6 else shade)
    p.oval(x, y - 16, 10, 12, (74, 50, 44, 255))
    p.poly([(x - 10, y), (x + 10, y), (x + 10, y - 16), (x - 10, y - 16)], (74, 50, 44, 255))
    tower(x - 40, y + 3, 11, 44, 27)
    tower(x + 40, y + 3, 11, 44, 27)
    p.line([(x + 1, y - 128), (x + 1, y - 148)], (90, 66, 50, 255), 2.5)
    p.poly([(x + 2, y - 148), (x + 24, y - 142), (x + 2, y - 135)], (228, 178, 70, 255))


def with_bends(points):
    """CampaignMap.with_bends: the road swings to alternate sides."""
    out = []
    for i, ((ax, ay), (bx, by)) in enumerate(zip(points, points[1:])):
        dx, dy = bx - ax, by - ay
        side = BEND if i % 2 == 0 else -BEND
        out += [(ax, ay), (ax + dx / 2 + dy * side, ay + dy / 2 - dx * side)]
    return out + [points[-1]]


def catmull(points, steps=24):
    out = []
    pts = [points[0]] + points + [points[-1]]
    for i in range(1, len(pts) - 2):
        a, b, c, d = (np.array(q) for q in pts[i - 1:i + 3])
        for k in range(steps):
            t = k / steps
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - 3 * c + d - a) * t ** 3))
    return np.array(out)


def main():
    stops = load_stops()
    order = sorted(stops.values(), key=lambda s: s["order"])
    start = (SANCTUARY[0] * W, SANCTUARY[1] * H)
    road = catmull(with_bends([start] + [s["pos"] for s in order]))
    painter = Painter(Image.fromarray(ground(stops).astype(np.uint8)))

    placed = []
    for attempt in range(30000):
        x, y = rng.uniform(16, W - 16), rng.uniform(40, H - 10)
        if np.min(np.hypot(road[:, 0] - x, (road[:, 1] - y))) < 30:
            continue
        near = min(stops, key=lambda n: math.hypot(stops[n]["pos"][0] - x, stops[n]["pos"][1] - y))
        kinds = PROPS[near]
        kind = rng.choices(list(kinds), list(kinds.values()))[0]
        if attempt < 6000 and kind not in LARGE:
            continue
        gap = SPACING.get(kind, 25)
        # Nothing where a stop's medallion and name go.
        if any(math.hypot((s["pos"][0] - x) / (80 + gap * 0.25), (y - s["pos"][1] - 12 - gap * 0.4) / (76 + gap * 0.3)) < 1
               for s in stops.values()):
            continue
        if abs(start[0] - x) < 74 and -140 < y - start[1] < 110:
            continue
        if any(math.hypot(x - q[0], (y - q[1]) * 1.4) < (gap + q[4]) * 0.5 for q in placed):
            continue
        placed.append((x, y, kind, near, gap))

    placed.sort(key=lambda q: q[1])
    painter.cast([(q[0], q[1], q[4] * 0.62) for q in placed if q[2] != "pool"] + [(start[0], start[1] + 22, 58)])
    for x, y, kind, near, _gap in placed:
        globals()["p_" + kind](painter, x, y, rng.uniform(0.85, 1.15), stops[near])
    castle(painter, start[0], start[1] + 22)

    img = painter.img.convert("RGB").resize((W, H), Image.LANCZOS)
    # Darkened towards the frame, so the map sits in the panel.
    yy, xx = np.mgrid[0:H, 0:W]
    edge = np.minimum(np.minimum(xx, W - 1 - xx), np.minimum(yy, H - 1 - yy))
    arr = np.asarray(img).astype(float) * (0.62 + 0.38 * np.clip(edge / 46, 0, 1))[..., None]
    OUT.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(arr.astype(np.uint8)).save(OUT, optimize=True)
    print(f"{OUT.relative_to(ROOT)}: {len(placed)} props")


if __name__ == "__main__":
    main()
