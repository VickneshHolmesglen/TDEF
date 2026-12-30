"""Derives the game's own effect textures from the effekseer-vfx starter set (MIT) in vfx/textures/processed/.

Outlines and shading are baked in, so a layer keeps a dark edge whatever colour the recipe or the game tints it.
Run after `vfx init`: python make_textures.py
"""
import json
import math
import random
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

DIR = Path(__file__).parent / "vfx/textures/processed"


def alpha_of(name, size):
    return Image.open(DIR / f"{name}.png").convert("RGBA").resize((size, size), Image.LANCZOS).getchannel("A")


def compose(value, alpha, out):
    Image.merge("RGBA", (value, value, value, alpha)).save(DIR / f"{out}.png")


def outlined(mask, width, out, shade=None):
    """White (or shaded) shape with a dark painted edge of `width` px."""
    grown = mask.filter(ImageFilter.MaxFilter(width * 2 + 1)).filter(ImageFilter.GaussianBlur(.8))
    body = shade if shade else Image.new("L", mask.size, 255)
    compose(Image.composite(body, Image.new("L", mask.size, 58), mask), grown, out)


def polygon(points, size=128):
    big = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(big).polygon([(x * size * 4, y * size * 4) for x, y in points], fill=255)
    return big.resize((size, size), Image.LANCZOS)


# The painted cloud holds its shading in alpha: make the body solid and move that shading into its value.
soft = alpha_of("T_Explosion01", 256)
compose(soft.point(lambda a: min(255, 120 + a * 150 // 255) if a > 8 else 120), soft.point(lambda a: min(255, a * 3)), "T_Cloud01")

outlined(alpha_of("T_IceShard01", 128).point(lambda a: min(255, a * 2)), 3, "T_IceInk01",
         alpha_of("T_IceShard01", 128).point(lambda a: 130 + a * 125 // 255))
# Five uneven forked bolts, thick at the middle and thin at the tips.
rng = random.Random(7)
bolts = Image.new("L", (1024, 1024), 0)
pen = ImageDraw.Draw(bolts)


def bolt(at, angle, reach, width, forks):
    steps = 5
    for i in range(steps):
        turn = angle + rng.uniform(.35, .7) * (1 if i % 2 else -1)
        to = (at[0] + math.cos(turn) * reach / steps, at[1] + math.sin(turn) * reach / steps)
        thick = width * (1 - .8 * (i + .5) / steps)
        pen.line([at, to], fill=255, width=round(thick))
        pen.ellipse([to[0] - thick * .45, to[1] - thick * .45, to[0] + thick * .45, to[1] + thick * .45], fill=255)
        at = to
        if forks and i == 1:
            bolt(at, angle + rng.choice([-.8, .8]), reach * .42, thick * .8, 0)


for angle, reach in [(-1.9, 470), (-.6, 430), (.55, 480), (1.75, 380), (3.0, 460)]:
    bolt((512, 512), angle, reach, 58, 1)
outlined(bolts.resize((256, 256), Image.LANCZOS), 3, "T_Bolt01")

rock = polygon([(.3, .2), (.62, .14), (.84, .42), (.74, .78), (.4, .86), (.16, .56)])
light = polygon([(.3, .2), (.62, .14), (.66, .44), (.36, .52), (.16, .56)])
outlined(rock, 5, "T_Rock01", ImageChops.add(Image.new("L", rock.size, 165), light.point(lambda a: a * 90 // 255)))

star = [(.5 + r * math.sin(math.pi * i / 4), .5 - r * math.cos(math.pi * i / 4)) for i in range(8) for r in [.42 if i % 2 == 0 else .13]]
outlined(polygon(star), 4, "T_Glint01")

# The recipe linter wants an origin for every texture. These are derived or drawn here, not image-model output.
ORIGINS = {
    "T_Cloud01": (256, "T_Explosion01 with its painted shading moved from alpha into value"),
    "T_IceInk01": (128, "T_IceShard01 with a dark outline"),
    "T_Bolt01": (256, "drawn forked bolts with a dark outline"),
    "T_Rock01": (128, "drawn polygon rock with one lit face and a dark outline"),
    "T_Glint01": (128, "drawn four-point star with a dark outline"),
}
path = DIR.parents[1] / "texture_prompts.json"
data = json.loads(path.read_text(encoding="utf-8"))
data["prompts"] = [p for p in data["prompts"] if p["id"] not in ORIGINS] + [
    {"id": name, "size": size, "prompt": f"No image model: made by make_textures.py: {how}."}
    for name, (size, how) in ORIGINS.items()]
path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
