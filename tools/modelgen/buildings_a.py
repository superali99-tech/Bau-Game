"""Wohnhaeuser, Lager/Handel, Hafen, Wasser, Landwirtschaft und Rohstoffe."""
import math

import numpy as np

from kit import *

REG = {}


def b(name, w, d):
    """Registriert ein Modell mit Grundflaeche in Zellen (4 m)."""
    def deco(fn):
        REG[name] = (w, d, fn)
        return fn
    return deco


# ---------------------------------------------------------------- Helfer
def walls(m, x0, z0, x1, z1, h, y=0.0, layer="plaster", col=CREAM, flag=F_TINT, dado=None, dh=1.0, faces="NSEW"):
    m.box(x0, y, z0, x1, y + h, z1, layer, col, flag, faces=faces, base=True)
    if dado is not None:
        m.box(x0 - .035, y, z0 - .035, x1 + .035, y + dh, z1 + .035, "plaster", dado, 0, faces=faces + "T", seg=5)


SIDE = {"S": 0, "E": 90, "N": 180, "W": 270}


def wins(m, side, a, b_, fix, y, n, w=.8, h=1.1, style="shutter", col=BLUE, frame=("ashlar", WHITE), skip=()):
    for k in range(n):
        if k in skip:
            continue
        t = a + (b_ - a) * (k + .5) / n
        x, z = (t, fix) if side in "SN" else (fix, t)
        m.window(x, y, z, SIDE[side], w, h, style, col, frame)


def portico(m, x0, z0, x1, z1, h, n, side="S", r=.2, kind="tuscan", roof=("roof", WHITE), wall_y=None, col=WHITE, floor=True, base=True):
    """Saeulengang vor einer Wand; Dach faellt nach aussen."""
    if floor:
        m.box(x0, 0, z0, x1, .14, z1, "slabs", WHITE, faces="NSEWT", seg=5)
    hi = wall_y or h + .9
    if side in "SN":
        z = z1 - .35 if side == "S" else z0 + .35
        for k in range(n):
            m.column(x0 + .35 + (x1 - x0 - .7) * k / (n - 1), .14, z, h - .14, r, kind, col=col, seg=8, base=base)
        m.box(x0 + .05, h, z - .18, x1 - .05, h + .28, z + .18, "timber", WOOD, faces="NSEWB", seg=6)
    else:
        x = x1 - .35 if side == "E" else x0 + .35
        for k in range(n):
            m.column(x, .14, z0 + .35 + (z1 - z0 - .7) * k / (n - 1), h - .14, r, kind, col=col, seg=8, base=base)
        m.box(x - .18, h, z0 + .05, x + .18, h + .28, z1 - .05, "timber", WOOD, faces="NSEWB", seg=6)
    m.shed_roof(x0, z0, x1, z1, h + .28, hi + .28, side, .3, roof[0], roof[1])


def animal(m, x, z, kind, ry=None, y=0.0):
    ry = m.rng.uniform(0, 360) if ry is None else ry
    P = {  # Laenge, Breite, Hoehe Bauch, Beinlaenge, Koerperfarbe, Kopf, Schicht
        "sheep": (1.05, .50, .52, .34, (.93, .89, .80), (.32, .27, .23), "crop"),
        "goat": (1.0, .36, .46, .42, (.66, .52, .38), (.52, .40, .30), "crop"),
        "pig": (1.15, .46, .46, .26, (.86, .62, .54), (.84, .58, .50), "plaster"),
        "cow": (1.9, .66, .78, .62, (.60, .38, .24), (.50, .31, .20), "plaster"),
        "horse": (1.75, .52, .66, .82, (.46, .29, .18), (.42, .26, .16), "plaster"),
        "donkey": (1.35, .42, .54, .62, (.55, .50, .46), (.48, .43, .40), "plaster"),
    }[kind]
    L, W, H, leg, c1, c2, lay = P
    j = m.rng.uniform(.88, 1.1)
    c1 = [min(1, q * j) for q in c1]
    with m.at(x, y, z, ry):
        with m.at(0, leg + H * .42, 0, sx=W, sy=H, sz=L):
            m.sphere(0, 0, 0, .5, 8, 5, lay, c1)
        for sx in (-1, 1):
            for sz in (-1, 1):
                m.beam((sx * W * .27, leg + H * .2, sz * L * .32), (sx * W * .27, 0, sz * L * .33), W * .20, W * .22, "plaster", c2)
        hx, hy = L * .50, leg + H * (.75 if kind in ("pig", "sheep") else 1.05)
        if kind in ("horse", "cow", "donkey", "goat"):
            m.beam((0, leg + H * .62, L * .36), (0, hy, hx), W * .42, H * .46, "plaster", c1)
        with m.at(0, hy, hx + L * .08, rx=28 if kind != "pig" else 8, sx=W * .44, sy=H * .40, sz=L * .32):
            m.sphere(0, 0, 0, .5, 7, 5, "plaster", c2)
        if kind in ("cow", "goat"):
            for s in (-1, 1):
                m.beam((s * W * .13, hy + H * .14, hx), (s * W * .32, hy + H * .36, hx - .05), .05, .05, "plaster", (.88, .84, .74))
        if kind in ("horse", "donkey"):
            m.beam((0, leg + H * .85, L * .32), (0, hy + H * .20, hx - .05), .07, .20, "timber", (.35, .28, .24))
        m.beam((0, leg + H * .66, -L * .48), (0, leg + H * .05, -L * .56), .06, .06, "plaster", c2)


def yard(m, w, d, layer="dirt", col=WHITE, fence=True, gate=True):
    m.plot(w, d, layer, col, m=.3)
    if fence:
        a, c = w / 2 - .5, d / 2 - .5
        g = 1.4 if gate else 0
        m.fence([(-g, c), (-a, c), (-a, -c), (a, -c), (a, c), (g, c)])


