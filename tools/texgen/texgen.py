#!/usr/bin/env python3
"""PAX ROMANA - Texturgenerator (vollstaendig prozedural, kachelbar).

Jede Schicht liefert Albedo+Rauheit (RGBA) und Normale+Verdeckung (RGB).
Ausgabe als Kachelbogen fuer Texture2DArray, in hoher (_hi, PC) und
halber Aufloesung (_lo, Android).

Aufruf:  python texgen.py [terrain|building|foliage|misc] ...
"""
import math
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from numba import njit
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as ndi

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures")
S = 1024


# ----------------------------------------------------------- Grundfunktionen
@njit(cache=True)
def _h(ix, iz, seed):
    h = (ix * 374761393 + iz * 668265263 + seed * 982451653) & 0xFFFFFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFFFF) / 16777216.0


@njit(cache=True)
def _tperlin(n, px, pz, seed):
    """Kachelbares Gradientenrauschen mit px*pz Perioden."""
    out = np.zeros((n, n), np.float32)
    for j in range(n):
        z = j / n * pz
        z0 = int(z)
        fz = z - z0
        v = fz * fz * fz * (fz * (fz * 6 - 15) + 10)
        for i in range(n):
            x = i / n * px
            x0 = int(x)
            fx = x - x0
            u = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
            r = 0.0
            for a in range(2):
                for b in range(2):
                    g = _h((x0 + a) % px, (z0 + b) % pz, seed) * 6.2831853
                    d = math.cos(g) * (fx - a) + math.sin(g) * (fz - b)
                    wx = u if a else 1 - u
                    wz = v if b else 1 - v
                    r += d * wx * wz
            out[j, i] = r * 1.5
    return out


def noise(p, octaves=4, seed=0, gain=0.5, pz=None, n=S, ridged=False):
    pz = pz or p
    out = np.zeros((n, n), np.float32)
    a, t = 1.0, 0.0
    for o in range(octaves):
        v = _tperlin(n, p << o, pz << o, seed + o * 17)
        if ridged:
            v = 1 - 2 * np.abs(v)
        out += v * a
        t += a
        a *= gain
    return out / t


@njit(cache=True)
def _worley(n, p, seed, jitter):
    f1 = np.zeros((n, n), np.float32)
    f2 = np.zeros((n, n), np.float32)
    cid = np.zeros((n, n), np.float32)
    ex = np.zeros((n, n), np.float32)
    for j in range(n):
        z = j / n * p
        z0 = int(z)
        for i in range(n):
            x = i / n * p
            x0 = int(x)
            b1 = 1e9
            b2 = 1e9
            c = 0.0
            ax = az = 0.0
            for a in range(-2, 3):
                for b in range(-2, 3):
                    cx = x0 + a
                    cz = z0 + b
                    qx = cx + 0.5 + (_h(cx % p, cz % p, seed) - 0.5) * jitter
                    qz = cz + 0.5 + (_h(cx % p, cz % p, seed + 7) - 0.5) * jitter
                    d = (qx - x) ** 2 + (qz - z) ** 2
                    if d < b1:
                        b1 = d
                        c = _h(cx % p, cz % p, seed + 13)
                        ax, az = qx - x, qz - z
            # Abstand zur naechsten Zellkante
            e = 1e9
            for a in range(-2, 3):
                for b in range(-2, 3):
                    cx = x0 + a
                    cz = z0 + b
                    qx = cx + 0.5 + (_h(cx % p, cz % p, seed) - 0.5) * jitter - x
                    qz = cz + 0.5 + (_h(cx % p, cz % p, seed + 7) - 0.5) * jitter - z
                    dx = qx - ax
                    dz = qz - az
                    L = math.sqrt(dx * dx + dz * dz)
                    if L > 1e-5:
                        m = (0.5 * (ax + qx) * dx + 0.5 * (az + qz) * dz) / L
                        if m < e:
                            e = m
                        d = qx * qx + qz * qz
                        if d < b2:
                            b2 = d
            f1[j, i] = math.sqrt(b1)
            f2[j, i] = math.sqrt(b2)
            cid[j, i] = c
            ex[j, i] = e
    return f1, f2, cid, ex


def worley(p, seed=0, jitter=0.9, n=S):
    return _worley(n, p, seed, jitter)


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    a = np.asarray(a, np.float32)
    b = np.asarray(b, np.float32)
    if t.ndim == 2:
        t = t[..., None]
    return a * (1 - t) + b * t


def rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], np.float32)


def blur(a, s):
    if a.ndim == 3:
        return np.stack([ndi.gaussian_filter(a[..., k], s, mode="wrap") for k in range(a.shape[2])], -1)
    return ndi.gaussian_filter(a, s, mode="wrap")


def warp(a, dx, dz):
    n = a.shape[0]
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    return ndi.map_coordinates(a, [yy + dz, xx + dx], order=1, mode="grid-wrap")


def pack(height, col, rough, strength=1.0, ao_amt=1.0, ao_sig=(4, 14)):
    """Hoehe -> Normale+AO, Farbe leicht mit Vertiefungen abdunkeln."""
    n = height.shape[0]
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
    dz = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
    k = strength * n / 64.0
    nx, nz = -dx * k, -dz * k
    ln = np.sqrt(nx * nx + nz * nz + 1)
    ao = np.ones((n, n), np.float32)
    for s in ao_sig:
        ao -= np.clip((blur(height, s) - height) * 1.6 * ao_amt, -0.1, 0.5)
    ao = np.clip(ao, 0.2, 1.0)
    # OpenGL-Konvention (Y nach oben)
    nrm = np.stack([nx / ln * 0.5 + 0.5, -nz / ln * 0.5 + 0.5, ao], -1)
    c = np.clip(col, 0, 1) * (0.62 + 0.38 * ao[..., None])
    if np.isscalar(rough):
        rough = np.full((n, n), rough, np.float32)
    return np.concatenate([np.clip(c, 0, 1), np.clip(rough, 0.04, 1)[..., None]], -1).astype(np.float32), nrm.astype(np.float32)


@njit(cache=True)
def _strokes(n, cnt, seed, lmin, lmax, wid, curve, dirx, dirz, spread, hgt, tint, shade_lo, shade_hi):
    """Halme/Nadeln als gebogene Striche mit Hoehe und Farbwert zeichnen (kachelnd)."""
    for k in range(cnt):
        x = _h(k, 1, seed) * n
        z = _h(k, 2, seed) * n
        if spread >= 3.14:
            a = _h(k, 3, seed) * 6.2831853
        else:
            a = math.atan2(dirz, dirx) + (_h(k, 3, seed) - 0.5) * 2 * spread
        L = lmin + (lmax - lmin) * _h(k, 4, seed)
        c = (_h(k, 5, seed) - 0.5) * curve
        base = _h(k, 6, seed)
        tn = _h(k, 7, seed)
        st = int(L * 1.5)
        for s in range(st):
            t = s / st
            aa = a + c * t
            x += math.cos(aa) / 1.5
            z += math.sin(aa) / 1.5
            w = wid * (1 - t * 0.85)
            hh = base * 0.55 + 0.45 * math.sin(t * 2.2)
            r = int(w + 1)
            for dj in range(-r, r + 1):
                for di in range(-r, r + 1):
                    d = math.sqrt((di + int(x) - x + 0.0) ** 2 + (dj + int(z) - z + 0.0) ** 2)
                    if d <= w + 0.35:
                        jj = (int(z) + dj) % n
                        ii = (int(x) + di) % n
                        if hh >= hgt[jj, ii]:
                            hgt[jj, ii] = hh
                            tint[jj, ii, 0] = tn
                            tint[jj, ii, 1] = shade_lo + (shade_hi - shade_lo) * (0.25 + 0.75 * t) * (1 - 0.35 * d / (w + 0.5))


