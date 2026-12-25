# Asfalt Kaçağı: Karçam Kayak Merkezi'nin modelleri (kayak, baton, snowboard, telesiyej, kayak evi, bayraklar).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/kayak.py -- [--onizleme KLASOR] [--sadece koltuk,direk]
# Çıktı: assets/models/kayak/<ad>.glb. Yardımcılar araclar.py'dendir.
# Biçim: takım -Z'ye bakar. Koltuğun kökü halattaki kıskaçtır (oturma yeri 3.2 m aşağıda), direğin kökü yerdedir
# (makaralar y = 10'da, iki hat x = ±2.4'te), istasyonun halatı y = 3.8'dedir ve +Z'den gelir.

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import araclar as A  # noqa: E402

A.PALETTE[:] = [
    ("Kirmizi", (0.86, 0.14, 0.13)),
    ("KirmiziKoyu", (0.62, 0.09, 0.10)),
    ("Mavi", (0.10, 0.36, 0.84)),
    ("MaviKoyu", (0.06, 0.22, 0.56)),
    ("Sari", (0.99, 0.80, 0.14)),
    ("Turuncu", (0.98, 0.46, 0.12)),
    ("CamGobegi", (0.10, 0.72, 0.76)),
    ("Lacivert", (0.09, 0.12, 0.26)),
    ("Demir", (0.33, 0.36, 0.40)),
    ("DemirKoyu", (0.20, 0.22, 0.26)),
    ("DemirAcik", (0.66, 0.70, 0.74)),
    ("Siyah", (0.07, 0.07, 0.09)),
    ("Ahsap", (0.52, 0.34, 0.20)),
    ("AhsapKoyu", (0.34, 0.21, 0.13)),
    ("AhsapAcik", (0.70, 0.50, 0.31)),
    ("Tas", (0.55, 0.54, 0.53)),
    ("TasKoyu", (0.41, 0.41, 0.42)),
    ("Kar", (0.95, 0.97, 1.00)),
    ("KarGolge", (0.80, 0.86, 0.94)),
    ("Cam", (0.98, 0.86, 0.55)),
    ("CamKoyu", (0.24, 0.34, 0.42)),
    ("Beyaz", (0.93, 0.93, 0.92)),
    ("Havuc", (0.96, 0.50, 0.14)),
    ("Komur", (0.12, 0.12, 0.13)),
    ("Atki", (0.20, 0.56, 0.36)),
]
A.INDEX.clear()
A.INDEX.update({n: i for i, (n, _) in enumerate(A.PALETTE)})
OUT = os.path.join(A.ROOT, "assets", "models", "kayak")
MATS = []


class Part(A.Part):
    def __init__(self):
        super().__init__({})

    def lathe(self, prof, color, n=14, at=(0, 0, 0)):
        vs, fs, info = [], [], []
        for r, y in prof:
            for k in range(n):
                a = math.tau * k / n
                vs.append((at[0] + r * math.cos(a), at[1] + y, at[2] + r * math.sin(a)))
        for s in range(len(prof) - 1):
            for k in range(n):
                j = (k + 1) % n
                fs.append((s * n + k, s * n + j, s * n + n + j, s * n + n + k))
                info.append(s)
        fs.append(tuple(range(n - 1, -1, -1)))
        info.append(0)
        m = (len(prof) - 1) * n
        fs.append(tuple(range(m, m + n)))
        info.append(len(prof) - 2)
        self.solid(vs, fs, lambda i, _n, _c: color(info[i]) if callable(color) else color)

    def limb(self, a, b, r0, r1, color, seg=6):
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        u = d.cross(Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))).normalized()
        w = d.cross(u)
        vs = [tuple(p + (u * math.cos(math.tau * k / seg) + w * math.sin(math.tau * k / seg)) * r) for p, r in ((a, r0), (b, r1)) for k in range(seg)]
        fs = [(k, (k + 1) % seg, seg + (k + 1) % seg, seg + k) for k in range(seg)] + [tuple(range(seg - 1, -1, -1)), tuple(range(seg, 2 * seg))]
        self.solid(vs, fs, color)

    def pipe(self, pts, r, color, seg=6):
        for a, b in zip(pts, pts[1:]):
            self.limb(a, b, r, r, color, seg)

    def ribbon(self, st, t, top, base, edge="DemirKoyu"):
        """Kayak ve tahta: st = [(z, yarı en, y)]; t kalınlık. top(i): üst yüzün rengi."""
        vs, fs, cs = [], [], []
        for z, hw, y in st:
            vs += [(-hw, y, z), (hw, y, z), (hw, y + t, z), (-hw, y + t, z)]
        for i in range(len(st) - 1):
            a, b = i * 4, i * 4 + 4
            for k in range(4):
                j = (k + 1) % 4
                fs.append((a + k, a + j, b + j, b + k))
                cs.append(base if k == 0 else top(i) if k == 2 else edge)
        fs += [(3, 2, 1, 0), tuple(range(len(vs) - 4, len(vs)))]
        cs += [edge, edge]
        self.solid(vs, fs, lambda i, _n, _c: cs[i])

    def prism(self, prof, z0, z1, color):
        """prof: (x, y) çevresi; z0'dan z1'e uzatılır."""
        n = len(prof)
        vs = [(x, y, z) for z in (z0, z1) for x, y in prof]
        fs = [(k, (k + 1) % n, n + (k + 1) % n, n + k) for k in range(n)] + [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))]
        self.solid(vs, fs, color)


