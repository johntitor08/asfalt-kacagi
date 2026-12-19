# Asfalt Kaçağı: motosiklet modeli.
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/motosiklet.py -- [--onizleme KLASOR]
# Çıktı: assets/models/araclar/motosiklet.glb
#
# Biçim (MotoRig'in beklediği): +Z'ye bakar, (0,0,0) zeminde ve iki tekerin ortasındadır.
#  - "body": kadro, depo, sele, motor, egzoz (boya rengi araclar.py paletindeki "Boya")
#  - "fork": gidon, maşa, far, ön çamurluk; başlangıcı direksiyon boynu (HEAD), oyun bunu maşa ekseninde döndürür
#  - "wheel-front", "wheel-back": başlangıçları teker göbeği
# Ölçüler Vehicle.TYPES["moto"] ile aynı: teker yarıçapı R, dingil mesafesinin yarısı AXLE.

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import araclar as A  # noqa: E402

R = 0.31
AXLE = 0.7
HEAD = (0.0, 0.93, 0.44)  # direksiyon boynu; göbeğe uzanan maşa ekseni buradan geçer
CAR = {}


def tube(p, a, b, r, color):
    p.beam(a, b, r * 2, r * 2, color)


def prism(p, prof, w0, w1, color):
    """Yan profil [(z, y)] (dışbükey, sırayla) enine çekilir; w0: alt, w1: üst yarı genişlik."""
    ys = [y for _, y in prof]
    lo, hi = min(ys), max(ys)
    n = len(prof)
    verts = []
    for s in (1, -1):
        for z, y in prof:
            k = (y - lo) / max(hi - lo, 1e-6)
            verts.append((s * (w0 + (w1 - w0) * k), y, z))
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    p.solid(verts, faces, color)


def body(p):
    # kadro
    for s in (1, -1):
        tube(p, (s * 0.05, 0.9, 0.4), (s * 0.12, 0.62, -0.18), 0.022, "Koyu")
        tube(p, (s * 0.05, 0.84, 0.42), (s * 0.12, 0.3, 0.26), 0.02, "Koyu")
        tube(p, (s * 0.12, 0.3, 0.26), (s * 0.12, 0.3, -0.18), 0.02, "Koyu")
        tube(p, (s * 0.12, 0.62, -0.18), (s * 0.12, 0.3, -0.2), 0.022, "Koyu")
        tube(p, (s * 0.12, 0.4, -0.18), (s * 0.1, R, -AXLE), 0.028, "Jant")       # arka salıncak
        tube(p, (s * 0.1, 0.62, -0.2), (s * 0.07, 0.8, -0.78), 0.016, "Koyu")     # arka alt kadro
        p.box((s * 0.2, 0.36, -0.16), (0.14, 0.025, 0.05), "Koyu")                # ayaklık
    tube(p, (0.0, 0.46, -0.34), (0.0, 0.68, -0.26), 0.035, "Sinyal")              # amortisör
    # motor
    p.box((0, 0.42, 0.04), (0.28, 0.22, 0.36), "Tampon")
    p.box((0, 0.6, 0.14), (0.22, 0.17, 0.2), "Jant", rx=0.3)
    for k in range(3):
        p.box((0, 0.55 + k * 0.045, 0.15 - k * 0.014), (0.25, 0.014, 0.23), "Tampon", rx=0.3)
    for s in (1, -1):
        p.cyl((s * 0.15, 0.4, -0.02), 0.095, 0.03, "x", "Jant", seg=12)
    p.box((0, 0.66, 0.33), (0.26, 0.2, 0.03), "Koyu", rx=-0.25)                   # radyatör
    # depo
    prism(p, [(-0.16, 0.74), (-0.1, 0.9), (0.1, 1.0), (0.3, 0.98), (0.42, 0.87), (0.3, 0.74)], 0.16, 0.1, "P")
    p.box((0, 1.0, 0.17), (0.07, 0.02, 0.07), "Krom")
    for s in (1, -1):  # depo yan kanatları
        prism_side(p, s)
    # sele
    prism(p, [(-0.62, 0.78), (-0.66, 0.86), (-0.46, 0.86), (-0.36, 0.8), (-0.12, 0.79), (-0.1, 0.72), (-0.4, 0.7)], 0.13, 0.1, "Ic")
    # kuyruk
    prism(p, [(-0.4, 0.66), (-0.36, 0.74), (-0.64, 0.8), (-0.9, 0.9), (-0.92, 0.85), (-0.7, 0.72)], 0.1, 0.075, "P")
    p.box((0, 0.845, -0.925), (0.14, 0.05, 0.03), "Stop")
    p.beam((0, 0.76, -0.8), (0, 0.56, -0.98), 0.1, 0.015, "Koyu")                 # plakalık
    p.box((0, 0.6, -0.985), (0.2, 0.13, 0.012), "Plaka", rx=0.35)
    for s in (1, -1):
        p.box((s * 0.13, 0.74, -0.86), (0.08, 0.03, 0.03), "Sinyal")
    # egzoz (sağ: -X)
    tube(p, (-0.09, 0.56, 0.26), (-0.13, 0.26, 0.2), 0.024, "Krom")
    tube(p, (-0.13, 0.26, 0.2), (-0.17, 0.3, -0.28), 0.026, "Krom")
    tube(p, (-0.18, 0.31, -0.26), (-0.21, 0.5, -0.8), 0.05, "Koyu")
    tube(p, (-0.21, 0.49, -0.78), (-0.212, 0.505, -0.84), 0.04, "Krom")
    # zincir (sol: +X)
    tube(p, (0.085, 0.44, -0.12), (0.085, R + 0.05, -AXLE), 0.01, "Alt")
    tube(p, (0.085, 0.34, -0.12), (0.085, R - 0.05, -AXLE), 0.01, "Alt")
    # yan ayak (kapalı)
    tube(p, (0.16, 0.28, 0.02), (0.18, 0.2, -0.24), 0.014, "Koyu")


