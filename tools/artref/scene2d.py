"""Geometry-based scene renderer shared by all 2D style references.

render(style) draws the same original scene with cel-shaded vector parts at any
scale. Styles post-process the result (pixel / vector / paint / ink).
Returns dict with: rgb (float32 HxWx3 at W*s), pid (part id map), accent mask,
fx (overlay list), s.
"""
import math

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from common import *

LIGHT_SHADOW = np.array([0.56, 0.58, 0.70], np.float32)


class Ctx:
    def __init__(self, s, outline_px, outline_col, shade=True):
        self.s = s
        self.outline_px = outline_px
        self.outline_col = np.array(outline_col, np.float32)
        self.shade = shade
        self.next_pid = 1


class Layer:
    def __init__(self, ctx, bbox, cast=(0, 0), cast_k=0.45, outline=True, key=0.0):
        self.ctx = ctx
        s = ctx.s
        self.s = s
        pad = 3
        self.ox, self.oy = math.floor(bbox[0]) - pad, math.floor(bbox[1]) - pad
        self.w = int((math.ceil(bbox[2]) + pad - self.ox) * s)
        self.h = int((math.ceil(bbox[3]) + pad - self.oy) * s)
        self.rgb = np.zeros((self.h, self.w, 3), np.float32)
        self.a = np.zeros((self.h, self.w), np.float32)
        self.pid = np.zeros((self.h, self.w), np.int32)
        self.acc = np.zeros((self.h, self.w), np.float32)
        self.cast = cast
        self.cast_k = cast_k
        self.outline = outline
        self.key = key

    def P(self, x, y):
        return ((x - self.ox) * self.s, (y - self.oy) * self.s)

    def part(self, kind, g, col, sh=0.3, hl=0.14, accent=0.0, alpha=1.0, shade=True, width=1.0, light=(1, 1)):
        m = Image.new("L", (self.w, self.h), 0)
        dr = ImageDraw.Draw(m)
        s = self.s
        if kind == "ellipse":
            x0, y0, x1, y1 = g
            dr.ellipse([*self.P(min(x0, x1), y0), *self.P(max(x0, x1), y1)], fill=255)
        elif kind == "circle":
            cx, cy, r = g
            dr.ellipse([*self.P(cx - r, cy - r), *self.P(cx + r, cy + r)], fill=255)
        elif kind == "rect":
            x0, y0, x1, y1 = g
            dr.rectangle([*self.P(min(x0, x1), y0), *self.P(max(x0, x1), y1)], fill=255)
        elif kind == "rrect":
            x0, y0, x1, y1, r = g
            dr.rounded_rectangle([*self.P(min(x0, x1), y0), *self.P(max(x0, x1), y1)], radius=max(1, r * s), fill=255)
        elif kind == "poly":
            dr.polygon([self.P(*p) for p in g], fill=255)
        elif kind == "line":
            pts = [self.P(*p) for p in g]
            wpx = max(1, round(width * s))
            dr.line(pts, fill=255, width=wpx, joint="curve")
            r = wpx / 2.0
            for (px, py) in (pts[0], pts[-1]):
                dr.ellipse((px - r, py - r, px + r, py + r), fill=255)
        M = np.asarray(m) > 127
        if not M.any():
            return
        col = np.array(col, np.float32)
        if alpha < 1.0:
            self.rgb[M] = self.rgb[M] * (1 - alpha) + col * alpha
            self.a[M] = np.maximum(self.a[M], alpha)
        else:
            self.rgb[M] = col
            self.a[M] = 1.0
        if shade and self.ctx.shade:
            ys_, xs_ = np.nonzero(M)
            dim = min(ys_.max() - ys_.min() + 1, xs_.max() - xs_.min() + 1)
            k = max(1, int(round(sh * dim)))
            lx, ly = light
            shadow = M & ~np.roll(M, (-k * ly, -k * lx), (0, 1))
            self.rgb[shadow] = col * LIGHT_SHADOW
            if dim >= 4 and hl > 0:
                hk = max(1, int(round(hl * dim)))
                high = M & ~np.roll(M, (hk * ly, hk * lx), (0, 1)) & ~shadow
                self.rgb[high] = np.minimum(col * 1.22 + np.array([14, 12, 6]), 255)
        self.pid[M] = self.ctx.next_pid
        self.ctx.next_pid += 1
        self.acc[M] = accent

    def finish(self):
        """Outer outline via dilation."""
        if not self.outline or self.ctx.outline_px <= 0:
            return
        A = Image.fromarray(((self.a > 0.5) * 255).astype(np.uint8))
        D = np.asarray(A.filter(ImageFilter.MaxFilter(2 * self.ctx.outline_px + 1))) > 127
        ring = D & (self.a <= 0.5)
        self.rgb[ring] = self.ctx.outline_col
        self.a[ring] = 1.0
        self.pid[ring] = -1


