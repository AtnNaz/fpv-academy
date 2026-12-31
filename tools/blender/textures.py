"""Tileable surface textures for the detailed maps, computed from noise.
   Blender -b --factory-startup --python tools/blender/textures.py -- <project folder> [name ...]
Writes <name>_c (colour), <name>_n (normal, OpenGL) and <name>_r (occlusion, roughness,
metal) to assets/textures/worn/. Nothing here comes from photographs.
"""
import os
import sys

import bpy
import numpy as np

N = 1024
OUT = ""
V, U = np.meshgrid((np.arange(N) + .5) / N, (np.arange(N) + .5) / N, indexing="ij")
_k = np.fft.fftfreq(N) * N
KV, KU = np.meshgrid(_k, _k, indexing="ij")


def fbm(seed, slope=1.0, low=1, high=512, stretch=(1, 1)):
    """Noise with period 1, 0..1. stretch > 1 along an axis makes streaks along it."""
    r = np.random.default_rng(seed)
    f = np.hypot(KU * stretch[0], KV * stretch[1])
    a = np.where((f >= low) & (f <= high), 1 / np.maximum(f, 1e-6) ** (slope + .5), 0)
    a[0, 0] = 0
    z = np.real(np.fft.ifft2(a * np.exp(2j * np.pi * r.random((N, N)))))
    z = z / z.std()
    return np.clip(.5 + z * .19, 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def cells(seed, count, warp=0.0):
    """Distances to the two nearest of about count points, and the number of the nearest."""
    r = np.random.default_rng(seed)
    G = max(int(round(count ** .5)), 2)
    jx, jy = r.random((G, G)), r.random((G, G))
    u, v = U, V
    if warp:
        u = u + (fbm(seed + 1, 1, 2, 60) - .5) * warp
        v = v + (fbm(seed + 2, 1, 2, 60) - .5) * warp
    u, v = u * G, v * G
    cu, cv = np.floor(u).astype(int), np.floor(v).astype(int)
    d1 = np.full((N, N), 9.0); d2 = d1.copy(); i1 = np.zeros((N, N), int)
    for oy in (-2, -1, 0, 1, 2):
        for ox in (-2, -1, 0, 1, 2):
            gx, gy = cu + ox, cv + oy
            n = (gy % G) * G + gx % G
            d = np.hypot(u - gx - jx.ravel()[n], v - gy - jy.ravel()[n]) / G
            near = d < d1
            d2 = np.where(near, d1, np.minimum(d2, d)); i1 = np.where(near, n, i1); d1 = np.where(near, d, d1)
    return d1, d2, i1


def cracks(seed, count, width, warp=.10):
    d1, d2, i = cells(seed, count, warp)
    keep = step(.42, .62, fbm(seed + 9, 1.2, 1, 6))      # not everywhere
    return (1 - step(0, width, d2 - d1)) * keep


def mix(a, b, t):
    t = np.asarray(t)[..., None] if np.ndim(t) == 2 else t
    return np.asarray(a) * (1 - t) + np.asarray(b) * t


def rgb(h):
    c = np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])
    return c


def flat(h):
    return np.ones((N, N, 3)) * rgb(h)


def blur(x, r):
    f = np.exp(-(KU ** 2 + KV ** 2) * (r / N) ** 2 * 20)
    return np.real(np.fft.ifft2(np.fft.fft2(x) * f))


def save(name, color, height, rough, metal=0.0, size=4.0, strength=1.0, ao=None):
    """height in metres, size = metres the texture covers."""
    px = size / N
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / (2 * px) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / (2 * px) * strength
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)       # rows run down the picture
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    if ao is None:
        ao = np.clip(1 - (blur(height, 14) - height) * 60, .35, 1)
    r = np.stack([ao, np.clip(np.broadcast_to(rough, (N, N)), .04, 1), np.clip(np.broadcast_to(metal, (N, N)), 0, 1)], -1)
    for suffix, a in (("c", np.clip(color, 0, 1)), ("n", n * .5 + .5), ("r", r)):
        im = bpy.data.images.new(name + suffix, N, N, alpha=False)
        px4 = np.ones((N, N, 4), np.float32); px4[..., :3] = a[::-1]
        im.colorspace_settings.name = "sRGB" if suffix == "c" else "Non-Color"
        im.pixels.foreach_set(px4.ravel())
        im.filepath_raw = os.path.join(OUT, "%s_%s.webp" % (name, suffix)); im.file_format = "WEBP"
        im.save(quality=88)
        bpy.data.images.remove(im)
    print("texture", name)


