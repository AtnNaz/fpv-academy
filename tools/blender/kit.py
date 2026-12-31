"""Modelling helpers for the FPV Academy asset scripts (Blender 5.3, no add-ons).

Authoring space: metres, +X right, +Y forward, +Z up. glTF export turns that into
Godot's +X right, -Z forward, +Y up. Materials are only names here: Godot replaces
them with its own shaders, which need UVs in metres and ambient occlusion in the
vertex colour. Both are produced by finish().
"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

PREVIEW = {  # colours for preview renders: rgb, metallic, roughness
    "carbon": (.018, .019, .021, .1, .38), "accent": (.62, .025, .02, 0, .38), "metal_accent": (.52, .03, .02, .85, .26),
    "black": (.012, .012, .014, 0, .45), "rubber": (.02, .02, .022, 0, .8), "steel": (.55, .57, .6, .95, .28), "copper": (.72, .28, .1, .95, .32),
    "pcb": (.012, .05, .035, 0, .45), "gold": (.8, .55, .18, 1, .3), "label": (.85, .85, .82, 0, .5), "battery": (.025, .028, .035, 0, .4),
    "wire_red": (.5, .01, .01, 0, .4), "lens": (.004, .004, .012, .2, .04), "led": (1, .05, .02, 0, .4), "neon": (.9, .95, 1, 0, .3), "tank": (.75, .8, .82, 0, .15), "white": (.8, .8, .78, 0, .35), "blade": (.6, .02, .02, 0, .22)}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    c = PREVIEW.get(name, (.5, .5, .5, 0, .6))
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*c[:3], 1)
    b.inputs["Metallic"].default_value = c[3]
    b.inputs["Roughness"].default_value = c[4]
    return m


def link(obj, material=None, smooth=True):
    bpy.context.scene.collection.objects.link(obj)
    if material:
        obj.data.materials.clear()
        obj.data.materials.append(mat(material))
    if smooth and obj.type == "MESH":
        obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
    return obj


def mesh(name, verts, faces, material, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me), material, smooth)


def place(obj, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    m = Matrix.LocRotScale(Vector(loc), __import__("mathutils").Euler(rot), Vector(scale))
    obj.data.transform(m)
    if m.determinant() < 0:
        obj.data.flip_normals()
    return obj


def box(size, loc=(0, 0, 0), material="black", bevel=0.0, seg=2, rot=(0, 0, 0)):
    x, y, z = (s / 2 for s in size)
    v = [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z), (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]
    o = mesh("box", v, [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], material)
    if bevel:
        round_edges(o, bevel, seg)
    return place(o, loc, rot)


def round_edges(o, width, seg=2, angle=30):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(angle)]
    bmesh.ops.bevel(bm, geom=edges, offset=width, segments=seg, profile=.5, affect="EDGES", clamp_overlap=True)
    bm.to_mesh(o.data)
    bm.free()
    o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
    return o


def lathe(profile, loc=(0, 0, 0), material="black", sides=32, rot=(0, 0, 0), sweep=math.tau):
    """Turns [(radius, height), ...] about Z."""
    full = sweep > math.tau - 1e-6
    n = sides if full else sides + 1
    v, f, rows = [], [], []
    for r, h in profile:
        if r < 1e-7:
            rows.append([len(v)] * n)
            v.append((0, 0, h))
        else:
            rows.append(list(range(len(v), len(v) + n)))
            v += [(r * math.cos(sweep * i / sides), r * math.sin(sweep * i / sides), h) for i in range(n)]
    for a, b in zip(rows, rows[1:]):
        for i in range(sides):
            j = (i + 1) % n
            q = [a[i], a[j], b[j], b[i]]
            q = [k for i2, k in enumerate(q) if k not in q[:i2]]
            if len(q) > 2:
                f.append(q)
    return place(mesh("lathe", v, f, material), loc, rot)


def cyl(r, h, loc=(0, 0, 0), material="steel", sides=20, bevel=0.0, rot=(0, 0, 0)):
    b = min(bevel, r * .9, h * .45)
    p = [(0, 0), (r - b, 0), (r, b), (r, h - b), (r - b, h), (0, h)] if b else [(0, 0), (r, 0), (r, h), (0, h)]
    return lathe(p, loc, material, sides, rot)


def _curve_mesh(cu, material):
    tmp = bpy.data.objects.new("tmp", cu)
    bpy.context.scene.collection.objects.link(tmp)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(tmp)
    bpy.data.curves.remove(cu)
    return link(bpy.data.objects.new("curve", me), material)


def tube(points, r, material="black", res=3, smooth=True, taper=None, cyclic=False):
    """Round wire or pipe through points."""
    cu = bpy.data.curves.new("t", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = res
    cu.use_fill_caps = True
    cu.resolution_u = 5 if smooth else 1
    s = cu.splines.new("BEZIER" if smooth else "POLY")
    pts = s.bezier_points if smooth else s.points
    pts.add(len(points) - 1)
    for i, p in enumerate(points):
        if smooth:
            pts[i].co = p
            pts[i].handle_left_type = pts[i].handle_right_type = "AUTO"
        else:
            pts[i].co = (*p, 1)
        if taper:
            pts[i].radius = taper[i]
    s.use_cyclic_u = cyclic
    return _curve_mesh(cu, material)


def plate(outline, thickness, holes=(), loc=(0, 0, 0), material="carbon", chamfer=.0004, rot=(0, 0, 0)):
    """Flat part from a 2D outline with holes, lying in XY, chamfered like a CNC cut."""
    cu = bpy.data.curves.new("p", "CURVE")
    cu.dimensions = "2D"
    cu.fill_mode = "BOTH"
    cu.extrude = max(thickness / 2 - chamfer, 1e-5)
    cu.bevel_depth = chamfer
    cu.bevel_resolution = 0
    cu.offset = -chamfer
    for ring in [outline, *holes]:
        s = cu.splines.new("POLY")
        s.points.add(len(ring) - 1)
        for i, p in enumerate(ring):
            s.points[i].co = (p[0], p[1], 0, 1)
        s.use_cyclic_u = True
    return place(_curve_mesh(cu, material), loc, rot)


def text(body, size, loc, rot=(0, 0, 0), material="label", depth=.0001, align="CENTER"):
    cu = bpy.data.curves.new("x", "FONT")
    cu.body, cu.size, cu.extrude, cu.resolution_u = body, size, depth, 2
    cu.align_x, cu.align_y = align, "CENTER"
    return place(_curve_mesh(cu, material), loc, rot)


def circle(x, y, r, n=16, start=0.0):
    return [(x + r * math.cos(start + math.tau * i / n), y + r * math.sin(start + math.tau * i / n)) for i in range(n)]


def rounded(points, r, n=4):
    """Rounds the corners of a polygon."""
    out = []
    for i, p in enumerate(points):
        a, b, c = Vector(points[i - 1]), Vector(p), Vector(points[(i + 1) % len(points)])
        u, w = (a - b), (c - b)
        q = min(r, u.length * .45, w.length * .45)
        s, e = b + u.normalized() * q, b + w.normalized() * q
        for k in range(n + 1):
            t = k / n
            out.append(tuple((1 - t) ** 2 * s + 2 * t * (1 - t) * b + t * t * e))
    return out


def screw(loc, r=.0027, h=.0016, material="steel", down=False):
    """Button-head screw with a hex socket."""
    p = [(0, h * .35), (r * .42, h * .35), (r * .47, h), (r * .7, h * .97), (r * .93, h * .6), (r, h * .15), (r, 0)]
    o = lathe(p, material=material, sides=12)
    return place(o, loc, (math.pi, 0, 0) if down else (0, 0, 0))


def join(objs=None, name="model"):
    objs = [o for o in (objs or bpy.context.scene.objects) if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = name
    return o


def uv_box(o, scale=1.0):
    """Box-projected UVs in metres, V upright on walls."""
    me = o.data
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    uv = me.uv_layers.new(name="UVMap").data
    for p in me.polygons:
        n = p.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for li in p.loop_indices:
            c = me.vertices[me.loops[li].vertex_index].co
            u, v = ((c.y, c.z), (c.x, c.z), (c.x, c.y))[ax]
            uv[li].uv = (u * scale, -v * scale)   # glTF counts V downwards


def sharp(o, angle=38):
    """Hard edges above the angle, smooth shading elsewhere."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for e in bm.edges:
        e.smooth = not (len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(angle))
    bm.to_mesh(o.data)
    bm.free()
    o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))


