"""Posters, leaflets and painted walls of the 3D view, drawn by code (no downloaded material, no fonts).
Run: python -I tools/gen_posters.py [posters] [marks]

Writes into assets/tex/:
  posters.png    8 x 5 posters of 256 x 384 px, below them 16 leaflets of 128 x 128 px. They are whole here:
                 shaders/hd/poster.gdshader tears and fades every copy in its own way.
  wallmarks.png  8 x 8 cells of 256 px: what paint, water, rust and time leave on walls (alpha = how strong;
                 shaders/hd/wallmark.gdshader gives the colour). Some marks take several cells.
The characters are the strokes of scripts/view3d/glyphs3d.gd. Everything advertised here is made up.
"""
import os, re, sys, math
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter, label, map_coordinates

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "tex")
with open(os.path.join(ROOT, "scripts", "view3d", "glyphs3d.gd"), encoding="utf-8") as fh:
    G = dict(re.findall(r'"(.)": "([0-9a-f ]+)"', fh.read()))
RED, DRED, OCH, CRM = (172, 38, 30), (118, 24, 24), (208, 152, 46), (226, 212, 178)
NAVY, TEAL, GRN, BLK = (28, 44, 74), (40, 100, 102), (58, 96, 56), (30, 27, 26)
WHT, ORG, PUR = (230, 225, 210), (206, 96, 34), (86, 52, 94)
BRN, SKY, YEL, GRY = (100, 64, 40), (96, 140, 160), (224, 182, 52), (140, 136, 126)
GONE = (255, 0, 255)                                        # cut out


def strokes(ch):
    if ch in G:
        return [[(int(s[k], 16) / 15.0, int(s[k + 1], 16) / 15.0) for k in range(0, len(s), 2)] for s in G[ch].split()]
    if ch == ":":
        return [[(.27, .28), (.27, .34)], [(.27, .72), (.27, .78)]]
    raise KeyError(ch)


def weight(ch):
    n = sum(.6 + .4 * (len(s) - 1) for s in strokes(ch))
    return max(.084, min(.135, .172 - .0062 * n))


def adv(ch):
    return .5 if ch == " " else (.78 if ch.isdigit() or ch == ":" else 1.16)


def width(t):
    return sum(adv(c) for c in t) - .16


class Cv:
    """A sheet of w x h units, k px per unit while it is drawn."""

    def __init__(s, w, h, bg, k):
        s.w, s.h, s.k = w, h, k
        s.im = Image.new("RGB", (int(round(w * k)), int(round(h * k))), bg)
        s.d = ImageDraw.Draw(s.im)

    def P(s, pts):
        return [(x * s.k, y * s.k) for x, y in pts]

    def poly(s, pts, c):
        s.d.polygon(s.P(pts), fill=c)

    def rect(s, x, y, w, h, c):
        s.d.rectangle([x * s.k, y * s.k, (x + w) * s.k, (y + h) * s.k], fill=c)

    def frame(s, x, y, w, h, t, c):
        for q in ((x, y, w, t), (x, y + h - t, w, t), (x, y, t, h), (x + w - t, y, t, h)):
            s.rect(*q, c)

    def circ(s, x, y, r, c, ry=None):
        ry = r if ry is None else ry
        s.d.ellipse([(x - r) * s.k, (y - ry) * s.k, (x + r) * s.k, (y + ry) * s.k], fill=c)

    def pie(s, x, y, r, a0, a1, c, ry=None):
        ry = r if ry is None else ry
        s.d.pieslice([(x - r) * s.k, (y - ry) * s.k, (x + r) * s.k, (y + ry) * s.k], a0, a1, fill=c)

    def ring(s, x, y, r, t, c, a0=0, a1=360):
        s.d.arc([(x - r) * s.k, (y - r) * s.k, (x + r) * s.k, (y + r) * s.k], a0, a1, fill=c, width=max(1, int(t * s.k)))

    def line(s, pts, t, c, caps=True):
        p = s.P(pts)
        s.d.line(p, fill=c, width=max(1, int(round(t * s.k))), joint="curve")
        if caps:
            r = t * s.k / 2
            for q in (p[0], p[-1]):
                s.d.ellipse([q[0] - r, q[1] - r, q[0] + r, q[1] + r], fill=c)

    def rays(s, x, y, n, c, a0=0.0, duty=.5, r=300):
        for i in range(n):
            a = a0 + math.tau * i / n
            b = a + math.tau / n * duty
            s.poly([(x, y), (x + r * math.cos(a), y + r * math.sin(a)), (x + r * math.cos(b), y + r * math.sin(b))], c)

    def burst(s, x, y, r0, r1, n, c, a0=0.0):
        s.poly([(x + (r1 if i % 2 else r0) * math.cos(a0 + math.pi * i / n), y + (r1 if i % 2 else r0) * math.sin(a0 + math.pi * i / n)) for i in range(2 * n)], c)

    def glyph(s, ch, x, y, h, c, bold=1.0, sx=1.0, wob=0.0, g=None):
        w = weight(ch) * h * bold
        for st in strokes(ch):
            p = []
            for a, b in st:
                dx, dy = (g.normal(0, wob), g.normal(0, wob)) if g is not None else (0, 0)
                p.append((x + (a + dx) * h * sx, y + (b + dy) * h))
            q = s.P(p)
            for i in range(len(q) - 1):                       # level strokes a little thinner than upright ones
                (x0, y0), (x1, y1) = q[i], q[i + 1]
                ln = math.hypot(x1 - x0, y1 - y0) + 1e-6
                ux, uy = (x1 - x0) / ln, (y1 - y0) / ln
                t = w * s.k * .5 * (.84 if abs(ux) > abs(uy) * 1.6 else 1.0)
                e = t * .8
                s.d.polygon([(x0 - ux * e - uy * t, y0 - uy * e + ux * t), (x1 + ux * e - uy * t, y1 + uy * e + ux * t),
                             (x1 + ux * e + uy * t, y1 + uy * e - ux * t), (x0 - ux * e + uy * t, y0 - uy * e - ux * t)], fill=c)

    def text(s, t, x, y, h, c, bold=1.0, sx=1.0, wob=0.0, g=None):
        x -= width(t) * h * sx / 2
        for ch in t:
            if ch != " ":
                s.glyph(ch, x, y, h, c, bold, sx, wob, g)
            x += adv(ch) * h * sx

    def lines(s, x, y, w, n, dy, t, c, g):
        """Small print: bars of words, unreadable on purpose."""
        for i in range(n):
            u = x
            e = x + w * (g.uniform(.45, .8) if i == n - 1 else 1.0)
            while u < e - 1.5:
                q = min(g.uniform(3, 11), e - u)
                s.rect(u, y + i * dy, q - .9, t, c)
                u += q


