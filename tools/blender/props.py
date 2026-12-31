"""Builds the objects that furnish the maps: vehicles, street and sports equipment,
cranes, boats, huts, rocks.
   Blender -b --factory-startup --python tools/blender/props.py -- <project folder> [preview folder] [name ...]
Every object stands on z = 0 and faces +Y. Material names are those of SurfaceLibrary;
"body" is replaced by the colour asked for in the game. Empties named box_* and cyl_*
become collision shapes, meshes named mesh_* become exact collision.
"""
import math
import os
import random
import re
import sys

sys.path.insert(0, os.path.dirname(__file__))
from kit import *  # noqa
from mathutils import Euler, noise

PROPS = {}
_solids = []


def prop(ao=1.5, split=2.0):
    def add(f):
        PROPS[f.__name__] = (f, ao, split)
        return f
    return add


def solid(size, loc, rot=(0, 0, 0), kind="box"):
    e = bpy.data.objects.new("%s_%d" % (kind, len(_solids)), None)
    bpy.context.scene.collection.objects.link(e)
    e.matrix_world = Matrix.LocRotScale(Vector(loc), Euler(rot), Vector(size))
    _solids.append(e)


def pillar(radius, height, loc=(0, 0, 0)):
    solid((radius * 2, radius * 2, height), (loc[0], loc[1], loc[2] + height / 2), kind="cyl")


def b(size, loc, material, bevel=0.0, rot=(0, 0, 0), hard=False, seg=2):
    if hard:
        solid(size, loc, rot)
    return box(size, loc, material, bevel, seg, rot)


def rod(p, q, r, material="steel_dark", sides=8, hard=False):
    p, q = Vector(p), Vector(q)
    d = q - p
    e = d.to_track_quat("Z", "Y").to_euler()
    if hard:
        solid((r * 1.8, r * 1.8, d.length), (p + q) / 2, e)
    return lathe([(0, 0), (r, 0), (r, d.length), (0, d.length)], p, material, sides, e)


def truss(p, q, w, bays, r, material, hard=True, up=(0, 0, 1), brace=.55):
    """Square lattice girder from p to q."""
    p, q = Vector(p), Vector(q)
    d = (q - p).normalized()
    u = Vector(up) if abs(d.dot(Vector(up))) < .9 else Vector((0, 1, 0))
    s = d.cross(u).normalized() * w / 2
    u = s.cross(d).normalized() * w / 2
    c = [s + u, s - u, -s - u, -s + u]
    for k in c:
        rod(p + k, q + k, r, material, 6)
    for i in range(bays):
        a, z = p.lerp(q, i / bays), p.lerp(q, (i + 1) / bays)
        for k in range(4):
            m, n = c[k], c[(k + 1) % 4]
            rod(a + m, z + n if i % 2 else z + n, r * brace, material, 4)
            rod(a + m, a + n, r * brace, material, 4)
    if hard:
        solid((w, w, (q - p).length), (p + q) / 2, d.to_track_quat("Z", "Y").to_euler())


def loft(rings, material, caps=True):
    n = len(rings[0])
    v = [p for r in rings for p in r]
    f = [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for i in range(len(rings) - 1) for k in range(n)]
    if caps:
        f += [tuple(range(n)), tuple(range(len(v) - n, len(v)))]
    return mesh("loft", v, f, material)


def section(y, w, z0, z1, power=5.0, n=28):
    """Rounded rectangle across the vehicle at y."""
    out = []
    for i in range(n):
        a = math.tau * i / n
        c, s = math.cos(a), math.sin(a)
        out.append((w * math.copysign(abs(c) ** (2 / power), c), y, (z0 + z1) / 2 + (z1 - z0) / 2 * math.copysign(abs(s) ** (2 / power), s)))
    return out


def face(o, direction):
    """Turns an open sheet so that it is seen from the given side."""
    if sum((p.normal * p.area for p in o.data.polygons), Vector()).dot(Vector(direction)) < 0:
        o.data.flip_normals()
    return o


def cut(o, cutter):
    m = o.modifiers.new("cut", "BOOLEAN")
    m.operation, m.object, m.solver = "DIFFERENCE", cutter, "EXACT"
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    o.modifiers.clear()
    o.data = me
    bpy.data.objects.remove(cutter)
    return o


def wheel(x, y, r, w, side):
    prof = [(r * .62, -w / 2), (r * .93, -w / 2), (r, -w * .32), (r, w * .32), (r * .93, w / 2), (r * .62, w / 2)]
    lathe(prof, (x, y, r), "rubber", 24, (0, math.pi / 2, 0))
    lathe([(0, w * .30), (r * .16, w * .32), (r * .20, w * .22), (r * .50, w * .30), (r * .62, w * .46), (r * .66, w * .46), (r * .66, -w * .4), (0, -w * .4)], (x, y, r), "steel", 20, (0, side * math.pi / 2, 0))
    for k in range(5):
        a = math.tau * k / 5
        cyl(r * .06, .02, (x + side * w * .27, y + math.cos(a) * r * .36, r + math.sin(a) * r * .36), "steel_dark", 6, rot=(0, side * math.pi / 2, 0))


# ---------------------------------------------------------------- vehicles

def _car(L, W, stations, cabin, roof, axles, r=.33):
    body = loft([section(*s) for s in stations], "body")
    for y in axles:
        cut(body, cyl(r * 1.22, W * 2.4, (-W * 1.2, y, r), "body", 28, rot=(0, math.pi / 2, 0)))
    loft([section(y, w, z0, z1, 6) for y, w, z0, z1 in cabin], "glass")
    loft([section(y, w, z0, z1, 6) for y, w, z0, z1 in roof], "body")
    y0, w0, _, z0 = cabin[0]
    yr, wr, _, zr = cabin[-1]
    a, z = roof[0], roof[-1]
    for s in (-1, 1):
        rod((s * w0 * .97, y0, z0 - .03), (s * a[1] * .97, a[0], a[3] - .05), .035, "body")
        rod((s * wr * .97, yr, zr - .03), (s * z[1] * .97, z[0], z[3] - .05), .05, "body")
        m = (a[0] + z[0]) / 2
        rod((s * W * .5 * .97, m, stations[3][3] - .04), (s * a[1], m, a[3] - .05), .035, "paint_dark")
        for y in axles:
            wheel(s * (W / 2 - .12), y, r, .22, s)
        b((.20, .12, .13), (s * (W / 2 + .06), y0 - .15, z0 + .02), "body", .04)
        b((.34, .10, .13), (s * W * .34, L / 2 - .10, .66), "lamp_light", .04)
        b((.34, .10, .15), (s * W * .34, -L / 2 + .09, .76), "plastic_red", .04)
        b((.02, .16, .025), (s * W * .5, m - .22, stations[3][3] - .16), "steel", .008)
        b((.012, .012, .5), (s * W * .497, m, .62), "paint_dark")
    b((W * .62, .06, .16), (0, L / 2 - .045, .44), "paint_dark", .02)
    b((.5, .03, .11), (0, L / 2 + .0, .44), "paint_white", .01)
    b((.5, .03, .11), (0, -L / 2 + .0, .56), "paint_white", .01)
    b((W * .8, L * .8, .16), (0, 0, .26), "paint_dark")
    solid((W, L, .72), (0, 0, .58))
    solid((W * .84, abs(cabin[0][0] - cabin[-1][0]) * .8, .52), (0, (cabin[0][0] + cabin[-1][0]) / 2, 1.18))


@prop(1.2, .5)
def car():
    _car(4.5, 1.8, [(2.25, .66, .34, .62), (2.12, .80, .24, .74), (1.5, .88, .20, .86), (.62, .90, .20, .96), (-.9, .90, .20, 1.0), (-1.75, .88, .20, 1.0), (-2.15, .82, .26, .96), (-2.25, .70, .36, .86)],
         [(.78, .76, .8, .97), (.05, .70, .8, 1.40), (-.85, .68, .8, 1.42), (-1.70, .72, .8, 1.02)],
         [(.10, .69, 1.36, 1.43), (-.35, .69, 1.36, 1.47), (-.90, .67, 1.36, 1.45)], (1.42, -1.38))


@prop(1.2, .5)
def suv():
    _car(4.6, 1.9, [(2.30, .72, .42, .80), (2.16, .86, .32, .94), (1.5, .93, .28, 1.04), (.8, .95, .28, 1.12), (-.9, .95, .28, 1.14), (-1.9, .94, .28, 1.14), (-2.2, .90, .34, 1.10), (-2.30, .82, .42, 1.0)],
         [(1.0, .82, .95, 1.12), (.35, .78, .95, 1.66), (-1.5, .76, .95, 1.68), (-2.18, .78, .95, 1.16)],
         [(.40, .77, 1.62, 1.69), (-.5, .77, 1.62, 1.74), (-1.62, .75, 1.62, 1.71)], (1.45, -1.42), .38)
    for s in (-1, 1):
        rod((s * .62, .2, 1.78), (s * .62, -1.4, 1.78), .02, "steel")


@prop(1.4, .7)
def van():
    body = loft([section(2.55, .82, .40, .95, 6), section(2.42, .94, .30, 1.12, 7), section(1.85, .98, .28, 1.45, 8), section(1.05, .99, .28, 2.32, 9), section(-2.4, .99, .28, 2.36, 10), section(-2.55, .95, .34, 2.28, 9)], "body")
    for y in (1.62, -1.55):
        cut(body, cyl(.44, 5, (-2.5, y, .36), "body", 28, rot=(0, math.pi / 2, 0)))
        for s in (-1, 1):
            wheel(s * .87, y, .36, .24, s)
    b((1.62, .04, .86), (0, 1.44, 1.74), "glass", .015, (-.75, 0, 0))
    for s in (-1, 1):
        b((.03, .85, .55), (s * .985, .72, 1.68), "glass", .012)
        b((.012, .012, 1.8), (s * .992, .2, 1.25), "paint_dark"); b((.012, .012, 1.8), (s * .992, -1.0, 1.25), "paint_dark")
        b((.02, 2.3, .03), (s * .995, -1.2, 1.35), "steel_dark")
        b((.22, .12, .28), (s * 1.10, 1.32, 1.40), "paint_dark", .04)
        b((.30, .10, .2), (s * .68, 2.46, .86), "lamp_light", .04); b((.12, .06, .5), (s * .88, -2.54, 1.1), "plastic_red", .02)
        b((.7, .03, .6), (s * .40, -2.555, 1.82), "glass", .012)
    b((1.9, .14, .2), (0, 2.52, .42), "paint_dark", .05); b((1.8, .14, .2), (0, -2.56, .42), "paint_dark", .05)
    b((1.6, 4.4, .16), (0, 0, .34), "paint_dark"); b((.5, .02, .11), (0, 2.6, .44), "paint_white", .005)
    solid((1.98, 3.6, 2.05), (0, -.75, 1.32)); solid((1.9, 1.5, .9), (0, 1.8, .85))


@prop(1.6, .9)
def bus():
    L, W, H = 11.6, 2.5, 3.05
    body = loft([section(L / 2, 1.14, .5, H - .25, 9), section(L / 2 - .25, 1.24, .34, H - .06, 11), section(-L / 2 + .2, 1.24, .34, H - .06, 11), section(-L / 2, 1.16, .5, H - .2, 9)], "body")
    for y in (3.35, -2.9):
        cut(body, cyl(.60, 6, (-3, y, .5), "body", 28, rot=(0, math.pi / 2, 0)))
        for s in (-1, 1):
            wheel(s * 1.08, y, .5, .30, s)
    for s in (-1, 1):
        for i in range(7):
            b((.03, 1.38, .95), (s * 1.243, 4.35 - i * 1.48, 1.92), "glass", .02)
        b((.02, L - .8, .16), (s * 1.246, 0, 1.15), "paint_white")
        b((.34, .08, .2), (s * .84, L / 2 - .02, .82), "lamp_light", .04); b((.16, .06, .5), (s * 1.0, -L / 2, 1.2), "plastic_red", .02)
        b((.16, .16, .42), (s * 1.38, L / 2 - .1, 2.2), "paint_dark", .04); rod((s * 1.2, L / 2 - .2, 2.6), (s * 1.38, L / 2 - .1, 2.4), .02)
    for y in (4.75, -.35):
        b((.05, 1.15, 2.15), (1.245, y, 1.45), "glass", .02); b((.06, .05, 2.2), (1.25, y, 1.45), "paint_dark")
    b((2.0, .05, 1.35), (0, L / 2 - .005, 1.72), "glass", .03); b((1.7, .06, .26), (0, L / 2 - .02, 2.68), "paint_dark", .02); b((1.4, .07, .14), (0, L / 2 - .015, 2.68), "sign_light", .01)
    b((1.9, .05, .8), (0, -L / 2 + .002, 2.1), "glass", .03); b((1.6, 2.4, .22), (0, -1.5, H + .04), "paint_white", .06); b((1.3, 1.4, .18), (0, 2.6, H + .02), "paint_white", .06)
    b((2.1, L - .8, .2), (0, 0, .44), "paint_dark")
    solid((W, L, H - .35), (0, 0, (H + .35) / 2))


@prop(1.6, .9)
def truck():
    cab = loft([section(6.2, 1.16, .55, 2.75, 10), section(6.05, 1.24, .48, 2.95, 12), section(4.35, 1.24, .48, 3.1, 12), section(4.25, 1.2, .5, 3.05, 12)], "body")
    cut(cab, cyl(.64, 6, (-3, 5.2, .52), "body", 28, rot=(0, math.pi / 2, 0)))
    b((2.2, .06, 1.0), (0, 6.18, 2.1), "glass", .03)
    b((1.7, .08, .5), (0, 6.2, 1.15), "paint_dark", .03)
    for k in range(4):
        b((1.6, .05, .03), (0, 6.25, 1.0 + k * .1), "steel")
    loft([section(5.9, .9, 2.9, 2.98, 5), section(5.2, 1.0, 2.9, 3.3, 5), section(4.35, 1.1, 2.9, 3.75, 6)], "body")
    for s in (-1, 1):
        b((.04, .95, .75), (s * 1.24, 5.3, 2.1), "glass", .02); b((.36, .08, .2), (s * .85, 6.2, .82), "lamp_light", .03)
        b((.14, .2, .6), (s * 1.42, 5.95, 2.1), "paint_dark", .04); cyl(.09, 2.3, (s * 1.05, 4.05, 1.0), "steel", 14)
        b((.5, .9, .5), (s * .95, 3.6, .75), "steel", .05)
        for y in (5.2, 2.7, 1.45, -3.6, -4.75, -5.9):
            wheel(s * 1.05, y, .52, .34, s)
        b((.1, 9.6, .22), (s * .45, .2, .98), "steel_dark")
        for k in range(3):
            b((.05, .8, .5), (s * 1.23, 2.2 - k * 2.2, .72), "paint_white", .02)
    b((2.5, 10.4, 2.7), (0, -1.6, 2.62), "trailer", .04)
    for i in range(14):
        for s in (-1, 1):
            b((.03, .05, 2.6), (s * 1.26, 3.2 - i * .74, 2.62), "steel")
    b((2.44, .06, .12), (0, -6.82, 1.2), "paint_red"); b((.03, .05, 2.5), (0, -6.82, 2.62), "steel_dark")
    for s in (-1, 1):
        rod((s * .5, -6.84, 1.35), (s * .5, -6.84, 3.9), .02, "steel"); b((.3, .06, .14), (s * .95, -6.82, .95), "plastic_red", .02)
    solid((2.5, 10.4, 2.8), (0, -1.6, 2.6)); solid((2.5, 2.0, 2.6), (0, 5.2, 1.8)); solid((2.2, 9, .8), (0, -1.5, .7))


@prop(1, .5)
def forklift():
    b((1.05, 1.5, .55), (0, -.3, .62), "body", .08); b((1.0, .5, .8), (0, -1.0, .85), "paint_dark", .12)
    b((.55, .5, .12), (0, -.3, .98), "paint_dark", .05); b((.5, .1, .55), (0, -.6, 1.25), "paint_dark", .05, (.15, 0, 0))
    rod((0, .25, .9), (0, .05, 1.35), .025); tube([(math.cos(a) * .17, .05 + math.sin(a) * .06, 1.36 + math.sin(a) * .14) for a in [math.tau * i / 10 for i in range(10)]], .018, "paint_dark", 2, True, None, True)
    for s in (-1, 1):
        rod((s * .45, .40, .8), (s * .43, .15, 2.1), .03); rod((s * .45, -.95, 1.1), (s * .43, -.75, 2.1), .03)
        wheel(s * .5, .45, .30, .22, s); wheel(s * .46, -.95, .24, .18, s)
        b((.09, .12, 2.5), (s * .34, .72, 1.35), "steel_dark", .01); b((.13, 1.15, .05), (s * .27, 1.42, .1), "steel", .01); b((.13, .05, .6), (s * .27, .86, .38), "steel", .01)
    b((.9, 1.0, .05), (0, -.3, 2.12), "paint_dark", .02)
    for k in range(5):
        b((.76, .08, .05), (0, .74, .4 + k * .52), "steel_dark")
    rod((0, .72, .2), (0, .72, 2.4), .05, "steel")
    solid((1.05, 2.0, 1.1), (0, -.25, .6)); solid((.95, 1.1, .1), (0, -.3, 2.12)); solid((.8, .15, 2.5), (0, .72, 1.35))


# ---------------------------------------------------------------- freight and industry

