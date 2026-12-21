# Asfalt Kaçağı: araç modelleri (sedan, kompakt, spor, taksi, pikap, minibüs, kamyon, polis).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/araclar.py -- [--onizleme KLASOR]
# Çıktı: assets/models/araclar/<dosya>.glb (dosya adları hazır paketteki adlarla aynıdır, böylece
# oyundaki ModelSet aynı kurallarla yükler). --onizleme: her aracın önden ve arkadan görüntüsü.
#
# Biçim (ModelSet.build_car'ın beklediği):
#  - "body" adlı tek gövde ağı ve dört tekerlek: "wheel-front-left" ... (sol = +X).
#  - Model +Z'ye bakar, (0,0,0) zeminde ve gövdenin ortasındadır; ölçüler türün fizik ölçüleridir
#    (boy, en, teker yarıçapı ve konumu), oyun böylece neredeyse hiç ölçeklemez.
#  - Renkler tek bir palet dokusundan gelir (her yüz bir renk hücresine bakar). Oyun boyayı paletteki
#    en geniş doygun renkten (mavi "Boya") bulup araca özel renge çevirir; farları öne bakan sarı,
#    stopları arkaya bakan kırmızı, polis lambasını tepedeki kırmızı-mavi yüzlerden bulur.
# Koordinatlar Godot ekseninde yazılır; g() Blender eksenine çevirir: (x, y, z) -> (x, -z, y).

import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "araclar")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = ARGS[ARGS.index("--onizleme") + 1] if "--onizleme" in ARGS else ""
ONLY = ARGS[ARGS.index("--sadece") + 1].split(",") if "--sadece" in ARGS else []

# Palet (sRGB). Eşikler (model_set.gd): boya doygunluk >= 0.3; far: ton 0.115-0.16, doygunluk > 0.6,
# parlaklık > 0.9; stop: kırmızı, doygunluk > 0.6. Cam, krom vb. doygunluk < 0.3 olmalı ki boyanmasın.
PALETTE = [
    ("Boya", (0.18, 0.40, 0.78)),      # ton 0.605: oyun bunu aracın rengine çevirir
    ("BoyaKoyu", (0.11, 0.25, 0.48)),
    ("Cam", (0.30, 0.34, 0.38)),
    ("Koyu", (0.09, 0.09, 0.10)),
    ("Alt", (0.06, 0.06, 0.06)),
    ("Lastik", (0.11, 0.11, 0.12)),
    ("Jant", (0.62, 0.64, 0.67)),
    ("Krom", (0.80, 0.81, 0.83)),
    ("Tampon", (0.20, 0.20, 0.22)),
    ("Far", (1.00, 0.92, 0.25)),
    ("Stop", (0.85, 0.06, 0.06)),
    ("Sinyal", (1.00, 0.50, 0.05)),
    ("Plaka", (0.88, 0.88, 0.84)),
    ("Beyaz", (0.92, 0.92, 0.92)),
    ("TaksiSari", (0.85, 0.66, 0.08)),  # parlaklık 0.85: far sanılmasın
    ("Siyah", (0.07, 0.08, 0.10)),
    ("PolisKirmizi", (0.95, 0.05, 0.05)),
    ("PolisMavi", (0.08, 0.25, 0.95)),
    ("Kasa", (0.86, 0.87, 0.87)),
    ("Ic", (0.16, 0.15, 0.15)),
    ("Itfaiye", (0.78, 0.14, 0.04)),     # ton 0.022: stop sanılmasın (stop < 0.015)
    ("ItfaiyeKoyu", (0.45, 0.07, 0.03)),
    ("Havaray", (0.04, 0.58, 0.6)),       # havaray şeridi (havaray.py)
    ("HavarayKoyu", (0.03, 0.3, 0.33)),
]
GRID = 8
CELL = 8
INDEX = {n: i for i, (n, _) in enumerate(PALETTE)}


def g(x, y, z):
    return Vector((x, -z, y))


def model_normal(n):
    return Vector((n.x, n.z, -n.y))


