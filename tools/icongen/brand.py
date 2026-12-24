#!/usr/bin/env python3
"""Setzt aus dem gerenderten Emblem (emblem.py) App-Symbole und Startbild zusammen.

Aufruf: python brand.py emblem.png [spielbild.png]     (das Spielbild wird zum Ladebild)
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy.ndimage import gaussian_filter

HERE = os.path.dirname(os.path.abspath(__file__))
UI = os.path.join(HERE, "..", "..", "assets", "ui")
FONT = os.path.join(HERE, "..", "..", "assets", "fonts", "Cinzel-%s.ttf")
EMB = Image.open(sys.argv[1]).convert("RGBA")


def ground(n):
    """Porphyrrot: heller Schein oben, dunkler Rand, feine Koernung."""
    y, x = np.mgrid[0:n, 0:n] / n * 2 - 1
    r = np.hypot(x, y + .18)
    k = np.clip(1 - r / 1.45, 0, 1)[..., None] ** 1.25
    c = np.array([44, 7, 10]) * (1 - k) + np.array([156, 34, 28]) * k
    g = gaussian_filter(np.random.default_rng(3).normal(0, 1, (n, n)), n / 700)
    c = c * (1 + g[..., None] * .10)
    return Image.fromarray(np.clip(c, 0, 255).astype(np.uint8)).convert("RGBA")


def place(base, size, cy=0.0, glow=0.0):
    """Emblem mittig mit weichem Schatten auf base legen."""
    n = base.width
    e = EMB.resize((size, size), Image.LANCZOS)
    x, y = (n - size) // 2, (base.height - size) // 2 + int(cy * base.height)
    a = Image.new("L", base.size, 0)
    a.paste(e.getchannel("A"), (x, y + int(size * .022)))
    sh = Image.new("RGBA", base.size, (18, 2, 3, 255))
    sh.putalpha(a.filter(ImageFilter.GaussianBlur(size * .020)).point(lambda v: int(v * .80)))
    base = Image.alpha_composite(base, sh)
    lay = Image.new("RGBA", base.size, (0, 0, 0, 0))
    lay.paste(e, (x, y))
    return Image.alpha_composite(base, lay)


def rounded(im, r, rim=0):
    n = im.width
    s = 4
    m = Image.new("L", (n * s, n * s), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, n * s - 1, n * s - 1), r * s, fill=255)
    m = m.resize((n, n), Image.LANCZOS)
    if rim:
        g = Image.new("L", (n * s, n * s), 0)
        d = ImageDraw.Draw(g)
        d.rounded_rectangle((0, 0, n * s - 1, n * s - 1), r * s, fill=255)
        d.rounded_rectangle((rim * s, rim * s, n * s - 1 - rim * s, n * s - 1 - rim * s), (r - rim) * s, fill=0)
        y = np.linspace(0, 1, n)[:, None]
        t = (.5 + .5 * np.cos((y + np.linspace(0, .6, n)[None]) * 7.0))[..., None]
        c = np.array([122, 74, 22]) * (1 - t) + np.array([255, 214, 120]) * t
        gold = Image.fromarray(c.astype(np.uint8)).convert("RGBA")
        gold.putalpha(g.resize((n, n), Image.LANCZOS))
        im = Image.alpha_composite(im, gold)
    im.putalpha(m)
    return im


def gold_text(im, xy, text, size, weight="Bold", track=0, top=(255, 232, 160), bot=(176, 112, 38)):
    f = ImageFont.truetype(FONT % weight, size)
    w = sum(f.getlength(c) for c in text) + track * (len(text) - 1)
    x = xy[0] - w / 2
    m = Image.new("L", im.size, 0)
    d = ImageDraw.Draw(m)
    for c in text:
        d.text((x, xy[1]), c, font=f, fill=255)
        x += f.getlength(c) + track
    b = m.getbbox()
    t = np.clip((np.arange(im.height) - b[1]) / (b[3] - b[1]), 0, 1)[:, None, None]
    k = np.where(t < .5, t * 2, 1.0)
    c = np.array(top) * (1 - k) + np.array(bot) * k
    c = np.where(t > .5, np.array(bot) * (1 - (t - .5) * .9) + np.array(top) * (t - .5) * .9, c)
    lay = Image.fromarray(np.broadcast_to(c, (im.height, im.width, 3)).astype(np.uint8)).convert("RGBA")
    lay.putalpha(m)
    sh = Image.new("RGBA", im.size, (0, 0, 0, 255))
    sh.putalpha(m.filter(ImageFilter.GaussianBlur(size * .06)))
    return Image.alpha_composite(Image.alpha_composite(im, sh), lay)


# Fenster- und Ausweichsymbol
big = place(ground(1024), 980, -.004)
icon = rounded(big, 210, 18)
icon.resize((512, 512), Image.LANCZOS).save(os.path.join(UI, "icon.png"))
icon.resize((192, 192), Image.LANCZOS).save(os.path.join(UI, "icon_192.png"))
icon.resize((256, 256), Image.LANCZOS).save(os.path.join(UI, "icon.ico"), sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])
# Android: getrennte Ebenen; sichtbar bleibt sicher nur ein Kreis von 66/108
bg = ground(432)
bg.convert("RGB").save(os.path.join(UI, "icon_bg.png"))
fg = place(Image.new("RGBA", (1296, 1296), (0, 0, 0, 0)), 930)
fg.resize((432, 432), Image.LANCZOS).save(os.path.join(UI, "icon_fg.png"))
# einfarbig: helle Teile stehen lassen, dunkle Zwischenraeume oeffnen
e = np.asarray(EMB).astype(float) / 255
a = e[..., 3] * np.clip((e[..., 1] - .36) / .10, 0, 1)      # Rot hat kaum Gruenanteil
mono = Image.fromarray((a * 255).astype(np.uint8)).resize((930, 930), Image.LANCZOS)
m = Image.new("L", (1296, 1296), 0)
m.paste(mono, (183, 183))
o = Image.new("RGBA", (432, 432), (255, 255, 255, 255))
o.putalpha(m.resize((432, 432), Image.LANCZOS))
o.save(os.path.join(UI, "icon_mono.png"))
# Startbild
W, H = 1600, 900
y, x = np.mgrid[0:H, 0:W]
r = np.hypot((x - W / 2) / W * 1.5, (y - H * .42) / H * 1.5)
k = np.clip(1 - r / .95, 0, 1)[..., None] ** 1.6
c = np.array([13, 9, 6]) * (1 - k) + np.array([74, 22, 16]) * k
c += np.random.default_rng(5).normal(0, .9, (H, W, 1))
s = Image.fromarray(np.clip(c, 0, 255).astype(np.uint8)).convert("RGBA")
s = place(s, 540, -.10)
s = gold_text(s, (W / 2, 626), "PAX ROMANA", 104, "Bold", 10)
s = gold_text(s, (W / 2, 756), "EMPIRE OF ROME", 40, "Regular", 16, (222, 188, 120), (160, 112, 52))
s.convert("RGB").save(os.path.join(UI, "splash.png"), optimize=True)
if len(sys.argv) > 2:
    # Ladebild: Spielszene, unten abgedunkelt fuer Titel, Tipp und Balken
    im = Image.open(sys.argv[2]).convert("RGB").resize((1600, 900), Image.LANCZOS)
    a = np.asarray(im).astype(float)
    yy = np.linspace(0, 1, 900)[:, None, None]
    xx = np.linspace(-1, 1, 1600)[None, :, None]
    k = np.clip((yy - .52) / .34, 0, 1) ** 1.3 * .84
    k = np.maximum(k, np.clip((np.hypot(xx * .9, (yy - .5) * 1.7) - .75) / .9, 0, 1) * .55)
    a = a * (1 - k) + np.array([13, 9, 6]) * k
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(os.path.join(UI, "loading.webp"), quality=90, method=6)
print("Symbole und Startbild geschrieben")
