class_name LunaparkSite
extends Node3D
## Lunapark (sabit yapı): şehrin kuzey sınırının hemen dışında, iki yük deposunun arasında. Kapı, meydan,
## hız treni Yıldırım, serbest düşüş kulesi, çarpışan arabalar, atış poligonu, atlıkarınca, ödül gişesi.
## Şehrin rastgele sayı üretecini ve map_rects listesini KULLANMAZ (yerleşimin parmak izi değişmesin).
## Yerel eksen: orijin kapının ortası, +X doğu, -Z içeri. Ölçüler tools/blender/lunapark.py ile AYNI olmalı.

const NAME := "Lunapark"
const DIR := "res://assets/models/lunapark/"
const X := 9.5 * City.BLOCK
const EDGE := City.ROAD_W * 0.5 + 1.0
const ORIGIN := Vector3(X, 0.0, -EDGE)
const CENTER := Vector3(X, 0.0, -EDGE - 24.0)
const GAP := 8.0                # sınır duvarındaki açıklığın yarısı
const HW := 60.0
const DEPTH := 101.0
const YARD_Z := -34.6           # meydanla trenin bahçesini ayıran çit
const STATION := Vector3(0, 0, -37.0)
const RINK := Vector3(-36, 0, -19)
const GALLERY := Vector3(18.5, 0, -6.5)
const CAROUSEL := Vector3(20, 0, -22)
const TOWER := Vector3(44, 0, -19)
const BOOTH := Vector3(-13, 0, -9)
const CANDY := Vector3(-13, 0, -26)
const PRIZE_CAR := Vector3(-5.2, 0.55, -3.2)
const CAGE_LAYER := 2           # araç katmanı: insan ve araç takılır, kamera takılmaz
## Meydanda dolaşanların yolları
const PATHS := [
	[Vector2(-1, -5), Vector2(-7, -16), Vector2(-17, -13), Vector2(-20, -28), Vector2(-8, -31), Vector2(4, -30), Vector2(6, -14)],
	[Vector2(3, -8), Vector2(10, -11), Vector2(27, -11), Vector2(33, -18), Vector2(30, -31), Vector2(12, -31.5), Vector2(8, -20)],
	[Vector2(0, -28), Vector2(-4, -12), Vector2(-9, -14.5), Vector2(-9, -30), Vector2(-24, -31.5), Vector2(-40, -31), Vector2(-22, -31)],
	[Vector2(35, -8), Vector2(52, -9), Vector2(53, -30), Vector2(33, -31), Vector2(34, -20)],
]
const BULBS := [Color(1.0, 0.82, 0.35), Color(1.0, 0.35, 0.3), Color(0.35, 0.85, 1.0), Color(0.5, 1.0, 0.5)]

static var _scenes := {}

var coaster: CoasterRide
var tower: DropTower
var rink: BumperRink
var gallery: ShootingGallery
var carousel: Carousel
var guests: Array[HumanModel] = []
var _legs: Array = []           # dolaşanlar: [yol, nokta, evre, hız, yer]
var _lights: Array[OmniLight3D] = []


static func build(c: City) -> LunaparkSite:
	var s := LunaparkSite.new()
	s.position = ORIGIN
	c.add_child(s)
	s._make(c)
	return s


## tint: "duvar" malzemesinin rengi (araba gövdesi, atın örtüsü, balon).
static func spawn(name_: String, tint := Color.WHITE) -> Node3D:
	if not _scenes.has(name_):
		_scenes[name_] = load(DIR + name_ + ".glb")
	var root: Node3D = (_scenes[name_] as PackedScene).instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(k)
			if m and m.resource_name.begins_with("isik"):
				mi.set_surface_override_material(k, BuildingKit.light_material())
			elif m and m.resource_name.begins_with("duvar"):
				mi.set_surface_override_material(k, HumanModel.mat(tint))
	return root


static func inside(p: Vector3) -> bool:
	return absf(p.x - X) < HW and p.z < -EDGE and p.z > -EDGE - DEPTH


