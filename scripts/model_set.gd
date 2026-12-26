class_name ModelSet
extends RefCounted
## Hazır model paketleri (Kenney "Car Kit" ve "Mini Characters", CC0, assets/kenney altında).
## kenney true ise araçlar ve insanlar bu modellerle, false ise kodla (CarModel, HumanModel) çizilir.
## Seçim oyun açılırken ayarlardan okunur; oyun sırasında değiştirmek yeniden başlatınca geçerli olur.
##
## Araç gövdesi fizik kutusuna oturacak biçimde ölçeklenir: genişlik ve boy türün ölçüsüne,
## yükseklik tekerlek yarıçapına göre. Model +Z'ye bakar; oyunda araç önü -Z olduğu için 180° döndürülür.
## Gövde rengi, paletteki boya tonunun yerine araca özel renk konarak verilir (shaders/kenney_car.gdshader).

const CAR_DIR := "res://assets/kenney/cars/"
## Blender'da yapılan araç modelleri (tools/blender/araclar.py). Aynı dosya adlarını ve düğüm yapısını
## kullanır; varsa hazır paketin araçları yerine bunlar yüklenir.
const BLENDER_CAR_DIR := "res://assets/models/araclar/"
const CHAR_DIR := "res://assets/kenney/characters/"
## Blender'da yapılan insan modelleri (tools/blender/insanlar.py), hazır karakterlerle aynı adlarda. Varsa hazır
## paketin yerine bunlar yüklenir; oranları doğaldır ve hareketlerini HumanModel hesaplar.
const BLENDER_CHAR_DIR := "res://assets/models/insanlar/"
const CAR_FILES := {
	"sedan": "sedan", "hatch": "hatchback-sports", "sport": "sedan-sports", "taxi": "taxi",
	"pickup": "truck", "van": "van", "truck": "delivery", "itfaiye": "itfaiye", "tir": "tir",
}
const POLICE_CAR := "police"
## Kaldırım yayaları (polis ve oyuncunun modeli bu listede yok).
const PEDS := [
	"character-male-a", "character-male-b", "character-male-e", "character-male-f", "character-male-g",
	"character-female-b", "character-female-c", "character-female-d", "character-female-e", "character-female-f",
	"character-worker",
]
## Yalnızca kendi modellerimizde bulunan yayalar.
const EXTRA_PEDS := ["character-male-h", "character-female-g", "kadin-ceket", "kadin-tisort", "kadin-isci", "kadin-kapuson", "kadin-kazak",
	"erkek-esofman", "erkek-palto", "erkek-tulum"]
const PLAYER := "character-male-d"
const OFFICER := "character-male-c"
const HUMAN_HEIGHT := 1.72   # modelin metre cinsinden boyu (kafa dahil)
const REST_SINK := 9.8 * 1200.0 / (4.0 * Vehicle.SPRING_K)  # dururken yayın çökme miktarı

static var kenney := true
static var _scenes := {}
static var _own := -1         # kendi insan modellerimiz var mı (ilk soruşta bakılır)
static var _car_info := {}   # dosya -> ShaderMaterial
static var _lamp_info := {}  # dosya -> {head: [AABB], tail: [AABB], bar: AABB} (model uzayında)
static var _shader: Shader


static func scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]


## Oyunda sonradan ortaya çıkan araç ve insan modellerini açılışta okur: ilk göründükleri karede oyun takılmasın.
static func preload_all() -> void:
	BoatRig.prepare()
	HeliRig.prepare()
	PlaneRig.prepare()
	if not kenney:
		return
	for f: String in CAR_FILES.values() + [POLICE_CAR]:
		scene(car_path(f))
	for c: String in peds() + [PLAYER, OFFICER]:
		scene(char_path(c))


## İnsanlar kendi modellerimizle mi çizilir (hazır modeller açık ve dosyalar yerinde)?
static func own_people() -> bool:
	if _own < 0:
		_own = int(ResourceLoader.exists(BLENDER_CHAR_DIR + PLAYER + ".glb"))
	return kenney and _own == 1


## Hazır paketin kısa bacaklı karakterleri mi çiziliyor (koltuk ve bank hizaları onlara göre değişir)?
static func small_people() -> bool:
	return kenney and not own_people()


