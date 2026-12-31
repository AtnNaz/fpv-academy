"""Builds the drone frames and propellers.
   Blender -b --factory-startup --python tools/blender/drones.py -- <assets/models/drones> [preview folder] [name ...]

Every frame is modelled at the size of a 5-inch quad (arm 0.11 m); the game scales
it to the real arm length. Heights match scripts/drone/drone_visual.gd: propellers
turn at z = 0.0135 above the motor position.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from kit import *  # noqa

ARM = .11
M = ARM / math.sqrt(2)
MOTORS = [(M, M), (-M, M), (M, -M), (-M, -M)]


def motor(x, y, r=.0140, h=.0190, z=-.0095, screws=True):
    """Outrunner: base, copper windings, bell with cooling slots, shaft and prop nut."""
    lathe([(0, 0), (r * .96, 0), (r * .96, .0022), (r * .80, .0030), (r * .42, .0032), (r * .42, .0050), (0, .0050)], (x, y, z), "black", 28)
    for i in range(12):
        a = math.tau * i / 12
        box((r * .30, r * .26, h * .34), (x + math.cos(a) * r * .70, y + math.sin(a) * r * .70, z + h * .34), "copper", r * .07, 1, (0, 0, a))
    lathe([(r * .55, h * .16), (r * .55, h * .52)], (x, y, z), "steel", 20)
    lathe([(r * .90, h * .30), (r, h * .33), (r, h * .80), (r * .97, h * .86), (r * .90, h * .90), (r * .90, h * .80), (r * .90, h * .30)], (x, y, z), "metal_accent", 36)
    n = 7                                                  # spokes of the bell
    for i in range(n):
        a = math.tau * i / n
        plate(rounded([(r * .24, -r * .13), (r * .93, -r * .22), (r * .93, r * .22), (r * .24, r * .13)], r * .05, 2), h * .10, (), (x, y, z + h * .86), "metal_accent", .0002, (0, 0, a))
    lathe([(0, h * .80), (r * .40, h * .80), (r * .40, h * .93), (r * .30, h * .99), (0, h * .99)], (x, y, z), "metal_accent", 20)
    cyl(.0025, .0125, (x, y, z + h * .95), "steel", 14)
    lathe([(0, 0), (.0056, 0), (.0056, .0008), (.0046, .0012), (.0044, .0044), (.0032, .0056), (.0026, .0056), (0, .0056)], (x, y, z + .0268), "accent", 6)
    for i in range(4 if screws else 0):
        a = math.tau * (i + .5) / 4
        screw((x + math.cos(a) * r * .62, y + math.sin(a) * r * .62, -.0175), .0021, .0013, "steel", True)


def arm(x, y, width=.0085, thick=.005, z=-.0120, end=.0150, taper=1.0):
    a, L = math.atan2(y, x), math.hypot(x, y)
    w, t = width, width * taper
    p = [(.008, -.0115), (.030, -w * 1.15), (.046, -w), (L - .021, -t * .82), (L - .010, -end * .98), (L + .004, -end), (L + .013, -end * .62),
         (L + .0165, 0), (L + .013, end * .62), (L + .004, end), (L - .010, end * .98), (L - .021, t * .82), (.046, w), (.030, w * 1.15), (.008, .0115)]
    holes = [circle(L, 0, .0036, 14)] + [circle(L + math.cos(math.tau * (i + .5) / 4) * .0088, math.sin(math.tau * (i + .5) / 4) * .0088, .0016, 8) for i in range(4)]
    plate(rounded(p, .004, 3), thick, holes, (0, 0, z), "carbon", .0005, (0, 0, a))


def motor_wires(x, y, z=-.0083, wrap="rubber"):
    a, L = math.atan2(y, x), math.hypot(x, y)
    c, s = math.cos(a), math.sin(a)
    at = lambda u, v, h: (u * c - v * s, u * s + v * c, h)
    for k in (-1, 0, 1):
        tube([at(L - .012, k * .0026, z + .0012), at(L - .024, k * .0025, z), at(.058, k * .0024, z), at(.036, k * .0030, z + .0010), at(.020, k * .0032, z + .0060)], .00115, "black", 2)
    for u in (.052, L - .028):                             # tape round arm and wires
        box((.0075, .0180, .0092), at(u, 0, z - .0030), wrap, .0012, 2, (0, 0, a))


def stack(z=-.0095, size=.0305):
    """Flight controller and speed controller boards with their parts."""
    h = size / 2
    for zz, comps in ((z + .0045, 0), (z + .0125, 1)):
        plate(rounded([(-h - .003, -h - .003), (h + .003, -h - .003), (h + .003, h + .003), (-h - .003, h + .003)], .003), .0016,
              [circle(sx * h, sy * h, .0019, 10) for sx in (-1, 1) for sy in (-1, 1)], (0, 0, zz), "pcb", .0002)
        if comps:
            box((.0072, .0072, .0010), (0, .002, zz + .0013), "black", .0002, 1, (0, 0, math.pi / 4))
            box((.0036, .0036, .0010), (-.0080, .0070, zz + .0013), "black", .0002, 1)
            box((.0080, .0055, .0030), (h - .001, -.002, zz + .0022), "steel", .0008, 2)
            for i in range(9):
                box((.0016, .0009, .0008), (-.011 + i * .0026, -.0105, zz + .0012), "gold" if i % 3 else "label", 0)
            for i in range(6):
                box((.0011, .0018, .0007), (.0085, .0050 + i * .0016 - .004, zz + .0011), "gold", 0)
        else:
            for sx in (-1, 1):
                for i in range(4):
                    box((.0046, .0052, .0012), (sx * .0118, -.0105 + i * .0070, zz + .0014), "black", .0002, 1)
        for sx in (-1, 1):
            for sy in (-1, 1):
                cyl(.0026, .0045, (sx * h, sy * h, zz - .0050), "rubber", 12, .0006)
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl(.0014, .0250, (sx * h, sy * h, z - .004), "steel", 10)
    lathe([(0, 0), (.0043, 0), (.0043, .0118), (.0036, .0126), (0, .0126)], (0, -.0235, z + .0070), "battery", 18, (math.pi / 2, 0, 0))


def camera(y=.0720, z=.0010, tilt=24, size=.0190, mount="accent"):
    objs = len(bpy.context.scene.objects)
    s = size
    o = [box((s, s * .86, s), (0, 0, 0), "black", .0012, 2)]
    for i in range(4):
        o.append(box((s * 1.02, s * .05, s * .82), (0, -s * .10 - i * s * .09, 0), "rubber"))
    o.append(lathe([(0, 0), (s * .44, 0), (s * .44, s * .20), (s * .38, s * .24), (s * .38, s * .42), (s * .45, s * .46), (s * .45, s * .62), (s * .33, s * .62), (s * .30, s * .52), (0, s * .52)], (0, s * .43, 0), "black", 28, (-math.pi / 2, 0, 0)))
    for i in range(18):                                    # focus ring grip
        a = math.tau * i / 18
        o.append(box((s * .05, s * .13, s * .035), (math.cos(a) * s * .45, s * .97, math.sin(a) * s * .45), "black", 0, 1, (0, -a, 0)))
    o.append(lathe([(0, s * .60), (s * .16, s * .585), (s * .29, s * .52)], (0, s * .43, 0), "lens", 24, (-math.pi / 2, 0, 0)))
    r = Matrix.Translation((0, y, z)) @ Matrix.Rotation(math.radians(tilt), 4, "X")
    for k in o:
        k.data.transform(r)
    for sx in (-1, 1):
        p = [(-.012, -.0135), (.010, -.0135), (.0135, -.004), (.0125, .010), (.004, .0145), (-.012, .0145)]
        plate(rounded(p, .003), .0026, [circle(0, 0, .0016, 10)], (sx * (s * .5 + .0022), y, z), mount, .0005, (math.pi / 2, 0, math.pi / 2))
        screw_side = lathe([(0, .0012), (.0012, .0012), (.0022, .0008), (.0024, 0)], material="steel", sides=12)
        place(screw_side, (sx * (s * .5 + .0035), y, z), (0, sx * math.pi / 2, 0))


def battery(w=.0360, l=.0780, h=.0340, y=-.0040, z=.0195, lines=("1300", "6S 22.2V"), lead=True):
    c = z + h / 2
    box((w, l, h), (0, y, c), "battery", .0042, 3)
    for i in (1, 2):                                       # cells showing through the wrap
        box((w + .0004, l - .010, .0005), (0, y, z + h * i / 3), "black")
    for sx in (-1, 1):
        box((.0003, l * .52, h * .56), (sx * (w / 2 + .0001), y + l * .06, c), "label", 0)
        text(lines[0], h * .33, (sx * (w / 2 + .0004), y + l * .06, c + h * .10), (math.pi / 2, 0, sx * math.pi / 2), "accent")
        text(lines[1], h * .15, (sx * (w / 2 + .0004), y + l * .06, c - h * .15), (math.pi / 2, 0, sx * math.pi / 2), "black")
    text("FPV AKADEMİ", w * .165, (0, y + l * .33, z + h + .0002), (0, 0, 0), "label")
    p = [(-w / 2 - .0012, z - .004), (-w / 2 - .0012, z + h + .0012), (w / 2 + .0012, z + h + .0012), (w / 2 + .0012, z - .004)]
    ring = rounded(p, .0045, 5)
    inner = rounded([(-w / 2 - .0002, z - .004), (-w / 2 - .0002, z + h + .0002), (w / 2 + .0002, z + h + .0002), (w / 2 + .0002, z - .004)], .0042, 5)
    n = len(ring)
    for y0 in (y - .006, ):
        v = [(a, y0 - .0085, b) for a, b in ring] + [(a, y0 + .0085, b) for a, b in ring] + [(a, y0 - .0085, b) for a, b in inner] + [(a, y0 + .0085, b) for a, b in inner]
        f = [(i, i + 1, n + i + 1, n + i) for i in range(n - 1)] + [(2 * n + i, 3 * n + i, 3 * n + i + 1, 2 * n + i + 1) for i in range(n - 1)]
        f += [(i, 2 * n + i, 2 * n + i + 1, i + 1) for i in range(n - 1)] + [(n + i, n + i + 1, 3 * n + i + 1, 3 * n + i) for i in range(n - 1)]
        mesh("strap", v, f, "accent")
        box((.0150, .0200, .0022), (0, y0, z + h + .0022), "black", .0007, 2)
        box((.0105, .0040, .0030), (0, y0, z + h + .0026), "steel", .0005, 1)
    if lead:
        e = y - l / 2
        for k, m in ((-1, "black"), (1, "wire_red")):
            tube([(k * .0052, e + .002, c + .004), (k * .0058, e - .012, c + .002), (k * .0050, e - .020, c - .012), (k * .0036, e - .013, z - .004)], .0021, m, 3)
        box((.0160, .0085, .0110), (0, e - .0110, z - .0075), "gold", .0012, 2)
        for k in range(5):
            tube([(-.0120 + k * .0014, e + .001, c + .008), (-.0125 + k * .0015, e - .008, c + .010), (-.0130 + k * .0016, e - .010, c - .002)], .0005, "wire_red" if k == 4 else "black", 1)
        box((.0100, .0040, .0060), (-.0098, e - .0100, c - .005), "label", .0006, 1)


def antenna(y=-.0790, z=.004, height=.052, lean=24, cap="accent"):
    r = Matrix.Translation((-.0050, y, z)) @ Matrix.Rotation(math.radians(lean), 4, "X")
    o = [lathe([(0, 0), (.0034, 0), (.0034, .0060), (.0026, .0068), (0, .0068)], material="gold", sides=6),
         cyl(.0016, height - .012, (0, 0, .0065), "black", 12),
         lathe([(0, 0), (.0070, 0), (.0092, .0018), (.0095, .0068), (.0086, .0112), (.0060, .0138), (0, .0146)], (0, 0, height - .0070), cap, 26)]
    for k in o:
        k.data.transform(r)


def receiver_tubes(y=-.066, z=-.013):
    for sx in (-1, 1):
        tube([(sx * .014, y, z), (sx * .026, y - .016, z + .012), (sx * .034, y - .030, z + .034)], .0011, "black", 2)
        tube([(sx * .034, y - .030, z + .034), (sx * .0355, y - .0325, z + .038)], .0016, "accent", 2, False)


def leds(y=-.0800, z=0.0, w=.026):
    box((w, .0014, .0070), (0, y, z), "pcb", .0002, 1)
    for i in range(4):
        box((.0042, .0012, .0042), ((i - 1.5) * w * .24, y - .0009, z), "led", .0004, 1)


def bumpers(material="accent"):
    for x, y in MOTORS:
        a = math.atan2(y, x)
        ring = [(ARM + math.cos(t) * r, math.sin(t) * r) for r, ts in ((.0205, [i / 10 * 1.7 - .85 for i in range(11)]), (.0172, [.85 - i / 10 * 1.7 for i in range(11)])) for t in ts]
        plate(rounded(ring, .0012, 1), .0085, (), (0, 0, -.0115), material, .0008, (0, 0, a))


def body(width, length, posts, top_z=.0165, bottom_z=-.0162, cut=True, material="carbon"):
    """Bottom and top plate on aluminium posts."""
    for z, t, k in ((bottom_z, .0030, 1.0), (top_z, .0025, .90)):
        w, l = width * k, length * (1 if k == 1 else .96)
        half = [(.50, 1.0), (.92, .88), (.92, .50), (.70, .34), (1.0, .15), (1.0, -.15), (.70, -.34), (.92, -.50), (.92, -.88), (.50, -1.0)]
        o = [(a * w, b * l) for a, b in half] + [(-a * w, b * l) for a, b in reversed(half)]
        holes = [circle(sx * px, py, .0017, 10) for px, py in posts for sx in (-1, 1)]
        if cut:
            holes += [rounded([(-w * .36, y0), (w * .36, y0), (w * .36, y1), (-w * .36, y1)], .004) for y0, y1 in ((l * .60, l * .84), (-l * .84, -l * .60))]
            holes.append(rounded([(-w * .46, -l * .10), (w * .46, -l * .10), (w * .46, l * .10), (-w * .46, l * .10)], .005))
        plate(rounded(o, .004, 3), t, holes, (0, 0, z), material, .0004)
    for px, py in posts:
        for sx in (-1, 1):
            x, h = sx * px, top_z - bottom_z - .0028
            lathe([(.0026, 0), (.0026, h * .30), (.0021, h * .36), (.0021, h * .64), (.0026, h * .70), (.0026, h)], (x, py, bottom_z + .0015), "accent", 12)
            screw((x, py, top_z + .0012))
            screw((x, py, bottom_z - .0015), down=True)


def freestyle():
    body(.0240, .0780, [(.0165, .0660), (.0165, .0320), (.0165, -.0320), (.0165, -.0660)])
    for x, y in MOTORS:
        arm(x, y); motor(x, y); motor_wires(x, y)
    bumpers(); stack(); camera(); battery(); antenna(); receiver_tubes(); leds()


def race():
    """Slim racer: narrow body, moulded nose pod, low battery, vertical tail fin."""
    body(.0185, .0740, [(.0122, .0600), (.0122, -.0300), (.0122, -.0620)], .0130)
    for x, y in MOTORS:
        arm(x, y, .0066, .0060, -.0120, .0140, .9); motor(x, y, .0145, .0190); motor_wires(x, y)
    stack(-.0105, .0220)
    camera(.0700, .0000, 34, .0170, "black")
    # Pod: a shell lofted along the body.
    rows = [(.0830, .0060, -.0060, .0030), (.0760, .0135, -.0130, .0120), (.0600, .0168, -.0138, .0190), (.0420, .0176, -.0138, .0205), (.0300, .0172, -.0130, .0180)]
    n, v, f = 18, [], []
    for y, w, lo, hi in rows:
        for i in range(n):
            a = math.pi * (i / (n - 1))
            c, s = math.cos(a), math.sin(a)
            v.append((math.copysign(abs(c) ** .62, c) * w, y, lo + (hi - lo) * s ** .62))
    for r in range(len(rows) - 1):
        for i in range(n - 1):
            if r == 0 and 5 <= i <= 11:
                continue                                   # opening for the lens
            f.append((r * n + i, r * n + i + 1, (r + 1) * n + i + 1, (r + 1) * n + i))
    shell = mesh("pod", v, f, "accent")
    s = shell.modifiers.new("s", "SOLIDIFY"); s.thickness = .0012
    b = shell.modifiers.new("b", "SUBSURF"); b.levels = b.render_levels = 1
    apply(shell)
    battery(.0340, .0720, .0300, -.0100, .0148, ("1200", "6S 22.2V"))
    p = [(-.012, 0), (.014, 0), (.004, .024), (-.013, .030)]
    plate(rounded(p, .003), .0022, (), (0, -.0730, .0130), "accent", .0005, (math.pi / 2, 0, math.pi / 2))
    antenna(-.0770, .002, .040, 34, "black"); leds(-.0760, -.002, .020)


def cruiser():
    """Long-range frame: long body, HD camera, GPS mast, big battery."""
    body(.0250, .0900, [(.0170, .0780), (.0170, .0360), (.0170, -.0360), (.0170, -.0780)])
    for x, y in MOTORS:
        arm(x, y, .0095, .0060); motor(x, y, .0132, .0175, -.0090); motor_wires(x, y)
    bumpers("rubber"); stack(); camera(.0840, .0010, 16)
    battery(.0400, .0880, .0380, -.0170, .0195, ("4000", "6S Li-Ion"))
    box((.0290, .0200, .0260), (0, .0560, .0345), "black", .0028, 3, (math.radians(8), 0, 0))
    lathe([(0, .0040), (.0070, .0036), (.0078, .0006), (.0082, 0)], (.0050, .0668, .0370), "lens", 22, (-math.pi / 2 + math.radians(8), 0, 0))
    box((.0330, .0170, .0040), (0, .0560, .0200), "accent", .0012, 2)
    cyl(.0020, .0400, (0, -.0830, .0150), "carbon", 12)
    lathe([(0, 0), (.0098, 0), (.0105, .0012), (.0105, .0052), (.0092, .0070), (0, .0074)], (0, -.0830, .0550), "black", 26)
    cyl(.0050, .0004, (0, -.0830, .0623), "label", 20)
    antenna(-.0930, .003, .050, 30); receiver_tubes(-.0760); leds(-.0915)


def apply(o):
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    o.modifiers.clear()
    o.data = me
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))


def canopy(material="accent", top=.0430):
    """Moulded cover of a small indoor drone, with the camera looking out."""
    n, v, f = 26, [], []
    rows = [(.0000, 1.00), (.0080, .99), (.0180, .92), (.0280, .76), (.0360, .52), (.0405, .26), (top, .0)]
    for h, k in rows:
        for i in range(n):
            a = math.tau * i / n
            v.append((math.cos(a) * .0330 * k, math.sin(a) * .0420 * k + .004, h - .004))
    for r in range(len(rows) - 1):
        for i in range(n):
            j = (i + 1) % n
            mid = (i + .5) / n
            if 1 <= r <= 3 and .16 < mid < .34:
                continue                                   # window for the lens
            if 1 <= r <= 2 and (.42 < mid < .50 or 0 < mid < .08 or .66 < mid < .84):
                continue                                   # cooling openings
            f.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
    o = mesh("canopy", v, f, material)
    s = o.modifiers.new("s", "SOLIDIFY"); s.thickness = .0020; s.offset = -1
    b = o.modifiers.new("b", "SUBSURF"); b.levels = b.render_levels = 1
    apply(o)
    camera(.0360, .0130, 14, .0170, "black")


def micro_common(z=-.0150):
    box((.0380, .0600, .0170), (0, -.0020, z - .0105), "battery", .0040, 3)
    box((.0384, .0240, .0100), (0, .0040, z - .0105), "label", .0006, 1)
    text("1S 450", .0085, (0.0194, .0040, z - .0105), (math.pi / 2, 0, math.pi / 2), "accent")
    text("1S 450", .0085, (-0.0194, .0040, z - .0105), (math.pi / 2, 0, -math.pi / 2), "accent")
    for k, m in ((-1, "black"), (1, "wire_red")):
        tube([(k * .004, -.0310, z - .010), (k * .005, -.0450, z - .006), (k * .004, -.0420, z + .010), (k * .003, -.0280, z + .012)], .0020, m, 2)
    plate(rounded([(-.026, -.026), (.026, -.026), (.026, .026), (-.026, .026)], .005), .0022, (), (0, 0, z + .0080), "pcb", .0003)
    tube([(-.010, -.030, z + .010), (-.014, -.050, z + .030), (-.015, -.058, z + .052)], .0010, "black", 2)


def micro_ducted():
    for x, y in MOTORS:
        motor(x, y, .0125, .0170, -.0090)
        lathe([(.0688, -.0130), (.0730, -.0135), (.0742, -.0100), (.0740, .0180), (.0762, .0235), (.0752, .0262), (.0722, .0262), (.0694, .0222), (.0688, .0150), (.0688, -.0130)], (x, y, 0), "black", 56)
        lathe([(.0744, .0060), (.0750, .0064), (.0750, .0120), (.0744, .0124)], (x, y, 0), "accent", 56)
        lathe([(0, -.0150), (.0150, -.0150), (.0160, -.0135), (.0150, -.0110), (0, -.0105)], (x, y, 0), "black", 24)
        for i in range(3):                                 # struts holding the motor
            a = math.atan2(-y, -x) + math.tau * i / 3
            c, s = math.cos(a), math.sin(a)
            box((.0580, .0052, .0042), (x + c * .0420, y + s * .0420, -.0125), "black", .0012, 2, (0, 0, a))
    for sx, sy in ((0, 1), (0, -1), (1, 0), (-1, 0)):      # bridges between neighbouring ducts
        box((.020 if sx == 0 else .010, .010 if sx == 0 else .020, .0180), (sx * M, sy * M, .004), "black", .0025, 2)
    for a in range(4):
        t = math.pi / 4 + a * math.pi / 2
        box((.0440, .0100, .0050), (math.cos(t) * .030, math.sin(t) * .030, -.0110), "black", .0015, 2, (0, 0, t))
    micro_common(); canopy()


def micro_open():
    for x, y in MOTORS:
        arm(x, y, .0060, .0050, -.0115, .0135, .85); motor(x, y, .0125, .0170, -.0090); motor_wires(x, y, -.0078, "accent")
    plate(rounded([(-.030, -.034), (.030, -.034), (.030, .034), (-.030, .034)], .012), .0040, [circle(0, 0, .010, 20)], (0, 0, -.0115), "carbon", .0004)
    micro_common(); canopy()


def cine_ducted():
    """Cinema drone: foam-lined ducts and a damped HD camera in front."""
    body(.0230, .0640, [(.0160, .0520), (.0160, -.0520)], .0140, cut=False)
    for x, y in MOTORS:
        motor(x, y, .0145, .0190)
        lathe([(.0668, -.0140), (.0740, -.0150), (.0772, -.0110), (.0772, .0170), (.0740, .0230), (.0690, .0210), (.0672, .0140), (.0664, .0020), (.0668, -.0140)], (x, y, 0), "rubber", 60)
        lathe([(.0773, -.0040), (.0776, -.0034), (.0776, .0064), (.0773, .0070)], (x, y, 0), "accent", 60)
        lathe([(0, -.0160), (.0170, -.0160), (.0178, -.0145), (.0168, -.0110), (0, -.0105)], (x, y, 0), "black", 26)
        for i in range(4):
            a = math.atan2(-y, -x) + math.tau * i / 4
            c, s = math.cos(a), math.sin(a)
            box((.0540, .0064, .0052), (x + c * .0420, y + s * .0420, -.0130), "carbon", .0010, 2, (0, 0, a))
    for a in range(4):
        t = math.pi / 4 + a * math.pi / 2
        box((.0560, .0150, .0050), (math.cos(t) * .030, math.sin(t) * .030, -.0130), "carbon", .0012, 2, (0, 0, t))
    stack(-.0105); camera(.0600, -.0010, 12, .0170, "black")
    battery(.0360, .0700, .0320, -.0200, .0170, ("1100", "6S 22.2V"))
    box((.0400, .0300, .0040), (0, .0420, .0175), "carbon", .0010, 1)
    for sx in (-1, 1):
        for sy in (-1, 1):
            lathe([(0, 0), (.0030, .0004), (.0044, .0030), (.0030, .0056), (0, .0060)], (sx * .0150, .0420 + sy * .0100, .0192), "accent", 14)
    box((.0400, .0260, .0300), (0, .0430, .0410), "black", .0030, 3)
    lathe([(0, 0), (.0110, 0), (.0118, .0010), (.0118, .0050), (.0100, .0060), (.0090, .0048), (0, .0048)], (.0070, .0560, .0430), "black", 28, (-math.pi / 2, 0, 0))
    lathe([(0, .0056), (.0060, .0052), (.0088, .0044)], (.0070, .0560, .0430), "lens", 24, (-math.pi / 2, 0, 0))
    box((.0110, .0006, .0090), (-.0110, .0562, .0440), "lens", .0002, 1)
    antenna(-.0640, .002, .050, 28); leds(-.0665)


def trainer_guard():
    """School drone: full propeller guards and large, soft bumpers."""
    body(.0240, .0720, [(.0165, .0600), (.0165, .0300), (.0165, -.0300), (.0165, -.0600)], cut=False)
    for x, y in MOTORS:
        arm(x, y, .0100, .0060); motor(x, y); motor_wires(x, y)
        out = math.atan2(y, x)
        for z, r in ((.0150, .0745), (-.0040, .0735)):
            tube([(x + math.cos(out + t) * r, y + math.sin(out + t) * r, z) for t in [(-1 + 2 * i / 26) * 2.25 for i in range(27)]], .0024, "accent", 3)
        for t in (-2.25, -1.5, -.75, 0, .75, 1.5, 2.25):
            c, s = math.cos(out + t), math.sin(out + t)
            tube([(x + c * .0735, y + s * .0735, -.0040), (x + c * .0750, y + s * .0750, .0055), (x + c * .0745, y + s * .0745, .0150)], .0019, "accent", 2)
            if abs(t) in (0, 1.5):
                tube([(x + c * .0120, y + s * .0120, -.0130), (x + c * .0450, y + s * .0450, -.0135), (x + c * .0735, y + s * .0735, -.0040)], .0021, "black", 2)
    for sx in (-1, 1):                                     # feet
        for sy in (-1, 1):
            lathe([(0, -.0350), (.0040, -.0345), (.0055, -.0310), (.0040, -.0170), (0, -.0170)], (sx * .020, sy * .045, 0), "rubber", 16)
    stack(); camera(.0660, .0010, 10); battery(.0360, .0740, .0320, -.0040, .0195, ("1500", "4S 14.8V")); antenna(-.0740); leds(-.0745)


def bullet():
    """Speed record machine: a slender upright fuselage that flies nose first."""
    n, v, f = 40, [], []
    prof = [(.0010, -.0720), (.0120, -.0660), (.0200, -.0520), (.0262, -.0300), (.0290, -.0050), (.0292, .0200), (.0280, .0450), (.0246, .0720), (.0190, .0960), (.0110, .1130), (.0040, .1205), (0, .1215)]
    lathe(prof[:5], (0, 0, 0), "black", n); lathe(prof[4:7], (0, 0, 0), "accent", n); lathe(prof[6:], (0, 0, 0), "accent", n)
    lathe([(.0294, .0195), (.0297, .0200), (.0297, .0250), (.0293, .0256)], (0, 0, 0), "black", n)
    lathe([(.0293, -.0056), (.0296, -.0050), (.0296, -.0016), (.0293, -.0010)], (0, 0, 0), "label", n)
    for x, y in MOTORS:
        motor(x, y, .0140, .0200, -.0110, False)
        a, L = math.atan2(y, x), math.hypot(x, y)
        prof2 = [(-.5, 0), (-.42, .30), (-.2, .5), (.05, .46), (.3, .26), (.5, 0), (.3, -.26), (.05, -.46), (-.2, -.5), (-.42, -.30)]
        va, fa, m = [], [], len(prof2)
        for u, chord, th in ((.018, .046, .0100), (.050, .036, .0078), (L - .012, .026, .0066), (L, .024, .0066)):
            for h, w in prof2:
                va.append((u, w * th, -.0140 - h * chord))
        for r in range(3):
            for i in range(m):
                j = (i + 1) % m
                fa.append((r * m + i, r * m + j, (r + 1) * m + j, (r + 1) * m + i))
        fa.append(tuple(range(3 * m, 4 * m)))
        place(mesh("wing", va, fa, "carbon"), rot=(0, 0, a))
        lathe([(0, -.0420), (.0060, -.0380), (.0116, -.0260), (.0138, -.0120), (0, -.0110)], (x, y, 0), "accent", 26)
    for i in range(4):                                     # tail fins
        a = math.tau * i / 4
        plate(rounded([(.016, -.030), (.034, -.052), (.034, -.078), (.010, -.066)], .003), .0024, (), (0, 0, 0), "black", .0006, (math.pi / 2, 0, a))
    o = [box((.0150, .0060, .0150), (0, .0262, .0560), "black", .0020, 2), lathe([(0, .0040), (.0038, .0036), (.0056, .0018), (.0060, 0)], (0, .0290, .0560), "lens", 20, (-math.pi / 2, 0, 0))]
    box((.0040, .0300, .0100), (0, -.0230, .0600), "black", .0012, 2)
    for sx in (-1, 1):                                     # one letter below the other follows the curve
        for i, ch in enumerate("FPV"):
            z = .0590 - i * .0165
            r = .0268 if i == 0 else .0281 if i == 1 else .0287
            text(ch, .0165, (sx * r, 0, z), (math.pi / 2, 0, sx * math.pi / 2), "label", .0008)


def cargo():
    """Lifter: tube arms, landing skids, twin packs and a payload hook."""
    for z in (-.0120, .0100):
        plate(rounded([(-.034, -.026), (-.026, -.034), (.026, -.034), (.034, -.026), (.034, .026), (.026, .034), (-.026, .034), (-.034, .026)], .006), .0022, [circle(0, 0, .010, 20)], (0, 0, z), "carbon", .0004)
    for x, y in MOTORS:
        a, L = math.atan2(y, x), math.hypot(x, y)
        c, s = math.cos(a), math.sin(a)
        tube([(c * .012, s * .012, -.0020), (c * (L + .004), s * (L + .004), -.0020 - .008)], .0056, "carbon", 5, False)
        box((.0240, .0190, .0190), (c * .0340, s * .0340, -.0018), "accent", .0030, 2, (0, 0, a))
        box((.0060, .0225, .0060), (c * .0400, s * .0400, .0085), "black", .0014, 2, (0, 0, a))
        box((.0300, .0200, .0110), (c * L, s * L, -.0100), "black", .0028, 2, (0, 0, a))
        motor(x, y, .0150, .0150, -.0050, False)
        box((.0050, .0110, .0050), (c * (L + .0170), s * (L + .0170), -.0110), "led", .0010, 1, (0, 0, a))
    for sx in (-1, 1):                                     # skids
        for sy in (-1, 1):
            tube([(sx * .024, sy * .020, -.0130), (sx * .040, sy * .026, -.0420)], .0026, "carbon", 3, False)
        tube([(sx * .040, -.062, -.0420), (sx * .040, .062, -.0420)], .0030, "carbon", 3, False)
        for sy in (-1, 1):
            tube([(sx * .040, sy * .052, -.0420), (sx * .040, sy * .064, -.0420)], .0044, "rubber", 3, False)
    for sx in (-1, 1):
        box((.0270, .0720, .0230), (sx * .0142, -.0030, .0240), "battery", .0030, 3)
        text("8000", .0100, (sx * .0278, 0, .0260), (math.pi / 2, 0, sx * math.pi / 2), "label")
    for y in (-.0200, .0160):
        box((.0590, .0085, .0250), (0, y, .0240), "accent", .0030, 2)
    text("FPV AKADEMİ", .0085, (0, -.0020, .0358), (0, 0, math.pi / 2), "label")
    box((.0200, .0140, .0140), (0, .0430, .0020), "black", .0022, 2)
    lathe([(0, .0030), (.0040, .0026), (.0054, 0)], (0, .0500, .0020), "lens", 20, (-math.pi / 2, 0, 0))
    cyl(.0014, .0300, (0, -.0400, .0100), "carbon", 10)
    lathe([(0, 0), (.0080, 0), (.0086, .0010), (.0086, .0040), (.0070, .0056), (0, .0060)], (0, -.0400, .0400), "label", 24)
    cyl(.0060, .0090, (0, 0, -.0215), "steel", 18, .0010)
    tube([(0, 0, -.0215), (0, 0, -.0270), (.0040, 0, -.0310), (0, 0, -.0350), (-.0040, 0, -.0315)], .0011, "steel", 3)


def _shell(stations, material, n=30, power=3.2):
    """Smooth body from rounded cross-sections: (y, half width, bottom, top)."""
    v, f = [], []
    for y, w, z0, z1 in stations:
        for i in range(n):
            c, s = math.cos(math.tau * i / n), math.sin(math.tau * i / n)
            v.append((w * math.copysign(abs(c) ** (2 / power), c), y, (z0 + z1) / 2 + (z1 - z0) / 2 * math.copysign(abs(s) ** (2 / power), s)))
    for r in range(len(stations) - 1):
        for i in range(n):
            f.append((r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n, (r + 1) * n + i))
    f += [tuple(range(n)), tuple(range(len(v) - n, len(v)))]
    return mesh("shell", v, f, material)


def nano_ducted():
    """65 mm whoop: one-piece ducts, a bubble canopy and a single tiny cell."""
    for x, y in MOTORS:
        motor(x, y, .0115, .0160, -.0085)
        lathe([(.0688, -.0100), (.0722, -.0104), (.0728, -.0060), (.0726, .0130), (.0748, .0180), (.0738, .0202), (.0712, .0200), (.0690, .0160), (.0688, -.0100)], (x, y, 0), "accent", 56)
        for i in range(3):
            a = math.atan2(-y, -x) + math.tau * i / 3
            c, s = math.cos(a), math.sin(a)
            box((.0600, .0042, .0036), (x + c * .0410, y + s * .0410, -.0108), "accent", .0010, 2, (0, 0, a))
        lathe([(0, -.0130), (.0135, -.0130), (.0142, -.0118), (.0135, -.0095), (0, -.0090)], (x, y, 0), "accent", 22)
    for sx, sy in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        box((.024 if sx == 0 else .008, .008 if sx == 0 else .024, .0150), (sx * M, sy * M, .002), "accent", .0020, 2)
    plate(rounded([(-.030, -.030), (.030, -.030), (.030, .030), (-.030, .030)], .006), .0024, (), (0, 0, -.0060), "pcb", .0003)
    n, v, f = 28, [], []                                    # bubble canopy
    rows = [(0, 1.0), (.010, 1.02), (.022, .96), (.032, .80), (.040, .54), (.0445, .26), (.0455, 0)]
    for h, k in rows:
        v += [(math.cos(math.tau * i / n) * .0300 * k, math.sin(math.tau * i / n) * .0340 * k + .002, h - .003) for i in range(n)]
    for r in range(len(rows) - 1):
        for i in range(n):
            if 1 <= r <= 3 and .17 < (i + .5) / n < .33:
                continue
            f.append((r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n, (r + 1) * n + i))
    o = mesh("canopy", v, f, "white")
    m = o.modifiers.new("s", "SOLIDIFY"); m.thickness = .0018; m.offset = -1
    m = o.modifiers.new("b", "SUBSURF"); m.levels = m.render_levels = 1
    apply(o)
    camera(.0290, .0140, 12, .0180, "black")
    _shell([(-.0330, .0120, -.0245, -.0115), (-.0310, .0150, -.0265, -.0095), (.0310, .0150, -.0265, -.0095), (.0330, .0120, -.0245, -.0115)], "battery")
    text("1S 300", .0085, (0, 0, -.0266), (math.pi, 0, 0), "label")
    for k, mm in ((-1, "black"), (1, "wire_red")):
        tube([(k * .004, -.0330, -.018), (k * .006, -.0480, -.010), (k * .004, -.0360, .004)], .0018, mm, 2)
    tube([(.008, -.030, .012), (.012, -.050, .034), (.013, -.056, .058)], .0009, "black", 2)


def light_x():
    """3.5 inch lightweight: skeleton arms, two arched cage bars instead of a top plate."""
    hole = lambda y: rounded([(-.005, y - .008), (.005, y - .008), (.005, y + .008), (-.005, y + .008)], .004)
    plate(rounded([(-.0130, -.066), (.0130, -.066), (.0210, -.030), (.0210, .030), (.0130, .070), (-.0130, .070), (-.0210, .030), (-.0210, -.030)], .010), .0026, [hole(-.048), hole(.050), circle(0, 0, .006, 18)], (0, 0, -.0150), "carbon", .0004)
    for x, y in MOTORS:
        arm(x, y, .0058, .0046, -.0118, .0128, .8); motor(x, y, .0130, .0180, -.0090); motor_wires(x, y, -.0088, "accent")
    for sx in (-1, 1):
        tube([(sx * .0170, .0640, -.0130), (sx * .0165, .0560, .0140), (sx * .0150, .0200, .0225), (sx * .0150, -.0300, .0215), (sx * .0140, -.0620, .0060), (sx * .0120, -.0660, -.0130)], .0026, "accent", 4)
    for y in (.0400, .0050, -.0300):
        tube([(-.0152, y, .0212 if y < .03 else .0190), (0, y, .0236), (.0152, y, .0212 if y < .03 else .0190)], .0022, "accent", 3)
    stack(-.0100, .0265); camera(.0600, .0010, 26, .0180); antenna(-.0600, .002, .050, 30)
    battery(.0320, .0660, .0270, -.0040, .0390, ("650", "4S 14.8V")); leds(-.0660, -.002, .022)


def folding():
    """Camera drone: smooth shell, folding arms and a stabilised camera."""
    _shell([(-.0800, .0130, -.0060, .0130), (-.0740, .0235, -.0150, .0215), (-.0400, .0285, -.0190, .0270), (.0100, .0290, -.0195, .0275), (.0520, .0260, -.0160, .0225), (.0760, .0190, -.0080, .0130), (.0830, .0110, -.0010, .0070)], "white")
    _shell([(-.0780, .0190, .0100, .0255), (-.0700, .0225, .0130, .0312), (-.0060, .0225, .0170, .0335), (.0020, .0200, .0180, .0300)], "battery")
    box((.0340, .0030, .0016), (0, -.0500, .0322), "accent", .0004, 1)
    text("FPV AKADEMİ", .0072, (0, -.0280, .0338), (0, 0, 0), "label")
    for x, y in MOTORS:
        sx, sy = math.copysign(1, x), math.copysign(1, y)
        root = Vector((sx * .0270, sy * (.0400 if sy > 0 else .0560), .0060 if sy > 0 else -.0060))
        tip = Vector((x, y, -.0050))
        d = (tip - root)
        cyl(.0092, .0200, (root.x, root.y, root.z - .0100), "black", 22, .0016)
        n, v, f = 18, [], []
        side = Vector((-d.y, d.x, 0)).normalized()
        for i in range(9):
            t = i / 8
            c = root + d * t + Vector((0, 0, .004 * math.sin(math.pi * t)))
            w, h = .0088 - .0030 * t, .0066 - .0020 * t
            v += [tuple(c + side * math.cos(math.tau * k / n) * w + Vector((0, 0, math.sin(math.tau * k / n) * h))) for k in range(n)]
        for i in range(8):
            f += [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for k in range(n)]
        mesh("limb", v, f, "white")
        lathe([(0, -.0140), (.0110, -.0140), (.0140, -.0110), (.0145, -.0040), (.0130, -.0030), (0, -.0030)], (x, y, 0), "white", 28)
        motor(x, y, .0130, .0130, -.0030, False)
        tube([(x, y, -.0130), (x * 1.01, y * 1.01, -.0400)], .0032, "white", 3, False, [1.4, .8]); lathe([(0, -.0440), (.0036, -.0430), (.0040, -.0400), (0, -.0390)], (x * 1.01, y * 1.01, 0), "rubber", 14)
        box((.0070, .0040, .0030), (x + sx * .0125, y, -.0090), "led" if sy < 0 else "neon", .0008, 1)
    # Gimbal: yaw arm, roll ring and camera block.
    cyl(.0085, .0060, (0, .0640, -.0170), "black", 22, .0010)
    tube([(0, .0640, -.0170), (.0140, .0660, -.0220), (.0170, .0720, -.0300)], .0030, "accent", 3)
    box((.0050, .0110, .0110), (.0160, .0740, -.0300), "accent", .0016, 2)
    box((.0250, .0190, .0200), (0, .0760, -.0300), "black", .0036, 3)
    lathe([(0, 0), (.0082, 0), (.0082, .0050), (.0070, .0060), (.0066, .0045), (0, .0045)], (0, .0850, -.0300), "black", 28, (-math.pi / 2, 0, 0))
    lathe([(0, .0052), (.0034, .0050), (.0062, .0040)], (0, .0850, -.0300), "lens", 24, (-math.pi / 2, 0, 0))
    for sx in (-1, 1):                                     # obstacle sensors
        lathe([(0, .0016), (.0030, .0014), (.0040, 0)], (sx * .0095, .0806, .0040), "lens", 18, (-math.pi / 2, 0, 0))


def rescue():
    """Search drone: weatherproof shell, two search lights and a supply pod."""
    body(.0250, .0760, [(.0180, .0640), (.0180, .0200), (.0180, -.0320), (.0180, -.0660)], .0150)
    for x, y in MOTORS:
        arm(x, y, .0095, .0060); motor(x, y, .0145, .0190); motor_wires(x, y)
        box((.0060, .0130, .0050), (x * 1.13, y * 1.13, -.0110), "led" if y < 0 else "neon", .0010, 1, (0, 0, math.atan2(y, x)))
    _shell([(-.0760, .0150, .0160, .0280), (-.0680, .0230, .0160, .0390), (-.0200, .0260, .0160, .0450), (.0300, .0250, .0160, .0410), (.0620, .0190, .0160, .0290), (.0700, .0130, .0160, .0220)], "accent")
    for sx in (-1, 1):
        text("KURTARMA", .0110, (sx * .0262, -.0120, .0310), (math.pi / 2, 0, sx * math.pi / 2), "label", .0004)
        lathe([(0, -.0140), (.0060, -.0140), (.0105, -.0040), (.0115, .0080), (.0100, .0084), (0, .0060)], (sx * .0290, .0700, -.0060), "black", 24, (-math.pi / 2, 0, 0)); lathe([(0, .0072), (.0098, .0070)], (sx * .0290, .0700, -.0060), "neon", 24, (-math.pi / 2, 0, 0))
        box((.0120, .0090, .0050), (sx * .0230, .0620, -.0100), "carbon", .0008, 1)
        tube([(sx * .0120, -.0720, .0180), (sx * .0330, -.0880, .0420), (sx * .0420, -.0940, .0660)], .0014, "black", 2)
        for sy in (-1, 1):
            tube([(sx * .0190, sy * .0400, -.0160), (sx * .0300, sy * .0480, -.0480)], .0024, "carbon", 3, False)
        tube([(sx * .0300, -.0600, -.0480), (sx * .0300, .0600, -.0480)], .0028, "rubber", 3, False)
    camera(.0720, .0010, 16, .0190, "black")
    _shell([(-.0360, .0120, -.0390, -.0200), (-.0320, .0170, -.0410, -.0175), (.0260, .0170, -.0410, -.0175), (.0300, .0120, -.0390, -.0200)], "white")
    box((.0060, .0002, .0200), (0, .0302, -.0290), "accent"); box((.0346, .0100, .0236), (0, -.0030, -.0292), "accent", .0030, 2)
    cyl(.0016, .0260, (0, -.0560, .0360), "black", 10); lathe([(0, 0), (.0100, 0), (.0106, .0014), (.0106, .0050), (.0088, .0070), (0, .0076)], (0, -.0560, .0610), "label", 26)


def sprayer():
    """Farm drone: a liquid tank between the skids and booms with spray nozzles."""
    for z in (-.0080, .0120):
        plate(rounded([(-.0300, -.0260), (-.0240, -.0320), (.0240, -.0320), (.0300, -.0260), (.0300, .0260), (.0240, .0320), (-.0240, .0320), (-.0300, .0260)], .005), .0020, (), (0, 0, z), "carbon", .0004)
    for x, y in MOTORS:
        a, L = math.atan2(y, x), math.hypot(x, y)
        c, s = math.cos(a), math.sin(a)
        tube([(c * .012, s * .012, .0020), (c * (L + .004), s * (L + .004), -.0080)], .0050, "carbon", 5, False)
        box((.0200, .0160, .0160), (c * .0320, s * .0320, .0010), "accent", .0026, 2, (0, 0, a)); box((.0260, .0170, .0100), (c * L, s * L, -.0100), "black", .0026, 2, (0, 0, a)); motor(x, y, .0145, .0150, -.0050, False)
        tube([(c * (L + .006), s * (L + .006), -.0140), (c * (L + .006), s * (L + .006), -.0350)], .0020, "black", 3, False)      # nozzle below each motor
        lathe([(0, -.0420), (.0034, -.0420), (.0056, -.0370), (.0040, -.0330), (0, -.0330)], (c * (L + .006), s * (L + .006), 0), "accent", 16)
        tube([(c * .030, s * .030, -.0080), (c * L * .6, s * L * .6, -.0100), (c * (L + .004), s * (L + .004), -.0170)], .0014, "tank", 2)
    _shell([(-.0440, .0220, -.0480, -.0150), (-.0380, .0300, -.0540, -.0110), (0, .0330, -.0560, -.0100), (.0380, .0300, -.0540, -.0110), (.0440, .0220, -.0480, -.0150)], "tank")
    lathe([(0, 0), (.0100, 0), (.0100, .0050), (.0080, .0064), (0, .0064)], (0, .0300, -.0110), "accent", 24)
    for i in range(4):
        box((.0100, .0006, .0008), (.0320, .0300 - .0001, -.0480 + i * .0090), "black")
    for sx in (-1, 1):
        for sy in (-1, 1):
            tube([(sx * .0240, sy * .0260, -.0090), (sx * .0430, sy * .0330, -.0740)], .0028, "carbon", 3, False)
        tube([(sx * .0430, -.0600, -.0740), (sx * .0430, .0600, -.0740)], .0032, "carbon", 3, False)
        tube([(sx * .0430, .0520, -.0740), (sx * .0430, .0620, -.0740)], .0046, "rubber", 3, False); tube([(sx * .0430, -.0520, -.0740), (sx * .0430, -.0620, -.0740)], .0046, "rubber", 3, False)
    box((.0400, .0600, .0240), (0, -.0020, .0260), "battery", .0036, 3)
    for y in (-.0200, .0180):
        box((.0412, .0070, .0250), (0, y, .0260), "accent", .0030, 2)
    text("12000", .0095, (0, 0, .0384), (0, 0, math.pi / 2), "label")
    box((.0200, .0120, .0130), (0, .0400, .0020), "black", .0020, 2); lathe([(0, .0030), (.0040, .0026), (.0054, 0)], (0, .0460, .0020), "lens", 20, (-math.pi / 2, 0, 0))
    cyl(.0014, .0260, (.0100, -.0360, .0130), "carbon", 10); lathe([(0, 0), (.0074, 0), (.0080, .0010), (.0080, .0036), (.0064, .0050), (0, .0054)], (.0100, -.0360, .0390), "label", 24)


def cinelift():
    """Heavy camera carrier: wide frame, cinema camera, twin packs."""
    body(.0330, .0780, [(.0250, .0620), (.0250, .0200), (.0250, -.0250), (.0250, -.0640)], .0180, -.0170)
    for x, y in MOTORS:
        arm(x, y, .0125, .0075, -.0125, .0170, .9); motor(x, y, .0165, .0210); motor_wires(x, y)
    stack(); leds(-.0780, 0, .030); antenna(-.0760, .004, .060, 20)
    for sx in (-1, 1):
        box((.0270, .0660, .0300), (sx * .0148, -.0180, .0350), "battery", .0030, 3); text("6S 5000", .0090, (sx * .0286, -.0180, .0360), (math.pi / 2, 0, sx * math.pi / 2), "label")
    for y in (-.0360, .0000):
        box((.0590, .0090, .0316), (0, y, .0350), "accent", .0030, 2)
    # Vibration-damped tray with the camera.
    plate(rounded([(-.0240, .0180), (.0240, .0180), (.0240, .0800), (-.0240, .0800)], .004), .0026, (), (0, 0, .0265), "carbon", .0004)
    for sx in (-1, 1):
        for y in (.0220, .0740):
            lathe([(.0020, 0), (.0052, .0010), (.0040, .0030), (.0052, .0052), (.0020, .0062)], (sx * .0190, y, .0192), "accent", 16)
    box((.0400, .0420, .0380), (0, .0500, .0480), "black", .0030, 3)
    for i in range(5):
        box((.0408, .0014, .0220), (0, .0360 + i * .0040, .0500), "rubber")
    box((.0200, .0260, .0030), (0, .0480, .0684), "accent", .0010, 2)
    lathe([(0, 0), (.0150, 0), (.0150, .0060), (.0142, .0070), (.0142, .0130), (.0152, .0140), (.0152, .0220), (.0130, .0220), (.0120, .0180), (0, .0180)], (0, .0705, .0470), "black", 36, (-math.pi / 2, 0, 0))
    lathe([(.0153, .0072), (.0156, .0076), (.0156, .0092), (.0153, .0096)], (0, .0705, .0470), "accent", 36, (-math.pi / 2, 0, 0)); lathe([(0, .0205), (.0060, .0200), (.0118, .0182)], (0, .0705, .0470), "lens", 30, (-math.pi / 2, 0, 0))
    camera(.0800, -.0010, 16, .0170, "black")


def propeller(blades, direction):
    """Twisted, cambered blades of constant pitch. direction 1 turns counter-clockwise."""
    R, pitch, spans, chords = .0645, .114, 15, 9
    lathe([(.0026, -.0030), (.0060, -.0030), (.0066, -.0022), (.0066, .0024), (.0056, .0032), (.0026, .0032), (.0026, -.0030)], material="blade", sides=24)
    for b in range(blades):
        v, f = [], []
        for i in range(spans):
            t = i / (spans - 1)
            r = .0046 + (R - .0046) * t
            root = min(t / .22, 1.0)
            chord = (.0085 + .0100 * math.sin(math.pi * min(t * .72 + .16, 1)) ** 1.2) * (1 - max(t - .90, 0) ** 1.6 * 22) * (.62 + .38 * root) * (3 / blades) ** .22
            angle = math.atan2(pitch, math.tau * max(r, .013)) * direction
            thick = chord * (.17 - .10 * t)
            sweep = (-.0045 * t * t + .002 * math.sin(t * math.pi)) * -direction
            for side in (1, -1):
                for k in range(chords):
                    u = k / (chords - 1)
                    x = (u - .42) * chord * -direction
                    camber = .055 * chord * 4 * u * (1 - u)
                    foil = thick * 2.6 * (.2969 * math.sqrt(u) - .126 * u - .3516 * u * u + .2843 * u ** 3 - .1015 * u ** 4)
                    y, z = x, camber + side * foil
                    c, s = math.cos(angle), math.sin(angle)
                    v.append((r, y * c + sweep - z * s * .0, z * c - y * s * -1 * 1.0))
        n = chords * 2
        for i in range(spans - 1):
            for side in (0, 1):
                for k in range(chords - 1):
                    a = i * n + side * chords + k
                    q = (a, a + 1, a + n + 1, a + n)
                    f.append(q if side == 0 else q[::-1])
            for k in (0, chords - 1):
                a = i * n + k
                f.append((a, a + n, a + n + chords, a + chords))
        e = (spans - 1) * n
        f.append(tuple(range(e, e + chords)) + tuple(range(e + n - 1, e + chords - 1, -1)))
        place(mesh("blade", v, f, "blade"), rot=(0, 0, math.tau * b / blades))


FRAMES = {"freestyle_x": freestyle, "race_x": race, "cruiser": cruiser, "micro_ducted": micro_ducted, "micro_open": micro_open,
          "cine_ducted": cine_ducted, "trainer_guard": trainer_guard, "bullet": bullet, "cargo": cargo,
          "nano_ducted": nano_ducted, "light_x": light_x, "folding": folding, "rescue": rescue, "sprayer": sprayer, "cinelift": cinelift}

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    out, preview, only = args[0], args[1] if len(args) > 1 else "", args[2:]
    for name, build in FRAMES.items():
        if only and name not in only:
            continue
        reset(); build()
        o = finish(join(name=name), .05)
        export([o], os.path.join(out, name + ".glb"))
        if preview:
            studio(os.path.join(preview, name + ".png"), (0, 0, .004), .30)
    for blades in (2, 3, 4):
        for d, tag in ((1, "ccw"), (-1, "cw")):
            name = "prop%d_%s" % (blades, tag)
            if only and name not in only:
                continue
            reset(); propeller(blades, d)
            o = finish(join(name=name), .01, angle=50, samples=16)
            export([o], os.path.join(out, name + ".glb"))
            if preview and d == 1:
                studio(os.path.join(preview, name + ".png"), (0, 0, 0), .15, (640, 420))