def tip(u):
    """Uçların yukarı kıvrılması: u 0..1 uca yakınlık."""
    return 0.0 if u <= 0 else u * u


def ski():
    p = Part()
    st = []
    n = 15
    for i in range(n):
        z = 0.86 - 1.76 * i / (n - 1)
        f, b = max(0.0, (-z - 0.62) / 0.28), max(0.0, (z - 0.74) / 0.12)
        hw = 0.046 + 0.016 * (z / 0.9) ** 2
        hw *= 1.0 - 0.75 * f ** 2.4 - 0.45 * b ** 2
        st.append((z, hw, 0.13 * tip(f) + 0.025 * tip(b)))
    p.ribbon(st, 0.018, lambda i: "Sari" if i in (1, 2) else "Kirmizi" if i < 11 else "Beyaz", "Lacivert")
    p.box((0, 0.04, 0.17), (0.07, 0.045, 0.09), "Siyah")
    p.box((0, 0.04, -0.17), (0.07, 0.045, 0.1), "Siyah")
    # ayakkabı: ayağın çevresini sarar
    p.loft([(0.17, 0.058, 0.03, 0.12, 0.02, 0.01), (0.06, 0.062, 0.03, 0.17, 0.03, 0.01), (-0.06, 0.062, 0.03, 0.14, 0.03, 0.01), (-0.16, 0.05, 0.03, 0.09, 0.02, 0.01)],
           lambda s, k: "Beyaz" if k in (1, 2, 3) else "Lacivert", ("Lacivert", "Lacivert"))
    return p


def pole():
    """Baton: kökü tutamağın ortası, ucu aşağıda."""
    p = Part()
    p.limb((0, 0.09, 0), (0, -0.09, 0), 0.017, 0.014, "Siyah", 7)
    p.limb((0, 0.115, 0), (0, 0.09, 0), 0.013, 0.02, "Siyah", 7)
    p.limb((0, -0.09, 0), (0, -0.98, 0), 0.009, 0.007, "DemirAcik", 6)
    p.limb((0, -0.3, 0), (0, -0.42, 0), 0.0105, 0.0105, "Kirmizi", 6)
    p.lathe([(0.05, -0.92), (0.045, -0.905)], "Siyah", 10)
    p.limb((0, -0.98, 0), (0, -1.03, 0), 0.007, 0.002, "DemirKoyu", 5)
    return p


