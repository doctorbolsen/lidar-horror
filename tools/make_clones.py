#!/usr/bin/env python3
"""Sculpts what floats in the cloning chamber, and writes models/clones.glb: five
failed copies of the entity, a seed of one, and the person that grows in the big tank.

Each is a signed distance field (rounded bones and lumps, melted together) turned
into a mesh. Run from the project folder; needs numpy. Y is up, they face +Z, 1 unit
is 1 metre, and the origin is on the floor of their tank, in the middle.

Vertex data for shaders/vat_flesh.gdshader, which can grow a body along its bones:
  UV = x, y of the nearest point on a bone     UV2 = its z, and how far out it is (0 to 1)
"""
import json
import struct
import numpy as np

prims = []


def cone(a, b, r1, r2, k=.03):
    prims.append((np.array(a, float), np.array(b, float), r1, r2, k, None))


def ball(c, r, k=.03, turn=(0, 0)):
    """An ellipsoid, tipped forwards and then to its side."""
    cp, sp, cr, sr = np.cos(turn[0]), np.sin(turn[0]), np.cos(turn[1]), np.sin(turn[1])
    m = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]]) @ np.array([[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]])
    r = np.array((r, r, r) if np.isscalar(r) else r, float)
    prims.append((np.array(c, float), r, 0, 0, k, m))


def hollow(c, r, k=.015):
    prims.append((np.array(c, float), np.array((r, r, r) if np.isscalar(r) else r, float), -1, 0, k, np.eye(3)))


def limb(points, radii, k=.03):
    for i in range(len(points) - 1):
        cone(points[i], points[i + 1], radii[i], radii[i + 1], k)


def arc(points, n):
    """A smooth line through some points."""
    p = np.array(points, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for u in np.linspace(0, len(points) - 1 - 1e-6, n):
        i = int(u); t = u - i; a, b, c, d = p[i:i + 4]
        out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out)


def spine(points, n, r, knob, back):
    """A backbone with every bone showing."""
    line = arc(points, n)
    limb(line, [r] * n, .02)
    for i, p in enumerate(line):
        ball(p + np.array(back) * r * .8, (knob * .8, knob, knob), .012)
    return line


def ribs(at, wide, deep, tall, n, lean=0., r=.0085):
    at = np.array(at, float)
    for i in range(n):
        u = i / (n - 1); w = wide * (.75 + .45 * np.sin(u * 2.4 + .3)); y = tall * (.5 - u)
        for s in (1, -1):
            pts = [at + (s * w * np.sin(a), y - .05 * a * tall / .2, -deep * np.cos(a) + lean * y) for a in np.linspace(.15, 2.45 - .8 * max(0, u - .6), 7)]
            limb(pts, [r] * 7, .030)


def hand(at, way, across, long, fingers=4, r=.0085, curl=.25, thumb=True):
    """Fingers like twigs. `across` is the way they are spread."""
    at, way, across = (np.array(v, float) for v in (at, way, across))
    way /= np.linalg.norm(way); across /= np.linalg.norm(across)
    palm = np.cross(way, across)
    ball(at + way * .025, .021, .02)
    for i in range(fingers):
        u = i / max(1, fingers - 1) - .5
        a = at + way * .035 + across * u * .045
        d = way + across * u * .8
        b = a + d * long * .42
        c = b + (d + palm * curl) * long * .33
        e = c + (d * .8 + palm * curl * 2.2) * long * .28
        limb([a, b, c, e], [r, r * .85, r * .72, r * .30], .008)
        ball(b, r * 1.35, .006); ball(c, r * 1.15, .005)
    if thumb:
        a = at + across * .02
        limb([a, a + (across + way * .5) * long * .28, a + (across * .9 + way * 1.3) * long * .36], [r, r * .8, r * .35], .008)


def skull(c, size, pitch, side=0., gape=.0):
    """Long at the back and blank in front: a brow over nothing, and a slit for a mouth."""
    c = np.array(c, float); s = size
    cp, sp = np.cos(pitch), np.sin(pitch); cr, sr = np.cos(side), np.sin(side)
    m = np.array([[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]]) @ np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]])
    at = lambda x, y, z: c + m @ (np.array([x, y, z]) * s)
    ball(c, (.072 * s, .088 * s, .100 * s), .03, (pitch, side))
    ball(at(0, .045, -.060), (.062 * s, .060 * s, .085 * s), .04, (pitch, side))
    ball(at(0, -.045, .062), (.045 * s, .055 * s, .048 * s), .035, (pitch, side))
    for x in (1, -1):
        cone(at(x * .012, .032, .092), at(x * .055, .020, .055), .010 * s, .012 * s, .02)  # brow
        cone(at(x * .052, -.012, .062), at(x * .030, -.055, .085), .009 * s, .008 * s, .02)  # cheek
    for x in np.linspace(-1, 1, 7):
        hollow(at(x * .033, -.070 - .012 * gape + .006 * x * x, .108 - .020 * x * x), (.010 * s, (.0045 + .012 * gape) * s, .024 * s), .005)