def quad(p0, p1, t):
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    L = math.hypot(dx, dy) or 1
    nx, ny = -dy / L * t / 2, dx / L * t / 2
    return [(p0[0] + nx, p0[1] + ny), (p1[0] + nx, p1[1] + ny), (p1[0] - nx, p1[1] - ny), (p0[0] - nx, p0[1] - ny)]


def shade_col(c, k):
    return tuple(min(255, v * k) for v in c)


# ------------------------------------------------------------------ objects
def human(ctx, x, y, f, aim, pal, kind):
    L = Layer(ctx, (x - 12, y - 18, x + 16, y + 9), cast=(1.6, 1.6), key=y + 7)
    X = lambda dx: x + dx * f
    if kind == "player":
        L.part("ellipse", (X(-8.2), y - 10.8, X(-2.0), y - 7.6), (84, 92, 98))           # bedroll
        L.part("rrect", (X(-7.6), y - 9.2, X(-2.4), y - 0.8, 1.3), pal["pack"])            # pack
        L.part("rrect", (X(-7.0), y - 5.4, X(-3.4), y - 1.6, 0.8), shade_col(pal["pack"], 0.82))
    else:
        L.part("rrect", (X(-6.6), y - 6.0, X(-3.2), y - 0.6, 1.0), (66, 62, 56))            # sling bag
    # legs
    L.part("rrect", (X(-2.9), y - 2.2, X(-0.5), y + 5.2, 1.0), shade_col(pal["pants"], 0.82))
    L.part("rrect", (X(0.5), y - 2.6, X(3.0), y + 4.6, 1.0), pal["pants"])
    L.part("ellipse", (X(-3.3), y + 4.0, X(-0.2), y + 6.6), pal["boots"], sh=0.35)
    L.part("ellipse", (X(0.2), y + 3.4, X(3.6), y + 6.0), pal["boots"], sh=0.35)
    # torso
    L.part("rrect", (X(-4.4), y - 9.4, X(4.4), y + 0.6, 2.6), pal["coat"], sh=0.22)
    L.part("rect", (X(-4.2), y - 1.6, X(4.2), y - 0.6), (44, 38, 32), shade=False)
    L.part("rrect", (X(-2.6), y - 7.6, X(3.0), y - 2.6, 0.8), pal["rig"], sh=0.25)
    for k in range(3):
        L.part("rrect", (X(-2.2 + k * 1.75), y - 4.6, X(-0.9 + k * 1.75), y - 2.4, 0.4), shade_col(pal["rig"], 0.85), sh=0.3)
    if kind == "enemy":
        L.part("rrect", (X(-4.4), y - 9.4, X(-2.2), y + 0.4, 1.2), shade_col(pal["coat"], 0.8), accent=1.0, sh=0.2)
    # rifle
    d = (math.cos(aim), math.sin(aim))
    n = (-d[1], d[0])
    if n[1] < 0:
        n = (-n[0], -n[1])
    B = (X(1.0), y - 5.0)
    at = lambda t, o=0.0: (B[0] + d[0] * t + n[0] * o, B[1] + d[1] * t + n[1] * o)
    # rear arm
    L.part("line", [(X(-2.0), y - 7.2), at(0.6, 0.5)], pal["coat"], width=2.1, sh=0.3)
    L.part("poly", quad(at(-4.6), at(-0.8), 1.9), pal["wood"], sh=0.35)
    L.part("poly", quad(at(-0.8), at(4.4), 1.8), pal["gun"], sh=0.35)
    L.part("poly", [at(2.3, 0.7), at(3.8, 0.7), at(4.4, 3.4), at(2.9, 3.6)], shade_col(pal["gun"], 0.85), sh=0.3)
    L.part("poly", quad(at(4.4), at(8.4), 1.7), pal["wood"], sh=0.35)
    L.part("poly", quad(at(8.4), at(12.2), 0.75), pal["gun"], shade=False)
    L.part("poly", quad(at(11.6), at(12.6), 1.1), pal["gun"], shade=False)
    L.part("circle", (*at(0.6, 0.6), 1.05), pal["glove"], sh=0.4)
    # front arm
    L.part("line", [(X(2.0), y - 7.0), at(6.2, 0.2)], pal["coat"], width=2.1, sh=0.3)
    L.part("circle", (*at(6.2, 0.2), 1.1), pal["glove"], sh=0.4)
    # head
    if kind == "player":
        L.part("circle", (X(0.0), y - 12.4, 3.9), pal["head"], sh=0.25)
        L.part("ellipse", (X(-0.4), y - 13.8, X(3.9), y - 9.4), (118, 124, 118), sh=0.28)
        L.part("circle", (X(1.2), y - 12.3, 0.85), (40, 70, 72), shade=False)
        L.part("circle", (X(3.0), y - 12.1, 0.8), (40, 70, 72), shade=False)
        L.part("circle", (X(1.0), y - 12.6, 0.3), (190, 230, 220), shade=False)
        L.part("circle", (X(2.8), y - 12.4, 0.28), (190, 230, 220), shade=False)
        L.part("circle", (X(3.6), y - 9.9, 1.35), (70, 76, 58), sh=0.35)
        L.part("circle", (X(3.6), y - 9.9, 0.6), (40, 42, 36), shade=False)
    else:
        L.part("circle", (X(0.0), y - 12.4, 3.8), pal["head"], sh=0.25)
        L.part("rrect", (X(0.2), y - 13.4, X(3.6), y - 11.4, 0.6), (172, 130, 104), sh=0.3)
        L.part("circle", (X(1.4), y - 12.4, 0.42), (30, 20, 18), shade=False)
        L.part("circle", (X(2.9), y - 12.3, 0.42), (30, 20, 18), shade=False)
        L.part("rrect", (X(-3.4), y - 16.2, X(3.0), y - 14.0, 1.0), (60, 64, 52), sh=0.3)    # beanie
    L.finish()
    return L


