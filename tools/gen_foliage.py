"""Foliage and bark for the plants of the HD 3D view, drawn needle by needle (no downloaded material).

    python -I tools/gen_foliage.py                  everything
    python -I tools/gen_foliage.py leaf [names]     only the foliage atlas (names: only these twigs are drawn anew)
    python -I tools/gen_foliage.py bark [names]     only the bark array

Writes into assets/tex/:
  pine_a.png      foliage atlas: colour (shade between the needles painted in), alpha = cut-out
  pine_n.png      normal xy, the snow that stays on it in winter (how thick: round clumps, free tips), how deep inside the
                  twig (1 = on top)
  pine_bark_a.png, pine_bark_n.png   array of barks (COLS x ROWS slices, 1 m around the trunk x 2 m up): colour + height;
                  normal xy, roughness, occlusion
and scripts/view3d/flora_cells.gd: where each twig lies in the atlas, how big it is, and how its edge has to be cut in
the smaller mipmaps so that it neither dissolves nor grows fat (Flora3D, leaf.gdshader).

A twig is built in space - stem, side twigs, hundreds of single needles around each - and painted from the back to the
front as seen from above. At 68 px per metre (1080p) a pixel is 1.5 cm: there one sees the last shoots of a spruce as thin
fingers with gaps of two pixels between them, and the long needles of a pine one by one; the rest is for larger screens.
"""
import os, sys, math, time
import numpy as np, cv2
from scipy.ndimage import gaussian_filter
from scipy.special import erf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "tex")
CACHE = os.path.join(os.environ.get("TEMP", "."), "gp_foliage")
PPM = 256            # px per metre in the atlas
SS = 4               # drawn this many times larger
UP = np.array([0.0, 0.0, 1.0])


def col(*c):
    return np.array(c, np.float64)


def mix(a, b, k):
    k = np.asarray(k, np.float64)
    if k.ndim == 1:
        k = k[:, None]
    return np.asarray(a) * (1.0 - k) + np.asarray(b) * k


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def unit(v):
    v = np.asarray(v, np.float64)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


# ------------------------------------------------------------------ a twig in space
class Twig:
    """x to the right, y along the twig, z towards the eye (m); the origin is the middle of the lower edge."""

    def __init__(self, w, h, seed):
        self.w, self.h = w, h
        self.g = np.random.default_rng(seed)
        self.seg = []        # arrays of segments: a, b (n,3), wa, wb (n), ca, cb (n,3), roll (n), bias (n)

    def add(self, a, b, wa, wb, ca, cb=None, roll=0.0, bias=0.0):
        a, b = np.atleast_2d(np.asarray(a, np.float64)), np.atleast_2d(np.asarray(b, np.float64))
        n = len(a)
        full = lambda q: np.broadcast_to(np.asarray(q, np.float64), (n,)).copy()
        f3 = lambda q: np.broadcast_to(np.asarray(q, np.float64), (n, 3)).copy()
        self.seg.append((a, b, full(wa), full(wb), f3(ca), f3(ca if cb is None else cb), full(roll), full(bias)))

    def wood(self, pts, r0, r1, c):
        """Round stick along pts: three strips, so that it has a lit and a shaded side."""
        pts = np.asarray(pts, np.float64)
        n = len(pts) - 1
        t = np.linspace(0, 1, n + 1)
        r = r0 + (r1 - r0) * t
        e = unit((pts[1:] - pts[:-1]) * [1, 1, 0])
        p = np.stack([-e[:, 1], e[:, 0], np.zeros(n)], -1)
        p = np.concatenate([p, p[-1:]])
        v = self.g.uniform(.85, 1.15, n)[:, None]
        for s, k, rl in ((-.62, .8, -.8), (.62, .95, .8), (0.0, 1.12, 0.0)):
            o = p * (r * s)[:, None]
            self.add(pts[:-1] + o[:-1], pts[1:] + o[1:], r[:-1] * .9, r[1:] * .9, c * k * v, c * k * v, rl, .002 if s == 0 else 0.0)

    def needles(self, pts, n, ln, w, open_, c0, c1, under=.5, t0=0.0, t1=1.0, curl=.15, taper=.25, tip=.2, var=.16, roll=.5, rows=None):
        """n needles on the stretch t0..t1 of the twig pts, all around it. open_: angle to the twig (lo, hi); under: how many
        of those that point away from the eye are left; tip: how much they close in towards the end of the twig; rows: they
        stand evenly in rows on these sides (0: right, pi / 2: towards the eye)."""
        g = self.g
        pts = np.asarray(pts, np.float64)
        d = np.linalg.norm(pts[1:] - pts[:-1], axis=1)
        s = np.concatenate([[0], np.cumsum(d)])
        s /= max(s[-1], 1e-9)
        t = t0 + (t1 - t0) * (np.sort(g.random(n)) if rows is None else (np.arange(n) + g.uniform(.15, .85, n)) / n)
        i = np.clip(np.searchsorted(s, t, side="right") - 1, 0, len(pts) - 2)
        f = ((t - s[i]) / np.maximum(s[i + 1] - s[i], 1e-9))[:, None]
        p = pts[i] * (1 - f) + pts[i + 1] * f
        ax = unit(pts[i + 1] - pts[i])
        side = unit(np.cross(ax, UP) + [1e-6, 0, 0])
        up = np.cross(side, ax)
        ph = g.uniform(0, math.tau, n) if rows is None else np.resize(np.asarray(rows), n) + g.normal(0, .16, n)
        keep = (np.sin(ph) > -.5 * (rows is not None)) | (g.random(n) < under)
        p, ax, side, up, ph, t = p[keep], ax[keep], side[keep], up[keep], ph[keep], t[keep]
        n = len(p)
        tt = (t - t0) / max(t1 - t0, 1e-9)
        al = g.uniform(open_[0], open_[1], n) * (1 - tip * tt)
        out = side * np.cos(ph)[:, None] + up * np.sin(ph)[:, None]
        dr = ax * np.cos(al)[:, None] + out * np.sin(al)[:, None]
        l = ln * g.uniform(1 - var * 1.6, 1 + var, n) * (1 - taper * tt)
        k = np.clip(.5 + .5 * np.sin(ph) + g.uniform(-.25, .25, n), 0, 1) * .7 + .3 * tt        # those on top and at the end are fresh
        a = mix(c0, c1, np.clip(k, 0, 1)) * g.uniform(1 - var, 1 + var, n)[:, None]
        m = p + dr * (l * .55)[:, None]
        bend = ax * curl
        e = m + unit(dr + bend + g.normal(0, .06, (n, 3))) * (l * .45)[:, None]
        rl = g.uniform(-roll, roll, n)
        self.add(p, m, w * .85, w, a * .72, a, rl)
        self.add(m, e, w, w * .4, a, a * 1.22, rl)

    def leaves(self, p, d, ln, wd, c, tilt=.6):
        """Small leaves (n,3) at p pointing along d: a lit and a shaded half each."""
        g = self.g
        n = len(p)
        d = unit(d)
        side = unit(np.cross(d, UP) + [1e-6, 0, 0])
        ro = g.uniform(-tilt, tilt, n)
        for s, k in ((-1, .86), (1, 1.1)):
            o = side * np.cos(ro)[:, None] * s
            o[:, 2] += np.sin(ro) * s
            prof = (0.0, .75, 1.0, .72, .05)
            q = [p + d * (ln * f / 4.0)[:, None] + o * (wd * prof[f] * .25)[:, None] for f in range(5)]
            for f in range(4):
                self.add(q[f], q[f + 1], np.maximum(wd * prof[f] * .55, .002), np.maximum(wd * prof[f + 1] * .55, .002), c * k * (.94 + .04 * f), None, ro * .8 + s * .25, .001 * f)

    def trim(self, margin=.018):
        """Cuts the empty rims off; the foot of the twig stays in the middle of the lower edge."""
        pts = np.concatenate([np.concatenate([s[0], s[1]]) for s in self.seg])
        self.w = round(min(self.w, 2 * (np.abs(pts[:, 0]).max() + margin)) * PPM / 2) * 2 / PPM
        self.h = round(min(self.h, pts[:, 1].max() + margin) * PPM) / PPM

    def draw(self):
        W, H = int(round(self.w * PPM)) * SS, int(round(self.h * PPM)) * SS
        A = np.zeros((H, W, 4), np.float32)
        B = np.zeros((H, W, 4), np.float32)        # normal x, y, height, 1
        a, b, wa, wb, ca, cb, ro, bias = [np.concatenate([s[i] for s in self.seg]) for i in range(8)]
        d = unit(b - a)
        nn = unit(UP - d * d[:, 2:3])
        nn = nn * np.cos(ro)[:, None] + np.cross(d, nn) * np.sin(ro)[:, None]
        e = (b - a)[:, :2]
        l = np.linalg.norm(e, axis=1, keepdims=True)
        e = np.where(l > 1e-5, e / np.maximum(l, 1e-9), [0.0, 1.0])
        p = np.stack([-e[:, 1], e[:, 0]], -1)
        k = PPM * SS
        sh = lambda q: np.stack([(q[:, 0] + self.w * .5) * k, (self.h - q[:, 1]) * k], -1)
        xa, xb = sh(a[:, :2]), sh(b[:, :2])
        pp = np.stack([p[:, 0], -p[:, 1]], -1) * k * .5
        poly = np.stack([xa - pp * wa[:, None], xa + pp * wa[:, None], xb + pp * wb[:, None], xb - pp * wb[:, None]], 1)
        poly = np.round(poly * 16).astype(np.int32)
        z = (a[:, 2] + b[:, 2]) * .5
        c = (ca + cb) * .5
        for i in np.argsort(z + bias, kind="stable"):
            cv2.fillConvexPoly(A, poly[i], (c[i, 0], c[i, 1], c[i, 2], 1.0), cv2.LINE_8, 4)
            cv2.fillConvexPoly(B, poly[i], (nn[i, 0], nn[i, 1], z[i], 1.0), cv2.LINE_8, 4)
        w, h = W // SS, H // SS
        A = cv2.resize(A, (w, h), interpolation=cv2.INTER_AREA)
        B = cv2.resize(B, (w, h), interpolation=cv2.INTER_AREA)
        al = A[..., 3:4]
        rgb = np.where(al > .002, A[..., :3] / np.maximum(al, .002), 0)
        nz = np.where(al > .002, B[..., :3] / np.maximum(al, .002), 0)
        # what lies under other needles gets less light
        hz = nz[..., 2]
        occ = np.zeros_like(hz)
        for s, g_ in ((4, .035), (11, .07), (26, .12)):
            cov = gaussian_filter(al[..., 0], s) + 1e-4
            occ += np.clip((gaussian_filter(hz * al[..., 0], s) / cov - hz) / g_, -.35, 1.0) * np.minimum(cov * 1.3, 1.0)
        ao = np.clip(1.0 - .36 * occ, .3, 1.12)
        rgb = rgb * ao[..., None]
        rgb = bleed(rgb, al)
        n = np.dstack([nz[..., 0] * .5 + .5, nz[..., 1] * .5 + .5, snow_on(al[..., 0], self.g), np.clip(ao / 1.12, 0, 1)])
        return np.dstack([np.clip(rgb, 0, 1), al[..., 0]]).astype(np.float32), n.astype(np.float32)