def _container(open_ends):
    L, W, H = 6.06, 2.44, 2.59
    # Real trapezoid corrugation: 36 waves on each long side.
    def wall(length, z0, z1, waves, depth):
        pts = []
        p = length / waves
        for i in range(waves):
            for u, d in ((0, 0), (.25, 0), (.38, 1), (.75, 1), (.88, 0)):
                pts.append((-length / 2 + (i + u) * p, -d * depth))
        pts.append((length / 2, 0))
        v = [(x, y, z) for x, y in pts for z in (z0, z1)]
        return v, [(i * 2, i * 2 + 2, i * 2 + 3, i * 2 + 1) for i in range(len(pts) - 1)]
    for s in (-1, 1):
        for inner in (0, 1):
            v, f = wall(L - .3, .15, H - .12, 22, .036)
            face(place(mesh("side", v, f, "body", False), (s * (W / 2 - .01 - inner * .012), 0, 0), (0, 0, s * math.pi / 2)), (-s if inner else s, 0, 0))
        solid((.08, L, H), (s * (W / 2 - .04), 0, H / 2))
        b((.12, L - .3, .15), (s * (W / 2 - .06), 0, .075), "body", .01); b((.09, L - .3, .11), (s * (W / 2 - .045), 0, H - .055), "body", .01)
        for e in (-1, 1):
            b((.17, .15, H - .2), (s * (W / 2 - .085), e * (L / 2 - .075), H / 2), "body", .015)
            for z in (.06, H - .06):
                b((.18, .18, .12), (s * (W / 2 - .09), e * (L / 2 - .09), z), "steel_dark", .012)
    for e in (-1, 1):
        b((W - .3, .12, .16), (0, e * (L / 2 - .06), .08), "body", .01); b((W - .3, .12, .12), (0, e * (L / 2 - .06), H - .06), "body", .01)
    b((W - .15, L - .2, .05), (0, 0, H - .06), "body"); b((W - .15, L - .2, .05), (0, 0, .15), "wood_dark")
    solid((W, L, .08), (0, 0, H - .06)); solid((W, L, .16), (0, 0, .08))
    if not open_ends:
        for e in (-1, 1):
            solid((W, .08, H), (0, e * (L / 2 - .05), H / 2))
        v, f = wall(W - .32, .15, H - .12, 9, .036)
        face(place(mesh("end", v, f, "body", False), (0, -L / 2 + .02, 0)), (0, -1, 0))
        for s in (-1, 1):
            b((W / 2 - .19, .05, H - .3), (s * (W / 4 - .08), L / 2 - .04, H / 2), "body", .01)
            for x in (.28, .82):
                rod((s * x, L / 2, .1), (s * x, L / 2, H - .1), .018, "steel"); b((.16, .03, .05), (s * (x - .08), L / 2 + .02, 1.15), "steel", .008)
            for z in (.5, 1.3, 2.1):
                b((.12, .04, .1), (s * (W / 2 - .2), L / 2 - .01, z), "steel_dark", .01)
        b((.5, .01, .35), (.45, L / 2 - .008, 2.0), "paint_white")


@prop(1.2, .8)
def container():
    _container(False)


@prop(1.6, .8)
def container_open():
    _container(True)


@prop(1.2, 1.2)
def pallet_boxes():
    for i in range(5):
        b((1.2, .1, .03), (0, -.38 + i * .19, .13), "wood_light")
    for y in (-.36, 0, .36):
        b((1.2, .1, .1), (0, y, .06), "wood_dark")
    for x in (-.31, .31):
        for y in (-.2, .2):
            for z in (0, 1):
                b((.58, .38, .42), (x, y, .36 + z * .43), "cardboard", .012); b((.06, .385, .425), (x, y, .36 + z * .43), "wood_light", .0)
    solid((1.2, .95, 1.05), (0, 0, .5))


@prop(5, 3)
def tower_crane():
    H = 38
    b((5, 5, 1.2), (0, 0, .6), "concrete", .08, hard=True)
    truss((0, 0, 1), (0, 0, H), 1.7, 20, .09, "paint_yellow")
    cyl(1.3, .7, (0, 0, H), "steel_dark", 24); b((1.7, 2.0, 2.0), (1.6, 1.0, H + .4), "paint_white", .08, hard=True); b((1.5, .06, 1.1), (1.6, 2.02, H + .7), "glass", .03); b((.06, 1.5, 1.1), (2.46, 1.0, H + .7), "glass", .03)
    truss((0, 0, H + .6), (0, 0, H + 7), 1.2, 4, .07, "paint_yellow")
    truss((0, 1, H + 1.6), (0, 38, H + 1.6), 1.3, 22, .06, "paint_yellow")
    truss((0, -1, H + 1.6), (0, -13, H + 1.6), 1.3, 7, .06, "paint_yellow")
    for k in range(3):
        b((1.5, 1.0, 2.6), (0, -10.5 - k * 1.05, H + .3), "concrete", .06, hard=True)
    for y in (18, 33):
        rod((0, 0, H + 7), (0, y, H + 2.2), .04)
    rod((0, 0, H + 7), (0, -11, H + 2.2), .04)
    b((1.1, 1.4, .4), (0, 24, H + .8), "steel_dark", .04)
    for s in (-1, 1):
        rod((s * .2, 24, H + .8), (s * .2, 24, 19), .025)
    b((.7, .5, .9), (0, 24, 18.6), "paint_red", .06); tube([(0, 24, 18.2), (0, 24, 17.8), (.22, 24, 17.55), (0, 24, 17.3), (-.2, 24, 17.5)], .06, "steel_dark")
    solid((.6, .4, 20), (0, 24, 28.5))


@prop(6, 4)
def harbour_crane():
    """Ship-to-shore crane: boom towards +Y."""
    W, D, H = 16, 14, 26
    for x in (-W / 2, W / 2):
        for y in (-D / 2, D / 2):
            b((1.0, 1.0, H), (x, y, H / 2 + 1.2), "body", .06, hard=True)
            b((1.4, 3.6, .8), (x, y, 1.1), "paint_dark", .08, hard=True)
            for k in (-1.2, -.4, .4, 1.2):
                cyl(.36, .3, (x - .15, y + k, .36), "steel", 16, rot=(0, math.pi / 2, 0))
        b((.8, D, .9), (x, 0, 10), "body", .05, hard=True); b((.9, D + 1, 1.0), (x, 0, H + 1), "body", .05, hard=True)
        rod((x, -D / 2, 10.4), (x, D / 2, H + .6), .3, "body", 10, True)
    for y in (-D / 2, D / 2):
        b((W, .9, 1.1), (0, y, H + 1), "body", .05, hard=True)
    b((W, .8, .9), (0, -D / 2, 10), "body", .05, hard=True)
    for x in (-1.9, 1.9):
        b((.7, 62, 1.3), (x, 11, H + 2.2), "body", .05, hard=True)
        rod((x, D / 2, H + 14), (x, 40, H + 2.8), .12, "steel_dark", 6); rod((x, D / 2, H + 14), (x, 24, H + 2.8), .12, "steel_dark", 6); rod((x, D / 2, H + 14), (x, -18, H + 2.8), .12, "steel_dark", 6)
        b((.7, .7, 13), (x, D / 2, H + 8), "body", .05, hard=True)
    for i in range(12):
        b((3.2, .3, .3), (0, -18 + i * 5.2, H + 2.2), "body")
    b((4.6, .6, .7), (0, D / 2, H + 14.2), "body", .05)
    b((5, 7, 3.4), (0, -13, H + 4.6), "paint_white", .1, hard=True); b((2.2, 2.2, 2.0), (0, 20, H + .6), "paint_white", .08, hard=True); b((2.0, .06, 1.3), (0, 21.12, H + .5), "glass", .03)
    b((3.4, 2.4, .7), (0, 23.5, H + 1.6), "steel_dark", .05)
    for x in (-1.1, 1.1):
        for y in (22.8, 24.2):
            rod((x, y, H + 1.4), (x, y, 14.2), .03)
    b((6.0, 2.3, .35), (0, 23.5, 14), "paint_yellow", .04, hard=True)


# ---------------------------------------------------------------- street

@prop(2, 1.5)
def street_lamp():
    lathe([(.0, 0), (.20, 0), (.20, .08), (.11, .16), (.10, 1.1), (.06, 7.4), (0, 7.4)], material="steel_dark", sides=14)
    tube([(0, 0, 7.3), (0, .35, 7.75), (0, 1.5, 7.95)], .045, "steel_dark")
    b((.28, .75, .09), (0, 1.75, 7.95), "steel_dark", .03); b((.2, .58, .02), (0, 1.75, 7.895), "lamp_light")
    pillar(.1, 7.6); solid((.2, 1.9, .2), (0, 1.0, 7.9))


@prop(1, 1)
def traffic_light():
    lathe([(0, 0), (.16, 0), (.16, .1), (.075, .18), (.065, 5.6), (0, 5.6)], material="steel_dark", sides=12)
    rod((0, 0, 5.4), (0, 3.6, 5.7), .05)
    for y, z in ((3.3, 5.35), (0.2, 3.1)):
        b((.24, .32, .95), (0, y, z), "paint_dark", .04); b((.03, .5, 1.15), (.0, y, z), "paint_dark", .05)
        for k, m in enumerate(("led_red", "plastic_yellow", "signal_green")):
            lathe([(0, .02), (.09, .0), (.10, 0)], (.125, y, z + .3 - k * .3), m, 16, (0, math.pi / 2, 0)); lathe([(.115, 0), (.115, .13)], (.12, y, z + .3 - k * .3), "paint_dark", 12, (0, math.pi / 2, 0), math.pi)
    pillar(.08, 5.6); solid((.12, 3.6, .15), (0, 1.8, 5.55)); solid((.3, .4, 1.0), (0, 3.3, 5.35))


@prop(.8, .6)
def bench():
    for i in range(5):
        b((1.8, .085, .035), (0, -.17 + i * .1, .46), "wood_light", .008)
    for i in range(4):
        b((1.8, .03, .085), (0, -.27 - i * .02, .57 + i * .105), "wood_light", .008, (.17, 0, 0))
    for s in (-.72, .72):
        tube([(s, .22, 0), (s, .24, .3), (s, .2, .43), (s, -.2, .43), (s, -.33, .93)], .025, "steel_dark"); tube([(s, -.2, .43), (s, -.28, 0)], .025, "steel_dark")
    solid((1.8, .55, .48), (0, 0, .24)); solid((1.8, .12, .5), (0, -.3, .72), (.17, 0, 0))


@prop(.6, .5)
def litter_bin():
    lathe([(0, .08), (.21, .08), (.24, .1), (.27, .85), (.28, .87), (.25, .9), (.23, .86), (.21, .3), (0, .3)], material="paint_dark", sides=20)
    for k in range(20):
        a = math.tau * k / 20
        rod((math.cos(a) * .25, math.sin(a) * .25, .12), (math.cos(a) * .283, math.sin(a) * .283, .84), .008, "steel", 5)
    lathe([(.0, 0), (.17, 0), (.17, .08), (0, .08)], material="concrete", sides=16)
    pillar(.28, .9)


@prop(.5, .4)
def cone():
    b((.42, .42, .035), (0, 0, .018), "paint_dark", .012); lathe([(.16, .03), (.125, .25)], material="plastic_orange", sides=20); lathe([(.126, .25), (.095, .43)], material="plastic_white", sides=20); lathe([(.095, .43), (.04, .74), (.03, .75), (0, .75)], material="plastic_orange", sides=20)
    pillar(.13, .7)


@prop(1, .8)
def barrier():
    v = [(-1.5, -.3, 0), (-1.5, .3, 0), (-1.5, .28, .12), (-1.5, .12, .35), (-1.5, .09, .85), (-1.5, -.09, .85), (-1.5, -.12, .35), (-1.5, -.28, .12)]
    loft([[(s * x, y, z) for x, y, z in v] for s in (1, -1)], "body")
    for s in (-1, 1):
        for x in (-.9, 0, .9):
            b((.28, .04, .09), (x, s * .29, .05), "paint_dark", .01)
    solid((3, .5, .35), (0, 0, .17)); solid((3, .2, .55), (0, 0, .58))


@prop(1.5, 1)
def bus_stop():
    for x in (-1.9, 1.9):
        for y in (-.6, .6):
            b((.08, .08, 2.45), (x, y, 1.22), "steel_dark", .01, hard=True)
        b((.02, 1.1, 1.8), (x, 0, 1.25), "glass", hard=True)
    b((4.3, 1.7, .1), (0, .05, 2.5), "steel_dark", .03, hard=True); b((4.35, .05, .2), (0, .9, 2.5), "paint_red", .02)
    for x in (-1.25, 0, 1.25):
        b((1.2, .02, 1.8), (x, -.6, 1.25), "glass")
    solid((3.8, .06, 1.9), (0, -.6, 1.3)); b((2.6, .38, .05), (-.4, -.32, .47), "wood_light", .01, hard=True); b((.05, .3, .45), (-1.5, -.32, .23), "steel_dark"); b((.05, .3, .45), (.7, -.32, .23), "steel_dark")
    rod((2.5, .5, 0), (2.5, .5, 2.9), .035, "steel", 8, True); b((.04, .5, .5), (2.5, .5, 2.75), "plastic_blue", .02)


@prop(2, 2)
def billboard():
    for x in (-3, 3):
        b((.3, .3, 5), (x, 0, 2.5), "steel_dark", .02, hard=True); rod((x, 0, 4.8), (x, -1.8, 0), .07)
    b((9, .3, 4), (0, .1, 6.8), "steel_dark", .03, hard=True); b((8.7, .06, 3.7), (0, .27, 6.8), "paint_white", .02); b((8.7, .02, 1.0), (0, .31, 5.45), "paint_red")
    t = text("FPV AKADEMİ", 1.15, (0, .32, 7.3), (math.pi / 2, 0, math.pi), "paint_dark", .01); text("UÇMAYI ÖĞREN", .55, (0, .33, 5.45), (math.pi / 2, 0, math.pi), "paint_white", .01)
    for x in (-3, 0, 3):
        rod((x, .3, 8.9), (x, 1.3, 9.2), .03); b((.5, .25, .15), (x, 1.35, 9.15), "lamp_light", .03)
    b((9, .7, .06), (0, -.4, 4.72), "steel_dark")


@prop(1, 1)
def roof_unit():
    b((2.2, 1.4, 1.1), (0, 0, .7), "paint_grey", .04, hard=True)
    for x in (-.52, .52):
        lathe([(.44, 0), (.46, .08), (.40, .08), (.38, .0), (0, -.02)], (x, 0, 1.25), "steel_dark", 24)
        for k in range(5):
            b((.38, .1, .015), (x + math.cos(k * 1.257) * .19, math.sin(k * 1.257) * .19, 1.27), "steel", rot=(.3, 0, k * 1.257))
    for i in range(9):
        b((1.9, .03, .06), (0, .71, .3 + i * .1), "steel_dark", rot=(.5, 0, 0))
    for x in (-.9, .9):
        b((.12, 1.4, .16), (x, 0, .08), "steel_dark")


# ---------------------------------------------------------------- sport

@prop(3, 1.5)
def grandstand():
    """12 m wide, nine rows, roofed; spectators look towards +Y."""
    rnd = random.Random(2)
    for r in range(9):
        y, z = -r * .82, .45 + r * .44
        b((12, .84, .12), (0, y, z), "concrete"); b((12, .06, .44), (0, y + .40, z - .22), "concrete")
        for i in range(22):
            if i in (10, 11):
                continue
            m = "plastic_red" if (i * 7 + r * 3) % 11 else "plastic_white"
            x = -5.55 + i * .528
            b((.44, .40, .05), (x, y + .02, z + .36), m, .015, seg=1); b((.44, .05, .38), (x, y - .2, z + .56), m, .015, (.15, 0, 0), seg=1); b((.08, .2, .3), (x, y, z + .2), "steel_dark")
        solid((12, .84, .44 + (.35 if r else 0)), (0, y, z - .16 + (.18 if r else 0)))
        if r:
            b((1.0, .4, .22), (0, y + .55, z - .3), "concrete")
    for x in (-6, -2, 2, 6):
        b((.3, .3, 9.6), (x, -7.3, 4.8), "steel_dark", .02, hard=True)
        rod((x, -7.3, 9.5), (x, 1.2, 8.4), .11, "paint_white", 8); rod((x, -7.3, 6.6), (x, -2.4, 8.7), .08, "paint_white", 8)
    b((12.6, 9, .1), (0, -3.0, 9.05), "container_grey", 0, (-.129, 0, 0), True); b((12.6, .12, .5), (0, 1.45, 8.4), "paint_red", .02)
    b((12, .15, 4), (0, -7.2, 2.0), "block_wall", 0, hard=True)
    for s in (-1, 1):
        rod((s * 6, .5, 1.3), (s * 6, -7.2, 5.2), .03, "steel"); b((.1, 7.2, .2), (s * 6.05, -3.4, 2.4), "steel_dark", 0, (-.49, 0, 0))
    for x in (-6, -3, 0, 3, 6):
        rod((x, .55, 0), (x, .55, 1.25), .025, "steel")
    rod((-6, .55, 1.25), (6, .55, 1.25), .03, "steel"); rod((-6, .55, .85), (6, .55, .85), .02, "steel")


@prop(3, 3)
def flood_tower():
    b((2.2, 2.2, .7), (0, 0, .35), "concrete", .05, hard=True)
    truss((0, 0, .6), (0, 0, 21), .95, 13, .06, "steel")
    b((5.4, .16, 3.0), (0, .55, 22), "steel_dark", .03, (.42, 0, 0), True)
    for i in range(5):
        for k in range(3):
            o = lathe([(0, .16), (.40, .16), (.44, .10), (.44, -.12), (0, -.12)], (0, 0, 0), "steel_dark", 18); p = lathe([(0, .165), (.38, .165)], (0, 0, 0), "flood_light", 18)
            for q in (o, p):
                place(q, (-2.1 + i * 1.05, .82 + (1 - k) * -.41 * 0 + (k - 1) * -.40, 22 + (k - 1) * .92), (-math.pi / 2 - .42 + .84 * 0, 0, 0))
    b((3.0, 1.0, .06), (0, -.4, 20), "steel_dark"); rod((-1.5, -.9, 21), (1.5, -.9, 21), .025, "paint_yellow")


@prop(1.5, 1)
def goal():
    W, H, D = 5.0, 2.1, 1.5
    for s in (-1, 1):
        rod((s * W / 2, 0, 0), (s * W / 2, 0, H), .06, "paint_white", 12, True); tube([(s * W / 2, 0, H), (s * W / 2, -.7, H), (s * W / 2, -D, .05)], .025, "steel", 2, False); rod((s * W / 2, 0, .03), (s * W / 2, -D, .03), .025, "steel")
        for k in range(1, 5):
            rod((s * W / 2, -k * .3, .02), (s * W / 2, -min(k * .3, .7) if k < 3 else -k * .3, H if k < 3 else H * (1 - (k * .3 - .7) / .8)), .005, "net", 3)
        solid((.03, D * .8, H * .8), (s * W / 2, -D * .4, H * .4))
    rod((-W / 2, 0, H), (W / 2, 0, H), .06, "paint_white", 12, True); rod((-W / 2, -D, .03), (W / 2, -D, .03), .025, "steel")
    for i in range(26):
        x = -W / 2 + i * W / 25
        tube([(x, 0, H), (x, -.7, H), (x, -D, .05)], .005, "net", 0, False)
    for i in range(10):
        z = .1 + i * .22
        y = -D + (z / H) * .8
        rod((-W / 2, y, z), (W / 2, y, z), .005, "net", 3)
    for i in range(4):
        rod((-W / 2, -i * .22, H), (W / 2, -i * .22, H), .005, "net", 3)
    solid((W, .05, 2.25), (0, -1.1, H / 2), (-.365, 0, 0)); solid((W, .7, .03), (0, -.35, H))


