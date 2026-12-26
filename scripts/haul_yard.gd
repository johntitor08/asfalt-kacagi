class_name HaulYard
extends Node3D
## Ağır Yük'ün garı ve depoları (sabit yapı): şehir sınırının hemen dışında, duvardaki açıklıktan girilen çitli
## avlular. Dip duvarda peronlar (dorseler arkasını dayar), sağ yanda içinden geçilen kolay park şeridi.
## Yerel eksen: başlangıç sınır duvarındaki kapı, +Z avlunun içi. Şehrin rastgele sayı üretecini KULLANMAZ;
## harita izleri parmak izinden sonra eklenir (City.generate).

const S := City.GRID * City.BLOCK
const EDGE := City.ROAD_W * 0.5 + 1.0     # sınır duvarının yol ortasına uzaklığı
const GAP := 8.0                          # duvardaki açıklığın yarısı
const HW := 36.0                          # avlunun yarı eni
const DOCK_Z := 46.0                      # peron duvarı
const DEPTH := 57.0
const BAY_Z := DOCK_Z - 0.55 - Dorse.LEN * 0.5   # perona dayanmış dorsenin ortası
const DOCK_X := 10.0                      # teslim peronu
const LANE := Vector3(25.0, 0.0, 31.0)    # kolay park şeridinin ortası (Z boyunca)
const LANE_SLACK := 5.5                   # şeritte boyuna tolerans
const TRUCK_AT := Vector3(-30.0, 0.0, 22.0)
const PICKS := [[-30.0, -22.0, -14.0, -6.0, 2.0], [-22.0], [-22.0], [-22.0]]
const LIST := [
	{"ad": "Tır Garı", "tabela": "TIR GARI", "p": Vector3(8.5 * City.BLOCK, 0, S + EDGE), "yaw": 0.0, "renk": Color(0.93, 0.5, 0.12)},
	{"ad": "Kuzey Deposu", "tabela": "KUZEY DEPOSU", "p": Vector3(4.5 * City.BLOCK, 0, -EDGE), "yaw": PI, "renk": Color(0.16, 0.56, 0.56)},
	{"ad": "Liman Antreposu", "tabela": "LİMAN ANTREPOSU", "p": Vector3(14.5 * City.BLOCK, 0, -EDGE), "yaw": PI, "renk": Color(0.2, 0.4, 0.72)},
	{"ad": "Batı Hali", "tabela": "BATI HALİ", "p": Vector3(-EDGE, 0, 10.5 * City.BLOCK), "yaw": -PI * 0.5, "renk": Color(0.36, 0.6, 0.24)},
]
const ASPHALT := Color(0.19, 0.195, 0.205)
const LINE := Color(0.86, 0.85, 0.8)
const YELLOW := Color(0.9, 0.7, 0.12)
const WALL := Color(0.72, 0.72, 0.7)
const STEEL := Color(0.45, 0.47, 0.5)

var index := 0
var _c: City
var _solid: StaticBody3D
var _xf: Transform3D
var _light: SpotLight3D
var _heads: StandardMaterial3D
var _t := 0.0


static func build(c: City) -> void:
	for i in LIST.size():
		var y := HaulYard.new()
		y.index = i
		y.transform = xf(i)
		c.add_child(y)
		y._make(c)


static func xf(i: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(LIST[i].yaw)), LIST[i].p)


## Avlunun içindeki yerel noktanın dünyadaki yeri.
static func spot(i: int, local: Vector3) -> Vector3:
	return xf(i) * local


## Perona dayalı dorsenin yeri (x: peronun yerel x'i).
static func dock_xf(i: int, x: float) -> Transform3D:
	return xf(i) * Transform3D(Basis.IDENTITY, Vector3(x, Dorse.GROUND, BAY_Z))


static func lane_xf(i: int) -> Transform3D:
	return xf(i) * Transform3D(Basis.IDENTITY, LANE + Vector3.UP * Dorse.GROUND)


static func truck_xf() -> Transform3D:
	return xf(0) * Transform3D(Basis.IDENTITY, TRUCK_AT + Vector3.UP * (Dorse.GROUND + 0.08))


## Nokta hangi avluda (-1: hiçbiri)?
static func at(p: Vector3) -> int:
	for i in LIST.size():
		var l := xf(i).affine_inverse() * p
		if absf(l.x) < HW and l.z > 0.5 and l.z < DEPTH:
			return i
	return -1


