#!/usr/bin/env python3
"""Sculpts the eight thieves and writes models/thief1.glb to thief8.glb and models/thieves.json.

The same way of working as make_entity.py: everything is a signed distance field, but
here every garment is a piece of its own, so that the edges between them stay sharp.
Each piece is turned into a fine mesh, thinned out where it is flat, and skinned.
Run from the project folder; needs numpy and scipy. Y is up, they face -Z, 1 unit is
1 metre, and they all have the same bones.

Vertex data for shaders/thief.gdshader:
  UV = rest position x, y     UV2 = rest position z, what it is made of (see STUFF)
  COLOR = its colour, and how open the surface is to the light
"""
import json
import os
import struct
import sys
from multiprocessing import get_context
os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
import numpy as np
from scipy.sparse import coo_matrix

STUFF = ["cloth", "denim", "knit", "skin", "rubber", "metal", "skull", "plaid", "webbing", "hair", "eye", "fur", "puffer", "glass", "stripes", "canvas"]

# --- Skeleton ---
BONES = [
    ("hips", None, (0, .96, .005)), ("spine", "hips", (0, 1.07, .010)), ("chest", "spine", (0, 1.23, .015)),
    ("neck", "chest", (0, 1.465, .020)), ("head", "neck", (0, 1.555, .008)), ("pack", "chest", (0, 1.40, .13)),
]
DOWN = {}  # which way the arms hang at rest
for s, n in ((1, "R"), (-1, "L")):
    shoulder = np.array([s * .172, 1.415, .012])
    way = np.array([s * .50, -.866, .02])
    elbow = shoulder + .285 * way
    low = np.array([s * .46, -.875, -.12])
    low /= np.linalg.norm(low)
    wrist = elbow + .255 * low
    DOWN[n] = low
    BONES += [("uparm" + n, "chest", tuple(shoulder)), ("forearm" + n, "uparm" + n, tuple(elbow)), ("hand" + n, "forearm" + n, tuple(wrist)),
              ("fingers" + n, "hand" + n, tuple(wrist + .092 * low)),
              ("thigh" + n, "hips", (s * .090, .915, .0)), ("shin" + n, "thigh" + n, (s * .100, .495, -.010)), ("foot" + n, "shin" + n, (s * .104, .085, .018)),
              ("tail" + n, "hips", (s * .090, .930, .060))]  # coat tails: they hang from the hips, whatever the knees do
NAMES = [b[0] for b in BONES]
POS = {b[0]: np.array(b[2], float) for b in BONES}
EYE = np.array([.0315, 1.650, -.0745])

# --- Noise ---
_grid = np.random.default_rng(7).random((32, 32, 32))


def noise(p):
    """Smooth, from 0 to 1, about one bump per unit."""
    i = np.floor(p).astype(int)
    f = p - i
    f = f * f * (3 - 2 * f)
    out = 0
    for c in range(8):
        o = np.array([c & 1, c >> 1 & 1, c >> 2])
        w = np.prod(np.where(o, f, 1 - f), axis=1)
        j = (i + o) & 31
        out = out + w * _grid[j[:, 0], j[:, 1], j[:, 2]]
    return out


DETAIL = .54  # of the triangles asked for below; they come to about 12000 each

# --- Pieces ---
pieces = {}
now = None


class Piece:
    def __init__(self, name, stuff, colour, h, tris, follow=None, rough=0., deep=.014, soft=.032):
        self.stuff, self.colour, self.h, self.tris = STUFF.index(stuff), colour, h, tris
        self.follow, self.rough, self.deep, self.soft = follow, rough, deep, soft
        self.prims, self.cuts, self.planes, self.folds, self.more = [], [], [], [], None


def piece(name, stuff, colour, h=.010, tris=600, **more):
    global now
    assert name not in pieces, name
    now = pieces[name] = Piece(name, stuff, colour, h, tris, **more)
    return now


V = lambda *a: np.array(a, float)


def frame(way, up=(0, 1, 0)):
    """A turned frame with its Y along `way` and its Z near `up`."""
    y = np.array(way, float)
    y /= np.linalg.norm(y)
    z = np.array(up, float)
    z = z - y * (z @ y)
    if np.linalg.norm(z) < 1e-3:
        z = V(0, 0, 1) - y * y[2]
    z /= np.linalg.norm(z)
    return np.stack([np.cross(y, z), y, z], 1)


def cone(bone, a, b, r1, r2=None, k=.03):
    now.prims.append(("cone", NAMES.index(bone), k, (V(*a), V(*b), r1, r1 if r2 is None else r2)))


def ball(bone, c, r, k=.03, turn=None):
    r = (r, r, r) if np.isscalar(r) else r
    now.prims.append(("ball", NAMES.index(bone), k, (V(*c), V(*r), np.eye(3) if turn is None else turn)))


def box(bone, c, half, edge=.01, k=.01, turn=None):
    now.prims.append(("box", NAMES.index(bone), k, (V(*c), V(*half), np.eye(3) if turn is None else turn, edge)))


def tube(bone, a, b, r, edge=.003, k=.005, hole=0.):
    """A cylinder with flat ends."""
    now.prims.append(("tube", NAMES.index(bone), k, (V(*a), V(*b), r, edge, hole)))


def add_to(name):
    """Go on with a piece that was started before."""
    global now
    now = pieces[name]


def curve(bone, pts, r1, r2=None, k=.01):
    n = len(pts) - 1
    r2 = r1 if r2 is None else r2
    for i in range(n):
        cone(bone, pts[i], pts[i + 1], r1 + (r2 - r1) * i / n, r1 + (r2 - r1) * (i + 1) / n, k)


def cut(c, r, k=.01, turn=None):
    r = (r, r, r) if np.isscalar(r) else r
    now.cuts.append((k, (V(*c), V(*r), np.eye(3) if turn is None else turn)))


def below(y, tilt=0., k=.004):
    """Take away everything under a height."""
    now.planes.append((V(0, -1, tilt), -y, k))


def above(y, tilt=0., k=.004):
    now.planes.append((V(0, 1, tilt), y, k))


def crumple(c, radius, way, wave, amp):
    way = V(*way)
    now.folds.append((V(*c), radius, way / np.linalg.norm(way), wave, amp))


def smooth(pts, n):
    """n points along a rounded line through pts."""
    pts = np.array(pts, float)
    t = np.linspace(0, len(pts) - 1, n)
    i = np.clip(t.astype(int), 0, len(pts) - 2)
    f = (t - i)[:, None]
    a, b, c, d = pts[np.maximum(i - 1, 0)], pts[i], pts[i + 1], pts[np.minimum(i + 2, len(pts) - 1)]
    return b + .5 * f * (c - a + f * (2 * a - 5 * b + 4 * c - d + f * (3 * (b - c) + d - a)))


def slope(p, which):
    return np.stack([field(p + d, which) - field(p - d, which) for d in np.eye(3) * .003], 1)


def hug(pts, which, off=0.):
    """Move points onto the surface of what is there already. Returns them and the way out."""
    p = np.array(pts, float).reshape(-1, 3)
    for _ in range(12):
        g = slope(p, which)
        g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
        p = p - g * (field(p, which) - off)[:, None] * .8
    return p, g


def ribbon(bone, pts, which, wide, thick=.005, n=14, off=.002, k=.003):
    """A strap lying on other pieces."""
    p, g = hug(smooth(pts, n), which, off)
    for i in range(n - 1):
        way = p[i + 1] - p[i]
        long = np.linalg.norm(way)
        if long > 1e-4:
            box(bone, (p[i] + p[i + 1]) / 2, (wide / 2, long / 2 + .004, thick), thick * .9, k, frame(way, g[i] + g[i + 1]))


def patch(bone, at, which, size, thick=.003, roll=0., off=.0015):
    p, g = hug([at], which, off)
    t = frame((np.sin(roll), np.cos(roll), 0), g[0])
    t = np.stack([t[:, 0], np.cross(g[0] / np.linalg.norm(g[0]), t[:, 0]), g[0] / np.linalg.norm(g[0])], 1)
    box(bone, p[0], (size[0] / 2, size[1] / 2, thick), thick * .8, .002, t)


# --- Distance field ---

def ellipsoid(p, a):
    v = (p - a[0]) @ a[2]
    k0 = np.linalg.norm(v / a[1], axis=1)
    k1 = np.linalg.norm(v / a[1] ** 2, axis=1)
    return np.where(k0 < 1e-4, -a[1].min(), k0 * (k0 - 1) / np.maximum(k1, 1e-6))


