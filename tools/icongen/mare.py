"""Pergamentkarte des Mittelmeers fuer die Handelsansicht.
Kuesten und Fluesse: Natural Earth (gemeinfrei); Darstellung vollstaendig selbst berechnet.
Aufruf: python mare.py <Ordner mit ne_50m_land.shp und ne_50m_rivers_lake_centerlines.shp>
"""
import json, struct, sys, os
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as ndi

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
W, H = 1280, 672
SS = 2
LON0, LON1, LAT0, LAT1 = -6.5, 40.0, 28.6, 47.8
CITY = {"roma": (12.48, 41.9), "ostia": (12.1, 41.35), "neapolis": (14.25, 40.75), "massilia": (5.37, 43.3), "tarraco": (1.25, 41.1), "carthago": (10.3, 36.8),
        "syracusae": (15.2, 37.1), "athenae": (23.75, 38.0), "corinthus": (22.4, 37.6), "byzantium": (28.95, 41.05), "alexandria": (29.9, 31.2), "antiochia": (36.1, 36.2)}
HOME = (18.4, 35.7)


def xy(lon, lat, s=SS):
    return ((lon - LON0) / (LON1 - LON0) * W * s, (LAT1 - lat) / (LAT1 - LAT0) * H * s)


def shapes(path):
    d = open(path, "rb").read()
    p = 100
    while p < len(d):
        n = struct.unpack(">i", d[p + 4:p + 8])[0] * 2
        r = d[p + 8:p + 8 + n]
        p += 8 + n
        if struct.unpack("<i", r[:4])[0] not in (3, 5):
            continue
        np_, nq = struct.unpack("<ii", r[36:44])
        parts = list(struct.unpack("<%di" % np_, r[44:44 + 4 * np_])) + [nq]
        pts = np.frombuffer(r[44 + 4 * np_:44 + 4 * np_ + 16 * nq], "<f8").reshape(-1, 2)
        yield [pts[parts[i]:parts[i + 1]] for i in range(np_)]


def noise(h, w, cell, rng, octaves=4):
    out = np.zeros((h, w), np.float32)
    amp = 1.0
    for _ in range(octaves):
        gh, gw = int(h / cell) + 3, int(w / cell) + 3
        g = rng.random((gh, gw)).astype(np.float32)
        z = ndi.zoom(g, (cell, cell), order=3)[:h, :w] if cell > 1 else g[:h, :w]
        out += z * amp
        amp *= 0.5
        cell = max(cell / 2, 1)
    return (out - out.min()) / (out.max() - out.min())


