class_name FootballSite
extends Node3D
## Yeşiltepe Halı Sahası (sabit yapı): şehrin güney sınırının hemen dışında, duvardaki açıklıktan girilen
## kafesli ve ışıklı saha, soyunma odası, küçük tribün. Ölçüler tools/blender/halisaha.py ile AYNI olmalı.
## Şehrin rastgele sayı üretecini ve map_rects listesini KULLANMAZ (yerleşimin parmak izi değişmesin).
## Yerel eksen: orijin orta noktada, saha X boyunca; -Z şehre (kapıya) bakar.

const NAME := "Yeşiltepe Halı Sahası"
const DIR := "res://assets/models/halisaha/"
const X := 4.5 * City.BLOCK
const EDGE := City.GRID * City.BLOCK + City.ROAD_W * 0.5 + 1.0   # sınır duvarı
const CENTER := Vector3(X, 0.0, EDGE + 25.5)
const GAP := 6.0                # sınır duvarındaki açıklığın yarısı
const HL := 20.0                # sahanın yarı boyu ve eni
const HW := 12.0
const CX := 22.5                # kafes
const CZ := 13.5
const TOP := 5.5                # üst ağ
const DOOR := 1.3               # kafes kapısının yarısı
const GOAL_HW := 2.2
const GOAL_H := 2.1
const GOAL_D := 1.3
const YARD := 26.5              # dış duvar
const BACK := 19.0
const ODA := Vector3(-15.0, 0.0, -16.3)
const MARKER := Vector3(X - 6.5, 0.0, CENTER.z - 20.5)
const CAGE_LAYER := 2           # araç katmanı: insanlar, araçlar ve top takılır, kamera takılmaz
const ADS := ["ÇINAR FIRIN", "KAYNAK OTO", "YILDIZ ÇAY", "ALTIN MAKAS BERBER", "SAHİL BALIK", "DEMİR HIRDAVAT", "TEPE NAKLİYAT", "MAVİ TESİSAT", "BEREKET MANAV"]

static var _scenes := {}

var on := false                 # maç var: kapı kapalı, tribün dolu
var excite := 0.0

var _door: MeshInstance3D
var _door_shape: CollisionShape3D
var _crowd: MultiMeshInstance3D
var _crowd_mat: ShaderMaterial
var _board: Label3D
var _lights: Array[SpotLight3D] = []
var _loop: AudioStreamPlayer3D
var _cup: Node3D
var _nets: Array[MeshInstance3D] = []
var _net_t := [0.0, 0.0]        # gol olunca fileler sallanır


static func build(c: City) -> FootballSite:
	var s := FootballSite.new()
	s.position = CENTER
	c.add_child(s)
	s._make(c)
	return s


static func spawn(name_: String) -> Node3D:
	if not _scenes.has(name_):
		_scenes[name_] = load(DIR + name_ + ".glb")
	var root: Node3D = (_scenes[name_] as PackedScene).instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(k)
			if m and m.resource_name.begins_with("isik"):
				mi.set_surface_override_material(k, BuildingKit.light_material())
			elif m and m.resource_name.begins_with("duvar"):
				mi.set_surface_override_material(k, HumanModel.mat(Color(0.88, 0.84, 0.72)))
	return root


## Kafes, avlu ve tribün.
static func inside(p: Vector3) -> bool:
	return absf(p.x - X) < YARD and p.z > EDGE and p.z < CENTER.z + BACK


static func on_pitch(p: Vector3, more := 0.0) -> bool:
	return absf(p.x - X) < CX + more and absf(p.z - CENTER.z) < CZ + more