# ------------------------------------------------------------------ pictures on posters
def bottle(c, x, y, h, col, label, band, cap=DRED):
    w = h * .27
    c.poly([(x - w * .17, y), (x + w * .17, y), (x + w * .19, y + h * .3), (x + w * .5, y + h * .42), (x + w * .5, y + h), (x - w * .5, y + h), (x - w * .5, y + h * .42), (x - w * .19, y + h * .3)], col)
    c.rect(x - w * .22, y - h * .02, w * .44, h * .09, cap)
    c.rect(x - w * .5, y + h * .54, w, h * .3, label)
    c.rect(x - w * .5, y + h * .62, w, h * .05, band)
    c.rect(x - w * .38, y + h * .45, w * .09, h * .5, tuple(min(255, int(q * 1.5 + 30)) for q in col))


def tower(c, x, y, h, col, w=.16):
    """The white tower behind the town."""
    w *= h
    c.poly([(x - w * .34, y + h * .16), (x + w * .34, y + h * .16), (x + w * .6, y + h), (x - w * .6, y + h)], col)
    c.rect(x - w * .62, y + h * .12, w * 1.24, h * .07, col)
    c.rect(x - w * .36, y + h * .05, w * .72, h * .08, col)
    c.line([(x, y - h * .12), (x, y + h * .08)], h * .02, col, False)


def gear(c, x, y, r, col, hole, n=10):
    for i in range(n):
        a = math.tau * i / n
        p = []
        for q, k in ((-.22, .8), (-.14, 1.24), (.14, 1.24), (.22, .8)):
            p.append((x + r * k * math.cos(a + q), y + r * k * math.sin(a + q)))
        c.poly(p, col)
    c.circ(x, y, r, col)
    c.circ(x, y, r * .45, hole)


def bulb(c, x, y, r, col, base):
    c.circ(x, y, r, col)
    c.poly([(x - r * .62, y + r * .7), (x + r * .62, y + r * .7), (x + r * .42, y + r * 1.45), (x - r * .42, y + r * 1.45)], col)
    for i in range(3):
        c.rect(x - r * .42, y + r * (1.45 + i * .22), r * .84, r * .15, base)


def man(c, x, y, h, skin, dark, hat=None, coat=None):
    """Head and shoulders."""
    c.poly([(x - h * .52, y + h), (x - h * .46, y + h * .74), (x - h * .16, y + h * .62), (x + h * .16, y + h * .62), (x + h * .46, y + h * .74), (x + h * .52, y + h)], coat or dark)
    c.rect(x - h * .1, y + h * .5, h * .2, h * .18, skin)
    c.circ(x, y + h * .34, h * .205, skin, h * .25)
    if hat:
        c.poly([(x - h * .24, y + h * .24), (x + h * .24, y + h * .24), (x + h * .2, y + h * .02), (x - h * .2, y + h * .02)], hat)
        c.rect(x - h * .27, y + h * .18, h * .54, h * .07, hat)
    else:
        c.pie(x, y + h * .28, h * .22, 180, 360, dark, h * .24)
    for q in (-1, 1):
        c.circ(x + q * h * .085, y + h * .345, h * .025, dark)
    c.rect(x - h * .07, y + h * .47, h * .14, h * .018, dark)


def mask(c, x, y, r, col, glass, filt):
    c.circ(x, y, r, col, r * 1.15)
    for q in (-1, 1):
        c.circ(x + q * r * .42, y - r * .18, r * .33, filt)
        c.circ(x + q * r * .42, y - r * .18, r * .25, glass)
    c.poly([(x - r * .3, y + r * .4), (x + r * .3, y + r * .4), (x + r * .36, y + r * 1.15), (x - r * .36, y + r * 1.15)], filt)
    for i in range(3):
        c.rect(x - r * .3, y + r * (.55 + i * .19), r * .6, r * .06, col)
    c.line([(x + r * .3, y + r * .9), (x + r * 1.0, y + r * 1.25), (x + r * .9, y + r * 1.9)], r * .22, filt)


def flame(c, x, y, h, col, inner):
    c.poly([(x, y), (x + h * .16, y + h * .3), (x + h * .3, y + h * .22), (x + h * .36, y + h * .62), (x + h * .2, y + h), (x - h * .22, y + h), (x - h * .36, y + h * .58), (x - h * .2, y + h * .4), (x - h * .1, y + h * .46)], col)
    c.poly([(x + h * .02, y + h * .48), (x + h * .16, y + h * .72), (x + h * .08, y + h), (x - h * .12, y + h), (x - h * .16, y + h * .74)], inner)


def arrow(c, x, y, l, t, col, a=0.0):
    p = [(-l / 2, -t / 2), (l * .12, -t / 2), (l * .12, -t * 1.15), (l / 2, 0), (l * .12, t * 1.15), (l * .12, t / 2), (-l / 2, t / 2)]
    c.poly([(x + q[0] * math.cos(a) - q[1] * math.sin(a), y + q[0] * math.sin(a) + q[1] * math.cos(a)) for q in p], col)


def house(c, x, y, w, col, win):
    c.poly([(x - w * .62, y), (x, y - w * .5), (x + w * .62, y)], col)
    c.rect(x - w * .48, y - 1, w * .96, w * .62, col)
    c.rect(x - w * .32, y + w * .14, w * .2, w * .2, win)
    c.rect(x + w * .1, y + w * .12, w * .22, w * .48, win)


def drop(c, x, y, r, col):
    c.circ(x, y, r, col)
    c.poly([(x, y - r * 2.3), (x + r * .93, y - r * .36), (x - r * .93, y - r * .36)], col)


def note(c, x, y, h, col):
    for q in (0, h * .62):
        c.circ(x + q, y + h, h * .2, col, h * .15)
        c.rect(x + q + h * .13, y, h * .07, h, col)
    c.poly([(x + h * .13, y), (x + h * .82, y - h * .14), (x + h * .82, y + h * .1), (x + h * .13, y + h * .24)], col)


def strips(c, g, col, txt):
    """Strips with a number to tear off; some are gone."""
    for i in range(8):
        if g.random() < .4:
            c.rect(4 + i * 11.6, 128, 11.6, 22, GONE)
        else:
            c.line([(4 + i * 11.6, 129), (4 + i * 11.6, 150)], .5, col, False)
            for k in range(4):
                c.rect(7 + i * 11.6, 132 + k * 4, 5.5, 1.6, txt)


LIST = []


def P(bg):
    """Every poster is a function that draws on 100 x 150 units."""
    def deco(f):
        LIST.append((f.__name__, bg, f))
        return f
    return deco


@P(RED)
def sale(c, g):
    c.rays(50, 70, 18, (190, 60, 34), .1)
    c.burst(50, 76, 46, 33, 15, YEL)
    c.text("50", 50, 56, 40, RED, 1.5)
    c.text("大减价", 50, 7, 27, WHT, 1.25)
    c.rect(0, 122, 100, 28, BLK)
    c.text("全部卖光", 50, 127, 17, YEL, 1.1)


