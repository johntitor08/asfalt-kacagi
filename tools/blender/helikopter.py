# Asfalt Kaçağı: polis helikopteri modeli.
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/helikopter.py -- [--onizleme KLASOR]
# Çıktı: assets/models/hava/polis_helikopteri.glb. Yardımcılar ve palet binalar.py'dendir.
# Biçim: burnu -Z'ye bakar, kökü gövdenin ortasındadır. Ayrı düğümler: govde, pervane (ana pervane, kökü
# göbeği), kuyruk_pervane ve isildak (burun altındaki projektör, -Z'ye bakar); oyun bunları döndürür.

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import binalar as B  # noqa: E402

OUT = os.path.join(B.ROOT, "assets", "models", "hava")
Part, g = B.Part, B.g


def ring(z, yc, hw, hh, k=0.55):
    """z'deki sekizgen kesit: yarı en hw, yarı boy hh; k köşe pahı."""
    return [(x, yc + y, z) for x, y in (
        (hw, -hh * k), (hw, hh * k), (hw * k, hh), (-hw * k, hh), (-hw, hh * k), (-hw, -hh * k), (-hw * k, -hh), (hw * k, -hh))]


def loft(p, rings, color):
    vs = [v for r in rings for v in r]
    fs, cols = [], []
    for i in range(len(rings) - 1):
        for q in range(8):
            n = (q + 1) % 8
            fs.append((i * 8 + q, i * 8 + n, i * 8 + 8 + n, i * 8 + 8 + q))
            cols.append(color(i, q))
    fs.append(tuple(range(8)))
    cols.append(color(0, 5))
    m = (len(rings) - 1) * 8
    fs.append(tuple(m + q for q in reversed(range(8))))
    cols.append(color(len(rings) - 2, 5))
    p.solid(vs, fs, lambda i: cols[i])


