"""Writes the starting points of the map designer to data/map_templates/.

    python3 tools/map_templates.py

Each is an ordinary design (see scripts/design/map_design.gd). The start is at the
origin and faces -z. tools/map_template_pictures.tscn draws the pictures.
"""
import json, math, os, random

OUT = os.path.join(os.path.dirname(__file__), "..", "data", "map_templates")


class Map:
    def __init__(self, theme, seed, trees, relief=0.5, **more):
        self.d = {"theme": theme, "seed": seed, "trees": trees, "relief": relief, "spawn": {"x": 0, "z": 0, "yaw": 0},
                  "objects": [], "strokes": []}
        self.d.update(more)

    def put(self, kind, x, z, yaw=0, y=0, size=None, scale=1, color=None):
        o = {"type": kind, "x": round(x, 2), "z": round(z, 2), "y": round(y, 2), "yaw": round((yaw + 180) % 360 - 180, 1), "scale": scale}
        if size:
            o["size"] = size
        if color:
            o["color"] = color
        self.d["objects"].append(o)

    def brush(self, kind, x, z, radius, strength=0.0, times=1):
        for _ in range(times):
            self.d["strokes"].append([kind, round(x, 2), round(z, 2), radius, strength])

    def level(self, x, z, radius=60, height=0.0):
        self.brush("flat", x, z, radius, height)

    def line(self, kind, points, radius, closed=False, step=None):
        for x, z in walk(points, step or radius * 0.6, closed):
            self.brush(kind, x, z, radius)

    def gates(self, points, kinds, closed=True):
        """Gates on a line, turned along it."""
        n = len(points)
        for i, (x, z) in enumerate(points):
            a = points[i - 1] if closed or i else points[i]
            b = points[(i + 1) % n] if closed or i < n - 1 else points[i]
            self.put(kinds[i % len(kinds)], x, z, heading(b[0] - a[0], b[1] - a[1]))

    def save(self, name):
        with open(os.path.join(OUT, name + ".json"), "w") as f:
            json.dump(self.d, f, separators=(",", ":"))
        print(name, len(self.d["objects"]), "objects", len(self.d["strokes"]), "strokes")


def heading(dx, dz):
    return math.degrees(math.atan2(-dx, -dz))


def curve(points, closed):
    """Catmull-Rom through the points."""
    n = len(points)
    out = []
    for i in range(n if closed else n - 1):
        p = [points[(i + k) % n] if closed else points[min(max(i + k, 0), n - 1)] for k in (-1, 0, 1, 2)]
        for s in range(24):
            t = s / 24
            out.append(tuple(0.5 * (2 * p[1][a] + (p[2][a] - p[0][a]) * t + (2 * p[0][a] - 5 * p[1][a] + 4 * p[2][a] - p[3][a]) * t * t
                             + (3 * p[1][a] - p[0][a] - 3 * p[2][a] + p[3][a]) * t ** 3) for a in (0, 1)))
    if not closed:
        out.append(points[-1])
    return out


def walk(points, step, closed):
    line = curve(points, closed) if len(points) > 2 else [points[0], points[1]]
    if closed:
        line.append(line[0])
    yield line[0]
    rest = step
    for a, b in zip(line, line[1:]):
        length = math.dist(a, b)
        at = rest
        while at <= length and length > 0:
            yield a[0] + (b[0] - a[0]) * at / length, a[1] + (b[1] - a[1]) * at / length
            at += step
        rest = at - length


