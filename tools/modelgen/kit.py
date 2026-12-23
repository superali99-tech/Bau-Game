"""PAX ROMANA - Baukasten fuer prozedurale 3D-Modelle.

Alle Modelle entstehen aus Code. Ein Modell besteht aus hoechstens zwei
Materialien: "bld" (Texture2DArray, Schicht je Vertex) und "fol" (Laub-Atlas).

Vertexdaten:
  COLOR   rgb = Farbton (sRGB), a = Umgebungsverdeckung
  UV2     x = Texturschicht bzw. Windgewicht, y = Kennung (siehe F_*)
Koordinaten: x rechts, y oben, z nach vorn (Eingangsseite = +z), Meter.
"""
import json
import math
import struct
from contextlib import contextmanager

import mapbox_earcut as earcut
import numpy as np
from embreex import rtcore_scene as rtcs
from embreex.mesh_construction import TriangleMesh

LAYERS = {"plaster": 0, "ashlar": 1, "rubble": 2, "brick": 3, "roof": 4, "marble": 5, "flute": 6, "planks": 7,
          "timber": 8, "thatch": 9, "paving": 10, "slabs": 11, "cloth": 12, "metal": 13, "hedge": 14,
          "mosaic": 15, "door": 16, "terracotta": 17, "crop": 18, "dirt": 19, "water": 31}
TILE = {"plaster": 4.0, "ashlar": 3.0, "rubble": 2.8, "brick": 1.9, "roof": 2.6, "marble": 4.0, "flute": 1.0,
        "planks": 1.9, "timber": 1.3, "thatch": 2.4, "paving": 3.4, "slabs": 3.2, "cloth": 2.0, "metal": 1.2,
        "hedge": 1.8, "mosaic": 4.0, "door": 1.0, "terracotta": 1.0, "crop": 2.6, "dirt": 4.0, "water": 4.0}
F_NONE, F_WINDOW, F_TINT, F_WATER, F_CLOTH, F_FIRE, F_TEAM = 0, 1, 2, 3, 4, 5, 6
SPRITE = {"pine": 0, "cypress": 1, "olive": 2, "oak": 3, "palm": 4, "laurel": 5, "bush": 6, "grass": 7,
          "wheat": 8, "vine": 9, "flowers": 10, "reed": 11, "leafveg": 12, "herbs": 13, "fig": 14, "wheat2": 15}

WHITE = (1.0, 1.0, 1.0)
CREAM = (1.0, 0.95, 0.85)
OCHRE = (0.95, 0.80, 0.55)
SAND = (0.93, 0.86, 0.72)
POMPEI = (0.66, 0.22, 0.15)
TERRA = (0.86, 0.58, 0.42)
DARK = (0.11, 0.085, 0.07)
SHADE = (0.55, 0.50, 0.44)
GOLD = (1.0, 0.77, 0.34)
BRONZE = (0.72, 0.50, 0.28)
IRON = (0.42, 0.42, 0.44)
WOOD = (1.0, 0.95, 0.88)
DWOOD = (0.62, 0.52, 0.44)
GREY = (0.78, 0.76, 0.72)
BLUE = (0.36, 0.50, 0.66)
GREENP = (0.45, 0.58, 0.42)
PURPLE = (0.46, 0.18, 0.38)
RED = (0.70, 0.16, 0.12)


def v3(*a):
    return np.array(a, np.float64)


