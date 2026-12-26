# Asfalt Kaçağı: Halı Saha'nın modelleri (saha çizgileri ve reklam panoları, kale, soyunma odası, tribün,
# projektör direği, kupa, top).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/halisaha.py -- [--onizleme KLASOR] [--sadece kale,top]
# Çıktı: assets/models/halisaha/<ad>.glb. Yardımcılar ve palet binalar.py'dendir.
# Biçim: kök zemindedir; "isik" parlar, "duvar" malzemesini oyun boyar. Ölçüler scripts/football_site.gd ile AYNI
# olmalı: saha 40x24 (x boyunca), kale 4,4x2,1; kalenin ağzı +Z'ye bakar.

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import binalar as B  # noqa: E402

OUT = os.path.join(B.ROOT, "assets", "models", "halisaha")
Part = B.Part
O = (0, 0, 0)
HL, HW = 20.0, 12.0
CX, CZ = 22.5, 13.5      # kafesin yarı eni ve boyu
GW, GH, GD = 2.2, 2.1, 1.3
LINE = "BacaBeyaz"


def arc(p, cx, cz, r, a0, a1, n, w=0.1):
    for k in range(n):
        a, b = a0 + (a1 - a0) * k / n, a0 + (a1 - a0) * (k + 1) / n
        q = []
        for t, rr in ((a, r - w / 2), (b, r - w / 2), (b, r + w / 2), (a, r + w / 2)):
            q.append((cx + rr * math.cos(t), 0.03, cz + rr * math.sin(t)))
        p.solid(q, [(3, 2, 1, 0)], LINE)


def saha():
    """Çizgiler, reklam panolu etek ve kafesin direkleri. Ön yüz (-Z) ortasında 2,6 m kapı boşluğu."""
    p = Part()

    def line(x0, z0, x1, z1):
        p.block(x0 - 0.05, 0.015, z0 - 0.05, x1 + 0.05, 0.03, z1 + 0.05, LINE)
    line(-HL, -HW, HL, -HW)
    line(-HL, HW, HL, HW)
    line(0, -HW, 0, HW)
    for s in (-1, 1):
        line(s * HL, -HW, s * HL, HW)
        arc(p, s * HL, 0, 6.0, math.pi / 2 if s > 0 else -math.pi / 2, math.pi * 1.5 if s > 0 else math.pi / 2, 24)
        p.cyl((s * (HL - 6.0), 0.012, 0), 0.13, 0.018, LINE, seg=12)
        for t in (-1, 1):
            arc(p, s * HL, t * HW, 0.7, *{(1, 1): (math.pi, math.pi * 1.5), (1, -1): (math.pi / 2, math.pi), (-1, 1): (-math.pi / 2, 0), (-1, -1): (0, math.pi / 2)}[(s, t)], 5)
    arc(p, 0, 0, 3.0, 0, 2 * math.pi, 40)
    p.cyl((0, 0.012, 0), 0.13, 0.018, LINE, seg=12)
    # reklam panoları: kafesin eteği (0,9 m)
    ad = ["TabelaMavi", "TabelaKirmizi", "TabelaYesil", "Sari", "Mor", "Turuncu", "BoruMavi"]

    def boards(x0, z0, x1, z1, n, k0):
        for k in range(n):
            a, b = k / n, (k + 1) / n
            xa, za, xb, zb = x0 + (x1 - x0) * a, z0 + (z1 - z0) * a, x0 + (x1 - x0) * b, z0 + (z1 - z0) * b
            e = 0.05
            p.block(min(xa, xb) - (e if xa == xb else -0.03), 0.06, min(za, zb) - (e if za == zb else -0.03),
                    max(xa, xb) + (e if xa == xb else -0.03), 0.9, max(za, zb) + (e if za == zb else -0.03), ad[(k + k0) % 7])
        ex, ez = (0.09, 0) if x0 == x1 else (0, 0.09)
        p.block(min(x0, x1) - ex, 0.0, min(z0, z1) - ez, max(x0, x1) + ex, 0.08, max(z0, z1) + ez, "Koyu")
        p.block(min(x0, x1) - ex * 0.8, 0.9, min(z0, z1) - ez * 0.8, max(x0, x1) + ex * 0.8, 0.95, max(z0, z1) + ez * 0.8, "MetalAcik")
    boards(-CX, CZ, CX, CZ, 9, 0)
    boards(-CX, -CZ, -1.3, -CZ, 4, 3)
    boards(1.3, -CZ, CX, -CZ, 4, 0)
    boards(-CX, -CZ, -CX, CZ, 5, 2)
    boards(CX, -CZ, CX, CZ, 5, 4)
    posts = []
    for k in range(11):
        x = -CX + 2 * CX * k / 10
        posts += [(x, CZ), (x if abs(x) > 1 else 1.3, -CZ)]
    posts.append((-1.3, -CZ))
    for k in range(1, 6):
        z = -CZ + 2 * CZ * k / 6
        posts += [(-CX, z), (CX, z)]
    for x, z in posts:
        p.cyl((x, 0, z), 0.055, 5.6, "PanjurYesil", seg=8)
    for y in (3.0, 5.55):
        for t in (-1, 1):
            p.block(-CX, y - 0.03, t * CZ - 0.03, CX, y + 0.03, t * CZ + 0.03, "PanjurYesil")
            p.block(t * CX - 0.03, y - 0.03, -CZ, t * CX + 0.03, y + 0.03, CZ, "PanjurYesil")
    for k in range(1, 5):  # üst ağın halatları
        x = -CX + 2 * CX * k / 5
        p.block(x - 0.015, 5.5, -CZ, x + 0.015, 5.53, CZ, "Koyu")
    return {"govde": (p, O)}


