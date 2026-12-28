"""Generate all game sprites (style A hi-bit pixel) into assets/sprites/.

Uses the same cel-shaded part renderer as the art reference (tools/artref/scene2d).
Scale: s=2 px per logical unit -> matches the 640x360 game view.
Writes assets/sprites/meta.json with pivots / anchor points.

run: python -I tools/gen_sprites.py
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "artref"))
import scene2d as S  # noqa: E402
from common import value_noise  # noqa: E402

ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "assets", "sprites")
os.makedirs(OUT, exist_ok=True)
SC = 2
OUTLINE = (16, 18, 20)
META = {}


def ctx(shade=True, outline=1):
    return S.Ctx(SC, outline, OUTLINE, shade)


class Fixed(S.Layer):
    """Layer with an explicit logical canvas (0,0)-(wl,hl)."""

    def __init__(self, c, wl, hl):
        self.ctx = c
        self.s = c.s
        self.ox, self.oy = 0, 0
        self.w, self.h = int(wl * c.s), int(hl * c.s)
        self.rgb = np.zeros((self.h, self.w, 3), np.float32)
        self.a = np.zeros((self.h, self.w), np.float32)
        self.pid = np.zeros((self.h, self.w), np.int32)
        self.acc = np.zeros((self.h, self.w), np.float32)
        self.cast = (0, 0)
        self.cast_k = 0.45
        self.outline = True
        self.key = 0


def to_img(L):
    rgba = np.zeros((L.h, L.w, 4), np.uint8)
    rgba[..., :3] = np.clip(L.rgb, 0, 255).astype(np.uint8)
    rgba[..., 3] = (np.clip(L.a, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(rgba, "RGBA")


def strip(frames):
    w, h = frames[0].size
    out = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        out.paste(f, (i * w, 0))
    return out


def save(name, im, **meta):
    im.save(os.path.join(OUT, name + ".png"))
    META[name] = dict(size=list(im.size), **meta)


def shade(c, k):
    return tuple(min(255, v * k) for v in c)


# =================================================================== humans
BODY_W, BODY_H = 18, 26
OX, OY = 9, 21  # feet origin (logical)

PALS = {
    "player": dict(coat=(84, 98, 64), rig=(66, 76, 50), pants=(62, 64, 56), boots=(40, 36, 32), pack=(104, 80, 52),
                   head=(70, 80, 56), glove=(44, 42, 38), hat="mask"),
    "raider_a": dict(coat=(122, 58, 44), rig=(52, 50, 46), pants=(58, 66, 82), boots=(34, 30, 28), pack=None,
                     head=(32, 30, 32), glove=(30, 28, 28), hat="balaclava"),
    "raider_b": dict(coat=(92, 94, 96), rig=(60, 58, 52), pants=(48, 50, 54), boots=(30, 28, 26), pack=(70, 66, 58),
                     head=(84, 86, 88), glove=(36, 34, 32), hat="graymask"),
    "raider_c": dict(coat=(96, 88, 58), rig=(70, 60, 42), pants=(76, 70, 54), boots=(44, 36, 30), pack=None,
                     head=(176, 132, 104), glove=(50, 44, 38), hat="cap"),
    "trader": dict(coat=(70, 74, 82), rig=(88, 70, 50), pants=(56, 54, 50), boots=(40, 34, 30), pack=None,
                   head=(170, 128, 100), glove=(70, 56, 44), hat="hood"),
    "raider_elite": dict(coat=(44, 44, 48), rig=(30, 32, 34), pants=(40, 40, 44), boots=(26, 24, 24), pack=(60, 56, 50),
                         head=(160, 118, 92), glove=(28, 28, 30), hat="helmet"),
    "scientist": dict(coat=(184, 186, 178), rig=(120, 130, 136), pants=(60, 62, 70), boots=(36, 34, 32), pack=None,
                      head=(176, 134, 108), glove=(150, 160, 150), hat="glasses"),
    "deserter": dict(coat=(146, 152, 148), rig=(58, 64, 70), pants=(66, 70, 78), boots=(30, 30, 30), pack=(84, 90, 86),
                     head=(88, 96, 92), glove=(38, 40, 42), hat="mask"),
    "guard": dict(coat=(66, 74, 60), rig=(48, 52, 44), pants=(52, 56, 50), boots=(34, 30, 28), pack=(80, 76, 60),
                  head=(160, 120, 96), glove=(40, 38, 34), hat="helmet"),
    "raider_sniper": dict(coat=(84, 90, 62), rig=(58, 62, 44), pants=(64, 66, 50), boots=(34, 30, 26), pack=None,
                          head=(72, 78, 54), glove=(40, 40, 34), hat="hood"),
    # the garrison of the institute, and the two captains of the story
    "tower_guard": dict(coat=(98, 112, 130), rig=(50, 56, 64), pants=(76, 86, 100), boots=(30, 32, 36), pack=(72, 80, 90),
                        head=(84, 92, 98), glove=(36, 40, 44), hat="winter"),
    "tower_officer": dict(coat=(50, 58, 78), rig=(104, 82, 48), pants=(44, 50, 62), boots=(26, 26, 30), pack=None,
                          head=(168, 128, 106), glove=(30, 32, 38), hat="officer", long=True),
    "tower_sniper": dict(coat=(184, 192, 200), rig=(122, 130, 136), pants=(166, 174, 184), boots=(70, 74, 80), pack=None,
                         head=(192, 200, 208), glove=(96, 102, 108), hat="snowhood"),
    "boss_badger": dict(coat=(86, 90, 94), rig=(66, 46, 36), pants=(56, 58, 62), boots=(30, 28, 28), pack=(78, 72, 62),
                        head=(166, 126, 104), glove=(34, 32, 32), hat="badger", long=True),
    "boss_crow": dict(coat=(202, 203, 196), rig=(58, 58, 66), pants=(52, 54, 62), boots=(26, 26, 30), pack=(92, 96, 100),
                      head=(206, 207, 200), glove=(32, 32, 36), hat="crow", long=True),
}


def body(kind, legs=(0.0, 0.0), bob=0.0):
    pal = PALS[kind]
    L = Fixed(ctx(), BODY_W, BODY_H)
    x, y = OX, OY
    X = lambda dx: x + dx
    yb = y + bob
    lf, lb = legs
    if pal["pack"]:
        L.part("ellipse", (X(-8.2), yb - 10.8, X(-2.0), yb - 7.6), (84, 92, 98))
        L.part("rrect", (X(-7.6), yb - 9.2, X(-2.4), yb - 0.8, 1.3), pal["pack"])
        L.part("rrect", (X(-7.0), yb - 5.4, X(-3.4), yb - 1.6, 0.8), shade(pal["pack"], 0.82))
    else:
        L.part("rrect", (X(-6.6), yb - 6.0, X(-3.2), yb - 0.6, 1.0), (66, 62, 56))
    # legs (back leg darker)
    L.part("rrect", (X(-2.9 + lb), y - 2.2, X(-0.5 + lb), y + 4.6 - abs(min(lb, 0)) * 0.3, 1.0), shade(pal["pants"], 0.8))
    L.part("ellipse", (X(-3.3 + lb), y + 3.6, X(-0.2 + lb), y + 6.0), pal["boots"], sh=0.35)
    L.part("rrect", (X(0.5 + lf), y - 2.6, X(3.0 + lf), y + 4.2 - abs(min(lf, 0)) * 0.3, 1.0), pal["pants"])
    L.part("ellipse", (X(0.2 + lf), y + 3.2, X(3.6 + lf), y + 5.6), pal["boots"], sh=0.35)
    if pal.get("long"):     # coat tails over the legs
        L.part("poly", [(X(-4.3), yb - 1.4), (X(4.3), yb - 1.4), (X(4.5 + lf * 0.4), yb + 3.6), (X(0.6), yb + 2.7), (X(-4.6 + lb * 0.4), yb + 3.8)], shade(pal["coat"], 0.9), sh=0.3)
    # torso
    L.part("rrect", (X(-4.4), yb - 9.4, X(4.4), yb + 0.6, 2.6), pal["coat"], sh=0.22)
    L.part("rect", (X(-4.2), yb - 1.6, X(4.2), yb - 0.6), (44, 38, 32), shade=False)
    L.part("rrect", (X(-2.6), yb - 7.6, X(3.0), yb - 2.6, 0.8), pal["rig"], sh=0.25)
    for k in range(3):
        L.part("rrect", (X(-2.2 + k * 1.75), yb - 4.6, X(-0.9 + k * 1.75), yb - 2.4, 0.4), shade(pal["rig"], 0.85), sh=0.3)
    # head
    hy = yb - 12.4
    hat = pal["hat"]
    if hat == "mask":
        L.part("circle", (X(0.0), hy, 3.9), pal["head"], sh=0.25)
        L.part("ellipse", (X(-0.4), hy - 1.4, X(3.9), hy + 3.0), (118, 124, 118), sh=0.28)
        L.part("circle", (X(1.2), hy + 0.1, 0.85), (40, 70, 72), shade=False)
        L.part("circle", (X(3.0), hy + 0.3, 0.8), (40, 70, 72), shade=False)
        L.part("circle", (X(1.0), hy - 0.2, 0.3), (190, 230, 220), shade=False)
        L.part("circle", (X(3.6), hy + 2.5, 1.35), (70, 76, 58), sh=0.35)
        L.part("circle", (X(3.6), hy + 2.5, 0.6), (40, 42, 36), shade=False)
    elif hat == "graymask":
        L.part("circle", (X(0.0), hy, 3.9), pal["head"], sh=0.25)
        L.part("ellipse", (X(-0.2), hy - 1.2, X(3.9), hy + 2.8), (64, 66, 64), sh=0.28)
        L.part("circle", (X(1.3), hy + 0.1, 0.85), (150, 40, 30), shade=False, accent=1.0)
        L.part("circle", (X(3.0), hy + 0.3, 0.8), (150, 40, 30), shade=False, accent=1.0)
        L.part("circle", (X(3.4), hy + 2.5, 1.2), (44, 46, 44), sh=0.35)
    elif hat == "balaclava":
        L.part("circle", (X(0.0), hy, 3.8), pal["head"], sh=0.25)
        L.part("rrect", (X(0.2), hy - 1.0, X(3.6), hy + 1.0, 0.6), (172, 130, 104), sh=0.3)
        L.part("circle", (X(1.4), hy, 0.42), (30, 20, 18), shade=False)
        L.part("circle", (X(2.9), hy + 0.1, 0.42), (30, 20, 18), shade=False)
        L.part("rrect", (X(-3.4), hy - 3.8, X(3.0), hy - 1.6, 1.0), (60, 64, 52), sh=0.3)
    elif hat == "cap":
        L.part("circle", (X(0.0), hy, 3.7), pal["head"], sh=0.25)
        L.part("ellipse", (X(-1.0), hy + 0.6, X(3.6), hy + 3.4), (70, 52, 38), sh=0.3)  # beard
        L.part("circle", (X(1.6), hy - 0.4, 0.42), (30, 20, 18), shade=False)
        L.part("circle", (X(3.0), hy - 0.3, 0.42), (30, 20, 18), shade=False)
        L.part("ellipse", (X(-3.8), hy - 4.2, X(3.2), hy - 0.6), (78, 70, 46), sh=0.3)
        L.part("ellipse", (X(1.0), hy - 2.2, X(5.2), hy - 0.8), shade((78, 70, 46), 0.8), shade=False)
    elif hat == "glasses":
        L.part("circle", (X(0.0), hy, 3.7), pal["head"], sh=0.25)
        L.part("ellipse", (X(-3.9), hy - 3.9, X(2.6), hy + 0.4), (90, 90, 92), sh=0.3)  # grey hair
        L.part("rect", (X(0.6), hy - 0.4, X(3.8), hy + 0.5), (30, 30, 34), shade=False)
        L.part("circle", (X(1.4), hy + 0.1, 0.7), (150, 200, 210), shade=False)
        L.part("circle", (X(3.0), hy + 0.1, 0.7), (150, 200, 210), shade=False)
    elif hat == "helmet":
        L.part("circle", (X(0.0), hy, 3.7), pal["head"], sh=0.25)
        L.part("ellipse", (X(-4.2), hy - 4.4, X(3.8), hy + 0.6), (72, 80, 62), sh=0.3)
        L.part("rect", (X(0.8), hy + 0.2, X(3.6), hy + 1.0), (30, 30, 30), shade=False)
    elif hat == "hood":
        L.part("circle", (X(0.0), hy, 4.0), pal["coat"], sh=0.25)
        L.part("ellipse", (X(0.0), hy - 1.6, X(3.6), hy + 2.4), pal["head"], sh=0.3)
        L.part("circle", (X(1.6), hy - 0.2, 0.42), (30, 20, 18), shade=False)
        L.part("circle", (X(3.0), hy - 0.1, 0.42), (30, 20, 18), shade=False)
        L.part("ellipse", (X(0.6), hy + 0.8, X(3.6), hy + 2.8), (200, 196, 186), sh=0.3)  # grey beard
    elif hat == "winter":    # gas mask under a helmet with a white cover
        L.part("circle", (X(0.0), hy, 3.9), pal["head"], sh=0.25)
        L.part("ellipse", (X(-0.4), hy - 1.0, X(3.9), hy + 3.2), (52, 58, 62), sh=0.28)
        L.part("circle", (X(1.3), hy + 0.5, 0.85), (236, 156, 60), shade=False)
        L.part("circle", (X(3.1), hy + 0.7, 0.8), (236, 156, 60), shade=False)
        L.part("circle", (X(3.6), hy + 2.8, 1.25), (40, 44, 46), sh=0.35)
        L.part("ellipse", (X(-4.4), hy - 4.6, X(4.0), hy + 0.3), (204, 211, 218), sh=0.3)
        L.part("rect", (X(-1.4), hy - 2.6, X(0.6), hy - 1.8), (150, 46, 40), shade=False)
    elif hat == "officer":
        L.part("circle", (X(0.0), hy, 3.7), pal["head"], sh=0.25)
        L.part("ellipse", (X(-3.8), hy + 1.2, X(3.2), hy + 4.4), (134, 44, 40), sh=0.3)    # red scarf
        L.part("circle", (X(1.6), hy - 0.1, 0.42), (30, 20, 18), shade=False)
        L.part("circle", (X(3.0), hy, 0.42), (30, 20, 18), shade=False)
        L.part("ellipse", (X(-4.4), hy - 4.8, X(4.2), hy - 1.4), (46, 54, 72), sh=0.3)
        L.part("rect", (X(-3.6), hy - 2.2, X(3.2), hy - 1.4), (190, 160, 84), shade=False)
        L.part("ellipse", (X(1.0), hy - 1.9, X(5.0), hy - 0.7), (24, 24, 28), shade=False)
    elif hat == "snowhood":
        L.part("circle", (X(0.0), hy, 4.1), pal["coat"], sh=0.25)
        L.part("ellipse", (X(-0.2), hy - 1.8, X(3.8), hy + 2.8), (74, 80, 86), sh=0.3)
        L.part("rrect", (X(0.4), hy - 1.0, X(4.0), hy + 0.8, 0.7), (40, 52, 64), shade=False)
        L.part("line", [(X(1.2), hy - 0.4), (X(2.6), hy - 0.4)], (150, 200, 220), width=0.5, shade=False)
    elif hat == "badger":    # grey hair with the white stripe, a patch over one eye, short beard
        L.part("circle", (X(0.0), hy, 3.7), pal["head"], sh=0.25)
        L.part("ellipse", (X(-0.8), hy + 0.9, X(3.6), hy + 3.7), (120, 118, 114), sh=0.3)
        L.part("ellipse", (X(-4.1), hy - 4.3, X(2.8), hy + 0.5), (54, 54, 58), sh=0.3)
        L.part("poly", [(X(-3.4), hy - 1.4), (X(0.4), hy - 4.2), (X(2.2), hy - 3.4), (X(-2.8), hy - 0.1)], (214, 214, 208), shade=False)
        L.part("circle", (X(1.5), hy - 0.1, 0.75), (20, 20, 22), shade=False)
        L.part("line", [(X(-1.6), hy - 1.3), (X(3.5), hy - 0.4)], (20, 20, 22), width=0.4, shade=False)
        L.part("circle", (X(3.1), hy, 0.42), (30, 20, 18), shade=False)
    elif hat == "crow":      # white hood, black beaked respirator
        L.part("circle", (X(-0.2), hy, 4.2), pal["head"], sh=0.25)
        L.part("ellipse", (X(-0.6), hy - 1.8, X(3.8), hy + 3.0), (38, 38, 44), sh=0.28)
        L.part("poly", [(X(2.4), hy + 0.1), (X(7.6), hy + 3.0), (X(2.0), hy + 2.9)], (30, 30, 34), sh=0.3)
        L.part("circle", (X(1.5), hy + 0.1, 0.95), (176, 224, 232), shade=False)
        L.part("circle", (X(1.7), hy - 0.1, 0.35), (255, 255, 255), shade=False)
    L.finish()
    return to_img(L)


def gen_humans():
    for kind in PALS:
        frames = []
        for i in range(2):  # idle
            frames.append(body(kind, (0, 0), bob=0.5 * i))
        for i in range(6):  # walk
            ph = i / 6 * 2 * math.pi
            frames.append(body(kind, (math.sin(ph) * 1.6, -math.sin(ph) * 1.6), bob=-abs(math.sin(ph)) * 0.5))
        im = strip(frames)
        s = SC
        save("body_" + kind, im, frames=len(frames), frame_w=BODY_W * s, frame_h=BODY_H * s,
             origin=[OX * s, OY * s], gun_pivot=[1.0 * s, -5.0 * s],
             shoulder_front=[2.0 * s, -7.0 * s], shoulder_back=[-2.0 * s, -7.2 * s],
             anims={"idle": [0, 1], "walk": [2, 3, 4, 5, 6, 7]})


# =================================================================== weapons
WEAPONS = {
    # segments: (t0, t1, thickness, color, offset_n)
    "pm9": dict(anc=dict(muzzle=(3.9, 0.0), mag=(0.2, 0.75)), segs=[(-0.4, 3.4, 1.5, "metal", 0.0), (3.4, 3.9, 0.7, "dark", 0.0)], mag=None,
                hands=(0.0, 0.5), muzzle=3.9, extra=[]),
    "vsk": dict(anc=dict(optic=(1.8, -0.9), muzzle=(7.4, 0.0), grip=(4.2, 0.6), mag=(1.8, 0.7), stock=(-0.8, 0.0)), segs=[(-3.6, -0.8, 0.7, "metal", 0.2), (-0.8, 4.6, 1.8, "metal", 0.0), (4.6, 6.8, 1.2, "dark", 0.0), (6.8, 7.4, 0.8, "dark", 0)],
                mag=(1.8, 2.9, 3.8, 0.0), hands=(0.3, 5.2), muzzle=7.4, extra=[]),
    "kr7": dict(anc=dict(optic=(1.4, -0.9), muzzle=(12.6, 0.0), grip=(6.6, 0.85), mag=(2.3, 0.7), stock=(-0.8, 0.0)), segs=[(-4.6, -0.8, 1.9, "wood", 0.0), (-0.8, 4.4, 1.8, "metal", 0.0), (4.4, 8.4, 1.7, "wood", 0.0),
                      (8.4, 12.2, 0.75, "dark", 0.0), (11.6, 12.6, 1.1, "dark", 0.0)],
                mag=(2.3, 3.8, 3.0, 0.7), hands=(0.6, 6.2), muzzle=12.6, extra=[]),
    "toz12": dict(anc=dict(optic=(0.8, -0.95), muzzle=(12.1, -0.3), mag=(9.4, 0.55)), segs=[(-4.6, -0.6, 2.0, "wood", 0.0), (-0.6, 2.6, 1.9, "metal", 0.0), (2.6, 12.0, 0.95, "dark", -0.3),
                        (3.0, 9.4, 0.8, "dark", 0.55), (5.0, 8.2, 1.6, "wood", 0.45)],
                  mag=None, hands=(0.4, 6.6), muzzle=12.1, extra=[]),
    "mr3": dict(anc=dict(muzzle=(15.2, 0.0), mag=(1.6, 0.7)), segs=[(-5.0, 0.0, 2.0, "wood", 0.0), (0.0, 4.0, 1.6, "metal", 0.0), (4.0, 10.0, 1.6, "wood", 0.0),
                      (10.0, 15.0, 0.7, "dark", 0.0), (0.6, 4.2, 1.2, "scope", -1.4)],
                mag=(1.6, 2.6, 1.4, 0.6), hands=(0.6, 7.0), muzzle=15.2, extra=["bolt"]),
    # --- second batch: heavy revolver, early SMG, sawn-off, 5.45 carbine, marksman rifle, silent rifle, LMG
    "rv44": dict(anc=dict(mag=(0.9, 0.1)), segs=[(1.6, 5.3, 1.0, "steel", -0.4), (1.6, 4.5, 0.6, "metal", 0.35), (-0.9, 1.6, 1.3, "steel", -0.15)],
                 mag=None, hands=(-0.1, 0.4), muzzle=5.3, extra=["cylinder"], grip=(96, 58, 36)),
    "bk41": dict(anc=dict(muzzle=(8.6, 0.0), mag=(1.9, 0.7)), segs=[(-4.9, -0.6, 1.8, "wood", 0.15), (-0.6, 4.2, 1.6, "metal", 0.0), (4.2, 8.0, 1.35, "dark", 0.0),
                      (7.9, 8.6, 0.8, "dark", 0.0)], mag=(1.9, 3.0, 4.2, 0.5), hands=(0.4, 3.9), muzzle=8.6, extra=["vents"]),
    "db12": dict(anc=dict(muzzle=(6.8, -0.1)), segs=[(-2.6, -0.4, 1.7, "wood", 0.35), (-0.4, 1.8, 1.9, "steel", 0.0), (1.8, 6.8, 0.85, "dark", -0.5), (1.8, 6.8, 0.85, "dark", 0.35),
                      (2.1, 4.6, 0.9, "wood", 1.0)], mag=None, hands=(-0.4, 3.4), muzzle=6.8, extra=["hammers"], grip=None),
    "kr5": dict(anc=dict(optic=(1.4, -0.85), muzzle=(9.7, 0.0), grip=(5.4, 0.75), mag=(2.0, 0.7), stock=(-0.8, 0.0)),
                segs=[(-4.4, -0.8, 0.6, "metal", -0.45), (-4.4, -0.8, 0.5, "metal", 0.65), (-4.7, -4.1, 2.2, "dark", 0.1), (-0.8, 4.0, 1.7, "metal", 0.0), (4.0, 6.8, 1.5, "poly", 0.0),
                      (6.8, 8.8, 0.7, "dark", 0.0), (8.6, 9.7, 1.2, "dark", 0.0)],
                mag=(2.0, 3.3, 3.2, 0.9), mag_col=(158, 88, 46), hands=(0.5, 5.2), muzzle=9.7, extra=[]),
    "dr10": dict(anc=dict(optic=(1.4, -0.8), muzzle=(14.4, 0.0), grip=(7.0, 0.7), mag=(2.2, 0.7)),
                 segs=[(-5.4, -0.6, 1.9, "wood", 0.2), (-4.4, -2.0, 0.8, "wood", -0.72), (-0.6, 4.0, 1.5, "metal", 0.0), (4.0, 8.2, 1.45, "wood", 0.0), (8.2, 13.6, 0.65, "dark", 0.0),
                       (13.4, 14.4, 0.95, "dark", 0.0)],
                 mag=(2.2, 3.5, 2.3, 0.3), hands=(0.5, 6.6), muzzle=14.4, extra=["thumbhole"]),
    # bullpup, the barrel sits inside a fat suppressor
    "vk9": dict(anc=dict(optic=(0.9, -1.1), grip=(3.6, 0.7), mag=(-3.0, 1.0)), segs=[(-5.0, 2.2, 2.2, "poly", 0.0), (-5.3, -4.7, 2.4, "dark", 0.1), (2.2, 4.6, 1.5, "metal", 0.0),
                      (4.4, 11.2, 1.5, "scope", 0.0)], mag=(-3.0, -1.7, 3.4, 0.4), hands=(0.6, 3.6), muzzle=11.2, extra=["rings"]),
    "rl75": dict(anc=dict(optic=(1.8, -1.0), muzzle=(15.0, 0.0), grip=(8.6, 0.5)), segs=[(-5.4, -0.8, 2.1, "wood", 0.15), (-0.8, 5.2, 2.0, "metal", 0.0), (5.2, 8.4, 1.7, "wood", 0.0),
                      (8.4, 14.2, 0.95, "dark", 0.0), (14.0, 15.0, 1.4, "dark", 0.0)], mag=None, hands=(0.6, 6.6), muzzle=15.0, extra=["drum", "gastube"], hl=12),
}
COLS = {"metal": (54, 56, 60), "dark": (40, 40, 44), "wood": (112, 74, 44), "scope": (34, 36, 40), "steel": (96, 100, 106), "poly": (58, 62, 54)}


def _gun_extras(L, at, w):
    """Details of the second batch, drawn the same way on the held gun and on the icon."""
    ex = w["extra"]
    if "cylinder" in ex:
        L.part("rrect", (*at(0.0, -1.05), *at(1.75, 0.95), 0.35), (74, 78, 84), sh=0.35)
        for o in (-0.5, 0.15):
            L.part("line", [at(0.35, o), at(1.4, o)], (40, 42, 46), width=0.3, shade=False)
        L.part("poly", [at(-1.3, -1.0), at(-0.7, -0.7), at(-0.8, -0.2)], (60, 62, 66), shade=False)    # hammer
        L.part("rect", (*at(4.6, -1.25), *at(5.1, -0.85)), (40, 42, 46), shade=False)    # front sight
    if "vents" in ex:
        for k in range(4):
            L.part("circle", (*at(4.9 + k * 0.85, -0.05), 0.26), (16, 17, 19), shade=False)
    if "hammers" in ex:
        L.part("poly", [at(-0.9, -1.25), at(-0.2, -1.1), at(-0.3, -0.6)], (60, 62, 66), shade=False)
        L.part("line", [at(1.8, -0.08), at(6.8, -0.08)], (22, 22, 24), width=0.25, shade=False)
    if "thumbhole" in ex:
        L.part("ellipse", (*at(-2.4, 0.0), *at(-1.1, 0.9)), (18, 16, 14), shade=False)
    if "rings" in ex:
        for t in (5.2, 10.5):
            L.part("line", [at(t, -0.72), at(t, 0.72)], (66, 68, 74), width=0.4, shade=False)
        L.part("rect", (*at(-0.6, -1.5), *at(2.4, -1.05)), (34, 36, 38), shade=False)    # top rail
    if "gastube" in ex:
        L.part("line", [at(8.2, -0.85), at(12.6, -0.85)], (58, 60, 64), width=0.4, shade=False)
        L.part("poly", [at(13.2, -1.3), at(13.8, -1.3), at(14.0, -0.4), at(13.0, -0.4)], (40, 40, 44), shade=False)
    if "drum" in ex:
        L.part("circle", (*at(2.9, 2.75), 2.35), (62, 64, 58), sh=0.35)
        L.part("circle", (*at(2.9, 2.75), 1.2), (46, 48, 44), shade=False)
        L.part("rect", (*at(2.0, 0.6), *at(3.8, 1.2)), (40, 40, 44), shade=False)


def gen_weapons():
    for name, w in WEAPONS.items():
        t_min = min(s[0] for s in w["segs"]) - 1.5
        t_max = max(s[1] for s in w["segs"]) + 1.5
        hl = w.get("hl", 10)
        wl = t_max - t_min
        L = Fixed(ctx(), wl, hl)
        px, py = -t_min, hl / 2
        at = lambda t, o=0.0: (px + t, py + o)
        for (t0, t1, th, ck, off) in w["segs"]:
            L.part("poly", S.quad(at(t0, off), at(t1, off), th), COLS[ck], sh=0.35, shade=th > 1.0)
        if w["mag"]:
            a0, a1, ln, sk = w["mag"]
            L.part("poly", [at(a0, 0.7), at(a1, 0.7), at(a1 + sk, ln), at(a0 + sk, ln + 0.2)], w.get("mag_col", shade(COLS["metal"], 0.85)), sh=0.3)
        _gun_extras(L, at, w)
        if "bolt" in w["extra"]:
            L.part("line", [at(3.0, 0.4), at(3.4, 1.8)], (70, 72, 76), width=0.5, shade=False)
            L.part("circle", (*at(3.4, 1.9), 0.5), (70, 72, 76), shade=False)
        if name == "mr3":
            L.part("circle", (*at(4.2, -1.4), 0.55), (120, 170, 190), shade=False)
        # gloves
        hr, hf = w["hands"]
        L.part("circle", (*at(hf, 0.25), 1.1), (44, 42, 38), sh=0.4)
        L.part("circle", (*at(hr, 0.6), 1.05), (44, 42, 38), sh=0.4)
        L.finish()
        im = to_img(L)
        s = SC
        extra_meta = {"anc_" + k: [v[0] * s, v[1] * s] for k, v in w["anc"].items()}
        save("gun_" + name, im, pivot=[px * s, py * s], hand_back=[hr * s, 0.6 * s], hand_front=[hf * s, 0.25 * s],
             muzzle=[w["muzzle"] * s, 0], **extra_meta)


# =================================================================== hound
def hound(legs, head=0.0, jaw=0.0, bob=0.0):
    L = Fixed(ctx(), 28, 16)
    x, y = 12, 13
    X = lambda dx: x + dx
    skin, dark, bone = (150, 104, 94), (112, 70, 66), (214, 200, 176)
    fl, fb, nl, nb = legs  # far-front, far-back, near-front, near-back angles
    yb = y + bob

    def leg(hx, hy, ang, col, w):
        kx, ky = hx + math.sin(ang) * 2.4, hy + math.cos(ang) * 2.0
        fx, fy = kx + math.sin(ang * 0.6) * 1.6, y + 0.4
        L.part("line", [(hx, hy), (kx, ky), (fx, fy)], col, width=w)

    L.part("line", [(X(-7.5), yb - 4.2), (X(-10.5), yb - 6.5 + bob), (X(-12.0), yb - 5.2)], dark, width=1.0, shade=False)
    leg(X(1.5), yb - 2.8, fl, dark, 1.2)
    leg(X(-5.6), yb - 2.8, fb, dark, 1.2)
    L.part("ellipse", (X(-8.2), yb - 7.6, X(3.8), yb - 1.4), skin, sh=0.32)
    for k in range(3):
        L.part("line", [(X(-3.6 + k * 1.6), yb - 5.6), (X(-3.0 + k * 1.6), yb - 3.0)], dark, width=0.4, shade=False)
    L.part("ellipse", (X(-6.6), yb - 6.4, X(-4.6), yb - 5.0), (128, 44, 40), shade=False)
    for k in range(4):
        L.part("poly", [(X(-6.5 + k * 2.4), yb - 7.2), (X(-5.6 + k * 2.4), yb - 9.4), (X(-4.6 + k * 2.4), yb - 7.0)], bone, sh=0.3)
    leg(X(2.6), yb - 2.6, nl, skin, 1.4)
    leg(X(-6.2), yb - 2.6, nb, skin, 1.4)
    hx = head
    L.part("ellipse", (X(2.6 + hx), yb - 9.2, X(9.4 + hx), yb - 3.8), skin, sh=0.3)
    L.part("poly", [(X(6.0 + hx), yb - 5.0), (X(11.6 + hx), yb - 4.4 + jaw * 0.6), (X(10.6 + hx), yb - 2.0 + jaw), (X(6.4 + hx), yb - 3.4)], dark, sh=0.3)
    for k in range(4):
        L.part("poly", [(X(7.0 + k + hx), yb - 4.9), (X(7.4 + k + hx), yb - 3.9), (X(7.8 + k + hx), yb - 4.8)], (236, 228, 206), shade=False)
    L.part("circle", (X(7.4 + hx), yb - 7.4, 0.8), (240, 60, 36), shade=False)
    L.part("circle", (X(7.2 + hx), yb - 7.6, 0.25), (255, 220, 180), shade=False)
    L.finish()
    return to_img(L)


def gen_hound():
    frames = []
    for i in range(2):  # idle
        frames.append(hound((0.1, -0.1, -0.1, 0.1), bob=0.5 * i))
    for i in range(4):  # run (gallop)
        ph = i / 4 * 2 * math.pi
        a = math.sin(ph) * 0.9
        frames.append(hound((a, -a, a * 0.8 + 0.2, -a * 0.8 - 0.2), bob=-abs(math.cos(ph)) * 0.6))
    for i in range(2):  # bite
        frames.append(hound((0.5, -0.4, 0.6, -0.5), head=1.0 + i, jaw=1.2 + i * 0.8))
    s = SC
    save("hound", strip(frames), frames=len(frames), frame_w=28 * s, frame_h=16 * s, origin=[12 * s, 13 * s],
         anims={"idle": [0, 1], "run": [2, 3, 4, 5], "bite": [6, 7]})


# =================================================================== what became of the townspeople
MUTS = {
    "mutant_0": dict(skin=(140, 150, 128), coat=(94, 78, 108), pants=(62, 64, 76), boots=(40, 36, 36), hat="cap"),      # parka, wool cap
    "mutant_1": dict(skin=(152, 146, 122), coat=(186, 98, 40), pants=(54, 60, 68), boots=(44, 38, 32), hat="helmet"),   # road worker
    "mutant_2": dict(skin=(148, 158, 146), coat=(170, 186, 188), pants=None, boots=None, hat="hair"),                   # clinic gown
}
CLAW = (226, 216, 190)


def _limb(L, x0, y0, a1, l1, a2, l2, col, width, claws=0.0, n=3):
    """Arm: angles from straight down, positive forward, > pi/2 above the shoulder."""
    ex, ey = x0 + math.sin(a1) * l1, y0 + math.cos(a1) * l1
    hx, hy = ex + math.sin(a2) * l2, ey + math.cos(a2) * l2
    if claws:
        for k in range(n):
            b = a2 + (k - (n - 1) / 2) * 0.42
            L.part("line", [(hx, hy), (hx + math.sin(b) * claws, hy + math.cos(b) * claws)], CLAW, width=0.6, shade=False)
    L.part("line", [(x0, y0), (ex, ey), (hx, hy)], col, width=width)
    return hx, hy


def mutant(kind, legs=(0.0, 0.0), bob=0.0, arm=(0.3, 0.6), arm2=None, lean=0.0, jaw=0.4):
    p = MUTS[kind]
    L = Fixed(ctx(), 33, 30)
    x, y = 12, 25
    X = lambda dx: x + dx
    yb = y + bob
    lf, lb = legs
    skin, coat = p["skin"], p["coat"]
    dark = shade(skin, 0.72)
    a2 = arm2 or (arm[0] * 0.8 - 0.1, arm[1] * 0.8 + 0.1)
    _limb(L, X(0.6 + lean), yb - 8.0, a2[0], 4.6, a2[1], 4.4, dark, 1.5, claws=2.4)
    for off, l, k in ((-1.9, lb, 0.78), (1.4, lf, 1.0)):
        leg = p["pants"] or skin
        L.part("rrect", (X(off - 1.1 + l), y - 2.4, X(off + 1.1 + l), y + 4.4 - abs(min(l, 0)) * 0.3, 0.9), shade(leg, k))
        if p["pants"]:
            L.part("rect", (X(off - 0.8 + l), y + 2.4, X(off + 0.8 + l), y + 4.0), shade(skin, k), shade=False)    # torn hem
        L.part("ellipse", (X(off - 1.4 + l), y + 3.4, X(off + 1.9 + l), y + 5.6), shade(p["boots"] or skin, k), sh=0.35)
    # torso: bent forward, the back is a hump
    L.part("rrect", (X(-3.8), yb - 5.0, X(3.2), yb + (2.8 if p["pants"] is None else 0.8), 1.6), coat, sh=0.25)
    L.part("ellipse", (X(-4.4 + lean * 0.4), yb - 11.0, X(4.4 + lean), yb - 2.8), coat, sh=0.25)
    L.part("ellipse", (X(0.6 + lean * 0.7), yb - 7.4, X(3.4 + lean * 0.7), yb - 4.0), (88, 34, 34), shade=False)      # open wound, ribs
    for k in range(2):
        L.part("line", [(X(1.1 + lean * 0.7), yb - 6.5 + k * 1.2), (X(3.0 + lean * 0.7), yb - 6.2 + k * 1.2)], CLAW, width=0.35, shade=False)
    if p["hat"] == "helmet":
        for k in (-2.6, 2.2):
            L.part("rect", (X(k + lean * 0.5), yb - 9.6, X(k + 0.8 + lean * 0.5), yb - 1.0), (222, 214, 120), shade=False)
    # head: pushed forward, the jaw hangs
    hx, hy = X(3.6 + lean * 1.3), yb - 12.6 + lean * 0.3
    L.part("line", [(X(1.4 + lean), yb - 9.4), (hx - 0.6, hy + 1.0)], dark, width=2.2)
    L.part("ellipse", (hx - 1.0, hy + 1.2, hx + 3.0, hy + 3.2 + jaw * 1.7), dark, sh=0.2)
    L.part("circle", (hx, hy, 3.4), skin, sh=0.28)
    L.part("ellipse", (hx + 0.2, hy + 1.4, hx + 3.0, hy + 2.2 + jaw * 1.5), (44, 18, 20), shade=False)
    for k in range(3):
        L.part("rect", (hx + 0.6 + k * 0.8, hy + 1.3, hx + 1.0 + k * 0.8, hy + 2.0), CLAW, shade=False)
    L.part("ellipse", (hx + 0.2, hy - 1.2, hx + 3.2, hy + 0.9), shade(skin, 0.5), shade=False)
    L.part("circle", (hx + 1.2, hy - 0.1, 0.5), (255, 214, 110), shade=False)
    L.part("circle", (hx + 2.6, hy, 0.45), (255, 214, 110), shade=False)
    if p["hat"] == "cap":
        L.part("ellipse", (hx - 3.8, hy - 4.4, hx + 2.8, hy - 0.8), (112, 46, 44), sh=0.3)
    elif p["hat"] == "helmet":
        L.part("ellipse", (hx - 3.9, hy - 4.7, hx + 3.2, hy - 0.9), (216, 152, 40), sh=0.3)
        L.part("line", [(hx - 1.0, hy - 4.2), (hx + 0.2, hy - 2.6), (hx - 0.4, hy - 1.4)], (70, 48, 30), width=0.4, shade=False)
    else:
        for k in range(4):
            L.part("line", [(hx - 2.6 + k * 1.1, hy - 2.6), (hx - 3.6 + k * 1.0, hy + 0.6 - k * 0.8)], (70, 62, 54), width=0.6, shade=False)
    _limb(L, X(2.0 + lean), yb - 8.0, arm[0], 4.8, arm[1], 4.6, skin, 1.7, claws=2.8)
    L.part("ellipse", (X(-0.2 + lean), yb - 9.6, X(3.4 + lean), yb - 6.2), coat, sh=0.3)      # sleeve
    L.finish()
    return to_img(L)


def screamer(legs=(0.0, 0.0), bob=0.0, arm=(0.15, 0.3), head=0.0, mouth=0.3, sac=0.0):
    """Thin and tall, no eyes; the mouth reaches down to the breastbone and the throat swells before it screams."""
    L = Fixed(ctx(), 35, 36)
    x, y = 16, 31
    X = lambda dx: x + dx
    yb = y + bob
    lf, lb = legs
    skin, dark, gown = (200, 188, 178), (148, 132, 128), (120, 132, 130)
    _limb(L, X(-0.6), yb - 13.0, arm[0] - 0.15, 6.6, arm[1] - 0.1, 6.2, dark, 1.1, claws=2.2)
    for off, l, k in ((-1.4, lb, 0.75), (1.2, lf, 1.0)):
        L.part("rrect", (X(off - 0.8 + l), y - 5.4, X(off + 0.8 + l), y + 4.4 - abs(min(l, 0)) * 0.3, 0.7), shade(skin, k))
        L.part("ellipse", (X(off - 1.1 + l), y + 3.6, X(off + 1.9 + l), y + 5.4), shade(skin, k), sh=0.35)
    L.part("poly", [(X(-2.8), yb - 14.4), (X(2.8), yb - 14.4), (X(3.4), yb - 4.4), (X(1.0), yb - 2.8), (X(-0.6), yb - 4.0), (X(-3.2), yb - 2.4)], gown, sh=0.28)
    L.part("line", [(X(-2.0), yb - 9.6), (X(2.6), yb - 9.0)], (84, 92, 92), width=0.5, shade=False)
    L.part("ellipse", (X(-0.6), yb - 13.4, X(2.6), yb - 10.4), (120, 44, 46), shade=False)
    nx, ny = X(0.8), yb - 14.6
    hx, hy = X(1.6 + head * 0.4), yb - 19.0 - head * 0.5
    L.part("line", [(nx, ny), (hx - 0.4, hy + 2.0)], dark, width=2.0 + sac * 0.6)
    if sac > 0.05:
        L.part("ellipse", (nx - 0.8 - sac, ny - 3.4 - sac * 0.6, nx + 2.4 + sac * 1.9, ny + 0.6 + sac * 0.9), (206, 104, 96), sh=0.3)
        L.part("ellipse", (nx + 0.6, ny - 2.6, nx + 1.8 + sac, ny - 1.2), (236, 160, 144), shade=False)
    L.part("ellipse", (hx - 3.0, hy - 4.2, hx + 2.9, hy + 2.6), skin, sh=0.26)
    L.part("line", [(hx - 2.0, hy - 3.0), (hx - 0.4, hy - 1.6)], dark, width=0.4, shade=False)
    mh = 1.2 + mouth * 4.0
    L.part("ellipse", (hx - 0.4, hy - 0.4 - mouth * 1.4, hx + 3.6 + mouth * 0.6, hy - 0.4 + mh), (46, 12, 16), shade=False)
    for k in range(3):
        L.part("poly", [(hx + 0.3 + k * 1.0, hy - 0.5 - mouth * 1.1), (hx + 1.0 + k * 1.0, hy - 0.5 - mouth * 1.1), (hx + 0.6 + k * 1.0, hy + 0.5 - mouth * 0.9)], CLAW, shade=False)
    L.part("circle", (hx + 1.0, hy - 2.4, 0.4), (60, 30, 32), shade=False)
    L.part("circle", (hx + 2.4, hy - 2.2, 0.35), (60, 30, 32), shade=False)
    _limb(L, X(1.4), yb - 13.0, arm[0], 6.8, arm[1], 6.4, skin, 1.25, claws=2.4)
    L.finish()
    return to_img(L)


def brute(legs=(0.0, 0.0), bob=0.0, arm=(0.35, 0.2), arm2=None, lean=0.0, jaw=0.3):
    """Two and a half metres of muscle in the rags of an orange protective suit, one arm grown to a club."""
    L = Fixed(ctx(), 56, 43)
    x, y = 22, 36
    X = lambda dx: x + dx
    yb = y + bob
    lf, lb = legs
    skin, dark, suit, suit_d = (150, 124, 122), (108, 84, 88), (190, 104, 38), (140, 74, 32)
    a2 = arm2 or (arm[0] - 0.12, arm[1] + 0.1)
    hx2, hy2 = _limb(L, X(2.0 + lean), yb - 18.0, a2[0], 8.0, a2[1], 7.4, dark, 4.2)
    L.part("circle", (hx2, hy2, 3.0), dark, sh=0.3)
    for off, l, k in ((-4.2, lb, 0.75), (3.0, lf, 1.0)):
        L.part("rrect", (X(off - 2.9 + l), y - 7.6, X(off + 2.9 + l), y + 4.8 - abs(min(l, 0)) * 0.3, 1.8), shade(suit, k), sh=0.3)
        L.part("rrect", (X(off - 2.6 + l), y - 0.6, X(off + 2.6 + l), y + 4.6, 1.2), shade(skin, k), sh=0.3)
        L.part("ellipse", (X(off - 3.2 + l), y + 3.0, X(off + 4.0 + l), y + 6.2), shade(dark, k), sh=0.35)
    L.part("ellipse", (X(-9.2), yb - 17.0, X(7.4 + lean * 0.4), yb - 3.0), suit, sh=0.3)
    L.part("ellipse", (X(-10.6 + lean * 0.5), yb - 25.4, X(9.6 + lean), yb - 8.6), skin, sh=0.32)        # back and chest
    L.part("poly", [(X(-9.4 + lean * 0.4), yb - 15.4), (X(-3.0 + lean * 0.5), yb - 9.6), (X(6.6 + lean * 0.6), yb - 10.2), (X(6.2), yb - 5.0), (X(-8.0), yb - 5.6)], suit, sh=0.3)
    L.part("line", [(X(-7.6), yb - 7.8), (X(6.2), yb - 7.2)], suit_d, width=1.0, shade=False)
    L.part("rect", (X(-1.4), yb - 13.0, X(3.2), yb - 10.2), (222, 214, 190), shade=False)                  # name patch
    L.part("rect", (X(-0.6), yb - 12.0, X(2.4), yb - 11.4), (60, 56, 52), shade=False)
    for k in range(4):                                                                                       # plates of bone along the back
        bx, by = X(-8.6 + k * 3.4 + lean * 0.5), yb - 20.2 - math.sin((k + 0.6) / 4 * math.pi) * 4.0
        L.part("poly", [(bx - 1.5, by + 1.2), (bx - 1.0, by - 3.0), (bx + 1.5, by + 0.6)], (214, 202, 178), sh=0.3)
    L.part("ellipse", (X(-5.4 + lean * 0.6), yb - 20.4, X(-1.4 + lean * 0.6), yb - 17.0), (126, 48, 46), shade=False)
    hx, hy = X(8.6 + lean * 1.25), yb - 19.4 + lean * 0.35
    L.part("ellipse", (hx - 3.4, hy - 0.4, hx + 3.2, hy + 3.4 + jaw * 2.4), dark, sh=0.25)
    L.part("circle", (hx, hy, 3.5), skin, sh=0.3)
    L.part("ellipse", (hx - 0.4, hy + 1.0, hx + 3.2, hy + 2.2 + jaw * 2.2), (50, 18, 20), shade=False)
    for k in range(3):
        L.part("rect", (hx + 0.1 + k * 1.0, hy + 0.9, hx + 0.7 + k * 1.0, hy + 1.9), CLAW, shade=False)
    L.part("rect", (hx - 0.4, hy - 1.4, hx + 3.2, hy - 0.2), shade(skin, 0.45), shade=False)
    L.part("circle", (hx + 1.0, hy - 0.8, 0.5), (255, 120, 60), shade=False)
    L.part("circle", (hx + 2.5, hy - 0.7, 0.45), (255, 120, 60), shade=False)
    fx, fy = _limb(L, X(5.0 + lean), yb - 18.4, arm[0], 8.6, arm[1], 8.4, skin, 5.0)
    L.part("circle", (fx, fy, 4.3), skin, sh=0.32)                                                           # the club
    for k in range(3):
        b = arm[1] + (k - 1) * 0.7
        L.part("poly", [(fx + math.sin(b - 0.22) * 3.6, fy + math.cos(b - 0.22) * 3.6), (fx + math.sin(b) * 6.2, fy + math.cos(b) * 6.2),
                        (fx + math.sin(b + 0.22) * 3.6, fy + math.cos(b + 0.22) * 3.6)], (214, 202, 178), shade=False)
    L.part("ellipse", (X(1.2 + lean), yb - 22.6, X(9.4 + lean), yb - 14.8), shade(skin, 1.05), sh=0.3)
    L.finish()
    return to_img(L)


def gen_mutants():
    s = SC
    walk = [(math.sin(i / 6 * 2 * math.pi), abs(math.sin(i / 6 * 2 * math.pi))) for i in range(6)]
    for kind in MUTS:
        fr = [mutant(kind, bob=0.5 * i, arm=(0.3 + 0.05 * i, 0.6)) for i in range(2)]
        for sn, up in walk:
            fr.append(mutant(kind, (sn * 1.9, -sn * 1.9), bob=-up * 0.6, arm=(0.55 + sn * 0.3, 0.95 + sn * 0.2), arm2=(0.5 - sn * 0.35, 0.8 - sn * 0.2), lean=0.6))
        fr.append(mutant(kind, (0.8, -1.0), arm=(2.5, 2.9), arm2=(2.2, 2.6), lean=-0.8, jaw=0.9))
        fr.append(mutant(kind, (1.6, -1.6), bob=0.4, arm=(1.5, 1.35), arm2=(1.3, 1.1), lean=2.2, jaw=1.1))
        fr.append(mutant(kind, (1.4, -1.4), bob=0.8, arm=(0.7, 0.1), arm2=(0.5, 0.0), lean=1.6, jaw=0.6))
        save(kind, strip(fr), frames=len(fr), frame_w=33 * s, frame_h=30 * s, origin=[12 * s, 25 * s],
             anims={"idle": [0, 1], "walk": [2, 3, 4, 5, 6, 7], "attack": [8, 9, 10]})
    fr = [screamer(bob=0.5 * i, arm=(0.12, 0.3 + 0.06 * i)) for i in range(2)]
    for sn, up in walk:
        fr.append(screamer((sn * 2.2, -sn * 2.2), bob=-up * 0.7, arm=(0.2 - sn * 0.4, 0.4 - sn * 0.3), mouth=0.35))
    fr.append(screamer((0.8, -0.8), arm=(1.9, 2.5), mouth=0.5))
    fr.append(screamer((1.5, -1.5), bob=0.4, arm=(1.4, 1.3), mouth=0.6))
    fr.append(screamer((0.6, -0.8), bob=0.6, arm=(-0.5, -0.9), head=-1.0, mouth=0.1, sac=1.5))
    fr.append(screamer((0.9, -1.1), bob=0.0, arm=(-0.9, -1.5), head=1.6, mouth=1.1, sac=0.5))
    fr.append(screamer((0.9, -1.1), bob=0.3, arm=(-1.0, -1.7), head=1.4, mouth=1.25, sac=0.35))
    save("screamer", strip(fr), frames=len(fr), frame_w=35 * s, frame_h=36 * s, origin=[16 * s, 31 * s],
         anims={"idle": [0, 1], "walk": [2, 3, 4, 5, 6, 7], "attack": [8, 9, 9], "scream": [10, 11, 12]})
    fr = [brute(bob=0.6 * i) for i in range(2)]
    for sn, up in walk:
        fr.append(brute((sn * 2.6, -sn * 2.6), bob=-up * 1.0, arm=(0.4 - sn * 0.3, 0.3 - sn * 0.2), arm2=(0.4 + sn * 0.35, 0.4 + sn * 0.2), lean=0.8))
    fr.append(brute((1.2, -1.2), bob=-0.6, arm=(2.05, 2.3), arm2=(1.95, 2.2), lean=-1.2, jaw=1.0))
    fr.append(brute((2.0, -2.2), bob=1.4, arm=(1.0, 0.5), arm2=(1.1, 0.7), lean=3.0, jaw=1.2))
    fr.append(brute((2.0, -2.2), bob=1.8, arm=(0.8, 0.3), arm2=(0.9, 0.5), lean=2.6, jaw=0.5))
    for sn, up in (walk[1], walk[2], walk[4], walk[5]):      # charge: shoulder down
        fr.append(brute((sn * 3.4, -sn * 3.4), bob=1.0 - up * 1.4, arm=(1.15, 1.9), arm2=(-0.5 - sn * 0.3, -0.7), lean=4.2, jaw=0.9))
    fr.append(brute((1.2, -1.2), bob=0.4, arm=(-0.4, -0.2), arm2=(-0.5, -0.3), lean=-0.6, jaw=1.5))      # roar
    save("brute", strip(fr), frames=len(fr), frame_w=56 * s, frame_h=43 * s, origin=[22 * s, 36 * s],
         anims={"idle": [0, 1], "walk": [2, 3, 4, 5, 6, 7], "attack": [8, 9, 10], "charge": [11, 12, 13, 14], "scream": [15, 15, 15]})


# =================================================================== props
def export_layer(name, L, ax, ay, **meta):
    L.finish() if not getattr(L, "_done", False) else None
    im = to_img(L)
    save(name, im, origin=[(ax - L.ox) * SC, (ay - L.oy) * SC], **meta)


def gen_props():
    c = ctx()
    for i, r in enumerate([9, 12, 15, 18]):
        for v in range(2):
            L = S.pine(c, 40, 40, r, seed=i * 10 + v)
            L._done = True
            im = to_img(L)
            save(f"pine_{i}_{v}", im, origin=[(40 - L.ox) * SC, (40 - L.oy) * SC], radius=r * SC)
    for v, r in enumerate([5, 7]):
        L = S.bush(c, 30, 30, r, seed=v + 50)
        save(f"bush_{v}", to_img(L), origin=[(30 - L.ox) * SC, (30 + r * 0.6 - L.oy) * SC])
    L = S.crate(c, 20, 20)
    save("crate", to_img(L), origin=[(26 - L.ox) * SC, (31 - L.oy) * SC])
    L = S.barrel(c, 20, 20, body=(132, 66, 40))
    save("barrel_rust", to_img(L), origin=[(25 - L.ox) * SC, (29 - L.oy) * SC])
    L = S.barrel(c, 20, 20, body=(70, 86, 96), band=(176, 150, 50))
    save("barrel_blue", to_img(L), origin=[(25 - L.ox) * SC, (29 - L.oy) * SC])
    L = S.ammo_box(c, 20, 20)
    save("ammo_box", to_img(L), origin=[(23 - L.ox) * SC, (24 - L.oy) * SC])
    L = S.flare(c, 20, 20)
    save("flare", to_img(L), origin=[(20 - L.ox) * SC, (21 - L.oy) * SC])
    fire = S.campfire(c, 20, 20)
    save("campfire", to_img(fire[0]), origin=[(20 - fire[0].ox) * SC, (21 - fire[0].oy) * SC])
    # flame frames
    frames = []
    rr = np.random.default_rng(1)
    for i in range(4):
        F = Fixed(S.Ctx(SC, 0, OUTLINE, False), 10, 12)
        x, y = 5, 11
        for (sc, col) in [(1.0, (214, 82, 34)), (0.72, (246, 148, 52)), (0.45, (255, 214, 110)), (0.22, (255, 246, 210))]:
            j = rr.uniform(-0.5, 0.5, 7)
            hh = 1.0 + 0.15 * math.sin(i * 1.7 + sc * 3)
            F.part("poly", [(x - 3.2 * sc, y), (x - 1.6 * sc + j[0], y - 4.6 * sc * hh), (x - 0.4 * sc, y - 3.2 * sc),
                            (x + 0.6 * sc + j[1], y - 8.6 * sc * hh), (x + 1.8 * sc, y - 3.8 * sc),
                            (x + 3.0 * sc + j[2], y - 5.2 * sc * hh), (x + 3.2 * sc, y)], col, shade=False)
        frames.append(to_img(F))
    save("flame", strip(frames), frames=4, frame_w=20, frame_h=24, origin=[10, 22])


def gen_props2():
    c = ctx()
    sh = S.shade_col
    # log pile (24 x 12)
    L = S.Layer(c, (0, 0, 26, 14), cast=(2.2, 2.2), key=12)
    for row, (y, xs) in enumerate([(7.5, [0, 7.6, 15.2]), (2.5, [3.8, 11.4])]):
        for x in xs:
            L.part("rrect", (x + 1, y, x + 8, y + 5.6, 2.4), (122, 86, 54), sh=0.3, light=(1, 0))
            L.part("ellipse", (x + 0.2, y, x + 3.6, y + 5.6), (196, 160, 112), sh=0.15)
            L.part("ellipse", (x + 1.0, y + 1.2, x + 2.8, y + 4.4), (164, 124, 80), shade=False)
    L.finish()
    save("logpile", to_img(L), origin=[(12 - L.ox) * SC, (13 - L.oy) * SC])
    # fuel pump (10 x 18)
    L = S.Layer(c, (0, 0, 12, 20), cast=(2.2, 2.2), key=18)
    L.part("rect", (1, 3, 9, 18), (176, 52, 40), sh=0.3, light=(1, 0))
    L.part("rect", (1, 3, 9, 5), (210, 200, 180), shade=False)
    L.part("rect", (2.4, 6.4, 7.6, 10), (40, 52, 56), shade=False)
    L.part("rect", (3, 7, 6, 8), (120, 180, 150), shade=False)
    L.part("rect", (1, 16.5, 9, 18), sh(( 176, 52, 40), 0.6), shade=False)
    L.part("line", [(9, 11), (11, 13), (10.5, 17)], (30, 30, 30), width=1.0, shade=False)
    L.finish()
    save("fuel_pump", to_img(L), origin=[(5 - L.ox) * SC, (18 - L.oy) * SC])
    # car wreck (36 x 18)
    L = S.Layer(c, (0, 0, 38, 22), cast=(3, 3), key=20)
    body = (98, 110, 104)
    L.part("rrect", (1, 6, 36, 18, 3), sh(body, 0.75), sh=0.3, light=(1, 0))
    L.part("rrect", (1, 3, 36, 13, 3), body, sh=0.25)
    L.part("rrect", (9, 1, 27, 11, 2), sh(body, 0.9), sh=0.2)
    L.part("rect", (10.5, 2.2, 17.5, 9.5), (46, 58, 64), shade=False)
    L.part("rect", (19, 2.2, 25.5, 9.5), (52, 64, 70), shade=False)
    for x in (5, 29):
        L.part("rrect", (x - 1, 15, x + 5, 19.5, 1.5), (30, 30, 30), shade=False)
    for (x, y, r) in [(6, 8, 2.6), (30, 7, 2.0), (20, 14, 2.2), (14, 5, 1.4)]:
        L.part("circle", (x, y, r), (138, 74, 42), shade=False, alpha=0.85)
    L.part("rect", (1.6, 8, 3.4, 10), (230, 210, 150), shade=False)
    L.finish()
    save("car_wreck", to_img(L), origin=[(18 - L.ox) * SC, (18 - L.oy) * SC])
    # safe (12 x 13)
    L = S.Layer(c, (0, 0, 14, 15), cast=(2, 2), key=13)
    L.part("rect", (1, 3, 13, 14), (62, 68, 72), sh=0.3, light=(1, 0))
    L.part("rect", (1, 1, 13, 4), (92, 98, 102), shade=False)
    L.part("rect", (2.4, 5, 11.6, 12.6), (74, 80, 86), shade=False)
    L.part("circle", (7, 8.6, 2.0), (170, 166, 150), sh=0.2)
    L.part("circle", (7, 8.6, 0.7), (40, 40, 40), shade=False)
    L.part("rect", (10.2, 7.4, 11.0, 10), (190, 170, 90), shade=False)
    L.finish()
    save("safe", to_img(L), origin=[(7 - L.ox) * SC, (13.5 - L.oy) * SC])
    # sandbags (24 x 9)
    L = S.Layer(c, (0, 0, 26, 12), cast=(2, 2), key=10)
    for row, y in enumerate([4.5, 1.0]):
        for i in range(4 if row == 0 else 3):
            x = i * 6 + (3 if row else 0)
            L.part("rrect", (x + 0.5, y, x + 6.5, y + 5, 2.2), (150, 136, 98), sh=0.3)
            L.part("line", [(x + 1.6, y + 1.4), (x + 5.4, y + 1.4)], (120, 106, 72), width=0.5, shade=False)
    L.finish()
    save("sandbags", to_img(L), origin=[(12 - L.ox) * SC, (10 - L.oy) * SC])


def tree_side(seed, h=56.0, w=30.0, tiers=5, col=(58, 100, 62), trunk=(86, 62, 44)):
    """Side-view pine for the isometric 3D view (billboard). Origin = trunk base."""
    rr = np.random.default_rng(seed)
    c = ctx()
    cx = w / 2 + 3
    base = h + 4
    L = S.Layer(c, (0, 0, w + 6, base + 2), cast=(0, 0), key=base)
    L.part("rect", (cx - 1.6, base - 10, cx + 1.6, base), trunk, sh=0.35, light=(1, 0))
    top = 2.0
    span = base - 8 - top
    for i in range(tiers):
        t0 = top + span * i / tiers * 0.92
        t1 = top + span * (i + 1.35) / tiers
        hw = (w / 2) * (0.35 + 0.65 * (i + 1) / tiers)
        jag = []
        n = 7
        for k in range(n + 1):
            x = cx - hw + 2 * hw * k / n
            y = t1 + (rr.uniform(-1.6, 0.6) if 0 < k < n else 0)
            if k % 2 == 1:
                y -= rr.uniform(1.0, 2.6)
            jag.append((x, y))
        poly = [(cx + rr.uniform(-0.6, 0.6), t0)] + jag[::-1]
        shade_k = 0.88 + 0.12 * i / tiers
        L.part("poly", poly, S.shade_col(col, shade_k), sh=0.3, hl=0.2, light=(1, 1))
    L.finish()
    return L, cx, base


def birch_side(seed, h=50.0, w=26.0):
    rr = np.random.default_rng(seed)
    c = ctx()
    cx = w / 2 + 3
    base = h + 4
    L = S.Layer(c, (0, 0, w + 6, base + 2), cast=(0, 0), key=base)
    L.part("rect", (cx - 1.3, base - 26, cx + 1.3, base), (214, 208, 190), sh=0.3, light=(1, 0))
    for k in range(5):
        y = base - 24 + k * 4.6 + rr.uniform(-1, 1)
        L.part("rect", (cx - 1.3, y, cx + rr.uniform(-0.2, 1.3), y + 0.8), (40, 38, 36), shade=False)
    for i in range(9):
        a = rr.uniform(0, 2 * math.pi)
        r = rr.uniform(0, w * 0.3)
        x = cx + math.cos(a) * r
        y = base - 34 + math.sin(a) * r * 1.1
        rad = rr.uniform(4.5, 7.0)
        L.part("circle", (x, y, rad), (104 + int(rr.uniform(-8, 8)), 128, 62), sh=0.3, hl=0.2, light=(1, 1))
    L.finish()
    return L, cx, base


SNOW = (214, 223, 233)


def snowpine_side(seed, h=56.0, w=30.0, tiers=5, col=(48, 82, 62), trunk=(78, 58, 44)):
    """The pine of tree_side after the first snow: every tier carries a ragged cap of snow."""
    rr = np.random.default_rng(seed)
    c = ctx()
    cx = w / 2 + 3
    base = h + 4
    L = S.Layer(c, (0, 0, w + 6, base + 2), cast=(0, 0), key=base)
    L.part("rect", (cx - 1.6, base - 10, cx + 1.6, base), trunk, sh=0.35, light=(1, 0))
    top = 2.0
    span = base - 8 - top
    for i in range(tiers):
        t0 = top + span * i / tiers * 0.92
        t1 = top + span * (i + 1.35) / tiers
        hw = (w / 2) * (0.35 + 0.65 * (i + 1) / tiers)
        n = 7
        jag = []
        for k in range(n + 1):
            x = cx - hw + 2 * hw * k / n
            y = t1 + (rr.uniform(-1.6, 0.6) if 0 < k < n else 0)
            if k % 2 == 1:
                y -= rr.uniform(1.0, 2.6)
            jag.append((x, y))
        apex = (cx + rr.uniform(-0.6, 0.6), t0)
        L.part("poly", [apex] + jag[::-1], S.shade_col(col, 0.86 + 0.14 * i / tiers), sh=0.3, hl=0.2, light=(1, 1))
        # snow: lies on the upper slope, heavier on the weather side (left)
        sn = []
        m = 6
        dep = rr.uniform(0.46, 0.66)
        for k in range(m + 1):
            q = k / m
            x = cx - hw * dep + 2 * hw * dep * q * 0.94
            y = t0 + (t1 - t0) * dep * (0.95 if k % 2 == 0 else 0.62) + rr.uniform(-0.8, 0.8)
            if k in (0, m):
                y = t0 + (t1 - t0) * dep * 0.9
            sn.append((x, y))
        L.part("poly", [apex] + sn[::-1], SNOW, sh=0.22, hl=0.1, light=(1, 1))
    L.finish()
    return L, cx, base


def baretree_side(seed, h=58.0):
    """Leafless tree: a trunk that forks three times, a line of snow on the thicker branches."""
    rr = np.random.default_rng(seed)
    c = ctx()
    w = 58.0
    cx = w / 2 + 3
    base = h + 4
    L = S.Layer(c, (0, 0, w + 6, base + 2), cast=(0, 0), key=base)
    col = (92, 78, 66)

    def grow(x, y, a, ln, th, lvl):
        x1, y1 = x + math.cos(a) * ln, y + math.sin(a) * ln
        L.part("line", [(x, y), (x1, y1)], S.shade_col(col, 1.0 - lvl * 0.06), width=th, sh=0.3, light=(1, 0))
        if 0 < lvl < 3 and abs(math.cos(a)) > 0.3:
            L.part("line", [(x * 0.8 + x1 * 0.2, y * 0.8 + y1 * 0.2 - th * 0.5), (x1, y1 - th * 0.5)], SNOW, width=max(0.7, th * 0.5), shade=False)
        if lvl >= 3:
            return
        k = 3 if lvl < 2 else 2
        for i in range(k):
            da = (i - (k - 1) / 2) * rr.uniform(0.5, 0.85) + rr.uniform(-0.15, 0.15)
            grow(x1, y1, a + da, ln * rr.uniform(0.6, 0.78), max(0.8, th * 0.6), lvl + 1)

    grow(cx, base, -math.pi / 2 + rr.uniform(-0.08, 0.08), h * 0.38, 3.4, 0)
    L.finish()
    return L, cx, base


def snowbush_side(seed):
    """Juniper under a cap of snow: a dark round clump, one white cushion on top, a few bare twigs."""
    rr = np.random.default_rng(seed)
    c = ctx()
    w, base = 20.0 + (seed % 2) * 4, 14.0
    cx = w / 2 + 2
    L = S.Layer(c, (0, 0, w + 4, base + 3), cast=(0, 0), key=base)
    for i in range(3):
        x = cx + rr.uniform(-6, 6)
        L.part("line", [(cx + (x - cx) * 0.4, base - 6), (x, base - rr.uniform(11.5, 13.5))], (92, 72, 56), width=0.7, shade=False)
    h = w * 0.5 - 1
    for x, y, r in ((-0.5, 0.34, 0.5), (0.5, 0.36, 0.48), (0.0, 0.46, 0.66), (-0.18, 0.2, 0.5), (0.24, 0.2, 0.5)):
        rx, ry = r * h, r * h * 0.78
        px, py = cx + x * h, base - 1.2 - y * h
        py = min(py, base + 0.6 - ry)
        L.part("ellipse", (px - rx, py - ry, px + rx, py + ry), tuple(int(k * rr.uniform(0.9, 1.1)) for k in (62, 84, 60)), sh=0.5, hl=0.12)
    top = base - 1.2 - h * 0.46 - h * 0.66 * 0.78
    for x, y, rx, ry in ((-0.42, 0.36, 0.36, 0.2), (0.44, 0.38, 0.34, 0.2), (0.0, 0.2, 0.52, 0.26)):
        L.part("ellipse", (cx + (x - rx) * h, top + (y - ry) * h, cx + (x + rx) * h, top + (y + ry) * h), SNOW, sh=0.2, hl=0.06, light=(1, 1))
    L.finish()
    return L, cx, base


def gen_iso_snow():
    for i, (h, w, tiers) in enumerate([(48, 24, 4), (58, 30, 5), (68, 34, 6), (78, 38, 6)]):
        for v in range(2):
            L, cx, base = snowpine_side(100 + i * 10 + v, h, w, tiers)
            save(f"snowpine_side_{i}_{v}", to_img(L), origin=[(cx - L.ox) * SC, (base - L.oy) * SC])
    for v in range(3):
        L, cx, base = baretree_side(300 + v, 52.0 + v * 6)
        save(f"baretree_side_{v}", to_img(L), origin=[(cx - L.ox) * SC, (base - L.oy) * SC])
    for v in range(2):
        L, cx, base = snowbush_side(320 + v)
        save(f"snowbush_{v}", to_img(L), origin=[(cx - L.ox) * SC, (base - L.oy) * SC])


def gen_iso():
    for i, (h, w, tiers) in enumerate([(48, 24, 4), (58, 30, 5), (68, 34, 6), (78, 38, 6)]):
        for v in range(2):
            L, cx, base = tree_side(100 + i * 10 + v, h, w, tiers)
            save(f"tree_side_{i}_{v}", to_img(L), origin=[(cx - L.ox) * SC, (base - L.oy) * SC])
    for v in range(2):
        L, cx, base = birch_side(200 + v)
        save(f"birch_side_{v}", to_img(L), origin=[(cx - L.ox) * SC, (base - L.oy) * SC])


# =================================================================== small fx / decals
def gen_fx():
    # casing
    im = Image.new("RGBA", (3, 2), (0, 0, 0, 0))
    im.putpixel((0, 0), (214, 176, 80, 255)); im.putpixel((1, 0), (236, 200, 110, 255)); im.putpixel((2, 0), (150, 110, 50, 255))
    im.putpixel((0, 1), (150, 110, 50, 255)); im.putpixel((1, 1), (170, 130, 60, 255))
    save("casing", im)
    rng = np.random.default_rng(9)
    # blood decals
    for v in range(4):
        n = 20
        a = np.zeros((n, n), np.float32)
        for k in range(7 + v * 2):
            cx, cy = rng.uniform(4, 16), rng.uniform(6, 14)
            r = rng.uniform(1.0, 3.6)
            yy, xx = np.mgrid[0:n, 0:n]
            a = np.maximum(a, ((xx - cx) ** 2 / r ** 2 + (yy - cy) ** 2 / (r * 0.7) ** 2) < 1)
        rgba = np.zeros((n, n, 4), np.uint8)
        rgba[..., 0] = 104 + (rng.random((n, n)) * 30).astype(np.uint8)
        rgba[..., 1] = 18
        rgba[..., 2] = 16
        rgba[..., 3] = (a * 230).astype(np.uint8)
        save(f"blood_{v}", Image.fromarray(rgba))
    # grass tufts (small)
    for v in range(6):
        im = Image.new("RGBA", (7, 6), (0, 0, 0, 0))
        g = (rng.integers(64, 100), rng.integers(84, 118), rng.integers(46, 66), 255)
        gd = (g[0] - 18, g[1] - 20, g[2] - 12, 255)
        for (x0, h) in [(1, 3), (3, 5), (5, 3)]:
            for k in range(h):
                im.putpixel((x0 + (k // 3) * (1 if x0 > 3 else -1 if x0 < 3 else 0), 5 - k), g if k > 0 else gd)
        save(f"tuft_{v}", im)
    # pebbles / needles
    for v in range(3):
        im = Image.new("RGBA", (4, 3), (0, 0, 0, 0))
        c = (rng.integers(96, 124),) * 3
        for (x, y) in [(1, 0), (2, 0), (0, 1), (1, 1), (2, 1), (3, 1), (1, 2), (2, 2)]:
            im.putpixel((x, y), tuple(int(t) for t in c) + (255,))
        im.putpixel((1, 0), (150, 148, 140, 255))
        save(f"pebble_{v}", im)


# =================================================================== wall tiles
def gen_walls():
    """Atlas 16x16 cells. rows: material; cols: 0-3 top variants, 4-7 front variants (front face 12px tall)."""
    T = 16
    mats = ["concrete", "brick", "wood", "metal", "plaster", "panel", "lab", "paint"]
    atlas = np.zeros((T * len(mats), T * 8, 4), np.uint8)
    rng = np.random.default_rng(3)
    for mi, m in enumerate(mats):
        for v in range(8):
            front = v >= 4
            n = value_noise(T, T, 4, 100 + mi * 10 + v)
            yy, xx = np.mgrid[0:T, 0:T]
            if m == "concrete":
                base = np.array([142, 140, 132]) if not front else np.array([88, 86, 82])
                col = base[None, None, :] + ((n - 0.5) * 16)[..., None]
                spk = rng.random((T, T)) > 0.93
                col[spk] -= 14
                if not front and v == 2:
                    moss = ((xx - 5) ** 2 + (yy - 9) ** 2) < 9 + n * 6
                    col[moss] = np.array([74, 94, 58]) + ((n[moss] - 0.5) * 14)[:, None]
                if front:
                    col[:, 0] -= 10
                    if v == 5:
                        col[:, 8] -= 16
            elif m == "brick":
                base = np.array([132, 72, 56]) if not front else np.array([110, 56, 44])
                col = base[None, None, :] + ((n - 0.5) * 18)[..., None]
                row = yy // 4
                mortar = (yy % 4 == 3) | (((xx + (row % 2) * 4) % 8) == 7)
                col[mortar] = np.array([150, 140, 126]) if not front else np.array([104, 96, 88])
                if not front:
                    col = np.array([128, 112, 98])[None, None, :] + ((n - 0.5) * 14)[..., None]  # wall cap
                    col[(yy % 8 == 7)] -= 18
            elif m == "wood":
                base = np.array([120, 88, 56]) if not front else np.array([90, 64, 40])
                col = base[None, None, :] + ((n - 0.5) * 16)[..., None]
                plank = (xx % 4 == 3) if front else (yy % 5 == 4)
                col[plank] -= 26
                grain = rng.random((T, T)) > 0.9
                col[grain] -= 10
            elif m == "plaster":     # ochre render, patches fallen off down to the brick
                base = np.array([146, 138, 122]) if not front else np.array([158, 128, 78])
                col = base[None, None, :] + ((n - 0.5) * 14)[..., None]
                if front:
                    bare = value_noise(T, T, 5, 520 + v) > 0.74
                    col[bare] = np.array([116, 66, 50]) + ((n[bare] - 0.5) * 16)[:, None]
                    edge = bare & ~np.roll(bare, 1, 0)
                    col[edge] = np.array([104, 84, 56])
                    col[rng.random((T, T)) > 0.965] -= 16
                else:
                    col[(yy % 8 == 7)] -= 16
            elif m == "panel":       # prefab concrete slabs with sealed joints
                base = np.array([150, 150, 146]) if not front else np.array([124, 126, 124])
                col = base[None, None, :] + ((n - 0.5) * 12)[..., None]
                col[rng.random((T, T)) > 0.95] -= 12
                if front:
                    if v in (4, 6):
                        col[:, 0] = np.array([78, 80, 80])
                        col[:, 1] += 8
                    streak = (value_noise(T, T, 4, 540 + v)[0] > 0.66)
                    col[:, streak] -= 9
            elif m == "lab":         # enamelled steel sheets
                base = np.array([168, 176, 178]) if not front else np.array([158, 170, 172])
                col = base[None, None, :] + ((n - 0.5) * 5)[..., None]
                if front:
                    col[:, 0] -= 34
                    col[:, 1] += 8
                    if v == 6:
                        col[3:5, 4:6] -= 46
                        col[3:5, 12:14] -= 46
                else:
                    col[:, 0] -= 18
            elif m == "paint":       # indoor walls, whitewash (the shader paints the lower half green)
                base = np.array([138, 136, 128]) if not front else np.array([166, 164, 150])
                col = base[None, None, :] + ((n - 0.5) * 9)[..., None]
                if front:
                    chip = value_noise(T, T, 5, 560 + v) > 0.78
                    col[chip] -= 22
            else:  # metal sheet
                base = np.array([96, 108, 116]) if not front else np.array([70, 80, 88])
                col = base[None, None, :] + ((n - 0.5) * 12)[..., None]
                corr = (xx % 3 == 0)
                col[corr] -= 14
                rust = value_noise(T, T, 5, 300 + v) > 0.68
                col[rust] = col[rust] * 0.5 + np.array([140, 76, 42]) * 0.5
            if front:
                col[12:, :] = 0
                if m not in ("plaster", "lab", "paint"):     # smooth walls have no courses
                    col[:12] *= np.linspace(1.0, 0.78, 12)[:, None, None]
                    col[0, :] = col[0, :] * 0.7
            tile = np.zeros((T, T, 4), np.uint8)
            tile[..., :3] = np.clip(col, 0, 255).astype(np.uint8)
            tile[..., 3] = 255
            if front:
                tile[12:, :, 3] = 0
            atlas[mi * T:(mi + 1) * T, v * T:(v + 1) * T] = tile
    save("walls", Image.fromarray(atlas, "RGBA"), tile=T, materials=mats, front_h=12)


# =================================================================== item icons (16px per cell)
ICON_SIZES = {
    "pm9": (2, 1), "vsk": (3, 2), "kr7": (4, 2), "toz12": (4, 1), "mr3": (5, 1),
    "gunpowder": (1, 1), "cloth": (1, 1), "tools": (2, 1), "relay_module": (1, 1), "drop_manifest": (1, 1),
    "rad_sample": (1, 1), "signal_flare": (1, 1), "grenade": (1, 1), "waybill": (1, 1),
    "a_9x18": (1, 1), "a_9x19": (1, 1), "a_762x39": (1, 1), "a_12ga": (1, 1), "a_762x54": (1, 1),
    "bandage": (1, 1), "medkit": (2, 1), "splint": (1, 2), "antirad": (1, 1), "painkiller": (1, 1),
    "canned_meat": (1, 1), "crackers": (1, 1), "water": (1, 2), "kvass": (1, 2),
    "scrap": (1, 1), "wires": (1, 1), "battery": (1, 1), "radio_parts": (2, 1), "gold_chain": (1, 1),
    "old_watch": (1, 1), "vodka": (1, 2), "cigarettes": (1, 1), "gas_filter": (1, 1), "documents": (2, 1),
    "hound_fang": (1, 1), "vest_light": (3, 3), "vest_heavy": (3, 3), "bag_small": (3, 3), "bag_large": (4, 4),
    "key_sawmill": (1, 1), "key_tunnel": (1, 1),
    # content pack "White Tower"
    "rv44": (2, 1), "bk41": (3, 2), "db12": (3, 1), "kr5": (3, 2), "dr10": (5, 1), "vk9": (4, 2), "rl75": (5, 2),
    "a_11mm": (1, 1), "a_545x39": (1, 1), "a_9x39": (1, 1),
    "suit_haz": (3, 3), "vest_plate": (3, 3),
    "mut_tissue": (1, 1), "mut_gland": (1, 1), "brute_heart": (2, 2),
    "lab_card": (1, 1), "lab_data": (1, 1), "tower_core": (2, 1), "gate_key": (1, 1), "route_map": (2, 1),
    "serum": (1, 1), "microscope": (2, 2), "silver_fork": (1, 1), "icon_frame": (2, 2), "coffee": (1, 1), "chocolate": (1, 1),
    "med_records": (2, 1), "fuse": (1, 1), "power_cell": (1, 2), "dog_tag": (1, 1), "town_key": (1, 1),
}


def icon_weapon(name, cw, ch):
    w = WEAPONS[name]
    t_min = min(s[0] for s in w["segs"]) - 0.5
    t_max = max(s[1] for s in w["segs"]) + 0.5
    span = t_max - t_min
    sc = (cw * 16 - 4) / span  # px per unit
    c = S.Ctx(sc, 1, OUTLINE, True)
    L = Fixed(c, cw * 16 / sc, ch * 16 / sc)
    py = ch * 16 / sc / 2 - (0.6 if w["mag"] else (1.2 if "drum" in w["extra"] else 0))
    at = lambda t, o=0.0: (2 / sc + (t - t_min) + 0, py + o)
    for (t0, t1, th, ck, off) in w["segs"]:
        L.part("poly", S.quad(at(t0, off), at(t1, off), th), COLS[ck], sh=0.35, shade=th > 1.0)
    if w["mag"]:
        a0, a1, ln, sk = w["mag"]
        L.part("poly", [at(a0, 0.7), at(a1, 0.7), at(a1 + sk, ln), at(a0 + sk, ln + 0.2)], w.get("mag_col", shade(COLS["metal"], 0.85)), sh=0.3)
    _gun_extras(L, at, w)
    # pistol grip
    gc = w.get("grip", (50, 46, 42))
    if name == "rv44":
        L.part("poly", [at(-1.0, 0.2), at(0.4, 0.5), at(-0.3, 1.9), at(-1.7, 1.8)], gc, sh=0.3)
    elif gc:
        L.part("poly", [at(-0.2, 0.6), at(0.8, 0.6), at(0.6, 2.4), at(-0.5, 2.2)], gc, sh=0.3)
    L.finish()
    return to_img(L)


def icon_generic(id_, cw, ch):
    c = S.Ctx(2, 1, OUTLINE, True)
    W_, H_ = cw * 8, ch * 8  # logical (s=2)
    L = Fixed(c, W_, H_)
    cx, cy = W_ / 2, H_ / 2
    P = L.part
    if id_.startswith("a_"):
        cols = {"a_9x18": ((196, 160, 70), (150, 120, 60)), "a_9x19": ((200, 170, 80), (120, 120, 120)),
                "a_762x39": ((190, 150, 60), (140, 100, 50)), "a_12ga": ((180, 40, 34), (200, 170, 80)),
                "a_762x54": ((176, 140, 64), (90, 120, 70)), "a_11mm": ((204, 176, 96), (150, 84, 60)),
                "a_545x39": ((110, 124, 92), (150, 96, 60)), "a_9x39": ((150, 120, 70), (44, 46, 52))}
        brass, tip = cols[id_]
        for i, dx in enumerate([-2.2, 0, 2.2]):
            if id_ == "a_12ga":
                P("rrect", (cx + dx - 1.0, cy - 2.6, cx + dx + 1.0, cy + 2.4, 0.4), brass, sh=0.3)
                P("rect", (cx + dx - 1.0, cy + 1.2, cx + dx + 1.0, cy + 2.4), tip, shade=False)
            elif id_ == "a_11mm":    # short and fat
                P("rrect", (cx + dx - 1.0, cy - 0.4, cx + dx + 1.0, cy + 2.8, 0.2), brass, sh=0.3)
                P("ellipse", (cx + dx - 1.0, cy - 2.0, cx + dx + 1.0, cy + 0.6), tip, sh=0.3)
            elif id_ == "a_545x39":    # thin and long
                P("rrect", (cx + dx - 0.7, cy - 0.8, cx + dx + 0.7, cy + 3.0, 0.2), brass, sh=0.3)
                P("poly", [(cx + dx - 0.6, cy - 0.8), (cx + dx, cy - 3.1), (cx + dx + 0.6, cy - 0.8)], tip, sh=0.3)
            else:
                P("rrect", (cx + dx - 0.8, cy - 1.2, cx + dx + 0.8, cy + 2.8, 0.2), brass, sh=0.3)
                P("ellipse", (cx + dx - 0.8, cy - 3.2, cx + dx + 0.8, cy - 0.6), tip, sh=0.3)
    elif id_ == "bandage":
        P("circle", (cx, cy, 3.0), (226, 222, 206), sh=0.25)
        P("circle", (cx, cy, 1.1), (180, 176, 160), shade=False)
        P("rect", (cx + 1.5, cy + 0.5, cx + 3.6, cy + 2.2), (226, 222, 206), shade=False)
    elif id_ == "medkit":
        P("rrect", (1.5, 1.6, W_ - 1.5, H_ - 1.2, 0.8), (64, 118, 74), sh=0.25)
        P("rect", (cx - 0.7, cy - 2.2, cx + 0.7, cy + 2.4), (230, 230, 220), shade=False)
        P("rect", (cx - 2.4, cy - 0.5, cx + 2.4, cy + 0.9), (230, 230, 220), shade=False)
        P("rect", (cx - 1.5, 0.8, cx + 1.5, 1.8), (40, 40, 40), shade=False)
    elif id_ == "splint":
        P("rect", (cx - 2.2, 1.5, cx - 0.6, H_ - 1.5), (150, 112, 66), sh=0.3)
        P("rect", (cx + 0.6, 1.5, cx + 2.2, H_ - 1.5), (150, 112, 66), sh=0.3)
        for y in (4, 8, 12):
            P("rect", (cx - 2.6, y, cx + 2.6, y + 1.2), (214, 208, 190), shade=False)
    elif id_ == "antirad":
        P("line", [(1.8, H_ - 1.8), (W_ - 2.2, 2.2)], (220, 200, 60), width=1.6)
        P("line", [(W_ - 2.5, 2.5), (W_ - 1.2, 1.2)], (170, 170, 170), width=0.4, shade=False)
        P("rect", (2.6, H_ - 4.0, 4.0, H_ - 2.6), (60, 60, 60), shade=False)
    elif id_ == "painkiller":
        P("rrect", (cx - 2.0, cy - 1.8, cx + 2.0, cy + 3.2, 0.6), (210, 140, 60), sh=0.3)
        P("rect", (cx - 2.3, cy - 3.2, cx + 2.3, cy - 1.6), (230, 230, 226), sh=0.3)
        P("rect", (cx - 1.4, cy, cx + 1.4, cy + 1.6), (240, 236, 220), shade=False)
    elif id_ == "canned_meat":
        P("rrect", (cx - 3, cy - 1.5, cx + 3, cy + 3.2, 0.8), (150, 152, 156), sh=0.3, light=(1, 0))
        P("ellipse", (cx - 3, cy - 3.0, cx + 3, cy), (180, 182, 186), sh=0.2)
        P("rect", (cx - 3, cy + 0.2, cx + 3, cy + 1.8), (170, 60, 40), shade=False)
    elif id_ == "crackers":
        P("rrect", (1.2, 2.0, W_ - 1.2, H_ - 1.6, 0.6), (196, 160, 90), sh=0.25)
        P("rect", (2.4, 3.4, W_ - 2.4, 5.2), (120, 70, 40), shade=False)
    elif id_ in ("water", "kvass", "vodka"):
        col = {"water": (110, 160, 200), "kvass": (120, 70, 36), "vodka": (210, 220, 224)}[id_]
        P("rrect", (cx - 2.4, 4.0, cx + 2.4, H_ - 1.0, 1.0), col, sh=0.3, light=(1, 0))
        P("rect", (cx - 1.0, 1.0, cx + 1.0, 4.2), shade(col, 0.9), sh=0.3)
        P("rect", (cx - 1.2, 0.5, cx + 1.2, 1.6), (60, 120, 70) if id_ != "kvass" else (200, 170, 60), shade=False)
        P("rect", (cx - 2.4, 8.0, cx + 2.4, 11.0), (230, 226, 210) if id_ != "kvass" else (210, 170, 80), shade=False)
    elif id_ == "scrap":
        P("poly", [(1.5, 5.5), (4, 1.5), (6.5, 3), (5.5, 6.5)], (120, 116, 110), sh=0.3)
        P("poly", [(2.5, 6.5), (6.8, 5.0), (6.5, 7.0)], (140, 76, 44), sh=0.3)
    elif id_ == "wires":
        for r in (3.0, 2.0):
            P("circle", (cx, cy, r), (190, 110, 60), sh=0.3)
        P("circle", (cx, cy, 1.0), (40, 30, 26), shade=False)
    elif id_ == "battery":
        P("rrect", (cx - 2.0, 1.8, cx + 2.0, H_ - 1.2, 0.5), (60, 64, 70), sh=0.3, light=(1, 0))
        P("rect", (cx - 2.0, 4.0, cx + 2.0, 6.0), (210, 170, 50), shade=False)
        P("rect", (cx - 0.7, 1.0, cx + 0.7, 1.8), (200, 200, 200), shade=False)
    elif id_ == "radio_parts":
        P("rect", (1.5, 1.5, W_ - 1.5, H_ - 1.5), (50, 110, 70), sh=0.2)
        for x in range(3, int(W_) - 2, 3):
            P("rect", (x, 3, x + 1.4, 4.4), (30, 30, 30), shade=False)
        P("circle", (W_ - 4, H_ - 3.5, 1.2), (190, 150, 60), shade=False)
    elif id_ == "gold_chain":
        for k in range(7):
            a = k / 7 * 6.28
            P("circle", (cx + math.cos(a) * 2.4, cy + math.sin(a) * 2.0, 0.8), (230, 190, 70), sh=0.3)
    elif id_ == "old_watch":
        P("circle", (cx, cy + 0.4, 2.8), (200, 170, 80), sh=0.3)
        P("circle", (cx, cy + 0.4, 2.0), (230, 224, 206), shade=False)
        P("line", [(cx, cy + 0.4), (cx, cy - 1.0)], (30, 30, 30), width=0.3, shade=False)
        P("rect", (cx - 0.5, cy - 3.6, cx + 0.5, cy - 2.4), (200, 170, 80), shade=False)
    elif id_ == "cigarettes":
        P("rrect", (cx - 2.6, 1.5, cx + 2.6, H_ - 1.2, 0.4), (200, 196, 186), sh=0.25)
        P("rect", (cx - 2.6, 1.5, cx + 2.6, 3.5), (150, 40, 36), shade=False)
    elif id_ == "gas_filter":
        P("rrect", (cx - 2.8, cy - 2.4, cx + 2.8, cy + 3.0, 1.2), (80, 88, 64), sh=0.3)
        P("circle", (cx, cy + 0.3, 1.2), (40, 42, 36), shade=False)
    elif id_ == "documents":
        P("rect", (1.5, 1.5, W_ - 1.5, H_ - 1.0), (190, 170, 120), sh=0.2)
        P("rect", (2.5, 1.0, 6.0, 2.0), (190, 170, 120), shade=False)
        P("rect", (W_ / 2 - 2, 4, W_ / 2 + 2, 5.2), (160, 40, 34), shade=False)
    elif id_ == "hound_fang":
        P("poly", [(cx - 1.8, 1.8), (cx + 1.8, 1.8), (cx + 0.3, H_ - 1.4)], (230, 220, 196), sh=0.3)
        P("rect", (cx - 1.8, 1.4, cx + 1.8, 2.6), (150, 90, 80), shade=False)
    elif id_.startswith("vest"):
        col = (82, 92, 66) if id_ == "vest_light" else (60, 66, 70)
        P("rrect", (3, 3, W_ - 3, H_ - 2, 2.0), col, sh=0.2)
        P("rect", (W_ / 2 - 3, 1.5, W_ / 2 + 3, 5), (0, 0, 0), shade=False)
        L.a[int(1.5 * 2):int(5 * 2), int((W_ / 2 - 3) * 2):int((W_ / 2 + 3) * 2)] = 0
        for k in range(3):
            P("rrect", (5 + k * 4.4, H_ - 9, 8.5 + k * 4.4, H_ - 4, 0.6), shade(col, 0.8), sh=0.3)
        if id_ == "vest_heavy":
            P("rect", (5, 7, W_ - 5, 11), shade(col, 1.2), sh=0.3)
    elif id_.startswith("bag"):
        col = (104, 80, 52) if id_ == "bag_small" else (70, 90, 110)
        P("rrect", (3, 4, W_ - 3, H_ - 1.5, 2.5), col, sh=0.22)
        P("ellipse", (4, 1.0, W_ - 4, 6.0), (84, 92, 98), sh=0.3)
        P("rrect", (6, H_ / 2, W_ - 6, H_ - 4, 1.2), shade(col, 0.82), sh=0.3)
    elif id_ == "gunpowder":
        P("rrect", (cx - 3.0, cy - 2.2, cx + 3.0, cy + 3.4, 0.8), (70, 74, 66), sh=0.3, light=(1, 0))
        P("ellipse", (cx - 3.0, cy - 3.6, cx + 3.0, cy - 1.0), (96, 100, 90), sh=0.2)
        P("rect", (cx - 3.0, cy - 0.2, cx + 3.0, cy + 1.8), (196, 60, 40), shade=False)
        P("circle", (cx, cy + 0.8, 0.6), (230, 210, 120), shade=False)
    elif id_ == "cloth":
        P("rrect", (1.5, cy - 0.6, W_ - 1.5, H_ - 1.5, 0.6), (150, 134, 104), sh=0.3)
        P("rrect", (2.0, cy - 2.8, W_ - 2.0, cy + 0.4, 0.6), (172, 156, 120), sh=0.3)
        P("line", [(2.5, cy - 1.2), (W_ - 2.5, cy - 1.2)], (120, 104, 80), width=0.3, shade=False)
    elif id_ == "tools":
        P("line", [(2.5, H_ - 2.2), (W_ * 0.55, 2.6)], (150, 154, 160), width=1.4)
        P("circle", (W_ * 0.55 + 0.6, 2.4, 1.6), (150, 154, 160), sh=0.3)
        P("circle", (W_ * 0.55 + 1.0, 2.0, 0.7), (0, 0, 0), shade=False)
        P("line", [(W_ * 0.6, H_ - 2.0), (W_ - 2.5, 3.0)], (110, 112, 118), width=0.7)
        P("rrect", (W_ * 0.56, H_ - 4.6, W_ * 0.56 + 3.0, H_ - 1.2, 0.6), (190, 80, 50), sh=0.3)
    elif id_ == "relay_module":
        P("rect", (1.5, 2.0, W_ - 1.5, H_ - 1.5), (40, 92, 70), sh=0.2)
        P("rect", (2.5, 3.0, 5.0, 5.5), (30, 30, 34), shade=False)
        P("rect", (W_ - 5.0, 3.0, W_ - 2.5, 4.2), (200, 170, 70), shade=False)
        P("rect", (W_ - 5.0, 5.0, W_ - 2.5, 6.2), (200, 170, 70), shade=False)
        P("line", [(cx, 2.0), (cx, 0.4)], (170, 170, 176), width=0.5, shade=False)
        P("circle", (cx - 2.0, H_ - 3.5, 0.8), (210, 70, 50), shade=False)
    elif id_ == "drop_manifest":
        P("rect", (2.0, 1.2, W_ - 2.0, H_ - 1.0), (226, 220, 200), sh=0.15)
        for y in (3.6, 5.2, 6.8):
            P("line", [(3.0, y), (W_ - 3.0, y)], (120, 116, 106), width=0.3, shade=False)
        P("circle", (W_ - 4.4, H_ - 3.4, 1.4), (190, 50, 40), shade=False)
        P("rect", (2.0, 1.2, W_ - 2.0, 2.2), (236, 140, 50), shade=False)
    elif id_ == "grenade":
        P("ellipse", (cx - 2.8, cy - 1.8, cx + 2.8, cy + 3.6), (84, 96, 58), sh=0.35)
        for yy in (cy - 0.2, cy + 1.6):
            P("line", [(cx - 2.6, yy), (cx + 2.6, yy)], (60, 70, 40), width=0.35, shade=False)
        P("line", [(cx, cy - 1.8), (cx, cy + 3.4)], (60, 70, 40), width=0.35, shade=False)
        P("rect", (cx - 1.0, cy - 3.0, cx + 1.0, cy - 1.6), (150, 150, 150), sh=0.2)
        P("line", [(cx + 0.8, cy - 2.6), (cx + 3.0, cy - 0.6)], (170, 170, 170), width=0.5, shade=False)
        P("circle", (cx - 2.0, cy - 3.0, 0.9), (190, 190, 190), shade=False)
        P("circle", (cx - 2.0, cy - 3.0, 0.45), (0, 0, 0), shade=False)
    elif id_ == "signal_flare":
        P("rrect", (cx - 1.4, 2.6, cx + 1.4, H_ - 1.4, 0.4), (204, 52, 40), sh=0.3)
        P("rect", (cx - 1.7, 1.2, cx + 1.7, 3.0), (64, 64, 68), sh=0.2)
        P("rect", (cx - 1.4, cy - 0.3, cx + 1.4, cy + 0.9), (232, 222, 200), shade=False)
        P("line", [(cx + 1.6, 1.6), (cx + 3.0, 0.6)], (240, 180, 80), width=0.5, shade=False)
    elif id_ == "waybill":
        P("rect", (2.0, 1.5, W_ - 2.0, H_ - 1.5), (208, 198, 170), sh=0.2)
        for k in range(3):
            P("rect", (3.5, 4.0 + k * 2.6, W_ - 3.5, 4.7 + k * 2.6), (128, 116, 100), shade=False)
        P("rect", (W_ - 7.0, H_ - 5.6, W_ - 3.4, H_ - 2.6), (156, 44, 38), shade=False)
    elif id_ == "rad_sample":
        P("rrect", (cx - 2.8, 2.6, cx + 2.8, H_ - 1.4, 0.5), (168, 182, 176), sh=0.25)
        P("rect", (cx - 2.2, H_ - 5.4, cx + 2.2, H_ - 2.0), (150, 172, 58), shade=False)
        P("circle", (cx - 0.8, H_ - 3.6, 0.5), (220, 250, 120), shade=False)
        P("rect", (cx - 3.2, 1.4, cx + 3.2, 2.9), (70, 72, 70), sh=0.25)
        P("circle", (cx + 0.2, cy - 0.6, 1.1), (226, 196, 46), shade=False)
    elif id_ == "key_tunnel":
        # square iron bow, blued steel
        P("rect", (cx - 3.4, cy - 3.0, cx - 0.2, cy + 0.2), (140, 156, 170), sh=0.3)
        P("rect", (cx - 2.4, cy - 2.0, cx - 1.2, cy - 0.8), (0, 0, 0), shade=False)
        P("line", [(cx - 0.4, cy), (cx + 3.0, cy + 2.6)], (140, 156, 170), width=0.9)
        P("line", [(cx + 1.4, cy + 1.2), (cx + 2.4, cy + 0.2)], (140, 156, 170), width=0.7)
    elif id_ == "key_sawmill":
        P("circle", (cx - 1.6, cy - 1.2, 1.6), (200, 170, 80), sh=0.3)
        P("circle", (cx - 1.6, cy - 1.2, 0.6), (0, 0, 0), shade=False)
        P("line", [(cx - 0.4, cy), (cx + 3.0, cy + 2.6)], (200, 170, 80), width=0.9)
    elif id_ == "suit_haz":
        P("rrect", (5, 8, W_ - 5, H_ - 2, 2), (196, 190, 150), sh=0.25)      # pale rubberised suit
        P("rrect", (2.2, 9, 6, 18, 1.4), (182, 176, 138), sh=0.3)
        P("rrect", (W_ - 6, 9, W_ - 2.2, 18, 1.4), (182, 176, 138), sh=0.3)
        P("ellipse", (cx - 4.6, 1.2, cx + 4.6, 10.4), (196, 190, 150), sh=0.25)
        P("rrect", (cx - 3.0, 3.6, cx + 3.0, 7.6, 1.2), (60, 84, 92), sh=0.35)
        P("line", [(cx - 2.0, 4.6), (cx + 0.2, 4.4)], (170, 206, 210), width=0.4, shade=False)
        P("rect", (cx - 0.4, 10.4, cx + 0.4, H_ - 3), (150, 144, 110), shade=False)
        P("circle", (cx + 3.4, 13.4, 1.3), (214, 172, 44), shade=False)
        P("circle", (cx + 3.4, 13.4, 0.45), (40, 36, 24), shade=False)
    elif id_ == "vest_plate":
        P("rrect", (3, 3.2, W_ - 3, H_ - 2, 1.6), (70, 74, 64), sh=0.25)
        P("rect", (5.2, 1.2, 7.8, 5), (58, 62, 54), sh=0.3)
        P("rect", (W_ - 7.8, 1.2, W_ - 5.2, 5), (58, 62, 54), sh=0.3)
        P("rrect", (6.2, 6, W_ - 6.2, 14, 0.8), (126, 130, 120), sh=0.28)      # ceramic plate
        P("line", [(8, 8), (12, 12)], (150, 154, 144), width=0.4, shade=False)
        for k in range(3):
            P("rrect", (5.0 + k * 5.0, 15.6, 8.8 + k * 5.0, 20.4, 0.6), (58, 62, 54), sh=0.3)
    elif id_ == "mut_tissue":
        P("rrect", (cx - 2.4, 1.6, cx + 2.4, H_ - 0.9, 0.9), (126, 150, 140), sh=0.3, light=(1, 0))
        P("ellipse", (cx - 1.7, 3.4, cx + 1.6, 6.6), (170, 70, 78), sh=0.3)
        P("rect", (cx - 2.5, 0.8, cx + 2.5, 2.2), (70, 74, 76), shade=False)
    elif id_ == "mut_gland":
        P("ellipse", (cx - 3.0, cy - 1.8, cx + 1.6, cy + 2.8), (176, 92, 120), sh=0.35)
        P("ellipse", (cx - 0.4, cy - 2.8, cx + 3.0, cy + 1.0), (204, 190, 96), sh=0.35)
        P("circle", (cx + 1.5, cy - 1.2, 0.5), (250, 246, 190), shade=False)
    elif id_ == "brute_heart":
        P("ellipse", (2.0, 3.4, 10.4, 13.6), (138, 44, 46), sh=0.35)
        P("ellipse", (6.0, 2.8, 14.2, 12.2), (156, 54, 52), sh=0.35)
        P("rrect", (5.2, 0.8, 7.6, 5.0, 0.6), (112, 36, 44), sh=0.3)
        P("rrect", (9.0, 1.4, 11.0, 5.0, 0.6), (112, 36, 44), sh=0.3)
        for (px_, py_) in ((6.0, 9.0), (10.2, 7.2), (9.0, 10.6)):
            P("circle", (px_, py_, 0.7), (206, 214, 96), shade=False)
    elif id_ == "lab_card":
        P("rrect", (1.0, 2.2, W_ - 1.0, H_ - 1.8, 0.5), (206, 210, 208), sh=0.2)
        P("rect", (1.0, 2.9, W_ - 1.0, 3.9), (56, 110, 150), shade=False)
        P("rect", (1.8, 4.4, 3.4, 5.6), (120, 96, 80), shade=False)
        P("rect", (4.2, 4.6, 6.6, 5.0), (90, 94, 98), shade=False)
    elif id_ == "lab_data":
        P("rrect", (1.4, 1.4, W_ - 1.4, H_ - 1.2, 0.4), (44, 48, 56), sh=0.25)
        P("rect", (2.4, 1.4, 5.4, 3.2), (150, 156, 160), shade=False)
        P("rect", (2.2, 4.2, W_ - 2.2, 6.2), (214, 208, 180), shade=False)
        P("rect", (2.6, 4.9, 5.0, 5.3), (170, 60, 44), shade=False)
    elif id_ == "tower_core":
        P("rrect", (1.4, 1.6, W_ - 1.4, H_ - 1.4, 1.0), (96, 102, 108), sh=0.3)
        P("rrect", (4.0, 2.6, W_ - 4.0, H_ - 2.4, 0.6), (30, 60, 66), shade=False)
        P("rect", (5.0, 3.6, W_ - 5.0, 4.4), (140, 236, 220), shade=False)
        P("rect", (0.8, 2.6, 2.2, H_ - 2.4), (190, 150, 60), shade=False)
        P("rect", (W_ - 2.2, 2.6, W_ - 0.8, H_ - 2.4), (190, 150, 60), shade=False)
    elif id_ == "gate_key":
        P("rrect", (cx - 2.6, 0.9, cx + 1.6, 3.6, 0.6), (176, 60, 40), sh=0.3)      # red dispatcher's tag
        P("circle", (cx - 1.7, 1.8, 0.4), (30, 20, 18), shade=False)
        P("line", [(cx, 3.4), (cx + 0.6, H_ - 1.0)], (170, 170, 174), width=0.9)
        P("line", [(cx + 0.4, H_ - 1.6), (cx + 2.2, H_ - 1.8)], (170, 170, 174), width=0.7)
        P("line", [(cx + 0.3, H_ - 3.0), (cx + 1.8, H_ - 3.2)], (170, 170, 174), width=0.6)
    elif id_ == "route_map":
        P("poly", [(1.0, 2.0), (5.4, 1.2), (10.6, 2.2), (15.0, 1.4), (15.0, 6.4), (10.6, 7.0), (5.4, 6.2), (1.0, 6.8)], (206, 194, 156), sh=0.2)
        P("line", [(2.2, 5.6), (5.6, 3.6), (9.2, 5.0), (13.6, 2.8)], (168, 52, 40), width=0.5, shade=False)
        P("circle", (13.4, 2.9, 0.6), (40, 40, 44), shade=False)
        P("line", [(5.4, 1.4), (5.4, 6.2)], (160, 148, 114), width=0.25, shade=False)
        P("line", [(10.6, 2.2), (10.6, 6.8)], (160, 148, 114), width=0.25, shade=False)
    elif id_ == "serum":
        P("rrect", (cx - 1.4, 2.4, cx + 1.4, H_ - 0.8, 0.5), (170, 214, 206), sh=0.3, light=(1, 0))
        P("rect", (cx - 1.4, 4.6, cx + 1.4, H_ - 1.2), (70, 190, 168), shade=False)
        P("rect", (cx - 1.0, 0.8, cx + 1.0, 2.6), (190, 190, 194), sh=0.3)
    elif id_ == "microscope":
        P("rrect", (3.0, 12.4, 13.0, 14.8, 0.6), (64, 66, 72), sh=0.3)
        P("line", [(10.6, 12.4), (11.8, 8.0), (9.6, 4.6)], (84, 88, 94), width=1.6)
        P("line", [(5.6, 2.2), (9.0, 8.6)], (196, 198, 196), width=1.9)
        P("rect", (4.6, 10.0, 10.0, 10.9), (110, 114, 118), shade=False)
        P("circle", (5.4, 2.0, 0.9), (40, 42, 46), shade=False)
    elif id_ == "silver_fork":
        P("line", [(1.6, H_ - 1.4), (5.0, 3.6)], (206, 210, 214), width=0.8)
        for dx in (-0.9, 0.0, 0.9):
            P("line", [(5.0 + dx * 0.8, 3.6 + dx * 0.5), (6.0 + dx * 0.8, 1.4 + dx * 0.5)], (206, 210, 214), width=0.45, shade=False)
    elif id_ == "icon_frame":
        P("rrect", (2.0, 1.4, 14.0, 14.8, 0.6), (176, 134, 58), sh=0.3)
        P("rect", (3.8, 3.2, 12.2, 13.0), (92, 60, 40), shade=False)
        P("circle", (8.0, 6.6, 2.4), (214, 176, 84), shade=False)
        P("circle", (8.0, 6.8, 1.5), (186, 144, 112), shade=False)
        P("poly", [(4.8, 13.0), (6.6, 8.8), (9.4, 8.8), (11.2, 13.0)], (128, 44, 40), shade=False)
    elif id_ == "coffee":
        P("rrect", (cx - 2.4, 1.8, cx + 2.4, H_ - 0.9, 0.6), (112, 70, 44), sh=0.3, light=(1, 0))
        P("rect", (cx - 2.6, 1.0, cx + 2.6, 2.4), (188, 160, 90), shade=False)
        P("ellipse", (cx - 1.2, 3.8, cx + 1.2, 6.0), (222, 206, 172), shade=False)
    elif id_ == "chocolate":
        P("poly", [(1.2, 2.6), (6.4, 1.4), (7.0, 5.2), (1.8, 6.6)], (92, 54, 38), sh=0.3)
        P("poly", [(1.2, 2.6), (4.0, 1.95), (4.6, 5.85), (1.8, 6.6)], (176, 48, 48), shade=False)
        P("line", [(5.2, 1.9), (5.8, 5.3)], (64, 36, 26), width=0.3, shade=False)
    elif id_ == "med_records":
        P("poly", [(1.4, 1.8), (6.0, 1.4), (6.6, 2.4), (14.6, 2.2), (14.6, 7.0), (1.4, 7.0)], (190, 170, 120), sh=0.2)
        P("rect", (3.0, 3.4, 13.0, 6.2), (228, 224, 210), shade=False)
        P("rect", (7.4, 3.8, 8.4, 5.8), (176, 52, 44), shade=False)
        P("rect", (6.4, 4.4, 9.4, 5.2), (176, 52, 44), shade=False)
    elif id_ == "fuse":
        P("rrect", (cx - 1.3, 2.0, cx + 1.3, H_ - 2.0, 0.3), (222, 216, 200), sh=0.3, light=(1, 0))
        P("rect", (cx - 1.6, 0.9, cx + 1.6, 2.4), (176, 150, 84), shade=False)
        P("rect", (cx - 1.6, H_ - 2.4, cx + 1.6, H_ - 0.9), (176, 150, 84), shade=False)
    elif id_ == "power_cell":
        P("rrect", (cx - 2.6, 2.4, cx + 2.6, H_ - 0.9, 0.7), (70, 78, 70), sh=0.3, light=(1, 0))
        P("rect", (cx - 1.4, 0.9, cx - 0.4, 2.6), (190, 160, 70), shade=False)
        P("rect", (cx + 0.6, 0.9, cx + 1.6, 2.6), (170, 60, 46), shade=False)
        P("rect", (cx - 2.6, 6.0, cx + 2.6, 9.4), (214, 176, 56), shade=False)
        P("poly", [(cx + 0.5, 6.3), (cx - 1.0, 8.0), (cx - 0.1, 8.0), (cx - 0.5, 9.2), (cx + 1.0, 7.4), (cx + 0.1, 7.4)], (30, 30, 30), shade=False)
    elif id_ == "dog_tag":
        P("line", [(2.0, 1.0), (4.0, 3.2), (6.2, 0.8)], (140, 142, 146), width=0.35, shade=False)
        P("rrect", (2.2, 2.8, 5.8, 7.2, 1.2), (176, 180, 184), sh=0.3)
        P("line", [(3.0, 4.6), (5.0, 4.6)], (90, 94, 98), width=0.3, shade=False)
        P("line", [(3.0, 5.6), (4.6, 5.6)], (90, 94, 98), width=0.3, shade=False)
    elif id_ == "town_key":
        P("circle", (cx - 1.4, cy - 1.4, 1.7), (150, 154, 158), width=0.8)
        for (ex_, ey_) in ((2.8, 1.4), (1.4, 2.8)):
            P("line", [(cx - 0.6, cy - 0.4), (cx + ex_, cy + ey_)], (176, 150, 84) if ex_ > 2 else (150, 154, 158), width=0.7)
    L.finish()
    return to_img(L)


def gen_icons():
    for id_, (cw, ch) in ICON_SIZES.items():
        if id_ in WEAPONS:
            im = icon_weapon(id_, cw, ch)
        else:
            im = icon_generic(id_, cw, ch)
        # pad/crop to exact cell size
        out = Image.new("RGBA", (cw * 16, ch * 16), (0, 0, 0, 0))
        ox = (out.width - im.width) // 2
        oy = (out.height - im.height) // 2
        out.alpha_composite(im, (max(0, ox), max(0, oy)))
        save("icon_" + id_, out)


# =================================================================== weapon attachments
# Each draws itself around its anchor (0,0) in gun space: t along the barrel (+ = forward), o perpendicular (+ = down).
# "len" = how far a muzzle device moves the muzzle forward (logical units).
def _att_opt_rd(L, at):
    L.part("rect", (*at(-0.6, -0.95), *at(0.8, -0.35)), (30, 30, 32), shade=False)
    L.part("rrect", (*at(-0.9, -2.4), *at(1.0, -0.8), 0.3), (50, 52, 56), sh=0.35)
    L.part("circle", (*at(1.0, -1.6), 0.38), (230, 64, 52), shade=False)


def _att_opt_4x(L, at):
    L.part("rect", (*at(-0.9, -1.1), *at(0.9, -0.4)), (30, 30, 32), shade=False)
    L.part("poly", S.quad(at(-2.2, -1.9), at(2.0, -1.9), 1.2), (34, 36, 40), sh=0.35)
    L.part("poly", S.quad(at(1.6, -1.9), at(2.7, -1.9), 1.7), (40, 42, 46), sh=0.35)
    L.part("poly", S.quad(at(-2.6, -1.9), at(-1.9, -1.9), 1.4), (40, 42, 46), sh=0.35)
    L.part("circle", (*at(2.7, -1.9), 0.45), (120, 176, 196), shade=False)


def _att_muz_sup9(L, at):
    L.part("poly", S.quad(at(0, 0), at(3.2, 0), 1.5), (32, 33, 36), sh=0.35)
    L.part("line", [at(0.5, -0.7), at(0.5, 0.7)], (64, 66, 70), width=0.4, shade=False)


def _att_muz_sup762(L, at):
    L.part("poly", S.quad(at(0, 0), at(4.2, 0), 1.8), (36, 38, 40), sh=0.35)
    L.part("line", [at(0.6, -0.85), at(0.6, 0.85)], (70, 72, 76), width=0.4, shade=False)
    L.part("line", [at(3.6, -0.85), at(3.6, 0.85)], (70, 72, 76), width=0.4, shade=False)


def _att_muz_brake(L, at):
    L.part("poly", S.quad(at(0, 0), at(1.5, 0), 1.3), (62, 62, 66), sh=0.35)
    L.part("rect", (*at(0.5, -0.65), *at(0.7, -0.2)), (18, 18, 20), shade=False)
    L.part("rect", (*at(1.0, -0.65), *at(1.2, -0.2)), (18, 18, 20), shade=False)


def _att_muz_choke(L, at):
    L.part("poly", S.quad(at(0, 0), at(1.1, 0), 1.15), (84, 84, 86), sh=0.35)


def _att_grip_v(L, at):
    L.part("rrect", (*at(-0.6, -0.1), *at(0.6, 2.9), 0.3), (44, 44, 46), sh=0.35)


def _att_grip_a(L, at):
    L.part("poly", [at(-1.3, -0.1), at(1.1, -0.1), at(0.3, 1.7), at(-0.7, 1.7)], (56, 52, 46), sh=0.35)


def _att_mag_kr45(L, at):
    L.part("poly", [at(0, -0.1), at(1.6, -0.1), at(2.5, 2.4), at(3.8, 4.3), at(2.3, 5.0), at(1.0, 2.7)], (48, 48, 52), sh=0.3)
    L.part("line", [at(1.2, 2.2), at(2.4, 4.4)], (70, 70, 74), width=0.3, shade=False)


def _att_mag_vsk50(L, at):
    L.part("rect", (*at(-0.1, -0.1), *at(1.3, 1.0)), (44, 44, 48), shade=False)
    L.part("circle", (*at(0.6, 2.6), 2.1), (52, 54, 58), sh=0.35)
    L.part("circle", (*at(0.6, 2.6), 0.7), (36, 36, 40), shade=False)


def _att_mag_pm12(L, at):
    L.part("rect", (*at(-0.3, -0.1), *at(0.9, 2.5)), (42, 42, 46), sh=0.3)
    L.part("rect", (*at(-0.5, 2.3), *at(1.1, 2.9)), (30, 30, 32), shade=False)


def _att_mag_tube(L, at):
    L.part("poly", S.quad(at(-0.2, 0), at(2.8, 0), 0.85), (40, 40, 44), sh=0.3)
    L.part("circle", (*at(2.8, 0), 0.5), (56, 56, 60), shade=False)


def _att_mag_mr10(L, at):
    L.part("poly", [at(0, -0.1), at(1.9, -0.1), at(2.2, 2.7), at(0.2, 2.9)], (46, 46, 50), sh=0.3)


def _att_stock_tac(L, at):
    L.part("poly", [at(0.2, -0.95), at(0.2, 0.95), at(-2.4, 1.0), at(-4.4, 1.5), at(-5.2, 1.5), at(-5.2, -1.05),
                    at(-4.4, -1.05), at(-2.4, -0.45)], (44, 46, 42), sh=0.35)
    L.part("rect", (*at(-5.5, -1.05), *at(-5.1, 1.5)), (22, 22, 24), shade=False)


def _att_opt_6x(L, at):
    L.part("rect", (*at(-1.2, -1.1), *at(1.2, -0.4)), (30, 30, 32), shade=False)
    L.part("poly", S.quad(at(-2.8, -2.0), at(2.6, -2.0), 1.15), (46, 48, 44), sh=0.35)
    L.part("poly", S.quad(at(2.2, -2.0), at(4.0, -2.0), 1.9), (52, 54, 50), sh=0.35)
    L.part("poly", S.quad(at(-3.6, -2.0), at(-2.6, -2.0), 1.5), (52, 54, 50), sh=0.35)
    L.part("rect", (*at(-0.4, -3.2), *at(0.5, -2.5)), (70, 72, 68), shade=False)
    L.part("circle", (*at(4.0, -2.0), 0.5), (214, 170, 96), shade=False)


def _att_muz_sup545(L, at):
    L.part("poly", S.quad(at(0, 0), at(3.8, 0), 1.6), (40, 42, 44), sh=0.35)
    for t in (0.5, 1.7, 2.9):
        L.part("line", [at(t, -0.75), at(t, 0.75)], (66, 68, 72), width=0.35, shade=False)


def _att_mag_kr5_45(L, at):
    L.part("poly", [at(0, -0.1), at(1.4, -0.1), at(2.1, 2.2), at(3.5, 4.2), at(2.1, 4.9), at(0.8, 2.6)], (158, 88, 46), sh=0.3)
    L.part("line", [at(1.0, 2.0), at(2.2, 4.2)], (190, 116, 68), width=0.3, shade=False)


def _att_mag_bk71(L, at):
    L.part("rect", (*at(-0.1, -0.1), *at(1.3, 1.0)), (44, 44, 48), shade=False)
    L.part("circle", (*at(0.6, 2.7), 2.3), (66, 66, 62), sh=0.35)
    L.part("circle", (*at(0.6, 2.7), 1.3), (50, 50, 48), shade=False)
    L.part("line", [at(0.6, 2.7), at(0.6, 1.2)], (90, 90, 86), width=0.35, shade=False)


def _att_mag_dr20(L, at):
    L.part("poly", [at(0, -0.1), at(1.5, -0.1), at(2.0, 3.8), at(0.4, 4.1)], (48, 48, 52), sh=0.3)
    L.part("line", [at(0.7, 1.0), at(1.1, 3.4)], (72, 72, 76), width=0.3, shade=False)


def _att_mag_vk30(L, at):
    L.part("poly", [at(0, -0.1), at(1.5, -0.1), at(2.0, 2.4), at(2.9, 4.2), at(1.5, 4.8), at(0.5, 2.6)], (56, 58, 50), sh=0.3)


def _att_grip_bi(L, at):
    L.part("rect", (*at(-0.6, -0.2), *at(0.7, 0.5)), (44, 46, 48), shade=False)
    L.part("line", [at(-0.2, 0.3), at(-1.4, 3.4)], (66, 68, 72), width=0.55)
    L.part("line", [at(0.3, 0.3), at(1.7, 3.5)], (84, 86, 90), width=0.55)


def _att_load_rv(L, at):
    L.part("circle", (*at(0.0, 0.0), 0.95), (128, 132, 138), sh=0.35)
    for k in range(6):
        a = k / 6 * 2 * math.pi
        L.part("circle", (*at(math.cos(a) * 0.55, math.sin(a) * 0.55), 0.2), (206, 176, 96), shade=False)


ATTS = {
    "opt_6x": (_att_opt_6x, (2, 1), 0.0), "muz_sup545": (_att_muz_sup545, (2, 1), 3.8), "mag_kr5_45": (_att_mag_kr5_45, (1, 2), 0.0),
    "mag_bk71": (_att_mag_bk71, (1, 1), 0.0), "mag_dr20": (_att_mag_dr20, (1, 1), 0.0), "mag_vk30": (_att_mag_vk30, (1, 1), 0.0),
    "grip_bi": (_att_grip_bi, (1, 1), 0.0), "load_rv": (_att_load_rv, (1, 1), 0.0),
    "opt_rd": (_att_opt_rd, (1, 1), 0.0), "opt_4x": (_att_opt_4x, (2, 1), 0.0),
    "muz_sup9": (_att_muz_sup9, (2, 1), 3.2), "muz_sup762": (_att_muz_sup762, (2, 1), 4.2),
    "muz_brake": (_att_muz_brake, (1, 1), 1.5), "muz_choke": (_att_muz_choke, (1, 1), 1.1),
    "grip_v": (_att_grip_v, (1, 1), 0.0), "grip_a": (_att_grip_a, (1, 1), 0.0),
    "mag_kr45": (_att_mag_kr45, (1, 2), 0.0), "mag_vsk50": (_att_mag_vsk50, (1, 1), 0.0),
    "mag_pm12": (_att_mag_pm12, (1, 1), 0.0), "mag_tube": (_att_mag_tube, (2, 1), 0.0),
    "mag_mr10": (_att_mag_mr10, (1, 1), 0.0), "stock_tac": (_att_stock_tac, (2, 1), 0.0),
}


def _render_att(fn, sc):
    """Render around anchor on a padded canvas, crop to content. Returns (img, anchor_px)."""
    c = S.Ctx(sc, 1, OUTLINE, True)
    span = 14.0
    L = Fixed(c, span, span)
    at = lambda t, o=0.0: (span / 2 + t, span / 2 + o)
    fn(L, at)
    L.finish()
    im = to_img(L)
    bb = im.getbbox()
    im = im.crop(bb)
    return im, (span / 2 * sc - bb[0], span / 2 * sc - bb[1])


def gen_mods():
    for name, (fn, (cw, ch), ln) in ATTS.items():
        im, anc = _render_att(fn, SC)
        save("att_" + name, im, origin=[anc[0], anc[1]], len=ln * SC)
        # icon: re-render scaled to fit the cell box
        sc = min((cw * 16 - 3) / (im.width / SC), (ch * 16 - 3) / (im.height / SC))
        ic, _ = _render_att(fn, sc)
        out = Image.new("RGBA", (cw * 16, ch * 16), (0, 0, 0, 0))
        out.alpha_composite(ic, ((out.width - ic.width) // 2, (out.height - ic.height) // 2))
        save("icon_" + name, out)


if __name__ == "__main__":
    gen_mods()
    gen_icons()
    gen_humans()
    gen_weapons()
    gen_hound()
    gen_mutants()
    gen_props()
    gen_props2()
    gen_iso()
    gen_fx()
    gen_walls()
    gen_iso_snow()
    with open(os.path.join(OUT, "meta.json"), "w", encoding="utf-8") as f:
        json.dump(META, f, ensure_ascii=False, indent=1)
    print("sprites:", len(META))