def govde():
    p = Part()
    body = [ring(-2.75, -0.32, 0.34, 0.26), ring(-2.35, -0.16, 0.72, 0.6), ring(-1.55, 0.1, 1.0, 0.98),
            ring(-0.35, 0.16, 1.08, 1.06), ring(1.1, 0.16, 1.06, 1.06), ring(1.95, 0.36, 0.72, 0.76), ring(2.5, 0.56, 0.34, 0.4)]

    def col(i, q):  # yüzler: 0 ve 4 yanlar, 2 üst, 6 alt, 1-3 üst pahlar, 5-7 alt pahlar
        if q in (5, 6, 7):
            return "Koyu"
        if i in (1, 2) and q in (0, 1, 2, 3, 4):
            return "GLASS" if not (i == 2 and q == 2) else "BacaBeyaz"
        if i == 0:
            return "Koyu"
        return "BacaBeyaz"
    loft(p, body, col)
    for s in (-1, 1):
        x = s * 1.075
        p.block(min(x, x + s * 0.02), 0.22, -0.3, max(x, x + s * 0.02), 0.78, 0.42, "GLASS")  # yan camlar
        p.block(min(x, x + s * 0.02), 0.22, 0.52, max(x, x + s * 0.02), 0.78, 1.04, "GLASS")
        p.block(min(x, x + s * 0.022), -0.36, -0.33, max(x, x + s * 0.022), -0.18, 1.08, "TabelaMavi")  # şerit
        p.block(min(x, x + s * 0.03), 0.0, 0.43, max(x, x + s * 0.03), 0.04, 0.6, "Koyu")  # kapı kolu
    # motor kaputu ve egzozlar
    p.block(-0.55, 1.1, -0.45, 0.55, 1.5, 1.5, "BacaBeyaz")
    p.block(-0.57, 1.22, -0.47, 0.57, 1.36, 0.1, "Koyu")
    for s in (-1, 1):
        p.cyl((s * 0.36, 1.3, 1.45), 0.13, 0.35, "Metal", seg=8, axis="z", cap="Is")
    p.cyl((0, 1.5, 0.2), 0.16, 0.42, "Metal", seg=8)
    # kuyruk
    loft(p, [ring(2.2, 0.56, 0.32, 0.36), ring(4.2, 0.72, 0.2, 0.22), ring(6.3, 0.86, 0.12, 0.14)],
         lambda i, q: "BacaBeyaz" if i == 0 else "TabelaMavi")
    p.solid([(-0.05, 0.8, 5.6), (0.05, 0.8, 5.6), (0.05, 0.8, 6.4), (-0.05, 0.8, 6.4),
             (-0.04, 2.05, 6.25), (0.04, 2.05, 6.25), (0.04, 2.05, 6.75), (-0.04, 2.05, 6.75)],
            [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "BacaBeyaz")
    p.block(-1.05, 0.78, 4.7, 1.05, 0.83, 5.15, "BacaBeyaz")
    for s in (-1, 1):
        p.block(s * 1.05 - 0.025, 0.6, 4.65, s * 1.05 + 0.025, 1.12, 5.2, "TabelaMavi")
    # kızaklar
    for s in (-1, 1):
        p.cyl((s * 1.05, -1.5, -1.9), 0.06, 3.7, "Koyu", seg=6, axis="z")
        p.box((s * 1.05, -1.42, -2.0), (0.11, 0.11, 0.35), "Koyu", rx=0.6)
        for z in (-0.9, 0.9):
            B.beam(p, (s * 0.55, -0.85, z), (s * 1.05, -1.48, z), 0.07, "Koyu")
    # uçuş ışıkları (isik malzemesi: oyun renk verip yakıp söndürür)
    p.box((0, 2.1, 6.5), (0.1, 0.1, 0.1), "LIGHT")
    p.box((0, -1.0, 0.5), (0.2, 0.1, 0.2), "LIGHT")
    return p


def pervane():
    p = Part()
    p.cyl((0, -0.1, 0), 0.2, 0.22, "Metal", seg=8)
    for k in range(4):
        a = math.pi * k / 2
        p.box((2.45 * math.sin(a), 0.02, 2.45 * math.cos(a)), (0.3, 0.045, 4.5), "Koyu", ry=a)
        p.box((4.55 * math.sin(a), 0.02, 4.55 * math.cos(a)), (0.31, 0.05, 0.35), "Sari", ry=a)
    return p


def kuyruk_pervane():
    p = Part()
    p.cyl((-0.06, 0, 0), 0.08, 0.12, "Metal", seg=8, axis="x")
    for k in range(2):
        p.box((0.02, 0, 0), (0.03, 1.5 if k == 0 else 0.14, 0.14 if k == 0 else 1.5), "Koyu")
    return p


def isildak():
    p = Part()
    p.block(-0.2, 0.1, -0.1, 0.2, 0.2, 0.1, "Koyu")
    p.cyl((0, -0.06, -0.22), 0.24, 0.42, "Koyu", seg=10, axis="z")
    p.cyl((0, -0.06, -0.25), 0.2, 0.05, "LIGHT", seg=10, axis="z")
    return p


def main():
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = B.make_materials()
    parts = {"govde": (govde(), (0, 0, 0)), "pervane": (pervane(), (0, 1.95, 0.2)),
             "kuyruk_pervane": (kuyruk_pervane(), (0.2, 1.45, 6.3)), "isildak": (isildak(), (0, -1.02, -1.6))}
    for name, (part, origin) in parts.items():
        part.to_object(name, mats).location = g(*origin)
    bpy.context.view_layer.update()
    B.export(os.path.join(OUT, "polis_helikopteri.glb"))
    print("HELI_OK", sum(len(q.vertices) - 2 for o in bpy.context.scene.objects if o.type == "MESH" for q in o.data.polygons), "ucgen")
    if B.PREVIEW:
        os.makedirs(B.PREVIEW, exist_ok=True)
        B.preview(os.path.join(B.PREVIEW, "polis_helikopteri"))


if __name__ == "__main__":
    main()