def smin(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.minimum(a, b) - h * h * k * .25


def distance(p, q):
    kind, _, _, a = q
    if kind == "ball":
        return ellipsoid(p, a)
    if kind == "box":
        at = np.abs((p - a[0]) @ a[2]) - (a[1] - a[3])
        return np.linalg.norm(np.maximum(at, 0), axis=1) + np.minimum(at.max(1), 0) - a[3]
    d = a[1] - a[0]
    if kind == "tube":
        long = np.linalg.norm(d)
        along = (p - a[0]) @ (d / long)
        out = np.linalg.norm(p - a[0] - along[:, None] * d / long, axis=1)
        at = np.stack([np.abs(out - a[4]) - (a[2] - a[4]) if a[4] else out - a[2], np.abs(along - long / 2) - long / 2], 1) + a[3]
        return np.linalg.norm(np.maximum(at, 0), axis=1) + np.minimum(at.max(1), 0) - a[3]
    t = np.clip(((p - a[0]) @ d) / max(d @ d, 1e-12), 0, 1)
    return np.linalg.norm(p - a[0] - t[:, None] * d, axis=1) - (a[2] + (a[3] - a[2]) * t)


def reach(q):
    kind, _, k, a = q
    if kind in ("cone", "tube"):
        r = max(a[2:4]) if kind == "cone" else a[2]
        return np.minimum(a[0], a[1]) - r - k, np.maximum(a[0], a[1]) + r + k
    r = a[1].max() if kind == "ball" else np.linalg.norm(a[1])
    return a[0] - r - k, a[0] + r + k


def bounds(names):
    lo, hi = np.full(3, 9.), np.full(3, -9.)
    for n in names:
        for q in pieces[n].prims:
            a, b = reach(q)
            lo, hi = np.minimum(lo, a), np.maximum(hi, b)
    return lo, hi


def field(p, which, bones=False):
    """Distance to one piece, or to the nearest of several."""
    if not isinstance(which, str):
        return np.min([field(p, w) for w in which], axis=0)
    it = pieces[which]
    out = np.full(len(p), 9.)
    per_bone = np.full((len(p), len(BONES)), 9.) if bones else None
    lo, hi = p.min(0) - .06, p.max(0) + .06
    for q in it.prims:
        if not bones:
            a, b = reach(q)
            if np.any(a > hi) or np.any(b < lo):  # too far to matter: keep a rough idea of it
                out = np.minimum(out, np.linalg.norm(np.maximum(np.maximum(a - p, p - b), 0), axis=1) + .03)
                continue
        d = distance(p, q)
        out = smin(out, d, q[2])
        if bones:
            per_bone[:, q[1]] = np.minimum(per_bone[:, q[1]], d)
    if bones:
        return per_bone
    if it.folds or it.rough or it.more:
        near = np.abs(out) < .06
        q, push = p[near], np.zeros(near.sum())
        for c, radius, way, wave, amp in it.folds:
            share = np.exp(-(((q - c) / radius) ** 2).sum(1))
            phase = (q @ way) / wave + 1.3 * noise(q * 7. + c * 3) + .5 * noise(q * 17.)
            push += amp * share * (np.abs(np.sin(np.pi * phase)) ** .7 - .55)
        if it.rough:
            push += it.rough * (noise(q * 9. + 3) * .6 + noise(q * (23., 15., 23.)) * .4 - .5) * 2
        if it.more:
            push += it.more(q)
        out[near] -= push
    for k, a in it.cuts:
        out = -smin(-out, ellipsoid(p, a), k)
    for n, d, k in it.planes:
        out = -smin(-out, -(p @ n - d), k)
    return out


# --- Mesh ---

def surface(name):
    """Naive surface nets, as in make_entity.py."""
    h = pieces[name].h
    lo, hi = bounds([name])
    axes = [np.arange(a - .022, b + .022 + h, h) for a, b in zip(lo, hi)]
    n = [len(a) for a in axes]
    val = np.empty(n)
    for i in range(0, n[0], 14):
        for j in range(0, n[1], 14):
            for l in range(0, n[2], 14):
                g = np.stack(np.meshgrid(axes[0][i:i + 14], axes[1][j:j + 14], axes[2][l:l + 14], indexing="ij"), -1)
                val[i:i + 14, j:j + 14, l:l + 14] = field(g.reshape(-1, 3), name).reshape(g.shape[:3])
    inside = val < 0
    total, count = np.zeros([k - 1 for k in n] + [3]), np.zeros([k - 1 for k in n])
    for ax in range(3):
        a, s = np.moveaxis(val, ax, 0), np.moveaxis(inside, ax, 0)
        cross = s[:-1] != s[1:]
        t = np.where(cross, a[:-1] / np.where(cross, a[:-1] - a[1:], 1), 0)
        cross, t = np.moveaxis(cross, 0, ax), np.moveaxis(t, 0, ax)
        o = [x for x in range(3) if x != ax]
        for i in (0, 1):
            for j in (0, 1):
                sl = [slice(None)] * 3
                sl[o[0]], sl[o[1]] = slice(i, n[o[0]] - 1 + i), slice(j, n[o[1]] - 1 + j)
                c = cross[tuple(sl)]
                count += c
                total[..., ax] += t[tuple(sl)]
                total[..., o[0]] += c * i
                total[..., o[1]] += c * j
    used = count > 0
    ids = np.full(used.shape, -1)
    ids[used] = np.arange(used.sum())
    verts = (np.argwhere(used) + total[used] / count[used][:, None]) * h + [a[0] for a in axes]
    faces = []
    for ax in range(3):
        o = [(ax + 1) % 3, (ax + 2) % 3]
        s = np.moveaxis(inside, ax, 0)
        cross = np.argwhere(np.moveaxis(s[:-1] != s[1:], 0, ax))
        e0, e1 = np.eye(3, dtype=int)[o[0]], np.eye(3, dtype=int)[o[1]]
        quad = np.stack([ids[tuple((cross - d).T)] for d in (e0 + e1, e1, 0 * e0, e0)], 1)
        flip = ~inside[tuple(cross.T)]
        quad[flip] = quad[flip][:, ::-1]
        faces.append(quad)
    quads = np.concatenate(faces)
    return tidy(verts, np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]]))


def tidy(v, t):
    t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
    index, t = np.unique(t, return_inverse=True)
    return v[index], t.reshape(-1, 3)


def quadric_cost(Q, p):
    q = np.concatenate([p, np.ones((len(p), 1))], 1)
    return np.einsum("ni,nij,nj->n", q, Q, q)


