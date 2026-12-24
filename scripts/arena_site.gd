class_name ArenaSite
extends Node3D
## Hurda Arenası'nın yapısı (sabit): Sanayi'nin güneyinde, şehir sınırının hemen dışında tribünlü bir arena.
## Sınır duvarındaki açıklıktan girilir. Maç yokken kapı yerdedir, saha herkese açıktır (Derby maçta kapatır).
## Ölçüler tools/blender/arena.py ile AYNI olmalı. Şehrin rastgele sayı üretecini ve map_rects listesini
## KULLANMAZ (yerleşimin parmak izi değişmesin).

const DIR := "res://assets/models/arena/"
const X := 12.5 * City.BLOCK
const CENTER := Vector3(X, 0.0, 16.0 * City.BLOCK + 50.0)
const HX := 34.0
const HZ := 24.0
const R := 13.0
const GATE := 5.0
const ROWS := 6
const ROW_D := 0.95
const ROW_H := 0.45
const ROW0 := 1.8
const ROW_BASE := 1.3
const BACK := ROW0 + ROWS * ROW_D
const FRONT := HZ + BACK + 1.4           # kapı kulelerinin dış yüzü (merkezden)
const GAP := 6.4                          # sınır duvarındaki açıklığın yarısı
const MARKER := Vector3(X, 0.0, CENTER.z - FRONT - 4.4)
const CONCRETE := Color(0.52, 0.5, 0.47)
const CROWD_COLORS := [Color(0.8, 0.16, 0.12), Color(0.95, 0.5, 0.1), Color(0.93, 0.78, 0.2), Color(0.2, 0.4, 0.72),
	Color(0.9, 0.9, 0.88), Color(0.25, 0.5, 0.3), Color(0.35, 0.36, 0.4), Color(0.6, 0.3, 0.55)]

static var _scenes := {}

var excite := 0.0                 # seyircinin coşkusu (0..1), kendiliğinden söner
var shut := false

var _gate: Node3D
var _gate_shape: CollisionShape3D
var _gate_y := -5.4
var _cage: StaticBody3D
var _crowd: MultiMeshInstance3D
var _crowd_mat: ShaderMaterial
var _board: Label3D
var _lights: Array[SpotLight3D] = []
var _loop: AudioStreamPlayer3D


static func build(c: City) -> ArenaSite:
	var a := ArenaSite.new()
	a.position = CENTER
	c.add_child(a)
	a._make(c)
	return a


static func spawn(name_: String) -> Node3D:
	if not _scenes.has(name_):
		_scenes[name_] = load(DIR + name_ + ".glb")
	var root: Node3D = (_scenes[name_] as PackedScene).instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(k)
			if m and m.resource_name.begins_with("isik"):
				mi.set_surface_override_material(k, BuildingKit.light_material())
	return root


## Noktanın saha duvarına uzaklığı (m): içeride artı, dışarıda eksi.
static func rim(p: Vector3) -> float:
	var q := Vector2(absf(p.x - CENTER.x), absf(p.z - CENTER.z)) - Vector2(HX - R, HZ - R)
	return R - q.max(Vector2.ZERO).length() - minf(maxf(q.x, q.y), 0.0)


## Saha, tribün ya da kapı avlusu.
static func inside(p: Vector3) -> bool:
	return absf(p.x - CENTER.x) < HX + BACK + 1.0 and p.z > 16.0 * City.BLOCK + City.ROAD_W * 0.5 + 0.6 and p.z < CENTER.z + HZ + BACK + 1.0


## n araçlık başlangıç dizilişi: 0 kapının önünde (oyuncu), ötekiler çevrede; hepsi ortaya bakar.
static func grid(i: int, n: int) -> Transform3D:
	var a := -PI * 0.5 + TAU * i / n
	var p := CENTER + Vector3(cos(a) * (HX - 8.0), 0.0, sin(a) * (HZ - 7.5))
	return Transform3D(Basis.looking_at((CENTER - p).normalized(), Vector3.UP), p + Vector3.UP * 0.9)