# --- The failures ---

def fold():
    """Nearest to the real thing: it only never woke. Knees up, arms down to the floor."""
    line = spine([(0, .36, -.10), (0, .55, -.17), (0, .78, -.16), (0, .96, -.06), (0, 1.03, .03)], 17, .024, .017, (0, 0, -1))
    ball((0, .40, -.06), (.095, .075, .075), .05)
    ball((0, .76, -.065), (.122, .16, .094), .05)
    ball((0, .56, -.10), (.080, .12, .062), .06)
    ribs((0, .77, -.06), .118, .095, .27, 7)
    skull((0, 1.075, .10), 1.12, .75, .10)
    for s, up in ((1, 0), (-1, .035)):
        limb([(s * .07, .39, -.04), (s * .165, .70 + up, .17), (s * .105, .24, .20), (s * .095, .13, .27)], [.058, .039, .025, .018], .03)
        ball((s * .165, .70 + up, .175), .033, .02)
        hand((s * .095, .13, .26), (s * .2, -.25, .9), (1, 0, 0), .10, 3, .009, .1, False)
        limb([(s * .02, .95, -.05), (s * .165, .93, -.05), (s * .285, .50 + up, .02), (s * .205, .13, .17)], [.034, .043, .026, .020], .03)
        ball((s * .285, .50 + up, .015), .024, .015)
        hand((s * .205, .13, .17), (-s * .75, -.15, .55), (.3, .1, -.9 * s), .20, 4, .0085, .30)


def branch():
    """It kept dividing: arms out of arms, and a backbone with nothing at the end of it."""
    line = spine([(.03, 1.10, .0), (0, .92, -.09), (.02, .68, -.11), (-.05, .42, -.03), (.06, .20, .06), (-.09, .09, .08), (-.17, .12, -.06)], 24, .021, .017, (0, 0, -1))
    ball((0, .84, -.025), (.111, .145, .088), .05)
    ribs((.0, .83, -.03), .108, .088, .25, 6)
    skull((.05, 1.19, .06), 1.0, .35, -.45, .9)
    limb([(-.02, .93, -.04), (-.15, .93, -.02), (-.27, .60, .08)], [.026, .034, .024], .03)  # and here it forks
    limb([(-.27, .60, .08), (-.28, .30, .13), (-.20, .16, .20)], [.021, .015, .013], .025)
    limb([(-.27, .60, .08), (-.17, .37, .24), (-.07, .30, .27)], [.020, .014, .012], .025)
    limb([(-.21, .45, .18), (-.30, .36, .20), (-.27, .24, .24)], [.012, .010, .008], .02)
    hand((-.20, .16, .20), (.6, -.4, .4), (.4, .1, -.8), .17, 5, .0075, .3)
    hand((-.07, .30, .27), (.9, -.15, .1), (0, 1, .1), .16, 4, .0075, -.1)
    hand((-.27, .24, .24), (.1, -1, .1), (1, 0, 0), .07, 3, .005)
    limb([(.02, .93, -.04), (.14, .92, -.03), (.20, .78, .07), (.15, .73, .13)], [.026, .032, .019, .013], .03)  # this one stopped
    hand((.15, .73, .13), (-.4, .2, .7), (.3, .8, 0), .055, 3, .006)
    for x, y, r in ((.06, .60, .035), (-.06, .72, .028), (.045, .49, .025)):
        ball((x, y, -.02), r, .03)


