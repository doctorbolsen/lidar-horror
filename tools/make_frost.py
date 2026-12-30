"""Grows the frost used after the coolant bay bursts: textures/frost*.png. Needs numpy, scipy and pillow."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter

N, BIG = 512, 1024
rng = np.random.default_rng(4)
page = Image.new("L", (BIG, BIG), 0)
pen = ImageDraw.Draw(page)


def line(a, b, w, ink):
    for dx in (-BIG, 0, BIG):  # over the edge and in again on the other side, so it tiles
        for dy in (-BIG, 0, BIG):
            pen.line((a[0] + dx, a[1] + dy, b[0] + dx, b[1] + dy), fill=int(ink), width=max(1, int(w)))


def fern(p, way, long, w, ink, deep):
    """A blade of ice, with smaller ones growing off it at sixty degrees."""
    steps = max(2, int(long / 14))
    for i in range(steps):
        way += rng.normal(0, .035)
        q = p + long / steps * np.array((np.cos(way), np.sin(way)))
        line(p, q, w * (1 - i / steps) + 1, ink)
        if deep and i:
            for s in (-1, 1):
                fern(q, way + s * np.pi / 3, long * .42 * (1 - i / steps) * rng.uniform(.6, 1.2), w * .6, ink * .85, deep - 1)
        p = q


for i in range(26):
    at = rng.uniform(0, BIG, 2)
    first = rng.uniform(0, np.pi)
    for j in range(rng.integers(2, 5)):
        fern(at, first + j * np.pi / 3 * rng.integers(1, 3), rng.uniform(140, 330), 5, rng.uniform(150, 255), 2)
blades = np.asarray(page.resize((N, N), Image.LANCZOS), float) / 255


def cloud(size):
    x = gaussian_filter(rng.normal(0, 1, (N, N)), size, mode="wrap")
    return (x - x.min()) / (x.max() - x.min())


crust = .55 * cloud(40) + .3 * cloud(12) + .15 * cloud(3)
grain = cloud(.7)
height = np.clip(.75 * blades + .5 * gaussian_filter(blades, 6, mode="wrap") + .55 * crust + .18 * grain, 0, 1.6) / 1.6
alpha = np.clip((crust - .36) * 2.4 + .85 * blades + .8 * gaussian_filter(blades, 5, mode="wrap"), 0, 1)
shade = np.clip(.62 + .38 * blades + .14 * (grain - .5), 0, 1)
rgb = np.stack([shade * .86, shade * .95, shade], -1)
yy, xx = np.mgrid[0:N, 0:N] / (N - 1) * 2 - 1
far = np.maximum(np.abs(xx), np.abs(yy)) * .6 + np.hypot(xx, yy) * .4
fade = np.clip((.95 - far + .5 * (crust - .5)) / .45, 0, 1)


def out(name, *planes):
    Image.fromarray((np.dstack(planes) * 255).round().astype(np.uint8)).save(Path(__file__).resolve().parent.parent / "textures" / name, optimize=True)


out("frost.png", rgb, alpha)
out("frost_edge.png", rgb, alpha * fade)
gy, gx = np.gradient(gaussian_filter(height, .8, mode="wrap"))
n = np.dstack([-gx * 14, gy * 14, np.ones((N, N))])
out("frost_normal.png", n / np.linalg.norm(n, axis=2, keepdims=True) * .5 + .5)
out("frost_orm.png", np.ones((N, N)), .75 - .45 * blades, np.zeros((N, N)))