def kale():
    """Kale: yuvarlak direkler, arkada eğik çerçeve. Ağı oyun çizer (yarı saydam)."""
    p = Part()
    r = 0.06
    for s in (-1, 1):
        p.cyl((s * GW, 0, 0), r, GH + r, LINE, seg=12)
        B.beam(p, (s * GW, GH, 0), (s * GW, GH, -0.7), 0.05, "MetalAcik")
        B.beam(p, (s * GW, GH, -0.7), (s * GW, 0.03, -GD), 0.05, "MetalAcik")
        B.beam(p, (s * GW, 0.03, 0), (s * GW, 0.03, -GD), 0.05, "MetalAcik")
    p.cyl((-GW, GH, 0), r, 2 * GW, LINE, seg=12, axis="x")
    B.beam(p, (-GW, 0.03, -GD), (GW, 0.03, -GD), 0.05, "MetalAcik")
    B.beam(p, (-GW, GH, -0.7), (GW, GH, -0.7), 0.04, "MetalAcik")
    return {"govde": (p, O)}


def oda():
    """Soyunma odası ve çay ocağı: 11x4 m, cephesi -Z'ye (yola) bakar."""
    p, c = Part(), Part()
    w, d, h = 5.5, 2.0, 2.9
    p.block(-w, 0, -d, w, 0.35, d, "TasKoyu")
    p.block(-w + 0.05, 0.35, -d + 0.05, w - 0.05, h, d - 0.05, "WALL")
    p.block(-w + 0.03, 0.95, -d + 0.03, w - 0.03, 1.12, d - 0.03, "PanjurYesil")
    c.block(-w - 0.25, h, -d - 0.9, w + 0.25, h + 0.16, d + 0.25, "Metal")
    c.block(-w - 0.28, h + 0.02, -d - 0.94, w + 0.28, h + 0.3, -d - 0.86, "PanjurYesil")
    for x in (-w, -1.6, 1.6, w):
        c.cyl((x * 0.97, 0, -d - 0.8), 0.05, h, "PanjurYesil", seg=8)
    for x, col in ((-4.2, "TabelaMavi"), (-2.4, "TabelaKirmizi")):   # iki soyunma odası kapısı
        p.block(x - 0.55, 0.05, -d - 0.02, x + 0.55, 2.25, -d + 0.08, "Cerceve")
        p.block(x - 0.45, 0.1, -d - 0.05, x + 0.45, 2.15, -d + 0.05, col)
        p.block(x + 0.28, 1.05, -d - 0.1, x + 0.36, 1.2, -d - 0.04, "MetalAcik")
    # çay ocağının tezgâhı ve penceresi
    p.block(1.0, 1.15, -d - 0.02, 4.6, 2.35, -d + 0.08, "Koyu")
    p.block(1.1, 1.25, -d + 0.02, 4.5, 2.25, -d + 0.1, "LIGHT")
    p.block(0.85, 1.05, -d - 0.45, 4.75, 1.15, -d + 0.1, "Ahsap")
    p.block(0.95, 0.35, -d - 0.12, 4.65, 1.05, -d + 0.05, "AhsapKoyu")
    p.cyl((1.7, 1.15, -d - 0.2), 0.13, 0.3, "MetalAcik", seg=12, r2=0.15)   # semaver
    p.cyl((1.7, 1.45, -d - 0.2), 0.09, 0.14, "Cerceve", seg=12, r2=0.06)
    p.ball((1.7, 1.62, -d - 0.2), 0.03, "Altin")
    for k in range(5):
        p.cyl((2.3 + k * 0.16, 1.15, -d - 0.24), 0.03, 0.09, "TabelaKirmizi" if k % 2 else "Altin", seg=8, r2=0.04)
    for k in range(3):  # kasalar
        p.block(3.5 + 0.02 * k, 1.15 + 0.16 * k, -d - 0.35, 4.2 + 0.02 * k, 1.29 + 0.16 * k, -d - 0.05, ("Sari", "TabelaKirmizi", "TabelaYesil")[k])
    # bank, dolap, asılı formalar
    p.block(-1.3, 0.42, -d - 0.45, 0.4, 0.48, -d - 0.08, "Ahsap")
    for x in (-1.15, 0.25):
        p.block(x - 0.04, 0, -d - 0.4, x + 0.04, 0.42, -d - 0.12, "Metal")
    p.block(-1.3, 1.75, -d - 0.02, 0.4, 1.8, -d + 0.05, "Ahsap")
    for k, col in enumerate(("TabelaKirmizi", "Sari", "TabelaMavi", "BacaBeyaz")):
        x = -1.08 + k * 0.42
        p.block(x - 0.15, 1.25, -d - 0.07, x + 0.15, 1.73, -d - 0.03, col)
        p.block(x - 0.23, 1.55, -d - 0.07, x + 0.23, 1.72, -d - 0.03, col)
    for x in (-3.3, 0.0, 3.2):
        c.block(x - 0.3, h - 0.06, -d - 0.5, x + 0.3, h, -d - 0.35, "LIGHT")
    # çatıda su deposu
    c.cyl((3.6, h + 0.55, 0.4), 0.55, 1.1, "BoruMavi", seg=14)
    for x in (3.2, 4.0):
        c.block(x - 0.05, h, 0.0, x + 0.05, h + 0.6, 0.8, "Metal")
    return {"govde": (p, O), "ust": (c, O)}