def strokes(cnt, seed, lmin, lmax, wid, curve, d=(1, 0), spread=3.2, lo=0.35, hi=1.0, n=S):
    hgt = np.zeros((n, n), np.float32)
    tint = np.zeros((n, n, 2), np.float32)
    _strokes(n, cnt, seed, lmin, lmax, wid, curve, d[0], d[1], spread, hgt, tint, lo, hi)
    return hgt, tint[..., 0], tint[..., 1]


@njit(cache=True)
def _brick(n, rows, cols, off, seed, jx, jy):
    """Mauerverband: Abstand zur Fuge (in Pixeln), Stein-ID, lokale Koordinaten."""
    e = np.zeros((n, n), np.float32)
    cid = np.zeros((n, n), np.float32)
    lu = np.zeros((n, n), np.float32)
    lv = np.zeros((n, n), np.float32)
    rh = n / rows
    cw = n / cols
    for j in range(n):
        r = int(j / rh)
        v = j / rh - r
        o = (off * r) % 1.0
        for i in range(n):
            x = i / cw + o
            c = int(math.floor(x))
            # unregelmaessige Stossfugen
            jl = (_h(c % cols, r, seed) - 0.5) * jx
            jr = (_h((c + 1) % cols, r, seed) - 0.5) * jx
            u = x - c
            if u < jl:
                c -= 1
                u += 1
                jl, jr = (_h(c % cols, r, seed) - 0.5) * jx, jl
            elif u > 1 + jr:
                c += 1
                u -= 1
                jl, jr = jr, (_h((c + 1) % cols, r, seed) - 0.5) * jx
            du = min(u - jl, 1 + jr - u) * cw
            dv = min(v, 1 - v) * rh
            e[j, i] = min(du, dv)
            cid[j, i] = _h(c % cols, r, seed + 5)
            lu[j, i] = u
            lv[j, i] = v
    return e, cid, lu, lv


def bricks(rows, cols, off=0.5, seed=0, jx=0.0, n=S):
    return _brick(n, rows, cols, off, seed, jx, 0.0)


# ------------------------------------------------------------------ Gelaende
def t_grass(seed, c_lo, c_hi, c_tip, dry=0.0):
    hgt, tn, sh = strokes(62000, seed, 16, 46, 1.25, 1.6, lo=0.30, hi=1.0)
    n1 = noise(5, 4, seed + 1)
    n2 = noise(24, 3, seed + 2)
    base = mix(c_lo, c_hi, np.clip(tn * 0.75 + n1 * 0.6 + 0.15, 0, 1))
    base = mix(base, c_tip, np.clip((tn - 0.70) * 2.4, 0, 1) * (0.45 + 0.5 * dry))
    col = base * (0.36 + 0.78 * sh[..., None]) * (1 + n2[..., None] * 0.22)
    # Kleeblaetter / kleine Blumen
    f1, f2, cid, e = worley(34, seed + 5)
    dots = (f1 < 0.11) & (cid > 0.90)
    col[dots] = mix(col, rgb("#d8cf92") if dry < 0.5 else rgb("#c9b06a"), np.ones((S, S), np.float32) * 0.8)[dots]
    return pack(hgt * 0.9 + n1 * 0.2, col, 0.92 - 0.12 * sh, 0.85, 0.8, (3, 9))


def t_sand():
    n1 = noise(6, 5, 11)
    fine = noise(128, 3, 12, 0.7)
    yy, xx = np.mgrid[0:S, 0:S] / S
    w = noise(4, 3, 13) * 0.55
    rip = np.sin((yy * 22 + w * 6.0) * 2 * math.pi) * 0.5 + 0.5
    rip2 = np.sin((yy * 9 + xx * 2 + w * 4.0) * 2 * math.pi) * 0.5 + 0.5
    h = rip * 0.16 + rip2 * 0.14 + n1 * 0.22 + fine * 0.05
    col = mix(rgb("#cdb27c"), rgb("#ead9ab"), np.clip(0.5 + n1 * 0.7 + (rip - 0.5) * 0.30, 0, 1))
    col = col * (1 + fine[..., None] * 0.20)
    f1, f2, cid, e = worley(40, 15)
    sh = (f1 < 0.14) & (cid > 0.86)
    col[sh] = col[sh] * 0.45 + rgb("#f6efe0") * 0.55
    h = h + sh * 0.14
    return pack(h, col, 0.93, 0.8, 0.6)


def t_rock():
    """Geschichteter Kalkfels mit Verwitterung und wenigen feinen Kluften."""
    n1 = noise(3, 6, 21, 0.55)
    r = noise(4, 6, 22, 0.58, ridged=True)
    r2 = noise(9, 5, 30, 0.6, ridged=True)
    yy, xx = np.mgrid[0:S, 0:S] / S
    st = np.sin((yy * 7 + n1 * 1.5) * 2 * math.pi)
    st2 = np.sin((yy * 23 + n1 * 3.4 + noise(8, 3, 23) * 0.9) * 2 * math.pi)
    ledge = ss(-0.2, 0.9, st)
    f1, f2, cid, e = worley(5, 24, 1.0)
    e = warp(e, noise(10, 4, 25) * 110, noise(10, 4, 26) * 110)
    crack = (1 - ss(0.0, 0.028, e)) * ss(-0.05, 0.35, noise(4, 3, 35))
    fine = noise(64, 4, 27, 0.6)
    h = n1 * 0.55 + r * 0.55 + r2 * 0.26 + ledge * 0.22 + st2 * 0.07 - crack * 0.4 + fine * 0.10
    t = np.clip(0.48 + n1 * 0.7 + st * 0.10 + r * 0.25, 0, 1)
    col = mix(rgb("#7d7264"), rgb("#c6b89f"), t)
    col = mix(col, rgb("#a07f58"), np.clip(noise(5, 4, 28) * 1.6 - 0.15, 0, 1) * 0.55)
    col = mix(col, rgb("#5a5347"), np.clip(-r2 * 1.5, 0, 1) * 0.45)
    col = mix(col, rgb("#4e4a40"), crack * 0.6)
    li = np.clip(noise(9, 4, 29) * 2.2 - 0.6, 0, 1)
    col = mix(col, rgb("#8f9068"), li * 0.4)
    col = col * (1 + fine[..., None] * 0.35)
    return pack(h, col, 0.88 + n1 * 0.1, 1.35, 1.0, (4, 16))


def t_dirt():
    n1 = noise(5, 5, 31)
    fine = noise(80, 4, 32, 0.65)
    f1, f2, cid, e = worley(46, 33)
    peb = np.clip(1 - f1 / (0.16 + cid * 0.24), 0, 1) * (cid > 0.45)
    peb = np.sqrt(peb)
    h = n1 * 0.32 + fine * 0.10 + peb * 0.24
    col = mix(rgb("#84653f"), rgb("#b1905e"), np.clip(0.5 + n1 * 0.9, 0, 1))
    col = col * (1 + fine[..., None] * 0.35)
    pc = mix(rgb("#8a7f6d"), rgb("#c5b89c"), cid)
    col = mix(col, pc, ss(0.05, 0.4, peb) * 0.8)
    return pack(h, col, 0.95, 1.0, 0.9)


