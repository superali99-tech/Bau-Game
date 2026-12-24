"""Portraets als Marmorbuesten: Abstandsfelder, per Strahlverfolgung berechnet -> assets/ui/portraits/*.webp"""
import math
import os
import sys

import numpy as np
from numba import njit, prange
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "ui", "portraits")
# Parameter: jaw, age, hair(0 kahl,1 kurz lockig,2 Frau,3 Stirnglatze,4 Glatze mit Kranz), beard, laurel, helmet, nose, gaze, turn, wide, bun
KEYS = ["jaw", "age", "hair", "beard", "laurel", "helmet", "nose", "gaze", "turn", "wide", "bun", "veil", "seed"]
BUSTS = {
    "hadrian": dict(jaw=1.04, age=.45, hair=1, beard=1.0, laurel=1, nose=1.05, gaze=.10, turn=24, wide=1.02, seed=1),
    "aelia": dict(jaw=.86, age=.0, hair=2, nose=.82, gaze=-.06, turn=-24, wide=.93, bun=1, seed=2),
    "varro": dict(jaw=1.10, age=.55, hair=1, helmet=1, nose=1.12, gaze=.05, turn=20, wide=1.03, seed=3),
    "terentia": dict(jaw=.87, age=.12, hair=2, nose=.86, gaze=.06, turn=26, wide=.95, bun=2, seed=4),
    "crassus": dict(jaw=1.08, age=.9, hair=4, nose=1.15, gaze=-.05, turn=-22, wide=1.08, seed=5),
    "galba": dict(jaw=.92, age=.8, hair=3, nose=1.22, gaze=.16, turn=28, wide=.92, seed=6),
    "philippa": dict(jaw=.85, age=.05, hair=2, nose=.80, gaze=-.10, turn=-28, wide=.92, bun=1, laurel=1, seed=7),
    "drusus": dict(jaw=1.06, age=.25, hair=1, beard=.35, nose=1.05, gaze=-.06, turn=-20, wide=1.0, seed=8),
    "flaccus": dict(jaw=1.18, age=.5, hair=3, beard=.8, nose=1.18, gaze=.04, turn=22, wide=1.16, seed=9),
    "serena": dict(jaw=.88, age=.25, hair=2, nose=.88, gaze=.08, turn=24, wide=.95, bun=2, veil=1, seed=10),
    "merula": dict(jaw=1.10, age=.35, hair=3, beard=.9, nose=1.0, gaze=-.08, turn=-26, wide=1.10, seed=12),
    "corvus": dict(jaw=1.10, age=.6, hair=1, helmet=1, beard=.35, nose=1.15, gaze=-.05, turn=-20, wide=1.02, seed=13),
    "pirate": dict(jaw=1.05, age=.6, hair=0, beard=1.25, nose=1.2, gaze=.0, turn=-18, wide=1.02, veil=2, seed=11),
}


@njit(fastmath=True)
def smin(a, b, k):
    h = max(k - abs(a - b), 0.0) / k
    return min(a, b) - h * h * k * .25


@njit(fastmath=True)
def smax(a, b, k):
    return -smin(-a, -b, k)


@njit(fastmath=True)
def ell(x, y, z, cx, cy, cz, a, b, c):
    x, y, z = x - cx, y - cy, z - cz
    k0 = math.sqrt((x / a) ** 2 + (y / b) ** 2 + (z / c) ** 2)
    k1 = math.sqrt((x / (a * a)) ** 2 + (y / (b * b)) ** 2 + (z / (c * c)) ** 2)
    return k0 * (k0 - 1.0) / (k1 + 1e-9)


@njit(fastmath=True)
def cap(x, y, z, ax, ay, az, bx, by, bz, ra, rb):
    px, py, pz = x - ax, y - ay, z - az
    dx, dy, dz = bx - ax, by - ay, bz - az
    t = (px * dx + py * dy + pz * dz) / (dx * dx + dy * dy + dz * dz + 1e-9)
    t = min(1.0, max(0.0, t))
    return math.sqrt((px - t * dx) ** 2 + (py - t * dy) ** 2 + (pz - t * dz) ** 2) - (ra + (rb - ra) * t)


