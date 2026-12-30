#!/usr/bin/env python3
"""Sculpts the entity and writes models/entity.glb and models/entity_hulls.json.

The body is a signed distance field: bones, ribs and sinew melted together, then
turned into a mesh and skinned. Run from the project folder; needs numpy.
Y is up, it faces -Z, and 1 unit is 1 metre.

Vertex data for shaders/flesh.gdshader:
  UV = rest position x, y     UV2 = rest position z, 0
  COLOR = (openness of the surface, rot, bare bone, 1 on the skin and 0 inside the head)

The head is made of separate pieces that fit together: the back of the skull, two
halves of the face and two of the jaw. Shut, only a thin seam shows. They swing apart
like petals (bones faceR, faceL, jawR, jawL), and there are teeth all the way in.
"""
import json
import os
import struct
from multiprocessing import get_context
os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")  # we use processes instead
import numpy as np

# --- Skeleton: name, parent, position ---
BONES = [
    ("hips", None, (0, 1.25, .05)), ("spine", "hips", (0, 1.45, .08)),
    ("chest", "spine", (0, 1.72, .09)), ("neck", "chest", (0, 2.08, -.08)),
    ("head", "neck", (0, 2.27, -.24)), ("jaw", "head", (0, 2.265, -.265)),
]
H = np.array([0, 2.385, -.285])  # the middle of the skull
HINGE = H[2] + .050  # the face comes away in front of here
SEAM = .0012
MAW = (0, -.012, -.022), (.052, .044, .098)  # the hollow behind the face, from H
for s, n in ((1, "R"), (-1, "L")):
    BONES += [
        ("face" + n, "head", (s * .058, H[1] - .02, HINGE)),
        ("jaw" + n, "jaw", (s * .060, H[1] - .10, H[2] + .005)),
        ("scap" + n, "chest", (s * .06, 1.98, .10)),  # the shoulder blade, which the arm hangs from
        ("uparm" + n, "scap" + n, (s * .335, 2.025, -.01)),
        ("forearm" + n, "uparm" + n, (s * .585, 1.485, .02)),
        ("hand" + n, "forearm" + n, (s * .800, .955, -.05)),
        ("finger0" + n, "hand" + n, (s * .810, .840, -.130)),
        ("finger1" + n, "hand" + n, (s * .840, .820, -.086)),
        ("finger2" + n, "hand" + n, (s * .855, .817, -.038)),
        ("finger3" + n, "hand" + n, (s * .850, .835, .008)),
        ("thumb" + n, "hand" + n, (s * .770, .910, -.105)),
        ("thigh" + n, "hips", (s * .135, 1.21, .04)),
        ("shin" + n, "thigh" + n, (s * .165, .66, -.02)),
        ("foot" + n, "shin" + n, (s * .165, .09, .05)),
    ]
NAMES = [b[0] for b in BONES]
POS = {b[0]: np.array(b[2], float) for b in BONES}

prims = []  # (kind, bone, blend, args, rot, bone_colour, layer)
cuts = []
layer = "body"  # which piece the parts being added belong to


def cone(bone, a, b, r1, r2, k=.03, rot=0., bare=0.):
    prims.append(("cone", NAMES.index(bone), k, (np.array(a, float), np.array(b, float), r1, r2), rot, bare, layer))


def ball(bone, c, r, k=.03, rot=0., pitch=0., roll=0.):
    r = (r, r, r) if np.isscalar(r) else r
    prims.append(("ball", NAMES.index(bone), k, (np.array(c, float), np.array(r, float), rotation(pitch, roll)), rot, 0., layer))


def cut(c, r, k=.02, pitch=0., roll=0.):
    cuts.append((k, (np.array(c, float), np.array(r, float), rotation(pitch, roll)), layer))


def rotation(pitch, roll):
    cp, sp, cr, sr = np.cos(pitch), np.sin(pitch), np.cos(roll), np.sin(roll)
    return np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]]) @ np.array([[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]])


def curve(bone, pts, r1, r2, k, rot=0., bare=0.):
    n = len(pts) - 1
    for i in range(n):
        cone(bone, pts[i], pts[i + 1], r1 + (r2 - r1) * i / n, r1 + (r2 - r1) * (i + 1) / n, k, rot, bare)


def muscle(bone, a, b, r, k, belly=.4, rot=0., to=None):
    """A strap from a to b, thickest at `belly` of the way and thin where it ties on.
    With `to`, the far end belongs to that bone, so the strap stretches between the two."""
    a, b = np.array(a, float), np.array(b, float)
    mid = a + (b - a) * belly
    cone(bone, a, mid, r * .50, r, k, rot)
    cone(to or bone, mid, b, r, r * .42, k, rot)


def on(name):
    global layer
    layer = name


