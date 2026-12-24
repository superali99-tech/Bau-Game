"""Rahmen, Tafeln und Knoepfe der Oberflaeche -> assets/ui/frames.png + frames.json

Gezeichnet wird mit Abstandsfeldern; Masse in Oberflaecheneinheiten, die Textur
hat doppelte Aufloesung (PX). Raender (m) sind die nicht gestreckten Bereiche.
"""
import json
import os

import numpy as np
from PIL import Image

PX, SS = 2, 4
Q = PX * SS
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "ui")
rng = np.random.default_rng(5)
R = {}


def hexc(s, a=1.0):
    return np.array([int(s[i:i + 2], 16) / 255 for i in (0, 2, 4)] + [a])


GOLD_HI, GOLD, GOLD_LO = hexc("fff0b8"), hexc("dcb25a"), hexc("7a5220")
BG_T, BG_B = hexc("2b211b"), hexc("130e0b")


class F:
    """Leinwand w x h Einheiten mit vormultiplizierter Farbe."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        y, x = np.mgrid[0:h * Q, 0:w * Q]
        self.x, self.y = (x + .5) / Q, (y + .5) / Q
        self.c = np.zeros((h * Q, w * Q, 4))

    def over(self, rgb, a):
        a = np.clip(a, 0, 1)[..., None]
        s = np.concatenate([np.broadcast_to(rgb, self.c.shape[:2] + (3,)) * a, a], -1)
        self.c = s + self.c * (1 - a)

    def rect(self, i=0.0, r=6.0, box=None):
        x0, y0, x1, y1 = box or (0, 0, self.w, self.h)
        cx, cy, hw, hh = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2 - i, (y1 - y0) / 2 - i
        r = max(0.0, min(r - i * .5, hw, hh))
        qx, qy = np.abs(self.x - cx) - hw + r, np.abs(self.y - cy) - hh + r
        return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r

    def notch(self, i=0.0, r=12.0, o=0.0):
        """Tafel mit eingezogenen runden Ecken."""
        d = self.rect(i, 0)
        px = np.minimum(self.x - o, self.w - o - self.x)
        py = np.minimum(self.y - o, self.h - o - self.y)
        return np.maximum(d, r + i * .55 - np.hypot(px, py))

    def ansata(self, i=0.0, a=16.0, g=5.0):
        """Tabula ansata: Schrifttafel mit Schwalbenschwanz-Griffen."""
        body = np.maximum(np.maximum(a + i - self.x, self.x - (self.w - a - i)), np.maximum(i - self.y, self.y - (self.h - i)))
        px = np.minimum(self.x, self.w - self.x)
        cy = np.abs(self.y - self.h / 2)
        # Griff: aussen breit, zur Tafel hin schmal
        t = np.clip((a + 1 - px) / a, 0, 1)
        half = g + (self.h / 2 - g - 1) * t
        hand = np.maximum(cy - half + i * 1.05, np.maximum(i * 1.6 + 1 - px, px - a - i - 1))
        return np.minimum(body, hand * .92)

    def fill(self, d, top, bot, k=1.0, grain=0.0):
        t = (self.y / self.h)[..., None]
        col = top[:3] * (1 - t) + bot[:3] * t
        if grain:
            n = rng.normal(0, grain, (self.h * PX, self.w * PX)).repeat(SS, 0).repeat(SS, 1)
            col = col + n[..., None]
        al = (top[3] * (1 - t) + bot[3] * t)[..., 0] * k
        self.over(np.clip(col, 0, 1), np.clip(.5 - d * Q * .5, 0, 1) * al)
        return self

    def metal(self, d, w, k=1.0, tone=GOLD, hi=GOLD_HI, lo=GOLD_LO):
        """Metallband der Breite w um die Linie d=0."""
        gy, gx = np.gradient(d)
        n = np.hypot(gx, gy) + 1e-9
        e = np.clip(d / (w / 2), -1, 1)
        nx, ny = gx / n * e, gy / n * e
        l = np.clip(.52 - .62 * ny - .34 * nx + .10 * np.sin(self.x * .21 + self.y * .13), 0, 1)[..., None]
        col = np.where(l < .5, lo[:3] * (1 - l * 2) + tone[:3] * l * 2, tone[:3] * (2 - l * 2) + hi[:3] * (l * 2 - 1))
        self.over(col, np.clip((w / 2 - np.abs(d)) * Q * .8 + .5, 0, 1) * k)
        return self

    def glow(self, d, w, col, k=1.0, inside=True):
        v = np.exp(-np.abs(d) / w) * (d < 0 if inside else d >= 0)
        self.over(col[:3], v * k)
        return self

    def dot(self, x, y, r, k=1.0, col=None):
        d = np.hypot(self.x - x, self.y - y) - r
        l = np.clip(.62 - ((self.y - y) * .55 + (self.x - x) * .35) / r, 0, 1)[..., None]
        c = GOLD_LO[:3] * (1 - l) + GOLD_HI[:3] * l if col is None else col[:3] * (.5 + .7 * l)
        self.over(np.clip(c, 0, 1), np.clip(.5 - d * Q * .5, 0, 1) * k)
        return self

    def image(self):
        h, w = self.h * PX, self.w * PX
        c = self.c.reshape(h, SS, w, SS, 4).mean((1, 3))
        a = np.maximum(c[..., 3:], 1e-6)
        o = np.concatenate([c[..., :3] / a, c[..., 3:]], -1)
        # Farbe in durchsichtige Bereiche ausdehnen (keine dunklen Saeume)
        return Image.fromarray((np.clip(o, 0, 1) * 255 + .5).astype(np.uint8), "RGBA")


def reg(name, f, m):
    R[name] = (f.image(), m if isinstance(m, (list, tuple)) else [m] * 4)


# ------------------------------------------------------------------ Tafeln
f = F(96, 96)
d = f.notch(3, 13)
f.glow(d, 3.2, hexc("000000"), .55, False)
f.fill(d, hexc("2a201a", .93), hexc("120d0a", .95), grain=.006)
f.glow(d, 9, hexc("000000"), .40)
f.metal(f.notch(4.4, 13), 2.6)
f.metal(f.notch(9.2, 13), .9, .55)
for x in (8.2, 87.8):
    for y in (8.2, 87.8):
        f.dot(x, y, 3.1)
reg("panel", f, 30)

f = F(64, 64)
d = f.rect(2, 7)
f.glow(d, 2.4, hexc("000000"), .5, False)
f.fill(d, hexc("271e18", .88), hexc("130e0b", .90), grain=.005)
f.metal(f.rect(3, 7), 1.5, .95)
reg("box", f, 14)

f = F(48, 48)
d = f.rect(1, 5)
f.fill(d, hexc("0a0705", .62), hexc("1a1410", .56))
f.glow(d, 4, hexc("000000"), .5)
f.metal(f.rect(1.4, 5), .9, .42)
reg("slot", f, 10)

f = F(48, 64)
f.fill(f.rect(0, 0, (0, 0, 48, 58)), hexc("30251e", .95), hexc("150f0c", .93), grain=.005)
f.metal(f.y - 58.6, 2.4)
f.metal(f.y - 54.2, .8, .5)
f.over(np.zeros(3), np.exp(-(f.y - 60) / 1.6) * (f.y > 60) * .5)
reg("topbar", f, [4, 6, 4, 14])

f = F(64, 48)
f.fill(-(f.y - 6), hexc("2b211a", .95), hexc("130e0b", .96), grain=.005)
f.metal(f.y - 6, 2.4)
f.metal(f.y - 10.4, .8, .5)
reg("bottombar", f, [4, 14, 4, 4])

# Titeltafel
f = F(120, 48)
d = f.ansata(2.5, 20, 6)
f.glow(d, 2.6, hexc("000000"), .5, False)
f.fill(d, hexc("8a1f18"), hexc("4d0d0b"), grain=.008)
f.glow(d, 5, hexc("1a0303"), .55)
f.metal(f.ansata(3.6, 20, 6), 2.3)
f.metal(f.rect(0, 0, (28, 8, 92, 40)), .8, .6)
for x in (13, 107):
    f.dot(x, 24, 2.7)
reg("title", f, [38, 20, 38, 20])


# ------------------------------------------------------------------ Knoepfe
def button(name, top, bot, gold=.85, glow=None, w=1.7, shift=0.0, tone=GOLD, hi=GOLD_HI):
    f = F(56, 56)
    d = f.rect(2, 7)
    f.glow(d, 1.8, hexc("000000"), .5, False)
    f.fill(d, top, bot, grain=.005)
    if shift:
        f.glow(d, 5, hexc("000000"), .6)
    else:
        f.over(np.ones(3), np.clip(1 - np.abs(f.y - 5.2) / 1.0, 0, 1) * .10 * (f.rect(5, 6) < 0))
    if glow is not None:
        f.glow(d, 8, glow, .55)
    f.metal(f.rect(3, 7), w, gold, tone, hi)
    reg(name, f, 14)


button("btn", hexc("43342a", .95), hexc("231a14", .95), .8)
button("btn_hover", hexc("5a4534", .97), hexc("30231a", .97), 1.0, GOLD)
button("btn_press", hexc("1d1510", .97), hexc("33271e", .97), .95, None, 1.7, 1)
button("btn_on", hexc("8f2119", .97), hexc("5a120e", .97), 1.0, hexc("ff9a5a"))
button("btn_off", hexc("2a2420", .70), hexc("1c1815", .70), .28)
button("red", hexc("a1291f"), hexc("641410"), 1.0)
button("red_hover", hexc("c23a2a"), hexc("7d1c15"), 1.0, hexc("ffb070"))
button("red_press", hexc("5a110d"), hexc("8a221a"), 1.0, None, 1.7, 1)
button("green", hexc("4c7a2c"), hexc("2a4a18"), 1.0)
button("green_hover", hexc("64983c"), hexc("375d20"), 1.0, hexc("d8ff9a"))
button("green_press", hexc("27451a"), hexc("3f6a26"), 1.0, None, 1.7, 1)


def card(name, top, bot, gold, glow=None, w=1.3):
    f = F(56, 56)
    d = f.rect(1.5, 5)
    f.fill(d, top, bot, grain=.004)
    if glow is not None:
        f.glow(d, 7, glow, .6)
    f.metal(f.rect(2.2, 5), w, gold)
    reg(name, f, 12)


card("card", hexc("352a22", .90), hexc("1a130f", .92), .45)
card("card_hover", hexc("4d3c2e", .95), hexc("271d16", .95), .95, GOLD)
card("card_on", hexc("7d2018", .95), hexc("43100c", .95), 1.0, hexc("ffb060"), 1.9)
card("card_off", hexc("211c19", .78), hexc("171310", .78), .18)


def plate(name, top, bot, gold, glow=None):
    """Hauptmenue-Schaltflaeche als Tabula ansata."""
    f = F(130, 56)
    d = f.ansata(3, 24, 7)
    f.glow(d, 3, hexc("000000"), .45, False)
    f.fill(d, top, bot, grain=.005)
    if glow is not None:
        f.glow(d, 9, glow, .5)
    f.metal(f.ansata(4.2, 24, 7), 2.0, gold)
    f.metal(f.rect(0, 0, (31, 9, 99, 47)), .8, gold * .55)
    for x in (15.5, 114.5):
        f.dot(x, 28, 2.9, gold)
    reg(name, f, [44, 22, 44, 22])


plate("plate", hexc("2b211a", .80), hexc("120d0a", .84), .85)
plate("plate_hover", hexc("93241b", .93), hexc("54110d", .93), 1.0, hexc("ff9d5a"))
plate("plate_press", hexc("4a0f0b", .96), hexc("76190f", .96), 1.0)
plate("plate_off", hexc("241e1a", .58), hexc("171210", .60), .25)


def rnd(name, top, bot, gold=1.0, glow=None):
    f = F(72, 72)
    d = np.hypot(f.x - 36, f.y - 36) - 32
    f.glow(d, 2.4, hexc("000000"), .5, False)
    f.fill(d, top, bot, grain=.004)
    if glow is not None:
        f.glow(d, 8, glow, .55)
    f.metal(d + 1.6, 2.6, gold)
    f.metal(d + 6, .8, gold * .5)
    reg(name, f, 0)


rnd("round", hexc("46362a", .95), hexc("1f1712", .95))
rnd("round_hover", hexc("604a37", .97), hexc("30231a", .97), 1.0, GOLD)
rnd("round_on", hexc("9c281d", .97), hexc("5a120e", .97), 1.0, hexc("ff9a5a"))
rnd("round_green", hexc("5a9434", .97), hexc("2b5218", .97))
rnd("round_red", hexc("b23224", .97), hexc("641410", .97))
rnd("round_off", hexc("2a2420", .70), hexc("1c1815", .70), .3)

# Reiter
for nm, a, b, g in (("tab", hexc("30261f", .88), hexc("1b1410", .88), .45), ("tab_on", hexc("8a2219", .96), hexc("4a0f0c", .96), 1.0)):
    f = F(56, 48)
    d = f.rect(1.5, 6, (0, 0, 56, 60))
    f.fill(d, a, b, grain=.004)
    f.metal(f.rect(2.2, 6, (0, 0, 56, 60)), 1.4, g)
    if nm == "tab_on":
        f.metal(f.y - 46.6, 1.8)
    reg(nm, f, [12, 12, 12, 6])

# Balken, Regler
f = F(24, 16); f.fill(f.rect(1, 4), hexc("060403", .85), hexc("1c1511", .85)); f.metal(f.rect(1.2, 4), .8, .5); reg("bar", f, 6)
f = F(24, 16); f.fill(f.rect(2.6, 3), hexc("ffffff"), hexc("a8a8a8")); f.over(np.ones(3), np.clip(1 - np.abs(f.y - 5) / 1.2, 0, 1) * .35 * (f.rect(3.4, 3) < 0)); reg("bar_fill", f, 6)
f = F(28, 28); d = np.hypot(f.x - 14, f.y - 14) - 11.5; f.glow(d, 1.6, hexc("000000"), .5, False); f.fill(d, GOLD, GOLD_LO); f.metal(d + 1.2, 2.0); f.dot(14, 14, 3.6, 1.0, hexc("8a1f18")); reg("knob", f, 0)
for nm, on in (("check", 0), ("check_on", 1)):
    f = F(30, 30)
    f.fill(f.rect(2, 4), hexc("0a0705", .8), hexc("1c1511", .8)); f.metal(f.rect(2.8, 4), 1.5, .9)
    if on:
        def seg(ax, ay, bx, by):
            t = np.clip(((f.x - ax) * (bx - ax) + (f.y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2), 0, 1)
            return np.hypot(f.x - ax - t * (bx - ax), f.y - ay - t * (by - ay))
        d = np.minimum(seg(8, 15.5, 13, 20.5), seg(13, 20.5, 22.5, 9)) - 1.9
        f.over(hexc("ffe08a")[:3], np.clip(.5 - d * Q * .5, 0, 1))
    reg(nm, f, 0)
f = F(12, 24); f.fill(f.rect(2, 4), hexc("caa055", .85), hexc("7a5a2c", .85)); reg("grab", f, 5)

# Hinweis
f = F(48, 48); d = f.rect(2, 4); f.glow(d, 2.4, hexc("000000"), .5, False); f.fill(d, hexc("1e1712", .97), hexc("120d0a", .97)); f.metal(f.rect(2.6, 4), 1.1, .9); reg("tip", f, 10)

# Meldung mit Farbstreifen links (weiss, wird eingefaerbt)
f = F(48, 48); d = f.rect(1, 4); f.fill(d, hexc("241b15", .90), hexc("14100c", .90)); f.metal(f.rect(1.4, 4), .9, .5); reg("note", f, 10)

# Leuchtrahmen fuer Hervorhebungen (weiss, wird eingefaerbt)
f = F(64, 64); d = f.rect(9, 8); f.glow(d, 4.0, hexc("ffffff"), .85, False); f.glow(d, 2.5, hexc("ffffff"), .9); reg("halo", f, 22)

# Trennleiste mit Raute
f = F(120, 14)
t = np.abs(f.x - 60) / 60
f.over(GOLD[:3], np.clip((.55 - np.abs(f.y - 7)) * Q * .8 + .5, 0, 1) * np.clip(1.05 - t, 0, 1) * (t > .10))
d = np.abs(f.x - 60) + np.abs(f.y - 7) - 4.6
f.metal(d, 1.4); f.dot(60, 7, 1.5)
for x in (51.5, 68.5):
    f.dot(x, 7, 1.2)
reg("rule", f, [0, 0, 0, 0])

# Maeanderband (kachelbar, 24 Einheiten je Schleife)
f = F(24, 14)
p = np.array([[0, 12], [0, 2], [18, 2], [18, 9], [8, 9], [8, 6], [12, 6]], float) + [2, 0]
d = np.full(f.x.shape, 1e9)
seq = [(0, 12, 3, 12), (3, 12, 3, 2), (3, 2, 21, 2), (21, 2, 21, 9), (21, 9, 9, 9), (9, 9, 9, 5.6), (9, 5.6, 15, 5.6), (21, 2, 24, 2), (24, 2, 24, 2)]
seq = [(3, 12, 3, 2), (3, 2, 20, 2), (20, 2, 20, 9), (20, 9, 9, 9), (9, 9, 9, 5.6), (9, 5.6, 14.5, 5.6), (0, 12, 24, 12)]
for x0, y0, x1, y1 in seq:
    L = max((x1 - x0) ** 2 + (y1 - y0) ** 2, 1e-6)
    s = np.clip(((f.x - x0) * (x1 - x0) + (f.y - y0) * (y1 - y0)) / L, 0, 1)
    d = np.minimum(d, np.maximum(np.abs(f.x - x0 - s * (x1 - x0)), np.abs(f.y - y0 - s * (y1 - y0))))
f.over(GOLD[:3], np.clip((.85 - d) * Q * .7 + .5, 0, 1) * .9)
reg("meander", f, [0, 0, 0, 0])

# weicher Schatten / Verlauf
f = F(32, 32); f.fill(f.rect(0, 0), hexc("ffffff"), hexc("ffffff")); reg("white", f, 4)
f = F(64, 64); r = np.hypot(f.x - 32, f.y - 32) / 32; f.over(np.zeros(3), np.clip(1 - r, 0, 1) ** 1.5); reg("shade", f, 0)

# ------------------------------------------------------------------ Atlas
W = 1024
x = y = rowh = 0
pos = {}
for n in sorted(R, key=lambda k: -R[k][0].size[1]):
    w, h = R[n][0].size
    if x + w + 8 > W:
        x, y, rowh = 0, y + rowh + 8, 0
    pos[n] = (x + 4, y + 4)
    x += w + 8
    rowh = max(rowh, h)
at = Image.new("RGBA", (W, y + rowh + 8), (0, 0, 0, 0))
meta = {}
for n, (px, py) in pos.items():
    im, m = R[n]
    w, h = im.size
    a = np.asarray(im)
    pad = Image.fromarray(np.pad(a, ((3, 3), (3, 3), (0, 0)), "edge"), "RGBA")   # Rand gegen Ausbluten
    at.paste(pad, (px - 3, py - 3))
    meta[n] = [px, py, w, h] + [int(v * PX) for v in m]
os.makedirs(OUT, exist_ok=True)
at.save(os.path.join(OUT, "frames.png"), optimize=True)
json.dump({"scale": 1 / PX, "r": meta}, open(os.path.join(OUT, "frames.json"), "w"))
print(len(meta), "Rahmen", at.size)