func _put(name_: String, at: Vector3, yaw := 0.0) -> Node3D:
	var n := spawn(name_)
	n.position = at
	n.rotation.y = yaw
	add_child(n)
	return n


func _make(c: City) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var body := StaticBody3D.new()
	add_child(body)
	var cage := StaticBody3D.new()
	cage.collision_layer = CAGE_LAYER
	add_child(cage)
	_floor()
	_fences(c, body, cage)
	# kapı ve araç girmesin diye babalar
	_put("kapi", Vector3(0, 0, -1.6))
	for s: float in [-1.0, 1.0]:
		c._col_box(body, Vector3(s * 9.3, 3.0, -1.6), Vector3(2.5, 6.0, 2.5))
	for k in 6:
		var x := -6.5 + 2.6 * k
		c._cyl(ORIGIN + Vector3(x, 0, -6.4), 0.14, 0.95, Color(0.8, 0.1, 0.1) if k % 2 else Color(0.95, 0.9, 0.78), null, 220.0)
		c._col_box(body, Vector3(x, 0.6, -6.4), Vector3(0.34, 1.2, 0.34))
	for s: float in [-1.0, 1.0]:   # babaların iki yanı kapalı
		c._box(ORIGIN + Vector3(s * 9.3, 0.45, -6.4), Vector3(4.2, 0.9, 0.5), Color(0.06, 0.45, 0.48), null, 0.0, 300.0)
		c._col_box(body, Vector3(s * 9.3, 1.0, -6.4), Vector3(4.2, 2.0, 0.5))
		c._col_box(body, Vector3(s * 11.2, 1.0, -3.8), Vector3(0.4, 2.0, 5.2))
		c._box(ORIGIN + Vector3(s * 11.2, 0.45, -3.8), Vector3(0.4, 0.9, 5.2), Color(0.06, 0.45, 0.48), null, 0.0, 300.0)
	# hız treni
	var track := MeshInstance3D.new()
	track.mesh = CoasterTrack.build_mesh()
	var tm := StandardMaterial3D.new()
	tm.vertex_color_use_as_albedo = true
	tm.vertex_color_is_srgb = true
	tm.roughness = 0.5
	tm.metallic = 0.1
	track.material_override = tm
	add_child(track)
	_track_bulbs()
	_put("istasyon", STATION)
	c._col_box(body, STATION + Vector3(0, 0.65, 0), Vector3(26, 1.3, 4.0))
	c._col_box(cage, STATION + Vector3(0, 2.6, 1.9), Vector3(26, 2.6, 0.3))
	c._col_box(body, STATION + Vector3(0, 0.5, 2.7), Vector3(6.0, 1.0, 1.4))
	coaster = _ride(CoasterRide.new(), Vector3.ZERO) as CoasterRide
	# kule
	tower = _ride(DropTower.new(), TOWER) as DropTower
	c._col_cyl(body, TOWER, 3.0, 5.0)
	c._col_box(body, TOWER + Vector3(0, 22, 0), Vector3(1.9, 44, 1.9))
	# pist
	rink = _ride(BumperRink.new(), RINK) as BumperRink
	c._col_box(body, RINK + Vector3(0, 0.05, 0), Vector3(26, 0.1, 18))
	c._col_box(cage, RINK + Vector3(0, 1.0, 0), Vector3(24.7, 2.0, 16.7))
	c._col_box(body, RINK + Vector3(0, 4.8, 0), Vector3(26, 1.0, 18))
	gallery = _ride(ShootingGallery.new(), GALLERY, PI) as ShootingGallery
	c._col_box(body, GALLERY + Vector3(0, 1.8, 2.8), Vector3(8.2, 3.6, 5.6))
	carousel = _ride(Carousel.new(), CAROUSEL) as Carousel
	c._col_cyl(body, CAROUSEL, 6.9, 0.32)
	c._col_cyl(cage, CAROUSEL, 6.3, 3.0)
	# gişe ve pamuk şekerci
	_put("gise", BOOTH, PI * 0.5)
	c._col_box(body, BOOTH + Vector3(0, 1.6, 0), Vector3(3.0, 3.2, 4.4))
	_put("pamuk", CANDY, PI * 0.5)
	c._col_box(body, CANDY + Vector3(0, 0.8, 0), Vector3(1.1, 1.6, 2.0))
	for p: Vector3 in [Vector3(-9.5, 0, -19), Vector3(9.5, 0, -19), Vector3(-9.5, 0, -31.5), Vector3(9.5, 0, -31.5), Vector3(31, 0, -9), Vector3(31.5, 0, -28), Vector3(-20.5, 0, -31.5), Vector3(-50.5, 0, -31.5), Vector3(54, 0, -10)]:
		_put("lamba", p)
		c._col_box(body, p + Vector3(0, 1.0, 0), Vector3(0.4, 2.0, 0.4))
	for b: Array in [[Vector3(-10.2, 0, -21.5), PI * 0.5], [Vector3(10.2, 0, -28.8), -PI * 0.5], [Vector3(31.6, 0, -14.5), -PI * 0.5], [Vector3(-30, 0, -31.8), 0.0], [Vector3(-40, 0, -31.8), 0.0]]:
		_put("bank", b[0], b[1])
		c._col_box(body, (b[0] as Vector3) + Vector3(0, 0.4, 0), Vector3(0.6, 0.8, 1.8) if absf(sin(b[1])) > 0.5 else Vector3(1.8, 0.8, 0.6))
	_garlands()
	_texts()
	_night()
	# haritadaki izi
	var q := func(at: Vector3, size: Vector2, col: Color) -> void:
		c.sea_rects.append([Rect2(X + at.x - size.x * 0.5, -EDGE + at.z - size.y * 0.5, size.x, size.y), col])
	q.call(Vector3(0, 0, -DEPTH * 0.5), Vector2(HW * 2.0, DEPTH), Color(0.3, 0.44, 0.27))
	q.call(Vector3(0, 0, YARD_Z * 0.5), Vector2(HW * 2.0, -YARD_Z), Color(0.62, 0.53, 0.44))
	q.call(RINK, Vector2(26, 18), Color(0.1, 0.55, 0.58))
	q.call(STATION, Vector2(26, 6), Color(0.75, 0.16, 0.14))
	q.call(CAROUSEL, Vector2(12, 12), Color(0.85, 0.62, 0.2))
	q.call(TOWER, Vector2(6, 6), Color(0.75, 0.16, 0.14))
	for r: Array in [[Vector3(-10, 0, -95.5), Vector2(76, 1.6)], [Vector3(-20, 0, -74), Vector2(60, 1.6)], [Vector3(22, 0, -69.8), Vector2(60, 1.6)], [Vector3(6, 0, -53), Vector2(90, 1.6)], [Vector3(31.5, 0, -68), Vector2(1.6, 45)]]:
		q.call(r[0], r[1], Color(0.8, 0.25, 0.2))


