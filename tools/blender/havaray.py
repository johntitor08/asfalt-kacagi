# Asfalt Kaçağı: havaray (raya binen tek raylı tren) vagonları.
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/havaray.py -- [--onizleme KLASOR]
# Çıktı: assets/models/havaray/havaray_bas.glb (burunlu baş vagon), havaray_orta.glb (ara vagon).
#
# Biçim: tek "body" ağı. Model +Z'ye (gidiş yönüne) bakar; (0,0,0) rayın (kirişin) üst yüzünün ortasıdır.
# Vagon kirişi iki yandan saran etekleriyle rayın üstüne oturur. Renkler araclar.py paletinden gelir
# (beyaz gövde, deniz yeşili şerit); oyun boyamaz. Koordinatlar Godot ekseninde yazılır.

import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import araclar as A  # noqa: E402

OUT = os.path.join(A.ROOT, "assets", "models", "havaray")
L = 11.4          # vagon boyu
HW = 1.4          # yarı en
YB = 0.25         # taban (kiriş üstünden)
YT = 3.3          # tavan
BEAM_HW = 0.5     # kirişin yarı eni: etekler bunun dışında
CAR = {"paint": "Beyaz", "paint_dark": "Beyaz"}


def body_color(s, k):
    if k == 6:
        return "Alt"
    if k in (5, 7):
        return "Koyu"
    return "Beyaz"


def nose_color(s, k):
    if k == 6:
        return "Alt"
    if k in (5, 7):
        return "Koyu"
    if s in (2, 3) and k in (1, 2, 3):
        return "Cam"     # burnun üstü: geniş ön cam
    if s == 2 and k in (0, 4):
        return "Cam"     # kabinin yan camları
    return "Beyaz"


def sides(p, z0, z1, doors):
    """Yan pencere bandı, kapılar, şerit ve etekler (iki yan)."""
    for s in (1, -1):
        x = s * (HW + 0.004)
        p.box((x, 2.2, (z0 + z1) / 2), (0.012, 0.95, z1 - z0 - 0.6), "Cam")
        for z in doors:
            p.box((s * (HW + 0.008), 1.55, z), (0.014, 2.35, 1.3), "Koyu")
            p.box((s * (HW + 0.012), 1.55, z), (0.012, 2.25, 0.03), "Siyah")
            p.box((s * (HW + 0.012), 2.2, z), (0.012, 0.8, 1.15), "Cam")
        p.box((s * (HW + 0.006), 0.95, (z0 + z1) / 2), (0.012, 0.32, z1 - z0 - 0.1), "Havaray")
        p.box((s * (HW + 0.006), 0.72, (z0 + z1) / 2), (0.012, 0.08, z1 - z0 - 0.1), "HavarayKoyu")
        p.box((s * (HW + 0.006), 3.02, (z0 + z1) / 2), (0.012, 0.06, z1 - z0 - 0.1), "Havaray")
        # kirişi saran etek
        ex = s * (BEAM_HW + 0.08 + 0.35)
        p.box((ex, -0.45, 0), (0.7, 1.4, L - 2.4), "HavarayKoyu")
        for z in (-L / 2 + 2.2, L / 2 - 2.2):  # boji kapakları
            p.box((s * (BEAM_HW + 0.82), -0.7, z), (0.08, 0.7, 1.6), "Koyu")
    # tavan üstü klima kutuları
    for z in (-2.6, 2.6):
        p.box((0, YT + 0.12, z), (1.6, 0.24, 2.2), "Jant")


def middle(p, c):
    rings = [(-L / 2, HW - 0.05, YB + 0.05, YT - 0.05, 0.3, 0.12), (-L / 2 + 0.15, HW, YB, YT, 0.35, 0.15),
             (L / 2 - 0.15, HW, YB, YT, 0.35, 0.15), (L / 2, HW - 0.05, YB + 0.05, YT - 0.05, 0.3, 0.12)]
    p.loft(rings, body_color, ("Koyu", "Koyu"))
    sides(p, -L / 2 + 0.3, L / 2 - 0.3, (-2.9, 2.9))
    for z in (-L / 2 - 0.02, L / 2 + 0.02):  # körük
        p.box((0, 1.65, z), (1.5, 2.4, 0.05), "Siyah")


def head(p, c):
    zn = L / 2 - 1.6
    rings = [(-L / 2, HW - 0.05, YB + 0.05, YT - 0.05, 0.3, 0.12), (-L / 2 + 0.15, HW, YB, YT, 0.35, 0.15),
             (zn, HW, YB, YT, 0.35, 0.15), (zn + 0.8, HW - 0.06, YB + 0.08, YT - 0.35, 0.5, 0.2),
             (zn + 1.35, HW - 0.25, YB + 0.25, YT - 1.05, 0.55, 0.25), (L / 2, HW - 0.55, YB + 0.55, YT - 1.75, 0.4, 0.2)]
    p.loft(rings, nose_color, ("Koyu", "HavarayKoyu"))
    sides(p, -L / 2 + 0.3, zn, (-3.2, 1.6))
    for s in (1, -1):  # farlar ve stoplar (arkadaki baş vagon ters döner)
        p.box((s * 0.55, 0.95, L / 2 - 0.12), (0.34, 0.16, 0.14), "Far")
        p.box((s * 0.55, 0.72, L / 2 - 0.1), (0.3, 0.08, 0.12), "Stop")
    p.box((0, 0.84, L / 2 - 0.02), (0.9, 0.08, 0.06), "Havaray")
    p.box((0, 1.65, -L / 2 - 0.02), (1.5, 2.4, 0.05), "Siyah")  # arka körük


MODELS = {"havaray_bas": head, "havaray_orta": middle}


def build(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = A.make_palette()
    p = A.Part(CAR)
    MODELS[name](p, CAR)
    p.to_object("body", mat)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name in MODELS:
        build(name)
        A.export(os.path.join(OUT, name + ".glb"))
        print("HAVARAY_OK", name, len(bpy.data.objects["body"].data.polygons), "yuz")
        if A.PREVIEW:
            os.makedirs(A.PREVIEW, exist_ok=True)
            A.preview(os.path.join(A.PREVIEW, name))


main()