def concrete_old():
    big, mid, fine = fbm(1, 1.4, 1, 24), fbm(2, 1, 4, 200), fbm(3, .5, 40)
    c = mix(flat("8d877b"), flat("a8a294"), big) * (.86 + .28 * mid[..., None]) * (.94 + .12 * fine[..., None])
    # Formwork sheets, 2 x 1 m, each a little different.
    su, sv = U * 2, V * 4
    tone = np.random.default_rng(4).random((4, 2))[(sv.astype(int)) % 4, (su.astype(int)) % 2]
    c *= (.93 + .12 * tone)[..., None]
    seam = np.maximum(1 - step(0, .006, np.abs(su - np.round(su))), 1 - step(0, .012, np.abs(sv - np.round(sv))))
    hole = np.zeros((N, N))
    for hu in (.25, .75):
        d = np.hypot(((su % 1) - hu) / 2, ((sv % 1) - .5) / 4) * 4
        hole = np.maximum(hole, 1 - step(.018, .026, d))
    streak = step(.52, .80, fbm(5, 1.0, 6, 300, (1, 14))) * step(.35, .7, fbm(6, 1.2, 1, 8))
    c = mix(c, flat("3d3a33"), streak * .62)
    white = step(.62, .85, fbm(7, 1.0, 8, 300, (1, 10))) * step(.5, .8, fbm(8, 1.2, 1, 8))
    c = mix(c, flat("cfcabd"), white * .3)
    rust = step(.70, .86, fbm(10, 1.0, 10, 300, (1, 9))) * step(.55, .8, fbm(11, 1.2, 1, 8))
    c = mix(c, flat("7a4a2a"), rust * .7)
    moss = step(.60, .80, fbm(12, 1.0, 1, 200))
    c = mix(c, flat("53583a"), moss * .45)
    pit = step(.74, .80, fbm(13, .7, 30, 200))
    chip = step(.72, .745, fbm(14, 1.1, 2, 300))        # broken surface with aggregate
    c = mix(c, mix(flat("6f685c"), flat("9a917f"), fbm(15, .3, 60)), chip)
    k = cracks(16, 14, .006)
    c *= (1 - .55 * np.maximum(k, pit * .5) - .35 * np.maximum(seam, hole))[..., None]
    h = mid * .004 + fine * .0014 - pit * .003 - seam * .004 - hole * .012 - k * .006 - chip * (.010 + .006 * fbm(15, .3, 60))
    save("concrete_old", c, h, .84 + .12 * fine - .1 * streak)


def concrete_floor():
    big, mid, fine = fbm(21, 1.3, 1, 30), fbm(22, 1, 4, 200), fbm(23, .45, 60)
    c = mix(flat("7b756a"), flat("9c9486"), big) * (.82 + .32 * mid[..., None]) * (.9 + .2 * fine[..., None])
    dust = step(.45, .7, fbm(24, 1.2, 1, 60)); c = mix(c, flat("a59a84"), dust * .5)
    damp = step(.66, .74, fbm(25, 1.4, 1, 40)); c = mix(c, c * .66, damp)
    d1, d2, i = cells(26, 900, .02)
    r = np.random.default_rng(27).random(4000)
    stone = (1 - step(.0015, .0042, d1 / (.2 + r[i]))) * (r[i] > .72)
    c = mix(c, mix(flat("8a8173"), flat("b9b09d"), r[i]), stone * .85)
    k = cracks(28, 12, .005)
    seam = np.maximum(1 - step(0, .003, np.abs(U - .5)), 1 - step(0, .003, np.abs(V - .5)))
    c *= (1 - .6 * k - .45 * seam)[..., None]
    h = mid * .003 + fine * .001 + stone * .010 - k * .006 - seam * .005
    save("concrete_floor", c, h, np.where(damp > .5, .32, .9) + 0 * h)


