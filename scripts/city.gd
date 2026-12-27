class_name City
extends Node3D
## Izgara şeklinde, mahallelere ayrılmış bir şehir üretir ve yapay zekâ için yol ağı sorgularını sağlar.
## Yollar x = i*BLOCK ve z = j*BLOCK çizgileri boyuncadır (i, j = 0..GRID).
## Kavşak (düğüm) koordinatları Vector2i(i, j), blok koordinatları da Vector2i(i, j) ile ifade edilir
## (blok (i, j), (i, j) ve (i+1, j+1) kavşakları arasındaki karedir).
##
## Mahalleler: Merkez (gökdelenler), Eski Çarşı (bitişik nizam, tezgâhlar), Liman (konteyner, vinç, deniz),
## Sanayi (fabrika, baca), Yeşiltepe (bahçeli evler). Yeşiltepe evleri, Eski Çarşı binaları, ofis
## girişleri ve çatı eşyaları ile depo kepenkleri Blender modelleridir (BuildingKit); model dosyaları
## yoksa aynı yerlere kutu binalar çizilir. Tekrarlanan süs nesneleri (lamba, ağaç, konteyner,
## çatı...) 4x4 blokluk parçalar halinde MultiMesh ile çizilir; çarpışmalar her blokta tek gövdededir.

const BLOCK := 70.0
const ROAD_W := 14.0
const SIDEWALK := 4.0
const GRID := 16
const LANE := 3.4
const CURB_H := 0.2
const CHUNK := 4

enum { MERKEZ, CARSI, LIMAN, SANAYI, BAHCE, MERCAN, KARCAM, GECIT, DENIZ }
const DISTRICTS := [
	{"name": "Merkez", "upper": "MERKEZ", "tag": "gökdelenler ve meydan", "map": Color(0.45, 0.47, 0.54), "walk": Color(0.55, 0.55, 0.53), "ped": 1.0},
	{"name": "Eski Çarşı", "upper": "ESKİ ÇARŞI", "tag": "dar cepheler, tezgâhlar ve saat kulesi", "map": Color(0.62, 0.5, 0.4), "walk": Color(0.6, 0.55, 0.47), "ped": 1.4},
	{"name": "Liman", "upper": "LİMAN", "tag": "konteynerler, vinçler ve deniz", "map": Color(0.4, 0.5, 0.58), "walk": Color(0.47, 0.48, 0.5), "ped": 0.35},
	{"name": "Sanayi", "upper": "SANAYİ", "tag": "fabrikalar ve bacalar", "map": Color(0.52, 0.48, 0.42), "walk": Color(0.45, 0.44, 0.42), "ped": 0.3},
	{"name": "Yeşiltepe", "upper": "YEŞİLTEPE", "tag": "bahçeli evler ve gölet", "map": Color(0.42, 0.55, 0.4), "walk": Color(0.62, 0.62, 0.6), "ped": 0.55},
	# Poyraz kıtası (Lands) ve aradaki deniz
	{"name": "Mercan", "upper": "MERCAN", "tag": "plaj, kordon, dönme dolap", "map": Color(0.66, 0.6, 0.48), "walk": Color(0.72, 0.67, 0.58), "ped": 1.0},
	{"name": "Karçam", "upper": "KARÇAM", "tag": "karlı dağ kasabası ve kaplıca", "map": Color(0.68, 0.74, 0.8), "walk": Color(0.74, 0.77, 0.8), "ped": 0.5},
	{"name": "Poyraz Yolu", "upper": "POYRAZ YOLU", "tag": "sahilden dağlara", "map": Color(0.46, 0.5, 0.48), "walk": Color(0.6, 0.6, 0.6), "ped": 0.0},
	{"name": "Açık Deniz", "upper": "AÇIK DENİZ", "tag": "adalar, balık ve kaçakçılar", "map": Color(0.12, 0.25, 0.36), "walk": Color(0.6, 0.6, 0.6), "ped": 0.0},
]
## Yol ağının parçaları (kavşak dikdörtgenleri, uçlar dahil): ana şehir, Mercan, Poyraz Yolu, Karçam.
const NETS := [Rect2i(0, 0, GRID, GRID), Rect2i(30, 3, 8, 8), Rect2i(38, 6, 8, 0), Rect2i(46, 4, 5, 4)]
const GATE_W := Vector2i(38, 6)   # Poyraz Yolu'nun Mercan ve Karçam uçları
const GATE_E := Vector2i(46, 6)
const COAST_X := 30 * BLOCK - 19.0   # Poyraz kıtasının kıyısı (kordonun deniz tarafı)
const MID_SEA := 1610.0              # bundan doğusu Poyraz tarafına sayılır
const DOWNTOWN := Vector2(7.5, 6.0)  # blok koordinatında gökdelenlerin merkezi
const TOWER_BLOCK := Vector2i(7, 6)
const PLAZA_BLOCK := Vector2i(5, 5)
const CLOCK_BLOCK := Vector2i(2, 2)
const POND_BLOCK := Vector2i(4, 13)
const CRANE_ROWS := [1, 4, 7]   # vinçlerin bulunduğu en doğu blokların j değerleri
const SEABED := -3.0           # deniz tabanı (çarpışma)
const WATER_LAYER := 16        # su yüzeyinin çarpışma katmanı: yalnızca kamera görür
const SEA_X := GRID * BLOCK + ROAD_W * 0.5 + 1.5  # rıhtım çizgisi

const PALETTE := [
	Color(0.78, 0.72, 0.62), Color(0.6, 0.62, 0.66), Color(0.62, 0.33, 0.26),
	Color(0.85, 0.82, 0.76), Color(0.42, 0.48, 0.56), Color(0.35, 0.36, 0.4),
	Color(0.7, 0.6, 0.45), Color(0.5, 0.58, 0.55), Color(0.72, 0.5, 0.42),
]
const WARM := [
	Color(0.86, 0.72, 0.5), Color(0.8, 0.55, 0.4), Color(0.9, 0.84, 0.7), Color(0.7, 0.45, 0.35),
	Color(0.82, 0.78, 0.6), Color(0.6, 0.68, 0.62), Color(0.88, 0.62, 0.45), Color(0.75, 0.7, 0.78),
]
const TILES := [Color(0.62, 0.28, 0.18), Color(0.7, 0.34, 0.2), Color(0.55, 0.25, 0.17), Color(0.66, 0.4, 0.28)]
const PASTEL := [
	Color(0.92, 0.88, 0.8), Color(0.85, 0.9, 0.86), Color(0.94, 0.86, 0.72), Color(0.8, 0.86, 0.92),
	Color(0.9, 0.8, 0.8), Color(0.88, 0.88, 0.88),
]
const HOUSE_ROOFS := [Color(0.45, 0.22, 0.16), Color(0.3, 0.3, 0.33), Color(0.36, 0.25, 0.2), Color(0.25, 0.32, 0.4)]
const CONTAINERS := [
	Color(0.72, 0.18, 0.12), Color(0.1, 0.35, 0.6), Color(0.15, 0.5, 0.32), Color(0.85, 0.6, 0.12),
	Color(0.55, 0.55, 0.58), Color(0.85, 0.42, 0.12), Color(0.12, 0.45, 0.5), Color(0.45, 0.2, 0.4),
]
const SHEDS := [Color(0.55, 0.3, 0.22), Color(0.25, 0.42, 0.48), Color(0.58, 0.6, 0.62), Color(0.3, 0.36, 0.5), Color(0.62, 0.55, 0.4)]
const AWNINGS := [Color(0.8, 0.15, 0.12), Color(0.12, 0.5, 0.3), Color(0.15, 0.3, 0.7), Color(0.9, 0.7, 0.1), Color(0.95, 0.95, 0.92)]

var rng := RandomNumberGenerator.new()
var park_blocks: Array[Vector2i] = []
var sea_lamps := PackedVector3Array()       # iskele lambaları (Marina)
var sea_rects: Array = []      # denizdeki yapıların harita izi [Rect2, renk] (parmak izine girmez)
var arena: ArenaSite            # Hurda Arenası (sınırın güneyinde)
var football: FootballSite
var lunapark: LunaparkSite
var dive_site: DiveSite
var ski_site: SkiSite
var cave_site: CaveSite
var sea_circles: Array = []    # [merkez (Vector2), yarıçap, renk]: ada, kayalık
var lamp_positions := PackedVector3Array()  # lamba başlarının konumu (gece ışıkları için)
var lamp_mat: StandardMaterial3D
var map_rects: Array = []      # [Rect2 (x,z dünya), renk]: büyük haritada ve mini haritada binalar
var map_water: Array = []      # [Rect2] gölet vb. su alanları
var landmarks: Array = []      # [Vector3, ad]
var photo_spots: Array = []    # fotoğraf avı: [bakılacak nokta, ad, isabet payı (m), en uzak çekim (m)]
var district_centers: Array[Vector2] = []  # her mahallenin harita üzerindeki yazı yeri (dünya x,z)
var chimneys := PackedVector3Array()
var land_parks: Array[Vector2i] = []   # Poyraz kıtasındaki park blokları
var pal_wall: Array = PASTEL           # Lands evleri kendi renkleriyle kurar
var pal_roof: Array = HOUSE_ROOFS
var pal_row: Array = WARM
var pal_tile: Array = TILES
var pal_grass := Color(0.22, 0.42, 0.18)
var pal_lot := Color(0.28, 0.46, 0.22)
var tree_cb := Callable()              # Lands: palmiye ya da çam diker
var _core := 0                         # ana şehrin map_rects sayısı (parmak izi yalnızca bunlardan)
var _cells := {}  # blok -> o bloktaki map_rects (mini harita için hızlı sorgu)
var _kit_on := false  # Blender bina modelleri kullanılıyor mu
var _trees_on := false  # hazır low-poly ağaç modelleri kullanılıyor mu

var _building_mat: ShaderMaterial
var _unit_box: BoxMesh
var _vc_mat: StandardMaterial3D
var _box_mesh: BoxMesh
var _cyl_mesh: CylinderMesh
var _prism_mesh: PrismMesh
var _pyramid_mesh: CylinderMesh
var _grass_mat: StandardMaterial3D
var _barrier_mat: StandardMaterial3D
var _water_mat: ShaderMaterial
var _trunk_mesh: CylinderMesh
var _leaf_mesh: SphereMesh
var _pole_mesh: CylinderMesh
var _lamp_mesh: BoxMesh
var _glow_mesh: SphereMesh
var _boxy := {}                # gölgesi kutuyla düşürülen modeller: mesh -> içeri payı (m)
var _near := {}                # uzakta düz renkli kutuya dönen modeller: mesh -> ayrıntılı çizim mesafesi (m)
var _ranged: Array = []        # [düğüm, tam görünme mesafesi, başlama mesafesi]
var _view_scale := 1.0
var _batches := {}
var _puff_tex: GradientTexture2D


func extent() -> float:
	return GRID * BLOCK


func generate(seed_value: int) -> void:
	var t0 := Time.get_ticks_msec()
	rng.seed = seed_value
	_make_materials()
	_kit_on = BuildingKit.available()
	_trees_on = BuildingKit.enabled and BuildingKit.trees_available()
	_make_ground()
	for i in GRID:
		for j in GRID:
			_make_block(i, j)
	_make_sea()
	_make_bounds()
	Marina.build(self)
	_core = map_rects.size()
	Lands.build(self)
	Helipads.build(self)
	Seaplanes.build(self)
	arena = ArenaSite.build(self)
	HaulYard.build(self)
	football = FootballSite.build(self)
	lunapark = LunaparkSite.build(self)
	dive_site = DiveSite.build(self)
	SkySolids.flush(self)
	_flush_batches()
	_compute_centers()
	for e in map_rects:
		var r: Rect2 = e[0]
		var key := Vector2i(floori(r.get_center().x / BLOCK), floori(r.get_center().y / BLOCK))
		if not _cells.has(key):
			_cells[key] = []
		_cells[key].append(e)
	print("[sehir] %d bina/nesne, %d lamba, %d simge nokta, iz %08x, uretim %d ms" % [map_rects.size(), lamp_positions.size(), landmarks.size(), fingerprint(), Time.get_ticks_msec() - t0])


## Yerleşimin parmak izi (bina tabanları, yarım metreye yuvarlanmış): her derlemede aynı çıkmalı.
func fingerprint() -> int:
	var v := PackedInt32Array()
	for k in _core:
		var r: Rect2 = map_rects[k][0]
		v.append_array([roundi(r.position.x * 2.0), roundi(r.position.y * 2.0), roundi(r.size.x * 2.0), roundi(r.size.y * 2.0)])
	return hash(v)


## p çevresindeki (radius metre) harita dikdörtgenleri.
func rects_near(p: Vector3, radius: float) -> Array:
	var out: Array = []
	var r := ceili(radius / BLOCK)
	var c := Vector2i(floori(p.x / BLOCK), floori(p.z / BLOCK))
	for i in range(c.x - r, c.x + r + 1):
		for j in range(c.y - r, c.y + r + 1):
			if _cells.has(Vector2i(i, j)):
				out.append_array(_cells[Vector2i(i, j)])
	return out