static func peds() -> Array:
	return PEDS + EXTRA_PEDS if own_people() else PEDS


static func is_female(id: String) -> bool:
	return id.contains("female") or id.begins_with("kadin")


static func part_path(name: String) -> String:
	return BLENDER_CHAR_DIR + "parca/" + name + ".glb"


static func char_path(id: String) -> String:
	if not own_people():
		return CHAR_DIR + (id if not EXTRA_PEDS.has(id) else "character-female-d" if is_female(id) else PLAYER) + ".glb"
	var p := BLENDER_CHAR_DIR + id + ".glb"
	return p if ResourceLoader.exists(p) else BLENDER_CHAR_DIR + PLAYER + ".glb"


static func car_file(v: Vehicle) -> String:
	return POLICE_CAR if v.is_police else String(CAR_FILES.get(v.type, "sedan"))


## Aracın model dosyası: Blender modeli varsa o, yoksa hazır paketteki.
static func car_path(file: String) -> String:
	var p := BLENDER_CAR_DIR + file + ".glb"
	return p if ResourceLoader.exists(p) else CAR_DIR + file + ".glb"


# ---------------------------------------------------------------- araç

## Aracın gövdesini kurar. CarModel.build ile aynı anahtarları döndürür; ayrıca:
##  wheels: her fizik tekerleği için {mesh, x, z, xf}  (tekerlek görüntüsü)
##  paint: boyanan MeshInstance3D listesi,  bar: polis tepe lambasının yeri
static func build_car(v: Vehicle) -> Dictionary:
	var file := car_file(v)
	var src: Node3D = scene(car_path(file)).instantiate()
	var body: MeshInstance3D = src.get_node("body")
	var parts: Array[Node3D] = []
	var kw: Array[MeshInstance3D] = []
	for c in src.get_children():
		var n := String(c.name)
		if n.begins_with("wheel"):
			if n.contains("left") or n.contains("right"):
				kw.append(c)
		elif c is Node3D:
			parts.append(c)
	var ab: AABB = body.transform * body.get_aabb()
	var kr := 0.3
	if not kw.is_empty():
		kr = kw[0].get_aabb().size.y * 0.5
	var sx := float(v.spec.wid) / ab.size.x
	var sz := float(v.spec.len) / ab.size.z
	var sy := v.wheel_r / kr
	var ground := -0.2 - (Vehicle.REST - REST_SINK) - v.wheel_r
	var cz := ab.get_center().z

	var root := Node3D.new()
	root.name = "Govde"
	root.rotation.y = PI
	root.scale = Vector3(sx, sy, sz)
	root.position = Vector3(0.0, ground, cz * sz)
	v.add_child(root)
	for p in parts:
		for n in p.find_children("*", "", true, false):
			n.owner = null
		p.owner = null
		src.remove_child(p)
		root.add_child(p)

	var mat := _material(file, body)
	# Her aracın kendi materyali var: tarayıcıda örnek başına (instance) değerler, silinen bir aracın yerine
	# gelen araçta yanlış okunuyor ve boya rengi bozuluyordu.
	var own := mat.duplicate() as ShaderMaterial
	own.set_shader_parameter("paint_to", Vector3(v.body_color.r, v.body_color.g, v.body_color.b))
	own.set_shader_parameter("recolor", 0.0 if (v.is_police or v.type == "taxi" or v.type == "itfaiye") else 1.0)
	var paint: Array[MeshInstance3D] = []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = own
		paint.append(mi)

	# Tekerlek görüntüleri: modelin kendi tekerlekleri, kendi çamurluk boşluklarının altında.
	var sw := v.wheel_r / kr
	var vis := {}  # "sol_on" gibi anahtar -> {mesh, x, z, center}
	for w in kw:
		var wc: Vector3 = w.transform * w.get_aabb().get_center()
		var key := ("L" if wc.x > 0.0 else "R") + ("F" if wc.z > 0.0 else "B")  # model +Z'ye bakar, +X solu
		vis[key] = {"mesh": w.mesh, "x": -wc.x * sx, "z": -wc.z * sz + root.position.z, "center": w.get_aabb().get_center()}
	var wheels: Array = []
	var first_back := INF
	for m: Vector3 in v.wheel_pos:
		if m.z > 0.0:
			first_back = minf(first_back, m.z)
	for m: Vector3 in v.wheel_pos:
		var key := ("L" if m.x < 0.0 else "R") + ("F" if m.z < 0.0 else "B")
		if not vis.has(key):
			wheels.append({})
			continue
		var info: Dictionary = vis[key]
		var rot := Basis(Vector3.UP, PI)
		var c: Vector3 = info.center
		var xf := Transform3D(rot.scaled(Vector3(sw, sw, sw)), -(rot * (c * sw)))
		var z: float = info.z
		if m.z > 0.0:
			z += m.z - first_back  # kamyonun arka çift tekerleği
		wheels.append({"mesh": info.mesh, "x": info.x, "z": z, "xf": xf, "mat": mat})
	src.free()

	var top := ground + ab.end.y * sy
	var half := float(v.spec.len) * 0.5
	var light_y := ground + (ab.position.y + ab.size.y * 0.36) * sy
	var seat_y := ground + 0.92 - 0.3  # karakter gövdenin içinde kalsın
	# Far, stop ve tepe lambaları: modelin kendi lambalarının yeri dokudaki renklerinden bulunur.
	var li: Dictionary = _lamps(file, body)
	var lamps := {"head": [], "tail": []}
	for k in ["head", "tail"]:
		for b: AABB in li[k]:
			lamps[k].append(root.transform * b)
	var lights := {"hx": float(v.spec.wid) * 0.3, "hy": light_y, "hz": -half - 0.01, "by": light_y, "bz": half + 0.01}
	if not lamps.head.is_empty():
		var hb: AABB = lamps.head[0]
		lights.hx = absf(hb.get_center().x)
		lights.hy = hb.get_center().y
		lights.hz = hb.position.z
	var bar := Vector3(0.0, top, -0.05 * half)
	var bar_size := Vector3(0.84, 0.12, 0.3)
	if li.has("bar"):
		var bb: AABB = root.transform * (li["bar"] as AABB)
		bar = Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
		bar_size = bb.size
	return {
		"lights": lights,
		"lamps": lamps,
		"bar_size": bar_size,
		"door": null,
		"seat": Vector3(-float(v.spec.wid) * 0.2, seat_y, -0.15),
		"seat2": Vector3(float(v.spec.wid) * 0.2, seat_y, -0.15),
		"wheel": null,
		"see_through": false,
		"roof": top - 0.1,
		"wheels": wheels,
		"paint": paint,
		"bar": bar,
	}


