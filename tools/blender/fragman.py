"""Fragman kurgusu: scripts/trailer.gd ile çekilen sahneleri müziğin ölçülerine dizer, tek MP4 yazar.

blender -b --factory-startup -P tools/blender/fragman.py -- <sahne klasörü> <müzik klasörü> <çıktı.mp4>

Sahne klasöründe ORDER'daki her sahne için sN.avi ve sN.log bulunur; log'daki "[fragman] basla K" satırı
sahnenin videonun kaçıncı karesinde başladığını söyler.
"""
import os
import re
import struct
import sys

import bpy

FPS = 60
PAD = 10
BAR = 4 * 60 / 102
CBAR = 4 * 60 / 140
TAIL = 2.0
# [sahne, süre, sahne sesinin düzeyi] (müziğin altında kalır; kovalamaca ve rampa öne çıkar)
ORDER = [(1, BAR * 2, 0.25), (32, BAR * 2, 0.5), (2, BAR * 2, 0.7), (21, BAR * 2, 0.6), (5, BAR * 2, 0.7),
         (6, CBAR * 2, 0.75), (7, CBAR * 2, 0.75), (14, CBAR * 2, 0.8), (18, CBAR * 2, 0.7),
         (53, CBAR * 2, 1.0), (54, CBAR * 2, 1.0), (55, CBAR * 2, 0.9), (56, CBAR * 2, 1.0), (49, CBAR * 2, 0.4), (50, CBAR * 2, 0.9), (8, CBAR * 2, 0.9), (33, CBAR * 2, 1.0),
         (51, CBAR * 2, 1.0), (52, CBAR * 2, 0.9), (37, CBAR * 2, 1.0), (38, CBAR * 2, 1.0),
         (10, BAR * 2, 0.9), (11, BAR, 0.8), (25, BAR * 2, 0.8), (26, BAR * 2, 0.4), (15, BAR, 0.6), (17, BAR, 0.6), (35, BAR, 0.8), (36, BAR * 2, 0.7), (41, BAR * 2, 0.8),
         (34, CBAR * 2, 0.7), (47, CBAR * 2, 0.9), (48, CBAR * 2, 1.0), (9, CBAR * 2, 1.0), (43, BAR * 2, 0.8), (39, BAR * 2, 0.8),
         (40, CBAR * 2, 1.0), (45, CBAR * 2, 0.9), (46, CBAR * 2, 1.0), (42, CBAR * 2, 0.9), (44, CBAR * 2, 0.9), (22, CBAR * 3, 0.9), (24, CBAR * 2, 0.8), (23, CBAR * 3, 1.0), (29, CBAR * 2, 0.8), (30, CBAR * 2, 0.8), (31, CBAR * 2, 0.9),
         (27, BAR * 2, 0.6), (13, BAR * 2 + TAIL, 0.15)]

# göreli yolla Blender ses dosyasını hata vermeden boş (1 karelik) şerit yapıyor: hepsi mutlak
src, music, out = (os.path.abspath(p) for p in sys.argv[sys.argv.index("--") + 1:])
sc = bpy.context.scene
sc.render.fps = FPS
sc.render.resolution_x, sc.render.resolution_y = 1920, 1080
sc.render.resolution_percentage = 100
sc.view_settings.view_transform = "Standard"
ed = sc.sequence_editor_create()
strips = ed.strips


def frame(t):
    return 1 + round(t * FPS)


def avi_size(path):
    with open(path, "rb") as f:
        head = f.read(256)
    return struct.unpack_from("<II", head, head.index(b"avih") + 40)


def trim(s, start, offset, length):
    """Şeridin `offset`. karesinden `length` kareyi `start` karesine koyar."""
    s.frame_start = start - offset
    s.frame_offset_start = offset
    s.frame_offset_end = s.frame_duration - offset - length


def fade(s, prop, keys):
    for f, v in keys:
        setattr(s, prop, v)
        s.keyframe_insert(prop, frame=f)


