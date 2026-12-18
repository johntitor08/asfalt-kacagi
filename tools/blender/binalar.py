# Asfalt Kaçağı: bina modelleri (Yeşiltepe evleri, Eski Çarşı bitişik binaları, ofis girişi ve çatı
# eşyaları, depo kepengi, Sanayi fabrikaları, Liman ambarı, konteyner, vinç, deniz feneri ve yük gemisi,
# Merkez ofislerinin kat parçaları, kule tepesi ve meydan havuzu, çarşı tezgâhı ve saat kulesi,
# Yeşiltepe'nin çitleri, bahçe girişi, göleti, kameriyesi ve park bankı; sokak lambaları, Sanayi duvarı,
# rıhtım kenarı, dalgakıran, kayıp kaset, işletme / ihracat / atölye tabelaları, para çantası, atlama rampası ve hız kamerası).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/binalar.py -- [--onizleme KLASOR] [--sadece ev_1,cs_2]
# Çıktı: assets/models/binalar/<ad>.glb ve binalar.json (her modelin anma ölçüleri: en, derinlik,
# duvar yüksekliği). Oyun (scripts/building_kit.gd) modeli bu ölçülere göre arsaya oturtur.
#
# Biçim: model +Z'ye (sokağa) bakar, (0,0,0) zeminde ve taban izinin ortasındadır. Her modelde
# "govde" ve çoğunda "cati" düğümü vardır. Malzemeler:
#   palet: sabit renkler (dokudan), duvar / cati: beyaz; oyun duvarı ve çatıyı binanın rastgele
#   rengine boyar ("cati" ile başlayan düğüm çatı rengini, diğerleri duvar rengini alır),
#   cam: pencere camı; oyun gece bir kısmını içeriden yakar,
#   isik: lamba ışığı ve neon; oyun sokak lambası malzemesini verir (gece parlar).
# Koordinatlar Godot ekseninde yazılır; g() Blender eksenine çevirir: (x, y, z) -> (x, -z, y).

import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "binalar")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = ARGS[ARGS.index("--onizleme") + 1] if "--onizleme" in ARGS else ""
ONLY = ARGS[ARGS.index("--sadece") + 1].split(",") if "--sadece" in ARGS else []

PALETTE = [
    ("Cerceve", (0.93, 0.92, 0.88)),
    ("Tas", (0.62, 0.6, 0.56)),
    ("TasKoyu", (0.45, 0.43, 0.4)),
    ("Kapi", (0.32, 0.2, 0.12)),
    ("Ahsap", (0.55, 0.38, 0.22)),
    ("Metal", (0.42, 0.44, 0.47)),
    ("MetalAcik", (0.68, 0.7, 0.72)),
    ("Koyu", (0.12, 0.12, 0.13)),
    ("Kepenk", (0.58, 0.6, 0.6)),
    ("PanjurYesil", (0.2, 0.38, 0.27)),
    ("PanjurMavi", (0.22, 0.34, 0.5)),
    ("PanjurKahve", (0.4, 0.26, 0.16)),
    ("Tugla", (0.6, 0.3, 0.22)),
    ("TabelaYesil", (0.1, 0.36, 0.25)),
    ("TabelaKirmizi", (0.62, 0.14, 0.12)),
    ("TabelaMavi", (0.12, 0.25, 0.52)),
    ("Altin", (0.85, 0.68, 0.3)),
    ("Beton", (0.7, 0.69, 0.66)),
    ("Cim", (0.25, 0.42, 0.2)),
    ("Oluk", (0.5, 0.5, 0.5)),
    ("BacaKirmizi", (0.72, 0.16, 0.12)),
    ("BacaBeyaz", (0.88, 0.88, 0.86)),
    ("Sari", (0.92, 0.72, 0.1)),
    ("BoruMavi", (0.2, 0.36, 0.55)),
    ("Is", (0.08, 0.07, 0.07)),
    ("Turuncu", (0.95, 0.45, 0.08)),
    ("Guverte", (0.3, 0.38, 0.3)),
    ("Mor", (0.42, 0.16, 0.36)),
    ("AhsapKoyu", (0.32, 0.2, 0.12)),
    ("Cali", (0.17, 0.36, 0.15)),
    ("CaliAcik", (0.25, 0.45, 0.19)),
    ("Nilufer", (0.2, 0.5, 0.22)),
    ("Pembe", (0.92, 0.55, 0.65)),
]
GRID, CELL = 8, 8
INDEX = {n: i for i, (n, _) in enumerate(PALETTE)}
SLOTS = {"WALL": 1, "ROOF": 2, "GLASS": 3, "LIGHT": 4}


def g(x, y, z):
    return Vector((x, -z, y))


