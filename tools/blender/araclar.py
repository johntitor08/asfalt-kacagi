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

    def grid(self, rings, color, closed=False):
        """Aynı sayıda noktalı halkalar arasındaki yüzey. color(halka, kenar); None: yüz konmaz."""
        n = len(rings[0])
        vs = [[self.bm.verts.new(g(*v)) for v in ring] for ring in rings]
        fs = []
        for i in range(len(rings) - 1):
            for k in range(n if closed else n - 1):
                col = color(i, k) if callable(color) else color
                if col is None:
                    continue
                j = (k + 1) % n
                f = self.bm.faces.new((vs[i][k], vs[i][j], vs[i + 1][j], vs[i + 1][k]))
                self.paint_face(f, col)
                fs.append(f)
        return vs, fs

    def pad(self, xs, lo, hi, zf, color, d=1, depth=0.12, bev=0.015):
        """Öne (d=1) ya da arkaya (d=-1) bakan, kenarı pahlı levha: far, ızgara, tampon. xs boyunca bölünür,
        böylece burun kavisiyle birlikte bükülür. lo/hi: alt ve üst kenar (tek sayı ya da xs kadar liste)."""
        n = len(xs)
        lo = lo if isinstance(lo, (list, tuple)) else [lo] * n
        hi = hi if isinstance(hi, (list, tuple)) else [hi] * n
        sx = 1 if xs[-1] > xs[0] else -1

        def ring(z, b):
            out = []
            for i, x in enumerate(xs):
                e = b * sx * (1 if i == 0 else -1 if i == n - 1 else 0)
                out.append((x + e, lo[i] + b, z))
            for i in range(n - 1, -1, -1):
                e = b * sx * (1 if i == 0 else -1 if i == n - 1 else 0)
                out.append((xs[i] + e, hi[i] - b, z))
            return out
        vs, fs = self.grid([ring(zf - d * depth, 0), ring(zf - d * bev, 0), ring(zf, bev)], color, closed=True)
        last = vs[-1]
        for i in range(n - 1):
            f = self.bm.faces.new((last[i], last[i + 1], last[2 * n - 2 - i], last[2 * n - 1 - i]))
            self.paint_face(f, color(2, i) if callable(color) else color)
            fs.append(f)
        bmesh.ops.recalc_face_normals(self.bm, faces=fs)

    def to_object(self, name, mat, location=(0, 0, 0), smooth=0.0, warp=None):
        """smooth: bu açıdan (derece) yumuşak birleşen yüzler parlak yüzey gibi gölgelenir (0: düz yüzlü)."""
        me = bpy.data.meshes.new(name)
        if warp:
            for v in self.bm.verts:
                x, y, z = warp(v.co.x, v.co.z, -v.co.y)
                v.co = g(x, y, z)
        if smooth:
            bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=0.0004)
            bmesh.ops.dissolve_degenerate(self.bm, edges=self.bm.edges, dist=0.0002)
            lim = math.radians(smooth)
            for e in self.bm.edges:
                e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(math.pi) < lim
        self.bm.to_mesh(me)
        self.bm.free()
        for p in me.polygons:
            p.use_smooth = smooth > 0.0
        me.materials.append(mat)
        ob = bpy.data.objects.new(name, me)
        ob.location = g(*location)
        bpy.context.collection.objects.link(ob)
        if smooth:  # geniş yüzler düz kalsın, yansıma pahlarda kırılsın
            m = ob.modifiers.new("n", "WEIGHTED_NORMAL")
            m.keep_sharp = True
            bpy.context.view_layer.objects.active = ob
            bpy.ops.object.modifier_apply(modifier="n")
        return ob


def interp(prof, z):
    if z <= prof[0][0]:
        return prof[0][1]
    for (z0, y0), (z1, y1) in zip(prof, prof[1:]):
        if z0 <= z <= z1:
            return y0 + (y1 - y0) * (z - z0) / max(z1 - z0, 1e-6)
    return prof[-1][1]


# ------------------------------------------------------------------ gövde

