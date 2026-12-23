#!/usr/bin/env python3
"""PAX ROMANA - Weltgenerator.

Erzeugt die fest eingebauten Weltkarten (Hoehen, Zelltypen, Bewuchs, Fluesse,
Rohstoffvorkommen, Startpunkte). Das Relief entsteht durch eine Erosions-
simulation nach dem Stream-Power-Gesetz (implizites Verfahren nach
Braun & Willett), nicht durch reines Rauschen - daher echte Taeler und Grate.

Aufruf:  python mapgen.py [kartenname ...]
"""
import heapq
import json
import math
import os
import struct
import sys
import time
import zlib

import numpy as np
from numba import njit, prange
from PIL import Image
from scipy import ndimage as ndi

N = 1024            # Zellen je Kante
CELL = 4.0          # Meter je Zelle
SIZE = N * CELL
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "maps")

# Zelltypen (muessen zu src/sim/map_data.gd passen)
T_SEA, T_SHALLOW, T_LAND, T_BEACH, T_RIVER, T_ROCK = 0, 1, 2, 3, 4, 5


# ------------------------------------------------------------------ Rauschen
@njit(cache=True)
def _hash(ix, iz, seed):
    h = (ix * 374761393 + iz * 668265263 + seed * 1442695040888963407) & 0xFFFFFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFFFFFF
    return (h ^ (h >> 16)) & 0xFFFFFF


@njit(cache=True)
def _grad(ix, iz, seed, fx, fz):
    a = _hash(ix, iz, seed) / 16777216.0 * 6.283185307
    return math.cos(a) * fx + math.sin(a) * fz


@njit(cache=True)
def _perlin(x, z, seed):
    x0 = math.floor(x)
    z0 = math.floor(z)
    fx = x - x0
    fz = z - z0
    u = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
    v = fz * fz * fz * (fz * (fz * 6 - 15) + 10)
    ix = int(x0)
    iz = int(z0)
    a = _grad(ix, iz, seed, fx, fz)
    b = _grad(ix + 1, iz, seed, fx - 1, fz)
    c = _grad(ix, iz + 1, seed, fx, fz - 1)
    d = _grad(ix + 1, iz + 1, seed, fx - 1, fz - 1)
    return (a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v) * 1.5


@njit(parallel=True, cache=True)
def fbm(n, step, wavelength, octaves, seed, gain=0.5, ridged=False):
    """Fraktales Rauschen; step = Meter je Pixel, wavelength in Metern."""
    out = np.zeros((n, n), np.float32)
    for j in prange(n):
        for i in range(n):
            f = 1.0 / wavelength
            a = 1.0
            s = 0.0
            t = 0.0
            for o in range(octaves):
                v = _perlin(i * step * f + 37.2 * o, j * step * f - 11.7 * o, seed + o * 101)
                if ridged:
                    v = 1.0 - 2.0 * abs(v)
                s += v * a
                t += a
                a *= gain
                f *= 2.03
            out[j, i] = s / t
    return out


# ------------------------------------------------------------------- Erosion
NB = np.array([[-1, -1], [-1, 0], [-1, 1], [0, -1], [0, 1], [1, -1], [1, 0], [1, 1]], np.int64)


@njit(cache=True)
def priority_flood(h, sea, eps):
    """Senken auffuellen, damit jeder Punkt zum Meer entwaessert."""
    n = h.shape[0]
    f = h.copy()
    done = np.zeros(h.shape, np.bool_)
    heap = [(np.float64(0.0), 0, 0)]
    heap.pop()
    for j in range(n):
        for i in range(n):
            if sea[j, i]:
                done[j, i] = True
                touch = False
                for k in range(8):
                    a = j + NB[k, 0]
                    b = i + NB[k, 1]
                    if 0 <= a < n and 0 <= b < n and not sea[a, b]:
                        touch = True
                if touch:
                    heapq.heappush(heap, (np.float64(f[j, i]), j, i))
    while len(heap) > 0:
        z, j, i = heapq.heappop(heap)
        for k in range(8):
            a = j + NB[k, 0]
            b = i + NB[k, 1]
            if 0 <= a < n and 0 <= b < n and not done[a, b]:
                done[a, b] = True
                m = z + eps
                if f[a, b] < m:
                    f[a, b] = m
                heapq.heappush(heap, (np.float64(f[a, b]), a, b))
    return f


@njit(cache=True)
def route(f, sea):
    """D8-Empfaenger, Reihenfolge (flussauf) und Einzugsflaechen."""
    n = f.shape[0]
    m = n * n
    rec = np.arange(m)
    dist = np.ones(m, np.float32)
    ndon = np.zeros(m, np.int64)
    for j in range(n):
        for i in range(n):
            if sea[j, i]:
                continue
            best = 0.0
            p = j * n + i
            for k in range(8):
                a = j + NB[k, 0]
                b = i + NB[k, 1]
                if 0 <= a < n and 0 <= b < n:
                    d = 1.41421356 if NB[k, 0] != 0 and NB[k, 1] != 0 else 1.0
                    s = (f[j, i] - f[a, b]) / d
                    if s > best:
                        best = s
                        rec[p] = a * n + b
                        dist[p] = d
            if rec[p] != p:
                ndon[rec[p]] += 1
    start = np.zeros(m + 1, np.int64)
    for p in range(m):
        start[p + 1] = start[p] + ndon[p]
    fillp = start[:-1].copy()
    don = np.zeros(m, np.int64)
    for p in range(m):
        r = rec[p]
        if r != p:
            don[fillp[r]] = p
            fillp[r] += 1
    order = np.zeros(m, np.int64)
    cnt = 0
    for p in range(m):
        if rec[p] == p:
            order[cnt] = p
            cnt += 1
    q = 0
    while q < cnt:
        p = order[q]
        q += 1
        for k in range(start[p], start[p + 1]):
            order[cnt] = don[k]
            cnt += 1
    area = np.ones(m, np.float64)
    for q in range(cnt - 1, -1, -1):
        p = order[q]
        if rec[p] != p:
            area[rec[p]] += area[p]
    return rec, dist, order[:cnt], area


@njit(cache=True)
def spl_step(h, U, rec, dist, order, area, dx, K, m, dt):
    n = h.shape[0]
    flat = h.reshape(n * n)
    u = U.reshape(n * n)
    for q in range(order.shape[0]):
        p = order[q]
        r = rec[p]
        if r == p:
            continue
        F = K * dt * (area[p] * dx * dx) ** m / (dist[p] * dx)
        flat[p] = (flat[p] + dt * u[p] + F * flat[r]) / (1.0 + F)


