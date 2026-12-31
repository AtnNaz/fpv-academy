"""The abandoned works: geometry and baked light.
   Blender -b --factory-startup --python tools/blender/bando.py -- <project folder> [look=<folder>] [bake=<size>] [samples=<n>]
Writes assets/models/bando/bando.glb, its light map and the light of the yard.
Coordinates: metres, +Y north (Godot -Z), +Z up.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from ruin import *  # noqa
from kit import export, gpu

S = Site()
COLORS = {"concrete": (.36, .34, .30), "floor": (.30, .28, .25), "brick": (.25, .13, .09), "plaster": (.46, .46, .42), "sheet": (.30, .27, .25), "rust": (.17, .08, .05),
    "wood": (.26, .22, .17), "asphalt": (.07, .07, .065), "dirt": (.20, .16, .12), "white": (.62, .60, .55), "orange": (.55, .16, .05), "yellow": (.55, .34, .04), "blue": (.07, .16, .30), "green": (.10, .20, .14),
    "dark": (.02, .02, .02), "rubber": (.03, .03, .03), "glass": (.4, .5, .5)}
BX, BY, FL, NF = 31.0, 26.5, 3.6, 5          # block: half length, south face, storey height, storeys
BD = 15.0
BAY = 6.2


# ------------------------------------------------------------------ five-storey block
def block():
    S.tag = "block"; r = random.Random(5)
    lift = rect(31 + 4.0, 9.2, 31 + 8.0, 13.2)       # slab coordinates start at the south-west corner
    stair = rect(3.2, 8.6, 8.6, 14.0)
    torn_holes = {1: [rag(19, 5, 2.8, 2.4, 1)], 2: [rag(45, 5.2, 3.2, 2.6, 2)], 3: [rag(25, 6.6, 2.6, 2.6, 3), rag(54, 9, 2.2, 2.4, 9)], 4: [rag(12.5, 4.8, 2.6, 2.2, 4), rag(47, 9.5, 2.8, 2.2, 6)], 5: [rag(50.5, 6.5, 3.6, 3.0, 5), rag(15, 6, 2.8, 2.6, 7), rag(33, 4.4, 1.8, 1.7, 8)]}
    S.prism("floor", at(-BX, BY, .12), rect(-.6, -.6, 2 * BX + .6, BD + .6), (), .5, side="concrete")
    for f in range(1, NF + 1):
        outline = rect(0, 0, 2 * BX, BD)
        if f in (3, 4):                                # the south-east corner has come down
            outline = [(0, 0)] + torn((52.5 if f == 3 else 49, 0), (2 * BX, 6.5 if f == 3 else 8.2), f, .9, .45) + [(2 * BX, BD), (0, BD)]
        S.prism("floor" if f < NF else "asphalt", at(-BX, BY, f * FL), outline, [lift, stair] * (f < NF) + [lift] * (f == NF) + torn_holes[f], .26, side="concrete", back="concrete", rebar=2)
    # frame
    for f in range(NF):
        z = f * FL + (.12 if f == 0 else 0); h = FL - .26 - (.12 if f == 0 else 0)
        for i in range(11):
            for k, y in enumerate((.35, 7.4, BD - .35)):
                if f == 3 and i >= 9 and k == 0: continue
                if f == 2 and i == 10 and k == 0:
                    S.box("concrete", at(-BX + i * BAY - .3, BY + y + .2, z + 1.0, 8, 9, 4), (.5, .5, 2.1)); continue
                x = -BX + min(max(i * BAY, .3), 2 * BX - .3)
                S.box("concrete", at(x, BY + y, z + h / 2), (.52, .52, h), "xXyY", world=True)
        for k, y in enumerate((.35, 7.4, BD - .35)):
            e = 2 * BX if not (f in (2, 3) and k == 0) else 51.5 - 3.4 * (f - 2)
            S.box("concrete", at(-BX + e / 2, BY + y, (f + 1) * FL - .26 - .2), (e, .36, .42), "xXyYz", world=True)
    # facades
    for side, y, a, b in ((0, BY, -1, 1), (1, BY + BD, 1, -1)):
        for f in range(NF):
            for i in range(10):
                bay = i if side == 0 else 9 - i
                if side == 0 and f in (2, 3) and bay >= 8 - (f == 3): continue
                x0 = a * (BX - i * BAY); x1 = x0 - a * BAY; z = f * FL
                k = r.random()
                if f == 0:
                    if bay in (2, 6) if side == 0 else bay in (4,):
                        S.wall("plaster", (x0, y), (x1, y), .12, FL - .4, .24, [rect(.7, .001, 5.4, 2.9)], density=1)     # vehicle doors
                    elif k < .62:
                        S.wall("plaster", (x0, y), (x1, y), .12, FL - .4, .24, [rect(.6, 1.0, 2.8, 2.7), rect(3.3, 1.0, 5.6, 2.7)])
                        window(x0, x1, y, 1.12, .6, 2.8, 1.7, r, a); window(x0, x1, y, 1.12, 3.3, 5.6, 1.7, r, a)
                    else:
                        S.wall("plaster", (x0, y), (x1, y), .12, FL - .4, .24, [rag(3.1, 1.6, 1.6, 1.25, i + 40 * side, 15, .2)], back="brick", side="brick")
                    continue
                if k < .12:                                                       # nothing left
                    OPEN.append(((x0 + x1) / 2, y, z)); continue
                low = 1.0
                if k < .22:
                    S.wall("plaster", (x0, y), (x1, y), z, low, .22, outline=[(0, 0), (6.2, 0), (6.2, low)] + torn((6.2, low), (0, low), i * 7 + f, .8, .4)[1:-1] + [(0, low)] if False else torn_top(6.2, low, i * 7 + f), side="brick")
                else:
                    S.wall("plaster", (x0, y), (x1, y), z, low, .22)
                    S.box("concrete", at((x0 + x1) / 2, y, z + low + .04), (6.2, .34, .08))
                    if k > .45:
                        for w in range(3):
                            if r.random() < .8: window(x0, x1, y, z + low + .08, .35 + w * 1.9, 2.05 + w * 1.9, 1.85, r, a)
                S.wall("plaster", (x0, y), (x1, y), z + FL - .62, .36, .22)
    # end walls
    m = [rect(6.2, FL * 3 + .02, 9.6, FL * 3 + 3.1), rag(4.6, FL * 1 + 1.7, 1.7, 1.4, 11, 17, .22), rect(11, 1, 13, 2.6), rect(11, FL * 2 + 1, 13, FL * 2 + 2.7), rect(2, FL * 4 + 1, 4, FL * 4 + 2.7), rect(11, FL * 4 + 1, 13, FL * 4 + 2.7)]
    S.wall("concrete", (-BX, BY + BD), (-BX, BY), 0, NF * FL, .3, m, back="plaster", rebar=3)
    e = [rect(8.6, FL * 3 + .02, 12.0, FL * 3 + 3.1), rag(11.0, FL * 1 + 1.75, 1.8, 1.4, 12, 17, .22), rect(3, .13, 6.4, 3.1), rect(9.5, 1, 11.5, 2.6)]
    S.wall("concrete", (BX, BY), (BX, BY + BD), 0, NF * FL, .3, e, back="plaster", rebar=3,
        outline=[(0, 0), (BD, 0), (BD, NF * FL), (8.0, NF * FL)] + torn((8.0, NF * FL), (6.6, FL * 2 + .4), 21, .9, .5)[1:] + torn((6.6, FL * 2 + .4), (0, FL * 2 + 1.0), 22, .8, .5)[1:-1] + [(0, FL * 2 + .7)])
    # partitions: a corridor along the middle and rooms to the north
    for f in range(NF):
        z = f * FL + (.12 if f == 0 else 0); h = FL - .3 - (.12 if f == 0 else 0); y = BY + 9.0 - 1.1
        for i in range(10):
            x0 = -BX + i * BAY; k = r.random()
            if i in (5, 6) or k < .30: continue
            holes = [rect(1.0, .001, 3.0 if k > .6 else 2.2, 2.45)] + ([rag(4.7, 1.6, .8, .9, i * 11 + f, 13)] if k > .7 else [])
            S.wall("plaster", (x0, y), (x0 + BAY, y), z, h, .14, holes, back="plaster", side="brick")
        for i in range(1, 10):
            k = r.random(); x = -BX + i * BAY
            if i in (5, 6) or k < .42: continue
            S.wall("plaster", (x, y), (x, BY + BD - .2), z, h, .14, [rag(3.4, 1.6, 1.35, 1.25, i * 13 + f, 15, .22)] if k > .6 else [], side="brick")
    # stairwell with two flights per storey
    for f in range(NF):
        x, y, z = -BX + 3.2, BY + 8.6, f * FL + (.12 if f == 0 else 0); hh = (FL - (.12 if f == 0 else 0)) / 2
        for flight, (xa, ya, dy) in enumerate(((x + .1, y + .3, 1), (x + 2.9, y + 3.9, -1))):
            for s in range(10):
                if (f, flight, s) in ((2, 1, 4), (2, 1, 5), (2, 1, 6), (3, 0, 7)): continue
                S.box("concrete", at(xa + 1.2, ya + dy * s * .36, z + flight * hh + (s + .5) * hh / 10), (2.4, .40, .17 + .02), density=.7)
        S.box("concrete", at(x + 2.7, y + 4.7, z + hh - .09), (5.2, 1.3, .18))
        S.wall("brick", (x - .1, y), (x - .1, y + 5.3), z, FL - .3 - (.12 if f == 0 else 0), .16, [rect(1.4, 1.0, 3.8, 2.6)] if f % 2 else [])
    # lift shaft: open doors, rails, a cabin that stopped for ever
    x, y = 4.0, BY + 9.2
    for a, b, doors in (((x, y), (x + 4, y), True), ((x + 4, y + 4), (x, y + 4), False), ((x, y + 4), (x, y), False), ((x + 4, y), (x + 4, y + 4), False)):
        S.wall("concrete", a, b, .12, NF * FL + 2.7, .2, [rect(.55, f * FL + .05, 3.45, f * FL + 2.75) for f in range(NF)] if doors else ([rect(.6, NF * FL + .3, 3.4, NF * FL + 2.3)] if a[0] == b[0] else []))
    S.prism("asphalt", at(x - .3, y - .3, NF * FL + 2.95), rect(0, 0, 4.6, 4.6), [rag(2.3, 2.3, 1.5, 1.5, 31)], .2, side="concrete", back="concrete", rebar=2)
    S.kind = "soft"
    for q in (.25, 3.75): S.rod("rust", (x + q, y + 3.7, .2), (x + q, y + 3.7, NF * FL + 2.5), .04, 4)
    S.kind = "solid"
    # roof
    z = NF * FL
    for a, b in (((-BX, BY), (BX, BY)), ((BX, BY + 8), (BX, BY + BD)), ((BX, BY + BD), (-BX, BY + BD)), ((-BX, BY + BD), (-BX, BY))):
        S.wall("concrete", a, b, z, .75, .26)
    S.wall("plaster", (-BX + 2.6, BY + 8.0), (-BX + 9.2, BY + 8.0), z, 2.9, .2, [rect(3.4, .02, 5.2, 2.2)]); S.wall("plaster", (-BX + 9.2, BY + 8.0), (-BX + 9.2, BY + 14.6), z, 2.9, .2, [rect(2, .9, 4.6, 2.3)])
    S.wall("plaster", (-BX + 9.2, BY + 14.6), (-BX + 2.6, BY + 14.6), z, 2.9, .2); S.wall("plaster", (-BX + 2.6, BY + 14.6), (-BX + 2.6, BY + 8.0), z, 2.9, .2, [rect(2, .9, 4.6, 2.3)])
    S.prism("sheet", at(-BX + 2.2, BY + 7.6, z + 3.1, 0, 3), rect(0, 0, 7.4, 7.5), (), .08)
    for x, y, a in ((-8, 31, 0), (-4, 31, 0), (12, 38, 90), (24, 38.5, 0)):
        S.box("white", at(x, y, z + .75, a), (2.4, 1.5, 1.2)); S.tube("dark", [(x, y, z + 1.36), (x, y, z + 1.38)], .55, 16, caps=True)
        for k in (-1, 1): S.box("rust", at(x + k * .9, y, z + .08, a), (.12, 1.5, .16))
    S.kind = "soft"
    S.tube("sheet", [(-3, 31, z + 1.1), (3, 31, z + 1.1), (3.6, 31, z + .9), (3.6, 34, z + .7), (3.6, 37, z + .7)], .3, 12)
    S.truss("rust", (18, 39, z), (18, 39, z + 9), .5, 12, .03, .2)
    for q in (3, 5, 7.5): S.rod("rust", (18, 38.2, z + q), (18, 39.8, z + q), .02, 4)
    for x in (-24.6, -6.0, 6.4, 18.8):
        S.rod("rust", (x, BY - .22, .2), (x, BY - .22, z + .4), .07, 8)
    S.kind = "solid"
    # contents
    for f in range(NF):
        S.scatter(-BX + 1, BY + .8, BX - 1, BY + BD - .8, f * FL + (.12 if f == 0 else .0), 250 if f else 330, 60 + f)
    for x, y, f, q in ((-12, 31.5, 0, 2.6), (14, 31.7, 1, 2.0), (-6, 33.1, 2, 1.7), (22, 32, 0, 3.0), (23, 35, 2, 2.0), (-19, 31.2, 3, 1.5), (16, 36, 3, 1.7), (3.8 + 2, 37.7, 0, 1.3)):
        S.pile(x, y, f * FL + (.1 if f == 0 else 0), q, q * .33, int(x * 7 + f))
    for x, y, f in ((-16, 29.5, 1), (2, 39, 1), (-3, 30, 2), (9, 29, 3), (-14, 38, 3), (0, 29.5, 4), (-24, 30, 4), (12, 30, 0), (-20, 38.6, 0)):
        furniture(x, y, f * FL + (.12 if f == 0 else 0), r)
    S.scatter(-BX - 5, BY - 6, BX + 8, BY - .4, .02, 420, 80, .5)
    S.pile(27, BY - 1.5, 0, 6.2, 2.3, 81, count=420); S.pile(21, BY - 3.5, 0, 3.0, .9, 82)
    for i, (x, y, z, a, p, q) in enumerate(((25.5, 24, 1.9, 20, 24, 8), (29.5, 27, 2.6, 70, -20, 30), (22, 22.5, .9, -15, 15, -6))):
        S.prism("floor", at(x, y, z, a, p, q), torn((0, 0), (4.2 - i * .5, 0), 90 + i, -.4) + torn((4.2 - i * .5, 0), (4.0, 3.2), 95 + i, -.4)[1:] + [(0, 3.4)], (), .26, side="concrete", back="concrete", rebar=1)


def torn_top(L, h, seed):
    r = random.Random(seed); n = 13
    top = [(L * i / n, max(h * r.uniform(.25, 1.0), .1)) for i in range(n, -1, -1)]
    return [(0, 0), (L, 0)] + top


OPEN = []             # empty bays of the facade, room for a whole pane


def window(x0, x1, y, z, u0, u1, h, r, a, axis="x"):
    """Steel sash with some glass left. a = -1: seen from the south."""
    s = -a if axis == "x" else a
    kind, S.kind = S.kind, "detail"
    w = u1 - u0; xa = x0 + (x1 - x0) / abs(x1 - x0) * u0; d = (x1 - x0) / abs(x1 - x0)
    P = lambda u, v: (xa + d * u, y, z + v)
    for p, q in ((P(0, 0), P(w, 0)), (P(0, h), P(w, h)), (P(0, 0), P(0, h)), (P(w, 0), P(w, h))):
        S.rod("rust", p, q, .035, 4)
    nx, nz = max(int(w / .55), 2), 3
    broken = r.random() < .5
    for i in range(1, nx):
        if broken and r.random() < .5: continue
        S.rod("rust", P(w * i / nx, 0), P(w * i / nx + (r.uniform(-.2, .2) if broken else 0), h), .016, 4)
    for j in range(1, nz):
        if broken and r.random() < .5: continue
        S.rod("rust", P(0, h * j / nz), P(w, h * j / nz), .016, 4)
    for i in range(nx):
        for j in range(nz):
            k = r.random()
            if k < .30:
                c = [(w * i / nx, h * j / nz), (w * (i + 1) / nx, h * j / nz), (w * (i + 1) / nx, h * (j + 1) / nz), (w * i / nx, h * (j + 1) / nz)]
                if k > .10:
                    t = r.randrange(4); mid = ((c[t][0] + c[(t + 2) % 4][0]) / 2 + r.uniform(-.1, .1), (c[t][1] + c[(t + 2) % 4][1]) / 2)
                    c = [c[t], c[(t + 1) % 4], mid]
                v = [Vector(P(*q)) for q in c]
                S._add("glass", v, [tuple(range(len(v)))], c, [(q[0] - c[0][0] + 1, q[1] - c[0][1] + 1) for q in c], (2, 2), False, .1)
    S.kind = kind


def furniture(x, y, z, r):
    k = r.random(); a = r.uniform(0, 360)
    if k < .4:                                    # desks and lockers
        S.box("wood", at(x, y, z + .74, a, 0, 4), (1.5, .75, .04), density=.6)
        for sx in (-.65, .65): S.box("rust", at(x, y, z + .37, a) @ at(sx, 0, 0), (.05, .65, .72), density=.5)
    elif k < .75:
        for i in range(3): S.box("green" if i else "blue", at(x, y, z + .9, a) @ at(i * .47, 0, 0, 0, 0, (0, 0, 14)[i]), (.45, .5, 1.8), density=.7)
    else:
        S.box("wood", at(x, y, z + .25, a), (1.9, .85, .3)); S.box("rust", at(x, y, z + .5, a, 6), (1.9, .06, .9), density=.6)
    for i in range(3): barrel(x + r.uniform(-2, 2), y + r.uniform(-1, 1), z, r, i == 0)


def barrel(x, y, z, r, lying=False, c=None):
    c = c or r.choice(["rust", "blue", "rust", "orange"]); a = r.uniform(0, TAU)
    if lying: p, q = Vector((x, y, z + .3)), Vector((x + .88 * math.cos(a), y + .88 * math.sin(a), z + .3))
    else: p, q = Vector((x, y, z)), Vector((x, y, z + .88))
    d = (q - p).normalized(); prof = [(0, .29), (.02, .3), (.29, .29), (.31, .305), (.33, .29), (.58, .29), (.60, .305), (.62, .29), (.86, .3), (.88, .29)]
    S.tube(c, [p + d * t for t, _ in prof], [w for _, w in prof], 14, caps=True, density=.7)


# ------------------------------------------------------------------ brick hall
def hall():
    S.tag = "hall"; r = random.Random(12)
    x0, x1, y0, y1, eave, ridge = -52.0, -33.0, -26.0, 17.0, 7.0, 12.4; cx = (x0 + x1) / 2; w = x1 - x0
    S.prism("floor", at(x0, y0, .1), rect(-.4, -.4, w + .4, y1 - y0 + .4), (), .5, side="concrete")
    # side walls with tall windows
    for (a, b, east) in (((x0, y1), (x0, y0), False), ((x1, y0), (x1, y1), True)):
        L = y1 - y0; holes = []; n = 8; bay = L / n
        for i in range(n):
            c = (i + .5) * bay
            if east and i == 3: holes.append(rect(c - 2.0, .001, c + 2.0, 4.4))
            elif not east and i == 5: holes.append(rag(c, 2.6, 2.3, 2.1, 77, 21, .2))
            else: holes.append([(c - 1.35, 1.5), (c + 1.35, 1.5), (c + 1.35, 4.7)] + [(c + 1.35 * math.cos(math.pi * k / 8), 4.7 + .75 * math.sin(math.pi * k / 8)) for k in range(1, 8)] + [(c - 1.35, 4.7)])
        S.wall("plaster" if east else "brick", a, b, .1, eave - .1, .42, holes, back="brick", side="brick", rebar=0)
        for i in range(n + 1):
            y = (a[1] + (b[1] - a[1]) * i / n); s = 1 if east else -1
            S.box("brick", at(a[0] + s * .32, min(max(y, y0 + .3), y1 - .3), eave / 2), (.3, .6, eave), "xXyYZ", world=True)
        for i in range(n):
            if (east and i == 3) or (not east and i == 5): continue
            c = (i + .5) * bay; y = a[1] + (b[1] - a[1]) / L * c; sash(a[0], y, 1.6, 2.7, 3.1, r)
    # stepped gables
    for (a, b, big) in (((x0, y0), (x1, y0), True), ((x1, y1), (x0, y1), False)):
        steps = 6; out = [(0, 0), (w, 0)]
        for i in range(steps):
            z = eave + .9 + i * (ridge - eave) / steps; out += [(w - i * w / 2 / (steps + .5), z), (w - (i + 1) * w / 2 / (steps + .5), z)]
        out += [(w - q[0], q[1]) for q in out[2:][::-1]]
        door = rect(w / 2 - 2.6, .001, w / 2 + 2.6, 5.0) if big else rect(w / 2 - 6.8, .001, w / 2 - 3.2, 3.6)
        eye = [(w / 2 + 1.35 * math.cos(TAU * k / 20), 9.3 + 1.35 * math.sin(TAU * k / 20)) for k in range(20)]
        extra = [rect(2.0, 1.4, 4.2, 4.2), rect(w - 4.2, 1.4, w - 2.0, 4.2)] if big else [rag(w / 2 + 4, 3.2, 2.0, 1.9, 78, 19, .2)]
        S.wall("plaster", a, b, .1, 1, .45, [door, eye] + extra, back="brick", side="brick", outline=out)
        for i in range(steps):
            z = eave + .9 + i * (ridge - eave) / steps + .05; q = (i + .5) * w / 2 / (steps + .5)
            for x in (x0 + q, x1 - q): S.box("concrete", at(x, a[1], z), (w / 2 / (steps + .5) + .15, .62, .12))
        S.box("concrete", at(cx, a[1], eave + .9 + (steps - 1) * (ridge - eave) / steps + .05), (1.8, .62, .12))
    # steel roof trusses and purlins
    slope = math.atan2(ridge - eave, w / 2); run = math.hypot(ridge - eave, w / 2)
    for i in range(1, 8):
        y = y0 + (y1 - y0) * i / 8
        S.beam("rust", (x0 + .2, y, eave), (x1 - .2, y, eave), .22, .16)
        for s in (-1, 1): S.beam("rust", (cx + s * (w / 2 - .2), y, eave), (cx, y, ridge - .1), .2, .16)
        S.kind = "soft"
        for k in range(1, 4):
            q = k / 4
            for s in (-1, 1):
                xx = cx + s * w / 2 * (1 - q); S.rod("rust", (xx, y, eave), (xx, y, eave + (ridge - eave) * q), .04, 4); S.rod("rust", (xx, y, eave), (cx + s * w / 2 * (1 - q - .25), y, eave + (ridge - eave) * (q + .25)), .035, 4)
        S.kind = "solid"
    for s in (-1, 1):
        for k in range(7):
            q = k / 6; xx = cx + s * (w / 2) * (1 - q) ; zz = eave + (ridge - eave) * q + .14
            S.box("rust", at(xx, (y0 + y1) / 2, zz), (.08, y1 - y0 - .8, .14), density=.4)
        # sheets, some gone, some hanging
        for i in range(28):
            for k in range(3):
                q = r.random(); y = y0 + .5 + (i + .5) * (y1 - y0 - 1) / 28
                gone = q < .10 or (s > 0 and 7 <= i <= 9 and k in (1, 2)) or (s < 0 and 17 <= i <= 19 and k in (0, 1)) or (s > 0 and i in (20, 21) and k == 0)
                if gone: continue
                L = run / 3 + .12; mid = (k + .5) / 3
                xx = cx + s * w / 2 * (1 - mid) * 1.02; zz = eave + (ridge - eave) * mid + .26 + .015 * (k % 2)
                tilt = r.uniform(6, 20) if q > .965 else r.uniform(-.5, .5)
                m = at(xx, y, zz, 0) @ Matrix.Rotation(s * slope + math.radians(tilt), 4, "Y") @ Matrix.Rotation(math.radians(90 if s > 0 else -90), 4, "Z")
                W = (y1 - y0 - 1) / 28 + .06; rows = lambda z, f=1: [[m @ Vector((f * (-W / 2 + W * a), -L / 2 + L * b, z)) for a in (0, 1)] for b in (0, 1)]
                off = r.randrange(4) * .5
                S.grid("sheet", rows(.02), uv=lambda u, v, o=off, k=k: (u + o, v + k * .7)); S.grid("sheet", rows(-.02, -1), uv=lambda u, v, o=off: (u + o, v))
    # crane beam, machines, tank, gallery
    for x in (x0 + 1.6, x1 - 1.6):
        S.beam("yellow", (x, y0 + 1, 5.9), (x, y1 - 1, 5.9), .4, .26)
        for i in range(0, 9): S.box("rust", at(x, y0 + 1 + i * (y1 - y0 - 2) / 8, 2.9), (.24, .24, 5.6), "xXyY", density=.6)
    for q in (0, 1.1): S.beam("yellow", (x0 + 1.6, 5 + q, 6.4), (x1 - 1.6, 5 + q, 6.4), .5, .22)
    S.box("yellow", at(cx - 3, 5.55, 6.75), (1.8, 1.7, .7)); S.rod("dark", (cx - 3, 5.55, 6.4), (cx - 3, 5.55, 3.6), .03, 4); S.box("rust", at(cx - 3, 5.55, 3.4, 20), (.35, .2, .5))
    for i, (x, y, a) in enumerate(((-48.5, -16, 0), (-36.8, -9, 90), (-48.4, -3, 10), (-37, 9.5, 80), (-47.8, 12, 0))):
        S.box("green" if i % 2 else "blue", at(x, y, .7, a), (2.6, 1.6, 1.2)); S.box("rust", at(x, y, 1.6, a) @ at(-.5, 0, 0), (1.2, 1.2, .9)); S.tube("rust", [at(x, y, 1.5, a) @ Vector((.3, -.6, 0)), at(x, y, 1.5, a) @ Vector((.3, .75, 0))], .55, 18, caps=True)
        S.tube("dark", [at(x, y, 1.5, a) @ Vector((.3, .78, 0)), at(x, y, 1.5, a) @ Vector((.3, .92, 0))], .8, 20, caps=True)
        S.kind = "soft"; S.tube("rust", [(x, y, 2), (x, y, 3.4), (x + .6, y, 3.8), (x + 1.8, y, 3.8)], .09, 8); S.kind = "solid"
    S.prism("rust", at(x0 + .4, y1 - 8.4, 3.6), rect(0, 0, w - .8, 8), [rect(6.4, 1.6, 11.6, 6.6)], .12)      # gallery with a way through
    for x in (x0 + 3, cx, x1 - 3): S.box("rust", at(x, y1 - 8.2, 1.8), (.2, .2, 3.4), density=.6)
    S.kind = "soft"
    for q in (.55, 1.05): S.rod("yellow", (x0 + .5, y1 - 8.4, 3.6 + q), (x1 - .5, y1 - 8.4, 3.6 + q), .025, 5)
    for i in range(10): S.rod("yellow", (x0 + .5 + i * (w - 1) / 9, y1 - 8.4, 3.6), (x0 + .5 + i * (w - 1) / 9, y1 - 8.4, 4.65), .025, 5)
    S.kind = "solid"
    S.scatter(x0 + 1, y0 + 1, x1 - 1, y1 - 1, .1, 520, 100, .4)
    S.pile(-46, -8, .1, 2.8, .9, 101); S.pile(-38.5, 2, .1, 2.2, .7, 102); S.pile(-50, 6, .1, 1.7, .6, 103)
    for i in range(16): barrel(r.uniform(x0 + 2, x1 - 2), r.uniform(y0 + 3, y1 - 3), .1, r, r.random() < .4)
    S.scatter(x1 + .5, y0 - 3, x1 + 5, y1 + 3, .02, 200, 104); S.scatter(x0 - 4, y0 - 4, x1 + 2, y0 - .6, .02, 130, 105)


def sash(x, y, z, w, h, r):
    """Steel window in a wall that runs north-south."""
    kind, S.kind = S.kind, "detail"
    P = lambda u, v: (x, y - w / 2 + u, z + v)
    nx, nz = 5, 6
    for i in range(nx + 1):
        if 0 < i < nx and r.random() < .3: continue
        S.rod("rust", P(w * i / nx, 0), P(w * i / nx, h if i in (0, nx) else h + .5), .02, 4)
    for j in range(nz + 1):
        if 0 < j < nz and r.random() < .3: continue
        S.rod("rust", P(0, h * j / nz), P(w, h * j / nz), .02, 4)
    for i in range(nx):
        for j in range(nz):
            if r.random() < .32:
                v = [Vector(P(w * a / nx, h * b / nz)) for a, b in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))]
                if r.random() < .5: v = v[:3]
                S._add("glass", v, [tuple(range(len(v)))], [(p.y, p.z) for p in v], [(1, 1)] * len(v), (2, 2), False, .1)
    S.kind = kind


# ------------------------------------------------------------------ half-round hangar
def hangar():
    S.tag = "hangar"; r = random.Random(23)
    cx, y0, y1, R = 33.0, -20.0, 8.0, 7.6; n, k = 26, 14
    S.prism("floor", at(cx - R, y0, .1), rect(-.4, -.4, 2 * R + .4, y1 - y0 + .4), (), .5, side="concrete")
    gone = {(5, 3), (6, 3), (6, 4), (5, 4), (7, 4), (19, 8), (20, 8), (19, 9), (20, 9), (21, 9), (12, 11), (13, 11), (12, 12), (22, 2), (3, 10), (24, 5), (15, 2), (15, 1)}
    def arch(rad, inside):
        rows = []
        for j in range(k + 1):
            y = y0 + (y1 - y0) * j / k
            row = [(cx + rad * math.cos(math.pi * i / n), y, .1 + rad * math.sin(math.pi * i / n)) for i in range(n + 1)]
            rows.append(row if inside else row)
        return rows
    S.grid("sheet", arch(R, False)[::-1], True, uv=lambda u, v: (v, u), skip=lambda i, j: (i, k - 1 - j) in gone)
    S.grid("sheet", arch(R - .06, True), True, uv=lambda u, v: (v, u), skip=lambda i, j: (i, j) in gone)
    for j in range(k // 2 + 1):
        y = y0 + (y1 - y0) * j / (k // 2) + (.1 if j == 0 else -.1 if j == k // 2 else 0)
        for i in range(n):
            a, b = math.pi * i / n, math.pi * (i + 1) / n
            S.beam("rust", (cx + (R - .18) * math.cos(a), y, .1 + (R - .18) * math.sin(a)), (cx + (R - .18) * math.cos(b), y, .1 + (R - .18) * math.sin(b)), .16, .1)
    for i in range(2, n - 1, 3):
        a = math.pi * i / n; S.box("rust", at(cx + (R - .1) * math.cos(a), (y0 + y1) / 2, .1 + (R - .1) * math.sin(a)), (.06, y1 - y0, .1), density=.4)
    arc = [(R - .1 + (R - .1) * math.cos(math.pi * i / 24), (R - .1) * math.sin(math.pi * i / 24)) for i in range(25)]
    S.wall("sheet", (cx + R - .1, y1 - .1), (cx - R + .1, y1 - .1), .1, 1, .08, [rect(4.2, .001, 9.0, 4.2), rag(11.2, 3.2, 1.2, 1.1, 33)], outline=arc)
    S.wall("sheet", (cx - R + .1, y0 + .1), (cx + R - .1, y0 + .1), .1, 1, .08, [rect(2.5, .001, 12.5, 4.7)], outline=arc)
    S.box("sheet", at(cx - 6.6, y0 - .15, 2.4, 4), (3.6, .1, 4.6)); S.box("sheet", at(cx + 8.6, y0 - 1.2, 2.4, 62), (4.4, .1, 4.6))
    # aeroplane-sized emptiness, with crates, benches and an engine hoist
    for i in range(12):
        x, y = cx + r.choice((-1, 1)) * r.uniform(3.6, 6.2), r.uniform(y0 + 3, y1 - 3); s = r.uniform(.8, 1.4)
        S.box("wood", at(x, y, .1 + s / 2, r.uniform(-20, 20)), (s, s * 1.2, s))
        if r.random() < .4: S.box("wood", at(x, y, .1 + s * 1.4, r.uniform(-30, 30)), (s * .8, s * .8, s * .8))
    for i in range(14): barrel(cx + r.choice((-1, 1)) * r.uniform(3, 6.4), r.uniform(y0 + 1, y1 - 1), .1, r, r.random() < .3)
    S.scatter(cx - 6, y0 + 1, cx + 6, y1 - 1, .1, 260, 120); S.scatter(cx - 9, y0 - 6, cx + 9, y0 - .5, .02, 150, 121)
    S.kind = "soft"
    for i in range(3): S.tube("rust", [(cx - 3 + i * 3, y0 + 4, R - 1 + .1), (cx - 3 + i * 3, y0 + 4, 4.6)], .012, 3); S.tube("white", [(cx - 3 + i * 3, y0 + 4, 4.7), (cx - 3 + i * 3, y0 + 4, 4.45)], [.05, .28], 12)
    S.kind = "solid"


# ------------------------------------------------------------------ silos, round tower, chimney
def towers():
    S.tag = "silos"; r = random.Random(34)
    for i, (x, y, c) in enumerate(((50, 20, "white"), (56.4, 20, "sheet"), (53.2, 14.4, "rust"))):
        S.tube(c, [(x, y, 3), (x, y, 14), (x, y, 14.02), (x, y, 15.8)], [2.7, 2.7, 2.8, .4], 26, caps=True); S.tube(c, [(x, y, 1.2), (x, y, 3)], [.4, 2.7], 26, caps=True)
        for k in range(6): S.box("concrete" if k % 2 else "rust", at(x + 2.5 * math.cos(TAU * k / 6), y + 2.5 * math.sin(TAU * k / 6), 1.6), (.26, .26, 3.2), density=.6)
        S.kind = "soft"
        for z in (5, 8, 11): S.tube("rust", [(x, y, z), (x, y, z + .12)], 2.76, 26)
        for q in (-.25, .25): S.rod("rust", (x + q, y - 2.95, .1), (x + q, y - 2.95, 15), .03, 5)
        for q in range(36): S.rod("rust", (x - .25, y - 2.95, .4 + q * .4), (x + .25, y - 2.95, .4 + q * .4), .015, 4)
        S.kind = "solid"
    S.prism("rust", at(49, 16.6, 14.3), rect(0, 0, 8.6, 1.1), (), .08)
    S.kind = "soft"
    for y in (16.6, 17.7):
        for q in (.5, 1.0): S.rod("yellow", (49, y, 14.3 + q), (57.6, y, 14.3 + q), .02, 4)
        for i in range(6): S.rod("yellow", (49 + i * 1.7, y, 14.3), (49 + i * 1.7, y, 15.3), .02, 4)
    S.kind = "solid"
    S.scatter(46, 9, 60, 24, .02, 160, 130)
    # round brick water tower, open at the top: fly in at the foot, out through the dome
    S.tag = "round"; x, y, R, H = -52.0, 36.0, 5.4, 17.0; n = 40; k = 17
    def hole(i, j):
        a = i % n
        return (j < 4 and (18 <= a <= 22)) or (j < 4 and (38 <= a or a <= 1)) or (6 <= j <= 8 and a % 10 in (4, 5, 6)) or (12 <= j <= 14 and a % 8 in (3, 4)) or (9 <= j <= 11 and 27 <= a <= 31 and (a, j) not in ((27, 9), (31, 11), (31, 9)))
    pts = [(x, y, H * j / k) for j in range(k + 1)]
    S.tube("brick", pts, R, n, skip=lambda i, j: hole(i, j)); S.tube("plaster", pts, R - .5, n, inside=True, skip=lambda i, j: hole(n - 1 - i, j))
    ang = lambda i: -TAU * (i / n - .25)
    def rim(i0, i1, j0, j1):
        """Closes the thickness of the wall round an opening."""
        frames = []
        P = lambda i, j, rad: Vector((x, y, H * j / k)) + ring_dir(i) * rad
        for a, b in (((i0, j0), (i0, j1)), ((i0, j1), (i1, j1)), ((i1, j1), (i1, j0)), ((i1, j0), (i0, j0))):
            m = max(abs(a[0] - b[0]), 1); line = [(a[0] + (b[0] - a[0]) * t / m, a[1] + (b[1] - a[1]) * t / m) for t in range(m + 1)]
            S.grid("brick", [[P(i, j, R - .5) for i, j in line], [P(i, j, R) for i, j in line]])
    def ring_dir(i):
        d = Vector((0, 0, 1)); s = d.cross(Vector((1, 0, 0))).normalized(); u = s.cross(d).normalized(); a = -TAU * (i / n - .25)
        return s * math.cos(a) + u * math.sin(a)
    rim(18, 23, 0, 4); rim(38, 42, 0, 4)
    for a in range(0, 40, 10): rim(a + 4, a + 7, 6, 9)
    for a in range(0, 40, 8): rim(a + 3, a + 5, 12, 15)
    rim(27, 32, 9, 12)
    S.tube("concrete", [(x, y, H), (x, y, H + .4)], R + .35, n); S.tube("concrete", [(x, y, H + .4), (x, y, H)], R - .5, n)
    ringo = lambda rad, z: [Vector((x, y, z)) + ring_dir(i) * rad for i in range(n + 1)]
    S.grid("concrete", [ringo(R + .35, H + .4), ringo(R - .5, H + .4)]); S.grid("concrete", [ringo(R - .5, H), ringo(R + .35, H)])
    for i in range(12):                                                # ribs of the dome, half its skin
        a = TAU * i / 12; q = [Vector((x + (R - .2) * math.cos(a) * math.cos(t), y + (R - .2) * math.sin(a) * math.cos(t), H + .4 + 3.4 * math.sin(t))) for t in [math.radians(k * 12) for k in range(7)]]
        S.tube("rust", q, .07, 6)
        if i in (0, 1, 2, 5, 6):
            b = TAU * (i + 1) / 12; q2 = [Vector((x + (R - .2) * math.cos(b) * math.cos(t), y + (R - .2) * math.sin(b) * math.cos(t), H + .4 + 3.4 * math.sin(t))) for t in [math.radians(k * 12) for k in range(7)]]
            m = 5 if i != 5 else 3
            S.grid("sheet", [[q[j], q2[j]] for j in range(m)]); S.grid("sheet", [[q2[j], q[j]] for j in range(m)])
    S.tube("rust", [Vector((x + 1.6 * math.cos(TAU * i / 20), y + 1.6 * math.sin(TAU * i / 20), H + 3.62)) for i in range(21)], .07, 6)
    S.prism("floor", at(x, y, .1), [(5.8 * math.cos(TAU * i / 24), 5.8 * math.sin(TAU * i / 24)) for i in range(24)], (), .4)
    for q in range(3):
        a0 = q * 2.0 + .6
        S.prism("concrete", at(x, y, 5.2 + q * 4), [((R - .5) * math.cos(a0 + t * .16), (R - .5) * math.sin(a0 + t * .16)) for t in range(9)] + [(3.4 * math.cos(a0 + t * .16), 3.4 * math.sin(a0 + t * .16)) for t in range(8, -1, -1)], (), .2, rebar=2)
    S.pile(x - 2.4, y + 2.0, .1, 1.8, .6, 131); S.scatter(x - 9, y - 9, x + 9, y - 5.6, .02, 90, 132)
    # chimney
    S.tag = "chimney"; x, y = -21.0, 14.0
    S.box("brick", at(x, y, 1.5), (5, 5, 3), world=True); z = [3 + i * 3 for i in range(11)]
    S.tube("brick", [(x, y, h) for h in z], [2.0 - (h - 3) * .024 for h in z], 24); S.tube("concrete", [(x, y, 33), (x, y, 33.05), (x, y, 34.2), (x, y, 34.25)], [1.35, 1.6, 1.6, 1.2], 24); S.tube("dark", [(x, y, 34.2), (x, y, 30)], 1.15, 24)
    S.kind = "soft"
    for h in range(6, 33, 4): S.tube("rust", [(x, y, h), (x, y, h + .14)], 2.05 - (h - 3) * .024, 24)
    for q in range(74): S.tube("rust", [(x + 2.25 - q * .4 * .024, y - .25, 3.4 + q * .4), (x + 2.25 - q * .4 * .024, y + .25, 3.4 + q * .4)], .014, 3, density=.3)
    S.kind = "solid"


# ------------------------------------------------------------------ conveyor gallery, pipe bridge, lattice tower, crane
def spans():
    S.tag = "gallery"; r = random.Random(45)
    a, b = Vector((49.0, -4.0, 1.9)), Vector((31.2, BY + 10.3, 3 * FL + 1.6)); d = b - a; L = d.length; d.normalize()
    s = d.cross(Vector((0, 0, 1))).normalized(); u = s.cross(d)
    m = Matrix(((s.x, d.x, u.x, a.x), (s.y, d.y, u.y, a.y), (s.z, d.z, u.z, a.z), (0, 0, 0, 1)))
    n = int(L / 3); q = L / n; W, H = 3.2, 3.0
    for i in range(n):
        y = (i + .5) * q
        S.box("wood" if i not in (5, 11) else "rust", m @ at(0, y, -H / 2 - .05), (W, q - .02, .1))
        if i not in (4, 9): S.box("sheet", m @ at(0, y, H / 2 + .05), (W + .3, q + .05, .07))
        for k in (-1, 1):
            if (i, k) in ((3, 1), (7, -1), (8, -1), (12, 1)): continue
            if i % 3 == 1: S.prism("sheet", m @ at(k * W / 2, y, 0) @ Matrix(((0, 0, k, 0), (1 if k > 0 else -1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), rect(-q / 2, -H / 2, q / 2, H / 2), [rect(-q / 2 + .5, 0, q / 2 - .5, 1.0)], .06)
            else: S.box("sheet", m @ at(k * W / 2, y, 0), (.06, q - .02, H))
        for k in (-1, 1): S.box("rust", m @ at(k * (W / 2 - .08), i * q, 0), (.1, .1, H), density=.5)
        S.box("rust", m @ at(0, i * q, H / 2 - .06), (W, .1, .1), density=.5)
    for i, t in enumerate((.18, .40, .62, .84)):
        p = a.lerp(b, t); w = 1.4 + p.z * .10
        for k in (-1, 1):
            for e in (-1, 1): S.rod("rust", p + s * k * 1.4 + d * e * .6 - Vector((0, 0, 1.7)), Vector((p.x, p.y, 0)) + s * k * w * 1.25 + Vector((d.x, d.y, 0)) * e * w * .7, .11, 6)
        S.kind = "soft"
        for z in range(1, int(p.z / 2.6)): 
            f = z / (p.z / 2.6)
            for e in (-1, 1): S.rod("rust", Vector((p.x, p.y, p.z * f)) + s * w * 1.2 + d * e * .6, Vector((p.x, p.y, p.z * f)) - s * w * 1.2 + d * e * .6, .05, 4)
        S.kind = "solid"
        S.box("concrete", at(p.x, p.y, .1, 40), (4.2, 2.4, .5))
    S.box("concrete", at(49.6, -4.9, .1, 38), (5, 3, .3))
    # pipe bridge from the hall to the block
    S.tag = "bridge"; y = 21.5
    for k, (o, rad, c) in enumerate(((0, .42, "sheet"), (1.05, .28, "rust"), (1.75, .2, "white"))):
        S.tube(c, [(-41 - o, 15, 5.2), (-41 - o, 19.6 + o, 5.2), (-40 - o, 20.8 + o, 5.2), (-36, y + o, 5.2), (-24, y + o, 5.2), (-15 + o, y + o, 5.2), (-14 + o, y + 1 + o, 5.2), (-14 + o, BY + .4, 5.2)], rad, 14)
    for x in (-37, -29.5, -22, -16):
        for o in (-.8, 2.6): S.box("rust", at(x, y + o, 2.35), (.2, .2, 4.7), density=.6)
        S.box("rust", at(x, y + .9, 4.7), (.2, 4.0, .2), density=.6)
        S.kind = "soft"; S.rod("rust", (x, y - .8, .4), (x, y + 2.6, 4.4), .04, 4); S.kind = "solid"
    # red and white lattice mast in the yard
    S.tag = "mast"; x, y = 13.0, 9.0
    for i in range(6): S.truss("orange" if i % 2 == 0 else "white", (x, y, .3 + i * 4.6), (x, y, .3 + (i + 1) * 4.6), 4.4 - i * .5, 2, .10, 4.4 - (i + 1) * .5)
    for k in (-1, 1):
        for e in (-1, 1): S.box("concrete", at(x + k * 2.2, y + e * 2.2, .2), (1.1, 1.1, .7))
    S.prism("rust", at(x - 1.3, y - 1.3, 28.0), rect(0, 0, 2.6, 2.6), [rect(.8, .8, 1.8, 1.8)], .08); S.rod("rust", (x, y, 28), (x, y, 34), .05, 5); S.truss("orange", (x - 1, y, 28.4), (x + 7.5, y, 28.4), .9, 6, .05, .3)
    S.kind = "soft"; S.rod("dark", (x + 7.2, y, 28.3), (x + 7.2, y, 16), .02, 3); S.box("rust", at(x + 7.2, y, 15.7), (.4, .3, .6)); S.kind = "solid"
    # tower crane behind the block
    S.tag = "crane"; x, y, H = -10.0, 51.0, 41.0
    S.box("concrete", at(x, y, .5), (6, 6, 1.4)); S.truss("yellow", (x, y, 1), (x, y, H), 1.9, 22, .09, hard=True, brace=.5)
    S.box("yellow", at(x, y, H + .3), (2.5, 2.5, .6)); S.box("white", at(x + 1.7, y - .9, H + 1.9), (1.3, 1.7, 2.0)); S.truss("yellow", (x, y, H + .6), (x, y, H + 7), 1.6, 4, .07, .4)
    S.truss("yellow", (x, y, H + 1.2), (x + 44, y - 14, H + 1.2), 1.5, 26, .07, 1.0, hard=True, brace=.45); S.truss("yellow", (x, y, H + 1.2), (x - 14, y + 4.4, H + 1.2), 1.5, 8, .07, hard=True)
    S.box("concrete", at(x - 12.6, y + 4.0, H + .2, -17), (2.6, 1.6, 2.6)); S.kind = "soft"
    top = Vector((x, y, H + 7))
    for t in (.45, .85): S.rod("dark", top, Vector((x + 44 * t, y - 14 * t, H + 1.9)), .035, 4)
    S.rod("dark", top, (x - 13, y + 4.1, H + 1.9), .035, 4); h = Vector((x + 44 * .62, y - 14 * .62, 0)); S.rod("dark", h + Vector((0, 0, H + .4)), h + Vector((0, 0, 24.5)), .03, 4); S.box("yellow", at(h.x, h.y, 24), (.5, .4, .9)); S.kind = "solid"


# ------------------------------------------------------------------ yard
def big_pipe(p, q, r=1.45, t=.16, mat="concrete"):
    S.pipe(mat, [p, tuple((a + b) / 2 for a, b in zip(p, q)), q], r, t, 24)


def yard():
    S.tag = ""; r = random.Random(56)
    # aprons and roads
    for x0, y0, x1, y1, m, k in ((-32, -8, 12, 24.6, "floor", 1), (14, -30, 47, -20.6, "floor", 2), (-31.5, -27, -10, -9, "asphalt", 3)):
        o = torn((x0, y0), (x1, y0), k, -.9, 1.4)[:-1] + torn((x1, y0), (x1, y1), k + 10, -.9, 1.4)[:-1] + torn((x1, y1), (x0, y1), k + 20, -.9, 1.4)[:-1] + torn((x0, y1), (x0, y0), k + 30, -.9, 1.4)[:-1]
        S.prism(m, at(0, 0, .05), o, (), .35, uv=lambda x, y: (x, y), density=.6)
    S.prism("asphalt", at(0, 0, .03), rect(-72, -63, 72, -55), (), .3, density=.5); S.prism("asphalt", at(0, 0, .04), rect(-4, -55, 4, -30), (), .3, density=.5)
    for y in (-54.8, -63.2): S.box("concrete", at(0, y, .1), (144, .3, .28), "xyYZ", density=.5)
    S.kind = "soft"
    for i in range(-17, 18): S.box("white", at(i * 4 + 1, -59, .036), (1.7, .14, .012), "Z", density=.4)
    S.kind = "solid"
    # wall round the works
    for a, b in (((-66, -52), (-6.5, -52)), ((6.5, -52), (66, -52)), ((66, -52), (66, 54)), ((66, 54), (-66, 54)), ((-66, 54), (-66, -52))):
        a, b = Vector(a), Vector(b); L = (b - a).length; n = int(L / 3); d = (b - a) / n
        for i in range(n):
            p, q = a + d * i, a + d * (i + 1); k = r.random()
            S.box("concrete", at(p.x, p.y, 1.25), (.26, .26, 2.5), density=.6)
            if k < .07: continue
            if k < .13: S.box("concrete", at((p.x + q.x) / 2 + r.uniform(-1, 1), (p.y + q.y) / 2 + r.uniform(.8, 1.4), .12, math.degrees(math.atan2(d.y, d.x)) + r.uniform(-12, 12), r.uniform(-4, 4)), (2.7, 2.1, .12)); continue
            S.box("concrete" if k < .8 else "plaster", at((p.x + q.x) / 2, (p.y + q.y) / 2, 1.12, math.degrees(math.atan2(d.y, d.x)), r.uniform(-2, 2) if k < .3 else 0), (2.8, .12, 2.2), "yYZz")
    for x in (-6.2, 6.2): S.box("brick", at(x, -52, 1.6), (.9, .9, 3.2)); S.box("concrete", at(x, -52, 3.28), (1.1, 1.1, .16))
    S.kind = "soft"
    for i in range(9): S.rod("rust", (-5.6 + i * .55, -51.2 + i * .22, .15), (-5.6 + i * .55, -51.2 + i * .22, 2.3), .025, 4)
    for z in (.2, 1.2, 2.2): S.rod("rust", (-5.7, -51.3, z), (-1.1, -49.4, z), .035, 4)
    S.kind = "solid"
    # guard house
    for a, b, h in (((9, -50), (14, -50), [rect(1, 1, 4, 2.3)]), ((14, -50), (14, -45.6), [rect(1, 1, 3.2, 2.3)]), ((14, -45.6), (9, -45.6), []), ((9, -45.6), (9, -50), [rect(1.2, .02, 2.4, 2.2)])): S.wall("plaster", a, b, 0, 2.9, .22, h, back="plaster")
    S.prism("concrete", at(8.4, -50.6, 3.1), rect(0, 0, 6.2, 5.6), [rag(4.2, 3.4, 1.1, .9, 61)], .2, rebar=2)
    # long steel pipe to fly through, a stack of concrete pipes, loose ones
    kink = [(-6, -36, 1.95), (6, -37.4, 1.95), (16, -39.6, 1.95), (27, -40.4, 1.95), (38, -39.4, 1.95)]
    S.pipe("rust", kink, 1.75, .06, 26, skip=lambda i, j: (j == 2 and 9 <= i <= 14 and (i, j) != (9, 2)))
    for p in (kink[0], kink[1], kink[3], kink[4]): S.box("concrete", at(p[0] + .4, p[1], .1), (1.0, 3.6, .5))
    for i in range(3): big_pipe((46 + i * 3.45, -38, 1.63), (46 + i * 3.45, -32.6, 1.63))
    for i in range(2): big_pipe((47.72 + i * 3.45, -38, 4.62), (47.72 + i * 3.45, -32.6, 4.62))
    for p, q in (((24, -33, 1.6), (28.6, -30.6, 1.6)), ((51, -24, 1.6), (54.4, -28.4, 1.6)), ((-22, -34, 1.6), (-26.4, -36.4, 1.6)), ((8, -26, 1.5), (4.4, -29.2, 1.5))): big_pipe(p, q)
    big_pipe((-52, -36, 1.62), (-52.6, -41.4, 1.62)); big_pipe((58, 0, 1.3), (60, 4.6, 1.3), 1.15)
    # beams, timber, slabs
    for i in range(16): S.box("wood", at(39 + r.uniform(-2, 2), -46.6 + r.uniform(-1.4, 1.4), .2 + i * .09, r.uniform(-16, 16), r.uniform(-3, 3)), (6.4, .24, .22), density=.6)
    for i in range(7): S.box("wood", at(-14 + i * .2, -41 + r.uniform(-.6, .6), .35 + i * .05, r.uniform(15, 65), 0, r.uniform(-14, 14)), (5.6, .28, .24), density=.6)
    for i in range(6): S.beam("rust", (-36 + r.uniform(-1, 1), -40 + i * .5, .25 + i * .05), (-29 + r.uniform(-1, 1), -41 + i * .6, .25 + i * .06), .3, .2)
    for i in range(6): S.box("concrete", at(56, -46, .2 + i * .24, r.uniform(-5, 5)), (4.6, 2.2, .18))
    for x, y, q, s in ((-14, -34, 3.0, 1), (18, -28, 2.2, 2), (42, -26, 3.4, 3), (-28, -46, 3.2, 4), (58, 34, 4.0, 5), (40, 14, 2.6, 6), (-26, 8, 2.0, 7), (-7.5, -19, 1.6, 8), (-60, 8, 3.0, 9), (22, -4, 1.8, 10)):
        S.pile(x, y, -.05, q, q * .32, 140 + s)
    S.scatter(-32, -26, 24, 24, .06, 620, 150, .5); S.scatter(-60, -50, 62, -28, .02, 420, 151, .6); S.scatter(36, -26, 62, 50, .02, 260, 152, .6)
    for i in range(26): barrel(r.uniform(-30, 46), r.uniform(-48, -30) if i % 2 else r.uniform(-8, 18), .05, r, r.random() < .5)
    for i in range(30):                                                 # tyres
        x, y = (-9 + r.uniform(-1.6, 1.6), -27 + r.uniform(-1.6, 1.6)) if i < 18 else (r.uniform(-30, 50), r.uniform(-48, 20)); z = .12 + (i % 5) * .2 * (i < 18)
        c = Vector((x, y, z)); n = 14
        S.grid("rubber", [[c + Vector(((.36 + .13 * math.cos(t)) * math.cos(TAU * k / n), (.36 + .13 * math.cos(t)) * math.sin(TAU * k / n), .11 * math.sin(t))) for k in range(n + 1)] for t in [TAU * j / 8 for j in range(8, -1, -1)][::-1]], True, density=.4)
    # poles with slack wires
    S.kind = "soft"; poles = [(-60, -53.4), (-34, -53.4), (-10, -53.4), (18, -53.4), (44, -53.4), (64, -53.4)]
    for i, (x, y) in enumerate(poles):
        S.kind = "solid"; S.tube("wood", [(x, y, -.2), (x + .1 * (i % 3 - 1), y, 8.6)], [.15, .11], 8); S.kind = "soft"; S.box("wood", at(x, y, 8.1), (.12, 1.9, .12), density=.5)
    for (x, y), (x2, y2) in zip(poles, poles[1:]):
        for o in (-.8, 0, .8): S.tube("dark", [(x + (x2 - x) * t, y + o, 8.2 - 4 * .9 * t * (1 - t)) for t in [k / 10 for k in range(11)]], .012, 3, density=.2)
    S.kind = "solid"


def plants():
    """[kind, x, y, z, turn, size]: 0 grass, 1 weed, 2 ivy (turn = way it faces), 3 bush."""
    r = random.Random(77); out = []
    def add(k, x, y, z, a, s): out.append([k, round(x, 2), round(y, 2), round(z, 2), round(a % 360), round(s, 2)])
    def along(a, b, n, spread, z=0, weeds=.35, big=.08):
        for i in range(n):
            t = r.random(); q = r.random(); x = a[0] + (b[0] - a[0]) * t + r.gauss(0, spread); y = a[1] + (b[1] - a[1]) * t + r.gauss(0, spread)
            add(3 if q < big else 1 if q < big + weeds else 0, x, y, z, r.uniform(0, 360), r.uniform(.6, 1.35))
    along((-66, -51), (-7, -51), 130, .7); along((7, -51), (66, -51), 130, .7); along((65, -51), (65, 53), 200, .7); along((65, 53), (-65, 53), 220, .7); along((-65, 53), (-65, -51), 200, .7)
    along((-32, 26), (32, 26), 90, .4); along((-31.6, 42.4), (31.6, 42.4), 170, .8, big=.16); along((-31.8, 27), (-31.8, 41), 60, .5); along((-52.8, -26), (-52.8, 17), 130, .5, big=.12); along((-52, -27), (-33, -27), 40, .5); along((-32.2, -26), (-32.2, 17), 70, .4)
    along((24.8, -20), (24.8, 8), 70, .4); along((41.2, -20), (41.2, 8), 80, .5, big=.12); along((26, 9), (40, 9), 50, .6); along((-6, -38.3), (38, -42), 120, .8); along((-6, -34), (38, -37), 90, .7)
    for x, y, q, n in ((13, 9, 2.6, 60), (52, 18, 5, 110), (-52, 36, 6.6, 120), (-21, 14, 3.6, 50), (50, -35, 6, 90), (-10, 51, 5, 80), (56, -46, 3, 40), (-14, -34, 3.6, 40), (18, -28, 2.8, 26), (42, -26, 4, 36), (-28, -46, 4, 40), (58, 34, 5, 60), (-60, 8, 4, 44)):
        for i in range(n):
            a = r.uniform(0, TAU); d = q * (.7 + .5 * r.random()); k = r.random(); add(3 if k < .10 else 1 if k < .42 else 0, x + d * math.cos(a), y + d * math.sin(a), 0, r.uniform(0, 360), r.uniform(.6, 1.4))
    for i in range(1500):                                             # loose, denser towards the wall
        x, y = r.uniform(-64, 64), r.uniform(-50, 52); k = r.random()
        if -54 < x < -31 and -28 < y < 19 or -32 < x < 32 and 25 < y < 43 or 24 < x < 42 and -22 < y < 10 or abs(x) < 4.5 and y < -29: continue
        if -32 < x < 12 and -8 < y < 25 and k > .16: continue
        if -31 < x < -10 and -27 < y < -9 and k > .14: continue
        add(3 if k < .045 else 1 if k < .30 else 0, x, y, 0, r.uniform(0, 360), r.uniform(.55, 1.25))
    for f in range(1, 6):                                             # what found some earth on the floors
        for i in range(26 if f < 5 else 120): add(0 if r.random() < .6 else 1, r.uniform(-30, 27), BY + r.choice((r.uniform(.4, 1.4), r.uniform(.5, 14))), f * FL, r.uniform(0, 360), r.uniform(.35, .8))
    for i in range(46): add(r.choice((0, 0, 1)), r.uniform(-51, -34), r.uniform(-25, 16), .1, r.uniform(0, 360), r.uniform(.4, .9))
    def climb(a, b, n, top, face, z=0):
        for i in range(n):
            t = r.random(); h = top * r.random() ** 1.5; add(2, a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, z + h, face, r.uniform(.8, 1.5))
    climb((-31.2, 41), (-31.2, 33), 46, 13, 270); climb((-52.35, -20), (-52.35, 2), 60, 5.4, 270); climb((-40.6, 17.35), (-44, 17.35), 24, 6.4, 0); climb((-33.2, 17.35), (-34.4, 17.35), 8, 5, 0); climb((-30, 41.75), (-8, 41.75), 40, 7, 0); climb((-3, 41.75), (9, 41.75), 20, 11, 0)
    climb((-31, 26.3), (-22, 26.3), 22, 6, 180); climb((66.1 - .4, -30), (66.1 - .4, 30), 46, 1.4, 270); climb((-65.7, -40), (-65.7, 40), 46, 1.4, 90)
    for i in range(70):
        a = r.uniform(0, 360); h = 13 * r.random() ** 1.4; q = math.radians(a); add(2, -52 + 5.5 * math.sin(q), 36 + 5.5 * math.cos(q), h, a, r.uniform(.8, 1.4))
    return out


def panes():
    """Whole sheets of glass that break: [x, y, z of the centre, turn, width, height]."""
    out = [[x, y, z + 1.72, 0, 5.5, 3.0] for x, y, z in OPEN if z > 3 and x < 20 or z > 14][:8]
    out += [[-49.0 + .1, -26, 2.9, 0, 2.2, 2.8], [-36.1, -26, 2.9, 0, 2.2, 2.8], [-42.5, -26, 9.4, 0, 2.6, 2.6], [cx_hangar, 7.9, 2.2, 0, 4.8, 4.1], [11.5, -50, 1.65, 0, 3.0, 1.3]]
    return [[round(q, 3) for q in o] for o in out]


cx_hangar = 33.0 + 7.5 - 6.6


def light(sun_dir, samples, size):
    s = gpu(); s.cycles.samples = samples; s.cycles.max_bounces = 6; s.cycles.diffuse_bounces = 5; s.cycles.use_denoising = False
    w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True; nt = w.node_tree
    bg = next(n for n in nt.nodes if n.type == "BACKGROUND"); tc = nt.nodes.new("ShaderNodeTexCoord"); sep = nt.nodes.new("ShaderNodeSeparateXYZ"); ramp = nt.nodes.new("ShaderNodeValToRGB")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0]); nt.links.new(sep.outputs[2], ramp.inputs[0]); nt.links.new(ramp.outputs[0], bg.inputs[0])
    e = ramp.color_ramp.elements; e[0].position = 0; e[0].color = (.80, .82, .84, 1); e[1].position = .75; e[1].color = (.42, .56, .78, 1)
    l = bpy.data.lights.new("sun", "SUN"); l.energy = 0; l.angle = .02; l.color = (1, .93, .82); o = bpy.data.objects.new("sun", l); s.collection.objects.link(o); o.rotation_euler = (-Vector(sun_dir)).to_track_quat("-Z", "Y").to_euler()
    return s, bg, l


def bake(objs, size, samples):
    """Sky with all its bounces, plus the bounces of the sun. The sun itself shines in the game."""
    s, bg, sun = light(SUN, samples, size)
    s.render.bake.margin = 3; s.render.bake.use_clear = True; s.render.bake.margin_type = "EXTEND"; s.render.bake.use_pass_color = False
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True); o.data.uv_layers.active_index = len(o.data.uv_layers) - 1; o.data.uv_layers[-1].active_render = True
    bpy.context.view_layer.objects.active = objs[0]
    total = 0
    for name, sky, energy, direct in (("sky", 1.0, 0.0, True), ("sun", 0.0, math.pi * SUN_ENERGY, False)):
        im = bpy.data.images.new(name, size, size, alpha=False, float_buffer=True)
        bg.inputs[1].default_value = sky; sun.energy = energy
        for m in {x for o in objs for x in o.data.materials}:
            t = m.node_tree.nodes.get("bake") or m.node_tree.nodes.new("ShaderNodeTexImage"); t.name = "bake"; t.image = im; m.node_tree.nodes.active = t
        s.render.bake.use_pass_direct = direct; s.render.bake.use_pass_indirect = True
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"} if direct else {"INDIRECT"}, margin=3)
        a = np.empty(size * size * 4, np.float32); im.pixels.foreach_get(a); total = total + a.reshape(size, size, 4)[..., :3]
        bpy.data.images.remove(im); print("BAKED", name, round(float(a.reshape(-1, 4)[:, :3].mean()), 3), flush=True)
    return total


SUN = (-.45, -.62, .62)          # towards the sun
SUN_ENERGY = 2.0                 # like light_energy in the game
RANGE = 4.0                      # brightest value the light map can hold


def store(light, path):
    """Square root keeps the dark rooms smooth in eight bits."""
    size = light.shape[0]; a = np.ones((size, size, 4), np.float32); a[..., :3] = np.sqrt(np.clip(light / RANGE, 0, 1))
    im = bpy.data.images.new("out", size, size, alpha=False); im.colorspace_settings.name = "Non-Color"; im.pixels.foreach_set(a.ravel())
    im.filepath_raw = path; im.file_format = "WEBP"; im.save(quality=94); print("STORED", os.path.basename(path), round(os.path.getsize(path) / 1e6, 1), "MB  mean", round(float(light.mean()), 3))


def main():
    args = sys.argv[sys.argv.index("--") + 1:]; root = args[0]; opt = dict(a.split("=") for a in args[1:])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for f in (block, hall, hangar, towers, spans, yard):
        f(); print("PART %-8s %6d islands %7d faces" % (f.__name__, len(S.islands), sum(len(o["f"]) for o in S.islands)))
    area = sum(o["s"][0] * o["s"][1] * o["d"] ** 2 for o in S.islands); print("AREA %.0f m2" % area)
    size = int(opt.get("bake", 0)) or 4096; S.pack(size, 14)
    objs = S.build(COLORS)
    print("TRIANGLES", sum(len(p.vertices) - 2 for o in objs for p in o.data.polygons), "CHUNKS", len(objs), "SURFACES", sum(len(o.data.materials) for o in objs))
    if "look" in opt:
        look(opt["look"]); return
    out = os.path.join(root, "assets/models/bando"); os.makedirs(out, exist_ok=True); samples = int(opt.get("samples", 128))
    # The ground takes part in the light, and gets a map of its own over 180 x 180 m.
    bpy.ops.mesh.primitive_plane_add(size=180, location=(0, 0, -.03)); g = bpy.context.object; m = bpy.data.materials.new("yard"); m.use_nodes = True
    next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[0].default_value = (.13, .12, .07, 1); g.data.materials.append(m)
    if opt.get("bake") != "0":
        # Baked as one object: Blender goes over the whole picture once per object.
        whole = []
        for o in objs:
            c = o.copy(); c.data = o.data.copy(); bpy.context.scene.collection.objects.link(c); whole.append(c); o.hide_render = True; o.hide_set(True)
        bpy.ops.object.select_all(action="DESELECT")
        for c in whole: c.select_set(True)
        bpy.context.view_layer.objects.active = whole[0]; bpy.ops.object.join(); one = bpy.context.view_layer.objects.active
        store(bake([one], size, samples), os.path.join(out, "light.webp")); store(bake([g], 1024, 256), os.path.join(out, "yard_light.webp"))
        bpy.data.objects.remove(one)
        for o in objs: o.hide_render = False; o.hide_set(False)
    bpy.data.objects.remove(g)
    for i, (t, q) in enumerate(S.boxes):
        e = bpy.data.objects.new("box_%d" % i, None); bpy.context.scene.collection.objects.link(e); e.matrix_world = t @ Matrix.Diagonal((*q, 1)); objs.append(e)
    if opt.get("only") != "plants":
        export(objs, os.path.join(out, "bando.glb"))
    import json
    q = plants(); g = panes(); print("PLANTS", len(q), "PANES", g)
    json.dump({"plants": q, "panes": g}, open(os.path.join(root, "data/maps/detail/bando.json"), "w"), separators=(",", ":"))


def look(folder):
    s, bg, sun = light(SUN, 48, 0); bg.inputs[1].default_value = .8; sun.energy = 4.5
    s.cycles.use_denoising = True; s.render.resolution_x, s.render.resolution_y = 1280, 720; s.view_settings.view_transform = "AgX"
    bpy.ops.mesh.primitive_plane_add(size=600, location=(0, 0, -.02)); g = bpy.data.materials.new("g"); g.use_nodes = True; next(n for n in g.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[0].default_value = (.16, .17, .09, 1); bpy.context.object.data.materials.append(g)
    for i, (e, t, f) in enumerate((((-62, -96, 46), (2, 6, 4), 26), ((6, -44, 3.5), (6, 20, 8), 20), ((-28, 33, 5.6), (0, 32.5, 5), 17), ((-42.5, -30, 3), (-42.5, 0, 4.5), 18), ((33, -30, 3), (33, 0, 3.5), 20), ((70, 70, 40), (0, 0, 4), 26))):
        c = bpy.data.cameras.new("c"); c.lens = f; o = bpy.data.objects.new("c", c); s.collection.objects.link(o); o.location = e; o.rotation_euler = (Vector(t) - Vector(e)).to_track_quat("-Z", "Y").to_euler(); s.camera = o
        s.render.filepath = os.path.join(folder, "look%d.png" % i); bpy.ops.render.render(write_still=True)


main()
