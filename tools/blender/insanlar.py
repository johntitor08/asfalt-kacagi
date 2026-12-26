# Asfalt Kaçağı: insan modelleri (oyuncu, polis, işçi, yayalar).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/insanlar.py -- [--sadece ad,ad]
# Önizleme oyunun kendi pozlarıyla alınır: tools/insan_onizleme.tscn
# Çıktı: assets/models/insanlar/<ad>.glb. Adlar hazır paketteki karakter adlarıyla aynıdır; ModelSet.char_path
# bu klasörde dosya varsa hazır paketin yerine onu yükler.
#
# Biçim (HumanModel'in beklediği):
#  - Tek derili ağ ("govde") ve bir iskelet. Ayak tabanı orijinde, yüz -Z'ye bakar, kollar yanda sarkar.
#  - Kemikler: kalca > gogus > bas, ve _sol/_sag: bacak > baldir > ayak, kol > onkol > el (el = parmaklar).
#    Bütün kemikler yukarı bakar: dinlenme dönüşleri birimdir, oyun dönüşü doğrudan yazar. Hareket dosyada yoktur.
#  - Renk dosyada yoktur: UV.x renk yuvasını (SLOTS), UV.y ton çarpanını (0.5 = aynen) verir; renkleri oyun
#    kişiye göre koyar (shaders/insan.gdshader).
# Koordinatlar Godot eksenindedir; g() Blender eksenine çevirir: (x, y, z) -> (x, -z, y).

import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.geometry import tessellate_polygon

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "insanlar")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = ARGS[ARGS.index("--sadece") + 1].split(",") if "--sadece" in ARGS else []

# Sıra HumanModel.SLOT_* ile aynı olmalı.
SLOTS = ["ten", "ust", "alt", "sac", "ayakkabi", "sapka", "ic", "aksan", "goz_aki", "goz", "dudak", "koyu", "metal", "taban", "yelek", "serit"]
SLOT = {n: i for i, n in enumerate(SLOTS)}
PART_HAIR, PART_HAT, PART_BEARD, PART_FACE = 1, 2, 3, 4  # saç, şapka, sakal bölgesi (yüzde renk), bıyık ve gözlük

HIP_Y, KNEE_Y, ANKLE_Y = 0.92, 0.49, 0.085
CHEST_Y, HEAD_Y = 1.08, 1.53
SHOULDER_Y, ELBOW_Y, WRIST_Y = 1.415, 1.145, 0.895
HEAD_K = 1.13  # baş gerçeğinden biraz iri: uzaktan yüz okunur


def g(p):
    return Vector((p[0], -p[2], p[1]))


def lerp(a, b, t):
    return a + (b - a) * t