def thin_out(v, t, target, longest):
    """Collapse the edges that matter least, many at a time, until about `target` triangles are left."""
    for _ in range(200):
        if len(t) <= target:
            break
        n = len(v)
        a, b, c = v[t[:, 0]], v[t[:, 1]], v[t[:, 2]]
        normal = np.cross(b - a, c - a)
        area = np.linalg.norm(normal, axis=1)
        normal /= np.maximum(area, 1e-14)[:, None]
        plane = np.concatenate([normal, -(normal * a).sum(1)[:, None]], 1)
        K = np.einsum("ni,nj->nij", plane, plane) * area[:, None, None]
        Q = np.zeros((n, 4, 4))
        for i in range(3):
            np.add.at(Q, t[:, i], K)
        e = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), 1)
        e, times = np.unique(e, axis=0, return_counts=True)
        rim = np.zeros(n, bool)
        rim[e[times == 1]] = True
        link = coo_matrix((np.ones(len(e) * 2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (n, n)).tocsr()
        shared = np.asarray(link[e[:, 0]].multiply(link[e[:, 1]]).sum(1)).ravel()
        long = np.linalg.norm(v[e[:, 0]] - v[e[:, 1]], axis=1)
        ok = (times <= 2) & (shared == times) & (long < longest) & ((times == 1) | ~(rim[e[:, 0]] & rim[e[:, 1]]))
        QQ = Q[e[:, 0]] + Q[e[:, 1]]
        spots = np.stack([(v[e[:, 0]] + v[e[:, 1]]) / 2, v[e[:, 0]], v[e[:, 1]]])
        costs = np.stack([quadric_cost(QQ, s) for s in spots])
        only = rim[e[:, 0]] != rim[e[:, 1]]  # a rim stays where it is
        costs[0][only] = 9
        costs[1][only & rim[e[:, 1]]] = 9
        costs[2][only & rim[e[:, 0]]] = 9
        best = costs.argmin(0)
        spot = spots[best, np.arange(len(e))]
        cost = costs.min(0) + 4e-5 * long ** 4
        # Not if it would turn a triangle over
        around = np.argsort(t.reshape(-1), kind="stable") // 3
        many = np.bincount(t.reshape(-1), minlength=n)
        start = np.cumsum(many) - many
        for i in range(2):
            u = e[:, i]
            of = np.repeat(np.arange(len(e)), many[u])
            mine = around[start[u][of] + np.arange(len(of)) - np.repeat(np.cumsum(many[u]) - many[u], many[u])]
            corners = t[mine]
            there = (corners == e[of, 1 - i][:, None]).any(1)  # this one goes
            pts = np.where((corners == u[of][:, None])[:, :, None], spot[of][:, None], v[corners])
            after = np.cross(pts[:, 1] - pts[:, 0], pts[:, 2] - pts[:, 0])
            bad = ~there & ((after * normal[mine]).sum(1) < .30 * np.linalg.norm(after, axis=1) + 1e-12)
            ok[of[bad]] = False
        cost[~ok] = np.inf
        rank = np.empty(len(e))
        rank[np.lexsort((e[:, 1], e[:, 0], cost))] = np.arange(len(e))
        rank[~ok] = np.inf
        rank[rank > .4 * len(e)] = np.inf
        first = np.full(n, np.inf)
        for i in range(2):
            np.minimum.at(first, e[:, i], rank)
        wide = first.copy()
        for i in range(2):
            np.minimum.at(wide, e[:, i], first[e[:, 1 - i]])
        chosen = np.isfinite(rank) & (rank == wide[e[:, 0]]) & (rank == wide[e[:, 1]])
        pick = np.flatnonzero(chosen)
        if len(pick) == 0:
            break
        pick = pick[np.argsort(rank[pick])][:max(1, (len(t) - target + 1) // 2)]
        v[e[pick, 0]] = spot[pick]
        to = np.arange(n)
        to[e[pick, 1]] = e[pick, 0]
        v, t = tidy(v, to[t])
    return v, t


def finish(name):
    it = pieces[name]
    v, t = surface(name)
    # What lies under something else is never seen
    lo, hi = v.min(0), v.max(0)
    for other in pieces:
        a, b = bounds([other])
        if other == name or np.any(a > hi) or np.any(b < lo) or len(t) == 0:
            continue
        near = np.all((v > a) & (v < b), axis=1)
        if near.any():
            deep = np.zeros(len(v), bool)
            deep[near] = field(v[near], other) < -it.deep
            t = t[~deep[t].all(1)]
    v, t = tidy(v, t)
    full = len(t)
    v, t = thin_out(v, t, round(it.tris * DETAIL), .085)
    if len(t) == 0:
        return None
    e = max(.0012, it.h * .35)
    for _ in range(3):
        g = np.stack([field(v + d, name) - field(v - d, name) for d in np.eye(3) * e], 1)
        g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
        v = v - g * np.clip(field(v, name), -.004, .004)[:, None]
    e = max(.0015, it.h * .5)
    normal = np.stack([field(v + d, name) - field(v - d, name) for d in np.eye(3) * e], 1)
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
    openness = np.ones(len(v))
    every = [n for n in pieces if np.all(bounds([n])[0] < v.max(0) + .1) and np.all(bounds([n])[1] > v.min(0) - .1)]
    for step in (.010, .03, .07):
        openness *= .40 + .60 * np.clip(field(v + normal * step, every) / step, 0, 1)
    rgb = it.colour(v) if callable(it.colour) else np.tile(V(*it.colour), (len(v), 1))
    bones = field(v, it.follow or name, True)
    if name in ("trousers", "tights"):  # neither leg pulls at the other
        for s, n in SIDES:
            other = v[:, 0] * s > .004
            for b in ("thigh", "shin", "foot"):
                bones[other & (v[:, 1] < .87), NAMES.index(b + "L" if s > 0 else b + "R")] = 9
    order = np.argsort(bones, 1, kind="stable")[:, :4]
    d = np.take_along_axis(bones, order, 1)
    w = np.exp(-np.maximum(d - d[:, :1], 0) / it.soft)
    w[(w < .03) | (d > 8)] = 0
    w /= w.sum(1, keepdims=True)
    print("  %-10s %6d -> %5d" % (name, full, len(t)))
    return v, normal, np.concatenate([np.clip(rgb, 0, 1), openness[:, None]], 1), np.full(len(v), it.stuff), order, w, t


# --- Bodies and faces ---

SIDES = ((1, "R"), (-1, "L"))
BLACK = (.022, .022, .025)
RUBBER = (.030, .030, .032)
STEEL = (.42, .43, .44)


def head(skin, brow, paint=(.10, .07, .07), ears=True):
    def tone(p):
        q = p * (1, 1, 1)
        rgb = np.tile(V(*skin), (len(p), 1)) * (.86 + .28 * noise(p * 40))[:, None]
        side = np.abs(q[:, 0])
        eye = np.exp(-(((side - EYE[0]) / .023) ** 2 + ((q[:, 1] - EYE[1] + .002) / .0145) ** 2) ** 1.5) * (q[:, 2] < -.03)
        rgb += (V(*paint) - rgb) * (.92 * eye)[:, None]  # up all night, and something black round the eyes
        hair = np.exp(-((q[:, 1] - EYE[1] - .0205 - .10 * (side - .032) * (side > .02)) / .0042) ** 2) * (side > .013) * (side < .050) * (q[:, 2] < -.05)
        rgb += (V(*brow) - rgb) * (.85 * hair)[:, None]
        rgb *= (1 + V(.25, -.05, -.05) * np.exp(-(((q - (0, 1.618, -.11)) / .022) ** 2).sum(1))[:, None])  # a cold nose
        return rgb
    piece("head", "skin", tone, .0048, 1500, soft=.02)
    ball("head", (0, 1.682, .010), (.0755, .090, .093), .03)
    ball("head", (0, 1.618, -.030), (.058, .066, .062), .03)
    cone("head", (-.030, 1.566, -.060), (.030, 1.566, -.060), .021, k=.03)  # chin
    for s, n in SIDES:
        cone("head", (s * .054, 1.595, .000), (s * .028, 1.562, -.050), .018, k=.03)  # jaw
        cone("head", (s * .012, 1.669, -.084), (s * .046, 1.671, -.068), .0085, .008, .016)  # brow
        cone("head", (s * .030, 1.622, -.074), (s * .058, 1.634, -.040), .012, k=.02)  # cheekbone
        if ears:
            ball("head", (s * .078, 1.645, .014), (.007, .030, .019), .008, frame((0, 1, 0), (s * .9, 0, -.5)))
            ball("head", (s * .076, 1.622, .008), (.007, .010, .009), .008)
        cut((s * .032, 1.650, -.100), (.019, .0125, .022), .012)
    cone("head", (0, 1.660, -.083), (0, 1.622, -.106), .0068, .0095, .012)  # nose
    ball("head", (0, 1.615, -.096), (.016, .009, .012), .010)
    cone("head", (-.012, 1.588, -.089), (.012, 1.588, -.089), .0075, k=.010)  # mouth
    cone("neck", (0, 1.44, .025), (0, 1.60, .010), .053, .050, .02)
    for s, n in SIDES:  # lids, half shut
        piece("lid" + n, "skin", tone, .0030, 110, deep=.006)
        ball("head", EYE * (s, 1, 1), .0152)
        cut(EYE * (s, 1, 1) + (0, -.0024, -.013), (.0145, .0046, .016), .002, frame((-s * .10, 1, 0), (0, 0, 1)))
        piece("eye" + n, "eye", (.62, .58, .54), .0030, 90, deep=.02)
        ball("head", EYE * (s, 1, 1), .0128)


def hands(glove, skin, nail=None, tris=520):
    """Loosely closed, as if round a grip, with gloves that stop short of the fingertips."""
    for s, n in SIDES:
        low = DOWN[n]
        t = frame(low, (0, 0, -1))  # along the arm, and towards the thumb
        inward = V(-s, 0, 0) - low * (-s * low[0])
        inward /= np.linalg.norm(inward)
        thumb = np.cross(inward, low) * (1 if np.cross(inward, low)[2] < 0 else -1)
        at = lambda u, v, w: POS["hand" + n] + u * low + v * thumb + w * inward
        hand, tips = "hand" + n, "fingers" + n
        fingers = []
        for i in range(4):
            v, big = .030 - .0200 * i, (1, 1.06, 1., .84)[i]
            fingers.append([at(.086 - .003 * abs(i - 1), v, -.004), at(.086 + .036 * big, v, .006), at(.086 + .046 * big, v * .98, .030 * big), at(.086 + .030 * big, v * .96, .046 * big)])
        piece("glove" + n, "rubber", glove, .0046, tris, soft=.012)
        cone(hand, POS[hand] - low * .030, POS[hand] + low * .012, .0335, .030, .02)
        box(hand, at(.052, .0, .000), (.019, .046, .041), .015, .02, np.stack([inward, low, thumb], 1))
        cone(hand, at(.022, .030, .010), at(.052, .046, .026), .016, .014, .014)
        for i, f in enumerate(fingers):
            cone(tips, f[0], f[0] + (f[1] - f[0]) * .80, .0118, .0112, .008)
            ball(hand, f[0] + inward * -.004, .0112, .008)  # knuckles
        cone(hand, at(.052, .046, .026), at(.066, .043, .036), .0125, .012, .008)
        piece("fingers" + n, "skin", lambda p: np.tile(V(*skin), (len(p), 1)) * (.8 + .4 * noise(p * 60))[:, None], .0046, 360, soft=.01)
        for f in fingers:
            curve(tips, f, .0092, .0076, .004)
        curve(hand, [at(.056, .045, .029), at(.082, .040, .044), at(.098, .026, .050)], .0100, .0082, .004)


def shirt(name, stuff, colour, hem, g=0., tris=1500, arms=True, h=.0105, neck=True, **more):
    """A top. `g` is how much bigger than the body it is."""
    it = piece(name, stuff, colour, h, tris, **more)
    ball("hips", (0, .960, .004), (.150 + g, .120, .112 + g), .06)
    ball("spine", (0, 1.110, .004), (.140 + g, .170, .104 + g), .06)
    ball("chest", (0, 1.300, .008), (.158 + g, .160, .112 + g), .06)
    cone("chest", (-.125, 1.415, .016), (.125, 1.415, .016), .052 + g, k=.05)
    if neck:
        cone("chest", (0, 1.42, .018), (0, 1.480, .016), .064 + g * .5, .060, .04)
    if arms:
        for s, n in SIDES:
            a, b, c = POS["uparm" + n], POS["forearm" + n], POS["hand" + n]
            ball("uparm" + n, a, .054 + g * .85, .05)
            cone("uparm" + n, a, b, .051 + g * .85, .043 + g * .75, .04)
            cone("forearm" + n, b, c - DOWN[n] * .045, .043 + g * .75, .036 + g * .8, .04)
            crumple(b, .080, b - a + V(0, 0, .12), .046, .019)
            crumple(c - DOWN[n] * .085, .070, DOWN[n] + V(0, 0, s * .15), .042, .022)
            crumple(a + V(-s * .03, -.10, -.02), .095, (s * .8, .5, 0), .060, .014)
    below(hem)
    return it


def cuffs(colour, g, hem=None, stuff="knit"):
    for s, n in SIDES:
        c = POS["hand" + n]
        piece("cuff" + n, stuff, colour, .0060, 150)
        cone("forearm" + n, c - DOWN[n] * .050, c - DOWN[n] * .004, .036 + g * .55, .035 + g * .3)
    if hem:
        piece("hem", stuff, colour, .0085, 300)
        ball("hips", (0, .960, .004), (.150 + g, .150, .112 + g), .06)
        above(hem + .052)
        below(hem - .004)


def trousers(colour, stuff="cloth", g=0., low=.0, waist=1.00, tris=1700, name="trousers", bunch=.020, h=.0105):
    it = piece(name, stuff, colour, h, tris, rough=.004, soft=.03)
    ball("hips", (0, .945, .006), (.142 + g * .3, .105, .110 + g * .3), .05)
    for s, n in SIDES:
        a, b, c = POS["thigh" + n], POS["shin" + n], POS["foot" + n]
        ball("hips", (s * .070, .905, .040), (.078, .090, .083 + g * .2), .05)
        cone("thigh" + n, a, b + V(0, 0, .0), .083 + g * .35, .060 + g * .85, .04)
        cone("shin" + n, b, c + V(0, .075, .0), .058 + g, .048 + g + low, .04)
        ball("shin" + n, b + V(0, -.12, .025), (.055 + g, .11, .055 + g), .04)
        crumple((s * .10, .20, .0), (.16, .10, .16), (s * .22, 1, .25), .056, bunch)
        crumple((s * .10, .50, .045), (.13, .10, .10), (0, 1, -.35), .050, bunch * .85)
        crumple((s * .07, .84, -.06), (.12, .10, .10), (s * .7, .7, 0), .045, bunch * .6)
        crumple((s * .10, .68, -.02), (.12, .14, .12), (s * .35, 1, .3), .075, bunch * .5)
    above(waist)
    cut((0, .30, 0), (.011, .46, .30), .006)  # one leg is not sewn to the other
    return it


def feet(kind, upper, sole, lace, shaft=.17):
    boots = kind == "boots"
    for s, n in SIDES:
        f, x = "foot" + n, s * .106
        piece("shoe" + n, "rubber" if boots else "canvas", upper, .0078, 420)
        ball(f, (x, .056, -.118), (.046, .043, .070) if boots else (.045, .036, .072), .03)
        cone(f, (s * .102, .062, .052), (x, .060, -.075), .040, .041, .03)
        cone(f, (s * .102, .08, .022), (s * .102, .115, .025), .046, .049, .03)
        cone("shin" + n, (s * .102, .12, .025), (s * .102, shaft, .024), .049, .054 if boots else .050, .03)
        if not boots:
            cone(f, (s * .103, .115, -.060), (s * .103, .135, -.015), .030, .036, .03)  # fat tongue
        below(.014)
        piece("sole" + n, "rubber", sole, .0056, 330)
        high = .021 if boots else .017
        box(f, (x, high, -.098), (.050, high, .098), min(high, .017), .02)
        box(f, (s * .102, high * (1.2 if boots else 1), .038), (.043, high * (1.2 if boots else 1), .056), min(high, .017), .02)
        ball(f, (x, high, -.150), (.048, high, .055), .02)
        piece("lace" + n, "cloth", lace, .0040, 170, deep=.006, follow="shoe" + n)
        for i in range(4 if boots else 3):
            y, z = (.098 + .026 * i, -.088 + .021 * i) if boots else (.094 + .013 * i, -.098 + .022 * i)
            p, _ = hug(smooth([(x - .030, y - .004, z + .012), (x, y + .030, z - .01), (x + .030, y - .004, z + .012)], 5), "shoe" + n, .001)
            curve(f, p, .0042, k=.002)


def pack(colour, trim, size=(.145, .215, .078), y=1.205, z=.215, straps="top", pocket=True, off=.002):
    w, tall, d = size
    top, bottom = y + tall, y - tall
    piece("pack", "canvas", colour, .0105, 700, rough=.005)
    box("pack", (0, y, z), (w, tall, d), .050, .02)
    ball("pack", (0, bottom + .09, z + .01), (w * 1.02, .10, d * 1.08), .05)
    crumple((0, y, z + d), .17, (.3, 1, 0), .075, .007)
    piece("lid", "canvas", trim, .0095, 330, rough=.003)  # a flap over the top
    box("pack", (0, top - .020, z + .006), (w + .008, .040, d + .010), .034, .02)
    box("pack", (0, top - .075, z + d + .006), (w * .82, .058, .010), .009, .02)
    if pocket:
        piece("pocket", "canvas", trim, .0095, 300)
        box("pack", (0, bottom + .105, z + d + .020), (w * .78, .082, .032), .024, .02)
    piece("buckles", "webbing", BLACK, .0048, 420, deep=.006)
    body = ["pack", "lid"] + (["pocket"] if pocket else [])
    for s in (1, -1):
        ribbon("pack", [(s * w * .52, top + .02, z - d * .4), (s * w * .52, top + .01, z + d + .02), (s * w * .52, y + .02, z + d + .05), (s * w * .52, bottom + .06, z + d + .06), (s * w * .52, bottom - .01, z + d * .6)], body, .024, .003, 12)
    curve("pack", smooth([(-.03, top + .012, z - .02), (-.028, top + .042, z - .02), (.028, top + .042, z - .02), (.03, top + .012, z - .02)], 8), .0065)
    piece("clips", "metal", STEEL, .0042, 160, deep=.006)
    for s in (1, -1):
        patch("pack", (s * w * .52, y + .055, z + d + .05), body + ["buckles"], (.036, .022), .004)
    p = straps if isinstance(straps, list) else [straps]
    piece("straps", "webbing", (.030, .030, .034), .0062, 620, follow=p[0], deep=.007)
    for s in (1, -1):
        ribbon("chest", [(s * .090, 1.36, .125), (s * .095, 1.47, .060), (s * .098, 1.475, -.020), (s * .108, 1.38, -.115), (s * .118, 1.26, -.130), (s * .140, 1.15, -.090), (s * .165, 1.09, .000), (s * .135, 1.07, .110)], p, .044, .0065, 20, off)
    piece("strapclips", "metal", (.20, .20, .21), .0042, 140, follow=p[0], deep=.006)
    for s in (1, -1):
        patch("chest", (s * .116, 1.27, -.14), p + ["straps"], (.050, .016), .004, off=.002)
        patch("chest", (s * .103, 1.40, -.13), p + ["straps"], (.050, .010), .003, off=.002)
    return z + d


def cans(spots, colours):
    """Spray cans. Each spot is the middle of the bottom, and which way is up."""
    for i, ((at, up), colour) in enumerate(zip(spots, colours)):
        at, up = V(*at), V(*up) / np.linalg.norm(up)
        piece("can%d" % i, "metal", lambda p, at=at, up=up, colour=colour: np.where(((((p - at) @ up) > .035) & (((p - at) @ up) < .105))[:, None], V(*colour) * .8, V(.50, .50, .50)), .0062, 170)
        tube("pack", at, at + up * .135, .0315, .006)
        cone("pack", at + up * .130, at + up * .144, .026, .015, .006)
        piece("cap%d" % i, "rubber", colour, .0055, 80)
        tube("pack", at + up * .140, at + up * .172, .0185, .004)


def chain(bone, pts, n, colour=STEEL, r=.0085):
    piece("chain", "metal", colour, .0034, n * 34, deep=.02)
    p = smooth(pts, n + 1)
    for i in range(n):
        way = p[i + 1] - p[i]
        side = frame(way, (0, 1, 0) if i % 2 else (1, 0, 0))[:, 2] * r * .55
        a, b = p[i] - way * .12, p[i + 1] + way * .12
        for m in (-1, 1):
            cone(bone, a + side * m, b + side * m, .0030, k=.002)
        cone(bone, a - side, a + side, .0030, k=.002)
        cone(bone, b - side, b + side, .0030, k=.002)


def fuzz(amount, fine=60.):
    return lambda p: amount * (noise(p * fine) - .5) * 2 + amount * .6 * (noise(p * fine * 2.3) - .5)


# --- The four of them ---

def skull():
    """One: hood up, a skull over the mouth, and a crowbar."""
    red = (.46, .035, .03)
    cotton = (.034, .034, .038)
    head((.46, .33, .27), (.035, .025, .02), (.035, .025, .028), ears=False)
    piece("bandana", "skull", (.030, .030, .032), .0070, 700, rough=.002, follow="bandana")
    ball("head", (0, 1.618, -.028), (.070, .076, .076), .03)
    cone("head", (0, 1.600, -.078), (0, 1.562, -.076), .026, .030, .04)
    cone("head", (0, 1.622, -.088), (0, 1.612, -.092), .023, k=.03)
    cone("neck", (0, 1.54, -.020), (0, 1.47, -.045), .070, .045, .04)
    crumple((0, 1.52, -.06), .07, (.5, 1, 0), .034, .008)
    crumple((.05, 1.58, -.03), .05, (.9, .5, 0), .030, .005)
    above(1.634, -.10)
    rng = np.random.default_rng(3)
    piece("fringe", "hair", (.030, .026, .028), .0062, 620, deep=.02)  # in his eyes
    ball("head", (0, 1.712, .012), (.081, .070, .096), .02)
    below(1.695, -.35)
    for i in range(17):
        a = -1.25 + 2.5 * i / 16 + rng.uniform(-.08, .08)
        root = V(.070 * np.sin(a), 1.738, -.072 * np.cos(a) + .010)
        tip = V(.086 * np.sin(a) + rng.uniform(-.006, .022), 1.680 - rng.uniform(.0, .034) - .02 * abs(a), -.098 * np.cos(a) + .008)
        lock = smooth([root, (root + tip) / 2 + V(.010 * np.sin(a), .008, -.014 * np.cos(a)), tip], 6)
        now_planes, now.planes = now.planes, []
        curve("head", lock, .0125, .0020, .006)
        now.planes = now_planes
    shirt("top", "cloth", cotton, .875, .034, 2300, rough=.005)
    crumple((0, .96, -.02), (.22, .07, .20), (.25, 1, 0), .050, .013)
    crumple((0, 1.20, -.13), (.16, .12, .08), (.75, .5, 0), .075, .008)
    cuffs((.028, .028, .031), .034, .875)
    piece("hood", "cloth", cotton, .0085, 1500, rough=.004, deep=.02, soft=.02)
    ball("head", (0, 1.690, .022), (.112, .128, .130), .05)
    ball("head", (0, 1.715, .110), (.070, .075, .070), .07)
    ball("head", (0, 1.590, .020), (.108, .110, .125), .06)
    cone("chest", (0, 1.475, .030), (0, 1.52, .030), .118, .108, .06)
    cone("chest", (-.05, 1.455, -.050), (.05, 1.455, -.050), .055, k=.05)
    crumple((0, 1.52, .0), (.17, .06, .17), (.2, 1, .2), .042, .012)
    crumple((0, 1.68, .12), (.15, .12, .08), (.4, 1, 0), .055, .008)
    ball("head", (0, 1.765, -.060), (.075, .042, .060), .05)  # it hangs over the forehead
    cut((0, 1.660, -.040), (.090, .116, .115), .010)
    cut((0, 1.632, -.135), (.072, .092, .085), .016)
    piece("armband", "cloth", red, .0062, 300, deep=.006, follow="top", rough=.002)
    a, b = POS["uparmL"], POS["forearmL"]
    t = frame(b - a)
    ribbon("uparmL", [a + (b - a) * (.52 + .06 * np.sin(w)) + .12 * (t[:, 0] * np.cos(w) + t[:, 2] * np.sin(w)) for w in np.linspace(0, 2 * np.pi, 15)], "top", .046, .006, 15)
    p, g = hug([a + (b - a) * .52 + V(-.13, .06, -.03)], ["top", "armband"], .004)
    ball("uparmL", p[0], (.017, .015, .015), .01)
    for x in (-.35, .55):
        cone("uparmL", p[0], p[0] + V(-.030, -.075, .05 * x), .009, .013, .008)
    piece("strings", "cloth", red, .0042, 200, follow="top", deep=.01)
    piece("tips", "metal", STEEL, .0040, 50, follow="top", deep=.01)
    for s, end in ((1, 1.30), (-1, 1.335)):
        add_to("strings")
        p, _ = hug(smooth([(s * .044, 1.485, -.135), (s * .050, 1.42, -.15), (s * .056, end, -.15)], 8), ["top", "hood"], .004)
        curve("chest", p, .0042, k=.002)
        add_to("tips")
        cone("chest", p[-1], p[-1] + V(0, -.022, 0), .0050, k=.002)
    piece("pouch", "cloth", cotton, .0085, 320, follow="top")
    p, g = hug([(0, 1.035, -.14)], "top", -.002)
    box("spine", p[0], (.112, .082, .016), .014, .01, np.stack([V(1, 0, 0), np.cross(-g[0], V(1, 0, 0)), -g[0]], 1))
    for s in (1, -1):
        cut(p[0] + V(s * .128, .055, 0), (.045, .050, .06), .008)
    olive = (.105, .108, .070)
    trousers(olive, g=.030, low=.004)
    piece("pockets", "cloth", (.092, .095, .062), .0085, 460, follow="trousers")
    for s, n in SIDES:
        p, g = hug([(s * .20, .655, .010)], "trousers", .004)
        t = np.stack([np.cross(V(0, 1, 0), g[0]), V(0, 1, 0), g[0]], 1)
        box("thigh" + n, p[0], (.066, .080, .018), .014, .01, t)
        box("thigh" + n, p[0] + V(0, .066, 0) + g[0] * .010, (.070, .026, .014), .008, .004, t)
    chain("hips", [(.095, .955, -.115), (.150, .850, -.115), (.205, .815, -.02), (.195, .880, .09), (.155, .960, .10)], 15)
    feet("shoes", BLACK, (.58, .56, .50), red)
    hands((.030, .028, .028), (.44, .31, .25))
    back = pack((.040, .042, .048), (.032, .033, .038), straps=["top", "hood"])
    cans([((.178, 1.02, .215), (.10, 1, 0)), ((-.180, 1.015, .200), (-.08, 1, .05)), ((-.176, 1.015, .268), (-.13, 1, .02))], [red, (.55, .56, .55), (.05, .22, .30)])
    piece("mesh", "webbing", (.020, .020, .022), .0080, 260)
    for s in (1, -1):
        box("pack", (s * .172, 1.055, .232), (.044, .062, .066), .030, .02)
    piece("crowbar", "metal", (.36, .045, .035), .0058, 330)
    curve("pack", smooth([(-.165, .925, back + .030), (-.06, 1.12, back + .046), (.06, 1.35, back + .040), (.135, 1.505, back + .030), (.165, 1.550, back + .020), (.200, 1.545, back - .010), (.212, 1.515, back - .030)], 14), .0105, k=.004)
    box("pack", (.214, 1.505, back - .036), (.013, .020, .005), .004, .01, frame((.2, -1, -.6)))


def punk():
    """Two: denim, studs, a beanie and a respirator, and bolt cutters."""
    orange = (.62, .23, .025)
    wool = (.115, .115, .120)
    blue = (.115, .165, .225)
    head((.55, .40, .32), (.10, .055, .03), (.16, .08, .08))
    piece("rings", "metal", (.62, .60, .55), .0026, 150, deep=.02)
    for x, y, z in ((.0855, 1.668, .012), (.0862, 1.655, .013), (.0845, 1.618, .004), (-.0845, 1.618, .004)):
        c, t = V(x, y - .004, z), np.linspace(0, 2 * np.pi, 9)
        curve("head", [c + V(0, .0058 * np.sin(a), .0058 * np.cos(a)) for a in t], .0016, k=.001)
    for a, b in (((.043, 1.678, -.076), (.050, 1.668, -.074)),):  # through one brow
        ball("head", a, .0026, .001)
        ball("head", b, .0026, .001)
    piece("fringe", "hair", (.40, .13, .03), .0052, 800, deep=.02)
    rng = np.random.default_rng(5)
    for i in range(15):
        a = -1.9 + 3.8 * i / 14 + rng.uniform(-.1, .1)
        root = V(.076 * np.sin(a), 1.712, -.080 * np.cos(a) + .004)
        tip = V(.090 * np.sin(a) + rng.uniform(-.012, .012), 1.678 - .055 * (abs(a) > .9) - rng.uniform(0, .014), -.094 * np.cos(a) + .006)
        curve("head", smooth([root, (root + tip) / 2 + V(.008 * np.sin(a), 0, -.010 * np.cos(a)), tip], 5), .0085, .0022, .004)
    ball("head", (0, 1.672, .030), (.0785, .072, .080), .02)
    for i in range(13):
        a = 1.35 + (2 * np.pi - 2.7) * i / 12
        root = V(.070 * np.sin(a), 1.690, -.080 * np.cos(a) + .018)
        curve("head", smooth([root, root + V(.012 * np.sin(a), -.045, .014), root + V(.012 * np.sin(a) + rng.uniform(-.01, .01), -.090 - rng.uniform(0, .02), .020)], 5), .0135, .0030, .008)
    piece("beanie", "knit", orange, .0078, 620, rough=.003)
    ball("head", (0, 1.722, .014), (.089, .082, .100), .03)
    ball("head", (0, 1.782, .070), (.050, .046, .055), .05)
    crumple((0, 1.775, .08), .06, (.2, 1, .7), .034, .008)
    below(1.700, -.12)
    piece("brim", "knit", (.50, .18, .02), .0068, 420)
    t = np.linspace(0, 2 * np.pi, 21)
    curve("head", [(.082 * np.cos(a), 1.708 + .012 * np.sin(a) * 1.0, .012 + .092 * np.sin(a)) for a in t], .0165, k=.004)
    piece("brim2", "rubber", (.028, .028, .030), .0050, 170)  # a headlamp, off
    curve("head", [(.0965 * np.cos(a), 1.712 + .012 * np.sin(a), .012 + .107 * np.sin(a)) for a in t], .0055, k=.003)
    box("head", (0, 1.702, -.106), (.026, .017, .014), .007, .004)
    piece("lamp", "glass", (.10, .11, .12), .0034, 90, deep=.02)
    tube("head", (0, 1.702, -.114), (0, 1.700, -.126), .0135, .002)
    grey = (.045, .046, .050)
    piece("respirator", "rubber", grey, .0056, 620)
    ball("head", (0, 1.598, -.072), (.049, .046, .048), .02)
    cone("head", (0, 1.622, -.092), (0, 1.636, -.090), .018, .012, .015)
    ball("head", (0, 1.562, -.070), (.034, .020, .034), .02)
    tube("head", (0, 1.588, -.105), (0, 1.584, -.134), .020, .004, .010)
    for s, n in SIDES:
        tube("head", (s * .030, 1.592, -.098), (s * .062, 1.586, -.122), .019, .003, .008)
    piece("strap", "webbing", BLACK, .0046, 260, deep=.006)
    ribbon("head", [(.040, 1.603, -.080), (.078, 1.612, -.020), (.074, 1.600, .050), (0, 1.590, .095), (-.074, 1.600, .050), (-.078, 1.612, -.020), (-.040, 1.603, -.080)], ["head", "respirator"], .014, .0025, 20)
    for s, n in SIDES:
        way = V(s * .80, -.14, -.58)
        way /= np.linalg.norm(way)
        c = V(s * .060, 1.586, -.120)
        piece("filter" + n, "rubber", (.62, .22, .30), .0050, 240)
        tube("head", c, c + way * .028, .039, .005)
        piece("grille" + n, "rubber", (.10, .10, .11), .0044, 150, deep=.02)
        tube("head", c + way * .022, c + way * .032, .031, .002)
        for i in range(3):
            tube("head", c + way * .028, c + way * .0345, .026 - .009 * i, .001, .001, .0245 - .009 * i)
    shirt("top", "cloth", wool, .900, .016, 1500, rough=.004)
    crumple((0, .96, -.02), (.20, .07, .20), (.25, 1, 0), .045, .010)
    cuffs((.095, .095, .10), .016, .900)
    piece("hood", "cloth", wool, .0095, 600, rough=.005)  # lying on the shoulders
    for s, n in SIDES:
        curve("chest", smooth([(s * .050, 1.405, -.128), (s * .098, 1.462, -.050), (s * .110, 1.490, .045), (0, 1.500, .115)], 9), .012, .034, .03)
    ball("chest", (0, 1.455, .120), (.105, .070, .040), .06)
    ball("chest", (0, 1.480, .070), (.110, .040, .070), .05)
    crumple((0, 1.48, .06), .14, (.8, .6, .3), .055, .022)
    cut((0, 1.53, -.01), (.068, .09, .085), .02)
    shirt("vest", "denim", blue, .955, .026, 1500, arms=False, neck=False, rough=.003)
    ball("chest", (0, 1.44, .03), (.165, .055, .085), .05)
    crumple((0, 1.02, 0), (.2, .07, .2), (.3, 1, 0), .050, .006)
    for s, n in SIDES:
        cut((s * .228, 1.375, .010), (.066, .105, .105), .008, frame((-s * .35, 1, 0), (0, 0, 1)))
    cut((0, 1.16, -.17), (.052, .50, .10), .010)
    cut((0, 1.56, -.02), (.090, .11, .12), .010)
    piece("collar", "denim", (.095, .140, .195), .0072, 320, follow="vest")
    for s, n in SIDES:
        p, g = hug([(s * .080, 1.415, -.13)], "vest", .006)
        box("chest", p[0], (.030, .046, .006), .005, .006, np.stack([np.cross(V(-s * .5, .86, 0), g[0]), V(-s * .5, .86, 0), g[0]], 1))
        p, g = hug([(s * .088, 1.275, -.14)], "vest", .003)
        box("chest", p[0], (.036, .036, .006), .005, .003, np.stack([np.cross(V(0, 1, 0), g[0]), V(0, 1, 0), g[0]], 1))
        box("chest", p[0] + V(0, .026, 0) + g[0] * .004, (.039, .013, .006), .005, .002, np.stack([np.cross(V(0, 1, 0), g[0]), V(0, 1, 0), g[0]], 1))
    piece("patches", "cloth", lambda p: np.select([(p[:, 0] > 0)[:, None] & (p[:, 1] > 1.2)[:, None], (p[:, 0] > 0)[:, None], (p[:, 1] > 1.2)[:, None]], [V(.50, .42, .10), V(.40, .05, .05), V(.42, .42, .38)], V(.05, .22, .12)), .0050, 330, follow="vest", deep=.005)
    for x, y, z, w, tall, roll in ((.100, 1.200, -.14, .056, .040, .15), (-.105, 1.165, -.14, .046, .060, -.12), (.125, 1.055, -.12, .050, .050, .3), (-.120, 1.055, -.12, .060, .034, .1), (-.092, 1.325, -.14, .040, .024, -.2)):
        patch("chest", (x, y, z), "vest", (w, tall), .0032, roll)
    piece("studs", "metal", (.60, .60, .60), .0042, 420, follow="vest", deep=.01)
    for s, n in SIDES:
        spots = [(s * (.085 + .021 * i), 1.50, .000 + .022 * j) for i in range(4) for j in (-1, 1)] + [(s * .070, 1.445 - .017 * i, -.14) for i in range(3)]
        for q, g in zip(*hug(spots, ["vest", "collar"], .0)):
            cone("chest", q, q + g * .010, .0062, .0015, .001)
    trousers((.034, .035, .041), "denim", .006, bunch=.015)
    rips = [(1, .505, -.090, .036, .026), (1, .640, -.105, .030, .013), (-1, .560, -.095, .034, .020), (-1, .455, -.090, .028, .013)]
    for s, y, z, w, tall in rips:
        cut((s * .100, y, z), (w, tall, .045), .004)
    piece("tights", "stripes", (.060, .058, .062), .0085, 420, deep=.02)  # what shows through the holes
    for s, n in SIDES:
        cone("thigh" + n, POS["thigh" + n], POS["shin" + n], .076, .052)
        cone("shin" + n, POS["shin" + n], POS["foot" + n], .051, .045)
        above(.72)
        below(.36)
    piece("threads", "cloth", (.30, .30, .31), .0032, 240, deep=.012)
    for s, y, z, w, tall in rips[:3]:
        for i in range(3):
            q = V(s * .100, y + tall * (.5 * i - .5), -.02)
            a, _ = hug([(q[0] - w * .95, q[1], -.09), (q[0], q[1] - .003, -.10), (q[0] + w * .95, q[1] + .003, -.09)], "tights", .007)
            curve("shin" + ("R" if s > 0 else "L") if y < .52 else "thigh" + ("R" if s > 0 else "L"), a, .0017, k=.001)
    piece("belt", "rubber", (.028, .026, .026), .0075, 260)
    ball("hips", (0, .945, .006), (.160, .125, .128), .05)
    above(.925)
    below(.888)
    chain("hips", [(-.090, .905, -.125), (-.150, .790, -.120), (-.200, .770, -.02), (-.185, .840, .08), (-.150, .905, .10)], 14)
    feet("boots", (.115, .022, .024), BLACK, (.50, .42, .10), .235)
    hands((.035, .030, .026), (.53, .38, .30))
    back = pack((.115, .075, .040), (.090, .058, .032), (.140, .200, .074), 1.200, .222, ["vest", "top"])
    piece("pins", "metal", lambda p: np.select([(p[:, 0] > .05)[:, None], (p[:, 0] > 0)[:, None]], [V(.60, .10, .10), V(.60, .58, .50)], V(.62, .30, .05)), .0042, 150, deep=.01)
    for x, y, r in ((.072, 1.125, .017), (.018, 1.095, .013), (-.030, 1.128, .015)):
        p, g = hug([(x, y, .4)], ["pack", "pocket", "lid"], .0)
        tube("pack", p[0], p[0] + g[0] * .005, r, .002)
    piece("cutters", "metal", (.30, .31, .32), .0056, 330)  # bolt cutters, handles up
    z = .235
    x = .185
    box("pack", (x, .985, z), (.012, .050, .032), .006, .006)
    cone("pack", (x, .945, z - .014), (x, .905, z - .004), .013, .007, .006)
    cone("pack", (x, .945, z + .014), (x, .905, z + .004), .013, .007, .006)
    for m in (-1, 1):
        cone("pack", (x, 1.02, z + m * .016), (x, 1.40, z + m * .044), .0085, k=.006)
    piece("grips", "rubber", (.50, .05, .035), .0062, 200)
    for m in (-1, 1):
        cone("pack", (x, 1.33, z + m * .040), (x, 1.50, z + m * .052), .0135, k=.004)
    piece("loops", "webbing", BLACK, .0060, 180)
    for y in (1.07, 1.24):
        box("pack", (.170, y, z), (.032, .013, .062), .008, .003)


def parka():
    """Three: a long coat, a balaclava, headphones, and something to sleep on."""
    teal = (.03, .34, .34)
    coat = (.088, .100, .080)
    head((.36, .235, .165), (.02, .015, .012), (.10, .055, .045), ears=False)
    piece("balaclava", "knit", (.030, .031, .036), .0066, 1000, rough=.0015)
    ball("head", (0, 1.684, .010), (.083, .096, .101), .03)
    ball("head", (0, 1.618, -.030), (.066, .073, .070), .03)
    cone("head", (-.026, 1.568, -.062), (.026, 1.568, -.062), .026, k=.03)
    cone("head", (0, 1.640, -.088), (0, 1.618, -.100), .015, .018, .02)
    cone("neck", (0, 1.44, .020), (0, 1.58, .010), .072, .064, .04)
    for s in (1, -1):
        cone("head", (s * .028, 1.624, -.074), (s * .060, 1.636, -.036), .021, k=.02)
        cone("head", (s * .058, 1.600, .000), (s * .028, 1.562, -.050), .024, k=.03)
    crumple((0, 1.50, 0), (.10, .05, .10), (.2, 1, .2), .034, .010)
    cut((0, 1.6525, -.105), (.057, .0185, .070), .006)
    for s in (1, -1):
        cut((s * .034, 1.6515, -.100), (.027, .0205, .055), .008)
    shirt("top", "canvas", coat, .955, .034, 1900, rough=.005)
    crumple((0, 1.18, -.12), (.17, .12, .09), (.6, .8, 0), .075, .009)
    piece("skirt", "canvas", coat, .0110, 1100, rough=.006, deep=.02, soft=.05)
    ball("hips", (0, 1.00, .004), (.190, .110, .152), .06)
    for s, n in SIDES:
        cone("thigh" + n, (s * .075, .93, .0), (s * .108, .61, .004), .112, .118, .08)
        cone("thigh" + n, (s * .040, .93, -.03), (s * .050, .60, -.045), .100, .092, .08)
        cone("tail" + n, (s * .040, .93, .035), (s * .050, .60, .055), .100, .092, .08)
        crumple((s * .15, .66, 0), (.12, .15, .22), (1, .12, s * .6), .075, .013)
    cone("hips", (0, .96, 0), (0, .70, 0), .150, .130, .08)
    crumple((0, .98, 0), (.25, .035, .25), (.7, .3, .7), .040, .008)
    below(.600)
    cut((0, .52, .004), (.158, .22, .112), .010)
    cut((0, .60, -.18), (.012, .20, .09), .006)
    cut((0, .60, .19), (.014, .14, .09), .006)
    piece("cord", "webbing", BLACK, .0060, 300, deep=.006, follow="top")  # drawn in at the waist
    t = np.linspace(0, 2 * np.pi, 25)
    ribbon("hips", [(.25 * np.cos(a), .985, .25 * np.sin(a)) for a in t], ["top", "skirt"], .024, .008, 25, .003)
    piece("flap", "canvas", (.076, .087, .070), .0078, 520, follow="top", deep=.008)  # over the zip
    ribbon("chest", [(.012, 1.46, -.12), (.012, 1.35, -.16), (.012, 1.15, -.16), (.012, 1.01, -.16)], ["top", "skirt"], .056, .007, 14)
    piece("poppers", "metal", STEEL, .0040, 130, follow="top", deep=.006)
    for y in (1.40, 1.30, 1.20, 1.10, 1.02):
        p, g = hug([(.012, y, -.2)], ["flap", "top"], .0)
        tube("chest", p[0], p[0] + g[0] * .004, .0075, .002)
    piece("pockets", "canvas", (.080, .091, .073), .0085, 520, deep=.01)
    for s, n in SIDES:
        for at, half, bone in (((s * .115, .815, -.16), (.062, .068, .015), "thigh" + n), ((s * .108, 1.245, -.16), (.046, .050, .012), "chest")):
            p, g = hug([at], ["skirt", "top"], .003)
            t = np.stack([np.cross(V(0, 1, 0), g[0]), V(0, 1, 0), g[0]], 1)
            box(bone, p[0], half, .011, .008, t)
            box(bone, p[0] + V(0, half[1] * .75, 0) + g[0] * .008, (half[0] + .004, half[1] * .36, .012), .008, .004, t)
    piece("tape", "webbing", (.60, .62, .62), .0060, 260, deep=.006, follow="top")  # reflects
    for s, n in SIDES:
        a, b = POS["uparm" + n], POS["forearm" + n]
        t = frame(b - a)
        c = a + (b - a) * .62
        ribbon("uparm" + n, [c + .12 * (t[:, 0] * np.cos(w) + t[:, 2] * np.sin(w)) for w in np.linspace(0, 2 * np.pi, 15)], "top", .026, .003, 15)
    cuffs((.060, .068, .055), .030, stuff="canvas")
    piece("ruff", "fur", (.26, .215, .16), .0095, 1100, deep=.02)  # the hood, down, with its trim
    for s, n in SIDES:
        curve("chest", smooth([(s * .062, 1.385, -.148), (s * .100, 1.450, -.100), (s * .132, 1.482, -.030), (s * .130, 1.500, .060), (s * .085, 1.505, .125), (0, 1.500, .150)], 13), .020, .042, .02)
    pieces["ruff"].more = fuzz(.020, 75.)
    piece("lining", "canvas", (.05, .055, .048), .0100, 260)
    ball("chest", (0, 1.462, .055), (.110, .045, .090), .04)
    piece("band", "rubber", (.032, .032, .035), .0056, 260, deep=.02)  # headphones, round the neck
    curve("neck", smooth([(.088, 1.512, -.085), (.106, 1.545, -.020), (.080, 1.560, .062), (0, 1.562, .098), (-.080, 1.560, .062), (-.106, 1.545, -.020), (-.088, 1.512, -.085)], 17), .0085, k=.003)
    for s, n in SIDES:
        way = V(-s * .62, .12, .55)
        way /= np.linalg.norm(way)
        c = V(s * .088, 1.500, -.105)
        piece("cup" + n, "rubber", (.040, .040, .044), .0056, 240, deep=.02)
        tube("neck", c - way * .018, c + way * .008, .037, .008)
        piece("cushion" + n, "rubber", teal, .0056, 150, deep=.02)
        tube("neck", c - way * .023, c - way * .0165, .026, .002)
        tube("neck", c + way * .004, c + way * .024, .035, .009)
    piece("cable", "rubber", teal, .0040, 170, follow="top", deep=.006)
    p, _ = hug(smooth([(.105, 1.47, -.14), (.080, 1.38, -.18), (.055, 1.24, -.18), (.075, 1.10, -.18)], 14), ["top", "flap", "pockets", "ruff"], .003)
    curve("chest", p, .0032, k=.002)
    trousers((.038, .040, .046), g=.004, bunch=.016)
    feet("boots", (.045, .040, .036), (.026, .026, .028), (.10, .09, .07), .235)
    hands((.026, .027, .030), (.34, .22, .155))
    back = pack((.060, .066, .074), (.048, .053, .060), (.150, .255, .080), 1.275, .245, ["top", "ruff"])
    piece("accent", "cloth", teal, .0050, 90, deep=.004)
    patch("pack", (0, 1.360, .5), ["pack", "lid", "pocket"], (.070, .045), .003, .1)
    piece("roll", "canvas", lambda p: np.where((np.abs(np.abs(p[:, 0]) - .12) < .014)[:, None], V(*BLACK), np.where((np.abs(p[:, 0]) > .243)[:, None], V(.02, .16, .17), V(*teal) * .9)), .0090, 640, rough=.004)
    tube("pack", (-.250, .950, .262), (.250, .950, .262), .072, .012)
    crumple((0, .95, .26), (.26, .1, .1), (1, .3, .2), .09, .006)
    for s in (1, -1):
        tube("pack", (s * .245, .950, .262), (s * .254, .950, .262), .056, .002, .002, .046)
        tube("pack", (s * .245, .950, .262), (s * .254, .950, .262), .030, .002, .002, .020)
    piece("rolltie", "webbing", BLACK, .0062, 240)
    for s in (1, -1):
        tube("pack", (s * .108, .950, .262), (s * .132, .950, .262), .0775, .003)
        ribbon("pack", [(s * .120, .99, .33), (s * .120, 1.05, .36), (s * .120, 1.10, .37)], ["pack", "pocket", "roll"], .022, .004, 6)
    piece("bottle", "metal", (.20, .21, .22), .0066, 200)
    tube("pack", (.190, 1.06, .235), (.186, 1.25, .235), .035, .010)
    tube("pack", (.186, 1.25, .235), (.185, 1.285, .235), .019, .004)


def mask():
    """Four: dyed hair over a gas mask, a cropped puffer, a flannel, a board on the pack."""
    pink = (.78, .045, .30)
    green = (.28, .80, .05)
    puff = (.105, .062, .150)
    head((.60, .45, .38), (.05, .03, .03), ears=True)
    piece("mask", "rubber", (.034, .036, .036), .0064, 1100)
    ball("head", (0, 1.650, -.034), (.083, .085, .070), .03)
    ball("head", (0, 1.588, -.046), (.062, .056, .060), .03)
    cone("head", (0, 1.660, -.090), (0, 1.605, -.108), .013, .024, .03)
    cone("head", (-.030, 1.702, -.080), (.030, 1.702, -.080), .012, k=.02)
    tube("head", (0, 1.592, -.105), (0, 1.586, -.150), .027, .004, .010)
    cut((0, 1.64, .062), (.12, .16, .062), .01)
    for s, n in SIDES:
        c, way = V(s * .0385, 1.657, -.086), V(s * .30, .02, -1)
        way /= np.linalg.norm(way)
        tube("head", c - way * .030, c + way * .012, .0375, .006, .012)
        piece("rim" + n, "metal", (.30, .30, .31), .0042, 190, deep=.02)
        tube("head", c + way * .008, c + way * .0205, .0355, .003, .002, .0275)
        piece("lens" + n, "glass", (.02, .035, .03), .0046, 80, deep=.05)
        ball("head", c + way * .0125, (.0295, .0065, .0295), .002, frame(way))
        add_to("mask")
    way = V(-.70, -.30, -.52)
    way /= np.linalg.norm(way)
    c = V(-.040, 1.580, -.088)
    tube("head", c, c + way * .030, .026, .004, .008)
    piece("canister", "metal", (.150, .175, .095), .0056, 300)
    tube("head", c + way * .026, c + way * .092, .038, .005)
    tube("head", c + way * .045, c + way * .050, .0405, .002, .002)
    tube("head", c + way * .068, c + way * .073, .0405, .002, .002)
    piece("valve", "rubber", (.10, .10, .105), .0044, 150, deep=.02)
    tube("head", (0, 1.587, -.146), (0, 1.585, -.156), .021, .002)
    for i in range(2):
        tube("head", (0, 1.585, -.150), (0, 1.5845, -.1595), .017 - .009 * i, .001, .001, .0145 - .009 * i)
    piece("straps0", "webbing", BLACK, .0048, 300, deep=.006)
    for y in (1.690, 1.625):
        ribbon("head", [(.070, y, -.040), (.085, y + .004, .010), (.060, y + .008, .080), (0, y + .010, .110), (-.060, y + .008, .080), (-.085, y + .004, .010), (-.070, y, -.040)], ["head", "mask"], .016, .0026, 18)
    rng = np.random.default_rng(12)
    dark = V(.045, .025, .035)

    def dye(p):
        out = np.linalg.norm((p - (0, 1.70, .005)) / (1, 1, 1.05), axis=1)
        share = np.clip((out - .080) / .040, 0, 1)[:, None]
        streak = (noise(p * 24.) > .62)[:, None]
        return dark + (np.where(streak, V(*green), V(*pink)) - dark) * share
    piece("fade", "hair", (.055, .032, .042), .0068, 330, deep=.01)  # shaved at the sides
    ball("head", (0, 1.686, .014), (.0785, .090, .0945), .03)
    cut((0, 1.60, -.050), (.12, .10, .062), .01)
    below(1.625, -.25)
    piece("hair", "hair", dye, .0056, 3300, deep=.02)
    ball("head", (0, 1.742, .008), (.058, .040, .086), .03)
    for i in range(74):  # and all over the place on top
        u, w = rng.uniform(-1, 1), rng.uniform(-1, 1)
        root = V(.050 * u, 1.756 - .022 * u * u - .022 * w * w, .080 * w + .004)
        lean = V(u * .70 + .30 + rng.uniform(-.25, .25), .80 + rng.uniform(-.35, .20), w * .55 + .30 + rng.uniform(-.3, .3))
        fall, long = -.030 * rng.random(), rng.uniform(.060, .105)
        if w < -.35:  # falling over one lens
            lean, fall, long = V(u * .5 + .60, .42, -.75), -.055, rng.uniform(.070, .100)
        lean /= np.linalg.norm(lean)
        curve("head", smooth([root, root + lean * long * .5, root + lean * long * .85 + V(.010, fall * .4, 0), root + lean * long + V(.022, fall, .004)], 6), .0100, .0014, .004)
    piece("rings", "metal", (.62, .60, .55), .0028, 110, deep=.02)
    for x, y, z in ((.0862, 1.662, .013), (.0855, 1.640, .012), (-.0862, 1.655, .013)):
        curve("head", [V(x, y + .0062 * np.sin(a), z + .0062 * np.cos(a)) for a in np.linspace(0, 2 * np.pi, 9)], .0017, k=.001)
    shirt("tee", "stripes", (.40, .39, .37), .885, .010, 420, arms=False, rough=.003)
    crumple((0, .93, 0), (.2, .06, .2), (.5, 1, 0), .045, .008)
    shirt("top", "puffer", puff, 1.055, .034, 2700, rough=.003, h=.0100)
    ball("chest", (0, 1.445, .010), (.115, .060, .098), .04)
    cone("chest", (0, 1.46, .012), (0, 1.505, .010), .092, .096, .03)  # a collar that stands up
    cut((0, 1.56, .004), (.074, .080, .082), .010)
    pieces["top"].folds = []

    def quilt(p):
        out = np.zeros(len(p))
        arm = np.abs(p[:, 0]) > .175 + (1.415 - p[:, 1]) * .30
        for s, n in SIDES:
            way = (POS["hand" + n] - POS["uparm" + n])
            along = (p - POS["uparm" + n]) @ (way / np.linalg.norm(way))
            here = arm & (p[:, 0] * s > 0)
            out = np.where(here, np.abs(np.sin(np.pi * along / .085)), out)
        out = np.where(arm, out, np.abs(np.sin(np.pi * (p[:, 1] - 1.055) / .082)))
        crease = np.abs(np.sin(np.pi * (1.6 * noise(p * 5.) + p[:, 0] * 13 + p[:, 2] * 13)))
        return .024 * (np.maximum(out, 1e-6) ** .60 - .70) - .0040 * (1 - crease) ** 4 * out
    pieces["top"].more = quilt
    cuffs((.050, .045, .060), .026)
    piece("puffhem", "knit", (.050, .045, .060), .0085, 260)
    ball("spine", (0, 1.11, .004), (.176, .230, .138), .06)
    above(1.072)
    below(1.040)
    piece("zip", "metal", (.50, .48, .46), .0050, 170, follow="top", deep=.006)
    ribbon("chest", [(0, 1.490, -.12), (0, 1.40, -.16), (0, 1.20, -.17), (0, 1.055, -.17)], ["top"], .013, .003, 14)
    piece("tag", "cloth", pink, .0046, 60, follow="top", deep=.005)
    patch("uparmL", POS["uparmL"] + V(-.09, -.09, -.03), "top", (.034, .044), .003)
    faded = (.215, .245, .290)
    trousers(faded, "denim", .036, low=.012, bunch=.022)
    rips = [(1, .510, -.120, .040, .024), (-1, .585, -.125, .036, .018), (-1, .490, -.120, .040, .015)]
    for s, y, z, w, tall in rips:
        cut((s * .100, y, z), (w, tall, .062), .004)
    piece("tights", "cloth", (.030, .030, .034), .0085, 300, deep=.02)
    for s, n in SIDES:
        cone("thigh" + n, POS["thigh" + n], POS["shin" + n], .080, .066)
        cone("shin" + n, POS["shin" + n], POS["foot" + n], .066, .050)
        above(.70)
        below(.38)
    piece("threads", "cloth", (.55, .57, .60), .0032, 240, deep=.012)
    for s, y, z, w, tall in rips:
        for i in range(3):
            a, _ = hug([(s * .100 + m * w * .95, y + tall * (.5 * i - .5) + .003 * m, -.11) for m in (-1, 0, 1)], "tights", .012)
            curve(("shin" if y < .52 else "thigh") + ("R" if s > 0 else "L"), a, .0018, k=.001)
    piece("flannel", "plaid", (.40, .035, .040), .0100, 1100, rough=.005, deep=.02, soft=.05)  # tied round the waist
    ball("hips", (0, .930, .010), (.185, .050, .152), .05)
    for s, n in SIDES:
        cone("tail" + n, (s * .110, .92, .045), (s * .135, .60, .075), .085, .080, .07)
        cone("tail" + n, (s * .035, .92, .085), (s * .042, .56, .110), .078, .070, .07)
        crumple((s * .10, .68, .12), (.16, .16, .16), (1, .10, .5), .062, .014)
    below(.575)
    cut((0, .66, -.035), (.170, .235, .135), .010)
    piece("knot", "plaid", (.40, .035, .040), .0074, 460, rough=.003)
    ball("hips", (.01, .925, -.158), (.040, .030, .028), .02)
    cone("hips", (.02, .915, -.160), (.060, .690, -.150), .024, .030, .02)
    cone("hips", (.0, .915, -.160), (-.035, .720, -.152), .022, .028, .02)
    crumple((.01, .80, -.16), .11, (.6, 1, 0), .040, .008)
    feet("shoes", (.075, .035, .095), (.55, .54, .50), green)
    hands((.050, .028, .058), (.58, .43, .36))
    back = pack((.030, .031, .034), (.095, .020, .055), (.140, .190, .074), 1.215, .232, ["top"], off=.010)
    cans([((.176, 1.035, .235), (.10, 1, 0))], [green])
    piece("mesh", "webbing", (.020, .020, .022), .0080, 130)
    box("pack", (.170, 1.075, .240), (.042, .060, .056), .030, .02)
    piece("deck", "canvas", lambda p: np.where((p[:, 2] > back + .052)[:, None], np.where((np.abs(np.sin(p[:, 1] * 16 + p[:, 0] * 22)) > .55)[:, None], V(*pink) * .75, V(.05, .05, .055)), V(.30, .19, .10)), .0082, 700)
    z = back + .050
    box("pack", (0, 1.230, z), (.098, .260, .0065), .006, .01)
    ball("pack", (0, 1.490, z), (.098, .100, .0065), .008)
    ball("pack", (0, .970, z), (.098, .100, .0065), .008)
    piece("trucks", "metal", (.45, .45, .46), .0060, 180)
    piece("wheels", "rubber", green, .0062, 330)
    for y in (1.420, 1.040):
        add_to("trucks")
        box("pack", (0, y, z + .018), (.022, .030, .016), .008, .01)
        cone("pack", (-.070, y, z + .036), (.070, y, z + .036), .0085, k=.012)
        add_to("wheels")
        for s in (1, -1):
            tube("pack", (s * .062, y, z + .036), (s * .094, y, z + .036), .026, .007)
    piece("boardtie", "webbing", BLACK, .0060, 260)
    for y in (1.145, 1.315):
        box("pack", (0, y, z + .008), (.108, .013, .004), .003, .003)
        for s in (1, -1):
            box("pack", (s * .106, y, z - .030), (.004, .013, .040), .003, .003)


FACE = ["head", "lidR", "lidL", "eyeR", "eyeL", "fingersR", "fingersL"]  # and the hands that go with it
WORN = {  # on the head, for each of the first four
    skull: ["bandana", "fringe"],
    punk: ["rings", "fringe", "beanie", "brim", "brim2", "lamp", "respirator", "strap", "filterR", "filterL", "grilleR", "grilleL"],
    parka: ["balaclava"],
    mask: ["mask", "rimR", "rimL", "lensR", "lensL", "canister", "valve", "straps0", "fade", "hair", "rings"]}


def swapped(body, heads, dyes):
    """Somebody new: the clothes of one, what others have on their heads, and other colours.
    `heads` is [(whose, which pieces)]; the first of them gives the face."""
    got = {}
    for whose, names in heads:
        pieces.clear()
        whose()
        for n in (FACE if not got else []) + names:
            got[n] = pieces[n]
    pieces.clear()
    body()
    for n in FACE + WORN[body]:
        pieces.pop(n, None)
    clash = set(got) & set(pieces)
    assert not clash, clash
    pieces.update(got)
    for n, colour in dyes.items():
        pieces[n].colour = colour


def dyed(colour, *names):
    return {n: colour for n in names}


def hooded():
    """Five: a gas mask in a dark red hood."""
    wine = (.170, .022, .028)
    swapped(skull, [(mask, [n for n in WORN[mask] if n not in ("fade", "hair", "rings")])],
            dyed(wine, "top", "hood", "pouch") | dyed((.110, .016, .020), "cuffR", "cuffL", "hem") | dyed((.50, .48, .42), "armband", "strings")
            | dyed((.050, .060, .085), "trousers", "pockets") | dyed((.150, .110, .065), "pack") | dyed((.110, .080, .046), "lid", "pocket") | dyed((.40, .30, .05), "crowbar"))


def rust():
    """Six: a long rust coat, a blue beanie and a respirator."""
    coat = (.290, .110, .028)
    red = (.50, .035, .030)
    swapped(parka, [(punk, WORN[punk])],
            dyed(coat, "top", "skirt") | dyed((.250, .092, .022), "flap", "pockets", "cuffR", "cuffL") | dyed((.045, .042, .042), "ruff") | dyed(red, "cushionR", "cushionL", "cable", "accent")
            | dyed((.020, .085, .300), "beanie") | dyed((.015, .065, .230), "brim") | dyed((.55, .55, .50), "filterR", "filterL") | dyed((.035, .030, .028), "fringe") | dyed((.075, .070, .060), "pack"))


def acid():
    """Seven: a balaclava, black denim over an acid green hood."""
    green = (.170, .310, .035)
    swapped(punk, [(parka, WORN[parka])],
            dyed(green, "top", "hood") | dyed((.120, .220, .025), "cuffR", "cuffL", "hem") | dyed((.034, .034, .038), "vest") | dyed((.042, .042, .047), "collar")
            | dyed((.110, .100, .085), "trousers") | dyed((.040, .042, .050), "pack") | dyed((.032, .033, .038), "lid", "pocket"))


def orange():
    """Eight: an orange puffer, a skull over the mouth, a grey beanie."""
    cyan = (.03, .42, .50)
    swapped(mask, [(skull, ["bandana"]), (punk, ["beanie", "brim", "fringe"])],
            dyed((.52, .165, .016), "top") | dyed((.20, .062, .010), "cuffR", "cuffL", "puffhem") | dyed((.035, .095, .340), "flannel", "knot") | dyed((.050, .052, .058), "trousers")
            | dyed((.120, .122, .128), "beanie") | dyed((.095, .097, .104), "brim") | dyed((.50, .42, .25), "fringe") | dyed(cyan, "wheels", "tag") | dyed((.020, .070, .085), "lid", "pocket"))


THIEVES = [skull, punk, parka, mask, hooded, rust, acid, orange]


def write_glb(path, name, v, normal, tris, colour, stuff, joints, weights):
    blob, views, accessors = b"", [], []

    def add(a, kind, comp, target=None, limits=False):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, **({"target": target} if target else {})})
        accessors.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind,
                          **({"min": a.min(0).tolist(), "max": a.max(0).tolist()} if limits else {})})
        blob += a.tobytes()
        return len(accessors) - 1

    f = lambda a: np.ascontiguousarray(a, np.float32)
    attrs = {
        "POSITION": add(f(v), "VEC3", 5126, 34962, True), "NORMAL": add(f(normal), "VEC3", 5126, 34962),
        "TEXCOORD_0": add(f(v[:, :2]), "VEC2", 5126, 34962), "TEXCOORD_1": add(f(np.stack([v[:, 2], stuff], 1)), "VEC2", 5126, 34962),
        "COLOR_0": add(f(colour), "VEC4", 5126, 34962),
        "JOINTS_0": add(np.ascontiguousarray(joints, np.uint16), "VEC4", 5123, 34962), "WEIGHTS_0": add(f(weights), "VEC4", 5126, 34962),
    }
    index = add(np.ascontiguousarray(tris.reshape(-1), np.uint32), "SCALAR", 5125, 34963)
    inverse = np.tile(np.eye(4, dtype=np.float32), (len(BONES), 1, 1))
    nodes = []
    for i, (bone, parent, pos) in enumerate(BONES):
        inverse[i, 3, :3] = -np.array(pos)
        local = POS[bone] - (POS[parent] if parent else 0)
        kids = [j for j, b in enumerate(BONES) if b[1] == bone]
        nodes.append({"name": bone, "translation": local.tolist(), **({"children": kids} if kids else {})})
    ibm = add(inverse, "MAT4", 5126)
    nodes.append({"name": "body", "mesh": 0, "skin": 0})
    nodes.append({"name": name, "children": [0, len(BONES)]})
    doc = {"asset": {"version": "2.0", "generator": "make_thieves.py"}, "scene": 0, "scenes": [{"nodes": [len(BONES) + 1]}],
           "nodes": nodes, "meshes": [{"name": "body", "primitives": [{"attributes": attrs, "indices": index}]}],
           "skins": [{"joints": list(range(len(BONES))), "inverseBindMatrices": ibm, "skeleton": 0}],
           "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    j = json.dumps(doc).encode()
    j += b" " * (-len(j) % 4)
    blob += b"\0" * (-len(blob) % 4)
    with open(path, "wb") as out:
        out.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(blob)))
        out.write(struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(blob), 0x004E4942) + blob)