def fang(bone, root, tip, r, hook=(0, 0, 0)):
    """A tooth, bent on its way from root to tip."""
    root, tip = np.array(root, float), np.array(tip, float)
    mid = (root + tip) / 2 + np.array(hook, float)
    cone(bone, root, mid, r, r * .58, .002, 0, 1.)
    cone(bone, mid, tip, r * .58, .0008, .002, 0, 1.)


def sculpt():
    # Trunk: a big frame gone hungry. Deep ribcage, hollow belly, heavy hips and shoulders
    ball("hips", (0, 1.25, .055), (.150, .10, .095), .05)
    ball("spine", (0, 1.47, .080), (.115, .24, .078), .06)
    ball("chest", (0, 1.85, .055), (.222, .255, .150), .06)
    ball("chest", (0, 1.69, .055), (.200, .16, .146), .07)
    ball("chest", (0, 2.01, .035), (.265, .100, .118), .06)
    for s in (1, -1):  # wasted belly cords
        for i in range(3):
            y = 1.62 - .105 * i
            muscle("spine", (s * .038, y, -.030 + .006 * i), (s * .042, y - .11, -.022 + .008 * i), .021, .035)
        muscle("spine", (s * .130, 1.62, .03), (s * .125, 1.33, .02), .040, .07)  # flank
        muscle("spine", (s * .045, 1.72, .150), (s * .048, 1.26, .120), .040, .025)  # beside the backbone
        muscle("chest", (s * .045, 2.04, .115), (s * .045, 1.62, .155), .036, .025)
    cut((0, 1.49, -.135), (.135, .11, .10), .06)  # starved belly
    for i in range(17):  # vertebrae
        t = i / 16
        y = 1.24 + .92 * t
        z = .172 + .020 * np.sin(t * 2.7) - .185 * max(0, t - .62) / .38 * 1.10
        ball("hips" if t < .15 else "spine" if t < .45 else "chest" if t < .9 else "neck", (0, y, z), (.016, .021, .026), .030)
    for s in (1, -1):
        n = "R" if s > 0 else "L"
        u, f, h = POS["uparm" + n], POS["forearm" + n], POS["hand" + n]
        cone("hips", (s * .05, 1.28, .135), (s * .135, 1.335, .01), .026, .020, .05)  # pelvis crest
        cone("hips", (s * .135, 1.335, .01), (s * .10, 1.24, -.045), .020, .017, .05)
        ball("hips", (s * .112, 1.220, .085), (.062, .115, .060), .06)  # what is left of its buttocks
        for i in range(8):  # ribs, drooping towards the front
            t = i / 7
            y = 2.01 - .41 * t
            w = .172 + .072 * np.sin(min(1, t * 1.25 + .25) * np.pi * .75) - .035 * t
            d = .158 - .012 * t
            pts = []
            stop = 2.55 if i < 6 else 1.9 - .25 * (i - 6)
            for a in np.linspace(.12, stop, 8):
                pts.append((s * w * np.sin(a), y - .085 * a / 2.6 * (1 + t), .055 + d * np.cos(a) * (1 if a < 1.57 else 1.03)))
            curve("chest", pts, .0150, .0125 if i < 6 else .005, .026)
        cone("chest", (s * .02, 2.055, -.095), (s * .14, 2.09, -.095), .017, .019, .016)  # collarbone, let into the shoulder
        cone("scap" + n, (s * .14, 2.09, -.095), u + (s * -.012, .015, 0), .019, .021, .016)
        curve("chest", [(s * .025, 1.76, -.100), (s * .085, 1.68, -.092), (s * .150, 1.585, -.050), (s * .185, 1.535, .01)], .013, .010, .030)  # the edge the ribs end on
        # Chest muscle: thin straps from the breastbone and ribs out to the arm
        for y, r in ((2.02, .038), (1.94, .038), (1.86, .032)):
            muscle("chest", (s * .035, y, -.100), u + (s * -.020, -.050, -.025), r, .022, .5, to="uparm" + n)
        # Shoulder blade, and the straps that work it
        ball("scap" + n, (s * .155, 1.915, .176), (.080, .120, .030), .025, pitch=.12, roll=s * .25)
        cone("scap" + n, (s * .06, 1.985, .204), (s * .320, 2.075, .055), .018, .024, .020)
        muscle("scap" + n, (s * .14, 1.92, .180), u + (0, .005, .035), .046, .022)
        muscle("chest", (s * .040, 2.115, .045), (s * .285, 2.085, .040), .056, .03, .4)  # hunched up beside its neck
        muscle("chest", (s * .110, 1.62, .125), u + (s * -.015, -.080, .030), .050, .030, .55, to="uparm" + n)  # down the side of its back
        cone("chest", (s * .055, 2.05, .02), (s * .028, 2.2, -.12), .031, .021, .03)  # neck cords
        cone("neck", (s * .030, 2.06, -.085), (s * .048, 2.25, -.150), .014, .013, .014)
        # Arms: long, roped, thick at the shoulder and again below the elbow
        d = f - u
        ball("uparm" + n, u + (s * .004, -.004, 0), (.074, .072, .078), .035)
        cone("uparm" + n, u, f, .040, .034, .03)
        for z, y in ((-.034, -.015), (0., .012), (.036, -.010)):  # three heads to the shoulder
            muscle("uparm" + n, u + (s * .008, y, z), u + d * .52 + (s * .012, 0, z * .3), .057, .014, .32)
        muscle("uparm" + n, u + d * .16 + (0, 0, -.022), f + (0, .01, -.022), .053, .014, .55)  # biceps
        muscle("uparm" + n, u + d * .10 + (s * .006, 0, .026), f + (s * .006, .02, .026), .056, .014, .45)  # triceps
        cone("uparm" + n, u + d * .30 + (0, 0, .062), u + d * .88 + (0, 0, .054), .010, .016, .035)  # slack skin
        ball("forearm" + n, f + (0, 0, .018), (.036, .044, .042), .02)
        d = h - f
        cone("forearm" + n, f, h, .036, .029, .025, .15)
        muscle("forearm" + n, f + (s * .018, .055, -.012), f + d * .66 + (s * .010, 0, -.012), .053, .014, .38)
        muscle("forearm" + n, f + (s * -.018, .010, -.012), f + d * .72 + (s * -.008, 0, -.010), .049, .014, .34)
        muscle("forearm" + n, f + (0, .0, .018), f + d * .85 + (0, 0, .016), .034, .012, .30, .15)
        for x, z in ((.012, -.020), (-.014, -.016), (.0, .024)):  # tendons
            cone("forearm" + n, f + d * .55 + (s * x, 0, z * .9), h + (s * x, 0, z), .010, .010, .010, .3)
        # Hands: broad and heavy, with fingers a little too long
        ball("hand" + n, h, (.032, .032, .040), .018, .6)
        ball("hand" + n, h + (s * .026, -.072, -.012), (.026, .080, .062), .025, .7, roll=s * .30)
        for i in range(4):
            a = POS["finger%d%s" % (i, n)]
            cone("hand" + n, h + (0, 0, -.018 + .012 * i), a, .0200, .0185, .014, .75)
            length = (.235, .285, .290, .225)[i]
            out = np.array([s * (.18 + .06 * i), -1, (-.18, -.05, .06, .20)[i]])
            out /= np.linalg.norm(out)
            bend = np.array([-s * .30, 0, -.12])
            b = a + out * length * .42
            c = b + (out + bend * .45) / np.linalg.norm(out + bend * .45) * length * .30
            e = c + (out + bend) / np.linalg.norm(out + bend) * length * .28
            curve("finger%d%s" % (i, n), [a, b], .0175, .0140, .008, .85)
            curve("finger%d%s" % (i, n), [b, c], .0145, .0115, .007, .95)
            curve("finger%d%s" % (i, n), [c, e], .0118, .0028, .005, 1.)
            for joint, r in ((a, .0225), (b, .0185), (c, .0145)):
                ball("finger%d%s" % (i, n), joint, r, .008, .9)
        a = POS["thumb" + n]
        cone("hand" + n, h, a, .023, .021, .014, .75)
        muscle("hand" + n, h + (0, -.01, -.02), a + (s * -.012, -.035, -.012), .026, .015, .6, .75)
        b = a + (-s * .052, -.085, -.060)
        c = b + (-s * .012, -.078, -.012)
        cone("thumb" + n, a, b, .0195, .0150, .008, .85)
        cone("thumb" + n, b, c, .0150, .0030, .006, 1.)
        ball("thumb" + n, b, .0185, .008, .9)
        # Legs: the thigh of something that jumps, wasted to straps over the bone
        t, k, f = POS["thigh" + n], POS["shin" + n], POS["foot" + n]
        d = k - t
        ball("thigh" + n, t + (s * .024, 0, 0), (.074, .080, .080), .04)
        cone("thigh" + n, t, k, .054, .038, .03)
        muscle("thigh" + n, t + (s * .038, .0, -.030), k + (s * .022, .035, -.018), .057, .013, .42)
        muscle("thigh" + n, t + (s * -.016, -.02, -.036), k + (s * -.020, .030, -.018), .054, .013, .50)
        muscle("thigh" + n, t + (s * .028, -.01, .050), k + (s * .020, -.02, .030), .053, .013, .40)
        muscle("thigh" + n, t + (s * -.026, -.03, .042), k + (s * -.022, -.03, .028), .050, .013, .36)
        ball("shin" + n, k + (0, .004, -.018), (.045, .054, .044), .020)
        d = f - k
        cone("shin" + n, k, f, .033, .026, .025, .1)
        muscle("shin" + n, k + (s * .025, .030, .026), k + d * .60 + (s * .010, 0, .030), .050, .013, .42)  # calf, in two halves
        muscle("shin" + n, k + (s * -.026, .030, .026), k + d * .68 + (s * -.008, 0, .030), .052, .013, .42)
        muscle("shin" + n, k + (s * .020, -.02, -.006), k + d * .85 + (s * .012, 0, -.010), .031, .016, .30)
        cone("shin" + n, k + d * .55 + (0, 0, .030), f + (0, -.025, .052), .016, .013, .016, .25)  # heel cord
        cone("shin" + n, k + (0, -.04, -.026), f + (0, .03, -.018), .014, .012, .014)  # shin ridge
        # Feet: long, flat and splayed
        ball("foot" + n, f + (0, -.046, .036), (.036, .038, .048), .02, .5)
        cone("foot" + n, f + (0, -.008, -.008), f + (s * .010, -.058, -.150), .036, .027, .025, .6)
        for i in range(4):
            a = f + (s * (-.036 + .028 * i + .008), -.064, -.145 + .008 * i)
            b = a + (s * (-.014 + .012 * i), .010, -.068 + .007 * i)
            cone("foot" + n, f + (s * (-.018 + .014 * i), -.030, -.05), a, .017, .016, .012, .7)
            curve("foot" + n, [a, b], .0185, .0145, .007, .9)
            curve("foot" + n, [b, b + (0, -.026, -.044)], .0135, .0030, .006, 1.)
            ball("foot" + n, b, .0165, .008, .9)
    # Neck: too long, bent forward
    curve("neck", [(0, 2.05, .01), (0, 2.14, -.070), (0, 2.22, -.160), (0, 2.29, -.220)], .074, .054, .03)
    # Skull: low and flat, swept back over the neck. No forehead, no nose to speak of
    on("skull")
    ball("head", H + (0, -.022, .000), (.082, .074, .130), .03)
    ball("head", H + (0, -.004, .095), (.068, .058, .115), .05, pitch=-.16)
    for i in range(5):  # a ridge along the top, like the end of the spine
        ball("head", H + (0, .052 - .004 * i, .02 + .038 * i), (.010, .012, .016), .022)
    cone("head", H + (0, -.03, -.085), H + (0, -.078, -.112), .055, .037, .035)  # face
    for s in (1, -1):
        cone("head", H + (s * .070, -.045, -.045), H + (s * .036, -.062, -.118), .012, .010, .028)  # cheekbone
        cone("head", H + (s * .076, .008, -.045), H + (s * .020, .012, -.124), .011, .010, .026)  # brow
        cone("head", H + (s * .074, .006, -.045), H + (s * .052, .010, .10), .009, .007, .03)  # and on round the side
        cut(H + (s * .034, -.018, -.150), (.023, .024, .022), .030)  # skin sunk where eyes should be
        cut(H + (s * .092, -.045, .01), (.018, .040, .06), .03)  # sunken temples
    cut(H + (0, -.150, -.085), (.044, .070, .075), .014)  # throat
    for s, n in ((1, "R"), (-1, "L")):
        # Cheek sinew, stretched between the skull and the hanging jaw
        on("cheek" + n)
        for i, (z, r) in enumerate(((-.035, .0050), (-.055, .0034), (-.072, .0028), (-.088, .0020))):
            cone("face" + n, H + (s * (.056 - i * .003), -.070, z), H + (s * (.050 - i * .004), -.205 - .012 * i, z + .012), r, r * .8, .007, .55)
        # Teeth: long, uneven, hooked inwards, with a second row behind the first
        for row, (count, size, back) in enumerate(((6, 1., 0.), (4, .55, .020))):
            for i in range(count):
                on("face" + n)
                a = .16 + i * 1.66 / count + row * .13
                wide, deep = .047 - back * .9, .064 - back
                x, z = s * wide * np.sin(a), -.075 - deep * np.cos(a)
                l = (.060, .088, .056, .070, .046, .034)[i] * size * (1.08 if s > 0 else .94)
                mid = H + (x * 1.02, -.088 - l * .55, z * 1.01)
                cone("face" + n, H + (x, -.076, z), mid, .0082 * size ** .5, .0046 * size ** .5, .002, 0, 1.)
                cone("face" + n, mid, H + (x * .86, -.088 - l, z * .93), .0046 * size ** .5, .0010, .002, 0, 1.)
                on("jaw" + n)
                a += .83 / count  # the lower ones sit in the gaps
                x, z = s * (wide - .003) * np.sin(a), -.060 - (deep - .002) * np.cos(a)
                l = (.074, .050, .078, .052, .040, .028)[i] * size * (.92 if s > 0 else 1.1)
                foot = -.238 + .035 * i / 7
                mid = H + (x * 1.02, foot + l * .55, z * 1.01)
                cone("jaw" + n, H + (x, foot - .006, z), mid, .0080 * size ** .5, .0044 * size ** .5, .002, 0, 1.)
                cone("jaw" + n, mid, H + (x * .86, foot + l, z * .94), .0044 * size ** .5, .0010, .002, 0, 1.)
        # Inside the face: ring upon ring of them round each half, all pointing in
        on("face" + n)
        c, r = np.array(MAW[0]), np.array(MAW[1])
        for row, (count, deep, size) in enumerate(((13, .10, 1.), (11, .42, .85), (8, .72, .65))):
            for i in range(count):
                a = -2.45 + 4.9 * (i + .5 * (row % 2) + (.0 if s > 0 else .35)) / count  # not at the back, where the throat is
                rim = np.sqrt(1 - deep ** 2)
                root = c + (s * deep * r[0], rim * r[1] * np.sin(a), -rim * r[2] * np.cos(a))
                middle = c + (s * deep * r[0] * .5, 0, 0)
                l = (.050, .036, .058, .042)[(i * 3 + row) % 4] * size
                way = (middle - root) * (1.9, 1.3, .8) + .012 * np.sin((i * 2.4 + row, i * 4.1 + s, i * 3.3))  # none of them quite straight
                way /= np.linalg.norm(way)
                fang("face" + n, H + root - way * .004, H + root + way * l, .0074 * size ** .5, (-s * .003, 0, 0))
        # Jaw, hanging far too low
        on("jaw" + n)
        J = H + (0, -.248, -.062)
        curve("jaw" + n, [H + (s * .066, -.085, .005), H + (s * .060, -.165, -.004), J + (s * .043, .012, -.015), J + (s * .024, -.004, -.052), J + (0, -.006, -.062)], .015, .013, .012)
        ball("jaw" + n, J + (0, .002, -.012), (.040, .011, .050), .02, .5)
    on("tongue")
    curve("jaw", [(0, 2.205, -.175), J + (0, .004, .004), J + (.004, .020, -.030), J + (-.003, .030, -.052)], .021, .007, .02, .3)
    # The throat: more rings, further down
    on("core")
    for row, (z, wide, count) in enumerate(((HINGE + .002, .92, 13), (HINGE + .024, .66, 10))):
        for i in range(count):
            a = 2 * np.pi * (i + .5 * row) / count
            root = np.array([MAW[1][0] * wide * np.cos(a), H[1] + MAW[0][1] + MAW[1][1] * wide * np.sin(a), z])
            tip = np.array([root[0] * .42, H[1] + MAW[0][1] + (root[1] - H[1] - MAW[0][1]) * .42, z - .022])
            fang("head", root + (root - tip) * .2, tip, .0066)
    cut(H + MAW[0] + (0, 0, .0), MAW[1], .006)
    cut(H + (0, -.020, .100), (.026, .026, .075), .012, pitch=.35)
    # Strings of spit and sinew from one half of the face to the other
    on("strand")
    for y, z, r in ((.020, -.075, .0022), (.004, -.10, .0016), (-.022, -.055, .0026), (-.030, -.095, .0018), (.012, -.02, .0028), (-.012, -.118, .0014)):
        curve("head", [H + (-.050, y, z), H + (-.02, y - .012, z + .006), H + (.022, y - .010, z), H + (.050, y + .006, z + .004)], r * 1.0, r * .8, .004, .1)


