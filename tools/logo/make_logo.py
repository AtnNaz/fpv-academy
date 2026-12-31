#!/usr/bin/env python3
"""Draws the logo: a quadcopter from above, red in front, its body an arrow that points ahead.

  python3 tools/logo/make_logo.py [preview folder]     (needs rsvg-convert; iconutil for the .icns)

Writes the parts the opening animation moves (assets/logo/frame.svg, ring.svg, prop.svg) and the
application icons (icon.png, icon.icns, icon.ico) and splash.png. All parts share a box of 1000 units.
"""
import os, struct, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "../../assets/logo")
RED, WHITE, DARK = "#e52b24", "#f2f0ec", "#15171b"
REACH = 245          # from the middle to a motor, along each axis
RING = 168
MOTORS = [(-1, -1, True), (1, -1, True), (-1, 1, False), (1, 1, False)]

BLADE = "M 0 -26 C 34 -62 40 -104 14 -138 C 4 -146 -10 -142 -13 -130 C -20 -96 -22 -60 0 -26 Z"
PROP = "".join('<path d="%s" transform="rotate(%d)"/>' % (BLADE, a) for a in (0, 120, 240))
ARMS = "".join('<path d="M %g %g L %g %g" />' % (500 + x * 40, 500 + y * 40, 500 + x * REACH, 500 + y * REACH) for x, y, _ in MOTORS)
BODY = "M 500 318 L 606 626 L 500 566 L 394 626 Z"


def frame(edge=DARK):
    return ('<g fill="none" stroke="%s" stroke-width="58" stroke-linecap="round">%s</g>' % (WHITE, ARMS)
            + '<path d="%s" fill="%s" stroke="%s" stroke-width="74" stroke-linejoin="round"/>' % (BODY, edge, edge)
            + '<path d="%s" fill="%s" stroke="%s" stroke-width="26" stroke-linejoin="round"/>' % (BODY, RED, RED))


def mark():
    """The whole sign with resting propellers."""
    s = ""
    for i, (x, y, front) in enumerate(MOTORS):
        colour = RED if front else WHITE
        s += '<g transform="translate(%g %g)"><circle r="%g" fill="none" stroke="%s" stroke-width="34"/></g>' % (500 + x * REACH, 500 + y * REACH, RING, colour)
    s += frame()
    for i, (x, y, front) in enumerate(MOTORS):
        s += '<g transform="translate(%g %g) rotate(%g)"><g fill="%s" stroke="%s" stroke-width="12">%s</g><circle r="30" fill="%s"/></g>' % (
            500 + x * REACH, 500 + y * REACH, 20 + 35 * i, WHITE, DARK, PROP, DARK)
    return s


def svg(box, size, inside):
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="%s" width="%d" height="%d">%s</svg>\n' % (box, size, size, inside)


def icon(margin, radius):
    side = 1024 - 2 * margin
    scale = side / 1000 * .86
    at = 512 - 500 * scale
    return svg("0 0 1024 1024", 1024, (
        '<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2b2f37"/><stop offset="1" stop-color="#0d0f12"/></linearGradient>'
        '<radialGradient id="r" cx=".5" cy=".12" r=".75"><stop offset="0" stop-color="#e52b24" stop-opacity=".34"/><stop offset="1" stop-color="#e52b24" stop-opacity="0"/></radialGradient></defs>'
        '<rect x="{m}" y="{m}" width="{s}" height="{s}" rx="{r}" fill="url(#g)"/><rect x="{m}" y="{m}" width="{s}" height="{s}" rx="{r}" fill="url(#r)"/>'
        '<rect x="{n}" y="{n}" width="{t}" height="{t}" rx="{q}" fill="none" stroke="#fff" stroke-opacity=".09" stroke-width="6"/>'
        '<g transform="translate({a} {a}) scale({c})">{i}</g>').format(m=margin, s=side, r=radius, n=margin + 3, t=side - 6, q=radius - 3, a=at, c=scale, i=mark()))


def png(source, size, path):
    subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), "-o", path, source], check=True)


def main():
    write = lambda name, text: open(os.path.join(OUT, name), "w").write(text)
    write("frame.svg", svg("0 0 1000 1000", 800, frame()))
    write("ring.svg", svg("-190 -190 380 380", 304, '<circle r="%g" fill="none" stroke="#fff" stroke-width="34"/>' % RING))
    write("prop.svg", svg("-190 -190 380 380", 304, '<g fill="#fff" stroke="%s" stroke-width="12">%s</g><circle r="30" fill="%s"/>' % (DARK, PROP, DARK)))
    with tempfile.TemporaryDirectory() as t:
        # Picture of the engine while it starts; the loading screen shows the same at the same place.
        whole = os.path.join(t, "splash.svg")
        open(whole, "w").write('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1920 1080" width="1920" height="1080"><g transform="translate(810 390) scale(.3)">%s</g></svg>' % mark())
        subprocess.run(["rsvg-convert", "-o", os.path.join(OUT, "splash.png"), whole], check=True)
        wide, mac = os.path.join(t, "wide.svg"), os.path.join(t, "mac.svg")
        open(wide, "w").write(icon(20, 210))
        open(mac, "w").write(icon(100, 186))         # the grid Apple gives for icons
        png(wide, 512, os.path.join(OUT, "icon.png"))
        images = []
        for size in (16, 24, 32, 48, 64, 128, 256):
            p = os.path.join(t, "%d.png" % size); png(wide, size, p); images.append((size, open(p, "rb").read()))
        head, at = struct.pack("<HHH", 0, 1, len(images)), 6 + 16 * len(images)
        for size, data in images:
            head += struct.pack("<BBBBHHII", size % 256, size % 256, 0, 0, 1, 32, len(data), at); at += len(data)
        open(os.path.join(OUT, "icon.ico"), "wb").write(head + b"".join(d for _, d in images))
        folder = os.path.join(t, "icon.iconset"); os.mkdir(folder)
        for size in (16, 32, 128, 256, 512):
            png(mac, size, os.path.join(folder, "icon_%dx%d.png" % (size, size)))
            png(mac, size * 2, os.path.join(folder, "icon_%dx%d@2x.png" % (size, size)))
        subprocess.run(["iconutil", "-c", "icns", folder, "-o", os.path.join(OUT, "icon.icns")], check=True)
        if len(sys.argv) > 1:
            for name, source, size in (("mac", mac, 512), ("wide", wide, 512), ("s64", wide, 64), ("s32", wide, 32), ("s16", wide, 16)):
                png(source, size, os.path.join(sys.argv[1], name + ".png"))


main()
