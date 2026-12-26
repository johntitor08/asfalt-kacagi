# Asfalt Kaçağı: tır (çekici) ve dorse modelleri.
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/tir.py -- [--onizleme KLASOR] [--sadece ad,ad]
# Çıktı: assets/models/araclar/tir.glb (biçimi araclar.py'nin araçlarıyla aynı, ModelSet yükler) ve
#        assets/models/tir/<ad>.glb: "body" (dorse), "teker-sol", "teker-sag" (kökleri göbekte) ve cam dorsesinde "cam".
#
# Dorse +Z'ye bakar, (0,0,0) zeminde ve kasanın ortasındadır. Ölçüler scripts/dorse.gd ile AYNI olmalı:
# boy L, en W, taban FLOOR, tepe TOP, askı pimi PIN, dingiller AXLES.

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import araclar as A  # noqa: E402
from araclar import Part, Shell, glasshouse, lin, nose_warp, truck_face  # noqa: E402

A.PALETTE += [
    ("Konteyner", (0.76, 0.27, 0.10)), ("KonteynerKoyu", (0.52, 0.17, 0.07)), ("Buz", (0.16, 0.50, 0.72)), ("BuzKoyu", (0.08, 0.29, 0.46)),
    ("Celik", (0.72, 0.74, 0.76)), ("CelikKoyu", (0.47, 0.49, 0.52)), ("Zirh", (0.17, 0.23, 0.21)), ("ZirhAcik", (0.28, 0.36, 0.33)),
    ("Altin", (0.80, 0.60, 0.18)), ("Tahta", (0.55, 0.40, 0.25)), ("Uyari", (0.90, 0.72, 0.08)), ("CamKenar", (0.35, 0.62, 0.58)),
]
A.INDEX.update({n: i for i, (n, _) in enumerate(A.PALETTE)})

OUT = os.path.join(A.ROOT, "assets", "models", "tir")
L, W = 10.0, 2.5
FLOOR, TOP = 1.28, 3.9
PIN = 3.9
AXLES = (-2.3, -3.5)
WR = 0.5
WX = 1.03


# ------------------------------------------------------------------ çekici