## Modelin lambaları: öne bakan sarı yüzler (far), arkaya bakan kırmızı yüzler (stop), tepede
## kırmızı-mavi yüzler (polis lambası). Sol ve sağ ayrı kutular; bulunamazsa liste boş kalır.
static func _lamps(file: String, body: MeshInstance3D) -> Dictionary:
	if _lamp_info.has(file):
		return _lamp_info[file]
	var res := {"head": [], "tail": []}
	var src_mat := body.mesh.surface_get_material(0) as StandardMaterial3D
	var tex: Texture2D = src_mat.albedo_texture if src_mat else null
	if tex == null:
		_lamp_info[file] = res
		return res
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	var arr := body.mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var ab := body.get_aabb()
	var h_top := ab.end.y
	var w := img.get_width()
	var h := img.get_height()
	var boxes := {}  # "head0"/"head1"/"tail0"/"tail1"/"bar" -> AABB
	for t in range(0, idx.size(), 3):
		var a := pos[idx[t]]
		var b := pos[idx[t + 1]]
		var c := pos[idx[t + 2]]
		var n := (b - a).cross(c - a)
		if n.length() < 1e-6:
			continue
		n = -n.normalized()  # Godot'da ön yüzler saat yönünde: dış normal ters çarpımdır
		var u := (uv[idx[t]] + uv[idx[t + 1]] + uv[idx[t + 2]]) / 3.0
		var col := img.get_pixel(clampi(int(u.x * w), 0, w - 1), clampi(int(u.y * h), 0, h - 1))
		var cy := (a.y + b.y + c.y) / 3.0
		var key := ""
		if file == POLICE_CAR and col.s > 0.5 and cy > h_top * 0.82 and ((col.h > 0.55 and col.h < 0.7) or col.h < 0.05 or col.h > 0.97):
			key = "bar"
		elif file == "itfaiye" and col.s > 0.85 and col.v > 0.9 and cy > h_top * 0.82 and (col.h < 0.02 or col.h > 0.97):
			key = "bar"
		elif cy > h_top * 0.75:
			continue
		elif n.z > 0.35 and col.s > 0.6 and col.v > 0.9 and col.h > 0.115 and col.h < 0.16:
			key = "head"
		elif n.z < -0.35 and col.s > 0.6 and col.v > 0.6 and (col.h < 0.015 or col.h > 0.97):
			key = "tail"
		if key == "":
			continue
		if key != "bar":
			key += "0" if (a.x + b.x + c.x) > 0.0 else "1"
		var tri := AABB(a, Vector3.ZERO).expand(b).expand(c)
		boxes[key] = (boxes[key] as AABB).merge(tri) if boxes.has(key) else tri
	for k in ["head", "tail"]:
		for side in ["0", "1"]:
			if boxes.has(k + side):
				res[k].append(body.transform * (boxes[k + side] as AABB))
	if boxes.has("bar"):
		res["bar"] = body.transform * (boxes["bar"] as AABB)
	_lamp_info[file] = res
	return res