def smooth01(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def lin(a, b, n):
    return [a + (b - a) * i / (n - 1) for i in range(n)]


class Shell:
    """Sac gövde: boyuna profil (omuz çizgisi) boyunca kapı eşiği, karakter çizgisi, omuz ve bombeli kaput
    kesitleri. Teker kemerleri kesiktir, çevreleri dışa kabarır."""

    def __init__(self, p, c, z0, z1, top, axles, crease=0.72, crown=0.05, wedge=0.0, flare=0.03, ends=(True, True)):
        self.p, self.c = p, c
        self.z0, self.z1, self.top, self.axles = z0, z1, top, axles
        self.hw = c["W"] / 2 - 0.045
        self.crease, self.crown, self.wedge, self.flare = crease, crown, wedge, flare
        self.R = c["wr"] + c.get("arch_gap", 0.07)
        self.ends = ends
        self._build()

    def section(self, z, s=0.0):
        """Sağ yarı kesit (x, y), alttan tepe ortasına. s: uçlarda içeri çekilme."""
        w, wr, R = self.hw - s, self.c["wr"], self.R
        yb, yt = self.c["sill"] + s * 0.6, interp(self.top, z) - s * 0.8
        yc = min(self.crease - self.wedge * z, yt - 0.16)
        cr = self.crown * min(1.0, 1.0 - s * 4)
        pts = [(w - 0.2, yb), (w - 0.05, yb + 0.012), (w - 0.03, yb + 0.085), (w - 0.012, yb + (yc - yb) * 0.5),
               (w, yc - 0.045), (w + 0.004, yc), (w - 0.028, yc + 0.03), (w - 0.042, (yc + yt) / 2 + 0.02),
               (w - 0.052, yt - 0.05), (w - 0.072, yt - 0.015), (w - 0.115, yt), (w - 0.3, yt + cr * 0.45),
               (w * 0.36, yt + cr * 0.88), (0.0, yt + cr)]
        out = []
        for i, (x, y) in enumerate(pts):
            for a in self.axles:
                d = z - a
                if abs(d) < R:
                    y = max(y, min(wr + math.sqrt(R * R - d * d), yt - 0.03)) if i < 9 else y
                if 0 < i < 9:
                    x += self.flare * smooth01((1.34 - math.hypot(d, y - wr) / R) / 0.3) * (1.0 if i > 1 else 0.6)
            out.append((x, y))
        return out

    def _stations(self):
        z0, z1 = self.z0, self.z1
        zs = {z for z, _ in self.top}
        for a in self.axles:
            for k in range(13):
                zs.add(a - self.R * math.cos(math.pi * k / 12))
            for k in (-1.3, -1.12, 1.12, 1.3):
                zs.add(a + k * self.R)
        z = z0
        while z < z1:
            zs.add(z)
            z += 0.3
        lo = z0 + (0.09 if self.ends[0] else 0.0)
        hi = z1 - (0.09 if self.ends[1] else 0.0)
        res = []
        for z in sorted(z for z in zs if lo < z < hi):
            if (not res or z - res[-1] > 0.02) and z - lo > 0.02 and hi - z > 0.02:
                res.append(z)
        a = [(z0, 0.055), (z0 + 0.02, 0.022), (lo, 0.0)] if self.ends[0] else [(z0, 0.0)]
        b = [(hi, 0.0), (z1 - 0.02, 0.022), (z1, 0.055)] if self.ends[1] else [(z1, 0.0)]
        return a + [(z, 0.0) for z in res] + b

    def _build(self):
        rings = []
        for z, s in self._stations():
            sec = self.section(z, s)
            rings.append([(x, y, z) for x, y in sec] + [(-x, y, z) for x, y in sec[-2::-1]])
        n = len(rings[0])

        def col(i, k):
            if k == n - 1:
                return "Alt"
            row = min(k, n - 2 - k)
            return "Alt" if row == 0 else "Koyu" if row == 1 else "P"
        vs, fs = self.p.grid(rings, col, closed=True)
        for ring in (vs[0], vs[-1]):  # uç yüzleri: yatay şeritler, kavis için enine bölünmüş
            nx = 9
            rows = []
            half = (n + 1) // 2
            for k in range(half - 1):
                a, b = ring[k], ring[n - 1 - k]
                rows.append([a] + [self.p.bm.verts.new(a.co.lerp(b.co, i / (nx - 1))) for i in range(1, nx - 1)] + [b])
            for k in range(len(rows) - 1):
                for i in range(nx - 1):
                    f = self.p.bm.faces.new((rows[k][i], rows[k][i + 1], rows[k + 1][i + 1], rows[k + 1][i]))
                    self.p.paint_face(f, "Koyu" if k < 2 else "P")
                    fs.append(f)
            f = self.p.bm.faces.new([v for v in rows[-1]] + [ring[half - 1]])
            self.p.paint_face(f, "P")
            fs.append(f)
        bmesh.ops.recalc_face_normals(self.p.bm, faces=fs)

    # -- yüzey üstündeki ayrıntılar
    def _off(self, sec, i, o):
        a, b = sec[max(i - 1, 0)], sec[min(i + 1, len(sec) - 1)]
        tx, ty = b[0] - a[0], b[1] - a[1]
        k = math.hypot(tx, ty) or 1.0
        return sec[i][0] + ty / k * o, sec[i][1] - tx / k * o

    def seam(self, z, i0=2, i1=10, w=0.013, color="Koyu", o=0.004):
        """Kapı aralığı: kesiti izleyen ince dikey çizgi (iki yanda)."""
        rings = []
        for dz in (-w / 2, w / 2):
            sec = self.section(z + dz)
            rings.append([self._off(sec, i, o) + (z + dz,) for i in range(i0, i1 + 1)])
        for s in (1, -1):
            self.p.grid([[(s * x, y, q) for x, y, q in (ring if s > 0 else ring[::1])] for ring in (rings if s > 0 else rings[::-1])], color)

    def cross(self, z, i0=10, w=0.014, color="Koyu", o=0.004):
        """Kaput ya da bagaj kapağının enine aralığı."""
        rings = []
        for dz in (w / 2, -w / 2):
            sec = self.section(z + dz)
            half = [self._off(sec, i, o) + (z + dz,) for i in range(i0, len(sec))]
            rings.append(half + [(-x, y, q) for x, y, q in half[-2::-1]])
        self.p.grid(rings, color)

    def along(self, za, zb, xa, xb, w=0.014, color="Koyu", o=0.004, n=7):
        """Üst yüzeyde boyuna çizgi (kaput kenarı, kaput kabartması); x a'dan b'ye değişir."""
        for s in (1, -1):
            rings = [[], []]
            for k in range(n):
                z = za + (zb - za) * k / (n - 1)
                x = xa + (xb - xa) * k / (n - 1)
                for j, dx in enumerate((-w / 2, w / 2)):
                    rings[j].append((s * (x + dx), self.y_at(z, x + dx) + o, z))
            self.p.grid(rings if s > 0 else rings[::-1], color)

    def y_at(self, z, x):
        sec = self.section(z)
        for (x0, y0), (x1, y1) in zip(sec[9:], sec[10:]):
            if x1 <= x <= x0:
                return y0 + (y1 - y0) * (x0 - x) / max(x0 - x1, 1e-6)
        return sec[-1][1]

    def x_at(self, z, y):
        sec = self.section(z)
        for (x0, y0), (x1, y1) in zip(sec[1:], sec[2:]):
            if y0 <= y <= y1:
                return x0 + (x1 - x0) * (y - y0) / max(y1 - y0, 1e-6)
        return sec[5][0]

    def handles(self, zs, y, color="P"):
        for s in (1, -1):
            for z in zs:
                x = self.x_at(z, y)
                self.p.box((s * (x + 0.002), y - 0.004, z), (0.012, 0.05, 0.2), "Koyu")
                self.p.box((s * (x + 0.014), y + 0.004, z), (0.022, 0.026, 0.17), color)

    def skirt(self, za, zb, color="Koyu"):
        for s in (1, -1):
            y = self.c["sill"]
            self.p.box((s * (self.hw - 0.02), y + 0.03, (za + zb) / 2), (0.07, 0.075, zb - za), color)


def glasshouse(p, sh, roof, wind, back, pillars, tumble=0.17, inset=0.075, bow=(0.12, 0.08), cant=0.05, crown=0.035,
               trim="Koyu", roof_col="R", base=None):
    """Kabin: roof = tavan çizgisi [(z, y)] arkadan öne; wind/back = ön ve arka camın tavanda bittiği z.
    pillars: [(z0, z1, renk)] yan camı bölen direkler. A direği camın kenarından kendiliğinden çıkar."""
    zs = {z for z, _ in roof} | {wind, back}
    for a, b, _ in pillars:
        zs |= {a, b}
    zs = sorted(z for z in zs if roof[0][0] <= z <= roof[-1][0])
    za, zb = roof[0][0], roof[-1][0]
    rings = []
    for z in zs:
        belt = (base if base is not None else interp(sh.top, z)) - 0.03
        t = max(interp(roof, z), belt + 0.012)
        wb = sh.hw - inset

        def xw(y):
            h = y - belt
            return wb - tumble * (h * 0.75 + h * h * 0.35)
        y1 = min(belt + 0.055, belt + (t - belt) * 0.35)
        yA = max(t - cant - 0.012, y1 + (t - y1) * 0.35)
        f = smooth01((z - (za + zb) / 2) / (zb - (za + zb) / 2)) if z > (za + zb) / 2 else 0.0
        b = smooth01(((za + zb) / 2 - z) / ((za + zb) / 2 - za)) if z < (za + zb) / 2 else 0.0
        half = [(xw(belt) + 0.004, belt - 0.05), (xw(y1) + 0.004, y1), (xw(yA), yA), (xw(t) - 0.018, t - 0.012 * min(1, (t - belt) * 8)),
                (xw(t) - 0.075, t), (xw(t) * 0.5, t + crown * 0.75 * min(1, (t - belt) * 3)), (0.0, t + crown * min(1, (t - belt) * 3))]
        out = []
        for x, y in half:
            q = (x / wb) ** 2
            out.append((x, y, z - bow[0] * f * q + bow[1] * b * q))
        rings.append(out + [(-x, y, q) for x, y, q in out[-2::-1]])
    n = len(rings[0])

    def col(i, k):
        row = min(k, n - 2 - k)
        m = (zs[i] + zs[i + 1]) / 2
        if row == 0:
            return trim
        if row == 1:
            for a, b, cl in pillars:
                if a <= m <= b:
                    return cl
            return "Cam"
        if row in (2, 3):
            return roof_col
        return "Cam" if m > wind or m < back else roof_col
    vs, fs = p.grid(rings, col)
    ends = []
    for ring in (vs[0], vs[-1]):
        f = p.bm.faces.new(ring)
        p.paint_face(f, "Koyu")
        ends.append(f)
    bmesh.ops.recalc_face_normals(p.bm, faces=fs + ends)
    return rings


def wing_mirrors(p, sh, y, z, color="P"):
    W = sh.c["W"] / 2
    for s in (1, -1):
        p.beam((s * (W - 0.2), y - 0.05, z), (s * (W - 0.1), y - 0.02, z + 0.01), 0.05, 0.03, "Koyu")
        rings = []
        for k, (dz, q) in enumerate(((-0.05, 1.0), (0.02, 1.0), (0.065, 0.6))):
            hx, hy = 0.075 * q, 0.058 * q
            cx = W - 0.075
            rings.append([(s * (cx + hx * a), y + 0.01 + hy * b, z + dz) for a, b in
                          ((-1, -0.7), (-0.8, -1), (0.8, -1), (1, -0.7), (1, 0.7), (0.8, 1), (-0.8, 1), (-1, 0.7))])
        vs, fs = p.grid(rings, color, closed=True)
        for ring, cl in ((vs[0], "Cam"), (vs[-1], color)):
            f = p.bm.faces.new(ring)
            p.paint_face(f, cl)
            fs.append(f)
        bmesh.ops.recalc_face_normals(p.bm, faces=fs)


def lamp(p, xa, xb, lo, hi, zf, d, lens="Far", split=0.0, rim=0.016, n=9):
    """Karartılmış çerçeve içinde far/stop. lo, hi: (iç uç, dış uç). split: iç kısımda sinyal payı."""
    for s in (1, -1):
        xs = lin(xa, xb, n)
        p.pad([s * x for x in xs], lin(lo[0], lo[1], n), lin(hi[0], hi[1], n), zf, "Siyah" if lens == "Far" else "Koyu", d, 0.1, 0.01)
        a, b = xa + rim, xb - rim
        cutx = a + (b - a) * split
        t = lambda x, e: e[0] + (e[1] - e[0]) * (x - xa) / (xb - xa)
        if split:
            xs = lin(a, cutx - 0.008, 3)
            p.pad([s * x for x in xs], [t(x, lo) + rim for x in xs], [t(x, hi) - rim for x in xs], zf + d * 0.008, "Sinyal", d, 0.05, 0.006)
        xs = lin(cutx, b, n)
        p.pad([s * x for x in xs], [t(x, lo) + rim for x in xs], [t(x, hi) - rim for x in xs], zf + d * 0.014, lens, d, 0.05, 0.006)


def slats(p, x, y0, y1, zf, n, color="Krom", d=1, h=0.012):
    for i in range(n):
        y = y0 + (y1 - y0) * (i + 0.5) / n
        p.pad(lin(-x, x, 7), y - h / 2, y + h / 2, zf, color, d, 0.03, 0.003)


def plate(p, y, zf, d):
    p.pad(lin(-0.26, 0.26, 3), y - 0.058, y + 0.058, zf, "Koyu", d, 0.03, 0.004)
    p.pad(lin(-0.25, 0.25, 3), y - 0.05, y + 0.05, zf + d * 0.006, "Plaka", d, 0.02, 0.003)


def exhausts(p, xs, y, zf, r=0.042):
    for x in xs:
        p.cyl((x, y, zf + 0.07), r, 0.18, "z", "Krom", seg=14, cap="Koyu")
        p.cyl((x, y, zf + 0.06), r * 0.75, 0.182, "z", "Koyu", seg=14)


def nose_warp(c, front, rear):
    """Burnu ve kuyruğu yukarıdan bakınca kavisli yapar. (başlangıç z, köşe geri çekilmesi, daralma, yatıklık, ref y)"""
    h = c["W"] / 2
    L = c["L"] / 2

    def fn(x, y, z):
        for par, d in ((front, 1), (rear, -1)):
            if par is None:
                continue
            zs, bow, taper, rake, yr = par
            if d * z <= zs:
                continue
            k = smooth01((d * z - zs) / (L - zs))
            z -= d * k * (bow * min(1.0, abs(x) / h) ** 2.6 + rake * max(0.0, y - yr))
            x *= 1.0 - taper * k * k
        return x, y, z
    return fn


# ------------------------------------------------------------------ araçlar

def sedan_like(p, c, police=False, taxi=False):
    L = c["L"] / 2
    top = [(-L, 0.9), (-1.95, 0.955), (-1.5, 0.965), (-0.6, 0.955), (0.6, 0.93), (1.2, 0.9), (1.7, 0.83), (2.0, 0.765), (L, 0.71)]
    sh = Shell(p, c, -L + 0.05, L - 0.05, top, c["axles"], crease=0.7, wedge=0.012)
    c["warp"] = nose_warp(c, (1.7, 0.3, 0.05, 0.16, 0.52), (1.72, 0.2, 0.05, 0.12, 0.6))
    roof = [(-1.72, 0.96), (-1.45, 1.09), (-1.1, 1.265), (-0.82, 1.385), (-0.55, 1.435), (-0.2, 1.462), (0.1, 1.455), (0.32, 1.425),
            (0.5, 1.36), (0.85, 1.165), (1.3, 0.9)]
    glasshouse(p, sh, roof, 0.4, -0.74, [(-1.72, -1.2, "P"), (-0.24, -0.13, "Siyah"), (1.02, 1.3, "Koyu")])
    for z in (0.93, -0.18, -0.93):
        sh.seam(z)
    if police:  # beyaz kapılar: sac yüzeyini izleyen kaplama
        for a, b in ((-0.92, -0.19), (-0.17, 0.92)):
            zs = lin(a, b, 5)
            rings = [[sh._off(sh.section(z), i, 0.003) + (z,) for i in range(2, 10)] for z in zs]
            for s in (1, -1):
                p.grid([[(s * x, y, z) for x, y, z in ring] for ring in (rings if s > 0 else rings[::-1])], "Beyaz")
    sh.handles((0.05, -0.72), 0.775, "Koyu" if police else "P")
    sh.skirt(-0.9, 0.9)
    wing_mirrors(p, sh, 1.0, 0.86, "Koyu" if police else "P")
    sh.cross(-1.76)
    sh.along(1.28, 2.0, 0.76, 0.7)
    sh.along(1.3, 1.98, 0.44, 0.33, w=0.03, color="PK", o=0.003)
    f, b = L - 0.05, -L + 0.05
    # ön yüz
    p.pad(lin(-0.4, 0.4, 7), 0.55, 0.685, f + 0.012, "Krom", 1, 0.08, 0.012)
    p.pad(lin(-0.385, 0.385, 7), 0.563, 0.672, f + 0.018, "Siyah", 1, 0.08, 0.006)
    slats(p, 0.375, 0.565, 0.67, f + 0.024, 3, "Koyu" if police else "Jant")
    lamp(p, 0.43, 0.94, (0.58, 0.625), (0.68, 0.735), f + 0.014, 1)
    p.pad(lin(-0.96, 0.96, 13), 0.35, 0.545, L, "P", 1, 0.32, 0.035)
    p.pad(lin(-0.5, 0.5, 7), 0.315, 0.405, L + 0.004, "Siyah", 1, 0.2, 0.01)
    p.pad(lin(-0.93, 0.93, 13), 0.265, 0.36, L - 0.02, "Koyu", 1, 0.3, 0.02)
    lamp(p, 0.62, 0.86, (0.375, 0.385), (0.43, 0.44), L + 0.004, 1, "Sinyal", rim=0.012, n=3)
    plate(p, 0.47, L + 0.008, 1)
    # arka yüz
    lamp(p, 0.42, 0.94, (0.7, 0.68), (0.8, 0.86), b - 0.014, -1, "Stop", split=0.22)
    p.pad(lin(-0.42, 0.42, 5), 0.775, 0.79, b - 0.016, "Krom", -1, 0.04, 0.004)
    plate(p, 0.685, b - 0.012, -1)
    p.pad(lin(-0.96, 0.96, 13), 0.36, 0.575, -L, "P", -1, 0.32, 0.035)
    p.pad(lin(-0.92, 0.92, 13), 0.265, 0.385, -L + 0.012, "Koyu", -1, 0.3, 0.02)
    exhausts(p, (0.58,), 0.3, -L)
    if taxi:
        p.pad(lin(-0.36, 0.36, 3), 1.475, 1.505, 0.02, "Koyu", 1, 0.3, 0.005)
        p.box((0, 1.575, -0.13), (0.66, 0.15, 0.22), "TaksiSari")
        p.box((0, 1.575, -0.13), (0.5, 0.085, 0.232), "Koyu")
        for i in range(18):
            z = -0.9 + i * 0.1
            for row, (a, q) in enumerate(((0.86, 0.905), (0.815, 0.86))):
                rings = []
                for zz in (z, z + 0.1):
                    rings.append([(sh.x_at(zz, y) + 0.004, y, zz) for y in (a, q)])
                for s in (1, -1):
                    p.grid([[(s * x, y, zz) for x, y, zz in ring] for ring in (rings if s > 0 else rings[::-1])],
                           "Koyu" if (i + row) % 2 == 0 else "Beyaz")
    if police:
        p.box((0, 1.5, -0.12), (1.06, 0.05, 0.26), "Koyu")
        for s, cl in ((1, "PolisKirmizi"), (-1, "PolisMavi")):
            p.box((s * 0.28, 1.57, -0.12), (0.5, 0.1, 0.24), cl)
        p.box((0, 1.57, -0.12), (0.08, 0.11, 0.25), "Koyu")
        for s in (1, -1):  # ön koruma demiri
            p.beam((s * 0.34, 0.3, L - 0.02), (s * 0.34, 0.76, L - 0.02), 0.05, 0.05, "Koyu")
        for y in (0.44, 0.74):
            p.beam((-0.36, y, L - 0.02), (0.36, y, L - 0.02), 0.05, 0.05, "Koyu")


def sedan(p, c):
    sedan_like(p, c)


def taxi(p, c):
    sedan_like(p, c, taxi=True)


def police(p, c):
    sedan_like(p, c, police=True)


def hatch(p, c):
    L = c["L"] / 2
    top = [(-L, 0.93), (-1.6, 0.985), (-0.6, 0.965), (0.4, 0.94), (0.95, 0.91), (1.4, 0.83), (1.7, 0.75), (L, 0.68)]
    sh = Shell(p, c, -L + 0.05, L - 0.05, top, c["axles"], crease=0.7, wedge=0.03)
    c["warp"] = nose_warp(c, (1.42, 0.3, 0.05, 0.2, 0.5), (1.45, 0.2, 0.05, 0.1, 0.55))
    roof = [(-1.79, 0.98), (-1.68, 1.12), (-1.5, 1.35), (-1.36, 1.455), (-1.0, 1.495), (-0.5, 1.515), (0.0, 1.505), (0.22, 1.47),
            (0.4, 1.395), (0.7, 1.2), (1.12, 0.92)]
    glasshouse(p, sh, roof, 0.3, -1.44, [(-1.79, -1.2, "P"), (-0.52, -0.4, "Siyah"), (0.86, 1.12, "Koyu")], bow=(0.12, 0.1))
    p.pad(lin(-0.6, 0.6, 7), 1.455, 1.495, -1.62, "P", -1, 0.3, 0.012)  # tavan ucu
    for z in (0.76, -0.72):
        sh.seam(z)
    sh.handles((-0.52,), 0.8)
    sh.skirt(-0.72, 0.72)
    wing_mirrors(p, sh, 1.0, 0.72)
    sh.along(1.1, 1.7, 0.68, 0.62)
    f, b = L - 0.05, -L + 0.05
    p.pad(lin(-0.36, 0.36, 7), 0.585, 0.635, f + 0.014, "Siyah", 1, 0.08, 0.008)
    lamp(p, 0.4, 0.86, (0.555, 0.59), (0.655, 0.705), f + 0.014, 1)
    p.pad(lin(-0.885, 0.885, 13), 0.33, 0.53, L, "P", 1, 0.3, 0.04)
    p.pad(lin(-0.56, 0.56, 7), 0.29, 0.425, L + 0.004, "Siyah", 1, 0.2, 0.012)
    slats(p, 0.54, 0.3, 0.415, L + 0.008, 3, "Koyu")
    p.pad(lin(-0.86, 0.86, 13), 0.245, 0.33, L - 0.02, "Koyu", 1, 0.3, 0.02)
    lamp(p, 0.62, 0.8, (0.36, 0.37), (0.43, 0.44), L + 0.004, 1, "Sinyal", rim=0.012, n=3)
    plate(p, 0.48, L + 0.008, 1)
    lamp(p, 0.55, 0.86, (0.72, 0.7), (0.86, 0.93), b - 0.014, -1, "Stop", split=0.25)
    plate(p, 0.7, b - 0.012, -1)
    p.pad(lin(-0.885, 0.885, 13), 0.34, 0.56, -L, "P", -1, 0.3, 0.04)
    p.pad(lin(-0.85, 0.85, 13), 0.245, 0.38, -L + 0.012, "Koyu", -1, 0.3, 0.02)
    exhausts(p, (0.52,), 0.285, -L, 0.04)


def sport(p, c):
    L = c["L"] / 2
    top = [(-L, 0.83), (-1.95, 0.87), (-1.45, 0.89), (-0.7, 0.83), (0.3, 0.785), (0.95, 0.815), (1.4, 0.835), (1.65, 0.8), (1.9, 0.69), (2.08, 0.6), (L, 0.52)]
    sh = Shell(p, c, -L + 0.05, L - 0.05, top, c["axles"], crease=0.6, wedge=0.05, crown=0.035, flare=0.045)
    c["warp"] = nose_warp(c, (1.72, 0.42, 0.06, 0.3, 0.42), (1.8, 0.2, 0.04, 0.1, 0.55))
    roof = [(-1.95, 0.87), (-1.6, 0.965), (-1.2, 1.075), (-0.8, 1.165), (-0.45, 1.215), (-0.1, 1.225), (0.12, 1.2), (0.3, 1.14),
            (0.7, 0.98), (1.12, 0.8)]
    glasshouse(p, sh, roof, 0.2, -0.62, [(-1.95, -0.72, "P"), (-0.72, -0.5, "Siyah"), (0.86, 1.12, "Siyah")], tumble=0.3, inset=0.1,
               bow=(0.2, 0.05))
    for y0, z0 in ((0.985, -1.55), (1.045, -1.32), (1.1, -1.09)):  # motor kapağı panjurları
        p.pad(lin(-0.42, 0.42, 5), y0, y0 + 0.025, z0 - 0.02, "Koyu", -1, 0.2, 0.004)
    sh.seam(0.86, 2, 10)
    sh.seam(-0.62, 2, 10)
    sh.handles((-0.42,), 0.7)
    sh.skirt(-0.95, 0.95)
    for s in (1, -1):  # yan hava girişi
        x = sh.x_at(-0.8, 0.6)
        p.solid([(s * (x + 0.012), 0.46, -0.72), (s * (x + 0.012), 0.72, -0.78), (s * (x + 0.02), 0.72, -0.98), (s * (x + 0.02), 0.48, -0.98),
                 (s * (x - 0.05), 0.46, -0.72), (s * (x - 0.05), 0.72, -0.78), (s * (x - 0.05), 0.72, -0.98), (s * (x - 0.05), 0.48, -0.98)],
                [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "Siyah")
    wing_mirrors(p, sh, 0.86, 0.72)
    sh.along(1.12, 2.02, 0.74, 0.6)
    sh.along(1.2, 1.7, 0.34, 0.3, w=0.13, color="Siyah", o=0.006)
    f, b = L - 0.05, -L + 0.05
    lamp(p, 0.46, 0.96, (0.455, 0.5), (0.505, 0.575), f + 0.014, 1, rim=0.01)
    p.pad(lin(-0.98, 0.98, 13), 0.25, 0.43, L, "P", 1, 0.34, 0.04)
    p.pad(lin(-0.42, 0.42, 7), 0.25, 0.375, L + 0.004, "Siyah", 1, 0.2, 0.012)
    slats(p, 0.4, 0.255, 0.37, L + 0.008, 3, "Koyu")
    for s in (1, -1):
        p.pad([s * x for x in lin(0.52, 0.86, 4)], lin(0.27, 0.28, 4), lin(0.375, 0.4, 4), L + 0.004, "Siyah", 1, 0.2, 0.012)
    p.pad(lin(-0.97, 0.97, 13), 0.19, 0.245, L + 0.0, "Koyu", 1, 0.4, 0.012)
    plate(p, 0.33, L + 0.012, 1)
    lamp(p, 0.3, 0.97, (0.69, 0.68), (0.745, 0.76), b - 0.014, -1, "Stop", rim=0.01)
    p.pad(lin(-0.3, 0.3, 5), 0.7, 0.735, b - 0.012, "Siyah", -1, 0.05, 0.005)
    p.pad(lin(-0.98, 0.98, 13), 0.35, 0.6, -L, "P", -1, 0.32, 0.04)
    p.pad(lin(-0.86, 0.86, 9), 0.22, 0.38, -L - 0.0, "Koyu", -1, 0.35, 0.02)
    for x in (-0.6, -0.36, -0.12, 0.12, 0.36, 0.6):  # difüzör
        p.box((x, 0.26, -L + 0.08), (0.02, 0.12, 0.2), "Siyah")
    plate(p, 0.49, -L - 0.006, -1)
    exhausts(p, (0.24, 0.35, -0.24, -0.35), 0.33, -L, 0.045)
    for s in (1, -1):  # arka kanat
        p.beam((s * 0.55, 0.86, -1.95), (s * 0.55, 1.03, -2.03), 0.04, 0.09, "Koyu")
    prof = [(-0.16, 0.0), (-0.1, 0.028), (0.06, 0.03), (0.14, 0.008), (0.06, -0.002), (-0.1, 0.004)]
    vs, fs = p.grid([[(x, 1.045 + dy + 0.02 * abs(x), -2.05 + dz) for dz, dy in prof] for x in lin(-0.9, 0.9, 9)], "P", closed=True)
    for ring in (vs[0], vs[-1]):
        fs.append(p.bm.faces.new(ring))
        p.paint_face(fs[-1], "P")
    bmesh.ops.recalc_face_normals(p.bm, faces=fs)
    for s in (1, -1):
        p.box((s * 0.91, 1.05, -2.06), (0.016, 0.15, 0.34), "P")


def pickup(p, c):
    L = c["L"] / 2
    top = [(-L, 1.06), (-0.5, 1.06), (0.9, 1.055), (1.4, 1.04), (2.0, 1.0), (2.3, 0.95), (L, 0.9)]
    sh = Shell(p, c, -L + 0.05, L - 0.05, top, c["axles"], crease=0.86, crown=0.06, flare=0.045)
    c["warp"] = nose_warp(c, (2.12, 0.2, 0.04, 0.06, 0.62), None)
    roof = [(-0.6, 1.07), (-0.57, 1.45), (-0.52, 1.78), (-0.42, 1.86), (0.0, 1.89), (0.4, 1.88), (0.62, 1.84), (0.78, 1.76), (1.1, 1.45), (1.5, 1.03)]
    glasshouse(p, sh, roof, 0.7, -0.5, [(-0.6, -0.36, "P"), (1.22, 1.5, "Koyu")], bow=(0.12, 0.02))
    for z in (1.1, -0.42):
        sh.seam(z)
    sh.handles((-0.2,), 0.95)
    for s in (1, -1):  # basamak
        p.box((s * (sh.hw - 0.01), 0.41, 0.3), (0.13, 0.05, 1.9), "Koyu")
    wing_mirrors(p, sh, 1.16, 1.02, "Koyu")
    sh.along(1.45, 2.3, 0.72, 0.68)
    sh.along(1.5, 2.28, 0.4, 0.36, w=0.03, color="PK", o=0.003)
    # kasa
    bz0, bz1, hw = -L + 0.07, -0.66, sh.hw - 0.055
    for s in (1, -1):
        p.box((s * (hw - 0.04), 1.2, (bz0 + bz1) / 2), (0.08, 0.32, bz1 - bz0), "P")
        p.box((s * (hw - 0.04), 1.37, (bz0 + bz1) / 2), (0.1, 0.03, bz1 - bz0 + 0.02), "Koyu")
    for z in (bz0 + 0.035, bz1):
        p.box((0, 1.2, z), (hw * 2 - 0.02, 0.32, 0.07), "P")
    p.box((0, 1.37, bz0 + 0.035), (hw * 2 - 0.1, 0.03, 0.09), "Koyu")
    p.box((0, 1.13, (bz0 + bz1) / 2), (hw * 2 - 0.14, 0.02, bz1 - bz0), "Koyu")
    for i in range(7):
        p.box((-0.72 + i * 0.24, 1.145, (bz0 + bz1) / 2), (0.05, 0.02, bz1 - bz0 - 0.05), "Tampon")
    for s in (1, -1):  # takla demiri
        p.beam((s * 0.7, 1.36, -0.78), (s * 0.66, 1.86, -0.72), 0.06, 0.06, "Koyu")
    p.beam((-0.67, 1.86, -0.72), (0.67, 1.86, -0.72), 0.06, 0.06, "Koyu")
    b, f = -L + 0.05, L - 0.05
    p.pad(lin(-0.3, 0.3, 3), 1.22, 1.28, bz0 - 0.012, "Koyu", -1, 0.03, 0.005)
    lamp(p, 0.76, 0.93, (0.86, 0.86), (1.3, 1.3), b - 0.014, -1, "Stop", n=3)
    p.pad(lin(-0.95, 0.95, 7), 0.5, 0.68, -L, "Krom", -1, 0.2, 0.03)
    plate(p, 0.79, b - 0.012, -1)
    exhausts(p, (0.68,), 0.43, -L + 0.1, 0.045)
    # ön yüz
    p.pad(lin(-0.55, 0.55, 7), 0.68, 0.905, f + 0.02, "Krom", 1, 0.08, 0.02)
    p.pad(lin(-0.5, 0.5, 7), 0.72, 0.87, f + 0.026, "Siyah", 1, 0.08, 0.008)
    slats(p, 0.5, 0.72, 0.87, f + 0.034, 2, "Krom", h=0.022)
    lamp(p, 0.57, 0.95, (0.7, 0.72), (0.89, 0.91), f + 0.014, 1)
    p.pad(lin(-0.98, 0.98, 13), 0.44, 0.665, L, "Koyu", 1, 0.3, 0.04)
    p.pad(lin(-0.8, 0.8, 11), 0.6, 0.655, L + 0.004, "Krom", 1, 0.1, 0.012)
    lamp(p, 0.62, 0.84, (0.49, 0.49), (0.56, 0.56), L + 0.004, 1, "Sinyal", rim=0.012, n=3)
    p.pad(lin(-0.4, 0.4, 5), 0.4, 0.47, L - 0.06, "Jant", 1, 0.2, 0.015)
    plate(p, 0.55, L + 0.006, 1)


def van(p, c):
    L = c["L"] / 2
    top = [(-L, 1.08), (1.4, 1.08), (1.9, 1.04), (2.2, 0.98), (2.4, 0.91), (L, 0.84)]
    sh = Shell(p, c, -L + 0.05, L - 0.05, top, c["axles"], crease=0.84, crown=0.05)
    c["warp"] = nose_warp(c, (2.22, 0.24, 0.04, 0.12, 0.6), (2.3, 0.07, 0.02, 0.0, 0.6))
    roof = [(-L + 0.06, 1.1), (-L + 0.08, 1.75), (-L + 0.13, 2.02), (-L + 0.24, 2.09), (-1.6, 2.12), (0.6, 2.12), (0.98, 2.08), (1.2, 1.98),
            (1.6, 1.56), (2.12, 0.99)]
    glasshouse(p, sh, roof, 1.08, -L + 0.12, [(-L, -2.2, "P"), (-1.32, -1.22, "Siyah"), (-0.2, -0.1, "Siyah"), (0.78, 0.9, "Siyah"),
                                            (1.72, 2.12, "Koyu")], tumble=0.09, inset=0.055, bow=(0.14, 0.03), cant=0.2)
    p.pad(lin(-0.68, 0.68, 5), 1.32, 1.86, -L + 0.045, "Cam", -1, 0.05, 0.02)
    p.pad(lin(-0.01, 0.01, 2), 0.62, 2.0, -L + 0.04, "Koyu", -1, 0.05, 0.003)
    for z in (1.5, 0.84, -0.3):
        sh.seam(z)
    sh.handles((1.0, -0.12), 0.95)
    for s in (1, -1):  # sürgülü kapı rayı
        x = sh.x_at(-1.0, 1.0)
        p.box((s * (x + 0.004), 1.0, -0.95), (0.014, 0.022, 1.25), "Koyu")
    sh.skirt(-1.33, 1.33)
    wing_mirrors(p, sh, 1.24, 1.62, "Koyu")
    for s in (1, -1):  # tavan rayları
        p.beam((s * 0.66, 2.165, -2.1), (s * 0.66, 2.165, 0.6), 0.04, 0.035, "Koyu")
        for z in (-2.05, -0.75, 0.55):
            p.box((s * 0.66, 2.13, z), (0.05, 0.06, 0.08), "Koyu")
    sh.along(2.12, 2.42, 0.74, 0.7, n=4)
    f, b = L - 0.05, -L + 0.05
    p.pad(lin(-0.46, 0.46, 7), 0.64, 0.79, f + 0.014, "Siyah", 1, 0.08, 0.012)
    slats(p, 0.45, 0.65, 0.78, f + 0.02, 3, "Jant")
    lamp(p, 0.5, 0.98, (0.655, 0.69), (0.79, 0.85), f + 0.014, 1)
    p.pad(lin(-1.0, 1.0, 13), 0.36, 0.615, L, "Tampon", 1, 0.3, 0.04)
    p.pad(lin(-0.55, 0.55, 7), 0.38, 0.45, L + 0.004, "Siyah", 1, 0.1, 0.01)
    lamp(p, 0.68, 0.88, (0.43, 0.43), (0.5, 0.5), L + 0.004, 1, "Sinyal", rim=0.012, n=3)
    plate(p, 0.53, L + 0.006, 1)
    lamp(p, 0.84, 0.98, (0.72, 0.72), (1.16, 1.16), b - 0.014, -1, "Stop", n=3)
    plate(p, 0.8, b - 0.02, -1)
    p.pad(lin(-1.0, 1.0, 7), 0.36, 0.58, -L, "Tampon", -1, 0.25, 0.04)
    exhausts(p, (0.7,), 0.34, -L + 0.08)


def truck_face(p, c, f, slat, bumper):
    """Kamyon ve itfaiye kabininin ön yüzü."""
    L, w = c["L"] / 2, c["W"] / 2
    p.pad(lin(-0.62, 0.62, 7), 0.92, 1.36, f + 0.014, "Siyah", 1, 0.08, 0.02)
    slats(p, 0.6, 0.94, 1.34, f + 0.024, 5, slat, h=0.03)
    lamp(p, 0.68, w - 0.08, (0.86, 0.88), (1.06, 1.12), f + 0.014, 1)
    p.pad(lin(-w + 0.05, w - 0.05, 13), 0.48, 0.8, L, bumper, 1, 0.3, 0.045)
    p.pad(lin(-0.6, 0.6, 7), 0.52, 0.6, L + 0.004, "Siyah", 1, 0.1, 0.012)
    lamp(p, 0.78, 1.02, (0.6, 0.6), (0.68, 0.68), L + 0.004, 1, "Sinyal", rim=0.012, n=3)
    plate(p, 0.7, L + 0.006, 1)


def truck(p, c):
    L, W = c["L"], c["W"]
    hw = W / 2 - 0.05
    cz0, cz1 = 1.6, L / 2 - 0.1
    top = [(1.6, 1.5), (3.2, 1.5), (3.5, 1.47), (3.7, 1.42)]
    sh = Shell(p, c, cz0, cz1, top, (2.65,), crease=1.2, crown=0.03, ends=(False, True))
    c["warp"] = nose_warp(c, (3.3, 0.16, 0.02, 0.05, 1.0), None)
    roof = [(1.62, 1.5), (1.63, 2.5), (1.7, 2.72), (1.85, 2.78), (2.7, 2.78), (2.98, 2.75), (3.14, 2.66), (3.36, 2.1), (3.6, 1.47)]
    glasshouse(p, sh, roof, 3.04, 1.0, [(1.6, 2.28, "P"), (3.42, 3.6, "Koyu")], tumble=0.05, inset=0.05, bow=(0.14, 0.0), cant=0.16)
    sh.seam(3.22, 5, 10)
    sh.seam(2.24, 6, 10)
    sh.handles((2.42,), 1.36)
    vs, fs = p.grid([[(x, y, z - 0.18 * (abs(x) / 1.0) ** 2) for z, y in ((2.95, 2.78), (2.7, 2.95), (2.35, 3.08), (1.9, 3.12), (1.75, 3.1), (1.75, 2.76))]
                     for x in lin(-0.98, 0.98, 9)], "P", closed=True)  # tavan rüzgârlığı
    for ring in (vs[0], vs[-1]):
        fs.append(p.bm.faces.new(ring))
        p.paint_face(fs[-1], "P")
    bmesh.ops.recalc_face_normals(p.bm, faces=fs)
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
    truck_face(p, c, cz1, "Krom", "Tampon")
    for s in (1, -1):  # aynalar
        p.beam((s * (hw - 0.05), 2.1, 3.35), (s * (W / 2 - 0.04), 2.1, 3.35), 0.03, 0.03, "Koyu")
        p.box((s * (W / 2 - 0.04), 2.0, 3.35), (0.06, 0.34, 0.14), "Koyu")
    p.box((-0.75, 2.0, 1.56), (0.1, 1.6, 0.1), "Krom")  # egzoz bacası


def fire(p, c):
    """İtfaiye aracı: önde kabin, arkada kepenkli ekipman gövdesi, tavanda merdiven ve tepe lambası."""
    L, W = c["L"], c["W"]
    hw = W / 2 - 0.05
    cz0, cz1 = 1.45, L / 2 - 0.1
    top = [(1.45, 1.46), (3.05, 1.46), (3.35, 1.43), (3.6, 1.38)]
    sh = Shell(p, c, cz0, cz1, top, (2.4,), crease=1.16, crown=0.03, ends=(False, True))
    c["warp"] = nose_warp(c, (3.2, 0.16, 0.02, 0.05, 1.0), None)
    roof = [(1.47, 1.46), (1.48, 2.42), (1.55, 2.62), (1.7, 2.68), (2.6, 2.68), (2.85, 2.65), (3.0, 2.56), (3.22, 2.02), (3.46, 1.43)]
    glasshouse(p, sh, roof, 2.9, 1.0, [(1.45, 1.62, "P"), (2.12, 2.22, "P"), (3.28, 3.46, "Koyu")], tumble=0.05, inset=0.05, bow=(0.14, 0.0),
               cant=0.14)
    rings = [[(sh.x_at(z, y) + 0.004, y, z) for y in (1.04, 1.14)] for z in lin(1.47, 3.4, 12)]
    for s in (1, -1):  # kabin şeridi
        p.grid([[(s * x, y, z) for x, y, z in ring] for ring in (rings if s > 0 else rings[::-1])], "Beyaz")
    for z in (3.06, 2.17):
        sh.seam(z, 6, 10)
    sh.handles((2.3, 1.62), 1.32)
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
    truck_face(p, c, cz1, "Krom", "Krom")
    for s in (1, -1):
        p.box((s * 0.78, 1.22, cz1 - 0.02), (0.16, 0.1, 0.06), "PolisKirmizi")  # ızgara flaşörleri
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

def lathe(p, side, prof, colors, seg=22):
    """x ekseni çevresinde döndürülmüş profil: prof [(x, yarıçap)], colors her aralığın rengi."""
    rings = [[(side * x, r * math.cos(2 * math.pi * k / seg), r * math.sin(2 * math.pi * k / seg)) for k in range(seg)] for x, r in prof]
    vs, fs = p.grid(rings, lambda i, k: colors[i], closed=True)
    for ring, cl in ((vs[0], colors[0]), (vs[-1], colors[-1])):
        fs.append(p.bm.faces.new(ring))
        p.paint_face(fs[-1], cl)
    bmesh.ops.recalc_face_normals(p.bm, faces=fs)


def wheel(car, mat, name, center, side):
    """Omuzlu lastik, çukur jant, kollar, fren diski, göbek kapağı. car["rim"]: kol sayısı, 0: çelik jant."""
    p = Part(car)
    r, w = car["wr"], car.get("tire_w", 0.24)
    h, n = w / 2, car.get("rim", 5)
    q = r * car.get("rim_r", 0.68)
    lathe(p, side, [(-h, q * 0.9), (-h, r * 0.9), (-h + 0.03, r * 0.985), (-h * 0.45, r), (h * 0.45, r), (h - 0.03, r * 0.985), (h, r * 0.9),
                    (h + 0.004, q * 1.05), (h - 0.004, q), (h - 0.012, q * 0.93), (h - 0.07, q * 0.88), (h - 0.075, 0.02)],
          ["Lastik"] * 8 + ["Jant", "Koyu", "Koyu"])
    if n:
        p.cyl((side * (h - 0.066), 0, 0), q * 0.62, 0.012, "x", "Tampon", seg=18)  # fren diski
        for k in range(n):
            a = 2 * math.pi * k / n
            ca, sa = math.cos(a), math.sin(a)
            w0, w1 = r * car.get("spoke", 0.11), r * car.get("spoke", 0.11) * 0.62

            def at(x, rr, t):
                return (side * x, rr * ca - t * sa, rr * sa + t * ca)
            o, x1 = h - 0.014, h - 0.05
            p.solid([at(o - 0.012, r * 0.1, -w1), at(o - 0.012, r * 0.1, w1), at(o, q * 0.95, w0), at(o, q * 0.95, -w0),
                     at(x1, r * 0.1, -w1), at(x1, r * 0.1, w1), at(x1, q * 0.95, w0), at(x1, q * 0.95, -w0)],
                    [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "Jant")
    else:  # çelik jant: tabak ve delikler
        lathe(p, side, [(h - 0.07, q * 0.9), (h - 0.03, q * 0.72), (h - 0.035, q * 0.45), (h - 0.0, q * 0.36), (h + 0.0, 0.02)], ["Jant"] * 4)
        for k in range(8):
            a = 2 * math.pi * k / 8
            p.cyl((side * (h - 0.032), q * 0.6 * math.cos(a), q * 0.6 * math.sin(a)), q * 0.09, 0.012, "x", "Koyu", seg=8)
    p.cyl((side * (h - 0.012), 0, 0), r * 0.13, 0.03, "x", "Krom" if n else "Koyu", seg=12)
    return p.to_object(name, mat, center, smooth=40.0)


CARS = {
    "sedan": dict(build=sedan, L=4.4, W=2.0, wr=0.36, wx=0.85, axles=(-1.35, 1.35), sill=0.32),
    "taxi": dict(build=taxi, L=4.4, W=2.0, wr=0.36, wx=0.85, axles=(-1.35, 1.35), sill=0.32, paint="TaksiSari",
                 paint_dark="TaksiSari"),
    "police": dict(build=police, L=4.4, W=2.0, wr=0.36, wx=0.85, axles=(-1.35, 1.35), sill=0.32, paint="Siyah",
                   paint_dark="Koyu", roof="Beyaz", rim=0),
    "hatchback-sports": dict(build=hatch, L=3.8, W=1.85, wr=0.33, wx=0.78, axles=(-1.15, 1.15), sill=0.3, rim=6, spoke=0.09),
    "sedan-sports": dict(build=sport, L=4.5, W=2.05, wr=0.37, wx=0.9, axles=(-1.45, 1.45), sill=0.28, arch_gap=0.05,
                         tire_w=0.28, rim=10, spoke=0.05, rim_r=0.74),
    "truck": dict(build=pickup, L=5.0, W=2.05, wr=0.42, wx=0.88, axles=(-1.65, 1.65), sill=0.42, tire_w=0.28, rim=6, spoke=0.12, rim_r=0.6),
    "van": dict(build=van, L=5.2, W=2.1, wr=0.38, wx=0.9, axles=(-1.8, 1.8), sill=0.35, rim=0),
    "delivery": dict(build=truck, L=7.6, W=2.45, wr=0.5, wx=1.02, axles=(-1.55, 2.65), sill=0.55, tire_w=0.32, rim=0),
    "itfaiye": dict(build=fire, paint="Itfaiye", paint_dark="ItfaiyeKoyu", L=7.4, W=2.45, wr=0.48, wx=1.0, axles=(-1.95, 2.4), sill=0.55, tire_w=0.32, rim=0,
                    extra=("cannon", fire_cannon, (0, 2.78, 0.95))),
}


def build(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    car = CARS[name]
    mat = make_palette()
    p = Part(car)
    car["build"](p, car)
    p.to_object("body", mat, smooth=34.0, warp=car.get("warp"))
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