def uv_of(name):
    i = INDEX[name]
    return ((i % GRID + 0.5) / GRID, (i // GRID + 0.5) / GRID)


def make_materials():
    size = GRID * CELL
    img = bpy.data.images.new("bina_palet", size, size, alpha=False)
    px = [0.0] * (size * size * 4)
    for i, (_, c) in enumerate(PALETTE):
        cx, cy = i % GRID, i // GRID
        for y in range(cy * CELL, cy * CELL + CELL):
            for x in range(cx * CELL, cx * CELL + CELL):
                k = (y * size + x) * 4
                px[k:k + 4] = [c[0], c[1], c[2], 1.0]
    img.pixels = px
    img.pack()
    mats = []
    for name, col in (("palet", None), ("duvar", (0.85, 0.8, 0.7)), ("cati", (0.6, 0.3, 0.22)), ("cam", (0.1, 0.13, 0.17)), ("isik", (1.0, 0.92, 0.7))):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        bsdf.inputs["Roughness"].default_value = 0.8
        if col is None:
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = img
            tex.interpolation = "Closest"
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
            nt.nodes.active = tex
        else:
            bsdf.inputs["Base Color"].default_value = (*col, 1.0)
            m.diffuse_color = (*col, 1.0)
        mats.append(m)
    return mats


class Part:
    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def paint(self, f, name):
        if name in SLOTS:
            f.material_index = SLOTS[name]
            u = (0.5, 0.5)
        else:
            f.material_index = 0
            u = uv_of(name)
        for lp in f.loops:
            lp[self.uv].uv = u

    def solid(self, verts, faces, color):
        vs = [self.bm.verts.new(g(*v)) for v in verts]
        fs = [self.bm.faces.new([vs[i] for i in f]) for f in faces]
        bmesh.ops.recalc_face_normals(self.bm, faces=fs)
        for i, f in enumerate(fs):
            self.paint(f, color(i) if callable(color) else color)
        return fs

    def box(self, center, size, color, ry=0.0, rx=0.0):
        cx, cy, cz = center
        hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
        cyw, syw = math.cos(ry), math.sin(ry)
        cxr, sxr = math.cos(rx), math.sin(rx)
        vs = []
        for x in (-hx, hx):
            for y in (-hy, hy):
                for z in (-hz, hz):
                    y2, z2 = y * cxr - z * sxr, y * sxr + z * cxr
                    x3, z3 = x * cyw + z2 * syw, -x * syw + z2 * cyw
                    vs.append((cx + x3, cy + y2, cz + z3))
        faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        return self.solid(vs, faces, color)

    def block(self, x0, y0, z0, x1, y1, z1, color):
        return self.box(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), color)

    def cyl(self, base, r, h, color, seg=12, cap=None, r2=None, axis="y"):
        """Silindir (r2 verilirse konik). axis: y dik; x / z yatay (base bir ucun merkezi)."""
        bx, by, bz = base
        r2 = r if r2 is None else r2
        vs = []
        for t, rr in ((0.0, r), (h, r2)):
            for k in range(seg):
                a = 2 * math.pi * k / seg
                u, v = rr * math.cos(a), rr * math.sin(a)
                if axis == "y":
                    vs.append((bx + u, by + t, bz + v))
                elif axis == "x":
                    vs.append((bx + t, by + u, bz + v))
                else:
                    vs.append((bx + u, by + v, bz + t))
        faces = [(k, (k + 1) % seg, seg + (k + 1) % seg, seg + k) for k in range(seg)]
        faces += [tuple(range(seg)), tuple(range(2 * seg - 1, seg - 1, -1))]
        return self.solid(vs, faces, lambda i: (cap or color) if i >= seg else color)

    def ball(self, c, r, color, sub=1):
        res = bmesh.ops.create_icosphere(self.bm, subdivisions=sub, radius=r, matrix=Matrix.Translation(g(*c)), calc_uvs=False)
        fs = {f for v in res["verts"] for f in v.link_faces}
        for f in fs:
            self.paint(f, color)
        return fs

    def to_object(self, name, mats):
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        for p in me.polygons:
            p.use_smooth = False
        for m in mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(ob)
        return ob


def roof_slabs(p, x0, x1, z0, z1, y, rh, ov, color="ROOF", t=0.18):
    """X boyunca mahyalı beşik çatı, köşe noktalarıyla: z0..z1 açıklık, saçaklar ov kadar taşar."""
    zm = (z0 + z1) / 2
    half = (z1 - z0) / 2
    k = rh / half
    for s in (-1, 1):
        ze = zm + s * (half + ov)
        ye = y - ov * k
        top = [(x0 - ov, y + rh, zm), (x1 + ov, y + rh, zm), (x1 + ov, ye, ze), (x0 - ov, ye, ze)]
        vs = top + [(a, b + t, c) for a, b, c in top]
        faces = [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
        p.solid(vs, faces, color)
        p.block(x0 - ov, ye - 0.22, ze - 0.04 * s - 0.03, x1 + ov, ye + 0.02, ze - 0.04 * s + 0.03, "Cerceve")
    p.block(x0 - ov, y + rh + t - 0.02, zm - 0.12, x1 + ov, y + rh + t + 0.1, zm + 0.12, "TasKoyu")


def roof_slabs_z(p, x0, x1, z0, z1, y, rh, ov, color="ROOF", t=0.18):
    """Z boyunca mahyalı beşik çatı (kalkan ön cephede)."""
    xm = (x0 + x1) / 2
    half = (x1 - x0) / 2
    k = rh / half
    for s in (-1, 1):
        xe = xm + s * (half + ov)
        ye = y - ov * k
        top = [(xm, y + rh, z0 - ov), (xm, y + rh, z1 + ov), (xe, ye, z1 + ov), (xe, ye, z0 - ov)]
        vs = top + [(a, b + t, c) for a, b, c in top]
        faces = [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
        p.solid(vs, faces, color)
    p.block(xm - 0.12, y + rh + t - 0.02, z0 - ov, xm + 0.12, y + rh + t + 0.1, z1 + ov, "TasKoyu")


def gable_x(p, x, z0, z1, y, rh, t=0.2, color="WALL"):
    """X'e dik kalkan (mahya X boyunca olan çatının yan üçgeni)."""
    zm = (z0 + z1) / 2
    vs = [(x - t / 2, y, z0), (x - t / 2, y, z1), (x - t / 2, y + rh, zm),
          (x + t / 2, y, z0), (x + t / 2, y, z1), (x + t / 2, y + rh, zm)]
    p.solid(vs, [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], color)


def gable_z(p, z, x0, x1, y, rh, t=0.2, color="WALL"):
    xm = (x0 + x1) / 2
    vs = [(x0, y, z - t / 2), (x1, y, z - t / 2), (xm, y + rh, z - t / 2),
          (x0, y, z + t / 2), (x1, y, z + t / 2), (xm, y + rh, z + t / 2)]
    p.solid(vs, [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], color)


class Face:
    """Bir dış duvar düzlemi. u: cepheye dışarıdan bakınca soldan sağa; out: duvardan dışarı."""

    def __init__(self, p, side, w, d, x0=None, x1=None, z0=None, z1=None):
        self.p = p
        self.side = side
        self.x0 = -w / 2 if x0 is None else x0
        self.x1 = w / 2 if x1 is None else x1
        self.z0 = -d / 2 if z0 is None else z0
        self.z1 = d / 2 if z1 is None else z1

    def box(self, u, y, out, su, sy, so, color):
        s = self.side
        xm, zm = (self.x0 + self.x1) / 2, (self.z0 + self.z1) / 2
        if s == "front":
            c, sz = (xm + u, y, self.z1 + out), (su, sy, so)
        elif s == "back":
            c, sz = (xm - u, y, self.z0 - out), (su, sy, so)
        elif s == "right":
            c, sz = (self.x1 + out, y, zm - u), (so, sy, su)
        else:
            c, sz = (self.x0 - out, y, zm + u), (so, sy, su)
        return self.p.box(c, sz, color)

    def window(self, u, y, w, h, shutters=None, cross=True, sill=True, frame="Cerceve"):
        """y: pencerenin alt kenarı."""
        self.box(u, y + h / 2, 0.03, w + 0.2, h + 0.2, 0.06, frame)
        self.box(u, y + h / 2, 0.05, w, h, 0.06, "GLASS")
        if cross:
            self.box(u, y + h / 2, 0.08, 0.06, h, 0.04, frame)
            if h > 1.0:
                self.box(u, y + h * 0.62, 0.08, w, 0.05, 0.04, frame)
        if sill:
            self.box(u, y - 0.08, 0.09, w + 0.36, 0.08, 0.18, "Tas")
        if shutters:
            for s in (-1, 1):
                self.box(u + s * (w / 2 + 0.1 + w * 0.25), y + h / 2, 0.05, w * 0.48, h + 0.1, 0.05, shutters)

    def door(self, u, w=1.1, h=2.2, color="Kapi", step=True, glass=True):
        self.box(u, h / 2 + 0.02, 0.03, w + 0.24, h + 0.14, 0.06, "Cerceve")
        self.box(u, h / 2, 0.05, w, h, 0.06, color)
        if glass:
            self.box(u, h * 0.72, 0.08, w * 0.5, h * 0.3, 0.04, "GLASS")
        self.box(u + w * 0.33, h * 0.48, 0.1, 0.06, 0.06, 0.08, "Altin")
        if step:
            self.box(u, 0.08, 0.35, w + 0.8, 0.16, 0.7, "Beton")


def walls(p, x0, z0, x1, z1, y0, y1, color="WALL"):
    p.block(x0, y0, z0, x1, y1, z1, color)


def plinth(p, x0, z0, x1, z1, h=0.5, color="Tas"):
    p.block(x0 - 0.04, 0.0, z0 - 0.04, x1 + 0.04, h, z1 + 0.04, color)


# ------------------------------------------------------------------ Yeşiltepe evleri (en 10, derinlik 9)

def ev_1(m):
    """İki katlı, beşik çatılı, panjurlu ev."""
    gv, ct = Part(), Part()
    W, D, H = 10.0, 9.0, 6.0
    walls(gv, -W / 2, -D / 2, W / 2, D / 2, 0, H)
    plinth(gv, -W / 2, -D / 2, W / 2, D / 2)
    gv.block(-W / 2 - 0.05, 3.0, -D / 2 - 0.05, W / 2 + 0.05, 3.18, D / 2 + 0.05, "Cerceve")
    f = Face(gv, "front", W, D)
    f.door(0.0)
    for u in (-3.0, 3.0):
        f.window(u, 0.9, 1.3, 1.5, "PanjurYesil")
    for u in (-3.0, 0.0, 3.0):
        f.window(u, 3.9, 1.2, 1.4, "PanjurYesil")
    gv.block(-1.1, 2.5, D / 2, 1.1, 2.6, D / 2 + 1.2, "Cerceve")
    gable_roof_small(gv, -1.2, 1.2, D / 2, D / 2 + 1.3, 2.6, 0.7)
    for side in ("left", "right", "back"):
        fs = Face(gv, side, W, D)
        us = (-2.0, 2.0) if side != "back" else (-3.0, 0.0, 3.0)
        for u in us:
            fs.window(u, 0.9, 1.1, 1.4)
            fs.window(u, 3.9, 1.1, 1.3)
    gable_x(gv, -W / 2 + 0.1, -D / 2, D / 2, H, 2.6)
    gable_x(gv, W / 2 - 0.1, -D / 2, D / 2, H, 2.6)
    roof_slabs(ct, -W / 2, W / 2, -D / 2, D / 2, H, 2.6, 0.55)
    ct.block(2.2, H + 0.6, -1.6, 3.0, H + 3.6, -0.8, "Tugla")
    ct.block(2.1, H + 3.5, -1.7, 3.1, H + 3.7, -0.7, "TasKoyu")
    m.update(w=W, d=D, h=H)
    return gv, ct


def gable_roof_small(p, x0, x1, z0, z1, y, rh):
    """Kapı üstündeki küçük sundurma çatısı (mahya Z boyunca)."""
    roof_slabs_z(p, x0, x1, z0, z1, y, rh, 0.1, "TasKoyu", t=0.1)


def ev_2(m):
    """Tek katlı, verandalı ev."""
    gv, ct = Part(), Part()
    W, D, H = 11.0, 9.0, 3.4
    zf = D / 2 - 2.2  # veranda önde
    walls(gv, -W / 2, -D / 2, W / 2, zf, 0, H)
    plinth(gv, -W / 2, -D / 2, W / 2, zf, 0.45)
    gv.block(-W / 2, 0.0, zf, W / 2, 0.4, D / 2, "Ahsap")
    for k in range(9):
        gv.block(-W / 2 + 0.1 + k * 1.35, 0.4, D / 2 - 0.12, -W / 2 + 0.2 + k * 1.35, 1.25, D / 2 - 0.04, "Cerceve")
    gv.block(-W / 2, 1.2, D / 2 - 0.13, -1.0, 1.28, D / 2 - 0.03, "Cerceve")
    gv.block(1.0, 1.2, D / 2 - 0.13, W / 2, 1.28, D / 2 - 0.03, "Cerceve")
    for x in (-W / 2 + 0.15, -1.6, 1.6, W / 2 - 0.15):
        gv.block(x - 0.12, 0.4, D / 2 - 0.3, x + 0.12, H, D / 2 - 0.06, "Cerceve")
    gv.block(-W / 2, H - 0.25, D / 2 - 0.32, W / 2, H, D / 2 - 0.02, "Cerceve")
    f = Face(gv, "front", W, D, z1=zf)
    f.door(0.0, step=False)
    for u in (-3.4, 3.4):
        f.window(u, 0.9, 2.0, 1.5, "PanjurMavi")
    for side in ("left", "right"):
        fs = Face(gv, side, W, D, z1=zf)
        for u in (-1.5, 1.5):
            fs.window(u, 0.9, 1.2, 1.4)
    fb = Face(gv, "back", W, D, z1=zf)
    for u in (-3.5, 0.0, 3.5):
        fb.window(u, 0.9, 1.3, 1.3)
    gable_x(gv, -W / 2 + 0.1, -D / 2, D / 2, H, 2.2)
    gable_x(gv, W / 2 - 0.1, -D / 2, D / 2, H, 2.2)
    roof_slabs(ct, -W / 2, W / 2, -D / 2, D / 2, H, 2.2, 0.5)
    ct.block(-3.4, H + 0.4, -2.0, -2.6, H + 2.6, -1.2, "Tugla")
    m.update(w=W, d=D, h=H)
    return gv, ct


def ev_3(m):
    """İki katlı ana bina (kalkanı sokakta) ve yanında garaj."""
    gv, ct = Part(), Part()
    W, D, H = 10.0, 9.0, 6.0
    xm = 1.6  # ana bina -5..1.6, garaj 1.6..5
    walls(gv, -W / 2, -D / 2, xm, D / 2, 0, H)
    plinth(gv, -W / 2, -D / 2, xm, D / 2)
    walls(gv, xm, -D / 2 + 1.5, W / 2, D / 2 - 0.4, 0, 3.0)
    gv.block(xm, 3.0, -D / 2 + 1.4, W / 2 + 0.1, 3.3, D / 2 - 0.3, "Tas")
    gv.block(xm + 0.1, 3.3, -D / 2 + 1.55, W / 2, 3.32, D / 2 - 0.45, "Koyu")
    gw = W / 2 - xm
    gv.block(xm + 0.35, 0.0, D / 2 - 0.4, W / 2 - 0.35, 2.5, D / 2 - 0.3, "Cerceve")
    gv.block(xm + 0.45, 0.0, D / 2 - 0.33, W / 2 - 0.45, 2.4, D / 2 - 0.25, "Kepenk")
    for k in range(6):
        gv.block(xm + 0.45, 0.3 + k * 0.38, D / 2 - 0.26, W / 2 - 0.45, 0.34 + k * 0.38, D / 2 - 0.22, "Metal")
    gv.block(xm + 0.2, 0.0, D / 2 - 0.3, W / 2 - 0.2, 0.04, D / 2 + 1.5, "Beton")
    f = Face(gv, "front", W, D, x1=xm)
    f.door(1.6, color="PanjurKahve")
    f.window(-1.4, 0.9, 1.6, 1.5, "PanjurKahve")
    for u in (-1.6, 1.6):
        f.window(u, 3.8, 1.2, 1.4, "PanjurKahve")
    f.window(0.0, 6.6, 0.8, 0.8, cross=False, sill=False)
    for side in ("left",):
        fs = Face(gv, side, W, D, x1=xm)
        for u in (-2.4, 0.0, 2.4):
            fs.window(u, 0.9, 1.1, 1.4)
            fs.window(u, 3.8, 1.1, 1.3)
    fb = Face(gv, "back", W, D, x1=xm)
    for u in (-1.6, 1.6):
        fb.window(u, 0.9, 1.2, 1.4)
        fb.window(u, 3.8, 1.2, 1.3)
    fr = Face(gv, "right", W, D, x1=xm, z0=-D / 2, z1=-D / 2 + 1.5)
    fr.window(0.0, 3.8, 0.8, 1.2, cross=False)
    gable_z(gv, D / 2 - 0.1, -W / 2, xm, H, 2.6)
    gable_z(gv, -D / 2 + 0.1, -W / 2, xm, H, 2.6)
    roof_slabs_z(ct, -W / 2, xm, -D / 2, D / 2, H, 2.6, 0.5)
    ct.block(-3.6, H + 0.8, -2.6, -2.8, H + 3.6, -1.8, "Tugla")
    m.update(w=W, d=D, h=H)
    return gv, ct


def ev_4(m):
    """Modern iki katlı ev: düz çatı, geniş camlar, ahşap kaplama, balkon."""
    gv, ct = Part(), Part()
    W, D = 10.0, 9.0
    H1, H2 = 3.2, 6.2
    walls(gv, -W / 2, -D / 2, W / 2, D / 2, 0, H1)
    walls(gv, -W / 2, -D / 2, 2.0, D / 2 - 1.4, H1, H2)
    gv.block(2.0, H1, -D / 2, W / 2, H1 + 3.0, -D / 2 + 0.3, "Ahsap")
    gv.block(-W / 2 - 0.02, 0.0, D / 2 - 0.02, -2.2, H1, D / 2 + 0.05, "Ahsap")
    f = Face(gv, "front", W, D)
    f.box(1.8, 1.35, 0.04, 4.6, 2.3, 0.06, "Koyu")
    f.box(1.8, 1.35, 0.07, 4.4, 2.2, 0.06, "GLASS")
    for u in (0.8, 2.8):
        f.box(u, 1.35, 0.1, 0.06, 2.2, 0.04, "Koyu")
    f.door(-1.0, w=1.2, h=2.3, color="Koyu", glass=False)
    fu = Face(gv, "front", W, D, x1=2.0, z1=D / 2 - 1.4)
    fu.box(-1.0, H1 + 1.5, 0.04, 4.0, 2.1, 0.06, "Koyu")
    fu.box(-1.0, H1 + 1.5, 0.07, 3.8, 2.0, 0.06, "GLASS")
    fu.box(2.5, H1 + 1.6, 0.04, 1.2, 1.4, 0.06, "Koyu")
    fu.box(2.5, H1 + 1.6, 0.07, 1.0, 1.3, 0.06, "GLASS")
    gv.block(-W / 2, H1, D / 2 - 1.4, 2.0, H1 + 0.12, D / 2, "Beton")
    gv.block(-W / 2, H1 + 0.12, D / 2 - 0.08, 2.0, H1 + 1.1, D / 2 - 0.02, "GLASS")
    gv.block(-W / 2, H1 + 1.05, D / 2 - 0.1, 2.0, H1 + 1.12, D / 2, "Metal")
    for side in ("left", "right", "back"):
        fs = Face(gv, side, W, D)
        for u in ((-2.0, 2.0) if side != "back" else (-3.0, 0.0, 3.0)):
            fs.box(u, 1.5, 0.04, 1.4, 1.5, 0.06, "Koyu")
            fs.box(u, 1.5, 0.07, 1.2, 1.4, 0.06, "GLASS")
    fs = Face(gv, "left", W, D, x1=2.0, z1=D / 2 - 1.4)
    for u in (-2.0, 1.5):
        fs.box(u, H1 + 1.6, 0.04, 1.4, 1.4, 0.06, "Koyu")
        fs.box(u, H1 + 1.6, 0.07, 1.2, 1.3, 0.06, "GLASS")
    # düz çatılar: çatı rengi üstte, beton kenar
    ct.block(2.0, H1, -D / 2 + 0.3, W / 2, H1 + 0.06, D / 2, "ROOF")
    ct.block(-W / 2 - 0.15, H2, -D / 2 - 0.15, 2.15, H2 + 0.25, D / 2 - 1.25, "Beton")
    ct.block(-W / 2, H2 + 0.25, -D / 2, 2.0, H2 + 0.28, D / 2 - 1.4, "ROOF")
    ct.block(2.0, H1 + 3.0, -D / 2 - 0.1, W / 2 + 0.1, H1 + 3.15, -D / 2 + 0.4, "Beton")
    ct.block(W / 2 - 0.1, H1, -D / 2 + 0.3, W / 2 + 0.05, H1 + 0.5, D / 2, "Beton")
    ct.block(2.0, H1, D / 2 - 0.05, W / 2 + 0.05, H1 + 0.5, D / 2 + 0.05, "Beton")
    m.update(w=W, d=D, h=H2)
    return gv, ct


# ------------------------------------------------------------------ Eski Çarşı bitişik binaları (en 8, derinlik 10.5)

CW, CD = 8.0, 10.5


def cornice(p, y, w=CW, d=CD, depth=0.35):
    p.block(-w / 2, y, d / 2 - 0.1, w / 2, y + 0.3, d / 2 + depth, "Tas")
    p.block(-w / 2, y + 0.3, d / 2 - 0.1, w / 2, y + 0.42, d / 2 + depth + 0.12, "TasKoyu")


def carsi_roof(ct, h, rh=2.6):
    roof_slabs(ct, -CW / 2, CW / 2, -CD / 2, CD / 2, h, rh, 0.45)
    gable_x(ct, -CW / 2 + 0.05, -CD / 2, CD / 2, h, rh, color="TasKoyu", t=0.1)
    gable_x(ct, CW / 2 - 0.05, -CD / 2, CD / 2, h, rh, color="TasKoyu", t=0.1)


def shopfront(p, f, sign, kepenk=False):
    f.box(0, 0.25, 0.04, CW, 0.5, 0.08, "TasKoyu")
    f.box(0, 3.1, 0.12, CW - 0.3, 0.7, 0.2, sign)
    for k in range(5):
        f.box(-2.4 + k * 1.2, 3.1, 0.23, 0.7, 0.32, 0.03, "Cerceve")
    if kepenk:
        f.box(-0.9, 1.4, 0.04, 5.0, 2.4, 0.08, "Kepenk")
        for k in range(10):
            f.box(-0.9, 0.35 + k * 0.23, 0.09, 5.0, 0.05, 0.03, "Metal")
        f.box(-0.9, 2.65, 0.15, 5.2, 0.3, 0.3, "Metal")
    else:
        f.box(-0.9, 1.5, 0.03, 5.2, 2.5, 0.06, "Koyu")
        f.box(-0.9, 1.6, 0.05, 5.0, 2.1, 0.06, "GLASS")
        for u in (-2.0, 0.2):
            f.box(u, 1.6, 0.09, 0.06, 2.1, 0.04, "Koyu")
    f.door(2.6, w=1.1, h=2.4, color="Kapi", step=False)


def cs_1(m):
    """İki katlı: altta camlı dükkân, üstte panjurlu iki pencere."""
    gv, ct = Part(), Part()
    H = 7.0
    walls(gv, -CW / 2, -CD / 2, CW / 2, CD / 2, 0, H)
    f = Face(gv, "front", CW, CD)
    shopfront(gv, f, "TabelaYesil")
    for u in (-2.0, 2.0):
        f.window(u, 4.4, 1.3, 1.7, "PanjurYesil")
    cornice(gv, H - 0.45)
    fb = Face(gv, "back", CW, CD)
    for u in (-2.0, 2.0):
        fb.window(u, 1.0, 1.1, 1.3)
        fb.window(u, 4.4, 1.1, 1.3)
    carsi_roof(ct, H)
    ct.block(1.6, H + 0.8, -2.5, 2.3, H + 3.4, -1.8, "Tugla")
    m.update(w=CW, d=CD, h=H)
    return gv, ct


def cs_2(m):
    """Üç katlı, cumbalı."""
    gv, ct = Part(), Part()
    H = 10.0
    walls(gv, -CW / 2, -CD / 2, CW / 2, CD / 2, 0, H)
    f = Face(gv, "front", CW, CD)
    f.box(0, 0.25, 0.04, CW, 0.5, 0.08, "TasKoyu")
    f.door(-2.4, color="PanjurKahve")
    f.window(1.4, 0.9, 2.4, 1.6, None)
    # cumba: 3.6 m'den 9.4 m'ye, 0.85 m dışarı
    cz = CD / 2
    gv.block(-2.3, 3.5, cz, 2.3, 9.4, cz + 0.85, "WALL")
    gv.block(-2.45, 3.35, cz - 0.05, 2.45, 3.55, cz + 1.0, "Tas")
    gv.block(-2.45, 9.35, cz - 0.05, 2.45, 9.6, cz + 1.0, "Tas")
    for s in (-1, 1):
        gv.block(s * 1.6 - 0.12, 2.75, cz, s * 1.6 + 0.12, 3.35, cz + 0.7, "Ahsap")
    fc = Face(gv, "front", 4.6, 0.0, x0=-2.3, x1=2.3, z0=cz, z1=cz + 0.85)
    for y in (4.2, 7.0):
        for u in (-1.2, 0.0, 1.2):
            fc.window(u, y, 0.8, 1.6, cross=True)
    for s, side in ((1, "right"), (-1, "left")):
        fs = Face(gv, side, 4.6, 0.85, x0=-2.3, x1=2.3, z0=cz, z1=cz + 0.85)
        for y in (4.2, 7.0):
            fs.window(0.0, y, 0.45, 1.5, cross=False, sill=False)
    for y in (4.2, 7.0):
        for u in (-3.2, 3.2):
            f.window(u, y, 0.8, 1.5, "PanjurKahve")
    cornice(gv, H - 0.45)
    fb = Face(gv, "back", CW, CD)
    for y in (1.0, 4.2, 7.0):
        for u in (-2.0, 2.0):
            fb.window(u, y, 1.1, 1.3)
    carsi_roof(ct, H)
    ct.block(-2.6, H + 0.8, -2.5, -1.9, H + 3.4, -1.8, "Tugla")
    m.update(w=CW, d=CD, h=H)
    return gv, ct


def cs_3(m):
    """Üç katlı: altta kepenkli dükkân, üst katlarda demir korkuluklu balkonlar."""
    gv, ct = Part(), Part()
    H = 9.6
    walls(gv, -CW / 2, -CD / 2, CW / 2, CD / 2, 0, H)
    f = Face(gv, "front", CW, CD)
    shopfront(gv, f, "TabelaKirmizi", kepenk=True)
    for y in (3.9, 6.7):
        gv.block(-2.6, y - 0.15, CD / 2, 2.6, y, CD / 2 + 1.0, "Beton")
        gv.block(-2.6, y + 0.9, CD / 2 + 0.95, 2.6, y + 0.96, CD / 2 + 1.0, "Koyu")
        for k in range(14):
            x = -2.55 + k * 0.392
            gv.block(x, y, CD / 2 + 0.95, x + 0.04, y + 0.92, CD / 2 + 0.99, "Koyu")
        for s in (-1, 1):
            gv.block(s * 2.6 - 0.03, y, CD / 2, s * 2.6 + 0.03, y + 0.96, CD / 2 + 1.0, "Koyu")
        f.box(-1.0, y + 1.1, 0.03, 1.2, 2.25, 0.06, "Cerceve")
        f.box(-1.0, y + 1.1, 0.05, 1.0, 2.1, 0.06, "GLASS")
        f.window(1.3, y + 0.6, 1.2, 1.5, "PanjurMavi", sill=False)
        f.window(-3.2, y + 0.6, 0.7, 1.4, None)
    cornice(gv, H - 0.45)
    fb = Face(gv, "back", CW, CD)
    for y in (1.0, 3.9, 6.7):
        for u in (-2.0, 2.0):
            fb.window(u, y, 1.1, 1.3)
    carsi_roof(ct, H, 2.3)
    m.update(w=CW, d=CD, h=H)
    return gv, ct


def cs_4(m):
    """Dört katlı: taş zemin kat, kemerli giriş, kat silmeleri, köşe plasterleri."""
    gv, ct = Part(), Part()
    H = 12.8
    walls(gv, -CW / 2, -CD / 2, CW / 2, CD / 2, 0, H)
    f = Face(gv, "front", CW, CD)
    f.box(0, 1.8, 0.04, CW, 3.6, 0.1, "Tas")
    for k in range(6):
        f.box(0, 0.3 + k * 0.6, 0.1, CW, 0.04, 0.03, "TasKoyu")
    f.door(0.0, w=1.6, h=2.6, color="Kapi", step=True)
    f.box(0.0, 2.95, 0.12, 2.2, 0.45, 0.2, "TasKoyu")
    for u in (-2.6, 2.6):
        f.window(u, 0.9, 1.3, 1.8, None, frame="TasKoyu")
    for s in (-1, 1):
        f.box(s * (CW / 2 - 0.3), 8.2, 0.06, 0.6, 9.2, 0.12, "Tas")
    for fl, y in enumerate((4.3, 7.1, 9.9)):
        f.box(0, y - 0.55, 0.08, CW, 0.18, 0.16, "Tas")
        for u in (-2.2, 0.0, 2.2):
            f.window(u, y, 1.0, 1.75, "PanjurYesil" if fl == 0 else None)
            f.box(u, y + 1.95, 0.08, 1.4, 0.2, 0.14, "Tas")
    cornice(gv, H - 0.45)
    fb = Face(gv, "back", CW, CD)
    for y in (1.0, 4.3, 7.1, 9.9):
        for u in (-2.0, 2.0):
            fb.window(u, y, 1.1, 1.3)
    carsi_roof(ct, H, 2.4)
    ct.block(1.8, H + 0.7, -3.0, 2.5, H + 3.2, -2.3, "Tugla")
    ct.block(-2.5, H + 0.7, -3.0, -1.8, H + 3.2, -2.3, "Tugla")
    m.update(w=CW, d=CD, h=H)
    return gv, ct


# ------------------------------------------------------------------ ofis ve depo parçaları

def ofis_giris(m):
    """Ofis girişi: cam kapılar, metal çerçeve, saçak. Cephe düzlemi z=0, dışarı +Z."""
    gv = Part()
    gv.block(-3.4, 0.0, 0.0, 3.4, 3.9, 0.12, "Metal")
    gv.block(-3.2, 0.0, 0.05, 3.2, 3.6, 0.16, "GLASS")
    for x in (-1.6, 0.0, 1.6):
        gv.block(x - 0.05, 0.0, 0.1, x + 0.05, 3.6, 0.2, "Metal")
    gv.block(-3.2, 2.6, 0.1, 3.2, 2.68, 0.2, "Metal")
    for x in (-0.12, 0.12):
        gv.block(x - 0.02, 0.9, 0.2, x + 0.02, 1.9, 0.26, "MetalAcik")
    gv.block(-4.2, 3.9, 0.0, 4.2, 4.2, 2.6, "Beton")
    gv.block(-4.2, 3.82, 2.5, 4.2, 4.28, 2.62, "Metal")
    gv.block(-2.0, 4.25, 0.02, 2.0, 4.9, 0.14, "Koyu")
    gv.block(-1.8, 4.4, 0.14, 1.8, 4.75, 0.17, "MetalAcik")
    gv.block(-4.0, 0.0, 0.0, 4.0, 0.16, 2.8, "Beton")
    m.update(w=8.4, d=2.8, h=4.9)
    return gv, None


def cati_klima(m):
    gv = Part()
    gv.block(-1.1, 0.0, -0.7, 1.1, 0.12, 0.7, "Koyu")
    gv.block(-1.0, 0.12, -0.6, 1.0, 1.3, 0.6, "MetalAcik")
    for x in (-0.48, 0.48):
        gv.cyl((x, 1.3, 0.0), 0.42, 0.06, "Koyu", seg=12)
        gv.cyl((x, 1.36, 0.0), 0.1, 0.03, "Metal", seg=8)
    for k in range(5):
        gv.block(-1.0, 0.3 + k * 0.18, 0.6, 1.0, 0.36 + k * 0.18, 0.63, "Metal")
    gv.block(0.6, 0.12, -0.75, 0.75, 0.3, 0.75, "Metal")
    m.update(w=2.2, d=1.5, h=1.4)
    return gv, None


def cati_depo(m):
    gv = Part()
    for x in (-0.8, 0.8):
        for z in (-0.8, 0.8):
            gv.block(x - 0.08, 0.0, z - 0.08, x + 0.08, 1.2, z + 0.08, "Metal")
    gv.block(-1.1, 1.1, -1.1, 1.1, 1.25, 1.1, "Metal")
    gv.cyl((0, 1.25, 0), 1.25, 2.4, "Beton", seg=16)
    gv.cyl((0, 3.65, 0), 1.3, 0.12, "Metal", seg=16)
    gv.cyl((0, 3.77, 0), 0.4, 0.2, "Metal", seg=10)
    for y in (1.8, 2.6, 3.4):
        gv.cyl((0, y, 0), 1.27, 0.06, "Metal", seg=16)
    for k in range(8):
        gv.block(1.27, 0.2 + k * 0.45, -0.25, 1.32, 0.25 + k * 0.45, 0.25, "Metal")
    for z in (-0.25, 0.25):
        gv.block(1.3, 0.0, z - 0.03, 1.35, 3.7, z + 0.03, "Metal")
    m.update(w=2.7, d=2.6, h=3.9)
    return gv, None


def cati_kulube(m):
    gv = Part()
    gv.block(-1.6, 0.0, -1.4, 1.6, 2.8, 1.4, "Beton")
    gv.block(-1.75, 2.8, -1.55, 1.75, 3.05, 1.55, "TasKoyu")
    f = Face(gv, "front", 3.2, 2.8)
    f.box(0.0, 1.05, 0.03, 1.0, 2.1, 0.06, "Metal")
    f.box(0.3, 1.0, 0.07, 0.08, 0.08, 0.05, "MetalAcik")
    gv.block(1.0, 2.2, 1.4, 1.3, 2.4, 1.48, "Koyu")
    m.update(w=3.5, d=3.1, h=3.05)
    return gv, None


def cati_anten(m):
    gv = Part()
    gv.block(-0.6, 0.0, -0.6, 0.6, 0.2, 0.6, "Beton")
    gv.cyl((0, 0.2, 0), 0.08, 7.5, "MetalAcik", seg=8)
    for y, w in ((3.5, 1.6), (5.0, 1.2), (6.4, 0.8)):
        gv.block(-w / 2, y, -0.03, w / 2, y + 0.06, 0.03, "MetalAcik")
        gv.block(-0.03, y, -w / 2, 0.03, y + 0.06, w / 2, "MetalAcik")
    gv.cyl((0, 7.7, 0), 0.12, 0.1, "Koyu", seg=8)
    gv.cyl((0.0, 1.6, 0.35), 0.5, 0.12, "MetalAcik", seg=14)
    gv.block(-0.04, 1.2, 0.08, 0.04, 1.65, 0.35, "Metal")
    m.update(w=1.2, d=1.2, h=7.8)
    return gv, None


def depo_kepenk(m):
    """Depo kepengi: çerçeve, oluklu kepenk, üstte kutu; cephe z=0, dışarı +Z."""
    gv = Part()
    gv.block(-2.8, 0.0, 0.0, 2.8, 5.6, 0.12, "TasKoyu")
    gv.block(-2.5, 0.0, 0.08, 2.5, 5.0, 0.16, "Kepenk")
    for k in range(16):
        gv.block(-2.5, 0.2 + k * 0.3, 0.16, 2.5, 0.27 + k * 0.3, 0.2, "Metal")
    gv.block(-2.65, 5.0, 0.08, 2.65, 5.5, 0.45, "Metal")
    gv.block(-0.5, 0.1, 0.16, 0.5, 0.22, 0.24, "Koyu")
    for s in (-1, 1):
        gv.block(s * 2.62 - 0.12, 0.0, 0.08, s * 2.62 + 0.12, 5.0, 0.3, "Metal")
        gv.block(s * 3.2 - 0.15, 0.0, 0.0, s * 3.2 + 0.15, 0.9, 0.35, "Altin")
    gv.block(1.0, 5.7, 0.0, 1.5, 6.0, 0.4, "Koyu")
    gv.block(1.05, 5.55, 0.3, 1.45, 5.7, 0.45, "Cerceve")
    m.update(w=6.7, d=0.45, h=6.0)
    return gv, None


# ------------------------------------------------------------------ Sanayi: fabrika, baca, tank, saha

def sawtooth(p, x0, x1, z0, z1, y, rh, n):
    """Testere dişi çatı: X boyunca n diş; her dişin eğik yüzü çatı rengi, dik yüzü (-X'e bakan) camlı."""
    tw = (x1 - x0) / n
    for k in range(n):
        a, b = x0 + k * tw, x0 + (k + 1) * tw
        vs = [(a, y, z0), (b, y, z0), (a, y + rh, z0), (a, y, z1), (b, y, z1), (a, y + rh, z1)]
        faces = [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
        p.solid(vs, faces, lambda i: ("WALL", "WALL", "Beton", "ROOF", "GLASS")[i])
        for j in range(1, 8):  # dik camın kayıtları
            z = z0 + (z1 - z0) * j / 8
            p.block(a - 0.06, y + 0.2, z - 0.05, a + 0.02, y + rh - 0.1, z + 0.05, "Metal")
        p.block(a - 0.08, y + rh - 0.12, z0, a + 0.04, y + rh + 0.05, z1, "Metal")
        p.block(b - 0.35, y - 0.05, z0 - 0.05, b + 0.05, y + 0.25, z1 + 0.05, "Oluk")


def roll_door(p, f, u, w, h, stripes=True):
    f.box(u, h / 2 + 0.15, 0.04, w + 0.5, h + 0.3, 0.08, "TasKoyu")
    f.box(u, h / 2, 0.08, w, h, 0.08, "Kepenk")
    for k in range(int(h / 0.35)):
        f.box(u, 0.2 + k * 0.35, 0.13, w, 0.06, 0.03, "Metal")
    f.box(u, h + 0.35, 0.3, w + 0.4, 0.4, 0.5, "Metal")
    if stripes:
        for s in (-1, 1):
            for k in range(4):
                f.box(u + s * (w / 2 + 0.45), 0.25 + k * 0.5, 0.2, 0.3, 0.25, 0.3, "Sari" if k % 2 == 0 else "Koyu")


def fab_hall_walls(p, W, D, H):
    walls(p, -W / 2, -D / 2, W / 2, D / 2, 0, H)
    plinth(p, -W / 2, -D / 2, W / 2, D / 2, 1.0, "Beton")
    p.block(-W / 2 - 0.08, H - 0.6, -D / 2 - 0.08, W / 2 + 0.08, H, D / 2 + 0.08, "TasKoyu")
    n = int(W / 5)
    for k in range(n + 1):  # cephe plasterleri
        x = -W / 2 + k * W / n
        for z in (D / 2, -D / 2):
            p.block(x - 0.25, 0.0, z - 0.12, x + 0.25, H - 0.6, z + 0.12, "Beton")


def fab_1(m):
    """Testere dişi çatılı fabrika hali: yüksek şerit pencereler, iki yükleme kapısı, çatı fanları."""
    gv, ct = Part(), Part()
    W, D, H = 30.0, 23.0, 10.0
    fab_hall_walls(gv, W, D, H)
    for side in ("front", "back"):
        f = Face(gv, side, W, D)
        for k in range(6):
            u = -W / 2 + 2.5 + k * 5.0
            if side == "front" and k in (1, 4):
                continue
            f.box(u, 7.4, 0.03, 4.0, 1.8, 0.06, "Metal")
            f.box(u, 7.4, 0.06, 3.8, 1.6, 0.06, "GLASS")
    f = Face(gv, "front", W, D)
    roll_door(gv, f, -W / 2 + 7.5, 4.6, 5.0)
    roll_door(gv, f, W / 2 - 7.5, 4.6, 5.0)
    f.door(0.0, w=1.1, h=2.2, color="Metal", step=True, glass=False)
    f.box(0.0, 2.9, 0.5, 2.0, 0.12, 1.0, "Metal")
    f.box(0.0, 3.6, 0.06, 6.0, 1.0, 0.1, "TabelaMavi")
    for k in range(5):
        f.box(-2.0 + k, 3.6, 0.12, 0.6, 0.4, 0.03, "Cerceve")
    for side in ("left", "right"):
        fs = Face(gv, side, W, D)
        for u in (-6.0, 0.0, 6.0):
            fs.box(u, 7.4, 0.03, 4.0, 1.8, 0.06, "Metal")
            fs.box(u, 7.4, 0.06, 3.8, 1.6, 0.06, "GLASS")
    for x in (-W / 2 + 0.3, W / 2 - 0.3):  # yağmur iniş boruları
        gv.block(x - 0.12, 0.0, D / 2 + 0.05, x + 0.12, H, D / 2 + 0.25, "Oluk")
    sawtooth(ct, -W / 2, W / 2, -D / 2, D / 2, H, 3.0, 5)
    for x in (-9.0, 3.0):
        for z in (-5.0, 5.0):
            ct.cyl((x, H + 0.6, z), 0.6, 0.8, "Metal", seg=10, cap="Koyu")
            ct.cyl((x, H + 1.4, z), 0.75, 0.12, "Metal", seg=10)
    m.update(w=W, d=D, h=H)
    return gv, ct


def fab_2(m):
    """Beşik çatılı fabrika hali ve önünde iki katlı idari bina; borular ve yükleme rampası."""
    gv, ct = Part(), Part()
    W, D, H = 30.0, 23.0, 10.0
    fab_hall_walls(gv, W, D, H)
    f = Face(gv, "front", W, D)
    roll_door(gv, f, 2.0, 5.0, 5.5)
    roll_door(gv, f, 10.0, 5.0, 5.5)
    gv.block(-1.0, 0.0, D / 2, 13.0, 1.1, D / 2 + 3.0, "Beton")
    gv.block(-1.0, 1.1, D / 2 + 2.9, 13.0, 1.2, D / 2 + 3.0, "Sari")
    for side in ("left", "right", "back"):
        fs = Face(gv, side, W, D)
        us = (-7.0, 0.0, 7.0) if side != "back" else (-10.0, -5.0, 0.0, 5.0, 10.0)
        for u in us:
            fs.box(u, 7.0, 0.03, 3.6, 2.2, 0.06, "Metal")
            fs.box(u, 7.0, 0.06, 3.4, 2.0, 0.06, "GLASS")
    # idari bina (sol önde, halin içine gömülü 2 kat)
    ax0, ax1, az1 = -W / 2, -4.0, D / 2 + 0.6
    gv.block(ax0, 0.0, D / 2 - 6.0, ax1, 7.2, az1, "WALL")
    gv.block(ax0 - 0.1, 7.2, D / 2 - 6.1, ax1 + 0.1, 7.6, az1 + 0.1, "TasKoyu")
    fa = Face(gv, "front", W, D, x0=ax0, x1=ax1, z1=az1)
    for y in (1.0, 4.4):
        fa.box(0.0, y + 0.8, 0.03, ax1 - ax0 - 1.2, 1.8, 0.06, "Koyu")
        fa.box(0.0, y + 0.8, 0.06, ax1 - ax0 - 1.4, 1.6, 0.06, "GLASS")
        for k in range(1, 6):
            fa.box(-(ax1 - ax0) / 2 + k * (ax1 - ax0) / 6, y + 0.8, 0.1, 0.08, 1.6, 0.04, "Koyu")
    fa.box(-3.0, 1.1, 0.06, 1.8, 2.3, 0.08, "GLASS")
    fa.box(-3.0, 2.6, 0.9, 3.4, 0.15, 1.8, "Metal")
    fa.box(0.0, 3.6, 0.08, 7.0, 0.7, 0.1, "TabelaKirmizi")
    # çatı
    roof_slabs(ct, -W / 2, W / 2, -D / 2, D / 2, H, 3.2, 0.4)
    gable_x(gv, -W / 2 + 0.1, -D / 2, D / 2, H, 3.2)
    gable_x(gv, W / 2 - 0.1, -D / 2, D / 2, H, 3.2)
    for x in (-8.0, 0.0, 8.0):
        ct.block(x - 0.9, H + 3.2, -0.9, x + 0.9, H + 4.0, 0.9, "Metal")
        ct.block(x - 1.1, H + 4.0, -1.1, x + 1.1, H + 4.15, 1.1, "TasKoyu")
    # sağ cepheye yapışık borular: yatay iki hat, yere inen dik hat ve kelepçeler
    for y in (6.0, 6.6):
        gv.cyl((W / 2 + 0.35, y, -D / 2 + 1.0), 0.2, D - 2.0, "BoruMavi", seg=8, axis="z")
    gv.cyl((W / 2 + 0.35, 0.0, -D / 2 + 1.0), 0.2, 6.6, "BoruMavi", seg=8)
    for z in (-6.0, 0.0, 6.0):
        gv.block(W / 2, 5.7, z - 0.1, W / 2 + 0.6, 6.9, z + 0.1, "Metal")
    m.update(w=W, d=D, h=H)
    return gv, ct


def fab_baca(m):
    """Kırmızı-beyaz bantlı sanayi bacası (40 m), servis platformu ve merdiven."""
    gv = Part()
    H, R0, R1 = 40.0, 1.8, 1.45
    gv.block(-2.6, 0.0, -2.6, 2.6, 1.2, 2.6, "Beton")
    n = 8
    for k in range(n):
        y0, y1 = k * H / n, (k + 1) * H / n
        r0 = R0 + (R1 - R0) * k / n
        r1 = R0 + (R1 - R0) * (k + 1) / n
        gv.cyl((0, y0, 0), r0, y1 - y0, "BacaBeyaz" if k % 2 == 0 else "BacaKirmizi", seg=16, r2=r1)
    gv.cyl((0, H, 0), R1 + 0.12, 0.6, "Is", seg=16)
    for y in (H * 0.55, H * 0.9):
        gv.cyl((0, y, 0), R1 + 1.0, 0.15, "Metal", seg=16)
        for k in range(12):
            a = 2 * math.pi * k / 12
            x, z = (R1 + 0.95) * math.cos(a), (R1 + 0.95) * math.sin(a)
            gv.block(x - 0.04, y, z - 0.04, x + 0.04, y + 1.0, z + 0.04, "Metal")
        gv.cyl((0, y + 1.0, 0), R1 + 1.0, 0.06, "Metal", seg=16)
    for side in (-0.25, 0.25):  # merdiven
        gv.block(R0 + 0.15 + side * 0.0, 1.2, side - 0.03, R0 + 0.22, H - 0.5, side + 0.03, "Metal")
    for k in range(int((H - 2) / 0.9)):
        gv.block(R0 + 0.12, 1.6 + k * 0.9, -0.25, R0 + 0.22, 1.65 + k * 0.9, 0.25, "Metal")
    m.update(w=5.2, d=5.2, h=H)
    return gv, None


def fab_tank(m):
    """Depolama tankı (yarıçap 5, boy 10): bantlar, tepe korkuluğu, merdiven, dip borusu."""
    gv = Part()
    R, H = 5.0, 10.0
    gv.cyl((0, 0, 0), R + 0.4, 0.4, "Beton", seg=24)
    gv.cyl((0, 0.4, 0), R, H - 0.4, "MetalAcik", seg=24)
    gv.cyl((0, H, 0), R, 0.9, "MetalAcik", seg=24, r2=0.6)
    for y in (2.5, 5.0, 7.5):
        gv.cyl((0, y, 0), R + 0.04, 0.12, "Metal", seg=24)
    gv.cyl((0, 6.0, 0), R + 0.03, 1.4, "BoruMavi", seg=24)
    for k in range(16):
        a = 2 * math.pi * k / 16
        x, z = (R - 0.15) * math.cos(a), (R - 0.15) * math.sin(a)
        gv.block(x - 0.04, H, z - 0.04, x + 0.04, H + 1.0, z + 0.04, "Metal")
    gv.cyl((0, H + 0.95, 0), R - 0.1, 0.06, "Metal", seg=16)
    for s in (-0.3, 0.3):
        gv.block(R + 0.3, 0.4, s - 0.03, R + 0.36, H + 1.0, s + 0.03, "Metal")
    for k in range(int(H / 0.6)):
        gv.block(R + 0.28, 0.8 + k * 0.6, -0.3, R + 0.38, 0.85 + k * 0.6, 0.3, "Metal")
    gv.cyl((0.0, 0.9, R - 0.2), 0.3, 2.2, "BoruMavi", seg=8, axis="z")
    gv.cyl((0.0, 0.9, R + 1.4), 0.45, 0.3, "Sari", seg=10, axis="z")
    m.update(w=2 * R + 0.8, d=2 * R + 0.8, h=H)
    return gv, None


def fab_kapi(m):
    """Saha girişi: iki direk, kalkık bariyer, bekçi kulübesi. Duvar z=0'da, dışarısı +Z, 10 m boşluk."""
    gv = Part()
    for s in (-1, 1):
        x = s * 5.45
        gv.block(x - 0.45, 0.0, -0.45, x + 0.45, 2.6, 0.45, "Beton")
        gv.block(x - 0.55, 2.6, -0.55, x + 0.55, 2.8, 0.55, "TasKoyu")
        gv.block(x - 0.3, 1.4, 0.45, x + 0.3, 2.2, 0.5, "Sari")
    gv.block(4.3, 0.0, -0.3, 4.8, 1.1, 0.3, "Sari")
    for k in range(8):
        gv.block(4.45, 1.1 + k * 0.6, -0.08, 4.65, 1.7 + k * 0.6, 0.08, "BacaKirmizi" if k % 2 == 0 else "BacaBeyaz")
    gv.block(5.6, 0.0, -3.4, 8.2, 2.7, -0.9, "WALL")
    gv.block(5.45, 2.7, -3.55, 8.35, 2.95, -0.75, "TasKoyu")
    f = Face(gv, "front", 2.6, 2.5, x0=5.6, x1=8.2, z0=-3.4, z1=-0.9)
    f.box(0.0, 1.7, 0.03, 2.0, 1.0, 0.06, "Metal")
    f.box(0.0, 1.7, 0.06, 1.9, 0.9, 0.06, "GLASS")
    fl = Face(gv, "left", 2.6, 2.5, x0=5.6, x1=8.2, z0=-3.4, z1=-0.9)
    fl.box(0.3, 1.7, 0.03, 1.4, 1.0, 0.06, "Metal")
    fl.box(0.3, 1.7, 0.06, 1.3, 0.9, 0.06, "GLASS")
    fb = Face(gv, "back", 2.6, 2.5, x0=5.6, x1=8.2, z0=-3.4, z1=-0.9)
    fb.door(0.0, w=0.9, h=2.1, color="Metal", step=False, glass=False)
    m.update(w=17.0, d=3.6, h=2.95)
    return gv, None


def fab_palet(m):
    """Paletler üstünde koliler (2 x 2 yığın)."""
    gv = Part()
    for i in (-0.65, 0.65):
        for j in (-0.55, 0.55):
            gv.block(i - 0.6, 0.0, j - 0.5, i + 0.6, 0.15, j + 0.5, "Ahsap")
            n = 2 + int((i + j + 2) * 3) % 2
            for k in range(n):
                gv.block(i - 0.5, 0.15 + k * 0.55, j - 0.42, i + 0.5, 0.68 + k * 0.55, j + 0.42, "Kepenk" if k % 2 else "Ahsap")
            gv.block(i - 0.52, 0.42, j + 0.4, i + 0.52, 0.5, j + 0.44, "Koyu")
    m.update(w=2.6, d=2.2, h=1.8)
    return gv, None


def fab_varil(m):
    """Palet üstünde altı varil."""
    gv = Part()
    gv.block(-1.0, 0.0, -0.7, 1.0, 0.15, 0.7, "Ahsap")
    cols = ("TabelaMavi", "TabelaMavi", "TabelaKirmizi", "Sari", "TabelaMavi", "TabelaKirmizi")
    for k in range(6):
        x, z = -0.62 + (k % 3) * 0.62, -0.32 + (k // 3) * 0.64
        gv.cyl((x, 0.15, z), 0.29, 0.9, cols[k], seg=12, cap="Metal")
        gv.cyl((x, 0.45, z), 0.3, 0.05, "Koyu", seg=12)
        gv.cyl((x, 0.75, z), 0.3, 0.05, "Koyu", seg=12)
    m.update(w=2.0, d=1.4, h=1.05)
    return gv, None


# ------------------------------------------------------------------ Liman: ambar, konteyner, vinç, fener

def beam(p, a, b, t, color):
    """a'dan b'ye kare kesitli kiriş (t kalınlık); her yöne eğik olabilir."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    up = Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))
    u = d.cross(up).normalized() * (t / 2)
    v = d.cross(u).normalized() * (t / 2)
    vs = []
    for e in (a, b):
        for su, sv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            q = e + u * su + v * sv
            vs.append((q.x, q.y, q.z))
    faces = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    return p.solid(vs, faces, color)


def arch_y(z, half, y, rh):
    return y + rh * (1.0 - (z / half) ** 2)


def liman_ambar(m):
    """Liman ambarı (40 x 20 m, 10 m duvar): oluklu sac cephe, kemer çatı ve ışıklıklar, iki uzun
    yüzde üçer kepenk (x = -12, 0, 12), şerit pencereler, uç duvarlarda kapı ve tabela."""
    gv, ct = Part(), Part()
    L, D, H, RH = 40.0, 20.0, 10.0, 2.4
    hl, hd = L / 2, D / 2
    walls(gv, -hl, -hd, hl, hd, 0, H)
    plinth(gv, -hl, -hd, hl, hd, 1.0, "Beton")
    doors = (-12.0, 0.0, 12.0)
    for sz in (-1, 1):  # uzun yüzler: oluk nervürleri, kepenkler, şerit pencere
        z = sz * hd
        x = -hl + 0.6
        while x < hl - 0.3:
            if all(abs(x - u) > 3.3 for u in doors):
                gv.block(x - 0.12, 1.0, z - 0.06 if sz < 0 else z, x + 0.12, H - 0.1, z + 0.06 if sz > 0 else z, "WALL")
            x += 1.2
        f = Face(gv, "front" if sz > 0 else "back", L, D)
        for u in doors:
            roll_door(gv, f, u, 5.0, 5.2, stripes=True)
        for u in (-6.0, 6.0, -17.0, 17.0):
            f.box(u, 7.6, 0.08, 3.6 if abs(u) < 10 else 3.0, 1.2, 0.06, "Metal")
            f.box(u, 7.6, 0.1, 3.4 if abs(u) < 10 else 2.8, 1.0, 0.06, "GLASS")
        gv.block(-hl - 0.05, H - 0.35, z - 0.15 if sz < 0 else z, hl + 0.05, H, z + 0.15 if sz > 0 else z, "TasKoyu")
    # uç duvarlar: kemer alınlığı, insan kapısı, tabela, köşe kolonları
    n = 10
    for sx in (-1, 1):
        x0 = sx * hl
        x1 = x0 - sx * 0.2
        prof = [(-hd + 2 * hd * k / n) for k in range(n + 1)]
        vs = [(x0, H, z) for z in prof] + [(x0, arch_y(z, hd, H, RH), z) for z in reversed(prof)]
        vs += [(x1, H, z) for z in prof] + [(x1, arch_y(z, hd, H, RH), z) for z in reversed(prof)]
        m2 = len(prof) * 2
        faces = [tuple(range(m2)), tuple(range(2 * m2 - 1, m2 - 1, -1))]
        faces += [(k, (k + 1) % m2, m2 + (k + 1) % m2, m2 + k) for k in range(m2)]
        gv.solid(vs, faces, "WALL")
        f = Face(gv, "right" if sx > 0 else "left", L, D)
        f.door(-5.0, w=1.2, h=2.3, color="Metal", step=False, glass=False)
        f.box(-5.0, 2.6, 0.4, 1.8, 0.1, 0.8, "Metal")
        f.box(3.0, 8.0, 0.06, 8.0, 1.6, 0.1, "TabelaMavi")
        for k in range(6):
            f.box(-0.5 + k * 1.4, 8.0, 0.12, 0.9, 0.9, 0.03, "Cerceve")
        for u in (-hd, hd):
            f.box(u * 0.98, H / 2, 0.08, 0.5, H, 0.16, "TasKoyu")
    for sx in (-1, 1):  # iniş boruları
        for sz in (-1, 1):
            za, zb = (hd, hd + 0.2) if sz > 0 else (-hd - 0.2, -hd)
            gv.block(sx * (hl - 0.4) - 0.12, 0.0, za, sx * (hl - 0.4) + 0.12, H, zb, "Oluk")
    # kemer çatı: z boyunca n dilim, x boyunca saçaklı; ortada ışıklık şeritleri
    ov = 0.4
    for k in range(n):
        za, zb = -hd - ov + (D + 2 * ov) * k / n, -hd - ov + (D + 2 * ov) * (k + 1) / n
        ya, yb = arch_y(za, hd, H, RH), arch_y(zb, hd, H, RH)
        t = 0.2
        vs = [(-hl - ov, ya, za), (hl + ov, ya, za), (hl + ov, yb, zb), (-hl - ov, yb, zb)]
        vs += [(x, y - t, z) for (x, y, z) in vs]
        faces = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
        ct.solid(vs, faces, "ROOF")
        if k in (3, 6):
            for x in (-15.0, -5.0, 5.0, 15.0):
                vs2 = [(x - 3.0, ya + 0.02, za + 0.3), (x + 3.0, ya + 0.02, za + 0.3), (x + 3.0, yb + 0.02, zb - 0.3), (x - 3.0, yb + 0.02, zb - 0.3)]
                vs2 += [(a, b + 0.12, c) for (a, b, c) in vs2]
                ct.solid(vs2, faces, lambda i: "GLASS" if i == 1 else "Metal")
    for x in (-10.0, 10.0):  # mahya havalandırması
        ct.block(x - 1.5, H + RH - 0.1, -0.6, x + 1.5, H + RH + 0.6, 0.6, "Metal")
        ct.block(x - 1.7, H + RH + 0.6, -0.8, x + 1.7, H + RH + 0.75, 0.8, "TasKoyu")
    m.update(w=L, d=D, h=H)
    return gv, ct


def konteyner(m):
    """40 ft konteyner (12.2 x 2.55 x 2.45 m, uzun ekseni X): oluklu yanlar, köşe dikmeleri ve kirişler,
    +X ucunda kilit çubuklu çift kapı. Bütün gövde WALL: oyun konteyner rengini verir."""
    gv = Part()
    L, H, W = 12.2, 2.55, 2.45
    hl, hw = L / 2, W / 2
    gv.block(-hl + 0.12, 0.12, -hw + 0.04, hl - 0.12, H - 0.12, hw - 0.04, "WALL")
    for sz in (-1, 1):  # yan oluklar
        for k in range(11):
            x = -hl + 0.75 + k * (L - 1.5) / 10
            gv.block(x - 0.18, 0.18, sz * hw - 0.04 if sz < 0 else sz * hw - 0.02, x + 0.18, H - 0.18, sz * hw + 0.02 if sz < 0 else sz * hw + 0.04, "WALL")
    for sx in (-1, 1):  # köşe dikmeleri
        for sz in (-1, 1):
            xa, xb = (hl - 0.12, hl) if sx > 0 else (-hl, -hl + 0.12)
            za, zb = (hw - 0.14, hw) if sz > 0 else (-hw, -hw + 0.14)
            gv.block(xa, 0.0, za, xb, H, zb, "WALL")
    for y0 in (0.0, H - 0.12):  # alt ve üst kirişler (koyu çerçeve)
        for sz in (-1, 1):
            gv.block(-hl, y0, sz * hw - 0.1 if sz > 0 else -hw, hl, y0 + 0.12, hw if sz > 0 else -hw + 0.1, "Koyu" if y0 == 0.0 else "WALL")
    # kapı ucu: orta çizgi, 4 kilit çubuğu, menteşeler
    x = hl + 0.01
    gv.block(hl - 0.1, 0.15, -0.02, x + 0.02, H - 0.15, 0.02, "Koyu")
    for zc in (-0.85, -0.35, 0.35, 0.85):
        gv.block(hl - 0.08, 0.15, zc - 0.03, x + 0.06, H - 0.15, zc + 0.03, "Metal")
        gv.block(hl - 0.08, 1.1, zc - 0.03, x + 0.1, 1.2, zc + 0.12, "Metal")
    for y in (0.5, 1.3, 2.05):
        for sz in (-1, 1):
            gv.block(hl - 0.08, y - 0.06, sz * (hw - 0.16) - 0.06, x + 0.04, y + 0.06, sz * (hw - 0.16) + 0.06, "Koyu")
    m.update(w=L, d=W, h=H)
    return gv, None


def liman_vinc(m):
    """Rıhtım konteyner vinci. Kök bacakların ortasında, zeminde; bacaklar x = ±7, z = ±9, 36 m.
    Bom y = 38..40.4, x = -29 (karada, makine dairesi) .. +80.5 (denizde); araba ve kanca x = 37.
    Çelik yapı WALL: oyun vincin rengini (turuncu / mavi) verir."""
    gv = Part()
    LX, LZ, LH = 7.0, 9.0, 36.0
    for sx in (-1, 1):
        for sz in (-1, 1):
            x, z = sx * LX, sz * LZ
            gv.block(x - 0.7, 1.0, z - 0.7, x + 0.7, LH, z + 0.7, "WALL")
            gv.block(x - 1.3, 0.0, z - 1.6, x + 1.3, 1.0, z + 1.6, "Koyu")  # tekerlek boji
            gv.block(x - 0.9, 0.9, z - 1.0, x + 0.9, 1.3, z + 1.0, "Sari")
    for sz in (-1, 1):  # yan çerçeveler: alt ve üst kiriş, çapraz
        z = sz * LZ
        gv.block(-LX, 11.0, z - 0.5, LX, 12.0, z + 0.5, "WALL")
        gv.block(-LX - 0.8, LH, z - 0.8, LX + 0.8, LH + 1.6, z + 0.8, "WALL")
        beam(gv, (-LX, 12.0, z), (LX, LH, z), 0.5, "WALL")
    for sx in (-1, 1):  # portal kirişleri (z boyunca)
        gv.block(sx * LX - 0.8, LH, -LZ - 0.8, sx * LX + 0.8, LH + 1.6, LZ + 0.8, "WALL")
    # bom: iki kafes kiriş
    x0, x1, yb, yt = -29.0, 80.5, 38.0, 40.4
    for zc in (-1.6, 1.6):
        gv.block(x0, yt - 0.5, zc - 0.3, x1, yt, zc + 0.3, "WALL")
        gv.block(x0, yb, zc - 0.3, x1, yb + 0.5, zc + 0.3, "WALL")
        x, k = x0, 0
        while x < x1 - 0.1:
            xn = min(x + 6.0, x1)
            gv.block(x - 0.15, yb, zc - 0.15, x + 0.15, yt, zc + 0.15, "WALL")
            if k % 2 == 0:
                beam(gv, (x, yb + 0.4, zc), (xn, yt - 0.4, zc), 0.25, "WALL")
            else:
                beam(gv, (x, yt - 0.4, zc), (xn, yb + 0.4, zc), 0.25, "WALL")
            x, k = xn, k + 1
    gv.block(x1 - 0.3, yb, -1.9, x1, yt, 1.9, "WALL")
    gv.block(x0, yb - 0.1, -1.9, x1, yb + 0.05, 1.9, "Metal")  # yürüme yolu
    # A-çerçeve ve askı halatları
    ax, ay = -3.0, 54.0
    for zc in (-1.6, 1.6):
        beam(gv, (-LX, LH + 1.6, zc * 4.0), (ax, ay, zc), 0.7, "WALL")
        beam(gv, (LX, LH + 1.6, zc * 4.0), (ax, ay, zc), 0.7, "WALL")
        for tx in (25.0, 55.0, 79.0):
            beam(gv, (ax, ay, zc), (tx, yt, zc), 0.12, "Koyu")
        beam(gv, (ax, ay, zc), (-27.0, yt, zc), 0.12, "Koyu")
    gv.block(ax - 1.0, ay - 0.6, -2.0, ax + 1.0, ay + 0.4, 2.0, "WALL")
    # makine dairesi (karada, bomun üstünde)
    gv.block(-28.5, yt, -3.0, -15.0, yt + 3.8, 3.0, "Cerceve")
    gv.block(-28.7, yt + 3.8, -3.2, -14.8, yt + 4.0, 3.2, "TasKoyu")
    for zs in (-3.02, 3.02):
        for k in range(4):
            xw = -26.5 + k * 3.2
            gv.block(xw - 0.9, yt + 1.9, zs - 0.03, xw + 0.9, yt + 2.9, zs + 0.03, "Koyu")
    gv.block(-21.0, yt + 4.0, -1.0, -19.5, yt + 5.2, 1.0, "Metal")
    # araba, operatör kabini, halatlar ve kanca (spreader)
    tx = 37.0
    gv.block(tx - 2.2, yt, -2.4, tx + 2.2, yt + 1.2, 2.4, "Metal")
    gv.block(tx - 2.0, yb - 3.0, -1.2, tx + 0.4, yb - 0.3, 1.2, "Cerceve")
    gv.block(tx - 2.05, yb - 2.6, -1.25, tx + 0.45, yb - 1.1, 1.25, "Koyu")
    gv.block(tx - 0.8, yb - 0.3, -0.4, tx - 0.4, yb, 0.4, "Metal")
    for zc in (-1.2, 1.2):
        for xc in (tx + 0.8, tx + 1.8):
            beam(gv, (xc, yb, zc), (xc, 26.6, zc * 3.0), 0.08, "Koyu")
    gv.block(tx - 0.2, 25.6, -6.3, tx + 2.8, 26.6, 6.3, "Sari")
    gv.block(tx + 0.3, 26.6, -1.5, tx + 2.3, 27.2, 1.5, "Metal")
    # merdiven kulesi (bir bacak boyunca)
    for k in range(int(LH / 3.0)):
        y = 1.5 + k * 3.0
        gv.block(LX + 0.7, y, LZ - 0.7, LX + 2.2, y + 0.1, LZ + 0.7, "Metal")
        beam(gv, (LX + 0.7, y, LZ - 0.7), (LX + 2.2, y + 3.0, LZ + 0.7), 0.1, "Metal")
    m.update(w=2 * LX, d=2 * LZ, h=LH)
    return gv, None


def liman_fener(m):
    """Deniz feneri (32 m): kaya taban, kırmızı-beyaz bantlı gövde, galeri ve korkuluk, fener odası
    dikmeleri (ışığı oyun ayrıca çizer, merkez y = 27.6), kırmızı külah."""
    gv = Part()
    gv.cyl((0, 0, 0), 6.0, 1.6, "Beton", seg=20)
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.3
        gv.box((5.6 * math.cos(a), 0.5, 5.6 * math.sin(a)), (2.2, 1.3, 1.8), "TasKoyu", ry=a)
    for k in range(6):
        r0, r1 = 2.6 - k * 0.12, 2.6 - (k + 1) * 0.12
        gv.cyl((0, 1.6 + k * 4.0, 0), r0, 4.0, "BacaBeyaz" if k % 2 == 0 else "BacaKirmizi", seg=16, r2=r1)
    gv.block(-0.6, 1.6, 2.35, 0.6, 3.9, 2.75, "Kapi")
    gv.block(-0.9, 3.9, 2.3, 0.9, 4.1, 3.2, "TasKoyu")
    for y, a in ((9.0, 0.0), (15.0, math.pi), (21.0, 0.0)):
        r = 2.6 - (y - 1.6) / 4.0 * 0.12
        gv.box((r * math.sin(a), y, r * math.cos(a)), (0.6, 1.0, 0.3), "Koyu", ry=a)
    gv.cyl((0, 25.6, 0), 2.8, 0.5, "TasKoyu", seg=16)
    for k in range(16):
        a = 2 * math.pi * k / 16
        gv.block(2.65 * math.cos(a) - 0.04, 26.1, 2.65 * math.sin(a) - 0.04, 2.65 * math.cos(a) + 0.04, 27.1, 2.65 * math.sin(a) + 0.04, "Metal")
    gv.cyl((0, 27.05, 0), 2.7, 0.08, "Metal", seg=16)
    gv.cyl((0, 26.1, 0), 1.0, 0.6, "Koyu", seg=10)
    for k in range(8):
        a = 2 * math.pi * k / 8
        gv.block(1.45 * math.cos(a) - 0.06, 26.1, 1.45 * math.sin(a) - 0.06, 1.45 * math.cos(a) + 0.06, 29.2, 1.45 * math.sin(a) + 0.06, "Koyu")
    gv.cyl((0, 29.1, 0), 1.7, 0.3, "Koyu", seg=16)
    gv.cyl((0, 29.4, 0), 1.7, 2.6, "BacaKirmizi", seg=16, r2=0.15)
    gv.cyl((0, 31.9, 0), 0.1, 1.2, "Koyu", seg=6)
    m.update(w=12.0, d=12.0, h=32.0)
    return gv, None



def liman_gemi(m):
    """Konteyner gemisi (157 m, en 22 m). Kök su hizasında, gövdenin ortasında; baş -Z (z = -82),
    kıç +Z (z = 75). Güverte y = 5.7; ambar kapakları konteynerlerin altını y = 7.0'a kadar doldurur
    (oyun konteynerleri x = -6, 0, 6 ve z = -60 + 13 r'ye dizer). Gövdenin su üstü WALL (oyun rengi verir),
    baca ROOF (şirket rengi), yaşam mahalli beyaz ve camlı."""
    gv, ct = Part(), Part()
    DECK = 5.7
    # (z, güverte yarı eni, dip yarı eni, dip y, güverte y)
    secs = [(-82.0, 0.4, 0.2, 2.5, 8.6), (-78.0, 4.0, 1.2, -1.5, 8.4), (-72.0, 7.5, 3.5, -3.0, 8.2),
            (-66.0, 9.8, 6.5, -3.3, 8.0), (-65.2, 10.0, 6.8, -3.3, DECK), (-56.0, 10.9, 9.0, -3.3, DECK),
            (-44.0, 11.0, 9.8, -3.3, DECK), (52.0, 11.0, 9.8, -3.3, DECK), (64.0, 10.8, 8.6, -2.8, DECK),
            (71.0, 10.2, 6.0, -1.2, 6.2), (75.0, 9.4, 4.0, 1.0, 6.4)]
    rings = []
    for z, hw, hb, by, dy in secs:
        def side_x(y):  # güverteden dibe doğru daralan yan
            t = (dy - y) / max(dy - (by + 1.2), 0.1)
            return hw + (hb - hw) * min(max(t, 0.0), 1.0)
        pts = [(-hw, dy), (-side_x(1.6), 1.6), (-side_x(0.9), 0.9), (-hb, by + 1.2), (-hb * 0.8, by),
               (hb * 0.8, by), (hb, by + 1.2), (side_x(0.9), 0.9), (side_x(1.6), 1.6), (hw, dy)]
        rings.append([(x, y, z) for x, y in pts])
    band = ["WALL", "Koyu", "BacaKirmizi", "BacaKirmizi", "BacaKirmizi", "BacaKirmizi", "BacaKirmizi", "Koyu", "WALL"]
    n = len(rings[0])
    for i in range(len(rings) - 1):
        a, b = rings[i], rings[i + 1]
        for k in range(n - 1):
            gv.solid([a[k], a[k + 1], b[k + 1], b[k]], [(0, 1, 2, 3)], band[k])
        gv.solid([a[-1], a[0], b[0], b[-1]], [(0, 1, 2, 3)], "Guverte")
    gv.solid(rings[0], [tuple(range(n))], "WALL")
    gv.solid(rings[-1], [tuple(range(n - 1, -1, -1))], "WALL")
    for p0, p1 in zip(rings[:-1], rings[1:]):  # parampet (küpeşte) ve yan çizgi
        for k in (0, n - 1):
            s = -1 if k == 0 else 1
            gv.solid([(p0[k][0], p0[k][1], p0[k][2]), (p1[k][0], p1[k][1], p1[k][2]),
                      (p1[k][0], p1[k][1] + 1.0, p1[k][2]), (p0[k][0], p0[k][1] + 1.0, p0[k][2])], [(0, 1, 2, 3)], "WALL")
    # ambar kapakları ve sarı bağlama köprüleri
    for r in range(9):
        zc = -60.0 + r * 13.0
        gv.block(-10.0, DECK, zc - 6.3, 10.0, 7.0, zc + 6.3, "Metal")
        for x in (-6.0, 0.0, 6.0):
            gv.block(x - 1.4, 6.95, zc - 6.2, x + 1.4, 7.02, zc + 6.2, "TasKoyu")
        if r < 8:
            zb = zc + 6.5
            for x in (-10.4, -3.0, 3.0, 10.4):
                gv.block(x - 0.15, DECK, zb - 0.15, x + 0.15, 10.2, zb + 0.15, "Sari")
            gv.block(-10.4, 10.0, zb - 0.2, 10.4, 10.3, zb + 0.2, "Sari")
    # baş kasarası: dalgakıran, direk, ırgatlar, babalar, çapalar
    gv.block(-9.0, 8.0, -64.8, 9.0, 10.0, -64.2, "WALL")
    gv.cyl((0, 8.4, -76.0), 0.25, 9.0, "Cerceve", seg=6)
    gv.block(-0.4, 14.5, -76.4, 0.4, 15.0, -75.6, "Sari")
    for s in (-1, 1):
        gv.cyl((s * 3.0, 8.0, -70.0), 1.0, 1.2, "Koyu", seg=10, cap="Metal")
        gv.block(s * 3.0 - 0.3, 9.2, -71.2, s * 3.0 + 0.3, 9.6, -68.8, "Metal")
        for z in (-74.0, -67.5):
            gv.cyl((s * 6.5, 8.0, z), 0.35, 0.8, "Koyu", seg=8)
    for s in (-1, 1):  # çapalar (gövde yüzüne yakın)
        x = s * 4.25
        gv.block(x - 0.6, 4.6, -77.9, x + 0.6, 6.6, -77.1, "Koyu")
        gv.cyl((x, 6.6, -77.5), 0.35, 1.0, "Koyu", seg=8)
    # yaşam mahalli (kıçta): 5 kat, her katta pencere şeridi, köprü üstü ve kanatlar
    x0, x1, z0, z1 = -9.0, 9.0, 53.0, 67.0
    gv.block(x0, DECK, z0, x1, 19.7, z1, "Cerceve")
    for lvl in range(5):
        y = DECK + 1.2 + lvl * 2.8
        gv.block(x0 + 0.8, y, z0 - 0.06, x1 - 0.8, y + 1.0, z0 + 0.02, "GLASS")
        for xs in (x0, x1):
            for k in range(4):
                zz = z0 + 1.8 + k * 3.3
                gv.block(xs - 0.06 if xs < 0 else xs - 0.02, y, zz - 0.8, xs + 0.02 if xs < 0 else xs + 0.06, y + 1.0, zz + 0.8, "GLASS")
        gv.block(x0 - 0.05, y + 1.75, z0 - 0.2, x1 + 0.05, y + 1.9, z1 + 0.05, "TasKoyu")
    gv.block(-11.5, 19.7, 54.0, 11.5, 22.6, 61.0, "Cerceve")
    gv.block(-11.0, 20.6, 53.94, 11.0, 21.9, 54.0, "Koyu")
    for xs in (-11.5, 11.5):
        gv.block(xs - 0.05, 20.6, 54.5, xs + 0.05, 21.9, 60.5, "Koyu")
    gv.block(-11.7, 22.6, 53.8, 11.7, 22.85, 61.2, "TasKoyu")
    # direk, radar, antenler
    gv.block(-0.3, 22.85, 57.0, 0.3, 28.0, 57.6, "Cerceve")
    gv.block(-1.8, 26.0, 57.0, 1.8, 26.2, 57.6, "Cerceve")
    gv.block(-1.6, 28.0, 57.1, 1.6, 28.25, 57.5, "Koyu")
    gv.cyl((3.5, 22.85, 59.0), 0.8, 1.0, "Cerceve", seg=10)
    gv.cyl((3.5, 23.85, 59.0), 0.9, 0.9, "Cerceve", seg=10, r2=0.1)
    # filikalar (yanlarda, mahmuzlar üzerinde)
    for s in (-1, 1):
        xb = s * 10.2
        gv.block(xb - 1.1, 9.4, 58.0, xb + 1.1, 10.6, 64.5, "Turuncu")
        gv.block(xb - 1.0, 10.6, 58.3, xb + 1.0, 11.2, 64.2, "Cerceve")
        for z in (58.8, 63.7):
            beam(gv, (s * 9.0, 12.2, z), (xb, 11.0, z), 0.18, "Metal")
    # baca (şirket rengi) ve üstündeki is bandı
    ct.block(-2.6, 19.7, 63.0, 2.6, 27.0, 68.0, "ROOF")
    ct.block(-2.7, 23.0, 62.9, 2.7, 24.0, 68.1, "Cerceve")
    ct.block(-2.7, 27.0, 62.9, 2.7, 28.0, 68.1, "Is")
    for x in (-1.2, 1.2):
        ct.cyl((x, 28.0, 66.0), 0.45, 1.2, "Is", seg=8)
    # kıç güvertesi: babalar ve ırgatlar
    for s in (-1, 1):
        for z in (69.0, 73.0):
            gv.cyl((s * 6.5, 6.2, z), 0.35, 0.8, "Koyu", seg=8)
        gv.cyl((s * 3.0, 6.2, 71.0), 0.9, 1.1, "Koyu", seg=10, cap="Metal")
    m.update(w=22.0, d=157.0, h=DECK)
    return gv, ct



# ------------------------------------------------------------------ Merkez: kat kat ofis parçaları, kule tepesi, havuz
# Ofisler üst üste dizilen parçalardan kurulur: lobi (5 m), kat (3.6 m), tepe (korkuluk ve makine dairesi).
# Taban W x W (20 ya da 40 m), kök parçanın tabanında ve ortasında; lobinin girişi +Z'de.
# Stiller: A cam giydirme, B şerit pencere, C taş ızgara. WALL oyunun bina rengini alır.

OF_LH, OF_FH = 5.0, 3.6
SIDES = ("front", "back", "left", "right")


def of_kat(style, W):
    def fn(m):
        gv = Part()
        hw = W / 2
        nb = int(W / 5)
        y0, y1 = 0.0, OF_FH
        gv.block(-hw + 0.3, y0, -hw + 0.3, hw - 0.3, y1, hw - 0.3, "WALL" if style == "C" else "Koyu")
        for sd in SIDES:
            f = Face(gv, sd, W, W, x0=-hw + 0.3, x1=hw - 0.3, z0=-hw + 0.3, z1=hw - 0.3)
            if style == "A":
                f.box(0.0, 0.45, 0.1, W - 0.6, 0.9, 0.2, "WALL")
                f.box(0.0, 2.25, 0.02, W - 0.6, 2.7, 0.04, "GLASS")
                for k in range(nb + 1):
                    f.box(-hw + 0.3 + k * (W - 0.6) / nb, 1.8, 0.12, 0.14, 3.6, 0.24, "WALL")
            elif style == "B":
                f.box(0.0, 0.65, 0.15, W - 0.6, 1.3, 0.3, "WALL")
                f.box(0.0, 2.45, 0.02, W - 0.6, 2.3, 0.04, "GLASS")
                for k in range(1, 2 * nb):
                    f.box(-hw + 0.3 + k * (W - 0.6) / (2 * nb), 2.45, 0.05, 0.08, 2.3, 0.06, "Metal")
            else:
                for k in range(nb):
                    u = -hw + 0.3 + (k + 0.5) * (W - 0.6) / nb
                    f.box(u, 1.95, 0.01, 2.6, 2.1, 0.04, "GLASS")
                    f.box(u, 0.85, 0.08, 2.9, 0.12, 0.16, "TasKoyu")
                for k in range(nb + 1):
                    f.box(-hw + 0.3 + k * (W - 0.6) / nb, 1.8, 0.18, 0.6, 3.6, 0.36, "WALL")
                f.box(0.0, 3.5, 0.12, W - 0.6, 0.2, 0.24, "WALL")
        m.update(w=W, d=W, h=OF_FH)
        return gv, None
    return fn


def of_lobi(style, W):
    def fn(m):
        gv = Part()
        hw = W / 2
        nb = int(W / 5)
        gv.block(-hw + 0.8, 0.0, -hw + 0.8, hw - 0.8, OF_LH, hw - 0.8, "Koyu")
        gv.block(-hw + 0.3, OF_LH - 0.9, -hw + 0.3, hw - 0.3, OF_LH, hw - 0.3, "WALL")
        for sd in SIDES:
            f = Face(gv, sd, W, W, x0=-hw + 0.8, x1=hw - 0.8, z0=-hw + 0.8, z1=hw - 0.8)
            f.box(0.0, 2.05, 0.02, W - 1.6, 3.9, 0.04, "GLASS")
            f.box(0.0, 4.02, 0.06, W - 1.6, 0.12, 0.1, "Metal")
            f.box(0.0, 0.1, 0.06, W - 1.6, 0.2, 0.1, "Metal")
            for k in range(2 * nb + 1):
                f.box(-hw + 0.8 + k * (W - 1.6) / (2 * nb), 2.05, 0.07, 0.1, 3.9, 0.1, "Metal")
        for k in range(nb + 1):  # cephe kolonları (köşeler dahil)
            u = -hw + 0.5 + k * (W - 1.0) / nb
            for zz in (-hw + 0.5, hw - 0.5):
                gv.block(u - 0.3, 0.0, zz - 0.3, u + 0.3, OF_LH - 0.9, zz + 0.3, "WALL" if style != "A" else "MetalAcik")
                gv.block(zz - 0.3, 0.0, u - 0.3, zz + 0.3, OF_LH - 0.9, u + 0.3, "WALL" if style != "A" else "MetalAcik")
        # giriş (+Z): döner kapı, saçak, tabela, basamak
        z = hw - 0.8
        gv.cyl((0.0, 0.0, z + 0.2), 1.3, 2.8, "GLASS", seg=12)
        gv.cyl((0.0, 2.8, z + 0.2), 1.4, 0.3, "Metal", seg=12)
        for x in (-2.6, 2.6):
            gv.block(x - 0.9, 0.0, z + 0.04, x + 0.9, 2.5, z + 0.1, "GLASS")
            gv.block(x - 0.95, 2.5, z + 0.04, x + 0.95, 2.6, z + 0.12, "Metal")
        gv.block(-5.0, OF_LH - 1.0, z, 5.0, OF_LH - 0.75, z + 3.2, "Metal")
        gv.block(-5.0, OF_LH - 1.05, z + 3.1, 5.0, OF_LH - 0.7, z + 3.25, "Koyu")
        gv.block(-3.0, OF_LH - 0.7, hw - 0.25, 3.0, OF_LH - 0.1, hw - 0.15, "Koyu")
        gv.block(-2.7, OF_LH - 0.6, hw - 0.15, 2.7, OF_LH - 0.2, hw - 0.12, "MetalAcik")
        gv.block(-4.0, 0.0, hw - 0.3, 4.0, 0.15, hw + 1.6, "Beton")
        for x in (-3.5, 3.5):  # saksılar
            gv.block(x - 0.5, 0.0, hw + 0.2, x + 0.5, 0.6, hw + 1.2, "TasKoyu")
            gv.block(x - 0.4, 0.6, hw + 0.3, x + 0.4, 1.0, hw + 1.1, "Cim")
        m.update(w=W, d=W, h=OF_LH)
        return gv, None
    return fn


def of_tepe(style, W):
    def fn(m):
        gv, ct = Part(), Part()
        hw = W / 2
        ct.block(-hw + 0.3, 0.0, -hw + 0.3, hw - 0.3, 0.15, hw - 0.3, "Beton")
        for sd in SIDES:
            f = Face(gv, sd, W, W, x0=-hw + 0.3, x1=hw - 0.3, z0=-hw + 0.3, z1=hw - 0.3)
            f.box(0.0, 0.6, 0.12, W - 0.6, 1.2, 0.24, "WALL")
            if style == "A":
                f.box(0.0, 1.15, 0.26, W - 0.6, 0.1, 0.08, "MetalAcik")
            elif style == "C":
                f.box(0.0, 1.25, 0.3, W - 0.2, 0.2, 0.6, "TasKoyu")
        p = W * 0.2  # makine dairesi
        gv.block(-p, 0.15, -p, p, 3.4, p, "WALL")
        gv.block(-p - 0.2, 3.4, -p - 0.2, p + 0.2, 3.6, p + 0.2, "TasKoyu")
        for k in range(int(p * 2 / 0.6) - 1):
            x = -p + 0.6 + k * 0.6
            gv.block(x - 0.1, 0.8, p, x + 0.1, 2.9, p + 0.06, "Metal")
        gv.block(-0.6, 0.15, -p - 0.06, 0.6, 2.3, -p, "Metal")
        for sx, sz in ((-1, -1), (1, 1)):  # köşelerde klima
            x, z = sx * (hw - 3.0), sz * (hw - 2.6)
            gv.block(x - 1.0, 0.15, z - 0.6, x + 1.0, 1.4, z + 0.6, "MetalAcik")
            for dx in (-0.48, 0.48):
                gv.cyl((x + dx, 1.4, z), 0.4, 0.06, "Koyu", seg=10)
        gv.block(hw - 4.0, 3.6 - 3.45, -hw + 1.5, hw - 3.8, 3.6, -hw + 1.7, "Metal")  # anten direği
        m.update(w=W, d=W, h=1.2)
        return gv, ct
    return fn


def kule_tepe(m):
    """Kule tepesi (taban 24 m): geri çekilen iki kademe, cam taç, aydınlık bant, anten (28 m)."""
    gv = Part()
    gv.block(-12.0, 0.0, -12.0, 12.0, 0.6, 12.0, "WALL")
    gv.block(-8.0, 0.6, -8.0, 8.0, 12.0, 8.0, "Koyu")
    for sd in SIDES:
        f = Face(gv, sd, 16.0, 16.0)
        f.box(0.0, 6.3, 0.02, 15.4, 11.4, 0.04, "GLASS")
        for k in range(7):
            f.box(-7.5 + k * 2.5, 6.3, 0.12, 0.2, 11.4, 0.24, "WALL")
        f.box(0.0, 4.0, 0.15, 16.0, 0.3, 0.3, "WALL")
        f.box(0.0, 8.0, 0.15, 16.0, 0.3, 0.3, "WALL")
    gv.block(-8.3, 11.6, -8.3, 8.3, 12.2, 8.3, "WALL")
    gv.block(-5.0, 12.2, -5.0, 5.0, 14.5, 5.0, "WALL")
    gv.block(-5.2, 13.2, -5.2, 5.2, 13.6, 5.2, "Cerceve")
    gv.cyl((0, 14.5, 0), 1.6, 2.0, "Metal", seg=12, r2=0.9)
    gv.cyl((0, 16.5, 0), 0.5, 23.5, "MetalAcik", seg=8, r2=0.25)
    for y in (20.0, 26.0, 32.0):
        gv.cyl((0, y, 0), 0.9, 0.2, "Metal", seg=8)
    m.update(w=24.0, d=24.0, h=12.0)
    return gv, None


def meydan_havuz(m):
    """Meydan havuzu: yarıçap 7.5 m taş havza ve oturma pervazı, iki kademeli çanak, heykel sütun.
    Su yüzeyi (y = 0.72, yarıçap 7) ve fıskiye oyunda ayrıca çizilir."""
    gv = Part()
    gv.cyl((0, 0, 0), 8.6, 0.12, "TasKoyu", seg=24)
    for k in range(24):  # havza duvarı: dilimler
        a0, a1 = 2 * math.pi * k / 24, 2 * math.pi * (k + 1) / 24
        vs = []
        for r in (7.0, 7.6):
            for a in (a0, a1):
                for y in (0.0, 0.8):
                    vs.append((r * math.cos(a), y, r * math.sin(a)))
        gv.solid(vs, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (1, 5, 7, 3), (0, 2, 6, 4)], "Tas")
    gv.cyl((0, 0.8, 0), 7.75, 0.14, "Beton", seg=24)
    gv.cyl((0, 0.0, 0), 7.0, 0.62, "TasKoyu", seg=24)
    gv.cyl((0, 0.6, 0), 1.3, 0.5, "Tas", seg=12)
    gv.cyl((0, 1.1, 0), 0.9, 1.0, "Beton", seg=12, r2=0.7)
    gv.cyl((0, 2.1, 0), 0.6, 0.3, "Tas", seg=12, r2=3.2)
    gv.cyl((0, 2.4, 0), 3.2, 0.15, "Tas", seg=16)
    gv.cyl((0, 2.55, 0), 0.6, 0.85, "Beton", seg=12, r2=0.45)
    gv.cyl((0, 3.4, 0), 0.45, 0.25, "Tas", seg=12, r2=2.2)
    gv.cyl((0, 3.65, 0), 2.2, 0.12, "Tas", seg=16)
    for k in range(8):  # alt havzada küçük fıskiye başlıkları
        a = 2 * math.pi * k / 8
        gv.cyl((5.6 * math.cos(a), 0.6, 5.6 * math.sin(a)), 0.25, 0.35, "MetalAcik", seg=6)
    m.update(w=17.2, d=17.2, h=3.8)
    return gv, None



def arch_window(f, u, y, w, h, frame="Tas"):
    """Kemerli pencere: dikdörtgen cam, üstünde üç parçalı taş kemer ve kilit taşı."""
    f.box(u, y + h / 2, 0.03, w + 0.2, h + 0.1, 0.06, frame)
    f.box(u, y + h / 2, 0.05, w, h, 0.06, "GLASS")
    f.box(u, y + h + 0.12, 0.08, w + 0.5, 0.22, 0.14, frame)
    for s in (-1, 1):
        f.box(u + s * (w / 2 + 0.05), y + h + 0.32, 0.08, 0.35, 0.22, 0.14, frame)
    f.box(u, y + h + 0.42, 0.1, 0.3, 0.42, 0.16, "TasKoyu")
    f.box(u, y - 0.08, 0.09, w + 0.36, 0.08, 0.18, "Tas")


def cs_5(m):
    """Geleneksel ev: taş zemin kat dükkân, üstte ahşap kirişli, öne taşan çıkma kat."""
    gv, ct = Part(), Part()
    H = 7.6
    walls(gv, -CW / 2, -CD / 2, CW / 2, CD / 2, 0, 3.6)
    walls(gv, -CW / 2, -CD / 2, CW / 2, CD / 2 + 0.7, 3.6, H)
    f = Face(gv, "front", CW, CD)
    f.box(0, 1.8, 0.03, CW, 3.6, 0.08, "Tas")
    for k in range(5):
        f.box(0, 0.4 + k * 0.7, 0.08, CW, 0.04, 0.03, "TasKoyu")
    shopfront(gv, f, "TabelaMavi")
    cz = CD / 2 + 0.7
    for x in (-3.4, -1.2, 1.2, 3.4):  # çıkmayı taşıyan eğik payandalar
        beam(gv, (x, 2.6, CD / 2), (x, 3.55, cz - 0.05), 0.16, "AhsapKoyu")
    gv.block(-CW / 2, 3.5, CD / 2, CW / 2, 3.7, cz + 0.05, "AhsapKoyu")
    fc = Face(gv, "front", CW, 0.0, z1=cz)
    for x in (-3.9, -1.3, 1.3, 3.9):  # çatkı dikmeleri
        fc.box(x, (3.7 + H) / 2, 0.04, 0.16, H - 3.7, 0.08, "AhsapKoyu")
    fc.box(0, 5.6, 0.04, CW, 0.14, 0.08, "AhsapKoyu")
    for x in (-2.6, 2.6):  # çatkı payandaları
        beam(gv, (x - 1.2, 3.75, cz + 0.04), (x + 1.2, 5.55, cz + 0.04), 0.1, "AhsapKoyu")
    for u in (-2.6, 0.0, 2.6):
        fc.window(u, 5.75, 0.9, 1.4, None, frame="Ahsap", sill=False)
    for u in (-2.6, 2.6):
        fc.window(u, 4.05, 0.9, 1.1, "PanjurKahve", frame="Ahsap", sill=False)
    cornice(gv, H - 0.45, d=CD + 1.4)
    fb = Face(gv, "back", CW, CD)
    for y in (1.0, 4.6):
        for u in (-2.0, 2.0):
            fb.window(u, y, 1.1, 1.3)
    roof_slabs(ct, -CW / 2, CW / 2, -CD / 2, CD / 2 + 0.7, H, 2.5, 0.7)
    gable_x(ct, -CW / 2 + 0.05, -CD / 2, CD / 2 + 0.7, H, 2.5, color="TasKoyu", t=0.1)
    gable_x(ct, CW / 2 - 0.05, -CD / 2, CD / 2 + 0.7, H, 2.5, color="TasKoyu", t=0.1)
    ct.block(-2.4, H + 0.6, -2.6, -1.7, H + 3.1, -1.9, "Tugla")
    m.update(w=CW, d=CD, h=H)
    return gv, ct


def cs_6(m):
    """Revaklı han: zemin katta üç taş kemerli revak ve geride dükkânlar, üstte ikiz pencereler."""
    gv, ct = Part(), Part()
    H = 8.4
    walls(gv, -CW / 2, -CD / 2, CW / 2, CD / 2 - 1.6, 0, 4.0)
    walls(gv, -CW / 2, -CD / 2, CW / 2, CD / 2, 4.0, H)
    z = CD / 2
    gv.block(-CW / 2, 3.6, z - 1.6, CW / 2, 4.0, z, "Tas")  # revak tavanı
    for k in range(4):  # ayaklar
        x = -CW / 2 + 0.3 + k * (CW - 0.6) / 3
        gv.block(x - 0.3, 0.0, z - 0.6, x + 0.3, 3.6, z, "Tas")
        gv.block(x - 0.4, 0.0, z - 0.7, x + 0.4, 0.3, z + 0.1, "TasKoyu")
    for k in range(3):  # kemerler: basamaklı taş dilimler
        xc = -CW / 2 + 0.3 + (k + 0.5) * (CW - 0.6) / 3
        span = (CW - 0.6) / 3 - 0.6
        for j in range(6):
            a0 = math.pi * j / 6
            a1 = math.pi * (j + 1) / 6
            r = span / 2
            xa, ya = xc - r * math.cos(a0), 2.6 + r * math.sin(a0)
            xb, yb = xc - r * math.cos(a1), 2.6 + r * math.sin(a1)
            gv.solid([(xa, ya, z - 0.6), (xb, yb, z - 0.6), (xb, 3.6, z - 0.6), (xa, 3.6, z - 0.6),
                      (xa, ya, z), (xb, yb, z), (xb, 3.6, z), (xa, 3.6, z)],
                     [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)],
                     "Tas" if j % 2 == 0 else "TasKoyu")
    fi = Face(gv, "front", CW, CD, z1=z - 1.6)
    for u in (-2.5, 0.0, 2.5):
        fi.box(u, 1.3, 0.03, 1.8, 2.4, 0.06, "Koyu")
        fi.box(u, 1.4, 0.05, 1.6, 2.1, 0.06, "GLASS")
        fi.box(u, 2.85, 0.06, 1.9, 0.4, 0.08, "TabelaYesil" if u else "TabelaKirmizi")
    f = Face(gv, "front", CW, CD)
    f.box(0, 4.2, 0.1, CW, 0.3, 0.2, "Tas")
    for u in (-2.6, 2.6):
        for d in (-0.45, 0.45):
            arch_window(f, u + d, 5.0, 0.7, 1.7)
    f.box(0.0, 6.0, 0.05, 0.9, 1.2, 0.08, "Tas")
    cornice(gv, H - 0.45)
    fb = Face(gv, "back", CW, CD)
    for y in (1.0, 5.0):
        for u in (-2.0, 2.0):
            fb.window(u, y, 1.1, 1.3)
    carsi_roof(ct, H, 2.2)
    m.update(w=CW, d=CD, h=H)
    return gv, ct


def cs_7(m):
    """Üç katlı kemer pencereli bina: rustik taş zemin kat, katlarda kemerli pencereler, saçak silmesi."""
    gv, ct = Part(), Part()
    H = 11.0
    walls(gv, -CW / 2, -CD / 2, CW / 2, CD / 2, 0, H)
    f = Face(gv, "front", CW, CD)
    for k in range(6):  # rustik zemin kat: dönüşümlü taş sıraları
        f.box(0, 0.3 + k * 0.6, 0.05 + 0.03 * (k % 2), CW, 0.54, 0.1, "Tas" if k % 2 == 0 else "TasKoyu")
    shopfront(gv, f, "Mor")
    for fl, y in enumerate((4.6, 7.8)):
        f.box(0, y - 0.45, 0.08, CW, 0.18, 0.16, "Tas")
        for u in (-2.4, 0.0, 2.4):
            arch_window(f, u, y, 1.0, 1.8)
            if fl == 0:
                f.box(u, y - 0.2, 0.35, 1.3, 0.08, 0.6, "Tas")
                f.box(u, y + 0.25, 0.62, 1.3, 0.04, 0.04, "Koyu")
                for d in (-0.6, -0.2, 0.2, 0.6):
                    f.box(u + d, y + 0.05, 0.62, 0.03, 0.45, 0.03, "Koyu")
    for s in (-1, 1):
        f.box(s * (CW / 2 - 0.25), 7.2, 0.07, 0.5, 7.6, 0.14, "Tas")
    gv.block(-CW / 2, H - 0.9, CD / 2 - 0.1, CW / 2, H - 0.45, CD / 2 + 0.2, "Tas")
    for k in range(10):
        gv.block(-CW / 2 + 0.3 + k * 0.82, H - 0.9, CD / 2 + 0.2, -CW / 2 + 0.55 + k * 0.82, H - 0.6, CD / 2 + 0.45, "Tas")
    cornice(gv, H - 0.45)
    fb = Face(gv, "back", CW, CD)
    for y in (1.0, 4.6, 7.8):
        for u in (-2.0, 2.0):
            fb.window(u, y, 1.1, 1.3)
    carsi_roof(ct, H, 2.4)
    ct.block(-2.6, H + 0.7, -2.8, -1.9, H + 3.2, -2.1, "Tugla")
    m.update(w=CW, d=CD, h=H)
    return gv, ct


def cs_8(m):
    """Kafe: geniş vitrin, çizgili tente, üst katlarda Fransız balkonlu uzun pencereler."""
    gv, ct = Part(), Part()
    H = 9.8
    walls(gv, -CW / 2, -CD / 2, CW / 2, CD / 2, 0, H)
    f = Face(gv, "front", CW, CD)
    f.box(0, 0.25, 0.04, CW, 0.5, 0.08, "TasKoyu")
    f.box(0, 1.75, 0.03, CW - 0.6, 2.6, 0.06, "AhsapKoyu")
    f.box(-1.0, 1.85, 0.05, 5.0, 2.3, 0.06, "GLASS")
    for u in (-2.6, -1.0, 0.6):
        f.box(u, 1.85, 0.09, 0.08, 2.3, 0.04, "AhsapKoyu")
    f.door(2.7, w=1.1, h=2.5, color="AhsapKoyu", step=False)
    f.box(0, 3.35, 0.1, CW - 0.4, 0.5, 0.16, "AhsapKoyu")
    for k in range(4):
        f.box(-1.8 + k * 1.2, 3.35, 0.19, 0.7, 0.3, 0.03, "Altin")
    z = CD / 2
    for k in range(8):  # çizgili tente: 8 şerit, dışa eğik
        x0 = -CW / 2 + 0.2 + k * (CW - 0.4) / 8
        x1 = x0 + (CW - 0.4) / 8
        vs = [(x0, 3.0, z), (x1, 3.0, z), (x1, 2.45, z + 1.7), (x0, 2.45, z + 1.7)]
        vs += [(a, b + 0.06, c) for (a, b, c) in vs]
        gv.solid(vs, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)],
                 "BacaKirmizi" if k % 2 == 0 else "Cerceve")
    gv.block(-CW / 2 + 0.2, 2.15, z + 1.62, CW / 2 - 0.2, 2.5, z + 1.72, "BacaKirmizi")
    for y in (4.2, 7.0):
        for u in (-2.4, 0.0, 2.4):
            f.box(u, y + 1.0, 0.03, 1.1, 2.1, 0.06, "Cerceve")
            f.box(u, y + 1.0, 0.05, 0.9, 1.95, 0.06, "GLASS")
            f.box(u, y + 1.0, 0.08, 0.05, 1.95, 0.03, "Cerceve")
            f.box(u, y + 0.5, 0.2, 1.1, 0.05, 0.05, "Koyu")
            f.box(u, y + 0.05, 0.12, 1.2, 0.1, 0.24, "Tas")
            for d in (-0.4, -0.13, 0.13, 0.4):
                f.box(u + d, y + 0.28, 0.2, 0.03, 0.45, 0.03, "Koyu")
            f.box(u, y + 2.2, 0.08, 1.3, 0.16, 0.12, "Tas")
    cornice(gv, H - 0.45)
    fb = Face(gv, "back", CW, CD)
    for y in (1.0, 4.2, 7.0):
        for u in (-2.0, 2.0):
            fb.window(u, y, 1.1, 1.3)
    carsi_roof(ct, H, 2.2)
    m.update(w=CW, d=CD, h=H)
    return gv, ct


def carsi_tezgah(m):
    """Tezgâh (en 5 m): cephe z=0, dışarı +Z. Ahşap gövde, eğik kasalarda meyve-sebze, dikmeler,
    çizgili tente (cati düğümü: oyun tentenin rengini verir, beyaz şeritler sabit)."""
    gv, ct = Part(), Part()
    W = 5.0
    gv.block(-W / 2, 0.0, 0.05, W / 2, 0.9, 1.25, "Ahsap")
    gv.block(-W / 2 - 0.05, 0.9, 0.0, W / 2 + 0.05, 1.0, 1.3, "AhsapKoyu")
    for k in range(6):
        gv.block(-W / 2 + 0.1 + k * (W - 0.2) / 5 - 0.03, 0.1, 1.25, -W / 2 + 0.1 + k * (W - 0.2) / 5 + 0.03, 0.85, 1.28, "AhsapKoyu")
    goods = ("BacaKirmizi", "Turuncu", "Sari", "TabelaYesil", "Mor", "Cim")
    n = 5
    for k in range(n):
        x = -W / 2 + 0.5 + k * (W - 1.0) / (n - 1)
        gv.box((x, 1.12, 0.65), (0.85, 0.25, 0.9), "Ahsap", rx=-0.15)
        gv.box((x, 1.27, 0.65), (0.72, 0.12, 0.78), goods[k % len(goods)], rx=-0.15)
        for d in (-0.18, 0.18):
            gv.box((x + d, 1.36, 0.6 + d), (0.2, 0.14, 0.2), goods[(k + 2) % len(goods)], rx=-0.15)
    for x in (-W / 2 - 0.05, W / 2 + 0.05):
        gv.block(x - 0.05, 0.0, 1.85, x + 0.05, 2.3, 1.95, "AhsapKoyu")
    gv.block(-W / 2, 0.0, -0.05, W / 2, 0.05, 0.0, "AhsapKoyu")
    for k in range(10):  # tente: rengi oyundan, dönüşümlü şeritler beyaz
        x0 = -W / 2 - 0.15 + k * (W + 0.3) / 10
        x1 = x0 + (W + 0.3) / 10
        vs = [(x0, 2.75, 0.0), (x1, 2.75, 0.0), (x1, 2.3, 2.0), (x0, 2.3, 2.0)]
        vs += [(a, b + 0.06, c) for (a, b, c) in vs]
        ct.solid(vs, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)],
                 "ROOF" if k % 2 == 0 else "Cerceve")
    ct.block(-W / 2 - 0.15, 2.0, 1.97, W / 2 + 0.15, 2.36, 2.03, "ROOF")
    m.update(w=W, d=2.0, h=2.8)
    return gv, ct


def saat_kulesi(m):
    """Saat kulesi (34 m): basamaklı taş kaide, köşe plasterli gövde, kör kemerler ve mazgal pencereler,
    dört yüzde saat (12.15), korkuluklu şerefe, kemerli köşk, kurşun külah ve alem.
    Gövde WALL (taş rengi), külah ROOF."""
    gv, ct = Part(), Part()
    gv.block(-3.5, 0.0, -3.5, 3.5, 0.5, 3.5, "TasKoyu")
    gv.block(-3.2, 0.5, -3.2, 3.2, 2.0, 3.2, "WALL")
    gv.block(-3.3, 1.9, -3.3, 3.3, 2.15, 3.3, "Tas")
    gv.block(-2.5, 2.0, -2.5, 2.5, 24.0, 2.5, "WALL")
    for sx in (-1, 1):  # köşe plasterleri
        for sz in (-1, 1):
            gv.block(sx * 2.5 - 0.35, 2.0, sz * 2.5 - 0.35, sx * 2.5 + 0.35, 24.0, sz * 2.5 + 0.35, "Tas")
    for y in (8.0, 16.0):
        gv.block(-2.65, y, -2.65, 2.65, y + 0.3, 2.65, "Tas")
    for sd in SIDES:
        f = Face(gv, sd, 5.0, 5.0)
        f.box(0.0, 2.0 + 1.2, 0.05, 1.4, 2.4, 0.1, "Kapi" if sd == "front" else "WALL")
        f.box(0.0, 4.6, 0.08, 1.8, 0.35, 0.14, "Tas")
        for y in (10.0, 13.0):  # mazgal pencereler
            f.box(0.0, y, 0.03, 0.4, 1.4, 0.06, "Koyu")
            f.box(0.0, y + 0.8, 0.05, 0.6, 0.2, 0.08, "Tas")
        f.box(0.0, 6.0, -0.0, 2.6, 3.0, 0.04, "TasKoyu")  # kör kemer
        f.box(0.0, 7.6, 0.03, 3.0, 0.3, 0.1, "Tas")
        f.box(0.0, 19.9, 0.03, 3.4, 3.4, 0.08, "Tas")  # saat çerçevesi
        # saat: kadran, 12 çentik, akrep (12) ve yelkovan (3)
        f.box(0.0, 19.9, 0.08, 2.9, 2.9, 0.04, "Cerceve")
        for k in range(12):
            a = 2 * math.pi * k / 12
            sz = (0.12, 0.34) if k % 3 == 0 else (0.08, 0.2)
            f.box(1.15 * math.sin(a), 19.9 + 1.15 * math.cos(a), 0.11, sz[0], sz[1], 0.02, "Koyu")
        f.box(0.0, 20.3, 0.13, 0.16, 0.85, 0.02, "Koyu")
        f.box(0.5, 19.9, 0.14, 1.05, 0.1, 0.02, "Koyu")
        f.box(0.0, 19.9, 0.15, 0.2, 0.2, 0.02, "Altin")
    # şerefe: taşan döşeme, konsollar, korkuluk
    gv.block(-3.2, 24.0, -3.2, 3.2, 24.4, 3.2, "Tas")
    for sd in SIDES:
        f = Face(gv, sd, 5.0, 5.0)
        for u in (-1.6, 0.0, 1.6):
            f.box(u, 23.6, 0.35, 0.3, 0.8, 0.7, "Tas")
    for sd in SIDES:
        f = Face(gv, sd, 6.4, 6.4)
        f.box(0.0, 25.3, -0.06, 6.4, 0.12, 0.12, "Koyu")
        for k in range(15):
            f.box(-3.0 + k * 6.0 / 14, 24.85, -0.06, 0.06, 0.9, 0.06, "Koyu")
    # köşk: dört yüzü kemerli açıklık
    gv.block(-1.9, 24.4, -1.9, 1.9, 27.6, 1.9, "Koyu")
    for sx in (-1, 1):
        for sz in (-1, 1):
            gv.block(sx * 1.9 - 0.3, 24.4, sz * 1.9 - 0.3, sx * 1.9 + 0.3, 27.6, sz * 1.9 + 0.3, "WALL")
    for sd in SIDES:
        f = Face(gv, sd, 3.8, 3.8)
        f.box(0.0, 27.1, 0.02, 3.2, 1.0, 0.12, "WALL")
        f.box(0.0, 26.55, 0.06, 0.5, 0.3, 0.12, "Tas")
    gv.block(-2.2, 27.6, -2.2, 2.2, 28.0, 2.2, "Tas")
    # külah ve alem
    ct.solid([(-2.1, 28.0, -2.1), (2.1, 28.0, -2.1), (2.1, 28.0, 2.1), (-2.1, 28.0, 2.1), (0.0, 33.0, 0.0)],
             [(0, 1, 2, 3), (0, 4, 1), (1, 4, 2), (2, 4, 3), (3, 4, 0)], "ROOF")
    gv.cyl((0, 32.8, 0), 0.08, 1.4, "Altin", seg=6)
    gv.cyl((0, 33.3, 0), 0.2, 0.25, "Altin", seg=8)
    gv.cyl((0, 33.8, 0), 0.14, 0.2, "Altin", seg=8)
    m.update(w=7.0, d=7.0, h=24.0)
    return gv, ct



# ------------------------------------------------------------------ Yeşiltepe: yeni evler, çitler, gölet, bank

BOX_FACES = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]


def hip_roof(ct, x0, x1, z0, z1, y, rh, ov, color="ROOF"):
    """Kırma çatı: dört eğimli yüz, mahya X boyunca; saçaklar ov kadar taşar."""
    x0, x1, z0, z1 = x0 - ov, x1 + ov, z0 - ov, z1 + ov
    half = (z1 - z0) / 2
    zm = (z0 + z1) / 2
    k = rh / ((z1 - z0) / 2 - ov) if half > ov else rh / half
    top = y + half * k - ov * k
    xa, xb = x0 + half, x1 - half
    if xa > xb:
        xa = xb = (x0 + x1) / 2
    y0 = y - ov * k
    vs = [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), (xa, top, zm), (xb, top, zm)]
    ct.solid(vs, [(3, 2, 1, 0), (0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5), (3, 0, 4)], color)
    ct.block(x0, y0 - 0.15, z0, x1, y0, z1, "Cerceve")


def ev_5(m):
    """Tek katlı kırma çatılı bungalov: öne çıkan cumba penceresi, sütunlu giriş sundurması."""
    gv, ct = Part(), Part()
    W, D, H = 11.0, 8.6, 3.3
    walls(gv, -W / 2, -D / 2, W / 2, D / 2, 0, H)
    plinth(gv, -W / 2, -D / 2, W / 2, D / 2, 0.5)
    f = Face(gv, "front", W, D)
    f.door(2.2, color="PanjurMavi")
    f.window(4.2, 0.9, 1.0, 1.4, "PanjurMavi")
    z = D / 2
    gv.block(-4.6, 0.0, z, -1.0, 0.5, z + 0.9, "Tas")  # cumba
    gv.block(-4.5, 0.5, z, -1.1, 2.6, z + 0.8, "WALL")
    fc = Face(gv, "front", 3.4, 0.0, x0=-4.5, x1=-1.1, z1=z + 0.8)
    for u in (-1.1, 0.0, 1.1):
        fc.window(u, 0.95, 0.8, 1.4, None, sill=False)
    gv.block(-4.7, 2.6, z - 0.1, -0.9, 2.8, z + 1.0, "Cerceve")
    gv.block(1.0, 0.0, z, 3.4, 0.25, z + 1.6, "Beton")  # sundurma
    for x in (1.15, 3.25):
        gv.block(x - 0.12, 0.25, z + 1.35, x + 0.12, H - 0.2, z + 1.59, "Cerceve")
    gv.block(0.9, H - 0.3, z, 3.5, H - 0.1, z + 1.7, "Cerceve")
    for side in ("left", "right"):
        fs = Face(gv, side, W, D)
        for u in (-1.8, 1.8):
            fs.window(u, 0.9, 1.1, 1.3)
    fb = Face(gv, "back", W, D)
    for u in (-3.5, 0.0, 3.5):
        fb.window(u, 0.9, 1.3, 1.3)
    hip_roof(ct, -W / 2, W / 2, -D / 2, D / 2, H, 2.4, 0.6)
    ct.block(2.6, H + 1.0, -1.6, 3.3, H + 3.2, -0.9, "Tugla")
    m.update(w=W, d=D, h=H)
    return gv, ct


def ev_6(m):
    """İki katlı L planlı ev: sokağa kalkanını veren öne çıkık kanat ve kanatta balkon."""
    gv, ct = Part(), Part()
    W, D, H = 10.0, 9.0, 5.8
    zb = D / 2 - 2.5  # ana gövdenin ön yüzü
    walls(gv, -W / 2, -D / 2, W / 2, zb, 0, H)
    walls(gv, 0.6, zb, W / 2, D / 2, 0, H)  # kanat (sağda, öne çıkık)
    plinth(gv, -W / 2, -D / 2, W / 2, zb, 0.45)
    plinth(gv, 0.6, zb, W / 2, D / 2, 0.45)
    gv.block(-W / 2 - 0.05, 2.9, -D / 2 - 0.05, W / 2 + 0.05, 3.05, zb + 0.05, "Cerceve")
    fa = Face(gv, "front", W, D, x1=0.6, z1=zb)  # u, cephenin ortasına (x = -2.2) göre
    fa.door(0.9, color="Kapi")
    fa.window(-1.4, 0.9, 1.2, 1.4, "PanjurKahve")
    for u in (-1.4, 0.9):
        fa.window(u, 3.6, 1.2, 1.3, "PanjurKahve")
    gv.block(-4.6, 2.35, zb, 0.6, 2.5, zb + 1.3, "Cerceve")  # giriş saçağı
    fk = Face(gv, "front", W, D, x0=0.6, x1=W / 2, z0=zb, z1=D / 2)
    fk.window(0.0, 0.9, 2.2, 1.5, None)
    fk.box(0.0, 4.4, 0.03, 1.4, 2.2, 0.06, "Cerceve")
    fk.box(0.0, 4.4, 0.05, 1.2, 2.05, 0.06, "GLASS")
    gv.block(1.4, 3.3, D / 2, W / 2 - 0.8, 3.45, D / 2 + 1.0, "Beton")  # balkon
    gv.block(1.4, 4.3, D / 2 + 0.95, W / 2 - 0.8, 4.38, D / 2 + 1.0, "Cerceve")
    for k in range(10):
        x = 1.45 + k * (W / 2 - 0.8 - 1.5) / 9
        gv.block(x, 3.45, D / 2 + 0.95, x + 0.05, 4.3, D / 2 + 1.0, "Cerceve")
    for side in ("left", "right", "back"):
        fs = Face(gv, side, W, D)
        us = (-1.8, 1.8) if side != "back" else (-3.0, 0.0, 3.0)
        for u in us:
            fs.window(u, 0.9, 1.1, 1.3)
            fs.window(u, 3.6, 1.1, 1.2)
    gable_x(gv, -W / 2 + 0.1, -D / 2, zb, H, 2.3)
    roof_slabs(ct, -W / 2, 0.6, -D / 2, zb, H, 2.3, 0.5)
    roof_slabs_z(ct, 0.6, W / 2, -D / 2, D / 2, H, 2.3, 0.5)
    gable_z(gv, D / 2 - 0.1, 0.6, W / 2, H, 2.3)
    gable_z(gv, -D / 2 + 0.1, 0.6, W / 2, H, 2.3)
    ct.block(-3.0, H + 0.6, -2.4, -2.3, H + 3.2, -1.7, "Tugla")
    m.update(w=W, d=D, h=H)
    return gv, ct


def ev_7(m):
    """Şale: sokağa bakan dik kalkan, ahşap kaplama, kalkanda üçgen cam, ahşap korkuluklu balkon."""
    gv, ct = Part(), Part()
    W, D, H, RH = 9.0, 10.0, 3.2, 4.6
    walls(gv, -W / 2, -D / 2, W / 2, D / 2, 0, H)
    plinth(gv, -W / 2, -D / 2, W / 2, D / 2, 0.9)
    f = Face(gv, "front", W, D)
    for k in range(1, 7):  # yatay ahşap kaplama çizgileri
        f.box(0, 0.9 + k * 0.38, 0.03, W, 0.05, 0.04, "AhsapKoyu")
    f.door(-2.4, color="AhsapKoyu")
    f.box(1.2, 1.7, 0.03, 4.4, 2.3, 0.06, "AhsapKoyu")
    f.box(1.2, 1.7, 0.05, 4.2, 2.1, 0.06, "GLASS")
    for u in (0.1, 1.2, 2.3):
        f.box(u, 1.7, 0.09, 0.07, 2.1, 0.04, "AhsapKoyu")
    zf = D / 2
    gable_z(gv, zf - 0.1, -W / 2, W / 2, H, RH)
    gv.solid([(-2.6, H + 0.3, zf + 0.02), (2.6, H + 0.3, zf + 0.02), (0.0, H + RH - 0.7, zf + 0.02),
              (-2.6, H + 0.3, zf + 0.08), (2.6, H + 0.3, zf + 0.08), (0.0, H + RH - 0.7, zf + 0.08)],
             [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "GLASS")
    beam(gv, (-2.7, H + 0.25, zf + 0.12), (0.0, H + RH - 0.6, zf + 0.12), 0.14, "AhsapKoyu")
    beam(gv, (2.7, H + 0.25, zf + 0.12), (0.0, H + RH - 0.6, zf + 0.12), 0.14, "AhsapKoyu")
    gv.block(-0.06, H + 0.3, zf + 0.05, 0.06, H + RH - 0.7, zf + 0.14, "AhsapKoyu")
    gv.block(-W / 2, H - 0.1, zf, W / 2, H + 0.1, zf + 1.3, "Ahsap")  # balkon
    gv.block(-W / 2, H + 1.0, zf + 1.22, W / 2, H + 1.1, zf + 1.3, "AhsapKoyu")
    for k in range(19):
        x = -W / 2 + 0.1 + k * (W - 0.2) / 18
        gv.block(x - 0.04, H + 0.1, zf + 1.22, x + 0.04, H + 1.0, zf + 1.3, "Ahsap")
    for x in (-W / 2 + 0.2, W / 2 - 0.2):
        beam(gv, (x, H - 1.2, zf), (x, H - 0.12, zf + 1.2), 0.15, "AhsapKoyu")
    gable_z(gv, -D / 2 + 0.1, -W / 2, W / 2, H, RH)
    for side in ("left", "right"):
        fs = Face(gv, side, W, D)
        for u in (-2.5, 2.5):
            fs.window(u, 1.2, 1.0, 1.2, "PanjurKahve", frame="Ahsap")
    fb = Face(gv, "back", W, D)
    for u in (-2.0, 2.0):
        fb.window(u, 1.2, 1.0, 1.2, frame="Ahsap")
    roof_slabs_z(ct, -W / 2, W / 2, -D / 2, D / 2, H, RH, 0.8)
    ct.block(2.0, H + 1.8, -2.5, 2.7, H + RH + 0.8, -1.8, "Tas")
    m.update(w=W, d=D, h=H)
    return gv, ct


def ev_8(m):
    """Bir buçuk katlı taş ev: taş köşe dişleri, beşik çatıda iki çatı penceresi, kemerli kapı."""
    gv, ct = Part(), Part()
    W, D, H, RH = 10.0, 8.4, 3.8, 3.4
    walls(gv, -W / 2, -D / 2, W / 2, D / 2, 0, H)
    plinth(gv, -W / 2, -D / 2, W / 2, D / 2, 0.6, "TasKoyu")
    for sx in (-1, 1):  # köşe dişleri
        for sz in (-1, 1):
            for k in range(6):
                y = 0.6 + k * 0.55
                ln = 0.7 if k % 2 == 0 else 0.45
                x0 = sx * W / 2
                z0 = sz * D / 2
                gv.block(min(x0, x0 - sx * ln) - 0.03 * (sx < 0), y, min(z0, z0 - sz * 0.3) - 0.03 * (sz < 0),
                         max(x0, x0 - sx * ln) + 0.03 * (sx > 0), y + 0.45, max(z0, z0 - sz * 0.3) + 0.03 * (sz > 0), "Tas")
    f = Face(gv, "front", W, D)
    f.door(0.0, w=1.2, h=2.3, color="AhsapKoyu")
    f.box(0.0, 2.55, 0.08, 1.8, 0.3, 0.14, "Tas")
    f.box(0.0, 2.75, 0.1, 0.4, 0.3, 0.16, "TasKoyu")
    for u in (-3.2, 3.2):
        f.window(u, 1.0, 1.2, 1.5, "PanjurYesil")
    for side in ("left", "right"):
        fs = Face(gv, side, W, D)
        fs.window(0.0, 1.0, 1.0, 1.3)
        fs.window(0.0, H + 0.4, 0.8, 1.0)  # kalkan penceresi
    fb = Face(gv, "back", W, D)
    for u in (-3.0, 0.0, 3.0):
        fb.window(u, 1.0, 1.1, 1.3)
    gable_x(gv, -W / 2 + 0.1, -D / 2, D / 2, H, RH)
    gable_x(gv, W / 2 - 0.1, -D / 2, D / 2, H, RH)
    roof_slabs(ct, -W / 2, W / 2, -D / 2, D / 2, H, RH, 0.5)
    k = RH / (D / 2)
    for xc in (-2.6, 2.6):  # çatı pencereleri: küçük kalkanlı kutu
        zf = D / 2 - 1.2
        yb = H + (D / 2 - zf) * k
        gv.block(xc - 0.8, yb - 0.4, zf - 1.4, xc + 0.8, yb + 1.3, zf, "WALL")
        gv.block(xc - 0.55, yb + 0.05, zf - 0.02, xc + 0.55, yb + 1.05, zf + 0.04, "Cerceve")
        gv.block(xc - 0.45, yb + 0.12, zf + 0.02, xc + 0.45, yb + 0.98, zf + 0.06, "GLASS")
        roof_slabs_z(ct, xc - 0.8, xc + 0.8, zf - 1.6, zf + 0.25, yb + 1.3, 0.7, 0.12)
    ct.block(-3.6, H + 1.0, -2.4, -2.8, H + RH + 0.9, -1.6, "Tas")
    ct.block(-3.7, H + RH + 0.9, -2.5, -2.7, H + RH + 1.1, -1.5, "TasKoyu")
    m.update(w=W, d=D, h=H)
    return gv, ct


def cit_cali(m):
    """Budanmış çalı çit: 4 m (x), 0.7 m kalın, 1 m yüksek; tümsekli üst."""
    gv = Part()
    gv.block(-2.0, 0.0, -0.35, 2.0, 0.85, 0.35, "Cali")
    for k in range(4):
        x = -1.5 + k
        gv.box((x, 0.88, 0.0), (1.05, 0.28, 0.66), "CaliAcik" if k % 2 else "Cali", ry=0.2 * (k % 2 - 0.5))
    for s in (-1, 1):
        for k in range(3):
            gv.box((-1.3 + k * 1.3, 0.45, s * 0.33), (0.9, 0.6, 0.12), "CaliAcik")
    m.update(w=4.0, d=0.7, h=1.0)
    return gv, None


def cit_ahsap(m):
    """Ahşap çit: 4 m (x), iki kuşak ve sivri uçlu dokuz tahta; rengi oyundan (WALL)."""
    gv = Part()
    for y in (0.3, 0.75):
        gv.block(-2.0, y, -0.03, 2.0, y + 0.1, 0.03, "WALL")
    for k in range(9):
        x = -2.0 + 0.22 + k * (4.0 - 0.44) / 8
        gv.block(x - 0.06, 0.05, 0.03, x + 0.06, 0.95, 0.07, "WALL")
        gv.solid([(x - 0.06, 0.95, 0.03), (x + 0.06, 0.95, 0.03), (x, 1.07, 0.03),
                  (x - 0.06, 0.95, 0.07), (x + 0.06, 0.95, 0.07), (x, 1.07, 0.07)],
                 [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "WALL")
    gv.block(1.92, 0.0, -0.08, 2.0, 1.1, 0.08, "WALL")
    m.update(w=4.0, d=0.2, h=1.07)
    return gv, None


def cit_tas(m):
    """Alçak taş duvar: 4 m (x), 0.5 m kalın, 0.8 m; taş sıraları, kapak taşı, üstünde çalı."""
    gv = Part()
    gv.block(-2.0, 0.0, -0.25, 2.0, 0.7, 0.25, "Tas")
    for k in range(2):
        gv.block(-2.0, 0.22 + k * 0.24, -0.26, 2.0, 0.25 + k * 0.24, 0.26, "TasKoyu")
    for k in range(4):
        x = -1.5 + k + (0.25 if k % 2 else 0.0)
        gv.block(x - 0.02, 0.0, -0.26, x + 0.02, 0.22, 0.26, "TasKoyu")
    gv.block(-2.0, 0.7, -0.3, 2.0, 0.82, 0.3, "TasKoyu")
    for k in range(4):
        gv.box((-1.5 + k, 0.98, 0.0), (0.9, 0.32, 0.45), "Cali" if k % 2 else "CaliAcik", ry=0.3 * (k % 2 - 0.5))
    m.update(w=4.0, d=0.6, h=1.1)
    return gv, None


def bahce_giris(m):
    """Bahçe girişi (5 m açıklık, x boyunca, sokak +Z): fenerli iki taş direk, posta kutusu, kapı numarası."""
    gv = Part()
    for s in (-1, 1):
        x = s * 2.85
        gv.block(x - 0.3, 0.0, -0.3, x + 0.3, 1.5, 0.3, "Tas")
        gv.block(x - 0.36, 1.5, -0.36, x + 0.36, 1.62, 0.36, "TasKoyu")
        gv.block(x - 0.12, 1.62, -0.12, x + 0.12, 1.7, 0.12, "Koyu")
        gv.block(x - 0.15, 1.7, -0.15, x + 0.15, 2.05, 0.15, "Cerceve")
        gv.block(x - 0.18, 2.05, -0.18, x + 0.18, 2.12, 0.18, "Koyu")
    x = 2.85
    gv.block(x - 0.25, 0.95, 0.3, x + 0.25, 1.25, 0.62, "TabelaKirmizi")  # posta kutusu
    gv.block(x - 0.27, 1.25, 0.28, x + 0.27, 1.3, 0.64, "Koyu")
    gv.block(-x - 0.18, 1.0, 0.3, -x + 0.18, 1.25, 0.33, "TabelaMavi")  # kapı numarası
    gv.block(-x - 0.1, 1.06, 0.33, -x + 0.1, 1.19, 0.34, "Cerceve")
    for k in range(5):  # basamak taşları içeri
        gv.block(-0.45, 0.0, -1.0 - k * 1.1, 0.45, 0.06, -0.4 - k * 1.1, "Tas")
    m.update(w=6.3, d=0.7, h=2.1)
    return gv, None


def bank(m):
    """Park bankı: dökme demir ayaklar ve kolçaklar, ahşap oturak ve sırt çıtaları. En 1.8 m."""
    gv = Part()
    for x in (-0.8, 0.8):
        gv.block(x - 0.05, 0.0, -0.22, x + 0.05, 0.42, -0.14, "Koyu")
        gv.block(x - 0.05, 0.0, 0.14, x + 0.05, 0.42, 0.22, "Koyu")
        gv.block(x - 0.05, 0.4, -0.24, x + 0.05, 0.46, 0.26, "Koyu")
        beam(gv, (x, 0.42, -0.2), (x, 0.95, -0.3), 0.08, "Koyu")
        gv.block(x - 0.05, 0.62, -0.2, x + 0.05, 0.67, 0.22, "Koyu")
        gv.block(x - 0.05, 0.42, 0.18, x + 0.05, 0.64, 0.23, "Koyu")
    for k in range(4):
        z = -0.18 + k * 0.12
        gv.block(-0.9, 0.46, z - 0.045, 0.9, 0.5, z + 0.045, "Ahsap")
    for k in range(3):
        y = 0.6 + k * 0.13
        z = -0.22 - (y - 0.55) * 0.2
        gv.block(-0.9, y, z - 0.03, 0.9, y + 0.09, z + 0.01, "Ahsap")
    m.update(w=1.8, d=0.5, h=0.95)
    return gv, None


def golet(m):
    """Gölet kenarı (su yarıçapı 14.5, su y = 0.18 oyunda çizilir): taş kenar, ahşap iskele (+X),
    sazlık öbekleri ve nilüferler."""
    gv = Part()
    n = 32
    for k in range(n):
        a0, a1 = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
        vs = []
        for r in (14.3, 15.7):
            for a in (a0, a1):
                for y in (0.0, 0.28 + 0.04 * (k % 3)):
                    vs.append((r * math.cos(a), y, r * math.sin(a)))
        gv.solid(vs, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (1, 5, 7, 3), (0, 2, 6, 4)],
                 "Tas" if k % 2 else "TasKoyu")
    gv.cyl((0, 0.0, 0), 14.4, 0.12, "TasKoyu", seg=32)
    # iskele
    gv.block(8.0, 0.42, -1.0, 16.0, 0.55, 1.0, "Ahsap")
    for k in range(16):
        x = 8.1 + k * 0.5
        gv.block(x, 0.55, -1.0, x + 0.04, 0.56, 1.0, "AhsapKoyu")
    for x in (8.3, 11.0, 13.6):
        for z in (-0.9, 0.9):
            gv.cyl((x, 0.0, z), 0.12, 0.9, "AhsapKoyu", seg=6)
    for z in (-0.95, 0.95):
        gv.block(8.0, 1.25, z - 0.04, 13.8, 1.32, z + 0.04, "AhsapKoyu")
    # sazlıklar
    rnd = random.Random(7)
    for c in range(9):
        a = 2 * math.pi * c / 9 + 0.35
        if abs(math.atan2(math.sin(a), math.cos(a))) < 0.3:
            continue
        cx, cz = 13.2 * math.cos(a), 13.2 * math.sin(a)
        for k in range(7):
            x, z = cx + rnd.uniform(-1.0, 1.0), cz + rnd.uniform(-1.0, 1.0)
            h = rnd.uniform(0.9, 1.6)
            beam(gv, (x, 0.1, z), (x + rnd.uniform(-0.15, 0.15), h, z + rnd.uniform(-0.15, 0.15)), 0.06, "CaliAcik")
            if k % 3 == 0:
                gv.block(x - 0.05, h, z - 0.05, x + 0.05, h + 0.25, z + 0.05, "AhsapKoyu")
    # nilüferler
    for k in range(14):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(4.0, 11.5)
        x, z = r * math.cos(a), r * math.sin(a)
        if x > 6.0 and abs(z) < 2.5:
            continue
        gv.cyl((x, 0.2, z), rnd.uniform(0.35, 0.6), 0.03, "Nilufer", seg=7)
        if k % 3 == 0:
            gv.cyl((x + 0.1, 0.23, z), 0.12, 0.12, "Pembe", seg=5, r2=0.04)
    m.update(w=31.4, d=31.4, h=1.8)  # en yüksek nokta: sazlıkların tepesi
    return gv, None


def kameriye(m):
    """Sekizgen kameriye (yarıçap 2.5): taş döşeme, ahşap dikmeler ve korkuluk, sekiz yüzlü külah (ROOF)."""
    gv, ct = Part(), Part()
    gv.cyl((0, 0, 0), 2.7, 0.3, "Tas", seg=8)
    for k in range(8):
        a = 2 * math.pi * k / 8
        x, z = 2.4 * math.cos(a), 2.4 * math.sin(a)
        gv.block(x - 0.1, 0.3, z - 0.1, x + 0.1, 2.7, z + 0.1, "Cerceve")
        if k != 0:  # giriş (+X) açık
            a1 = 2 * math.pi * (k + 1) / 8
            x1, z1 = 2.4 * math.cos(a1), 2.4 * math.sin(a1)
            if k != 7:
                beam(gv, (x, 1.0, z), (x1, 1.0, z1), 0.08, "Cerceve")
                beam(gv, (x, 0.65, z), (x1, 0.65, z1), 0.06, "Cerceve")
    for k in range(8):
        a0, a1 = 2 * math.pi * k / 8, 2 * math.pi * (k + 1) / 8
        beam(gv, (2.4 * math.cos(a0), 2.65, 2.4 * math.sin(a0)), (2.4 * math.cos(a1), 2.65, 2.4 * math.sin(a1)), 0.14, "Cerceve")
    gv.cyl((0, 0.3, 0), 1.6, 0.45, "AhsapKoyu", seg=8)  # oturma
    gv.cyl((0, 0.3, 0), 0.6, 0.75, "Ahsap", seg=8)  # masa
    vs = [(3.0 * math.cos(2 * math.pi * k / 8), 2.75, 3.0 * math.sin(2 * math.pi * k / 8)) for k in range(8)] + [(0.0, 4.4, 0.0)]
    ct.solid(vs, [tuple(range(7, -1, -1))] + [(k, (k + 1) % 8, 8) for k in range(8)], "ROOF")
    gv.cyl((0, 4.3, 0), 0.08, 0.6, "Koyu", seg=6)
    m.update(w=5.4, d=5.4, h=2.75)
    return gv, ct


# ---------------------------------------------------------------- sokak eşyası, kıyı, tabelalar, kaset

def lamba_modern(m):
    """Modern sokak lambası (Merkez, Liman, Sanayi): kaideli konik direk, +Z'ye uzanan kol, yassı armatür.
    Işık (LIGHT) armatürün altında, merkezi (0, 7.28, 1.7)."""
    gv = Part()
    gv.block(-0.26, 0.0, -0.26, 0.26, 0.08, 0.26, "Koyu")
    gv.cyl((0, 0.08, 0), 0.17, 0.9, "Metal", seg=8, r2=0.15)
    gv.block(-0.07, 0.35, 0.145, 0.07, 0.7, 0.165, "Koyu")  # servis kapağı
    gv.cyl((0, 0.98, 0), 0.13, 6.25, "Metal", seg=8, r2=0.08)
    gv.cyl((0, 7.2, 0), 0.1, 0.12, "Koyu", seg=8)
    beam(gv, (0, 7.1, 0.0), (0, 7.42, 1.35), 0.09, "Metal")
    beam(gv, (0, 6.6, 0.05), (0, 7.12, 0.7), 0.05, "Metal")
    gv.block(-0.24, 7.36, 1.2, 0.24, 7.5, 2.15, "Koyu")
    gv.block(-0.2, 7.33, 1.28, 0.2, 7.36, 2.08, "LIGHT")
    m.update(w=0.5, d=0.5, h=7.5)
    return gv, None


def lamba_klasik(m):
    """Klasik sokak lambası (Eski Çarşı, Yeşiltepe): sekizgen kaide, bilezikli dökme demir direk, altıgen
    fener (camları LIGHT) ve külah. Işık merkezi (0, 4.5, 0)."""
    gv = Part()
    gv.cyl((0, 0, 0), 0.3, 0.12, "Koyu", seg=8)
    gv.cyl((0, 0.12, 0), 0.24, 0.5, "Koyu", seg=8, r2=0.14)
    gv.cyl((0, 0.62, 0), 0.17, 0.08, "Altin", seg=8)
    gv.cyl((0, 0.7, 0), 0.085, 3.2, "Koyu", seg=8, r2=0.07)
    for y in (1.6, 3.0):
        gv.cyl((0, y, 0), 0.12, 0.07, "Altin", seg=8)
    gv.cyl((0, 3.9, 0), 0.07, 0.15, "Koyu", seg=8, r2=0.2)
    gv.cyl((0, 4.05, 0), 0.24, 0.08, "Koyu", seg=6)
    gv.cyl((0, 4.13, 0), 0.2, 0.62, "LIGHT", seg=6, r2=0.27)
    for k in range(6):
        a = 2 * math.pi * k / 6
        beam(gv, (0.21 * math.cos(a), 4.1, 0.21 * math.sin(a)), (0.29 * math.cos(a), 4.77, 0.29 * math.sin(a)), 0.03, "Koyu")
    gv.cyl((0, 4.75, 0), 0.34, 0.06, "Koyu", seg=6)
    gv.cyl((0, 4.81, 0), 0.3, 0.3, "Koyu", seg=6, r2=0.05)
    gv.cyl((0, 5.1, 0), 0.04, 0.18, "Altin", seg=6)
    m.update(w=0.6, d=0.6, h=5.3)
    return gv, None


def san_duvar(m):
    """Sanayi çevre duvarı parçası: 4 m (x), 1.6 m prefabrik panel (WALL), +x ucunda dikme, üstte
    eğik konsollarda dikenli tel."""
    gv = Part()
    gv.block(-2.0, 0.0, -0.1, 1.85, 1.6, 0.1, "WALL")
    gv.block(-2.0, 0.0, -0.12, 1.85, 0.18, 0.12, "TasKoyu")
    gv.block(-2.0, 0.78, -0.105, 1.85, 0.82, 0.105, "TasKoyu")
    gv.block(1.85, 0.0, -0.17, 2.0, 1.75, 0.17, "Beton")
    gv.block(1.83, 1.75, -0.19, 2.02, 1.8, 0.19, "TasKoyu")
    beam(gv, (1.92, 1.78, 0.0), (1.92, 2.2, 0.32), 0.04, "Metal")
    for k in range(2):
        z, y = 0.12 + k * 0.17, 1.92 + k * 0.2
        gv.block(-2.0, y - 0.012, z - 0.012, 2.0, y + 0.012, z + 0.012, "Metal")
    m.update(w=4.0, d=0.35, h=1.6)
    return gv, None


def rihtim(m):
    """Rıhtım kenarı parçası: 18 m (x), deniz +Z, kök su çizgisinde. Kenar taşı ve sarı şerit, beton
    yüz, iki lastik usturmaça, ortada baba, karada zincirli dikmeler."""
    gv = Part()
    gv.block(-9.0, -1.4, -0.35, 9.0, 0.0, 0.0, "Beton")
    gv.block(-9.0, -1.4, -0.3, 9.0, -0.35, 0.01, "TasKoyu")
    gv.block(-9.0, 0.0, -1.6, 9.0, 0.22, 0.05, "Tas")
    gv.block(-9.0, 0.22, -0.3, 9.0, 0.235, -0.08, "Sari")
    for k in range(6):
        x = -9.0 + k * 3.0
        gv.block(x - 0.02, 0.0, -1.61, x + 0.02, 0.225, 0.06, "TasKoyu")
    for x in (-4.5, 4.5):
        gv.block(x - 0.35, -1.0, 0.05, x + 0.35, 0.1, 0.32, "Koyu")
        gv.block(x - 0.4, 0.1, -0.05, x + 0.4, 0.18, 0.34, "Metal")
    gv.cyl((0, 0.22, -0.75), 0.34, 0.12, "Koyu", seg=10)
    gv.cyl((0, 0.34, -0.75), 0.22, 0.42, "Koyu", seg=10, r2=0.19)
    gv.cyl((0, 0.76, -0.75), 0.3, 0.12, "Koyu", seg=10)
    gv.cyl((0, 0.88, -0.75), 0.3, 0.03, "Sari", seg=10)
    for k in range(6):
        x = -7.5 + k * 3.0
        gv.block(x - 0.06, 0.22, -1.4, x + 0.06, 1.15, -1.28, "Sari")
        gv.block(x - 0.08, 1.15, -1.42, x + 0.08, 1.2, -1.26, "Koyu")
        if k < 5:
            beam(gv, (x + 0.06, 1.05, -1.34), (x + 1.5, 0.8, -1.34), 0.035, "Koyu")
            beam(gv, (x + 1.5, 0.8, -1.34), (x + 2.94, 1.05, -1.34), 0.035, "Koyu")
    m.update(w=18.0, d=1.6, h=1.2)
    return gv, None


def dalgakiran(m):
    """Dalgakıran (90 m, x boyunca, kök ortada su hizasında): beton gövde ve yürüyüş yolu (üstü
    y = 1.4), açık deniz tarafında (-Z) siper duvarı, iki yanda kaya tahkimatı."""
    gv = Part()
    rnd = random.Random(7)
    gv.block(-45.0, -1.2, -3.0, 45.0, 1.25, 3.0, "Beton")
    gv.block(-45.0, 1.25, -2.4, 45.0, 1.4, 3.0, "Tas")
    gv.block(-45.0, 1.25, -3.0, 45.0, 2.5, -2.4, "Beton")
    gv.block(-45.0, 2.5, -3.08, 45.0, 2.62, -2.32, "TasKoyu")
    for k in range(10):
        x = -45.0 + k * 9.0
        gv.block(x - 0.03, 1.4, -2.41, x + 0.03, 2.5, 3.0, "TasKoyu")
    for k in range(1, 10):
        x = -45.0 + k * 9.0
        gv.block(x - 0.08, 1.4, 2.7, x + 0.08, 2.4, 2.86, "Sari")  # korkuluk dikmesi
    gv.block(-45.0, 2.3, 2.74, 45.0, 2.38, 2.82, "Metal")
    for s in (-1, 1):
        x = -44.0
        while x < 44.5:
            sz = rnd.uniform(1.3, 2.3)
            z = s * (3.0 + rnd.uniform(0.3, 1.6))
            gv.box((x, rnd.uniform(-0.2, 0.5), z), (sz, rnd.uniform(1.0, 1.7), sz * rnd.uniform(0.8, 1.2)),
                   "TasKoyu" if rnd.random() < 0.5 else "Tas", ry=rnd.uniform(0, math.pi), rx=rnd.uniform(-0.3, 0.3))
            x += rnd.uniform(1.3, 2.0)
    m.update(w=90.0, d=6.0, h=1.4)
    return gv, None


def kaset(m):
    """Kayıp kaset (0.62 x 0.4 x 0.09, kök ortada): koyu gövde, iki yüzde etiket (LIGHT; oyun turuncu
    parlatır), makara pencereleri ve dişli makaralar, alt bant yuvası, vidalar."""
    gv = Part()
    gv.block(-0.31, -0.2, -0.04, 0.31, 0.2, 0.04, "Koyu")
    for s in (-1, 1):
        f = 0.04 * s
        gv.block(-0.25, -0.02, f - 0.004 if s < 0 else f, 0.25, 0.17, f if s < 0 else f + 0.004, "LIGHT")
        gv.block(-0.17, 0.02, f - 0.006 if s < 0 else f, 0.17, 0.1, f if s < 0 else f + 0.006, "Koyu")
        for x in (-0.11, 0.11):
            gv.cyl((x, 0.06, f), 0.034, 0.008 * s, "Cerceve", seg=8, axis="z")
            gv.block(x - 0.008, 0.035, f + 0.005 * s - 0.003, x + 0.008, 0.085, f + 0.005 * s + 0.003, "Koyu")
        gv.solid([(-0.17, -0.2, f), (0.17, -0.2, f), (0.13, -0.11, f), (-0.13, -0.11, f),
                  (-0.17, -0.2, f + 0.006 * s), (0.17, -0.2, f + 0.006 * s), (0.13, -0.11, f + 0.006 * s), (-0.13, -0.11, f + 0.006 * s)],
                 [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "TasKoyu")
        for x, y in ((-0.28, 0.17), (0.28, 0.17), (-0.28, -0.17), (0.28, -0.17), (0.0, -0.16)):
            gv.block(x - 0.008, y - 0.008, f - 0.002 if s < 0 else f, x + 0.008, y + 0.008, f + 0.002 if s > 0 else f, "Metal")
    gv.block(-0.12, -0.2, -0.012, 0.12, -0.185, 0.012, "Kapi")  # bant
    m.update(w=0.62, d=0.09, h=0.4)
    return gv, None


# İşletme tabelaları: kaldırım kenarındaki direk, +Z yola bakar. Tabla direğin arkasında (-Z) asılı,
# yüzleri ±X'te (iki yönden gelen trafiğe); tabla merkezi (0, 3.25, -1.6), yazı alanı 2.3 x 1.1 m,
# yüzler x = ±0.08 (yazıyı oyun koyar). Simge kolun üstünde, merkezi (0, ~4.6, -1.6).

def sign_frame(board, frame):
    gv = Part()
    gv.block(-0.26, 0.0, -0.26, 0.26, 0.1, 0.26, "Koyu")
    gv.cyl((0, 0.1, 0), 0.11, 4.2, "Metal", seg=8, r2=0.09)
    gv.cyl((0, 4.3, 0), 0.12, 0.08, "Koyu", seg=8)
    gv.block(-0.05, 4.05, -3.0, 0.05, 4.15, 0.08, "Metal")
    beam(gv, (0, 3.35, -0.05), (0, 4.06, -1.0), 0.05, "Metal")
    for z in (-0.6, -2.6):
        gv.block(-0.02, 3.88, z - 0.02, 0.02, 4.05, z + 0.02, "Koyu")
    gv.block(-0.08, 2.6, -2.85, 0.08, 3.9, -0.35, board)
    for y0, y1, z0, z1 in ((2.6, 2.68, -2.85, -0.35), (3.82, 3.9, -2.85, -0.35), (2.6, 3.9, -2.85, -2.77), (2.6, 3.9, -0.43, -0.35)):
        gv.block(-0.1, y0, z0, 0.1, y1, z1, frame)
    return gv


def tabela_kahve(m):
    """Köşe Kahvesi tabelası: koyu ahşap tabla, altın çerçeve; üstte tabaklı fincan ve buhar."""
    gv = sign_frame("AhsapKoyu", "Altin")
    c = (0, 4.15, -1.6)
    gv.cyl(c, 0.42, 0.05, "Cerceve", seg=12)
    gv.cyl((0, 4.2, -1.6), 0.24, 0.42, "Cerceve", seg=12, r2=0.3)
    gv.cyl((0, 4.6, -1.6), 0.27, 0.02, "Kapi", seg=12)
    gv.cyl((0, 4.4, -1.27), 0.1, 0.05, "Cerceve", seg=8, axis="z")
    gv.block(-0.03, 4.28, -1.32, 0.03, 4.52, -1.22, "Cerceve")
    for k, z in enumerate((-1.75, -1.55, -1.4)):
        gv.box((0, 4.85 + 0.08 * k, z), (0.05, 0.3, 0.05), "MetalAcik", rx=0.4 * (k % 2 - 0.5))
    m.update(w=0.5, d=3.0, h=4.9)
    return gv, None


def tabela_yikama(m):
    """Oto Yıkama tabelası: mavi tabla, beyaz çerçeve; üstte su damlası ve köpük kabarcıkları."""
    gv = sign_frame("TabelaMavi", "Cerceve")
    gv.ball((0, 4.55, -1.6), 0.3, "BoruMavi")
    gv.cyl((0, 4.62, -1.6), 0.27, 0.45, "BoruMavi", seg=10, r2=0.0)
    for c, r in (((0, 4.4, -2.2), 0.16), ((0, 4.65, -2.4), 0.11), ((0, 4.35, -1.0), 0.13), ((0, 4.62, -0.85), 0.09), ((0, 4.25, -2.55), 0.08)):
        gv.ball(c, r, "Cerceve")
    m.update(w=0.6, d=3.0, h=5.1)
    return gv, None


def tabela_hurda(m):
    """Hurdalık tabelası: pas rengi tabla, metal çerçeve; üstte dişli çark, dibinde üst üste lastikler."""
    gv = sign_frame("Tugla", "Metal")
    gv.cyl((-0.06, 4.6, -1.6), 0.34, 0.12, "MetalAcik", seg=12, axis="x")
    gv.cyl((-0.07, 4.6, -1.6), 0.12, 0.14, "Koyu", seg=8, axis="x")
    for k in range(8):
        a = 2 * math.pi * k / 8
        gv.box((0, 4.6 + 0.4 * math.sin(a), -1.6 + 0.4 * math.cos(a)), (0.12, 0.14, 0.14), "MetalAcik", rx=a)
    gv.block(-0.04, 4.15, -1.66, 0.04, 4.24, -1.54, "Metal")
    for k in range(3):
        gv.cyl((0.0, 0.1 + k * 0.24, -0.62), 0.42, 0.22, "Koyu", seg=12)
        gv.cyl((0.0, 0.1 + k * 0.24, -0.62), 0.2, 0.225, "TasKoyu", seg=8)
    gv.cyl((0.55, 0.1, 0.1), 0.42, 0.22, "Koyu", seg=12, axis="x")
    m.update(w=0.9, d=3.0, h=5.0)
    return gv, None


def tabela_soguk(m):
    """Soğuk Hava Deposu tabelası: beyaz tabla, mavi çerçeve; üstte kar tanesi."""
    gv = sign_frame("Cerceve", "TabelaMavi")
    c = (0, 4.62, -1.6)
    for k in range(3):
        a = k * math.pi / 3
        gv.box(c, (0.07, 0.9, 0.07), "BoruMavi", rx=a)
        for s in (-1, 1):
            for t in (-1, 1):
                pc = (0, c[1] + s * 0.3 * math.cos(a), c[2] + s * 0.3 * math.sin(a))
                gv.box(pc, (0.05, 0.2, 0.05), "BoruMavi", rx=a + t * 0.7)
    gv.cyl((-0.05, 4.62, -1.6), 0.1, 0.1, "Cerceve", seg=6, axis="x")
    m.update(w=0.5, d=3.0, h=5.1)
    return gv, None


def tabela_kulup(m):
    """Gece Kulübü tabelası: mor tabla, neon çerçeve (LIGHT, gece parlar); üstte pembe yıldız ve disko topu."""
    gv = sign_frame("Mor", "LIGHT")
    c = (0, 4.65, -1.25)
    vs = []
    for k in range(10):
        a = math.pi / 2 + k * math.pi / 5
        r = 0.42 if k % 2 == 0 else 0.18
        vs.append((r * math.cos(a), r * math.sin(a)))
    pts = [(x0, c[1] + y, c[2] + z) for x0 in (-0.05, 0.05) for z, y in vs]
    n = len(vs)
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(k, (k + 1) % n, n + (k + 1) % n, n + k) for k in range(n)]
    gv.solid(pts, faces, "Pembe")
    gv.block(-0.015, 4.15, -2.17, 0.015, 4.3, -2.13, "Koyu")
    gv.ball((0, 4.5, -2.15), 0.2, "MetalAcik")
    m.update(w=0.5, d=3.0, h=5.1)
    return gv, None


def tabela_ihracat(m):
    """Liman ihracatı tabelası: turuncu tabla, koyu çerçeve; üstte oluklu minyatür konteyner ve kanca."""
    gv = sign_frame("Turuncu", "Koyu")
    gv.block(-0.22, 4.15, -2.15, 0.22, 4.6, -1.05, "TabelaKirmizi")
    for k in range(8):
        z = -2.08 + k * 0.14
        gv.block(-0.235, 4.19, z - 0.02, 0.235, 4.56, z + 0.02, "BacaKirmizi")
    for z in (-2.15, -1.05):
        gv.block(-0.24, 4.15, z - 0.03, 0.24, 4.6, z + 0.03, "Koyu")
    gv.block(-0.02, 4.6, -1.62, 0.02, 4.95, -1.58, "Metal")
    gv.block(-0.12, 4.95, -1.72, 0.12, 5.02, -1.48, "Sari")
    m.update(w=0.5, d=3.0, h=5.0)
    return gv, None


def tabela_atolye(m):
    """Modifiye atölyesi tabelası: siyah tabla, sarı çerçeve; üstte çapraz iki İngiliz anahtarı."""
    gv = sign_frame("Koyu", "Sari")
    c = (0, 4.65, -1.6)
    for a in (math.pi / 4, -math.pi / 4):
        gv.box(c, (0.07, 0.95, 0.11), "MetalAcik", rx=a)
        for s in (-1, 1):
            hy, hz = c[1] + s * 0.47 * math.cos(a), c[2] + s * 0.47 * math.sin(a)
            gv.cyl((-0.05, hy, hz), 0.15, 0.1, "MetalAcik", seg=8, axis="x")
            ty, tz = c[1] + s * 0.58 * math.cos(a), c[2] + s * 0.58 * math.sin(a)
            gv.box((0, ty, tz), (0.12, 0.12, 0.1), "Koyu", rx=a)
    m.update(w=0.5, d=3.0, h=5.2)
    return gv, None


def para_cantasi(m):
    """Para çantası (kök dipte): koyu yeşil spor çanta, fermuar ve iki sap, ağzından taşan deste deste para."""
    gv = Part()
    gv.block(-0.3, 0.02, -0.17, 0.3, 0.34, 0.17, "PanjurYesil")
    for s in (-1, 1):
        gv.cyl((s * 0.3, 0.18, 0), 0.165, 0.03 * s, "PanjurYesil", seg=10, axis="x")
        gv.block(s * 0.31 - 0.015, 0.06, -0.12, s * 0.31 + 0.015, 0.3, 0.12, "Koyu")
    gv.block(-0.29, 0.34, -0.02, 0.29, 0.355, 0.02, "Koyu")
    for z in (-0.09, 0.09):
        beam(gv, (-0.14, 0.34, z), (0.0, 0.47, z), 0.025, "Koyu")
        beam(gv, (0.0, 0.47, z), (0.14, 0.34, z), 0.025, "Koyu")
    for k, (x, y, r) in enumerate(((-0.12, 0.36, 0.2), (0.02, 0.38, -0.25), (0.15, 0.36, 0.1))):
        gv.box((x, y, 0.06), (0.16, 0.05, 0.08), "Cim", ry=r)
        gv.box((x, y + 0.001, 0.06), (0.04, 0.052, 0.082), "Cerceve", ry=r)
    gv.block(-0.3, 0.0, -0.17, 0.3, 0.02, 0.17, "Koyu")
    m.update(w=0.62, d=0.36, h=0.48)
    return gv, None


RAMPA_W, RAMPA_L, RAMPA_H = 2.8, 7.0, 1.8


def rampa(m):
    """Atlama rampası (kök alçak ucun ortasında, zeminde; araç -Z yönüne tırmanır).
    Koyu çelik güverte, sarı enine şeritler ve yan korkuluklar, yanlarda çapraz destekler, arkada ikaz şeritleri."""
    p = Part()
    hw, L, H = RAMPA_W / 2, RAMPA_L, RAMPA_H
    a = math.atan2(H, L)
    sa, ca = math.sin(a), math.cos(a)
    p.solid([(-hw, 0, 0), (hw, 0, 0), (hw, 0, -L), (-hw, 0, -L), (hw, H, -L), (-hw, H, -L)],
             [(0, 1, 2, 3), (0, 5, 4, 1), (3, 2, 4, 5), (0, 3, 5), (1, 4, 2)],
             lambda i: ["Koyu", "Koyu", "Metal", "Metal", "Metal"][i])
    # giriş sacı: yoldan güverteye yumuşak geçiş
    p.solid([(-hw, 0, 0.45), (hw, 0, 0.45), (hw, 0.05, 0.0), (-hw, 0.05, 0.0), (hw, 0, 0), (-hw, 0, 0)],
            [(0, 1, 2, 3), (0, 3, 5), (1, 4, 2), (5, 4, 1, 0), (3, 2, 4, 5)], "MetalAcik")
    # güvertede enine sarı şeritler
    n = 7
    for k in range(n):
        s = (k + 0.6) * (L / ca) / (n + 0.4)
        c = (0, s * sa + ca * 0.012, -s * ca + sa * 0.012)
        p.box(c, (RAMPA_W - 0.5, 0.024, 0.32), "Sari", rx=a)
    # yan korkuluklar (güverte kenarında sarı) ve yan yüzlerdeki destekler
    for sx in (-1, 1):
        x = sx * (hw - 0.07)
        beam(p, (x, 0.08, -0.05), (x, H + 0.08, -L + 0.02), 0.14, "Sari")
        xo = sx * (hw + 0.04)
        for k in range(1, 4):
            z = -L * k / 4.0
            y = H * k / 4.0
            beam(p, (xo, 0.02, z), (xo, y - 0.08, z), 0.1, "MetalAcik")
            if k < 3:
                beam(p, (xo, 0.06, z), (xo, H * (k + 1) / 4.0 - 0.12, -L * (k + 1) / 4.0), 0.08, "MetalAcik")
        beam(p, (xo, 0.05, -0.4), (xo, 0.05, -L), 0.1, "MetalAcik")
    # arka yüz: ikaz şeritleri ve iki turuncu reflektör
    stripes = 8
    for k in range(stripes):
        x0 = -hw + 0.1 + k * (RAMPA_W - 0.2) / stripes
        x1 = x0 + (RAMPA_W - 0.2) / stripes
        p.block(x0, 0.15, -L - 0.03, x1, H - 0.1, -L - 0.01, "Sari" if k % 2 == 0 else "Koyu")
    for sx in (-1, 1):
        p.block(sx * hw * 0.7 - 0.12, H - 0.32, -L - 0.06, sx * hw * 0.7 + 0.12, H - 0.18, -L - 0.03, "Turuncu")
    m.update(w=RAMPA_W, d=RAMPA_L + 0.45, h=RAMPA_H)
    return p, None


def hiz_kamerasi(m):
    """Hız kamerası (kök direğin dibinde, kaldırımda): beton kaide, gri direk, üstte +Z'ye (gelen trafiğe)
    bakan sarı-siyah şeritli kamera kutusu, mercek ve flaş paneli (LIGHT); direkte mavi "radar" levhası."""
    p = Part()
    p.block(-0.3, 0.0, -0.3, 0.3, 0.18, 0.3, "Beton")
    p.cyl((0, 0.18, 0), 0.09, 3.3, "Metal", seg=8, r2=0.075)
    p.block(-0.16, 3.45, -0.2, 0.16, 3.52, 0.2, "Koyu")
    # kamera kutusu
    p.block(-0.27, 3.52, -0.42, 0.27, 4.08, 0.42, "MetalAcik")
    p.block(-0.3, 4.08, -0.48, 0.3, 4.13, 0.48, "Koyu")  # güneşlik
    for sx in (-1, 1):
        x = sx * 0.275
        for k in range(4):
            z0 = -0.4 + k * 0.2
            p.block(x - 0.005, 3.56, z0, x + 0.005, 4.04, z0 + 0.1, "Sari")
    p.block(-0.24, 3.55, 0.42, 0.24, 4.05, 0.44, "Koyu")  # ön yüz
    p.cyl((-0.08, 3.8, 0.44), 0.1, 0.06, "Metal", seg=12, axis="z")
    p.cyl((-0.08, 3.8, 0.5), 0.065, 0.012, "Is", seg=12, axis="z")
    p.block(0.06, 3.62, 0.44, 0.2, 3.98, 0.47, "LIGHT")  # flaş
    # radar levhası
    p.block(-0.2, 2.3, 0.09, 0.2, 2.82, 0.12, "Cerceve")
    p.block(-0.17, 2.33, 0.12, 0.17, 2.79, 0.13, "TabelaMavi")
    p.cyl((0, 2.56, 0.13), 0.09, 0.01, "Cerceve", seg=12, axis="z")
    p.cyl((0, 2.56, 0.14), 0.05, 0.01, "Koyu", seg=10, axis="z")
    m.update(w=0.6, d=0.96, h=4.13)
    return p, None


MODELS = {
    "ev_1": ev_1, "ev_2": ev_2, "ev_3": ev_3, "ev_4": ev_4,
    "cs_1": cs_1, "cs_2": cs_2, "cs_3": cs_3, "cs_4": cs_4,
    "ofis_giris": ofis_giris, "cati_klima": cati_klima, "cati_depo": cati_depo,
    "cati_kulube": cati_kulube, "cati_anten": cati_anten, "depo_kepenk": depo_kepenk,
    "fab_1": fab_1, "fab_2": fab_2, "fab_baca": fab_baca, "fab_tank": fab_tank, "fab_kapi": fab_kapi,
    "fab_palet": fab_palet, "fab_varil": fab_varil,
    "liman_ambar": liman_ambar, "konteyner": konteyner, "liman_vinc": liman_vinc, "liman_fener": liman_fener,
    "liman_gemi": liman_gemi, "kule_tepe": kule_tepe, "meydan_havuz": meydan_havuz,
    "cs_5": cs_5, "cs_6": cs_6, "cs_7": cs_7, "cs_8": cs_8, "carsi_tezgah": carsi_tezgah, "saat_kulesi": saat_kulesi,
    "ev_5": ev_5, "ev_6": ev_6, "ev_7": ev_7, "ev_8": ev_8, "cit_cali": cit_cali, "cit_ahsap": cit_ahsap,
    "cit_tas": cit_tas, "bahce_giris": bahce_giris, "bank": bank, "golet": golet, "kameriye": kameriye,
    "lamba_modern": lamba_modern, "lamba_klasik": lamba_klasik, "san_duvar": san_duvar, "rihtim": rihtim,
    "dalgakiran": dalgakiran, "kaset": kaset, "tabela_kahve": tabela_kahve, "tabela_yikama": tabela_yikama,
    "tabela_hurda": tabela_hurda, "tabela_soguk": tabela_soguk, "tabela_kulup": tabela_kulup,
    "tabela_ihracat": tabela_ihracat, "tabela_atolye": tabela_atolye, "para_cantasi": para_cantasi,
    "rampa": rampa, "hiz_kamerasi": hiz_kamerasi,
}
for _st in ("A", "B", "C"):
    for _w in (20, 40):
        MODELS["of%s_lobi_%d" % (_st, _w)] = of_lobi(_st, float(_w))
        MODELS["of%s_kat_%d" % (_st, _w)] = of_kat(_st, float(_w))
        MODELS["of%s_tepe_%d" % (_st, _w)] = of_tepe(_st, float(_w))


def export(path):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_cameras=False, export_lights=False, export_image_format="AUTO")


def preview(path_base):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    sh = scene.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE"
    sh.show_cavity = True
    sh.show_shadows = True
    scene.render.resolution_x = 700
    scene.render.resolution_y = 600
    world = bpy.data.worlds.new("Dunya")
    scene.world = world
    world.color = (0.55, 0.58, 0.62)
    cam = bpy.data.cameras.new("Kamera")
    cam.type = "ORTHO"
    co = bpy.data.objects.new("Kamera", cam)
    scene.collection.objects.link(co)
    scene.camera = co
    pts = [o.matrix_world @ Vector(c) for o in scene.objects if o.type == "MESH" for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    mid = (lo + hi) * 0.5
    cam.ortho_scale = (hi - lo).length * 1.0
    for nm, d in (("on", Vector((0.7, -1.0, 0.45))), ("arka", Vector((-0.8, 1.0, 0.5)))):
        dist = (hi - lo).length + 30.0
        co.location = mid + d.normalized() * dist
        co.rotation_euler = (mid - co.location).to_track_quat("-Z", "Y").to_euler()
        cam.clip_end = dist * 3.0
        scene.render.filepath = "%s_%s.png" % (path_base, nm)
        bpy.ops.render.render(write_still=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    meta_path = os.path.join(OUT, "binalar.json")
    meta = {}
    if os.path.exists(meta_path):
        with open(meta_path, encoding="utf-8") as fh:
            meta = json.load(fh)
    for name, fn in MODELS.items():
        if ONLY and name not in ONLY:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        mats = make_materials()
        m = {}
        gv, ct = fn(m)
        gv.to_object("govde", mats)
        if ct is not None:
            ct.to_object("cati", mats)
        export(os.path.join(OUT, name + ".glb"))
        meta[name] = {k: round(v, 3) for k, v in m.items()}
        tris = sum(len(p.vertices) - 2 for o in bpy.context.scene.objects if o.type == "MESH" for p in o.data.polygons)
        print("BINA_OK", name, tris, "ucgen")
        if PREVIEW:
            os.makedirs(PREVIEW, exist_ok=True)
            preview(os.path.join(PREVIEW, name))
    with open(meta_path, "w", encoding="utf-8") as fh:
        json.dump(meta, fh, indent=1, sort_keys=True)


if __name__ == "__main__":
    main()
