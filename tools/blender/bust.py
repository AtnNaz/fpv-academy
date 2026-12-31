"""Sculpts the portrait bust in front of the school: volumes are blended and carved
as a distance field, then turned into a mesh. Units: the head is .28 high, the
origin lies between the ears, +Y is forward.
   Blender -b --factory-startup --python tools/blender/bust.py -- <picture folder>   (preview only)
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))


def smin(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def step(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Field:
    def __init__(self, x, y, z):
        self.x, self.y, self.z = x, y, z
        self.ax = np.abs(x)                       # left and right are alike

    def ell(self, c, r, pitch=0.0, mirror=True):
        x = (self.ax if mirror else self.x) - c[0]
        y, z = self.y - c[1], self.z - c[2]
        if pitch:
            cs, sn = math.cos(pitch), math.sin(pitch)
            y, z = y * cs + z * sn, -y * sn + z * cs
        k0 = np.sqrt((x / r[0]) ** 2 + (y / r[1]) ** 2 + (z / r[2]) ** 2)
        k1 = np.sqrt((x / r[0] ** 2) ** 2 + (y / r[1] ** 2) ** 2 + (z / r[2] ** 2) ** 2)
        return k0 * (k0 - 1) / np.maximum(k1, 1e-6)

    def cap(self, a, b, r0, r1=None):
        r1 = r0 if r1 is None else r1
        d = [b[i] - a[i] for i in range(3)]
        px, py, pz = self.ax - a[0], self.y - a[1], self.z - a[2]
        t = np.clip((px * d[0] + py * d[1] + pz * d[2]) / max(sum(q * q for q in d), 1e-9), 0, 1)
        return np.sqrt((px - d[0] * t) ** 2 + (py - d[1] * t) ** 2 + (pz - d[2] * t) ** 2) - (r0 + (r1 - r0) * t)

    def path(self, pts, r):
        out = None
        for i in range(len(pts) - 1):
            a, b = (r[i], r[i + 1]) if isinstance(r, (list, tuple)) else (r, r)
            c = self.cap(pts[i], pts[i + 1], a, b)
            out = c if out is None else np.minimum(out, c)
        return out


def head(f):
    x, ax, y, z = f.x, f.ax, f.y, f.z
    skull = f.ell((0, -.020, .046), (.079, .098, .090))
    skull = smin(skull, f.ell((0, .020, .062), (.068, .066, .067)), .034)            # high, broad forehead
    d = smin(skull, f.ell((0, .024, -.018), (.063, .062, .080)), .032)               # face
    d = smin(d, f.ell((0, .054, -.030), (.040, .036, .042)), .026)                   # upper jaw
    d = smin(d, f.ell((0, .024, -.070), (.050, .056, .040)), .026)                   # lower jaw
    d = smin(d, f.ell((0, .048, -.090), (.032, .034, .026)), .022)
    d = smin(d, f.ell((.047, .002, -.056), (.015, .027, .026)), .024)                # corners of the jaw
    d = smin(d, f.ell((0, .070, -.104), (.0185, .0145, .0130)), .018)                # chin
    d = smin(d, f.ell((.044, .050, -.018), (.022, .024, .0145)), .026)               # cheekbones
    d = smax(d, -f.ell((.066, .072, -.052), (.010, .012, .022)), .034)               # hollow of the cheeks
    d = smax(d, -f.ell((.078, .042, .036), (.008, .024, .026)), .026)                # temples
    # Brow ridge, rising outwards over deep set eyes.
    d = smin(d, f.path([(.008, .0870, .0195), (.026, .0850, .0270), (.047, .0670, .0265)], [.0068, .0072, .0050]), .016)
    d = smax(d, -f.ell((.0305, .0930, .0020), (.0190, .0150, .0118)), .010)
    ball = f.ell((.0300, .0675, .0020), (.0150, .0150, .0150))
    d = smin(d, ball, .0010)
    gaze = np.sqrt((ax - .0292) ** 2 + (z - .0016) ** 2)
    front_ = step(y, .070, .076)
    d = d + front_ * .0026 * (1 - step(gaze, .0022, .0050))
    up_line = .0064 - 24 * (ax - .0285) ** 2 + (ax - .0300) * .05
    lo_line = -.0052 + 18 * (ax - .0310) ** 2 + (ax - .0300) * .05
    lid = np.maximum(f.ell((.0300, .0675, .0026), (.0182, .0180, .0176)), up_line - z)
    low = np.maximum(f.ell((.0300, .0672, .0014), (.0178, .0176, .0172)), z - lo_line)
    d = smin(d, lid, .0014); d = smin(d, low, .0016)
    d = smax(d, -f.path([(.0165, .0835, .0100), (.0300, .0850, .0142), (.0440, .0745, .0110)], .0009), .0035)       # fold above the lid
    brow = f.path([(.0095, .0935, .0205), (.0200, .0930, .0255), (.0350, .0850, .0330), (.0490, .0690, .0345), (.0555, .0590, .0310)], [.0042, .0052, .0050, .0038, .0016])
    d = smin(d, brow + .0007 * np.sin((ax * .8 + z * .9) * 760), .0045)
    d = smax(d, -f.path([(.0048, .0965, .0200), (.0058, .0950, .0290)], .0010), .005)                                # frown lines
    # Straight, narrow nose growing out of the face.
    d = smin(d, f.path([(0, .0830, .0170), (0, .0930, -.0060), (0, .1010, -.0280)], [.0078, .0095, .0115]), .013)
    d = smin(d, f.path([(0, .0900, .0120), (0, .1010, -.0090), (0, .1100, -.0280)], [.0046, .0050, .0060]), .008)
    d = smin(d, f.ell((0, .1105, -.0310), (.0090, .0095, .0078)), .007)
    d = smin(d, f.ell((.0112, .0975, -.0350), (.0066, .0115, .0070)), .0065)
    d = smax(d, -f.ell((.0056, .1020, -.0425), (.0030, .0058, .0034)), .003)
    d = smax(d, -f.path([(.0165, .0990, -.0350), (.0250, .0900, -.0500), (.0295, .0810, -.0660)], [.0010, .0018, .0010]), .010)
    # Thin, closed lips.
    d = smin(d, f.ell((0, .0710, -.0610), (.0300, .0205, .0230)), .014)
    d = smax(d, -f.path([(.0022, .0975, -.0470), (.0030, .0960, -.0560)], .0013), .004)
    d = smin(d, f.path([(.0000, .0920, -.0608), (.0060, .0922, -.0597), (.0140, .0880, -.0620), (.0225, .0800, -.0650)], [.0030, .0034, .0028, .0010]), .0035)
    d = smin(d, f.path([(.0000, .0905, -.0706), (.0100, .0890, -.0703), (.0205, .0810, -.0672)], [.0042, .0038, .0012]), .0045)
    d = smax(d, -f.path([(.0000, .0965, -.0650), (.0110, .0940, -.0653), (.0205, .0868, -.0659)], [.0011, .0010, .0005]), .0016)
    d = smax(d, -f.ell((0, .0935, -.0835), (.0170, .0062, .0042)), .010)
    # Ears, leaning back a little.
    e = f.ell((.0785, -.0140, -.0040), (.0068, .0165, .0275), .20)
    e = smax(e, -f.ell((.0860, -.0105, -.0015), (.0064, .0088, .0150), .20), .004)
    e = smin(e, f.path([(.0800, .0010, .0070), (.0835, -.0070, .0205), (.0850, -.0195, .0215), (.0855, -.0285, .0090), (.0835, -.0255, -.0100), (.0800, -.0130, -.0265)], [.0024, .0030, .0030, .0028, .0026, .0036]), .003)
    e = smin(e, f.path([(.0815, -.0060, .0080), (.0835, -.0170, .0060), (.0820, -.0170, -.0080)], .0020), .003)
    e = smin(e, f.ell((.0800, .0005, -.0050), (.0036, .0036, .0046)), .003)
    d = smin(d, e, .007)
    # Hair combed straight back from a high hairline that recedes at the temples.
    line = .0700 - .030 * step(ax, .010, .034) - .034 * step(ax, .034, .062)
    line = np.where(z < .080, np.minimum(line, .0060 + .012 * step(.050 - z, 0, .04)), line)
    line = line - .004 * np.sin(ax * 260 + 1.2)
    behind = step(line - y, -.001, .016)
    nape = step(z + .046 + (y + .070) * .34, 0, .012)
    earhole = step(f.ell((.080, -.013, -.004), (.030, .0205, .0325), .20), -.001, .005)
    lat = np.arctan2(x, np.maximum(z - .012, .006)) * .085
    comb = np.sin(lat * 720 + 2.6 * np.sin(y * 34) + 1.4 * np.sin(z * 55)) * .55 + np.sin(lat * 430 + 3.8 * np.sin(y * 25 + 1)) * .45
    thick = (.0066 + .0042 * step(z, .06, .12) * step(line - y, 0, .02)) * behind * nape * earhole
    hair = skull - thick - .0011 * comb * behind * nape * earhole - .0012 * np.sin(y * 58 + ax * 26 + 1) * behind * nape * earhole
    hair = np.where(thick > .0004, hair, 1)
    d = smin(d, hair, .0025)
    d = smin(d, f.path([(.0730, .0060, .0220), (.0745, .0050, .0010)], [.0048, .0024]) - .0004 * np.sin(z * 800), .006)   # sideburns
    return d


LIFT = .052                                          # the coat sits close under the chin


def torso(f):
    ax, y, z = f.ax, f.y, f.z - LIFT
    f = Field(f.x, f.y, z)
    neck = f.path([(0, -.020, -.085), (0, -.032, -.215)], [.049, .056])
    neck = smin(neck, f.path([(.050, -.030, -.060), (.018, .022, -.200)], [.010, .012]), .020)          # neck muscles
    neck = smin(neck, f.ell((0, .026, -.166), (.009, .009, .012)), .020)
    body = f.ell((0, -.045, -.345), (.182, .102, .135))
    body = smin(body, f.ell((0, -.005, -.420), (.146, .098, .160)), .060)
    body = smin(body, f.path([(.060, -.045, -.235), (.158, -.055, -.300)], [.050, .056]), .050)
    body = smin(body, f.ell((0, .006, -.240), (.056, .048, .050)), .030)             # shirt front
    front = step(y, -.030, .010)
    # Open V of the jacket with shirt and tie inside.
    edge = .053 * np.clip((z + .475) / .245, 0, 1.25) ** .92                       # half width of the opening
    s = ax - edge
    jacket = .0105 * step(s, -.0024, .0024)
    width = .012 + .042 * step(z, -.470, -.300)                                    # lapel
    notch = np.abs(z + .300 + (ax - .075) * .35)
    lapel = .0068 * step(s, -.0024, .0024) * (1 - step(s, width - .0024, width + .0024)) * step(notch, .0008, .0042)
    folds = .0022 * np.sin((z * .7 - ax) * 62 + 1.5) * step(ax, .08, .16) + .0016 * np.sin((z + ax * .6) * 95) * step(ax, .06, .12)
    blade = .0125 + .0170 * step(-z, .262, .430)
    tie = .0085 * (1 - step(ax, blade - .0024, blade + .0014)) * step(-z, .252, .256)
    knot = .0135 * (1 - step(ax, .0165 - (-z - .222) * .16 - .0022, .0165 - (-z - .222) * .16 + .0014)) * step(-z, .2060, .2095) * (1 - step(-z, .2530, .2570))
    body = body - np.where(ax < edge, 1, 1) * front * (jacket + lapel) - front * np.maximum(tie, knot) * (s < 0) - folds * step(s, 0, .01) * .6
    # Shirt collar with two points, and the jacket collar round the neck.
    ring = np.sqrt((ax / 1.0) ** 2 + ((y + .024 + (z + .20) * .28) / 1.0) ** 2)
    band = np.maximum(np.abs(ring - .0640) - .0036, np.abs(z + .204 - y * .32) - .0190)
    wing = np.maximum(np.abs(ring - .0672 - (-z - .205) * .34) - .0036, np.maximum(z + .188 - y * .30, -(z + .254 - ax * .42)))
    wing = np.maximum(wing, np.maximum(.010 + (-z - .205) * .30 - ax, -(y - .000)))
    coat = np.maximum(np.abs(ring - .0800 - (-z - .20) * .45) - .0060, np.abs(z + .222 - y * .44) - .0210)
    coat = np.maximum(coat, y - .012)
    d = smin(neck, body, .012)
    d = smin(d, band, .002); d = smin(d, wing, .002); d = smin(d, coat, .006)
    # Cut like the original: narrow foot, sloping sides, open back.
    side = ax - np.interp(z, [-.600, -.400, -.300, -.240], [.084, .132, .174, .194])
    d = smax(d, side * .92, .006)
    d = smax(d, -(z + .545 + LIFT), .003)
    hollow = np.maximum(side + .030, np.maximum(y + .030 - (z + .30) * .10, z + .285 - ax * .10))
    d = smax(d, -np.maximum(hollow, -1), .008)
    return d


def surface(step_=.0021):
    """Naive surface nets on a dense grid, computed slab by slab."""
    xs, ys, zs = np.arange(-.245, .2451, step_), np.arange(-.170, .1401, step_), np.arange(-.556, .1601, step_)
    vol = np.empty((len(xs), len(ys), len(zs)), np.float32)
    for i in range(0, len(xs), 24):
        X, Y, Z = np.meshgrid(xs[i:i + 24], ys, zs, indexing="ij")
        f = Field(X, Y, Z)
        h = head(f)
        t = torso(f)
        d = smin(h, t, .010)
        rough = .00022 * np.sin(X * 310 + 2 * np.sin(Y * 240)) * np.sin(Z * 290 + 2 * np.sin(X * 210))       # cast metal
        vol[i:i + 24] = d + rough
    s = vol < 0
    c = np.zeros(tuple(n - 1 for n in vol.shape), np.int8)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                c += s[dx:dx + c.shape[0], dy:dy + c.shape[1], dz:dz + c.shape[2]]
    cell = np.argwhere((c > 0) & (c < 8))
    index = -np.ones(c.shape, np.int32)
    index[tuple(cell.T)] = np.arange(len(cell))
    acc, cnt = np.zeros((len(cell), 3)), np.zeros(len(cell))
    corners = [(a, b_, c_) for a in (0, 1) for b_ in (0, 1) for c_ in (0, 1)]
    val = {q: vol[cell[:, 0] + q[0], cell[:, 1] + q[1], cell[:, 2] + q[2]] for q in corners}
    for q in corners:
        for ax_ in range(3):
            if q[ax_]:
                continue
            w = tuple(1 if i == ax_ else q[i] for i in range(3))
            a, b_ = val[q], val[w]
            hit = (a < 0) != (b_ < 0)
            t = np.where(hit, a / np.where(hit, a - b_, 1), 0)
            p = np.tile(np.array(q, float), (len(cell), 1)); p[:, ax_] = t
            acc[hit] += p[hit]; cnt[hit] += 1
    v = (cell + acc / cnt[:, None]) * step_ + np.array([xs[0], ys[0], zs[0]])
    faces = []
    for ax_ in range(3):
        o = [i for i in range(3) if i != ax_]
        a = np.take(s, range(0, s.shape[ax_] - 1), ax_); b_ = np.take(s, range(1, s.shape[ax_]), ax_)
        e = np.argwhere(a != b_)
        e = e[(e[:, o[0]] > 0) & (e[:, o[1]] > 0) & (e[:, o[0]] < s.shape[o[0]] - 1) & (e[:, o[1]] < s.shape[o[1]] - 1)]
        q = []
        for da, db in ((0, 0), (1, 0), (1, 1), (0, 1)):
            k = e.copy(); k[:, o[0]] -= da; k[:, o[1]] -= db
            q.append(index[k[:, 0], k[:, 1], k[:, 2]])
        q = np.stack(q, 1)
        flip = s[e[:, 0], e[:, 1], e[:, 2]] ^ (ax_ == 1)
        q[~flip] = q[~flip][:, ::-1]
        faces.append(q[(q >= 0).all(1)])
    return v, np.concatenate(faces)


def build(triangles=34000):
    import bpy
    from kit import link
    v, f = surface()
    me = bpy.data.meshes.new("bust")
    me.from_pydata(v.tolist(), [], f.tolist())
    me.validate()
    o = link(bpy.data.objects.new("bust", me), "gilt")
    cloth = o.vertex_groups.new(name="cloth")
    cloth.add([i for i in range(len(v)) if v[i][2] < -.150], 1.0, "REPLACE")
    m = o.modifiers.new("s", "SMOOTH"); m.factor, m.iterations = .4, 1
    m = o.modifiers.new("c", "SMOOTH"); m.factor, m.iterations, m.vertex_group = .5, 4, "cloth"
    m = o.modifiers.new("d", "DECIMATE"); m.ratio = min(1, triangles / (len(f) * 2))
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    o.modifiers.clear(); o.vertex_groups.clear(); o.data = me
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    return o


if __name__ == "__main__":
    import bpy
    from kit import *  # noqa
    out = sys.argv[sys.argv.index("--") + 1]
    reset(); PREVIEW["gilt"] = (.78, .53, .16, .9, .33)
    o = build(90000)
    print("BUST", len(o.data.polygons), [round(c, 3) for c in o.dimensions])
    for name, angle in (("front", (86, 0)), ("quarter", (84, 36)), ("side", (86, 90))):
        studio(os.path.join(out, "bust_%s.png" % name), (0, 0, -.17), .62, (760, 1000), (angle[0], 180 + angle[1]), 40)
        studio(os.path.join(out, "head_%s.png" % name), (0, 0, .01), .27, (760, 900), (angle[0], 180 + angle[1]), 40)
