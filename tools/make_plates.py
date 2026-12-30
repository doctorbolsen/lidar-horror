#!/usr/bin/env python3
"""Makes the worn steel the menus are cut from, into ui/. Needs numpy and Pillow.

What makes it look like metal rather than card: it is brushed one way, every scratch has
a lit side and a dark side, bare metal is much brighter than what covers it, and light
lies across the brushing in bands (sheen.png, drawn over a plate by scripts/style.gd)."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "ui")
R = np.random.default_rng(1967)
COOL = np.array([0.975, 1.0, 1.015])  # steel is a little blue
RUST = np.array([0.36, 0.165, 0.070])


def field(h, w, wide, tall):
    """Tileable noise around 0 with a spread of 1; blobs about wide x tall pixels."""
    fy, fx = np.meshgrid(np.fft.fftfreq(h), np.fft.fftfreq(w), indexing="ij")
    f = np.fft.fft2(R.normal(size=(h, w)))
    n = np.fft.ifft2(f * np.exp(-2 * np.pi ** 2 * ((fx * wide) ** 2 + (fy * tall) ** 2))).real
    return (n - n.mean()) / n.std()


def even(n):
    """The same noise, spread evenly from 0 to 1."""
    return np.argsort(np.argsort(n.ravel())).reshape(n.shape) / (n.size - 1)


def noise(h, w, size):
    return even(field(h, w, size, size))


def ramp(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def brushed(h, w):
    """The marks of a wire wheel going from side to side."""
    return 0.55 * field(h, w, 140, 0.55) + 0.45 * field(h, w, 38, 0.45) + 0.35 * field(h, w, 220, 2.2)


def scratches(h, w, n, longest, lean=0.5, about=0.0):
    """Gouges, slightly bent, that wrap round the edges. 0 to 1."""
    big = Image.new("L", (w * 3, h * 3))
    d = ImageDraw.Draw(big)
    for _ in range(n):
        x, y = R.uniform(0, w), R.uniform(0, h)
        a = R.normal(about, lean)
        s = longest * R.uniform(0.05, 1.0) ** 2
        bend = R.normal(0, 0.12)
        v = R.uniform(70, 255)
        wide = 1 if R.random() < 0.8 else 2
        steps = 8
        for i in range(steps): # fainter towards both ends
            fill = int(v * np.sin(np.pi * (i + 0.7) / (steps + 0.4)))
            p = []
            for k in (i / steps, (i + 1) / steps):
                p.append((x + np.cos(a) * s * k - np.sin(a) * s * bend * k * k, y + np.sin(a) * s * k + np.cos(a) * s * bend * k * k))
            for ox in range(3):
                for oy in range(3):
                    d.line([p[0][0] + ox * w, p[0][1] + oy * h, p[1][0] + ox * w, p[1][1] + oy * h], fill=fill, width=wide)
    return np.asarray(big.crop((w, h, w * 2, h * 2)).filter(ImageFilter.GaussianBlur(0.45)), float) / 255


def cut(col, mark, lit, dark):
    """A groove: its lower side catches the light, its upper side is in shadow."""
    under = np.roll(mark, 2, 0)
    return col + mark[..., None] * lit - np.clip(under - mark, 0, 1)[..., None] * dark


def save(name, rgb, a=None):
    parts = np.dstack([rgb] + ([a] if a is not None else []))
    Image.fromarray((np.clip(parts, 0, 1) * 255).round().astype(np.uint8)).save(os.path.join(OUT, name), optimize=True)


def smear(n):
    """Oil, wiped along by a sleeve."""
    return ramp(even(field(n, n, 170, 20) + 0.45 * field(n, n, 90, 2.0)), 0.68, 1.02)


def bare():
    """Bare brushed steel, for the plates with writing on."""
    n = 1024
    v = 0.60 + 0.070 * brushed(n, n) + 0.022 * field(n, n, 170, 60)
    v -= 0.15 * smear(n)
    col = v[..., None] * COOL
    col = cut(col, scratches(n, n, 230, 340, 0.10), 0.13, 0.14)
    col = cut(col, scratches(n, n, 120, 260, 0.9, 0.4), 0.30, 0.34)
    save("paint.png", col)


def sheet():
    """The big sheets: dark blued steel, worn through to bright metal along its scratches."""
    n = 1024
    v = 0.47 + 0.062 * brushed(n, n) + 0.022 * field(n, n, 170, 70)
    v -= 0.13 * smear(n)
    col = v[..., None] * (COOL ** 1.5)
    # Flecks where the coat has gone, only ever along something that scraped it
    scrape = scratches(n, n, 60, 420, 0.35, 0.25)
    near = np.asarray(Image.fromarray((scrape * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3)), float) / 255
    chip = ramp(near * 1.5 + 0.10 * field(n, n, 2.2, 1.5), 0.42, 0.50)
    bright = (0.82 + 0.10 * brushed(n, n))[..., None] * COOL
    col = col * (1 - chip[..., None]) + bright * chip[..., None]
    col -= np.clip(np.roll(chip, 2, 0) - chip, 0, 1)[..., None] * 0.24
    col = cut(col, scratches(n, n, 200, 320, 0.12), 0.12, 0.13)
    col = cut(col, scrape, 0.38, 0.28)
    col = cut(col, scratches(n, n, 45, 260, 1.4), 0.24, 0.24)
    save("steel.png", col)


def edge(name, size, reach, amount):
    """The rim of a sheet: bright where it has been knocked, brown where water sat. Clear in the middle."""
    y, x = np.mgrid[0:size, 0:size]
    dx, dy = np.minimum(x, size - 1 - x).astype(float), np.minimum(y, size - 1 - y).astype(float)
    d = np.minimum(dx, dy)
    corner = np.exp(-np.hypot(dx, dy) / (reach * 1.1))
    fine, mid, long = noise(size, size, 1.6), noise(size, size, reach * 0.22), noise(size, size, reach * 0.9)
    grime = 0.62 * np.exp(-d / (reach * 0.42)) * ramp(reach - d, 0, reach * 0.5)
    # Rust creeps in from the seam, and further at the corners, where the bolts are
    creep = np.exp(-d / (reach * 0.16)) * 0.62 * amount + corner * 0.70 + mid * 0.30 + fine * 0.16 + long * 0.24
    rust = ramp(creep, 0.90, 1.12) * (d < reach)
    shade = (0.55 + 0.75 * fine)[..., None] * RUST
    # Knocked back to bare metal, along the very edge
    knock = ramp(np.exp(-d / 2.6) * 0.9 + long * 0.50 + mid * 0.22 + fine * 0.24, 1.34, 1.52)
    a = np.maximum(grime, rust * 0.86)
    rgb = shade * (rust * 0.86 / np.maximum(a, 1e-4))[..., None] + 0.012
    rgb = rgb * (1 - knock[..., None]) + (0.62 + 0.3 * fine)[..., None] * COOL * knock[..., None]
    save(name, rgb, np.maximum(a, knock * 0.75))


def sheen():
    """Light lying across the brushing: white where it is caught, black between. Tiles both ways."""
    h, w = 512, 1024
    x = np.arange(w)[None, :] / w
    row = lambda tall: field(h, 1, 1, tall)
    shift = 0.010 * row(0.5) + 0.012 * row(3)
    v = np.zeros((h, w))
    for at, wide, much in [(0.18, 0.055, 0.86), (0.285, 0.034, 0.30), (0.62, 0.075, 0.62), (0.79, 0.036, 0.26), (0.42, 0.085, -0.50), (0.94, 0.070, -0.45)]:
        off = (x - at - shift + 0.5) % 1.0 - 0.5
        spread = wide * (1 + 0.16 * row(0.6))
        v += much * np.exp(-(off / spread) ** 2) * (1 + 0.20 * row(0.5))
    v *= 1 + 0.16 * field(h, w, 60, 0.5)
    save("sheen.png", np.repeat((v > 0).astype(float)[..., None], 3, 2), np.abs(v))


def wear():
    """Laid over letters: the places where the paint has come off."""
    n = 512
    a = ramp(noise(n, n, 15) * 0.60 + noise(n, n, 2.0) * 0.40, 0.785, 0.83)
    a = np.maximum(a, scratches(n, n, 95, 210, 0.5, 0.35) * 0.95)
    v = 0.55 + 0.10 * brushed(n, n)
    save("wear.png", np.repeat(v[..., None], 3, 2), a)


def bolt():
    n = 128
    m = n * 4
    y, x = (np.mgrid[0:m, 0:m] + 0.5) / m * 2 - 1
    # The outer half is the stain it has left on the sheet, and the run below
    r = np.hypot(x, y) * 1.0
    k = 1.75 # the bolt itself is this much smaller than the picture
    bx, by = x * k, y * k
    br = np.hypot(bx, by)
    hexa = np.max([np.abs(bx * np.cos(t) + by * np.sin(t)) for t in np.radians([12, 72, 132])], 0)
    lit = -bx * 0.55 - by * 0.83
    grain = noise(m, m, 9)
    washer = 0.40 + 0.34 * lit * ramp(br, 0.72, 0.96) - 0.20 * ramp(br, 0.80, 0.70)
    turned = np.abs(np.sin(np.arctan2(by, bx) + 0.6)) ** 6 # lathe marks catch the light in a bow tie
    head = 0.42 + 0.34 * turned * ramp(hexa, 0.05, 0.3) + 0.62 * lit * ramp(hexa, 0.44, 0.58)
    v = np.where(hexa < 0.60, head, washer)
    v = np.where((hexa > 0.60) & (hexa < 0.69), 0.05, v)
    glint = np.exp(-(((bx + 0.20) / 0.13) ** 2 + ((by + 0.27) / 0.08) ** 2))
    rgb = (v * (0.9 + 0.2 * grain) + 0.75 * glint)[..., None] * COOL
    old = ramp(noise(m, m, 30) + ramp(br, 0.3, 1.0) * 0.25, 0.75, 1.0)[..., None]
    rgb = rgb * (1 - old * 0.8) + RUST * (0.6 + grain[..., None]) * old * 0.8
    on = ramp(1.0 - br, 0.0, 0.03)
    shadow = np.exp(-(np.hypot(bx, by - 0.12) / 1.08) ** 8) * 0.75
    stain = np.exp(-(r / 0.62) ** 2) * (0.35 + 0.65 * noise(m, m, 40)) * ramp(1.0 - r, 0.0, 0.35)
    a = np.maximum(on, np.maximum(shadow, stain * 0.75))
    under = RUST * 0.8 * (stain * 0.75 / np.maximum(np.maximum(shadow, stain * 0.75), 1e-4))[..., None] * (1 - shadow[..., None])
    rgb = rgb * on[..., None] + under * (1 - on[..., None])
    im = Image.fromarray((np.clip(np.dstack([rgb, a]), 0, 1) * 255).astype(np.uint8))
    im.resize((n, n), Image.LANCZOS).save(os.path.join(OUT, "bolt.png"), optimize=True)


os.makedirs(OUT, exist_ok=True)
bare()
sheet()
edge("edge_small.png", 256, 20, 0.62)
edge("edge_big.png", 512, 60, 0.70)
sheen()
wear()
bolt()