def board():
    p = Part()
    st = []
    n = 17
    for i in range(n):
        z = 0.80 - 1.60 * i / (n - 1)
        u = max(0.0, (abs(z) - 0.60) / 0.20)
        hw = (0.122 + 0.022 * (z / 0.8) ** 2) * math.sqrt(max(0.0, 1.0 - u ** 2.6 * 0.93))
        st.append((z, hw, 0.12 * tip(u)))
    cols = ["Turuncu", "Turuncu", "Lacivert", "CamGobegi", "CamGobegi", "Lacivert"]
    p.ribbon(st, 0.02, lambda i: cols[i % 6], "Sari", "Siyah")
    for z in (-0.27, 0.27):   # bağlar: ayak tahtaya enine basar
        p.box((0, 0.035, z), (0.21, 0.03, 0.13), "Siyah")
        p.box((-0.09, 0.12, z), (0.03, 0.17, 0.12), "Siyah")
        p.box((0.045, 0.105, z), (0.05, 0.02, 0.125), "Turuncu")
    return p


def chair():
    """İkili koltuk: kökü halattaki kıskaç, oturanlar -Z'ye bakar."""
    p = Part()
    p.box((0, 0.02, 0), (0.14, 0.2, 0.42), "DemirKoyu")
    p.pipe([(0, -0.05, 0), (0, -0.9, 0.12), (0, -1.9, 0.42), (0, -2.35, 0.42)], 0.045, "DemirAcik", 7)
    p.beam((-0.85, -2.35, 0.42), (0.85, -2.35, 0.42), 0.07, 0.07, "DemirAcik")
    for s in (-1, 1):
        p.pipe([(s * 0.82, -2.35, 0.42), (s * 0.82, -3.2, 0.32), (s * 0.82, -3.24, -0.28)], 0.032, "DemirAcik", 6)
        p.pipe([(s * 0.82, -2.92, 0.36), (s * 0.82, -2.92, -0.2)], 0.028, "DemirKoyu", 6)
    p.box((0, -3.19, 0.04), (1.62, 0.09, 0.56), "Kirmizi")
    p.box((0, -3.25, 0.04), (1.66, 0.04, 0.6), "KirmiziKoyu")
    p.box((0, -2.84, 0.36), (1.62, 0.56, 0.08), "Kirmizi", rx=-0.12)
    p.box((0, -2.84, 0.4), (0.06, 0.58, 0.1), "KirmiziKoyu", rx=-0.12)
    return p


def tower():
    p = Part()
    p.lathe([(0.85, -1.5), (0.85, 0.25), (0.6, 0.42)], "Tas", 10)
    p.lathe([(0.34, 0.3), (0.3, 5.0), (0.24, 10.35)], lambda s: "Beyaz" if s else "Demir", 12)
    for y in (0.9, 1.5):
        p.lathe([(0.35, y), (0.35, y + 0.3)], "Sari" if y < 1 else "Siyah", 12)
    p.beam((-2.75, 10.3, 0), (2.75, 10.3, 0), 0.34, 0.3, "Demir")
    p.beam((-1.4, 10.25, 0), (0, 9.2, 0), 0.14, 0.14, "Demir")
    p.beam((1.4, 10.25, 0), (0, 9.2, 0), 0.14, 0.14, "Demir")
    for s in (-1, 1):
        p.box((s * 2.4, 10.02, 0), (0.12, 0.2, 2.3), "DemirKoyu")
        for z in (-0.95, -0.32, 0.32, 0.95):
            p.cyl((s * 2.4, 9.82, z), 0.17, 0.1, "x", "Siyah", 10, "Sari")
    for k in range(17):
        p.box((0.42, 0.7 + k * 0.55, 0), (0.2, 0.03, 0.34), "DemirKoyu")
    p.box((0, 10.5, 0), (5.2, 0.12, 0.5), "Kar")
    return p


