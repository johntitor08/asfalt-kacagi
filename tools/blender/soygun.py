# Asfalt Kaçağı: Büyük Soygun'un iç mekân modelleri (vitrin, para ve altın yığını, kasa kapısı, güvenlik
# kamerası ve masası, depo rafı, banko, sütun, plan panosu).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/soygun.py -- [--onizleme KLASOR] [--sadece vitrin,raf]
# Çıktı: assets/models/soygun/<ad>.glb. Yardımcılar ve palet binalar.py'dendir.
# Biçim: model +Z'ye bakar, kökü zemindedir; iç mekân hücresi 1.5 m'dir (heist_site.gd). "duvar" oyunda
# boyanır, "isik" parlar, "cam" saydam olur. Kasa kapısının kanadı ("kanat") menteşesinden, kameranın
# başı ("bas") askısından döner. Vitrinin ve yığınların "mal" parçası alınınca gizlenir.

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import binalar as B  # noqa: E402

OUT = os.path.join(B.ROOT, "assets", "models", "soygun")
Part, g = B.Part, B.g
O = (0, 0, 0)


def vitrin():
    p, m = Part(), Part()
    p.block(-0.62, 0.0, -0.4, 0.62, 0.08, 0.4, "Koyu")
    p.block(-0.66, 0.08, -0.44, 0.66, 0.62, 0.44, "AhsapKoyu")
    p.block(-0.68, 0.62, -0.46, 0.68, 0.67, 0.46, "Altin")
    p.block(-0.62, 0.67, -0.4, 0.62, 0.69, 0.4, "Mor")
    for x in (-0.64, 0.64):
        for z in (-0.42, 0.42):
            p.block(x - 0.018, 0.67, z - 0.018, x + 0.018, 1.12, z + 0.018, "Altin")
    for s in (-1, 1):  # üst çerçeve: ortası cam, takılar yukarıdan da görünür
        p.block(-0.66, 1.12, s * 0.42 - 0.02, 0.66, 1.15, s * 0.42 + 0.02, "Altin")
        p.block(s * 0.64 - 0.02, 1.12, -0.44, s * 0.64 + 0.02, 1.15, 0.44, "Altin")
    p.block(-0.63, 0.69, -0.41, 0.63, 1.12, 0.41, "GLASS")
    p.block(-0.6, 1.1, 0.36, 0.6, 1.115, 0.39, "LIGHT")
    for k in range(4):  # kolye yastıkları, bilezikler, saatler
        x = -0.45 + k * 0.3
        m.box((x, 0.75, -0.12), (0.2, 0.05, 0.22), "Cerceve", rx=-0.35)
        for q in range(7):
            a = math.pi * (0.15 + 0.7 * q / 6)
            m.box((x + 0.07 * math.cos(a), 0.79, -0.06 - 0.07 * math.sin(a)), (0.026, 0.02, 0.026), "Altin")
        m.ball((x, 0.8, -0.03), 0.022, ("Turuncu", "BoruMavi", "CaliAcik", "Pembe")[k])
        m.cyl((x, 0.69, 0.2), 0.05, 0.045, "Altin" if k % 2 else "MetalAcik", seg=10)
    return {"govde": (p, O), "mal": (m, O)}


def para():
    p, m = Part(), Part()
    p.block(-0.6, 0.0, -0.45, 0.6, 0.05, 0.45, "Ahsap")
    for z in (-0.35, 0.0, 0.35):
        p.block(-0.6, 0.05, z - 0.06, 0.6, 0.12, z + 0.06, "AhsapKoyu")
    p.block(-0.62, 0.12, -0.47, 0.62, 0.15, 0.47, "Ahsap")
    for y in range(4):
        for i in range(4):
            for k in range(3):
                if y == 3 and (i + k) % 3 == 0:
                    continue
                x, z = -0.42 + i * 0.28, -0.28 + k * 0.28
                m.box((x, 0.22 + y * 0.135, z), (0.255, 0.125, 0.25), "Cim", ry=0.05 * ((i * 3 + k + y) % 3 - 1))
                m.box((x, 0.221 + y * 0.135, z), (0.07, 0.13, 0.256), "Cerceve", ry=0.05 * ((i * 3 + k + y) % 3 - 1))
    return {"govde": (p, O), "mal": (m, O)}


def altin():
    p, m = Part(), Part()
    p.block(-0.55, 0.0, -0.4, 0.55, 0.5, 0.4, "Metal")
    p.block(-0.58, 0.5, -0.43, 0.58, 0.55, 0.43, "Koyu")
    for z in (-0.41, 0.41):
        p.block(-0.45, 0.12, z - 0.005, 0.45, 0.4, z + 0.005, "MetalAcik")
    for y, (nx, nz) in enumerate(((4, 3), (3, 3), (2, 2))):
        for i in range(nx):
            for k in range(nz):
                x, z = (i - (nx - 1) / 2) * 0.24, (k - (nz - 1) / 2) * 0.23
                b = 0.555 + y * 0.095
                w, d = 0.105, 0.095
                vs = [(x - w, b, z - d), (x + w, b, z - d), (x + w, b, z + d), (x - w, b, z + d),
                      (x - w * 0.75, b + 0.09, z - d * 0.75), (x + w * 0.75, b + 0.09, z - d * 0.75),
                      (x + w * 0.75, b + 0.09, z + d * 0.75), (x - w * 0.75, b + 0.09, z + d * 0.75)]
                m.solid(vs, [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)],
                        lambda f: "Sari" if f == 1 else "Altin")
    return {"govde": (p, O), "mal": (m, O)}


