# Asfalt Kaçağı: Lunapark'ın modelleri (giriş kapısı, hız treni vagonu ve istasyonu, çarpışan araba ve pisti,
# atış poligonu, hedefler ve tüfek, serbest düşüş kulesi, atlıkarınca, ödül gişesi, pamuk şeker arabası, ödüller).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/lunapark.py -- [--onizleme KLASOR] [--sadece at,vagon]
# Çıktı: assets/models/lunapark/<ad>.glb. Yardımcılar ve paletin çoğu binalar.py'dendir.
# Biçim: kök zemindedir (vagonda ray yüzeyinde, halkada oturağın altında); taşıtlar ve at +Z'ye gider, gişe ve
# poligon +Z'ye bakar. "isik" gece parlar, "duvar" malzemesini oyun boyar. Ray ağ örgüsünü oyun kurar
# (scripts/coaster_track.gd). Ölçüler scripts/lunapark_site.gd ile AYNI olmalı.

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import binalar as B  # noqa: E402

for _n, _c in (("Kirmizi", (0.84, 0.09, 0.09)), ("Krem", (0.97, 0.92, 0.79)), ("Turkuaz", (0.05, 0.6, 0.64)), ("Lacivert", (0.08, 0.1, 0.27)),
               ("Tuy", (0.62, 0.4, 0.2)), ("TuyAcik", (0.88, 0.7, 0.46)), ("Beyaz", (0.96, 0.96, 0.95)), ("Eflatun", (0.62, 0.35, 0.8))):
    B.INDEX[_n] = len(B.PALETTE)
    B.PALETTE.append((_n, _c))

OUT = os.path.join(B.ROOT, "assets", "models", "lunapark")
Part = B.Part
O = (0, 0, 0)
PIST = (12.0, 8.0)       # çarpışan araba pistinin yarı eni ve boyu
KULE = 44.0
ATLI = 6.2               # atlıkarıncanın yarıçapı