def station():
    """Telesiyej istasyonu: halat +Z'den gelir, büyük makara z = -3.4'te. Biniş yeri açıktır."""
    p = Part()
    for s in (-1, 1):
        p.box((s * 0.9, 2.3, -3.4), (0.5, 4.6, 0.7), "Demir")
        p.box((s * 0.9, 0.2, -3.4), (1.1, 0.5, 1.4), "Tas")
    p.lathe([(2.4, 0), (2.4, 0.06), (2.2, 0.1), (2.2, 0.16), (2.4, 0.2), (2.4, 0.26)], lambda s: "Sari" if s in (0, 4) else "Siyah", 28, (0, 3.68, -3.4))
    for k in range(6):
        a = math.tau * k / 6
        p.beam((0, 3.98, -3.4), (2.2 * math.cos(a), 3.98, -3.4 + 2.2 * math.sin(a)), 0.16, 0.08, "DemirAcik")
    # makine dairesi: köşeli gövde, üstünde kar
    p.loft([(1.4, 1.5, 4.5, 5.9, 0.5, 0.35), (0.6, 2.7, 4.4, 6.25, 0.7, 0.4), (-5.4, 2.8, 4.4, 6.35, 0.7, 0.4), (-6.4, 2.2, 4.5, 6.0, 0.6, 0.35)],
           lambda s, k: "Kirmizi" if k in (0, 4) else "Beyaz" if k in (1, 3) else "Beyaz" if k == 2 else "DemirKoyu", ("Kirmizi", "Kirmizi"))
    p.loft([(0.4, 1.9, 6.2, 6.42, 0.12, 0.02), (-2.5, 2.05, 6.3, 6.62, 0.2, 0.02), (-5.6, 1.9, 6.25, 6.45, 0.12, 0.02)], lambda s, k: "Kar", ("Kar", "Kar"))
    for s in (-1, 1):
        p.box((s * 2.72, 5.35, -2.4), (0.16, 0.5, 4.4), "CamKoyu")
    # kumanda kulübesi
    p.box((-5.6, 1.35, -1.6), (2.4, 2.7, 2.6), "Ahsap")
    p.box((-5.6, 1.75, -0.28), (1.7, 1.0, 0.1), "Cam")
    p.box((-4.38, 1.75, -1.6), (0.1, 1.0, 1.6), "Cam")
    p.prism([(-7.1, 2.62), (-4.1, 2.62), (-4.1, 2.82), (-5.6, 3.55), (-7.1, 2.82)], -3.2, 0.0, "AhsapKoyu")
    p.prism([(-7.15, 2.84), (-5.6, 3.6), (-4.05, 2.84), (-4.05, 3.0), (-5.6, 3.8), (-7.15, 3.0)], -3.25, 0.05, "Kar")
    return p


