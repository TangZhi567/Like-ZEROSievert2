"""Textures for the HD 3D view, painted by code (no downloaded material). Run: python -I tools/gen_textures.py [names]

Writes into assets/tex/:
  mat_a.png   material array, albedo rgb + height a        (COLS x ROWS slices of N px)
  mat_n.png   same slices: normal xy, roughness, occlusion
  leaf_a.png / leaf_n.png   foliage atlas (4 x 4 cells): branches, leaves, ferns, grass; alpha = cut-out
  decal.png   decal atlas (4 x 4): blood, bullet holes, cracks, oil, scorch, leaves, prints ...
  fx.png      effect atlas (4 x 4): smoke, flash, glow, sparks ...
  noise.png   grey noise for the shaders

1 m on the ground is about 72 screen px at 1080p, so a slice covers TILE m (256 px per m) and details are drawn
chunky: what is thinner than 1 cm would only shimmer. All slices tile.
"""
import os, sys, math
import numpy as np, cv2
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree
from scipy.special import erf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "tex")
N = 1024
COLS, ROWS = 4, 6
LAYERS = ["grass", "needles", "dirt", "concrete", "asphalt", "planks", "snow", "tile",
          "gravel", "moss", "brick", "plaster", "siding", "logs", "corrugated", "paint",
          "rust", "wood", "bark", "fabric", "panel", "walltile", "card", "rubber"]
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)


# ------------------------------------------------------------------ toolkit
def rngof(*k):
    return np.random.default_rng(abs(hash(tuple(k))) % (2 ** 32) if not all(isinstance(q, int) for q in k) else list(k))


def noise(seed, lo=1.0, hi=512.0, beta=2.0, ax=1.0, ay=1.0):
    """Tileable noise with the frequencies lo..hi (cycles per tile), uniform in 0..1. ax / ay stretch it."""
    g = np.random.default_rng(seed)
    f = np.fft.rfft2(g.standard_normal((N, N)))
    ky = np.fft.fftfreq(N)[:, None] * N * ay
    kx = np.fft.rfftfreq(N)[None, :] * N * ax
    k = np.sqrt(kx * kx + ky * ky)
    k[0, 0] = 1.0
    amp = k ** (-beta / 2.0) / (1.0 + (lo / k) ** 6) / (1.0 + (k / hi) ** 6)
    amp[0, 0] = 0.0
    z = np.fft.irfft2(f * amp, s=(N, N))
    z = (z - z.mean()) / (z.std() + 1e-9)
    return (0.5 + 0.5 * erf(z / math.sqrt(2.0))).astype(np.float32)


def blur(a, s):
    if a.ndim == 3:
        return np.stack([gaussian_filter(a[..., i], s, mode="wrap") for i in range(a.shape[2])], -1)
    return gaussian_filter(a, s, mode="wrap")


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def warp(a, dx, dy):
    c = [yy + dy, xx + dx]
    if a.ndim == 3:
        return np.stack([map_coordinates(a[..., i], c, order=1, mode="grid-wrap") for i in range(a.shape[2])], -1)
    return map_coordinates(a, c, order=1, mode="grid-wrap")


def cells(seed, n, jitter=1.0):
    """Worley cells: distance to the nearest and second nearest point, index of the nearest (n points per tile)."""
    g = np.random.default_rng(seed)
    if jitter >= 1.0:
        p = g.random((n, 2)) * N
    else:
        m = int(round(math.sqrt(n)))
        gy, gx = np.mgrid[0:m, 0:m]
        p = (np.stack([gy.ravel(), gx.ravel()], -1) + 0.5 + (g.random((m * m, 2)) - 0.5) * jitter) * N / m
    t = cKDTree(p % N, boxsize=N)
    d, i = t.query(np.stack([yy.ravel(), xx.ravel()], -1), k=2)
    return d[:, 0].reshape(N, N).astype(np.float32), d[:, 1].reshape(N, N).astype(np.float32), i[:, 0].reshape(N, N)


def rnd_of(idx, seed):
    g = np.random.default_rng(seed)
    return g.random(int(idx.max()) + 1).astype(np.float32)[idx]


def mix(a, b, k):
    if isinstance(k, np.ndarray) and k.ndim == 2:
        k = k[..., None]
    return np.asarray(a, np.float32) * (1.0 - k) + np.asarray(b, np.float32) * k


def col(*c):
    return np.array(c, np.float32)


def ramp(k, *cs):
    """Colour ramp through cs for k in 0..1."""
    k = np.clip(k, 0.0, 1.0) * (len(cs) - 1)
    out = np.zeros(k.shape + (3,), np.float32)
    for i in range(len(cs) - 1):
        t = np.clip(k - i, 0.0, 1.0)[..., None]
        seg = ((k >= i) & (k <= i + 1))[..., None]
        out = np.where(seg, np.asarray(cs[i], np.float32) * (1 - t) + np.asarray(cs[i + 1], np.float32) * t, out)
    return out


class Canvas:
    """Supersampled drawing surface that wraps around: r, g, b, height."""
    S = 2

    def __init__(self, rgb, h):
        s = self.S
        a = np.dstack([rgb, h]).astype(np.float32)
        self.a = cv2.resize(a, (N * s, N * s), interpolation=cv2.INTER_LINEAR)

    def poly(self, pts, c, h):
        s = self.S
        p = np.asarray(pts, np.float32)
        x0, y0 = p.min(0)
        x1, y1 = p.max(0)
        v = (float(c[0]), float(c[1]), float(c[2]), float(h))
        for oy in (-N, 0, N):
            if y1 + oy < 0 or y0 + oy > N:
                continue
            for ox in (-N, 0, N):
                if x1 + ox < 0 or x0 + ox > N:
                    continue
                q = np.round((p + (ox, oy)) * s).astype(np.int32)
                cv2.fillPoly(self.a, [q], v)

    def out(self):
        a = cv2.resize(self.a, (N, N), interpolation=cv2.INTER_AREA)
        return a[..., :3], a[..., 3]


def blade(x, y, ang, ln, w, bend, n=5):
    """Outline of a tapered, bent blade, split into n segments: list of quads from the root to the tip."""
    pts = []
    a = ang
    px, py = x, y
    for i in range(n + 1):
        t = i / n
        ww = w * 0.5 * (1.0 - t) ** 0.7 + 0.25
        nx, ny = -math.sin(a), math.cos(a)
        pts.append(((px + nx * ww, py + ny * ww), (px - nx * ww, py - ny * ww)))
        px += math.cos(a) * ln / n
        py += math.sin(a) * ln / n
        a += bend / n
    return [[pts[i][0], pts[i + 1][0], pts[i + 1][1], pts[i][1]] for i in range(n)]


def leaf_shape(x, y, ang, ln, w, n=6):
    c, s = math.cos(ang), math.sin(ang)
    up, dn = [], []
    for i in range(n + 1):
        t = i / n
        ww = w * 0.5 * math.sin(math.pi * t ** 0.8)
        lx = (t - 0.5) * ln
        up.append((x + c * lx - s * ww, y + s * lx + c * ww))
        dn.append((x + c * lx + s * ww, y + s * lx - c * ww))
    return up, dn


def normal_of(h, k):
    """Height (1 = 4 cm) to normal xy in 0..1; k strength. x to the right, y up in the picture."""
    hx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * k
    hy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * k
    l = np.sqrt(hx * hx + hy * hy + 1.0)
    return np.dstack([-hx / l * 0.5 + 0.5, hy / l * 0.5 + 0.5]).astype(np.float32)


def finish(alb, h, rough, nk=6.0, ao_r=6.0, ao_k=1.0, edge=0.35):
    """Painted look: cavities darker, raised rims a little lighter. Returns the two rgba slices."""
    h = np.clip(h, 0.0, 1.0).astype(np.float32)
    cav = np.clip(blur(h, ao_r) - h, 0.0, 1.0)
    ao = np.clip(1.0 - cav * 3.2 * ao_k, 0.0, 1.0)
    rim = np.clip(h - blur(h, 1.6), -0.2, 0.2)
    a = alb * (0.55 + 0.45 * ao)[..., None]
    a = a * (1.0 + rim * edge * 10.0)[..., None]
    a = np.clip(a, 0.0, 1.0)
    if not isinstance(rough, np.ndarray):
        rough = np.full((N, N), rough, np.float32)
    nm = normal_of(h, nk)
    return np.dstack([a, h]), np.dstack([nm, np.clip(rough, 0.04, 1.0), ao])


# ------------------------------------------------------------------ ground
G_DARK, G_MID, G_LITE, G_DRY = col(.135, .175, .075), col(.27, .325, .135), col(.43, .47, .2), col(.50, .435, .24)
D_DARK, D_MID, D_LITE = col(.15, .115, .08), col(.285, .222, .155), col(.42, .34, .245)


def grade(a, sat, gain=1.0, tint=(1.0, 1.0, 1.0)):
    """Mutes or lifts a finished layer: saturation, brightness, tint."""
    g = (a * np.array([.3, .56, .14])).sum(-1, keepdims=True)
    return np.clip((g + (a - g) * sat) * gain * np.array(tint), 0, 1)


def soil(seed):
    n1, n2, n3 = noise(seed, 2, 40, 2.2), noise(seed + 1, 20, 200, 1.6), noise(seed + 2, 90, 512, 1.0)
    h = n1 * 0.35 + n2 * 0.22 + n3 * 0.12
    c = ramp(n1 * 0.45 + n2 * 0.35 + n3 * 0.25, D_DARK, D_MID, D_LITE)
    return c, h


def litter(cv, g, n_needles, n_leaves, n_twigs, base=0.3):
    for i in range(n_needles):
        k = i / max(1, n_needles)
        c = mix(col(.2, .135, .08), col(.47, .33, .19), g.random()) * (0.7 + 0.45 * k)
        for q in blade(g.random() * N, g.random() * N, g.random() * math.tau, g.uniform(9, 24), g.uniform(1.8, 3.2), g.uniform(-.5, .5), 2):
            cv.poly(q, c, base + 0.1 * k)
    for i in range(n_twigs):
        x, y, a = g.random() * N, g.random() * N, g.random() * math.tau
        c = mix(col(.16, .115, .085), col(.36, .28, .2), g.random())
        ln = g.uniform(40, 150)
        for q in blade(x, y, a, ln, g.uniform(4, 8), g.uniform(-.7, .7), 5):
            cv.poly(q, c, base + 0.34)
        for j in range(g.integers(0, 4)):
            t = g.uniform(.25, .8) * ln
            for q in blade(x + math.cos(a) * t, y + math.sin(a) * t, a + g.choice([-1, 1]) * g.uniform(.5, 1.0), ln * g.uniform(.2, .4), 3.5, 0, 2):
                cv.poly(q, c * 1.1, base + 0.36)
    for i in range(n_leaves):
        c = [col(.50, .37, .13), col(.42, .25, .11), col(.33, .21, .12), col(.55, .45, .2), col(.3, .29, .13)][g.integers(0, 5)] * g.uniform(.7, 1.15)
        up, dn = leaf_shape(g.random() * N, g.random() * N, g.random() * math.tau, g.uniform(11, 21), g.uniform(7, 13))
        cv.poly(up + dn[::-1], c, base + 0.3)
        cv.poly(up, c * 1.22, base + 0.33)


def grass_strokes(cv, g, n, lo, hi, dens=None, dry=0.1, base=0.35):
    """Many layers of bent blades, dark ones first."""
    for i in range(n):
        k = i / n
        x, y = g.random() * N, g.random() * N
        if dens is not None and g.random() > dens[int(y) % N, int(x) % N]:
            continue
        t = np.clip(k * 0.85 + g.uniform(-.2, .25), 0, 1)
        c = mix(G_DARK, G_MID, min(1, t * 2)) if t < .5 else mix(G_MID, G_LITE, t * 2 - 1)
        if g.random() < dry:
            c = mix(c, G_DRY, g.uniform(.4, .95))
        c = c * g.uniform(.86, 1.14)
        segs = blade(x, y, g.random() * math.tau, g.uniform(lo, hi), g.uniform(3.6, 7.0), g.uniform(-1.1, 1.1), 3)
        for j, q in enumerate(segs):
            cv.poly(q, c * (0.74 + 0.2 * j), base + 0.5 * k + 0.05 * j)