t = 0.0
for i, (n, dur, vol) in enumerate(ORDER):
    log = open(f"{src}/s{n}.log", encoding="utf-8", errors="replace").read()
    assert "[fragman] bitti" in log, f"s{n}: çekim yarıda kalmış"
    first = int(re.search(r"\[fragman\] basla (\d+)", log).group(1)) + PAD
    a, b = frame(t), frame(t + dur)
    v = strips.new_movie(f"v{n}", f"{src}/s{n}.avi", channel=2, frame_start=1)
    trim(v, a, first, b - a)
    size = avi_size(f"{src}/s{n}.avi")
    assert size == (1920, 1080), f"s{n}.avi {size}: sahneler 1920x1080 çekilmeli"
    snd = strips.new_sound(f"a{n}", f"{src}/s{n}.avi", channel=3 + i % 2, frame_start=1)
    trim(snd, a, first, b - a)
    fade(snd, "volume", [(a, 0.0), (a + 3, vol), (b - 4, vol), (b - 1, 0.0)])
    print(f"[kurgu] s{n}: {a}-{b} (kaynak {first})")
    t += dur
end = frame(t)

# müzik: [parça, ölçü, kaçıncı ölçüden, kaç ölçü]; lunapark, cezaevi, halı saha, tır, köpekbalığı, hortum, çığ, yarasalar, canavarlar ve soygun bölümlerinde kovalamaca müziği geri gelir
M = [("synthwave", BAR, 0, 10, 0.85), ("chase", CBAR, 0, 8, 0.95), ("chase", CBAR, 0, 8, 0.95), ("chase", CBAR, 0, 8, 0.95), ("chase", CBAR, 0, 8, 0.95), ("synthwave", BAR, 2, 14, 0.9),
     ("chase", CBAR, 0, 8, 0.95), ("synthwave", BAR, 0, 4, 0.9), ("chase", CBAR, 0, 8, 0.95), ("chase", CBAR, 0, 8, 0.95), ("chase", CBAR, 0, 8, 0.95), ("synthwave", BAR, 12, 4, 0.9)]
parts, t3 = [], 0.0
for name, bar, skip, n, vol in M:
    parts.append((name, t3, skip * bar, n * bar, vol))
    t3 += n * bar
assert abs(t3 + TAIL - t) < 0.01, f"müzik {t3 + TAIL:.2f}, görüntü {t:.2f} sn"
for k, (name, at, skip, length, vol) in enumerate(parts):
    s = strips.new_sound(f"m{k}", f"{music}/{name}.wav", channel=5 + k % 2, frame_start=1)
    a, n = frame(at), frame(at + length) - frame(at)
    assert s.frame_duration >= round(skip * FPS) + n - 2, f"{name}.wav okunamadı ya da kısa ({s.frame_duration} kare)"
    trim(s, a, round(skip * FPS), n)
    fade(s, "volume", [(a, vol), (a + n - 3, vol), (a + n, 0.0)] if k < len(parts) - 1 else [(a, vol), (a + n - 1, vol)])
# son akor: döngünün başındaki La minör vuruş, kapanışta söner
s = strips.new_sound("son", f"{music}/synthwave.wav", channel=7, frame_start=1)
a = frame(t3)
trim(s, a, 0, end - a)
fade(s, "volume", [(a, 0.9), (a + 12, 0.75), (end - 1, 0.0)])

# açılışta ve kapanışta kararma
black = strips.new_effect("kara", "COLOR", channel=8, frame_start=1, length=end - 1)
black.color = (0, 0, 0)
black.blend_type = "ALPHA_OVER"
fade(black, "blend_alpha", [(1, 1.0), (36, 0.0), (end - 60, 0.0), (end - 6, 1.0)])

sc.frame_start, sc.frame_end = 1, end - 1
r = sc.render
r.image_settings.media_type = "VIDEO"
r.image_settings.file_format = "FFMPEG"
r.ffmpeg.format = "MPEG4"
r.ffmpeg.codec = "H264"
r.ffmpeg.constant_rate_factor = "HIGH"
r.ffmpeg.ffmpeg_preset = "GOOD"
r.ffmpeg.gopsize = 60
r.ffmpeg.audio_codec = "AAC"
r.ffmpeg.audio_bitrate = 256
r.ffmpeg.audio_mixrate = 48000
r.ffmpeg.audio_channels = "STEREO"
r.use_file_extension = False
r.filepath = os.path.abspath(out)
bpy.ops.render.render(animation=True)
print(f"[kurgu] bitti: {out} {t:.2f} sn")
