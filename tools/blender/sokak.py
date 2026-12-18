# Asfalt Kaçağı: sokak hayatı modelleri (simit, kestane, balık ekmek ve çiçek tezgâhları, bardak oyunu
# masası ve bardağı, gitar, saz, açık gitar kılıfı, futbol topu, kedi ve köpek).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/sokak.py -- [--onizleme KLASOR] [--sadece kedi,gitar]
# Çıktı: assets/models/sokak/<ad>.glb. Yardımcılar ve palet binalar.py'dendir.
# Biçim: model +Z'ye bakar, kökü zemindedir. "duvar" ve "cati" malzemeleri oyunda boyanır (tente ve tüy rengi),
# "cam" ve "isik" BuildingKit malzemelerini alır. Kedi ve köpek ayrı düğümlerdir (govde, kafa, kuyruk,
# bacak_0..3); her düğümün kökü eklem yeridir, böylece oyun onları döndürerek yürütür.

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import binalar as B  # noqa: E402

OUT = os.path.join(B.ROOT, "assets", "models", "sokak")
Part, g = B.Part, B.g


def ring(p, c, r, t, color, seg=8, tilt=0.0):
    """Simit: kesiti kare olan halka."""
    vs = []
    for k in range(seg):
        a = 2 * math.pi * k / seg
        for rr, y in ((r - t, -t * 0.7), (r + t, -t * 0.7), (r + t, t * 0.7), (r - t, t * 0.7)):
            x, z = rr * math.cos(a), rr * math.sin(a)
            vs.append((c[0] + x, c[1] + y * math.cos(tilt) + z * math.sin(tilt), c[2] + z * math.cos(tilt) - y * math.sin(tilt)))
    fs = []
    for k in range(seg):
        n = (k + 1) % seg
        for q in range(4):
            fs.append((k * 4 + q, k * 4 + (q + 1) % 4, n * 4 + (q + 1) % 4, n * 4 + q))
    p.solid(vs, fs, color)


def wheel(p, c, r, w=0.06):
    p.cyl((c[0] - w / 2, c[1], c[2]), r, w, "Koyu", seg=14, axis="x", cap="MetalAcik")
    p.cyl((c[0] - w / 2 - 0.015, c[1], c[2]), r * 0.28, w + 0.03, "Koyu", seg=8, axis="x")


def canopy(p, w, d, y, color="WALL", rise=0.22):
    """Çizgili, iki yana eğimli tente; kenarında dilimli saçak."""
    n = 8
    for k in range(n):
        x0, x1 = -w / 2 + w * k / n, -w / 2 + w * (k + 1) / n
        col = color if k % 2 == 0 else "Cerceve"
        for s in (-1, 1):
            p.solid([(x0, y + rise, 0), (x1, y + rise, 0), (x1, y, s * d / 2), (x0, y, s * d / 2),
                     (x0, y + rise + 0.03, 0), (x1, y + rise + 0.03, 0), (x1, y + 0.03, s * d / 2), (x0, y + 0.03, s * d / 2)],
                    [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], col)
            p.block(x0, y - 0.11, s * d / 2 - 0.012, x1, y + 0.03, s * d / 2 + 0.012, col)