def race():
    m = Map("meadow", 21, 380)
    for x, z in [(0, -20), (50, -40), (50, 20), (10, 30)]:
        m.level(x, z)
    middle = (44, -10)
    loop = [(0, -16), (14, -56), (54, -78), (90, -48), (66, -8), (84, 34), (44, 60), (4, 38)]
    m.line("paved", loop, 5.0, True)
    m.gates(loop, ["gate_start", "gate_square", "gate_arch", "gate_square", "gate_tower", "gate_square", "gate_arch", "gate_square"])
    line = list(walk(loop, 9.0, True))
    for i, (x, z) in enumerate(line):
        # Barriers on the outside, away from the start.
        cx, cz = middle[0] - x, middle[1] - z
        far = math.hypot(cx, cz)
        nx, nz = line[(i + 1) % len(line)]
        if math.hypot(x, z) > 24:
            m.put("barrier", x - cx / far * 8, z - cz / far * 8, heading(nx - x, nz - z) + 90, color=["car_red", "car_white"][i % 2])
    for z in (-8, -23, -38):
        m.put("grandstand", -22, z, -90)
    for x, z, yaw in [(-24, 14, 130), (30, -100, 0), (112, 0, -90), (60, 84, 180)]:
        m.put("flood_tower", x, z, yaw)
    for x, z in [(-9, -10), (9, -10), (6, -36), (26, -52), (74, 14)]:
        m.put("flag", x, z)
    m.put("billboard", 34, -30, 30)
    m.put("billboard", 40, 24, 200)
    for i in range(4):
        m.put(["car", "suv", "van", "car"][i], -34 + i * 4, 30, 180, color=["car_white", "car_blue", "car_silver", "car_yellow"][i])
    m.line("path", [(-28, 40), (-26, 20), (-8, 8), (0, 2)], 2.4)
    m.save("race")


def lake():
    m = Map("autumn", 8, 420, 0.7, water=True, water_level=-1.2)
    m.level(0, 0, 30)
    for x, z, r in [(-6, -70, 46), (26, -84, 36), (-36, -86, 34), (6, -110, 34)]:
        m.brush("lower", x, z, r, 1.0, 5)
    m.brush("raise", 2, -84, 15, 1.0, 9)
    m.level(2, -84, 9, 1.6)
    m.put("lighthouse", 2, -84, 0)
    # A wooden pier with a boat house.
    for i in range(6):
        m.put("platform", -14, -24 - i * 5, 0, 1.1, [3, 0.25, 5], color="wood_light")
    m.put("boat", -19, -47, 10, color="car_blue")
    m.put("boat", 34, -66, 70, color="car_white")
    m.put("boat", -44, -86, -50)
    for x, z in [(-26, -62), (18, -58), (30, -102), (-22, -104)]:
        m.put("buoy", x, z)
    for i, (x, z, yaw) in enumerate([(0, -34, 0), (-28, -72, 40), (-20, -98, -50), (24, -100, -90), (26, -66, 170)]):
        m.put("ring", x, z, yaw, 2.6 + (i % 3), [7, 7, 0.7], color="paint_red" if i % 2 else "paint_white")
    m.level(34, 8, 24)
    m.put("farmhouse", 34, 8, -60)
    m.put("tractor", 26, 22, 30, color="paint_green")
    for x, z in [(-8, 10), (-11, 6), (8, -9), (12, -12)]:
        m.put("bench", x, z, 180)
    for x, z, kind in [(-20, 8, "birch"), (-26, 0, "birch"), (-24, -10, "linden"), (18, -4, "oak"), (22, -14, "birch")]:
        m.put(kind, x, z)
    m.line("path", [(24, 14), (12, 10), (0, 4), (-10, -8), (-14, -20)], 1.9)
    m.save("lake")