func _ride(r: ParkRide, at: Vector3, yaw := 0.0) -> ParkRide:
	r.position = at
	r.rotation.y = yaw
	add_child(r)
	return r


func _plane(at: Vector3, size: Vector2, m: Material) -> void:
	var pm := PlaneMesh.new()
	pm.size = size
	pm.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _floor() -> void:
	# meydan: kare karo, araya serpilmiş koyu taşlar
	var r := RandomNumberGenerator.new()
	r.seed = 19
	var im := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for ty in 8:
		for tx in 8:
			var base := Color(0.6, 0.5, 0.41) if (tx + ty) % 2 else Color(0.66, 0.57, 0.47)
			base = base.lerp(Color(0.45, 0.24, 0.2), 0.55) if tx % 4 == 0 and ty % 4 == 0 else base
			base = base.darkened(r.randf_range(0.0, 0.09))
			for y in 16:
				for x in 16:
					im.set_pixel(tx * 16 + x, ty * 16 + y, base.darkened(0.22) if x == 0 or y == 0 else base.darkened(r.randf_range(0.0, 0.04)))
	im.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(im)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 0.95
	m.uv1_scale = Vector3(HW * 2.0 / 5.6, -YARD_Z / 5.6, 1)
	_plane(Vector3(0, 0.012, YARD_Z * 0.5 + 0.3), Vector2(HW * 2.0, -YARD_Z + 0.6), m)
	_plane(Vector3(0, 0.01, (YARD_Z - DEPTH) * 0.5), Vector2(HW * 2.0, DEPTH + YARD_Z), FightClub._mat(Color(0.2, 0.3, 0.13)))
	# rayın altındaki çakıl
	var gravel := FightClub._mat(Color(0.47, 0.44, 0.39))
	_plane(Vector3(-2, 0.016, -40.2), Vector2(66, 4.4), gravel)
	_plane(Vector3(31.5, 0.016, -66), Vector2(4.4, 48), gravel)
	_plane(Vector3(-10, 0.014, -53), Vector2(76, 3.6), gravel)
	_plane(Vector3(-4, 0.014, -72), Vector2(50, 8), gravel)


