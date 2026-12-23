"""Menschen, Tiere, Karren, Soldaten und Schiffe.

Figuren nutzen das Material "unit":
  UV    = Drehpunkt (Hoehe y, Tiefe z) des Koerperteils
  UV2.x = Koerperteil (P_*), UV2.y = Faerbung (T_*)
"""
import math
from contextlib import contextmanager

import numpy as np

from kit import *  # noqa: F401,F403
from kit import M

REG = {}
P_BODY, P_LEGL, P_LEGR, P_ARML, P_ARMR, P_SKIRT, P_WHEEL, P_CAPE, P_HEAD, P_WING, P_LEGLS, P_LEGRS = range(12)
T_NONE, T_MAIN, T_SKIN, T_TEAM, T_METAL = range(5)

SKIN = (.80, .60, .46)
HAIR = (.22, .15, .10)
# Figuren haben keine Textur: mittlere Farbe der Schicht wird eingerechnet
BASE = {LAYERS["planks"]: (.66, .47, .30), LAYERS["timber"]: (.50, .35, .22), LAYERS["terracotta"]: (.86, .60, .46),
        LAYERS["marble"]: (.93, .91, .87), LAYERS["thatch"]: (.80, .66, .40)}
LEATHER = (.42, .27, .16)
STEEL = (.74, .76, .80)


def u(name):
    def deco(fn):
        def wrap(m):
            r = fn(m) or {}
            r.setdefault("ground", False)
            r.setdefault("ao_dist", .9)
            return r
        REG[name] = (1, 1, wrap)
        return fn
    return deco


@contextmanager
def limb(m, pid=0, py=0.0, pz=0.0, tint=0):
    keep, m.p["bld"] = m.p["bld"], []
    yield
    new, m.p["bld"] = m.p["bld"], keep
    dst = m.p.setdefault("unit", [])
    for P, N, U, C, U2, I in new:
        k = len(P)
        C = C.copy()
        C[:, :3] *= BASE.get(int(U2[0, 0]), (1, 1, 1))
        dst.append((P, N, np.tile((py, pz), (k, 1)).astype(float), C, np.tile((pid, tint), (k, 1)).astype(float), I))


def ell(m, x, y, z, rx, ry, rz, seg=8, rows=5, col=WHITE):
    with m.at(x, y, z, sx=rx, sy=ry, sz=rz):
        m.sphere(0, 0, 0, 1.0, seg, rows, "plaster", col)


