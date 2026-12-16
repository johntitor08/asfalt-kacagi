class_name BuildingKit
extends RefCounted
## Blender'da yapılan bina modelleri (tools/blender/binalar.py -> assets/models/binalar/*.glb).
## Her model "govde" ve çoğunlukla "cati" düğümünden oluşur. Yüzeylerin malzeme adları:
##   duvar / cati: beyaz; şehir binanın rastgele duvar ve çatı rengini MultiMesh örnek rengiyle verir,
##   cam: pencere camı (shaders/kit_glass.gdshader, gece bir kısmı içeriden yanar),
##   isik: lamba ışığı ve neon (light_material(); şehir gece parlatır),
##   palet: sabit renkler (çerçeve, kapı, panjur, tabela...).
## Anma ölçüleri (en, duvar yüksekliği, derinlik) binalar.json'dadır; model +Z'ye (sokağa) bakar,
## kökü taban izinin ortasında, zemindedir. Dosyalar yoksa şehir eski kutu binalarla kurulur.
## Ağaçlar da buradan yüklenir (assets/models/agaclar, tools/blender/agaclar.py): dibi zeminde, 8 m boyunda.

const DIR := "res://assets/models/binalar/"
const HOUSES := ["ev_1", "ev_2", "ev_3", "ev_4", "ev_5", "ev_6", "ev_7", "ev_8"]
const FENCES := ["cit_cali", "cit_ahsap", "cit_tas"]  # 4 m'lik parçalar, x boyunca
const ROWS := ["cs_1", "cs_2", "cs_3", "cs_4", "cs_5", "cs_6", "cs_7", "cs_8"]
const ROOF_PROPS := ["cati_klima", "cati_depo", "cati_kulube", "cati_anten"]
const FACTORIES := ["fab_1", "fab_2"]  # 30 x 23 m, 10 m duvar; ön yüz (+Z) yükleme avlusuna bakar
const YARD_PROPS := ["fab_palet", "fab_varil"]
const OFFICE_STYLES := ["A", "B", "C"]  # cam giydirme, şerit pencere, taş ızgara
const OFFICE_LOBBY := 5.0  # lobi katı yüksekliği; üstüne 3.6 m'lik katlar, en üste tepe
const OFFICE_FLOOR := 3.6
const SIGNS := ["tabela_kahve", "tabela_yikama", "tabela_hurda", "tabela_soguk", "tabela_kulup", "tabela_ihracat", "tabela_atolye"]
const SIGN_BOARD := Vector3(0.0, 3.25, -1.6)  # tabela tablasının merkezi; yüzleri x = ±0.08, yazı alanı 2.3 x 1.1
const STREET_PROPS := ["lamba_modern", "lamba_klasik", "san_duvar", "rihtim", "dalgakiran", "kaset", "para_cantasi", "rampa", "hiz_kamerasi"]
const TREE_DIR := "res://assets/models/agaclar/"
const TREE_COUNT := 5
const TREE_HEIGHT := 8.0

static var enabled := true
static var trees_enabled := true   # false: yayındaki sürümlerdeki gibi kodla çizilen ağaçlar (fragman çekimi)
static var _parts := {}   # ad -> [{mesh, xf, roof}]
static var _meta := {}
static var _wall_mat: StandardMaterial3D
static var _roof_mat: StandardMaterial3D
static var _glass_mat: ShaderMaterial
static var _light_mat: StandardMaterial3D


static func available() -> bool:
	return enabled and ResourceLoader.exists(DIR + "ev_1.glb") and FileAccess.file_exists(DIR + "binalar.json")


## Modelin anma ölçüsü: x en (cephe), y duvar yüksekliği, z derinlik.
static func size(name: String) -> Vector3:
	if _meta.is_empty():
		_meta = JSON.parse_string(FileAccess.get_file_as_string(DIR + "binalar.json"))
	var m: Dictionary = _meta.get(name, {})
	return Vector3(float(m.get("w", 1.0)), float(m.get("h", 1.0)), float(m.get("d", 1.0)))


static func trees_available() -> bool:
	if not trees_enabled:
		return false
	for i in TREE_COUNT:
		if not ResourceLoader.exists(TREE_DIR + "agac_%d.glb" % (i + 1)):
			return false
	return true


## i. ağacın parçaları (0..TREE_COUNT-1); kendi dokulu malzemeleriyle çizilir.
static func tree_parts(i: int) -> Array:
	return _load("agac_%d" % (i + 1), TREE_DIR + "agac_%d.glb" % (i + 1))


## Modelin parçaları: {mesh, xf (köke göre), roof (çatı rengini alır)}.
static func parts(name: String) -> Array:
	return _load(name, DIR + name + ".glb")


static func _load(name: String, path: String) -> Array:
	if _parts.has(name):
		return _parts[name]
	_materials()
	var root: Node3D = (load(path) as PackedScene).instantiate()
	var res: Array = []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var roof := String(mi.name).begins_with("cati")
		var mesh: Mesh = mi.mesh
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s)
			var n := m.resource_name if m else ""
			if n.begins_with("duvar") or n.begins_with("cati"):
				mesh.surface_set_material(s, _roof_mat if roof else _wall_mat)
			elif n.begins_with("cam"):
				mesh.surface_set_material(s, _glass_mat)
			elif n.begins_with("isik"):
				mesh.surface_set_material(s, light_material())
		var xf := mi.transform
		var p := mi.get_parent()
		while p != root and p is Node3D:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		res.append({"mesh": mesh, "xf": xf, "roof": roof})
	root.free()
	_parts[name] = res
	return res


## Lamba ışığı ve neon malzemesi (tek, paylaşılan): şehir gece parlaklığını ayarlar.
static func light_material() -> StandardMaterial3D:
	if _light_mat == null:
		_light_mat = StandardMaterial3D.new()
		_light_mat.albedo_color = Color(1.0, 0.95, 0.8)
		_light_mat.emission_enabled = true
		_light_mat.emission = Color(1.0, 0.9, 0.7)
		_light_mat.emission_energy_multiplier = 1.5
	return _light_mat


## Modeli tek başına sahneye konacak düğüm olarak kurar (az sayıda kullanılan parçalar için:
## tabelalar, kaset). Duvar/çatı boyası yoktur; palet ve ışık malzemeleriyle çizilir.
static func spawn(name: String) -> Node3D:
	var root := Node3D.new()
	root.name = name
	for pt: Dictionary in parts(name):
		var mi := MeshInstance3D.new()
		mi.mesh = pt.mesh
		mi.transform = pt.xf
		root.add_child(mi)
	return root


static func _materials() -> void:
	if _wall_mat:
		return
	_wall_mat = StandardMaterial3D.new()
	_wall_mat.vertex_color_use_as_albedo = true
	_wall_mat.vertex_color_is_srgb = true  # eski bina gölgelendiricisi gibi: renk sRGB
	_wall_mat.roughness = 0.88
	_roof_mat = StandardMaterial3D.new()
	_roof_mat.vertex_color_use_as_albedo = true
	_roof_mat.roughness = 0.8
	_glass_mat = ShaderMaterial.new()
	_glass_mat.shader = load("res://shaders/kit_glass.gdshader")