def snow_on(al, g):
    """How thick snow lies on a twig, 0..1: domes on what is broad enough to carry them."""
    n1, n2 = [gaussian_filter(g.random(al.shape), s, mode="wrap") for s in (13, 34)]
    n1, n2 = [(n - n.min()) / (n.max() - n.min()) for n in (n1, n2)]
    m = gaussian_filter(al, 5) * (.25 + .85 * n1 + .35 * n2) > .60
    d = cv2.distanceTransform(np.pad(m.astype(np.uint8), 1), cv2.DIST_L2, 5)[1:-1, 1:-1]
    return gaussian_filter(np.sqrt(1 - (1 - np.clip(d / 12.0, 0, 1)) ** 2) * (.60 + .40 * n2), 1.2)


def bleed(rgb, al):
    """Colour runs on into the empty parts, so that the smaller mipmaps keep their tone."""
    fill, w = rgb * (al > .02), (al > .02).astype(np.float64)
    out = np.where(al > .02, rgb, 0)
    for s in (2, 5, 12, 30, 80):
        fb = np.dstack([gaussian_filter(rgb[..., i] * al[..., 0], s) for i in range(3)])
        wb = gaussian_filter(al[..., 0], s)[..., None]
        m = (w < .5) & (wb > 1e-3)
        out = np.where(m, fb / np.maximum(wb, 1e-6), out)
        w = np.where(m, 1.0, w)
    return out


def path(g, p, d, ln, n=8, bend=(0, 0, 0), wob=.05):
    """A slightly crooked line from p along d; bend: how it turns on its way."""
    p, d = np.asarray(p, np.float64), unit(d)
    out = [p]
    for i in range(n):
        d = unit(d + np.asarray(bend) / n + g.normal(0, wob, 3) / math.sqrt(n))
        p = p + d * ln / n
        out.append(p)
    return np.array(out)


def along(pts, t):
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(pts[1:] - pts[:-1], axis=1))])
    s /= s[-1]
    i = int(np.clip(np.searchsorted(s, t, side="right") - 1, 0, len(pts) - 2))
    f = (t - s[i]) / max(s[i + 1] - s[i], 1e-9)
    return pts[i] * (1 - f) + pts[i + 1] * f, unit(pts[i + 1] - pts[i])


# ------------------------------------------------------------------ colours (sRGB)
STEM = col(.285, .215, .165)
GREY = col(.36, .33, .30)
S0, S1 = col(.104, .122, .082), col(.405, .430, .285)          # spruce: in the shade, on top
P0, P1 = col(.122, .146, .104), col(.420, .450, .315)          # pine: bluer, lighter
D0, D1 = col(.170, .128, .098), col(.385, .305, .225)             # dead needles
LICH = col(.47, .52, .42)


# ------------------------------------------------------------------ the twigs
SIDES = (.12, math.pi - .12, .12, math.pi - .12, math.pi * .5)


def finger(T, p, a, rise, ln, c0, c1, droop=-.2, bare=.0):
    """Last shoot of a spruce: short needles in two rows and a light one on top."""
    g = T.g
    q = path(g, p, (math.cos(a), math.sin(a), rise), ln, 4, (0, .15, droop), .09)
    T.wood(q, .0034, .002, STEM * .75)
    T.needles(q, max(8, int(ln * 270)), .029, .0082, (.72, 1.0), c0, c1, 1.0, bare, 1.0, taper=.38, tip=.45, var=.14, rows=SIDES)
    return q