@njit(parallel=True, cache=True)
def thermal(h, dx, tan_lim, iters, rate, sea):
    """Haenge oberhalb des Schuettwinkels rutschen lassen."""
    n = h.shape[0]
    for _ in range(iters):
        src = h.copy()
        for j in prange(1, n - 1):
            for i in range(1, n - 1):
                if sea[j, i]:
                    continue
                acc = 0.0
                for k in range(8):
                    a = j + NB[k, 0]
                    b = i + NB[k, 1]
                    d = dx * (1.41421356 if NB[k, 0] != 0 and NB[k, 1] != 0 else 1.0)
                    dh = src[a, b] - src[j, i]
                    ex = abs(dh) - tan_lim * d
                    if ex > 0:
                        acc += ex if dh > 0 else -ex
                h[j, i] = src[j, i] + acc * rate / 8.0
    return h


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def resize(a, n):
    return ndi.zoom(a, n / a.shape[0], order=1 if a.dtype == bool else 3, mode="nearest", grid_mode=True)[:n, :n]


# --------------------------------------------------------------- Kartendaten
MAPS = {
    # Kampagne / Endlos: grosse Hauptinsel, Rivalen auf Nachbarinseln
    "hesperia": {
        "seed": 117,
        "title": {"de": "Provincia Hesperia", "en": "Provincia Hesperia"},
        "peak": 285.0,
        "islands": [
            {"id": "maior", "name": "Hesperia Maior", "hint": (505, 690), "c": (2050, 2120), "r": (980, 760), "rot": -14, "rough": 150,
             "mount": [(-100, -430, 420, 180, -8, 1.0), (400, -340, 300, 190, 24, 0.82), (-620, -150, 260, 170, 62, 0.66),
                       (760, 120, 190, 120, 40, 0.48), (60, 470, 170, 110, 20, 0.36)],
             "dep": {"iron": 4, "copper": 3, "stone": 4, "marble": 3, "clay": 5, "gold": 1, "tin": 1}, "rivers": 3},
            {"id": "vulcania", "name": "Vulcania", "c": (800, 760), "r": (470, 400), "rot": 20, "rough": 90,
             "mount": [(-130, -120, 200, 190, 0, 1.05)],
             "dep": {"iron": 2, "copper": 2, "stone": 2, "clay": 1}, "rivers": 1},
            {"id": "lunaria", "name": "Lunaria", "c": (3230, 720), "r": (520, 380), "rot": -20, "rough": 100,
             "mount": [(130, -170, 280, 130, 20, 0.78)],
             "dep": {"tin": 2, "stone": 2, "marble": 1, "clay": 2, "iron": 1}, "rivers": 1},
            {"id": "marmara", "name": "Marmorea", "c": (3370, 3230), "r": (510, 430), "rot": 35, "rough": 100,
             "mount": [(150, 130, 260, 160, -30, 0.84)],
             "dep": {"marble": 4, "stone": 2, "clay": 1, "gold": 1}, "rivers": 1},
            {"id": "olivaria", "name": "Olivaria", "c": (720, 3280), "r": (520, 400), "rot": -30, "rough": 100,
             "mount": [(-190, 60, 240, 130, 60, 0.62)],
             "dep": {"clay": 2, "stone": 2, "copper": 1, "iron": 1}, "rivers": 1},
            {"id": "purpuria", "name": "Purpuria", "c": (2150, 3540), "r": (320, 230), "rot": 5, "rough": 70,
             "mount": [(40, 0, 130, 80, 10, 0.4)], "dep": {"clay": 1, "stone": 1, "copper": 1}, "rivers": 0},
            {"id": "aquilonia", "name": "Aquilonia", "c": (2020, 470), "r": (360, 250), "rot": 10, "rough": 80,
             "mount": [(-60, -50, 170, 90, 0, 0.6)], "dep": {"iron": 1, "stone": 1, "tin": 1, "clay": 1}, "rivers": 0},
            {"id": "orientis", "name": "Orientis", "c": (3560, 1950), "r": (260, 310), "rot": 0, "rough": 80,
             "mount": [(40, -60, 110, 150, 0, 0.6)], "dep": {"gold": 1, "stone": 1, "clay": 1, "copper": 1}, "rivers": 0},
        ],
        "islets": 16,
    },
    # Mehrspieler: acht gleichwertige Inseln um ein umkaempftes Zentrum
    "cyclades": {
        "seed": 731,
        "title": {"de": "Zykladen", "en": "Cyclades"},
        "peak": 210.0,
        "ring": {"count": 8, "radius": 1385, "r": (400, 320), "rough": 80,
                 "dep": {"iron": 1, "copper": 1, "stone": 2, "marble": 1, "clay": 2}},
        "islands": [
            {"id": "centrum", "name": "Insula Media", "c": (2048, 2048), "r": (500, 420), "rot": 15, "rough": 100,
             "mount": [(0, 0, 260, 190, 25, 0.95)],
             "dep": {"gold": 3, "tin": 3, "marble": 3, "iron": 2, "stone": 2, "clay": 2}, "rivers": 1},
        ],
        "islets": 14,
    },
    # Sandbox / Kreativ: eine riesige zusammenhaengende Kuestenprovinz
    "magna": {
        "seed": 2024,
        "title": {"de": "Magna Graecia", "en": "Magna Graecia"},
        "peak": 320.0,
        "islands": [
            {"id": "magna", "name": "Magna Graecia", "hint": (500, 680), "c": (1950, 1720), "r": (1560, 1090), "rot": 10, "rough": 260,
             "mount": [(-200, -520, 760, 200, -6, 1.0), (640, -260, 380, 190, 30, 0.8), (-900, 60, 260, 230, 50, 0.7),
                       (240, 480, 230, 110, -20, 0.42)],
             "dep": {"iron": 6, "copper": 5, "tin": 3, "stone": 7, "marble": 6, "clay": 8, "gold": 3}, "rivers": 5},
            {"id": "aeoliae", "name": "Aeoliae", "c": (3420, 3380), "r": (430, 330), "rot": -20, "rough": 90,
             "mount": [(40, 20, 180, 110, 0, 0.7)], "dep": {"gold": 1, "marble": 1, "stone": 1, "clay": 1}, "rivers": 0},
            {"id": "carales", "name": "Carales", "c": (1050, 3430), "r": (560, 330), "rot": 8, "rough": 100,
             "mount": [(-140, 40, 240, 120, 10, 0.6)], "dep": {"iron": 1, "copper": 1, "stone": 2, "clay": 2}, "rivers": 1},
        ],
        "islets": 12,
    },
}
RING_NAMES = ["Andros", "Naxos", "Paros", "Melos", "Thera", "Delos", "Syros", "Tenos"]