def kasa_kapisi():
    """1.5 m'lik duvar boşluğunu kapatır (x boyunca); menteşe -x kenarında, ön yüz +Z."""
    f, d = Part(), Part()
    for x in (-0.73, 0.73):
        f.block(x - 0.06, 0.0, -0.32, x + 0.06, 2.9, 0.32, "Metal")
    f.block(-0.79, 2.62, -0.32, 0.79, 2.9, 0.32, "Metal")
    f.block(-0.67, 0.0, -0.3, 0.67, 0.03, 0.3, "Koyu")
    # kanadın yerel kökü menteşede: x 0..1.34
    c = 0.67
    d.block(0.0, 0.04, -0.12, 1.34, 2.6, 0.12, "MetalAcik")
    d.cyl((c, 1.35, 0.12), 0.6, 0.1, "Metal", seg=24, axis="z", cap="MetalAcik")
    d.cyl((c, 1.35, 0.22), 0.46, 0.05, "Koyu", seg=24, axis="z", cap="Metal")
    for k in range(12):
        a = 2 * math.pi * k / 12
        d.cyl((c + 0.53 * math.cos(a), 1.35 + 0.53 * math.sin(a), 0.2), 0.03, 0.05, "Altin", seg=6, axis="z")
    d.cyl((c, 1.35, 0.27), 0.05, 0.16, "Koyu", seg=8, axis="z")
    for k in range(5):  # dümen kolları
        a = 2 * math.pi * k / 5 + 0.3
        B.beam(d, (c, 1.35, 0.4), (c + 0.3 * math.cos(a), 1.35 + 0.3 * math.sin(a), 0.4), 0.035, "Altin")
        d.ball((c + 0.31 * math.cos(a), 1.35 + 0.31 * math.sin(a), 0.4), 0.045, "Altin")
    d.block(1.02, 2.15, 0.12, 1.24, 2.4, 0.17, "Koyu")   # tuş takımı
    d.block(1.05, 2.31, 0.17, 1.21, 2.37, 0.176, "LIGHT")
    for y in (0.5, 1.35, 2.2):
        d.cyl((0.0, y - 0.12, 0.13), 0.05, 0.24, "Koyu", seg=8)
    return {"cerceve": (f, O), "kanat": (d, (-0.67, 0, 0))}


def kamera():
    """Kök tavandaki askı noktası; baş +Z'ye bakar."""
    p, h = Part(), Part()
    p.cyl((0, -0.03, 0), 0.09, 0.03, "Koyu", seg=10)
    p.cyl((0, -0.2, 0), 0.022, 0.18, "Metal", seg=6)
    h.block(-0.075, -0.09, -0.16, 0.075, 0.06, 0.2, "Cerceve")
    h.block(-0.085, 0.06, -0.17, 0.085, 0.075, 0.25, "MetalAcik")
    h.cyl((0, -0.015, 0.2), 0.05, 0.04, "Koyu", seg=10, axis="z")
    h.block(0.035, 0.025, 0.2, 0.06, 0.05, 0.206, "BacaKirmizi")
    return {"aski": (p, O), "bas": (h, (0, -0.22, 0))}


def masa():
    """Güvenlik masası: üç ekran, tuşlar, bardak."""
    p = Part()
    p.block(-0.7, 0.72, -0.35, 0.7, 0.77, 0.35, "AhsapKoyu")
    for x in (-0.66, 0.66):
        p.block(x - 0.03, 0.0, -0.33, x + 0.03, 0.72, 0.33, "Metal")
    p.block(-0.66, 0.2, -0.33, 0.66, 0.7, -0.3, "Metal")
    for k, (x, r) in enumerate(((-0.44, 0.35), (0.0, 0.0), (0.44, -0.35))):
        p.box((x, 1.02, -0.16 + abs(x) * 0.12), (0.4, 0.28, 0.03), "Koyu", ry=r)
        p.box((x + 0.018 * math.sin(r), 1.02, -0.143 + abs(x) * 0.12), (0.36, 0.24, 0.008), "BoruMavi", ry=r)
        for q in range(3):
            p.box((x + 0.03 * math.sin(r), 0.95 + q * 0.07, -0.137 + abs(x) * 0.12), (0.3 - q * 0.06, 0.012, 0.004), "CaliAcik" if k != 1 else "Turuncu", ry=r)
        p.block(x - 0.03, 0.77, -0.17, x + 0.03, 0.9, -0.14, "Koyu")
    p.block(-0.22, 0.77, 0.05, 0.22, 0.795, 0.2, "Koyu")
    p.cyl((0.5, 0.77, 0.14), 0.035, 0.09, "Cerceve", seg=8, cap="Kapi")
    return {"govde": (p, O)}