def lodge():
    """Kayak evi: sivri çatılı dağ evi. Ön yüzü +Z; kök tabanın ortası, 14 x 10 m."""
    p = Part()
    p.box((0, 0.35, 0), (14.4, 0.9, 10.4), "Tas")
    p.box((0, 0.72, 6.6), (14.4, 0.16, 3.2), "AhsapAcik")
    for x in (-6.8, -2.3, 2.3, 6.8):
        p.box((x, 0.35, 8.0), (0.26, 0.7, 0.26), "AhsapKoyu")
    p.prism([(-6.6, 0.8), (6.6, 0.8), (6.6, 3.4), (0, 9.0), (-6.6, 3.4)], -4.8, 4.8, "Ahsap")
    for y in (1.35, 1.95, 2.55, 3.15):       # tomruk çizgileri
        for s in (-1, 1):
            p.box((s * 6.63, y, 0), (0.1, 0.12, 9.6), "AhsapKoyu")
        p.box((0, y, -4.83), (13.0, 0.12, 0.1), "AhsapKoyu")
    # çatı ve üstündeki kar
    for s in (-1, 1):
        q = [(s * 8.0, 2.05), (0, 8.95), (0, 9.4), (s * 8.25, 2.35)]
        p.prism(q if s > 0 else q[::-1], -5.9, 6.6, "AhsapKoyu")
        q = [(s * 7.8, 2.62), (0, 9.32), (0, 9.95), (s * 5.0, 5.7), (s * 7.9, 3.05)]
        p.prism(q if s > 0 else q[::-1], -5.7, 6.4, "Kar")
        # balkon altı payandalar
        p.beam((s * 6.6, 1.0, 5.6), (s * 6.6, 3.3, 5.6), 0.3, 0.3, "AhsapKoyu")
    # ön cephe: camlar ve kapı
    p.box((0, 1.95, 4.86), (1.7, 2.4, 0.16), "AhsapKoyu")
    p.box((0, 1.9, 4.95), (1.3, 2.1, 0.08), "Cam")
    for s in (-1, 1):
        p.box((s * 3.6, 2.15, 4.86), (3.0, 1.6, 0.14), "AhsapKoyu")
        for k in (-1, 1):
            p.box((s * 3.6 + k * 0.7, 2.15, 4.95), (1.2, 1.3, 0.06), "Cam")
    p.box((0, 4.0, 5.4), (9.6, 0.16, 1.4), "AhsapAcik")
    for k in range(17):
        p.box((-4.6 + k * 0.575, 4.5, 6.02), (0.09, 0.85, 0.07), "AhsapKoyu")
    p.box((0, 4.95, 6.02), (9.5, 0.1, 0.13), "AhsapKoyu")
    p.box((0, 5.35, 4.86), (5.2, 2.3, 0.14), "AhsapKoyu")
    for k in range(4):
        p.box((-1.86 + k * 1.24, 5.35, 4.95), (1.08, 2.0, 0.06), "Cam")
    p.prism([(-1.9, 6.9), (1.9, 6.9), (0, 8.4)], 4.84, 4.96, "Cam")
    # baca
    p.box((3.6, 7.4, -2.0), (1.1, 4.2, 1.1), "TasKoyu")
    p.box((3.6, 9.55, -2.0), (1.35, 0.25, 1.35), "Tas")
    p.box((3.6, 9.74, -2.0), (1.2, 0.16, 1.2), "Kar")
    # basamaklar
    for k in range(3):
        p.box((0, 0.12 + k * 0.24, 8.95 - k * 0.32), (3.2, 0.24, 0.4), "AhsapAcik")
    # kapının iki yanında kayak rafı
    for s in (-1, 1):
        p.beam((s * 5.4 - 1.1, 1.75, 5.25), (s * 5.4 + 1.1, 1.75, 5.25), 0.1, 0.1, "AhsapKoyu")
        for k in range(5):
            c = ("Kirmizi", "Mavi", "Sari", "CamGobegi", "Turuncu")[k]
            p.box((s * 5.4 - 0.9 + k * 0.45, 1.72, 5.38), (0.1, 1.85, 0.03), c, rx=-0.1)
    return p