def tractor(p, c):
    Lt, Wt = c["L"], c["W"]
    hw = Wt / 2 - 0.05
    cz0, cz1 = 0.5, Lt / 2 - 0.1
    top = [(cz0, 1.5), (2.4, 1.5), (2.7, 1.47), (2.9, 1.42)]
    sh = Shell(p, c, cz0, cz1, top, (1.85,), crease=1.2, crown=0.03, ends=(False, True))
    c["warp"] = nose_warp(c, (2.5, 0.16, 0.02, 0.05, 1.0), None)
    roof = [(0.52, 1.5), (0.53, 2.85), (0.6, 3.08), (0.75, 3.14), (1.9, 3.14), (2.16, 3.1), (2.32, 2.98), (2.56, 2.3), (2.8, 1.47)]
    glasshouse(p, sh, roof, 2.22, 0.45, [(0.5, 1.42, "P"), (2.62, 2.8, "Koyu")], tumble=0.04, inset=0.05, bow=(0.14, 0.0), cant=0.2)
    sh.seam(2.42, 5, 10)
    sh.seam(1.38, 6, 10)
    sh.handles((1.55,), 1.36)
    # tavan rüzgârlığı: dorsenin tepesine çıkar
    vs, fs = p.grid([[(x, y, z - 0.2 * abs(x) ** 2) for z, y in ((2.1, 3.12), (1.85, 3.34), (1.4, 3.6), (0.85, 3.76), (0.6, 3.76), (0.6, 3.12))]
                     for x in lin(-1.0, 1.0, 9)], "P", closed=True)
    for ring in (vs[0], vs[-1]):
        fs.append(p.bm.faces.new(ring))
        p.paint_face(fs[-1], "P")
    A.bmesh.ops.recalc_face_normals(p.bm, faces=fs)
    p.box((0, 3.1, 2.14), (1.7, 0.08, 0.1), "Koyu")
    for k in range(5):
        p.box((-0.72 + 0.36 * k, 3.14, 2.18), (0.16, 0.07, 0.06), "Sinyal")
    for s in (1, -1):
        # yan şerit, basamak, yakıt deposu, egzoz, ayna
        p.box((s * (hw + 0.012), 1.02, 1.0), (0.012, 0.1, 0.9), "Beyaz")
        p.cyl((s * 0.98, 0.72, 0.12), 0.27, 0.95, "z", "Krom", seg=18, cap="Jant")
        for z in (-0.18, 0.42):
            p.box((s * 0.98, 0.72, z), (0.57, 0.57, 0.04), "Koyu")
        p.box((s * 0.98, 1.02, 0.12), (0.44, 0.03, 0.9), "Koyu")
        p.cyl((s * 1.02, 2.05, 0.36), 0.075, 0.01, "z", "Koyu")
        p.solid([(s * 1.02 + 0.075 * math.cos(2 * math.pi * k / 10), y, 0.36 + 0.075 * math.sin(2 * math.pi * k / 10)) for y in (1.0, 3.45) for k in range(10)],
                [(k, (k + 1) % 10, 10 + (k + 1) % 10, 10 + k) for k in range(10)] + [tuple(range(10)), tuple(range(19, 9, -1))], "Krom")
        p.beam((s * (hw - 0.05), 2.45, 2.42), (s * (Wt / 2 - 0.03), 2.45, 2.5), 0.03, 0.03, "Koyu")
        p.box((s * (Wt / 2 - 0.035), 2.2, 2.5), (0.07, 0.52, 0.16), "Koyu")
        # şasi rayları, arka çamurluklar, stop
        p.box((s * 0.42, 0.93, -1.1), (0.1, 0.24, 3.6), "Koyu")
        p.box((s * 1.02, 1.08, -1.7), (0.42, 0.04, 2.3), "Koyu")
        p.box((s * 1.02, 0.86, -2.86), (0.42, 0.46, 0.03), "Koyu")
        p.box((s * 0.86, 0.78, -2.965), (0.34, 0.14, 0.05), "Stop")
        p.box((s * 0.56, 0.78, -2.965), (0.16, 0.14, 0.05), "Sinyal")
    p.box((0, 0.78, -2.92), (2.0, 0.18, 0.08), "Koyu")
    p.box((0, 0.98, 0.36), (1.9, 0.5, 0.06), "Koyu")
    for x, cl in ((-0.18, "PolisKirmizi"), (0.0, "Koyu"), (0.18, "Sinyal")):   # hava hortumları
        p.beam((x, 1.75, 0.46), (x * 1.6, 1.3, 0.05), 0.035, 0.035, cl)
        p.beam((x * 1.6, 1.3, 0.05), (x, 1.05, -0.5), 0.035, 0.035, cl)
    # beşinci teker (dorsenin oturduğu tabla)
    p.box((0, 1.07, -1.7), (1.0, 0.05, 1.05), "CelikKoyu")
    p.cyl((0, 1.13, 0), 0.01, 0.01, "z", "Koyu")
    p.solid([(0.48 * math.cos(2 * math.pi * k / 18), y, -1.7 + 0.48 * math.sin(2 * math.pi * k / 18)) for y in (1.08, 1.15) for k in range(18)],
            [(k, (k + 1) % 18, 18 + (k + 1) % 18, 18 + k) for k in range(18)] + [tuple(range(18)), tuple(range(35, 17, -1))], "CelikKoyu")
    p.box((0, 1.155, -2.02), (0.14, 0.012, 0.5), "Koyu")
    truck_face(p, c, cz1, "Krom", "P")


# ------------------------------------------------------------------ dorse ortak

