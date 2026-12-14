# Asfalt Kaçağı: eldeki silah modelleri (tabanca, hafif makineli, pompalı).
# Çalıştırma (proje klasöründen):
#   blender -b --factory-startup --python tools/blender/silahlar.py -- [--onizleme KLASOR]
# Çıktı: assets/models/silahlar/tabanca.glb, makineli.glb, pompali.glb
# --onizleme verilirse her silahın yandan / üstten / 3/4 açıdan Workbench görüntüsü o klasöre yazılır.
#
# Ölçüler Godot koordinatlarında (metre) yazılır: +Y yukarı, namlu -Z yönünde, kök (0,0,0) kabzadır
# (elin tuttuğu yer). glTF dışa aktarımı Blender'ın Z-yukarı eksenini Godot'nun Y-yukarı eksenine
# çevirir; g() Godot konumunu Blender konumuna dönüştürür: (x, y, z) -> (x, -z, y).
# Namlu ağzı "Muzzle" adlı boş nesnedir; oyun mermi izini oradan çıkarır.

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "silahlar")

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = ARGS[ARGS.index("--onizleme") + 1] if "--onizleme" in ARGS else ""

COLORS = {
    "Metal": ((0.035, 0.036, 0.04), 0.35, 0.55),    # renk (doğrusal), metalik, pürüzlülük
    "Celik": ((0.13, 0.135, 0.15), 0.5, 0.4),
    "Koyu": ((0.012, 0.012, 0.014), 0.2, 0.7),
    "Ahsap": ((0.2, 0.075, 0.022), 0.0, 0.65),
    "AcikAhsap": ((0.3, 0.13, 0.045), 0.0, 0.6),
    "Lastik": ((0.02, 0.016, 0.014), 0.0, 0.9),
    "Kabza": ((0.025, 0.022, 0.02), 0.0, 0.85),
}
_mats = {}


def mat(name):
    if name not in _mats:
        col, metal, rough = COLORS[name]
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes.get("Principled BSDF")
        b.inputs["Base Color"].default_value = (*col, 1.0)
        b.inputs["Metallic"].default_value = metal
        b.inputs["Roughness"].default_value = rough
        m.diffuse_color = (*col, 1.0)  # Workbench önizlemesi
        _mats[name] = m
    return _mats[name]


def g(x, y, z):
    return Vector((x, -z, y))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()


