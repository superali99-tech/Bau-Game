"""Kleine Warenmodelle als Vorlage fuer die Symbole (nicht Teil des Spiels).

Aufruf: python goods.py <Zielordner>   -> danach tests/bake_icons.tscn
"""
import math
import os
import sys
import zlib
from concurrent.futures import ProcessPoolExecutor

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import kit  # noqa: E402
from kit import BRONZE, CREAM, DARK, DWOOD, GOLD, GREY, IRON, OCHRE, PURPLE, RED, WHITE, WOOD  # noqa: E402

REG = {}


def g(name):
    def d(f):
        REG[name] = f
        return f
    return d


def tube(m, pts, r, layer="cloth", col=WHITE, seg=9, smooth=True):
    """Schlauch entlang einer Punktliste (r: Zahl oder Liste)."""
    pts = np.array(pts, float)
    n = len(pts)
    rr = np.full(n, r) if np.isscalar(r) else np.array(r, float)
    t = np.gradient(pts, axis=0)
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
    ref = np.array([0, 1.0, 0]) if abs(t[0][1]) < .9 else np.array([1.0, 0, 0])
    P, N, U, I = [], [], [], []
    L = 0.0
    for i in range(n):
        a = np.cross(ref, t[i]); a /= max(np.linalg.norm(a), 1e-9)
        b = np.cross(t[i], a)
        ref = np.cross(a, t[i]) * -1 if False else b * 0 + np.cross(t[i], a)
        if i:
            L += np.linalg.norm(pts[i] - pts[i - 1])
        for k in range(seg + 1):
            w = 2 * math.pi * k / seg
            q = a * math.cos(w) + b * math.sin(w)
            P.append(pts[i] + q * rr[i]); N.append(q); U.append((k / seg * max(1, rr.max() * 4), L))
        if i:
            o = (i - 1) * (seg + 1)
            for k in range(seg):
                I += [(o + k, o + k + seg + 2, o + k + 1), (o + k, o + k + seg + 1, o + k + seg + 2)]
    tri = np.array(I)
    # Umlaufsinn pruefen
    PA, NA = np.array(P), np.array(N)
    f = np.cross(PA[tri[:, 1]] - PA[tri[:, 0]], PA[tri[:, 2]] - PA[tri[:, 0]])
    if (np.einsum("ij,ij->i", f, NA[tri[:, 0]])).sum() > 0:
        tri = tri[:, ::-1]
    m.add(P, N, U, tri[:, ::-1], layer, col)


def torus(m, x, y, z, R, r, layer="metal", col=GOLD, n=22, seg=9, tilt=0, ry=0):
    with m.at(x, y, z, ry, rx=tilt):
        tube(m, [(R * math.cos(a), 0, R * math.sin(a)) for a in np.linspace(0, 2 * math.pi, n + 1)], r, layer, col, seg)


def ingots(m, col, layer="metal"):
    def one(x, y, z, ry=0):
        with m.at(x, y, z, ry):
            p = [(-.55, 0, .22), (.55, 0, .22), (.46, .26, .14), (-.46, .26, .14)]
            m.quad(*p, layer, col)
            m.quad(*[(-a, b, -c) for a, b, c in p], layer, col)
            m.quad((.55, 0, .22), (.55, 0, -.22), (.46, .26, -.14), (.46, .26, .14), layer, col)
            m.quad((-.55, 0, -.22), (-.55, 0, .22), (-.46, .26, .14), (-.46, .26, -.14), layer, col)
            m.quad((-.46, .26, .14), (.46, .26, .14), (.46, .26, -.14), (-.46, .26, -.14), layer, col)
    for k in range(3):
        one(0, 0, (k - 1) * .5)
    for k in range(2):
        one(0, .27, (k - .5) * .5)
    one(0, .54, 0, 0)


def ore(m, col, bits=None, blayer="metal"):
    for k, (x, y, z, r) in enumerate([(-.45, .3, .1, .55), (.42, .28, .22, .5), (.05, .3, -.45, .52), (0, .72, .0, .46)]):
        m.rock(x, y, z, r, col, "rubble", .85, 7, 5)
        for q in range(5 if bits else 0):
            a, b = m.rng.uniform(0, 6.28), m.rng.uniform(-.1, 1.1)
            d = np.array([math.cos(a) * math.cos(b), math.sin(b) * .85, math.sin(a) * math.cos(b)]) * r * .93
            m.rock(x + d[0], y + d[1], z + d[2], m.rng.uniform(.09, .17), bits, blayer, .9, 6, 4)


def bowl(m, x, z, r, fill, layer="terracotta", col=WHITE, h=.45, heap=.35, flayer="plaster", y=0):
    m.lathe([(r * .45, y), (r * .5, y + .06), (r * .9, y + h * .7), (r, y + h), (r * .93, y + h), (r * .8, y + h * .75)], 18, layer, col, True, x=x, z=z)
    if heap > 0:
        m.lathe([(r * .9, y + h * .86), (r * .6, y + h * .86 + heap * .55), (r * .25, y + h * .86 + heap * .92), (0.001, y + h * .86 + heap)], 18, flayer, fill, True, x=x, z=z)
    else:
        m.disc(x, y + h * .86, z, r * .9, 18, flayer, fill)


def cloth_stack(m, cols, layer="cloth", w=1.5, d=1.05):
    for k, c in enumerate(cols):
        y = k * .27
        q = w - k * .06
        with m.at(m.rng.uniform(-.04, .04), y, m.rng.uniform(-.04, .04), m.rng.uniform(-5, 5)):
            tube(m, [(-q / 2, .13, d / 2 - .1), (q / 2, .13, d / 2 - .1)], .135, layer, c, 10)
            m.box(-q / 2, .0, -d / 2, q / 2, .265, d / 2 - .1, layer, c, faces="NSEWT", seg=9)


def balls(m, pts, r, col, layer="plaster", sy=1.0, seg=9):
    for (x, y, z) in pts:
        c = [min(1, v * m.rng.uniform(.85, 1.12)) for v in col]
        m.sphere(x, y, z, r * m.rng.uniform(.92, 1.08), seg, 6, layer, c, sy=sy)


