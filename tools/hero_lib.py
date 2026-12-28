"""Toolbox of tools/gen_hero.py: a small sculpting kit in numpy.

  noise      value noise and fbm on 3D points (no seams on a body)
  Cloth      grid of cloth, position based dynamics: hangs, folds, lies on capsules and ellipsoids
  Pose       the skeleton of People3D.MAN in a pose, linear blend skinning there and back
  Patch      a sheet of the model: a grid of points with its own rectangle of the atlas
  crease     a fold drawn over a sheet

Units: metres, y up, the front looks to +Z, the left side is +X; a grid is [row (v), column (u), xyz].
"""
import hashlib, os, tempfile
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

F = np.float32


def ss(a, b, x):
    t = np.clip((np.asarray(x, dtype=F) - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def unit(v, axis=-1):
    return v / np.maximum(np.linalg.norm(v, axis=axis, keepdims=True), 1e-9)


# ------------------------------------------------------------------ noise
_perm = np.random.default_rng(7).permutation(4096).astype(np.int32)
_vals = np.random.default_rng(8).random(4096).astype(F) * 2.0 - 1.0


def noise(p, seed=0):
    """Smooth value noise, about -1..1, cells of size 1."""
    p = np.asarray(p, dtype=F) + F(seed * 17.31 + 100.0)
    i = np.floor(p).astype(np.int32)
    f = p - i
    f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0)
    out = np.zeros(p.shape[:-1], dtype=F)
    for dz in (0, 1):
        hz = _perm[(i[..., 2] + dz) & 4095]
        wz = f[..., 2] if dz else 1.0 - f[..., 2]
        for dy in (0, 1):
            hy = _perm[(hz + i[..., 1] + dy) & 4095]
            wy = f[..., 1] if dy else 1.0 - f[..., 1]
            for dx in (0, 1):
                h = _perm[(hy + i[..., 0] + dx) & 4095]
                wx = f[..., 0] if dx else 1.0 - f[..., 0]
                out += _vals[h] * wx * wy * wz
    return out


def fbm(p, octaves=4, seed=0, gain=0.5):
    p = np.asarray(p, dtype=F)
    out = np.zeros(p.shape[:-1], dtype=F)
    a, s = 1.0, 0.0
    for o in range(octaves):
        out += noise(p * F(2.0 ** o), seed + o * 3) * F(a)
        s += a
        a *= gain
    return out / F(s * 0.6)


# ------------------------------------------------------------------ bodies that cloth lies on
class Solid:
    """Capsules (with two radii) and ellipsoids."""

    def __init__(s):
        s.caps, s.ells = [], []

    def cap(s, a, b, ra, rb=None):
        s.caps.append((np.array(a, F), np.array(b, F), F(ra), F(ra if rb is None else rb)))
        return s

    def ell(s, c, r):
        s.ells.append((np.array(c, F), np.array(r, F)))
        return s

    def push(s, X, gap, hold=None):
        """Moves points out of the solids; marks in hold which were touched."""
        for a, b, ra, rb in s.caps:
            d = b - a
            t = np.clip(((X - a) @ d) / float(d @ d), 0.0, 1.0)
            o = X - (a + t[..., None] * d)
            ln = np.sqrt((o * o).sum(-1)) + 1e-9
            r = ra + (rb - ra) * t + gap
            k = ln < r
            if k.any():
                X[k] += (o[k] / ln[k, None]) * (r[k] - ln[k])[:, None]
                if hold is not None:
                    hold |= k
        for c, r in s.ells:
            rr = r + gap
            q = (X - c) / rr
            ln = np.sqrt((q * q).sum(-1)) + 1e-9
            k = ln < 1.0
            if k.any():
                g = unit(q[k] / rr)
                # distance to the skin along the gradient, good enough close to it
                dist = (1.0 - ln[k]) / np.linalg.norm(q[k] / ln[k, None] / rr, axis=-1)
                X[k] += g * dist[:, None]
                if hold is not None:
                    hold |= k
        return X


# ------------------------------------------------------------------ cloth
class Cloth:
    """X: where it starts; Lu: rest lengths along the rows (nv, nu-1 or nu when closed), Lv: along the columns (nv-1, nu)."""

    def __init__(s, X, Lu, Lv, closed=False, mass=None, bend=0.06, shear=0.5, gap=0.006):
        s.X = X.astype(F).copy()
        s.nv, s.nu = X.shape[:2]
        s.closed = closed
        s.w = np.ones((s.nv, s.nu), F) if mass is None else mass.astype(F)      # inverse mass, 0: pinned
        s.Lu, s.Lv = Lu.astype(F), Lv.astype(F)
        s.bend, s.shear, s.gap = bend, shear, gap
        s.V = np.zeros_like(s.X)
        s.cut = None          # (nv, nu-1 or nu) links along the rows that are cut open
        s.tether = []         # [(row it hangs from, how strictly)]
        s.pat = None          # the flat pattern it is cut from (nv, nu, 2), see cut_from
        s.D = None
        s.pin_x = s.X.copy()

    def cut_from(s, pat):
        """Rest lengths from a flat pattern (open sheets whose rows and columns do not cross at right angles)."""
        s.pat = pat.astype(F)
        q = lambda d: np.sqrt((d * d).sum(-1)).astype(F)
        s.Lu = q(pat[:, 1:] - pat[:, :-1])
        s.Lv = q(pat[1:] - pat[:-1])
        s.D = (q(pat[1:, 1:] - pat[:-1, :-1]), q(pat[1:, :-1] - pat[:-1, 1:]))
        return s

    def _u_pairs(s):
        n = s.nu
        if s.closed:
            return [(np.arange(0, n - n % 2, 2), np.arange(1, n, 2)), (np.arange(1, n, 2), (np.arange(1, n, 2) + 1) % n)]
        return [(np.arange(0, n - 1, 2), np.arange(1, n, 2)), (np.arange(1, n - 1, 2), np.arange(2, n, 2))]

    @staticmethod
    def _fix(A, B, wa, wb, L, k, least=False):
        d = B - A
        ln = np.sqrt((d * d).sum(-1)) + 1e-9
        c = (ln - L) / (ln * np.maximum(wa + wb, 1e-9)) * k
        if least:                       # only keeps them apart
            c = np.minimum(c, 0.0)
        d *= c[..., None]
        return d

    def _link(s, ia, ib, L, k, least=False, cut=None):
        X = s.X
        A, B = X[ia], X[ib]
        wa, wb = s.w[ia], s.w[ib]
        d = s._fix(A, B, wa, wb, L, k, least)
        if cut is not None:
            d *= cut[..., None]
        X[ia] = A + d * wa[..., None]
        X[ib] = B - d * wb[..., None]

    def relax(s, solid=None, times=1, k=1.0):
        nv, nu = s.nv, s.nu
        for it in range(times):
            for a, b in s._u_pairs():
                a = a[:len(b)]
                s._link((slice(None), a), (slice(None), b), s.Lu[:, a], k, cut=None if s.cut is None else s.cut[:, a])
            for o in (0, 1):
                a = np.arange(o, nv - 1, 2)
                s._link((a, slice(None)), (a + 1, slice(None)), s.Lv[a], k)
            if s.shear > 0.0:
                for o in (0, 1):
                    r = np.arange(o, nv - 1, 2)[:, None]
                    c = np.arange(nu if s.closed else nu - 1)[None, :]
                    c1 = (c + 1) % nu
                    lu = 0.5 * (s.Lu[r, c] + s.Lu[r + 1, c])
                    for di, (q0, q1, lv) in enumerate(((c, c1, s.Lv[r, c]), (c1, c, s.Lv[r, c1]))):
                        # columns in two groups, so that no point is moved twice at once
                        for p in (0, 1):
                            lim = c.shape[1] - (1 if s.closed and nu % 2 else 0)
                            g = slice(p, lim, 2)
                            L = np.sqrt(lu * lu + lv * lv) if s.D is None else s.D[di][r, c]
                            s._link((r, q0[:, g]), (r + 1, q1[:, g]), L[:, g], s.shear, cut=None if s.cut is None else s.cut[r, c][:, g])
            if s.bend > 0.0 and it % 2 == 0:
                for step in (2, 4):
                    for o in range(step * 2):
                        a = np.arange(o, nv - step, step * 2)
                        if len(a):
                            L = s.Lv[a] * step
                            s._link((a, slice(None)), (a + step, slice(None)), L, s.bend, True)
                        a = np.arange(o, nu if s.closed else nu - step, step * 2)
                        if s.closed:
                            a = a[a + step <= nu]
                        if len(a):
                            s._link((slice(None), a), (slice(None), (a + step) % nu), s.Lu[:, a] * step, s.bend, True,
                                    cut=None if s.cut is None else s.cut[:, a])
            if s.tether:
                # nothing is further from where it hangs than the cloth between is long: keeps fine grids from stretching
                for row, way in s.tether:
                    L = np.abs(np.concatenate([np.zeros((1, nu), F), np.cumsum(s.Lv, 0)]) - np.concatenate([np.zeros((1, nu), F), np.cumsum(s.Lv, 0)])[row]) * 1.01
                    d = s.X - s.X[row]
                    ln = np.sqrt((d * d).sum(-1)) + 1e-9
                    s.X -= d * (np.maximum(1.0 - L / ln, 0.0) * way)[..., None]
        pinned = s.w == 0.0
        s.X[pinned] = s.pin_x[pinned]

    def run(s, solid, steps=200, iters=8, dt=1.0 / 60.0, g=(0.0, -9.8, 0.0), damp=0.97, force=None, hook=None, stick=0.6):
        g = np.array(g, F)
        for n in range(steps):
            old = s.X.copy()
            acc = g if force is None else g + force(s.X, n)
            move = (s.w > 0.0)[..., None]
            s.X += (s.V * damp + acc * dt * dt) * move
            hold = np.zeros(s.w.shape, bool)
            for it in range(iters):
                s.relax()
                if solid is not None:
                    solid.push(s.X, s.gap, hold if it == iters - 1 else None)
                if hook is not None:
                    hook(s.X)
            s.V = s.X - old
            if solid is not None:
                s.V[hold] *= stick
            ln = np.linalg.norm(s.V, axis=-1, keepdims=True)
            s.V *= np.minimum(1.0, 0.03 / np.maximum(ln, 1e-9))
        return s

    def finer(s):
        """The same cloth with twice the points each way."""
        nv, nu = s.nv * 2 - 1, (s.nu * 2 if s.closed else s.nu * 2 - 1)
        X = resample(s.X, nv, nu, s.closed)
        w = resample(s.w[..., None], nv, nu, s.closed)[..., 0]
        Lu = resample_len(s.Lu, nv, nu if s.closed else nu - 1, 1, s.closed) * 0.5
        Lv = resample_len(s.Lv, nv - 1, nu, 0, s.closed) * 0.5
        c = Cloth(X, Lu, Lv, s.closed, (w > 0.25).astype(F) if (s.w == 0).any() else None, s.bend, s.shear, s.gap)
        c.tether = [(r * 2 if r >= 0 else r, k) for r, k in s.tether]
        if s.pat is not None:
            c.cut_from(resample(s.pat, nv, nu))
        if s.cut is not None:
            c.cut = np.repeat(np.repeat(s.cut, 2, 0)[:nv], 2, 1)[:, :Lu.shape[1]]
        return c


def resample(G, nv, nu, closed=False, order=1):
    """A grid with other numbers of rows and columns. closed: the last column is followed by the first."""
    hv, hu = G.shape[:2]
    v = np.linspace(0.0, hv - 1.0, nv)
    u = np.arange(nu) * (hu / nu) if closed else np.linspace(0.0, hu - 1.0, nu)
    if closed:
        G = np.concatenate([G[:, -3:], G, G[:, :4]], 1)
        u = u + 3.0
    c = np.meshgrid(v, u, indexing="ij")
    return np.stack([map_coordinates(G[..., k], c, order=order, mode="nearest") for k in range(G.shape[2])], -1).astype(F)


def resample_len(L, nv, nu, axis, closed):
    hv, hu = L.shape
    v = np.linspace(0, hv - 1, nv) if axis == 1 else (np.arange(nv) + 0.5) * hv / nv - 0.5
    u = (np.arange(nu) + 0.5) * hu / nu - 0.5 if axis == 1 else (np.arange(nu) * hu / nu if closed else np.linspace(0, hu - 1, nu))
    c = np.meshgrid(np.clip(v, 0, hv - 1), np.clip(u, 0, hu - 1), indexing="ij")
    return map_coordinates(L, c, order=1, mode="nearest").astype(F)


# ------------------------------------------------------------------ the skeleton (People3D)
HIPS, SPINE, CHEST, HEAD, ARM_L, FORE_L, HAND_L, ARM_R, FORE_R, HAND_R, THIGH_L, SHIN_L, FOOT_L, THIGH_R, SHIN_R, FOOT_R, JAW = range(17)
MAN = dict(hip_h=0.93, hip_w=0.1, pelvis=0.97, spine=1.08, chest=1.25, head=1.54, sh_w=0.205, sh_h=1.425, ua=0.285, fa=0.255, th=0.43, shin=0.42)
HY = 1.665


def rest_joints():
    d = MAN
    r = np.zeros((17, 3), F)
    r[HIPS] = (0, d["pelvis"], 0)
    r[SPINE] = (0, d["spine"], 0)
    r[CHEST] = (0, d["chest"], 0)
    r[HEAD] = (0, d["head"], 0)
    r[JAW] = (0, d["head"] + 0.06, 0.02)
    for s, a, t in ((1, ARM_L, THIGH_L), (-1, ARM_R, THIGH_R)):
        x, h = d["sh_w"] * s, d["hip_w"] * s
        r[a] = (x, d["sh_h"], 0)
        r[a + 1] = (x, d["sh_h"] - d["ua"], 0)
        r[a + 2] = (x, d["sh_h"] - d["ua"] - d["fa"], 0)
        r[t] = (h, d["hip_h"], 0)
        r[t + 1] = (h, d["hip_h"] - d["th"], 0)
        r[t + 2] = (h, d["hip_h"] - d["th"] - d["shin"], 0)
    return r


REST = rest_joints()


class Pose:
    """Bone matrices as Rig3D sets them. M[b]: rest -> posed (3x4)."""

    def __init__(s):
        s.R = np.repeat(np.eye(3, dtype=F)[None], 17, 0)
        s.T = REST.copy()

    @staticmethod
    def _seg(d, n):
        return np.stack([n, -d, np.cross(n, -d)], 1)          # columns x, y, z

    def limb(s, b0, h, pole, sgn=1.0, start=None):
        """Two bones from their joint toward h (Rig3D._limb)."""
        la = np.linalg.norm(REST[b0 + 1] - REST[b0])
        lb = np.linalg.norm(REST[b0 + 2] - REST[b0 + 1])
        st = s.T[b0] if start is None else np.array(start, F)
        v = np.array(h, F) - st
        ln = np.clip(np.linalg.norm(v), abs(la - lb) + 0.02, (la + lb) * 0.998)
        d = unit(v)
        pole = np.array(pole, F)
        perp = unit(pole - d * (pole @ d))
        ca = np.clip((la * la + ln * ln - lb * lb) / (2 * la * ln), -1, 1)
        e = st + d * la * ca + perp * la * np.sqrt(1 - ca * ca)
        end = st + d * ln
        n = unit(np.cross(d, perp)) * sgn
        s.R[b0] = s._seg(unit(e - st), n)
        s.R[b0 + 1] = s.R[b0 + 2] = s._seg(unit(end - e), n)
        s.T[b0], s.T[b0 + 1], s.T[b0 + 2] = st, e, end
        return s

    def mats(s):
        """4x4 per bone, rest space -> posed space."""
        M = np.zeros((17, 4, 4), F)
        M[:, :3, :3] = s.R
        M[:, :3, 3] = s.T - np.einsum("bij,bj->bi", s.R, REST)
        M[:, 3, 3] = 1
        return M


def blend(M, bi, bw):
    """Skinning matrix of every vertex: bi (..., k) bones, bw (..., k) weights."""
    return np.einsum("...k,...kij->...ij", bw.astype(F), M[bi])


def skin(P, A):
    return np.einsum("...ij,...j->...i", A[..., :3, :3], P) + A[..., :3, 3]


def unskin(P, A):
    """Back to the rest pose."""
    return np.linalg.solve(A[..., :3, :3].astype(np.float64), (P - A[..., :3, 3])[..., None].astype(np.float64))[..., 0].astype(F)


# ------------------------------------------------------------------ shape of a sheet
def normals(P, closed=False):
    """Normals of a grid; outward for rows from the bottom up and columns counter-clockwise seen from above."""
    if closed:                    # last column = first column
        Q = np.concatenate([P[:, -2:-1], P, P[:, 1:2]], 1)
        du = (Q[:, 2:] - Q[:, :-2])
    else:
        du = np.gradient(P, axis=1)
    dv = np.gradient(P, axis=0)
    n = np.cross(du, dv)
    ln = np.linalg.norm(n, axis=-1, keepdims=True)
    bad = ln[..., 0] < 1e-12
    n = n / np.maximum(ln, 1e-12)
    if bad.any():                 # poles
        n[0][bad[0]] = n[min(1, len(n) - 1)].mean(0)
        n[-1][bad[-1]] = n[max(len(n) - 2, 0)].mean(0)
    return n.astype(F)


def smooth(G, sv, su, closed=False):
    if closed:
        m = G.shape[1]
        G = np.concatenate([G, G, G], 1)
        G = gaussian_filter(G, (sv, su, 0), mode="nearest")
        return G[:, m:2 * m]
    return gaussian_filter(G, (sv, su, 0), mode="nearest")


def bulge(P, closed=False, size=0.02):
    """How far each point stands out of (+) or lies below (-) its surroundings within `size` metres, as a part of size."""
    if closed:
        P = P[:, :-1]
    su = np.linalg.norm(np.diff(P, axis=1), axis=-1).mean()
    sv = np.linalg.norm(np.diff(P, axis=0), axis=-1).mean()
    Q = smooth(P, size / max(sv, 1e-5), size / max(su, 1e-5), closed)
    N = normals(np.concatenate([P, P[:, :1]], 1) if closed else P, closed)
    if closed:
        N = N[:, :-1]
    h = ((P - Q) * N).sum(-1) / size
    return np.concatenate([h, h[:, :1]], 1) if closed else h


def close(P):
    return np.concatenate([P, P[:, :1]], 1)


def crease(P, path, width, depth, out=1.0, taper=(0.15, 0.25)):
    """Draws a fold over an open sheet: a valley along path [(u, v), ...] (parts of its size) with a swell on one side.
    out: -1 if the normals of the grid look inwards."""
    uv = curve([(a, b, 0) for a, b in path], 80)[:, :2]
    c = [uv[:, 1] * (P.shape[0] - 1), uv[:, 0] * (P.shape[1] - 1)]
    L = np.stack([map_coordinates(P[..., k], c, order=1, mode="nearest") for k in range(3)], -1)
    T = unit(np.gradient(L, axis=0))
    N = normals(P) * out
    d, i = cKDTree(L).query(P.reshape(-1, 3))
    d, i = d.reshape(P.shape[:2]), i.reshape(P.shape[:2])
    x = d * np.sign((np.cross(N, T[i]) * (P - L[i])).sum(-1)) / width
    q = i / 79.0
    h = np.exp(-((x - 1.15) / 0.85) ** 2) - 0.85 * np.exp(-(x / 0.5) ** 2)
    return (P + N * (h * depth * ss(0, taper[0], q) * ss(1, 1 - taper[1], q))[..., None]).astype(F)


def ring(y, w, d, n, xo=0.0, zo=0.0, e=0.82, a0=0.0, a1=2 * np.pi, ends=False):
    """Points around a body: half width w, half depth d, e 1 round .. 0.5 boxy. Angle 0 = left side (+x), 90 deg = back."""
    a = np.linspace(a0, a1, n, endpoint=ends)
    c, s = np.cos(a), np.sin(a)
    return np.stack([xo + np.sign(c) * np.abs(c) ** e * w, np.full(n, y), zo - np.sign(s) * np.abs(s) ** e * d], -1).astype(F)


def curve(pts, n):
    """Smooth line through points (Catmull-Rom), n points at equal distances."""
    p = np.array(pts, F)
    p = np.concatenate([2 * p[:1] - p[1:2], p, 2 * p[-1:] - p[-2:-1]])
    out = []
    for i in range(1, len(p) - 2):
        t = np.linspace(0, 1, 24, endpoint=False)[:, None]
        a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    q = np.concatenate(out + [p[-2:-1]])
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
    w = np.linspace(0, s[-1], n)
    return np.stack([np.interp(w, s, q[:, k]) for k in range(q.shape[1])], -1).astype(F)


def frames(line, up=(0, 1, 0)):
    """Tangent, side and up along a line without twisting."""
    t = unit(np.gradient(line, axis=0))
    u = np.array(up, F)
    s = np.zeros_like(line)
    a = np.cross(u, t[0])
    if np.linalg.norm(a) < 1e-3:
        a = np.cross(np.array([1, 0, 0.1], F), t[0])
    a = unit(a)
    for i in range(len(line)):
        a = unit(a - t[i] * (a @ t[i]))
        s[i] = a
    return t, s, np.cross(t, s)


# ------------------------------------------------------------------ pictures of grids
def dense(P, step, attrs=()):
    """Points on a sheet not further apart than step, and other grids read at the same places."""
    du = np.linalg.norm(np.diff(P, axis=1), axis=-1)
    dv = np.linalg.norm(np.diff(P, axis=0), axis=-1)
    nu = int(np.clip(np.ceil(np.percentile(du, 98) / step), 1, 64)) * (P.shape[1] - 1) + 1
    nv = int(np.clip(np.ceil(np.percentile(dv, 98) / step), 1, 64)) * (P.shape[0] - 1) + 1
    c = np.meshgrid(np.linspace(0, P.shape[0] - 1, nv), np.linspace(0, P.shape[1] - 1, nu), indexing="ij")
    out = []
    for G in (P,) + tuple(attrs):
        if G.ndim == 2:
            G = G[..., None]
        k = map_coordinates
        out.append(np.stack([k(G[..., i], c, order=1) for i in range(G.shape[2])], -1).reshape(-1, G.shape[2]).astype(F))
    return out


def view(yaw, pitch):
    """Rows right, up, back (toward the viewer) of a camera; yaw 0 looks at the front (+Z side), degrees."""
    y, p = np.radians(yaw), np.radians(pitch)
    b = np.array([np.sin(y) * np.cos(p), np.sin(p), np.cos(y) * np.cos(p)])
    r = np.array([np.cos(y), 0, -np.sin(y)])
    return np.stack([r, np.cross(b, r), b]).astype(F)


def cached(tag, fn, *key):
    """Result of fn() from the cache folder; key: everything it depends on."""
    h = hashlib.sha1()
    for k in key:
        h.update(k.tobytes() if isinstance(k, np.ndarray) else repr(k).encode())
    d = os.path.join(tempfile.gettempdir(), "gp_hero_cache")
    os.makedirs(d, exist_ok=True)
    f = os.path.join(d, "%s_%s.npz" % (tag, h.hexdigest()[:16]))
    if os.path.exists(f):
        z = np.load(f)
        return [z[k] for k in z.files]
    out = fn()
    out = list(out) if isinstance(out, (list, tuple)) else [out]
    for o in os.listdir(d):
        if o.startswith(tag + "_"):
            os.remove(os.path.join(d, o))
    np.savez(f, *out)
    return out