## Aynı model dosyasını kullanan bütün araçlar çıkış malzemesi; build_car her araca boyası için kopyasını verir.
static func _material(file: String, body: MeshInstance3D) -> ShaderMaterial:
	if _car_info.has(file):
		return _car_info[file]
	if _shader == null:
		_shader = load("res://shaders/kenney_car.gdshader")
	var src_mat := body.mesh.surface_get_material(0) as StandardMaterial3D
	var tex: Texture2D = src_mat.albedo_texture if src_mat else null
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("tex", tex)
	var ref := _paint_ref(body.mesh, tex)
	m.set_shader_parameter("paint_hue", ref.x)
	m.set_shader_parameter("paint_val", ref.y)
	_car_info[file] = m
	return m


## Gövdenin en geniş alanı kaplayan doygun renk tonu (boya) ve o tonun ortalama parlaklığı.
static func _paint_ref(mesh: Mesh, tex: Texture2D) -> Vector2:
	if tex == null:
		return Vector2(0.0, 1.0)
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	var arr := mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var bins := PackedFloat32Array()
	bins.resize(36)
	var hue_sum := PackedFloat32Array()
	hue_sum.resize(36)
	var val_sum := PackedFloat32Array()
	val_sum.resize(36)
	var w := img.get_width()
	var h := img.get_height()
	for t in range(0, idx.size(), 3):
		var a := pos[idx[t]]
		var area := (pos[idx[t + 1]] - a).cross(pos[idx[t + 2]] - a).length() * 0.5
		var u := (uv[idx[t]] + uv[idx[t + 1]] + uv[idx[t + 2]]) / 3.0
		var c := img.get_pixel(clampi(int(u.x * w), 0, w - 1), clampi(int(u.y * h), 0, h - 1))
		if c.s < 0.3 or c.v < 0.25:
			continue
		var b := int(c.h * 36.0) % 36
		bins[b] += area
		hue_sum[b] += c.h * area
		val_sum[b] += c.v * area
	var best := 0
	for b in 36:
		if bins[b] > bins[best]:
			best = b
	if bins[best] <= 0.0:
		return Vector2(0.0, 1.0)
	return Vector2(hue_sum[best] / bins[best], val_sum[best] / bins[best])


static func set_paint(meshes: Array, c: Color) -> void:
	for mi: MeshInstance3D in meshes:
		if is_instance_valid(mi):
			(mi.material_override as ShaderMaterial).set_shader_parameter("paint_to", Vector3(c.r, c.g, c.b))


static func set_burnt(meshes: Array) -> void:
	for mi: MeshInstance3D in meshes:
		if is_instance_valid(mi):
			(mi.material_override as ShaderMaterial).set_shader_parameter("burnt", 0.85)