@g("wood")
def f(m): m.logs(0, 0, 0, 3, 2.1, .30)


@g("planks")
def f(m):
    for k in range(4):
        for z in (-.42, 0, .42):
            m.cbox(m.rng.uniform(-.08, .08), k * .17, z, 2.2, .14, .38, "planks", (1.0, .93, .78), seg=9)
    with m.at(0, .72, .1, 24):
        m.cbox(0, 0, 0, 2.1, .13, .36, "planks", (1.0, .90, .72), seg=9)


@g("stone")
def f(m):
    for (x, y, z, r) in [(-.55, 0, .25, 6), (.5, 0, .3, -9), (0, 0, -.5, 3), (.02, .56, 0, 14)]:
        with m.at(x, y, z, r):
            m.cbox(0, 0, 0, .98, .55, .68, "plaster", (.74, .72, .68), seg=9)


@g("clay")
def f(m):
    m.cbox(0, 0, 0, 2.0, .10, 1.4, "planks", WOOD, seg=9)
    m.rock(0, .32, 0, .78, (.76, .44, .30), "plaster", .75, 12, 7, .10)
    m.rock(.62, .25, .35, .30, (.72, .42, .28), "plaster", .8, 8, 5, .12)
    m.rock(-.66, .22, .34, .26, (.80, .47, .32), "plaster", .8, 8, 5, .12)


@g("charcoal")
def f(m):
    for k in range(13):
        a, r = m.rng.uniform(0, 6.28), m.rng.uniform(0, .75)
        with m.at(math.cos(a) * r, .12 + (.75 - r) * .65, math.sin(a) * r, m.rng.uniform(0, 180), rz=m.rng.uniform(-30, 30)):
            m.cbox(0, 0, 0, .55, .2, .22, "timber", (.16, .15, .15), faces="NSEWTB", seg=9)


@g("bricks")
def f(m):
    for y in range(4):
        for x in range(2 if y < 3 else 1):
            for z in range(3):
                with m.at((x - .5) * .82 if y < 3 else -.4, y * .28, (z - 1) * .42, m.rng.uniform(-2, 2)):
                    m.cbox(0, 0, 0, .78, .25, .38, "terracotta", (.95, .56, .42), seg=9)


@g("sand")
def f(m):
    m.lathe([(1.05, 0), (.85, .16), (.5, .52), (.2, .80), (.001, .88)], 22, "plaster", (.95, .80, .52), True)
    with m.at(.35, .5, .3, 40, rz=-28):
        m.beam((0, 0, 0), (0, 1.2, 0), .07)
        m.cbox(0, -.28, 0, .34, .34, .05, "metal", IRON, seg=9)


@g("concrete")
def f(m):
    m.box(-1.0, 0, -.65, 1.0, .5, .65, "planks", WOOD, faces="NSEW", seg=9)
    m.box(-.92, .1, -.57, .92, .42, .57, "plaster", (.62, .60, .57), faces="T", seg=9)
    m.rock(.15, .40, 0, .52, (.66, .64, .60), "rubble", .5, 10, 6, .12)
    with m.at(-.45, .42, .1, 30, rz=24):
        m.beam((0, .1, 0), (0, .95, 0), .08)
        m.cbox(0, -.1, 0, .3, .25, .04, "metal", GREY, seg=9)


@g("marble")
def f(m):
    m.cbox(-.1, 0, -.15, 1.6, .75, 1.0, "marble", WHITE, seg=9)
    with m.at(.1, .75, -.2, 12):
        m.cbox(0, 0, 0, 1.0, .5, .7, "marble", CREAM, seg=9)
    with m.at(.6, 0, .72, -18):
        m.cbox(0, 0, 0, .6, .36, .4, "marble", WHITE, seg=9)


@g("columns")
def f(m):
    m.column(-.45, 0, 0, 2.2, .24, "corinthian", seg=14)
    m.column(.5, 0, -.1, 1.7, .24, "ionic", seg=14)


@g("tools")
def f(m):
    with m.at(0, .1, 0, 0, rz=38):
        m.beam((0, -1.0, 0), (0, .8, 0), .13, .13, "timber", WOOD)
        m.cbox(0, .72, 0, .82, .34, .32, "metal", (.62, .63, .66), seg=9)
    with m.at(0, .1, .3, 0, rz=-38):
        m.beam((0, -1.0, 0), (0, .15, 0), .15, .15, "timber", (.9, .7, .5))
        m.cbox(0, .15, 0, .16, .95, .06, "metal", (.80, .81, .84), seg=9)
        m.cbox(0, .12, 0, .22, .08, .22, "metal", BRONZE, seg=9)


@g("rope")
def f(m):
    for k in range(4):
        torus(m, 0, .16 + k * .27, 0, .72 - (k % 2) * .05, .155, "thatch", (1.0, .88, .62), 26, 9)
    tube(m, [(.6, .95, .3), (.9, .8, .5), (1.05, .4, .6), (1.0, .12, .7), (.6, .1, .95)], .13, "thatch", (1.0, .88, .62))


@g("iron_ore")
def f(m): ore(m, (.60, .36, .27), (.42, .40, .42))


@g("copper_ore")
def f(m): ore(m, (.42, .46, .42), (.28, .66, .54), "plaster")


@g("tin_ore")
def f(m): ore(m, (.40, .39, .40), (.86, .88, .92))


@g("gold_ore")
def f(m): ore(m, (.56, .51, .46), GOLD)


@g("iron")
def f(m): ingots(m, (.50, .52, .56))


@g("bronze")
def f(m): ingots(m, (.86, .54, .26))


@g("gold")
def f(m): ingots(m, (1.0, .80, .28))


@g("salt")
def f(m):
    m.cbox(0, 0, 0, 1.9, .12, 1.5, "planks", WOOD, seg=9)
    m.lathe([(.82, .1), (.6, .42), (.3, .82), (.001, 1.02)], 14, "plaster", (1.0, 1.0, 1.0), False)
    m.rock(.62, .22, .42, .16, WHITE, "plaster", .9, 6, 4)
    m.rock(-.6, .22, .45, .13, WHITE, "plaster", .9, 6, 4)