def dog(ctx, x, y, f):
    L = Layer(ctx, (x - 14, y - 12, x + 14, y + 4), cast=(1.2, 1.2), key=y + 1)
    X = lambda dx: x + dx * f
    skin, dark, bone = (150, 104, 94), (112, 70, 66), (214, 200, 176)
    L.part("line", [(X(-7.5), y - 4.2), (X(-10.5), y - 6.5), (X(-12.0), y - 5.2)], dark, width=1.0, shade=False)
    L.part("line", [(X(1.5), y - 2.8), (X(4.2), y + 0.2), (X(6.8), y + 0.6)], dark, width=1.3)
    L.part("line", [(X(-5.6), y - 2.8), (X(-8.2), y - 0.4), (X(-10.2), y + 0.6)], dark, width=1.3)
    L.part("ellipse", (X(-8.2), y - 7.6, X(3.8), y - 1.4), skin, sh=0.32)
    for k in range(3):
        L.part("line", [(X(-3.6 + k * 1.6), y - 5.6), (X(-3.0 + k * 1.6), y - 3.0)], dark, width=0.4, shade=False)
    L.part("ellipse", (X(-6.6), y - 6.4, X(-4.6), y - 5.0), (128, 44, 40), shade=False, accent=1.0)
    for k in range(4):
        L.part("poly", [(X(-6.5 + k * 2.4), y - 7.2), (X(-5.6 + k * 2.4), y - 9.4), (X(-4.6 + k * 2.4), y - 7.0)], bone, sh=0.3)
    L.part("line", [(X(2.6), y - 2.6), (X(5.4), y - 0.4), (X(8.6), y + 0.4)], skin, width=1.4)
    L.part("line", [(X(-6.2), y - 2.6), (X(-9.6), y - 1.8), (X(-12.0), y - 0.8)], skin, width=1.4)
    L.part("ellipse", (X(2.6), y - 9.2, X(9.4), y - 3.8), skin, sh=0.3)
    L.part("poly", [(X(6.0), y - 5.0), (X(11.6), y - 4.4), (X(10.6), y - 2.0), (X(6.4), y - 3.4)], dark, sh=0.3)
    for k in range(4):
        L.part("poly", [(X(7.0 + k), y - 4.9), (X(7.4 + k), y - 3.9), (X(7.8 + k), y - 4.8)], (236, 228, 206), shade=False)
    L.part("circle", (X(7.4), y - 7.4, 0.8), (240, 60, 36), shade=False, accent=1.0)
    L.part("circle", (X(7.2), y - 7.6, 0.25), (255, 220, 180), shade=False, accent=1.0)
    L.finish()
    return L


def pine(ctx, x, y, r, seed):
    rr = np.random.default_rng(seed)
    L = Layer(ctx, (x - r - 2, y - r - 2, x + r + 2, y + r + 2), cast=(4.5, 5.5), cast_k=0.5, key=y + r * 0.8)
    cols = [(28, 42, 34), (36, 54, 40), (46, 68, 46), (60, 84, 54), (76, 100, 62)]
    for li, (frac, c) in enumerate(zip([1.0, 0.8, 0.6, 0.4, 0.2], cols)):
        npts = 11 - li
        rot = rr.random() * 6.28
        pts = []
        R = r * frac
        cx, cy = x - li * r * 0.05, y - li * r * 0.07
        for k in range(npts * 2):
            a = rot + k * math.pi / npts
            rad = R * (1.0 if k % 2 == 0 else 0.68) * (0.9 + 0.2 * rr.random())
            pts.append((cx + math.cos(a) * rad, cy + math.sin(a) * rad * 0.95))
        L.part("poly", pts, c, sh=0.16, hl=0.06)
    L.finish()
    return L


