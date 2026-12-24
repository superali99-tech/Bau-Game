#!/usr/bin/env python3
"""Emblem (Marmortempel im goldenen Lorbeerkranz) als 3D-Szene, gerendert mit Blender/Cycles.

Aufruf: python emblem.py ziel.png [kante] [abtastungen]
Das Ergebnis hat einen durchsichtigen Grund; brand.py setzt daraus Symbol und Startbild zusammen.
"""
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

out = sys.argv[1]
N = int(sys.argv[2]) if len(sys.argv) > 2 else 512
SAMPLES = int(sys.argv[3]) if len(sys.argv) > 3 else 48

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def mat(name, col, metal=0.0, rough=0.5, sub=0.0, bump=0.0, scale=6.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*col, 1)
    p.inputs["Metallic"].default_value = metal
    p.inputs["Roughness"].default_value = rough
    if sub:
        p.inputs["Subsurface Weight"].default_value = sub
        p.inputs["Subsurface Radius"].default_value = (.05, .03, .02)
    if bump:
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = scale
        tex.inputs["Detail"].default_value = 8
        b = nt.nodes.new("ShaderNodeBump")
        b.inputs["Strength"].default_value = bump
        b.inputs["Distance"].default_value = .02
        nt.links.new(tex.outputs["Fac"], b.inputs["Height"])
        nt.links.new(b.outputs["Normal"], p.inputs["Normal"])
    return m


GOLD = mat("gold", (1.0, .60, .17), 1.0, .24, bump=.10, scale=14)
MARBLE = mat("marble", (.90, .86, .79), 0, .42, sub=.15, bump=.10, scale=9)
ROOF = mat("roof", (.62, .15, .07), 0, .6)
DARK = mat("cella", (.23, .035, .03), 0, .8)
RED = mat("ribbon", (.50, .02, .02), 0, .45)


def mesh(name, v, f, m, smooth=False, mw=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(x) for x in v], [], f)
    me.materials.append(m)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    o = bpy.data.objects.new(name, me)
    if mw is not None:
        o.matrix_world = mw
    sc.collection.objects.link(o)
    return o


