# Asfalt Kaçağı: Derin Mavi'nin su altı modelleri (batık gemi, köpekbalığı, kaplumbağa, balıklar, mercanlar,
# kayalar, sütunlar, amfora, istiridye, kaptanın kasası) ve dalış takımı.
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/dalis.py -- [--onizleme KLASOR] [--sadece batik,amfora]
# Çıktı: assets/models/dalis/<ad>.glb. Yardımcılar araclar.py'dendir.
# Biçim: canlıların burnu -Z'ye bakar. Eklemler ayrı düğümlerdir, oyun kodla döndürür: köpekbalığında
# kuyruk1 > kuyruk2 ve cene; kaplumbağada yuzgec_on_sol/sag, yuzgec_arka_sol/sag; istiridyede ve kasada "kapak".
# Batığın iki parçası ("on", "arka") kendi eğimleriyle durur; "kasa_yeri" boş düğümü kaptanın kasasının yeridir.
# Bütün yüzler tek palet dokusunu kullanır; oyun modelleri su_alti.gdshader ile çizer (iki yüzlü, ışık oyunlu).

import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import araclar as A  # noqa: E402

A.PALETTE[:] = [
    ("Govde", (0.30, 0.38, 0.42)),
    ("GovdeKoyu", (0.21, 0.28, 0.32)),
    ("Pas", (0.45, 0.25, 0.14)),
    ("PasKoyu", (0.31, 0.17, 0.11)),
    ("Yosun", (0.27, 0.40, 0.22)),
    ("Guverte", (0.42, 0.37, 0.28)),
    ("GuverteKoyu", (0.31, 0.28, 0.22)),
    ("Ustyapi", (0.62, 0.64, 0.60)),
    ("Kaya", (0.35, 0.36, 0.37)),
    ("KayaAcik", (0.47, 0.47, 0.45)),
    ("Tas", (0.74, 0.71, 0.62)),
    ("TasKoyu", (0.58, 0.56, 0.49)),
    ("MercanK", (0.87, 0.24, 0.22)),
    ("MercanT", (0.95, 0.49, 0.16)),
    ("MercanP", (0.90, 0.42, 0.62)),
    ("MercanM", (0.52, 0.30, 0.72)),
    ("MercanS", (0.93, 0.79, 0.30)),
    ("Kil", (0.74, 0.40, 0.23)),
    ("KilKoyu", (0.52, 0.26, 0.16)),
    ("Kabuk", (0.52, 0.48, 0.43)),
    ("KabukKoyu", (0.36, 0.33, 0.31)),
    ("Sedef", (0.93, 0.90, 0.90)),
    ("Kopek", (0.36, 0.44, 0.50)),
    ("KopekKoyu", (0.26, 0.33, 0.39)),
    ("Karin", (0.86, 0.88, 0.87)),
    ("Agiz", (0.55, 0.16, 0.17)),
    ("Siyah", (0.05, 0.05, 0.06)),
    ("Kaplum", (0.36, 0.44, 0.24)),
    ("KaplumKoyu", (0.24, 0.27, 0.15)),
    ("Deri", (0.58, 0.60, 0.40)),
    ("Gumus", (0.78, 0.83, 0.87)),
    ("Mavi", (0.12, 0.36, 0.80)),
    ("Sari", (0.98, 0.80, 0.12)),
    ("Turuncu", (0.98, 0.45, 0.12)),
    ("Altin", (0.92, 0.70, 0.22)),
    ("Demir", (0.27, 0.29, 0.32)),
    ("DemirAcik", (0.52, 0.55, 0.58)),
    ("Lastik", (0.09, 0.10, 0.12)),
    ("CamGobegi", (0.10, 0.72, 0.74)),
    ("Kum", (0.72, 0.64, 0.46)),
]
A.INDEX.clear()
A.INDEX.update({n: i for i, (n, _) in enumerate(A.PALETTE)})
OUT = os.path.join(A.ROOT, "assets", "models", "dalis")
MATS = []


class Part(A.Part):
    def __init__(self):
        super().__init__({})

    def tube(self, rings, color, n=12, caps=True):
        """rings: [(merkez, yarı_en, yarı_boy)]. color(halka, derece): derece 90 üst, 270 alt."""
        vs, fs, info = [], [], []
        for (cx, cy, cz), hw, hh in rings:
            for k in range(n):
                a = math.tau * k / n
                vs.append((cx + hw * math.cos(a), cy + hh * math.sin(a), cz))
        for s in range(len(rings) - 1):
            for k in range(n):
                j = (k + 1) % n
                fs.append((s * n + k, s * n + j, s * n + n + j, s * n + n + k))
                info.append((s, 360.0 * (k + 0.5) / n))
        if caps:
            fs.append(tuple(range(n - 1, -1, -1)))
            info.append((0, 0.0))
            m = (len(rings) - 1) * n
            fs.append(tuple(range(m, m + n)))
            info.append((len(rings) - 2, 0.0))
        self.solid(vs, fs, lambda i, _n, _c: color(*info[i]) if callable(color) else color)

    def lathe(self, prof, color, n=14, at=(0, 0, 0), sq=1.0):
        """prof: [(yarıçap, y)] aşağıdan yukarı. color(halka) ya da ad."""
        vs, fs, info = [], [], []
        for r, y in prof:
            for k in range(n):
                a = math.tau * k / n
                vs.append((at[0] + r * math.cos(a), at[1] + y, at[2] + r * math.sin(a) * sq))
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

    def blob(self, c, r, color, seg=9, rows=6, jitter=0.0, rnd=None):
        vs = [(c[0], c[1] - r[1], c[2])]
        for i in range(1, rows):
            t = math.pi * i / rows
            for k in range(seg):
                a = math.tau * k / seg
                j = 1.0 + (rnd.uniform(-jitter, jitter) if rnd else 0.0)
                vs.append((c[0] + r[0] * math.sin(t) * math.cos(a) * j, c[1] - r[1] * math.cos(t) * j, c[2] + r[2] * math.sin(t) * math.sin(a) * j))
        vs.append((c[0], c[1] + r[1], c[2]))
        fs = [(0, 1 + k, 1 + (k + 1) % seg) for k in range(seg)]
        for i in range(rows - 2):
            o, q = 1 + i * seg, 1 + (i + 1) * seg
            fs += [(o + k, o + (k + 1) % seg, q + (k + 1) % seg, q + k) for k in range(seg)]
        o = 1 + (rows - 2) * seg
        fs += [(o + k, len(vs) - 1, o + (k + 1) % seg) for k in range(seg)]
        self.solid(vs, fs, color)

    def fin(self, pts, axis, t, color):
        """İnce yüzgeç: pts düzlemdeki çevre (3B noktalar), axis kalınlık yönü, t yarı kalınlık. Kenarları incelir."""
        ax = Vector(axis)
        c = sum((Vector(p) for p in pts), Vector()) / len(pts)
        n = len(pts)
        vs = [tuple(p) for p in pts] + [tuple(c + ax * t), tuple(c - ax * t)]
        fs = [(k, (k + 1) % n, n) for k in range(n)] + [((k + 1) % n, k, n + 1) for k in range(n)]
        self.solid(vs, fs, color)

    def node(self, name, at=(0, 0, 0), parent=None, smooth=0.0):
        ob = self.to_object(name, MATS[0], at, smooth)
        if parent:
            ob.parent = parent
        return ob