@prop(1.5, 1)
def basket():
    tube([(0, -1.2, 0), (0, -1.2, 2.6), (0, -.9, 3.2), (0, -.1, 3.35)], .09, "steel_dark"); b((1.0, 1.0, .12), (0, -1.2, .06), "steel_dark", .02); b((.4, .4, 1.7), (0, -1.2, .95), "foam_red", .05, hard=True)
    b((1.8, .05, 1.05), (0, 0, 3.4), "paint_white", .012, hard=True); b((.62, .01, .47), (0, .03, 3.25), "paint_red"); b((.54, .012, .39), (0, .031, 3.25), "paint_white")
    ring = [(math.cos(math.tau * i / 20) * .23, .30 + math.sin(math.tau * i / 20) * .23, 3.05) for i in range(20)]
    tube(ring, .012, "plastic_orange", 2, True, None, True)
    for i in range(12):
        a = math.tau * i / 12
        tube([(math.cos(a) * .23, .30 + math.sin(a) * .23, 3.04), (math.cos(a + .35) * .16, .30 + math.sin(a + .35) * .16, 2.8), (math.cos(a) * .12, .30 + math.sin(a) * .12, 2.6)], .004, "net", 1, False)
        tube([(math.cos(a) * .23, .30 + math.sin(a) * .23, 3.04), (math.cos(a - .35) * .16, .30 + math.sin(a - .35) * .16, 2.8), (math.cos(a) * .12, .30 + math.sin(a) * .12, 2.6)], .004, "net", 1, False)
    pillar(.1, 3.0, (0, -1.2, 0)); solid((.15, 1.2, .15), (0, -.6, 3.3)); solid((.5, .5, .06), (0, .3, 3.05))


# ---------------------------------------------------------------- mountain

@prop(2, 1.5)
def lift_pylon():
    H = 13
    lathe([(0, 0), (.75, 0), (.75, .35), (.42, .4), (.26, H), (0, H)], material="steel", sides=20)
    b((4.6, .36, .36), (0, 0, H), "steel", .04, hard=True)
    for s in (-1, 1):
        b((.1, 2.6, .2), (s * 2.1, 0, H - .32), "steel_dark", .02)
        for k in range(6):
            cyl(.19, .1, (s * 2.1 - .05, -1.1 + k * .44, H - .5), "rubber", 16, rot=(0, math.pi / 2, 0))
        rod((s * 1.7, -1.3, H + .2), (s * 2.6, -1.3, H + .2), .025, "paint_yellow"); rod((s * 1.7, 1.3, H + .2), (s * 2.6, 1.3, H + .2), .025, "paint_yellow"); b((.9, 2.6, .04), (s * 2.15, 0, H - .1), "steel_dark")
    for k in range(32):
        rod((-.18, .42 - k * .004, .8 + k * .38), (.18, .42 - k * .004, .8 + k * .38), .014, "steel_dark", 5)
    rod((-.18, .43, .6), (-.18, .28, H), .018, "steel_dark", 5); rod((.18, .43, .6), (.18, .28, H), .018, "steel_dark", 5)
    pillar(.38, H); solid((1.0, 2.6, .5), (2.1, 0, H - .3)); solid((1.0, 2.6, .5), (-2.1, 0, H - .3))


@prop(1.2, .6)
def gondola():
    """Hangs from the rope at z = 0."""
    tube([(0, 0, .05), (.28, 0, -.4), (.28, 0, -1.4), (0, 0, -1.75)], .05, "steel_dark"); b((.12, .6, .16), (0, 0, .0), "steel_dark", .03)
    loft([section(y, w, -3.95 + d, -1.75 - d, 6) for y, w, d in ((.98, .60, .35), (.90, .80, .12), (.6, .86, .02), (-.6, .86, .02), (-.90, .80, .12), (-.98, .60, .35))], "body")
    for s in (-1, 1):
        b((.05, 1.55, 1.05), (s * .845, 0, -2.62), "glass", .02); b((1.3, .05, .95), (0, s * .955, -2.62), "glass", .02); b((.06, .03, 1.95), (s * .86, 0, -2.85), "paint_dark")
        b((.12, 1.2, .5), (s * .93, 0, -3.55), "steel", .03)
    b((1.2, 1.3, .06), (0, 0, -1.73), "paint_white", .02); solid((1.75, 1.95, 2.2), (0, 0, -2.85)); solid((.4, .4, 1.8), (.15, 0, -.9))


@prop(2.5, 1.2)
def chalet():
    W, D, E = 9.0, 7.5, 3.4
    b((W + .5, D + .5, 1.0), (0, 0, .1), "rock", .05, hard=True)
    for i in range(12):
        z = .72 + i * .25
        for s in (-1, 1):
            rod((-W / 2 - .35, s * D / 2, z), (W / 2 + .35, s * D / 2, z), .135, "wood_dark", 10); rod((s * W / 2, -D / 2 - .35, z + .12), (s * W / 2, D / 2 + .35, z + .12), .135, "wood_dark", 10)
    solid((W, D, 3.2), (0, 0, 2.1))
    peak = 7.4
    for s in (-1, 1):
        for i in range(12):
            w = D * (1 - i / 12)
            b((.16, w, .3), (s * W / 2, 0, 3.75 + i * .30), "wood_light")
    a = math.atan2(peak - E, D / 2)
    run = (D / 2 + 1.1) / math.cos(a)
    for s in (-1, 1):
        c = (0, s * (D / 2 + 1.1) / 2, peak - (D / 2 + 1.1) / 2 * math.tan(a))
        b((W + 1.8, run, .16), c, "wood_dark", 0, (-s * a, 0, 0), True)
        o = b((W + 1.7, run - .15, .38), (c[0], c[1], c[2] + .26), "snow", .16, (-s * a, 0, 0), seg=3)
        for x in (-W / 2 - .8, W / 2 + .8):
            b((.1, run, .28), (x, c[1], c[2] - .02), "wood_light", 0, (-s * a, 0, 0))
    b((1.0, 1.0, 2.6), (2.4, -1.2, 6.9), "rock", .05, hard=True); b((1.2, 1.2, .25), (2.4, -1.2, 8.3), "snow", .1)
    def window(x, y, z, out):
        r = (0, 0, 0) if out[1] else (0, 0, math.pi / 2)
        p = lambda d: (x + out[0] * d, y + out[1] * d, z)
        b((1.3, .1, 1.2), p(.16), "paint_white", .02, r); b((1.1, .06, 1.0), p(.21), "window_warm", 0, r); b((1.3, .06, .06), p(.24), "paint_white", 0, r); b((.06, .06, 1.2), p(.24), "paint_white", 0, r)
        for s in (-1, 1):
            q = Vector(p(.2)) + Vector((out[1] * s * .92, out[0] * s * .92, 0)); b((.5, .06, 1.25), q, "paint_red", .01, r)
    for x in (-2.9, 2.9):
        window(x, D / 2, 2.2, (0, 1)); window(x, -D / 2, 2.2, (0, -1))
    for s in (-1, 1):
        window(s * W / 2, -1.6, 2.2, (s, 0)); window(s * W / 2, 1.6, 2.2, (s, 0)); window(s * W / 2 - s * .06, 0, 5.0, (s, 0))
    b((1.15, .12, 2.1), (0, D / 2 + .16, 1.65), "wood_light", .02); b((.95, .05, .5), (0, D / 2 + .23, 2.2), "window_warm"); b((2.0, 1.2, .3), (0, D / 2 + .9, .45), "rock", .04, hard=True)
    for i in range(6):
        for k in range(5 - i % 2):
            cyl(.13, .7, (-W / 2 - .9, -2.2 + k * .27 + (i % 2) * .13, .2 + i * .23), "bark", 10, rot=(0, -math.pi / 2, 0))


@prop(.8, .4)
def snowman():
    for r, z in ((.55, .48), (.40, 1.20), (.27, 1.75)):
        lathe([(0, -r), *[(r * math.cos(t), r * math.sin(t)) for t in [-1.2, -.8, -.4, 0, .4, .8, 1.2]], (0, r)], (0, 0, z), "snow", 24)
    lathe([(.045, 0), (0, .28)], (0, .25, 1.75), "plastic_orange", 10, (-math.pi / 2, 0, 0))
    for x, z in ((-.09, 1.84), (.09, 1.84), (0, 1.35), (0, 1.15), (0, .95)):
        b((.05, .05, .05), (x, .24 if z > 1.5 else .385, z), "paint_dark", .015)
    for s in (-1, 1):
        tube([(s * .35, 0, 1.3), (s * .65, .05, 1.5), (s * .85, .1, 1.75)], .015, "bark", 1); rod((s * .7, .07, 1.57), (s * .85, .2, 1.6), .01, "bark", 5)
    lathe([(0, .02), (.30, .02), (.30, .05), (.19, .06), (.18, .38), (0, .38)], (0, 0, 1.95), "paint_dark", 20); lathe([(.195, .07), (.195, .13)], (0, 0, 1.95), "paint_red", 20)
    tube([(math.cos(math.tau * i / 14) * .27, math.sin(math.tau * i / 14) * .27, 1.55) for i in range(14)], .055, "paint_red", 2, True, None, True); b((.12, .04, .5), (.15, .29, 1.3), "paint_red", .015, (.15, 0, .2))
    pillar(.5, 2.0)


# ---------------------------------------------------------------- water

@prop(3, 2)
def lighthouse():
    H = 21
    lathe([(0, 0), (4.6, 0), (4.6, 1.2), (4.3, 1.4), (0, 1.4)], material="concrete", sides=32); pillar(4.6, 1.4)
    R = lambda z: 2.6 - .95 * (z - 1.4) / (H - 1.4)
    for i in range(6):
        z0, z1 = 1.4 + i * (H - 1.4) / 6, 1.4 + (i + 1) * (H - 1.4) / 6
        lathe([(R(z0), z0), (R(z1), z1)], material="paint_red" if i % 2 else "paint_white", sides=40); pillar(R(z0), z1 - z0, (0, 0, z0))
    lathe([(R(H) - .1, H - .3), (2.5, H), (2.5, H + .2), (0, H + .2)], material="concrete", sides=32); pillar(2.5, .3, (0, 0, H - .1))
    for i in range(20):
        a = math.tau * i / 20
        rod((math.cos(a) * 2.4, math.sin(a) * 2.4, H + .2), (math.cos(a) * 2.4, math.sin(a) * 2.4, H + 1.25), .025, "paint_dark", 5)
        if i % 2:
            rod((math.cos(a) * 1.25, math.sin(a) * 1.25, H + .9), (math.cos(a) * 1.25, math.sin(a) * 1.25, H + 2.9), .035, "paint_dark", 5)
    for z in (.7, 1.25):
        lathe([(2.38, 0), (2.42, .02), (2.38, .04)], (0, 0, H + z), "paint_dark", 32)
    lathe([(1.35, .2), (1.35, .9), (1.2, .95)], (0, 0, H), "paint_white", 24); lathe([(1.22, .95), (1.22, 2.9)], (0, 0, H), "glass", 20); lathe([(0, 1.2), (.45, 1.2), (.55, 1.8), (.45, 2.4), (0, 2.4)], (0, 0, H), "flood_light", 16)
    lathe([(1.55, 2.85), (1.5, 3.0), (.35, 3.9), (.12, 4.1), (.12, 4.5), (0, 4.6)], (0, 0, H), "paint_red", 24); pillar(1.4, 3.6, (0, 0, H + .2))
    b((1.1, .3, 2.2), (0, 2.45, 2.5), "wood_dark", .03); b((1.4, .2, .2), (0, 2.6, 3.7), "concrete")
    for z, a in ((7, 0), (12, 2.1), (16.5, 4.2)):
        r = R(z); b((.6, .25, .95), (math.sin(a) * (r - .02), math.cos(a) * (r - .02), z), "glass", .02, (0, 0, -a)); b((.8, .2, 1.15), (math.sin(a) * (r - .05), math.cos(a) * (r - .05), z), "paint_dark", .02, (0, 0, -a))


def _hull(L, W, depth, draft, material, bow=.28, n=15):
    """Boat hull; z = 0 is the water line. Returns deck half width at t."""
    def half(t):
        return W / 2 * (min(1, (1 - t) / bow) ** .55 if t > 1 - bow else 1) * (1 if t > .12 else .86 + t * 1.16)
    rings = []
    for i in range(19):
        t = min(i / 18, .985)
        w, y = half(t), -L / 2 + t * L
        rise = depth * (1 + .22 * max(0, (t - .6) / .4) ** 2)
        flare = .55 + .4 * (1 - max(0, (t - .55) / .45) ** 1.5)
        lean = L * .045 * max(0, (t - .7) / .3)
        r = [(-w, y + lean, rise), (-w * (.5 + .5 * flare), y + lean * .5, 0), (-w * flare * .8, y, -draft * .7), (-w * flare * .35, y, -draft)]
        rings.append(r + [(-x, a, z) for x, a, z in reversed(r)])
    loft(rings, material)
    return half


@prop(1.5, 1)
def boat():
    L, W = 9.0, 3.0
    h = _hull(L, W, 1.0, .7, "body")
    for i in range(18):
        t0, t1 = i / 18 * .985, (i + 1) / 18 * .985
        for s in (-1, 1):
            z = lambda t: 1.02 * (1 + .22 * max(0, (t - .6) / .4) ** 2)
            y = lambda t: -L / 2 + t * L + L * .045 * max(0, (t - .7) / .3)
            rod((s * h(t0), y(t0), z(t0)), (s * h(t1), y(t1), z(t1)), .055, "wood_light", 6)
    b((1.7, 2.1, 1.7), (0, -.6, 1.85), "paint_white", .06, hard=True); b((2.0, 2.6, .1), (0, -.5, 2.75), "paint_red", .03, hard=True); b((1.5, .05, .7), (0, .46, 2.2), "glass", .02)
    for s in (-1, 1):
        b((.05, 1.4, .6), (s * .86, -.5, 2.2), "glass", .02); b((.12, .5, .5), (s * 1.5, -1.6 + s, .7), "rubber", .06)
    rod((0, -1.3, 2.8), (0, -1.3, 5.4), .05, "wood_light", 8, True); rod((0, -1.3, 3.4), (0, -3.9, 4.6), .035, "wood_light"); rod((0, -1.3, 5.3), (0, 4.3, 1.3), .008, "steel", 4); rod((0, -1.3, 5.3), (0, -4.3, 1.1), .008, "steel", 4)
    b((1.0, .8, .5), (.3, -3.0, 1.2), "wood_light", .02); cyl(.3, .4, (0, 2.4, 1.05), "steel_dark", 14)
    solid((W * .9, L * .72, 1.5), (0, -1.0, .3)); solid((W * .5, 1.8, 1.6), (0, 3.4, .4))


@prop(1.2, 1.6)
def cargo_ship():
    L, W, D = 86.0, 15.0, 6.0
    h = _hull(L, W, D, 3.5, "body", .2)
    lathe([(0, 0), (.0, 0)], (0, 0, 0), "body", 4)
    b((W - .4, L * .74, .2), (0, -L * .05, D - .3), "steel_dark"); solid((W, L * .80, D + 3), (0, -L * .09, D / 2 - 1.5)); solid((W * .62, L * .14, D + 4), (0, L * .37, D / 2 - 1.3))
    for i in range(5):
        b((W - 2.5, 9.5, 1.3), (0, 25 - i * 11, D + .5), "paint_grey", .06, hard=True)
        for k in range(6):
            b((W - 2.6, .12, .2), (0, 21 - i * 11 + k * 1.6, D + 1.2), "steel_dark")
    b((W - 1, 9, 9), (0, -34, D + 4.4), "paint_white", .08, hard=True); b((W + 1, 5, 2.6), (0, -33, D + 10.2), "paint_white", .08, hard=True); b((W, .1, 1.2), (0, -30.48, D + 10.5), "glass", .02); b((3.2, 4, 5), (0, -36.5, D + 13.5), "paint_red", .15, hard=True); b((3.3, 4.1, 1.0), (0, -36.5, D + 14.4), "paint_white", .1)
    for lv in range(3):
        for i in range(8):
            for s in (-1, 1):
                b((.7, .06, .8), (-5.2 + i * 1.5, -34 + s * 4.52, D + 1.8 + lv * 2.6), "glass", .02)
    rod((0, -33, D + 11.5), (0, -33, D + 19), .12, "paint_white", 8, True); b((3.0, .15, .3), (0, -33, D + 17), "paint_white", .03); rod((0, 37, D + 1), (0, 37, D + 9), .12, "paint_white", 8, True)
    for i in range(26):
        t = .06 + i * .034
        for s in (-1, 1):
            rod((s * (h(t) - .15), -L / 2 + t * L, D), (s * (h(t) - .15), -L / 2 + t * L, D + 1.1), .035, "paint_white", 4)
    for s in (-1, 1):
        rod((s * 7.3, -37, D + 1.1), (s * 7.3, 24, D + 1.1), .035, "paint_white", 5); b((1.8, 4.5, 1.8), (s * 6.6, -27, D + 5.5), "plastic_orange", .5, seg=4)
        text("FPV AKADEMİ", 2.2, (s * (W / 2 + .02), 6, 3.3), (math.pi / 2, 0, s * math.pi / 2), "paint_white", .02)


@prop(1, 1)
def buoy():
    lathe([(0, -.4), (.8, -.35), (1.0, 0), (1.0, .35), (.8, .5), (0, .5)], material="body", sides=24)
    for k in range(3):
        a = math.tau * k / 3
        rod((math.cos(a) * .6, math.sin(a) * .6, .5), (math.cos(a) * .18, math.sin(a) * .18, 2.3), .035, "steel_dark")
    lathe([(0, 0), (.2, 0), (.2, .3), (.1, .4), (0, .4)], (0, 0, 2.3), "led_red", 14); pillar(.95, .9, (0, 0, -.3)); pillar(.35, 2.2, (0, 0, .5))


# ---------------------------------------------------------------- desert

def _cactus(arms, H, seed):
    rnd = random.Random(seed)

    def limb(points, r):
        n = 22
        rings = []
        pts = [Vector(p) for p in points]
        ref = Vector((1, 0, 0))
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            ref = (ref - d * ref.dot(d)).normalized(); o = d.cross(ref)
            k = r[i]
            rings.append([tuple(p + (ref * math.cos(math.tau * j / n) + o * math.sin(math.tau * j / n)) * k * (1 if j % 2 else .84)) for j in range(n)])
        loft(rings, "cactus")
    limb([(0, 0, -.2), (0, 0, H * .3), (0, 0, H * .7), (0, 0, H * .92), (0, 0, H * .98), (0, 0, H)], [.24, .27, .26, .21, .13, .02])
    pillar(.26, H)
    for i in range(arms):
        a = i * 2.4 + rnd.uniform(-.4, .4)
        z, up, out = H * rnd.uniform(.3, .5), H * rnd.uniform(.22, .4), rnd.uniform(.6, .85)
        c, s = math.cos(a), math.sin(a)
        limb([(c * .15, s * .15, z), (c * out * .6, s * out * .6, z + .02), (c * out * .93, s * out * .93, z + .14), (c * out, s * out, z + .4), (c * out, s * out, z + up * .8), (c * out, s * out, z + up * .97), (c * out, s * out, z + up)], [.15, .16, .17, .17, .16, .1, .02])
        solid((.32, .32, up), (c * out, s * out, z + up / 2))