@njit(fastmath=True)
def h3(i, j, k):
    n = (int(i) * 73856093) ^ (int(j) * 19349663) ^ (int(k) * 83492791)
    n = (n ^ (n >> 13)) * 1274126177 & 0x7FFFFFFF
    return n / 2147483647.0


@njit(fastmath=True)
def noise(x, y, z):
    i, j, k = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x - i, y - j, z - k
    fx, fy, fz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)
    r = 0.0
    for a in range(2):
        for b in range(2):
            for c in range(2):
                r += h3(i + a, j + b, k + c) * (fx if a else 1 - fx) * (fy if b else 1 - fy) * (fz if c else 1 - fz)
    return r


@njit(fastmath=True)
def cells(x, y, z):
    """Abstand zur naechsten Zellmitte: Lockenmuster."""
    i, j, k = math.floor(x), math.floor(y), math.floor(z)
    best = 9.0
    for a in range(-1, 2):
        for b in range(-1, 2):
            for c in range(-1, 2):
                u, v, w = i + a, j + b, k + c
                dx = u + .2 + .6 * h3(u, v, w) - x
                dy = v + .2 + .6 * h3(u + 31, v, w) - y
                dz = w + .2 + .6 * h3(u, v + 57, w) - z
                d = dx * dx + dy * dy + dz * dz
                if d < best:
                    best = d
    return math.sqrt(best)


