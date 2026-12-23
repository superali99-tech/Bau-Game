#!/usr/bin/env python3
"""Erzeugt alle 3D-Modelle als .glb nach assets/models.

Aufruf:  python build.py [name ...]      (ohne Argumente: alle)
"""
import json
import os
import sys
import time
import traceback
import zlib
from concurrent.futures import ProcessPoolExecutor

sys.path.insert(0, os.path.dirname(__file__))
import kit  # noqa: E402

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "models")


def registry():
    import buildings_b
    reg = {k: ("buildings", *v) for k, v in buildings_b.REG.items()}
    for mod in ("nature", "units"):
        try:
            mm = __import__(mod)
        except ModuleNotFoundError as e:
            if e.name != mod:
                raise
            continue
        for k, v in mm.REG.items():
            reg[k] = (mod, *v)
    return reg


def one(name):
    try:
        group, w, d, fn = registry()[name]
        m = kit.M(zlib.crc32(name.encode()) & 0xFFFF)
        opts = fn(m) or {}
        m.finish(**opts)
        os.makedirs(os.path.join(OUT, group), exist_ok=True)
        path = os.path.join(OUT, group, name + ".glb")
        m.glb(path, name)
        lo, hi = m.bounds()
        return name, m.tris(), os.path.getsize(path), [round(float(x), 2) for x in (*lo, *hi)], None
    except Exception:
        return name, 0, 0, [], traceback.format_exc()


if __name__ == "__main__":
    t = time.time()
    names = sys.argv[1:] or list(registry())
    total = 0
    with ProcessPoolExecutor(4) as ex:
        for nm, tr, sz, bb, err in ex.map(one, names):
            if err:
                print("FEHLER", nm, "\n", err)
            else:
                total += sz
                if len(names) < 30 or tr > 14000:
                    print(f"{nm:18s} {tr:7d} Dreiecke {sz / 1024:8.0f} KB  {bb}")
    print(f"{len(names)} Modelle, {total / 1e6:.1f} MB, {time.time() - t:.1f}s")
