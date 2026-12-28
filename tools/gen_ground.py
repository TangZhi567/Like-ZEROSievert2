"""Pictures for what lies underfoot, painted by code. Run: python -I tools/gen_ground.py [mat] [grass] [layer names]

Writes into assets/tex/:
  ground_a.png   material array of the ground shader, albedo rgb + height a   (3 x 3 slices of 1024 px, TILE m each)
  ground_n.png   same slices: normal xy, roughness, occlusion
  grass_a.png    atlas of tufts (4 x 4 cells of 256 px): what grows between the bushes; alpha = cut-out

Seen from the camera 1 m of ground is about 68 px, so a texel is a third of a pixel: single stones and blades are only
felt. What makes the ground readable is kept in few tones; the large forms (ruts, paths, drifts) come out of the maps
of Land3D, not from here. The tool box is the one of gen_textures.py.
"""
import os, sys, math, time
import numpy as np, cv2
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_textures as T
from gen_textures import N, xx, yy, noise, blur, ss, warp, cells, rnd_of, mix, col, ramp, Canvas, Leafy, blade, leaf_shape, finish, crackle, save, imp, OUT

LAYERS = ["turf", "floor", "earth", "mud", "gravel", "moss", "snow", "concrete", "asphalt"]
COLS, ROWS = 3, 3
TILE = 5.0                       # m; GROUND_TILE in ground.gdshader


def tone(a, k):
    """Multiplies a colour picture with a grey one."""
    return a * k[..., None]


def soft(a, s):
    return blur(a, s) if s > 0 else a


# ------------------------------------------------------------------ growing things
def t_turf():
    """Short grass from above: soft cushions, the blades in them combed by wind and rain, hardly any contrast."""
    g = np.random.default_rng(1101)
    big, mid, fin = noise(1111, 2, 9, 2.4), noise(1112, 9, 40, 2.0), noise(1113, 60, 360, 1.2)
    d1, d2, idx = cells(1114, 900)
    cush = np.clip(1.0 - d1 / 24.0, 0, 1) ** .8 * (.55 + .45 * rnd_of(idx, 1115))
    cush = blur(cush, 3.0)
    h = .25 + .34 * cush + .16 * mid + .05 * fin
    c = ramp(.16 + .42 * mid + .34 * cush + .08 * fin, col(.165, .168, .098), col(.235, .243, .138), col(.305, .31, .18))
    flow = (noise(1116, 1, 5, 2.8) - .5) * 5.0 + .6
    cv = Canvas(c, h)
    for i in range(15000):
        k = i / 15000
        x, y = g.random() * N, g.random() * N
        ix, iy = int(x), int(y)
        a = flow[iy, ix] + g.normal(0, .55)
        t = .30 + .42 * mid[iy, ix] + .2 * k + g.uniform(-.12, .12)
        cc = ramp(np.array([[t]]), col(.185, .19, .108), col(.262, .27, .152), col(.35, .35, .205))[0, 0]
        if g.random() < .05:
            cc = mix(cc, col(.40, .35, .225), g.uniform(.3, .8))
        for j, q in enumerate(blade(x, y, a, g.uniform(13, 30), g.uniform(2.4, 4.4), g.uniform(-.7, .7), 2)):
            cv.poly(q, cc * (.9 + .1 * j), float(h[iy, ix]) + .08 + .06 * j)
    a, h = cv.out()
    a = tone(a, .93 + .14 * big)
    return finish(a, soft(h, .8), .92, 5.0, 7.0, .55, .22)