# ---------------------------------------------------------------- mahalle sorguları

static func district_of_block(b: Vector2i) -> int:
	if b.x >= 30:
		return MERCAN if b.x < 38 else (GECIT if b.x < 46 else KARCAM)
	if b.x >= 12 and b.y <= 9:
		return LIMAN
	if (b.x >= 10 and b.y >= 11) or b.x >= 12:
		return SANAYI
	if b.x <= 4 and b.y <= 4:
		return CARSI
	if b.y >= 11 or b.x <= 2:
		return BAHCE
	return MERKEZ


static func block_at(p: Vector3) -> Vector2i:
	if p.x > MID_SEA:
		var bx := clampi(floori(p.x / BLOCK), 30, 50)
		var bz := floori(p.z / BLOCK)
		if bx < 38:
			return Vector2i(bx, clampi(bz, 3, 10))
		return Vector2i(bx, clampi(bz, 4, 7) if bx >= 46 else clampi(bz, 5, 6))
	return Vector2i(clampi(floori(p.x / BLOCK), 0, GRID - 1), clampi(floori(p.z / BLOCK), 0, GRID - 1))


## Kaldırımlı bir şehir bloğu mu (ana şehir, Mercan, Karçam)?
static func is_block(b: Vector2i) -> bool:
	if b.x < 30:
		return b.x >= 0 and b.y >= 0 and b.x < GRID and b.y < GRID
	return (b.x < 38 and b.y >= 3 and b.y < 11) or (b.x >= 46 and b.x < 51 and b.y >= 4 and b.y < 8)


static func is_sea(p: Vector3) -> bool:
	return p.x > SEA_X and p.x < COAST_X


func district_at(p: Vector3) -> int:
	return district_of_block(block_at(p))


func district_name(d: int) -> String:
	return DISTRICTS[d].name


func ped_weight(b: Vector2i) -> float:
	return float(DISTRICTS[district_of_block(b)].ped) if is_block(b) else 0.0


func _compute_centers() -> void:
	var sums: Array[Vector2] = []
	var counts: Array[int] = []
	for d in DISTRICTS.size():
		sums.append(Vector2.ZERO)
		counts.append(0)
	for i in GRID:
		for j in GRID:
			var d := district_of_block(Vector2i(i, j))
			sums[d] += Vector2(i + 0.5, j + 0.5) * BLOCK
			counts[d] += 1
	district_centers.clear()
	for d in DISTRICTS.size():
		district_centers.append(sums[d] / maxf(counts[d], 1))
	district_centers[MERCAN] = Vector2(34.0, 7.0) * BLOCK
	district_centers[KARCAM] = Vector2(48.5, 6.0) * BLOCK
	district_centers[GECIT] = Vector2(42.0, 5.4) * BLOCK
	district_centers[DENIZ] = Vector2(MID_SEA, 9.0 * BLOCK)
	district_centers[MERKEZ] = (DOWNTOWN + Vector2(0.0, -1.5)) * BLOCK
	district_centers[CARSI] = Vector2(2.5, 0.75) * BLOCK
	district_centers[BAHCE] = Vector2(7.0, 12.6) * BLOCK


# ---------------------------------------------------------------- malzemeler

