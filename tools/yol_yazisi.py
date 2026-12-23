"""Ana menüde asfalta boyanmış oyun adı: assets/yazi/yol_yazisi.png (beyaz yol boyası, aşınmış; saydam).

    python tools/yol_yazisi.py          (Pillow, numpy, scipy ister)
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter

KOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "yazi")
W, H = 2048, 560
rng = np.random.default_rng(1130)


def gurultu(olcek, sx=1.0, sy=1.0):
    n = gaussian_filter(rng.standard_normal((H, W)), (olcek * sy, olcek * sx))
    return (n - n.min()) / (n.max() - n.min())


def main():
    f = ImageFont.truetype(os.path.join(KOK, "asfalt_dar.ttf"), 500)
    yazi = Image.new("L", (6000, 900), 0)
    ImageDraw.Draw(yazi).text((40, 60), "ASFALT KAÇAĞI", font=f, fill=255)
    yazi = yazi.crop(yazi.getbbox()).resize((W - 24, H - 24), Image.LANCZOS)
    tuval = Image.new("L", (W, H), 0)
    tuval.paste(yazi, (12, 12))
    a = np.asarray(tuval, dtype=np.float32) / 255.0
    # kenarlar pürüzlü: boya asfaltın tanelerine oturur
    a = np.clip((gaussian_filter(a, 1.6) + (gurultu(1.4) - 0.5) * 0.55 - 0.5) * 5.0 + 0.5, 0, 1)
    # tane tane dökülme, büyük aşınma bölgeleri ve iki teker izi (boyuna)
    asinma = gurultu(46) * 0.6 + gurultu(12) * 0.4
    tane = gurultu(1.1)
    x = np.linspace(0, 1, W)[None, :]
    iz = np.exp(-((x - 0.36) / 0.035) ** 2) + np.exp(-((x - 0.60) / 0.035) ** 2)
    esik = np.clip(0.30 + (asinma - 0.5) * 0.45 + iz * 0.10, 0.12, 0.62)
    a *= np.clip((tane - esik) * 9.0 + 0.5, 0.10, 1.0)
    ton = 236 - 26 * gurultu(20) - 14 * iz
    rgba = np.zeros((H, W, 4), np.uint8)
    rgba[..., 0] = np.clip(ton, 0, 255)
    rgba[..., 1] = np.clip(ton - 2, 0, 255)
    rgba[..., 2] = np.clip(ton - 12, 0, 255)
    rgba[..., 3] = (a * 255).astype(np.uint8)
    Image.fromarray(rgba).save(os.path.join(KOK, "yol_yazisi.png"), optimize=True)


if __name__ == "__main__":
    main()