def t_forest():
    h1, tn, sh = strokes(30000, 41, 10, 30, 1.1, 1.0, lo=0.4, hi=1.0)
    h2, tn2, sh2 = strokes(6500, 42, 9, 17, 3.6, 2.5, lo=0.5, hi=1.0)
    n1 = noise(5, 4, 43)
    col = mix(rgb("#4a3a22"), rgb("#7d6236"), tn) * (0.4 + 0.6 * sh[..., None])
    leaf = mix(rgb("#5e6a2e"), rgb("#9a7a38"), tn2) * (0.45 + 0.6 * sh2[..., None])
    m = (h2 > h1 + 0.12).astype(np.float32)
    col = mix(col, leaf, m)
    moss = np.clip(n1 * 2.0, 0, 1)
    col = mix(col, rgb("#4f6030") * np.ones(3, np.float32), moss * 0.55)
    return pack(np.maximum(h1 * 0.6, h2), col, 0.95, 0.9, 1.0, (3, 9))


def t_field():
    """Gepflueger Acker mit Furchen."""
    yy, xx = np.mgrid[0:S, 0:S] / S
    n1 = noise(6, 5, 51)
    fine = noise(70, 4, 52, 0.65)
    fur = np.sin((yy * 8 + n1 * 0.10) * 2 * math.pi) * 0.5 + 0.5
    f1, f2, cid, e = worley(36, 53)
    clod = np.sqrt(np.clip(1 - f1 / 0.46, 0, 1))
    h = fur * 0.62 + clod * 0.24 + fine * 0.10
    col = mix(rgb("#553a22"), rgb("#8d6a43"), np.clip(fur * 0.6 + n1 * 0.6 + 0.2, 0, 1))
    col = col * (1 + fine[..., None] * 0.35)
    return pack(h, col, 0.95, 1.1, 1.0)


def t_gravel():
    f1, f2, cid, e = worley(30, 61, 0.95)
    g = np.sqrt(np.clip(e * 3.2, 0, 1))
    n1 = noise(5, 4, 62)
    fine = noise(90, 3, 63, 0.6)
    col = mix(rgb("#a08f72"), rgb("#d2c3a2"), cid)
    col = mix(rgb("#8a7450"), col, ss(0.15, 0.6, g))
    col = col * (1 + fine[..., None] * 0.2 + n1[..., None] * 0.25)
    return pack(g * 0.42 + n1 * 0.2, col, 0.93, 0.9, 0.9)


def t_snow():
    n1 = noise(5, 5, 71)
    fine = noise(110, 3, 72, 0.6)
    h = n1 * 0.4 + fine * 0.04
    col = mix(rgb("#dfe7ef"), rgb("#fbfcff"), np.clip(0.6 + n1, 0, 1)) * (1 + fine[..., None] * 0.05)
    return pack(h, col, 0.75, 0.6, 0.4)


TERRAIN = [
    lambda: t_grass(1, rgb("#4d5f26"), rgb("#7d8c3a"), rgb("#a9ad5a"), 0.15),
    lambda: t_grass(2, rgb("#8b7a3e"), rgb("#bda55c"), rgb("#dcc987"), 1.0),
    t_sand, t_rock, t_dirt, t_forest, t_field, t_gravel,
]


# ------------------------------------------------------------------ Gebaeude
def b_plaster():
    n1 = noise(3, 5, 101)
    n2 = noise(12, 5, 102, 0.6)
    fine = noise(100, 3, 103, 0.6)
    yy, xx = np.mgrid[0:S, 0:S] / S
    streak = np.clip(noise(26, 4, 104, pz=2) * 1.8 - 0.25, 0, 1)
    f1, f2, cid, e = worley(5, 105, 1.0)
    e = warp(e, noise(9, 4, 106) * 90, noise(9, 4, 107) * 90)
    crack = (1 - ss(0.0, 0.010, e)) * ss(0.05, 0.35, noise(4, 3, 108))
    h = n2 * 0.20 + fine * 0.05 - crack * 0.3
    v = np.clip(0.93 + n1 * 0.10 + n2 * 0.06, 0, 1)
    col = np.stack([v, v * 0.985, v * 0.955], -1)
    col = mix(col, rgb("#b9a88a"), streak * 0.22)
    col = mix(col, rgb("#8d7c64"), crack * 0.6)
    col = col * (1 + fine[..., None] * 0.05)
    return pack(h, col, 0.9, 0.55, 0.35)


def b_ashlar():
    """Quadermauerwerk aus Travertin (opus quadratum)."""
    e, cid, u, v = bricks(6, 4, 0.5, 111, 0.16)
    n1 = noise(6, 5, 112, 0.55)
    fine = noise(70, 4, 113, 0.6)
    pits = np.clip(noise(48, 3, 114, pz=20) * 2.4 - 0.85, 0, 1)
    edge = ss(1.0, 9.0, e + n1 * 3)
    h = edge * 0.55 + n1 * 0.12 + fine * 0.05 - pits * 0.16 + (cid - 0.5) * 0.12
    col = mix(rgb("#cdbd9c"), rgb("#efe4cb"), np.clip(cid * 0.75 + n1 * 0.5 + 0.15, 0, 1))
    col = mix(col, rgb("#9d8a68"), (1 - edge) * 0.75)
    col = mix(col, rgb("#a8946f"), pits * 0.6)
    col = col * (1 + fine[..., None] * 0.16)
    return pack(h, col, 0.86, 0.8, 0.8)


def b_rubble():
    """Bruchsteinmauer (opus incertum)."""
    f1, f2, cid, e = worley(11, 121, 0.95)
    n1 = noise(8, 4, 122)
    e = warp(e, noise(20, 3, 123) * 8, noise(20, 3, 124) * 8)
    fine = noise(80, 4, 125, 0.6)
    st = ss(0.03, 0.16, e)
    h = st * 0.62 + n1 * 0.12 + fine * 0.07 + (cid - 0.5) * 0.18
    col = mix(rgb("#8f8069"), rgb("#cbbb98"), cid)
    col = mix(col, rgb("#a27c56"), (np.modf(cid * 7.3)[0] > 0.78).astype(np.float32) * 0.5)
    col = mix(rgb("#b7a88b"), col, st)
    col = col * (1 + fine[..., None] * 0.30 + n1[..., None] * 0.2)
    return pack(h, col, 0.92, 0.95, 0.9)


def b_brick():
    e, cid, u, v = bricks(28, 7, 0.5, 131, 0.10)
    n1 = noise(5, 4, 132)
    fine = noise(90, 4, 133, 0.6)
    br = ss(1.5, 5.5, e + fine * 2.0)
    h = br * 0.42 + fine * 0.07 + (cid - 0.5) * 0.10
    col = mix(rgb("#a4593a"), rgb("#d08a5c"), cid)
    col = mix(col, rgb("#7d4632"), (np.modf(cid * 9.1)[0] > 0.82).astype(np.float32) * 0.7)
    col = mix(rgb("#cbb998"), col, br)
    col = col * (1 + fine[..., None] * 0.25 + n1[..., None] * 0.22)
    return pack(h, col, 0.92, 0.7, 0.8, (3, 8))