def tube(m, a, b, r0, r1, col, seg=6, layer="plaster"):
    """Runder, sich verjuengender Stab zwischen zwei Punkten."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    d /= max(np.linalg.norm(d), 1e-6)
    s_ = np.cross(d, (0, 0, 1.0) if abs(d[2]) < .9 else (1.0, 0, 0))
    s_ /= np.linalg.norm(s_)
    t = np.cross(d, s_)
    for k in range(seg):
        w0, w1 = 2 * math.pi * k / seg, 2 * math.pi * (k + 1) / seg
        n0, n1 = s_ * math.cos(w0) + t * math.sin(w0), s_ * math.cos(w1) + t * math.sin(w1)
        m.quad(a + n0 * r0, a + n1 * r0, b + n1 * r1, b + n0 * r1, layer, col, normals=[n0, n1, n1, n0], uv=[(0, 0), (1, 0), (1, 1), (0, 1)], seg=50)


HIP, SHO = .92, 1.42


def legs(m, lo, trousers=None, boots=LEATHER, short=False):
    for s, pid in ((-1, P_LEGLS if short else P_LEGL), (1, P_LEGRS if short else P_LEGR)):
        with limb(m, pid, HIP, 0, T_SKIN if trousers is None else T_NONE):
            c = trousers or SKIN
            if lo:
                m.beam((s * .095, HIP, 0), (s * .095, .05, 0), .12, .13, "plaster", c)
            else:
                m.lathe([(.062, .10), (.068, .32), (.058, .48), (.088, .90)], 6, "plaster", c, True, x=s * .095)
        with limb(m, pid, HIP, 0, T_NONE):
            m.cbox(s * .095, 0, .045, .105, .10, .27, "plaster", boots)


def arm(m, s, lo, sleeve=None, hold=0.0, col=SKIN, stint=T_MAIN):
    pid = P_ARML if s < 0 else P_ARMR
    with limb(m, pid, SHO, 0, T_SKIN):
        a, b_, c = (s * .235, SHO - .02, 0), (s * .275, 1.14, -.02 + hold * .1), (s * .265, .90 + hold * .18, .08 + hold * .22)
        if lo:
            m.beam(a, c, .085, .085, "plaster", col)
        else:
            tube(m, a, b_, .046, .042, col)
            tube(m, b_, c, .042, .031, col)
            ell(m, c[0], c[1] - .03, c[2] + .02, .042, .055, .045, 6, 4, col)
    if sleeve is not None:
        with limb(m, pid, SHO, 0, stint):
            if lo:
                m.beam((s * .215, SHO + .03, 0), (s * .268, 1.20, -.01), .125, .13, "plaster", sleeve)
            else:
                ell(m, s * .205, SHO - .005, 0, .070, .062, .070, 8, 5, sleeve)
                tube(m, (s * .215, SHO + .01, 0), (s * .272, 1.19, -.012), .064, .078, sleeve, 8)
    return c


def head(m, lo, hair=HAIR, kind="hair", skin=SKIN):
    with limb(m, P_HEAD, 1.50, 0, T_SKIN):
        ell(m, 0, 1.625, .012, .088, .118, .102, 7 if lo else 9, 5 if lo else 6, skin)
        if not lo:
            m.cbox(0, 1.60, .108, .024, .045, .03, "plaster", skin)
        m.cbox(0, 1.46, 0, .10, .09, .10, "plaster", skin)
    with limb(m, P_HEAD, 1.50, 0, T_NONE):
        if kind == "hair":
            ell(m, 0, 1.655, -.018, .097, .108, .106, 7 if lo else 9, 5, hair)
        elif kind == "bun":
            ell(m, 0, 1.655, -.018, .099, .110, .108, 7 if lo else 9, 5, hair)
            ell(m, 0, 1.69, -.13, .052, .052, .05, 6, 4, hair)
        elif kind == "veil":
            m.lathe([(.17, 1.36), (.125, 1.52), (.122, 1.66), (.07, 1.765), (0, 1.78)], 8, "plaster", hair, True, z=-.025, a0=0, a1=360)


def torso(m, lo, col, hem=.50, flare=.24, tint=T_MAIN, belt=LEATHER, waist=.152, chest=.185):
    sg = 6 if lo else 9
    with limb(m, P_BODY, 0, 0, tint):
        with m.at(0, 0, 0, sz=.74, sx=1, sy=1):
            m.lathe([(waist * 1.02, .98), (chest, 1.24), (chest * 1.04, 1.36), (chest * .74, 1.455), (.05, 1.49)], sg, "plaster", col, True)
    with limb(m, P_SKIRT, .98, 0, tint):
        with m.at(0, 0, 0, sz=.82, sx=1, sy=1):
            m.lathe([(flare, hem), (waist * 1.12, .90), (waist * 1.02, 1.00)], sg, "plaster", col, True)
    if belt and not lo:
        with limb(m, P_BODY, 0, 0, T_NONE):
            with m.at(0, 0, 0, sz=.80, sx=1, sy=1):
                m.lathe([(waist * 1.10, .965), (waist * 1.10, 1.02)], sg, "plaster", belt)


def toga(m, lo, col, stripe=None):
    """Umgeschlagene Toga ueber der linken Schulter."""
    with limb(m, P_BODY, 0, 0, T_MAIN):
        with m.at(0, 0, 0, sz=.80, sx=1, sy=1):
            m.lathe([(.23, .16), (.215, .55), (.20, .95), (.215, 1.22), (.20, 1.38), (.10, 1.47)], 7 if lo else 11, "plaster", col, True)
        if not lo:
            for k in range(4):
                m.beam((.19 - k * .02, 1.40 - k * .10, .10 + k * .006), (-.20, .80 - k * .14, .15), .11, .05, "plaster", [c * (.96 - .05 * (k % 2)) for c in col])
            m.beam((-.19, 1.40, -.06), (-.22, .62, -.10), .12, .07, "plaster", [c * .93 for c in col])
    if stripe is not None:
        with limb(m, P_BODY, 0, 0, T_NONE):
            m.beam((.20, 1.43, .10), (-.225, .74, .185), .055, .04, "plaster", stripe)
            with m.at(0, 0, 0, sz=.80, sx=1, sy=1):
                m.lathe([(.236, .16), (.234, .25)], 7 if lo else 11, "plaster", stripe)


CIV = {}


def civ(name):
    def deco(fn):
        for lo in (0, 1):
            u(name + ("_lo" if lo else ""))(lambda m, lo=lo: fn(m, lo))
        return fn
    return deco


@civ("man_peasant")
def f(m, lo):
    legs(m, lo)
    torso(m, lo, (.74, .62, .46), .52)
    arm(m, -1, lo, (.74, .62, .46)); arm(m, 1, lo, (.74, .62, .46))
    head(m, lo)


@civ("man_worker")
def f(m, lo):
    legs(m, lo)
    torso(m, lo, (.66, .52, .40), .55)
    arm(m, -1, lo); arm(m, 1, lo, None, .5)
    head(m, lo, (.30, .20, .12))
    with limb(m, P_BODY):
        m.cbox(0, .62, .135, .26, .62, .03, "plaster", LEATHER)


@civ("man_merchant")
def f(m, lo):
    legs(m, lo, short=True)
    torso(m, lo, (.52, .62, .72), .30, .23)
    arm(m, -1, lo, (.52, .62, .72)); arm(m, 1, lo, (.52, .62, .72))
    head(m, lo, (.16, .11, .08))
    with limb(m, P_CAPE, 1.40, -.10):
        m.beam((0, 1.44, -.13), (0, .62, -.20), .40, .04, "plaster", (.60, .30, .18))
    with limb(m, P_BODY):
        m.cbox(-.21, .86, .10, .12, .17, .10, "plaster", LEATHER)


@civ("man_citizen")
def f(m, lo):
    legs(m, lo, short=True)
    toga(m, lo, (.94, .91, .84))
    arm(m, -1, lo, None, .9); arm(m, 1, lo, (.94, .91, .84), .2)
    head(m, lo, (.38, .30, .22))


@civ("man_patrician")
def f(m, lo):
    legs(m, lo, None, (.50, .12, .10), True)
    toga(m, lo, (.98, .97, .94), (.42, .10, .30))
    arm(m, -1, lo, None, .9); arm(m, 1, lo, (.98, .97, .94), .2)
    head(m, lo, (.56, .52, .48))
    with limb(m, P_HEAD, 1.5):
        m.lathe([(.104, 1.665), (.108, 1.70)], 9, "plaster", (.52, .62, .22), z=-.012)


@civ("woman_a")
def f(m, lo):
    legs(m, lo, short=True)
    torso(m, lo, (.80, .52, .40), .09, .25, waist=.135, chest=.165)
    arm(m, -1, lo, (.80, .52, .40)); arm(m, 1, lo, (.80, .52, .40))
    head(m, lo, (.30, .18, .10), "bun")


@civ("woman_b")
def f(m, lo):
    legs(m, lo, short=True)
    torso(m, lo, (.62, .66, .52), .09, .25, waist=.135, chest=.165)
    arm(m, -1, lo, (.62, .66, .52))
    head(m, lo, (.86, .80, .68), "veil")
    # Wasserkrug auf dem Kopf
    with limb(m, P_BODY, 0, 0, T_SKIN):
        m.beam((.215, SHO, 0), (.24, 1.70, .02), .08, .08, "plaster", SKIN)
        m.beam((.24, 1.70, .02), (.13, 1.90, .02), .07, .07, "plaster", SKIN)
    with limb(m, P_BODY):
        m.lathe([(.05, 1.78), (.14, 1.90), (.15, 2.00), (.07, 2.12), (.085, 2.17)], 8, "terracotta", (.86, .52, .36), True)


@civ("woman_noble")
def f(m, lo):
    legs(m, lo, short=True)
    torso(m, lo, (.90, .82, .70), .06, .27, belt=GOLD, waist=.135, chest=.165)
    arm(m, -1, lo, (.90, .82, .70)); arm(m, 1, lo, (.90, .82, .70), .4)
    head(m, lo, (.40, .22, .12), "bun")
    with limb(m, P_CAPE, 1.40, -.08, T_NONE):
        m.beam((0, 1.44, -.12), (0, .40, -.20), .36, .04, "plaster", (.52, .22, .44))


@civ("porter")
def f(m, lo):
    """Lasttraeger mit Sack."""
    legs(m, lo)
    torso(m, lo, (.60, .50, .38), .54)
    arm(m, -1, lo)
    with limb(m, P_BODY, 0, 0, T_SKIN):
        m.beam((.215, SHO, 0), (.30, 1.62, .10), .08, .08, "plaster", SKIN)
    head(m, lo, (.18, .12, .08))
    with limb(m, P_BODY):
        ell(m, .16, 1.60, -.12, .20, .15, .34, 7, 5, (.86, .75, .56))


@civ("child")
def f(m, lo):
    with m.at(0, 0, 0, s=.66):
        legs(m, lo)
        torso(m, lo, (.86, .74, .50), .52)
        arm(m, -1, lo, (.86, .74, .50)); arm(m, 1, lo, (.86, .74, .50))
        head(m, lo, (.40, .26, .14))
    # Drehpunkte mitskalieren
    m.p["unit"] = [(P, N, U * .66, C, U2, I) for P, N, U, C, U2, I in m.p["unit"]]


# ------------------------------------------------------------------ Soldaten
def helmet(m, lo, crest=True, col=STEEL, side=False):
    with limb(m, P_HEAD, 1.50, 0, T_METAL):
        m.lathe([(.128, 1.585), (.118, 1.66), (.085, 1.74), (.02, 1.785)], 7 if lo else 10, "metal", col, True)
        m.cbox(0, 1.56, -.13, .20, .03, .10, "metal", col)
        for s in (-1, 1):
            m.cbox(s * .098, 1.50, .04, .02, .13, .08, "metal", col)
    if crest:
        with limb(m, P_HEAD, 1.50, 0, T_TEAM):
            if side:
                m.cbox(0, 1.77, -.01, .40, .13, .045, "cloth", WHITE)
            else:
                m.cbox(0, 1.77, -.02, .05, .12, .34, "cloth", WHITE)


def lorica(m, lo):
    with limb(m, P_BODY, 0, 0, T_METAL):
        with m.at(0, 0, 0, sz=.78, sx=1, sy=1):
            pr = [(.170, .97), (.192, 1.10), (.200, 1.24), (.200, 1.36), (.150, 1.46), (.05, 1.50)]
            m.lathe(pr, 7 if lo else 10, "metal", STEEL, lo)
        for s in (-1, 1):
            m.beam((s * .12, 1.47, 0), (s * .27, 1.38, 0), .20, .05, "metal", STEEL)


@civ("legionary")
def f(m, lo):
    legs(m, lo)
    torso(m, lo, WHITE, .55, .23, T_TEAM)
    lorica(m, lo)
    arm(m, -1, lo, WHITE, .7, stint=T_TEAM)
    arm(m, 1, lo, WHITE, .3, stint=T_TEAM)
    head(m, lo)
    helmet(m, lo)
    with limb(m, P_ARML, SHO, 0, T_TEAM):
        if lo:
            m.cbox(-.30, .42, .24, .56, 1.02, .05, "cloth", WHITE)
        else:
            for k in range(4):
                a0, a1 = -46 + k * 23, -46 + (k + 1) * 23
                p0, p1 = [(-.30 + math.sin(math.radians(a)) * .40, .24 + (math.cos(math.radians(a)) - 1) * .40 + .06) for a in (a0, a1)]
                m.quad((p0[0], .42, p0[1]), (p1[0], .42, p1[1]), (p1[0], 1.44, p1[1]), (p0[0], 1.44, p0[1]), "cloth", WHITE)
                m.quad((p1[0], .42, p1[1] - .02), (p0[0], .42, p0[1] - .02), (p0[0], 1.44, p0[1] - .02), (p1[0], 1.44, p1[1] - .02), "cloth", (.6, .5, .4))
    with limb(m, P_ARML, SHO, 0, T_METAL):
        ell(m, -.30, .93, .32, .075, .095, .05, 7, 4, GOLD)
        if not lo:
            for s in (-1, 1):
                m.beam((-.30, .93 + s * .12, .305), (-.30, .93 + s * .42, .30), .035, .02, "metal", GOLD)
    with limb(m, P_ARMR, SHO, 0, T_NONE):
        m.beam((.265, .20, .16), (.265, 2.05, .16), .028, .028, "timber", WOOD)
    with limb(m, P_ARMR, SHO, 0, T_METAL):
        m.beam((.265, 2.05, .16), (.265, 2.38, .16), .016, .016, "metal", STEEL)


@civ("swordsman")
def f(m, lo):
    """Nahkaempfer mit Rundschild (Piraten, Rebellen)."""
    legs(m, lo, (.42, .34, .28))
    torso(m, lo, WHITE, .58, .22, T_MAIN)
    arm(m, -1, lo, None, .7); arm(m, 1, lo, None, .5)
    head(m, lo, (.20, .13, .09))
    with limb(m, P_HEAD, 1.5, 0, T_TEAM):
        m.lathe([(.108, 1.655), (.106, 1.70), (.03, 1.765)], 8, "cloth", WHITE, True, z=-.012)
    with limb(m, P_ARML, SHO, 0, T_NONE):
        with m.at(-.30, 1.0, .28, rx=90):
            m.lathe([(.30, 0), (.18, .05), (0, .07)], 8 if lo else 12, "planks", (.80, .62, .44))
    with limb(m, P_ARMR, SHO, 0, T_METAL):
        m.beam((.265, .97, .30), (.265, 1.62, .52), .05, .018, "metal", STEEL)
        m.beam((.20, .98, .30), (.33, .98, .30), .035, .035, "metal", BRONZE)


@civ("archer")
def f(m, lo):
    legs(m, lo)
    torso(m, lo, WHITE, .55, .22, T_TEAM)
    with limb(m, P_BODY):
        with m.at(0, 0, 0, sz=.80, sx=1, sy=1):
            m.lathe([(.168, .98), (.196, 1.24), (.198, 1.36), (.14, 1.45)], 7 if lo else 10, "plaster", LEATHER, True)
        m.beam((.10, .95, -.17), (-.08, 1.48, -.19), .13, .11, "plaster", (.50, .32, .20))
        for k in range(3):
            m.beam((-.07 - k * .025, 1.46, -.19), (-.10 - k * .03, 1.66, -.20), .02, .02, "plaster", (.92, .90, .84))
    arm(m, -1, lo, WHITE, .9, stint=T_TEAM); arm(m, 1, lo, WHITE, .4, stint=T_TEAM)
    head(m, lo)
    with limb(m, P_HEAD, 1.5, 0, T_NONE):
        m.lathe([(.116, 1.62), (.10, 1.70), (.02, 1.79)], 8, "plaster", LEATHER, True, z=-.012)
    with limb(m, P_ARML, SHO, 0, T_NONE):
        pts = [(-.265, 1.06 + math.sin(a) * .66, .36 + math.cos(a) * .30 - .24) for a in np.linspace(-1.25, 1.25, 4 if lo else 7)]
        for a, b_ in zip(pts[:-1], pts[1:]):
            m.beam(a, b_, .030, .030, "timber", DWOOD)
        m.beam(pts[0], pts[-1], .010, .010, "plaster", (.9, .86, .7))


@civ("officer")
def f(m, lo):
    legs(m, lo)
    torso(m, lo, WHITE, .55, .23, T_TEAM)
    lorica(m, lo)
    arm(m, -1, lo, WHITE, .3, stint=T_TEAM); arm(m, 1, lo, WHITE, .5, stint=T_TEAM)
    head(m, lo)
    helmet(m, lo, True, GOLD, True)
    with limb(m, P_CAPE, 1.42, -.12, T_TEAM):
        m.beam((0, 1.45, -.15), (0, .38, -.26), .46, .04, "cloth", WHITE)
    with limb(m, P_ARMR, SHO, 0, T_NONE):
        m.beam((.265, .10, .16), (.265, 2.7, .16), .035, .035, "timber", WOOD)
    with limb(m, P_ARMR, SHO, 0, T_METAL):
        ell(m, .265, 2.80, .16, .10, .10, .05, 7, 4, GOLD)
        m.beam((.02, 2.62, .16), (.51, 2.62, .16), .03, .03, "metal", GOLD)
    with limb(m, P_ARMR, SHO, 0, T_TEAM):
        m.cbox(.265, 2.08, .165, .42, .52, .02, "cloth", WHITE)


def quadruped(m, lo, L, W, H, leg, c1, c2, neck=1.05, mane=(.16, .11, .08), hump=False, z=0.0, horns=False, ears=True):
    hy = leg + H * .30
    with limb(m, P_BODY):
        ell(m, 0, leg + H * .46, z, W * .50, H * .52, L * .50, 7 if lo else 9, 5 if lo else 6, c1)
        m.beam((0, leg + H * .62, z + L * .34), (0, leg + H * neck, z + L * .56), W * .40, H * .48, "plaster", c1)
        with m.at(0, leg + H * neck + H * .02, z + L * .64, rx=34, sx=W * .22, sy=H * .19, sz=L * .185):
            m.sphere(0, 0, 0, 1.0, 7, 5, "plaster", c2)
        if ears:
            for s in (-1, 1):
                m.beam((s * W * .12, leg + H * neck + H * .12, z + L * .56), (s * W * .16, leg + H * neck + H * .30, z + L * .55), .05, .04, "plaster", c2)
        if horns:
            for s in (-1, 1):
                m.beam((s * W * .13, leg + H * neck + H * .12, z + L * .58), (s * W * .42, leg + H * neck + H * .34, z + L * .60), .05, .05, "plaster", (.9, .86, .76))
        if mane:
            m.beam((0, leg + H * .92, z + L * .32), (0, leg + H * neck + H * .20, z + L * .52), .06, .20, "plaster", mane)
            m.beam((0, leg + H * .74, z - L * .47), (0, leg - H * .05, z - L * .58), .09, .09, "plaster", mane)
        else:
            m.beam((0, leg + H * .74, z - L * .47), (0, leg + H * .05, z - L * .54), .05, .05, "plaster", c2)
    for sx in (-1, 1):
        for sz in (-1, 1):
            pid = P_LEGL if sx * sz > 0 else P_LEGR
            with limb(m, pid, hy, z + sz * L * .33):
                tube(m, (sx * W * .27, hy + .10, z + sz * L * .33), (sx * W * .27, leg * .44, z + sz * L * .34), W * .17, W * .085, c1, 5 if lo else 7)
                tube(m, (sx * W * .27, leg * .46, z + sz * L * .34), (sx * W * .27, 0, z + sz * L * .34), W * .085, W * .075, c2, 5 if lo else 6)


@civ("cavalry")
def f(m, lo):
    quadruped(m, lo, 1.85, .56, .68, .86, (.42, .26, .16), (.34, .21, .13))
    with limb(m, P_BODY, 0, 0, T_TEAM):
        m.beam((0, 1.52, -.42), (0, 1.52, .32), .60, .10, "cloth", WHITE)
    # Reiter: Koerper angehoben, Beine seitlich
    n0 = len(m.p["unit"])
    with m.at(0, .62, -.06):
        torso(m, lo, WHITE, .80, .24, T_TEAM)
        lorica(m, lo)
        arm(m, -1, lo, WHITE, .8, stint=T_TEAM); arm(m, 1, lo, WHITE, .6, stint=T_TEAM)
        head(m, lo)
        helmet(m, lo)
        for s in (-1, 1):
            with limb(m, P_BODY, 0, 0, T_SKIN):
                m.beam((s * .12, .92, .02), (s * .32, .70, .22), .13, .13, "plaster", SKIN)
                m.beam((s * .32, .70, .22), (s * .33, .28, .10), .10, .10, "plaster", SKIN)
            with limb(m, P_BODY):
                m.cbox(s * .33, .20, .15, .10, .10, .25, "plaster", LEATHER)
        with limb(m, P_ARML, SHO, 0, T_TEAM):
            with m.at(-.36, 1.02, .26, rx=90):
                m.lathe([(.34, 0), (.20, .06), (0, .08)], 8 if lo else 12, "cloth", WHITE)
        with limb(m, P_ARMR, SHO, 0, T_NONE):
            m.beam((.265, .60, -.10), (.265, 2.30, .46), .032, .032, "timber", WOOD)
        with limb(m, P_ARMR, SHO, 0, T_METAL):
            m.beam((.265, 2.30, .46), (.265, 2.56, .55), .055, .02, "metal", STEEL)
    pu = m.p["unit"]
    for i in range(n0, len(pu)):
        P, N, U, C, U2, I = pu[i]
        pu[i] = (P, N, U + np.array([.62, -.06]), C, U2, I)


@civ("ballista")
def f(m, lo):
    """Feldgeschuetz mit zwei Raedern."""
    with limb(m, P_BODY):
        m.beam((0, .55, -1.5), (0, 1.05, 1.1), .24, .22, "timber", WOOD)
        m.beam((-.62, .55, .1), (.62, .55, .1), .14, .14, "timber", DWOOD)
        m.beam((0, .55, .1), (0, 1.0, .5), .18, .18, "timber", WOOD)
        for s in (-1, 1):
            m.cbox(s * .30, .82, .95, .20, .62, .22, "metal", BRONZE)
            m.beam((s * .32, 1.12, 1.0), (s * 1.18, 1.10, .45), .075, .075, "timber", DWOOD)
            m.beam((s * 1.18, 1.10, .45), (0, .92, -.55), .02, .02, "plaster", (.86, .78, .6))
        m.beam((0, .94, -.6), (0, 1.22, 1.6), .05, .05, "timber", WOOD)
    with limb(m, P_BODY, 0, 0, T_METAL):
        m.beam((0, 1.22, 1.6), (0, 1.26, 1.82), .08, .03, "metal", STEEL)
    for s in (-1, 1):
        with limb(m, P_WHEEL, .55, .1):
            with m.at(s * .70, .55, .1, rz=90):
                m.lathe([(.55, -.05), (.55, .05)], 10 if lo else 14, "timber", DWOOD)
                m.disc(0, .05, 0, .55, 10 if lo else 14, "planks", WOOD, r_in=.40)
                m.disc(0, -.05, 0, .55, 10 if lo else 14, "planks", WOOD, up=False, r_in=.40)
            for k in range(4):
                a = k * math.pi / 4
                m.beam((s * .70, .55 + math.sin(a) * .5, .1 + math.cos(a) * .5), (s * .70, .55 - math.sin(a) * .5, .1 - math.cos(a) * .5), .06, .05, "timber", WOOD)


# -------------------------------------------------------------- Karren, Tiere
def donkey_cart(load):
    def fn(m, lo):
        quadruped(m, lo, 1.35, .44, .56, .64, (.54, .49, .45), (.46, .41, .38), z=1.75, neck=1.12)
        with limb(m, P_BODY):
            m.cbox(0, .58, -.30, 1.05, .09, 1.9, "planks", WOOD, faces="NSEWTB")
            for s in (-1, 1):
                m.cbox(s * .50, .67, -.30, .06, .30, 1.9, "planks", WOOD)
                m.beam((s * .32, .62, .6), (s * .30, .80, 2.05), .06, .06)
            m.cbox(0, .67, -1.22, .95, .26, .06, "planks", WOOD)
            m.beam((-.3, .98, 1.98), (.3, .98, 1.98), .08, .10, "plaster", LEATHER)
            if load == "sacks":
                for k in range(5):
                    ell(m, (k % 2) * .42 - .21, .84 + (k == 4) * .22, -.95 + (k // 2) * .55, .23, .20, .27, 7, 4, (.84, .73, .54))
            elif load == "amphora":
                for k in range(8):
                    x, z = (k % 2) * .44 - .22, -1.0 + (k // 2) * .42
                    m.lathe([(.03, .68), (.15, .92), (.15, 1.05), (.05, 1.18), (.07, 1.28)], 6 if lo else 8, "terracotta", (.86, .52, .36), True, x=x, z=z)
            elif load == "logs":
                for k in range(5):
                    y, x = .78 + (k // 3) * .19, (k % 3) * .26 - .26 + (k // 3) * .13
                    with m.at(x, y, -.3, rx=90):
                        m.lathe([(.12, -1.25), (.11, 1.1)], 6, "timber", WOOD)
                        m.disc(0, 1.1, 0, .11, 6, "planks", (1, .92, .76))
                        m.disc(0, -1.25, 0, .12, 6, "planks", (1, .92, .76), up=False)
            elif load == "stone":
                m.cbox(-.2, .67, -.7, .52, .42, .62, "marble", (.88, .86, .80))
                m.cbox(.24, .67, -.1, .42, .36, .55, "marble", (.84, .82, .76))
                m.cbox(-.16, .67, .15, .46, .34, .42, "marble", (.92, .90, .84))
            elif load == "crates":
                m.cbox(-.23, .67, -.80, .42, .40, .46, "planks", (.86, .72, .52))
                m.cbox(.25, .67, -.72, .40, .34, .52, "planks", (.80, .64, .46))
                m.cbox(0, .67, -.10, .62, .44, .52, "planks", (.90, .76, .56))
                m.cbox(-.1, 1.07, -.72, .44, .32, .42, "planks", (.84, .68, .50))
        for s in (-1, 1):
            with limb(m, P_WHEEL, .48, -.40):
                with m.at(s * .62, .48, -.40, rz=90):
                    m.lathe([(.48, -.045), (.48, .045)], 10 if lo else 14, "timber", DWOOD)
                    m.disc(0, .045, 0, .48, 10 if lo else 14, "planks", WOOD, r_in=.36)
                    m.disc(0, -.045, 0, .48, 10 if lo else 14, "planks", WOOD, up=False, r_in=.36)
                for k in range(3):
                    a = k * math.pi / 3
                    m.beam((s * .62, .48 + math.sin(a) * .42, -.40 + math.cos(a) * .42), (s * .62, .48 - math.sin(a) * .42, -.40 - math.cos(a) * .42), .06, .05, "timber", WOOD)
        # Fuhrmann daneben
        n0 = len(m.p["unit"])
        with m.at(-.95, 0, 1.7):
            legs(m, lo)
            torso(m, lo, (.70, .56, .40), .52)
            arm(m, -1, lo); arm(m, 1, lo, None, .6)
            head(m, lo)
        pu = m.p["unit"]
        for i in range(n0, len(pu)):
            P, N, U, C, U2, I = pu[i]
            pu[i] = (P, N, U + np.array([0, 1.7]), C, U2, I)
    return fn


for _l in ("sacks", "amphora", "logs", "stone", "crates", "empty"):
    civ("cart_" + _l)(donkey_cart(_l))


@u("gull")
def f(m):
    with limb(m, P_BODY):
        ell(m, 0, 0, 0, .07, .07, .22, 6, 4, (.96, .96, .95))
        ell(m, 0, .03, .20, .045, .045, .07, 6, 4, (.98, .98, .97))
        m.beam((0, .02, .25), (0, .01, .32), .02, .02, "plaster", (.92, .62, .16))
    for s in (-1, 1):
        with limb(m, P_WING, .02, 0):
            q = [(s * .05, .02, .08), (s * .55, .03, .10), (s * .55, .03, -.05), (s * .05, .02, -.10)]
            t = [(s * .55, .03, .10), (s * .95, .02, -.02), (s * .95, .02, -.07), (s * .55, .03, -.05)]
            for k in (q, t):
                m.quad(*(k if s > 0 else k[::-1]), "plaster", (.82, .84, .88))
                m.quad(*(k[::-1] if s > 0 else k), "plaster", (.94, .94, .94))


@u("deer")
def f(m):
    quadruped(m, 0, 1.25, .36, .48, .72, (.60, .42, .27), (.54, .37, .24), 1.45, None, horns=True)


@u("sheep")
def f(m):
    quadruped(m, 0, 1.0, .52, .54, .34, (.92, .89, .81), (.34, .29, .25), .92, None)


# --------------------------------------------------------------------- Schiffe
F_OAR = 8


def hull(m, L, B, y_keel, y_deck, sheer_b, sheer_s, col=WOOD, bow=.985, stern=.97, n=14, rail=.55, stripe=None, y_low=None, ram=0):
    """Rumpf als Spantenloft; Bug bei +z. Wasserlinie y=0."""
    zs = np.linspace(-L / 2, L / 2, n + 1)
    st = []
    for z in zs:
        t = z / (L / 2)
        w = 1 - (abs(t) ** (2.6 if t > 0 else 3.2)) * (bow if t > 0 else stern)
        top = y_deck + rail + (sheer_b * max(0, t) ** 2.4 if t > 0 else sheer_s * max(0, -t) ** 2.4)
        kl = y_keel * (1 - .95 * abs(t) ** 5)
        hb = B / 2 * max(.022, w)
        sec = [(0.02, kl), (hb * .55, kl * .72), (hb * .88, kl * .15), (hb * 1.0, (top + kl * .15) * .55), (hb * 1.02, top)]
        st.append((z + (.55 if t > 0 else .8) * t ** 3 * (top - y_deck), sec))
    k = len(st[0][1])
    for a, c in zip(st[:-1], st[1:]):
        for j in range(k - 1):
            for s in (-1, 1):
                p = [(s * a[1][j][0], a[1][j][1], a[0]), (s * c[1][j][0], c[1][j][1], c[0]), (s * c[1][j + 1][0], c[1][j + 1][1], c[0]), (s * a[1][j + 1][0], a[1][j + 1][1], a[0])]
                cc, fl, ly = col, 0, "planks"
                if stripe is not None and j == k - 2:
                    cc, fl, ly = stripe
                uv = [(q[1] / 1.9, q[2] / 1.9) for q in p]
                if s > 0:
                    m.quad(p[1], p[0], p[3], p[2], ly, cc, fl, uv=[uv[1], uv[0], uv[3], uv[2]], seg=50)
                else:
                    m.quad(*p, ly, cc, fl, uv=uv, seg=50)
        # Innenwand und Reling
        for s in (-1, 1):
            j = k - 1
            ia, ic = a[1][j], c[1][j]
            q = [(s * ia[0] * .96, y_deck, a[0]), (s * ic[0] * .96, y_deck, c[0]), (s * ic[0] * .96, ic[1], c[0]), (s * ia[0] * .96, ia[1], a[0])]
            m.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "planks", [x * .85 for x in col], seg=50)
            m.beam((s * ia[0], ia[1], a[0]), (s * ic[0], ic[1], c[0]), .16, .12, "timber", DWOOD)
        m.quad((-a[1][k - 1][0] * .96, y_deck, a[0]), (-c[1][k - 1][0] * .96, y_deck, c[0]), (c[1][k - 1][0] * .96, y_deck, c[0]), (a[1][k - 1][0] * .96, y_deck, a[0]), "planks", [x * .95 for x in col], seg=50)
    if ram:
        with m.at(0, y_keel * .15, L / 2 - .3, rx=90):
            m.lathe([(.42, -.4), (.34, .5), (.10, ram)], 6, "metal", BRONZE)
    return st


def sail(m, z, y0, y1, w, belly, layer="cloth", col=(.94, .89, .76), stripes=None, team=False, ang=0, n=5):
    """Geblaehtes Rahsegel."""
    with m.at(0, 0, z, ang):
        rows, cols = 5, n
        P = np.zeros((rows + 1, cols + 1, 3))
        for r in range(rows + 1):
            for c in range(cols + 1):
                u_, v_ = c / cols, r / rows
                x = (u_ - .5) * w * (1.0 - .10 * (1 - v_))
                P[r, c] = (x, y0 + (y1 - y0) * v_, belly * math.sin(math.pi * u_) * .55 * (1 - .5 * v_) + belly * math.sin(math.pi * min(1, v_ * .9)) * .55)
        for r in range(rows):
            for c in range(cols):
                a, b_, d, e = P[r, c], P[r, c + 1], P[r + 1, c + 1], P[r + 1, c]
                cc, fl = col, 0
                if stripes is not None and c % 2 == 1:
                    cc, fl = stripes
                if team and r in (2, 3) and c == cols // 2:
                    cc, fl = WHITE, F_TEAM
                nm = [np.cross(b_ - a, e - a)] * 4
                m.quad(a, b_, d, e, layer, cc, fl, normals=nm, seg=50)
                m.quad(b_ - (0, 0, .03), a - (0, 0, .03), e - (0, 0, .03), d - (0, 0, .03), layer, [q * .9 for q in cc], fl, normals=[-nm[0]] * 4, seg=50)
        m.beam((-w / 2 - .5, y1 + .05, 0), (w / 2 + .5, y1 + .05, 0), .18, .18, "timber", WOOD)
        for s in (-1, 1):
            m.beam((s * w * .45, y0, belly * .1), (s * w * .40, 1.6, -1.5), .035, .035, "cloth", (.8, .7, .5))


def mast(m, z, h, y=0.0, r=.17, stays=2.0):
    m.lathe([(r, y), (r * .6, h)], 8, "timber", WOOD, x=0, z=z)
    for s in (-1, 1):
        for d in (-1.4, 0, 1.4):
            m.beam((0, h * .94, z), (s * stays, y + .5, z - 1.0 + d), .035, .035, "cloth", (.62, .52, .38))
    m.sphere(0, h, z, .14, 6, 4, "metal", GOLD)


def swan(m, z, y, s=1.0, d=-1):
    """Geschwungener Schwanenhals am Heck."""
    pts = [(z, y), (z + d * .9 * s, y + 1.0 * s), (z + d * 1.0 * s, y + 1.9 * s), (z + d * .3 * s, y + 2.4 * s), (z - d * .35 * s, y + 2.15 * s)]
    for k, (a, b_) in enumerate(zip(pts[:-1], pts[1:])):
        r = (.26 - .05 * k) * s
        m.beam((0, a[1], a[0]), (0, b_[1], b_[0]), r, r * 1.3, "timber", (.9, .75, .5))
    m.sphere(0, pts[-1][1], pts[-1][0], .16 * s, 6, 4, "metal", GOLD)


def steering(m, L, B, y):
    for s in (-1, 1):
        m.beam((s * (B * .36), y + 1.2, -L * .36), (s * (B * .52), -.9, -L * .43), .11, .11, "timber", WOOD)
        m.beam((s * (B * .47), .2, -L * .41), (s * (B * .55), -1.4, -L * .45), .50, .07, "planks", WOOD)


def ship(name):
    def deco(fn):
        def wrap(m):
            r = fn(m) or {}
            r.setdefault("ground", False)
            r.setdefault("ao_dist", 2.5)
            return r
        REG[name] = (1, 1, wrap)
        return fn
    return deco


@ship("ship_trader")
def f(m):
    """Corbita: bauchiges Handelsschiff."""
    L, B = 21.0, 6.6
    hull(m, L, B, -1.5, 1.1, 1.0, 1.7, (.92, .80, .62), n=14, stripe=((.80, .58, .34), 0, "planks"))
    mast(m, .8, 12.5, 1.1, .20, 2.9)
    sail(m, 1.2, 3.4, 11.0, 9.4, 1.9, team=True, n=7)
    m.beam((0, 1.8, 8.0), (0, 5.0, 12.2), .16, .16, "timber", WOOD)
    sail(m, 11.6, 2.6, 4.7, 2.6, .5, n=2)
    swan(m, -L / 2 + .2, 3.0, 1.25)
    steering(m, L, B, 2.0)
    m.box(-2.0, 1.1, -8.0, 2.0, 3.0, -4.6, "planks", (.86, .72, .54), faces="NSEW")
    m.box(-2.2, 3.0, -8.2, 2.2, 3.15, -4.4, "planks", WOOD, faces="NSEWT")
    m.quad((-.5, 1.1, -4.57), (.5, 1.1, -4.57), (.5, 2.7, -4.57), (-.5, 2.7, -4.57), "door", WHITE, uv=[(0, 1), (1, 1), (1, 0), (0, 0)])
    for k in range(6):
        m.amphora(-1.4 + (k % 3) * .55, -2.8 + (k // 3) * .6, 1.1, .9)
    m.crate(1.2, -2.6, 1.1, .9)
    m.crate(1.4, 3.4, 1.1, .9)
    m.sack(-1.0, 4.0, 1.1, 1.1)
    m.sack(-.4, 4.3, 1.1, 1.1)
    m.crate(.2, 5.2, 1.1, .8)


@ship("ship_cog")
def f(m):
    """Kleiner Kuestenfrachter."""
    L, B = 14.0, 4.4
    hull(m, L, B, -1.0, .8, .6, 1.0, (.86, .70, .52), n=11, stripe=((.46, .56, .62), 0, "planks"))
    mast(m, .6, 8.6, .8, .15, 2.0)
    sail(m, .9, 2.4, 7.6, 6.2, 1.3, col=(.92, .84, .68), stripes=((.78, .50, .34), 0), n=5)
    steering(m, L, B, 1.2)
    swan(m, -L / 2 + .1, 1.9, .8)
    m.crate(.6, -2.4, .8, .8)
    m.crate(-.5, -2.0, .8, .7)
    for k in range(4):
        m.amphora(-.8 + (k % 2) * .5, 2.6 + (k // 2) * .55, .8, .8)


def oars(m, side, n, z0, z1, x, y, L, drop=1.9, col=WOOD):
    """Riemen: aussen liegende Teile werden im Shader bewegt."""
    for k in range(n):
        z = z0 + (z1 - z0) * (k + .5) / n
        m.beam((side * x, y, z), (side * (x + L), y - drop, z - .3), .085, .085, "timber", col, F_OAR)
        m.beam((side * (x + L * .82), y - drop * .82, z - .25), (side * (x + L), y - drop, z - .3), .26, .05, "planks", col, F_OAR)


@ship("ship_trireme")
def f(m):
    """Kriegsschiff mit drei Ruderreihen und Rammsporn."""
    L, B = 32.0, 5.2
    hull(m, L, B, -1.1, 1.5, 1.3, 2.3, (.90, .74, .54), bow=.99, stern=.97, n=20, stripe=(WHITE, F_TEAM, "cloth"), ram=2.6)
    for s in (-1, 1):
        m.box(min(s * 2.4, s * 3.1), 1.5, -11.0, max(s * 2.4, s * 3.1), 2.15, 10.5, "planks", (.82, .62, .42), faces="NSEWTB", seg=6)
        oars(m, s, 13, -10.4, 9.8, 2.9, 1.8, 3.6, 2.0)
        oars(m, s, 12, -9.8, 9.2, 2.5, 1.2, 3.3, 1.5, (.92, .86, .74))
        for k in range(10):
            with m.at(s * 3.12, 2.35, -9.5 + k * 2.1, 90 * s, rx=90):
                m.lathe([(.36, 0), (.12, .07), (0, .10)], 9, "cloth", WHITE, flag=F_TEAM)
        with m.at(s * .56, .8, L / 2 - 1.2, 62 * s):
            m.disc(0, 0, 0, .01, 4) if False else None
        m.sphere(s * .62, 1.6, L / 2 - 2.2, .24, 7, 5, "marble", WHITE)
        m.sphere(s * .76, 1.6, L / 2 - 2.05, .12, 6, 4, "plaster", DARK)
    m.box(-1.1, 1.5, -10.5, 1.1, 2.5, 10.0, "planks", (.9, .74, .54), faces="NSEWT", seg=6)
    mast(m, 1.4, 12.0, 2.3, .18, 2.4)
    sail(m, 1.8, 4.2, 10.8, 9.2, 1.7, col=(.95, .90, .80), stripes=(WHITE, F_TEAM), n=7)
    swan(m, -L / 2 + .3, 3.9, 1.5)
    steering(m, L, B, 2.6)
    # Heckzelt des Kommandanten
    m.box(-1.6, 1.5, -13.8, 1.6, 2.1, -10.8, "planks", WOOD, faces="NSEWT")
    an = np.linspace(0, math.pi, 7)
    p = [(1.5 * math.cos(a), 2.1 + 1.7 * math.sin(a)) for a in an]
    for (xa, ya), (xb, yb) in zip(p[:-1], p[1:]):
        m.quad((xa, ya, -10.9), (xa, ya, -13.7), (xb, yb, -13.7), (xb, yb, -10.9), "cloth", WHITE, F_TEAM)
        m.quad((xb, yb, -10.9), (xb, yb, -13.7), (xa, ya, -13.7), (xa, ya, -10.9), "cloth", (.8, .8, .8), F_TEAM)
    # Turm am Bug
    m.box(-1.3, 1.5, 8.6, 1.3, 4.6, 11.0, "planks", (.80, .62, .44), faces="NSEW")
    for s in range(4):
        with m.at(0, 0, 9.8, s * 90):
            for k in (-1, 0, 1):
                m.cbox(k * .9, 4.6, 1.2, .5, .5, .16, "planks", (.80, .62, .44))
    m.quad((-1.3, 4.6, 11.0), (1.3, 4.6, 11.0), (1.3, 4.6, 8.6), (-1.3, 4.6, 8.6), "planks", WOOD)


@ship("ship_transport")
def f(m):
    """Truppentransporter."""
    L, B = 25.0, 6.0
    hull(m, L, B, -1.3, 1.3, 1.0, 1.7, (.84, .68, .50), n=15, stripe=(WHITE, F_TEAM, "cloth"))
    mast(m, 1.2, 12.0, 1.3, .19, 2.7)
    sail(m, 1.6, 3.6, 10.6, 9.0, 1.8, col=(.93, .86, .74), stripes=(WHITE, F_TEAM), n=5)
    for s in (-1, 1):
        oars(m, s, 8, -7.0, 7.0, 2.9, 1.5, 3.2, 1.9)
        for k in range(7):
            with m.at(s * 3.12, 1.95, -6.4 + k * 2.1, 90 * s, rx=90):
                m.lathe([(.36, 0), (.12, .07), (0, .10)], 9, "cloth", WHITE, flag=F_TEAM)
    swan(m, -L / 2 + .2, 3.2, 1.2)
    steering(m, L, B, 2.2)
    m.box(-1.8, 1.3, -9.6, 1.8, 3.0, -6.6, "planks", (.8, .64, .46), faces="NSEW")
    m.box(-2.0, 3.0, -9.8, 2.0, 3.14, -6.4, "planks", WOOD, faces="NSEWT")


@ship("ship_pirate")
def f(m):
    """Liburne der Piraten mit dunklen Segeln."""
    L, B = 22.0, 4.4
    hull(m, L, B, -1.0, 1.1, 1.1, 1.8, (.46, .36, .28), bow=.99, stern=.97, n=16, stripe=((.20, .15, .13), 0, "planks"), ram=1.8)
    mast(m, 1.0, 10.0, 1.1, .16, 2.0)
    sail(m, 1.4, 3.2, 8.8, 7.6, 1.5, col=(.30, .25, .24), stripes=((.48, .10, .09), 0), n=5)
    for s in (-1, 1):
        oars(m, s, 9, -7.6, 6.6, 2.1, 1.3, 3.2, 1.8, DWOOD)
        for k in range(6):
            with m.at(s * 2.32, 1.75, -6.4 + k * 2.2, 90 * s, rx=90):
                m.lathe([(.34, 0), (.12, .07), (0, .10)], 8, "planks", (.55, .30, .22))
    swan(m, -L / 2 + .2, 2.9, 1.1)
    steering(m, L, B, 2.0)


@ship("ship_fishing")
def f(m):
    L, B = 8.0, 2.6
    hull(m, L, B, -.6, .35, .4, .5, (.80, .66, .50), n=9, rail=.42, stripe=((.36, .52, .64), 0, "planks"))
    mast(m, .6, 5.2, .35, .09, 1.1)
    sail(m, .8, 1.4, 4.6, 3.6, .7, col=(.94, .84, .62), n=3)
    m.basket(.4, -1.4, .35, .3, .3, (.66, .74, .80))
    m.basket(-.4, -1.7, .35, .3, .3, (.66, .74, .80))
    with limb_people(m, (0, .35, -2.4)):
        pass


@contextmanager
def limb_people(m, at):
    """Setzt eine sitzende Figur als starres Teil ins Gebaeudematerial."""
    yield
    x, y, z = at
    m.lathe([(.20, y + .3), (.19, y + .6), (.16, y + .85), (.05, y + .95)], 8, "cloth", (.76, .60, .42), True, x=x, z=z)
    m.sphere(x, y + 1.08, z, .12, 8, 5, "plaster", SKIN, sy=1.2)
    m.sphere(x, y + 1.13, z - .02, .13, 8, 5, "thatch", (.9, .8, .6), sy=.7)


@ship("ship_wreck")
def f(m):
    with m.at(0, -.8, 0, rz=24, rx=-8):
        hull(m, 15.0, 4.6, -1.1, .9, .7, 1.0, (.50, .42, .36), n=11)
        m.beam((0, .9, 1.0), (1.2, 6.0, 3.0), .2, .2, "timber", DWOOD)
