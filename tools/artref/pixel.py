"""Style A: original pixel art (320x180 logical, nearest x4)."""
import math

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from common import *

rng = np.random.default_rng(7)
ys, xs = np.mgrid[0:H, 0:W].astype(np.float32)

BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], np.float32) / 16.0
bayer = np.tile(BAYER, (H // 4 + 1, W // 4 + 1))[:H, :W]

OUTLINE = (20, 24, 20)


def pal(*cols):
    return np.array(cols, np.float32)


# ---------------------------------------------------------------- ground
n1 = value_noise(W, H, 14, 1)
n2 = value_noise(W, H, 5, 2)
g = n1 * 0.65 + n2 * 0.35 + (bayer - 0.5) * 0.22
GRASS = pal((38, 50, 36), (47, 61, 42), (57, 72, 47), (68, 82, 52))
img = GRASS[np.clip((g * 4.6 - 0.9).astype(int), 0, 3)]

# grass blades speckle
blade = (rng.random((H, W)) > 0.965)
img[blade] = (80, 94, 58)

# dirt path
pd = path_distance(xs, ys) - n2 * 5
DIRT = pal((70, 60, 46), (84, 72, 54), (97, 84, 62))
dirt_mask = pd < 7
dv = np.clip((n1 * 3 + (bayer - 0.5) * 0.6 + 0.3).astype(int), 0, 2)
img[dirt_mask] = DIRT[dv][dirt_mask]
edge = (pd >= 7) & (pd < 8.5) & (bayer > 0.5)
img[edge] = (60, 62, 44)

# concrete pad
x0, y0, x1, y1 = PAD
padm = (xs >= x0) & (xs <= x1) & (ys >= y0) & (ys <= y1)
over = value_noise(W, H, 9, 5)
padm &= ~((over > 0.72) & ((xs < x0 + 10) | (ys > y1 - 10)))  # grass reclaiming edges
CONC = pal((84, 86, 84), (94, 96, 93), (104, 105, 101))
cv = np.clip((n2 * 2.6 + (bayer - 0.5) * 0.5).astype(int), 0, 2)
img[padm] = CONC[cv][padm]
seam = padm & ((((xs - x0) % 16) == 0) | (((ys - y0) % 16) == 0))
img[seam] = (74, 76, 74)
# cracks
for s in range(6):
    cx, cy = rng.integers(x0 + 6, x1 - 6), rng.integers(y0 + 6, y1 - 6)
    for _ in range(rng.integers(8, 16)):
        if x0 <= cx <= x1 and y0 <= cy <= y1:
            img[cy, cx] = (58, 60, 58)
        cx += rng.integers(-1, 2)
        cy += rng.integers(0, 2)
# oil stain
stain = padm & (np.hypot(xs - 262, (ys - 50) * 1.3) < 9 + n2 * 4)
img[stain] *= 0.72

canvas = Image.fromarray(img.astype(np.uint8), "RGB")
shade = Image.new("L", (W, H), 255)  # multiply layer for drop shadows
sd = ImageDraw.Draw(shade)
d = ImageDraw.Draw(canvas)


def shadow_ellipse(cx, cy, rx, ry, k=150):
    sd.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=k)


# ---------------------------------------------------------------- sprites
def blit(sprite, legend, ox, oy, flip=False):
    for j, row in enumerate(sprite):
        if flip:
            row = row[::-1]
        for i, ch in enumerate(row):
            if ch == ".":
                continue
            canvas.putpixel((ox + i, oy + j), legend[ch])


PLAYER_SPR = [
    "......OOOO........",
    ".....OmmmmO.......",
    "....OmMmmllO......",
    "....OmmmmmlO......",
    ".....OmmmmO.......",
    "...OOBOccccOO.....",
    "..OBBBOcccccCO....",
    "..OBbBOccccchgggggO",
    "..OBBBOcccCChOgOOO.",
    "...OBBOccccCCO.....",
    "....OOCccccCO......",
    ".....OppOppO.......",
    ".....OppOppO.......",
    ".....OddOddO.......",
    "......OO.OO........",
]
PLAYER_LEG = {
    "O": OUTLINE, "m": (112, 118, 110), "M": (140, 146, 136), "l": (150, 196, 180),
    "B": (92, 70, 46), "b": (120, 94, 60), "c": (80, 94, 62), "C": (62, 74, 50),
    "h": (52, 48, 44), "g": (36, 36, 40), "p": (60, 62, 54), "d": (38, 34, 30),
}
ENEMY_SPR = [
    "......OOOO........",
    ".....OkkkkO.......",
    "....OkksskkO......",
    "....OkkkkkkO......",
    ".....OkkkkO.......",
    "...OOjOrrrrOO.....",
    "..OjjjOrrrrrRO....",
    "..OjjjOrrrrrhgggggO",
    "..OjjjOrrrRRhOgOOO.",
    "...OjjOrrrrRRO.....",
    "....OORrrrrRO......",
    ".....OppOppO.......",
    ".....OppOppO.......",
    ".....OddOddO.......",
    "......OO.OO........",
]
ENEMY_LEG = dict(PLAYER_LEG)
ENEMY_LEG.update({"k": (30, 30, 32), "s": (176, 132, 108), "j": (70, 66, 60),
                  "r": (116, 56, 42), "R": (88, 40, 32)})
DOG_SPR = [
    "............OO....",
    "...OOOOOOOOOffO...",
    "..OfFfffffffffeOO.",
    ".OffFFfffFFfffftO.",
    "OfOfFFOOOOOFfOOO..",
    "..OfO......OfO....",
    "..OO........OO....",
]
DOG_LEG = {"O": OUTLINE, "f": (146, 104, 94), "F": (114, 78, 72), "e": (230, 70, 40),
           "t": (220, 210, 190)}


def blob(cx, cy, r, palette, seed, outline=OUTLINE, lumps=7):
    """Shaded canopy blob lit from top-left, hard pixel bands + dither."""
    r_ = np.random.default_rng(seed)
    bx0, by0 = int(cx - r - 4), int(cy - r - 4)
    size = int(2 * r + 9)
    ly, lx = np.mgrid[0:size, 0:size].astype(np.float32)
    lx += bx0
    ly += by0
    mask = np.hypot(lx - cx, ly - cy) < r * 0.75
    for k in range(lumps):
        a = 2 * math.pi * k / lumps + r_.random()
        rr = r * (0.45 + 0.2 * r_.random())
        ccx, ccy = cx + math.cos(a) * r * 0.55, cy + math.sin(a) * r * 0.55
        mask |= np.hypot(lx - ccx, ly - ccy) < rr
    light = np.hypot(lx - (cx - r * 0.45), ly - (cy - r * 0.5)) / (r * 1.8)
    light = 1 - light + (np.tile(BAYER, (size // 4 + 1,) * 2)[:size, :size] - 0.5) * 0.25
    band = np.clip((light * len(palette)).astype(int), 0, len(palette) - 1)
    border = mask & ~(np.roll(mask, 1, 0) & np.roll(mask, -1, 0) & np.roll(mask, 1, 1) & np.roll(mask, -1, 1))
    for j in range(size):
        for i in range(size):
            X, Y = bx0 + i, by0 + j
            if not (0 <= X < W and 0 <= Y < H) or not mask[j, i]:
                continue
            canvas.putpixel((X, Y), outline if border[j, i] else tuple(int(c) for c in palette[band[j, i]]))


TREE_PAL = [(26, 38, 30), (34, 50, 36), (44, 64, 42), (58, 80, 50), (74, 96, 58)]
BUSH_PAL = [(34, 46, 32), (48, 62, 40), (64, 80, 48)]


def crate(x, y):
    shadow_ellipse(x + 8, y + 11, 8, 3)
    d.rectangle((x, y, x + 12, y + 12), fill=OUTLINE)
    d.rectangle((x + 1, y + 1, x + 11, y + 8), fill=(146, 108, 64))
    d.rectangle((x + 1, y + 9, x + 11, y + 11), fill=(102, 74, 44))
    for k in (4, 8):
        d.line((x + 1, y + k, x + 11, y + k), fill=(118, 86, 50))
    d.line((x + 2, y + 2, x + 10, y + 7), fill=(170, 130, 80))
    d.point((x + 2, y + 1), fill=(186, 150, 98))


def barrel(x, y):
    shadow_ellipse(x + 5, y + 10, 6, 3)
    d.ellipse((x, y, x + 10, y + 7), fill=OUTLINE)
    d.rectangle((x, y + 3, x + 10, y + 10), fill=OUTLINE)
    d.rectangle((x + 1, y + 4, x + 9, y + 9), fill=(118, 58, 36))
    d.ellipse((x + 1, y + 1, x + 9, y + 6), fill=(140, 72, 44))
    d.ellipse((x + 3, y + 2, x + 7, y + 5), fill=(96, 48, 30))
    d.line((x + 1, y + 7, x + 9, y + 7), fill=(84, 42, 28))
    d.point((x + 2, y + 5), fill=(186, 110, 62))


def wall(x0, y0, x1, y1):
    if y0 == y1:  # horizontal: top face + front face
        shadow_ellipse((x0 + x1) / 2, y0 + 10, (x1 - x0) / 2 + 2, 3, 170)
        d.rectangle((x0 - 1, y0 - 4, x1 + 1, y0 + 6), fill=OUTLINE)
        d.rectangle((x0, y0 - 3, x1, y0), fill=(136, 134, 126))
        d.rectangle((x0, y0 + 1, x1, y0 + 5), fill=(84, 82, 78))
        for k in range(x0 + 3, x1, 7):
            d.line((k, y0 + 1, k, y0 + 5), fill=(72, 70, 66))
        # jagged broken ends
        for xe in (x0, x1):
            for k in range(-3, 6, 2):
                canvas.putpixel((xe + (1 if xe == x0 else -1), y0 + k), (110, 108, 102))
    else:  # vertical
        d.rectangle((x0 - 3, y0 - 4, x0 + 3, y1 + 6), fill=OUTLINE)
        d.rectangle((x0 - 2, y0 - 3, x0 + 2, y1), fill=(136, 134, 126))
        d.rectangle((x0 - 2, y1 + 1, x0 + 2, y1 + 5), fill=(84, 82, 78))
        d.line((x0 + 2, y0 - 3, x0 + 2, y1), fill=(112, 110, 104))
        sd.rectangle((x0 + 3, y0, x0 + 6, y1 + 4), fill=170)


# draw order by y
objs = []
for wseg in WALLS:
    objs.append((max(wseg[1], wseg[3]), "wall", wseg))
for c in CRATES:
    objs.append((c[1] + 12, "crate", c))
for b in BARRELS:
    objs.append((b[1] + 10, "barrel", b))
for t in TREES:
    objs.append((t[1] + t[2], "tree", t))
for b in BUSHES:
    objs.append((b[1] + b[2], "bush", b))
objs.append((CAMPFIRE[1], "fire", CAMPFIRE))
objs.append((PLAYER[1] + 7, "player", PLAYER))
objs.append((ENEMY[1] + 7, "enemy", ENEMY))
objs.append((DOG[1] + 3, "dog", DOG))
objs.append((EXTRACT[1], "flare", EXTRACT))
objs.sort(key=lambda o: o[0])

# rubble & blood decals first
for (rx, ry) in RUBBLE:
    for k in range(5):
        canvas.putpixel((rx + rng.integers(-3, 4), ry + rng.integers(-2, 3)), (118, 116, 110))
for k in range(16):
    canvas.putpixel((ENEMY[0] + 4 + rng.integers(-4, 9), ENEMY[1] + 6 + rng.integers(-2, 4)),
                    (110 + rng.integers(0, 30), 22, 20))
# shell casings near player
for k in range(4):
    canvas.putpixel((PLAYER[0] - 2 + rng.integers(0, 6), PLAYER[1] + 4 + rng.integers(0, 5)), (196, 160, 70))

for _, kind, p in objs:
    if kind == "wall":
        wall(*p)
    elif kind == "crate":
        crate(*p)
    elif kind == "barrel":
        barrel(*p)
    elif kind == "tree":
        x, y, r = p
        shadow_ellipse(x + 5, y + r * 0.6, r * 0.95, r * 0.5, 120)
        d.rectangle((x - 1, y + r - 4, x + 1, y + r + 1), fill=(56, 40, 30))
        blob(x, y, r, TREE_PAL, seed=x * 31 + y)
    elif kind == "bush":
        x, y, r = p
        shadow_ellipse(x + 2, y + r * 0.6, r, r * 0.45, 140)
        blob(x, y, r, BUSH_PAL, seed=x + y * 7, lumps=5)
    elif kind == "fire":
        x, y = p
        for k in range(8):
            a = k * math.pi / 4
            d.rectangle((x + math.cos(a) * 5 - 1, y + math.sin(a) * 3 - 1, x + math.cos(a) * 5 + 1, y + math.sin(a) * 3 + 1),
                        fill=(96, 94, 90), outline=OUTLINE)
        d.line((x - 3, y + 1, x + 3, y - 1), fill=(70, 46, 30), width=2)
        for (fx, fy, c) in [(0, -1, (230, 110, 40)), (-1, -2, (250, 160, 60)), (1, -3, (250, 200, 90)),
                            (0, -4, (255, 236, 150)), (-1, 0, (200, 70, 30)), (1, 0, (230, 120, 40))]:
            canvas.putpixel((x + fx, y + fy), c)
    elif kind == "player":
        x, y = p
        shadow_ellipse(x + 2, y + 7, 7, 3)
        blit(PLAYER_SPR, PLAYER_LEG, x - 9, y - 8)
    elif kind == "enemy":
        x, y = p
        shadow_ellipse(x + 2, y + 7, 7, 3)
        blit(ENEMY_SPR, ENEMY_LEG, x - 9, y - 8, flip=True)
    elif kind == "dog":
        x, y = p
        shadow_ellipse(x, y + 3, 8, 2)
        blit(DOG_SPR, DOG_LEG, x - 9, y - 4, flip=True)
    elif kind == "flare":
        x, y = p
        d.rectangle((x - 1, y - 2, x + 1, y + 1), fill=(40, 30, 30), outline=OUTLINE)
        canvas.putpixel((x, y - 3), (255, 250, 220))
        for k in range(14):  # smoke column drifting right
            sx = x + k * 1.3 + math.sin(k * 0.7) * 2
            sy = y - 5 - k * 2.4
            rr = 2 + k * 0.35
            col = (90 + k * 4, 170 - k * 3, 110 - k * 2)
            d.ellipse((sx - rr, sy - rr, sx + rr, sy + rr), fill=col)

# muzzle flash + tracer
mx, my = PLAYER[0] + 10, PLAYER[1] - 1
tx, ty = ENEMY[0] - 12, ENEMY[1] + 1
d.line((mx + 4, my, tx, ty), fill=(255, 226, 140))
d.line((mx + 4, my + 1, mx + 30, my - 6 + 1), fill=(200, 150, 70))
for (fx, fy, c) in [(1, 0, (255, 250, 210)), (2, 0, (255, 220, 120)), (3, -1, (255, 190, 80)),
                    (3, 1, (255, 190, 80)), (4, 0, (255, 160, 60))]:
    canvas.putpixel((mx + fx, my + fy), c)

# ---------------------------------------------------------------- lighting
img = np.asarray(canvas, np.float32) * (np.asarray(shade, np.float32)[..., None] / 255.0)
img *= np.array([0.86, 0.9, 1.0])  # dusk tint

vis = visibility(xs, ys, soft=10)
q = np.clip(vis * 2 + (bayer - 0.5) * 0.9, 0, 2).round() / 2.0  # 3 dithered levels
lum = img.mean(axis=2, keepdims=True)
dark = lum * 0.32 * np.array([0.8, 0.9, 1.2]) + np.array([6, 8, 14])
img = img * q[..., None] + dark * (1 - q[..., None])


def glow(cx, cy, rad, col, power=1.0):
    gl = np.clip(1 - np.hypot(xs - cx, ys - cy) / rad, 0, 1) ** 2 * power
    gl = np.floor(gl * 4 + bayer * 0.99) / 4  # banded pixel light
    return gl[..., None] * np.array(col, np.float32)


img += glow(*CAMPFIRE, 34, (120, 64, 20), 1.0)
img += glow(PLAYER[0] + 13, PLAYER[1] - 1, 16, (160, 120, 50), 1.0)
img += glow(EXTRACT[0], EXTRACT[1] - 10, 30, (30, 110, 50), 1.0)
img = np.clip(img, 0, 255).astype(np.uint8)

# ---------------------------------------------------------------- HUD (640x360 bitmap font, x2)
hud = Image.fromarray(img).resize((W * 2, H * 2), Image.NEAREST).convert("RGBA")
hd = ImageDraw.Draw(hud)
hd.fontmode = "1"
f12 = ImageFont.truetype(FONT_BITMAP, 12)
f16 = ImageFont.truetype(FONT_BITMAP, 16)
TXT = (214, 210, 190)
ACC = (210, 120, 50)


def panel(box):
    hd.rectangle(box, fill=(16, 18, 18, 200), outline=(70, 74, 66))


# top-left zone panel
panel((6, 6, 166, 46))
hd.text((12, 10), HUD["zone"], font=f12, fill=TXT)
hd.text((12, 28), HUD["extract"], font=f12, fill=(120, 210, 140))
# minimap
panel((548, 6, 634, 76))
hd.rectangle((552, 10, 630, 72), fill=(34, 40, 34))
hd.rectangle((590, 16, 622, 40), outline=(110, 110, 104))
hd.point([(560 + k * 3, 60 - k * 2) for k in range(12)], fill=(96, 84, 62))
hd.rectangle((582, 44, 584, 46), fill=(240, 240, 220))
hd.rectangle((608, 26, 610, 28), fill=(220, 60, 40))
hd.rectangle((556, 30, 558, 32), fill=(90, 220, 120))
hd.text((560, 60), HUD["timer"], font=f12, fill=TXT)
# bottom-left vitals
panel((6, 296, 196, 354))
hp, hpmax = HUD["hp"]
hd.text((12, 300), "生命", font=f12, fill=TXT)
hd.rectangle((44, 302, 44 + 140, 311), fill=(40, 20, 20))
hd.rectangle((44, 302, 44 + int(140 * hp / hpmax), 311), fill=(176, 44, 38))
hd.text((150, 300), f"{hp}", font=f12, fill=(255, 230, 220))
hd.text((12, 316), "体力", font=f12, fill=TXT)
hd.rectangle((44, 319, 184, 324), fill=(24, 36, 24))
hd.rectangle((44, 319, 44 + int(140 * HUD["stamina"]), 324), fill=(110, 170, 80))
hd.text((12, 334), f"饱食 {HUD['food']}  水分 {HUD['water']}", font=f12, fill=(180, 176, 150))
x = 200
for s in HUD["status"]:
    w = 8 + 12 * len(s)
    hd.rectangle((x, 336, x + w, 352), fill=(120, 30, 26) if "流血" in s else (90, 100, 30))
    hd.text((x + 4, 338), s, font=f12, fill=(255, 240, 220))
    x += w + 4
# bottom-right weapon
panel((452, 296, 634, 354))
hd.text((460, 300), HUD["weapon"], font=f12, fill=TXT)
a, amax = HUD["ammo"]
hd.text((460, 318), f"{a}", font=f16, fill=(255, 236, 180))
hd.text((484, 322), f"/ {amax}", font=f12, fill=(150, 146, 130))
hd.text((530, 322), HUD["mode"], font=f12, fill=ACC)
hd.text((460, 338), HUD["caliber"], font=f12, fill=(150, 146, 130))
# crosshair on enemy
cx, cy = ENEMY[0] * 2 - 4, ENEMY[1] * 2
for (ax, ay, bx, by) in [(-9, 0, -4, 0), (4, 0, 9, 0), (0, -9, 0, -4), (0, 4, 0, 9)]:
    hd.line((cx + ax, cy + ay, cx + bx, cy + by), fill=(240, 240, 220))
hd.text((ENEMY[0] * 2 - 4, ENEMY[1] * 2 - 36), HUD["dmg"], font=f16, fill=(255, 210, 90))

final = hud.convert("RGB").resize((W * SCALE, H * SCALE), Image.NEAREST)
final.save(os.path.join(OUT, "A_pixel.png"))
print("saved A_pixel.png")