def pose(ob, at, yaw=0.0, pitch=0.0, roll=0.0):
    """Godot eksenleriyle yerleştirir (derece): önce yana yatma, sonra baş eğimi, sonra yön."""
    m = Matrix.Translation(A.g(*at))
    for ang, ax in ((yaw, (0, 1, 0)), (pitch, (1, 0, 0)), (roll, (0, 0, 1))):
        m = m @ Matrix.Rotation(math.radians(ang), 4, A.g(*ax))
    ob.matrix_basis = m


def empty(name, at, parent):
    e = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(e)
    e.parent = parent
    e.location = A.g(*at)
    return e


# ---------------------------------------------------------------- batık gemi

L, BEAM, DECK = 17.0, 4.1, 5.0     # yarı boy, yarı en, güverte yüksekliği (omurgadan)


def section(z):
    """Gövde kesiti (sancaktan iskeleye, omurgadan geçerek): 11 nokta."""
    u = z / L                                    # -1 burun, 1 kıç
    bow = max(0.0, 1.0 - max(0.0, (-u - 0.35) / 0.65) ** 2.1)
    aft = 1.0 - 0.3 * max(0.0, (u - 0.6) / 0.4) ** 2
    b = max(BEAM * bow * aft, 0.07)
    low = b * (0.42 + 0.5 * bow) * aft
    keel = 0.9 * max(0.0, (-u - 0.7) / 0.3) ** 2 + 0.8 * max(0.0, (u - 0.8) / 0.2) ** 2
    top = DECK + 0.9 + 1.5 * max(0.0, (-u - 0.4) / 0.6) ** 2 + 0.4 * max(0.0, (u - 0.5) / 0.5) ** 2
    half = [(b * 1.02, top), (b, DECK), (b * 0.98, 3.4), (b * 0.6 + low * 0.38, 1.7), (low * 0.72, keel + 0.45), (0.0, keel)]
    return [(x, y, z) for x, y in half] + [(-x, y, z) for x, y in reversed(half[:-1])]


def deck_y(z):
    return section(z)[0][1] - 0.9


def hull(p, zs, tear, holes, rnd):
    """Kabuk: zs istasyonları; tear kopan uç (0: ilk, -1: son). holes: açılacak (istasyon, kenar) yüzleri."""
    rings = [[list(v) for v in section(z)] for z in zs]
    s = 1.0 if tear == -1 else -1.0
    for k, v in enumerate(rings[tear]):          # kopan kenar girintili çıkıntılı
        v[2] += s * rnd.uniform(-0.75, 0.75)
        v[0] *= rnd.uniform(0.93, 1.04)

    def col(i, k):
        if (i, k) in holes:
            return None
        q = min(max(0.5 + 0.42 * math.sin(i * 0.55 + k * 1.15) + 0.2 * math.sin(i * 1.7 - k * 0.6) + rnd.uniform(-0.08, 0.08), 0.0), 0.999)  # pas ve yosun öbek öbek
        if k in (0, 9):
            return "PasKoyu" if q < 0.4 else "Ustyapi"
        if k in (4, 5, 3, 6) or q < 0.2:
            return "Pas" if q < 0.55 else "PasKoyu"
        return "Yosun" if q < 0.32 else ("GovdeKoyu" if q < 0.55 else "Govde")
    p.grid(rings, col)
    for i, z in enumerate(zs):                   # kaburgalar
        if i % 2 == 0 and 0 < i < len(zs) - 1:
            sec = section(z)
            for k in range(1, 9):
                a, b = Vector(sec[k]), Vector(sec[k + 1])
                q = Vector((0, 2.6, z))
                p.limb(a.lerp(q, 0.03), b.lerp(q, 0.03), 0.09, 0.09, "PasKoyu", 4)
    for s in (0, 10):                            # küpeşte
        for i in range(len(zs) - 1):
            p.limb(rings[i][s], rings[i + 1][s], 0.1, 0.1, "Pas", 5)