def ring_fan(p, y0, r0, y1, r1, n, cols, base=(0, 0), step=1):
    """Koni ya da tente: n dilim, renkler sırayla."""
    bx, bz = base
    for k in range(n):
        a, b = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
        q = [(bx + r0 * math.cos(a), y0, bz + r0 * math.sin(a)), (bx + r0 * math.cos(b), y0, bz + r0 * math.sin(b)),
             (bx + r1 * math.cos(b), y1, bz + r1 * math.sin(b)), (bx + r1 * math.cos(a), y1, bz + r1 * math.sin(a))]
        t = 0.05
        low = [(x, y - t, z) for x, y, z in q]
        p.solid(q + low, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], cols[(k // step) % len(cols)])


def scallop(p, x0, x1, y, z, n, h, cols, t=0.06, along="x"):
    """Tentenin sarkan üçgen dilimleri."""
    w = (x1 - x0) / n
    for k in range(n):
        a, b = x0 + w * k, x0 + w * (k + 1)
        pts = [(a, y), (b, y), (b, y - h * 0.55), ((a + b) / 2, y - h), (a, y - h * 0.55)]
        f = (lambda u, v, d: (u, v, z + d)) if along == "x" else (lambda u, v, d: (z + d, v, u))
        vs = [f(u, v, -t / 2) for u, v in pts] + [f(u, v, t / 2) for u, v in pts]
        p.solid(vs, [(0, 1, 2, 3, 4), (9, 8, 7, 6, 5)] + [(i, 5 + i, 5 + (i + 1) % 5, (i + 1) % 5) for i in range(5)], cols[k % len(cols)])


def bulbs(p, pts, r=0.09):
    for q in pts:
        p.box(q, (r * 2, r * 2, r * 2), "LIGHT", ry=math.pi / 4)


def loft(p, rings, color, cap=True):
    """Kesitleri (aynı sayıda köşe) birbirine bağlar."""
    n = len(rings[0])
    vs = [q for r in rings for q in r]
    fs = [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for i in range(len(rings) - 1) for k in range(n)]
    if cap:
        fs += [tuple(range(n)), tuple(range(len(vs) - 1, len(vs) - n - 1, -1))]
    return p.solid(vs, fs, color)


def oval(c, rx, ry, n=10, axis="z", rot=0.0):
    """Eksene dik elips kesit. rot: kesitin öne eğimi (x ekseni çevresinde)."""
    cx, cy, cz = c
    out = []
    for k in range(n):
        a = 2 * math.pi * k / n
        u, v = rx * math.cos(a), ry * math.sin(a)
        if axis == "z":
            out.append((cx + u, cy + v * math.cos(rot), cz + v * math.sin(rot)))
        else:
            out.append((cx + u, cy, cz + v))
    return out


def kapi():
    """Giriş: çizgili iki kule ve aralarında ampullü kemer. Açıklık 16 m (x)."""
    p = Part()
    for s in (-1, 1):
        x = s * 9.3
        p.cyl((x, 0, 0), 1.35, 0.5, "Lacivert", seg=16)
        for k in range(8):
            a, b = 2 * math.pi * k / 8, 2 * math.pi * (k + 1) / 8
            q = [(x + 1.15 * math.cos(t), y, 1.15 * math.sin(t)) for y in (0.5, 6.4) for t in (a, (a + b) / 2, b)]
            p.solid(q + [(x, 0.5, 0), (x, 6.4, 0)], [(0, 1, 4, 3), (1, 2, 5, 4), (0, 3, 7, 6), (2, 6, 7, 5), (3, 4, 5, 7), (0, 6, 2, 1)], "Kirmizi" if k % 2 else "Krem")
        p.cyl((x, 6.4, 0), 1.4, 0.35, "Altin", seg=16)
        ring_fan(p, 6.75, 1.75, 9.3, 0.08, 12, ["Kirmizi", "Krem"], base=(x, 0))
        p.cyl((x, 9.2, 0), 0.05, 1.3, "Altin", seg=6)
        p.solid([(x, 10.5, -0.02), (x, 9.9, -0.02), (x + 1.0, 10.2, -0.02), (x, 10.5, 0.02), (x, 9.9, 0.02), (x + 1.0, 10.2, 0.02)],
                [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "Turkuaz")
        bulbs(p, [(x + 1.62 * math.cos(2 * math.pi * k / 12), 6.62, 1.62 * math.sin(2 * math.pi * k / 12)) for k in range(12)])
    # kemer: yay biçimli tabela
    n = 14
    rows = []
    for k in range(n + 1):
        u = -1 + 2 * k / n
        x, up = 8.2 * u, 1.35 * (1 - u * u)
        rows.append((x, 4.9 + up, 6.7 + up * 1.25))
    for k in range(n):
        (xa, a0, a1), (xb, b0, b1) = rows[k], rows[k + 1]
        for z0, z1, col, g in ((-0.14, 0.14, "Lacivert", 0.0), (-0.2, 0.2, "Altin", 1.0)):
            if g:
                for lo, hi, lo2, hi2 in ((a0 - 0.12, a0 + 0.06, b0 - 0.12, b0 + 0.06), (a1 - 0.06, a1 + 0.12, b1 - 0.06, b1 + 0.12)):
                    q = [(xa, lo, z0), (xb, lo2, z0), (xb, hi2, z0), (xa, hi, z0)]
                    p.solid(q + [(x, y, z1) for x, y, _ in q], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], col)
            else:
                q = [(xa, a0, z0), (xb, b0, z0), (xb, b1, z0), (xa, a1, z0)]
                p.solid(q + [(x, y, z1) for x, y, _ in q], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], col)
        for s in (-1, 1):
            bulbs(p, [((xa + xb) / 2, (a0 + b0) / 2, s * 0.24), ((xa + xb) / 2, (a1 + b1) / 2, s * 0.24)], 0.07)
    return {"govde": (p, O)}


def koltuk(p, x, y, z, col="Koyu"):
    p.block(x - 0.33, y, z - 0.3, x + 0.33, y + 0.14, z + 0.24, col)
    p.box((x, y + 0.48, z - 0.34), (0.66, 0.86, 0.14), col, rx=-0.14)
    p.box((x, y + 0.95, z - 0.4), (0.34, 0.24, 0.12), col, rx=-0.14)


def vagon(front=False):
    """Hız treni vagonu: 2 sıra x 2 koltuk, ray y=0'da. Koltuklar x=±0.42, z=+0.42 ve -0.78."""
    p = Part()
    p.block(-0.62, 0.12, -1.25, 0.62, 0.34, 1.2, "Koyu")
    for z in (-0.95, 0.95):   # tekerler rayı üstten ve yandan kavrar
        for s in (-1, 1):
            p.cyl((s * 0.55 - 0.07, 0.13, z), 0.13, 0.14, "Turuncu", seg=10, axis="x")
            p.cyl((s * 0.72, -0.02, z), 0.1, 0.1, "Metal", seg=8)
            p.block(s * 0.7 - 0.05, -0.02, z - 0.16, s * 0.7 + 0.05, 0.3, z + 0.16, "Metal")
    nose = 2.05 if front else 1.38
    top = [(-1.36, 0.8), (-1.0, 0.92), (-0.2, 0.74), (0.3, 0.86), (0.95, 0.98), (1.36, 0.9)]
    if front:
        top = top[:-1] + [(1.4, 0.94), (2.05, 0.5)]
    for s in (-1, 1):
        for (za, ya), (zb, yb) in zip(top, top[1:]):
            xa = 0.84 if za < 1.3 else 0.6
            xb = 0.84 if zb < 1.35 else (0.62 if zb < 1.5 else 0.25)
            if not front:
                xa = xb = 0.84
            q = []
            for x, y, z in ((xa, 0.24, za), (xb, 0.24, zb), (xb, yb, zb), (xa, ya, za)):
                q.append((s * x, y, z))
            q2 = [(s * (abs(x) - 0.08), y, z) for x, y, z in q]
            p.solid(q + q2, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "Kirmizi")
            e = [(q[3][0], q[3][1] + 0.03, q[3][2]), (q[2][0], q[2][1] + 0.03, q[2][2])]
            B.beam(p, e[0], e[1], 0.08, "Altin")
        p.block(s * 0.845 - 0.012, 0.42, -1.3, s * 0.845 + 0.012, 0.52, 0.95 if front else 1.3, "Krem")
        p.solid([(s * 0.862, 0.66, -0.95), (s * 0.862, 0.6, -0.2), (s * 0.862, 0.56, -0.95), (s * 0.85, 0.66, -0.95), (s * 0.85, 0.6, -0.2), (s * 0.85, 0.56, -0.95)],
                [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "Sari")
    p.block(-0.8, 0.24, -1.38, 0.8, 0.86, -1.28, "Kirmizi")
    if front:
        loft(p, [[(-0.8, 0.24, 1.3), (0.8, 0.24, 1.3), (0.78, 0.95, 1.3), (-0.78, 0.95, 1.3)], [(-0.55, 0.26, 1.75), (0.55, 0.26, 1.75), (0.5, 0.78, 1.72), (-0.5, 0.78, 1.72)],
                 [(-0.22, 0.34, 2.1), (0.22, 0.34, 2.1), (0.2, 0.54, 2.08), (-0.2, 0.54, 2.08)]], "Kirmizi")
        loft(p, [[(-0.16, 0.95, 1.32), (0.16, 0.95, 1.32), (0.16, 0.99, 1.32), (-0.16, 0.99, 1.32)], [(-0.12, 0.78, 1.74), (0.12, 0.78, 1.74), (0.12, 0.82, 1.75), (-0.12, 0.82, 1.75)],
                 [(-0.06, 0.55, 2.09), (0.06, 0.55, 2.09), (0.06, 0.58, 2.11), (-0.06, 0.58, 2.11)]], "Sari")
        for s in (-1, 1):
            p.box((s * 0.4, 0.58, 1.83), (0.2, 0.16, 0.12), "LIGHT", ry=s * 0.55)
    else:
        p.block(-0.8, 0.24, 1.28, 0.8, 0.9, 1.38, "Kirmizi")
    p.block(-0.1, 0.16, -1.62, 0.1, 0.3, -1.2, "Metal")
    for z in (0.42, -0.78):
        for x in (-0.42, 0.42):
            koltuk(p, x, 0.34, z)
        p.block(-0.72, 0.76, z + 0.34, 0.72, 0.83, z + 0.41, "Sari")    # emniyet kolu
        for x in (-0.72, 0.72):
            p.block(x - 0.04, 0.5, z + 0.34, x + 0.04, 0.8, z + 0.41, "Metal")
    return {"govde": (p, O)}


def istasyon():
    """Hız treni istasyonu: 26 m peron, ray arkasında (-Z), merdiven önünde (+Z), çizgili çatı."""
    p = Part()
    p.block(-13, 0, -2.0, 13, 1.3, 2.0, "Tas")
    p.block(-13.05, 1.18, -2.05, 13.05, 1.32, 2.05, "AhsapKoyu")
    p.block(-13, 1.32, -2.02, 13, 1.34, -1.75, "Sari")
    for k in range(5):
        p.block(-3.0, 0, 2.0 + k * 0.32, 3.0, 1.3 - 0.26 * k, 2.32 + k * 0.32, "Beton")
    for s in (-1, 1):
        B.beam(p, (s * 3.0, 0.95, 3.6), (s * 3.0, 2.2, 2.0), 0.07, "Altin")
        p.block(s * 3.0 - 0.04, 0, 3.55, s * 3.0 + 0.04, 0.95, 3.63, "Altin")
    for k in range(6):
        x = -12.5 + 5.0 * k
        for z in (1.7,):
            p.cyl((x, 1.3, z), 0.12, 3.4, "Krem", seg=8)
        p.cyl((x, 0, -6.1), 0.14, 4.7, "Krem", seg=8)
        B.beam(p, (x, 4.65, 1.7), (x, 4.65, -6.1), 0.16, "Lacivert")
        if abs(x) > 3:
            p.block(x - 2.0, 1.32, 1.74, x + 2.0, 1.4, 1.82, "Altin") if abs(x) < 11 else None
    # korkuluk
    for s in (-1, 1):
        p.block(min(s * 3.0, s * 13), 2.2, 1.84, max(s * 3.0, s * 13), 2.28, 1.92, "Altin")
        for k in range(21):
            x = s * (3.0 + k * 0.5)
            p.block(x - 0.02, 1.32, 1.86, x + 0.02, 2.2, 1.9, "Krem")
    # beşik çatı, dilim dilim
    n = 26
    for k in range(n):
        xa, xb = -13.6 + 27.2 * k / n, -13.6 + 27.2 * (k + 1) / n
        col = "Kirmizi" if k % 2 else "Krem"
        for (za, ya), (zb, yb) in (((2.6, 4.7), (-2.2, 6.6)), ((-2.2, 6.6), (-7.0, 4.7))):
            q = [(xa, ya, za), (xb, ya, za), (xb, yb, zb), (xa, yb, zb)]
            p.solid(q + [(x, y - 0.12, z) for x, y, z in q], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], col)
    scallop(p, -13.6, 13.6, 4.72, 2.62, 26, 0.55, ["Krem", "Kirmizi"])
    bulbs(p, [(-13 + k * 1.0, 4.8, 2.7) for k in range(27)], 0.07)
    p.block(-5.4, 5.0, 2.55, 5.4, 6.6, 2.75, "Lacivert")
    for y in (5.0, 6.52):
        p.block(-5.5, y, 2.5, 5.5, y + 0.1, 2.82, "Altin")
    # kapı kolları
    for z in (0.42, -0.78, -2.58, -3.78, -5.58, -6.78):
        x = 6.0 + z
        p.block(x - 0.5, 1.32, -1.65, x - 0.44, 2.2, -1.59, "Metal")
        p.block(x - 0.47, 2.05, -1.65, x + 0.5, 2.13, -1.59, "Kirmizi")
    return {"govde": (p, O)}


def carpisan():
    """Çarpışan araba: 2,1 x 1,45 m, kauçuk tamponlu; gövdesi "duvar". Anteni ayrıdır (yalnız pistte)."""
    p = Part()

    def ov(y, rx, rz, n=16, dz=0.0):
        out = []
        for k in range(n):
            a = 2 * math.pi * k / n
            c, s = math.cos(a), math.sin(a)
            e = 0.62
            out.append((rx * math.copysign(abs(c) ** e, c), y, dz + rz * math.copysign(abs(s) ** e, s)))
        return out
    loft(p, [ov(0.1, 0.66, 0.98), ov(0.13, 0.73, 1.05), ov(0.3, 0.75, 1.07), ov(0.34, 0.68, 1.0)], "Koyu")
    loft(p, [ov(0.18, 0.755, 1.075), ov(0.23, 0.755, 1.075)], "MetalAcik")
    loft(p, [ov(0.33, 0.68, 1.0), ov(0.42, 0.68, 0.98), ov(0.46, 0.6, 0.9)], "WALL")
    # burun ve kuyruk
    loft(p, [[(-0.62, 0.36, 0.3), (0.62, 0.36, 0.3), (0.6, 0.72, 0.3), (0.32, 0.8, 0.3), (-0.32, 0.8, 0.3), (-0.6, 0.72, 0.3)],
             [(-0.6, 0.36, 0.7), (0.6, 0.36, 0.7), (0.54, 0.62, 0.68), (0.3, 0.7, 0.66), (-0.3, 0.7, 0.66), (-0.54, 0.62, 0.68)],
             [(-0.42, 0.36, 0.95), (0.42, 0.36, 0.95), (0.36, 0.46, 0.93), (0.2, 0.5, 0.92), (-0.2, 0.5, 0.92), (-0.36, 0.46, 0.93)]], "WALL")
    for s in (-1, 1):
        loft(p, [[(s * 0.62, 0.36, 0.32), (s * 0.5, 0.36, 0.32), (s * 0.5, 0.74, 0.32), (s * 0.62, 0.7, 0.32)],
                 [(s * 0.64, 0.36, -0.3), (s * 0.52, 0.36, -0.3), (s * 0.52, 0.56, -0.3), (s * 0.64, 0.54, -0.3)],
                 [(s * 0.6, 0.36, -0.86), (s * 0.48, 0.36, -0.86), (s * 0.48, 0.86, -0.92), (s * 0.58, 0.8, -0.9)]], "WALL")
        p.cyl((s * 0.36, 0.56, 0.72), 0.1, 0.1, "LIGHT", seg=10, axis="z")
        p.box((s * 0.4, 0.6, -0.99), (0.16, 0.1, 0.05), "Kirmizi")
    p.block(-0.54, 0.4, -0.95, 0.54, 0.98, -0.82, "WALL")
    p.block(-0.1, 0.71, 0.3, 0.1, 0.735, 0.68, "Krem")
    p.block(-0.5, 0.4, -0.8, 0.5, 0.52, -0.22, "Krem")
    p.box((0, 0.76, -0.76), (0.98, 0.5, 0.12), "Krem", rx=-0.12)
    p.block(-0.5, 0.36, -0.25, 0.5, 0.4, 0.3, "Koyu")
    B.beam(p, (0, 0.62, 0.3), (0, 0.8, 0.1), 0.05, "Metal")
    n = 12
    c, up, sd = (0, 0.82, 0.08), (0, 0.9, 0.42), (1, 0, 0)
    for k in range(n):
        a, b = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
        P = lambda t: tuple(c[i] + 0.17 * (math.cos(t) * sd[i] + math.sin(t) * up[i]) for i in range(3))
        B.beam(p, P(a), P(b), 0.035, "Koyu")
    q = Part()
    q.cyl((0, 0.9, -0.9), 0.03, 2.75, "MetalAcik", seg=6)
    q.block(-0.03, 3.62, -1.2, 0.03, 3.68, -0.86, "Altin")
    return {"govde": (p, O), "anten": (q, O)}


def pist():
    """Çarpışan araba salonu: çelik zemin, kauçuk eşik, 10 direk, çizgili tente ve ampuller."""
    p = Part()
    hx, hz = PIST
    p.block(-hx - 1.0, 0, -hz - 1.0, hx + 1.0, 0.1, hz + 1.0, "Lacivert")
    p.block(-hx, 0.1, -hz, hx, 0.12, hz, "Metal")
    for k in range(1, 8):
        x = -hx + 3.0 * k
        p.block(x - 0.02, 0.12, -hz, x + 0.02, 0.124, hz, "Koyu")
    for z0, z1, x0, x1 in ((-hz - 0.35, -hz, -hx - 0.35, hx + 0.35), (hz, hz + 0.35, -hx - 0.35, hx + 0.35), (-hz, hz, -hx - 0.35, -hx), (-hz, hz, hx, hx + 0.35)):
        p.block(x0, 0.1, z0, x1, 0.42, z1, "Koyu")
        p.block(x0 + 0.05, 0.42, z0 + 0.05, x1 - 0.05, 0.46, z1 - 0.05, "Sari")
    for x in (-hx - 0.6, -hx / 3, hx / 3, hx + 0.6):
        for s in (-1, 1):
            z = s * (hz + 0.6)
            for k in range(7):
                p.cyl((x, 0.1 + k * 0.6, z), 0.13, 0.6, "Kirmizi" if k % 2 else "Krem", seg=8)
    p.block(-hx - 1.0, 4.3, -hz - 1.0, hx + 1.0, 4.36, hz + 1.0, "Metal")     # gerilimli tavan
    for k in range(17):
        x = -hx - 1.0 + (2 * hx + 2) * k / 16
        p.block(x - 0.03, 4.24, -hz - 1, x + 0.03, 4.3, hz + 1, "MetalAcik")
    # kırma çatı
    y0, y1 = 5.3, 6.9
    X, Z, rx = hx + 1.3, hz + 1.3, hx * 0.45
    def quad(q, col):
        p.solid(q + [(x, y - 0.1, z) for x, y, z in q], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], col)
    n = 16
    for k in range(n):
        a, b = k / n, (k + 1) / n
        for s in (-1, 1):
            quad([(-X + 2 * X * a, y0, s * Z), (-X + 2 * X * b, y0, s * Z), (-rx + 2 * rx * b, y1, 0), (-rx + 2 * rx * a, y1, 0)], "Turkuaz" if k % 2 else "Krem")
    for k in range(10):
        a, b = k / 10, (k + 1) / 10
        for s in (-1, 1):
            q = [(s * X, y0, -Z + 2 * Z * a), (s * X, y0, -Z + 2 * Z * b), (s * rx, y1, 0)]
            p.solid(q + [(x, y - 0.1, z) for x, y, z in q], [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "Turkuaz" if k % 2 else "Krem")
    for s in (-1, 1):
        p.block(-X, 4.36, s * Z - 0.08, X, 5.3, s * Z + 0.08, "Lacivert")
        p.block(s * X - 0.08, 4.36, -Z, s * X + 0.08, 5.3, Z, "Lacivert")
        scallop(p, -X, X, 4.4, s * Z, 22, 0.5, ["Turkuaz", "Krem"])
        scallop(p, -Z, Z, 4.4, s * X, 14, 0.5, ["Turkuaz", "Krem"], along="z")
        bulbs(p, [(-X + 0.6 + k * (2 * X - 1.2) / 24, 5.22, s * (Z + 0.12)) for k in range(25)], 0.08)
        bulbs(p, [(s * (X + 0.12), 5.22, -Z + 0.6 + k * (2 * Z - 1.2) / 16) for k in range(17)], 0.08)
    for x in (-8, 0, 8):
        for z in (-4, 4):
            p.block(x - 0.7, 4.16, z - 0.09, x + 0.7, 4.24, z + 0.09, "LIGHT")
    return {"govde": (p, O)}


def poligon():
    """Atış poligonu: 8 m en, 5,5 m derinlik; tezgâh önde (+Z), üç hedef rayı arkada."""
    p = Part()
    p.block(-4, 0, -5.5, 4, 0.1, 0, "AhsapKoyu")
    p.block(-4, 0, -5.6, 4, 3.6, -5.45, "Lacivert")
    for s in (-1, 1):
        p.block(s * 4 - 0.08, 0, -5.5, s * 4 + 0.08, 3.6, 0, "Kirmizi")
        for k in range(5):
            p.block(s * 4 - 0.1, 0, -5.4 + k * 1.1, s * 4 + 0.1, 3.6, -4.85 + k * 1.1, "Krem")
        p.cyl((s * 3.95, 0, 0.05), 0.12, 3.7, "Altin", seg=10)
    p.block(-4, 0, -0.6, 4, 0.95, 0, "Kirmizi")
    for k in range(8):
        p.block(-4 + k, 0.02, -0.02, -3.5 + k, 0.93, 0.02, "Krem")
    p.block(-4.1, 0.95, -0.7, 4.1, 1.03, 0.12, "Ahsap")
    # raylar: dalga biçimli ön perdeler
    for y, z, col in ((0.95, -3.4, "BoruMavi"), (1.62, -4.2, "Turkuaz"), (2.3, -4.95, "BoruMavi")):
        n = 16
        for k in range(n):
            x0, x1 = -3.9 + 7.8 * k / n, -3.9 + 7.8 * (k + 1) / n
            pts = [(x0, y - 0.45), (x1, y - 0.45), (x1, y), ((x0 + x1) / 2, y + 0.12), (x0, y)]
            vs = [(u, v, z) for u, v in pts] + [(u, v, z + 0.05) for u, v in pts]
            p.solid(vs, [(0, 1, 2, 3, 4), (9, 8, 7, 6, 5)] + [(i, 5 + i, 5 + (i + 1) % 5, (i + 1) % 5) for i in range(5)], col)
    p.solid([(3.0, 2.95, -5.43), (3.35, 2.95, -5.43), (3.35, 3.3, -5.43), (3.0, 3.3, -5.43)], [(0, 1, 2, 3)], "Sari")
    # tente
    n = 12
    for k in range(n):
        xa, xb = -4.4 + 8.8 * k / n, -4.4 + 8.8 * (k + 1) / n
        for (za, ya), (zb, yb) in (((0.9, 3.35), (-2.4, 4.6)), ((-2.4, 4.6), (-5.9, 3.6))):
            q = [(xa, ya, za), (xb, ya, za), (xb, yb, zb), (xa, yb, zb)]
            p.solid(q + [(x, y - 0.08, z) for x, y, z in q], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "Kirmizi" if k % 2 else "Krem")
    scallop(p, -4.4, 4.4, 3.38, 0.92, 12, 0.42, ["Krem", "Kirmizi"])
    p.block(-2.6, 3.7, 0.72, 2.6, 4.7, 0.9, "Lacivert")
    p.block(-2.7, 3.62, 0.68, 2.7, 3.72, 0.96, "Altin")
    p.block(-2.7, 4.68, 0.68, 2.7, 4.78, 0.96, "Altin")
    bulbs(p, [(-2.5 + k * 0.5, 4.86, 0.84) for k in range(11)], 0.07)
    bulbs(p, [(-3.6 + k * 0.9, 3.42, -0.5) for k in range(9)], 0.06)
    for s in (-1, 1):   # duvarda ödüller
        for k in range(3):
            teddy(p, (s * 3.7, 1.25 + k * 0.72, -1.4 - k * 0.5), 0.5, ("Pembe", "TuyAcik", "Turkuaz")[k])
    return {"govde": (p, O)}


def teddy(p, at, h, col="Tuy", light="TuyAcik"):
    """Oturan peluş ayı, h boyunda, +Z'ye bakar."""
    x, y, z = at
    k = h
    p.ball((x, y + 0.27 * k, z), 0.25 * k, col, sub=2)
    p.ball((x, y + 0.26 * k, z + 0.09 * k), 0.19 * k, light, sub=2)
    p.ball((x, y + 0.68 * k, z + 0.02 * k), 0.22 * k, col, sub=2)
    p.ball((x, y + 0.62 * k, z + 0.19 * k), 0.095 * k, light, sub=1)
    p.ball((x, y + 0.65 * k, z + 0.28 * k), 0.032 * k, "Koyu", sub=1)
    for s in (-1, 1):
        p.ball((x + s * 0.17 * k, y + 0.88 * k, z), 0.085 * k, col, sub=1)
        p.ball((x + s * 0.17 * k, y + 0.88 * k, z + 0.04 * k), 0.055 * k, light, sub=1)
        p.ball((x + s * 0.085 * k, y + 0.73 * k, z + 0.205 * k), 0.028 * k, "Koyu", sub=1)
        p.ball((x + s * 0.27 * k, y + 0.4 * k, z + 0.08 * k), 0.1 * k, col, sub=1)
        p.ball((x + s * 0.17 * k, y + 0.09 * k, z + 0.24 * k), 0.12 * k, col, sub=1)
        p.ball((x + s * 0.17 * k, y + 0.09 * k, z + 0.34 * k), 0.07 * k, light, sub=1)


def ayi():
    p = Part()
    teddy(p, O, 0.62)
    p.box((0.0, 0.3, 0.17), (0.12, 0.05, 0.04), "Kirmizi")
    for s in (-1, 1):
        p.box((s * 0.07, 0.31, 0.16), (0.09, 0.09, 0.03), "Kirmizi", ry=s * 0.3)
    return {"govde": (p, O)}


def plate(p, outline, col, t=0.03, z=0.0):
    n = len(outline)
    vs = [(x, y, z - t / 2) for x, y in outline] + [(x, y, z + t / 2) for x, y in outline]
    p.solid(vs, [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)], col)


