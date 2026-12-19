# Asfalt Kaçağı: ev eşyaları (yaşam simülasyonu).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/esyalar.py -- [--onizleme KLASOR] [--sadece ad,ad]
# Çıktı: assets/models/ev/<ad>.glb
#
# Biçim (Home'un beklediği): tek ağ ("esya"), önü +Z'ye bakar, (0,0,0) zeminde ve tabanının ortasındadır.
# Tabanlar life_data.gd'deki ITEMS boyutlarına (0,5 m'lik kareler) sığar. Renkler palet dokusundan gelir.

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import araclar as A  # noqa: E402

OUT = os.path.join(A.ROOT, "assets", "models", "ev")
PAL = [
    ("ahsap", (0.62, 0.42, 0.25)), ("ahsap_koyu", (0.40, 0.26, 0.16)), ("ahsap_acik", (0.80, 0.64, 0.44)),
    ("beyaz", (0.93, 0.93, 0.91)), ("gri", (0.62, 0.64, 0.67)), ("koyu", (0.16, 0.17, 0.19)), ("siyah", (0.07, 0.07, 0.08)),
    ("metal", (0.76, 0.78, 0.80)), ("turuncu", (0.90, 0.46, 0.16)), ("kirmizi", (0.76, 0.20, 0.18)),
    ("mavi", (0.22, 0.42, 0.66)), ("lacivert", (0.13, 0.20, 0.38)), ("turkuaz", (0.20, 0.60, 0.60)),
    ("yesil", (0.28, 0.52, 0.27)), ("yesil_acik", (0.45, 0.66, 0.32)), ("sari", (0.94, 0.76, 0.26)),
    ("krem", (0.92, 0.86, 0.74)), ("pembe", (0.88, 0.58, 0.60)), ("mor", (0.46, 0.32, 0.56)),
    ("su", (0.42, 0.74, 0.86)), ("cam", (0.70, 0.84, 0.90)), ("ekran", (0.10, 0.22, 0.34)), ("toprak", (0.34, 0.22, 0.15)),
    ("isik", (1.00, 0.93, 0.70)), ("bakir", (0.72, 0.42, 0.25)),
]
A.PALETTE[:] = PAL
A.INDEX.clear()
A.INDEX.update({n: i for i, (n, _) in enumerate(PAL)})


def cyl(p, x, y, z, r, h, color, seg=14, r2=None, cap=None):
    """Dik silindir / kesik koni: tabanı y'de."""
    r2 = r if r2 is None else r2
    vs = []
    for yy, rr in ((y, r), (y + h, r2)):
        for k in range(seg):
            a = 2 * math.pi * k / seg
            vs.append((x + rr * math.cos(a), yy, z + rr * math.sin(a)))
    fs = [(k, (k + 1) % seg, seg + (k + 1) % seg, seg + k) for k in range(seg)]
    fs += [tuple(range(seg)), tuple(range(2 * seg - 1, seg - 1, -1))]
    cap = cap or color
    p.solid(vs, fs, lambda i, n, c: cap if i >= seg else color)


def box(p, x, y, z, w, h, d, color, rx=0.0):
    """Kutu: (x, z) ortası, y tabanı."""
    p.box((x, y + h / 2, z), (w, h, d), color, rx=rx)


def legs(p, w, d, h, color, t=0.05, y=0.0):
    for sx in (1, -1):
        for sz in (1, -1):
            box(p, sx * (w / 2 - t), y, sz * (d / 2 - t), t, h, t, color)


def yatak_eski(p):  # 1 x 2
    legs(p, 0.92, 1.86, 0.22, "ahsap_koyu")
    box(p, 0, 0.2, 0, 0.94, 0.1, 1.9, "ahsap")
    box(p, 0, 0.3, 0.02, 0.88, 0.16, 1.8, "beyaz")
    box(p, 0, 0.33, 0.32, 0.92, 0.16, 1.2, "mavi")
    box(p, 0, 0.47, -0.24, 0.92, 0.035, 0.14, "krem")
    box(p, 0, 0.46, -0.68, 0.56, 0.1, 0.32, "krem")
    box(p, 0, 0.0, -0.95, 0.96, 0.78, 0.05, "ahsap")


