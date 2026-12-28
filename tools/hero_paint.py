"""Second half of tools/gen_hero.py: lays the sheets of the model out in one picture, reads shape and occlusion off the
fine sheets, and paints them. Everything is painted the way the game is drawn: clear flat colours, ink in the deep folds
and along the edges, light on the worn ridges.
"""
from hero_lib import *
from scipy.ndimage import distance_transform_edt

RES = 600.0                      # texels per metre
TW, TH = 2048, 4096


# ------------------------------------------------------------------ layout
def fractions(d):
    """Places 0..1 along a row of distances, none of them zero."""
    d = np.maximum(d, d.sum() * 1e-4 + 1e-7)
    s = np.concatenate([[0], np.cumsum(d)])
    return (s / s[-1]).astype(F)


class Tex:
    """One sheet in the picture: everything its painter may want to know, per texel."""

    def __init__(t, p):
        t.p, t.o, t.mat, t.name = p, p.o, p.mat, p.name
        P = p.P
        du = np.linalg.norm(np.diff(P, axis=1), axis=-1)
        dv = np.linalg.norm(np.diff(P, axis=0), axis=-1)
        t.U, t.V = fractions(du.mean(0)), fractions(dv.mean(1))
        t.W, t.H = float(np.percentile(du.sum(1), 85)), float(np.percentile(dv.sum(0), 60))
        k = RES * p.dens
        t.w, t.h = int(np.clip(round(t.W * k), 4, TW - 16)), int(np.clip(round(t.H * k), 4, TH - 16))
        t.pad = 8 if min(t.w, t.h) > 48 else 4 if min(t.w, t.h) > 12 else 3
        t.seed = int(hashlib.sha1(t.name.encode()).hexdigest()[:6], 16) % 9973

    def lo(t):
        """Vertices of the mesh: index places on the fine sheet and their spot in the rectangle (0..1)."""
        nv, nu = t.p.lo
        r, c = (np.linspace(0, t.p.P.shape[0] - 1, nv), np.linspace(0, t.p.P.shape[1] - 1, nu)) if t.p.rc is None else t.p.rc
        return r, c, np.interp(r, np.arange(len(t.V)), t.V), np.interp(c, np.arange(len(t.U)), t.U)

    def read(t, G, order=1):
        G = G if G.ndim == 3 else G[..., None]
        return np.stack([map_coordinates(G[..., k], t.at, order=order, mode="nearest") for k in range(G.shape[2])], -1).astype(F)

    def prepare(t):
        p = t.p
        fu, fv = (np.arange(t.w) + 0.5) / t.w, (np.arange(t.h) + 0.5) / t.h
        ci, ri = np.interp(fu, t.U, np.arange(len(t.U))), np.interp(fv, t.V, np.arange(len(t.V)))
        t.at = np.meshgrid(ri, ci, indexing="ij")
        t.fu, t.fv = np.broadcast_to(fu[None], (t.h, t.w)).astype(F), np.broadcast_to(fv[:, None], (t.h, t.w)).astype(F)
        t.u, t.v = t.fu * t.W, t.fv * t.H
        N = p.N if getattr(p, "N", None) is not None else p.normals()
        t.P, t.N = t.read(p.P), unit(t.read(N))
        # the coarse mesh: its normals and the directions of the picture on it
        r, c, v, u = t.lo()
        g = np.meshgrid(r, c, indexing="ij")
        L = np.stack([map_coordinates(p.P[..., k], g, order=1, mode="nearest") for k in range(3)], -1).astype(F)
        if getattr(p, "N", None) is not None and p.lo == p.P.shape[:2]:
            LN = p.N
        else:
            LN = normals(L, p.closed) * (-1 if p.flip else 1)
        t.L, t.LN, t.Lv, t.Lu = L, LN, v, u
        cc, rr = np.interp(fu, u, np.arange(len(u))), np.interp(fv, v, np.arange(len(v)))
        q = np.meshgrid(rr, cc, indexing="ij")
        rd = lambda G: np.stack([map_coordinates(G[..., k], q, order=1, mode="nearest") for k in range(3)], -1).astype(F)
        n = unit(rd(LN))
        # how far one texel goes on the coarse mesh, both ways (the shader finds the same from its derivatives)
        ic, ir = np.minimum(cc.astype(int), len(u) - 2), np.minimum(rr.astype(int), len(v) - 2)
        fc, fr = (cc - ic)[None, :, None].astype(F), (rr - ir)[:, None, None].astype(F)
        a, b, c_, d = L[ir][:, ic], L[ir][:, ic + 1], L[ir + 1][:, ic], L[ir + 1][:, ic + 1]
        t.n = n
        t.tu = ((b - a) * (1 - fr) + (d - c_) * fr) / np.maximum(np.diff(u)[ic] * t.w, 1e-6)[None, :, None].astype(F)
        t.tv = ((c_ - a) * (1 - fc) + (d - b) * fc) / np.maximum(np.diff(v)[ir] * t.h, 1e-6)[:, None, None].astype(F)
        # folds: how far the cloth stands out of its surroundings, in two sizes
        big = min(p.P.shape[:2]) > 14
        sg = -1 if p.flip else 1
        t.b1 = t.read(bulge(p.P, p.closed, 0.012) * sg)[..., 0] if big else np.zeros((t.h, t.w), F)
        t.b2 = t.read(bulge(p.P, p.closed, 0.035) * sg)[..., 0] if big else np.zeros((t.h, t.w), F)
        e = np.minimum(t.v, t.H - t.v)
        if not p.closed:
            e = np.minimum(e, np.minimum(t.u, t.W - t.u))
        t.e = e.astype(F)
        # texel size in metres (what is drawn in lines must not be thinner)
        t.px = 1.0 / (RES * p.dens)
        t.ao = np.ones((t.h, t.w), F)
        return t