def disc(cx, cy, r, n=14, a0=0.0):
    return [(cx + r * math.cos(a0 + 2 * math.pi * k / n), cy + r * math.sin(a0 + 2 * math.pi * k / n)) for k in range(n)]


def ordek():
    """Teneke ördek hedefi, 50 cm; kökü altta (devrilme ekseni), +X'e gider, +Z'ye bakar."""
    p = Part()
    plate(p, [(-0.26, 0.2), (-0.2, 0.08), (0.12, 0.08), (0.22, 0.16), (0.22, 0.26), (0.05, 0.27), (-0.1, 0.24), (-0.27, 0.33)], "Sari")
    plate(p, disc(0.15, 0.37, 0.12), "Sari", 0.032)
    plate(p, [(0.25, 0.41), (0.37, 0.37), (0.25, 0.33)], "Turuncu")
    plate(p, disc(0.18, 0.4, 0.022, 8), "Koyu", 0.045)
    plate(p, [(-0.12, 0.12), (0.06, 0.12), (0.1, 0.2), (-0.14, 0.23)], "Turuncu", 0.04)
    p.block(-0.02, 0, -0.02, 0.02, 0.1, 0.02, "Metal")
    return {"govde": (p, O)}


def yildiz():
    p = Part()
    o = [((0.2 if k % 2 == 0 else 0.09) * math.sin(math.pi * k / 5), 0.26 + (0.2 if k % 2 == 0 else 0.09) * math.cos(math.pi * k / 5)) for k in range(10)]
    plate(p, disc(0, 0.26, 0.21, 16), "Kirmizi", 0.025, -0.01)
    plate(p, o, "Altin", 0.04)
    p.block(-0.015, 0, -0.02, 0.015, 0.1, 0.02, "Metal")
    return {"govde": (p, O)}