@g("resin")
def f(m):
    m.jar(-.2, -.1, 0, .62, 1.1, WHITE, (.95, .55, .12), 16)
    for (x, z, r) in [(.62, .4, .27), (.35, .72, .20), (.85, .05, .17)]:
        m.sphere(x, r * .8, z, r, 12, 8, "glass" if False else "metal", (1.0, .55, .10))


@g("wool")
def f(m):
    m.lathe([(.62, 0), (.86, .55)], 16, "thatch", (.86, .70, .46), True)
    balls(m, [(math.cos(a) * r, y, math.sin(a) * r) for r, y, n in ((.52, .62, 6), (.25, .88, 3), (0, 1.05, 1)) for a in np.linspace(0, 6.28, n, False)], .36, (1.0, .98, .93), "plaster", .9, 10)


@g("flax")
def f(m):
    for k in range(26):
        a, r = m.rng.uniform(0, 6.28), m.rng.uniform(0, .20)
        x, z = math.cos(a), math.sin(a)
        m.beam((x * r * 1.5, 0, z * r * 1.5), (x * (r * 1.9 + .02), 1.75, z * (r * 1.9 + .02)), .035, .035, "timber", (.62, .72, .36))
        m.sphere(x * (r * 1.9 + .02), 1.8, z * (r * 1.9 + .02), .09, 6, 4, "plaster", (.45, .55, .95))
    torus(m, 0, .8, 0, .30, .07, "thatch", (1.0, .85, .55))


@g("hides")
def f(m):
    for k, c in enumerate([(.62, .42, .28), (.80, .62, .44), (.45, .30, .22)]):
        with m.at(0, .27 if k < 2 else .74, (k - .5) * .56 if k < 2 else 0, 0):
            tube(m, [(-.95, 0, 0), (.95, 0, 0)], .28, "cloth", c, 14)
            for s in (-1, 1):
                with m.at(s * .955, 0, 0, rz=-90 * s):
                    m.disc(0, 0, 0, .28, 14, "planks", (.92, .78, .62))


@g("leather")
def f(m):
    cloth_stack(m, [(.50, .27, .14), (.60, .33, .17), (.44, .23, .12)], "plaster")
    torus(m, .1, .92, .05, .34, .05, "plaster", (.36, .18, .10))
    m.cbox(.44, .86, .05, .16, .14, .2, "metal", GOLD, seg=9)


@g("herbs")
def f(m):
    m.lathe([(.36, 0), (.52, .55), (.58, .6), (.5, .62)], 16, "terracotta", WHITE, True)
    m.disc(0, .56, 0, .5, 14, "dirt", DARK)
    for k in range(6):
        a = k * 1.05
        m.tuft(math.cos(a) * .22, math.sin(a) * .22, "herbs", 1.0, 1.15, .5, 2, (1.0, 1.0, .9))


@g("murex")
def f(m):
    def shell(x, z, ry, s):
        with m.at(x, .34 * s, z, ry, s, rz=78):
            m.lathe([(.02, -.95), (.10, -.55), (.17, -.25), (.42, 0), (.36, .16), (.27, .22), (.28, .34), (.18, .42), (.17, .52), (.07, .62), (.01, .74)], 14, "marble", (.96, .72, .66), True)
            for y, r in ((0.0, .42), (.34, .28), (.52, .17)):
                for k in range(7):
                    a = k / 7 * 6.28
                    m.beam((math.cos(a) * r * .9, y, math.sin(a) * r * .9), (math.cos(a) * r * 1.55, y + .06, math.sin(a) * r * 1.55), .07, .07, "marble", (.98, .86, .80))
    shell(-.1, .2, 20, 1.2)
    shell(.5, -.5, 130, .8)


@g("purple_dye")
def f(m):
    bowl(m, 0, 0, .85, (.42, .06, .36), "metal", BRONZE, .62, 0)
    with m.at(.55, .55, .1, 0, rz=-32):
        m.beam((0, 0, 0), (0, 1.2, 0), .09)
    cloth = (.52, .10, .44)
    tube(m, [(-1.0, .14, .75), (.35, .14, 1.0)], .16, "cloth", cloth, 10)


@g("papyrus")
def f(m):
    for k in range(9):
        a, r = m.rng.uniform(0, 6.28), m.rng.uniform(0, .22)
        x, z = math.cos(a) * r, math.sin(a) * r
        tx, tz, h = x * 2.4, z * 2.4, m.rng.uniform(1.4, 1.9)
        m.beam((x, 0, z), (tx, h, tz), .06, .06, "timber", (.55, .75, .32))
        for q in range(10):
            b = q / 10 * 6.28
            m.beam((tx, h, tz), (tx + math.cos(b) * .34, h + .14, tz + math.sin(b) * .34), .022, .022, "timber", (.62, .85, .35))
    torus(m, 0, .55, 0, .33, .06, "thatch", (1.0, .85, .55))


@g("horses")
def f(m):
    c = (.52, .30, .17)
    tube(m, [(.62, .0, 0), (.42, .5, 0), (.10, 1.0, 0), (-.06, 1.36, 0)], [.50, .40, .29, .24], "plaster", c, 14)
    tube(m, [(.02, 1.38, 0), (-.22, 1.38, 0), (-.56, 1.12, 0), (-.80, .90, 0), (-.90, .82, 0)], [.22, .25, .19, .16, .10], "plaster", c, 14)
    for s in (-1, 1):
        m.lathe([(.075, 0), (.05, .2), (.005, .34)], 8, "plaster", c, True, x=.04, z=s * .13)[0:0] if False else None
        with m.at(.02, 1.52, s * .12, 0, rz=8):
            m.lathe([(.075, 0), (.055, .18), (.005, .32)], 8, "plaster", c, True)
        m.sphere(-.26, 1.42, s * .215, .045, 8, 5, "metal", (.05, .04, .04))
        m.sphere(-.86, .92, s * .09, .035, 6, 4, "plaster", (.12, .06, .04))
    for k in range(9):
        t = k / 8
        m.sphere(.20 + t * .50, 1.52 - t * 1.25, 0, .17, 8, 5, "timber", (.14, .09, .07))
    m.sphere(-.05, 1.64, 0, .13, 8, 5, "timber", (.14, .09, .07))
    torus(m, -.58, 1.10, 0, .205, .028, "plaster", (.65, .12, .08), 18, 7, 0) if False else None