# --- Distance field ---

def prim_distance(p, q):
    kind, _, _, a = q[:4]
    if kind == "cone":
        d = a[1] - a[0]
        t = np.clip(((p - a[0]) @ d) / (d @ d), 0, 1)
        return np.linalg.norm(p - a[0] - t[:, None] * d, axis=1) - (a[2] + (a[3] - a[2]) * t)
    return ellipsoid(p, a)


def ellipsoid(p, a):
    v = (p - a[0]) @ a[2]
    k0 = np.linalg.norm(v / a[1], axis=1)
    k1 = np.linalg.norm(v / a[1] ** 2, axis=1)
    return np.where(k0 < 1e-4, -a[1].min(), k0 * (k0 - 1) / np.maximum(k1, 1e-6))


def smin(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.minimum(a, b) - h * h * k * .25


def reach(q):
    if q[0] == "cone":
        lo, hi, r = np.minimum(*q[3][:2]), np.maximum(*q[3][:2]), max(q[3][2:])
    else:
        lo, hi, r = q[3][0], q[3][0], q[3][1].max()
    return lo - r - q[2], hi + r + q[2]


# piece -> the layers it is made of. "whole" is the head as if it had never been opened.
PIECES = {"core": ("body", "skull", "core"), "whole": ("body", "skull"), "tongue": ("tongue",), "strand": ("strand",)}
for n in "RL":
    PIECES["face" + n] = ("body", "skull", "face" + n)
    PIECES["jaw" + n] = ("jaw" + n,)
    PIECES["cheek" + n] = ("cheek" + n,)


def field(p, details=False, piece="core"):
    """Distance to the surface. With details, also bone distances, rot and bare bone."""
    out = np.full(len(p), 9., np.float64)
    teeth = np.full(len(p), 9.)
    per_bone = np.full((len(p), len(BONES)), 9.) if details else None
    rot_sum, rot_w = np.zeros(len(p)), np.full(len(p), 1e-9)
    lo, hi = p.min(0), p.max(0)
    for q in prims:
        if q[6] not in PIECES[piece]:
            continue
        a, b = reach(q)
        if not details and (np.any(a > hi + .02) or np.any(b < lo - .02)):
            continue
        d = prim_distance(p, q)
        if q[5]:
            teeth = np.minimum(teeth, d)
        else:
            out = smin(out, d, q[2])
        if details:
            per_bone[:, q[1]] = np.minimum(per_bone[:, q[1]], d)
            w = np.exp(-np.maximum(d, -.01) / .008)
            rot_sum += w * q[4]
            rot_w += w
    for k, a, of in cuts:
        if of in ("body", "skull") or (of == "core" and piece in ("core", "faceR", "faceL")):
            out = -smin(-out, ellipsoid(p, a), k)
    side = {"R": 1, "L": -1}.get(piece[-1])
    if piece == "core":
        high = np.maximum(p[:, 1] - H[1] + .15, 0) * 9  # only the head is cut away, not what is below it
        out = np.maximum(out, np.minimum(HINGE - p[:, 2], high))
    elif piece.startswith("face"):
        out = np.maximum(out, np.maximum(SEAM - side * p[:, 0], p[:, 2] - HINGE))
    elif piece.startswith("jaw"):
        out = np.maximum(out, SEAM - side * p[:, 0])
    flesh = out
    out = np.minimum(out, teeth)
    if details:
        return out, per_bone, rot_sum / rot_w, teeth < flesh
    return out


def sample(p, details=False, piece="core"):
    """field() over many points, shared between CPU cores in nearby clumps."""
    order = np.argsort(p[:, 1], kind="stable") if len(p) else np.arange(0)
    chunks = [order[i:i + 6000] for i in range(0, len(p), 6000)]
    got = pool.starmap(field, [(p[c], details, piece) for c in chunks])
    if not details:
        got = [(g,) for g in got]
    out = []
    for parts in zip(*got):
        whole = np.empty((len(p),) + parts[0].shape[1:], parts[0].dtype)
        for c, part in zip(chunks, parts):
            whole[c] = part
        out.append(whole)
    return out if details else out[0]


# --- Mesh ---

def surface(lo, hi, h, keep, piece="core"):
    """Naive surface nets over a box. keep(points) picks which part to output."""
    axes = [np.arange(a, b, h) for a, b in zip(lo, hi)]
    n = [len(a) for a in axes]
    blocks = [(i, j) for i in range(0, n[0], 12) for j in range(0, n[1], 12)]
    grids = [np.stack(np.meshgrid(axes[0][i:i + 12], axes[1][j:j + 12], axes[2], indexing="ij"), -1) for i, j in blocks]
    val = np.empty(n)
    # Small blocks, so far-away parts are skipped
    for (i, j), g, d in zip(blocks, grids, pool.starmap(field, [(g.reshape(-1, 3), False, piece) for g in grids])):
        val[i:i + 12, j:j + 12] = d.reshape(g.shape[:3])
    inside = val < 0
    total = np.zeros([k - 1 for k in n] + [3])
    count = np.zeros([k - 1 for k in n])
    for ax in range(3):
        a = np.moveaxis(val, ax, 0)
        s = np.moveaxis(inside, ax, 0)
        cross = s[:-1] != s[1:]
        t = np.where(cross, a[:-1] / np.where(cross, a[:-1] - a[1:], 1), 0)
        cross, t = np.moveaxis(cross, 0, ax), np.moveaxis(t, 0, ax)
        o = [x for x in range(3) if x != ax]
        for i in (0, 1):
            for j in (0, 1):
                sl = [slice(None)] * 3
                sl[o[0]] = slice(i, n[o[0]] - 1 + i)
                sl[o[1]] = slice(j, n[o[1]] - 1 + j)
                c = cross[tuple(sl)]
                count += c
                total[..., ax] += t[tuple(sl)]
                total[..., o[0]] += c * i
                total[..., o[1]] += c * j
    used = count > 0
    ids = np.full(used.shape, -1)
    ids[used] = np.arange(used.sum())
    verts = (np.argwhere(used) + total[used] / count[used][:, None]) * h + np.array(lo)
    faces = []
    for ax in range(3):
        o = [(ax + 1) % 3, (ax + 2) % 3]
        s = np.moveaxis(inside, ax, 0)
        cross = np.argwhere(np.moveaxis(s[:-1] != s[1:], 0, ax))
        cross = cross[(cross[:, o[0]] > 0) & (cross[:, o[1]] > 0) & (cross[:, o[0]] < n[o[0]] - 1) & (cross[:, o[1]] < n[o[1]] - 1)]
        e0, e1 = np.eye(3, dtype=int)[o[0]], np.eye(3, dtype=int)[o[1]]
        quad = np.stack([ids[tuple((cross - d).T)] for d in (e0 + e1, e1, 0 * e0, e0)], 1)
        flip = ~inside[tuple(cross.T)]
        quad[flip] = quad[flip][:, ::-1]
        faces.append(quad)
    quads = np.concatenate(faces)
    quads = quads[keep(verts[quads].mean(1))]
    tris = np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]])
    index, tris = np.unique(tris, return_inverse=True)
    return verts[index], tris.reshape(-1, 3)