def _finish(obj, material, bevel, segments=2):
    obj.data.materials.append(mat(material))
    if bevel > 0.0:
        mod = obj.modifiers.new("Pah", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
        mod.harden_normals = False
    for p in obj.data.polygons:
        p.use_smooth = False
    return obj


def box(name, size, pos, material, rot_x=0.0, bevel=0.006, taper=None):
    """Godot ölçüsünde kutu. taper=(ön_ölçek_x, ön_ölçek_y): -Z ucunu daraltır (kabza, dipçik)."""
    sx, sy, sz = size
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        gx, gy, gz = v.co.x * sx, v.co.z * sy, -v.co.y * sz  # birim küp Blender'da; Godot eksenine çevir
        if taper and gz < 0.0:
            gx *= taper[0]
            gy *= taper[1]
        v.co = g(gx, gy, gz)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    obj.rotation_euler = (rot_x, 0.0, 0.0)
    obj.location = g(*pos)
    return _finish(obj, material, bevel)


def tube(name, radius, length, pos, material, verts=12, bevel=0.0):
    """Godot Z ekseni boyunca uzanan silindir (namlu, boru)."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=verts, radius1=radius, radius2=radius, depth=length)
    # create_cone Blender Z boyunca; Godot Z = Blender -Y: X ekseni etrafında 90 derece döndür
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "X"))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    obj.location = g(*pos)
    return _finish(obj, material, bevel)


def hull(name, sections, material, bevel=0.006):
    """Godot Z boyunca dizilmiş dikdörtgen kesitlerden kapalı gövde (dipçik).
    sections: [(z, merkez_y, genişlik, yükseklik), ...] önden arkaya."""
    bm = bmesh.new()
    rings = []
    for z, cy, w, h in sections:
        ring = [bm.verts.new(g(sx * w * 0.5, cy + sy * h * 0.5, z)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    return _finish(obj, material, bevel)


def muzzle(pos):
    e = bpy.data.objects.new("Muzzle", None)
    e.empty_display_size = 0.02
    e.location = g(*pos)
    bpy.context.collection.objects.link(e)


def trigger(z0):
    """Tetik korkuluğu ve tetik (kabzanın önünde)."""
    box("Korkuluk_alt", (0.016, 0.012, 0.075), (0, -0.04, z0 - 0.035), "Metal", bevel=0.004)
    box("Korkuluk_on", (0.016, 0.045, 0.012), (0, -0.02, z0 - 0.07), "Metal", bevel=0.004)
    box("Tetik", (0.008, 0.032, 0.01), (0, -0.015, z0 - 0.03), "Celik", rot_x=-0.35, bevel=0.002)


# ------------------------------------------------------------------ modeller

def pistol():
    box("Surgu", (0.06, 0.07, 0.31), (0, 0.045, -0.085), "Celik", bevel=0.008)
    for k in range(6):  # sürgü kanalları (arka)
        box("Kanal%d" % k, (0.064, 0.05, 0.005), (0, 0.048, 0.035 + k * 0.011), "Koyu", bevel=0.0)
    box("Atma_penceresi", (0.03, 0.022, 0.07), (0.018, 0.075, -0.06), "Koyu", bevel=0.002)
    box("Govde", (0.052, 0.028, 0.26), (0, 0.0, -0.07), "Metal", bevel=0.005)
    box("Kabza", (0.054, 0.17, 0.082), (0, -0.065, 0.025), "Metal", rot_x=0.28, bevel=0.012)
    box("Kabza_kaplama", (0.06, 0.11, 0.06), (0, -0.07, 0.03), "Kabza", rot_x=0.28, bevel=0.008)
    box("Sarjor_tabani", (0.06, 0.014, 0.09), (0, -0.152, 0.052), "Koyu", rot_x=0.28, bevel=0.004)
    trigger(-0.02)
    tube("Namlu", 0.013, 0.02, (0, 0.05, -0.243), "Koyu", verts=10)
    box("Arpacik", (0.009, 0.014, 0.012), (0, 0.086, -0.225), "Koyu", bevel=0.002)
    box("Gez", (0.04, 0.014, 0.012), (0, 0.086, 0.055), "Koyu", bevel=0.002)
    box("Horoz", (0.016, 0.03, 0.016), (0, 0.062, 0.075), "Metal", rot_x=-0.4, bevel=0.003)
    muzzle((0, 0.05, -0.26))


def smg():
    box("Govde", (0.07, 0.1, 0.38), (0, 0.055, -0.09), "Metal", bevel=0.01)
    box("Ray", (0.032, 0.014, 0.25), (0, 0.112, -0.08), "Koyu", bevel=0.002)
    for k in range(8):
        box("Ray_dis%d" % k, (0.042, 0.008, 0.012), (0, 0.118, -0.19 + k * 0.03), "Koyu", bevel=0.0)
    box("Atma_penceresi", (0.02, 0.03, 0.07), (0.03, 0.07, -0.05), "Koyu", bevel=0.002)
    box("Kurma_kolu", (0.03, 0.016, 0.025), (0.045, 0.085, -0.19), "Celik", bevel=0.003)
    tube("Namlu_kilifi", 0.027, 0.11, (0, 0.065, -0.32), "Metal", verts=12, bevel=0.003)
    for k in range(3):  # soğutma delikleri
        box("Delik%d" % k, (0.056, 0.012, 0.014), (0, 0.065, -0.29 - k * 0.03), "Koyu", bevel=0.0)
    tube("Namlu", 0.012, 0.07, (0, 0.065, -0.405), "Koyu", verts=10)
    box("Arpacik", (0.008, 0.03, 0.01), (0, 0.12, -0.255), "Koyu", bevel=0.002)
    box("Gez", (0.03, 0.022, 0.016), (0, 0.128, 0.07), "Koyu", bevel=0.002)
    box("Sarjor", (0.04, 0.13, 0.06), (0, -0.05, -0.13), "Koyu", rot_x=-0.08, bevel=0.005)
    box("Sarjor_alt", (0.04, 0.12, 0.058), (0, -0.155, -0.138), "Koyu", rot_x=-0.15, bevel=0.005)
    box("Kabza", (0.05, 0.135, 0.07), (0, -0.05, 0.06), "Kabza", rot_x=0.25, bevel=0.01)
    trigger(0.02)
    tube("Dipcik_ust", 0.009, 0.24, (0, 0.085, 0.2), "Celik", verts=8)
    tube("Dipcik_alt", 0.009, 0.22, (0, 0.005, 0.21), "Celik", verts=8)
    box("Dipcik_tabani", (0.05, 0.13, 0.03), (0, 0.04, 0.32), "Lastik", bevel=0.008)
    muzzle((0, 0.065, -0.44))


def shotgun():
    box("Govde", (0.072, 0.11, 0.26), (0, 0.05, -0.03), "Metal", bevel=0.01)
    box("Atma_penceresi", (0.02, 0.035, 0.08), (0.03, 0.065, -0.04), "Koyu", bevel=0.002)
    tube("Namlu", 0.022, 0.66, (0, 0.085, -0.48), "Celik", verts=14)
    tube("Namlu_agzi", 0.025, 0.02, (0, 0.085, -0.8), "Metal", verts=14)
    box("Arpacik", (0.01, 0.014, 0.01), (0, 0.112, -0.79), "AcikAhsap", bevel=0.003)
    tube("Sarjor_borusu", 0.018, 0.5, (0, 0.035, -0.42), "Metal", verts=12)
    tube("Boru_kapagi", 0.021, 0.02, (0, 0.035, -0.675), "Celik", verts=12)
    box("Pompa", (0.068, 0.068, 0.2), (0, 0.033, -0.38), "AcikAhsap", bevel=0.014)
    for k in range(5):  # pompa kavrama oluk
        box("Oluk%d" % k, (0.072, 0.06, 0.007), (0, 0.031, -0.45 + k * 0.035), "Ahsap", bevel=0.0)
    trigger(0.03)
    box("Kabza", (0.054, 0.12, 0.07), (0, -0.045, 0.075), "AcikAhsap", rot_x=0.3, bevel=0.012)
    hull("Dipcik", [(0.1, -0.005, 0.05, 0.075), (0.2, -0.02, 0.056, 0.1), (0.43, -0.045, 0.062, 0.16)], "AcikAhsap", bevel=0.01)
    box("Dipcik_lastigi", (0.066, 0.165, 0.03), (0, -0.046, 0.445), "Lastik", bevel=0.008)
    muzzle((0, 0.085, -0.81))


# ------------------------------------------------------------------ dışa aktarma ve önizleme

def export(path):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_cameras=False, export_lights=False)


def preview(path_base):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_cavity = True
    scene.render.resolution_x = 900
    scene.render.resolution_y = 500
    scene.render.film_transparent = False
    world = bpy.data.worlds.new("Dunya")
    scene.world = world
    world.color = (0.55, 0.58, 0.62)
    cam = bpy.data.cameras.new("Kamera")
    cam.type = "ORTHO"
    cam.ortho_scale = 1.0
    co = bpy.data.objects.new("Kamera", cam)
    scene.collection.objects.link(co)
    scene.camera = co
    meshes = [o for o in scene.objects if o.type == "MESH"]
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    mid = (lo + hi) * 0.5
    span = max(hi.y - lo.y, hi.z - lo.z) * 1.25
    cam.ortho_scale = span
    views = {"yan": Vector((1, 0, 0)), "ust": Vector((0.001, 0, 1)), "aci": Vector((0.8, -0.5, 0.45))}
    for nm, d in views.items():
        co.location = mid + d.normalized() * 3.0
        co.rotation_euler = (mid - co.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = "%s_%s.png" % (path_base, nm)
        bpy.ops.render.render(write_still=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    for fname, build in (("tabanca", pistol), ("makineli", smg), ("pompali", shotgun)):
        reset()
        build()
        export(os.path.join(OUT, fname + ".glb"))
        print("SILAH_OK", fname, len([o for o in bpy.context.scene.objects if o.type == "MESH"]), "parca")
        if PREVIEW:
            os.makedirs(PREVIEW, exist_ok=True)
            preview(os.path.join(PREVIEW, fname))


main()
