"""Builds the trees: leafy twigs are modelled and photographed into textures, the
trees carry them on bent cards, and distant trees use a photograph of the tree.
   Blender -b --factory-startup --python tools/blender/trees.py -- <project folder> <kind ...>
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
from kit import *  # noqa
from mathutils import Euler, Quaternion

# name: height, trunk radius, leaf colours (dark, light; linear, as in TreeFactory.COLORS)
KINDS = {
    "oak": (9.5, 0.27, (0.0137, 0.0423, 0.0044), (0.2016, 0.3325, 0.0423)),
    "birch": (11.0, 0.14, (0.0343, 0.0802, 0.0103), (0.3663, 0.4793, 0.0723)),
    "pine": (14.0, 0.22, (0.0065, 0.0232, 0.011), (0.0782, 0.1746, 0.0545)),
    "bush": (1.5, 0.0, (0.0176, 0.0497, 0.0075), (0.1845, 0.314, 0.0452)),
    "poplar": (13.0, 0.2, (0.0203, 0.0595, 0.0103), (0.2384, 0.3763, 0.0578)),
    "palm": (8.0, 0.16, (0.0176, 0.0513, 0.0103), (0.2384, 0.3515, 0.0685)),
}


def leaf(length, width, lobes=0, curl=.18, n=9):
    """One leaf as a folded, curled strip along +Y."""
    v, f = [], []
    for i in range(n):
        t = i / (n - 1)
        w = width * math.sin(math.pi * t ** .75) ** .8 * (1 + (.30 * math.sin(t * math.pi * lobes * 2) if lobes else 0))
        z = curl * length * (t * t - t * .3)
        for k, s in enumerate((-1, -.5, 0, .5, 1)):
            v.append((s * w * .5, t * length, z + abs(s) * w * .22))
    for i in range(n - 1):
        for k in range(4):
            a = i * 5 + k
            f.append((a, a + 1, a + 6, a + 5))
    return v, f


def twig(kind):
    """A flat-ish spray of leaves, framed in a 1 x 1 m square, stem at the bottom."""
    rnd = random.Random(3)
    v, f = [], []

    def add(lv, lf, m):
        o = len(v)
        v.extend(tuple(m @ Vector(p)) for p in lv)
        f.extend(tuple(i + o for i in q) for q in lf)
    stems = []
    if kind == "pine":
        for b in range(15):
            t = b / 14
            for s in ((-1, 1) if b else (0,)):
                y0 = -.46 + t * .80
                L = (.44 - .30 * t) if s else .92
                a = s * (1.05 - .35 * t)
                p0, d = Vector((0, y0 if s else -.47, 0)), Vector((math.sin(a), math.cos(a), 0))
                stems.append((p0, p0 + d * L, .006))
                for k in range(int(L * 62)):
                    q = p0 + d * L * (k / (L * 62))
                    for side in (-1, 1):
                        na = a + side * rnd.uniform(.5, .95)
                        lv, lf = leaf(rnd.uniform(.050, .085) * (1.1 - .3 * t), .0085, 0, rnd.uniform(-.2, .4), 4)
                        add(lv, lf, Matrix.Translation(q + Vector((0, 0, rnd.uniform(-.02, .03)))) @ Matrix.Rotation(-na, 4, "Z") @ Matrix.Rotation(rnd.uniform(-.5, .7), 4, "X"))
    elif kind == "palm":
        stems.append((Vector((0, -.49, 0)), Vector((0, .49, 0)), .010))
        for k in range(58):
            t = k / 57
            for side in (-1, 1):
                L = .46 * math.sin(math.pi * (t * .86 + .10)) ** .7
                lv, lf = leaf(L, .024, 0, -.25, 7)
                add(lv, lf, Matrix.Translation((0, -.40 + t * .86, 0)) @ Matrix.Rotation(-side * (1.18 - .75 * t), 4, "Z") @ Matrix.Rotation(rnd.uniform(-.25, .1), 4, "X"))
    else:
        size, width, lobes, count = {"oak": (.165, .098, 2.5, 150), "bush": (.135, .076, 0, 190), "birch": (.115, .074, 0, 180), "poplar": (.125, .094, 0, 170)}[kind]
        hub = Vector((0, -.48, 0))
        for b in range(9):
            a = -1.15 + b / 8 * 2.3 + rnd.uniform(-.1, .1)
            tip = Vector((math.sin(a) * rnd.uniform(.32, .44), -.12 + math.cos(a) * rnd.uniform(.34, .52), 0))
            stems.append((hub.lerp(Vector((0, -.1, 0)), rnd.uniform(.2, 1)), tip, .006))
        for k in range(count):
            p0, p1, _ = stems[rnd.randrange(len(stems))]
            q = p0.lerp(p1, rnd.uniform(.35, 1.0)) + Vector((rnd.uniform(-.07, .07), rnd.uniform(-.07, .07), rnd.uniform(-.06, .08)))
            q.x, q.y = max(-.36, min(.36, q.x)), max(-.36, min(.36, q.y))
            d = (p1 - p0).normalized()
            a = math.atan2(d.x, d.y) + rnd.uniform(-1.1, 1.1)
            lv, lf = leaf(size * rnd.uniform(.75, 1.15), width * rnd.uniform(.85, 1.1), lobes, rnd.uniform(-.25, .35))
            add(lv, lf, Matrix.Translation(q) @ Matrix.Rotation(-a, 4, "Z") @ Matrix.Rotation(rnd.uniform(-.65, .65), 4, "Y") @ Matrix.Rotation(rnd.uniform(-.4, .5), 4, "X"))
    me = bpy.data.meshes.new("leaves")
    me.from_pydata(v, [], f)
    o = link(bpy.data.objects.new("leaves", me))
    m = bpy.data.materials.new("leafshot"); m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value, b.inputs["Roughness"].default_value = (.62, .62, .62, 1), .55
    me.materials.append(m)
    for p0, p1, r in stems:
        t = tube([p0, (p0 + p1) / 2 + Vector((0, 0, .01)), p1], r, "black", 2)
        t.data.materials.clear(); t.data.materials.append(m)


def shoot(path, size, scale, center, direction=(0, 0, 1), samples=48, sky=.42, sun=2.0):
    s = bpy.context.scene            # small pictures: the processor is enough
    s.render.engine, s.cycles.device = "CYCLES", "CPU"
    s.render.threads_mode, s.render.threads = "FIXED", 5
    s.cycles.samples, s.cycles.use_denoising = samples, True
    s.render.resolution_x, s.render.resolution_y = size
    s.render.film_transparent = True
    s.render.image_settings.file_format, s.render.image_settings.color_mode = "PNG", "RGBA"
    s.view_settings.view_transform = "Standard"
    if s.world is None:
        s.world = bpy.data.worlds.new("w")
    s.world.use_nodes = True
    bg = next(n for n in s.world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value, bg.inputs[1].default_value = (1, 1, 1, 1), sky
    if sun:
        l = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        l.data.energy, l.data.angle = sun, .3
        s.collection.objects.link(l)
        l.rotation_euler = (.75, .35, .4)
    c = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    c.data.type, c.data.ortho_scale, c.data.clip_end = "ORTHO", scale, 100
    s.collection.objects.link(c)
    d = Vector(direction)
    c.location = Vector(center) + d * 40
    c.rotation_euler = (0, 0, 0) if d.z > .5 else (math.pi / 2, 0, 0)   # from above, or from the front
    s.camera = c
    s.render.filepath = path
    bpy.ops.render.render(write_still=True)
    fill_edges(path)


def fill_edges(path):
    """Spreads colour into transparent pixels, so mipmaps get no dark outline."""
    import numpy as np
    im = bpy.data.images.load(path, check_existing=False)
    w, h = im.size
    a = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(a); a = a.reshape(h, w, 4)
    rgb, al = a[..., :3], a[..., 3:]
    acc, wt = rgb * al, al.copy()
    for k in (1, 2, 4, 8, 16, 32, 64):
        for ax in (0, 1):
            for s in (-k, k):
                acc += np.roll(acc, s, ax) * .25; wt += np.roll(wt, s, ax) * .25
    fill = acc / np.maximum(wt, 1e-6)
    a[..., :3] = np.where(al > .5, rgb, fill)
    im.pixels.foreach_set(a.ravel()); im.filepath_raw = path; im.file_format = "PNG"; im.save()


class Cards:
    """Bent quads carrying the twig texture. Normals point out of the crown."""

    def __init__(self):
        self.v, self.f, self.uv, self.n, self.c = [], [], [], [], []

    def add(self, root, along, side, length, width, normal, shade0, shade1, bend=.22, rows=2):
        b = len(self.v)
        up = along.cross(side).normalized()
        for i in range(rows + 1):
            t = i / rows
            p = root + along * length * t - up * bend * length * t * t
            for s in (-1, 1):
                self.v.append(p + side * width * .5 * s - up * abs(s) * .0)
                self.uv.append(((s + 1) / 2, t)); self.n.append(normal.normalized())
                self.c.append(shade0 + (shade1 - shade0) * t)
        for i in range(rows):
            q = b + i * 2
            self.f.append((q, q + 1, q + 3, q + 2))

    def build(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        uv = me.uv_layers.new(name="UVMap").data
        col = me.color_attributes.new("AO", "BYTE_COLOR", "CORNER")
        nrm = []
        for p in me.polygons:
            for li in p.loop_indices:
                i = me.loops[li].vertex_index
                uv[li].uv = self.uv[i]; g = max(0, min(1, self.c[i])); col.data[li].color_srgb = (g, g, g, 1); nrm.append(self.n[i])
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.normals_split_custom_set(nrm)
        return link(bpy.data.objects.new(name, me), "leaves", False)


def bough(points, radii, sides, parts):
    parts.append((points, radii, sides))


def bark_mesh(parts, name):
    v, f, uv = [], [], []
    for pts, rad, sides in parts:
        ref, run = Vector((1, 0, 0)), 0.0
        base = len(v)
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            ref = (ref - d * ref.dot(d)); ref = ref.normalized() if ref.length > 1e-4 else d.orthogonal().normalized()
            o = d.cross(ref)
            run += (p - pts[i - 1]).length if i else 0
            for k in range(sides + 1):
                a = math.tau * k / sides
                v.append(p + (ref * math.cos(a) + o * math.sin(a)) * rad[i])
                uv.append((a * max(rad[0], .03), run))
        for i in range(len(pts) - 1):
            for k in range(sides):
                a = base + i * (sides + 1) + k
                f.append((a, a + 1, a + sides + 2, a + sides + 1))
    me = bpy.data.meshes.new(name)
    me.from_pydata(v, [], f)
    u = me.uv_layers.new(name="UVMap").data
    c = me.color_attributes.new("AO", "BYTE_COLOR", "CORNER")
    for p in me.polygons:
        for li in p.loop_indices:
            u[li].uv = uv[me.loops[li].vertex_index]; c.data[li].color_srgb = (.8, .8, .8, 1)
    return link(bpy.data.objects.new(name, me), "bark")


def grow(kind, lod, seed):
    rnd = random.Random(seed)
    H, R, *_ = KINDS[kind]
    cards, parts = Cards(), []
    sides = (10, 6)[lod]

    def unit():
        z, a = rnd.uniform(-1, 1), rnd.uniform(0, math.tau)
        r = math.sqrt(1 - z * z)
        return Vector((r * math.cos(a), r * math.sin(a), z))
    if kind == "bush":
        for i in range((46, 16)[lod]):
            d = unit(); d.z = abs(d.z) * .9 + .1; d.normalize()
            p = Vector((d.x * .22, d.y * .22, .10 + d.z * .35 * rnd.random()))
            s = d.orthogonal().normalized(); s.rotate(Quaternion(d, rnd.uniform(0, math.tau)))
            z = rnd.uniform(.75, 1.1) * (1, 1.35)[lod]
            cards.add(p, d, s, z, z * .95, d + Vector((0, 0, .5)), .25, .95, .2)
        return [cards.build("l")]
    if kind == "palm":
        n = 9
        pts = [Vector((.55 * (i / (n - 1)) ** 2, .10 * math.sin(i), H * .80 * i / (n - 1) - (.4 if i == 0 else 0))) for i in range(n)]
        bough(pts, [R * (1.35 if i == 0 else 1 - .35 * i / (n - 1)) * (1 + .06 * (i % 2)) for i in range(n)], sides, parts)
        top = pts[-1]
        for i in range((26, 13)[lod]):
            a, lift = i * 2.39996, .95 - 1.55 * (i / (26, 13)[lod])
            d = Vector((math.cos(a) * math.cos(lift), math.sin(a) * math.cos(lift), math.sin(lift)))
            s = Vector((-math.sin(a), math.cos(a), 0))
            s.rotate(Quaternion(d, rnd.uniform(-.4, .4)))
            cards.add(top, d, s, rnd.uniform(2.5, 3.1), (1.35, 1.8)[lod], d + Vector((0, 0, .9)), .45, 1.0, .42, (5, 3)[lod])
        return [bark_mesh(parts, "b"), cards.build("l")]
    if kind == "pine":
        bough([Vector((0, 0, -.4)), Vector((0, 0, 1)), Vector((0, 0, H * .55)), Vector((0, 0, H * .97))], [R * 1.5, R, R * .6, .02], sides, parts)
        tiers = (24, 13)[lod]
        for k in range(tiers):
            t = k / (tiers - 1)
            z0 = H * (.13 + .83 * t)
            reach = (3.05 * (1 - t) ** .82 + .42) * rnd.uniform(.86, 1.08)
            m = (9, 6)[lod] if t < .7 else (6, 5)[lod]
            for i in range(m):
                a = math.tau * (i + rnd.uniform(-.3, .3)) / m + k * 1.31
                droop = -.42 + .85 * t + rnd.uniform(-.1, .1)
                d = Vector((math.cos(a), math.sin(a), droop)).normalized()
                z = z0 + rnd.uniform(-.5, .5) * H * .8 / tiers
                s = Vector((-math.sin(a), math.cos(a), 0)); s.rotate(Quaternion(d, rnd.uniform(-.35, .35)))
                root = Vector((0, 0, z)) + d * .05
                if lod == 0 and i % 2 == 0 and t < .8:
                    bough([root, root + d * reach * .75], [.035 * (1.2 - t), .008], 4, parts)
                cards.add(root, d, s, reach, reach * (.78, .98)[lod], d * .55 + Vector((0, 0, .75)), .28, .78 + .22 * t, .16)
        return [bark_mesh(parts, "b"), cards.build("l")]

    # Broadleaf trees: trunk, boughs, branches, and twigs at their ends.
    slim = kind == "poplar"
    lean = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)) * (.12 if slim else .38)
    n = 9
    pts = [Vector((math.sin(i * .9 + seed) * .07, math.cos(i * .8) * .07 - .07, H * .86 * i / (n - 1) - (.4 if i == 0 else 0))) + lean * (i / (n - 1)) ** 2 for i in range(n)]
    bough(pts, [R * ((1.65 if i == 0 else 1.12 if i == 1 else 1) * (1 - .86 * i / (n - 1))) + .012 for i in range(n)], sides, parts)
    at = lambda t: pts[min(int(t * (n - 1)), n - 2)].lerp(pts[min(int(t * (n - 1)), n - 2) + 1], t * (n - 1) % 1)
    low, spread = {"oak": (.27, 3.15), "birch": (.30, 1.75), "poplar": (.12, 1.05)}[kind]
    ends = []
    boughs = {"oak": 13, "birch": 14, "poplar": 20}[kind]
    for i in range(boughs):
        t = low + (.97 - low) * ((i + .5) / boughs) ** .9
        a = i * 2.39996 + rnd.uniform(-.35, .35)
        shape = math.sin(math.pi * min(.20 + (t - low) / (1 - low) * .74, 1)) ** .75
        L = spread * shape * rnd.uniform(.85, 1.12)
        rise = {"oak": .55, "birch": .75, "poplar": 2.1}[kind]
        p0 = at(t)
        d = Vector((math.cos(a), math.sin(a), rise * rnd.uniform(.8, 1.2)))
        p2 = p0 + Vector((d.x * L, d.y * L, d.z * L * .62))
        p1 = p0.lerp(p2, .5) + Vector((0, 0, -.10 * L))
        bough([p0, p1, p2], [R * .40 * (1 - t * .55), R * .22 * (1 - t * .5), .012], (6, 4)[lod], parts)
        subs = (5, 3)[lod] if kind == "oak" else (4, 2)[lod]
        for k in range(subs):
            u = .40 + .60 * (k + 1) / subs
            q = p0.lerp(p1, u * 2) if u < .5 else p1.lerp(p2, u * 2 - 1)
            e = (p2 - p0).normalized() * .55 + unit() * .85
            q2 = q + e.normalized() * L * rnd.uniform(.22, .42)
            if lod == 0:
                bough([q, q2], [R * .10, .007], 3, parts)
            ends.append(q2)
        ends.append(p2)
    ends += [pts[-1] + Vector((0, 0, H * .05)), pts[-1]]
    mid = Vector((lean.x * .5, lean.y * .5, H * (low + 1) * .53))
    half = Vector((spread * 1.18, spread * 1.18, H * (1 - low) * .56))
    per = {"oak": (9, 4), "birch": (8, 4), "poplar": (7, 4)}[kind][lod]
    size = {"oak": (1.42, 2.2), "birch": (1.15, 1.8), "poplar": (1.12, 1.7)}[kind][lod]
    for e in ends:
        for k in range(per):
            out = Vector(((e.x - mid.x) / half.x, (e.y - mid.y) / half.y, (e.z - mid.z) / half.z))
            d = (unit() + out * .9 + Vector((0, 0, -.55 if kind == "birch" else .10))).normalized()
            s = d.orthogonal().normalized(); s.rotate(Quaternion(d, rnd.uniform(0, math.tau)))
            z = size * rnd.uniform(.75, 1.15)
            p = e + unit() * .22 * size - d * z * .30
            deep = min(max(out.length * .85 + d.z * .16, .12), 1.0)
            cards.add(p, d, s, z, z * .95, out + d * .55 + Vector((0, 0, .25)), deep * .72, deep, .20)
    return [bark_mesh(parts, "b"), cards.build("l")]


def photo_materials(kind, tex):
    """Shows the plain leaf colour of shaders/foliage.gdshader; the game adds the light."""
    dark, light = KINDS[kind][2:]

    def glowing(name):
        t = bpy.data.materials[name].node_tree
        b = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value, b.inputs["Specular IOR Level"].default_value = (0, 0, 0, 1), 0
        b.inputs["Emission Strength"].default_value = 1
        return t, b
    t, b = glowing("leaves")
    im = t.nodes.new("ShaderNodeTexImage"); im.image = bpy.data.images.load(tex)
    sep = t.nodes.new("ShaderNodeSeparateColor")
    mix = t.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"
    vc = t.nodes.new("ShaderNodeVertexColor"); vc.layer_name = "AO"
    depth = t.nodes.new("ShaderNodeMath"); depth.operation = "MULTIPLY_ADD"
    depth.inputs[1].default_value, depth.inputs[2].default_value = .8, .35
    scale = t.nodes.new("ShaderNodeVectorMath"); scale.operation = "SCALE"
    ends = [i for i in mix.inputs if i.type == "RGBA"]
    ends[0].default_value, ends[1].default_value = (*dark, 1), (*light, 1)
    t.links.new(im.outputs[0], sep.inputs[0]); t.links.new(sep.outputs[1], mix.inputs[0])
    t.links.new(vc.outputs[0], depth.inputs[0])
    t.links.new(next(o for o in mix.outputs if o.type == "RGBA"), scale.inputs[0]); t.links.new(depth.outputs[0], scale.inputs["Scale"])
    t.links.new(scale.outputs[0], b.inputs["Emission Color"]); t.links.new(im.outputs[1], b.inputs["Alpha"])
    if "bark" in bpy.data.materials:
        glowing("bark")[1].inputs["Emission Color"].default_value = (.42, .40, .36, 1) if kind == "birch" else (.085, .060, .040, 1)


if __name__ == "__main__":
    root, *kinds = sys.argv[sys.argv.index("--") + 1:]
    for kind in kinds or KINDS:
        tex = os.path.join(root, "assets/textures/foliage/twig_%s.png" % kind)
        reset(); twig(kind); shoot(tex, (512, 512), 1.0, (0, 0, 0))
        H = KINDS[kind][0]
        for variant in range(2):
            objs = []
            reset()
            for lod in range(2):
                parts = grow(kind, lod, 11 + variant * 7)
                o = join(parts, "%s_%d_lod%d" % (kind, variant, lod))
                objs.append(o)
            export(objs, os.path.join(root, "assets/models/trees/%s_%d.glb" % (kind, variant)))
            photo_materials(kind, tex)
            objs[1].hide_render = True
            span = max(H * 1.06, .1)
            for o in objs:
                o.location = (0, 0, 0)
            shoot(os.path.join(root, "assets/textures/foliage/far_%s_%d.png" % (kind, variant)), (512, 512), span, (0, 0, span / 2 - .02 * H), (0, -1, 0), 32, 0, 0)
        print("DONE", kind)