def bush(ctx, x, y, r, seed):
    rr = np.random.default_rng(seed)
    L = Layer(ctx, (x - r - 2, y - r - 2, x + r + 2, y + r + 2), cast=(2, 2.4), key=y + r)
    for k in range(6):
        a = k * 1.05 + rr.random()
        cx, cy = x + math.cos(a) * r * 0.45, y + math.sin(a) * r * 0.35
        L.part("circle", (cx, cy, r * (0.5 + 0.15 * rr.random())), (52, 70, 44), sh=0.3)
    L.part("circle", (x - r * 0.2, y - r * 0.25, r * 0.45), (72, 92, 54), sh=0.3)
    for k in range(3):
        L.part("circle", (x + rr.uniform(-r * .5, r * .5), y + rr.uniform(-r * .4, r * .3), 0.55), (150, 40, 50), shade=False)
    L.finish()
    return L


def crate(ctx, x, y, key=None):
    L = Layer(ctx, (x - 1, y - 1, x + 13, y + 14), cast=(2.2, 2.2), key=key if key is not None else y + 12)
    L.part("rect", (x, y, x + 12, y + 9), (150, 112, 66), shade=False)
    L.part("rect", (x, y + 9, x + 12, y + 12.5), (100, 72, 42), shade=False)
    for k in (3, 6):
        L.part("rect", (x, y + k - 0.2, x + 12, y + k + 0.2), (118, 86, 50), shade=False)
    L.part("poly", [(x + 0.6, y + 0.6), (x + 1.6, y + 0.6), (x + 11.4, y + 8.4), (x + 10.4, y + 8.4)], (170, 132, 82), shade=False)
    for (cx, cy) in [(x, y), (x + 10.6, y), (x, y + 7.6), (x + 10.6, y + 7.6)]:
        L.part("rect", (cx, cy, cx + 1.4, cy + 1.4), (90, 92, 92), shade=False)
    L.part("rect", (x, y, x + 12, y + 0.5), (190, 154, 100), shade=False)
    L.finish()
    return L


def barrel(ctx, x, y, body, band=None):
    L = Layer(ctx, (x - 1, y - 1, x + 11, y + 12), cast=(2, 2), key=y + 10)
    L.part("rrect", (x, y + 3, x + 10, y + 10.5, 1.5), shade_col(body, 0.75), sh=0.3, light=(1, 0))
    if band:
        L.part("rect", (x, y + 6, x + 10, y + 7.4), band, shade=False)
    L.part("ellipse", (x, y, x + 10, y + 6.5), body, sh=0.2)
    L.part("ellipse", (x + 1.2, y + 0.9, x + 8.8, y + 5.6), shade_col(body, 0.7), shade=False)
    L.part("circle", (x + 6.5, y + 3.0, 0.8), (50, 46, 40), shade=False)
    L.part("ellipse", (x + 2, y + 7.5, x + 5, y + 9.5), (140, 74, 40), shade=False)
    L.finish()
    return L


def wall(ctx, seg, seed):
    rr = np.random.default_rng(seed)
    x0, y0, x1, y1 = seg
    top, front, edge = (142, 140, 132), (86, 84, 80), (166, 164, 154)
    if y0 == y1:
        L = Layer(ctx, (x0 - 2, y0 - 5, x1 + 2, y0 + 8), cast=(1.5, 3.2), key=y0 + 6)
        jag = lambda xe, sgn: [(xe + sgn * rr.uniform(0, 1.6), y0 - 3.6 + k * 1.6) for k in range(7)]
        lft, rgt = jag(x0, 1), jag(x1, -1)
        L.part("poly", lft + rgt[::-1], front, shade=False)
        L.part("poly", [(p[0], min(p[1], y0 + 0.6)) for p in lft] + [(p[0], min(p[1], y0 + 0.6)) for p in rgt[::-1]], top, shade=False)
        L.part("rect", (x0 + 1, y0 - 3.6, x1 - 1, y0 - 3.0), edge, shade=False)
        for k in np.arange(x0 + 5, x1 - 2, 8):
            L.part("rect", (k, y0 + 0.6, k + 0.4, y0 + 6.0), (72, 70, 66), shade=False)
        for k in range(3):
            mx = rr.uniform(x0 + 3, x1 - 3)
            L.part("ellipse", (mx - 2.2, y0 - 3.4, mx + 2.2, y0 - 1.0), (70, 92, 56), shade=False)
        for xe, sgn in ((x0, -1), (x1, 1)):
            L.part("line", [(xe, y0 - 1), (xe + sgn * 2.2, y0 - 2.4)], (126, 70, 44), width=0.45, shade=False)
    else:
        L = Layer(ctx, (x0 - 4, y0 - 5, x0 + 4, y1 + 8), cast=(1.8, 2.0), key=y1 + 6)
        L.part("rect", (x0 - 2.6, y1 + 0.5, x0 + 2.6, y1 + 6.0), front, shade=False)
        L.part("rect", (x0 - 2.6, y0 - 3.6, x0 + 2.6, y1 + 0.5), top, shade=False)
        L.part("rect", (x0 + 1.8, y0 - 3.6, x0 + 2.6, y1 + 0.5), (118, 116, 108), shade=False)
        L.part("rect", (x0 - 2.6, y0 - 3.6, x0 - 1.9, y1 + 0.5), edge, shade=False)
        my = rr.uniform(y0 + 4, y1 - 4)
        L.part("ellipse", (x0 - 2.2, my - 3, x0 + 1.6, my + 2), (70, 92, 56), shade=False)
    L.finish()
    return L


