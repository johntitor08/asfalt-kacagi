# Asfalt Kaçağı: Kayalık Cezaevi'nin modelleri (kule, ranza, parmaklık, klozet, yemek masası, servis tezgâhı,
# çamaşır makinesi, çamaşır sepeti, tezgâh, dolap, elektrik panosu, ağırlık sehpası, pota, afiş, tünel ağzı, kapı, tel makası).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/cezaevi.py -- [--onizleme KLASOR] [--sadece kule,ranza]
# Çıktı: assets/models/cezaevi/<ad>.glb. Yardımcılar ve palet binalar.py'dendir.
# Biçim: model +Z'ye bakar, kökü zemindedir; hücre 1.5 m'dir (prison_site.gd). "isik" parlar.
# Panonun kolu ("kol"), ana kapının kanadı ("kanat") ve kulenin projektörü ("bas") ayrı düğümdür.

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import binalar as B  # noqa: E402

OUT = os.path.join(B.ROOT, "assets", "models", "cezaevi")
Part, g = B.Part, B.g
O = (0, 0, 0)


def kule():
    """Gözetleme kulesi, 11 m: beton gövde, çepeçevre balkon, camlı kabin, kırma çatı. Projektör +Z'de."""
    p, h = Part(), Part()
    p.block(-1.7, -2.0, -1.7, 1.7, 0.5, 1.7, "TasKoyu")
    p.block(-1.3, 0.5, -1.3, 1.3, 6.6, 1.3, "Beton")
    for s in (-1, 1):
        for t in (-1, 1):
            p.block(s * 1.32 - 0.14, 0.5, t * 1.32 - 0.14, s * 1.32 + 0.14, 6.6, t * 1.32 + 0.14, "Tas")
    for y in (2.4, 4.5):
        for s in (-1, 1):
            p.block(-0.18, y, s * 1.3 - 0.03, 0.18, y + 0.9, s * 1.3 + 0.03, "Koyu")
    for s in (-1, 1):  # balkonun payandaları
        for t in (-1, 1):
            B.beam(p, (s * 1.25, 5.5, t * 1.25), (s * 2.2, 6.6, t * 2.2), 0.16, "Metal")
    p.block(-2.4, 6.6, -2.4, 2.4, 6.82, 2.4, "Metal")
    for s in (-1, 1):
        for y in (7.25, 7.7):
            p.block(-2.36, y, s * 2.34 - 0.03, 2.36, y + 0.06, s * 2.34 + 0.03, "MetalAcik")
            p.block(s * 2.34 - 0.03, y, -2.36, s * 2.34 + 0.03, y + 0.06, 2.36, "MetalAcik")
        for k in range(5):
            u = -2.34 + k * 1.17
            p.block(u - 0.03, 6.8, s * 2.34 - 0.03, u + 0.03, 7.76, s * 2.34 + 0.03, "MetalAcik")
            p.block(s * 2.34 - 0.03, 6.8, u - 0.03, s * 2.34 + 0.03, 7.76, u + 0.03, "MetalAcik")
    p.block(-1.45, 6.82, -1.45, 1.45, 7.75, 1.45, "Cerceve")
    p.block(-1.38, 7.75, -1.38, 1.38, 8.95, 1.38, "GLASS")
    for s in (-1, 1):
        for t in (-1, 1):
            p.block(s * 1.4 - 0.08, 7.75, t * 1.4 - 0.08, s * 1.4 + 0.08, 9.0, t * 1.4 + 0.08, "Cerceve")
    p.block(-1.55, 8.95, -1.55, 1.55, 9.1, 1.55, "Metal")
    p.solid([(-2.1, 9.1, -2.1), (2.1, 9.1, -2.1), (2.1, 9.1, 2.1), (-2.1, 9.1, 2.1), (0, 10.4, 0)],
            [(0, 1, 2, 3), (0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], "TabelaKirmizi")
    p.cyl((0, 10.3, 0), 0.04, 1.1, "MetalAcik", seg=6)
    p.ball((0, 11.45, 0), 0.1, "BacaKirmizi")
    p.block(-0.06, 7.76, 2.28, 0.06, 8.0, 2.4, "Metal")
    h.cyl((0, 0, -0.35), 0.24, 0.5, "Koyu", seg=14, axis="z", r2=0.36)
    h.cyl((0, 0, 0.15), 0.37, 0.05, "MetalAcik", seg=14, axis="z", cap="LIGHT")
    h.block(-0.42, -0.05, -0.1, -0.36, 0.05, 0.02, "Metal")
    h.block(0.36, -0.05, -0.1, 0.42, 0.05, 0.02, "Metal")
    return {"govde": (p, O), "bas": (h, (0, 8.25, 2.34))}


def ranza():
    """Çift katlı demir ranza, uzun kenarı x; sırtı -Z duvarında."""
    p = Part()
    for x in (-1.0, 1.0):
        for z in (-0.42, 0.42):
            p.block(x - 0.035, 0, z - 0.035, x + 0.035, 1.95, z + 0.035, "Metal")
        for y in (0.75, 1.85):
            p.block(x - 0.025, y, -0.42, x + 0.025, y + 0.05, 0.42, "Metal")
    for y, c in ((0.38, "BoruMavi"), (1.38, "TasKoyu")):
        p.block(-1.0, y, -0.44, 1.0, y + 0.07, 0.44, "Metal")
        p.block(-0.96, y + 0.07, -0.4, 0.96, y + 0.2, 0.4, "Cerceve")
        p.block(-0.4, y + 0.12, -0.425, 0.97, y + 0.235, 0.425, c)
        p.block(-0.4, y + 0.235, -0.41, -0.22, y + 0.25, 0.41, "BacaBeyaz")
        p.box((-0.75, y + 0.25, 0), (0.36, 0.11, 0.62), "BacaBeyaz", ry=0.06)
    for k in range(4):  # merdiven
        p.block(0.6, 0.3 + k * 0.32, 0.45, 0.96, 0.335 + k * 0.32, 0.485, "MetalAcik")
    for x in (0.6, 0.96):
        p.block(x - 0.02, 0, 0.45, x + 0.02, 1.6, 0.49, "MetalAcik")
    return {"govde": (p, O)}


def parmaklik():
    """Bir hücrelik (1.5 m, x boyunca) parmaklık; 2.6 m, üstünde kiriş."""
    p = Part()
    p.block(-0.75, 0.0, -0.05, 0.75, 0.08, 0.05, "Metal")
    p.block(-0.75, 2.52, -0.06, 0.75, 2.66, 0.06, "Metal")
    p.block(-0.75, 1.22, -0.035, 0.75, 1.3, 0.035, "Metal")
    for k in range(8):
        p.cyl((-0.655 + k * 0.187, 0.08, 0), 0.022, 2.44, "MetalAcik", seg=6)
    return {"govde": (p, O)}


def klozet():
    p = Part()
    p.block(-0.2, 0.35, -0.34, 0.2, 0.85, -0.18, "MetalAcik")
    p.cyl((0, 0, 0.02), 0.16, 0.3, "MetalAcik", seg=12, r2=0.23)
    p.cyl((0, 0.3, 0.02), 0.25, 0.1, "MetalAcik", seg=14, cap="Metal")
    p.cyl((0, 0.4, 0.02), 0.17, 0.005, "Koyu", seg=12)
    p.block(-0.24, 0.85, -0.36, 0.24, 0.95, 0.02, "MetalAcik")
    p.block(-0.17, 0.951, -0.28, 0.17, 0.955, -0.03, "Metal")
    p.cyl((0, 0.95, -0.3), 0.018, 0.16, "Metal", seg=6)
    p.block(-0.015, 1.1, -0.3, 0.015, 1.13, -0.16, "Metal")
    return {"govde": (p, O)}


def masa():
    """Yere cıvatalı yemek masası (iki hücre, 3 m) ve iki sırası; tepsiler."""
    p = Part()
    p.block(-1.4, 0.7, -0.38, 1.4, 0.76, 0.38, "MetalAcik")
    for x in (-1.0, 1.0):
        p.block(x - 0.05, 0, -0.3, x + 0.05, 0.7, 0.3, "Metal")
        p.block(x - 0.05, 0.1, -0.72, x + 0.05, 0.17, 0.72, "Metal")
    for s in (-1, 1):
        p.block(-1.35, 0.4, s * 0.62 - 0.14, 1.35, 0.45, s * 0.62 + 0.14, "Turuncu")
        for x in (-1.0, 1.0):
            p.block(x - 0.04, 0.12, s * 0.62 - 0.04, x + 0.04, 0.4, s * 0.62 + 0.04, "Metal")
    for x, z, r in ((-0.85, 0.16, 0.1), (0.1, -0.17, -0.12), (0.9, 0.15, 0.2)):
        p.box((x, 0.775, z), (0.42, 0.025, 0.3), "Metal", ry=r)
        p.cyl((x - 0.08, 0.785, z), 0.08, 0.035, "BacaBeyaz", seg=10, cap="Turuncu")
        p.box((x + 0.12, 0.8, z - 0.04), (0.1, 0.05, 0.08), "Ahsap", ry=r)
        p.cyl((x + 0.12, 0.785, z + 0.08), 0.03, 0.08, "Cerceve", seg=8, cap="BoruMavi")
    return {"govde": (p, O)}


def servis():
    """Yemekhane servis tezgâhı, 3 m; tepsi rayı, tencereler, kaşıklık."""
    p = Part()
    p.block(-1.5, 0.0, -0.5, 1.5, 0.92, 0.4, "Metal")
    p.block(-1.52, 0.92, -0.52, 1.52, 0.98, 0.42, "MetalAcik")
    for z in (0.5, 0.62):
        p.block(-1.5, 0.82, z - 0.02, 1.5, 0.86, z + 0.02, "MetalAcik")
    for x in (-1.3, 0, 1.3):
        p.block(x - 0.03, 0.8, 0.4, x + 0.03, 0.84, 0.64, "Metal")
    for x, c in ((-1.05, "Turuncu"), (-0.35, "CaliAcik"), (0.35, "Kapi")):
        p.cyl((x, 0.98, -0.05), 0.25, 0.2, "MetalAcik", seg=14, cap=c)
        B.beam(p, (x + 0.08, 1.15, 0.0), (x + 0.2, 1.5, 0.16), 0.03, "Koyu")
    p.block(0.85, 0.98, -0.2, 1.3, 1.1, 0.15, "BoruMavi")   # kaşıklık
    for k in range(6):
        B.beam(p, (0.91 + k * 0.065, 1.08, -0.02), (0.89 + k * 0.07, 1.27, 0.04 * (k % 3 - 1)), 0.018, "MetalAcik")
        p.ball((0.89 + k * 0.07, 1.28, 0.04 * (k % 3 - 1)), 0.024, "MetalAcik")
    for x in (-1.4, 1.4):
        p.block(x - 0.03, 0.98, -0.48, x + 0.03, 1.75, -0.42, "Metal")
    p.block(-1.5, 1.72, -0.5, 1.5, 1.78, 0.1, "GLASS")
    return {"govde": (p, O)}


def makine():
    """Sanayi tipi çamaşır makinesi; bir hücre."""
    p = Part()
    p.block(-0.68, 0.0, -0.6, 0.68, 0.12, 0.55, "Koyu")
    p.block(-0.7, 0.12, -0.62, 0.7, 1.75, 0.58, "Cerceve")
    p.block(-0.7, 1.4, 0.58, 0.7, 1.75, 0.61, "Metal")
    p.cyl((0, 0.8, 0.58), 0.46, 0.07, "MetalAcik", seg=20, axis="z")
    p.cyl((0, 0.8, 0.65), 0.35, 0.02, "BoruMavi", seg=20, axis="z")
    p.box((0.02, 0.68, 0.672), (0.4, 0.16, 0.01), "Turuncu", ry=0.0)
    p.box((-0.08, 0.86, 0.672), (0.24, 0.12, 0.01), "Cerceve", ry=0.0)
    for k, c in enumerate(("BacaKirmizi", "Sari", "CaliAcik")):
        p.cyl((-0.5 + k * 0.17, 1.58, 0.61), 0.05, 0.03, c, seg=8, axis="z")
    p.block(0.15, 1.5, 0.61, 0.55, 1.66, 0.625, "LIGHT")
    p.cyl((0.45, 1.75, -0.4), 0.07, 1.6, "MetalAcik", seg=8)
    return {"govde": (p, O)}


def sepet():
    """Tekerlekli çamaşır sepeti; içinde lacivert üniformalar ("mal" alınınca gizlenir)."""
    p, m = Part(), Part()
    for x in (-0.42, 0.42):
        for z in (-0.28, 0.28):
            p.cyl((x, 0.0, z - 0.02), 0.06, 0.05, "Koyu", seg=8, axis="z")
    p.block(-0.5, 0.12, -0.35, 0.5, 0.17, 0.35, "Metal")
    for s in (-1, 1):
        p.block(-0.5, 0.17, s * 0.34 - 0.02, 0.5, 0.8, s * 0.34 + 0.02, "Cerceve")
        p.block(s * 0.49 - 0.02, 0.17, -0.34, s * 0.49 + 0.02, 0.8, 0.34, "Cerceve")
        p.block(-0.54, 0.8, s * 0.35 - 0.03, 0.54, 0.85, s * 0.35 + 0.03, "MetalAcik")
        p.block(s * 0.51 - 0.03, 0.8, -0.35, s * 0.51 + 0.03, 0.85, 0.35, "MetalAcik")
    p.block(-0.46, 0.17, -0.31, 0.46, 0.62, 0.31, "BacaBeyaz")
    m.box((-0.12, 0.72, 0.02), (0.58, 0.14, 0.5), "TabelaMavi", ry=0.15)
    m.box((-0.12, 0.8, 0.02), (0.1, 0.02, 0.44), "Koyu", ry=0.15)
    m.box((0.06, 0.8, 0.12), (0.08, 0.02, 0.08), "Altin", ry=0.4)
    m.cyl((0.3, 0.66, -0.08), 0.15, 0.1, "TabelaMavi", seg=12)
    m.box((0.3, 0.7, 0.08), (0.24, 0.03, 0.14), "Koyu")
    return {"govde": (p, O), "mal": (m, O)}


def tezgah():
    """Marangoz tezgâhı, 3 m: mengene, aletler, panoda çekiç ve testere; üstünde ip kangalı ("mal")."""
    p, m = Part(), Part()
    p.block(-1.45, 0.84, -0.45, 1.45, 0.94, 0.45, "Ahsap")
    for x in (-1.32, 1.32):
        for z in (-0.36, 0.36):
            p.block(x - 0.06, 0, z - 0.06, x + 0.06, 0.84, z + 0.06, "AhsapKoyu")
    p.block(-1.3, 0.25, -0.38, 1.3, 0.3, 0.38, "AhsapKoyu")
    for k in range(4):
        p.box((-0.9 + k * 0.6, 0.42, 0.0), (0.42, 0.24, 0.5), ("Ahsap", "Metal", "TabelaKirmizi", "Ahsap")[k], ry=0.08 * (k - 1))
    p.block(-1.45, 0.94, -0.45, 1.45, 1.95, -0.4, "AhsapKoyu")
    B.beam(p, (-1.1, 1.2, -0.38), (-1.1, 1.65, -0.38), 0.035, "Ahsap")
    p.block(-1.22, 1.62, -0.41, -0.98, 1.72, -0.34, "Metal")
    p.solid([(-0.7, 1.35, -0.39), (-0.1, 1.5, -0.39), (-0.1, 1.62, -0.39), (-0.7, 1.6, -0.39),
             (-0.7, 1.35, -0.37), (-0.1, 1.5, -0.37), (-0.1, 1.62, -0.37), (-0.7, 1.6, -0.37)],
            [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "MetalAcik")
    p.block(-0.86, 1.42, -0.4, -0.7, 1.66, -0.35, "Turuncu")
    for k in range(4):
        B.beam(p, (0.2 + k * 0.16, 1.3, -0.38), (0.2 + k * 0.16, 1.62 - 0.05 * k, -0.38), 0.03, ("BacaKirmizi", "Sari", "BoruMavi", "Koyu")[k])
    p.block(1.05, 0.94, 0.12, 1.3, 1.12, 0.42, "TabelaMavi")   # mengene
    p.cyl((1.17, 1.02, 0.42), 0.025, 0.22, "MetalAcik", seg=6, axis="z")
    for k in range(5):  # ip kangalı
        for q in range(14):
            a, b = 2 * math.pi * q / 14, 2 * math.pi * (q + 1) / 14
            r = 0.2 + 0.012 * (k % 2)
            y = 0.965 + k * 0.034
            B.beam(m, (-0.1 + r * math.cos(a), y, 0.08 + r * math.sin(a)), (-0.1 + r * math.cos(b), y, 0.08 + r * math.sin(b)), 0.04, "Sari" if k % 2 else "Ahsap")
    B.beam(m, (0.1, 0.96, 0.08), (0.42, 0.96, 0.22), 0.035, "Ahsap")
    B.beam(m, (0.42, 0.96, 0.22), (0.5, 1.02, 0.12), 0.035, "Metal")
    B.beam(m, (0.42, 0.96, 0.22), (0.54, 1.02, 0.28), 0.035, "Metal")
    return {"govde": (p, O), "mal": (m, O)}


def dolap():
    """Üç gözlü çelik dolap; bir hücre."""
    p = Part()
    p.block(-0.72, 0.0, -0.35, 0.72, 0.08, 0.3, "Koyu")
    p.block(-0.72, 0.08, -0.35, 0.72, 2.0, 0.3, "Metal")
    for k in range(3):
        x = -0.48 + k * 0.48
        p.block(x - 0.22, 0.12, 0.3, x + 0.22, 1.96, 0.325, "Kepenk")
        for q in range(4):
            p.block(x - 0.12, 1.65 + q * 0.06, 0.325, x + 0.12, 1.675 + q * 0.06, 0.332, "Koyu")
        p.block(x + 0.12, 1.0, 0.325, x + 0.16, 1.16, 0.36, "Altin")
        p.block(x - 0.08, 1.44, 0.325, x + 0.08, 1.52, 0.332, "Cerceve")
    return {"govde": (p, O)}


def pano():
    """Elektrik panosu (duvara dayalı); kolu yukarıda: açık."""
    p, k = Part(), Part()
    p.block(-0.5, 0.35, -0.3, 0.5, 1.95, -0.02, "Kepenk")
    p.block(-0.46, 0.4, -0.02, 0.46, 1.9, 0.01, "Metal")
    p.solid([(-0.36, 1.45, 0.012), (-0.08, 1.45, 0.012), (-0.22, 1.7, 0.012), (-0.36, 1.45, 0.018), (-0.08, 1.45, 0.018), (-0.22, 1.7, 0.018)],
            [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "Sari")
    p.block(-0.235, 1.5, 0.018, -0.205, 1.6, 0.022, "Koyu")
    for i, c in enumerate(("CaliAcik", "CaliAcik", "BacaKirmizi")):
        p.cyl((0.08 + i * 0.13, 1.72, 0.01), 0.035, 0.03, c, seg=8, axis="z")
    p.block(0.02, 1.4, 0.01, 0.4, 1.6, 0.02, "LIGHT")
    for i in range(6):
        p.block(-0.38 + i * 0.13, 0.55, 0.01, -0.3 + i * 0.13, 0.75, 0.04, "Koyu")
    p.block(0.02, 0.9, 0.01, 0.3, 1.25, 0.05, "Koyu")
    for x in (-0.35, 0.0, 0.35):
        p.cyl((x, 1.95, -0.16), 0.045, 1.6, "MetalAcik", seg=6)
    B.beam(k, (0, 0, 0.0), (0, 0.24, 0.16), 0.045, "Metal")
    k.ball((0, 0.26, 0.17), 0.06, "BacaKirmizi")
    return {"govde": (p, O), "kol": (k, (0.16, 1.07, 0.05))}


def agirlik():
    """Bahçedeki ağırlık sehpası ve halter."""
    p = Part()
    p.block(-0.18, 0.42, -0.6, 0.18, 0.52, 0.6, "Koyu")
    for z in (-0.5, 0.5):
        p.block(-0.22, 0, z - 0.04, 0.22, 0.05, z + 0.04, "Metal")
        p.block(-0.04, 0.05, z - 0.04, 0.04, 0.42, z + 0.04, "Metal")
    for x in (-0.5, 0.5):
        p.block(x - 0.04, 0, -0.66, x + 0.04, 1.05, -0.58, "Metal")
        p.block(x - 0.25, 0, -0.66, x + 0.25, 0.05, -0.58, "Metal")
    p.cyl((-0.95, 1.08, -0.62), 0.02, 1.9, "MetalAcik", seg=8, axis="x")
    for s in (-1, 1):
        for q, (r, c) in enumerate(((0.26, "Koyu"), (0.21, "BacaKirmizi"), (0.15, "Koyu"))):
            p.cyl((s * (0.66 + q * 0.08) - 0.03, 1.08, -0.62), r, 0.06, c, seg=16, axis="x")
    return {"govde": (p, O)}


def pota():
    p = Part()
    p.block(-0.35, 0, -0.5, 0.35, 0.12, 0.2, "Beton")
    p.cyl((0, 0.12, -0.15), 0.07, 2.9, "Metal", seg=8)
    B.beam(p, (0, 2.9, -0.15), (0, 3.25, 0.45), 0.09, "Metal")
    p.block(-0.9, 2.75, 0.45, 0.9, 3.9, 0.5, "Cerceve")
    for a in ((-0.3, 3.0, 0.3, 3.04), (-0.3, 3.42, 0.3, 3.46), (-0.3, 3.0, -0.26, 3.46), (0.26, 3.0, 0.3, 3.46)):
        p.block(a[0], a[1], 0.5, a[2], a[3], 0.506, "BacaKirmizi")
    for q in range(12):
        a, b = 2 * math.pi * q / 12, 2 * math.pi * (q + 1) / 12
        A, C = (0.23 * math.cos(a), 3.02, 0.76 + 0.23 * math.sin(a)), (0.23 * math.cos(b), 3.02, 0.76 + 0.23 * math.sin(b))
        B.beam(p, A, C, 0.03, "Turuncu")
        B.beam(p, A, (0.14 * math.cos(b), 2.62, 0.76 + 0.14 * math.sin(b)), 0.012, "BacaBeyaz")
    return {"govde": (p, O)}


def afis():
    """Hücre duvarındaki tekne afişi (kök dipte, duvar -Z'de); arkasında tünel."""
    p = Part()
    p.block(-0.55, 0.55, 0.0, 0.55, 2.0, 0.012, "BacaBeyaz")
    p.block(-0.5, 0.6, 0.012, 0.5, 1.95, 0.016, "Turuncu")
    p.block(-0.5, 0.6, 0.016, 0.5, 1.05, 0.02, "BoruMavi")
    p.cyl((0.18, 1.5, 0.016), 0.17, 0.004, "Sari", seg=16, axis="z")
    p.solid([(-0.36, 1.05, 0.02), (0.3, 1.05, 0.02), (0.2, 0.9, 0.02), (-0.24, 0.9, 0.02), (-0.36, 1.05, 0.026), (0.3, 1.05, 0.026), (0.2, 0.9, 0.026), (-0.24, 0.9, 0.026)],
            [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "Kapi")
    p.solid([(-0.05, 1.1, 0.02), (0.26, 1.1, 0.02), (-0.05, 1.68, 0.02), (-0.05, 1.1, 0.026), (0.26, 1.1, 0.026), (-0.05, 1.68, 0.026)],
            [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "Cerceve")
    for x in (-0.5, 0.5):
        p.box((x, 1.97, 0.018), (0.14, 0.06, 0.006), "Kepenk")
    return {"govde": (p, O)}


def tunel():
    """Kırık kenarlı delik (kök dipte, +Z'ye bakar): karanlık ağız, çevresinde moloz."""
    p = Part()
    n = 11
    for q in range(n):
        a, b = 2 * math.pi * q / n, 2 * math.pi * (q + 1) / n
        ra, rb = 0.52 + 0.07 * (q % 3), 0.52 + 0.07 * ((q + 1) % n % 3)
        A, C = (ra * math.cos(a), 0.62 + ra * math.sin(a), 0.03), (rb * math.cos(b), 0.62 + rb * math.sin(b), 0.03)
        p.solid([(0, 0.62, 0.02), A, C, (0, 0.62, 0.0), (A[0], A[1], 0.0), (C[0], C[1], 0.0)], [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "Is")
        p.box(((A[0] + C[0]) / 2 * 1.06, 0.62 + (A[1] + C[1] - 1.24) / 2 * 1.06, 0.05), (0.26, 0.2, 0.12), ("TasKoyu", "Tas", "Beton")[q % 3], ry=0.3 * (q % 2), rx=0.5 * q)
    for k in range(9):
        s = 0.1 + 0.05 * (k % 3)
        p.box((-0.6 + k * 0.15, s * 0.4, 0.28 + 0.12 * ((k * 5) % 3)), (s * 1.3, s, s), ("Tas", "TasKoyu", "Beton")[k % 3], ry=k * 0.9, rx=0.3)
    return {"govde": (p, O)}


def makas():
    """Tel makası, yatık (sapları +Z'de); oyun onu dolabın kapağına asar."""
    p = Part()
    for s in (-1, 1):
        p.box((s * 0.07, 0.03, 0.24), (0.045, 0.035, 0.46), "BacaKirmizi", ry=s * 0.14)
        p.box((s * 0.028, 0.03, -0.09), (0.05, 0.03, 0.17), "Kepenk", ry=-s * 0.14)
    p.cyl((0, 0.005, 0.0), 0.035, 0.05, "Koyu", seg=10)
    return {"govde": (p, O)}


def kapi():
    """Ana kapının sürgülü kanadı: 3 m (z boyunca), 4.2 m; kök ortada."""
    d = Part()
    d.block(-0.09, 0.05, -1.55, 0.09, 4.2, 1.55, "BoruMavi")
    for z in (-1.5, -0.5, 0.5, 1.5):
        d.block(-0.14, 0.05, z - 0.07, 0.14, 4.2, z + 0.07, "Metal")
    for y in (0.1, 2.1, 4.1):
        d.block(-0.14, y - 0.06, -1.55, 0.14, y + 0.1, 1.55, "Metal")
    for k in range(8):
        d.box((0.0, 0.62, -1.35 + k * 0.386), (0.2, 0.16, 0.2), "Sari" if k % 2 else "Koyu")
    return {"kanat": (d, O)}


MODELS = {"kule": kule, "ranza": ranza, "parmaklik": parmaklik, "klozet": klozet, "masa": masa, "servis": servis, "makine": makine,
          "sepet": sepet, "tezgah": tezgah, "dolap": dolap, "pano": pano, "agirlik": agirlik, "pota": pota, "afis": afis, "tunel": tunel, "kapi": kapi, "makas": makas}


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
        print("CEZAEVI_OK", name, tris, "ucgen")
        if B.PREVIEW:
            os.makedirs(B.PREVIEW, exist_ok=True)
            B.preview(os.path.join(B.PREVIEW, name))


main()