def t_grass():
    g = np.random.default_rng(101)
    c, h = soil(11)
    m = noise(15, 2, 14, 2.4)
    c = mix(c, ramp(noise(16, 30, 300, 1.2), G_DARK * .9, G_MID * .95), 0.62)
    cv = Canvas(c, h * 0.55)
    litter(cv, g, 1500, 110, 10, 0.28)
    grass_strokes(cv, g, 21000, 14, 46, 0.42 + 0.75 * m, 0.09, 0.32)
    a, h = cv.out()
    a = a * (0.9 + 0.2 * noise(18, 1, 8, 2.0))[..., None]
    return finish(grade(a, .74, 1.16, (1.02, 1.0, .96)), h, 0.93, 7.0, 5.0, 0.9)


def t_needles():
    g = np.random.default_rng(102)
    c, h = soil(21)
    c = mix(c, col(.27, .185, .115), 0.5)
    cv = Canvas(c, h * 0.6)
    litter(cv, g, 15000, 260, 26, 0.26)
    grass_strokes(cv, g, 1700, 14, 36, ss(.58, .8, noise(25, 2, 16, 2.2)), 0.25, 0.4)
    a, h = cv.out()
    mo = ss(.66, .8, noise(26, 2, 22, 2.0)) * (0.55 + 0.45 * noise(27, 60, 400, 1.0))
    a = mix(a, ramp(noise(28, 40, 400, 1.0), col(.14, .19, .07), col(.31, .37, .13)), mo * 0.85)
    h = h + mo * 0.1
    return finish(grade(a, .6, 1.2), h, 0.95, 7.0, 5.0, 0.9)


def pebbles(a, h, seed, n, size, tint=1.0, keep=0.5):
    d1, d2, i = cells(seed, n)
    r = rnd_of(i, seed + 1)
    rad = size * (0.45 + 0.75 * rnd_of(i, seed + 2))
    k = ss(1.0, 0.72, d1 / rad) * (r < keep)
    dome = np.sqrt(np.clip(1.0 - (d1 / rad) ** 2, 0, 1)) * k
    pc = ramp(rnd_of(i, seed + 3), col(.27, .25, .225), col(.43, .405, .365), col(.57, .55, .51)) * tint
    return mix(a, pc * (0.72 + 0.4 * dome)[..., None], k), np.maximum(h, h * (1 - k) + (h * .4 + .28 + dome * 0.4) * k)


def t_dirt():
    g = np.random.default_rng(103)
    a, h = soil(31)
    n = noise(33, 2, 20, 2.2)
    a = mix(a, D_LITE * 1.02, ss(.5, .85, n) * 0.55)
    # trodden clods and hairline cracks
    d1, d2, i = cells(34, 260)
    w = (d2 - d1) + (noise(35, 20, 120, 1.5) - .5) * 14
    crack = ss(3.4, 0.6, w) * ss(.45, .75, n)
    h = h + 0.12 * rnd_of(i, 36) * ss(.3, .7, n) - crack * 0.2
    a = a * (1 - 0.42 * crack)[..., None]
    a, h = pebbles(a, h, 37, 1500, 8, .6, 0.11)
    a, h = pebbles(a, h, 39, 260, 13, .62, 0.16)
    cv = Canvas(a, h)
    litter(cv, g, 900, 46, 7, 0.34)
    grass_strokes(cv, g, 800, 12, 30, ss(.62, .86, noise(38, 2, 18, 2.0)), 0.35, 0.36)
    a, h = cv.out()
    return finish(grade(a, .66, 1.28, (.97, 1.0, .93)), h, 0.94, 7.0, 6.0, 0.9)


def crackle(seed, n, width, wob=18.0, keep=0.4, keep_lo=3):
    d1, d2, i = cells(seed, n)
    k = wob * 2.6
    w = warp(d2 - d1, (noise(seed + 1, 5, 130, 2.6) - .5) * k, (noise(seed + 7, 5, 130, 2.6) - .5) * k)
    m = noise(seed + 2, 1.5, 26, 2.4)
    wd = width * (.35 + .9 * ss(1 - keep, 1.0, m))          # thick in the middle of a crack, running out thin
    return ss(wd, wd * .2, w) * ss(1 - keep, 1 - keep + .06, m)


