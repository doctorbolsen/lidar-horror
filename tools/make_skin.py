#!/usr/bin/env python3
"""Draws the entity's skin for shaders/flesh.gdshader: textures/skin_scars.png and textures/skin_grain.png.

skin_scars lies over the whole head like a map of the world with the face in the middle,
and holds what has happened to it: red is height (0.5 level, 1 is SPAN metres up), green
old scars, blue open wounds (from 0.45) with the sore skin round them (below), and alpha
where it is greasy. The scars are drawn on the sculpted head itself and then flattened,
so they are as wide and as far apart as they should be all over it.

skin_grain repeats: red is the height of pores and creases, green how dull the skin is,
blue the dirt in it.

Run from the project folder, after tools/make_entity.py if the head has changed. Needs
numpy, scipy and pillow.
"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates, zoom
from scipy.spatial import cKDTree
sys.dont_write_bytecode = True
import make_entity as entity

OUT = Path(__file__).resolve().parent.parent / "textures"
SPAN = .006  # metres from the lowest to the highest the map can hold
N = 1024
# The same as in the shader: the middle of the head, and the way its face looks
MID = np.array([0, 2.33, -.26])
WAY = np.array([0, -.35, -.9367])
UP = np.array([0, .9367, -.35])
rng = np.random.default_rng(21)


# --- The head, as seen from its middle ---

def spread(d):
    """Directions from the middle to places on the map, 0 to 1."""
    flat = np.stack([d[..., 0], d @ UP], -1) / np.sqrt(2 * (1 + np.clip(d @ WAY, -.9999, 1)))[..., None]
    return flat / 2 + .5


def direction(uv):
    """And back. Outside the map it stays at the rim."""
    q = uv * 2 - 1
    long = np.linalg.norm(q, axis=-1, keepdims=True)
    q = q * np.minimum(1, .995 / np.maximum(long, 1e-9))
    r = (q ** 2).sum(-1, keepdims=True)
    flat = q * 2 * np.sqrt(1 - r)
    return flat[..., :1] * np.array([1, 0, 0]) + flat[..., 1:] * UP + (1 - 2 * r) * WAY


def measure(n=192, steps=64, far=.23):
    """How far it is from the middle out to the skin, every way."""
    yx = (np.stack(np.meshgrid(np.arange(n), np.arange(n), indexing="ij"), -1) + .5) / n
    d = direction(yx[..., ::-1]).reshape(-1, 3)
    r = np.linspace(.05, far, steps)
    inside = np.stack([entity.field(MID + d * x, piece="whole") < 0 for x in r], 1)
    last = np.where(inside.any(1), steps - 1 - inside[:, ::-1].argmax(1), 0)
    lo, hi = r[last], r[np.minimum(last + 1, steps - 1)]
    for _ in range(9):
        mid = (lo + hi) / 2
        within = entity.field(MID + d * mid[:, None], piece="whole") < 0
        lo, hi = np.where(within, mid, lo), np.where(within, hi, mid)
    return lo.reshape(n, n)


entity.sculpt()
reach = measure()
grid = (np.stack(np.meshgrid(np.arange(N), np.arange(N), indexing="ij"), -1) + .5) / N


def out_to(d):
    """The place on the skin in a direction."""
    at = spread(d)[..., ::-1] * len(reach) - .5
    r = map_coordinates(reach, [at[..., 0], at[..., 1]], order=1, mode="nearest")
    return MID + d * r[..., None]


skin = out_to(direction(grid[..., ::-1]))
places = skin.reshape(-1, 3)
off_map = np.linalg.norm(grid * 2 - 1, axis=-1) > .97


def cloud(size, n=N):
    x = gaussian_filter(rng.normal(0, 1, (n, n)), size, mode="wrap")
    return (x - x.mean()) / x.std()


ragged = [cloud(s) for s in (1.2, 3, 8, 24)]
sunk = reach - gaussian_filter(reach, 11)  # claws pass over the hollows
sunk = zoom(sunk, N / len(sunk), order=1).ravel()

height = np.zeros(N * N)
old = np.zeros(N * N)
raw = np.zeros(N * N)
halo = np.zeros(N * N)
graze = np.zeros(N * N)


def walk(points, wobble=.0006):
    """A path over the skin through roughly these points, a hand's unsteadiness included."""
    p = np.array(points, float)
    t = np.linspace(0, len(p) - 1, 240)
    path = np.stack([np.interp(t, range(len(p)), p[:, i]) for i in range(3)], -1)
    path = gaussian_filter(path, (14, 0), mode="nearest")
    shake = gaussian_filter(rng.normal(0, 1, path.shape), (20, 0))
    path += shake / max(shake.std(), 1e-9) * wobble
    d = path - MID
    return out_to(d / np.linalg.norm(d, axis=1, keepdims=True))