@njit(fastmath=True)
def sdf(x, y, z, p):
    jaw, age, hair, beard, laurel, helmet, nosef, gaze, wide, bun, veil, seed = p[0], p[1], p[2], p[3], p[4], p[5], p[6], p[7], p[9], p[10], p[11], p[12]
    X = x / wide
    ax = abs(X)
    # Schaedel und Gesicht
    d = ell(X, y, z, 0, .26, -.10, .68, .76, .86)
    d = smin(d, ell(X, y, z, 0, -.34, .14, .50 * jaw, .66, .60), .30)
    d = smin(d, ell(ax, y, z, .34, -.20, .46, .17, .15, .17), .20)
    d = smin(d, ell(ax, y, z, .33 * jaw, -.62, .12, .16, .17, .26), .22)
    d = smin(d, ell(X, y, z, 0, -.86, .47, .17 * jaw, .12, .15), .18)
    # Brauen, Augenhoehlen
    d = smin(d, cap(ax, y, z, .08, .115, .74, .38, .13, .58, .055, .040), .13)
    d = smax(d, -ell(ax, y, z, .235, -.005, .83, .155, .095, .16), .11)
    e = ell(ax, y, z, .235, -.005, .565, .135, .13, .145)
    ey = X - gaze * .16 * (1 if X > 0 else 1)
    pupil = math.sqrt((abs(ey) - .235) ** 2 + (y + .002) ** 2 + (z - .725) ** 2) - .030
    e = max(e, -pupil)
    lid = max(ell(ax, y, z, .235, -.005, .565, .158, .150, .166), -(y - (.040 - (ax - .235) ** 2 * 2.2)))
    lid2 = max(ell(ax, y, z, .235, -.005, .565, .152, .146, .160), (y - (-.062 + (ax - .235) ** 2 * 1.8)))
    d = smin(d, e, .012)
    d = smin(d, min(lid, lid2), .022)
    # Nase
    n = cap(X, y, z, 0, .10, .70, 0, -.25, .70 + .245 * nosef, .058, .086)
    n = smin(n, cap(ax, y, z, .075, -.285, .80, .075, -.30, .83, .062, .058), .07)
    n = smax(n, -cap(ax, y, z, .055, -.36, .86, .06, -.31, .88, .026, .022), .03)
    d = smin(d, n, .085)
    # Mund
    m = cap(ax, y, z, .0, -.500, .765, .165, -.535, .665, .046, .022)
    m = smin(m, cap(ax, y, z, .0, -.605, .755, .13, -.590, .685, .054, .024), .03)
    d = smin(d, m, .055)
    d = smax(d, -cap(ax, y, z, .0, -.553, .835, .185, -.557, .700, .014, .010), .025)
    d = smax(d, -ell(X, y, z, 0, -.425, .80, .030, .055, .05), .05)
    # Alter: Falten
    if age > .02:
        w = cap(ax, y, z, .125, -.30, .800, .235, -.55, .650, .018, .012)
        d = smax(d, -w, .05 * age + .012)
        for q in range(3 if age > .3 else 0):
            w = cap(ax, y, z, 0, .36 + q * .085, .775 - q * .030, .34, .345 + q * .085, .64 - q * .04, .004, .001)
            d = smax(d, -w, .040 * age + .012)
        d = smax(d, -cap(ax, y, z, .035, .12, .80, .045, .21, .79, .010, .008), .03 * age + .004)
    # Ohren
    o = ell(ax, y, z, .665, -.06, -.02, .055, .19, .125)
    o = smax(o, -ell(ax, y, z, .725, -.05, .02, .045, .125, .075), .03)
    d = smin(d, o, .04)
    # Hals, Bueste
    d = smin(d, cap(x, y, z, 0, -.62, -.16, 0, -1.55, -.26, .37 * (.86 if hair == 2 else 1.0), .41), .14)
    neck = cap(ax, y, z, .30, -.78, .02, .05, -1.42, .16, .055, .05)
    d = smin(d, neck, .12)
    s = ell(x, y, z, 0, -2.10, -.26, 1.32, .68, .56)
    mat = 0
    f = .030 * math.sin(x * 9.0 + y * 13.0 + 3.0 * noise(x * 2.0, y * 2.0, z)) + .022 * math.sin(x * 17.0 - y * 9.0)
    c = ell(x, y, z, 0, -2.10, -.22, 1.37, .72, .62) - f * min(1.0, max(0.0, (-y - 1.35) * 4.0))
    # Ausschnitt des Gewands
    c = smax(c, -(ell(x, y, z, .10, -1.20, .42, .40, .42, .55)), .08)
    d = smin(d, s, .12)
    if c < d:
        d = c
        mat = 4
    # Haar
    hd = 9.0
    if hair == 1 or hair == 3 or hair == 4:
        L = 8.5
        cz_ = cells(x * L + seed * 7, y * L, z * L)
        shell = ell(X, y, z, 0, .27, -.13, .735, .815, .915) + (cz_ - .52) * .085
        if hair == 1:
            line = (z - .34) - (y - .52) * .95 + abs(X) ** 2 * .35
            low = (.02 - y) + (z + .12) * 1.4
        elif hair == 3:
            line = (z - .12) - (y - .62) * .35 + max(0.0, .30 - abs(X)) * -1.1
            low = (.02 - y) + (z + .12) * 1.4
        else:
            line = (y - .34) + z * .25
            low = (.0 - y) + (z + .12) * 1.4
        hd = smax(shell, line, .10)
        hd = smax(hd, low, .10)
        # Koteletten und Nacken
        hd = min(hd, smax(shell, max(z + .10, -y - .52), .08))
        hd = smax(hd, -y - .60, .05)
    elif hair == 2:
        ph = math.atan2(y - .05, abs(X) + .02)
        wave = math.sin((z * 5.0 - ph * 5.5) * 2.6 + .6 * math.sin(z * 9.0)) * .022 + .010 * math.sin(z * 46.0 + ph * 22.0)
        shell = ell(X, y, z, 0, .25, -.13, .775, .825, .930) - wave
        part = abs(X) * .55
        line = (z - .47) - (y - .50) * .85 + part * -.10 + (abs(X) ** 2) * .30
        low = (-.13 - y) + (z - .10) * .75
        hd = smax(shell, line, .07)
        hd = smax(hd, low, .10)
        hd = smax(hd, -(cap(X, y, z, 0, .55, .75, 0, 1.12, -.2, .016, .016)), .05)
        if bun == 1:
            b = ell(x, y, z, 0, .42, -1.06, .36, .34, .30) - .022 * math.sin(math.atan2(y - .42, x) * 9.0 + z * 16.0)
            hd = smin(hd, b, .08)
        else:
            for q in range(3):
                r = .50 - q * .12
                yy = .90 + q * .115
                t = math.sqrt((math.sqrt(x * x + (z + .30) ** 2) - r) ** 2 + (y - yy) ** 2) - .085 - .014 * math.sin(math.atan2(z + .3, x) * 22.0 + (y - yy) * 26.0)
                hd = smin(hd, t, .03)
        # Haarstraehne am Hals
        hd = smin(hd, cap(ax, y, z, .60, -.12, -.08, .52, -.95, -.02, .085, .045) + .010 * math.sin(y * 30.0), .06)
    if beard > 0:
        L = 9.5
        cz_ = cells(x * L + 3, y * L * .8 + seed, z * L)
        bs = ell(X, y, z, 0, -.40, .12, .555 * jaw, .70, .66)
        bs = smin(bs, ell(X, y, z, 0, -.92, .42, .27 * jaw, .20 * (.6 + beard * .6), .22), .16) + (cz_ - .5) * .075 - .035 * (beard - .6)
        reg = (y + .36) + max(0.0, .60 - abs(X)) * .55 * (1.0 if z > .3 else .0)
        bs = smax(bs, reg, .09)
        bs = smax(bs, -ell(X, y, z, 0, -.56, .80, .185, .075, .24), .05)
        bs = smax(bs, .02 - (z + .12) * 1.0 - .02, .08)
        mu = cap(ax, y, z, .02, -.445, .80, .22, -.545, .66, .042, .028) + (cz_ - .5) * .030
        hd = min(hd, min(bs, mu))
    if hd < d:
        d = smin(d, hd, .025)
        mat = 5
    # Schleier / Kopftuch
    if veil == 1:
        v = ell(X, y, z, 0, .22, -.22, .86, .92, .98) - .012 * math.sin(y * 15.0 + x * 5.0)
        v = smax(v, (z - .22) - (y - .3) * .28, .06)
        v = smin(v, cap(ax, y, z, .74, .0, -.25, .92, -1.5, -.30, .17, .30) - .020 * math.sin(x * 26.0 + z * 14.0), .16)
        inner = ell(X, y, z, 0, .22, -.20, .80, .87, .97)
        v = smax(v, -inner, .04)
        if v < d:
            d = v
            mat = 4
    elif veil == 2:
        v = ell(X, y, z, 0, .30, -.13, .745, .80, .925) - .012 * math.sin(y * 20.0 + x * 7.0 + z * 6.0)
        v = smax(v, .31 - y - z * .10 + .02 * abs(X), .04)
        kn = min(ell(ax, y, z, .74, .16, -.42, .10, .09, .10), cap(x, y, z, .74, .12, -.45, .86, -.32, -.52, .05, .10))
        v = smin(v, kn, .05)
        if v < d:
            d = v
            mat = 2
        r = math.sqrt((math.sqrt((y + .33) ** 2 + (z - .0) ** 2) - .075) ** 2 + (ax - .67) ** 2) - .020
        if r < d:
            d = r
            mat = 1
    # Lorbeerkranz
    if laurel > 0:
        l = 9.0
        for q in range(9):
            a = .30 + q * .27
            cxx, czz = math.sin(a) * .76, math.cos(a) * .92 - .12
            cy_ = .52 - q * .035
            for s_ in (0, 1):
                yy = cy_ + (.075 if s_ else -.045)
                # Blatt zeigt nach vorn oben
                ux, uz = -math.cos(a), math.sin(a)
                px, py, pz = ax - cxx, y - yy, z - czz
                u = px * ux + pz * uz - 0.02
                nrm = px * math.sin(a) + pz * math.cos(a)
                v_ = py - u * (.55 if s_ else -.25)
                k0 = math.sqrt((u / .165) ** 2 + (v_ / .060) ** 2 + (nrm / .030) ** 2)
                l = min(l, (k0 - 1.0) * .030)
        l = min(l, math.sqrt((math.sqrt((X / .76) ** 2 + ((z + .12) / .92) ** 2) - 1.0) ** 2 * .6 + (y - .50 + .14 * (1 - (z + .12))) ** 2) - .022)
        if l < d:
            d = l
            mat = 1
    if helmet > 0:
        hl = abs(ell(X, y, z, 0, .29, -.12, .80, .86, .98)) - .022
        hl = smax(hl, .20 - y + (z - .1) * .30, .03)
        hl = max(hl, -(y - .1) if z < -9 else hl)
        gd = abs(ell(X, y, z, 0, .29, -.12, .80, .92, .98)) - .02
        gd = max(max(gd, y - .30), max(-.55 - y, max(z - .30 + (y + .1) * .2, -.42 - z)))
        rim = cap(ax, y, z, 0, .27, .86, .62, .20, .50, .035, .030)
        neckg = max(max(abs(ell(X, y, z, 0, -.05, -.30, .92, .80, 1.0)) - .02, y - .1), max(-.62 - y, z + .35))
        hl = min(min(hl, rim), min(gd, neckg))
        crest = max(max(abs(ell(x * 3.2, y, z, 0, .52, -.18, .42, 1.02, 1.22)) - .02, 9.0 if y < .4 else -9.0), -9.0)
        cr = ell(x, y, z, 0, .60, -.20, .085, .92, 1.15) + .016 * math.sin(math.atan2(y - .3, z + .2) * 60.0)
        cr = max(cr, -ell(X, y, z, 0, .29, -.12, .84, .92, 1.03))
        cr = max(cr, .35 - y)
        if hl < d:
            d = hl
            mat = 2
        if cr < d:
            d = cr
            mat = 3
    return d, mat