## Sınır duvarının verilen kenarındaki açıklıkların ortası (kenar boyunca), küçükten büyüğe.
static func gaps(side: String) -> Array:
	var out: Array = []
	for e: Dictionary in LIST:
		var p: Vector3 = e.p
		if side == "guney" and p.z > S:
			out.append(p.x)
		elif side == "kuzey" and p.z < 0.0 and p.x > 0.0:
			out.append(p.x)
		elif side == "bati" and p.x < 0.0:
			out.append(p.z)
	out.sort()
	return out


func _b(p: Vector3, size: Vector3, col: Color, solid := false, far := 520.0) -> void:
	_c._box(_xf * p, size, col, _solid if solid else null, float(LIST[index].yaw), far)


func _make(c: City) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_c = c
	_xf = xf(index)
	_solid = c._body()
	var tint: Color = LIST[index].renk
	# zemin
	var pm := PlaneMesh.new()
	pm.size = Vector2(HW * 2.0 + 1.0, DEPTH + 0.6)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = ASPHALT
	gm.albedo_texture = _stain()
	gm.uv1_scale = Vector3(6, 5, 1)
	gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	gm.roughness = 0.95
	pm.material = gm
	var g := MeshInstance3D.new()
	g.mesh = pm
	g.position = Vector3(0, 0.012, DEPTH * 0.5 - 0.7)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)
	_fence(tint)
	_docks(tint)
	_marks()
	_gate(tint)
	_details(tint)
	# haritadaki izi
	var q := func(a: Vector3, s: Vector3, col: Color) -> void:
		var w := _xf * a
		var sz := (_xf.basis * s).abs()
		_c.map_rects.append([Rect2(w.x - sz.x * 0.5, w.z - sz.z * 0.5, sz.x, sz.z), col])
	q.call(Vector3(0, 0, DEPTH * 0.5 - 1.0), Vector3(HW * 2.0, 0, DEPTH + 1.0), Color(0.3, 0.31, 0.33))
	q.call(Vector3(-10, 0, (DOCK_Z + DEPTH) * 0.5), Vector3(50, 0, DEPTH - DOCK_Z), tint.darkened(0.2))


func _fence(tint: Color) -> void:
	for s: float in [-1.0, 1.0]:
		var w := HW - GAP
		_panel(Vector3(s * (GAP + w * 0.5), 0, 0.9), w, true)
		_panel(Vector3(s * HW, 0, DEPTH * 0.5), DEPTH, false)
	_panel(Vector3(0, 0, DEPTH), HW * 2.0, true)
	for s: float in [-1.0, 1.0]:
		_b(Vector3(s * (GAP + 0.1), 0.6, 0.2), Vector3(0.7, 1.2, 2.2), tint, true)


## Beton etekli, dikmeli tel çit parçası (along_x: x boyunca).
func _panel(at_: Vector3, length: float, along_x: bool) -> void:
	var sz := func(l: float, h: float, t: float) -> Vector3:
		return Vector3(l, h, t) if along_x else Vector3(t, h, l)
	_b(at_ + Vector3(0, 0.35, 0), sz.call(length, 0.7, 0.35), WALL.darkened(0.15))
	_c._col_box(_solid, _xf * (at_ + Vector3(0, 2.0, 0)), sz.call(length, 4.0, 0.4), float(LIST[index].yaw))
	for h: float in [1.15, 1.6, 2.05, 2.5]:
		_b(at_ + Vector3(0, h, 0), sz.call(length, 0.05, 0.05), STEEL, false, 200.0)
	var n := int(length / 3.0)
	for k in n + 1:
		var o := -length * 0.5 + length * k / n
		_b(at_ + (Vector3(o, 1.6, 0) if along_x else Vector3(0, 1.6, o)), Vector3(0.1, 1.95, 0.1), STEEL, false, 260.0)


