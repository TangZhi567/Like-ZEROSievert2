"""Small white shapes of the HUD (dots, arrows, rings, arcs, key caps) in one picture: assets/ui/marks.png, cut up by
scripts/ui/kit.gd. Godot's draw_circle / draw_arc / draw_polygon make new buffers on the graphics card at every call; what
is drawn every frame is cheaper as a piece of a picture.

  python -I tools/gen_marks.py
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "ui")
W, H, SS = 1024, 512, 4

IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=0
mipmaps/generate=true
mipmaps/limit=-1
process/fix_alpha_border=true
process/premult_alpha=false
detect_3d/compress_to=0
"""


def grid(w, h):
    """Sample points of a cell in its pixels (supersampled)."""
    x = (np.arange(w * SS) + 0.5) / SS
    y = (np.arange(h * SS) + 0.5) / SS
    return np.meshgrid(x, y)


def down(m):
    h, w = m.shape
    return m.reshape(h // SS, SS, w // SS, SS).mean(axis=(1, 3))


def poly(x, y, pts):
    """Inside of a polygon that may be dented (even-odd rule)."""
    ins = np.zeros(x.shape, bool)
    n = len(pts)
    for i in range(n):
        (x0, y0), (x1, y1) = pts[i], pts[(i + 1) % n]
        if y0 == y1:
            continue
        c = (y0 > y) != (y1 > y)
        ins ^= c & (x < (x1 - x0) * (y - y0) / (y1 - y0) + x0)
    return ins


def arc(x, y, r, w, half):
    """Band of the width w on the radius r about (0, 0), half: half its angle; its middle points up."""
    a = np.arctan2(x, -y)
    return (np.abs(np.hypot(x, y) - r) < w / 2) & (np.abs(a) < half)


def rounded(x, y, w, h, r):
    qx = np.abs(x - w / 2) - (w / 2 - r)
    qy = np.abs(y - h / 2) - (h / 2 - r)
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) < r


def main():
    img = np.ones((H, W, 4), np.float32)
    img[..., 3] = 0.0

    def put(x0, y0, m, rgb=None):
        a = down(m.astype(np.float32))
        h, w = a.shape
        img[y0:y0 + h, x0:x0 + w, 3] = a
        if rgb is not None:
            img[y0:y0 + h, x0:x0 + w, :3] = rgb

    x, y = grid(128, 128)
    x, y = x - 64, y - 64
    put(0, 0, np.hypot(x, y) < 56)                                                  # dot
    d = lambda a, r: (np.cos(a) * r, np.sin(a) * r)
    put(128, 0, poly(x, y, [d(0, 56), d(2.45, 56), (-56 * 0.35, 0), d(-2.45, 56)]))   # arrow, points right
    put(256, 0, np.abs(x) + np.abs(y) < 56)                                         # diamond
    put(384, 0, poly(x, y, [(-48, -48), (48, -48), (0, 16)]))                       # chevron over a friend
    put(512, 0, np.abs(np.hypot(x, y) - 48) < 9.75)                                 # thick ring
    # where a hit came from: a broad arc with a fine one outside it, 6 px a unit, the top edge is 51 units from the player
    x, y = grid(256, 72)
    x, y = (x - 128) / 6, y / 6 - 51
    k = np.full((72, 256, 3), (0.95, 0.12, 0.08), np.float32)
    fine = arc(x, y, 49.5, 0.9, 0.25)
    k[down(fine.astype(np.float32)) > 0] = (1.0, 0.42, 0.32)
    m = down(arc(x, y, 46.0, 2.6, 0.4).astype(np.float32)) + 0.6 * down(fine.astype(np.float32))
    img[0:72, 640:896, 3] = m
    img[0:72, 640:896, :3] = k
    # thin arc (who is making you out, the way back): 10 px a unit, the top edge is 39.5 units from the middle
    x, y = grid(256, 48)
    put(640, 80, arc((x - 128) / 10, y / 10 - 39.5, 38.0, 1.5, 0.24))
    # key cap: inside and rim (6 px a unit)
    x, y = grid(64, 62)
    inner = rounded(x - 4, y - 4, 64 - 8, 62 - 8, 9)
    outer = rounded(x, y, 64, 62, 12)
    put(896, 0, inner)
    put(960, 0, outer & ~inner)
    x, y = grid(32, 32)
    put(944, 80, np.hypot(x - 16, y - 16) < 12)          # the dot once more, for tiny ones (nothing near that could run into it)
    # a ring that fills up clockwise from the top, 24 steps
    x, y = grid(128, 128)
    x, y = x - 64, y - 64
    a = np.mod(np.arctan2(x, -y), 2 * np.pi) / (2 * np.pi)
    for i in range(24):
        put(i % 8 * 128, 128 + i // 8 * 128, (np.abs(np.hypot(x, y) - 48) < 5.6) & (a <= (i + 1) / 24))
    os.makedirs(OUT, exist_ok=True)
    p = os.path.join(OUT, "marks.png")
    Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).save(p, optimize=True)
    if not os.path.exists(p + ".import"):
        open(p + ".import", "w", newline="\n").write(IMPORT)
    print(p, os.path.getsize(p) // 1024, "KB")


if __name__ == "__main__":
    main()