def pack(ts):
    """Skyline packing into TW x TH, like materials side by side."""
    order = sorted(ts, key=lambda t: (-(t.h + 2 * t.pad) // 24, t.mat, -t.w))
    sky = np.zeros(TW, int)
    for t in order:
        w, h = t.w + 2 * t.pad, t.h + 2 * t.pad
        # highest place under a window of width w, for every start
        if w > TW:
            raise ValueError(t.name)
        m = np.lib.stride_tricks.sliding_window_view(sky, w).max(1)
        x = int(np.argmin(m))
        t.x, t.y = x + t.pad, int(m[x]) + t.pad
        sky[x:x + w] = m[x] + h
    return int(sky.max())


# ------------------------------------------------------------------ occlusion
def directions(n):
    i = np.arange(n) + 0.5
    ph = np.arccos(1 - 2 * i / n)
    th = np.pi * (1 + 5 ** 0.5) * i
    return np.stack([np.cos(th) * np.sin(ph), np.cos(ph), np.sin(th) * np.sin(ph)], -1).astype(F)


ARMS = ("sleeve", "palm", "fing", "cuff", "thumb", "thcuff", "gstrap")


def is_arm(t):
    return t.name.startswith(ARMS)


def occlusion(recv, occl, reach=0.16, n=110, cell=0.004):
    """How much of the sky each texel of `recv` sees past `occl` (near things only)."""
    pts = [], []
    for t in occl:
        pts[is_arm(t)].append(dense(t.p.P, 0.0034)[0])
    pts = [np.concatenate(p) if p else np.zeros((0, 3), F) for p in pts]
    R = []
    for t in recv:
        s = 2 if min(t.w, t.h) > 24 else 1
        P, N = t.P[::s, ::s], t.N[::s, ::s]
        R.append((t, P.shape[:2], s))
    X = np.concatenate([t.P[::s, ::s].reshape(-1, 3) for t, _, s in R])
    N = np.concatenate([t.N[::s, ::s].reshape(-1, 3) for t, _, s in R])
    arm = np.concatenate([np.full(a[0] * a[1], is_arm(t)) for t, a, _ in R])
    X = X + N * 0.005
    sm, sw = np.zeros(len(X), F), np.zeros(len(X), F)
    ctr, half = np.array([0, 0.95, 0], F), 1.25
    g = int(2 * half / cell)
    for d in directions(n):
        a = unit(np.cross(d, np.array([0.3, 0.5, 0.81], F)))
        b = np.cross(d, a)
        c = N @ d
        k = np.nonzero(c > 0.02)[0]
        z = []
        for q in pts:
            buf = np.full(g * g, -9.0, F)
            if len(q):
                x, y = (((q - ctr) @ a + half) / cell).astype(np.int32), (((q - ctr) @ b + half) / cell).astype(np.int32)
                np.maximum.at(buf, np.clip(y, 0, g - 1) * g + np.clip(x, 0, g - 1), (q @ d).astype(F))
            z.append(buf)
        both = np.maximum(z[0], z[1])
        q = X[k]
        x, y = (((q - ctr) @ a + half) / cell).astype(np.int32), (((q - ctr) @ b + half) / cell).astype(np.int32)
        i = np.clip(y, 0, g - 1) * g + np.clip(x, 0, g - 1)
        dz = np.where(arm[k], both[i], z[0][i]) - q @ d
        hid = np.where(dz > 0.004, np.clip(1.15 - dz / reach, 0, 1), 0)
        np.add.at(sm, k, c[k] * (1 - hid))
        np.add.at(sw, k, c[k])
    ao = sm / np.maximum(sw, 1e-6)
    o = 0
    for t, a, s in R:
        A = ao[o:o + a[0] * a[1]].reshape(a)
        o += a[0] * a[1]
        A = gaussian_filter(A, 1.0, mode="wrap" if t.p.closed else "nearest")
        c = np.meshgrid(np.arange(t.h) / s, np.arange(t.w) / s, indexing="ij")
        t.ao = map_coordinates(A, c, order=1, mode="nearest").astype(F)


# ------------------------------------------------------------------ brushes
def col(*c):
    return np.array(c, F)


def mix(a, b, k):
    k = np.asarray(k, F)
    return a + (b - a) * (k[..., None] if np.ndim(a) and np.ndim(k) and np.shape(a)[-1:] == (3,) and (np.ndim(k) < max(np.ndim(a), np.ndim(b)) or np.ndim(a) == 1) else k)


class Paint:
    """The sheet while it is painted: c colour (as seen, not linear), r roughness, g glow, z height of small things (m)."""

    def __init__(s, t, base, rough=0.85):
        s.t = t
        s.c = np.broadcast_to(np.array(base, F), (t.h, t.w, 3)).copy()
        s.r = np.full((t.h, t.w), rough, F)
        s.g = np.zeros((t.h, t.w), F)
        s.z = np.zeros((t.h, t.w), F)
        s.flat = 0.0

    def n(s, size, oct_=3, seed=0, stretch=(1, 1, 1)):
        """Noise on the body itself, blobs of about `size` metres, -1..1."""
        return fbm(s.t.P * np.array(stretch, F) / size, oct_, s.t.seed % 97 + seed)

    def nuv(s, su, sv, oct_=2, seed=0):
        """Noise on the sheet, su x sv metres (threads, scratches)."""
        q = np.stack([s.t.u / su, s.t.v / sv, np.full_like(s.t.u, s.t.seed % 89 + seed)], -1)
        return fbm(q, oct_, seed)

    def over(s, color, k, rough=None):
        k = np.clip(np.asarray(k, F), 0, 1)
        s.c += (np.array(color, F) - s.c) * k[..., None]
        if rough is not None:
            s.r += (rough - s.r) * k
        return s

    def times(s, f, k=1.0):
        k = np.clip(np.asarray(k, F), 0, 1)
        f = np.array(f, F)
        s.c *= 1 + (f - 1) * (k[..., None] if np.ndim(k) else k)
        return s

    def drift(s, amount=0.1, size=0.11, hue=(1.0, 0.97, 0.9)):
        """Colour that is not the same everywhere: broad patches with fairly clear edges."""
        a = s.n(size, 3, 1)
        b = s.n(size * 0.42, 2, 2)
        k = ss(-0.12, 0.12, a) * 0.6 + ss(-0.1, 0.1, b) * 0.4 - 0.5
        s.c *= 1 + amount * k[..., None] * np.array(hue, F)
        return s

    def folds(s, ink, light, deep=0.9, thr=(0.05, 0.16), hi=(0.07, 0.2), lift=0.5):
        """Ink in the valleys, light on the ridges."""
        t = s.t
        v = np.maximum(ss(thr[0], thr[1], -t.b1), ss(thr[0] * 1.15, thr[1] * 1.3, -t.b2) * 0.85)
        w = s.n(0.05, 2, 9) * 0.3 + 0.8
        s.over(light, np.maximum(ss(hi[0], hi[1], t.b1), 0.8 * ss(hi[0], hi[1] * 1.2, t.b2)) * lift * np.clip(w, 0, 1))
        s.times(0.82, ss(0.015, 0.06, -t.b2))
        s.over(ink, v * deep)
        return s

    def shade(s, ink=(0.05, 0.05, 0.06), k=0.8, a=0.5, b=0.2):
        """Dark where things touch."""
        return s.over(ink, ss(a, b, s.t.ao) * k)

    def line(s, d, width, ink, k=0.9, soft=None):
        """A drawn line where d (distance in metres) is small."""
        so = soft or max(width * 0.35, s.t.px)
        return s.over(ink, ss(width * 0.5 + so, width * 0.5 - so * 0.3, np.abs(d)) * k)

    def stitch(s, d, along_, color, step=0.011, width=0.0028, k=0.9):
        """Row of stitches: d distance from the seam, along_ place on it."""
        w = max(width, s.t.px * 1.15)
        on = ss(0.5, 0.36, np.abs((along_ / step) % 1.0 - 0.5) / 0.72)
        m = ss(w, w * 0.45, np.abs(d)) * on
        s.over(color, m * k)
        s.z += m * 0.0009
        return s

    def seam(s, d, along_, ink, thread, off=0.0075, k=0.75):
        """Two layers sewn together: a groove and a row of stitches beside it."""
        w = max(0.0030, s.t.px * 1.3)
        g = ss(w * 1.5, w * 0.3, np.abs(d))
        s.over(ink, g * k)
        s.z -= g * 0.0014
        s.z += ss(0.012, 0.004, np.abs(d)) * 0.0007
        if thread is not None:
            s.stitch(d - off, along_, thread)
        return s

    def edge(s, light, ink, w=0.004, k=0.7, dark=0.5):
        """Worn rim with a dark line inside it."""
        t = s.t
        n = s.nuv(0.03, 0.03, 2, 5)
        ww = np.maximum(w * (1.0 + 0.8 * n), t.px * 0.9)
        s.over(ink, ss(ww * 3.4, ww * 1.6, t.e) * dark)
        s.over(light, ss(ww * 1.25, ww * 0.6, t.e) * k * np.clip(0.75 + n, 0.15, 1))
        return s

    def scratches(s, color, n=14, len_=0.05, k=0.7, seed=0):
        t = s.t
        rng = np.random.default_rng(t.seed + seed)
        m = np.zeros((t.h, t.w), F)
        for i in range(n):
            x, y = rng.uniform(0, t.W), rng.uniform(0, t.H)
            a, l = rng.uniform(0, np.pi), len_ * rng.uniform(0.3, 1.3)
            dx, dy = np.cos(a), np.sin(a)
            p, q = (t.u - x) * dx + (t.v - y) * dy, -(t.u - x) * dy + (t.v - y) * dx
            q = q + 0.2 * p * p / l
            w = np.maximum(0.0016 * np.clip(1 - np.abs(p) / l * 2, 0, 1), 0)
            m = np.maximum(m, ss(t.px * 1.1, 0.0, np.abs(q) - w) * (np.abs(p) < l * 0.5) * rng.uniform(0.4, 1))
        s.over(color, m * k)
        s.z -= m * 0.0006
        return s

    def mud(s, y0, y1, color=(0.33, 0.26, 0.185), k=0.8, splash=True):
        """Dirt from the ground up."""
        t = s.t
        n = s.n(0.06, 4, 21)
        h = (t.P[..., 1] - y0) / (y1 - y0) + n * 0.45
        m = ss(0.75, 0.25, h)
        s.over(color, m * k, 0.95)
        s.times(0.8, ss(0.09, 0.0, np.abs(h - 0.5)) * 0.6)          # its dried edge
        if splash:
            q = s.n(0.016, 2, 33)
            s.over(np.array(color) * 0.8, ss(0.34, 0.46, q) * ss(1.9, 0.5, h) * k, 0.95)
        return s

    def stains(s, color, size=0.13, thr=0.2, k=0.4, seed=40):
        """Tide marks: a light tint with a darker rim."""
        q = s.n(size, 3, seed)
        s.over(color, ss(thr, thr + 0.05, q) * k * 0.45)
        s.over(color, ss(0.035, 0.0, np.abs(q - thr)) * k)
        return s

    def weave(s, amount=0.05, size=0.0055):
        """Threads: short streaks both ways."""
        a, b = s.nuv(size * 5, size, 1, 3), s.nuv(size, size * 5, 1, 4)
        k = np.where(a > b, a, b)
        s.c *= 1 + (k * amount)[..., None]
        s.z += k * 0.00025
        return s


PAINT = {}


def painter(*names):
    def f(fn):
        for n in names:
            PAINT[n] = fn
        return fn
    return f


# ------------------------------------------------------------------ the materials
INK = (0.05, 0.05, 0.06)
MUD = (0.34, 0.27, 0.19)
RUST = (0.60, 0.20, 0.125)


def local(t, fu0, fv0):
    """Metres from a place on the sheet (its rows are not all equally long)."""
    P = t.p.P
    rw = np.linalg.norm(np.diff(P, axis=1), axis=-1).sum(1)
    w = np.interp(t.fv[:, 0], t.V, rw)[:, None]
    d = t.fu - fu0
    if t.p.closed:
        d = (d + 0.5) % 1.0 - 0.5
    return d * w, t.v - fv0 * t.H


def pine(x, y, h):
    """Stencilled tree in a broken ring, y down, h its height: 0..1."""
    m = np.zeros_like(x)
    for k, (y0, y1, w) in enumerate(((-0.50, -0.14, 0.20), (-0.27, 0.12, 0.29), (-0.02, 0.36, 0.37))):
        f = np.clip((y / h - y0) / (y1 - y0), 0, 1)
        m = np.maximum(m, (np.abs(x / h) < w * f ** 0.9) * (y / h > y0) * (y / h < y1 - 0.05 * np.cos(np.clip(x / h / w, -1, 1) * 9)))
    m = np.maximum(m, (np.abs(x / h) < 0.045) * (y / h > 0.3) * (y / h < 0.52))
    m *= (np.abs(x / h) > 0.012) | (y / h > 0.3)
    r = np.hypot(x, y) / h
    ring = (np.abs(r - 0.70) < 0.055) * (np.abs(np.sin(np.arctan2(y, x) * 1.5 + 0.5)) > 0.16)
    return np.maximum(m, ring).astype(F)


def cloth(s, ink, light, drift=0.14, size=0.12, weave=0.05, deep=0.9, lift=0.5, **k):
    s.drift(drift, size).weave(weave).folds(ink, light, deep, lift=lift, **k)
    return s


@painter("coat")
def _coat(t):
    s = Paint(t, (0.212, 0.240, 0.258), 0.62)
    cloth(s, (0.035, 0.042, 0.052), (0.385, 0.415, 0.415), 0.2, 0.15, 0.05, 0.92, 0.55)
    thread = (0.43, 0.42, 0.37)
    # the wax has gone in streaks
    q = s.n(0.05, 3, 12, (1.6, 0.45, 1.6))
    s.over((0.30, 0.328, 0.33), ss(0.2, 0.34, q) * 0.55, 0.85)
    if t.name.startswith("tail"):
        edge_u = t.u if t.name[4] == "0" else t.W - t.u
        if t.o.get("edge"):
            s.times(1.25)
        else:
            s.stitch(t.H - t.v - 0.024, t.u, thread)
            s.line(t.H - t.v - 0.0275, 0.003, (0.1, 0.11, 0.13), 0.7)
            s.stitch(edge_u - 0.02, t.v, thread)
            for f in (0.36, 0.69):
                s.seam((t.fu - f) * t.W, t.v, (0.08, 0.09, 0.11), thread)
        s.mud(0.385, 0.64, MUD, 0.8)
        s.over((0.36, 0.385, 0.375), ss(0.012, 0.004, t.e + 0.004 * s.nuv(0.02, 0.02, 2, 3)) * 0.6)
    elif t.name == "torso":
        for f in (0.0, 0.25, 0.5):
            d = t.fu - f
            s.seam(((d + 0.5) % 1 - 0.5) * t.W, t.v, (0.08, 0.09, 0.11), thread)
    elif t.name.startswith("sleeve"):
        E, out, ax = t.o["elbow"]
        r = t.P - np.array(E, F)
        x, y, front = r @ np.array(ax, F), r @ np.cross(ax, out).astype(F), (r @ np.array(out, F)) > 0
        d = np.hypot(x / 0.07, y / 0.047)
        d = np.where(front, d, 9.0)
        m = ss(1.02, 0.97, d)
        s.over((0.36, 0.235, 0.14), m)
        s.over((0.56, 0.41, 0.27), m * ss(0.1, 0.4, s.n(0.03, 3, 7)) * 0.6)
        s.over((0.07, 0.06, 0.06), ss(0.05, 0.0, np.abs(d - 1.0)) * 0.9)
        s.stitch((d - 0.88) * 0.055, np.arctan2(y, x) * 0.055, (0.75, 0.66, 0.48))
        s.z += m * 0.0016
        s.seam((t.fu - 0.5) * t.W, t.v, (0.08, 0.09, 0.11), thread)
    elif t.o.get("cuff"):
        s.stitch(t.v - t.H * 0.36, t.u, thread)
        s.stitch(t.v - t.H * 0.39, t.u, thread)
    elif t.o.get("placket"):
        s.stitch(t.e - 0.009, t.v, thread)
    return s.shade(k=0.75)


@painter("lining")
def _lining(t):
    s = Paint(t, (0.56, 0.225, 0.135), 0.95)
    s.drift(0.14, 0.12)
    sc = 0.085
    a, b = (t.u / sc) % 1.0, (t.v / sc) % 1.0
    for q in (a, b):
        s.times((0.62, 0.55, 0.62), ss(0.15, 0.135, np.abs(q - 0.32)) * 0.75)
        s.over((0.80, 0.62, 0.33), ss(0.028, 0.016, np.abs(q - 0.78)) * 0.6)
    s.weave(0.07).folds((0.13, 0.04, 0.035), (0.72, 0.36, 0.23), 0.85, lift=0.35)
    if not t.o.get("turn"):
        s.mud(0.36, 0.60, (0.27, 0.19, 0.13), 0.75)
        s.times(0.8)
    else:
        s.stitch(t.e - 0.010, t.u + t.v, (0.80, 0.66, 0.42))
        s.over((0.10, 0.05, 0.045), ss(0.006, 0.002, t.e) * 0.6)
        s.mud(0.36, 0.55, (0.30, 0.22, 0.15), 0.6)
    return s.shade(k=0.75)


@painter("canvas")
def _canvas(t):
    s = Paint(t, (0.695, 0.628, 0.492), 0.92)
    s.drift(0.16, 0.16, (1.0, 0.98, 0.92)).weave(0.06)
    ink, thread = (0.235, 0.17, 0.125), (0.93, 0.88, 0.76)
    s.stains((0.55, 0.44, 0.30), 0.17, 0.16, 0.36)
    s.over((0.805, 0.755, 0.64), ss(0.25, 0.9, t.N[..., 1]) * ss(-0.1, 0.25, s.n(0.09, 3, 8)) * 0.45)       # bleached on top
    s.folds(ink, (0.85, 0.805, 0.69), 0.88, (0.04, 0.13), (0.07, 0.2), 0.5)
    hem = t.H - t.v
    if t.name.startswith("hood"):
        if t.o.get("edge"):
            return s
        c = (t.fu - 0.5) * t.W
        s.line(c, 0.0075, (0.17, 0.12, 0.09), 0.95)
        s.seam(c, t.v, (0.15, 0.10, 0.08), thread, 0.0095, 0.95)
        s.stitch(c + 0.0095, t.v, thread)
        s.stitch(t.v - 0.026, t.u, thread)
        s.line(t.v - 0.0295, 0.0035, ink, 0.6)
        for q in (0.2, 0.8):
            s.seam((t.fu - q) * t.W, t.v, ink, None, k=0.5)
        s.over((0.45, 0.355, 0.245), ss(0.75, 0.1, (t.P[..., 1] - 1.5) / 0.2 + 0.35 * s.n(0.05, 3, 5)) * 0.6)
        # a water line round the crown, and the sweat of years along the brim
        q = t.v - 0.105 - 0.012 * s.n(0.05, 2, 60)
        s.over((0.52, 0.415, 0.29), ss(0.004, 0.001, np.abs(q)) * 0.6)
        s.over((0.56, 0.455, 0.325), ss(0.004, -0.06, q) * 0.45)
    else:
        if t.o.get("edge"):
            return s.times(0.75)
        for f in (0.02, 0.25, 0.48):
            s.seam(((t.fu - f + 0.5) % 1 - 0.5) * t.W, t.v, ink, thread, k=0.75)
        s.line(hem - 0.026, 0.003, ink, 0.5)
        s.stitch(hem - 0.023, t.u, thread)
        # what the hem has been dragged through
        q = hem / 0.12 + 0.5 * s.n(0.05, 4, 14)
        s.over((0.49, 0.385, 0.26), ss(0.95, 0.15, q) * 0.72)
        s.over((0.26, 0.195, 0.135), ss(0.28, 0.0, q) * 0.6)
        s.over((0.30, 0.22, 0.15), ss(0.36, 0.5, s.n(0.018, 2, 25)) * ss(1.6, 0.4, q) * 0.6)
        x, y = local(t, 0.925, 0.60)
        a = np.radians(-9)
        x, y = x * np.cos(a) - y * np.sin(a), x * np.sin(a) + y * np.cos(a)
        m = pine(-x, y, 0.098) * ss(-0.42, -0.2, s.n(0.02, 3, 77)) * (0.75 + 0.25 * ss(-0.2, 0.2, s.n(0.006, 1, 78)))
        s.over(RUST, m * 0.92)
    s.shade((0.16, 0.12, 0.10), 0.7)
    return s


@painter("canvas_in")
def _canvas_in(t):
    s = Paint(t, (0.50, 0.425, 0.32), 0.95)
    s.drift(0.12).weave(0.06).folds((0.13, 0.1, 0.08), (0.62, 0.55, 0.43), 0.8, lift=0.3)
    if t.name.startswith("hood"):
        s.times(0.40)
        s.times(0.4, ss(0.04, 0.12, t.v))
    return s.shade(k=0.85)


@painter("wool")
def _wool(t):
    s = Paint(t, (0.645, 0.205, 0.125), 0.97)
    s.drift(0.16, 0.07, (1.0, 0.9, 0.85))
    a, b = (t.v, t.u) if t.name.startswith("scarf") else (t.u, t.v)
    r = np.abs((a / 0.0115) % 1.0 - 0.5) * 2                 # ribs
    v = np.abs(((b + r * 0.004) / 0.0085) % 1.0 - 0.5) * 2
    s.times(0.80, ss(0.45, 0.95, r) * 0.8)
    s.times(1.1, ss(0.6, 0.1, r) * ss(0.2, 0.8, v) * 0.7)
    s.z += (1 - r) * 0.0012 + v * 0.0003
    if t.name.startswith("scend"):
        d = t.H - t.v
        for q in (0.055, 0.085):
            s.over((0.82, 0.70, 0.48), ss(0.0075, 0.005, np.abs(d - q)) * 0.8)
        s.over((0.30, 0.12, 0.09), ss(0.10, 0.0, d + 0.03 * s.n(0.03, 2, 3)) * 0.35)
    s.over((0.83, 0.40, 0.27), ss(0.15, 0.4, s.n(0.04, 3, 6)) * 0.3)
    s.folds((0.17, 0.035, 0.035), (0.86, 0.42, 0.29), 0.92, (0.04, 0.14), (0.06, 0.18), 0.5)
    return s.shade((0.10, 0.03, 0.03), 0.8)


@painter("trousers")
def _trousers(t):
    s = Paint(t, (0.36, 0.305, 0.245), 0.92)
    cloth(s, (0.07, 0.06, 0.055), (0.53, 0.47, 0.385), 0.16, 0.12, 0.07, 0.9, 0.45)
    for f in (0.0, 0.5):
        s.seam(((t.fu - f + 0.5) % 1 - 0.5) * t.W, t.v, (0.10, 0.08, 0.07), (0.58, 0.50, 0.38))
    if t.name == "leg1":
        K, out, ax = t.o["knee"]
        r = t.P - np.array(K, F)
        x, y = r @ np.cross(ax, out).astype(F), r @ np.array(ax, F)
        x, y = x * 0.99 + y * 0.12, y * 0.99 - x * 0.12
        d = np.maximum(np.abs(x) - 0.052, np.abs(y) - 0.066)
        d = np.where((r @ np.array(out, F)) > 0, d, 1.0)
        m = ss(0.001, -0.002, d)
        n = s.n(0.05, 3, 31)
        s.c = np.where(m[..., None] > 0.5, s.c * 0.35 + (np.array((0.60, 0.50, 0.34)) * (1 + 0.14 * n[..., None])) * 0.65, s.c)
        s.over((0.08, 0.07, 0.06), ss(0.0042, 0.001, np.abs(d)) * 0.85)
        s.stitch(d + 0.009, x + y, (0.85, 0.78, 0.6), 0.013)
        s.z += m * 0.0014
    s.mud(0.30, 0.66, MUD, 0.75)
    return s.shade(k=0.8)


def leatherlike(t, base, light, ink=(0.07, 0.045, 0.035), rough=0.55, wear=1.0):
    s = Paint(t, base, rough)
    s.drift(0.17, 0.05, (1.0, 0.96, 0.9))
    q = s.n(0.018, 4, 5)
    s.times(0.78, ss(0.02, 0.0, np.abs(q)) * 0.35)                 # fine creases
    s.over(light, ss(0.18, 0.5, s.n(0.035, 3, 6)) * 0.35 * wear, 0.75)
    s.folds(ink, light, 0.85, lift=0.4)
    return s


@painter("leather")
def _leather(t):
    s = leatherlike(t, (0.415, 0.262, 0.15), (0.63, 0.455, 0.29))
    if t.o.get("dark"):
        s.times(0.7)
    if min(t.W, t.H) > 0.02:
        d = t.e if not t.p.closed else np.minimum(t.v, t.H - t.v)
        inset = 0.0085 if min(t.W, t.H) > 0.03 else 0.0065
        s.stitch(d - inset, np.where(np.abs(d - np.minimum(t.v, t.H - t.v)) < 1e-6, t.u, t.v), (0.74, 0.60, 0.40), 0.010, k=0.75)
    s.edge((0.68, 0.50, 0.32), (0.07, 0.045, 0.035), 0.0035, 0.6, 0.55)
    s.scratches((0.60, 0.44, 0.29), int(4 + 160 * t.W * t.H * 10), 0.035, 0.55)
    if t.o.get("belt"):
        for k in range(5):
            x = ((t.fu - 0.75 + 0.5) % 1 - 0.5) * t.W - 0.055 - 0.022 * k
            s.over((0.04, 0.03, 0.03), ss(0.0042, 0.0025, np.hypot(x, t.v - t.H * 0.5)))
    if t.o.get("trim"):
        a = (t.v / 0.016 + t.fu) % 1.0
        s.over((0.82, 0.70, 0.50), ss(0.16, 0.08, np.abs(a - 0.5)) * 0.75)       # whipped on with thick thread
        s.over((0.08, 0.05, 0.04), ss(0.07, 0.02, np.abs(a - 0.32)) * 0.6)
    return s.shade(k=0.75)


@painter("glove")
def _glove(t):
    s = leatherlike(t, (0.335, 0.225, 0.145), (0.53, 0.39, 0.265))
    if t.o.get("finger"):
        s.over((0.07, 0.05, 0.04), ss(0.0022, 0.0008, np.abs((t.v / t.H - 0.42)) * t.H) * 0.7)
        s.over((0.50, 0.37, 0.25), ss(0.2, 0.0, np.abs(t.fv - 0.35)) * 0.35)
    if t.o.get("hand"):
        s.seam((t.fv - 0.2) * t.H, t.u, (0.08, 0.05, 0.04), (0.62, 0.5, 0.36), 0.006)
    s.scratches((0.60, 0.46, 0.32), 5, 0.02, 0.5)
    return s.shade(k=0.8)


@painter("skin")
def _skin(t):
    s = Paint(t, (0.735, 0.515, 0.395), 0.6)
    s.drift(0.1, 0.02, (0.8, 1.0, 1.0))
    s.over((0.80, 0.44, 0.35), ss(0.5, 0.2, np.abs(t.fv - 0.45)) * 0.25)
    s.over((0.33, 0.23, 0.17), ss(0.1, 0.45, s.n(0.016, 3, 4)) * 0.5)         # dirty hands
    s.over((0.82, 0.70, 0.60), ss(0.80, 0.84, t.fv) * ss(0.93, 0.9, t.fv) * 0.5)
    return s.shade((0.16, 0.07, 0.06), 0.75)


@painter("boot")
def _boot(t):
    s = leatherlike(t, (0.345, 0.222, 0.138), (0.56, 0.40, 0.265), rough=0.5)
    z, y = t.P[..., 2], t.P[..., 1]
    if t.o.get("foot"):
        s.seam((t.fv - 0.66) * t.H, t.u, (0.07, 0.05, 0.04), (0.66, 0.54, 0.38), 0.006)       # toe cap
        s.seam((t.fv - 0.2) * t.H, t.u, (0.07, 0.05, 0.04), (0.66, 0.54, 0.38), 0.006)
        s.over((0.58, 0.45, 0.33), ss(0.74, 0.95, t.fv + 0.1 * s.n(0.02, 3, 3)) * 0.65, 0.8)
    else:
        s.seam(((t.fu - 0.25 + 0.5) % 1 - 0.5) * t.W, t.v, (0.07, 0.05, 0.04), (0.66, 0.54, 0.38))
        s.line(t.fv * t.H - t.H * 0.72, 0.004, (0.07, 0.05, 0.04), 0.8)
        # opening over the tongue
        x = ((t.fu - 0.75 + 0.5) % 1 - 0.5) * t.W
        s.over((0.20, 0.13, 0.085), ss(0.021, 0.018, np.abs(x)) * 0.8)
        s.line(np.abs(x) - 0.0215, 0.003, (0.06, 0.04, 0.035), 0.9)
    s.scratches((0.62, 0.47, 0.33), 16, 0.035, 0.6)
    s.mud(0.03, 0.15, MUD, 0.9)
    return s.shade(k=0.85)


@painter("sole")
def _sole(t):
    s = Paint(t, (0.125, 0.115, 0.11), 0.9)
    s.drift(0.2, 0.04)
    lug = ss(0.3, 0.22, np.abs((t.u / 0.021) % 1 - 0.5)) * (t.fv > 0.3) * (t.fv < 0.55)
    s.over((0.05, 0.045, 0.045), lug * 0.8)
    s.over(MUD, ss(0.05, 0.4, s.n(0.03, 3, 5)) * 0.75)
    return s


@painter("linen")
def _linen(t):
    s = Paint(t, (0.635, 0.565, 0.445), 0.96)
    s.drift(0.15, 0.06).weave(0.08)
    if t.name.startswith("wrap"):
        e = np.minimum(t.v, t.H - t.v)
        s.over((0.17, 0.13, 0.10), ss(0.0048, 0.0015, e) * 0.85)
        s.over((0.75, 0.69, 0.56), ss(0.011, 0.006, e) * ss(0.003, 0.0055, e) * 0.6)
        s.over((0.30, 0.235, 0.17), ss(0.1, 0.3, s.n(0.03, 3, 5)) * 0.4)
    s.mud(0.24, 0.42, (0.39, 0.31, 0.215), 0.7)
    return s.shade((0.12, 0.09, 0.07), 0.85)


@painter("sock")
def _sock(t):
    s = Paint(t, (0.60, 0.555, 0.47), 0.97)
    r = np.abs((t.u / 0.0105) % 1 - 0.5) * 2
    s.times(0.7, ss(0.5, 0.95, r)).drift(0.12, 0.05)
    s.z += (1 - r) * 0.0015
    s.over((0.62, 0.22, 0.14), ss(0.004, 0.003, np.abs(t.v - t.H * 0.55)) * 0.8)
    s.over(MUD, ss(0.1, 0.45, s.n(0.035, 3, 8)) * 0.6)
    return s.shade(k=0.8)


@painter("lace")
def _lace(t):
    s = Paint(t, (0.64, 0.54, 0.375), 0.9)
    s.times(0.6, ss(0.2, 0.0, np.abs((t.v / 0.007 + t.fu * 2) % 1 - 0.5)) * 0.5)
    return s


@painter("knit")
def _knit(t):
    s = Paint(t, (0.185, 0.17, 0.165), 0.97)
    r = np.abs((t.u / 0.0105) % 1 - 0.5) * 2
    s.times(0.6, ss(0.5, 0.95, r)).drift(0.15, 0.05)
    s.z += (1 - r) * 0.0012
    return s.shade(k=0.9)


@painter("webbing")
def _webbing(t):
    s = Paint(t, (0.275, 0.262, 0.215), 0.93)
    s.drift(0.14, 0.05).weave(0.09, 0.004)
    d = np.minimum(t.u, t.W - t.u) if t.W < t.H else np.minimum(t.v, t.H - t.v)
    al = t.v if t.W < t.H else t.u
    s.stitch(d - 0.012, al, (0.60, 0.56, 0.44), k=0.8)
    if t.o.get("pad"):
        s.times(0.55, ss(0.004, 0.0, np.abs((al / 0.05) % 1 - 0.5) * 0.05) * 0.6)
    s.over((0.44, 0.42, 0.35), ss(0.005, 0.001, d) * 0.6)
    return s.folds((0.05, 0.05, 0.045), (0.42, 0.40, 0.33)).shade(k=0.8)


def solid_(t, base, light, ink, rough, wear=0.7, w=0.0035, scr=8, dark=0.55, drift=0.1):
    s = Paint(t, base, rough)
    s.drift(drift, 0.05)
    s.edge(light, ink, w, wear, dark)
    if scr:
        s.scratches(light, scr, 0.03, 0.6)
    return s


@painter("rubber")
def _rubber(t):
    s = solid_(t, (0.165, 0.165, 0.172), (0.36, 0.36, 0.36), (0.05, 0.05, 0.055), 0.55, 0.3, scr=6)
    if t.o.get("mask"):
        q = t.P - t.P.reshape(-1, 3).mean(0)
        s.over((0.07, 0.07, 0.075), ss(0.0035, 0.0012, np.abs(np.abs(q[..., 0]) - 0.030 - 0.3 * np.maximum(q[..., 1], 0))) * ss(0.0, 0.02, q[..., 2]) * 0.8)
        s.over((0.30, 0.30, 0.31), ss(0.015, 0.035, q[..., 1]) * ss(0.0, 0.03, q[..., 2]) * 0.5)
    return s.shade(k=0.6)


@painter("hardpad")
def _hardpad(t):
    s = solid_(t, (0.425, 0.425, 0.395), (0.69, 0.685, 0.63), (0.06, 0.06, 0.06), 0.5, 0.8, 0.005, 22)
    x, y = (t.fu - 0.5) * t.W, (t.fv - 0.5) * t.H
    for q in (-0.022, 0.0, 0.022):
        s.over((0.10, 0.10, 0.10), ss(0.0035, 0.002, np.abs(y - q)) * (np.abs(x) < t.W * 0.27) * 0.85)
        s.over((0.50, 0.50, 0.47), ss(0.0028, 0.0015, np.abs(y - q - 0.0045)) * (np.abs(x) < t.W * 0.27) * 0.6)
    s.mud(0.40, 0.56, MUD, 0.55)
    return s


@painter("brass")
def _brass(t):
    s = solid_(t, (0.64, 0.485, 0.235), (0.90, 0.77, 0.47), (0.17, 0.105, 0.05), 0.38, 0.7, 0.0022, 3, 0.6, 0.2)
    s.over((0.30, 0.27, 0.17), ss(0.1, 0.4, s.n(0.015, 3, 3)) * 0.55, 0.6)
    s.over((0.93, 0.82, 0.55), ss(0.35, 0.75, t.N[..., 1]) * 0.35)
    return s.shade(k=0.7)


@painter("alu")
def _alu(t):
    s = solid_(t, (0.56, 0.565, 0.555), (0.83, 0.84, 0.82), (0.13, 0.13, 0.14), 0.42, 0.5, 0.002, 5, 0.3, 0.12)
    s.over((0.80, 0.81, 0.79), ss(0.45, 0.8, t.N[..., 1]) * 0.4)
    s.over((0.30, 0.27, 0.23), ss(0.15, 0.45, s.n(0.03, 3, 3)) * 0.55)
    return s.shade(k=0.75)


@painter("steel")
def _steel(t):
    s = solid_(t, (0.42, 0.435, 0.445), (0.80, 0.82, 0.83), (0.08, 0.08, 0.09), 0.4, 0.5, 0.002, 12, 0.3, 0.2)
    s.over((0.36, 0.20, 0.11), ss(0.12, 0.42, s.n(0.03, 4, 3)) * 0.6)
    if t.name.startswith("axehead"):
        s.over((0.86, 0.88, 0.89), ss(-0.062, -0.078, t.P[..., 2] * 0 + (t.at[1] >= 3.2) * (t.at[1] <= 6.8) * -0.08) * 0.8)
    return s


@painter("plastic")
def _plastic(t):
    s = solid_(t, (0.225, 0.232, 0.235), (0.45, 0.46, 0.46), (0.05, 0.05, 0.055), 0.5, 0.5, 0.002, 2, 0.4)
    return s.shade(k=0.6)


@painter("filter")
def _filter(t):
    s = solid_(t, (0.47, 0.475, 0.385), (0.73, 0.73, 0.61), (0.08, 0.08, 0.07), 0.6, 0.4, 0.002, 6, 0.3)
    ph = np.diff(np.r_[t.p.P.reshape(t.p.P.shape)[:, 0, 0], 0])
    s.over((0.09, 0.09, 0.08), ss(0.95, 0.8, t.ao) * 0.5)
    s.over((0.75, 0.24, 0.13), (np.abs(t.at[0] - 10.5) < 0.6) * 0.0)
    return s


@painter("gcase")
def _gcase(t):
    s = solid_(t, (0.40, 0.445, 0.385), (0.66, 0.69, 0.60), (0.07, 0.08, 0.07), 0.5, 0.8, 0.0028, 9)
    return s.shade(k=0.6)


@painter("dial")
def _dial(t):
    s = Paint(t, (0.10, 0.10, 0.10), 0.4)
    if t.o.get("face") == "Z":
        x, y = (t.fu - 0.5) * t.W, (t.fv - 0.5) * t.H
        on = (np.abs(x) < t.W * 0.45) * (np.abs(y) < t.H * 0.42)
        s.c = np.where(on[..., None] > 0, np.array((0.93, 0.87, 0.62), F), s.c)
        a, r = np.degrees(np.arctan2(y + 0.011, -x)), np.hypot(x, y + 0.011)
        s.over((0.82, 0.20, 0.10), on * (np.abs(r - 0.0225) < 0.0028) * (a > 112) * (a < 150))
        s.over((0.12, 0.11, 0.09), on * (np.abs(r - 0.0225) < 0.0028) * (a > 30) * (a < 108) * 0.9)
        d = np.abs((x + 0.0) * np.sin(np.radians(62)) - (y + 0.011) * np.cos(np.radians(62)) * -1.0)
        ang = np.radians(180 - 72)
        q = np.abs(x * np.sin(ang) - (y + 0.011) * np.cos(ang))
        s.over((0.10, 0.08, 0.07), on * ss(0.0022, 0.0012, q) * (r < 0.021))
        s.g += on * 0.55
    return s


@painter("redlamp")
def _redlamp(t):
    s = Paint(t, (0.95, 0.22, 0.10), 0.3)
    s.g += 0.7
    return s


@painter("lens")
def _lens(t):
    s = Paint(t, (0.97, 0.56, 0.12), 0.12)
    q = t.P - t.P[-1].mean(0)
    x, y = q[..., 0], q[..., 1]
    s.over((0.46, 0.17, 0.04), ss(-0.004, 0.030, y + 0.10 * np.abs(x)) * 0.85)
    s.over((1.0, 0.80, 0.34), ss(-0.002, -0.026, y) * 0.75)
    r = np.hypot(x, y)
    s.over((0.28, 0.10, 0.03), ss(0.030, 0.0365, r) * 0.8)
    a = np.degrees(np.arctan2(y, x))
    s.over((1.0, 0.96, 0.84), ss(0.0036, 0.0022, np.abs(r - 0.0235)) * ss(38, 32, np.abs(a - 128)) * 0.95)
    s.over((1.0, 0.96, 0.84), ss(0.0036, 0.0022, np.abs(r - 0.0235)) * ss(9, 6, np.abs(a - 72)) * 0.9)
    s.g += 0.16 + 0.5 * ss(0.006, -0.024, y) * ss(0.038, 0.028, r)
    return s


@painter("lampglass")
def _lampglass(t):
    s = Paint(t, (1.0, 0.72, 0.32), 0.2)
    s.over((1.0, 0.93, 0.62), ss(0.30, 0.12, np.abs(t.fv - 0.35)))
    s.over((0.42, 0.22, 0.09), ss(0.16, 0.02, np.minimum(t.fv, 1 - t.fv)) * 0.7)
    s.g += 0.45 + 0.5 * ss(0.4, 0.1, np.abs(t.fv - 0.35))
    return s


@painter("enamel")
def _enamel(t):
    s = Paint(t, (0.80, 0.81, 0.775), 0.3)
    s.drift(0.06, 0.04)
    q = s.n(0.014, 3, 4)
    s.over((0.11, 0.10, 0.12), ss(0.38, 0.44, q) * 0.9, 0.6)
    s.over((0.13, 0.20, 0.36), (np.abs(t.at[0] - 4.5) < 0.9) * (t.name == "mug") * 0.95)
    return s.shade((0.12, 0.12, 0.15), 0.7)


@painter("redpaint")
def _redpaint(t):
    s = solid_(t, (0.56, 0.145, 0.095), (0.78, 0.34, 0.22), (0.12, 0.03, 0.03), 0.45, 0.4, 0.002, 4, 0.4)
    s.over((0.27, 0.16, 0.10), ss(0.2, 0.35, s.n(0.012, 3, 3)) * 0.8, 0.8)
    return s.shade(k=0.6)


@painter("wood", "axewood")
def _wood(t):
    s = Paint(t, (0.49, 0.335, 0.19) if t.mat == "wood" else (0.63, 0.475, 0.285), 0.7)
    g = s.nuv(0.004, 0.06, 2, 3)
    s.times(0.78, ss(0.05, 0.3, g) * 0.6).drift(0.14, 0.06)
    s.over((0.28, 0.19, 0.12), ss(0.35, 0.0, np.minimum(t.fv, 1 - t.fv) * 3) * 0.4)
    return s.shade(k=0.7)


@painter("rope")
def _rope(t):
    s = Paint(t, (0.71, 0.585, 0.375), 0.95)
    a = (t.v / 0.0165 + t.fu * 1.0) % 1.0
    s.over((0.28, 0.20, 0.12), ss(0.2, 0.06, np.abs(a - 0.5)) * 0.8)
    s.z -= ss(0.25, 0.0, np.abs(a - 0.5)) * 0.002
    s.drift(0.14, 0.04)
    return s.shade((0.12, 0.08, 0.06), 0.85)


@painter("felt")
def _felt(t):
    s = Paint(t, (0.335, 0.375, 0.295), 0.97)
    s.drift(0.16, 0.05).weave(0.08)
    s.seam(((t.fu - 0.0 + 0.5) % 1 - 0.5) * t.W, t.v, (0.07, 0.08, 0.06), (0.6, 0.6, 0.5))
    s.seam(((t.fu - 0.5 + 0.5) % 1 - 0.5) * t.W, t.v, (0.07, 0.08, 0.06), (0.6, 0.6, 0.5))
    s.over((0.50, 0.50, 0.40), ss(0.1, 0.4, s.n(0.03, 3, 3)) * 0.4)
    return s.shade(k=0.7)


def bag(t, base, light, ink, thread, dirt=0.4):
    s = Paint(t, base, 0.93)
    s.drift(0.16, 0.09).weave(0.07)
    s.stains(tuple(0.7 * np.array(base)), 0.12, 0.2, 0.5)
    s.folds(ink, light, 0.9, (0.035, 0.12), (0.05, 0.17), 0.5)
    s.edge(light, ink, 0.005, 0.5, 0.35)
    if min(t.W, t.H) > 0.05:
        s.stitch(t.e - 0.013, np.where(np.minimum(t.u, t.W - t.u) < np.minimum(t.v, t.H - t.v), t.v, t.u), thread)
    s.over((0.25, 0.20, 0.145), ss(0.05, 0.5, s.n(0.07, 4, 9) - 0.25 * t.N[..., 1]) * dirt)
    return s.shade(k=0.8)


@painter("packc")
def _packc(t):
    return bag(t, (0.455, 0.405, 0.275), (0.66, 0.60, 0.44), (0.08, 0.07, 0.05), (0.75, 0.68, 0.5))


@painter("packl")
def _packl(t):
    s = bag(t, (0.395, 0.345, 0.235), (0.62, 0.55, 0.40), (0.07, 0.06, 0.045), (0.75, 0.68, 0.5))
    if t.name == "lid":
        # silver tape over a tear
        x, y = (t.fu - 0.66) * t.W, (t.fv - 0.63) * t.H
        for a, w, h in ((0.5, 0.062, 0.019), (-0.45, 0.05, 0.019)):
            X, Y = x * np.cos(a) + y * np.sin(a), -x * np.sin(a) + y * np.cos(a)
            d = np.maximum(np.abs(X) - w, np.abs(Y) - h)
            m = ss(0.0008, -0.0008, d)
            s.over((0.60, 0.615, 0.62), m, 0.4)
            s.times(0.8, m * ss(0.1, 0.0, np.abs(s.nuv(0.004, 0.03, 2, 8))) * 0.5)
            s.over((0.80, 0.81, 0.81), m * ss(0.1, 0.35, s.n(0.02, 2, 8)) * 0.6)
            s.over((0.05, 0.05, 0.05), ss(0.003, 0.001, np.abs(d)) * 0.7)
            s.z += m * 0.0012
    return s


@painter("canvasd")
def _canvasd(t):
    return bag(t, (0.425, 0.395, 0.29), (0.62, 0.585, 0.45), (0.08, 0.07, 0.055), (0.72, 0.66, 0.5), 0.35)


@painter("kpad")
def _kpad(t):
    return bag(t, (0.385, 0.335, 0.25), (0.60, 0.54, 0.42), (0.07, 0.055, 0.045), (0.75, 0.68, 0.52))


@painter("patch_a", "patch_b")
def _patch(t):
    base = (0.455, 0.385, 0.30) if t.mat == "patch_a" else (0.555, 0.265, 0.165)
    s = Paint(t, base, 0.95)
    s.drift(0.14, 0.05).weave(0.11, 0.006)
    if t.mat == "patch_a":
        k = np.abs((t.u / 0.02) % 1 - 0.5) < 0.12
        s.times(0.75, k * 0.7)
        s.times(0.75, (np.abs((t.v / 0.02) % 1 - 0.5) < 0.12) * 0.7)
    d = t.e
    s.over((0.07, 0.055, 0.045), ss(0.0055, 0.002, d) * 0.85)
    al = np.where(np.minimum(t.u, t.W - t.u) < np.minimum(t.v, t.H - t.v), t.v, t.u)
    # coarse stitches across the rim
    a = np.abs((al / 0.0155) % 1.0 - 0.5)
    s.over((0.90, 0.84, 0.68), ss(0.14, 0.07, a) * ss(0.0155, 0.0135, d) * 0.95)
    s.folds((0.08, 0.06, 0.05), (0.68, 0.60, 0.48), 0.7, lift=0.3)
    return s


@painter("tarp")
def _tarp(t):
    s = Paint(t, (0.745, 0.262, 0.082), 0.6)
    s.drift(0.13, 0.12, (1.0, 1.15, 1.2))
    s.over((0.80, 0.365, 0.15), ss(0.3, 0.9, t.N[..., 1]) * 0.45)            # faded by the sun
    # wrinkles that run out from the straps, sharper the nearer
    ink, hi = (0.27, 0.07, 0.03), (0.93, 0.56, 0.31)
    for q in t.o.get("straps", ()):
        x = t.v - t.H * 0.5 - q
        for k, (f, ln) in enumerate(((0.041, 0.075), (0.063, 0.115))):
            a = t.u / t.W * round(t.W / f) + 0.22 * s.nuv(0.05, 0.05, 2, 30 + k) + 0.25 * k + 0.9 * x * np.sign(s.nuv(0.03, 9.0, 1, 50 + k))
            r = np.abs(a % 1.0 - 0.5)
            g = ss(ln, 0.015, np.abs(x) + 0.03 * s.nuv(0.02, 0.2, 1, 40 + k)) * ss(0.0, 0.3, s.nuv(f, 5.0, 1, 60 + k) + 0.35)
            s.over(ink, ss(0.15, 0.04, r) * g * 0.75)
            s.over(hi, ss(0.12, 0.0, np.abs(r - 0.26)) * g * 0.45)
            s.z -= ss(0.2, 0.0, r) * g * 0.0016
    # the loose edge of the tarp, hemmed, with grommets
    if t.o.get("straps"):
        d = (t.fu - 0.163) * t.W
        s.line(d, 0.005, ink, 0.9).line(d - 0.016, 0.0028, ink, 0.5).stitch(d - 0.012, t.v, (0.93, 0.62, 0.36))
        y = (t.v - t.H * 0.5) / 0.094
        g = np.hypot(d - 0.026, ((y + 0.5) % 1.0 - 0.5) * 0.094)
        s.over((0.10, 0.05, 0.04), ss(0.0115, 0.009, g)).over((0.66, 0.60, 0.47), ss(0.0092, 0.0075, g)).over((0.07, 0.04, 0.03), ss(0.005, 0.0035, g))
    s.folds((0.24, 0.065, 0.03), hi, 0.9, (0.03, 0.11), (0.05, 0.15), 0.5)
    s.over((0.36, 0.23, 0.14), ss(0.16, 0.45, s.n(0.05, 4, 8) - 0.2 * t.N[..., 1]) * 0.5)
    if t.o.get("ends"):
        k = t.o["ends"]
        at = t.at[0]
        e = np.minimum(at, t.p.P.shape[0] - 1 - at)
        m = e < k - 0.3
        # the rolled blanket seen from its end
        r = np.clip(e / (k - 0.3), 0, 1)
        sp = np.abs((r * 3.4 + t.fu) % 1.0 - 0.5)
        C = np.where((sp < 0.17)[..., None], np.array((0.17, 0.08, 0.06), F), np.where(((r * 3.4 + t.fu) % 2.0 < 1.0)[..., None], np.array((0.50, 0.43, 0.33), F), np.array((0.80, 0.33, 0.13), F)))
        s.c = np.where(m[..., None], C, s.c)
        s.over((0.15, 0.05, 0.03), ss(0.35, 0.1, np.abs(e - (k - 0.3))) * 0.8)
    return s.shade((0.16, 0.05, 0.03), 0.75)


# ---- armour
def digit(x, y, n):
    """Tally mark for n (1..5), five strokes of the character for "right"; x, y in -1..1, y down."""
    st = [((-0.8, -0.8), (0.8, -0.85)), ((0.0, -0.8), (0.02, 0.8)), ((0.05, -0.05), (0.65, -0.08)), ((-0.55, -0.1), (-0.52, 0.8)), ((-0.95, 0.82), (0.95, 0.78))]
    m = np.full_like(x, 9.0)
    for a, b in st[:n]:
        a, b = np.array(a), np.array(b)
        d = b - a
        q = np.clip(((x - a[0]) * d[0] + (y - a[1]) * d[1]) / (d @ d), 0, 1)
        m = np.minimum(m, np.hypot(x - a[0] - q * d[0], y - a[1] - q * d[1]))
    return m


def armour(t, base, light, ink, thread):
    s = Paint(t, base, 0.9)
    s.drift(0.15, 0.07).weave(0.07)
    s.stains(tuple(0.65 * np.array(base)), 0.11, 0.18, 0.5)
    k = t.o.get("vest")
    v, u = t.v, t.u
    if k in ("front", "back", "apron"):
        # sewn in channels, with webbing across
        for y in np.arange(0.06, t.H, 0.036):
            s.line(v - y, 0.0032, ink, 0.6)
            s.over(light, ss(0.0045, 0.0015, np.abs(v - y - 0.0055)) * 0.4)
        s.stitch(t.e - 0.016, np.where(np.minimum(u, t.W - u) < np.minimum(v, t.H - v), v, u), thread)
    elif k in ("collar", "shoulder", "strap", "side"):
        s.stitch(t.e - 0.010, np.where(np.minimum(u, t.W - u) < np.minimum(v, t.H - v), v, u), thread)
    elif min(t.W, t.H) > 0.05:
        s.stitch(t.e - 0.010, np.where(np.minimum(u, t.W - u) < np.minimum(v, t.H - v), v, u), thread)
    if k == "tally":
        s.stitch(t.e - 0.016, u + v, thread)
        for i, n in enumerate((5, 5, 3)):
            x, y = (u - t.W * 0.5 - (i - 1) * 0.052) / 0.0185, -(v - t.H * 0.50 - 0.004 * (i % 2)) / 0.021
            d = digit(x, y, n)
            s.over((0.83, 0.82, 0.75), ss(0.16, 0.06, d + 0.10 * s.n(0.006, 2, 70 + i)) * 0.9)
    s.folds(ink, light, 0.9, (0.035, 0.12), (0.05, 0.17), 0.5)
    s.edge(light, ink, 0.005, 0.55, 0.5)
    s.over((0.23, 0.185, 0.135), ss(0.08, 0.5, s.n(0.06, 4, 9) - 0.2 * t.N[..., 1]) * 0.4)
    return s.shade(k=0.8)


@painter("vgrey")
def _vgrey(t):
    return armour(t, (0.405, 0.415, 0.375), (0.62, 0.625, 0.565), (0.07, 0.07, 0.065), (0.70, 0.69, 0.60))


@painter("vgreen")
def _vgreen(t):
    return armour(t, (0.275, 0.325, 0.185), (0.475, 0.52, 0.335), (0.045, 0.055, 0.035), (0.56, 0.58, 0.41))


@painter("vsand")
def _vsand(t):
    return armour(t, (0.585, 0.475, 0.315), (0.78, 0.675, 0.49), (0.11, 0.08, 0.055), (0.83, 0.74, 0.56))


@painter("ceramic")
def _ceramic(t):
    s = solid_(t, (0.40, 0.405, 0.39), (0.68, 0.68, 0.645), (0.06, 0.06, 0.06), 0.45, 0.85, 0.005, 26, 0.6)
    # two hits it has taken
    for x0, y0, r in ((0.33, 0.62, 0.015), (0.67, 0.36, 0.012)):
        x, y = (t.fu - x0) * t.W, (t.fv - y0) * t.H
        q, a = np.hypot(x, y), np.arctan2(y, x)
        s.over((0.07, 0.07, 0.075), ss(r * 0.75, r * 0.5, q))
        s.over((0.82, 0.82, 0.79), ss(r * 0.35, r * 0.1, np.abs(q - r * 0.95)) * 0.8)
        for k in range(6):
            b = k * 1.05 + x0 * 9
            s.over((0.09, 0.09, 0.09), ss(0.0022, 0.0008, np.abs(x * np.sin(b) - y * np.cos(b))) * (x * np.cos(b) + y * np.sin(b) > r * 0.6) * ss(r * (2.4 + (k % 3)), r, q) * 0.85)
    return s


@painter("stripes")
def _stripes(t):
    """Cut out of a road barrier: orange and white stripes on steel, riveted."""
    s = Paint(t, (0.80, 0.78, 0.715), 0.5)
    a = ((t.u * 0.8 + t.v) / 0.085) % 1.0
    s.c[:] = np.where((a < 0.5)[..., None], np.array((0.82, 0.335, 0.095), F), s.c)
    s.drift(0.12, 0.05)
    n = s.n(0.025, 4, 11)
    m = ss(0.22, 0.27, n)
    s.over((0.335, 0.33, 0.325), m, 0.45)
    s.over((0.10, 0.085, 0.08), ss(0.028, 0.008, np.abs(n - 0.235)) * 0.75)
    s.over((0.36, 0.19, 0.10), ss(0.1, 0.4, s.n(0.03, 4, 5)) * 0.4)
    for x in (0.1, 0.5, 0.9):
        for y in (0.16, 0.84):
            d = np.hypot((t.fu - x) * t.W, (t.fv - y) * t.H)
            s.over((0.07, 0.065, 0.065), ss(0.0085, 0.0065, d) * 0.8)
            s.over((0.62, 0.61, 0.585), ss(0.0062, 0.0045, d))
            s.z += ss(0.0062, 0.003, d) * 0.0022
    s.edge((0.72, 0.71, 0.68), (0.06, 0.055, 0.055), 0.0045, 0.8, 0.6)
    s.scratches((0.60, 0.60, 0.585), 18, 0.05, 0.65)
    return s.shade(k=0.7)


# ---- the protective suit
def trefoil(x, y, r):
    """Radiation sign of radius r: 0..1."""
    q, a = np.hypot(x, y), np.arctan2(y, x)
    bl = (np.abs(((a + np.pi / 2) / (2 * np.pi / 3) + 0.5) % 1.0 - 0.5) < 0.25) & (q > r * 0.27) & (q < r * 0.86)
    return (bl | (q < r * 0.18)).astype(F)


def rubberised(t, base, light, ink, rough=0.42, drift=0.1):
    s = Paint(t, base, rough)
    s.drift(drift, 0.14, (1.0, 1.0, 0.96))
    s.folds(ink, light, 0.88, (0.04, 0.14), (0.05, 0.15), 0.75)
    s.over(light, ss(0.10, 0.2, t.b1) * 0.6, 0.25)
    return s


def tape_band(s, d, w, color=(0.86, 0.37, 0.10)):
    """Orange tape along d = 0, w half its width."""
    m = ss(w + 0.0008, w - 0.0008, np.abs(d))
    s.over(np.array(color) * 1.0, m, 0.5)
    s.over((0.16, 0.07, 0.04), ss(0.0032, 0.001, np.abs(np.abs(d) - w)) * 0.75)
    s.over((0.97, 0.63, 0.35), m * ss(0.15, 0.4, s.n(0.03, 3, 44)) * 0.5)
    s.over((0.60, 0.585, 0.53), m * ss(0.30, 0.36, s.n(0.016, 3, 45)) * 0.85)
    s.z += m * 0.0008
    return s


@painter("hazcoat")
def _hazcoat(t):
    s = rubberised(t, (0.685, 0.69, 0.645), (0.86, 0.865, 0.825), (0.135, 0.145, 0.16))
    s.stains((0.47, 0.43, 0.32), 0.14, 0.2, 0.45)
    if t.name.startswith("tail"):
        if t.o.get("edge"):
            return s.times(0.75)
        tape_band(s, t.H - t.v - 0.085, 0.019)
        edge_u = t.u if t.name[4] == "0" else t.W - t.u
        s.line(edge_u - 0.016, 0.0035, (0.16, 0.17, 0.18), 0.7)
        s.line(t.H - t.v - 0.018, 0.0035, (0.16, 0.17, 0.18), 0.7)
        for f in (0.36, 0.69):
            s.line((t.fu - f) * t.W, 0.0042, (0.16, 0.17, 0.18), 0.75)
        s.mud(0.385, 0.66, (0.385, 0.31, 0.22), 0.85)
    elif t.name == "torso":
        for f in (0.655, 0.845, 0.155, 0.345):
            tape_band(s, ((t.fu - f + 0.5) % 1 - 0.5) * t.W, 0.016)
        for f in (0.0, 0.25, 0.5):
            s.line(((t.fu - f + 0.5) % 1 - 0.5) * t.W, 0.0042, (0.16, 0.17, 0.18), 0.75)
    elif t.name.startswith("sleeve"):
        for f in (0.50, 0.80):
            tape_band(s, (t.fv - f) * t.H, 0.017)
        s.line((t.fu - 0.5) * t.W, 0.0042, (0.16, 0.17, 0.18), 0.75)
    elif t.o.get("cuff"):
        tape_band(s, t.v - t.H * 0.42, 0.015, (0.50, 0.515, 0.52))
    s.over((0.42, 0.37, 0.27), ss(0.12, 0.5, s.n(0.07, 4, 9)) * 0.35)
    return s.shade((0.07, 0.075, 0.085), 0.75)


@painter("hazin")
def _hazin(t):
    s = rubberised(t, (0.80, 0.335, 0.10), (0.92, 0.55, 0.28), (0.20, 0.06, 0.03), 0.6)
    if not t.o.get("turn"):
        s.times(0.62).mud(0.36, 0.60, (0.27, 0.19, 0.13), 0.75)
    else:
        s.line(t.e - 0.010, 0.0035, (0.24, 0.08, 0.04), 0.7)
        s.over((0.16, 0.07, 0.04), ss(0.006, 0.002, t.e) * 0.6)
        s.mud(0.36, 0.55, (0.34, 0.24, 0.16), 0.6)
    return s.shade(k=0.75)


@painter("haztrousers")
def _haztrousers(t):
    s = rubberised(t, (0.60, 0.605, 0.56), (0.80, 0.805, 0.76), (0.12, 0.13, 0.14))
    for f in (0.0, 0.5):
        s.line(((t.fu - f + 0.5) % 1 - 0.5) * t.W, 0.0042, (0.16, 0.17, 0.18), 0.75)
    s.mud(0.30, 0.70, (0.37, 0.295, 0.21), 0.85)
    return s.shade(k=0.8)


@painter("hazboot")
def _hazboot(t):
    s = Paint(t, (0.165, 0.17, 0.17), 0.35)
    s.drift(0.12, 0.05)
    s.over((0.36, 0.37, 0.37), ss(0.3, 0.8, t.N[..., 1]) * 0.4, 0.25)
    if t.o.get("foot"):
        s.line((t.fv - 0.66) * t.H, 0.004, (0.05, 0.05, 0.05), 0.8)
    else:
        tape_band(s, t.v - t.H * 0.80, 0.010, (0.70, 0.70, 0.65))
    s.mud(0.03, 0.17, MUD, 0.9)
    return s.shade(k=0.85)


@painter("tape")
def _tape(t):
    s = Paint(t, (0.515, 0.53, 0.535), 0.4)
    s.drift(0.12, 0.04)
    s.times(0.82, ss(0.1, 0.0, np.abs(s.nuv(0.035, 0.005, 2, 8))) * 0.5)
    s.over((0.75, 0.765, 0.77), ss(0.1, 0.4, s.n(0.03, 3, 8)) * 0.5)
    s.over((0.10, 0.10, 0.11), ss(0.0042, 0.0012, np.minimum(t.v, t.H - t.v)) * 0.8)
    if not t.name.startswith("wrap"):
        s.over((0.10, 0.10, 0.11), ss(0.0045, 0.0015, t.e) * 0.8)
    else:
        s.mud(0.24, 0.42, (0.39, 0.31, 0.215), 0.6)
    return s.shade(k=0.8)


@painter("lead")
def _lead(t):
    s = rubberised(t, (0.255, 0.268, 0.255), (0.465, 0.48, 0.455), (0.04, 0.045, 0.045), 0.5, 0.14)
    if t.o.get("edge"):
        return s
    ink = (0.06, 0.065, 0.065)
    hem = t.H - t.v
    if t.name.startswith("hood"):
        c = (t.fu - 0.5) * t.W
        tape_band(s, c, 0.015)
        s.line(t.v - 0.028, 0.004, ink, 0.7)
        for q in (0.2, 0.8):
            s.line((t.fu - q) * t.W, 0.004, ink, 0.6)
    else:
        for f in (0.02, 0.25, 0.48):
            s.line(((t.fu - f + 0.5) % 1 - 0.5) * t.W, 0.0042, ink, 0.75)
        tape_band(s, hem - 0.036, 0.014)
        q = hem / 0.12 + 0.5 * s.n(0.05, 4, 14)
        s.over((0.36, 0.29, 0.205), ss(0.8, 0.1, q) * 0.5)
        x, y = local(t, 0.925, 0.52)
        r = 0.058
        d = np.hypot(x, y)
        w = ss(-0.45, -0.25, s.n(0.02, 3, 77))
        s.over((0.90, 0.68, 0.13), ss(r + 0.001, r - 0.001, d) * w, 0.5)
        s.over((0.07, 0.065, 0.06), np.maximum(trefoil(x, y, r), ss(0.0032, 0.0015, np.abs(d - r * 0.94))) * w)
    s.over((0.35, 0.30, 0.22), ss(0.15, 0.5, s.n(0.07, 4, 9)) * 0.35)
    return s.shade(k=0.75)


@painter("lead_in")
def _lead_in(t):
    s = rubberised(t, (0.155, 0.16, 0.16), (0.28, 0.29, 0.28), (0.04, 0.04, 0.045), 0.7)
    return s.shade(k=0.85)


@painter("visor")
def _visor(t):
    s = Paint(t, (0.95, 0.53, 0.11), 0.10)
    x, y = (t.fu - 0.5) * 2, (t.fv - 0.5) * 2
    s.over((0.42, 0.15, 0.035), ss(-0.1, 1.0, y + 0.2 * np.abs(x)) * 0.9)
    s.over((1.0, 0.79, 0.33), ss(0.0, -0.9, y) * 0.75)
    for a, b, k in ((-0.62, 0.09, 0.95), (-0.40, 0.035, 0.85), (0.70, 0.05, 0.6)):
        s.over((1.0, 0.95, 0.82), ss(b, b * 0.7, np.abs(x - a - 0.22 * y)) * ss(0.72, 0.62, np.abs(y)) * k)
    s.over((0.24, 0.09, 0.03), ss(0.82, 1.0, np.maximum(np.abs(x), np.abs(y))) * 0.8)
    s.g += 0.14 + 0.42 * ss(0.2, -0.8, y) * ss(1.0, 0.7, np.abs(x))
    return s


# ------------------------------------------------------------------ out
SLOPE = 1.5                      # steepest slope the normal map can hold
def _find_godot():
    env = os.environ.get("GODOT")
    if env:
        return env
    names = ["Godot_v4.8-stable_win64_console.exe", "Godot_v4.8-stable_win64.exe"]
    cands = []
    for drive in "CDEFGH":
        for sub in (r"soft\Godot\Godot_v4.8-stable_win64", r"Godot\editor", r"Godot\Godot_v4.8-stable_win64", r"Godot"):
            for name in names:
                cands.append(f"{drive}:\\{sub}\\{name}")
    for path in cands:
        if os.path.exists(path):
            return path
    return r"D:\soft\Godot\Godot_v4.8-stable_win64\Godot_v4.8-stable_win64_console.exe"


GODOT = _find_godot()
HERE = os.path.dirname(os.path.abspath(__file__))


def slopes(t, s):
    """Fine shape against the coarse mesh, in texel directions: what bump() in common.gdshaderinc wants."""
    px, py = t.W / t.w, t.H / t.h
    z = s.z
    gx = np.gradient(z, px, axis=1) if t.w > 2 else np.zeros_like(z)
    gy = np.gradient(z, py, axis=0) if t.h > 2 else np.zeros_like(z)
    N = t.N - unit(t.tu) * np.clip(gx, -1, 1)[..., None] - unit(t.tv) * np.clip(gy, -1, 1)[..., None]
    q = N / np.maximum((N * t.n).sum(-1, keepdims=True), 0.25) - t.n
    q -= t.n * (q * t.n).sum(-1, keepdims=True)
    E, G, H = (t.tu ** 2).sum(-1), (t.tv ** 2).sum(-1), (t.tu * t.tv).sum(-1)
    det = np.maximum(E * G - H * H, E * G * 0.03 + 1e-16)
    m = np.sqrt(np.maximum(E, G) / det)
    X, Y = (q * t.tu).sum(-1) * m, (q * t.tv).sum(-1) * m
    bad = (E < 1e-9) | (G < 1e-9)
    return np.where(bad, 0, X), np.where(bad, 0, Y)


def put(A, t, G):
    """Writes a sheet into the picture, with its rim repeated around it."""
    p = t.pad
    G = np.pad(G, ((p, p), (p, p), (0, 0)), mode="edge") if not t.p.closed else np.concatenate([np.pad(G, ((p, p), (0, 0), (0, 0)), mode="edge")[:, np.arange(-p, t.w + p) % t.w]], 0)
    A[t.y - p:t.y + t.h + p, t.x - p:t.x + t.w + p] = G


def mesh_of(ts, M, th):
    """One layer as triangles in the rest pose of the skeleton."""
    out = dict(v=[], n=[], t=[], uv=[], c=[], b=[], w=[], i=[])
    o = 0
    for t in ts:
        p = t.p
        nv, nu = t.L.shape[:2]
        r, c, v, u = t.lo()
        g = np.meshgrid(r, c, indexing="ij")
        W = np.stack([map_coordinates(p.W[..., k], g, order=1, mode="nearest") for k in range(p.W.shape[2])], -1)
        k = np.argsort(-W, -1)[..., :4]
        w = np.take_along_axis(W, k, -1)
        if w.shape[-1] < 4:
            w = np.concatenate([w, np.zeros(w.shape[:2] + (4 - w.shape[-1],))], -1)
            k = np.concatenate([k, np.zeros(k.shape[:2] + (4 - k.shape[-1],), int)], -1)
        w = np.where(w < 0.004, 0, w)
        w = w / np.maximum(w.sum(-1, keepdims=True), 1e-9)
        b = np.array(p.bones)[k]
        b = np.where(w > 0, b, b[..., :1])
        A = blend(M, b, w)
        P = unskin(t.L, A)
        N = unit(np.linalg.solve(A[..., :3, :3].astype(np.float64), t.LN[..., None].astype(np.float64))[..., 0].astype(F))
        uv = np.stack(np.broadcast_arrays((t.x + u[None] * t.w) / TW, (t.y + v[:, None] * t.h) / th), -1)
        f = np.clip(min(t.W, t.H) / 0.05, 0.22, 1.0) * p.o.get("ink", 1.0)
        # triangles: front side clockwise
        a = np.arange(nv * nu).reshape(nv, nu)
        q = np.stack([a[:-1, :-1], a[:-1, 1:], a[1:, :-1], a[1:, 1:]], -1).reshape(-1, 4)
        X = t.L.reshape(-1, 3)
        short = np.linalg.norm(X[q[:, 0]] - X[q[:, 3]], axis=1) <= np.linalg.norm(X[q[:, 1]] - X[q[:, 2]], axis=1)
        T = np.where(short[:, None], q[:, [0, 3, 1, 0, 2, 3]], q[:, [0, 2, 1, 1, 2, 3]]).reshape(-1, 3)
        if p.flip:
            T = T[:, [0, 2, 1]]
        ar = np.linalg.norm(np.cross(X[T[:, 1]] - X[T[:, 0]], X[T[:, 2]] - X[T[:, 0]]), axis=1)
        T = T[ar > 2e-8]
        out["v"].append(P.reshape(-1, 3)); out["n"].append(N.reshape(-1, 3)); out["uv"].append(uv.reshape(-1, 2))
        out["c"].append(np.tile(np.array([[f, 0, 0, 1]], F), (nv * nu, 1)))
        out["b"].append(b.reshape(-1, 4)); out["w"].append(w.reshape(-1, 4)); out["i"].append(T.reshape(-1) + o)
        o += nv * nu
    out = {k: np.concatenate(v) for k, v in out.items() if v}
    # the ink line needs one normal per place, however many sheets meet there
    key = np.round(out["v"] / 0.0004).astype(np.int64)
    _, inv = np.unique(key, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    sm = np.zeros((inv.max() + 1, 3), np.float64)
    np.add.at(sm, inv, out["n"])
    n = sm[inv]
    ln = np.linalg.norm(n, axis=1, keepdims=True)
    out["t"] = np.where(ln > 0.2, n / np.maximum(ln, 1e-9), out["n"])
    return out


def make(model, M, nodes, lies_on, root=os.path.join(HERE, "..")):
    import json, subprocess, time
    from PIL import Image
    t0 = time.time()
    ts = [Tex(p) for p in model]
    used = pack(ts)
    th = int(np.ceil(used / 128) * 128)
    print("%d sheets, %d x %d, %.0f %% used" % (len(ts), TW, th, 100 * sum(t.w * t.h for t in ts) / TW / th))
    if th > 8192:
        raise SystemExit("too much for one picture")
    for t in ts:
        t.prepare()
    layers = {}
    for t in ts:
        layers.setdefault(t.p.layer, []).append(t)
    for name, q in layers.items():
        base = [t for b in lies_on[name] for t in layers.get(b, [])]
        key = [np.concatenate([np.concatenate([t.p.P.reshape(-1), [t.w, t.h, t.p.flip]]) for t in q + base]).astype(F), repr([t.name for t in q])]

        def go():
            occlusion(q, q + base)
            return [np.concatenate([t.ao.reshape(-1) for t in q])]
        ao = cached("ao_" + name, go, *key)[0]
        o = 0
        for t in q:
            t.ao = ao[o:o + t.w * t.h].reshape(t.h, t.w)
            o += t.w * t.h
    print("shape read %.0f s" % (time.time() - t0))
    A, N = np.zeros((th, TW, 4), np.uint8), np.zeros((th, TW, 4), np.uint8)
    N[..., :3] = 128
    N[..., 3] = 255
    q8 = lambda x: (np.clip(x, 0, 1) * 255 + 0.5).astype(np.uint8)
    for t in ts:
        s = PAINT[t.mat](t)
        x, y = slopes(t, s)
        put(A, t, np.concatenate([q8(s.c), q8(s.g)[..., None]], -1))
        put(N, t, np.stack([q8(0.5 + 0.5 * np.clip(x / SLOPE, -1, 1)), q8(0.5 - 0.5 * np.clip(y / SLOPE, -1, 1)), q8(s.r), q8(t.ao)], -1))
    print("painted %.0f s" % (time.time() - t0))
    Image.fromarray(A).save(os.path.join(root, "assets", "tex", "hero_a.png"))
    Image.fromarray(N).save(os.path.join(root, "assets", "tex", "hero_n.png"))
    # meshes: raw numbers for hero_res.gd
    head, blob, tri = {"layers": {}, "nodes": {str(k): [float(x) for x in v] for k, v in nodes.items()}}, [], 0
    o = 0
    for name, q in layers.items():
        m = mesh_of(q, M, th)
        m["t"] = np.concatenate([m["t"], np.ones((len(m["t"]), 1))], 1)
        h = {}
        for k, G in m.items():
            G = G.astype(np.int32 if k in "bi" else F)
            h[k] = [o, G.size]
            blob.append(G.tobytes())
            o += G.size * 4
        head["layers"][name] = h
        print("%-10s %6d triangles %6d vertices" % (name, len(m["i"]) // 3, len(m["v"])))
    d = os.path.join(tempfile.gettempdir(), "gp_hero_conv")
    os.makedirs(d, exist_ok=True)
    open(os.path.join(d, "hero.bin"), "wb").write(b"".join(blob))
    json.dump(head, open(os.path.join(d, "hero.json"), "w"))
    open(os.path.join(d, "project.godot"), "w").write('config_version=5\n[application]\nconfig/name="gp_hero_conv"\n[debug]\nfile_logging/enable_file_logging.pc=false\n')
    import shutil
    shutil.copy(os.path.join(HERE, "hero_res.gd"), os.path.join(d, "hero_res.gd"))
    os.makedirs(os.path.join(root, "assets", "hero"), exist_ok=True)
    r = subprocess.run([GODOT, "--headless", "--path", d, "-s", "res://hero_res.gd"], capture_output=True, text=True, encoding="utf-8", errors="replace")
    f = os.path.join(d, "hero.res")
    if not os.path.exists(f):
        raise SystemExit(r.stdout + r.stderr)
    shutil.move(f, os.path.join(root, "assets", "hero", "hero.res"))
    print("done %.0f s" % (time.time() - t0), os.path.getsize(os.path.join(root, "assets", "hero", "hero.res")) // 1024, "KB")
    return ts