## Duvar çizgisi (yerel): [nokta, dışarı yönü], kapının doğusundan batısına.
static func path() -> Array:
	var pts: Array = []
	var lx := HX - R
	var lz := HZ - R
	var line := func(a: Vector2, b: Vector2, n: int, out: Vector2) -> void:
		for k in n:
			pts.append([a.lerp(b, float(k) / n), out])
	var arc := func(c: Vector2, a0: float) -> void:
		for k in 6:
			var d := Vector2.from_angle(a0 + PI * 0.5 * k / 6.0)
			pts.append([c + d * R, d])
	line.call(Vector2(GATE, -HZ), Vector2(lx, -HZ), 4, Vector2(0, -1))
	arc.call(Vector2(lx, -lz), -PI * 0.5)
	line.call(Vector2(HX, -lz), Vector2(HX, lz), 5, Vector2(1, 0))
	arc.call(Vector2(lx, lz), 0.0)
	line.call(Vector2(lx, HZ), Vector2(-lx, HZ), 10, Vector2(0, 1))
	arc.call(Vector2(-lx, lz), PI * 0.5)
	line.call(Vector2(-HX, lz), Vector2(-HX, -lz), 5, Vector2(-1, 0))
	arc.call(Vector2(-lx, -lz), PI)
	line.call(Vector2(-lx, -HZ), Vector2(-GATE, -HZ), 4, Vector2(0, -1))
	pts.append([Vector2(-GATE, -HZ), Vector2(0, -1)])
	return pts


func _make(c: City) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var body := StaticBody3D.new()
	add_child(body)
	var model := spawn("arena")
	add_child(model)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("kapi"):
			_gate = mi
		elif mi.name.begins_with("tribun"):  # helikopterden inen tribünde yürüyebilsin
			var cs := CollisionShape3D.new()
			var sh := mi.mesh.create_trimesh_shape()
			sh.backface_collision = true
			cs.shape = sh
			body.add_child(cs)
	var pts := path()
	_cage = StaticBody3D.new()  # maçta bariyerin üstünde görünmez duvar: araçlar tribüne uçmasın
	_cage.collision_layer = 0
	add_child(_cage)
	for i in pts.size() - 1:  # bariyer ve arka duvar
		var a: Vector2 = pts[i][0]
		var b: Vector2 = pts[i + 1][0]
		var a2: Vector2 = a + (pts[i][1] as Vector2) * (BACK + 0.35)
		var b2: Vector2 = b + (pts[i + 1][1] as Vector2) * (BACK + 0.35)
		_wall(c, body, a, b, 1.1, 1.15, 0.0)  # iç yüzü lastiklerin ortasında
		_wall(c, _cage, a, b, 0.5, 7.0, -0.25)
		_wall(c, body, a2, b2, 0.5, 5.3, -0.25)
	for s: float in [-1.0, 1.0]:
		c._col_box(body, Vector3(s * (GATE + 1.3), 4.7, -FRONT + 1.4), Vector3(2.6, 9.4, 2.8))
		c._col_box(body, Vector3(s * (GATE + 0.2), 2.3, -HZ - BACK * 0.5), Vector3(0.4, 4.6, BACK))
		for z: float in [-1.0, 1.0]:  # projektör direkleri
			var k := (R + BACK + 1.6) * 0.7071
			c._col_box(body, Vector3(s * (HX - R + k), 4.0, z * (HZ - R + k)), Vector3(1.5, 8.0, 1.5))
	_ground(c, body)
	_make_gate(body)
	_texts()
	_floodlights()
	_make_crowd()
	_loop = AudioStreamPlayer3D.new()
	_loop.bus = "SFX"
	_loop.unit_size = 26.0
	_loop.max_distance = 220.0
	_loop.position.y = 4.0
	add_child(_loop)
	# haritadaki izi
	c.sea_rects.append([Rect2(X - HX - BACK, CENTER.z - HZ - BACK, (HX + BACK) * 2.0, (HZ + BACK) * 2.0), Color(0.42, 0.4, 0.38)])
	c.sea_rects.append([Rect2(X - HX, CENTER.z - HZ, HX * 2.0, HZ * 2.0), Color(0.5, 0.36, 0.22)])
	c.sea_rects.append([Rect2(X - 5.0, 16.0 * City.BLOCK, 10.0, CENTER.z - HZ - 16.0 * City.BLOCK), Color(0.42, 0.4, 0.38)])


func _wall(c: City, body: StaticBody3D, a: Vector2, b: Vector2, t: float, h: float, off: float) -> void:
	var d := b - a
	if d.length() < 0.05:
		return
	var n := Vector2(d.y, -d.x).normalized()  # dışarı
	var m := (a + b) * 0.5 + n * off
	c._col_box(body, Vector3(m.x, h * 0.5, m.y), Vector3(d.length() + 0.12, h, t), -d.angle())