def box(x0, y0, z0, x1, y1, z1, m, bev=.008):
    v = [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
    f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    o = mesh("box", v, f, m)
    b = o.modifiers.new("b", "BEVEL")
    b.width = bev
    b.segments = 3
    return o


def lathe(x, y, prof, m, seg=64, flute=0.0, nfl=16):
    v, f = [], []
    for r, z, fl in prof:
        for i in range(seg):
            a = 2 * math.pi * i / seg
            q = r * (1 - (flute * fl * (0.5 + 0.5 * math.cos(a * nfl)) ** 2))
            v.append((x + math.cos(a) * q, y + math.sin(a) * q, z))
    for j in range(len(prof) - 1):
        for i in range(seg):
            k = (i + 1) % seg
            f.append((j * seg + i, j * seg + k, (j + 1) * seg + k, (j + 1) * seg + i))
    f.append(tuple(range(seg))[::-1])
    f.append(tuple((len(prof) - 1) * seg + i for i in range(seg)))
    return mesh("col", v, f, m, True)


# ---------------------------------------------------------------- Tempel (Blick entlang +Y)
W, D = .60, .55
Z0 = -.50
for i, s in enumerate((.10, .055, .01)):
    box(-W - s, -D - s, Z0 + i * .052, W + s, D, Z0 + (i + 1) * .052, MARBLE)
base = Z0 + .156
CH = .56
for k in range(4):
    x = (k / 3 * 2 - 1) * (W - .085)
    r = .066
    prof = [(r * 1.42, base, 0), (r * 1.42, base + .02, 0), (r * 1.30, base + .035, 0), (r * 1.12, base + .045, 0), (r, base + .062, 1)]
    for t in np.linspace(.05, 1, 12):
        prof.append((r * (1 - .16 * t ** 1.6), base + .062 + (CH - .15) * t, 1))
    z = base + CH - .088
    prof += [(r * .98, z, 0), (r * .98, z + .012, 0), (r * .90, z + .02, 0), (r * 1.25, z + .06, 0), (r * 1.55, z + .078, 0)]
    lathe(x, -D + .09, prof, MARBLE, 96, .16, 16)
    box(x - r * 1.6, -D + .09 - r * 1.6, z + .072, x + r * 1.6, -D + .09 + r * 1.6, z + .092, MARBLE, .005)
box(-W + .05, -.12, base, W - .05, D, base + CH, DARK)
box(-.13, -.135, base, .13, -.11, base + CH * .78, GOLD, .006)
top = base + CH
box(-W - .01, -D, top, W + .01, D, top + .055, MARBLE)
box(-W, -D + .012, top + .055, W, D, top + .115, MARBLE)
for k in range(9):      # Fries mit goldenen Scheiben
    x = (k / 8 * 2 - 1) * (W - .06)
    lathe(0, 0, [(.001, 0, 0), (.020, 0, 0), (.020, .010, 0), (.012, .014, 0), (.001, .014, 0)], GOLD, 24).matrix_world = \
        Matrix.Translation((x, -D + .012, top + .085)) @ Matrix.Rotation(math.radians(90), 4, "X")
box(-W - .05, -D - .04, top + .115, W + .05, D, top + .145, MARBLE)
gz = top + .145
gh = .25


def prism(w, y0, y1, z, h, m, bev=.006):
    v = [(-w, y0, z), (w, y0, z), (0, y0, z + h), (-w, y1, z), (w, y1, z), (0, y1, z + h)]
    f = [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
    o = mesh("prism", v, f, m)
    b = o.modifiers.new("b", "BEVEL")
    b.width = bev
    b.segments = 2
    return o


prism(W + .01, -D + .02, D, gz, gh * .94, DARK)
for s in (-1, 1):       # Schraeggesims
    a = math.atan2(gh, W + .05)
    L = math.hypot(gh, W + .05)
    o = box(0, -D - .045, -.018, L + .01, D, .036, MARBLE)
    o.matrix_world = Matrix.Translation((s * (W + .05), 0, gz + .012)) @ Matrix.Rotation(math.pi if s > 0 else 0, 4, "Z") @ Matrix.Scale(-1 if s > 0 else 1, 4, (0, 1, 0)) @ Matrix.Rotation(-a, 4, "Y")
# Scheibe im Giebel, Giebelschmuck
lathe(0, 0, [(.001, 0, 0), (.074, 0, 0), (.080, .010, 0), (.070, .022, 0), (.058, .018, 0), (.050, .026, 0), (.001, .036, 0)], GOLD, 48).matrix_world = \
    Matrix.Translation((0, -D + .02, gz + .098)) @ Matrix.Rotation(math.radians(90), 4, "X")


# ---------------------------------------------------------------- Lorbeer
def leaf(L, B, bend=.16, fold=.30, nu=18, nv=6):
    v, f = [], []
    for i in range(nu + 1):
        u = i / nu
        w = B * .5 * math.sin(math.pi * u ** .82) ** .85 if 0 < u < 1 else 0
        for j in range(-nv, nv + 1):
            q = j / nv
            z = bend * L * math.sin(math.pi * min(u * 1.02, 1)) + fold * w * (1 - abs(q) ** .8) - .10 * w * abs(q)
            v.append((u * L, q * w, z))
    m = 2 * nv + 1
    for i in range(nu):
        for j in range(m - 1):
            f.append((i * m + j, (i + 1) * m + j, (i + 1) * m + j + 1, i * m + j + 1))
    return v, f


R = 1.0
rng = np.random.default_rng(4)
LV, LF = leaf(.325, .135)


def put_leaf(px, pz, ang, lift, tilt, roll, s):
    # Blattebene liegt in der Bildebene (XZ), Oberseite zur Kamera (-Y)
    basis = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0))).to_4x4()
    mw = Matrix.Translation((px, -lift, pz)) @ Matrix.Rotation(-ang, 4, "Y") @ basis @ Matrix.Rotation(-tilt, 4, "Y") @ Matrix.Rotation(roll, 4, "X") @ Matrix.Scale(s, 4)
    o = mesh("leaf", LV, LF, GOLD, True, mw)
    m = o.modifiers.new("s", "SOLIDIFY")
    m.thickness = .009


K = 15
for s in (-1, 1):
    for k in range(K):
        t = k / (K - 1)
        a = math.radians(-84 + 158 * t)
        x, z = math.cos(a) * R * s, math.sin(a) * R
        tang = a + math.pi / 2
        if s < 0:
            tang = math.pi - tang
        sc_ = 1.02 - .24 * t
        for side, off, lift in ((1, .50, .02), (-1, .50, .02), (0, 0, .055)):
            d = tang + side * (off + rng.uniform(-.05, .05))
            put_leaf(x, z, d, lift + .012 * (k % 2), .10 + rng.uniform(-.04, .04), side * s * -.10, sc_ * (1.0 if side else .92))
        if k % 2 == 1 and t < .93:
            for side in (-1, 1):
                q = tang + side * 1.25
                bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=.030 * sc_, location=(x + math.cos(q) * .075, -.075, z + math.sin(q) * .075))
                b = bpy.context.object
                b.data.materials.append(GOLD)
                for p in b.data.polygons:
                    p.use_smooth = True