def expand_ring(m):
    r = m.get("ring")
    if not r:
        return
    rng = np.random.default_rng(m["seed"])
    for k in range(r["count"]):
        a = 2 * math.pi * k / r["count"] + 0.22
        rr = r["radius"] * (1.0 if k % 2 == 0 else 1.06)
        ang = rng.uniform(0, 360)
        ma = a + rng.uniform(-0.5, 0.5)
        m["islands"].append({
            "id": RING_NAMES[k].lower(), "name": RING_NAMES[k],
            "c": (2048 + rr * math.cos(a), 2048 + rr * math.sin(a)), "r": r["r"], "rot": ang, "rough": r["rough"],
            "mount": [(110 * math.cos(ma), 110 * math.sin(ma), 190, 110, rng.uniform(0, 180), 0.72)],
            "dep": dict(r["dep"]), "rivers": 0, "start": True})


def build(name):
    t0 = time.time()
    m = MAPS[name]
    expand_ring(m)
    seed = m["seed"]
    rng = np.random.default_rng(seed)

    # --- 1. Inselform und Hebungsraten in halber Aufloesung
    n2 = N // 2
    dx2 = SIZE / n2
    yy, xx = np.mgrid[0:n2, 0:n2].astype(np.float32)
    X = (xx + 0.5) * dx2
    Z = (yy + 0.5) * dx2
    WX = X + fbm(n2, dx2, 760, 4, seed + 1) * 330.0 + fbm(n2, dx2, 210, 3, seed + 5) * 85.0
    WZ = Z + fbm(n2, dx2, 760, 4, seed + 2) * 330.0 + fbm(n2, dx2, 210, 3, seed + 6) * 85.0
    coastn = fbm(n2, dx2, 460, 7, seed + 3, 0.60)
    D = np.full((n2, n2), -9999.0, np.float32)     # Pseudodistanz zur Kueste
    owner = np.zeros((n2, n2), np.int32)
    mountain = np.zeros((n2, n2), np.float32)
    ridg = fbm(n2, dx2, 520, 5, seed + 4, 0.5, True)
    for k, isl in enumerate(m["islands"]):
        a = math.radians(isl["rot"])
        rx, rz = isl["r"]
        px = WX - isl["c"][0]
        pz = WZ - isl["c"][1]
        u = (px * math.cos(a) + pz * math.sin(a)) / rx
        v = (-px * math.sin(a) + pz * math.cos(a)) / rz
        d = (1.0 - np.sqrt(u * u + v * v)) * min(rx, rz) + coastn * isl["rough"] * 2.3
        better = d > D
        owner[better] = k + 1
        D = np.maximum(D, d)
        for (mx, mz, sx, sz, rot, s) in isl["mount"]:
            b = math.radians(rot)
            qx = WX - isl["c"][0] - mx
            qz = WZ - isl["c"][1] - mz
            uu = (qx * math.cos(b) + qz * math.sin(b)) / sx
            vv = (-qx * math.sin(b) + qz * math.cos(b)) / sz
            g = np.exp(-(uu * uu + vv * vv) * 1.1) * s
            mountain = np.maximum(mountain, g * (0.72 + 0.42 * ridg))
        for _ in range(isl.get("hills", int(rx * rz / 52000))):
            aa = rng.uniform(0, 6.283)
            rr = math.sqrt(rng.uniform(0.02, 0.8))
            hx, hz = isl["c"][0] + math.cos(aa) * rr * rx, isl["c"][1] + math.sin(aa) * rr * rz
            sx, sz, b = rng.uniform(70, 150), rng.uniform(55, 95), rng.uniform(0, 3.14)
            uu = ((WX - hx) * math.cos(b) + (WZ - hz) * math.sin(b)) / sx
            vv = (-(WX - hx) * math.sin(b) + (WZ - hz) * math.cos(b)) / sz
            g = np.exp(-(uu * uu + vv * vv) * 1.1) * rng.uniform(0.24, 0.40)
            mountain = np.maximum(mountain, g * (0.78 + 0.4 * ridg))
    # kleine Felseninseln
    made = 0
    while made < m["islets"]:
        cx, cz = rng.uniform(260, SIZE - 260, 2)
        r = rng.uniform(26, 80)
        iz, ix = int(cz / dx2), int(cx / dx2)
        if D[iz, ix] > -170 or D[iz, ix] < -900:
            continue
        d = (1.0 - np.hypot(WX - cx - (WX - X)[iz, ix], WZ - cz - (WZ - Z)[iz, ix]) / r) * r + coastn * 26
        better = d > D
        owner[better] = 200
        D = np.maximum(D, d)
        mountain = np.maximum(mountain, np.exp(-((X - cx) ** 2 + (Z - cz) ** 2) / (r * r)) * rng.uniform(0.12, 0.34))
        made += 1
    edge = np.minimum(np.minimum(X, SIZE - X), np.minimum(Z, SIZE - Z)) + coastn * 170
    D = np.minimum(D, (edge - 120.0) * 0.8)
    land = D > 0
    # winzige Splitter entfernen und Binnenloecher schliessen
    lab, nl = ndi.label(land)
    sizes = ndi.sum(land, lab, np.arange(nl + 1))
    land = (sizes > 24)[lab]
    land = ndi.binary_fill_holes(land)

    mountain = np.clip(mountain, 0, 1.2)
    hills = np.clip(fbm(n2, dx2, 360, 4, seed + 9) * 0.5 + 0.28, 0, 1)
    U = np.where(land, 0.11 + 0.34 * hills * smoothstep(60, 240, D) + 7.2 * mountain ** 1.55, 0).astype(np.float32)

    # --- 2. Erosion, erst grob, dann fein
    def erode(h, U, sea, dx, steps, dt, K, mexp, diff):
        for s in range(steps):
            f = priority_flood(h, sea, 1e-3)
            rec, dist, order, area = route(f, sea)
            h[:] = f
            spl_step(h, U, rec, dist, order, area, dx, K, mexp, dt)
            if diff > 0:
                g = ndi.gaussian_filter(h, diff)
                h[:] = np.where(sea, 0, g)
            thermal(h, dx, 0.92, 2, 0.6, sea)
        return h

    h = (np.where(land, 1.0, 0) * (0.5 + 0.5 * np.random.default_rng(seed).random((n2, n2)))).astype(np.float32)
    h = erode(h, U, ~land, dx2, 70, 1.0, 0.95, 0.44, 0.42)
    land1 = resize(np.where(land, 1.0, 0.0).astype(np.float32), N) > 0.5
    lab, nl = ndi.label(land1)
    land1 = (ndi.sum(land1, lab, np.arange(nl + 1)) > 60)[lab]
    U1 = np.clip(resize(U, N), 0, None).astype(np.float32) * land1
    h1 = np.clip(resize(h, N), 0.02, None).astype(np.float32) * land1
    h1 += land1 * (fbm(N, CELL, 90, 4, seed + 12) * 1.6 * np.clip(resize(mountain, N), 0, 1) * 6 + 0.05).astype(np.float32)
    h1 = np.where(land1, np.maximum(h1, 0.02), 0).astype(np.float32)
    h1 = erode(h1, U1, ~land1, CELL, 16, 0.8, 0.95, 0.44, 0.3)
    mt1 = np.clip(resize(mountain, N), 0, 1.2)
    print(f"[{name}] Erosion fertig {time.time() - t0:.1f}s, max={h1.max():.1f}")

    # auf Zielhoehe skalieren (nur Bergteile)
    k = m["peak"] / max(h1.max(), 1)
    lowpart = np.minimum(h1, 14.0)
    h1 = lowpart + (h1 - lowpart) * k

    # --- 3. Ebenen glaetten, damit gebaut werden kann
    plain = 1.0 - smoothstep(0.10, 0.26, ndi.gaussian_filter(mt1, 3))
    sm = ndi.gaussian_filter(np.where(land1, h1, 0), 9) / np.maximum(ndi.gaussian_filter(land1.astype(np.float32), 9), 0.05)
    roll = fbm(N, CELL, 430, 4, seed + 21, 0.42) * 11.0 + 7.0
    dist_sea = ndi.distance_transform_edt(land1).astype(np.float32) * CELL
    target = np.minimum(sm * 0.42 + roll * smoothstep(50, 330, dist_sea) + 1.6, 26)
    h1 = np.where(land1, h1 * (1 - plain) + target * plain, 0)
    h1 = np.where(land1, ndi.gaussian_filter(h1, 0.6), 0)
    # Strandprofil an flachen Kuesten
    beach_h = 0.55 + dist_sea * 0.034 + np.maximum(dist_sea - 45, 0) * 0.12
    steep = ndi.gaussian_filter(mt1, 10)
    flatc = 1.0 - smoothstep(0.10, 0.30, steep)
    h1 = np.where(land1, np.minimum(h1, beach_h) * flatc + h1 * (1 - flatc), 0)
    h1 = np.where(land1, np.maximum(h1, 0.45), 0).astype(np.float32)

    # --- 4. Fluesse
    sea1 = ~land1
    f = priority_flood(h1, sea1, 2e-3)
    rec, dist, order, area = route(f, sea1)
    own1 = ndi.zoom(owner, 2, order=0)[:N, :N]
    rivers, river_mask, hr = carve_rivers(m, h1, f, rec, area, land1, own1, rng)
    h1 = hr

    # --- 5. Meeresboden
    ds = ndi.distance_transform_edt(sea1).astype(np.float32) * CELL
    cl = ndi.gaussian_filter(np.where(land1, np.clip(ndi.gaussian_filter(h1, 5) / 45.0, 0, 1), 0).astype(np.float32), 14) * 2.4
    cl = np.clip(cl, 0, 1)
    nz = fbm(N, CELL, 170, 4, seed + 31)
    shv = np.clip(0.5 + 1.25 * fbm(N, CELL, 620, 3, seed + 32), 0.08, 1.25)
    shelf = 100 * (1 - cl) * shv + 12
    depth = 0.55 + ds * (0.034 + 0.06 * cl) + np.maximum(ds - shelf, 0) * 0.13 + nz * np.clip(ds / 60, 0, 1) * 1.9
    depth = np.clip(depth, 0.45, 46)
    h1 = np.where(sea1, -depth, h1).astype(np.float32)
    # Randzone Kueste ganz leicht glaetten (keine Treppen)
    near = (ndi.distance_transform_edt(land1) <= 2) & land1 | (ds <= 8) & sea1
    g = ndi.gaussian_filter(h1, 0.8)
    h1 = np.where(near & ~river_mask, g, h1)
    h1 = np.where(land1 & ~river_mask, np.maximum(h1, 0.35), h1)
    h1 = np.where(sea1, np.minimum(h1, -0.3), h1).astype(np.float32)

    # --- 6. Zelltypen (Ecken -> Zellen)
    c = np.stack([h1, np.roll(h1, -1, 1), np.roll(h1, -1, 0), np.roll(np.roll(h1, -1, 0), -1, 1)])
    cmin, cmax, cavg = c.min(0), c.max(0), c.mean(0)
    slope = (cmax - cmin) / CELL
    typ = np.full((N, N), T_SEA, np.uint8)
    wet = cavg < 0.05
    typ[wet & (cavg > -2.4)] = T_SHALLOW
    dry = ~wet
    typ[dry] = T_LAND
    ds_c = ndi.distance_transform_edt(dry).astype(np.float32) * CELL
    typ[dry & (ds_c < 26) & (cavg < 2.3) & (slope < 0.22)] = T_BEACH
    typ[dry & (slope > 0.34)] = T_ROCK
    rm = river_mask & dry
    typ[rm] = T_RIVER
    typ[-1, :] = T_SEA
    typ[:, -1] = T_SEA

    # --- 7. Deckschichten
    acc = np.log1p(area.reshape(N, N)) * land1
    moist = ndi.gaussian_filter(acc, 5)
    moist = moist / max(np.percentile(moist[land1], 98), 1e-3)
    rivd = ndi.distance_transform_edt(~river_mask).astype(np.float32) * CELL
    moist = np.clip(moist * 0.55 + 0.6 * np.exp(-rivd / 70.0) + 0.2, 0, 1)
    fn = fbm(N, CELL, 230, 5, seed + 41, 0.55)
    fn2 = fbm(N, CELL, 60, 3, seed + 42)
    gz, gx = np.gradient(ndi.gaussian_filter(h1, 1.2), CELL)
    sl = np.hypot(gx, gz)
    hillzone = smoothstep(0.05, 0.30, ndi.gaussian_filter(mt1, 4))
    fd = fn * 1.5 + fn2 * 0.35 + (moist - 0.45) * 0.7 + hillzone * 0.62 - 0.17
    forest = smoothstep(0.02, 0.55, fd)
    forest *= 1 - smoothstep(0.55, 0.85, sl)
    forest *= smoothstep(2.0, 5.0, h1) * (1 - smoothstep(m["peak"] * 0.52, m["peak"] * 0.72, h1))
    forest *= (typ == T_LAND) | (typ == T_ROCK)
    fert = np.clip((1 - smoothstep(0.03, 0.20, sl)) * (0.42 + 0.62 * moist + 0.22 * fn), 0, 1) * (typ == T_LAND)
    fert = ndi.gaussian_filter(fert, 2.0)
    rock = np.clip(smoothstep(0.42, 0.85, sl) + smoothstep(m["peak"] * 0.6, m["peak"] * 0.85, h1) * 0.6, 0, 1)
    sand = np.clip(1.0 - smoothstep(12, 34, np.where(land1, ndi.distance_transform_edt(land1) * CELL, 0)), 0, 1)
    sand *= (1 - smoothstep(1.6, 3.4, h1)) * (1 - smoothstep(0.25, 0.45, sl))
    sand = np.where(sea1, 1, sand)

    # --- 8. Bauflaechen, Vorkommen, Startpunkte
    buildable = ((typ == T_LAND) | (typ == T_BEACH)) & (slope < 0.30)
    islands, region = regions(m, typ, own1, buildable)
    starts = place_starts(m, islands, region, h1, typ, buildable)
    h1, deposits = place_deposits(m, islands, region, h1, typ, slope, buildable, starts, river_mask, rng)

    # --- 9. Ausgabe
    out = os.path.join(OUT, name)
    os.makedirs(out, exist_ok=True)
    header = {
        "name": name, "title": m["title"], "size": N, "cell": CELL,
        "islands": islands, "rivers": rivers, "deposits": deposits, "starts": starts,
    }
    write_map(out, header, h1, typ, region, np.clip(forest, 0, 1) * 255, np.clip(fert, 0, 1) * 255, seed)

    save_textures(out, h1, forest, fert, moist, rock, sand, m, seed, typ)
    preview(out, h1, typ, forest, fert, sand, rock, deposits, starts)
    print(f"[{name}] fertig {time.time() - t0:.1f}s; Land {100 * dry.mean():.1f}%, bebaubar "
          f"{buildable.sum()} Zellen, Fluesse {len(rivers)}, Vorkommen {len(deposits)}, Starts {len(starts)}, "
          f"map.bin {os.path.getsize(os.path.join(out, 'map.bin')) / 1e6:.2f} MB")