def stroke(points, wide, deep, kind, wobble=.0006, skips=.25):
    """One scratch. `wide` is from its middle to its edge at the most, and `deep` is in
    metres. It bites, drags, skips and runs out. Kinds: "old" healed pale and raised with a
    pucker down the middle, "raw" open, "fine" only broke the surface."""
    path = walk(points, wobble)
    lo, hi = path.min(0) - .012, path.max(0) + .012
    near = np.flatnonzero(((places > lo) & (places < hi)).all(1) & ~off_map.ravel())
    if not len(near):
        return
    d, i = cKDTree(path).query(places[near], distance_upper_bound=.012)
    hit = np.isfinite(d)
    near, d, i = near[hit], d[hit], i[hit]
    t = i / (len(path) - 1)
    press = gaussian_filter(rng.normal(0, 1, len(path)), 12)
    press = 1 + .35 * press / max(press.std(), 1e-9) - skips * np.maximum(0, gaussian_filter(rng.normal(0, 1, len(path)), 5) * 4 - .5)
    bite = rng.uniform(.03, .12)
    press *= np.clip(np.arange(len(path)) / len(path) / bite, 0, 1) ** .6 * np.clip((1 - np.arange(len(path)) / len(path)) / rng.uniform(.25, .6), 0, 1) ** .8
    push = np.clip(press[i], .30 if kind == "old" else 0, 1.5) * np.clip(1 + sunk[near] * 75, .15, 1.2)
    w = np.maximum(wide * (.35 + .65 * push), 1e-5)
    rough = ragged[0].ravel()[near] * .10 + ragged[1].ravel()[near] * .16
    x = d / w * (1 + (rough if kind != "old" else rough * .7)) + (rough * .25 if kind == "raw" else 0)
    there = np.clip(push * 2.2, 0, 1)
    if kind == "old":
        ridge = np.exp(-(x / .75) ** 2)
        pucker = np.exp(-(x / .28) ** 2) * (.7 + .5 * np.sin(t * wide * 9e4 + ragged[2].ravel()[near] * 2))
        height[near] += deep * push * (ridge - .75 * pucker - .30 * np.exp(-((x - 1.25) / .3) ** 2))
        # Pale in the middle, and going over into the skin in tatters
        old[near] = np.maximum(old[near], there * np.clip(1.5 - x, 0, 1) * np.clip(.80 + .16 * ragged[1].ravel()[near] + .12 * ragged[2].ravel()[near] - .35 * pucker, 0, 1))
    elif kind == "raw":
        groove = np.clip(1 - np.abs(x), 0, 1) ** .8
        lip = np.exp(-((x - 1.25) / .32) ** 2)
        height[near] += deep * push * (.38 * lip * (1 + .5 * ragged[1].ravel()[near]) - groove * (1 - .18 * ragged[0].ravel()[near]))
        raw[near] = np.maximum(raw[near], there * np.clip(1.25 - x, 0, 1) ** .6)
        halo[near] = np.maximum(halo[near], there * np.exp(-(d / (wide * 2.6 + .0012)) ** 2))
    else:
        edge = np.clip(1 - x, 0, 1)
        height[near] += deep * push * (.3 * np.exp(-((x - 1.3) / .4) ** 2) - edge)
        mark = there * np.minimum(1, edge * 2)
        if rng.uniform() < .5:  # dry and white, or scabbed over
            old[near] = np.maximum(old[near], mark * rng.uniform(.4, .8))
        else:
            graze[near] = np.maximum(graze[near], mark * rng.uniform(.5, 1))