@P(SKY)
def goods(c, g):
    for i in range(9):
        c.poly([(i * 24 - 60, 150), (i * 24 - 48, 150), (i * 24 + 12, 40), (i * 24, 40)], (112, 154, 170))
    c.poly([(16, 72), (50, 58), (84, 72), (50, 87)], (186, 130, 70))
    c.poly([(16, 72), (50, 87), (50, 126), (16, 110)], (150, 98, 50))
    c.poly([(84, 72), (50, 87), (50, 126), (84, 110)], (122, 78, 42))
    c.line([(33, 79), (67, 65)], 4, CRM, False)
    c.rect(0, 6, 100, 42, DRED)
    c.text("新货到", 50, 13, 27, YEL, 1.25)
    c.text("先到先买", 50, 130, 15, BLK, 1.15)


@P(NAVY)
def cinema(c, g):
    c.circ(66, 58, 23, (222, 196, 120))
    c.poly([(0, 118), (0, 84), (14, 80), (14, 70), (26, 70), (26, 86), (46, 82), (46, 94), (100, 88), (100, 118)], (14, 20, 34))
    tower(c, 80, 38, 60, (14, 20, 34))
    man(c, 34, 50, 64, (192, 130, 90), (12, 12, 18), (12, 12, 18))
    c.rect(0, 110, 100, 40, DRED)
    c.text("电影", 50, 5, 32, YEL, 1.2, 1.2)
    c.text("今晚8点", 50, 119, 21, WHT, 1.2, .98)


@P(CRM)
def missing(c, g):
    c.rect(0, 4, 100, 36, BLK)
    c.text("寻人", 50, 8, 28, WHT, 1.2, 1.3)
    c.rect(24, 45, 52, 52, (150, 138, 116))
    man(c, 50, 47, 50, (206, 184, 150), (44, 38, 34))
    c.lines(10, 102, 80, 5, 5, 2.4, (70, 62, 54), g)
    strips(c, g, (120, 110, 96), (70, 62, 54))


@P(YEL)
def evac(c, g):
    for i in range(-2, 12):
        for y in (0, 138):
            c.poly([(i * 14, y), (i * 14 + 7, y), (i * 14 + 15, y + 12), (i * 14 + 8, y + 12)], BLK)
    c.text("撤离", 50, 18, 36, BLK, 1.1, 1.1)
    c.text("通知", 50, 59, 23, BLK, 1.15, 1.2)
    c.rect(16, 89, 56, 25, BLK)
    c.rect(72, 97, 12, 17, BLK)
    for i in range(4):
        c.rect(20 + i * 13, 93, 9, 8, YEL)
    for q in (28, 68):
        c.circ(q, 115, 6, BLK)
        c.circ(q, 115, 2.6, YEL)
    c.lines(14, 124, 72, 2, 5, 2.2, BLK, g)


@P(WHT)
def noentry(c, g):
    c.circ(50, 46, 37, RED)
    c.rect(22, 39, 56, 14, WHT)
    c.text("禁止", 50, 90, 25, BLK, 1.15, 1.15)
    c.text("入内", 50, 119, 25, BLK, 1.15, 1.15)


@P(YEL)
def radiation(c, g):
    c.frame(3, 3, 94, 144, 3, BLK)
    for a in (90, 210, 330):
        c.pie(50, 48, 36, a - 30, a + 30, BLK)
    c.circ(50, 48, 12, YEL)
    c.circ(50, 48, 7.5, BLK)
    c.text("辐射", 50, 88, 27, BLK, 1.1, 1.1)
    c.text("危险", 50, 119, 23, RED, 1.15, 1.15)


@P((214, 220, 206))
def vodka(c, g):
    for x, w in ((4, 11), (24, 8), (72, 12), (92, 8)):
        c.rect(x, 0, w, 150, (236, 236, 226))
        for k in range(13):
            yy = k * 12 + g.uniform(0, 8)
            c.rect(x + (0 if g.random() < .5 else w * .45), yy, w * .55, 2.2, (50, 48, 46))
    bottle(c, 50, 12, 92, (78, 128, 96), (232, 228, 214), DRED)
    c.rect(0, 106, 100, 44, GRN)
    c.text("白桦酒", 50, 113, 26, WHT, 1.25)


@P(OCH)
def repair(c, g):
    c.circ(33, 42, 26, BLK)
    c.circ(33, 42, 21, CRM)
    c.line([(33, 42), (33, 26)], 3.4, BLK)
    c.line([(33, 42), (45, 48)], 3.4, BLK)
    for i in range(12):
        a = math.tau * i / 12
        c.circ(33 + 17 * math.cos(a), 42 + 17 * math.sin(a), 1.4, BLK)
    c.poly([(62, 24), (78, 24), (80, 48), (94, 56), (95, 66), (60, 66)], DRED)
    c.rect(59, 66, 37, 5, BLK)
    c.text("修表", 50, 80, 30, BLK, 1.2, 1.25)
    c.text("修鞋", 50, 115, 28, DRED, 1.1, 1.3)


@P(PUR)
def dance(c, g):
    c.circ(50, 68, 38, (206, 120, 92))
    c.circ(43, 42, 6.5, (34, 20, 40))
    c.poly([(36, 50), (50, 50), (52, 76), (54, 106), (46, 106), (43, 82), (39, 106), (31, 106), (35, 76)], (34, 20, 40))
    c.circ(58, 46, 6, DRED)
    c.poly([(53, 53), (63, 53), (62, 68), (80, 100), (48, 104), (54, 68)], DRED)
    c.line([(47, 54), (72, 48), (80, 38)], 4, (34, 20, 40))
    note(c, 8, 40, 14, YEL)
    note(c, 82, 62, 11, YEL)
    c.text("舞会", 50, 4, 26, YEL, 1.1, 1.45)
    c.rect(0, 112, 100, 38, (40, 22, 44))
    c.text("周六7点", 50, 121, 21, WHT, 1.2, .98)


@P(DRED)
def home(c, g):
    c.rays(50, 100, 20, (146, 36, 28), .07)
    house(c, 54, 80, 46, CRM, DRED)
    c.line([(16, 112), (28, 100), (28, 60)], 6, BLK)
    c.circ(28, 55, 5, BLK)
    c.rect(0, 109, 100, 4, CRM)
    c.text("守住", 50, 7, 28, YEL, 1.2, 1.3)
    c.text("家园", 50, 118, 27, WHT, 1.15, 1.3)


