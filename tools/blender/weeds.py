"""Plants that take over ruins: one picture with four kinds, drawn leaf by leaf.
   Blender -b --factory-startup --python tools/blender/weeds.py -- <project folder>
Upper left dry grass, upper right broad weeds, lower left ivy, lower right bush twigs.
"""
import os
import sys

import bpy
import numpy as np

N = 768                      # one quarter, drawn large and halved at the end
rng = np.random.default_rng(4)


def canvas(tone):
    c = np.ones((N, N, 4), np.float32); c[..., :3] = tone; c[..., 3] = 0
    return c


def leaf(c, x, y, a, L, W, tone, lobes=0, light=1.0):
    """Leaf from its stem at (x, y), pointing along a (0 = up). Units: share of the picture."""
    R = int(L * N * 1.15) + 3; cx, cy = x * N, y * N
    x0, y0 = max(int(cx) - R, 0), max(int(cy) - R, 0); x1, y1 = min(int(cx) + R, N), min(int(cy) + R, N)
    if x1 <= x0 or y1 <= y0: return
    yy, xx = np.mgrid[y0:y1, x0:x1]; dx, dy = (xx + .5 - cx) / N, (cy - yy - .5) / N
    p = (dx * np.sin(a) + dy * np.cos(a)) / L; q = (dx * np.cos(a) - dy * np.sin(a)) / W
    w = np.where((p > 0) & (p < 1), np.sin(np.pi * np.clip(p, 0, 1) ** .62) * (1 - .25 * p), 0)
    if lobes:
        w = w * (.72 + .42 * np.abs(np.cos(p * np.pi * lobes)))
    m = np.abs(q) < w * .5
    vein = np.minimum(np.abs(q) * 7, np.abs(((p * 7 - np.abs(q) * 3) % 1) - .5) * 3 + .35)
    s = (.72 + .28 * np.clip(vein, 0, 1)) * (.86 + .30 * p) * np.where(q > 0, 1.08, .9) * light
    for k in range(3):
        c[y0:y1, x0:x1, k] = np.where(m, np.clip(tone[k] * s, 0, 1), c[y0:y1, x0:x1, k])
    c[y0:y1, x0:x1, 3] = np.where(m, 1, c[y0:y1, x0:x1, 3])


def blade(c, x, y, tx, ty, bend, w, tone, seed=0, head=False):
    """Stalk from (x, y) to (tx, ty) with a curve."""
    n = 90
    for i in range(n):
        t = i / (n - 1); px = x + (tx - x) * t + bend * np.sin(t * np.pi / 2) * t; py = y + (ty - y) * t
        r = max(w * (1 - t * .85) * N, .7); x0, x1 = int(px * N - r - 1), int(px * N + r + 2); y0, y1 = int(py * N - 6), int(py * N + 7)
        x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, N), min(y1, N)
        if x1 <= x0 or y1 <= y0: continue
        xx = np.arange(x0, x1) + .5; m = np.abs(xx - px * N) < r
        s = (.55 + .6 * t) * np.where(xx > px * N, 1.1, .88)
        for k in range(3): c[y0:y1, x0:x1, k] = np.where(m, np.clip(tone[k] * s, 0, 1), c[y0:y1, x0:x1, k])
        c[y0:y1, x0:x1, 3] = np.where(m, 1, c[y0:y1, x0:x1, 3])
    if head:
        for i in range(16):
            t = i / 16; leaf(c, tx + bend * (1 - t * .1), ty + t * .11, rng.uniform(-.7, .7), .035, .010, tone * 1.15)


def rgb(h): return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def grass():
    c = canvas(rgb("6f6a3c")); tones = [rgb(h) for h in ("8a8148", "6c7238", "a3935a", "566130", "b0a06a")]
    for i in range(120):
        x = .5 + rng.normal(0, .13); h = rng.uniform(.35, .92) * (1 - abs(x - .5) * .9)
        blade(c, x, .995, x + (x - .5) * rng.uniform(.4, 1.5), 1 - h, rng.normal(0, .09), rng.uniform(.004, .0085), tones[rng.integers(5)] * rng.uniform(.75, 1.1), head=i > 96)
    return c