def rake(a, b, claws, gap, wide, deep, kind, bend=0., uneven=.3, middle=None):
    """Claws of one hand pulled from a to b. They never press alike, nor start and stop together."""
    a, b = np.array(a, float), np.array(b, float)
    c = np.array(middle, float) if middle else (a + b) / 2
    along = (b - a) / np.linalg.norm(b - a)
    away = (a + b) / 2 - MID
    side = np.cross(along, away / np.linalg.norm(away))
    side /= np.linalg.norm(side)
    at = 0.
    for i in range(claws):
        spot = at + rng.normal(0, gap * .12)
        at += gap * rng.uniform(1 - uneven, 1 + uneven)
        start, stop = rng.uniform(-.06, .16), rng.uniform(.70, 1.08)
        fan = rng.uniform(.75, 1.05)
        power = (1., .85, .62, .8, .5)[i % 5] * rng.uniform(.75, 1.15)
        pts = [a + (c - a) * 2 * start + side * spot, c + side * (spot * (1 + fan) / 2 + bend), a + (b - a) * stop + side * spot * fan]
        stroke(pts, wide * (.55 + .45 * power), deep * power, kind, .0005 + .0007 * rng.uniform())
        if rng.uniform() < .45:  # the nail is split, and leaves a second line by the first
            j = side * wide * rng.uniform(1.7, 2.6) * rng.choice((-1, 1))
            k = rng.uniform(.1, .4)
            stroke([pts[0] * (1 - k) + pts[1] * k + j, pts[1] + j * .9, pts[1] * .5 + pts[2] * .5 + j * 1.1], wide * .32, deep * .3, "fine" if kind == "raw" else kind)


def scrape(at, along, wide, long, count, kinds=("fine",), deep=.00045):
    """Where it has thrown itself against something: many short scratches, all one way, thickest in the middle."""
    at, along = np.array(at, float), np.array(along, float)
    along /= np.linalg.norm(along)
    away = at - MID
    side = np.cross(along, away / np.linalg.norm(away))
    for _ in range(count):
        o = side * rng.normal(0, wide * .5) + along * rng.normal(0, long * .35)
        l = long * rng.gamma(2.2, .16)
        turn = along + side * rng.normal(0, .10)
        kind = kinds[rng.integers(len(kinds))]
        stroke([at + o - turn * l / 2, at + o + side * rng.normal(0, .001), at + o + turn * l / 2], rng.uniform(.0006, .0013) * (1.5 if kind == "raw" else 1), deep * rng.uniform(.6, 1.6), kind, .0003, .6)