@P((196, 210, 206))
def water(c, g):
    drop(c, 50, 78, 23, (48, 104, 142))
    c.ring(50, 78, 15, 3.5, (150, 190, 204), 100, 190)
    for i in range(3):
        c.ring(50, 70, 36 + i * 8, 2.4, (80, 130, 156), 40, 140)
    c.text("节约", 50, 5, 23, (28, 64, 96), 1.2, 1.35)
    c.text("用水", 50, 119, 27, (28, 64, 96), 1.2, 1.35)


@P((198, 164, 104))
def furs(c, g):
    c.poly([(50, 40), (60, 46), (84, 40), (80, 54), (66, 60), (68, 84), (86, 94), (80, 104), (62, 94), (56, 98), (52, 116), (46, 116), (44, 98), (38, 94), (20, 104), (14, 94), (32, 84), (34, 60), (20, 54), (16, 40), (40, 46)], (112, 66, 34))
    c.poly([(50, 37), (58, 49), (50, 61), (42, 49)], (134, 82, 44))
    c.text("收购", 50, 6, 27, BLK, 1.15, 1.3)
    c.text("皮毛", 50, 120, 26, DRED, 1.2, 1.3)


@P(ORG)
def soda(c, g):
    c.rays(50, 62, 16, (222, 124, 46), .05)
    for i in range(16):
        c.circ(g.uniform(6, 94), g.uniform(8, 100), g.uniform(1.4, 4.6), (236, 180, 110))
    bottle(c, 50, 10, 88, (150, 52, 26), CRM, TEAL, TEAL)
    c.rect(0, 103, 100, 47, CRM)
    c.text("汽水", 50, 110, 32, TEAL, 1.3, 1.25)


@P((222, 216, 198))
def room(c, g):
    c.text("出租房", 50, 9, 25, (34, 50, 110), 1.05, 1.0, .012, g)
    house(c, 50, 62, 34, (34, 50, 110), (222, 216, 198))
    c.lines(10, 94, 80, 5, 6, 2.2, (60, 70, 120), g)
    strips(c, g, (120, 120, 130), (60, 70, 120))


@P(YEL)
def circus(c, g):
    c.rays(50, 60, 14, RED, .2)
    c.poly([(50, 24), (90, 66), (84, 66), (84, 102), (16, 102), (16, 66), (10, 66)], CRM)
    for i in range(4):
        c.poly([(50, 24), (18 + i * 18, 66), (27 + i * 18, 66)], DRED)
        c.rect(18 + i * 18, 66, 9, 36, DRED)
    c.poly([(42, 102), (50, 74), (58, 102)], BLK)
    c.poly([(50, 24), (50, 8), (66, 15)], NAVY)
    c.rect(0, 102, 100, 48, NAVY)
    c.text("马戏", 50, 109, 33, YEL, 1.25, 1.25)


@P(WHT)
def blood(c, g):
    drop(c, 50, 64, 26, RED)
    c.poly([(50, 80), (33, 62), (36, 53), (44, 52), (50, 59), (56, 52), (64, 53), (67, 62)], WHT)
    c.text("献血", 50, 99, 31, DRED, 1.15, 1.3)
    c.lines(14, 138, 72, 2, 5, 2.2, GRY, g)


@P(BLK)
def shelter(c, g):
    c.rect(4, 4, 92, 66, YEL)
    for i in range(6):
        c.rect(10, 28 + i * 7, 14 + i * 12, 7.2, BLK)
    c.circ(30, 10, 4.4, BLK)
    arrow(c, 66, 30, 40, 8, BLK, .55)
    c.text("防空洞", 50, 79, 26, YEL, 1.15)
    arrow(c, 50, 128, 78, 14, YEL)


@P((214, 206, 188))
def outage(c, g):
    bulb(c, 50, 38, 21, (70, 68, 66), BLK)
    c.line([(18, 10), (82, 80)], 8, RED)
    c.line([(82, 10), (18, 80)], 8, RED)
    c.text("停电", 50, 87, 30, BLK, 1.15, 1.3)
    c.text("通知", 50, 122, 22, BLK, 1.05, 1.3)


@P(GRN)
def wearmask(c, g):
    c.circ(50, 52, 44, (90, 130, 76))
    mask(c, 50, 42, 26, (206, 196, 160), (70, 96, 96), BLK)
    c.rect(0, 98, 100, 52, BLK)
    c.text("戴好", 50, 102, 20, YEL, 1.05, 1.4)
    c.text("面具", 50, 126, 20, YEL, 1.05, 1.4)


@P(TEAL)
def hiring(c, g):
    gear(c, 64, 64, 24, OCH, TEAL)
    c.line([(12, 104), (42, 54)], 8, CRM)
    c.poly([(26, 46), (42, 38), (58, 56), (50, 63), (40, 54), (32, 57)], CRM)
    c.text("招工", 50, 6, 30, WHT, 1.25, 1.3)
    c.rect(0, 106, 100, 44, CRM)
    c.text("有饭有房", 50, 112, 19, TEAL, 1.15, 1.05)
    c.lines(12, 137, 76, 2, 5, 2.2, GRY, g)


@P((232, 214, 170))
def bread(c, g):
    c.circ(50, 64, 36, (172, 104, 44), 22)
    c.rect(14, 64, 72, 14, (150, 86, 36))
    for i in range(4):
        c.line([(26 + i * 15, 48), (32 + i * 15, 66)], 4.4, (222, 168, 92))
    for x in (12, 88):
        c.line([(x, 96), (x, 16)], 2, OCH)
        for k in range(6):
            c.circ(x - 3.4, 20 + k * 7, 2.4, OCH, 4)
            c.circ(x + 3.4, 20 + k * 7, 2.4, OCH, 4)
    c.rect(0, 100, 100, 50, BRN)
    c.text("面包", 50, 107, 34, (236, 206, 130), 1.2, 1.25)


@P(WHT)
def barber(c, g):
    for i in range(-3, 9):
        c.poly([(0, i * 24), (20, i * 24 - 22), (20, i * 24 - 12), (0, i * 24 + 10)], RED)
        c.poly([(0, i * 24 + 12), (20, i * 24 - 10), (20, i * 24), (0, i * 24 + 22)], NAVY)
    c.line([(40, 14), (74, 72)], 6, BLK)
    c.line([(84, 14), (50, 72)], 6, BLK)
    c.ring(44, 82, 12, 4.6, BLK)
    c.ring(80, 82, 12, 4.6, BLK)
    c.text("理发", 61, 103, 34, NAVY, 1.2, 1.02)


