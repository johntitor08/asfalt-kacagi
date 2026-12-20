# Asfalt Kaçağı: tekne modelleri (sürat teknesi, balıkçı teknesi, demirli yelkenli).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/tekneler.py -- [--onizleme KLASOR] [--sadece ad,ad]
# Çıktı: assets/models/araclar/{surat_teknesi,balikci_teknesi,yelkenli}.glb
#
# Biçim (BoatRig'in beklediği): tek "body" ağı, +Z'ye (pruva) bakar; y = 0 su çizgisidir, gövdenin su
# altında kalan kısmı eksi y'dedir. Güverte tabanı su çizgisinin üstündedir (içine su girmiş görünmesin).
# Boya rengi araclar.py paletindeki "Boya"dır. Bütün parçalar kapalı katıdır (yüz yönleri doğru çıksın).

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import araclar as A  # noqa: E402

for nm, c in (("Ahsap", (0.56, 0.37, 0.21)), ("AhsapKoyu", (0.36, 0.23, 0.14)), ("Can", (0.95, 0.38, 0.06)),
              ("Ag", (0.16, 0.36, 0.30)), ("Yelken", (0.93, 0.91, 0.84)), ("Zehirli", (0.42, 0.12, 0.10))):
    A.INDEX[nm] = len(A.PALETTE)
    A.PALETTE.append((nm, c))

CAR = {}


def loft(p, rings, colors, caps):
    """rings: kıçtan başa kapalı çokgen kesitler (hepsi aynı köşe sayısında); colors: kenar başına renk."""
    n = len(rings[0])
    verts = [v for r in rings for v in r]
    faces, info = [], []
    for s in range(len(rings) - 1):
        for k in range(n):
            j = (k + 1) % n
            faces.append((s * n + k, s * n + j, (s + 1) * n + j, (s + 1) * n + k))
            info.append(colors[k])
    faces.append(tuple(range(n - 1, -1, -1)))
    info.append(caps[0])
    b = (len(rings) - 1) * n
    faces.append(tuple(range(b, b + n)))
    info.append(caps[1])
    p.solid(verts, faces, lambda i, nrm, c: info[i])


class Hull:
    """Gövde kesitleri: (z, küpeşte yarı eni, küpeşte y, köşe yarı eni, köşe y, omurga y)."""

    def __init__(self, st):
        self.st = st

    def at(self, z):
        st = self.st
        if z <= st[0][0]:
            return st[0][1:]
        for a, b in zip(st, st[1:]):
            if a[0] <= z <= b[0]:
                k = (z - a[0]) / (b[0] - a[0])
                return tuple(x + (y - x) * k for x, y in zip(a[1:], b[1:]))
        return st[-1][1:]

    def side(self, z, y):
        """z kesitinde y yüksekliğindeki dış yarı en."""
        hb, ys, hc, yc, yk = self.at(z)
        if y >= yc:
            k = (y - yc) / max(ys - yc, 1e-4)
            return hc + (hb - hc) * min(k, 1.0)
        k = (y - yk) / max(yc - yk, 1e-4)
        return hc * max(k, 0.02)

    def zs(self, a, b):
        return sorted({a, b} | {s[0] for s in self.st if a < s[0] < b})

    def lower(self, p, z0, z1, floor, side, bottom, deck, caps):
        """Tabana (floor) kadar dolu alt gövde."""
        rings = []
        for z in self.zs(z0, z1):
            hb, ys, hc, yc, yk = self.at(z)
            hf = self.side(z, floor)
            yc = min(yc, floor - 0.02)
            hc = min(hc, hf)
            rings.append([(0, yk, z), (hc, yc, z), (hf, floor, z), (-hf, floor, z), (-hc, yc, z)])
        loft(p, rings, [bottom, side, deck, side, bottom], caps)

    def bow(self, p, z0, z1, side, bottom, deck, caps, crown=0.06):
        """Küpeşteye kadar dolu baş kısım (güverteli)."""
        rings = []
        for z in self.zs(z0, z1):
            hb, ys, hc, yc, yk = self.at(z)
            rings.append([(0, yk, z), (hc, yc, z), (hb, ys, z), (hb * 0.5, ys + crown, z), (-hb * 0.5, ys + crown, z), (-hb, ys, z), (-hc, yc, z)])
        loft(p, rings, [bottom, side, deck, deck, deck, side, bottom], caps)

    def walls(self, p, z0, z1, floor, t, side, inner, top):
        """Kokpitin iki yanındaki kalın küpeşte duvarları."""
        for s in (1, -1):
            rings = []
            for z in self.zs(z0, z1):
                hb, ys = self.at(z)[:2]
                hf = self.side(z, floor - 0.05)
                rings.append([(s * hf, floor - 0.05, z), (s * hb, ys, z), (s * (hb - t), ys, z), (s * (hf - t), floor - 0.05, z)])
            loft(p, rings, [side, top, inner, inner], (inner, inner))

    def rail(self, p, z0, z1, dy, w, h, color, out=0.01):
        """Küpeşte boyunca şerit (usturmaça)."""
        zs = self.zs(z0, z1)
        for s in (1, -1):
            for a, b in zip(zs, zs[1:]):
                pa = (s * (self.side(a, self.at(a)[1] + dy) + out), self.at(a)[1] + dy, a)
                pb = (s * (self.side(b, self.at(b)[1] + dy) + out), self.at(b)[1] + dy, b)
                p.beam(pa, pb, w, h, color)