NECK = np.array([0, 2.15, -.09]), np.array([0, .62, -.78])  # seams hide under the collar and cuffs


def past_neck(p, slack=0.):
    return (p - NECK[0]) @ NECK[1] > -slack


def past_wrist(p, slack=0.):
    out = np.zeros(len(p), bool)
    for n in "RL":
        f, h = POS["forearm" + n], POS["hand" + n]
        d = (h - f) / np.linalg.norm(h - f)
        near = np.linalg.norm(p - h, axis=1) < .5
        out |= near & ((p - (f + (h - f) * .82)) @ d > -slack)
    return out


def build():
    """Every piece: (which, vertices, triangles)."""
    whole = lambda p: np.ones(len(p), bool)
    parts = [("core", *surface(*box)) for box in (
        ((-.98, -.02, -.38), (.98, 2.32, .36), .0130, lambda p: ~past_neck(p, .0) & ~past_wrist(p, .0)),
        ((-.13, 2.04, -.50), (.13, 2.56, .06), .0042, lambda p: past_neck(p, .012)),
        ((.56, .44, -.30), (1.09, 1.12, .17), .0066, lambda p: past_wrist(p, .012)),
        ((-1.09, .44, -.30), (-.56, 1.12, .17), .0066, lambda p: past_wrist(p, .012)),
    )]
    for name in PIECES:
        if name not in ("core", "whole"):
            h = .0034 if name[:4] in ("face", "jawR", "jawL") else .0022 if name == "strand" else .003
            parts.append((name, *surface((-.12, 2.06, -.47), (.12, 2.47, -.10), h, whole, name)))
    return parts