def rack():
    """Kayak ve snowboard rafı (zirvede ve pist dibinde)."""
    p = Part()
    for s in (-1, 1):
        p.beam((s * 1.5, 0, 0.5), (s * 1.5, 1.5, 0), 0.12, 0.12, "AhsapKoyu")
        p.beam((s * 1.5, 0, -0.5), (s * 1.5, 1.5, 0), 0.12, 0.12, "AhsapKoyu")
    p.beam((-1.7, 1.45, 0), (1.7, 1.45, 0), 0.12, 0.12, "Ahsap")
    for k in range(6):
        c = ("Kirmizi", "Kirmizi", "Mavi", "Mavi", "Sari", "Sari")[k]
        p.box((-1.35 + k * 0.17 + (k // 2) * 0.08, 0.9, 0.24), (0.1, 1.75, 0.03), c, rx=-0.2)
    for k, c in enumerate(("CamGobegi", "Turuncu")):
        p.box((0.45 + k * 0.6, 0.82, 0.26), (0.28, 1.55, 0.03), c, rx=-0.2)
        p.box((0.45 + k * 0.6, 0.62, 0.32), (0.29, 0.25, 0.03), "Lacivert", rx=-0.2)
    return p


def gate(c, dark):
    def fn():
        """Slalom bayrağı: iki çubuk arasında bez."""
        p = Part()
        for x in (-0.38, 0.38):
            p.limb((x, -0.4, 0), (x, 1.75, 0), 0.022, 0.018, c, 7)
        p.box((0, 1.28, 0), (0.76, 0.62, 0.02), c)
        p.box((0, 1.28, 0), (0.76, 0.12, 0.026), "Beyaz")
        p.lathe([(0.13, -0.05), (0.1, 0.05), (0.03, 0.08)], dark, 8, (-0.38, 0, 0))
        p.lathe([(0.13, -0.05), (0.1, 0.05), (0.03, 0.08)], dark, 8, (0.38, 0, 0))
        return p
    return fn


def arch():
    """Çıkış ve varış takı: 15 m açıklık."""
    p = Part()
    for s in (-1, 1):
        p.box((s * 7.6, 2.6, 0), (0.55, 5.6, 0.55), "Lacivert")
        p.box((s * 7.6, 0.3, 0), (1.1, 1.0, 1.1), "Tas")
        for y in (1.6, 2.6, 3.6):
            p.box((s * 7.6, y, 0), (0.58, 0.4, 0.58), "Sari")
    p.box((0, 5.0, 0), (15.8, 1.3, 0.4), "Lacivert")
    p.box((0, 5.72, 0), (15.9, 0.16, 0.6), "Kar")
    for k in range(26):                        # damalı alt şerit
        p.box((-7.2 + k * 0.576, 4.27, 0), (0.576, 0.2, 0.44), "Beyaz" if k % 2 else "Siyah")
    return p


def snowman():
    p = Part()

    def ball(r, y):
        p.lathe([(r * math.sin(math.pi * k / 8) + 0.004, y - r * math.cos(math.pi * k / 8)) for k in range(9)], "Kar", 14)
    ball(0.62, 0.5)
    ball(0.44, 1.32)
    ball(0.31, 1.92)
    p.limb((0, 1.93, -0.28), (0, 1.9, -0.62), 0.05, 0.008, "Havuc", 7)
    for s in (-1, 1):
        p.box((s * 0.11, 2.03, -0.27), (0.055, 0.055, 0.05), "Komur")
        p.pipe([(s * 0.38, 1.42, 0), (s * 0.85, 1.75, -0.1), (s * 1.02, 2.02, -0.12)], 0.022, "AhsapKoyu", 5)
    for k in range(3):
        p.box((0, 1.12 + k * 0.17, -0.42 - 0.02 * (k == 1)), (0.06, 0.06, 0.05), "Komur")
    p.lathe([(0.34, 1.63), (0.37, 1.69), (0.33, 1.75)], "Atki", 12)
    p.box((0.2, 1.45, -0.36), (0.14, 0.42, 0.05), "Atki", rx=0.15)
    p.lathe([(0.34, 2.16), (0.34, 2.2)], "Lacivert", 12)
    p.lathe([(0.22, 2.18), (0.24, 2.52)], lambda _s: "Lacivert", 12)
    return p


def fence():
    """Pist kenarı ağı: 4 m, turuncu."""
    p = Part()
    for x in (-2, 0):
        p.limb((x, -0.5, 0), (x, 1.25, 0), 0.035, 0.03, "AhsapKoyu", 6)
    for k in range(5):
        p.box((0, 0.3 + k * 0.2, 0), (4.0, 0.06, 0.015), "Turuncu")
    for k in range(13):
        p.box((-1.85 + k * 0.31, 0.7, 0), (0.05, 0.86, 0.012), "Turuncu")
    return p


def main():
    os.makedirs(OUT, exist_ok=True)
    jobs = {"kayak": ski, "baton": pole, "snowboard": board, "koltuk": chair, "direk": tower, "istasyon": station, "kayak_evi": lodge, "raf": rack,
            "bayrak_k": gate("Kirmizi", "KirmiziKoyu"), "bayrak_m": gate("Mavi", "MaviKoyu"), "tak": arch, "kardan_adam": snowman, "ag": fence}
    smooth = {"baton": 50, "direk": 40, "kardan_adam": 60}
    for name, fn in jobs.items():
        if A.ONLY and name not in A.ONLY:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        MATS[:] = [A.make_palette()]
        fn().to_object(name, MATS[0], (0, 0, 0), smooth.get(name, 0))
        A.export(os.path.join(OUT, name + ".glb"))
        print("KAYAK_OK", name, sum(len(q.vertices) - 2 for o in bpy.context.scene.objects if o.type == "MESH" for q in o.data.polygons), "ucgen")
        if A.PREVIEW:
            os.makedirs(A.PREVIEW, exist_ok=True)
            bpy.context.view_layer.update()
            A.preview(os.path.join(A.PREVIEW, name))


main()