@njit(parallel=True, fastmath=True)
def render(n, p, turn, kl, rl):
    img = np.zeros((n, n, 4))
    ca, sa = math.cos(turn), math.sin(turn)
    for j in prange(n):
        for i in range(n):
            sx, sy = (i + .5) / n * 2 - 1, 1 - (j + .5) / n * 2
            # leichte Perspektive
            ox, oy, oz = 0.0, -.10, 9.0
            dx, dy, dz = sx * 1.42 / 9.0, sy * 1.42 / 9.0, -1.0
            L = math.sqrt(dx * dx + dy * dy + 1)
            dx, dy, dz = dx / L, dy / L, dz / L
            t, hit, mat = 6.6, False, 0
            for _ in range(150):
                x, y, z = ox + dx * t, oy + dy * t, oz + dz * t
                qx, qz = x * ca - z * sa, x * sa + z * ca
                d, mat = sdf(qx, y, qz, p)
                if d < .0012:
                    hit = True
                    break
                t += d * .62
                if t > 12.5:
                    break
            if not hit:
                continue
            e = .0025
            g = np.zeros(3)
            for a in range(3):
                for s in (-1, 1):
                    u, v, w = x + (s * e if a == 0 else 0), y + (s * e if a == 1 else 0), z + (s * e if a == 2 else 0)
                    dd, _m = sdf(u * ca - w * sa, v, u * sa + w * ca, p)
                    g[a] += s * dd
            g /= math.sqrt((g ** 2).sum()) + 1e-12
            # Verdeckung
            ao, sc = 0.0, 1.0
            for q in range(6):
                h = .02 + .07 * q
                u, v, w = x + g[0] * h, y + g[1] * h, z + g[2] * h
                dd, _m = sdf(u * ca - w * sa, v, u * sa + w * ca, p)
                ao += max(h - dd, 0) * sc
                sc *= .72
            ao = max(0.0, 1.0 - 1.55 * ao)
            sh, tt = 1.0, .03
            for _ in range(42):
                u, v, w = x + kl[0] * tt, y + kl[1] * tt, z + kl[2] * tt
                dd, _m = sdf(u * ca - w * sa, v, u * sa + w * ca, p)
                sh = min(sh, .5 + .5 * dd / (.045 * tt + .004))
                if sh < 0:
                    break
                tt += min(max(dd * .8, .012), .16)
                if tt > 3.2:
                    break
            sh = max(sh, 0.0)
            sh = sh * sh * (3 - 2 * sh)
            nk = g[0] * kl[0] + g[1] * kl[1] + g[2] * kl[2]
            nr = max(0.0, g[0] * rl[0] + g[1] * rl[1] + g[2] * rl[2])
            wrap = max(0.0, (nk + .22) / 1.22)
            key = (.25 * wrap + .75 * max(nk, 0.0)) * (.10 + .90 * sh)
            up = .5 + .5 * g[1]
            qx, qz = x * ca - z * sa, x * sa + z * ca
            v = noise(qx * 3 + 9, y * 3, qz * 3) * .6 + noise(qx * 9, y * 9, qz * 9) * .3 + noise(qx * 26, y * 26, qz * 26) * .1
            vein = abs(math.sin((qx * 2.1 + y * 3.3 + qz * 1.4) + 5.5 * v))
            vein = max(0.0, 1.0 - vein * 9.0) * .16
            hx, hy, hz = kl[0] - dx, kl[1] - dy, kl[2] - dz
            hl = math.sqrt(hx * hx + hy * hy + hz * hz)
            spb = max(0.0, (g[0] * hx + g[1] * hy + g[2] * hz) / hl)
            if mat in (0, 4, 5):
                b = (.90 if mat == 0 else (.86 if mat == 4 else .80)) + .10 * (v - .5) - vein
                cr, cg, cb = b, b * .955, b * .885
                sp, pw = .16, 34.0
            elif mat == 1:
                cr, cg, cb = .95, .68, .24
                sp, pw = .9, 26.0
            elif mat == 2:
                cr, cg, cb = (.62, .16, .12) if p[11] == 2 else (.70, .47, .22)
                sp, pw = (.05, 10.0) if p[11] == 2 else (.85, 30.0)
            else:
                cr, cg, cb = .62, .09, .07
                sp, pw = .08, 12.0
            spec = sp * spb ** pw * sh
            fr = (1 - max(0.0, -(g[0] * dx + g[1] * dy + g[2] * dz))) ** 3
            r = cr * (key * 1.42 + ao * (.17 + .15 * up)) + spec + cr * nr * .55 * ao + fr * .10 * ao
            gg = cg * (key * 1.32 + ao * (.18 + .17 * up)) + spec * .95 + cg * nr * .40 * ao + fr * .09 * ao
            bb = cb * (key * 1.14 + ao * (.21 + .21 * up)) + spec * .85 + cb * nr * .28 * ao + fr * .10 * ao
            # Lichtstreuung im Stein: Schatten nicht grau, sondern warm
            tm = (1 - sh) * max(0.0, nk) * .10
            img[j, i, 0], img[j, i, 1], img[j, i, 2], img[j, i, 3] = r + tm, gg + tm * .55, bb + tm * .35, 1.0
    return img