func _make(c: City) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var body := StaticBody3D.new()
	add_child(body)
	var cage := StaticBody3D.new()
	cage.collision_layer = CAGE_LAYER
	add_child(cage)
	_floor(c)
	add_child(spawn("saha"))
	# pano eteği (alçak, kamerayı da durdurur) ve üstündeki ağ
	for s: float in [-1.0, 1.0]:
		c._col_box(cage, Vector3(s * (CX + 0.2), 3.0, 0), Vector3(0.5, 6.0, CZ * 2.0 + 0.9))
		_net(Vector3(s * CX, 0.95, -CZ), Vector3(s * CX, 0.95, CZ), TOP - 0.95)
		c._col_box(cage, Vector3(s * (DOOR + CX) * 0.5, 3.0, -CZ - 0.2), Vector3(CX - DOOR, 6.0, 0.5))
		_net(Vector3(s * DOOR, 0.95, -CZ), Vector3(s * CX, 0.95, -CZ), TOP - 0.95)
	c._col_box(cage, Vector3(0, 3.0, CZ + 0.2), Vector3(CX * 2.0 + 0.9, 6.0, 0.5))
	_net(Vector3(-CX, 0.95, CZ), Vector3(CX, 0.95, CZ), TOP - 0.95)
	_net(Vector3(-DOOR, 2.6, -CZ), Vector3(DOOR, 2.6, -CZ), TOP - 2.6)
	_roof()
	_make_door(cage)
	for s in [0, 1]:
		_goal(cage, s)
	# çevre
	var oda := spawn("oda")
	oda.position = ODA
	add_child(oda)
	c._col_box(body, ODA + Vector3(0, 1.5, 0), Vector3(11.0, 3.0, 4.0))
	var tr := spawn("tribun")
	tr.position = Vector3(0, 0, CZ + 0.9)
	add_child(tr)
	for r in 4:
		c._col_box(body, Vector3(0, 0.2 + r * 0.21, CZ + 0.9 + r * 0.85 + 0.43), Vector3(28.0, 0.4 + r * 0.42, 0.86))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var at := Vector3(sx * (CX + 1.5), 0, sz * (CZ + 1.5))
			var d := spawn("direk")
			d.position = at
			d.rotation.y = atan2(at.x, at.z)
			add_child(d)
			c._col_box(body, at + Vector3(0, 2.0, 0), Vector3(0.8, 4.0, 0.8))
	_walls(c, body)
	_texts()
	_floodlights()
	_make_crowd()
	_cup = spawn("kupa")
	_cup.position = ODA + Vector3(3.9, 1.15, -2.22)
	_cup.visible = false
	add_child(_cup)
	_loop = AudioStreamPlayer3D.new()
	_loop.bus = "SFX"
	_loop.unit_size = 14.0
	_loop.max_distance = 120.0
	_loop.position = Vector3(0, 2.0, CZ + 3.0)
	add_child(_loop)
	# haritadaki izi
	c.sea_rects.append([Rect2(X - YARD, EDGE, YARD * 2.0, CENTER.z + BACK - EDGE), Color(0.44, 0.43, 0.41)])
	c.sea_rects.append([Rect2(X - CX, CENTER.z - CZ, CX * 2.0, CZ * 2.0), Color(0.16, 0.42, 0.2)])
	c.sea_rects.append([Rect2(X - 0.4, CENTER.z - HW, 0.8, HW * 2.0), Color(0.85, 0.87, 0.82)])


func _plane(at: Vector3, size: Vector2, m: Material) -> void:
	var pm := PlaneMesh.new()
	pm.size = size
	pm.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _floor(_c: City) -> void:
	var z0 := EDGE - CENTER.z - 0.6
	_plane(Vector3(0, 0.008, (z0 + BACK) * 0.5), Vector2(YARD * 2.0, BACK - z0), FightClub._mat(Color(0.43, 0.42, 0.4)))
	# halı: biçilmiş gibi açık-koyu şeritler, ince lif gürültüsü
	var n := FastNoiseLite.new()
	n.seed = 12
	n.frequency = 0.35
	var im := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		for x in 128:
			var v := n.get_noise_2d(x, y) * 0.05 + (0.035 if x < 64 else -0.035)
			im.set_pixel(x, y, Color(0.13 + v * 0.5, 0.39 + v, 0.15 + v * 0.5))
	im.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(im)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_scale = Vector3(9, 5.4, 1)
	m.roughness = 1.0
	_plane(Vector3(0, 0.014, 0), Vector2(CX * 2.0, CZ * 2.0), m)


static var _wire: StandardMaterial3D
static var _string: StandardMaterial3D


## Örgü dokusu: size pikselde bir göz, çizgiler thick piksel.
static func _mesh_mat(col: Color, size: int, thick: float) -> StandardMaterial3D:
	var im := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var a := absf(fposmod(x + y + 0.5, size) - size * 0.5)
			var b := absf(fposmod(x - y + 0.5, size) - size * 0.5)
			im.set_pixel(x, y, Color(col, clampf(thick - minf(size * 0.5 - a, size * 0.5 - b), 0.0, 1.0)))
	im.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(im)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 0.8
	return m


## Dört köşeli ağ parçası (köşeler sırayla), göz boyu cell metre.
func _sheet(q: Array[Vector3], m: Material, cell: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var u := q[0].distance_to(q[1]) / cell
	var v := q[0].distance_to(q[3]) / cell
	var uv := [Vector2(0, v), Vector2(u, v), Vector2(u, 0), Vector2(0, 0)]
	st.set_normal((q[1] - q[0]).cross(q[3] - q[0]).normalized())
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uv[k])
		st.add_vertex(q[k])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 220.0
	add_child(mi)
	return mi


