"""Werkstaetten, oeffentliche Bauten, Monumente, Militaer und Zierbauten."""
import math

import numpy as np

from buildings_a import *
from buildings_a import REG, b


# ============================================================ WERKSTAETTEN
def shop(m, w, d, bx=(-.46, -.46, .46, -.02), h=3.2, col=CREAM, dado=POMPEI, layer="plaster", axis="x", rise=1.5, shutter=BLUE,
         ground="slabs", gcol=SAND, flag=F_TINT, floors=1, wn=3, porch=True, wall=True, roof="roof", hip=False):
    """Werkstatt: Haus hinten, offener Arbeitshof vorn; liefert Hofgrenzen."""
    W, D = w * 4, d * 4
    m.plot(W, D, ground, gcol)
    x0, z0, x1, z1 = bx[0] * W, bx[1] * D, bx[2] * W, bx[3] * D
    house(m, x0, z0, x1, z1, h, floors, axis, rise, col, dado, layer, flag, "S", shutter, wn, roof, hip)
    if porch:
        portico(m, x0, z1, x1, z1 + 2.0, 2.3, max(3, int((x1 - x0) / 2.6) + 1), "S", .12, "plain", base=False, wall_y=2.75)
    if wall:
        e, f = W / 2 - .45, D / 2 - .45
        m.wall_line([(-1.5, f), (-e, f), (-e, z1)], 1.1, .28, "rubble", SAND, True)
        m.wall_line([(1.5, f), (e, f), (e, z1)], 1.1, .28, "rubble", SAND, True)
    return x0, z0, x1, z1


def chimney(m, x, z, y0, y1, w=.7, layer="brick"):
    m.cbox(x, y0, z, w, y1 - y0, w, layer, WHITE)
    m.cbox(x, y1, z, w * 1.25, .18, w * 1.25, "ashlar", WHITE)
    m.quad((x - w * .3, y1 + .19, z + w * .3), (x + w * .3, y1 + .19, z + w * .3), (x + w * .3, y1 + .19, z - w * .3), (x - w * .3, y1 + .19, z - w * .3), "plaster", DARK)


def oven(m, x, z, r=1.1, ry=0, h=None, layer="brick"):
    """Kuppelofen mit Feueroeffnung (+z)."""
    with m.at(x, 0, z, ry):
        m.cyl(0, 0, 0, r * 1.12, .5, 14, "rubble", WHITE)
        m.dome(0, .5, 0, r, h or r * .95, 14, 5, layer, WHITE)
        m.cbox(0, .5, r * .86, r * .95, r * .72, r * .35, layer, WHITE)
        m.quad((-r * .30, .56, r * 1.045), (r * .30, .56, r * 1.045), (r * .24, .5 + r * .55, r * 1.045), (-r * .24, .5 + r * .55, r * 1.045), "plaster", (1.0, .45, .14), F_FIRE)
        chimney(m, 0, -r * .5, .5, .5 + r * 1.7, r * .34)


def furnace(m, x, z, r=1.2, h=3.4, ry=0, fire=True, layer="brick"):
    """Schachtofen."""
    with m.at(x, 0, z, ry):
        m.lathe([(r * 1.05, 0), (r, h * .3), (r * .62, h * .85), (r * .66, h), (r * .42, h), (r * .42, h * .92)], 14, layer, WHITE)
        m.disc(0, h * .94, 0, r * .44, 12, "plaster", (1.0, .46, .14) if fire else DARK, F_FIRE if fire else 0)
        m.cbox(0, 0, r * .95, r * .9, r * .95, r * .35, "ashlar", (.8, .76, .7))
        m.quad((-r * .26, .1, r * 1.14), (r * .26, .1, r * 1.14), (r * .22, r * .68, r * 1.14), (-r * .22, r * .68, r * 1.14), "plaster", (1.0, .5, .16), F_FIRE)


def anvil(m, x, z, ry=0):
    with m.at(x, 0, z, ry):
        m.cyl(0, 0, 0, .30, .55, 9, "timber", WOOD)
        m.cbox(0, .55, 0, .26, .16, .36, "metal", IRON)
        m.cbox(0, .71, .05, .30, .14, .66, "metal", IRON)


def rack(m, x, z, ry=0, w=2.0, h=1.7, kind="swords"):
    with m.at(x, 0, z, ry):
        for s in (-1, 1):
            m.beam((s * w / 2, 0, .1), (s * w / 2, h, -.1), .09)
        for y in (h * .4, h * .92):
            m.beam((-w / 2, y, 0), (w / 2, y, 0), .07)
        n = int(w / .38)
        for k in range(n):
            xx = -w / 2 + w * (k + .5) / n
            if kind == "swords":
                m.cbox(xx, h * .30, .08, .07, h * .52, .03, "metal", (.80, .82, .86))
                m.cbox(xx, h * .82, .08, .20, .05, .07, "metal", BRONZE)
                m.cbox(xx, h * .85, .08, .06, .18, .06, "timber", DWOOD)
            elif kind == "spears":
                m.beam((xx, 0, .12), (xx, h * 1.35, -.05), .045)
                m.lathe([(.06, h * 1.35), (0, h * 1.35 + .3)], 5, "metal", (.8, .82, .86), x=xx, z=-.05)
            elif kind == "shields" and k % 2 == 0:
                m.cbox(xx + .15, h * .15, .12, .62, h * .75, .07, "planks", (.80, .16, .12))
                m.sphere(xx + .15, h * .52, .18, .12, 7, 5, "metal", GOLD)
            elif kind == "sausage":
                m.lathe([(.05, h * .45), (.085, h * .55), (.085, h * .80), (.05, h * .90)], 6, "plaster", (.52, .20, .14), True, x=xx, z=.05)
            elif kind == "hides" and k % 2 == 0:
                m.quad((xx - .3, h * .2, .1), (xx + .35, h * .2, .1), (xx + .3, h * .9, .1), (xx - .25, h * .9, .1), "cloth", (.62, .42, .26))
                m.quad((xx + .35, h * .2, .06), (xx - .3, h * .2, .06), (xx - .25, h * .9, .06), (xx + .3, h * .9, .06), "cloth", (.55, .38, .24))
            elif kind == "sandals":
                m.cbox(xx, h * .30, .08, .12, .05, .28, "cloth", (.55, .34, .20))
                m.cbox(xx, h * .72, .08, .12, .05, .28, "cloth", (.62, .40, .24))


def clothesline(m, x, z, ry=0, w=4.0, h=2.2, cols=(WHITE,), n=4, drop=1.4):
    with m.at(x, 0, z, ry):
        for s in (-1, 1):
            m.cyl(s * w / 2, 0, 0, .07, h, 6, "timber", WOOD)
        m.beam((-w / 2, h - .05, 0), (w / 2, h - .05, 0), .04, .04, "cloth", (.8, .7, .5))
        for k in range(n):
            c = cols[k % len(cols)]
            xa, xb = -w / 2 + .15 + (w - .3) * k / n, -w / 2 + .15 + (w - .3) * (k + .88) / n
            m.quad((xa, h - drop, .03), (xb, h - drop, .03), (xb, h - .05, .03), (xa, h - .05, .03), "cloth", c, F_CLOTH, seg=1.0)
            m.quad((xb, h - drop, -.03), (xa, h - drop, -.03), (xa, h - .05, -.03), (xb, h - .05, -.03), "cloth", [q * .85 for q in c], F_CLOTH, seg=1.0)


def loom(m, x, z, ry=0, col=WHITE):
    with m.at(x, 0, z, ry):
        for s in (-1, 1):
            m.beam((s * .8, 0, .2), (s * .8, 2.0, -.2), .10)
        m.beam((-.9, 1.95, -.18), (.9, 1.95, -.18), .11)
        m.beam((-.8, .5, .1), (.8, .5, .1), .08)
        m.quad((-.7, .85, .06), (.7, .85, .06), (.7, 1.9, -.12), (-.7, 1.9, -.12), "cloth", col)
        for k in range(9):
            m.beam((-.65 + k * .16, .25, .08), (-.65 + k * .16, .85, .06), .02, .02, "cloth", (.9, .85, .75))


def vat(m, x, z, r=.8, h=.9, fill=(.4, .1, .3), layer="brick", y=0.0):
    m.lathe([(r, y), (r, y + h), (r * .82, y + h), (r * .82, y + h * .5)], 14, layer, WHITE, x=x, z=z)
    m.disc(x, y + h * .84, z, r * .84, 14, "plaster", fill)


@b("sawmill", 3, 4)
def f(m):
    m.plot(12, 16, "dirt")
    m.box(-5.0, 0, -7.2, 5.0, 3.4, -7.0, "planks", WOOD, faces="NS")
    for x in (-4.9, 0, 4.9):
        for z in (-6.8, -3.6, -.4):
            m.cyl(x, 0, z, .17, 3.4, 7, "timber", WOOD)
    for z in (-6.8, -.4):
        m.beam((-5.1, 3.35, z), (5.1, 3.35, z), .22)
    m.gable_roof(-5.0, -7.2, 5.0, -.2, 3.45, 1.9, .5, "x", "roof", WHITE, ("planks", WOOD, 0))
    for s in (-1, 1):
        m.beam((s * 2.2 - .5, 0, -3.6), (s * 2.2, 1.5, -3.6), .16)
        m.beam((s * 2.2 + .5, 0, -3.6), (s * 2.2, 1.5, -3.6), .16)
    with m.at(0, 1.72, -3.6, rz=90):
        m.lathe([(.27, -3.4), (.25, 3.4)], 9, "timber", WOOD)
        m.disc(0, 3.4, 0, .25, 9, "planks", (1, .92, .76))
        m.disc(0, -3.4, 0, .27, 9, "planks", (1, .92, .76), up=False)
    m.quad((.6, .4, -3.55), (.72, .4, -3.55), (.72, 3.0, -3.55), (.6, 3.0, -3.55), "metal", (.8, .82, .86))
    m.logs(-3.8, 4.2, 90, 5, 5.0, .24)
    for k in range(3):
        m.planks_stack(1.4 + k * 1.6, 4.0, 90, 1.2, 4.4, .9 - k * .2)
    m.lathe([(1.0, 0), (.5, .5), (0, .75)], 10, "dirt", (1.0, .84, .56), True, x=-.6, z=.8)


@b("brickworks", 4, 4)
def f(m):
    x0, z0, x1, z1 = shop(m, 4, 4, (-.46, -.46, .06, -.08), 2.9, SAND, None, "brick", flag=0, shutter=(.5, .4, .3), porch=False)
    m.box(2.6, 0, -6.6, 7.0, 3.0, -1.6, "brick", WHITE, faces="NSEW", base=True)
    m.box(2.4, 3.0, -6.8, 7.2, 3.3, -1.4, "brick", (.9, .85, .8), faces="NSEWT")
    for k in range(3):
        m.quad((3.0 + k * 1.35, .1, -1.57), (3.9 + k * 1.35, .1, -1.57), (3.8 + k * 1.35, 1.2, -1.57), (3.1 + k * 1.35, 1.2, -1.57), "plaster", (1.0, .45, .14), F_FIRE)
    chimney(m, 4.8, -5.6, 3.3, 6.6, 1.1)
    for r in range(3):
        for c in range(4):
            m.cbox(-6.2 + c * 1.5, 0, 1.6 + r * 1.7, 1.2, .55 + .25 * ((r + c) % 3), .9, "brick", WHITE)
    for k in range(4):
        m.cbox(2.4 + k * 1.25, 0, 3.6, .9, .9, 1.3, "terracotta", (1.0, .85, .75))
    m.cart(5.4, 6.0, 80)
    m.lathe([(1.0, 0), (.6, .6), (0, .8)], 10, "dirt", (.9, .55, .38), True, x=1.0, z=.2)


@b("concrete_works", 4, 4)
def f(m):
    x0, z0, x1, z1 = shop(m, 4, 4, (-.46, -.46, .02, -.10), 3.0, WHITE, None, "ashlar", flag=0, shutter=GREY, porch=False)
    furnace(m, 4.4, -4.2, 1.9, 4.6)
    for k in range(2):
        x = -4.6 + k * 4.6
        for s in (-1, 1):
            m.box(x + s * 1.9 - .15, 0, 1.2, x + s * 1.9 + .15, .6, 4.8, "planks", WOOD)
            m.box(x - 1.9, 0, 3.0 + s * 1.8 - .15, x + 1.9, .6, 3.0 + s * 1.8 + .15, "planks", WOOD)
        m.quad((x - 1.8, .45, 4.7), (x + 1.8, .45, 4.7), (x + 1.8, .45, 1.3), (x - 1.8, .45, 1.3), "plaster", (.72, .70, .66))
        m.beam((x - .6, .4, 3.6), (x + .4, 2.0, 2.6), .06)
    m.lathe([(1.5, 0), (.9, .9), (0, 1.25)], 12, "plaster", (.95, .94, .90), True, x=5.2, z=1.8)
    m.lathe([(1.2, 0), (.7, .7), (0, 1.0)], 12, "dirt", (.80, .62, .48), True, x=5.6, z=4.6)
    m.blocks(-1.0, 6.5, 5, .5, spread=1.0)
    m.basket(2.6, 6.3, 0, .4, .4, (.9, .88, .84))
    m.basket(3.6, 6.6, 0, .4, .4, (.9, .88, .84))


@b("stonemason", 4, 4)
def f(m):
    x0, z0, x1, z1 = shop(m, 4, 4, (-.46, -.46, .46, -.10), 3.6, (1, .96, .88), None, "ashlar", flag=0, shutter=GREY, wn=4)
    for k in range(3):
        with m.at(-3.6, .42, 2.0 + k * 1.25, rz=90):
            m.lathe([(.42, -2.3), (.38, 2.3)], 12, "flute", WHITE, uvm=(2, .5))
            m.disc(0, 2.3, 0, .38, 12, "marble", WHITE)
            m.disc(0, -2.3, 0, .42, 12, "marble", WHITE, up=False)
    m.column(2.2, 0, 2.2, 3.6, .36, "corinthian", seg=11)
    m.column(4.4, 0, 2.2, 2.2, .36, "ionic", seg=11)
    m.cbox(5.9, 0, 4.4, 1.1, 1.0, 1.1, "marble", WHITE)
    m.lathe([(.36, 1.0), (.40, 1.3), (.5, 1.5), (.62, 1.7)], 11, "marble", WHITE, True, x=5.9, z=4.4)
    m.blocks(1.2, 5.6, 5, .75, "marble", spread=1.4)


def millstone(m, x, z, s=1.0):
    """Pompejanische Sanduhrmuehle."""
    with m.at(x, 0, z, 0, s):
        m.cyl(0, 0, 0, .85, .45, 12, "rubble", WHITE)
        m.lathe([(.62, .45), (.30, 1.05), (.52, 1.65), (.40, 1.65), (.2, 1.3)], 12, "rubble", (.62, .60, .58), True)
        m.beam((-1.5, 1.10, 0), (1.5, 1.10, 0), .12)
        m.beam((-.4, 1.1, 0), (-.4, 1.9, 0), .08)
        m.beam((.4, 1.1, 0), (.4, 1.9, 0), .08)