def _bricks(seed, across, rows):
    v = V * rows; row = v.astype(int)
    u = U * across + (row % 2) * .5; col = np.floor(u).astype(int) % across
    r = np.random.default_rng(seed).random((rows, across, 3))[row, col]
    wob = (fbm(seed + 1, .8, 20, 200) - .5)
    a = np.minimum((u % 1), 1 - (u % 1)) / across; b = np.minimum((v % 1), 1 - (v % 1)) / rows
    edge = np.minimum(a, b) + wob * .004
    return step(.0022, .0048, edge), r


def brick_old():
    body, r = _bricks(31, 8, 24)
    mid, fine = fbm(33, 1, 4, 200), fbm(34, .5, 50)
    c = mix(flat("70412f"), flat("94604a"), r[..., 0]) * (.72 + .5 * r[..., 1:2])
    c = mix(c, flat("5a3a30"), (r[..., 2] > .86) * .6)
    c *= (.84 + .32 * mid[..., None]) * (.9 + .2 * fine[..., None])
    c = mix(mix(flat("8d8678"), flat("6a6458"), mid), c, body)
    soot = step(.5, .78, fbm(35, 1.1, 2, 200, (1, 5))); c = mix(c, c * .45, soot * .75)
    lime = step(.66, .84, fbm(36, 1.1, 2, 200)); c = mix(c, flat("b8ae9c"), lime * .42)
    gone = ((r[..., 2] < .045) * 1.0) * body
    c = mix(c, c * .45, gone)
    h = body * .008 + mid * .003 + fine * .0015 - gone * .02 + r[..., 1] * .002 * body
    save("brick_old", c, h, .93, size=2.0)


def plaster_peel():
    big, mid, fine = fbm(41, 1.4, 1, 24), fbm(42, 1, 4, 200), fbm(43, .5, 50)
    paint = mix(flat("a9adab"), flat("c4c2b6"), big) * (.90 + .18 * mid[..., None])
    low = mix(flat("8f8a7c"), flat("a49d8c"), fbm(44, .6, 20)) * (.85 + .3 * fine[..., None])
    body, r = _bricks(45, 16, 48)
    br = mix(flat("8a4c3a"), flat("a5634b"), r[..., 0]) * (.75 + .4 * r[..., 1:2]); br = mix(flat("8a8274"), br, body)
    f = fbm(46, 1.15, 1, 220)
    bare = step(.535, .548, f); brick = step(.635, .650, f)
    c = mix(mix(paint, low, bare), br, brick)
    rim = step(.500, .535, f) * (1 - bare)               # paint lifting off next to the holes
    c = mix(c, flat("d3d0c4"), rim * .35)
    streak = step(.50, .80, fbm(47, 1.0, 5, 300, (1, 12))); c = mix(c, flat("4b463c"), streak * .55)
    green = step(.62, .82, fbm(48, 1.1, 1, 100)); c = mix(c, flat("5c6145"), green * .38)
    k = cracks(49, 16, .004); c *= (1 - .5 * k)[..., None]
    h = fine * .0008 + mid * .0015 - bare * .006 - brick * .012 + brick * body * .006 + rim * .003 - k * .004
    save("plaster_peel", c, h, .88)


def corrugated():
    a = U * 20 * 2 * np.pi
    wave = np.sin(a)
    big, mid, fine = fbm(51, 1.3, 1, 30), fbm(52, 1, 4, 220), fbm(53, .5, 60)
    zinc = mix(flat("83888a"), flat("a7abab"), mid) * (.86 + .25 * big[..., None])
    run = fbm(54, 1.0, 3, 300, (1, 9))
    rusty = step(.47, .66, .55 * run + .45 * big + (wave < -.3) * .03)
    rc = mix(flat("4f3324"), flat("845338"), fbm(55, .8, 6)) * (.75 + .5 * fine[..., None])
    c = mix(zinc, rc, rusty)
    lap = V * 2 % 1
    c *= (1 - .45 * (1 - step(0, .03, lap)))[..., None]
    screw = np.hypot(((U * 10) % 1 - .25) / 10, np.minimum(np.abs(lap - .06), 9) / 2) * 2
    sc = 1 - step(.006, .010, screw); c = mix(c, flat("4a4038"), sc * .8)
    c *= (.84 + .16 * (wave * .5 + .5))[..., None]
    h = wave * .009 + mid * .001 + rusty * fine * .002 + sc * .003 + np.where(lap < .5, 0, 0)
    save("corrugated", c, h, .46 + .42 * rusty + .06 * fine, .75 * (1 - rusty), size=2.0, ao=.8 + .2 * (wave * .5 + .5))