def yatak_cift(p):  # 2 x 2
    box(p, 0, 0.04, 0, 1.8, 0.26, 1.9, "ahsap_koyu")
    box(p, 0, 0.3, 0.02, 1.7, 0.2, 1.82, "beyaz")
    box(p, 0, 0.34, 0.3, 1.78, 0.19, 1.26, "turkuaz")
    box(p, 0, 0.5, -0.28, 1.78, 0.045, 0.2, "krem")
    for s in (1, -1):
        box(p, s * 0.42, 0.5, -0.66, 0.66, 0.13, 0.36, "krem")
        box(p, s * 0.42, 0.56, -0.5, 0.42, 0.12, 0.2, "turuncu", rx=-0.5)
    box(p, 0, 0.0, -0.95, 1.9, 1.05, 0.08, "ahsap")
    for k in range(4):
        box(p, -0.69 + k * 0.46, 0.55, -0.9, 0.42, 0.44, 0.04, "krem")


def dus(p):  # 1 x 1
    box(p, 0, 0, 0, 0.98, 0.1, 0.98, "beyaz")
    box(p, 0, 0.1, 0, 0.86, 0.012, 0.86, "gri")
    box(p, 0, 0.1, -0.47, 0.98, 2.0, 0.04, "cam")
    box(p, -0.47, 0.1, 0, 0.04, 2.0, 0.96, "su")
    for x, z in ((0.47, -0.47), (-0.47, 0.47), (0.47, 0.47), (-0.47, -0.47)):
        box(p, x, 0.1, z, 0.04, 2.02, 0.04, "metal")
    box(p, 0, 2.08, 0.47, 0.98, 0.04, 0.04, "metal")
    box(p, 0.47, 2.08, 0, 0.04, 0.04, 0.98, "metal")
    box(p, 0.2, 0.95, -0.43, 0.04, 1.0, 0.04, "metal")
    p.beam((0.2, 1.95, -0.43), (0.2, 1.95, -0.2), 0.04, 0.04, "metal")
    cyl(p, 0.2, 1.88, -0.18, 0.1, 0.05, "metal", r2=0.05)
    box(p, 0.2, 1.05, -0.41, 0.16, 0.06, 0.06, "kirmizi")


def klozet(p):  # 0.5 x 1
    box(p, 0, 0.0, -0.08, 0.24, 0.3, 0.46, "beyaz")
    cyl(p, 0, 0.28, 0.06, 0.2, 0.14, "beyaz", r2=0.23)
    cyl(p, 0, 0.42, 0.06, 0.235, 0.035, "ahsap_acik")
    box(p, 0, 0.3, -0.36, 0.44, 0.5, 0.2, "beyaz")
    box(p, 0, 0.8, -0.36, 0.46, 0.04, 0.22, "gri")
    cyl(p, 0.0, 0.84, -0.36, 0.04, 0.02, "metal", seg=10)


def lavabo(p):  # 1 x 0.5
    box(p, 0, 0, -0.02, 0.8, 0.72, 0.42, "turkuaz")
    box(p, 0, 0.72, 0, 0.94, 0.08, 0.48, "beyaz")
    cyl(p, 0, 0.79, 0.03, 0.17, 0.015, "su", seg=14)
    box(p, 0, 0.8, -0.19, 0.05, 0.16, 0.05, "metal")
    p.beam((0, 0.95, -0.19), (0, 0.92, -0.04), 0.04, 0.035, "metal")
    for s in (1, -1):
        box(p, s * 0.2, 0.1, 0.2, 0.34, 0.5, 0.02, "krem")
        box(p, s * 0.06, 0.36, 0.22, 0.02, 0.1, 0.02, "metal")
    box(p, 0, 1.15, -0.22, 0.7, 0.72, 0.03, "metal")
    box(p, 0, 1.19, -0.2, 0.62, 0.64, 0.02, "cam")


