"""Kapak görselleri: oyundan alınan kareye (--fragman=28 --kare) ad ve ONLINE etiketi ekler, her sitenin boyunda yazar.

python tools/kapak.py fragman_shot_28_3.png çıktı_klasörü
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

src, out = sys.argv[1:]
os.makedirs(out, exist_ok=True)
base = Image.open(src).convert("RGB")
F = "C:/Windows/Fonts/arialbd.ttf"
# ad: (en, boy, karenin alınacak bölümü: sol, sağ, üst (genişliğe göre oranlar), yazı boyu, sahnedeki alt yazı)
SIZES = {"itch": (630, 500, 0.17, 0.10, 78, False), "fiuby": (1380, 645, 0.0, 0.08, 128, False), "youtube": (1280, 720, 0.0, 0.0, 128, True),
         "site": (630, 500, 0.17, 0.10, 78, False)}

for name, (w, h, left, top, fs, sub) in SIZES.items():
    H = base.height * (1 - top)
    W = H * w / h
    if W > base.width:
        W, H = base.width, base.width * h / w
    x0 = min(base.width * left, base.width - W)
    y0 = min(base.height * top, base.height - H)
    im = base.crop((round(x0), round(y0), round(x0 + W), round(y0 + H))).resize((w, h), Image.LANCZOS).convert("RGBA")
    ov = Image.new("RGBA", im.size)
    d = ImageDraw.Draw(ov)
    for y in range(h // 2):  # üstte hafif karartma: ad her boyda okunsun
        d.line([(0, y), (w, y)], fill=(16, 10, 34, int(150 * (1 - y / (h / 2)))))
    im = Image.alpha_composite(im, ov)
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(F, fs)
    m = round(fs * 0.36)
    y = round(fs * 0.2)
    for t in ("ASFALT", "KAÇAĞI"):
        d.text((m, y), t, font=f, fill=(255, 200, 40), stroke_width=max(fs // 18, 3), stroke_fill=(24, 14, 34))
        y += round(fs * 0.98)
    if sub:
        d.text((m + 3, y + fs * 0.12), "Online açık dünya oyunu", font=ImageFont.truetype(F, round(fs * 0.3)), fill="white", stroke_width=3, stroke_fill=(24, 14, 34))
    bs = fs * (0.72 if name == "fiuby" else 1.0)  # alçak kapakta etiket arabaya değmesin
    g = ImageFont.truetype(F, round(bs * 0.42))
    tw = d.textlength("ONLINE", font=g)
    p = bs * 0.2
    bh = bs * 0.62
    bx, by = m, h - bh - m * 0.8
    d.rounded_rectangle((bx, by, bx + tw + bh * 0.55 + p * 2.4, by + bh), bh / 2, fill=(28, 160, 80), outline="white", width=3)
    r = bh * 0.14
    cx, cy = bx + p + r, by + bh / 2
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill="white")
    d.text((cx + r + p * 0.6, cy), "ONLINE", font=g, fill="white", anchor="lm")
    im.convert("RGB").save(f"{out}/{name}.png")
    print(name, im.size)