def seat(p, x, y, z, w=0.5):
    p.box((x, y + 0.2, z), (w * 0.7, 0.4, 0.34), "Tampon")
    p.box((x, y + 0.44, z), (w, 0.12, 0.48), "Beyaz")
    p.box((x, y + 0.72, z - 0.24), (w, 0.5, 0.12), "Beyaz", rx=-0.15)
    p.box((x, y + 0.72, z - 0.165), (w * 0.55, 0.4, 0.04), "Koyu", rx=-0.15)


def helm(p, x, y, z, r=0.17):
    """Dümen simidi: yatık halka ve kollar."""
    seg = 10
    tilt = 0.6
    pts = []
    for k in range(seg):
        a = 2 * math.pi * k / seg
        u, v = r * math.cos(a), r * math.sin(a)
        pts.append((x + u, y + v * math.cos(tilt), z + v * math.sin(tilt)))
    for a, b in zip(pts, pts[1:] + pts[:1]):
        p.beam(a, b, 0.03, 0.03, "Koyu")
    for k in (0, 3, 7):
        p.beam((x, y, z), pts[k], 0.025, 0.02, "Krom")
    p.beam((x, y, z), (x, y - 0.1, z + 0.16), 0.04, 0.04, "Koyu")


def surat(p):
    h = Hull([
        (-3.0, 1.08, 0.64, 0.95, -0.04, -0.34),
        (-1.4, 1.15, 0.66, 1.00, -0.04, -0.38),
        (0.4, 1.15, 0.72, 0.97, 0.00, -0.38),
        (1.6, 0.95, 0.82, 0.70, 0.14, -0.24),
        (2.5, 0.58, 0.93, 0.34, 0.38, 0.08),
        (3.2, 0.06, 1.03, 0.03, 0.82, 0.74)])
    fl, zc = 0.14, 0.95
    h.lower(p, -3.0, zc, fl, "P", "Beyaz", "Ahsap", ("P", "P"))
    h.walls(p, -3.0, zc, fl, 0.12, "P", "Beyaz", "Beyaz")
    h.bow(p, zc, 3.2, "P", "Beyaz", "Beyaz", ("Beyaz", "P"))
    h.rail(p, -3.0, 3.15, -0.05, 0.05, 0.09, "Koyu", 0.015)
    h.rail(p, -3.0, 2.6, -0.26, 0.012, 0.07, "Beyaz", 0.004)
    # kıç aynası
    p.box((0, 0.36, -2.96), (2.1, 0.5, 0.1), "P")
    p.box((0, 0.62, -2.96), (2.12, 0.05, 0.14), "Beyaz")
    # güverte çizgileri
    for k in range(-3, 4):
        p.box((k * 0.26, fl + 0.004, -1.0), (0.014, 0.008, 3.8), "AhsapKoyu")
    p.box((0, 0.92, 2.0), (0.42, 0.05, 0.46), "Koyu")                      # baş ambar kapağı
    for s in (1, -1):                                                      # baş korkuluğu
        pts = [(s * 0.96, 0.82, 1.4), (s * 0.82, 1.1, 1.7), (s * 0.48, 1.22, 2.5), (0.0, 1.3, 3.05)]
        for a, b in zip(pts, pts[1:]):
            p.beam(a, b, 0.035, 0.035, "Krom")
        p.beam((s * 0.5, 0.95, 2.48), pts[2], 0.03, 0.03, "Krom")
        p.box((s * 0.8, 0.84, -2.7), (0.08, 0.1, 0.22), "Krom")            # koç boynuzu
    # konsol ve ön cam
    p.box((0, 0.36, 0.8), (1.6, 0.44, 0.22), "Beyaz")
    p.box((0, 0.68, 0.82), (1.92, 0.26, 0.26), "Beyaz")
    p.box((0, 0.84, 0.74), (1.9, 0.08, 0.4), "Koyu", rx=0.25)
    for x in (0.28, 0.5, 0.72):
        p.cyl((x, 0.9, 0.62), 0.07, 0.03, "z", "Krom", seg=10, cap="Koyu")
    gl = [(-0.98, 0.8, 1.02), (0.98, 0.8, 1.02), (0.84, 1.3, 0.62), (-0.84, 1.3, 0.62)]
    vs = gl + [(x, y + 0.01, z + 0.035) for x, y, z in gl]
    p.solid(vs, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "Cam")
    p.beam(gl[3], gl[2], 0.05, 0.05, "Krom")
    for s in (1, -1):
        p.beam((s * 0.98, 0.78, 1.03), (s * 0.84, 1.31, 0.62), 0.05, 0.05, "Krom")
        sd = [(s * 1.0, 0.74, 1.0), (s * 1.06, 0.72, 0.2), (s * 0.84, 1.3, 0.6)]   # yan camlar
        p.solid(sd + [(x - s * 0.03, y, z) for x, y, z in sd], [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "Cam")
        p.beam(sd[1], sd[2], 0.035, 0.035, "Krom")
    helm(p, 0.5, 0.92, 0.5)
    seat(p, 0.5, fl, -0.15)
    seat(p, -0.5, fl, -0.15)
    # arka koltuk ve güneşlenme minderi
    p.box((0, fl + 0.2, -1.95), (1.8, 0.4, 0.5), "Beyaz")
    p.box((0, fl + 0.44, -1.95), (1.8, 0.1, 0.5), "P")
    p.box((0, fl + 0.5, -2.4), (1.86, 0.5, 0.5), "Beyaz")
    p.box((0, fl + 0.78, -2.45), (1.8, 0.08, 0.55), "PK")
    # dıştan takma motor
    p.box((0, 0.45, -3.12), (0.36, 0.5, 0.2), "Tampon")
    p.box((0, 0.98, -3.3), (0.46, 0.5, 0.56), "Koyu")
    p.box((0, 1.25, -3.3), (0.4, 0.06, 0.48), "Tampon")
    p.box((0, 1.0, -3.3), (0.475, 0.08, 0.575), "P")
    p.box((0, 0.2, -3.3), (0.16, 1.1, 0.26), "Koyu")
    p.box((0, -0.28, -3.36), (0.34, 0.04, 0.42), "Koyu")
    p.cyl((0, -0.46, -3.34), 0.08, 0.5, "z", "Koyu", seg=8)
    for k in range(3):
        a = 2 * math.pi * k / 3
        p.beam((0, -0.46, -3.6), (0.2 * math.cos(a), -0.46 + 0.2 * math.sin(a), -3.62), 0.12, 0.02, "Krom")
    # arka kemer (seyir feneri ve anten)
    for s in (1, -1):
        p.beam((s * 1.02, 0.66, -1.4), (s * 0.9, 1.62, -1.75), 0.07, 0.07, "Beyaz")
    p.beam((0.93, 1.62, -1.75), (-0.93, 1.62, -1.75), 0.07, 0.09, "Beyaz")
    p.beam((0.6, 1.64, -1.75), (0.6, 2.5, -1.95), 0.02, 0.02, "Koyu")


def balikci(p):
    h = Hull([
        (-4.0, 1.05, 1.02, 0.80, 0.10, -0.40),
        (-2.6, 1.42, 0.92, 1.12, -0.02, -0.58),
        (0.0, 1.52, 0.90, 1.22, -0.05, -0.62),
        (2.0, 1.36, 1.06, 1.00, 0.05, -0.55),
        (3.3, 0.82, 1.36, 0.46, 0.30, -0.30),
        (4.3, 0.08, 1.75, 0.04, 0.95, 0.40)])
    fl, zc = 0.3, 2.5
    h.lower(p, -4.0, zc, fl, "P", "Zehirli", "Ahsap", ("P", "P"))
    h.walls(p, -4.0, zc, fl, 0.14, "P", "Beyaz", "Ahsap")
    h.bow(p, zc, 4.3, "P", "Zehirli", "Ahsap", ("Beyaz", "P"))
    p.box((0, 0.66, -3.94), (2.0, 0.74, 0.14), "P")
    p.box((0, 1.03, -3.94), (2.1, 0.07, 0.2), "Ahsap")
    h.rail(p, -4.0, 4.25, -0.12, 0.06, 0.1, "Beyaz", 0.02)
    h.rail(p, -4.0, 4.1, -0.34, 0.07, 0.05, "AhsapKoyu", 0.02)
    p.beam((0, 1.6, 4.2), (0, 2.05, 4.55), 0.12, 0.16, "AhsapKoyu")           # baş bodoslaması
    for k in range(-4, 5):
        p.box((k * 0.28, fl + 0.004, -0.7), (0.014, 0.008, 6.3), "AhsapKoyu")
    # kaptan köşkü: direkler, yarım duvarlar, tavan (pencereler açık)
    x0, zb, zf = 0.86, -2.2, -0.3
    p.box((0, fl + 0.46, zf), (x0 * 2, 0.92, 0.08), "Beyaz")
    for s in (1, -1):
        p.box((s * x0, fl + 0.46, (zb + zf) / 2), (0.08, 0.92, zf - zb), "Beyaz")
        for z in (zb, zf):
            p.box((s * x0, fl + 1.36, z), (0.1, 0.98, 0.1), "Beyaz")
        p.box((s * x0, fl + 1.36, (zb + zf) / 2 + 0.1), (0.07, 0.98, 0.07), "Beyaz")
        p.cyl((s * (x0 + 0.1), fl + 0.6, -1.5), 0.26, 0.09, "x", "Can", seg=14)        # can simidi
        p.cyl((s * (x0 + 0.1), fl + 0.6, -1.5), 0.14, 0.095, "x", "Beyaz", seg=14)
    p.box((0, fl + 0.93, zf + 0.03), (x0 * 2 + 0.1, 0.06, 0.2), "Ahsap")
    p.box((0, fl + 1.36, zf), (0.07, 0.98, 0.07), "Beyaz")
    p.box((0, fl + 1.92, (zb + zf) / 2), (2.1, 0.1, zf - zb + 0.5), "P")
    p.box((0, fl + 1.99, (zb + zf) / 2), (1.9, 0.06, zf - zb + 0.3), "Beyaz")
    p.box((0, fl + 0.62, zf - 0.2), (1.5, 0.3, 0.3), "Ahsap")                          # dümen tezgâhı
    helm(p, 0.0, fl + 0.98, zf - 0.42, 0.2)
    p.box((0.5, fl + 0.86, zf - 0.2), (0.3, 0.2, 0.1), "Koyu")                         # balık bulucu
    # direk, bumba ve vinç
    p.cyl((0, fl + 2.12, -0.7), 0.1, 0.24, "z", "Far", seg=10)                         # projektör
    p.beam((0, fl, 0.55), (0, 4.3, 0.55), 0.13, 0.13, "AhsapKoyu")
    p.beam((0, 1.5, 0.6), (0, 3.3, 2.9), 0.09, 0.09, "AhsapKoyu")
    p.beam((0, 4.2, 0.55), (0, 3.3, 2.9), 0.02, 0.02, "Koyu")
    p.beam((0, 4.2, 0.55), (0, 1.8, 4.3), 0.02, 0.02, "Koyu")
    for s in (1, -1):
        p.beam((0, 4.0, 0.55), (s * 1.45, 0.95, 0.2), 0.02, 0.02, "Koyu")
    p.beam((0, 3.3, 2.9), (0, 2.0, 2.9), 0.02, 0.02, "Koyu")
    p.box((0, 1.95, 2.9), (0.12, 0.14, 0.12), "Krom")
    p.box((0, 4.35, 0.55), (0.12, 0.14, 0.12), "Far")
    # balık kasaları ve ağ
    for x, z, y in ((0.75, 1.5, 0), (0.75, 0.95, 0), (0.72, 1.2, 0.26)):
        p.box((x, fl + 0.13 + y, z), (0.62, 0.25, 0.46), "Stop" if y else "BoyaKoyu")
        p.box((x, fl + 0.26 + y, z), (0.52, 0.02, 0.36), "Krom")
    for x, y, z, r in ((-0.7, 0.16, 1.5, 0.42), (-0.5, 0.2, 1.1, 0.36), (-0.75, 0.34, 1.25, 0.3)):
        p.cyl((x, fl + y, z), r, 0.36, "z", "Ag", seg=9)
    for k in range(6):
        p.box((-1.0 + k * 0.16, fl + 0.5 + 0.05 * (k % 2), 1.3 + 0.12 * (k % 3)), (0.1, 0.1, 0.1), "Can")
    # kıç: ağ makarası
    p.cyl((0, fl + 0.62, -3.2), 0.3, 1.1, "x", "Ag", seg=12)
    for s in (1, -1):
        p.cyl((s * 0.6, fl + 0.62, -3.2), 0.42, 0.06, "x", "Krom", seg=12)
        p.box((s * 0.7, fl + 0.32, -3.2), (0.08, 0.64, 0.14), "Tampon")
    # yanlarda lastik usturmaçalar
    for s in (1, -1):
        for z in (-1.8, 1.2):
            x = s * (h.side(z, 0.55) + 0.1)
            p.cyl((x, 0.52, z), 0.28, 0.14, "x", "Lastik", seg=12)
            p.cyl((x, 0.52, z), 0.13, 0.15, "x", "Alt", seg=12)


def yelkenli(p):
    h = Hull([
        (-3.9, 0.82, 0.78, 0.62, 0.16, 0.02),
        (-2.0, 1.22, 0.74, 0.96, -0.04, -0.42),
        (0.4, 1.32, 0.78, 1.02, -0.06, -0.5),
        (2.4, 0.86, 0.92, 0.55, 0.08, -0.3),
        (4.2, 0.05, 1.12, 0.03, 0.75, 0.5)])
    h.lower(p, -3.9, -1.3, 0.24, "P", "Zehirli", "Ahsap", ("P", "P"))
    h.walls(p, -3.9, -1.3, 0.24, 0.16, "P", "Beyaz", "Ahsap")
    h.bow(p, -1.3, 4.2, "P", "Zehirli", "Ahsap", ("Beyaz", "P"))
    p.box((0, 0.5, -3.84), (1.6, 0.54, 0.12), "P")
    h.rail(p, -3.9, 4.15, -0.06, 0.04, 0.08, "Beyaz", 0.012)
    # kamara
    rings = [[(0.86, 0.74, -1.3), (0.72, 1.28, -1.3), (-0.72, 1.28, -1.3), (-0.86, 0.74, -1.3)],
             [(0.84, 0.76, 0.9), (0.68, 1.26, 0.8), (-0.68, 1.26, 0.8), (-0.84, 0.76, 0.9)],
             [(0.6, 0.86, 2.0), (0.46, 1.02, 1.9), (-0.46, 1.02, 1.9), (-0.6, 0.86, 2.0)]]
    loft(p, rings, ["Beyaz"] * 4, ("Beyaz", "Beyaz"))
    for s in (1, -1):
        for z in (-0.8, -0.1, 0.6):
            p.box((s * 0.79, 1.02, z), (0.06, 0.2, 0.42), "Cam")
    p.box((0, 0.98, -1.33), (0.5, 0.6, 0.06), "AhsapKoyu")
    # direk, bumba, toplanmış ana yelken, ön yelken
    p.beam((0, 0.9, 0.95), (0, 9.6, 0.95), 0.12, 0.12, "Krom")
    p.beam((0, 1.75, 0.95), (0, 1.75, -3.0), 0.09, 0.09, "Krom")
    p.beam((0, 1.93, 0.85), (0, 1.9, -2.9), 0.2, 0.24, "Yelken")
    for z in (0.3, -0.6, -1.5, -2.4):
        p.box((0, 1.92, z), (0.22, 0.27, 0.05), "P")
    p.beam((0, 9.4, 0.95), (0, 1.2, 4.1), 0.07, 0.07, "Yelken")
    p.beam((0, 9.5, 0.95), (0, 0.8, -3.85), 0.015, 0.015, "Koyu")
    for s in (1, -1):
        p.beam((s * 0.7, 6.0, 0.95), (0, 6.0, 0.95), 0.04, 0.03, "Krom")
        p.beam((0, 9.4, 0.95), (s * 0.7, 6.0, 0.95), 0.015, 0.015, "Koyu")
        p.beam((s * 0.7, 6.0, 0.95), (s * 1.25, 0.8, 0.8), 0.015, 0.015, "Koyu")
        pts = [(s * 0.1, 1.65, 4.1), (s * 0.8, 1.4, 2.4), (s * 1.26, 1.32, 0.3), (s * 1.16, 1.3, -2.0), (s * 0.78, 1.34, -3.8)]
        for a, b in zip(pts, pts[1:]):
            p.beam(a, b, 0.02, 0.02, "Krom")
        for q in pts[1:]:
            p.beam((q[0], 0.72, q[2]), q, 0.025, 0.025, "Krom")
    helm(p, 0.0, 1.05, -2.7, 0.3)
    p.box((0, 0.62, -2.6), (0.2, 0.76, 0.16), "Beyaz")


def main():
    for name, fn in (("surat_teknesi", surat), ("balikci_teknesi", balikci), ("yelkenli", yelkenli)):
        if A.ONLY and name not in A.ONLY:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        mat = A.make_palette()
        b = A.Part(CAR)
        fn(b)
        b.to_object("body", mat)
        A.export(os.path.join(A.OUT, name + ".glb"))
        print("TEKNE_OK", name, sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH"), "yuz")
        if A.PREVIEW:
            os.makedirs(A.PREVIEW, exist_ok=True)
            A.preview(os.path.join(A.PREVIEW, name))


main()
