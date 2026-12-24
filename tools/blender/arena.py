# Asfalt Kaçağı: Hurda Arenası'nın modelleri (tribünlü arena, açılır kapısı, araçların önüne takılan koçbaşı,
# tamir ve nitro kutuları).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/arena.py -- [--onizleme KLASOR] [--sadece arena,koc]
# Çıktı: assets/models/arena/<ad>.glb. Yardımcılar ve palet binalar.py'dendir.
# Biçim: arenanın kökü sahanın ortasında, zemindedir; kapı -Z'dedir (şehir tarafı). Sahanın duvarı köşeleri
# yuvarlak bir dikdörtgendir: ölçüler scripts/arena_site.gd ile AYNI olmalı (çarpışma ve seyirciler orada kurulur).

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import binalar as B  # noqa: E402

OUT = os.path.join(B.ROOT, "assets", "models", "arena")
Part, g = B.Part, B.g
O = (0, 0, 0)

HX, HZ, R = 34.0, 24.0, 13.0     # sahanın yarı ölçüleri ve köşe yarıçapı
GATE = 5.0                       # kapı boşluğunun yarı eni
ROWS, ROW_D, ROW_H = 6, 0.95, 0.45
ROW0, BASE = 1.8, 1.3            # ilk sıranın duvara uzaklığı ve yüksekliği
BACK = ROW0 + ROWS * ROW_D       # tribünün arkası
TOP = 5.3


def path():
    """Duvar çizgisi: (x, z, dışarı x, dışarı z), kapının doğusundan başlayıp saat yönünde batısına."""
    pts = []

    def line(x0, z0, x1, z1, n, ox, oz):
        for k in range(n):
            t = k / n
            pts.append((x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, ox, oz))

    def arc(cx, cz, a0, n=6):
        for k in range(n):
            a = a0 + math.pi / 2 * k / n
            pts.append((cx + R * math.cos(a), cz + R * math.sin(a), math.cos(a), math.sin(a)))

    lx, lz = HX - R, HZ - R
    line(GATE, -HZ, lx, -HZ, 4, 0, -1)
    arc(lx, -lz, -math.pi / 2)
    line(HX, -lz, HX, lz, 5, 1, 0)
    arc(lx, lz, 0.0)
    line(lx, HZ, -lx, HZ, 10, 0, 1)
    arc(-lx, lz, math.pi / 2)
    line(-HX, lz, -HX, -lz, 5, -1, 0)
    arc(-lx, -lz, math.pi)
    line(-lx, -HZ, -GATE, -HZ, 4, 0, -1)
    pts.append((-GATE, -HZ, 0, -1))
    return pts


def sweep(p, prof, colors):
    """Kesiti (duvardan uzaklık, yükseklik) çizgi boyunca sürükler; colors: kenar başına renk ya da f(kenar, dilim)."""
    pts = path()
    vs = [[p.bm.verts.new(g(x + ox * d, y, z + oz * d)) for d, y in prof] for x, z, ox, oz in pts]
    for i in range(len(pts) - 1):
        for k in range(len(prof) - 1):
            f = p.bm.faces.new((vs[i][k], vs[i + 1][k], vs[i + 1][k + 1], vs[i][k + 1]))
            c = colors[k] if not callable(colors) else colors(k, i)
            p.paint(f, c)
    for row in (vs[0], vs[-1][::-1]):  # kapı yanındaki kesitler
        p.paint(p.bm.faces.new(row), "Metal")


def fix_normals(p):
    import bmesh
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])