def raf():
    """Bir hücrelik (1.5 x 1.5 m) koli yığını; görüşü keser."""
    p = Part()
    for x in (-0.7, 0.7):
        for z in (-0.7, 0.7):
            p.block(x - 0.04, 0.0, z - 0.04, x + 0.04, 2.7, z + 0.04, "TabelaMavi")
    for y in (0.12, 1.02, 1.92):
        p.block(-0.74, y, -0.74, 0.74, y + 0.06, 0.74, "Turuncu")
        for i in range(2):
            for k in range(2):
                h = 0.72 - 0.09 * ((i + 2 * k + int(y)) % 3)
                c = ("Ahsap", "Kepenk", "Ahsap", "PanjurKahve")[(i * 2 + k + int(y * 3)) % 4]
                x, z = -0.34 + i * 0.68, -0.34 + k * 0.68
                p.box((x, y + 0.06 + h / 2, z), (0.62, h, 0.62), c)
                p.box((x, y + 0.061 + h / 2, z), (0.1, h, 0.626), "Cerceve")
    return {"govde": (p, O)}


def banko():
    """Bir hücrelik tezgâh; üstünden görülür, üstünden geçilmez."""
    p = Part()
    p.block(-0.75, 0.0, -0.75, 0.75, 1.0, 0.75, "WALL")
    p.block(-0.75, 0.0, -0.76, 0.75, 0.1, 0.76, "Koyu")
    p.block(-0.75, 1.0, -0.78, 0.75, 1.07, 0.78, "Tas")
    for z in (-0.755, 0.755):
        for x in (-0.5, 0.0, 0.5):
            p.block(x - 0.2, 0.2, z - 0.004, x + 0.2, 0.86, z + 0.004, "AhsapKoyu")
    return {"govde": (p, O)}


def sutun():
    p = Part()
    p.block(-0.62, 0.0, -0.62, 0.62, 0.35, 0.62, "Tas")
    p.cyl((0, 0.35, 0), 0.5, 0.12, "Altin", seg=16)
    p.cyl((0, 0.47, 0), 0.46, 2.65, "Cerceve", seg=16, r2=0.42)
    p.cyl((0, 3.12, 0), 0.5, 0.12, "Altin", seg=16)
    p.block(-0.62, 3.24, -0.62, 0.62, 3.6, 0.62, "Tas")
    return {"govde": (p, O)}


def pano():
    """Gizli yerin plan panosu: iki ayaklı mantar pano, üstünde kroki, fotoğraflar ve kırmızı ip."""
    p = Part()
    for x in (-0.8, 0.8):
        p.block(x - 0.04, 0.0, -0.04, x + 0.04, 2.0, 0.04, "AhsapKoyu")
        p.block(x - 0.04, 0.0, -0.35, x + 0.04, 0.06, 0.35, "AhsapKoyu")
    p.block(-0.85, 0.8, -0.03, 0.85, 2.0, 0.03, "Ahsap")
    for y in (0.78, 2.0):
        p.block(-0.88, y - 0.03, -0.045, 0.88, y + 0.03, 0.045, "AhsapKoyu")
    p.box((-0.38, 1.42, 0.035), (0.72, 0.85, 0.008), "BoruMavi")  # kroki
    for a in ((-0.7, 1.08, -0.06, 1.1), (-0.7, 1.72, -0.06, 1.74), (-0.71, 1.08, -0.69, 1.74), (-0.08, 1.08, -0.06, 1.74),
              (-0.45, 1.08, -0.43, 1.5), (-0.45, 1.48, -0.2, 1.5)):
        p.block(a[0], a[1], 0.038, a[2], a[3], 0.044, "Cerceve")
    pts = []
    for k, (x, y) in enumerate(((0.22, 1.72), (0.6, 1.62), (0.28, 1.28), (0.62, 1.12))):
        p.box((x, y, 0.036), (0.26, 0.3, 0.01), "Cerceve", ry=0.0)
        p.box((x, y + 0.03, 0.043), (0.21, 0.19, 0.006), ("Koyu", "TabelaKirmizi", "TasKoyu", "PanjurYesil")[k])
        p.ball((x, y + 0.13, 0.05), 0.018, "BacaKirmizi")
        pts.append((x, y + 0.13, 0.055))
    for a, b in ((0, 1), (1, 2), (2, 3), (0, 2)):
        B.beam(p, pts[a], pts[b], 0.008, "BacaKirmizi")
    B.beam(p, pts[0], (-0.2, 1.5, 0.055), 0.008, "BacaKirmizi")
    return {"govde": (p, O)}


MODELS = {"vitrin": vitrin, "para": para, "altin": altin, "kasa_kapisi": kasa_kapisi, "kamera": kamera, "masa": masa,
          "raf": raf, "banko": banko, "sutun": sutun, "pano": pano}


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
        print("SOYGUN_OK", name, tris, "ucgen")
        if B.PREVIEW:
            os.makedirs(B.PREVIEW, exist_ok=True)
            B.preview(os.path.join(B.PREVIEW, name))


main()