def deck(p, zs, hatch, rnd):
    """Güverte: hatch = (z0, z1, yarı en) ambar ağzı açık kalır."""
    cols = [-1.0, -0.5, 0.0, 0.5, 1.0]
    rings = []
    for z in zs:
        w = section(z)[1][0]
        y = deck_y(z)
        x1 = min(hatch[2], w * 0.6)
        rings.append([(-w, y, z), (-x1, y, z), (0, y, z), (x1, y, z), (w, y, z)])

    def col(i, k):
        zm = (zs[i] + zs[i + 1]) / 2
        if k in (1, 2) and hatch[0] < zm < hatch[1]:
            return None
        return ("Guverte", "GuverteKoyu", "Guverte", "Yosun", "GuverteKoyu")[rnd.randrange(5)]
    p.grid(rings, col)
    for x in (-hatch[2], hatch[2]):
        p.box((x, DECK + 0.2, (hatch[0] + hatch[1]) / 2), (0.14, 0.5, hatch[1] - hatch[0]), "Pas")
    for z in (hatch[0], hatch[1]):
        p.box((0, DECK + 0.2, z), (hatch[2] * 2, 0.5, 0.14), "Pas")
    return cols


def bulkhead(p, z, y1, color="Pas"):
    sec = section(z)
    vs = [(x * 0.97, min(y, y1), z) for x, y, _ in sec[1:10]]
    p.solid(vs, [tuple(range(len(vs)))], color)


def wall(p, x0, x1, z0, z1, y0, y1, openings, color, t=0.1):
    """x ya da z yönünde düz duvar; openings: [(a0, a1, alt, üst)] duvar boyunca açıklıklar (kapı, pencere)."""
    alongx = abs(x1 - x0) > abs(z1 - z0)
    a0, a1 = (x0, x1) if alongx else (z0, z1)

    def slab(p0, p1, lo, hi):
        if p1 - p0 < 0.01 or hi - lo < 0.01:
            return
        m = (p0 + p1) / 2
        c = (m, (lo + hi) / 2, z0) if alongx else (x0, (lo + hi) / 2, m)
        p.box(c, (p1 - p0, hi - lo, t) if alongx else (t, hi - lo, p1 - p0), color)
    at = a0
    for o0, o1, lo, hi in sorted(openings):
        slab(at, o0, y0, y1)
        slab(o0, o1, y0, lo)
        slab(o0, o1, hi, y1)
        at = o1
    slab(at, a1, y0, y1)


def wreck():
    rnd = random.Random(7)
    f = Part()                                   # burun parçası
    zs = [-L, -16.2, -15.2, -14.0, -12.7, -11.4, -10.1, -8.8, -7.5, -6.2, -4.9, -3.6, -2.2]
    hull(f, zs, -1, {(7, 2), (7, 3), (8, 2), (9, 7)}, rnd)
    deck(f, zs[:-1], (-9.2, -4.6, 1.9), rnd)
    bulkhead(f, -11.4, DECK, "PasKoyu")
    f.limb((0, DECK, -11.0), (0.5, 12.6, -10.6), 0.24, 0.13, "Pas", 7)          # direk ve kırık bumba
    f.limb((0.1, 6.4, -10.9), (2.8, 9.6, -5.2), 0.12, 0.08, "PasKoyu", 6)
    f.limb((-1.3, 10.6, -10.7), (2.1, 10.7, -10.7), 0.07, 0.07, "Pas", 5)
    for a in ((-3.4, 5.4, -8.0), (3.5, 5.4, -8.4), (0.0, 6.7, -16.0)):           # çarmıh telleri
        f.limb((0.42, 11.6, -10.65), a, 0.025, 0.025, "PasKoyu", 4)
    f.cyl((0, DECK + 0.95, -13.2), 0.34, 2.0, "x", "Pas", 9)                     # ırgat
    for x in (-0.95, 0.95):
        f.box((x, DECK + 0.7, -13.2), (0.16, 0.9, 0.8), "PasKoyu")
    on = f.node("on")
    pose(on, (0.6, -0.7, -1.2), yaw=6, pitch=-4, roll=15)

    s = Part()                                   # kıç parçası: ambarın yarısı, köprü, baca
    zs = [1.6, 3.0, 4.3, 5.6, 6.9, 8.2, 9.5, 10.8, 12.1, 13.4, 14.7, 16.0, L]
    hull(s, zs, 0, {(1, 7), (2, 7), (2, 6), (6, 2)}, rnd)
    p2 = section(L)
    s.solid([tuple(v) for v in p2], [tuple(range(len(p2)))], "PasKoyu")          # ayna kıç
    deck(s, zs[1:], (3.3, 6.7, 1.7), rnd)
    bulkhead(s, 9.5, DECK, "PasKoyu")
    y0, y1 = DECK, DECK + 2.7
    c = "Ustyapi"
    wall(s, -2.7, 2.7, 9.0, 9.0, y0, y1, [(-2.2, -1.2, y0 + 1.2, y0 + 2.1), (-0.65, 0.65, y0, y0 + 2.3), (1.2, 2.2, y0 + 1.2, y0 + 2.1)], c)
    wall(s, -2.7, 2.7, 14.2, 14.2, y0, y1, [(-0.7, 0.7, y0, y0 + 2.3)], c)
    for x in (-2.7, 2.7):
        wall(s, x, x, 9.0, 14.2, y0, y1, [(9.9, 11.0, y0 + 1.1, y0 + 2.1), (12.0, 13.1, y0 + 1.1, y0 + 2.1)], c)
    s.box((-1.0, y1 + 0.06, 11.6), (3.8, 0.12, 5.6), "Pas")
    s.box((2.0, y1 + 0.06, 12.9), (2.0, 0.12, 3.0), "PasKoyu")
    y2 = y1 + 2.4
    wall(s, -2.1, 2.1, 9.4, 9.4, y1, y2, [(-1.9, -0.75, y1 + 1.0, y1 + 1.95), (-0.55, 0.55, y1 + 1.0, y1 + 1.95), (0.75, 1.9, y1 + 1.0, y1 + 1.95)], c)
    wall(s, -2.1, 2.1, 12.0, 12.0, y1, y2, [(-1.4, -0.4, y1, y1 + 2.1)], c)
    for x in (-2.1, 2.1):
        wall(s, x, x, 9.4, 12.0, y1, y2, [(9.8, 11.4, y1 + 1.0, y1 + 1.95)], c)
    s.box((0, y2 + 0.06, 10.6), (4.8, 0.14, 3.4), "Yosun")
    s.cyl((0, y1 + 0.95, 9.95), 0.34, 0.07, "z", "PasKoyu", 10)                  # dümen
    s.limb((0, y1, 10.0), (0, y1 + 0.95, 10.0), 0.07, 0.07, "PasKoyu", 5)
    s.limb((0.3, y1, 13.2), (0.5, y1 + 3.1, 13.7), 0.72, 0.66, "MercanK", 12)    # baca: solmuş kırmızı
    s.limb((0.47, y1 + 2.5, 13.6), (0.51, y1 + 3.15, 13.72), 0.7, 0.68, "PasKoyu", 12)
    s.box((0, 0.7, L + 0.55), (0.14, 2.2, 1.0), "Pas")                           # dümen yelpazesi, pervane
    for k in range(4):
        a = math.tau * k / 4 + 0.4
        s.limb((0, 0.9, L + 0.05), (math.cos(a) * 0.95, 0.9 + math.sin(a) * 0.95, L + 0.05), 0.12, 0.26, "Altin", 4)
    for x, z in ((-1.9, 5.2), (-1.2, 3.8), (1.4, 7.6), (0.7, 8.3)):               # ambardaki yük
        q = rnd.uniform(0.7, 1.0)
        s.box((x, 0.75 + q / 2, z), (q, q, q), "GuverteKoyu", rx=rnd.uniform(-0.3, 0.3))
        s.box((x, 0.75 + q / 2, z), (q * 1.04, 0.1, q * 1.04), "PasKoyu")
    arka = s.node("arka")
    pose(arka, (2.6, -0.8, 4.4), yaw=-17, pitch=5, roll=-19)
    empty("kasa_yeri", (0.9, 0.85, 8.6), arka)

    d = Part()                                   # iki parçanın arasındaki enkaz
    for _ in range(26):
        x, z = rnd.uniform(-5, 6), rnd.uniform(-3, 5)
        a = Vector((x, rnd.uniform(0.02, 0.3), z))
        d.beam(a, a + Vector((rnd.uniform(-1.6, 1.6), rnd.uniform(-0.1, 0.5), rnd.uniform(-1.6, 1.6))), rnd.uniform(0.12, 0.6), 0.07, rnd.choice(["Pas", "PasKoyu", "GuverteKoyu"]))
    d.node("enkaz")


