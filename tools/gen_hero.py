"""The player's own model, sculpted and painted by code (no downloaded material).

  python -I tools/gen_hero.py            everything (a few minutes; sewn cloth is cached in %TEMP%/gp_hero_cache)

  hero_lib.py     the kit: cloth that is really sewn and hangs, noise, the skeleton of People3D
  gen_hero.py     the figure: every piece is a sheet (grid of points) with a material and bones
  hero_paint.py   lays the sheets out in one picture, bakes folds and occlusion, paints the materials
  hero_res.gd     packs the result into assets/hero/hero.res (needs Godot, see GODOT)
Out: assets/tex/hero_a.png (colour, glow), assets/tex/hero_n.png (normal, roughness, occlusion), assets/hero/hero.res
(the sheets by layers: body, rig, pack0..2, vests, haz; scripts/view3d/hero3d.gd puts them together).
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from hero_lib import *

# ------------------------------------------------------------------ bones of his own (Hero3D moves them)
SKIRT_C, SKIRT_R = 6, 3          # columns per half of the coat, free rows
MANTLE_C, MANTLE_R = 12, 2
B_SKIRT = 17
B_MANTLE = B_SKIRT + 2 * SKIRT_C * SKIRT_R
B_SCARF = B_MANTLE + MANTLE_C * MANTLE_R
SCARF_N = 6                      # links of each of the two long trailing ends
B_HANG = B_SCARF + 2 * SCARF_N   # things that dangle: lantern, mug, ...
NODES = {}                       # bone -> where it sits (m)

C0 = REST[CHEST]


def pose_ready():
    """Feet as he stands, hands on a rifle: cloth is sewn for this."""
    p = Pose()
    for b, h, pole in ((ARM_R, (-0.084, -0.055, 0.235), (-0.55, -0.8, -0.35)), (ARM_L, (0.033, -0.02, 0.544), (0.5, -0.85, -0.15))):
        h = C0 + np.array(h, F)
        h = h - unit(h - p.T[b]) * 0.062
        p.limb(b, h, pole)
    for b, f, s in ((THIGH_L, (0.125, 0.08, 0.10), 1), (THIGH_R, (-0.125, 0.08, -0.10), -1)):
        p.limb(b, f, (0.16 * s, 0, 1), -1.0)
        a = 0.14 * s
        p.R[b + 2] = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]], F)
    return p


POSE = pose_ready()
M = np.concatenate([POSE.mats(), np.repeat(np.eye(4, dtype=F)[None], 240, 0)])


# ------------------------------------------------------------------ sheets
class Patch:
    def __init__(s, name, P, mat, lo, bones, W=None, closed=False, flip=False, dens=1.0, layer="body", **o):
        s.name, s.P, s.mat, s.lo, s.closed, s.flip, s.dens, s.layer, s.o = name, P.astype(F), mat, lo, closed, flip, dens, layer, o
        s.bones = list(bones)
        s.rc = None                # places of the rows and columns of the mesh on the fine sheet
        s.W = np.ones(P.shape[:2] + (1,), F) if W is None else W.astype(F)

    def normals(s):
        n = normals(s.P, s.closed)
        return -n if s.flip else n


MODEL = []
NOW = {"layer": "body", "swap": {}}          # what add() files the sheets under; materials that are exchanged


def add(p):
    p.layer = NOW["layer"]
    p.mat = NOW["swap"].get(p.mat, p.mat)
    MODEL.append(p)
    return p


def hard(name, P, bone, mat, lo=None, closed=False, flip=False, **o):
    """A stiff piece given in the rest pose."""
    Q = P @ POSE.R[bone].T + M[bone, :3, 3] if bone < 17 else P
    return add(Patch(name, Q, mat, lo or P.shape[:2], [bone], None, closed, flip, **o))


def body_solid(arms=0.0, coat=0.0, legs=0.0):
    b = Solid()
    b.ell((0, 0.95, 0), np.array((0.162, 0.13, 0.112)) + coat).ell((0, 1.1, 0), np.array((0.143, 0.17, 0.104)) + coat)
    b.ell((0, 1.29, 0), np.array((0.17, 0.2, 0.122)) + coat)
    b.cap((-0.16, 1.408, -0.004), (0.16, 1.408, -0.004), 0.048 + coat).cap((-0.06, 1.44, -0.008), (0.06, 1.44, -0.008), 0.055 + coat)
    if arms > 0.0:
        for a in (ARM_L, ARM_R):
            b.cap(POSE.T[a], POSE.T[a + 1], 0.054 + arms, 0.054 + arms).cap(POSE.T[a + 1], POSE.T[a + 2], 0.05 + arms, 0.04 + arms)
    if legs > 0.0:
        for t in (THIGH_L, THIGH_R):
            b.cap(POSE.T[t], POSE.T[t + 1], 0.084 + legs, 0.064 + legs).cap(POSE.T[t + 1], POSE.T[t + 2], 0.062 + legs, 0.05 + legs)
    return b


KW = dict(iters=3, dt=1 / 200, damp=0.985)


def sew(tag, c, solid, plan, *key, **kw):
    """Lets cloth settle: plan = steps on each level of fineness. Returns the grid."""
    def go():
        q = c
        rng = np.random.default_rng(11)
        q.X += rng.normal(0, 0.0025, q.X.shape).astype(F) * (q.w > 0)[..., None]
        for i, n in enumerate(plan):
            if i:
                b = q.bend
                q = q.finer()
                q.bend = b
            q.run(solid, n, **{**KW, **kw})
        return q.X
    return cached(tag, go, c.X, c.Lu, c.Lv, c.w, c.bend, c.shear, c.gap, repr(c.tether), np.zeros(1) if c.cut is None else c.cut,
                  repr(plan), repr(kw), repr(solid.caps), repr(solid.ells), *key)[0]


def around(P, u, v):
    """Reads a grid at fractions of its size (v from row 0, u from column 0), smoothly."""
    u, v = np.broadcast_arrays(np.asarray(u, F), np.asarray(v, F))
    c = [np.atleast_1d(v) * (P.shape[0] - 1), np.atleast_1d(u) * (P.shape[1] - 1)]
    return np.stack([map_coordinates(P[..., k], c, order=1, mode="nearest") for k in range(P.shape[2])], -1).astype(F).reshape(u.shape + (P.shape[2],))


# ------------------------------------------------------------------ the coat
def skirt():
    """The tails: a left and a right half. The front is cut away, so its edge runs from the buckle outwards and the legs
    are free (the corners are turned back and buttoned, see turnback); behind there is a vent."""
    ln = 0.60
    n, m = 22, 22
    for si, sd in enumerate((1, -1)):
        v = np.linspace(0, 1, m)
        lift = 0.006 if sd > 0 else 0.0
        X = np.zeros((m, n, 3), F)
        pat = np.zeros((m, n, 2), F)
        for i, q in enumerate(v):
            a0 = -np.pi / 2 - 0.22 + 1.0 * q
            a1 = np.pi / 2 - 0.02
            X[i] = ring(1.0 - q * ln * 0.97, 0.163 + lift + 0.088 * q, 0.124 + lift + 0.098 * q, n, a0=a0, a1=a1, ends=True)
            if i == 0:
                top = np.linalg.norm(np.diff(X[0], axis=0), axis=1).sum() * 1.03
                R0 = 0.95                                    # radius of the arc the waist is cut on: the smaller, the fuller the hem
            r = R0 + ln * q
            th = np.linspace(0.36 * q, top / R0, n)          # the part that is cut away in front
            pat[i] = np.stack([r * np.sin(th), -r * np.cos(th)], -1)
        a = np.linspace(0, 1, n)
        ph = np.sin(a * 2 * np.pi * 2.6 + 0.6 + sd) + 0.5 * np.sin(a * 2 * np.pi * 5.3 + 2.0 * sd)
        X += unit(X * np.array([1, 0, 1], F)) * (ph[None, :, None] * 0.010 * (v[:, None, None] ** 0.5 + 0.2))
        if sd < 0:
            X, pat = X[:, ::-1] * np.array([-1, 1, 1], F), pat[:, ::-1]
        ms = np.ones((m, n))
        ms[0] = 0
        c = Cloth(X, np.ones((m, n - 1)), np.ones((m - 1, n)), mass=ms, bend=0.09, gap=0.012 + lift).cut_from(pat)
        c.tether = [(0, 1.0)]
        P = sew("skirt%d" % si, c, body_solid(legs=0.016), [500, 350, 260])
        # columns run from the front edge backwards on the left half, from the back to the front edge on the right one
        yield si, P


def node_weights(P, cols, base, rows, b0, closed=False, y0=0.0):
    """Sheet that hangs on bone `base` and a net of bones: cols x rows, row r at (r+1)/rows of its height."""
    nv, nu = P.shape[:2]
    v = np.linspace(0, 1, nv)
    v = np.clip((v - y0) / (1 - y0), 0, 1) * rows
    u = np.linspace(0, 1, nu) * (cols if closed else cols - 1)
    W = np.zeros((nv, nu, 1 + cols * rows), F)
    wr = [np.clip(1 - v, 0, 1)] + [np.clip(1 - np.abs(v - r - 1), 0, 1) for r in range(rows)]
    for c in range(cols):
        d = np.abs(u - c)
        if closed:
            d = np.minimum(d, cols - d)
        wc = np.clip(1 - d, 0, 1)
        for r in range(rows):
            W[..., 1 + c * rows + r] = wr[r + 1][:, None] * wc[None, :]
    W[..., 0] = wr[0][:, None]
    return [base] + [b0 + i for i in range(cols * rows)], W


def net(P, cols, rows, b0, closed=False, y0=0.0, inset=0.0):
    """Places the bones of a hanging sheet: the middle of the cloth round them, folds smoothed away."""
    nv, nu = P.shape[:2]
    Q = smooth(P[:, :-1] if closed else P, nv * 0.04, nu * (0.5 if closed else 0.35) / cols, closed)
    if closed:
        Q = close(Q)
    out = np.zeros((cols, rows + 1, 3), F)
    for c in range(cols):
        for r in range(rows + 1):
            u = c / cols if closed else c / (cols - 1)
            out[c, r] = around(Q, u, y0 + (1 - y0) * r / rows)
            NODES[b0 + c * rows + r - 1 if r else 1000 + b0 + c * rows] = out[c, r]         # 1000 + first bone: where the column hangs
    return out


def two_sided(name, P, mat, lining, lo, bones, W, thick, closed=False, flip=False, edges=("v1",), dens=1.0, dens_in=0.6, **o):
    """Cloth with an outside, an inside and the cut edge between them."""
    if W is None:
        W = np.ones(P.shape[:2] + (1,), F)
    N = normals(P, closed) * (-1 if flip else 1)
    N = smooth(N[:, :-1], 1, 1, True) if closed else smooth(N, 1, 1)
    N = unit(close(N) if closed else N)
    A, B = P + N * thick * 0.5, P - N * thick * 0.5
    rc = even(P, lo)
    lo_in, (v0, v1) = o.pop("lo_in", lo), o.pop("part_in", (0.0, 1.0))
    add(Patch(name, A, mat, lo, bones, W, closed, flip, dens, **o)).rc = rc
    i = slice(int(v0 * (len(P) - 1)), int(v1 * (len(P) - 1)) + 1)
    add(Patch(name + "_in", B[i], lining, lo_in, bones, W[i], closed, not flip, dens_in, inner=True, **o)).rc = even(P[i], lo_in)
    for e in edges:
        if e[0] == "v":
            i = -1 if e[1] == "1" else 0
            a, b, w = A[i], B[i], W[i]
            out = unit(P[i] - P[-3 if i else 2])
            n_lo = lo[1]
        else:
            i = -1 if e[1] == "1" else 0
            a, b, w = A[:, i], B[:, i], W[:, i]
            out = unit(P[:, i] - P[:, -3 if i else 2])
            n_lo = lo[0]
        mid = (a + b) * 0.5 + out * thick * 0.6
        S = np.stack([a, mid, b])
        # winding: outside up, the edge looks along `out`
        n = normals(S, closed and e[0] == "v")[1]
        f = (n * out).sum(-1).mean() < 0
        add(Patch(name + "_" + e, S, o.get("hem", mat), (3, n_lo), bones, np.stack([w] * 3), closed and e[0] == "v", f, dens, edge=True, **o)).rc = (np.arange(3.0), rc[1 if e[0] == "v" else 0])


def even(P, lo):
    """Rows and columns of the coarse mesh, spread evenly over the length of the cloth."""
    out = []
    for d, n in ((np.linalg.norm(np.diff(P, axis=0), axis=-1).mean(1), lo[0]), (np.linalg.norm(np.diff(P, axis=1), axis=-1).mean(0), lo[1])):
        q = np.concatenate([[0], np.cumsum(d)])
        out.append(np.interp(np.linspace(0, q[-1], n), q, np.arange(len(q))))
    return out


SHEETS = {}


def coat():
    for si, P in skirt():
        P = torn(P, 20 + si, 0.05, 0.016, 0.16)
        SHEETS["skirt%d" % si] = P
        lo = (17, 27)
        b0 = B_SKIRT + si * SKIRT_C * SKIRT_R
        net(P, SKIRT_C, SKIRT_R, b0)
        bones, W = node_weights(P, SKIRT_C, HIPS, SKIRT_R, b0)
        two_sided("tail%d" % si, P, "coat", "lining", lo, bones, W, 0.007, flip=True, edges=("v1", "u0", "u1"), lo_in=(10, 15))
    # the body of it, gathered by the belt
    prof = np.array([(0.995, 0.161, 0.122), (1.05, 0.166, 0.126), (1.14, 0.176, 0.133), (1.24, 0.190, 0.141), (1.33, 0.192, 0.142), (1.40, 0.175, 0.128), (1.465, 0.13, 0.105)], F)
    m, n = 20, 40
    y = np.linspace(0.995, 1.465, m)
    X = np.stack([ring(q, np.interp(q, prof[:, 0], prof[:, 1]), np.interp(q, prof[:, 0], prof[:, 2]), n) for q in y])
    per = np.linalg.norm(np.roll(X, -1, 1) - X, axis=-1)
    ms = np.ones((m, n))
    ms[0] = ms[-1] = 0
    up = np.linalg.norm(np.diff(X, axis=0), axis=-1)
    k = np.linspace(0, 1, m)[:, None]
    c = Cloth(X, per * (1.11 - 0.07 * k), up * 1.05, True, ms, bend=0.05, gap=0.008)
    T = close(sew("torso", c, body_solid(), [400, 260, 160], g=(0, -3.0, 0)))
    yy = T[..., 1]
    W = np.zeros(T.shape[:2] + (3,), F)
    k = [np.clip((yy - 0.93) / 0.15, 0, 1), np.clip((yy - 1.08) / 0.16, 0, 1)]
    W[..., 2] = k[1]
    W[..., 1] = k[0] * (1 - k[1])
    W[..., 0] = 1 - k[0]
    SHEETS["torso"] = T
    add(Patch("torso", T, "coat", (15, 33), [HIPS, SPINE, CHEST], W, True))


def crumple(X, line, arc, amp, waves, seed, closed=True):
    """Starts a tube off with wrinkles across it; returns it and the rest lengths along it."""
    n = X.shape[1]
    an = np.linspace(0, 2 * np.pi, n, endpoint=False)
    f = (arc / arc[-1])[:, None]
    rng = np.random.default_rng(seed)
    q = np.zeros(X.shape[:2], F)
    for k in range(5):
        w = waves * rng.uniform(0.7, 1.5)
        q += np.sin(2 * np.pi * f * w + rng.uniform(0, 6.3) + rng.uniform(0.5, 1.6) * np.sin(an[None] * rng.integers(1, 3) + rng.uniform(0, 6.3)))
    q *= amp / 2.2 * np.sin(np.pi * np.clip(f * 1.04 - 0.02, 0, 1)) ** 0.35
    o = unit(X - line[:, None])
    X = X + o * q[..., None]
    return X


def sleeves():
    for s, a in ((1, ARM_L), (-1, ARM_R)):
        S, E, H = POSE.T[a], POSE.T[a + 1], POSE.T[a + 2]
        up = unit(E - S)
        lo = unit(H - E)
        root = S + np.array([-0.035 * s, 0.004, 0], F)
        k = 0.05
        line = curve([root, S, S + up * 0.14, E - up * k, E + (lo - up) * k * 0.3, E + lo * k, H - lo * 0.09, H - lo * 0.012], 40)
        tt, sd, nn = frames(line, np.cross(up, lo) + np.array([0, 1e-3, 0], F))
        arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
        f = arc / arc[-1]
        rad = np.interp(f, [0, 0.1, 0.3, 0.5, 0.62, 0.85, 1.0], [0.056, 0.063, 0.066, 0.064, 0.063, 0.058, 0.05])
        n = 24
        an = np.linspace(0, 2 * np.pi, n, endpoint=False)
        X = line[:, None] + (sd[:, None] * np.cos(an)[None, :, None] + nn[:, None] * np.sin(an)[None, :, None]) * rad[:, None, None]
        per = np.linalg.norm(np.roll(X, -1, 1) - X, axis=-1)
        ms = np.ones(X.shape[:2])
        ms[0] = ms[-1] = 0
        X = crumple(X, line, arc, 0.010, 8.0, 3 + s)
        ln = np.repeat((np.diff(arc) * 1.22)[:, None], n, 1)
        c = Cloth(X, per * 1.05, ln, True, ms, bend=0.03, gap=0.005)
        b = Solid().cap(S, E, 0.047, 0.048).cap(E, H, 0.048, 0.036)
        b.ell((0, 1.29, 0), (0.175, 0.2, 0.128))
        P = close(sew("sleeve%d" % (s > 0), c, b, [420, 300, 200], stick=0.3, g=(0, -1.0, 0)))
        # seen along the arm from the shoulder: keep the outside out
        N = normals(P, True)
        ctr = P[:, :-1].mean(1, keepdims=True)
        flip = ((P - ctr) * N).sum(-1).mean() < 0
        # weights along the sleeve: chest, upper arm, forearm
        t = np.interp(np.linspace(0, 1, P.shape[0]), np.linspace(0, 1, 40), arc)
        ua = np.linalg.norm(S - root)
        w0 = 1 - ss(0.0, 0.075, t)
        w2 = ss(ua + 0.285 - 0.06, ua + 0.285 + 0.06, t)
        w1 = np.clip(1 - w0 - w2, 0, 1)
        W = np.repeat(np.stack([w0, w1, w2], -1)[:, None], P.shape[1], 1)
        out = unit(unit(E - S) - unit(H - E))
        add(Patch("sleeve%d" % (s > 0), P, "coat", (28, 17), [CHEST, a, a + 1], W, True, flip, elbow=(E, out, unit(np.cross(np.cross(up, lo), out)))))


def trousers():
    for s, t in ((1, THIGH_L), (-1, THIGH_R)):
        A, K, B = POSE.T[t], POSE.T[t + 1], POSE.T[t + 2]
        d0, d1 = unit(K - A), unit(B - K)
        top = A + np.array([0, 0.02, 0], F)
        end = K + d1 * 0.09
        line = curve([top, A + d0 * 0.2, K - d0 * 0.06, K + (d1 - d0) * 0.01, K + d1 * 0.045, end], 32)
        tt, sd, nn = frames(line, (0, 0, 1))
        arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
        f = arc / arc[-1]
        rad = np.interp(f, [0, 0.2, 0.5, 0.8, 1.0], [0.1, 0.098, 0.088, 0.083, 0.06])
        n = 24
        an = np.linspace(0, 2 * np.pi, n, endpoint=False)
        X = line[:, None] + (sd[:, None] * np.cos(an)[None, :, None] + nn[:, None] * np.sin(an)[None, :, None]) * rad[:, None, None]
        per = np.linalg.norm(np.roll(X, -1, 1) - X, axis=-1)
        ms = np.ones(X.shape[:2])
        ms[0] = ms[-1] = 0
        X = crumple(X, line, arc, 0.012, 6.0, 8 + s)
        c = Cloth(X, per * 1.06, np.repeat((np.diff(arc) * 1.24)[:, None], n, 1), True, ms, bend=0.035, gap=0.008)
        b = Solid().cap(A, K, 0.082, 0.062).cap(K, B, 0.062, 0.05)
        P = close(sew("leg%d" % (s > 0), c, b, [420, 300, 200], stick=0.3, g=(0, -2.5, 0)))
        N = normals(P, True)
        ctr = P[:, :-1].mean(1, keepdims=True)
        flip = ((P - ctr) * N).sum(-1).mean() < 0
        tl = np.interp(np.linspace(0, 1, P.shape[0]), np.linspace(0, 1, 32), arc)
        w1 = ss(0.45 - 0.07, 0.45 + 0.07, tl)
        W = np.repeat(np.stack([1 - w1, w1], -1)[:, None], P.shape[1], 1)
        out = unit(np.array([0.2 * s, 0, 1], F) - d0 * d0[2])
        add(Patch("leg%d" % (s > 0), P, "trousers", (20, 15), [t, t + 1], W, True, flip, knee=(K, out, unit(d0 + d1))))


# ------------------------------------------------------------------ mantle, hood, scarf
def mantle_cloth():
    n, m = 60, 18
    th = np.linspace(0, 2 * np.pi, n, endpoint=False)        # 0 left, 90 back, 180 right, 270 front
    back = 0.5 + 0.5 * np.sin(th)
    L = 0.315 + 0.05 * back ** 1.5 + 0.012 * np.sin(3 * th + 1.0)
    v = np.linspace(0, 1, m)
    X = np.zeros((m, n, 3), F)
    for i, q in enumerate(v):
        s = q * L
        X[i, :, 0] = np.cos(th) * (0.088 + s * 0.97)
        X[i, :, 2] = -np.sin(th) * (0.088 + s * 0.93) - 0.006
        X[i, :, 1] = 1.505 - s * 0.18
    Lv = np.repeat((L / (m - 1))[None], m - 1, 0)
    Lu = np.zeros((m, n), F)
    for i, q in enumerate(v):
        s = q * L
        Lu[i] = 2 * np.pi * (0.088 + s * 0.90) / n
    ms = np.ones((m, n))
    ms[:2] = 0
    c = Cloth(X, Lu, Lv, True, ms, bend=0.05, gap=0.011)
    c.tether = [(1, 1.0)]
    c.cut = np.ones((m, n), F)
    k = int(round(n * 0.765))            # the slit in front, a little to his right
    c.cut[int(m * 0.42):, k] = 0.0
    b = body_solid(arms=0.014, coat=0.022)
    P = close(sew("mantle", c, b, [520, 360, 200]))
    return P


def hood_cloth():
    """A canvas hood cut to a point that hangs behind; its sides go into the scarf. Stiff old cloth: drawn, not sewn."""
    n, m = 157, 133            # across (left - top - right), from the brim back to the nape
    # its middle line: brim, forehead, crown, the point, nape (y, z)
    C = curve([(1.760, 0.158, 0), (1.812, 0.112, 0), (1.842, 0.025, 0), (1.838, -0.080, 0), (1.806, -0.185, 0), (1.772, -0.268, 0), (1.706, -0.222, 0), (1.630, -0.165, 0), (1.556, -0.118, 0), (1.505, -0.092, 0)], m)[:, :2]
    q = np.linspace(0, 1, m)
    tip = np.argmin(C[:, 1]) / (m - 1)
    pt = np.exp(-((q - tip) / 0.10) ** 2)
    u = np.linspace(0.0, np.pi, n)
    half = PchipInterpolator([0, 0.28, 0.6, 1.0, 1.3, np.pi / 2], [0.74, 0.96, 0.96, 0.72, 0.41, 0.0])
    g = np.where(u < np.pi / 2, half(np.minimum(u, np.pi - u)), -half(np.minimum(u, np.pi - u)))
    ctr = np.array([0, 1.50, -0.004], F)
    w = 0.140 + 0.014 * np.sin(np.pi * np.minimum(q * 1.5, 1.0)) - 0.034 * ss(tip, 1.0, q) - 0.045 * pt
    f = np.sin(u)[None] ** (0.72 + 0.45 * pt[:, None])
    X = np.zeros((m, n, 3), F)
    X[..., 0] = np.sign(g) * np.abs(g)[None] ** (1 + 0.35 * pt[:, None]) * w[:, None]
    X[..., 1] = ctr[1] + (C[:, :1] - ctr[1]) * f
    X[..., 2] = ctr[2] + (C[:, 1:] - ctr[2]) * f
    # the point leans over to one side
    X[..., 0] += 0.024 * pt[:, None] * np.sin(u)[None] ** 2
    X += unit(X - np.array([0, 1.62, -0.03], F)) * (np.sin(np.pi * q)[:, None] ** 0.5 * np.sin(u)[None] ** 0.5 * fbm(X * 9.0, 3, 3) * 0.010)[..., None]
    P = X.astype(F)
    for path, w, d in ((((0.47, tip), (0.39, tip - 0.03), (0.26, tip - 0.06), (0.13, tip - 0.12)), 0.020, 0.015),      # from the point to the cheeks
                       (((0.46, tip + 0.05), (0.36, tip + 0.07), (0.23, tip + 0.09), (0.10, tip + 0.07)), 0.022, 0.015),
                       (((0.46, tip - 0.07), (0.39, tip - 0.2), (0.32, tip - 0.36)), 0.019, 0.011),
                       (((0.54, tip - 0.01), (0.65, tip - 0.05), (0.78, tip - 0.06), (0.90, tip - 0.13)), -0.021, 0.016),
                       (((0.53, tip + 0.09), (0.56, tip + 0.17), (0.68, tip + 0.22), (0.86, tip + 0.17)), -0.020, 0.013),
                       (((0.55, tip - 0.08), (0.60, tip - 0.2), (0.64, tip - 0.34)), -0.018, 0.010)):
        P = crease(P, path, w, d, -1.0, (0.35, 0.25))
    return smooth(P, 0.8, 0.8)


def torn(P, seed, big, small, step, closed=False, keep=()):
    """Hem that has been through years of thorns: cuts and worn places. big, small in parts of the height."""
    rng = np.random.default_rng(seed)
    nu = P.shape[1]
    u = np.linspace(0, 1, nu)
    c = np.zeros(nu)
    x = rng.uniform(0, step)
    while x < 1:
        w, d = step * rng.uniform(0.25, 0.6), big * rng.uniform(0.3, 1.0) ** 1.5
        t = np.abs((u - x + 0.5) % 1.0 - 0.5) / w if closed else np.abs(u - x) / w
        c = np.maximum(c, d * np.clip(1 - t, 0, 1) ** 0.8)
        x += step * rng.uniform(0.7, 1.9)
    q = np.stack([np.cos(u * 2 * np.pi) * 5, np.sin(u * 2 * np.pi) * 5, np.zeros(nu)], -1) if closed else np.stack([u * 24, u * 0, u * 0], -1)
    c += small * (0.5 + 0.5 * fbm(q * 1.6, 3, seed))
    for k0, k1 in keep:
        c *= 1 - ss(k0 - 0.02, k0, u) * (1 - ss(k1, k1 + 0.02, u))
    v = np.linspace(0, 1, P.shape[0])[:, None]
    return around(P, np.repeat(u[None], P.shape[0], 0), v * (1 - c[None] * v ** 3))


def mantle():
    P = torn(mantle_cloth(), 4, 0.17, 0.035, 0.07, True)
    SHEETS["mantle"] = P
    k = net(P, MANTLE_C, MANTLE_R, B_MANTLE, True)
    # over the shoulders it goes with the upper arm: 2000 + bone its place for that (rest pose), 3000 + bone how much, which arm
    for c, a, w in ((0, ARM_L, (0.5, 0.55)), (1, ARM_L, (0.35, 0.35)), (11, ARM_L, (0.4, 0.4)), (10, ARM_L, (0, 0.12)),
                    (6, ARM_R, (0.5, 0.55)), (5, ARM_R, (0.35, 0.35)), (7, ARM_R, (0.4, 0.4)), (8, ARM_R, (0, 0.12))):
        for r in range(MANTLE_R):
            if w[r]:
                i = B_MANTLE + c * MANTLE_R + r
                NODES[2000 + i] = unskin(k[c, r + 1], blend(M, np.array([CHEST, a]), np.array([1 - w[r], w[r]], F)))
                NODES[3000 + i] = np.array([w[r], a, 0], F)
    bones, W = node_weights(P, MANTLE_C, CHEST, MANTLE_R, B_MANTLE, True)
    two_sided("mantle", P, "canvas", "canvas_in", (15, 61), bones, W, 0.008, True, flip=True, lo_in=(6, 45), part_in=(0.5, 1.0))


def hood():
    P = hood_cloth()
    SHEETS["hood"] = P
    two_sided("hood", P, "canvas", "canvas_in", (27, 33), [HEAD], None, 0.008, flip=True, edges=("v0",), lo_in=(15, 25))



# ------------------------------------------------------------------ stiff things
def rot(x=0.0, y=0.0, z=0.0):
    """Turn around x, then y, then z (degrees)."""
    a, b, c = np.radians([x, y, z])
    X = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    Y = np.array([[np.cos(b), 0, np.sin(b)], [0, 1, 0], [-np.sin(b), 0, np.cos(b)]])
    Z = np.array([[np.cos(c), -np.sin(c), 0], [np.sin(c), np.cos(c), 0], [0, 0, 1]])
    return (Z @ Y @ X).astype(F)


def aim(d, up=(0, 1, 0)):
    """Turns +Y to direction d."""
    y = unit(np.array(d, F))
    x = np.cross(np.array(up, F), y)
    if np.linalg.norm(x) < 1e-3:
        x = np.cross(np.array([0, 0, 1], F), y)
    x = unit(x)
    return np.stack([x, y, np.cross(x, y)], 1)


class At:
    """Where pieces are put: turned by R, moved to o, hanging on a bone."""

    def __init__(s, bone, o=(0, 0, 0), R=None, layer="body"):
        s.bone, s.o, s.R, s.layer = bone, np.array(o, F), np.eye(3, dtype=F) if R is None else R, layer

    def sub(s, o=(0, 0, 0), R=None):
        return At(s.bone, s.o + s.R @ np.array(o, F), s.R if R is None else s.R @ R, s.layer)

    def put(s, name, P, mat, N=None, lo=None, closed=False, flip=False, **o):
        Q = P @ s.R.T + s.o
        pt = hard(name, Q, s.bone, mat, lo, closed, flip, layer=s.layer, **o)
        if N is not None:
            pt.N = (N @ s.R.T) @ (POSE.R[s.bone].T if s.bone < 17 else np.eye(3))
        return pt

    def box(s, name, c, size, mat, r=0.006, R=None, inflate=0.0, k=4, skip="", crease=0.0, seed=0, **o):
        """Box with rounded edges, c: its middle. inflate: m the faces bulge out. skip: faces left away (of xXyYzZ)."""
        h = np.array(size, F) * 0.5
        r = min(r, float(h.min()) * 0.9)
        c = np.array(c, F)
        q = np.sin(np.pi / 4)
        for f, (ax, sg) in enumerate(((0, -1), (0, 1), (1, -1), (1, 1), (2, -1), (2, 1))):
            if "xXyYzZ"[f] in skip:
                continue
            a, b = (ax + 1) % 3, (ax + 2) % 3
            inner = np.linspace(-1, 1, k - 2)
            g = np.concatenate([[-1], inner, [1]])
            e = np.concatenate([[1], np.zeros(k - 2), [1]])          # on the rounded rim
            A, B = np.meshgrid(g, g, indexing="xy")
            EA, EB = np.meshgrid(e, e, indexing="xy")
            P = np.zeros((k, k, 3), F)
            D = np.zeros((k, k, 3), F)
            P[..., a], P[..., b], P[..., ax] = A * (h[a] - r), B * (h[b] - r), sg * (h[ax] - r)
            D[..., a], D[..., b], D[..., ax] = np.sign(A) * EA, np.sign(B) * EB, sg
            D = unit(D)
            P = P + D * r
            N = D.copy()
            if inflate:
                ia, ib = np.clip(A, -1, 1), np.clip(B, -1, 1)
                w = (1 - ia ** 2) * (1 - ib ** 2)
                P[..., ax] += sg * w * inflate
                if crease:
                    P += N * (fbm((P + c) * 28.0 + seed, 3, seed) * crease * (1 - EA * 0.6) * (1 - EB * 0.6))[..., None]
                N = None
            # the grid's own normal: rows b, columns a
            fl = sg < 0
            if R is not None:
                P = P @ R.T
                N = None if N is None else N @ R.T
            pt = s.put("%s_%s" % (name, "xXyYzZ"[f]), P + c, mat, N, (k, k), False, fl, face="xXyYzZ"[f], size=tuple(h * 2), **o)
            if N is None:
                pt.round = True          # normals run on over the edges to the neighbours

    def turned(s, name, c, axis, prof, mat, seg=14, R=None, caps=True, **o):
        """Turned piece: prof = [(radius, height along the axis), ...]; sharp corners get a pair of close rings."""
        pr = []
        for i, (r, y) in enumerate(prof):
            pr.append((r, y))
        pr = np.array(pr, F)
        T = aim(axis) if R is None else R
        a = np.linspace(0, 2 * np.pi, seg + 1)
        P = np.stack([pr[:, 0:1] * np.cos(a)[None], np.repeat(pr[:, 1:2], seg + 1, 1), -pr[:, 0:1] * np.sin(a)[None]], -1)
        return s.put(name, P @ T.T + np.array(c, F), mat, None, None, True, **o)

    def tube(s, name, pts, rad, mat, n=None, seg=8, caps=True, smooth_=True, up=(0, 1, 0), squash=1.0, **o):
        """Round bar along points; rad: one radius or one per point of the finished line."""
        line = curve(pts, n or max(2, len(pts) * 3)) if smooth_ else np.array(pts, F)
        m = len(line)
        rr = np.full(m, rad, F) if np.ndim(rad) == 0 else np.interp(np.linspace(0, 1, m), np.linspace(0, 1, len(rad)), rad)
        t, a, b = frames(line, up)
        an = np.linspace(0, 2 * np.pi, seg + 1)
        rows = [line[i] + (a[i][None] * np.cos(an)[:, None] + b[i][None] * np.sin(an)[:, None] * squash) * rr[i] for i in range(m)]
        if caps:
            e = 0.35
            r0 = line[0] + (a[0][None] * np.cos(an)[:, None] + b[0][None] * np.sin(an)[:, None] * squash) * rr[0] * 0.75 - t[0] * rr[0] * e
            r1 = line[-1] + (a[-1][None] * np.cos(an)[:, None] + b[-1][None] * np.sin(an)[:, None] * squash) * rr[-1] * 0.75 + t[-1] * rr[-1] * e
            z0 = np.repeat((line[0] - t[0] * rr[0] * e * 1.15)[None], seg + 1, 0)
            z1 = np.repeat((line[-1] + t[-1] * rr[-1] * e * 1.15)[None], seg + 1, 0)
            rows = [z0, r0] + rows + [r1, z1]
        P = np.stack(rows).astype(F)
        N = normals(P, True)
        k = m // 2
        fl = ((P[k] - line[min(k, m - 1)]) * N[min(k + (2 if caps else 0), len(P) - 1)]).sum() < 0
        return s.put(name, P, mat, None, None, True, fl, **o)

    def band(s, name, pts, nrm, width, thick, mat, n=None, r=0.35, closed=False, **o):
        """Strap: pts along its middle, nrm the way it faces at each of them."""
        line = curve(pts, n or len(pts) * 3) if n != 0 else np.array(pts, F)
        m = len(line)
        nn = np.array(nrm, F)
        if nn.ndim == 1:
            nn = np.repeat(nn[None], 2, 0)
        nn = unit(np.stack([np.interp(np.linspace(0, 1, m), np.linspace(0, 1, len(nn)), nn[:, k]) for k in range(3)], -1))
        t = unit(np.gradient(line, axis=0))
        nn = unit(nn - t * (nn * t).sum(-1, keepdims=True))
        sd = np.cross(t, nn)
        w = np.full(m, width, F) if np.ndim(width) == 0 else np.interp(np.linspace(0, 1, m), np.linspace(0, 1, len(width)), width)
        b = min(thick * 0.5, 0.004)
        sec = [(-0.5, -0.5, 0, 0), (-0.5, 0.5, 0, -b), (-0.5, 0.5, b, 0), (0.5, 0.5, -b, 0), (0.5, 0.5, 0, -b), (0.5, -0.5, 0, 0)]      # side, up, inset of the corners
        P = np.stack([line + sd * (w * q[0] + q[2])[:, None] + nn * (thick * q[1] + q[3]) for q in sec], 1).astype(F)
        N = normals(P)
        fl = (N[:, 2] * nn).sum() < 0
        return s.put(name, P, mat, None, (m, len(sec)), False, fl, **o)


def on_sheet(P, closed, path, width, lift, n=24, across=3, sm=2.0):
    """Points of a strap lying on a sheet: path = [(u, v), ...] as fractions, returns middle line, normals and a strip
    of `across` points that follows the cloth."""
    Q = close(smooth(P[:, :-1], sm, sm, True)) if closed else smooth(P, sm, sm)
    N = normals(Q, closed)
    uv = curve([(a, b, 0) for a, b in path], n)[:, :2]
    uu = uv[:, 0] % 1.0 if closed else uv[:, 0]
    C = around(Q, uu, uv[:, 1])
    Nn = unit(around(N, uu, uv[:, 1]))
    return C + Nn * lift, Nn


# ------------------------------------------------------------------ legs
def boots(laces=True):
    for s, t in ((1, THIGH_L), (-1, THIGH_R)):
        x = MAN["hip_w"] * s
        shin, foot = At(t + 1, (x, 0, 0)), At(t + 2, (x, 0, 0))
        # shaft with a padded collar and the sock turned down over it
        a = [(0.085, 0.048, 0.064, -0.012), (0.11, 0.05, 0.062, -0.012), (0.15, 0.053, 0.062, -0.01), (0.19, 0.057, 0.063, -0.008), (0.222, 0.0605, 0.066, -0.006), (0.236, 0.064, 0.07, -0.006), (0.246, 0.0625, 0.0685, -0.006), (0.25, 0.056, 0.062, -0.006)]
        P = np.stack([close(ring(q[0], q[1], q[2], 18, 0, q[3], 0.95)[None])[0] for q in a])
        an = np.linspace(0, 2 * np.pi, 19)
        P[1:5] += (unit(P[1:5] - np.array([0, 0, -0.01])) * np.array([1, 0, 1]) * (np.sin(an * 3 + np.arange(4)[:, None] * 2.0) * 0.0016)[..., None])
        shin.put("boot%d" % s, P, "boot", None, None, True)
        a = [(0.226, 0.0665, 0.073), (0.232, 0.071, 0.077), (0.25, 0.073, 0.079), (0.268, 0.071, 0.077), (0.276, 0.065, 0.071), (0.278, 0.055, 0.061)]
        P = np.stack([close(ring(q[0] + 0.002 * np.sin(3.0), q[1], q[2], 18, 0, -0.005, 0.95)[None])[0] for q in a])
        P[..., 1] += np.sin(an * 2 + 1.0)[None] * 0.004
        shin.put("sock%d" % s, P, "sock", None, None, True)
        shin.tube("calf%d" % s, [(0, 0.24, -0.004), (0, 0.5, 0.0)], 0.053, "linen", 2, 10, False, False)
        # foot: sections from the heel to the toe
        zz = np.array([-0.104, -0.098, -0.08, -0.05, -0.015, 0.02, 0.05, 0.08, 0.108, 0.135, 0.156, 0.17, 0.176])
        ww = np.array([0.012, 0.024, 0.0355, 0.04, 0.0405, 0.0425, 0.046, 0.0495, 0.0505, 0.047, 0.038, 0.024, 0.008])
        hh = np.array([0.05, 0.075, 0.102, 0.122, 0.128, 0.118, 0.1, 0.084, 0.074, 0.067, 0.058, 0.046, 0.034])
        k = np.linspace(0, 2 * np.pi, 15)
        rows = []
        for z, w, h in zip(zz, ww, hh):
            y0 = 0.024
            yy = y0 + (h - y0) * np.clip(0.5 + 0.62 * np.sin(k), 0, 1) ** 0.85
            xx = np.sign(np.cos(k)) * np.abs(np.cos(k)) ** 0.75 * w * (1.0 - 0.28 * np.clip((yy - y0) / (h - y0 + 1e-6), 0, 1) ** 2)
            rows.append(np.stack([xx + 0.004 * s * np.clip(z / 0.1, 0, 1), yy, np.full_like(xx, z)], -1))
        P = np.stack(rows).astype(F)
        N = normals(P, True)
        fl = (N[6] * (P[6] - P[6].mean(0))).sum() < 0
        foot.put("foot%d" % s, P, "boot", None, None, True, fl, foot=True)
        # sole: the outline of the foot, with a heel
        out = []
        for sgn, idx in ((1, range(len(zz))), (-1, range(len(zz) - 1, -1, -1))):
            for i in idx:
                out.append((sgn * (ww[i] + 0.007) + 0.004 * s * np.clip(zz[i] / 0.1, 0, 1), zz[i] * 1.03))
        out = np.array(out + out[:1], F)
        rows = [(0.0, 0.0), (0.0, 0.93), (0.004, 0.985), (0.02, 1.0), (0.024, 1.0), (0.031, 0.985), (0.033, 0.90)]
        P = np.stack([np.stack([out[:, 0] * k_, np.full(len(out), y), (out[:, 1] - 0.03) * k_ + 0.03], -1) for y, k_ in rows]).astype(F)
        N = normals(P, True)
        fl = (N[3] * (P[3] - P[3].mean(0))).sum() < 0
        foot.put("sole%d" % s, P, "sole", None, None, True, fl)
        # tongue and laces
        for i in range(6 if laces else 0):
            q = i / 5.0
            z = np.interp(q, [0, 0.45, 1], [0.083, 0.048, 0.056])
            y = np.interp(q, [0, 0.45, 1], [0.088, 0.135, 0.226])
            w = np.interp(q, [0, 1], [0.021, 0.027])
            at = foot if q < 0.4 else shin
            at.tube("lace%d_%d" % (s, i), [(-w, y - 0.006, z - 0.008), (-w * 0.3, y + 0.004, z + 0.004), (w * 0.3, y + 0.004, z + 0.005), (w, y + 0.004, z - 0.008)], 0.0042, "lace", 6, 5, False)
        # puttees: a strip of linen wound up the shin
        turns, per, hi = 4.6, 12, 0.2
        nt = int(turns * per) + 1
        th = np.linspace(0, turns, nt)
        y0, y1, over = 0.262, 0.435, 1.32
        bw = (y1 - y0) / turns
        rows = []
        for q, (cw, lift) in enumerate(((0.0, 0.0), (0.03, 0.0062), (0.35, 0.0058), (0.75, 0.003), (1.0, 0.0005))):
            y = y0 + bw * (th + cw * over)
            y = np.minimum(y, y1 + 0.012)
            r = np.interp(y, [0.25, 0.3, 0.36, 0.44], [0.0575, 0.0605, 0.063, 0.0635]) + lift + 0.0016 * np.sin(th * 21.0 + q)
            g = th * 2 * np.pi * s
            rows.append(np.stack([np.cos(g) * r, y + 0.0022 * np.sin(th * 13.0), -np.sin(g) * r * 1.07 - 0.001], -1))
        P = np.stack(rows).astype(F)
        shin.put("wrap%d" % s, P, "linen", None, None, False, s < 0)
        shin.tube("tie%d" % s, [(np.cos(g) * 0.069, 0.437 + 0.004 * np.sin(g * 2), -np.sin(g) * 0.073) for g in np.linspace(0, 2 * np.pi, 13)], 0.0055, "leather", 17, 5, False, squash=1.6)


def kneepad():
    at = At(SHIN_R, (-0.1, 0.5, 0.0))
    n = 11
    a = np.linspace(-1, 1, n)
    A, B = np.meshgrid(a, a, indexing="xy")
    for nm, k, up, mat in (("kpad", 1.0, 0.0, "kpad"), ("kcap", 0.72, 0.009, "hardpad")):
        # rounded square bent round the knee
        sq = k
        ax = np.sign(A) * np.abs(A) * sq * np.radians(66)
        by = B * sq * 0.088
        rr = 0.119 + up - 0.016 * np.abs(B) ** 2.2 * k
        e = np.maximum(np.abs(A), np.abs(B))
        rr = rr - 0.013 * ss(0.8, 1.0, e)
        c = 1 - 0.1 * np.abs(A * B) ** 2
        P = np.stack([np.sin(ax * c) * rr, by * c + 0.004, np.cos(ax * c) * rr - 0.004], -1).astype(F)
        at.put(nm, P, mat, None, None)
    for y in (-0.052, 0.05):
        pts = [(np.cos(g) * 0.098, y + 0.004 * np.sin(g), -np.sin(g) * 0.101) for g in np.linspace(0, 2 * np.pi, 15)]
        at.band("kstrap%d" % (y > 0), pts, [(np.cos(g), 0, -np.sin(g)) for g in np.linspace(0, 2 * np.pi, 15)], 0.022, 0.005, "leather", 16)


# ------------------------------------------------------------------ hands
def hands():
    for s, b in ((1, HAND_L), (-1, HAND_R)):
        bare = s > 0               # his left glove has no fingers
        w = REST[b]
        at = At(b, w)
        g = "glove"
        # back of the hand and palm: one flat piece round the grip
        prof = [(0.012, 0.026, 0.03, 0.002, 0.0), (-0.01, 0.027, 0.034, 0.003, 0.0), (-0.035, 0.0265, 0.041, 0.006, 0.001), (-0.06, 0.025, 0.0445, 0.01, 0.002), (-0.08, 0.02, 0.044, 0.0135, 0.002), (-0.09, 0.012, 0.04, 0.014, 0.002)]
        P = np.stack([close(ring(q[0], q[1], q[2], 14, q[3] * s, q[4], 0.8)[None])[0] for q in prof[::-1]])
        at.put("palm%d" % s, P, g, None, None, True, hand=True)
        for i in range(4):
            z = 0.0345 - i * 0.0225
            ln = (0.95, 1.0, 0.97, 0.86)[i]
            r = (0.0118, 0.0122, 0.0117, 0.0105)[i]
            k = [(0.017 * s, -0.076, z), (0.0165 * s, -0.094 * (0.6 + 0.4 * ln), z), (0.001 * s, -0.112 * (0.6 + 0.4 * ln), z), (-0.018 * s, -0.104 * (0.6 + 0.4 * ln), z), (-0.028 * s, -0.084, z), (-0.0245 * s, -0.066, z)]
            if bare:
                at.tube("fing%d_%d" % (s, i), k, [r, r * 1.02, r, r * 0.96, r * 0.92, r * 0.84], "skin", 7, 6, True, finger=True)
                at.tube("cuff%d_%d" % (s, i), k[:3], [r * 1.22, r * 1.2, r * 1.2], g, 4, 8, False)
            else:
                at.tube("fing%d_%d" % (s, i), k, [r * 1.12, r * 1.14, r * 1.1, r * 1.06, r, r * 0.92], g, 7, 6, True, finger=True)
        th = [(0.006 * s, -0.018, 0.03), (-0.008 * s, -0.04, 0.046), (-0.024 * s, -0.062, 0.05), (-0.035 * s, -0.08, 0.043)]
        at.tube("thumb%d" % s, th, [0.016, 0.0145, 0.0125, 0.0105], "skin" if bare else g, 8, 8, True, finger=True)
        if bare:
            at.tube("thcuff", th[:2], [0.0178, 0.0165], g, 4, 8, False)
        # wrist: strap over the glove
        at.band("gstrap%d" % s, [(np.cos(q) * 0.034, 0.004, -np.sin(q) * 0.038) for q in np.linspace(0, 2 * np.pi, 11)], [(np.cos(q), 0, -np.sin(q)) for q in np.linspace(0, 2 * np.pi, 11)], 0.02, 0.005, "leather", 13)


def cuffs():
    """The sleeves are turned back once and strapped."""
    for s, a in ((1, ARM_L), (-1, ARM_R)):
        at = At(a + 1, REST[a + 2])
        pr = [(0.0, 0.042, 0.043), (0.002, 0.053, 0.054), (0.01, 0.0585, 0.0595), (0.035, 0.0615, 0.0625), (0.062, 0.0655, 0.0665), (0.07, 0.066, 0.067), (0.074, 0.062, 0.063), (0.07, 0.05, 0.051)]
        P = np.stack([close(ring(q[0], q[1], q[2], 18, 0, 0, 0.97)[None])[0] for q in pr])
        an = np.linspace(0, 2 * np.pi, 19)
        P[..., 1] += (0.004 * np.sin(an + 1.0 * s) + 0.002 * np.sin(3 * an))[None]
        at.put("cuff%d" % s, P, "coat", None, None, True, cuff=True)


# ------------------------------------------------------------------ head
def head():
    at = At(HEAD, (0, HY, 0))
    # knitted cap under everything
    v = np.linspace(-np.pi / 2, np.pi / 2, 10)
    a = np.linspace(0, 2 * np.pi, 17)
    P = np.stack([np.cos(v)[:, None] * np.cos(a)[None] * 0.1, np.repeat(np.sin(v)[:, None] * 0.124, 17, 1), -np.cos(v)[:, None] * np.sin(a)[None] * 0.11], -1)
    at.put("skull", P, "knit", None, None, True, dens=0.5)
    At(CHEST, (0, 0, 0)).tube("neck", [(0, 1.43, -0.01), (0, 1.53, -0.004), (0, 1.6, 0.0)], 0.062, "knit", 4, 14, False)
    # goggles: leather seat, two brass rims, amber glass
    for s in (1, -1):
        R = rot(4.0, 13.0 * s, 0.0)
        c = np.array([0.0425 * s, 0.013, 0.094], F)
        seat = [(0.0, 0.0), (0.05, 0.0), (0.0515, 0.006), (0.049, 0.014), (0.0455, 0.019), (0.043, 0.02)]
        at.turned("gseat%d" % s, c, (0, 0, 1), seat, "leather", 14, R @ rot(90, 0, 0), dark=True)
        rim = [(0.042, 0.016), (0.0432, 0.02), (0.0432, 0.029), (0.0405, 0.032), (0.0372, 0.0315), (0.036, 0.027)]
        at.turned("rim%d" % s, c, (0, 0, 1), rim, "brass", 17, R @ rot(90, 0, 0))
        gl = [(0.037, 0.0275), (0.03, 0.0305), (0.02, 0.0332), (0.01, 0.0347), (0.0, 0.0352)]
        at.turned("lens%d" % s, c, (0, 0, 1), gl, "lens", 16, R @ rot(90, 0, 0), side=s)
        for q in range(3):
            an = np.radians(40 + 120 * q)
            at.turned("screw%d_%d" % (s, q), c + R @ np.array([np.cos(an) * 0.0445, np.sin(an) * 0.0445, 0.018], F), R @ np.array([0, 0, 1], F), [(0.0042, 0.0), (0.004, 0.005), (0.0, 0.006)], "brass", 6)
    at.box("bridge", (0, 0.018, 0.112), (0.02, 0.014, 0.016), "leather", 0.005, dark=True)
    at.band("gband", [(np.cos(q) * 0.107, 0.014 + 0.02 * np.sin(q) ** 2 * (np.sin(q) > 0), -np.sin(q) * 0.115) for q in np.linspace(-1.05, np.pi + 1.05, 19)], [(np.cos(q), 0, -np.sin(q)) for q in np.linspace(-1.05, np.pi + 1.05, 19)], 0.026, 0.005, "webbing", 22)
    # half mask
    v = np.linspace(-np.pi / 2, np.pi / 2, 12)
    a = np.linspace(0, 2 * np.pi, 21)
    P = np.stack([np.cos(v)[:, None] * np.cos(a)[None] * 0.06, np.repeat(np.sin(v)[:, None] * 0.058, 21, 1), -np.cos(v)[:, None] * np.sin(a)[None] * 0.062], -1).astype(F)
    k = ss(0.0, 0.06, P[..., 2])                             # drawn forward to a snout, narrower on top
    P[..., 2] += k * 0.012
    P[..., 0] *= 1.0 - 0.22 * ss(0.0, 0.055, P[..., 1])
    P[..., 1] -= k * 0.006
    at.put("mask", P + np.array([0, -0.06, 0.078], F), "rubber", None, None, True, mask=True)
    at.turned("valve", (0, -0.074, 0.146), (0, -0.28, 0.96), [(0.026, -0.006), (0.026, 0.004), (0.0245, 0.0065), (0.02, 0.0075), (0.0185, 0.013), (0.0165, 0.0155), (0.0, 0.016)], "plastic", 16)
    # one big filter on the left, a capped port on the right
    d = unit(np.array([0.74, -0.3, 0.6], F))
    at.turned("fneck", (0.034, -0.07, 0.112), d, [(0.026, -0.01), (0.026, 0.02), (0.024, 0.022)], "plastic", 14)
    can = [(0.0, 0.0), (0.036, 0.0), (0.0385, 0.002), (0.0385, 0.008), (0.0365, 0.0095), (0.0365, 0.015), (0.0385, 0.0165), (0.0385, 0.022), (0.0365, 0.0235), (0.0365, 0.029), (0.0385, 0.0305), (0.0385, 0.037), (0.036, 0.04), (0.031, 0.0405), (0.03, 0.037), (0.012, 0.0365), (0.0, 0.0365)]
    at.turned("filter", np.array([0.034, -0.07, 0.112], F) + d * 0.02, d, can, "filter", 17)
    d = unit(np.array([-0.8, -0.18, 0.56], F))
    at.turned("port", (-0.036, -0.066, 0.108), d, [(0.023, 0.0), (0.023, 0.016), (0.021, 0.019), (0.016, 0.0195), (0.015, 0.016), (0.0, 0.0155)], "plastic", 14)
    for s in (1, -1):
        at.band("mband%d" % s, [(s * 0.05, -0.05, 0.1), (s * 0.085, -0.035, 0.065), (s * 0.104, -0.02, 0.01), (s * 0.1, -0.01, -0.05)], [(s * 0.5, 0, 0.8), (s * 0.85, 0, 0.5), (s, 0, 0), (s * 0.8, 0, -0.6)], 0.018, 0.005, "webbing", 10)


def scarf_wraps():
    """Two loose turns of wool round the neck, the folds run along them."""
    for j, (cy, rx, rz, h, t, tilt, tw) in enumerate(((1.490, 0.120, 0.116, 0.036, 0.027, 11.0, 0.9), (1.532, 0.108, 0.106, 0.034, 0.025, 2.0, -0.7))):
        n, m = 97, 25
        th = np.linspace(0, 2 * np.pi, n)
        ph = np.linspace(0, 2 * np.pi, m)
        T, Q = np.meshgrid(th, ph, indexing="ij")
        # ridges that run along the roll and wander slowly round it
        fold = np.zeros_like(T)
        for k, (f, a) in enumerate(((3, 0.30), (5, 0.17), (8, 0.06))):
            fold += a * (np.abs(np.sin(0.5 * (f * Q + tw * np.sin(T + k) * 2.0 + T * (1 if k % 2 else -1) + k * 1.7))) ** 0.7 - 0.62)
        fold += 0.16 * np.sin(T * 3 + 1.0 + j) * np.cos(Q) + 0.1 * np.sin(T * 5 + j * 2.0)
        r = 1.0 + fold * 0.8
        rad = np.cos(Q) * t * r
        up = np.sin(Q) * h * r
        # fuller in front, where it is crossed
        fr = 0.5 - 0.5 * np.sin(T)
        rad *= 0.8 + 0.45 * fr
        cx, cz = np.cos(T), -np.sin(T)
        P = np.stack([cx * (rx + rad), up, cz * (rz + rad) + 0.012], -1)
        P = P @ rot(tilt, 0, 4.0 * (1 if j else -1)).T
        P[..., 1] += cy
        N = normals(P, False)
        add(Patch("scarf%d" % j, P, "wool", (37, 11), [CHEST, HEAD], np.stack([np.full(P.shape[:2], 1.0 - 0.35 * j), np.full(P.shape[:2], 0.35 * j)], -1), True, (N * np.stack([cx * np.cos(Q), np.sin(Q), cz * np.cos(Q)], -1)).sum() < 0, along_v=True))


# ------------------------------------------------------------------ what he carries on him
def plate(name, src, closed, A, lift, rim, mat, bones, W=None, flip=False, lo=None, sm=1.5, dens=1.0, sink=0.004, **o):
    """A piece of cloth or leather lying on a sheet: A (nv, nu, 2) = where on the sheet (u, v) each of its points is.
    It follows the sheet with its small folds smoothed out; its rim goes down to the sheet."""
    Q = close(smooth(src[:, :-1], sm, sm, True)) if closed else smooth(src, sm, sm)
    N = normals(Q, closed) * (-1 if flip else 1)
    # over the folds, not through them
    d = ((src - Q) * N).sum(-1)
    d = np.maximum(gaussian_filter(d, 1.0), 0)
    uu = A[..., 0] % 1.0 if closed else np.clip(A[..., 0], 0, 1)
    vv = np.clip(A[..., 1], 0, 1)
    C, Nn = around(Q, uu, vv), unit(around(N, uu, vv))
    h = gaussian_filter(around(d[..., None], uu, vv)[..., 0], 1.0) + lift
    P = C + Nn * h[..., None]
    nv, nu = P.shape[:2]
    # a rim of two more points all round: over the edge and down
    o1 = unit(np.gradient(P, axis=1))
    o2 = unit(np.gradient(P, axis=0))
    G = np.zeros((nv + 4, nu + 4, 3), F)
    iv = np.clip(np.arange(nv + 4) - 2, 0, nv - 1)
    iu = np.clip(np.arange(nu + 4) - 2, 0, nu - 1)
    G[:] = P[iv][:, iu]
    NN = Nn[iv][:, iu]
    ev = np.abs(np.arange(nv + 4) - 2 - iv)
    eu = np.abs(np.arange(nu + 4) - 2 - iu)
    sv = np.sign(np.arange(nv + 4) - 2 - iv)
    su = np.sign(np.arange(nu + 4) - 2 - iu)
    e = np.maximum(ev[:, None], eu[None])
    out = o2[iv][:, iu] * (sv[:, None] * (ev > 0)[:, None])[..., None] + o1[iv][:, iu] * (su[None] * (eu > 0)[None])[..., None]
    out = unit(out) * (e > 0)[..., None]
    G += out * (np.where(e == 1, 0.8, 1.0) * rim)[..., None] - NN * np.where(e == 1, rim * 0.45, np.where(e == 2, h[iv][:, iu] + sink, 0))[..., None]
    if W is not None and W.ndim == 3 and W.shape[:2] == src.shape[:2]:
        W = around(W, uu, vv)[iv][:, iu]
    elif W is not None:
        W = W[iv][:, iu]
    n = normals(G)
    f = (n[2:-2, 2:-2] * Nn).sum(-1).mean() < 0
    rc = thin(nv + 4), thin(nu + 4)
    pt = add(Patch(name, G, mat, (len(rc[0]), len(rc[1])), bones, W, False, f, dens, raised=True, **o))
    pt.rc = rc
    return pt


def thin(n, rim=3, step=2):
    """Places 0..n-1 of which all are kept at both ends, but only about every second one between."""
    if n < 2 * rim + 3:
        return np.arange(n, dtype=float)
    return np.concatenate([np.arange(rim), np.linspace(rim - 1, n - rim, (n - 2 * rim) // step + 2)[1:-1], np.arange(n - rim, n)]).astype(float)


def along(path, width, per_u, per_v, n, across=4):
    """Where a strap lies: path of (u, v), width in m, per_u / per_v: metres for the whole of u and v."""
    uv = curve([(a * per_u, b * per_v, 0) for a, b in path], n)[:, :2]
    t = unit(np.gradient(uv, axis=0))
    sd = np.stack([t[:, 1], -t[:, 0]], -1)
    w = np.linspace(-0.5, 0.5, across) * width
    q = uv[:, None] + sd[:, None] * w[None, :, None]
    return q / np.array([per_u, per_v], F)


def weights_of(name):
    for p in MODEL:
        if p.name == name:
            return p.bones, p.W
    raise KeyError(name)


def at_angle(P, closed, deg):
    """Fraction of u where a sheet passes the direction deg (0 left, 90 back, 180 right, 270 front)."""
    return (deg % 360) / 360.0


def belt():
    T = SHEETS["torso"]
    h = At(HIPS)
    # the belt: a loft round everything at the waist
    an = np.linspace(0, 2 * np.pi, 41)
    a, b = 0.1835, 0.1445
    pr = [(0.966, -0.006), (0.967, 0.0), (0.9705, 0.0032), (0.9925, 0.004), (1.0145, 0.0032), (1.018, 0.0), (1.019, -0.006)]
    P = np.stack([np.stack([np.sign(np.cos(an)) * np.abs(np.cos(an)) ** 0.85 * (a + r + (0.9925 - y) * 0.06), np.full(41, y), -np.sign(np.sin(an)) * np.abs(np.sin(an)) ** 0.85 * (b + r + (0.9925 - y) * 0.06)], -1) for y, r in pr])
    P[..., 1] += (0.004 * np.sin(an + 0.6))[None]
    h.put("belt", P, "leather", None, None, True, belt=True)
    # buckle: frame, prong, the loose end through a loop
    f = h.sub((0.004, 0.992, b + 0.011))
    f.tube("buckle", [(-0.034, -0.029, 0), (0.034, -0.029, 0), (0.038, -0.02, 0), (0.038, 0.02, 0), (0.034, 0.029, 0), (-0.034, 0.029, 0), (-0.038, 0.02, 0), (-0.038, -0.02, 0), (-0.034, -0.029, 0)], 0.0052, "brass", 9, 6, False, False, up=(0, 0, 1))
    f.tube("prong", [(-0.036, 0.0, 0.0), (0.0, 0.001, 0.007), (0.037, 0.0, 0.004)], 0.0038, "brass", 5, 6)
    f.band("bend", [(0.02, 0, 0.004), (0.06, -0.001, 0.001), (0.095, -0.004, -0.012), (0.115, -0.012, -0.024)], [(0.1, 0, 1), (0.6, 0, 0.8)], [0.036, 0.038, 0.037, 0.028], 0.005, "leather", 9)
    f.band("bloop", [(0.07, -0.026, -0.004), (0.072, -0.02, 0.006), (0.072, 0.02, 0.006), (0.07, 0.026, -0.004)], [(0.4, -0.6, 0.6), (0.4, 0.6, 0.6)], 0.012, 0.004, "leather", 5)


def pouch(at, name, c, size, mat, flap, R=None, button="brass", seed=0):
    """A soft bag with a flap and a button."""
    w, hh, d = size
    b = at.sub(c, R)
    b.box(name, (0, 0, 0), (w, hh, d), mat, 0.011, None, 0.007, 6, "", 0.0016, seed)
    k = np.linspace(-0.5, 0.5, 5)
    rows = []
    for y, z, t in ((hh * 0.46, -d * 0.5 - 0.002, 0), (hh * 0.53, -d * 0.28, 0), (hh * 0.545, d * 0.1, 0), (hh * 0.51, d * 0.44, 0), (hh * 0.36, d * 0.58, 0), (hh * 0.12, d * 0.62 + 0.004, 0), (hh * 0.0, d * 0.62 + 0.004, 1)):
        rows.append(np.stack([k * (w + 0.008) * (1 - 0.14 * t), np.full(5, y) - np.abs(k) * 0.016 * t, np.full(5, z) - (np.abs(k) * 2) ** 3 * 0.004], -1))
    P = np.stack(rows).astype(F)
    A = np.full(P.shape[:2] + (1,), 1.0, F)
    b.sheet(name + "_flap", P, flap, 0.005)
    if button:
        b.turned(name + "_btn", (0, hh * 0.045, d * 0.62 + 0.0055), (0, 0, 1), [(0.0085, 0.0), (0.0085, 0.003), (0.006, 0.005), (0.0, 0.0055)], button, 8)


def _sheet(s, name, P, mat, thick, out=None, **o):
    """Stiff sheet with a front, a back and edges, as one closed skin: the rim is folded round. out: where its front looks."""
    N = normals(P)
    nv, nu = P.shape[:2]
    G = np.zeros((nv + 2, nu + 2, 3), F)
    iv = np.clip(np.arange(nv + 2) - 1, 0, nv - 1)
    iu = np.clip(np.arange(nu + 2) - 1, 0, nu - 1)
    rim = np.ones((nv + 2, nu + 2), bool)
    rim[1:-1, 1:-1] = False
    if s.flip_of(P, N) if out is None else (N * np.array(out, F)).sum() < 0:
        N = -N
    G = P[iv][:, iu] + N[iv][:, iu] * np.where(rim, -thick, 0.0)[..., None]
    n = normals(G)
    f = (n[1:-1, 1:-1] * N).sum() < 0
    return s.put(name, G, mat, None, None, False, f, **o)


At.sheet = _sheet
At.flip_of = lambda s, P, N: (N * (P - P.mean((0, 1)) + np.array([0, 0, 0.05], F))).sum() < 0


def carried():
    """Pouches, flask, knife, the harness; they are there with every kind of armour."""
    T = SHEETS["torso"]
    bones, W = weights_of("torso")
    per_u, per_v = 1.12, 0.47
    for s, deg in ((1, 303), (-1, 237)):
        u = deg / 360
        A = along([(u, 0.0), (u + 0.002 * s, 0.25), (u + 0.006 * s, 0.55), (u + 0.012 * s, 0.92)], 0.034, per_u, per_v, 16, 3)
        plate("harness%d" % (s > 0), T, True, A, 0.0075, 0.003, "leather", bones, W, sm=3.0)
        A = along([(0.25 - 0.085 * s, 0.0), (0.25 - 0.06 * s, 0.3), (0.25 - 0.05 * s, 0.6), (0.25 - 0.07 * s, 0.95)], 0.034, per_u, per_v, 16, 3)
        plate("harnessb%d" % (s > 0), T, True, A, 0.0075, 0.003, "leather", bones, W, sm=3.0)
    h = At(HIPS)
    # left hip, in front of the hand: pouch with two cells; behind: a flat bag; right: flask and a small tin box
    pouch(h, "pouchl", (0.157, 0.925, 0.094), (0.085, 0.1, 0.055), "leather", "leather", rot(0, 52, 0), "brass", 1)
    pouch(h, "bagb", (0.075, 0.915, -0.163), (0.13, 0.125, 0.06), "canvasd", "canvasd", rot(4, 180, 2), "brass", 2)
    f = h.sub((-0.180, 0.90, -0.072), rot(0, -112, 4))
    prof = [(0.0, -0.078), (0.035, -0.077), (0.056, -0.066), (0.0665, -0.04), (0.068, 0.0), (0.063, 0.034), (0.046, 0.054), (0.022, 0.062), (0.019, 0.066)]
    f.turned("flask", (0, 0, 0), (0, 1, 0), prof, "felt", 18, squash=0.6)
    f.turned("fcap", (0, 0.064, 0), (0, 1, 0), [(0.018, 0.0), (0.018, 0.004), (0.0205, 0.006), (0.0205, 0.02), (0.018, 0.023), (0.0, 0.024)], "alu", 12)
    for y in (-0.03, 0.02):
        r = np.interp(y, [-0.04, 0, 0.034], [0.0685, 0.07, 0.065])
        f.band("fstrap%d" % (y > 0), [(np.cos(q) * r, y, -np.sin(q) * r * 0.62) for q in np.linspace(0, 2 * np.pi, 17)], [(np.cos(q), 0, -np.sin(q) * 1.4) for q in np.linspace(0, 2 * np.pi, 17)], 0.016, 0.004, "leather", 15)
    # sheath knife hanging from the belt on the left, behind the pouch
    k = h.sub((0.203, 0.865, 0.0), rot(-6, 0, 5))
    k.box("sheath", (0, -0.065, 0), (0.016, 0.16, 0.042), "leather", 0.007, None, 0.0, 4)
    k.box("sheathtip", (0, -0.15, 0), (0.018, 0.026, 0.036), "brass", 0.006)
    k.tube("grip", [(0, 0.022, 0), (0, 0.06, 0.003), (0, 0.105, 0.0)], [0.0145, 0.0165, 0.0155], "wood", 7, 8, True, squash=0.72, up=(1, 0, 0))
    k.box("guard", (0, 0.018, 0), (0.02, 0.01, 0.052), "brass", 0.004)
    k.turned("pommel", (0, 0.104, 0), (0, 1, 0), [(0.016, 0.0), (0.017, 0.006), (0.014, 0.013), (0.0, 0.015)], "brass", 9)


def turnback():
    """The front corners of the coat, folded back and buttoned: the lining shows. And the edge it is closed with."""
    A = along([(0.782, 0.0), (0.784, 0.3), (0.79, 0.6), (0.80, 0.95)], 0.07, 1.12, 0.47, 16, 4)
    plate("placket", SHEETS["torso"], True, A, 0.004, 0.002, "coat", *weights_of("torso"), sm=2.0, placket=True)
    for si, s in ((0, 1), (1, -1)):
        P = SHEETS["skirt%d" % si]
        bones, W = weights_of("tail%d" % si)
        n, m = 11, 14
        t = np.linspace(0.16, 0.985, m)[:, None]                # along the front edge
        q = np.linspace(0.0, 1.0, n)[None]                     # from it to the button
        apex_u, apex_v = 0.42, 0.60
        bow = np.sin(np.pi * (t - 0.16) / 0.825)
        u = 0.004 + (apex_u - 0.004) * q * (0.12 + 0.88 * bow ** 0.8)
        v = t + (apex_v - t) * q * 0.72
        if s < 0:
            u = 1.0 - u
        A = np.stack(np.broadcast_arrays(u, v), -1)
        plate("turn%d" % si, P, False, A, 0.009, 0.003, "lining", bones, W, flip=True, sm=3.0, dens=1.0, turn=True)
        a = around(P, np.array([0.40 if s > 0 else 0.60]), np.array([0.59]))[0]
        N = -normals(smooth(P, 2, 2))
        nn = unit(around(N, np.array([0.40 if s > 0 else 0.60]), np.array([0.59]))[0])
        pt = At(255).turned("tbtn%d" % si, a + nn * 0.012, nn, [(0.013, 0.0), (0.013, 0.004), (0.009, 0.0065), (0.0, 0.007)], "brass", 10)
        w = around(W, np.array([0.40 if s > 0 else 0.60]), np.array([0.59]))[0]
        pt.bones, pt.W = bones, np.broadcast_to(w, pt.P.shape[:2] + (len(w),)).copy()


def trims():
    """Edges and repairs on mantle and hood."""
    H = SHEETS["hood"]
    N = -normals(H)
    # leather edge of the hood, rolled
    line = H[0] + np.array([0, 0, 0.002], F)
    t, a, b = frames(line)
    an = np.linspace(0, 2 * np.pi, 9)
    P = line[:, None] + (a[:, None] * np.cos(an)[None, :, None] + b[:, None] * np.sin(an)[None, :, None]) * 0.0155
    n = normals(P, True)
    f = (n[len(n) // 2] * (P[len(P) // 2] - line[len(P) // 2])).sum() < 0
    add(Patch("hoodrim", P, "leather", (29, 8), [HEAD], None, True, f, trim=True))
    M_ = SHEETS["mantle"]
    bones, W = weights_of("mantle")
    per_u, per_v = 1.9, 0.33
    # a big darker patch on his right shoulder, a smaller one behind on the left
    for nm, u0, v0, w, h, r, mat in (("patch0", 0.545, 0.60, 0.115, 0.10, 0.25, "patch_a"), ("patch1", 0.12, 0.68, 0.08, 0.075, -0.2, "patch_b")):
        x, y = np.meshgrid(np.linspace(-0.5, 0.5, 9), np.linspace(-0.5, 0.5, 8), indexing="xy")
        x, y = x * w, y * h
        c, s = np.cos(r), np.sin(r)
        A = np.stack([u0 + (x * c - y * s) / per_u, v0 + (x * s + y * c) / per_v], -1)
        plate(nm, M_, True, A, 0.0062, 0.0025, mat, bones, W, flip=True, sm=1.2, patch=True)


def rig():
    """Without armour: leather chest rig with three magazines and the counter."""
    T = SHEETS["torso"]
    at = At(CHEST)
    z = 0.157
    for i, x in enumerate((-0.098, -0.012, 0.074)):
        ry = -x * 190
        zz = z - x * x * 2.6
        c = at.sub((x, 1.098, zz), rot(-3, -ry * 1.0, 0))
        c.box("mag%d" % i, (0, 0, 0), (0.074, 0.135, 0.046), "canvasd", 0.011, None, 0.006, 6, "", 0.0016, 10 + i)
        k = np.linspace(-0.5, 0.5, 5)
        rows = [np.stack([k * 0.08, np.full(5, y), np.full(5, zq) - (np.abs(k) * 2) ** 3 * 0.004], -1) for y, zq in ((0.055, -0.026), (0.073, -0.018), (0.078, 0.004), (0.072, 0.024), (0.05, 0.033), (0.018, 0.034))]
        c.sheet("mflap%d" % i, np.stack(rows).astype(F), "leather", 0.005)
        c.box("mtab%d" % i, (0, 0.008, 0.033), (0.02, 0.05, 0.005), "leather", 0.002)
        c.turned("mbtn%d" % i, (0, -0.004, 0.0355), (0, 0, 1), [(0.0075, 0.0), (0.0075, 0.003), (0.005, 0.0045), (0.0, 0.005)], "brass", 8)
    at.band("rigtop", [(-0.165, 1.17, 0.085), (-0.1, 1.165, 0.142), (0.0, 1.162, 0.158), (0.1, 1.165, 0.142), (0.165, 1.17, 0.085)], [(-0.8, 0, 0.6), (-0.2, 0, 1), (0.2, 0, 1), (0.8, 0, 0.6)], 0.03, 0.006, "leather", 17)
    at.band("rigbot", [(-0.165, 1.045, 0.085), (-0.1, 1.042, 0.142), (0.0, 1.04, 0.158), (0.1, 1.042, 0.142), (0.165, 1.045, 0.085)], [(-0.8, 0, 0.6), (-0.2, 0, 1), (0.2, 0, 1), (0.8, 0, 0.6)], 0.028, 0.006, "leather", 17)
    for s in (1, -1):
        at.band("rigside%d" % s, [(s * 0.165, 1.168, 0.085), (s * 0.208, 1.165, 0.02), (s * 0.2, 1.16, -0.06), (s * 0.12, 1.16, -0.14), (0.0, 1.16, -0.168)], [(s * 0.8, 0, 0.6), (s, 0, 0), (s * 0.9, 0, -0.4), (s * 0.5, 0, -0.85), (0, 0, -1)], 0.03, 0.005, "leather", 17)


def counter(x=0.128, y=1.185, z=0.166):
    """Geiger counter high on the left of the chest, its dial turned up so that he can read it."""
    at = At(CHEST, (x, y, z), rot(-38, 26, 0))
    at.box("gbox", (0, 0, 0), (0.07, 0.1, 0.04), "gcase", 0.008, None, 0.0, 4, "Z")
    at.box("gface", (0, 0, 0.0185), (0.066, 0.096, 0.006), "gcase", 0.003)
    at.box("gdial", (0, 0.017, 0.0215), (0.05, 0.04, 0.004), "dial", 0.0015, None, 0.0, 4, "z")
    at.turned("gknob", (0.016, -0.028, 0.021), (0, 0, 1), [(0.0095, 0.0), (0.0095, 0.008), (0.007, 0.01), (0.0, 0.0105)], "plastic", 10)
    at.turned("glamp", (-0.016, -0.028, 0.021), (0, 0, 1), [(0.005, 0.0), (0.005, 0.004), (0.003, 0.007), (0.0, 0.008)], "redlamp", 8)
    at.tube("gwire", [(0.0, -0.05, 0.0), (0.004, -0.075, 0.01), (0.02, -0.092, 0.006), (0.04, -0.085, -0.02), (0.05, -0.05, -0.045)], 0.0042, "plastic", 12, 5)


def scarf_ends():
    """Two long loose ends trailing from the back of his neck, fringed; they hang on chains of bones."""
    for e, (x0, ln, w, z0, yaw) in enumerate(((0.070, 0.66, 0.105, -0.104, -8.0), (-0.025, 0.54, 0.095, -0.118, 7.0))):
        n, m = 9, 33
        top = np.array([x0, 1.485, z0], F)
        v = np.linspace(0, 1, m)
        b = body_solid(coat=0.042)
        b.ell((0, 1.28, -0.02), (0.24, 0.25, 0.215))      # the mantle on his back: the ends lie outside it
        X = np.zeros((m, n, 3), F)
        a = np.linspace(-0.5, 0.5, n)
        R = rot(0, yaw, 0)
        for i, q in enumerate(v):
            ww = w * (0.55 + 0.45 * ss(0, 0.3, q))
            row = np.stack([a * ww, np.full(n, -q * ln), np.cos(a * 9.0) * 0.012 * (1 - 0.5 * q) - 0.075 * q - 0.03 * q * q], -1)
            X[i] = row @ R.T + top
        pat = np.stack(np.broadcast_arrays(a[None] * w, -v[:, None] * ln), -1)
        ms = np.ones((m, n))
        ms[0] = 0
        c = Cloth(X, np.ones((m, n - 1)), np.ones((m - 1, n)), mass=ms, bend=0.05, gap=0.008 + 0.012 * (1 - e)).cut_from(pat)
        c.tether = [(0, 1.0)]
        P = sew("scarfend%d" % e, c, b, [400, 250])
        for k in range(SCARF_N):
            NODES[B_SCARF + e * SCARF_N + k] = P[int(round((k + 1) / SCARF_N * (P.shape[0] - 1)))].mean(0)
        NODES[1000 + B_SCARF + e * SCARF_N] = P[0].mean(0)
        vv = np.linspace(0, 1, P.shape[0]) * SCARF_N
        W = np.zeros(P.shape[:2] + (1 + SCARF_N,), F)
        for k in range(SCARF_N + 1):
            W[..., k] = np.clip(1 - np.abs(vv - k), 0, 1)[:, None]
        # fringe
        low, wl = P[-1], W[-1]
        dn = unit(P[-1] - P[-6])
        for k in range(7):
            f = (k + 0.5) / 7 * (P.shape[1] - 1)
            i = int(f)
            a = low[i] + (low[i + 1] - low[i]) * (f - i)
            d = dn[i]
            rng = np.random.default_rng(90 + 10 * e + k)
            sw = np.array([rng.uniform(-0.2, 0.2), 0, rng.uniform(-0.12, 0.12)], F)
            at = At(255).tube("fringe%d_%d" % (e, k), [a - d * 0.006, a + d * 0.018 + sw * 0.01, a + d * (0.036 + 0.012 * rng.random()) + sw * 0.05], [0.0070, 0.0064, 0.0010], "wool", 3, 5, False, False, up=(0, 0, 1))
            at.bones, at.W = [CHEST] + [B_SCARF + e * SCARF_N + q for q in range(SCARF_N)], np.broadcast_to(wl[i], at.P.shape[:2] + (wl.shape[1],)).copy()
        fl = normals(P)[4, 4, 2] < 0
        two_sided("scend%d" % e, P, "wool", "wool", (17, 7), [CHEST] + [B_SCARF + e * SCARF_N + k for k in range(SCARF_N)], W, 0.009, flip=fl, edges=("v1", "u0", "u1"), dens_in=0.6, fringe=True, along_v=True)


# ------------------------------------------------------------------ packs
def bedroll(at, c, ln, r, R=None, straps=(-0.13, 0.13), seed=0):
    """Orange tarp round a blanket, strapped twice; the ends show how it is rolled."""
    b = at.sub(c, R)
    n, m = 33, 33
    x = np.linspace(-1, 1, n)
    an = np.linspace(0, 2 * np.pi, m)
    Xx, A = np.meshgrid(x, an, indexing="ij")
    rr = np.full_like(Xx, r)
    for q in straps:
        rr -= r * 0.10 * np.exp(-((Xx * ln * 0.5 - q) / 0.022) ** 2)
    rr *= 1 - 0.07 * np.abs(Xx) ** 6
    # wrinkles that start at the straps, the loose edge of the tarp
    p = np.stack([Xx * ln * 4.0, np.cos(A) * 1.5 + seed, np.sin(A) * 1.5], -1)
    rr += fbm(p, 3, 5 + seed) * 0.006
    rr += 0.0045 * ss(0.0, 0.05, (A - 1.0) % (2 * np.pi) / (2 * np.pi)) - 0.0022
    sag = -0.010 * np.abs(Xx) ** 2.0
    P = np.stack([Xx * ln * 0.5, np.sin(A) * rr + sag, -np.cos(A) * rr], -1)
    e0, e1 = P[0], P[-1]
    c0, c1 = e0.mean(0), e1.mean(0)
    ends = lambda e, c_, s: [c_ + (e - c_) * k + np.array([s * q, 0, 0]) for k, q in ((0.93, 0.004), (0.6, 0.001), (0.25, 0.004), (0.0, 0.004))]
    P = np.stack(ends(e0, c0, -1)[::-1] + list(P) + ends(e1, c1, 1))
    N = normals(P, True)
    fl = (N[16, 4] * (P[16, 4] - P[16].mean(0))).sum() < 0
    pt = b.put("roll", P, "tarp", None, None, True, fl, ends=4, straps=straps)
    pt.rc = np.concatenate([np.arange(4), np.linspace(4, 4 + n - 1, 17), np.arange(4 + n, 8 + n)]).astype(float), np.linspace(0, m - 1, 23)
    pt.lo = len(pt.rc[0]), len(pt.rc[1])
    for i, q in enumerate(straps):
        rs = r * 0.93 + 0.004
        pts = [(q + 0.003 * np.sin(g * 2), np.sin(g) * rs - 0.010 * (2 * q / ln) ** 2, -np.cos(g) * rs) for g in np.linspace(0, 2 * np.pi, 19)]
        b.band("rollstrap%d" % i, pts, [(0, np.sin(g), -np.cos(g)) for g in np.linspace(0, 2 * np.pi, 19)], 0.026, 0.0055, "leather", 21)
        b.box("rollbuckle%d" % i, (q, np.sin(2.3) * rs, -np.cos(2.3) * rs), (0.034, 0.03, 0.008), "brass", 0.003, rot(-np.degrees(2.3) + 90 + 90, 0, 0))


def pack_straps(at, zb, yt, yb, x=0.105):
    """Shoulder straps over the mantle."""
    M_ = SHEETS["mantle"]
    for s in (1, -1):
        # on the cloth from behind over the shoulder to the front
        N = -normals(M_, True)
        sm = close(smooth(M_[:, :-1], 3, 3, True))
        pts, nn = [], []
        for zq in np.linspace(zb + 0.035, 0.112, 12):
            # the highest point of the cloth near this x and z
            d = np.hypot(sm[..., 0] - s * (x + 0.012 * np.cos(zq * 9)), sm[..., 2] - zq)
            k = np.unravel_index(np.argsort(d, None)[:6], d.shape)
            y = M_[k][:, 1].max()
            nk = unit(N[k].mean(0))
            pts.append((s * (x + 0.012 * np.cos(zq * 9)), y + 0.011, zq))
            nn.append(nk * np.array([0.4, 1, 1]))
        pts = [(s * x * 0.95, yt, zb)] + pts
        nn = [np.array([0, 0.7, -0.7])] + nn
        p = np.array(pts, F)
        p[2:-1] = (p[1:-2] + p[2:-1] * 2 + p[3:]) / 4
        p[2:-1, 1] = np.maximum(p[2:-1, 1], np.array(pts, F)[2:-1, 1] - 0.002)
        low = [(s * (x + 0.026), 1.30, 0.158), (s * (x + 0.045), 1.22, 0.135), (s * 0.196, 1.12, 0.07), (s * 0.205, yb + 0.05, -0.03), (s * 0.15, yb, zb)]
        at.band("strap%d" % s, list(p) + low, list(nn) + [(s * 0.25, 0.1, 1), (s * 0.55, 0, 0.8), (s * 0.9, 0, 0.4), (s, 0, -0.1), (s * 0.7, 0, -0.7)],
                [0.05, 0.052, 0.052, 0.052, 0.05, 0.044, 0.034, 0.03, 0.03], 0.011, "webbing", 28, pad=True)
        at.box("sbuckle%d" % s, (s * (x + 0.029), 1.287, 0.166), (0.044, 0.036, 0.012), "brass", 0.004, rot(-12, s * 18, 0))


def mug(at, c, b):
    """Enamel mug on a hook (dangles)."""
    NODES[b] = np.array(c, F)
    h = At(b, c, None, at.layer)
    h.turned("mug", (0, -0.085, 0), (0, 1, 0), [(0.0, 0.0), (0.032, 0.0), (0.036, 0.004), (0.039, 0.066), (0.041, 0.069), (0.038, 0.069), (0.035, 0.064), (0.032, 0.008), (0.0, 0.007)], "enamel", 16)
    h.tube("mugear", [(0.037, -0.03, 0), (0.06, -0.034, 0), (0.063, -0.052, 0), (0.054, -0.07, 0), (0.037, -0.074, 0)], 0.0048, "enamel", 10, 6)
    h.tube("mughook", [(0, 0.006, 0), (0.02, -0.004, 0), (0.05, -0.03, 0)], 0.003, "alu", 6, 5)


def lantern(at, c, b):
    """Small storm lantern (dangles), its wick burns low."""
    NODES[b] = np.array(c, F)
    h = At(b, c, None, at.layer)
    h.turned("lbase", (0, -0.165, 0), (0, 1, 0), [(0.0, 0.0), (0.035, 0.0), (0.038, 0.004), (0.038, 0.026), (0.033, 0.033), (0.022, 0.036), (0.0, 0.036)], "redpaint", 14)
    h.turned("lglass", (0, -0.13, 0), (0, 1, 0), [(0.02, 0.0), (0.028, 0.014), (0.0295, 0.028), (0.024, 0.046), (0.019, 0.054)], "lampglass", 14)
    h.turned("ltop", (0, -0.077, 0), (0, 1, 0), [(0.022, 0.0), (0.031, 0.002), (0.031, 0.007), (0.018, 0.014), (0.018, 0.026), (0.024, 0.029), (0.021, 0.034), (0.0, 0.037)], "redpaint", 14)
    for s in (1, -1):
        h.tube("lside%d" % s, [(s * 0.034, -0.14, 0), (s * 0.042, -0.115, 0), (s * 0.04, -0.085, 0), (s * 0.026, -0.072, 0)], 0.0036, "redpaint", 9, 5)
    h.tube("lbail", [(0.037, -0.095, 0), (0.034, -0.045, 0), (0.014, -0.008, 0), (0, 0.0, 0), (-0.014, -0.008, 0), (-0.034, -0.045, 0), (-0.037, -0.095, 0)], 0.0026, "alu", 19, 5)


def pack_big():
    at = At(CHEST)
    z = -0.180                         # the frame lies here
    for s in (1, -1):
        at.tube("frame%d" % s, [(s * 0.15, 0.905, z - 0.02), (s * 0.152, 0.93, z), (s * 0.156, 1.2, z), (s * 0.15, 1.45, z), (s * 0.142, 1.56, z - 0.012), (s * 0.135, 1.6, z - 0.04)], 0.0105, "alu", 16, 7)
    for y in (0.95, 1.16, 1.4):
        at.tube("cross%d" % int(y * 100), [(-0.152, y, z), (0.152, y, z)], 0.0075, "alu", 2, 7, True, False)
    at.tube("shelf", [(-0.15, 0.915, z - 0.01), (-0.15, 0.905, z - 0.17), (0.15, 0.905, z - 0.17), (0.15, 0.915, z - 0.01)], 0.009, "alu", 4, 7, True, False)
    sack = at.sub((0, 1.16, z - 0.108), rot(2, 0, 0))
    sack.box("sack", (0, 0, 0), (0.315, 0.40, 0.18), "packc", 0.035, None, 0.026, 9, "", 0.005, 21, dens=0.9)
    # lid that hangs over the back with two straps
    k = np.linspace(-0.5, 0.5, 13)
    rows = []
    for y, zq, w in ((0.195, 0.098, 0.31), (0.222, 0.07, 0.325), (0.236, 0.0, 0.335), (0.228, -0.07, 0.34), (0.2, -0.112, 0.342), (0.14, -0.132, 0.34), (0.07, -0.138, 0.334), (0.045, -0.139, 0.326)):
        rows.append(np.stack([k * w, y - (np.abs(k) * 2) ** 2.6 * 0.02 + 0.004 * np.sin(k * 23 + y * 40), zq + (np.abs(k) * 2) ** 4 * 0.014 * (1 if zq < 0 else 0)], -1))
    sack.sheet("lid", np.stack(rows).astype(F), "packl", 0.007, dens=0.9)
    sack.box("pocket", (0, -0.085, -0.128), (0.2, 0.17, 0.06), "packc", 0.02, None, 0.012, 7, "Z", 0.003, 31)
    rows = [np.stack([np.linspace(-0.5, 0.5, 9) * w, np.full(9, y), np.full(9, zq) + (np.abs(np.linspace(-1, 1, 9))) ** 4 * 0.006], -1) for y, zq, w in ((0.0, -0.1, 0.205), (0.012, -0.13, 0.212), (0.004, -0.158, 0.214), (-0.03, -0.168, 0.212), (-0.062, -0.17, 0.206))]
    sack.sheet("pflap", np.stack(rows).astype(F), "packl", 0.006)
    sack.band("ptab", [(0, -0.05, -0.172), (0, -0.09, -0.178), (0, -0.12, -0.176)], (0, 0, -1), 0.022, 0.005, "leather", 6)
    sack.box("pbuckle", (0, -0.088, -0.181), (0.03, 0.024, 0.006), "brass", 0.0025)
    for s in (1, -1):
        sack.band("lstrap%d" % s, [(s * 0.1, 0.215, 0.09), (s * 0.102, 0.243, 0.0), (s * 0.104, 0.212, -0.116), (s * 0.104, 0.1, -0.146), (s * 0.104, -0.02, -0.146), (s * 0.104, -0.16, -0.13), (s * 0.1, -0.205, -0.08)], [(0, 1, 0.4), (0, 1, 0), (0, 0.5, -0.9), (0, 0, -1), (0, 0, -1), (0, -0.3, -1), (0, -0.9, -0.5)], 0.026, 0.0055, "leather", 20)
        sack.box("lbuckle%d" % s, (s * 0.104, 0.045, -0.1505), (0.038, 0.034, 0.008), "brass", 0.003)
        sp = sack.sub((s * 0.182, -0.065, 0.0))
        sp.box("side%d" % s, (0, 0, 0), (0.07, 0.21, 0.13), "packc", 0.02, None, 0.01, 6, "", 0.003, 40 + s)
        rows = [np.stack([np.full(7, x) , np.full(7, y), np.linspace(-0.5, 0.5, 7) * w], -1) for x, y, w in ((-s * 0.03, 0.112, 0.136), (s * 0.0, 0.123, 0.144), (s * 0.035, 0.116, 0.148), (s * 0.052, 0.082, 0.146), (s * 0.054, 0.045, 0.136))]
        sp.sheet("sflap%d" % s, np.stack(rows).astype(F), "packl", 0.006, (s * 1.0, 1.0, 0))
    # hand axe on his right side of the pack, head up
    ax = sack.sub((-0.232, -0.01, -0.02), rot(0, 0, -4))
    ax.tube("helve", [(0, -0.225, 0.012), (0, -0.19, 0.004), (0, -0.05, 0.0), (0, 0.12, -0.004), (0, 0.215, -0.002)], [0.016, 0.0125, 0.012, 0.012, 0.0125], "axewood", 14, 8, True, squash=0.66, up=(1, 0, 0))
    k = np.array([[0.028, 0.205], [0.03, 0.165], [-0.02, 0.158], [-0.062, 0.142], [-0.084, 0.135], [-0.092, 0.178], [-0.084, 0.226], [-0.058, 0.213], [-0.015, 0.208], [0.028, 0.205]], F)
    th = np.array([0.013, 0.013, 0.013, 0.008, 0.001, 0.001, 0.001, 0.008, 0.013, 0.013], F)
    P = np.stack([np.stack([sg * th * q, k[:, 1] * 1.0 + (0 if abs(q) > 0.1 else 0.0), k[:, 0]], -1) if q else np.stack([np.full(10, sg * 0.013), np.full(10, 0.182), np.full(10, -0.01)], -1) for sg, q in ((-1, 0), (-1, 1.0), (1, 1.0), (1, 0))]).astype(F)
    n = normals(P, True)
    f = (n[2] * np.array([0, 1, 0])).sum() < 0
    ax.put("axehead", P, "steel", None, None, True, n[1, 0, 0] > 0)
    ax.band("axeloop", [(np.cos(g) * 0.02 , 0.06, -np.sin(g) * 0.017) for g in np.linspace(0, 2 * np.pi, 11)], [(np.cos(g), 0, -np.sin(g)) for g in np.linspace(0, 2 * np.pi, 11)], 0.02, 0.004, "leather", 13)
    ax.band("axeloop2", [(np.cos(g) * 0.02 , -0.13, -np.sin(g) * 0.017) for g in np.linspace(0, 2 * np.pi, 11)], [(np.cos(g), 0, -np.sin(g)) for g in np.linspace(0, 2 * np.pi, 11)], 0.02, 0.004, "leather", 13)
    # coil of rope on the other side
    rp = sack.sub((0.235, 0.035, 0.0), rot(0, 0, 3))
    for i in range(4):
        a = 0.062 + 0.004 * (i % 2)
        rp.tube("rope%d" % i, [(0.006 + 0.0105 * (i - 1) + 0.004 * np.sin(g * 3 + i), np.sin(g) * a * 1.5 - 0.005 * i, np.cos(g) * a) for g in np.linspace(0, 2 * np.pi, 19)], 0.0092, "rope", 21, 6, False)
    rp.band("ropetie", [(np.cos(g) * 0.03 + 0.012, 0.088 + np.sin(g) * 0.016, 0) for g in np.linspace(0, 2 * np.pi, 11)], [(np.cos(g), np.sin(g), 0) for g in np.linspace(0, 2 * np.pi, 11)], 0.03, 0.005, "rope", 13)
    bedroll(at, (0, 1.505, z - 0.095), 0.52, 0.082, rot(0, 0, 2.5))
    pack_straps(at, z + 0.005, 1.45, 0.98)
    mug(at, (-0.118, 0.893, z - 0.19), B_HANG + 0)
    lantern(at, (0.128, 0.893, z - 0.19), B_HANG + 1)


# ------------------------------------------------------------------ smaller loads
def clothes_z(x, y, back=False, r=0.022):
    """How far mantle and coat stand out at (x, y), in front or behind."""
    z = []
    for nm in ("mantle", "torso"):
        P = SHEETS[nm].reshape(-1, 3)
        k = (np.abs(P[:, 0] - x) < r) & (np.abs(P[:, 1] - y) < r) & ((P[:, 2] < 0) if back else (P[:, 2] > 0))
        if k.any():
            z.append(np.abs(P[k, 2]).max())
    return max(z) if z else 0.12


def cloth_top(x, z, r=0.02):
    """Height of the mantle over (x, z) and its normal there."""
    G = SHEETS["mantle"]
    N = -normals(G, True)
    d = np.hypot(G[..., 0] - x, G[..., 2] - z)
    k = np.unravel_index(np.argsort(d, None)[:8], d.shape)
    return G[k][:, 1].max(), unit(N[k].mean(0))


def over_shoulder(at, name, s, x, z0, y0, z1, y1, width, thick, mat, lift=0.004, **o):
    """Band from behind over the mantle to the front; s: side."""
    p, nn = [(s * x, y0, z0)], [(0, 0.5, -0.8)]
    zz = np.linspace(min(z0 + 0.04, -0.05), max(z1 - 0.045, 0.05), 8)
    for z in zz:
        y, n = cloth_top(s * x, z)
        p.append((s * x, y + lift + thick * 0.5, z)); nn.append(n * np.array([0.5, 1, 1]))
    p.append((s * x, y1, z1)); nn.append((0, 0.4, 0.9))
    q = np.array(p, F)
    q[2:-2, 1] = np.maximum((q[1:-3, 1] + 2 * q[2:-2, 1] + q[3:-1, 1]) / 4, q[2:-2, 1])
    at.band(name, list(q), nn, width, thick, mat, 20, **o)


def pack_small():
    """A day pack close to the back, the roll on its top."""
    at = At(CHEST)
    z = -0.166
    sack = at.sub((0, 1.17, z - 0.072), rot(3, 0, 0))
    sack.box("sack", (0, 0, 0), (0.27, 0.31, 0.12), "packc", 0.032, None, 0.02, 8, "", 0.004, 22)
    k = np.linspace(-0.5, 0.5, 11)
    rows = []
    for y, zq, w in ((0.15, 0.062, 0.262), (0.17, 0.04, 0.276), (0.178, -0.01, 0.284), (0.166, -0.06, 0.288), (0.13, -0.088, 0.286), (0.07, -0.097, 0.28), (0.02, -0.099, 0.272)):
        rows.append(np.stack([k * w, y - (np.abs(k) * 2) ** 2.6 * 0.016 + 0.003 * np.sin(k * 23 + y * 40), zq + (np.abs(k) * 2) ** 4 * 0.012 * (1 if zq < 0 else 0)], -1))
    sack.sheet("lid", np.stack(rows).astype(F), "packl", 0.007)
    sack.box("bottom", (0, -0.135, -0.002), (0.282, 0.06, 0.136), "leather", 0.024, None, 0.006, 6, "", 0.002, 12)
    sack.box("pocket", (0, -0.055, -0.086), (0.17, 0.1, 0.04), "packc", 0.016, None, 0.009, 6, "Z", 0.002, 32)
    for s in (1, -1):
        sack.band("lstrap%d" % s, [(s * 0.075, 0.172, 0.04), (s * 0.077, 0.186, -0.02), (s * 0.078, 0.14, -0.096), (s * 0.078, 0.05, -0.109), (s * 0.078, -0.03, -0.112)], [(0, 1, 0.3), (0, 1, -0.2), (0, 0.5, -0.9), (0, 0, -1), (0, 0, -1)], 0.024, 0.0055, "leather", 18)
        sack.box("lbuckle%d" % s, (s * 0.078, 0.02, -0.1135), (0.035, 0.03, 0.008), "brass", 0.003)
    bedroll(at, (0, 1.425, z - 0.070), 0.46, 0.072, rot(0, 0, -2.5), (-0.1, 0.1), 3)
    pack_straps(at, z + 0.004, 1.35, 1.04, 0.1)
    lantern(at, (0.145, 1.10, z - 0.075), B_HANG + 2)


def pack_none():
    """Nothing but the roll, slung across the back on a rope."""
    at = At(CHEST)
    tilt = 20.0
    c = np.array([0.0, 1.335, -clothes_z(0, 1.33, True) - 0.066], F)
    bedroll(at, c, 0.48, 0.072, rot(0, 0, tilt), (-0.135, 0.135), 5)
    a = np.radians(tilt)
    hi = c + np.array([np.cos(a), np.sin(a), 0]) * 0.2
    lo = c - np.array([np.cos(a), np.sin(a), 0]) * 0.2
    pts, nn = [hi + np.array([0, 0.03, 0.03])], [(0.2, 0.6, -0.6)]
    for z in np.linspace(-0.07, 0.07, 6):
        y, n = cloth_top(0.135, z)
        pts.append((0.135, y + 0.009, z)); nn.append(n)
    for x, y in ((0.10, 1.35), (0.04, 1.26), (-0.04, 1.17), (-0.11, 1.09)):
        pts.append((x, y, clothes_z(x, y) + 0.010)); nn.append((x * 2, 0.15, 1))
    pts += [(-0.195, 1.04, 0.04), (-0.2, 1.06, -0.06), (-0.15, 1.18, -0.15), lo + np.array([0.02, -0.02, 0.03])]
    nn += [(-1, 0, 0.3), (-1, 0, -0.3), (-0.6, 0, -0.8), (-0.3, -0.3, -0.8)]
    at.band("sling", pts, nn, 0.036, 0.008, "webbing", 44)
    at.box("slingbuckle", (0.04, 1.26, clothes_z(0.04, 1.26) + 0.018), (0.05, 0.042, 0.01), "brass", 0.004, rot(-6, 4, 42))


# ------------------------------------------------------------------ armour, worn over the mantle
def panel(at, name, w0, w1, y0, y1, z, mat, thick, n=(11, 11), bend=2.4, back=False, cut=0.0, belly=0.0, **o):
    """Curved stiff panel: w0, w1 its width below and above, z how far it stands out in the middle; cut: rounded corners on top."""
    t = np.linspace(0, 1, n[0])
    k = np.linspace(-0.5, 0.5, n[1])
    w = w0 + (w1 - w0) * ss(0.35, 0.95, t)
    X = k[None] * w[:, None]
    Y = np.repeat((y0 + (y1 - y0) * t)[:, None], n[1], 1) - cut * (np.abs(k[None]) * 2) ** 3 * ss(0.7, 1, t)[:, None]
    Z = z + belly * np.sin(np.pi * t)[:, None] - bend * X * X
    P = np.stack([X, Y, Z], -1).astype(F)
    if back:
        P = P * np.array([-1, 1, -1], F)
    return at.sheet(name, P, mat, thick, (0, 0, -1.0 if back else 1.0), **o)


def vest_frame(mat, front, backz, w0, w1, y0, y1, thick, strap=0.052, side=0.1):
    """Front, back, shoulder straps and side bands of a vest."""
    at = At(CHEST)
    panel(at, "vfront", w0, w1, y0, y1, front, mat, thick, cut=0.012, vest="front", belly=0.006)
    panel(at, "vback", w0 * 0.96, w1, y0, y1 + 0.01, backz, mat, thick * 0.7, back=True, cut=0.012, vest="back")
    for s in (1, -1):
        over_shoulder(at, "vstrap%d" % s, s, w1 * 0.36, -backz + 0.004, y1 - 0.005, front - thick * 0.2 - 2.4 * (w1 * 0.36) ** 2, y1 - 0.03, strap, 0.016, mat, 0.004, vest="strap")
        f, b = front - thick * 0.6 - 2.4 * (w0 / 2) ** 2, backz - thick * 0.5 - 2.4 * (w0 / 2) ** 2
        for j, y in enumerate((y0 + 0.035, y0 + 0.085)[:2 if side > 0.06 else 1]):
            at.band("vside%d%d" % (s, j), [(s * w0 * 0.46, y, f), (s * 0.196, y, f * 0.62), (s * 0.209, y, 0.0), (s * 0.196, y, -b * 0.62), (s * w0 * 0.45, y, -b)], [(s * 0.4, 0, 1), (s * 0.9, 0, 0.5), (s, 0, 0), (s * 0.9, 0, -0.5), (s * 0.4, 0, -1)], 0.042, 0.011, mat, 13, vest="side")
    return at


def shoulder(name, s, mat, plates, w=0.17, r=0.105, **o):
    """Armour over the shoulder: bent plates one below the other; half on the arm, half on the chest."""
    A, E = POSE.T[ARM_L if s > 0 else ARM_R], POSE.T[FORE_L if s > 0 else FORE_R]
    d = unit(E - A)
    up = unit(np.array([0.35 * s, 1, 0], F) - d * (d @ np.array([0.35 * s, 1, 0], F)))
    sd = np.cross(d, up)
    for j in range(plates):
        n, m = 11, 7
        a = np.linspace(-1.25, 1.25, n)
        t = np.linspace(0, 1, m)
        y0, ln = -0.035 + j * 0.062, 0.088 if j else 0.10
        rr = r - 0.006 * j
        P = np.zeros((m, n, 3), F)
        for i, q in enumerate(t):
            R = rr + 0.012 * np.sin(np.pi * q * 0.9) + (0.010 * (1 - q) ** 3 * -1 if j == 0 else 0) + 0.006 * q
            c = A + d * (y0 + ln * q) + up * 0.004
            P[i] = c + (up[None] * np.cos(a)[:, None] + sd[None] * np.sin(a)[:, None]) * R + d[None] * (0.018 * (np.abs(a) / 1.25) ** 2 * (-1 if j == 0 else 0.4))[:, None]
        at = At(255)
        pt = at.sheet("%s%d" % (name, j), P, mat, 0.010, up, plate=j, **o)
        pt.bones = [CHEST, ARM_L if s > 0 else ARM_R]
        pt.W = np.broadcast_to(np.array([0.5 - 0.2 * j, 0.5 + 0.2 * j], F), pt.P.shape[:2] + (2,)).copy()


def front_at(x):
    return max(clothes_z(x * 0.5, y) for y in (1.1, 1.2, 1.3, 1.36))


def vest_light():
    """Grey soft vest with a zip, two pockets and the counter."""
    z = front_at(0.0) + 0.020
    at = vest_frame("vgrey", z, clothes_z(0, 1.3, True) + 0.012, 0.31, 0.225, 1.03, 1.395, 0.022)
    for s in (1, -1):
        pouch(at, "vpouch%d" % s, (s * 0.082, 1.088, z - 2.4 * 0.082 ** 2 + 0.022), (0.098, 0.085, 0.032), "vgrey", "vgrey", rot(0, s * 20, 0), "plastic", 3 + s)
    at.box("vzip", (0, 1.21, z + 0.006), (0.012, 0.35, 0.006), "plastic", 0.002)
    pouch(at, "vchest", (-0.072, 1.262, z - 2.4 * 0.072 ** 2 + 0.010), (0.078, 0.062, 0.02), "vgrey", "vgrey", rot(0, -17, 0), None, 7)
    counter(0.085, 1.262, z + 0.012)


def vest_heavy():
    """Thick green armour: collar, shoulder plates, apron, magazines. He counts something on it."""
    z = front_at(0.0) + 0.030
    at = vest_frame("vgreen", z, clothes_z(0, 1.3, True) + 0.018, 0.345, 0.25, 1.0, 1.415, 0.036, 0.062)
    panel(at, "vplate", 0.235, 0.195, 1.185, 1.395, z + 0.012, "vgreen", 0.016, (7, 7), cut=0.018, vest="tally")
    # collar, open in front
    a = np.linspace(-0.62, np.pi + 0.62, 25)
    rows = []
    for y, r in ((1.455, 0.150), (1.475, 0.158), (1.51, 0.164), (1.545, 0.166), (1.556, 0.158)):
        rows.append(np.stack([np.cos(a) * r, np.full(25, y) - 0.02 * np.sin(a) * (np.sin(a) < 0) - 0.018 * np.cos(a) ** 2, -np.sin(a) * r * 0.96 - 0.004], -1))
    P = np.stack(rows).astype(F)
    if (normals(P) * (P - np.array([0, 1.5, 0], F))).sum() < 0:
        P = P[:, ::-1]
    at.sheet("vcollar", P, "vgreen", 0.018, normals(P), vest="collar")
    for s in (1, -1):
        shoulder("vshould%d" % s, s, "vgreen", 2, vest="shoulder")
    for i, x in enumerate((-0.094, 0.0, 0.094)):
        c = at.sub((x, 1.083, z - 2.4 * x * x + 0.026), rot(0, x * 230, 0))
        c.box("vmag%d" % i, (0, 0, 0), (0.078, 0.125, 0.038), "vgreen", 0.011, None, 0.004, 6, "", 0.001, 60 + i)
        c.box("vmagtop%d" % i, (0, 0.066, 0.0), (0.056, 0.03, 0.022), "plastic", 0.005)
        c.band("vmagstrap%d" % i, [(0, 0.085, -0.01), (0, 0.086, 0.008), (0, 0.05, 0.0235), (0, -0.01, 0.0245)], [(0, 1, 0.2), (0, 0.8, 0.5), (0, 0, 1), (0, 0, 1)], 0.018, 0.004, "webbing", 9)
    # apron on the hips
    h = At(HIPS)
    panel(h, "vapron", 0.125, 0.185, 0.765, 0.975, 0.178, "vgreen", 0.02, (9, 9), 1.6, vest="apron", belly=0.010)
    counter(0.098, 1.275, z + 0.016)


def vest_plate():
    """Sand-coloured plate carrier of an officer: ceramic plates, magazines, radio, one big shoulder of striped steel."""
    z = front_at(0.0) + 0.028
    at = vest_frame("vsand", z, clothes_z(0, 1.3, True) + 0.016, 0.325, 0.235, 1.015, 1.405, 0.030, 0.056)
    panel(at, "vplate", 0.215, 0.17, 1.20, 1.385, z + 0.010, "ceramic", 0.014, (7, 7), cut=0.03, vest="ceramic")
    for i, x in enumerate((-0.092, -0.004, 0.084)):
        c = at.sub((x, 1.095, z - 2.4 * x * x + 0.026), rot(0, x * 230, 0))
        c.box("vmag%d" % i, (0, -0.005, 0), (0.074, 0.115, 0.036), "vsand", 0.010, None, 0.004, 6, "", 0.001, 70 + i)
        c.box("vmagtop%d" % i, (0, 0.072, -0.002), (0.054, 0.05, 0.024), "plastic", 0.005)
        c.box("vmagbase%d" % i, (0, 0.1, -0.002), (0.06, 0.012, 0.028), "plastic", 0.004)
    shoulder("vshouldl", 1, "stripes", 2, r=0.112, vest="shoulder")
    shoulder("vshouldr", -1, "vsand", 1, r=0.104, vest="shoulder")
    # radio high on the right, its aerial up past the hood
    r = at.sub((-0.112, 1.30, z - 0.004), rot(-4, -24, 0))
    r.box("radio", (0, 0, 0), (0.05, 0.105, 0.032), "plastic", 0.006)
    r.box("radiograte", (0, 0.022, 0.0165), (0.036, 0.034, 0.003), "gcase", 0.001)
    r.turned("radioknob", (0.012, 0.052, 0.0), (0, 1, 0), [(0.007, 0.0), (0.007, 0.012), (0.005, 0.014), (0.0, 0.0145)], "gcase", 8)
    r.tube("aerial", [(-0.014, 0.05, 0.0), (-0.016, 0.09, 0.0), (-0.024, 0.2, -0.004), (-0.04, 0.285, -0.012)], [0.0062, 0.0052, 0.0036, 0.0028], "plastic", 10, 6)
    # plate on the right thigh
    t = At(THIGH_R, (-0.1, 0.0, 0.0))
    a = np.linspace(-1.05, 1.05, 11) - 0.35
    P = np.stack([np.stack([np.sin(a) * rr, np.full(11, y) + 0.01 * np.cos((a + 0.35) * 2), np.cos(a) * rr], -1) for y, rr in ((0.615, 0.118), (0.64, 0.126), (0.70, 0.131), (0.76, 0.132), (0.80, 0.126))]).astype(F)
    t.sheet("vthigh", P, "stripes", 0.010, (0, 0, 1), vest="thigh")
    for y in (0.655, 0.765):
        t.band("vthstrap%d" % (y > 0.7), [(np.cos(g) * 0.112, y, -np.sin(g) * 0.116) for g in np.linspace(0, 2 * np.pi, 15)], [(np.cos(g), 0, -np.sin(g)) for g in np.linspace(0, 2 * np.pi, 15)], 0.024, 0.005, "webbing", 19)
    counter(0.095, 1.262, z + 0.014)


# ------------------------------------------------------------------ the protective suit
def haz_head():
    """Under the hood a full mask: one big amber window, a hose to the filter on his chest."""
    at = At(HEAD, (0, HY, 0))
    v = np.linspace(-np.pi / 2, np.pi / 2, 13)
    a = np.linspace(0, 2 * np.pi, 21)
    P = np.stack([np.cos(v)[:, None] * np.cos(a)[None] * 0.1, np.repeat(np.sin(v)[:, None] * 0.124, 21, 1), -np.cos(v)[:, None] * np.sin(a)[None] * 0.11], -1)
    at.put("skull", P, "rubber", None, None, True, dens=0.5)
    At(CHEST).tube("neck", [(0, 1.43, -0.01), (0, 1.53, -0.004), (0, 1.6, 0.0)], 0.062, "rubber", 4, 14, False)
    n, m = 19, 11
    q = np.linspace(-1, 1, n)
    w = np.linspace(-1, 1, m)
    Q, V = np.meshgrid(q, w, indexing="xy")
    sq = np.sqrt(np.clip(1 - 0.36 * V * V, 0, 1)), np.sqrt(np.clip(1 - 0.36 * Q * Q, 0, 1))
    az, el = Q * sq[0] * 1.02, V * sq[1] * 0.052 + 0.016
    shell = lambda r, e=0.0: np.stack([np.sin(az) * (0.101 + r), el, np.cos(az) * (0.112 + r) + 0.006 - 4.0 * (el - 0.016) ** 2], -1).astype(F)
    at.put("visor", shell(0.004), "visor", None, None)
    G = shell(0.004)
    ring_ = np.concatenate([G[0], G[1:, -1], G[-1, -2::-1], G[-2::-1, 0]])[::2]
    ring_ = np.concatenate([ring_[:-1], ring_[:1]])
    at.tube("vframe", list(ring_), 0.0105, "rubber", 45, 7, False, True, up=(0, 0, 1))
    P = np.stack([np.cos(v)[:, None] * np.cos(a)[None] * 0.064, np.repeat(np.sin(v)[:, None] * 0.054, 21, 1), -np.cos(v)[:, None] * np.sin(a)[None] * 0.058], -1).astype(F)
    k = ss(0.0, 0.06, P[..., 2])
    P[..., 2] += k * 0.012
    P[..., 0] *= 1.0 - 0.15 * ss(0.0, 0.055, P[..., 1])
    at.put("mask", P + np.array([0, -0.064, 0.076], F), "rubber", None, None, True, mask=True)
    at.turned("valve", (-0.034, -0.062, 0.128), unit(np.array([-0.6, -0.1, 0.8], F)), [(0.026, -0.006), (0.026, 0.008), (0.0235, 0.011), (0.018, 0.012), (0.0165, 0.017), (0.0, 0.018)], "plastic", 14)
    at.turned("hneck", (0.014, -0.086, 0.128), unit(np.array([0.22, -0.62, 0.75], F)), [(0.025, -0.01), (0.025, 0.018), (0.0225, 0.022), (0.0, 0.022)], "plastic", 14)
    # corrugated hose: from the mask down to the can
    end = np.array([0.0, 1.275, clothes_z(0.0, 1.27) + 0.05], F)
    s0 = np.array([0.019, HY - 0.097, 0.142], F)
    pts = [s0, s0 + np.array([0.01, -0.05, 0.045], F), np.array([0.034, 1.45, 0.214], F), np.array([0.03, 1.36, end[2] + 0.012], F), end + np.array([0.0, 0.028, 0.0], F), end]
    line = curve(pts, 45)
    rr = 0.0155 + 0.0032 * (np.arange(45) % 2)
    pt = At(255).tube("hose", list(line), list(rr), "rubber", 45, 9, False, False, up=(1, 0, 0))
    w = ss(0.1, 0.75, np.linspace(0, 1, pt.P.shape[0]))[:, None, None]
    pt.bones, pt.W = [HEAD, CHEST], np.broadcast_to(np.concatenate([1 - w, w], -1), pt.P.shape[:2] + (2,)).copy()
    c = At(CHEST, end + np.array([0, -0.052, 0.002], F))
    c.turned("hazcan", (0, -0.046, 0), (0, 1, 0), [(0.0, 0.0), (0.044, 0.0), (0.0465, 0.003), (0.0465, 0.012), (0.0435, 0.014), (0.0435, 0.066), (0.0465, 0.068), (0.0465, 0.077), (0.044, 0.081), (0.022, 0.084), (0.02, 0.094), (0.0, 0.095)], "filter", 18)
    c.band("canstrap", [(-0.16, 0.012, -0.06), (-0.075, 0.0, -0.028), (-0.048, -0.004, 0.012), (0.0, -0.005, 0.0475), (0.048, -0.004, 0.012), (0.075, 0.0, -0.028), (0.16, 0.012, -0.06)], [(-0.4, 0, 1), (-0.5, 0, 0.9), (-0.9, 0, 0.5), (0, 0, 1), (0.9, 0, 0.5), (0.5, 0, 0.9), (0.4, 0, 1)], 0.024, 0.005, "webbing", 21)


def haz_boots():
    boots(False)


# ------------------------------------------------------------------ everything
CORE = [belt, carried, kneepad, hands, scarf_wraps, scarf_ends]
COAT = [coat, sleeves, trousers, mantle, hood, boots, cuffs, head, turnback, trims]
HAZ = [coat, sleeves, trousers, mantle, hood, haz_boots, cuffs, haz_head, turnback, trims]
SWAP = {"coat": "hazcoat", "lining": "hazin", "canvas": "lead", "canvas_in": "lead_in", "trousers": "haztrousers", "boot": "hazboot", "linen": "tape", "patch_a": "tape", "patch_b": "tape"}
# layer, what it is made of, materials exchanged; what it lies on (for the shade in its corners)
LAYERS = [("coat", COAT, {}, ["core"]), ("core", CORE, {}, ["coat"]), ("rig", [rig, counter], {}, ["coat", "core"]),
          ("pack2", [pack_big], {}, ["coat", "core"]), ("pack1", [pack_small], {}, ["coat", "core"]), ("pack0", [pack_none], {}, ["coat", "core"]),
          ("vest_light", [vest_light], {}, ["coat", "core"]), ("vest_heavy", [vest_heavy], {}, ["coat", "core"]), ("vest_plate", [vest_plate], {}, ["coat", "core"]),
          ("haz", HAZ, SWAP, ["core"])]


def build(only=None):
    for name, fns, swap, _ in LAYERS:
        if only and name not in only:
            continue
        NOW["layer"], NOW["swap"] = name, swap
        for f in fns:
            f()
    return MODEL


if __name__ == "__main__":
    import hero_paint
    hero_paint.make(build(), M, NODES, {q[0]: q[3] for q in LAYERS})