@P((70, 112, 62))
def football(c, g):
    c.rect(0, 70, 100, 80, (54, 92, 50))
    c.ring(50, 76, 45, 2.4, WHT)
    c.circ(50, 64, 27, WHT)
    c.poly([(50 + 10 * math.cos(math.tau * i / 5 - 1.57), 64 + 10 * math.sin(math.tau * i / 5 - 1.57)) for i in range(5)], BLK)
    for i in range(5):
        a = math.tau * i / 5 - 1.57
        c.line([(50 + 10 * math.cos(a), 64 + 10 * math.sin(a)), (50 + 19 * math.cos(a), 64 + 19 * math.sin(a))], 2, BLK)
        c.circ(50 + 23 * math.cos(a), 64 + 23 * math.sin(a), 4.2, BLK)
    c.text("球赛", 50, 4, 28, YEL, 1.2, 1.4)
    c.text("周日", 50, 114, 28, WHT, 1.25, 1.35)


@P((196, 172, 126))
def wanted(c, g):
    c.frame(4, 4, 92, 142, 2, (70, 50, 34))
    c.text("通缉", 50, 10, 29, (56, 34, 24), 1.15, 1.35)
    c.rect(24, 45, 52, 52, (164, 138, 96))
    man(c, 50, 47, 50, (206, 178, 130), (56, 34, 24), (56, 34, 24))
    c.text("5000", 50, 104, 24, DRED, 1.6)
    c.lines(14, 134, 72, 2, 5, 2.2, (90, 66, 46), g)


@P(RED)
def labour(c, g):
    c.rays(22, 108, 24, (190, 62, 36), .04)
    gear(c, 66, 54, 22, YEL, RED, 12)
    c.poly([(0, 116), (0, 84), (34, 74), (56, 46), (68, 52), (62, 74), (40, 100), (22, 116)], CRM)
    c.line([(44, 78), (76, 24)], 6, BLK)
    c.rect(66, 12, 24, 13, BLK)
    c.rect(0, 112, 100, 38, CRM)
    c.text("劳动光荣", 50, 121, 19.5, DRED, 1.25, .99)


@P((38, 34, 34))
def coal(c, g):
    flame(c, 50, 8, 74, ORG, YEL)
    for i in range(14):
        x, y = g.uniform(6, 94), g.uniform(82, 98)
        c.poly([(x - 8, y + 5), (x - 3, y - 6), (x + 6, y - 5), (x + 9, y + 4), (x + 2, y + 8)], (66, 60, 60) if i % 2 else (20, 18, 18))
    c.rect(0, 102, 100, 48, YEL)
    c.text("卖煤", 50, 110, 31, BLK, 1.15, 1.25)


@P((206, 198, 176))
def radio(c, g):
    tower(c, 50, 34, 82, DRED)
    for i in range(4):
        c.ring(50, 26, 12 + i * 10, 3.4, NAVY, 305, 415)
        c.ring(50, 26, 12 + i * 10, 3.4, NAVY, 125, 235)
    c.rect(0, 112, 100, 38, NAVY)
    c.text("白塔电台", 50, 120, 20.5, WHT, 1.2, .95)


@P((72, 132, 128))
def hygiene(c, g):
    c.poly([(14, 98), (14, 62), (26, 60), (46, 42), (56, 46), (50, 60), (74, 58), (84, 64), (80, 86), (62, 98)], (226, 190, 150))
    for i in range(4):
        c.line([(54, 64 + i * 8), (80 - i * 3, 65 + i * 8)], 1.4, (150, 104, 78))
    for i in range(18):
        x, y, r = g.uniform(8, 92), g.uniform(36, 102), g.uniform(2, 6)
        c.circ(x, y, r, (222, 234, 230))
        c.circ(x + r * .2, y + r * .2, r * .72, (150, 190, 188))
    c.text("注意", 50, 5, 24, WHT, 1.1, 1.4)
    c.text("卫生", 50, 111, 32, WHT, 1.25, 1.3)


@P((24, 22, 34))
def concert(c, g):
    c.poly([(50, 0), (6, 104), (94, 104)], (70, 62, 74))
    c.poly([(30, 100), (34, 62), (72, 58), (76, 100)], (12, 10, 14))
    c.rect(34, 78, 38, 5, CRM)
    for i in range(6):
        c.rect(36 + i * 6, 78, 2.2, 3, BLK)
    note(c, 34, 24, 24, YEL)
    c.text("音乐会", 50, 111, 25, YEL, 1.1, 1.05)


@P((216, 176, 70))
def bulbs(c, g):
    c.rays(50, 44, 18, (236, 208, 120), .1)
    bulb(c, 50, 38, 22, (250, 240, 196), BLK)
    c.line([(42, 44), (47, 32), (53, 44), (58, 32)], 1.8, ORG)
    c.rect(0, 92, 100, 58, DRED)
    c.text("电灯", 50, 98, 30, WHT, 1.2, 1.3)
    c.text("2元", 50, 133, 13, YEL, 1.2)


@P((22, 28, 48))
def curfew(c, g):
    c.circ(50, 44, 30, (226, 214, 160))
    c.circ(62, 36, 26, (22, 28, 48))
    c.text("宵禁", 50, 80, 33, WHT, 1.15, 1.25)
    c.text("21:00", 50, 121, 22, (214, 84, 60), 1.5)


@P(OCH)
def safety(c, g):
    man(c, 50, 34, 58, (204, 150, 108), BLK, None, NAVY)
    c.pie(50, 50, 27, 180, 360, ORG, 36)
    c.rect(45, 15, 10, 34, YEL)
    c.rect(17, 48, 66, 6, ORG)
    c.rect(0, 92, 100, 58, NAVY)
    c.text("安全", 50, 97, 23, YEL, 1.2, 1.4)
    c.text("生产", 50, 124, 22, WHT, 1.2, 1.4)


@P((196, 204, 206))
def institute(c, g):
    tower(c, 50, 22, 84, (240, 240, 234), .2)
    for a in (0, 60, 120):
        r = math.radians(a)
        p = []
        for i in range(41):
            t = math.tau * i / 40
            x, y = 40 * math.cos(t), 13 * math.sin(t)
            p.append((50 + x * math.cos(r) - y * math.sin(r), 50 + x * math.sin(r) + y * math.cos(r)))
        c.line(p, 2.6, TEAL, False)
    c.circ(50, 50, 6, RED)
    c.rect(0, 104, 100, 46, TEAL)
    c.text("研究", 50, 108, 20, WHT, 1.15, 1.4)
    c.text("为了明天", 50, 132, 15, YEL, 1.2, 1.1)


@P(BLK)
def dontlisten(c, g):
    c.circ(50, 50, 36, (196, 188, 168), 30)
    c.circ(50, 50, 17, DRED)
    c.circ(50, 50, 7, BLK)
    c.line([(10, 88), (90, 14)], 9, RED)
    c.text("别听", 50, 91, 28, WHT, 1.15, 1.3)
    c.text("别出门", 50, 125, 20, RED, 1.2, 1.2)