def anchor():
    p = Part()
    p.limb((0, 0.2, 0), (0, 2.5, 0.0), 0.13, 0.1, "Pas", 7)
    p.limb((-0.75, 2.2, 0), (0.75, 2.2, 0), 0.08, 0.08, "PasKoyu", 6)
    pts = [(1.15 * math.sin(a), 1.2 - 1.15 * math.cos(a), 0) for a in [math.radians(k) for k in range(-72, 73, 18)]]
    for a, b in zip(pts, pts[1:]):
        p.limb(a, b, 0.13, 0.13, "Pas", 6)
    for s in (0, -1):
        q = Vector(pts[s])
        d = 1 if s else -1
        p.fin([tuple(q + Vector((0.1 * d, 0.45, 0))), tuple(q + Vector((-0.5 * d, -0.05, 0.3))), tuple(q + Vector((0.12 * d, -0.35, 0))), tuple(q + Vector((-0.5 * d, -0.05, -0.3)))], (1, 0, 0), 0.08, "PasKoyu")
    ring = [(0.26 * math.sin(math.tau * k / 9), 2.74 + 0.26 * math.cos(math.tau * k / 9), 0) for k in range(9)]
    for k in range(9):
        p.limb(ring[k], ring[(k + 1) % 9], 0.05, 0.05, "PasKoyu", 5)
    return p


# ---------------------------------------------------------------- taş, mercan

def rock(seed, r):
    def fn():
        q = random.Random(seed)
        p = Part()
        p.blob((0, r[1] * 0.45, 0), r, lambda i, n, c: "Yosun" if n.y > 0.75 and i % 3 else ("KayaAcik" if n.y > 0.35 else "Kaya"), 9, 6, 0.17, q)
        p.blob((r[0] * 0.75, r[1] * 0.2, r[2] * 0.45), [v * 0.5 for v in r], lambda i, n, c: "KayaAcik" if n.y > 0.4 else "Kaya", 7, 5, 0.17, q)
        return p
    return fn


def coral_branch():
    """Dallı mercan."""
    r = random.Random(3)
    p = Part()

    def grow(a, d, ln, w, depth):
        b = a + d * ln
        p.limb(a, b, w, w * 0.72, "MercanK" if depth else "MercanP", 6)
        if depth == 0:
            p.blob(tuple(b), (w * 0.95,) * 3, "MercanP", 6, 4)
            return
        for _ in range(3 if depth > 1 else 2):
            e = (d + Vector((r.uniform(-0.8, 0.8), r.uniform(0.0, 0.45), r.uniform(-0.8, 0.8)))).normalized()
            grow(b, e, ln * r.uniform(0.66, 0.86), w * 0.72, depth - 1)
    for k in range(3):
        a = math.tau * k / 3
        grow(Vector((0.1 * math.cos(a), -0.1, 0.1 * math.sin(a))), Vector((0.45 * math.cos(a), 1, 0.45 * math.sin(a))).normalized(), 0.42, 0.09, 3)
    return p


def coral_fan():
    """Yelpaze mercan: düzlemsel, damarlı."""
    r = random.Random(8)
    p = Part()

    def grow(a, ang, ln, w, depth):
        b = a + Vector((math.sin(ang), math.cos(ang), r.uniform(-0.05, 0.05))) * ln
        p.limb(a, b, w, w * 0.75, "MercanM", 5)
        if depth:
            for s in (-1, 0, 1):
                if s or depth % 2:
                    grow(b, ang + s * r.uniform(0.3, 0.55), ln * r.uniform(0.7, 0.88), w * 0.7, depth - 1)
    grow(Vector((0, -0.1, 0)), 0.0, 0.42, 0.075, 4)
    return p