def city():
    m = Map("meadow", 40, 260, 0.4)
    for x, z in [(0, -20), (0, -80), (-55, -45), (55, -45), (-55, -95), (55, -95), (-45, 15), (45, 15)]:
        m.level(x, z)
    for x in (-34, 34):
        m.line("paved", [(x, 40), (x, -132)], 5.0)
    for z in (-26, -74, -122):
        m.line("paved", [(-84, z), (84, z)], 5.0)
    m.line("paved", [(0, 14), (0, -26)], 4.0)
    rng = random.Random(4)
    fronts = ["front_brick", "front_glass_blue", "front_cream", "front_white"]
    heights = {}
    n = 0
    for cx in (-62, -12, 12, 62):
        for cz in (-50, -98):
            w, d = (18, 26) if abs(cx) == 12 else (30, 28)
            h = rng.choice([14, 18, 24, 32, 40])
            m.put("box", cx + (3 if cx == 12 else -3 if cx == -12 else 0), cz, 0, 0, [w, h, d], color=fronts[n % 4])
            heights[(cx, cz)] = h
            n += 1
    for cx, h in ((-62, 12), (62, 20)):
        m.put("box", cx, 0, 0, 0, [30, h, 26], color=fronts[n % 4])
        n += 1
    m.put("helicopter", 62, -50, 40, heights[(62, -50)] + 0.02, color="car_yellow")
    m.put("chiller", -62, -98, 0, heights[(-62, -98)])
    m.put("tower_crane", 0, -146, 200)
    for x, z, yaw in [(-41, -19, 180), (41, -33, 0), (-41, -67, 180), (41, -81, 0)]:
        m.put("traffic_light", x, z, yaw)
    for x, z, yaw in [(-41.5, 14, -90), (41.5, 14, 90), (-41.5, -50, -90), (41.5, -50, 90), (-41.5, -98, -90), (41.5, -98, 90), (-7, -32, 180), (8, -68, 0)]:
        m.put("street_lamp", x, z, yaw)
    cars = ["car", "suv", "van", "car", "bus", "car", "truck", "suv", "car"]
    spots = [(-36.4, 4, 180), (-31.6, -44, 0), (36.4, -56, 0), (31.6, -96, 180), (-50, -28.4, 90), (52, -23.6, -90), (10, -76.4, 90), (-20, -71.6, -90), (70, -119.6, -90)]
    paint = ["car_red", "car_white", "car_blue", "car_yellow", "car_red", "car_black", "car_blue", "car_silver", "car_white"]
    for k, (x, z, yaw) in zip(range(9), spots):
        m.put(cars[k], x, z, yaw, color=paint[k])
    m.put("bus_stop", -46, 10, 90)
    route = [(0, -18), (0, -50), (0, -98), (34, -112), (34, -50), (34, -8)]
    for i, (x, z) in enumerate(route):
        a, b = route[i - 1] if i else (0, 0), route[min(i + 1, len(route) - 1)]
        if i == 0:
            m.put("gate_start", x, z, 0)
        else:
            m.put("ring", x, z, heading(b[0] - a[0], b[1] - a[1]), 3 + i * 2, [6, 6, 0.6], color="neon_red" if i % 2 else "neon_white")
    m.save("city")