def chassis(p, deck="Koyu"):
    for s in (1, -1):
        p.box((s * 0.48, FLOOR - 0.17, -0.3), (0.12, 0.26, L - 0.8), "Koyu")
        p.box((s * 1.02, FLOOR - 0.1, -2.9), (0.42, 0.04, 2.5), "Koyu")
        p.box((s * 1.02, 0.86, -4.16), (0.42, 0.5, 0.03), "Koyu")
        # ayaklar
        p.box((s * 0.78, 0.68, 1.9), (0.13, 0.95, 0.13), "CelikKoyu")
        p.box((s * 0.78, 0.2, 1.9), (0.34, 0.05, 0.34), "CelikKoyu")
        # yan koruma ve yansıtıcılar
        for y in (0.62, 0.92):
            p.box((s * 1.2, y, 0.1), (0.04, 0.1, 3.0), "Celik")
        for z in (-1.3, 0.1, 1.5):
            p.box((s * 1.18, 0.82, z), (0.04, 0.62, 0.07), "CelikKoyu")
        for z in (-1.0, 0.6, 2.4, 4.2):
            p.box((s * (W / 2 + 0.002), FLOOR - 0.06, z), (0.012, 0.06, 0.14), "Sinyal")
        # arka lambalar
        p.box((s * 0.92, 0.72, -L / 2 + 0.05), (0.5, 0.17, 0.06), "Koyu")
        p.box((s * 1.02, 0.72, -L / 2 + 0.018), (0.26, 0.12, 0.02), "Stop")
        p.box((s * 0.78, 0.72, -L / 2 + 0.018), (0.13, 0.12, 0.02), "Sinyal")
        p.beam((s * 0.48, FLOOR - 0.1, -L / 2 + 0.35), (s * 0.62, 0.6, -L / 2 + 0.12), 0.1, 0.1, "Koyu")
        p.box((s * 0.92, 0.95, -L / 2 + 0.1), (0.08, 0.5, 0.06), "Koyu")
    p.beam((-0.78, 0.75, 1.9), (0.78, 0.55, 1.9), 0.05, 0.05, "CelikKoyu")
    p.box((0, 0.56, -L / 2 + 0.1), (W - 0.16, 0.12, 0.1), "Celik")
    p.box((0, 0.78, -L / 2 + 0.05), (0.52, 0.12, 0.03), "Plaka")
    for z in AXLES:
        p.box((0, WR, z), (1.8, 0.13, 0.13), "Koyu")
    for z in (3.6, 2.6, 0.9, -0.6):
        p.box((0, FLOOR - 0.12, z), (W - 0.12, 0.12, 0.1), "Koyu")
    p.box((0, FLOOR - 0.02, 0), (W, 0.08, L), deck)
    p.box((0, FLOOR - 0.065, PIN), (1.5, 0.02, 1.7), "CelikKoyu")
    p.cyl((0, FLOOR - 0.1, PIN), 0.05, 0.05, "z", "Koyu")


def konteyner(p):
    chassis(p)
    y0, y1 = FLOOR + 0.02, TOP
    h, m = y1 - y0, (y0 + y1) / 2
    w = W / 2 - 0.04
    p.box((0, m, 0), (2 * w - 0.08, h - 0.06, L - 0.12), "Konteyner")
    n = 36
    for s in (1, -1):
        for k in range(n):   # oluklu sac
            z = -L / 2 + 0.32 + (L - 0.64) * k / (n - 1)
            p.box((s * (w - 0.025), m, z), (0.05, h - 0.3, 0.14), "Konteyner" if k % 2 else "KonteynerKoyu")
        for y in (y0 + 0.07, y1 - 0.07):
            p.box((s * w, y, 0), (0.09, 0.14, L), "KonteynerKoyu")
        for e in (1, -1):
            p.box((s * w, m, e * (L / 2 - 0.06)), (0.1, h, 0.12), "KonteynerKoyu")
            for y in (y0 + 0.08, y1 - 0.08):
                p.box((s * (w + 0.012), y, e * (L / 2 - 0.08)), (0.1, 0.17, 0.2), "CelikKoyu")
        # yan yazı bandı
        p.box((s * (w + 0.012), y1 - 0.62, 1.7), (0.02, 0.56, 3.0), "Beyaz")
        for k in range(3):
            p.beam((s * (w + 0.026), y1 - 0.84, 0.62 + 0.42 * k), (s * (w + 0.026), y1 - 0.42, 0.9 + 0.42 * k), 0.16, 0.012, "KonteynerKoyu")
        p.box((s * (w + 0.026), y1 - 0.62, 2.45), (0.012, 0.18, 1.0), "Koyu")
    for e in (1, -1):
        for y in (y0 + 0.07, y1 - 0.07):
            p.box((0, y, e * (L / 2 - 0.05)), (2 * w, 0.14, 0.1), "KonteynerKoyu")
    doors(p, y0, y1, "Konteyner")


def doors(p, y0, y1, col, rod="Celik"):
    m, h, z = (y0 + y1) / 2, y1 - y0, -L / 2 + 0.03
    for s in (1, -1):
        p.box((s * 0.59, m, z), (1.14, h - 0.3, 0.05), col)
        for x in (0.28, 0.86):
            p.box((s * x, m, z - 0.04), (0.04, h - 0.34, 0.04), rod)
            p.box((s * x, y0 + 0.9, z - 0.06), (0.05, 0.05, 0.05), "Koyu")
        p.box((s * 0.42, y0 + 0.9, z - 0.06), (0.32, 0.05, 0.03), rod)
        for y in (y0 + 0.4, m, y1 - 0.4):
            p.box((s * 1.13, y, z - 0.03), (0.1, 0.14, 0.04), "CelikKoyu")