func _std(c: Color, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _make_materials() -> void:
	_building_mat = ShaderMaterial.new()
	_building_mat.shader = load("res://shaders/building.gdshader")
	_unit_box = BoxMesh.new()
	_unit_box.material = _building_mat
	_vc_mat = _std(Color.WHITE, 0.82)
	_vc_mat.vertex_color_use_as_albedo = true
	_box_mesh = BoxMesh.new()
	_box_mesh.material = _vc_mat
	_cyl_mesh = CylinderMesh.new()
	_cyl_mesh.top_radius = 0.5
	_cyl_mesh.bottom_radius = 0.5
	_cyl_mesh.height = 1.0
	_cyl_mesh.radial_segments = 16
	_cyl_mesh.rings = 1
	_cyl_mesh.material = _vc_mat
	_prism_mesh = PrismMesh.new()
	_prism_mesh.material = _vc_mat
	_pyramid_mesh = CylinderMesh.new()
	_pyramid_mesh.top_radius = 0.0
	_pyramid_mesh.bottom_radius = 0.7071
	_pyramid_mesh.height = 1.0
	_pyramid_mesh.radial_segments = 4
	_pyramid_mesh.rings = 1
	_pyramid_mesh.material = _vc_mat
	_grass_mat = _std(Color(0.22, 0.42, 0.18), 0.95)
	_barrier_mat = _std(Color(0.7, 0.68, 0.62), 0.9)

	_water_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform vec3 deep = vec3(0.04, 0.16, 0.22);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wpos.xz;
	float a = sin(p.x * 0.31 + TIME * 1.2) + sin(p.y * 0.23 - TIME * 0.9 + p.x * 0.07);
	float b = sin(p.y * 0.41 + TIME * 1.5) + sin(p.x * 0.17 + p.y * 0.11 - TIME * 0.7);
	// yakındaki ince kırışıklar güneşin ve ayın yansımasını tek leke olmaktan çıkarır; uzakta titremesin diye söner
	float near = exp(-length(VERTEX) / 45.0);
	a += near * (sin(p.x * 2.1 + p.y * 1.3 + TIME * 2.3) + sin(p.x * 3.7 - p.y * 2.9 - TIME * 3.1) * 0.7);
	b += near * (sin(p.y * 2.4 - p.x * 1.1 - TIME * 2.0) + sin(p.y * 4.1 + p.x * 2.3 + TIME * 2.7) * 0.7);
	vec3 n = normalize(vec3(a * 0.05, 1.0, b * 0.05));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = deep;
	ROUGHNESS = 0.06;
	METALLIC = 0.1;
	SPECULAR = 0.7;
}
// Hazır ışık modeli bu kadar pürüzsüz yüzeyde güneşi binlerce kat parlatır, parıltı da onu beyaz bir topa
// çevirir (gece ay bile). Yansıma burada sınırlı parlaklıkta hesaplanır.
void light() {
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	float s = pow(clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0), 260.0);
	SPECULAR_LIGHT += s * 0.3 * SPECULAR_AMOUNT * ATTENUATION * LIGHT_COLOR;
}
"""
	_water_mat.shader = sh

	_trunk_mesh = CylinderMesh.new()
	_trunk_mesh.top_radius = 0.22
	_trunk_mesh.bottom_radius = 0.3
	_trunk_mesh.height = 3.0
	_trunk_mesh.radial_segments = 8
	_trunk_mesh.rings = 1
	_trunk_mesh.material = _std(Color(0.35, 0.24, 0.15))
	_leaf_mesh = SphereMesh.new()
	_leaf_mesh.radius = 2.2
	_leaf_mesh.height = 4.0
	_leaf_mesh.radial_segments = 12
	_leaf_mesh.rings = 7
	var leaf_mat := _std(Color.WHITE, 0.9)
	leaf_mat.vertex_color_use_as_albedo = true
	_leaf_mesh.material = leaf_mat

	_pole_mesh = CylinderMesh.new()
	_pole_mesh.top_radius = 0.09
	_pole_mesh.bottom_radius = 0.13
	_pole_mesh.height = 6.0
	_pole_mesh.radial_segments = 8
	_pole_mesh.rings = 1
	_pole_mesh.material = _std(Color(0.2, 0.21, 0.23), 0.5)
	_lamp_mesh = BoxMesh.new()
	_lamp_mesh.size = Vector3(0.5, 0.15, 1.2)
	lamp_mat = BuildingKit.light_material()  # kutu lambalar ve Blender lambaları, neon tabela aynı malzeme
	_lamp_mesh.material = lamp_mat
	_glow_mesh = SphereMesh.new()
	_glow_mesh.radius = 0.6
	_glow_mesh.height = 1.2
	_glow_mesh.radial_segments = 10
	_glow_mesh.rings = 5
	var red := _std(Color(1.0, 0.15, 0.1))
	red.emission_enabled = true
	red.emission = Color(1.0, 0.1, 0.05)
	red.emission_energy_multiplier = 4.0
	_glow_mesh.material = red
	var pg := Gradient.new()
	pg.set_color(0, Color(1, 1, 1, 1))
	pg.set_color(1, Color(1, 1, 1, 0))
	pg.add_point(0.45, Color(1, 1, 1, 0.6))
	_puff_tex = GradientTexture2D.new()
	_puff_tex.gradient = pg
	_puff_tex.fill = GradientTexture2D.FILL_RADIAL
	_puff_tex.fill_from = Vector2(0.5, 0.5)
	_puff_tex.fill_to = Vector2(0.5, 0.0)
	_puff_tex.width = 64
	_puff_tex.height = 64


# ---------------------------------------------------------------- toplu çizim ve çarpışma yardımcıları

## Bir süs nesnesini MultiMesh partisine ekler (4x4 blokluk parçalara ayrılır, uzakta gizlenir).
## fine: ağır modeller (ofis, konteyner) 2x2 blokluk parçalara ayrılır; ekranda olmayanlar hiç çizilmez.
func _inst(mesh: Mesh, xf: Transform3D, col := Color.WHITE, far := 520.0, fine := false) -> void:
	var ch := Vector2i(clampi(floori(xf.origin.x / (BLOCK * CHUNK)), -1, GRID / CHUNK + 10), clampi(floori(xf.origin.z / (BLOCK * CHUNK)), -1, GRID / CHUNK))
	if fine:
		ch = Vector2i(floori(xf.origin.x / (BLOCK * 2.0)) + 1000, floori(xf.origin.z / (BLOCK * 2.0)))
	var key := "%d|%d|%d|%d" % [mesh.get_instance_id(), ch.x, ch.y, int(far)]
	if not _batches.has(key):
		_batches[key] = {"mesh": mesh, "xf": [], "col": PackedColorArray(), "far": far}
	_batches[key].xf.append(xf)
	_batches[key].col.append(col)


func _flush_batches() -> void:
	var boxes := {}  # gölge kutuları ince parçalara ayrılmaz: 4x4 blokluk tek parti
	for key: String in _batches.keys():
		var b: Dictionary = _batches[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = b.mesh
		mm.instance_count = b.xf.size()
		for k in b.xf.size():
			mm.set_instance_transform(k, b.xf[k])
			mm.set_instance_color(k, b.col[k])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		if float(b.far) > 0.0:
			var near := float(_near.get(b.mesh, 0.0))
			mi.visibility_range_end = near if near > 0.0 else float(b.far)
			mi.visibility_range_end_margin = 0.0 if near > 0.0 else 40.0
			_ranged.append([mi, mi.visibility_range_end, 0.0])
			if near > 0.0:
				_far_boxes(b, near)
		add_child(mi)
		if _boxy.has(b.mesh):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var o: Vector3 = b.xf[0].origin
			var bk := "%d|%d|%d" % [b.mesh.get_instance_id(), floori(o.x / (BLOCK * CHUNK)), floori(o.z / (BLOCK * CHUNK))]
			if not boxes.has(bk):
				boxes[bk] = {"mesh": b.mesh, "xf": [], "far": b.far}
			boxes[bk].xf.append_array(b.xf)
	for b: Dictionary in boxes.values():
		_shadow_boxes(b)
	_batches.clear()


## Binlerce üçgenlik kutu biçimli modellerin (konteyner, ofis katı) gölgesini 12 üçgenlik kutular düşürür.
## Kutu modelden biraz içeridedir; modelin kendi yüzüne gölge vurmaz.
func _shadow_boxes(b: Dictionary) -> void:
	var mi := _as_boxes(b, _boxy[b.mesh], false)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	if float(b.far) > 0.0:
		mi.visibility_range_end = b.far
		_ranged.append([mi, float(b.far), 0.0])


## Ayrıntılı modelin bittiği yerden sonra aynı renkte düz kutular görünür.
func _far_boxes(b: Dictionary, near: float) -> void:
	var mi := _as_boxes(b, 0.0, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = near
	mi.visibility_range_end = b.far
	_ranged.append([mi, float(b.far), near])


## Partinin her parçasını modelin ölçüsünde, 12 üçgenlik kutuyla çizer. inset: yanlardan içeri payı.
func _as_boxes(b: Dictionary, inset: float, colors: bool) -> MultiMeshInstance3D:
	var box: AABB = (b.mesh as Mesh).get_aabb()
	var size := box.size - Vector3(inset, 0.0, inset) * 2.0
	var local := Transform3D(Basis.from_scale(size), box.get_center())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = _box_mesh
	mm.instance_count = b.xf.size()
	for k in b.xf.size():
		mm.set_instance_transform(k, b.xf[k] * local)
		if colors:
			mm.set_instance_color(k, b.col[k])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)
	return mi


## Süslerin ve binaların görünme mesafesi (görüntü kalitesi ayarı): 1 tam, 0.6 yakın.
func set_view_scale(k: float) -> void:
	if is_equal_approx(k, _view_scale):
		return
	_view_scale = k
	for e: Array in _ranged:
		(e[0] as GeometryInstance3D).visibility_range_end = float(e[1]) * k
		(e[0] as GeometryInstance3D).visibility_range_begin = float(e[2]) * k


func _body() -> StaticBody3D:
	var body := StaticBody3D.new()
	add_child(body)
	return body


func _col_box(body: StaticBody3D, pos: Vector3, size: Vector3, yaw := 0.0) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	body.add_child(cs)


func _col_cyl(body: StaticBody3D, base: Vector3, radius: float, height: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	cs.position = base + Vector3.UP * height * 0.5
	body.add_child(cs)


## Renkli kutu. pos: kutunun merkezi.
func _box(pos: Vector3, size: Vector3, col: Color, body: StaticBody3D = null, yaw := 0.0, far := 520.0) -> void:
	_inst(_box_mesh, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), pos), col, far)
	if body:
		_col_box(body, pos, size, yaw)


## Renkli silindir. base: tabanın merkezi.
func _cyl(base: Vector3, radius: float, height: float, col: Color, body: StaticBody3D = null, far := 520.0) -> void:
	_inst(_cyl_mesh, Transform3D(Basis.from_scale(Vector3(radius * 2.0, height, radius * 2.0)), base + Vector3.UP * height * 0.5), col, far)
	if body:
		_col_cyl(body, base, radius, height)


## Beşik çatı. base: çatının taban merkezi; size.x üçgen genişliği, size.z mahya uzunluğu.
func _prism(base: Vector3, size: Vector3, col: Color, yaw := 0.0, far := 520.0) -> void:
	_inst(_prism_mesh, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), base + Vector3.UP * size.y * 0.5), col, far)


func _foot(c: Vector3, sx: float, sz: float, col: Color) -> void:
	map_rects.append([Rect2(c.x - sx * 0.5, c.z - sz * 0.5, sx, sz), col])


## Pencereli bina (bina gölgelendiricisiyle). c: zemin merkezi.
func _building(body: StaticBody3D, c: Vector3, size: Vector3, col: Color, far := 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_box
	mi.scale = size
	mi.position = c + Vector3.UP * size.y * 0.5
	mi.set_instance_shader_parameter("base_color", Vector3(col.r, col.g, col.b))
	if far > 0.0:
		mi.visibility_range_end = far
		mi.visibility_range_end_margin = 40.0
	add_child(mi)
	_col_box(body, c + Vector3.UP * size.y * 0.5, size)
	_foot(c, size.x, size.z, col.darkened(0.35))


## Blender bina modeli: parçaları MultiMesh partilerine ekler. origin: modelin kökü (zemin),
## yaw: modelin önünün (+Z) dönüşü, scale: anma ölçüsüne göre ölçek.
func _kit(name: String, origin: Vector3, yaw: float, scale: Vector3, wall: Color, roof: Color, far := 650.0, fine := false) -> void:
	var base := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(scale), origin)
	var boxy := 0.06 if name == "konteyner" else (0.45 if name.begins_with("of") and name.contains("_kat_") else 0.0)
	SkySolids.add(name, base, BuildingKit.parts(name))
	for pt: Dictionary in BuildingKit.parts(name):
		if boxy > 0.0:
			_boxy[pt.mesh] = boxy
		if name == "konteyner":
			_near[pt.mesh] = 170.0
		_inst(pt.mesh, base * (pt.xf as Transform3D), roof if pt.roof else wall, far, fine)


## Konteyner: c kutunun merkezi (12.2 x 2.55 x 2.45, yaw 0'da uzun ekseni x).
func _container(c: Vector3, yaw: float, col: Color) -> void:
	if _kit_on:
		_kit("konteyner", c - Vector3(0, 1.275, 0), yaw, Vector3.ONE, col, col, 700.0, true)
	else:
		_box(c, Vector3(12.2, 2.55, 2.45) if yaw == 0.0 else Vector3(2.45, 2.55, 12.2), col, null, 0.0, 700.0)


## Görüntüsü ayrıca çizilen binanın çarpışma kutusu ve harita izi.
func _solid(body: StaticBody3D, c: Vector3, size: Vector3, col: Color) -> void:
	_col_box(body, c + Vector3.UP * size.y * 0.5, size)
	_foot(c, size.x, size.z, col.darkened(0.35))


func _pick(arr: Array) -> Color:
	return arr[rng.randi() % arr.size()]


# ---------------------------------------------------------------- zemin, deniz, sınırlar

func _make_ground() -> void:
	var s := extent()
	var road := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(s + ROAD_W, s + ROAD_W)
	var rm := ShaderMaterial.new()
	rm.shader = load("res://shaders/road.gdshader")
	rm.set_shader_parameter("block", BLOCK)
	rm.set_shader_parameter("road_w", ROAD_W)
	pm.material = rm
	road.mesh = pm
	road.position = Vector3(s * 0.5, 0.0, s * 0.5)
	add_child(road)

	var grass := MeshInstance3D.new()
	var gp := PlaneMesh.new()
	gp.size = Vector2(s + 1600.0, s + 1600.0)
	gp.material = _grass_mat
	grass.mesh = gp
	grass.position = Vector3(s * 0.5, -0.08, s * 0.5)
	add_child(grass)

	var ground := _body()
	_col_box(ground, Vector3((SEA_X - 800.0) * 0.5, -2.0, s * 0.5), Vector3(SEA_X + 800.0, 4.0, s + 1600.0))
	var pit := DiveSite.PIT  # Derin Mavi'nin çukuru: tabanı DiveSite kurar, çevresi dört levha
	for r: Rect2 in [Rect2(SEA_X, -800.0, pit.position.x - SEA_X, s + 1600.0), Rect2(pit.end.x, -800.0, SEA_X + 1400.0 - pit.end.x, s + 1600.0),
			Rect2(pit.position.x, -800.0, pit.size.x, pit.position.y + 800.0), Rect2(pit.position.x, pit.end.y, pit.size.x, s + 800.0 - pit.end.y)]:
		_col_box(ground, Vector3(r.get_center().x, SEABED - 0.5, r.get_center().y), Vector3(r.size.x, 1.0, r.size.y))
	# su yüzü: yalnızca kamera çarpar (suyun altına inmesin)
	var water := StaticBody3D.new()
	water.collision_layer = WATER_LAYER
	water.collision_mask = 0
	add_child(water)
	_col_box(water, Vector3((SEA_X + COAST_X) * 0.5, -0.5, s * 0.5), Vector3(COAST_X - SEA_X, 1.0, s + 1600.0))


func _make_sea() -> void:
	var s := extent()
	var w := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(COAST_X - SEA_X, s + 1600.0)
	pm.material = _water_mat
	w.mesh = pm
	w.position = Vector3((SEA_X + COAST_X) * 0.5, -0.02, s * 0.5)
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # güneş dalgıca ulaşsın
	add_child(w)
	map_water.append(Rect2(SEA_X, -800.0, COAST_X - SEA_X, s + 1600.0))
	var body := _body()
	# rıhtım kenarı ve babalar
	if _kit_on:  # 18 m'lik rıhtım parçaları: kenar taşı, usturmaçalar, baba, zincirli dikmeler (deniz +X)
		var n := ceili((s + 20.0) / 18.0)
		var step := (s + 20.0) / n
		for k in n:
			var kz := -10.0 + (k + 0.5) * step
			if absf(kz - Marina.Z) < 1.0 or absf(kz - Helipads.QUAY_Z) < 1.0:
				continue  # iskelenin ve helipistin girişi
			_kit("rihtim", Vector3(SEA_X, 0.0, -10.0 + (k + 0.5) * step), PI * 0.5, Vector3(step / 18.0, 1.0, 1.0), Color.WHITE, Color.WHITE, 600.0)
	else:
		_box(Vector3(SEA_X - 0.4, 0.3, s * 0.5), Vector3(1.2, 0.6, s + 20.0), Color(0.5, 0.5, 0.48), null, 0.0, 0.0)
		var z := 10.0
		while z < s:
			_cyl(Vector3(SEA_X - 0.4, 0.6, z), 0.35, 0.7, Color(0.15, 0.15, 0.16))
			z += 18.0

	# demirli gemi (rıhtıma yanaşmış)
	var sx := SEA_X + 13.0
	var sz := 4.6 * BLOCK
	photo_spots.append([Vector3(sx, 14.0, sz + 60.0), "Konteyner gemisi", 30.0, 230.0])
	if _kit_on:  # konteyner gemisi modeli: lacivert gövde, turuncu baca; güverte y = 5.7
		_kit("liman_gemi", Vector3(sx, 0.0, sz), 0.0, Vector3.ONE, Color(0.13, 0.2, 0.34), Color(0.9, 0.38, 0.1), 0.0)
		_col_box(body, Vector3(sx, 1.2, sz), Vector3(22.0, 9.0, 150.0))
	else:
		var hull := Color(0.42, 0.1, 0.08)
		_box(Vector3(sx, 1.2, sz), Vector3(22.0, 9.0, 150.0), Color(0.12, 0.13, 0.15), body, 0.0, 0.0)
		_box(Vector3(sx, -1.0, sz), Vector3(22.2, 4.0, 150.2), hull, null, 0.0, 0.0)
		_prism(Vector3(sx, -3.3, sz - 82.0), Vector3(22.0, 9.0, 14.0), Color(0.12, 0.13, 0.15), 0.0, 0.0)
		_box(Vector3(sx, 12.7, sz + 60.0), Vector3(18.0, 14.0, 14.0), Color(0.92, 0.92, 0.9), null, 0.0, 0.0)
		_box(Vector3(sx, 21.0, sz + 58.0), Vector3(22.0, 2.6, 8.0), Color(0.92, 0.92, 0.9), null, 0.0, 0.0)
		_cyl(Vector3(sx, 19.7, sz + 66.0), 2.0, 8.0, Color(0.85, 0.3, 0.1), null, 0.0)
	for r in 9:
		for c in 3:
			var stack := rng.randi_range(1, 3)
			for k in stack:
				_container(Vector3(sx - 6.0 + c * 6.0, 5.7 + 2.6 + k * 2.6, sz - 60.0 + r * 13.0), PI * 0.5, _pick(CONTAINERS))
			SkySolids.box(Transform3D(), Vector3(sx - 6.0 + c * 6.0, 7.0 + stack * 1.3, sz - 60.0 + r * 13.0), Vector3(2.45, stack * 2.6, 12.2))
	map_rects.append([Rect2(sx - 11.0, sz - 82.0, 22.0, 157.0), Color(0.3, 0.12, 0.1)])

	# dalgakıran ve deniz feneri
	var lz := -45.0
	if _kit_on:  # beton gövde, yürüyüş yolu, açık deniz tarafında siper duvarı, kaya tahkimatı
		_kit("dalgakiran", Vector3(SEA_X + 45.0, 0.0, lz), 0.0, Vector3.ONE, Color.WHITE, Color.WHITE, 0.0)
		_col_box(body, Vector3(SEA_X + 45.0, 0.6, lz), Vector3(90.0, 1.6, 6.0))
		_col_box(body, Vector3(SEA_X + 45.0, 1.95, lz - 2.7), Vector3(90.0, 1.1, 0.6))
	else:
		_box(Vector3(SEA_X + 45.0, 0.6, lz), Vector3(90.0, 1.6, 6.0), Color(0.55, 0.53, 0.5), body, 0.0, 0.0)
	var lx := SEA_X + 95.0
	if _kit_on:  # deniz feneri modeli; ışığı (fener odasının içi) ayrıca çizilir
		_kit("liman_fener", Vector3(lx, 0.0, lz), 0.0, Vector3.ONE, Color.WHITE, Color.WHITE, 0.0)
		_col_cyl(body, Vector3(lx, 0.0, lz), 6.0, 1.6)
		_col_cyl(body, Vector3(lx, 1.6, lz), 2.6, 24.0)
		_inst(_glow_mesh, Transform3D(Basis.from_scale(Vector3(2.2, 2.2, 2.2)), Vector3(lx, 27.6, lz)), Color.WHITE, 0.0)
	else:
		_cyl(Vector3(lx, 0.0, lz), 6.0, 1.6, Color(0.55, 0.53, 0.5), body, 0.0)
		for k in 6:
			_cyl(Vector3(lx, 1.6 + k * 4.0, lz), 2.6 - k * 0.12, 4.0, Color(0.95, 0.95, 0.93) if k % 2 == 0 else Color(0.8, 0.12, 0.1), body if k == 0 else null, 0.0)
		_inst(_pole_mesh, Transform3D(Basis.from_scale(Vector3(14.0, 0.5, 14.0)), Vector3(lx, 27.1, lz)), Color.WHITE, 0.0)
		var glass := Transform3D(Basis.from_scale(Vector3(2.6, 2.6, 2.6)), Vector3(lx, 27.6, lz))
		_inst(_glow_mesh, glass, Color.WHITE, 0.0)
		_inst(_pyramid_mesh, Transform3D(Basis.from_scale(Vector3(5.0, 3.0, 5.0)), Vector3(lx, 30.8, lz)), Color(0.8, 0.12, 0.1), 0.0)
	map_rects.append([Rect2(SEA_X, lz - 3.0, 90.0, 6.0), Color(0.55, 0.53, 0.5)])
	map_rects.append([Rect2(lx - 6.0, lz - 6.0, 12.0, 12.0), Color(0.9, 0.9, 0.88)])
	landmarks.append([Vector3(lx, 0, lz), "Deniz Feneri"])
	photo_spots.append([Vector3(lx, 20.0, lz), "Deniz Feneri", 8.0, 230.0])


func _make_bounds() -> void:
	var s := extent()
	var e := ROAD_W * 0.5 + 1.0
	var l := s + e * 2.0 + 2.0
	var body := _body()
	var w0 := s * 0.5 - l * 0.5
	var specs := []
	# güney, kuzey ve batı duvarları Hurda Arenası'nın, tır garının, depoların ve Lunapark'ın kapısında açıktır
	for side: String in ["guney", "kuzey", "bati"]:
		var holes: Array = HaulYard.gaps(side).map(func(x: float) -> Vector2: return Vector2(x, HaulYard.GAP))
		if side == "guney":
			holes.append(Vector2(ArenaSite.X, ArenaSite.GAP))
			holes.append(Vector2(FootballSite.X, FootballSite.GAP))
		elif side == "kuzey":
			holes.append(Vector2(LunaparkSite.X, LunaparkSite.GAP))
		holes.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		holes.append(Vector2(w0 + l, 0.0))
		var a := w0
		for h: Vector2 in holes:
			var m := (a + h.x - h.y) * 0.5
			var n := h.x - h.y - a
			if side == "bati":
				specs.append([Vector3(-e, 0.75, m), Vector3(1.0, 1.5, n)])
			else:
				specs.append([Vector3(m, 0.75, s + e if side == "guney" else -e), Vector3(n, 1.5, 1.0)])
			a = h.x + h.y
	var from := s * 0.5 - l * 0.5  # doğu duvarı iskelenin ve helipistin girişinde açıktır
	for to: float in [Helipads.QUAY_Z - 2.2, Marina.Z - 2.2, s * 0.5 + l * 0.5]:
		specs.append([Vector3(s + e, 0.75, (from + to) * 0.5), Vector3(1.0, 1.5, to - from)])
		from = to + 4.4
	for spec: Array in specs:
		_col_box(body, spec[0], spec[1])
		if _kit_on and (spec[0] as Vector3).x > s:  # doğu sınırı rıhtım boyunca: görüntüsü rıhtım parçalarında (dikmeler)
			continue
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec[1]
		bm.material = _barrier_mat
		mi.mesh = bm
		mi.position = spec[0]
		add_child(mi)


# ---------------------------------------------------------------- bloklar

func _make_block(i: int, j: int) -> void:
	var b := Vector2i(i, j)
	var center := Vector3((i + 0.5) * BLOCK, 0.0, (j + 0.5) * BLOCK)
	var bs := BLOCK - ROAD_W
	var dist := district_of_block(b)
	var body := _body()
	_box(center + Vector3(0, CURB_H * 0.5, 0), Vector3(bs, CURB_H, bs), DISTRICTS[dist].walk, body, 0.0, 0.0)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_make_lamp(center + Vector3(sx * (bs * 0.5 - 0.8), CURB_H, sz * (bs * 0.5 - 0.8)), body, dist, Vector3(sx, 0, sz).normalized())
	var inner := bs - SIDEWALK * 2.0
	var g := center + Vector3.UP * CURB_H  # kaldırım üstü zemin merkezi
	match dist:
		MERKEZ:
			_merkez(b, g, inner, body)
		CARSI:
			_carsi(b, g, inner, body)
		LIMAN:
			_liman(b, g, inner, body)
		SANAYI:
			_sanayi(b, g, inner, body)
		BAHCE:
			_bahce(b, g, inner, body)


func _park(b: Vector2i, g: Vector3, inner: float, body: StaticBody3D, trees := Vector2i(7, 13)) -> void:
	if b.x < GRID:
		park_blocks.append(b)
	else:
		land_parks.append(b)
	_box(g + Vector3(0, 0.05, 0), Vector3(inner, 0.1, inner), pal_grass, null, 0.0, 0.0)
	for k in rng.randi_range(trees.x, trees.y):
		_tree(g + Vector3(rng.randf_range(-inner * 0.45, inner * 0.45), 0.0, rng.randf_range(-inner * 0.45, inner * 0.45)), body)


func _tree(p: Vector3, body: StaticBody3D, scale_k := 1.0) -> void:
	_col_cyl(body, p, 0.3, 3.0)
	# Şehir her oyuncuda aynı kurulmalı (online): hazır ağaç olsa da olmasa da rng'den aynı sayıda değer çekilir.
	var r1 := rng.randf()
	var r2 := rng.randf()
	if tree_cb.is_valid():
		tree_cb.call(p, r1, r2, scale_k)
		return
	if _trees_on:  # beş hazır ağaçtan biri, rastgele yöne dönük ve boyda (ortalama ~7 m)
		var ms := lerpf(0.75, 1.15, r1) * scale_k * 0.85
		var xf := Transform3D(Basis(Vector3.UP, r2 * TAU) * Basis.from_scale(Vector3(ms, ms, ms)), p)
		for pt: Dictionary in BuildingKit.tree_parts(int(r2 * 977.0) % BuildingKit.TREE_COUNT):
			_inst(pt.mesh, xf * (pt.xf as Transform3D))
		return
	_inst(_trunk_mesh, Transform3D(Basis.IDENTITY, p + Vector3(0, 1.5, 0)))
	var s := lerpf(0.8, 1.25, r1) * scale_k
	var leaf := Color(0.18, 0.4, 0.16).lerp(Color(0.32, 0.48, 0.14), r2)
	_inst(_leaf_mesh, Transform3D(Basis.from_scale(Vector3(s, s, s)), p + Vector3(0, 4.2, 0)), leaf)


## Blok köşesindeki sokak lambası. out: kavşağa (bloktan dışarı) bakan yön.
## Merkez, Liman ve Sanayi'de kollu modern lamba (kol kavşağa uzanır), Çarşı ve Yeşiltepe'de fenerli klasik lamba.
func _make_lamp(p: Vector3, body: StaticBody3D, dist: int, out: Vector3) -> void:
	if _kit_on:
		var classic := dist == CARSI or dist == BAHCE
		_kit("lamba_klasik" if classic else "lamba_modern", p, atan2(out.x, out.z), Vector3.ONE, Color.WHITE, Color.WHITE, 400.0)
		_col_cyl(body, p, 0.17 if classic else 0.15, 5.0 if classic else 7.2)
		lamp_positions.append(p + (Vector3(0, 4.45, 0) if classic else out * 1.7 + Vector3(0, 7.1, 0)))
		return
	_col_cyl(body, p, 0.15, 6.0)
	_inst(_pole_mesh, Transform3D(Basis.IDENTITY, p + Vector3(0, 3.0, 0)))
	_inst(_lamp_mesh, Transform3D(Basis.IDENTITY, p + Vector3(0, 6.0, 0)))
	lamp_positions.append(p + Vector3(0, 5.7, 0))


func _bench(p: Vector3, yaw: float) -> void:
	if _kit_on:  # Blender bankı; oturan, çemberin ortasına (fıskiye, gölet, kule) bakar
		_kit("bank", p, yaw + PI, Vector3.ONE, Color.WHITE, Color.WHITE, 260.0)
		return
	_box(p + Vector3(0, 0.45, 0), Vector3(1.8, 0.12, 0.5), Color(0.45, 0.3, 0.18), null, yaw, 260.0)
	_box(p + Vector3(0, 0.22, 0), Vector3(1.6, 0.44, 0.12), Color(0.2, 0.2, 0.22), null, yaw, 260.0)


# ---------------------------------------------------------------- Merkez

func _merkez(b: Vector2i, g: Vector3, inner: float, body: StaticBody3D) -> void:
	if b == TOWER_BLOCK:
		_tower(g, inner, body)
		return
	if b == PLAZA_BLOCK:
		_plaza(b, g, inner, body)
		return
	var d := (Vector2(b) + Vector2(0.5, 0.5) - DOWNTOWN).length() / 6.5
	var dt := clampf(1.0 - d, 0.0, 1.0)
	if rng.randf() < 0.08 and dt < 0.7:
		_park(b, g, inner, body)
		return
	if rng.randf() < 0.3:
		_office(body, g, inner - rng.randf_range(2.0, 8.0), dt)
	else:
		var half := inner * 0.5
		for a in [-1, 1]:
			for c in [-1, 1]:
				_office(body, g + Vector3(a * half * 0.5, 0.0, c * half * 0.5), half - rng.randf_range(1.5, 5.0), dt)


func _office(body: StaticBody3D, c: Vector3, footprint: float, downtown: float) -> void:
	var h := lerpf(9.0, 66.0, downtown * downtown) * rng.randf_range(0.55, 1.3)
	if rng.randf() < 0.06:
		h *= 1.8
	h = maxf(h, 6.0)
	var size := Vector3(footprint * rng.randf_range(0.8, 1.0), h, footprint * rng.randf_range(0.8, 1.0))
	var col := _pick(PALETTE)
	if _kit_on:
		_office_floors(body, c, size, col)
		return
	_building(body, c, size, col)
	if rng.randf() < 0.6:
		for k in rng.randi_range(1, 3):
			var bs := Vector3(rng.randf_range(1.5, 4.0), rng.randf_range(0.8, 2.5), rng.randf_range(1.5, 4.0))
			_box(c + Vector3(rng.randf_range(-size.x * 0.3, size.x * 0.3), h + bs.y * 0.5, rng.randf_range(-size.z * 0.3, size.z * 0.3)), bs, Color(0.35, 0.36, 0.38), null, 0.0, 700.0)


## Ofisin sokağa bakan yönü: dörtlü ofislerde bloğun dışına bakan iki yüzden biri, tek ofiste rastgele.
func _street_dir(c: Vector3) -> Vector3:
	var dirs := [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]
	var b := block_at(c)
	var off := c - Vector3((b.x + 0.5) * BLOCK, c.y, (b.y + 0.5) * BLOCK)
	var n: Vector3 = dirs[rng.randi() % 4]
	if off.length() > 1.0:
		n = Vector3(signf(off.x), 0, 0) if rng.randf() < 0.5 else Vector3(0, 0, signf(off.z))
	return n


## Kat kat Blender ofisi: lobi (girişi sokağa), 3.6 m'lik katlar, tepe. 55 m'yi aşanlarda üst kısım
## %72 tabana geri çekilir ve kademede bir tepe daha olur. Boy kat sayısına yuvarlanır.
func _office_floors(body: StaticBody3D, c: Vector3, size: Vector3, col: Color) -> void:
	var st: String = BuildingKit.OFFICE_STYLES[rng.randi() % 3]
	if size.y > 45.0 and rng.randf() < 0.6:
		st = "A"
	var n := maxi(1, roundi((size.y - BuildingKit.OFFICE_LOBBY) / BuildingKit.OFFICE_FLOOR))
	var h := BuildingKit.OFFICE_LOBBY + n * BuildingKit.OFFICE_FLOOR
	var w := 20 if maxf(size.x, size.z) < 30.0 else 40
	var dir := _street_dir(c)
	var yaw := atan2(dir.x, dir.z)
	var lx := size.x if absf(dir.x) < 0.5 else size.z  # modelin yerel x'i (cephe) dünyada hangi eksen
	var lz := size.z if absf(dir.x) < 0.5 else size.x
	var sc := Vector3(lx / w, 1.0, lz / w)
	var far := 0.0  # tek görünürlük grubu: aynı parça iki ayrı MultiMesh'e bölünmesin (daha az çizim çağrısı)
	var pre := "of%s_" % st
	var suf := "_%d" % w
	_kit(pre + "lobi" + suf, c, yaw, sc, col, col, far, true)
	var setback := n if h <= 55.0 else int(n * 0.6)
	for k in n:
		var y := BuildingKit.OFFICE_LOBBY + k * BuildingKit.OFFICE_FLOOR
		if k == setback:
			_kit(pre + "tepe" + suf, c + Vector3.UP * y, yaw, sc, col, col.darkened(0.3), far, true)
		var s2 := sc if k < setback else sc * Vector3(0.72, 1.0, 0.72)
		_kit(pre + "kat" + suf, c + Vector3.UP * y, yaw, s2, col, col, far, true)
	var top_sc := sc if setback >= n else sc * Vector3(0.72, 1.0, 0.72)
	_kit(pre + "tepe" + suf, c + Vector3.UP * h, yaw, top_sc, col, col.darkened(0.3), far, true)
	var low_h := BuildingKit.OFFICE_LOBBY + setback * BuildingKit.OFFICE_FLOOR
	_col_box(body, c + Vector3.UP * low_h * 0.5, Vector3(size.x, low_h, size.z))
	if setback < n:
		_col_box(body, c + Vector3.UP * (low_h + h) * 0.5, Vector3(size.x * 0.72, h - low_h, size.z * 0.72))
	_foot(c, size.x, size.z, col.darkened(0.35))


func _tower(g: Vector3, inner: float, body: StaticBody3D) -> void:
	if _kit_on:  # 7 m'lik geniş lobi, 39 kat cam giydirme (24 m), kule tepesi ve anteni
		var pc := Color(0.32, 0.34, 0.38)
		var tc := Color(0.28, 0.4, 0.55)
		_kit("ofA_lobi_40", g, 0.0, Vector3((inner - 2.0) / 40.0, 7.0 / BuildingKit.OFFICE_LOBBY, (inner - 2.0) / 40.0), pc, pc, 0.0, true)
		_kit("ofA_tepe_40", g + Vector3.UP * 7.0, 0.0, Vector3((inner - 2.0) / 40.0, 1.0, (inner - 2.0) / 40.0), pc, pc.darkened(0.3), 0.0, true)
		var fs := 140.0 / 39.0 / BuildingKit.OFFICE_FLOOR
		for k in 39:
			_kit("ofA_kat_20", g + Vector3.UP * (7.0 + k * 140.0 / 39.0), 0.0, Vector3(1.2, fs, 1.2), tc, tc, 0.0, true)
		_kit("kule_tepe", g + Vector3.UP * 147.0, 0.0, Vector3.ONE, tc, tc, 0.0, true)
		_solid(body, g, Vector3(inner - 2.0, 7.0, inner - 2.0), pc)
		_col_box(body, g + Vector3.UP * 77.0, Vector3(24.0, 140.0, 24.0))
		_col_box(body, g + Vector3.UP * 153.0, Vector3(16.0, 12.0, 16.0))
	else:
		_building(body, g, Vector3(inner - 2.0, 7.0, inner - 2.0), Color(0.32, 0.34, 0.38))
		_building(body, g + Vector3.UP * 7.0, Vector3(24.0, 140.0, 24.0), Color(0.28, 0.4, 0.55))
		_building(body, g + Vector3.UP * 147.0, Vector3(16.0, 12.0, 16.0), Color(0.3, 0.42, 0.56))
		_cyl(g + Vector3.UP * 159.0, 0.5, 28.0, Color(0.7, 0.7, 0.72), null, 0.0)
	_inst(_glow_mesh, Transform3D(Basis.IDENTITY, g + Vector3.UP * 187.5), Color.WHITE, 0.0)
	_inst(_glow_mesh, Transform3D(Basis.from_scale(Vector3(0.7, 0.7, 0.7)), g + Vector3(8.2, 159.0, 8.2)), Color.WHITE, 0.0)
	_inst(_glow_mesh, Transform3D(Basis.from_scale(Vector3(0.7, 0.7, 0.7)), g + Vector3(-8.2, 159.0, -8.2)), Color.WHITE, 0.0)
	landmarks.append([g, "Kule"])
	photo_spots.append([g + Vector3.UP * 120.0, "Kule", 40.0, 330.0])


func _plaza(b: Vector2i, g: Vector3, inner: float, body: StaticBody3D) -> void:
	_box(g + Vector3(0, 0.03, 0), Vector3(inner, 0.06, inner), Color(0.7, 0.66, 0.58), null, 0.0, 0.0)
	if _kit_on:
		_kit("meydan_havuz", g, 0.0, Vector3.ONE, Color.WHITE, Color.WHITE, 500.0)
		_col_cyl(body, g, 7.6, 0.8)
	else:
		_cyl(g, 7.5, 0.8, Color(0.62, 0.6, 0.56), body)
	var wt := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 7.0
	wm.bottom_radius = 7.0
	wm.height = 0.1
	wm.material = _water_mat
	wt.mesh = wm
	wt.position = g + Vector3.UP * 0.72
	add_child(wt)
	if not _kit_on:
		_cyl(g, 0.9, 3.4, Color(0.66, 0.64, 0.6))
		_cyl(g + Vector3.UP * 3.4, 2.2, 0.4, Color(0.66, 0.64, 0.6))
	_spray(g + Vector3.UP * 3.8)
	for k in 8:
		var a := k * TAU / 8.0
		_tree(g + Vector3(cos(a), 0, sin(a)) * 18.0, body, 0.9)
		_bench(g + Vector3(cos(a + 0.39), 0, sin(a + 0.39)) * 12.5, -a - 0.39 + PI * 0.5)
	map_rects.append([Rect2(g.x - inner * 0.5, g.z - inner * 0.5, inner, inner), Color(0.66, 0.62, 0.55)])
	map_water.append(Rect2(g.x - 7.0, g.z - 7.0, 14.0, 14.0))
	landmarks.append([g, "Meydan"])
	photo_spots.append([g + Vector3.UP * 2.5, "Meydan havuzu", 10.0, 120.0])


func _spray(p: Vector3) -> void:
	var ps := CPUParticles3D.new()
	ps.position = p
	ps.amount = 40
	ps.lifetime = 1.4
	ps.direction = Vector3.UP
	ps.spread = 14.0
	ps.initial_velocity_min = 4.5
	ps.initial_velocity_max = 5.5
	ps.gravity = Vector3(0, -9.8, 0)
	ps.scale_amount_min = 0.25
	ps.scale_amount_max = 0.45
	var qm := QuadMesh.new()
	qm.size = Vector2(0.5, 0.5)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.85, 0.92, 1.0, 0.7)
	m.albedo_texture = _puff_tex
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.material = m
	ps.mesh = qm
	ps.visibility_range_end = 220.0
	add_child(ps)


# ---------------------------------------------------------------- Eski Çarşı

func _carsi(b: Vector2i, g: Vector3, inner: float, body: StaticBody3D) -> void:
	if b == CLOCK_BLOCK:
		_clock_square(g, inner, body)
		return
	var depth := rng.randf_range(9.0, 12.0)
	for side in 4:
		_row(g, inner, depth, side, body, true)
	if rng.randf() < 0.6:
		_tree(g, body, 1.1)


## Bloğun bir kenarı boyunca bitişik nizam dar binalar (çatı + bazen tenteli tezgâh).
func _row(g: Vector3, inner: float, depth: float, side: int, body: StaticBody3D, stalls: bool) -> void:
	var length := inner if side < 2 else inner - depth * 2.0
	var half := length * 0.5
	var t := -half
	while t < half - 0.5:
		var w := rng.randf_range(6.0, 10.0)
		if half - t - w < 4.0:
			w = half - t
		var a := t + w * 0.5
		var h := rng.randf_range(6.5, 13.0)
		var kit_name := ""
		if _kit_on:
			kit_name = BuildingKit.ROWS[rng.randi() % BuildingKit.ROWS.size()]
			h = BuildingKit.size(kit_name).y
		var off := inner * 0.5 - depth * 0.5
		var pos: Vector3
		var size: Vector3
		var out: Vector3  # cepheden yola doğru
		if side == 0:
			pos = g + Vector3(a, 0, -off)
			size = Vector3(w - 0.12, h, depth)
			out = Vector3(0, 0, -1)
		elif side == 1:
			pos = g + Vector3(a, 0, off)
			size = Vector3(w - 0.12, h, depth)
			out = Vector3(0, 0, 1)
		elif side == 2:
			pos = g + Vector3(-off, 0, a)
			size = Vector3(depth, h, w - 0.12)
			out = Vector3(-1, 0, 0)
		else:
			pos = g + Vector3(off, 0, a)
			size = Vector3(depth, h, w - 0.12)
			out = Vector3(1, 0, 0)
		var along_x := side < 2
		if kit_name != "":
			var col := _pick(pal_row)
			var ks := BuildingKit.size(kit_name)
			_solid(body, pos, size, col)
			_kit(kit_name, pos, atan2(out.x, out.z), Vector3((w - 0.12) / ks.x, 1.0, depth / ks.z), col, _pick(pal_tile), 650.0)
		else:
			_building(body, pos, size, _pick(pal_row), 650.0)
			var roof_h := rng.randf_range(2.0, 3.2)
			var rs := Vector3(depth + 0.7, roof_h, w + 0.2)
			_prism(pos + Vector3.UP * h, rs, _pick(pal_tile), PI * 0.5 if along_x else 0.0)
		if stalls and rng.randf() < 0.35 and w > 6.5 and kit_name != "cs_8":  # kafenin kendi tentesi var
			_stall(pos + out * (depth * 0.5), out, w * 0.72, body)
		t += w


func _stall(facade: Vector3, out: Vector3, w: float, body: StaticBody3D) -> void:
	var yaw := atan2(out.x, out.z)  # yerel z ekseni yola bakar
	var c := facade + out * 0.65
	if _kit_on:  # Blender tezgâhı: kasalarda meyve-sebze, çizgili tente (rengi AWNINGS'ten)
		_kit("carsi_tezgah", facade, yaw, Vector3(w / BuildingKit.size("carsi_tezgah").x, 1.0, 1.0), Color.WHITE, _pick(AWNINGS), 300.0)
		_col_box(body, c + Vector3.UP * 0.5, Vector3(w, 1.0, 1.2), yaw)
		return
	_box(c + Vector3.UP * 0.5, Vector3(w, 1.0, 1.2), Color(0.42, 0.28, 0.16), body, yaw, 300.0)
	var ac := _pick(AWNINGS)
	var aw := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -0.25)
	_inst(_box_mesh, Transform3D(aw * Basis.from_scale(Vector3(w + 0.3, 0.08, 2.0)), facade + out * 0.9 + Vector3.UP * 2.5), ac, 300.0)
	for k in int(w / 0.9):
		var x := -w * 0.5 + 0.45 + k * 0.9
		var side := Basis(Vector3.UP, yaw) * Vector3(x, 0, 0)
		_box(c + side + Vector3.UP * 1.15, Vector3(0.7, 0.3, 0.8), _pick([Color(0.85, 0.3, 0.15), Color(0.95, 0.75, 0.2), Color(0.3, 0.6, 0.2), Color(0.6, 0.15, 0.3), Color(0.9, 0.55, 0.2)]), null, yaw, 200.0)


func _clock_square(g: Vector3, inner: float, body: StaticBody3D) -> void:
	_box(g + Vector3(0, 0.03, 0), Vector3(inner, 0.06, inner), Color(0.68, 0.6, 0.5), null, 0.0, 0.0)
	var depth := 10.0
	_row(g, inner, depth, 0, body, true)
	_row(g, inner, depth, 2, body, true)
	var tc := g + Vector3(5.0, 0, 5.0)
	var stone := Color(0.78, 0.7, 0.56)
	if _kit_on:  # Blender saat kulesi: saat yüzleri, şerefe, kemerli köşk, kurşun külah
		_kit("saat_kulesi", tc, 0.0, Vector3.ONE, stone, Color(0.42, 0.47, 0.5), 0.0)
		_col_box(body, tc + Vector3.UP * 1.0, Vector3(7.0, 2.0, 7.0))
		_col_box(body, tc + Vector3.UP * 13.0, Vector3(5.0, 22.0, 5.0))
	else:
		_clock_tower_box(tc, stone, body)
	for k in 4:
		var a := k * TAU / 4.0 + 0.4
		_bench(tc + Vector3(cos(a), 0, sin(a)) * 7.5, -a + PI * 0.5)
	_tree(g + Vector3(14.0, 0, -6.0), body)
	_tree(g + Vector3(-6.0, 0, 15.0), body)
	map_rects.append([Rect2(tc.x - 3.5, tc.z - 3.5, 7.0, 7.0), stone.darkened(0.2)])
	landmarks.append([tc, "Saat Kulesi"])
	photo_spots.append([tc + Vector3.UP * 18.0, "Saat Kulesi", 6.0, 170.0])


## Blender modelleri yoksa kutulardan saat kulesi.
func _clock_tower_box(tc: Vector3, stone: Color, body: StaticBody3D) -> void:
	_box(tc + Vector3.UP * 1.0, Vector3(7.0, 2.0, 7.0), stone.darkened(0.15), body, 0.0, 0.0)
	_box(tc + Vector3.UP * 13.0, Vector3(5.0, 22.0, 5.0), stone, body, 0.0, 0.0)
	_box(tc + Vector3.UP * 24.6, Vector3(5.8, 1.2, 5.8), stone.darkened(0.1), null, 0.0, 0.0)
	for k in 4:
		var dir := Vector3(sin(k * PI * 0.5), 0, cos(k * PI * 0.5))
		var fc := tc + Vector3.UP * 20.0 + dir * 2.55
		_box(fc, Vector3(3.0, 3.0, 0.12), Color(0.95, 0.93, 0.85), null, k * PI * 0.5, 0.0)
		_box(fc + dir * 0.08 + Vector3.UP * 0.55, Vector3(0.18, 1.2, 0.05), Color(0.1, 0.1, 0.1), null, k * PI * 0.5, 0.0)
		_box(fc + dir * 0.08 + (Basis(Vector3.UP, k * PI * 0.5) * Vector3(0.4, 0, 0)), Vector3(0.9, 0.16, 0.05), Color(0.1, 0.1, 0.1), null, k * PI * 0.5, 0.0)
	_inst(_pyramid_mesh, Transform3D(Basis(Vector3.UP, PI * 0.25) * Basis.from_scale(Vector3(6.6, 5.0, 6.6)), tc + Vector3.UP * 27.7), Color(0.3, 0.38, 0.4), 0.0)


# ---------------------------------------------------------------- Liman

func _liman(b: Vector2i, g: Vector3, inner: float, body: StaticBody3D) -> void:
	var crane := b.x == GRID - 1 and CRANE_ROWS.has(b.y)
	if crane:
		_crane(g, inner, body)
		_yard(g + Vector3(-inner * 0.25, 0, 0), inner * 0.48, inner, body)
		return
	if rng.randf() < 0.45:
		_warehouses(g, inner, body)
	else:
		_yard(g, inner, inner, body)


func _warehouses(g: Vector3, inner: float, body: StaticBody3D) -> void:
	var along_x := rng.randf() < 0.5
	var n := rng.randi_range(1, 2)
	var wdt := (inner - 4.0) / n
	for k in n:
		var o := -inner * 0.5 + 2.0 + wdt * (k + 0.5)
		var len := inner - rng.randf_range(2.0, 8.0)
		var h := rng.randf_range(9.0, 13.0)
		var d := wdt - 3.0
		var c := g + (Vector3(0, 0, o) if along_x else Vector3(o, 0, 0))
		var size := Vector3(len, h, d) if along_x else Vector3(d, h, len)
		var col := _pick(SHEDS)
		if _kit_on:  # kemer çatılı ambar modeli; uzun ekseni (x) ambarın boyuna, kepenkler uzun yüzlerde
			var ks := BuildingKit.size("liman_ambar")
			_kit("liman_ambar", c, 0.0 if along_x else PI * 0.5, Vector3(len / ks.x, h / ks.y, d / ks.z), col, col.darkened(0.25), 0.0)
			_solid(body, c, size, col)
			continue
		_box(c + Vector3.UP * h * 0.5, size, col, body, 0.0, 0.0)
		_prism(c + Vector3.UP * h, Vector3(d + 0.6, 2.2, len + 0.6), col.darkened(0.25), PI * 0.5 if along_x else 0.0, 700.0)
		_foot(c, size.x, size.z, col.darkened(0.3))
		# kepenkler
		for side in [-1, 1]:
			for q in 3:
				var u := (q - 1) * len * 0.3
				var face := Vector3(u, 2.6, side * (d * 0.5 + 0.03)) if along_x else Vector3(side * (d * 0.5 + 0.03), 2.6, u)
				var ds := Vector3(5.0, 5.2, 0.1) if along_x else Vector3(0.1, 5.2, 5.0)
				_box(c + face, ds, Color(0.3, 0.31, 0.33), null, 0.0, 400.0)


## Konteyner sahası: yığınlar arasında forklift koridorları.
func _yard(c: Vector3, w: float, d: float, body: StaticBody3D) -> void:
	var cols := maxi(int((w - 4.0) / 14.0), 1)
	var rows := int((d - 4.0) / 3.1)
	for ci in cols:
		for r in rows:
			if r % 5 == 4 or rng.randf() < 0.18:
				continue
			var x := c.x - (cols - 1) * 7.0 + ci * 14.0
			var z := c.z - d * 0.5 + 2.0 + 1.55 + r * 3.1
			var stack := rng.randi_range(1, 4)
			for k in stack:
				_container(Vector3(x, c.y + 1.3 + k * 2.6, z), 0.0, _pick(CONTAINERS))
			_col_box(body, Vector3(x, c.y + stack * 1.3, z), Vector3(12.2, stack * 2.6, 2.45))
			map_rects.append([Rect2(x - 6.1, z - 1.22, 12.2, 2.45), _pick(CONTAINERS).darkened(0.2)])


func _crane(g: Vector3, inner: float, body: StaticBody3D) -> void:
	var col := Color(0.9, 0.45, 0.1) if rng.randf() < 0.5 else Color(0.15, 0.35, 0.65)
	var x1 := g.x + inner * 0.5 - 16.0
	var x2 := g.x + inner * 0.5 - 2.0
	if not photo_spots.any(func(p: Array) -> bool: return p[1] == "Liman vinci"):
		photo_spots.append([Vector3((x1 + x2) * 0.5, g.y + 30.0, g.z), "Liman vinci", 14.0, 220.0])
	var z1 := g.z - 9.0
	var z2 := g.z + 9.0
	if _kit_on:  # rıhtım vinci modeli (bom x1 - 22'den denize, SEA_X + 52'ye uzanır)
		var mid := Vector3((x1 + x2) * 0.5, g.y, g.z)
		_kit("liman_vinc", mid, 0.0, Vector3.ONE, col, col, 0.0)
		for x in [x1, x2]:
			for z in [z1, z2]:
				_col_box(body, Vector3(x, g.y + 18.0, z), Vector3(1.4, 36.0, 1.4))
		map_rects.append([Rect2(mid.x - 29.0, g.z - 1.5, SEA_X + 52.0 - (mid.x - 29.0), 3.0), col.darkened(0.2)])
		return
	for x in [x1, x2]:
		for z in [z1, z2]:
			_box(Vector3(x, g.y + 18.0, z), Vector3(1.4, 36.0, 1.4), col, body, 0.0, 0.0)
	for x in [x1, x2]:
		_box(Vector3(x, g.y + 36.5, g.z), Vector3(1.6, 1.6, 20.0), col, null, 0.0, 0.0)
		_box(Vector3(x, g.y + 10.0, g.z), Vector3(1.0, 1.0, 18.0), col, null, 0.0, 0.0)
	for z in [z1, z2]:
		_box(Vector3((x1 + x2) * 0.5, g.y + 36.5, z), Vector3(15.0, 1.6, 1.6), col, null, 0.0, 0.0)
	var bx0 := x1 - 22.0
	var bx1 := SEA_X + 52.0
	_box(Vector3((bx0 + bx1) * 0.5, g.y + 39.0, g.z), Vector3(bx1 - bx0, 2.4, 3.0), col, null, 0.0, 0.0)
	_box(Vector3(x1 + 2.0, g.y + 41.5, g.z), Vector3(10.0, 3.6, 6.0), Color(0.9, 0.9, 0.88), null, 0.0, 0.0)
	_cyl(Vector3(x2 + 30.0, g.y + 26.0, g.z), 0.08, 12.0, Color(0.15, 0.15, 0.15), null, 0.0)
	_box(Vector3(x2 + 30.0, g.y + 25.5, g.z), Vector3(3.0, 1.0, 12.5), Color(0.25, 0.25, 0.27), null, 0.0, 0.0)
	map_rects.append([Rect2(bx0, g.z - 1.5, bx1 - bx0, 3.0), col.darkened(0.2)])


# ---------------------------------------------------------------- Sanayi

func _sanayi(_b: Vector2i, g: Vector3, inner: float, body: StaticBody3D) -> void:
	if _kit_on:
		_sanayi_kit(g, inner, body)
		return
	# çevre duvarı (bir kenarda kapı boşluğu)
	var gate := rng.randi() % 4
	var wall := Color(0.55, 0.53, 0.5)
	for side in 4:
		var horiz := side < 2
		var off := (inner * 0.5 - 0.2) * (-1.0 if side % 2 == 0 else 1.0)
		var segs := [[-inner * 0.5, -5.0], [5.0, inner * 0.5]] if side == gate else [[-inner * 0.5, inner * 0.5]]
		for sg in segs:
			var mid := (float(sg[0]) + float(sg[1])) * 0.5
			var ln := float(sg[1]) - float(sg[0])
			var pos := g + (Vector3(mid, 0.8, off) if horiz else Vector3(off, 0.8, mid))
			_box(pos, Vector3(ln, 1.6, 0.35) if horiz else Vector3(0.35, 1.6, ln), wall, body, 0.0, 400.0)
	# fabrika hali + testere dişi çatı
	var hw := inner * rng.randf_range(0.55, 0.7)
	var hd := inner * rng.randf_range(0.42, 0.55)
	var hc := g + Vector3(-inner * 0.5 + 2.0 + hw * 0.5, 0, -inner * 0.5 + 2.0 + hd * 0.5)
	if rng.randf() < 0.5:
		hc.z = g.z + inner * 0.5 - 2.0 - hd * 0.5
	var hh := rng.randf_range(9.0, 13.0)
	var hcol := _pick([Color(0.62, 0.62, 0.6), Color(0.4, 0.45, 0.52), Color(0.55, 0.5, 0.42), Color(0.68, 0.66, 0.6)])
	_box(hc + Vector3.UP * hh * 0.5, Vector3(hw, hh, hd), hcol, body, 0.0, 0.0)
	var teeth := maxi(int(hw / 7.0), 2)
	for k in teeth:
		var tx := hc.x - hw * 0.5 + (k + 0.5) * hw / teeth
		_prism(Vector3(tx, hc.y + hh, hc.z), Vector3(hw / teeth, 3.0, hd), hcol.darkened(0.3), 0.0, 700.0)
	_foot(hc, hw, hd, hcol.darkened(0.3))
	# kalan alan: bacalar ya da tanklar
	var free := Vector3(g.x + inner * 0.5 - 2.0 - (inner - hw - 4.0) * 0.5, g.y, g.z)
	var fw := inner - hw - 6.0
	if rng.randf() < 0.55:
		var cx := free.x
		var cz := g.z + rng.randf_range(-inner * 0.25, inner * 0.25)
		var h := rng.randf_range(32.0, 48.0)
		var r := 1.8
		var seg := h / 6.0
		for k in 6:
			_cyl(Vector3(cx, g.y + k * seg, cz), r - k * 0.06, seg, Color(0.85, 0.85, 0.83) if k % 2 == 0 else Color(0.75, 0.15, 0.12), body if k == 0 else null, 0.0)
		_col_cyl(body, Vector3(cx, g.y, cz), r, h)
		_smoke(Vector3(cx, g.y + h, cz))
		chimneys.append(Vector3(cx, g.y + h, cz))
		if not photo_spots.any(func(p: Array) -> bool: return p[1] == "Fabrika bacası"):
			photo_spots.append([Vector3(cx, g.y + h - 8.0, cz), "Fabrika bacası", 5.0, 200.0])
		map_rects.append([Rect2(cx - r, cz - r, r * 2.0, r * 2.0), Color(0.6, 0.2, 0.15)])
	for k in rng.randi_range(1, 3):
		var tr := minf(fw * 0.3, 5.5)
		if tr < 2.5:
			break
		var tz := g.z + (k - 1) * (tr * 2.0 + 2.0)
		var tc := Vector3(free.x + rng.randf_range(-1.0, 1.0), g.y, tz)
		if absf(tz - g.z) > inner * 0.5 - tr - 2.0:
			continue
		var th := rng.randf_range(7.0, 12.0)
		_cyl(tc, tr, th, Color(0.82, 0.83, 0.85), body, 700.0)
		_cyl(tc + Vector3.UP * th, tr * 0.9, 0.6, Color(0.6, 0.62, 0.65), null, 600.0)
		map_rects.append([Rect2(tc.x - tr, tc.z - tr, tr * 2.0, tr * 2.0), Color(0.68, 0.7, 0.72)])


## Sanayi bloğu Blender modelleriyle: çevre duvarı ve bekçi kulübeli giriş, fabrika hali, baca,
## tanklar, avluda palet ve variller. Hal batı kenarda, kuzey ya da güney köşededir; ön yüzü
## avluya bakar. Giriş halin değmediği iki kenardan birindedir (doğu ya da avlunun karşısı).
func _sanayi_kit(g: Vector3, inner: float, body: StaticBody3D) -> void:
	var hw := inner * rng.randf_range(0.55, 0.7)
	var hd := inner * rng.randf_range(0.42, 0.55)
	var north := rng.randf() < 0.5  # hal kuzeyde (z küçük) mi
	var hc := g + Vector3(-inner * 0.5 + 2.0 + hw * 0.5, 0, (-1.0 if north else 1.0) * (inner * 0.5 - 2.0 - hd * 0.5))
	var hh := rng.randf_range(9.0, 12.0)
	var hcol := _pick([Color(0.62, 0.62, 0.6), Color(0.45, 0.5, 0.56), Color(0.6, 0.55, 0.46), Color(0.7, 0.68, 0.62)])
	var rcol := _pick([Color(0.5, 0.3, 0.24), Color(0.42, 0.44, 0.46), Color(0.32, 0.38, 0.46)])
	var fab: String = BuildingKit.FACTORIES[rng.randi() % BuildingKit.FACTORIES.size()]
	var fs := BuildingKit.size(fab)
	var hyaw := 0.0 if north else PI  # +Z (ön) avluya
	var sc := Vector3(hw / fs.x, hh / fs.y, hd / fs.z)
	_kit(fab, hc, hyaw, sc, hcol, rcol, 0.0)
	_solid(body, hc, Vector3(hw, hh, hd), hcol)
	if fab == "fab_2":  # yükleme rampası (modelde x -1..13, ön yüzün 3 m önü, 1.1 m yüksek)
		var f := 1.0 if north else -1.0
		var rc := hc + Vector3(6.0 * sc.x * f, 0.55, (hd * 0.5 + 1.5) * f)
		_col_box(body, rc, Vector3(14.0 * sc.x, 1.1, 3.0))
	# çevre duvarı; giriş doğuda (3) ya da avlunun karşı kenarında (kuzeydeki hal -> güney 1)
	var gate := 3 if rng.randf() < 0.5 else (1 if north else 0)
	var wall := Color(0.55, 0.53, 0.5)
	for side in 4:
		var horiz := side < 2
		var off := (inner * 0.5 - 0.2) * (-1.0 if side % 2 == 0 else 1.0)
		var segs := [[-inner * 0.5, -5.0], [5.0, inner * 0.5]] if side == gate else [[-inner * 0.5, inner * 0.5]]
		for sg in segs:
			var mid := (float(sg[0]) + float(sg[1])) * 0.5
			var ln := float(sg[1]) - float(sg[0])
			var pos := g + (Vector3(mid, 0.8, off) if horiz else Vector3(off, 0.8, mid))
			_col_box(body, pos, Vector3(ln, 1.6, 0.35) if horiz else Vector3(0.35, 1.6, ln))
			# 4 m'lik prefabrik panellere bölünmüş duvar (tel tarafı dışarı, sokağa)
			var n := maxi(roundi(ln / 4.0), 1)
			var step := ln / n
			var wyaw := (0.0 if off > 0.0 else PI) if horiz else (PI * 0.5 if off > 0.0 else -PI * 0.5)
			for k in n:
				var a := float(sg[0]) + (k + 0.5) * step
				var wp := g + (Vector3(a, 0, off) if horiz else Vector3(off, 0, a))
				_kit("san_duvar", wp, wyaw, Vector3(step / 4.0, 1.0, 1.0), wall, wall, 400.0)

	var goff := inner * 0.5 - 0.2
	var gpos := g + (Vector3(goff, 0, 0) if gate == 3 else Vector3(0, 0, goff * (1.0 if gate == 1 else -1.0)))
	var gyaw := PI * 0.5 if gate == 3 else (0.0 if gate == 1 else PI)
	_kit("fab_kapi", gpos, gyaw, Vector3.ONE, wall, Color(0.35, 0.36, 0.38), 450.0)
	var gb := Basis(Vector3.UP, gyaw)
	for s in [-1.0, 1.0]:  # direkler
		_col_box(body, gpos + gb * Vector3(s * 5.45, 1.3, 0.0), Vector3(0.9, 2.6, 0.9), gyaw)
	_col_box(body, gpos + gb * Vector3(6.9, 1.4, -2.15), Vector3(2.6, 2.8, 2.5), gyaw)  # kulübe
	# baca
	var free := Vector3(g.x + inner * 0.5 - 2.0 - (inner - hw - 4.0) * 0.5, g.y, g.z)
	var fw := inner - hw - 6.0
	if rng.randf() < 0.55:
		var cx := free.x
		var cz := g.z + rng.randf_range(-inner * 0.25, inner * 0.25)
		var h := rng.randf_range(32.0, 48.0)
		var bs := BuildingKit.size("fab_baca")
		_kit("fab_baca", Vector3(cx, g.y, cz), rng.randf() * TAU, Vector3(1.0, h / bs.y, 1.0), wall, wall, 0.0)
		_col_box(body, Vector3(cx, g.y + 0.6, cz), Vector3(5.2, 1.2, 5.2))
		_col_cyl(body, Vector3(cx, g.y, cz), 1.8, h)
		var top := g.y + h + 0.6 * h / bs.y
		_smoke(Vector3(cx, top, cz))
		chimneys.append(Vector3(cx, top, cz))
		if not photo_spots.any(func(p: Array) -> bool: return p[1] == "Fabrika bacası"):
			photo_spots.append([Vector3(cx, top - 8.0, cz), "Fabrika bacası", 5.0, 200.0])
		map_rects.append([Rect2(cx - 1.8, cz - 1.8, 3.6, 3.6), Color(0.6, 0.2, 0.15)])
	# tanklar
	var ts := BuildingKit.size("fab_tank")
	for k in rng.randi_range(1, 3):
		var tr := minf(fw * 0.3, 5.5)
		if tr < 2.5:
			break
		var tz := g.z + (k - 1) * (tr * 2.0 + 2.0)
		var tc := Vector3(free.x + rng.randf_range(-1.0, 1.0), g.y, tz)
		if absf(tz - g.z) > inner * 0.5 - tr - 2.0:
			continue
		var th := rng.randf_range(7.0, 12.0)
		var tk := tr / 5.0
		_kit("fab_tank", tc, rng.randf() * TAU, Vector3(tk, th / 10.0, tk), wall, wall, 700.0)
		_col_cyl(body, tc, tr + 0.4 * tk, th)
		map_rects.append([Rect2(tc.x - tr, tc.z - tr, tr * 2.0, tr * 2.0), Color(0.68, 0.7, 0.72)])
	# avlu: karşı duvar boyunca palet ve variller (girişin önü boş kalır)
	var zw := g.z + (inner * 0.5 - 2.0) * (1.0 if north else -1.0)
	for k in rng.randi_range(2, 4):
		var px := hc.x + rng.randf_range(-hw * 0.45, hw * 0.45)
		if gate != 3 and absf(px - g.x) < 8.0:
			continue
		var prop: String = BuildingKit.YARD_PROPS[rng.randi() % BuildingKit.YARD_PROPS.size()]
		var ps := BuildingKit.size(prop)
		var pyaw := rng.randf_range(-0.3, 0.3) + (0.0 if north else PI)
		var pp := Vector3(px, g.y, zw)
		_kit(prop, pp, pyaw, Vector3.ONE, wall, wall, 300.0)
		_col_box(body, pp + Vector3.UP * ps.y * 0.5, Vector3(ps.x, ps.y, ps.z), pyaw)


func _smoke(p: Vector3) -> void:
	var ps := CPUParticles3D.new()
	ps.position = p
	ps.amount = 22
	ps.lifetime = 8.0
	ps.preprocess = 8.0
	ps.direction = Vector3.UP
	ps.spread = 8.0
	ps.initial_velocity_min = 2.0
	ps.initial_velocity_max = 3.0
	ps.gravity = Vector3(0.7, 0.15, 0.35)
	ps.scale_amount_min = 1.0
	ps.scale_amount_max = 1.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(1, 3.2))
	ps.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.55, 0.55, 0.55, 0.75))
	ramp.set_color(1, Color(0.7, 0.7, 0.7, 0.0))
	ps.color_ramp = ramp
	var qm := QuadMesh.new()
	qm.size = Vector2(4.0, 4.0)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff_tex
	m.roughness = 1.0
	qm.material = m
	ps.mesh = qm
	ps.visibility_range_end = 750.0
	add_child(ps)


# ---------------------------------------------------------------- Yeşiltepe

func _bahce(b: Vector2i, g: Vector3, inner: float, body: StaticBody3D) -> void:
	if b == POND_BLOCK:
		_pond(b, g, inner, body)
		return
	if rng.randf() < 0.15:
		_park(b, g, inner, body)
		return
	var nx := 2
	var nz := 2 if rng.randf() < 0.5 else 3
	var lx := inner / nx
	var lz := inner / nz
	for a in nx:
		for c in nz:
			var lc := g + Vector3(-inner * 0.5 + lx * (a + 0.5), 0, -inner * 0.5 + lz * (c + 0.5))
			_house(lc, lx, lz, Vector3(-1.0 if a == 0 else 1.0, 0, 0), body)


func _house(lc: Vector3, lx: float, lz: float, street: Vector3, body: StaticBody3D) -> void:
	_box(lc + Vector3(0, 0.04, 0), Vector3(lx - 0.4, 0.08, lz - 0.4), pal_lot, null, 0.0, 450.0)
	map_rects.append([Rect2(lc.x - lx * 0.5 + 0.2, lc.z - lz * 0.5 + 0.2, lx - 0.4, lz - 0.4), Color(0.33, 0.48, 0.3)])
	# çit (yol tarafında kapı boşluğu)
	var hedge := Color(0.16, 0.34, 0.14)
	var hx := lx * 0.5 - 0.5
	var hz := lz * 0.5 - 0.5
	if _kit_on:
		_garden_fence(lc, lx, lz, hx, hz, signf(street.x), body)
		_house_kit(lc, lx, lz, street, body)
	else:
		_hedge_box(lc, lx, lz, hx, hz, signf(street.x), hedge, body)
		_house_box(lc, lx, lz, street, body)
	for k in rng.randi_range(1, 2):
		var tp := lc + Vector3(street.x * (lx * 0.5 - 3.0), 0, (k * 2 - 1) * (lz * 0.5 - 3.0) * rng.randf_range(0.6, 1.0))
		_tree(tp, body, 0.8)


## Eski kutu çit (Blender modelleri yoksa).
func _hedge_box(lc: Vector3, lx: float, lz: float, hx: float, hz: float, gate_side: float, hedge: Color, body: StaticBody3D) -> void:
	_box(lc + Vector3(0, 0.5, -hz), Vector3(lx - 1.0, 1.0, 0.7), hedge, body, 0.0, 380.0)
	_box(lc + Vector3(0, 0.5, hz), Vector3(lx - 1.0, 1.0, 0.7), hedge, body, 0.0, 380.0)
	for sx in [-1.0, 1.0]:
		if sx == gate_side:
			var seg := (lz - 6.0) * 0.5
			_box(lc + Vector3(sx * hx, 0.5, -hz + seg * 0.5), Vector3(0.7, 1.0, seg), hedge, body, 0.0, 380.0)
			_box(lc + Vector3(sx * hx, 0.5, hz - seg * 0.5), Vector3(0.7, 1.0, seg), hedge, body, 0.0, 380.0)
		else:
			_box(lc + Vector3(sx * hx, 0.5, 0), Vector3(0.7, 1.0, lz - 1.0), hedge, body, 0.0, 380.0)


## Blender bahçe sınırı: çalı, ahşap çit ya da taş duvar (arsa başına biri); sokak tarafında
## fenerli direkli giriş. Çarpışma kutuları eski çitle aynı.
func _garden_fence(lc: Vector3, lx: float, lz: float, hx: float, hz: float, gate_side: float, body: StaticBody3D) -> void:
	var r := rng.randf()
	var kind: String = "cit_cali" if r < 0.5 else ("cit_ahsap" if r < 0.8 else "cit_tas")
	var col := Color(0.95, 0.95, 0.92) if rng.randf() < 0.7 else _pick(pal_wall)
	var runs: Array = []  # [a, b] uçları
	for sz in [-1.0, 1.0]:
		runs.append([lc + Vector3(-hx, 0, sz * hz), lc + Vector3(hx, 0, sz * hz)])
		_col_box(body, lc + Vector3(0, 0.5, sz * hz), Vector3(lx - 1.0, 1.0, 0.7))
	for sx in [-1.0, 1.0]:
		if sx == gate_side:
			runs.append([lc + Vector3(sx * hx, 0, -hz), lc + Vector3(sx * hx, 0, -2.5)])
			runs.append([lc + Vector3(sx * hx, 0, 2.5), lc + Vector3(sx * hx, 0, hz)])
			var seg := (lz - 6.0) * 0.5
			_col_box(body, lc + Vector3(sx * hx, 0.5, -hz + seg * 0.5), Vector3(0.7, 1.0, seg))
			_col_box(body, lc + Vector3(sx * hx, 0.5, hz - seg * 0.5), Vector3(0.7, 1.0, seg))
			_kit("bahce_giris", lc + Vector3(sx * hx, 0, 0), sx * PI * 0.5, Vector3.ONE, Color.WHITE, Color.WHITE, 380.0)
		else:
			runs.append([lc + Vector3(sx * hx, 0, -hz), lc + Vector3(sx * hx, 0, hz)])
			_col_box(body, lc + Vector3(sx * hx, 0.5, 0), Vector3(0.7, 1.0, lz - 1.0))
	for ab: Array in runs:
		var a: Vector3 = ab[0]
		var b: Vector3 = ab[1]
		var ln := a.distance_to(b)
		var n := maxi(1, roundi(ln / 4.0))
		var d := (b - a) / ln
		var yaw := atan2(-d.z, d.x)  # modelin x ekseni çit boyunca
		for k in n:
			_kit(kind, a + d * (ln * (k + 0.5) / n), yaw, Vector3(ln / n / 4.0, 1.0, 1.0), col, col, 380.0)


## Blender evi: önü sokağa (street, ±X) bakar; cephe dünya Z boyunca uzanır.
func _house_kit(lc: Vector3, lx: float, lz: float, street: Vector3, body: StaticBody3D) -> void:
	var nm: String = BuildingKit.HOUSES[rng.randi() % BuildingKit.HOUSES.size()]
	var ks := BuildingKit.size(nm)
	var fz := minf(lz - 5.0, ks.x * 1.1) * rng.randf_range(0.92, 1.0)   # cephe eni (dünya z)
	var fx := minf(lx * 0.45, ks.z * 1.1) * rng.randf_range(0.92, 1.0)  # derinlik (dünya x)
	var hc := lc + Vector3(-street.x * rng.randf_range(0.5, 2.0), 0, rng.randf_range(-0.8, 0.8))
	var col := _pick(pal_wall)
	_solid(body, hc, Vector3(fx, ks.y, fz), col)
	_kit(nm, hc, PI * 0.5 if street.x > 0.0 else -PI * 0.5, Vector3(fz / ks.x, 1.0, fx / ks.z), col, _pick(pal_roof), 600.0)


func _house_box(lc: Vector3, lx: float, lz: float, street: Vector3, body: StaticBody3D) -> void:
	var w := minf(lx, lz) * rng.randf_range(0.42, 0.55)
	var d := minf(lx, lz) * rng.randf_range(0.4, 0.5)
	var h := rng.randf_range(5.5, 8.0)
	var hc := lc + Vector3(-street.x * rng.randf_range(0.5, 2.5), 0, rng.randf_range(-1.5, 1.5))
	_building(body, hc, Vector3(w, h, d), _pick(pal_wall), 600.0)
	var ridge_x := rng.randf() < 0.5
	var rs := Vector3((d if ridge_x else w) + 1.0, rng.randf_range(2.2, 3.4), (w if ridge_x else d) + 1.0)
	_prism(hc + Vector3.UP * h, rs, _pick(pal_roof), PI * 0.5 if ridge_x else 0.0, 600.0)
	if rng.randf() < 0.4:
		_cyl(hc + Vector3(w * 0.25, h, d * 0.15), 0.45, 2.6, Color(0.45, 0.25, 0.2), null, 400.0)


func _pond(b: Vector2i, g: Vector3, inner: float, body: StaticBody3D) -> void:
	park_blocks.append(b)
	_box(g + Vector3(0, 0.05, 0), Vector3(inner, 0.1, inner), Color(0.22, 0.42, 0.18), null, 0.0, 0.0)
	if _kit_on:  # taş kenar, iskele, sazlık ve nilüferler; kenarda kameriye
		_kit("golet", g, 0.0, Vector3.ONE, Color.WHITE, Color.WHITE, 500.0)
		var ga := deg_to_rad(15.0)
		var gp := g + Vector3(cos(ga), 0, sin(ga)) * 20.5
		_kit("kameriye", gp, PI - ga, Vector3.ONE, Color(0.95, 0.94, 0.9), _pick(pal_roof), 450.0)
		_col_cyl(body, gp, 2.7, 2.7)
	else:
		_cyl(g, 15.5, 0.2, Color(0.55, 0.52, 0.48))
	var wt := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 14.5
	wm.bottom_radius = 14.5
	wm.height = 0.1
	wm.radial_segments = 32
	wm.material = _water_mat
	wt.mesh = wm
	wt.position = g + Vector3.UP * 0.18
	add_child(wt)
	map_water.append(Rect2(g.x - 14.5, g.z - 14.5, 29.0, 29.0))
	for k in 12:
		var a := k * TAU / 12.0 + rng.randf_range(-0.1, 0.1)
		_tree(g + Vector3(cos(a), 0, sin(a)) * rng.randf_range(19.0, 22.0), body)
	for k in 4:
		var a := k * TAU / 4.0 + 0.4
		_bench(g + Vector3(cos(a), 0, sin(a)) * 17.0, -a + PI * 0.5)
	landmarks.append([g, "Gölet"])
	photo_spots.append([g + Vector3.UP * 0.5, "Gölet", 16.0, 120.0])


# ---------------------------------------------------------------- gece ışıkları

func set_lamp_glow(night: float) -> void:
	lamp_mat.emission_energy_multiplier = lerpf(0.3, 7.0, night)


# ---------------------------------------------------------------- yol ağı

func node_pos(n: Vector2i) -> Vector3:
	return Vector3(n.x * BLOCK, 0.0, n.y * BLOCK)


## Nokta yol ağının hangi parçasına yakın (NETS dizini)?
func net_of(p: Vector3) -> int:
	if p.x < MID_SEA:
		return 0
	var best := 1
	var bd := INF
	for k in [1, 3, 2]:  # eşitlikte şehirler yoldan önce gelir
		var r: Rect2i = NETS[k]
		var dx := maxf(maxf(r.position.x * BLOCK - p.x, p.x - r.end.x * BLOCK), 0.0)
		var dz := maxf(maxf(r.position.y * BLOCK - p.z, p.z - r.end.y * BLOCK), 0.0)
		if dx * dx + dz * dz < bd:
			bd = dx * dx + dz * dz
			best = k
	return best


func is_valid_node(n: Vector2i) -> bool:
	for r: Rect2i in NETS:
		if n.x >= r.position.x and n.y >= r.position.y and n.x <= r.end.x and n.y <= r.end.y:
			return true
	return false


## İki kavşak arası Poyraz Yolu'nda mı (hızlı gidilen düz yol)?
static func on_highway(a: Vector2i, b: Vector2i) -> bool:
	return a.y == GATE_W.y and b.y == GATE_W.y and mini(a.x, b.x) >= GATE_W.x and maxi(a.x, b.x) <= GATE_E.x


func neighbors(n: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var m: Vector2i = n + d
		if is_valid_node(m):
			out.append(m)
	return out


func nearest_node(p: Vector3) -> Vector2i:
	var r: Rect2i = NETS[net_of(p)]
	return Vector2i(clampi(roundi(p.x / BLOCK), r.position.x, r.end.x), clampi(roundi(p.z / BLOCK), r.position.y, r.end.y))


## a'dan b'ye giderken sıradaki kavşak (önce uzak olan eksen; Mercan - Karçam arası Poyraz Yolu'ndan).
func step_toward(a: Vector2i, b: Vector2i) -> Vector2i:
	var t := b
	if a.x >= 30 and b.x >= 30:
		if a.x > GATE_W.x and a.x < GATE_E.x:
			return a + Vector2i(signi(b.x - a.x), 0)
		if a.x <= GATE_W.x and b.x > GATE_W.x:
			t = GATE_W if a != GATE_W else GATE_W + Vector2i(1, 0)
		elif a.x >= GATE_E.x and b.x < GATE_E.x:
			t = GATE_E if a != GATE_E else GATE_E - Vector2i(1, 0)
	var d := t - a
	if absi(d.x) >= absi(d.y):
		return a + Vector2i(signi(d.x), 0)
	return a + Vector2i(0, signi(d.y))


func manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## Noktanın üzerinde (veya en yakınında) olduğu yol parçasının iki uç kavşağı.
func segment_ends(p: Vector3) -> Array[Vector2i]:
	var fx := p.x / BLOCK
	var fz := p.z / BLOCK
	var rx := roundi(fx)
	var rz := roundi(fz)
	var dz := absf(p.z - rz * BLOCK)
	var dx := absf(p.x - rx * BLOCK)
	var out: Array[Vector2i] = []
	var r: Rect2i = NETS[net_of(p)]
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := r.end.y
	if dz <= dx or z0 == z1:
		var row := clampi(rz, z0, z1)
		out.append(Vector2i(clampi(floori(fx), x0, x1), row))
		out.append(Vector2i(clampi(ceili(fx), x0, x1), row))
	else:
		var colm := clampi(rx, x0, x1)
		out.append(Vector2i(colm, clampi(floori(fz), z0, z1)))
		out.append(Vector2i(colm, clampi(ceili(fz), z0, z1)))
	return out


## a -> b yönünde sağ şeritte, a'dan `along` metre ilerideki nokta.
func lane_point(a: Vector2i, b: Vector2i, along: float) -> Vector3:
	var pa := node_pos(a)
	var dir := (node_pos(b) - pa).normalized()
	var right := dir.cross(Vector3.UP)
	return pa + dir * along + right * LANE


## a -> b yolunun sağ kaldırımında, kaldırım kenarından 0.6 m içeride duran tabelanın yeri:
## +Z yola bakar (Blender tabela modellerinin biçimi), kök kaldırım üstünde.
func curb_sign_xf(a: Vector2i, b: Vector2i, along: float) -> Transform3D:
	var pa := node_pos(a)
	var dir := (node_pos(b) - pa).normalized()
	var right := dir.cross(Vector3.UP)
	var p := pa + dir * along + right * (ROAD_W * 0.5 + 0.6) + Vector3.UP * CURB_H
	return Transform3D(Basis(Vector3.UP, atan2(-right.x, -right.z)), p)


## Noktayı en yakın yol çizgisinin üzerine taşır (diğer koordinat korunur, şehir içine sıkıştırılır).
func road_projection(p: Vector3) -> Vector3:
	var n: Rect2i = NETS[net_of(p)]
	var x := clampf(p.x, n.position.x * BLOCK, n.end.x * BLOCK)
	var z := clampf(p.z, n.position.y * BLOCK, n.end.y * BLOCK)
	var rx := clampf(roundf(x / BLOCK), n.position.x, n.end.x) * BLOCK
	var rz := clampf(roundf(z / BLOCK), n.position.y, n.end.y) * BLOCK
	if absf(z - rz) <= absf(x - rx) or n.size.y == 0:
		return Vector3(x, 0.0, rz)
	return Vector3(rx, 0.0, z)


## Nokta bir bloğun içindeyse (bina ya da duvar içinde kalabilir) en yakın yola taşır.
## sidewalk: yaya için kaldırıma, değilse araç için sağ şeride yakın bir yere.
func safe_point(p: Vector3, sidewalk := false) -> Vector3:
	# kaldırımın bina tarafındaki 1.4 m'de çarşı tezgâhları durabilir; yaya noktası oraya düşmesin
	var lim := ROAD_W * 0.5 + (SIDEWALK - 1.4 if sidewalk else 0.0)
	var rx := roundf(p.x / BLOCK) * BLOCK
	var rz := roundf(p.z / BLOCK) * BLOCK
	if absf(p.x - rx) <= lim or absf(p.z - rz) <= lim:
		if p.x < MID_SEA or road_projection(p).distance_to(Vector3(p.x, 0.0, p.z)) <= lim + 1.0:
			return p
	var r := road_projection(p)
	var side := (p - r)
	side.y = 0.0
	var off := (ROAD_W * 0.5 + 2.0) if sidewalk else LANE
	return r + side.normalized() * off + Vector3.UP * (CURB_H if sidewalk else 0.0)


## GPS rotası: kavşaklar üzerinden, en az dönüşle giden kısa yol (ızgarada L biçimli).
func gps_route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var na := net_of(from)
	var nb := net_of(to)
	if na == nb or na == 0 or nb == 0:
		return _net_route(from, to)
	# Mercan (1) - Poyraz Yolu (2) - Karçam (3): uçlardaki kavşaklardan geçer
	var via: Array[Vector3] = []
	if mini(na, nb) == 1:
		via.append(node_pos(GATE_W))
	if maxi(na, nb) == 3:
		via.append(node_pos(GATE_E))
	if na > nb:
		via.reverse()
	var out := PackedVector3Array([from])
	var at := from
	for v: Vector3 in via + [to]:
		var leg := _net_route(at, v) if v == to or at == from else PackedVector3Array([at, v])
		for k in range(1, leg.size()):
			out.append(leg[k])
		at = v
	return out


func _net_route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := road_projection(from)
	var b := road_projection(to)
	var pts := PackedVector3Array([from])
	var sa := segment_ends(a)
	var sb := segment_ends(b)
	if (sa[0] == sb[0] and sa[1] == sb[1]) or (sa[0] == sb[1] and sa[1] == sb[0]):
		pts.append(b)
		pts.append(to)
		return pts
	var best := INF
	var bn: Array[Vector2i] = [sa[0], sb[0]]
	for na in sa:
		for nb in sb:
			var cost := a.distance_to(node_pos(na)) + manhattan(na, nb) * BLOCK + node_pos(nb).distance_to(b)
			if cost < best:
				best = cost
				bn = [na, nb]
	var na2: Vector2i = bn[0]
	var nb2: Vector2i = bn[1]
	var on_x := sa[0].y == sa[1].y  # mevcut yol x ekseni boyunca
	var corner := Vector2i(nb2.x, na2.y) if on_x else Vector2i(na2.x, nb2.y)
	for q in [a, node_pos(na2), node_pos(corner), node_pos(nb2), b, to]:
		var v: Vector3 = q
		if pts[pts.size() - 1].distance_to(v) > 0.5:
			pts.append(v)
	return pts


## Merkezden min_d..max_d uzaklıkta, başka araçlara yakın olmayan bir şerit noktası bulur.
func random_spawn(center: Vector3, min_d: float, max_d: float, avoid: Array) -> Dictionary:
	var cn := nearest_node(center)
	var r := ceili(max_d / BLOCK) + 1
	var land := center.x > MID_SEA
	for attempt in (200 if land else 40):
		var a := cn + Vector2i(rng.randi_range(-r, r), rng.randi_range(-r, r))
		if not land:
			a = a.clamp(Vector2i.ZERO, Vector2i(GRID, GRID))
		elif not is_valid_node(a):
			continue
		var nb := neighbors(a)
		var b: Vector2i = nb[rng.randi() % nb.size()]
		var p := lane_point(a, b, rng.randf_range(15.0, BLOCK - 15.0))
		var d := p.distance_to(center)
		if d < min_d or d > max_d:
			continue
		var ok := true
		for v in avoid:
			if v is Node3D and (v as Node3D).global_position.distance_to(p) < 10.0:
				ok = false
				break
		if not ok:
			continue
		return {"pos": p, "from": a, "to": b, "dir": (node_pos(b) - node_pos(a)).normalized()}
	return {}
