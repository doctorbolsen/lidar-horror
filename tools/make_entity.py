#!/usr/bin/env python3
"""Sculpts the entity and writes models/entity.glb and models/entity_hulls.json.

The body is a signed distance field: bones, ribs and sinew melted together, then
turned into a mesh and skinned. Run from the project folder; needs numpy.
Y is up, it faces -Z, and 1 unit is 1 metre.

Vertex data for shaders/flesh.gdshader:
  UV = rest position x, y     UV2 = rest position z, 0
  TEXCOORD_2 (CUSTOM0) = which way the skin faced at rest, x and y without their signs
  COLOR = (openness of the surface, rot, bare bone, 1 on the skin and 0 inside the head)

It is a person, or the parts of several: grown in a tank, half as big again, and never
finished. The two halves of its face do not match and meet in a crack that never healed.

The head is made of separate pieces that fit together: the back of the skull, two halves
of the face and two of the jaw. Shut, only the crack shows. Open, it tears from the mouth
up to the brow (bones faceR, faceL, jawR, jawL), and there are teeth where none belong.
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
SEAM = .0009
MAW = (0, -.050, -.014), (.050, .060, .060)  # the hollow behind the face, from H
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


def nail(bone, a, b, r):
    """Left to grow: thick, blunt and split, past the end of the finger."""
    way = (b - a) / np.linalg.norm(b - a)
    back = np.array([0, 0, -1.]) - way * -way[2]
    back /= max(np.linalg.norm(back), 1e-6)
    cone(bone, b - way * .012 + back * r * .55, b + way * .024 + back * r * .15, r, r * .55, .002, 0, 1.)


def sculpt():
    # Trunk: a very big man's, put on all fours. Barrel chest, slack belly, a hump of shoulders
    ball("hips", (0, 1.25, .050), (.205, .130, .140), .05)
    ball("spine", (0, 1.47, .050), (.222, .25, .155), .06)
    ball("chest", (0, 1.85, .050), (.285, .262, .190), .06)
    ball("chest", (0, 1.69, .045), (.262, .17, .186), .07)
    ball("chest", (0, 2.01, .035), (.300, .115, .145), .06)
    ball("spine", (.010, 1.42, -.050), (.185, .150, .130), .05)  # belly, hanging when it crawls
    ball("chest", (0, 2.02, .130), (.190, .100, .085), .06)  # hump
    for s in (1, -1):  # belly cords
        for i in range(3):
            y = 1.62 - .105 * i
            muscle("spine", (s * .038, y, -.030 + .006 * i), (s * .042, y - .11, -.022 + .008 * i), .021, .035)
        muscle("spine", (s * .130, 1.62, .03), (s * .125, 1.33, .02), .040, .07)  # flank
        muscle("spine", (s * .045, 1.72, .150), (s * .048, 1.26, .120), .040, .025)  # beside the backbone
        muscle("chest", (s * .045, 2.04, .115), (s * .045, 1.62, .155), .036, .025)
    for i in range(17):  # vertebrae
        t = i / 16
        y = 1.24 + .92 * t
        z = .168 + .030 * np.sin(t * 2.7) - .185 * max(0, t - .62) / .38 * 1.10
        ball("hips" if t < .15 else "spine" if t < .45 else "chest" if t < .9 else "neck", (0, y, z), (.020, .024, .026), .045)
    for s in (1, -1):
        n = "R" if s > 0 else "L"
        u, f, h = POS["uparm" + n], POS["forearm" + n], POS["hand" + n]
        cone("hips", (s * .05, 1.28, .135), (s * .135, 1.335, .01), .026, .020, .05)  # pelvis crest
        cone("hips", (s * .135, 1.335, .01), (s * .10, 1.24, -.045), .020, .017, .05)
        ball("hips", (s * .118, 1.215, .095), (.085, .120, .085), .06)  # what is left of its buttocks
        for i in range(8):  # ribs, drooping towards the front
            t = i / 7
            y = 2.01 - .41 * t
            w = .220 + .072 * np.sin(min(1, t * 1.25 + .25) * np.pi * .75) - .035 * t
            d = .180 - .012 * t
            pts = []
            stop = 2.55 if i < 6 else 1.9 - .25 * (i - 6)
            for a in np.linspace(.12, stop, 8):
                pts.append((s * w * np.sin(a), y - .085 * a / 2.6 * (1 + t), .055 + d * np.cos(a) * (1 if a < 1.57 else 1.03)))
            curve("chest", pts, .0150, .0125 if i < 6 else .005, .040)
        cone("chest", (s * .02, 2.050, -.112), (s * .14, 2.085, -.110), .019, .021, .016)  # collarbone, let into the shoulder
        cone("scap" + n, (s * .14, 2.085, -.110), u + (s * -.012, .015, 0), .019, .021, .016)
        curve("chest", [(s * .025, 1.76, -.100), (s * .085, 1.68, -.092), (s * .150, 1.585, -.050), (s * .185, 1.535, .01)], .013, .010, .030)  # the edge the ribs end on
        # Chest muscle: thin straps from the breastbone and ribs out to the arm
        for y, r in ((2.00, .050), (1.91, .054), (1.82, .044)):
            muscle("chest", (s * .040, y, -.118), u + (s * -.020, -.050, -.025), r, .022, .5, to="uparm" + n)
        # Shoulder blade, and the straps that work it
        ball("scap" + n, (s * .165, 1.915, .205), (.080, .120, .030), .025, pitch=.12, roll=s * .25)
        cone("scap" + n, (s * .06, 1.985, .232), (s * .320, 2.075, .055), .018, .024, .020)
        muscle("scap" + n, (s * .14, 1.92, .205), u + (0, .005, .035), .046, .022)
        muscle("chest", (s * .040, 2.115, .045), (s * .290, 2.080, .040), .076, .03, .4)  # hunched up beside its neck
        muscle("chest", (s * .110, 1.62, .125), u + (s * -.015, -.080, .030), .050, .030, .55, to="uparm" + n)  # down the side of its back
        cone("chest", (s * .055, 2.05, .02), (s * .028, 2.2, -.12), .031, .021, .03)  # neck cords
        cone("neck", (s * .030, 2.06, -.085), (s * .048, 2.25, -.150), .014, .013, .014)
        # Arms: long, roped, thick at the shoulder and again below the elbow
        d = f - u
        ball("uparm" + n, u + (s * .004, -.004, 0), (.104, .096, .100), .035)
        cone("uparm" + n, u, f, .060, .050, .03)
        for z, y in ((-.034, -.015), (0., .012), (.036, -.010)):  # three heads to the shoulder
            muscle("uparm" + n, u + (s * .008, y, z), u + d * .52 + (s * .012, 0, z * .3), .070, .018, .32)
        muscle("uparm" + n, u + d * .16 + (0, 0, -.022), f + (0, .01, -.022), .068, .018, .55)  # biceps
        muscle("uparm" + n, u + d * .10 + (s * .006, 0, .026), f + (s * .006, .02, .026), .070, .018, .45)  # triceps
        cone("uparm" + n, u + d * .30 + (0, 0, .062), u + d * .88 + (0, 0, .054), .010, .016, .035)  # slack skin
        ball("forearm" + n, f + (0, 0, .018), (.036, .044, .042), .02)
        d = h - f
        cone("forearm" + n, f, h, .043, .036, .025, .15)
        muscle("forearm" + n, f + (s * .018, .055, -.012), f + d * .66 + (s * .010, 0, -.012), .064, .018, .38)
        muscle("forearm" + n, f + (s * -.018, .010, -.012), f + d * .72 + (s * -.008, 0, -.010), .060, .018, .34)
        muscle("forearm" + n, f + (0, .0, .018), f + d * .85 + (0, 0, .016), .044, .016, .30, .15)
        for x, z in ((.012, -.020), (-.014, -.016), (.0, .024)):  # tendons
            cone("forearm" + n, f + d * .55 + (s * x, 0, z * .9), h + (s * x, 0, z), .010, .010, .010, .3)
        # Hands: a labourer's, half as big again, with fingers that did not stop growing
        ball("hand" + n, h, (.040, .036, .046), .018, .2)
        ball("hand" + n, h + (s * .026, -.072, -.012), (.032, .082, .070), .025, .25, roll=s * .30)
        for i in range(4):
            a = POS["finger%d%s" % (i, n)]
            cone("hand" + n, h + (0, 0, -.018 + .012 * i), a, .0225, .0215, .014, .3)
            length = (.235, .285, .290, .225)[i]
            out = np.array([s * (.18 + .06 * i), -1, (-.18, -.05, .06, .20)[i]])
            out /= np.linalg.norm(out)
            bend = np.array([-s * .30, 0, -.12])
            b = a + out * length * .42
            c = b + (out + bend * .45) / np.linalg.norm(out + bend * .45) * length * .30
            e = c + (out + bend) / np.linalg.norm(out + bend) * length * .28
            curve("finger%d%s" % (i, n), [a, b], .0205, .0180, .008, .35)
            curve("finger%d%s" % (i, n), [b, c], .0180, .0158, .007, .45)
            curve("finger%d%s" % (i, n), [c, e], .0158, .0115, .005, .6)
            nail("finger%d%s" % (i, n), c, e, .0098)
            for joint, r in ((a, .0255), (b, .0215), (c, .0180)):
                ball("finger%d%s" % (i, n), joint, r, .008, .45)
        a = POS["thumb" + n]
        cone("hand" + n, h, a, .027, .025, .014, .3)
        muscle("hand" + n, h + (0, -.01, -.02), a + (s * -.012, -.035, -.012), .032, .015, .6, .3)
        b = a + (-s * .052, -.085, -.060)
        c = b + (-s * .012, -.078, -.012)
        cone("thumb" + n, a, b, .0235, .0195, .008, .35)
        cone("thumb" + n, b, c, .0195, .0130, .006, .6)
        nail("thumb" + n, b, c, .0115)
        ball("thumb" + n, b, .0215, .008, .45)
        # Legs: the thigh of something that jumps, wasted to straps over the bone
        t, k, f = POS["thigh" + n], POS["shin" + n], POS["foot" + n]
        d = k - t
        ball("thigh" + n, t + (s * .024, 0, 0), (.098, .100, .100), .04)
        cone("thigh" + n, t, k, .082, .054, .03)
        muscle("thigh" + n, t + (s * .038, .0, -.030), k + (s * .022, .035, -.018), .074, .018, .42)
        muscle("thigh" + n, t + (s * -.016, -.02, -.036), k + (s * -.020, .030, -.018), .070, .018, .50)
        muscle("thigh" + n, t + (s * .028, -.01, .050), k + (s * .020, -.02, .030), .070, .018, .40)
        muscle("thigh" + n, t + (s * -.026, -.03, .042), k + (s * -.022, -.03, .028), .064, .018, .36)
        ball("shin" + n, k + (0, .004, -.018), (.058, .062, .056), .020)
        d = f - k
        cone("shin" + n, k, f, .046, .034, .025, .1)
        muscle("shin" + n, k + (s * .025, .030, .026), k + d * .60 + (s * .010, 0, .030), .060, .018, .42)  # calf, in two halves
        muscle("shin" + n, k + (s * -.026, .030, .026), k + d * .68 + (s * -.008, 0, .030), .062, .018, .42)
        muscle("shin" + n, k + (s * .020, -.02, -.006), k + d * .85 + (s * .012, 0, -.010), .031, .016, .30)
        cone("shin" + n, k + d * .55 + (0, 0, .030), f + (0, -.025, .052), .016, .013, .016, .25)  # heel cord
        cone("shin" + n, k + (0, -.04, -.026), f + (0, .03, -.018), .014, .012, .014)  # shin ridge
        # Feet: long, flat and splayed, one toe short
        ball("foot" + n, f + (0, -.046, .036), (.040, .040, .050), .02, .2)
        cone("foot" + n, f + (0, -.008, -.008), f + (s * .010, -.058, -.150), .042, .034, .025, .25)
        for i in range(4):
            a = f + (s * (-.036 + .028 * i + .008), -.064, -.145 + .008 * i)
            b = a + (s * (-.014 + .012 * i), .010, -.068 + .007 * i)
            cone("foot" + n, f + (s * (-.018 + .014 * i), -.030, -.05), a, .021, .020, .012, .3)
            curve("foot" + n, [a, b], .0200, .0175, .007, .45)
            curve("foot" + n, [b, b + (0, -.020, -.026)], .0165, .0110, .006, .6)
            ball("foot" + n, b, .0185, .008, .45)
    # Neck: short, and as wide as the head. The collar bites into it
    curve("neck", [(0, 2.04, .02), (0, 2.14, -.055), (0, 2.22, -.150), (0, 2.30, -.205)], .108, .078, .04)
    for s in (1, -1):
        muscle("neck", (s * .052, 2.05, -.090), (s * .078, 2.30, -.190), .030, .020, .5)
    # Head: a person's, a third too big and not finished. Bald and high in front, like
    # something not born yet, over the slack face of somebody old
    on("skull")
    ball("head", (0, 2.396, -.252), (.111, .104, .142), .03)
    ball("head", (.014, 2.424, -.300), (.088, .070, .094), .05)  # forehead, fuller on one side
    ball("head", (-.052, 2.410, -.170), (.056, .060, .056), .04)
    ball("head", (0, 2.285, -.305), (.078, .085, .086), .05)  # middle of the face
    ball("head", (0, 2.190, -.335), (.050, .044, .062), .05)  # chin
    ball("head", (0, 2.250, -.348), (.056, .036, .056), .030)  # what the teeth sit in
    ball("head", (.004, 2.166, -.383), (.026, .019, .020), .03)
    for s, n in ((1, "R"), (-1, "L")):
        low = 0 if s > 0 else -.014  # the halves come from different people, and do not meet
        cone("head", (s * .084, 2.275, -.225), (s * .046, 2.172, -.355), .019, .015, .035)  # jawbone
        cone("head", (s * .088, 2.318 + low, -.285), (s * .046, 2.300 + low, -.372), .014, .015, .030)  # cheekbone
        cone("head", (s * .082, 2.362 + low, -.315), (s * .020, 2.368 + low, -.392), .011, .013, .026)  # brow
        cut((s * .041, 2.335 + low, -.404), (.032, .025, .052), .018)  # socket
        ball("head", (s * .041, 2.333 + low, -.352), (.0205, .0175, .0165), .006)  # an eye, under skin that has never opened
        curve("head", [(s * .022, 2.329 + low, -.364), (s * .041, 2.3235 + low, -.3695), (s * .060, 2.328 + low, -.358)], .0030, .0022, .005)  # its lid, grown shut
        if s < 0:  # this one has: a rag of lid, and nothing behind it
            cut((-.044, 2.318, -.352), (.0155, .0085, .040), .004, roll=.28)
        cut((s * .100, 2.255, -.315), (.027, .046, .050), .035)  # hollow cheeks
        cut((s * .106, 2.372, -.300), (.018, .034, .040), .035)  # temples
        # Lips, drawn thin over the teeth, and too long: they run on towards the ear
        curve("head", [(0, 2.2370, -.4010), (s * .030, 2.2355, -.391), (s * .055, 2.231, -.364), (s * .072, 2.234, -.330)], .0052, .0034, .012)
        curve("head", [(0, 2.2095, -.3970), (s * .030, 2.2100, -.387), (s * .054, 2.214, -.361), (s * .071, 2.223, -.330)], .0052, .0034, .012)
        # Ear: the one thing about it that is finished. Large, thin and whole
        e = np.array((s * .101, 2.322 + low, -.232))
        rim = [e + (s * (.012 + .016 * np.sin(u * .5)), .044 * np.cos(u) + .004, .030 * np.sin(u)) for u in np.linspace(-.5, 3.5, 11)]
        curve("head", rim, .0080, .0070, .012)
        curve("head", [e + (s * .010, .022, .002), e + (s * .018, .006, .018), e + (s * .010, -.018, .006)], .0052, .0060, .006)
        ball("head", e + (s * .004, 0, .008), (.011, .042, .027), .012)
        ball("head", e + (s * .009, -.043, -.004), (.008, .013, .010), .010)
    # Nose: broken, and sunk in the middle
    curve("head", [(.000, 2.358, -.386), (.004, 2.325, -.397), (-.003, 2.296, -.416)], .0095, .0125, .016)
    for s in (1, -1):
        ball("head", (s * .0135 - .002, 2.287, -.404), (.0090, .0075, .0110), .016)
        cut((s * .0085 - .002, 2.279, -.414), (.0048, .0060, .0075), .004)
    # Teeth: a person's, but too many of them, and a second set behind that never fell out
    dice = np.random.default_rng(7)
    for s, n in ((1, "R"), (-1, "L")):
        for row, (count, back, size) in enumerate(((9, 0., 1.), (7, .013, .8))):
            for i in range(count):
                u = (i + .5) / count * 1.45
                for up in (1, -1):
                    on(("face" if up > 0 else "jaw") + n)
                    bone = ("face" if up > 0 else "jaw") + n
                    x, z = s * (.050 - back) * np.sin(u), -.345 - (.048 - back) * np.cos(u)
                    long = (.0150 if i < 3 else .0125) * size * dice.uniform(.80, 1.22)
                    wide = (.0054 if i < 2 else .0046 if i < 4 else .0062) * size
                    y = 2.2235 + up * (long * .80 - .0015 + row * .004) + dice.uniform(-.0012, .0012)
                    ball(bone, (x, y, z), (wide, long, .0042 * size), .001, 0., dice.uniform(-.16, .16), dice.uniform(-.20, .20))
                    prims[-1] = prims[-1][:5] + (1.,) + prims[-1][6:]
        # And more where there should be none: cheek, palate, up behind the eyes. No order to it
        on("face" + n)
        c, r = np.array(MAW[0]), np.array(MAW[1])
        for i in range(34):
            a, h = dice.uniform(-2.3, -.45), dice.uniform(.30, .88)
            ring = np.sqrt(1 - h * h) * (.78 if np.sin(a) > -.25 else 1)  # never out through the skin
            root = H + c + (s * h * r[0], ring * r[1] * np.sin(a), -ring * r[2] * np.cos(a))
            way = (H + c - root) * (1.2, 1., .7) + dice.normal(0, .020, 3)
            way /= np.linalg.norm(way)
            l = dice.choice((.010, .014, .018, .030), p=(.35, .35, .2, .1))
            fang("face" + n, root - way * .004, root + way * l, dice.uniform(.0035, .0058), dice.normal(0, .003, 3))
        # Cheek, torn into strings between the halves of the mouth
        on("cheek" + n)
        for i in range(7):
            z = -.262 - .014 * i
            x = np.interp(z, (-.36, -.26), (.058, .077))
            m = mouth_line(np.array([[0, 0, z]]))[0]
            r = dice.uniform(.0016, .0042)
            curve("face" + n, [(s * x, m + .016, z), (s * (x - .004), m, z + .003), (s * x, m - .016, z + .002)], r, r * .7, .006, .1)
    on("tongue")
    ball("jaw", (.002, 2.203, -.300), (.030, .008, .050), .012, 0., .10)  # flat and dark, and slack to one side
    ball("jaw", (-.007, 2.203, -.338), (.022, .006, .020), .016, 0., .05, .2)
    on("core")
    cut(H + MAW[0], MAW[1], .006)
    cut((0, 2.226, -.322), (.050, .034, .068), .006)  # the mouth itself
    cut((0, 2.2245, -.400), (.066, .0085, .050), .004)  # its lips no longer meet
    cut((0, 2.290, -.215), (.034, .050, .070), .012, pitch=.5)  # and down
    # Skin and spit that will not let go of the other half
    on("strand")
    for i in range(8):
        y, z = 2.248 + .100 * dice.uniform() ** 1.3, -.385 + dice.uniform(0, .10)
        up, r = dice.uniform(-.030, .030), dice.choice((.0007, .0010, .0014, .0022))
        curve("head", [(-.032, y, z), (-.010, y + up * .25 - .008, z + .004), (.012, y + up * .7 - .007, z - .002), (.032, y + up, z + .004)], r * 1.5, r, .004, .1)


def seam(p):
    """Where the two halves of its head meet: a crooked line, never quite in the middle."""
    y = p[:, 1]
    return .0045 * np.sin(y * 61) + .0028 * np.sin(y * 143 + 1) + .0012 * np.sin(y * 390 + p[:, 2] * 90)


def mouth_line(p):
    """The height its mouth opens at: level in front, then up to the ear."""
    z = p[:, 2]
    return 2.2235 + .75 * np.maximum(z + .335, 0) + .0012 * np.sin(z * 260)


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
    PIECES["jaw" + n] = ("body", "skull", "jaw" + n)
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
        if of in ("body", "skull") or (of == "core" and piece in ("core", "faceR", "faceL", "jawR", "jawL")):
            out = -smin(-out, ellipsoid(p, a), k)
    side = {"R": 1, "L": -1}.get(piece[-1])
    if piece == "core":
        high = np.maximum(p[:, 1] - 2.128, 0) * 9  # only the head is cut away, not what is below it
        out = np.maximum(out, np.minimum(HINGE - p[:, 2], high))
    elif piece.startswith(("face", "jaw")):
        up = 1 if piece.startswith("face") else -1
        out = np.maximum(out, np.maximum(SEAM - side * (p[:, 0] - seam(p)), p[:, 2] - HINGE - .004))
        out = np.maximum(out, (SEAM - up * (p[:, 1] - mouth_line(p))) * .8)
        out = np.maximum(out, 2.128 - p[:, 1])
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


NECK = np.array([0, 2.15, -.10]), np.array([0, .62, -.78])  # seams hide under the collar and cuffs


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
        ((-.98, -.02, -.38), (1.0, 2.32, .40), .0140, lambda p: ~past_neck(p, .0) & ~past_wrist(p, .0)),
        ((-.17, 1.98, -.50), (.17, 2.56, .10), .0052, lambda p: past_neck(p, .012)),
        ((.56, .44, -.30), (1.09, 1.12, .17), .0066, lambda p: past_wrist(p, .012)),
        ((-1.09, .44, -.30), (-.56, 1.12, .17), .0066, lambda p: past_wrist(p, .012)),
    )]
    for name in PIECES:
        if name not in ("core", "whole"):
            h = .0030 if name[:4] in ("face", "jawR", "jawL") else .0022 if name == "strand" else .003
            parts.append((name, *surface((-.14, 2.10, -.47), (.14, 2.52, -.10), h, whole, name)))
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
    for s, y in ((1, 2.332), (-1, 2.318)):  # and weeping where its eyes are
        socket = np.linalg.norm((v - (s * .041, y, -.362)) / (.030, .024, .030), axis=1)
        rot = np.maximum(rot, np.clip(1.25 - socket, 0, 1) * (.44 if s > 0 else .80))
    lips = np.linalg.norm((v - (0, 2.220, -.390)) / (.075, .030, .05), axis=1)  # stained round the mouth
    rot = np.maximum(rot, np.clip(1.1 - lips, 0, 1) * .75)
    # Whatever lies under the skin of the shut head is raw
    raw = np.zeros(len(v))
    if piece == "strand":
        raw[:] = 1
    elif piece == "tongue":
        raw[:] = .9
    elif piece == "core" or piece.startswith(("face", "jaw")):
        raw = ramp(-sample(v, piece="whole"), .002, .007) * (v[:, 1] > 2.12) * (v[:, 2] < HINGE + .09)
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
        order, w = blend("head", piece, ramp(HINGE - v[:, 2], .0, .045) * (1 - ramp(v[:, 1], 2.325, 2.435)))
    elif piece.startswith("jaw"):
        order, w = blend("jaw", piece, np.ones(len(v)))
    elif piece.startswith("cheek"):
        order, w = blend("jaw" + piece[-1], "face" + piece[-1], ramp(v[:, 1] - mouth_line(v), -.014, .014))
    elif piece == "strand":
        order, w = blend("faceL", "faceR", np.clip(v[:, 0] / .050 + .5, 0, 1))
    else:
        order, w = blend("jaw", "head", ramp(v[:, 2], -.29, -.24))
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

    def add(a, kind, comp, target=None, bounds=False, stride=None):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, **({"target": target} if target else {}),
                      **({"byteStride": stride} if stride else {})})
        accessors.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind, **({"normalized": True} if stride else {}),
                          **({"min": a.min(0).tolist(), "max": a.max(0).tolist()} if bounds else {})})
        blob += a.tobytes()
        return len(accessors) - 1

    f = lambda a: np.ascontiguousarray(a, np.float32)
    faces = np.zeros((len(v), 4), np.uint8)  # two bytes, and two to fill up
    faces[:, :2] = np.abs(normal[:, :2]).clip(0, 1) * 255 + .5
    attrs = {
        "POSITION": add(f(v), "VEC3", 5126, 34962, True), "NORMAL": add(f(normal), "VEC3", 5126, 34962),
        "TEXCOORD_0": add(f(v[:, :2]), "VEC2", 5126, 34962), "TEXCOORD_1": add(f(np.stack([v[:, 2], v[:, 2] * 0], 1)), "VEC2", 5126, 34962),
        "TEXCOORD_2": add(faces, "VEC2", 5121, 34962, stride=4),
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