def reach():
    """All of it went into one arm."""
    ball((-.02, .30, -.035), (.114, .14, .103), .06)
    ribs((-.02, .31, -.03), .105, .095, .20, 5, .2)
    spine([(-.04, .14, -.10), (-.03, .30, -.15), (-.01, .46, -.12), (.0, .55, -.03)], 11, .020, .016, (0, 0, -1))
    skull((-.05, .56, .06), .82, .95, .55)
    limb([(.03, .46, -.08), (.14, .47, -.06), (.24, .86, -.11), (.10, 1.10, .15), (.02, 1.17, .24)], [.032, .052, .038, .026, .020], .035)
    ball((.24, .86, -.115), .040, .02)
    limb([(.15, .52, -.05), (.235, .80, -.085)], [.030, .024], .03)
    hand((.02, 1.17, .24), (-.35, .35, .32), (.75, .45, .2), .30, 5, .0115, .12)
    limb([(-.09, .43, -.05), (-.17, .33, .03), (-.13, .22, .11)], [.022, .013, .008], .025)
    hand((-.13, .22, .11), (.5, -.4, .5), (.7, .5, 0), .05, 3, .005)
    for s, l in ((1, 1.), (-1, .55)):  # legs like a tadpole's
        limb([(s * .05 - .02, .20, -.03), (s * .13, .15, .12 * l + .02), (s * .06, .06, .20 * l)], [.034, .016, .007], .03)


def lump():
    """Too much of everything, and no shape to it."""
    for c, r in (((0, .62, -.02), (.17, .22, .14)), ((-.09, .48, .03), (.13, .14, .12)), ((.10, .76, -.01), (.12, .13, .11)), ((.07, .44, -.03), (.12, .13, .10)), ((-.06, .86, -.03), (.09, .10, .08))):
        ball(c, r, .07)
    ribs((.05, .70, .05), .10, .085, .20, 5, -.3)
    ribs((-.07, .48, .07), .085, .075, .13, 4, .5)
    spine([(-.11, .32, -.08), (-.17, .52, -.10), (-.12, .76, -.13), (.02, .92, -.09), (.11, .95, .03)], 14, .018, .017, (-.5, 0, -.8))
    skull((.10, .90, .09), .78, .15, .8, 1.3)
    skull((-.10, .57, .13), .55, -.2, -.5)
    for a, b, c, r, f in (((.17, .70, .05), (.29, .52, .14), (.17, .30, .22), .020, 4), ((-.16, .66, .02), (-.29, .80, .09), (-.20, 1.03, .16), .016, 5),
            ((-.10, .38, .06), (-.24, .22, .10), (-.12, .08, .20), .019, 3), ((.08, .34, .02), (.15, .19, .05), (.05, .08, .10), .017, 4)):
        a, b, c = (np.array(v) for v in (a, b, c))
        limb([a, b, c], [r * 1.5, r, r * .7], .035)
        hand(c, c - b + (0, 0, .03), (.8, .3, .4), .13, f, .007, .3)
    limb([(.04, 1.05, -.02), (.02, 1.22, .03), (.0, 1.42, .0)], [.012, .007, .006], .04)  # it hangs from its cord
    for i in range(9):
        a = i * 2.4; ball((.15 * np.cos(a), .56 + .035 * (i - 4), .13 * np.sin(a) * .8 + .02), .022 + .004 * (i % 3), .025)


def slump():
    """Its tank ran dry, and it lies where it sank."""
    spine([(.13, .07, -.14), (.02, .13, -.21), (-.13, .22, -.17), (-.20, .27, -.03), (-.16, .22, .08)], 14, .020, .018, (-.2, .6, -.6))
    ball((-.08, .14, -.10), (.13, .085, .10), .05)
    ball((.11, .08, -.07), (.085, .065, .075), .05)
    skull((-.13, .135, .16), 1.0, 1.0, .6)
    for i in range(6):  # the ribs have fallen in
        u = i / 5; c = np.array((-.15 + .16 * u, .19 - .05 * u, -.12))
        for s in (1, -1):
            limb([c + (.0, .02, -.06 * s), c + (.03, .04 - .04 * u, .02 + s * .10), c + (.05, -.09, .06 + s * .12)], [.009, .009, .006], .012)
    limb([(-.17, .22, -.02), (-.05, .24, .10), (.10, .50, .16), (.21, .66, .245)], [.026, .021, .017, .013], .025)
    hand((.21, .66, .245), (.15, .7, .12), (.8, -.2, -.5), .19, 4, .0085, .15)
    limb([(-.10, .16, -.12), (-.02, .05, .13), (.17, .035, .26)], [.024, .018, .012], .025)
    hand((.17, .035, .26), (.8, -.02, -.35), (.3, 0, .9), .15, 4, .008, .2)
    limb([(.13, .08, -.08), (.28, .24, .05), (.24, .035, .19)], [.034, .023, .013], .03)
    limb([(.13, .07, -.10), (.29, .10, -.06), (.27, .03, .12)], [.034, .022, .012], .03)