@g("amphorae")
def f(m):
    m.amphora(-.42, .1, 0, 1.55, WHITE, 16)
    m.amphora(.42, .2, 0, 1.45, (.92, .82, .7), 16)
    m.amphora(0, -.45, 0, 1.7, (1.0, .9, .8), 16)


@g("grain")
def f(m):
    for k in range(34):
        a, r = m.rng.uniform(0, 6.28), m.rng.uniform(0, .24)
        x, z = math.cos(a), math.sin(a)
        e = (x * (r * 2.3 + .05), 1.45 + m.rng.uniform(-.1, .1), z * (r * 2.3 + .05))
        m.beam((x * r * 1.6, 0, z * r * 1.6), (x * r, .7, z * r), .035, .035, "timber", (1.0, .80, .38))
        m.beam((x * r, .7, z * r), e, .035, .035, "timber", (1.0, .80, .38))
        with m.at(*e, 0, rx=z * 14, rz=-x * 14):
            m.lathe([(.02, -.05), (.075, .08), (.065, .28), (.01, .42)], 6, "crop", (1.0, .78, .34), True)
    torus(m, 0, .7, 0, .28, .07, "cloth", (.75, .22, .14))


@g("flour")
def f(m):
    m.lathe([(.55, 0), (.78, .3), (.74, .8), (.60, 1.0), (.70, 1.12), (.62, 1.10), (.5, 1.0)], 16, "cloth", (.95, .88, .74), True)
    m.lathe([(.60, .98), (.4, 1.18), (.001, 1.28)], 16, "plaster", (1, 1, 1), True)
    with m.at(.2, 1.2, .1, 0, rz=-40):
        m.beam((0, 0, 0), (0, .7, 0), .08)


@g("bread")
def f(m):
    def loaf(x, y, z, r, c):
        with m.at(x, y, z):
            m.lathe([(r * .82, 0), (r, .16), (r * .94, .34), (r * .66, .48), (.001, .52)], 24, "plaster", c, True)
            for k in range(4):
                with m.at(0, 0, 0, k * 45 + 10):
                    m.cbox(0, .47, 0, r * 1.75, .055, .05, "plaster", (.42, .20, .08), seg=9)
    loaf(-.3, 0, .15, .80, (.82, .50, .22))
    loaf(.55, .0, -.45, .62, (.90, .60, .28))
    loaf(.30, .42, -.10, .62, (.78, .46, .20))


@g("fish")
def f(m):
    def fish(x, y, z, ry, s, c):
        with m.at(x, y, z, ry, s):
            tube(m, [(-.95, 0, 0), (-.8, 0, 0), (-.45, .02, 0), (0, .02, 0), (.45, 0, 0), (.75, 0, 0), (.9, 0, 0)], [.02, .16, .29, .31, .20, .09, .05], "metal", c, 14)
            for q in (1, -1):
                a = [(.80, 0, .02 * q), (1.22, .30, .02 * q), (1.10, 0, .02 * q), (1.22, -.30, .02 * q)]
                for t in ((a[0], a[2], a[1]), (a[0], a[3], a[2])):
                    m.tri(*(t if q > 0 else t[::-1]), "metal", c)
                b = [(-.2, .28, .01 * q), (.35, .20, .01 * q), (.12, .50, .01 * q)]
                m.tri(*(b if q > 0 else b[::-1]), "metal", c)
                m.sphere(-.70, .06, .15 * q, .045, 8, 5, "plaster", (.05, .05, .06))
    m.cbox(0, -.08, .1, 2.3, .10, 1.5, "planks", WOOD, seg=9)
    fish(-.05, .28, .45, 8, .95, (.62, .74, .86))
    fish(.05, .28, -.28, -10, .95, (.70, .80, .88))
    fish(0, .66, .12, 172, .85, (.90, .62, .52))


@g("vegetables")
def f(m):
    m.lathe([(.72, 0), (.98, .5)], 18, "thatch", (.86, .68, .42), True)
    m.disc(0, .42, 0, .9, 16, "dirt", DARK)
    for k in range(3):
        m.sphere(-.38, .68 + k * .001, -.1, .44 - k * .06, 12, 8, "hedge", (.72, 1.0, .55), sy=.85)
    for k in range(4):
        with m.at(.25 + k * .13, .55, .35 - k * .16, 20 + k * 15, rz=58):
            m.lathe([(.01, -.1), (.10, .28), (.13, .62), (.06, .68)], 9, "plaster", (.95, .48, .14), True)
            m.tuft(0, 0, "leafveg", .4, .45, .62, 2)
    m.sphere(.12, .62, -.45, .27, 12, 8, "plaster", (.80, .34, .50), sy=.9)
    m.tuft(.12, -.45, "leafveg", .6, .6, .8, 2)


@g("milk")
def f(m):
    m.lathe([(.36, 0), (.58, .35), (.55, .75), (.30, 1.08), (.28, 1.28), (.40, 1.42), (.33, 1.42), (.24, 1.28)], 18, "terracotta", (1.0, .86, .72), True, x=-.35)
    m.disc(-.35, 1.34, 0, .32, 14, "plaster", WHITE)
    torus(m, .22, .95, 0, .26, .05, "terracotta", (1.0, .86, .72), 16, 8, 90)
    bowl(m, .65, .55, .48, WHITE, "terracotta", (.95, .75, .6), .34, 0)