def buzdolabi(p, c="beyaz", c2="gri"):  # 1 x 1 (0.8 derin)
    box(p, 0, 0.04, -0.08, 0.78, 1.8, 0.72, c)
    box(p, 0, 0.06, 0.29, 0.76, 1.1, 0.04, c2 if c != "beyaz" else "beyaz")
    box(p, 0, 1.2, 0.29, 0.76, 0.62, 0.04, c2 if c != "beyaz" else "beyaz")
    box(p, 0, 1.165, 0.28, 0.78, 0.03, 0.04, "koyu")
    box(p, -0.3, 0.75, 0.33, 0.035, 0.34, 0.04, "metal")
    box(p, -0.3, 1.28, 0.33, 0.035, 0.26, 0.04, "metal")
    for x, y, col in ((0.16, 1.5, "kirmizi"), (0.24, 1.42, "sari"), (0.1, 1.38, "yesil")):
        box(p, x, y, 0.315, 0.06, 0.06, 0.015, col)


def ocak(p):  # 1 x 1
    box(p, 0, 0, -0.12, 0.84, 0.86, 0.66, "beyaz")
    box(p, 0, 0.86, -0.12, 0.88, 0.04, 0.7, "koyu")
    for sx in (1, -1):
        for sz in (1, -1):
            cyl(p, sx * 0.2, 0.9, -0.12 + sz * 0.16, 0.11, 0.015, "gri" if sx * sz > 0 else "kirmizi", seg=12)
    box(p, 0, 0.16, 0.22, 0.66, 0.42, 0.03, "koyu")
    box(p, 0, 0.22, 0.24, 0.52, 0.26, 0.015, "ekran")
    box(p, 0, 0.62, 0.25, 0.6, 0.03, 0.03, "metal")
    for k in range(4):
        box(p, -0.27 + k * 0.18, 0.73, 0.22, 0.06, 0.06, 0.04, "koyu")
    cyl(p, 0.2, 0.915, -0.28, 0.12, 0.14, "kirmizi", cap="metal")      # tencere
    box(p, 0, 1.62, -0.26, 0.84, 0.14, 0.4, "metal")                     # davlumbaz
    box(p, 0, 1.76, -0.34, 0.3, 0.5, 0.22, "metal")


def tezgah(p):  # 1 x 1
    box(p, 0, 0.08, -0.14, 0.96, 0.76, 0.62, "krem")
    box(p, 0, 0.0, -0.18, 0.9, 0.08, 0.5, "koyu")
    box(p, 0, 0.84, -0.12, 1.0, 0.06, 0.7, "ahsap_koyu")
    for s in (1, -1):
        box(p, s * 0.24, 0.12, 0.18, 0.44, 0.68, 0.02, "beyaz")
        box(p, s * 0.06, 0.6, 0.2, 0.025, 0.12, 0.025, "metal")
    box(p, -0.22, 0.9, -0.12, 0.34, 0.03, 0.24, "ahsap_acik")
    box(p, -0.26, 0.93, -0.12, 0.14, 0.07, 0.08, "turuncu")
    cyl(p, 0.28, 0.9, -0.24, 0.06, 0.2, "cam", seg=10, r2=0.05)
    box(p, 0, 1.5, -0.32, 0.98, 0.5, 0.3, "krem")
    box(p, 0.0, 1.52, -0.165, 0.02, 0.46, 0.015, "ahsap_koyu")