def simit():
    p = Part()
    p.block(-0.75, 0.42, -0.34, 0.75, 0.9, 0.34, "TabelaKirmizi")
    p.block(-0.78, 0.88, -0.37, 0.78, 0.93, 0.37, "Altin")
    p.block(-0.6, 0.5, 0.34, 0.6, 0.82, 0.352, "Cerceve")
    for x in (-0.36, 0.0, 0.36):  # ön yüzde simit resmi
        ring(p, (x, 0.66, 0.36), 0.1, 0.028, "Turuncu", tilt=math.pi / 2)
    for x in (-0.72, 0.72):
        for z in (-0.31, 0.31):
            p.block(x - 0.02, 0.93, z - 0.02, x + 0.02, 1.95, z + 0.02, "Altin")
    for z in (-0.32, 0.32):  # camekân
        p.block(-0.7, 0.93, z - 0.006, 0.7, 1.42, z + 0.006, "GLASS") if z < 0 else None
    p.block(-0.72, 1.16, -0.3, 0.72, 1.18, 0.16, "Ahsap")
    p.block(-0.74, 1.42, -0.33, 0.74, 1.45, 0.2, "TabelaKirmizi")
    for row, (y, z0) in enumerate(((0.96, 0.2), (1.21, 0.08))):
        for k in range(7):
            for j in range(2):
                ring(p, (-0.57 + k * 0.19, y + 0.02 + (k + j) % 2 * 0.045, z0 - j * 0.2), 0.065, 0.024,
                     "Ahsap" if (k + j + row) % 3 else "Turuncu", seg=7)
    for s in (-1, 1):
        wheel(p, (s * 0.8, 0.32, 0.0), 0.32)
    p.block(-0.7, 0.0, 0.26, -0.65, 0.42, 0.31, "Koyu")
    p.block(0.65, 0.0, 0.26, 0.7, 0.42, 0.31, "Koyu")
    canopy(p, 1.75, 1.15, 1.95)
    return {"govde": (p, (0, 0, 0))}