def seed():
    """A hand's length of it: all arms and backbone already. Dozens of these."""
    spine([(.004, .035, .012), (0, .05, -.03), (0, .10, -.045), (-.004, .15, -.022), (-.008, .175, .012)], 12, .008, .008, (0, -.1, -1))
    ball((0, .125, -.022), (.021, .034, .020), .015)
    ball((-.009, .178, .024), (.017, .018, .034), .010, (.5, .2))
    for s, up in ((1, .0), (-1, .014)):
        limb([(s * .015, .150, -.020), (s * .052, .105 + up, -.008), (s * .044, .040 + up, .034), (s * .016, .010 + up, .056)], [.008, .0065, .0055, .004], .008)
        for f in (-1, 0, 1):  # three fingers, as long as its head
            limb([(s * .016, .010 + up, .056), (s * .016 + f * .012, .004 + up, .074 - .006 * f * f)], [.0042, .0032], .004)
        limb([(s * .008, .050, -.025), (s * .040, .078, .030), (s * .030, .014, .012)], [.009, .0065, .0042], .008)


# --- One of you ---

def person():
    """Nobody in particular: hanging in the fluid, head down, eyes shut."""
    y = .13
    at = lambda x, h, z: (x, h + y, z)
    ball(at(0, .97, 0), (.158, .10, .108), .06)  # hips
    ball(at(0, 1.13, .005), (.130, .13, .090), .07)
    ball(at(0, 1.32, -.005), (.152, .16, .108), .06)  # chest
    ball(at(0, 1.42, -.015), (.168, .075, .090), .05)
    for s in (1, -1):
        ball(at(s * .070, 1.345, .070), (.072, .055, .040), .04)
        ball(at(s * .068, .925, -.065), (.080, .085, .070), .04)
        ball(at(s * .085, 1.36, -.085), (.065, .09, .035), .04)
        cone(at(s * .02, 1.455, .035), at(s * .15, 1.475, .0), .012, .014, .02)  # collarbone
        cone(at(s * .045, 1.50, -.03), at(s * .165, 1.445, -.02), .040, .045, .05)
        # Arms a little way out, as they are in water, and hands that have let go
        limb([at(s * .185, 1.43, -.015), at(s * .275, 1.18, -.035), at(s * .262, 1.17, -.030)], [.052, .038, .036], .035)
        ball(at(s * .222, 1.33, -.005), (.038, .075, .042), .03, (0, s * .3))
        limb([at(s * .270, 1.18, -.035), at(s * .285, 1.09, .015), at(s * .262, .955, .105)], [.037, .037, .022], .025)
        hand(at(s * .260, .945, .110), (-s * .10, -.75, .38), (-s * .45, .25, .8), .088, 4, .0088, -.30 * s)
        # Legs: knees loose, toes pointing down
        limb([at(s * .088, .93, .0), at(s * .108, .70, .030), at(s * .105, .52, .050)], [.084, .066, .046], .045)
        ball(at(s * .105, .505, .065), (.040, .048, .036), .025)
        limb([at(s * .105, .50, .040), at(s * .110, .36, -.045), at(s * .100, .115, -.130)], [.044, .044, .024], .035)
        ball(at(s * .110, .37, -.075), (.040, .085, .036), .03, (.4, 0))
        limb([at(s * .100, .10, -.135), at(s * .108, .015, -.075), at(s * .114, -.055, -.040)], [.026, .029, .018], .025)
        ball(at(s * .100, .085, -.165), .024, .02)
        for i in range(4):
            cone(at(s * (.092 + .014 * i), -.045 + .005 * i, -.045), at(s * (.093 + .015 * i), -.082 + .009 * i, -.022), .0085, .0065, .006)
    cone(at(0, 1.44, -.025), at(0, 1.565, .015), .056, .050, .04)
    # The head hangs forwards a little
    ball(at(0, 1.690, .015), (.073, .088, .092), .02, (.32, 0))
    ball(at(0, 1.725, -.012), (.071, .068, .078), .03, (.32, 0))
    ball(at(0, 1.615, .055), (.049, .052, .046), .04, (.32, 0))
    ball(at(0, 1.578, .088), (.020, .016, .017), .02)
    limb([at(0, 1.690, .098), at(0, 1.650, .114)], [.008, .0125], .012)  # nose
    for s in (1, -1):
        cone(at(s * .012, 1.703, .098), at(s * .047, 1.703, .078), .0075, .0075, .014)
        hollow(at(s * .030, 1.680, .106), (.017, .011, .013), .012)
        ball(at(s * .030, 1.679, .083), (.0145, .012, .0125), .004)  # lids
        ball(at(s * .012, 1.645, .108), (.008, .0065, .008), .008)
        ball(at(s * .072, 1.672, .010), (.010, .027, .017), .008, (.32, 0))
    cone(at(-.017, 1.6175, .100), at(.017, 1.6175, .100), .0068, .0068, .006)
    cone(at(-.014, 1.6055, .098), at(.014, 1.6055, .098), .0070, .0070, .006)