def masa(p):  # 1.5 x 1
    legs(p, 1.3, 0.8, 0.7, "ahsap_koyu", t=0.07)
    box(p, 0, 0.7, 0, 1.42, 0.05, 0.92, "ahsap")
    box(p, 0, 0.752, 0, 0.4, 0.006, 0.92, "krem")
    cyl(p, 0, 0.758, 0, 0.13, 0.07, "turkuaz", r2=0.18)
    for x, z in ((0.04, 0.03), (-0.06, 0.0), (0.02, -0.07)):
        cyl(p, x, 0.8, z, 0.05, 0.07, "kirmizi" if x > 0 else "yesil_acik", seg=8, r2=0.035)


def sandalye(p):  # 0.5 x 0.5
    legs(p, 0.42, 0.42, 0.44, "ahsap_koyu", t=0.045)
    box(p, 0, 0.44, 0, 0.44, 0.05, 0.44, "ahsap")
    box(p, 0, 0.49, 0.01, 0.38, 0.03, 0.38, "turuncu")
    for s in (1, -1):
        box(p, s * 0.19, 0.49, -0.19, 0.045, 0.46, 0.045, "ahsap_koyu")
    for y in (0.62, 0.8):
        box(p, 0, y, -0.19, 0.36, 0.1, 0.03, "ahsap")


def koltuk(p, a="turuncu", b="krem"):  # 2 x 1
    box(p, 0, 0.1, -0.02, 1.86, 0.26, 0.82, a)
    box(p, 0, 0.36, -0.34, 1.86, 0.48, 0.2, a, rx=-0.12)
    for s in (1, -1):
        box(p, s * 0.85, 0.1, -0.02, 0.2, 0.52, 0.84, a)
        box(p, s * 0.37, 0.36, 0.06, 0.72, 0.14, 0.66, b)
        box(p, s * 0.37, 0.5, -0.2, 0.68, 0.36, 0.14, b, rx=-0.16)
        box(p, s * 0.8, 0.0, 0.3, 0.07, 0.1, 0.07, "ahsap_koyu")
        box(p, s * 0.8, 0.0, -0.34, 0.07, 0.1, 0.07, "ahsap_koyu")
    box(p, 0.58, 0.52, -0.02, 0.32, 0.3, 0.1, "turkuaz", rx=-0.35)


def kanepe_luks(p):
    koltuk(p, "lacivert", "mavi")


def tv(p):  # 1.5 x 0.5
    box(p, 0, 0.08, 0, 1.44, 0.36, 0.42, "ahsap")
    legs(p, 1.4, 0.4, 0.08, "koyu")
    for s in (1, -1):
        box(p, s * 0.36, 0.12, 0.21, 0.66, 0.28, 0.015, "ahsap_acik")
        box(p, s * 0.36, 0.24, 0.225, 0.14, 0.02, 0.02, "metal")
    box(p, 0, 0.44, -0.04, 0.4, 0.03, 0.2, "koyu")
    box(p, 0, 0.47, -0.06, 0.08, 0.08, 0.04, "koyu")
    box(p, 0, 0.54, -0.06, 1.2, 0.7, 0.05, "siyah")
    box(p, 0, 0.57, -0.03, 1.14, 0.63, 0.01, "ekran")


def kitaplik(p):  # 1 x 0.5
    box(p, 0, 0, -0.18, 0.94, 1.8, 0.04, "ahsap_koyu")
    for s in (1, -1):
        box(p, s * 0.46, 0, 0, 0.04, 1.8, 0.4, "ahsap")
    cols = ["kirmizi", "mavi", "sari", "yesil", "mor", "krem", "turuncu", "turkuaz", "lacivert"]
    n = 0
    for k in range(5):
        y = 0.04 + k * 0.435
        box(p, 0, y, 0, 0.92, 0.035, 0.4, "ahsap")
        if k == 4:
            break
        x = -0.42
        while x < (0.1 if k == 1 else 0.36):
            w = 0.04 + 0.02 * ((n * 7) % 3)
            h = 0.24 + 0.03 * ((n * 5) % 4)
            box(p, x + w / 2, y + 0.035, -0.02, w * 0.92, h, 0.24, cols[(n * 4) % len(cols)])
            x += w
            n += 1
    cyl(p, 0.28, 0.51, 0.0, 0.07, 0.1, "bakir", r2=0.09, seg=10)
    cyl(p, 0.28, 0.61, 0.0, 0.1, 0.14, "yesil", r2=0.03, seg=8)