func _ground(c: City, body: StaticBody3D) -> void:
	# toprak saha
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var ring: Array = path().map(func(e: Array) -> Vector2: return e[0])
	for i in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		for v: Vector2 in [Vector2.ZERO, a, b]:
			st.set_uv(v / 14.0)
			st.add_vertex(Vector3(v.x, 0.03, v.y))
	var pit := MeshInstance3D.new()
	pit.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_texture = _dirt()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	pit.material_override = m
	pit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pit)
	# yoldan kapıya beton avlu, geçit ve iki yan duvar
	var z0 := 16.0 * City.BLOCK + City.ROAD_W * 0.5 - CENTER.z
	var yard := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(GAP * 2.0 + 2.6, -HZ - z0)
	pm.material = FightClub._mat(Color(0.4, 0.39, 0.37))
	yard.mesh = pm
	yard.position = Vector3(0, 0.015, (z0 - HZ) * 0.5)
	yard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(yard)
	for s: float in [-1.0, 1.0]:
		var at := Vector3(s * (GAP + 0.7), 0.75, (z0 + 1.0 - FRONT) * 0.5)
		var size := Vector3(0.5, 1.5, -FRONT - z0 + 0.6)
		c._box(CENTER + at, size, CONCRETE, null, 0.0, 600.0)
		c._col_box(body, at, size)


## Döşenebilir toprak dokusu (yağlı lekeler ve teker izleri gibi koyu damarlar).
static func _dirt() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 31
	n.frequency = 0.045
	n.fractal_octaves = 5
	var im := n.get_seamless_image(256, 256)
	n.seed = 77
	n.frequency = 0.016
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var im2 := n.get_seamless_image(256, 256)
	var out := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			var v := im.get_pixel(x, y).r
			var w := smoothstep(0.62, 0.9, im2.get_pixel(x, y).r)
			var col := Color(0.31, 0.215, 0.13).lerp(Color(0.52, 0.385, 0.25), v)
			out.set_pixel(x, y, col.lerp(Color(0.17, 0.125, 0.085), w * 0.7))
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


func _make_gate(body: StaticBody3D) -> void:
	_gate_shape = CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(GATE * 2.0, 5.0, 0.6)
	_gate_shape.shape = sh
	_gate_shape.position = Vector3(0, 2.5, -HZ - 0.35)
	_gate_shape.disabled = true
	body.add_child(_gate_shape)
	_gate.position = Vector3(0, _gate_y, -HZ - 0.35)
	_gate.visible = false


func _texts() -> void:
	var sign_ := _label("HURDA ARENASI", 190, 0.0112, Color(1.0, 0.8, 0.25))
	sign_.position = Vector3(0, 7.25, -FRONT - 0.32)
	sign_.rotation.y = PI
	sign_.visibility_range_end = 420.0
	_board = _label("", 150, 0.0105, Color(1.0, 0.62, 0.2))
	_board.position = Vector3(0, 8.2, HZ + 0.44)
	_board.rotation.y = PI
	board("HURDA ARENASI")