func _fences(c: City, body: StaticBody3D, cage: StaticBody3D) -> void:
	var red := Color(0.78, 0.1, 0.09)
	var cream := Color(0.95, 0.9, 0.78)
	# dış çit: kırmızı-krem dikey tahtalar
	var run := func(a: Vector3, b: Vector3) -> void:
		var along := (b - a).normalized()
		var n := int(a.distance_to(b) / 3.0)
		var step := a.distance_to(b) / n
		for k in n:
			var p := a + along * step * (k + 0.5)
			var size := Vector3(step, 2.3, 0.14) if absf(along.x) > 0.5 else Vector3(0.14, 2.3, step)
			c._box(ORIGIN + p + Vector3(0, 1.2, 0), size, red if k % 2 else cream, null, 0.0, 700.0)
		var mid := (a + b) * 0.5
		var full := Vector3(a.distance_to(b), 0.14, 0.26) if absf(along.x) > 0.5 else Vector3(0.26, 0.14, a.distance_to(b))
		c._box(ORIGIN + mid + Vector3(0, 2.42, 0), full, Color(0.05, 0.42, 0.45), null, 0.0, 700.0)
		c._col_box(body, mid + Vector3(0, 2.5, 0), Vector3(full.x, 5.0, full.z).max(Vector3(0.4, 5.0, 0.4)))
	run.call(Vector3(-HW, 0, -0.4), Vector3(-HW, 0, -DEPTH))
	run.call(Vector3(HW, 0, -0.4), Vector3(HW, 0, -DEPTH))
	run.call(Vector3(-HW, 0, -DEPTH), Vector3(HW, 0, -DEPTH))
	# trenin bahçesi: alçak parmaklık (kamera takılmaz)
	for s: float in [-1.0, 1.0]:
		var x0 := 13.0
		for h: float in [0.35, 1.15]:
			c._box(ORIGIN + Vector3(s * (x0 + HW) * 0.5, h, YARD_Z), Vector3(HW - x0, 0.07, 0.07), Color(0.05, 0.42, 0.45), null, 0.0, 260.0)
		for k in 48:
			c._box(ORIGIN + Vector3(s * (x0 + k * (HW - x0) / 47.0), 0.68, YARD_Z), Vector3(0.1, 1.3, 0.06), cream if k % 2 else red, null, 0.0, 180.0)
		c._col_box(cage, Vector3(s * (x0 + HW) * 0.5, 3.0, YARD_Z), Vector3(HW - x0, 6.0, 0.4))


## Ampuller: MultiMesh, her biri kendi renginde parlar.
func _bulb_mesh(pts: PackedVector3Array, size: float, far: float) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	bm.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = bm
	mm.instance_count = pts.size()
	for i in pts.size():
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, 0.785), pts[i]))
		mm.set_instance_color(i, (BULBS[i % BULBS.size()] as Color).srgb_to_linear())
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = far
	add_child(mi)