def history():
    """What has happened to it. x above 0 is the side with the sealed eye."""
    # Long ago it raked its own face, down through the eye that is not there any more
    rake((-.004, 2.512, -.350), (-.068, 2.240, -.350), 4, .0190, .0021, .00095, "old", bend=.013, uneven=.45, middle=(-.046, 2.372, -.385))
    # Lately the other side: cheekbone to mouth, and it is still open
    rake((.078, 2.338, -.340), (.014, 2.246, -.395), 4, .0160, .0023, .0021, "raw", bend=-.005, uneven=.4)
    rake((.066, 2.474, -.340), (.024, 2.386, -.400), 3, .0140, .0018, .0017, "raw", bend=.003)
    # and once or twice across the other cheek, not so deep
    rake((-.020, 2.300, -.400), (-.078, 2.262, -.345), 2, .0160, .0017, .0015, "raw", bend=.004, uneven=.5)
    # One blow from the edge of something, down over the eye that never opened
    stroke([(.030, 2.432, -.395), (.046, 2.372, -.390), (.062, 2.318, -.370)], .0027, .0013, "old", .0008)
    # Chin and jaw
    stroke([(-.040, 2.196, -.380), (-.012, 2.180, -.398), (.006, 2.160, -.396)], .0019, .0009, "old")
    stroke([(.014, 2.206, -.395), (.032, 2.186, -.380), (.046, 2.160, -.355)], .0018, .0015, "raw")
    rake((-.084, 2.262, -.290), (-.030, 2.176, -.375), 3, .0125, .0018, .0008, "old", bend=.003)
    rake((.086, 2.262, -.250), (.060, 2.200, -.340), 2, .0150, .0015, .0008, "old")
    # Scraped along walls and machinery: forehead, temples, cheekbones, jaw
    scrape((.040, 2.455, -.375), (1, .28, .1), .030, .050, 42, ("fine", "fine", "fine", "old"))
    scrape((.072, 2.452, -.330), (.5, .9, .2), .016, .026, 14, ("raw", "fine"), .0006)
    scrape((-.090, 2.315, -.320), (.25, .3, 1), .016, .040, 30)
    scrape((-.066, 2.470, -.330), (.3, .55, -.8), .026, .045, 30, ("fine", "fine", "old"))
    scrape((.030, 2.168, -.375), (1, .15, .3), .014, .032, 22)
    scrape((-.030, 2.215, -.385), (.9, -.5, 0), .012, .022, 12)
    scrape((.085, 2.300, -.330), (.1, -.5, .9), .012, .032, 18)
    # The top and the back of its head, from whatever it could not get out through
    rake((-.045, 2.512, -.300), (-.082, 2.452, -.190), 4, .0180, .0020, .0010, "old", bend=.006)
    rake((.050, 2.512, -.250), (.095, 2.440, -.200), 3, .0160, .0017, .0009, "old")
    rake((.010, 2.525, -.330), (.052, 2.520, -.215), 3, .0140, .0014, .0013, "raw", bend=.004)
    rake((-.104, 2.392, -.290), (-.098, 2.345, -.300), 2, .0110, .0014, .0012, "raw")
    scrape((.000, 2.522, -.240), (.4, 0, 1), .045, .060, 50, ("fine", "fine", "old"))
    scrape((.090, 2.420, -.180), (.1, .8, .5), .035, .050, 26)
    scrape((-.090, 2.420, -.180), (.1, .5, .8), .035, .050, 26)
    # Down the neck, where the collar chafed
    rake((-.030, 2.150, -.300), (-.040, 2.090, -.180), 2, .0160, .0015, .0009, "old")
    rake((.022, 2.152, -.290), (.046, 2.085, -.190), 3, .0120, .0012, .0012, "raw")
    # And all the small ones nobody could account for, more in some places than in others
    for heart, count, spread_ in (((.03, 2.43, -.39), 9, .030), ((-.07, 2.34, -.36), 8, .022), ((.05, 2.26, -.37), 9, .022),
                                  ((-.03, 2.47, -.36), 8, .030), ((0, 2.19, -.39), 7, .022), ((.0, 2.36, -.38), 14, .075)):
        for _ in range(count):
            at = np.array(heart) + rng.normal(0, spread_, 3)
            way = rng.normal(0, 1, 3)
            way /= np.linalg.norm(way)
            l = rng.gamma(2, .006)
            kind = ("fine", "raw", "fine")[rng.integers(3)]
            stroke([at - way * l, at + rng.normal(0, l * .2, 3), at + way * l], rng.uniform(.0006, .0013), rng.uniform(.0003, .0007), kind, .0005)


history()
height, old, raw, halo, graze = (x.reshape(N, N) for x in (height, old, raw, halo, graze))
halo = gaussian_filter(halo, 3)
fresh = np.maximum(np.clip(raw, 0, 1) * .55 + .45 * (raw > .04), np.maximum(np.clip(halo, 0, 1), graze) * .42)