def coral_tube():
    """Boru sünger kümesi."""
    r = random.Random(5)
    p = Part()
    for k in range(9):
        a, d = math.tau * k / 8, 0.0 if k == 8 else r.uniform(0.24, 0.42)
        h, w = r.uniform(0.55, 1.35), r.uniform(0.11, 0.17)
        x, z = d * math.cos(a), d * math.sin(a)
        c = ("MercanS", "MercanT")[k % 2]
        p.lathe([(w * 0.7, -0.1), (w * 0.85, h * 0.4), (w * 1.1, h * 0.9), (w * 1.15, h), (w * 0.8, h), (w * 0.6, h * 0.75)], lambda s, c=c: c if s < 3 else "KabukKoyu", 9, (x, 0, z))
    return p


def coral_brain():
    """Beyin mercanı: yivli kubbeler."""
    p = Part()
    for (x, z, r, c) in ((0, 0, 0.62, "MercanT"), (0.72, 0.25, 0.4, "MercanS"), (-0.4, 0.62, 0.36, "MercanP")):
        n = 18
        prof = [(math.sin(t) * r, math.cos(t) * r * 0.78) for t in [math.pi * 0.56 * k / 7 for k in range(7, 0, -1)]]
        vs, fs = [], []
        for i, (q, y) in enumerate(prof):
            for k in range(n):
                a = math.tau * k / n
                e = q * (1.0 if k % 2 else 0.9)
                vs.append((x + e * math.cos(a), y, z + e * math.sin(a)))
        vs.append((x, r * 0.78, z))
        for i in range(len(prof) - 1):
            fs += [(i * n + k, i * n + (k + 1) % n, i * n + n + (k + 1) % n, i * n + n + k) for k in range(n)]
        o = (len(prof) - 1) * n
        fs += [(o + k, o + (k + 1) % n, len(vs) - 1) for k in range(n)]
        p.solid(vs, fs, c)
    return p


def column(h, broken):
    def fn():
        r = random.Random(int(h * 10))
        p = Part()
        n = 16
        p.box((0, 0.14, 0), (1.5, 0.28, 1.5), "TasKoyu")
        p.lathe([(0.7, 0.28), (0.72, 0.42), (0.58, 0.55)], "Tas", n)
        rings = []
        for i in range(6):
            y = 0.55 + (h - 0.55) * i / 5
            rr = 0.54 - 0.07 * i / 5
            rings.append([(rr * (1.0 if k % 2 else 0.9) * math.cos(math.tau * k / n), y + (r.uniform(-0.3, 0.3) if broken and i == 5 else 0.0), rr * (1.0 if k % 2 else 0.9) * math.sin(math.tau * k / n)) for k in range(n)])
        vs = [v for q in rings for v in q]
        fs = [(i * n + k, i * n + (k + 1) % n, i * n + n + (k + 1) % n, i * n + n + k) for i in range(5) for k in range(n)] + [tuple(range(5 * n, 6 * n)), tuple(range(n - 1, -1, -1))]
        p.solid(vs, fs, lambda i, nr, c: "Yosun" if c.y < 1.5 + r.uniform(-0.6, 0.4) and i % 16 in (2, 3, 4, 5, 6) else ("TasKoyu" if r.random() < 0.07 else "Tas"))
        if not broken:
            p.lathe([(0.48, h), (0.72, h + 0.25), (0.72, h + 0.32)], "Tas", n)
            p.box((0, h + 0.42, 0), (1.5, 0.22, 1.5), "TasKoyu")
        return p
    return fn