func _track_bulbs() -> void:
	var pts := PackedVector3Array()
	var s := 0.0
	while s < CoasterTrack.length:
		var x := CoasterTrack.at(s)
		for k: float in [-1.0, 1.0]:
			pts.append(x * Vector3(k * 0.24, -0.62, 0))
		s += 2.5
	_bulb_mesh(pts, 0.16, 900.0)


## Lambadan lambaya sarkan ampul dizileri.
func _garlands() -> void:
	var pts := PackedVector3Array()
	var h := 4.6
	for g: Array in [[Vector3(-8.6, 6.2, -2), Vector3(-9.5, h, -19)], [Vector3(8.6, 6.2, -2), Vector3(9.5, h, -19)], [Vector3(-9.5, h, -19), Vector3(9.5, h, -19)],
			[Vector3(-9.5, h, -19), Vector3(-9.5, h, -31.5)], [Vector3(9.5, h, -19), Vector3(9.5, h, -31.5)], [Vector3(-9.5, h, -31.5), Vector3(9.5, h, -31.5)],
			[Vector3(-9.5, h, -31.5), Vector3(-20.5, h, -31.5)], [Vector3(31, h, -9), Vector3(31.5, h, -28)], [Vector3(31, h, -9), Vector3(54, h, -10)], [Vector3(-9.5, h, -19), Vector3(9.5, h, -31.5)]]:
		var a: Vector3 = g[0]
		var b: Vector3 = g[1]
		var n := int(a.distance_to(b) / 0.8)
		for k in n + 1:
			var t := float(k) / n
			pts.append(a.lerp(b, t) - Vector3(0, 4.0 * t * (1.0 - t) * a.distance_to(b) * 0.05, 0))
	_bulb_mesh(pts, 0.13, 260.0)