@P((188, 178, 152))
def news(c, g):
    c.text("白塔日报", 50, 5, 18, BLK, 1.25, 1.08)
    c.rect(4, 26, 92, 1.4, BLK)
    c.rect(6, 31, 58, 34, (92, 88, 80))
    tower(c, 35, 35, 28, (190, 184, 166))
    for x in (6, 37):
        c.lines(x, 70, 27, 13, 5.6, 2.3, (84, 78, 70), g)
    c.lines(68, 31, 26, 20, 5.6, 2.3, (84, 78, 70), g)


@P((206, 200, 184))
def decree(c, g):
    c.rect(38, 6, 24, 3, DRED)
    c.text("通知", 50, 13, 19, BLK, 1.1, 1.4)
    c.lines(10, 40, 80, 14, 6, 2.4, (60, 56, 52), g)
    c.ring(72, 126, 13, 2.6, (170, 50, 44))
    tower(c, 72, 119, 15, (170, 50, 44), .3)


@P(DRED)
def eye(c, g):
    c.poly([(6, 56), (30, 34), (50, 28), (70, 34), (94, 56), (70, 76), (50, 82), (30, 76)], CRM)
    c.circ(50, 55, 19, NAVY)
    c.circ(50, 55, 9, BLK)
    c.circ(56, 48, 4, WHT)
    c.text("看到怪人", 50, 92, 19.5, YEL, 1.15, 1.0)
    c.text("请通知我们", 50, 122, 16.2, WHT, 1.2, .98)


@P((214, 206, 186))
def paperrest(c, g):
    for i in range(6):
        c.poly([(g.uniform(-10, 110), g.uniform(0, 150)) for _ in range(5)], tuple(int(q + g.uniform(-14, 10)) for q in (222, 214, 196)))
    c.rect(0, 0, 100, 36, (170, 70, 56))
    c.text("安全", 50, 6, 24, (228, 216, 196), 1.1, 1.3)
    c.lines(12, 52, 76, 9, 8, 2.6, (150, 140, 124), g)


@P((46, 92, 120))
def travel(c, g):
    c.circ(76, 36, 12, YEL)
    c.poly([(0, 92), (22, 46), (40, 76), (58, 40), (100, 96), (100, 112), (0, 112)], (230, 232, 226))
    c.poly([(0, 100), (22, 62), (42, 92), (60, 60), (100, 108), (0, 112)], (120, 150, 160))
    for i in range(9):
        x = 6 + i * 11.4
        c.poly([(x - 7, 112), (x, 78 + (i * 7) % 12), (x + 7, 112)], (24, 58, 52))
    c.text("第四林场", 50, 6, 18, WHT, 1.25, 1.1)
    c.text("到北方去", 50, 120, 20, YEL, 1.2, 1.0)


def leaflets(g):
    """Small ones: 100 x 100 units."""
    out = []

    def L(bg, f):
        c = Cv(100, 100, bg, 4)
        f(c)
        out.append(c.im)
    L(YEL, lambda c: (c.frame(0, 0, 100, 100, 8, BLK), c.poly([(54, 14), (28, 56), (48, 56), (42, 88), (74, 42), (54, 42)], BLK)))
    L(WHT, lambda c: c.text("没货", 50, 28, 44, DRED, 1.2))
    L((204, 196, 170), lambda c: (c.text("收旧书", 50, 12, 30, NAVY, 1.1), c.lines(10, 54, 80, 5, 8, 3.4, (70, 70, 90), g)))
    L((190, 60, 46), lambda c: c.text("请进", 50, 28, 44, WHT, 1.2))
    L(WHT, lambda c: c.lines(10, 12, 80, 9, 9, 3.6, (90, 84, 78), g))
    L((210, 214, 200), lambda c: (c.circ(50, 38, 26, (60, 60, 64)), c.circ(50, 38, 19, (190, 200, 196)), c.text("修表", 50, 68, 24, BLK, 1.1, 1.2)))
    L((150, 178, 186), lambda c: (c.text("通", 50, 10, 46, NAVY, 1.2), c.rect(10, 64, 80, 4, NAVY), c.lines(12, 74, 76, 2, 10, 4, NAVY, g)))
    L((226, 206, 150), lambda c: c.text("卖", 50, 16, 66, DRED, 1.1))
    L(WHT, lambda c: (c.frame(2, 2, 96, 96, 4, RED), c.text("危险", 50, 30, 40, RED, 1.15)))
    L((58, 96, 56), lambda c: c.text("有水", 50, 28, 44, WHT, 1.2))
    L((222, 220, 210), lambda c: (man(c, 50, 10, 74, (196, 176, 150), (50, 44, 42)), c.rect(6, 86, 88, 8, BLK)))
    L((200, 110, 40), lambda c: c.text("停", 50, 14, 70, WHT, 1.1))
    L((30, 52, 96), lambda c: c.text("12", 48, 22, 56, WHT, 1.5))
    L((30, 52, 96), lambda c: c.text("7", 50, 22, 56, WHT, 1.5))
    L((30, 52, 96), lambda c: c.text("北街", 50, 30, 40, WHT, 1.2, 1.05))
    L((30, 52, 96), lambda c: c.text("中街", 50, 30, 40, WHT, 1.2, 1.05))
    return out


# ------------------------------------------------------------------ age
def noise(g, w, h, sc, oct_=4):
    out = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    for o in range(oct_):
        n = max(2, int(math.ceil(max(w, h) / sc * 2 ** o)) + 3)
        a = g.random((n, n)).astype(np.float32)
        f = 2 ** o / sc
        out += amp * map_coordinates(a, [y * f + .7, x * f + .7], order=1, mode="wrap")
        tot += amp
        amp *= .55
    return out / tot


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def age(im, g, k=1.0):
    """Printed long ago: ink worn off in spots, folds, damp, dust; a lighter rim of bare paper."""
    a = np.asarray(im.convert("RGB"), np.float32) / 255.0
    h, w = a.shape[:2]
    lum = a.mean(-1, keepdims=True)
    a = lum + (a - lum) * .88
    paper = np.array([.80, .755, .65], np.float32)
    n1 = noise(g, w, h, w * .5)
    n2 = noise(g, w, h, w * .09)
    n3 = noise(g, w, h, 3.0, 2)
    worn = ss(.6, .74, n2 * .62 + n1 * .38) * .55 * k + (n3 - .5) * .16
    a = a + (paper - a) * np.clip(worn + .05, 0, 1)[..., None]
    for ax, qs in ((1, (.5,)), (0, (.33, .67))):            # it was folded once
        for q in qs:
            m = w if ax else h
            d = np.abs(np.arange(m) - (q + g.uniform(-.01, .01)) * m)
            f = (np.exp(-(d / 1.6) ** 2) * .34 - np.exp(-((d - 3.5) / 2.5) ** 2) * .16).astype(np.float32)
            f = np.broadcast_to(f[None, :] if ax else f[:, None], (h, w))[..., None]
            a = a + (paper * 1.05 - a) * np.clip(f, 0, 1) + np.clip(f, -1, 0) * a
    damp = ss(.56, .6, n1) * (1 - ss(.6, .72, n1))
    a = a * (1 - .16 * damp * k)[..., None] * (.86 + .26 * noise(g, w, h, w * .3))[..., None]
    ex = np.minimum(np.arange(w), np.arange(w)[::-1])[None, :]
    ey = np.minimum(np.arange(h), np.arange(h)[::-1])[:, None]
    rim = ss(9, 2, np.minimum(ex, ey) + (n2 - .5) * 9)
    a = a + (paper * .96 - a) * (rim * .7)[..., None]
    return np.clip(a, 0, 1)