def b_roof():
    """Ziegeldach: Imbrices (Hohlziegel) ueber Tegulae (Leistenziegel)."""
    cols, rows = 8, 6
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32) / S
    fine = noise(80, 4, 141, 0.6)
    n1 = noise(4, 5, 142)
    X = xx * cols
    c = np.floor(X)
    fx = X - c
    ci = c.astype(int)
    # Reihenversatz je Spalte
    off = np.array([_h(k, 3, 143) for k in range(cols)], np.float32) * 0.10
    Y = yy * rows + off[ci]
    r = np.floor(Y)
    fy = Y - r
    ri = r.astype(int) % rows
    rv = np.array([[_h(a, b, 144) for a in range(cols)] for b in range(rows)], np.float32)
    rv2 = np.array([[_h(a, b, 145) for a in range(cols)] for b in range(rows)], np.float32)
    # Hohlziegel in der Mitte jeder Spalte
    d = np.abs(fx - 0.5) / 0.27
    imb = np.sqrt(np.clip(1 - d * d, 0, 1))
    isimb = ss(0.0, 0.12, imb)
    # jeder Ziegel steigt zur Unterkante hin an
    step = fy ** 1.2
    h_t = 0.10 + step * 0.13
    h_i = 0.22 + imb * 0.72 + step * 0.13
    h = np.where(imb > 0.02, h_i, h_t)
    lip = ss(0.90, 0.985, fy)
    h = h - lip * 0.16
    tone = rv[ri, ci] * 0.7 + rv2[ri, ci] * 0.3 * isimb
    col = mix(rgb("#a3512c"), rgb("#d98a55"), np.clip(tone + n1 * 0.35, 0, 1))
    col = mix(col, rgb("#7a3b24"), (rv2[ri, ci] > 0.86).astype(np.float32) * 0.55)
    col = mix(col, rgb("#5d2c1b"), lip * 0.7)
    col = col * (0.62 + 0.42 * np.where(imb > 0.02, 0.45 + 0.55 * imb, 0.60 + 0.2 * step))[..., None]
    li = np.clip(noise(10, 4, 146) * 2.4 - 0.75, 0, 1)
    col = mix(col, rgb("#a99a6b"), li * 0.42)
    col = col * (1 + fine[..., None] * 0.22)
    return pack(h * 0.75 + fine * 0.03, col, 0.86, 0.75, 0.75, (4, 12))


def b_marble():
    n1 = noise(3, 5, 151, 0.55)
    n2 = noise(5, 5, 152, 0.55)
    yy, xx = np.mgrid[0:S, 0:S] / S
    v1 = 1 - np.abs(np.sin((xx * 3 + yy * 2 + n1 * 1.9) * math.pi))
    v2 = 1 - np.abs(np.sin((xx * 5 - yy * 3 + n2 * 2.6) * math.pi))
    vein = np.clip(v1 ** 14 * 0.7 + v2 ** 22 * 0.55, 0, 1)
    col = mix(rgb("#f4f0e7"), rgb("#ddd6ca"), np.clip(n1 * 0.9 + 0.3, 0, 1))
    col = mix(col, rgb("#9d9a98"), vein * 0.55)
    h = -vein * 0.03 + noise(40, 3, 153) * 0.02
    return pack(h, col, 0.34 + vein * 0.12 + np.clip(n2, 0, 1) * 0.12, 0.4, 0.3)


def b_flute():
    """Kannelierte Marmorsaeule (Kanneluren als Normalmap)."""
    col, _ = b_marble()
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32) / S
    k = 12
    f = np.modf(xx * k)[0]
    d = np.abs(f - 0.5) * 2
    h = -np.sqrt(np.clip(1 - (d / 0.86) ** 2, 0, 1)) * 0.62
    a, n = pack(h, col[..., :3], col[..., 3], 0.62, 0.6, (5, 14))
    return a, n


def b_planks():
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32) / S
    k = 7
    X = xx * k
    c = np.floor(X).astype(int) % k
    fx = X - np.floor(X)
    r1 = np.array([_h(a, 1, 161) for a in range(k)], np.float32)[c]
    gr = noise(44, 4, 162, 0.6, pz=3)
    gr2 = noise(110, 3, 163, 0.6, pz=5)
    kn, _, kid, _ = worley(6, 164, 1.0)
    knot = np.exp(-(kn / 0.11) ** 2) * (kid > 0.62)
    rings = np.sin((gr * 5 + knot * 5 + xx * 30 + r1 * 9) * 4) * 0.5 + 0.5
    e = np.minimum(fx, 1 - fx)
    gap = 1 - ss(0.012, 0.040, e)
    # Stoesse
    fy = np.modf(yy * 1.0 + r1)[0]
    gap = np.maximum(gap, 1 - ss(0.0, 0.006, np.minimum(fy, 1 - fy)))
    h = -gap * 0.5 + gr * 0.07 + gr2 * 0.05
    col = mix(rgb("#7b5532"), rgb("#b88b58"), np.clip(r1 * 0.55 + rings * 0.35 + gr * 0.4, 0, 1))
    col = mix(col, rgb("#46301d"), np.clip(knot, 0, 1) * 0.7)
    col = mix(col, rgb("#2d1f13"), gap * 0.9)
    col = col * (1 + gr2[..., None] * 0.35)
    return pack(h, col, 0.82, 0.75, 0.8)


def b_timber():
    """Balken / Rinde."""
    gr = noise(18, 5, 171, 0.6, pz=2)
    gr2 = noise(70, 4, 172, 0.6, pz=4)
    r = noise(14, 4, 173, 0.6, pz=3, ridged=True)
    h = gr * 0.35 + r * 0.28 + gr2 * 0.10
    col = mix(rgb("#4b3420"), rgb("#8f6a43"), np.clip(0.45 + gr * 0.8 + gr2 * 0.3, 0, 1))
    col = mix(col, rgb("#2b1d12"), np.clip(-r * 1.6, 0, 1) * 0.6)
    return pack(h, col, 0.9, 0.95, 0.9)


def b_thatch():
    hgt, tn, sh = strokes(30000, 181, 60, 150, 1.6, 0.22, (0, 1), 0.10, lo=0.35, hi=1.0)
    yy, xx = np.mgrid[0:S, 0:S] / S
    n1 = noise(5, 4, 182)
    lay = np.modf(yy * 4 + n1 * 0.12)[0]
    col = mix(rgb("#8c6d38"), rgb("#dcbf7c"), np.clip(tn * 0.8 + n1 * 0.4 + 0.1, 0, 1)) * (0.42 + 0.66 * sh[..., None])
    col = col * (0.70 + 0.38 * lay[..., None])
    return pack(hgt * 0.45 + lay * 0.45, col, 0.95, 0.85, 1.0, (3, 9))


def b_paving():
    """Polygonales Basaltpflaster (Via Appia)."""
    f1, f2, cid, e = worley(8, 191, 0.85)
    e = warp(e, noise(16, 3, 192) * 9, noise(16, 3, 193) * 9)
    n1 = noise(6, 4, 194)
    fine = noise(80, 4, 195, 0.6)
    st = ss(0.02, 0.17, e)
    h = np.sqrt(st) * 0.62 + (cid - 0.5) * 0.12 + n1 * 0.08 + fine * 0.05
    col = mix(rgb("#77716a"), rgb("#b3aa9b"), np.clip(cid * 0.85 + n1 * 0.35, 0, 1))
    col = mix(rgb("#6a5b43"), col, ss(0.05, 0.6, st))
    col = col * (1 + fine[..., None] * 0.22)
    return pack(h, col, 0.80 - st * 0.12, 0.9, 0.9)