def uv_of(name):
    i = INDEX[name]
    return ((i % GRID + 0.5) / GRID, (i // GRID + 0.5) / GRID)


def make_palette():
    size = GRID * CELL
    img = bpy.data.images.new("palet", size, size, alpha=False)
    px = [0.0] * (size * size * 4)
    for i, (_, c) in enumerate(PALETTE):
        cx, cy = i % GRID, i // GRID
        for y in range(cy * CELL, cy * CELL + CELL):
            for x in range(cx * CELL, cx * CELL + CELL):
                k = (y * size + x) * 4
                px[k:k + 4] = [c[0], c[1], c[2], 1.0]
    img.pixels = px
    img.pack()
    mat = bpy.data.materials.new("palet")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.6
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.nodes.active = tex
    return mat


class Part:
    """Bir nesnenin ağı. Renk adları: "P" aracın boyası, "PK" koyu boya, "R" tavan; diğerleri palet."""

    def __init__(self, car):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.car = car

    def col(self, name):
        if name == "P":
            return self.car.get("paint", "Boya")
        if name == "PK":
            return self.car.get("paint_dark", "BoyaKoyu")
        if name == "R":
            return self.car.get("roof", self.col("P"))
        return name

    def paint_face(self, f, name):
        u = uv_of(self.col(name))
        for lp in f.loops:
            lp[self.uv].uv = u

    def solid(self, verts, faces, color):
        """verts: model koordinatları; faces: indeks listeleri; color: ad ya da f(face_index, normal, merkez)."""
        vs = [self.bm.verts.new(g(*v)) for v in verts]
        fs = [self.bm.faces.new([vs[i] for i in f]) for f in faces]
        bmesh.ops.recalc_face_normals(self.bm, faces=fs)
        for i, f in enumerate(fs):
            if callable(color):
                c = f.calc_center_median()
                self.paint_face(f, color(i, model_normal(f.normal), Vector((c.x, c.z, -c.y))))
            else:
                self.paint_face(f, color)
        return fs

    def box(self, center, size, color, rx=0.0):
        cx, cy, cz = center
        hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
        cr, sr = math.cos(rx), math.sin(rx)
        vs = []
        for x in (-hx, hx):
            for y in (-hy, hy):
                for z in (-hz, hz):
                    yy, zz = y * cr - z * sr, y * sr + z * cr
                    vs.append((cx + x, cy + yy, cz + zz))
        faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        return self.solid(vs, faces, color)

    def beam(self, p0, p1, w, h, color):
        p0, p1 = Vector(p0), Vector(p1)
        d = (p1 - p0).normalized()
        side = d.cross(Vector((0, 1, 0)))
        if side.length < 1e-4:
            side = Vector((1, 0, 0))
        side.normalize()
        up = side.cross(d).normalized()
        vs = []
        for p in (p0, p1):
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                vs.append(tuple(p + side * (a * w / 2) + up * (b * h / 2)))
        faces = [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
        return self.solid(vs, faces, color)

    def cyl(self, center, r, length, axis, color, seg=12, cap=None):
        cx, cy, cz = center
        vs = []
        for end in (-length / 2, length / 2):
            for k in range(seg):
                a = 2 * math.pi * k / seg
                u, v = r * math.cos(a), r * math.sin(a)
                if axis == "x":
                    vs.append((cx + end, cy + u, cz + v))
                else:
                    vs.append((cx + u, cy + v, cz + end))
        faces = [(k, (k + 1) % seg, seg + (k + 1) % seg, seg + k) for k in range(seg)]
        faces.append(tuple(range(seg)))
        faces.append(tuple(range(2 * seg - 1, seg - 1, -1)))
        cap = cap or color
        return self.solid(vs, faces, lambda i, n, c: cap if i >= seg else color)

    def loft(self, rings, colorfn, caps=("P", "P")):
        """rings: [(z, yarı_en, alt_y, üst_y, üst_pah, alt_pah)] arkadan öne. colorfn(segment, kenar)."""
        verts, faces, info = [], [], []
        for z, hw, yb, yt, ct, cb in rings:
            room = yt - yb
            if ct + cb > room - 0.01:
                k = max(room - 0.01, 0.004) / (ct + cb)
                ct, cb = ct * k, cb * k
            ct, cb = max(ct, 0.002), max(cb, 0.002)
            verts += [(hw, yb + cb, z), (hw, yt - ct, z), (hw - ct, yt, z), (-hw + ct, yt, z),
                      (-hw, yt - ct, z), (-hw, yb + cb, z), (-hw + cb, yb, z), (hw - cb, yb, z)]
        for s in range(len(rings) - 1):
            a, b = s * 8, (s + 1) * 8
            for k in range(8):
                j = (k + 1) % 8
                faces.append((a + k, a + j, b + j, b + k))
                info.append((s, k))
        faces.append(tuple(range(7, -1, -1)))
        info.append(("cap", 0))
        n = (len(rings) - 1) * 8
        faces.append(tuple(range(n, n + 8)))
        info.append(("cap", 1))

        def pick(i, nrm, c):
            s, k = info[i]
            if s == "cap":
                return caps[k]
            return colorfn(s, k)
        return self.solid(verts, faces, pick)

    def to_object(self, name, mat, location=(0, 0, 0)):
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        for p in me.polygons:
            p.use_smooth = False
        me.materials.append(mat)
        ob = bpy.data.objects.new(name, me)
        ob.location = g(*location)
        bpy.context.collection.objects.link(ob)
        return ob


def interp(prof, z):
    if z <= prof[0][0]:
        return prof[0][1]
    for (z0, y0), (z1, y1) in zip(prof, prof[1:]):
        if z0 <= z <= z1:
            return y0 + (y1 - y0) * (z - z0) / max(z1 - z0, 1e-6)
    return prof[-1][1]


# ------------------------------------------------------------------ ortak gövde

def lower_body(p, c, z0, z1, prof, axles):
    """Alt gövde: profil boyunca, teker kemerleri kesilmiş sekizgen kesitler."""
    hw = c["W"] / 2 - 0.05
    sill = c["sill"]
    R = c["wr"] + c.get("arch_gap", 0.08)
    zs = {z0, z0 + 0.18, z1 - 0.18, z1}
    for a in axles:
        for k in (-1.04, -0.8, -0.45, 0.0, 0.45, 0.8, 1.04):
            zs.add(a + k * R)
    for z, _ in prof:
        zs.add(z)
    zs = sorted(z for z in zs if z0 <= z <= z1)
    merged = []
    for z in zs:
        if not merged or z - merged[-1] > 0.03:
            merged.append(z)
    rings = []
    for z in merged:
        yb = sill
        for a in axles:
            d = abs(z - a)
            if d < R:
                yb = max(yb, c["wr"] + math.sqrt(R * R - d * d))
        yt = interp(prof, z)
        if z in (z0, z1):
            rings.append((z, hw - 0.07, yb + 0.04, yt - 0.05, 0.05, 0.03))
        else:
            rings.append((z, hw, yb, yt, 0.07, 0.04))
    p.loft(rings, lambda s, k: "Alt" if k in (5, 6, 7) else "P")
    return hw


def cabin(p, c, prof, rings_spec, roof_segs, caps=("Cam", "Cam")):
    """Kabin: camlı yan yüzler, boyalı tavan. rings_spec: [(z, içeri_çekme, üst_y ya da None)]."""
    hw = c["W"] / 2 - 0.05
    rings = []
    for z, inset, yt in rings_spec:
        base = interp(prof, z) - 0.05
        if yt is None:
            rings.append((z, hw - inset, base, base + 0.06, 0.01, 0.01))
        else:
            rings.append((z, hw - inset, base, yt, 0.11, 0.02))

    def colf(s, k):
        if k in (5, 6, 7):
            return "Koyu"
        if k in (1, 2, 3):
            return "R" if s in roof_segs else "Cam"
        return "Cam"
    p.loft(rings, colf, caps)
    return rings


def corner(ring, side):
    z, hw, yb, yt, ct, cb = ring
    return (side * (hw - ct * 0.45), yt - ct * 0.45, z)


def pillar(p, r0, r1, color="P", w=0.085, h=0.05):
    for s in (1, -1):
        a, b = Vector(corner(r0, s)), Vector(corner(r1, s))
        out = Vector((s * 0.012, 0.012, 0))
        p.beam(a + out, b + out, w, h, color)


def b_pillar(p, ring, z, yb, color="Koyu", width=0.09):
    _, hw, _, yt, ct, _ = ring
    h = (yt - ct) - yb
    for s in (1, -1):
        p.box((s * (hw + 0.006), yb + h / 2, z), (0.014, h, width), color)


def mirrors(p, c, y, z, color="P"):
    w = c["W"] / 2
    for s in (1, -1):
        p.box((s * (w - 0.07), y, z), (0.13, 0.09, 0.13), color)
        p.box((s * (w - 0.16), y - 0.03, z + 0.02), (0.1, 0.03, 0.05), "Koyu")


def door_lines(p, hw, zs, y0, y1, handles=(), hy=0.0, out=0.0):
    for s in (1, -1):
        for z in zs:
            p.box((s * (hw + 0.004 + out), (y0 + y1) / 2, z), (0.012, y1 - y0, 0.014), "Koyu")
        for z in handles:
            p.box((s * (hw + 0.01 + out), hy, z), (0.02, 0.03, 0.13), "Krom")


def front_end(p, c, z1, y_lamp, lamp_x, lamp_size, grille=(0.7, 0.12), grille_y=None, bump_y=0.4, bump_h=0.2):
    L, hw = c["L"], c["W"] / 2 - 0.05
    for s in (1, -1):
        p.box((s * lamp_x, y_lamp, z1 + 0.01), lamp_size, "Far")
        p.box((s * (hw - 0.18), bump_y + 0.03, L / 2 - 0.02), (0.14, 0.05, 0.05), "Sinyal")
    gy = grille_y if grille_y is not None else y_lamp - 0.06
    p.box((0, gy, z1 + 0.005), (grille[0], grille[1], 0.05), "Koyu")
    p.box((0, bump_y, L / 2 - 0.08), (hw * 2 - 0.04, bump_h, 0.16), "Tampon")
    p.box((0, bump_y - 0.02, L / 2 + 0.002), (0.46, 0.11, 0.012), "Plaka")


def rear_end(p, c, z0, y_lamp, lamp_x, lamp_size, plate_y, bump_y=0.4, bump_h=0.2, exhaust=(0.55,)):
    L, hw = c["L"], c["W"] / 2 - 0.05
    for s in (1, -1):
        p.box((s * lamp_x, y_lamp, z0 - 0.01), lamp_size, "Stop")
    p.box((0, plate_y, z0 - 0.012), (0.5, 0.12, 0.02), "Plaka")
    p.box((0, bump_y, -L / 2 + 0.08), (hw * 2 - 0.04, bump_h, 0.16), "Tampon")
    for x in exhaust:
        p.cyl((x, bump_y - bump_h / 2 - 0.02, -L / 2 + 0.06), 0.04, 0.16, "z", "Krom", seg=8, cap="Koyu")


def skirts(p, c, hw, z0, z1, color="Koyu"):
    for s in (1, -1):
        p.box((s * (hw + 0.008), c["sill"] + 0.05, (z0 + z1) / 2), (0.03, 0.1, z1 - z0), color)


# ------------------------------------------------------------------ araçlar

def sedan_like(p, c, police=False, taxi=False):
    L = c["L"]
    z0, z1 = -L / 2 + 0.1, L / 2 - 0.1
    prof = [(-2.2, 0.9), (-1.9, 0.97), (-1.25, 1.0), (1.05, 0.98), (1.9, 0.86), (2.2, 0.8)]
    hw = lower_body(p, c, z0, z1, prof, (-1.35, 1.35))
    rs = cabin(p, c, prof, [(-1.3, 0.1, None), (-0.62, 0.17, 1.5), (0.35, 0.17, 1.5), (1.12, 0.1, None)], {1})
    pillar(p, rs[0], rs[1], "R" if police else "P")
    pillar(p, rs[2], rs[3], "R" if police else "P")
    b_pillar(p, rs[1], -0.12, interp(prof, -0.12) - 0.03)
    out = 0.0
    if police:  # beyaz kapılar
        for s in (1, -1):
            p.box((s * (hw + 0.003), 0.66, 0.0), (0.01, 0.56, 1.72), "Beyaz")
        out = 0.006
    door_lines(p, hw, (0.88, -0.12, -0.86), c["sill"] + 0.07, 0.95, handles=(0.5, -0.5), hy=0.84, out=out)
    skirts(p, c, hw, -0.88, 0.88)
    mirrors(p, c, 1.04, 0.95, "Koyu" if police else "P")
    front_end(p, c, z1, 0.68, 0.6, (0.36, 0.12, 0.06))
    rear_end(p, c, z0, 0.78, 0.62, (0.42, 0.12, 0.06), 0.6)
    # kaput çizgileri
    for s in (1, -1):
        p.beam((s * 0.42, 0.985, 1.05), (s * 0.36, 0.865, 1.92), 0.03, 0.02, "PK")
    if taxi:
        p.box((0, 1.512, -0.15), (0.74, 0.03, 0.3), "Koyu")
        p.box((0, 1.6, -0.15), (0.68, 0.15, 0.24), "TaksiSari")
        p.box((0, 1.6, -0.15), (0.5, 0.09, 0.252), "Koyu")
        for s in (1, -1):
            for i in range(16):
                z = -0.8 + i * 0.1 + 0.05
                for row, y in enumerate((0.875, 0.825)):
                    col = "Koyu" if (i + row) % 2 == 0 else "Beyaz"
                    p.box((s * (hw + 0.006), y, z), (0.012, 0.05, 0.1), col)
    if police:
        p.box((0, 1.515, -0.1), (1.02, 0.04, 0.3), "Koyu")
        p.box((0.25, 1.59, -0.1), (0.46, 0.11, 0.24), "PolisKirmizi")
        p.box((-0.25, 1.59, -0.1), (0.46, 0.11, 0.24), "PolisMavi")
        p.box((0, 1.59, -0.1), (0.06, 0.12, 0.26), "Koyu")
        for s in (1, -1):  # ön koruma demiri
            p.box((s * 0.32, 0.52, L / 2 + 0.0), (0.06, 0.44, 0.06), "Koyu")
        p.box((0, 0.7, L / 2 + 0.0), (0.76, 0.06, 0.06), "Koyu")
        p.box((0, 0.48, L / 2 + 0.0), (0.76, 0.06, 0.06), "Koyu")


def sedan(p, c):
    sedan_like(p, c)


def taxi(p, c):
    sedan_like(p, c, taxi=True)


def police(p, c):
    sedan_like(p, c, police=True)


def hatch(p, c):
    L = c["L"]
    z0, z1 = -L / 2 + 0.1, L / 2 - 0.1
    prof = [(-1.9, 0.95), (-1.6, 1.0), (0.9, 0.98), (1.6, 0.85), (1.9, 0.78)]
    hw = lower_body(p, c, z0, z1, prof, (-1.15, 1.15))
    rs = cabin(p, c, prof, [(-1.8, 0.1, None), (-1.52, 0.16, 1.5), (0.3, 0.16, 1.52), (1.0, 0.09, None)], {1})
    pillar(p, rs[0], rs[1], "P", w=0.16)
    pillar(p, rs[2], rs[3])
    b_pillar(p, rs[1], -0.5, interp(prof, -0.5) - 0.03, "P", width=0.2)
    p.box((0, 1.5, -1.6), (1.2, 0.04, 0.16), "P", rx=-0.15)
    door_lines(p, hw, (0.74, -0.68), c["sill"] + 0.07, 0.95, handles=(-0.45,), hy=0.84)
    skirts(p, c, hw, -0.7, 0.7)
    mirrors(p, c, 1.03, 0.82)
    front_end(p, c, z1, 0.66, 0.55, (0.32, 0.13, 0.06), grille=(0.56, 0.1))
    for s in (1, -1):
        p.box((s * 0.68, 0.84, z0 - 0.01), (0.18, 0.26, 0.06), "Stop")
    p.box((0, 0.6, z0 - 0.012), (0.5, 0.12, 0.02), "Plaka")
    p.box((0, 0.4, -L / 2 + 0.08), (hw * 2 - 0.04, 0.2, 0.16), "Tampon")
    p.cyl((0.5, 0.27, -L / 2 + 0.06), 0.035, 0.16, "z", "Krom", seg=8, cap="Koyu")


def sport(p, c):
    L = c["L"]
    z0, z1 = -L / 2 + 0.1, L / 2 - 0.1
    prof = [(-2.25, 0.8), (-1.9, 0.88), (-1.2, 0.9), (0.9, 0.86), (1.45, 0.86), (1.95, 0.76), (2.25, 0.64)]
    hw = lower_body(p, c, z0, z1, prof, (-1.45, 1.45))
    rs = cabin(p, c, prof, [(-1.75, 0.12, None), (-0.55, 0.22, 1.24), (0.15, 0.22, 1.24), (0.95, 0.11, None)], {1})
    pillar(p, rs[0], rs[1], "P", w=0.12)
    pillar(p, rs[2], rs[3])
    door_lines(p, hw, (0.85, -0.6), c["sill"] + 0.06, 0.86, handles=(-0.4,), hy=0.78)
    skirts(p, c, hw, -0.9, 0.9)
    for s in (1, -1):  # yan hava girişi
        p.box((s * (hw + 0.005), 0.6, -0.78), (0.014, 0.14, 0.26), "Koyu")
    mirrors(p, c, 0.95, 0.8)
    front_end(p, c, z1, 0.55, 0.62, (0.42, 0.08, 0.06), grille=(0.9, 0.1), grille_y=0.38, bump_y=0.33, bump_h=0.16)
    for s in (1, -1):  # kaput menfezleri
        p.box((s * 0.25, 0.85, 1.25), (0.22, 0.02, 0.35), "Koyu")
    rear_end(p, c, z0, 0.7, 0.6, (0.5, 0.08, 0.06), 0.5, bump_y=0.36, bump_h=0.16, exhaust=(0.32, -0.32))
    for s in (1, -1):  # arka kanat
        p.box((s * 0.6, 0.95, -1.98), (0.05, 0.16, 0.08), "Koyu")
    p.box((0, 1.04, -2.0), (1.8, 0.04, 0.26), "P", rx=0.08)
    for s in (1, -1):
        p.box((s * 0.9, 1.0, -2.0), (0.02, 0.14, 0.3), "P")


def pickup(p, c):
    L = c["L"]
    z0, z1 = -L / 2 + 0.1, L / 2 - 0.1
    prof = [(-2.5, 1.05), (-0.4, 1.05), (-0.2, 1.08), (1.4, 1.08), (2.2, 1.0), (2.5, 0.92)]
    hw = lower_body(p, c, z0, z1, prof, (-1.65, 1.65))
    rs = cabin(p, c, prof, [(-0.55, 0.14, 1.92), (0.75, 0.14, 1.92), (1.45, 0.08, None)], {0}, caps=("R", "Cam"))
    pillar(p, rs[1], rs[2])
    b_pillar(p, rs[0], -0.43, 1.03, "P", width=0.24)
    p.box((0, 1.62, -0.56), (1.1, 0.3, 0.02), "Cam")
    door_lines(p, hw, (1.12, -0.3), c["sill"] + 0.07, 1.05, handles=(-0.15,), hy=0.96)
    skirts(p, c, hw, -1.1, 1.1)
    mirrors(p, c, 1.2, 1.15)
    # kasa
    bz0, bz1 = -2.45, -0.62
    for s in (1, -1):
        p.box((s * (hw - 0.035), 1.24, (bz0 + bz1) / 2), (0.07, 0.38, bz1 - bz0), "P")
        p.box((s * (hw - 0.035), 1.44, (bz0 + bz1) / 2), (0.09, 0.03, bz1 - bz0), "Koyu")
    p.box((0, 1.24, bz1), (hw * 2, 0.38, 0.07), "P")
    p.box((0, 1.24, bz0 + 0.035), (hw * 2, 0.38, 0.07), "P")
    p.box((0, 1.065, (bz0 + bz1) / 2), (hw * 2 - 0.14, 0.02, bz1 - bz0), "Koyu")
    p.box((0, 1.3, bz0), (0.5, 0.05, 0.015), "Koyu")
    for s in (1, -1):
        p.box((s * (hw - 0.035), 1.22, bz0 - 0.03), (0.1, 0.26, 0.04), "Stop")
    p.box((0, 0.58, -L / 2 + 0.08), (hw * 2 - 0.04, 0.2, 0.16), "Krom")
    p.box((0, 0.8, z0 - 0.012), (0.5, 0.12, 0.02), "Plaka")
    # ön: krom ızgara
    for s in (1, -1):
        p.box((s * 0.64, 0.82, z1 + 0.01), (0.34, 0.14, 0.06), "Far")
        p.box((s * (hw - 0.14), 0.62, L / 2 - 0.02), (0.14, 0.05, 0.05), "Sinyal")
    p.box((0, 0.8, z1 + 0.012), (0.86, 0.26, 0.05), "Krom")
    p.box((0, 0.8, z1 + 0.03), (0.76, 0.18, 0.04), "Koyu")
    p.box((0, 0.56, L / 2 - 0.08), (hw * 2 - 0.04, 0.22, 0.16), "Krom")
    p.box((0, 0.56, L / 2 + 0.002), (0.46, 0.11, 0.012), "Plaka")
    p.cyl((0.6, 0.42, -L / 2 + 0.2), 0.045, 0.2, "z", "Krom", seg=8, cap="Koyu")


def van(p, c):
    L = c["L"]
    z0, z1 = -L / 2 + 0.1, L / 2 - 0.1
    prof = [(-2.6, 1.08), (1.7, 1.08), (2.25, 1.0), (2.6, 0.86)]
    hw = lower_body(p, c, z0, z1, prof, (-1.8, 1.8))
    rs = cabin(p, c, prof, [(-2.48, 0.08, 2.15), (1.1, 0.08, 2.15), (2.05, 0.06, None)], {0}, caps=("R", "Cam"))
    pillar(p, rs[1], rs[2])
    for z in (0.75, -0.45, -1.6):
        b_pillar(p, rs[0], z, 1.03, "Koyu", width=0.12)
    for s in (1, -1):  # arka köşe paneli
        p.box((s * (hw - 0.08 + 0.006), 1.58, -2.32), (0.014, 1.0, 0.32), "P")
    p.box((0, 1.6, -2.49), (1.5, 0.55, 0.02), "Cam")
    p.box((0, 1.6, -2.495), (0.03, 0.6, 0.02), "Koyu")
    door_lines(p, hw, (1.35, 0.7, -0.4), c["sill"] + 0.07, 1.05, handles=(0.95, -0.25), hy=0.98)
    for s in (1, -1):  # sürgülü kapı rayı
        p.box((s * (hw - 0.08 + 0.008), 1.02, -0.8), (0.016, 0.02, 1.1), "Koyu")
    skirts(p, c, hw, -1.35, 1.35)
    mirrors(p, c, 1.32, 1.45, "Koyu")
    for s in (1, -1):  # tavan rayları
        p.box((s * 0.6, 2.18, -0.6), (0.04, 0.04, 3.4), "Koyu")
    front_end(p, c, z1, 0.86, 0.68, (0.3, 0.18, 0.06), grille=(0.9, 0.14), grille_y=0.72, bump_y=0.46, bump_h=0.22)
    for s in (1, -1):
        p.box((s * 0.88, 0.85, z0 - 0.01), (0.16, 0.32, 0.06), "Stop")
    p.box((0, 0.66, z0 - 0.012), (0.5, 0.12, 0.02), "Plaka")
    p.box((0, 0.44, -L / 2 + 0.08), (hw * 2 - 0.04, 0.22, 0.16), "Tampon")
    p.cyl((0.6, 0.3, -L / 2 + 0.06), 0.04, 0.16, "z", "Krom", seg=8, cap="Koyu")


def truck(p, c):
    L, W = c["L"], c["W"]
    hw = W / 2 - 0.05
    cz0, cz1 = 1.6, L / 2 - 0.1
    prof = [(1.6, 1.35), (3.3, 1.35), (3.7, 1.25)]
    lower_body(p, c, cz0, cz1, prof, (2.65,))
    rs = cabin(p, c, prof, [(1.65, 0.1, 2.75), (3.05, 0.1, 2.75), (3.62, 0.07, None)], {0}, caps=("R", "Cam"))
    pillar(p, rs[1], rs[2], w=0.11)
    for s in (1, -1):  # kabinin arka yan paneli (cam yalnız kapıda)
        p.box((s * (hw - 0.1 + 0.006), 2.0, 1.95), (0.014, 1.4, 0.62), "P")
        p.box((s * (hw - 0.1 + 0.006), 1.7, 2.6), (0.014, 0.6, 0.8), "P")
    door_lines(p, hw, (3.15, 2.27), c["sill"] + 0.3, 1.3, handles=(2.4,), hy=1.2)
    p.box((0, 2.84, 2.45), (1.9, 0.1, 1.2), "P", rx=0.0)  # tavan spoyleri tabanı
    p.box((0, 2.95, 2.0), (2.0, 0.3, 0.06), "P", rx=-0.5)
    # şasi, kasa
    p.box((0, 0.78, -0.2), (1.2, 0.28, 7.0), "Koyu")
    bz0, bz1 = -L / 2 + 0.05, 1.5
    p.box((0, 2.1, (bz0 + bz1) / 2), (W - 0.12, 2.0, bz1 - bz0), "Kasa")
    for s in (1, -1):
        p.box((s * (W / 2 - 0.06 + 0.005), 1.5, (bz0 + bz1) / 2), (0.012, 0.28, bz1 - bz0 - 0.2), "P")
        p.box((s * (W / 2 - 0.06 + 0.005), 1.8, (bz0 + bz1) / 2), (0.012, 0.06, bz1 - bz0 - 0.2), "PK")
        p.box((s * (W / 2 - 0.06 + 0.005), 1.12, (bz0 + bz1) / 2), (0.016, 0.06, bz1 - bz0), "Tampon")
        p.box((s * 1.02, 1.08, -2.15), (0.34, 0.05, 1.7), "Koyu")
        p.box((s * 1.02, 0.85, -2.95), (0.34, 0.5, 0.03), "Koyu")
    # arka kapılar
    p.box((0, 2.1, bz0 - 0.01), (0.03, 1.9, 0.02), "Koyu")
    for s in (1, -1):
        p.box((s * 0.3, 1.9, bz0 - 0.02), (0.05, 0.25, 0.02), "Krom")
        for y in (1.4, 2.8):
            p.box((s * 1.05, y, bz0 - 0.015), (0.1, 0.12, 0.02), "Krom")
    p.box((0, 1.12, bz0 - 0.02), (W - 0.1, 0.06, 0.04), "Tampon")
    p.box((0, 0.56, -L / 2 + 0.12), (W - 0.3, 0.18, 0.12), "Koyu")
    for s in (1, -1):
        p.box((s * 0.85, 0.56, -L / 2 + 0.04), (0.32, 0.12, 0.04), "Stop")
    p.box((0, 0.56, -L / 2 + 0.05), (0.5, 0.12, 0.03), "Plaka")
    # ön
    for s in (1, -1):
        p.box((s * 0.85, 0.95, cz1 + 0.01), (0.3, 0.16, 0.06), "Far")
        p.box((s * (hw - 0.12), 0.72, L / 2 - 0.03), (0.14, 0.06, 0.06), "Sinyal")
    p.box((0, 1.05, cz1 + 0.01), (1.1, 0.32, 0.05), "Koyu")
    for i in range(4):
        p.box((0, 0.93 + i * 0.08, cz1 + 0.035), (1.0, 0.02, 0.02), "Krom")
    p.box((0, 0.62, L / 2 - 0.08), (W - 0.12, 0.26, 0.16), "Tampon")
    p.box((0, 0.6, L / 2 + 0.002), (0.46, 0.11, 0.012), "Plaka")
    for s in (1, -1):  # aynalar
        p.beam((s * (hw - 0.05), 2.1, 3.35), (s * (W / 2 - 0.04), 2.1, 3.35), 0.03, 0.03, "Koyu")
        p.box((s * (W / 2 - 0.04), 2.0, 3.35), (0.06, 0.34, 0.14), "Koyu")
    p.box((-0.75, 2.0, 1.56), (0.1, 1.6, 0.1), "Krom")  # egzoz bacası


def fire(p, c):
    """İtfaiye aracı: önde kabin, arkada kepenkli ekipman gövdesi, tavanda merdiven ve tepe lambası."""
    L, W = c["L"], c["W"]
    hw = W / 2 - 0.05
    cz0, cz1 = 1.45, L / 2 - 0.1
    prof = [(1.45, 1.35), (3.15, 1.35), (3.55, 1.25)]
    lower_body(p, c, cz0, cz1, prof, (2.4,))
    rs = cabin(p, c, prof, [(1.5, 0.1, 2.68), (2.95, 0.1, 2.68), (3.47, 0.07, None)], {0}, caps=("R", "Cam"))
    pillar(p, rs[1], rs[2], w=0.11)
    for s in (1, -1):  # kabinin arka yan paneli
        p.box((s * (hw - 0.1 + 0.006), 1.95, 1.8), (0.014, 1.3, 0.62), "P")
        p.box((s * (hw - 0.1 + 0.006), 1.0, 2.5), (0.016, 0.12, 2.0), "Beyaz")  # kabin şeridi
    door_lines(p, hw, (3.0, 2.15), c["sill"] + 0.3, 1.3, handles=(2.3,), hy=1.2)
    # tepe lambası (oyun kırmızı yüzlerden yerini bulur)
    p.box((0, 2.72, 2.45), (1.6, 0.08, 0.36), "Koyu")
    for s in (1, -1):
        p.box((s * 0.4, 2.82, 2.45), (0.72, 0.14, 0.3), "PolisKirmizi")
    # şasi ve ekipman gövdesi
    p.box((0, 0.78, -0.3), (1.2, 0.28, 6.4), "Koyu")
    bz0, bz1 = -L / 2 + 0.05, 1.38
    blen = bz1 - bz0
    bm = (bz0 + bz1) / 2
    p.box((0, 1.78, bm), (W - 0.1, 1.9, blen), "P")
    p.box((0, 2.75, bm), (W - 0.06, 0.06, blen + 0.04), "PK")
    for s in (1, -1):
        x = s * (W / 2 - 0.05)
        p.box((x + s * 0.004, 1.02, bm), (0.012, 0.13, blen), "Beyaz")
        p.box((x + s * 0.004, 0.94, bm), (0.012, 0.03, blen), "Koyu")
        for k in range(3):  # kepenkli dolaplar
            z = bz0 + 0.35 + k * (blen - 0.7) / 3 + (blen - 0.7) / 6
            p.box((x + s * 0.006, 1.95, z), (0.012, 1.3, (blen - 0.9) / 3), "Jant")
            for j in range(6):
                p.box((x + s * 0.012, 1.4 + j * 0.2, z), (0.008, 0.025, (blen - 0.9) / 3), "Koyu")
            p.box((x + s * 0.016, 1.36, z), (0.02, 0.05, 0.3), "Krom")
        for k in range(4):  # yan yansıtıcı
            p.box((x + s * 0.008, 0.88, bz0 + 0.5 + k * 1.3), (0.01, 0.06, 0.12), "Sinyal")
        p.box((s * 1.02, 1.08, -2.05), (0.3, 0.05, 1.4), "Koyu")  # çamurluk
    # tavan merdiveni
    for s in (1, -1):
        p.beam((s * 0.42, 2.92, bz0 + 0.1), (s * 0.42, 2.92, 0.2), 0.06, 0.06, "Krom")
        for z in (bz0 + 0.4, -1.0, 0.0):
            p.box((s * 0.42, 2.83, z), (0.05, 0.12, 0.05), "Koyu")
    z = bz0 + 0.25
    while z < 0.15:
        p.box((0, 2.92, z), (0.84, 0.035, 0.045), "Krom")
        z += 0.36
    # arka: basamak, tutamaklar, lambalar
    p.box((0, 0.6, bz0 - 0.12), (W - 0.4, 0.06, 0.3), "Koyu")
    for s in (1, -1):
        p.box((s * 0.95, 1.9, bz0 - 0.02), (0.05, 1.4, 0.04), "Krom")
        p.box((s * 0.85, 0.95, bz0 - 0.015), (0.28, 0.24, 0.03), "Stop")
        p.box((s * 0.85, 1.2, bz0 - 0.015), (0.28, 0.1, 0.03), "Sinyal")
    p.box((0, 1.78, bz0 - 0.01), (0.9, 1.3, 0.02), "Jant")
    p.box((0, 0.95, bz0 - 0.02), (0.5, 0.12, 0.02), "Plaka")
    p.box((0, 0.7, bz0 - 0.03), (W - 0.1, 0.14, 0.06), "Tampon")
    # ön
    for s in (1, -1):
        p.box((s * 0.85, 0.95, cz1 + 0.01), (0.3, 0.16, 0.06), "Far")
        p.box((s * (hw - 0.12), 0.72, L / 2 - 0.03), (0.14, 0.06, 0.06), "Sinyal")
        p.box((s * 0.55, 1.22, cz1 + 0.02), (0.16, 0.1, 0.04), "PolisKirmizi")  # ızgara flaşörleri
    p.box((0, 1.05, cz1 + 0.01), (1.1, 0.32, 0.05), "Koyu")
    for i in range(4):
        p.box((0, 0.93 + i * 0.08, cz1 + 0.035), (1.0, 0.02, 0.02), "Krom")
    p.box((0, 0.62, L / 2 - 0.08), (W - 0.12, 0.26, 0.2), "Krom")
    p.box((0, 0.6, L / 2 + 0.03), (0.46, 0.11, 0.012), "Plaka")
    for s in (1, -1):  # aynalar
        p.beam((s * (hw - 0.05), 2.05, 3.25), (s * (W / 2 - 0.04), 2.05, 3.25), 0.03, 0.03, "Koyu")
        p.box((s * (W / 2 - 0.04), 1.95, 3.25), (0.06, 0.34, 0.14), "Koyu")


def fire_cannon(p, c):
    """Su topu (ayrı nesne "cannon": oyun onu döndürür). Kökü dönme ekseni, namlu +Z'ye bakar."""
    p.cyl((0, 0.08, 0), 0.26, 0.16, "y", "Koyu", seg=14)
    p.cyl((0, 0.22, 0), 0.16, 0.14, "y", "Krom", seg=12)
    p.beam((0, 0.32, -0.12), (0, 0.42, 0.95), 0.13, 0.13, "Krom")
    p.cyl((0, 0.43, 1.0), 0.09, 0.14, "z", "Koyu", seg=10)


# ------------------------------------------------------------------ tekerlek

def wheel(car, mat, name, center, side):
    p = Part(car)
    r, w = car["wr"], car.get("tire_w", 0.24)
    p.cyl((0, 0, 0), r, w, "x", "Lastik", seg=16)
    p.cyl((side * (w / 2 + 0.004), 0, 0), r * 0.64, 0.012, "x", "Koyu", seg=16)
    p.cyl((side * (w / 2 + 0.008), 0, 0), r * 0.6, 0.012, "x", "Jant", seg=16)
    p.cyl((side * (w / 2 + 0.012), 0, 0), r * 0.46, 0.012, "x", "Koyu", seg=16)
    for k in range(5):
        a = 2 * math.pi * k / 5
        p.beam((side * (w / 2 + 0.014), 0, 0), (side * (w / 2 + 0.014), r * 0.5 * math.cos(a), r * 0.5 * math.sin(a)),
               r * 0.14, 0.014, "Jant")
    p.cyl((side * (w / 2 + 0.022), 0, 0), r * 0.16, 0.02, "x", "Krom", seg=8)
    p.cyl((-side * (w / 2 + 0.003), 0, 0), r * 0.5, 0.006, "x", "Koyu", seg=12)
    return p.to_object(name, mat, center)


CARS = {
    "sedan": dict(build=sedan, L=4.4, W=2.0, wr=0.36, wx=0.85, axles=(-1.35, 1.35), sill=0.32),
    "taxi": dict(build=taxi, L=4.4, W=2.0, wr=0.36, wx=0.85, axles=(-1.35, 1.35), sill=0.32, paint="TaksiSari",
                 paint_dark="TaksiSari"),
    "police": dict(build=police, L=4.4, W=2.0, wr=0.36, wx=0.85, axles=(-1.35, 1.35), sill=0.32, paint="Siyah",
                   paint_dark="Koyu", roof="Beyaz"),
    "hatchback-sports": dict(build=hatch, L=3.8, W=1.85, wr=0.33, wx=0.78, axles=(-1.15, 1.15), sill=0.3),
    "sedan-sports": dict(build=sport, L=4.5, W=2.05, wr=0.37, wx=0.9, axles=(-1.45, 1.45), sill=0.28, arch_gap=0.05,
                         tire_w=0.28),
    "truck": dict(build=pickup, L=5.0, W=2.05, wr=0.42, wx=0.88, axles=(-1.65, 1.65), sill=0.42, tire_w=0.28),
    "van": dict(build=van, L=5.2, W=2.1, wr=0.38, wx=0.9, axles=(-1.8, 1.8), sill=0.35),
    "delivery": dict(build=truck, L=7.6, W=2.45, wr=0.5, wx=1.02, axles=(-1.55, 2.65), sill=0.55, tire_w=0.32),
    "itfaiye": dict(build=fire, paint="Itfaiye", paint_dark="ItfaiyeKoyu", L=7.4, W=2.45, wr=0.48, wx=1.0, axles=(-1.95, 2.4), sill=0.55, tire_w=0.32,
                    extra=("cannon", fire_cannon, (0, 2.78, 0.95))),
}


def build(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    car = CARS[name]
    mat = make_palette()
    p = Part(car)
    car["build"](p, car)
    p.to_object("body", mat)
    if "extra" in car:
        nm, fn, at = car["extra"]
        q = Part(car)
        fn(q, car)
        q.to_object(nm, mat, at)
    for a in car["axles"]:
        fb = "front" if a > 0 else "back"
        for side, lr in ((1, "left"), (-1, "right")):
            wheel(car, mat, "wheel-%s-%s" % (fb, lr), (side * car["wx"], car["wr"], a), side)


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
    scene.render.resolution_x = 900
    scene.render.resolution_y = 560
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
    cam.ortho_scale = (hi - lo).length * 0.95
    # Blender: araç önü -Y (Godot +Z), sol +X
    for nm, d in (("on", Vector((0.75, -1.0, 0.55))), ("arka", Vector((-0.8, 1.0, 0.6)))):
        co.location = mid + d.normalized() * 12.0
        co.rotation_euler = (mid - co.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = "%s_%s.png" % (path_base, nm)
        bpy.ops.render.render(write_still=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name in CARS:
        if ONLY and name not in ONLY:
            continue
        build(name)
        export(os.path.join(OUT, name + ".glb"))
        body = bpy.data.objects["body"]
        print("ARAC_OK", name, len(body.data.polygons), "yuz")
        if PREVIEW:
            os.makedirs(PREVIEW, exist_ok=True)
            preview(os.path.join(PREVIEW, name))


if __name__ == "__main__":  # motosiklet.py bu dosyanın yardımcılarını kullanır
    main()
