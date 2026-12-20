# Asfalt Kaçağı: oyuncunun uçurduğu sivil helikopter (HeliRig).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/sivil_helikopter.py -- [--onizleme KLASOR]
# Çıktı: assets/models/hava/sivil_helikopter.glb. Yardımcılar helikopter.py ve binalar.py'dendir.
# Biçim: burnu -Z'ye bakar, kökü gövdenin ortasında, kızakların altı y = -1.5'tedir. Düğümler: govde, pervane,
# kuyruk_pervane. Malzemeler: duvar = gövde boyası, cati = ikinci renk (oyun ikisini de boyar), cam = saydam
# cam, isik = lambalar. Kabinin içi görünür: zemin, koltuklar, gösterge paneli.

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import binalar as B  # noqa: E402
import helikopter as H  # noqa: E402

Part, g = B.Part, B.g
SKID = -1.5


def govde():
    p = Part()
    rings = [H.ring(-2.3, -0.28, 0.36, 0.3, 0.5), H.ring(-1.95, -0.08, 0.78, 0.68, 0.5), H.ring(-1.2, 0.12, 1.02, 0.98, 0.5),
             H.ring(-0.2, 0.18, 1.08, 1.06, 0.5), H.ring(0.65, 0.18, 1.06, 1.06, 0.5), H.ring(1.45, 0.3, 0.8, 0.86, 0.5), H.ring(2.15, 0.5, 0.36, 0.42, 0.5)]

    # yüzler: 0 ve 4 yanlar, 1-3 üst, 5-7 alt. Ön üç bölüm cam balon, altı boya
    def col(i, q):
        if i <= 2 and q in (0, 1, 3, 4):
            return "GLASS"
        if i <= 1 and q == 2:
            return "GLASS"
        if q == 6:
            return "Koyu"
        if q in (5, 7):
            return "WALL"
        return "WALL" if i < 5 else "ROOF"
    H.loft(p, rings, col)
    # cam çerçeveleri: halkaların kenarları
    for k, t in ((1, 0.045), (2, 0.06), (3, 0.07)):
        r = rings[k]
        for q in (0, 1, 2, 3, 4):
            B.beam(p, r[q], r[(q + 1) % 8], t, "WALL")
    for q in (0, 1, 2, 3, 4, 5):
        for k in range(3):
            if q in (0, 5) or (q in (2, 3) and k < 2):
                B.beam(p, rings[k][q], rings[k + 1][q], 0.05, "WALL")
    # iç: zemin, arka bölme, koltuklar, gösterge paneli, kumanda kolları
    p.block(-0.86, -0.74, -1.75, 0.86, -0.66, 0.6, "Koyu")
    p.block(-0.95, -0.66, 0.5, 0.95, 0.95, 0.6, "Metal")
    for s in (-1, 1):
        p.block(s * 0.45 - 0.25, -0.66, -0.42, s * 0.45 + 0.25, -0.38, 0.12, "Koyu")
        p.block(s * 0.45 - 0.25, -0.38, 0.06, s * 0.45 + 0.25, 0.45, 0.18, "Koyu")
        p.box((s * 0.45, 0.1, -0.92), (0.035, 0.5, 0.035), "Metal", rx=0.2)
    p.block(-0.5, -0.66, -1.75, 0.5, -0.1, -1.45, "Koyu")
    p.box((0, -0.02, -1.5), (0.86, 0.24, 0.16), "Koyu", rx=-0.35)
    for k in range(4):
        p.box((-0.3 + k * 0.2, 0.0, -1.405), (0.13, 0.13, 0.02), "MetalAcik", rx=-0.35)
    # yanlarda şerit ve kapı kolu
    for s in (-1, 1):
        x = s * 1.075
        p.block(min(x, x + s * 0.025), -0.18, 0.0, max(x, x + s * 0.025), 0.08, 0.64, "ROOF")
        p.block(min(x, x + s * 0.04), 0.3, 0.1, max(x, x + s * 0.04), 0.35, 0.26, "Metal")
    # motor kaputu, egzoz, göbek
    p.solid([(-0.5, 1.08, -0.5), (0.5, 1.08, -0.5), (0.5, 1.02, 1.7), (-0.5, 1.02, 1.7),
             (-0.36, 1.46, -0.15), (0.36, 1.46, -0.15), (0.36, 1.46, 1.35), (-0.36, 1.46, 1.35)],
            [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], lambda i: "Koyu" if i == 2 else "ROOF")
    p.cyl((0, 1.18, 1.5), 0.14, 0.4, "Metal", seg=8, axis="z", cap="Is")
    p.cyl((0, 1.42, 0.25), 0.15, 0.46, "Metal", seg=8)
    # kuyruk konisi, dikey ve yatay kanatlar
    H.loft(p, [H.ring(1.85, 0.5, 0.36, 0.4), H.ring(3.7, 0.68, 0.21, 0.23), H.ring(5.7, 0.84, 0.11, 0.13)],
           lambda i, q: "WALL" if i == 0 else "ROOF")
    p.solid([(-0.05, 0.35, 5.35), (0.05, 0.35, 5.35), (0.05, 0.35, 5.75), (-0.05, 0.35, 5.75),
             (-0.04, 1.95, 5.75), (0.04, 1.95, 5.75), (0.04, 1.95, 6.2), (-0.04, 1.95, 6.2)],
            [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "WALL")
    p.block(-0.95, 0.74, 4.35, 0.95, 0.79, 4.75, "WALL")
    for s in (-1, 1):
        p.block(s * 0.95 - 0.025, 0.6, 4.3, s * 0.95 + 0.025, 1.02, 4.8, "ROOF")
    # kızaklar
    for s in (-1, 1):
        p.cyl((s * 1.12, SKID + 0.06, -1.7), 0.06, 3.3, "MetalAcik", seg=6, axis="z")
        p.box((s * 1.12, SKID + 0.15, -1.82), (0.11, 0.1, 0.36), "MetalAcik", rx=0.6)
        for z in (-0.8, 0.75):
            B.beam(p, (s * 0.5, -0.8, z), (s * 1.12, SKID + 0.08, z), 0.07, "MetalAcik")
    # iniş ışığı (burun altı)
    p.cyl((0, -0.82, -1.75), 0.13, 0.12, "LIGHT", seg=8, axis="z", cap="LIGHT")
    return p


def pervane():
    p = Part()
    p.cyl((0, -0.08, 0), 0.17, 0.2, "Metal", seg=8)
    for k in range(3):
        a = math.tau * k / 3
        p.box((2.2 * math.sin(a), 0.02, 2.2 * math.cos(a)), (0.26, 0.04, 4.1), "Koyu", ry=a)
        p.box((4.1 * math.sin(a), 0.02, 4.1 * math.cos(a)), (0.27, 0.045, 0.32), "BacaKirmizi", ry=a)
    return p


def main():
    os.makedirs(H.OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = B.make_materials()
    parts = {"govde": (govde(), (0, 0, 0)), "pervane": (pervane(), (0, 1.9, 0.25)),
             "kuyruk_pervane": (H.kuyruk_pervane(), (0.18, 1.1, 5.75))}
    for name, (part, origin) in parts.items():
        part.to_object(name, mats).location = g(*origin)
    bpy.context.view_layer.update()
    B.export(os.path.join(H.OUT, "sivil_helikopter.glb"))
    print("HELI_OK", sum(len(q.vertices) - 2 for o in bpy.context.scene.objects if o.type == "MESH" for q in o.data.polygons), "ucgen")
    if B.PREVIEW:
        os.makedirs(B.PREVIEW, exist_ok=True)
        B.preview(os.path.join(B.PREVIEW, "sivil_helikopter"))


if __name__ == "__main__":
    main()