KL = np.array([-.55, .62, .56]) / np.linalg.norm([-.55, .62, .56])
RL = np.array([.75, .30, -.58]) / np.linalg.norm([.75, .30, -.58])


def back(n, seed):
    y, x = np.mgrid[0:n, 0:n] / n * 2 - 1
    r = np.hypot(x * .9 + .15, y * .9 + .25)
    c = np.stack([.36 - .24 * r, .10 - .065 * r, .075 - .045 * r], -1)
    return np.clip(c, .02, 1)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    N, SS = 256, 2
    if len(sys.argv) > 1 and sys.argv[1] == "test":
        N, SS = 200, 1
        names = sys.argv[2:] or list(BUSTS)
        out = os.environ.get("TMPOUT", "/tmp")
    else:
        names, out = sys.argv[1:] or list(BUSTS), OUT
    for nm in names:
        b = BUSTS[nm]
        dflt = dict(jaw=1.0, nose=1.0, wide=1.0)
        p = np.array([float(b.get(k, dflt.get(k, 0.0))) for k in KEYS])
        im = render(N * SS, p, math.radians(b.get("turn", 20)), KL, RL)
        a = im[..., 3:]
        c = im[..., :3]
        c = np.where(c > 0, c, 0)
        c = c * .74
        c = np.clip(c * (1 + c * .10) / (1 + c * .42), 0, 1) ** (1 / 1.72)
        c = np.clip(c + (c - .55) * .16, 0, 1)
        bg = back(N * SS, int(p[12])) ** (1 / 1.35)
        o = c * a + bg * (1 - a)
        o = o.reshape(N, SS, N, SS, 3).mean((1, 3))
        Image.fromarray((np.clip(o, 0, 1) * 255).astype(np.uint8)).save(os.path.join(out, nm + (".png" if out != OUT else ".webp")), quality=90)
    print(len(names), "Portraets")