# Grease: brow, nose and round the mouth, the hollows beside the nose, and what weeps from the wounds
greasy = np.zeros((N, N))
for c, r, much in (((.0, 2.385, -.400), (.075, .030, .045), .85), ((.0, 2.305, -.405), (.026, .050, .030), 1.), ((.0, 2.225, -.385), (.075, .034, .050), 1.),
                   ((.0, 2.175, -.385), (.034, .022, .030), .7), ((.0, 2.460, -.360), (.060, .040, .050), .45)):
    greasy = np.maximum(greasy, much * np.exp(-((skin - c) ** 2 / np.array(r) ** 2).sum(-1)))
greasy = np.clip(greasy * (1 + .22 * ragged[3] + .18 * ragged[2]) + .10 * ragged[2] * np.minimum(1, greasy * 3), 0, 1)
greasy = np.clip(np.maximum(greasy, gaussian_filter(fresh, 5) * 1.3) - .5 * np.clip(old, 0, 1), 0, 1)

fade = np.clip((1 - np.linalg.norm(grid * 2 - 1, axis=-1)) / .08, 0, 1)
planes = [np.clip(.5 + height / SPAN * fade, 0, 1), np.clip(old, 0, 1) * fade, np.clip(fresh, 0, 1) * fade, greasy * fade]
picture = Image.fromarray((np.dstack(planes) * 255).round().astype(np.uint8)[::-1])
picture.save(OUT / "skin_scars.png", optimize=True)

# --- Grain ---
M = 512


def noise(lo, hi=None):
    x = gaussian_filter(rng.normal(0, 1, (M, M)), lo, mode="wrap")
    if hi:
        x -= gaussian_filter(x, hi, mode="wrap")
    return x / x.std()


def scattered(count, gap):
    """Points all over, none too close to another, over the edge as well."""
    p = np.empty((0, 2))
    for q in rng.uniform(0, M, (count * 12, 2)):
        if len(p) == 0 or np.linalg.norm((p - q + M / 2) % M - M / 2, axis=1).min() > gap * rng.uniform(.6, 1.5):
            p = np.vstack([p, q])
            if len(p) == count:
                break
    return p


yx = np.stack(np.meshgrid(np.arange(M), np.arange(M), indexing="ij"), -1).astype(float)
bent = (yx + np.stack([noise(5), noise(5)], -1) * 2.2) % M
# Creases run from pore to pore and leave little plates between them
d, i = cKDTree(scattered(2600, 7), boxsize=M).query(bent, 2)
crease = np.exp(-((d[..., 1] - d[..., 0]) / 1.5) ** 2)
plate = np.random.default_rng(3).uniform(-1, 1, 2600)[i[..., 0] % 2600]
holes = scattered(900, 11)
size = rng.uniform(1.1, 2.6, len(holes)) * np.where(rng.uniform(size=len(holes)) < .12, 1.5, 1)
d, i = cKDTree(holes, boxsize=M).query((yx + np.stack([noise(3), noise(3)], -1) * .8) % M)
pore = np.exp(-(d / size[i % len(size)]) ** 2)
grit = noise(.6)
lumps = noise(2.2, 12)
tone = .50 + .10 * lumps + .055 * grit + .05 * plate - .16 * crease - .34 * pore
dull = .5 + .13 * noise(1.6, 9) + .09 * noise(.7) + .10 * plate + .16 * crease - .10 * pore
dirt = np.clip(.75 * pore + .42 * crease * (noise(9) > -.3) + .9 * (noise(1.1) > 2.35) + .05 * grit, 0, 1)
dirt = gaussian_filter(dirt, .5, mode="wrap")
Image.fromarray((np.clip(np.dstack([tone - tone.mean() + .5, dull - dull.mean() + .5, dirt]), 0, 1) * 255).round().astype(np.uint8)).save(OUT / "skin_grain.png", optimize=True)
