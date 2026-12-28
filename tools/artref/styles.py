"""Render the four 2D art-style references + a comparison sheet.

usage: python styles.py [pixel|vector|paint|ink|sheet|all]
"""
import math
import sys
import time

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from common import *
import scene2d as S

OUT_W, OUT_H = W * SCALE, H * SCALE  # 1280x720
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], np.float32) / 16.0


def bayer(h, w):
    return np.tile(BAYER, (h // 4 + 1, w // 4 + 1))[:h, :w]


# ======================================================================= HUDs
def hud_clean(im, accent=(214, 132, 60), font=FONT_SANS, panel=(14, 16, 18, 170), line=(255, 255, 255, 40), text=(226, 222, 206)):
    """Modern clean HUD drawn at 2x then downsampled (for vector/paint)."""
    k = 2
    layer = Image.new("RGBA", (OUT_W * k, OUT_H * k), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    F = lambda sz, f=font: ImageFont.truetype(f, sz * k)
    B = lambda *v: tuple(x * k for x in v)
    # zone
    d.rounded_rectangle(B(16, 16, 330, 84), radius=10 * k, fill=panel, outline=line, width=k)
    d.text(B(30, 22), HUD["zone"], font=F(20, FONT_SANS_BOLD), fill=text)
    d.text(B(30, 52), HUD["extract"], font=F(15), fill=(124, 214, 146))
    # minimap
    d.rounded_rectangle(B(1096, 16, 1264, 156), radius=10 * k, fill=panel, outline=line, width=k)
    d.rounded_rectangle(B(1104, 24, 1256, 128), radius=6 * k, fill=(38, 46, 40, 230))
    d.rectangle(B(1184, 34, 1244, 74), outline=(150, 150, 140, 200), width=k)
    for i in range(14):
        d.ellipse(B(1114 + i * 5, 116 - i * 4, 1117 + i * 5, 119 - i * 4), fill=(120, 104, 76, 220))
    d.polygon(B(1166, 96, 1160, 104, 1172, 104), fill=(245, 245, 230))
    d.ellipse(B(1214, 52, 1222, 60), fill=(230, 70, 50))
    d.ellipse(B(1112, 58, 1122, 68), fill=(110, 230, 140))
    d.text(B(1108, 130), "剩余 " + HUD["timer"], font=F(15), fill=text)
    # vitals
    d.rounded_rectangle(B(16, 588, 400, 704), radius=10 * k, fill=panel, outline=line, width=k)
    hp, hpm = HUD["hp"]
    d.text(B(30, 598), "生命", font=F(15), fill=text)
    d.rounded_rectangle(B(80, 602, 380, 618), radius=8 * k, fill=(60, 24, 22, 230))
    d.rounded_rectangle(B(80, 602, 80 + 300 * hp // hpm, 618), radius=8 * k, fill=(196, 56, 46))
    d.text(B(334, 598), f"{hp}/{hpm}", font=F(14, FONT_SANS_BOLD), fill=(255, 236, 226))
    d.text(B(30, 628), "体力", font=F(15), fill=text)
    d.rounded_rectangle(B(80, 634, 380, 644), radius=5 * k, fill=(28, 44, 28, 230))
    d.rounded_rectangle(B(80, 634, 80 + int(300 * HUD["stamina"]), 644), radius=5 * k, fill=(126, 186, 92))
    for i, (lab, v, c) in enumerate([("饱食", HUD["food"], (214, 170, 80)), ("水分", HUD["water"], (90, 170, 220))]):
        x = 30 + i * 180
        d.text(B(x, 660), lab, font=F(14), fill=(190, 186, 166))
        d.rounded_rectangle(B(x + 40, 667, x + 160, 675), radius=4 * k, fill=(40, 40, 40, 220))
        d.rounded_rectangle(B(x + 40, 667, x + 40 + int(120 * v / 100), 675), radius=4 * k, fill=c)
    x = 414
    for s_ in HUD["status"]:
        w = 24 + 17 * len(s_)
        c = (168, 40, 34, 235) if "流血" in s_ else (120, 128, 40, 235)
        d.rounded_rectangle(B(x, 668, x + w, 700), radius=16 * k, fill=c)
        d.text(B(x + 12, 672), s_, font=F(16, FONT_SANS_BOLD), fill=(255, 244, 230))
        x += w + 8
    # weapon
    d.rounded_rectangle(B(900, 588, 1264, 704), radius=10 * k, fill=panel, outline=line, width=k)
    d.text(B(916, 596), HUD["weapon"], font=F(17, FONT_SANS_BOLD), fill=text)
    a, am = HUD["ammo"]
    d.text(B(916, 624), f"{a}", font=F(40, FONT_SANS_BOLD), fill=(255, 238, 196))
    d.text(B(976, 646), f"/ {am}", font=F(18), fill=(160, 156, 140))
    d.text(B(1060, 632), HUD["mode"], font=F(16, FONT_SANS_BOLD), fill=accent)
    d.text(B(1060, 660), HUD["caliber"], font=F(14), fill=(170, 166, 150))
    for i in range(30):
        c = (236, 204, 120) if i < a else (80, 76, 66)
        d.rectangle(B(1060 + i * 6, 690, 1063 + i * 6, 697), fill=c)
    # crosshair + damage number
    cx, cy = (ENEMY[0] - 3) * SCALE, (ENEMY[1] - 5) * SCALE
    for (ax, ay, bx, by) in [(-18, 0, -7, 0), (7, 0, 18, 0), (0, -18, 0, -7), (0, 7, 0, 18)]:
        d.line(B(cx + ax, cy + ay, cx + bx, cy + by), fill=(250, 250, 240, 240), width=2 * k)
    d.text(B(cx - 6, cy - 70), HUD["dmg"], font=F(26, FONT_SANS_BOLD), fill=(255, 214, 96), stroke_width=3 * k, stroke_fill=(40, 20, 10))
    layer = layer.resize((OUT_W, OUT_H), Image.LANCZOS)
    base = im.convert("RGBA")
    base.alpha_composite(layer)
    return base.convert("RGB")


def hud_pixel(im640):
    hd = ImageDraw.Draw(im640, "RGBA")
    hd.fontmode = "1"
    f12 = ImageFont.truetype(FONT_BITMAP, 12)
    f16 = ImageFont.truetype(FONT_BITMAP, 16)
    TXT, ACC = (220, 214, 192), (226, 132, 58)

    def panel(box):
        x0, y0, x1, y1 = box
        hd.rectangle(box, fill=(14, 16, 18, 210))
        hd.rectangle(box, outline=(76, 80, 70))
        hd.line((x0 + 1, y0 + 1, x1 - 1, y0 + 1), fill=(110, 112, 100))

    panel((6, 6, 168, 44))
    hd.text((12, 10), HUD["zone"], font=f12, fill=TXT)
    hd.text((12, 27), HUD["extract"], font=f12, fill=(124, 214, 146))
    panel((548, 6, 634, 78))
    hd.rectangle((552, 10, 630, 62), fill=(36, 44, 38))
    hd.rectangle((592, 15, 622, 36), outline=(130, 130, 120))
    hd.point([(558 + k * 3, 58 - k * 2) for k in range(13)], fill=(116, 100, 72))
    hd.polygon([(583, 47), (580, 51), (586, 51)], fill=(244, 244, 230))
    hd.rectangle((608, 25, 610, 27), fill=(226, 64, 44))
    hd.rectangle((556, 28, 559, 31), fill=(110, 230, 140))
    hd.text((556, 64), "剩余 " + HUD["timer"], font=f12, fill=TXT)
    panel((6, 294, 200, 354))
    hp, hpm = HUD["hp"]
    hd.text((12, 299), "生命", font=f12, fill=TXT)
    hd.rectangle((44, 301, 186, 310), fill=(50, 20, 20))
    hd.rectangle((44, 301, 44 + 142 * hp // hpm, 310), fill=(186, 48, 40))
    hd.line((44, 301, 44 + 142 * hp // hpm, 301), fill=(236, 110, 90))
    hd.text((152, 299), f"{hp}", font=f12, fill=(255, 236, 226))
    hd.text((12, 315), "体力", font=f12, fill=TXT)
    hd.rectangle((44, 318, 186, 323), fill=(26, 40, 26))
    hd.rectangle((44, 318, 44 + int(142 * HUD["stamina"]), 323), fill=(120, 180, 84))
    hd.text((12, 334), f"饱食 {HUD['food']}", font=f12, fill=(214, 176, 90))
    hd.text((84, 334), f"水分 {HUD['water']}", font=f12, fill=(110, 176, 220))
    x = 206
    for s_ in HUD["status"]:
        w = 8 + 12 * len(s_)
        hd.rectangle((x, 336, x + w, 352), fill=(150, 36, 30) if "流血" in s_ else (110, 116, 36))
        hd.text((x + 4, 338), s_, font=f12, fill=(255, 240, 220))
        x += w + 4
    panel((448, 294, 634, 354))
    hd.text((456, 299), HUD["weapon"], font=f12, fill=TXT)
    a, am = HUD["ammo"]
    hd.text((456, 315), f"{a}", font=f16, fill=(255, 236, 180))
    hd.text((480, 319), f"/{am}", font=f12, fill=(150, 146, 130))
    hd.text((528, 318), HUD["mode"], font=f12, fill=ACC)
    hd.text((456, 336), HUD["caliber"], font=f12, fill=(150, 146, 130))
    cx, cy = (ENEMY[0] - 3) * 2, (ENEMY[1] - 5) * 2
    for (ax, ay, bx, by) in [(-9, 0, -4, 0), (4, 0, 9, 0), (0, -9, 0, -4), (0, 4, 0, 9)]:
        hd.line((cx + ax, cy + ay, cx + bx, cy + by), fill=(244, 244, 230))
    hd.text((cx - 4, cy - 34), HUD["dmg"], font=f16, fill=(255, 214, 96))
    return im640


# ======================================================================= styles
def style_pixel():
    s = 2
    R = S.render(s, outline_px=1, outline_col=(16, 18, 20), tufts=700)
    rgb = R["rgb"]
    RH, RW = rgb.shape[:2]
    by = bayer(RH, RW)
    step = 9.0
    rgb = np.floor(rgb / step + by[..., None] * 0.9) * step  # ordered-dither posterize
    rgb = S.lighting(rgb, s, fog_strength=0.6, dither=by, band=5)
    im = Image.fromarray(rgb.astype(np.uint8))
    im = S.fx_overlay(im, s, "pixel")
    im = hud_pixel(im.convert("RGB"))
    im = im.resize((OUT_W, OUT_H), Image.NEAREST)
    im.save(os.path.join(OUT, "A_hibit_pixel.png"))


def style_vector():
    s = 8
    R = S.render(s, outline_px=3, outline_col=(20, 20, 26), tufts=1100)
    rgb = S.lighting(R["rgb"], s, fog_strength=0.58)
    im = Image.fromarray(rgb.astype(np.uint8))
    im = S.fx_overlay(im, s, "vector")
    # bloom
    big = np.asarray(im, np.float32)
    bright = np.clip(big - 170, 0, 255)
    bl = np.asarray(Image.fromarray(bright.astype(np.uint8)).filter(ImageFilter.GaussianBlur(6 * s / 4)), np.float32)
    im = Image.fromarray(np.clip(big + bl * 0.9, 0, 255).astype(np.uint8))
    im = im.resize((OUT_W, OUT_H), Image.LANCZOS)
    im = hud_clean(im)
    im.save(os.path.join(OUT, "B_vector_cel.png"))


def style_paint():
    s = 8
    R = S.render(s, outline_px=0, shade=True, tufts=1100)
    rgb = S.lighting(R["rgb"] * 1.22, s, fog_strength=0.5)
    src = Image.fromarray(rgb.astype(np.uint8))
    src = S.fx_overlay(src, s, "paint")
    k = 2  # paint at 2560x1440
    PW, PH = OUT_W * k, OUT_H * k
    src = src.resize((PW, PH), Image.LANCZOS)
    A = np.asarray(src, np.float32)
    rng = np.random.default_rng(11)
    lum = np.asarray(src.convert("L").filter(ImageFilter.GaussianBlur(3 * k)), np.float32)
    gy, gx = np.gradient(lum)
    flow = value_noise(PW, PH, 40 * k, 77) * 6.28
    canvas = src.filter(ImageFilter.GaussianBlur(5 * k))
    d = ImageDraw.Draw(canvas)
    detail = np.asarray(src.filter(ImageFilter.FIND_EDGES).convert("L").filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(4)), np.float32)
    passes = [(7 * k, 16 * k, 0.0, 9), (4 * k, 10 * k, 6.0, 6), (2 * k, 5 * k, 22.0, 3)]
    for (rad, length, thresh, step) in passes:
        blur = np.asarray(src.filter(ImageFilter.GaussianBlur(rad * 0.5)), np.float32)
        pts = []
        for y in range(0, PH, step * k):
            for x in range(0, PW, step * k):
                px = min(PW - 1, x + rng.integers(0, step * k))
                py = min(PH - 1, y + rng.integers(0, step * k))
                if detail[py, px] < thresh:
                    continue
                pts.append((px, py))
        rng.shuffle(pts)
        for (px, py) in pts:
            g = math.hypot(gx[py, px], gy[py, px])
            ang = math.atan2(gy[py, px], gx[py, px]) + math.pi / 2 if g > 0.6 else flow[py, px]
            ang += rng.normal(0, 0.25)
            L = length * rng.uniform(0.6, 1.1)
            c = blur[py, px] * rng.uniform(0.95, 1.06) + rng.normal(0, 3, 3)
            c = tuple(int(v) for v in np.clip(c, 0, 255))
            x0, y0 = px - math.cos(ang) * L / 2, py - math.sin(ang) * L / 2
            x1, y1 = px + math.cos(ang) * L / 2, py + math.sin(ang) * L / 2
            d.line((x0, y0, x1, y1), fill=c, width=int(rad))
            r = rad / 2
            d.ellipse((x0 - r, y0 - r, x0 + r, y0 + r), fill=c)
            d.ellipse((x1 - r, y1 - r, x1 + r, y1 + r), fill=c)
    # canvas weave + slight warm grade
    P = np.asarray(canvas, np.float32)
    # let focal detail (characters, props, edges) show through the strokes
    obj = Image.fromarray(((R["pid"] != 0) * 255).astype(np.uint8)).resize((PW, PH), Image.NEAREST)
    obj = np.asarray(obj.filter(ImageFilter.GaussianBlur(3 * k)), np.float32)[..., None] / 255.0
    soft = np.asarray(src.filter(ImageFilter.GaussianBlur(1.2 * k)), np.float32)
    P = P * (1 - obj * 0.55) + soft * obj * 0.55
    # gentle contrast / saturation lift
    m = P.mean(axis=2, keepdims=True)
    P = m + (P - m) * 1.18
    P = (P - 128) * 1.08 + 132
    wy, wx = np.mgrid[0:PH, 0:PW]
    weave = (np.sin(wx * 1.3) * np.sin(wy * 1.3)) * 4 + (rng.random((PH, PW)) - 0.5) * 8
    P = P + weave[..., None]
    P = P * np.array([1.04, 1.0, 0.94]) + np.array([6, 4, 0])
    im = Image.fromarray(np.clip(P, 0, 255).astype(np.uint8)).resize((OUT_W, OUT_H), Image.LANCZOS)
    im = hud_clean(im, accent=(226, 150, 80), panel=(24, 20, 16, 150), line=(255, 230, 200, 50), text=(236, 226, 204))
    im.save(os.path.join(OUT, "C_painterly.png"))


def style_ink():
    s = 4
    R = S.render(s, outline_px=0, shade=True, tufts=500)
    rgb = S.lighting(R["rgb"] * 1.35, s, fog_strength=0.45)
    pid, acc = R["pid"], R["accent"]
    RH, RW = pid.shape
    rng = np.random.default_rng(5)
    # wobble warp for hand-drawn lines
    wx = (value_noise(RW, RH, 18, 41) - 0.5) * 3.0
    wy = (value_noise(RW, RH, 18, 42) - 0.5) * 3.0
    yy, xx = np.mgrid[0:RH, 0:RW]
    sx = np.clip((xx + wx).astype(int), 0, RW - 1)
    sy = np.clip((yy + wy).astype(int), 0, RH - 1)
    P = pid[sy, sx]
    edge = (P != np.roll(P, 1, 0)) | (P != np.roll(P, 1, 1))
    outer = edge & ((P == 0) | (np.roll(P, 1, 0) == 0) | (np.roll(P, 1, 1) == 0))
    E = Image.fromarray((edge * 255).astype(np.uint8))
    thick = value_noise(RW, RH, 30, 43) > 0.45
    Eo = np.asarray(Image.fromarray((outer * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3)), bool)
    lines = np.asarray(E, bool) | (Eo & thick)
    # ground texture edges from luminance (sparse)
    lum = rgb.mean(axis=2)
    gl = np.asarray(Image.fromarray(lum.astype(np.uint8)).filter(ImageFilter.FIND_EDGES), np.float32)
    lines |= (gl > 26) & (pid == 0) & (rng.random((RH, RW)) > 0.5)
    # hatching by tone
    tone = np.asarray(Image.fromarray(lum.astype(np.uint8)).filter(ImageFilter.GaussianBlur(2)), np.float32) / 255.0
    jit = (value_noise(RW, RH, 12, 44) - 0.5) * 3
    h1 = ((xx + yy + jit) % 8) < 1.1
    h2 = ((xx - yy + jit) % 8) < 1.1
    h3 = ((yy + jit * 0.5) % 6) < 1.0
    ramp = value_noise(RW, RH, 6, 47) * 0.04
    hatch = (h1 & (tone < 0.22 + ramp)) | (h2 & (tone < 0.13 + ramp)) | (h3 & (tone < 0.07))
    # paper
    paper = np.array([238, 230, 212], np.float32) + (value_noise(RW, RH, 60, 45)[..., None] - 0.5) * 18
    fib = rng.random((RH, RW)) > 0.996
    paper[fib] -= 20
    out = paper.copy()
    wash = np.clip(0.85 - tone * 1.6, 0, 1)[..., None] * 0.30  # grey ink wash
    out = out * (1 - wash) + np.array([60, 58, 64], np.float32) * wash
    out[hatch] = out[hatch] * 0.45 + np.array([40, 38, 44]) * 0.55
    # red accent watercolour bleed
    am = Image.fromarray((np.clip(acc, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(3))
    am = np.asarray(am, np.float32)[..., None] / 255.0
    am = am * (0.8 + 0.4 * value_noise(RW, RH, 8, 46)[..., None])
    out = out * (1 - am * 0.8) + np.array([182, 36, 30], np.float32) * am * 0.8
    out[lines] = np.array([28, 26, 30], np.float32)
    im = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im, "RGBA")
    # tracer as hand-drawn dashes + flash star
    dd = (math.cos(AIM), math.sin(AIM))
    mx, my = PLAYER[0] + 1 + dd[0] * 12.8, PLAYER[1] - 5 + dd[1] * 12.8
    tx, ty = ENEMY[0] - 6, ENEMY[1] - 6
    for t in np.arange(0.05, 1.0, 0.08):
        a0, a1 = t, t + 0.05
        d.line(((mx + (tx - mx) * a0) * s, (my + (ty - my) * a0) * s, (mx + (tx - mx) * a1) * s, (my + (ty - my) * a1) * s), fill=(180, 34, 28), width=3)
    for k in range(8):
        a = k * math.pi / 4
        d.line((mx * s, my * s, (mx + math.cos(a) * 4) * s, (my + math.sin(a) * 4) * s), fill=(30, 28, 32), width=2)
    S.fx_overlay(im, s, "ink")
    # ink HUD: notebook style
    F = lambda sz: ImageFont.truetype(FONT_HAND, sz)
    ink, red = (30, 28, 34), (176, 34, 28)

    def box(b):
        x0, y0, x1, y1 = b
        for j in range(2):
            o = rng.uniform(-1.5, 1.5, 8)
            d.line([(x0 + o[0], y0 + o[1]), (x1 + o[2], y0 + o[3]), (x1 + o[4], y1 + o[5]), (x0 + o[6], y1 + o[7]), (x0 + o[0], y0 + o[1])], fill=ink, width=2)
        d.rectangle((x0 + 3, y0 + 3, x1 - 3, y1 - 3), fill=(240, 232, 214, 215))

    box((16, 16, 330, 84))
    d.text((30, 20), HUD["zone"], font=F(24), fill=ink)
    d.text((30, 54), HUD["extract"], font=F(17), fill=red)
    box((1096, 16, 1264, 156))
    d.rectangle((1184, 34, 1244, 74), outline=ink, width=2)
    d.line([(1114 + i * 5, 118 - i * 4) for i in range(14)], fill=ink, width=2)
    d.text((1160, 92), "▲", font=F(16), fill=ink)
    d.text((1208, 46), "✕", font=F(18), fill=red)
    d.text((1110, 52), "◎", font=F(18), fill=red)
    d.text((1108, 126), "剩余 " + HUD["timer"], font=F(18), fill=ink)
    box((16, 588, 400, 704))
    hp, hpm = HUD["hp"]
    d.text((30, 596), "生命", font=F(19), fill=ink)
    d.rectangle((84, 602, 380, 618), outline=ink, width=2)
    for x in range(86, 86 + 292 * hp // hpm, 5):
        d.line((x, 616, x + 6, 604), fill=red, width=2)
    d.text((30, 628), "体力", font=F(19), fill=ink)
    d.rectangle((84, 634, 380, 644), outline=ink, width=2)
    for x in range(86, 86 + int(292 * HUD["stamina"]), 5):
        d.line((x, 643, x + 4, 635), fill=ink, width=1)
    d.text((30, 662), f"饱食 {HUD['food']}　水分 {HUD['water']}", font=F(19), fill=ink)
    x = 414
    for s_ in HUD["status"]:
        w = 24 + 20 * len(s_)
        d.rounded_rectangle((x, 664, x + w, 700), radius=6, fill=(242, 234, 216), outline=red, width=3)
        d.text((x + 12, 668), s_, font=F(21), fill=red)
        x += w + 10
    box((900, 588, 1264, 704))
    d.text((916, 594), HUD["weapon"], font=F(21), fill=ink)
    a, am_ = HUD["ammo"]
    d.text((916, 620), f"{a}", font=F(46), fill=ink)
    d.text((982, 646), f"/ {am_}", font=F(20), fill=ink)
    d.text((1064, 630), HUD["mode"], font=F(20), fill=red)
    d.text((1064, 660), HUD["caliber"], font=F(17), fill=ink)
    cx, cy = (ENEMY[0] - 3) * SCALE, (ENEMY[1] - 5) * SCALE
    d.ellipse((cx - 16, cy - 16, cx + 16, cy + 16), outline=red, width=3)
    d.line((cx - 24, cy, cx + 24, cy), fill=red, width=2)
    d.line((cx, cy - 24, cx, cy + 24), fill=red, width=2)
    d.text((cx - 4, cy - 76), HUD["dmg"], font=F(32), fill=red)
    im.save(os.path.join(OUT, "D_ink_sketch.png"))


def sheet():
    items = [("A_hibit_pixel.png", "A  精致像素（Hi-bit，640×360 原生像素，抖动光照）"),
             ("B_vector_cel.png", "B  矢量赛璐珞（粗描边 + 两阶明暗 + 柔光/泛光）"),
             ("C_painterly.png", "C  厚涂手绘（笔触质感、画布纹理）"),
             ("D_ink_sketch.png", "D  墨线素描（纸张 + 排线阴影，红色单一强调色）")]
    cw, ch = 960, 540
    out = Image.new("RGB", (cw * 2 + 30, (ch + 50) * 2 + 20), (22, 22, 24))
    d = ImageDraw.Draw(out)
    f = ImageFont.truetype(FONT_SANS_BOLD, 24)
    for i, (fn, label) in enumerate(items):
        im = Image.open(os.path.join(OUT, fn)).resize((cw, ch), Image.LANCZOS)
        x = 10 + (i % 2) * (cw + 10)
        y = 10 + (i // 2) * (ch + 50)
        d.text((x + 4, y + 6), label, font=f, fill=(236, 232, 220))
        out.paste(im, (x, y + 42))
    out.save(os.path.join(OUT, "compare_4_styles.png"))


if __name__ == "__main__":
    which = sys.argv[1] if len(sys.argv) > 1 else "all"
    fns = dict(pixel=style_pixel, vector=style_vector, paint=style_paint, ink=style_ink, sheet=sheet)
    for name, fn in fns.items():
        if which in (name, "all"):
            t = time.time()
            fn()
            print(name, "done", round(time.time() - t, 1), "s")
