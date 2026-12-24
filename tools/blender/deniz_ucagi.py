# Asfalt Kaçağı: oyuncunun uçurduğu deniz uçağı (PlaneRig).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/deniz_ucagi.py -- [--onizleme KLASOR]
# Çıktı: assets/models/hava/deniz_ucagi.glb. Yardımcılar helikopter.py ve binalar.py'dendir.
# Biçim: burnu -Z'ye bakar, kökü gövdenin ortasında, şamandıraların altı y = -2.05'te, su çizgisi y = -1.75'tedir.
# Düğümler: govde, pervane (+Z ekseninde döner). Malzemeler: duvar = gövde boyası, cati = ikinci renk (oyun ikisini
# de boyar), cam = saydam cam, isik = lambalar. Kabinin içi görünür.

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import binalar as B  # noqa: E402
import helikopter as H  # noqa: E402

Part, g = B.Part, B.g
WING_Y = 1.3
SPAN = 5.9


def slab(p, pts, y0, y1, color):
    """Köşeleri (x, z) verilen düz levha (kanat); y0 ve y1 sayı ya da x'in işlevi."""
    n = len(pts)
    lo = y0 if callable(y0) else (lambda x: y0)
    hi = y1 if callable(y1) else (lambda x: y1)
    vs = [(x, lo(x), z) for x, z in pts] + [(x, hi(x), z) for x, z in pts]
    fs = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(k, (k + 1) % n, n + (k + 1) % n, n + k) for k in range(n)]
    p.solid(vs, fs, color)