def t_floor():
    """Under the trees: a brown carpet of needles, dark and even, with a few twigs, cones and bits of bark."""
    g = np.random.default_rng(1201)
    big, mid, fin = noise(1211, 2, 10, 2.4), noise(1212, 10, 60, 2.0), noise(1213, 70, 420, 1.1)
    h = .3 + .22 * mid + .10 * fin
    c = ramp(.45 * mid + .35 * fin + .2 * big, col(.15, .104, .076), col(.212, .146, .102), col(.275, .19, .13))
    cv = Canvas(c, h)
    for i in range(16000):
        k = i / 16000
        x, y = g.random() * N, g.random() * N
        cc = mix(col(.16, .108, .075), col(.335, .228, .145), np.clip(g.beta(2, 3) * .8 + .25 * mid[int(y), int(x)], 0, 1))
        for q in blade(x, y, g.random() * math.tau, g.uniform(9, 20), g.uniform(1.6, 2.6), g.uniform(-.4, .4), 1):
            cv.poly(q, cc, .42 + .1 * k)
    for i in range(34):                     # twigs
        x, y, a, ln = g.random() * N, g.random() * N, g.random() * math.tau, g.uniform(34, 110)
        cc = mix(col(.155, .118, .092), col(.29, .232, .178), g.random())
        for q in blade(x, y, a, ln, g.uniform(3.5, 6), g.uniform(-.5, .5), 4):
            cv.poly(q, cc, .72)
    for i in range(26):                     # cones
        up, dn = leaf_shape(g.random() * N, g.random() * N, g.random() * math.tau, g.uniform(15, 23), g.uniform(8, 11))
        cv.poly(up + dn[::-1], col(.15, .10, .07), .72)
        cv.poly(up, col(.25, .175, .12), .8)
    a, h = cv.out()
    return finish(a, h, .95, 5.0, 5.0, .6, .25)


def t_moss():
    g = np.random.default_rng(1301)
    mid, fin = noise(1311, 5, 30, 2.1), noise(1312, 60, 420, 1.0)
    d1, d2, idx = cells(1313, 420)
    cush = blur(np.clip(1 - d1 / 34.0, 0, 1) ** .7, 4.0)
    h = .22 + .5 * cush + .14 * mid + .1 * fin
    a = ramp(.4 * cush + .3 * mid + .3 * fin, col(.115, .135, .065), col(.178, .205, .092), col(.262, .285, .135))
    return finish(a, h, .95, 6.0, 8.0, .6, .25)


# ------------------------------------------------------------------ earth
def stones(a, h, seed, n, r, keep, tones, up=.34):
    """Little stones half sunk into what is there: n candidates per tile, r px, keep: share of them."""
    d1, d2, i = cells(seed, n)
    wob = (noise(seed + 5, 20, 90, 1.6) - .5) * r * .5
    rad = r * (.45 + .8 * rnd_of(i, seed + 2) ** 1.6)
    on = rnd_of(i, seed + 1) < keep
    q = (d1 + wob) / rad
    k = ss(1.0, .78, q) * on
    dome = np.sqrt(np.clip(1.0 - q * q, 0, 1)) * on
    pc = ramp(rnd_of(i, seed + 3), *tones)
    ring = ss(1.5, 1.0, q) * on * (1 - k)              # dirt gathered at its foot
    a = tone(a, 1.0 - .22 * ring)
    return mix(a, tone(pc, .74 + .34 * dome), k), np.maximum(h, (h * (1 - k) + (h * .5 + .22 + dome * up) * k))


STONE = (col(.30, .275, .245), col(.43, .40, .36), col(.55, .525, .475))


def t_earth():
    """The road: trodden, dry, light grey-brown. Fine grain, a few crumbs and stones."""
    big, mid, fin = noise(1401, 1.5, 8, 2.5), noise(1402, 9, 60, 2.1), noise(1403, 90, 460, 1.0)
    clod = noise(1404, 26, 110, 1.7)
    h = .42 + .16 * mid + .10 * clod + .05 * fin
    c = ramp(.30 * big + .32 * mid + .2 * clod + .18 * fin, col(.345, .283, .222), col(.435, .365, .292), col(.515, .445, .365))
    pit = ss(.80, .93, noise(1405, 30, 120, 1.6))
    h = h - .05 * pit
    c = tone(c, 1 - .07 * pit)
    c, h = stones(c, h, 1411, 2400, 6.5, .12, STONE, .2)
    c, h = stones(c, h, 1421, 330, 12.0, .16, STONE, .26)
    return finish(c, h, .93, 4.5, 6.0, .5, .2)