def bilgisayar(p):  # 1.5 x 1
    for s in (1, -1):
        box(p, s * 0.62, 0, -0.14, 0.05, 0.72, 0.56, "koyu")
    box(p, 0, 0.72, -0.14, 1.4, 0.05, 0.66, "ahsap_acik")
    box(p, 0.42, 0.36, -0.14, 0.34, 0.34, 0.5, "beyaz")
    box(p, 0, 0.77, -0.3, 0.26, 0.02, 0.16, "koyu")
    box(p, 0, 0.79, -0.33, 0.05, 0.14, 0.04, "koyu")
    box(p, 0, 0.88, -0.32, 0.72, 0.44, 0.04, "siyah")
    box(p, 0, 0.905, -0.295, 0.67, 0.39, 0.01, "ekran")
    box(p, 0, 0.77, -0.02, 0.42, 0.02, 0.14, "koyu")
    box(p, 0.3, 0.77, -0.02, 0.06, 0.025, 0.1, "koyu")
    cyl(p, -0.5, 0.77, -0.1, 0.045, 0.1, "kirmizi", seg=10)
    cyl(p, 0, 0.02, 0.3, 0.2, 0.04, "koyu", seg=10)        # tabure
    cyl(p, 0, 0.06, 0.3, 0.035, 0.36, "metal", seg=8)
    cyl(p, 0, 0.42, 0.3, 0.2, 0.07, "turkuaz", seg=14)


def baglama(p):  # 0.5 x 0.5: ayaklı bağlama
    cyl(p, 0, 0, 0, 0.2, 0.03, "ahsap_koyu", seg=12)
    box(p, 0, 0.03, -0.08, 0.04, 0.6, 0.04, "ahsap_koyu")
    cyl(p, 0, 0.1, 0.02, 0.07, 0.1, "bakir", r2=0.16, seg=12)
    cyl(p, 0, 0.2, 0.02, 0.16, 0.16, "bakir", r2=0.12, seg=12)
    cyl(p, 0, 0.36, 0.02, 0.12, 0.12, "bakir", r2=0.04, seg=12)
    box(p, 0, 0.18, 0.15, 0.2, 0.2, 0.02, "ahsap_acik")
    box(p, 0, 0.42, 0.03, 0.045, 0.78, 0.035, "ahsap_koyu")
    for k in range(6):
        box(p, 0, 0.56 + k * 0.09, 0.052, 0.05, 0.008, 0.008, "krem")
    box(p, 0, 1.2, 0.02, 0.06, 0.14, 0.03, "ahsap")
    for k in range(3):
        box(p, 0.05, 1.22 + k * 0.04, 0.02, 0.06, 0.015, 0.015, "krem")


def kosu_bandi(p):  # 1 x 2
    box(p, 0, 0.02, 0.06, 0.78, 0.14, 1.6, "koyu")
    box(p, 0, 0.16, 0.1, 0.52, 0.012, 1.46, "gri")
    for k in range(6):
        box(p, 0, 0.173, -0.5 + k * 0.24, 0.52, 0.003, 0.02, "koyu")
    for s in (1, -1):
        p.beam((s * 0.36, 0.12, -0.62), (s * 0.36, 1.12, -0.76), 0.06, 0.06, "metal")
        p.beam((s * 0.36, 0.95, -0.74), (s * 0.36, 0.95, -0.28), 0.05, 0.05, "turuncu")
    box(p, 0, 1.08, -0.78, 0.8, 0.26, 0.07, "koyu", rx=-0.35)
    box(p, 0, 1.12, -0.735, 0.4, 0.16, 0.02, "ekran", rx=-0.35)


