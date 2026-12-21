# Asfalt Kaçağı: ada canavarlarının modelleri (Kızıltepe'nin ejderhası, yuvası, Harabe Adası'nın mezarları).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/canavarlar.py -- [--onizleme KLASOR]
# Çıktı: assets/models/canavar/ejderha.glb, yuva.glb, mezar_1.glb, mezar_2.glb, mezar_3.glb. Yardımcılar araclar.py'dendir.
# Biçim: ejderhanın burnu -Z'ye bakar, kökü gövdesinin ortasındadır. Eklemler iç içe boş düğümlerdir, hepsini oyun
# (scripts/dragon.gd) kodla döndürür: boyun1 > boyun2 > boyun3 > kafa > cene, kuyruk1 > ... > kuyruk4,
# kanat_sol > kanat_sol_uc, kanat_sag > kanat_sag_uc, bacak_on_sol ... Her düğümün konumu kendi eklemidir.
# "goz" malzemesi oyunda parlar, diğer bütün yüzler tek palet dokusunu kullanır. Kökler: yuva ve mezar zemindedir.

import math
import os
import random
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import araclar as A  # noqa: E402

A.PALETTE[:] = [
    ("Pul", (0.42, 0.09, 0.07)),
    ("PulKoyu", (0.24, 0.05, 0.06)),
    ("PulAcik", (0.58, 0.16, 0.08)),
    ("Karin", (0.80, 0.56, 0.30)),
    ("KarinKoyu", (0.64, 0.42, 0.22)),
    ("Zar", (0.66, 0.22, 0.09)),
    ("ZarKoyu", (0.48, 0.13, 0.07)),
    ("Boynuz", (0.86, 0.80, 0.66)),
    ("Pence", (0.13, 0.11, 0.11)),
    ("Agiz", (0.50, 0.08, 0.10)),
    ("Goz", (1.00, 0.78, 0.10)),
    ("Dal", (0.27, 0.19, 0.13)),
    ("DalKoyu", (0.17, 0.12, 0.09)),
    ("Kaya", (0.27, 0.20, 0.19)),
    ("KayaAcik", (0.36, 0.28, 0.25)),
    ("Kemik", (0.88, 0.85, 0.76)),
    ("Altin", (0.95, 0.70, 0.18)),
    ("Yumurta", (0.52, 0.24, 0.30)),
    ("YumurtaBenek", (0.30, 0.12, 0.18)),
    ("Tas", (0.52, 0.52, 0.49)),
    ("TasKoyu", (0.38, 0.39, 0.37)),
    ("Yosun", (0.31, 0.40, 0.22)),
    ("Toprak", (0.25, 0.19, 0.13)),
    ("ToprakKoyu", (0.16, 0.12, 0.09)),
    ("Ahsap", (0.44, 0.27, 0.13)),
    ("AhsapKoyu", (0.32, 0.19, 0.09)),
    ("Demir", (0.21, 0.22, 0.25)),
]
A.INDEX.clear()
A.INDEX.update({n: i for i, (n, _) in enumerate(A.PALETTE)})
OUT = os.path.join(A.ROOT, "assets", "models", "canavar")
MATS = []