def split_large(o, size):
    """Adds vertices on large faces, so baked shading has somewhere to live."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for _ in range(6):
        e = [e for e in bm.edges if e.calc_length() > size]
        if not e:
            break
        bmesh.ops.subdivide_edges(bm, edges=e, cuts=1, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(o.data)
    bm.free()


def gpu():
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    p = bpy.context.preferences.addons["cycles"].preferences
    try:
        p.compute_device_type = "METAL" if sys.platform == "darwin" else "OPTIX"
        p.get_devices()
        for d in p.devices:
            d.use = d.type != "CPU"
        s.cycles.device = "GPU"
    except TypeError:
        s.cycles.device = "CPU"
    return s


def bake_ao(o, distance, samples=48):
    """Ambient occlusion into the vertex colour."""
    s = gpu()
    s.cycles.samples = samples
    if s.world is None:
        s.world = bpy.data.worlds.new("w")
    s.world.light_settings.distance = distance
    me = o.data
    for a in list(me.color_attributes):
        me.color_attributes.remove(a)
    c = me.color_attributes.new("AO", "BYTE_COLOR", "CORNER")
    me.color_attributes.active_color = c
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    s.render.bake.target = "VERTEX_COLORS"
    bpy.ops.object.bake(type="AO")


def finish(o, distance, uv=True, angle=38, samples=48):
    if uv:
        uv_box(o)
    sharp(o, angle)
    bake_ao(o, distance, samples)
    return o


def export(objs, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    kw = dict(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_animations=False, export_yup=True)
    known = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    if "export_vertex_color" in known:
        kw["export_vertex_color"] = "ACTIVE"
    bpy.ops.export_scene.gltf(**kw)
    print("EXPORT %s  %d triangles  %.0f KB" % (os.path.basename(path), sum(len(p.vertices) - 2 for o in objs if o.type == "MESH" for p in o.data.polygons), os.path.getsize(path) / 1024))


def studio(path, target=(0, 0, 0), distance=.42, size=(960, 640), angle=(58, 35), samples=48, hide=()):
    """Preview render with soft studio light."""
    s = gpu()
    s.cycles.samples = samples
    s.cycles.use_denoising = True
    s.render.resolution_x, s.render.resolution_y = size
    if s.world is None:
        s.world = bpy.data.worlds.new("w")
    s.world.use_nodes = True
    bg = next(n for n in s.world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value, bg.inputs[1].default_value = (.35, .4, .48, 1), .55
    d = distance
    for loc, e, sz in [((-1, -1.1, 1.6), 9, 1.1), ((1.5, -.4, .9), 4, .7), ((.2, 1.6, 1.0), 6, .9)]:
        l = bpy.data.lights.new("l", "AREA")
        l.energy, l.size = e * d * d * 6, sz * d
        lo = bpy.data.objects.new("l", l)
        s.collection.objects.link(lo)
        lo.location = Vector(target) + Vector(loc) * d
        lo.rotation_euler = (Vector(target) - lo.location).to_track_quat("-Z", "Y").to_euler()
    a, b = map(math.radians, angle)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.lens, cam.data.clip_start = 60, d * .01
    s.collection.objects.link(cam)
    cam.location = Vector(target) + Vector((math.sin(a) * math.sin(b), -math.sin(a) * math.cos(b), math.cos(a))) * d * 1.9
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    s.camera = cam
    s.view_settings.view_transform = "AgX"
    s.render.filepath = path
    bpy.ops.render.render(write_still=True)
