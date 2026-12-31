"""Building blocks for large detailed maps with baked light (see bando.py).

Everything is made of islands: grids or flat polygons that get their own rectangle in
one light map. Authoring space as in kit.py: metres, +Y north (Godot -Z), +Z up.
"""
import math
import random

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector
from mathutils.geometry import tessellate_polygon

TAU = math.tau
CELL = 44.0


def at(x=0, y=0, z=0, yaw=0, pitch=0, roll=0):
    """Degrees. yaw about Z, then pitch about X, then roll about Y."""
    return Matrix.Translation((x, y, z)) @ Euler((math.radians(pitch), math.radians(roll), math.radians(yaw)), "XYZ").to_matrix().to_4x4()


def rag(x, y, rx, ry, seed, n=17, rough=.30):
    """Torn hole."""
    r = random.Random(seed)
    k = [1 + r.uniform(-rough, rough) for _ in range(n)]
    return [(x + rx * k[i] * math.cos(TAU * i / n), y + ry * k[i] * math.sin(TAU * i / n)) for i in range(n)]


def rect(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def torn(a, b, seed, depth=.6, spacing=.5):
    """Broken line from a to b, both ends included; teeth to the left of the way."""
    r = random.Random(seed)
    ax, ay = a; bx, by = b
    L = math.hypot(bx - ax, by - ay); n = max(int(L / spacing), 2)
    nx, ny = -(by - ay) / L, (bx - ax) / L
    out = [a]
    for i in range(1, n):
        t = (i + r.uniform(-.3, .3)) / n; d = r.uniform(0, depth)
        out.append((ax + (bx - ax) * t + nx * d, ay + (by - ay) * t + ny * d))
    return out + [b]


class Site:
    def __init__(self):
        self.islands = []      # dict(v, f, uv0, uv1, size, mat, kind, smooth, chunk)
        self.kind = "solid"    # solid: with collision; soft: without; detail: small, hidden from afar
        self.tag = ""          # own chunk for a building, else by place
        self.density = 1.0
        self.boxes = []        # [matrix, size] simple collision
        self.uv_shift = (0, 0)

    # -- base ----------------------------------------------------------------
    def grid(self, mat, rows, smooth=False, uv=None, skip=None, density=None):
        """rows: list of rows of points. The way along a row x the way down the rows = outside."""
        P = np.array([[tuple(p) for p in r] for r in rows], float)
        nv, nu = P.shape[:2]
        du = np.linalg.norm(np.diff(P, axis=1), axis=2).max(0) if nu > 1 else np.zeros(0)
        dv = np.linalg.norm(np.diff(P, axis=0), axis=2).max(1)
        u = np.concatenate([[0], np.cumsum(du)]); v = np.concatenate([[0], np.cumsum(dv)])
        verts = P.reshape(-1, 3)
        l = [(u[i], v[j]) for j in range(nv) for i in range(nu)]
        t = [uv(a, b) if uv else (a, b) for a, b in l]
        f = [(j * nu + i, j * nu + i + 1, (j + 1) * nu + i + 1, (j + 1) * nu + i) for j in range(nv - 1) for i in range(nu - 1) if not (skip and skip(i, j))]
        self._add(mat, verts, f, t, l, (u[-1], v[-1]), smooth, density)

    def _add(self, mat, verts, faces, uv0, uv1, size, smooth=False, density=None):
        if not faces:
            return
        c = np.mean(np.array(verts), 0)
        chunk = (self.kind, self.tag, int(c[0] // CELL), int(c[1] // CELL), int(c[2] // 30))
        self.islands.append(dict(v=verts, f=faces, t=uv0, l=uv1, s=size, m=mat, sm=smooth, c=chunk, d=(density or 1.0) * self.density))

    # -- solids ----------------------------------------------------------------
    def box(self, mat, m, size, faces="xXyYzZ", world=False, density=None):
        """Centred box. world: texture runs on from piece to piece."""
        h = [s / 2 for s in size]
        r = random.Random(len(self.islands)); ou, ov = r.random() * 4, r.random() * 4
        for name in faces:
            ax = "xyz".index(name.lower()); sgn = 1 if name.isupper() else -1
            a, b = {0: (1, 2), 1: (0, 2), 2: (0, 1)}[ax]
            flip = (sgn > 0) == (ax == 1)
            pts = []
            for sb in (-1, 1):
                row = []
                for sa in (-1, 1):
                    p = [0, 0, 0]; p[ax] = sgn * h[ax]; p[a] = (-sa if flip else sa) * h[a]; p[b] = sb * h[b]
                    row.append(m @ Vector(p))
                pts.append(row)
            if world:
                p0 = pts[0][0]; n = (m.to_3x3() @ Vector([sgn if i == ax else 0 for i in range(3)])).normalized()
                su = 1 if abs(n.z) > .7 else 0
                base_u = p0.x if abs(n.y) > .7 or su else p0.y; base_v = p0.y if su else p0.z
                s2 = 1 if (pts[0][1] - p0)[0 if (abs(n.y) > .7 or su) else 1] >= 0 else -1
                self.grid(mat, pts, uv=lambda u, v, bu=base_u, bv=base_v, s=s2: (bu + s * u, bv + v), density=density)
            else:
                turn = size[a] < size[b] and ax != 2 or (ax == 2 and size[0] < size[1])
                self.grid(mat, pts, uv=(lambda u, v: (ou + u, ov + v)), density=density)

    def prism(self, mat, m, outline, holes=(), thick=.3, side=None, back=None, edges=True, uv=None, rebar=0, density=None):
        """Flat plate in the XY plane of m, thickness towards -Z, holes cut through."""
        rings = [list(outline)] + [list(h) for h in holes]
        flat = [p for r in rings for p in r]
        tri = tessellate_polygon([[Vector((x, y, 0)) for x, y in r] for r in rings])
        x0 = min(p[0] for p in flat); y0 = min(p[1] for p in flat); x1 = max(p[0] for p in flat); y1 = max(p[1] for p in flat)
        l = [(x - x0, y - y0) for x, y in flat]
        t = [uv(x, y) if uv else (x, y) for x, y in flat]
        def area(a, b, c):
            return (flat[b][0] - flat[a][0]) * (flat[c][1] - flat[a][1]) - (flat[c][0] - flat[a][0]) * (flat[b][1] - flat[a][1])
        up = [(a, b, c) if area(a, b, c) > 0 else (a, c, b) for a, b, c in tri if abs(area(a, b, c)) > 1e-7]
        self._add(mat, [m @ Vector((x, y, 0)) for x, y in flat], up, t, l, (x1 - x0, y1 - y0), False, density)
        self._add(back or mat, [m @ Vector((x, y, -thick)) for x, y in flat], [(a, c, b) for a, b, c in up], [(-u, v) for u, v in t], l, (x1 - x0, y1 - y0), False, density)
        if not edges:
            return
        for k, r in enumerate(rings):
            s = sum(r[i][0] * r[(i + 1) % len(r)][1] - r[(i + 1) % len(r)][0] * r[i][1] for i in range(len(r)))
            ring = r if (s > 0) == (k == 0) else r[::-1]
            n = len(ring)
            if n <= 6:
                for i in range(n):
                    a, b = ring[i], ring[(i + 1) % n]
                    self.grid(side or mat, [[m @ Vector((*a, -thick)), m @ Vector((*b, -thick))], [m @ Vector((*a, 0)), m @ Vector((*b, 0))]], uv=lambda u, v, a=a: (a[0] + a[1] + u, v), density=density)
            else:
                pts = ring + ring[:1]
                self.grid(side or mat, [[m @ Vector((*p, -thick)) for p in pts], [m @ Vector((*p, 0)) for p in pts]], density=density)
                if rebar:
                    rr = random.Random(n + int(ring[0][0] * 10))
                    kind, self.kind = self.kind, "detail"
                    for i in range(0, n, rebar):
                        a, b = Vector((*ring[i], -thick / 2)), Vector((*ring[(i + 1) % n], -thick / 2))
                        out = Vector((b.y - a.y, a.x - b.x, 0)).normalized()
                        L = rr.uniform(.25, 1.0); q = a - out * 0
                        e = a + out * L + Vector((rr.uniform(-.2, .2), rr.uniform(-.2, .2), -rr.uniform(0, .45) * L))
                        self.rod("rust", m @ q, m @ e, .012, 3)
                    self.kind = kind

    def wall(self, mat, a, b, z, h, thick=.3, holes=(), back=None, outline=None, rebar=0, side=None, density=None):
        """Upright wall from a to b (x, y); holes in (distance, height). Front is to the right of the way."""
        d = Vector((b[0] - a[0], b[1] - a[1], 0)); L = d.length; d /= L
        n = Vector((d.y, -d.x, 0))
        m = Matrix((( d.x, 0, n.x, a[0] + n.x * thick / 2), (d.y, 0, n.y, a[1] + n.y * thick / 2), (0, 1, 0, z), (0, 0, 0, 1)))
        off = (a[0] + a[1]) % 4
        self.prism(mat, m, outline or rect(0, 0, L, h), holes, thick, side, back, uv=lambda x, y: (x + off, y + z), rebar=rebar, density=density)
        return m

    def tube(self, mat, pts, r, sides=10, smooth=True, inside=False, density=None, skip=None, caps=False, start=-.25):
        """Round bar or pipe along points; r one radius or one per point."""
        pts = [Vector(p) for p in pts]
        R = r if hasattr(r, "__len__") else [r] * len(pts)
        rows = []; prev = None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if prev is None:
                ref = Vector((0, 0, 1)) if abs(d.z) < .95 else Vector((1, 0, 0))
                s = d.cross(ref).normalized()
            else:
                s = (prev - d * prev.dot(d)).normalized()
            prev = s; u = s.cross(d).normalized()
            ang = [TAU * (k / sides + start) * (1 if inside else -1) for k in range(sides + 1)]
            rows.append([p + (s * math.cos(a) + u * math.sin(a)) * R[i] for a in ang])
        self.grid(mat, rows, smooth and sides > 4, density=density, skip=skip)
        if caps:
            for row, flip in ((rows[0], False), (rows[-1], True)):
                c = sum((Vector(p) for p in row[:-1]), Vector()) / sides
                ring = [Vector(p) for p in row[:-1]]
                x = (ring[0] - c).normalized(); y = (ring[1] - c); y = (y - x * y.dot(x)).normalized()
                loc = [((q - c).dot(x), (q - c).dot(y)) for q in ring]; k = R[0] if not flip else R[-1]
                f = tuple(range(sides)); outward = (pts[1] - pts[0]) * -1 if not flip else pts[-1] - pts[-2]
                if x.cross(y).dot(outward) < 0:
                    f = f[::-1]
                self._add(mat, ring, [f], loc, [(a + k, b + k) for a, b in loc], (2 * k, 2 * k), False, density)

    def rod(self, mat, a, b, r, sides=5):
        self.tube(mat, [a, b], r, sides, density=.35)

    def pipe(self, mat, pts, r, t=.1, sides=22, skip=None, density=None):
        """Pipe with a wall, open at both ends."""
        self.tube(mat, pts, r + t, sides, skip=skip, density=density)
        self.tube(mat, pts, r, sides, inside=True, skip=(lambda i, j: skip(sides - 1 - i, j)) if skip else None, density=density)
        for p, q in ((pts[0], pts[1]), (pts[-1], pts[-2])):
            d = (Vector(p) - Vector(q)).normalized(); s = d.cross(Vector((0, 0, 1)) if abs(d.z) < .95 else Vector((1, 0, 0))).normalized(); u = d.cross(s)
            ring = lambda R: [Vector(p) + (s * math.cos(TAU * k / sides) + u * math.sin(TAU * k / sides)) * R for k in range(sides + 1)]
            self.grid(mat, [ring(r + t), ring(r)], density=density)

    def truss(self, mat, p, q, w, bays, r, w2=None, brace=.6, up=(0, 0, 1), hard=False):
        """Square lattice girder, w wide at p and w2 at q."""
        p, q = Vector(p), Vector(q); w2 = w if w2 is None else w2
        d = (q - p).normalized(); u = Vector(up) if abs(d.dot(Vector(up))) < .9 else Vector((0, 1, 0))
        s = d.cross(u).normalized(); u = s.cross(d).normalized()
        c = lambda t: [p.lerp(q, t) + (s * a + u * b) * (w + (w2 - w) * t) / 2 for a, b in ((1, 1), (1, -1), (-1, -1), (-1, 1))]
        for k in range(4):
            self.rod(mat, c(0)[k], c(1)[k], r, 4)
        for i in range(bays):
            a, b = c(i / bays), c((i + 1) / bays)
            for k in range(4):
                n = (k + 1) % 4
                self.rod(mat, a[k] if i % 2 else a[n], b[n] if i % 2 else b[k], r * brace, 3)
                self.rod(mat, a[k], a[n], r * brace, 3)
        if hard:
            for i in range(max(int((q - p).length / 8), 1)):
                n = max(int((q - p).length / 8), 1); t = (i + .5) / n
                self.boxes.append([Matrix.LocRotScale(p.lerp(q, t), d.to_track_quat("Z", "Y"), None), (w + (w2 - w) * t, w + (w2 - w) * t, (q - p).length / n)])

    def beam(self, mat, a, b, h, w, t=.02):
        """Steel I-beam."""
        a, b = Vector(a), Vector(b); d = b - a; L = d.length; d.normalize()
        s = d.cross(Vector((0, 0, 1)) if abs(d.z) < .95 else Vector((1, 0, 0))).normalized(); u = s.cross(d)
        m = Matrix(((s.x, d.x, u.x, (a.x + b.x) / 2), (s.y, d.y, u.y, (a.y + b.y) / 2), (s.z, d.z, u.z, (a.z + b.z) / 2), (0, 0, 0, 1)))
        for z in (-h / 2, h / 2):
            self.box(mat, m @ at(0, 0, z), (w, L, t), density=.5)
        self.box(mat, m, (t, L, h - t), "xX", density=.5)

    # -- rubble ------------------------------------------------------------------
    def chunk(self, mat, p, size, rnd, squash=.7):
        """Irregular broken lump."""
        n = 7; rows = []
        m = at(*p, rnd.uniform(0, 360), rnd.uniform(-25, 25), rnd.uniform(-25, 25))
        k = [[rnd.uniform(.72, 1.15) for _ in range(n)] for _ in range(3)]
        for j, (z, r) in enumerate(((-.5, .72), (0, 1), (.46, .62))):
            row = [m @ Vector((math.cos(TAU * i / n) * r * k[j][i % n] * size / 2, math.sin(TAU * i / n) * r * k[j][i % n] * size / 2 * .8, z * size * squash)) for i in range(n + 1)]
            rows.append(row)
        self.grid(mat, rows, density=.5)
        top = [Vector(q) for q in rows[2][:-1]]; c = sum(top, Vector()) / n
        self._add(mat, top, [tuple(range(n))], [(q.x, q.y) for q in top], [(q.x - c.x + size, q.y - c.y + size) for q in top], (2 * size, 2 * size), False, .25)

    def pile(self, x, y, z, radius, height, seed, mats=("concrete", "concrete", "brick", "floor"), count=None, planks=True):
        """Heap of rubble: a mound with lumps, bars, planks and sheets."""
        r = random.Random(seed); kind, self.kind = self.kind, "solid"
        n = 13; rows = []
        prof = [(1.0, -.06), (.74, .30), (.45, .72), (.18, .97), (0.02, 1.0)]
        wob = [r.uniform(.78, 1.22) for _ in range(n)]
        for q, h in prof:
            rows.append([(x + radius * q * wob[i % n] * math.cos(TAU * i / n), y + radius * q * wob[i % n] * math.sin(TAU * i / n), z + height * h * (1 + r.uniform(-.14, .14)) if q > .1 else z + height * h) for i in range(n + 1)])
        for row in rows:
            row[-1] = row[0]
        self.grid("dirt", rows, True, uv=lambda u, v: (u, v), density=.6)
        self.kind = "detail"
        for i in range(count or int(9 * radius * radius)):
            a, q = r.uniform(0, TAU), radius * 1.15 * math.sqrt(r.random())
            top = height * max(1 - (q / radius) ** 1.3, 0)
            s = r.uniform(.14, .34) if r.random() < .75 else r.uniform(.35, .8)
            self.chunk(r.choice(mats), (x + q * math.cos(a), y + q * math.sin(a), z + top + s * .1), s, r)
        for i in range(int(radius * 2.2)):
            a, q = r.uniform(0, TAU), r.uniform(.2, .9) * radius
            p = Vector((x + q * math.cos(a), y + q * math.sin(a), z + height * max(1 - q / radius, 0) * .9)); L = r.uniform(.8, 2.6)
            d = Vector((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-.1, .6))).normalized()
            k = r.random()
            if k < .5:
                self.tube("rust", [p, p + d * L * .5 + Vector((0, 0, r.uniform(-.1, .2))), p + d * L], .012, 4, density=.35)
            elif k < .8 and planks:
                self.box("wood", at(p.x, p.y, p.z + .1, r.uniform(0, 360), r.uniform(-24, 24), r.uniform(-15, 15)), (.16, L, .035), density=.5)
            else:
                self.box("concrete", at(p.x, p.y, p.z + .1, r.uniform(0, 360), r.uniform(-24, 24), r.uniform(-20, 20)), (r.uniform(.5, 1.3), r.uniform(.5, 1.6), .14), density=.5)
        self.kind = kind

    def scatter(self, x0, y0, x1, y1, z, count, seed, big=.3):
        r = random.Random(seed); kind, self.kind = self.kind, "detail"
        for i in range(count):
            x, y = r.uniform(x0, x1), r.uniform(y0, y1); k = r.random()
            if k < .62:
                s = r.uniform(.06, .16) if r.random() < .8 else r.uniform(.16, big)
                self.chunk(r.choice(["concrete", "brick", "floor", "concrete"]), (x, y, z + s * .2), s, r)
            elif k < .74:
                self.box("wood", at(x, y, z + .03, r.uniform(0, 360), 0, r.uniform(-3, 3)), (r.uniform(.08, .2), r.uniform(.5, 2.2), .03), density=.5)
            elif k < .82:
                self.box("brick", at(x, y, z + .04, r.uniform(0, 360)), (.24, .115, .07), density=.4)
            elif k < .90:
                a = r.uniform(0, TAU); L = r.uniform(.5, 1.6)
                self.tube("rust", [(x, y, z + .02), (x + L * .5 * math.cos(a), y + L * .5 * math.sin(a), z + r.uniform(.03, .2)), (x + L * math.cos(a + .3), y + L * math.sin(a + .3), z + .02)], .01, 3, density=.35)
            else:
                self.box(r.choice(["plaster", "sheet", "concrete"]), at(x, y, z + .03, r.uniform(0, 360), r.uniform(-4, 4), r.uniform(-4, 4)), (r.uniform(.3, .9), r.uniform(.3, 1.0), .03), density=.5)
        self.kind = kind

    # -- light map and output ------------------------------------------------------
    def pack(self, size, per_metre, pad=2):
        """Shelf packing of all islands; shrinks the scale until they fit."""
        k = per_metre
        while True:
            items = sorted(range(len(self.islands)), key=lambda i: -min(self.islands[i]["s"][1], self.islands[i]["s"][0]) * self.islands[i]["d"])
            x = y = row = 0; ok = True; place = {}
            for i in items:
                o = self.islands[i]; w, h = o["s"]; q = k * o["d"]
                turn = h > w; a, b = (h, w) if turn else (w, h)
                W, H = min(max(math.ceil(a * q), 2), size - 2 * pad - 2), min(max(math.ceil(b * q), 2), size - 2 * pad)
                if x + W + 2 * pad > size:
                    x = 0; y += row; row = 0
                if y + H + 2 * pad > size:
                    ok = False; break
                place[i] = (x + pad, y + pad, W, H, turn); x += W + 2 * pad; row = max(row, H + 2 * pad)
            if ok:
                break
            k *= .95
        for i, (px, py, W, H, turn) in place.items():
            o = self.islands[i]; w, h = max(o["s"][0], 1e-6), max(o["s"][1], 1e-6)
            out = []
            for u, v in o["l"]:
                a, b = (v / h, u / w) if turn else (u / w, v / h)
                out.append(((px + .5 + a * (W - 1)) / size, (py + .5 + b * (H - 1)) / size))
            o["l2"] = out
        print("LIGHTMAP %d islands, %.1f texels per metre, filled to %.0f%%" % (len(items), k, (y + row) / size * 100))
        return k

    def build(self, colors):
        """One Blender object per chunk with two UV maps."""
        groups = {}
        for o in self.islands:
            groups.setdefault(o["c"], []).append(o)
        mats = {}
        def mat(n):
            if n not in mats:
                m = bpy.data.materials.new(n); m.use_nodes = True
                b = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED"); b.inputs["Base Color"].default_value = (*colors.get(n, (.3, .3, .3)), 1); b.inputs["Roughness"].default_value = 1
                if "Specular IOR Level" in b.inputs: b.inputs["Specular IOR Level"].default_value = 0
                mats[n] = m
            return mats[n]
        objs = []
        for c, items in sorted(groups.items(), key=lambda g: str(g[0])):
            names = sorted({o["m"] for o in items}); verts = []; faces = []; fm = []; fs = []; t0 = []; t1 = []
            for o in items:
                base = len(verts); verts += [tuple(p) for p in o["v"]]; mi = names.index(o["m"])
                for f in o["f"]:
                    faces.append([base + i for i in f]); fm.append(mi); fs.append(o["sm"])
                    t0 += [o["t"][i] for i in f]; t1 += [o["l2"][i] for i in f]
            me = bpy.data.meshes.new("x"); me.from_pydata(verts, [], faces)
            for n in names: me.materials.append(mat(n))
            me.polygons.foreach_set("material_index", fm); me.polygons.foreach_set("use_smooth", fs)
            a = me.uv_layers.new(name="UVMap"); a.data.foreach_set("uv", [q for u, v in t0 for q in (u, v)])
            b = me.uv_layers.new(name="Light"); b.data.foreach_set("uv", [q for u, v in t1 for q in (u, v)])
            me.update()
            o = bpy.data.objects.new("%s_%s_%d" % (c[0], c[1] or "yard", len(objs)), me); bpy.context.scene.collection.objects.link(o); objs.append(o)
        return objs