def tribun():
    """Dört basamaklı küçük tribün, 28 m; sahaya (-Z) bakar."""
    p = Part()
    for r in range(4):
        z = r * 0.85
        p.block(-14, 0, z, 14, 0.4 + r * 0.42, z + 0.86, "Beton" if r % 2 else "Tas")
        for k in range(4):
            x0 = -13.8 + k * 6.95
            p.block(x0, 0.4 + r * 0.42, z + 0.3, x0 + 6.7, 0.46 + r * 0.42, z + 0.74, ("TabelaKirmizi", "BacaBeyaz")[(k + r) % 2])
    z = 3.4
    p.block(-14, 1.66, z, 14, 1.7, z + 0.06, "Metal")
    for k in range(9):
        x = -14 + 3.5 * k
        p.block(x - 0.04, 0, z, x + 0.04, 2.7, z + 0.08, "Metal")
    for y in (2.15, 2.65):
        p.block(-14, y, z + 0.01, 14, y + 0.05, z + 0.06, "MetalAcik")
    for s in (-1, 1):
        B.beam(p, (s * 14, 0.9, 0.1), (s * 14, 2.65, z), 0.06, "MetalAcik")
    return {"govde": (p, O)}


def direk():
    """Projektör direği, 10 m: altı lambalı tabla -Z'ye ve aşağı bakar."""
    p = Part()
    p.block(-0.4, 0, -0.4, 0.4, 0.5, 0.4, "Beton")
    p.cyl((0, 0.5, 0), 0.14, 9.3, "MetalAcik", seg=10, r2=0.08)
    for k in range(9):
        p.block(-0.2, 1.6 + k * 0.85, 0.1, 0.2, 1.64 + k * 0.85, 0.16, "Metal")
    p.block(-1.3, 9.0, -0.12, 1.3, 9.1, 0.02, "Metal")
    p.block(-1.3, 9.7, -0.12, 1.3, 9.8, 0.02, "Metal")
    for y in (9.05, 9.75):
        for x in (-0.95, 0.0, 0.95):
            p.box((x, y, -0.25), (0.62, 0.42, 0.24), "Koyu", rx=-0.5)
            p.box((x, y - 0.065, -0.365), (0.54, 0.34, 0.03), "LIGHT", rx=-0.5)
    return {"govde": (p, O)}