def t_mud():
    """Where wheels and boots press: damp, dark red-brown, smooth, dried into plates here and there."""
    big, mid, fin = noise(1501, 1.5, 8, 2.5), noise(1502, 8, 50, 2.3), noise(1503, 90, 420, 1.0)
    h = .40 + .24 * mid + .04 * fin
    c = ramp(.4 * big + .42 * mid + .18 * fin, col(.168, .118, .088), col(.228, .163, .122), col(.298, .222, .168))
    d1, d2, i = cells(1504, 520)
    w = warp(d2 - d1, (noise(1505, 8, 70, 2.0) - .5) * 26, (noise(1506, 8, 70, 2.0) - .5) * 26)
    dry = ss(.56, .74, noise(1507, 2, 11, 2.3))
    crack = ss(4.2, .8, w) * dry
    plate = (rnd_of(i, 1508) - .5) * dry
    c = tone(mix(c, c * 1.3 + .02, dry * .5), 1 + .10 * plate)
    c = tone(c, 1 - .5 * crack)
    h = h - .22 * crack + .05 * plate
    return finish(c, h, .78 + .14 * dry, 6.0, 7.0, .6, .2)


def t_gravel():
    """Stones that wheels have thrown to the side of the road, in earth."""
    mid, fin = noise(1601, 9, 60, 2.1), noise(1602, 90, 460, 1.0)
    h = .22 + .14 * mid + .06 * fin
    c = ramp(.5 * mid + .5 * fin, col(.27, .222, .176), col(.345, .288, .232), col(.42, .36, .292))
    c, h = stones(c, h, 1611, 4200, 7.5, .5, STONE, .3)
    c, h = stones(c, h, 1621, 1500, 13.0, .42, STONE, .42)
    c, h = stones(c, h, 1631, 260, 21.0, .2, STONE, .5)
    return finish(c, h, .9, 6.0, 5.0, .8, .25)


# ------------------------------------------------------------------ snow and stone
def t_snow():
    """Wind-packed snow: long shallow ripples across the wind, fine grain. Clean: what spoils it comes from the maps."""
    u = xx + yy * .36                                      # the wind (wind_at): ripples run across it
    v = yy - xx * .36
    wob = (noise(1701, 1.5, 9, 2.6) - .5)
    big, mid, fin = noise(1702, 1.2, 6, 2.8), noise(1703, 7, 40, 2.4), noise(1704, 120, 512, .6)
    rip = noise(1705, 3, 30, 2.7, ax=1.0, ay=3.4)
    rip = warp(rip, wob * 22, wob * 16)
    grain = noise(1706, 60, 300, 1.2)
    h = .5 + .28 * (big - .5) + .15 * (rip - .5) + .05 * (mid - .5) + .07 * (grain - .5) + .05 * (fin - .5)
    k = .42 + .34 * (big - .5) + .24 * (rip - .5) + .18 * (mid - .5)
    a = ramp(k, col(.74, .782, .835), col(.825, .855, .89), col(.885, .905, .93))
    a = tone(a, .925 + .07 * grain + .08 * fin)
    return finish(a, h, .62 + .12 * mid, 4.0, 9.0, .25, .10)


def slab_joints(m, wob):
    """Distance in px to the joints of slabs of N / m px."""
    s = N / m
    return np.minimum(np.minimum(xx % s, s - xx % s), np.minimum(yy % s, s - yy % s)) + wob