def weed():
    c = canvas(rgb("4a5a2a")); tones = [rgb(h) for h in ("4f6a2c", "667c36", "3f5626", "7c8740")]
    for s in range(9):
        x = .5 + (s - 4) * .035; tx = .5 + (s - 4) * .105 + rng.normal(0, .02); h = rng.uniform(.5, .93) * (1 - abs(s - 4) * .07)
        blade(c, x, .995, tx, 1 - h, 0, .006, rgb("5b5a30"))
        for i in range(11):
            t = .2 + .8 * i / 11; px, py = x + (tx - x) * t, .995 - h * t; L = .17 * (1.15 - t) + .05
            for side in (-1, 1): leaf(c, px, py, side * rng.uniform(.7, 1.35) + (tx - x), L * rng.uniform(.8, 1.15), L * .42, tones[rng.integers(4)] * rng.uniform(.8, 1.15), 2)
        leaf(c, tx, 1 - h, 0, .1, .035, tones[1])
    return c


def ivy():
    c = canvas(rgb("33451f")); tones = [rgb(h) for h in ("2f4a1e", "41602a", "567034", "2a3f1c", "6f7038", "7a4f2c")]
    pts = []
    for s in range(17):
        x, y = rng.uniform(.08, .92), rng.uniform(.74, .95); dx = rng.normal(0, .004)
        for i in range(int(rng.uniform(26, 56))):
            pts.append((x, y)); dx = dx * .9 + rng.normal(0, .005); x += dx; y -= .0185
    for i in range(0, len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        if abs(a[1] - b[1]) < .03: blade(c, a[0], a[1], b[0], b[1], 0, .0026, rgb("4a3a26"))
    order = rng.permutation(len(pts) * 3)
    for k in order:
        x, y = pts[k // 3]; d = .35 + .65 * k / len(order) * 0 + rng.uniform(0, .6); L = rng.uniform(.035, .062)
        t = tones[rng.integers(6) if rng.random() < .25 else rng.integers(4)]
        leaf(c, x + rng.normal(0, .028), y + rng.normal(0, .02), rng.uniform(2.0, 4.3), L, L * .92, t * (.7 + .5 * d), 3)
    return c


def bush():
    c = canvas(rgb("4c5a2c")); tones = [rgb(h) for h in ("4a5f2b", "60733a", "3b4f22", "77803f", "86703a")]
    def twig(x, y, a, L, depth):
        tx, ty = x + np.sin(a) * L, y - np.cos(a) * L; blade(c, x, y, tx, ty, 0, .0035 + .0018 * depth, rgb("55452f"))
        if depth:
            for i in range(5): t = .25 + .75 * i / 4; twig(x + (tx - x) * t, y + (ty - y) * t, a + rng.uniform(.35, .95) * (-1) ** i, L * .52, depth - 1)
        for i in range(9):
            t = rng.random(); q = rng.uniform(.035, .06)
            leaf(c, x + (tx - x) * t, y + (ty - y) * t, a + rng.uniform(-1.3, 1.3), q, q * .55, tones[rng.integers(5) if rng.random() < .3 else rng.integers(4)] * rng.uniform(.75, 1.2))
    for a in (-.75, -.3, .1, .5, .9): twig(.5, .99, a, .52, 2)
    return c


def half(c):
    a = c[..., 3:]; s = lambda x: (x[0::2, 0::2] + x[1::2, 0::2] + x[0::2, 1::2] + x[1::2, 1::2])
    al = s(a); col = s(c[..., :3] * a) / np.maximum(al, 1e-4); empty = c[::2, ::2, :3]
    return np.concatenate([np.where(al > .01, col, empty), al / 4], -1)


root = sys.argv[sys.argv.index("--") + 1]
q = [half(f()) for f in (grass, weed, ivy, bush)]
# Leaves must not touch the neighbouring picture.
for a in q: a[:2, :, 3] = 0; a[:, :3, 3] = 0; a[:, -3:, 3] = 0
im = np.concatenate([np.concatenate(q[:2], 1), np.concatenate(q[2:], 1)], 0).astype(np.float32); s = im.shape[0]
out = bpy.data.images.new("w", s, s, alpha=True); out.alpha_mode = "STRAIGHT"; out.pixels.foreach_set(im[::-1].ravel()); out.filepath_raw = os.path.join(root, "assets/textures/worn/weeds.png"); out.file_format = "PNG"; out.save(); print("weeds", s)
