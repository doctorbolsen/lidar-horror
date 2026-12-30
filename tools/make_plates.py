#!/usr/bin/env python3
"""Makes the worn steel the menus are cut from, into ui/. Needs numpy and Pillow."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "ui")
R = np.random.default_rng(1967)


def noise(h, w, size, stretch=1.0):
    """Tileable noise from 0 to 1, with blobs about `size` pixels across."""
    fy, fx = np.meshgrid(np.fft.fftfreq(h), np.fft.fftfreq(w), indexing="ij")
    f = np.fft.fft2(R.normal(size=(h, w)))
    n = np.fft.ifft2(f * np.exp(-((fx * stretch) ** 2 + (fy / stretch) ** 2) * (size * 2.2) ** 2)).real
    ranks = np.argsort(np.argsort(n.ravel())).reshape(h, w)
    return ranks / (h * w - 1)


def ramp(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def scratches(h, w, n, longest, lean=0.5):
    """Straight gouges that wrap round the edges, 0 to 1."""
    big = Image.new("L", (w * 3, h * 3))
    d = ImageDraw.Draw(big)
    for _ in range(n):
        x, y = R.uniform(0, w), R.uniform(0, h)
        a = R.normal(0.35, lean)
        s = longest * R.uniform(0.05, 1.0) ** 2
        v = int(R.uniform(60, 255))
        for ox in range(3):
            for oy in range(3):
                d.line([x + ox * w, y + oy * h, x + ox * w + np.cos(a) * s, y + oy * h + np.sin(a) * s], fill=v, width=1 if R.random() < 0.85 else 2)
    return np.asarray(big.crop((w, h, w * 2, h * 2)).filter(ImageFilter.GaussianBlur(0.5)), float) / 255


def save(name, rgb, a=None):
    parts = np.dstack([rgb] + ([a] if a is not None else []))
    Image.fromarray((np.clip(parts, 0, 1) * 255).round().astype(np.uint8)).save(os.path.join(OUT, name), optimize=True)


def steel():
    n = 1024
    big, mid, fine = noise(n, n, 150), noise(n, n, 26), noise(n, n, 2.2)
    brushed = noise(n, n, 5, 6.0)
    drip = noise(n, n, 22, 0.28)
    v = 0.60 + (big - 0.5) * 0.17 + (mid - 0.5) * 0.09 + (fine - 0.5) * 0.09 + (brushed - 0.5) * 0.06
    v -= ramp(drip, 0.80, 0.98) * 0.13
    col = v[..., None] * np.array([1.0, 1.0, 0.965])
    a, b = scratches(n, n, 170, 420), scratches(n, n, 110, 260, 1.4)
    # The same paint while it still holds, for small plates with writing on
    save("paint.png", col + a[..., None] * 0.15 - b[..., None] * 0.13)
    # Paint gone in patches, down to rust and bare metal
    chip = ramp(mid * 0.55 + fine * 0.17 + big * 0.30, 0.80, 0.815)
    bare = np.where((fine > 0.55)[..., None], [0.30, 0.215, 0.16], [0.36, 0.35, 0.33])
    lip = np.clip(np.roll(chip, 2, 0) - chip, 0, 1)
    col = col * (1 - chip[..., None]) + bare * (0.75 + 0.5 * brushed[..., None]) * chip[..., None]
    col += lip[..., None] * 0.13
    col += a[..., None] * 0.17
    col -= b[..., None] * 0.20
    save("steel.png", col)


def edge(name, size, reach, amount):
    """What happens along the rim of a plate: dirt, chips and rust. Clear in the middle."""
    y, x = np.mgrid[0:size, 0:size]
    d = np.minimum(np.minimum(x, size - 1 - x), np.minimum(y, size - 1 - y)).astype(float)
    mid, fine = noise(size, size, reach * 0.35), noise(size, size, 1.8)
    near = np.exp(-d / (reach * 0.33))
    chip = ramp(near * amount + mid * 0.62 + fine * 0.22, 1.02, 1.08) * (d < reach)
    dirt = near * 0.62 * (0.6 + 0.5 * mid) * ramp(reach - d, 0, reach * 0.4)
    rust = np.where((mid + fine * 0.5 > 0.95)[..., None], [0.27, 0.125, 0.055], [0.135, 0.095, 0.07])
    a = np.maximum(chip * 0.92, dirt)
    save(name, rust * (chip / np.maximum(a, 1e-4))[..., None] + 0.02, a)


def wear():
    """Laid over letters: the places where the paint has come off."""
    n = 512
    mid, fine = noise(n, n, 15), noise(n, n, 2.0)
    a = ramp(mid * 0.60 + fine * 0.40, 0.735, 0.79)
    a = np.maximum(a, scratches(n, n, 95, 210) * 0.95)
    v = 0.50 + (fine - 0.5) * 0.25
    save("wear.png", np.repeat(v[..., None], 3, 2), a)


def bolt():
    n = 96
    y, x = (np.mgrid[0:n * 4, 0:n * 4] + 0.5) / (n * 4) * 2 - 1
    r = np.hypot(x, y)
    hexa = np.max([np.abs(x * np.cos(t) + y * np.sin(t)) for t in np.radians([12, 72, 132])], 0)
    ring, head = r < 0.93, hexa < 0.60
    lit = (-x * 0.5 - y * 0.85)
    v = np.where(head, 0.44 + 0.16 * lit * ramp(hexa, 0.40, 0.60) + 0.03, 0.27 + 0.10 * lit * ramp(r, 0.7, 0.93))
    v = np.where((hexa > 0.60) & (hexa < 0.68), 0.08, v)
    v += (noise(n * 4, n * 4, 12) - 0.5) * 0.14
    rgb = v[..., None] * np.array([1.0, 0.95, 0.88])
    rusty = ramp(noise(n * 4, n * 4, 40), 0.5, 0.8)[..., None]
    rgb = rgb * (1 - rusty * 0.7) + rgb * np.array([1.15, 0.62, 0.36]) * rusty * 0.7
    im = Image.fromarray((np.clip(np.dstack([rgb, ring.astype(float)]), 0, 1) * 255).astype(np.uint8))
    im.resize((n, n), Image.LANCZOS).save(os.path.join(OUT, "bolt.png"), optimize=True)


os.makedirs(OUT, exist_ok=True)
steel()
edge("edge_small.png", 256, 26, 0.78)
edge("edge_big.png", 512, 80, 0.72)
wear()
bolt()