func _net(a: Vector3, b: Vector3, h: float) -> void:
	if _wire == null:
		_wire = _mesh_mat(Color(0.2, 0.42, 0.27, 0.85), 24, 1.5)
	_sheet([a, b, b + Vector3.UP * h, a + Vector3.UP * h], _wire, 0.22)


func _roof() -> void:
	var m := _mesh_mat(Color(0.75, 0.78, 0.76, 0.35), 32, 1.2)
	_sheet([Vector3(-CX, TOP, -CZ), Vector3(CX, TOP, -CZ), Vector3(CX, TOP, CZ), Vector3(-CX, TOP, CZ)], m, 0.5)


## s: 0 batı (-X), 1 doğu (+X) kalesi.
func _goal(cage: StaticBody3D, s: int) -> void:
	var k := 1.0 if s == 1 else -1.0
	var g := spawn("kale")
	g.position = Vector3(k * HL, 0, 0)
	g.rotation.y = -PI * 0.5 * k
	add_child(g)
	if _string == null:
		_string = _mesh_mat(Color(0.95, 0.95, 0.93, 0.8), 24, 1.6)
	var f := func(x: float, y: float, z: float) -> Vector3: return Vector3(k * (HL + x), y, z)
	_nets.append(_sheet([f.call(GOAL_D, 0.03, -GOAL_HW), f.call(GOAL_D, 0.03, GOAL_HW), f.call(0.7, GOAL_H, GOAL_HW), f.call(0.7, GOAL_H, -GOAL_HW)], _string, 0.16))
	_sheet([f.call(0.7, GOAL_H, -GOAL_HW), f.call(0.7, GOAL_H, GOAL_HW), f.call(0, GOAL_H, GOAL_HW), f.call(0, GOAL_H, -GOAL_HW)], _string, 0.16)
	for t: float in [-1.0, 1.0]:
		_sheet([f.call(0, 0.03, t * GOAL_HW), f.call(GOAL_D, 0.03, t * GOAL_HW), f.call(0.7, GOAL_H, t * GOAL_HW), f.call(0, GOAL_H, t * GOAL_HW)], _string, 0.16)
		var post := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.07
		cy.height = GOAL_H + 0.06
		post.shape = cy
		post.position = f.call(0, GOAL_H * 0.5, t * GOAL_HW)
		cage.add_child(post)
		_col(cage, f.call(GOAL_D * 0.5 + 0.1, GOAL_H * 0.5, t * (GOAL_HW + 0.03)), Vector3(GOAL_D - 0.2, GOAL_H, 0.06))
	_col(cage, f.call(0, GOAL_H + 0.03, 0), Vector3(0.12, 0.12, GOAL_HW * 2.0))
	_col(cage, f.call(0.65, GOAL_H + 0.02, 0), Vector3(1.3, 0.05, GOAL_HW * 2.0))
	_col(cage, f.call(GOAL_D + 0.03, GOAL_H * 0.5, 0), Vector3(0.12, GOAL_H, GOAL_HW * 2.0))