def rust():
    a, b, d = fbm(61, 1.1, 1, 200), fbm(62, .7, 10), fbm(63, .4, 60)
    c = mix(flat("46302a") * .9, flat("7a4d36"), a); c = mix(c, flat("a86a38"), step(.6, .85, b) * .6)
    c = mix(c, flat("2f2622"), step(.62, .8, fbm(64, 1.0, 3, 300, (1, 8))) * .6) * (.8 + .4 * d[..., None])
    save("rust", c, a * .003 + b * .002 + d * .0008, .82 + .14 * b, .25, size=2.0)


def paint_chipped():
    """Near-white paint, tinted in the game."""
    a, d = fbm(71, 1.1, 1, 260), fbm(72, .5, 50)
    paint = flat("dcdad2") * (.84 + .2 * fbm(73, 1.2, 1, 40)[..., None])
    grime = step(.5, .8, fbm(74, 1.0, 5, 300, (1, 10))); paint = mix(paint, flat("8a8375"), grime * .6)
    chip = step(.60, .615, a)
    rc = mix(flat("5a3722"), flat("8c5330"), fbm(75, .7, 10)) * (.8 + .4 * d[..., None])
    c = mix(paint, rc, chip)
    edge = step(.575, .60, a) * (1 - chip); c = mix(c, flat("9b7a58"), edge * .5)
    save("paint_chipped", c, -chip * .0016 + d * .0004 + edge * .0006, .52 + .36 * chip + .1 * grime, .2 * chip, size=2.0)


def _stones(seed, count, big):
    """Angular pebbles: cells cut back to different sizes, with flat, tilted tops."""
    d1, d2, i = cells(seed, count, .010)
    r = np.random.default_rng(seed + 5).random((count * 2 + 99, 3))
    s = big * (.35 + .75 * r[i, 0] ** 2)
    body = np.minimum((d2 - d1) * 1.6, (s - d1) * 1.3) / s
    body = body + (fbm(seed + 3, .8, 20, 200) - .5) * .22
    return np.clip(body * 2.2, 0, 1) * (body > .06), r[i, 1], s * .6


def _litter(c, h, seed, count, length, tones):
    """Fallen leaves and needles."""
    r = np.random.default_rng(seed)
    for _ in range(count):
        x, y, t = r.random(3); t *= np.pi; L = length * (.6 + .8 * r.random()); W = L * (.22 + .22 * r.random())
        R = int(L * N) + 2; cx, cy = int(x * N), int(y * N)
        yy, xx = np.mgrid[-R:R + 1, -R:R + 1] / N
        p = xx * np.cos(t) + yy * np.sin(t); q = -xx * np.sin(t) + yy * np.cos(t)
        a = np.abs(q) < W / 2 * np.clip(1 - (p / (L / 2)) ** 2, 0, 1)
        iy, ix = (np.arange(-R, R + 1) + cy) % N, (np.arange(-R, R + 1) + cx) % N
        g = np.ix_(iy, ix); tone = rgb(tones[r.integers(len(tones))]) * (.7 + .5 * r.random())
        vein = 1 - .3 * (np.abs(q) < .0007)
        c[g] = np.where(a[..., None], tone * vein[..., None], c[g]); h[g] = np.where(a, h[g] + .004, h[g])