def t_concrete():
    n1, n2, n3 = noise(41, 2, 24, 2.2), noise(42, 24, 200, 1.6), noise(43, 120, 512, 0.8)
    k = n1 * 0.45 + n2 * 0.3 + n3 * 0.25
    a = ramp(k, col(.335, .33, .31), col(.445, .44, .415), col(.545, .54, .51))
    h = 0.6 + (n2 - .5) * 0.06 + (n3 - .5) * 0.05
    # slabs of 2 m with joints
    jx = np.minimum(xx % (N / 2), (N / 2) - xx % (N / 2))
    jy = np.minimum(yy % (N / 2), (N / 2) - yy % (N / 2))
    wob = (noise(44, 10, 80, 1.8) - .5) * 5
    j = ss(6.5, 2.5, np.minimum(jx, jy) + wob)
    tone = np.random.default_rng(45).uniform(-.05, .05, (2, 2))[(yy // (N / 2)).astype(int), (xx // (N / 2)).astype(int)]
    a = a * (1 + tone)[..., None]
    cr = np.maximum(crackle(46, 34, 4.2, 26, .5), crackle(47, 120, 2.6, 18, .3))
    pit = ss(.93, .97, noise(48, 60, 240, 1.2))
    h = h - j * 0.34 - cr * 0.28 - pit * 0.16
    a = a * (1 - 0.62 * j)[..., None] * (1 - 0.55 * cr)[..., None] * (1 - 0.3 * pit)[..., None]
    st = ss(.6, .9, noise(49, 1.5, 160, 2.7))
    a = mix(a, a * col(.78, .72, .62), st * 0.6)
    mo = ss(.2, .9, blur(np.maximum(j, cr), 7) * 2.2) * ss(.5, .72, noise(50, 2, 160, 2.4))
    a = mix(a, ramp(n3, col(.17, .21, .1), col(.32, .36, .17)), mo * 0.8)
    h = h + mo * 0.05
    return finish(a, h, 0.86 - 0.1 * n3, 8.0, 4.0, 1.0)


def t_asphalt():
    d1, d2, i = cells(51, 15000)
    ag = rnd_of(i, 52)
    n1, n2, n3 = noise(53, 1.5, 16, 2.3), noise(54, 20, 160, 1.8), noise(55, 100, 512, .8)
    a = ramp(ag * .55 + n3 * .3 + n1 * .15, col(.15, .152, .158), col(.215, .217, .222), col(.33, .33, .325))
    h = 0.55 + (ag - .5) * 0.1 + (n2 - .5) * 0.06
    cr = np.maximum(crackle(56, 26, 5.0, 34, .55), crackle(57, 210, 3.0, 16, .34))
    # tar repairs along some cracks
    tar = ss(9, 5, (lambda d: (d[1] - d[0]) + (noise(58, 8, 60, 1.8) - .5) * 20)(cells(59, 9))) * ss(.45, .6, noise(60, 1.2, 6, 2.0))
    h = h - cr * 0.34 + tar * 0.03
    a = a * (1 - 0.68 * cr)[..., None]
    a = mix(a, col(.095, .095, .1), tar * 0.85)
    dust = ss(.52, .86, n1 * .6 + n2 * .4)
    a = mix(a, col(.35, .31, .255) * (0.85 + .3 * n3)[..., None], dust * 0.34)
    return finish(a, h, 0.9 - tar * .35, 7.0, 3.0, 0.8)


# Old wood. The grain is a field of long streaks that bend round the knots; boards are cut out of it, each at a place of
# its own. At the game's distance 4 px of a tile are one on the screen: what is to be seen there must be 1.5 cm wide.
W_BROWN = (col(.17, .12, .08), col(.35, .258, .175), col(.50, .392, .28))
W_GREY = (col(.19, .178, .16), col(.395, .375, .34), col(.565, .545, .505))


def slits(seed, n, ln, w, wob=1.0, dy=None, dens=None):
    """Cracks along the grain: thin, pointed, 0..1. ln, w: shortest and longest, in px; dy bends them with the grain."""
    g = np.random.default_rng(seed)
    S = 2
    m = np.zeros((N * S, N * S), np.float32)
    for i in range(n):
        x0, y0, l, b = g.random() * N, g.random() * N, g.uniform(*ln), g.uniform(*w)
        if dens is not None and g.random() > dens[int(y0) % N, int(x0) % N]:
            continue
        k = max(5, int(l / 13))
        t = np.linspace(0, 1, k + 1)
        y = y0 + np.cumsum(g.normal(0, wob, k + 1)) * .55
        if dy is not None:
            y = y - dy[np.round(y).astype(int) % N, np.round(x0 + t * l).astype(int) % N]
        hw = b * .5 * np.clip(np.sin(np.pi * np.clip(t ** g.uniform(.6, 1.7), .02, .98)) ** .7, .12, 1) * g.uniform(.65, 1.35, k + 1)
        p = np.concatenate([np.stack([x0 + t * l, y - hw], -1), np.stack([x0 + t * l, y + hw], -1)[::-1]])
        for ox in (0, -N):
            for oy in (-N, 0, N):
                cv2.fillPoly(m, [np.round((p + (ox, oy)) * S).astype(np.int32)], 1.0)
    return cv2.resize(m, (N, N), interpolation=cv2.INTER_AREA)


def wood_grain(seed, knots=18, r=(5, 10), cracks=46, wave=30.0):
    """A tile of bare wood, grain along x: dict of tone (0..1, about .5), crack and knot (0..1), bend (px the lines are
    off) and fib (0..1, streaks that tell the fibres apart)."""
    g = np.random.default_rng(seed)
    bend = (noise(seed + 1, 1, 4, 2.6, ax=1.5, ay=.8) - .5) * wave
    ring, core = np.zeros((N, N), np.float32), np.zeros((N, N), np.float32)
    for i in range(knots):
        x, y, q = g.random() * N, g.random() * N, g.uniform(*r)
        X, Y = ((xx - x + N / 2) % N) - N / 2, ((yy - y + N / 2) % N) - N / 2
        bend = bend - np.sign(Y) * q * 1.25 * np.exp(-(X / (3.6 * q)) ** 2) * np.exp(-np.abs(Y) / (2.4 * q))
        d = np.hypot(X / 1.35, Y) / q
        core = np.maximum(core, ss(1.0, .72, d))
        ring = np.maximum(ring, ss(1.7, 1.02, d) * (.5 + .5 * np.cos(d * 11)))
    z = np.zeros((N, N), np.float32)
    s1 = warp(noise(seed + 2, 6, 42, 1.3, ax=17, ay=1), z, bend)
    s2 = warp(noise(seed + 3, 46, 170, .9, ax=30, ay=1), z, bend)
    late = warp(noise(seed + 4, 22, 110, .8, ax=24, ay=1), z, bend)
    fib = warp(noise(seed + 5, 70, 330, .5, ax=60, ay=1), z, bend)
    big = noise(seed + 6, 1, 7, 2.2, ax=4, ay=1)
    tone = .5 + (s1 - .5) * .42 + (s2 - .5) * .2 + (fib - .5) * .1 + (big - .5) * .22 - .26 * ss(.86, .97, late)
    tone = tone - .2 * ring * (1 - core) - .34 * core
    cr = slits(seed + 7, cracks, (50, 330), (1.8, 5.2), 1.0, bend)
    return dict(tone=np.clip(tone, 0, 1), crack=cr, knot=core, bend=bend, fib=fib)


def cut_from(gr, ids, seed):
    """Reads the fields of a grain tile at another place for every board."""
    ox = (rnd_of(ids, seed) * N).astype(int)
    oy = (rnd_of(ids, seed + 1) * N).astype(int)
    q = ((yy.astype(int) + oy) % N, (xx.astype(int) + ox) % N)
    return {k: f[q] for k, f in gr.items()}


def board_rows(seed, rows, vary=.28, joints=1.5):
    """Boards along x in rows of uneven height. Returns dict: ids, v (0..1 across the board), h (its width in px),
    dy (px to the nearest long edge), dx (px to its nearest end), side (which end: -1 left, 1 right), ends (x, y0, y1)."""
    g = np.random.default_rng(seed)
    w = 1.0 + g.uniform(-vary, vary, rows)
    y = np.concatenate([[0], np.cumsum(w / w.sum() * N)])
    r = np.clip(np.searchsorted(y, yy[:, 0], side="right") - 1, 0, rows - 1)
    ids = np.zeros((N, N), np.int32)
    dx = np.full((N, N), 1e3, np.float32)
    side = np.ones((N, N), np.float32)
    nid, ends = 0, []
    for i in range(rows):
        m = r == i
        n = 1 + int(g.random() < joints - 1)
        c = [g.random() * N]
        if n > 1:
            c.append((c[0] + g.uniform(.34, .66) * N) % N)
        c.sort()
        idd = np.full(N, nid + n - 1)
        d, sd = np.full(N, 1e3), np.ones(N)
        for j, q in enumerate(c):
            idd[xx[0] >= q] = nid + j
            t = ((xx[0] - q + N / 2) % N) - N / 2
            sd = np.where(np.abs(t) < d, np.where(t >= 0, -1.0, 1.0), sd)
            d = np.minimum(d, np.abs(t))
        ids[m], dx[m], side[m] = idd, d, sd
        ends += [(q, y[i], y[i + 1]) for q in c]
        nid += n
    y0, hh = y[r][:, None], np.diff(y)[r][:, None]
    v = ((yy - y0) / hh).astype(np.float32)
    return dict(ids=ids, v=v, h=np.broadcast_to(hh, (N, N)).astype(np.float32), dy=(np.minimum(v, 1 - v) * hh).astype(np.float32), dx=dx, side=side, ends=ends)


def old_wood(gr, ids, seed, brown=W_BROWN, grey=W_GREY, weather=.5, spread=.5):
    """Colour and height of weathered boards: each with a tone of its own, some brown, some silver, all with dark cracks.
    weather: how many have gone grey; spread: how far the tones are apart."""
    t = cut_from(gr, ids, seed)
    own, own2 = rnd_of(ids, seed + 2), rnd_of(ids, seed + 3)
    k = np.clip(t["tone"] * .72 + (own - .5) * spread + .14, 0, 1)
    w = np.clip(.5 + (own2 - 1 + weather) * 1.5 + (noise(seed + 4, 1, 9, 2.0, ax=3, ay=1) - .5) * .9, 0, 1)
    a = mix(ramp(k, *brown), ramp(np.clip(k + (t["tone"] - .5) * .25, 0, 1), *grey), w)
    cr = t["crack"]
    a = a * (1 - .68 * cr)[..., None]
    a = mix(a, a * col(.72, .6, .5), t["knot"] * .7)
    h = .62 + (own - .5) * .1 + (t["tone"] - .5) * .1 - cr * .24
    return a, h, w, t


def broken(b, seed, much=1.0):
    """What has split off the boards, 0..1: torn ends, corners, cracks that run in from the ends, splinters along the sides."""
    g = np.random.default_rng(seed)
    S = 2
    m = np.zeros((N * S, N * S), np.float32)

    def poly(p):
        p = np.asarray(p, np.float32)
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                q = p + (ox, oy)
                if q[:, 0].max() > 0 and q[:, 0].min() < N and q[:, 1].max() > 0 and q[:, 1].min() < N:
                    cv2.fillPoly(m, [np.round(q * S).astype(np.int32)], 1.0)

    for x, y0, y1 in b["ends"]:
        w = y1 - y0
        for s in (-1, 1):
            k = g.random()
            if k < .16 * much:                                 # torn off: a ragged row of splinters
                n = g.integers(4, 7)
                t = np.sort(np.concatenate([[0, 1], g.random(n)]))
                d = g.uniform(3, 34, len(t)) * np.where(np.arange(len(t)) % 2, 1.0, .35) + g.uniform(0, 16) * t
                poly([(x, y0)] + [(x + s * q, y0 + w * a) for a, q in zip(t, d)] + [(x, y1)])
            elif k < .42 * much:                               # a corner gone, along the grain
                l, h, top = g.uniform(16, 74), w * g.uniform(.2, .62), g.random() < .5
                a, e = (y0, y0 + h) if top else (y1, y1 - h)
                poly([(x, a), (x + s * l, a), (x + s * l * g.uniform(.45, .75), a + (e - a) * g.uniform(.25, .5)), (x + s * l * g.uniform(.1, .3), e), (x, e)])
            for i in range(g.integers(0, 3)):                  # cracks from the end
                l, h, y = g.uniform(24, 150), g.uniform(2.2, 5.5), y0 + w * g.uniform(.15, .85)
                z = g.uniform(-6, 6)
                poly([(x, y - h / 2), (x + s * l * .5, y + z * .4 - h * .3), (x + s * l, y + z), (x + s * l * .5, y + z * .4 + h * .3), (x, y + h / 2)])
        for i in range(g.poisson(1.1 * much)):                 # splinters along the sides
            l, h, q = g.uniform(22, 130), g.uniform(3.0, 8.5), g.random() * N
            a, u, f = (y0, 1, 1) if g.random() < .5 else (y1, -1, 1)
            f = g.choice([-1, 1])
            poly([(q, a), (q + f * l, a), (q + f * l * .5, a + u * h * .45), (q + f * l * .12, a + u * h), (q + f * 2, a + u * h * .8)])
    return cv2.resize(m, (N, N), interpolation=cv2.INTER_AREA)


def edges(b, seed, gap=(1.6, 4.6), much=1.0):
    """How open the joints round a board are (0 wood .. 1 gap), and the distance to its ends."""
    g0 = gap[0] + (gap[1] - gap[0]) * rnd_of(b["ids"], seed) ** 2
    e = b["dy"] + (noise(seed + 3, 3, 60, 2.0, ax=2.5) - .5) * 3.4
    s = rnd_of(b["ids"] * 2 + (b["side"] > 0), seed + 4)
    q = b["dx"] - (b["v"] - .5) * b["h"] * .35 * (s * 5 % 1 - .5) - 2.5 * noise(seed + 5, 30, 200, .6, ax=12)
    return np.maximum(np.maximum(ss(g0 + .9, g0 - .9, e), ss(g0 * .7 + 1.0, g0 * .7 - 1.0, q)), broken(b, seed + 6, much)), q


def water(seed, amount=.5, lo=1.0, hi=14):
    """Dark water stains with a tide mark at the rim: (stain, rim) 0..1."""
    n = noise(seed, lo, hi, 3.0, ax=1.8, ay=1)
    e = 1 - amount * .55
    return ss(e, e + .16, n), ss(e - .022, e, n) * ss(e + .05, e, n)


def nails(b, seed, dist=15.0, at=(.22, .78), down=(1, 0), run=34.0):
    """Rusty nails at the ends of the boards: (head, rust around and below it). down: which way the rust runs (x, y)."""
    head, rust = np.zeros((N, N), np.float32), np.zeros((N, N), np.float32)
    for s in at:
        X, Y = (b["dx"] - dist) * -b["side"], (b["v"] - s) * b["h"]
        miss = rnd_of(b["ids"] * 4 + (b["side"] > 0) * 2 + int(s > .5), seed) > .24
        head = np.maximum(head, ss(4.2, 2.8, np.hypot(X, Y)) * miss)
        l, q = X * down[0] + Y * down[1], X * down[1] - Y * down[0]
        ln = run * (.3 + rnd_of(b["ids"] * 4 + (b["side"] > 0) * 2 + int(s > .5), seed + 1))
        k = np.where(l < 0, np.hypot(l, q) / 8.0, np.hypot(q / (7.0 - 3.0 * np.clip(l / ln, 0, 1)), np.maximum(l - ln * .3, 0) / (ln * .7)))
        rust = np.maximum(rust, ss(1.0, .25, k) * miss)
    return head, rust


def t_planks(seed=61, rows=17):
    """Floor boards and decks."""
    b = board_rows(seed, rows, .26, 1.6)
    a, h, w, t = old_wood(wood_grain(seed + 10, 20), b["ids"], seed + 20, weather=.30, spread=.36)
    gp, ends = edges(b, seed + 30)
    # worn pale along the middle of the boards, grey and dark towards the ends
    a = a * (1 + .1 * ss(.5, .1, np.abs(b["v"] - .5)) - .2 * ss(34, 2, ends))[..., None]
    st, rim = water(seed + 40, .5)
    sk = st * (.45 + .55 * rnd_of(b["ids"], seed + 41))
    a = mix(a, a * col(.56, .51, .46), sk * .75)
    a = a * (1 - .12 * rim)[..., None]
    hd, ru = nails(b, seed + 42, down=(1, 0), run=20.0)
    a = mix(a, a * col(.95, .56, .34), ru * .7)
    a = mix(a, col(.12, .1, .09), hd * .85)
    # dirt sits beside the joints, moss in some of them
    e = ss(9, 1.5, np.minimum(b["dy"], np.maximum(ends, 0)))
    a = a * (1 - .3 * e * ss(.3, .7, noise(seed + 43, 2, 40, 2.0)))[..., None]
    mo = ss(.74, .86, noise(seed + 44, 2, 60, 2.2)) * ss(11, 2, b["dy"])
    a = mix(a, col(.19, .215, .1), mo * .6)
    a = mix(a, col(.035, .028, .022), gp * .94)
    h = h * (1 - gp) + .12 * gp - hd * .05
    return finish(a, h, np.clip(.84 - sk * .1, 0, 1), 6.5, 4.0, .8, .22)


def t_snow():
    n1, n2, n3 = noise(71, 1.5, 10, 2.6), noise(72, 8, 60, 2.2), noise(73, 100, 512, .8)
    rip = noise(74, 6, 60, 2.6, ax=1.5, ay=.7)
    h = .5 + (n1 - .5) * .34 + (n2 - .5) * .14 + (rip - .5) * .12 + (n3 - .5) * .035
    a = ramp(n1 * .45 + n2 * .3 + rip * .25, col(.66, .715, .79), col(.80, .84, .885), col(.91, .93, .95))
    a = a * (.97 + .06 * n3)[..., None]
    g = np.random.default_rng(75)
    cv = Canvas(a, h)
    for i in range(90):
        for q in blade(g.random() * N, g.random() * N, g.random() * math.tau, g.uniform(10, 26), 3, g.uniform(-.5, .5), 2):
            cv.poly(q, mix(col(.42, .35, .27), col(.6, .56, .5), g.random()), .55)
    a, h = cv.out()
    return finish(a, h, .78, 8.0, 9.0, .35, .15)


def t_tile():
    m = N / 8
    r = ((yy // m).astype(int) * 8 + (xx // m).astype(int))
    d = np.minimum(np.minimum(xx % m, m - xx % m), np.minimum(yy % m, m - yy % m))
    g = np.random.default_rng(81)
    t = g.random(64).astype(np.float32)[r]
    n2, n3 = noise(82, 10, 90, 1.8), noise(83, 80, 512, .9)
    a = ramp(t * .35 + n2 * .35 + n3 * .3, col(.43, .455, .45), col(.53, .55, .54), col(.63, .645, .63))
    gr = ss(4.2, 2.0, d)
    bev = ss(9.0, 3.5, d)
    h = .62 + (t - .5) * .05 - bev * .08 - gr * .26
    br = (t > .88) * crackle(84, 160, 3.6, 12, .9)
    miss = ((t > .945) & (t < .985))
    a = mix(a, col(.29, .275, .25) * (.7 + .6 * n3)[..., None], miss * 1.0)
    h = np.where(miss, .3 + .12 * n2, h)
    a = a * (1 - .62 * gr)[..., None] * (1 - .5 * br)[..., None]
    h = h - br * .12
    dirt = ss(.52, .9, noise(85, 1.5, 160, 2.6))
    a = mix(a, a * col(.68, .62, .5), dirt * .6)
    return finish(a, h, .42 + .35 * dirt + .3 * miss, 8.0, 4.0, 1.0)


def t_gravel():
    a, h = soil(91)
    a = a * .7
    a, h = pebbles(a, h * .4, 92, 5200, 17, .95, .9)
    a, h = pebbles(a, h, 95, 1800, 23, 1.0, .75)
    return finish(a, h, .92, 8.0, 5.0, 1.0)


def t_moss():
    g = np.random.default_rng(104)
    n1, n2, n3 = noise(96, 2, 20, 2.2), noise(97, 24, 140, 1.6), noise(98, 90, 512, .9)
    a = ramp(n1 * .3 + n2 * .35 + n3 * .35, col(.12, .155, .06), col(.235, .29, .1), col(.40, .455, .165))
    h = .35 + n1 * .2 + n2 * .22 + n3 * .14
    cv = Canvas(a, h)
    litter(cv, g, 900, 70, 9, .42)
    grass_strokes(cv, g, 1500, 10, 24, None, .05, .5)
    a, h = cv.out()
    return finish(grade(a, .66, 1.05), h, .95, 7.0, 6.0, 1.0)


# ------------------------------------------------------------------ walls
def t_brick(seed=111, rows=50, cols=15):
    """Old brickwork: uneven courses, mortar washed out, some bricks broken or gone, salt and soot in large patches."""
    bh, bw = N / rows, N / cols
    wy = (noise(seed + 8, 1, 7, 2.2) - .5) * 5                                    # the courses sag
    Y, X0 = (yy + wy) % N, xx + (noise(seed + 9, 2, 16, 2.0) - .5) * 4
    r = (Y // bh).astype(int) % rows
    g = np.random.default_rng(seed)
    x = (X0 + ((r % 2) * .5 + g.uniform(-.1, .1, rows)[r]) * bw) % N
    i = r * cols + (x // bw).astype(int) % cols
    t, t2, t3 = rnd_of(i, seed + 1), rnd_of(i, seed + 2), rnd_of(i, seed + 3)
    n1, n2, n3 = noise(seed + 4, 1, 12, 2.2), noise(seed + 5, 12, 110, 1.8), noise(seed + 6, 70, 400, .9)
    d = np.minimum(np.minimum(x % bw, bw - x % bw), np.minimum(Y % bh, bh - Y % bh) * 1.05)
    d = d + (n2 - .5) * 2.2 + (n3 - .5) * .9 - ss(.82, 1.0, n2) * 2.5 * t3       # chipped corners
    a = ramp(np.clip(t * .62 + n2 * .22 + n1 * .2, 0, 1), col(.265, .155, .12), col(.385, .235, .18), col(.485, .325, .25))
    a = mix(a, col(.225, .18, .16), (t2 > .88) * .7)                              # overburnt ones
    a = mix(a, col(.52, .43, .36), (t2 < .07) * .5)
    a = mix(a, a.mean(-1, keepdims=True) * col(1.07, 1.0, .95), .22)
    mo = ss(3.2, 1.9, d)
    out = ss(.5, .8, noise(seed + 7, 1.5, 40, 2.2))                               # mortar washed out
    gone = (rnd_of(i, seed + 10) + (n1 - .5) * .12 > .972).astype(np.float32) * (1 - mo)
    h = .62 + (t2 - .5) * .12 + (n2 - .5) * .07 - ss(5.5, 2.6, d) * .08
    mc = ramp(n2 * .6 + n3 * .4, col(.31, .29, .26), col(.43, .405, .365)) * (1 - .5 * out)[..., None]
    a = mix(a, mc, mo * .9)
    h = h * (1 - mo) + (.34 - .18 * out) * mo
    a = mix(a, col(.1, .078, .066) * (.7 + .9 * n2)[..., None], gone * .92)
    h = h - gone * .42
    cr = fissures(seed + 14, 3, (200, 520), (3.5, 6.0), .62, 1, math.pi / 2)
    a = a * (1 - .6 * cr)[..., None]
    h = h - cr * .2
    soot = ss(.55, .95, noise(seed + 12, 1.0, 60, 2.6))
    a = mix(a, a * col(.6, .57, .545), soot * .55)
    salt = ss(.80, .97, noise(seed + 13, 1.5, 50, 2.3))
    a = mix(a, col(.6, .575, .535), salt * .34 * (1 - .5 * mo))
    return finish(a, h, .9, 7.0, 3.5, .9, .25)


def t_plaster(seed=121):
    """Plaster in its last years: the colour has gone in sheets, cracks run through it, in places it has fallen off the bricks."""
    n1, n2, n3 = noise(seed, 1, 9, 2.3), noise(seed + 1, 9, 90, 1.9), noise(seed + 2, 70, 400, .9)
    base = ramp(n1 * .5 + n2 * .35 + n3 * .15, col(.47, .445, .4), col(.555, .53, .48), col(.62, .6, .55))
    top = ramp(n1 * .55 + n2 * .35 + n3 * .1, col(.555, .53, .48), col(.635, .612, .56), col(.70, .68, .63))
    f = noise(seed + 3, 1.2, 40, 2.3) + flakes(seed + 13, 5000, .04)
    coat = ss(.33, .338, f)                                      # the last coat of colour, flaked off in sheets
    a = mix(base, top, coat)
    a = a * (1 - .14 * ss(.29, .33, f) * (1 - coat))[..., None]
    h = .68 + (n2 - .5) * .05 + (n3 - .5) * .02 + coat * .03
    cr = fissures(seed + 4, 8, (160, 520), (3.0, 6.5), .34, 3)
    a = a * (1 - .55 * cr)[..., None]
    h = h - cr * .16
    ba, bn = t_brick()
    q = noise(seed + 6, 1.1, 9, 2.4) + (noise(seed + 16, 16, 70, 1.8) - .5) * .085 + flakes(seed + 7, 2600, .035)      # few and large
    hole = ss(.885, .893, q)
    mid = ss(.865, .872, q) * (1 - hole)                        # the rough coat under it
    lip = ss(.82, .868, q) * (1 - mid) * (1 - hole)
    a = mix(a, a * col(.84, .81, .77), lip * .7)
    a = mix(a, ramp(n2 * .6 + n3 * .4, col(.36, .335, .3), col(.47, .445, .4)), mid)
    sh = np.clip(np.roll(1 - hole, 7, 0) - (1 - hole), 0, 1)     # the edge throws its shadow on the bricks
    a = mix(a, ba[..., :3] * (.95 - .55 * blur(sh, 1.5))[..., None], hole)
    h = h - mid * .12
    h = h * (1 - hole) + (ba[..., 3] * .5) * hole
    run = noise(seed + 8, 2.5, 50, 2.0, ax=1.0, ay=7.0)
    a = mix(a, a * col(.7, .66, .59), ss(.74, .98, run) * .5 * (1 - .6 * hole))
    st, rim = water(seed + 9, .4)
    a = mix(a, a * col(.74, .7, .62), st * .5)
    return finish(a, h, .88, 7.0, 4.5, .9, .25)


def t_siding(seed=131, rows=18):
    """Weathered boards lying over each other (walls of sheds and cabins), the rest of an old coat of paint on some."""
    b = board_rows(seed, rows, .22, 1.7)
    a, h, w, t = old_wood(wood_grain(seed + 10, 22, cracks=60), b["ids"], seed + 20, weather=.72, spread=.5)
    v = b["v"]
    # paint: gone in long flakes that follow the grain, better kept high up under the next board
    f = noise(seed + 30, 2, 60, 2.1, ax=4.2, ay=1) * .6 + t["fib"] * .1 + rnd_of(b["ids"], seed + 31) ** 2 * .55 - .12 * v
    pk = ss(.735, .765, f)
    pc = ramp(noise(seed + 32, 2, 40, 2.0) * .6 + t["tone"] * .4, col(.4, .405, .375), col(.5, .505, .465), col(.585, .585, .54))
    lip = ss(.70, .74, f) * (1 - pk)
    a = a * (1 - .25 * lip)[..., None]
    a = mix(a, pc, pk * .88)
    h = h + pk * .05
    h = h * .55 + v * .26
    gp, ends = edges(b, seed + 40, (1.2, 2.6), 1.1)
    sh = ss(.0, .16, v)                                                         # the board above throws a shadow
    a = a * (.5 + .5 * sh)[..., None] * (1 - .22 * ss(34, 2, ends))[..., None]
    hd, ru = nails(b, seed + 42, down=(0, 1), run=40.0, at=(.3, .74))
    a = mix(a, a * col(.92, .5, .3), ru * .75)
    a = mix(a, col(.12, .09, .08), hd * .85)
    st, rim = water(seed + 43, .45)
    a = mix(a, a * col(.6, .56, .5), st * .6)
    run = noise(seed + 44, 2, 46, 2.0, ax=.8, ay=7.0)
    a = mix(a, a * col(.62, .58, .52), ss(.84, .99, run) * .3)
    mo = ss(.8, .94, noise(seed + 45, 2, 60, 2.3)) * (.35 + .65 * ss(.45, 1, v))
    a = mix(a, ramp(noise(seed + 46, 60, 400, 1.0), col(.13, .155, .075), col(.27, .3, .15)), mo * .6)
    a = mix(a, col(.04, .033, .027), gp * .9)
    h = h - gp * .3
    return finish(a, h, .88, 7.5, 5.0, 1.0, .22)


def n01(a):
    return .4 + .6 * a


def t_logs(seed=151, rows=15):
    """Trunks on top of each other, moss and clay between them."""
    b = board_rows(seed, rows, .24, 1.0)
    gr = wood_grain(seed + 10, 20, (6, 13), 74, 44.0)
    a, h, w, t = old_wood(gr, b["ids"], seed + 20, weather=.46, spread=.46)
    wob = (noise(seed + 30, 1, 9, 2.2, ax=1.0, ay=.2) - .5) * 9
    v = np.clip(b["v"] + wob / b["h"] * (1 - np.abs(b["v"] - .5) * 2) ** .5, 0, 1)
    dome = np.sqrt(np.clip(1 - (v * 2 - 1) ** 2, 0, 1))
    # what is left of the bark, dark and with a crisp edge
    bk = ss(.90, .915, noise(seed + 31, 1.5, 30, 2.1, ax=6.5, ay=1) + (rnd_of(b["ids"], seed + 32) ** 4 - .2) * .5)
    bt = noise(seed + 33, 20, 160, 1.2, ax=11.0, ay=1)
    a = mix(a, ramp(bt, col(.135, .105, .08), col(.215, .172, .135), col(.31, .26, .21)), bk * .9)
    h = h + bk * .07 + (bt - .5) * .05 * bk
    # bleached on the shoulder, dark towards the joint
    a = a * (.36 + .76 * dome + .14 * ss(.5, .2, v) * dome)[..., None]
    st, rim = water(seed + 34, .5)
    a = mix(a, a * col(.58, .53, .47), st * .6)
    fill = ss(.36, .12, dome + (noise(seed + 35, 8, 110, 1.5, ax=2) - .5) * .22)
    fc = mix(ramp(noise(seed + 36, 50, 400, 1.0), col(.2, .18, .13), col(.36, .32, .235)), ramp(noise(seed + 37, 50, 400, 1.0), col(.12, .145, .07), col(.26, .29, .14)), ss(.45, .6, noise(seed + 38, 2, 30, 2.0)))
    a = mix(a, fc, fill * .8)
    h = (.13 + dome * .74) + (h - .62) * .6
    return finish(a, h, .88, 7.0, 7.0, .7, .25)


def fissures(seed, n, ln, w, wild=.35, forks=2, down=None):
    """Cracks in stone and plaster, 0..1: they wander, fork and run out thin. ln, w in px; down: an angle they prefer."""
    g = np.random.default_rng(seed)
    S = 2
    m = np.zeros((N * S, N * S), np.float32)

    def run(x, y, a, l, b, depth):
        k = max(3, int(l / 11))
        for i in range(k):
            t = i / k
            x1, y1 = x + math.cos(a) * l / k, y + math.sin(a) * l / k
            hw = max(.55, b * .5 * (1 - t) ** .8 * g.uniform(.55, 1.3))
            nx, ny = -math.sin(a) * hw, math.cos(a) * hw
            for ox in (-N, 0, N):
                for oy in (-N, 0, N):
                    q = np.array([(x + nx, y + ny), (x1 + nx * .9, y1 + ny * .9), (x1 - nx * .9, y1 - ny * .9), (x - nx, y - ny)], np.float32) + (ox, oy)
                    if q.max() > -20 and q.min() < N + 20:
                        cv2.fillPoly(m, [np.round(q * S).astype(np.int32)], float(min(1, .45 + hw * .5)))
            if depth > 0 and g.random() < forks / k:
                run(x1, y1, a + g.choice([-1, 1]) * g.uniform(.5, 1.2), l * (1 - t) * g.uniform(.35, .8), b * (1 - t) * .75, depth - 1)
            x, y = x1, y1
            a += g.normal(0, wild) * (1.0 if g.random() < .7 else 2.2)
            if down is not None:
                a += (down - a) * .12

    for i in range(n):
        run(g.random() * N, g.random() * N, (g.random() * math.tau if down is None else down + g.normal(0, .5)), g.uniform(*ln), g.uniform(*w), 2)
    return cv2.resize(m, (N, N), interpolation=cv2.INTER_AREA)


def flakes(seed, n, amount):
    """Small angular plates (about n on the tile), each with a value of its own around 0: makes the edge of a patch break
    along plates and not along a smooth curve."""
    return (rnd_of(cells(seed, n)[2], seed + 1) - .5) * amount


def rust_on(seed, cover=.12, lo=1.2, hi=80, ax=1.0, ay=1.6, base=None):
    """Crisp patches of rust that run down: (mask, colour, dark rim). cover: share of the surface; base: adds to the field."""
    n = noise(seed, lo, hi, 2.15, ax=ax, ay=ay)
    if base is not None:
        n = n + base
    e = 1 - cover
    k = ss(e, e + .012, n)
    q = noise(seed + 1, 10, 220, 1.5)
    d = np.clip((n - e) / (cover + .02), 0, 1)
    c = ramp(np.clip(.15 + d * .75 + (q - .5) * .55, 0, 1), col(.45, .27, .15), col(.34, .185, .105), col(.225, .125, .08), col(.15, .095, .07))
    return k, c, ss(e - .035, e, n) * (1 - k)


def t_corrugated(seed=161, ridges=30):
    """Corrugated iron, neutral (multiplied with the paint colour * 2): single sheets that lap over each other, each
    with a past of its own. Ridges run along y, rust runs down."""
    per = N / ridges
    crest = np.sin(xx / per * math.tau)
    g = np.random.default_rng(seed)
    widths = np.array([7, 8, 6, 9])
    x1 = np.cumsum(widths) * per
    c = np.searchsorted(x1, xx[0], side="right").clip(0, 3)
    idd, dy = np.zeros((N, N), int), np.full((N, N), 1e3, np.float32)
    nid = 0
    for i in range(4):
        m = c == i
        cuts = np.sort((g.random() + np.array([0, g.uniform(.42, .58)])) % 1.0) * N
        for j, q in enumerate(cuts):
            t = ((yy[:, 0] - q + N / 2) % N) - N / 2
            wob = np.interp(np.arange(N), np.linspace(0, N, 9), g.uniform(-5, 5, 9))
            dd = t[:, None] + wob[None, :] + xx * g.uniform(-.02, .02)
            dy[:, m] = np.where(np.abs(dd[:, m]) < np.abs(dy[:, m]), dd[:, m], dy[:, m])
            idd[:, m] = np.where((yy[:, 0] >= q)[:, None], nid + j, np.where((yy[:, 0] < cuts[0])[:, None], nid + 1, idd[:, m]))
        nid += 2
    t, t2, t3 = rnd_of(idd, seed + 1), rnd_of(idd, seed + 2), rnd_of(idd, seed + 3)
    x0 = np.concatenate([[0], x1[:-1]])[c][None, :]
    dl, dr = xx - x0, x1[c][None, :] - xx
    n1, n2 = noise(seed + 4, 1, 10, 2.2), noise(seed + 5, 6, 120, 1.8, ax=2.2, ay=.5)
    v = .5 + (t - .5) * .22 + (n1 - .5) * .08 + (n2 - .5) * .05
    a = np.dstack([v, v, v]) * mix(col(1.1, 1.0, .9), col(.92, 1.0, 1.07), t2)
    a = a * (.93 + .11 * crest)[..., None]
    # rust: some sheets are nearly gone, most have patches that start at the laps, the screws and the crests
    old = np.where(t3 > .86, .42, np.where(t3 > .5, .1, -.03))
    lap = ss(120, 0, np.where(dy > 0, 1e3, -dy)) * .16 + ss(60, 0, np.where(dy > 0, dy, 1e3)) * .08
    k, rc, rim = rust_on(seed + 6, .13, 1.4, 90, 1.0, 2.4, old + lap + crest * .012)
    a = a * (1 - .22 * rim)[..., None]
    a = mix(a, rc * (1 + .16 * crest)[..., None], k * .95)
    hd, ru = np.zeros((N, N), np.float32), np.zeros((N, N), np.float32)
    for i in range(34):
        x, y, l = (g.integers(0, ridges) + .25) * per, g.random() * N, g.uniform(20, 120)
        X, Y = ((xx - x + N / 2) % N) - N / 2, ((yy - y + N / 2) % N) - N / 2
        hd = np.maximum(hd, ss(5.5, 4.0, np.hypot(X, Y)))
        q = np.where(Y < 0, np.hypot(X, Y) / 9, np.hypot(X / (8 - 4 * np.clip(Y / l, 0, 1)), np.maximum(Y - l * .3, 0) / (l * .7)))
        ru = np.maximum(ru, ss(1, .3, q))
    a = mix(a, a * col(1.0, .62, .4), ru * .7 * (1 - k))
    a = mix(a, col(.22, .18, .16), hd * .85)
    # laps: the upper sheet ends in a wavy edge and throws a shadow on the one below; sheets lap at the side too
    sh = ss(26, 2, np.where(dy > 0, dy, 1e3)) * .5 + ss(13, 2, np.where(dl > 0, dl, 1e3)) * .3
    ln = ss(3.4, 1.4, np.abs(dy)) * .75 + ss(3.2, 1.4, dr) * .5
    a = a * (1 - np.clip(sh, 0, .7))[..., None] * (1 - .7 * np.clip(ln, 0, 1))[..., None]
    h = .5 + .4 * crest + np.where(dy < 0, .05, 0) * ss(60, 0, np.abs(dy)) - ln * .12 - k * .03 + (n1 - .5) * .1
    return finish(a, h, np.clip(.5 + k * .4 + (n2 - .5) * .12, 0, 1), 6.5, 5.0, .5, .25)


def t_paint(seed=171):
    """Old paint on sheet metal, neutral: calm faces with worn and bleached places, scratches, dents. Where it has come off
    down to the rust is decided in the shader (prop.gdshader, `old`), so that no two things show the same hole."""
    n1, n2 = noise(seed, 1, 8, 2.3), noise(seed + 1, 8, 90, 1.9)
    run = noise(seed + 2, 3, 70, 1.8, ax=1.0, ay=9.0)
    v = .5 + (n1 - .5) * .13 + (n2 - .5) * .03 + (run - .5) * .045
    a = np.dstack([v, v, v])
    h = .62 + (n1 - .5) * .12 + (noise(seed + 3, 2, 12, 2.4) - .5) * .1             # dents
    # the top coat is worn thin in places: the edge breaks along small plates, not along a curve
    f = noise(seed + 4, 1.4, 120, 1.9) + flakes(seed + 5, 9000, .07)
    th = ss(.80, .815, f)
    a = mix(a, a * col(.93, .90, .87), th)
    h = h - th * .02
    dirt = ss(.62, .9, noise(seed + 6, 2, 60, 2.0, ax=1.0, ay=3.0))
    a = mix(a, a * col(.86, .80, .72), dirt * .55)
    cv = Canvas(a, h)
    g = np.random.default_rng(seed + 7)
    for i in range(13):                        # bunches of scratches
        x, y, d = g.random() * N, g.random() * N, g.random() * math.tau
        for j in range(g.integers(2, 6)):
            c = col(.6, .59, .57) if g.random() < .5 else col(.36, .335, .32)
            for q in blade(x + g.normal(0, 16), y + g.normal(0, 16), d + g.normal(0, .12), g.uniform(26, 150), g.uniform(1.5, 2.6), g.uniform(-.12, .12), 3):
                cv.poly(q, c, .6)
    a, h = cv.out()
    return finish(a, h, np.clip(.5 + th * .12 + dirt * .12 + (n1 - .5) * .14, 0, 1), 5.0, 3.0, .6, .25)


def t_rust(seed=181):
    """Iron rusted through and through: dark scale that comes off in plates, orange where it is fresh and where water ran."""
    n1, n2, n3 = noise(seed, 1.2, 12, 2.2), noise(seed + 1, 8, 90, 1.9), noise(seed + 2, 70, 400, 1.0)
    a = ramp(n1 * .5 + n2 * .4 + n3 * .1, col(.17, .105, .075), col(.27, .155, .1), col(.36, .21, .125))
    f = noise(seed + 3, 1.5, 90, 2.05)
    sc, lip = ss(.66, .675, f), ss(.60, .66, f) * (1 - ss(.66, .675, f))
    a = mix(a, ramp(n2, col(.12, .082, .066), col(.2, .13, .098)), sc * .85)
    a = mix(a, col(.47, .275, .14), lip * .5)
    run = ss(.78, .97, noise(seed + 4, 3, 60, 2.0, ax=1.0, ay=8.0))
    a = mix(a, col(.45, .255, .125), run * .4)
    pit = ss(.95, .985, noise(seed + 5, 14, 90, 1.6))
    a = a * (1 - .4 * pit)[..., None]
    return finish(a, .5 + (n2 - .5) * .16 + sc * .1 + (n3 - .5) * .06 - pit * .14, .86, 6.5, 4.0, .8, .25)


def t_wood(seed=191):
    """Bare sawn wood, grain along x, neutral in tone, for everything that is nailed together from single boards."""
    t = wood_grain(seed, 15, (5, 9), 34, 26.0)
    v = .5 + (t["tone"] - .5) * .42
    w = ss(.35, .8, noise(seed + 20, 1, 12, 2.2, ax=3.4, ay=1))        # gone grey
    a = np.dstack([v, v, v]) * mix(col(1.07, .99, .91), col(.99, 1.04, 1.07), w)
    a = a * (1 - .62 * t["crack"])[..., None]
    a = mix(a, a * col(.56, .46, .38), t["knot"] * .9)
    st, rim = water(seed + 21, .42)
    a = mix(a, a * col(.66, .61, .56), st * .6)
    a = a * (1 - .1 * rim)[..., None]
    h = .62 + (t["tone"] - .5) * .12 - t["crack"] * .26
    return finish(a, h, .84, 6.0, 3.0, .8, .2)


def t_bark(seed=201):
    """Pine bark: long plates along y between dark furrows, each in thin layers, flaked off to the red-brown below in places."""
    g = np.random.default_rng(seed)
    st = 3.4                                            # how much longer than wide the plates are
    dx = (noise(seed + 1, 2, 14, 2.4, ay=.6) - .5) * 44 + (noise(seed + 2, 24, 130, 1.6, ay=.6) - .5) * 9
    dy = (noise(seed + 3, 3, 40, 2.0) - .5) * 70
    n = 74
    t = cKDTree(np.stack([g.random(n) * N / st, g.random(n) * N], -1), boxsize=[N / st, N])
    d, i = t.query(np.stack([(((yy + dy) % N) / st % (N / st)).ravel(), ((xx + dx) % N).ravel()], -1), k=2)
    e, ids = (d[:, 1] - d[:, 0]).reshape(N, N).astype(np.float32), i[:, 0].reshape(N, N)
    own = rnd_of(ids, seed + 4)
    fib = noise(seed + 5, 16, 200, 1.3, ax=1.0, ay=7.0)                  # fibres along the trunk
    lay = e / 34 + (noise(seed + 6, 8, 90, 1.8, ay=2.0) - .5) * .5       # layers: the middle of a plate stands out most
    step = np.floor(np.clip(lay, 0, .99) * 3) / 3
    fur = ss(6.0, 1.2, e + (fib - .5) * 4)
    k = np.clip(.18 + step * .34 + (own - .5) * .5 + (fib - .5) * .5, 0, 1)
    a = ramp(k, col(.232, .19, .153), col(.335, .283, .23), col(.44, .388, .33))
    red = ss(.8, .9, noise(seed + 7, 1.2, 24, 2.2, ax=1.0, ay=2.4) + (own - .5) * .16)
    a = mix(a, ramp(k, col(.24, .15, .1), col(.345, .228, .155), col(.43, .305, .215)), red * .75)
    a = mix(a, col(.35, .375, .31), ss(.84, .93, noise(seed + 8, 3, 40, 2.0)) * .35)
    a = a * (1 - .6 * fur)[..., None]
    h = .45 + step * .22 + (own - .5) * .08 + (fib - .5) * .08 - fur * .3 - red * .05
    return finish(a, h, .94, 7.0, 6.0, .8, .2)


def t_fabric(seed=211):
    """Canvas, neutral: long soft folds, the creases of having been packed away, tide marks, a few patches sewn on."""
    n1, n2, n3 = noise(seed, 1, 6, 2.4), noise(seed + 1, 8, 60, 2.0), noise(seed + 2, 90, 400, .8)
    wob = (noise(seed + 3, 1, 4, 2.8) - .5) * 60
    fold = warp(noise(seed + 4, 2.2, 13, 2.8, ax=1.0, ay=3.6), wob, wob * .3)
    v = .5 + (n1 - .5) * .12 + (fold - .5) * .05 + (n2 - .5) * .035 + (n3 - .5) * .02
    a = np.dstack([v, v, v]) * mix(col(1.02, 1.0, .97), col(.97, 1.0, 1.03), n1)
    h = .5 + (n1 - .5) * .3 + (fold - .5) * .42
    for ax_, c in ((xx, (.17, .66)), (yy, (.31, .83))):      # it lay folded for years: faded, worn lines
        for q in c:
            e = np.abs(((ax_ - q * N + (n2 - .5) * 7 + (n1 - .5) * 22 + N / 2) % N) - N / 2)
            worn = ss(.3, .7, noise(seed + 7 + int(q * 100), 2, 20, 2.0))
            a = a * (1 + .16 * ss(3.4, .6, e) * worn)[..., None]
            h = h + ss(9, 0, e) * .05
    g = np.random.default_rng(seed + 5)
    for i in range(4):                        # patches
        x, y, w, d, r = g.random() * N, g.random() * N, g.uniform(40, 86), g.uniform(34, 70), g.uniform(-.35, .35)
        X, Y = ((xx - x + N / 2) % N) - N / 2, ((yy - y + N / 2) % N) - N / 2
        U, V = X * math.cos(r) + Y * math.sin(r), -X * math.sin(r) + Y * math.cos(r)
        e = np.minimum(w - np.abs(U), d - np.abs(V)) + (n2 - .5) * 4
        k = ss(-.8, .8, e)
        st_ = ss(1.6, .6, np.abs(e - 5)) * (np.sin((U + V) * .75) > .1) * k
        a = mix(a, a * (g.uniform(.78, 1.2) * col(g.uniform(.93, 1.07), 1.0, g.uniform(.93, 1.07))), k)
        a = a * (1 - .35 * st_)[..., None] * (1 - .3 * ss(4, 0, np.abs(e)) * (1 - k))[..., None]
        h = h + k * .05
    st, rim = water(seed + 6, .5, 1.0, 90)
    a = mix(a, a * col(.68, .63, .54), st * .5)
    a = a * (1 - .1 * rim)[..., None]
    return finish(a, h, .95, 4.0, 9.0, .4, .1)


def t_panel(seed=221):
    """Cast concrete panels: each a little different, corners broken off to the iron, water runs from the joints."""
    n1, n2, n3 = noise(seed, 1, 12, 2.2), noise(seed + 1, 12, 110, 1.8), noise(seed + 2, 90, 400, .8)
    m = N / 2
    g = np.random.default_rng(seed + 3)
    i = (yy // m).astype(int) * 2 + (xx // m).astype(int)
    t = np.array([.3, .72, .62, .12])[i]
    a = ramp(np.clip(n1 * .42 + n2 * .26 + n3 * .1 + t * .3, 0, 1), col(.335, .333, .318), col(.44, .436, .412), col(.545, .54, .512))
    h = .66 + (n2 - .5) * .05 + (n3 - .5) * .025 + (t - .5) * .05
    X, Y = xx % m, yy % m
    dx, dy = np.minimum(X, m - X), np.minimum(Y, m - Y)
    wob = (n2 - .5) * 5 + (noise(seed + 4, 3, 30, 2.0) - .5) * 5
    j = ss(4.6, 2.2, np.minimum(dx, dy) + wob * .35)
    ch = ss(58, 55, np.hypot(dx * 1.25, dy) + (noise(seed + 5, 3, 40, 2.2) - .5) * 70 + flakes(seed + 12, 3000, 22) + (rnd_of(i * 4 + (X > m / 2) * 2 + (Y > m / 2), seed + 6) < .55) * 60)
    a = mix(a, ramp(noise(seed + 7, 20, 200, 1.2), col(.25, .235, .215), col(.40, .38, .35), col(.5, .48, .45)), ch * .85)
    bar = ch * ss(3.8, 2.6, np.abs(dx - 19 + dy * .12))
    a = mix(a, col(.31, .17, .1), bar * .9)
    h = h - ch * .26 + bar * .12
    a = a * (1 - .7 * j)[..., None]
    h = h - j * .3
    for px_ in (.2, .8):
        for py_ in (.2, .8):
            q = np.hypot(X - m * px_, Y - m * py_)
            k = ss(8.5, 6.5, q)
            l = np.where(Y > m * py_, np.hypot((X - m * px_) / 7.0, (Y - m * py_) / 90.0), 9)
            a = mix(a, a * col(.72, .64, .55), ss(1, .2, l) * .6 * (rnd_of(i, seed + int(px_ * 10) + int(py_ * 100)) > .4))
            a = a * (1 - .62 * k)[..., None]
            h = h - k * .25
    cr = fissures(seed + 8, 5, (180, 520), (3.0, 6.0), .3, 2)
    a = a * (1 - .58 * cr)[..., None]
    h = h - cr * .18
    run = noise(seed + 9, 2.5, 44, 2.0, ax=1.0, ay=7.0)
    a = mix(a, a * col(.64, .6, .53), ss(.6, .98, run) * ss(1.0, .15, Y / m) * .62)
    st, rim = water(seed + 10, .45)
    a = mix(a, a * col(.76, .74, .69), st * .5)
    mo = ss(.8, .95, noise(seed + 11, 2, 60, 2.2)) * ss(.4, 1.0, Y / m)
    a = mix(a, col(.24, .265, .17), mo * .4)
    return finish(a, h, .87, 7.0, 4.0, .9, .25)


def t_walltile(seed=231):
    """Wall tiles: yellowed, cracked, some fallen off in groups."""
    m = N / 16
    i = ((yy // m).astype(int) * 16 + (xx // m).astype(int))
    X, Y = xx % m, yy % m
    d = np.minimum(np.minimum(X, m - X), np.minimum(Y, m - Y))
    t, t2 = rnd_of(i, seed), rnd_of(i, seed + 1)
    n1, n2, n3 = noise(seed + 2, 1, 9, 2.2), noise(seed + 3, 8, 90, 1.8), noise(seed + 4, 90, 400, .8)
    a = ramp(t * .35 + n1 * .4 + n2 * .2, col(.53, .55, .53), col(.635, .65, .625), col(.72, .725, .70))
    gr = ss(3.4, 1.5, d)
    h = .64 - ss(7, 2.5, d) * .08 - gr * .2 + (t2 - .5) * .05
    tone = cv2.resize(n1[::64, ::64], (16, 16), interpolation=cv2.INTER_AREA)
    miss = (rnd_of(i, seed + 5) * .5 + tone[(yy // m).astype(int), (xx // m).astype(int)] * .55 > .86).astype(np.float32)
    s = np.where(t2 > .5, X - Y, X + Y - m) + (n1 - .5) * 30 + (n2 - .5) * 5
    cr = np.maximum(ss(2.4, 1.0, np.abs(s)) * ((t > .9) & (t2 * 7 % 1 > .3)), fissures(seed + 8, 5, (120, 420), (2.4, 4.0), .3, 2)) * (1 - miss)
    a = a * (1 - .5 * gr)[..., None] * (1 - .6 * cr)[..., None]
    a = mix(a, ramp(n2 * .6 + n3 * .4, col(.29, .27, .24), col(.4, .375, .335)), miss)
    h = np.where(miss > .5, .34 + n2 * .06, h - cr * .14)
    run = noise(seed + 6, 2.5, 50, 2.0, ax=1.0, ay=7.0)
    a = mix(a, a * col(.72, .63, .46), ss(.68, .98, run) * .6)
    st, rim = water(seed + 7, .45)
    a = mix(a, a * col(.76, .7, .58), st * .55)
    return finish(a, h, .32 + .5 * miss + .2 * n2, 7.0, 3.0, 1.0, .3)


def t_card():
    n1, n2, n3 = noise(241, 1.5, 14, 2.2), noise(242, 20, 200, 1.5), noise(243, 100, 512, .7)
    v = .5 + (n1 - .5) * .12 + (n2 - .5) * .08 + (n3 - .5) * .08 + .02 * np.sin(yy / N * math.tau * 90)
    a = np.dstack([v, v, v])
    st = ss(.7, .95, noise(244, 1.5, 160, 2.5))
    a = mix(a, a * col(.74, .68, .6), st * .6)
    return finish(a, .5 + (n2 - .5) * .12, .92, 4.0, 4.0, .6)


def t_rubber():
    n1, n2, n3 = noise(251, 2, 20, 2.2), noise(252, 30, 260, 1.4), noise(253, 120, 512, .6)
    v = .5 + (n1 - .5) * .1 + (n2 - .5) * .1 + (n3 - .5) * .06
    a = np.dstack([v, v, v])
    sc = ss(.9, .95, noise(254, 8, 200, 1.6))
    a = mix(a, a * 1.4, sc * .4)
    return finish(a, .5 + (n2 - .5) * .12, .7 + .15 * n3, 5.0, 3.0, .6)


# ------------------------------------------------------------------ foliage
class Leafy:
    """One cell of the foliage atlas: premultiplied colour + alpha + height, drawn at 2x. y up, origin bottom centre."""

    def __init__(self, size):
        self.n = size
        self.a = np.zeros((size * 2, size * 2, 4), np.float32)
        self.h = np.zeros((size * 2, size * 2), np.float32)

    def poly(self, pts, c, h=.5):
        p = np.asarray(pts, np.float32)
        q = np.round(np.stack([(p[:, 0] + self.n * .5) * 2, (self.n - p[:, 1]) * 2], -1)).astype(np.int32)
        cv2.fillPoly(self.a, [q], (float(c[0]), float(c[1]), float(c[2]), 1.0))
        cv2.fillPoly(self.h, [q], float(h))

    def stroke(self, x, y, ang, ln, w, bend, c0, c1, h=.5, n=3):
        for j, q in enumerate(blade(x, y, ang, ln, w, bend, n)):
            self.poly(q, mix(c0, c1, (j + .5) / n), h)

    def leaf(self, x, y, ang, ln, w, c, h=.5):
        up, dn = leaf_shape(x, y, ang, ln, w)
        self.poly(up + dn[::-1], c, h)
        self.poly(up, c * 1.25, h + .03)

    def out(self):
        n = self.n
        a = cv2.resize(self.a, (n, n), interpolation=cv2.INTER_AREA)
        h = cv2.resize(self.h, (n, n), interpolation=cv2.INTER_AREA)
        al = np.clip(a[..., 3:4], 0, 1)
        rgb = np.where(al > .001, a[..., :3] / np.maximum(al, .001), 0)
        # bleed colour into the empty parts so mipmaps keep their tone
        fill, w = rgb * al, al.copy()
        for s in (2, 5, 12, 30, 80):
            fb = np.dstack([gaussian_filter(rgb[..., i] * al[..., 0], s) for i in range(3)])
            wb = gaussian_filter(al[..., 0], s)[..., None]
            rgb2 = fb / np.maximum(wb, 1e-5)
            m = (al < .02) & (wb > 1e-4) & (w < .02)
            fill = np.where(m, rgb2, fill)
            w = np.where(m, 1.0, w)
        rgb = np.where(al > .02, rgb, fill)
        hx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 1.6
        hy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 1.6
        l = np.sqrt(hx * hx + hy * hy + 1)
        nrm = np.dstack([-hx / l * .5 + .5, hy / l * .5 + .5, np.full((n, n), .85, np.float32), np.ones((n, n), np.float32)])
        return np.dstack([np.clip(rgb, 0, 1), al[..., 0]]), nrm


def needles_on(L, g, x, y, ang, ln, c0, c1, n, nl, h):
    """Needles on both sides of a twig."""
    for i in range(n):
        t = (i + g.random()) / n
        px, py = x + math.cos(ang) * ln * t, y + math.sin(ang) * ln * t
        for s in (-1, 1):
            a = ang + s * g.uniform(.55, 1.15) * (1 - .35 * t)
            k = np.clip(t * .7 + g.uniform(-.1, .4), 0, 1)
            c = mix(c0, c1, k)
            L.stroke(px, py, a, nl * g.uniform(.75, 1.25) * (1 - .25 * t), 3.4, s * -.25, c * .85, c * 1.12, h + .2 * k, 2)


def c_spruce(seed, size=512, c0=col(.05, .085, .05), c1=col(.25, .33, .15), gap=1.0, brown=0.0):
    g = np.random.default_rng(seed)
    L = Leafy(size)
    ln = size * .95
    stem = col(.23, .165, .115)
    for lay in range(2):            # a darker layer below, the fresh one above
        t = .05
        s = 1
        while t < .985:
            y = t * ln
            tl = ln * .47 * (1 - t) ** .62 * g.uniform(.78, 1.08) * (ss(0, .16, t) * .55 + .45) + 10
            a = math.pi / 2 - s * g.uniform(.75, 1.08) * (1 - .35 * t)
            k0, k1 = (c0 * .7, mix(c0, c1, .45)) if lay == 0 else (mix(c0, c1, .25), c1)
            if brown > 0 and g.random() < brown:
                k0, k1 = col(.2, .13, .075), col(.43, .3, .16)
            x0, y0 = 0.0, y
            L.stroke(x0, y0, a, tl, 5, 0, stem, stem * 1.2, .35 + lay * .2, 3)
            # side twigs on the side twigs
            m = max(1, int(tl / 30))
            for j in range(m):
                tt = (j + .6) / (m + .4)
                for q in (-1, 1):
                    b = a + q * g.uniform(.6, .95)
                    bl = tl * .36 * (1 - tt * .75) * g.uniform(.7, 1.15) + 7
                    bx, by = x0 + math.cos(a) * tl * tt, y0 + math.sin(a) * tl * tt
                    needles_on(L, g, bx, by, b, bl, k0, k1, max(2, int(bl / 5.5)), 13, .4 + .2 * lay)
            needles_on(L, g, x0, y0, a, tl, k0, k1, int(tl / 6), 14, .45 + .2 * lay)
            t += gap * g.uniform(.026, .04) * (1.25 if lay == 0 else 1.0)
            s = -s
        if lay == 1:
            L.stroke(0, 0, math.pi / 2, ln * .6, 8, 0, stem * .8, stem * 1.1, .8, 4)
        needles_on(L, g, 0, ln * .55, math.pi / 2, ln * .44, c0, c1, 46, 14, .7)
    return L.out()


def twigs(L, g, x, y, a, ln, w, c, depth, tips):
    n = 4
    px, py, aa = x, y, a
    for i in range(n):
        L.stroke(px, py, aa, ln / n * 1.08, w * (1 - .2 * i), 0, c * .9, c * 1.1, .4, 1)
        px += math.cos(aa) * ln / n
        py += math.sin(aa) * ln / n
        aa += g.uniform(-.28, .28)
        if depth > 0 and i > 0:
            twigs(L, g, px, py, aa + g.choice([-1, 1]) * g.uniform(.5, 1.0), ln * g.uniform(.42, .62), w * .6, c, depth - 1, tips)
    tips.append((px, py, aa))


def c_leaves(seed, size=512, cols=None, n=420, lo=11, hi=19, spread=.06, aspect=.62):
    """A spray of small leaves on twigs, dark ones behind."""
    g = np.random.default_rng(seed)
    L = Leafy(size)
    tips, sticks = [], col(.2, .16, .125)
    for k in range(7):
        twigs(L, g, g.uniform(-10, 10), size * .03, math.pi / 2 + (k - 3) * .2 + g.uniform(-.1, .1), size * g.uniform(.46, .62) * (1 - .05 * abs(k - 3)), 7, sticks, 2, tips)
    P = np.array([(t[0], t[1]) for t in tips])
    for i in range(n):
        k = i / n
        x0, y0 = P[g.integers(0, len(P))]
        f = g.random() ** .6            # anywhere between the middle of the spray and the tip of a twig
        x = x0 * f + g.normal(0, size * spread)
        y = size * .3 + (y0 - size * .3) * f + g.normal(0, size * spread)
        if not (-size * .47 < x < size * .47 and size * .04 < y < size * .965):
            continue
        c = mix(cols[0] * .8, cols[1], min(1, k * 1.1) * g.uniform(.7, 1.2))
        if len(cols) > 2 and g.random() < .1:
            c = cols[2]
        L.leaf(x, y, math.atan2(y - size * .1, x) + g.uniform(-1.3, 1.3), g.uniform(lo, hi), g.uniform(lo, hi) * aspect, c * g.uniform(.85, 1.15), .4 + .5 * k)
    return L.out()


def c_bare(seed, size=512):
    g = np.random.default_rng(seed)
    L = Leafy(size)
    tips = []
    for k in range(4):
        twigs(L, g, g.uniform(-8, 8), 2, math.pi / 2 + (k - 1.5) * .28 + g.uniform(-.1, .1), size * g.uniform(.5, .66), 10, col(.26, .22, .185), 3, tips)
    return L.out()


def c_fern(seed, size=512):
    g = np.random.default_rng(seed)
    L = Leafy(size)
    ln = size * .95
    c0, c1 = col(.08, .125, .045), col(.31, .40, .13)
    n = 21
    for i in range(n):
        t = .1 + i / n * .86
        pl = ln * .40 * math.sin(math.pi * min(1, t * .86 + .16)) ** .9 * (1 - t * .28) + 8
        for s in (-1, 1):
            a = math.pi / 2 - s * (1.22 - .42 * t + g.uniform(-.05, .05))
            c = mix(c0, c1, np.clip(t * .8 + .1 + g.uniform(-.2, .25), 0, 1))
            m = max(4, int(pl / 13))
            L.stroke(0, t * ln, a, pl, 5, s * -.12, c * .7, c, .4, 3)
            for j in range(m):
                tt = (j + .3) / m
                x, y = math.cos(a) * pl * tt, t * ln + math.sin(a) * pl * tt
                for q in (-1, 1):
                    L.leaf(x + math.cos(a + q * 1.05) * 8 * (1 - tt), y + math.sin(a + q * 1.05) * 8 * (1 - tt), a + q * .85, 21 * (1 - tt * .75), 8, c * g.uniform(.85, 1.2), .5 + .2 * t)
    L.stroke(0, 0, math.pi / 2, ln, 7, 0, col(.22, .19, .09), col(.3, .36, .14), .8, 6)
    return L.out()


def c_tuft(seed, size=512, n=26, lo=.35, hi=.92, w=13, spread=.62, c0=col(.1, .13, .05), c1=col(.39, .44, .18), dry=.12, flower=None):
    g = np.random.default_rng(seed)
    L = Leafy(size)
    for i in range(n):
        k = i / n
        x = g.normal(0, size * .05)
        a = math.pi / 2 + g.uniform(-spread, spread)
        ln = size * g.uniform(lo, hi) * (1 - .25 * abs(a - math.pi / 2))
        a1 = mix(c0, c1, np.clip(.45 + k * .6 + g.uniform(-.2, .2), 0, 1))
        if g.random() < dry:
            a1 = mix(a1, G_DRY * 1.08, .8)
        L.stroke(x, 0, a, ln, w * g.uniform(.75, 1.2), (a - math.pi / 2) * g.uniform(.5, 1.6), mix(c0, a1, .25), a1 * 1.1, .3 + .6 * k, 6)
    if flower is not None:
        for i in range(flower[1]):
            x, y = g.uniform(-.3, .3) * size, g.uniform(.55, .93) * size
            L.stroke(x * .3, 0, math.atan2(y, x * .7), math.hypot(x * .7, y), 5, 0, c0, c1, .5, 4)
            for q in range(5):
                L.leaf(x + math.cos(q * 1.256) * 8, y + math.sin(q * 1.256) * 8, q * 1.256, 17, 12, flower[0] * g.uniform(.85, 1.1), .95)
            L.leaf(x, y, 0, 9, 9, col(.7, .55, .15), 1.0)
    return L.out()


def c_weed(seed, size=512):
    g = np.random.default_rng(seed)
    L = Leafy(size)
    for i in range(17):
        k = i / 17
        a = math.pi / 2 + g.uniform(-1.15, 1.15)
        ln = size * g.uniform(.35, .75)
        c = mix(col(.1, .15, .06), col(.32, .42, .16), k * g.uniform(.8, 1.2))
        x, y = math.cos(a) * ln * .32, math.sin(a) * ln * .32
        L.stroke(0, 0, a, ln * .4, 6, 0, c * .6, c * .8, .3, 2)
        L.leaf(x + math.cos(a) * ln * .34, y + math.sin(a) * ln * .34, a, ln * .72, ln * .3, c, .35 + .6 * k)
    return L.out()


def leaf_atlas():
    S = 512
    birch = [col(.22, .27, .08), col(.56, .55, .2), col(.68, .52, .15)]
    bush = [col(.08, .125, .05), col(.30, .385, .14), col(.45, .42, .16)]
    alder = [col(.11, .15, .06), col(.37, .42, .17), col(.5, .4, .15)]
    cs = [c_spruce(301), c_spruce(302, c1=col(.22, .31, .17), gap=1.1), c_spruce(303, gap=1.5, brown=.45), c_bare(304),
          c_leaves(305, cols=birch, n=620, lo=17, hi=27), c_leaves(306, cols=birch, n=430, lo=16, hi=26), c_leaves(307, cols=bush, n=620, lo=24, hi=40, aspect=.5), c_leaves(308, cols=alder, n=520, lo=26, hi=42, aspect=.68),
          c_tuft(309), c_tuft(310, n=20, lo=.5, hi=.98, w=11, spread=.5), c_tuft(311, n=24, c0=col(.24, .19, .1), c1=col(.6, .52, .31), dry=.7, w=10), c_fern(312),
          c_weed(313), c_tuft(314, n=16, lo=.3, hi=.7, flower=(col(.82, .8, .74), 6)), c_tuft(315, n=13, lo=.6, hi=.99, w=8, spread=.3, c0=col(.26, .21, .13), c1=col(.62, .54, .36), dry=.9), c_tuft(316, n=14, lo=.3, hi=.65, flower=(col(.5, .36, .62), 7))]
    A = np.zeros((S * 4, S * 4, 4), np.float32)
    B = np.zeros_like(A)
    for i, (a, b) in enumerate(cs):
        y, x = divmod(i, 4)
        A[y * S:(y + 1) * S, x * S:(x + 1) * S] = a
        B[y * S:(y + 1) * S, x * S:(x + 1) * S] = b
    return A, B


# ------------------------------------------------------------------ decals and effects
def grid512():
    v, u = np.mgrid[0:512, 0:512].astype(np.float32)
    return (u - 255.5) / 256, (v - 255.5) / 256


def rnoise(seed, sc, oct_=4):
    g = np.random.default_rng(seed)
    out = np.zeros((512, 512), np.float32)
    amp = 1.0
    tot = 0.0
    for o in range(oct_):
        m = max(2, int(sc * 2 ** o))
        a = g.random((m + 3, m + 3)).astype(np.float32)
        out += amp * cv2.resize(a, (512, 512), interpolation=cv2.INTER_CUBIC)
        tot += amp
        amp *= .55
    return out / tot


def splat(seed, drops, reach, c0, c1, core=.42):
    g = np.random.default_rng(seed)
    u, v = grid512()
    r, a = np.hypot(u, v), np.arctan2(v, u)
    ph = g.uniform(0, math.tau, 5)
    edge = core + .1 * np.sin(a * 3 + ph[0]) + .06 * np.sin(a * 7 + ph[1]) + .045 * np.sin(a * 13 + ph[2])
    m = ss(.03, -.03, r - edge)
    for i in range(drops):
        an, d = g.uniform(0, math.tau), g.uniform(core * .8, reach)
        s = g.uniform(.012, .06) * (1.25 - d)
        x, y = math.cos(an) * d, math.sin(an) * d
        uu = (u - x) * math.cos(an) + (v - y) * math.sin(an)
        vv = -(u - x) * math.sin(an) + (v - y) * math.cos(an)
        m = np.maximum(m, ss(1.15, .85, np.hypot(uu / (s * g.uniform(1.0, 2.6)), vv / s)))
    n = rnoise(seed + 9, 6)
    c = mix(c0, c1, np.clip(n * 1.3 - .2, 0, 1))
    rim = ss(.55, .95, gaussian_filter(m, 7)) * .5 + .5
    return np.dstack([c * (.65 + .5 * (1 - rim))[..., None] + c * .35, m])


def decal_atlas():
    u, v = grid512()
    r, a = np.hypot(u, v), np.arctan2(v, u)
    b0, b1 = col(.16, .012, .01), col(.34, .03, .022)
    cs = [splat(401, 34, .95, b0, b1, .34), splat(402, 22, .9, b0, b1, .42), splat(403, 46, .97, b0, b1, .24), splat(404, 16, .8, b0, b1, .5)]
    n = rnoise(410, 5, 6)
    # 4 bullet hole, 5 scorch, 6 oil stain, 7 crack star
    hole = ss(.2, .15, r + (n - .5) * .08)
    chip = ss(.55, .3, r + (n - .5) * .5)
    cs.append(np.dstack([mix(col(.62, .6, .56), col(.04, .04, .04), hole), np.maximum(hole, chip * .75)]))
    sc = ss(.95, .25, r + (n - .5) * .6) * ss(1.0, .86, r)
    cs.append(np.dstack([np.full((512, 512, 3), .035, np.float32) + (n * .03)[..., None], sc * .85]))
    oil = ss(.75, .5, r + (rnoise(411, 3, 5) - .5) * .9)
    cs.append(np.dstack([np.full((512, 512, 3), .045, np.float32), oil * .62]))
    L = np.zeros((1024, 1024), np.float32)
    g = np.random.default_rng(412)
    for i in range(9):
        x, y, an, ln = 512.0, 512.0, i * math.tau / 9 + g.uniform(-.3, .3), g.uniform(260, 500)
        for s in range(14):
            x2, y2 = x + math.cos(an) * ln / 14, y + math.sin(an) * ln / 14
            cv2.line(L, (int(x), int(y)), (int(x2), int(y2)), 1.0, max(1, int(9 * (1 - s / 14))))
            x, y, an = x2, y2, an + g.uniform(-.45, .45)
    L = cv2.resize(L, (512, 512), interpolation=cv2.INTER_AREA)
    cs.append(np.dstack([np.full((512, 512, 3), .05, np.float32), np.clip(L, 0, 1) * .8]))
    # 8 leaf pile, 9 needles, 10 boot print, 11 paw print
    Lf = Leafy(512)
    g = np.random.default_rng(413)
    for i in range(170):
        an, d = g.uniform(0, math.tau), min(.9, abs(g.normal(0, .34))) * 256
        c = [col(.50, .36, .12), col(.42, .24, .1), col(.34, .22, .12), col(.56, .46, .2)][g.integers(0, 4)] * g.uniform(.7, 1.15)
        Lf.leaf(math.cos(an) * d, 256 + math.sin(an) * d, g.uniform(0, math.tau), g.uniform(24, 40), g.uniform(15, 26), c, i / 170)
    cs.append(Lf.out()[0])
    Lf = Leafy(512)
    for i in range(700):
        an, d = g.uniform(0, math.tau), min(.88, abs(g.normal(0, .36))) * 256
        c = mix(col(.2, .13, .075), col(.5, .34, .19), g.random())
        Lf.stroke(math.cos(an) * d, 256 + math.sin(an) * d, g.uniform(0, math.tau), g.uniform(16, 34), 4, .3, c, c * 1.2, .5, 2)
    cs.append(Lf.out()[0])
    sole = np.maximum(ss(1.05, .95, np.hypot(u / .33, (v + .34) / .52)), ss(1.05, .95, np.hypot(u / .27, (v - .6) / .3)))
    tread = .62 + .38 * (np.sin(v * 62) > -.2)
    cs.append(np.dstack([np.ones((512, 512, 3), np.float32), sole * tread]))
    paw = ss(1.06, .94, np.hypot(u / .36, (v - .3) / .32))
    for x, y in ((-.5, -.1), (-.2, -.5), (.2, -.5), (.5, -.1)):
        paw = np.maximum(paw, ss(1.08, .92, np.hypot((u - x) / .17, (v - y) / .23)))
    cs.append(np.dstack([np.ones((512, 512, 3), np.float32), paw]))
    # 12 puddle mask, 13 tyre track, 14 paper, 15 soft shadow
    pd = ss(.72, .6, r + (rnoise(414, 3, 4) - .5) * .85)
    cs.append(np.dstack([np.full((512, 512, 3), .5, np.float32), pd]))
    tr = ss(.8, .7, np.abs(u)) * (.45 + .55 * (np.sin((np.abs(u) * 3.2 + v * 9.0) * 5.0) > 0)) * ss(.2, .55, rnoise(415, 8, 4))
    cs.append(np.dstack([np.full((512, 512, 3), .3, np.float32), tr * .8]))
    pp = (np.abs(u) < .55) & (np.abs(v) < .75)
    ln_ = (np.abs(np.sin(v * 40)) > .72) & (np.abs(u) < .42) & (np.abs(v) < .6)
    cs.append(np.dstack([np.where(ln_[..., None], col(.35, .34, .32), col(.72, .69, .6)) * (.8 + .3 * n)[..., None], pp.astype(np.float32)]))
    cs.append(np.dstack([np.zeros((512, 512, 3), np.float32), ss(1.0, .0, r) ** 1.4]))
    A = np.zeros((2048, 2048, 4), np.float32)
    for i, c in enumerate(cs):
        y, x = divmod(i, 4)
        A[y * 512:(y + 1) * 512, x * 512:(x + 1) * 512] = c
    return A


def fx_atlas():
    S = 256
    v, u = np.mgrid[0:S, 0:S].astype(np.float32)
    u, v = (u - S / 2 + .5) / (S / 2), (v - S / 2 + .5) / (S / 2)
    r, an = np.hypot(u, v), np.arctan2(v, u)

    def nz(seed, sc, o=4):
        return cv2.resize(rnoise(seed, sc, o), (S, S), interpolation=cv2.INTER_AREA)
    cs = []
    for k in range(4):              # 0-3 smoke puffs (lit from above)
        n = nz(500 + k, 3, 5)
        d = r + (n - .5) * .95
        al = ss(.95, .15, d)
        sh = np.clip(.62 - v * .28 + (n - .5) * .75, .25, 1.0)
        cs.append(np.dstack([sh, sh, sh, al * ss(1.0, .86, r)]))
    g = np.random.default_rng(510)
    for k in range(4):              # 4-7 muzzle flashes, pointing to +x from the left rim
        uu = (u + 1) * .5
        wob = nz(511 + k, 4, 4)
        w = .34 * np.sin(np.pi * np.clip(uu, 0, 1) ** .55) * (1 - uu) ** .25 * (.65 + .7 * wob)
        m = ss(1.0, .25, np.abs(v) / np.maximum(w, .004)) * ss(1.0, .8, uu)
        for s in range(5):
            a = g.uniform(-.75, .75)
            ln = g.uniform(.35, .85)
            x, y = uu * math.cos(a) + v * math.sin(a), -uu * math.sin(a) + v * math.cos(a)
            m = np.maximum(m, ss(1, 0, np.abs(y) / (.055 * np.clip(1 - x / ln, 0, 1) + .002)) * (x > 0) * (x < ln))
        hot = np.clip(m * 1.4 - .25, 0, 1)
        cs.append(np.dstack([np.ones((S, S)), .42 + .55 * hot, .12 + .75 * hot ** 2, m]))
    glow = np.clip(1 - r, 0, 1) ** 2.2
    cs.append(np.dstack([np.ones((S, S, 3)), glow]))                                  # 8 glow
    cs.append(np.dstack([np.ones((S, S, 3)), ss(1.0, .7, r)]))                        # 9 dot
    cs.append(np.dstack([np.ones((S, S, 3)), np.clip(1 - np.abs(v) * 1.02, 0, 1) ** 1.6 * ss(1, .5, np.abs(u))]))   # 10 streak
    star = np.maximum(np.clip(1 - np.abs(v) * 16 - np.abs(u) ** 1.2, 0, 1), np.clip(1 - np.abs(u) * 16 - np.abs(v) ** 1.2, 0, 1))
    cs.append(np.dstack([np.ones((S, S, 3)), np.clip(star + glow ** 2, 0, 1)]))       # 11 glint
    rg = ss(.16, 0, np.abs(r - .8))
    cs.append(np.dstack([np.ones((S, S, 3)), rg]))                                    # 12 ring
    for k in range(2):              # 13, 14 flames
        n = nz(530 + k, 4, 4)
        yy_ = (1 - v) * .5
        w = .62 * (1 - yy_) ** .7 * ss(0, .12, yy_) + .02
        m = ss(1.0, .2, np.abs(u + (n - .5) * .7 * yy_) / w) * ss(1.0, .6, yy_ + (n - .5) * .5)
        hot = np.clip(m * 1.3 - yy_ * .7, 0, 1)
        cs.append(np.dstack([np.ones((S, S)), .25 + .68 * hot, .04 + .55 * hot ** 2, m]))
    lf = ss(1.05, .9, np.hypot(u / .75, v / .38))                                      # 15 leaf
    cs.append(np.dstack([np.ones((S, S, 3)) * (.8 + .2 * (v > 0))[..., None], lf]))
    A = np.zeros((S * 4, S * 4, 4), np.float32)
    for i, c in enumerate(cs):
        y, x = divmod(i, 4)
        A[y * S:(y + 1) * S, x * S:(x + 1) * S] = c
    return A


# ------------------------------------------------------------------ output
def save(name, a):
    os.makedirs(OUT, exist_ok=True)
    b = np.clip(a * 255.0 + .5, 0, 255).astype(np.uint8)
    b = b[..., [2, 1, 0, 3]] if b.shape[2] == 4 else b[..., ::-1]
    cv2.imwrite(os.path.join(OUT, name), b, [cv2.IMWRITE_PNG_COMPRESSION, 6])
    print("%-12s %dx%d  %.1f MB" % (name, b.shape[1], b.shape[0], os.path.getsize(os.path.join(OUT, name)) / 1e6))


IMPORT_2D = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=%d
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
    import time
    cache = os.path.join(os.environ.get("TEMP", "."), "gp_texcache")
    os.makedirs(cache, exist_ok=True)
    if not want or any(w in LAYERS for w in want) or "mat" in want:
        A = np.zeros((N * ROWS, N * COLS, 4), np.float32)
        B = np.zeros_like(A)
        for i, nm in enumerate(LAYERS):
            f = os.path.join(cache, nm + ".npz")
            if not want or nm in want or not os.path.exists(f):
                t0 = time.time()
                a, b = globals()["t_" + nm]()
                np.savez(f, a=a.astype(np.float16), b=b.astype(np.float16))
                print("  %-10s %.1f s  mean %s" % (nm, time.time() - t0, np.round(a[..., :3].mean((0, 1)), 3)), flush=True)
            z = np.load(f)
            y, x = divmod(i, COLS)
            A[y * N:(y + 1) * N, x * N:(x + 1) * N] = z["a"]
            B[y * N:(y + 1) * N, x * N:(x + 1) * N] = z["b"]
        save("mat_a.png", A)
        save("mat_n.png", B)
        imp("mat_a.png", IMPORT_ARR % (COLS, ROWS))
        imp("mat_n.png", IMPORT_ARR % (COLS, ROWS))
    if not want or "leaf" in want:
        a, b = leaf_atlas()
        save("leaf_a.png", a)
        save("leaf_n.png", b)
        imp("leaf_a.png", IMPORT_2D % 2)
        imp("leaf_n.png", IMPORT_2D % 2)
    if not want or "decal" in want:
        save("decal.png", decal_atlas())
        imp("decal.png", IMPORT_2D % 2)
    if not want or "fx" in want:
        save("fx.png", fx_atlas())
        imp("fx.png", IMPORT_2D % 2)
    if not want or "noise" in want:
        # the shaders' noise: bell-shaped around .5, soft, tiles
        z = (noise(901, 3, 220, 2.3) - .5) * 2.0
        from scipy.special import erfinv
        z = np.clip(.5 + .165 * math.sqrt(2.0) * erfinv(np.clip(z, -.998, .998)), 0, 1)
        b = np.clip(cv2.resize(z.astype(np.float32), (512, 512), interpolation=cv2.INTER_AREA) * 255 + .5, 0, 255).astype(np.uint8)
        cv2.imwrite(os.path.join(OUT, "noise.png"), b)
        imp("noise.png", (IMPORT_2D % 0))


if __name__ == "__main__":
    main()