def desert():
    m = Map("desert", 31, 40, 0.8)
    for x, z in [(0, -10), (0, -70), (46, -40), (-40, -40)]:
        m.level(x, z)
    m.line("paved", [(52, 40), (52, -130)], 9.0)
    for i in range(8):
        m.put("platform", 52, 30 - i * 20, 0, 0.01, [0.6, 0.2, 8], color="paint_white")
    m.put("plane", 52, 22, 0, color="car_yellow")
    m.put("plane", 74, -10, 70, color="car_white")
    m.put("helicopter", 76, -44, -30)
    m.put("control_tower", 84, -76, 90)
    colors = ["car_red", "car_blue", "car_yellow", "paint_green", "car_white"]
    for i, (x, z, yaw, y) in enumerate([(-24, -26, 0, 0), (-21.2, -26, 0, 0), (-22.6, -26, 0, 2.6), (-34, -44, 90, 0), (-34, -41.2, 90, 0), (-34, -44, 90, 2.6),
                                        (-20, -58, 40, 0), (-46, -30, 15, 0)]):
        m.put("container" if i % 3 else "container_open", x, z, yaw, y, color=colors[i % 5])
    m.put("water_tower", -54, -52, 20)
    m.put("headframe", -60, -84, 60)
    m.put("generator", -30, -60, 100)
    m.put("truck", -12, -40, 160, color="car_white")
    m.put("suv", 8, -26, 60, color="car_silver")
    m.put("rock_arch", 0, -96, 10, color="sandstone")
    m.put("rock_arch", -88, -20, 80, color="sandstone")
    for x, z, s in [(24, -120, 1.1), (-34, -124, 0.9), (-96, -66, 1.2)]:
        m.put("rock_spire", x, z, x * 3, scale=s, color="sandstone")
    rng = random.Random(9)
    for i in range(26):
        a, r = rng.uniform(0, 6.28), rng.uniform(30, 120)
        x, z = math.cos(a) * r, math.sin(a) * r - 30
        if 38 < x < 90 or math.hypot(x, z) < 20 or (-64 < x < 10 and -92 < z < -18):
            continue
        m.put(rng.choice(["cactus_a", "cactus_b", "cactus_a", "boulder_a", "boulder_b"]), x, z, rng.uniform(0, 360), scale=round(rng.uniform(0.7, 1.2), 2))
        if m.d["objects"][-1]["type"].startswith("boulder"):
            m.d["objects"][-1]["color"] = "sandstone"
    for x, z, s in [(-14, 14, 1.0), (-18, 9, 0.8), (12, 12, 1.1)]:
        m.put("palm", x, z, x * 9, scale=s)
    gates = [(0, -18), (-10, -48), (0, -96), (30, -100), (28, -46)]
    m.gates(gates, ["gate_start", "gate_square", "flag", "gate_square", "gate_arch"])
    m.save("desert")


def snow():
    m = Map("snow", 14, 520, 0.8, time="clear")
    for x, z in [(0, -10), (-20, -50), (24, -50)]:
        m.level(x, z)
    for x, z, r, k in [(0, -168, 58, 26), (-70, -140, 50, 18), (72, -146, 52, 20), (-110, -60, 44, 11), (112, -70, 44, 12)]:
        m.brush("raise", x, z, r, 0.9, k)
    m.brush("smooth", 0, -150, 60, 0.8, 2)
    for x, z, yaw in [(-26, -30, 80), (-30, -54, 100), (-14, -74, 150), (22, -34, -80), (30, -58, -100), (14, -78, -150)]:
        m.put("chalet", x, z, yaw)
    m.line("path", [(0, 4), (0, -20), (-2, -44), (0, -66), (4, -90)], 3.4)
    m.line("path", [(-18, -34), (-2, -40), (16, -38)], 2.2)
    for z in (-14, -34, -54):
        m.put("street_lamp", -6, z, -90)
        m.put("street_lamp", 6, z - 8, 90)
    for x, z, yaw in [(-9, -8, 200), (10, -12, 150), (-12, -46, 90), (9, -66, 200)]:
        m.put("snowman", x, z, yaw)
    for x, z in [(-8, 10), (9, 9), (-13, -16), (14, -20), (-16, -62), (18, -68), (-40, -40), (42, -46)]:
        m.put("pine", x, z, x * 7, scale=0.8)
    m.put("suv", 11, 2, 20, color="car_blue")
    m.gates([(0, -18), (-4, -44), (2, -70), (10, -104), (-22, -112), (-52, -80), (-46, -20)],
            ["gate_start", "gate_square", "gate_arch", "gate_square", "gate_tower", "gate_square", "gate_arch"])
    m.save("snow")