def t_concrete():
    """Cast slabs of 2.5 m: sandy grain, old water stains, cracks, grass and dirt in the joints."""
    n1, n2, n3 = noise(1801, 1.5, 10, 2.5), noise(1802, 12, 90, 2.0), noise(1803, 130, 512, .7)
    a = ramp(n1 * .42 + n2 * .28 + n3 * .30, col(.335, .325, .302), col(.425, .415, .388), col(.505, .495, .468))
    h = .62 + (n2 - .5) * .06 + (n3 - .5) * .07
    j = slab_joints(2, (noise(1804, 8, 60, 2.0) - .5) * 7)
    jk = ss(7.0, 2.6, j)
    t4 = np.random.default_rng(1805).uniform(-.045, .045, (2, 2))[(yy // (N / 2)).astype(int), (xx // (N / 2)).astype(int)]
    a = tone(a, 1 + t4)
    cr = np.maximum(crackle(1806, 22, 4.4, 30, .42), crackle(1807, 90, 2.4, 18, .22))
    chip = ss(.22, .62, blur(jk, 9) * noise(1808, 14, 70, 1.8) * 2.0)      # broken edges
    h = h - jk * .34 - cr * .26 - chip * .12
    a = tone(a, (1 - .52 * jk) * (1 - .46 * cr) * (1 - .2 * chip))
    st = ss(.58, .9, noise(1809, 1.5, 40, 2.8))
    a = mix(a, a * col(.74, .69, .61), st * .62)
    run = ss(.62, .92, noise(1810, 2, 30, 2.5))
    a = mix(a, a * col(1.1, 1.09, 1.07), run * .5)
    mo = ss(.2, .9, blur(np.maximum(jk, cr), 6) * 2.2) * ss(.48, .7, noise(1811, 2, 90, 2.4))
    a = mix(a, ramp(n3, col(.15, .165, .085), col(.25, .27, .14)), mo * .7)
    return finish(a, h, .86 - .06 * n3, 5.0, 4.0, .9, .22)


def t_asphalt():
    """Old tar: fine stone in black, polished by tyres, cracked, mended with strips of fresh tar."""
    n1, n2, n3 = noise(1901, 1.5, 9, 2.5), noise(1902, 14, 120, 1.9), noise(1903, 150, 512, .5)
    a = ramp(n1 * .30 + n2 * .22 + n3 * .48, col(.142, .143, .148), col(.200, .200, .204), col(.272, .270, .268))
    h = .55 + (n3 - .5) * .12 + (n2 - .5) * .05
    cr = np.maximum(crackle(1904, 20, 5.0, 36, .5), crackle(1905, 170, 2.8, 16, .26))
    tar = ss(9, 5, (lambda d: (d[1] - d[0]) + (noise(1906, 8, 60, 1.8) - .5) * 20)(cells(1907, 8))) * ss(.48, .6, noise(1908, 1.2, 6, 2.0))
    h = h - cr * .34 + tar * .03
    a = tone(a, 1 - .62 * cr)
    a = mix(a, col(.092, .092, .098), tar * .8)
    dust = ss(.5, .86, n1 * .62 + n2 * .38)
    a = mix(a, tone(np.broadcast_to(col(.305, .278, .24), a.shape), .88 + .24 * n3), dust * .34)
    return finish(a, h, .9 - tar * .3, 4.5, 3.0, .7, .2)


# ------------------------------------------------------------------ tufts (side view, drawn at 512, kept at 256)
G0, G1, G2 = col(.130, .137, .077), col(.232, .242, .132), col(.335, .342, .195)      # foot, blade, tip
S0, S1, S2 = col(.19, .155, .098), col(.40, .338, .215), col(.53, .455, .30)          # dead straw


def tuft(seed, n, lo, hi, w, spread, base, bend, dry=.06, c=(G0, G1, G2), L=None, curl=.25):
    """Blades that rise from a strip `base` wide, lean outwards and bow over at the tip."""
    g = np.random.default_rng(seed)
    L = L or Leafy(512)
    for i in range(n):
        k = i / max(n - 1, 1)                          # the front ones last: lighter and shorter
        x = np.clip(g.normal(0, .5), -1, 1) * base * 512
        lean = x / (base * 512 + 1) * spread * .6 + g.normal(0, spread * .45)
        ln = 512 * g.uniform(lo, hi) * (1 - .22 * k) * (1 - .25 * min(abs(lean), 1))
        tip = mix(c[1], c[2], np.clip(.25 + .6 * k + g.uniform(-.25, .25), 0, 1))
        if g.random() < dry:
            tip = mix(tip, S2, .75)
        b = -(lean * bend + g.normal(0, curl))         # (angles grow to the left)
        a0 = math.pi / 2 - lean * .55
        q = blade(x, -4, a0, ln, w * g.uniform(.75, 1.25), b, 8)
        for j, z in enumerate(q):
            t = (j + .5) / 8
            L.poly(z, mix(c[0], tip, ss(.0, .75, t)), .3 + .5 * k)
    return L


def flowers(seed, petal, n=7, hi=.95):
    g = np.random.default_rng(seed)
    L = tuft(seed + 1, 13, .25, .55, 11, .8, .2, 1.0)
    for i in range(n):
        x0 = g.uniform(-.16, .16) * 512
        lean = x0 / 512 * 1.6 + g.normal(0, .12)
        ln = 512 * g.uniform(.5, hi)
        L.stroke(x0, 0, math.pi / 2 - lean * .5, ln, 6, -lean * .6, G0, G1, .6, 5)
        tx, ty = x0 + math.sin(lean * .8) * ln, math.cos(lean * .8) * ln
        for q in range(9):                             # an umbel: small dots, no big petals
            a, r = g.random() * math.tau, 26 * math.sqrt(g.random())
            L.leaf(tx + math.cos(a) * r * 1.25, ty + math.sin(a) * r * .55, g.random() * 3, 17, 14, petal * g.uniform(.78, 1.05), .9)
    return L


def stalks(seed, n=7, c=(S0, S1, S2), hi=.98):
    g = np.random.default_rng(seed)
    L = tuft(seed + 1, 12, .18, .5, 10, .9, .16, 1.1, dry=.5)
    for i in range(n):
        x0 = g.uniform(-.10, .10) * 512
        lean = x0 / 512 * 2.2 + g.normal(0, .14)
        ln = 512 * g.uniform(.62, hi)
        L.stroke(x0, 0, math.pi / 2 - lean * .4, ln, 6.5, -lean * .8 - g.normal(0, .12), c[0], c[1], .6, 6)
        a = math.pi / 2 - lean * .8
        tx, ty = x0 + math.cos(math.pi / 2 - lean * .62) * ln * .98, math.sin(math.pi / 2 - lean * .62) * ln * .98
        for q in range(9):                             # the ear
            t = q / 9
            px, py = tx - math.cos(a) * 80 * t, ty - math.sin(a) * 80 * t
            L.leaf(px, py, a + (1 if q % 2 else -1) * .5, 30 * (.6 + .5 * t), 9, mix(c[2], c[1], g.random() * .6), .8)
    return L


def spray(seed, n=9, w=6.0):
    """What looks out of the snow: a few thin dead stalks that lean every way, with the rest of their ears."""
    g = np.random.default_rng(seed)
    L = Leafy(512)
    c0, c1, c2 = S0 * 1.25, S1 * 1.12, S2 * 1.08
    for i in range(n):
        lean = (i / (n - 1) - .5) * 1.5 + g.normal(0, .14)
        x0 = g.normal(0, .035) * 512
        ln = 512 * g.uniform(.45, .98) * (1 - .25 * abs(lean))
        b = -lean * g.uniform(.2, .9)
        q = blade(x0, -4, math.pi / 2 - lean * .62, ln, w * g.uniform(.8, 1.3), b, 8)
        for j, z in enumerate(q):
            L.poly(z, mix(c0, mix(c1, c2, g.random() * .6), ss(0, .5, j / 8)), .5)
        if g.random() < .6:
            z = q[-1]
            tx, ty = float(np.mean([v[0] for v in z])), float(np.mean([v[1] for v in z]))
            a = math.pi / 2 - lean * .62 + b
            for k in range(5):
                L.leaf(tx - math.cos(a) * 13 * k, ty - math.sin(a) * 13 * k, a + (.45 if k % 2 else -.45), 24, 8, mix(c2, c1, g.random() * .5), .8)
    return L


def fern(seed):
    g = np.random.default_rng(seed)
    L = Leafy(512)
    c0, c1 = col(.095, .118, .052), col(.262, .30, .135)
    for i, lean in enumerate([-1.25, 1.2, -.85, .9, -.45, .5, .05]):
        lean += g.normal(0, .07)
        ln = 512 * g.uniform(.62, .86) * (1.0 if abs(lean) < 1 else .9)
        a, x, y = math.pi / 2 - lean * .45, g.normal(0, 8), 0
        m = 15
        for j in range(m):
            t = (j + 1) / m
            a -= lean * .85 / m
            x += math.cos(a) * ln / m
            y += math.sin(a) * ln / m
            pl = 74 * math.sin(math.pi * min(1, t * .8 + .2)) ** .8 * (1 - .35 * t) + 6
            cc = mix(c0, c1, np.clip(.2 + .6 * t + .1 * i / 6 + g.uniform(-.1, .1), 0, 1))
            for s in (-1, 1):
                L.leaf(x + math.cos(a + s * 1.2) * pl * .5, max(y + math.sin(a + s * 1.2) * pl * .5, 4), a + s * 1.15, pl, 15, cc * (1.0 if s * lean > 0 else .82), .4 + .1 * i / 6)
    return L


def herb(seed):
    """Low plants with small round leaves."""
    g = np.random.default_rng(seed)
    L = Leafy(512)
    for i in range(64):
        k = i / 63
        a = math.pi / 2 + g.uniform(-1.35, 1.35)
        r = 512 * g.uniform(.1, .46) * (1 - .2 * k)
        x, y = math.cos(a) * r * 1.05, 10 + math.sin(a) * r * .8
        c = mix(col(.115, .135, .068), col(.272, .298, .158), np.clip(.1 + .6 * k + .3 * y / 250 + g.uniform(-.15, .15), 0, 1))
        if i % 3 == 0:
            L.stroke(x * .25, 0, a, r, 5, 0, G0, G1, .3, 3)
        L.leaf(x, y, g.uniform(0, 3.1), g.uniform(34, 58), g.uniform(26, 40), c, .4 + .4 * k)
    return L


def reed(seed):
    g = np.random.default_rng(seed)
    L = tuft(seed + 1, 12, .6, .98, 15, .34, .14, 1.1, dry=.25, curl=.16)
    for i in range(3):
        x0 = g.uniform(-.1, .1) * 512
        ln = 512 * g.uniform(.7, .9)
        L.stroke(x0, 0, math.pi / 2 + g.normal(0, .05), ln, 6, 0, G1, S1, .7, 3)
        L.leaf(x0, ln, math.pi / 2, 84, 24, col(.20, .128, .082), .9)
    return L


def grass():
    cs = [tuft(501, 30, .40, .95, 13, 1.0, .30, 1.2), tuft(502, 26, .35, .9, 14, 1.15, .32, 1.3), tuft(503, 30, .45, 1.0, 12, .85, .28, 1.1), tuft(504, 22, .35, .85, 14, 1.2, .30, 1.4, dry=.2),
          tuft(505, 22, .55, .98, 12, .75, .18, 1.5), tuft(506, 20, .5, .96, 12, .85, .20, 1.6, dry=.12), tuft(507, 24, .5, 1.0, 11, .65, .17, 1.4), tuft(508, 17, .65, 1.0, 11, .5, .12, 1.8, dry=.15),
          stalks(509), fern(510), herb(511), flowers(512, col(.70, .68, .58)),
          flowers(513, col(.60, .50, .235), 6, .85), reed(514), tuft(515, 17, .45, 1.0, 8, 1.1, .12, 1.7, dry=0, c=(S0 * 1.15, S1 * 1.1, S2 * 1.05)), spray(516)]
    A = np.zeros((1024, 1024, 4), np.float32)
    for i, L in enumerate(cs):
        a, _ = L.out()
        y, x = divmod(i, 4)
        a[:2] = 0                    # nothing may leak into the cell above
        a[:, :2, 3] = 0
        a[:, -2:, 3] = 0
        A[y * 256:(y + 1) * 256, x * 256:(x + 1) * 256] = cv2.resize(a, (256, 256), interpolation=cv2.INTER_AREA)
    save("grass_a.png", A)
    imp("grass_a.png", T.IMPORT_2D % 2)


# ------------------------------------------------------------------ out
def mats(want):
    cache = os.path.join(os.environ.get("TEMP", "."), "gp_groundcache")
    os.makedirs(cache, exist_ok=True)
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
    save("ground_a.png", A)
    save("ground_n.png", B)
    imp("ground_a.png", T.IMPORT_ARR % (COLS, ROWS))
    imp("ground_n.png", T.IMPORT_ARR % (COLS, ROWS))


if __name__ == "__main__":
    want = sys.argv[1:]
    if not want or "mat" in want or any(w in LAYERS for w in want):
        mats([w for w in want if w in LAYERS])
    if not want or "grass" in want:
        grass()