def main(src):
    rng = np.random.default_rng(117)
    w, h = W * SS, H * SS
    im = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(im)
    for parts in shapes(os.path.join(src, "ne_50m_land.shp")):
        for q in parts:
            if q[:, 0].max() < LON0 - 3 or q[:, 0].min() > LON1 + 3 or q[:, 1].max() < LAT0 - 3 or q[:, 1].min() > LAT1 + 3:
                continue
            area = np.sum(q[:-1, 0] * q[1:, 1] - q[1:, 0] * q[:-1, 1])
            d.polygon([xy(a, b) for a, b in q], fill=255 if area < 0 else 0)
    # Heimatprovinz des Spielers: kleine erdachte Inselgruppe
    hx, hy = xy(*HOME)
    for dx, dy, r in ((0, 0, 17), (26, 11, 9), (-24, 13, 8), (9, -24, 7)):
        a = np.linspace(0, 2 * np.pi, 40, endpoint=False)
        rr = r * (1 + 0.22 * np.sin(a * 3 + dx) + 0.12 * np.sin(a * 7 + dy))
        d.polygon([(hx + dx + np.cos(t) * q * 1.25, hy + dy + np.sin(t) * q) for t, q in zip(a, rr)], fill=255)
    land = np.asarray(im, np.float32) / 255.0
    land = ndi.gaussian_filter(land, 0.8)
    m = land > 0.5
    din = ndi.distance_transform_edt(m)
    dout = ndi.distance_transform_edt(~m)
    n1 = noise(h, w, 128, rng, 6)
    n2 = noise(h, w, 16, rng, 4)
    fib = ndi.gaussian_filter(rng.random((h, w)).astype(np.float32), (0.6, 5)) - 0.5
    # Land: Pergament, zum Rand hin dunkler
    col = np.zeros((h, w, 3), np.float32)
    pa, pb = np.array([0.82, 0.70, 0.48]), np.array([0.62, 0.48, 0.29])
    t = np.clip(0.55 * n1 + 0.35 * n2 + fib * 1.6, 0, 1)[..., None]
    lc = pa * (1 - t) + pb * t
    edge = np.exp(-din / 13.0)[..., None]
    lc = lc * (1 - 0.42 * edge)
    # Meer: tiefes Blaugruen mit Wasserlinien laengs der Kuesten
    sa, sb = np.array([0.135, 0.265, 0.30]), np.array([0.075, 0.165, 0.20])
    deep = np.clip(dout / 190.0, 0, 1)[..., None]
    sc = sa * (1 - deep) + sb * deep
    sc = sc * (0.90 + 0.22 * n2[..., None] + 0.5 * fib[..., None])
    for k in range(5):
        c = 7 + k * 8.5 + k * k * 0.9
        ln = np.exp(-((dout - c) / 0.95) ** 2) * (0.42 - 0.075 * k)
        sc += ln[..., None] * np.array([0.55, 0.70, 0.66])
    a = land[..., None]
    col = lc * a + sc * (1 - a)
    ink = np.exp(-((np.where(m, din, dout)) / 1.7) ** 2)[..., None]
    col = col * (1 - 0.82 * ink) + np.array([0.13, 0.075, 0.035]) * 0.82 * ink
    img = Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8))
    dr = ImageDraw.Draw(img, "RGBA")
    for parts in shapes(os.path.join(src, "ne_50m_rivers_lake_centerlines.shp")):
        for q in parts:
            if q[:, 0].max() < LON0 or q[:, 0].min() > LON1 or q[:, 1].max() < LAT0 or q[:, 1].min() > LAT1:
                continue
            dr.line([xy(a, b) for a, b in q], fill=(52, 82, 88, 165), width=3, joint="curve")
    # Gebirge als gezeichnete Kegel
    chains = [[(6.5, 44.2), (7.2, 45.6), (9.0, 46.4), (11.5, 46.9), (14.0, 47.0)], [(8.4, 44.4), (10.5, 44.2), (12.6, 43.2), (13.8, 42.2), (15.2, 40.8), (16.2, 39.3)],
              [(-1.2, 43.0), (0.8, 42.7), (2.4, 42.4)], [(-5.5, 32.0), (-3.0, 33.2), (0.5, 35.0), (4.0, 36.2), (7.5, 36.0)], [(14.8, 45.0), (17.0, 43.8), (19.3, 42.7), (21.0, 40.8), (21.8, 39.2)],
              [(22.5, 42.6), (24.8, 42.7), (26.6, 42.7)], [(23.0, 45.4), (25.4, 45.6), (26.4, 46.6)], [(29.5, 37.2), (31.8, 37.2), (34.2, 37.5), (36.6, 38.0), (39.0, 38.5)],
              [(33.0, 40.8), (36.0, 40.6), (39.0, 40.6)], [(35.9, 33.6), (36.3, 34.6)], [(-3.6, 37.1), (-2.4, 37.6)], [(-5.2, 40.4), (-3.4, 41.0), (-2.0, 41.8)], [(33.6, 28.9), (34.2, 28.7)]]
    for c in chains:
        for i in range(len(c) - 1):
            a, b = np.array(xy(*c[i])), np.array(xy(*c[i + 1]))
            k = max(int(np.linalg.norm(b - a) / 27), 1)
            for j in range(k):
                p = a + (b - a) * (j + 0.5) / k + rng.normal(0, 7, 2)
                s = rng.uniform(10, 17)
                x, y = p
                dr.polygon([(x - s, y + s * 0.55), (x - s * 0.1, y - s * 0.75), (x + s * 0.05, y + s * 0.55)], fill=(232, 208, 156, 150))
                dr.polygon([(x - s * 0.1, y - s * 0.75), (x + s, y + s * 0.55), (x + s * 0.05, y + s * 0.55)], fill=(70, 46, 24, 150))
                dr.line([(x - s, y + s * 0.55), (x - s * 0.1, y - s * 0.75), (x + s, y + s * 0.55)], fill=(52, 32, 16, 230), width=3, joint="curve")
    f = lambda s: ImageFont.truetype(os.path.join(ROOT, "assets/fonts/Cinzel-Bold.ttf"), s)

    def text(s, lon, lat, size, colr, sp=0, rot=0):
        fo = f(size)
        ws = [fo.getlength(c) + sp for c in s]
        t = Image.new("RGBA", (int(sum(ws)) + 20, size * 2), (0, 0, 0, 0))
        td = ImageDraw.Draw(t)
        x = 10
        for c, wd in zip(s, ws):
            td.text((x, size * 0.35), c, font=fo, fill=colr)
            x += wd
        if rot:
            t = t.rotate(rot, expand=True, resample=Image.BICUBIC)
        cx, cy = xy(lon, lat)
        img.paste(t, (int(cx - t.width / 2), int(cy - t.height / 2)), t)

    brown = (66, 38, 18, 205)
    text("MARE NOSTRVM", 20.6, 33.75, 46, (206, 220, 205, 95), 22)
    text("PONTVS EVXINVS", 34.4, 43.4, 26, (206, 220, 205, 90), 8)
    for s, lo, la, sz, sp in (("HISPANIA", -3.2, 39.3, 34, 8), ("GALLIA", 2.6, 45.6, 38, 12), ("ITALIA", 9.9, 45.35, 23, 5), ("ILLYRICVM", 18.6, 44.6, 27, 6), ("DACIA", 22.6, 46.75, 30, 8),
                              ("THRACIA", 25.6, 41.75, 21, 5), ("ASIA", 29.6, 38.9, 36, 14), ("SYRIA", 38.2, 34.7, 30, 7), ("AEGYPTVS", 27.9, 29.75, 28, 5),
                              ("CYRENAICA", 23.0, 30.9, 23, 4), ("AFRICA", 6.6, 32.6, 34, 10), ("NVMIDIA", 3.6, 34.7, 25, 6), ("MAVRETANIA", -3.4, 34.3, 23, 4), ("IVDAEA", 36.4, 31.2, 20, 3)):
        text(s, lo, la, sz, brown, sp)
    text("HESPERIA", HOME[0], HOME[1] - 0.92, 21, (255, 226, 150, 255), 4)
    # Randabdunklung
    a = np.asarray(img, np.float32) / 255.0
    yy, xx = np.mgrid[0:h, 0:w]
    v = np.minimum(np.minimum(xx, w - xx) / (0.10 * w), np.minimum(yy, h - yy) / (0.16 * h))
    a *= (0.62 + 0.38 * np.clip(v, 0, 1) ** 0.6)[..., None]
    out = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize((W, H), Image.LANCZOS)
    out.save(os.path.join(ROOT, "assets/ui/mare.webp"), quality=88, method=6)
    c = json.load(open(os.path.join(ROOT, "data/cities.json")))
    for k, (lo, la) in CITY.items():
        x, y = xy(lo, la, 1)
        c[k]["pos"] = [round(x / W, 4), round(y / H, 4)]
    with open(os.path.join(ROOT, "data/cities.json"), "w") as fo:
        fo.write("{\n" + ",\n".join("\t%s: %s" % (json.dumps(k), json.dumps(v, ensure_ascii=False)) for k, v in c.items()) + "\n}\n")
    print("Heimat", [round(v / s, 4) for v, s in zip(xy(*HOME, 1), (W, H))])


main(sys.argv[1])