def arena():
    st = Part()
    prof = [(0.0, 0.0), (0.0, 1.15), (0.5, 1.15), (0.5, 0.55), (ROW0 - 0.3, 0.55), (ROW0 - 0.3, BASE)]
    kind = ["bariyer", "Beton", "Metal", "TasKoyu", "Metal"]
    for r in range(ROWS):
        d, y = ROW0 + r * ROW_D, BASE + r * ROW_H
        prof += [(d + 0.42, y), (d + 0.42, y + 0.36), (d + 0.86, y + 0.36), (d + 0.86, y + 0.02)]
        kind += ["TasKoyu", "oturak", "oturak", "Metal"]
        if r == ROWS - 1:
            prof.append((BACK, y))
            kind.append("TasKoyu")
        else:
            prof.append((d + ROW_D, y + 0.02))
            kind.append("TasKoyu")
            prof.append((d + ROW_D, y + ROW_H))
            kind.append("Metal")
    prof += [(BACK, TOP), (BACK + 0.35, TOP), (BACK + 0.35, 3.9), (BACK + 0.35, 1.0), (BACK + 0.35, 0.0), (0.0, 0.0)]
    kind += ["Metal", "Turuncu", "Turuncu", "cephe", "TasKoyu", "Koyu"]
    seats = ("BacaKirmizi", "Turuncu", "Sari", "BoruMavi")

    def col(k, i):
        c = kind[k]
        if c == "bariyer":
            return ("BacaKirmizi", "BacaBeyaz")[i % 2]
        if c == "oturak":
            return seats[(i // 4) % 4]
        if c == "cephe":
            return ("Koyu", "Metal", "TasKoyu")[i % 3]
        return c
    sweep(st, prof[:-1], col)
    fix_normals(st)

    d = Part()
    pts = path()
    # lastik duvarı: bariyerin içinde, üç renkte istifler
    acc = 0.0
    n = 0
    for i in range(len(pts) - 1):
        ax, az, aox, aoz = pts[i]
        bx, bz, box_, boz = pts[i + 1]
        ln = math.hypot(bx - ax, bz - az)
        s = acc
        while s < ln:
            t = s / ln
            x, z = ax + (bx - ax) * t, az + (bz - az) * t
            ox, oz = aox + (box_ - aox) * t, aoz + (boz - aoz) * t
            c = "Is" if n % 5 else ("BacaBeyaz" if n % 10 else "BacaKirmizi")
            cx, cz = x - ox * 0.42, z - oz * 0.42
            d.cyl((cx, 0.0, cz), 0.4, 0.3, c, seg=8, cap="Koyu")
            d.cyl((cx, 0.31, cz), 0.4, 0.3, "Is" if c != "Is" or n % 3 else "Koyu", seg=8, cap="Koyu")
            d.cyl((cx, 0.62, cz), 0.4, 0.28, c, seg=8, cap="Koyu")
            s += 0.86
            n += 1
        acc = s - ln
    # dış payandalar ve bayraklar
    for i, (x, z, ox, oz) in enumerate(pts[1:-1]):
        a = math.atan2(ox, oz)
        e = BACK + 0.5
        d.box((x + ox * e, TOP / 2, z + oz * e), (0.35, TOP, 0.35), "Metal", ry=a)
        if i % 2 == 0:
            c = ("BacaKirmizi", "Sari", "BoruMavi", "Turuncu")[(i // 2) % 4]
            px, pz = x + ox * (BACK + 0.2), z + oz * (BACK + 0.2)
            d.cyl((px, TOP, pz), 0.05, 3.2, "MetalAcik", seg=6)
            tx, tz = -oz, ox
            d.solid([(px, TOP + 3.1, pz), (px, TOP + 2.1, pz), (px + tx * 1.7, TOP + 2.55, pz + tz * 1.7),
                     (px + ox * 0.03, TOP + 3.1, pz + oz * 0.03), (px + ox * 0.03, TOP + 2.1, pz + oz * 0.03),
                     (px + tx * 1.7 + ox * 0.03, TOP + 2.65, pz + tz * 1.7 + oz * 0.03)],
                    [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], c)
    # güney tribününün çatısı
    zb = HZ + BACK
    for x in range(-18, 19, 9):
        d.box((x, 5.4, zb + 0.2), (0.4, 10.8, 0.4), "Metal")
        B.beam(d, (x, 10.6, zb + 0.2), (x, 9.6, HZ + 1.0), 0.3, "Metal")
        B.beam(d, (x, 7.6, zb + 0.2), (x, 9.9, HZ + 4.0), 0.2, "Metal")
    d.solid([(-21, 10.75, zb + 0.6), (21, 10.75, zb + 0.6), (21, 9.75, HZ + 0.6), (-21, 9.75, HZ + 0.6),
             (-21, 10.95, zb + 0.6), (21, 10.95, zb + 0.6), (21, 9.95, HZ + 0.6), (-21, 9.95, HZ + 0.6)],
            [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)],
            lambda f: "Turuncu" if f == 1 else ("Koyu" if f else "MetalAcik"))
    for x in range(-18, 19, 6):
        d.box((x, 9.74, HZ + 1.2), (2.4, 0.08, 0.3), "LIGHT")
    # skor tabelası (çatının önünde asılı; yazısını oyun koyar)
    d.box((0, 8.2, HZ + 0.7), (13.0, 2.7, 0.4), "Koyu")
    d.box((0, 9.62, HZ + 0.7), (13.4, 0.16, 0.55), "Turuncu")
    d.box((0, 6.78, HZ + 0.7), (13.4, 0.16, 0.55), "Turuncu")
    # projektör direkleri
    for sx in (-1, 1):
        for sz in (-1, 1):
            c = (HX - R + (R + BACK + 1.6) * 0.7071) * sx
            e = (HZ - R + (R + BACK + 1.6) * 0.7071) * sz
            for qx in (-0.6, 0.6):
                for qz in (-0.6, 0.6):
                    B.beam(d, (c + qx, 0.0, e + qz), (c + qx * 0.45, 17.0, e + qz * 0.45), 0.16, "MetalAcik")
            for k in range(7):
                y = 1.6 + k * 2.3
                f = 1.0 - 0.55 * y / 17.0
                for q in ((-1, -1, 1, -1), (1, -1, 1, 1), (1, 1, -1, 1), (-1, 1, -1, -1)):
                    B.beam(d, (c + q[0] * 0.6 * f, y, e + q[1] * 0.6 * f),
                           (c + q[2] * 0.6 * (f - 0.07), y + 2.1, e + q[3] * 0.6 * (f - 0.07)), 0.08, "MetalAcik")
            a = math.atan2(-c, -e)
            fx, fz = math.sin(a), math.cos(a)
            rx, rz = math.cos(a), -math.sin(a)
            for r in range(2):
                for q in range(4):
                    u = (q - 1.5) * 1.05
                    x, y, z = c + rx * u, 17.5 + r * 1.1, e + rz * u
                    d.box((x, y, z), (0.95, 0.95, 0.35), "Koyu", ry=a, rx=0.45)
                    d.box((x + fx * 0.2, y - 0.08, z + fz * 0.2), (0.78, 0.78, 0.06), "LIGHT", ry=a, rx=0.45)
            d.box((c, 17.2, e), (4.6, 0.2, 0.3), "Metal", ry=a)
    # kapı kuleleri ve tabela kirişi (dışarı -Z)
    z0, z1 = -HZ - BACK - 1.4, -HZ - BACK + 1.4
    for s in (-1, 1):
        d.block(min(s * GATE, s * (GATE + 2.6)), 0.0, z0, max(s * GATE, s * (GATE + 2.6)), 9.4, z1, "TasKoyu")
        for y in range(5):
            d.block(min(s * (GATE - 0.03), s * (GATE + 2.63)), 0.5 + y * 1.8, z0 - 0.04, max(s * (GATE - 0.03), s * (GATE + 2.63)),
                    1.3 + y * 1.8, z1 + 0.04, "Turuncu" if y % 2 else "Koyu")
        d.block(min(s * (GATE - 0.2), s * (GATE + 2.8)), 9.4, z0 - 0.2, max(s * (GATE - 0.2), s * (GATE + 2.8)), 9.75, z1 + 0.2, "Koyu")
        d.box((s * (GATE + 1.3), 8.6, z0 - 0.12), (1.6, 0.5, 0.12), "LIGHT")
        # kapıdan sahaya uzanan geçidin yan duvarları
        d.block(min(s * GATE, s * (GATE + 0.4)), 0.0, z1, max(s * GATE, s * (GATE + 0.4)), 4.6, -HZ, "Metal")
    d.block(-GATE - 0.6, 5.6, z0 - 0.25, GATE + 0.6, 9.0, z0 + 0.35, "Koyu")
    for y in (5.5, 9.0):
        d.block(-GATE - 0.8, y - 0.1, z0 - 0.4, GATE + 0.8, y + 0.12, z0 + 0.45, "Turuncu")
    d.block(-GATE, 5.2, z0 + 0.35, GATE, 5.6, z1, "Metal")
    for x in range(-4, 5, 2):  # tabelayı aydınlatan lambalar
        d.box((x, 5.36, z0 - 0.5), (0.9, 0.1, 0.25), "LIGHT")
    # hurda yığınları (kapının iki yanında, dışarıda)
    import random
    rnd = random.Random(7)
    for s in (-1, 1):
        for k in range(26):
            x = s * (GATE + 5.2 + rnd.uniform(-2.2, 2.2))
            h = rnd.uniform(0.0, 2.0) * (1.0 - abs(abs(x) - GATE - 5.2) / 3.2)
            z = z0 - 1.4 + rnd.uniform(-1.3, 0.8)
            d.box((x, 0.25 + h, z), (rnd.uniform(0.5, 1.7), rnd.uniform(0.15, 0.6), rnd.uniform(0.4, 1.2)),
                  rnd.choice(("Tugla", "Metal", "TasKoyu", "PanjurKahve", "BoruMavi", "BacaKirmizi", "MetalAcik")),
                  ry=rnd.uniform(0, 3), rx=rnd.uniform(-0.6, 0.6))
    # açılır kapı: kökü geçidin içinde zeminde; açılınca oyun yukarı kaldırır
    k = Part()
    k.block(-GATE + 0.05, 0.1, -0.12, GATE - 0.05, 5.0, 0.12, "Koyu")
    for i in range(12):
        x = -GATE + 0.45 + i * 0.83
        k.block(x - 0.12, 0.05, -0.2, x + 0.12, 5.05, 0.2, "MetalAcik")
    for y in (0.5, 2.5, 4.5):
        k.block(-GATE + 0.05, y - 0.2, -0.24, GATE - 0.05, y + 0.2, 0.24, "Sari" if y == 2.5 else "Metal")
    for i in range(6):
        k.box((-4.0 + i * 1.6, 2.5, -0.245), (0.5, 0.4, 0.02), "Koyu")
        k.box((-4.0 + i * 1.6, 2.5, 0.245), (0.5, 0.4, 0.02), "Koyu")
    return {"tribun": (st, O), "yapi": (d, O), "kapi": (k, (0, 0, -HZ - BACK))}


def koc():
    """Araçların burnuna kaynaklanan koçbaşı: 2 m en, kökü gövdenin ön yüzünde, -Z ileri."""
    p = Part()
    for y in (0.0, 0.34):
        p.cyl((-1.0, y, -0.22), 0.075, 2.0, "Metal", seg=8, axis="x")
    for x in (-0.95, -0.45, 0.45, 0.95):
        p.block(x - 0.045, -0.12, -0.3, x + 0.045, 0.46, -0.14, "Koyu")
        p.block(x - 0.05, 0.08, -0.16, x + 0.05, 0.2, 0.25, "Metal")
    p.box((0, 0.17, -0.3), (0.86, 0.3, 0.05), "Sari")
    for i in range(3):
        p.box((-0.27 + i * 0.27, 0.17, -0.33), (0.1, 0.3, 0.015), "Koyu")
    return {"govde": (p, O)}


def tamir():
    p = Part()
    p.block(-0.55, 0.0, -0.4, 0.55, 0.7, 0.4, "Cim")
    p.block(-0.58, 0.62, -0.43, 0.58, 0.74, 0.43, "BacaBeyaz")
    p.block(-0.2, 0.74, -0.05, 0.2, 0.9, 0.05, "Metal")
    for z in (-0.41, 0.41):  # artı işareti
        p.box((0, 0.33, z), (0.4, 0.13, 0.03), "BacaBeyaz")
        p.box((0, 0.33, z), (0.13, 0.4, 0.03), "BacaBeyaz")
    return {"govde": (p, O)}


def nitro():
    p = Part()
    for x in (-0.27, 0.27):
        p.cyl((x, 0.05, 0), 0.23, 0.85, "BoruMavi", seg=12)
        p.cyl((x, 0.9, 0), 0.23, 0.14, "BoruMavi", seg=12, r2=0.09)
        p.cyl((x, 1.04, 0), 0.07, 0.12, "Altin", seg=8)
        p.cyl((x, 0.38, 0), 0.24, 0.22, "BacaBeyaz", seg=12)
    p.block(-0.55, 0.0, -0.28, 0.55, 0.08, 0.28, "Koyu")
    p.block(-0.52, 0.66, -0.26, 0.52, 0.72, 0.26, "Metal")
    return {"govde": (p, O)}


MODELS = {"arena": arena, "koc": koc, "tamir": tamir, "nitro": nitro}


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
        print("ARENA_OK", name, tris, "ucgen")
        if B.PREVIEW:
            os.makedirs(B.PREVIEW, exist_ok=True)
            B.preview(os.path.join(B.PREVIEW, name))


main()