def pediment():
    """Tapınak alınlığı: iki sütunun üstüne ya da kuma yatık konur."""
    p = Part()
    p.box((0, 0.3, 0), (6.4, 0.6, 1.3), "TasKoyu")
    p.box((0, 0.68, 0), (6.8, 0.18, 1.5), "Tas")
    vs = [(x, y, z) for z in (-0.6, 0.6) for x, y in ((-3.4, 0.77), (3.4, 0.77), (0, 2.1))]
    p.solid(vs, [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "Tas")
    p.cyl((0, 1.25, 0), 0.36, 1.34, "z", "TasKoyu", 12)
    return p


# ---------------------------------------------------------------- ganimet

def amphora():
    p = Part()
    p.lathe([(0.05, 0.0), (0.09, 0.08), (0.2, 0.28), (0.27, 0.5), (0.26, 0.68), (0.16, 0.84), (0.085, 0.94), (0.08, 1.08), (0.12, 1.12), (0.12, 1.17), (0.07, 1.17), (0.05, 1.05)],
            lambda s: "KilKoyu" if s in (0, 3, 9, 10) else "Kil", 14)
    for s in (-1, 1):
        q = [(s * 0.1, 1.06, 0), (s * 0.22, 1.04, 0), (s * 0.26, 0.92, 0), (s * 0.21, 0.76, 0)]
        for a, b in zip(q, q[1:]):
            p.limb(a, b, 0.026, 0.026, "KilKoyu", 6)
    return p


def oyster():
    """Dev istiridye: kapağı arkadan (+Z) açılır, içinde inci."""
    def shell(p, up):
        n, m = 13, 5
        vs, fs = [(0, 0, 0.32)], []
        for i in range(1, m + 1):
            t = i / m
            for k in range(n):
                a = math.pi * (0.02 + 0.96 * k / (n - 1))
                w = 1.0 + (0.07 if k % 2 else -0.05) * t
                x, z = 0.46 * math.cos(a) * t * w, 0.32 - 0.74 * math.sin(a) * t * w
                vs.append((x, up * 0.2 * math.sin(math.pi * min(t * 0.5 + 0.12, 1.0)) * (1.0 - t ** 4) + (0.035 if k % 2 else 0.0) * t, z))
        fs += [(0, 1 + k, 2 + k) for k in range(n - 1)]
        for i in range(m - 1):
            o = 1 + i * n
            fs += [(o + k, o + k + 1, o + n + k + 1, o + n + k) for k in range(n - 1)]
        q = len(vs)
        inner = [(x * 0.94, y * 0.72, z * 0.94 + 0.02) for x, y, z in vs]
        p.solid(vs, fs, lambda i, nr, c: "KabukKoyu" if i % 3 == 0 else "Kabuk")
        p.solid(inner, fs, "Sedef")
        return q
    b = Part()
    shell(b, -1)
    b.blob((0, -0.06, 0.02), (0.24, 0.05, 0.2), "MercanP", 9, 4)
    base = b.node("istiridye")
    k = Part()
    for v in (1,):
        shell(k, v)
    ob = k.to_object("kapak", MATS[0], (0, 0.02, 0.32), 0.0, lambda x, y, z: (x, y, z - 0.32))
    ob.parent = base
    i = Part()
    i.blob((0, 0, 0), (0.085,) * 3, "Sedef", 12, 8)
    i.node("inci", (0, 0.05, -0.02), base, 80)


def safe():
    """Kaptanın kasası: önü -Z, kapağı sol kenardan döner."""
    p = Part()
    w, h, d = 0.95, 1.1, 0.8
    for c, s in (((0, 0.05, 0), (w, 0.1, d)), ((0, h - 0.05, 0), (w, 0.1, d)), ((-w / 2 + 0.05, h / 2, 0), (0.1, h, d)), ((w / 2 - 0.05, h / 2, 0), (0.1, h, d)), ((0, h / 2, d / 2 - 0.05), (w, h, 0.1))):
        p.box(c, s, "Demir")
    p.box((0, 0.5, 0.02), (w - 0.2, 0.04, d - 0.14), "PasKoyu")
    base = p.node("kasa")
    t = Part()
    r = random.Random(2)
    for k in range(10):
        t.box((-0.24 + (k % 4) * 0.16, 0.14 + (k // 4) * 0.08, 0.05), (0.13, 0.07, 0.3), "Altin")
    for k in range(16):
        t.lathe([(0.05, 0), (0.05, 0.015)], "Altin", 8, (r.uniform(-0.3, 0.3), 0.53 + 0.02 * (k % 3), r.uniform(-0.18, 0.2)))
    t.node("ganimet", (0, 0, 0), base)
    k = Part()
    k.box((w / 2, h / 2, -0.05), (w - 0.02, h - 0.02, 0.1), "Demir")
    k.box((w / 2, h / 2, -0.11), (w - 0.2, h - 0.2, 0.03), "DemirAcik")
    k.cyl((w / 2, h * 0.62, -0.15), 0.1, 0.06, "z", "Altin", 14)
    for a in range(3):
        q = math.tau * a / 3
        k.limb((w / 2, h * 0.38, -0.17), (w / 2 + 0.17 * math.cos(q), h * 0.38 + 0.17 * math.sin(q), -0.17), 0.025, 0.02, "Altin", 6)
    k.node("kapak", (-w / 2, 0, -d / 2), base)


# ---------------------------------------------------------------- canlılar

def shark():
    """Köpekbalığı: 4,4 m; kökü gövdesinin ortasında, burnu -Z."""
    def skin(s, a):
        return "Karin" if 200 < a < 340 else ("KopekKoyu" if 60 < a < 120 else "Kopek")
    b = Part()
    b.tube([((0, 0.06, -2.02), 0.05, 0.03), ((0, 0.05, -1.88), 0.2, 0.12), ((0, 0.03, -1.6), 0.33, 0.24), ((0, 0.02, -1.2), 0.43, 0.38), ((0, 0.0, -0.6), 0.5, 0.52),
            ((0, 0.0, 0.0), 0.48, 0.54), ((0, 0.02, 0.55), 0.38, 0.44)], skin, 14)
    b.fin([(0, 0.46, -0.42), (0, 1.12, 0.2), (0, 0.98, 0.26), (0, 0.44, 0.34)], (1, 0, 0), 0.05, "KopekKoyu")
    for s in (-1, 1):
        b.fin([(s * 0.38, -0.14, -0.62), (s * 1.28, -0.48, 0.02), (s * 1.18, -0.47, 0.12), (s * 0.4, -0.2, -0.05)], (0, 1, 0), 0.05, lambda i, n, c: "Kopek" if n.y > 0 else "Karin")
        b.blob((s * 0.33, 0.12, -1.5), (0.03, 0.045, 0.045), "Siyah", 8, 5)
        for k in range(5):                       # solungaçlar
            b.box((s * (0.455 + 0.008 * k), 0.02, -0.98 + k * 0.09), (0.03, 0.34 - k * 0.02, 0.022), "Siyah")
    b.fin([(-0.24, -0.1, -1.72), (0.0, -0.12, -1.86), (0.24, -0.1, -1.72), (0.3, -0.16, -1.32), (0.0, -0.18, -1.26), (-0.3, -0.16, -1.32)], (0, 1, 0), 0.02, "Agiz")
    for k in range(9):                           # üst dişler
        a = math.radians(-64 + k * 16)
        x, z = 0.25 * math.sin(a), -1.5 - 0.31 * math.cos(a)
        b.fin([(x - 0.022, -0.1, z), (x + 0.022, -0.1, z), (x, -0.2, z + 0.02)], (0, 0, 1), 0.012, "Sedef")
    root = b.node("kopekbaligi", smooth=50)
    j = Part()
    j.tube([((0, -0.07, -0.34), 0.08, 0.03), ((0, -0.05, -0.2), 0.22, 0.07), ((0, -0.03, 0.0), 0.28, 0.1), ((0, 0.0, 0.2), 0.26, 0.08)], lambda s, a: "Agiz" if 30 < a < 150 else "Karin", 10)
    for k in range(7):
        a = math.radians(-54 + k * 18)
        x, z = 0.2 * math.sin(a), -0.05 - 0.24 * math.cos(a)
        j.fin([(x - 0.02, 0.01, z), (x + 0.02, 0.01, z), (x, 0.09, z + 0.015)], (0, 0, 1), 0.01, "Sedef")
    j.node("cene", (0, -0.17, -1.42), root, 50)
    t = Part()
    t.tube([((0, 0.0, -0.06), 0.39, 0.45), ((0, 0.02, 0.45), 0.25, 0.3), ((0, 0.04, 0.95), 0.13, 0.17)], skin, 14)
    t.fin([(0, 0.24, 0.5), (0, 0.42, 0.78), (0, 0.2, 0.8)], (1, 0, 0), 0.02, "KopekKoyu")
    for s in (-1, 1):
        t.fin([(s * 0.22, -0.16, 0.18), (s * 0.52, -0.32, 0.5), (s * 0.16, -0.18, 0.46)], (0, 1, 0), 0.02, "Kopek")
    k1 = t.node("kuyruk1", (0, 0.02, 0.5), root, 50)
    u = Part()
    u.tube([((0, 0.0, -0.05), 0.13, 0.17), ((0, 0.01, 0.4), 0.05, 0.08)], skin, 10)
    u.fin([(0, 0.08, 0.1), (0, 1.0, 0.86), (0, 0.9, 0.98), (0, 0.06, 0.5), (0, -0.52, 0.76), (0, -0.56, 0.66), (0, -0.1, 0.1)], (1, 0, 0), 0.035, "KopekKoyu")
    u.node("kuyruk2", (0, 0.04, 0.95), k1, 50)


def turtle():
    """Deniz kaplumbağası: kabuğu 1,1 m, burnu -Z."""
    p = Part()
    n = 14
    rows = [(1.0, -0.02), (0.96, 0.07), (0.8, 0.2), (0.5, 0.3), (0.2, 0.34)]
    vs = [(0.46 * r * math.cos(math.tau * k / n), y, 0.58 * r * math.sin(math.tau * k / n) * (1.0 + 0.12 * math.sin(math.tau * k / n))) for r, y in rows for k in range(n)]
    fs = [(i * n + k, i * n + (k + 1) % n, i * n + n + (k + 1) % n, i * n + n + k) for i in range(4) for k in range(n)] + [tuple(range(4 * n, 5 * n)), tuple(range(n - 1, -1, -1))]
    p.solid(vs, fs, lambda i, nr, c: "Deri" if i == len(fs) - 1 or i < n else ("KaplumKoyu" if (i // n + (i % n) // 2) % 2 else "Kaplum"))
    p.tube([((0, 0.05, -0.5), 0.11, 0.1), ((0, 0.08, -0.68), 0.1, 0.09), ((0, 0.12, -0.8), 0.12, 0.11), ((0, 0.11, -0.93), 0.1, 0.09), ((0, 0.08, -1.02), 0.04, 0.04)], lambda s, a: "Deri" if 180 < a else "Kaplum", 9)
    for s in (-1, 1):
        p.blob((s * 0.1, 0.15, -0.88), (0.02, 0.025, 0.025), "Siyah", 6, 4)
    root = p.node("kaplumbaga", smooth=40)
    for s, nm in ((1, "sag"), (-1, "sol")):
        f = Part()
        f.fin([(0, 0, -0.12), (s * 0.38, 0, -0.22), (s * 0.82, 0, 0.12), (s * 0.78, 0, 0.2), (s * 0.4, 0, 0.1), (0, 0, 0.12)], (0, 1, 0), 0.035, "Kaplum")
        f.node("yuzgec_on_" + nm, (s * 0.34, 0.02, -0.36), root)
        h = Part()
        h.fin([(0, 0, -0.08), (s * 0.3, 0, 0.12), (s * 0.24, 0, 0.3), (0, 0, 0.12)], (0, 1, 0), 0.025, "Kaplum")
        h.node("yuzgec_arka_" + nm, (s * 0.26, 0.0, 0.44), root)


def fish(kind):
    """Sürü balığı: 1 m boyunda kurulur, oyunda küçültülür. Burnu -Z."""
    def fn():
        p = Part()
        if kind == 1:                            # gümüş, sarı çizgili, uzun
            col = lambda s, a: "Sari" if 0 < a < 30 or 150 < a < 180 else ("Mavi" if 30 < a < 150 else "Gumus")  # noqa: E731
            h, tail = 0.17, "Sari"
        elif kind == 2:                          # turuncu, küt
            col = lambda s, a: "Gumus" if s == 1 else ("MercanP" if 200 < a < 340 else "Turuncu")  # noqa: E731
            h, tail = 0.23, "Turuncu"
        else:                                    # yüksek gövdeli mavi
            col = lambda s, a: "Siyah" if 40 < a < 140 and s > 1 else "Mavi"  # noqa: E731
            h, tail = 0.3, "Sari"
        p.tube([((0, 0, -0.5), 0.02, 0.03), ((0, 0, -0.36), 0.08, h * 0.62), ((0, 0, -0.1), 0.1, h), ((0, 0, 0.16), 0.06, h * 0.62), ((0, 0, 0.32), 0.02, h * 0.25)], col, 8)
        p.fin([(0, 0, 0.28), (0, h * 1.05, 0.52), (0, 0.02, 0.42), (0, -h * 1.05, 0.52)], (1, 0, 0), 0.012, tail)
        p.fin([(0, h * 0.85, -0.18), (0, h * 1.55, 0.06), (0, h * 0.62, 0.18)], (1, 0, 0), 0.012, tail)
        for s in (-1, 1):
            p.blob((s * 0.075, h * 0.16, -0.36), (0.012, 0.025, 0.025), "Siyah", 6, 4)
        return p
    return fn


# ---------------------------------------------------------------- dalış takımı

def tank():
    """Sırt tüpü: kökü iki kürek kemiğinin arası, arkası +Z."""
    p = Part()
    p.lathe([(0.03, -0.36), (0.085, -0.33), (0.092, -0.28), (0.092, 0.17), (0.07, 0.24), (0.03, 0.27)], lambda s: "Sari" if 1 < s < 4 else "Demir", 14, (0, 0, 0.13))
    p.box((0, 0.3, 0.13), (0.12, 0.05, 0.05), "DemirAcik")
    for y in (-0.16, 0.08):
        p.lathe([(0.098, y), (0.098, y + 0.04)], "Lastik", 14, (0, 0, 0.13))
    p.box((0, -0.06, 0.025), (0.26, 0.44, 0.05), "Lastik")
    for s in (-1, 1):                            # omuz askıları ve hortum
        p.limb((s * 0.12, 0.13, 0.02), (s * 0.135, 0.2, -0.1), 0.022, 0.022, "Lastik", 6)
        p.limb((s * 0.135, 0.2, -0.1), (s * 0.12, 0.0, -0.17), 0.022, 0.022, "Lastik", 6)
    q = [(0.05, 0.3, 0.13), (0.17, 0.36, 0.07), (0.17, 0.38, -0.08), (0.06, 0.4, -0.16)]
    for a, b in zip(q, q[1:]):
        p.limb(a, b, 0.013, 0.013, "Lastik", 6)
    return p


def flipper():
    """Palet: kökü bilek, ucu -Z (ayak ucu yönü), tabanı -Y."""
    p = Part()
    p.tube([((0, -0.05, 0.07), 0.05, 0.05), ((0, -0.055, -0.08), 0.06, 0.05), ((0, -0.07, -0.2), 0.06, 0.03)], "Lastik", 8)
    vs = [(-0.06, -0.075, -0.16), (0.06, -0.075, -0.16), (0.125, -0.085, -0.62), (0.0, -0.085, -0.57), (-0.125, -0.085, -0.62)]
    p.fin(vs, (0, 1, 0), 0.012, "CamGobegi")
    for s in (-1, 1):
        p.limb((s * 0.06, -0.075, -0.14), (s * 0.12, -0.085, -0.6), 0.014, 0.008, "Lastik", 5)
    return p


def mask():
    """Maske: kökü başın ortası, yüzü -Z."""
    p = Part()
    p.tube([((0, 0.02, -0.075), 0.085, 0.055), ((0, 0.02, -0.125), 0.08, 0.05)], "Lastik", 10)
    p.tube([((0, 0.02, -0.122), 0.068, 0.038), ((0, 0.02, -0.13), 0.066, 0.036)], "CamGobegi", 10)
    p.box((0, -0.055, -0.12), (0.06, 0.04, 0.05), "Lastik")
    p.lathe([(0.108, 0.01), (0.108, 0.035)], "Lastik", 16, (0, 0, -0.005))
    return p


def speargun():
    """Zıpkın: kabzası kökte, ucu -Z."""
    p = Part()
    p.limb((0, 0.05, 0.16), (0, 0.05, -0.78), 0.018, 0.016, "Lastik", 8)
    p.box((0, 0.045, 0.08), (0.045, 0.07, 0.2), "Demir")
    p.box((0, -0.02, 0.03), (0.035, 0.12, 0.05), "Lastik", rx=0.25)
    for s in (-1, 1):
        p.limb((0, 0.05, -0.76), (s * 0.05, 0.06, -0.7), 0.012, 0.01, "Turuncu", 5)
        p.limb((s * 0.05, 0.06, -0.7), (0, 0.075, -0.1), 0.01, 0.01, "Turuncu", 5)
    return p


def bolt():
    p = Part()
    p.limb((0, 0, 0.45), (0, 0, -0.45), 0.012, 0.012, "DemirAcik", 6)
    p.limb((0, 0, -0.42), (0, 0, -0.56), 0.026, 0.002, "DemirAcik", 6)
    for s in (-1, 1):
        p.limb((0, 0, -0.42), (s * 0.05, 0, -0.32), 0.009, 0.004, "DemirAcik", 4)
    return p


def main():
    os.makedirs(OUT, exist_ok=True)
    jobs = {"batik": wreck, "capa": anchor, "kaya_1": rock(4, (1.5, 1.0, 1.2)), "kaya_2": rock(9, (1.0, 1.5, 1.1)), "mercan_1": coral_branch, "mercan_2": coral_fan,
            "mercan_3": coral_tube, "mercan_4": coral_brain, "sutun_1": column(4.6, False), "sutun_2": column(2.6, True), "alinlik": pediment, "amfora": amphora,
            "istiridye": oyster, "kasa": safe, "kopekbaligi": shark, "kaplumbaga": turtle, "balik_1": fish(1), "balik_2": fish(2), "balik_3": fish(3),
            "tup": tank, "palet": flipper, "maske": mask, "zipkin": speargun, "ok": bolt}
    smooth = {"amfora": 50, "tup": 40, "balik_1": 60, "balik_2": 60, "balik_3": 60, "mercan_1": 50, "mercan_3": 50, "maske": 40}
    for name, fn in jobs.items():
        if A.ONLY and name not in A.ONLY:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        MATS[:] = [A.make_palette()]
        p = fn()
        if p:
            p.node(name, smooth=smooth.get(name, 0))
        A.export(os.path.join(OUT, name + ".glb"))
        print("DALIS_OK", name, sum(len(q.vertices) - 2 for o in bpy.context.scene.objects if o.type == "MESH" for q in o.data.polygons), "ucgen")
        if A.PREVIEW:
            os.makedirs(A.PREVIEW, exist_ok=True)
            bpy.context.view_layer.update()
            A.preview(os.path.join(A.PREVIEW, name))


main()