@prop(.8, 2)
def cactus_a():
    _cactus(2, 4.4, 1)


@prop(.8, 2)
def cactus_b():
    _cactus(3, 5.6, 5)


def _rock(size, seed, detail=5, strength=.55, freq=.9, layers=0.0):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=1)
    off = Vector((seed * 13.7, seed * 3.1, seed * 7.3))
    for v in bm.verts:
        d = v.co.normalized()
        # Cells give flat faces and edges, fractal noise the roughness.
        cell = noise.voronoi(d * freq * 1.6 + off)[0]
        n = 1 + strength * (cell[1] - cell[0] - .25) + .18 * noise.fractal(d * 2.6 + off, 1, 2, 4)
        p = d * n
        if layers:
            p *= 1 + layers * math.sin(p.z * size[2] * 2.1 + noise.noise(p * 1.4 + off) * 2.0)
        v.co = Vector((p.x * size[0], p.y * size[1], p.z * size[2]))
    me = bpy.data.meshes.new("rock"); bm.to_mesh(me); bm.free()
    return link(bpy.data.objects.new("rock", me), "sandstone")


def exact(o, ratio):
    """A simplified copy of o becomes its collision mesh."""
    c = o.copy(); c.data = o.data.copy(); c.name = "mesh_%d" % len(_solids)
    bpy.context.scene.collection.objects.link(c)
    m = c.modifiers.new("d", "DECIMATE"); m.ratio = ratio
    me = bpy.data.meshes.new_from_object(c.evaluated_get(bpy.context.evaluated_depsgraph_get())); c.modifiers.clear(); c.data = me
    me.materials.clear()
    _solids.append(c)


@prop(3, 9)
def boulder_a():
    o = _rock((2.4, 1.9, 1.5), 1); place(o, (0, 0, .7)); exact(o, .02)


@prop(3, 9)
def boulder_b():
    o = _rock((1.7, 2.6, 2.1), 4); place(o, (0, 0, 1.0)); exact(o, .02)


@prop(8, 9)
def rock_spire():
    o = _rock((3.4, 3.0, 12), 7, 6, .35, 1.1, .055); place(o, (0, 0, 9.5)); exact(o, .02)