def prism_side(p, s):
    prof = [(0.06, 0.72), (0.12, 0.9), (0.44, 0.9), (0.5, 0.82), (0.3, 0.66)]
    n = len(prof)
    verts = [(s * 0.125, y, z) for z, y in prof] + [(s * (0.2 if i in (2, 3, 4) else 0.165), y, z) for i, (z, y) in enumerate(prof)]
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    p.solid(verts, faces, "PK")


def fork(p):
    """HEAD'e göre yerel ölçüler."""
    hy, hz = HEAD[1], HEAD[2]

    def h(x, y, z):
        return (x, y - hy, z - hz)
    hub = (0.0, R, AXLE)
    for s in (1, -1):
        tube(p, h(s * 0.1, 0.99, 0.415), h(s * 0.1, 0.6, 0.578), 0.026, "Krom")
        tube(p, h(s * 0.1, 0.62, 0.57), h(s * 0.1, hub[1], hub[2]), 0.034, "Koyu")
        # gidon: boynun üstünden iki yana, biraz geriye
        tube(p, h(s * 0.04, 1.02, 0.4), h(s * 0.16, 1.07, 0.36), 0.015, "Koyu")
        tube(p, h(s * 0.16, 1.07, 0.36), h(s * 0.36, 1.05, 0.28), 0.015, "Koyu")
        tube(p, h(s * 0.25, 1.061, 0.324), h(s * 0.37, 1.049, 0.276), 0.022, "Alt")     # elcik
        tube(p, h(s * 0.24, 1.07, 0.35), h(s * 0.35, 1.055, 0.33), 0.008, "Krom")       # manet
        tube(p, h(s * 0.2, 1.07, 0.345), h(s * 0.25, 1.19, 0.37), 0.007, "Koyu")        # ayna çubuğu
        p.box(h(s * 0.275, 1.21, 0.37), (0.12, 0.07, 0.02), "Koyu")
        p.cyl(h(s * 0.12, hub[1], hub[2]), 0.03, 0.03, "x", "Jant", seg=8)
    p.box(h(0, 1.0, 0.41), (0.25, 0.035, 0.09), "Koyu", rx=0.4)
    p.box(h(0, 0.78, 0.5), (0.25, 0.04, 0.09), "Koyu", rx=0.4)
    # far ve küçük ön siperlik
    p.box(h(0, 0.9, 0.53), (0.2, 0.17, 0.12), "Koyu")
    p.box(h(0, 0.9, 0.597), (0.16, 0.13, 0.02), "Far")
    verts = [h(*v) for v in ((0.13, 0.98, 0.6), (-0.13, 0.98, 0.6), (-0.09, 1.12, 0.5), (0.09, 1.12, 0.5),
                              (0.12, 0.98, 0.5), (-0.12, 0.98, 0.5), (-0.08, 1.11, 0.46), (0.08, 1.11, 0.46))]
    p.solid(verts, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "P")
    for s in (1, -1):
        p.box(h(s * 0.16, 0.87, 0.52), (0.08, 0.03, 0.03), "Sinyal")
    # ön çamurluk: tekerin üstünde üç parça
    pts = []
    for a in (150, 118, 86, 54):
        t = math.radians(a)
        pts.append((0.0, hub[1] + 0.35 * math.sin(t), hub[2] + 0.35 * math.cos(t)))
    for a, b in zip(pts, pts[1:]):
        p.beam(h(*a), h(*b), 0.13, 0.016, "P")


def wheel(mat, name, center, width, disc_r):
    p = A.Part(CAR)
    seg = 20
    # lastik: yuvarlak kesitli (motosiklet lastiği): ortası geniş, yanlara doğru küçülen üç silindir
    p.cyl((0, 0, 0), R, width * 0.45, "x", "Lastik", seg=seg)
    p.cyl((0, 0, 0), R * 0.965, width * 0.8, "x", "Lastik", seg=seg)
    p.cyl((0, 0, 0), R * 0.9, width, "x", "Lastik", seg=seg)
    for s in (1, -1):
        p.cyl((s * (width / 2 + 0.002), 0, 0), R * 0.7, 0.006, "x", "Jant", seg=seg)
        p.cyl((s * (width / 2 + 0.005), 0, 0), R * 0.6, 0.006, "x", "Alt", seg=seg)
        for k in range(5):
            a = 2 * math.pi * k / 5
            x = s * (width / 2 + 0.008)
            p.beam((x, 0, 0), (x, R * 0.63 * math.cos(a), R * 0.63 * math.sin(a)), 0.035, 0.012, "Jant")
        p.cyl((s * (width / 2 + 0.014), 0, 0), disc_r, 0.006, "x", "Krom", seg=14)
        p.cyl((s * (width / 2 + 0.018), 0, 0), disc_r * 0.5, 0.008, "x", "Koyu", seg=10)
    return p.to_object(name, mat, center)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = A.make_palette()
    b = A.Part(CAR)
    body(b)
    b.to_object("body", mat)
    f = A.Part(CAR)
    fork(f)
    f.to_object("fork", mat, HEAD)
    wheel(mat, "wheel-front", (0, R, AXLE), 0.12, 0.13)
    wheel(mat, "wheel-back", (0, R, -AXLE), 0.16, 0.1)
    A.export(os.path.join(A.OUT, "motosiklet.glb"))
    print("MOTO_OK", sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH"), "yuz")
    if A.PREVIEW:
        os.makedirs(A.PREVIEW, exist_ok=True)
        A.preview(os.path.join(A.PREVIEW, "motosiklet"))


main()