def b_slabs():
    """Helle Platten fuer Foren und Hoefe."""
    e, cid, u, v = bricks(5, 5, 0.5, 201, 0.0)
    n1 = noise(5, 5, 202)
    fine = noise(80, 4, 203, 0.6)
    ed = ss(1.0, 6.0, e + n1 * 2)
    h = ed * 0.30 + (cid - 0.5) * 0.07 + n1 * 0.06 + fine * 0.03
    col = mix(rgb("#c9bb9f"), rgb("#e8dcc2"), np.clip(cid * 0.8 + n1 * 0.5, 0, 1))
    col = mix(rgb("#86765a"), col, ed)
    col = col * (1 + fine[..., None] * 0.13)
    return pack(h, col, 0.66 + n1 * 0.12, 0.65, 0.8)


def b_cloth():
    yy, xx = np.mgrid[0:S, 0:S] / S
    w = np.sin(xx * 128 * 2 * math.pi) * np.sin(yy * 128 * 2 * math.pi)
    n1 = noise(5, 4, 211)
    fold = np.sin((xx * 6 + n1 * 0.9) * 2 * math.pi) * 0.5
    v = np.clip(0.90 + w * 0.05 + n1 * 0.10, 0, 1)
    col = np.stack([v, v * 0.985, v * 0.95], -1)
    return pack(w * 0.04 + fold * 0.10 + n1 * 0.1, col, 0.95, 0.5, 0.4)


def b_metal():
    n1 = noise(6, 5, 221)
    fine = noise(70, 4, 222, 0.6)
    ham, _, cid, e = worley(16, 223, 0.8)
    h = -np.clip(1 - ham * 1.6, 0, 1) * 0.12 + n1 * 0.05
    v = np.clip(0.80 + n1 * 0.22 + fine * 0.10, 0, 1)
    col = np.stack([v, v, v], -1)
    return pack(h, col, 0.36 + n1 * 0.18, 0.7, 0.5)


def b_hedge():
    h1, tn, sh = strokes(26000, 231, 7, 13, 4.4, 2.2, lo=0.35, hi=1.0)
    n1 = noise(6, 4, 232)
    col = mix(rgb("#3b5222"), rgb("#7f9640"), np.clip(tn * 0.8 + n1 * 0.4, 0, 1)) * (0.38 + 0.75 * sh[..., None])
    return pack(h1 * 0.9 + n1 * 0.2, col, 0.85, 1.1, 1.0, (4, 12))