func _label(text: String, size: int, px: float, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = Ui.DAR
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.visibility_range_end = 200.0
	add_child(l)
	return l


## Skor tabelasının yazısı; uzunsa küçülür.
func board(text: String) -> void:
	_board.text = text
	_board.pixel_size = minf(0.0105, 12.2 / maxf(Ui.text_w(Ui.DAR, text, 150), 1.0))


func _floodlights() -> void:
	var k := (R + BACK + 1.6) * 0.7071
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var l := SpotLight3D.new()
			l.spot_range = 75.0
			l.spot_angle = 42.0
			l.spot_attenuation = 0.6
			l.light_color = Color(1.0, 0.95, 0.84)
			l.shadow_enabled = false
			l.visible = false
			l.position = Vector3(sx * (HX - R + k), 18.0, sz * (HZ - R + k))
			add_child(l)
			l.basis = Basis.looking_at((Vector3(sx * 9.0, 0.0, sz * 5.0) - l.position).normalized(), Vector3.UP)
			_lights.append(l)


# ---------------------------------------------------------------- seyirci

func _make_crowd() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_part(st, Vector3(0, 0.3, 0), Vector3(0.42, 0.56, 0.25), Vector2(0, 0))
	_part(st, Vector3(0, 0.03, 0.2), Vector3(0.38, 0.15, 0.42), Vector2(0.5, 0))
	_part(st, Vector3(0, 0.73, 0), Vector3(0.21, 0.25, 0.22), Vector2(1, 0))
	for s: float in [-1.0, 1.0]:
		_part(st, Vector3(s * 0.27, 0.33, 0.04), Vector3(0.11, 0.46, 0.13), Vector2(0, 1))
		_part(st, Vector3(s * 0.27, 0.6, 0.04), Vector3(0.1, 0.1, 0.1), Vector2(1, 1))
	_crowd_mat = ShaderMaterial.new()
	_crowd_mat.shader = load("res://shaders/seyirci.gdshader")
	var r := RandomNumberGenerator.new()
	r.seed = 5150
	var xfs: Array[Transform3D] = []
	var full := 0.34 if WebPort.on() else 0.66
	var pts := path()
	for i in pts.size() - 1:
		for row in ROWS:
			var d := ROW0 + row * ROW_D + 0.62
			var a: Vector2 = (pts[i][0] as Vector2) + (pts[i][1] as Vector2) * d
			var b: Vector2 = (pts[i + 1][0] as Vector2) + (pts[i + 1][1] as Vector2) * d
			var n := int(a.distance_to(b) / 0.62)
			for k in n:
				if r.randf() > full:
					continue
				var p := a.lerp(b, (k + 0.5) / n)
				var out: Vector2 = (pts[i][1] as Vector2).lerp(pts[i + 1][1], (k + 0.5) / n)
				var yaw := atan2(-out.x, -out.y) + r.randf_range(-0.25, 0.25)
				var h := r.randf_range(0.9, 1.1)
				xfs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1, h, 1)), Vector3(p.x, ROW_BASE + row * ROW_H + 0.36, p.y)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, (CROWD_COLORS[r.randi() % CROWD_COLORS.size()] as Color).srgb_to_linear())
		mm.set_instance_custom_data(i, Color(r.randf(), pow(r.randf(), 1.6), r.randf(), 0))
	_crowd = MultiMeshInstance3D.new()
	_crowd.multimesh = mm
	_crowd.material_override = _crowd_mat
	_crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crowd.visible = false
	add_child(_crowd)


static func _part(st: SurfaceTool, at: Vector3, size: Vector3, uv: Vector2) -> void:
	var h := size * 0.5
	for ax in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = s
			var u := Vector3.ZERO
			u[(ax + 1) % 3] = 1.0
			var v := n.cross(u)
			var q: Array[Vector3] = [(n - u - v) * h + at, (n + u - v) * h + at, (n + u + v) * h + at, (n - u + v) * h + at]
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.set_normal(n)
				st.set_uv(uv)
				st.add_vertex(q[k])


func crowd_count() -> int:
	return _crowd.multimesh.instance_count


# ---------------------------------------------------------------- maç

## Maç başlıyor / bitti: kapı yerden çıkar ya da iner, tribünler dolar ya da boşalır.
func set_match(on: bool) -> void:
	shut = on
	_gate_shape.set_deferred("disabled", not on)
	_cage.collision_layer = 1 if on else 0
	_crowd.visible = on
	excite = 0.5 if on else 0.0
	if on and Sfx.inst and Sfx.inst.lib.has("crowd"):
		_loop.stream = Sfx.inst.lib["crowd"][0]
		_loop.play()
	else:
		_loop.stop()
	if not on:
		board("HURDA ARENASI")


func cheer(k: float) -> void:
	excite = clampf(excite + k, 0.0, 1.0)


func _process(delta: float) -> void:
	var goal := 0.0 if shut else -5.4
	if not is_equal_approx(_gate_y, goal):
		_gate_y = move_toward(_gate_y, goal, delta * 4.5)
		_gate.position.y = _gate_y
		_gate.visible = _gate_y > -5.3
	var lit := DayNightCycle.night > 0.08 and (shut or _near())
	for l in _lights:
		l.visible = lit
		l.light_energy = 7.0 * DayNightCycle.night
	if shut:
		excite = maxf(excite - delta * 0.28, 0.12)
		_crowd_mat.set_shader_parameter("cosku", excite)
		_loop.volume_db = lerpf(-14.0, -3.0, excite)


func _near() -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(CENTER) < 130.0
