# Draws the icon of the game, all by code: a pale grey pine before a low ember sun.
#   python -I tools/gen_icon.py            -> icon.ico (16 ... 256) in the project folder: the exe and the window use it
#   python -I tools/gen_icon.py <folder>   -> into another folder, with icon.png and icon_sheet.png to look at
# Every size is drawn for itself: the small ones have fewer branches, no mist and no far trees, so they stay readable.
import io
import math
import os
import random
import struct
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SIZES = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]      # Godot's exporter takes 16, 32, 48, 64, 128 and 256 out of the .ico

SKY = [(0.00, (22, 29, 33)), (0.38, (44, 56, 60)), (0.62, (104, 82, 66)), (0.78, (176, 98, 52)), (1.00, (196, 108, 54))]
SUN = (240, 150, 74)
SUN_RIM = (250, 190, 122)
HILL = (19, 25, 25)
LIT = (228, 222, 203)        # the side of the pine that catches the light
MID = (172, 176, 168)
SHADE = (112, 121, 119)
DEEP = (58, 68, 69)
SMALL_DARK = (92, 102, 101)
TRUNK = (70, 54, 43)


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def ramp(stops, t):
    for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
        if t <= t1:
            return mix(c0, c1, (t - t0) / max(1e-6, t1 - t0))
    return stops[-1][1]


def rounded(n, r, inset=0.0):
    m = Image.new("L", (n, n), 0)
    ImageDraw.Draw(m).rounded_rectangle([inset, inset, n - 1 - inset, n - 1 - inset], radius=max(0, r - inset), fill=255)
    return m


def tier(cx, top, bot, w, lean, rng, teeth, rough):
    """One storey of branches: a pointed roof with a ragged, drooping hem. Returns the left and the right half."""
    halves = []
    for side in (-1, 1):
        ww = w * (1.0 + rough * rng.uniform(-0.07, 0.05))
        apex = (cx + lean, top)
        tip = (cx + side * ww, bot + rough * rng.uniform(-0.006, 0.008))
        # the upper edge sags a little: a branch carries its own weight
        edge = []
        for k in range(1, 8):
            t = k / 8.0
            x = apex[0] + (tip[0] - apex[0]) * t
            y = apex[1] + (tip[1] - apex[1]) * (t ** 0.90)
            edge.append((x, y))
        hem = []
        for k in range(1, teeth * 2):
            t = k / (teeth * 2.0)
            x = tip[0] + (cx - tip[0]) * t
            up = (bot - top) * (0.17 if k % 2 else 0.02) * (0.35 + 0.65 * min(1.0, t * 2.2))
            y = bot - (bot - top) * 0.16 * math.sin(t * math.pi * 0.5) - up * (1.0 + rough * rng.uniform(-0.3, 0.3))
            hem.append((x, y + (bot - top) * 0.10 * t))
        halves.append([apex] + edge + [tip] + hem + [(cx, bot - (bot - top) * 0.10)])
    return halves


def pine(d, n, cx, top, foot, w, tiers, rng, cols, teeth=4, rough=1.0, trunk=True, slim=0.20):
    """cols: lit side, its shade, dark side, its shade."""
    span = foot - top
    crown = foot - span * 0.10
    if trunk:
        tw = w * 0.13
        d.polygon([((cx - tw * 0.8) * n, (crown - span * 0.12) * n), ((cx + tw * 0.8) * n, (crown - span * 0.12) * n),
                   ((cx + tw * 1.15) * n, foot * n), ((cx - tw * 1.15) * n, foot * n)], fill=TRUNK if trunk is True else trunk)
    boxes = []
    for i in range(tiers):
        t0 = i / tiers
        t1 = (i + 1) / tiers
        y0 = top + (crown - top) * max(0.0, t0 - 0.10 - 0.05 * t0)
        y1 = top + (crown - top) * t1
        boxes.append((y0, y1, w * (slim + (1.0 - slim) * t1 ** 0.95)))
    for i in range(tiers - 1, -1, -1):           # from the ground up, each storey lies over the one below
        y0, y1, ww = boxes[i]
        left, right = tier(cx, y0, y1, ww, 0.0, rng, teeth, rough)
        for half, lit, dark in ((left, cols[0], cols[1]), (right, cols[2], cols[3])):
            d.polygon([(x * n, y * n) for x, y in half], fill=lit)
        if i > 0 and n >= 1000:                  # the storey above throws its shadow here
            yb = boxes[i - 1][1]
            drop = (y1 - y0) * 0.30
            uw = boxes[i - 1][2]
            for side, dark in ((-1, cols[1]), (1, cols[3])):
                d.polygon([(cx * n, (y0 + (y1 - y0) * 0.12) * n), ((cx + side * uw * 0.86) * n, (yb - drop * 0.15) * n),
                           ((cx + side * uw * 0.62) * n, (yb + drop * 0.42) * n), ((cx + side * uw * 0.34) * n, (yb + drop * 0.30) * n),
                           ((cx + side * uw * 0.16) * n, (yb + drop * 0.62) * n), (cx * n, (yb + drop * 0.45) * n)], fill=dark)


