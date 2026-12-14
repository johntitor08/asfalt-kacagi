# Asfalt Kaçağı: hazır low-poly ağaç paketini (LowPolyTrees, Tree1..5.fbx ve dokuları) oyuna uygun
# glb dosyalarına çevirir.
# Çalıştırma (proje klasöründen; KAYNAK paketin açıldığı klasör):
#   blender -b --factory-startup --python tools/blender/agaclar.py -- --kaynak KAYNAK [--onizleme KLASOR]
# Çıktı: assets/models/agaclar/agac_1.glb ... agac_5.glb
#
# Her ağaç: gövdenin dibi (0,0,0)'da, boyu HEIGHT metre, tek düğüm "agac". Paketteki .blend dosyası
# açılmaz; yalnız FBX ağları ve PNG dokuları okunur.

import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "agaclar")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC = ARGS[ARGS.index("--kaynak") + 1]
PREVIEW = ARGS[ARGS.index("--onizleme") + 1] if "--onizleme" in ARGS else ""
HEIGHT = 8.0


def convert(src, dst):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=src)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for o in list(bpy.context.scene.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    pts = [v.co.copy() for v in ob.data.vertices]
    zmin = min(p.z for p in pts)
    zmax = max(p.z for p in pts)
    base = [p for p in pts if p.z < zmin + 0.4]  # gövdenin dibi
    cx = sum(p.x for p in base) / len(base)
    cy = sum(p.y for p in base) / len(base)
    k = HEIGHT / (zmax - zmin)
    for v in ob.data.vertices:
        v.co = Vector(((v.co.x - cx) * k, (v.co.y - cy) * k, (v.co.z - zmin) * k))
    ob.location = (0, 0, 0)
    ob.name = "agac"
    for m in ob.data.materials:
        if m and m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image:
                    n.image.alpha_mode = "NONE"
                if n.type == "BSDF_PRINCIPLED":
                    n.inputs["Roughness"].default_value = 0.85
                    if "Alpha" in n.inputs:
                        for lk in list(n.inputs["Alpha"].links):
                            m.node_tree.links.remove(lk)
                        n.inputs["Alpha"].default_value = 1.0
            if hasattr(m, "blend_method"):
                m.blend_method = "OPAQUE"
    for p in ob.data.polygons:
        p.use_smooth = False
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", use_selection=False, export_yup=True,
                              export_cameras=False, export_lights=False, export_image_format="AUTO")
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    rad = max((Vector((v.co.x, v.co.y)).length for v in ob.data.vertices), default=0.0)
    print("AGAC_OK", os.path.basename(dst), tris, "ucgen, tac yaricapi %.2f m" % rad)


def preview(path):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.render.resolution_x = 360
    scene.render.resolution_y = 420
    w = bpy.data.worlds.new("w")
    scene.world = w
    w.color = (0.55, 0.58, 0.62)
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    cam.ortho_scale = HEIGHT * 1.25
    co = bpy.data.objects.new("c", cam)
    scene.collection.objects.link(co)
    scene.camera = co
    co.location = (14.0, -14.0, HEIGHT * 0.5 + 6.0)
    co.rotation_euler = (Vector((0, 0, HEIGHT * 0.5)) - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    for i in range(1, 6):
        src = os.path.join(SRC, "Tree%d.fbx" % i)
        dst = os.path.join(OUT, "agac_%d.glb" % i)
        convert(src, dst)
        if PREVIEW:
            os.makedirs(PREVIEW, exist_ok=True)
            preview(os.path.join(PREVIEW, "agac_%d.png" % i))


main()