def house(m, x0, z0, x1, z1, h, floors=1, axis="x", rise=1.5, col=CREAM, dado=POMPEI, layer="plaster", flag=F_TINT,
          door="S", shutter=BLUE, wn=3, roof="roof", hip=False, over=.55, wstyle="shutter", rc=WHITE, door_at=None, skipw=()):
    """Standardhaus mit Sockel, Fenstern, Tuer und Dach."""
    walls(m, x0, z0, x1, z1, h, layer=layer, col=col, flag=flag, dado=dado)
    fh = h / floors
    for f in range(floors):
        y = fh * f + fh * .36
        wh = min(1.15, fh * .42)
        for sd in "SNEW":
            if sd in skipw:
                continue
            if sd in "SN":
                n = wn if (x1 - x0) > 5 else 2
                fx = z1 if sd == "S" else z0
                sk = ()
                if f == 0 and door and sd == door:
                    sk = (n // 2,) if n % 2 else ()
                wins(m, sd, x0 + .4, x1 - .4, fx, y, n, .75, wh, wstyle, shutter, skip=sk)
            else:
                n = max(1, int((z1 - z0) / 2.7))
                fx = x1 if sd == "E" else x0
                wins(m, sd, z0 + .4, z1 - .4, fx, y, n, .75, wh, wstyle, shutter)
    if door:
        dx = (x0 + x1) / 2 if door_at is None else door_at
        if door == "S":
            m.door(dx, .02, z1, 0, 1.15, 2.1)
        elif door == "N":
            m.door(dx, .02, z0, 180, 1.15, 2.1)
        elif door == "E":
            m.door(x1, .02, (z0 + z1) / 2, 90, 1.15, 2.1)
        else:
            m.door(x0, .02, (z0 + z1) / 2, 270, 1.15, 2.1)
    if hip:
        m.hip_roof(x0, z0, x1, z1, h, rise, over, roof, rc)
    else:
        m.gable_roof(x0, z0, x1, z1, h, rise, over, axis, roof, rc, (layer, col, flag))


# ============================================================ WOHNHAEUSER
@b("house1_a", 3, 3)
def f(m):
    m.plot(12, 12, "dirt")
    house(m, -4.6, -4.4, 2.6, 1.0, 2.6, 1, "x", 1.9, SAND, None, "rubble", 0, "S", (.55, .42, .30), 3, "thatch", over=.6)
    m.box(2.6, 0, -3.6, 5.2, 1.9, .2, "planks", WOOD, faces="NSE")
    m.shed_roof(2.6, -3.6, 5.2, .2, 1.9, 2.5, "E", .3, "thatch", WHITE)
    m.fence([(-5.3, 5.3), (-5.3, 1.6)], .8)
    m.fence([(-1.0, 5.3), (-5.3, 5.3)], .8)
    m.fence([(1.2, 5.3), (5.3, 5.3), (5.3, .4)], .8)
    for k in range(4):
        m.box(-4.7, .07, 2.1 + k * .8, -1.2, .20, 2.5 + k * .8, "dirt", (.62, .50, .40), seg=5)
        for q in range(5):
            m.card((-4.4 + q * .75, .2, 2.3 + k * .8), .55, .45, "leafveg", 0, -80, WHITE, .02)
    m.jar(3.4, 1.4, 0, .4, .8)
    m.logs(3.6, 3.7, 90, 3, 1.6, .13)
    m.tree(4.2, -4.9, "olive", 3.6)


@b("house1_b", 3, 3)
def f(m):
    m.plot(12, 12, "dirt")
    house(m, -4.8, -4.9, -.2, 2.4, 2.7, 1, "z", 1.6, CREAM, None, "plaster", F_TINT, "S", GREENP, 2, "roof")
    m.box(-.2, 0, -4.9, 4.9, 2.1, -1.2, "rubble", SAND, faces="NSE")
    m.shed_roof(-.2, -4.9, 4.9, -1.2, 2.1, 3.0, "S", .4)
    m.door(2.6, .02, -1.2, 0, 1.4, 1.8, step=False)
    m.wall_line([(-5.3, 5.3), (-1.3, 5.3)], 1.1, .28)
    m.wall_line([(1.2, 5.3), (5.3, 5.3), (5.3, -1.0)], 1.1, .28)
    m.cart(3.4, 1.2, 25, load="hay")
    m.cyl(-3.3, 0, 4.2, .55, .75, 10, "rubble", SAND)
    m.disc(-3.3, .70, 4.2, .42, 10, "water", WHITE, F_WATER)
    m.tuft(4.4, 4.4, "bush", 1.3, 1.1, 0, 3)
    m.tuft(1.9, 4.5, "flowers", 1.0, .7, 0, 2)
    m.tree(4.3, 3.0, "fig", 3.4)


@b("house1_c", 3, 3)
def f(m):
    m.plot(12, 12, "dirt")
    house(m, -2.6, -5.0, 4.8, -.6, 2.6, 1, "x", 1.7, OCHRE, None, "plaster", F_TINT, "S", (.62, .34, .24), 3, "thatch")
    m.box(-4.9, 0, -4.4, -2.6, 2.0, -1.4, "planks", WOOD, faces="NSW")
    m.shed_roof(-4.9, -4.4, -2.6, -1.4, 2.0, 2.4, "W", .3, "thatch")
    m.fence([(-5.2, 5.2), (-5.2, .4), (-1.4, .4), (-1.4, 5.2), (-5.2, 5.2)], .85)
    animal(m, -3.9, 2.4, "goat")
    animal(m, -2.6, 3.9, "goat")
    m.box(-4.9, .05, 4.2, -3.6, .45, 4.7, "timber", DWOOD, seg=9)
    m.table(2.0, 2.0, 12)
    m.basket(1.7, 2.0, .8, .22, .16)
    m.jar(4.6, .4, 0, .36, .75)
    m.jar(4.0, .2, 0, .30, .6)
    m.tree(4.2, 4.2, "olive", 3.8)


@b("house2_a", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", SAND)
    house(m, -5.0, -4.9, 3.0, .8, 5.4, 2, "x", 1.7, CREAM, POMPEI, shutter=BLUE)
    house(m, 3.0, -4.0, 5.1, -.2, 3.0, 1, "x", .8, OCHRE, POMPEI, door=None, skipw=("W", "S"))
    m.awning(-3.2, 2.7, .82, 0, 2.6, 1.6, .5, (RED, CREAM))
    m.table(-3.2, 1.9, 0, 2.2, .7)
    m.basket(-3.8, 1.9, .8, .25, .18)
    m.amphora(-2.6, 1.9, .8, .5)
    m.wall_line([(1.0, 5.2), (5.2, 5.2), (5.2, -.4)], 1.5, .3, "plaster", CREAM)
    m.wall_line([(-1.0, 5.2), (-5.2, 5.2), (-5.2, 2.4)], 1.5, .3, "plaster", CREAM)
    m.crate(3.6, 1.2)
    m.crate(4.3, 2.0, 0, .6)
    m.amphora(3.0, 2.6)
    m.amphora(3.3, 3.1)
    m.tree(-3.9, 4.0, "laurel", 3.4)
    m.tuft(3.9, 4.3, "flowers", 1.3, .8, 0, 3)


@b("house2_b", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", SAND)
    house(m, -4.9, -4.9, -.4, 3.4, 5.2, 2, "z", 1.5, OCHRE, POMPEI, shutter=GREENP, wn=2)
    house(m, -.4, -4.9, 5.0, -.8, 3.1, 1, "x", 1.2, CREAM, POMPEI, door="S", door_at=1.4, shutter=GREENP, skipw=("W",))
    portico(m, -.4, -.8, 5.0, 1.4, 2.4, 4, "S", .13, "plain", base=False)
    m.wall_line([(.8, 5.2), (5.2, 5.2), (5.2, 1.6)], 1.4, .3, "rubble", SAND)
    m.blocks(3.7, 3.3, 4, .5, spread=.8)
    m.jar(1.2, 2.3, 0, .42, .9)
    m.jar(2.2, 2.2, 0, .36, .75)
    m.tree(4.0, 4.2, "olive", 3.6)
    m.tuft(-4.6, 4.4, "bush", 1.2, 1.0, 0, 3)
    m.banner(-2.6, 3.0, 3.46, 0, .6, 1.4)


@b("house2_c", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", SAND)
    house(m, -4.6, -4.9, 4.6, -.2, 5.0, 2, "x", 1.5, TERRA, (.50, .20, .14), shutter=(.85, .80, .68), wn=3)
    # Holzbalkon
    m.box(-3.6, 2.75, -.2, 3.6, 2.87, 1.1, "planks", WOOD, faces="SEWTB")
    m.fence([(-3.5, 1.0), (3.5, 1.0)], .1)
    for k in range(5):
        m.cyl(-3.5 + k * 1.75, 0, 1.0, .07, 2.75, 6, "timber", WOOD)
    for k in range(9):
        m.cbox(-3.5 + k * .875, 2.87, 1.05, .05, .75, .05, "timber", WOOD, faces="NSEW", seg=9)
    m.box(-3.6, 3.62, 1.0, 3.6, 3.70, 1.1, "timber", WOOD, seg=9)
    m.logs(-3.9, 3.4, 90, 3, 2.0, .14)
    m.planks_stack(3.6, 3.6, 90)
    m.table(.6, 3.6, 8, 1.8, .7)
    m.crate(-1.6, 4.3, 0, .7)
    m.wall_line([(5.3, 5.3), (5.3, .4)], 1.3, .3, "rubble", SAND)
    m.wall_line([(-5.3, 5.3), (-5.3, .4)], 1.3, .3, "rubble", SAND)


def tabernae(m, x0, x1, z, h, n, layer="brick", col=WHITE, th=.5, goods=True):
    """Ladenzeile mit Bogenoeffnungen."""
    w = x1 - x0
    bw = w / n * .62
    ops = [(-w / 2 + w * (k + .5) / n, bw, h - bw / 2 - .55, 0) for k in range(n)]
    with m.at((x0 + x1) / 2, 0, z - th / 2):
        m.arch_wall(w, h, ops, th, layer, col, 0, 6, sides=False, back=False, top=False, trim=("ashlar", WHITE, .16, .04))
        for (xc, bw_, sp, y0) in ops:
            m.quad((xc - bw_ / 2, 0, -th / 2 + .02), (xc + bw_ / 2, 0, -th / 2 + .02), (xc + bw_ / 2, h - .3, -th / 2 + .02), (xc - bw_ / 2, h - .3, -th / 2 + .02),
                   "plaster", DARK, F_WINDOW, seg=9)
            if goods:
                m.box(xc - bw_ / 2 + .1, 0, -.05, xc + bw_ / 2 - .5, .9, th / 2 - .02, "marble", CREAM, faces="SEWT", seg=9)


@b("house3_a", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", WHITE)
    x0, z0, x1, z1 = -5.2, -5.2, 5.2, 3.6
    m.box(x0, 0, z0, x1, 3.4, z1 - .5, "brick", WHITE, faces="NEW", base=True)
    m.box(x0, 0, z1 - .5, x1, 3.4, z1, "brick", WHITE, faces="EW")
    tabernae(m, x0, x1, z1, 3.4, 4)
    m.cornice(x0, z0, x1, z1, 3.4, .28, .16, "ashlar", WHITE, True)
    m.box(x0 + .08, 3.68, z0 + .08, x1 - .08, 9.6, z1 - .08, "plaster", OCHRE, F_TINT, faces="NSEW")
    for fl in range(2):
        y = 4.55 + fl * 2.9
        wins(m, "S", x0 + .4, x1 - .4, z1 - .08, y, 5, .8, 1.25, "shutter", (.52, .30, .22))
        wins(m, "N", x0 + .4, x1 - .4, z0 + .08, y, 4, .8, 1.25, "shutter", (.52, .30, .22))
        wins(m, "E", z0 + .4, z1 - .4, x1 - .08, y, 3, .8, 1.25, "shutter", (.52, .30, .22))
        wins(m, "W", z0 + .4, z1 - .4, x0 + .08, y, 3, .8, 1.25, "shutter", (.52, .30, .22))
    m.cornice(x0 + .08, z0 + .08, x1 - .08, z1 - .08, 6.55, .16, .10, "ashlar", WHITE, False)
    # Balkon
    m.box(-2.3, 6.5, z1 - .1, 2.3, 6.66, z1 + .95, "planks", WOOD, faces="SEWTB", seg=6)
    for k in range(8):
        m.cbox(-2.2 + k * .63, 6.66, z1 + .88, .05, .8, .05, "timber", WOOD, faces="NSEW", seg=9)
    m.box(-2.3, 7.44, z1 + .84, 2.3, 7.52, z1 + .94, "timber", WOOD, seg=9)
    m.hip_roof(x0 + .08, z0 + .08, x1 - .08, z1 - .08, 9.6, 1.9, .6)
    m.awning(-3.9, 2.95, z1 + .02, 0, 2.3, 1.4, .45, (BLUE, CREAM), h=2.95)
    m.awning(1.3, 2.95, z1 + .02, 0, 2.3, 1.4, .45, (RED, CREAM), h=2.95)
    m.amphora(-1.6, 4.4)
    m.amphora(-1.2, 4.7)
    m.crate(4.6, 4.5, 0, .7)


@b("house3_b", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", WHITE)
    # Eckturm und zwei Fluegel um einen Hof
    house(m, -5.2, -5.2, -.8, 4.6, 8.4, 3, "z", 1.5, CREAM, POMPEI, shutter=GREENP, wn=2, over=.5)
    house(m, -.8, -5.2, 5.2, -1.2, 6.0, 2, "x", 1.4, TERRA, POMPEI, door=None, shutter=GREENP, skipw=("W",))
    portico(m, -.8, -1.2, 5.2, 1.0, 2.7, 5, "S", .15, "tuscan")
    m.ground(-.6, 1.0, 5.0, 5.2, "mosaic", WHITE, .10, 9)
    m.wall_line([(-.6, 5.3), (1.2, 5.3)], 2.0, .3, "plaster", CREAM)
    m.wall_line([(3.0, 5.3), (5.3, 5.3), (5.3, 1.0)], 2.0, .3, "plaster", CREAM)
    m.cyl(3.0, 0, 3.1, .85, .55, 12, "marble", WHITE)
    m.disc(3.0, .48, 3.1, .70, 12, "water", WHITE, F_WATER)
    m.tree(4.4, 4.4, "laurel", 3.2)
    m.awning(-3.0, 2.95, 4.62, 0, 3.4, .55, .3, (OCHRE, CREAM), poles=False)


@b("house3_c", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", WHITE)
    x0, z0, x1, z1 = -5.0, -5.2, 5.0, 1.8
    m.box(x0, 0, z0, x1, 9.0, z1, "brick", (1.0, .96, .92), faces="NSEW", base=True)
    for fl, y in enumerate((1.1, 4.0, 6.9)):
        for sd, n, fx, a, c in (("S", 4, z1, x0, x1), ("N", 4, z0, x0, x1), ("E", 2, x1, z0, z1), ("W", 2, x0, z0, z1)):
            wins(m, sd, a + .4, c - .4, fx, y, n, .8, 1.25, "shutter", (.86, .80, .66), skip=(1,) if (fl == 0 and sd == "S") else ())
    m.door(-1.25, .02, z1, 0, 1.3, 2.3)
    m.cornice(x0, z0, x1, z1, 3.1, .18, .12, "ashlar", WHITE, False)
    m.cornice(x0, z0, x1, z1, 6.0, .18, .12, "ashlar", WHITE, False)
    m.gable_roof(x0, z0, x1, z1, 9.0, 1.9, .55, "x", "roof", WHITE, ("brick", WHITE, 0))
    portico(m, 0.4, z1, 5.0, 4.6, 2.7, 4, "S", .15, "tuscan")
    m.stall(-3.4, 3.7, 0, 2.6, 1.8, (OCHRE, CREAM), "cloth")
    m.crate(4.4, 5.1, 0, .6)
    m.sack(3.6, 5.1)
    m.sack(3.1, 5.2)


def atrium(m, x0, z0, x1, z1, h, col=CREAM, cx=None, cz=None, op=2.6, roof=WHITE, pool=True):
    """Atriumhaus: vier zum Becken geneigte Pultdaecher."""
    cx = (x0 + x1) / 2 if cx is None else cx
    cz = (z0 + z1) / 2 if cz is None else cz
    a = op / 2
    hi, lo = h + 1.25, h - .1
    th = .12
    m._slab((cx + a, lo, cz - a), (cx - a, lo, cz - a), (x0 - .3, hi, z0 - .3), (x1 + .3, hi, z0 - .3), th, "roof", roof) if False else None
    q = [((cx - a, lo, cz - a), (cx + a, lo, cz - a), (x1 + .25, hi, z0 - .25), (x0 - .25, hi, z0 - .25)),
         ((cx + a, lo, cz + a), (cx - a, lo, cz + a), (x0 - .25, hi, z1 + .25), (x1 + .25, hi, z1 + .25)),
         ((cx + a, lo, cz - a), (cx + a, lo, cz + a), (x1 + .25, hi, z1 + .25), (x1 + .25, hi, z0 - .25)),
         ((cx - a, lo, cz + a), (cx - a, lo, cz - a), (x0 - .25, hi, z0 - .25), (x0 - .25, hi, z1 + .25))]
    for k in q:
        m._slab(*k, th, "roof", roof)
    # Aussenkante oben
    for p, r in (((x0 - .25, z1 + .25), (x1 + .25, z1 + .25)), ((x1 + .25, z1 + .25), (x1 + .25, z0 - .25)),
                 ((x1 + .25, z0 - .25), (x0 - .25, z0 - .25)), ((x0 - .25, z0 - .25), (x0 - .25, z1 + .25))):
        m.quad((p[0], hi - .42, p[1]), (r[0], hi - .42, r[1]), (r[0], hi, r[1]), (p[0], hi, p[1]), "ashlar", WHITE, seg=6)
        m._ridge((p[0], hi, p[1]), (r[0], hi, r[1]), .13)
    if pool:
        m.box(cx - a, .0, cz - a, cx + a, .25, cz + a, "marble", WHITE, faces="NSEW", seg=9)
        m.quad((cx - a, .2, cz + a), (cx + a, .2, cz + a), (cx + a, .2, cz - a), (cx - a, .2, cz - a), "water", WHITE, F_WATER)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.column(cx + sx * a, .1, cz + sz * a, lo - .2, .17, "tuscan", seg=8)


@b("house4_a", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", WHITE)
    x0, z0, x1, z1 = -5.2, -5.3, 5.2, 2.0
    walls(m, x0, z0, x1, z1, 5.2, col=CREAM, dado=POMPEI, dh=1.1)
    atrium(m, x0, z0, x1, z1, 4.6)
    wins(m, "S", x0 + .3, x1 - .3, z1, 2.6, 5, .7, 1.0, "frame", skip=(2,))
    wins(m, "E", z0 + .3, z1 - .3, x1, 2.6, 3, .7, 1.0, "frame")
    wins(m, "W", z0 + .3, z1 - .3, x0, 2.6, 3, .7, 1.0, "frame")
    wins(m, "N", x0 + .3, x1 - .3, z0, 2.6, 4, .7, 1.0, "frame")
    # Eingang mit kleinem Giebel
    for s in (-1, 1):
        m.column(s * 1.15, .1, z1 + 1.3, 3.1, .2, "ionic", seg=9)
    m.box(-1.6, 3.2, z1, 1.6, 3.6, z1 + 1.6, "marble", WHITE, faces="SEWB")
    m.gable_roof(-1.6, z1, 1.6, z1 + 1.6, 3.6, .75, .15, "z", "roof", WHITE, ("marble", WHITE, 0), gover=.12)
    m.door(0, .1, z1, 0, 1.5, 2.6, ("marble", WHITE))
    m.steps(0, z1 + 1.6, 3.4, 2, .10, .35, "marble")
    for s in (-1, 1):
        m.hedge(s * 5.2, 4.9, s * 1.5, 5.3, .6)
        m.tree(s * 3.4, 3.6, "cypress", 5.2)
        m.tuft(s * 4.6, 3.6, "flowers", 1.1, .7, 0, 3)
    m.statue(-1.9, 4.0, 0, 1.3)


@b("house4_b", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", WHITE)
    house(m, -5.3, -5.3, 5.3, -.8, 6.2, 2, "x", 1.7, OCHRE, POMPEI, door=None, wstyle="frame", wn=5)
    house(m, -5.3, -.8, -2.2, 5.1, 4.0, 1, "z", 1.0, OCHRE, POMPEI, door=None, wstyle="frame", wn=1, skipw=("N",))
    house(m, 2.2, -.8, 5.3, 5.1, 4.0, 1, "z", 1.0, OCHRE, POMPEI, door=None, wstyle="frame", wn=1, skipw=("N",))
    portico(m, -2.2, -.8, 2.2, 1.0, 2.8, 4, "S", .16, "ionic")
    m.door(0, .14, -.8, 0, 1.5, 2.5, ("marble", WHITE), step=False)
    m.quad((-1.1, .22, 3.9), (1.1, .22, 3.9), (1.1, .22, 1.7), (-1.1, .22, 1.7), "water", WHITE, F_WATER)
    m.box(-1.3, 0, 1.5, 1.3, .30, 4.1, "marble", WHITE, faces="NSEW", seg=9)
    for s in (-1, 1):
        m.tuft(s * 1.75, 2.0, "flowers", .8, .6, 0, 2)
        m.tuft(s * 1.75, 3.4, "flowers", .8, .6, 0, 2)
        m.column(s * 1.7, 0, 5.1, 2.6, .18, "tuscan", seg=8)
    m.box(-2.2, 2.6, 4.9, 2.2, 2.95, 5.3, "marble", WHITE)


@b("house5_a", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", WHITE)
    x0, z0, x1, z1 = -5.2, -5.3, 5.2, .6
    m.box(x0, 0, z0, x1, .7, z1 + 2.2, "marble", WHITE, faces="NSEWT")
    with m.at(0, .7, 0):
        m.box(x0, 0, z0, x1, 7.4, z1, "ashlar", (1.0, .97, .90), 0, faces="NSEW", base=True)
        for fl, y in enumerate((1.1, 4.7)):
            for sd, n, fx, a, c in (("S", 5, z1, x0, x1), ("N", 5, z0, x0, x1), ("E", 3, x1, z0, z1), ("W", 3, x0, z0, z1)):
                wins(m, sd, a + .3, c - .3, fx, y, n, .85, 1.6, "frame", frame=("marble", WHITE), skip=(2,) if (sd == "S" and fl == 0) else ())
        m.cornice(x0, z0, x1, z1, 3.7, .3, .16)
        m.cornice(x0, z0, x1, z1, 7.4, .42, .30)
        m.hip_roof(x0 + .1, z0 + .1, x1 - .1, z1 - .1, 7.8, 1.7, .25)
        for k in range(6):
            m.column(-4.7 + k * 1.88, 0, z1 + 1.8, 3.7, .24, "corinthian", seg=9)
        m.box(x0, 3.7, z1, x1, 4.15, z1 + 2.15, "marble", WHITE, faces="SEWTB")
        for k in range(12):
            m.cyl(-4.9 + k * .89, 4.15, z1 + 2.0, .08, .62, 6, "marble", WHITE, r1=.06)
        m.box(x0, 4.77, z1 + 1.88, x1, 4.90, z1 + 2.13, "marble", WHITE)
        m.door(0, 0, z1, 0, 1.7, 2.8, ("marble", WHITE), (1.0, .85, .60), step=False)
        m.door(0, 4.15, z1, 0, 1.3, 2.3, ("marble", WHITE), step=False)
    m.steps(0, z1 + 2.2, 4.0, 4, .175, .32, "marble")
    for s in (-1, 1):
        m.statue(s * 2.7, 4.7, 0, 1.6, GOLD if s > 0 else WHITE, "metal" if s > 0 else "marble")
        m.tree(s * 4.6, 4.7, "cypress", 7.0)
        m.hedge(s * 5.3, 5.2, s * 2.0, 5.55, .55)


@b("house5_b", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", WHITE)
    # Mittelrisalit mit Tempelgiebel
    house(m, -5.4, -5.3, 5.4, -1.0, 6.4, 2, "x", 1.6, (1.0, .97, .91), None, "ashlar", 0, None, wstyle="frame", wn=5)
    m.box(-2.6, 0, -1.0, 2.6, .5, 2.4, "marble", WHITE, faces="NSEWT")
    for k in range(4):
        m.column(-2.2 + k * 1.467, .5, 2.0, 5.6, .30, "corinthian", seg=10)
    m.box(-2.6, 6.1, -1.0, 2.6, 6.75, 2.4, "marble", WHITE, faces="SEWB")
    m.gable_roof(-2.6, -2.8, 2.6, 2.4, 6.75, 1.5, .25, "z", "roof", WHITE, ("marble", WHITE, 0), gover=.22)
    m.sphere(0, 7.25, 2.44, .34, 8, 5, "metal", GOLD, sy=1.0)
    m.door(0, .5, -1.0, 0, 1.8, 3.1, ("marble", WHITE), (1.0, .85, .60), step=False)
    m.steps(0, 2.4, 5.2, 3, .165, .34, "marble")
    for s in (-1, 1):
        portico(m, min(s * 5.4, s * 2.6), -1.0, max(s * 5.4, s * 2.6), 1.0, 2.8, 3, "S", .16, "ionic")
        m.ground(min(s * 5.4, s * 2.9), 1.2, max(s * 5.4, s * 2.9), 5.3, "hedge", (1.0, 1.05, .8), .10)
        m.tree(s * 4.2, 3.4, "pine", 6.4)
        m.tuft(s * 3.3, 4.7, "flowers", 1.0, .7, .1, 3)
        m.statue(s * 2.0, 4.9, 0, 1.4)


# ==================================================== LAGER, HANDEL, HAFEN
@b("warehouse", 4, 4)
def f(m):
    m.plot(16, 16, "slabs", SAND)
    x0, z0, x1, z1 = -7.0, -7.2, 7.0, 2.4
    m.box(x0, 0, z0, x1, .9, z1 + 1.8, "ashlar", WHITE, faces="NSEWT")
    with m.at(0, .9, 0):
        m.box(x0, 0, z0, x1, 5.2, z1, "brick", WHITE, faces="NSEW", base=True)
        for k in range(5):
            xx = x0 + .35 + k * (x1 - x0 - .7) / 4
            m.box(xx - .35, 0, z1, xx + .35, 4.6, z1 + .35, "ashlar", WHITE, faces="SEWT")
            m.box(xx - .35, 0, z0 - .35, xx + .35, 4.6, z0, "ashlar", WHITE, faces="NEWT")
        for k in range(4):
            xc = x0 + .35 + (k + .5) * (x1 - x0 - .7) / 4
            m.door(xc, 0, z1, 0, 1.9, 2.8, step=False)
            m.window(xc, 3.55, z1, 0, 1.3, .5, "bars")
            m.window(xc, 3.55, z0, 180, 1.3, .5, "bars")
        wins(m, "E", z0, z1, x1, 3.3, 3, .9, .6, "bars")
        wins(m, "W", z0, z1, x0, 3.3, 3, .9, .6, "bars")
        m.cornice(x0, z0, x1, z1, 5.2, .25, .15, "ashlar", WHITE)
        # Obergaden
        m.gable_roof(x0, z0, x1, z1, 5.45, 2.3, .5, "x", "roof", WHITE, ("brick", WHITE, 0))
    m.quad((-1.6, 0, z1 + 4.2), (1.6, 0, z1 + 4.2), (1.6, .9, z1 + 1.8), (-1.6, .9, z1 + 1.8), "planks", WOOD)
    m.quad((1.6, 0, z1 + 4.2), (1.6, 0, z1 + 1.8), (1.6, .9, z1 + 1.8), (1.6, .88, z1 + 1.8), "planks", WOOD)
    for k in range(5):
        m.crate(-6.3 + (k % 3) * .95, 5.2 + (k // 3) * 1.0)
    m.crate(-5.9, 5.3, .66, .7)
    for k in range(9):
        m.amphora(3.6 + (k % 3) * .55, 5.0 + (k // 3) * .55)
    for k in range(4):
        m.sack(5.9, 4.8 + k * .5)
    m.cart(-2.6, 5.6, 80, load="sacks")
    m.banner(-3.5, 3.2, z1 + .40, 0, .7, 1.9)
    m.banner(3.5, 3.2, z1 + .40, 0, .7, 1.9)


@b("market", 5, 5)
def f(m):
    m.plot(20, 20, "slabs", WHITE)
    H = 3.0
    for sd in ("N", "E", "W"):
        if sd == "N":
            m.box(-9.4, 0, -9.4, 9.4, 4.4, -9.0, "plaster", CREAM, F_TINT, faces="NSEWT")
            portico(m, -9.0, -9.0, 9.0, -6.2, H, 10, "S", .2, "tuscan", wall_y=4.1)
            for k in range(6):
                m.quad((-8.2 + k * 2.8, .14, -8.96), (-6.4 + k * 2.8, .14, -8.96), (-6.4 + k * 2.8, 2.6, -8.96), (-8.2 + k * 2.8, 2.6, -8.96), "plaster", DARK, F_WINDOW, seg=9)
        else:
            s = 1 if sd == "E" else -1
            a, c = sorted((s * 9.4, s * 9.0))
            m.box(a, 0, -9.4, c, 4.4, 6.0, "plaster", CREAM, F_TINT, faces="NSEWT")
            a, c = sorted((s * 9.0, s * 6.4))
            portico(m, a, -6.2, c, 6.0, H, 7, "W" if s > 0 else "E", .2, "tuscan", wall_y=4.1)
    cols = [(RED, CREAM), (BLUE, CREAM), (OCHRE, CREAM), (GREENP, CREAM), (PURPLE, CREAM), (RED, OCHRE)]
    goods = ["fruit", "fish", "jars", "cloth", "sacks", "fruit"]
    k = 0
    for zz in (-2.9, 2.4):
        for xx in (-4.4, 0, 4.4):
            if xx == 0 and zz > 0:
                k += 1
                continue
            m.stall(xx, zz, 0 if k % 2 else 180, 2.7, 2.1, cols[k], goods[k])
            k += 1
    # kleiner Rundtempel (Tholos) in der Mitte vorn
    m.cyl(0, 0, 2.2, 1.9, .35, 16, "marble", WHITE)
    for q in range(8):
        a = q / 8 * 6.283
        m.column(math.cos(a) * 1.5, .35, 2.2 + math.sin(a) * 1.5, 2.5, .13, "corinthian", seg=7, base=False)
    m.lathe([(1.35, 2.85), (1.72, 2.85), (1.78, 3.2), (1.72, 3.2), (0.02, 4.2)], 16, "roof", WHITE, x=0, z=2.2)
    m.sphere(0, 4.3, 2.2, .16, 7, 5, "metal", GOLD)
    for s in (-1, 1):
        m.wall_line([(s * 9.2, 9.2), (s * 3.2, 9.2)], 1.0, .35, "ashlar", WHITE)
        m.column(s * 2.6, 0, 9.1, 4.2, .28, "corinthian", seg=9)
        m.sphere(s * 2.6, 4.5, 9.1, .30, 8, 6, "metal", GOLD)
        m.tree(s * 7.7, 7.7, "laurel", 3.6)
    m.amphora(-7.0, 7.0)
    m.crate(6.0, 7.6, 0, .7)
    m.cart(-5.6, 6.8, 60, load="amphora")


@b("trade_center", 5, 5)
def f(m):
    m.plot(20, 20, "slabs", WHITE)
    x0, z0, x1, z1 = -9.0, -9.0, 9.0, -1.4
    m.box(x0, 0, z0, x1, 4.4, z1 - .6, "ashlar", WHITE, faces="NEW", base=True)
    m.box(x0, 0, z1 - .6, x1, 4.4, z1, "ashlar", WHITE, faces="EW")
    tabernae(m, x0, x1, z1, 4.4, 6, "ashlar", WHITE, .6)
    m.cornice(x0, z0, x1, z1, 4.4, .35, .2, "marble")
    m.box(x0 + .1, 4.75, z0 + .1, x1 - .1, 9.0, z1 - .1, "plaster", (1.0, .90, .72), F_TINT, faces="NSEW")
    wins(m, "S", x0, x1, z1 - .1, 5.7, 7, .9, 1.7, "frame")
    wins(m, "N", x0, x1, z0 + .1, 5.7, 7, .9, 1.7, "frame")
    wins(m, "E", z0, z1, x1 - .1, 5.7, 3, .9, 1.7, "frame")
    wins(m, "W", z0, z1, x0 + .1, 5.7, 3, .9, 1.7, "frame")
    m.cornice(x0 + .1, z0 + .1, x1 - .1, z1 - .1, 9.0, .35, .25, "marble")
    m.hip_roof(x0 + .2, z0 + .2, x1 - .2, z1 - .2, 9.3, 2.3, .3)
    # Uhrturm / Merkurstatue
    m.box(-1.8, 9.3, -7.0, 1.8, 13.2, -3.4, "ashlar", WHITE, faces="NSEW")
    for a in range(4):
        with m.at(0, 0, -5.2, a * 90):
            m.window(0, 10.4, 1.8, 0, 1.2, 1.7, "frame")
    m.hip_roof(-1.8, -7.0, 1.8, -3.4, 13.2, 1.5, .4)
    m.sphere(0, 14.9, -5.2, .3, 8, 6, "metal", GOLD)
    m.statue(0, 3.4, 0, 2.3, BRONZE, "metal", pose="adlocutio")
    for s in (-1, 1):
        m.stall(s * 5.6, 3.0, 0, 3.0, 2.2, (BLUE, CREAM) if s > 0 else (RED, CREAM), "cloth" if s > 0 else "jars")
        for k in range(4):
            m.crate(s * (4.2 + k * .95), 7.6, 0)
        m.crate(s * 4.7, 7.6, .65, .7)
        m.flag(s * 8.7, 0, 8.8, 6.0)
    for k in range(6):
        m.amphora(-1.6 + k * .6, 8.0)
    m.cart(7.2, 5.6, 20, load="amphora")


def quay(m, x0, z0, x1, z1, top=1.15, bottom=-5.0, col=WHITE):
    """Kaimauer aus Quadern."""
    m.box(x0, bottom, z0, x1, top, z1, "ashlar", col, faces="NSEW", seg=4)
    m.quad((x0, top, z1), (x1, top, z1), (x1, top, z0), (x0, top, z0), "slabs", WHITE)
    m.box(x0 - .08, top - .3, z1 - .5, x1 + .08, top + .12, z1 + .08, "ashlar", (.92, .9, .86), seg=6)


def crane(m, x, z, ry=0, y=0.0, h=7.0, reach=4.0):
    """Tretradkran."""
    with m.at(x, y, z, ry):
        for s in (-1, 1):
            m.beam((s * 1.0, 0, -.8), (0, h, reach), .22, .22)
        m.beam((0, h * .5, -2.0), (0, h, reach), .05, .05, "cloth", (.7, .6, .45))
        m.beam((0, h, reach), (0, 2.0, reach), .05, .05, "cloth", (.7, .6, .45))
        m.cbox(0, 1.4, reach, .8, .65, .8, "ashlar", WHITE, seg=9)
        with m.at(0, 1.75, -1.6, rz=90):
            m.lathe([(1.55, -.45), (1.55, .45)], 16, "planks", WOOD)
            m.disc(0, .45, 0, 1.55, 16, "planks", (.8, .72, .62), r_in=1.1)
            m.disc(0, -.45, 0, 1.55, 16, "planks", (.8, .72, .62), up=False, r_in=1.1)
        m.beam((-1.2, 1.75, -1.6), (1.2, 1.75, -1.6), .18)
        for s in (-1, 1):
            m.beam((s * .9, 0, -2.6), (s * .9, 1.75, -1.6), .18)
            m.beam((s * .9, 0, -.6), (s * .9, 1.75, -1.6), .18)


@b("harbor", 5, 6)
def f(m):
    # Landseite -z, Wasser +z
    quay(m, -9.6, -11.6, 9.6, 4.0)
    quay(m, -9.6, 4.0, -5.4, 11.6)
    quay(m, 5.4, 4.0, 9.6, 11.6)
    with m.at(0, 1.15, 0):
        x0, z0, x1, z1 = -8.6, -10.8, 1.6, -4.4
        m.box(x0, 0, z0, x1, 5.0, z1, "brick", WHITE, faces="NSEW", base=True)
        for k in range(4):
            xc = x0 + (k + .5) * (x1 - x0) / 4
            m.door(xc, 0, z1, 0, 1.7, 2.6, step=False)
            m.window(xc, 3.4, z1, 0, 1.1, .55, "bars")
            m.window(xc, 3.4, z0, 180, 1.1, .55, "bars")
        m.cornice(x0, z0, x1, z1, 5.0, .22, .14, "ashlar")
        m.gable_roof(x0, z0, x1, z1, 5.2, 2.0, .5, "x", "roof", WHITE, ("brick", WHITE, 0))
        # Hafenamt mit Turm
        house(m, 3.4, -10.4, 8.8, -5.4, 4.6, 1, "x", 1.3, (1.0, .92, .78), POMPEI, wn=3)
        m.box(6.2, 0, -10.2, 8.6, 8.6, -7.8, "ashlar", WHITE, faces="NSEW")
        m.cornice(6.2, -10.2, 8.6, -7.8, 8.6, .3, .2)
        for a in range(4):
            with m.at(7.4, 0, -9.0, a * 90):
                m.window(0, 6.4, 1.2, 0, .8, 1.3, "frame")
        m.hip_roof(6.2, -10.2, 8.6, -7.8, 8.9, 1.2, .35)
        m.flag(7.4, 10.0, -9.0, 2.2)
        crane(m, -7.4, 6.6, 90, 0, 7.4, 4.0)
        for k in range(12):
            m.amphora(-3.8 + (k % 6) * .55, -2.6 + (k // 6) * .55)
        for k in range(6):
            m.crate(1.2 + (k % 3) * .95, -2.2 + (k // 3) * 1.0)
        m.crate(1.6, -1.8, .66, .75)
        for k in range(5):
            m.sack(5.2 + (k % 3) * .5, -2.6 + (k // 3) * .5)
        m.cart(7.6, -.4, 200, load="amphora")
        m.logs(-6.8, -1.6, 0, 3, 3.0, .2)
        for x, z in ((-9.2, 11.2), (-5.8, 11.2), (5.8, 11.2), (9.2, 11.2), (-4.0, 3.6), (0, 3.6), (4.0, 3.6)):
            m.cyl(x, 0, z, .22, .75, 8, "timber", DWOOD)
        for s in (-1, 1):
            m.brazier(s * 9.1, 8.2, 0, 1.2)
        m.statue(7.5, 10.2, 0, 2.2, BRONZE, "metal", 0, True, "adlocutio")


@b("shipyard", 5, 7)
def f(m):
    m.box(-9.6, -5, -13.6, 9.6, .55, 3.0, "ashlar", SAND, faces="NSEW", seg=4)
    m.quad((-9.6, .55, 3.0), (9.6, .55, 3.0), (9.6, .55, -13.6), (-9.6, .55, -13.6), "dirt", (1.0, .95, .88))
    # Helling ins Wasser
    m.quad((-4.2, -1.6, 13.6), (4.2, -1.6, 13.6), (4.2, .58, 1.0), (-4.2, .58, 1.0), "planks", (.8, .74, .66))
    m.quad((4.2, -5, 13.6), (4.2, -5, 1.0), (4.2, .58, 1.0), (4.2, -1.6, 13.6), "timber", DWOOD)
    m.quad((-4.2, -5, 1.0), (-4.2, -5, 13.6), (-4.2, -1.6, 13.6), (-4.2, .58, 1.0), "timber", DWOOD)
    with m.at(0, .55, 0):
        # Rumpf im Bau: Spanten
        L = 13.0
        with m.at(0, .75, 1.8, rx=5):
            m.beam((0, 0, -L / 2), (0, 0, L / 2), .32, .4)
            m.beam((0, 0, L / 2), (0, 3.6, L / 2 + 1.9), .3, .34)
            m.beam((0, 0, -L / 2), (0, 3.9, -L / 2 - 1.5), .3, .34)
            rows = np.linspace(-L / 2 + .6, L / 2 - .6, 13)
            pts = []
            for q in rows:
                t = q / (L / 2)
                w = 2.35 * (1 - abs(t) ** 2.4) + .15
                h = 2.6 + .9 * t * t
                pts.append((q, w, h))
                for s in (-1, 1):
                    m.beam((0, .1, q), (s * w * .72, h * .28, q), .16, .2)
                    m.beam((s * w * .72, h * .28, q), (s * w, h, q), .15, .18)
            for (q0, w0, h0), (q1, w1, h1) in zip(pts[:-1], pts[1:]):
                for s in (-1, 1):
                    for lv in (.28, .52, .76) if q0 < 1.0 else (.28,):
                        fw = lambda w: s * w * (.72 + .28 * (lv - .28) / .72) + s * .10
                        a, b_ = (fw(w0), h0 * lv, q0), (fw(w1), h1 * lv, q1)
                        c, d = (fw(w1) + s * .06, h1 * (lv + .24), q1), (fw(w0) + s * .06, h0 * (lv + .24), q0)
                        m.quad(*((a, b_, c, d) if s < 0 else (b_, a, d, c)), "planks", WOOD, seg=9)
                        m.quad(*((b_, a, d, c) if s < 0 else (a, b_, c, d)), "planks", (.75, .7, .62), seg=9)
        for k in range(5):
            m.cbox(0, 0, -4 + k * 2.6, 2.6, .5 - k * .12 if k < 4 else .1, .4, "timber", DWOOD)
        # Schuppen
        m.box(-9.2, 0, -13.0, 9.2, 4.6, -8.6, "planks", WOOD, faces="NEW", base=True)
        for k in range(6):
            m.cyl(-9.0 + k * 3.6, 0, -8.7, .16, 4.6, 7, "timber", WOOD)
        m.box(-9.2, 0, -12.9, 9.2, .05, -8.6, "dirt", (.7, .65, .6), faces="T")
        m.gable_roof(-9.2, -13.0, 9.2, -8.6, 4.6, 1.6, .5, "x", "roof", WHITE, ("planks", WOOD, 0))
        crane(m, 7.0, -1.2, -90, 0, 7.6, 3.4)
        m.logs(-7.2, -5.2, 90, 4, 4.6, .24)
        m.logs(-7.4, 0, 90, 3, 4.6, .24)
        m.planks_stack(6.6, -5.8, 90, 1.2, 4.0, .9)
        m.planks_stack(-4.9, -6.2, 0, 1.0, 3.2, .5)
        m.jar(4.0, -6.8, 0, .55, 1.0, fill=(.12, .09, .07))
        m.brazier(5.2, -6.6)
        m.table(1.0, -7.0, 0, 2.4)


@b("lighthouse", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", WHITE, y=.3, skirt=5.0, side=("ashlar", WHITE))
    m.box(-4.4, .3, -4.4, 4.4, 2.2, 4.4, "ashlar", WHITE, faces="NSEW")
    m.cornice(-4.4, -4.4, 4.4, 4.4, 2.2, .35, .2)
    # quadratisches Geschoss, leicht verjuengt
    a, c, y0, y1 = 3.4, 2.75, 2.5, 13.5
    P = lambda q, y: [(-q, y, q), (q, y, q), (q, y, -q), (-q, y, -q)]
    lo, hi = P(a, y0), P(c, y1)
    for k in range(4):
        m.quad(lo[k], lo[(k + 1) % 4], hi[(k + 1) % 4], hi[k], "ashlar", (1.0, .97, .90))
    for s in range(4):
        with m.at(0, 0, 0, s * 90):
            for q, y in enumerate((5.0, 8.0, 11.0)):
                m.window(0, y, a - (a - c) * (y - y0) / (y1 - y0) + .03, 0, .7, 1.2, "frame")
    m.door(0, 2.5, 3.42, 0, 1.4, 2.4)
    m.steps(0, 4.6, 2.4, 6, .36, .22, "ashlar")
    m.cornice(-c, -c, c, c, y1, .5, .4)
    for k in range(4):
        for t in (-1, 1):
            with m.at(0, 0, 0, k * 90):
                m.cbox(t * 2.6, y1 + .5, 2.75, .5, .7, .5, "ashlar", WHITE)
    m.lathe([(2.1, y1 + .5), (1.75, y1 + 7.0)], 8, "ashlar", (1.0, .97, .90))
    m.lathe([(1.75, y1 + 7.0), (2.15, y1 + 7.35), (2.15, y1 + 7.6), (0, y1 + 7.6)], 8, "marble", WHITE)
    y2 = y1 + 7.6
    for k in range(8):
        an = k / 8 * 6.283
        m.column(math.cos(an) * 1.45, y2, math.sin(an) * 1.45, 2.5, .15, "tuscan", seg=7, base=False)
    m.lathe([(1.2, y2 + 2.5), (1.8, y2 + 2.5), (1.85, y2 + 2.8), (0.02, y2 + 4.0)], 12, "metal", BRONZE)
    m.statue(0, 0, y2 + 3.9, 1.5, GOLD, "metal", base=False, pose="adlocutio")
    m.cyl(0, y2, 0, .7, .5, 10, "metal", BRONZE, r1=.95)
    m.disc(0, y2 + .52, 0, .85, 10, "plaster", (1.0, .6, .25), F_FIRE)
    m.fire(0, y2 + .45, 0, 1.0)


@b("mint", 4, 4)
def f(m):
    m.plot(16, 16, "slabs", WHITE)
    m.box(-6.4, 0, -6.8, 6.4, 1.0, 4.4, "marble", WHITE, faces="NSEWT")
    with m.at(0, 1.0, 0):
        m.box(-5.6, 0, -6.2, 5.6, 5.4, 1.2, "ashlar", WHITE, faces="NSEW", base=True)
        for k in range(4):
            m.column(-4.8 + k * 3.2, 0, 3.6, 5.0, .36, "doric", seg=10)
        m.box(-5.8, 5.0, 1.2, 5.8, 5.4, 4.2, "marble", WHITE, faces="SEWB")
        m.cornice(-5.7, -6.3, 5.7, 4.2, 5.4, .4, .25)
        m.gable_roof(-5.7, -6.3, 5.7, 4.2, 5.8, 1.9, .3, "z", "roof", WHITE, ("marble", WHITE, 0), gover=.28)
        for q in range(3):
            m.cyl(-1.0 + q, 6.3 + (.35 if q == 1 else 0), 4.24, .38, .06, 12, "metal", GOLD) if False else None
        with m.at(0, 6.75, 4.26, rx=90):
            m.cyl(0, 0, 0, .62, .10, 16, "metal", GOLD)
        m.door(0, 0, 1.2, 0, 2.0, 3.4, ("marble", WHITE), (1.0, .8, .5), step=False)
        wins(m, "E", -6.0, 1.0, 5.6, 3.2, 3, .8, .9, "bars")
        wins(m, "W", -6.0, 1.0, -5.6, 3.2, 3, .8, .9, "bars")
    m.steps(0, 4.4, 9.0, 5, .20, .34, "marble")
    for s in (-1, 1):
        m.brazier(s * 5.8, 6.4, 0, 1.2, 1.2)
        m.cbox(s * 6.6, 0, 0, .9, .7, .6, "planks", WOOD)
        m.cbox(s * 6.6, .7, 0, .8, .08, .5, "metal", GOLD)


@b("well", 1, 1)
def f(m):
    m.plot(4, 4, "slabs", WHITE, m=.15)
    m.lathe([(.95, .07), (.95, .85), (.70, .85), (.70, .3)], 12, "rubble", WHITE)
    m.disc(0, .42, 0, .70, 12, "water", WHITE, F_WATER)
    m.lathe([(.98, .80), (1.02, .95), (.66, .95)], 12, "ashlar", WHITE)
    for s in (-1, 1):
        m.cbox(s * .95, 0, 0, .18, 2.3, .18, "timber", WOOD, faces="NSEW")
    m.beam((-1.05, 1.9, 0), (1.05, 1.9, 0), .14)
    m.gable_roof(-1.1, -.7, 1.1, .7, 2.3, .55, .15, "x", "roof", WHITE, ("planks", WOOD, 0))
    m.beam((0, 1.9, 0), (0, .9, 0), .04, .04, "cloth", (.7, .6, .45))
    m.lathe([(.14, .78), (.18, 1.06)], 8, "planks", WOOD, x=0, z=0)
    m.amphora(1.4, 1.2)
    m.amphora(1.55, .75, 0, .8)


@b("fountain", 2, 2)
def f(m):
    m.plot(8, 8, "slabs", WHITE, m=.1)
    m.lathe([(3.1, .07), (3.1, .25), (2.8, .25), (2.8, .75), (2.95, .85), (2.95, .95), (2.45, .95), (2.45, .3)], 20, "marble", WHITE)
    m.disc(0, .72, 0, 2.5, 20, "water", WHITE, F_WATER)
    m.lathe([(.55, .3), (.42, .6), (.32, 1.4), (.45, 1.55), (1.35, 1.9), (1.42, 2.05), (1.25, 2.05), (.3, 1.9)], 14, "marble", WHITE, True)
    m.disc(0, 1.98, 0, 1.28, 14, "water", WHITE, F_WATER)
    m.statue(0, 0, 1.9, 1.7, BRONZE, "metal", base=False)
    for k in range(4):
        a = math.radians(45 + 90 * k)
        with m.at(math.cos(a) * 3.5, 0, math.sin(a) * 3.5):
            m.cbox(0, 0, 0, .5, .55, .5, "marble", WHITE)
            m.lathe([(.14, .55), (.34, .95), (.30, 1.0)], 8, "marble", WHITE)
            m.tuft(0, 0, "flowers", .9, .6, .9, 2)


@b("castellum", 3, 3)
def f(m):
    """Wasserverteiler der Aquaedukte."""
    m.plot(12, 12, "slabs", WHITE)
    m.box(-4.6, 0, -4.6, 4.6, 8.0, 1.6, "brick", WHITE, faces="NEW", base=True)
    with m.at(0, 0, 1.3):
        m.arch_wall(9.2, 8.0, [(-2.9, 2.0, 3.4, 0), (0, 2.6, 4.2, 0), (2.9, 2.0, 3.4, 0)], .6, "ashlar", WHITE, 0, 8, trim=("marble", WHITE, .22, .05))
    m.box(-4.3, 0, .6, 4.3, 5.8, .9, "plaster", (.35, .40, .42), faces="S")
    m.cornice(-4.6, -4.6, 4.6, 1.6, 8.0, .45, .3)
    m.box(-4.2, 8.45, -4.2, 4.2, 9.4, 1.2, "ashlar", WHITE, faces="NSEW")
    m.quad((-3.9, 9.1, .9), (3.9, 9.1, .9), (3.9, 9.1, -3.9), (-3.9, 9.1, -3.9), "water", WHITE, F_WATER)
    m.box(-4.2, 9.35, -4.2, 4.2, 9.45, 1.2, "ashlar", WHITE, faces="") if False else None
    for s in (-1, 1):
        a, c = sorted((s * 4.2, s * 3.9))
        m.box(a, 9.1, -4.2, c, 9.5, 1.2, "ashlar", WHITE)
    m.box(-4.2, 9.1, .9, 4.2, 9.5, 1.2, "ashlar", WHITE)
    m.box(-4.2, 9.1, -4.2, 4.2, 9.5, -3.9, "ashlar", WHITE)
    m.box(-4.8, 0, 1.6, 4.8, .8, 4.6, "marble", WHITE, faces="NSEW")
    m.quad((-4.5, .62, 4.3), (4.5, .62, 4.3), (4.5, .62, 1.6), (-4.5, .62, 1.6), "water", WHITE, F_WATER)
    for x in (-2.9, 0, 2.9):
        m.sphere(x, 1.8, 1.62, .28, 7, 5, "metal", BRONZE)
        m.quad((x - .12, .6, 2.5), (x + .12, .6, 2.5), (x + .10, 1.75, 1.9), (x - .10, 1.75, 1.9), "water", (.8, .9, 1), F_WATER)
    m.statue(0, .3, 5.1 if False else 0, 0.01, WHITE, base=False) if False else None


@b("spring", 3, 3)
def f(m):
    """Quellfassung: Beginn eines Aquaedukts."""
    m.plot(12, 12, "slabs", (.95, .93, .88))
    for (x, z, r) in ((-3.6, -3.4, 2.4), (.2, -4.2, 2.7), (3.8, -3.2, 2.2), (-4.6, -.6, 1.5), (4.8, .2, 1.4)):
        m.rock(x, .4, z, r, (1.0, .97, .9))
    m.box(-2.4, 0, -2.6, 2.4, 6.6, 1.0, "ashlar", WHITE, faces="NEW", base=True)
    with m.at(0, 0, .8):
        m.arch_wall(4.8, 6.6, [(0, 2.4, 3.0, 0)], .4, "ashlar", WHITE, 0, 10, trim=("marble", WHITE, .25, .05))
    m.box(-2.2, 0, .1, 2.2, 5.6, .3, "plaster", (.22, .28, .30), faces="S")
    m.gable_roof(-2.4, -2.6, 2.4, 1.0, 6.6, 1.3, .3, "z", "roof", WHITE, ("marble", WHITE, 0))
    m.box(-3.0, 0, 1.0, 3.0, .7, 4.2, "marble", WHITE, faces="NSEW")
    m.quad((-2.7, .5, 3.9), (2.7, .5, 3.9), (2.7, .5, 1.0), (-2.7, .5, 1.0), "water", WHITE, F_WATER)
    m.tree(-4.6, 3.6, "laurel", 4.0)
    m.tuft(4.4, 3.4, "reed", 1.4, 1.6, 0, 3)
    m.tuft(-3.6, 2.2, "reed", 1.2, 1.4, 0, 3)


# ---------------------------------------------------- Modulteile (je Zelle)
AQ_H = 7.0


@b("aq_pier", 1, 1)
def f(m):
    m.box(-.75, -2.0, -.75, .75, .5, .75, "ashlar", (.95, .92, .86), faces="NSEWT")
    m.box(-.60, .5, -.60, .60, AQ_H - 1.6, .60, "ashlar", WHITE, faces="NSEW")
    m.box(-.72, AQ_H - 1.75, -.72, .72, AQ_H - 1.55, .72, "marble", CREAM)
    m.box(-.60, AQ_H - 1.6, -.60, .60, AQ_H + .55, .60, "ashlar", WHITE, faces="NSEW")
    m.quad((-.36, AQ_H + .30, .60), (.36, AQ_H + .30, .60), (.36, AQ_H + .30, -.60), (-.36, AQ_H + .30, -.60), "water", WHITE, F_WATER)


@b("aq_arm", 1, 1)
def f(m):
    """Halber Bogen von der Zellmitte zur Kante (+z)."""
    th, r = .60, 1.40
    sp = AQ_H - 1.6
    an = np.linspace(0, math.pi / 2, 6)
    pts = [(2.0 - r * math.cos(a), sp + r * math.sin(a) * .92) for a in an]
    for s in (-1, 1):
        x = s * th
        for (z0, y0), (z1, y1) in zip(pts[:-1], pts[1:]):
            q = [(x, y0, z0), (x, y1, z1), (x, AQ_H + .55, z1), (x, AQ_H + .55, z0)]
            if s > 0:
                q = [(x, y1, z1), (x, y0, z0), (x, AQ_H + .55, z0), (x, AQ_H + .55, z1)]
            m.quad(*q, "ashlar", WHITE)
    for (z0, y0), (z1, y1) in zip(pts[:-1], pts[1:]):
        m.quad((-th, y0, z0), (th, y0, z0), (th, y1, z1), (-th, y1, z1), "brick", (.95, .9, .85)) if False else m.quad((th, y0, z0), (-th, y0, z0), (-th, y1, z1), (th, y1, z1), "brick", (.95, .9, .85))
    for s in (-1, 1):
        a, c = sorted((s * .60, s * .36))
        m.box(a, AQ_H + .30, .6, c, AQ_H + .55, 2.0, "ashlar", WHITE, faces="EWT")
        a, c = sorted((s * .60, s * .70))
        m.box(a, AQ_H - .10, .6, c, AQ_H + .10, 2.0, "marble", CREAM, faces="EWTB")
    m.quad((-.36, AQ_H + .30, 2.0), (.36, AQ_H + .30, 2.0), (.36, AQ_H + .30, .6), (-.36, AQ_H + .30, .6), "water", WHITE, F_WATER)


@b("aq_span", 1, 1)
def f(m):
    """Freitragendes Feld ueber Wegen (laeuft entlang z)."""
    y0 = AQ_H - 1.6 + 1.40 * .92
    m.box(-.60, y0, -2.0, .60, AQ_H + .30, 2.0, "ashlar", WHITE, faces="EWB")
    for s in (-1, 1):
        a, c = sorted((s * .60, s * .36))
        m.box(a, AQ_H + .30, -2.0, c, AQ_H + .55, 2.0, "ashlar", WHITE, faces="EWT")
        a, c = sorted((s * .60, s * .70))
        m.box(a, AQ_H - .10, -2.0, c, AQ_H + .10, 2.0, "marble", CREAM, faces="EWTB")
    m.quad((-.36, AQ_H + .30, 2.0), (.36, AQ_H + .30, 2.0), (.36, AQ_H + .30, -2.0), (-.36, AQ_H + .30, -2.0), "water", WHITE, F_WATER)


@b("pennant", 1, 1)
def f(m):
    """Standarte fuer ausgebaute Betriebe."""
    m.cbox(0, -.6, 0, .55, .95, .55, "ashlar", WHITE)
    m.cbox(0, .35, 0, .40, .15, .40, "marble", CREAM)
    m.cyl(0, .5, 0, .055, 4.4, 6, "timber", WOOD)
    m.cbox(0, 4.55, 0, 1.15, .07, .07, "timber", DWOOD)
    m.banner(0, 2.83, .06, 0, .95, 1.7)
    m.lathe([(.02, 4.9), (.16, 5.0), (.16, 5.12), (.05, 5.3), (.0, 5.45)], 8, "metal", GOLD if "GOLD" in globals() else BRONZE, True)


WALL_H = 5.6


def merlons(m, x0, x1, z, y, th=.45, w=.7, gap=.55, h=.95, side=0):
    n = max(1, int((x1 - x0 + gap) / (w + gap)))
    st = (x1 - x0) / n
    for k in range(n):
        xx = x0 + st * (k + .5)
        m.cbox(xx, y, z, w, h, th, "ashlar", WHITE, seg=9)


@b("wall_pier", 1, 1)
def f(m):
    m.box(-1.25, -2.0, -1.25, 1.25, WALL_H, 1.25, "ashlar", (.96, .93, .87), faces="NSEW", base=True)
    m.quad((-1.25, WALL_H, 1.25), (1.25, WALL_H, 1.25), (1.25, WALL_H, -1.25), (-1.25, WALL_H, -1.25), "slabs", SAND)


@b("wall_arm", 1, 1)
def f(m):
    """Mauerstueck von der Mitte zur Kante (+z); Zinnen auf beiden Seiten."""
    m.box(-1.1, -2.0, 1.25, 1.1, WALL_H, 2.0, "ashlar", (.96, .93, .87), faces="EW")
    m.quad((-1.1, WALL_H, 2.0), (1.1, WALL_H, 2.0), (1.1, WALL_H, 0), (-1.1, WALL_H, 0), "slabs", SAND)
    for s in (-1, 1):
        a, c = sorted((s * 1.25, s * .85))
        m.box(a, WALL_H, .1, c, WALL_H + .5, 2.0, "ashlar", WHITE, faces="NSEWT")
        m.box(a, WALL_H + .5, .55, c, WALL_H + 1.25, 1.45, "ashlar", WHITE, faces="NSEWT")
        a, c = sorted((s * 1.1, s * 1.28))
        m.box(a, WALL_H - .28, 0, c, WALL_H, 2.0, "ashlar", CREAM, faces="EWTB")


@b("gate", 3, 1)
def f(m):
    """Stadttor, Durchfahrt entlang z."""
    for s in (-1, 1):
        a, c = sorted((s * 5.9, s * 2.3))
        m.box(a, -2, -2.4, c, 9.4, 2.4, "ashlar", WHITE, faces="NSEW", base=True)
        m.cornice(a, -2.4, c, 2.4, 6.0, .25, .15, "marble", CREAM, False)
        m.cornice(a, -2.4, c, 2.4, 9.4, .4, .28)
        for k in range(3):
            for z in (-2.45, 2.45):
                m.cbox(a + .5 + k * 1.3, 9.8, z, .75, .95, .45, "ashlar", WHITE)
        for z in (-1.0, 1.0):
            m.cbox(s * 6.0, 9.8, z, .45, .95, .75, "ashlar", WHITE)
            m.cbox(s * 2.2, 9.8, z, .45, .95, .75, "ashlar", WHITE)
        xc = (a + c) / 2
        for y in (3.6, 7.0):
            m.window(xc, y, 2.4, 0, .6, 1.2, "frame")
            m.window(xc, y, -2.4, 180, .6, 1.2, "frame")
        m.banner(xc, 3.3, 2.75, 0, 1.0, 2.4)
    for z, back in ((1.6, False), (-1.6, True)):
        with m.at(0, 0, z):
            m.arch_wall(4.6, 7.6, [(0, 3.5, 3.4, 0)], .8, "ashlar", WHITE, 0, 10, sides=False, trim=("marble", WHITE, .3, .06))
    m.box(-2.3, 5.4, -1.3, 2.3, 7.6, 1.3, "ashlar", WHITE, faces="B")
    m.quad((-2.3, 7.6, 2.0), (2.3, 7.6, 2.0), (2.3, 7.6, -2.0), (-2.3, 7.6, -2.0), "slabs", SAND)
    for z in (-1.85, 1.85):
        merlons(m, -2.2, 2.2, z, 7.6)
    for s in (-1, 1):
        m.quad((s * 1.72, 0, .3), (s * 1.72, 0, -1.3), (s * 1.72, 3.6, -1.3), (s * 1.72, 3.6, .3), "door", WHITE, uv=[(0, 1), (.5, 1), (.5, 0), (0, 0)]) if s < 0 else m.quad((1.72, 0, -1.3), (1.72, 0, .3), (1.72, 3.6, .3), (1.72, 3.6, -1.3), "door", WHITE, uv=[(0, 1), (.5, 1), (.5, 0), (0, 0)])


@b("tower", 2, 2)
def f(m):
    m.box(-3.2, -2, -3.2, 3.2, 1.2, 3.2, "ashlar", (.92, .9, .85), faces="NSEWT")
    m.box(-2.9, 1.2, -2.9, 2.9, 11.0, 2.9, "ashlar", WHITE, faces="NSEW", base=True)
    m.cornice(-2.9, -2.9, 2.9, 2.9, 6.4, .25, .15, "marble", CREAM, False)
    m.cornice(-2.9, -2.9, 2.9, 2.9, 11.0, .45, .40)
    for s in range(4):
        with m.at(0, 0, 0, s * 90):
            merlons(m, -3.2, 3.2, 3.1, 11.45, .4)
            m.window(0, 3.2, 2.9, 0, .5, 1.3, "frame")
            m.window(-1.1, 7.8, 2.9, 0, .5, 1.3, "frame")
            m.window(1.1, 7.8, 2.9, 0, .5, 1.3, "frame")
    m.door(0, 1.2, 2.92, 0, 1.2, 2.1, step=False)
    m.steps(0, 3.2, 1.8, 4, .3, .28)
    for x in (-1.6, 1.6):
        for z in (-1.6, 1.6):
            m.cyl(x, 11.45, z, .14, 2.3, 6, "timber", WOOD)
    m.hip_roof(-1.7, -1.7, 1.7, 1.7, 13.75, 1.3, .5)
    m.brazier(0, 0, 11.45, .9)
    m.flag(0, 14.9, 0, 2.4)


@b("bridge", 1, 1)
def f(m):
    """Brueckensegment, Fahrtrichtung z; Fahrbahn auf y=0."""
    with m.at(0, 0, 0, 90):
        for s in (-1, 1):
            with m.at(0, -4.6, s * 1.75):
                m.arch_wall(4.0, 4.55, [(0, 2.8, 2.3, 0)], .3, "ashlar", WHITE, 0, 8, sides=False, back=False, top=False, trim=("marble", CREAM, .22, .04)) if s > 0 else None
        with m.at(0, -4.6, -1.75, 180):
            m.arch_wall(4.0, 4.55, [(0, 2.8, 2.3, 0)], .3, "ashlar", WHITE, 0, 8, sides=False, back=False, top=False, trim=("marble", CREAM, .22, .04))
        an = np.linspace(0, math.pi, 9)
        p = [(1.4 * math.cos(a), -2.3 + 1.4 * math.sin(a)) for a in an]
        for (x0, y0), (x1, y1) in zip(p[:-1], p[1:]):
            m.quad((x0, y0, -1.75), (x0, y0, 1.75), (x1, y1, 1.75), (x1, y1, -1.75), "brick", (.9, .86, .8))
        for s in (-1, 1):
            m.quad(*(((s * 1.4, -4.6, 1.75), (s * 1.4, -4.6, -1.75), (s * 1.4, -2.3, -1.75), (s * 1.4, -2.3, 1.75)) if s < 0 else
                     ((s * 1.4, -4.6, -1.75), (s * 1.4, -4.6, 1.75), (s * 1.4, -2.3, 1.75), (s * 1.4, -2.3, -1.75))), "ashlar", (.9, .87, .82))
            # Eisbrecher
            m.box(s * 2.0 - .6 if s > 0 else -2.0, -4.9, 1.9, 2.0 if s > 0 else s * 2.0 + .6, -1.6, 2.5, "ashlar", WHITE, faces="NSEWT")
            m.box(s * 2.0 - .6 if s > 0 else -2.0, -4.9, -2.5, 2.0 if s > 0 else s * 2.0 + .6, -1.6, -1.9, "ashlar", WHITE, faces="NSEWT")
    m.quad((-1.9, .06, 2.0), (1.9, .06, 2.0), (1.9, .06, -2.0), (-1.9, .06, -2.0), "paving", WHITE)
    for s in (-1, 1):
        a, c = sorted((s * 2.05, s * 1.72))
        m.box(a, -.35, -2.0, c, .95, 2.0, "ashlar", WHITE, faces="EWT")
        m.box(a - .05, .95, -2.0, c + .05, 1.08, 2.0, "marble", CREAM, faces="EWTB")


# ========================================================= LANDWIRTSCHAFT
F_CROP = 7


def field(m, x0, z0, x1, z1, col=(1.0, .82, .42), h=.75, cards=None, step=1.5, flag=F_CROP, y=.08, cc=WHITE):
    """Dicht bewachsenes Feld: Deckflaeche plus Randhalme."""
    m.ground(x0 - .25, z0 - .25, x1 + .25, z1 + .25, "dirt", (.72, .60, .48), y)
    if h > 0:
        m.box(x0, y, z0, x1, y + h, z1, "crop", col, flag, seg=2.4)
    if cards:
        n = max(2, int((x1 - x0) / step))
        k = max(2, int((z1 - z0) / step))
        for a in range(n + 1):
            xx = x0 + (x1 - x0) * a / n
            for zz, an in ((z1 + .02, 0), (z0 - .02, 180)):
                m.card((xx, y, zz), step * 1.1, h * 1.42, cards, an, 0, cc, .3, ao=.9)
        for a in range(k + 1):
            zz = z0 + (z1 - z0) * a / k
            for xx, an in ((x1 + .02, 90), (x0 - .02, 270)):
                m.card((xx, y, zz), step * 1.1, h * 1.42, cards, an, 0, cc, .3, ao=.9)
        for a in range(int((x1 - x0) * (z1 - z0) / 7)):
            m.card((m.rng.uniform(x0 + .5, x1 - .5), y + h * .35, m.rng.uniform(z0 + .5, z1 - .5)), 1.5, h * 1.15, cards, m.rng.uniform(0, 180), 0, cc, .3)


def farmhouse(m, x, z, ry=0, w=6.4, d=4.6, h=3.0, col=CREAM, thatch=False, barn=True):
    with m.at(x, 0, z, ry):
        house(m, -w / 2, -d / 2, w / 2, d / 2, h, 1, "x", 1.6, col, POMPEI if not thatch else None, wn=3, roof="thatch" if thatch else "roof", shutter=(.55, .38, .26))
        if barn:
            m.box(w / 2, 0, -d / 2 + .3, w / 2 + 3.0, h * .78, d / 2 - .3, "planks", WOOD, faces="NE")
            m.shed_roof(w / 2, -d / 2 + .3, w / 2 + 3.0, d / 2 - .3, h * .78, h * .98, "E", .3, "thatch" if thatch else "roof")
            for q in (-1, 1):
                m.cyl(w / 2 + 2.9, 0, q * (d / 2 - .4), .09, h * .78, 6, "timber", WOOD)


@b("grain_farm", 6, 6)
def f(m):
    m.plot(24, 24, "dirt", (.98, .93, .85))
    farmhouse(m, -7.2, 8.0, 0)
    for z0, z1 in ((-11.2, -6.4), (-5.4, -.6)):
        field(m, -11.0, z0, -.8, z1, cards="wheat")
        field(m, .8, z0, 11.0, z1, cards="wheat2")
    field(m, 2.6, .6, 11.0, 6.4, cards="wheat")
    m.cart(.2, 8.4, 70, load="hay")
    for x, z in ((3.6, 9.0), (5.4, 9.6), (4.7, 8.0)):
        m.lathe([(.85, 0), (.78, .7), (0, 1.9)], 10, "thatch", (1.0, .95, .8), True, x=x, z=z)
    for k in range(4):
        m.sack(-1.8 + .45 * k, 6.0)
    m.tree(9.8, 9.6, "oak", 6.0)


@b("vegetable_farm", 4, 5)
def f(m):
    m.plot(16, 20, "dirt", (.95, .88, .78))
    farmhouse(m, -3.6, 7.0, 0, 5.6, 4.0, 2.8, SAND, True, False)
    for r in range(3):
        for c in range(2):
            x0, z0 = -7.2 + c * 7.4, -9.2 + r * 4.7
            m.box(x0, .05, z0, x0 + 6.8, .28, z0 + 4.1, "dirt", (.60, .47, .36), seg=3)
            kind = ("leafveg", "herbs", "leafveg", "leafveg", "bush", "leafveg")[r * 2 + c]
            cc = ((1, 1, 1), (.8, 1, .7), (1.0, .7, .75), (1, 1, .8), (1, 1, 1), (.9, 1, .8))[r * 2 + c]
            for a in range(7):
                for q in range(4):
                    px, pz = x0 + .55 + a * .95, z0 + .55 + q * 1.0
                    if kind == "leafveg":
                        m.card((px, .34, pz), .85, .85, kind, m.rng.uniform(0, 90), -78, cc, .02, base=False, ao=1)
                    else:
                        m.tuft(px, pz, kind, .8, .6, .25, 2, cc)
    m.basket(1.0, 6.2, 0, .4, .4, (.80, .42, .16))
    m.basket(2.0, 6.6, 0, .4, .4, (.42, .58, .20))
    m.basket(1.6, 5.6, 0, .4, .4, (.66, .18, .14))
    m.cart(5.2, 7.2, 15)
    m.lathe([(.6, 0), (.6, .8), (.45, .8)], 10, "rubble", WHITE, x=6.6, z=5.4)
    m.disc(6.6, .7, 5.4, .46, 10, "water", WHITE, F_WATER)


@b("olive_grove", 6, 6)
def f(m):
    m.plot(24, 24, "dirt", (1.0, .95, .84))
    farmhouse(m, -7.0, 8.4, 0, 5.8, 4.2, 2.9, OCHRE, False, False)
    for r in range(4):
        for c in range(4):
            x, z = -9.0 + c * 6.0, -9.6 + r * 4.7
            if r == 3 and c < 2:
                continue
            m.tree(x + m.rng.uniform(-.4, .4), z + m.rng.uniform(-.4, .4), "olive", m.rng.uniform(3.9, 4.9), dens=.9)
            m.lathe([(1.2, .02), (1.0, .16), (0, .18)], 9, "dirt", (.78, .66, .54), x=x, z=z)
    m.basket(-1.6, 8.0, 0, .45, .5, (.30, .30, .18))
    m.basket(-.6, 8.6, 0, .45, .5, (.36, .42, .20))
    for k in range(4):
        m.jar(1.0 + k * 1.1, 9.8, 0, .46, .95)
    m.wall_line([(-11.4, 11.4), (-11.4, -11.4), (11.4, -11.4)], .8, .5, "rubble", WHITE, False)


@b("vineyard", 6, 6)
def f(m):
    m.plot(24, 24, "dirt", (.96, .88, .76))
    farmhouse(m, -6.6, 8.4, 0, 6.2, 4.4, 3.1, TERRA, False, True)
    for r in range(8):
        z = -10.6 + r * 2.1
        x1 = 11.0
        for k in range(8):
            x = -10.6 + k * (x1 + 10.6) / 7
            m.cbox(x, 0, z, .10, 1.5, .10, "timber", WOOD, faces="NSEW", seg=9)
        m.beam((-10.6, 1.35, z), (x1, 1.35, z), .05, .05, "timber", WOOD)
        for k in range(14):
            x = -10.0 + k * 1.53
            m.card((x, .30, z + .08), 1.75, 1.35, "vine", 0, 0, WHITE, .12, ao=.95, flip=bool(k & 1))
            m.card((x + .4, .30, z - .08), 1.75, 1.30, "vine", 180, 0, (.92, .95, .9), .12, ao=.9)
    m.basket(1.0, 7.2, 0, .5, .5, (.36, .16, .36))
    m.basket(2.2, 7.6, 0, .5, .5, (.42, .20, .40))
    for k in range(5):
        m.amphora(5.0 + k * .6, 9.6)
    m.cart(8.6, 9.0, 100, load="amphora")


@b("orchard", 6, 6)
def f(m):
    m.plot(24, 24, "hedge", (1.05, 1.12, .82), side=("dirt", WHITE))
    farmhouse(m, 6.6, 8.4, 0, 5.8, 4.2, 2.9, CREAM, False, False)
    for r in range(4):
        for c in range(4):
            x, z = -9.0 + c * 6.0, -9.4 + r * 4.9
            if r == 3 and c > 1:
                continue
            m.tree(x, z, "fig", m.rng.uniform(3.7, 4.6), dens=.95)
    for k in range(4):
        m.basket(.6 + (k % 2) * 1.0, 7.4 + (k // 2) * 1.0, 0, .42, .44, (.40, .22, .34) if k % 2 else (.55, .62, .22))
    m.beam((-2.6, 0, 4.2), (-2.0, 3.0, 5.2), .08)
    m.beam((-2.1, 0, 4.2), (-1.5, 3.0, 5.2), .08)
    m.fence([(-11.5, 11.5), (-11.5, -11.5), (11.5, -11.5), (11.5, 11.5)], .9, 2.4)


@b("flax_farm", 5, 6)
def f(m):
    m.plot(20, 24, "dirt", (.98, .93, .85))
    farmhouse(m, -4.8, 8.6, 0, 5.8, 4.2, 2.9, SAND, True, False)
    for z0, z1 in ((-11.2, -6.6), (-5.6, -1.0), (0, 4.4)):
        field(m, -9.2, z0, 9.2, z1, (.50, .62, .44), .6, "herbs", 1.4, 0, cc=(.62, .80, .92))
    for k in range(3):
        with m.at(3.0 + k * 2.4, 0, 8.4):
            for a in range(4):
                an = a / 4 * 6.283
                m.beam((math.cos(an) * .7, 0, math.sin(an) * .7), (0, 1.8, 0), .35, .2, "thatch", (.85, .85, .7))
    m.crate(1.0, 9.6)


@b("herb_garden", 4, 4)
def f(m):
    m.plot(16, 16, "slabs", SAND)
    house(m, -7.0, 2.2, -1.4, 6.6, 3.0, 1, "x", 1.4, (.90, .95, .82), GREENP, shutter=GREENP, wn=3)
    for r in range(3):
        for c in range(3):
            if r == 2 and c == 0:
                continue
            x, z = -4.9 + c * 4.9, -5.2 + r * 4.3
            m.box(x - 2.0, 0, z - 1.7, x + 2.0, .4, z + 1.7, "rubble", WHITE, faces="NSEW", seg=5)
            m.quad((x - 1.9, .38, z + 1.6), (x + 1.9, .38, z + 1.6), (x + 1.9, .38, z - 1.6), (x - 1.9, .38, z - 1.6), "dirt", (.6, .48, .38))
            kd = ("herbs", "flowers", "bush")[(r + c) % 3]
            for a in range(4):
                for q in range(3):
                    m.tuft(x - 1.4 + a * .93, z - 1.1 + q * 1.1, kd, 1.1, .85, .36, 2)
    m.statue(0, 6.2, 0, 1.2)
    m.jar(2.0, 6.6, 0, .4, .8)
    m.jar(2.9, 6.5, 0, .34, .7)


def pasture(m, w, d, kind, n, box, col=(.98, 1.05, .78)):
    x0, z0, x1, z1 = box
    m.ground(x0, z0, x1, z1, "hedge", col, .10, 3.0)
    m.fence([(x0, z1), (x0, z0), (x1, z0), (x1, z1), (x0, z1)], 1.0, 2.2)
    for k in range(n):
        for _ in range(8):
            x, z = m.rng.uniform(x0 + 1.4, x1 - 1.4), m.rng.uniform(z0 + 1.4, z1 - 1.4)
            break
        animal(m, x0 + 1.6 + (x1 - x0 - 3.2) * ((k * .618) % 1), z0 + 1.6 + (z1 - z0 - 3.2) * ((k + .5) / n), kind, y=.1)


def farm_animals(name, w, d, kind, n, thatch=False, col=CREAM):
    @b(name, w, d)
    def f(m):
        W, D = w * 4, d * 4
        m.plot(W, D, "dirt", (.98, .93, .85))
        farmhouse(m, -W / 2 + 4.4, D / 2 - 3.4, 0, 6.0, 4.2, 2.9, col, thatch, False)
        pasture(m, W, D, kind, n, (-W / 2 + .7, -D / 2 + .7, W / 2 - .7, D / 2 - 7.2))
        x = W / 2 - 4.2
        z = D / 2 - 3.6
        m.box(x - 3.0, 0, z - 1.9, x + 3.0, 2.5, z - 1.7, "planks", WOOD, faces="NSEW")
        m.box(x - 3.0, 0, z - 1.9, x - 2.8, 2.5, z + 1.6, "planks", WOOD, faces="NSEW")
        m.box(x + 2.8, 0, z - 1.9, x + 3.0, 2.5, z + 1.6, "planks", WOOD, faces="NSEW")
        m.cyl(x, 0, z + 1.5, .1, 2.5, 6, "timber", WOOD)
        m.shed_roof(x - 3.0, z - 1.9, x + 3.0, z + 1.8, 2.4, 3.2, "S", .4, "thatch")
        m.sphere(x - 1.5, .1, z - .4, .9, 9, 4, "thatch", WHITE, sy=.7)
        m.box(x + .3, 0, z - .6, x + 2.4, .5, z, "timber", DWOOD, seg=9)
        m.quad((x + .4, .44, z - .1), (x + 2.3, .44, z - .1), (x + 2.3, .44, z - .5), (x + .4, .44, z - .5), "water", WHITE, F_WATER)
        if kind == "sheep":
            for k in range(3):
                m.sack(x - 2.2 + k * .6, z + 2.5, 0, 1.1, (.93, .90, .84))
        elif kind == "goat":
            for k in range(3):
                m.jar(x - 2.0 + k * .8, z + 2.5, 0, .3, .6, fill=(.96, .95, .92))
        elif kind == "cow":
            for k in range(2):
                m.beam((x - 2.0 + k * 1.8, 0, z + 2.5), (x - 2.0 + k * 1.8, 1.9, z + 2.5), .1)
                m.quad((x - 2.6 + k * 1.8, .5, z + 2.56), (x - 1.4 + k * 1.8, .5, z + 2.56), (x - 1.5 + k * 1.8, 1.8, z + 2.56), (x - 2.5 + k * 1.8, 1.8, z + 2.56), "cloth", (.62, .42, .28))
        m.tree(-W / 2 + 1.6, D / 2 - 7.8, "oak", 5.2)


farm_animals("sheep_farm", 6, 6, "sheep", 12, False, CREAM)
farm_animals("goat_farm", 5, 5, "goat", 8, True, SAND)
farm_animals("cattle_farm", 6, 6, "cow", 8, False, OCHRE)
farm_animals("horse_farm", 6, 6, "horse", 6, False, TERRA)


@b("pig_farm", 5, 5)
def f(m):
    m.plot(20, 20, "dirt", (.96, .88, .78))
    farmhouse(m, -5.0, 6.6, 0, 6.0, 4.2, 2.9, OCHRE, True, False)
    for r in range(2):
        for c in range(2):
            x0, z0 = -9.2 + c * 9.4, -9.2 + r * 6.6
            m.ground(x0, z0, x0 + 9.0, z0 + 6.0, "dirt", (.58, .44, .33), .10)
            m.wall_line([(x0, z0), (x0 + 9.0, z0), (x0 + 9.0, z0 + 6.0), (x0, z0 + 6.0), (x0, z0)], .9, .25, "rubble", WHITE, False)
            m.box(x0 + .2, 0, z0 + .2, x0 + 3.4, 1.7, z0 + .4, "planks", WOOD)
            m.shed_roof(x0 + .2, z0 + .2, x0 + 3.4, z0 + 2.8, 1.4, 1.9, "S", .2, "thatch")
            for k in range(3):
                animal(m, x0 + 4.2 + (k % 2) * 2.4, z0 + 1.6 + k * 1.3, "pig", y=.1)
    m.box(1.0, 0, 5.8, 4.0, .5, 6.5, "timber", DWOOD, seg=9)
    m.cart(6.4, 7.4, 30, load="sacks")


@b("apiary", 4, 4)
def f(m):
    m.plot(16, 16, "hedge", (1.02, 1.1, .8), side=("dirt", WHITE))
    house(m, -7.0, 2.6, -2.0, 6.8, 2.8, 1, "x", 1.4, (1.0, .90, .62), None, shutter=OCHRE, wn=3, roof="thatch")
    for r in range(2):
        z = -4.8 + r * 3.6
        m.box(-6.4, 0, z - .5, 6.4, .7, z + .5, "planks", WOOD, faces="NSEWT", seg=5)
        for k in range(8):
            x = -5.6 + k * 1.6
            with m.at(x, .7, z):
                m.lathe([(.46, 0), (.50, .25), (.44, .52), (.28, .78), (.08, .90)], 10, "thatch", (1.0, .92, .72), True)
                m.cbox(0, .08, .47, .2, .14, .06, "plaster", DARK, seg=9)
    for k in range(16):
        m.tuft(m.rng.uniform(-6.6, 6.8), m.rng.uniform(.2, 1.6) if k % 2 else m.rng.uniform(-7.2, -6.2), "flowers", 1.3, .9, 0, 2)
    for k in range(6):
        m.tuft(m.rng.uniform(1, 7), m.rng.uniform(3.0, 7.0), "flowers", 1.4, 1.0, 0, 2)
    m.jar(-1.2, 5.6, 0, .35, .7, fill=(.92, .62, .16))
    m.jar(-.4, 5.9, 0, .35, .7, fill=(.92, .62, .16))
    m.tree(5.6, 5.6, "laurel", 4.2)


def coast_base(m, w, d, land=.5, col=(1.0, .96, .88)):
    """Uferhaelfte -z (Land), +z Wasser."""
    W, D = w * 2 - .3, d * 2 - .3
    zl = -D + 2 * D * land
    m.box(-W, -4.5, -D, W, .5, zl, "rubble", WHITE, faces="NSEW", seg=5)
    m.quad((-W, .5, zl), (W, .5, zl), (W, .5, -D), (-W, .5, -D), "dirt", col)
    return zl


def jetty(m, x, z0, z1, w=2.0, y=.75):
    m.box(x - w / 2, y - .12, z0, x + w / 2, y, z1, "planks", (.86, .80, .72), faces="SEWTB", seg=4)
    n = max(2, int((z1 - z0) / 2.0) + 1)
    for k in range(n):
        for s in (-1, 1):
            m.cyl(x + s * w / 2, -4.5, z0 + .3 + (z1 - z0 - .5) * k / (n - 1), .13, 5.6, 6, "timber", DWOOD)


def rowboat(m, x, z, ry=0, y=-.12, s=1.0, col=(.72, .58, .44)):
    with m.at(x, y, z, ry, s):
        prof = [(-2.0, .06, .62), (-1.3, .52, .44), (0, .72, .38), (1.3, .52, .46), (2.0, .06, .72)]
        for (z0, w0, h0), (z1, w1, h1) in zip(prof[:-1], prof[1:]):
            for sg in (-1, 1):
                a, c, d, e = (0, -.18, z0), (0, -.18, z1), (sg * w1, h1, z1), (sg * w0, h0, z0)
                m.quad(*((a, c, d, e) if sg < 0 else (c, a, e, d)), "planks", col, seg=9)
                m.quad(*((c, a, e, d) if sg < 0 else (a, c, d, e)), "planks", [q * .8 for q in col], seg=9)
        for zz in (-.7, .5):
            m.box(-.6, .18, zz - .12, .6, .24, zz + .12, "planks", col, seg=9)
        m.beam((.5, .3, -.2), (1.8, .05, .6), .05)
        m.beam((-.5, .3, -.2), (-1.8, .05, .6), .05)


@b("fishery", 3, 3)
def f(m):
    zl = coast_base(m, 3, 3, .5)
    with m.at(0, .5, 0):
        house(m, -5.0, -5.4, 0, -1.4, 2.7, 1, "x", 1.4, SAND, None, "planks", 0, "S", BLUE, 3, "thatch")
        # Netze trocknen
        for k in range(3):
            m.cyl(1.4 + k * 1.8, 0, -3.4, .07, 2.1, 6, "timber", WOOD)
        for k in range(2):
            m.quad((1.4 + k * 1.8, .5, -3.38), (3.2 + k * 1.8, .5, -3.38), (3.2 + k * 1.8, 2.0, -3.38), (1.4 + k * 1.8, 2.0, -3.38), "cloth", (.55, .60, .55), F_CLOTH)
            m.quad((3.2 + k * 1.8, .5, -3.42), (1.4 + k * 1.8, .5, -3.42), (1.4 + k * 1.8, 2.0, -3.42), (3.2 + k * 1.8, 2.0, -3.42), "cloth", (.55, .60, .55), F_CLOTH)
        m.basket(1.6, -1.2, 0, .4, .4, (.66, .74, .80))
        m.basket(2.6, -1.0, 0, .4, .4, (.66, .74, .80))
        m.amphora(4.8, -1.2)
        m.amphora(4.3, -1.0)
        m.table(3.8, -5.0, 0)
    jetty(m, 2.4, zl - .4, 5.6)
    rowboat(m, 4.7, 3.2, 8)
    rowboat(m, -.6, 3.6, -14, col=(.45, .52, .60))
    rowboat(m, -3.8, 1.4, 60, .1, .9)


@b("murex_fishery", 3, 3)
def f(m):
    zl = coast_base(m, 3, 3, .5)
    with m.at(0, .5, 0):
        house(m, .2, -5.4, 5.2, -1.6, 2.8, 1, "x", 1.4, (.86, .74, .84), PURPLE, shutter=PURPLE, wn=3)
        for k in range(3):
            m.jar(-4.6 + k * 1.5, -4.4, 0, .62, .9, fill=(.36, .10, .30))
            m.jar(-4.6 + k * 1.5, -2.8, 0, .62, .9, fill=(.50, .16, .42))
        m.sphere(-3.2, -.05, -1.0, .9, 9, 4, "rubble", (.92, .84, .86), sy=.45)
        m.basket(-1.2, -1.2, 0, .4, .4, (.62, .44, .56))
    jetty(m, -2.4, zl - .4, 5.6)
    rowboat(m, -4.7, 3.4, -6, col=(.50, .34, .48))
    for k in range(4):
        m.cyl(1.2 + k * 1.2, -4, 2.0 + (k % 2) * 1.2, .08, 4.9, 6, "timber", DWOOD)
    m.quad((1.2, .4, 2.0), (4.8, .4, 3.2), (4.8, -.3, 3.2), (1.2, -.3, 2.0), "cloth", (.5, .5, .45))


@b("saltworks", 5, 5)
def f(m):
    m.box(-9.7, -4, -9.7, 9.7, .35, 9.7, "rubble", WHITE, faces="NSEW", seg=5)
    m.quad((-9.7, .35, 9.7), (9.7, .35, 9.7), (9.7, .35, -9.7), (-9.7, .35, -9.7), "dirt", (1.0, .96, .88))
    with m.at(0, .35, 0):
        for r in range(3):
            for c in range(3):
                if r == 0 and c == 0:
                    continue
                x, z = -6.4 + c * 6.4, -6.2 + r * 6.2
                for s in (-1, 1):
                    m.box(x + s * 2.75 - .15, 0, z - 2.7, x + s * 2.75 + .15, .28, z + 2.7, "timber", WOOD, seg=6)
                    m.box(x - 2.9, 0, z + s * 2.6 - .15, x + 2.9, .28, z + s * 2.6 + .15, "timber", WOOD, seg=6)
                if (r + c) % 3 == 0:
                    m.quad((x - 2.6, .12, z + 2.45), (x + 2.6, .12, z + 2.45), (x + 2.6, .12, z - 2.45), (x - 2.6, .12, z - 2.45), "plaster", (.98, .97, .98))
                    for k in range(3):
                        m.lathe([(.75, .1), (0, .95)], 9, "plaster", (1, 1, 1), x=x - 1.4 + k * 1.4, z=z + m.rng.uniform(-1, 1))
                else:
                    m.quad((x - 2.6, .14, z + 2.45), (x + 2.6, .14, z + 2.45), (x + 2.6, .14, z - 2.45), (x - 2.6, .14, z - 2.45), "water", WHITE, F_WATER)
        house(m, -9.2, -9.2, -4.2, -5.0, 2.7, 1, "x", 1.3, WHITE, None, shutter=BLUE, wn=2)
        for k in range(4):
            m.sack(-8.4 + k * .6, -3.6, 0, 1, (.95, .94, .92))
        m.cart(-4.6, -2.9, 90, load="sacks")


# ============================================================== ROHSTOFFE
def hut(m, x, z, w=4.4, d=3.6, h=2.6, ry=0, layer="planks", col=WOOD, roof="thatch", flag=0, door="S"):
    with m.at(x, 0, z, ry):
        house(m, -w / 2, -d / 2, w / 2, d / 2, h, 1, "x", 1.3, col, None, layer, flag, door, (.5, .4, .3), 2 if w < 5 else 3, roof, wstyle="bars", skipw=("N",))


@b("lumberjack", 3, 3)
def f(m):
    m.plot(12, 12, "dirt")
    hut(m, -2.8, -3.4, 5.0, 4.0)
    m.logs(3.4, -3.4, 90, 5, 4.2, .24)
    m.logs(3.6, 1.6, 90, 3, 3.4, .22)
    m.cyl(-1.2, 0, 1.6, .42, .55, 9, "timber", WOOD)
    m.beam((-1.2, .5, 1.6), (-1.7, 1.25, 1.9), .06)
    m.cbox(-1.22, .55, 1.62, .10, .22, .34, "metal", IRON)
    m.planks_stack(-3.8, 3.8, 0)
    for k in range(9):
        a = m.rng.uniform(0, 6.28)
        with m.at(-1.2 + math.cos(a) * 1.1, .1, 1.6 + math.sin(a) * 1.0, m.rng.uniform(0, 360)):
            m.cbox(0, 0, 0, .5, .14, .16, "timber", WOOD, seg=9)
    m.tree(4.6, 4.8, "pine", 6.0)
    m.cyl(-4.9, 0, .8, .38, .35, 8, "timber", WOOD)


@b("resin_camp", 3, 3)
def f(m):
    m.plot(12, 12, "dirt")
    hut(m, -2.8, -3.6, 4.6, 3.6)
    for x, z in ((3.6, -3.8), (4.4, .2), (3.2, 4.2), (-4.4, 4.4)):
        m.tree(x, z, "pine", 6.6)
        m.cbox(x, .9, z + .28, .22, .5, .08, "plaster", (.95, .72, .35))
        m.lathe([(.12, .72), (.18, .92)], 8, "terracotta", WHITE, x=x, z=z + .38)
    for k in range(4):
        m.jar(-.4 + (k % 2) * .95, 1.2 + (k // 2) * .95, 0, .42, .85, fill=(.55, .30, .08))
    m.brazier(-2.6, 1.8, 0, .8)
    m.lathe([(.5, .8), (.55, 1.25), (.45, 1.25)], 10, "metal", IRON, x=-2.6, z=1.8)


def quarry(name, layer, col, bcol):
    @b(name, 5, 5)
    def f(m):
        m.plot(20, 20, "dirt", (1.0, .97, .90))
        # terrassierte Abbauwand
        for k, (z0, z1, h) in enumerate(((-9.6, -6.6, 7.4), (-6.6, -3.6, 4.8), (-3.6, -1.2, 2.3))):
            n = 5
            for q in range(n):
                xa, xb = -9.4 + 18.8 * q / n, -9.4 + 18.8 * (q + 1) / n
                hh = h + m.rng.uniform(-.7, .6)
                m.box(xa, 0, z0, xb, hh, z1 + m.rng.uniform(-.5, .5), layer, [c * m.rng.uniform(.9, 1.0) for c in col], faces="NSEWT", seg=2.6)
        for q in range(6):
            m.rock(-9.0 + q * 3.6, 6.6, -9.4, 1.6, col, "rubble" if name == "stone_quarry" else "marble", .6)
        m.blocks(5.4, 1.8, 6, 1.0, layer, bcol, spread=2.4)
        m.blocks(-1.0, 3.0, 4, .9, layer, bcol, spread=1.6)
        crane(m, -5.2, 2.4, 180, 0, 7.0, 3.8)
        hut(m, -6.0, 7.2, 5.0, 3.6, 2.6)
        for k in range(3):
            with m.at(3.4, 0, 6.6 + k * 1.05):
                m.cbox(0, 0, 0, 2.8, .85, .9, layer, bcol, seg=3)
        m.cbox(3.4, .85, 7.1, 2.6, .8, .9, layer, bcol)
        m.cart(7.6, 7.4, 15)
        m.cbox(7.6, .66, 7.4, .8, .5, 1.1, layer, bcol)
        for s in (0, 1):
            m.beam((1.2 + s * .5, 0, -.8), (1.2 + s * .5, 4.6, -3.0), .08)
        for k in range(8):
            y = .4 + k * .55
            m.beam((1.2, y, -.8 - y * .478), (1.7, y, -.8 - y * .478), .05)


quarry("stone_quarry", "marble", (.72, .67, .58), (.86, .81, .72))
quarry("marble_quarry", "marble", (.95, .94, .92), WHITE)


@b("clay_pit", 4, 4)
def f(m):
    m.plot(16, 16, "dirt", (1.0, .80, .64))
    # Grubenrand
    for k in range(14):
        a = k / 14 * 6.283
        m.rock(1.2 + math.cos(a) * 4.6, .05, -1.6 + math.sin(a) * 3.8, m.rng.uniform(.9, 1.35), (.86, .55, .38), "dirt", .55, 7, 4)
    m.disc(1.2, .16, -1.6, 4.4, 18, "dirt", (.70, .40, .26))
    m.disc(2.2, .20, -2.0, 2.2, 14, "water", WHITE, F_WATER)
    hut(m, -5.2, 5.2, 4.6, 3.6)
    for k in range(6):
        m.basket(-.6 + (k % 3) * 1.0, 4.4 + (k // 3) * 1.0, 0, .42, .4, (.72, .42, .28))
    m.lathe([(1.4, 0), (.9, .8), (0, 1.1)], 10, "dirt", (.90, .56, .38), True, x=5.4, z=5.0)
    m.lathe([(1.1, 0), (.7, .6), (0, .85)], 10, "dirt", (.86, .52, .36), True, x=3.6, z=6.0)
    m.cart(-6.2, .6, 0)
    m.beam((-1.6, .1, .6), (1.2, .1, -1.2), .5, .06, "planks")


@b("sand_pit", 3, 4)
def f(m):
    m.plot(12, 16, "dirt", (1.0, .96, .80))
    sc = (1.0, .92, .68)
    for x, z, r, h in ((-1.8, -4.4, 3.0, 2.2), (2.6, -5.0, 2.4, 1.7), (1.2, -1.6, 2.2, 1.3), (-3.6, -.6, 1.6, 1.0)):
        m.lathe([(r, 0), (r * .62, h * .55), (r * .2, h * .95), (0, h)], 14, "dirt", sc, True, x=x, z=z)
    hut(m, 2.8, 5.0, 4.4, 3.6)
    for s in (-1, 1):
        m.beam((-3.6 + s * .8, 0, 3.4), (-3.6 + s * .8, 1.8, 2.4), .08)
    m.quad((-4.5, .2, 3.4), (-2.7, .2, 3.4), (-2.7, 1.8, 2.4), (-4.5, 1.8, 2.4), "cloth", (.62, .55, .45))
    m.cart(-3.4, 5.6, 35, load="sacks")
    m.basket(-1.2, 3.6, 0, .4, .4, (.95, .85, .6))


def mine(name, ore, ocol, glow=False):
    @b(name, 4, 4)
    def f(m):
        m.plot(16, 16, "dirt", (.96, .92, .86))
        rc = (.88, .86, .82)
        for x, y, z, r in ((-3.6, .6, -5.0, 3.6), (0, 1.6, -5.8, 4.2), (3.8, .5, -5.0, 3.5), (-6.0, .2, -2.8, 2.0), (6.2, .2, -2.6, 2.0), (0, 4.0, -5.4, 2.6)):
            m.rock(x, y, z, r, rc, "rubble", .85, 9, 6)
        # Stollenportal
        m.box(-1.5, 0, -2.6, 1.5, 3.0, -1.4, "plaster", (.05, .045, .04), faces="S")
        for s in (-1, 1):
            m.cbox(s * 1.6, 0, -1.2, .42, 3.1, .42, "timber", WOOD)
            m.cbox(s * 1.6, 0, .2, .36, 2.8, .36, "timber", WOOD)
            m.beam((s * 1.6, 2.7, .2), (s * 1.6, 3.1, -1.2), .26)
        m.cbox(0, 3.0, -1.2, 4.2, .45, .5, "timber", WOOD)
        m.cbox(0, 2.75, .2, 3.9, .36, .4, "timber", WOOD)
        m.quad((-1.9, 2.95, .4), (1.9, 2.95, .4), (1.9, 3.4, -1.3), (-1.9, 3.4, -1.3), "planks", (.8, .75, .68))
        # Erzhaufen
        for k in range(7):
            a = m.rng.uniform(0, 6.28)
            m.rock(4.6 + math.cos(a) * 1.1, .25, 2.4 + math.sin(a) * 1.0, m.rng.uniform(.45, .85), ocol, "metal" if ore in ("gold",) else "rubble", .8, 6, 4)
        m.rock(4.6, .8, 2.4, .9, ocol, "rubble", .8, 7, 4)
        m.cart(0, 2.4, 0)
        for k in range(4):
            m.rock(-.25 + (k % 2) * .5, .85, 2.0 + (k // 2) * .7, .32, ocol, "rubble", .8, 6, 4)
        hut(m, -4.4, 5.2, 4.8, 3.6, 2.6, 0, "planks", WOOD, "roof")
        # Haspel
        for s in (-1, 1):
            m.beam((4.6 + s * 1.0, 0, 6.2), (4.6 + s * 1.0, 1.7, 5.6), .12)
            m.beam((4.6 + s * 1.0, 0, 5.0), (4.6 + s * 1.0, 1.7, 5.6), .12)
        with m.at(4.6, 1.6, 5.6, rz=90):
            m.lathe([(.22, -.95), (.22, .95)], 8, "timber", WOOD)
        m.brazier(-1.9, 1.4, 0, 1.0)
        m.box(-1.0, .06, -1.2, -.8, .14, 6.8, "timber", DWOOD, seg=9)
        m.box(.8, .06, -1.2, 1.0, .14, 6.8, "timber", DWOOD, seg=9)


mine("iron_mine", "iron", (.62, .38, .28))
mine("copper_mine", "copper", (.34, .66, .54))
mine("tin_mine", "tin", (.62, .64, .70))
mine("gold_mine", "gold", (1.0, .80, .34))


@b("charcoal_kiln", 3, 3)
def f(m):
    m.plot(12, 12, "dirt", (.66, .60, .55))
    for x, z, r in ((-2.8, -2.8, 2.3), (2.6, -3.0, 2.0)):
        m.lathe([(r, 0), (r * .93, .9), (r * .62, 1.9), (r * .22, 2.35), (r * .16, 2.3)], 14, "dirt", (.42, .36, .32), True, x=x, z=z)
        m.disc(x, 2.28, z, r * .2, 10, "plaster", (1.0, .38, .10), F_FIRE)
    m.logs(-3.6, 3.4, 90, 4, 3.0, .18)
    m.logs(-.4, 3.8, 90, 3, 2.6, .18)
    for k in range(5):
        m.rock(3.4 + m.rng.uniform(-.8, .8), .2, 2.6 + m.rng.uniform(-.8, .8), .5, (.16, .15, .15), "rubble", .6, 6, 4)
    m.sack(1.8, 4.9, 0, 1.0, (.34, .30, .28))
    m.sack(2.4, 5.0, 0, 1.0, (.34, .30, .28))
    m.shed_roof(-5.2, .2, -1.0, 1.4, 2.0, 2.4, "S", .3, "thatch") if False else None