# --- Turning them into meshes ---

def distance(p, q):
    a, b, r1, r2, k, m = q
    if m is not None:
        u = (p - a) @ m
        k0 = np.linalg.norm(u / b, axis=-1)
        k1 = np.linalg.norm(u / (b * b), axis=-1)
        return k0 * (k0 - 1) / np.maximum(k1, 1e-9), None
    d = b - a
    t = np.clip(((p - a) @ d) / max(d @ d, 1e-12), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * d, axis=-1) - (r1 + (r2 - r1) * t), t


def field(p):
    f = np.full(p.shape[:-1], 1.)
    for q in prims:
        size = (q[1].max() if q[5] is not None else max(q[2], q[3])) + q[4] + .03
        lo, hi = (q[0], q[0]) if q[5] is not None else (np.minimum(q[0], q[1]), np.maximum(q[0], q[1]))
        near = np.all((p > lo - size) & (p < hi + size), -1)
        if not near.any():
            continue
        d, _ = distance(p[near], q)
        g = f[near]; k = q[4]
        if q[5] is not None and q[2] < 0:
            h = np.maximum(k - np.abs(g + d), 0) / k
            f[near] = np.maximum(g, -d) + h * h * k * .25
        else:
            h = np.maximum(k - np.abs(g - d), 0) / k
            f[near] = np.minimum(g, d) - h * h * k * .25
    return f


def slope(p, e=.0012):
    g = np.stack([field(p + e * i) - field(p - e * i) for i in np.eye(3)], -1)
    return g / np.maximum(np.linalg.norm(g, axis=-1, keepdims=True), 1e-9)


def mesh(h):
    ends = [q[0] - q[1].max() for q in prims if q[5] is not None] + [np.minimum(q[0], q[1]) - max(q[2], q[3]) for q in prims if q[5] is None]
    tops = [q[0] + q[1].max() for q in prims if q[5] is not None] + [np.maximum(q[0], q[1]) + max(q[2], q[3]) for q in prims if q[5] is None]
    lo, hi = np.min(ends, 0) - .03, np.max(tops, 0) + .03
    axes = [np.arange(lo[i], hi[i], h) for i in range(3)]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), -1)
    f = np.concatenate([field(part) for part in np.array_split(grid, 24)])
    n = np.array(f.shape) - 1
    total = np.zeros((*n, 3)); count = np.zeros(n)
    corner = lambda o: f[o[0]:o[0] + n[0], o[1]:o[1] + n[1], o[2]:o[2] + n[2]]
    for ax in range(3):  # a vertex in the middle of where the surface cuts each cube
        others = [i for i in range(3) if i != ax]
        for u in (0, 1):
            for v in (0, 1):
                o = np.zeros(3, int); o[others[0]] = u; o[others[1]] = v
                a = corner(o); o2 = o.copy(); o2[ax] = 1; b = corner(o2)
                cuts = (a < 0) != (b < 0)
                t = np.where(cuts, a / np.where(cuts, a - b, 1), 0)
                where = np.broadcast_to(o.astype(float), (*n, 3)).copy(); where[..., ax] = t
                total += where * cuts[..., None]; count += cuts
    live = count > 0
    index = np.full(n, -1); index[live] = np.arange(live.sum())
    v = lo + h * (np.argwhere(live) + total[live] / count[live][:, None])
    tris = []
    for ax in range(3):
        u, w = (ax + 1) % 3, (ax + 2) % 3
        a = np.moveaxis(f, (ax, u, w), (0, 1, 2)); ids = np.moveaxis(index, (ax, u, w), (0, 1, 2))
        inside, out = a[:-1, 1:-1, 1:-1] < 0, a[1:, 1:-1, 1:-1] < 0
        for flip in (False, True):
            i, j, k = np.nonzero((inside & ~out) if not flip else (~inside & out))
            q = [ids[i, j, k], ids[i, j + 1, k], ids[i, j + 1, k + 1], ids[i, j, k + 1]]
            if flip:
                q.reverse()
            tris += [np.stack([q[0], q[1], q[2]], 1), np.stack([q[0], q[2], q[3]], 1)]
    tris = np.concatenate(tris)
    for _ in range(4):
        v = v - slope(v) * np.clip(field(v), -h, h)[:, None] * .8
    return v, slope(v), tris