def posters():
    out = np.zeros((2048, 2048, 4), np.float32)
    assert len(LIST) == 40, len(LIST)
    for i, (nm, bg, f) in enumerate(LIST):
        g = np.random.default_rng(500 + i)
        c = Cv(100, 150, bg, 7.68)
        f(c, g)
        src = np.asarray(c.im.resize((256, 384), Image.NEAREST))
        gone = (src[..., 0] == 255) & (src[..., 1] == 0) & (src[..., 2] == 255)
        x, y = i % 8 * 256, i // 8 * 384
        a = age(c.im.resize((256, 384), Image.BOX), g)
        a[gone] = (.62, .58, .5)                            # or mip maps would show a pink rim
        out[y:y + 384, x:x + 256, :3] = a
        out[y:y + 384, x:x + 256, 3] = np.where(gone, 0, 1)
    g = np.random.default_rng(77)
    for i, im in enumerate(leaflets(g)):
        out[1920:, i * 128:i * 128 + 128, :3] = age(im.resize((128, 128), Image.BOX), np.random.default_rng(900 + i), .7)
        out[1920:, i * 128:i * 128 + 128, 3] = 1
    save("posters", out)


# ------------------------------------------------------------------ marks on walls
def m_off(seed, size, kind):
    """Where a wall has lost its skin. kind 0: a wide field, 1: a smaller one with bays and islands, 2: from the ground up,
    3: below the eaves. r: 0 .. .3 only the paint is gone and raw plaster shows, above that the bricks, the higher the
    farther from the broken edge; g: which way the edge looks (.5 flat, more: to the light); b: noise; alpha: anything gone."""
    g = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / size * 2 - 1
    n = noise(g, size, size, size * .3, 6) - .5
    n2 = noise(g, size, size, size * .07, 4) - .5
    if kind in (2, 3):                                      # from one edge of the cell to a ragged line
        up = (1 - y) * .5 if kind == 2 else (y + 1) * .5
        xw = np.abs(x * 1.08 + (noise(g, size, size, size * .22, 4) - .5) * .9)
        line = (.66 if kind == 2 else .5) * np.clip(1 - xw ** 2.6, 0, 1) - .06
        d = (line - up) * 1.5 + n * 1.05 * ss(.0, .25, line) + n2 * .42
        d -= ss(.86, .98, np.abs(x)) * 2 + ss(.84, .98, up) * 2
    else:
        q = (np.abs(x * .96) ** 2.4 + np.abs(y * (1.18 if kind == 0 else 1.02)) ** 2.4) ** (1 / 2.4)
        d = (.66 if kind == 0 else .5) - q + n * (1.5 if kind == 0 else 1.9) + n2 * .5
        d -= ss(.8, .98, np.maximum(np.abs(x), np.abs(y))) * 2

    def tidy(m, least):                                     # no dust, no pinholes
        for v in (True, False):
            lb, k = label(m == v)
            if k:
                sz = np.bincount(lb.ravel())
                sz[0] = 0
                m = np.where((sz < least)[lb] & (lb > 0), not v, m)
        return m
    paint = tidy(d > 0, size * size * .0006)                # the paint
    n3 = noise(g, size, size, size * .16, 5) - .5
    plast = tidy((d > .15 + .1 * n2) & (d + n3 * 1.1 > .2), size * size * .0012) & paint       # and the plaster under it
    soft = gaussian_filter(paint.astype(np.float32), 1.1)
    di = distance_transform_edt(plast).astype(np.float32)
    r = np.where(plast, .36 + .64 * np.clip(di / 30, 0, 1), .0)
    e = gaussian_filter(plast.astype(np.float32), 4.0) * .72 + gaussian_filter(paint.astype(np.float32), 3.0) * .28
    gy, gx = np.gradient(e)
    rim = np.clip(-(gx * .55 + gy * .84) * 9, -1, 1)        # the light comes from the upper left
    return np.stack([gaussian_filter(r, .8), .5 + .5 * rim, n2 + .5, np.clip((soft - .3) / .4, 0, 1)], -1)


def streaks(seed, w, h, n, sharp, taper=.75):
    """What water carries down from a sill or a rusty bolt."""
    g = np.random.default_rng(seed)
    x = np.arange(w, dtype=np.float32)[None, :]
    y = (np.arange(h, dtype=np.float32) / h)[:, None]
    a = np.zeros((h, w), np.float32)
    for i in range(n):
        c = g.uniform(.1, .9) * w
        s = g.uniform(1.2, 9) * w / 256 * sharp
        ln = g.beta(1.6, 1.8) * .95 + .05
        wob = gaussian_filter(np.cumsum(g.normal(0, .12, h)) * w / 256, 8)[:, None]
        prof = np.clip(1 - y / ln, 0, 1) ** taper * ss(0, .015, y)
        a += g.uniform(.25, 1.0) * prof * np.exp(-((x - c - wob) / (s * (1 + .5 * y))) ** 2)
    m = max(w, h)
    a *= .62 + .7 * noise(g, m, m, 14, 3)[:h, :w]
    return np.clip(a, 0, 1)


def crack(seed, size=256):
    g = np.random.default_rng(seed)
    im = Image.new("L", (size * 2, size * 2), 0)
    d = ImageDraw.Draw(im)

    def go(x, y, a, ln, w):
        p = [(x, y)]
        while ln > 0:
            a += g.normal(0, .34)
            s = g.uniform(8, 22)
            x += math.cos(a) * s
            y += math.sin(a) * s
            p.append((x, y))
            ln -= s
            if w > 2.2 and g.random() < .16:
                go(x, y, a + g.choice([-1, 1]) * g.uniform(.5, 1.1), ln * .6, w * .6)
        d.line(p, fill=255, width=max(2, int(w)), joint="curve")
    go(size * .95, 14, 1.6 + g.uniform(-.3, .3), size * 1.85, 5.2)
    return np.clip(np.asarray(im.resize((size, size), Image.BOX), np.float32) / 255 * 1.2, 0, 1)