@g("cheese")
def f(m):
    m.lathe([(.001, .62), (.86, .62), (.92, .54), (.92, .08), (.86, 0)], 26, "plaster", (.98, .80, .36), True, a0=25, a1=335) if False else None
    a0, a1 = math.radians(35), math.radians(325)
    an = np.linspace(a0, a1, 24)
    R, H = .92, .62
    pts = [(R * math.cos(a), R * math.sin(a)) for a in an]
    for (x0, z0), (x1, z1) in zip(pts[:-1], pts[1:]):
        m.quad((x1, 0, z1), (x0, 0, z0), (x0, H, z0), (x1, H, z1), "plaster", (.86, .58, .22))
        m.tri((0, H, 0), (x1, H, z1), (x0, H, z0), "plaster", (.95, .72, .32))
    for a, s in ((a0, 1), (a1, -1)):
        x, z = R * math.cos(a), R * math.sin(a)
        q = [(0, 0, 0), (x, 0, z), (x, H, z), (0, H, 0)]
        m.quad(*(q if s < 0 else [q[1], q[0], q[3], q[2]]), "plaster", (1.0, .90, .56))
        for k in range(5):
            t, y = m.rng.uniform(.2, .85), m.rng.uniform(.12, .5)
            m.sphere(x * t, y, z * t, .06, 7, 5, "plaster", (.86, .66, .30))
    with m.at(1.15, 0, .05, 15):
        q = [(-.45, 0, -.25), (.35, 0, .0), (-.45, 0, .25)]
        t = [(a, .5, c) for a, _, c in q]
        m.tri(t[0], t[2], t[1], "plaster", (.95, .72, .32))
        m.quad(q[0], q[2], t[2], t[0], "plaster", (1, .9, .56))
        m.quad(q[2], q[1], t[1], t[2], "plaster", (1, .9, .56))
        m.quad(q[1], q[0], t[0], t[1], "plaster", (1, .9, .56))


@g("meat")
def f(m):
    with m.at(0, .55, 0, 20, rz=-18):
        tube(m, [(-.95, 0, 0), (-.8, 0, 0), (-.4, .02, 0), (0, 0, 0), (.35, -.03, 0), (.6, -.03, 0)], [.06, .38, .54, .50, .28, .15], "plaster", (.80, .30, .22), 16)
        tube(m, [(.5, -.03, 0), (1.0, -.02, 0)], .085, "plaster", (.98, .94, .86), 10)
        m.sphere(1.05, .06, .05, .13, 9, 6, "plaster", (.98, .94, .86))
        m.sphere(1.05, -.10, -.04, .12, 9, 6, "plaster", (.98, .94, .86))
        for k in range(4):
            torus(m, -.62 + k * .24, 0, 0, .50 - abs(k - 1.2) * .035, .035, "thatch", (1, .88, .66), 18, 7, 0) if False else None


@g("sausage")
def f(m):
    c = (.66, .24, .16)
    for z, y, off in ((.35, .2, 0), (-.1, .2, .12), (.12, .55, .05)):
        for k in range(3):
            x = (k - 1) * .72 + off
            tube(m, [(x - .34, y, z), (x - .27, y, z), (x - .1, y - .03, z), (x + .1, y - .03, z), (x + .27, y, z), (x + .34, y, z)], [.04, .15, .19, .19, .15, .04], "plaster", c, 12)
    m.cbox(0, -.08, .1, 2.5, .1, 1.3, "planks", WOOD, seg=9)


@g("olives")
def f(m):
    bowl(m, 0, 0, .95, (.35, .42, .14), "terracotta", WHITE, .5, .1)
    balls(m, [(math.cos(a) * r, y, math.sin(a) * r) for r, y, n in ((.62, .58, 9), (.34, .72, 6), (.05, .86, 2)) for a in np.linspace(0, 6.28, n, False)], .19, (.42, .52, .16), "plaster", 1.15)
    balls(m, [(.3, .80, .28), (-.35, .74, .30), (.0, .70, .58)], .19, (.20, .13, .20), "plaster", 1.15)


@g("olive_oil")
def f(m):
    m.amphora(-.35, 0, 0, 1.75, (.95, .88, .62), 18)
    bowl(m, .55, .45, .52, (.78, .74, .16), "terracotta", WHITE, .34, 0, "metal")
    balls(m, [(.95, .12, -.2), (.72, .12, -.35), (.35, .12, .98)], .14, (.42, .52, .16), "plaster", 1.15)


@g("grapes")
def f(m):
    k = 0
    for y, r, n in ((1.35, .30, 6), (1.12, .44, 9), (.88, .42, 9), (.64, .34, 7), (.42, .22, 5), (.22, .05, 1)):
        balls(m, [(math.cos(a + y) * r, y, math.sin(a + y) * r) for a in np.linspace(0, 6.28, n, False)], .195, (.40, .14, .42), "metal" if False else "plaster", 1, 10)
    tube(m, [(0, 1.4, 0), (.05, 1.7, 0), (.22, 1.9, 0)], .05, "timber", (.55, .42, .25))
    for a in (20, 200):
        m.card((0, 1.45, 0), 1.2, 1.0, "vine", a, 62, WHITE, .1, nrm=(0, 0, 0))


@g("wine")
def f(m):
    m.amphora(-.42, -.1, 0, 1.75, (.86, .62, .52), 18)
    m.lathe([(.28, 0), (.07, .08), (.06, .42), (.30, .62), (.40, .95), (.36, .95), (.27, .66)], 18, "metal", GOLD, True, x=.55, z=.35)
    m.disc(.55, .86, .35, .36, 16, "plaster", (.42, .04, .10))


@g("figs")
def f(m):
    def fig(x, z, s, rz):
        with m.at(x, .0, z, 0, s, rz=rz):
            m.lathe([(.05, 0), (.36, .12), (.50, .42), (.36, .78), (.12, 1.05), (.07, 1.22), (.001, 1.24)], 16, "plaster", (.40, .22, .40), True)
    fig(-.45, .0, .95, 8)
    fig(.30, -.35, .9, -10)
    with m.at(.45, .32, .55, -20, rx=70):
        m.lathe([(.05, -.25), (.30, -.15), (.42, 0)], 16, "plaster", (.40, .22, .40), True)
        m.disc(0, .0, 0, .42, 16, "plaster", (.98, .86, .66))
        m.disc(0, .012, 0, .31, 16, "plaster", (.80, .22, .24))