def obstacles():
    m = Map("meadow", 3, 300, 0.4)
    for x, z in [(0, -20), (0, -80), (40, -50), (-40, -50)]:
        m.level(x, z)
    m.line("lawn", [(0, 10), (0, -110)], 22.0)
    m.line("lawn", [(-44, -100), (-44, -10)], 14.0)
    m.line("lawn", [(-40, -104), (0, -110)], 12.0)
    m.put("gate_start", 0, -14)
    for i in range(6):   # slalom
        m.put("cylinder", 5 if i % 2 else -5, -28 - i * 7, 0, 0, [1.4, 8, 1.4], color=["paint_red", "paint_white"][i % 2])
    m.put("tunnel", 0, -84, 0, 0, [6, 4.6, 16], color="wood_light")
    for i in range(3):   # rings that climb
        m.put("ring", -10 - i * 10, -108 + i, 90, 1.5 + i * 3.0, [6.4, 6.4, 0.7], color=["neon_red", "neon_white"][i % 2])
    m.put("box", -44, -96, 0, 0, [9, 10, 5], color="brick")
    m.put("arch_block", -44, -78, 0, 0, [10, 8, 2.4], color="limestone")
    m.put("ramp", -44, -62, 180, 0, [8, 4, 10], color="wood_dark")
    for x in (-49, -39):
        m.put("box", x, -46, 0, 0, [2, 12, 2], color="concrete")
    m.put("box", -44, -46, 0, 7, [8, 1.4, 2], color="gate_fabric")
    m.put("box", -44, -46, 0, 0, [8, 2, 2], color="gate_fabric")
    for i in range(4):   # steps
        m.put("platform", -44 + i * 7, -26 + i * 7, 45, 6 - i * 1.6, [5, 0.4, 5], color="metal_sheet")
        m.put("cylinder", -44 + i * 7, -26 + i * 7, 0, 0, [0.6, 6 - i * 1.6, 0.6], color="steel")
    m.put("gate_arch", -26, -4, -110)
    for x, z in [(-9, -14), (9, -14), (9, -84), (-9, -84), (-52, -78), (-36, -78)]:
        m.put("flag", x, z)
    m.put("grandstand", 24, -34, 90)
    m.put("grandstand", 24, -50, 90)
    for x, z in [(4, 8), (-4, 8), (6, 6), (-6, 6)]:
        m.put("cone", x, z)
    m.save("obstacles")


def farm():
    m = Map("meadow", 63, 360, 0.7)
    for x, z in [(0, 0), (-40, -40), (44, -34)]:
        m.level(x, z, 40)
    m.put("barn", -32, -28, 90)
    m.put("farmhouse", -36, 0, 200)
    for x, z, yaw in [(52, -70, 20), (76, -50, 40), (30, -92, 0)]:
        m.put("windmill", x, z, yaw)
    for x, z in [(-90, -110), (-30, -140), (40, -150)]:
        m.put("turbine", x, z, 8)
    m.put("water_tower", -50, -54, 20)
    m.put("tractor", -12, -36, 60, color="paint_green")
    m.put("van", -22, 12, 100, color="car_white")
    m.brush("path", 42, -26, 17)
    for i in range(9):
        for k in range(8):
            m.put("sunflower", 29 + i * 3.2, -36 + k * 2.8, 170 + (i * 7 + k * 13) % 30)
    rng = random.Random(2)
    for i in range(12):
        m.put("hay_round", -14 + rng.uniform(-16, 16), -76 + rng.uniform(-12, 12), rng.uniform(0, 360))
    for i in range(7):
        m.put("hedge", 26, -44 + i * 4.0, 90)
    m.line("path", [(0, 60), (4, 24), (-6, 4), (-16, -14), (-20, -28)], 2.2)
    m.line("path", [(-4, -4), (12, -40), (34, -66), (50, -62)], 1.9)
    m.gates([(0, -16), (12, -46), (40, -76), (10, -104), (-30, -88), (-32, -54), (-14, -22)],
            ["gate_start", "gate_square", "gate_arch", "gate_square", "gate_tower", "gate_square", "gate_arch"])
    for x, z in [(-18, -6), (14, 10), (20, 2), (-44, 14)]:
        m.put("linden", x, z)
    m.save("farm")


if __name__ == "__main__":
    for make in (race, lake, city, desert, snow, obstacles, farm):
        make()