def make(which):
    """One of them, from nothing to a file. Returns its shapes for the lidar."""
    pieces.clear()
    THIEVES[which]()
    done = [d for d in map(finish, list(pieces)) if d]
    at, tris = 0, []
    for d in done:
        tris.append(d[6] + at)
        at += len(d[0])
    v, normal, colour, stuff, order, w = (np.concatenate([d[i] for d in done]) for i in range(6))
    tris = np.concatenate(tris)
    main_bone = np.take_along_axis(order, w.argmax(1)[:, None], 1)[:, 0]
    hulls = {}
    ray = np.random.default_rng(1).normal(size=(40, 3))
    for i, name in enumerate(NAMES):
        mine = v[main_bone == i]
        if len(mine) > 12:
            hulls[name] = np.round(mine[np.unique(np.argmax(mine @ ray.T, 0))], 4).tolist()
    write_glb("models/thief%d.glb" % (which + 1), "thief%d" % (which + 1), v, normal, tris, colour, stuff, order, w)
    print("thief %d: %d vertices, %d triangles, height %.2f, lowest %.3f" % (which + 1, len(v), len(tris), v[:, 1].max(), v[:, 1].min()), flush=True)
    return hulls


if __name__ == "__main__":
    chosen = [int(a) - 1 for a in sys.argv[1:]] or list(range(len(THIEVES)))
    with get_context("fork").Pool(min(3, len(chosen))) as pool:
        shapes = pool.map(make, chosen, chunksize=1)
    path = "models/thieves.json"
    known = json.load(open(path)) if len(chosen) < len(THIEVES) else []
    known += [None] * (len(THIEVES) - len(known))
    for i, hulls in zip(chosen, shapes):
        known[i] = hulls
    json.dump(known, open(path, "w"))