# Schleife unten
for s in (-1, 1):
    v, f = [], []
    for i in range(25):
        u = i / 24
        x = s * (.02 + .40 * u)
        z = -R - .02 - .10 * u - .06 * math.sin(u * 6.0)
        w = .055 + .02 * u
        y = -.13 + .05 * math.sin(u * 7.5)
        v += [(x, y, z + w), (x - s * .02 * u, y - .012, z), (x, y, z - w)]
    for i in range(24):
        a = 3 * i
        f += [(a, a + 3, a + 4, a + 1), (a + 1, a + 4, a + 5, a + 2)]
    o = mesh("band", v, f, RED, True)
    m = o.modifiers.new("s", "SOLIDIFY")
    m.thickness = .012
bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=.085, location=(0, -.13, -R - .01))
k = bpy.context.object
k.scale = (1.0, .6, .9)
k.data.materials.append(GOLD)
for p in k.data.polygons:
    p.use_smooth = True

# ---------------------------------------------------------------- Licht, Kamera
w = bpy.data.worlds.new("w")
sc.world = w
w.use_nodes = True
H = 256
ei = bpy.data.images.new("env", 2 * H, H, float_buffer=True)
yy, xx = np.mgrid[0:H, 0:2 * H]
el = (yy + .5) / H * 180 - 90
az = (xx + .5) / (2 * H) * 360 - 180
env = np.zeros((H, 2 * H, 4))
sky = np.clip((el + 10) / 100, 0, 1)[..., None]
env[..., :3] = .10 + sky * np.array([.55, .48, .42])
env[..., :3] += np.clip(-el / 90, 0, 1)[..., None] * np.array([.35, .10, .05])


def soft(a0, e0, sa, se, col):
    q = np.exp(-(((az - a0 + 180) % 360 - 180) / sa) ** 4 - ((el - e0) / se) ** 4)
    env[..., :3] += q[..., None] * np.array(col)


# Kamera blickt nach +Y; im Rundbild liegt hinter ihr (-Y) der Azimut 180 bzw. -90 je nach Drehung - breite Flaechen genuegen
soft(-130, 38, 38, 22, (7.5, 6.6, 5.2))
soft(-60, 20, 16, 40, (3.0, 2.0, 1.2))
soft(150, 15, 18, 45, (2.2, 1.5, .9))
soft(-95, 80, 180, 12, (2.0, 1.9, 1.8))
env[..., 3] = 1
ei.pixels = env.astype(np.float32).ravel()
et = w.node_tree.nodes.new("ShaderNodeTexEnvironment")
et.image = ei
w.node_tree.links.new(et.outputs["Color"], w.node_tree.nodes["Background"].inputs["Color"])
w.node_tree.nodes["Background"].inputs["Strength"].default_value = .75
for loc, e, size, col in (((-2.6, -4.2, 3.4), 240, 1.6, (1, .93, .82)), ((3.4, -2.0, .6), 60, 1.2, (1, .62, .36)), ((0, 2.2, 3.0), 120, 2.0, (1, .85, .65))):
    ld = bpy.data.lights.new("l", "AREA")
    ld.energy, ld.size, ld.color = e, size, col
    lo = bpy.data.objects.new("l", ld)
    lo.location = loc
    lo.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    sc.collection.objects.link(lo)
cd = bpy.data.cameras.new("c")
cam = bpy.data.objects.new("c", cd)
cd.lens = 85
cam.location = (0, -7.4, -.55)
cam.rotation_euler = (Vector((0, 0, -.045)) - cam.location).to_track_quat("-Z", "Y").to_euler()
cd.sensor_width = 85 * 2.86 / 7.4
sc.collection.objects.link(cam)
sc.camera = cam

sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = SAMPLES
sc.cycles.use_denoising = True
sc.cycles.max_bounces = 6
sc.render.film_transparent = True
sc.render.resolution_x = sc.render.resolution_y = N
sc.view_settings.view_transform = "AgX"
sc.view_settings.look = "AgX - Medium High Contrast"
sc.view_settings.exposure = .25
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"
sc.render.filepath = out
bpy.ops.render.render(write_still=True)