def b_mosaic():
    """Mosaikboden mit Maeander und Tesserae."""
    k = 64
    c = np.zeros((k, k), int)
    # Maeanderband
    pat = ["11111111", "10000001", "10111101", "10100101", "10101101", "10100001", "10111111", "10000000"]
    P = np.array([[int(x) for x in r] for r in pat])
    for a in range(k):
        for b in range(k):
            if a < 8:
                c[a, b] = 1 + P[a, b % 8]
            elif a >= 56:
                c[a, b] = 1 + P[63 - a, b % 8]
            elif b < 8:
                c[a, b] = 1 + P[b, a % 8]
            elif b >= 56:
                c[a, b] = 1 + P[63 - b, a % 8]
    yy, xx = np.mgrid[0:k, 0:k] - 31.5
    r = np.hypot(xx, yy)
    an = np.arctan2(yy, xx)
    star = r < 21 * (0.72 + 0.28 * np.cos(an * 8))
    c[(c == 0) & (r < 23)] = 3
    c[(r < 23) & star] = 4
    c[(r < 9) & (np.cos(an * 8) > 0)] = 5
    c[r < 3.4] = 2
    pal = np.stack([rgb("#eadfc6"), rgb("#efe6d2"), rgb("#3b3a44"), rgb("#c98f4a"), rgb("#8c3a2c"), rgb("#efe6d2")])
    e, cid, u, v = bricks(k, k, 0.0, 241, 0.0)
    ii = np.clip((np.arange(S) * k // S), 0, k - 1)
    col = pal[c[ii][:, ii]]
    f = ss(0.6, 2.6, e)
    col = col * (0.86 + 0.26 * cid[..., None])
    col = mix(rgb("#a59a84"), col, f)
    return pack(f * 0.25 + (cid - 0.5) * 0.06, col, 0.45, 0.5, 0.6, (3, 8))


def b_door():
    """Beschlagene Holztuer mit Kassetten."""
    a, n = b_planks()
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32) / S
    fx = np.modf(xx * 2)[0]
    fy = np.modf(yy * 4)[0]
    e = np.minimum(np.minimum(fx, 1 - fx) * 0.5, np.minimum(fy, 1 - fy) * 0.25)
    fr = 1 - ss(0.030, 0.045, e)
    sx, sy = np.modf(xx * 4)[0] - 0.5, np.modf(yy * 8)[0] - 0.5
    st = np.clip(1 - np.hypot(sx, sy) / 0.13, 0, 1) * (fr < 0.5)
    h = fr * 0.4 + np.sqrt(st) * 0.35 + blur(a[..., 0], 1) * 0.12
    col = a[..., :3] * np.array([0.62, 0.55, 0.50], np.float32) * (0.75 + 0.5 * fr[..., None])
    col = mix(col, rgb("#b08a45"), ss(0.05, 0.3, st))
    return pack(h, col, 0.72 - st * 0.3, 0.7, 0.8)


def b_terracotta():
    n1 = noise(5, 5, 251)
    fine = noise(80, 4, 252, 0.6)
    yy, xx = np.mgrid[0:S, 0:S] / S
    ring = np.sin(yy * 60 * 2 * math.pi + n1 * 2) * 0.5
    col = mix(rgb("#b06a42"), rgb("#dc9a6a"), np.clip(0.5 + n1 * 0.8 + ring * 0.08, 0, 1)) * (1 + fine[..., None] * 0.12)
    return pack(ring * 0.04 + n1 * 0.08 + fine * 0.03, col, 0.78, 0.6, 0.5)


def b_crop():
    """Dicht stehendes Getreide/Bluetenfeld von oben (neutral, wird eingefaerbt)."""
    hgt, tn, sh = strokes(46000, 261, 16, 34, 2.0, 1.2, (0.3, -1), 0.7, lo=0.4, hi=1.0)
    n1 = noise(6, 4, 262)
    v = np.clip(0.52 + 0.50 * sh + (tn - 0.5) * 0.22 + n1 * 0.12, 0, 1.0)
    col = np.stack([v, v * 0.985, v * 0.90], -1)
    return pack(hgt, col, 0.95, 1.0, 1.0, (3, 9))


BUILDING = [
    ("plaster", b_plaster), ("ashlar", b_ashlar), ("rubble", b_rubble), ("brick", b_brick),
    ("roof", b_roof), ("marble", b_marble), ("flute", b_flute), ("planks", b_planks),
    ("timber", b_timber), ("thatch", b_thatch), ("paving", b_paving), ("slabs", b_slabs),
    ("cloth", b_cloth), ("metal", b_metal), ("hedge", b_hedge), ("mosaic", b_mosaic),
    ("door", b_door), ("terracotta", b_terracotta), ("crop", b_crop), ("dirt", t_dirt),
]


def _run_layer(args):
    group, k = args
    fn = TERRAIN[k] if group == "terrain" else BUILDING[k][1]
    a, n = fn()
    return k, (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), (np.clip(n, 0, 1) * 255 + 0.5).astype(np.uint8)


def sheet(group, cols):
    layers = TERRAIN if group == "terrain" else BUILDING
    cnt = len(layers)
    rows = (cnt + cols - 1) // cols
    A = np.zeros((rows * S, cols * S, 4), np.uint8)
    A[..., 3] = 255
    B = np.zeros((rows * S, cols * S, 3), np.uint8)
    B[..., 0:2] = 128
    B[..., 2] = 255
    with ProcessPoolExecutor(4) as ex:
        for k, a, n in ex.map(_run_layer, [(group, k) for k in range(cnt)]):
            r, c = divmod(k, cols)
            A[r * S:(r + 1) * S, c * S:(c + 1) * S] = a
            B[r * S:(r + 1) * S, c * S:(c + 1) * S] = n
    os.makedirs(OUT, exist_ok=True)
    ia, ib = Image.fromarray(A, "RGBA"), Image.fromarray(B)
    ia.save(os.path.join(OUT, f"{group}_albedo_hi.webp"), quality=90, method=4, exact=True)
    ib.save(os.path.join(OUT, f"{group}_normal_hi.webp"), quality=92, method=4)
    # Halbe Groesse kachelweise verkleinern (keine Uebergaenge zwischen Schichten)
    h = S // 2
    a2 = Image.new("RGBA", (cols * h, rows * h))
    b2 = Image.new("RGB", (cols * h, rows * h), (128, 128, 255))
    for k in range(cnt):
        r, c = divmod(k, cols)
        box = (c * S, r * S, (c + 1) * S, (r + 1) * S)
        a2.paste(ia.crop(box).resize((h, h), Image.BOX), (c * h, r * h))
        b2.paste(ib.crop(box).resize((h, h), Image.BOX), (c * h, r * h))
    a2.save(os.path.join(OUT, f"{group}_albedo_lo.webp"), quality=88, method=4, exact=True)
    b2.save(os.path.join(OUT, f"{group}_normal_lo.webp"), quality=90, method=4)
    print(group, cnt, "Schichten", cols, "x", rows)


# ------------------------------------------------------------------ Laubwerk
def leaf_sprites():
    """2048er-Atlas (4x4) mit Blatt- und Pflanzenmotiven; RGBA, Farbe bis in den Rand gezogen."""
    C = 512
    SSA = 3
    atlas = Image.new("RGBA", (C * 4, C * 4), (0, 0, 0, 0))
    rng = np.random.default_rng(5)

    def canvas():
        im = Image.new("RGBA", (C * SSA, C * SSA), (0, 0, 0, 0))
        return im, ImageDraw.Draw(im)

    def colr(a, b, t, j=0.0):
        c = np.asarray(a) * (1 - t) + np.asarray(b) * t
        c = np.clip(c * (1 + rng.uniform(-j, j)), 0, 1)
        return tuple(int(x * 255) for x in c) + (255,)

    def leaf(d, x, y, a, L, W, col, vein=True):
        ca, sa = math.cos(a), math.sin(a)
        pts = []
        for t in np.linspace(0, 1, 9):
            w = W * math.sin(math.pi * min(1, t * 1.02)) ** 0.85
            pts.append((x + ca * L * t - sa * w, y + sa * L * t + ca * w))
        for t in np.linspace(1, 0, 9):
            w = W * math.sin(math.pi * min(1, t * 1.02)) ** 0.85
            pts.append((x + ca * L * t + sa * w, y + sa * L * t - ca * w))
        d.polygon(pts, fill=col)
        if vein:
            hi = tuple(min(255, int(c * 1.22)) for c in col[:3]) + (255,)
            d.line([(x, y), (x + ca * L * 0.92, y + sa * L * 0.92)], fill=hi, width=max(1, int(W * 0.18)))

    def cluster(kind, seedk):
        nonlocal rng
        rng = np.random.default_rng(seedk)
        im, d = canvas()
        s = SSA
        c = C * s / 2
        R = C * s * 0.47
        if kind == "pine":            # Schirmpinie: Nadelbueschel
            for ring in range(3):
                for _ in range(46):
                    a = rng.uniform(0, 6.283)
                    r = R * (0.80 - ring * 0.22) * math.sqrt(rng.uniform(0, 1))
                    x, y = c + math.cos(a) * r, c + math.sin(a) * r * 0.92
                    base = colr(rgb("#2f4a22"), rgb("#6f8a3c"), np.clip(0.25 + ring * 0.25 + rng.uniform(-.2, .2), 0, 1), .1)
                    for k in range(30):
                        aa = rng.uniform(0, 6.283)
                        L = rng.uniform(34, 62) * s * 0.7
                        f = rng.uniform(0.75, 1.25)
                        cc = tuple(int(np.clip(v * f, 0, 255)) for v in base[:3]) + (255,)
                        d.line([(x, y), (x + math.cos(aa) * L, y + math.sin(aa) * L)], fill=cc, width=int(2.3 * s))
        elif kind == "cypress":       # dichte, nach oben strebende Schuppen
            for _ in range(1500):
                t = rng.uniform(0, 1)
                w = R * 0.93 * (1 - 0.15 * t)
                x = c + rng.uniform(-1, 1) * w * math.sqrt(rng.uniform(0.05, 1))
                y = c + R * (1 - 2 * t) * 0.97
                a = -math.pi / 2 + (x - c) / R * 0.7 + rng.uniform(-.35, .35)
                k = rng.uniform(0, 1)
                leaf(d, x, y, a, rng.uniform(26, 58) * s, rng.uniform(4, 8) * s,
                     colr(rgb("#1f3519"), rgb("#4f6b2e"), k, .15), False)
        elif kind in ("olive", "oak", "laurel", "bush"):
            pal = {"olive": ("#5e6f49", "#a9b58a"), "oak": ("#35501f", "#7f9440"),
                   "laurel": ("#2c4a22", "#6a8a3a"), "bush": ("#4a5f28", "#93a04c")}[kind]
            sz = {"olive": (44, 78, 6.5, 10), "oak": (34, 62, 11, 19), "laurel": (44, 78, 12, 17), "bush": (22, 44, 8, 13)}[kind]
            for ly in range(4):
                cnt = {"olive": 95, "oak": 110, "laurel": 80, "bush": 170}[kind]
                for _ in range(cnt):
                    a = rng.uniform(0, 6.283)
                    r = R * (0.94 - ly * 0.17) * math.sqrt(rng.uniform(0, 1))
                    x, y = c + math.cos(a) * r, c + math.sin(a) * r
                    aa = a + rng.uniform(-1.3, 1.3)
                    L = rng.uniform(sz[0], sz[1]) * s
                    if math.hypot(x + math.cos(aa) * L - c, y + math.sin(aa) * L - c) > R * 1.02:
                        L *= 0.55
                    leaf(d, x, y, aa, L, rng.uniform(sz[2], sz[3]) * s,
                         colr(rgb(pal[0]), rgb(pal[1]), np.clip(0.12 + ly * 0.22 + rng.uniform(-.18, .25), 0, 1), .10))
            if kind == "olive":
                for _ in range(26):
                    a, r = rng.uniform(0, 6.283), R * 0.8 * math.sqrt(rng.uniform(0, 1))
                    x, y, q = c + math.cos(a) * r, c + math.sin(a) * r, 8 * s
                    d.ellipse([x - q, y - q * 1.3, x + q, y + q * 1.3], fill=(54, 46, 58, 255))
        elif kind == "palm":          # Palmwedel (Stiel unten Mitte)
            x0, y0 = c, C * s * 0.985
            L = C * s * 0.95
            for sgn in (-1, 1):
                for k in range(54):
                    t = 0.10 + 0.88 * k / 54
                    x, y = x0, y0 - L * t
                    ll = C * s * 0.45 * math.sin(math.pi * min(0.98, 0.18 + t * 0.80)) ** 0.7
                    a = -math.pi / 2 + sgn * (1.15 - t * 0.55 + rng.uniform(-.06, .06))
                    leaf(d, x, y, a, ll, 6.6 * s, colr(rgb("#4c6a2a"), rgb("#9aa84e"), rng.uniform(0, 1), .1))
            d.line([(x0, y0), (x0, y0 - L)], fill=(138, 128, 72, 255), width=int(7 * s))
        elif kind == "grass":
            for _ in range(150):
                x = c + rng.normal(0, 0.20) * C * s
                a = -math.pi / 2 + (x - c) / (C * s) * 1.7 + rng.uniform(-.25, .25)
                L = rng.uniform(0.35, 0.92) * C * s * (1 - abs(x - c) / (C * s) * 0.8)
                k = rng.uniform(0, 1)
                col = colr(rgb("#6b7a35"), rgb("#c2b768"), k, .1)
                bend = rng.uniform(-.5, .5)
                px, py, aa = x, C * s * 0.995, a
                for q in range(10):
                    nx, ny = px + math.cos(aa) * L / 10, py + math.sin(aa) * L / 10
                    d.line([(px, py), (nx, ny)], fill=col, width=max(2, int((6.5 - q * 0.6) * s * 0.8)))
                    px, py, aa = nx, ny, aa + bend / 10
        elif kind == "wheat":
            for _ in range(70):
                x = c + rng.uniform(-0.44, 0.44) * C * s
                L = rng.uniform(0.66, 0.90) * C * s
                a = -math.pi / 2 + rng.uniform(-.10, .10)
                x1, y1 = x + math.cos(a) * L, C * s + math.sin(a) * L
                col = colr(rgb("#b08f45"), rgb("#e2c878"), rng.uniform(0, 1), .06)
                d.line([(x, C * s), (x1, y1)], fill=col, width=int(3.2 * s))
                for q in range(11):
                    t = q / 11
                    bx, by = x1 - math.cos(a) * 95 * s * 0.8 * t, y1 - math.sin(a) * 95 * s * 0.8 * t
                    for sg in (-1, 1):
                        leaf(d, bx, by, a + sg * 0.5, 17 * s, 4.6 * s, colr(rgb("#c39b45"), rgb("#f0d98c"), rng.uniform(0, 1), .06), False)
                        d.line([(bx, by), (bx + math.cos(a + sg * .22) * 40 * s, by + math.sin(a + sg * .22) * 40 * s)],
                               fill=(226, 200, 124, 255), width=int(1.4 * s))
        elif kind == "vine":
            for ly in range(3):
                for _ in range(46):
                    x = c + rng.uniform(-0.45, 0.45) * C * s
                    y = c + rng.uniform(-0.42, 0.36) * C * s
                    q = rng.uniform(26, 44) * s
                    col = colr(rgb("#3f5c22"), rgb("#8da33f"), np.clip(ly * .3 + rng.uniform(0, .4), 0, 1), .08)
                    a0 = rng.uniform(0, 6.283)
                    pts = []
                    for t in range(20):
                        aa = a0 + t / 20 * 6.283
                        rr = q * (0.72 + 0.28 * abs(math.cos(2.5 * (aa - a0))))
                        pts.append((x + math.cos(aa) * rr, y + math.sin(aa) * rr))
                    d.polygon(pts, fill=col)
            for _ in range(11):
                x = c + rng.uniform(-0.38, 0.38) * C * s
                y = c + rng.uniform(-0.1, 0.30) * C * s
                for q in range(26):
                    t = rng.uniform(0, 1)
                    xx = x + rng.uniform(-1, 1) * 20 * s * (1 - t)
                    yy = y + t * 62 * s
                    r = 7.5 * s
                    d.ellipse([xx - r, yy - r, xx + r, yy + r], fill=colr(rgb("#3a2348"), rgb("#7c4f86"), rng.uniform(0, 1)))
        elif kind == "flowers":
            for _ in range(200):
                x = c + rng.uniform(-0.44, 0.44) * C * s
                y0 = C * s
                y1 = y0 - rng.uniform(0.2, 0.75) * C * s
                d.line([(x, y0), (x + rng.uniform(-14, 14) * s, y1)], fill=colr(rgb("#4c6428"), rgb("#8a9a48"), rng.uniform(0, 1)), width=int(3 * s))
                if rng.uniform() < 0.5:
                    pc = [rgb("#d8443a"), rgb("#e8c23a"), rgb("#f1ece0"), rgb("#9a5fb0")][rng.integers(0, 4)]
                    r = rng.uniform(9, 16) * s
                    for q in range(5):
                        aa = q / 5 * 6.283
                        d.ellipse([x + math.cos(aa) * r - r * .7, y1 + math.sin(aa) * r - r * .7, x + math.cos(aa) * r + r * .7, y1 + math.sin(aa) * r + r * .7],
                                  fill=colr(pc, pc, 0, .08))
                    d.ellipse([x - r * .5, y1 - r * .5, x + r * .5, y1 + r * .5], fill=(240, 205, 90, 255))
        elif kind == "reed":
            for _ in range(90):
                x = c + rng.uniform(-0.42, 0.42) * C * s
                L = rng.uniform(0.6, 0.96) * C * s
                a = -math.pi / 2 + rng.uniform(-.16, .16)
                col = colr(rgb("#5f7434"), rgb("#a8a45a"), rng.uniform(0, 1), .1)
                x1, y1 = x + math.cos(a) * L, C * s + math.sin(a) * L
                d.line([(x, C * s), (x1, y1)], fill=col, width=int(4.6 * s))
                if rng.uniform() < 0.3:
                    d.line([(x1, y1), (x1 - math.cos(a) * 58 * s, y1 - math.sin(a) * 58 * s)], fill=(112, 74, 42, 255), width=int(13 * s))
        elif kind == "leafveg":       # Kohl / Salat von oben
            for ly in range(4):
                for k in range(9):
                    a = k / 9 * 6.283 + ly * 0.35 + rng.uniform(-.1, .1)
                    L = R * (1.0 - ly * 0.22)
                    leaf(d, c, c, a, L, L * 0.30, colr(rgb("#4f7a2e"), rgb("#b4c878"), np.clip(ly * .27 + rng.uniform(0, .15), 0, 1), .05))
        elif kind == "herbs":
            for _ in range(130):
                x = c + rng.uniform(-0.42, 0.42) * C * s
                L = rng.uniform(0.35, 0.86) * C * s
                a = -math.pi / 2 + rng.uniform(-.2, .2)
                col = colr(rgb("#66805a"), rgb("#a7b48a"), rng.uniform(0, 1), .1)
                x1, y1 = x + math.cos(a) * L, C * s + math.sin(a) * L
                d.line([(x, C * s), (x1, y1)], fill=col, width=int(3 * s))
                for q in range(9):
                    r = 6.5 * s
                    bx, by = x1 - math.cos(a) * q * 11 * s, y1 - math.sin(a) * q * 11 * s
                    d.ellipse([bx - r, by - r, bx + r, by + r], fill=colr(rgb("#6a4c9a"), rgb("#b79ae0"), rng.uniform(0, 1), .1))
        elif kind == "fig":
            for ly in range(4):
                for _ in range(52):
                    a = rng.uniform(0, 6.283)
                    r = R * (0.86 - ly * 0.17) * math.sqrt(rng.uniform(0, 1))
                    x, y = c + math.cos(a) * r, c + math.sin(a) * r
                    q = rng.uniform(34, 56) * s
                    col = colr(rgb("#3c5a24"), rgb("#8aa046"), np.clip(ly * .25 + rng.uniform(-.1, .25), 0, 1), .08)
                    a0 = a
                    pts = []
                    for t in range(30):
                        aa = a0 + t / 30 * 6.283
                        rr = q * (0.55 + 0.45 * abs(math.cos(1.5 * (aa - a0))) ** 0.7)
                        pts.append((x + math.cos(aa) * rr, y + math.sin(aa) * rr))
                    d.polygon(pts, fill=col)
        im = im.resize((C, C), Image.LANCZOS)
        return im

    kinds = ["pine", "cypress", "olive", "oak", "palm", "laurel", "bush", "grass",
             "wheat", "vine", "flowers", "reed", "leafveg", "herbs", "fig", "wheat"]
    for k, kd in enumerate(kinds):
        im = cluster(kd, 100 + k)
        a = np.asarray(im).astype(np.float32) / 255
        # Farbe in transparente Bereiche ausbluten lassen (keine dunklen Raender)
        al = a[..., 3]
        c3 = a[..., :3] * al[..., None]
        acc, wa = c3.copy(), al.copy()
        for sg in (2, 5, 12, 30, 80):
            g = np.stack([ndi.gaussian_filter(c3[..., q], sg) for q in range(3)], -1)
            w = ndi.gaussian_filter(al, sg)
            t = np.clip(1 - wa, 0, 1)
            acc += g / np.maximum(w, 1e-4)[..., None] * t[..., None] * np.clip(w * 60, 0, 1)[..., None]
            wa += t * np.clip(w * 60, 0, 1)
        col = acc / np.maximum(wa, 1e-3)[..., None]
        o = np.concatenate([np.clip(col, 0, 1), al[..., None]], -1)
        r, cc = divmod(k, 4)
        atlas.paste(Image.fromarray((o * 255 + .5).astype(np.uint8), "RGBA"), (cc * C, r * C))
    atlas.save(os.path.join(OUT, "foliage_hi.webp"), quality=90, method=4, exact=True)
    atlas.resize((1024, 1024), Image.LANCZOS).save(os.path.join(OUT, "foliage_lo.webp"), quality=90, method=4, exact=True)
    print("foliage")


# ------------------------------------------------------------------ Diverses
def misc():
    n = 512
    # Wassernormalen: Summe gerichteter, kachelbarer Wellen + Rauschen
    yy, xx = np.mgrid[0:n, 0:n] / n * 2 * math.pi
    rng = np.random.default_rng(9)
    h = np.zeros((n, n))
    for _ in range(90):
        k = rng.integers(2, 34)
        a = rng.normal(0.6, 0.75)
        kx, kz = int(round(k * math.cos(a))), int(round(k * math.sin(a)))
        if kx == 0 and kz == 0:
            continue
        kk = math.hypot(kx, kz)
        h += np.sin(kx * xx + kz * yy + rng.uniform(0, 6.283)) / kk ** 1.18
    h /= np.abs(h).max()
    h = np.sign(h) * np.abs(h) ** 0.9
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 9
    gz = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 9
    ln = np.sqrt(gx * gx + gz * gz + 1)
    f1, f2, cid, e = worley(9, 77, 1.0, n)
    e = warp(e, noise(6, 3, 78, n=n) * 26, noise(6, 3, 79, n=n) * 26)
    foam = np.clip(1 - e * 5.2, 0, 1) ** 1.6 * (0.55 + 0.9 * np.clip(noise(5, 4, 80, n=n) + 0.35, 0, 1))
    im = np.stack([-gx / ln * .5 + .5, -gz / ln * .5 + .5, h * .5 + .5, np.clip(foam, 0, 1)], -1)
    Image.fromarray((np.clip(im, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(os.path.join(OUT, "water.png"))
    # Rauschtextur fuer Himmel/Gelaende: R Wolkenform, G fein, B zellig, A grob
    a = noise(4, 7, 301, 0.55, n=n)
    b = noise(16, 5, 302, 0.55, n=n)
    f1, f2, cid, e = worley(8, 303, 1.0, n)
    f1b, _, _, _ = worley(16, 304, 1.0, n)
    c = 1 - np.clip(f1 * 0.75 + f1b * 0.35, 0, 1)
    d = noise(2, 4, 305, 0.5, n=n)

    def norm(q):
        lo, hi = np.percentile(q, 0.5), np.percentile(q, 99.5)
        return np.clip((q - lo) / (hi - lo), 0, 1)
    im = np.stack([norm(a), norm(b), norm(c), norm(d)], -1)
    Image.fromarray((im * 255 + .5).astype(np.uint8), "RGBA").save(os.path.join(OUT, "noise.png"))
    # weicher Partikel, Rauch, Flamme
    m = 128
    yy, xx = np.mgrid[0:m, 0:m] / (m - 1) * 2 - 1
    r = np.hypot(xx, yy)
    soft = np.clip(1 - r, 0, 1) ** 1.5
    nn = noise(4, 4, 311, n=m)
    smoke = np.clip(1 - r * (1 + nn * 0.9), 0, 1) ** 1.2
    fl = np.clip(1 - np.hypot(xx * (1.7 + (yy < 0) * (-yy) * 2.2), (yy - 0.25) * 1.05) * (1 + nn * .35), 0, 1) ** 0.9
    o = np.zeros((m, m * 4, 4), np.float32)
    o[..., :3] = 1
    o[:, 0:m, 3] = soft
    o[:, m:2 * m, 3] = smoke
    o[:, m:2 * m, :3] = (0.78 + 0.22 * np.clip(nn - yy * .3 + .3, 0, 1))[..., None]
    o[:, 2 * m:3 * m, 3] = fl
    o[:, 2 * m:3 * m, 0] = 1
    o[:, 2 * m:3 * m, 1] = np.clip(0.35 + fl * 0.9, 0, 1)
    o[:, 2 * m:3 * m, 2] = np.clip(fl * 1.3 - 0.55, 0, 1)
    ring = np.exp(-((r - 0.80) / 0.055) ** 2)
    o[:, 3 * m:, 3] = np.clip(ring + soft * 0.0, 0, 1)
    Image.fromarray((np.clip(o, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(os.path.join(OUT, "particles.png"))
    print("misc")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    what = sys.argv[1:] or ["terrain", "building", "foliage", "misc"]
    if "terrain" in what:
        sheet("terrain", 4)
    if "building" in what:
        sheet("building", 5)
    if "foliage" in what:
        leaf_sprites()
    if "misc" in what:
        misc()