def spruce(seed, w=1.5, h=2.0, dead=0.0, gaps=.05, c0=S0, c1=S1, dens=1.0, reach=.70):
    """A spruce branch from above: side twigs, on them shoots like the fingers of a comb, short needles along those."""
    T = Twig(w, h, seed)
    g = T.g
    ln = h * .955
    stem = path(g, (0, 0, 0), (g.uniform(-.04, .04), 1, 0), ln, 14, (g.uniform(-.15, .15), 0, -.12), .07)
    T.wood(stem, .012, .0035, STEM * .85)
    y, s = .05, 1
    while y < .965:
        prof = (ss(-.10, .2, y) * .5 + .5) * (1 - y) ** .80 + .05
        l = reach * prof * g.uniform(.66, 1.14)
        p, ax = along(stem, y)
        a0 = math.atan2(ax[1], ax[0]) - s * math.radians(g.uniform(54, 68) - 22 * y)
        y += g.uniform(.030, .044) / (dens * h / 2.0) * (.8 + .4 * prof)
        s = -s
        if g.random() < gaps:
            continue
        brown = g.random() < dead
        lo = g.random() < .3                        # some hang below the others
        rise = g.uniform(-.28, .16) - (.25 if lo else 0)
        q = path(g, p - [0, 0, .05 if lo else 0], (math.cos(a0), math.sin(a0), rise), l, 7, (0, .30, -.35), .11)
        T.wood(q, .0058, .0028, STEM * .8)
        v = g.uniform(.84, 1.12) * (.62 if lo else 1.0)
        n0, n1 = (D0 * v, D1 * v) if brown else (mix(c0, c1, .05) * v, mix(c0, c1, .62 + .38 * y) * v)
        t, e = .05 / max(l, .1), 1
        while t < .97:
            b, bx = along(q, t)
            fl = (.175 * (1 - t) ** .8 * min(1.0, l / .40) ** .5 + .045) * g.uniform(.72, 1.2)
            ba = math.atan2(bx[1], bx[0]) + e * g.uniform(.62, .86) * (1 - .25 * t)
            if not (brown and g.random() < .45) and g.random() > gaps * .6:
                finger(T, b, ba, bx[2] + g.uniform(-.3, .25), fl, n0, n1)
            e = -e
            t += g.uniform(.030, .043) / max(l, .05) / dens
        if not brown or g.random() < .6:
            T.needles(q, max(8, int(l * 150)), .030, .0084, (.65, .95), n0, n1, 1.0, .10, 1.0, taper=.3, tip=.4, rows=SIDES)
    if dead < 1.0:
        T.needles(stem, int(h * 110 * dens), .031, .0086, (.6, .95), mix(c0, c1, .2), c1, 1.0, .25, 1.0, taper=.2, tip=.3, rows=SIDES)
    return T


def spruce_bare(seed, w=1.1, h=1.7, lichen=.5):
    """A dead branch from inside the crown: grey sticks, a few brown needles, beards of lichen."""
    T = Twig(w, h, seed)
    g = T.g
    stem = path(g, (0, 0, 0), (0, 1, 0), h * .95, 12, (g.uniform(-.2, .2), 0, -.1), .12)
    T.wood(stem, .017, .004, GREY * .8)
    y, s = .08, 1
    while y < .96:
        l = .46 * (1 - y) ** .6 * g.uniform(.5, 1.1)
        p, ax = along(stem, y)
        a = math.radians(g.uniform(50, 80))
        q = path(g, p, (s * math.sin(a), math.cos(a), g.uniform(-.4, .3)), l, 7, (0, .2, -.5), .22)
        T.wood(q, .0075, .003, GREY * g.uniform(.6, .95))
        for j in range(int(l / .11)):
            b, bx = along(q, g.uniform(.15, .95))
            r = path(g, b, bx + g.normal(0, .7, 3), g.uniform(.05, .16), 4, (0, 0, -.4), .25)
            T.wood(r, .0045, .0025, GREY * g.uniform(.6, .95))
            if g.random() < .16:
                T.needles(r, 9, .05, .010, (.6, 1.1), D0, D1, .5)
        if g.random() < lichen:
            for j in range(3):
                b, bx = along(q, g.uniform(.1, .95))
                c = LICH * g.uniform(.7, 1.0)
                for e in range(5):
                    r = path(g, b, (g.normal(0, .5), g.normal(-.3, .6), .4), g.uniform(.04, .10), 4, (0, -.4, 0), .5)
                    T.wood(r, .0045, .0025, c)
        s = -s
        y += g.uniform(.05, .085)
    return T


def curtain(seed, w=1.5, h=.72, c0=S0, c1=S1):
    """What hangs from a spruce branch, seen from the side: the branch runs along the upper edge."""
    T = Twig(w, h, seed)
    g = T.g
    stem = np.array([[x, h - .035 - .03 * (x / w) ** 2, 0] for x in np.linspace(-w * .48, w * .48, 12)])
    x = -w * .47
    while x < w * .47:
        e = 1 - abs(x / (w * .5)) ** 2.5
        l = (h - .1) * (.3 + .7 * e) * g.uniform(.35, 1.0)
        p = np.array([x, h - .05, g.uniform(-.06, .06)])
        q = path(g, p, (g.uniform(-.35, .35), -1, g.uniform(-.2, .2)), l, 8, (g.uniform(-.2, .2), -.3, 0), .12)
        T.wood(q, .0052, .0028, STEM * .9)
        v = g.uniform(.72, 1.1)
        n0, n1 = c0 * v, mix(c0, c1, .82) * v
        T.needles(q, int(l * 200), .030, .0084, (.6, .95), n0, n1, 1.0, .02, 1.0, taper=.3, tip=.4, rows=SIDES)
        t, k = .06, 1
        while t < .93:
            b, bx = along(q, t)
            finger(T, b, math.atan2(bx[1], bx[0]) + k * g.uniform(.42, .72), g.uniform(-.25, .25), (.13 * (1 - t) + .045) * g.uniform(.7, 1.25), n0, n1, 0.0)
            k = -k
            t += g.uniform(.034, .052) / l
        x += g.uniform(.075, .125)
    T.needles(stem, 250, .030, .0086, (.7, 1.1), c0, mix(c0, c1, .7), 1.0, rows=SIDES)
    return T


def leader(seed, w=.8, h=1.25, c0=S0, c1=S1):
    """Top of a spruce, upright, from the side."""
    T = Twig(w, h, seed)
    g = T.g
    stem = path(g, (0, 0, 0), (g.uniform(-.05, .05), 1, 0), h * .95, 10, wob=.05)
    T.wood(stem, .010, .0035, STEM)
    for y in np.arange(.03, .86, .075):
        for s in (-1, 1):
            p, ax = along(stem, min(.98, y + g.uniform(-.02, .02)))
            l = (.40 * (1 - y) ** 1.2 + .06) * g.uniform(.62, 1.12)
            a = math.pi * .5 - s * math.radians(g.uniform(58, 76) - 24 * y)
            q = path(g, p, (math.cos(a), math.sin(a), g.uniform(-.4, .4)), l, 6, (0, .6, 0), .1)
            T.wood(q, .005, .0028, STEM * .9)
            v = g.uniform(.84, 1.1)
            n1 = mix(c0, c1, .62 + .38 * y) * v
            T.needles(q, int(l * 200), .030, .0084, (.65, .95), c0 * v, n1, 1.0, 0, 1.0, taper=.3, tip=.4, rows=SIDES)
            t, e = .12, 1
            while t < .9:
                b, bx = along(q, t)
                finger(T, b, math.atan2(bx[1], bx[0]) + e * g.uniform(.6, .85), g.uniform(-.2, .2), (.12 * (1 - t) + .04) * g.uniform(.7, 1.2), c0 * v, n1, 0.0)
                e = -e
                t += g.uniform(.032, .046) / l
    T.needles(stem, 130, .034, .0088, (.5, .9), c0, c1, 1.0, .3, 1.0, rows=SIDES)
    return T