class Part(A.Part):
    def __init__(self):
        super().__init__({})

    def tube(self, rings, color, caps=("Pul", "Pul")):
        """rings: [(merkez, yarı_en, yarı_boy)] sekizgen kesitler; color(halka, kenar). Kenarlar: 1-2 üst, 5-6 alt."""
        vs, fs, info = [], [], []
        for (cx, cy, cz), hw, hh in rings:
            for k in range(8):
                a = math.tau * (k + 0.5) / 8
                vs.append((cx + hw * math.cos(a), cy + hh * math.sin(a), cz))
        for s in range(len(rings) - 1):
            for k in range(8):
                j = (k + 1) % 8
                fs.append((s * 8 + k, s * 8 + j, s * 8 + 8 + j, s * 8 + 8 + k))
                info.append((s, k))
        fs.append(tuple(range(7, -1, -1)))
        n = (len(rings) - 1) * 8
        fs.append(tuple(range(n, n + 8)))
        info += ["a", "b"]
        self.solid(vs, fs, lambda i, _n, _c: caps[0] if info[i] == "a" else caps[1] if info[i] == "b" else color(*info[i]))

    def spike(self, base, tip, w, d, color):
        """Dört yüzlü diken: tabanı base'te (x'te w, z'de d), ucu tip'te."""
        x, y, z = base
        vs = [(x - w, y, z - d), (x + w, y, z - d), (x + w, y, z + d), (x - w, y, z + d), tip]
        self.solid(vs, [(3, 2, 1, 0), (0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], color)

    def limb(self, a, b, r0, r1, color, seg=6):
        a, b = A.Vector(a), A.Vector(b)
        d = (b - a).normalized()
        u = d.cross(A.Vector((0, 0, 1)) if abs(d.z) < 0.9 else A.Vector((1, 0, 0))).normalized()
        w = d.cross(u)
        vs = [tuple(p + (u * math.cos(math.tau * k / seg) + w * math.sin(math.tau * k / seg)) * r) for p, r in ((a, r0), (b, r1)) for k in range(seg)]
        fs = [(k, (k + 1) % seg, seg + (k + 1) % seg, seg + k) for k in range(seg)] + [tuple(range(seg - 1, -1, -1)), tuple(range(seg, 2 * seg))]
        self.solid(vs, fs, color)

    def blob(self, c, r, color, seg=7, rows=4, jitter=0.0, rnd=None):
        """Yassılabilen, isteğe bağlı eğri büğrü küre: r = (x, y, z)."""
        vs = [(c[0], c[1] - r[1], c[2])]
        for i in range(1, rows):
            t = math.pi * i / rows
            for k in range(seg):
                a = math.tau * (k + 0.5 * (i % 2)) / seg
                j = 1.0 + (rnd.uniform(-jitter, jitter) if rnd else 0.0)
                vs.append((c[0] + r[0] * math.sin(t) * math.cos(a) * j, c[1] - r[1] * math.cos(t) * j, c[2] + r[2] * math.sin(t) * math.sin(a) * j))
        vs.append((c[0], c[1] + r[1], c[2]))
        fs = [(0, 1 + k, 1 + (k + 1) % seg) for k in range(seg)]
        for i in range(rows - 2):
            o, q = 1 + i * seg, 1 + (i + 1) * seg
            for k in range(seg):
                j = (k + 1) % seg
                if i % 2 == 1:
                    fs += [(o + k, o + j, q + k), (o + j, q + j, q + k)]
                else:
                    fs += [(o + k, o + j, q + j), (o + k, q + j, q + k)]
        o = 1 + (rows - 2) * seg
        fs += [(o + k, len(vs) - 1, o + (k + 1) % seg) for k in range(seg)]
        self.solid(vs, fs, color)

    def node(self, name, at, parent=None):
        """Ağı name adıyla kurar; at eklemin ebeveyne göre yeridir."""
        ob = self.to_object(name, MATS[0], at)
        if parent:
            ob.parent = parent
        return ob


def hide(s, k):  # gövde, boyun ve kuyruk derisi: sırt koyu, yanlar kızıl, karın sarımsı
    if k in (5, 6):
        return "Karin" if s % 2 == 0 else "KarinKoyu"
    if k in (1, 2):
        return "PulKoyu"
    return "Pul" if s % 2 == 0 else "PulAcik"


def ridge(p, pts, h):
    for (y, z), k in zip(pts, range(len(pts))):
        hh = h * (1.0 if k % 2 == 0 else 0.72)
        p.spike((0, y - 0.06, z), (0, y + hh, z + hh * 0.75), 0.07, 0.2, "Boynuz" if k % 2 == 0 else "PulKoyu")


def body():
    p = Part()
    p.tube([((0, 0.25, -2.5), 0.52, 0.55), ((0, 0.12, -1.8), 0.92, 0.95), ((0, 0.0, -0.8), 1.15, 1.2),
            ((0, 0.0, 0.5), 1.02, 1.08), ((0, 0.08, 1.6), 0.78, 0.82), ((0, 0.18, 2.5), 0.5, 0.52)], hide)
    ridge(p, [(0.98, -1.9), (1.1, -1.1), (1.14, -0.3), (1.08, 0.5), (0.95, 1.3), (0.74, 2.1)], 0.5)
    for s in (1, -1):  # kürek ve kalça kasları
        p.blob((s * 0.92, 0.45, -1.25), (0.5, 0.55, 0.85), "PulAcik")
        p.blob((s * 0.78, -0.25, 1.35), (0.45, 0.7, 0.75), "PulAcik")
    return p


def neck(r0, r1, length, h):
    p = Part()
    m = (r0 + r1) / 2
    p.tube([((0, 0, 0.12), r0, r0), ((0, 0.02, -length * 0.5), m, m), ((0, 0, -length - 0.08), r1, r1)], hide)
    ridge(p, [(r0 * 0.92, -length * 0.22), (r1 * 0.95, -length * 0.72)], h)
    return p


def tail(r0, r1, length, h, last=False):
    p = Part()
    m = (r0 + r1) / 2
    p.tube([((0, 0, -0.12), r0, r0), ((0, 0, length * 0.5), m, m), ((0, 0, length + 0.08), r1, r1)], hide)
    if h:
        ridge(p, [(r0 * 0.9, length * 0.25), (r1 * 0.95, length * 0.75)], h)
    if last:  # ok biçimli kuyruk ucu
        z = length
        p.solid([(0, 0.05, z - 0.3), (0.62, 0, z + 0.35), (0, 0.05, z + 1.35), (-0.62, 0, z + 0.35), (0, -0.05, z + 0.3), (0, 0.16, z + 0.3)],
                [(0, 1, 5), (1, 2, 5), (2, 3, 5), (3, 0, 5), (1, 0, 4), (2, 1, 4), (3, 2, 4), (0, 3, 4)], "PulKoyu")
    return p


def head():
    p = Part()
    p.tube([((0, 0.05, 0.25), 0.36, 0.34), ((0, 0.14, -0.25), 0.5, 0.42), ((0, 0.14, -0.7), 0.44, 0.36),
            ((0, 0.06, -1.25), 0.29, 0.22), ((0, 0.04, -1.75), 0.24, 0.18), ((0, 0.02, -1.95), 0.15, 0.1)],
           lambda s, k: "Agiz" if k in (5, 6) and s > 0 else ("PulKoyu" if k in (1, 2) else "Pul"))
    for s in (1, -1):
        # kaşlar, burun delikleri, boynuzlar, yanak dikenleri
        p.beam((s * 0.42, 0.42, -0.1), (s * 0.3, 0.36, -0.95), 0.16, 0.13, "PulKoyu")
        p.box((s * 0.12, 0.2, -1.78), (0.1, 0.1, 0.16), "Pence")
        p.limb((s * 0.26, 0.42, 0.05), (s * 0.44, 0.78, 0.65), 0.13, 0.085, "Boynuz")
        p.limb((s * 0.44, 0.78, 0.65), (s * 0.5, 0.86, 1.35), 0.085, 0.01, "Boynuz")
        p.limb((s * 0.42, 0.1, 0.1), (s * 0.72, 0.12, 0.6), 0.09, 0.01, "Boynuz")
        p.limb((s * 0.4, -0.1, 0.05), (s * 0.62, -0.16, 0.45), 0.07, 0.01, "Boynuz")
        for k in range(5):  # üst dişler
            z = -0.75 - k * 0.24
            x = 0.33 - 0.032 * k
            p.spike((s * x, -0.09, z), (s * x * 0.96, -0.34 if k in (1, 3) else -0.25, z - 0.02), 0.035, 0.045, "Kemik")
    return p


def eyes():
    p = Part()
    for s in (1, -1):
        p.box((s * 0.435, 0.26, -0.55), (0.09, 0.13, 0.24), "Goz")
    return p


def jaw():
    p = Part()
    p.tube([((0, -0.02, 0.1), 0.34, 0.15), ((0, -0.05, -0.5), 0.33, 0.15), ((0, -0.03, -1.1), 0.22, 0.1), ((0, 0.0, -1.55), 0.12, 0.06)],
           lambda s, k: "Agiz" if k in (1, 2) else ("Karin" if k in (5, 6) else "Pul"))
    for s in (1, -1):
        for k in range(4):
            z = -0.55 - k * 0.27
            x = 0.25 - 0.035 * k
            p.spike((s * x, 0.05, z), (s * x, 0.27 if k == 3 else 0.2, z), 0.032, 0.042, "Kemik")
    p.solid([(-0.1, 0.12, -0.1), (0.1, 0.12, -0.1), (0.07, 0.15, -1.0), (-0.07, 0.15, -1.0), (0, 0.17, -1.3)],
            [(0, 1, 2, 3), (3, 2, 4)], "Agiz")  # dil
    for z in (-0.4, -0.85):
        p.spike((0, -0.16, z), (0, -0.42, z + 0.2), 0.05, 0.1, "Boynuz")
    return p


def membrane(p, pts, s):
    """Zarın iki yüzü: noktalar (x, z), y hafif kamburlu. s: yan (sol = -1)."""
    up = [(s * x, y + 0.02, z) for x, y, z in pts]
    lo = [(s * x, y - 0.02, z) for x, y, z in pts]
    n = len(pts)
    vs = up + lo
    mid = (sum(v[0] for v in up) / n, sum(v[1] for v in up) / n - 0.1, sum(v[2] for v in up) / n)
    vs += [(mid[0], mid[1] + 0.02, mid[2]), (mid[0], mid[1] - 0.02, mid[2])]
    fs = []
    for k in range(n):
        j = (k + 1) % n
        fs += [(k, j, 2 * n), (n + j, n + k, 2 * n + 1), (j, k, n + k, n + j)]
    p.solid(vs, fs, lambda i, nr, c: "ZarKoyu" if (i // 3) % 2 == 0 else "Zar")


# Kanat (X dışa, Z arkaya). İç parça: omuzdan bileğe; dış parça: bilekten parmak uçlarına.
ELBOW, WRIST = (2.0, 0.35, 0.5), (4.3, 0.1, -0.5)


def wing_in(s):
    p = Part()
    m = lambda v: (s * v[0], v[1], v[2])  # noqa: E731
    p.limb((0, 0, 0), m(ELBOW), 0.27, 0.17, "PulKoyu")
    p.limb(m(ELBOW), m(WRIST), 0.17, 0.12, "PulKoyu")
    p.spike(m((4.3, 0.12, -0.55)), m((4.45, 0.25, -1.2)), 0.09, 0.09, "Boynuz")
    p.limb(m(ELBOW), m((2.5, -0.05, 3.4)), 0.1, 0.03, "PulKoyu", 5)
    membrane(p, [(0.1, 0.05, 0.15), ELBOW, (2.5, -0.05, 3.4), (1.5, -0.1, 2.75), (0.35, -0.1, 3.0)], s)
    membrane(p, [ELBOW, WRIST, (4.6, -0.1, 3.7), (3.6, -0.1, 3.0), (2.5, -0.05, 3.4)], s)
    return p


def wing_out(s):
    p = Part()
    o = WRIST
    m = lambda v: (s * (v[0] - o[0]), v[1] - o[1], v[2] - o[2])  # noqa: E731
    tips = [(8.6, 0.25, 0.4), (7.7, 0.0, 2.6), (6.2, -0.05, 3.7), (4.6, -0.1, 3.7)]
    notch = [(7.4, 0.05, 1.5), (6.3, -0.05, 2.75), (5.3, -0.08, 3.05)]
    p.limb(m(o), m((6.6, 0.4, -0.55)), 0.12, 0.09, "PulKoyu")
    p.limb(m((6.6, 0.4, -0.55)), m(tips[0]), 0.09, 0.02, "PulKoyu")
    for t in tips[1:]:
        p.limb(m(o), m(t), 0.08, 0.02, "PulKoyu", 5)
    rel = lambda v: (v[0] - o[0], v[1] - o[1], v[2] - o[2])  # noqa: E731
    membrane(p, [rel(v) for v in (o, (6.6, 0.38, -0.5), tips[0], notch[0], tips[1])], s)
    membrane(p, [rel(v) for v in (o, tips[1], notch[1], tips[2])], s)
    membrane(p, [rel(v) for v in (o, tips[2], notch[2], tips[3])], s)
    return p


def leg(front):
    """Kökü kalçada/omuzda: uyluk, baldır, pençe. Ayak tabanı kökün 1.75 (arka) / 1.6 (ön) altındadır."""
    p = Part()
    h = -1.6 if front else -1.75
    knee = (0.1, h * 0.5, -0.28 if not front else 0.25)
    foot = (0.12, h + 0.14, 0.12 if not front else -0.05)
    p.limb((0, 0, 0), knee, 0.34 if not front else 0.26, 0.2, "Pul")
    p.limb(knee, foot, 0.19, 0.13, "PulKoyu")
    p.box((0.12, h + 0.12, foot[2] - 0.18), (0.4, 0.2, 0.55), "PulKoyu")
    for x in (-0.05, 0.12, 0.29):
        z = foot[2] - 0.42
        p.solid([(x - 0.06, h + 0.2, z), (x + 0.06, h + 0.2, z), (x + 0.06, h + 0.02, z), (x - 0.06, h + 0.02, z), (x, h, z - 0.34)],
                [(0, 1, 2, 3), (1, 0, 4), (2, 1, 4), (3, 2, 4), (0, 3, 4)], "Pence")
    return p


def dragon():
    root = body().node("govde", (0, 0, 0))
    at = (0, 0.28, -2.4)
    par = root
    for k, (r0, r1, ln, h) in enumerate([(0.5, 0.42, 1.1, 0.42), (0.42, 0.36, 1.1, 0.36), (0.36, 0.34, 1.0, 0.3)]):
        par = neck(r0, r1, ln, h).node("boyun%d" % (k + 1), at, par)
        at = (0, 0, -ln)
    kafa = head().node("kafa", at, par)
    e = eyes().to_object("gozler", MATS[1])
    e.parent = kafa
    jaw().node("cene", (0, -0.2, -0.28), kafa)
    at, par = (0, 0.18, 2.4), root
    for k, (r0, r1, ln, h) in enumerate([(0.48, 0.36, 1.5, 0.34), (0.36, 0.25, 1.5, 0.28), (0.25, 0.15, 1.5, 0.2), (0.15, 0.06, 1.4, 0)]):
        par = tail(r0, r1, ln, h, k == 3).node("kuyruk%d" % (k + 1), at, par)
        at = (0, 0, ln)
    for s, n in ((-1, "sol"), (1, "sag")):
        w = wing_in(s).node("kanat_" + n, (s * 0.75, 0.85, -1.3), root)
        wing_out(s).node("kanat_%s_uc" % n, (s * WRIST[0], WRIST[1], WRIST[2]), w)
        leg(True).node("bacak_on_" + n, (s * 0.85 - 0.1, -0.35, -1.35), root)
        leg(False).node("bacak_arka_" + n, (s * 0.85 - 0.1, -0.2, 1.4), root)


def nest():
    """Kraterin kenarındaki yuva: kaya tabanı, dal örgüsü, kemikler, yumurtalar ve altın yığını. Üstü y = 0."""
    r = random.Random(41)
    p = Part()
    n = 14
    top = [(5.6 * math.cos(math.tau * k / n) * r.uniform(0.94, 1.05), -0.15, 5.6 * math.sin(math.tau * k / n) * r.uniform(0.94, 1.05)) for k in range(n)]
    low = [(x * 1.35, -9.0, z * 1.35) for x, _, z in top]
    p.solid(top + low, [(k, (k + 1) % n, n + (k + 1) % n, n + k) for k in range(n)] + [tuple(range(n))],
            lambda i, nr, c: "Dal" if i == n else ("Kaya" if i % 2 else "KayaAcik"))
    for k in range(76):  # dallar: halka boyunca iki kat
        a = r.uniform(0, math.tau)
        d = r.uniform(4.3, 5.6)
        y = r.uniform(-0.05, 0.75) * (1.0 - abs(d - 4.95) / 1.3)
        t = a + math.pi / 2 + r.uniform(-0.5, 0.5)
        ln = r.uniform(1.0, 2.1)
        c = (d * math.cos(a), y, d * math.sin(a))
        e = (math.cos(t) * ln / 2, r.uniform(-0.25, 0.3), math.sin(t) * ln / 2)
        p.limb([c[i] - e[i] for i in range(3)], [c[i] + e[i] for i in range(3)], r.uniform(0.09, 0.16), 0.05, "Dal" if k % 3 else "DalKoyu", 5)
    for k in range(9):  # kaburga kemikleri
        a = r.uniform(0, math.tau)
        c = A.Vector((3.6 * math.cos(a), 0.0, 3.6 * math.sin(a)))
        q = A.Vector((r.uniform(-0.8, 0.8), r.uniform(0.0, 0.35), r.uniform(-0.8, 0.8)))
        p.limb(c - q, c + q, 0.07, 0.05, "Kemik", 5)
        p.blob(tuple(c + q), (0.12, 0.1, 0.12), "Kemik", 5, 3)
    for x, z in ((-2.9, 2.1), (-3.4, 1.3), (-2.4, 2.9)):  # yumurtalar
        p.blob((x, 0.42, z), (0.4, 0.58, 0.4), lambda i, nr, c: "YumurtaBenek" if i % 5 == 0 else "Yumurta", 8, 5)
    g = Part()  # altınlar ayrı düğüm: oyun alınınca gizler
    g.blob((3.0, -0.1, 2.3), (1.15, 0.5, 1.0), "Altin", 9, 4, 0.12, r)
    for k in range(26):  # saçılmış paralar
        a, d = r.uniform(0, math.tau), r.uniform(0.6, 1.7)
        g.box((3.0 + d * math.cos(a), 0.0 + max(0.0, 0.35 - d * 0.25), 2.3 + d * math.sin(a)), (0.17, 0.05, 0.17), "Altin", rx=r.uniform(-0.4, 0.4))
    g.node("altin", (0, 0, 0), p.node("yuva", (0, 0, 0)))


def mound(p, r):
    p.blob((0, -0.12, -1.15), (0.62, 0.36, 1.1), lambda i, n, c: "ToprakKoyu" if i % 4 == 0 else "Toprak", 9, 4, 0.08, r)


def grave_1():  # yuvarlak başlı taş
    p, r = Part(), random.Random(5)
    mound(p, r)
    prof = [(-0.4, 0.0), (0.4, 0.0), (0.4, 0.8), (0.28, 1.05), (0.0, 1.18), (-0.28, 1.05), (-0.4, 0.8)]
    n = len(prof)
    lean = 0.12
    vs = [(x, y - 0.1, z + y * lean) for z in (0.0, 0.18) for x, y in prof]
    p.solid(vs, [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(k, (k + 1) % n, n + (k + 1) % n, n + k) for k in range(n)], "Tas")
    p.box((0, 0.62, -0.01 + 0.62 * lean), (0.46, 0.05, 0.05), "TasKoyu")
    p.box((0, 0.46, -0.01 + 0.46 * lean), (0.36, 0.05, 0.05), "TasKoyu")
    p.blob((0.3, 0.0, 0.05), (0.26, 0.2, 0.22), "Yosun", 6, 3)
    return p


def grave_2():  # sivri dikili taş, kırık parçası yanında
    p, r = Part(), random.Random(6)
    mound(p, r)
    p.box((0, 0.06, 0.1), (0.8, 0.24, 0.5), "TasKoyu")
    p.box((0.03, 0.62, 0.1), (0.42, 0.95, 0.24), "Tas", rx=-0.06)
    p.box((0.03, 0.72, -0.05), (0.24, 0.24, 0.05), "TasKoyu", rx=-0.06)
    p.box((0.62, 0.06, -0.25), (0.4, 0.22, 0.34), "Tas", rx=0.4)
    p.blob((-0.32, 0.12, 0.0), (0.22, 0.14, 0.2), "Yosun", 6, 3)
    return p


def grave_3():  # açılmış mezar: çukur, yana kaymış kapak
    p, r = Part(), random.Random(7)
    for x, z, sx, sz in ((-0.62, -1.1, 0.2, 2.3), (0.62, -1.1, 0.2, 2.3), (0, 0.0, 1.44, 0.2), (0, -2.2, 1.44, 0.2)):
        p.box((x, 0.08, z), (sx, 0.42, sz), "Tas")
    p.box((0, -0.02, -1.1), (1.1, 0.12, 2.1), "ToprakKoyu")
    p.solid([(0.2, 0.32, -2.2), (1.35, 0.0, -2.0), (1.15, 0.0, -0.1), (0.05, 0.32, -0.25), (0.2, 0.44, -2.2), (1.4, 0.13, -2.0), (1.2, 0.13, -0.1), (0.05, 0.44, -0.25)],
            [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "TasKoyu")
    p.blob((-0.7, 0.2, -1.8), (0.24, 0.14, 0.3), "Yosun", 6, 3)
    return p


def chest():
    """Hazine sandığı: tabanı y = 0, önü -Z. Kapak ("kapak") arka üst kenardan döner, içi ("hazine") ayrı düğümdür."""
    r = random.Random(11)
    w, h, d = 1.3, 0.56, 0.82
    p = Part()
    for k in range(4):  # yatay tahtalar: ön, arka
        for z in (-d / 2 + 0.03, d / 2 - 0.03):
            p.box((0, 0.07 + k * 0.14, z), (w - 0.04, 0.13, 0.06), "Ahsap" if k % 2 else "AhsapKoyu")
        for x in (-w / 2 + 0.03, w / 2 - 0.03):
            p.box((x, 0.07 + k * 0.14, 0), (0.06, 0.13, d - 0.04), "AhsapKoyu" if k % 2 else "Ahsap")
    p.box((0, 0.03, 0), (w - 0.06, 0.06, d - 0.06), "AhsapKoyu")
    for x in (-w / 2, w / 2):  # demir köşeler
        for z in (-d / 2, d / 2):
            p.box((x * 0.985, h / 2, z * 0.98), (0.1, h + 0.03, 0.1), "Demir")
    for x in (-0.34, 0.34):
        p.box((x, h / 2, -d / 2), (0.09, h + 0.02, 0.03), "Demir")
    for s in (-1, 1):  # kulplar
        p.box((s * (w / 2 + 0.05), 0.36, 0), (0.06, 0.05, 0.3), "Altin")
    base = p.node("sandik", (0, 0, 0))

    g = Part()
    g.blob((0, 0.36, 0), (0.56, 0.24, 0.33), "Altin", 11, 5, 0.1, r)
    for k in range(26):
        a, q = r.uniform(0, math.tau), r.uniform(0.1, 0.9)
        g.box((0.48 * q * math.cos(a), 0.6 - 0.16 * q, 0.27 * q * math.sin(a)), (0.12, 0.03, 0.12), "Altin", rx=r.uniform(-0.6, 0.6))
    g.blob((-0.22, 0.6, -0.08), (0.08, 0.09, 0.08), "PulAcik", 6, 3)  # yakut
    g.blob((0.26, 0.57, 0.05), (0.07, 0.08, 0.07), "Yosun", 6, 3)  # zümrüt
    g.limb((0.05, 0.45, 0.1), (0.1, 0.65, 0.02), 0.03, 0.03, "Altin")  # kadeh
    g.limb((0.1, 0.63, 0.02), (0.12, 0.76, -0.01), 0.04, 0.09, "Altin", 8)
    g.node("hazine", (0, 0, 0), base)

    k = Part()  # kapak: kökü menteşede, öne (-Z) uzanır
    n = 6
    arc = [(-d / 2 + d / 2 * math.cos(math.pi * i / n), 0.27 * math.sin(math.pi * i / n)) for i in range(n + 1)]  # (z, y)
    vs = [(x, y, z) for x in (-w / 2, w / 2) for z, y in arc]
    m = n + 1
    k.solid(vs, [tuple(range(m)), tuple(range(2 * m - 1, m - 1, -1))] + [(i, m + i, m + i + 1, i + 1) for i in range(n)] + [(0, n, m + n, m)],
            lambda i, nr, c: "AhsapKoyu" if i < 2 or i % 2 else "Ahsap")
    for x in (-w / 2 + 0.03, -0.34, 0.34, w / 2 - 0.03):  # demir kuşaklar
        for i in range(n):
            (z0, y0), (z1, y1) = arc[i], arc[i + 1]
            o = [(-d / 2 + (z + d / 2) * 1.05, y * 1.1) for z, y in ((z0, y0), (z1, y1))]
            v = [(x + q, y, z) for q in (-0.05, 0.05) for z, y in (arc[i], arc[i + 1], o[1], o[0])]
            k.solid(v, [(0, 1, 2, 3), (7, 6, 5, 4), (3, 2, 6, 7), (0, 3, 7, 4), (1, 5, 6, 2)], "Demir")
    k.blob((0, 0.04, -d - 0.03), (0.13, 0.15, 0.07), "Kemik", 8, 5)  # kurukafa kilit
    k.box((0, -0.1, -d - 0.03), (0.12, 0.1, 0.07), "Kemik")
    for s in (-1, 1):
        k.box((s * 0.05, 0.04, -d - 0.09), (0.05, 0.05, 0.03), "Pence")
    k.node("kapak", (0, h, d / 2), base)


def cross():  # gömü yeri: eşelenmiş toprak, üstünde kırmızı çapraz tahtalar
    p, r = Part(), random.Random(12)
    p.blob((0, -0.1, 0), (1.25, 0.3, 1.05), lambda i, n, c: "ToprakKoyu" if i % 3 == 0 else "Toprak", 10, 4, 0.1, r)
    for s in (-1, 1):
        a, b = (-0.75, 0.2, -0.6 * s), (0.75, 0.2 + 0.05 * (s + 1), 0.6 * s)
        p.limb(a, b, 0.1, 0.1, "Pul", 4)
    return p


def eye_material():
    m = bpy.data.materials.new("goz")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (1.0, 0.6, 0.08, 1.0)
    return m


def main():
    os.makedirs(OUT, exist_ok=True)
    jobs = {"ejderha": dragon, "yuva": nest, "mezar_1": grave_1, "mezar_2": grave_2, "mezar_3": grave_3, "sandik": chest, "carpi": cross}
    for name, fn in jobs.items():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        MATS[:] = [A.make_palette(), eye_material()]
        p = fn()
        if p:
            p.node(name, (0, 0, 0))
        A.export(os.path.join(OUT, name + ".glb"))
        print("CANAVAR_OK", name, sum(len(q.vertices) - 2 for o in bpy.context.scene.objects if o.type == "MESH" for q in o.data.polygons), "ucgen")
        if A.PREVIEW:
            os.makedirs(A.PREVIEW, exist_ok=True)
            bpy.context.view_layer.update()
            A.preview(os.path.join(A.PREVIEW, name))


main()