def sm(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def table(rows, y):
    """rows: y'ye göre artan (y, değerler...). Aradaki değerleri yumuşak geçişle verir."""
    if y <= rows[0][0]:
        return rows[0][1:]
    for a, b in zip(rows, rows[1:]):
        if y <= b[0]:
            t = (y - a[0]) / (b[0] - a[0])
            return tuple(lerp(p, q, t) for p, q in zip(a[1:], b[1:]))
    return rows[-1][1:]


class Body:
    def __init__(self, c):
        self.c = c
        self.part = 0  # PART_*: oyunda gizlenip değiştirilebilen bölümler
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.dl = self.bm.verts.layers.deform.verify()
        self.bones = []
        self.fem = c.get("kadin", False)
        self.bulk = c.get("iri", 1.0)
        self.sx = (0.170 if self.fem else 0.190) * lerp(1.0, self.bulk, 0.6)  # omuz ekleminin x'i
        self.hx = 0.088 if self.fem else 0.092
        self._skeleton()

    def _skeleton(self):
        b = [("kalca", None, (0, HIP_Y, 0)), ("gogus", "kalca", (0, CHEST_Y, 0)), ("bas", "gogus", (0, HEAD_Y, 0.012))]
        for s, n in ((-1, "sol"), (1, "sag")):
            b += [("bacak_" + n, "kalca", (s * self.hx, HIP_Y, 0)), ("baldir_" + n, "bacak_" + n, (s * (self.hx + 0.004), KNEE_Y, 0)),
                  ("ayak_" + n, "baldir_" + n, (s * (self.hx + 0.006), ANKLE_Y, 0.012)),
                  ("kol_" + n, "gogus", (s * self.sx, SHOULDER_Y, 0)), ("onkol_" + n, "kol_" + n, (s * (self.sx + 0.014), ELBOW_Y, 0.004)),
                  ("el_" + n, "onkol_" + n, (s * (self.sx + 0.02), WRIST_Y - 0.075, -0.006))]
        self.bones = b
        self.bi = {n: i for i, (n, _, _) in enumerate(b)}

    # ---- temel çizim

    def vert(self, p, w):
        v = self.bm.verts.new(g(p))
        t = sum(w.values())
        for n, k in w.items():
            if k > 0.001:
                v[self.dl][self.bi[n]] = k / t
        return v

    def paint(self, f, col):
        name, tone = col if isinstance(col, tuple) else (col, 0.5)
        for lp in f.loops:
            lp[self.uv].uv = ((SLOT[name] + 0.5) / 16.0, 1.0 - (tone + self.part))
        f.smooth = True

    def face(self, vs, col):
        f = self.bm.faces.new(vs)
        self.paint(f, col)
        return f

    def loft(self, rings, col, weight, n=12, caps=(True, True), rot=0.0):
        """rings: aşağıdan yukarı (y, cx, cz, yarı_en, ön, arka[, üs]). col: ad ya da f(y, açı, x, z). Açı: 0 sağ, 90 arka, 270 ön."""
        rows = []
        for r in rings:
            y, cx, cz, rx, rf, rb = r[:6]
            e = 2.0 / (r[6] if len(r) > 6 else 2.2)
            row = []
            for k in range(n):
                a = math.tau * k / n + rot
                c, s = math.cos(a), math.sin(a)
                x = cx + rx * math.copysign(abs(c) ** e, c)
                z = cz + (rb if s > 0 else rf) * math.copysign(abs(s) ** e, s)
                p = (x, y, z)
                row.append((self.vert(p, weight(*p)), p))
            rows.append(row)
        new = []
        for i in range(len(rows) - 1):
            for k in range(n):
                j = (k + 1) % n
                q = [rows[i][k], rows[i][j], rows[i + 1][j], rows[i + 1][k]]
                m = [sum(p[1][d] for p in q) / 4 for d in range(3)]
                a = math.degrees(math.tau * (k + 0.5) / n + rot) % 360
                new.append(self.face([p[0] for p in q], col(m[1], a, m[0], m[2]) if callable(col) else col))
        for on, row, i in ((caps[0], rows[0], 0), (caps[1], rows[-1], -1)):
            if on:
                m = [sum(p[1][d] for p in row) / n for d in range(3)]
                new.append(self.face([p[0] for p in row], col(m[1], -1, m[0], m[2]) if callable(col) else col))
        bmesh.ops.recalc_face_normals(self.bm, faces=new)
        if not (caps[0] and caps[1]):  # ucu açık boruda dışarısı belli değildir
            out = 0.0
            for i in range(len(rows) - 1):
                for k in range(n):
                    f = new[i * n + k]
                    ax = (Vector(g((lerp(rings[i][1], rings[i + 1][1], 0.5), 0, lerp(rings[i][2], rings[i + 1][2], 0.5)))))
                    d = f.calc_center_median() - ax
                    d.z = 0.0
                    out += f.normal.dot(d) * f.calc_area()
            if out < 0:
                for f in new:
                    f.normal_flip()
        return new

    def solid(self, verts, faces, col, weight):
        vs = [self.vert(p, weight(*p)) for p in verts]
        fs = [self.face([vs[i] for i in f], col) for f in faces]
        bmesh.ops.recalc_face_normals(self.bm, faces=fs)
        for f in fs:
            f.smooth = False
        return fs

    def box(self, c, size, col, weight, taper=1.0, tilt=0.0):
        """tilt: ön yüzde (x-y düzleminde) dönme."""
        vs = []
        ca, sa = math.cos(tilt), math.sin(tilt)
        for sy in (-1, 1):
            k = taper if sy > 0 else 1.0
            for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                x, y = sx * size[0] / 2 * k, sy * size[1] / 2
                vs.append((c[0] + x * ca - y * sa, c[1] + x * sa + y * ca, c[2] + sz * size[2] / 2))
        return self.solid(vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], col, weight)

    def ball(self, c, r, col, weight, n=10, m=5):
        rings = []
        for i in range(m + 1):
            t = math.pi * (0.06 + 0.88 * i / m)
            s = math.sin(t)
            rings.append((c[1] - r[1] * math.cos(t), c[0], c[2], r[0] * s, r[2] * s, r[2] * s, 2.0))
        return self.loft(rings, col, weight, n)

    def patch(self, pts, col, off=0.006, thick=0.0):
        """Gövdenin önüne (z < 0) yapışan yassı parça: pts [(x, y)...]. Yüzeyden off kadar dışarıda durur."""
        w = self.w_torso
        self.conform(pts, col, lambda x, y: (x, y, self.front(x, y) - off), w, thick, 0.034)

    def conform(self, pts, col, place, w, thick, step):
        """2B çokgeni küçük üçgenlere bölüp her noktasını yüzeye oturtur; thick > 0 ise kenarlarını kapatır."""
        # kenarları böl
        ring = []
        for a, b in zip(pts, pts[1:] + pts[:1]):
            k = max(1, math.ceil(math.hypot(b[0] - a[0], b[1] - a[1]) / step))
            ring += [(lerp(a[0], b[0], t / k), lerp(a[1], b[1], t / k)) for t in range(k)]
        idx = tessellate_polygon([[Vector((x, y, 0)) for x, y in ring]])
        tri = [tuple(ring[i] for i in t) for t in idx]
        key = lambda q: (round(q[0], 6), round(q[1], 6))
        on = {frozenset((key(a), key(b))) for a, b in zip(ring, ring[1:] + ring[:1])}
        # içteki uzun kenarları ikiye böl (komşu üçgenler aynı kenarı aynı yerden böler)
        for _ in range(900):
            long, best = None, step * 1.35
            for t in tri:
                for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
                    d = math.hypot(a[0] - b[0], a[1] - b[1])
                    if d > best and frozenset((key(a), key(b))) not in on:
                        long, best = (key(a), key(b)), d
            if long is None:
                break
            out = []
            for t in tri:
                ks = [key(q) for q in t]
                if long[0] in ks and long[1] in ks:
                    c = next(q for q in t if key(q) not in long)
                    a, b = [q for q in t if key(q) in long]
                    m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
                    out += [(a, m, c), (m, b, c)]
                else:
                    out.append(t)
            tri = out
        vs = {}

        def v(q, dz=0.0):
            kk = (key(q), dz)
            if kk not in vs:
                x, y, z = place(*q)
                vs[kk] = self.vert((x, y, z + dz), w(x, y, z))
            return vs[kk]
        for t in tri:
            if abs((t[1][0] - t[0][0]) * (t[2][1] - t[0][1]) - (t[2][0] - t[0][0]) * (t[1][1] - t[0][1])) < 1e-9:
                continue
            f = self.face([v(q) for q in t], col)
            f.normal_update()
            if f.normal.dot(g((0, 0, -1))) < 0:
                f.normal_flip()
        if thick > 0.0:
            n = len(ring)
            cx, cy = sum(q[0] for q in ring) / n, sum(q[1] for q in ring) / n
            area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:] + ring[:1]))
            vs = {}  # kenar ayrı noktalarla: gölgesi keskin kalsın
            for a, b in zip(ring, ring[1:] + ring[:1]):
                f = self.face([v(a), v(b), v(b, thick), v(a, thick)], col)
                f.smooth = False
                f.normal_update()
                out = Vector((b[1] - a[1], 0, -(b[0] - a[0]))) * (1 if area > 0 else -1)
                if f.normal.dot(out) < 0:
                    f.normal_flip()

    # ---- ağırlıklar

    def w_torso(self, x, y, z):
        t = sm(0.98, 1.17, y)
        return {"kalca": 1 - t, "gogus": t}

    def w_leg(self, s):
        n = "sol" if s < 0 else "sag"

        def w(x, y, z):
            hip = sm(0.82, 0.95, y) * 0.75
            shin = 1.0 - sm(KNEE_Y - 0.05, KNEE_Y + 0.05, y)
            foot = 1.0 - sm(ANKLE_Y, ANKLE_Y + 0.05, y)
            return {"kalca": hip, "bacak_" + n: (1 - hip) * (1 - shin), "baldir_" + n: shin * (1 - foot * 0.5), "ayak_" + n: shin * foot * 0.5}
        return w

    def w_arm(self, s):
        n = "sol" if s < 0 else "sag"

        def w(x, y, z):
            fore = 1.0 - sm(ELBOW_Y - 0.04, ELBOW_Y + 0.04, y)
            top = sm(SHOULDER_Y - 0.03, SHOULDER_Y + 0.035, y) * 0.5
            return {"gogus": top, "kol_" + n: (1 - fore) * (1 - top), "onkol_" + n: fore}
        return w

    @staticmethod
    def one(name):
        return lambda x, y, z: {name: 1.0}

    # ---- gövde

    def torso_rows(self):
        b = self.bulk
        belly = self.c.get("gobek", 0.0)
        if self.fem:  # (y, yarı en, ön, arka, z)
            rows = [(0.90, 0.172, 0.112, 0.130, 0.0), (0.97, 0.166, 0.106, 0.118, 0.0), (1.04, 0.142, 0.094, 0.096, 0.0), (1.11, 0.130, 0.092, 0.086, 0.0),
                    (1.18, 0.138, 0.108, 0.092, 0.0), (1.25, 0.152, 0.134, 0.100, 0.0), (1.31, 0.160, 0.132, 0.104, 0.0), (1.38, 0.172, 0.104, 0.100, 0.0),
                    (1.43, 0.160, 0.080, 0.088, 0.004), (1.468, 0.098, 0.062, 0.072, 0.010), (1.49, 0.056, 0.050, 0.058, 0.014)]
        else:
            rows = [(0.90, 0.168, 0.112, 0.118, 0.0), (0.97, 0.168, 0.112, 0.112, 0.0), (1.04, 0.163, 0.112, 0.104, 0.0), (1.11, 0.164, 0.114, 0.102, 0.0),
                    (1.18, 0.174, 0.120, 0.108, 0.0), (1.25, 0.186, 0.128, 0.114, 0.0), (1.31, 0.194, 0.130, 0.118, 0.0), (1.38, 0.200, 0.118, 0.114, 0.0),
                    (1.43, 0.186, 0.092, 0.100, 0.004), (1.472, 0.118, 0.070, 0.080, 0.010), (1.495, 0.064, 0.056, 0.064, 0.014)]
        out = []
        for y, w, f, k, z in rows:
            bl = belly * math.exp(-((y - 1.06) / 0.11) ** 2)
            out.append((y, w * b + bl * 0.35, f * b + bl, k * b, z))
        return out

    def front(self, x, y):
        """Gövdenin ön yüzeyinin z'si."""
        w, f, _, z = table(self.trows, y)
        u = min(abs(x) / w, 0.98)
        return z - f * (1 - u ** 2.5) ** (1 / 2.5)

    def torso(self):
        c = self.c
        kind = c["ust"]
        grow = {"ceket": 1.05, "takim": 1.05, "blazer": 1.04, "kapuson": 1.08, "palto": 1.05, "hirka": 1.04, "kazak": 1.05}.get(kind, 1.0)
        rows = [(y, w * grow, f * grow, b * grow, z) for y, w, f, b, z in self.torso_rows()]
        self.trows = rows
        hem = {"tisort": 0.945, "forma": 0.945, "elbise": 0.93, "palto": 0.93, "takim": 0.875, "blazer": 0.89, "ceket": 0.93, "polis": 0.985, "tulum": 0.96}.get(kind, 0.93)
        ys = [hem, hem + 0.022] + [y for y in (0.99, 1.04, 1.08, 1.12, 1.18, 1.25, 1.31, 1.38, 1.43, 1.47, 1.493) if y > hem + 0.035]
        flare = 0.012 if kind in ("tisort", "forma", "takim", "blazer", "gomlek") else 0.004
        rings = []
        for y in ys:
            w, f, b, z = table(rows, y)
            k = flare * (1 - sm(hem, hem + 0.14, y)) + 0.006
            rings.append((y, 0, z, w + k, f + k, b + k, 2.5))
        cuff = kind in ("kapuson", "ceket", "kazak", "polis")

        def col(y, a, x, z):
            if cuff and y < hem + 0.02:
                return ("koyu", 0.5) if kind == "polis" else ("ust", 0.38)
            if kind == "isci" and (1.05 < y < 1.08 or 1.25 < y < 1.31):
                return "serit"
            if kind == "isci":
                return "yelek"
            return "ust"
        self.loft(rings, col, self.w_torso, 16, (True, False))
        # boyun
        nw = 0.046 if self.fem else 0.055 * lerp(1, self.bulk, 0.6)
        neck_w = lambda x, y, z: {"gogus": 1 - sm(1.49, 1.54, y), "bas": sm(1.49, 1.54, y)}
        self.loft([(1.44, 0, 0.012, nw * 1.35, nw * 1.2, nw * 1.35, 2), (1.49, 0, 0.012, nw * 1.08, nw * 1.02, nw * 1.12, 2),
                   (1.53, 0, 0.010, nw, nw, nw * 1.05, 2), (1.58, 0, 0.012, nw, nw * 0.98, nw * 1.05, 2)], "ten", neck_w, 12, (False, False))

    def collar(self, col, h=0.03, r=1.0, y0=1.476, gap=0.0):
        """Boynu saran yaka bandı; gap > 0 ise önü açık."""
        nw = (0.054 if self.fem else 0.063) * lerp(1, self.bulk, 0.6) * r
        n = 14
        rows = []
        for i, (y, k) in enumerate(((y0 - 0.012, 1.22), (y0 + h, 1.0), (y0 + h - 0.004, 0.86))):
            row = []
            for j in range(n + 1):
                a = math.radians(-90 + gap) + math.radians(360 - 2 * gap) * j / n
                dip = 0.014 * max(0.0, -math.sin(a))
                p = (nw * k * math.cos(a), y - dip, 0.012 + nw * k * 1.03 * math.sin(a))
                row.append(self.vert(p, {"gogus": 1.0}))
            rows.append(row)
        fs = []
        for i in range(2):
            for j in range(n):
                fs.append(self.face([rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]], col))
        bmesh.ops.recalc_face_normals(self.bm, faces=fs)
        up = sum((f.normal for f in fs[:n]), Vector())
        f0 = fs[n // 2]
        out = f0.calc_center_median() - g((0, y0, 0.012))
        if f0.normal.dot(out) < 0:
            for f in fs:
                f.normal_flip()

    # ---- bacak, etek, ayakkabı

    def legs(self):
        c = self.c
        kind = c.get("alt", "pantolon")
        k = lerp(1.0, self.bulk, 0.6) * (0.95 if self.fem else 1.0)
        skirt = kind in ("etek", "uzun_etek")
        # leğen
        rows = self.torso_rows()
        pel = []
        for y, s in ((0.835, 0.62), (0.865, 0.86), (0.90, 0.975), (0.95, 0.985), (1.0, 0.985), (1.03, 0.95)):
            w, f, b, z = table(rows, y)
            pel.append((y, 0, z, w * s, f * s, b * s, 2.4))
        self.loft(pel, lambda y, a, x, z: ("koyu", 0.5) if (0.985 < y < 1.02 and c.get("kemer", True)) else "alt", lambda x, y, z: {"kalca": 1.0}, 14, (True, True))
        if c.get("kemer", True) and c["ust"] in ("polis", "gomlek"):
            self.patch([(-0.018, 0.988), (0.018, 0.988), (0.018, 1.012), (-0.018, 1.012)], "metal", 0.008, 0.01)
        slim = {"esofman": 1.06, "kot": 0.96}.get(kind, 1.0) * k
        cuff_y = 0.095
        for s in (-1, 1):
            w = self.w_leg(s)
            hx = self.hx
            leg_col = "ten" if kind == "etek" else ("alt", 0.5)
            lk = 0.86 if skirt else 1.0
            rings = [(cuff_y - 0.018, hx + 0.008, 0.016, 0.060, 0.064, 0.066), (cuff_y + 0.02, hx + 0.007, 0.015, 0.058, 0.060, 0.064), (0.20, hx + 0.005, 0.012, 0.055, 0.055, 0.063),
                     (0.32, hx + 0.004, 0.008, 0.055, 0.053, 0.070), (0.42, hx + 0.004, 0.003, 0.058, 0.058, 0.064), (0.455, hx + 0.004, 0, 0.060, 0.062, 0.062),
                     (0.49, hx + 0.004, -0.002, 0.062, 0.066, 0.062), (0.525, hx + 0.003, -0.002, 0.065, 0.068, 0.064), (0.60, hx + 0.002, 0, 0.071, 0.074, 0.072),
                     (0.72, hx, 0, 0.080, 0.084, 0.086), (0.82, hx - 0.002, 0, 0.086, 0.092, 0.098), (0.89, hx - 0.006, 0, 0.082, 0.094, 0.104), (0.95, hx - 0.018, 0, 0.066, 0.080, 0.088)]
            rs = []
            for y, x, z, rx, rf, rb in rings:
                q = slim * lk
                if skirt and y < 0.45:
                    q *= 0.80
                rs.append((y, s * x, z, rx * q, rf * q, rb * q, 2.15))

            def col(y, a, x, z, s=s):
                if kind == "esofman" and (a < 14 or a > 346 if s > 0 else 166 < a < 194):
                    return "serit"
                if kind == "sort":  # futbol: konç, halkası ve çıplak diz (şort ayrı katman)
                    return ("ten" if y > 0.43 else ("aksan" if y > 0.375 else "ic"))
                if kind != "etek" and y < cuff_y + 0.012:
                    return ("alt", 0.42)
                return leg_col
            self.loft(rs, col, w, 12, (True, False), rot=math.radians(-15))
            if kind == "sort":
                top = [(y, s * x, z, rx * k + 0.004 + 0.020 * (1 - sm(0.56, 0.86, y)), rf * k + 0.004 + 0.018 * (1 - sm(0.56, 0.86, y)), rb * k + 0.004 + 0.016 * (1 - sm(0.56, 0.86, y)), 2.15)
                       for y, x, z, rx, rf, rb in [(0.555, hx + 0.004, 0, 0.069, 0.072, 0.069), (0.585, hx + 0.003, 0, 0.070, 0.073, 0.071), *rings[8:]]]
                self.loft(top, lambda y, a, x, z, s=s: "aksan" if y < 0.572 or (a < 14 or a > 346 if s > 0 else 166 < a < 194) else "alt", w, 12, (True, False), rot=math.radians(-15))
            self.shoe(s)
        if skirt:
            y0 = 0.52 if kind == "etek" else 0.20
            fl = 1.0 if kind == "etek" else 0.72
            slot = "ust" if c["ust"] in ("elbise", "palto") else "alt"

            def ws(x, y, z):
                t = 1 - sm(0.80, 0.98, y)
                side = sm(-0.10, 0.10, x)
                sh = (1.0 - sm(KNEE_Y - 0.12, KNEE_Y + 0.06, y)) * 0.8
                return {"kalca": 1 - t, "bacak_sol": t * (1 - side) * (1 - sh), "bacak_sag": t * side * (1 - sh), "baldir_sol": t * (1 - side) * sh, "baldir_sag": t * side * sh}
            rs = []
            for i in range(9):
                y = lerp(y0, 1.0, i / 8)
                w, f, b, z = table(self.trows, max(y, 0.93))
                e = max(0.0, 0.93 - y)
                rs.append((y, 0, z, w + 0.006 + e * 0.20 * fl, f + 0.008 + e * 0.22 * fl, b + 0.006 + e * 0.18 * fl, 2.2))
            self.loft(rs, lambda y, a, x, z: (slot, 0.42) if y < y0 + 0.05 else slot, ws, 18, (True, False))

    def shoe(self, s):
        """Topuktan (+Z) buruna (-Z) uzanan ayakkabı; tabanı ayrı renkte."""
        kind = self.c.get("ayakkabi", "spor")
        w = self.one("ayak_sol" if s < 0 else "ayak_sag")
        cx = s * (self.hx + 0.012)
        k = 0.9 if self.fem else 1.0
        sole = 0.024 if kind in ("spor", "bot") else 0.016
        # (z, yarı en, üst yükseklik)
        sec = [(0.090, 0.026, 0.078), (0.076, 0.039, 0.102), (0.035, 0.044, 0.116), (-0.01, 0.045, 0.108), (-0.055, 0.049, 0.084), (-0.105, 0.053, 0.067), (-0.150, 0.048, 0.057), (-0.182, 0.030, 0.046)]
        if kind == "bot":
            sec = [(z, h, t + (0.03 if z > -0.02 else 0.004)) for z, h, t in sec]
        if kind == "klasik":
            sec = [(z * (1.04 if z < 0 else 1), h * 0.93, t * 0.94) for z, h, t in sec]
        rows = []
        for z, hw, top in sec:
            x = cx + s * (0.006 * max(0.0, -z) / 0.17)
            hw *= k
            z *= lerp(1, k, 0.8)
            prof = [(-hw * 0.96, 0.0), (hw * 0.96, 0.0), (hw * 1.04, sole), (hw * 0.98, lerp(sole, top, 0.55)), (hw * 0.55, top), (-hw * 0.55, top), (-hw * 0.98, lerp(sole, top, 0.55)), (-hw * 1.04, sole)]
            rows.append([self.vert((x + px, py, z), w(0, 0, 0)) for px, py in prof])
        fs = []
        for i in range(len(rows) - 1):
            for j in range(8):
                q = (j + 1) % 8
                col = ("taban", 0.5) if j in (0, 1, 7) else "ayakkabi"
                if kind == "spor" and j == 4 and i in (3,):
                    col = "taban"  # bağcık
                fs.append(self.face([rows[i][j], rows[i][q], rows[i + 1][q], rows[i + 1][j]], col))
        fs.append(self.face(rows[0], "ayakkabi"))
        fs.append(self.face(rows[-1], "ayakkabi"))
        bmesh.ops.recalc_face_normals(self.bm, faces=fs)

    # ---- kol ve el

    def arms(self):
        c = self.c
        kind = c["ust"]
        short = kind in ("tisort", "isci", "forma") or c.get("kisa_kol", False)
        sleeve = "ic" if kind == "isci" else "ust"
        k = lerp(1.0, self.bulk, 0.8) * (0.86 if self.fem else 1.0)
        fat = {"ceket": 1.10, "takim": 1.07, "blazer": 1.05, "kapuson": 1.15, "palto": 1.10, "hirka": 1.06, "kazak": 1.09}.get(kind, 1.0)
        for s in (-1, 1):
            w = self.w_arm(s)
            x0 = self.sx
            rows = [(WRIST_Y - 0.008, 0.020, -0.004, 0.030), (0.93, 0.019, -0.002, 0.034), (1.00, 0.017, 0.001, 0.042), (1.07, 0.015, 0.003, 0.047), (1.11, 0.014, 0.004, 0.047), (1.145, 0.014, 0.005, 0.047),
                    (1.18, 0.012, 0.004, 0.049), (1.24, 0.008, 0.001, 0.0525), (1.31, 0.003, 0, 0.0555), (1.36, -0.003, 0, 0.0555), (1.40, -0.013, 0.002, 0.0505), (1.430, -0.030, 0.004, 0.0385), (1.450, -0.056, 0.006, 0.019)]
            end = 1.235 if short else WRIST_Y + 0.004
            # ten (ya da kolun altındaki bölüm)
            skin = [(y, s * (x0 + dx), dz, r * k * 0.94, r * k * 0.98, r * k * 0.98, 2.1) for y, dx, dz, r in rows if y < 1.32] if short else \
                   [(y, s * (x0 + dx), dz, r * k * 0.95, r * k * 1.02, r * k * 1.02, 2.1) for y, dx, dz, r in rows[:3]]
            self.loft(skin, "ten", w, 10, (True, False))
            ys = [end, end + 0.02] + [r[0] for r in rows if r[0] > end + 0.035]
            sl = []
            for y in ys:
                dx, dz, r = table([(q[0], q[1], q[2], q[3]) for q in rows], y)
                loose = 0.007 if short else 0.0035
                q = r * k * lerp(fat, 1.0, sm(1.30, 1.42, y)) + loose * (1 + 1.2 * (1 - sm(end, end + 0.2, y)))
                sl.append((y, s * (x0 + dx), dz, q, q * 1.05, q * 1.05, 2.1))
            cuff = kind in ("kapuson", "ceket", "kazak", "polis", "gomlek", "hirka")

            def col(y, a, x, z, s=s):
                if y < end + 0.022 and kind == "forma":
                    return "aksan"
                if y < end + 0.018 and cuff:
                    return (sleeve, 0.38)
                if kind == "esofman" and (a < 20 or a > 340 if s > 0 else 160 < a < 200):
                    return "serit"
                return sleeve
            self.loft(sl, col, w, 12, (True, True), rot=0.0)
            if kind in ("takim",):  # gömlek manşeti
                dx, dz, r = table([(q[0], q[1], q[2], q[3]) for q in rows], end)
                self.loft([(end - 0.012, s * (x0 + dx), dz, r * k * 1.06, r * k * 1.1, r * k * 1.1), (end + 0.01, s * (x0 + dx), dz, r * k * 1.06, r * k * 1.1, r * k * 1.1)], "ic", w, 10, (True, False))
            if kind == "polis":
                self.box((s * (x0 + 0.062), 1.33, 0), (0.008, 0.05, 0.05), "aksan", self.one("kol_sol" if s < 0 else "kol_sag"))
            self.hand(s)

    def hand(self, s):
        """Avuç içe bakar; dört parmak tek kemikte ("el"), başparmak önde."""
        n = "sol" if s < 0 else "sag"
        fore, fing = "onkol_" + n, "el_" + n
        k = 0.9 if self.fem else 1.0
        x0 = self.sx + 0.020
        yk = WRIST_Y - 0.075

        def w(x, y, z):
            t = 1.0 - sm(yk - 0.012, yk + 0.012, y)
            return {fore: 1 - t, fing: t}
        palm = [(yk - 0.004, s * x0, -0.006, 0.0155 * k, 0.041 * k, 0.037 * k, 3.0), (yk + 0.03, s * x0, -0.005, 0.0185 * k, 0.041 * k, 0.036 * k, 3.0),
                (yk + 0.055, s * x0, -0.003, 0.020 * k, 0.034 * k, 0.032 * k, 2.6), (WRIST_Y + 0.012, s * x0, -0.002, 0.023 * k, 0.026 * k, 0.026 * k, 2.2)]
        self.loft(palm, "ten", w, 10, (True, True))
        for i in range(4):
            z = -0.006 + (-0.031 + i * 0.0205) * k
            ln = (0.066, 0.074, 0.070, 0.056)[i] * k
            r = 0.0102 * k
            f = [(yk - ln, s * (x0 - 0.010), z, r * 0.7, r * 0.7, r * 0.7), (yk - ln * 0.55, s * (x0 - 0.004), z, r, r, r), (yk + 0.006, s * x0, z, r * 1.1, r * 1.05, r * 1.05)]
            self.loft(f, "ten", w, 6, (True, False))
        t = [(yk - 0.018, s * (x0 - 0.008), -0.063 * k, 0.0085, 0.009, 0.009), (yk + 0.012, s * (x0 - 0.004), -0.054 * k, 0.0115, 0.0125, 0.0125), (yk + 0.05, s * (x0 - 0.001), -0.028 * k, 0.0125, 0.014, 0.014)]
        self.loft(t, "ten", self.one(fore), 7, (True, True))

    # ---- baş

    HEAD = [  # (y, yarı en, ön, arka) baş ekseni z = 0.012
        (1.536, 0.026, 0.076, 0.004), (1.545, 0.042, 0.090, 0.028), (1.562, 0.053, 0.0955, 0.058), (1.585, 0.0625, 0.0945, 0.078), (1.612, 0.0695, 0.0925, 0.092), (1.640, 0.0745, 0.0915, 0.101),
        (1.664, 0.0765, 0.0895, 0.105), (1.688, 0.0785, 0.0925, 0.107), (1.715, 0.0780, 0.0900, 0.105), (1.742, 0.0710, 0.0800, 0.096), (1.766, 0.0550, 0.0600, 0.078), (1.782, 0.0320, 0.0340, 0.048), (1.788, 0.012, 0.012, 0.022)]

    def hp(self, x, y, z):
        """Baş noktasını (iri baş ölçeğiyle) model uzayına koyar."""
        jaw = 0.94 if self.fem else 1.0
        kx = lerp(jaw, 1.0, sm(1.56, 1.66, y))
        return (x * HEAD_K * kx, 1.536 + (y - 1.536) * HEAD_K, 0.012 + (z - 0.012) * HEAD_K)

    def head_front(self, x, y, off=0.0):
        w, f, _ = table(self.HEAD, y)
        u = min(abs(x) / w, 0.99)
        return 0.012 - (f + off) * (1 - u ** 2.25) ** (1 / 2.25)

    def head_ring(self, y, grow=0.0):
        w, f, b = table(self.HEAD, y)
        return (w + grow, f + grow, b + grow)

    def hsolid(self, verts, faces, col, outward=False):
        """Başa eklenen parça; açık yüzeylerde yüzler baştan dışarı bakacak biçimde çevrilir."""
        fs = self.solid([self.hp(*v) for v in verts], faces, col, self.one("bas"))
        if outward:
            mid = g(self.hp(0, 1.66, 0.02))
            for f in fs:
                f.normal_update()
                if f.normal.dot(f.calc_center_median() - mid) < 0:
                    f.normal_flip()
        return fs

    def hloft(self, rings, col, n=12, caps=(True, True)):
        out = []
        for r in rings:
            y, cx, cz, rx, rf, rb = r[:6]
            a, b = self.hp(cx, y, cz), self.hp(cx + rx, y, cz)
            out.append((a[1], a[0], a[2], abs(b[0] - a[0]), rf * HEAD_K, rb * HEAD_K) + tuple(r[6:]))
        return self.loft(out, col, self.one("bas"), n, caps)

    def head(self):
        c = self.c
        beard = c.get("sakal", "")

        def col(y, a, x, z):
            yy = 1.536 + (y - 1.536) / HEAD_K
            if z < 0.035 and yy < 1.612 and not (yy > 1.585 and abs(x) < 0.022):
                self.part = PART_BEARD  # rengini gölgelendirici verir (HumanModel.beard)
            else:
                self.part = 0
            return "ten"
        self.hloft([(y, 0, 0.012, w, f, b, 2.25) for y, w, f, b in self.HEAD], col, 18)
        self.part = 0
        lash = 0.0014
        for s in (-1, 1):
            ex, ey = 0.0315, 1.667
            ew, eh = (0.0145, 0.0070) if self.fem else (0.0135, 0.0056)
            # göz: ak, iris, üst kapak çizgisi
            pts = [(-ew, -0.0005), (-ew * 0.5, -eh * 0.8), (ew * 0.5, -eh * 0.8), (ew, 0.0008), (ew * 0.5, eh), (-ew * 0.5, eh)]
            self.decal([(s * (ex + px), ey + py) for px, py in pts], "goz_aki", 0.0012)
            self.decal([(s * ex + 0.0068 * math.cos(t), ey + 0.0002 + max(min(0.0068 * math.sin(t), eh * 0.96), -eh * 0.86)) for t in [math.tau * i / 10 for i in range(10)]], "goz", 0.0022)
            self.decal([(s * (ex + px), ey + py) for px, py in ((-ew * 1.08, 0.0), (-ew * 0.5, eh * 0.9), (ew * 0.5, eh * 0.9), (ew * 1.15, 0.001), (ew * 0.55, eh * 1.45), (-ew * 0.55, eh * 1.45))], "koyu" if self.fem else ("ten", 0.30), 0.0030 + lash)
            # kaş
            bw = 0.0030 if self.fem else 0.0046
            by = 1.6865
            br = [(ex - 0.017, by - 0.0020), (ex + 0.004, by + 0.0024), (ex + 0.0185, by - 0.0018)]
            self.decal([(s * x, y - bw * 0.5) for x, y in br] + [(s * x, y + bw * (0.8 if i else 0.35)) for i, (x, y) in enumerate(reversed(br))], ("sac", 0.42), 0.0035)
            # kulak
            er = [(1.632, 0.004, 0.006), (1.640, 0.007, 0.010), (1.664, 0.010, 0.0155), (1.680, 0.010, 0.0150), (1.689, 0.005, 0.008)]
            self.hloft([(y, s * (0.0775 + i * 0.0010), 0.022, a, b, b, 2.0) for i, (y, a, b) in enumerate(er)], ("ten", 0.46), 8)
        # burun
        nb = 0.0098 if self.fem else 0.0122
        nl = 0.0205 if self.fem else 0.0255
        z = lambda x, y, o=0.0: self.head_front(x, y) - o
        v = [(-0.0050, 1.678, z(0.005, 1.678, -0.002)), (0.0050, 1.678, z(0.005, 1.678, -0.002)), (0, 1.678, z(0, 1.678, 0.0045)),
             (-nb * 1.25, 1.628, z(0.013, 1.628, -0.003)), (nb * 1.25, 1.628, z(0.013, 1.628, -0.003)), (-nb * 0.55, 1.6325, z(0, 1.632, nl * 0.92)), (nb * 0.55, 1.6325, z(0, 1.632, nl * 0.92)),
             (0, 1.6215, z(0, 1.62, nl * 0.55)), (0, 1.6180, z(0, 1.618, -0.003))]
        fs = self.hsolid(v, [(0, 2, 5, 3), (2, 1, 4, 6), (2, 6, 5), (3, 5, 7), (5, 6, 7), (6, 4, 7), (3, 7, 8), (7, 4, 8)], ("ten", 0.505), True)
        for f in fs[4:]:
            self.paint(f, ("ten", 0.44))
            f.smooth = False
        # ağız
        lw = 0.0195 if self.fem else 0.0210
        self.decal([(-lw, 1.5945), (-lw * 0.45, 1.5895), (lw * 0.45, 1.5895), (lw, 1.5945), (lw * 0.35, 1.5985), (0, 1.5972), (-lw * 0.35, 1.5985)], "dudak", 0.0024)
        self.decal([(-lw * 0.98, 1.5946), (0, 1.5930), (lw * 0.98, 1.5946), (0, 1.5950)], ("dudak", 0.26), 0.0034)
        if beard in ("biyik", "sakal"):
            self.moustache()

    def moustache(self):
        self.part = PART_FACE if not self.c.get("parca") else 0
        self.decal([(-0.027, 1.5925), (-0.014, 1.5985), (0.014, 1.5985), (0.027, 1.5925), (0.020, 1.6065), (0.004, 1.6120), (-0.004, 1.6120), (-0.020, 1.6065)], ("sac", 0.47), 0.0062, 0.006)
        self.part = 0

    def glasses(self, dark):
        """Gözlük: çerçeve, köprü, saplar; dark ise camlar koyu (güneş gözlüğü)."""
        z = lambda x, y, o=0.0: self.head_front(x, y) - o
        k = 1.32 if dark else 1.18
        an = [math.tau * i / 12 for i in range(12)]
        for s in (-1, 1):
            ring = lambda rx, ry, off: [(s * 0.0325 + rx * k * math.cos(t), 1.665 + ry * k * math.sin(t), z(s * 0.0325, 1.665, off)) for t in an]
            a, b, c = ring(0.0195, 0.0150, 0.016), ring(0.0166, 0.0122, 0.016), ring(0.0195, 0.0150, 0.0125)
            vs = a + b + c
            self.hsolid(vs, [(i, (i + 1) % 12, 12 + (i + 1) % 12, 12 + i) for i in range(12)] + [(i, 24 + i, 24 + (i + 1) % 12, (i + 1) % 12) for i in range(12)], "koyu", True)
            if dark:
                self.hsolid(b, [tuple(range(12))], ("koyu", 0.95), True)
            x1, zf = s * (0.0325 + 0.019 * k), z(s * 0.0325, 1.665, 0.0145)
            self.hsolid([(x1, 1.6665, zf), (x1, 1.6705, zf), (s * 0.0775, 1.6705, -0.040), (s * 0.0775, 1.6665, -0.040), (s * 0.0815, 1.6705, 0.018), (s * 0.0815, 1.6665, 0.018)], [(0, 1, 2, 3), (3, 2, 4, 5)], "koyu", True)
        zf = z(0, 1.668, 0.0135)
        self.hsolid([(-0.0115, 1.667, zf), (0.0115, 1.667, zf), (0.0115, 1.6715, zf), (-0.0115, 1.6715, zf)], [(0, 1, 2, 3)], "koyu", True)

    def decal(self, pts, col, off, thick=0.0):
        self.conform(pts, col, lambda x, y: self.hp(x, y, self.head_front(x, y) - off), self.one("bas"), thick, 0.012)

    def shell(self, line, grow, col, n=24, m=7, top=1.790, lift=0.0, part=0.0):
        """Başı saran saç kabuğu. line(açı_derece) -> alt sınır (y); açı 270 ön, 90 arka. grow(açı, u) -> kalınlık."""
        w1 = self.one("bas")
        rows = []
        for i in range(m + 2):
            row = []
            for k in range(n):
                d = 360.0 * k / n
                y0 = line(d)
                u = max(0, i - 1) / m
                y = lerp(y0, top, 1 - (1 - u) ** 1.35)
                gr = grow(d, u) if i > 0 else -0.003
                hw, f, b = self.head_ring(min(y, 1.7875))
                a = math.radians(d)
                cc, ss = math.cos(a), math.sin(a)
                e = 2 / 2.25
                r = gr
                x = (hw + r) * math.copysign(abs(cc) ** e, cc)
                z = 0.012 + ((b if ss > 0 else f) + r) * math.copysign(abs(ss) ** e, ss)
                yy = y + (gr + lift) * sm(1.72, 1.79, y)
                p = self.hp(x, yy, z)
                row.append(self.vert(p, w1(*p)))
            rows.append(row)
        fs = []
        for i in range(m + 1):
            for k in range(n):
                j = (k + 1) % n
                fs.append(self.face([rows[i][k], rows[i][j], rows[i + 1][j], rows[i + 1][k]], col))
        fs.append(self.face(rows[-1], col))
        bmesh.ops.recalc_face_normals(self.bm, faces=fs)

    @staticmethod
    def around(rows, d):
        """rows: (önden sapma derecesi 0..180, değer)."""
        t = abs((d - 270 + 180) % 360 - 180)
        return table(rows, t)[0]

    def hair(self):
        kind = self.c.get("sac", "kisa")
        ar = self.around
        w = self.one("bas")
        hat = self.c.get("sapka", "")
        mark = not self.c.get("parca")
        self.part = PART_HAIR if mark else 0
        sink = 0.016 if hat else 0.0  # tepesi şapkadan taşmasın
        if hat and kind in ("kalkik", "yana"):  # şapkanın altında kısa saça döner
            kind = "kisa"
        if kind in ("kisa", "kalkik", "yana"):
            line = lambda d: ar([(0, 1.722), (35, 1.720), (52, 1.700), (62, 1.655), (78, 1.652), (92, 1.690), (108, 1.668), (125, 1.610), (180, 1.588)], d)
            if kind == "kalkik":
                gr = lambda d, u: 0.006 + ar([(0, 0.020), (40, 0.013), (70, 0.004), (180, 0.005)], d) * sm(0.0, 0.35, u)
                self.shell(line, gr, "sac", lift=0.008)
                # öne kalkan tutamlar
                for x, y, h, t in ((-0.040, 1.752, 0.030, 0.5), (-0.014, 1.760, 0.038, 0.25), (0.014, 1.760, 0.036, -0.1), (0.040, 1.752, 0.028, -0.35)):
                    zf = self.head_front(x, 1.735) + 0.006
                    self.hsolid([(x - 0.017, y - 0.018, zf - 0.010), (x + 0.017, y - 0.018, zf - 0.010), (x + 0.018, y + 0.012, zf + 0.046), (x - 0.018, y + 0.012, zf + 0.046), (x - t * 0.02, y + h, zf - 0.006)],
                                [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], ("sac", 0.53))
            elif kind == "yana":
                gr = lambda d, u: 0.005 + (0.014 if 200 < d < 320 else 0.006) * sm(0.0, 0.3, u) + 0.006 * math.cos(math.radians(d - 30)) * u
                self.shell(line, gr, "sac", lift=0.004)
            else:
                thin = 0.002 if hat else 0.007
                self.shell(line, lambda d, u: 0.004 + thin * sm(0, 0.3, u) - sink * sm(0.5, 0.9, u), "sac", lift=0.002)
        elif kind == "dazlak":  # tepesi açık, yanlarda saç
            n, m = 24, 3
            rows = []
            lo = lambda d: ar([(60, 1.655), (78, 1.650), (92, 1.690), (108, 1.664), (125, 1.608), (180, 1.588)], d)
            hi = lambda d: ar([(60, 1.690), (90, 1.722), (180, 1.735)], d)
            ks = [d for d in range(0, 360, 12) if abs((d - 270 + 180) % 360 - 180) >= 60]
            ks = sorted(ks, key=lambda d: (d + 60) % 360)
            for i in range(m + 2):
                row = []
                for d in ks:
                    y = lerp(lo(d), hi(d), max(0, min(i - 0.5, m)) / m)
                    q = -0.003 if i in (0, m + 1) else 0.006
                    hw, f, b = self.head_ring(y, q)
                    a = math.radians(d)
                    cc, ss = math.cos(a), math.sin(a)
                    p = self.hp(hw * math.copysign(abs(cc) ** 0.89, cc), y, 0.012 + (b if ss > 0 else f) * math.copysign(abs(ss) ** 0.89, ss))
                    row.append((self.vert(p, w(*p)), p))
                rows.append(row)
            fs = []
            for i in range(m + 1):
                for k in range(len(ks) - 1):
                    fs.append(self.face([rows[i][k][0], rows[i][k + 1][0], rows[i + 1][k + 1][0], rows[i + 1][k][0]], "sac"))
            for f in fs:
                f.normal_update()
                if f.normal.dot(f.calc_center_median() - g(self.hp(0, 1.67, 0.012))) < 0:
                    f.normal_flip()
        elif kind in ("uzun", "dalgali", "at_kuyrugu", "topuz"):
            tied = kind in ("at_kuyrugu", "topuz")
            line = (lambda d: ar([(0, 1.730), (30, 1.722), (50, 1.695), (66, 1.668), (84, 1.690), (100, 1.690), (118, 1.625), (180, 1.592)], d)) if tied else \
                   (lambda d: ar([(0, 1.734), (22, 1.726), (42, 1.698), (54, 1.625), (64, 1.572), (75, 1.555), (180, 1.550)], d))
            self.shell(line, lambda d, u: (0.005 if tied or hat else 0.010) + (0.002 if hat else 0.007) * sm(0, 0.4, u) - sink * sm(0.5, 0.9, u), "sac", lift=0.004)
            if kind == "topuz":
                c = self.hp(0, 1.800, 0.070) if not hat else self.hp(0, 1.650, 0.122)
                self.ball(c, (0.042, 0.036, 0.040), "sac", w, 10, 5)
                self.ball((c[0], c[1] - 0.020, c[2] - 0.010), (0.034, 0.018, 0.032), ("sac", 0.4), w, 8, 3)
            elif kind == "at_kuyrugu":
                c = self.hp(0, 1.735, 0.118) if not hat else self.hp(0, 1.655, 0.122)
                self.ball(c, (0.018, 0.020, 0.020), "aksan", w, 8, 4)
                y = c[1]
                self.loft([(y - 0.235, 0, c[2] + 0.030, 0.010, 0.008, 0.008), (y - 0.18, 0, c[2] + 0.042, 0.026, 0.020, 0.020), (y - 0.10, 0, c[2] + 0.046, 0.032, 0.024, 0.024),
                           (y - 0.03, 0, c[2] + 0.034, 0.024, 0.020, 0.020), (y + 0.006, 0, c[2] + 0.014, 0.014, 0.014, 0.014)], "sac", w, 9)
            else:  # omuzlara inen saç: arkada kalın bir levha, yanlarda öne gelen tutamlar
                bw = lambda x, y, z: {"bas": sm(1.40, 1.56, y) * 0.8 + 0.2, "gogus": (1 - sm(1.40, 1.56, y)) * 0.8}
                wave = 0.010 if kind == "dalgali" else 0.0
                lo = 1.385 if kind == "dalgali" else 1.415
                rs = []
                for i in range(9):
                    y = lerp(lo, 1.690, i / 8)
                    q = 1 - 0.30 * (1 - sm(lo, lo + 0.05, y))
                    zc = lerp(0.080, 0.050, sm(1.42, 1.62, y))
                    rs.append((y, 0, zc, (0.090 + wave * math.sin(i * 1.9)) * q, 0.048, (0.044 + wave * 0.6 * math.sin(i * 1.9 + 1)) * q, 2.6))
                self.loft(rs, lambda y, a, x, z: ("sac", 0.46 if int(a / 24) % 2 else 0.52), bw, 15)
                for s in (-1, 1):
                    rs = []
                    for i in range(7):
                        y = lerp(lo + 0.030, 1.700, i / 6)
                        rs.append((y, s * (0.079 + wave * 0.5 * math.sin(i * 2.1) + 0.004 * (i < 3)), 0.022, 0.0135 * (0.4 if i == 0 else 1), 0.034 * (0.4 if i == 0 else 1), 0.046, 2.2))
                    self.loft(rs, "sac", bw, 8)
        elif kind == "basortusu":
            line = lambda d: ar([(0, 1.722), (30, 1.706), (52, 1.655), (70, 1.590), (95, 1.545), (180, 1.530)], d)
            self.shell(line, lambda d, u: 0.013 + 0.006 * u, "sapka", lift=0.002)
            # çene altından geçip omuzlara inen kumaş
            bw = lambda x, y, z: {"bas": sm(1.44, 1.56, y), "gogus": 1 - sm(1.44, 1.56, y)}
            self.loft([(1.395, 0, 0.004, 0.128, 0.112, 0.112, 2.3), (1.425, 0, 0.006, 0.124, 0.100, 0.108, 2.3), (1.46, 0, 0.008, 0.100, 0.086, 0.100, 2.2), (1.50, 0, 0.012, 0.078, 0.076, 0.094, 2.1),
                       (1.535, 0, 0.012, 0.074, 0.083, 0.100, 2.1), (1.562, 0, 0.012, 0.074, 0.088, 0.106, 2.2), (1.60, 0, 0.018, 0.0835, 0.052, 0.110, 2.2), (1.645, 0, 0.024, 0.0885, 0.030, 0.110, 2.2)],
                      lambda y, a, x, z: ("sapka", 0.44 if y < 1.42 else 0.5), bw, 18, (False, False))
        self.part = PART_HAT if mark else 0
        if hat == "polis":
            line = lambda d: 1.708
            self.shell(line, lambda d, u: 0.011, ("koyu", 0.5), m=3, top=1.742)
            self.hloft([(1.738, 0, 0.010, 0.094, 0.110, 0.122, 2.1), (1.752, 0, 0.012, 0.118, 0.136, 0.140, 2.1), (1.772, 0, 0.016, 0.122, 0.140, 0.142, 2.1), (1.790, 0, 0.022, 0.108, 0.118, 0.128, 2.1), (1.796, 0, 0.026, 0.070, 0.076, 0.086, 2.1)], "sapka", 20)
            self.visor(1.710, 0.050, 0.020, ("koyu", 0.4))
            zf = -0.118
            self.hsolid([(-0.013, 1.728, zf), (0.013, 1.728, zf), (0.015, 1.748, zf - 0.010), (0, 1.758, zf - 0.013), (-0.015, 1.748, zf - 0.010)], [(0, 1, 2, 3, 4)], "metal", True)
        elif hat == "kasket":
            self.hloft([(1.706, 0, 0.012, 0.086, 0.101, 0.116, 2.2), (1.724, 0, 0.008, 0.098, 0.116, 0.122, 2.2), (1.752, 0, 0.006, 0.102, 0.120, 0.122, 2.2), (1.778, 0, 0.014, 0.088, 0.100, 0.108, 2.2), (1.792, 0, 0.020, 0.052, 0.060, 0.070, 2.2)], "sapka", 18)
            self.visor(1.706, 0.034, 0.010, ("sapka", 0.42))
        elif hat == "bere":
            line = lambda d: ar([(0, 1.706), (90, 1.686), (180, 1.640)], d)
            self.shell(line, lambda d, u: 0.014 if u < 0.2 else 0.011, "sapka", lift=0.010)
        elif hat == "baret":
            self.hloft([(1.700, 0, 0.012, 0.100, 0.118, 0.128, 2.1), (1.707, 0, 0.012, 0.100, 0.118, 0.128, 2.1), (1.712, 0, 0.012, 0.091, 0.105, 0.118, 2.1), (1.750, 0, 0.012, 0.088, 0.101, 0.114, 2.1), (1.784, 0, 0.013, 0.070, 0.080, 0.092, 2.1),
                        (1.804, 0, 0.014, 0.040, 0.046, 0.054, 2.1), (1.809, 0, 0.014, 0.014, 0.016, 0.02, 2.1)], "sapka", 20)
            self.visor(1.704, 0.036, 0.008, ("sapka", 0.46))
            self.hloft([(1.745, 0, 0.012, 0.012, 0.108, 0.122, 3), (1.788, 0, 0.012, 0.011, 0.084, 0.096, 3), (1.816, 0, 0.012, 0.009, 0.040, 0.050, 3)], ("sapka", 0.54), 12)
        elif hat == "sapka":  # spor şapka
            self.shell(lambda d: ar([(0, 1.712), (90, 1.700), (180, 1.672)], d), lambda d, u: 0.012, "sapka", lift=0.006)
            self.visor(1.712, 0.070, 0.012, ("sapka", 0.42))
        self.part = 0

    def visor(self, y, ln, drop, col):
        n = 10
        inner, outer = [], []
        hw, f, _ = self.head_ring(y, 0.010)
        for i in range(n + 1):
            a = math.radians(-152 + 124 * i / n)
            cc, ss = math.cos(a), math.sin(a)
            inner.append((hw * cc, y + 0.002, 0.012 + f * ss))
            k = math.sin(math.pi * i / n) ** 0.6
            outer.append((hw * cc * (1 + 0.04 * k), y - drop * k, 0.012 + f * ss - ln * k))
        vs = inner + outer + [(p[0], p[1] - 0.005, p[2]) for p in inner] + [(p[0], p[1] - 0.005, p[2]) for p in outer]
        o, b = n + 1, 2 * (n + 1)
        fs = []
        for i in range(n):
            fs += [(i, i + 1, o + i + 1, o + i), (b + i, b + o + i, b + o + i + 1, b + i + 1), (o + i, o + i + 1, b + o + i + 1, b + o + i)]
        self.hsolid(vs, fs, col)

    # ---- giysi ayrıntıları

    def details(self):
        kind = self.c["ust"]
        p = self.patch
        m = lambda pts: [(-x, y) for x, y in pts]
        both = lambda pts, *a: (p(pts, *a), p(m(pts), *a))
        if kind == "tisort":
            self.collar(("ust", 0.42), 0.012, 1.10, 1.474)
        elif kind == "forma":
            self.collar("aksan", 0.016, 1.10, 1.474)
            p([(-0.040, 1.474), (0.040, 1.474), (0.0, 1.405)], "aksan", 0.0085)
        elif kind == "gomlek":
            self.collar("ust", 0.026, 1.0, 1.478, 14)
            both([(0.004, 1.488), (0.040, 1.488), (0.050, 1.452), (0.026, 1.440)], ("ust", 0.56), 0.010, 0.006)
            p([(-0.010, 0.955), (0.010, 0.955), (0.010, 1.21), (0.010, 1.47), (-0.010, 1.47), (-0.010, 1.21)], ("ust", 0.44), 0.0085)
            p([(0.055, 1.30), (0.105, 1.30), (0.105, 1.355), (0.055, 1.355)], ("ust", 0.45), 0.0085)
        elif kind == "polis":
            self.collar("ust", 0.026, 1.0, 1.478, 12)
            both([(0.004, 1.488), (0.040, 1.488), (0.052, 1.452), (0.026, 1.440)], ("ust", 0.62), 0.010, 0.006)
            p([(-0.016, 1.468), (0.016, 1.468), (0.020, 1.30), (0.024, 1.13), (0.0, 1.095), (-0.024, 1.13), (-0.020, 1.30)], "koyu", 0.012, 0.006)
            p([(-0.115, 1.33), (-0.100, 1.312), (-0.085, 1.33), (-0.083, 1.362), (-0.100, 1.372), (-0.117, 1.362)], "metal", 0.013, 0.008)
            p([(0.060, 1.335), (0.120, 1.335), (0.120, 1.352), (0.060, 1.352)], "ic", 0.012, 0.006)
            for s in (-1, 1):
                self.box((s * 0.125, 1.452, 0.004), (0.085, 0.008, 0.042), "koyu", self.one("gogus"), tilt=-s * 0.40)
                self.box((s * 0.172, 0.955, 0.0), (0.045, 0.085 if s > 0 else 0.055, 0.06), "koyu", self.one("kalca"))
        elif kind == "ceket":  # önü açık mont, içinde tişört
            p([(-0.034, 0.955), (0.034, 0.955), (0.040, 1.12), (0.050, 1.28), (0.056, 1.40), (0.050, 1.468), (-0.050, 1.468), (-0.056, 1.40), (-0.050, 1.28), (-0.040, 1.12)], "ic", 0.0085)
            both([(0.034, 0.955), (0.046, 0.955), (0.052, 1.12), (0.062, 1.28), (0.068, 1.40), (0.060, 1.468), (0.050, 1.468), (0.056, 1.40), (0.050, 1.28), (0.040, 1.12)], "metal", 0.012, 0.006)
            both([(0.050, 1.476), (0.086, 1.466), (0.108, 1.415), (0.070, 1.375)], ("ust", 0.40), 0.014, 0.008)
            both([(0.085, 1.03), (0.128, 1.045), (0.128, 1.058), (0.085, 1.043)], ("ust", 0.34), 0.010)
            self.collar(("ust", 0.40), 0.040, 1.16, 1.472, 38)
        elif kind == "kapuson":
            self.collar(("ust", 0.42), 0.022, 1.22, 1.470)
            self.loft([(1.385, 0, 0.112, 0.060, 0.02, 0.020, 2.2), (1.42, 0, 0.108, 0.092, 0.04, 0.036, 2.2), (1.465, 0, 0.088, 0.100, 0.05, 0.048, 2.2), (1.505, 0, 0.070, 0.082, 0.03, 0.044, 2.2)], ("ust", 0.44), self.one("gogus"), 12)
            p([(-0.095, 1.00), (0.095, 1.00), (0.072, 1.095), (-0.072, 1.095)], ("ust", 0.43), 0.012, 0.006)
            both([(0.020, 1.462), (0.027, 1.462), (0.029, 1.34), (0.022, 1.34)], "taban", 0.012)
        elif kind == "kazak":
            self.collar(("ust", 0.42), 0.046, 1.04, 1.472)
        elif kind in ("takim", "blazer"):
            lo = 1.13 if kind == "takim" else 1.17
            p([(0, lo), (0.030, lo + 0.13), (0.050, 1.40), (0.040, 1.474), (-0.040, 1.474), (-0.050, 1.40), (-0.030, lo + 0.13)], "ic", 0.0085)
            both([(0.0, lo - 0.012), (0.030, lo + 0.125), (0.050, 1.40), (0.044, 1.478), (0.068, 1.470), (0.098, 1.395), (0.074, 1.375), (0.088, 1.350), (0.052, lo + 0.11)], ("ust", 0.40), 0.013, 0.006)
            self.collar("ic", 0.030, 1.0, 1.476, 10)
            both([(0.003, 1.492), (0.034, 1.490), (0.038, 1.462), (0.018, 1.452)], "ic", 0.012, 0.005)
            if kind == "takim":
                p([(-0.012, 1.482), (0.012, 1.482), (0.009, 1.462), (-0.009, 1.462)], "aksan", 0.016, 0.008)
                p([(-0.009, 1.462), (0.009, 1.462), (0.019, 1.20), (0.0, 1.150), (-0.019, 1.20)], "aksan", 0.0125, 0.004)
                p([(0.082, 1.318), (0.122, 1.324), (0.122, 1.334), (0.082, 1.328)], "ic", 0.010)
            for y in (lo - 0.03, lo - 0.10):
                p([(-0.006, y - 0.006), (0.006, y - 0.006), (0.006, y + 0.006), (-0.006, y + 0.006)], "koyu", 0.010, 0.003)
            both([(0.078, 1.02), (0.140, 1.02), (0.140, 1.036), (0.078, 1.036)], ("ust", 0.40), 0.010)
        elif kind == "hirka":  # gömlek üstüne düğmeli hırka
            p([(0, 1.20), (0.034, 1.34), (0.046, 1.42), (0.038, 1.474), (-0.038, 1.474), (-0.046, 1.42), (-0.034, 1.34)], "ic", 0.0085)
            both([(0, 1.185), (0.036, 1.34), (0.048, 1.42), (0.042, 1.476), (0.054, 1.472), (0.062, 1.42), (0.050, 1.33), (0.012, 1.18)], ("ust", 0.36), 0.012, 0.005)
            p([(-0.012, 0.955), (0.012, 0.955), (0.012, 1.07), (0.012, 1.185), (-0.012, 1.185), (-0.012, 1.07)], ("ust", 0.36), 0.0095)
            for y in (0.99, 1.05, 1.11, 1.165):
                p([(-0.006, y - 0.006), (0.006, y - 0.006), (0.006, y + 0.006), (-0.006, y + 0.006)], "taban", 0.012, 0.003)
            self.collar("ic", 0.026, 1.0, 1.478, 14)
            both([(0.004, 1.488), (0.036, 1.488), (0.044, 1.455), (0.022, 1.444)], "ic", 0.012, 0.005)
        elif kind == "isci":
            self.collar("ic", 0.012, 1.10, 1.474)
            both([(0.050, 1.31), (0.082, 1.31), (0.090, 1.43), (0.062, 1.466)], "serit", 0.009)
            p([(-0.034, 1.475), (0.034, 1.475), (0.018, 1.36), (0, 1.30), (-0.018, 1.36)], "ic", 0.0085)
            p([(-0.004, 0.95), (0.004, 0.95), (0.004, 1.30), (-0.004, 1.30)], "koyu", 0.0085)
        elif kind == "tulum":  # gömlek üstüne askılı iş tulumu
            self.collar("ust", 0.024, 1.0, 1.478, 14)
            both([(0.004, 1.488), (0.034, 1.488), (0.042, 1.455), (0.020, 1.444)], ("ust", 0.60), 0.010, 0.005)
            p([(-0.105, 0.965), (0.105, 0.965), (0.100, 1.10), (0.082, 1.30), (-0.082, 1.30), (-0.100, 1.10)], ("alt", 0.56), 0.012, 0.008)
            both([(0.062, 1.29), (0.086, 1.29), (0.094, 1.40), (0.088, 1.452), (0.064, 1.462), (0.066, 1.40)], ("alt", 0.56), 0.011, 0.006)
            both([(0.064, 1.272), (0.084, 1.272), (0.084, 1.292), (0.064, 1.292)], "metal", 0.020, 0.006)
            p([(-0.045, 1.17), (0.045, 1.17), (0.045, 1.245), (-0.045, 1.245)], ("alt", 0.44), 0.020, 0.006)
        elif kind == "elbise":
            p([(-0.044, 1.474), (0.044, 1.474), (0.030, 1.425), (0, 1.405), (-0.030, 1.425)], "ten", 0.0085)
            rows = []
            for y in (1.075, 1.105):
                w, f, b, z = table(self.trows, y)
                rows.append((y, 0, z, w + 0.012, f + 0.012, b + 0.012, 2.5))
            self.loft(rows, "aksan", self.w_torso, 16, (True, True))
        elif kind == "esofman":
            self.collar(("ust", 0.42), 0.036, 1.08, 1.472)
            p([(-0.004, 0.95), (0.004, 0.95), (0.004, 1.21), (0.004, 1.47), (-0.004, 1.47), (-0.004, 1.21)], "serit", 0.009)
            p([(0.060, 1.32), (0.095, 1.32), (0.095, 1.335), (0.060, 1.335)], "serit", 0.009)
        elif kind == "palto":
            p([(-0.005, 0.94), (0.005, 0.94), (0.005, 1.20), (0.005, 1.44), (-0.005, 1.44), (-0.005, 1.20)], ("ust", 0.34), 0.009)
            for y in (1.02, 1.12, 1.22, 1.32):
                p([(0.014, y - 0.008), (0.030, y - 0.008), (0.030, y + 0.008), (0.014, y + 0.008)], "koyu", 0.011, 0.004)

    # ---- dışa aktarma

    def build(self):
        self.trows = self.torso_rows()
        self.torso()
        self.legs()
        self.arms()
        self.head()
        self.hair()
        self.details()


BASE = dict(ust="tisort", alt="pantolon", sac="kisa", ayakkabi="spor")
PEOPLE = {
    # oyuncu: mont, içinde tişört, kot pantolon
    "character-male-d": dict(ust="ceket", alt="kot", sac="kalkik", ayakkabi="spor", kemer=False),
    "character-male-c": dict(ust="polis", sac="kisa", sapka="polis", ayakkabi="bot", iri=1.04),
    "character-worker": dict(ust="isci", sac="kisa", sapka="baret", ayakkabi="bot", iri=1.04, sakal="kirli"),
    "character-male-a": dict(ust="tisort", alt="kot", sac="kisa"),
    "character-male-b": dict(ust="kapuson", alt="kot", sac="yana", sakal="kirli", kemer=False),
    "character-male-e": dict(ust="kazak", sac="kisa", sakal="sakal", ayakkabi="bot", iri=1.05),
    "character-male-f": dict(ust="takim", sac="yana", ayakkabi="klasik"),
    "character-male-g": dict(ust="hirka", sac="dazlak", sakal="biyik", ayakkabi="klasik", gobek=0.035, iri=1.03),
    "character-male-h": dict(ust="gomlek", sac="kisa", sapka="kasket", sakal="biyik", ayakkabi="klasik", gobek=0.02),
    "character-female-b": dict(kadin=True, ust="tulum", sac="topuz", ayakkabi="bot", kemer=False),
    "character-female-c": dict(kadin=True, ust="elbise", alt="etek", sac="dalgali", ayakkabi="klasik", kisa_kol=True, kemer=False),
    "character-female-d": dict(kadin=True, ust="hirka", alt="kot", sac="uzun", kemer=False),
    "character-female-e": dict(kadin=True, ust="esofman", alt="esofman", sac="at_kuyrugu", kemer=False),
    "character-female-f": dict(kadin=True, ust="blazer", sac="topuz", ayakkabi="klasik"),
    "character-female-g": dict(kadin=True, ust="palto", alt="uzun_etek", sac="basortusu", ayakkabi="klasik", kemer=False),
    # oyuncunun gardırobu her iki gövdede de olsun; yaya olarak da görünürler
    "kadin-ceket": dict(kadin=True, ust="ceket", alt="kot", sac="dalgali", kemer=False),
    "kadin-tisort": dict(kadin=True, ust="tisort", alt="kot", sac="at_kuyrugu"),
    "kadin-isci": dict(kadin=True, ust="isci", sac="at_kuyrugu", sapka="baret", ayakkabi="bot"),
    "kadin-kapuson": dict(kadin=True, ust="kapuson", alt="kot", sac="uzun", kemer=False),
    "kadin-kazak": dict(kadin=True, ust="kazak", sac="kisa", ayakkabi="bot"),
    "erkek-esofman": dict(ust="esofman", alt="esofman", sac="kisa", sapka="sapka", kemer=False),
    "erkek-palto": dict(ust="palto", sac="yana", ayakkabi="klasik"),
    # Halı Saha: forma, şort, konç (renkleri takım verir; yaya olarak görünmezler)
    "erkek-forma": dict(ust="forma", alt="sort", sac="kisa", kemer=False),
    "kadin-forma": dict(kadin=True, ust="forma", alt="sort", sac="at_kuyrugu", kemer=False),
    "erkek-tulum": dict(ust="tulum", sac="kisa", sapka="bere", ayakkabi="bot", kemer=False, sakal="kirli"),
}
# Oyuncunun tasarlayabildiği parçalar (parca/ altında ayrı dosyalar; aynı iskelete bağlanır). "_s": şapka altındaki hâli.
HAIRS = ["kisa", "kalkik", "yana", "dazlak", "uzun", "dalgali", "at_kuyrugu", "topuz", "basortusu"]
HATS = ["sapka", "bere", "kasket", "baret"]
PARTS = {}
for h in HAIRS:
    PARTS["sac_" + h] = dict(sac=h)
    if h != "basortusu":
        PARTS["sac_" + h + "_s"] = dict(sac=h, sapka="yer")
for h in HATS:
    PARTS["sapka_" + h] = dict(sac="yok", sapka=h)
PARTS.update({"biyik": dict(sac="yok", tek="biyik"), "gozluk": dict(sac="yok", tek="gozluk"), "gunes": dict(sac="yok", tek="gunes")})


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make(name):
    clear()
    part = name in PARTS
    b = Body({**BASE, **(PARTS[name] if part else PEOPLE[name]), "parca": part})
    if part:
        one = b.c.get("tek", "")
        if one == "biyik":
            b.moustache()
        elif one:
            b.glasses(one == "gunes")
        b.hair()
    else:
        b.build()
    bmesh.ops.triangulate(b.bm, faces=[f for f in b.bm.faces if len(f.verts) > 4])
    me = bpy.data.meshes.new("govde")
    b.bm.to_mesh(me)
    b.bm.free()
    ob = bpy.data.objects.new("govde", me)
    bpy.context.scene.collection.objects.link(ob)
    mat = bpy.data.materials.new("insan")
    me.materials.append(mat)
    ad = bpy.data.armatures.new("iskelet")
    arm = bpy.data.objects.new("iskelet", ad)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for n, parent, p in b.bones:
        e = ad.edit_bones.new(n)
        e.head = g(p)
        e.tail = g(p) + Vector((0, 0, 0.06))
        e.roll = 0.0
        if parent:
            e.parent = ad.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for n, _, _ in b.bones:
        ob.vertex_groups.new(name=n)
    ob.parent = arm
    mod = ob.modifiers.new("iskelet", "ARMATURE")
    mod.object = arm
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    path = os.path.join(OUT, "parca" if part else "", name + ".glb")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_skins=True, export_animations=False,
                              export_def_bones=False, export_materials="PLACEHOLDER", export_tangents=False, export_normals=True)
    print("[insan] %s: %d ucgen, %d KB" % (name, tris, os.path.getsize(path) // 1024))


if __name__ == "__main__":
    for nm in [*PEOPLE, *PARTS]:
        if not ONLY or nm in ONLY:
            make(nm)