def frigo(p):
    chassis(p)
    y0, y1 = FLOOR + 0.02, TOP
    w = W / 2 - 0.02
    r = 0.12
    prof = [(w, y0), (w, y1 - r), (w - r * 0.3, y1 - r * 0.3), (w - r, y1), (-w + r, y1), (-w + r * 0.3, y1 - r * 0.3), (-w, y1 - r), (-w, y0)]
    zs = lin(-L / 2, L / 2, 9)
    vs, fs = p.grid([[(x, y, z) for x, y in prof] for z in zs], "Beyaz", closed=True)
    for ring in (vs[0], vs[-1]):
        fs.append(p.bm.faces.new(ring))
        p.paint_face(fs[-1], "Beyaz")
    A.bmesh.ops.recalc_face_normals(p.bm, faces=fs)
    for s in (1, -1):
        x = s * (w + 0.006)
        p.box((x, y0 + 0.12, 0), (0.02, 0.2, L), "Celik")
        p.box((x, y0 + 0.62, 0), (0.012, 0.5, L), "Buz")
        p.box((x, y0 + 0.95, 0), (0.012, 0.07, L), "BuzKoyu")
        for z in (L / 2 - 0.05, -L / 2 + 0.05):
            p.box((x, (y0 + y1) / 2, z), (0.03, y1 - y0 - 0.1, 0.1), "Celik")
        for k in range(3):   # kar tanesi
            a = math.pi * k / 3
            c = (y0 + 1.68, 2.3)
            d = (0.52 * math.cos(a), 0.52 * math.sin(a))
            p.beam((x + s * 0.008, c[0] - d[0], c[1] - d[1]), (x + s * 0.008, c[0] + d[0], c[1] + d[1]), 0.1, 0.02, "Buz")
            for e in (1, -1):
                q = (c[0] + e * d[0] * 0.66, c[1] + e * d[1] * 0.66)
                for t in (0.7, -0.7):
                    b = a + t
                    p.beam((x + s * 0.008, q[0], q[1]), (x + s * 0.008, q[0] + e * 0.22 * math.cos(b), q[1] + e * 0.22 * math.sin(b)), 0.06, 0.02, "Buz")
    # soğutucu
    p.box((0, y1 - 0.72, L / 2 + 0.1), (1.7, 1.1, 0.22), "Celik")
    p.box((0, y1 - 0.62, L / 2 + 0.22), (1.5, 0.62, 0.03), "Koyu")
    for k in range(6):
        p.box((0, y1 - 0.87 + 0.1 * k, L / 2 + 0.24), (1.5, 0.03, 0.03), "CelikKoyu")
    p.box((0.55, y1 - 1.1, L / 2 + 0.22), (0.35, 0.16, 0.03), "Buz")
    doors(p, y0, y1, "Beyaz")


def cam_flat(p):
    chassis(p, "Tahta")
    y = FLOOR + 0.02
    for k in range(20):
        p.box((0, y + 0.004, -L / 2 + 0.25 + 0.5 * k), (W - 0.1, 0.012, 0.03), "Koyu")
    for s in (1, -1):
        p.box((s * (W / 2 - 0.03), y + 0.03, 0), (0.06, 0.14, L), "Uyari")
    p.box((0, y + 0.7, L / 2 - 0.05), (W, 1.4, 0.08), "Uyari")
    p.box((0, y + 0.7, L / 2 - 0.1), (W - 0.3, 1.1, 0.04), "CelikKoyu")
    # A biçimli sehpa
    for z in (-4.3, -2.2, 0.0, 2.2, 4.3):
        for s in (1, -1):
            p.beam((s * 1.02, y, z), (s * 0.1, TOP - 0.02, z), 0.1, 0.1, "Buz")
        p.box((0, y + 1.0, z), (1.3, 0.08, 0.08), "Buz")
    p.box((0, TOP - 0.02, 0), (0.32, 0.12, 8.9), "BuzKoyu")
    for s in (1, -1):
        p.box((s * 1.1, y + 0.08, 0), (0.22, 0.12, 8.9), "BuzKoyu")
        for z in (-3.25, -1.1, 1.1, 3.25):   # kayışlar
            p.beam((s * 1.2, y + 0.05, z), (s * 0.2, TOP + 0.03, z), 0.09, 0.02, "Uyari")


