#!/usr/bin/env python3
"""Verkleinert den gebackenen Baumatlas (alphagewichtet) auf 256er-Zellen."""
import sys

import numpy as np
from PIL import Image

src, dst = sys.argv[1], sys.argv[2]
a = np.asarray(Image.open(src).convert("RGBA")).astype(np.float32) / 255
f = a.shape[1] // 2048
al = (a[..., 3:] > .5).astype(np.float32)
lin = np.power(a[..., :3], 2.2) * al
H, W = a.shape[0] // f, a.shape[1] // f
rgb = lin.reshape(H, f, W, f, 3).sum((1, 3))
cov = al.reshape(H, f, W, f, 1).sum((1, 3))
c = np.power(rgb / np.maximum(cov, 1e-4), 1 / 2.2)
al = np.clip(cov / (f * f) * 1.15, 0, 1)
# Farbe unter transparente Raender ziehen
for _ in range(12):
    m = (al < 1e-3) & (c.sum(-1, keepdims=True) == 0)
    s = np.zeros_like(c)
    n = np.zeros_like(al)
    for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
        q = np.roll(c, (dy, dx), (0, 1))
        v = (q.sum(-1, keepdims=True) > 0).astype(np.float32)
        s += q * v
        n += v
    c = np.where(m, s / np.maximum(n, 1), c)
im = Image.fromarray((np.concatenate([c, al], -1) * 255 + .5).clip(0, 255).astype(np.uint8), "RGBA")
im.save(dst, quality=92, exact=True, method=6)
print(im.size)