def kestane():
    p = Part()
    p.block(-0.6, 0.45, -0.35, 0.6, 0.85, 0.35, "Koyu")
    p.block(-0.63, 0.83, -0.38, 0.63, 0.88, 0.38, "MetalAcik")
    p.block(-0.5, 0.52, 0.35, 0.5, 0.78, 0.362, "Altin")
    p.cyl((-0.2, 0.88, 0.0), 0.31, 0.06, "Metal", seg=16, cap="Is")
    p.ball((-0.2, 0.9, 0.0), 0.1, "LIGHT", sub=1)  # kor
    for k in range(16):  # sac üstünde çizik kestaneler
        a = k * 2.4
        r = 0.07 + 0.2 * math.sqrt(k / 16.0)
        p.ball((-0.2 + r * math.cos(a), 0.965, r * math.sin(a)), 0.045, "Kapi" if k % 3 else "AhsapKoyu")
        p.box((-0.2 + r * math.cos(a), 1.005, r * math.sin(a)), (0.035, 0.012, 0.012), "Cerceve", ry=a)
    for k in range(4):  # kese kâğıdı külahları
        p.cyl((0.28 + (k % 2) * 0.16, 0.88, -0.12 + (k // 2) * 0.2), 0.035, 0.17, "Ahsap", seg=7, r2=0.07, cap="Kapi")
    p.cyl((0.5, 0.88, -0.28), 0.05, 0.75, "Metal", seg=8)
    p.cyl((0.5, 1.63, -0.28), 0.09, 0.08, "Koyu", seg=8, r2=0.02)
    for s in (-1, 1):
        wheel(p, (s * 0.65, 0.3, -0.05), 0.3)
    p.block(-0.05, 0.0, 0.28, 0.0, 0.45, 0.33, "Metal")
    # şemsiye
    p.cyl((-0.55, 0.88, -0.3), 0.022, 1.35, "MetalAcik", seg=6)
    n = 10
    for k in range(n):
        a0, a1 = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
        c = (-0.25, 0.0)
        e0 = (c[0] + 1.0 * math.cos(a0), 2.0, c[1] + 1.0 * math.sin(a0))
        e1 = (c[0] + 1.0 * math.cos(a1), 2.0, c[1] + 1.0 * math.sin(a1))
        t = (c[0], 2.34, c[1])
        vs = [t, e0, e1] + [(v[0], v[1] - 0.03, v[2]) for v in (t, e0, e1)]
        p.solid(vs, [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "WALL" if k % 2 else "Cerceve")
    return {"govde": (p, (0, 0, 0))}


def balik():
    p = Part()
    p.block(-0.95, 0.12, -0.35, 0.95, 0.88, 0.35, "TabelaMavi")
    p.block(-1.0, 0.88, -0.4, 1.0, 0.94, 0.42, "Cerceve")
    for k in range(5):  # ön yüzde dalga çizgisi
        p.box((-0.76 + k * 0.38, 0.5 + 0.06 * (k % 2), 0.355), (0.4, 0.05, 0.012), "Cerceve")
    p.block(-0.9, 0.94, -0.3, 0.05, 1.04, 0.3, "Koyu")  # ızgara
    for k in range(10):
        p.block(-0.86 + k * 0.095, 1.04, -0.28, -0.845 + k * 0.095, 1.055, 0.28, "Metal")
    for k in range(4):  # balıklar
        x = -0.75 + k * 0.22
        p.box((x, 1.09, 0.0), (0.09, 0.06, 0.3), "MetalAcik")
        p.box((x, 1.09, -0.2), (0.12, 0.03, 0.08), "Metal")
    for k in range(3):  # ekmekler, domates, marul
        p.box((0.3 + k * 0.22, 1.0, 0.12), (0.16, 0.11, 0.38), "Ahsap", ry=0.12 * (k - 1))
    p.block(0.2, 0.94, -0.32, 0.5, 1.08, -0.1, "Metal")
    for k in range(5):
        p.ball((0.27 + (k % 3) * 0.08, 1.1, -0.26 + (k // 3) * 0.1), 0.05, "BacaKirmizi")
    p.block(0.6, 0.94, -0.32, 0.9, 1.06, -0.1, "Metal")
    for k in range(4):
        p.ball((0.66 + (k % 2) * 0.16, 1.1, -0.27 + (k // 2) * 0.12), 0.07, "CaliAcik")
    for x in (-0.95, 0.95):
        p.block(x - 0.025, 0.94, -0.37, x + 0.025, 2.1, -0.32, "Metal")
        p.block(x - 0.025, 0.94, 0.34, x + 0.025, 2.1, 0.39, "Metal")
    canopy(p, 2.2, 1.25, 2.08)
    p.block(-0.7, 2.36, -0.03, 0.7, 2.62, 0.03, "TabelaMavi")
    for x in (-0.5, 0.0, 0.5):
        p.cyl((x, 1.9, 0.0), 0.02, 0.22, "Koyu", seg=5)
        p.ball((x, 1.87, 0.0), 0.06, "LIGHT")
    return {"govde": (p, (0, 0, 0))}


def cicek():
    p = Part()
    cols = ["BacaKirmizi", "Sari", "Pembe", "Mor", "Cerceve", "Turuncu", "Pembe", "BacaKirmizi", "Sari"]
    for row in range(3):  # basamaklı raf
        y, z = 0.22 + row * 0.26, 0.3 - row * 0.28
        p.block(-0.9, y - 0.05, z - 0.14, 0.9, y, z + 0.14, "Ahsap")
        for s in (-0.86, 0.86):
            p.block(s - 0.03, 0.0, z - 0.1, s + 0.03, y - 0.05, z + 0.1, "AhsapKoyu")
        for k in range(5):
            x = -0.72 + k * 0.36
            c = cols[(k * 2 + row * 3) % len(cols)]
            p.cyl((x, y, z), 0.085, 0.2, "MetalAcik" if (k + row) % 2 else "PanjurMavi", seg=9, r2=0.11, cap="Cali")
            for q in range(6):
                a = q * 2.4 + k
                r = 0.03 + 0.016 * q
                h = 0.27 + 0.05 * ((q * 7) % 3)
                p.ball((x + r * math.cos(a), y + h + 0.05, z + r * math.sin(a)), 0.048, c, sub=1)
            p.ball((x, y + 0.22, z), 0.1, "CaliAcik")
    for x in (-0.92, 0.92):
        p.block(x - 0.02, 0.0, -0.42, x + 0.02, 2.0, -0.38, "AhsapKoyu")
        p.block(x - 0.02, 0.0, 0.42, x + 0.02, 2.0, 0.46, "AhsapKoyu")
    canopy(p, 2.05, 1.2, 1.98)
    return {"govde": (p, (0, 0, 0))}


def masa():
    """Bardak oyunu masası: karton kutu üstünde yeşil çuhalı tabla (üst yüzü y = 0.82)."""
    p = Part()
    p.block(-0.35, 0.0, -0.22, 0.35, 0.4, 0.22, "Ahsap")
    p.block(-0.3, 0.4, -0.2, 0.3, 0.76, 0.2, "Ahsap")
    p.block(-0.04, 0.4, 0.2, 0.04, 0.76, 0.21, "Kepenk")
    p.block(-0.55, 0.76, -0.3, 0.55, 0.8, 0.3, "AhsapKoyu")
    p.block(-0.52, 0.8, -0.27, 0.52, 0.82, 0.27, "TabelaYesil")
    return {"govde": (p, (0, 0, 0))}


def bardak():
    """Ters çevrilmiş bardak; boy 0.17, ağız yarıçapı 0.07."""
    p = Part()
    p.cyl((0, 0, 0), 0.072, 0.02, "Altin", seg=14)
    p.cyl((0, 0.02, 0), 0.068, 0.15, "TabelaKirmizi", seg=14, r2=0.05)
    p.cyl((0, 0.1, 0), 0.0605, 0.02, "Altin", seg=14, r2=0.058)
    return {"govde": (p, (0, 0, 0))}


def guitar_body(p, long_neck):
    """Gövde XY düzleminde, sapı +X'e uzanır, yüzü +Z; kökü gövde ortasında."""
    if long_neck:  # saz: damla tekne, uzun ince sap
        for k, (x, r) in enumerate(((-0.16, 0.1), (-0.08, 0.16), (0.02, 0.15), (0.12, 0.09))):
            p.cyl((x, 0, -0.09 + 0.02 * (k % 2)), r, 0.12, "Kapi", seg=12, axis="z", cap="Ahsap")
        p.block(0.16, -0.018, 0.0, 0.85, 0.018, 0.035, "AhsapKoyu")
        for k in range(9):
            p.block(0.22 + k * 0.065, -0.02, 0.034, 0.226 + k * 0.065, 0.02, 0.04, "Altin")
        p.box((0.9, 0.0, 0.0), (0.14, 0.045, 0.035), "Kapi")
        for k in range(3):
            p.block(0.86 + k * 0.035, 0.02, 0.0, 0.875 + k * 0.035, 0.07, 0.015, "Cerceve")
    else:
        p.cyl((-0.14, 0, -0.06), 0.19, 0.11, "AhsapKoyu", seg=14, axis="z", cap="Turuncu")
        p.cyl((0.1, 0, -0.06), 0.145, 0.11, "AhsapKoyu", seg=14, axis="z", cap="Turuncu")
        p.cyl((0.0, 0, 0.045), 0.055, 0.01, "Koyu", seg=12, axis="z")
        p.block(-0.2, -0.05, 0.05, -0.17, 0.05, 0.065, "Koyu")
        p.block(0.2, -0.026, 0.02, 0.62, 0.026, 0.06, "Kapi")
        p.box((0.69, 0.0, 0.035), (0.15, 0.075, 0.03), "AhsapKoyu")
        for s in (-1, 1):
            for k in range(3):
                p.block(0.64 + k * 0.045, s * 0.05 - 0.012, 0.03, 0.655 + k * 0.045, s * 0.05 + 0.012, 0.045, "MetalAcik")


def gitar():
    p = Part()
    guitar_body(p, False)
    return {"govde": (p, (0, 0, 0))}


def saz():
    p = Part()
    guitar_body(p, True)
    return {"govde": (p, (0, 0, 0))}


def kilif():
    """Yerde açık gitar kılıfı: içi kırmızı, birkaç madeni para ve kâğıt para."""
    p = Part()
    p.block(-0.6, 0.0, -0.21, 0.6, 0.04, 0.21, "Koyu")
    p.block(-0.57, 0.04, -0.18, 0.57, 0.045, 0.18, "TabelaKirmizi")
    for z in (-0.21, 0.18):
        p.block(-0.6, 0.04, z, 0.6, 0.12, z + 0.03, "Koyu")
    for x in (-0.6, 0.57):
        p.block(x, 0.04, -0.18, x + 0.03, 0.12, 0.18, "Koyu")
    p.box((0, 0.26, -0.33), (1.2, 0.04, 0.42), "Koyu", rx=1.15)
    for k in range(12):
        a = k * 2.4
        r = 0.05 + 0.02 * k
        p.cyl((r * 1.6 * math.cos(a), 0.045, r * 0.55 * math.sin(a)), 0.024, 0.008, "Altin" if k % 3 else "MetalAcik", seg=8)
    for k in range(3):
        p.box((-0.25 + k * 0.24, 0.052, 0.05 - 0.05 * k), (0.15, 0.006, 0.07), "CaliAcik", ry=0.5 * k)
    return {"govde": (p, (0, 0, 0))}


def top():
    p = Part()
    fs = p.ball((0, 0, 0), 0.13, "Cerceve", sub=2)
    for i, f in enumerate(sorted(fs, key=lambda f: tuple(round(c, 4) for c in f.calc_center_median()))):
        if i % 5 == 0:
            p.paint(f, "Koyu")
    return {"govde": (p, (0, 0, 0))}


def animal(dog):
    """Kedi (omuz 0.2 m) ya da köpek (omuz 0.42 m). Yüzü +Z. WALL: ana tüy, ROOF: göğüs ve pati rengi."""
    s = 1.0
    leg = 0.36 if dog else 0.19
    bw, bh, bl = (0.2, 0.22, 0.62) if dog else (0.13, 0.13, 0.36)
    by = leg + bh * 0.35
    out = {}
    b = Part()
    b.block(-bw / 2, by - bh / 2, -bl / 2, bw / 2, by + bh / 2, bl / 2, "WALL")
    b.block(-bw * 0.42, by + bh * 0.42, -bl * 0.46, bw * 0.42, by + bh * 0.58, bl * 0.44, "WALL")
    b.block(-bw * 0.4, by - bh * 0.58, -bl * 0.3, bw * 0.4, by - bh * 0.45, bl * 0.42, "ROOF")
    b.block(-bw * 0.4, by - bh * 0.4, bl / 2 - 0.01, bw * 0.4, by + bh * 0.3, bl / 2 + 0.035, "ROOF")
    if dog:
        b.block(-bw * 0.53, by - 0.02, bl * 0.28, bw * 0.53, by + bh * 0.62, bl * 0.36, "TabelaKirmizi")
    else:
        for z in (-0.1, -0.02, 0.06):  # sırt çizgileri
            b.block(-bw * 0.52, by + 0.0, z, bw * 0.52, by + bh * 0.6, z + 0.025, "Koyu" if z == 9 else "ROOF")
    out["govde"] = (b, (0, 0, 0))
    h = Part()
    if dog:
        h.box((0, 0.1, 0.08), (0.2, 0.2, 0.2), "WALL")
        h.box((0, 0.0, -0.03), (0.13, 0.2, 0.14), "WALL", rx=0.5)
        h.box((0, 0.055, 0.22), (0.11, 0.1, 0.14), "ROOF")
        h.box((0, 0.1, 0.29), (0.05, 0.04, 0.03), "Koyu")
        h.box((0, 0.0, 0.25), (0.05, 0.012, 0.09), "Pembe")
        for x in (-1, 1):
            h.box((x * 0.055, 0.135, 0.183), (0.03, 0.035, 0.01), "Koyu")
            h.box((x * 0.115, 0.14, 0.05), (0.03, 0.15, 0.09), "ROOF", rx=0.15)
        hp = (0, by + bh * 0.45, bl / 2 - 0.02)
    else:
        h.box((0, 0.05, 0.05), (0.15, 0.13, 0.13), "WALL")
        h.box((0, 0.022, 0.12), (0.075, 0.05, 0.035), "ROOF")
        h.box((0, 0.045, 0.139), (0.022, 0.016, 0.01), "Pembe")
        for x in (-1, 1):
            h.box((x * 0.04, 0.072, 0.116), (0.028, 0.034, 0.008), "CaliAcik")
            h.box((x * 0.04, 0.072, 0.121), (0.009, 0.03, 0.006), "Koyu")
            c = (x * 0.05, 0.11, 0.04)
            vs = [(c[0] - 0.026, c[1], c[2] - 0.015), (c[0] + 0.026, c[1], c[2] - 0.015), (c[0] + 0.026, c[1], c[2] + 0.015),
                  (c[0] - 0.026, c[1], c[2] + 0.015), (c[0] + x * 0.01, c[1] + 0.065, c[2])]
            h.solid(vs, [(0, 1, 2, 3), (0, 4, 1), (1, 4, 2), (2, 4, 3), (3, 4, 0)], "WALL")
            for q in (-1, 1):
                h.box((x * 0.075, 0.03 + q * 0.008, 0.125), (0.08, 0.003, 0.003), "Cerceve", ry=0.2 * x)
        hp = (0, by + bh * 0.25, bl / 2 - 0.02)
    out["kafa"] = (h, hp)
    t = Part()  # kuyruk -Z'ye uzanır
    if dog:
        t.box((0, 0.07, -0.1), (0.05, 0.05, 0.26), "WALL", rx=0.7)
        t.box((0, 0.18, -0.2), (0.04, 0.04, 0.08), "ROOF", rx=0.7)
    else:
        t.box((0, 0.03, -0.1), (0.03, 0.03, 0.22), "WALL", rx=0.35)
        t.box((0, 0.14, -0.21), (0.028, 0.16, 0.028), "WALL")
        t.box((0, 0.23, -0.205), (0.03, 0.04, 0.03), "ROOF")
    out["kuyruk"] = (t, (0, by + bh * 0.25, -bl / 2 + 0.01))
    lw = 0.065 if dog else 0.04
    k = 0
    for z in (1, -1):
        for x in (-1, 1):
            q = Part()
            q.block(-lw / 2, -leg + lw * 0.7, -lw / 2, lw / 2, 0.02, lw / 2, "WALL")
            q.block(-lw * 0.55, -leg, -lw * 0.5, lw * 0.55, -leg + lw * 0.7, lw * 0.85, "ROOF")
            out["bacak_%d" % k] = (q, (x * (bw / 2 - lw * 0.55), leg, z * (bl / 2 - lw * 0.8)))
            k += 1
    return out


MODELS = {
    "simit_arabasi": simit, "kestane_arabasi": kestane, "balik_tezgahi": balik, "cicek_tezgahi": cicek,
    "bardak_masasi": masa, "bardak": bardak, "gitar": gitar, "saz": saz, "gitar_kilifi": kilif, "futbol_topu": top,
    "kedi": lambda: animal(False), "kopek": lambda: animal(True),
}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in MODELS.items():
        if B.ONLY and name not in B.ONLY:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        mats = B.make_materials()
        for part_name, (part, origin) in fn().items():
            part.to_object(part_name, mats).location = g(*origin)
        bpy.context.view_layer.update()
        B.export(os.path.join(OUT, name + ".glb"))
        tris = sum(len(q.vertices) - 2 for o in bpy.context.scene.objects if o.type == "MESH" for q in o.data.polygons)
        print("SOKAK_OK", name, tris, "ucgen")
        if B.PREVIEW:
            os.makedirs(B.PREVIEW, exist_ok=True)
            B.preview(os.path.join(B.PREVIEW, name))


main()