static func _col(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = at
	body.add_child(cs)


func _make_door(cage: StaticBody3D) -> void:
	_door = _sheet([Vector3(-DOOR, 0.05, -CZ), Vector3(DOOR, 0.05, -CZ), Vector3(DOOR, 2.6, -CZ), Vector3(-DOOR, 2.6, -CZ)], _wire, 0.22)
	_door.visible = false
	_door_shape = CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(DOOR * 2.0, 6.0, 0.5)
	_door_shape.shape = sh
	_door_shape.position = Vector3(0, 3.0, -CZ - 0.2)
	_door_shape.disabled = true
	cage.add_child(_door_shape)


func _walls(c: City, body: StaticBody3D) -> void:
	var z0 := EDGE - CENTER.z
	var col := Color(0.86, 0.85, 0.8)
	var low := Color(0.2, 0.42, 0.28)
	var w := func(at: Vector3, size: Vector3) -> void:
		c._box(CENTER + at + Vector3(0, 1.45, 0), size + Vector3(0, 1.5, 0), col, null, 0.0, 600.0)
		c._box(CENTER + at + Vector3(0, 0.35, 0), size + Vector3(0.04, 0.7, 0.04), low, null, 0.0, 400.0)
		c._box(CENTER + at + Vector3(0, 2.24, 0), size + Vector3(0.12, 0.1, 0.12), low, null, 0.0, 400.0)
		c._col_box(body, at + Vector3(0, 2.5, 0), size + Vector3(0, 5.0, 0))
	for s: float in [-1.0, 1.0]:
		w.call(Vector3(s * YARD, 0, (z0 + BACK) * 0.5), Vector3(0.3, 0, BACK - z0))
		# kapının babaları
		c._box(CENTER + Vector3(s * (GAP + 0.35), 1.5, z0), Vector3(0.7, 3.0, 1.1), low, null, 0.0, 600.0)
		c._col_box(body, Vector3(s * (GAP + 0.35), 1.5, z0), Vector3(0.7, 3.0, 1.1))
	w.call(Vector3(0, 0, BACK), Vector3(YARD * 2.0, 0, 0.3))
	c._box(CENTER + Vector3(0, 3.95, z0), Vector3(GAP * 2.0 + 1.6, 1.1, 0.35), low, null, 0.0, 600.0)
	for s: float in [-1.0, 1.0]:
		c._box(CENTER + Vector3(s * (GAP + 0.35), 3.4, z0), Vector3(0.25, 0.9, 0.25), Color(0.45, 0.47, 0.5), null, 0.0, 400.0)


func _label(text: String, size: int, px: float, col: Color, far := 160.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = Ui.DAR
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.visibility_range_end = far
	add_child(l)
	return l


func _texts() -> void:
	var gate := _label("YEŞİLTEPE HALI SAHASI", 150, 0.0058, Color(1.0, 0.95, 0.78), 380.0)
	gate.position = Vector3(0, 3.93, EDGE - CENTER.z - 0.2)
	gate.rotation.y = PI
	var oda := _label("SOYUNMA ODASI   ·   ÇAY OCAĞI", 110, 0.0036, Color(1.0, 0.95, 0.8))
	oda.position = ODA + Vector3(0, 2.62, -1.98)
	oda.rotation.y = PI
	# panoların yazıları: içeriden ve ön yüzde dışarıdan okunur
	for k in 9:
		var ad := _label(ADS[k], 110, 0.0043, Color(0.97, 0.96, 0.92), 70.0)
		ad.position = Vector3(-CX + CX * 2.0 * (k + 0.5) / 9.0, 0.48, CZ - 0.07)
		ad.rotation.y = PI
	for s: float in [-1.0, 1.0]:
		for k in 4:
			var ad2 := _label(ADS[(k + (4 if s > 0.0 else 0)) % 9], 110, 0.0043, Color(0.97, 0.96, 0.92), 70.0)
			ad2.position = Vector3(s * (DOOR + (CX - DOOR) * (k + 0.5) / 4.0), 0.48, -CZ + 0.07)
			var ad3 := _label(ADS[(k * 2 + (3 if s > 0.0 else 0)) % 9], 110, 0.0043, Color(0.97, 0.96, 0.92), 70.0)
			ad3.position = ad2.position + Vector3(0, 0, -0.14)
			ad3.rotation.y = PI
		for k in 5:
			var ad4 := _label(ADS[(k + (2 if s > 0.0 else 5)) % 9], 110, 0.0043, Color(0.97, 0.96, 0.92), 70.0)
			ad4.position = Vector3(s * (CX - 0.07), 0.48, -CZ + CZ * 2.0 * (k + 0.5) / 5.0)
			ad4.rotation.y = -PI * 0.5 * s
	# skor tabelası: tribünün arkasında
	var bm := BoxMesh.new()
	bm.size = Vector3(9.0, 1.7, 0.25)
	bm.material = HumanModel.mat(Color(0.05, 0.055, 0.06))
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.position = Vector3(0, 4.3, BACK - 0.5)
	add_child(mi)
	for s: float in [-1.0, 1.0]:
		var pm := BoxMesh.new()
		pm.size = Vector3(0.16, 4.4, 0.16)
		pm.material = HumanModel.mat(Color(0.4, 0.42, 0.45))
		var po := MeshInstance3D.new()
		po.mesh = pm
		po.position = Vector3(s * 3.6, 2.2, BACK - 0.36)
		add_child(po)
	_board = _label("", 150, 0.0085, Color(1.0, 0.66, 0.2), 200.0)
	_board.position = Vector3(0, 4.28, BACK - 0.64)
	_board.rotation.y = PI
	board("HALI SAHA")


## Skor tabelasının yazısı; uzunsa küçülür.
func board(text: String) -> void:
	if _board.text == text:
		return
	_board.text = text
	_board.pixel_size = minf(0.0085, 8.4 / maxf(Ui.text_w(Ui.DAR, text, 150), 1.0))


func _floodlights() -> void:
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var l := SpotLight3D.new()
			l.spot_range = 46.0
			l.spot_angle = 50.0
			l.spot_attenuation = 0.6
			l.light_color = Color(0.95, 0.98, 1.0)
			l.shadow_enabled = false
			l.visible = false
			l.position = Vector3(sx * (CX + 1.2), 9.2, sz * (CZ + 1.2))
			add_child(l)
			l.basis = Basis.looking_at((Vector3(sx * 8.0, 0.0, sz * 2.0) - l.position).normalized(), Vector3.UP)
			_lights.append(l)


func _make_crowd() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ArenaSite._part(st, Vector3(0, 0.3, 0), Vector3(0.42, 0.56, 0.25), Vector2(0, 0))
	ArenaSite._part(st, Vector3(0, 0.03, 0.2), Vector3(0.38, 0.15, 0.42), Vector2(0.5, 0))
	ArenaSite._part(st, Vector3(0, -0.2, 0.36), Vector3(0.34, 0.42, 0.14), Vector2(0.5, 0))
	ArenaSite._part(st, Vector3(0, 0.73, 0), Vector3(0.21, 0.25, 0.22), Vector2(1, 0))
	for s: float in [-1.0, 1.0]:
		ArenaSite._part(st, Vector3(s * 0.27, 0.33, 0.04), Vector3(0.11, 0.46, 0.13), Vector2(0, 1))
		ArenaSite._part(st, Vector3(s * 0.27, 0.6, 0.04), Vector3(0.1, 0.1, 0.1), Vector2(1, 1))
	_crowd_mat = ShaderMaterial.new()
	_crowd_mat.shader = load("res://shaders/seyirci.gdshader")
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	var xfs: Array[Transform3D] = []
	for row in 4:
		for k in 42:
			if r.randf() > 0.72:
				continue
			var h := r.randf_range(0.88, 1.08)
			xfs.append(Transform3D(Basis(Vector3.UP, PI + r.randf_range(-0.25, 0.25)).scaled(Vector3(1, h, 1)), Vector3(-13.5 + k * 0.658 + r.randf_range(-0.08, 0.08), 0.5 + row * 0.42, CZ + 0.9 + row * 0.85 + 0.56)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, (ArenaSite.CROWD_COLORS[r.randi() % ArenaSite.CROWD_COLORS.size()] as Color).srgb_to_linear())
		mm.set_instance_custom_data(i, Color(r.randf(), pow(r.randf(), 1.6), r.randf(), 0))
	_crowd = MultiMeshInstance3D.new()
	_crowd.multimesh = mm
	_crowd.material_override = _crowd_mat
	_crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crowd.visible = false
	add_child(_crowd)


func crowd_count() -> int:
	return _crowd.multimesh.instance_count


## Maç başlıyor / bitti: kafesin kapısı kapanır, tribün dolar.
func set_match(v: bool) -> void:
	on = v
	_door.visible = v
	_door_shape.set_deferred("disabled", not v)
	_crowd.visible = v
	excite = 0.4 if v else 0.0
	if v and Sfx.inst and Sfx.inst.lib.has("crowd"):
		_loop.stream = Sfx.inst.lib["crowd"][0]
		_loop.play()
	else:
		_loop.stop()
	if not v:
		board("HALI SAHA")


func cheer(k: float) -> void:
	excite = clampf(excite + k, 0.0, 1.0)


func show_cup(v: bool) -> void:
	_cup.visible = v


func shake_net(east: bool) -> void:
	_net_t[1 if east else 0] = 1.0


func _process(delta: float) -> void:
	var lit := DayNightCycle.night > 0.08 and (on or _near())
	for l in _lights:
		l.visible = lit
		l.light_energy = 5.0 * DayNightCycle.night
	for s in 2:
		if _net_t[s] > 0.0:
			_net_t[s] = maxf(_net_t[s] - delta * 1.1, 0.0)
			var k := 1.0 if s == 1 else -1.0
			_nets[s].position.x = k * absf(sin(_net_t[s] * 16.0)) * 0.28 * _net_t[s] * _net_t[s]
	if on:
		excite = maxf(excite - delta * 0.3, 0.06)
		_crowd_mat.set_shader_parameter("cosku", excite)
		_loop.volume_db = lerpf(-20.0, -5.0, excite)


func _near() -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(CENTER) < 130.0
