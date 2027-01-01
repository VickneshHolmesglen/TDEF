"""Draws the 13 skill modifier icons (assets/art/items/sup_mod_*.png): a cut
gem in a brass ring with a pale sign that says what the modifier does.

    python tools/asset-pipeline/skill_modifier_icons.py [--sheet out.png]
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SIZE, SS = 192, 4
N = SIZE * SS
C = N / 2
OUT = Path(__file__).resolve().parents[2] / "assets/art/items"
INK = (34, 22, 24)
PALE = (255, 246, 220)
GEMS = {
    "arcane_surge": (124, 72, 196), "chain": (38, 140, 190), "concentrated_effect": (206, 84, 34),
    "elemental_focus": (28, 150, 136), "faster_casting": (206, 156, 28), "fortify": (84, 112, 150),
    "immolate": (196, 48, 28), "increased_aoe": (64, 146, 62), "multiple_projectiles": (178, 122, 44),
    "ruthless": (150, 26, 46), "spell_echo": (182, 66, 142), "totem_life": (122, 92, 54),
    "vile_toxins": (92, 142, 24),
}


def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def at(angle_deg, radius, centre=(C, C)):
    a = math.radians(angle_deg)
    return (centre[0] + math.cos(a) * radius * N, centre[1] + math.sin(a) * radius * N)


def disc(d, centre, radius, fill):
    r = radius * N
    d.ellipse((centre[0] - r, centre[1] - r, centre[0] + r, centre[1] + r), fill=fill)


def stone(colour):
    img = Image.new("RGBA", (N, N))
    d = ImageDraw.Draw(img)
    disc(d, (C, C), 0.485, INK)
    for i in range(40):  # brass, lit from the top left
        t = i / 39
        disc(d, (C - 0.012 * N * t, C - 0.012 * N * t), 0.462 - 0.05 * t, mix((112, 70, 28), (232, 184, 92), t))
    disc(d, (C, C), 0.40, INK)
    rim = [at(22.5 + 45 * i, 0.385) for i in range(8)]
    table = [at(22.5 + 45 * i, 0.27) for i in range(8)]
    for i in range(8):
        j = (i + 1) % 8
        light = math.cos(math.radians(45 + 45 * i - 225))  # 1 = faces the light
        tone = mix(colour, PALE, 0.42 * light) if light > 0 else mix(colour, INK, -0.55 * light)
        d.polygon([rim[i], rim[j], table[j], table[i]], fill=tone)
        d.line([rim[i], table[i]], fill=mix(colour, INK, 0.45), width=SS)
    d.polygon(table, fill=mix(colour, INK, 0.22))
    gleam = Image.new("RGBA", (N, N))
    ImageDraw.Draw(gleam).polygon([table[3], table[4], table[5], at(-112, 0.06), at(-158, 0.12)], fill=(*mix(colour, PALE, 0.5), 90))
    img.alpha_composite(gleam)
    for a in (45, 135, 225, 315):  # claws of the setting
        disc(d, at(a, 0.405), 0.036, INK)
        disc(d, at(a, 0.405), 0.026, (240, 200, 116))
    return img


def arrow(d, tail, tip, width=0.04, head=0.075):
    dx, dy = tip[0] - tail[0], tip[1] - tail[1]
    n = math.hypot(dx, dy)
    ux, uy = dx / n, dy / n
    w, h = width * N / 2, head * N
    neck = (tip[0] - ux * h, tip[1] - uy * h)
    d.polygon([(tail[0] - uy * w, tail[1] + ux * w), (neck[0] - uy * w, neck[1] + ux * w), (neck[0] - uy * h * .8, neck[1] + ux * h * .8),
               tip, (neck[0] + uy * h * .8, neck[1] - ux * h * .8), (neck[0] + uy * w, neck[1] - ux * w), (tail[0] + uy * w, tail[1] - ux * w)], fill=255)


def pt(x, y):
    return (C + x * N, C + y * N)


def star(d, centre, r, inner=0.3):
    d.polygon([at(45 * i - 90, r if i % 2 == 0 else r * inner, centre) for i in range(8)], fill=255)


def curve(points, steps=16):
    """Closed Catmull-Rom curve through points."""
    out = []
    for i in range(len(points)):
        p0, p1, p2, p3 = (points[(i + k - 1) % len(points)] for k in range(4))
        for s in range(steps):
            t = s / steps
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - e) * t * t + (3 * b - a - 3 * c + e) * t ** 3)
                             for a, b, c, e in zip(p0, p1, p2, p3)))
    return out


def link(d, centre, tilt):
    pts = lambda rx, ry: [(centre[0] + (math.cos(a) * rx * math.cos(tilt) - math.sin(a) * ry * math.sin(tilt)) * N,
                           centre[1] + (math.cos(a) * rx * math.sin(tilt) + math.sin(a) * ry * math.cos(tilt)) * N)
                          for a in (math.tau * i / 48 for i in range(48))]
    d.polygon(pts(0.135, 0.085), fill=255)
    d.polygon(pts(0.085, 0.038), fill=0)


def sign(name):
    m = Image.new("L", (N, N))
    d = ImageDraw.Draw(m)
    if name == "arcane_surge":
        star(d, pt(-0.03, 0.03), 0.21)
        star(d, pt(0.14, -0.13), 0.1)
        star(d, pt(0.15, 0.13), 0.065)
    elif name == "chain":
        a, b = Image.new("L", (N, N)), Image.new("L", (N, N))
        link(ImageDraw.Draw(a), pt(-0.08, 0.075), math.radians(-42))
        link(ImageDraw.Draw(b), pt(0.08, -0.075), math.radians(-42))
        m = ImageChops.lighter(a, b)
    elif name in ("concentrated_effect", "increased_aoe"):
        out = name == "increased_aoe"
        for i in range(4):
            near, far = at(45 + 90 * i, 0.075), at(45 + 90 * i, 0.235)
            arrow(d, near if out else far, far if out else near, 0.045, 0.085)
        disc(d, (C, C), 0.035 if out else 0.055, 255)
    elif name == "elemental_focus":
        d.polygon([at(-90 + 120 * i, 0.24, pt(0, 0.04)) for i in range(3)], fill=255)
        d.polygon([at(-90 + 120 * i, 0.155, pt(0, 0.04)) for i in range(3)], fill=0)
        disc(d, pt(0, 0.045), 0.05, 255)
    elif name == "faster_casting":
        for x in (-0.13, 0.03):
            d.polygon([pt(x, -0.17), pt(x + 0.075, -0.17), pt(x + 0.18, 0), pt(x + 0.075, 0.17), pt(x, 0.17), pt(x + 0.1, 0)], fill=255)
    elif name == "fortify":
        d.polygon([pt(0, -0.215), pt(0.17, -0.15)] + [pt(0.17 * math.cos(a) ** 0.7, 0.0 + 0.23 * math.sin(a)) for a in (math.pi / 2 * i / 10 for i in range(11))]
                  + [pt(-0.17 * math.cos(a) ** 0.7, 0.23 * math.sin(a)) for a in (math.pi / 2 * i / 10 for i in range(10, -1, -1))] + [pt(-0.17, -0.15)], fill=255)
        d.rectangle((*pt(-0.022, -0.12), *pt(0.022, 0.14)), fill=0)
        d.rectangle((*pt(-0.1, -0.05), *pt(0.1, -0.006)), fill=0)
    elif name == "immolate":
        d.polygon(curve([pt(*p) for p in ((0.02, -0.25), (0.05, -0.11), (0.12, -0.09), (0.155, 0.05), (0.08, 0.19), (-0.07, 0.19), (-0.155, 0.06), (-0.1, -0.07), (-0.05, -0.05), (-0.04, -0.15))]), fill=255)
        d.polygon(curve([pt(*p) for p in ((0.01, 0.0), (0.06, 0.1), (0.0, 0.17), (-0.06, 0.1))]), fill=0)
    elif name == "multiple_projectiles":
        for a in (-128, -90, -52):
            arrow(d, at(a, 0.09, pt(0, 0.17)), at(a, 0.37, pt(0, 0.17)), 0.04, 0.09)
        disc(d, pt(0, 0.17), 0.04, 255)
    elif name == "ruthless":
        for x, r in ((-0.13, 0.13), (-0.02, 0.17), (0.11, 0.235)):
            w = 0.022 + 0.1 * (r - 0.12)
            d.polygon(curve([pt(x + r * .55, -r), pt(x + w, 0), pt(x - r * .55, r), pt(x - w * 1.6, 0)]), fill=255)
    elif name == "spell_echo":
        disc(d, pt(-0.15, 0), 0.05, 255)
        for r in (0.13, 0.225, 0.32):
            box = (*pt(-0.15 - r, -r), *pt(-0.15 + r, r))
            d.arc(box, -48, 48, fill=255, width=int(0.045 * N))
    elif name == "totem_life":
        d.rounded_rectangle((*pt(-0.085, -0.2), *pt(0.085, 0.21)), int(0.04 * N), fill=255)
        for y in (-0.06, 0.08):
            d.rectangle((*pt(-0.1, y - 0.011), *pt(0.1, y + 0.011)), fill=0)
        for x in (-0.037, 0.037):
            disc(d, pt(x, -0.13), 0.02, 0)
        d.rectangle((*pt(-0.045, 0.01), *pt(0.045, 0.034)), fill=0)
        for s in (-1, 1):
            d.polygon([pt(s * 0.085, -0.14), pt(s * 0.21, -0.2), pt(s * 0.18, -0.05), pt(s * 0.085, -0.075)], fill=255)
    elif name == "vile_toxins":
        d.polygon(curve([pt(*p) for p in ((-0.04, -0.22), (0.05, -0.03), (0.075, 0.09), (-0.04, 0.19), (-0.155, 0.09), (-0.13, -0.03))]), fill=255)
        disc(d, pt(-0.085, 0.09), 0.03, 0)
        disc(d, pt(0.14, -0.1), 0.05, 255)
        disc(d, pt(0.17, 0.05), 0.032, 255)
    return m


def icon(name):
    img = stone(GEMS[name])
    mask = sign(name)
    edge = mask.filter(ImageFilter.GaussianBlur(3 * SS)).point(lambda v: min(255, v * 5))
    img.paste(Image.new("RGBA", (N, N), (*mix(GEMS[name], INK, 0.75), 255)), mask=edge)
    shade = Image.linear_gradient("L").resize((N, N))
    img.paste(Image.composite(Image.new("RGBA", (N, N), (*mix(PALE, GEMS[name], 0.35), 255)), Image.new("RGBA", (N, N), (*PALE, 255)), shade), mask=mask)
    return img.resize((SIZE, SIZE), Image.LANCZOS)


if __name__ == "__main__":
    icons = {name: icon(name) for name in GEMS}
    for name, img in icons.items():
        img.save(OUT / f"sup_mod_{name}.png")
    if "--sheet" in sys.argv:
        sheet = Image.new("RGBA", (7 * 200, 2 * 200 + 50), (70, 60, 56, 255))
        for i, img in enumerate(icons.values()):
            sheet.alpha_composite(img, (i % 7 * 200 + 4, i // 7 * 200 + 4))
            sheet.alpha_composite(img.resize((40, 40), Image.LANCZOS), (i * 60 + 10, 405))
        sheet.save(sys.argv[sys.argv.index("--sheet") + 1])