def telefon(p):  # 0.5 x 0.5: sehpada telefon
    legs(p, 0.4, 0.4, 0.6, "ahsap_koyu", t=0.04)
    box(p, 0, 0.6, 0, 0.44, 0.04, 0.44, "ahsap")
    box(p, 0, 0.3, 0, 0.38, 0.03, 0.38, "ahsap")
    box(p, 0, 0.64, 0.02, 0.24, 0.08, 0.2, "kirmizi")
    box(p, 0, 0.71, 0.08, 0.14, 0.02, 0.1, "krem", rx=0.5)
    box(p, 0, 0.75, -0.05, 0.3, 0.05, 0.06, "kirmizi")
    for s in (1, -1):
        box(p, s * 0.12, 0.72, -0.05, 0.07, 0.05, 0.08, "kirmizi")


def pikap(p):  # 1 x 0.5
    legs(p, 0.84, 0.4, 0.2, "ahsap_koyu", t=0.04)
    box(p, 0, 0.2, 0, 0.88, 0.44, 0.44, "ahsap")
    box(p, 0, 0.24, 0.222, 0.8, 0.34, 0.01, "ahsap_acik")
    for s in (1, -1):
        p.cyl((s * 0.24, 0.41, 0.23), 0.13, 0.02, "z", "koyu", seg=14, cap="gri")
    box(p, -0.08, 0.64, 0, 0.5, 0.04, 0.38, "koyu")
    cyl(p, -0.1, 0.68, 0, 0.16, 0.012, "siyah", seg=18)
    cyl(p, -0.1, 0.692, 0, 0.05, 0.004, "turuncu", seg=12)
    p.beam((0.12, 0.71, -0.13), (-0.02, 0.71, 0.05), 0.015, 0.015, "metal")
    for k in range(5):
        box(p, 0.26 + k * 0.03, 0.64, 0.02, 0.018, 0.26, 0.28, ["kirmizi", "sari", "mor", "mavi", "krem"][k])


def hali(p):  # 2 x 1.5
    box(p, 0, 0.0, 0, 1.94, 0.012, 1.44, "kirmizi")
    box(p, 0, 0.012, 0, 1.74, 0.002, 1.24, "krem")
    box(p, 0, 0.014, 0, 1.62, 0.002, 1.12, "lacivert")
    for k in range(3):
        x = -0.5 + k * 0.5
        for w, c, y in ((0.36, "kirmizi", 0.016), (0.24, "sari", 0.018), (0.12, "lacivert", 0.02)):
            p.solid([(x - w / 2, y, 0), (x, y, w * 0.9), (x + w / 2, y, 0), (x, y, -w * 0.9),
                     (x - w / 2, y + .002, 0), (x, y + .002, w * 0.9), (x + w / 2, y + .002, 0), (x, y + .002, -w * 0.9)],
                    [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], c)
    for s in (1, -1):
        for k in range(16):
            box(p, s * 0.985, 0, -0.68 + k * 0.09, 0.05, 0.006, 0.03, "krem")


def lamba(p):  # 0.5 x 0.5
    cyl(p, 0, 0, 0, 0.16, 0.03, "koyu")
    cyl(p, 0, 0.03, 0, 0.018, 1.4, "bakir", seg=8)
    cyl(p, 0, 1.36, 0, 0.2, 0.28, "isik", r2=0.12, seg=16)