func _docks(tint: Color) -> void:
	var x0 := -35.0
	var x1 := 15.0
	var mid := (x0 + x1) * 0.5
	var w := x1 - x0
	var d := DEPTH - DOCK_Z - 0.3
	var z := DOCK_Z + d * 0.5
	_b(Vector3(mid, 3.9, z), Vector3(w, 7.8, d), Color(0.78, 0.77, 0.73), true)
	_b(Vector3(mid, 0.62, DOCK_Z - 0.12), Vector3(w, 1.24, 0.24), Color(0.5, 0.5, 0.49), true)          # peron eteği
	_b(Vector3(mid, 7.1, DOCK_Z - 0.04), Vector3(w + 0.1, 0.9, 0.12), tint)
	_b(Vector3(mid, 7.9, z), Vector3(w + 0.5, 0.25, d + 0.5), Color(0.36, 0.37, 0.39))
	_b(Vector3(mid, 5.35, DOCK_Z - 1.1), Vector3(w, 0.16, 2.3), tint.darkened(0.25))                     # saçak
	for k in int(w / 5.0) + 1:
		_b(Vector3(x0 + 0.4 + (w - 0.8) * k / int(w / 5.0), 5.75, DOCK_Z - 0.9), Vector3(0.09, 0.09, 1.9), STEEL, false, 200.0)
	for k in 8:   # çatı havalandırmaları
		_b(Vector3(x0 + 4.0 + k * 6.0, 8.35, z), Vector3(1.5, 0.7, 1.5), Color(0.6, 0.61, 0.62), false, 300.0)
	var xs: Array = PICKS[index].duplicate()
	for x: float in [-30.0, -22.0, -14.0, -6.0, 2.0, DOCK_X]:
		if not xs.has(x):
			xs.append(x)
		_b(Vector3(x, 2.85, DOCK_Z - 0.03), Vector3(3.5, 3.4, 0.12), Color(0.16, 0.17, 0.18))
		_b(Vector3(x, 2.75, DOCK_Z - 0.08), Vector3(3.0, 3.0, 0.12), Color(0.62, 0.64, 0.66))
		for k in 6:
			_b(Vector3(x, 1.5 + k * 0.5, DOCK_Z - 0.15), Vector3(3.0, 0.05, 0.04), Color(0.45, 0.47, 0.5), false, 120.0)
		for s: float in [-1.0, 1.0]:
			_b(Vector3(x + s * 1.35, 0.9, DOCK_Z - 0.32), Vector3(0.35, 0.6, 0.2), Color(0.08, 0.08, 0.09), false, 160.0)
	xs.sort()
	for k in xs.size():
		var l := _text(str(k + 1), 150, 0.0085, Color(0.98, 0.97, 0.92))
		l.position = Vector3(xs[k], 7.1, DOCK_Z - 0.12)
		l.rotation.y = PI


## Yere çizilen park yerleri.
func _marks() -> void:
	var y := 0.022
	for x: float in PICKS[index]:
		for s: float in [-1.0, 1.0]:
			_b(Vector3(x + s * 1.85, y, BAY_Z - 0.2), Vector3(0.13, 0.012, Dorse.LEN + 0.6), LINE, false, 160.0)
	for s: float in [-1.0, 1.0]:   # teslim peronu: sarı
		_b(Vector3(DOCK_X + s * 1.75, y, BAY_Z - 0.4), Vector3(0.22, 0.014, Dorse.LEN + 1.0), YELLOW, false, 220.0)
		_b(LANE + Vector3(s * 2.1, y, 0), Vector3(0.22, 0.014, Dorse.LEN + LANE_SLACK * 2.0), YELLOW, false, 220.0)
	_b(Vector3(DOCK_X, y, BAY_Z - Dorse.LEN * 0.5 - 0.8), Vector3(3.7, 0.014, 0.22), YELLOW, false, 220.0)
	for k in 9:
		_b(LANE + Vector3(0, y, -8.0 + k * 2.0), Vector3(0.18, 0.014, 0.9), LINE, false, 160.0)
	if index == 0:
		for s: float in [-1.0, 1.0]:
			_b(TRUCK_AT + Vector3(s * 1.8, y, 0), Vector3(0.13, 0.012, 7.2), LINE, false, 160.0)


func _gate(tint: Color) -> void:
	for s: float in [-1.0, 1.0]:
		_b(Vector3(s * (GAP + 0.5), 3.5, 1.7), Vector3(0.7, 7.0, 0.7), tint.darkened(0.3), true)
	_b(Vector3(0, 6.7, 1.7), Vector3(GAP * 2.0 + 1.8, 1.7, 0.5), tint.darkened(0.45))
	_b(Vector3(0, 7.62, 1.7), Vector3(GAP * 2.0 + 2.2, 0.16, 0.8), tint)
	for face: float in [PI, 0.0]:
		var l := _text(LIST[index].tabela, 190, 0.0068, Color(1.0, 0.94, 0.8))
		l.position = Vector3(0, 6.66, 1.7 + (-0.27 if face != 0.0 else 0.27))
		l.rotation.y = face
		l.visibility_range_end = 380.0


