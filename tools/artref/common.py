"""Shared scene layout for the art-style reference images.

Every style renders the SAME original scene so they can be compared 1:1:
a scavenger in a gas mask at dusk in a pine clearing, firing at a raider inside
a ruined concrete outpost, a mutant hound charging, a campfire, and a green
extraction flare in the fog.  Logical canvas is 320x180 (scaled x4 -> 1280x720).
"""
import math
import os

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "art_refs")
os.makedirs(OUT, exist_ok=True)

W, H = 320, 180
SCALE = 4

FONT_DIR = r"C:\Windows\Fonts"
FONT_SANS = os.path.join(FONT_DIR, "msyh.ttc")
FONT_SANS_BOLD = os.path.join(FONT_DIR, "msyhbd.ttc")
FONT_BITMAP = os.path.join(FONT_DIR, "simsun.ttc")
FONT_HAND = os.path.join(FONT_DIR, "simkai.ttf")

# dirt path from lower-left into the outpost
PATH = [(-10, 172), (40, 152), (90, 132), (140, 112), (176, 96), (204, 80), (236, 64)]
# concrete pad of the ruined outpost
PAD = (176, 18, 306, 104)
# wall segments (x0, y0, x1, y1) - gaps are breaches
WALLS = [
    (176, 18, 232, 18),
    (250, 18, 306, 18),
    (306, 18, 306, 58),
    (306, 76, 306, 104),
    (176, 18, 176, 46),
]
RUBBLE = [(240, 22), (244, 26), (236, 25), (309, 66), (303, 70), (180, 52)]
TREES = [(28, 28, 15), (62, 14, 12), (14, 110, 14), (150, 12, 11), (252, 152, 15),
         (304, 132, 12), (98, 38, 10), (122, 160, 9)]
BUSHES = [(80, 70, 6), (40, 90, 5), (160, 150, 6), (230, 120, 5)]
CRATES = [(196, 56), (209, 56), (202, 45)]
BARRELS = [(282, 84), (292, 92)]
CAMPFIRE = (106, 126)
PLAYER = (134, 98)
ENEMY = (234, 72)
DOG = (198, 126)
EXTRACT = (30, 66)

AIM = math.atan2(ENEMY[1] - PLAYER[1], ENEMY[0] - PLAYER[0])
CONE_HALF = math.radians(42)
CONE_RANGE = 175.0
NEAR_R = 40.0


def visibility(xs, ys, soft=10.0):
    """0..1 visibility of world points (logical coords) from the player."""
    dx = xs - PLAYER[0]
    dy = ys - PLAYER[1]
    d = np.hypot(dx, dy)
    ang = np.arctan2(dy, dx) - AIM
    ang = (ang + np.pi) % (2 * np.pi) - np.pi
    cone = np.clip((CONE_HALF - np.abs(ang)) / math.radians(8), 0, 1)
    cone *= np.clip((CONE_RANGE - d) / 25.0, 0, 1)
    near = np.clip((NEAR_R - d) / soft, 0, 1)
    return np.maximum(cone, near)


def value_noise(w, h, cell, seed):
    from PIL import Image
    r = np.random.default_rng(seed)
    gw, gh = w // cell + 3, h // cell + 3
    small = (r.random((gh, gw)) * 255).astype(np.uint8)
    big = Image.fromarray(small).resize((gw * cell, gh * cell), Image.BICUBIC)
    return np.asarray(big, dtype=np.float32)[:h, :w] / 255.0


def path_distance(xs, ys, pts=PATH):
    best = np.full(xs.shape, 1e9, dtype=np.float32)
    for (x0, y0), (x1, y1) in zip(pts[:-1], pts[1:]):
        vx, vy = x1 - x0, y1 - y0
        L = vx * vx + vy * vy
        t = np.clip(((xs - x0) * vx + (ys - y0) * vy) / L, 0, 1)
        px, py = x0 + t * vx, y0 + t * vy
        best = np.minimum(best, np.hypot(xs - px, ys - py))
    return best


# HUD text (original)
HUD = {
    "zone": "第四林场 · 南哨站",
    "extract": "撤离点：信号烟  西北 212m",
    "timer": "23:41",
    "hp": (78, 100),
    "stamina": 0.64,
    "food": 62,
    "water": 45,
    "status": ["流血", "辐射 Ⅰ"],
    "weapon": "KR-7 突击步枪",
    "ammo": (24, 30),
    "caliber": "7.62×39 FMJ",
    "mode": "全自动",
    "dmg": "-34",
}
