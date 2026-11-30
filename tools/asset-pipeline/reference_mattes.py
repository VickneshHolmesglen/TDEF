"""Cuts and mattes the panels of a character reference sheet (rembg isnet).

The goblin runner v2 sheet ("Art Sample/Goblin Runner Character Reference
Sheet.png") has a textured brown background that GrabCut cannot separate
from the leather and hair; the isnet-general-use model, run on a 3x upscale
of each padded panel, does. Writes RGBA mattes, one per panel.

    python tools/asset-pipeline/reference_mattes.py
"""
import numpy as np
from PIL import Image
from rembg import remove, new_session

SRC = "G:/TDef/Art Sample/Goblin Runner Character Reference Sheet.png"
OUT = "G:/TDef/assets/source/reference/goblin_runner/v2/"
# sheet pixel boxes: the orthographic front/side pair, the face close-ups and
# the 8-angle turnaround (t000 front ... t315 front-left)
BOXES = {"front": (92, 98, 338, 338), "right": (402, 98, 658, 338),
         "face_front": (703, 92, 968, 338), "face_right": (972, 92, 1222, 338)}
for i, c in enumerate([120, 310, 500, 690, 878, 1070, 1255, 1438]):
    BOXES["t%03d" % (i * 45)] = (c - 92, 790, c + 92, 973)


def main():
    sess = new_session("isnet-general-use")
    sheet = Image.open(SRC).convert("RGB")
    for name, (x0, y0, x1, y1) in BOXES.items():
        pad = 20
        crop = sheet.crop((x0 - pad, y0 - pad, x1 + pad, y1 + pad))
        up = crop.resize((crop.width * 3, crop.height * 3), Image.LANCZOS)
        mask = np.array(remove(up, session=sess, only_mask=True).resize(crop.size, Image.LANCZOS))
        rgba = np.dstack([np.array(sheet.crop((x0, y0, x1, y1))), mask[pad:-pad, pad:-pad]])
        Image.fromarray(rgba).save(OUT + name + ".png")
        print(name)


if __name__ == "__main__":
    main()