def hedef():
    """Üst raydaki altın hedef: halka halka nişan tahtası."""
    p = Part()
    for r, col, t in ((0.24, "Altin", 0.02), (0.2, "Beyaz", 0.03), (0.14, "Kirmizi", 0.04), (0.08, "Beyaz", 0.05), (0.04, "Kirmizi", 0.06)):
        plate(p, disc(0, 0.28, r, 18), col, t)
    p.block(-0.015, 0, -0.02, 0.015, 0.1, 0.02, "Metal")
    return {"govde": (p, O)}


def panda():
    """Vurulmaması gereken hedef."""
    p = Part()
    for s in (-1, 1):
        plate(p, disc(s * 0.13, 0.46, 0.065, 10), "Koyu", 0.025)
    plate(p, disc(0, 0.3, 0.2, 16), "Beyaz", 0.03)
    for s in (-1, 1):
        plate(p, disc(s * 0.075, 0.33, 0.05, 10), "Koyu", 0.04)
        plate(p, disc(s * 0.07, 0.335, 0.017, 6), "Beyaz", 0.05)
    plate(p, disc(0, 0.25, 0.03, 8), "Koyu", 0.045)
    p.block(-0.015, 0, -0.02, 0.015, 0.12, 0.02, "Metal")
    return {"govde": (p, O)}