def govde():
    p = Part()
    rings = [H.ring(-3.3, -0.02, 0.44, 0.44, 0.45), H.ring(-3.02, 0.0, 0.62, 0.6, 0.45), H.ring(-2.0, 0.0, 0.66, 0.66, 0.45),
             H.ring(-1.45, 0.06, 0.76, 0.8, 0.5), H.ring(-0.75, 0.2, 0.84, 1.0, 0.5), H.ring(0.85, 0.2, 0.84, 1.0, 0.5),
             H.ring(1.95, 0.28, 0.62, 0.74, 0.5), H.ring(4.7, 0.52, 0.16, 0.24, 0.5)]

    # yüzler: 0 ve 4 yanlar, 1-3 üst, 5-7 alt. Ön cam 3. bölüm, yan camlar 4. bölüm
    def col(i, q):
        if i == 0:
            return "ROOF"
        if i == 3 and q in (0, 1, 2, 3, 4):
            return "GLASS"
        if i == 4 and q in (0, 4):
            return "GLASS"
        if q in (5, 6, 7):
            return "ROOF"
        return "WALL"
    H.loft(p, rings, col)
    # cam çerçeveleri
    for k in (3, 4):
        for q in range(5):
            B.beam(p, rings[k][q], rings[k][(q + 1) % 8], 0.06, "WALL")
    for q in range(5):
        B.beam(p, rings[3][q], rings[4][q], 0.05, "WALL")
    for s, q in ((1, 0), (-1, 4)):
        lo, hi = (rings[4][0], rings[4][1]) if s > 0 else (rings[4][5], rings[4][4])
        for z in (0.12, 0.85):
            B.beam(p, (lo[0], lo[1], z), (hi[0], hi[1], z), 0.07, "WALL")
        for a in (lo, hi):
            B.beam(p, (a[0], a[1], -0.75), (a[0], a[1], 0.85), 0.05, "WALL")
        # kapı kolu, kapının altındaki şerit
        x = s * 0.855
        p.block(min(x, x + s * 0.03), -0.42, -0.05, max(x, x + s * 0.03), -0.37, 0.1, "Metal")
        # gövde boyunca ikinci renkte şerit
        B.beam(p, (s * 0.66, 0.02, -1.98), (s * 0.79, -0.12, -1.4), 0.09, "ROOF")
        B.beam(p, (s * 0.62, 0.4, 1.95), (s * 0.17, 0.55, 4.6), 0.1, "ROOF")
    # iç: zemin, koltuklar, gösterge paneli, kumanda kolları, arka bölme
    p.block(-0.62, -0.72, -1.4, 0.62, -0.64, 0.85, "Koyu")
    p.block(-0.72, -0.64, 0.82, 0.72, 0.9, 0.9, "Metal")
    for s in (-1, 1):
        p.block(s * 0.36 - 0.24, -0.64, -0.42, s * 0.36 + 0.24, -0.38, 0.12, "Koyu")
        p.block(s * 0.36 - 0.24, -0.38, 0.06, s * 0.36 + 0.24, 0.45, 0.18, "Koyu")
        p.box((s * 0.36, 0.05, -0.98), (0.3, 0.04, 0.04), "Metal")
        p.box((s * 0.36, 0.02, -1.14), (0.04, 0.04, 0.34), "Metal", rx=0.1)
    p.box((0, 0.05, -1.38), (1.2, 0.34, 0.14), "Koyu", rx=-0.25)
    for k in range(5):
        p.box((-0.4 + k * 0.2, 0.08, -1.3), (0.14, 0.14, 0.02), "MetalAcik", rx=-0.25)
    # motor: hava girişi, silindir kapakları, egzozlar
    p.cyl((0, -0.02, -3.33), 0.34, 0.05, "Is", seg=12, axis="z")
    for k in range(7):
        a = math.tau * (k + 0.5) / 7
        p.box((0.24 * math.cos(a), -0.02 + 0.24 * math.sin(a), -3.35), (0.1, 0.1, 0.05), "Metal")
    for s in (-1, 1):
        p.cyl((s * 0.42, -0.52, -2.35), 0.07, 0.6, "Is", seg=6, axis="z")
        for z in (-2.75, -2.55, -2.35):
            p.box((s * 0.65, 0.12, z), (0.05, 0.22, 0.06), "Koyu")
    # kanat: gövdenin üstünde, uçlara doğru daralır ve hafifçe kalkar; uçlar ikinci renk
    def y_lo(x):
        return WING_Y - 0.09 + abs(x) * 0.035

    def y_hi(x):
        return WING_Y + 0.09 + abs(x) * 0.022
    slab(p, [(-0.95, -1.15), (0.95, -1.15), (0.95, 0.55), (-0.95, 0.55)], WING_Y - 0.16, WING_Y + 0.12, "WALL")
    for s in (-1, 1):
        x0, x1, x2 = s * 0.9, s * 4.6, s * SPAN
        slab(p, [(x0, -1.12), (x1, -0.98), (x1, 0.4), (x0, 0.5)], y_lo, y_hi, "WALL")
        slab(p, [(x1, -0.98), (x2, -0.8), (x2, 0.28), (x1, 0.4)], y_lo, y_hi, "ROOF")
        # kanatçık çizgileri, uç lambası yuvası, destek direkleri
        p.block(min(s * 2.6, s * 4.5), WING_Y + 0.17, 0.12, max(s * 2.6, s * 4.5), WING_Y + 0.2, 0.15, "Koyu")
        for z in (-0.75, 0.15):
            B.beam(p, (s * 0.72, -0.45, z * 0.6 - 0.2), (s * 3.1, WING_Y + 0.02, z), 0.08, "WALL")
    p.block(-0.05, WING_Y + 0.12, -0.3, 0.05, WING_Y + 0.42, -0.05, "ROOF")  # anten
    # kuyruk: dikey ve yatay
    fin = [(3.55, 0.7), (4.35, 2.15), (4.95, 2.15), (5.05, 0.35), (4.6, 0.3)]
    n = len(fin)
    vs = [(-0.05, y, z) for z, y in fin] + [(0.05, y, z) for z, y in fin]
    p.solid(vs, [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(k, (k + 1) % n, n + (k + 1) % n, n + k) for k in range(n)], "ROOF")
    p.block(-0.07, 1.55, 4.3, 0.07, 1.8, 4.95, "WALL")
    slab(p, [(-1.75, 4.25), (0, 3.95), (1.75, 4.25), (1.75, 4.8), (0, 4.95), (-1.75, 4.8)], 0.66, 0.75, "WALL")
    for s in (-1, 1):
        slab(p, [(s * 1.75, 4.25), (s * 1.95, 4.32), (s * 1.95, 4.76), (s * 1.75, 4.8)], 0.65, 0.76, "ROOF")
    # şamandıralar ve ayakları
    for s in (-1, 1):
        x = s * 1.3

        def fr(z, yc, hw, hh):
            return [(x + a, b, c) for a, b, c in H.ring(z, yc, hw, hh, 0.45)]
        H.loft(p, [fr(-3.35, -1.46, 0.07, 0.07), fr(-2.95, -1.56, 0.25, 0.21), fr(-1.9, -1.68, 0.36, 0.34), fr(0.5, -1.7, 0.37, 0.35),
                   fr(0.52, -1.66, 0.34, 0.29), fr(2.3, -1.58, 0.26, 0.21), fr(3.0, -1.5, 0.08, 0.08)],
               lambda i, q: "WALL" if q in (0, 1, 2, 3, 4) else "MetalAcik")
        p.box((x, -1.33, -0.4), (0.34, 0.03, 2.6), "Koyu")  # basamak
        for z0, z1 in ((-1.35, -1.75), (0.75, 1.0)):
            B.beam(p, (s * 0.52, -0.68, z0), (x, -1.38, z1), 0.08, "MetalAcik")
        B.beam(p, (s * 0.52, -0.68, 0.75), (x, -1.38, -0.3), 0.05, "MetalAcik")
        p.box((x, -1.62, 3.1), (0.04, 0.34, 0.26), "ROOF")  # su dümeni
    for z in (-1.75, 1.0):
        B.beam(p, (-1.3, -1.42, z), (1.3, -1.42, z), 0.06, "MetalAcik")
    # iniş ışıkları kanadın önünde
    for s in (-1, 1):
        p.cyl((s * 2.2, WING_Y + 0.07, -1.17), 0.1, 0.08, "LIGHT", seg=8, axis="z", cap="LIGHT")
    return p