def bitki(p):  # 0.5 x 0.5
    cyl(p, 0, 0, 0, 0.13, 0.28, "bakir", r2=0.19, cap="toprak")
    cyl(p, 0, 0.28, 0, 0.02, 0.4, "ahsap_koyu", seg=6)
    for k in range(9):
        a = k * 2.4
        r = 0.1 + 0.02 * k
        y = 0.95 - k * 0.05
        x, z = math.cos(a) * r, math.sin(a) * r
        p.beam((x * 0.2, 0.5 + k * 0.02, z * 0.2), (x, y, z), 0.1, 0.02, "yesil" if k % 2 else "yesil_acik")
        p.beam((x, y, z), (x * 1.7, y - 0.12, z * 1.7), 0.07, 0.015, "yesil" if k % 2 else "yesil_acik")


def tablo(p):  # 1 x 0.5: duvara yaslanan resim (arka kenarda asılı)
    box(p, 0, 1.15, -0.22, 0.86, 0.62, 0.04, "ahsap_koyu")
    box(p, 0, 1.2, -0.195, 0.76, 0.52, 0.01, "su")
    box(p, 0, 1.2, -0.188, 0.76, 0.16, 0.01, "lacivert")
    box(p, 0.2, 1.52, -0.188, 0.12, 0.12, 0.01, "sari")
    for x, h in ((-0.28, 0.2), (-0.18, 0.3), (-0.08, 0.16)):
        box(p, x, 1.34, -0.184, 0.08, h, 0.01, "krem")
    box(p, 0.12, 1.31, -0.18, 0.2, 0.04, 0.01, "kirmizi")


def akvaryum(p):  # 1 x 0.5
    box(p, 0, 0, 0, 0.9, 0.6, 0.42, "ahsap_koyu")
    box(p, 0, 0.6, 0, 0.94, 0.04, 0.46, "koyu")
    box(p, 0, 0.64, 0, 0.88, 0.42, 0.4, "su")
    box(p, 0, 1.06, 0, 0.92, 0.05, 0.44, "koyu")
    box(p, 0, 0.64, 0, 0.89, 0.05, 0.41, "sari")
    for x, y, c in ((-0.22, 0.84, "turuncu"), (0.14, 0.92, "kirmizi"), (0.28, 0.78, "sari")):
        box(p, x, y, 0.2, 0.12, 0.06, 0.02, c)
        box(p, x - 0.08, y + 0.005, 0.2, 0.04, 0.05, 0.02, c)
    for x in (-0.36, 0.02, 0.38):
        box(p, x, 0.68, 0.2, 0.03, 0.2, 0.015, "yesil")


def dolap(p):  # 1 x 1 (0.6 derin)
    box(p, 0, 0.05, -0.18, 0.94, 1.95, 0.56, "ahsap")
    box(p, 0, 0.0, -0.2, 0.9, 0.05, 0.5, "koyu")
    for s in (1, -1):
        box(p, s * 0.235, 0.12, 0.11, 0.45, 1.82, 0.02, "ahsap_acik")
        box(p, s * 0.04, 0.95, 0.13, 0.025, 0.2, 0.03, "metal")


ITEMS = [yatak_eski, yatak_cift, dus, klozet, lavabo, buzdolabi, ocak, tezgah, masa, sandalye, koltuk, kanepe_luks, tv,
         kitaplik, bilgisayar, baglama, kosu_bandi, telefon, pikap, hali, lamba, bitki, tablo, akvaryum, dolap]


def main():
    os.makedirs(OUT, exist_ok=True)
    for fn in ITEMS:
        name = fn.__name__
        if A.ONLY and name not in A.ONLY:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        mat = A.make_palette()
        p = A.Part({})
        fn(p)
        ob = p.to_object("esya", mat)
        A.export(os.path.join(OUT, name + ".glb"))
        d = ob.dimensions
        print("ESYA_OK %-12s %4d yuz  %.2f x %.2f x %.2f" % (name, len(ob.data.polygons), d.x, d.z, d.y))
        if A.PREVIEW:
            os.makedirs(A.PREVIEW, exist_ok=True)
            A.preview(os.path.join(A.PREVIEW, name))


main()