@g("honey")
def f(m):
    m.lathe([(.42, 0), (.70, .3), (.70, .72), (.50, .98), (.56, 1.06), (.44, 1.04)], 18, "terracotta", (1.0, .86, .66), True, x=-.25)
    m.disc(-.25, 1.0, 0, .47, 16, "metal", (1.0, .62, .08))
    with m.at(.15, .95, .05, 0, rz=-30):
        m.beam((0, 0, 0), (0, .95, 0), .07)
    for q in range(7):
        a = q / 6 * 6.28
        x, z = (0, 0) if q == 6 else (math.cos(a) * .24, math.sin(a) * .24)
        m.cyl(.72 + x, 0, .55 + z, .135, .30, 6, "plaster", (1.0, .72, .16))


@g("garum")
def f(m):
    m.lathe([(.05, 0), (.20, .12), (.33, .45), (.34, .95), (.22, 1.25), (.11, 1.38), (.10, 1.66), (.18, 1.74)], 16, "terracotta", (.75, .68, .60), True, x=-.35, z=-.1)
    for q in (-1, 1):
        m.beam((-.35 + q * .12, 1.55, -.1), (-.35 + q * .30, 1.42, -.1), .05, .06, "terracotta", (.75, .68, .6))
        m.beam((-.35 + q * .30, 1.42, -.1), (-.35 + q * .30, 1.1, -.1), .05, .06, "terracotta", (.75, .68, .6))
    bowl(m, .55, .35, .55, (.45, .22, .07), "terracotta", WHITE, .36, 0, "metal")
    tube(m, [(.25, .06, .95), (.45, .09, 1.0), (.75, .08, .98), (.95, .05, .95)], [.03, .10, .08, .02], "metal", (.66, .76, .86), 10)


def tunic(m, col, trim):
    p = [(-.42, 0), (.42, 0), (.46, 1.05), (.92, .98), (.96, 1.42), (.30, 1.62), (-.30, 1.62), (-.96, 1.42), (-.92, .98), (-.46, 1.05)]
    with m.at(0, .05, 0, 0, rx=-14):
        for z, o in ((.10, 1), (-.10, -1)):
            m.face2d(p if o > 0 else [(-a, b) for a, b in p], [], (0, 0, z), (o, 0, 0), (0, 1, 0), "cloth", col)
        for (a, b), (c, d) in zip(p, p[1:] + p[:1]):
            m.quad((a, b, -.10), (c, d, -.10), (c, d, .10), (a, b, .10), "cloth", col)
            m.quad((c, d, -.10), (a, b, -.10), (a, b, .10), (c, d, .10), "cloth", col)
        for s in (-1, 1):
            m.quad((s * .26 - .05, .02, .115), (s * .26 + .05, .02, .115), (s * .26 + .05, 1.55, .115), (s * .26 - .05, 1.55, .115), "cloth", trim)
        m.quad((-.2, 1.5, .117), (.2, 1.5, .117), (.16, 1.625, .117), (-.16, 1.625, .117), "cloth", (.25, .18, .14))
        m.cbox(0, .78, .0, .98, .09, .26, "plaster", (.40, .22, .12), seg=9)


@g("tunics")
def f(m): tunic(m, (.86, .60, .34), (.62, .16, .12))


@g("linen")
def f(m):
    cloth_stack(m, [(.98, .96, .90), (.80, .88, .95), (.98, .95, .88), (.93, .87, .74)])


@g("sandals")
def f(m):
    c = (.55, .31, .16)
    for s in (-1, 1):
        with m.at(s * .42, 0, 0, s * -8):
            p = [(-.26, -.8), (.26, -.8), (.24, -.1), (.34, .5), (.18, .95), (-.12, .95), (-.32, .5), (-.24, -.1)]
            m.extrude([(a, b) for a, b in p], 0, .13, "plaster", c)
            for z, h in ((-.55, .52), (-.05, .40), (.42, .34)):
                tube(m, [(-.29, .1, z), (-.22, h * .8, z), (0, h, z), (.22, h * .8, z), (.29, .1, z)], .05, "plaster", (.42, .22, .11), 8)
            tube(m, [(-.24, .1, -.72), (-.27, .75, -.62), (0, .82, -.28), (.27, .75, -.62), (.24, .1, -.72)], .045, "plaster", (.42, .22, .11), 8)


@g("ceramics")
def f(m):
    m.lathe([(.22, 0), (.26, .06), (.14, .14), (.46, .62), (.50, .92), (.30, 1.18), (.20, 1.32), (.34, 1.52), (.28, 1.52), (.16, 1.34)], 20, "terracotta", (.92, .42, .28), True, x=-.3)
    m.lathe([(.505, .66), (.515, .78), (.505, .88)], 20, "plaster", (.12, .08, .07), True, x=-.3)
    for q in (-1, 1):
        torus(m, -.3 + q * .46, 1.12, 0, .17, .04, "terracotta", (.92, .42, .28), 14, 7, 90)
    with m.at(.62, .06, .5, 0, rx=8):
        m.lathe([(.2, 0), (.25, .05), (.55, .16), (.53, .19), (.3, .08), (.001, .06)], 20, "terracotta", (.92, .38, .24), True)


@g("lamps")
def f(m):
    c = (.86, .54, .24)
    with m.at(0, 0, 0, -20):
        m.lathe([(.34, 0), (.40, .05), (.62, .26), (.52, .44), (.24, .50), (.20, .44)], 20, "metal", c, True)
        tube(m, [(.42, .26, 0), (.75, .30, 0), (1.02, .42, 0)], [.24, .17, .14], "metal", c, 12)
        torus(m, -.74, .34, 0, .20, .05, "metal", c, 14, 8, 90)
        for k in range(3):
            with m.at(1.03, .46, 0, k * 60):
                m.lathe([(.02, 0), (.12, .16), (.07, .38), (.001, .62)], 8, "plaster", (1.0, .66, .20), True, kit.F_FIRE)