def tufek():
    """Mantar tüfeği, namlu -Z'ye (kameranın baktığı yöne)."""
    p = Part()
    p.cyl((0, 0.02, -0.62), 0.02, 0.62, "Metal", seg=8, axis="z")
    p.cyl((0, 0.02, -0.64), 0.028, 0.08, "Altin", seg=8, axis="z")
    p.cyl((0, 0.02, -0.67), 0.017, 0.05, "TuyAcik", seg=8, axis="z")
    p.block(-0.022, -0.04, -0.4, 0.022, 0.0, 0.02, "Ahsap")
    p.block(-0.024, -0.05, 0.0, 0.024, 0.05, 0.2, "Kirmizi")
    p.box((0, -0.05, 0.36), (0.044, 0.11, 0.36), "Ahsap", rx=0.22)
    p.block(-0.006, 0.05, -0.02, 0.006, 0.075, 0.02, "Koyu")
    p.block(-0.004, 0.04, -0.62, 0.004, 0.066, -0.6, "Koyu")
    return {"govde": (p, O)}


def kule():
    """Serbest düşüş kulesi: kafes gövde, tepede taç, ışık şeritleri."""
    p = Part()
    w = 0.8
    p.cyl((0, 0, 0), 4.4, 0.25, "Lacivert", seg=28)
    p.cyl((0, 0.25, 0), 3.9, 0.08, "Turkuaz", seg=28)
    p.block(-1.2, 0.3, -1.2, 1.2, 1.1, 1.2, "Kirmizi")
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.block(sx * w - 0.12, 0.3, sz * w - 0.12, sx * w + 0.12, KULE - 1.5, sz * w + 0.12, "Krem")
    n = 21
    for k in range(n):
        y0, y1 = 1.0 + (KULE - 2.6) * k / n, 1.0 + (KULE - 2.6) * (k + 1) / n
        s = 1 if k % 2 else -1
        col = "Kirmizi" if (k // 2) % 2 else "Turkuaz"
        for f in ((-s * w, -w, s * w, -w), (s * w, w, -s * w, w), (-w, s * w, -w, -s * w), (w, -s * w, w, s * w)):
            B.beam(p, (f[0], y0, f[1]), (f[2], y1, f[3]), 0.1, col)
        for q in ((-w, -w, w, -w), (-w, w, w, w), (-w, -w, -w, w), (w, -w, w, w)):
            B.beam(p, (q[0], y1, q[1]), (q[2], y1, q[3]), 0.09, "Krem")
    for sx, sz in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        p.block(sx * 0.9 - 0.05, 1.2, sz * 0.9 - 0.05, sx * 0.9 + 0.05, KULE - 1.6, sz * 0.9 + 0.05, "LIGHT")
    p.block(-1.3, KULE - 1.6, -1.3, 1.3, KULE - 1.2, 1.3, "Lacivert")
    p.cyl((0, KULE - 1.2, 0), 2.6, 0.5, "Altin", seg=20)
    ring_fan(p, KULE - 0.7, 2.7, KULE + 2.0, 0.06, 16, ["Kirmizi", "Krem"])
    bulbs(p, [(2.68 * math.cos(2 * math.pi * k / 20), KULE - 0.95, 2.68 * math.sin(2 * math.pi * k / 20)) for k in range(20)], 0.1)
    p.cyl((0, KULE + 1.9, 0), 0.05, 1.8, "Altin", seg=6)
    return {"govde": (p, O)}


def halka():
    """Kulenin oturaklı halkası: 12 koltuk dışarı bakar, oturak y=0.62, yarıçap 2,05."""
    p = Part()
    for s in (-1, 1):
        for a in (0, 1):
            if a:
                p.block(s * 1.25 - 0.15, 0.2, -1.4, s * 1.25 + 0.15, 1.9, 1.4, "Kirmizi")
            else:
                p.block(-1.4, 0.2, s * 1.25 - 0.15, 1.4, 1.9, s * 1.25 + 0.15, "Kirmizi")
    p.block(-1.45, 1.9, -1.45, 1.45, 2.0, 1.45, "Altin")
    for k in range(12):
        a = 2 * math.pi * k / 12
        c, s = math.cos(a), math.sin(a)
        f = lambda x, y, z: (x * s + z * c, y, -x * c + z * s)   # yerel +Z dışarı

        def bx(x0, y0, z0, x1, y1, z1, col):
            vs = [f(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
            p.solid(vs, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], col)
        col = ("Turkuaz", "Sari")[k % 2]
        bx(-0.36, 0.48, 1.6, 0.36, 0.62, 2.3, col)
        bx(-0.36, 0.5, 1.56, 0.36, 1.75, 1.7, col)
        for t in (-1, 1):
            bx(t * 0.27 - 0.045, 1.0, 1.7, t * 0.27 + 0.045, 1.7, 1.78, "Koyu")
            bx(t * 0.27 - 0.045, 1.0, 1.75, t * 0.27 + 0.045, 1.08, 2.15, "Koyu")
        bx(-0.33, 0.96, 2.08, 0.33, 1.06, 2.18, "Koyu")
    for k in range(24):
        a = 2 * math.pi * (k + 0.5) / 24
        p.box((1.62 * math.cos(a), 1.92, 1.62 * math.sin(a)), (0.14, 0.14, 0.14), "LIGHT")
    return {"govde": (p, O)}


def atli_taban():
    p = Part()
    p.cyl((0, 0, 0), ATLI + 0.7, 0.2, "Lacivert", seg=36)
    p.cyl((0, 0.2, 0), ATLI + 0.35, 0.12, "Krem", seg=36)
    return {"govde": (p, O)}


def atli_doner():
    """Atlıkarıncanın dönen kısmı: platform, aynalı göbek, tente. Direkler ve atlar oyunda takılır."""
    p = Part()
    p.cyl((0, 0.32, 0), ATLI, 0.14, "AhsapKoyu", seg=36, cap="Ahsap")
    p.cyl((0, 0.46, 0), 1.5, 3.7, "Krem", seg=12)
    for k in range(12):
        a = 2 * math.pi * (k + 0.5) / 12
        x, z = 1.47 * math.cos(a), 1.47 * math.sin(a)
        p.box((x, 2.2, z), (0.06, 2.2, 0.52), "MetalAcik", ry=-a)
        p.box((x, 3.5, z), (0.1, 0.24, 0.62), "Altin", ry=-a)
        p.box((x, 0.85, z), (0.1, 0.4, 0.62), "Kirmizi" if k % 2 else "Turkuaz", ry=-a)
    ring_fan(p, 4.5, ATLI + 0.25, 6.6, 0.35, 24, ["Kirmizi", "Krem"])
    n = 24
    for k in range(n):
        a, b = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
        R = ATLI + 0.25
        q = [(R * math.cos(t), y, R * math.sin(t)) for t, y in ((a, 4.52), (b, 4.52), (b, 4.0), ((a + b) / 2, 3.8), (a, 4.0))]
        q2 = [(x * 0.985, y, z * 0.985) for x, y, z in q]
        p.solid(q + q2, [(0, 1, 2, 3, 4), (9, 8, 7, 6, 5)] + [(i, 5 + i, 5 + (i + 1) % 5, (i + 1) % 5) for i in range(5)], "Altin" if k % 2 else "Turkuaz")
    bulbs(p, [((ATLI + 0.32) * math.cos(2 * math.pi * k / 24), 4.42, (ATLI + 0.32) * math.sin(2 * math.pi * k / 24)) for k in range(24)], 0.09)
    p.cyl((0, 4.0, 0), ATLI * 0.99, 0.05, "Krem", seg=36)
    p.cyl((0, 6.5, 0), 0.4, 0.3, "Altin", seg=12)
    p.ball((0, 6.98, 0), 0.24, "Altin", sub=2)
    return {"govde": (p, O)}


def at():
    """Atlıkarınca atı: sırtı y=1.05'te, sivri bükülü direğiyle; +Z'ye koşar. Örtüsü "duvar"."""
    p = Part()
    W = "Beyaz"
    body = [((0, 0.86, -0.62), 0.1, 0.12), ((0, 0.9, -0.52), 0.19, 0.22), ((0, 0.88, -0.3), 0.21, 0.24), ((0, 0.84, 0.0), 0.19, 0.21), ((0, 0.87, 0.3), 0.2, 0.24), ((0, 0.95, 0.47), 0.15, 0.2)]
    loft(p, [oval(c, a, b) for c, a, b in body], W)
    neck = [((0, 0.98, 0.36), 0.14, 0.24, -0.5), ((0, 1.18, 0.55), 0.11, 0.17, -0.85), ((0, 1.38, 0.66), 0.085, 0.13, -1.0), ((0, 1.5, 0.72), 0.075, 0.1, -0.9)]
    loft(p, [oval((c[0], c[1], c[2]), a, b, rot=r) for c, a, b, r in neck], W)
    head = [((0, 1.55, 0.64), 0.07, 0.09, 0.3), ((0, 1.52, 0.78), 0.085, 0.11, 0.35), ((0, 1.42, 0.95), 0.062, 0.075, 0.45), ((0, 1.34, 1.07), 0.05, 0.055, 0.5)]
    loft(p, [oval(c, a, b, rot=r) for c, a, b, r in head], W)
    for s in (-1, 1):
        p.solid([(s * 0.05, 1.6, 0.66), (s * 0.02, 1.6, 0.7), (s * 0.07, 1.61, 0.73), (s * 0.055, 1.76, 0.68)], [(0, 1, 2), (0, 3, 1), (1, 3, 2), (2, 3, 0)], W)
        p.ball((s * 0.075, 1.53, 0.8), 0.018, "Koyu")
        # bacaklar: ön ikisi toplu, arkadakiler geride
        for (a, b, c, d) in (((s * 0.12, 0.76, 0.36), (s * 0.13, 0.5, 0.62 if s > 0 else 0.5), (s * 0.13, 0.28, 0.42 if s > 0 else 0.36), 0.0),
                             ((s * 0.12, 0.78, -0.48), (s * 0.13, 0.5, -0.56 if s > 0 else -0.7), (s * 0.13, 0.24, -0.82 if s > 0 else -0.95), 0.0)):
            B.beam(p, a, b, 0.115, W)
            B.beam(p, b, c, 0.075, W)
            p.ball(c, 0.055, "Koyu")
    mane = [(0.0, 1.66, 0.62), (0, 1.5, 0.52), (0, 1.32, 0.42), (0, 1.14, 0.3)]
    for a, b in zip(mane, mane[1:]):
        B.beam(p, a, b, 0.1, "Altin")
    for a, b, t in (((0, 0.98, -0.6), (0, 0.9, -0.82), 0.11), ((0, 0.9, -0.82), (0, 0.6, -0.9), 0.09), ((0, 0.6, -0.9), (0, 0.42, -0.84), 0.05)):
        B.beam(p, a, b, t, "Altin")
    # örtü ve eyer
    loft(p, [oval((0, 0.855, -0.28), 0.222, 0.255), oval((0, 0.845, 0.16), 0.212, 0.245)], "WALL")
    p.box((0, 1.1, -0.06), (0.26, 0.06, 0.36), "Kirmizi")
    p.box((0, 1.17, -0.24), (0.24, 0.14, 0.05), "Kirmizi", rx=-0.3)
    loft(p, [oval((0, 0.9, 0.36), 0.205, 0.245), oval((0, 0.915, 0.4), 0.195, 0.235)], "Altin")
    B.beam(p, (0, 1.48, 0.95), (0, 1.2, 0.3), 0.022, "Kirmizi")
    p.cyl((0, 0.0, 0.18), 0.028, 4.1, "Altin", seg=8)
    return {"govde": (p, O)}


def gise():
    """Ödül gişesi: 4,4 x 3 m, +Z'ye bakar; raflarında ödüller."""
    p = Part()
    p.block(-2.2, 0, -1.5, 2.2, 0.15, 1.5, "Tas")
    p.block(-2.2, 0.15, -1.5, 2.2, 3.0, -1.38, "Turkuaz")
    for s in (-1, 1):
        p.block(s * 2.14 - 0.06, 0.15, -1.5, s * 2.14 + 0.06, 3.0, 1.2, "Turkuaz")
        p.cyl((s * 2.12, 0.15, 1.3), 0.1, 2.9, "Altin", seg=8)
    p.block(-2.2, 0.15, 0.8, 2.2, 1.05, 1.2, "Kirmizi")
    for k in range(9):
        p.block(-2.16 + k * 0.48, 0.2, 1.19, -1.92 + k * 0.48, 1.03, 1.22, "Krem")
    p.block(-2.3, 1.05, 0.7, 2.3, 1.13, 1.38, "Ahsap")
    for y in (1.2, 1.95):
        p.block(-2.1, y, -1.4, 2.1, y + 0.05, -0.95, "Ahsap")
        for k in range(5):
            teddy(p, (-1.65 + k * 0.82, y + 0.05, -1.18), 0.52, ("Tuy", "Pembe", "Eflatun", "Beyaz", "Turkuaz")[(k + (2 if y > 1.5 else 0)) % 5])
    n = 10
    for k in range(n):
        xa, xb = -2.6 + 5.2 * k / n, -2.6 + 5.2 * (k + 1) / n
        for (za, ya), (zb, yb) in (((2.0, 2.85), (0.0, 3.8)), ((0.0, 3.8), (-1.9, 3.0))):
            q = [(xa, ya, za), (xb, ya, za), (xb, yb, zb), (xa, yb, zb)]
            p.solid(q + [(x, y - 0.07, z) for x, y, z in q], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "Kirmizi" if k % 2 else "Krem")
    scallop(p, -2.6, 2.6, 2.88, 2.02, 10, 0.36, ["Krem", "Kirmizi"])
    p.block(-1.9, 3.2, 1.55, 1.9, 4.1, 1.72, "Lacivert")
    p.block(-2.0, 3.14, 1.5, 2.0, 3.22, 1.78, "Altin")
    p.block(-2.0, 4.08, 1.5, 2.0, 4.16, 1.78, "Altin")
    bulbs(p, [(-1.8 + k * 0.45, 4.24, 1.64) for k in range(9)], 0.07)
    p.block(-1.0, 2.9, 0.2, 1.0, 2.95, 0.4, "LIGHT")
    return {"govde": (p, O)}


def pamuk():
    """Pamuk şeker arabası."""
    p = Part()
    p.block(-0.9, 0.55, -0.45, 0.9, 1.15, 0.45, "Pembe")
    p.block(-0.95, 1.15, -0.5, 0.95, 1.2, 0.5, "Beyaz")
    for s in (-1, 1):
        n = 12
        for k in range(n):
            a, b = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
            B.beam(p, (-0.45 + 0.42 * math.cos(a), 0.45 + 0.42 * math.sin(a), s * 0.52), (-0.45 + 0.42 * math.cos(b), 0.45 + 0.42 * math.sin(b), s * 0.52), 0.05, "Altin")
            if k % 2 == 0:
                B.beam(p, (-0.45, 0.45, s * 0.52), (-0.45 + 0.42 * math.cos(a), 0.45 + 0.42 * math.sin(a), s * 0.52), 0.03, "Altin")
        p.block(0.7, 0, s * 0.4 - 0.03, 0.76, 0.6, s * 0.4 + 0.03, "Metal")
        for z in (-0.44, 0.44):
            p.cyl((s * 0.88, 1.2, z), 0.025, 1.15, "Beyaz", seg=6)
    p.cyl((0.35, 1.2, 0), 0.34, 0.16, "MetalAcik", seg=16, r2=0.4, cap="Pembe")
    for x, z, c in ((-0.6, 0.3, "Pembe"), (-0.3, 0.3, "Beyaz"), (-0.6, -0.1, "Eflatun"), (-0.25, -0.15, "Pembe")):
        p.cyl((x, 1.2, z), 0.012, 0.3, "Ahsap", seg=5)
        p.ball((x, 1.62, z), 0.15, c, sub=2)
        p.ball((x + 0.06, 1.72, z + 0.02), 0.1, c, sub=1)
    ring = ["Pembe", "Beyaz"]
    n = 8
    for k in range(n):
        xa, xb = -1.15 + 2.3 * k / n, -1.15 + 2.3 * (k + 1) / n
        for s in (-1, 1):
            q = [(xa, 2.25, s * 0.72), (xb, 2.25, s * 0.72), (xb, 2.7, 0), (xa, 2.7, 0)]
            p.solid(q + [(x, y - 0.05, z) for x, y, z in q], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], ring[k % 2])
    scallop(p, -1.15, 1.15, 2.27, 0.73, 8, 0.24, ["Beyaz", "Pembe"], t=0.03)
    scallop(p, -1.15, 1.15, 2.27, -0.73, 8, 0.24, ["Beyaz", "Pembe"], t=0.03)
    return {"govde": (p, O)}


def balon():
    """Uçan balon: kökü ipin ucunda (elde), rengi "duvar"."""
    p = Part()
    p.cyl((0, 0, 0), 0.006, 1.15, "Beyaz", seg=4)
    rs = [(1.15, 0.02), (1.2, 0.1), (1.3, 0.18), (1.44, 0.225), (1.58, 0.215), (1.69, 0.15), (1.75, 0.05)]
    n = 14
    loft(p, [[(r * math.cos(2 * math.pi * k / n), y, r * math.sin(2 * math.pi * k / n)) for k in range(n)] for y, r in rs], "WALL")
    p.cyl((0, 1.1, 0), 0.03, 0.06, "WALL", seg=6, r2=0.01)
    return {"govde": (p, O)}


def lamba():
    """Üç küreli park lambası, 4 m."""
    p = Part()
    p.cyl((0, 0, 0), 0.22, 0.35, "Lacivert", seg=10, r2=0.14)
    p.cyl((0, 0.35, 0), 0.06, 3.3, "Lacivert", seg=8)
    p.ball((0, 3.95, 0), 0.22, "LIGHT", sub=2)
    for s in (-1, 1):
        B.beam(p, (0, 3.2, 0), (s * 0.55, 3.35, 0), 0.05, "Altin")
        p.ball((s * 0.55, 3.55, 0), 0.18, "LIGHT", sub=2)
    return {"govde": (p, O)}


def bank():
    p = Part()
    for s in (-1, 1):
        p.block(s * 0.7 - 0.04, 0, -0.22, s * 0.7 + 0.04, 0.44, 0.22, "Lacivert")
        p.box((s * 0.7, 0.68, -0.25), (0.08, 0.5, 0.06), "Lacivert", rx=-0.15)
    for k in range(4):
        p.block(-0.9, 0.44, -0.22 + k * 0.115, 0.9, 0.48, -0.13 + k * 0.115, "Kirmizi" if k % 2 else "Krem")
    for k in range(3):
        p.box((0, 0.6 + k * 0.13, -0.24 - k * 0.02), (1.8, 0.1, 0.03), "Kirmizi" if k % 2 else "Krem", rx=-0.15)
    return {"govde": (p, O)}


MODELS = {"kapi": kapi, "vagon": vagon, "vagon_on": lambda: vagon(True), "istasyon": istasyon, "carpisan": carpisan, "pist": pist, "poligon": poligon,
          "ordek": ordek, "yildiz": yildiz, "hedef": hedef, "panda": panda, "tufek": tufek, "kule": kule, "halka": halka, "atli_taban": atli_taban,
          "atli_doner": atli_doner, "at": at, "gise": gise, "pamuk": pamuk, "ayi": ayi, "balon": balon, "lamba": lamba, "bank": bank}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in MODELS.items():
        if B.ONLY and name not in B.ONLY:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        mats = B.make_materials()
        for part_name, (part, origin) in fn().items():
            part.to_object(part_name, mats).location = B.g(*origin)
        bpy.context.view_layer.update()
        B.export(os.path.join(OUT, name + ".glb"))
        tris = sum(len(q.vertices) - 2 for o in bpy.context.scene.objects if o.type == "MESH" for q in o.data.polygons)
        print("LUNAPARK_OK", name, tris, "ucgen")
        if B.PREVIEW:
            os.makedirs(B.PREVIEW, exist_ok=True)
            B.preview(os.path.join(B.PREVIEW, name))


main()
