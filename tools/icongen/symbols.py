"""Bediensymbole (weiss mit Alpha, im Spiel eingefaerbt) -> assets/icons/symbols.png + symbols.json"""
import json
import math
import os

from PIL import Image, ImageDraw

S, K = 64, 6                     # Zielgroesse, Ueberabtastung
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "icons")
ICONS = {}


class C:
    def __init__(self):
        self.im = Image.new("L", (S * K, S * K), 0)
        self.d = ImageDraw.Draw(self.im)

    def _p(self, pts): return [(x * K, y * K) for x, y in pts]
    def poly(self, *pts, f=255): self.d.polygon(self._p(pts), fill=f); return self
    def rect(self, x0, y0, x1, y1, r=0, f=255): self.d.rounded_rectangle((x0 * K, y0 * K, x1 * K, y1 * K), r * K, fill=f); return self
    def circ(self, x, y, r, f=255): self.d.ellipse(((x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K), fill=f); return self
    def ell(self, x, y, a, b, f=255): self.d.ellipse(((x - a) * K, (y - b) * K, (x + a) * K, (y + b) * K), fill=f); return self
    def ring(self, x, y, r, w, f=255): self.circ(x, y, r, f); return self.circ(x, y, r - w, 0 if f else 255)

    def line(self, *pts, w=5, f=255):
        self.d.line(self._p(pts), fill=f, width=int(w * K), joint="curve")
        for x, y in (pts[0], pts[-1]):
            self.circ(x, y, w / 2, f)
        return self

    def arc(self, x, y, r, a0, a1, w=5, f=255):
        n = max(6, int(abs(a1 - a0) / 6))
        p = [(x + r * math.cos(math.radians(a0 + (a1 - a0) * k / n)), y + r * math.sin(math.radians(a0 + (a1 - a0) * k / n))) for k in range(n + 1)]
        return self.line(*p, w=w, f=f)

    def leaf(self, x, y, a, l, w, f=255):
        p = []
        for t in range(9):
            q = t / 8
            p.append((q * l, math.sin(q * math.pi) * w))
        p += [(x_, -y_) for x_, y_ in p[::-1]]
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        return self.poly(*[(x + u * c - v * s, y + u * s + v * c) for u, v in p], f=f)

    def star(self, x, y, r, r2=None, n=5, a=-90, f=255):
        r2 = r2 or r * .42
        return self.poly(*[(x + (r if k % 2 == 0 else r2) * math.cos(math.radians(a + k * 180 / n)), y + (r if k % 2 == 0 else r2) * math.sin(math.radians(a + k * 180 / n))) for k in range(2 * n)], f=f)

    def arrow(self, x0, y0, x1, y1, w=6, h=13):
        a = math.atan2(y1 - y0, x1 - x0)
        c, s = math.cos(a), math.sin(a)
        self.line((x0, y0), (x1 - c * h * .7, y1 - s * h * .7), w=w)
        return self.poly((x1, y1), (x1 - c * h - s * h * .75, y1 - s * h + c * h * .75), (x1 - c * h + s * h * .75, y1 - s * h - c * h * .75))


def i(name):
    def d(f):
        c = C()
        f(c)
        ICONS[name] = c.im.resize((S, S), Image.LANCZOS)
        return f
    return d


def house(c, x=32, y=10, w=44, h=44):
    c.poly((x, y), (x + w / 2, y + h * .45), (x - w / 2, y + h * .45)).rect(x - w * .38, y + h * .42, x + w * .38, y + h)


def temple(c):
    c.poly((32, 8), (58, 23), (6, 23)).rect(8, 25, 56, 29)
    for k in range(4):
        c.rect(12 + k * 11.3, 31, 18 + k * 11.3, 48)
    c.rect(7, 50, 57, 56)


def shield(c, x=32, y=6, w=44, h=52, f=255):
    p = [(x - w / 2, y + 4), (x, y), (x + w / 2, y + 4)]
    for k in range(9):
        a = k / 8 * math.pi
        p.append((x + w / 2 * math.cos(a), y + h * .45 + h * .55 * math.sin(a) ** .8))
    c.poly(*p, f=f)


def person(c, x, y, s, f=255):
    c.circ(x, y, 7 * s, f)
    c.poly((x - 12 * s, y + 28 * s), (x - 11 * s, y + 14 * s), (x - 6 * s, y + 9 * s), (x + 6 * s, y + 9 * s), (x + 11 * s, y + 14 * s), (x + 12 * s, y + 28 * s), f=f)


def sword(c, x0, y0, x1, y1, w=6):
    a = math.atan2(y1 - y0, x1 - x0); u, v = math.cos(a), math.sin(a)
    q = lambda l, s: (x0 + u * l - v * s, y0 + v * l + u * s)
    L = math.hypot(x1 - x0, y1 - y0)
    c.poly(q(L * .30, -w / 2), q(L * .88, -w / 2), q(L, 0), q(L * .88, w / 2), q(L * .30, w / 2))
    c.line(q(L * .28, -w * 1.5), q(L * .28, w * 1.5), w=4.5).line(q(2, 0), q(L * .25, 0), w=4.5).circ(*q(1, 0), 4)


def cloud(c, y=26):
    c.circ(22, y + 6, 11).circ(36, y, 14).circ(48, y + 8, 9).rect(12, y + 6, 56, y + 17, 8)


@i("menu")
def f(c): [c.rect(10, 14 + k * 14, 54, 21 + k * 14, 3) for k in range(3)]
@i("close")
def f(c): c.line((15, 15), (49, 49), w=9).line((49, 15), (15, 49), w=9)
@i("check")
def f(c): c.line((11, 34), (26, 49), (53, 16), w=9.5)
@i("rotate")
def f(c): c.arc(32, 33, 19, -30, 250, 7).poly((56, 12), (57, 33), (37, 26))
@i("undo")
def f(c): c.arc(34, 36, 17, -170, 90, 7).poly((6, 34), (20, 14), (32, 36))
@i("gear")
def f(c):
    for k in range(8):
        a = math.radians(k * 45)
        u, v = math.cos(a), math.sin(a)
        c.poly((32 + u * 14 - v * 6, 32 + v * 14 + u * 6), (32 + u * 27 - v * 4, 32 + v * 27 + u * 4), (32 + u * 27 + v * 4, 32 + v * 27 - u * 4), (32 + u * 14 + v * 6, 32 + v * 14 - u * 6))
    c.circ(32, 32, 20).circ(32, 32, 8.5, 0)
@i("save")
def f(c): c.poly((9, 9), (46, 9), (55, 18), (55, 55), (9, 55)).rect(18, 9, 41, 24, 0, 0).rect(30, 11, 37, 22).rect(16, 32, 48, 55, 2, 0).rect(20, 37, 44, 41).rect(20, 45, 44, 49)
@i("load")
def f(c): c.poly((6, 14), (24, 14), (29, 20), (52, 20), (52, 27), (16, 27), (6, 50)).poly((18, 30), (60, 30), (50, 53), (8, 53))
@i("play")
def f(c): c.poly((16, 9), (54, 32), (16, 55))
@i("pause")
def f(c): c.rect(14, 10, 27, 54, 2).rect(37, 10, 50, 54, 2)
@i("speed2")
def f(c): c.poly((8, 12), (33, 32), (8, 52)).poly((32, 12), (57, 32), (32, 52))
@i("speed3")
def f(c): [c.poly((4 + k * 18, 14), (24 + k * 18, 32), (4 + k * 18, 50)) for k in range(3)]
@i("road")
def f(c): c.poly((24, 6), (40, 6), (58, 58), (6, 58)).poly((31, 10), (33, 10), (33.6, 19), (30.4, 19), f=0).poly((30, 26), (34, 26), (35, 37), (29, 37), f=0).poly((28.4, 44), (35.6, 44), (37, 56), (27, 56), f=0)
@i("road_paved")
def f(c):
    for y in range(4):
        for x in range(3):
            o = 9 if y % 2 else 0
            c.rect(max(4, 4 + x * 19 - o + 1), 6 + y * 13.5, min(60, 4 + x * 19 + 17 - o), 17 + y * 13.5, 3)
    [c.rect(52, 6 + y * 13.5, 60, 17 + y * 13.5, 3) for y in (1, 3)]
@i("aqueduct")
def f(c):
    c.rect(3, 9, 61, 17).rect(3, 20, 61, 56)
    for x in (16, 48):
        c.circ(x, 34, 9.5, 0).rect(x - 9.5, 34, x + 9.5, 60, 0, 0)
@i("wall")
def f(c):
    for k in range(4): c.rect(5 + k * 15, 9, 14 + k * 15, 24)
    c.rect(5, 22, 59, 56)
    for y, o in ((30, 0), (39, 9), (48, 0)):
        c.rect(5, y, 59, y + 2.4, 0, 0)
        for x in range(3): c.rect(18 + x * 18 - o, y, 20.4 + x * 18 - o, y + 9, 0, 0)
@i("demolish")
def f(c): c.line((16, 56), (42, 20), w=7).poly((14, 24), (30, 9), (48, 9), (60, 27), (46, 20), (30, 20))
@i("move")
def f(c):
    for a, b in ((32, 5), (32, 59), (5, 32), (59, 32)):
        c.arrow(32, 32, a, b, 6, 12)
@i("upgrade")
def f(c): c.poly((32, 7), (55, 31), (42, 31), (42, 44), (22, 44), (22, 31), (9, 31)).rect(22, 49, 42, 57, 1)
@i("repair")
def f(c): c.line((14, 53), (38, 27), w=8).poly((28, 14), (40, 8), (58, 25), (50, 35), (42, 27), (36, 30), (27, 21))
@i("pipette")
def f(c): c.rect(12, 18, 40, 52, 3).rect(17, 23, 35, 47, 1, 0).rect(24, 8, 54, 42, 3, 0).rect(26, 10, 52, 40, 3).rect(31, 15, 47, 35, 1, 0)
@i("eye")
def f(c):
    c.poly(*[(32 + 27 * math.cos(t / 12 * math.pi), 32 - 17 * math.sin(t / 12 * math.pi)) for t in range(13)], *[(32 - 27 * math.cos(t / 12 * math.pi), 32 + 17 * math.sin(t / 12 * math.pi)) for t in range(13)])
    c.circ(32, 32, 12, 0).circ(32, 32, 7)
@i("cat_infra")
def f(c): c.rect(6, 12, 58, 20).rect(9, 22, 55, 56).circ(32, 38, 12, 0).rect(20, 38, 44, 57, 0, 0)
@i("cat_housing")
def f(c): house(c, 32, 7, 56, 50); c.rect(27, 40, 37, 58, 0, 0)
@i("cat_food")
def f(c):
    c.line((32, 60), (32, 24), w=4)
    c.leaf(32, 24, -90, 19, 6)
    for k in range(3):
        y = 30 + k * 10
        c.leaf(32, y + 6, -42, 18, 5).leaf(32, y + 6, -138, 18, 5)
@i("cat_materials")
def f(c):
    c.line((12, 54), (45, 21), w=6).line((52, 54), (19, 21), w=6)
    c.poly((30, 10), (44, 8), (56, 20), (54, 34), (46, 18)).poly((9, 22), (22, 9), (31, 18), (18, 31))
@i("cat_crafts")
def f(c):
    c.rect(25, 5, 39, 10, 2).rect(28, 9, 36, 18).ell(32, 33, 16, 18).poly((20, 44), (44, 44), (35, 60), (29, 60))
    c.arc(23, 21, 9, 100, 290, 4).arc(41, 21, 9, -110, 80, 4)
@i("cat_public")
def f(c): temple(c)
@i("cat_military")
def f(c):
    shield(c); shield(c, 32, 12, 32, 40, 0); c.circ(32, 31, 6).line((32, 14), (32, 49), w=3).line((18, 31), (46, 31), w=3)
@i("people")
def f(c): person(c, 14, 20, .82); person(c, 50, 20, .82); person(c, 32, 18, 1.42, 0); person(c, 32, 17, 1.18)
@i("person")
def f(c): person(c, 32, 17, 1.4)
@i("trade")
def f(c):
    c.rect(30, 8, 34, 52).rect(20, 52, 44, 57, 2).line((10, 17), (54, 17), w=4).circ(32, 10, 5)
    for x in (12, 52):
        c.line((x, 18), (x - 8, 36), w=2.4).line((x, 18), (x + 8, 36), w=2.4).poly((x - 11, 36), (x + 11, 36), (x + 6, 44), (x - 6, 44))
@i("research")
def f(c): c.rect(14, 10, 48, 50, 0).rect(8, 6, 54, 15, 4).rect(12, 48, 58, 58, 4).rect(20, 21, 42, 24, 0, 0).rect(20, 29, 42, 32, 0, 0).rect(20, 37, 35, 40, 0, 0)
@i("diplomacy")
def f(c):
    for s in (-1, 1):
        for k in range(7):
            a = math.radians(-62 + k * 24)
            c.leaf(32 + s * 20 * math.cos(a), 32 + 20 * math.sin(a), (math.degrees(a) - 62) if s > 0 else (180 - math.degrees(a) + 62), 14, 4.2)
    c.circ(32, 54, 4).star(32, 31, 10)
@i("military")
def f(c): sword(c, 9, 55, 54, 10); sword(c, 55, 55, 10, 10)
@i("stats")
def f(c): c.rect(8, 36, 18, 54, 1).rect(23, 25, 33, 54, 1).rect(38, 30, 48, 54, 1).line((7, 26), (24, 14), (38, 19), (56, 6), w=4)
@i("goal")
def f(c): c.rect(14, 6, 19, 60, 2).poly((19, 9), (54, 9), (45, 22), (54, 36), (19, 36))
@i("bell")
def f(c): c.circ(32, 10, 5).poly((12, 46), (17, 40), (18, 26), (24, 15), (40, 15), (46, 26), (47, 40), (52, 46)).circ(32, 51, 6)
@i("happy")
def f(c): c.circ(32, 32, 26).circ(23, 26, 4, 0).circ(41, 26, 4, 0).arc(32, 32, 14, 20, 160, 4.5, 0)
@i("neutral")
def f(c): c.circ(32, 32, 26).circ(23, 26, 4, 0).circ(41, 26, 4, 0).line((22, 42), (42, 42), w=4.5, f=0)
@i("sad")
def f(c): c.circ(32, 32, 26).circ(23, 26, 4, 0).circ(41, 26, 4, 0).arc(32, 53, 14, 220, 320, 4.5, 0)
@i("star")
def f(c): c.star(32, 34, 28)
@i("clock")
def f(c): c.ring(32, 32, 26, 6).line((32, 32), (32, 16), w=4.5).line((32, 32), (43, 38), w=4.5)
@i("sun")
def f(c):
    c.circ(32, 32, 13)
    for k in range(8):
        a = math.radians(k * 45)
        c.line((32 + 19 * math.cos(a), 32 + 19 * math.sin(a)), (32 + 27 * math.cos(a), 32 + 27 * math.sin(a)), w=5)
@i("moon")
def f(c): c.circ(30, 32, 24).circ(41, 25, 20, 0)
@i("cloud")
def f(c): cloud(c)
@i("rain")
def f(c): cloud(c, 17); [c.line((19 + k * 13, 41), (14 + k * 13, 55), w=4.5) for k in range(3)]
@i("snow")
def f(c): cloud(c, 17); [c.star(18 + k * 14, 50, 6.5, 2.4, 6) for k in range(3)]
@i("storm")
def f(c): cloud(c, 17); c.poly((34, 30), (22, 48), (31, 47), (26, 61), (44, 41), (34, 42), (41, 30))
@i("fog")
def f(c): [c.rect(8 + (k % 2) * 6, 13 + k * 10, 50 + (k % 2) * 6, 18 + k * 10, 2.5) for k in range(4)]
@i("spring")
def f(c): [c.ell(32 + 13 * math.cos(math.radians(k * 72 - 90)), 28 + 13 * math.sin(math.radians(k * 72 - 90)), 9, 9) for k in range(5)]; c.circ(32, 28, 5.5, 0); c.line((32, 48), (32, 60), w=4)
@i("summer")
def f(c): ICONS["sun"]; c.circ(32, 32, 12); [c.poly((32 + 28 * math.cos(math.radians(a)), 32 + 28 * math.sin(math.radians(a))), (32 + 16 * math.cos(math.radians(a - 13)), 32 + 16 * math.sin(math.radians(a - 13))), (32 + 16 * math.cos(math.radians(a + 13)), 32 + 16 * math.sin(math.radians(a + 13)))) for a in range(0, 360, 45)]
@i("autumn")
def f(c): c.leaf(12, 52, -45, 58, 19); c.line((8, 56), (46, 18), w=2.6, f=0).line((26, 38), (26, 24), w=2.2, f=0).line((26, 38), (40, 38), w=2.2, f=0); c.line((6, 58), (16, 48), w=4)
@i("winter")
def f(c):
    for k in range(6):
        a = math.radians(k * 60 - 90); u, v = math.cos(a), math.sin(a)
        c.line((32, 32), (32 + 26 * u, 32 + 26 * v), w=4)
        for s in (-1, 1):
            b = a + s * .75
            c.line((32 + 16 * u, 32 + 16 * v), (32 + 16 * u + 9 * math.cos(b), 32 + 16 * v + 9 * math.sin(b)), w=3.4)
@i("anchor")
def f(c): c.ring(32, 12, 8, 4).rect(29.5, 19, 34.5, 54).rect(20, 24, 44, 29, 2).arc(32, 34, 21, 15, 165, 5.5).poly((6, 32), (18, 36), (8, 46)).poly((58, 32), (46, 36), (56, 46))
@i("ship")
def f(c): c.poly((6, 40), (58, 40), (50, 54), (14, 54)).rect(30, 6, 34, 40).poly((36, 9), (54, 34), (36, 34)).poly((28, 12), (28, 34), (12, 34))
@i("water")
def f(c): c.circ(32, 40, 18).poly((32, 5), (47, 31), (17, 31)).arc(32, 40, 11, 95, 165, 4, 0)
@i("fire")
def f(c): c.poly((32, 4), (44, 20), (50, 34), (47, 48), (38, 58), (26, 58), (16, 49), (13, 36), (20, 24), (24, 32), (30, 22)).poly((33, 32), (40, 43), (37, 53), (28, 53), (24, 45), (29, 41), f=0)
@i("skull")
def f(c): c.circ(32, 27, 21).rect(21, 40, 43, 56, 3).circ(24, 27, 6, 0).circ(40, 27, 6, 0).poly((32, 33), (36, 41), (28, 41), f=0); [c.rect(26 + k * 5, 47, 28 + k * 5, 57, 0, 0) for k in range(3)]
@i("beauty")
def f(c): [c.leaf(32, 34, k * 60 - 90, 25, 8.5) for k in range(6)]; c.circ(32, 34, 7, 0).circ(32, 34, 4.5)
@i("work")
def f(c): c.line((14, 54), (36, 30), w=7).poly((26, 20), (42, 8), (56, 22), (44, 38))
@i("store")
def f(c): c.rect(6, 28, 31, 53, 2).rect(34, 28, 59, 53, 2).rect(20, 4, 45, 26, 2); [c.rect(x, y, x + 25, y + 2.6, 0, 0) for x, y in ((6, 36), (34, 36), (20, 11))]
@i("left")
def f(c): c.line((40, 12), (20, 32), (40, 52), w=8.5)
@i("right")
def f(c): c.line((24, 12), (44, 32), (24, 52), w=8.5)
@i("up")
def f(c): c.line((12, 41), (32, 21), (52, 41), w=8.5)
@i("down")
def f(c): c.line((12, 23), (32, 43), (52, 23), w=8.5)
@i("plus")
def f(c): c.rect(27.5, 11, 36.5, 53, 2).rect(11, 27.5, 53, 36.5, 2)
@i("minus")
def f(c): c.rect(11, 27.5, 53, 36.5, 2)
@i("lock")
def f(c): c.arc(32, 26, 13, 180, 360, 6.5).rect(18, 24, 25, 32).rect(39, 24, 46, 32).rect(12, 30, 52, 57, 4).circ(32, 41, 5, 0).rect(30, 42, 34, 51, 0, 0)
@i("info")
def f(c): c.circ(32, 32, 26).circ(32, 18, 4.6, 0).rect(28, 27, 36, 48, 1, 0)
@i("zoom")
def f(c): c.ring(26, 26, 19, 6).line((41, 41), (55, 55), w=8)
@i("home")
def f(c): house(c, 32, 8, 52, 48); c.rect(27, 38, 37, 57, 0, 0)
@i("target")
def f(c): c.ring(32, 32, 23, 5).circ(32, 32, 6); [c.rect(*r) for r in ((30, 3, 34, 18), (30, 46, 34, 61), (3, 30, 18, 34), (46, 30, 61, 34))]
@i("stop")
def f(c): c.poly(*[(32 + 27 * math.cos(math.radians(22.5 + k * 45)), 32 + 27 * math.sin(math.radians(22.5 + k * 45))) for k in range(8)]).rect(16, 28, 48, 36, 1, 0)
@i("merge")
def f(c): c.arrow(6, 32, 28, 32, 6, 13).arrow(58, 32, 36, 32, 6, 13).rect(6, 10, 26, 15, 2).rect(38, 10, 58, 15, 2).rect(6, 49, 26, 54, 2).rect(38, 49, 58, 54, 2)
@i("disband")
def f(c): person(c, 26, 17, 1.25); c.line((40, 40), (58, 58), w=6).line((58, 40), (40, 58), w=6)
@i("heart")
def f(c): c.circ(21, 23, 13.5).circ(43, 23, 13.5).poly((9, 29), (55, 29), (32, 57)).poly((9.4, 29), (21, 12), (43, 12), (54.6, 29), (32, 40))
@i("bow")
def f(c): c.arc(20, 32, 26, -62, 62, 5).line((32, 9), (32, 55), w=2.2).line((10, 32), (50, 32), w=3.4).poly((58, 32), (47, 26), (47, 38))
@i("horse")
def f(c): c.poly((14, 58), (18, 36), (12, 34), (8, 28), (22, 12), (26, 5), (32, 12), (46, 20), (54, 36), (54, 58), (34, 58), (36, 44), (30, 34), (24, 32)).circ(24, 20, 2.4, 0)
@i("chat")
def f(c): c.rect(6, 9, 58, 45, 8).poly((16, 42), (32, 42), (16, 58)); [c.circ(20 + k * 12, 27, 3.6, 0) for k in range(3)]
@i("globe")
def f(c): c.ring(32, 32, 26, 4.4).rect(8, 30, 56, 34).rect(30, 8, 34, 56); c.d.ellipse((20 * K, 7 * K, 44 * K, 57 * K), outline=255, width=int(4 * K))
@i("music")
def f(c): c.circ(18, 48, 9).circ(46, 42, 9).rect(23, 12, 27.5, 48).rect(50.5, 6, 55, 42).poly((23, 12), (55, 5), (55, 16), (23, 23))
@i("sound")
def f(c): c.poly((6, 24), (17, 24), (33, 10), (33, 54), (17, 40), (6, 40)).arc(34, 32, 12, -45, 45, 5).arc(34, 32, 22, -45, 45, 5)
@i("monitor")
def f(c): c.rect(5, 9, 59, 46, 4).rect(11, 15, 53, 40, 1, 0).rect(26, 46, 38, 53).rect(18, 52, 46, 57, 2).poly((14, 38), (26, 24), (34, 32), (41, 26), (50, 38))
@i("mouse")
def f(c): c.rect(16, 6, 48, 58, 16).rect(30.5, 7, 33.5, 28, 0, 0).rect(17, 26, 47, 29, 0, 0).rect(29, 12, 35, 22, 3)
@i("crown")
def f(c): c.poly((8, 18), (20, 32), (32, 10), (44, 32), (56, 18), (51, 48), (13, 48)).rect(13, 50, 51, 56, 1).circ(8, 16, 4).circ(32, 8, 4).circ(56, 16, 4)
@i("hand")
def f(c): c.rect(24, 6, 32, 38, 4).rect(33, 16, 40, 40, 3.5).rect(41, 20, 48, 42, 3.5).poly((24, 34), (24, 44), (13, 33), (8, 38), (24, 58), (46, 58), (50, 46), (50, 32), (24, 30))
@i("edit")
def f(c): c.poly((8, 56), (11, 42), (42, 11), (53, 22), (22, 53)).line((37, 16), (48, 27), w=3, f=0).line((13, 42), (22, 51), w=2.6, f=0)
@i("gift")
def f(c): c.rect(8, 22, 56, 32, 1).rect(12, 34, 52, 57, 1).rect(29, 22, 35, 57, 0, 0).arc(23, 15, 7, 60, 330, 4.5).arc(41, 15, 7, 210, 480, 4.5)
@i("help")
def f(c): c.circ(32, 32, 26).arc(32, 25, 9, 180, 400, 6, 0).line((37, 32), (32, 37), (32, 41), w=6, f=0).circ(32, 49, 3.6, 0)
@i("exit")
def f(c): c.rect(10, 6, 40, 58, 2).rect(16, 12, 34, 52, 0, 0).poly((16, 12), (30, 18), (30, 58), (16, 52)).arrow(36, 32, 60, 32, 6, 14)
@i("list")
def f(c): [(c.circ(13, 15 + k * 17, 4.5), c.rect(23, 11.5 + k * 17, 55, 18.5 + k * 17, 2)) for k in range(3)]
@i("wreath")
def f(c):
    for s in (-1, 1):
        for k in range(8):
            a = math.radians(-66 + k * 21)
            c.leaf(32 + s * 21 * math.cos(a), 32 + 21 * math.sin(a), (math.degrees(a) - 60) if s > 0 else (240 - math.degrees(a)), 15, 4.6)
@i("eagle")
def f(c):
    c.circ(32, 13, 6).poly((37, 11), (44, 14), (36, 17))
    for s in (-1, 1):
        for k in range(5):
            a = math.radians(-30 + k * 21)
            L = 28 - k * 2.4
            c.leaf(32 + s * 4, 24 + k * 2.2, math.degrees(a) if s > 0 else 180 - math.degrees(a), L, 4.4)
    c.ell(32, 32, 8, 14).poly((24, 42), (40, 42), (44, 58), (32, 53), (20, 58))
@i("ram")
def f(c): c.rect(4, 26, 46, 38, 2).poly((46, 22), (60, 32), (46, 42)).circ(14, 50, 7).circ(38, 50, 7).line((8, 14), (40, 14), w=4).line((12, 14), (12, 28), w=4).line((36, 14), (36, 28), w=4)


names = list(ICONS)
cols = 12
rows = math.ceil(len(names) / cols)
P = S + 4
atlas = Image.new("LA", (cols * P, rows * P), (255, 0))
for k, n in enumerate(names):
    im = Image.new("L", (S, S), 255)
    atlas.paste(Image.merge("LA", (im, ICONS[n])), ((k % cols) * P + 2, (k // cols) * P + 2))
os.makedirs(OUT, exist_ok=True)
atlas.convert("RGBA").save(os.path.join(OUT, "symbols.png"), optimize=True)
json.dump({"size": [S, S], "pitch": [P, P], "off": 2, "cols": cols, "names": names}, open(os.path.join(OUT, "symbols.json"), "w"))
print(len(names), "Symbole", atlas.size)
