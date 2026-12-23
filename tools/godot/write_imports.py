#!/usr/bin/env python3
"""Schreibt .import-Vorgaben fuer Texturen, deren Standardimport nicht passt.

Vorhandene Dateien mit gueltigem Importergebnis bleiben unangetastet, ausser --force.
"""
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://{src}"

[params]

compress/mode={mode}
compress/high_quality={hq}
compress/lossy_quality=0.85
compress/hdr_compression=1
compress/normal_map=2
compress/channel_pack=0
mipmaps/generate={mip}
mipmaps/limit=-1
roughness/mode=0
process/fix_alpha_border={alpha}
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""

# Pfad: (Modus 0=verlustfrei 1=verlustbehaftet 2=VRAM, HQ, Mipmaps, Alpharand)
FILES = {
    "assets/textures/foliage_hi.webp": (2, True, True, True),
    "assets/textures/foliage_lo.webp": (2, True, True, True),
    "assets/textures/impostors.webp": (2, True, True, True),
    "assets/textures/water.png": (2, True, True, False),
    "assets/textures/noise.png": (2, True, True, False),
    "assets/textures/particles.png": (2, False, True, True),
}
for mp in ("hesperia", "cyclades", "magna"):
    FILES[f"assets/maps/{mp}/normal.png"] = (2, True, True, False)
    FILES[f"assets/maps/{mp}/cover.png"] = (2, True, True, False)
    FILES[f"assets/maps/{mp}/preview.png"] = (1, False, False, False)

force = "--force" in sys.argv
n = 0
for src, (mode, hq, mip, alpha) in FILES.items():
    p = os.path.join(ROOT, src)
    if not os.path.exists(p) or (os.path.exists(p + ".import") and not force):
        continue
    b = lambda x: "true" if x else "false"
    with open(p + ".import", "w") as f:
        f.write(TEX.format(src=src, mode=mode, hq=b(hq), mip=b(mip), alpha=b(alpha)))
    n += 1
print(n, "Importvorgaben geschrieben")