def brush(seed, w, h, f, rough=.5, drip=0):
    """Something painted by hand: f draws white on black, 2.56 px of the atlas per unit."""
    g = np.random.default_rng(seed)
    c = Cv(w / 2.56, h / 2.56, (0, 0, 0), 5.12)
    f(c, g)
    a = np.array(c.im.convert("L"), np.float32) / 255
    H, W = a.shape
    for _ in range(drip):
        x = int(g.uniform(.1, .9) * W)
        ys = np.nonzero(a[:, x] > .5)[0]
        if len(ys):
            r = g.uniform(1.4, 3.2)
            a[ys[-1]:min(H - 2, ys[-1] + int(g.uniform(.04, .16) * H)), max(0, int(x - r)):int(x + r)] = 1
    a = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).resize((w, h), Image.BOX), np.float32) / 255
    s = max(w, h)
    n = noise(g, s, s, 26, 4)[:h, :w] * .6 + noise(g, s, s, 5, 2)[:h, :w] * .4
    return np.clip(a * (1 - rough * ss(.48, .7, n)), 0, 1)


def worn_text(seed, w, h, f, keep=.62):
    """Painted on a wall years ago: whole patches have come off with the plaster."""
    a = brush(seed, w, h, f, .5)
    g = np.random.default_rng(seed + 1)
    s = max(w, h)
    n = noise(g, s, s, 90, 5)[:h, :w] * .72 + noise(g, s, s, 7, 2)[:h, :w] * .28
    return a * ss(1 - keep - .1, 1 - keep + .05, n)


def marks():
    S = 256
    F = (255, 255, 255)
    out = np.zeros((2048, 2048, 4), np.float32)

    def put(cx, cy, a):
        if a.ndim == 2:
            a = np.stack([np.ones_like(a), np.full_like(a, .5), np.full_like(a, .5), a], -1)
        h, w = a.shape[:2]
        out[cy * S:cy * S + h, cx * S:cx * S + w] = a
    # rows 0 and 1: plaster off, four large ones
    for i in range(4):
        put(i * 2, 0, m_off([61, 52, 53, 44][i], 512, i))
    # row 2: streaks below sills 4, rust 2, damp foot 2
    for i in range(4):
        put(i, 2, streaks(60 + i, 256, 256, [9, 16, 12, 22][i], [1.2, .7, 1.8, .5][i]))
    for i in range(2):
        put(4 + i, 2, streaks(70 + i, 256, 256, [5, 8][i], [.9, .5][i], .6))
    for i in range(2):
        g = np.random.default_rng(80 + i)
        y = np.arange(256, dtype=np.float32)[:, None] / 255
        put(6 + i, 2, ss(.0, .5, y - .62 + (noise(g, 256, 256, 70, 5) - .5) * 1.1) * (.7 + .5 * noise(g, 256, 256, 12, 3)) * .9)
    # row 3: cracks 4, soot 2, blotches 2
    for i in range(4):
        put(i, 3, crack(90 + i))
    y, x = np.mgrid[0:256, 0:256].astype(np.float32) / 256
    for i in range(2):
        n = noise(np.random.default_rng(100 + i), 256, 256, 60, 5)
        wd = .22 + .2 * (1 - y)
        put(4 + i, 3, np.clip((1 - ss(wd - .12, wd + .12, np.abs(x - .5) + (n - .5) * .3)) * ss(.02, .4, y + (n - .5) * .3) * (.55 + .7 * n), 0, 1))
    for i in range(2):
        n = noise(np.random.default_rng(110 + i), 256, 256, 80, 5)
        put(6 + i, 3, ss(.0, .5, .78 - np.hypot(x * 2 - 1, y * 2 - 1) + (n - .5) * 1.5) * (.6 + .5 * n))

    # row 4: things people wrote
    def chai(c, g):
        c.ring(50, 50, 45, 6, F, 8, 352)
        c.text("拆", 50, 24, 52, F, 1.25)

    def tally(c, g):
        for k in range(2):
            for i in range(4):
                c.line([(8 + k * 46 + i * 9, 30 + g.uniform(-4, 4)), (9 + k * 46 + i * 9, 66 + g.uniform(-4, 4))], 2.6, F)
            c.line([(3 + k * 46, 62), (42 + k * 46, 34)], 2.6, F)

    def tag(c, g):
        c.line([(8 + i * 5.6 + g.uniform(-3, 3), 50 + 26 * math.sin(i * 1.9) * g.uniform(.5, 1.1)) for i in range(16)], 5, F)
        c.line([(10, 88), (92, 80)], 4, F)
    put(0, 4, brush(120, S, S, chai, .4, 5))
    put(1, 4, brush(121, S, S, lambda c, g: (c.line([(10, 52), (84, 48)], 9, F), c.line([(58, 24), (88, 48), (62, 76)], 9, F)), .4, 3))
    put(2, 4, brush(122, S, S, lambda c, g: c.text("有人", 50, 30, 44, F, .8, 1.0, .02, g), .35, 3))
    put(3, 4, brush(123, S, S, lambda c, g: c.text("别进", 50, 30, 44, F, 1.1, 1.0, .025, g), .35, 6))
    put(4, 4, brush(124, S, S, lambda c, g: (c.line([(12, 12), (88, 88)], 10, F), c.line([(88, 12), (12, 88)], 10, F)), .4, 4))
    put(5, 4, brush(125, S, S, tally, .3))
    put(6, 4, brush(126, S, S, lambda c, g: c.text("没水", 50, 30, 44, F, .9, 1.0, .02, g), .35, 4))
    put(7, 4, brush(127, S, S, tag, .25, 4))
    # rows 5 to 7: big painted advertisements, 4 x 1 cells each
    for i, (t, sx) in enumerate([("白桦酒", 1.4), ("劳动光荣", 1.1), ("汽水2元", 1.15), ("安全生产", 1.1), ("白塔公园", 1.1)]):
        put(i % 2 * 4, 5 + i // 2, worn_text(130 + i, 1024, 256, lambda c, g: c.text(t, 200, 12, 76, F, 1.35, sx), .74))
    for i, f in enumerate([lambda c, g: bottle(c, 50, 3, 94, F, (0, 0, 0), F, F), lambda c, g: c.rect(0, 14, 100, 72, F),
                           lambda c, g: arrow(c, 50, 50, 92, 22, F), lambda c, g: tower(c, 50, 14, 84, F, .22)]):
        put(4 + i, 7, worn_text(140 + i, S, S, f, .76))
    save("wallmarks", out)


def save(name, a):
    im = Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8), "RGBA")
    p = os.path.join(OUT, name + ".png")
    im.save(p, optimize=True)
    print(p, im.size, os.path.getsize(p) // 1024, "KB")


if __name__ == "__main__":
    what = sys.argv[1:] or ["posters", "marks"]
    if "posters" in what:
        posters()
    if "marks" in what:
        marks()