def carve_rivers(m, h, filled, rec, area, land, own, rng):
    n = N
    rivers = []
    mask = np.zeros((n, n), bool)
    used = np.zeros(n * n, bool)
    A = area
    hf = h.copy()
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    for k, isl in enumerate(m["islands"]):
        want = isl.get("rivers", 0)
        if not want:
            continue
        inside = (own == k + 1) & land
        # Muendungen: Landzellen, deren Empfaenger im Meer liegt
        idx = np.flatnonzero(inside.ravel())
        mouth = idx[~land.ravel()[rec[idx]]]
        mouth = mouth[np.argsort(-A[mouth])]
        got = 0
        taken = []
        for p0 in mouth[:60]:
            if got >= want:
                break
            j0, i0 = divmod(int(p0), n)
            if any((j0 - a) ** 2 + (i0 - b) ** 2 < 45 ** 2 for a, b in taken):
                continue
            path = trace_up(int(p0), rec, A, n, 700, used)
            if len(path) < 60:
                continue
            taken.append((j0, i0))
            got += 1
            pts = np.array([[p % n, p // n] for p in path], np.float32)  # x,z in Zellen, Muendung zuerst
            for q in path:
                used[q] = True
            # glaetten und leichtes Maeandern
            s = pts.copy()
            for _ in range(3):
                s[:, 0] = ndi.gaussian_filter1d(s[:, 0], 2.2, mode="nearest")
                s[:, 1] = ndi.gaussian_filter1d(s[:, 1], 2.2, mode="nearest")
            L = np.arange(len(s))
            tang = np.gradient(s, axis=0)
            tang /= np.maximum(np.linalg.norm(tang, axis=1, keepdims=True), 1e-4)
            nor = np.stack([-tang[:, 1], tang[:, 0]], 1)
            zs = np.array([hf[int(np.clip(q[1], 0, n - 1)), int(np.clip(q[0], 0, n - 1))] for q in s])
            flat = 1 - smoothstep(6, 30, zs)
            amp = 2.4 * flat * np.clip(L / 20.0, 0, 1)
            s += nor * (np.sin(L * 0.16 + rng.uniform(0, 6)) * amp)[:, None]
            # ins Meer verlaengern
            dirv = s[0] - s[min(6, len(s) - 1)]
            dirv /= max(np.linalg.norm(dirv), 1e-3)
            ext = np.array([s[0] + dirv * t for t in (6, 4, 2)])
            s = np.concatenate([ext, s])
            acc = np.concatenate([[A[path[0]]] * 3, A[path]])
            width = np.clip(5.5 + 0.030 * np.sqrt(acc * CELL * CELL), 7, 21)
            width = ndi.gaussian_filter1d(width, 6, mode="nearest")
            zs = np.array([hf[int(np.clip(q[1], 0, n - 1)), int(np.clip(q[0], 0, n - 1))] for q in s])
            lvl = np.zeros(len(s))
            cur = 0.0
            for q in range(len(s)):       # von der Muendung aufwaerts monoton steigend
                tgt = zs[q] - 0.55
                cur = max(cur, min(tgt, cur + 0.9))
                lvl[q] = cur
            lvl[:4] = 0
            lvl = np.maximum.accumulate(ndi.gaussian_filter1d(lvl, 2.5, mode="nearest"))
            lvl[:3] = 0.0
            # Bett eingraben
            carve(hf, mask, s, width, lvl)
            step = 2
            sel = list(range(0, len(s), step))
            if sel[-1] != len(s) - 1:
                sel.append(len(s) - 1)
            rivers.append({"island": k + 1,
                           "pts": [[round(float(s[q, 0] * CELL), 1), round(float(lvl[q]), 2),
                                    round(float(s[q, 1] * CELL), 1), round(float(width[q]), 1)] for q in sel]})
    return rivers, mask, hf


def trace_up(p, rec, A, n, min_cells, used):
    """Dem groessten Zufluss flussaufwaerts folgen."""
    path = [p]
    while True:
        j, i = divmod(p, n)
        best, ba = -1, min_cells
        for a, b in NB:
            y, x = j + a, i + b
            if 0 <= y < n and 0 <= x < n:
                q = y * n + x
                if rec[q] == p and A[q] > ba:
                    ba, best = A[q], q
        if best < 0 or used[best] or len(path) > 900:
            break
        path.append(best)
        p = best
    return path


@njit(cache=True)
def _carve(h, mask, s, width, lvl, cell):
    n = h.shape[0]
    best = np.full(h.shape, 1e9, np.float32)
    bl = np.zeros(h.shape, np.float32)
    bw = np.zeros(h.shape, np.float32)
    for q in range(s.shape[0] - 1):
        for sub in range(3):
            t = sub / 3.0
            x = s[q, 0] * (1 - t) + s[q + 1, 0] * t
            z = s[q, 1] * (1 - t) + s[q + 1, 1] * t
            w = width[q] * (1 - t) + width[q + 1] * t
            l = lvl[q] * (1 - t) + lvl[q + 1] * t
            r = int((w * 0.5 + 34.0) / cell) + 2
            for j in range(max(0, int(z) - r), min(n, int(z) + r + 1)):
                for i in range(max(0, int(x) - r), min(n, int(x) + r + 1)):
                    d = math.hypot(i - x, j - z) * cell
                    if d - w * 0.5 < best[j, i]:
                        best[j, i] = d - w * 0.5
                        bl[j, i] = l
                        bw[j, i] = w
    for j in range(n):
        for i in range(n):
            e = best[j, i]
            if e > 34.0:
                continue
            l = bl[j, i]
            if e <= 0:
                dep = min(2.3, 0.7 + bw[j, i] * 0.08) * min(1.0, 0.45 + (-e) / (bw[j, i] * 0.35))
                v = l - dep
                if h[j, i] > v:
                    h[j, i] = v
                mask[j, i] = True
            else:
                t = min(1.0, e / 34.0)
                t = t * t * (3 - 2 * t)
                bank = l + 0.35 + e * 0.045
                if h[j, i] > bank:
                    h[j, i] = bank * (1 - t) + h[j, i] * t
                elif h[j, i] < l + 0.3 and h[j, i] > 0.0:
                    h[j, i] = l + 0.3


def carve(h, mask, s, width, lvl):
    _carve(h, mask, s.astype(np.float64), width.astype(np.float64), lvl.astype(np.float64), CELL)


def regions(m, typ, own, buildable):
    dry = (typ != T_SEA) & (typ != T_SHALLOW)
    lab, nl = ndi.label(dry, structure=np.ones((3, 3)))
    region = np.zeros((N, N), np.int32)
    islands = []
    for k, isl in enumerate(m["islands"]):
        cand = lab[(own == k + 1) & dry]
        if cand.size == 0:
            continue
        L = np.bincount(cand).argmax()
        rid = len(islands) + 1
        sel = lab == L
        region[sel] = rid
        ys, xs = np.nonzero(sel)
        islands.append({"rid": rid, "id": isl["id"], "name": isl["name"], "cells": int(sel.sum()),
                        "buildable": int((sel & buildable).sum()),
                        "rect": [int(xs.min()), int(ys.min()), int(xs.max() - xs.min() + 1), int(ys.max() - ys.min() + 1)],
                        "center": [int(xs.mean()), int(ys.mean())], "def": k})
    # uebrige Inselchen
    region[(region == 0) & dry] = 250
    return islands, region


# Wegstrecke in Zellen vom Startplatz, in der das erste Vorkommen jeder Art liegen soll
NEAR = {"clay": (21, 40), "stone": (24, 46), "iron": (34, 70), "marble": (40, 84), "copper": (44, 96), "tin": (55, 120), "gold": (60, 140)}


@njit(cache=True)
def walk_field(ok, z, x):
    """Kuerzeste Wegstrecke ueber begehbare Zellen (Vierernachbarschaft)."""
    n = ok.shape[0]
    d = np.full((n, n), 1e9, np.float32)
    qz, qx = np.empty(n * n, np.int32), np.empty(n * n, np.int32)
    qz[0], qx[0], a, b = z, x, 0, 1
    d[z, x] = 0
    while a < b:
        cz, cx = qz[a], qx[a]
        a += 1
        for dz, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
            j, i = cz + dz, cx + dx
            if 0 <= j < n and 0 <= i < n and ok[j, i] and d[j, i] > 1e8:
                d[j, i] = d[cz, cx] + 1
                qz[b], qx[b] = j, i
                b += 1
    return d


def place_deposits(m, islands, region, h, typ, slope, buildable, starts, river, rng):
    deposits = []
    b5 = ndi.uniform_filter(buildable.astype(np.float32), 7)
    # Anbindung: nur Flaechen, die mit grosser Bauflaeche verbunden sind
    lab, nl = ndi.label(buildable)
    comp = ndi.sum(buildable, lab, np.arange(nl + 1))
    bigc = (comp > 900)[lab]
    bigc_near = ndi.binary_dilation(bigc, iterations=4)
    rocky = np.clip(ndi.gaussian_filter((typ == T_ROCK).astype(np.float32), 5) * 3.2, 0, 1)
    dist_river = ndi.distance_transform_edt(~river)
    dist_sea = ndi.distance_transform_edt(typ != T_SEA)
    way = ((typ == T_LAND) | (typ == T_BEACH) | ((typ == T_ROCK) & (slope < 0.55))) & ~river
    land = typ == T_LAND
    taken = []

    def spot(kind, isl, score):
        s = score * (0.55 + 0.45 * rng.random((N, N)))
        for (tx, tz) in taken:
            r = 13 if walk is not None else 20
            s[max(0, tz - r):tz + r, max(0, tx - r):tx + r] = 0
        p = int(s.argmax())
        if s.ravel()[p] <= 0.02:
            return False
        z, x = divmod(p, N)
        taken.append((x, z))
        deposits.append({"type": kind, "cell": [x, z], "island": isl["rid"], "rich": round(float(rng.uniform(0.9, 1.25)), 2)})
        flatten_spot(h, typ, slope, buildable, x, z, 4)
        return True

    for isl in islands:
        spec = dict(m["islands"][isl["def"]]["dep"])
        inreg = region == isl["rid"]
        clay = (b5 > 0.8) * (1.0 - np.clip(np.abs(dist_river - 9) / 60, 0, 1) * 0.5) * land * (dist_sea > 12) * inreg
        hard = rocky * (b5 > 0.30) * (b5 < 0.93) * land * (dist_sea > 9) * inreg
        st = [q for q in starts if q["island"] == isl["rid"]]
        walk = None
        if st:
            # Erste Vorkommen in Reichweite der Startsiedlung, der Stadtkern bleibt frei
            cx, cz = st[0]["cell"]
            walk = walk_field(way, cz, cx)
            air = np.hypot(*(np.mgrid[0:N, 0:N] - np.array([cz, cx])[:, None, None]))
            for kind in sorted(spec, key=lambda k: NEAR[k][0]):
                lo, hi = NEAR[kind]
                mid, half = (lo + hi) / 2, (hi - lo) / 2
                ring = np.exp(-(np.maximum(np.abs(walk - mid) - half, 0) / 16.0) ** 2) * (air > 19) * (walk < 1e8)
                base = clay if kind == "clay" else land * inreg * (dist_sea > 8) * (b5 > 0.45) * (0.12 + hard)
                if spot(kind, isl, base * ring):
                    spec[kind] -= 1
        walk = None
        for kind, cnt in spec.items():
            for _ in range(cnt):
                if not spot(kind, isl, (clay if kind == "clay" else hard) * bigc_near):
                    break
    return h, deposits


def flatten_spot(h, typ, slope, buildable, x, z, r):
    """Zugang zur Mine einebnen."""
    z0, z1, x0, x1 = z - r, z + r + 1, x - r, x + r + 1
    lv = float(np.median(h[z0:z1, x0:x1]))
    R = r + 7
    for j in range(max(1, z - R), min(N - 1, z + R + 1)):
        for i in range(max(1, x - R), min(N - 1, x + R + 1)):
            d = max(abs(j - z), abs(i - x)) - r
            t = float(np.clip(d / 7.0, 0, 1))
            t = t * t * (3 - 2 * t)
            if h[j, i] > 0.3:
                h[j, i] = lv * (1 - t) + h[j, i] * t
    sub = np.s_[z - r:z + r, x - r:x + r]
    ok = (typ[sub] == T_ROCK) | (typ[sub] == T_LAND)
    typ[sub] = np.where(ok, T_LAND, typ[sub])
    slope[sub] = np.where(ok, 0.02, slope[sub])
    buildable[sub] |= ok


def place_starts(m, islands, region, h, typ, buildable):
    starts = []
    dens16 = ndi.gaussian_filter(buildable.astype(np.float32), 16)
    dens30 = ndi.gaussian_filter(buildable.astype(np.float32), 30)
    ds = ndi.distance_transform_edt(typ != T_SEA)
    shallow_or_sea = (typ == T_SEA) | (typ == T_SHALLOW)
    deep_near = ndi.distance_transform_edt(~((typ == T_SEA) & (h < -2.6)))
    for isl in islands:
        inreg = region == isl["rid"]
        if isl["buildable"] < 700:
            continue
        hint = m["islands"][isl["def"]].get("hint")
        dens = dens30 if hint else dens16
        if hint:
            hy, hx0 = np.mgrid[0:N, 0:N]
            dens = dens * np.exp(-((hx0 - hint[0]) ** 2 + (hy - hint[1]) ** 2) / (2 * 60.0 ** 2))
        # Hafenplatz: Strandzelle mit tiefem Wasser in der Naehe
        coast = inreg & ((typ == T_BEACH) | (typ == T_LAND)) & ndi.binary_dilation(shallow_or_sea, iterations=1)
        score = coast * dens ** 1.5 * (deep_near < 24) * (1.2 - np.clip(deep_near / 30, 0, 1))
        r = np.s_[isl["rect"][1]:isl["rect"][1] + isl["rect"][3], isl["rect"][0]:isl["rect"][0] + isl["rect"][2]]
        if score[r].max() <= 0:
            continue
        p = int(score.argmax())
        hz, hx = divmod(p, N)
        # Stadtkern: landeinwaerts, moeglichst grosse Bauflaeche in Hafennaehe
        yy, xx = np.mgrid[0:N, 0:N]
        dd = np.hypot(yy - hz, xx - hx)
        s2 = inreg * dens * (dd > 13) * np.exp(-((dd - 22) / 14.0) ** 2) * ndi.uniform_filter(buildable.astype(np.float32), 9)
        cz, cx = divmod(int(s2.argmax()), N)
        starts.append({"island": isl["rid"], "cell": [int(cx), int(cz)], "harbor": [int(hx), int(hz)]})
    # Hauptinsel zuerst, dann nach Bauflaeche
    size = {i["rid"]: i["buildable"] for i in islands}
    starts.sort(key=lambda s: -size[s["island"]])
    return starts


# Reihenfolge wie KINDS in src/world/vegetation.gd (Wert = Index + 1)
VEG = {k: i + 1 for i, k in enumerate(("pine", "pine2", "cypress", "olive", "oak", "oak2", "laurel", "fig", "palm",
                                       "bush_a", "bush_b", "rock_a", "rock_b", "rock_c", "reed", "grass"))}


def vegetation(h, typ, forest, fert, seed):
    """Bewuchs je Zelle: Art + 1 oder 0. Waldarten folgen Hoehenlage und grossraeumigen Zonen."""
    rng = np.random.default_rng(seed + 900)
    u, pick = rng.random((N, N)), rng.random((N, N))
    f = np.asarray(forest, np.float32) / 255
    zone = fbm(N, CELL, 620, 3, seed + 91) + fbm(N, CELL, 90, 2, seed + 92) * 0.35
    sl = np.hypot(*np.gradient(np.asarray(h, np.float32), CELL))
    out = np.zeros((N, N), np.uint8)

    def mix(mask, names):
        idx = np.array([VEG[k] for k in names], np.uint8)
        sel = idx[np.minimum((pick * len(idx)).astype(int), len(idx) - 1)]
        out[mask] = sel[mask]

    wood = (f > 0.09) & (u < f * 0.92) & (typ >= T_LAND) & (typ != T_RIVER)
    mix(wood & (zone <= -0.12), ["olive", "olive", "oak2", "laurel", "bush_a", "oak2", "cypress", "olive", "fig", "bush_b", "pine2", "laurel"])
    mix(wood & (zone > -0.12) & (zone < 0.16), ["oak", "oak2", "oak", "laurel", "pine", "oak", "bush_b", "oak2", "bush_a", "laurel", "pine2", "oak"])
    mix(wood & ((zone >= 0.16) | (h > 85)), ["pine", "pine", "pine2", "pine2", "cypress", "pine", "pine2", "bush_b", "pine", "laurel"])
    mix(wood & (f < 0.34) & (pick > 0.45), ["bush_a", "bush_b", "bush_a", "laurel", "olive"])
    free = (out == 0) & (typ == T_LAND)
    clump = fbm(N, CELL, 60, 3, seed + 93)
    lone = free & (u < 0.006 + 0.022 * smoothstep(0.05, 0.40, clump)) & (sl < 0.6)
    mix(lone, ["cypress", "olive", "bush_a", "bush_b", "oak2", "bush_a", "olive", "pine", "bush_b", "rock_c"])
    mix((typ == T_ROCK) & (u < 0.035) & (h < 75) & (sl < 1.0), ["rock_a", "rock_b", "rock_c", "bush_a"])
    mix((typ == T_BEACH) & (u < 0.013) & (h > 0.9), ["palm", "rock_c", "palm", "pine2", "bush_a", "rock_a", "palm"])
    near = ndi.binary_dilation(typ == T_RIVER, iterations=2) & (typ == T_LAND) & (sl < 0.5)
    mix(near & (u < 0.16), ["reed", "reed", "bush_b", "reed", "laurel"])
    return out


def write_map(out, header, h, typ, region, forest, fert, seed):
    """map.bin: "PAXM", 3x uint32 (Laenge Kopf, Rohdaten, gepackt), JSON-Kopf, zlib-Daten.

    Rohdaten: Hoehen float32 (auf 1/64 m gerundet), dann je ein Byte Typ, Region, Wald,
    Fruchtbarkeit, Bewuchs, zuletzt Minimum/Maximum der Hoehe je 32x32-Block (float32-Paare).
    """
    q = (np.round(np.asarray(h, np.float64) * 64) / 64).astype("<f4")
    e = np.pad(q, ((0, 1), (0, 1)), "edge")
    k = N // 32
    mm = np.zeros((k, k, 2), "<f4")
    for z in range(k):
        for x in range(k):
            t = e[z * 32:z * 32 + 33, x * 32:x * 32 + 33]
            mm[z, x] = t.min(), t.max()
    header = {"version": 3, **header, "layers": ["height_f32", "type8", "region8", "forest8", "fertility8", "vegetation8", "minmax_f32"]}
    hj = json.dumps(header, separators=(",", ":"), ensure_ascii=False).encode()
    body = b"".join([q.tobytes()] + [np.asarray(a).astype(np.uint8).tobytes() for a in (typ, region, forest, fert, vegetation(h, typ, forest, fert, seed))] + [mm.tobytes()])
    comp = zlib.compress(body, 9)
    with open(os.path.join(out, "map.bin"), "wb") as fo:
        fo.write(b"PAXM" + struct.pack("<III", len(hj), len(body), len(comp)) + hj + comp)


def save_textures(out, h, forest, fert, moist, rock, sand, m, seed, typ):
    # Normalen + Umgebungsverdeckung in doppelter Aufloesung mit Felsdetails
    M = N * 2
    H = resize(h.astype(np.float32), M).astype(np.float32)
    dx = CELL / 2
    gz, gx = np.gradient(H, dx)
    sl = np.hypot(gx, gz)
    rk = smoothstep(0.45, 0.95, ndi.gaussian_filter(sl, 1.5))
    det = fbm(M, dx, 34, 5, seed + 61, 0.55, True) * 3.0 + fbm(M, dx, 9, 3, seed + 62) * 0.5
    # Schichtung im Fels
    strata = np.sin(H * 0.75 + fbm(M, dx, 160, 3, seed + 63) * 5.0) * 0.55
    H2 = H + rk * (det + strata)
    H2 = np.where(H < 0.2, H, H2)
    gz, gx = np.gradient(H2, dx)
    ln = np.sqrt(gx * gx + gz * gz + 1)
    nx, nz = -gx / ln, -gz / ln
    # grossraeumige Verdeckung: Hoehe gegen Umgebungsmittel
    ao = np.ones_like(H)
    for sig, w in ((2, 0.10), (6, 0.055), (18, 0.022)):
        g = ndi.gaussian_filter(np.maximum(H2, 0), sig)
        ao -= np.clip((g - np.maximum(H2, 0)) * w / 1.0, -0.05, 0.42)
    ao = np.clip(ao, 0.25, 1)
    rgb = np.stack([(nx * 0.5 + 0.5), (nz * 0.5 + 0.5), ao], -1)
    Image.fromarray((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(out, "normal.png"), optimize=True)
    lush = np.clip(moist * 0.75 + fbm(N, CELL, 140, 4, seed + 71) * 0.35 + 0.05, 0, 1)
    rgba = np.stack([forest, lush, rock, sand], -1)
    Image.fromarray((np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(out, "cover.png"))


def shade(h, scale=1.0):
    gz, gx = np.gradient(h, CELL)
    ln = np.sqrt(gx * gx + gz * gz + 1)
    L = np.array([-0.55, 0.62, -0.55])
    L /= np.linalg.norm(L)
    return np.clip((-gx * L[0] + L[1] - gz * L[2]) / ln, 0, 1)


def preview(out, h, typ, forest, fert, sand, rock, deposits, starts):
    sh = shade(h)[..., None]
    grass = np.array([128, 136, 74]) / 255.
    dry = np.array([176, 160, 98]) / 255.
    f = np.clip(fert, 0, 1)[..., None]
    col = dry * (1 - f) + grass * f
    fo = forest[..., None]
    col = col * (1 - fo) + np.array([58, 84, 44]) / 255. * fo
    rk = rock[..., None]
    col = col * (1 - rk) + np.array([150, 140, 124]) / 255. * rk
    sd = sand[..., None]
    col = col * (1 - sd) + np.array([226, 206, 156]) / 255. * sd
    col = col * (0.42 + 0.86 * sh)
    d = np.clip(-h, 0, 40)[..., None]
    sea = np.array([92, 190, 186]) / 255. * np.exp(-d / 5.0) + np.array([18, 62, 96]) / 255. * (1 - np.exp(-d / 5.0))
    wet = (h < 0)[..., None] | (typ == T_RIVER)[..., None]
    col = np.where(wet, np.where((typ == T_RIVER)[..., None] & (h > -3)[..., None], np.array([60, 130, 150]) / 255., sea), col)
    im = Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8))
    im.resize((512, 512), Image.LANCZOS).save(os.path.join(out, "preview.png"), optimize=True)
    if os.environ.get("MAPGEN_DEBUG"):
        from PIL import ImageDraw
        dr = ImageDraw.Draw(im)
        colr = {"iron": (200, 80, 40), "copper": (60, 200, 140), "tin": (210, 210, 230), "gold": (255, 210, 0),
                "stone": (120, 120, 120), "marble": (255, 255, 255), "clay": (190, 90, 60)}
        for dp in deposits:
            x, z = dp["cell"]
            dr.ellipse([x - 5, z - 5, x + 5, z + 5], fill=colr[dp["type"]], outline=(0, 0, 0))
        for s in starts:
            x, z = s["cell"]
            dr.rectangle([x - 6, z - 6, x + 6, z + 6], outline=(255, 0, 0), width=2)
            x, z = s["harbor"]
            dr.rectangle([x - 4, z - 4, x + 4, z + 4], outline=(255, 255, 0), width=2)
        im.save(os.path.join(os.environ["MAPGEN_DEBUG"], os.path.basename(out) + "_debug.png"))


if __name__ == "__main__":
    for nm in (sys.argv[1:] or list(MAPS)):
        build(nm)
