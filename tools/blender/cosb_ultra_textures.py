"""Surface textures of the detailed school, computed from noise.
   Blender -b --factory-startup --python tools/blender/cosb_ultra_textures.py -- <project folder> [name ...]
Writes <name>_c, _n and _r (see textures.py) to assets/textures/cosb_ultra/. In _r of the
paving, red is 0 in the joints. Colours were matched to photographs of the school by eye;
no photograph is used.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import textures as T
from textures import *  # noqa


def edge(x):
    """Distance to the nearest whole number."""
    return np.abs(x - np.round(x))


def paver():
    """Concrete stones 40 x 20 cm in running bond, 2 m."""
    row = np.floor(V * 10).astype(int); u = U * 5 + .5 * (row % 2); col = np.floor(u).astype(int) % 5
    r = np.random.default_rng(301).random((10, 5, 4))[row, col]
    # Every stone lies a little askew, so the joints are not ruled with a line.
    du = edge(u + (r[..., 0] - .5) * .012) * .4; dv = edge(V * 10 + (r[..., 1] - .5) * .02) * .2
    wob = (fbm(302, .8, 8, 200) - .5) * .003
    d = np.minimum(du, dv) + wob
    joint = 1 - step(.0022, .0042, d); worn = 1 - step(.004, .013, d)
    mid, fine, speck = fbm(303, 1.0, 4, 160), fbm(304, .35, 60), fbm(305, .1, 150)
    c = mix(flat("a09e99"), flat("b0aeaa"), mid) * (.93 + .14 * fine[..., None]) * (.965 + .07 * r[..., 2:3])
    c = c * (1 - .13 * step(.60, .78, speck))[..., None] + .05 * step(.68, .84, fbm(306, .1, 150))[..., None]
    c = mix(c, c * .80, worn * .5)
    dirt = mix(flat("5e5a51"), flat("585b45"), step(.5, .7, fbm(307, 1, 2, 40)))
    c = mix(c, dirt, joint * .88)
    h = (1 - joint) * .004 - worn * (1 - joint) * .0016 + fine * .0005 + mid * .0006 + r[..., 3] * .0012 + (U * 5 % 1 - .5) * 0
    save("paver", c, h, np.clip(.80 + .10 * fine + .1 * joint, 0, 1), size=2.0, ao=np.clip(1 - joint * .95, 0, 1))


def drive():
    """Poured concrete with the smears of the power float, 4 m."""
    big, mid, fine = fbm(311, 1.5, 1, 12), fbm(312, 1.0, 4, 200), fbm(313, .3, 70)
    smear = fbm(314, 1.0, 2, 300, (9, 1.0)); arcs = fbm(315, 1.0, 2, 200, (3, 1))
    c = mix(flat("94948f"), flat("a7a7a3"), .55 * big + .45 * smear) * (.95 + .10 * fine[..., None])
    c = mix(c, flat("b6b6b1"), step(.62, .9, arcs) * .45); c = mix(c, flat("7c7c77"), step(.45, .95, mid) * step(.45, .7, big) * .3)
    d, t, _ = cells(316, 2600); pit = (1 - step(.0010, .0028, d)) * (t % 7 == 0)
    k = cracks(317, 5, .0016, .22) * step(.55, .75, fbm(318, 1.2, 1, 5))
    c = mix(c, flat("55544f"), np.maximum(pit * .5, k * .75))
    save("drive", c, smear * .0012 + fine * .0005 - pit * .002 - k * .004, .84 - .12 * smear, size=4.0, ao=1 - .6 * np.maximum(pit, k))


def granite():
    """Grey cloudy stone slabs with lighter veins, 2 m."""
    # Clouds drawn out along the bed of the stone, a few thin veins.
    bed = fbm(321, 1.1, 1, 200, (1, 5)) * .6 + fbm(322, 1.0, 2, 200, (2, 6)) * .4
    speck, fine = fbm(323, .1, 170), fbm(324, .4, 50); vein = step(.66, .74, bed) * (1 - step(.74, .84, bed))
    c = mix(flat("81878b"), flat("999ea1"), step(.25, .75, bed)) * (.91 + .18 * fine[..., None])
    c = mix(c, flat("b2b6b7"), vein * .30); c = mix(c, flat("565b5f"), step(.62, .80, speck) * .30)
    save("granite", c, fine * .0004 + vein * .0002, .58 + .16 * fine, size=2.0, ao=np.ones((N, N)))


def laminate():
    """Wood print on a smooth facade sheet, grain along U, 2 m."""
    grain = fbm(331, 1.0, 2, 512, (22, 1)); wide = fbm(332, 1.2, 1, 80, (12, 1)); pores = fbm(333, .35, 60, 512, (40, 1))
    c = mix(flat("65402b"), flat("8a5a3b"), .5 * grain + .5 * wide)
    c = mix(c, flat("4a2c1e"), step(.60, .82, pores) * .45); c = mix(c, flat("9a6845"), step(.64, .9, grain) * .35)
    save("laminate", c, -step(.6, .82, pores) * .0002, .46 + .12 * pores, size=2.0, ao=np.ones((N, N)))


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    T.OUT = os.path.join(args[0], "assets/textures/cosb_ultra"); os.makedirs(T.OUT, exist_ok=True)
    for f in (paver, drive, granite, laminate):
        if len(args) < 2 or f.__name__ in args[1:]:
            f()
