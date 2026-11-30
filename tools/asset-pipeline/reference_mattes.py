"""Cuts and mattes the panels of a character reference sheet (rembg isnet).

The goblin runner v2 sheet ("Art Sample/Goblin Runner Character Reference
Sheet.png") has a textured brown background that GrabCut cannot separate
from the leather and hair; the isnet-general-use model, run on a 3x upscale
of each padded panel, does. Writes RGBA mattes, one per panel.

    python tools/asset-pipeline/reference_mattes.py            # mattes
    python tools/asset-pipeline/reference_mattes.py register   # face close-ups

register: the face close-ups are drawn ~1.7x larger than the true-scale
front/side pair. Each is fitted onto its ortho view (head only, masked
template match over scale and a small tilt; the side close-up shows the left
profile, so it is mirrored first) and re-sampled into that view's frame at
1/f resolution: face_front_reg.png (front), face_right_reg.png (right side,
mirrored) and face_left_reg.png (left side). Calibration for ref_paint:
k = K * f, centre column = col / f, ground row = row / f (left: width - 1 -
column).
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


# ortho calibration of the v2 pair: (centre column, ground row)
K = 1.1 / 233.0
ORTHO = {"front": (120.0, 236.0), "right": (77.4, 236.0)}


def _load(name, flip=False):
    import cv2
    im = cv2.imread(OUT + name + ".png", cv2.IMREAD_UNCHANGED)
    if flip:
        im = im[:, ::-1].copy()
    a = (im[:, :, 3] > 128).astype(np.float32)
    return im, im[:, :, :3].astype(np.float32) * a[:, :, None], a


def _fit(face, ortho, flip):
    """(tilt deg, scale f, x0, y0): the close-up's head on the ortho view."""
    import cv2
    _, O, _ = _load(ortho)
    _, F0, A0 = _load(face, flip)
    H, W = A0.shape
    best = None
    for ang in range(-15, 16, 3):
        M = cv2.getRotationMatrix2D((W / 2, H / 2), ang, 1.0)
        F = cv2.warpAffine(F0, M, (W, H))[:int(H * 0.72)]
        A = cv2.warpAffine(A0, M, (W, H))[:int(H * 0.72)]
        for f in np.arange(0.35, 0.95, 0.01):
            w, h = int(A.shape[1] * f), int(A.shape[0] * f)
            if w >= O.shape[1] or h >= O.shape[0]:
                continue
            t = cv2.resize(F, (w, h), interpolation=cv2.INTER_AREA)
            m = cv2.resize(A, (w, h), interpolation=cv2.INTER_AREA)
            r = cv2.matchTemplate(O, t, cv2.TM_SQDIFF, mask=np.dstack([m] * 3)) / max(m.sum(), 1)
            v, _, loc, _ = cv2.minMaxLoc(r)
            if best is None or v < best[0]:
                best = (v, ang, float(f), loc)
    return best[1], best[2], best[3][0], best[3][1]


def register():
    import cv2
    for face, ortho, flip, outs in (("face_front", "front", False, ("face_front_reg",)),
                                    ("face_right", "right", True, ("face_right_reg", "face_left_reg"))):
        ang, f, x0, y0 = _fit(face, ortho, flip)
        im, _, _ = _load(face, flip)
        H, W = im.shape[:2]
        oh, ow = cv2.imread(OUT + ortho + ".png", cv2.IMREAD_UNCHANGED).shape[:2]
        # close-up px -> ortho px is rotate(ang) then scale f then shift
        # (x0, y0); the output frame is the ortho frame at 1/f resolution
        M = cv2.getRotationMatrix2D((W / 2, H / 2), ang, 1.0)
        M[:, 2] += (x0 / f, y0 / f)
        size = (int(round(ow / f)), int(round(oh / f)))
        reg = cv2.warpAffine(im, M, size, flags=cv2.INTER_LINEAR, borderValue=(0, 0, 0, 0))
        ax, gr = ORTHO[ortho]
        # head only: the close-ups' collars and shoulder pieces would paint
        # over the vest and pauldron. World metres: below the chin (0.47)
        # nothing, and away from the face column (|y| > 0.16 front, x < 0.3
        # side) nothing below the ear roots (0.64).
        rows, cols = np.mgrid[0:size[1], 0:size[0]]
        z = (gr / f - rows) * K * f
        c = (cols - ax / f) * K * f
        face = (np.abs(c) < 0.16) if ortho == "front" else (c > 0.3)
        keep = (z > 0.47) & (face | (z > 0.64))
        reg[:, :, 3] = np.where(keep, reg[:, :, 3], 0).astype(reg.dtype)
        cv2.imwrite(OUT + outs[0] + ".png", reg)
        print("%s: tilt %d, f %.3f -> k %.7f, column %.1f, ground %.1f, size %s"
              % (outs[0], ang, f, K * f, ax / f, gr / f, size))
        if len(outs) > 1:
            cv2.imwrite(OUT + outs[1] + ".png", reg[:, ::-1])
            print("%s: mirrored, column %.1f" % (outs[1], size[0] - 1 - ax / f))


if __name__ == "__main__":
    import sys
    register() if sys.argv[1:] == ["register"] else main()