func _details(tint: Color) -> void:
	# bekçi kulübesi
	var k0 := Vector3(-12.5, 0, 5.0)
	_b(k0 + Vector3(0, 1.4, 0), Vector3(2.6, 2.8, 3.0), Color(0.9, 0.89, 0.85), true)
	_b(k0 + Vector3(0, 1.75, 0), Vector3(2.66, 0.9, 2.4), Color(0.14, 0.18, 0.22))
	_b(k0 + Vector3(0, 2.9, 0), Vector3(3.2, 0.2, 3.6), tint)
	# yan duvar boyunca konteyner istifi
	var n := 0
	for z: float in [17.0, 31.0]:
		if index == 0:
			break
		for h in (2 if z < 20.0 else 1):
			var p := Vector3(-HW + 2.4, 1.275 + h * 2.55, z)
			_c._container(_xf * p, float(LIST[index].yaw) + PI * 0.5, City.CONTAINERS[(index * 3 + n * 2) % City.CONTAINERS.size()])
			n += 1
		_c._col_box(_solid, _xf * Vector3(-HW + 2.4, 2.5, z), Vector3(2.5, 5.0, 12.2), float(LIST[index].yaw))
	# paletler
	for j in 5:
		var p := Vector3(17.8 + (j % 2) * 1.5, 0, 49.0 + floorf(j / 2.0) * 1.7)
		for h in 3 + j % 3:
			_b(p + Vector3(0, 0.1 + h * 0.2, 0), Vector3(1.2, 0.14, 1.2), Color(0.6, 0.45, 0.28), false, 120.0)
	_c._col_box(_solid, _xf * Vector3(18.5, 0.6, 50.7), Vector3(3.2, 1.2, 5.0), float(LIST[index].yaw))
	# projektör direkleri
	_heads = StandardMaterial3D.new()
	_heads.albedo_color = Color(0.9, 0.9, 0.86)
	_heads.emission_enabled = true
	_heads.emission = Color(1.0, 0.93, 0.78)
	_heads.emission_energy_multiplier = 0.0
	for p: Vector3 in [Vector3(-18.0, 0, 2.2), Vector3(18.0, 0, 2.2), Vector3(HW - 1.0, 0, 44.0)]:
		_b(p + Vector3(0, 4.5, 0), Vector3(0.24, 9.0, 0.24), STEEL, true)
		var to := Vector3(0, 0, 30.0) - p
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.5, 0.35, 0.5)
		bm.material = _heads
		mi.mesh = bm
		mi.position = p + Vector3(0, 9.1, 0)
		mi.rotation = Vector3(0.5, atan2(to.x, to.z), 0)
		mi.visibility_range_end = 400.0
		add_child(mi)
	_light = SpotLight3D.new()
	_light.spot_range = 62.0
	_light.spot_angle = 58.0
	_light.spot_attenuation = 0.7
	_light.light_color = Color(1.0, 0.94, 0.82)
	_light.shadow_enabled = false
	_light.visible = false
	_light.position = Vector3(8.0, 17.0, 2.0)
	add_child(_light)
	_light.basis = Basis.looking_at((Vector3(-3.0, 0, 34.0) - _light.position).normalized(), Vector3.UP)


func _text(text: String, size: int, px: float, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = Ui.DAR
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.visibility_range_end = 220.0
	add_child(l)
	return l


static var _tex: ImageTexture


## Yağ lekeli, yamalı asfalt (döşenebilir, gri tonlu).
static func _stain() -> ImageTexture:
	if _tex:
		return _tex
	var n := FastNoiseLite.new()
	n.seed = 61
	n.frequency = 0.02
	n.fractal_octaves = 4
	var a := n.get_seamless_image(128, 128)
	n.seed = 9
	n.frequency = 0.22
	var b := n.get_seamless_image(128, 128)
	var out := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		for x in 128:
			var v := 0.78 + 0.3 * a.get_pixel(x, y).r + 0.16 * (b.get_pixel(x, y).r - 0.5)
			v *= 1.0 - 0.35 * smoothstep(0.66, 0.82, a.get_pixel(x, y).r)
			out.set_pixel(x, y, Color(v, v, v))
	out.generate_mipmaps()
	_tex = ImageTexture.create_from_image(out)
	return _tex


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	var n := DayNightCycle.night
	_heads.emission_energy_multiplier = 5.0 * n
	var cam := get_viewport().get_camera_3d()
	_light.visible = n > 0.05 and cam != null and cam.global_position.distance_to(global_position) < 170.0
	_light.light_energy = 7.0 * n