@prop(8, 9)
def rock_arch():
    """Natural arch, clear opening about 9 m wide and 8 m high."""
    bm = bmesh.new()
    R, r, n, m = 8.0, 3.0, 96, 40
    rows = []
    for i in range(n + 1):
        a = -.22 + (math.pi + .44) * i / n
        c = Vector((math.cos(a) * R, 0, math.sin(a) * R * 1.02))
        t = Vector((-math.sin(a), 0, math.cos(a)))
        k = r * (1.45 - .62 * math.sin(max(0, min(math.pi, a))) ** .7)
        row = []
        for j in range(m):
            b_ = math.tau * j / m
            d = Vector((math.cos(a), 0, math.sin(a))) * math.cos(b_) + Vector((0, 1, 0)) * math.sin(b_)
            q = c + d * k
            cell = noise.voronoi(q * .22)[0]
            f = 1 + .5 * (cell[1] - cell[0] - .3) + .22 * noise.fractal(q * .45, 1, 2, 4) + .05 * math.sin(q.z * 2.3 + noise.noise(q * .3) * 3)
            row.append(bm.verts.new(c + d * k * f))
        rows.append(row)
    for p, q in zip(rows, rows[1:]):
        for j in range(m):
            bm.faces.new((p[j], p[(j + 1) % m], q[(j + 1) % m], q[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("arch"); bm.to_mesh(me); bm.free()
    exact(link(bpy.data.objects.new("arch", me), "sandstone"), .06)


@prop(2, 1.5)
def water_tower():
    for x in (-1.7, 1.7):
        for y in (-1.7, 1.7):
            rod((x * 1.25, y * 1.25, 0), (x, y, 7), .16, "wood_dark", 8, True)
    for z in (2.4, 4.8):
        k = 1.25 - z / 7 * .25
        for s in (-1, 1):
            rod((-1.7 * k, s * 1.7 * k, z), (1.7 * k, s * 1.7 * k, z), .08, "wood_dark"); rod((s * 1.7 * k, -1.7 * k, z), (s * 1.7 * k, 1.7 * k, z), .08, "wood_dark")
            rod((-1.7 * k, s * 1.7 * k, z), (1.7, s * 1.7, z + 2.3), .04, "steel_dark"); rod((s * 1.7 * k, 1.7 * k, z), (s * 1.7, -1.7, z + 2.3), .04, "steel_dark")
    b((4.6, 4.6, .2), (0, 0, 7.05), "wood_dark")
    for i in range(30):
        a = math.tau * i / 30
        b((.47, .09, 4.2), (math.sin(a) * 2.2, math.cos(a) * 2.2, 9.25), "wood_light", .01, (0, 0, -a))
    lathe([(0, 0), (2.17, 0), (2.17, 4.1), (0, 4.1)], (0, 0, 7.2), "wood_dark", 30)
    for z in (7.6, 8.8, 10.0, 11.0):
        lathe([(2.26, 0), (2.29, .03), (2.26, .06)], (0, 0, z), "steel_dark", 30)
    lathe([(2.6, 0), (2.62, .06), (0, 1.7)], (0, 0, 11.3), "metal_sheet", 30); pillar(2.3, 4.4, (0, 0, 7)); pillar(1.6, 1.2, (0, 0, 11.4))
    tube([(0, 2.2, 7.5), (0, 3.0, 7.2), (0, 3.4, 6.2)], .11, "steel_dark")


@prop(3, 2)
def headframe():
    """Mine tower with winding wheels."""
    H = 13
    for x in (-1.6, 1.6):
        for y in (-1.6, 1.6):
            b((.32, .32, H), (x, y, H / 2), "wood_dark", .02, hard=True)
        rod((x, -8, 0), (x, -1.6, H), .17, "wood_dark", 8, True); rod((x, -4.8, 0), (x, -1.6, H * .55), .12, "wood_dark", 8, True)
    for i in range(5):
        z = 1.6 + i * 2.6
        for s in (-1.6, 1.6):
            b((3.3, .2, .22), (0, s, z), "wood_dark"); b((.2, 3.3, .22), (s, 0, z), "wood_dark")
            if i < 4:
                rod((-1.6, s, z), (1.6, s, z + 2.6), .07, "wood_dark", 6); rod((s, 1.6, z), (s, -1.6, z + 2.6), .07, "wood_dark", 6)
    b((4.4, 4.4, .16), (0, 0, H), "wood_light", hard=True); b((4.0, 5.0, .12), (0, -.2, H + 3.1), "metal_sheet", 0, (.12, 0, 0), True)
    for x in (-.8, .8):
        lathe([(1.02, -.05), (1.12, -.09), (1.12, .09), (1.02, .05), (.98, 0)], (x, 0, H + 1.4), "steel_dark", 28, (0, math.pi / 2, 0))
        for k in range(6):
            a = math.pi * k / 6
            rod((x, math.cos(a) * 1.0, H + 1.4 + math.sin(a) * 1.0), (x, -math.cos(a) * 1.0, H + 1.4 - math.sin(a) * 1.0), .03, "steel_dark", 5)
        rod((x, 1.1, H + 1.4), (x, 1.1, .2), .02, "steel_dark", 4); rod((x, -1.0, H + 1.7), (x, -9.4, 1.4), .02, "steel_dark", 4)
    rod((-1.7, 0, H + 1.4), (1.7, 0, H + 1.4), .09, "steel_dark"); solid((2.0, 2.2, 2.2), (0, 0, H + 1.4))
    for x in (-1.9, 1.9):
        for y in (-1.9, 1.9):
            rod((x, y, H), (x, y, H + 3.0), .07, "wood_dark")
    b((3.4, 2.6, 2.2), (0, -10.2, 1.1), "wood_light", .02, hard=True); b((3.9, 3.2, .1), (0, -10.2, 2.35), "metal_sheet", 0, (.1, 0, 0))


@prop(1.2, 1)
def mine_cart():
    v = lambda z, x, y: [(-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]
    loft([v(.45, .35, .6), v(1.15, .55, .85)], "rust"); loft([v(1.151, .5, .8), v(1.0, .46, .75)], "rust")
    o = _rock((.5, .78, .22), 3, 3); place(o, (0, 0, 1.12)); b((.6, 1.5, .1), (0, 0, .4), "steel_dark")
    for s in (-1, 1):
        for y in (-.45, .45):
            cyl(.2, .08, (s * .42 - .04, y, .2), "steel_dark", 16, rot=(0, math.pi / 2, 0))
    solid((1.1, 1.7, 1.2), (0, 0, .6))


# ---------------------------------------------------------------- farm

@prop(2.5, 1.6)
def windmill():
    """Stone tower mill; the sails are a separate, turning object at (0, 3.3, 8.6)."""
    lathe([(0, 0), (3.5, 0), (3.5, .5), (3.2, .6), (2.65, 7.6), (2.8, 7.7), (2.8, 7.95), (0, 7.95)], material="plaster_white", sides=40)
    lathe([(3.05, -.1), (3.1, 0), (2.5, .9), (1.3, 2.3), (.35, 3.3), (.12, 3.5), (0, 3.55)], (0, 0, 7.95), "wood_dark", 32)
    for i in range(24):
        a = math.tau * i / 24
        rod((math.cos(a) * 3.07, math.sin(a) * 3.07, 7.98), (math.cos(a) * .4, math.sin(a) * .4, 11.25), .035, "wood_light", 5)
    b((1.2, .5, 2.1), (0, 3.15, 1.1), "wood_dark", .04); b((1.6, .5, .25), (0, 3.2, 2.3), "rock", .04)
    for a, z in ((1.3, 3.2), (-1.3, 3.2), (.0, 5.4), (2.6, 5.0), (-2.6, 5.0)):
        r = 3.2 - .55 * z / 7
        b((.75, .3, .95), (math.sin(a) * r, math.cos(a) * r, z), "paint_blue", .03, (0, 0, -a)); b((.55, .34, .75), (math.sin(a) * r, math.cos(a) * r, z), "glass", .01, (0, 0, -a))
    rod((0, 1.5, 8.6), (0, 3.45, 8.6), .22, "wood_dark", 14)
    pillar(3.1, 8); pillar(2.2, 2.4, (0, 0, 8)); solid((.5, 1.4, .5), (0, 2.9, 8.6))


@prop(0, 1.5)
def windmill_sails():
    lathe([(0, -.2), (.42, -.2), (.42, .1), (.2, .35), (0, .4)], (0, 0, 0), "wood_dark", 18, (-math.pi / 2, 0, 0))
    for k in range(6):
        a = math.tau * k / 6
        u, w = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
        rod(tuple(u * .2), tuple(u * 6.6), .09, "wood_dark", 8)
        rod(tuple(u * 6.4), tuple(Vector((math.cos(a + math.tau / 6), 0, math.sin(a + math.tau / 6))) * 6.4), .015, "steel", 4)
        v = [tuple(u * r + w * d + Vector((0, y, 0))) for r, d, y in ((1.6, .05, .05), (6.1, .05, .05), (6.0, 1.35, -.18), (2.3, 1.0, -.12))]
        for flip in (1, -1):
            face(mesh("cloth", v, [(0, 1, 2, 3)], "plaster_white", False), (0, flip, 0))
        solid((6.0, .16, .9), tuple(u * 3.6 + w * .5), (0, -a, 0))


@prop(4, 3)
def turbine():
    """Modern wind turbine; the rotor is separate, at (0, 2.6, 42)."""
    lathe([(0, 0), (2.6, 0), (2.6, .3), (1.9, .35), (1.05, 41), (0, 41)], material="paint_white", sides=36)
    loft([section(y, w, 42 - h, 42 + h, 4, 24) for y, w, h in ((-5.4, .7, .8), (-5.0, 1.25, 1.3), (-1, 1.45, 1.5), (1.4, 1.35, 1.4), (1.9, .9, .9))], "paint_white")
    b((.9, .2, 2.0), (0, 1.95, 1.4), "paint_grey", .03); b((.2, .2, .3), (0, -4.6, 43.5), "led_red", .04); b((2.1, .05, .3), (0, 1.0, 40), "paint_red")
    pillar(1.6, 20); pillar(1.3, 21, (0, 0, 20)); solid((2.8, 7.2, 2.9), (0, -1.8, 42))


@prop(4, 3)
def turbine_rotor():
    lathe([(1.0, -.6), (1.05, 0), (.8, .7), (.35, 1.15), (0, 1.25)], (0, 0, 0), "paint_white", 28, (-math.pi / 2, 0, 0))
    for k in range(3):
        a = math.tau * k / 3 + math.pi / 2
        u, w = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
        rings = []
        for i in range(15):
            t = i / 14
            r, chord = .5 + 20.5 * t, (.9 + 1.5 * math.sin(math.pi * min(t * 2.4, 1) / 1) * (t < .42) + (1.5 * 0 if t < .42 else 0)) * (1 - .82 * t) + .12
            thick, tw = chord * (.9 if t < .06 else .20), .5 * (1 - t) ** 2
            c, s = math.cos(tw), math.sin(tw)
            ring = []
            for j in range(16):
                q = math.tau * j / 16
                x, y = math.cos(q) * chord / 2 + chord * .12, math.sin(q) * thick / 2 * (1 - .5 * math.cos(q))
                ring.append(tuple(u * r + w * (x * c - y * s) + Vector((0, x * s + y * c, 0))))
            rings.append(ring)
        loft(rings[:12], "paint_white"); loft(rings[11:13], "paint_red"); loft(rings[12:], "paint_white")
        solid((21, .35, 1.1), tuple(u * 10.8 + w * .1), (0, -a, 0))


@prop(3, 1.8)
def barn():
    """Timber barn with a broken roof line; open from end to end."""
    W, L, E = 10.0, 18.0, 4.6
    prof = [(-W / 2 - .5, E - .35), (-W / 2 + 1.9, E + 2.7), (0, E + 4.3), (W / 2 - 1.9, E + 2.7), (W / 2 + .5, E - .35)]
    b((W + .4, L + .4, .3), (0, 0, .0), "concrete", .03)
    for s in (-1, 1):
        b((.16, L, E), (s * W / 2, 0, E / 2 + .1), "wood_red", 0, hard=True)
        for i in range(7):
            b((.3, .22, E), (s * (W / 2 - .12), -L / 2 + .3 + i * (L - .6) / 6, E / 2 + .1), "wood_dark", .01)
        for i in range(3):
            b((.24, 1.3, 1.0), (s * W / 2, -5.6 + i * 5.6, 2.7), "paint_white", .02); b((.28, 1.1, .8), (s * W / 2, -5.6 + i * 5.6, 2.7), "glass")
        for e in (-1, 1):
            y = e * L / 2
            b((2.4, .16, E), (s * (W / 2 - 1.2), y, E / 2 + .1), "wood_red", 0, hard=True); b((.2, .3, 4.4), (s * 2.6, y, 2.3), "paint_white", .02, hard=True)
            d = b((2.5, .1, 4.1), (s * 3.95, y + e * .22, 2.2), "wood_red", .01)
            for q in (-1, 1):
                b((2.5, .14, .2), (s * 3.95, y + e * .22, 2.2 + q * 1.95), "paint_white"); rod((s * 3.95 - 1.15, y + e * .29, 2.2 - q * 1.85), (s * 3.95 + 1.15, y + e * .29, 2.2 + q * 1.85), .07, "paint_white", 4)
    for e in (-1, 1):
        y = e * L / 2
        gable = [(-W / 2, 4.4), (-W / 2 + 1.9, E + 2.6), (0, E + 4.2), (W / 2 - 1.9, E + 2.6), (W / 2, 4.4)]
        for flip in (1, -1):
            face(mesh("gable", [(x, y + flip * .06, z) for x, z in gable], [(0, 1, 2, 3, 4)], "wood_red", False), (0, flip, 0))
        solid((W, .16, 2.4), (0, y, 5.7)); solid((5.4, .16, 1.9), (0, y, 7.6)); b((5.6, .3, .24), (0, y, 4.5), "paint_white", .02)
        b((1.5, .24, 1.5), (0, y, 6.6), "paint_white", .02); b((1.25, .28, 1.25), (0, y, 6.6), "wood_dark")
    for p, q in zip(prof, prof[1:]):
        d = Vector((q[0] - p[0], 0, q[1] - p[1])); m = ((p[0] + q[0]) / 2, 0, (p[1] + q[1]) / 2 + .08)
        b((d.length + .06, L + 1.4, .14), m, "metal_sheet", 0, (0, -math.atan2(d.z, d.x), 0), True)
    for i in range(5):
        y = -L / 2 + 1.5 + i * (L - 3) / 4
        b((W, .22, .28), (0, y, E + .1), "wood_dark", .01, hard=True); rod((-2.9, y, E + .2), (0, y, E + 4.0), .09, "wood_dark", 6); rod((2.9, y, E + .2), (0, y, E + 4.0), .09, "wood_dark", 6)
    lathe([(0, 0), (.5, 0), (.5, .7), (.7, .75), (.1, 1.3), (0, 1.3)], (0, 0, E + 4.3), "metal_sheet", 12)


@prop(.8, .6)
def hay_round():
    lathe([(0, 0), (.72, 0), (.78, .06), (.78, 1.19), (.72, 1.25), (0, 1.25)], (-.625, 0, .77), "hay", 32, (0, math.pi / 2, 0))
    for x in (-.4, -.13, .13, .4):
        lathe([(.785, -.02), (.79, 0), (.785, .02)], (x, 0, .77), "wood_dark", 32, (0, math.pi / 2, 0))
    solid((1.25, 1.4, 1.5), (0, 0, .76))


@prop(1.2, .6)
def tractor():
    loft([section(1.95, .30, .75, 1.35, 5), section(1.85, .36, .68, 1.48, 6), section(.35, .40, .68, 1.58, 6), section(.25, .40, .7, 1.55, 6)], "body")
    b((.62, .03, .6), (0, 1.94, 1.08), "paint_dark", .02); b((.5, .12, .14), (0, 1.9, 1.36), "lamp_light", .02); b((.5, 2.8, .3), (0, .4, .66), "steel_dark", .03)
    b((1.3, 1.25, .12), (0, -.55, .95), "body", .04)
    for s in (-1, 1):
        wheel(s * .82, -.75, .82, .46, s); wheel(s * .68, 1.35, .46, .30, s)
        for k in range(18):
            a = math.tau * k / 18
            b((.44, .10, .07), (s * .82, -.75 + math.cos(a) * .82, .82 + math.sin(a) * .82), "rubber", 0, (a + math.pi / 2, 0, 0))
        o = lathe([(.90, -.26), (.96, -.26), (.96, .26), (.90, .26)], (s * .82, -.75, .82), "body", 20, (0, math.pi / 2, 0), math.pi); place(o, (0, 0, 0))
        for y in (.05, -1.15):
            rod((s * .58, y, 1.0), (s * .54, y * .96, 2.35), .035, "paint_dark", 6)
        b((.02, 1.0, .95), (s * .57, -.55, 1.8), "glass")
    b((1.05, .02, .95), (0, .03, 1.8), "glass"); b((1.35, 1.5, .1), (0, -.55, 2.4), "body", .04)
    b((.5, .45, .12), (0, -.7, 1.2), "paint_dark", .05); b((.5, .1, .5), (0, -.95, 1.45), "paint_dark", .04); cyl(.05, 1.1, (.26, .95, 1.5), "steel_dark", 12)
    solid((1.0, 1.8, 1.0), (0, 1.1, 1.05)); solid((1.4, 1.5, 2.0), (0, -.55, 1.45)); solid((2.1, 1.6, 1.6), (0, -.75, .82))


@prop(0, 2)
def sunflower():
    tube([(0, 0, 0), (.03, .02, .8), (.02, .06, 1.35), (0, .16, 1.55)], .016, "plant", 0, True)
    lathe([(0, .02), (.13, .02), (.15, 0), (.13, -.03), (0, -.04)], (0, .20, 1.56), "wood_dark", 9, (-1.15, 0, 0)); front = (0, math.sin(1.15), math.cos(1.15))
    for k in (1, -1):
        face(lathe([(.12, .012 * k), (.33, .03 + .004 * k)], (0, .20, 1.56), "petal", 11, (-1.15, 0, 0)), [c * k for c in front])
    for i, z in enumerate((.45, .75, 1.0, 1.2)):
        a = i * 2.2
        c, s_ = math.cos(a), math.sin(a)
        v = [(0, 0, z), (c * .16 - s_ * .10, s_ * .16 + c * .10, z + .08), (c * .36, s_ * .36, z - .02), (c * .16 + s_ * .10, s_ * .16 - c * .10, z + .08)]
        for f in (1, -1):
            face(mesh("leaf", v, [(0, 1, 2, 3)], "plant", False), (0, 0, f))


@prop(0, 2)
def wheat():
    rnd = random.Random(1)
    for i in range(16):
        x, y = rnd.uniform(-.28, .28), rnd.uniform(-.28, .28)
        a, h = rnd.uniform(0, math.tau), rnd.uniform(.7, .95)
        c, s_ = math.cos(a), math.sin(a)
        l = (rnd.uniform(-.1, .1), rnd.uniform(-.1, .1))
        for m, z0, z1, w in (("hay", 0, h * .8, .012), ("hay", h * .78, h, .028)):
            v = [(x - c * w + l[0] * z0, y - s_ * w + l[1] * z0, z0), (x + c * w + l[0] * z0, y + s_ * w + l[1] * z0, z0), (x + c * w * .6 + l[0] * z1, y + s_ * w * .6 + l[1] * z1, z1), (x - c * w * .6 + l[0] * z1, y - s_ * w * .6 + l[1] * z1, z1)]
            mesh("stalk", v, [(0, 1, 2, 3)], m, False); mesh("stalk", v, [(3, 2, 1, 0)], m, False).data.flip_normals()


@prop(3, 1.6)
def farmhouse():
    W, D, E = 11.0, 7.5, 5.6
    b((W + .3, D + .3, .5), (0, 0, .1), "rock", .04); b((W, D, E), (0, 0, E / 2 + .2), "plaster_white", 0, hard=True)
    a = math.atan2(2.4, D / 2)
    run = (D / 2 + .6) / math.cos(a)
    for s in (-1, 1):
        b((W + 1.0, run, .16), (0, s * (D / 2 + .6) / 2, E + 2.72 - (D / 2 + .6) / 2 * math.tan(a)), "roof_red", 0, (-s * a, 0, 0), True)
        for flip in (1, -1):
            face(mesh("gable", [(s * W / 2, -D / 2, E + .2), (s * W / 2, D / 2, E + .2), (s * W / 2, 0, E + 2.6)], [(0, 1, 2)], "plaster_white", False), (flip, 0, 0))
        for x in (-3.9, -1.5, 1.5, 3.9):
            for z in (1.7, 4.3):
                if s > 0 and z < 2 and abs(x) < 2:
                    continue
                y = s * D / 2
                b((1.0, .14, 1.3), (x, y, z), "wood_dark", .02); b((.82, .18, 1.12), (x, y, z), "window_warm" if (x > 0) == (z > 2) else "glass"); b((.05, .2, 1.12), (x, y, z), "wood_dark")
                for q in (-1, 1):
                    b((.45, .1, 1.3), (x + q * .75, y + s * .05, z), "paint_green", .01)
    b((1.2, .16, 2.2), (0, D / 2, 1.3), "wood_dark", .02); b((4.4, 2.2, .14), (0, D / 2 + 1.1, 3.0), "roof_red", 0, (-.2, 0, 0), True); b((4.6, 2.4, .25), (0, D / 2 + 1.1, .2), "rock", .03, hard=True)
    for x in (-2, 2):
        b((.16, .16, 2.7), (x, D / 2 + 2.0, 1.5), "wood_dark", .02, hard=True)
    b((.9, .9, 2.4), (3.2, -1.2, E + 2.6), "brick", .02, hard=True)


# ---------------------------------------------------------------- airfield

def _blade_wing(root, tip, chord0, chord1, thick, material, n=14, steps=5):
    root, tip = Vector(root), Vector(tip)
    rings = []
    for i in range(steps + 1):
        t = i / steps
        c, k = root.lerp(tip, t), chord0 + (chord1 - chord0) * t
        up = Vector((0, 0, 1)) if abs((tip - root).normalized().z) < .7 else Vector((1, 0, 0))
        ring = []
        for j in range(n):
            q = math.tau * j / n
            x = math.cos(q) * .5
            y = math.sin(q) * thick * (.6 + .5 * x) * .9
            ring.append(tuple(c + Vector((0, 1, 0)) * x * k + up * y * k))
        rings.append(ring)
    return loft(rings, material)


@prop(1.6, .8)
def plane():
    """Light high-wing aeroplane, 8 m long, 11 m span."""
    loft([section(y, w, z0, z1, p, 24) for y, w, z0, z1, p in ((3.55, .30, 1.10, 1.70, 2.4), (3.2, .44, .95, 1.82, 3), (2.2, .54, .82, 1.92, 4), (1.4, .56, .78, 2.0, 4), (-.6, .54, .80, 2.0, 4), (-1.8, .36, 1.05, 1.9, 3), (-3.6, .14, 1.45, 1.85, 2.4), (-4.3, .06, 1.6, 1.85, 2))], "body")
    loft([section(y, w, z0, z1, 4, 24) for y, w, z0, z1 in ((1.75, .50, 1.75, 1.9), (1.0, .55, 1.75, 2.42), (-.6, .54, 1.75, 2.42), (-1.5, .40, 1.75, 2.0))], "glass")
    for s in (-1, 1):
        _blade_wing((s * .3, .35, 2.46), (s * 5.5, .28, 2.6), 1.55, 1.1, .13, "body"); _blade_wing((s * .05, -3.75, 1.72), (s * 1.75, -3.85, 1.75), .95, .65, .09, "body")
        rod((s * .5, .3, .95), (s * 2.5, .3, 2.48), .04, "paint_white"); rod((s * .4, .1, .95), (s * 1.15, .0, .35), .05, "steel"); lathe([(0, -.08), (.2, -.08), (.23, 0), (.2, .08), (0, .08)], (s * 1.18, 0, .23), "rubber", 18, (0, math.pi / 2, 0))
        b((.02, 1.6, .16), (s * .562, .4, 1.35), "paint_white"); b((.1, .1, .08), (s * 5.55, .3, 2.6), "led_red" if s < 0 else "signal_green", .02)
        solid((5.4, 1.4, .25), (s * 2.9, .3, 2.52))
    _blade_wing((0, -3.6, 1.75), (0, -4.35, 3.0), 1.15, .6, .08, "body"); rod((0, 3.1, .95), (0, 3.15, .3), .045, "steel"); lathe([(0, -.07), (.17, -.07), (.19, 0), (.17, .07), (0, .07)], (0, 3.15, .19), "rubber", 18, (0, math.pi / 2, 0))
    lathe([(.18, 0), (.17, .1), (.09, .28), (0, .34)], (0, 3.55, 1.4), "paint_white", 18, (-math.pi / 2, 0, 0))
    for k in (1, -1):
        b((.13, .04, .95), (0, 3.66, 1.4 + k * .5), "paint_dark", .015, (0, k * .3, 0))
    solid((1.0, 4.6, 1.5), (0, 1.0, 1.5)); solid((.4, 3.2, .7), (0, -2.8, 1.65)); solid((3.5, .9, .15), (0, -3.8, 1.73)); solid((.12, .9, 1.3), (0, -4.0, 2.4))


@prop(4, 3)
def airliner():
    """Twin-engined passenger jet, 34 m long."""
    S = [(17.0, .15, 3.0, 3.35, 2), (16.5, .75, 2.5, 3.95, 2.2), (15.2, 1.35, 1.95, 4.75, 2.2), (13.2, 1.8, 1.65, 5.35, 2.1), (10.5, 1.9, 1.6, 5.45, 2), (-6.5, 1.9, 1.6, 5.45, 2), (-11, 1.45, 2.4, 5.4, 2), (-15, .7, 3.9, 5.25, 2), (-17, .22, 4.6, 5.05, 2)]
    loft([section(*x, 32) for x in S], "paint_white")
    for s in (-1, 1):
        b((.02, 24, .5), (s * 1.885, 1, 3.3), "body"); _blade_wing((s * 1.0, .6, 2.3), (s * 17, -5.6, 3.6), 6.2, 1.5, .11, "paint_white"); _blade_wing((s * 17, -5.6, 3.6), (s * 17.5, -6.4, 5.2), 1.5, .6, .1, "body", steps=2)
        _blade_wing((s * .4, -14.6, 4.9), (s * 5.8, -16.8, 5.3), 3.1, 1.2, .09, "paint_white")
        lathe([(.9, 0), (1.05, .1), (1.12, .7), (1.05, 2.2), (.7, 3.3), (.45, 3.5), (.45, 3.0), (0, 3.0)], (s * 5.7, 3.4, 1.55), "body", 28, (math.pi / 2, 0, 0)); lathe([(.9, 0), (.88, .5), (0, .55)], (s * 5.7, 3.4, 1.55), "paint_dark", 28, (math.pi / 2, 0, 0)); b((.25, 2.2, .9), (s * 5.7, 1.6, 2.6), "paint_white", .06)
        for i in range(30):
            b((.05, .24, .36), (s * 1.875, 11.4 - i * .72, 3.95), "glass", .02)
        for y in (-1.6, -2.7):
            lathe([(0, -.2), (.5, -.2), (.56, 0), (.5, .2), (0, .2)], (s * 2.6, y, .56), "rubber", 22, (0, math.pi / 2, 0))
        rod((s * 2.6, -2.1, .56), (s * 2.3, -1.6, 2.4), .14, "steel")
        for i, (x, y, z) in enumerate(((3.6, -.4, 2.45), (7.5, -1.9, 2.75), (12, -3.7, 3.15), (15.6, -5.1, 3.45))):
            solid(((5.2, 4, 4.8, 3)[i], (5.4, 4.2, 3.2, 2.2)[i], .45), (s * x, y, z), (0, -.08 * s, -.38 * s))
        solid((2.2, 3.5, 2.2), (s * 5.7, 1.7, 1.55)); solid((5.6, 2.2, .3), (s * 3.1, -15.6, 5.1), (0, 0, -.35 * s))
    b((2.2, .5, .75), (0, 15.35, 4.35), "glass", .1, (-.5, 0, 0)); _blade_wing((0, -13.2, 5.2), (0, -17.2, 11.6), 5.4, 2.0, .09, "body"); rod((0, 13, .4), (0, 13, 2.0), .1, "steel"); lathe([(0, -.15), (.36, -.15), (.4, 0), (.36, .15), (0, .15)], (0, 13, .4), "rubber", 20, (0, math.pi / 2, 0))
    text("FPV AKADEMİ", 1.1, (1.93, 8.3, 4.75), (math.pi / 2, 0, math.pi / 2), "body", .01); text("FPV AKADEMİ", 1.1, (-1.93, 8.3, 4.75), (math.pi / 2, 0, -math.pi / 2), "body", .01)
    solid((3.6, 24, 3.7), (0, 2.5, 3.5)); solid((2.2, 7, 2.0), (0, -12.5, 4.5)); solid((1.6, 3, 2.0), (0, 15.2, 3.3)); solid((.4, 4.6, 6.4), (0, -15.3, 8.4), (.55, 0, 0))


@prop(1.6, .8)
def helicopter():
    loft([section(y, w, z0, z1, 2.8, 26) for y, w, z0, z1 in ((2.6, .2, .95, 1.35), (2.3, .6, .75, 1.75), (1.4, .85, .62, 2.25), (0, .9, .62, 2.45), (-1.2, .7, .85, 2.4), (-2.0, .35, 1.45, 2.25), (-5.6, .13, 1.85, 2.15))], "body")
    loft([section(y, w, z0, z1, 2.8, 26) for y, w, z0, z1 in ((2.42, .5, 1.15, 1.7), (1.5, .87, 1.2, 2.2), (.55, .91, 1.3, 2.3))], "glass")
    for s in (-1, 1):
        rod((s * 1.05, -1.4, .08), (s * 1.05, 1.9, .08), .05, "steel_dark"); tube([(s * 1.05, 1.9, .08), (s * 1.05, 2.25, .15), (s * 1.05, 2.4, .32)], .05, "steel_dark")
        for y in (-.7, 1.1):
            rod((s * 1.05, y, .08), (s * .55, y, .8), .04, "steel_dark")
        b((.02, .95, 1.1), (s * .9, -.25, 1.55), "glass", .02); b((.1, .6, .4), (s * .6, -4.6, 2.0), "body", .02)
    rod((0, -.1, 2.4), (0, -.1, 3.0), .09, "steel"); b((.5, 1.4, .4), (0, -.5, 2.55), "body", .1)
    for k in range(4):
        a = math.tau * k / 4 + .4
        b((4.8, .24, .035), (math.cos(a) * 2.6, -.1 + math.sin(a) * 2.6, 3.0), "paint_dark", .01, (0, 0, a))
    _blade_wing((0, -5.3, 2.0), (0, -5.9, 3.2), .8, .5, .1, "body"); b((.03, .13, 1.7), (.2, -5.6, 2.2), "paint_white", .008, (.6, 0, 0)); solid((1.8, 4.4, 1.9), (0, .4, 1.55)); solid((.35, 4.0, .5), (0, -3.8, 2.0)); solid((9.6, 9.6, .1), (0, -.1, 3.0)); solid((2.2, 3.6, .15), (0, .3, .1))


@prop(4, 2.5)
def control_tower():
    H = 17.0
    b((9, 9, 3.6), (0, 0, 1.8), "plaster_white", .05, hard=True); b((9.4, 9.4, .3), (0, 0, 3.7), "paint_dark", .03)
    for s in (-1, 1):
        b((6.5, .1, 1.3), (0, s * 4.5, 2.1), "glass"); b((.1, 6.5, 1.3), (s * 4.5, 0, 2.1), "glass")
    b((4.6, 4.6, H - 3), (0, 0, (H + 3) / 2), "plaster_white", .05, hard=True); b((1.3, 4.7, H - 4), (0, 0, (H + 3) / 2), "paint_red"); b((4.7, 1.3, H - 4), (0, 0, (H + 3) / 2), "paint_red")
    v = [(r * math.cos(math.tau * (i + .5) / 8), r * math.sin(math.tau * (i + .5) / 8), z) for r, z in ((3.3, H), (4.7, H + 1.3), (4.7, H + 1.9), (5.3, H + 4.2)) for i in range(8)]
    ring = lambda k: [v[k * 8 + i] for i in range(8)]
    loft([ring(0), ring(1), ring(2)], "paint_dark"); loft([ring(2), ring(3)], "glass", False); lathe([(0, 0), (5.9, 0), (5.9, .35), (0, .6)], (0, 0, H + 4.2), "paint_white", 8, (0, 0, math.pi / 8)); pillar(4.7, 4.4, (0, 0, H)); pillar(5.7, .5, (0, 0, H + 4.2))
    for i in range(8):
        rod(ring(2)[i], ring(3)[i], .08, "paint_dark", 6)
    rod((1.5, 0, H + 4.6), (1.5, 0, H + 9), .07, "steel", 8, True); rod((-1.5, 1, H + 4.6), (-1.5, 1, H + 7), .05, "steel"); b((.3, .3, .3), (1.5, 0, H + 9.1), "led_red", .06); b((2.2, .5, .7), (-1.0, -1.4, H + 5.5), "paint_white", .1); rod((-1, -1.4, H + 4.5), (-1, -1.4, H + 5.2), .12, "steel")


# ---------------------------------------------------------------- ancient city

def _column(height, broken=0.0, seed=0):
    r, n = .52, 40
    b((1.35, 1.35, .28), (0, 0, .14), "marble", .02); lathe([(.0, .28), (.66, .28), (.70, .36), (.66, .44), (.58, .48), (.62, .56), (.56, .62), (0, .62)], material="marble", sides=32)
    rings, top = [], height * (1 - broken) if broken else height - .75
    for i in range(16):
        t = i / 15
        z = .62 + (top - .62) * t
        k = r * (1 - .16 * (z / height) ** 1.6)
        ring = []
        for j in range(n):
            a = math.tau * j / n
            cut_ = (broken > 0) * (t > .98) * (.35 * math.sin(a * 2 + seed) + .25 * noise.noise(Vector((math.cos(a) * 2, math.sin(a) * 2, seed))))
            q = k * (1 - .055 * (1 if j % 2 else 0))
            ring.append((math.cos(a) * q, math.sin(a) * q, z + cut_))
        rings.append(ring)
    loft(rings, "marble")
    pillar(r, top)
    if not broken:                                          # leafy capital, simplified
        lathe([(.46, -.02), (.50, .02), (.46, .06)], (0, 0, top), "marble", 28); lathe([(.45, .05), (.50, .3), (.62, .52), (0, .52)], (0, 0, top), "marble", 28)
        for ring_, z, s_ in ((8, .10, 1.0), (8, .30, 1.12)):
            for i in range(ring_):
                a = math.tau * (i + (z > .2) * .5) / ring_
                tube([(math.cos(a) * .46 * s_, math.sin(a) * .46 * s_, top + z - .06), (math.cos(a) * .56 * s_, math.sin(a) * .56 * s_, top + z + .14), (math.cos(a) * .66 * s_, math.sin(a) * .66 * s_, top + z + .10)], .05, "marble", 1, True, [1.4, 1.2, .6])
        b((1.32, 1.32, .16), (0, 0, top + .62), "marble", .03, hard=True)


@prop(1.4, 1)
def column():
    _column(7.0)


@prop(1.4, 1)
def column_broken_a():
    _column(7.0, .55, 3)


@prop(1.4, 1)
def column_broken_b():
    _column(7.0, .78, 8)


@prop(1.2, .8)
def column_drum():
    """Fallen piece of a shaft, lying on the ground."""
    rings = []
    for i in range(5):
        x = -.8 + i * .4
        rings.append([(x + (abs(i - 2) == 2) * .12 * noise.noise(Vector((math.cos(j), math.sin(j), i))), math.cos(math.tau * j / 40) * .5 * (1 - .05 * (j % 2)), .46 + math.sin(math.tau * j / 40) * .5 * (1 - .05 * (j % 2))) for j in range(40)])
    loft(rings, "marble"); solid((1.7, .95, .92), (0, 0, .46))


@prop(1.5, 1)
def ruin_block():
    o = b((1.7, 1.0, .8), (0, 0, .36), "marble", .06, (.06, .04, .1), seg=3); solid((1.7, 1.0, .8), (0, 0, .36), (.06, .04, .1))
    b((.9, .7, .5), (1.3, .5, .22), "marble", .06, (0, .15, .7), seg=3); solid((.9, .7, .5), (1.3, .5, .22), (0, .15, .7))


@prop(3, 1.2)
def aqueduct():
    """One bay of an aqueduct, 8 m wide, two storeys of arches; lines up along X."""
    W, D = 8.0, 2.4
    def storey(z0, pier, spring, radius, top):
        for s in (-1, 1):
            b((pier, D, spring), (s * (W / 2 - pier / 2), 0, z0 + spring / 2), "limestone", 0, hard=True); b((pier + .25, D + .3, .3), (s * (W / 2 - pier / 2), 0, z0 + spring), "limestone", .04)
        n, v, f = 18, [], []
        for y in (-D / 2, D / 2):
            for i in range(n + 1):
                a = math.pi * i / n
                v += [(math.cos(a) * radius, y, z0 + spring + math.sin(a) * radius), (W / 2 * (1 - 2 * i / n), y, z0 + top)]
        m = (n + 1) * 2
        for i in range(n):
            f += [(i * 2, i * 2 + 1, i * 2 + 3, i * 2 + 2), (m + i * 2, m + i * 2 + 2, m + i * 2 + 3, m + i * 2 + 1), (i * 2, i * 2 + 2, m + i * 2 + 2, m + i * 2)]
        mesh("arch", v, f, "limestone", False)
        for s in (-1, 1):                                    # above the outer half of the piers
            p = [(s * radius, z0 + spring), (s * W / 2, z0 + spring), (s * W / 2, z0 + top)]
            for y in (-1, 1):
                face(mesh("fill", [(x, y * D / 2, z) for x, z in p], [(0, 1, 2)], "limestone", False), (0, y, 0))
            solid((W / 2 - radius, D, top - spring), (s * (W / 2 + radius) / 2, 0, z0 + (spring + top) / 2))
        for i in range(8):
            a0, a1 = math.pi * i / 8, math.pi * (i + 1) / 8
            x0, x1 = math.cos(a0) * radius, math.cos(a1) * radius
            low = min(math.sin(a0), math.sin(a1)) * radius
            solid((abs(x0 - x1), D, top - spring - low), ((x0 + x1) / 2, 0, z0 + spring + (low + top - spring) / 2))
        for i in range(15):                                  # voussoirs
            a = math.pi * (i + .5) / 15
            b((.34, D + .14, .62), (math.cos(a) * (radius + .27), 0, z0 + spring + math.sin(a) * (radius + .27)), "limestone", .03, (0, math.pi / 2 - a, 0))
    storey(0, 1.9, 6.0, 2.1, 9.0); b((W, D + .5, .4), (0, 0, 9.1), "limestone", .04, hard=True)
    storey(9.3, 1.9, 3.2, 2.1, 6.0); b((W, D + .4, .5), (0, 0, 15.5), "limestone", .04, hard=True)
    for s in (-1, 1):
        b((W, .5, .8), (0, s * .95, 16.1), "limestone", .03, hard=True)


# ---------------------------------------------------------------- the school in Cerkezkoy
# Modelled from photographs; sizes estimated from a satellite picture.
# G(x, f, z): x to the right for somebody facing the front, f metres out of the front wall.

FLOOR, ROOF = 3.6, 15.6


def G(x, f, z):
    return (-x, f, z)


def _window(x, f, z, w=1.5, h=1.5, blind=False, bars=False):
    """White two-part window in a wall facing +Y, with security bars behind the glass line."""
    def p(dx, df, dz, size, m, bevel=0.0):
        b(size, G(x + dx, f + df, z + dz), m, bevel)
    p(0, .02, 0, (w, .06, h), "blind" if blind else "glass")
    for s in (-1, 1):
        p(s * (w / 2 - .04), .05, 0, (.08, .12, h), "plastic_white", .01); p(0, .05, s * (h / 2 - .04), (w, .12, .08), "plastic_white", .01)
    p(0, .05, 0, (.10, .12, h), "plastic_white", .01); p(0, .10, -h / 2 - .03, (w + .1, .2, .05), "alu")
    if bars:
        for i in range(8):
            p(-w / 2 + (i + 1) * w / 9, .065, 0, (.022, .022, h - .1), "plastic_white")


def _louvre(x, f, z, w):
    for i in range(5):
        b((w, .09, .055), G(x, f + .06, z - .22 + i * .11), "louvre", 0, (.5, 0, 0))
    b((w, .03, .56), G(x, f, z), "louvre_dark")


def _bold(body_, size, width, fat=.022):
    """Heavy, narrow lettering; returns the mesh with its left edge at x = 0."""
    cu = bpy.data.curves.new("x", "FONT")
    cu.body, cu.size, cu.extrude, cu.offset, cu.resolution_u = body_, size, .05, fat * size, 2
    cu.align_x, cu.align_y = "LEFT", "CENTER"
    from kit import _curve_mesh
    o = _curve_mesh(cu, "sign_white")
    lo, hi = min(v.co.x for v in o.data.vertices), max(v.co.x for v in o.data.vertices)
    place(o, (-lo, 0, 0)); place(o, (0, 0, 0), (0, 0, 0), (width / (hi - lo), 1, 1))
    return o


COLUMNS = [-14.85, -11.85, -7.85, -4.55, -1.25, 2.05, 5.35, 8.65, 11.95, 14.85]


@prop(.55, 1.3)
def cosb_front():
    rnd = random.Random(4)
    b((33.4, 21, ROOF), G(0, -10.5, ROOF / 2), "panel_dark", 0, hard=True)
    for s in (-1, 1):
        b((15.0, 14.6, ROOF - .02), G(s * 24.2, -13.8, ROOF / 2), "panel_dark", 0, hard=True)
        # Stair towers, level with the roof.
        b((5.5, 9.1, ROOF + .04), G(s * 19.3, -2.05, (ROOF + .04) / 2), "panel_brown", 0, hard=True)
        b((2.1, .10, ROOF - .5), G(s * 19.3, 2.52, (ROOF - .5) / 2), "panel_dark")
        for e in (-1, 1):
            b((.2, .32, ROOF - .4), G(s * 19.3 + e * 1.12, 2.62, (ROOF - .4) / 2), "alu", .015)
        for k in range(3):
            z = 3.75 + k * 3.7
            _window(s * 19.3, 2.58, z, 1.8, 1.5, False, True); _louvre(s * 19.3, 2.60, z + 1.05, 1.95)
        b((.5, .5, .35), G(s * 21.2, 1.9, ROOF + .55), "paint_dark", .08, (.5, 0, .4)); rod(G(s * 21.2, 1.6, ROOF), G(s * 21.2, 1.8, ROOF + .5), .05)
        # Side doors in the dark end walls, next to the towers.
        x = s * 23.6
        b((1.3, .1, 2.3), G(x, -6.45, 1.6), "alu_dark", .01); b((2.6, 1.4, .3), G(x + s * .1, -5.8, 3.05), "panel_dark", .02, hard=True)
        for i in range(3):
            b((2.4 + i * .5, 1.2 + i * .35, .15), G(x + s * .1, -5.9 + i * .1, .375 - i * .15), "granite", .01, hard=True)
    b((33.4, .5, .5), G(0, -.2, ROOF + .02), "panel_dark", .02)
    for i, x in enumerate(COLUMNS):
        b((1.72, .12, ROOF - .9), G(x, .05, (ROOF - .9) / 2 + .05), "panel_green")
        for e in (-1, 1):
            if i == 0 and e < 0:
                continue                                      # the first column touches the tower
            b((.2, .34, ROOF - .55), G(x + e * .96, .15, (ROOF - .55) / 2), "alu", .015)
        for k in range(4):
            z = 1.85 + k * FLOOR
            if k < 2 and i in (4, 5):
                continue                                      # entrance hall
            _window(x, .13, z, 1.5, 1.5, rnd.random() < (.7 if k == 0 else .25), k > 0); _louvre(x, .14, z + 1.06, 1.7)
    # Entrance hall: glass front between the pillar and the name wall.
    b((6.4, .1, 6.9), G(.4, .35, 4.0), "glass")
    for i in range(6):
        b((.09, .2, 6.9), G(-2.7 + i * 1.22, .42, 4.0), "alu", .01)
    for z in (.62, 3.05, 4.05, 5.6, 7.35):
        b((6.4, .2, .1 if z != 4.05 else .5), G(.4, .42, z), "alu" if z != 4.05 else "panel_dark", .01)
    for x in (-1.45, -.25, .95, 2.15):
        b((1.14, .14, 2.35), G(x, .50, 1.82), "alu", .02); b((.92, .18, 1.95), G(x, .50, 1.86), "glass"); b((.05, .3, .5), G(x + .4, .6, 1.75), "steel", .01)
    # Canopy with a planted roof, a pitched skylight and the wall that rises through it.
    b((11.3, 10.0, 1.3), G(.65, 5.0, 8.1), "panel_dark", .02, hard=True); b((10.9, 9.6, .06), G(.65, 5.0, 7.43), "alu_dark")
    b((10.7, 9.4, .1), G(.65, 5.0, 8.76), "sedum")
    w, d, hgt = 5.4, 4.2, 1.0
    X0, F0 = .1, 4.6
    b((w + .3, d + .3, .35), G(X0, F0, 8.9), "alu_dark", .02)
    for s in (-1, 1):
        ang = math.atan2(hgt, w / 2)
        c = G(X0 + s * w / 4, F0, 9.05 + hgt / 2)
        b((w / 2 / math.cos(ang), d, .05), c, "skylight", 0, (0, -s * ang, 0))
        for i in range(6):
            b((w / 2 / math.cos(ang), .06, .09), (c[0], F0 - d / 2 + i * d / 5, c[2]), "alu_light", 0, (0, -s * ang, 0))
        for i in range(4):
            t = i / 3
            b((.06, d, .09), G(X0 + s * w / 2 * (1 - t), F0, 9.06 + hgt * t), "alu_light")
        face(mesh("end", [G(X0 - w / 2, F0 + s * d / 2, 9.05), G(X0 + w / 2, F0 + s * d / 2, 9.05), G(X0, F0 + s * d / 2, 9.05 + hgt)], [(0, 1, 2)], "alu_dark", False), (0, s, 0))
    solid((w, d, hgt), G(X0, F0, 9.3))
    X = 3.9
    b((.95, 7.6, 1.2), G(X, 4.6, 9.3), "panel_brown", .02, hard=True)
    for f in (.8, 8.6):
        b((1.3, 1.3, 6.9), G(-3.4, f, 4.0), "panel_brown", .01, hard=True)
    b((.95, 4.3, 6.9), G(X, 7.0, 4.0), "panel_brown", .01, hard=True); b((.95, 4.9, 3.9), G(X, 2.45, 5.5), "panel_brown", .01, hard=True)
    for f, q in ((.3, .6), (2.45, .9), (4.65, .6)):
        b((.95, q, 3.1), G(X, f, 2.05), "panel_brown", .01, hard=True)
    # Name on the west face, all lines starting at the building side.
    for body_, size, length, z in (("ÖZEL", .58, 1.15, 6.15), ("ÇERKEZKÖY OSB", 1.15, 5.7, 5.2), ("MESLEKİ ve TEKNİK ANADOLU LİSESİ", .62, 5.7, 4.2)):
        o = _bold(body_, size, length)
        place(o, (-X + .54, 2.6, z), (math.pi / 2, 0, math.pi / 2))
    # Platform, steps on three sides, ramp with handrails.
    b((11.4, 9.8, .6), G(.5, 4.9, .3), "granite", .01, hard=True)
    for i in range(3):
        h = .45 - i * .15
        b((11.4 + (i + 1) * .7, 9.8 + (i + 1) * .36, h), G(.5, 4.9 + (i + 1) * .18, h / 2), "granite", .01, hard=True)
    a = math.atan2(.6, 7.0)
    b((7.1, 1.7, .16), G(10.8, 2.4, .24), "granite", 0, (0, a, 0), True)
    for f in (1.55, 3.25):
        rod(G(7.3, f, 1.5), G(14.3, f, .95), .03, "steel"); rod(G(7.3, f, 1.1), G(14.3, f, .5), .02, "steel")
        for i in range(6):
            t = i / 5
            rod(G(7.3 + 7 * t, f, .6 * (1 - t)), G(7.3 + 7 * t, f, 1.5 - .55 * t), .028, "steel")
        solid((7.1, .06, 1.0), G(10.8, f, .8), (0, a, 0))
    for x, f, z in ((-3.4, 9.35, 4.6), (3.9, 9.25, 4.6), (22.15, 1.6, 4.6), (-22.15, 1.6, 4.6), (10.3, .5, 4.4), (-9.9, .5, 4.4)):
        b((.16, .34, .2), G(x, f, z), "plastic_white", .03, (.3, 0, .3)); rod(G(x, f - .2, z + .02), G(x, f - .45, z + .02), .025, "plastic_white")


def _fins(x, h, z0=0.0):
    for e in (-1, 1):
        b((.2, .30, h), (x + e * .87, .12, z0 + h / 2), "fin_dark", .015)


@prop(0, 1.2)
def cosb_bay():
    """Side walls of the front building: sage column with four windows, 4.75 m wide."""
    b((4.75, .12, ROOF), (0, 0, ROOF / 2), "panel_grey"); b((1.55, .1, ROOF - 1.5), (0, .06, (ROOF - 1.5) / 2), "panel_sage"); _fins(0, ROOF - 1.3)
    for k in range(4):
        z = 1.85 + k * FLOOR
        _window(0, .12, z, 1.35, 1.45, k == 1, True); _louvre(0, .13, z + 1.02, 1.5)
    b((4.75, .3, .35), (0, .02, ROOF - .1), "panel_dark", .02); rod((2.1, .16, 0), (2.1, .16, ROOF - .5), .06, "alu_light", 8)


@prop(0, 1.2)
def cosb_bay_hall():
    """Side of the small hall: three windows under a tall blank panel, deep fascia on top."""
    H = 14.4
    b((3.7, .12, H), (0, 0, H / 2), "panel_grey"); b((1.55, .1, H - 1.3), (0, .06, (H - 1.3) / 2), "panel_sage"); _fins(0, H - 1.25)
    for k in range(3):
        z = 1.85 + k * FLOOR
        _window(0, .12, z, 1.35, 1.45, k == 2, True); _louvre(0, .13, z + 1.02, 1.5)
    b((3.7, .7, 1.25), (0, .28, H - .62), "panel_grey", .02)


@prop(0, 1.4)
def cosb_gym():
    """Side of the large hall, 8.6 m wide: sage field with a glass band under the fascia."""
    H = 11.8
    b((8.6, .12, H), (0, 0, H / 2), "panel_grey"); b((5.2, .1, H - 1.4), (0, .06, (H - 1.4) / 2), "panel_sage")
    for e in (-1, 1):
        b((.24, .30, H - 1.2), (e * 2.7, .12, (H - 1.2) / 2), "fin_dark", .015)
    b((5.1, .06, 1.35), (0, .12, H - 2.2), "glass")
    for i in range(8):
        b((.07, .14, 1.35), (-2.55 + i * .729, .14, H - 2.2), "plastic_white")
    for x in (-1.5, 1.5):
        _window(x, .1, 6.5, 1.5, 1.5, False, True); _window(x, .1, 2.6, 1.4, .5)
    b((8.6, .7, 1.2), (0, .28, H - .6), "panel_grey", .02); rod((3.9, .16, 0), (3.9, .16, H - 1.2), .06, "alu_light", 8)


def _plain(floors, H):
    b((9.0, .12, H), (0, 0, H / 2), "panel_grey")
    for x in (-1.9, 1.9):
        b((1.5, .08, H - 2.0), (x, .04, (H - 2.0) / 2), "panel_sage")
        for k in range(floors):
            _window(-x, .07, 1.95 + k * FLOOR, 1.45, 1.5, (k + (x > 0)) % 3 == 0, True)
    b((9.0, .3, .35), (0, .02, H - .1), "panel_dark", .02); rod((4.3, .14, 0), (4.3, .14, H - .4), .06, "alu_light", 8)


@prop(0, 1.4)
def cosb_plain4():
    """Rear walls: windows in pairs with sage sheets between the floors, 9 m wide."""
    _plain(4, ROOF)


@prop(0, 1.4)
def cosb_plain3():
    _plain(3, 12.0)


@prop(1.0, .8)
def chiller():
    """Large cooling unit with two fans and ducts, as on the hall's annex."""
    b((3.6, 2.0, .25), (0, 0, .13), "steel_dark", .02); b((3.4, 1.9, 1.7), (0, 0, 1.1), "alu_light", .05, hard=True)
    for x in (-.85, .85):
        lathe([(.72, 0), (.76, .22), (.68, .22), (.66, .03), (0, .0)], (x, 0, 1.95), "steel_dark", 28)
        for k in range(6):
            a = math.tau * k / 6
            b((.6, .16, .02), (x + math.cos(a) * .33, math.sin(a) * .33, 2.03), "steel", 0, (.35, 0, a))
    for i in range(9):
        b((3.2, .03, .08), (0, .96, .5 + i * .14), "alu_dark", 0, (.5, 0, 0))
    for s in (-1, 1):
        tube([(s * 1.7, -.4, 1.4), (s * 2.5, -.4, 1.5), (s * 2.9, -.4, 1.1), (s * 2.9, -.4, 0)], .32, "alu_light", 5)
        solid((1.4, .7, 1.7), (s * 2.4, -.4, .9))


@prop(1.0, .7)
def generator():
    """Yellow generator set in a sound-proof housing."""
    b((6.0, 2.3, .3), (0, 0, .15), "steel_dark", .03); b((5.9, 2.2, 2.3), (0, 0, 1.45), "car_yellow", .06, hard=True)
    for i in range(4):
        b((1.2, .06, 1.7), (-2.1 + i * 1.4, 1.11, 1.45), "car_yellow", .02); b((.12, .08, .2), (-1.65 + i * 1.4, 1.15, 1.45), "paint_dark", .01)
    for i in range(8):
        b((.06, 1.7, .08), (2.97, 0, .8 + i * .17), "paint_dark", 0, (0, .5, 0))
    cyl(.12, .9, (-2.0, 0, 2.6), "steel", 14); b((.8, .02, .5), (.7, 1.15, 2.1), "paint_dark")


@prop(.35, .8)
def cosb_bust():
    """Portrait bust on a black tapered plinth, on a granite platform with the flags."""
    import bust
    b((8.6, 4.2, .28), (-2.6, 0, .14), "granite", .02, hard=True)
    v = lambda z, w, d: [(-w, -d, z), (w, -d, z), (w, d, z), (-w, d, z)]
    W0, W1, D0, D1, Z0, Z1 = .92, .44, .82, .42, .28, 2.34
    loft([v(Z0, W0, D0), v(Z1, W1, D1)], "granite_black"); b((W1 * 2 + .10, D1 * 2 + .10, .05), (0, 0, Z1 + .025), "granite_black", .008)
    solid((1.45, 1.3, 2.1), (0, 0, 1.33))
    lean = math.atan2(D0 - D1, Z1 - Z0)
    # Raised letters, slanted and set to and fro as on the original.
    for word, size, shift, z in (("TÜRK", .23, .05, 1.98), ("ÖĞÜN", .23, -.04, 1.72), ("ÇALIŞ", .23, .08, 1.46), ("GÜVEN", .23, -.02, 1.20), ("K. Atatürk", .13, -.08, .98)):
        cu = bpy.data.curves.new("x", "FONT")
        cu.body, cu.size, cu.extrude, cu.offset, cu.resolution_u, cu.shear = word, size, .012, .006 if size > .2 else .001, 5, .28 if size > .2 else .5
        cu.align_x, cu.align_y = "CENTER", "CENTER"
        from kit import _curve_mesh
        o = _curve_mesh(cu, "gold")
        place(o, (shift, D1 + (Z1 - z) * (D0 - D1) / (Z1 - Z0) + .012, z), (math.pi / 2 - lean, 0, math.pi))
    o = bust.build()
    k = 1.20
    place(o, (0, 0, Z1 + .05 + .583 * k), (0, 0, 0), (k, k, k))
    rod((0, -.05, Z1 + .05), (0, -.07, Z1 + .28), .05, "gold", 14); b((.26, .20, .03), (0, -.01, Z1 + .065), "gold", .006)
    solid((.5, .26, .32), (0, 0, Z1 + .24)); solid((.2, .26, .36), (0, .0, Z1 + .75))
    # Small light that shines up at it.
    lathe([(0, 0), (.07, 0), (.07, .02), (.03, .03), (.03, .22), (.0, .22)], (-.5, 1.45, .28), "alu_light", 14); lathe([(0, 0), (.12, .0), (.13, .03), (.10, .07), (0, .07)], (-.5, 1.45, .50), "alu_light", 18, (.5, 0, 0)); lathe([(0, .072), (.09, .072)], (-.5, 1.45, .50), "lamp_light", 18, (.5, 0, 0))


def _flag(kind):
    """Hoist at the origin, the cloth flies towards +X; both sides are drawn. 1.5 x 1 m."""
    n, m = 30, 16
    v = [(i / n * 1.5, 0, k / m) for i in range(n + 1) for k in range(m + 1)]
    f = [(i * (m + 1) + k, (i + 1) * (m + 1) + k, (i + 1) * (m + 1) + k + 1, i * (m + 1) + k + 1) for i in range(n) for k in range(m)]
    base = {"tr": "flag_red", "blue": "flag_blue", "red": "flag_red"}[kind]
    shapes = []
    disc = lambda x, z, r, k=40: [(x + math.cos(math.tau * i / k) * r, z + math.sin(math.tau * i / k) * r) for i in range(k)]
    if kind == "tr":                                         # proportions of the Turkish flag law
        moon = [(.5 + math.cos(a) * .25, .5 + math.sin(a) * .25) for a in [math.radians(36.9 + (360 - 73.8) * i / 40) for i in range(41)]]
        inner = [(.5625 + math.cos(a) * .2, .5 + math.sin(a) * .2) for a in [math.radians(48.6 + (360 - 97.2) * i / 40) for i in range(41)]]
        for i in range(40):
            shapes.append([moon[i], moon[i + 1], inner[i + 1], inner[i]])
        c = (.8208, .5)
        tips = [(c[0] - math.cos(math.tau * i / 5) * .125, c[1] - math.sin(math.tau * i / 5) * .125) for i in range(5)]
        k = .125 * .381966
        dents = [(c[0] - math.cos(math.tau * (i + .5) / 5) * k, c[1] - math.sin(math.tau * (i + .5) / 5) * k) for i in range(5)]
        for i in range(5):
            shapes += [[c, dents[i - 1], tips[i]], [c, tips[i], dents[i]]]
    elif kind == "blue":
        ring = disc(.75, .5, .26), disc(.75, .5, .19)
        for i in range(40):
            shapes.append([ring[0][i], ring[0][(i + 1) % 40], ring[1][(i + 1) % 40], ring[1][i]])
    else:
        o, q = [(.75, .85), (1.15, .5), (.75, .15), (.35, .5)], [(.75, .77), (1.06, .5), (.75, .23), (.44, .5)]
        for i in range(4):
            shapes.append([o[i], o[(i + 1) % 4], q[(i + 1) % 4], q[i]])
    for s in (1, -1):
        o = face(mesh("cloth", v, f, base, False), (0, s, 0)); place(o, (0, s * .002, 0))
        for p in shapes:
            face(mesh("sign", [(x, s * .008, z) for x, z in p], [tuple(range(len(p)))], "flag_white", False), (0, s, 0))


@prop(0, 9)
def flag_tr():
    _flag("tr")


@prop(0, 9)
def flag_blue():
    _flag("blue")


@prop(0, 9)
def flag_school():
    _flag("red")


@prop(1.2, 1)
def lamp_grey():
    """Galvanised yard lamp with one arm towards +Y."""
    b((.5, .5, .06), (0, 0, .03), "concrete", .01); lathe([(0, .05), (.085, .05), (.05, 5.6), (0, 5.6)], material="alu", sides=14); tube([(0, 0, 5.5), (0, .12, 5.72), (0, .7, 5.86)], .03, "alu")
    b((.2, .6, .1), (0, .95, 5.9), "alu_light", .04); b((.15, .42, .02), (0, .95, 5.84), "lamp_light"); lathe([(.074, 1.55), (.074, 1.85)], material="paint_yellow", sides=14)
    pillar(.08, 5.7); solid((.14, 1.2, .14), (0, .6, 5.85))


@prop(.9, .35)
def hedge():
    """Clipped hedge, 4 m long, 1.9 m high, along X."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=(4.0, 1.1, 1.9), verts=bm.verts)
    bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if abs((e.verts[0].co - e.verts[1].co).x) > 1], cuts=22, use_grid_fill=True)
    bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > .8], cuts=8, use_grid_fill=True)
    for q in bm.verts:
        p = q.co.copy()
        r = .10 * noise.noise(Vector((p.x * 3.1, p.y * 3.1, p.z * 3.1))) + .07 * noise.noise(p * 9.0)
        edge = 1 - .10 * max(0, abs(p.z) / .95 - .75) * 4 * (abs(p.y) / .55)
        q.co = Vector((p.x * 1.02, p.y * edge * (1 + r * 2.2), .95 + p.z * (1 + r * .9)))
    me = bpy.data.meshes.new("hedge"); bm.to_mesh(me); bm.free()
    link(bpy.data.objects.new("hedge", me), "hedge"); solid((4.0, 1.1, 1.9), (0, 0, .95))


# ---------------------------------------------------------------- racing gates
# Collision comes from GateBuilder; these are looks only, with the same outline.

OPENING, CLOTH = 2.6, .42


def _panel(cx, cz, length, height, material, upright=False, seed=0):
    """Fabric sleeve pulled over a frame: padded, with folds near the ends."""
    n, m = max(int(length / .07), 4), 10
    v, f = [], []
    for side in (1, -1):
        o = len(v)
        for i in range(n + 1):
            for k in range(m + 1):
                u, w = i / n * 2 - 1, k / m * 2 - 1
                pad = .034 * (1 - w ** 4) ** .5 * (1 - abs(u) ** 14) ** .5
                fold = .006 * noise.noise(Vector((i * .9 + seed, k * .22, side))) * (1 - w * w) * (.35 + abs(u) ** 3)
                p = (u * length / 2, side * (.006 + pad + fold), w * height / 2)
                v.append((cx - p[2], p[1], cz + p[0]) if upright else (cx + p[0], p[1], cz + p[2]))
        for i in range(n):
            for k in range(m):
                a = o + i * (m + 1) + k
                f.append((a, a + 1, a + m + 2, a + m + 1))
    front = len(v) // 2
    for i in range(n):       # closes the rim
        for k in (0, m):
            a = i * (m + 1) + k
            f.append((a, a + m + 1, front + a + m + 1, front + a))
    for k in range(m):
        for i in (0, n):
            a = i * (m + 1) + k
            f.append((a, a + 1, front + a + 1, front + a))
    return mesh("panel", v, f, material)


def _sandbag(x, y, turn):
    o = loft([section(y_, .13 * k, .0, .13 * (.55 + .45 * k), 3.2, 18) for y_, k in ((-.24, .35), (-.2, .8), (-.1, 1), (.1, 1), (.2, .8), (.24, .35))], "paint_dark")
    place(o, (x, y, 0), (0, 0, turn))


def _frame_gate(levels, fabric, light, width=OPENING):
    half = width / 2
    top = max(b_ + OPENING for b_ in levels) + CLOTH
    for i, low in enumerate(levels):
        mid, high = low + OPENING / 2, low + OPENING
        for s in (-1, 1):
            _panel(s * (half + CLOTH / 2), mid, OPENING + CLOTH * 2, CLOTH, fabric, True, i * 7 + s)
            rod((s * (half - .012), 0, low), (s * (half - .012), 0, high), .012, light, 8)
        _panel(0, high + CLOTH / 2, width - .01, CLOTH, fabric, False, i * 7 + 3)
        rod((-half, 0, high - .012), (half, 0, high - .012), .012, light, 8)
        if low > .3:
            tall = CLOTH - .2 if low < .45 else CLOTH
            _panel(0, low - CLOTH / 2 + .1 if low < .45 else low - CLOTH / 2 + .1, width - .01, tall, fabric, False, i * 7 + 5)
            rod((-half, 0, low + .1), (half, 0, low + .1), .012, light, 8)
    for s in (-1, 1):
        x = s * (half + CLOTH + .03)
        rod((x, 0, 0), (x, 0, top + .08), .032, "steel_dark", 14)
        lathe([(.036, 0), (.04, .01), (.034, .04), (0, .05)], (x, 0, top + .08), "plastic_red", 14)
        rod((x, -.75, .03), (x, .75, .03), .03, "steel_dark", 12)
        for y in (-.7, .7):
            rod((x, y, .05), (x, 0, 1.0), .018, "steel_dark", 10)
            _sandbag(x + s * .0, y * .78, .3 * s * y)
            lathe([(0, 0), (.036, 0), (.036, .06), (0, .06)], (x, y * 1.07 - .03, .03), "rubber", 12, (-math.pi / 2, 0, 0))
        for low in levels:
            for z in (low - .25, low + OPENING * .5, low + OPENING + .25):
                lathe([(.036, 0), (.042, .004), (.042, .05), (.036, .054)], (x, 0, z), "paint_red", 14)
                b((.09, .06, .035), (x - s * .05, 0, z + .027), "paint_dark", .006)


@prop(.6, .5)
def gate_square():
    _frame_gate([.9], "gate_fabric", "neon_red")


@prop(.6, .5)
def gate_start():
    _frame_gate([.35], "gate_start", "neon_white", 5.2)


@prop(.6, .5)
def gate_tower():
    _frame_gate([.35, .35 + OPENING + .62], "gate_fabric", "neon_red")


@prop(.7, 1)
def gate_arch():
    """Air-filled arch in red and white chambers with seams and a blower."""
    R, T = 1.85, .24
    pts = [Vector((R, 0, 0)), Vector((R, 0, .8)), Vector((R, 0, 1.6))] + [Vector((math.cos(math.pi * i / 12) * R, 0, 1.6 + math.sin(math.pi * i / 12) * R)) for i in range(1, 12)] + [Vector((-R, 0, 1.6)), Vector((-R, 0, .8)), Vector((-R, 0, 0))]
    n = 28
    for i in range(len(pts) - 1):
        p, q = pts[i], pts[i + 1]
        c0, c1 = Vector((0, 0, 1.6)), None
        rings = []
        for k in range(9):
            t = k / 8
            if p.z >= 1.59 and q.z >= 1.59:
                a0, a1 = math.atan2(p.z - 1.6, p.x), math.atan2(q.z - 1.6, q.x)
                a = a0 + (a1 - a0) * t
                c, along = Vector((math.cos(a) * R, 0, 1.6 + math.sin(a) * R)), Vector((-math.sin(a), 0, math.cos(a)))
            else:
                c, along = p.lerp(q, t), (q - p).normalized()
            r = T * (.86 + .14 * math.sin(math.pi * t) ** .45)
            side = along.cross(Vector((0, 1, 0))).normalized()
            rings.append([tuple(c + (side * math.cos(math.tau * j / n) + Vector((0, 1, 0)) * math.sin(math.tau * j / n)) * r) for j in range(n)])
        loft(rings, "paint_red" if i % 2 == 0 else "paint_white", False)
        if 0 < i:
            d = (pts[i + 1] - pts[i - 1]).normalized()
            lathe([(T * .84, -.012), (T * .885, 0), (T * .84, .012)], pts[i], "paint_dark", 28, d.to_track_quat("Z", "Y").to_euler())
    for s in (-1, 1):
        lathe([(0, 0), (.36, 0), (.36, .05), (.26, .09), (0, .09)], (s * R, 0, 0), "paint_dark", 28)
        for y in (-1, 1):
            rod((s * R, y * .2, 1.5), (s * (R + .55), y * 1.0, .02), .006, "steel", 5); _sandbag(s * (R + .55), y * 1.0, .4 * s)
    b((.34, .3, .3), (-R - .5, 0, .15), "plastic_orange", .05); rod((-R - .4, 0, .16), (-R - .1, 0, .18), .07, "paint_dark", 14)


@prop(.6, .5)
def gate_flag():
    """Feather flag on a bent pole."""
    P = lambda t: Vector((t ** 3 * .75, 0, 3.6 * t - .25 * t ** 4))
    tube([P(i / 12) for i in range(13)], .016, "steel_dark", 3, True, [1.4 - .9 * i / 12 for i in range(13)])
    n, m = 30, 8
    for part, (a, z, col) in enumerate(((.25, .46, "paint_red"), (.46, .60, "paint_white"), (.60, .985, "paint_red"))):
        v, f = [], []
        for i in range(n + 1):
            t = a + (z - a) * i / n
            s = (t - .15) / .85
            w = .66 * math.sin(math.pi * max(0, min(1, s)) ** .85) ** .8 + .03
            for k in range(m + 1):
                u = k / m
                v.append(tuple(P(t) + Vector((u * w, .05 * math.sin(u * 5 + t * 7) * u, -.07 * u))))
        for i in range(n):
            for k in range(m):
                q = i * (m + 1) + k
                f.append((q, q + 1, q + m + 2, q + m + 1))
        for flip in (0, 1):
            o = face(mesh("cloth", v, f, col), (0, -1 if flip else 1, 0)); place(o, (0, -.003 if flip else .003, 0))
    lathe([(0, 0), (.2, 0), (.2, .03), (.05, .07), (.03, .25), (0, .25)], (0, 0, 0), "paint_dark", 20)


def _mast(height, foot, head):
    """Conical galvanised lamp post with its flange and door."""
    b((foot * 3.6, foot * 3.6, .025), (0, 0, .0125), "alu", .004); lathe([(0, .02), (foot, .02), (foot * .97, .5), (head, height), (0, height)], material="alu", sides=16)
    for x, y in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        cyl(.018, .07, (x * foot * 1.45, y * foot * 1.45, .02), "steel", 8)
    b((foot * 1.1, .02, .42), (0, -foot * .93, .85), "alu_dark", .006); pillar(foot * .9, height)


def _head(x, z, s, tilt=.20):
    """Flat street light on an arm along X, s = side."""
    turn = (0, -s * tilt, 0)
    b((.72, .29, .055), (x, 0, z), "alu_dark", .018, turn); b((.40, .20, .045), (x - s * .08, 0, z + .045), "alu_dark", .012, turn); b((.46, .22, .012), (x + s * .06, 0, z - .032), "lamp_light", 0, turn)


@prop(1, 2)
def lamp_avenue():
    """Lamp of the central strip: two raised arms along X."""
    H = 10.6; _mast(H, .105, .048)
    for s in (-1, 1):
        tube([(0, 0, H - .12), (s * .25, 0, H), (s * 1.75, 0, H + .33)], .027, "alu"); _head(s * 2.05, H + .39, s)
        solid((2.4, .2, .16), (s * 1.2, 0, H + .22), (0, -s * .21, 0))


@prop(1, 2)
def lamp_road():
    """Lamp at the side of a road, one arm towards +X."""
    H = 8.6; _mast(H, .09, .042); tube([(0, 0, H - .12), (.22, 0, H), (1.45, 0, H + .27)], .025, "alu"); _head(1.75, H + .33, 1); solid((2.1, .2, .16), (1.05, 0, H + .2), (0, -.21, 0))


@prop(.8, 1)
def lamp_park():
    """Low lamp of the squares and car parks with a round flat shade."""
    H = 3.9; cyl(.11, .02, (0, 0, 0), "alu_dark", 18); lathe([(0, .01), (.058, .01), (.056, 1.0), (.038, 1.08), (.034, H - .18), (0, H - .18)], material="alu_dark", sides=14)
    lathe([(0, H - .20), (.05, H - .20), (.075, H - .12), (.075, H - .06), (0, H - .06)], material="alu_dark", sides=18); lathe([(0, H - .05), (.30, H - .05), (.33, H - .03), (.33, H), (.27, H + .035), (0, H + .055)], material="alu_light", sides=36); lathe([(0, H - .058), (.26, H - .058), (.26, H - .048), (0, H - .048)], material="lamp_light", sides=32)
    pillar(.05, H - .1); solid((.6, .6, .10), (0, 0, H), kind="cyl")


@prop(.8, .6)
def bollard():
    lathe([(0, 0), (.085, 0), (.085, .012), (.055, .015), (.055, .82), (.045, .85), (0, .86)], material="alu_dark", sides=18); lathe([(.0565, .66), (.0565, .74)], material="paint_white", sides=18); pillar(.056, .86)


@prop(1, .8)
def barrier_arm():
    """Barrier of a car park entrance, its arm along +X."""
    b((.34, .34, 1.06), (0, 0, .53), "paint_white", .025, hard=True); b((.38, .38, .05), (0, 0, 1.08), "paint_dark", .015); b((.06, .10, .24), (.10, .20, .92), "paint_dark", .01)
    for i in range(9):
        b((.44, .035, .085), (.42 + i * .44, .21, .93), "paint_red" if i % 2 else "paint_white", .008)
    solid((4.1, .06, .1), (2.2, .21, .93)); rod((4.15, .21, 0), (4.15, .21, .86), .022, "alu", 8, True); b((.12, .06, .06), (4.15, .21, .88), "paint_dark", .01)


# ---------------------------------------------------------------- parks and yards of the industrial zone

@prop(1.5, 1.2)
def goal_full():
    """Football goal in full size, 7.32 x 2.44 m, open towards +Y."""
    W, H, D, T = 7.32, 2.44, 2.0, 1.0; back = lambda z: -(T + (D - T) * (1 - z / H))
    for s in (-1, 1):
        x = s * W / 2; rod((x, 0, 0), (x, 0, H), .06, "paint_white", 14, True); tube([(x, 0, H), (x, -T, H), (x, -D, .05)], .025, "steel", 2, False); rod((x, 0, .03), (x, -D, .03), .025, "steel")
        for k in range(1, 8): z = k * H / 8; rod((x, 0, z), (x, back(z), z), .005, "net", 3)
        for k in range(1, 7): y = -k * D / 7; rod((x, y, .02), (x, y, H if -y <= T else H * (1 - (-y - T) / (D - T))), .005, "net", 3)
        solid((.03, D * .8, H * .8), (x, -D * .4, H * .4))
    rod((-W / 2, 0, H), (W / 2, 0, H), .06, "paint_white", 14, True); rod((-W / 2, -D, .03), (W / 2, -D, .03), .025, "steel")
    for i in range(38): x = -W / 2 + i * W / 37; tube([(x, 0, H), (x, -T, H), (x, -D, .05)], .005, "net", 0, False)
    for i in range(11): z = .1 + i * .232; rod((-W / 2, back(z), z), (W / 2, back(z), z), .005, "net", 3)
    for i in range(5): rod((-W / 2, -i * .2, H), (W / 2, -i * .2, H), .005, "net", 3)
    solid((W, .05, 2.6), (0, -1.5, H / 2), (-.39, 0, 0)); solid((W, T, .03), (0, -T / 2, H))


@prop(2, 1.5)
def gazebo():
    """Wooden arbour of the parks, 4 x 4 m, open on the side of +Y; the roof is painted ("body")."""
    b((3.9, 3.9, .10), (0, 0, .05), "paver", .01, hard=True)
    for x in (-1.7, 1.7):
        for y in (-1.7, 1.7):
            b((.13, .13, 2.3), (x, y, 1.25), "wood_light", .012, hard=True)
            for d in ((-1, 0), (0, -1)): rod((x, y, 1.95), (x + d[0] * math.copysign(.42, x), y + d[1] * math.copysign(.42, y), 2.34), .035, "wood_light", 6)
    for s in (-1, 1): b((3.8, .10, .16), (0, s * 1.7, 2.42), "wood_light", .01); b((.10, 3.8, .16), (s * 1.7, 0, 2.42), "wood_light", .01)
    R, E, P = 2.35, 2.46, 3.35; c = [(-R, -R), (R, -R), (R, R), (-R, R)]
    for i in range(4):
        (x0, y0), (x1, y1) = c[i], c[(i + 1) % 4]; n = 9
        for k in range(n):                                        # courses of boards, each lapping over the one below
            t0, t1 = k / n, (k + 1.12) / n; t1 = min(t1, 1); z = lambda t: E + (P - E) * t; lift = .035
            q = [(x0 * (1 - t0), y0 * (1 - t0), z(t0) + lift), (x1 * (1 - t0), y1 * (1 - t0), z(t0) + lift), (x1 * (1 - t1), y1 * (1 - t1), z(t1) + .012), (x0 * (1 - t1), y0 * (1 - t1), z(t1) + .012)]
            mesh("board", q + [(p[0], p[1], p[2] - .03) for p in q], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1)], "body", False)
        rod((x0, y0, E - .01), (0, 0, P - .03), .05, "wood_dark", 6)
    lathe([(0, P - .06), (.09, P - .06), (.07, P + .02), (.03, P + .05), (.05, P + .11), (0, P + .16)], material="wood_dark", sides=12)
    solid((3.4, 3.4, .5), (0, 0, 2.75)); solid((1.6, 1.6, .4), (0, 0, 3.1))
    for x, y, L, turn in ((0, -1.45, 3.1, 0), (-1.45, -.1, 2.8, 1), (1.45, -.1, 2.8, 1)):
        size = lambda a, w, h: (w, a, h) if turn else (a, w, h); b(size(L, .36, .05), (x, y, .50), "wood_light", .008, hard=True); o = math.copysign(.22, x or y) if x or y else 0
        for z in (.72, .90): b(size(L, .03, .12), (x + (o if turn else 0), y + (0 if turn else o), z), "wood_light", .006)
        for k in (-1, 1): b((.08, .08, .42), (x + (0 if turn else k * L * .42), y + (k * L * .42 if turn else 0), .29), "wood_dark", .006)
    b((1.3, .75, .05), (0, .1, .80), "wood_light", .01, hard=True); b((.12, .12, .72), (0, .1, .43), "wood_dark", .01)


@prop(1, .8)
def hydrant():
    lathe([(0, 0), (.15, 0), (.15, .03), (.10, .035), (.10, .10), (.085, .11), (.085, .60), (.115, .61), (.115, .65), (.10, .66), (.085, .74), (.04, .79), (.035, .84), (0, .85)], material="paint_red", sides=24)
    for s in (-1, 1): lathe([(0, .07), (.055, .07), (.055, .15), (.068, .155), (.068, .19), (0, .20)], (0, 0, .50), "paint_red", 16, (0, s * math.pi / 2, 0)); lathe([(0, .20), (.03, .20), (.03, .225), (0, .23)], (0, 0, .50), "steel", 5, (0, s * math.pi / 2, 0))
    lathe([(0, .07), (.07, .07), (.07, .16), (.085, .165), (.085, .205), (0, .215)], (0, 0, .38), "paint_red", 18, (-math.pi / 2, 0, 0)); pillar(.12, .85)


@prop(1.2, .8)
def waste_container():
    """Galvanised waste container of the municipality with a domed lid, 800 litres."""
    v = [(-.52, -.40, .20), (.52, -.40, .20), (.52, .40, .20), (-.52, .40, .20), (-.62, -.52, .98), (.62, -.52, .98), (.62, .52, .98), (-.62, .52, .98)]
    mesh("tub", v, [(3, 2, 1, 0), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], "steel", False)
    for k in range(5):
        for s in (-1, 1): x = -.44 + k * .22; rod((x * .98, s * .405, .24), (x * 1.16, s * .525, .96), .012, "steel", 5)
    for s in (-1, 1): b((1.32, .05, .05), (0, s * .53, .98), "steel", .008); b((.05, 1.1, .05), (s * .63, 0, .98), "steel", .008); rod((s * .66, -.16, .88), (s * .66, .16, .88), .014, "steel", 6)
    n = 12; arc = [(math.cos(math.pi * i / n) * .54, 1.0 + math.sin(math.pi * i / n) * .30) for i in range(n + 1)]
    mesh("lid", [(x, y, z) for x in (-.62, .62) for y, z in arc], [(i, i + 1, i + n + 2, i + n + 1) for i in range(n)] + [tuple(range(n, -1, -1)), tuple(range(n + 1, 2 * n + 2))], "steel")
    for x in (-.42, .42):
        for y in (-.30, .30): lathe([(0, -.025), (.085, -.025), (.095, -.015), (.095, .015), (.085, .025), (0, .025)], (x, y, .095), "rubber", 16, (0, math.pi / 2, 0)); b((.05, .03, .12), (x, y + .04, .16), "steel_dark")
    solid((1.24, 1.0, 1.1), (0, 0, .6)); solid((1.2, .7, .2), (0, 0, 1.2))


@prop(1.5, .8)
def recycling_bell():
    lathe([(0, .02), (.72, .02), (.76, .06), (.76, .72), (.72, .95), (.60, 1.28), (.42, 1.52), (.20, 1.66), (0, 1.70)], material="body", sides=36); lathe([(.765, .30), (.78, .31), (.78, .37), (.765, .38)], material="paint_white", sides=36)
    for a in (0, 1, 2): t = a * math.tau / 3 + math.pi / 2; lathe([(0, 0), (.12, 0), (.13, .05), (.11, .06), (0, .06)], (math.cos(t) * .62, math.sin(t) * .62, 1.14), "paint_dark", 18, (0, math.radians(62), t))
    tube([(-.12, 0, 1.68), (-.10, 0, 1.80), (.10, 0, 1.80), (.12, 0, 1.68)], .015, "steel", 2, False); pillar(.76, 1.0); solid((1.0, 1.0, .6), (0, 0, 1.3), kind="cyl")


@prop(1, .8)
def fountain():
    """Drinking fountain of a park: a stone block with a tap and a basin."""
    b((.90, .42, 1.05), (0, -.18, .525), "limestone", .02, hard=True); b((1.02, .52, .10), (0, -.18, 1.09), "limestone", .02); b((.74, .02, .62), (0, .035, .60), "marble", .006)
    b((.92, .50, .16), (0, .28, .08), "limestone", .02, hard=True); b((.74, .34, .02), (0, .30, .161), "paint_dark"); tube([(0, .04, .72), (0, .15, .73), (0, .17, .67)], .016, "steel", 3); lathe([(0, 0), (.03, 0), (.03, .02), (0, .02)], (0, .10, .745), "steel", 10)


@prop(2, 1.2)
def play_tower():
    """Wooden climbing tower with a gabled roof, a slide towards +Y and a swing."""
    for x in (-.65, .65):
        for y in (-1.3, 0): b((.11, .11, 2.35), (x, y, 1.175), "wood_light", .012, hard=True)
    b((1.42, 1.42, .06), (0, -.65, 1.20), "wood_light", .008, hard=True)
    for s in (-1, 1): mesh("roof", [(s * .92, -1.55, 2.18), (s * .92, .25, 2.18), (0, .25, 2.80), (0, -1.55, 2.80), (s * .92, -1.55, 2.14), (s * .92, .25, 2.14), (0, .25, 2.76), (0, -1.55, 2.76)], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (3, 7, 4, 0)] if s < 0 else [(3, 2, 1, 0), (4, 5, 6, 7), (1, 5, 4, 0), (2, 6, 5, 1), (0, 4, 7, 3)], "plastic_orange", False); solid((1.1, 1.8, .06), (s * .46, -.65, 2.48), (0, s * .593, 0))
    for y in (-1.28, -.02): mesh("gable", [(-.62, y, 2.20), (.62, y, 2.20), (0, y, 2.62)], [(0, 1, 2) if y < -1 else (2, 1, 0)], "plastic_yellow", False)
    for x in (-.65, .65):
        for k in range(7): b((.025, .10, .62), (x, -1.18 + k * .177, 1.56), "plastic_yellow" if k % 2 else "wood_light", .005)
        solid((.04, 1.3, .65), (x, -.65, 1.56))
    n = 12; way = [(.02 + 2.1 * t, 1.24 - 1.0 * (3 * t * t - 2 * t ** 3) - .0) for t in (i / n for i in range(n + 1))]; v = []
    for y, z in way: v += [(-.26, y, z + .16), (-.24, y, z), (.24, y, z), (.26, y, z + .16)]
    mesh("slide", v, [(i * 4 + k, i * 4 + k + 1, i * 4 + k + 5, i * 4 + k + 4) for i in range(n) for k in range(3)] + [(i * 4 + k + 4, i * 4 + k + 5, i * 4 + k + 1, i * 4 + k) for i in range(n) for k in range(3)], "plastic_green"); rod((0, 1.95, 0), (0, 1.95, .26), .03, "steel"); solid((.5, 2.2, .06), (0, 1.05, .74), (-.50, 0, 0))
    for k in range(6): rod((-.28, -1.42 - .02 * (5 - k), .2 + k * .19), (.28, -1.42 - .02 * (5 - k), .2 + k * .19), .02, "plastic_red", 8)
    for x in (-.30, .30): rod((x, -1.55, 0), (x, -1.36, 1.28), .028, "wood_light", 8)
    rod((.65, -.65, 2.10), (3.0, -.65, 2.10), .05, "wood_light", 10, True)
    for y in (-1.45, .15): rod((3.05, y, 0), (2.95, -.65, 2.14), .05, "wood_light", 10, True)
    for x in (1.35, 2.25):
        for d in (-.20, .20): rod((x + d, -.65, 2.08), (x + d, -.65, .48), .008, "steel", 5)
        b((.44, .18, .035), (x, -.65, .46), "plastic_red", .012)


@prop(2, 1.5)
def pole_transformer():
    """Concrete pole with a transformer on brackets, as the grid company puts beside the roads."""
    H = 10.0; lathe([(0, 0), (.19, 0), (.115, H), (0, H)], material="concrete", sides=16); pillar(.17, H)
    b((1.9, .10, .10), (0, .14, 5.0), "steel_dark"); b((1.9, .10, .10), (0, -.14, 5.0), "steel_dark"); b((1.15, .72, .90), (0, .52, 5.55), "paint_grey", .03, hard=True); b((1.22, .80, .06), (0, .52, 6.02), "paint_grey", .015)
    for s in (-1, 1):
        for k in range(8): b((.02, .10, .72), (-.46 + k * .13, .52 + s * .41, 5.52), "paint_grey")
    for k in range(3): lathe([(0, 0), (.05, 0), (.03, .04), (.055, .07), (.03, .11), (.055, .14), (.03, .18), (.02, .30), (0, .30)], (-.36 + k * .36, .52, 6.05), "marble", 12); tube([(-.36 + k * .36, .52, 6.34), (-.45 + k * .45, .30, 7.6), (-.75 + k * .75, .08, 9.30)], .008, "paint_dark", 4, False)
    b((1.8, .09, .09), (0, .13, 9.2), "steel_dark"); b((1.5, .09, .09), (0, .13, 7.6), "steel_dark"); b((.5, .26, .75), (0, .24, 1.75), "paint_grey", .02)
    for k in range(3): lathe([(0, 0), (.045, 0), (.03, .05), (.055, .08), (.03, .13), (.04, .19), (0, .21)], (-.75 + k * .75, .13, 9.25), "marble", 12)
    rod((.08, .16, 2.1), (.10, .16, 5.0), .03, "paint_dark")


@prop(1, .8)
def tennis_net():
    W = 12.8
    for s in (-1, 1): rod((s * W / 2, 0, 0), (s * W / 2, 0, 1.09), .04, "paint_green", 12, True)
    n = 24; z = lambda x: .914 + .156 * abs(2 * x / W) ** 1.5; v = [(-W / 2 + W * i / n, 0, h(-W / 2 + W * i / n)) for i in range(n + 1) for h in (z, lambda x: z(x) - .06)]
    for s in (-1, 1): mesh("tape", [(p[0], s * .006, p[2]) for p in v], [(i * 2, i * 2 + 1, i * 2 + 3, i * 2 + 2)[::-s] for i in range(n)], "paint_white", False)
    for k in range(1, 9): tube([(-W / 2 + W * i / 12, 0, z(-W / 2 + W * i / 12) * k / 9) for i in range(13)], .003, "net", 0, False)
    for i in range(90): x = -W / 2 + W * (i + .5) / 90; rod((x, 0, .03), (x, 0, z(x) - .05), .003, "net", 3)
    b((.05, .012, .9), (0, 0, .455), "paint_white"); solid((W, .04, .95), (0, 0, .475))


def surface_colours(root):
    """Preview colours straight from the game's own list."""
    src = open(os.path.join(root, "scripts/environment/surface_library.gd")).read()
    lin = lambda c: ((c + .055) / 1.055) ** 2.4 if c > .04045 else c / 12.92
    for n, h, rough, metal in re.findall(r'"(\w+)": \[Pattern\.\w+, Color\("(\w+)"\), Color\("\w+"\), ([\d.]+), ([\d.]+)', src):
        PREVIEW[n] = (*(lin(int(h[i:i + 2], 16) / 255) for i in (0, 2, 4)), float(metal), float(rough))
    PREVIEW["glass"], PREVIEW["body"] = (.02, .03, .04, .3, .08), (.55, .03, .02, 0, .35)
    PREVIEW["trailer"] = PREVIEW["paint_white"]


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    root, preview, names = a[0], (a[1] if len(a) > 1 else "-"), a[2:]
    for name in names or PROPS:
        build, ao, split = PROPS[name]
        reset(); surface_colours(root); _solids.clear()
        build()
        o = join([x for x in bpy.context.scene.objects if x.type == "MESH" and not x.name.startswith("mesh_")], name)
        hidden = [x for x in _solids if x.type == "MESH"]
        for x in hidden:
            x.hide_render = True
        split_large(o, split)
        if ao:
            finish(o, ao, samples=24)
        else:                                  # thin sheets seen from both sides: no baked shade
            uv_box(o); sharp(o)
            c = o.data.color_attributes.new("AO", "BYTE_COLOR", "CORNER")
            c.data.foreach_set("color_srgb", [1.0] * (len(c.data) * 4))
            o.data.color_attributes.active_color = c
        for x in hidden:
            x.hide_render = False
        export([o, *_solids], os.path.join(root, "assets/models/props/%s.glb" % name))
        if preview != "-":
            for x in hidden:
                x.hide_render = True
            box_ = [Vector(c) for c in o.bound_box]
            c = sum(box_, Vector()) / 8
            studio(os.path.join(preview, name + ".png"), c, max((p - c).length for p in box_) * 1.35, (480, 360), samples=12)