def campfire(ctx, x, y):
    L = Layer(ctx, (x - 8, y - 9, x + 8, y + 5), cast=(0, 0), key=y + 3, outline=True)
    for k in range(9):
        a = k * 2 * math.pi / 9
        L.part("ellipse", (x + math.cos(a) * 5.4 - 1.4, y + math.sin(a) * 3.3 - 1.0, x + math.cos(a) * 5.4 + 1.4, y + math.sin(a) * 3.3 + 1.1), (104, 102, 98), sh=0.35)
    L.part("line", [(x - 3.6, y + 1.2), (x + 3.4, y - 1.0)], (82, 56, 36), width=1.3)
    L.part("line", [(x - 3.0, y - 1.2), (x + 3.4, y + 1.4)], (96, 64, 40), width=1.3)
    L.finish()
    # flames drawn unshaded, no outline, on top
    F = Layer(ctx, (x - 6, y - 12, x + 6, y + 3), key=y + 3.1, outline=False)
    F.cast = (0, 0)
    for (sc, c) in [(1.0, (214, 82, 34)), (0.72, (246, 148, 52)), (0.45, (255, 214, 110)), (0.22, (255, 246, 210))]:
        F.part("poly", [(x - 3.2 * sc, y), (x - 1.6 * sc, y - 4.6 * sc), (x - 0.4 * sc, y - 3.2 * sc), (x + 0.6 * sc, y - 8.6 * sc),
                        (x + 1.8 * sc, y - 3.8 * sc), (x + 3.0 * sc, y - 5.2 * sc), (x + 3.2 * sc, y)], c, shade=False, accent=0.6)
    return [L, F]


def ammo_box(ctx, x, y):
    L = Layer(ctx, (x - 1, y - 1, x + 7, y + 6), cast=(1, 1), key=y + 5)
    L.part("rect", (x, y, x + 6, y + 3.4), (88, 98, 60), shade=False)
    L.part("rect", (x, y + 3.4, x + 6, y + 4.8), (62, 70, 44), shade=False)
    L.part("rect", (x + 2.4, y + 0.6, x + 3.6, y + 1.2), (40, 44, 30), shade=False)
    L.finish()
    return L


def flare(ctx, x, y):
    L = Layer(ctx, (x - 3, y - 4, x + 3, y + 3), cast=(0.6, 0.6), key=y + 2)
    L.part("rrect", (x - 1.2, y - 2.6, x + 1.2, y + 1.6, 0.4), (150, 40, 34), shade=False, accent=1.0)
    L.part("circle", (x, y - 3.0, 0.9), (255, 250, 220), shade=False)
    L.finish()
    return L