def ground_moss():
    big, mid, fine = fbm(81, 1.3, 1, 30), fbm(82, .9, 4, 260), fbm(83, .4, 60)
    c = mix(flat("4a3f30"), flat("6f604a"), mid) * (.75 + .5 * fine[..., None]); h = mid * .02 + fine * .004
    for seed, count, s in ((84, 2600, .008), (85, 400, .018)):
        d, t, _ = _stones(seed, count, s); m = d > .05
        c = np.where((m & (t > .55))[..., None], mix(flat("6b655a"), flat("9a9284"), t) * (.55 + .5 * d[..., None]), c); h = np.where(m & (t > .55), h + d * s * 1.6, h)
    moss = step(.46, .60, .6 * big + .4 * mid)
    mc = mix(flat("3b4426"), flat("666b3b"), fine) * (.7 + .6 * fbm(86, .3, 90)[..., None])
    c = mix(c, mc, moss * .92); h += moss * (.012 + .010 * fine)
    _litter(c, h, 87, 520, .022, ["7a5a2e", "8f6d34", "5c4326", "9c8447"])
    save("ground_moss", c, h, .95, strength=.8)


def ground_dirt():
    big, mid, fine = fbm(91, 1.3, 1, 30), fbm(92, .9, 4, 260), fbm(93, .4, 60)
    c = mix(flat("5b4e3d"), flat("8a7a62"), mid) * (.78 + .44 * fine[..., None]); h = mid * .016 + fine * .004
    for seed, count, s in ((94, 3600, .0065), (95, 700, .013), (96, 90, .030)):
        d, t, _ = _stones(seed, count, s); m = (d > .05) & (t > .42)
        c = np.where(m[..., None], mix(flat("716a5e"), flat("a79e8d"), t) * (.5 + .55 * d[..., None]), c); h = np.where(m, h + d * s * 1.7, h)
    damp = step(.60, .74, big); c = mix(c, c * .6, damp)
    _litter(c, h, 97, 160, .020, ["7a5a2e", "6b5530"])
    save("ground_dirt", c, h, .94 - .3 * damp, strength=.8)


def asphalt_old():
    big, mid = fbm(101, 1.3, 1, 30), fbm(102, 1, 4, 200)
    d, t, _ = _stones(103, 5200, .0072)
    c = mix(flat("35342f"), flat("4c4a45"), big) * (.85 + .3 * mid[..., None]); c = mix(c, mix(flat("56534c"), flat("8b867b"), t), (d > .3) * .34 * (t > .35))
    k = np.maximum(cracks(104, 22, .007, .12), cracks(105, 90, .005, .06) * step(.55, .7, big))
    c = mix(c, flat("1d1b17"), k * .9)
    weed = blur(k, 9) * 3 * step(.5, .7, fbm(106, 1, 3, 100)); c = mix(c, flat("4d5528"), np.clip(weed, 0, 1) * .75)
    dust = step(.55, .8, fbm(107, 1.2, 1, 80)); c = mix(c, flat("6f6654"), dust * .45)
    save("asphalt_old", c, d * .003 - k * .012 + mid * .004, .9 - .1 * big)


def wood_old():
    n = 10; u = U * n; b = u.astype(int); r = np.random.default_rng(111).random((n, 3))[b % n]
    grain = fbm(112, .9, 8, 500, (1, 26)); knot = fbm(113, 1.0, 3, 60, (1, 3))
    c = mix(flat("4f4335"), flat("8d7a60"), grain) * (.7 + .5 * r[..., :1]); c = mix(c, flat("77766c"), .35 + .3 * r[..., 1])
    c = mix(c, flat("33291f"), step(.66, .8, knot) * .6)
    gap = 1 - step(.02, .05, np.minimum(u % 1, 1 - u % 1)); c *= (1 - .8 * gap)[..., None]
    save("wood_old", c, grain * .004 - gap * .012 + r[..., 2] * .004, .9, size=2.0)


def main():
    global OUT
    args = sys.argv[sys.argv.index("--") + 1:]
    OUT = os.path.join(args[0], "assets/textures/worn"); os.makedirs(OUT, exist_ok=True)
    everything = [concrete_old, concrete_floor, brick_old, plaster_peel, corrugated, rust, paint_chipped, ground_moss, ground_dirt, asphalt_old, wood_old]
    for f in everything:
        if len(args) < 2 or f.__name__ in args[1:]:
            f()


if __name__ == "__main__":
    main()
