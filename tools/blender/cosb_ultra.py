"""The detailed school (map cosb_ultra): front, stair towers, end walls and one bay of the
side walls, with light worked out in Cycles.
   Blender -b --factory-startup --python tools/blender/cosb_ultra.py -- <project folder> [bake=0|<size>] [samples=<n>]
Writes front.glb, bay.glb and the light maps to assets/models/cosb_ultra/. The standard
models of props.py are never touched, and the game takes all collision from them, so walls
must stay where cosb_front() and cosb_bay() have them.

The front is built in place: x east, f metres out of the front wall, z up from its foot.
In the vertex colour, red is shade, green and blue are the panel size in units of 4 m.
UVs count panels, so joints fall where the photographs show them. On window panes the UVs
are metres from the middle of the sill, green is the kind of room and blue a random number.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from ruin import *  # noqa
from kit import bake_ao, export, gpu

FRONT, LIFT = 83.0, .1                   # map z of the front wall, height of its foot
FLOOR, ROOF, ROW = 3.6, 15.6, .9
COLUMNS = [-14.85, -11.85, -7.85, -4.55, -1.25, 2.05, 5.35, 8.65, 11.95, 14.85]
SUN = (.36, -.676, .643)                 # towards the sun of the map: sky.sun in cosb.json
YARD = (0.0, 82.0, 96.0)                 # middle x, middle z and size of the ground's light map
RANGE = 4.0
COLORS = {"dark": (.04, .043, .049), "green": (.012, .10, .085), "brown": (.17, .083, .048), "cream": (.38, .36, .22), "grey": (.20, .22, .25), "alu": (.32, .33, .34), "fin": (.16, .165, .17), "gold": (.55, .34, .03),
    "gold_dark": (.13, .08, .012), "pvc": (.80, .81, .82), "granite": (.27, .285, .30), "steel": (.5, .5, .5), "soffit": (.05, .053, .058), "letters": (.72, .74, .77), "pane": (.10, .11, .12), "door": (.28, .29, .30),
    "black": (.015, .015, .016), "grille": (.30, .30, .30), "white": (.75, .75, .74), "lamp": (.8, .8, .75), "sedum": (.12, .10, .05), "skylight": (.3, .4, .42), "roof": (.35, .34, .32)}


class School(Site):
    """Site whose islands carry a vertex colour."""

    def __init__(self, place):
        super().__init__()
        self.place, self.paint, self.seed = place, (1, 0, 0), random.Random(11)

    def _add(self, *a, **k):
        n = len(self.islands)
        super()._add(*a, **k)
        for o in self.islands[n:]:
            o["paint"] = self.paint

    def build(self, colors):
        # Same order as in Site.build(), one colour per corner.
        groups = {}
        for o in self.islands:
            groups.setdefault(o["c"], []).append(o)
        objs = super().build(colors)
        for (c, items), ob in zip(sorted(groups.items(), key=lambda g: str(g[0])), objs):
            a = ob.data.color_attributes.new("Paint", "FLOAT_COLOR", "CORNER")
            a.data.foreach_set("color", [q for o in items for f in o["f"] for _ in f for q in (*o["paint"], 1)])
            ob.data.color_attributes.active_color = a
        return objs

    # -- parts in facade coordinates ------------------------------------------------
    def P(self, x, f, z):
        return self.place(x, f, z)

    def sheet(self, mat, a, b, z0, z1, cols=1, row=ROW, base=None, density=1.0):
        """Upright cladding from a to b (x, f), seen from its outer side with a on the left."""
        L = math.dist(a, b); w = L / cols; base = z0 if base is None else base
        ku, kv = self.seed.randrange(20), self.seed.randrange(20) + 4
        self.paint = (1, w / 4, row / 4)
        self.grid(mat, [[self.P(*a, z), self.P(*b, z)] for z in (z0, z1)], uv=lambda u, v: (ku + u / w, kv + (z0 - base + v) / row), density=density)
        self.paint = (1, 0, 0)

    def level(self, mat, x0, x1, f0, f1, z, up=True, cell=None, density=.6):
        """Level surface; cell = panel size, otherwise UVs in metres."""
        rows = [[self.P(x0, f, z), self.P(x1, f, z)] for f in ((f1, f0) if up else (f0, f1))]
        if cell:
            self.paint = (1, cell[0] / 4, cell[1] / 4)
            self.grid(mat, rows, uv=lambda u, v: (u / cell[0] + 3, v / cell[1] + 3), density=density)
            self.paint = (1, 0, 0)
        else:
            self.grid(mat, rows, uv=lambda u, v: (x0 + u, f0 + v), density=density)

    def brick(self, mat, x0, x1, f0, f1, z0, z1, faces="xXyYzZ", cols=(1, 1), row=ROW, base=0.0, top=None):
        """Clad box. x/X = west/east, Y = outer face, y = inner face, z/Z = under/top."""
        for n, a, b, c in (("Y", (x0, f1), (x1, f1), cols[0]), ("y", (x1, f0), (x0, f0), cols[0]), ("X", (x1, f1), (x1, f0), cols[1]), ("x", (x0, f0), (x0, f1), cols[1])):
            if n in faces:
                self.sheet(mat, a, b, z0, z1, c, row, base)
        if "Z" in faces: self.level(top or mat, x0, x1, f0, f1, z1)
        if "z" in faces: self.level(mat, x0, x1, f0, f1, z0, False)

    def bar(self, mat, a, b, across, out, w, d, c=.006, ends=False, density=.5):
        """Straight profile from a to b: w wide, d deep, open at the back, edges broken by c."""
        a, b, across, out = Vector(a), Vector(b), Vector(across).normalized(), Vector(out).normalized()
        q = [(-w / 2, 0), (-w / 2, d - c), (-w / 2 + c, d), (w / 2 - c, d), (w / 2, d - c), (w / 2, 0)] if c else [(-w / 2, 0), (-w / 2, d), (w / 2, d), (w / 2, 0)]
        rows = [[p + across * s + out * t for s, t in q] for p in (a, b)]
        m = len(q) // 2
        if (rows[0][m] - rows[0][m - 1]).cross(rows[1][m - 1] - rows[0][m - 1]).dot(out) < 0:
            rows = rows[::-1]
        self.grid(mat, rows, density=density)
        if ends:
            for p, n in ((a, a - b), (b, b - a)):
                ring = [p + across * s + out * t for s, t in q]
                f = tuple(range(len(q)))
                if (ring[2] - ring[1]).cross(ring[-1] - ring[1]).dot(n) < 0: f = f[::-1]
                self._add(mat, ring, [f], [(s + w, t) for s, t in q], [(s + w / 2, t) for s, t in q], (w, d), False, density)

    def block(self, mat, x0, x1, f0, f1, z0, z1, faces="xXyYzZ", density=.5):
        m = Matrix.Translation(self.P((x0 + x1) / 2, (f0 + f1) / 2, (z0 + z1) / 2))
        swap = {"y": "Y", "Y": "y"}                                  # out of the wall is south
        self.box(mat, m, (x1 - x0, f1 - f0, z1 - z0), "".join(swap.get(c, c) for c in faces), density=density)

    def pipe_(self, mat, pts, r, sides=8, caps=False, density=.5):
        self.tube(mat, [self.P(*p) for p in pts], r, sides, caps=caps, density=density)

    def pane(self, x0, x1, f, z0, z1, cx, sill, kind, seed, density=.5):
        """Glass; the shader puts a room and a blind behind it."""
        self.paint = (1, kind, seed)
        self.grid("pane", [[self.P(x0, f, z), self.P(x1, f, z)] for z in (z0, z1)], uv=lambda u, v: (x0 - cx + u, z0 - sill + v), density=density)
        self.paint = (1, 0, 0)

    # -- parts of the facade ------------------------------------------------------------
    def window(self, x, f, z, w, h, kind, behind="green"):
        """White two-part window, set a little behind the cladding at f. z = its middle."""
        X, U, O = self.P(1, 0, 0) - self.P(0, 0, 0), Vector((0, 0, 1)), self.P(0, 1, 0) - self.P(0, 0, 0)
        x0, x1, z0, z1 = x - w / 2, x + w / 2, z - h / 2, z + h / 2; g = f - .115
        # Sides of the opening.
        self.grid(behind, [[self.P(x0, f, q), self.P(x0, g, q)] for q in (z0, z1)], density=.7); self.grid(behind, [[self.P(x1, g, q), self.P(x1, f, q)] for q in (z0, z1)], density=.7)
        self.grid(behind, [[self.P(x0, q, z1), self.P(x1, q, z1)] for q in (f, g)], density=.7)
        o, s, k = .055, .068, .05                                    # frame, sash, depth of the glass behind the sash
        for a, b, ac in (((x0 + o / 2, z0), (x0 + o / 2, z1), X), ((x1 - o / 2, z0), (x1 - o / 2, z1), X), ((x0, z0 + o / 2), (x1, z0 + o / 2), U), ((x0, z1 - o / 2), (x1, z1 - o / 2), U)):
            self.bar("pvc", self.P(a[0], g, a[1]), self.P(b[0], g, b[1]), ac, O, o, .095, .006)
        self.bar("pvc", self.P(x, g, z0), self.P(x, g, z1), X, O, .07, .095, .006)
        seed = self.seed.random()
        for i, (a, b) in enumerate(((x0 + o, x - .012), (x + .012, x1 - o))):
            c, d = z0 + o, z1 - o
            for p, q, ac in (((a + s / 2, c), (a + s / 2, d), X), ((b - s / 2, c), (b - s / 2, d), X), ((a, c + s / 2), (b, c + s / 2), U), ((a, d - s / 2), (b, d - s / 2), U)):
                self.bar("pvc", self.P(p[0], g + .03, p[1]), self.P(q[0], g + .03, q[1]), ac, O, s, .085, .010)
            self.pane(a + s - .004, b - s + .004, g + .03 + .085 - k, c + s - .004, d - s + .004, x, z0, kind, (seed + i * .013) % 1)
        # Folded sill with a drip edge.
        self.bar("alu", self.P(x0 - .04, g + .08, z0 - .012), self.P(x1 + .04, g + .08, z0 - .012), U, O, .035, .14, .005, True)

    def sunshade(self, x, f, z, w):
        """Six yellow blades on two brackets above a window; z = lower edge, 0.56 m high."""
        X, O = self.P(1, 0, 0) - self.P(0, 0, 0), self.P(0, 1, 0) - self.P(0, 0, 0)
        self.sheet("gold_dark", (x - w / 2, f + .004), (x + w / 2, f + .004), z + .02, z + .56, density=.6)
        for i in range(6):
            q = self.P(0, f + .045, z + .055 + i * .092); a, b = q + X * (x - w / 2), q + X * (x + w / 2)
            tilt = (O + Vector((0, 0, -.75))).normalized(); lift = X.cross(tilt)
            self.bar("gold", a, b, lift if lift.z > 0 else -lift, tilt, .062, .030, .004, True, .7)
        for s in (-.27, .27):
            self.block("gold_dark", x + s * w - .02, x + s * w + .02, f, f + .05, z + .02, z + .55, "xXYzZ", .4)

    def fin(self, x, f0, f1, z1, mat="alu", w=.2):
        """Cladding strip standing out of the wall, in pieces of one storey."""
        X, O = self.P(1, 0, 0) - self.P(0, 0, 0), self.P(0, 1, 0) - self.P(0, 0, 0); z = 0.0
        for top in [t for t in (.62, .62 + FLOOR, .62 + 2 * FLOOR, .62 + 3 * FLOOR) if t < z1 - .5] + [z1]:
            self.bar(mat, self.P(x, f0, z + (.004 if z else 0)), self.P(x, f0, top - .004), X, O, w, f1 - f0, .012, top == z1); z = top


# ------------------------------------------------------------------ letters of the name
def r_(x0, y0, x1, y1, r, n=4):
    out = []
    for cx, cy, a in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        out += [(cx + r * math.cos(math.radians(a + 90 * k / n)), cy + r * math.sin(math.radians(a + 90 * k / n))) for k in range(n + 1)]
    return out


def glyph(c, t=.19, b=.155):
    """Heavy narrow letter one unit high: width, [(outline, holes), ...]. t, b = upright and level strokes."""
    W = .54; E = lambda w=W - .08: [(0, 0), (w, 0), (w, b), (t, b), (t, .43), (w - .03, .43), (w - .03, .43 + b), (t, .43 + b), (t, 1 - b), (w, 1 - b), (w, 1), (0, 1)]
    def C():
        o = r_(0, 0, W, 1, .17); i = r_(t, b, W - t, 1 - b, .07); return [(o, [i + []])]
    def cut(gap):                                              # ring with an opening on the right
        n = 5; q = lambda cx, cy, r, a0, a1: [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * k / n)), cy + r * math.sin(math.radians(a0 + (a1 - a0) * k / n))) for k in range(n + 1)]
        R, r = .17, .07; lo, hi = gap
        return [(W, hi), (W, 1 - R)][:0] + [(W, hi)] + q(W - R, 1 - R, R, 0, 90) + q(R, 1 - R, R, 90, 180) + q(R, R, R, 180, 270) + q(W - R, R, R, 270, 360) + [(W, lo), (W - t, lo)] + q(W - t - r, b + r, r, 0, -90) + q(t + r, b + r, r, 270, 180) + q(t + r, 1 - b - r, r, 180, 90) + q(W - t - r, 1 - b - r, r, 90, 0) + [(W - t, hi)]
    dots = lambda w: [(rect(w * .5 - .17, 1.07, w * .5 - .03, 1.22), []), (rect(w * .5 + .03, 1.07, w * .5 + .17, 1.22), [])]
    if c == "O": return W, C()
    if c == "Ö": return W, C() + dots(W)
    if c in "CÇ": return W, [(cut((.36, .64)), [])] + ([([(.19, -.02), (.34, -.02), (.36, -.12), (.27, -.24), (.13, -.24), (.13, -.16), (.23, -.15), (.24, -.10), (.19, -.09)], [])] if c == "Ç" else [])
    if c == "E": return W - .08, [(E(), [])]
    if c == "L": return W - .10, [([(0, 0), (W - .10, 0), (W - .10, b), (t, b), (t, 1), (0, 1)], [])]
    if c == "T": return W - .04, [([((W - .04 - t) / 2, 0), ((W - .04 + t) / 2, 0), ((W - .04 + t) / 2, 1 - b), (W - .04, 1 - b), (W - .04, 1), (0, 1), (0, 1 - b), ((W - .04 - t) / 2, 1 - b)], [])]
    if c in "Iİ": return t, [(rect(0, 0, t, 1), [])] + ([(rect(.02, 1.07, t - .02, 1.22), [])] if c == "İ" else [])
    if c == "Z": return W - .06, [([(0, 0), (W - .06, 0), (W - .06, b), (.21, b), (W - .06, 1 - b), (W - .06, 1), (.02, 1), (.02, 1 - b), (.26, 1 - b), (0, b)], [])]
    if c == "N": return W + .02, [([(0, 0), (t - .01, 0), (t - .01, .56), (W - t + .03, 0), (W + .02, 0), (W + .02, 1), (W + .03 - t, 1), (W + .03 - t, .46), (t - .01, 1), (0, 1)], [])]
    if c == "M": return .72, [([(0, 0), (.165, 0), (.165, .62), (.28, 0), (.44, 0), (.555, .62), (.555, 0), (.72, 0), (.72, 1), (.49, 1), (.36, .40), (.23, 1), (0, 1)], [])]
    if c == "K": return W + .03, [([(0, 0), (t, 0), (t, .30), (.23, .40), (.35, 0), (W + .03, 0), (.37, .60), (W + .02, 1), (.36, 1), (t, .60), (t, 1), (0, 1)], [])]
    if c == "Y": return W + .02, [([(.185, 0), (.375, 0), (.375, .40), (W + .02, 1), (.37, 1), (.28, .62), (.19, 1), (0, 1), (.185, .40)], [])]
    if c == "A": return W + .04, [([(0, 0), (.18, 0), (.205, .18), (.375, .18), (.40, 0), (.58, 0), (.42, 1), (.16, 1)], [[(.225, .32), (.355, .32), (.29, .80)]])]
    if c == "U": return W, [([(0, 1), (0, .17), (.05, .05), (.17, 0), (W - .17, 0), (W - .05, .05), (W, .17), (W, 1), (W - t, 1), (W - t, .20), (W - t - .04, b), (t + .04, b), (t, .20), (t, 1)], [])]
    if c == "D": return W, [([(0, 0), (.36, 0), (.49, .05), (W, .17), (W, .83), (.49, .95), (.36, 1), (0, 1)], [[(t, b), (.31, b), (W - t, .20), (W - t, .80), (.31, 1 - b), (t, 1 - b)]])]
    if c == "B": return W, [([(0, 0), (.37, 0), (.49, .05), (W, .16), (W, .41), (.47, .52), (W - .01, .62), (W - .01, .84), (.49, .95), (.37, 1), (0, 1)], [[(t, .145), (.32, .145), (.35, .19), (.35, .39), (.32, .44), (t, .44)], [(t, .58), (.31, .58), (.34, .63), (.34, .81), (.31, .855), (t, .855)]])]
    if c == "R": return W, [([(0, 0), (t, 0), (t, .41), (.27, .41), (.345, .36), (.35, 0), (W, 0), (.53, .37), (.45, .49), (.53, .60), (W, .83), (.49, .95), (.37, 1), (0, 1)], [[(t, .55), (.31, .55), (.345, .60), (.345, .80), (.31, .855), (t, .855)]])]
    if c == "S": return W, [([(0, .33), (0, .16), (.05, .05), (.17, 0), (.37, 0), (.49, .05), (W, .16), (W, .43), (.47, .55), (.21, .67), (t, .71), (t, .81), (.22, .86), (.32, .86), (.35, .81), (.35, .70), (W, .70), (W, .84), (.49, .95), (.37, 1), (.17, 1), (.05, .95), (0, .84), (0, .61), (.07, .50), (.33, .38), (.35, .33), (.35, .19), (.32, .14), (.22, .14), (t, .19), (t, .33)], [])]
    if c == "v": return .46, [([(.15, 0), (.31, 0), (.46, .74), (.29, .74), (.23, .28), (.17, .74), (0, .74)], [])]
    if c == "e": return .46, [([(.13, 0), (.33, 0), (.43, .05), (.46, .13), (.46, .24), (.29, .24), (.29, .15), (.26, .12), (.20, .12), (.17, .15), (.17, .31), (.46, .31), (.46, .61), (.42, .70), (.33, .74), (.13, .74), (.04, .70), (0, .61), (0, .13), (.04, .05)], [[(.17, .42), (.29, .42), (.29, .59), (.26, .63), (.20, .63), (.17, .59)]])]
    return .26, []


def name(text, height, width, f, z, x):
    """One line on the west side of the name wall; f and z = lower left corner."""
    gap = .05; total = sum(glyph(c)[0] + gap for c in text) - gap; k = width / total / height; at_ = 0.0
    o = S.P(x, f, z)
    m = Matrix(((0, 0, -1, o.x), (-1, 0, 0, o.y), (0, 1, 0, o.z), (0, 0, 0, 1)))
    for c in text:
        w, parts = glyph(c)
        for outline, holes in parts:
            q = lambda ring: [((at_ + u) * k * height, v * height) for u, v in ring]
            S.prism("letters", m @ Matrix.Translation((0, 0, .10)), q(outline), [q(h) for h in holes], .07, density=1.2)
        at_ += w + gap


# ------------------------------------------------------------------ the front
S = School(lambda x, f, z: Vector((x, -(FRONT + f), z + LIFT)))


def walls():
    S.tag = "wall"
    inner = 16.55
    # Dark sheets between the window columns; the wide ones have a joint in the middle.
    edges = [-inner] + [q for c in COLUMNS for q in (c - .86, c + .86)] + [inner]
    for i in range(0, len(edges), 2):
        a, b = edges[i], edges[i + 1]
        S.sheet("dark", (a, 0), (b, 0), .28, ROOF - .85, 2 if b - a > 2.2 else 1, base=.2)
    S.sheet("dark", (-inner, .05), (inner, .05), ROOF - .85, ROOF + .27, 18, .85, density=.8); S.level("dark", -inner, inner, 0, .05, ROOF - .85, False)
    S.level("alu", -inner - .02, inner + .02, -.45, .08, ROOF + .275); S.block("alu", -inner, inner, .05, .075, ROOF + .20, ROOF + .275, "Yz")
    S.sheet("dark", (inner, -.45), (-inner, -.45), ROOF, ROOF + .27, 18)
    S.level("roof", -16.7, 16.7, -21, -.45, ROOF, density=.12)
    S.sheet("dark", (16.7, -21), (-16.7, -21), 0, ROOF, 18, density=.3)
    for i, x in enumerate(COLUMNS):
        hall = i in (4, 5)
        low = 8.75 if i in (3, 4, 5, 6) and hall else .28
        sides = [(x - .86, x - .75), (x + .75, x + .86)]
        for k in range(4):
            z = 1.85 + k * FLOOR
            if k < 2 and hall: continue
            S.sheet("green", (x - .86, .11), (x + .86, .11), .28 if k == 0 else (7.4 if hall and k == 2 else z - .75 - FLOOR + 1.5), z - .75, 1, .82 if k == 0 else .755, base=.35 if k == 0 else z - .75 - 1.51)
            for a, b in sides: S.sheet("green", (a, .11), (b, .11), z - .75, z + .75, row=1.5)
            S.window(x, .11, z, 1.5, 1.5, 0 if k == 0 else .5); S.sunshade(x, .11, z + .77, 1.70)
        S.sheet("green", (x - .86, .11), (x + .86, .11), 1.85 + 3 * FLOOR + .75, ROOF - .85, 1, .755, base=1.85 + 3 * FLOOR + 1.34)
        S.level("dark", x - .86, x + .86, 0, .11, ROOF - .85)
        for e in (-1, 1):
            if i == 0 and e < 0: S.sheet("green", (x - .86, 0), (x - .86, .11), .28, ROOF - .85, row=3.6); continue
            S.fin(x + e * .96, 0, .32, ROOF - .75)
            z0 = 7.4 if hall else 0
    # Stone plinth.
    for a, b in ((-inner, -4.05), (4.375, inner)):
        S.sheet("granite", (a, .13), (b, .13), 0, .29, row=.29); S.level("granite", a, b, 0, .13, .29)
    for s in (-1, 1):
        x0, x1 = sorted((s * 22.05, s * 31.7))
        S.sheet("dark", (x0, -6.5), (x1, -6.5), .28, ROOF - .2, 6, base=.2); S.sheet("granite", (x0, -6.47), (x1, -6.47), 0, .29, row=.29); S.level("granite", x0, x1, -6.5, -6.47, .29)
        S.sheet("dark", (s * 31.7, -6.5 if s > 0 else -21.1), (s * 31.7, -21.1 if s > 0 else -6.5), 0, ROOF, 9, density=.3)
        # Up to the first bay of the side wall, with a light profile on the corner.
        g = -7.66 if s > 0 else -6.86; x = s * 31.81
        S.sheet("grey", (x, -6.5) if s > 0 else (x, g), (x, g) if s > 0 else (x, -6.5), .28, ROOF - .27, 1, 1.8, base=.35); S.sheet("dark", (s * 31.92, -6.5) if s > 0 else (s * 31.92, g), (s * 31.92, g) if s > 0 else (s * 31.92, -6.5), ROOF - .27, ROOF + .07, 1, .34)
        S.sheet("granite", (s * 31.84, -6.5) if s > 0 else (s * 31.84, g), (s * 31.84, g) if s > 0 else (s * 31.84, -6.5), 0, .29, row=.29)
        a, b = sorted((s * 31.66, s * 31.85)); S.block("alu", a, b, -6.62, -6.44, .02, ROOF - .2, "xXYz", .6); a, b = sorted((s * 31.66, s * 31.92)); S.block("dark", a, b, -6.62, -6.45, ROOF - .2, ROOF + .07, "xXYz", .6)
        S.sheet("dark", (s * 31.7 if s > 0 else -16.7, -21.1), (16.7 if s > 0 else -31.7, -21.1), 0, ROOF, 9, density=.3)
        S.level("roof", min(s * 16.7, s * 31.7), max(s * 16.7, s * 31.7), -21.1, -6.5, ROOF, density=.12)
        S.block("alu", x0, x1, -6.95, -6.46, ROOF + .40, ROOF + .435, "xXYyZz")
        S.sheet("dark", (x1, -6.78), (x0, -6.78), ROOF - .3, ROOF, 6, density=.3)


def tower(s):
    S.tag = "tower"; a, b = sorted((s * 16.55, s * 22.05)); m = s * 19.3; top = ROOF + .04
    # Wood-print sheets one row high; the dark strip with the windows runs up to half a metre below the top.
    S.sheet("brown", (a, 2.5), (m - 1.02, 2.5), .28, ROOF - .48, base=.2); S.sheet("brown", (m + 1.02, 2.5), (b, 2.5), .28, ROOF - .48, base=.2)
    S.sheet("brown", (a, 2.5), (b, 2.5), ROOF - .48, top, 2, .52); S.level("brown", m - 1.02, m + 1.02, 2.44, 2.5, ROOF - .48, False)
    S.sheet("brown", (b, 2.5), (b, -6.6), .28, top, 3, base=.2); S.sheet("brown", (a, -6.6), (a, 2.5), .28, top, 3, base=.2); S.sheet("brown", (b, -6.6), (a, -6.6), ROOF - .1, top, 2)
    for p, q in (((a, 2.53), (b, 2.53)), ((b + .03, 2.53), (b + .03, -6.5)), ((a - .03, 0), (a - .03, 2.53))): S.sheet("granite", p, q, 0, .29, row=.29)
    S.level("granite", a - .03, b + .03, 2.5, 2.53, .29)
    for x in (a, b): S.level("granite", min(x, x + (.03 if x == b else -.03)), max(x, x + (.03 if x == b else -.03)), -6.5, 2.53, .29)
    S.level("roof", a, b, -6.6, 2.5, ROOF - .1, density=.12)
    for x0, x1, f0, f1 in ((a - .02, b + .02, 2.26, 2.53), (a - .02, b + .02, -6.62, -6.35), (a - .02, a + .25, -6.35, 2.26), (b - .25, b + .02, -6.35, 2.26)): S.block("alu", x0, x1, f0, f1, top - .02, top + .03, "xXyYzZ")
    f = 2.52; low = .28
    for k in range(3):
        z = 3.75 + k * 3.7
        S.sheet("dark", (m - 1.02, f), (m + 1.02, f), low, z - .75, 1, ROW if k == 0 else 1.10, base=low if k else .2); low = z + .75
        for x0, x1 in ((m - 1.02, m - .9), (m + .9, m + 1.02)): S.sheet("dark", (x0, f), (x1, f), z - .75, z + .75, row=1.5)
        S.window(m, f, z, 1.8, 1.5, .9, "dark"); S.sunshade(m, f, z + .77, 1.96)
    S.sheet("dark", (m - 1.02, f), (m + 1.02, f), low, ROOF - .48, 1, 1.0, base=low + .56)
    for e in (-1, 1): S.fin(m + e * 1.12, 2.5, 2.80, ROOF - .52)
    # Floodlight on the roof edge, side door in the end wall.
    x = s * 21.2; S.block("black", x - .27, x + .27, 1.55, 1.72, ROOF + .36, ROOF + .70); S.block("lamp", x - .23, x + .23, 1.72, 1.724, ROOF + .40, ROOF + .66, "Y"); S.pipe_("black", [(x, 1.6, ROOF), (x, 1.6, ROOF + .4)], .03)
    x = s * 23.6
    S.block("door", x - .65, x + .65, -6.52, -6.40, .45, 2.75, "xXYzZ"); S.pane(x - .50, x + .50, -6.39, 1.35, 2.55, x, .45, .9, .3)
    S.block("steel", x + .42, x + .46, -6.40, -6.30, 1.35, 1.75)
    S.brick("dark", x + s * .1 - 1.3, x + s * .1 + 1.3, -6.5, -5.1, 2.9, 3.2, "xXYzZ", row=.3, base=2.9)
    for i in range(3): S.block("granite", x + s * .1 - 1.2 - i * .25, x + s * .1 + 1.2 + i * .25, -6.5, -5.3 + i * .275, 0 if i == 2 else .15 * (2 - i), .45 - i * .15, "xXYZ", 1)


def entrance():
    S.tag = "hall"; X, U, O = Vector((1, 0, 0)), Vector((0, 0, 1)), Vector((0, -1, 0)); P = S.P
    # Glass front of the hall. The rooms behind are painted by the shader, kind 1.
    xs = [-2.76 + i * 1.265 for i in range(6)]
    for z0, z1 in ((3.10, 3.85), (4.30, 5.62), (5.62, 7.42)):
        for i in range(5): S.pane(xs[i], xs[i + 1], .36, z0, z1, .4, .6, 1.0, .5, 1)
    for x in xs: S.bar("door", P(x, .30, .6), P(x, .30, 7.45), X, O, .06, .15, .006)
    for z in (3.07, 3.85, 4.30, 5.62, 7.40): S.bar("door", P(xs[0], .30, z), P(xs[-1], .30, z), U, O, .06, .14, .006)
    S.sheet("dark", (xs[0], .42), (xs[-1], .42), 3.88, 4.27, 3, .39)
    for i in range(5):
        a, b = xs[i] + .035, xs[i + 1] - .035; f = .36
        for p, q, ac, w in (((a + .05, .62), (a + .05, 3.03), X, .10), ((b - .05, .62), (b - .05, 3.03), X, .10), ((a, .72), (b, .72), U, .20), ((a, 1.62), (b, 1.62), U, .11), ((a, 2.97), (b, 2.97), U, .11)):
            S.bar("door", P(p[0], f, p[1]), P(q[0], f, q[1]), ac, O, w, .10, .008)
        for z0, z1 in ((.82, 1.565), (1.675, 2.915)): S.pane(a + .1, b - .1, f + .03, z0, z1, .4, .6, 1.0, .5, 1)
        if i in (1, 3): S.pipe_("steel", [(b - .05, f + .10, 1.15), (b - .05, f + .17, 1.17), (b - .05, f + .17, 1.85), (b - .05, f + .10, 1.87)], .014, 8)
        if i in (0, 2): S.pipe_("steel", [(b + .09 - .19, f + .10, 1.15), (b - .10, f + .17, 1.17), (b - .10, f + .17, 1.85), (b - .10, f + .10, 1.87)], .014, 8)
    S.sheet("dark", (-4.05, .02), (4.4, .02), .55, 7.45, 5, density=.6)
    # Pillars, and the wall that carries the name and rises through the roof.
    for f in (.8, 8.6): S.brick("brown", -4.05, -2.75, f - .65, f + .65, .6, 7.45, "xXyY", base=.2)
    x0, x1 = 3.425, 4.375
    for x, a, b in ((x0, .0, 9.15), (x1, 9.15, 0.0)):
        S.sheet("brown", (x, a), (x, b), 3.6, 7.45, 4, base=.2)
    for f, q in ((.3, .6), (2.45, .9), (4.65, .6)): S.brick("brown", x0, x1, f - q / 2 if f > .5 else .02, f + q / 2 + (.25 if f > 4 else 0), .6, 3.6, "xXyY" if f < 4 else "y", base=.2)
    S.sheet("brown", (x0, 4.35), (x0, 9.15), .6, 3.6, 2, base=.2); S.sheet("brown", (x1, 9.15), (x1, 4.35), .6, 3.6, 2, base=.2); S.sheet("brown", (x0, 9.15), (x1, 9.15), .6, 7.45, base=.2)
    S.level("brown", x0, x1, .0, 4.35, 3.6, False)
    S.brick("brown", 3.40, 4.40, .8, 8.4, 8.75, 9.9, "xXyYZ", (1, 4), row=.6, base=8.7, top="alu")
    for text, h, w, f, z in (("ÖZEL", .44, 1.05, 2.55, 6.12), ("ÇERKEZKÖY OSB", .92, 5.55, 2.55, 4.86), ("MESLEKİ ve TEKNİK ANADOLU LİSESİ", .54, 5.75, 2.55, 3.92)): name(text, h, w, f, z, x0)


def canopy():
    S.tag = "canopy"; x0, x1, f0, f1, z0, z1 = -5.0, 6.3, 0.05, 10.0, 7.45, 8.75
    S.sheet("dark", (x0, f1), (x1, f1), z0, z1, 6, 1.3); S.sheet("dark", (x1, f1), (x1, f0), z0, z1, 5, 1.3); S.sheet("dark", (x0, f0), (x0, f1), z0, z1, 5, 1.3)
    S.level("soffit", x0, x1, f0, f1, z0, False, (1.4125, 1.25), 1.0)
    for x in (-3.4, .65, 2.6): 
        for f in (2.0, 5.0, 8.0):
            if x > 2 and f > 9: continue
            S.pipe_("alu", [(x, f, z0 + .01), (x, f, z0 - .012)], .13, 16, True, .4); S.tube("lamp", [S.P(x, f, z0), S.P(x, f, z0 - .016)], .095, 14, caps=True, density=.4)
    for a, b, c, d in ((x0 - .015, x1 + .015, f1 - .3, f1 + .015), (x0 - .015, x0 + .3, f0, f1 - .3), (x1 - .3, x1 + .015, f0, f1 - .3)): S.block("alu", a, b, c, d, z1 - .01, z1 + .045)
    S.level("sedum", x0 + .3, x1 - .3, f0, f1 - .3, z1 + .02, density=.3)
    # Pitched skylight.
    w, d, h, X0, F0 = 5.4, 4.2, 1.0, .1, 4.6
    S.block("alu", X0 - w / 2 - .15, X0 + w / 2 + .15, F0 - d / 2 - .15, F0 + d / 2 + .15, 8.76, 9.06, "xXyYZ")
    for s in (-1, 1):
        a, b = S.P(X0 + s * w / 2, F0 + d / 2, 9.07), S.P(X0, F0 + d / 2, 9.07 + h); back = Vector((0, d, 0)); rows = [[a, b], [a + back, b + back]]
        S.grid("skylight", rows if s < 0 else [r[::-1] for r in rows], density=.3)
        out = Vector((s * h, 0, w / 2)).normalized()
        for i in range(6): S.bar("alu", a + back * i / 5, b + back * i / 5, (0, 1, 0), out, .06, .05, 0)
        for i in range(4): p = a.lerp(b, i / 3); S.bar("alu", p, p + back, (b - a), out, .06, .05, 0)
        q = [S.P(X0 - w / 2, F0 + s * d / 2, 9.07), S.P(X0 + w / 2, F0 + s * d / 2, 9.07), S.P(X0, F0 + s * d / 2, 9.07 + h)]
        S._add("dark", q if s > 0 else q[::-1], [(0, 1, 2)], [(0, 0), (w, 0), (w / 2, h)], [(0, 0), (w, 0), (w / 2, h)] if s > 0 else [(w / 2, h), (w, 0), (0, 0)], (w, h), False, .4)


def steps():
    S.tag = "steps"
    S.level("granite", -5.216, 6.216, 0, 9.816, .6, density=1.2); 
    for x0, x1, f1, z0, z1 in ((-5.2, 6.2, 9.8, .45, .6), (-5.55, 6.55, 9.98, .30, .45), (-5.9, 6.9, 10.16, .15, .30), (-6.25, 7.25, 10.34, 0, .15)):
        # Tread edges stand out a little over the risers.
        S.sheet("granite", (x0, f1), (x1, f1), z0, z1 - .03, row=.15); S.sheet("granite", (x0, 0), (x0, f1), z0, z1 - .03, row=.15); S.sheet("granite", (x1, f1), (x1, 0), z0, z1 - .03, row=.15)
        S.block("granite", x0 - .015, x1 + .015, 0, f1 + .015, z1 - .03, z1, "xXYz", 1)
        if z1 < .6:
            for a, b, c, d in ((x0 - .015, x1 + .015, f1 - .30, f1 + .015), (x0 - .015, x0 + .42, 0, f1 - .30), (x1 - .42, x1 + .015, 0, f1 - .30)): S.level("granite", a, b, c, d, z1, density=1)
    # Ramp with stainless rails.
    a, b = (7.25, .60), (14.35, 0.0)
    q = [S.P(a[0], 3.25, a[1]), S.P(b[0], 3.25, b[1] + .012), S.P(b[0], 1.55, b[1] + .012), S.P(a[0], 1.55, a[1])]
    S.grid("granite", [[q[0], q[1]], [q[3], q[2]]], uv=lambda u, v: (u, v), density=1)
    for f, flip in ((3.25, False), (1.55, True)):
        r = [S.P(a[0], f, 0), S.P(b[0], f, 0), S.P(b[0], f, .012), S.P(a[0], f, a[1])]
        S._add("granite", r[::-1] if flip else r, [(0, 1, 2, 3)], [(0, 0), (7.1, 0), (7.1, .01), (0, .6)], ([(0, 0), (7.1, 0), (7.1, .01), (0, .6)][::-1] if flip else [(0, 0), (7.1, 0), (7.1, .01), (0, .6)]), (7.1, .6), False, .6)
    S.tag = "rail"
    slope = lambda x: a[1] + (b[1] - a[1]) * min(max((x - a[0]) / (b[0] - a[0]), 0), 1)
    for f in (1.62, 3.18):
        S.pipe_("steel", [(a[0] - .1, f, slope(a[0]) + .55), (a[0] - .16, f, slope(a[0]) + .72), (a[0] - .1, f, slope(a[0]) + .92), (b[0] + .02, f, .92), (b[0] + .1, f, .80), (b[0] + .1, f, .58), (b[0] + .02, f, .50)], .024, 10)
        for h in (.26, .48, .70): S.pipe_("steel", [(a[0], f, slope(a[0]) + h), (b[0], f, h)], .010, 6)
        for i in range(7):
            x = a[0] + (b[0] - a[0]) * i / 6; S.pipe_("steel", [(x, f, slope(x)), (x, f, slope(x) + .91)], .020, 8); S.pipe_("steel", [(x, f, slope(x) + .002), (x, f, slope(x) + .014)], .045, 10, True)


def extras():
    S.tag = "extra"
    def speaker(x, f, z, out, turn):
        """White column loudspeaker on a short arm, leaning down. out = direction away from the wall (x, f)."""
        S.pipe_("white", [(x, f, z), (x + out[0] * .16, f + out[1] * .16, z)], .018, 8); S.pipe_("white", [(x, f, z), (x + out[0] * .012, f + out[1] * .012, z)], .05, 12, True)
        m = Matrix.Translation(S.P(x + out[0] * .23, f + out[1] * .23, z - .02)) @ Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Rotation(math.radians(-16), 4, "X")
        S.box("white", m, (.155, .13, .40)); S.box("grille", m @ Matrix.Translation((0, -.0665, 0)), (.125, .004, .36), "y", density=.5)
    def camera(x, f, z, out, turn):
        """Bullet camera with its hood."""
        S.pipe_("white", [(x, f, z), (x + out[0] * .015, f + out[1] * .015, z)], .06, 14, True); S.pipe_("white", [(x, f, z), (x + out[0] * .14, f + out[1] * .14, z + .02), (x + out[0] * .16, f + out[1] * .16, z + .08)], .016, 8)
        m = Matrix.Translation(S.P(x + out[0] * .17, f + out[1] * .17, z + .12)) @ Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Rotation(math.radians(14), 4, "X")
        S.box("white", m @ Matrix.Translation((0, -.05, 0)), (.085, .26, .085)); S.box("white", m @ Matrix.Translation((0, -.07, .048)), (.105, .32, .012)); S.box("black", m @ Matrix.Translation((0, -.181, 0)), (.07, .004, .07), "y")
    # turn: 0 looks south, 90 east, -90 west
    speaker(-3.05, 9.25, 4.75, (0, 1), 10); speaker(3.9, 9.15, 4.75, (0, 1), 12); speaker(10.3, .02, 4.4, (0, 1), -8); speaker(-9.9, .02, 4.4, (0, 1), 8); speaker(22.05, 1.75, 4.55, (1, 0), 78); speaker(-22.05, 1.75, 4.55, (-1, 0), -78)
    camera(22.05, 1.15, 4.75, (1, 0), 62); camera(3.55, 9.15, 5.2, (0, 1), -30)
    for x, f, z in ((-3.75, 9.26, 4.9), (-3.4, 1.46, 3.75), (3.9, 9.16, 5.3)): S.block("white", x - .09, x + .09, f, f + .09, z, z + .09, "xXYzZ")


# ------------------------------------------------------------------ one bay of the side walls
def bay():
    """Cream window column between two fins, 4.75 m wide, as cosb_bay() in props.py."""
    B = School(lambda x, f, z: Vector((x, -f, z)))
    for a, b in ((-2.375, -.775), (.775, 2.375)): B.sheet("grey", (a, .06), (b, .06), .35, ROOF - .27, 1, 1.8, base=.35)
    B.sheet("grey", (-2.375, .06), (2.375, .06), 0, .34, 2, .34)
    for k in range(4):
        z = 1.85 + k * FLOOR; w, h = 1.35, 1.45; low = .35 if k == 0 else z - FLOOR + h / 2
        B.sheet("cream", (-.775, .06), (.775, .06), low, z - h / 2, 1, .75 if k == 0 else 1.075)
        for a, b in ((-.775, -w / 2), (w / 2, .775)): B.sheet("cream", (a, .06), (b, .06), z - h / 2, z + h / 2, row=h)
        B.window(0, .06, z, w, h, 0 if k == 0 else .5, "cream"); B.sunshade(0, .06, z + h / 2 + .02, 1.5)
    z = 1.85 + 3 * FLOOR + 1.45 / 2; B.sheet("cream", (-.775, .06), (.775, .06), z, ROOF - 1.2, 1, .9); B.sheet("grey", (-.775, .06), (.775, .06), ROOF - 1.2, ROOF - .27, 1, 1.2)
    for e in (-1, 1): B.fin(e * .87, .06, .18, ROOF - 1.2, "fin", .17)
    B.sheet("dark", (-2.375, .17), (2.375, .17), ROOF - .27, ROOF + .07, 3, .34); B.level("dark", -2.375, 2.375, .06, .17, ROOF - .27, False); B.level("alu", -2.375, 2.375, 0, .19, ROOF + .075)
    B.pipe_("fin", [(2.1, .115, .05), (2.1, .115, ROOF - .42)], .045, 10); B.block("fin", 2.03, 2.17, .06, .168, ROOF - .44, ROOF - .275)
    for z in (1.2, 4.8, 8.4, 12.0): B.pipe_("fin", [(2.1, .115, z), (2.1, .115, z + .05)], .054, 10, True)
    B.pack(1024, 4); objs = B.build(COLORS)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]; bpy.ops.object.join(); o = bpy.context.view_layer.objects.active; o.name = o.data.name = "bay"
    n = len(o.data.loops); paint = np.empty(n * 4, np.float32); o.data.color_attributes["Paint"].data.foreach_get("color", paint); paint = paint.reshape(n, 4)
    o.data.uv_layers.remove(o.data.uv_layers["Light"]); bake_ao(o, .8, 64)                    # replaces the colours
    ao = np.empty(n * 4, np.float32); o.data.color_attributes[0].data.foreach_get("color", ao); paint[:, 0] = np.clip(ao.reshape(n, 4)[:, 0], 0, 1)
    o.data.color_attributes.remove(o.data.color_attributes[0]); a = o.data.color_attributes.new("Paint", "FLOAT_COLOR", "CORNER"); a.data.foreach_set("color", paint.ravel()); o.data.color_attributes.active_color = a
    o.data.transform(Matrix.Rotation(math.pi, 4, "Z"))                                         # stands like every prop: facing north
    return o


# ------------------------------------------------------------------ light
def neighbours():
    """What throws light and shade on the front without being part of it."""
    out = []
    def lump(x0, x1, z0, z1, h, c, low=0.0):                # map coordinates
        bpy.ops.mesh.primitive_cube_add(size=1, location=((x0 + x1) / 2, -(z0 + z1) / 2, (h + low) / 2)); o = bpy.context.object; o.scale = (x1 - x0, z1 - z0, h - low); m = bpy.data.materials.new("n"); m.use_nodes = True
        next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[0].default_value = (*c, 1); o.data.materials.append(m); out.append(o)
    for x0, x1, b0, b1, h in ((6.5, 31.75, 22.9, 56.5, 15.7), (5.5, 28.7, 56.5, 77, 11.2), (1.5, 28.1, 77, 131, 12), (-31.9, -10, 23.2, 52.4, 14.8), (-36.4, -9.4, 58, 101, 12)): lump(x0, x1, 85 - b1, 85 - b0, h, (.20, .21, .22))
    lump(31.65, 31.79, 62, 75.3, 15.7, (.22, .23, .22)); lump(-31.79, -31.65, 62, 76.1, 15.7, (.22, .23, .22))
    lump(8.9, 17.5, 90.3, 94.5, .38, (.27, .28, .30)); lump(9.9, 11.3, 91.7, 93.1, 2.4, (.02, .02, .02)); lump(-90, 90, 121, 123, 2.2, (.03, .05, .02)); lump(47.5, 49, 20, 120, 2.2, (.03, .05, .02))
    return out


def ground(size, centre, color, z):
    bpy.ops.mesh.primitive_plane_add(size=size, location=(centre[0], -centre[1], z)); o = bpy.context.object; m = bpy.data.materials.new("g"); m.use_nodes = True
    next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[0].default_value = (*color, 1); o.data.materials.append(m); return o


def bake(o, size, samples, sky, sun, color):
    """Sky with its bounces, and the bounces of the sun, each as a light map."""
    s = bpy.context.scene; out = {}
    s.render.bake.use_clear = True; s.render.bake.margin_type = "EXTEND"; s.render.bake.use_pass_color = False
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o
    o.data.uv_layers.active_index = len(o.data.uv_layers) - 1; o.data.uv_layers[-1].active_render = True
    s.cycles.samples = samples
    for name, a, b, direct in (("sky", 1.0, 0.0, True), ("sun", 0.0, math.pi, False)):
        im = bpy.data.images.new(name, size, size, alpha=False, float_buffer=True); sky.inputs[1].default_value = a; sun.energy = b
        for m in o.data.materials:
            t = m.node_tree.nodes.get("bake") or m.node_tree.nodes.new("ShaderNodeTexImage"); t.name = "bake"; t.image = im; m.node_tree.nodes.active = t
        s.render.bake.use_pass_direct = direct; s.render.bake.use_pass_indirect = True
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"} if direct else {"INDIRECT"}, margin=3)
        q = np.empty(size * size * 4, np.float32); im.pixels.foreach_get(q); out[name] = q.reshape(size, size, 4)[..., :3].copy(); bpy.data.images.remove(im); print("BAKED", name, np.round(out[name].reshape(-1, 3).mean(0), 3), flush=True)
    return out


def store(light, path):
    size = light.shape[0]; a = np.ones((size, size, 4), np.float32); a[..., :3] = np.sqrt(np.clip(light / RANGE, 0, 1))
    im = bpy.data.images.new("out", size, size, alpha=False); im.colorspace_settings.name = "Non-Color"; im.pixels.foreach_set(a.ravel()); im.filepath_raw = path; im.file_format = "WEBP"; im.save(quality=94); print("STORED", os.path.basename(path), os.path.getsize(path) // 1024, "KB")


def main():
    args = sys.argv[sys.argv.index("--") + 1:]; opt = dict(a.split("=") for a in args[1:]); out = os.path.join(args[0], "assets/models/cosb_ultra"); os.makedirs(out, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    o = bay(); export([o], os.path.join(out, "bay.glb"))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for f in (walls, lambda: tower(-1), lambda: tower(1), entrance, canopy, steps, extras): f()
    size = int(opt.get("bake", 4096)) or 4096; S.pack(size, 60); objs = S.build(COLORS)
    print("TRIANGLES", sum(len(p.vertices) - 2 for o in objs for p in o.data.polygons), "OBJECTS", len(objs), "SURFACES", sum(len(o.data.materials) for o in objs))
    export(objs, os.path.join(out, "front.glb"))
    if opt.get("bake") == "0": return
    s = gpu(); samples = int(opt.get("samples", 512)); s.cycles.max_bounces = 6; s.cycles.diffuse_bounces = 5; s.cycles.use_denoising = False
    w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True; nt = w.node_tree; bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
    tc = nt.nodes.new("ShaderNodeTexCoord"); sep = nt.nodes.new("ShaderNodeSeparateXYZ"); ramp = nt.nodes.new("ShaderNodeValToRGB"); nt.links.new(tc.outputs["Generated"], sep.inputs[0]); nt.links.new(sep.outputs[2], ramp.inputs[0]); nt.links.new(ramp.outputs[0], bg.inputs[0])
    e = ramp.color_ramp.elements; e[0].position = 0; e[0].color = (1, 1, 1, 1); e[1].position = .8; e[1].color = (.82, .82, .82, 1)      # the weather brings the colour
    l = bpy.data.lights.new("sun", "SUN"); l.angle = .02; sun = bpy.data.objects.new("sun", l); s.collection.objects.link(sun); sun.rotation_euler = (-Vector(SUN)).to_track_quat("-Z", "Y").to_euler()
    around = neighbours(); far = ground(700, (0, 60), (.10, .13, .05), -.02); yard = ground(YARD[2], YARD[:2], (.27, .27, .26), .115)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]; bpy.ops.object.join(); one = bpy.context.view_layer.objects.active
    for name, o, q in (("light", one, size), ("yard", yard, 1024)):
        for k, a in bake(o, q, samples, bg, l, None).items(): store(a, os.path.join(out, "%s_%s.webp" % (name, k)))


if __name__ == "__main__":
    main()
