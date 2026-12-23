"""Packt gerenderte Symbole in Atlanten: python pack.py <Quellordner> <Name> <Breite> <Hoehe> <Spalten>"""
import json
import math
import os
import sys

from PIL import Image

src, name, w, h, cols = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5])
out = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "icons")
fs = sorted(f for f in os.listdir(src) if f.endswith(".png"))
P = (w + 4, h + 4)
at = Image.new("RGBA", (cols * P[0], math.ceil(len(fs) / cols) * P[1]), (0, 0, 0, 0))
for k, f in enumerate(fs):
    im = Image.open(os.path.join(src, f)).convert("RGBA")
    # vormultipliziert verkleinern, damit keine dunklen Raender entstehen
    r, g, b, a = im.split()
    pm = Image.merge("RGBA", [Image.composite(c, Image.new("L", c.size, 0), a) for c in (r, g, b)] + [a]).resize((w, h), Image.LANCZOS)
    px = pm.load()
    for y in range(h):
        for x in range(w):
            q = px[x, y]
            if 0 < q[3] < 255:
                px[x, y] = tuple(min(255, int(c * 255 / q[3])) for c in q[:3]) + (q[3],)
    at.paste(pm, ((k % cols) * P[0] + 2, (k // cols) * P[1] + 2))
at.save(os.path.join(out, name + ".webp"), quality=90, method=6)
json.dump({"size": [w, h], "pitch": list(P), "off": 2, "cols": cols, "names": [f[:-4] for f in fs]}, open(os.path.join(out, name + ".json"), "w"))
print(name, len(fs), at.size, os.path.getsize(os.path.join(out, name + ".webp")) // 1024, "KB")