@b("mill", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", SAND)
    house(m, -5.4, -5.4, 5.4, -1.8, 5.0, 2, "x", 1.4, CREAM, POMPEI, shutter=OCHRE, wn=4)
    m.disc(0, .09, 1.9, 3.4, 20, "paving", WHITE)
    for a in range(6):
        an = a / 6 * 6.283
        m.cyl(math.cos(an) * 3.7, 0, 1.9 + math.sin(an) * 3.1, .15, 2.9, 7, "timber", WOOD)
    m.lathe([(4.3, 2.8), (4.3, 2.95), (0, 4.9)], 12, "thatch", WHITE, x=0, z=1.9)
    millstone(m, 0, 1.9, 1.25)
    animal(m, 1.9, 2.6, "donkey", 200)
    for k in range(5):
        m.sack(-4.7 + (k % 2) * .5, 2.4 + (k // 2) * .55)
    m.sack(4.8, 4.6)
    m.sack(4.4, 5.0)


@b("bakery", 3, 3)
def f(m):
    x0, z0, x1, z1 = shop(m, 3, 3, (-.46, -.46, .18, .02), 4.8, OCHRE, POMPEI, floors=2, wn=2, porch=False, shutter=GREENP)
    oven(m, 3.6, -3.2, 1.45, 0)
    m.box(1.0, 0, 2.4, 4.6, .95, 3.2, "planks", WOOD)
    for k in range(6):
        m.sphere(1.4 + k * .56, 1.02, 2.8, .22, 8, 5, "crop", (.86, .58, .26), sy=.55)
    m.awning(-1.8, 2.6, .30, 0, 4.6, 1.5, .5, (OCHRE, CREAM))
    m.box(-3.6, 0, .9, -.2, .9, 1.5, "marble", CREAM)
    for k in range(4):
        m.sphere(-3.2 + k * .85, .98, 1.2, .24, 8, 5, "crop", (.80, .50, .22), sy=.5)
    for k in range(3):
        m.sack(-4.7, 2.6 + k * .6)
    m.logs(4.4, .4, 90, 3, 1.4, .10)


@b("winery", 4, 4)
def f(m):
    x0, z0, x1, z1 = shop(m, 4, 4, (-.46, -.46, .46, -.12), 3.6, TERRA, (.42, .16, .22), shutter=(.50, .24, .34), wn=4)
    # Tretbecken
    m.box(-6.8, 0, 1.2, -1.8, 1.0, 5.2, "plaster", CREAM, faces="NSEW")
    m.quad((-6.5, .85, 4.9), (-2.1, .85, 4.9), (-2.1, .85, 1.5), (-6.5, .85, 1.5), "crop", (.46, .16, .34))
    m.box(-6.8, 1.0, 1.2, -1.8, 1.1, 1.5, "ashlar", WHITE)
    m.box(-6.8, 1.0, 4.9, -1.8, 1.1, 5.2, "ashlar", WHITE)
    m.box(-1.8, 0, 2.6, -1.0, .5, 3.8, "ashlar", WHITE)
    m.quad((-1.75, .42, 3.7), (-1.05, .42, 3.7), (-1.05, .42, 2.7), (-1.75, .42, 2.7), "water", WHITE, F_WATER)
    for r in range(3):
        for c in range(3):
            m.jar(1.6 + c * 1.6, 1.6 + r * 1.55, -.25, .68, 1.0, fill=(.30, .06, .14))
    for k in range(6):
        m.amphora(6.7, .8 + k * .6)
    for a in range(2):
        m.card((-6.9 + a * 5.2, 2.3, 1.1), 2.2, 1.8, "vine", 0, 0)


@b("oil_press", 4, 3)
def f(m):
    x0, z0, x1, z1 = shop(m, 4, 3, (-.46, -.46, .46, -.08), 3.3, SAND, GREENP, shutter=GREENP, wn=4, porch=False)
    # Hebelpresse
    for s in (-1, 1):
        m.cbox(-5.2, 0, 2.6 + s * .55, .35, 3.0, .35, "timber", WOOD)
    m.beam((-5.4, 2.3, 2.6), (.4, 1.4, 2.6), .34)
    m.cyl(-3.4, 0, 2.6, .95, .45, 14, "ashlar", WHITE)
    m.lathe([(.7, .45), (.72, 1.45), (.1, 1.55)], 12, "thatch", (.72, .66, .44), x=-3.4, z=2.6)
    m.cbox(.2, 0, 2.6, .9, .9, .9, "ashlar", WHITE)
    m.beam((.2, .9, 2.6), (.2, 1.4, 2.6), .06)
    # Kollergang
    m.cyl(3.4, 0, 2.6, 1.25, .6, 16, "rubble", WHITE)
    for s in (-1, 1):
        with m.at(3.4 + s * .55, 1.05, 2.6, rz=90):
            m.lathe([(.48, -.14), (.48, .14)], 14, "ashlar", (.8, .78, .74))
            m.disc(0, .14, 0, .48, 14, "ashlar", (.8, .78, .74))
            m.disc(0, -.14, 0, .48, 14, "ashlar", (.8, .78, .74), up=False)
    m.beam((1.6, 1.05, 2.6), (5.2, 1.05, 2.6), .12)
    for k in range(4):
        m.jar(5.4 + (k % 2) * 1.0, .4 + (k // 2) * 1.0, 0, .42, .85, fill=(.62, .60, .16))
    for k in range(4):
        m.amphora(6.6, 3.0 + k * .55)
    m.basket(-6.8, .6, 0, .4, .4, (.30, .30, .18))


@b("garum_works", 4, 4)
def f(m):
    x0, z0, x1, z1 = shop(m, 4, 4, (-.46, -.46, .46, -.14), 3.0, BLUE, (.24, .34, .44), shutter=CREAM, wn=4)
    for r in range(3):
        for c in range(4):
            x, z = -5.6 + c * 2.6, .9 + r * 2.2
            m.box(x - 1.05, 0, z - .85, x + 1.05, .7, z + .85, "plaster", (.86, .84, .78), faces="NSEW")
            m.quad((x - .9, .55, z + .7), (x + .9, .55, z + .7), (x + .9, .55, z - .7), (x - .9, .55, z - .7), "plaster",
                   ((.62, .40, .20), (.50, .32, .20), (.70, .55, .38))[(r + c) % 3])
            m.box(x - 1.05, .7, z - .85, x + 1.05, .74, z - .7, "ashlar", WHITE)
            m.box(x - 1.05, .7, z + .7, x + 1.05, .74, z + .85, "ashlar", WHITE)
    for k in range(8):
        m.amphora(5.4 + (k % 3) * .6, .8 + (k // 3) * .6)
    m.basket(5.6, 4.0, 0, .45, .45, (.66, .74, .80))
    m.basket(6.4, 5.0, 0, .45, .45, (.66, .74, .80))
    m.sack(5.4, 5.6, 0, 1, (.95, .94, .92))


@b("dairy", 3, 3)
def f(m):
    shop(m, 3, 3, (-.46, -.46, .46, -.02), 3.0, WHITE, BLUE, shutter=BLUE)
    for lv in range(3):
        m.box(1.2, .5 + lv * .6, 2.9, 4.8, .56 + lv * .6, 3.7, "planks", WOOD)
        for k in range(4):
            m.cyl(1.65 + k * .9, .56 + lv * .6, 3.3, .32, .22, 10, "plaster", (.98, .90, .62))
    for s in (1.2, 4.8):
        m.cbox(s, 0, 3.3, .1, 2.0, .8, "timber", WOOD)
    for k in range(4):
        m.jar(-4.4 + k * 1.05, 3.4, 0, .38, .8, fill=(.98, .97, .94))
    m.brazier(-3.0, 4.7, 0, .7, .8)
    animal(m, -1.0, 4.6, "goat", 80)


@b("butcher", 3, 3)
def f(m):
    shop(m, 3, 3, (-.46, -.46, .46, -.02), 3.4, TERRA, (.56, .16, .12), shutter=CREAM)
    rack(m, 2.9, 3.0, 0, 3.0, 1.9, "sausage")
    rack(m, 2.9, 4.6, 0, 3.0, 1.9, "sausage")
    m.table(-2.6, 3.0, 0, 2.6, .9)
    for k in range(3):
        m.sphere(-3.4 + k * .8, .92, 3.0, .22, 7, 5, "plaster", (.78, .36, .30), sy=.6)
    m.jar(-4.8, 4.6, 0, .4, .8)
    m.brazier(-1.0, 4.7, 0, .8, .9)


@b("weaver", 3, 3)
def f(m):
    shop(m, 3, 3, (-.46, -.46, .46, -.04), 3.2, CREAM, BLUE, shutter=BLUE)
    loom(m, -3.4, 2.8, 0, (.86, .30, .22))
    loom(m, -1.0, 2.8, 0, (.94, .90, .82))
    clothesline(m, 2.9, 3.6, 0, 4.0, 2.1, ((.86, .80, .66), (.72, .28, .20), (.52, .60, .72)), 4)
    m.basket(-4.4, 4.7, 0, .4, .4, (.95, .92, .86))
    m.basket(-3.4, 4.9, 0, .4, .4, (.72, .28, .20))
    m.basket(-2.4, 4.8, 0, .4, .4, (.52, .60, .72))


@b("linen_weaver", 3, 3)
def f(m):
    shop(m, 3, 3, (-.46, -.46, .46, -.04), 3.2, WHITE, GREENP, shutter=GREENP)
    loom(m, 3.6, 2.8, 0, (.97, .96, .92))
    clothesline(m, -2.2, 2.9, 0, 5.0, 2.2, ((.97, .96, .92), (.93, .92, .86)), 4)
    clothesline(m, -2.2, 4.5, 0, 5.0, 2.2, ((.97, .96, .92), (.90, .90, .84)), 4)
    m.jar(4.8, 4.6, 0, .5, .8, fill=(.72, .78, .74))


@b("dyer", 3, 4)
def f(m):
    shop(m, 3, 4, (-.46, -.46, .46, -.12), 3.3, (.92, .80, .88), PURPLE, shutter=PURPLE)
    cols = ((.36, .08, .30), (.52, .12, .36), (.28, .10, .40), (.60, .10, .16), (.36, .08, .30), (.75, .55, .15))
    for k in range(6):
        vat(m, -4.2 + (k % 3) * 2.0, 1.7 + (k // 3) * 2.1, .85, .9, cols[k])
    clothesline(m, 3.5, 3.6, 90, 6.0, 2.5, ((.46, .10, .36), (.60, .16, .30), (.36, .12, .46)), 4, 1.7)
    clothesline(m, 4.9, 3.6, 90, 6.0, 2.5, ((.52, .12, .40), (.70, .20, .20)), 4, 1.7)
    m.basket(-4.4, 6.4, 0, .4, .4, (.62, .44, .56))
    m.jar(-3.2, 6.6, 0, .4, .8)


@b("tailor", 3, 3)
def f(m):
    shop(m, 3, 3, (-.46, -.46, .46, .02), 4.8, CREAM, POMPEI, floors=2, shutter=PURPLE, porch=False)
    m.awning(0, 2.7, .28, 0, 8.6, 1.7, .5, (PURPLE, CREAM))
    for k in range(3):
        x = -3.4 + k * 2.1
        m.cyl(x, 0, 3.4, .18, .1, 8, "timber", WOOD)
        m.lathe([(.05, .1), (.30, .3), (.24, .95), (.26, 1.35), (.06, 1.5)], 10, "cloth", (.96, .95, .92), True, x=x, z=3.4)
        m.beam((x - .2, 1.4, 3.62), (x + .22, .5, 3.66), .12, .05, "cloth", (.48, .10, .34))
    m.table(3.4, 3.2, 90, 2.4, .9)
    m.cbox(3.4, .8, 2.7, .6, .16, .5, "cloth", (.48, .10, .34))
    m.cbox(3.4, .8, 3.6, .6, .22, .5, "cloth", (.96, .95, .92))


@b("tannery", 3, 4)
def f(m):
    shop(m, 3, 4, (-.46, -.46, .46, -.14), 3.0, (.86, .74, .60), (.42, .30, .22), shutter=(.5, .36, .25))
    for r in range(3):
        for c in range(3):
            x, z = -4.2 + c * 2.0, 1.0 + r * 1.9
            m.cyl(x, 0, z, .88, .25, 14, "rubble", WHITE, cap=False)
            m.disc(x, .16, z, .80, 14, "plaster", ((.46, .28, .16), (.62, .50, .36), (.36, .22, .14))[(r * 2 + c) % 3])
            m.lathe([(.88, .25), (.80, .25), (.80, .1)], 14, "ashlar", CREAM, x=x, z=z)
    rack(m, 3.4, 1.8, 90, 2.4, 1.9, "hides")
    rack(m, 3.4, 4.6, 90, 2.4, 1.9, "hides")
    rack(m, 4.9, 3.2, 90, 2.4, 1.9, "hides")


@b("cobbler", 3, 3)
def f(m):
    shop(m, 3, 3, (-.46, -.46, .20, .04), 4.8, (.94, .84, .70), POMPEI, floors=2, wn=2, shutter=(.55, .32, .2), porch=False)
    m.awning(-1.8, 2.6, .52, 0, 5.6, 1.6, .5, ((.72, .46, .26), CREAM))
    m.table(-2.0, 2.0, 0, 3.0, .8)
    for k in range(4):
        m.cbox(-3.1 + k * .7, .8, 2.0, .16, .08, .34, "cloth", (.55, .34, .20))
    rack(m, 3.6, 1.0, 0, 2.4, 1.6, "sandals")
    rack(m, 3.6, 3.0, 0, 2.4, 1.7, "hides")
    m.beam((1.0, 3.4, .5), (2.0, 3.4, .5), .06)
    with m.at(1.7, 2.6, .5):
        m.cbox(0, 0, 0, .28, .10, .75, "cloth", (.62, .38, .20))
        m.beam((0, .1, -.1), (0, .8, -.1), .03)


def smelter(name, w, d, col, dado, metal, big=1.0):
    @b(name, w, d)
    def f(m):
        W, D = w * 4, d * 4
        m.plot(W, D, "dirt", (.72, .66, .62))
        house(m, -W * .46, -D * .46, W * .06, -D * .06, 3.6, 1, "x", 1.5, col, dado, "brick", 0, "S", (.45, .36, .30), 3, "roof")
        chimney(m, -W * .38, -D * .36, 3.6, 7.4, 1.0)
        furnace(m, W * .28, -D * .26, 1.5 * big, 4.4 * big, 0)
        if w > 3:
            furnace(m, W * .28, D * .10, 1.25 * big, 3.6 * big, 0)
        for k in range(4):
            m.cbox(-W * .36 + k * 1.0, .1, D * .26, .8, .26, 1.4, "metal", metal)
            if k < 3:
                m.cbox(-W * .36 + .5 + k * 1.0, .36, D * .26, .8, .26, 1.4, "metal", metal)
        for k in range(5):
            m.rock(-W * .36 + k * .8, .2, D * .40, .5, (.18, .17, .17), "rubble", .6, 6, 4)
        # Blasebalg
        with m.at(W * .06, 0, -D * .20, 90):
            m.lathe([(.05, .7), (.42, .75), (.42, .95), (.05, 1.3)], 8, "cloth", (.5, .33, .2))
            m.beam((-.6, 0, 0), (-.6, 1.4, 0), .1)
            m.beam((-.9, 1.3, 0), (.6, 1.3, 0), .08)
        anvil(m, W * .02, D * .14, 20)
        m.jar(W * .40, D * .38, 0, .55, .8)
        m.disc(W * .40, .74, D * .38, .40, 10, "water", WHITE, F_WATER)


smelter("iron_smelter", 4, 4, (.92, .86, .80), None, (.50, .51, .54))
smelter("bronze_foundry", 4, 4, (1.0, .90, .78), None, BRONZE)
smelter("gold_smelter", 3, 4, (1.0, .94, .84), (.55, .42, .20), GOLD, .85)


def forge(m, x, z, ry=0):
    with m.at(x, 0, z, ry):
        m.cbox(0, 0, 0, 1.8, .85, 1.3, "brick", WHITE)
        m.quad((-.6, .87, .4), (.6, .87, .4), (.6, .87, -.4), (-.6, .87, -.4), "plaster", (1.0, .42, .12), F_FIRE)
        m.fire(0, .85, 0, .45)
        m.lathe([(.95, 2.0), (.35, 3.1)], 4, "brick", WHITE)
        for s in (-1, 1):
            m.cbox(s * .8, .85, -.5, .16, 1.2, .16, "brick", WHITE)
        chimney(m, 0, 0, 3.05, 4.8, .55)


@b("toolmaker", 3, 3)
def f(m):
    shop(m, 3, 3, (-.46, -.46, .46, -.08), 3.2, (.90, .84, .74), (.36, .30, .28), "rubble", flag=0, shutter=(.45, .36, .30), porch=False)
    forge(m, -3.6, 1.6)
    anvil(m, -1.2, 2.4)
    m.table(2.8, 1.6, 0, 3.0, .9)
    for k in range(4):
        m.beam((1.8 + k * .6, .84, 1.3), (1.8 + k * .6, .84, 1.95), .05)
        m.cbox(1.8 + k * .6, .80, 1.3, .26, .10, .12, "metal", IRON)
    rack(m, 3.2, 4.2, 0, 2.6, 1.5, "spears")
    m.cyl(-4.6, 0, 4.4, .5, .7, 10, "planks", WOOD, cap=False)
    m.disc(-4.6, .6, 4.4, .46, 10, "water", WHITE, F_WATER)


@b("weaponsmith", 3, 4)
def f(m):
    shop(m, 3, 4, (-.46, -.46, .46, -.12), 3.6, (.88, .82, .76), (.46, .12, .10), "ashlar", flag=0, shutter=RED)
    forge(m, -3.8, 2.0)
    anvil(m, -1.4, 2.6)
    anvil(m, -1.0, 4.4, 40)
    rack(m, 3.2, 1.6, 0, 3.4, 1.7, "swords")
    rack(m, 3.2, 3.6, 0, 3.4, 1.7, "swords")
    rack(m, 3.2, 5.6, 0, 3.4, 1.7, "spears")
    m.banner(0, 2.4, -1.85, 0, .8, 1.3)
    m.jar(-4.6, 5.8, 0, .5, .8)


@b("armorer", 3, 4)
def f(m):
    shop(m, 3, 4, (-.46, -.46, .46, -.12), 3.6, (.86, .80, .74), (.46, .12, .10), "ashlar", flag=0, shutter=RED)
    forge(m, 3.8, 2.0)
    anvil(m, 1.4, 2.8)
    rack(m, -2.6, 5.8, 0, 4.0, 1.7, "shields")
    for k in range(4):
        x = -4.4 + k * 1.25
        m.cyl(x, 0, 2.8, .06, 1.0, 6, "timber", WOOD)
        m.lathe([(.20, .85), (.27, 1.05), (.30, 1.4), (.12, 1.55)], 9, "metal", (.74, .76, .80), True, x=x, z=2.8)
        m.sphere(x, 1.78, 2.8, .16, 8, 5, "metal", BRONZE, sy=1.1)
        m.cbox(x, 1.92, 2.8, .05, .18, .34, "cloth", RED)
    m.banner(0, 2.4, -1.85, 0, .8, 1.3)


@b("jeweler", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", WHITE)
    house(m, -5.2, -5.2, 5.2, .6, 5.6, 2, "x", 1.5, (1.0, .92, .76), POMPEI, shutter=(.70, .50, .22), wn=4, door=None)
    portico(m, -5.2, .6, 5.2, 2.6, 2.8, 5, "S", .17, "ionic")
    m.door(0, .14, .6, 0, 1.4, 2.4, ("marble", WHITE), step=False)
    for s in (-1, 1):
        m.table(s * 3.0, 3.8, 0, 2.6, .8)
        m.cbox(s * 3.0, .8, 3.8, 2.5, .04, .75, "cloth", PURPLE)
        for k in range(4):
            m.sphere(s * 3.0 - .9 + k * .6, .92, 3.8, .10, 7, 5, "metal", GOLD)
            m.lathe([(.12, .84), (.16, .98)], 8, "metal", GOLD, x=s * 3.0 - .6 + k * .6, z=3.6)
        m.tree(s * 4.8, 5.0, "laurel", 2.8)


@b("glassworks", 3, 4)
def f(m):
    shop(m, 3, 4, (-.46, -.46, .46, -.14), 3.2, (.86, .94, .92), (.20, .42, .44), shutter=(.30, .56, .56))
    oven(m, -3.2, 2.2, 1.7, 0, 2.4)
    m.table(2.4, 1.4, 0, 3.6, .9)
    m.table(2.4, 3.4, 0, 3.6, .9)
    for r in range(2):
        for k in range(6):
            c = ((.35, .75, .70), (.30, .55, .80), (.75, .65, .30), (.45, .70, .40))[(k + r) % 4]
            m.lathe([(.10, .8), (.14, .95), (.05, 1.1), (.08, 1.22)], 8, "metal", c, True, x=.95 + k * .58, z=1.4 + r * 2.0)
    m.lathe([(1.0, 0), (.5, .5), (0, .7)], 10, "dirt", (1.0, .94, .72), True, x=-3.6, z=5.8)
    m.logs(3.6, 5.8, 0, 3, 2.2, .13)


@b("pottery", 3, 3)
def f(m):
    shop(m, 3, 3, (-.46, -.46, .16, .0), 3.0, TERRA, (.52, .26, .16), shutter=OCHRE, wn=2, porch=False)
    oven(m, 3.6, -3.4, 1.5, 0, 1.9)
    for r in range(3):
        for k in range(5):
            m.amphora(1.4 + k * .72, 1.2 + r * .72)
    m.cyl(-3.2, 0, 2.2, .5, .6, 12, "timber", WOOD)
    m.lathe([(.10, .6), (.24, .85), (.18, 1.1)], 10, "terracotta", (.8, .72, .66), True, x=-3.2, z=2.2)
    m.lathe([(.9, 0), (.5, .5), (0, .7)], 10, "dirt", (.9, .55, .38), True, x=-3.8, z=4.4)
    for k in range(3):
        m.jar(-.8 + k * .1, 1.6 + k * 1.1, 0, .38, .8)


@b("ceramics", 3, 4)
def f(m):
    shop(m, 3, 4, (-.46, -.46, .46, -.14), 3.4, (.94, .74, .62), (.56, .16, .10), shutter=(.62, .18, .12))
    oven(m, 3.4, 1.8, 1.5, 0, 1.9)
    for lv in range(3):
        m.box(-4.9, .4 + lv * .6, 1.2, -.9, .46 + lv * .6, 1.9, "planks", WOOD)
        for k in range(5):
            m.lathe([(.10, .46 + lv * .6), (.26, .68 + lv * .6), (.22, .68 + lv * .6)], 9, "terracotta", (.86, .30, .20), x=-4.5 + k * .8, z=1.55)
    for x in (-4.9, -.9):
        m.cbox(x, 0, 1.55, .1, 2.1, .7, "timber", WOOD)
    m.table(-2.4, 4.4, 0, 3.6, .9)
    for k in range(5):
        m.lathe([(.10, .8), (.28, 1.02), (.24, 1.02)], 9, "terracotta", (.86, .28, .18), x=-3.8 + k * .7, z=4.4)
    m.crate(2.6, 5.6)
    m.crate(3.6, 6.0, 0, .7)


@b("mosaic_workshop", 3, 3)
def f(m):
    shop(m, 3, 3, (-.46, -.46, .46, -.06), 3.4, CREAM, BLUE, shutter=BLUE)
    uv = [(0, 1), (1, 1), (1, 0), (0, 0)]
    m.quad((-4.6, .1, 5.0), (-1.4, .1, 5.0), (-1.4, .1, 1.8), (-4.6, .1, 1.8), "mosaic", WHITE, uv=uv)
    for k in range(2):
        with m.at(1.2 + k * 2.6, 0, 3.0, 0, rx=-14):
            m.quad((-1.0, .3, .1), (1.0, .3, .1), (1.0, 2.3, .1), (-1.0, 2.3, .1), "mosaic", WHITE, uv=uv)
            m.box(-1.1, .2, -.05, 1.1, 2.4, .08, "timber", WOOD, faces="NEWT")
    for k in range(5):
        m.basket(.6 + k * .9, 4.8, 0, .32, .3, ((.8, .3, .2), (.9, .85, .7), (.25, .3, .5), (.85, .6, .2), (.3, .3, .32))[k])


@b("sculptor", 4, 4)
def f(m):
    shop(m, 4, 4, (-.46, -.46, .46, -.12), 3.8, WHITE, None, "ashlar", flag=0, shutter=GREY, wn=4)
    m.statue(-4.8, 1.6, 0, 2.4)
    m.statue(-1.6, 2.0, 0, 2.2, pose="adlocutio")
    m.statue(5.6, 1.6, 0, 2.2, BRONZE, "metal")
    m.cbox(2.2, 0, 2.2, 1.3, 2.4, 1.2, "marble", WHITE)
    m.lathe([(.40, 2.4), (.34, 2.9), (.12, 3.2)], 9, "marble", WHITE, True, x=2.2, z=2.2)
    m.sphere(2.2, 3.4, 2.2, .2, 8, 6, "marble", WHITE)
    for s in (-1, 1):
        m.beam((2.2 + s * 1.1, 0, 3.2), (2.2 + s * .9, 2.8, 2.9), .08)
    m.beam((1.1, 1.6, 3.1), (3.3, 1.6, 3.1), .5, .06, "planks")
    m.blocks(-3.6, 5.6, 6, .8, "marble", spread=1.6)
    m.blocks(4.6, 5.8, 4, .8, "marble", spread=1.2)


@b("carpenter", 3, 4)
def f(m):
    shop(m, 3, 4, (-.46, -.46, .46, -.12), 3.4, OCHRE, (.44, .28, .18), "planks", flag=0, shutter=GREENP)
    m.table(-3.0, 2.6, 0, 3.0, 1.0)
    m.beam((-4.2, .86, 2.6), (-1.8, .86, 2.6), .24, .08, "planks")
    for k in range(3):
        with m.at(1.4 + k * 1.5, 0, 2.6, 200 + k * 20):
            m.cbox(0, .42, 0, .6, .07, .6, "planks", (.9, .7, .5))
            for a in (-1, 1):
                for c in (-1, 1):
                    m.cbox(a * .25, 0, c * .25, .07, .42, .07, "timber", WOOD)
            m.cbox(0, .49, -.27, .6, .7, .06, "planks", (.9, .7, .5))
    with m.at(3.0, 0, 5.4, 90):
        m.cbox(0, .35, 0, 2.2, .16, .95, "cloth", (.62, .16, .14))
        m.cbox(1.0, .45, 0, .16, .5, .95, "planks", (.8, .55, .35))
        for a in (-1, 1):
            for c in (-1, 1):
                m.cbox(a * .95, 0, c * .38, .1, .4, .1, "metal", BRONZE)
    m.planks_stack(-3.6, 5.6, 0, 1.0, 3.2, .7)
    m.logs(-.4, 6.0, 0, 2, 2.0, .16)


@b("lampmaker", 3, 3)
def f(m):
    shop(m, 3, 3, (-.46, -.46, .46, .0), 3.2, OCHRE, POMPEI, shutter=(.62, .34, .2))
    m.table(-2.6, 3.4, 0, 3.6, .9)
    m.table(2.6, 3.4, 0, 3.6, .9)
    for s in (-1, 1):
        for k in range(5):
            x = s * 2.6 - 1.4 + k * .7
            m.sphere(x, .88, 3.4, .15, 7, 5, "terracotta" if s < 0 else "metal", WHITE if s < 0 else BRONZE, sy=.6)
            m.sphere(x + .16, .95, 3.4, .045, 5, 4, "plaster", (1, .7, .3), F_FIRE)
    oven(m, 4.4, 5.0 - .4, .75, 180) if False else None
    for k in range(4):
        m.jar(-4.6 + k * .9, 4.9, 0, .34, .7, fill=(.62, .60, .16))


@b("perfumer", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", WHITE)
    house(m, -5.2, -5.2, 5.2, -.6, 3.6, 1, "x", 1.5, (.96, .82, .84), (.60, .30, .44), shutter=(.62, .40, .56), wn=4)
    portico(m, -5.2, -.6, 5.2, 1.4, 2.5, 5, "S", .14, "tuscan", wall_y=3.0)
    for s in (-1, 1):
        m.box(s * 3.4 - 1.6, 0, 3.0, s * 3.4 + 1.6, .4, 5.0, "ashlar", WHITE, faces="NSEW")
        m.quad((s * 3.4 - 1.5, .38, 4.9), (s * 3.4 + 1.5, .38, 4.9), (s * 3.4 + 1.5, .38, 3.1), (s * 3.4 - 1.5, .38, 3.1), "dirt", (.6, .48, .38))
        for k in range(8):
            m.tuft(s * 3.4 - 1.2 + (k % 4) * .8, 3.5 + (k // 4) * 1.0, "flowers" if s > 0 else "herbs", 1.0, .85, .36, 2)
    m.table(0, 3.4, 0, 1.8, .8)
    for k in range(4):
        m.lathe([(.09, .8), (.12, .95), (.04, 1.08), (.06, 1.16)], 8, "metal", ((.85, .62, .35), (.55, .78, .74), (.85, .55, .62), (.9, .8, .4))[k], True, x=-.6 + k * .4, z=3.4)
    m.lathe([(.34, 0), (.42, .5), (.18, .9), (.24, 1.1)], 10, "metal", BRONZE, True, x=0, z=4.9)


@b("scriptorium", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", WHITE)
    house(m, -5.2, -5.2, 5.2, .0, 5.2, 2, "x", 1.4, CREAM, POMPEI, shutter=(.40, .34, .52), wn=4, door=None)
    portico(m, -5.2, 0, 5.2, 2.2, 2.6, 5, "S", .16, "tuscan")
    m.door(0, .14, .0, 0, 1.4, 2.3, ("marble", WHITE), step=False)
    for s in (-1, 1):
        m.table(s * 2.8, 3.8, 0, 2.4, 1.0)
        for k in range(3):
            with m.at(s * 2.8 - .7 + k * .7, .86, 3.8, m.rng.uniform(-20, 20), rz=90):
                m.lathe([(.07, -.35), (.07, .35)], 7, "cloth", (.94, .88, .70))
        m.cbox(s * 2.8, 0, 4.9, .5, .45, .5, "timber", WOOD)
        for lv in range(3):
            for k in range(4):
                with m.at(s * 4.6, .3 + lv * .3, 1.0 + k * .24):
                    m.sphere(0, 0, 0, .10, 6, 4, "cloth", (.94, .88, .70))


@b("ropery", 3, 5)
def f(m):
    m.plot(12, 20, "dirt", (.98, .94, .86))
    for z in np.linspace(-9.0, 9.0, 7):
        for s in (-1, 1):
            m.cyl(s * 2.4 - 2.4, 0, z, .14, 3.0, 7, "timber", WOOD)
    m.gable_roof(-5.0, -9.4, .2, 9.4, 3.0, 1.5, .4, "z", "roof", WHITE, ("planks", WOOD, 0))
    for x in (-3.4, -2.4, -1.4):
        m.beam((x, 1.0, -8.6), (x, 1.0, 8.6), .07, .07, "cloth", (.86, .74, .50))
    for z in (-8.8, 8.8):
        m.box(-4.2, 0, z - .2, -.6, 1.3, z + .2, "timber", WOOD)
    house(m, 1.4, -9.2, 5.6, -4.6, 3.0, 1, "x", 1.3, SAND, None, shutter=BLUE, wn=2)
    for k in range(5):
        with m.at(3.4 + (k % 2) * 1.2, 0, -2.4 + k * 1.3):
            for r in range(3):
                m.lathe([(.36, .02 + r * .13), (.48, .08 + r * .13), (.36, .14 + r * .13)], 12, "cloth", (.86, .74, .50), True)
            m.disc(0, .4, 0, .36, 10, "cloth", (.6, .5, .34))
    m.quad((1.6, .4, 6.2), (5.4, .4, 6.2), (5.4, 3.0, 5.6), (1.6, 3.0, 5.6), "cloth", (.96, .94, .86), F_CLOTH)
    m.quad((5.4, .4, 6.14), (1.6, .4, 6.14), (1.6, 3.0, 5.54), (5.4, 3.0, 5.54), "cloth", (.86, .84, .76), F_CLOTH)
    for x in (1.5, 5.5):
        m.beam((x, 0, 6.4), (x, 3.1, 5.5), .1)


# ===================================================== OEFFENTLICHE BAUTEN
@b("tavern", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", SAND)
    house(m, -5.3, -5.3, 5.3, .2, 5.6, 2, "x", 1.6, (.94, .72, .50), POMPEI, shutter=GREENP, wn=4, door_at=2.9)
    m.box(-4.6, 0, .2, .8, 1.0, 1.1, "marble", (1.0, .86, .76))
    for k in range(5):
        m.disc(-4.0 + k * 1.05, 1.02, .65, .28, 10, "plaster", DARK)
        m.lathe([(.30, .98), (.30, 1.05), (.24, 1.05)], 10, "terracotta", WHITE, x=-4.0 + k * 1.05, z=.65)
    for x in (-4.8, -1.6, 1.6, 4.8):
        m.cyl(x, 0, 4.9, .10, 2.7, 6, "timber", WOOD)
    for x in np.linspace(-4.9, 4.9, 7):
        m.beam((x, 2.75, .3), (x, 2.75, 5.2), .09)
    m.beam((-5.0, 2.65, 4.9), (5.0, 2.65, 4.9), .12)
    for k in range(9):
        m.card((-4.4 + k * 1.1, 2.86, 2.7 + m.rng.uniform(-.8, .8)), 2.3, 2.6, "vine", m.rng.uniform(0, 360), -88, WHITE, .08, base=False)
    for x, z in ((-3.2, 3.2), (.2, 3.4), (3.4, 3.0)):
        m.table(x, z, m.rng.uniform(-15, 15), 1.6, .9)
        m.amphora(x + .2, z, .8, .42)
        for a in range(3):
            m.cyl(x + math.cos(a * 2.1) * 1.15, 0, z + math.sin(a * 2.1) * .95, .2, .45, 7, "timber", WOOD)
    m.brazier(5.0, 1.6, 0, 1.0)
    m.beam((3.9, 3.1, .3), (3.9, 3.1, 1.3), .06)
    m.cbox(3.9, 2.3, .95, .06, .7, .8, "planks", (.7, .2, .14))


def temple(m, w, d, cols, side_cols, h, podium=1.6, order="corinthian", x0=None, col_r=.36, gold=True, wall=WHITE, stairs=None):
    """Podiumstempel mit Saeulenvorhalle, Front +z."""
    hw, hd = w / 2, d / 2
    m.box(-hw, -1.0, -hd, hw, podium, hd - 0, "marble", WHITE, faces="NSEWT", seg=3.4)
    m.cornice(-hw, -hd, hw, hd, podium - .28, .28, .14, "marble", CREAM, False)
    cz0, cz1 = -hd + .9, hd - d * .36
    cw = hw - 1.35
    with m.at(0, podium, 0):
        m.box(-cw, 0, cz0 + .6, cw, h, cz1, "ashlar", wall, faces="NSEW", base=True)
        ys = h
        for k in range(cols):
            x = -hw + .75 + (w - 1.5) * k / (cols - 1)
            m.column(x, 0, hd - .75, ys, col_r, order, seg=11)
            m.column(x, 0, cz0, ys, col_r, order, seg=9)
        for k in range(1, side_cols - 1):
            z = cz0 + (hd - .75 - cz0) * k / (side_cols - 1)
            for s in (-1, 1):
                m.column(s * (hw - .75), 0, z, ys, col_r, order, seg=9)
        eh = h * .13
        m.box(-hw + .3, h, cz0 - .45, hw - .3, h + eh, hd - .3, "marble", WHITE, faces="NSEWB", seg=3.4)
        m.cornice(-hw + .3, cz0 - .45, hw - .3, hd - .3, h + eh, .42, .34, "marble", WHITE)
        rise = w * .17
        yr = h + eh + .42
        m.gable_roof(-hw + .1, cz0 - .55, hw - .1, hd - .2, yr, rise, .22, "z", "roof", WHITE, ("marble", WHITE, 0), gover=.12)
        # Giebelschmuck
        if gold:
            zf = hd - .16
            m.sphere(0, yr + rise * .40, zf, rise * .22, 10, 6, "metal", GOLD, sy=1.0)
            for s in (-1, 1):
                m.sphere(s * w * .13, yr + rise * .28, zf, rise * .13, 8, 5, "metal", GOLD)
                m.sphere(s * w * .22, yr + rise * .18, zf, rise * .09, 8, 5, "metal", GOLD)
            m.statue(0, zf - .3, yr + rise - .05, h * .20, GOLD, "metal", base=False, pose="adlocutio")
            for s in (-1, 1):
                m.lathe([(.12, 0), (.34, .35), (.10, .75), (.02, 1.0)], 7, "metal", GOLD, True, x=0, z=0) if False else None
                m.sphere(s * (hw - .2), yr + .30, zf - .2, .28, 7, 5, "metal", GOLD, sy=1.4)
        m.door(0, 0, cz1, 0, w * .20, h * .62, ("marble", WHITE), (1.0, .82, .55), step=False)
    n = max(4, int(podium / .19))
    sw = stairs or w - 1.0
    m.steps(0, hd, sw, n, podium / n, .34, "marble")
    for s in (-1, 1):
        a, c = sorted((s * (sw / 2), s * (sw / 2 + .7)))
        m.box(a, 0, hd, c, podium, hd + n * .34 * .8, "marble", CREAM, faces="SEWT")
        m.brazier(s * (sw / 2 + .35), hd + n * .34 * .55, podium, 1.0)
    return hd + n * .34


@b("shrine", 2, 3)
def f(m):
    m.plot(8, 12, "slabs", WHITE)
    with m.at(0, 0, -1.4):
        temple(m, 5.6, 7.0, 4, 2, 3.4, 1.0, "tuscan", col_r=.22, gold=False, wall=CREAM)
    m.cbox(0, 0, 4.5, 1.2, 1.0, .9, "marble", WHITE)
    m.fire(0, 1.0, 4.5, .35)
    for s in (-1, 1):
        m.tree(s * 3.2, 4.4, "cypress", 5.0)


@b("temple", 4, 6)
def f(m):
    m.plot(16, 24, "slabs", WHITE)
    with m.at(0, 0, -2.0):
        temple(m, 12.4, 17.6, 6, 7, 6.6, 2.0, "corinthian", col_r=.42)
    m.cbox(0, 0, 10.2, 2.2, 1.15, 1.4, "marble", WHITE)
    m.cbox(0, 1.15, 10.2, 2.5, .16, 1.7, "marble", CREAM)
    m.fire(0, 1.3, 10.2, .6)
    for s in (-1, 1):
        m.statue(s * 5.6, 10.0, 0, 2.2, BRONZE, "metal")
        m.tree(s * 7.2, 9.6, "cypress", 7.0)


@b("grand_temple", 8, 9)
def f(m):
    """Rundtempel nach Art des Pantheon."""
    m.plot(32, 36, "slabs", WHITE)
    R, zc = 12.4, -4.6
    y1, y2 = 7.2, 12.6
    m.cyl(0, 0, zc, R + .5, .9, 40, "marble", WHITE)
    m.lathe([(R, .9), (R, y1), (R + .35, y1 + .15), (R + .35, y1 + .55), (R, y1 + .6), (R, y2), (R + .45, y2 + .2), (R + .45, y2 + .7), (R - .6, y2 + .75)], 40, "brick", WHITE, x=0, z=zc)
    # Stufenringe und Kuppel
    y = y2 + .75
    for k in range(4):
        r0 = R - .6 - k * .75
        m.lathe([(r0, y), (r0, y + .55), (r0 - .75, y + .55)], 40, "ashlar", CREAM, x=0, z=zc)
        y += .55
    r = R - 3.6
    th = np.linspace(.12, math.pi / 2 * .84, 8)
    pr = [(r * math.cos(t) / math.cos(.12), y + r * .62 * (math.sin(t) - math.sin(.12))) for t in th]
    m.lathe(pr, 36, "metal", (.70, .62, .46), True, x=0, z=zc)
    m.lathe([(pr[-1][0], pr[-1][1]), (pr[-1][0], pr[-1][1] + .3), (pr[-1][0] - .4, pr[-1][1] + .3)], 24, "marble", WHITE, x=0, z=zc)
    for k in range(20):
        a = k / 20 * 6.283
        if math.sin(a) > .75:
            continue
        with m.at(math.cos(a) * (R + .02), 0, zc + math.sin(a) * (R + .02), 90 - math.degrees(a)):
            m.window(0, y1 + 1.6, 0, 0, 1.3, 2.2, "frame", frame=("marble", WHITE))
            m.box(-1.5, 1.6, -.1, 1.5, 6.2, .10, "ashlar", CREAM, faces="SEWTB")
    # Vorhalle
    with m.at(0, .0, 9.6):
        hw, dp = 9.2, 9.0
        m.box(-hw, 0, -dp / 2 - 1.2, hw, 1.3, dp / 2, "marble", WHITE, faces="SEWT")
        for k in range(8):
            x = -hw + .8 + (2 * hw - 1.6) * k / 7
            m.column(x, 1.3, dp / 2 - .8, 8.6, .55, "corinthian", seg=12)
        for z in (dp / 2 - 4.2, -dp / 2 + .8):
            for k in (0, 2, 5, 7):
                m.column(-hw + .8 + (2 * hw - 1.6) * k / 7, 1.3, z, 8.6, .55, "corinthian", seg=10)
        m.box(-hw + .1, 9.9, -dp / 2 - 1.2, hw - .1, 11.2, dp / 2 - .1, "marble", WHITE, faces="SEWB")
        m.cornice(-hw + .1, -dp / 2 - 1.2, hw - .1, dp / 2 - .1, 11.2, .6, .45)
        m.gable_roof(-hw - .1, -dp / 2 - 3.0, hw + .1, dp / 2, 11.8, 3.6, .3, "z", "roof", WHITE, ("marble", WHITE, 0), gover=.2)
        for q, rr in ((0, .95), (-3.0, .5), (3.0, .5), (-5.0, .32), (5.0, .32)):
            m.sphere(q, 12.6 + (1.0 if q == 0 else .45 if abs(q) < 4 else .1), dp / 2 + .02, rr, 10, 6, "metal", GOLD)
        m.statue(0, dp / 2 - .5, 15.3, 2.4, GOLD, "metal", base=False, pose="adlocutio")
        m.door(0, 1.3, -dp / 2 - 1.15, 0, 3.4, 6.4, ("marble", WHITE), (1.0, .8, .5), step=False)
        m.steps(0, dp / 2, 16.0, 6, .216, .38, "marble")
    for s in (-1, 1):
        m.brazier(s * 9.6, 15.4, 0, 1.6, 1.5)
        m.tree(s * 13.6, 14.6, "cypress", 9.0)
        m.statue(s * 12.0, 12.0, 0, 2.6)


@b("school", 4, 4)
def f(m):
    m.plot(16, 16, "slabs", WHITE)
    house(m, -7.4, -7.4, 7.4, -2.8, 4.6, 1, "x", 1.5, OCHRE, POMPEI, door=None, wstyle="frame", wn=6)
    portico(m, -7.4, -2.8, 7.4, -.6, 2.9, 7, "S", .18, "ionic", wall_y=3.7)
    m.door(0, .14, -2.8, 0, 1.5, 2.4, step=False)
    house(m, -7.4, -.6, -4.4, 7.2, 3.6, 1, "z", 1.0, CREAM, POMPEI, door=None, wstyle="frame", wn=1, skipw=("N",))
    for r in range(3):
        for s in (0, 1):
            m.cbox(-1.4 + s * 3.4, .32, 2.0 + r * 1.6, 2.6, .10, .5, "planks", WOOD, faces="NSEWTB")
            for q in (-1, 1):
                m.cbox(-1.4 + s * 3.4 + q * 1.1, 0, 2.0 + r * 1.6, .1, .34, .4, "timber", WOOD)
    m.statue(5.8, 1.0, 0, 1.8)
    m.tree(5.8, 5.8, "pine", 6.8)
    m.wall_line([(-4.0, 7.5), (-1.4, 7.5)], 1.1, .3, "ashlar", WHITE)
    m.wall_line([(1.4, 7.5), (7.5, 7.5), (7.5, -.6)], 1.1, .3, "ashlar", WHITE)


@b("library", 5, 5)
def f(m):
    """Bibliothek mit zweigeschossiger Schaufassade (nach Ephesos)."""
    m.plot(20, 20, "slabs", WHITE)
    m.box(-9.0, 0, -9.2, 9.0, 1.4, 5.4, "marble", WHITE, faces="NSEWT")
    with m.at(0, 1.4, 0):
        m.box(-8.4, 0, -8.8, 8.4, 10.6, 2.4, "ashlar", CREAM, faces="NSEW", base=True)
        for lv, (y, h, r) in enumerate(((0, 5.0, .34), (5.9, 3.9, .27))):
            for k in range(4):
                xc = -6.3 + k * 4.2
                for s in (-1, 1):
                    m.column(xc + s * 1.0, y, 3.7, h, r, "corinthian", seg=10)
                m.box(xc - 1.6, y + h, 2.4, xc + 1.6, y + h + .7, 4.2, "marble", WHITE, faces="SEWTB")
                if lv == 1:
                    if k in (0, 3):
                        m.gable_roof(xc - 1.6, 2.4, xc + 1.6, 4.2, y + h + .7, .9, .1, "z", "roof", WHITE, ("marble", WHITE, 0), gover=.08)
                    else:
                        m.lathe([(1.6, y + h + .7), (1.2, y + h + 1.2), (.5, y + h + 1.5), (0, y + h + 1.6)], 10, "marble", WHITE, True, x=xc, z=3.2)
                m.statue(xc, 3.0, y, 1.9 if lv == 0 else 1.7, base=False)
                m.box(xc - .7, y, 2.42, xc + .7, y + h * .75, 2.46, "plaster", (.30, .24, .20), faces="S")
            for k in range(3):
                xc = -4.2 + k * 4.2
                if lv == 0:
                    m.door(xc, y, 2.4, 0, 1.6, 3.4, ("marble", WHITE), (1.0, .85, .6), step=False)
                else:
                    m.window(xc, y + .6, 2.4, 0, 1.5, 2.4, "frame", frame=("marble", WHITE))
        m.cornice(-8.4, -8.8, 8.4, 2.4, 10.6, .55, .4)
        m.hip_roof(-8.2, -8.6, 8.2, 2.2, 11.0, 2.6, .3)
        wins(m, "E", -8.4, 2.0, 8.4, 6.6, 4, 1.1, 2.2, "frame", frame=("marble", WHITE))
        wins(m, "W", -8.4, 2.0, -8.4, 6.6, 4, 1.1, 2.2, "frame", frame=("marble", WHITE))
        wins(m, "N", -8.0, 8.0, -8.8, 6.6, 5, 1.1, 2.2, "frame", frame=("marble", WHITE))
    m.steps(0, 5.4, 14.0, 7, .2, .36, "marble")
    for s in (-1, 1):
        m.statue(s * 8.4, 7.2, 0, 2.2, BRONZE, "metal")


def vault(m, x0, z0, x1, z1, y, rise=None, axis="z", layer="roof", col=WHITE, seg=10, gable=("plaster", CREAM, 0), wins_=True):
    """Tonnengewoelbedach mit grossem Halbrundfenster."""
    if axis == "z":
        r, cx = (x1 - x0) / 2, (x0 + x1) / 2
        rise = rise or r
        an = np.linspace(0, math.pi, seg + 1)
        p = [(cx + (r + .15) * math.cos(a), y + (rise + .15) * math.sin(a)) for a in an]
        for k in range(seg):
            a, c = p[k], p[k + 1]
            na, nc = (math.cos(an[k]), math.sin(an[k]), 0), (math.cos(an[k + 1]), math.sin(an[k + 1]), 0)
            m.quad((a[0], a[1], z1 + .2), (a[0], a[1], z0 - .2), (c[0], c[1], z0 - .2), (c[0], c[1], z1 + .2), layer, col, normals=[na, na, nc, nc])
        for z, s in ((z1, 1), (z0, -1)):
            arc = [(cx + r * math.cos(a), y + rise * math.sin(a)) for a in an]
            if s > 0:
                m.face2d(arc, [], (0, 0, z), (1, 0, 0), (0, 1, 0), *gable)
            else:
                m.face2d([(-q, w) for q, w in arc], [], (0, 0, z), (-1, 0, 0), (0, 1, 0), *gable)
            if wins_:
                r2 = r * .72
                arc = [(cx + r2 * math.cos(a), y + .15 + rise * .72 * math.sin(a)) for a in an]
                if s > 0:
                    m.face2d(arc, [], (0, 0, z + .03), (1, 0, 0), (0, 1, 0), "plaster", DARK, F_WINDOW)
                else:
                    m.face2d([(-q, w) for q, w in arc], [], (0, 0, z - .03), (-1, 0, 0), (0, 1, 0), "plaster", DARK, F_WINDOW)
                for q in (-.33, .33):
                    m.cbox(cx + q * r2 * 1.1, y + .1, z + s * .06, .22, rise * .62, .12, "marble", WHITE)
            # Rand
            for k in range(seg):
                a, c = p[k], p[k + 1]
                e = [(cx + r * .97 * math.cos(an[k]), y + rise * .97 * math.sin(an[k])), (cx + r * .97 * math.cos(an[k + 1]), y + rise * .97 * math.sin(an[k + 1]))]
                q = [(e[0][0], e[0][1], z + s * .2), (a[0], a[1], z + s * .2), (c[0], c[1], z + s * .2), (e[1][0], e[1][1], z + s * .2)]
                m.quad(*(q if s > 0 else q[::-1]), layer="ashlar", col=WHITE)
    else:
        cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
        with m.at(cx, 0, cz, 90):
            vault(m, -(z1 - z0) / 2, -(x1 - x0) / 2, (z1 - z0) / 2, (x1 - x0) / 2, y, rise, "z", layer, col, seg, gable, wins_)


@b("bath_small", 4, 4)
def f(m):
    m.plot(16, 16, "slabs", WHITE)
    m.box(-7.2, 0, -7.2, 1.4, 4.2, .6, "brick", WHITE, faces="NSEW", base=True)
    m.cornice(-7.2, -7.2, 1.4, .6, 4.2, .28, .18, "marble")
    vault(m, -7.1, -7.1, -2.9, .5, 4.45, 2.0, "z", "roof", WHITE, 10, ("brick", WHITE, 0))
    vault(m, -2.9, -7.1, 1.3, .5, 4.45, 2.0, "z", "roof", WHITE, 10, ("brick", WHITE, 0))
    m.cyl(4.4, 0, -4.0, 3.1, 4.4, 22, "brick", WHITE)
    m.lathe([(3.1, 4.4), (3.35, 4.55), (3.35, 4.8), (3.0, 4.85)], 22, "marble", WHITE, x=4.4, z=-4.0)
    m.dome(4.4, 4.8, -4.0, 3.0, 2.3, 22, 6, "roof", WHITE)
    m.lathe([(.5, 7.0), (.5, 7.5), (.35, 7.5)], 10, "marble", WHITE, x=4.4, z=-4.0)
    for k in range(6):
        a = math.radians(-60 + k * 48)
        with m.at(4.4 + math.cos(a) * 3.12, 0, -4.0 - math.sin(a) * 3.12, 90 + math.degrees(a)):
            m.window(0, 2.4, 0, 0, .8, 1.2, "frame")
    portico(m, -7.2, .6, 1.4, 2.6, 2.7, 5, "S", .18, "ionic", wall_y=3.4)
    m.door(-2.9, .14, .6, 0, 1.6, 2.5, step=False)
    m.box(2.2, 0, 1.2, 7.2, .5, 6.6, "marble", WHITE, faces="NSEW")
    m.quad((2.5, .32, 6.3), (6.9, .32, 6.3), (6.9, .32, 1.5), (2.5, .32, 1.5), "water", WHITE, F_WATER)
    chimney(m, -6.4, -6.6, 4.2, 7.6, .8)
    for k in range(3):
        m.tree(-6.4 + k * 2.6, 6.4, "laurel", 3.0)
    m.statue(1.6, 7.0 - .3, 0, 1.6)


@b("thermae", 8, 8)
def f(m):
    m.plot(32, 32, "slabs", WHITE)
    H = 7.4
    m.box(-14.6, 0, -14.6, 14.6, H, 3.0, "brick", WHITE, faces="NSEW", base=True)
    m.cornice(-14.6, -14.6, 14.6, 3.0, H, .45, .3)
    # Mittelhalle mit drei Kreuzgewoelben
    for k in range(3):
        x = -9.0 + k * 6.0
        vault(m, x, -13.2, x + 6.0, .8, H + .4, 4.2, "z", "roof", WHITE, 12, ("brick", WHITE, 0))
    m.box(-9.4, H, -9.4, 9.4, H + 2.6, -3.0, "brick", WHITE, faces="EWT")
    # Kuppelraum
    m.cyl(0, H, -13.0 + 6.4 - .0, 0.01, .01, 4) if False else None
    for s in (-1, 1):
        m.cyl(s * 12.0, 0, -4.4, 3.8, H + 1.8, 22, "brick", WHITE)
        m.lathe([(3.8, H + 1.8), (4.1, H + 2.0), (4.1, H + 2.3), (3.6, H + 2.35)], 22, "marble", WHITE, x=s * 12.0, z=-4.4)
        m.dome(s * 12.0, H + 2.3, -4.4, 3.6, 2.9, 22, 6, "roof", WHITE)
        m.lathe([(.6, H + 5.1), (.6, H + 5.6), (.4, H + 5.6)], 10, "marble", WHITE, x=s * 12.0, z=-4.4)
        m.box(min(s * 14.6, s * 9.4), H + .4, -14.2, max(s * 14.6, s * 9.4), H + 1.6, -8.8, "ashlar", CREAM, faces="NSEWT")
        chimney(m, s * 13.4, -13.2, H + 1.6, H + 5.0, 1.0)
    for sd, a, c, fx, n in (("S", -14.0, 14.0, 3.0, 9), ("N", -14.0, 14.0, -14.6, 9), ("E", -14.0, 2.6, 14.6, 5), ("W", -14.0, 2.6, -14.6, 5)):
        for k in range(n):
            t = a + (c - a) * (k + .5) / n
            if sd == "S" and k in (3, 4, 5):
                continue
            x, z = (t, fx) if sd in "SN" else (fx, t)
            m.window(x, 3.0, z, SIDE[sd], 1.5, 2.8, "frame", frame=("marble", WHITE))
    # Eingangsportikus
    for k in range(6):
        m.column(-5.5 + k * 2.2, .6, 6.2, 6.0, .40, "corinthian", seg=11)
    m.box(-6.4, 0, 3.0, 6.4, .6, 7.0, "marble", WHITE, faces="SEWT")
    m.box(-6.2, 6.6, 3.0, 6.2, 7.5, 6.8, "marble", WHITE, faces="SEWB")
    m.gable_roof(-6.4, 2.4, 6.4, 6.9, 7.5, 2.2, .2, "z", "roof", WHITE, ("marble", WHITE, 0), gover=.2)
    m.sphere(0, 8.4, 6.94, .5, 9, 6, "metal", GOLD)
    m.door(0, .6, 3.0, 0, 2.2, 4.0, ("marble", WHITE), step=False)
    m.steps(0, 7.0, 12.0, 3, .2, .36, "marble")
    # Aussenbecken und Gaerten
    for s in (-1, 1):
        x0, x1 = sorted((s * 6.4, s * 14.6))
        m.box(x0, 0, 6.6, x1, .5, 12.4, "marble", WHITE, faces="NSEW")
        m.quad((x0 + .4, .32, 12.0), (x1 - .4, .32, 12.0), (x1 - .4, .32, 7.0), (x0 + .4, .32, 7.0), "water", WHITE, F_WATER)
        for k in range(3):
            m.statue(x0 + 1.4 + k * 2.8, 13.4, 0, 1.8)
        m.hedge(s * 15.4, 14.9, s * 4.0, 15.4, .7)
        m.tree(s * 3.6, 12.4, "cypress", 8.0)
    m.disc(0, .10, 11.2, 2.4, 20, "mosaic", WHITE, uv01=True)


@b("theater", 7, 6)
def f(m):
    m.plot(28, 24, "slabs", WHITE)
    zc = 3.0
    R0, R1 = 4.6, 13.0
    n = 9
    seg = 26
    prof = []
    for k in range(n):
        r = R0 + (R1 - R0) * k / n
        y = .5 + k * .72
        prof += [(r, y - (.72 if k else .5)), (r, y)] if False else []
    # Raenge als Stufen (Halbkreis nach -z)
    for k in range(n):
        r0, r1 = R0 + (R1 - R0) * k / n, R0 + (R1 - R0) * (k + 1) / n
        y0, y1 = k * .72, (k + 1) * .72
        an = np.linspace(0, math.pi, seg + 1)
        for i in range(seg):
            a, c = an[i], an[i + 1]
            pa = (math.cos(a), -math.sin(a))
            pc = (math.cos(c), -math.sin(c))
            m.quad((pc[0] * r0, y0, zc + pc[1] * r0), (pa[0] * r0, y0, zc + pa[1] * r0), (pa[0] * r0, y1, zc + pa[1] * r0), (pc[0] * r0, y1, zc + pc[1] * r0), "ashlar", WHITE if i % 5 else CREAM, seg=9)
            m.quad((pc[0] * r0, y1, zc + pc[1] * r0), (pa[0] * r0, y1, zc + pa[1] * r0), (pa[0] * r1, y1, zc + pa[1] * r1), (pc[0] * r1, y1, zc + pc[1] * r1), "ashlar", WHITE if i % 5 else (.82, .8, .74), seg=9)
    # Aussenwand mit Arkaden
    seg2 = 13
    H = 8.4
    for i in range(seg2):
        a = math.pi * (i + .5) / seg2
        w = 2 * (R1 + .5) * math.sin(math.pi / seg2 / 2) + .02
        with m.at(math.cos(a) * (R1 + .3), 0, zc - math.sin(a) * (R1 + .3), 90 + math.degrees(a)):
            m.arch_wall(w, H, [(0, w * .55, 2.4, 0), (0, w * .55, 6.0, 4.4)], .7, "ashlar", WHITE, 0, 7, sides=False, trim=("marble", CREAM, .16, .04))
            m.box(-w / 2, 3.9, .35, w / 2, 4.15, .55, "marble", WHITE, faces="STB")
            m.box(-w / 2, H - .1, .35, w / 2, H + .25, .65, "marble", WHITE, faces="STB")
            m.box(-w / 2 - .02, 0, .35, -w / 2 + .35, H, .5, "marble", WHITE, faces="SE")
            m.box(-w * .275, 0, -.3, w * .275, 3.6, -.28, "plaster", DARK, F_WINDOW, faces="S")
    m.disc(0, .12, zc, R0, 24, "mosaic", WHITE, uv01=True)
    # Buehne
    m.box(-11.4, 0, zc + 2.6, 11.4, 1.1, zc + 6.0, "planks", WOOD, faces="NSEWT")
    m.box(-11.8, 0, zc + 6.0, 11.8, 9.4, zc + 8.4, "ashlar", CREAM, faces="NSEW", base=True)
    for lv, (y, h, r) in enumerate(((1.1, 3.6, .24), (5.2, 3.0, .20))):
        for k in range(10):
            m.column(-9.9 + k * 2.2, y, zc + 5.4, h, r, "corinthian", seg=8)
        m.box(-10.6, y + h, zc + 5.0, 10.6, y + h + .4, zc + 6.0, "marble", WHITE, faces="NEWTB")
    for k in range(3):
        with m.at(-6.6 + k * 6.6, 1.1, zc + 6.0, 180):
            m.door(0, 0, 0, 0, 1.6, 2.8, ("marble", WHITE), step=False)
        m.door(-6.6 + k * 6.6, 0, zc + 8.4, 0, 1.6, 2.8, ("marble", WHITE))
    m.cornice(-11.8, zc + 6.0, 11.8, zc + 8.4, 9.4, .4, .3)
    m.shed_roof(-11.6, zc + 5.0, 11.6, zc + 8.4, 9.8, 10.8, "S", .3)
    wins(m, "S", -11.0, 11.0, zc + 8.4, 5.6, 8, 1.0, 1.8, "frame", frame=("marble", WHITE))


def ellipse_arena(m, A, B, a, c, tiers, tier_h, n, seat_rows, orders, attic=False, sand=(1.0, .92, .72), order_col=WHITE, broken=False):
    """Amphitheater: aeussere Ellipse (A,B), Arena (a,c)."""
    H = tiers * tier_h + (tier_h * .85 if attic else 0)
    P = lambda t, ra, rb: (ra * math.cos(t), rb * math.sin(t))
    for i in range(n):
        t0, t1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        p0, p1 = P(t0, A, B), P(t1, A, B)
        mx, mz = (p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2
        w = math.hypot(p1[0] - p0[0], p1[1] - p0[1]) + .03
        ang = math.degrees(math.atan2(p0[1] - p1[1], p1[0] - p0[0]))
        # Normale nach aussen
        nx, nz = math.sin(math.radians(ang)), math.cos(math.radians(ang))
        if nx * mx + nz * mz < 0:
            ang += 180
        with m.at(mx, 0, mz, ang):
            for lv in range(tiers):
                y = lv * tier_h
                with m.at(0, y, -.35):
                    m.arch_wall(w, tier_h, [(0, w * .56, tier_h * .50, 0 if lv == 0 else .55)], .7, "ashlar", WHITE, 0, 6, sides=False, back=False, top=False)
                m.box(-w * .30, y, -1.3, w * .30, y + tier_h * .84, -1.28, "plaster", (.16, .12, .10), F_WINDOW if lv else 0, faces="S")
                m.box(-w / 2 - .01, y + tier_h - .28, 0, w / 2 + .01, y + tier_h, .30, "marble", CREAM, faces="STB", seg=9)
                # Halbsaeule
                r = min(.30, w * .10)
                m.lathe([(r * 1.3, y), (r * 1.3, y + .22), (r, y + .26), (r * .88, y + tier_h - .75), (r * 1.35, y + tier_h - .50), (r * 1.35, y + tier_h - .28)], 6, "marble", WHITE, x=-w / 2, z=0, a0=-90, a1=90) if False else None
                with m.at(-w / 2, 0, 0):
                    m.box(-r, y, 0, r, y + tier_h - .28, .26, "marble", WHITE, faces="SEW", seg=9)
                    m.box(-r * 1.4, y + tier_h - .62, 0, r * 1.4, y + tier_h - .28, .34, "marble", CREAM, faces="SEWB", seg=9)
            if attic:
                y = tiers * tier_h
                h = tier_h * .85
                m.box(-w / 2, y, -.7, w / 2, y + h, 0, "ashlar", WHITE, faces="S")
                if i % 2 == 0:
                    m.window(0, y + h * .30, 0, 0, w * .26, h * .34, "frame", frame=("marble", WHITE))
                else:
                    m.lathe([(.01, 0), (.01, .01)], 3) if False else None
                    with m.at(0, y + h * .48, .06, rx=90):
                        m.cyl(0, -.06, 0, w * .14, .12, 10, "metal", GOLD)
                m.box(-w / 2 - .01, y + h - .3, 0, w / 2 + .01, y + h + .12, .42, "marble", CREAM, faces="STB", seg=9)
                m.beam((-w / 2, y + h * .7, .2), (-w / 2, y + h + 1.5, .2), .14)
    # Mauerkrone und Raenge
    def ellring(ra0, rb0, y0, ra1, rb1, y1, layer, col, seg=n):
        for i in range(seg):
            t0, t1 = 2 * math.pi * i / seg, 2 * math.pi * (i + 1) / seg
            q0, q1, r0, r1 = P(t0, ra0, rb0), P(t1, ra0, rb0), P(t0, ra1, rb1), P(t1, ra1, rb1)
            v = [(q0[0], y0, q0[1]), (q1[0], y0, q1[1]), (r1[0], y1, r1[1]), (r0[0], y1, r0[1])]
            if ra1 < ra0 or (ra1 == ra0 and y1 < y0):
                v = [v[1], v[0], v[3], v[2]]
            m.quad(*v, layer, col if not callable(col) else col(i), seg=9)
    ellring(A, B, H, A - 1.0, B - 1.0, H, "ashlar", CREAM)
    ellring(A - 1.0, B - 1.0, H, A - 1.0, B - 1.0, H * .80, "ashlar", CREAM)
    wall_h = 2.2
    y_top = H * .80
    for k in range(seat_rows):
        f0, f1 = k / seat_rows, (k + 1) / seat_rows
        ra0, rb0 = a + .3 + (A - 1.0 - a - .3) * f0, c + .3 + (B - 1.0 - c - .3) * f0
        ra1, rb1 = a + .3 + (A - 1.0 - a - .3) * f1, c + .3 + (B - 1.0 - c - .3) * f1
        y0 = wall_h + (y_top - wall_h) * f0 if k else wall_h
        y1 = wall_h + (y_top - wall_h) * f1
        cc = (1.0, .98, .93) if k % 4 else (.84, .80, .74)
        ellring(ra0, rb0, y1, ra1, rb1, y1, "ashlar", lambda i, cc=cc: cc if i % 6 else (.72, .68, .62))
        ellring(ra0, rb0, y0, ra0, rb0, y1, "ashlar", (.86, .83, .77))
    ellring(a, c, 0, a, c, wall_h + .6, "marble", (.95, .90, .84))
    ellring(a, c, wall_h + .6, a + .3, c + .3, wall_h + .6, "marble", WHITE)
    ellring(a + .3, c + .3, wall_h + .6, a + .3, c + .3, wall_h, "marble", WHITE)
    # Sandboden in Ringen: nur mit Punkten in der Mitte kommt dort auch Himmelslicht an
    fl = (.02, .35, .65, .86, .96, 1.0)
    for s0, s1 in zip(fl, fl[1:]):
        ellring(a * s0, c * s0, .12, a * s1, c * s1, .12, "dirt", sand)
    return H


@b("amphitheater", 9, 8)
def f(m):
    m.plot(36, 32, "slabs", SAND)
    H = ellipse_arena(m, 17.0, 14.8, 8.4, 6.2, 2, 4.6, 36, 9, ("tuscan", "ionic"))
    for s in (-1, 1):
        with m.at(0, 0, s * 14.7, 0 if s > 0 else 180):
            m.box(-2.6, 0, -.6, 2.6, 7.4, .9, "marble", WHITE, faces="SEWT")
            m.quad((-1.4, 0, .93), (1.4, 0, .93), (1.4, 3.9, .93), (-1.4, 3.9, .93), "door", WHITE, uv=[(0, 1), (1, 1), (1, 0), (0, 0)])
            m.gable_roof(-2.6, -.6, 2.6, .9, 7.4, 1.2, .2, "z", "roof", WHITE, ("marble", WHITE, 0), gover=.12)
    for k in range(8):
        a = k / 8 * 6.283 + .39
        m.flag(math.cos(a) * 16.6, H, math.sin(a) * 14.4, 3.0, 1.4, .8)


@b("colosseum", 14, 12)
def f(m):
    m.plot(56, 48, "slabs", WHITE)
    H = ellipse_arena(m, 27.0, 22.8, 12.6, 9.0, 3, 6.0, 56, 13, ("tuscan", "ionic", "corinthian"), attic=True)
    for s in (-1, 1):
        with m.at(0, 0, s * 22.7, 0 if s > 0 else 180):
            m.box(-3.2, 0, -.8, 3.2, 9.0, 1.4, "marble", WHITE, faces="SEWT")
            for q in (-1, 1):
                m.column(q * 2.5, 0, 1.7, 7.0, .40, "corinthian", seg=10)
            m.box(-3.2, 7.0, 1.2, 3.2, 7.9, 2.2, "marble", WHITE, faces="SEWTB")
            m.quad((-1.7, 0, 1.43), (1.7, 0, 1.43), (1.7, 5.0, 1.43), (-1.7, 5.0, 1.43), "door", WHITE, uv=[(0, 1), (1, 1), (1, 0), (0, 0)])
            m.gable_roof(-3.2, -.8, 3.2, 2.2, 9.0, 1.4, .2, "z", "roof", WHITE, ("marble", WHITE, 0), gover=.12)
            m.statue(0, 1.0, 10.3, 2.4, GOLD, "metal", base=False, pose="adlocutio")
    for k in range(12):
        a = k / 12 * 6.283 + .26
        m.flag(math.cos(a) * 26.4, H, math.sin(a) * 22.2, 3.4, 1.8, 1.0)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.statue(sx * 24.6, sz * 20.6, 0, 3.0, BRONZE, "metal")
            m.tree(sx * 21.0, sz * 22.0, "pine", 9.0)
            m.tree(sx * 26.0, sz * 15.0, "cypress", 9.0)


@b("circus", 8, 22)
def f(m):
    """Circus fuer Wagenrennen, Laengsachse z."""
    W, D = 32, 88
    m.plot(W, D, "dirt", (1.0, .92, .76))
    hw, z0, z1 = 9.4, -30.0, 38.0
    m.ground(-hw, z0, hw, z1, "dirt", (1.0, .90, .68), .12, 5)
    rows = 6
    for s in (-1, 1):
        for k in range(rows):
            xa, xb = s * (hw + .3 + k * .98), s * (hw + .3 + (k + 1) * .98)
            y1 = 1.4 + (k + 1) * .7
            for q in range(17):
                za, zb = z0 + (z1 - z0) * q / 17, z0 + (z1 - z0) * (q + 1) / 17
                a, c = sorted((xa, xb))
                m.quad((a, y1, zb), (c, y1, zb), (c, y1, za), (a, y1, za), "ashlar", WHITE if k % 3 else (.84, .8, .74), seg=9)
                y0 = 1.4 + k * .7 if k else 0
                m.quad(*(((xa, y0, za), (xa, y0, zb), (xa, y1, zb), (xa, y1, za)) if s < 0 else ((xa, y0, zb), (xa, y0, za), (xa, y1, za), (xa, y1, zb))), "ashlar", (.9, .87, .8), seg=9) if False else \
                    m.quad(*(((xa, y0, zb), (xa, y0, za), (xa, y1, za), (xa, y1, zb)) if s > 0 and False else ((xa, y0, za), (xa, y0, zb), (xa, y1, zb), (xa, y1, za)) if s < 0 and False else (((xa, y0, za), (xa, y0, zb), (xa, y1, zb), (xa, y1, za)) if s > 0 else ((xa, y0, zb), (xa, y0, za), (xa, y1, za), (xa, y1, zb)))[::-1] if False else (((xa, y0, za), (xa, y0, zb), (xa, y1, zb), (xa, y1, za)) if s > 0 else ((xa, y0, zb), (xa, y0, za), (xa, y1, za), (xa, y1, zb)))), "ashlar", (.9, .87, .8), seg=9)
        H = 7.4
        xo = s * (hw + .3 + rows * .98 + .3)
        for q in range(17):
            zz = z0 + (z1 - z0) * (q + .5) / 17
            w = (z1 - z0) / 17
            with m.at(xo, 0, zz, 90 * s):
                m.arch_wall(w, H, [(0, w * .55, 3.4, 0)], .6, "ashlar", WHITE, 0, 6, sides=False)
                m.box(-w / 2, H - .3, .3, w / 2, H + .1, .6, "marble", CREAM, faces="STB")
                m.box(-w * .275, 0, -.28, w * .275, 4.4, -.26, "plaster", DARK, faces="S")
    # Rundung (-z)
    seg = 14
    for k in range(rows):
        r0, r1 = hw + .3 + k * .98, hw + .3 + (k + 1) * .98
        y0, y1 = (1.4 + k * .7 if k else 0), 1.4 + (k + 1) * .7
        for i in range(seg):
            a, c = math.pi * i / seg, math.pi * (i + 1) / seg
            pa, pc = (math.cos(a), -math.sin(a)), (math.cos(c), -math.sin(c))
            m.quad((pc[0] * r0, y0, z0 + pc[1] * r0), (pa[0] * r0, y0, z0 + pa[1] * r0), (pa[0] * r0, y1, z0 + pa[1] * r0), (pc[0] * r0, y1, z0 + pc[1] * r0), "ashlar", (.9, .87, .8), seg=9)
            m.quad((pc[0] * r0, y1, z0 + pc[1] * r0), (pa[0] * r0, y1, z0 + pa[1] * r0), (pa[0] * r1, y1, z0 + pa[1] * r1), (pc[0] * r1, y1, z0 + pc[1] * r1), "ashlar", WHITE if k % 3 else (.84, .8, .74), seg=9)
    R = hw + .3 + rows * .98 + .3
    for i in range(seg):
        a = math.pi * (i + .5) / seg
        w = 2 * R * math.sin(math.pi / seg / 2) + .05
        with m.at(math.cos(a) * R, 0, z0 - math.sin(a) * R, 90 + math.degrees(a)):
            m.arch_wall(w, 7.4, [(0, w * .55, 3.4, 0)], .6, "ashlar", WHITE, 0, 6, sides=False)
            m.box(-w / 2, 7.1, .3, w / 2, 7.5, .6, "marble", CREAM, faces="STB")
    pts = [(math.cos(a) * hw, -(z0 - math.sin(a) * hw)) for a in np.linspace(0, math.pi, 15)]
    m.face2d(pts, [], (0, .12, 0), (1, 0, 0), (0, 0, -1), "dirt", (1.0, .90, .68))
    # Spina
    m.box(-1.3, 0, -26.0, 1.3, 1.1, 28.0, "marble", WHITE)
    for z in (-26.0, 28.0):
        for k in range(3):
            m.lathe([(.5, 1.1), (.42, 2.6), (.05, 4.4)], 9, "metal", GOLD, x=-.7 + k * .7, z=z + (.6 if k == 1 else 0))
    m.lathe([(.9, 1.1), (.9, 2.0), (.62, 2.1), (.44, 11.0), (0, 11.9)], 4, "ashlar", (1.0, .82, .70), x=0, z=1.0)
    for z in (-18, -10, 10, 19):
        m.statue(0, z, 1.0, 2.2, BRONZE, "metal")
    # Startboxen
    with m.at(0, 0, 39.4):
        w = 31.0
        m.arch_wall(w, 6.4, [(-13.2 + k * 2.64, 1.8, 2.6, 0) for k in range(11)], 1.4, "ashlar", WHITE, 0, 6, trim=("marble", CREAM, .18, .04))
        m.cornice(-w / 2, -.7, w / 2, .7, 6.4, .4, .3)
        for s in (-1, 1):
            m.box(s * 14.0 - 1.6, 0, -1.8, s * 14.0 + 1.6, 9.6, 1.8, "ashlar", WHITE, faces="NSEW")
            m.hip_roof(s * 14.0 - 1.6, -1.8, s * 14.0 + 1.6, 1.8, 9.6, 1.4, .4)
        for k in range(5):
            m.flag(-10 + k * 5, 6.8, 0, 2.6, 1.4, .8)


@b("basilica", 5, 8)
def f(m):
    m.plot(20, 32, "slabs", WHITE)
    m.box(-9.0, 0, -14.6, 9.0, 1.0, 11.4, "marble", WHITE, faces="NSEWT")
    with m.at(0, 1.0, 0):
        m.box(-8.4, 0, -14.0, 8.4, 6.4, 8.0, "ashlar", CREAM, faces="NSEW", base=True)
        for sd, fx in (("E", 8.4), ("W", -8.4)):
            wins(m, sd, -13.4, 7.4, fx, 2.4, 7, 1.3, 2.6, "frame", frame=("marble", WHITE))
        m.cornice(-8.4, -14.0, 8.4, 8.0, 6.4, .4, .3)
        m.shed_roof(4.6, -14.0, 8.5, 8.0, 6.8, 8.4, "E", .3)
        m.shed_roof(-8.5, -14.0, -4.6, 8.0, 6.8, 8.4, "W", .3)
        m.box(-4.6, 6.4, -14.0, 4.6, 11.6, 8.0, "ashlar", WHITE, faces="NSEW")
        for sd, fx in (("E", 4.6), ("W", -4.6)):
            wins(m, sd, -13.4, 7.4, fx, 9.2, 8, 1.1, 1.7, "frame", frame=("marble", WHITE))
        m.cornice(-4.6, -14.0, 4.6, 8.0, 11.6, .4, .3)
        m.gable_roof(-4.6, -14.0, 4.6, 8.0, 12.0, 2.4, .35, "z", "roof", WHITE, ("marble", WHITE, 0))
        for k in range(8):
            m.column(-7.7 + k * 2.2, 0, 10.6, 5.8, .36, "corinthian", seg=11)
        m.box(-8.4, 5.8, 8.0, 8.4, 6.5, 11.2, "marble", WHITE, faces="SEWB")
        m.shed_roof(-8.4, 8.0, 8.4, 11.2, 6.5, 7.5, "S", .25)
        m.window(0, 9.0, 8.0, 0, 2.6, 2.2, "frame", frame=("marble", WHITE))
        for k in range(3):
            m.door(-5.0 + k * 5.0, 0, 8.0, 0, 2.0, 3.8, ("marble", WHITE), (1.0, .85, .6), step=False)
    m.steps(0, 11.4, 16.0, 5, .2, .36, "marble")
    m.lathe([(4.2, 1.0), (4.2, 7.2), (4.5, 7.4), (4.5, 7.7), (.1, 10.4)], 14, "ashlar", CREAM, x=0, z=-14.0, a0=0, a1=180)
    for s in (-1, 1):
        m.statue(s * 8.6, 14.0, 0, 2.4, BRONZE, "metal")


@b("forum", 8, 8)
def f(m):
    m.plot(32, 32, "slabs", WHITE)
    for s in (-1, 1):
        a, c = sorted((s * 15.4, s * 15.0))
        m.box(a, 0, -15.4, c, 5.6, 12.0, "ashlar", CREAM, faces="NSEWT")
        a, c = sorted((s * 15.0, s * 11.6))
        portico(m, a, -11.6, c, 12.0, 4.0, 11, "W" if s > 0 else "E", .26, "corinthian", wall_y=5.0)
    m.box(-15.4, 0, -15.4, 15.4, 5.6, -15.0, "ashlar", CREAM, faces="NSEWT")
    portico(m, -15.0, -15.0, 15.0, -11.6, 4.0, 13, "S", .26, "corinthian", wall_y=5.0)
    m.disc(0, .10, 0, 5.4, 32, "mosaic", WHITE, uv01=True)
    m.lathe([(1.7, 0), (1.7, .5), (1.4, .5), (1.4, 2.4), (1.7, 2.6), (1.7, 2.9), (.7, 3.0)], 4, "marble", WHITE)
    # Reiterstandbild
    with m.at(0, 2.9, 0, 0, 1.5):
        m.p["bld"], keep = [], m.p["bld"]
        animal(m, 0, 0, "horse", 0)
        new = m.p["bld"]
        for q in new:
            q[3][:, :3] = GOLD
            q[4][:, 0] = LAYERS["metal"]
        m.p["bld"] = keep + new
        m.statue(0, 0, 1.45, 1.25, GOLD, "metal", base=False, pose="adlocutio")
    # Rostra
    m.box(-4.6, 0, 9.0, 4.6, 1.6, 12.0, "marble", WHITE)
    for k in range(5):
        m.lathe([(.22, 0), (.05, .9)], 6, "metal", BRONZE, x=0, z=0) if False else None
        with m.at(-3.6 + k * 1.8, .8, 9.0, 180, rx=90):
            m.lathe([(.26, 0), (.20, .5), (.03, 1.1)], 6, "metal", BRONZE)
    m.steps(0, 12.0, 5.0, 5, .32, .34, "marble")
    for s in (-1, 1):
        for z in (-8.0, -2.6, 2.6, 8.0):
            m.statue(s * 9.2, z, 0, 2.0, WHITE if abs(z) < 5 else BRONZE, "marble" if abs(z) < 5 else "metal", ry=-90 * s)
        m.column(s * 7.6, 0, 11.0, 9.0, .55, "corinthian", seg=14)
        m.statue(s * 7.6, 11.0, 8.9, 2.2, GOLD, "metal", base=False, pose="adlocutio")
        m.tree(s * 13.4, 14.2, "laurel", 4.2)
        m.brazier(s * 5.4, 6.4, 0, 1.4, 1.3)


@b("palace", 8, 8)
def f(m):
    """Statthalterpalast."""
    m.plot(32, 32, "slabs", WHITE)
    wc = (1.0, .95, .86)
    m.box(-15.2, 0, -15.2, 15.2, 1.2, 6.0, "marble", WHITE, faces="NSEWT")
    with m.at(0, 1.2, 0):
        # Hauptbau
        m.box(-9.0, 0, -14.6, 9.0, 10.4, -4.0, "ashlar", wc, faces="NSEW", base=True)
        for y in (1.6, 6.2):
            wins(m, "N", -8.6, 8.6, -14.6, y, 6, 1.1, 2.3, "frame", frame=("marble", WHITE))
            wins(m, "S", -8.6, 8.6, -4.0, y, 7, 1.1, 2.3, "frame", frame=("marble", WHITE), skip=(3,) if y < 2 else ())
        m.cornice(-9.0, -14.6, 9.0, -4.0, 5.2, .3, .2, "marble", WHITE, False)
        m.cornice(-9.0, -14.6, 9.0, -4.0, 10.4, .55, .42)
        m.hip_roof(-8.8, -14.4, 8.8, -4.2, 10.9, 3.0, .3)
        # Seitenfluegel
        for s in (-1, 1):
            a, c = sorted((s * 15.0, s * 9.0))
            m.box(a, 0, -14.6, c, 7.0, 5.4, "ashlar", wc, faces="NSEW", base=True)
            wins(m, "E" if s > 0 else "W", -14.0, 5.0, s * 15.0, 2.0, 7, 1.0, 2.0, "frame", frame=("marble", WHITE))
            wins(m, "W" if s > 0 else "E", -3.0, 5.0, s * 9.0, 2.0, 3, 1.0, 2.0, "frame", frame=("marble", WHITE))
            m.window((a + c) / 2, 2.0, 5.4, 0, 2.2, 2.6, "frame", frame=("marble", WHITE))
            m.cornice(a, -14.6, c, 5.4, 7.0, .45, .34)
            m.hip_roof(a + .1, -14.5, c - .1, 5.3, 7.4, 2.0, .3)
            m.banner((a + c) / 2 - 2.0, 2.4, 5.45, 0, 1.0, 3.0)
            m.banner((a + c) / 2 + 2.0, 2.4, 5.45, 0, 1.0, 3.0)
            # Tuerme
            m.box(s * 15.2 - 2.0 if s > 0 else s * 15.2 - .0, 0, -15.0, s * 15.2 if s > 0 else s * 15.2 + 2.0, 0.01, -14.0, "ashlar") if False else None
        # Portikus mit Giebel
        for k in range(6):
            m.column(-5.6 + k * 2.24, 0, -.4, 9.0, .52, "corinthian", seg=12)
        m.box(-6.4, 9.0, -4.0, 6.4, 10.2, .3, "marble", WHITE, faces="SEWB")
        m.cornice(-6.4, -4.0, 6.4, .3, 10.2, .45, .34)
        m.gable_roof(-6.5, -7.0, 6.5, .4, 10.65, 2.8, .2, "z", "roof", WHITE, ("marble", WHITE, 0), gover=.2)
        m.sphere(0, 11.8, .44, .7, 10, 6, "metal", GOLD)
        for s in (-1, 1):
            m.sphere(s * 2.0, 11.4, .44, .4, 9, 6, "metal", GOLD)
        m.statue(0, 0, 13.3, 2.6, GOLD, "metal", base=False, pose="adlocutio")
        m.door(0, 0, -4.0, 0, 2.6, 5.0, ("marble", WHITE), (1.0, .8, .5), step=False)
        m.quad((-9.0, .02, 6.0), (9.0, .02, 6.0), (9.0, .02, -4.0), (-9.0, .02, -4.0), "marble", CREAM)
    m.steps(0, 6.0, 17.0, 6, .2, .4, "marble")
    # Ehrenhof mit Wasserbecken und Gaerten
    m.box(-2.6, 0, 9.4, 2.6, .5, 14.8, "marble", WHITE, faces="NSEW")
    m.quad((-2.3, .34, 14.5), (2.3, .34, 14.5), (2.3, .34, 9.7), (-2.3, .34, 9.7), "water", WHITE, F_WATER)
    m.statue(0, 12.1, 0, 2.0, BRONZE, "metal")
    for s in (-1, 1):
        x0, x1 = sorted((s * 4.0, s * 15.2))
        m.ground(x0, 9.2, x1, 15.2, "hedge", (1.0, 1.08, .8), .10)
        for (xa, za, xb, zb) in ((x0, 9.2, x1, 9.6), (x0, 14.8, x1, 15.2), (x0, 9.2, x0 + .4, 15.2), (x1 - .4, 9.2, x1, 15.2)):
            m.hedge(xa, za, xb, zb, .7)
        for k in range(3):
            m.tree(s * (5.6 + k * 4.0), 12.2, "cypress", 8.0)
            m.tuft(s * (7.6 + k * 3.6), 12.2, "flowers", 1.8, 1.0, 0, 3)
        m.flag(s * 3.4, 0, 8.6, 7.0, 1.8, 1.0)


@b("senate", 5, 6)
def f(m):
    m.plot(20, 24, "slabs", WHITE)
    m.box(-8.4, 0, -11.0, 8.4, 1.6, 6.4, "marble", WHITE, faces="NSEWT")
    with m.at(0, 1.6, 0):
        m.box(-7.6, 0, -10.4, 7.6, 11.4, 3.0, "brick", (1.0, .94, .90), faces="NSEW", base=True)
        for s in (-1, 1):
            for z in (-10.4, 3.0):
                m.cbox(s * 7.6, 0, z, 1.6, 11.4, 1.6, "ashlar", WHITE)
        for k in range(3):
            m.window(-4.2 + k * 4.2, 6.6, 3.0, 0, 1.9, 2.8, "frame", frame=("marble", WHITE))
            m.window(-4.2 + k * 4.2, 6.6, -10.4, 180, 1.9, 2.8, "frame", frame=("marble", WHITE))
        wins(m, "E", -9.4, 2.0, 7.6, 6.6, 4, 1.4, 2.4, "frame", frame=("marble", WHITE))
        wins(m, "W", -9.4, 2.0, -7.6, 6.6, 4, 1.4, 2.4, "frame", frame=("marble", WHITE))
        m.cornice(-7.8, -10.6, 7.8, 3.2, 11.4, .6, .5)
        m.gable_roof(-7.8, -10.6, 7.8, 3.2, 12.0, 3.0, .4, "z", "roof", WHITE, ("ashlar", WHITE, 0))
        for k in range(6):
            m.column(-7.0 + k * 2.8, 0, 5.6, 4.6, .32, "ionic", seg=11)
        m.box(-7.8, 4.6, 3.0, 7.8, 5.2, 6.2, "marble", WHITE, faces="SEWTB")
        m.door(0, 0, 3.0, 0, 2.4, 4.0, ("marble", WHITE), (1.0, .75, .42), step=False)
    m.steps(0, 6.4, 14.0, 8, .2, .36, "marble")
    for s in (-1, 1):
        m.statue(s * 8.6, 9.0, 0, 2.4, GOLD, "metal")
        m.banner(s * 5.4, 7.0, 3.1, 0, 1.0, 3.2)


@b("hospital", 4, 5)
def f(m):
    m.plot(16, 20, "slabs", WHITE)
    for (x0, z0, x1, z1, ax) in ((-7.6, -9.4, 7.6, -5.0, "x"), (-7.6, -5.0, -3.6, 8.8, "z"), (3.6, -5.0, 7.6, 8.8, "z")):
        house(m, x0, z0, x1, z1, 3.8, 1, ax, 1.3, WHITE, (.40, .52, .50), door=None, shutter=(.42, .60, .58), wn=1 if ax == "z" else 5, skipw=("N",) if ax == "z" else ())
    portico(m, -3.6, -5.0, 3.6, -3.0, 2.6, 4, "S", .16, "tuscan", wall_y=3.4)
    m.door(0, .14, -5.0, 0, 1.4, 2.3, step=False)
    m.ground(-3.4, -2.6, 3.4, 8.6, "hedge", (1.0, 1.08, .82), .10)
    m.cyl(0, 0, 3.0, 1.2, .5, 14, "marble", WHITE)
    m.disc(0, .42, 3.0, 1.0, 14, "water", WHITE, F_WATER)
    m.statue(0, 0, 0, 1.8) if False else m.statue(0, 3.0, .1, 1.5)
    for s in (-1, 1):
        for k in range(3):
            m.tuft(s * 2.6, 0 + k * 3.0, "herbs", 1.4, 1.0, 0, 3)
    m.tree(0, 7.4, "laurel", 3.6)


@b("vigiles", 3, 3)
def f(m):
    m.plot(12, 12, "slabs", SAND)
    house(m, -5.3, -5.3, 5.3, -.4, 4.6, 1, "x", 1.4, (.90, .50, .36), (.46, .12, .10), door=None, shutter=CREAM, wn=3)
    for k in range(2):
        m.door(-2.7 + k * 3.4, .05, -.4, 0, 2.2, 2.9, col=(.9, .35, .25))
    m.box(2.9, 0, -5.4, 5.4, 9.0, -2.9, "brick", WHITE, faces="NSEW")
    m.cornice(2.9, -5.4, 5.4, -2.9, 9.0, .3, .2)
    for a in range(4):
        with m.at(4.15, 0, -4.15, a * 90):
            m.window(0, 6.8, 1.25, 0, 1.0, 1.4, "frame")
    m.hip_roof(2.9, -5.4, 5.4, -2.9, 9.3, 1.2, .4)
    m.sphere(4.15, 8.2, -2.4, .3, 8, 5, "metal", BRONZE) if False else None
    with m.at(-2.4, 0, 3.0, 15):
        m.cart(0, 0, 0)
        m.lathe([(.55, .66), (.6, 1.4), (.5, 1.4)], 12, "planks", WOOD)
        m.disc(0, 1.34, 0, .52, 12, "water", WHITE, F_WATER)
    for k in range(5):
        m.lathe([(.16, 0), (.21, .36)], 8, "cloth", (.55, .36, .22), x=1.4 + k * .55, z=.6)
    m.box(2.6, 0, 2.6, 5.2, .7, 4.8, "ashlar", WHITE, faces="NSEW")
    m.quad((2.8, .55, 4.6), (5.0, .55, 4.6), (5.0, .55, 2.8), (2.8, .55, 2.8), "water", WHITE, F_WATER)
    for k in range(2):
        m.beam((-5.2 + k * .5, 0, 1.0), (-5.2 + k * .5, 4.2, -.2), .08)
    for k in range(8):
        m.beam((-5.2, .5 + k * .45, .85 - k * .13), (-4.7, .5 + k * .45, .85 - k * .13), .05)


# =================================================================== MILITAER
def tent(m, x, z, ry=0, w=3.4, d=4.2, col=(.92, .84, .68)):
    with m.at(x, 0, z, ry):
        h = 2.5
        for s in (-1, 1):
            q = [(s * w / 2, .1, d / 2), (s * w / 2, .1, -d / 2), (0, h, -d / 2), (0, h, d / 2)]
            m.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "cloth", col)
        m.tri((-w / 2, .1, d / 2), (w / 2, .1, d / 2), (0, h, d / 2), "cloth", [c * .92 for c in col])
        m.tri((w / 2, .1, -d / 2), (-w / 2, .1, -d / 2), (0, h, -d / 2), "cloth", [c * .92 for c in col])
        m.tri((-.5, .1, d / 2 + .02), (.5, .1, d / 2 + .02), (0, 1.9, d / 2 + .02), "plaster", DARK)


@b("castra", 8, 8)
def f(m):
    m.plot(32, 32, "dirt", (.98, .92, .82))
    a = 14.6
    H = 3.8
    # Palisade
    for s in range(4):
        with m.at(0, 0, 0, s * 90):
            parts = [(-a, a)] if s else [(-a, -3.0), (3.0, a)]
            for (xa, xb) in parts:
                m.box(xa, 0, a - .5, xb, .9, a + .5, "rubble", WHITE, faces="NSEWT")
                n = int((xb - xa) / .42)
                for k in range(n):
                    x = xa + (xb - xa) * (k + .5) / n
                    hh = H + m.rng.uniform(-.12, .12)
                    m.lathe([(.21, .9), (.20, hh), (0, hh + .35)], 5, "timber", WOOD, x=x, z=a)
                m.box(xa, 2.3, a - 1.3, xb, 2.42, a - .2, "planks", WOOD, faces="NSTB")
    # Ecktuerme
    for sx in (-1, 1):
        for sz in (-1, 1):
            with m.at(sx * a, 0, sz * a):
                for px in (-1, 1):
                    for pz in (-1, 1):
                        m.cyl(px * 1.3, 0, pz * 1.3, .2, 6.6, 7, "timber", WOOD)
                m.box(-1.6, 4.6, -1.6, 1.6, 4.8, 1.6, "planks", WOOD, faces="NSEWTB")
                m.box(-1.6, 4.8, -1.6, 1.6, 5.6, 1.6, "planks", WOOD, faces="NSEW")
                m.hip_roof(-1.6, -1.6, 1.6, 1.6, 6.6, 1.3, .4)
    # Tor
    for s in (-1, 1):
        m.box(s * 3.0 - 1.1, 0, a - 1.3, s * 3.0 + 1.1, 6.0, a + 1.3, "planks", WOOD, faces="NSEW", base=True)
        m.hip_roof(s * 3.0 - 1.1, a - 1.3, s * 3.0 + 1.1, a + 1.3, 6.0, 1.2, .35)
        m.banner(s * 3.0, 2.4, a + 1.36, 0, .9, 2.4)
    m.box(-1.9, 4.2, a - .5, 1.9, 5.2, a + .5, "planks", WOOD, faces="NSEWTB")
    # Principia
    house(m, -5.0, -12.6, 5.0, -7.4, 4.2, 1, "x", 1.6, CREAM, POMPEI, shutter=RED, wn=5, wstyle="frame")
    portico(m, -5.0, -7.4, 5.0, -5.4, 2.8, 5, "S", .18, "tuscan", wall_y=3.6)
    m.flag(-6.2, 0, -5.0, 7.0, 1.8, 1.0)
    m.flag(6.2, 0, -5.0, 7.0, 1.8, 1.0)
    # Mannschaftsbaracken
    for s in (-1, 1):
        for k in range(2):
            house(m, min(s * 13.2, s * 6.4), -3.6 + k * 5.4, max(s * 13.2, s * 6.4), -.2 + k * 5.4, 2.8, 1, "x", 1.1, (.94, .88, .76), RED, shutter=(.5, .4, .3), wn=3)
        for k in range(2):
            tent(m, s * (8.4 + k * 4.0), 9.6, 180 if False else 0)
    for k in range(3):
        m.lathe([(.10, 0), (.10, 1.2)], 6, "timber", WOOD, x=-2.4 + k * 2.4, z=6.4)
        m.lathe([(.25, .8), (.28, 1.6), (.10, 1.75)], 8, "thatch", WHITE, True, x=-2.4 + k * 2.4, z=6.4)
    rack(m, -3.4, 2.2, 90, 2.6, 1.7, "spears")
    rack(m, 3.4, 2.2, -90, 2.6, 1.7, "shields")
    m.brazier(0, 1.0, 0, 1.2, 1.2)


@b("archery_range", 4, 6)
def f(m):
    m.plot(16, 24, "dirt", (.98, .95, .82))
    house(m, -7.2, 5.6, 7.2, 10.4, 3.2, 1, "x", 1.4, CREAM, RED, door="N", shutter=RED, wn=4)
    portico(m, -7.2, 3.6, 7.2, 5.6, 2.4, 6, "N", .13, "plain", base=False, wall_y=2.9)
    for k in range(4):
        x = -5.4 + k * 3.6
        for s in (-1, 1):
            m.beam((x + s * .6, 0, -9.6), (x, 2.2, -10.0), .1)
        m.beam((x, 0, -10.8), (x, 2.2, -10.0), .1)
        with m.at(x, 1.35, -9.72, rx=80):
            m.cyl(0, 0, 0, .8, .22, 16, "thatch", WHITE)
            for r, c in ((.68, RED), (.48, WHITE), (.30, RED), (.14, GOLD)):
                m.disc(0, .225 + (.7 - r) * .02, 0, r, 14, "cloth", c)
        for q in range(3):
            m.beam((x + m.rng.uniform(-.4, .4), 1.5 + m.rng.uniform(-.3, .3), -9.5), (x + m.rng.uniform(-.4, .4), 1.55, -8.8), .03)
    m.fence([(-7.4, 3.0), (-7.4, -11.4), (7.4, -11.4), (7.4, 3.0)], 1.2, 2.4)
    rack(m, -5.4, 2.6, 0, 3.0, 1.6, "spears")
    m.banner(0, 2.9, 5.5, 180, .9, 1.4) if False else None
    m.flag(6.6, 0, 2.8, 6.0)


@b("stables", 5, 5)
def f(m):
    m.plot(20, 20, "dirt", (.98, .92, .80))
    m.box(-9.2, 0, -9.2, 9.2, 3.4, -4.8, "plaster", CREAM, F_TINT, faces="NSEW", base=True)
    for k in range(6):
        x = -7.7 + k * 3.08
        m.quad((x - 1.1, .05, -4.77), (x + 1.1, .05, -4.77), (x + 1.1, 2.6, -4.77), (x - 1.1, 2.6, -4.77), "plaster", DARK, F_WINDOW)
        m.box(x - 1.1, 0, -4.8, x + 1.1, 1.2, -4.7, "planks", (.72, .30, .22), faces="SEWT")
        if k % 2 == 0:
            animal(m, x, -5.4, "horse", 0)
    m.gable_roof(-9.2, -9.2, 9.2, -4.8, 3.4, 1.7, .9, "x", "roof", WHITE, ("plaster", CREAM, F_TINT))
    m.ground(-9.0, -2.4, 9.0, 9.0, "dirt", (1.0, .90, .72), .10)
    m.fence([(-9.0, 9.0), (-9.0, -2.4), (9.0, -2.4), (9.0, 9.0), (2.0, 9.0)], 1.2, 2.2)
    m.fence([(-9.0, 9.0), (-2.0, 9.0)], 1.2, 2.2)
    for x, z, r in ((-4.4, 2.0, 30), (3.6, 4.0, 200), (5.6, .4, 120)):
        animal(m, x, z, "horse", r)
    m.sphere(-7.6, .1, 7.4, 1.0, 9, 4, "thatch", WHITE, sy=.8)
    m.box(-1.4, 0, 6.8, 1.6, .55, 7.5, "timber", DWOOD)
    m.quad((-1.3, .48, 7.4), (1.5, .48, 7.4), (1.5, .48, 6.9), (-1.3, .48, 6.9), "water", WHITE, F_WATER)
    m.banner(0, 1.2, -4.66, 0, .01, .01) if False else None
    m.flag(8.6, 0, 8.6, 6.0)


@b("ballista_tower", 2, 2)
def f(m):
    m.box(-3.4, -2, -3.4, 3.4, 1.2, 3.4, "ashlar", (.92, .9, .85), faces="NSEWT")
    m.box(-3.1, 1.2, -3.1, 3.1, 8.6, 3.1, "ashlar", WHITE, faces="NSEW", base=True)
    m.cornice(-3.1, -3.1, 3.1, 3.1, 8.6, .45, .40)
    for s in range(4):
        with m.at(0, 0, 0, s * 90):
            merlons(m, -3.4, 3.4, 3.3, 9.05, .4)
            m.window(0, 4.8, 3.1, 0, .5, 1.3, "frame")
    m.door(0, 1.2, 3.12, 0, 1.2, 2.1, step=False)
    m.steps(0, 3.4, 1.8, 4, .3, .28)
    with m.at(0, 9.05, 0):
        m.beam((0, 0, 0), (0, 1.0, 0), .4)
        m.beam((0, 1.1, -1.5), (0, 1.4, 1.5), .3)
        for s in (-1, 1):
            m.cbox(s * .42, 1.0, 1.0, .26, .8, .26, "metal", BRONZE)
            m.beam((s * .42, 1.4, 1.1), (s * 1.8, 1.4, .4), .10)
            m.beam((s * 1.8, 1.4, .4), (0, 1.35, -1.0), .03, .03, "cloth", (.8, .7, .5))
        m.beam((0, 1.45, -1.0), (0, 1.6, 2.0), .06)
    m.flag(-2.6, 9.0, -2.6, 4.0)


@b("naval_base", 5, 7)
def f(m):
    """Schiffshaeuser fuer Kriegsschiffe."""
    m.box(-9.7, -5, -13.6, 9.7, .9, 1.0, "ashlar", WHITE, faces="NSEW", seg=4)
    m.quad((-9.7, .9, 1.0), (9.7, .9, 1.0), (9.7, .9, -13.6), (-9.7, .9, -13.6), "slabs", WHITE)
    for k in range(4):
        x = -9.0 + k * 6.0
        m.box(x - .55, -5, 1.0, x + .55, .9, 13.4, "ashlar", WHITE, faces="NSEWT", seg=4)
        for q in range(5):
            m.column(x, .9, 2.0 + q * 2.7, 4.2, .28, "tuscan", seg=8)
        m.box(x - .35, 5.1, 1.0, x + .35, 5.5, 13.4, "ashlar", WHITE, faces="NSEWTB", seg=4)
    for k in range(3):
        x = -9.0 + k * 6.0
        m.gable_roof(x, 1.0, x + 6.0, 13.4, 5.5, 1.7, .1, "z", "roof", WHITE, ("ashlar", WHITE, 0), gover=.25)
    with m.at(0, .9, 0):
        house(m, -8.8, -13.0, 8.8, -7.6, 5.8, 2, "x", 1.6, CREAM, RED, shutter=RED, wn=6, wstyle="frame")
        portico(m, -8.8, -7.6, 8.8, -5.4, 2.8, 8, "S", .2, "tuscan")
        for s in (-1, 1):
            m.flag(s * 9.0, 0, -4.4, 8.0, 2.0, 1.1)
            rack(m, s * 5.6, -3.0, 0, 3.0, 1.7, "shields")
        for k in range(5):
            m.beam((-2.2, .2 + k * .16, -3.4 + k * .1), (3.4, .2 + k * .16, -3.4 + k * .1), .09)
        m.statue(0, -1.4, 0, 2.2, BRONZE, "metal", pose="adlocutio")


# ================================================================= ZIERBAUTEN
@b("garden", 3, 3)
def f(m):
    m.plot(12, 12, "hedge", (1.0, 1.08, .80), side=("ashlar", WHITE))
    m.ground(-.9, -5.6, .9, 5.6, "slabs", WHITE, .12)
    m.ground(-5.6, -.9, 5.6, .9, "slabs", WHITE, .125)
    m.lathe([(1.9, .1), (1.9, .6), (1.55, .6), (1.55, .3)], 20, "marble", WHITE)
    m.disc(0, .48, 0, 1.6, 20, "water", WHITE, F_WATER)
    m.lathe([(.3, .3), (.2, 1.2), (.7, 1.5), (.62, 1.5)], 12, "marble", WHITE, True)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.hedge(sx * 1.3, sz * 5.5, sx * 5.5, sz * 5.1, .6)
            m.hedge(sx * 5.1, sz * 1.3, sx * 5.5, sz * 5.1, .6)
            m.hedge(sx * 1.3, sz * 1.7, sx * 1.7, sz * 5.1, .6)
            m.tree(sx * 3.4, sz * 3.4, "cypress" if sx * sz > 0 else "laurel", 5.6 if sx * sz > 0 else 3.8)
            for k in range(3):
                m.tuft(sx * (2.4 + k * .9), sz * 2.3, "flowers", 1.1, .7, .1, 2)


@b("flowerbed", 1, 1)
def f(m):
    m.box(-1.8, 0, -1.8, 1.8, .32, 1.8, "ashlar", WHITE, faces="NSEW")
    m.quad((-1.7, .30, 1.7), (1.7, .30, 1.7), (1.7, .30, -1.7), (-1.7, .30, -1.7), "dirt", (.6, .48, .38))
    for a in range(4):
        for q in range(4):
            m.tuft(-1.2 + a * .8, -1.2 + q * .8, "flowers" if (a + q) % 3 else "herbs", 1.0, .75, .28, 2)


@b("hedge_deco", 1, 1)
def f(m):
    m.quad((-2, .06, 2), (2, .06, 2), (2, .06, -2), (-2, .06, -2), "hedge", (1.0, 1.08, .80))
    m.hedge(-1.9, -1.9, 1.9, -1.4, .9)
    m.hedge(-1.9, 1.4, 1.9, 1.9, .9)
    m.lathe([(.7, .1), (.78, .8), (.5, 1.5), (0, 1.75)], 10, "hedge", WHITE, True)


@b("cypress_deco", 1, 1)
def f(m):
    m.quad((-2, .06, 2), (2, .06, 2), (2, .06, -2), (-2, .06, -2), "hedge", (1.0, 1.08, .80))
    m.tree(0, 0, "cypress", 8.4)
    m.lathe([(.9, 0), (.9, .3), (.7, .3)], 12, "ashlar", WHITE)


@b("pine_deco", 1, 1)
def f(m):
    m.quad((-2, .06, 2), (2, .06, 2), (2, .06, -2), (-2, .06, -2), "hedge", (1.0, 1.08, .80))
    m.tree(0, 0, "pine", 9.0)


@b("palm_deco", 1, 1)
def f(m):
    m.quad((-2, .06, 2), (2, .06, 2), (2, .06, -2), (-2, .06, -2), "slabs", WHITE)
    m.lathe([(1.0, 0), (1.0, .35), (.8, .35), (.8, .2)], 12, "marble", WHITE)
    m.tree(0, 0, "palm", 7.0)


@b("statue_deco", 1, 1)
def f(m):
    m.plot(4, 4, "slabs", WHITE, m=.1)
    m.steps(0, 0, 2.6, 1, .16, 1.3, "marble") if False else None
    m.cbox(0, 0, 0, 2.6, .25, 2.6, "marble", WHITE)
    m.statue(0, 0, .25, 2.4, pose="adlocutio")


@b("gold_statue", 1, 1)
def f(m):
    m.plot(4, 4, "slabs", WHITE, m=.1)
    m.cbox(0, 0, 0, 2.8, .3, 2.8, "marble", WHITE)
    m.cbox(0, .3, 0, 2.0, .3, 2.0, "marble", CREAM)
    m.statue(0, 0, .6, 2.8, GOLD, "metal", pose="adlocutio")


@b("obelisk", 1, 1)
def f(m):
    m.plot(4, 4, "slabs", WHITE, m=.1)
    m.cbox(0, 0, 0, 3.0, .35, 3.0, "marble", WHITE)
    m.cbox(0, .35, 0, 2.0, 1.6, 2.0, "marble", CREAM)
    with m.at(0, 0, 0, 45):
        m.lathe([(1.0, 1.95), (.70, 11.2), (0, 12.4)], 4, "ashlar", (1.0, .78, .66))
    m.sphere(0, 12.5, 0, .22, 8, 6, "metal", GOLD)


@b("victory_column", 2, 2)
def f(m):
    """Siegessaeule mit umlaufendem Reliefband."""
    m.plot(8, 8, "slabs", WHITE, m=.1)
    m.cbox(0, 0, 0, 5.6, .5, 5.6, "marble", WHITE)
    m.cbox(0, .5, 0, 4.0, 3.6, 4.0, "marble", WHITE)
    m.cornice(-2.0, -2.0, 2.0, 2.0, 4.1, .4, .3)
    m.door(0, .5, 2.02, 0, 1.1, 2.0, ("marble", WHITE), step=False)
    m.lathe([(1.75, 4.5), (1.8, 4.9), (1.5, 5.2)], 18, "marble", WHITE, True)
    n, turns = 90, 9
    H0, H1 = 5.2, 20.5
    m.lathe([(1.42, H0), (1.32, H1)], 18, "marble", CREAM)
    for k in range(n):
        t0, t1 = k / n, (k + 1) / n
        a0, a1 = t0 * turns * 6.283, t1 * turns * 6.283
        y0, y1 = H0 + (H1 - H0 - 1.2) * t0, H0 + (H1 - H0 - 1.2) * t1
        r = 1.46 - .1 * t0
        p0, p1 = (math.cos(a0) * r, -math.sin(a0) * r), (math.cos(a1) * r, -math.sin(a1) * r)
        m.quad((p0[0], y0, p0[1]), (p1[0], y1, p1[1]), (p1[0], y1 + 1.05, p1[1]), (p0[0], y0 + 1.05, p0[1]), "terracotta", (1.0, .96, .90) if k % 2 else (.86, .80, .72))
    m.lathe([(1.32, H1), (1.7, H1 + .5), (1.7, H1 + .8)], 18, "marble", WHITE, True)
    m.cbox(0, H1 + .8, 0, 3.4, .4, 3.4, "marble", WHITE, faces="NSEWTB")
    m.lathe([(.9, H1 + 1.2), (.9, H1 + 2.0), (0, H1 + 2.2)], 12, "marble", WHITE)
    m.statue(0, 0, H1 + 2.1, 3.0, GOLD, "metal", base=False, pose="adlocutio")


@b("triumphal_arch", 4, 2)
def f(m):
    m.plot(16, 8, "slabs", WHITE, m=.05)
    for z, ry in ((2.2, 0), (-2.2, 180)):
        with m.at(0, 0, z, ry):
            m.arch_wall(14.0, 9.6, [(0, 4.2, 4.6, 0), (-4.7, 2.2, 2.9, 0), (4.7, 2.2, 2.9, 0)], .8, "marble", WHITE, 0, 12, sides=False, back=False, top=False, trim=("ashlar", CREAM, .3, .08))
            for x in (-6.4, -3.0, 3.0, 6.4):
                m.column(x, 0, 1.0, 8.4, .38, "corinthian", seg=11)
                m.cbox(x, 8.4, .8, 1.2, .8, 1.2, "marble", WHITE, faces="NSEWT")
                m.statue(x, .9, 9.2, 1.7, BRONZE, "metal", base=False)
    m.box(-7.0, 0, -2.6, 7.0, 9.6, 2.6, "marble", WHITE, faces="EW")
    an = np.linspace(0, math.pi, 13)
    for xc, bw, sp in ((0, 4.2, 4.6), (-4.7, 2.2, 2.9), (4.7, 2.2, 2.9)):
        r = bw / 2
        p = [(xc + r * math.cos(a), sp + r * math.sin(a)) for a in an]
        for (xa, ya), (xb, yb) in zip(p[:-1], p[1:]):
            m.quad((xa, ya, -2.0), (xa, ya, 2.0), (xb, yb, 2.0), (xb, yb, -2.0), "marble", CREAM)
        for s in (-1, 1):
            q = [(xc + s * r, 0, -2.0), (xc + s * r, 0, 2.0), (xc + s * r, sp, 2.0), (xc + s * r, sp, -2.0)]
            m.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]])[::-1] if False else (q if s > 0 else [q[1], q[0], q[3], q[2]]), "marble", CREAM) if False else \
                m.quad(*([q[1], q[0], q[3], q[2]] if s > 0 else q), "marble", CREAM)
    m.cornice(-7.0, -2.6, 7.0, 2.6, 9.6, .6, .5)
    m.box(-6.6, 10.2, -2.3, 6.6, 13.0, 2.3, "marble", WHITE, faces="NSEW")
    m.box(-4.0, 10.7, -2.36, 4.0, 12.5, 2.36, "metal", (.62, .50, .30), faces="NS")
    m.cornice(-6.6, -2.3, 6.6, 2.3, 13.0, .4, .3)
    # Quadriga
    with m.at(0, 13.4, .2):
        m.p["bld"], keep = [], m.p["bld"]
        for k in range(4):
            animal(m, -1.5 + k * 1.0, .8, "horse", 0)
        m.cbox(0, .4, -1.3, 1.6, .9, 1.2, "metal", GOLD)
        new = m.p["bld"]
        for q in new:
            q[3][:, :3] = GOLD
            q[4][:, 0] = LAYERS["metal"]
        m.p["bld"] = keep + new
        m.statue(0, -1.3, .8, 2.0, GOLD, "metal", base=False, pose="adlocutio")


@b("pergola", 2, 2)
def f(m):
    m.plot(8, 8, "slabs", WHITE, m=.1)
    for sx in (-1, 1):
        for z in (-3.0, 0, 3.0):
            m.column(sx * 2.8, 0, z, 2.7, .17, "tuscan", seg=8)
        m.beam((sx * 2.8, 2.8, -3.5), (sx * 2.8, 2.8, 3.5), .18)
    for k in range(8):
        m.beam((-3.3, 2.95, -3.2 + k * .92), (3.3, 2.95, -3.2 + k * .92), .10)
    for k in range(12):
        m.card((m.rng.uniform(-2.6, 2.6), 3.08, m.rng.uniform(-2.8, 2.8)), 2.3, 2.3, "vine", m.rng.uniform(0, 360), -86, WHITE, .06, base=False)
    for s in (-1, 1):
        m.cbox(s * 1.7, 0, 0, .6, .45, 2.6, "marble", WHITE)
    m.table(0, 0, 90, 1.8, .8)


@b("column_ruin", 1, 1)
def f(m):
    m.quad((-2, .06, 2), (2, .06, 2), (2, .06, -2), (-2, .06, -2), "slabs", SAND)
    m.column(0, 0, 0, 5.2, .42, "corinthian", seg=12)
    m.lathe([(.32, 5.2), (.46, 5.5), (.42, 5.6)], 10, "metal", BRONZE, True)
    m.fire(0, 5.5, 0, .5)


@b("scaffold", 1, 1)
def f(m):
    """Geruestmodul (1 Zelle), wird waehrend des Baus gezeigt."""
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.cyl(sx * 1.9, 0, sz * .5, .07, 4.0, 5, "timber", WOOD)
    for y in (1.9, 3.8):
        m.box(-2.0, y, -.55, 2.0, y + .08, .55, "planks", WOOD, faces="NSEWTB")
        for sz in (-1, 1):
            m.beam((-2.0, y - .06, sz * .5), (2.0, y - .06, sz * .5), .08)
    m.beam((-1.9, 0, .5), (1.9, 1.9, .5), .06)
    m.beam((1.9, 1.9, -.5), (-1.9, 3.8, -.5), .06)


@b("rubble_pile", 3, 3)
def f(m):
    """Truemmer nach Brand oder Zerstoerung."""
    m.plot(12, 12, "dirt", (.55, .50, .46))
    m.blocks(0, 0, 26, .7, "ashlar", (.62, .58, .54), spread=4.6)
    m.blocks(0, 0, 14, .5, "brick", (.62, .54, .50), spread=4.2)
    for k in range(9):
        a = m.rng.uniform(0, 6.28)
        x, z = m.rng.uniform(-4, 4), m.rng.uniform(-4, 4)
        m.beam((x, .2, z), (x + math.cos(a) * 3, m.rng.uniform(.4, 2.2), z + math.sin(a) * 3), .2, .2, "timber", (.30, .26, .24))
    m.box(-4.8, 0, -4.8, -1.2, 2.2, -4.4, "plaster", (.55, .50, .45))
    m.box(-4.8, 0, -4.8, -4.4, 1.5, .4, "plaster", (.55, .50, .45))


def deposit(name, col, layer="rubble"):
    @b(name, 3, 3)
    def f(m):
        for k in range(9):
            a, r = m.rng.uniform(0, 6.28), 4.0 * math.sqrt(m.rng.uniform(0, 1))
            s = m.rng.uniform(.7, 1.7)
            m.rock(math.cos(a) * r, s * .15, math.sin(a) * r, s, (.82, .80, .76), "rubble", .75, 7, 5)
        for k in range(12):
            a, r = m.rng.uniform(0, 6.28), 4.4 * math.sqrt(m.rng.uniform(0, 1))
            m.rock(math.cos(a) * r, .25, math.sin(a) * r, m.rng.uniform(.3, .75), col, layer, .85, 6, 4)


deposit("deposit_iron", (.66, .36, .26))
deposit("deposit_copper", (.30, .68, .54))
deposit("deposit_tin", (.62, .66, .74))
deposit("deposit_gold", (1.0, .78, .30))
deposit("deposit_stone", (.80, .78, .74), "ashlar")
deposit("deposit_marble", (1.0, 1.0, 1.0), "marble")
deposit("deposit_clay", (.82, .46, .30), "dirt")