@g("furniture")
def f(m):
    w = (.86, .56, .34)
    m.cbox(0, .72, 0, 1.6, .10, 1.0, "planks", w, faces="NSEWTB", seg=9)
    for a in (-1, 1):
        for b in (-1, 1):
            m.lathe([(.05, 0), (.09, .1), (.05, .2), (.08, .45), (.05, .6), (.09, .72)], 8, "timber", w, True, x=a * .68, z=b * .38)
    m.jar(-.35, 0, .82, .20, .38, WHITE, None, 14)
    bowl(m, .32, .05, .30, (.8, .3, .15), "metal", BRONZE, .16, .12, "plaster", .82)


@g("glass")
def f(m):
    c = (.40, .86, .80)
    m.lathe([(.30, 0), (.52, .18), (.56, .50), (.36, .82), (.13, 1.0), (.12, 1.42), (.22, 1.52)], 20, "metal", c, True, x=-.38)
    m.lathe([(.32, 0), (.07, .07), (.06, .46), (.34, .72), (.38, 1.10), (.35, 1.10), (.30, .74)], 20, "metal", (.52, .78, .95), True, x=.55, z=.3)


@g("scrolls")
def f(m):
    def sc(x, y, z, ry, col):
        with m.at(x, y, z, ry):
            tube(m, [(-.75, 0, 0), (.75, 0, 0)], .17, "plaster", (.97, .88, .68), 14)
            for s in (-1, 1):
                tube(m, [(s * .74, 0, 0), (s * .95, 0, 0)], .06, "timber", DWOOD, 8)
                m.sphere(s * .98, 0, 0, .10, 9, 6, "metal", GOLD)
                with m.at(s * .752, 0, 0, rz=-90 * s):
                    m.disc(0, 0, 0, .17, 14, "plaster", (.80, .66, .44))
            torus(m, 0, 0, 0, .18, .035, "cloth", col, 16, 7, 0, 0) if False else m.cbox(0, -.19, 0, .14, .38, .38, "cloth", col, faces="NSEWTB", seg=9)
    sc(0, .19, .3, 8, (.75, .12, .10))
    sc(0, .19, -.12, -6, (.16, .28, .60))
    sc(.02, .50, .08, 16, (.75, .12, .10))


@g("perfume")
def f(m):
    m.lathe([(.18, 0), (.40, .25), (.42, .55), (.22, .86), (.10, 1.0), (.10, 1.2), (.26, 1.26), (.26, 1.32), (.05, 1.32)], 20, "metal", (.92, .52, .72), True, x=-.3)
    m.lathe([(.12, 0), (.22, .2), (.22, .6), (.08, .78), (.18, .86)], 16, "marble", (1.0, .92, .8), True, x=.4, z=.2)
    balls(m, [(.75, .10, .55), (.15, .10, .8), (.9, .1, .1)], .11, (.95, .45, .55), "plaster", .7)
    m.tuft(.6, .6, "flowers", .7, .5, 0, 2)


@g("togas")
def f(m):
    cloth_stack(m, [(1, .98, .94), (1, .98, .94), (1, .98, .94)], "cloth", 1.6, 1.15)
    for k in range(3):
        m.cbox(.35, k * .27 + .02, .54, .16, .23, .04, "cloth", (.50, .08, .36), seg=9)
    m.cbox(.35, .80, .0, .16, .03, 1.05, "cloth", (.50, .08, .36), seg=9)
    m.lathe([(.12, 0), (.14, .05), (.02, .09)], 14, "metal", GOLD, True, x=-.3, z=.1) if False else None
    with m.at(-.3, .82, .1):
        m.lathe([(.18, 0), (.16, .06), (.001, .09)], 16, "metal", GOLD, True)


@g("jewelry")
def f(m):
    torus(m, -.1, .30, .1, .62, .085, "metal", (1.0, .80, .28), 30, 10, 22)
    for k in range(5):
        a = math.radians(40 + k * 25)
        x, z = -.1 + math.cos(a) * .62, .1 + math.sin(a) * .62
        m.sphere(x, .22 - math.sin(a) * .16, z + .05, .13, 10, 7, "metal", [(.85, .06, .10), (.10, .35, .85), (.06, .62, .30)][k % 3])
    torus(m, .66, .30, -.5, .24, .06, "metal", (1.0, .80, .28), 20, 9, 78)
    m.sphere(.66, .60, -.5, .13, 8, 6, "metal", (.10, .35, .85))


@g("mosaics")
def f(m):
    with m.at(0, .05, 0, 0, rx=-32):
        m.cbox(0, 0, -.06, 1.9, 1.75, .10, "timber", DWOOD, seg=9)
        m.quad((-.82, .12, .005), (.82, .12, .005), (.82, 1.63, .005), (-.82, 1.63, .005), "mosaic", WHITE, uv=[(0, 1), (1, 1), (1, 0), (0, 0)])
        for a in ((-.95, 0, -.86, 1.75), (.86, 0, .95, 1.75), (-.95, 0, .95, .09), (-.95, 1.66, .95, 1.75)):
            m.box(a[0], a[1], -.02, a[2], a[3], .06, "metal", GOLD, faces="NSEWT", seg=9)


@g("statues")
def f(m): m.statue(0, 0, 0, 1.6, WHITE, "marble", 0, True, "adlocutio")


@g("weapons")
def f(m):
    with m.at(0, .95, 0, 0, rz=-40):
        m.quad((-.09, -.1, 0), (0, -.1, .035), (0, 1.05, .035), (-.09, .95, 0), "metal", (.86, .88, .92))
        m.quad((0, -.1, .035), (.09, -.1, 0), (.09, .95, 0), (0, 1.05, .035), "metal", (.70, .72, .78))
        m.cbox(0, -.18, 0, .36, .10, .16, "metal", GOLD, seg=9)
        m.lathe([(.055, -.52), (.07, -.35), (.05, -.18)], 10, "timber", DWOOD, True)
        m.sphere(0, -.58, 0, .10, 10, 7, "metal", GOLD)
    with m.at(-.05, .85, -.12, 0, rz=42):
        m.beam((0, -1.0, 0), (0, .75, 0), .075, .075, "timber", WOOD)
        m.lathe([(.05, .7), (.11, .92), (.001, 1.32)], 6, "metal", (.80, .82, .86), False)
    with m.at(-.1, .62, .12, 0, rx=-10):
        m.lathe([(.001, .16), (.16, .14), (.20, .06), (.56, .02), (.62, -.02)], 26, "plaster", (.72, .10, .08), True) if False else None