def draw(size):
    small = size <= 24
    middle = size <= 48
    ss = max(4, 2048 // size) if not small else 64
    n = size * ss
    rng = random.Random(7)

    yy = np.linspace(0.0, 1.0, n)
    col = np.array([ramp(SKY, float(v)) for v in yy], dtype=np.uint8)
    img = Image.fromarray(np.repeat(col[:, None, :], n, axis=1), "RGB")

    # the sun, half sunk behind the trees
    sx, sy, sr = (0.5, 0.56, 0.31) if not small else (0.5, 0.53, 0.375)
    if not middle:
        glow = Image.new("L", (256, 256), 0)
        ImageDraw.Draw(glow).ellipse([(sx - sr * 1.30) * 256, (sy - sr * 1.30) * 256, (sx + sr * 1.30) * 256, (sy + sr * 1.30) * 256], fill=150)
        glow = glow.filter(ImageFilter.GaussianBlur(20)).resize((n, n), Image.BICUBIC)
        img.paste(Image.new("RGB", (n, n), (206, 116, 60)), (0, 0), glow)
    d = ImageDraw.Draw(img)
    d.ellipse([(sx - sr) * n, (sy - sr) * n, (sx + sr) * n, (sy + sr) * n], fill=SUN_RIM if not middle else SUN)
    if not middle:
        k = 0.955
        d.ellipse([(sx - sr * k) * n, (sy - sr * k) * n, (sx + sr * k) * n, (sy + sr * k) * n], fill=SUN)

    # the forest behind: two rows, the farther one lost in the haze
    if not small:
        rows = [(0.80, (134, 84, 56), 11, 0.155, 0.055, 3), (0.90, (62, 52, 47), 7, 0.25, 0.085, 5)] if not middle \
            else [(0.88, (74, 58, 49), 5, 0.22, 0.10, 2)]
        for ri, (base, c, count, h, w, seed) in enumerate(rows):
            r2 = random.Random(seed)
            for i in range(count):
                x = (i + 0.5) / count + r2.uniform(-0.02, 0.02)
                hh = h * r2.uniform(0.78, 1.18)
                if abs(x - 0.5) < 0.13:
                    hh *= 0.7
                pine(d, n, x, base - hh, base + 0.03, w * r2.uniform(0.9, 1.1), 4 if not middle else 3, r2, (c, c, c, c), 3, 0.6, c)
            d.rectangle([0, int(base * n), n, n], fill=c)
            if not middle:                       # haze between the rows
                veil = np.zeros((256, 1), np.float32)
                y = np.linspace(0, 1, 256)
                veil[:, 0] = np.clip(1 - np.abs(y - base) / 0.10, 0, 1) ** 1.5 * (70 if ri == 0 else 46)
                a = Image.fromarray(veil.astype(np.uint8), "L").resize((n, n), Image.BICUBIC)
                img.paste(Image.new("RGB", (n, n), (204, 140, 96)), (0, 0), a)
                d = ImageDraw.Draw(img)

    # the ground
    ground = []
    g0 = 0.885 if not small else 0.86
    for i in range(65):
        x = i / 64.0
        ground.append((x * n, (g0 - 0.030 * math.sin(x * math.pi) + 0.008 * math.sin(x * 9.0 + 0.6)) * n))
    d.polygon(ground + [(n, n), (0, n)], fill=HILL)

    # the grey pine
    cols = (LIT, MID, SHADE, DEEP)
    if small:
        pine(d, n, 0.5, 0.05, 0.97, 0.315, 3, rng, (LIT, LIT, SMALL_DARK, SMALL_DARK), 1, 0.0, slim=0.10)
    elif middle:
        pine(d, n, 0.5, 0.055, 0.950, 0.315, 4, rng, (LIT, LIT, SHADE, SHADE), 2, 0.2, slim=0.14)
    else:
        pine(d, n, 0.5, 0.055, 0.935, 0.315, 7, rng, cols, 4, 1.0)

    # corners, rim
    rad = 0.20 * n
    out = img.convert("RGBA")
    out.putalpha(rounded(n, rad))
    if not small:
        bw = max(1.0, 0.016 * n)
        rim = Image.new("RGBA", (n, n), (12, 15, 16, 255))
        ring = np.array(rounded(n, rad), np.int16) - np.array(rounded(n, rad, bw), np.int16)
        rim.putalpha(Image.fromarray(np.clip(ring * 0.55, 0, 255).astype(np.uint8), "L"))
        out = Image.alpha_composite(out, rim)
    # premultiplied, so the dark outside does not bleed into the corners
    px = np.asarray(out, np.float32)
    px[..., :3] *= px[..., 3:4] / 255.0
    px = px.reshape(size, ss, size, ss, 4).mean(axis=(1, 3))
    a = px[..., 3:4]
    px[..., :3] = np.where(a > 0, px[..., :3] * 255.0 / np.maximum(a, 1e-3), 0)
    res = Image.fromarray(np.clip(px + 0.5, 0, 255).astype(np.uint8), "RGBA")
    if middle:
        rgb = res.convert("RGB").filter(ImageFilter.UnsharpMask(radius=0.6, percent=45, threshold=0))
        rgb.putalpha(res.getchannel("A"))
        res = rgb
    return res


def bmp_frame(im):
    """32 bit picture of an .ico: bottom up BGRA and the old one bit mask."""
    w, h = im.size
    px = np.asarray(im, np.uint8)[::-1]
    data = px[..., [2, 1, 0, 3]].tobytes()
    row = (w + 31) // 32 * 4
    mask = bytearray()
    for y in range(h):
        bits = bytearray(row)
        for x in range(w):
            if px[y, x, 3] < 128:
                bits[x // 8] |= 0x80 >> (x % 8)
        mask += bits
    return struct.pack("<IiiHHIIiiII", 40, w, h * 2, 1, 32, 0, len(data) + len(mask), 0, 0, 0, 0) + data + bytes(mask)


def png_frame(im):
    b = io.BytesIO()
    im.save(b, "PNG", optimize=True)
    return b.getvalue()


def write_ico(path, ims):
    frames = [(im.size[0], png_frame(im) if im.size[0] >= 256 else bmp_frame(im)) for im in ims]
    at = 6 + 16 * len(frames)
    head = struct.pack("<HHH", 0, 1, len(frames))
    for s, data in frames:
        head += struct.pack("<BBBBHHII", s % 256, s % 256, 0, 0, 1, 32, len(data), at)
        at += len(data)
    with open(path, "wb") as f:
        f.write(head + b"".join(data for _, data in frames))


def sheet(ims, path):
    """All sizes on a light and a dark strip, the small ones also enlarged."""
    w = sum(i.size[0] + 14 for i in ims) + 14
    out = Image.new("RGB", (w, 2 * 284 + 150), (30, 32, 34))
    for k, bg in enumerate([(240, 240, 240), (32, 34, 37)]):
        strip = Image.new("RGB", (w, 284), bg)
        x = 14
        for i in ims:
            strip.paste(i, (x, 270 - i.size[1]), i)
            x += i.size[0] + 14
        out.paste(strip, (0, k * 284))
    x = 14
    for i in ims[:6]:
        big = i.resize((128, 128), Image.NEAREST)
        out.paste(big, (x, 2 * 284 + 11), big)
        x += 142
    out.save(path)


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    dst = sys.argv[1] if len(sys.argv) > 1 else root
    ims = [draw(s) for s in SIZES]
    write_ico(os.path.join(dst, "icon.ico"), ims)
    if len(sys.argv) > 1:
        ims[-1].save(os.path.join(dst, "icon.png"), optimize=True)
        sheet(ims, os.path.join(dst, "icon_sheet.png"))
    print("icon.ico ->", dst)


if __name__ == "__main__":
    main()