class M:
    """Netz-Sammler mit Transformationsstapel."""

    def __init__(self, seed=1):
        self.p = {"bld": [], "fol": []}
        self.stack = [np.eye(4)]
        self.rng = np.random.default_rng(seed)
        self.seg = 2.8

    # ---- Transformation
    @contextmanager
    def at(self, x=0.0, y=0.0, z=0.0, ry=0.0, s=1.0, rx=0.0, rz=0.0, sx=None, sy=None, sz=None):
        a = math.radians(ry)
        c, si = math.cos(a), math.sin(a)
        R = np.array([[c, 0, si, 0], [0, 1, 0, 0], [-si, 0, c, 0], [0, 0, 0, 1.0]])
        if rx:
            b = math.radians(rx)
            cb, sb = math.cos(b), math.sin(b)
            R = R @ np.array([[1, 0, 0, 0], [0, cb, -sb, 0], [0, sb, cb, 0], [0, 0, 0, 1.0]])
        if rz:
            b = math.radians(rz)
            cb, sb = math.cos(b), math.sin(b)
            R = R @ np.array([[cb, -sb, 0, 0], [sb, cb, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1.0]])
        T = np.eye(4)
        T[:3, 3] = (x, y, z)
        S = np.diag([sx or s, sy or s, sz or s, 1.0])
        self.stack.append(self.stack[-1] @ T @ R @ S)
        try:
            yield self
        finally:
            self.stack.pop()

    def add(self, P, N, UV, I, layer, col, flag=0, mat="bld", ao=None, sway=None):
        T = self.stack[-1]
        P = np.asarray(P, np.float64)
        N = np.asarray(N, np.float64)
        P = P @ T[:3, :3].T + T[:3, 3]
        N = N @ np.linalg.inv(T[:3, :3])
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        k = len(P)
        C = np.ones((k, 4))
        C[:, :3] = np.asarray(col)[..., :3]
        if ao is not None:
            C[:, 3] = ao
        U2 = np.zeros((k, 2))
        U2[:, 0] = LAYERS[layer] if isinstance(layer, str) else layer
        if sway is not None:
            U2[:, 0] = sway
        U2[:, 1] = flag
        self.p[mat].append((P, N, np.asarray(UV, np.float64), C, U2, np.asarray(I, np.int64)))

    # ---- UV aus Weltlage (Meter / Kachelgroesse)
    @staticmethod
    def plane_uv(P, n, layer, off=(0, 0)):
        t = TILE.get(layer, 2.0)
        n = n / max(np.linalg.norm(n), 1e-9)
        if abs(n[1]) > 0.985:
            tx, ty = v3(1, 0, 0), v3(0, 0, 1)
        else:
            tx = np.cross(v3(0, 1, 0), n)
            tx /= np.linalg.norm(tx)
            ty = -np.cross(n, tx)
        return np.stack([P @ tx / t + off[0], P @ ty / t + off[1]], 1)

    def quad(self, a, b, c, d, layer="plaster", col=WHITE, flag=0, uv=None, seg=None, normals=None, base=False):
        """Viereck, gegen den Uhrzeigersinn von vorn: a unten links, b unten rechts, c oben rechts, d oben links."""
        a, b, c, d = (np.asarray(q, np.float64) for q in (a, b, c, d))
        seg = seg or self.seg
        nu = max(1, int(math.ceil(max(np.linalg.norm(b - a), np.linalg.norm(c - d)) / seg)))
        nv = max(1, int(math.ceil(max(np.linalg.norm(d - a), np.linalg.norm(c - b)) / seg)))
        us = np.linspace(0, 1, nu + 1)
        vs = np.linspace(0, 1, nv + 1)
        h = np.linalg.norm(d - a)
        if base and h > 1.6:
            vs = np.unique(np.concatenate([vs, [min(0.5 / h, 0.4)]]))
        n = np.cross(b - a, d - a)
        if np.linalg.norm(n) < 1e-9:
            n = np.cross(c - b, d - b)
        L = np.linalg.norm(n)
        if L < 1e-9:
            return
        n /= L
        P = []
        for v in vs:
            for u in us:
                P.append((a * (1 - u) + b * u) * (1 - v) + (d * (1 - u) + c * u) * v)
        P = np.array(P)
        if uv is None:
            UV = self.plane_uv(P, n, layer)
        else:
            q = [np.asarray(k, np.float64) for k in uv]
            UV = np.array([(q[0] * (1 - u) + q[1] * u) * (1 - v) + (q[3] * (1 - u) + q[2] * u) * v for v in vs for u in us])
        if normals is None:
            N = np.repeat(n[None], len(P), 0)
        else:
            q = [np.asarray(k, np.float64) for k in normals]
            N = np.array([(q[0] * (1 - u) + q[1] * u) * (1 - v) + (q[3] * (1 - u) + q[2] * u) * v for v in vs for u in us])
        I = []
        w = len(us)
        for j in range(len(vs) - 1):
            for i in range(w - 1):
                k = j * w + i
                I += [(k, k + 1, k + w + 1), (k, k + w + 1, k + w)]
        self.add(P, N, UV, I, layer, col, flag)

    def tri(self, a, b, c, layer="plaster", col=WHITE, flag=0):
        P = np.array([a, b, c], np.float64)
        n = np.cross(P[1] - P[0], P[2] - P[0])
        if np.linalg.norm(n) < 1e-9:
            return
        n /= np.linalg.norm(n)
        self.add(P, np.repeat(n[None], 3, 0), self.plane_uv(P, n, layer), [(0, 1, 2)], layer, col, flag)

    def box(self, x0, y0, z0, x1, y1, z1, layer="plaster", col=WHITE, flag=0, faces="NSEWT", top=None, seg=None, base=False):
        """Quader; faces: N=-z S=+z E=+x W=-x T=oben B=unten; top = (layer, col) fuer die Deckflaeche."""
        if x0 > x1:
            x0, x1 = x1, x0
        if y0 > y1:
            y0, y1 = y1, y0
        if z0 > z1:
            z0, z1 = z1, z0
        q = lambda *k: self.quad(*k, layer=layer, col=col, flag=flag, seg=seg, base=base)
        if "S" in faces:
            q((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1))
        if "N" in faces:
            q((x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0))
        if "E" in faces:
            q((x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1))
        if "W" in faces:
            q((x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0))
        if "T" in faces:
            tl, tc = (top if top else (layer, col))
            self.quad((x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0), tl, tc, 0 if top else flag, seg=seg)
        if "B" in faces:
            q((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1))

    def cbox(self, x, y, z, w, h, d, layer="plaster", col=WHITE, flag=0, faces="NSEWT", **k):
        """Quader ueber Mittelpunkt (x,z), Unterkante y."""
        self.box(x - w / 2, y, z - d / 2, x + w / 2, y + h, z + d / 2, layer, col, flag, faces, **k)

    def beam(self, a, b, w, h=None, layer="timber", col=WOOD, flag=0):
        """Balken zwischen zwei Punkten."""
        h = h or w
        a, b = np.asarray(a, np.float64), np.asarray(b, np.float64)
        d = b - a
        L = np.linalg.norm(d)
        if L < 1e-6:
            return
        d /= L
        up = v3(0, 1, 0) if abs(d[1]) < 0.95 else v3(1, 0, 0)
        s = np.cross(d, up)
        s /= np.linalg.norm(s)
        u = np.cross(s, d)
        c = [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]
        t = TILE[layer] if layer in TILE else 1.0
        for k in range(4):
            p, q = c[k], c[(k + 1) % 4]
            pa, pb = a + s * p[0] + u * p[1], a + s * q[0] + u * q[1]
            uv = [(0, 0), (np.linalg.norm(pb - pa) / t, 0), (np.linalg.norm(pb - pa) / t, L / t), (0, L / t)]
            self.quad(pa, pb, pb + d * L, pa + d * L, layer, col, flag, uv=uv, seg=6)
        e = [b + s * p[0] + u * p[1] for p in c]
        self.quad(*e, layer=layer, col=col, flag=flag)
        e = [a + s * p[0] + u * p[1] for p in reversed(c)]
        self.quad(*e, layer=layer, col=col, flag=flag)

    def face2d(self, outline, holes, o, ua, va, layer="plaster", col=WHITE, flag=0):
        """Ebene Flaeche mit Loechern (u,v)-Koordinaten; Normale = ua x va."""
        o, ua, va = (np.asarray(k, np.float64) for k in (o, ua, va))
        rings = [np.asarray(outline, np.float64)] + [np.asarray(h, np.float64) for h in holes]
        V = np.concatenate(rings)
        ends = np.cumsum([len(r) for r in rings]).astype(np.uint32)
        idx = earcut.triangulate_float64(V, ends).reshape(-1, 3).astype(np.int64)
        P = o + V[:, :1] * ua + V[:, 1:2] * va
        n = np.cross(ua, va)
        n /= np.linalg.norm(n)
        I = []
        for t in idx:
            g = np.cross(P[t[1]] - P[t[0]], P[t[2]] - P[t[0]])
            I.append(t if g @ n > 0 else t[::-1])
        self.add(P, np.repeat(n[None], len(P), 0), self.plane_uv(P, n, layer), I, layer, col, flag)

    def extrude(self, poly, y0, y1, layer="plaster", col=WHITE, flag=0, top=None, sides=True, cap=True):
        """Polygon (x,z) senkrecht ausziehen."""
        p = np.asarray(poly, np.float64)
        ar = 0.5 * np.sum(p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1])
        if ar > 0:
            p = p[::-1]
        if sides:
            for k in range(len(p)):
                a, b = p[k], p[(k + 1) % len(p)]
                self.quad((a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1]), layer, col, flag)
        if cap:
            tl, tc = top if top else (layer, col)
            self.face2d([(x, -z) for x, z in p], [], (0, y1, 0), (1, 0, 0), (0, 0, -1), tl, tc, flag)

    def ring(self, pts, normals, seg, layer, col, flag=0, a0=0.0, a1=360.0, uvm=None, center=(0, 0), cols=None):
        """Rotationskoerper aus Profil [(r,y)...] mit Normalen [(nr,ny)...]."""
        ang = np.radians(np.linspace(a0, a1, seg + 1))
        t = TILE.get(layer, 1.0)
        P, N, UV = [], [], []
        rmax = max(max(p[0] for p in pts), 0.05)
        vv = 0.0
        for k, ((r, y), (nr, ny)) in enumerate(zip(pts, normals)):
            if k:
                vv += math.hypot(r - pts[k - 1][0], y - pts[k - 1][1])
            for i, a in enumerate(ang):
                ca, sa = math.cos(a), math.sin(a)
                P.append((center[0] + ca * r, y, center[1] - sa * r))
                N.append((ca * nr, ny, -sa * nr))
                if uvm:
                    UV.append((i / seg * uvm[0], -vv * uvm[1]))
                else:
                    UV.append((a * rmax / t, -vv / t))
        w = seg + 1
        I = []
        for j in range(len(pts) - 1):
            for i in range(seg):
                k = j * w + i
                if pts[j][0] > 1e-6:
                    I.append((k, k + 1, k + w + 1))
                if pts[j + 1][0] > 1e-6:
                    I.append((k, k + w + 1, k + w))
        self.add(P, N, UV, I, layer, col, flag)

    def lathe(self, prof, seg=12, layer="marble", col=WHITE, smooth=False, flag=0, x=0, z=0, a0=0, a1=360, uvm=None):
        """Profil von unten nach oben; aussen liegend."""
        if smooth:
            ns = []
            for k in range(len(prof)):
                a = prof[max(0, k - 1)]
                b = prof[min(len(prof) - 1, k + 1)]
                dr, dy = b[0] - a[0], b[1] - a[1]
                L = math.hypot(dr, dy) or 1
                ns.append((dy / L, -dr / L))
            self.ring(prof, ns, seg, layer, col, flag, a0, a1, uvm, (x, z))
        else:
            for k in range(len(prof) - 1):
                a, b = prof[k], prof[k + 1]
                dr, dy = b[0] - a[0], b[1] - a[1]
                L = math.hypot(dr, dy)
                if L < 1e-6:
                    continue
                n = (dy / L, -dr / L)
                self.ring([a, b], [n, n], seg, layer, col, flag, a0, a1, uvm, (x, z))

    def cyl(self, x, y, z, r, h, seg=12, layer="marble", col=WHITE, r1=None, cap=True, bottom=False, flag=0, uvm=None):
        r1 = r if r1 is None else r1
        pr = [(r, y), (r1, y + h)]
        self.lathe(pr, seg, layer, col, False, flag, x, z, uvm=uvm)
        if cap and r1 > 1e-4:
            self.disc(x, y + h, z, r1, seg, layer, col, flag)
        if bottom:
            self.disc(x, y, z, r, seg, layer, col, flag, up=False)

    def disc(self, x, y, z, r, seg=16, layer="slabs", col=WHITE, flag=0, up=True, r_in=0.0, uv01=False):
        ang = np.linspace(0, 2 * math.pi, seg + 1)
        P, UV = [], []
        for a in ang:
            for rr in ((r_in, r) if up else (r, r_in)):
                P.append((x + math.cos(a) * rr, y, z - math.sin(a) * rr))
        P = np.array(P)
        n = v3(0, 1 if up else -1, 0)
        UV = np.stack([(P[:, 0] - x) / (2 * r) + 0.5, (P[:, 2] - z) / (2 * r) + 0.5], 1) if uv01 else self.plane_uv(P, n, layer)
        I = []
        for i in range(seg):
            k = 2 * i
            I += [(k, k + 1, k + 3)] + ([(k, k + 3, k + 2)] if r_in > 0 or not up else [])
        self.add(P, np.repeat(n[None], len(P), 0), UV, I, layer, col, flag)

    def dome(self, x, y, z, r, h=None, seg=20, rows=6, layer="roof", col=WHITE, oculus=0.0, a0=0, a1=360):
        h = h or r
        th = np.linspace(0, math.pi / 2 * (1 - oculus), rows + 1)
        pr = [(r * math.cos(t), y + h * math.sin(t)) for t in th]
        self.lathe(pr, seg, layer, col, True, 0, x, z, a0, a1)

    def sphere(self, x, y, z, r, seg=10, rows=6, layer="marble", col=WHITE, flag=0, sy=1.0):
        th = np.linspace(-math.pi / 2, math.pi / 2, rows + 1)
        pr = [(max(0.0, r * math.cos(t)), y + r * sy * math.sin(t)) for t in th]
        ns = [(math.cos(t), math.sin(t)) for t in th]
        self.ring(pr, ns, seg, layer, col, flag, center=(x, z))

    # ---------------------------------------------------------- Architektur
    def column(self, x, y, z, h, r=0.28, kind="tuscan", layer="flute", col=WHITE, seg=10, base=True):
        """Saeule; kind: tuscan, doric, ionic, corinthian, plain."""
        with self.at(x, y, z):
            y0 = 0.0
            if base:
                self.cbox(0, 0, 0, r * 2.7, r * 0.45, r * 2.7, "marble", col, seg=9)
                self.lathe([(r * 1.32, r * .45), (r * 1.36, r * .62), (r * 1.28, r * .80), (r * 1.10, r * .88), (r * 1.0, r * 1.0)], seg, "marble", col, True)
                y0 = r * 1.0
            ch = {"tuscan": 0.95, "doric": 1.0, "ionic": 1.05, "corinthian": 2.1, "plain": 0.7}[kind] * r
            hs = h - y0 - ch
            r1 = r * 0.85
            fl = max(1, int(round(2 * math.pi * r / 1.0)))
            uvm = (2.0 if r > 0.3 else 1.0, 0.5) if layer == "flute" else None
            pr = [(r, y0), (r * 0.985, y0 + hs * 0.35), (r1, y0 + hs)]
            self.lathe(pr, seg, layer, col, True, uvm=uvm)
            yt = y0 + hs
            if kind in ("tuscan", "doric", "plain"):
                self.lathe([(r1, yt), (r1 * 1.12, yt + ch * .12), (r1 * 1.08, yt + ch * .22), (r1 * 1.12, yt + ch * .34), (r * 1.34, yt + ch * .62)], seg, "marble", col, True)
                self.cbox(0, yt + ch * .62, 0, r * 2.75, ch * .38, r * 2.75, "marble", col, faces="NSEWTB", seg=9)
            elif kind == "ionic":
                self.lathe([(r1, yt), (r1 * 1.14, yt + ch * .15), (r * 1.18, yt + ch * .45)], seg, "marble", col, True)
                self.cbox(0, yt + ch * .40, 0, r * 2.7, ch * .30, r * 2.0, "marble", col, faces="NSEWB", seg=9)
                for sx in (-1, 1):
                    with self.at(sx * r * 1.30, yt + ch * .40, 0, rx=90):
                        self.lathe([(0, -r * 1.06), (r * .50, -r * 1.06), (r * .50, r * 1.06), (0, r * 1.06)], 8, "marble", col)
                self.cbox(0, yt + ch * .70, 0, r * 2.75, ch * .30, r * 2.5, "marble", col, faces="NSEWTB", seg=9)
            else:
                self.lathe([(r1 * 1.12, yt), (r1 * 1.05, yt + ch * .06), (r1 * 1.30, yt + ch * .28), (r1 * 1.08, yt + ch * .34),
                            (r1 * 1.48, yt + ch * .56), (r1 * 1.16, yt + ch * .62), (r * 1.62, yt + ch * .86)], seg, "marble", col, True)
                self.cbox(0, yt + ch * .84, 0, r * 3.0, ch * .16, r * 3.0, "marble", col, faces="NSEWTB", seg=9)

    def cornice(self, x0, z0, x1, z1, y, h=0.35, out=0.22, layer="marble", col=WHITE, top=True):
        """Umlaufendes, profiliertes Gesims."""
        a, b = h * 0.45, h
        for (o0, o1, ya, yb) in ((0.0, out * 0.55, y, y + a), (out * 0.55, out, y + a * 1.0, y + b)):
            c0 = [(x0 - o0, z0 - o0), (x1 + o0, z0 - o0), (x1 + o0, z1 + o0), (x0 - o0, z1 + o0)]
            c1 = [(x0 - o1, z0 - o1), (x1 + o1, z0 - o1), (x1 + o1, z1 + o1), (x0 - o1, z1 + o1)]
            for k in range(4):
                p, q = (k + 1) % 4, k
                self.quad((c0[p][0], ya, c0[p][1]), (c0[q][0], ya, c0[q][1]), (c1[q][0], yb, c1[q][1]), (c1[p][0], yb, c1[p][1]), layer, col, seg=6)
        if top:
            self.quad((x0 - out, y + h, z1 + out), (x1 + out, y + h, z1 + out), (x1 + out, y + h, z0 - out), (x0 - out, y + h, z0 - out), layer, col, seg=6)

    def _ridge(self, a, b, r=0.17, layer="roof", col=WHITE):
        """Firstziegel als halber Zylinder."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        d = b - a
        L = np.linalg.norm(d)
        if L < 0.05:
            return
        d /= L
        s = np.cross(d, v3(0, 1, 0))
        if np.linalg.norm(s) < 1e-6:
            return
        s /= np.linalg.norm(s)
        u = np.cross(s, d)
        an = [0, 60, 120, 180]
        for k in range(3):
            t0, t1 = math.radians(an[k]), math.radians(an[k + 1])
            n0 = s * math.cos(t0) + u * math.sin(t0)
            n1 = s * math.cos(t1) + u * math.sin(t1)
            v0, v1 = (0.33 + 0.10 * k) / 8 * 3, (0.33 + 0.10 * (k + 1)) / 8 * 3
            uv = [(v0, 0), (v0, L / 2.6), (v1, L / 2.6), (v1, 0)]
            self.quad(a + n0 * r, b + n0 * r, b + n1 * r, a + n1 * r, layer, col, uv=uv, normals=[n0, n0, n1, n1], seg=12)

    def _slab(self, a, b, c, d, th, layer, col, under=DWOOD, edge=None):
        """Dachflaeche mit Dicke: a,b Traufe; c,d First (CCW von oben)."""
        a, b, c, d = (np.asarray(k, float) for k in (a, b, c, d))
        self.quad(a, b, c, d, layer, col)
        o = v3(0, -th, 0)
        if np.linalg.norm(c - d) < 1e-4:
            self.tri(b + o, a + o, c + o, "planks", under)
        else:
            self.quad(b + o, a + o, d + o, c + o, "planks", under, seg=8)
        el, ec = edge or ("terracotta", (0.86, 0.72, 0.66))
        for p, q in ((a, b), (b, c), (d, a)):
            if np.linalg.norm(p - q) > 1e-4:
                self.quad(p + o, q + o, q, p, el, ec, seg=8)

    def gable_roof(self, x0, z0, x1, z1, y, rise, over=0.55, axis="x", layer="roof", col=WHITE,
                   gable=("plaster", WHITE, 0), th=0.13, ridge=True, gover=None):
        """Satteldach; axis = Firstrichtung."""
        go = over if gover is None else gover
        if axis == "x":
            hw = (z1 - z0) / 2
            zc = (z0 + z1) / 2
            k = rise / hw
            ye = y - over * k
            self._slab((x0 - go, ye, z1 + over), (x1 + go, ye, z1 + over), (x1 + go, y + rise, zc), (x0 - go, y + rise, zc), th, layer, col)
            self._slab((x1 + go, ye, z0 - over), (x0 - go, ye, z0 - over), (x0 - go, y + rise, zc), (x1 + go, y + rise, zc), th, layer, col)
            if gable:
                self.tri((x1, y, z1), (x1, y, z0), (x1, y + rise - th, zc), *gable)
                self.tri((x0, y, z0), (x0, y, z1), (x0, y + rise - th, zc), *gable)
            if ridge and layer in ("roof", "thatch"):
                self._ridge((x0 - go - .04, y + rise, zc), (x1 + go + .04, y + rise, zc), layer=layer, col=col)
        else:
            hw = (x1 - x0) / 2
            xc = (x0 + x1) / 2
            k = rise / hw
            ye = y - over * k
            self._slab((x1 + over, ye, z1 + go), (x1 + over, ye, z0 - go), (xc, y + rise, z0 - go), (xc, y + rise, z1 + go), th, layer, col)
            self._slab((x0 - over, ye, z0 - go), (x0 - over, ye, z1 + go), (xc, y + rise, z1 + go), (xc, y + rise, z0 - go), th, layer, col)
            if gable:
                self.tri((x0, y, z1), (x1, y, z1), (xc, y + rise - th, z1), *gable)
                self.tri((x1, y, z0), (x0, y, z0), (xc, y + rise - th, z0), *gable)
            if ridge and layer in ("roof", "thatch"):
                self._ridge((xc, y + rise, z0 - go - .04), (xc, y + rise, z1 + go + .04), layer=layer, col=col)

    def hip_roof(self, x0, z0, x1, z1, y, rise, over=0.55, layer="roof", col=WHITE, th=0.13):
        """Walmdach / Zeltdach."""
        w, d = x1 - x0, z1 - z0
        xc, zc = (x0 + x1) / 2, (z0 + z1) / 2
        half = min(w, d) / 2
        ye = y - over * rise / half
        X0, X1, Z0, Z1 = x0 - over, x1 + over, z0 - over, z1 + over
        if w >= d:
            r = (w - d) / 2
            A, B = (xc - r, y + rise, zc), (xc + r, y + rise, zc)
        else:
            r = (d - w) / 2
            A, B = (xc, y + rise, zc - r), (xc, y + rise, zc + r)
        sw, se, ne, nw = (X0, ye, Z1), (X1, ye, Z1), (X1, ye, Z0), (X0, ye, Z0)
        if w >= d:
            self._slab(sw, se, B, A, th, layer, col)
            self._slab(ne, nw, A, B, th, layer, col)
            self._slab(se, ne, B, B, th, layer, col)
            self._slab(nw, sw, A, A, th, layer, col)
            hips = [(sw, A), (nw, A), (se, B), (ne, B)]
        else:
            self._slab(sw, se, B, B, th, layer, col)
            self._slab(ne, nw, A, A, th, layer, col)
            self._slab(se, ne, A, B, th, layer, col)
            self._slab(nw, sw, B, A, th, layer, col)
            hips = [(sw, B), (se, B), (nw, A), (ne, A)]
        if layer in ("roof",):
            if np.linalg.norm(np.array(A) - np.array(B)) > 0.1:
                self._ridge(A, B, layer=layer, col=col)
            for a, b in hips:
                self._ridge(a, b, r=0.14, layer=layer, col=col)

    def shed_roof(self, x0, z0, x1, z1, y_low, y_high, side="S", over=0.4, layer="roof", col=WHITE, th=0.12, walls=None):
        """Pultdach, faellt zur angegebenen Seite (N,S,E,W)."""
        k = {"S": (z1 - z0), "N": (z1 - z0), "E": (x1 - x0), "W": (x1 - x0)}[side]
        yl = y_low - (y_high - y_low) / k * over
        o = over * 0.5
        if side == "S":
            self._slab((x0 - o, yl, z1 + over), (x1 + o, yl, z1 + over), (x1 + o, y_high, z0), (x0 - o, y_high, z0), th, layer, col)
        elif side == "N":
            self._slab((x1 + o, yl, z0 - over), (x0 - o, yl, z0 - over), (x0 - o, y_high, z1), (x1 + o, y_high, z1), th, layer, col)
        elif side == "E":
            self._slab((x1 + over, yl, z1 + o), (x1 + over, yl, z0 - o), (x0, y_high, z0 - o), (x0, y_high, z1 + o), th, layer, col)
        else:
            self._slab((x0 - over, yl, z0 - o), (x0 - over, yl, z1 + o), (x1, y_high, z1 + o), (x1, y_high, z0 - o), th, layer, col)
        if walls:
            l, c, f = walls
            if side in "SN":
                za, zb = (z1, z0) if side == "S" else (z0, z1)
                self.tri(*(((x1, y_low, za), (x1, y_low, zb), (x1, y_high, zb)) if side == "S" else ((x1, y_low, zb), (x1, y_low, za), (x1, y_high, zb))), l, c, f)
                self.tri(*(((x0, y_low, zb), (x0, y_low, za), (x0, y_high, zb)) if side == "S" else ((x0, y_low, za), (x0, y_low, zb), (x0, y_high, zb))), l, c, f)
            else:
                xa, xb = (x1, x0) if side == "E" else (x0, x1)
                self.tri(*(((xb, y_low, z1), (xa, y_low, z1), (xb, y_high, z1)) if side == "E" else ((xa, y_low, z1), (xb, y_low, z1), (xb, y_high, z1))), l, c, f)
                self.tri(*(((xa, y_low, z0), (xb, y_low, z0), (xb, y_high, z0)) if side == "E" else ((xb, y_low, z0), (xa, y_low, z0), (xb, y_high, z0))), l, c, f)

    def arch_wall(self, w, h, openings, th=0.5, layer="ashlar", col=WHITE, flag=0, seg=8, sides=True, back=True, top=True, trim=None):
        """Wand in lokaler x/y-Ebene (Front +z) mit Bogenoeffnungen [(xmitte, breite, kaempferhoehe, sohlhoehe)]."""
        out = [(-w / 2, 0), (w / 2, 0), (w / 2, h), (-w / 2, h)]
        holes = []
        base = []
        for (xc, bw, sp, y0) in openings:
            r = bw / 2
            arc = [(xc + r * math.cos(a), sp + r * math.sin(a)) for a in np.linspace(0, math.pi, seg + 1)]
            ring = [(xc - r, y0), (xc + r, y0)] + arc
            holes.append((ring, y0 <= 1e-6))
        # bodentiefe Oeffnungen direkt in die Kontur einarbeiten
        contour = [(-w / 2, 0)]
        for ring, low in sorted([h_ for h_ in holes if h_[1]], key=lambda q: q[0][0][0]):
            contour += [ring[0]] + ring[:1:-1] + [ring[1]]
        contour += [(w / 2, 0), (w / 2, h), (-w / 2, h)]
        inner = [r for r, low in holes if not low]
        self.face2d(contour, inner, (0, 0, th / 2), (1, 0, 0), (0, 1, 0), layer, col, flag)
        if back:
            self.face2d([(-x, y) for x, y in contour], [[(-x, y) for x, y in r] for r in inner], (0, 0, -th / 2), (-1, 0, 0), (0, 1, 0), layer, col, flag)
        for ring, low in holes:
            k = len(ring)
            for i in range(k):
                a, b = ring[i], ring[(i + 1) % k]
                if low and i == 0:
                    continue
                self.quad((a[0], a[1], -th / 2), (a[0], a[1], th / 2), (b[0], b[1], th / 2), (b[0], b[1], -th / 2), layer, col, flag, seg=6)
            if trim:
                tl, tc, tw, tz = trim
                xc = (ring[0][0] + ring[1][0]) / 2
                r = (ring[1][0] - ring[0][0]) / 2
                sp = ring[2][1]
                an = np.linspace(0, math.pi, seg + 1)
                for i in range(seg):
                    p = [(xc + q * math.cos(a), sp + q * math.sin(a)) for a, q in ((an[i], r), (an[i], r + tw), (an[i + 1], r + tw), (an[i + 1], r))]
                    z = th / 2 + tz
                    self.quad((*p[0], z), (*p[1], z), (*p[2], z), (*p[3], z), tl, tc)
                    self.quad((*p[1], th / 2), (*p[2], th / 2), (*p[2], z), (*p[1], z), tl, tc) if False else None
                    self.quad((*p[2], th / 2), (*p[1], th / 2), (*p[1], z), (*p[2], z), tl, tc)
        if sides:
            self.quad((w / 2, 0, th / 2), (w / 2, 0, -th / 2), (w / 2, h, -th / 2), (w / 2, h, th / 2), layer, col, flag)
            self.quad((-w / 2, 0, -th / 2), (-w / 2, 0, th / 2), (-w / 2, h, th / 2), (-w / 2, h, -th / 2), layer, col, flag)
        if top:
            self.quad((-w / 2, h, th / 2), (w / 2, h, th / 2), (w / 2, h, -th / 2), (-w / 2, h, -th / 2), layer, col, flag)

    def steps(self, x, z, w, n, rise, run, layer="ashlar", col=WHITE, wrap=False, y=0.0):
        """Freitreppe; oberste Kante liegt bei z, Stufen laufen nach +z."""
        for k in range(n):
            zz = z + run * (n - k)
            e = run * (n - k) if wrap else 0
            self.box(x - w / 2 - e, y + rise * k, z if not wrap else z - 0.01, x + w / 2 + e, y + rise * (k + 1), zz, layer, col, faces="SEWT", seg=7)

    def window(self, x, y, z, ang=0, w=0.8, h=1.1, style="shutter", col=BLUE, frame=("ashlar", WHITE)):
        """Fenster auf einer Wand; leuchtet nachts."""
        with self.at(x, y, z, ang):
            self.quad((-w / 2, 0, .02), (w / 2, 0, .02), (w / 2, h, .02), (-w / 2, h, .02), "plaster", DARK, F_WINDOW, seg=9)
            fl, fc = frame
            self.box(-w / 2 - .10, -.12, 0, w / 2 + .10, 0, .12, fl, fc, faces="SEWT", seg=9)
            self.box(-w / 2 - .10, h, 0, w / 2 + .10, h + .13, .09, fl, fc, faces="SEWTB", seg=9)
            if style == "shutter":
                for s in (-1, 1):
                    self.box(s * w / 2, 0, 0, s * (w / 2 + w * .46), h, .07, "planks", col, faces="SEWT", seg=9)
            elif style == "bars":
                for k in range(3):
                    xx = -w / 2 + w * (k + 1) / 4
                    self.box(xx - .025, 0, .02, xx + .025, h, .06, "timber", DWOOD, faces="SEW", seg=9)
                self.box(-w / 2, h * .48, .02, w / 2, h * .53, .06, "timber", DWOOD, faces="STB", seg=9)
            elif style == "frame":
                for s in (-1, 1):
                    self.box(s * w / 2, 0, 0, s * (w / 2 + .10), h, .08, fl, fc, faces="SEW", seg=9)

    def door(self, x, y, z, ang=0, w=1.2, h=2.2, frame=("ashlar", WHITE), col=WHITE, step=True, arch=False, open_=False):
        with self.at(x, y, z, ang):
            uv = [(0, 1), (1 if w > 1.4 else .5, 1), (1 if w > 1.4 else .5, 0), (0, 0)]
            if open_:
                self.quad((-w / 2, 0, .02), (w / 2, 0, .02), (w / 2, h, .02), (-w / 2, h, .02), "plaster", DARK, F_WINDOW, seg=9)
            else:
                self.quad((-w / 2, 0, .04), (w / 2, 0, .04), (w / 2, h, .04), (-w / 2, h, .04), "door", col, uv=uv, seg=9)
            fl, fc = frame
            for s in (-1, 1):
                self.box(s * w / 2, 0, 0, s * (w / 2 + .18), h, .13, fl, fc, faces="SEW", seg=9)
            self.box(-w / 2 - .24, h, 0, w / 2 + .24, h + .24, .18, fl, fc, faces="SEWTB", seg=9)
            if step:
                self.box(-w / 2 - .25, -.18, 0, w / 2 + .25, .02, .42, "ashlar", GREY, faces="SEWT", seg=9)

    def awning(self, x, y, z, ang=0, w=3.0, depth=1.8, drop=0.6, cols=(RED, CREAM), poles=True, h=None, n=None):
        """Gestreiftes Sonnensegel an einer Wand."""
        n = n or max(4, int(w / 0.5))
        with self.at(x, y, z, ang):
            for k in range(n):
                c = cols[k % len(cols)]
                xa, xb = -w / 2 + w * k / n, -w / 2 + w * (k + 1) / n
                self.quad((xa, -drop, depth), (xb, -drop, depth), (xb, 0, 0), (xa, 0, 0), "cloth", c, F_CLOTH, seg=9)
                self.quad((xb, -drop, depth), (xa, -drop, depth), (xa, 0, 0), (xb, 0, 0), "cloth", [q * .72 for q in c], F_CLOTH, seg=9)
                self.quad((xa, -drop - .22, depth + .01), (xb, -drop - .22, depth + .01), (xb, -drop, depth + .01), (xa, -drop, depth + .01), "cloth", c, F_CLOTH, seg=9)
            if poles:
                hh = (h if h is not None else y) - drop
                for s in (-1, 1):
                    self.cyl(s * (w / 2 - .06), -drop - hh, depth - .05, .045, hh, 6, "timber", WOOD)

    def banner(self, x, y, z, ang=0, w=0.8, h=2.0, pole=True):
        """Banner in der Farbe der Fraktion."""
        with self.at(x, y, z, ang):
            if pole:
                self.beam((-w / 2 - .1, h, .05), (w / 2 + .1, h, .05), .06)
            for s in (1, -1):
                a = [(-w / 2, 0, .06), (w / 2, 0, .06), (w / 2, h, .06), (-w / 2, h, .06)]
                if s < 0:
                    a = [a[1], a[0], a[3], a[2]]
                self.quad(*a, layer="cloth", col=WHITE, flag=F_TEAM, seg=1.2)
            self.quad((-w * .28, h * .52, .075), (w * .28, h * .52, .075), (w * .28, h * .82, .075), (-w * .28, h * .82, .075), "metal", GOLD, seg=9)

    def flag(self, x, y, z, h=4.0, w=1.3, fh=0.8):
        self.cyl(x, y, z, .05, h, 6, "timber", WOOD)
        self.sphere(x, y + h + .06, z, .11, 6, 4, "metal", GOLD)
        for s in (1, -1):
            a = [(x + .05, y + h - fh, z), (x + w, y + h - fh, z), (x + w, y + h, z), (x + .05, y + h, z)]
            if s < 0:
                a = [a[1], a[0], a[3], a[2]]
            self.quad(*a, layer="cloth", col=WHITE, flag=F_TEAM, seg=.5)

    def plot(self, w, d, layer="slabs", col=WHITE, y=0.07, m=0.25, skirt=1.6, side=("rubble", WHITE), flag=0):
        """Grundplatte mit Fundamentschuerze (gleicht Hanglage aus)."""
        x0, x1, z0, z1 = -w / 2 + m, w / 2 - m, -d / 2 + m, d / 2 - m
        self.quad((x0, y, z1), (x1, y, z1), (x1, y, z0), (x0, y, z0), layer, col, flag, seg=2.2)
        self.box(x0, -skirt, z0, x1, y, z1, side[0], side[1], faces="NSEW", seg=6)

    def ground(self, x0, z0, x1, z1, layer="dirt", col=WHITE, y=0.09, seg=2.4, flag=0):
        self.quad((x0, y, z1), (x1, y, z1), (x1, y, z0), (x0, y, z0), layer, col, flag, seg=seg)

    def fence(self, pts, h=0.9, step=1.8, col=WOOD, rails=2):
        for (a, b) in zip(pts[:-1], pts[1:]):
            a, b = v3(a[0], 0, a[1]), v3(b[0], 0, b[1])
            L = np.linalg.norm(b - a)
            n = max(1, int(round(L / step)))
            for k in range(n + 1):
                p = a + (b - a) * k / n
                self.cbox(p[0], 0, p[2], .10, h, .10, "timber", col, faces="NSEWT", seg=9)
            for r in range(rails):
                y = h * (0.45 + 0.42 * r)
                self.beam(a + v3(0, y, 0), b + v3(0, y, 0), .055, .09, "timber", col)

    def wall_line(self, pts, h=1.6, th=0.3, layer="rubble", col=WHITE, cap=True, flag=0):
        for (a, b) in zip(pts[:-1], pts[1:]):
            dx, dz = b[0] - a[0], b[1] - a[1]
            L = math.hypot(dx, dz)
            with self.at((a[0] + b[0]) / 2, 0, (a[1] + b[1]) / 2, -math.degrees(math.atan2(dz, dx))):
                self.cbox(0, 0, 0, L + th, h, th, layer, col, flag)
                if cap:
                    self.gable_roof(-L / 2 - th / 2, -th / 2, L / 2 + th / 2, th / 2, h, .16, .08, "x", "roof", WHITE, gable=None, th=.05, ridge=False, gover=.02)

    # -------------------------------------------------------------- Requisiten
    def amphora(self, x, z, y=0.0, s=1.0, col=WHITE, seg=8, tilt=0):
        with self.at(x, y, z, self.rng.uniform(0, 360), s, rz=tilt):
            self.lathe([(.05, 0), (.14, .10), (.24, .34), (.25, .52), (.17, .72), (.075, .82), (.07, .98), (.10, 1.02)], seg, "terracotta", col, True)
            for q in (-1, 1):
                self.beam((q * .08, .95, 0), (q * .19, .90, 0), .035, .05, "terracotta", col)
                self.beam((q * .19, .90, 0), (q * .20, .68, 0), .035, .05, "terracotta", col)

    def jar(self, x, z, y=0.0, r=0.45, h=0.8, col=WHITE, fill=None, seg=10):
        """Dolium / Bottich."""
        self.lathe([(r * .55, y), (r * .95, y + h * .35), (r, y + h * .6), (r * .78, y + h * .9), (r * .84, y + h)], seg, "terracotta", col, True, x=x, z=z)
        self.disc(x, y + h * .90, z, r * .76, seg, "plaster" if fill else "dirt", fill or DARK)

    def crate(self, x, z, y=0.0, s=0.8, ry=None, col=WOOD):
        with self.at(x, y, z, self.rng.uniform(-14, 14) if ry is None else ry):
            self.cbox(0, 0, 0, s, s * .8, s, "planks", col, seg=9)
            for q in (-1, 1):
                self.cbox(q * s * .44, -.0, s * .5, .09, s * .8, .05, "timber", DWOOD, faces="SEWT", seg=9)
                self.cbox(q * s * .44, -.0, -s * .5, .09, s * .8, .05, "timber", DWOOD, faces="NEWT", seg=9)

    def sack(self, x, z, y=0.0, s=1.0, col=(0.86, 0.75, 0.56)):
        with self.at(x, y, z, self.rng.uniform(0, 360), s):
            self.lathe([(.18, 0), (.27, .12), (.26, .34), (.15, .52), (.06, .56), (.10, .64)], 8, "cloth", col, True)

    def basket(self, x, z, y=0.0, r=.32, h=.34, fill=(0.80, 0.50, 0.2)):
        self.lathe([(r * .75, y), (r, y + h)], 9, "thatch", (.85, .72, .5), True, x=x, z=z)
        self.sphere(x, y + h * .82, z, r * .88, 8, 4, "crop", fill, sy=.45)

    def logs(self, x, z, ry=0, n=4, L=3.0, r=0.17, y=0.0, col=WOOD):
        with self.at(x, y, z, ry):
            for row in range(n):
                for k in range(n - row):
                    zz = (k - (n - row - 1) / 2) * r * 2.02
                    yy = r + row * r * 1.74
                    with self.at(self.rng.uniform(-.12, .12), yy, zz, rz=90):
                        self.lathe([(r, -L / 2), (r * .95, L / 2)], 7, "timber", col)
                        self.disc(0, L / 2, 0, r * .95, 7, "planks", (1.0, .92, .76))
                        self.disc(0, -L / 2, 0, r, 7, "planks", (1.0, .92, .76), up=False)

    def planks_stack(self, x, z, ry=0, w=0.9, L=2.6, h=0.5, y=0.0):
        with self.at(x, y, z, ry):
            n = max(2, int(h / .13))
            for k in range(n):
                self.cbox(self.rng.uniform(-.05, .05), k * .13, 0, L, .10, w, "planks", (1, .95, .85), seg=9)

    def blocks(self, x, z, n=5, s=0.7, layer="ashlar", col=WHITE, y=0.0, spread=1.0):
        for k in range(n):
            a = self.rng.uniform(0, 6.28)
            rr = spread * math.sqrt(self.rng.uniform(0, 1))
            q = s * self.rng.uniform(.75, 1.2)
            with self.at(x + math.cos(a) * rr, y, z + math.sin(a) * rr, self.rng.uniform(0, 90)):
                self.cbox(0, 0, 0, q * 1.3, q * .75, q * .85, layer, col, seg=9)

    def rock(self, x, y, z, r=1.0, col=WHITE, layer="rubble", sy=0.7, seg=8, rows=5, jitter=0.28):
        """Unregelmaessiger Fels."""
        th = np.linspace(-math.pi / 2, math.pi / 2, rows + 1)
        ph = np.linspace(0, 2 * math.pi, seg + 1)
        J = self.rng.uniform(1 - jitter, 1 + jitter, (rows + 1, seg))
        J[0] = J[0, 0]
        J[-1] = J[-1, 0]
        G = np.zeros((rows + 1, seg + 1, 3))
        for a in range(rows + 1):
            for b in range(seg + 1):
                q = r * J[a, b % seg]
                G[a, b] = (x + q * math.cos(th[a]) * math.cos(ph[b]), y + q * sy * math.sin(th[a]), z - q * math.cos(th[a]) * math.sin(ph[b]))
        for a in range(rows):
            for b in range(seg):
                p = [G[a, b], G[a, b + 1], G[a + 1, b + 1], G[a + 1, b]]
                if a > 0:
                    self.tri(p[0], p[1], p[2], layer, col)
                if a < rows - 1:
                    self.tri(p[0], p[2], p[3], layer, col)

    def cart(self, x, z, ry=0, y=0.0, load=None):
        with self.at(x, y, z, ry):
            self.cbox(0, .55, 0, 1.0, .10, 1.8, "planks", WOOD, faces="NSEWTB", seg=9)
            for s in (-1, 1):
                self.cbox(s * .48, .65, 0, .06, .34, 1.8, "planks", WOOD, seg=9)
                with self.at(s * .60, .48, -.1, rz=90):
                    self.lathe([(.48, -.05), (.48, .05)], 12, "timber", DWOOD)
                    self.disc(0, .05, 0, .48, 12, "planks", WOOD)
                    self.disc(0, -.05, 0, .48, 12, "planks", WOOD, up=False)
            self.beam((-.3, .6, .9), (-.3, .5, 2.2), .07)
            self.beam((.3, .6, .9), (.3, .5, 2.2), .07)
            if load == "sacks":
                for k in range(4):
                    self.sack((k % 2) * .44 - .22, (k // 2) * .6 - .3, .65)
            elif load == "amphora":
                for k in range(6):
                    self.amphora((k % 2) * .44 - .22, (k // 3) * .7 - .35 + (k % 3) * .1, .65, .72)
            elif load == "hay":
                self.sphere(0, .75, 0, .75, 9, 5, "thatch", WHITE, sy=.75)

    def table(self, x, z, ry=0, w=1.6, d=0.7, h=0.8, y=0.0, col=WOOD):
        with self.at(x, y, z, ry):
            self.cbox(0, h - .08, 0, w, .08, d, "planks", col, faces="NSEWTB", seg=9)
            for a in (-1, 1):
                for b in (-1, 1):
                    self.cbox(a * (w / 2 - .08), 0, b * (d / 2 - .08), .08, h - .08, .08, "timber", col, faces="NSEW", seg=9)

    def stall(self, x, z, ry=0, w=2.6, d=2.0, cols=(RED, CREAM), goods="fruit"):
        """Marktstand mit Segel und Auslage."""
        with self.at(x, 0, z, ry):
            for a in (-1, 1):
                for b, hh in ((-1, 2.6), (1, 2.15)):
                    self.cyl(a * w / 2, 0, b * d / 2, .05, hh, 6, "timber", WOOD)
            n = 6
            for k in range(n):
                c = cols[k % 2]
                xa, xb = -w / 2 - .12 + (w + .24) * k / n, -w / 2 - .12 + (w + .24) * (k + 1) / n
                self.quad((xa, 2.05, d / 2 + .3), (xb, 2.05, d / 2 + .3), (xb, 2.65, -d / 2 - .1), (xa, 2.65, -d / 2 - .1), "cloth", c, F_CLOTH, seg=9)
                self.quad((xb, 2.05, d / 2 + .3), (xa, 2.05, d / 2 + .3), (xa, 2.65, -d / 2 - .1), (xb, 2.65, -d / 2 - .1), "cloth", [q * .7 for q in c], F_CLOTH, seg=9)
                self.quad((xa, 1.83, d / 2 + .31), (xb, 1.83, d / 2 + .31), (xb, 2.05, d / 2 + .31), (xa, 2.05, d / 2 + .31), "cloth", c, F_CLOTH, seg=9)
            self.box(-w / 2 + .1, 0, d * .08, w / 2 - .1, .85, d * .46, "planks", WOOD, seg=9)
            if goods == "fruit":
                for k, f in enumerate(((.86, .52, .16), (.62, .72, .25), (.66, .20, .16), (.82, .74, .34))):
                    self.basket(-w / 2 + .45 + k * (w - .9) / 3, d * .27, .85, .24, .16, f)
            elif goods == "jars":
                for k in range(5):
                    self.amphora(-w / 2 + .4 + k * (w - .8) / 4, d * .27, .85, .55)
            elif goods == "cloth":
                for k, f in enumerate((RED, BLUE, OCHRE, PURPLE, GREENP)):
                    self.cbox(-w / 2 + .45 + k * (w - .9) / 4, .85, d * .27, .38, .16, .5, "cloth", f, seg=9)
            elif goods == "fish":
                self.box(-w / 2 + .2, .85, d * .12, w / 2 - .2, .93, d * .42, "plaster", (.80, .86, .90), seg=9)
                for k in range(7):
                    self.sphere(-w / 2 + .4 + k * (w - .8) / 6, .97, d * .27, .15, 6, 4, "metal", (.62, .70, .76), sy=.35)
            else:
                for k in range(3):
                    self.sack(-w / 2 + .5 + k * (w - 1) / 2, d * .27, .85, .6)

    def statue(self, x, z, y=0.0, h=1.9, col=WHITE, layer="marble", ry=0, base=True, pose="toga"):
        """Stilisierte Standfigur mit Gewand."""
        with self.at(x, y, z, ry):
            if base:
                self.cbox(0, 0, 0, .95, .22, .95, "marble", WHITE, seg=9)
                self.cbox(0, .22, 0, .74, .95, .74, "marble", CREAM, seg=9)
                self.cbox(0, 1.17, 0, .92, .16, .92, "marble", WHITE, faces="NSEWTB", seg=9)
            with self.at(0, 1.33 if base else 0, 0, s=h / 1.9):
                self.lathe([(.27, 0), (.24, .35), (.21, .80), (.22, 1.05), (.25, 1.32), (.20, 1.50), (.07, 1.58)], 9, layer, col, True)
                self.sphere(0, 1.74, .01, .125, 8, 6, layer, col, sy=1.25)
                self.beam((.23, 1.45, 0), (.33, 1.10, .10), .11, .11, layer, col)
                if pose == "adlocutio":
                    self.beam((-.23, 1.45, 0), (-.52, 1.72, .28), .10, .10, layer, col)
                else:
                    self.beam((-.23, 1.45, 0), (-.30, 1.12, .20), .11, .11, layer, col)
                    self.beam((-.30, 1.12, .20), (.05, 1.20, .27), .10, .10, layer, col)
                self.beam((.20, 1.44, .10), (-.18, .75, .22), .16, .10, layer, col)

    def brazier(self, x, z, y=0.0, h=1.0, s=1.0):
        with self.at(x, y, z, 0, s):
            for k in range(3):
                a = k / 3 * 6.283
                self.beam((math.cos(a) * .28, 0, math.sin(a) * .28), (math.cos(a) * .10, h * .8, math.sin(a) * .10), .04, .04, "metal", IRON)
            self.lathe([(.12, h * .78), (.34, h)], 9, "metal", BRONZE, True)
            self.disc(0, h * .95, 0, .30, 9, "plaster", (1.0, .55, .2), F_FIRE)
            self.fire(0, h * .95, 0, .35)

    def fire(self, x, y, z, s=0.5):
        for k in range(3):
            a = math.radians(k * 60)
            dx, dz = math.cos(a) * s * .5, math.sin(a) * s * .5
            for sg in (1, -1):
                self.tri((x - dx * sg, y, z - dz * sg), (x + dx * sg, y, z + dz * sg), (x, y + s * 1.5, z), "plaster", (1.0, .62, .22), F_FIRE)

    def hedge(self, x0, z0, x1, z1, h=0.7, col=WHITE):
        self.box(x0, 0, z0, x1, h, z1, "hedge", col, seg=1.6)

    # ----------------------------------------------------------------- Laub
    def card(self, c, w, h, sprite, ang=0, tilt=0, col=WHITE, sway=0.3, nrm=None, ao=1.0, base=True, flip=False, two=False, taper=1.0):
        """Laubkarte; base=True: Ursprung unten Mitte."""
        k = SPRITE[sprite]
        r, q = divmod(k, 4)
        e = 0.004
        u0, u1, v0, v1 = q / 4 + e, (q + 1) / 4 - e, r / 4 + e, (r + 1) / 4 - e
        if flip:
            u0, u1 = u1, u0
        a, t = math.radians(ang), math.radians(tilt)
        rgt = v3(math.cos(a), 0, -math.sin(a))
        fwd = v3(math.sin(a), 0, math.cos(a))
        up = v3(0, 1, 0) * math.cos(t) + fwd * math.sin(t)
        c = np.asarray(c, float)
        y0, y1 = (0, h) if base else (-h / 2, h / 2)
        P = np.array([c - rgt * w / 2 + up * y0, c + rgt * w / 2 + up * y0, c + rgt * w / 2 * taper + up * y1, c - rgt * w / 2 * taper + up * y1])
        UV = [(u0, v1), (u1, v1), (u1, v0), (u0, v0)]
        if nrm is None:
            n = np.repeat(v3(0, 1, 0)[None] * .8 + np.cross(rgt, up)[None] * .35, 4, 0)
        else:
            n = P - np.asarray(nrm, float)
            n[:, 1] += h * .15
        sw = np.array([0, 0, 1, 1.0]) * sway if base else np.full(4, sway)
        self.add(P, n, UV, [(0, 1, 2), (0, 2, 3)], 0, col, 0, "fol", ao=ao, sway=sw)

    def tuft(self, x, z, sprite, w=1.0, h=0.8, y=0.0, n=2, col=WHITE, sway=0.35):
        a0 = self.rng.uniform(0, 180)
        for k in range(n):
            self.card((x, y, z), w, h, sprite, a0 + 180.0 * k / n, 0, col, sway, flip=bool(k & 1))

    def crown(self, x, y, z, rx, ry, sprite, n=14, size=None, col=WHITE, sway=0.25, flat=False):
        """Baumkrone aus Laubkarten mit nach aussen gerichteten Normalen."""
        c = v3(x, y, z)
        size = size or max(rx, ry) * 1.15
        for k in range(n):
            g = k + .5
            phi = math.acos(1 - 2 * g / n)
            th = math.pi * (1 + 5 ** .5) * g + self.rng.uniform(-.3, .3)
            q = self.rng.uniform(.42, .66)
            p = c + v3(math.cos(th) * math.sin(phi) * rx * q, math.cos(phi) * ry * q, math.sin(th) * math.sin(phi) * rx * q)
            up = (p[1] - y) / max(ry, .01)
            ao = 0.62 + 0.38 * np.clip(0.5 + up * 0.8, 0, 1)
            sh = self.rng.uniform(.88, 1.10)
            self.card(p, size * self.rng.uniform(.85, 1.15), size * self.rng.uniform(.8, 1.05), sprite,
                      math.degrees(th) + self.rng.uniform(-40, 40), self.rng.uniform(55, 88) if flat and k % 2 else self.rng.uniform(-35, 35),
                      [min(1.0, ch * sh) for ch in col], sway, nrm=c, ao=ao, base=False, flip=bool(self.rng.integers(0, 2)))

    def trunk(self, x, z, h, r, y=0.0, lean=0.0, col=WOOD, seg=6):
        a = self.rng.uniform(0, 6.28)
        dx, dz = math.cos(a) * lean, math.sin(a) * lean
        pts = 3
        for k in range(pts):
            t0, t1 = k / pts, (k + 1) / pts
            p0 = v3(x + dx * t0 ** 2, y + h * t0, z + dz * t0 ** 2)
            p1 = v3(x + dx * t1 ** 2, y + h * t1, z + dz * t1 ** 2)
            r0, r1 = r * (1 - .45 * t0), r * (1 - .45 * t1)
            for i in range(seg):
                b0, b1 = i / seg * 2 * math.pi, (i + 1) / seg * 2 * math.pi
                n0, n1 = v3(math.cos(b0), 0, -math.sin(b0)), v3(math.cos(b1), 0, -math.sin(b1))
                uv = [(i / seg, -p0[1] / 1.3), ((i + 1) / seg, -p0[1] / 1.3), ((i + 1) / seg, -p1[1] / 1.3), (i / seg, -p1[1] / 1.3)]
                self.quad(p0 + n0 * r0, p0 + n1 * r0, p1 + n1 * r1, p1 + n0 * r1, "timber", col, uv=uv, normals=[n0, n1, n1, n0], seg=20)
        return x + dx, y + h, z + dz

    def tree(self, x, z, kind="olive", h=4.5, y=0.0, dens=1.0, col=WHITE):
        n = lambda k: max(3, int(k * dens))
        if kind == "cypress":
            self.trunk(x, z, h * .22, h * .022 + .05, y)
            k = n(5)
            for q in range(k):
                an = 180.0 * q / k + 7
                self.card((x, y + h * .08, z), h * .20, h * .24, "cypress", an, 0, col, .05, nrm=(x, y + h * .3, z), ao=.85, taper=1.45)
                self.card((x, y + h * .26, z), h * .30, h * .42, "cypress", an, 0, col, .12, nrm=(x, y + h * .3, z), ao=.95, taper=.72)
                self.card((x, y + h * .60, z), h * .235, h * .42, "cypress", an + 20, 0, col, .2, nrm=(x, y + h * .5, z), ao=1.0, taper=.10)
        elif kind == "pine":
            tx, ty, tz = self.trunk(x, z, h * .74, h * .030 + .06, y, h * .05, (.92, .78, .66))
            self.crown(tx, ty + h * .10, tz, h * .42, h * .15, "pine", n(15), h * .50, col, .15, True)
        elif kind == "olive":
            tx, ty, tz = self.trunk(x, z, h * .42, h * .055 + .05, y, h * .08, (.85, .80, .74))
            self.crown(tx, ty + h * .22, tz, h * .42, h * .34, "olive", n(13), h * .52, col)
        elif kind == "oak":
            tx, ty, tz = self.trunk(x, z, h * .42, h * .042 + .06, y, h * .04)
            self.crown(tx, ty + h * .22, tz, h * .42, h * .38, "oak", n(16), h * .50, col)
        elif kind == "fig":
            tx, ty, tz = self.trunk(x, z, h * .36, h * .045 + .05, y, h * .05)
            self.crown(tx, ty + h * .25, tz, h * .44, h * .36, "fig", n(13), h * .52, col)
        elif kind == "laurel":
            tx, ty, tz = self.trunk(x, z, h * .30, h * .03 + .04, y)
            self.crown(tx, ty + h * .32, tz, h * .28, h * .38, "laurel", n(12), h * .42, col)
        elif kind == "palm":
            tx, ty, tz = self.trunk(x, z, h * .80, h * .024 + .08, y, h * .10, (.90, .80, .68))
            k = n(13)
            for q in range(k):
                a = 360.0 * q / k * 1.0 + self.rng.uniform(-10, 10)
                til = (28, 62, 95)[q % 3] + self.rng.uniform(-6, 6)
                L = h * .40
                self.card((tx, ty, tz), L * .52, L, "palm", a, til, col, .5, nrm=(tx, ty - h * .15, tz))

    # -------------------------------------------------------------- Ausgabe
    def finish(self, ao=True, ground=True, ao_dist=5.0, rays=72, ao_pow=1.15):
        """Teile zusammenfassen und Umgebungsverdeckung berechnen."""
        out = {}
        for mat, parts in self.p.items():
            if not parts:
                continue
            P = np.concatenate([p[0] for p in parts])
            N = np.concatenate([p[1] for p in parts])
            U = np.concatenate([p[2] for p in parts])
            C = np.concatenate([p[3] for p in parts])
            U2 = np.concatenate([p[4] for p in parts])
            I, o = [], 0
            for p in parts:
                I.append(p[5] + o)
                o += len(p[0])
            out[mat] = [P, N, U, C, U2, np.concatenate(I)]
        if ao and ("bld" in out or "unit" in out):
            tv = []
            for mat in out:
                if mat == "fol":
                    continue
                P, N, U, C, U2, I = out[mat]
                t = P[I].astype(np.float32)
                if mat == "bld":
                    t = t[np.isin(U2[I[:, 0], 1], [F_FIRE, F_CLOTH, F_TEAM], invert=True)]
                tv.append(t)
            tv = np.concatenate(tv)
            if ground:
                g = 200.0
                tv = np.concatenate([tv, np.array([[(-g, 0, g), (g, 0, g), (g, 0, -g)], [(-g, 0, g), (g, 0, -g), (-g, 0, -g)]], np.float32)])
            scene = rtcs.EmbreeScene()
            TriangleMesh(scene, tv)
            for mat in out:
                P, N, U, C, U2, I = out[mat]
                if mat == "fol":
                    continue
                C[:, 3] *= self._ao(scene, P, N, ao_dist, rays) ** ao_pow
        self.out = out
        return self

    @staticmethod
    def _ao(scene, P, N, dist, rays):
        k = len(P)
        i = np.arange(rays) + 0.5
        r = np.sqrt(i / rays)
        th = math.pi * (1 + 5 ** 0.5) * i
        loc = np.stack([r * np.cos(th), r * np.sin(th), np.sqrt(np.maximum(0, 1 - r * r))], 1)
        up = np.where(np.abs(N[:, 1:2]) < 0.9, [[0, 1.0, 0]], [[1.0, 0, 0]])
        T = np.cross(up, N)
        T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-9)
        B = np.cross(N, T)
        acc = np.zeros(k)
        O = (P + N * 0.035).astype(np.float32)
        for q in range(rays):
            D = (T * loc[q, 0] + B * loc[q, 1] + N * loc[q, 2]).astype(np.float32)
            t = scene.run(O, D, dists=np.full(k, dist, np.float32), query="DISTANCE")
            hit = t < dist * 0.999
            acc += np.where(hit, 1.0 - (t / dist) ** 0.8, 0.0)
        return np.clip(1.0 - acc / rays * 1.25, 0.10, 1.0)

    def tris(self):
        return sum(len(v[5]) for v in self.out.values())

    def bounds(self):
        P = np.concatenate([v[0] for v in self.out.values()])
        return P.min(0), P.max(0)

    def glb(self, path, name="mesh"):
        """Als binaeres glTF schreiben."""
        bufs, views, accs, prims, mats = [], [], [], [], []
        off = 0

        def put(arr, target, ctype, typ, norm=False, mm=False):
            nonlocal off
            b = arr.tobytes()
            pad = (-len(b)) % 4
            views.append({"buffer": 0, "byteOffset": off, "byteLength": len(b), "target": target})
            a = {"bufferView": len(views) - 1, "componentType": ctype, "count": len(arr) if arr.ndim > 1 else arr.size, "type": typ}
            if norm:
                a["normalized"] = True
            if mm:
                a["min"] = [float(x) for x in arr.min(0)]
                a["max"] = [float(x) for x in arr.max(0)]
            accs.append(a)
            bufs.append(b + b"\0" * pad)
            off += len(b) + pad
            return len(accs) - 1

        for mat, (P, N, U, C, U2, I) in self.out.items():
            nd = np.linalg.norm(N, axis=1, keepdims=True)
            N = np.where(nd > 1e-6, N / np.maximum(nd, 1e-6), [[0, 1, 0]])
            at = {"POSITION": put(P.astype("<f4"), 34962, 5126, "VEC3", mm=True),
                  "NORMAL": put(N.astype("<f4"), 34962, 5126, "VEC3"),
                  "TEXCOORD_0": put(U.astype("<f4"), 34962, 5126, "VEC2"),
                  "TEXCOORD_1": put(U2.astype("<f4"), 34962, 5126, "VEC2"),
                  "COLOR_0": put((np.clip(C, 0, 1) * 255 + .5).astype(np.uint8), 34962, 5121, "VEC4", True)}
            idx = put(I.reshape(-1).astype("<u4"), 34963, 5125, "SCALAR")
            mats.append({"name": mat, "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 0.9}, "doubleSided": mat == "fol"})
            prims.append({"attributes": at, "indices": idx, "material": len(mats) - 1})
        js = {"asset": {"version": "2.0", "generator": "PAX ROMANA modelgen"}, "scene": 0, "scenes": [{"nodes": [0]}],
              "nodes": [{"mesh": 0, "name": name}], "meshes": [{"name": name, "primitives": prims}], "materials": mats,
              "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": off}]}
        j = json.dumps(js, separators=(",", ":")).encode()
        j += b" " * ((-len(j)) % 4)
        body = b"".join(bufs)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(j) + 8 + len(body)))
            f.write(struct.pack("<II", len(j), 0x4E4F534A) + j)
            f.write(struct.pack("<II", len(body), 0x004E4942) + body)