def cam_panes(p):
    y = FLOOR + 0.14
    for s in (1, -1):
        for k in range(4):
            z = -3.27 + 2.18 * k
            for j in range(2):
                o = 0.055 + 0.06 * j
                t = 2.2 - 0.25 * ((k + j) % 2)
                a = (1.02 + o, y, 0.10 + o, TOP - 0.02)
                f = t / 2.5
                x1, y1 = a[0] + (a[2] - a[0]) * f, a[1] + (a[3] - a[1]) * f
                p.beam((s * a[0], a[1], z), (s * x1, y1, z), 2.02, 0.022, "CamKenar")


def tanker(p):
    chassis(p)
    cy, ry, rx = 2.5, 1.12, 1.2
    seg = 28
    prof = [(-4.95, 0.55), (-4.86, 0.8), (-4.62, 0.94), (-4.3, 1.0), (4.3, 1.0), (4.62, 0.94), (4.86, 0.8), (4.95, 0.55)]
    rings = [[(rx * k * math.cos(2 * math.pi * a / seg), cy + ry * k * math.sin(2 * math.pi * a / seg), z) for a in range(seg)] for z, k in prof]
    vs, fs = p.grid(rings, lambda i, k: "Uyari" if i == 3 and k in (0, seg // 2 - 1, seg - 1, seg // 2) else "Celik", closed=True)
    for ring in (vs[0], vs[-1]):
        fs.append(p.bm.faces.new(ring))
        p.paint_face(fs[-1], "Celik")
    A.bmesh.ops.recalc_face_normals(p.bm, faces=fs)
    for z in (-3.4, -1.7, 0.0, 1.7, 3.4):   # kuşaklar
        r2 = [[(rx * k * math.cos(2 * math.pi * a / seg), cy + ry * k * math.sin(2 * math.pi * a / seg), z + dz) for a in range(seg)]
              for dz, k in ((-0.06, 1.0), (-0.05, 1.016), (0.05, 1.016), (0.06, 1.0))]
        p.grid(r2, "CelikKoyu", closed=True)
    for z in (-3.6, -1.9, 0.6, 2.6, 4.0):   # semerler
        p.box((0, FLOOR + 0.12, z), (1.7, 0.3, 0.16), "CelikKoyu")
    # yürüme yolu, kapaklar, merdiven
    p.box((0, cy + ry + 0.05, 0), (0.62, 0.05, 8.2), "Koyu")
    for z in (-2.6, 0.0, 2.6):
        p.box((0, cy + ry + 0.12, z), (0.52, 0.12, 0.52), "CelikKoyu")
    for s in (1, -1):
        p.box((s * 0.34, cy + ry + 0.16, 0), (0.03, 0.2, 8.2), "Celik")
        p.box((s * 0.24, 2.35, -L / 2 - 0.02), (0.04, 2.5, 0.05), "CelikKoyu")
        # tehlike levhası (eşkenar dörtgen) ve kırmızı bant
        x = s * (rx + 0.012)
        p.solid([(x + d, cy + a, 2.5 + b) for d in (0.0, s * 0.02) for a, b in ((0.42, 0), (0, 0.42), (-0.42, 0), (0, -0.42))],
                [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "Itfaiye")
        p.solid([(x + s * 0.02 + d, cy - 0.02 + a, 2.5 + b) for d in (0.0, s * 0.01) for a, b in ((0.24, 0), (-0.02, 0.15), (-0.18, 0), (-0.02, -0.15))],
                [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "Beyaz")
        p.box((s * 1.05, 1.0, -0.6), (0.3, 0.42, 1.1), "Celik")
    for k in range(9):
        p.box((0, 1.2 + 0.28 * k, -L / 2 - 0.02), (0.46, 0.035, 0.05), "CelikKoyu")
    for k in range(3):   # musluklar
        p.cyl((0.45 + 0.0, 0.9, 0.7 + 0.35 * k), 0.09, 0.2, "z", "Itfaiye")


def kasa(p):
    chassis(p)
    y0, y1 = FLOOR + 0.02, TOP - 0.1
    w = W / 2 - 0.02
    m, h = (y0 + y1) / 2, y1 - y0
    rings = [[(x * k, y0 + (y - y0) * q, z) for x, y in ((w, y0), (w, y1 - 0.28), (w - 0.28, y1), (-w + 0.28, y1), (-w, y1 - 0.28), (-w, y0))]
             for z, k, q in ((-L / 2, 0.97, 0.97), (-L / 2 + 0.12, 1, 1), (L / 2 - 0.3, 1, 1), (L / 2, 0.93, 0.93))]
    vs, fs = p.grid(rings, "Zirh", closed=True)
    for ring in (vs[0], vs[-1]):
        fs.append(p.bm.faces.new(ring))
        p.paint_face(fs[-1], "Zirh")
    A.bmesh.ops.recalc_face_normals(p.bm, faces=fs)
    for s in (1, -1):
        x = s * (w + 0.008)
        for k in range(5):   # zırh plakaları ve perçinler
            z = -3.9 + 1.95 * k
            p.box((x, m - 0.12, z), (0.05, h - 0.75, 1.72), "ZirhAcik")
            for a in (-1, 1):
                for b in (-1, 0, 1):
                    p.box((x + s * 0.028, m - 0.12 + b * (h / 2 - 0.5), z + a * 0.76), (0.02, 0.06, 0.06), "Celik")
        p.box((x + s * 0.03, y0 + 0.3, 0), (0.012, 0.16, L - 0.3), "Altin")
        p.box((x + s * 0.03, y1 - 0.62, 0), (0.012, 0.06, L - 0.3), "Altin")
        for z in (-3.9, 3.9):
            p.box((x + s * 0.04, m + 0.55, z), (0.03, 0.14, 0.7), "Siyah")
    p.box((0, y1 + 0.06, 2.2), (0.9, 0.12, 0.7), "ZirhAcik")
    p.box((0, y1 + 0.06, -2.2), (0.9, 0.12, 0.7), "ZirhAcik")
    for s in (1, -1):
        p.box((s * 0.8, y1 + 0.05, -4.4), (0.22, 0.14, 0.22), "Sinyal")
        p.box((s * 0.8, y1 + 0.05, 4.2), (0.22, 0.14, 0.22), "Sinyal")
    doors(p, y0 + 0.05, y1 - 0.2, "ZirhAcik")
    p.cyl((0, m, -L / 2 - 0.03), 0.3, 0.08, "z", "Altin", seg=20)
    p.cyl((0, m, -L / 2 - 0.08), 0.1, 0.06, "z", "Celik", seg=12)
    for k in range(4):
        a = math.pi * (k / 4 + 0.125)
        p.beam((-0.4 * math.cos(a), m - 0.4 * math.sin(a), -L / 2 - 0.09), (0.4 * math.cos(a), m + 0.4 * math.sin(a), -L / 2 - 0.09), 0.05, 0.04, "Celik")


TRAILERS = {"konteyner": konteyner, "frigo": frigo, "cam": cam_flat, "tanker": tanker, "kasa": kasa}
TIR = dict(build=tractor, L=6.0, W=2.5, wr=WR, wx=1.03, axles=(-1.1, 1.85), sill=0.55, tire_w=0.32, rim=0)


def glass_material():
    m = bpy.data.materials.new("cam")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (0.35, 0.72, 0.68, 1.0)
    b.inputs["Alpha"].default_value = 0.42
    b.inputs["Roughness"].default_value = 0.05
    b.inputs["Metallic"].default_value = 0.2
    m.surface_render_method = "BLENDED"
    return m


def preview(name):
    if A.PREVIEW:
        os.makedirs(A.PREVIEW, exist_ok=True)
        A.preview(os.path.join(A.PREVIEW, name))


def main():
    os.makedirs(OUT, exist_ok=True)
    if not A.ONLY or "tir" in A.ONLY:
        A.CARS["tir"] = TIR
        A.build("tir")
        A.export(os.path.join(A.OUT, "tir.glb"))
        print("TIR_OK tir", len(bpy.data.objects["body"].data.polygons), "yuz")
        preview("tir")
    for name, fn in TRAILERS.items():
        if A.ONLY and name not in A.ONLY:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        mat = A.make_palette()
        car = dict(wr=WR, tire_w=0.36, rim=0)
        p = Part(car)
        fn(p)
        p.to_object("body", mat, smooth=34.0)
        if name == "cam":
            q = Part(car)
            cam_panes(q)
            q.to_object("cam", glass_material())
        for side, lr in ((1, "sol"), (-1, "sag")):
            A.wheel(car, mat, "teker-" + lr, (side * WX, WR, AXLES[0]), side)
        A.export(os.path.join(OUT, name + ".glb"))
        print("TIR_OK", name, sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH"), "yuz")
        preview(name)


main()