func _label(text: String, at: Vector3, h: float, col: Color, yaw := 0.0, max_w := 0.0, far := 200.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = Ui.DAR
	l.font_size = 140
	l.pixel_size = h / 140.0 * 1.35
	if max_w > 0.0:
		l.pixel_size = minf(l.pixel_size, max_w / maxf(Ui.text_w(Ui.DAR, text, 140), 1.0))
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.visibility_range_end = far
	l.position = at
	l.rotation.y = yaw
	add_child(l)
	return l


func _texts() -> void:
	var gold := Color(1.0, 0.86, 0.45)
	# kemer boyunca harf harf
	var word := "LUNAPARK"
	for side: float in [-1.0, 1.0]:
		for k in word.length():
			var x := (-4.9 + 9.8 * k / (word.length() - 1.0)) * side
			var u := x / 8.2
			var l := _label(word[k], Vector3(x, 5.8 + 1.35 * (1.0 - u * u) * 1.125, -1.6 + side * 0.17), 1.25, gold, 0.0 if side > 0.0 else PI, 0.0, 480.0)
			l.rotation.z = atan(-2.0 * 1.35 * 1.125 * u / 8.2) * side
	_label("YILDIRIM", STATION + Vector3(0, 5.82, 2.78), 1.1, gold, 0.0, 9.6, 320.0)
	_label("SERBEST DÜŞÜŞ", TOWER + Vector3(-3.6, 2.6, 0), 0.6, gold, -PI * 0.5, 0.0)
	_label("ÇARPIŞAN ARABALAR", RINK + Vector3(13.42, 4.84, 0), 0.62, gold, PI * 0.5, 12.0)
	_label("ÇARPIŞAN ARABALAR", RINK + Vector3(0, 4.84, 9.42), 0.62, gold, 0.0, 12.0)
	_label("ATIŞ POLİGONU", GALLERY + Vector3(0, 4.2, -0.93), 0.62, gold, PI, 4.8)
	_label("ÖDÜL GİŞESİ", BOOTH + Vector3(1.75, 3.65, 0), 0.55, gold, PI * 0.5, 3.5)
	_label("PAMUK ŞEKER", CANDY + Vector3(0.47, 0.87, 0), 0.24, Color(0.8, 0.15, 0.35), PI * 0.5, 1.6, 60.0)


func _night() -> void:
	for a: Array in [[Vector3(0, 6.0, -8), 17.0, Color(1.0, 0.8, 0.5)], [Vector3(0, 5.0, -26), 18.0, Color(1.0, 0.78, 0.5)], [RINK + Vector3(0, 3.8, 0), 17.0, Color(0.85, 0.95, 1.0)],
			[CAROUSEL + Vector3(-8, 4.5, 0), 15.0, Color(1.0, 0.75, 0.45)], [GALLERY + Vector3(0, 3.2, -0.4), 9.0, Color(1.0, 0.9, 0.7)], [TOWER + Vector3(-5, 4, 3), 15.0, Color(0.6, 0.9, 1.0)], [STATION + Vector3(0, 4.2, -1), 14.0, Color(1.0, 0.85, 0.6)]]:
		var l := OmniLight3D.new()
		l.position = a[0]
		l.omni_range = a[1]
		l.light_color = a[2]
		l.omni_attenuation = 0.9
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lights.append(l)


# ---------------------------------------------------------------- insanlar

func rides() -> Array[ParkRide]:
	return [coaster, tower, rink, gallery, carousel]


## Görevliler ve meydandaki müşteriler; her karede biri kurulur (takılma olmasın).
func people() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 2626
	for a: Array in [[BOOTH + Vector3(0.35, 0.15, 0.2), PI * 0.5], [CANDY + Vector3(-1.2, 0.0, 0), PI * 0.5], [Vector3(-5.5, 1.32, -37.4), PI], [GALLERY + Vector3(3.0, 0.1, 1.4), PI]]:
		var m := _person(r)
		m.position = a[0]
		m.rotation.y = float(a[1]) + PI
		m.walk_pose(0.0, 0.0)
		await get_tree().process_frame
	for k in 9:
		var m := _person(r)
		guests.append(m)
		var path := k % PATHS.size()
		var i := r.randi() % (PATHS[path] as Array).size()
		_legs.append([path, i, r.randf() * TAU, r.randf_range(0.95, 1.35), PATHS[path][i] as Vector2 + Vector2(r.randf_range(-0.6, 0.6), r.randf_range(-0.6, 0.6))])
		m.rotation.y = r.randf() * TAU
		if k % 3 == 0:
			var b := spawn("balon", [Color(0.9, 0.15, 0.2), Color(0.15, 0.5, 0.9), Color(1.0, 0.75, 0.1)][k / 3])
			b.position = Vector3(0.32, 0.95, -0.1)
			m.add_child(b)
		await get_tree().process_frame


func _person(r: RandomNumberGenerator) -> HumanModel:
	var m := HumanModel.new()
	m.randomize_look(r)
	add_child(m)
	m.build_model()
	m.limit_range(120.0)
	return m


func stroll(delta: float) -> void:
	for k in guests.size():
		var g: Array = _legs[k]
		var at: Vector2 = g[4]
		var to: Vector2 = PATHS[g[0]][g[1]]
		if at.distance_to(to) < 0.8:
			g[1] = (int(g[1]) + 1) % (PATHS[g[0]] as Array).size()
			continue
		var d := (to - at).normalized()
		g[4] = at + d * float(g[3]) * delta
		g[2] = fposmod(float(g[2]) + float(g[3]) * delta * HumanModel.stride(g[3]), TAU)
		var m := guests[k]
		m.position = Vector3(at.x, 0.02, at.y)
		m.rotation.y = lerp_angle(m.rotation.y, atan2(-d.x, -d.y), 1.0 - exp(-delta * 4.0))
		m.walk_pose(g[2], g[3])


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var lit := DayNightCycle.night > 0.08 and cam != null and cam.global_position.distance_to(CENTER) < 150.0
	for l in _lights:
		l.visible = lit
		l.light_energy = 2.6 * DayNightCycle.night