@g("armor")
def f(m):
    m.sphere(0, .78, 0, .56, 20, 10, "metal", (.86, .62, .30), sy=1.05)
    m.lathe([(.60, .62), (.64, .60), (.60, .56)], 20, "metal", GOLD, True)
    for s in (-1, 1):
        m.quad(*((( s * .52, .12, .22), (s * .30, .06, .50), (s * .30, .66, .52), (s * .56, .66, .18)) if s < 0 else ((s * .30, .06, .50), (s * .52, .12, .22), (s * .56, .66, .18), (s * .30, .66, .52))), "metal", (.86, .62, .30))
    m.box(-.10, 1.28, -.55, .10, 1.42, .45, "metal", GOLD, faces="NSEWT", seg=9)
    for k in range(13):
        a = math.radians(20 + k * 11.5)
        c, s = math.cos(a), math.sin(a)
        m.beam((0, .85 + s * .55, c * .55), (0, .85 + s * 1.02, c * .98), .16, .16, "cloth", (.82, .10, .07))
    m.box(-.62, .52, .30, .62, .62, .66, "metal", (.86, .62, .30), faces="NSEWTB", seg=9)


@g("spices")
def f(m):
    bowl(m, -.52, .30, .50, (.90, .50, .06), "metal", BRONZE, .32, .42)
    bowl(m, .52, .34, .50, (.72, .14, .06), "metal", BRONZE, .32, .42)
    bowl(m, .0, -.48, .50, (.48, .30, .14), "metal", BRONZE, .32, .42)


@g("silk")
def f(m):
    for k, (c, y, z) in enumerate([((.16, .36, .82), .26, .30), ((.82, .14, .34), .26, -.28), ((.98, .74, .20), .72, .02)]):
        with m.at(0, y, z, 4 - k * 5):
            tube(m, [(-.92, 0, 0), (.92, 0, 0)], .265, "metal", c, 18)
            for s in (-1, 1):
                tube(m, [(s * .9, 0, 0), (s * 1.08, 0, 0)], .07, "timber", DWOOD, 8)
                with m.at(s * .922, 0, 0, rz=-90 * s):
                    m.disc(0, 0, 0, .262, 16, "cloth", [v * .8 for v in c])


@g("incense")
def f(m):
    m.lathe([(.30, 0), (.10, .10), (.09, .34), (.42, .56), (.46, .74), (.40, .76)], 18, "metal", GOLD, True)
    m.disc(0, .70, 0, .42, 16, "plaster", (.25, .12, .08))
    balls(m, [(.12, .78, .1), (-.14, .78, .02), (.02, .80, -.16), (-.02, .88, .02)], .12, (1.0, .74, .36), "plaster", .85, 7)
    for k, (x, y, r) in enumerate([(.05, 1.12, .13), (-.10, 1.36, .17), (.08, 1.64, .22)]):
        m.sphere(x, y, 0, r, 12, 8, "plaster", (.86, .87, .90))
    balls(m, [(.68, .12, .35), (.55, .1, .62)], .13, (1.0, .74, .36), "plaster", .85, 7)


@g("ivory")
def f(m):
    for s, z in ((1, .18), (-1, -.18)):
        an = np.linspace(-.2, 1.9, 14)
        tube(m, [(s * (1.0 * math.cos(a) - .35), .12 + 1.15 * math.sin(a) * .95 + .1, z) for a in an], [max(.02, .24 * (1 - (k / 13) ** 1.5)) for k in range(14)], "marble", (1.0, .95, .82), 14)


# --------------------------------------------------- Symbole fuer die Kopfleiste
@g("coin")
def f(m):
    for k, (x, z, n) in enumerate([(-.42, .2, 5), (.45, -.1, 3)]):
        for q in range(n):
            m.cyl(x + m.rng.uniform(-.03, .03), q * .17, z + m.rng.uniform(-.03, .03), .52, .15, 26, "metal", (1.0, .80, .30))
    with m.at(.35, .55, .62, 0, rx=62):
        m.cyl(0, 0, 0, .55, .13, 28, "metal", (1.0, .82, .32))
        m.cyl(0, .13, 0, .42, .03, 28, "metal", (.90, .66, .20))
        m.sphere(0, .16, .02, .20, 12, 6, "metal", (1.0, .86, .42), sy=.35)


@g("laurel")
def f(m):
    for s in (-1, 1):
        for k in range(11):
            a = math.radians(-75 + k * 13.5)
            x, y = s * .82 * math.cos(a), .95 + .82 * math.sin(a)
            for q in (-1, 1):
                with m.at(x, y, 0, 0, rz=math.degrees(math.atan2(math.cos(a), -s * math.sin(a))) - 90 + q * 28 * s):
                    m.lathe([(.005, 0), (.10, .14), (.085, .28), (.003, .46)], 7, "metal", (1.0, .80, .30), True)
    m.sphere(0, .14, .05, .14, 12, 8, "metal", (.80, .08, .08))


def one(a):
    name, out = a
    m = kit.M(zlib.crc32(name.encode()) & 0xFFFF)
    REG[name](m)
    m.finish(ao_dist=1.2, rays=48)
    m.glb(os.path.join(out, name + ".glb"), name)
    return name, m.tris()


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    names = sys.argv[2:] or list(REG)
    with ProcessPoolExecutor(4) as ex:
        r = list(ex.map(one, [(n, out) for n in names]))
    print(len(r), "Warenmodelle,", sum(t for _, t in r), "Dreiecke")