def bones(v, tris, middle):
    """The nearest point on a bone for every vertex, evened out a little."""
    best = np.full(len(v), 9.); axis = np.zeros_like(v)
    for q in prims:
        if q[5] is not None and q[2] < 0:
            continue
        d, t = distance(v, q)
        p = np.broadcast_to(q[0], v.shape) if t is None else q[0] + t[:, None] * (q[1] - q[0])
        if t is None:  # a lump has its middle for a bone, so it counts for less
            d = d + .006
        closer = d < best
        best[closer] = d[closer]; axis[closer] = p[closer]
    edges = np.unique(np.sort(np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]]), 1), axis=0)
    many = np.bincount(edges.ravel(), minlength=len(v))[:, None]
    for _ in range(6):
        near = np.zeros_like(axis)
        np.add.at(near, edges[:, 0], axis[edges[:, 1]]); np.add.at(near, edges[:, 1], axis[edges[:, 0]])
        axis = .5 * axis + .5 * near / np.maximum(many, 1)
    far = np.linalg.norm(axis - middle, axis=1)
    return axis, far / far.max()


def write_glb(path, models):
    blob, views, accessors, meshes = b"", [], [], []

    def add(a, kind, comp, target, bounds=False):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, "target": target})
        accessors.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind,
                          **({"min": a.min(0).tolist(), "max": a.max(0).tolist()} if bounds else {})})
        blob += a.tobytes()
        return len(accessors) - 1

    f = lambda a: np.ascontiguousarray(a, np.float32)
    for name, v, n, tris, axis, far in models:
        attrs = {"POSITION": add(f(v), "VEC3", 5126, 34962, True), "NORMAL": add(f(n), "VEC3", 5126, 34962),
                 "TEXCOORD_0": add(f(axis[:, :2]), "VEC2", 5126, 34962), "TEXCOORD_1": add(f(np.stack([axis[:, 2], far], 1)), "VEC2", 5126, 34962)}
        meshes.append({"name": name, "primitives": [{"attributes": attrs, "indices": add(np.ascontiguousarray(tris.reshape(-1), np.uint32), "SCALAR", 5125, 34963)}]})
    doc = {"asset": {"version": "2.0", "generator": "make_clones.py"}, "scene": 0, "scenes": [{"nodes": list(range(len(meshes)))}],
           "nodes": [{"name": m["name"], "mesh": i} for i, m in enumerate(meshes)], "meshes": meshes,
           "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    j = json.dumps(doc).encode()
    j += b" " * (-len(j) % 4)
    blob += b"\0" * (-len(blob) % 4)
    with open(path, "wb") as out:
        out.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(blob)))
        out.write(struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(blob), 0x004E4942) + blob)


if __name__ == "__main__":
    models = []
    for make, h, middle in ((fold, .0110, (0, .76, -.07)), (branch, .0110, (0, .84, -.03)), (reach, .0110, (0, .30, -.04)), (lump, .0120, (0, .62, 0)),
            (slump, .0110, (-.08, .14, -.1)), (seed, .0058, (0, .085, -.03)), (person, .0115, (0, 1.40, 0))):
        prims.clear()
        make()
        v, n, tris = mesh(h)
        axis, far = bones(v, tris, np.array(middle))
        models.append((make.__name__, v, n, tris, axis, far))
        if make != seed:  # a rough one, for the lidar to hit
            lv, ln, lt = mesh(.021)
            models.append((make.__name__ + "_rough", lv, ln, lt, lv * 0, lv[:, 0] * 0))
        wide = np.hypot(v[:, 0], v[:, 2]).max()
        print("%-7s %6d vertices, %6d triangles, %.2f to %.2f m high, %.2f from the middle" % (make.__name__, len(v), len(tris), v[:, 1].min(), v[:, 1].max(), wide))
    write_glb("models/clones.glb", models)