def blend(a, b, share):
    """Skin weights that go from bone a to bone b."""
    n = len(share)
    joints = np.tile([NAMES.index(a), NAMES.index(b), 0, 0], (n, 1))
    return joints, np.stack([1 - share, share, share * 0, share * 0], 1)


def ramp(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def finish(piece, v):
    """Settle a piece onto its true surface, colour it and tie it to the bones."""
    at = lambda p, *more: sample(p, *more, piece=piece)
    for _ in range(2):
        e = .002 if piece == "core" else .0012
        g = np.stack([at(v + d) - at(v - d) for d in np.eye(3) * e], 1)
        normal = g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
        v = v - normal * np.clip(at(v), -.003, .003)[:, None]
    _, bones, rot, bare = at(v, True)
    openness = np.ones(len(v))
    for step in (.012, .03, .07):
        openness *= .45 + .55 * np.clip(at(v + normal * step) / step, 0, 1)
    near = np.clip(1.5 - np.linalg.norm(v - (H + (0, -.15, -.07)), axis=1) / .078, 0, 1) * np.clip(1.4 - openness * 1.4, 0, 1)
    rot = np.maximum(rot, near * 1.5)
    throat = np.linalg.norm((v - (H + (0, -.150, -.080))) / (.050, .085, .080), axis=1)
    rot = np.maximum(rot, np.clip((1.25 - throat) * 6, 0, 1))
    # Whatever lies under the skin of the shut head is raw
    raw = np.zeros(len(v))
    if piece == "strand":
        raw[:] = 1
    elif piece == "tongue":
        raw[:] = .3
    elif piece == "core" or piece.startswith("face"):
        raw = ramp(-sample(v, piece="whole"), .003, .008) * (v[:, 1] > H[1] - .10)
    rot = rot * (1 - raw)
    colour = np.stack([openness, np.clip(rot, 0, 1), bare, 1 - raw], 1)
    if piece == "core":  # the nearest bones win, blended over a few centimetres
        order = np.argsort(bones, 1)[:, :4]
        d = np.take_along_axis(bones, order, 1)
        soft = np.where(past_wrist(v), .009, np.where(np.linalg.norm(v - (0, 1.8, 0), axis=1) < .50, .026, .018))[:, None]
        w = np.exp(-(d - d[:, :1]) / soft)
        w[w < .02] = 0
        w /= w.sum(1, keepdims=True)
    elif piece.startswith("face"):  # nothing moves where it joins the rest, so the skin never tears there
        order, w = blend("head", piece, ramp(HINGE - v[:, 2], .0, .045))
    elif piece.startswith("jaw"):
        order, w = blend("jaw", piece, np.ones(len(v)))
    elif piece.startswith("cheek"):
        order, w = blend("jaw" + piece[-1], "face" + piece[-1], ramp(v[:, 1] - H[1], -.20, -.075))
    elif piece == "strand":
        order, w = blend("faceL", "faceR", np.clip(v[:, 0] / .096 + .5, 0, 1))
    else:
        order, w = blend("jaw", "head", ramp(v[:, 1] - H[1], -.225, -.17))
    return v, normal, colour, order, w


def main():
    done, faces, at = [], [], 0
    for piece, v, tris in build():
        done.append(finish(piece, v))
        faces.append(tris + at)
        at += len(v)
    v, normal, colour, order, w = (np.concatenate(a) for a in zip(*done))
    tris = np.concatenate(faces)
    main_bone = np.take_along_axis(order, w.argmax(1)[:, None], 1)[:, 0]
    # Simple hulls for the lidar to hit: extreme points of each bone's share
    hulls = {}
    ray = np.random.default_rng(1).normal(size=(60, 3))
    for i, name in enumerate(NAMES):
        mine = v[main_bone == i]
        if len(mine) > 20:
            hulls[name] = np.round(mine[np.unique(np.argmax(mine @ ray.T, 0))], 4).tolist()
    json.dump(hulls, open("models/entity_hulls.json", "w"))
    write_glb("models/entity.glb", v, normal, tris, colour, order, w)
    print("%d vertices, %d triangles, height %.2f, lowest %.3f" % (len(v), len(tris), v[:, 1].max(), v[:, 1].min()))


def write_glb(path, v, normal, tris, colour, joints, weights):
    blob, views, accessors = b"", [], []

    def add(a, kind, comp, target=None, bounds=False):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, **({"target": target} if target else {})})
        accessors.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind,
                          **({"min": a.min(0).tolist(), "max": a.max(0).tolist()} if bounds else {})})
        blob += a.tobytes()
        return len(accessors) - 1

    f = lambda a: np.ascontiguousarray(a, np.float32)
    attrs = {
        "POSITION": add(f(v), "VEC3", 5126, 34962, True), "NORMAL": add(f(normal), "VEC3", 5126, 34962),
        "TEXCOORD_0": add(f(v[:, :2]), "VEC2", 5126, 34962), "TEXCOORD_1": add(f(np.stack([v[:, 2], v[:, 2] * 0], 1)), "VEC2", 5126, 34962),
        "COLOR_0": add(f(colour), "VEC4", 5126, 34962),
        "JOINTS_0": add(np.ascontiguousarray(joints, np.uint16), "VEC4", 5123, 34962), "WEIGHTS_0": add(f(weights), "VEC4", 5126, 34962),
    }
    index = add(np.ascontiguousarray(tris.reshape(-1), np.uint32), "SCALAR", 5125, 34963)
    inverse = np.tile(np.eye(4, dtype=np.float32), (len(BONES), 1, 1))
    nodes = []
    for i, (name, parent, pos) in enumerate(BONES):
        inverse[i, 3, :3] = -np.array(pos)  # column-major
        local = np.array(pos, float) - (POS[parent] if parent else 0)
        kids = [j for j, b in enumerate(BONES) if b[1] == name]
        nodes.append({"name": name, "translation": local.tolist(), **({"children": kids} if kids else {})})
    ibm = add(inverse, "MAT4", 5126)
    nodes.append({"name": "body", "mesh": 0, "skin": 0})
    nodes.append({"name": "entity", "children": [0, len(BONES)]})
    doc = {"asset": {"version": "2.0", "generator": "make_entity.py"}, "scene": 0, "scenes": [{"nodes": [len(BONES) + 1]}],
           "nodes": nodes, "meshes": [{"name": "body", "primitives": [{"attributes": attrs, "indices": index}]}],
           "skins": [{"joints": list(range(len(BONES))), "inverseBindMatrices": ibm, "skeleton": 0}],
           "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    j = json.dumps(doc).encode()
    j += b" " * (-len(j) % 4)
    blob += b"\0" * (-len(blob) % 4)
    with open(path, "wb") as out:
        out.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(blob)))
        out.write(struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(blob), 0x004E4942) + blob)


if __name__ == "__main__":
    sculpt()  # before the pool starts, so every worker has the parts
    with get_context("fork").Pool(max(1, os.cpu_count() - 1)) as pool:
        main()