# ------------------------------------------------------------------ ground
def ground(s, rng, tufts=900):
    RW, RH = W * s, H * s
    yy, xx = np.mgrid[0:RH, 0:RW].astype(np.float32) / s
    n1 = value_noise(RW, RH, 14 * s, 1)
    n2 = value_noise(RW, RH, 5 * s, 2)
    n3 = value_noise(RW, RH, max(1, int(1.6 * s)), 3)
    g = np.clip(n1 * 0.62 + n2 * 0.28 + n3 * 0.18 - 0.05, 0, 1)[..., None]
    c0, c1 = np.array([34, 46, 33], np.float32), np.array([78, 90, 54], np.float32)
    img = c0 + (c1 - c0) * g
    # dry patches
    dry = np.clip((value_noise(RW, RH, 22 * s, 9) - 0.62) * 5, 0, 1)[..., None]
    img = img * (1 - dry * 0.45) + np.array([96, 90, 58], np.float32) * dry * 0.45
    # path
    pd = path_distance(xx, yy) - n2 * 4.5
    dirt = np.array([66, 56, 42], np.float32) + np.array([38, 32, 22], np.float32) * (n3 * 0.6 + n1 * 0.4)[..., None]
    rut = np.exp(-((pd - 3.2) / 0.7) ** 2)[..., None] * 0.28
    dirt *= (1 - rut)
    t = np.clip((8.5 - pd) / 2.0, 0, 1)[..., None]
    img = img * (1 - t) + dirt * t
    # puddle
    pm = ((xx - 64) / 6.5) ** 2 + ((yy - 143.5) / 3.2) ** 2 + (n3 - 0.5) * 0.4
    pud = np.clip((1 - pm) * 6, 0, 1)[..., None]
    sky = np.array([58, 70, 84], np.float32) + np.array([30, 30, 34], np.float32) * np.clip(1 - (yy - 140) / 6, 0, 1)[..., None]
    img = img * (1 - pud) + sky * pud
    # pad
    x0, y0, x1, y1 = PAD
    inpad = (xx >= x0) & (xx <= x1) & (yy >= y0) & (yy <= y1)
    reclaim = value_noise(RW, RH, 9 * s, 5)
    inpad &= ~((reclaim > 0.7) & ((xx < x0 + 12) | (yy > y1 - 12)))
    ti = ((xx - x0) // 16).astype(int) * 7 + ((yy - y0) // 16).astype(int) * 13
    tone = (np.sin(ti * 12.9898) * 43758.5453) % 1.0
    conc = np.array([86, 88, 86], np.float32) + (tone * 16 + n3 * 14 + n2 * 8)[..., None]
    seam = (((xx - x0) % 16) < 0.5) | (((yy - y0) % 16) < 0.5)
    conc[seam] *= 0.8
    stain = np.clip((9 + n2 * 5 - np.hypot(xx - 262, (yy - 50) * 1.3)) / 2, 0, 1)[..., None]
    conc *= 1 - stain * 0.32
    moss = np.clip((value_noise(RW, RH, 6 * s, 11) - 0.66) * 6, 0, 1)[..., None]
    conc = conc * (1 - moss * 0.6) + np.array([64, 82, 50], np.float32) * moss * 0.6
    stripe = (np.abs(yy - 96) < 0.8) & (xx > 186) & (xx < 296) & (((xx - 186) % 12) < 7) & (n3 > 0.3)
    conc[stripe] = conc[stripe] * 0.4 + np.array([150, 130, 60], np.float32) * 0.6
    img[inpad] = conc[inpad]
    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    # cracks
    for k in range(9):
        cx, cy = rng.uniform(x0 + 6, x1 - 6), rng.uniform(y0 + 6, y1 - 6)
        pts = [(cx * s, cy * s)]
        for _ in range(rng.integers(4, 9)):
            cx += rng.uniform(-3, 3)
            cy += rng.uniform(0.5, 3)
            pts.append((cx * s, cy * s))
        d.line(pts, fill=(56, 58, 56), width=max(1, int(0.4 * s)))
    # tufts
    tufts_on = np.asarray(im).copy()
    for k in range(tufts):
        tx, ty = rng.uniform(0, W), rng.uniform(0, H)
        if path_distance(np.array([tx]), np.array([ty]))[0] < 7:
            continue
        if x0 + 6 < tx < x1 - 4 and y0 + 2 < ty < y1 - 8:
            continue
        c = (rng.integers(60, 100), rng.integers(80, 116), rng.integers(48, 66))
        for a in (-0.6, 0.0, 0.5):
            ln = rng.uniform(1.4, 2.8)
            d.line([(tx * s, ty * s), ((tx + math.sin(a) * ln) * s, (ty - math.cos(a) * ln) * s)], fill=c, width=max(1, int(0.32 * s)))
    # needles / stones
    for k in range(260):
        tx, ty = rng.uniform(0, W), rng.uniform(0, H)
        if path_distance(np.array([tx]), np.array([ty]))[0] < 7:
            r = rng.uniform(0.4, 1.0)
            d.ellipse(((tx - r) * s, (ty - r * .7) * s, (tx + r) * s, (ty + r * .7) * s), fill=(108, 102, 92))
        else:
            d.line([(tx * s, ty * s), ((tx + 1.2) * s, (ty + 0.5) * s)], fill=(96, 72, 46), width=max(1, int(0.25 * s)))
    # rubble & blood decals
    for (rx, ry) in RUBBLE:
        for k in range(4):
            px, py = rx + rng.uniform(-3, 3), ry + rng.uniform(-2, 2)
            r = rng.uniform(0.5, 1.3)
            d.polygon([((px - r) * s, py * s), (px * s, (py - r) * s), ((px + r) * s, (py + r * .3) * s)], fill=(124, 122, 116))
    return np.asarray(im, np.float32)


def blood_mask(s, rng):
    m = Image.new("L", (W * s, H * s), 0)
    d = ImageDraw.Draw(m)
    bx, by = ENEMY[0] + 5, ENEMY[1] + 6
    for k in range(14):
        r = rng.uniform(0.4, 2.0)
        px, py = bx + rng.uniform(-5, 8), by + rng.uniform(-2, 3)
        d.ellipse(((px - r) * s, (py - r * .7) * s, (px + r) * s, (py + r * .7) * s), fill=255)
    return np.asarray(m, np.float32) / 255.0


# ------------------------------------------------------------------ render
PLAYER_PAL = dict(coat=(84, 98, 64), rig=(66, 76, 50), pants=(62, 64, 56), boots=(40, 36, 32), pack=(104, 80, 52),
                  head=(70, 80, 56), gun=(46, 46, 50), wood=(110, 72, 44), glove=(44, 42, 38))
ENEMY_PAL = dict(coat=(122, 58, 44), rig=(52, 50, 46), pants=(58, 66, 82), boots=(34, 30, 28), pack=(0, 0, 0),
                 head=(32, 30, 32), gun=(42, 42, 46), wood=(96, 60, 38), glove=(30, 28, 28))


def render(s, outline_px, outline_col=(18, 20, 22), shade=True, tufts=900, seed=4):
    rng = np.random.default_rng(seed)
    ctx = Ctx(s, outline_px, outline_col, shade)
    RW, RH = W * s, H * s
    rgb = ground(s, rng, tufts)
    bm = blood_mask(s, rng)
    rgb = rgb * (1 - bm[..., None] * 0.85) + np.array([96, 16, 14], np.float32) * bm[..., None] * 0.85
    accent = bm.copy()
    pid = np.zeros((RH, RW), np.int32)

    layers = []
    for i, wseg in enumerate(WALLS):
        layers.append(wall(ctx, wseg, i))
    layers.append(crate(ctx, *CRATES[0]))
    layers.append(crate(ctx, *CRATES[1]))
    layers.append(crate(ctx, *CRATES[2], key=CRATES[0][1] + 12.5))
    layers.append(ammo_box(ctx, 188, 70))
    layers.append(barrel(ctx, *BARRELS[0], body=(132, 66, 40)))
    layers.append(barrel(ctx, *BARRELS[1], body=(70, 86, 96), band=(176, 150, 50)))
    for i, (x, y, r) in enumerate(TREES):
        layers.append(pine(ctx, x, y, r, i))
    for i, (x, y, r) in enumerate(BUSHES):
        layers.append(bush(ctx, x, y, r, i + 20))
    layers += campfire(ctx, *CAMPFIRE)
    layers.append(flare(ctx, *EXTRACT))
    layers.append(human(ctx, *PLAYER, 1, AIM, PLAYER_PAL, "player"))
    enemy_aim = math.atan2(PLAYER[1] - ENEMY[1], PLAYER[0] - ENEMY[0])
    layers.append(human(ctx, *ENEMY, -1, enemy_aim, ENEMY_PAL, "enemy"))
    layers.append(dog(ctx, *DOG, -1))

    # cast + contact shadows
    shade_img = Image.new("L", (RW, RH), 0)
    for L in layers:
        if L.cast == (0, 0) and L.outline is False:
            continue
        a = Image.fromarray((np.clip(L.a, 0, 1) * 255 * L.cast_k).astype(np.uint8))
        if L.cast != (0, 0):
            ox = int((L.ox + L.cast[0]) * s)
            oy = int((L.oy + L.cast[1]) * s)
            shade_img.paste(Image.fromarray(np.maximum(np.asarray(shade_img.crop((ox, oy, ox + L.w, oy + L.h))), np.asarray(a))), (ox, oy))
    sd = ImageDraw.Draw(shade_img)
    for (cx, cy, rx, ry) in [(PLAYER[0], PLAYER[1] + 6, 6, 2.2), (ENEMY[0], ENEMY[1] + 6, 6, 2.2), (DOG[0], DOG[1] + 0.8, 8, 1.8)]:
        sd.ellipse(((cx - rx) * s, (cy - ry) * s, (cx + rx) * s, (cy + ry) * s), fill=150)
    if s >= 4:
        shade_img = shade_img.filter(ImageFilter.GaussianBlur(0.6 * s))
    sh = np.asarray(shade_img, np.float32)[..., None] / 255.0
    rgb = rgb * (1 - sh * 0.75) + rgb * LIGHT_SHADOW * 0.5 * sh * 0.75

    for L in sorted(layers, key=lambda L: L.key):
        ox, oy = int(L.ox * s), int(L.oy * s)
        x0, y0 = max(ox, 0), max(oy, 0)
        x1, y1 = min(ox + L.w, RW), min(oy + L.h, RH)
        if x1 <= x0 or y1 <= y0:
            continue
        sl = (slice(y0 - oy, y1 - oy), slice(x0 - ox, x1 - ox))
        a = L.a[sl][..., None]
        rgb[y0:y1, x0:x1] = rgb[y0:y1, x0:x1] * (1 - a) + L.rgb[sl] * a
        m = L.a[sl] > 0.5
        pid[y0:y1, x0:x1][m] = L.pid[sl][m]
        accent[y0:y1, x0:x1][m] = L.acc[sl][m]
    return dict(rgb=rgb, pid=pid, accent=accent, s=s)


def lighting(rgb, s, fog_strength=0.62, dither=None, band=None):
    RH, RW = rgb.shape[:2]
    yy, xx = np.mgrid[0:RH, 0:RW].astype(np.float32) / s
    out = rgb * np.array([0.84, 0.88, 0.98], np.float32)
    vis = visibility(xx, yy, soft=10)
    if dither is not None:
        vis = np.clip(vis * 2 + (dither - 0.5) * 0.9, 0, 2).round() / 2.0
    lum = out.mean(axis=2, keepdims=True)
    fogged = lum * 0.42 * np.array([0.78, 0.9, 1.25], np.float32) + np.array([8, 11, 18], np.float32)
    k = (1 - vis[..., None]) * fog_strength
    out = out * (1 - k) + fogged * k

    def glow(cx, cy, rad, col, p=2.0):
        gl = np.clip(1 - np.hypot(xx - cx, yy - cy) / rad, 0, 1) ** p
        if band is not None:
            gl = np.floor(gl * band + dither * 0.99) / band
        return gl[..., None] * np.array(col, np.float32)

    out = out + glow(CAMPFIRE[0], CAMPFIRE[1] - 3, 42, (130, 70, 22))
    out = out + glow(PLAYER[0] + 13, PLAYER[1] - 6, 16, (190, 140, 60))
    out = out + glow(EXTRACT[0], EXTRACT[1] - 10, 36, (30, 120, 56))
    # vignette
    v = np.clip(1.15 - np.hypot((xx - W / 2) / W, (yy - H / 2) / H) * 1.1, 0.55, 1)[..., None]
    out *= v
    return np.clip(out, 0, 255)


def fx_overlay(im, s, style):
    """Tracer, muzzle flash, smoke - drawn after lighting."""
    d = ImageDraw.Draw(im, "RGBA")
    d_ = (math.cos(AIM), math.sin(AIM))
    mx, my = PLAYER[0] + 1.0 + d_[0] * 12.8, PLAYER[1] - 5 + d_[1] * 12.8
    tx, ty = ENEMY[0] - 6, ENEMY[1] - 6
    w = max(1, int(0.5 * s))
    if style != "ink":
        d.line([(mx * s, my * s), (tx * s, ty * s)], fill=(255, 220, 140, 120), width=w * 3)
        d.line([((mx + (tx - mx) * 0.35) * s, (my + (ty - my) * 0.35) * s), (tx * s, ty * s)], fill=(255, 240, 190, 255), width=w)
        pts = []
        for k in range(10):
            a = AIM + k * math.pi / 5
            r = 3.2 if k % 2 == 0 else 1.2
            if k == 0:
                r = 5.5
            pts.append(((mx + math.cos(a) * r) * s, (my + math.sin(a) * r) * s))
        d.polygon(pts, fill=(255, 214, 120, 255))
        d.ellipse(((mx - 1.2) * s, (my - 1.2) * s, (mx + 1.2) * s, (my + 1.2) * s), fill=(255, 252, 230, 255))
    # smoke: irregular puffs on own layer, softened per style
    rr = np.random.default_rng(3)
    sm = Image.new("RGBA", im.size, (0, 0, 0, 0))
    sdr = ImageDraw.Draw(sm)
    for k in range(34):
        t = k / 33
        sx = EXTRACT[0] + t * 22 + math.sin(t * 5) * 3 + rr.normal(0, 1.0 + t * 3)
        sy = EXTRACT[1] - 4 - t * 40 + rr.normal(0, 1.5)
        r = 1.6 + t * 6 * rr.uniform(0.6, 1.2)
        a = int((120 - t * 90) * rr.uniform(0.6, 1.0))
        col = (120, 214, 140, a) if style != "ink" else (176, 40, 34, int(a * 0.45))
        sdr.ellipse(((sx - r) * s, (sy - r) * s, (sx + r) * s, (sy + r) * s), fill=col)
    if style == "pixel":
        arr = np.asarray(sm).copy()
        a = arr[..., 3].astype(np.float32) / 255.0
        h_, w_ = a.shape
        by = np.tile(np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0, (h_ // 4 + 1, w_ // 4 + 1))[:h_, :w_]
        arr[..., 3] = (np.floor(a * 3 + by) / 3 * 200).astype(np.uint8)
        sm = Image.fromarray(arr)
    else:
        sm = sm.filter(ImageFilter.GaussianBlur(0.9 * s))
    base = im.convert("RGBA")
    base.alpha_composite(sm)
    im.paste(base.convert(im.mode))
    d = ImageDraw.Draw(im, "RGBA")
    # sparkle on loot
    lx, ly = 191, 70.5
    for (ax, ay) in [(1.6, 0), (0, 1.6)]:
        d.line([((lx - ax) * s, (ly - ay) * s), ((lx + ax) * s, (ly + ay) * s)], fill=(255, 250, 220, 230), width=max(1, int(0.3 * s)))
    return im