def kupa():
    """Mahalle Kupası, 55 cm."""
    p = Part()
    p.block(-0.13, 0, -0.13, 0.13, 0.05, 0.13, "Koyu")
    p.block(-0.1, 0.05, -0.1, 0.1, 0.13, 0.1, "AhsapKoyu")
    p.block(-0.06, 0.07, -0.105, 0.06, 0.11, -0.1, "Altin")
    p.cyl((0, 0.13, 0), 0.075, 0.03, "Altin", seg=16, r2=0.03)
    p.cyl((0, 0.16, 0), 0.022, 0.07, "Altin", seg=12)
    p.ball((0, 0.215, 0), 0.035, "Altin", sub=2)
    prof = ((0.24, 0.03), (0.28, 0.085), (0.35, 0.125), (0.44, 0.14), (0.5, 0.15), (0.52, 0.16))
    for (y0, r0), (y1, r1) in zip(prof, prof[1:]):
        p.cyl((0, y0, 0), r0, y1 - y0, "Altin", seg=18, r2=r1, cap="Sari")
    for s in (-1, 1):
        q = [(0.125, 0.46), (0.2, 0.47), (0.23, 0.41), (0.2, 0.34), (0.1, 0.3)]
        for a, b in zip(q, q[1:]):
            B.beam(p, (s * a[0], a[1], 0), (s * b[0], b[1], 0), 0.022, "Altin")
    return {"govde": (p, O)}


def top():
    """Yarıçapı 1 olan futbol topu: kesik yirmiyüzlü (12 siyah beşgen, 20 beyaz altıgen), dikişleri koyu."""
    p = Part()
    f = (1 + 5 ** 0.5) / 2
    ico = []
    for a in (-1, 1):
        for b in (-f, f):
            ico += [(0, a, b), (a, b, 0), (b, 0, a)]

    def nrm(v, r=1.0):
        n = math.sqrt(sum(c * c for c in v))
        return tuple(c * r / n for c in v)

    def mix(a, b, t):
        return tuple(x + (y - x) * t for x, y in zip(a, b))
    near = {i: [j for j in range(12) if j != i and sum((x - y) ** 2 for x, y in zip(ico[i], ico[j])) < 4.1] for i in range(12)}
    polys = []
    for i in range(12):
        polys.append((ico[i], [mix(ico[i], ico[j], 1 / 3) for j in near[i]], "Koyu"))
    for i in range(12):
        for j in near[i]:
            for k in near[i]:
                if i < j < k and k in near[j]:
                    c = tuple(sum(q) / 3 for q in zip(ico[i], ico[j], ico[k]))
                    polys.append((c, [mix(ico[a], ico[b], 1 / 3) for a in (i, j, k) for b in (i, j, k) if a != b], "BacaBeyaz"))
    for c, pts, col in polys:
        cn = nrm(c)
        u = nrm(tuple(a - b * sum(x * y for x, y in zip(pts[0], cn)) for a, b in zip(pts[0], cn)))
        v = (cn[1] * u[2] - cn[2] * u[1], cn[2] * u[0] - cn[0] * u[2], cn[0] * u[1] - cn[1] * u[0])
        pts = sorted(pts, key=lambda q: math.atan2(sum(a * b for a, b in zip(q, v)), sum(a * b for a, b in zip(q, u))))
        n = len(pts)
        rim = []
        for k in range(n):
            for t in (0, 0.5):
                rim.append(mix(pts[k], pts[(k + 1) % n], t))
        m = len(rim)
        ctr = tuple(sum(q) / n for q in zip(*pts))
        rings = [[nrm(mix(q, ctr, t), rr) for q in rim] for t, rr in ((0.0, 0.985), (0.07, 1.0), (0.5, 1.0))]
        vs = [q for ring in rings for q in ring] + [nrm(ctr)]
        fs, cols = [], []
        for r in range(2):
            for k in range(m):
                fs.append((r * m + k, r * m + (k + 1) % m, (r + 1) * m + (k + 1) % m, (r + 1) * m + k))
                cols.append("Metal" if r == 0 else col)
        for k in range(m):
            fs.append((2 * m + k, 2 * m + (k + 1) % m, 3 * m))
            cols.append(col)
        p.solid(vs, fs, lambda i, cols=cols: cols[i])
    # açık yüzeylerde yön hesabı güvenilmez: her yüz dışarı baksın
    p.bm.normal_update()
    for fc in p.bm.faces:
        if fc.normal.dot(fc.calc_center_median()) < 0:
            fc.normal_flip()
    return {"govde": (p, O)}


MODELS = {"saha": saha, "kale": kale, "oda": oda, "tribun": tribun, "direk": direk, "kupa": kupa, "top": top}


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
        print("HALISAHA_OK", name, tris, "ucgen")
        if B.PREVIEW:
            os.makedirs(B.PREVIEW, exist_ok=True)
            B.preview(os.path.join(B.PREVIEW, name))


main()