def burst(T, q, c0, c1, ln=.28, n=21, back=.10, wide=2.4):
    """End of a pine shoot: long thin needles that radiate from its last piece like a star, each tip free in the air."""
    g = T.g
    tip, ax = along(q, 1.0)
    az = math.atan2(ax[1], ax[0])
    #   how many, length, width, rise above the twig, colour from .. to, height
    for m, l, wd, lo, hi, k0, k1, z in ((n - 5, ln * .95, .0115, -.75, -.2, .0, .3, -.03), (n, ln, .0135, -.15, .4, .4, 1.0, .0), (n // 2, ln * .82, .0125, .5, 1.1, .65, 1.0, .03)):
        e = np.linspace(-wide, wide, m) + g.normal(0, 1.1 / m, m)
        el = g.uniform(lo, hi, m)
        d = np.stack([np.cos(az + e) * np.cos(el), np.sin(az + e) * np.cos(el), np.sin(el)], -1)
        o = tip - ax * (back * (np.abs(e) / wide) * g.uniform(.6, 1.2, m))[:, None] + [0, 0, z]
        l = (l * g.uniform(.78, 1.10, m) * (1 - .12 * np.abs(e) / wide))[:, None]
        c = mix(c0, c1, g.uniform(k0, k1, m)) * g.uniform(.86, 1.12, m)[:, None]
        mid = o + d * l * .55
        end = mid + unit(d + g.normal(0, .07, (m, 3)) + ax * .10) * l * .45
        ro = g.uniform(-.5, .5, m)
        T.add(o, mid, wd * .85, wd, c * .74, c, ro)
        T.add(mid, end, wd, wd * .5, c, c * 1.2, ro)


def pine(seed, w=1.9, h=1.6, c0=P0, c1=P1, shoots=6, brown=.07, dead=False, long_=.28, apart=.50):
    """End of a Scots pine branch: bare forked twigs, at the end of each a star of long needles, air between the stars."""
    T = Twig(w, h, seed)
    g = T.g
    bark = mix(STEM, col(.46, .29, .17), .5)
    main = path(g, (0, 0, 0), (g.uniform(-.1, .1), 1, .05), h * .78, 9, (g.uniform(-.35, .35), 0, .15), .16)
    T.wood(main, .016, .008, bark)
    ends = [(main, 0.0)]
    for i in range(shoots - 1):
        s = 1 if i % 2 else -1
        for k in range(60):                     # until its star stands free of the others
            t = .16 + .66 * (i + g.random()) / (shoots - 1)
            p, ax = along(main, t)
            a = math.radians(g.uniform(34, 74) - 10 * t)
            base = math.atan2(ax[1], ax[0])
            lo = g.random() < .3
            l = (.78 - .36 * t) * g.uniform(.7, 1.2)
            q = path(g, p, (math.cos(base + s * a), math.sin(base + s * a), g.uniform(-.45, -.1) if lo else g.uniform(.0, .5)), l, 7, (0, .45, .35), .14)
            if min(np.linalg.norm((q[-1] - e[0][-1])[:2]) for e in ends) > apart * (1 - k * .006):
                break
        T.wood(q, .010, .006, bark * g.uniform(.85, 1.05))
        ends.append((q, .2 if lo else 0.0))
    for q, low in ends:
        v = g.uniform(.86, 1.12) * (1.0 - low)
        if dead:
            T.needles(q, 22, long_ * .62, .0115, (.5, 1.2), D0 * v, D1 * v, .8, .7, 1.0, taper=.1, var=.25)
            continue
        if g.random() < brown * 3:          # last year's, yellowing
            T.needles(q, 7, long_ * .8, .011, (.8, 1.3), D0, D1 * 1.05, .7, .55, .75, taper=0)
        burst(T, q, c0 * v, c1 * v, long_)
    return T


def star(seed, w=.60, c0=P0, c1=P1, ln=.27):
    """A bundle of pine needles seen from its end."""
    T = Twig(w, w, seed)
    g = T.g
    o = np.array([0, w * .5, 0.0])
    for n, l, wd, lo, hi, k0, k1 in ((12, ln * .92, .0115, .0, .4, .0, .3), (19, ln, .0135, .0, .45, .4, 1.0), (9, ln * .9, .0125, .6, 1.15, .75, 1.0)):
        ph = (np.arange(n) + g.uniform(.1, .9, n)) * math.tau / n
        el = g.uniform(lo, hi, n)
        d = np.stack([np.cos(ph) * np.cos(el), np.sin(ph) * np.cos(el), np.sin(el)], -1)
        l = l * g.uniform(.74, 1.08, n)
        a = mix(c0, c1, g.uniform(k0, k1, n)) * g.uniform(.86, 1.12, n)[:, None]
        p = o + d * .008 + [0, 0, .05 * k1]
        m = p + d * (l * .55)[:, None]
        e = m + unit(d + g.normal(0, .08, (n, 3)) + [0, 0, .1]) * (l * .45)[:, None]
        T.add(p, m, wd * .8, wd, a * .72, None, g.uniform(-.5, .5, n))
        T.add(m, e, wd, wd * .5, a, a * 1.2, g.uniform(-.5, .5, n))
    T.wood([o + [0, -.012, .1], o + [0, .012, .11]], .010, .008, STEM * 1.1)
    return T


def twiggy(T, p, d, l, r, c, depth, ends, g, droop=-.3, wob=.22, fork=(.35, .9)):
    q = path(g, p, d, l, 7, (0, 0, droop), wob)
    T.wood(q, r, r * .5, c * g.uniform(.85, 1.15))
    ends.append((q, depth))
    if depth <= 0:
        return
    for i in range(int(g.integers(3, 6))):
        t = g.uniform(.25, .95)
        b, bx = along(q, t)
        a = math.atan2(bx[1], bx[0]) + (1 if i % 2 else -1) * g.uniform(*fork)
        twiggy(T, b, (math.cos(a), math.sin(a), bx[2] + g.uniform(-.3, .3)), l * g.uniform(.42, .68) * (1.15 - .4 * t), r * .6, c, depth - 1, ends, g, droop, wob, fork)


def leafy(seed, w, h, cols, ln, wd, n, bark, fans=3, spread=.32, r=.011, depth=2, droop=-.3, reach=.72, hang=0.0):
    """Twigs with small leaves: birch, willow."""
    T = Twig(w, h, seed)
    g = T.g
    ends = []
    for k in range(fans):
        a = (k - (fans - 1) * .5) * spread + g.uniform(-.08, .08)
        twiggy(T, (g.uniform(-.015, .015), 0, 0), (math.sin(a), math.cos(a), g.uniform(-.1, .2)), h * reach * g.uniform(.8, 1.05) * (1 - .1 * abs(k - (fans - 1) * .5)), r, bark, depth, ends, g, droop)
    qs = [q for q, dd in ends if dd < depth]
    P, D = [], []
    for i in range(n):
        q = qs[g.integers(0, len(qs))]
        t = g.uniform(.1, 1.0) ** .7
        b, bx = along(q, t)
        a = math.atan2(bx[1], bx[0]) + g.choice([-1, 1]) * g.uniform(.4, 1.3)
        P.append(b + [0, 0, g.uniform(-.02, .03)])
        D.append((math.cos(a), math.sin(a) - hang, g.uniform(-.7, .25)))
    P, D = np.array(P), np.array(D)
    ok = (np.abs(P[:, 0]) < w * .5 - ln * .9) & (P[:, 1] < h - ln * 1.1) & (P[:, 1] > ln)
    P, D = P[ok], D[ok]
    n = len(P)
    k = np.clip(g.beta(1.3, 1.6, n), 0, 1)
    c = mix(cols[0], cols[1], k)
    odd = g.random(n) < .14
    c[odd] = cols[2]
    c *= g.uniform(.8, 1.18, n)[:, None] * (.82 + .25 * ss(-.05, .05, P[:, 2]))[:, None]
    T.leaves(P, D, ln * g.uniform(.65, 1.15, n), wd * g.uniform(.65, 1.15, n), c)
    return T


def juniper(seed, w=.46, h=1.1, c0=col(.135, .152, .105), c1=col(.42, .435, .30)):
    """Upright plume of a juniper: short stiff needles that stand off on all sides."""
    T = Twig(w, h, seed)
    g = T.g
    stem = path(g, (0, 0, 0), (g.uniform(-.05, .05), 1, 0), h * .93, 10, wob=.08)
    T.wood(stem, .011, .004, STEM)
    y, s = .05, 1
    while y < .97:
        p, ax = along(stem, y)
        l = (.24 * (1 - y) ** .5 * ss(-.15, .25, y) + .04) * g.uniform(.65, 1.15)
        a = math.radians(g.uniform(24, 50))
        q = path(g, p, (s * math.sin(a), math.cos(a), g.uniform(-.3, .4)), l, 6, (0, .5, .1), .1)
        v = g.uniform(.84, 1.12)
        T.wood(q, .005, .003, STEM * .9)
        T.needles(q, int(l * 300), .034, .0092, (.85, 1.35), c0 * v, mix(c0, c1, .55 + .45 * y) * v, .6, 0, 1.0, taper=.35)
        s = -s
        y += g.uniform(.018, .034)
    T.needles(stem, 120, .034, .009, (.7, 1.2), c0, c1, .6, .4, 1.0)
    return T


def fern(seed, w=.56, h=1.0, c0=col(.10, .130, .068), c1=col(.365, .40, .205), broken=0.0):
    """Frond of a male fern: leaflets with teeth, longest in the lower third. Fewer than in nature: between them there must
    be 2 px of air in the game, or it is one big leaf."""
    T = Twig(w, h, seed)
    g = T.g
    ln = h * .96
    stem = path(g, (0, 0, 0), (0, 1, 0), ln, 14, (g.uniform(-.25, .25), 0, -.25), .03)
    T.wood(stem, .0065, .0025, col(.30, .28, .13))
    n = 13
    for i in range(n):
        t = .14 + .84 * i / n
        pl = w * .47 * (math.sin(math.pi * min(1.0, t * .80 + .17)) ** .8) * (1 - .30 * t) + .008
        for s in (-1, 1):
            if g.random() < broken:
                continue
            p, ax = along(stem, min(.995, t + g.uniform(-.006, .006)))
            a = math.atan2(ax[1], ax[0]) - s * (1.30 - .45 * t + g.uniform(-.06, .06))
            q = path(g, p, (math.cos(a), math.sin(a), g.uniform(-.1, .1)), pl, 6, (0, .22, -.25), .04)
            v = g.uniform(.84, 1.14)
            m = max(3, int(pl / .0155))
            P, D = [], []
            for j in range(m):
                b, bx = along(q, (j + .4) / m)
                for e in (-1, 1):
                    ba = math.atan2(bx[1], bx[0]) + e * 1.05
                    P.append(b)
                    D.append((math.cos(ba), math.sin(ba), .05))
            tt = np.repeat((np.arange(m) + .4) / m, 2)
            T.leaves(np.array(P), np.array(D), .027 * (1 - .70 * tt), .0150 * (1 - .4 * tt), mix(c0, c1, np.clip(.30 + .35 * t + .35 * tt + g.uniform(-.2, .2, 2 * m), 0, 1)) * v, .3)
            T.wood(q, .0045, .0015, mix(c0, c1, .8) * v)
    return T


def berry(seed, w=.5, h=.42, c0=col(.130, .155, .085), c1=col(.345, .385, .215), red=col(.40, .225, .155)):
    """Bilberry: thin green stalks with many small leaves, some of them already red."""
    T = Twig(w, h, seed)
    g = T.g
    P, D = [], []
    for k in range(11):
        a = (k - 5) * .20 + g.uniform(-.1, .1)
        q = path(g, (g.uniform(-.05, .05), 0, g.uniform(-.04, .04)), (math.sin(a), math.cos(a), g.uniform(-.2, .3)), h * g.uniform(.62, .95), 7, (0, 0, .1), .22)
        T.wood(q, .0045, .0025, mix(STEM, c1, .45))
        for j in range(22):
            b, bx = along(q, g.uniform(.18, 1.0))
            e = math.atan2(bx[1], bx[0]) + g.choice([-1, 1]) * g.uniform(.4, 1.2)
            P.append(b)
            D.append((math.cos(e), math.sin(e), g.uniform(-.3, .5)))
    P, D = np.array(P), np.array(D)
    ok = (np.abs(P[:, 0]) < w * .5 - .035) & (P[:, 1] < h - .04)
    P, D = P[ok], D[ok]
    n = len(P)
    c = mix(c0, c1, g.random(n))
    q = g.random(n) < .16
    c[q] = red
    T.leaves(P, D, .036 * g.uniform(.7, 1.15, n), .023 * g.uniform(.7, 1.1, n), c * g.uniform(.8, 1.2, n)[:, None])
    return T


def heath(seed, w=.5, h=.5, c0=col(.165, .155, .10), c1=col(.40, .36, .25), bloom=col(.46, .34, .375)):
    """Heather past its bloom: brown-green wiry stalks, dull pink at the ends."""
    T = Twig(w, h, seed)
    g = T.g
    for k in range(34):
        a = (k - 16.5) * .066 + g.uniform(-.12, .12)
        q = path(g, (g.uniform(-.05, .05), 0, g.uniform(-.05, .05)), (math.sin(a), math.cos(a), g.uniform(-.3, .3)), h * g.uniform(.55, .95), 7, (0, .2, 0), .18)
        v = g.uniform(.8, 1.15)
        T.wood(q, .004, .002, STEM * v)
        T.needles(q, 44, .017, .0075, (.5, 1.1), c0 * v, c1 * v, .6, .2, .8)
        if g.random() < .6:
            T.needles(q, 24, .016, .0085, (.5, 1.2), bloom * .75 * v, bloom * v, .6, .62, 1.0)
        else:
            T.needles(q, 16, .017, .008, (.5, 1.1), c0 * v, c1 * 1.1 * v, .6, .7, 1.0)
    return T


BIRCH = [col(.26, .245, .155), col(.50, .455, .29), col(.45, .355, .225)]
WILLOW = [col(.140, .158, .090), col(.345, .365, .225), col(.42, .375, .22)]
DRY = [col(.25, .17, .10), col(.42, .30, .18), col(.36, .20, .11)]

TWIGS = {
    "spruce_a": lambda: spruce(11, dens=1.2, reach=.76),
    "spruce_b": lambda: spruce(12, dens=1.2, reach=.76, gaps=.08),
    "spruce_c": lambda: spruce(13, gaps=.12, dead=.16, reach=.80),
    "spruce_d": lambda: spruce(14, dead=1.0, gaps=.22, dens=.75),
    "spruce_e": lambda: spruce_bare(15),
    "spruce_f": lambda: spruce_bare(16, w=.9, h=1.3, lichen=.8),
    "spruce_s": lambda: spruce(17, w=1.2, h=1.25, reach=.54, dens=1.15),
    "spruce_t": lambda: spruce(18, w=1.2, h=1.25, reach=.54, dens=1.1, gaps=.08),
    "curtain_a": lambda: curtain(21),
    "curtain_b": lambda: curtain(22),
    "leader": lambda: leader(23),
    "pine_a": lambda: pine(31),
    "pine_b": lambda: pine(32, shoots=7),
    "pine_c": lambda: pine(33, shoots=5),
    "pine_d": lambda: pine(34, dead=True),
    "star_a": lambda: star(35),
    "star_b": lambda: star(36),
    "birch_a": lambda: leafy(41, 1.0, 1.15, BIRCH, .060, .042, 170, col(.27, .20, .185), droop=-.5, hang=.5),
    "birch_b": lambda: leafy(42, 1.0, 1.15, BIRCH, .060, .042, 105, col(.27, .20, .185), droop=-.5, hang=.5),
    "willow_a": lambda: leafy(43, .9, 1.1, WILLOW, .078, .026, 420, col(.30, .24, .15), fans=4, spread=.26),
    "willow_b": lambda: leafy(44, .9, 1.1, WILLOW, .062, .040, 380, col(.28, .22, .16), fans=4, spread=.26),
    "dry_a": lambda: leafy(45, .9, 1.1, DRY, .055, .034, 46, col(.31, .25, .20), fans=4, spread=.26, depth=3, r=.010),
    "dry_b": lambda: leafy(46, .9, 1.1, DRY, .055, .034, 8, col(.36, .31, .26), fans=4, spread=.26, depth=3, r=.010),
    "juniper_a": lambda: juniper(51),
    "juniper_b": lambda: juniper(52),
    "fern_a": lambda: fern(53),
    "fern_b": lambda: fern(54, c0=col(.185, .130, .080), c1=col(.43, .325, .20), broken=.12),
    "berry": lambda: berry(55),
    "heath": lambda: heath(56),
}


def draw(name):
    t0 = time.time()
    T = TWIGS[name]()
    if not name.startswith(("star", "curtain")):
        T.trim()
    a, n = T.draw()
    print("  %-10s %4d x %-4d %6d strokes %.1f s  covers %.2f  mean %s" % (name, a.shape[1], a.shape[0], sum(len(s[0]) for s in T.seg), time.time() - t0, a[..., 3].mean(), np.round(a[a[..., 3] > .5][:, :3].mean(0), 3)), flush=True)
    return a, n


# ------------------------------------------------------------------ the atlas
WIDE = 2048
GAP = 10


def pack(cells):
    """Puts the twigs in rows, the tallest first. Returns {name: (x, y)} and the height used."""
    at, x, y, rowh = {}, GAP, GAP, 0
    left = sorted(cells, key=lambda k: -cells[k][0].shape[0])
    while left:
        row = next((k for k in left if x + cells[k][0].shape[1] + GAP <= WIDE), None)
        if row is None:
            x, y, rowh = GAP, y + rowh + GAP, 0
            continue
        at[row] = (x, y)
        x += cells[row][0].shape[1] + GAP
        rowh = max(rowh, cells[row][0].shape[0])
        left.remove(row)
    return at, y + rowh + GAP


def cuts(al):
    """Where the edge has to be cut in each mipmap so that a twig covers as much as it does at full size."""
    want = (al > .5).mean()
    out, a = [], al
    for k in range(6):
        out.append(float(np.quantile(a, 1.0 - want)) if want > 0 else .5)
        h, w = a.shape[0] // 2 * 2, a.shape[1] // 2 * 2
        a = a[:h, :w].reshape(h // 2, 2, w // 2, 2).mean((1, 3))
    return out


def atlas():
    cells = {}
    for nm in TWIGS:
        z = np.load(os.path.join(CACHE, nm + ".npz"))
        cells[nm] = (z["a"], z["n"])
    cells["solid"] = (np.ones((32, 32, 4), np.float32) * .5 + np.float32([0, 0, 0, .5]), np.full((32, 32, 4), .5, np.float32) * np.float32([1, 1, 0, 1]))
    at, used = pack(cells)
    high = (used + 127) // 128 * 128
    A, B = np.zeros((high, WIDE, 4), np.float32), np.zeros((high, WIDE, 4), np.float32)
    B[..., :2] = .5
    B[..., 3] = .7
    cut = []
    for nm, (x, y) in at.items():
        a, n = cells[nm]
        h, w = a.shape[:2]
        A[y:y + h, x:x + w] = a
        B[y:y + h, x:x + w] = n
        if nm != "solid":
            cut.append(cuts(a[..., 3]))
    A[..., :3] = bleed(A[..., :3].astype(np.float64), A[..., 3:4].astype(np.float64))
    save("pine_a.png", A)
    save("pine_n.png", B)
    cut = np.array(cut)
    print("  cut per mipmap: " + " ".join("%.2f (%.2f-%.2f)" % (cut[:, k].mean(), cut[:, k].min(), cut[:, k].max()) for k in range(6)))
    imp("pine_a.png", IMPORT_2D)
    imp("pine_n.png", IMPORT_2D)
    with open(os.path.join(ROOT, "scripts", "view3d", "flora_cells.gd"), "w", newline="\n", encoding="utf-8") as f:
        f.write("class_name FloraCells\nextends RefCounted\n## Where each twig lies in assets/tex/pine_a.png: x, y, width, height (parts of the picture), width and height in metres.\n"
                "## Its foot is the middle of the lower edge (curtain: the upper edge, star: the middle); solid: a full patch.\n## Written by tools/gen_foliage.py.\n\n")
        f.write("const SIZE := Vector2(%d, %d)\nconst C := {\n" % (WIDE, high))
        for nm in list(TWIGS) + ["solid"]:
            x, y = at[nm]
            h, w = cells[nm][0].shape[:2]
            f.write('\t"%s": [%.6f, %.6f, %.6f, %.6f, %.4f, %.4f],\n' % (nm, x / WIDE, y / high, w / WIDE, h / high, w / PPM, h / PPM))
        f.write("}\n")
    print("  atlas %d x %d, %.0f %% full" % (WIDE, high, 100 * sum(c[0].shape[0] * c[0].shape[1] for c in cells.values()) / (WIDE * high)))


# ------------------------------------------------------------------ bark (slices of 1 m x 2 m, without seams both ways)
BW, BH = 256, 512
BARKS = ["pine_low", "pine_up", "spruce", "birch", "dead", "moss", "rock", "rings", "snow", "litter"]
BCOLS, BROWS = 5, 2
vv, uu = np.mgrid[0:BH, 0:BW].astype(np.float64)


def noise(seed, lo=1.0, hi=256.0, beta=2.0, ax=1.0, ay=1.0):
    """Noise without seams, uniform in 0..1; frequencies in waves per metre; ax < 1 draws it out along v, ay < 1 along u."""
    g = np.random.default_rng(seed)
    f = np.fft.rfft2(g.standard_normal((BH, BW)))
    ky = np.fft.fftfreq(BH)[:, None] * BH * .5 * ay
    kx = np.fft.rfftfreq(BW)[None, :] * BW * ax
    k = np.sqrt(kx * kx + ky * ky)
    k[0, 0] = 1.0
    amp = k ** (-beta / 2.0) / (1.0 + (lo / k) ** 6) / (1.0 + (k / hi) ** 6)
    amp[0, 0] = 0.0
    z = np.fft.irfft2(f * amp, s=(BH, BW))
    z = (z - z.mean()) / (z.std() + 1e-9)
    return .5 + .5 * erf(z / math.sqrt(2.0))


def plates(seed, nu, nv, wob=.3, wseed=0):
    """Cells nu x nv per slice: distance to the second nearest minus the nearest point, number of the cell."""
    from scipy.spatial import cKDTree
    g = np.random.default_rng(seed)
    gy, gx = np.mgrid[0:nv, 0:nu]
    p = np.stack([gy.ravel() + g.uniform(.08, .92, nu * nv), gx.ravel() + g.uniform(.08, .92, nu * nv)], -1)
    f = max(nu, nv * .5)
    du, dv = [(noise(wseed + k, f * .5, f * 1.6, 2.6) - .5) * wob + (noise(wseed + k + 3, f * 2, f * 9, 1.6) - .5) * wob * .22 for k in (1, 2)]
    t = cKDTree(p % [nv, nu], boxsize=[nv, nu])
    q = np.stack([((vv + .5) / BH * nv + dv) % nv, ((uu + .5) / BW * nu + du) % nu], -1)
    d, i = t.query(q.reshape(-1, 2), k=2)
    return (d[:, 1] - d[:, 0]).reshape(BH, BW), d[:, 0].reshape(BH, BW), i[:, 0].reshape(BH, BW), g.random(nu * nv)[i[:, 0]].reshape(BH, BW)


def ramp(k, *cs):
    k = np.clip(k, 0.0, 1.0) * (len(cs) - 1)
    out = np.zeros(k.shape + (3,))
    for i in range(len(cs) - 1):
        t = np.clip(k - i, 0.0, 1.0)[..., None]
        seg = ((k >= i) & (k <= i + 1))[..., None]
        out = np.where(seg, cs[i] * (1 - t) + cs[i + 1] * t, out)
    return out


def mx(a, b, k):
    return a * (1 - k[..., None]) + np.asarray(b) * k[..., None]


def wblur(a, s):
    return gaussian_filter(a, s, mode="wrap")


def finish(rgb, h, rough, deep):
    """Adds normals and the shade in the cracks. deep: height of 1.0 in cm."""
    h = h.astype(np.float64)
    occ = np.clip(1 - np.clip(wblur(h, 5) - h, 0, 1) * 2.2 - np.clip(wblur(h, 14) - h, 0, 1) * 1.2, .25, 1)
    k = deep * .01 * PPM * .5
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    l = np.sqrt(gx * gx + gy * gy + 1)
    rough = np.broadcast_to(np.asarray(rough, np.float64), h.shape)
    return np.dstack([np.clip(rgb * (.45 + .55 * occ)[..., None], 0, 1), np.clip(h, 0, 1)]), np.dstack([-gx / l * .5 + .5, gy / l * .5 + .5, np.clip(rough, 0, 1), occ])


def b_pine_low():
    """Foot of an old pine: thick grey plates with deep reddish furrows between them, flaking in layers."""
    e, d, i, r = plates(101, 7, 7, .8, 110)
    e2, _, _, r2 = plates(102, 15, 20, .8, 120)
    n1, n2, n3 = noise(103, 2, 12, 2.0, ax=.5), noise(104, 8, 80, 1.6, ax=.5), noise(105, 40, 256, .8)
    fur = ss(.30, .05, e + (n2 - .5) * .16)
    step = ss(.10, .02, e2) * (1 - fur)
    h = .35 + .42 * ss(.0, .5, e) + .18 * r2 - .10 * step + (n2 - .5) * .16 - .45 * fur
    c = ramp(.45 * r2 + .35 * n1 + .2 * n3, col(.33, .275, .235), col(.425, .375, .33), col(.50, .465, .43))
    c = mx(c, col(.36, .225, .15), ss(.35, .05, e + (n2 - .5) * .3) * .55)
    c = mx(c, col(.115, .075, .055), fur * .88)
    c = mx(c, c * .62, step * .7)
    return finish(c * (.88 + .24 * n3)[..., None], h, .9, 3.4)


def b_pine_up():
    """Upper trunk of a pine: thin orange skin that peels in papery flakes."""
    e, d, i, r = plates(131, 9, 13, .9, 140)
    n1, n2, n3 = noise(133, 1.5, 9, 2.0), noise(134, 8, 90, 1.5, ay=.5), noise(135, 40, 256, .8)
    rim = ss(.13, .02, e + (n2 - .5) * .10)
    h = .5 + .22 * r + .12 * (n2 - .5) - .22 * rim
    c = ramp(.5 * r + .3 * n1 + .2 * n2, col(.40, .255, .165), col(.525, .345, .22), col(.62, .455, .315))
    c = mx(c, col(.27, .155, .09), rim * .75)
    c = mx(c, col(.43, .375, .325), ss(.55, .9, n1) * .6)
    return finish(c * (.90 + .2 * n3)[..., None], h, .82, 1.1)


def b_spruce():
    """Spruce: small round scales, grey-brown, streaks of resin."""
    e, d, i, r = plates(151, 12, 21, .9, 160)
    n1, n2, n3 = noise(153, 1.5, 10, 2.0, ax=.5), noise(154, 8, 90, 1.5), noise(155, 40, 256, .8)
    gap = ss(.22, .04, e + (n2 - .5) * .16)
    h = .4 + .34 * ss(0, .6, e) + .16 * r - .26 * gap
    c = ramp(.45 * r + .35 * n1 + .2 * n2, col(.27, .215, .18), col(.36, .305, .265), col(.455, .41, .375))
    c = mx(c, col(.115, .085, .07), gap * .8)
    c = mx(c, col(.56, .53, .47), ss(.93, .985, noise(156, 2, 60, 1.6, ax=.14)) * .6)
    return finish(c * (.88 + .24 * n3)[..., None], h, .9, 1.6)


def b_birch():
    """Birch: dirty white, short dark dashes across, black cracked scars."""
    n1, n2, n3 = noise(171, 1.5, 8, 2.2), noise(172, 10, 120, 1.4, ay=.25), noise(173, 40, 256, .8)
    c = ramp(.5 * n1 + .3 * n2 + .2 * n3, col(.50, .485, .455), col(.62, .61, .58), col(.70, .69, .665))
    h = .6 + (n2 - .5) * .14
    g = np.random.default_rng(174)
    S = 4
    m = np.zeros((BH * S, BW * S), np.float32)
    for k in range(210):
        x, y = g.uniform(0, BW), g.uniform(0, BH)
        l, t = g.uniform(3, 22) * (1 if g.random() < .85 else 2.2), g.uniform(.9, 2.3)
        for ox in (-BW, 0, BW):
            cv2.ellipse(m, (int((x + ox) * S), int(y * S)), (int(l * S * .5), int(t * S * .5)), 0, 0, 360, 1.0, -1)
    for k in range(9):
        x, y, r0 = g.uniform(0, BW), g.uniform(30, BH - 30), g.uniform(9, 24)
        for j in range(16):
            a = g.uniform(0, math.tau)
            q = [(x + math.cos(a + f) * r0 * g.uniform(.5, 1.5), y + math.sin(a + f) * r0 * g.uniform(.3, .9)) for f in (0, .5, 1.1)] + [(x, y)]
            for ox in (-BW, 0, BW):
                cv2.fillPoly(m, [np.round(np.array([((px + ox) * S, py * S) for px, py in q])).astype(np.int32)], 1.0)
    m = cv2.resize(m, (BW, BH), interpolation=cv2.INTER_AREA).astype(np.float64)
    c = mx(c, col(.105, .095, .09), np.clip(m * .9, 0, 1))
    peel = ss(.84, .92, noise(175, 2, 20, 2.0, ay=.35))
    c = mx(c, col(.56, .43, .31), peel * .5)
    return finish(c, h - .35 * m - .06 * peel, .7, .7)


def b_dead():
    """Standing dead wood without bark: silver grey, long cracks, some bark left."""
    n1, n2, n3 = noise(181, 1.5, 8, 2.2, ax=.35), noise(182, 14, 200, 1.1, ax=.06), noise(183, 40, 256, .8, ax=.3)
    c = ramp(.4 * n1 + .45 * n2 + .15 * n3, col(.31, .285, .255), col(.45, .43, .40), col(.565, .55, .52))
    cr = ss(.90, .975, noise(184, 5, 60, 1.8, ax=.045))
    h = .6 + (n2 - .5) * .2 - .5 * cr
    c = mx(c, col(.085, .07, .06), cr * .85)
    left = ss(.70, .78, noise(185, 1.5, 24, 2.2, ax=.6))
    b, _ = b_spruce()
    c = mx(c, b[..., :3] * .85, left)
    h = h + left * (.2 + .2 * b[..., 3])
    c = mx(c, col(.34, .37, .23), ss(.62, .9, noise(186, 1.5, 30, 2.0)) * .35)
    return finish(c, h, .88, 1.5)


def b_moss():
    e, d, i, r = plates(191, 11, 22, .5, 195)
    n1, n2, n3 = noise(192, 2, 14, 2.0), noise(193, 20, 160, 1.0), noise(194, 60, 256, .4)
    h = .45 + .3 * ss(.0, .8, e) + .3 * (n2 - .5) + .2 * (n3 - .5)
    c = ramp(.35 * r + .25 * n1 + .4 * n3, col(.125, .155, .05), col(.235, .275, .095), col(.37, .395, .16))
    c = mx(c, c * .45, ss(.25, .03, e) * .7)
    return finish(c, h, .97, 2.6)


def b_rock():
    """Grey fieldstone: grains, cracks, round spots of lichen."""
    n1, n2, n3 = noise(201, 1.2, 6, 2.2), noise(202, 8, 80, 1.5), noise(203, 60, 256, .4)
    c = ramp(.45 * n1 + .25 * n2 + .3 * n3, col(.27, .27, .265), col(.385, .385, .375), col(.485, .48, .46))
    cr = ss(.05, .012, np.abs(noise(204, 1.5, 24, 2.4) - .5)) * ss(.45, .7, n1)
    h = .5 + (n1 - .5) * .4 + (n2 - .5) * .3 + (n3 - .5) * .08 - .3 * cr
    c = mx(c, c * .35, cr)
    e, d, i, r = plates(205, 7, 13, .5, 206)
    rad = .12 + .26 * r
    spot = ss(rad, rad * .75, d + (n2 - .5) * .22) * (r > .45)
    lc = np.where((r > .72)[..., None], col(.53, .545, .46), col(.50, .43, .21))
    c = mx(c, lc * (.75 + .5 * n3)[..., None], spot * .75)
    return finish(c, h + spot * .05, .88, 2.2)


def b_rings():
    """End of a sawn trunk (upper half of the slice, r = 1 at 120 px), weathered."""
    y, x = np.mgrid[0:BH, 0:BW].astype(np.float64)
    x, y = (x - 127.5) / 120, (y % 256 - 127.5) / 120
    r, a = np.hypot(x, y), np.arctan2(y, x)
    n1, n2, n3 = noise(211, 2, 10, 2.0), noise(212, 10, 100, 1.5), noise(213, 60, 256, .4)
    rr = r + .05 * np.sin(a * 2 + 1) * r + .03 * np.sin(a * 5) * r + (n1 - .5) * .03
    ring = .5 + .5 * np.sin(rr * 92)
    c = ramp(.55 * ring + .25 * n2 + .2 * n3, col(.37, .285, .19), col(.50, .405, .285), col(.585, .50, .375))
    c = mx(c, col(.44, .40, .345), np.full_like(r, .4))
    cr = np.zeros_like(r)
    for k in range(7):
        a0 = k * math.tau / 7 + [0, .3, -.2, .25, -.3, .1, .2][k]
        da = np.abs((a - a0 + math.pi + .10 * np.sin(r * 9 + k)) % math.tau - math.pi)
        cr = np.maximum(cr, ss(.034, .008, da * r) * ss([.15, .5, .3, .6, .25, .55, .4][k], .75, r))
    c = mx(c, col(.09, .065, .045), cr * .9)
    c = mx(c, col(.25, .18, .12), ss(.93, .99, rr))
    return finish(c, .6 + .1 * ring - .4 * cr, .9, .8)


def b_snow():
    n1, n2, n3 = noise(221, 1.2, 7, 2.6), noise(222, 6, 40, 2.4), noise(223, 40, 160, 1.2)
    c = ramp(.62 * n1 + .28 * n2 + .10 * n3, col(.73, .77, .83), col(.80, .83, .878), col(.86, .88, .91))
    return finish(c, .5 + (n1 - .5) * .5 + (n2 - .5) * .2 + (n3 - .5) * .05, .78, 1.3)


def b_litter():
    """Brown needles fallen on top of each other, small sticks."""
    g = np.random.default_rng(231)
    S = 2
    A = np.zeros((BH * S, BW * S, 3), np.float32) + np.float32(col(.135, .09, .06))
    H = np.zeros((BH * S, BW * S), np.float32)
    n = 9000
    for k in range(n):
        x, y, a = g.uniform(0, BW), g.uniform(0, BH), g.uniform(0, math.tau)
        l, w = g.uniform(14, 34), g.uniform(1.6, 2.8)
        c = mix(D0 * .8, D1, g.random()) * g.uniform(.75, 1.15) * (.45 + .55 * k / n)
        if g.random() < .02:
            l, w, c = l * 2.2, 5.0, GREY * g.uniform(.6, .9)
        dx, dy, px, py = math.cos(a) * l * .5, math.sin(a) * l * .5, -math.sin(a) * w * .5, math.cos(a) * w * .5
        q = np.array([(x - dx - px, y - dy - py), (x - dx + px, y - dy + py), (x + dx + px, y + dy + py), (x + dx - px, y + dy - py)])
        for ox in (-BW, 0, BW):
            for oy in (-BH, 0, BH):
                if not (-40 < x + ox < BW + 40 and -40 < y + oy < BH + 40):
                    continue
                p = np.round((q + [ox, oy]) * S * 16).astype(np.int32)
                cv2.fillConvexPoly(A, p, [float(v) for v in c], cv2.LINE_8, 4)
                cv2.fillConvexPoly(H, p, float(.2 + .8 * k / n), cv2.LINE_8, 4)
    A = cv2.resize(A, (BW, BH), interpolation=cv2.INTER_AREA).astype(np.float64)
    H = cv2.resize(H, (BW, BH), interpolation=cv2.INTER_AREA).astype(np.float64)
    return finish(A, H, .95, 1.4)


def barks():
    A, B = np.zeros((BH * BROWS, BW * BCOLS, 4), np.float32), np.zeros((BH * BROWS, BW * BCOLS, 4), np.float32)
    for i, nm in enumerate(BARKS):
        a, b = globals()["b_" + nm]()
        y, x = divmod(i, BCOLS)
        A[y * BH:(y + 1) * BH, x * BW:(x + 1) * BW] = a
        B[y * BH:(y + 1) * BH, x * BW:(x + 1) * BW] = b
        print("  %-10s mean %s" % (nm, np.round(a[..., :3].mean((0, 1)), 3)), flush=True)
    save("pine_bark_a.png", A)
    save("pine_bark_n.png", B)
    imp("pine_bark_a.png", IMPORT_ARR % (BCOLS, BROWS))
    imp("pine_bark_n.png", IMPORT_ARR % (BCOLS, BROWS))


# ------------------------------------------------------------------ output
def save(name, a):
    os.makedirs(OUT, exist_ok=True)
    b = np.clip(a * 255.0 + .5, 0, 255).astype(np.uint8)
    cv2.imwrite(os.path.join(OUT, name), b[..., [2, 1, 0, 3]], [cv2.IMWRITE_PNG_COMPRESSION, 7])
    print("%-18s %dx%d  %.1f MB" % (name, b.shape[1], b.shape[0], os.path.getsize(os.path.join(OUT, name)) / 1e6))


IMPORT_2D = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality=true
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map=2
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=1
roughness/src_normal=""
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""
IMPORT_ARR = """[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[params]

compress/mode=2
compress/high_quality=true
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
slices/horizontal=%d
slices/vertical=%d
"""


def imp(name, text):
    p = os.path.join(OUT, name + ".import")
    if not os.path.exists(p):
        open(p, "w", newline="\n").write(text)


def main():
    want = sys.argv[1:]
    os.makedirs(CACHE, exist_ok=True)
    if not want or "leaf" in want:
        names = [w for w in want if w in TWIGS]
        for nm in names or TWIGS:
            a, n = draw(nm)
            np.savez(os.path.join(CACHE, nm + ".npz"), a=a, n=n)
        atlas()
    if not want or "bark" in want:
        barks()


if __name__ == "__main__":
    main()