def pervane():
    p = Part()
    p.cyl((0, 0, -0.32), 0.03, 0.34, "ROOF", seg=10, r2=0.19, axis="z")
    for k in range(3):
        a = math.tau * k / 3
        c, s = math.cos(a), math.sin(a)

        def q(r, w, z):
            return (r * s + w * c, r * c - w * s, z)
        for r0, r1, w0, w1, col in ((0.12, 0.92, 0.07, 0.11, "Koyu"), (0.92, 1.12, 0.11, 0.08, "Sari")):
            vs = [q(r0, -w0, -0.05), q(r0, w0, 0.02), q(r1, w1, 0.0), q(r1, -w1, -0.04),
                  q(r0, -w0, -0.02), q(r0, w0, 0.05), q(r1, w1, 0.025), q(r1, -w1, -0.015)]
            p.solid(vs, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], col)
    return p


def main():
    os.makedirs(H.OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = B.make_materials()
    for name, (part, origin) in {"govde": (govde(), (0, 0, 0)), "pervane": (pervane(), (0, -0.02, -3.42))}.items():
        part.to_object(name, mats).location = g(*origin)
    bpy.context.view_layer.update()
    B.export(os.path.join(H.OUT, "deniz_ucagi.glb"))
    print("UCAK_OK", sum(len(q.vertices) - 2 for o in bpy.context.scene.objects if o.type == "MESH" for q in o.data.polygons), "ucgen")
    if B.PREVIEW:
        os.makedirs(B.PREVIEW, exist_ok=True)
        B.preview(os.path.join(B.PREVIEW, "deniz_ucagi"))


if __name__ == "__main__":
    main()
