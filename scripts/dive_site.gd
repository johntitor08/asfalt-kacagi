class_name DiveSite
extends Node3D
## Derin Mavi: boğazın ortasındaki derin çukur ve üstündeki dalış istasyonu. Denizin geri kalanı 3 m'dir, dalınabilen
## tek yer burasıdır. Dip çarpışması ve istasyon şehirle birlikte kurulur (rastgele sayı üretecini ve map_rects'i
## KULLANMAZ: yerleşimin parmak izi değişmesin). Dipte görünen her şey (batık, tapınak, mercanlar, yosun, balıklar,
## kaplumbağa) oyuncu yaklaşınca parça parça kurulur ve yalnızca kamera suyun altındayken çizilir.

const DIR := "res://assets/models/dalis/"
const C := Vector3(1800.0, 0.0, 560.0)
const RX := 92.0
const RZ := 82.0
const PIT := Rect2(C.x - 101.0, C.z - 91.0, 202.0, 182.0)
const EDGE := 0.9                         # dalgıç bundan öteye itilir (1: çukurun kenarı)
const FLOOR := -24.0
const WRECK := Vector2(8.0, 6.0)          # C'ye göre
const TEMPLE := Vector2(-42.0, 24.0)
const TEMPLE_Y := -18.0
const DECK := Vector3(C.x - 16.0, Marina.DECK_Y, C.z - 27.0)
const SHOP := Vector3(DECK.x - 5.6, Marina.DECK_Y, DECK.z + 0.4)
const BOAT := Vector3(DECK.x + 2.0, 0.0, DECK.z + 7.4)
const CELL := 4.0
const APRON := 36.0
const SCHOOLS := [
	# [C'ye göre yer, tür, sayı, yarıçap, hız, kat, boy]
	[Vector3(10, -14.5, 2), 1, 46, 9.0, 0.32, 4.0, 0.42],
	[Vector3(-34, -11.0, 14), 2, 40, 6.0, -0.36, 3.0, 0.3],
	[Vector3(-8, -8.0, -34), 3, 26, 5.0, 0.4, 2.4, 0.38],
	[Vector3(46, -13.0, -14), 1, 36, 7.0, -0.3, 3.0, 0.36],
	[Vector3(20, -19.5, 34), 2, 34, 5.0, 0.42, 2.0, 0.26],
	[Vector3(-20, -6.0, -20), 3, 22, 4.5, -0.45, 1.6, 0.3],
]

static var _scenes := {}
static var _mats := {}
static var sun := 1.0                     # güneşin su altındaki gücü (Dive.tint)

var under: Node3D                         # yalnızca su altında çizilenler
var ready_now := false
var safe_xf := Transform3D()
var _waking := false
var _body: StaticBody3D
var _turtle: Node3D
var _flip := {}
var _t := 0.0
var _school_mats: Array[ShaderMaterial] = []


static func build(c: City) -> DiveSite:
	var d := DiveSite.new()
	c.add_child(d)
	d._floor()
	d._station(c)
	c.sea_circles.append([Vector2(C.x, C.z), 84.0, Color(0.07, 0.17, 0.28)])
	c.sea_circles.append([Vector2(C.x, C.z), 52.0, Color(0.045, 0.12, 0.22)])
	return d


# ---------------------------------------------------------------- dip

## 0 ortada, 1 çukurun kenarında.
static func rim(x: float, z: float) -> float:
	var d := Vector2((x - C.x) / RX, (z - C.z) / RZ)
	var a := atan2(d.y, d.x)
	return d.length() * (1.0 + 0.05 * sin(a * 3.0 + 1.0) + 0.035 * sin(a * 5.0 + 2.0))


static func inside(p: Vector3, k := EDGE) -> bool:
	return PIT.has_point(Vector2(p.x, p.z)) and rim(p.x, p.z) < k


static func floor_y(x: float, z: float) -> float:
	var r := rim(x, z)
	if r >= 1.0:
		return City.SEABED
	var h := City.SEABED - 14.0 * smoothstep(1.0, 0.66, r) - 7.0 * smoothstep(0.7, 0.22, r)
	h += (sin(x * 0.13 + 1.0) * cos(z * 0.11) * 0.9 + sin(x * 0.31 + z * 0.23) * 0.35) * smoothstep(1.0, 0.8, r)
	var at := Vector2(x - C.x, z - C.z)
	h = lerpf(h, FLOOR, 1.0 - smoothstep(17.0, 28.0, at.distance_to(WRECK)))
	h = lerpf(h, TEMPLE_Y, 1.0 - smoothstep(9.0, 17.0, at.distance_to(TEMPLE)))
	return minf(h, City.SEABED)


static func on_floor(x: float, z: float) -> Vector3:
	return Vector3(C.x + x, floor_y(C.x + x, C.z + z), C.z + z)


func _floor() -> void:
	_body = StaticBody3D.new()
	add_child(_body)
	under = Node3D.new()
	under.visible = false
	add_child(under)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := PIT.grow(APRON)
	var nx := ceili(r.size.x / CELL)
	var nz := ceili(r.size.y / CELL)
	var hs := PackedFloat32Array()
	for j in nz + 1:
		for i in nx + 1:
			hs.append(floor_y(r.position.x + i * CELL, r.position.y + j * CELL))
	for j in nz:
		for i in nx:
			var x := r.position.x + i * CELL
			var z := r.position.y + j * CELL
			var q := [Vector3(x, hs[j * (nx + 1) + i], z), Vector3(x + CELL, hs[j * (nx + 1) + i + 1], z),
				Vector3(x + CELL, hs[(j + 1) * (nx + 1) + i + 1], z + CELL), Vector3(x, hs[(j + 1) * (nx + 1) + i], z + CELL)]
			for t: Array in ([[0, 1, 2], [0, 2, 3]] if (i + j) % 2 == 0 else [[0, 1, 3], [1, 2, 3]]):
				var n: Vector3 = (q[t[2]] - q[t[0]]).cross(q[t[1]] - q[t[0]]).normalized()
				var k := fposmod(sin(i * 12.9 + j * 78.2 + int(t[0]) * 3.1) * 43758.5, 1.0)
				var sand := Color(0.80, 0.73, 0.55).lerp(Color(0.62, 0.62, 0.52), smoothstep(0.3, 1.0, sin(x * 0.07) * cos(z * 0.09)))
				var c := sand.lerp(Color(0.45, 0.46, 0.45), smoothstep(0.93, 0.8, n.y)).darkened(k * 0.09)
				st.set_normal(n)
				st.set_color(c)
				for v: int in t:
					st.add_vertex(q[v])
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = ground_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	under.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	_body.add_child(cs)


# ---------------------------------------------------------------- malzemeler ve modeller

static func ground_mat() -> ShaderMaterial:
	if not _mats.has("zemin"):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/su_alti.gdshader")
		m.set_shader_parameter("boyali", true)
		_mats["zemin"] = m
	return _mats["zemin"]


static func plant_mat() -> ShaderMaterial:
	if not _mats.has("yosun"):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/yosun.gdshader")
		_mats["yosun"] = m
	return _mats["yosun"]


## Bütün dalış modelleri aynı paletle üretilir: tek malzeme yeter.
static func model_mat(tex: Texture2D = null) -> ShaderMaterial:
	if not _mats.has("model"):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/su_alti.gdshader")
		m.set_shader_parameter("palet", tex)
		_mats["model"] = m
	return _mats["model"]


static func palette_of(mi: MeshInstance3D) -> Texture2D:
	return (mi.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture


## wet: su altı malzemesiyle (ışık oyunlu); değilse modelin kendi malzemesi kalır.
static func spawn(name_: String, wet := true) -> Node3D:
	if not _scenes.has(name_):
		_scenes[name_] = load(DIR + name_ + ".glb")
	var root: Node3D = (_scenes[name_] as PackedScene).instantiate()
	if wet:
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = model_mat(palette_of(mi))
	return root


static func mesh_of(name_: String) -> Mesh:
	var n := spawn(name_)
	var m: Mesh = (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	n.free()
	return m


## Güneşin gücünü bütün su altı malzemelerine yazar.
static func set_sun(k: float) -> void:
	if absf(k - sun) < 0.004:
		return
	sun = k
	for m: ShaderMaterial in _mats.values():
		m.set_shader_parameter("isik", k)


# ---------------------------------------------------------------- istasyon (su üstü)

func _station(c: City) -> void:
	var body := c._body()
	Marina._deck(c, body, DECK, Vector2(14.0, 9.0))
	for x: float in [-6.0, -2.0, 2.0, 6.0]:    # yüzer dubalar
		c._cyl(Vector3(DECK.x + x, -0.75, DECK.z - 3.6), 0.55, 1.0, Color(0.16, 0.3, 0.42), null, 260.0)
		c._cyl(Vector3(DECK.x + x, -0.75, DECK.z + 3.6), 0.55, 1.0, Color(0.16, 0.3, 0.42), null, 260.0)
	var h := DECK + Vector3(-3.4, 0.0, -2.9)
	var navy := Color(0.05, 0.24, 0.42)
	c._box(h + Vector3(0, 1.3, 0), Vector3(5.4, 2.6, 2.6), Color(0.93, 0.93, 0.9), body, 0.0, 0.0)
	c._box(h + Vector3(0, 0.35, 0), Vector3(5.5, 0.7, 2.7), navy, null, 0.0, 0.0)
	c._box(h + Vector3(0, 2.7, 0.3), Vector3(6.0, 0.16, 3.7), Color(0.86, 0.18, 0.13), null, 0.0, 0.0)
	c._box(h + Vector3(0, 1.5, 1.31), Vector3(2.4, 1.1, 0.06), Color(0.1, 0.14, 0.18), null, 0.0, 300.0)
	c._box(h + Vector3(0, 0.93, 1.5), Vector3(2.8, 0.1, 0.6), Color(0.8, 0.82, 0.84), null, 0.0, 300.0)
	Marina._label(c, "DERİN MAVİ DALIŞ", h + Vector3(0, 2.33, 1.36), 0.0, 84, navy)
	for k in 5:                               # tüp rafı
		var t := DECK + Vector3(0.6 + k * 0.42, 0.0, -3.9)
		c._cyl(t, 0.15, 0.95, [Color(0.98, 0.78, 0.1), Color(0.2, 0.55, 0.75)][k % 2], null, 160.0)
		c._cyl(t + Vector3(0, 0.95, 0), 0.06, 0.14, Color(0.2, 0.2, 0.22), null, 120.0)
	c._box(DECK + Vector3(1.45, 0.62, -4.12), Vector3(2.5, 0.08, 0.08), Color(0.25, 0.27, 0.3), null, 0.0, 160.0)
	var f := DECK + Vector3(6.3, 0.0, -3.9)   # dalış bayrağı: kırmızı, beyaz çapraz şerit
	c._cyl(f, 0.05, 5.2, Color(0.88, 0.88, 0.86), null, 0.0)
	c._box(f + Vector3(0.85, 4.6, 0), Vector3(1.6, 1.1, 0.04), Color(0.86, 0.1, 0.08), null, 0.0, 0.0)
	c._inst(c._box_mesh, Transform3D(Basis(Vector3.BACK, -0.6) * Basis.from_scale(Vector3(1.86, 0.26, 0.05)), f + Vector3(0.85, 4.6, 0)), Color(0.96, 0.96, 0.94), 0.0)
	Marina._lamp(c, DECK + Vector3(6.4, 0.0, 3.9))
	for s: float in [-0.35, 0.35]:            # suya inen merdiven
		c._box(DECK + Vector3(7.1, -0.35, s), Vector3(0.07, 2.4, 0.07), Color(0.75, 0.78, 0.8), null, 0.0, 120.0)
	for k in 4:
		c._box(DECK + Vector3(7.1, -1.3 + k * 0.45, 0), Vector3(0.05, 0.05, 0.7), Color(0.75, 0.78, 0.8), null, 0.0, 120.0)


# ---------------------------------------------------------------- su altı

## Dibi kurar; now: hepsi aynı karede (testler), yoksa her parça ayrı karede.
func wake(now := false) -> void:
	if ready_now or (_waking and not now):
		return
	_waking = true
	var r := RandomNumberGenerator.new()
	r.seed = 4417
	for step: Callable in [_wreck, _temple, _rope, _corals.bind(r), _rocks.bind(r), _plants.bind(r), _fish.bind(r), _rays.bind(r), _make_turtle]:
		if ready_now:
			return
		step.call()
		if not now:
			await get_tree().process_frame
	ready_now = true


func _put(n: Node3D, p: Vector3, yaw := 0.0, k := 1.0) -> Node3D:
	n.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * k), p)
	under.add_child(n)
	return n


func _solid(n: Node3D) -> void:
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "enkaz":
			continue
		var cs := CollisionShape3D.new()
		var sh := mi.mesh.create_trimesh_shape()
		sh.backface_collision = true
		cs.shape = sh
		cs.transform = global_transform.affine_inverse() * mi.global_transform
		_body.add_child(cs)


func _wreck() -> void:
	var w := _put(spawn("batik"), on_floor(WRECK.x, WRECK.y))
	_solid(w)
	var at := (w.find_child("kasa_yeri", true, false) as Node3D).global_transform.orthonormalized()
	at.origin.y = floor_y(at.origin.x, at.origin.z) - 0.06  # kuma oturur, gemiyle birlikte hafif yan yatar
	safe_xf = Transform3D(Basis(Vector3.UP, at.basis.get_euler().y) * Basis(Vector3.BACK, -0.12), at.origin)
	_put(spawn("capa"), on_floor(WRECK.x - 11.0, WRECK.y - 15.0) + Vector3(0, -0.3, 0), 0.7).rotate_object_local(Vector3.RIGHT, -0.5)


func _pillar(name_: String, x: float, z: float, h: float, lying := false) -> void:
	var p := on_floor(TEMPLE.x + x, TEMPLE.y + z)
	var n := _put(spawn(name_), p + Vector3(0, 0.45 if lying else -0.12, 0), x * 0.7)
	if lying:
		n.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.62
	sh.height = h
	cs.shape = sh
	cs.transform = n.transform.orthonormalized() * Transform3D(Basis(), Vector3(0, h * 0.5, 0))
	_body.add_child(cs)


func _temple() -> void:
	for k in 4:
		_pillar("sutun_1" if k in [0, 1, 3] else "sutun_2", -7.5 + k * 5.0, -4.0, 5.0 if k != 2 else 2.6)
	for k in 4:
		_pillar("sutun_2" if k in [0, 2] else "sutun_1", -7.5 + k * 5.0, 4.5, 2.6 if k in [0, 2] else 5.0)
	_pillar("sutun_1", 1.0, 9.0, 5.0, true)
	var top := on_floor(TEMPLE.x - 5.0, TEMPLE.y - 4.0)
	var a := _put(spawn("alinlik"), top + Vector3(0, 4.98, 0))
	_solid(a)
	var b := _put(spawn("alinlik"), on_floor(TEMPLE.x + 9.5, TEMPLE.y + 1.0) + Vector3(0, 0.1, 0), 1.2)
	b.rotate_object_local(Vector3.RIGHT, -0.5)
	_solid(b)


## İstasyondan batığa inen halat.
func _rope() -> void:
	var a := Vector3(DECK.x + 7.0, -0.4, DECK.z + 3.0)
	var b := on_floor(WRECK.x - 9.0, WRECK.y - 13.0)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.035
	cm.bottom_radius = 0.035
	cm.height = a.distance_to(b)
	cm.radial_segments = 6
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.85, 0.3)
	cm.material = m
	mi.mesh = cm
	var up := (a - b).normalized()
	var side := up.cross(Vector3.FORWARD).normalized()
	mi.transform = Transform3D(Basis(side, up, side.cross(up)), (a + b) * 0.5)
	under.add_child(mi)


func _many(mesh: Mesh, xfs: Array, mat: Material, far := 60.0) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.set_meta("uzak", far)
	under.add_child(mi)
	return mi


## Çukurun içinde rastgele bir yer (C'ye göre); batığın ve tapınağın ortası boş kalır.
func _spot(r: RandomNumberGenerator, r0: float, r1: float) -> Vector2:
	for k in 60:
		var a := r.randf() * TAU
		var d := sqrt(r.randf_range(r0 * r0, r1 * r1))
		var p := Vector2(cos(a) * RX, sin(a) * RZ) * d
		if absf((p - WRECK).x) > 8.5 or absf((p - WRECK).y) > 21.0:
			if absf((p - TEMPLE).x) > 11.0 or absf((p - TEMPLE).y) > 7.0:
				return p
	return Vector2(0, -50)


func _corals(r: RandomNumberGenerator) -> void:
	for k in 4:
		var xfs: Array = []
		for j in 11:                          # kümeler hâlinde
			var c := _spot(r, 0.3, 0.84)
			for i in r.randi_range(2, 5):
				var p := c + Vector2(r.randf_range(-3.0, 3.0), r.randf_range(-3.0, 3.0))
				var s := r.randf_range(0.8, 2.1)
				xfs.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * s), on_floor(p.x, p.y) - Vector3(0, 0.08, 0)))
		for i in 7:                           # tapınağın ve batığın çevresi
			var o := TEMPLE + Vector2(r.randf_range(-10, 10), r.randf_range(-7, 11)) if i % 2 else WRECK + Vector2(r.randf_range(-9, 9), -21.0 + r.randf_range(-3, 3))
			xfs.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.7, 1.5)), on_floor(o.x, o.y) - Vector3(0, 0.06, 0)))
		var m := mesh_of("mercan_%d" % (k + 1))
		_many(m, xfs, model_mat())


func _rocks(r: RandomNumberGenerator) -> void:
	for k in 2:
		var xfs: Array = []
		for j in 26:
			var p := _spot(r, 0.3, 0.92)
			var s := r.randf_range(0.6, 2.6)
			var at := on_floor(p.x, p.y) - Vector3(0, 0.25 * s, 0)
			xfs.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s, s * r.randf_range(0.7, 1.2), s)), at))
			if s > 1.3:
				var cs := CollisionShape3D.new()
				var sh := SphereShape3D.new()
				sh.radius = 1.05 * s
				cs.shape = sh
				cs.position = at + Vector3(0, 0.45 * s, 0)
				_body.add_child(cs)
		_many(mesh_of("kaya_%d" % (k + 1)), xfs, model_mat())


static func _kelp_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := Color(0.32, 0.45, 0.2)
	var top := Color(0.62, 0.68, 0.25)
	var put := func(p: Vector3, n: Vector3) -> void:
		st.set_normal(n)
		st.set_uv(Vector2(0, clampf(p.y, 0.0, 1.0)))
		st.set_color(low.lerp(top, clampf(p.y, 0.0, 1.0)))
		st.add_vertex(p)
	var segs := 11
	for i in segs:
		var y0 := float(i) / segs
		var y1 := float(i + 1) / segs
		for s: float in [0.0, 1.0]:           # sap: çapraz iki şerit
			var d := Vector3(0.03, 0, 0) if s == 0.0 else Vector3(0, 0, 0.03)
			var n := d.cross(Vector3.UP).normalized()
			for q: Vector3 in [Vector3(0, y0, 0) - d, Vector3(0, y0, 0) + d, Vector3(0, y1, 0) + d, Vector3(0, y0, 0) - d, Vector3(0, y1, 0) + d, Vector3(0, y1, 0) - d]:
				put.call(q, n)
		if i == 0:
			continue
		for side: float in [0.0, PI]:         # yapraklar
			var a := i * 1.9 + side
			var o := Vector3(cos(a), 0, sin(a))
			var w := Vector3(-sin(a), 0, cos(a)) * 0.07
			var base := Vector3(0, y0, 0)
			var mid := base + o * 0.24 + Vector3(0, 0.02, 0)
			var tip := base + o * 0.62 + Vector3(0, 0.055, 0)
			for q: Vector3 in [base, mid - w, mid + w, mid - w, tip, mid + w]:
				put.call(q, Vector3(o.x * 0.3, 1, o.z * 0.3).normalized())
	return st.commit()


static func _grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 7:
		var a := k * 2.4
		var o := Vector3(cos(a), 0, sin(a)) * (0.05 + 0.035 * k)
		var w := Vector3(-sin(a), 0, cos(a)) * 0.035
		var tip := o * 2.2 + Vector3(0, 0.7 + 0.3 * sin(k * 1.7), 0)
		var n := o.normalized()
		for q: Array in [[o - w, 0.0], [o + w, 0.0], [tip, tip.y]]:
			st.set_normal(n)
			st.set_uv(Vector2(0, q[1]))
			st.set_color(Color(0.25, 0.5, 0.26).lerp(Color(0.5, 0.72, 0.32), q[1]))
			st.add_vertex(q[0])
	return st.commit()


func _plants(r: RandomNumberGenerator) -> void:
	var kelp: Array = []
	for k in 190:                             # doğudaki yosun ormanı ve kenarlarda öbekler
		var p := Vector2(r.randf_range(36.0, 70.0), r.randf_range(-38.0, 30.0)) if k < 130 else _spot(r, 0.62, 0.86)
		if rim(C.x + p.x, C.z + p.y) > 0.88:
			continue
		var at := on_floor(p.x, p.y)
		var h := minf(r.randf_range(4.0, 10.0), -at.y - 2.0)
		if h > 1.5:
			kelp.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(1.5, h, 1.5)), at - Vector3(0, 0.1, 0)))
	_many(_kelp_mesh(), kelp, plant_mat())
	var grass: Array = []
	for k in 70:
		var c := _spot(r, 0.25, 0.9)
		for i in 14:
			var p := c + Vector2(r.randfn(0.0, 2.2), r.randfn(0.0, 2.2))
			var s := r.randf_range(0.6, 1.5)
			grass.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * s), on_floor(p.x, p.y) - Vector3(0, 0.05, 0)))
	_many(_grass_mesh(), grass, plant_mat())


func _fish(r: RandomNumberGenerator) -> void:
	for s: Array in SCHOOLS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh_of("balik_%d" % s[1])
		mm.instance_count = s[2]
		for i in int(s[2]):
			mm.set_instance_transform(i, Transform3D())
			mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), r.randf(), r.randf()))
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/balik_surusu.gdshader")
		m.set_shader_parameter("palet", model_mat().get_shader_parameter("palet"))
		m.set_shader_parameter("yaricap", s[3])
		m.set_shader_parameter("hiz", s[4])
		m.set_shader_parameter("kat", s[5])
		m.set_shader_parameter("boy", s[6])
		_school_mats.append(m)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.position = C + (s[0] as Vector3)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var b := float(s[3]) + 4.0
		mi.custom_aabb = AABB(Vector3(-b, -5, -b), Vector3(b * 2.0, 10.0, b * 2.0))
		under.add_child(mi)


func _rays(r: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for d: Vector3 in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
		var a := -d * 0.5
		var b := d * 0.5
		var dn := Vector3(0, -1, 0)
		for q: Array in [[a, 0, 0], [b, 1, 0], [b * 1.7 + dn, 1, 1], [a, 0, 0], [b * 1.7 + dn, 1, 1], [a * 1.7 + dn, 0, 1]]:
			st.set_uv(Vector2(q[1], q[2]))
			st.add_vertex(q[0])
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/isik_huzmesi.gdshader")
	_mats["huzme"] = m
	var xfs: Array = []
	for k in 34:
		var p := _spot(r, 0.0, 0.8) if k > 8 else Vector2(r.randf_range(-14, 22), r.randf_range(-20, 28))
		var tilt := Basis(Vector3(0.6, 0, 0.8), 0.24)
		xfs.append(Transform3D(tilt * Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(r.randf_range(1.6, 4.5), r.randf_range(15.0, 23.0), r.randf_range(1.6, 4.5))), C + Vector3(p.x, -0.1, p.y)))
	_many(st.commit(), xfs, m)


func _make_turtle() -> void:
	_turtle = _put(spawn("kaplumbaga"), C + Vector3(0, -9, 0), 0.0, 1.3)
	for n: String in ["yuzgec_on_sol", "yuzgec_on_sag", "yuzgec_arka_sol", "yuzgec_arka_sag"]:
		_flip[n] = _turtle.find_child(n, true, false)


func _turtle_at(t: float) -> Vector3:
	var a := t * 0.042
	return C + Vector3(cos(a) * 34.0 - 6.0, -9.5 + sin(a * 3.0) * 2.5, sin(a) * 26.0 - 4.0 + sin(a * 2.0) * 7.0)


## Yalnızca su altındayken çağrılır.
func animate(delta: float, diver: Vector3) -> void:
	_t += delta
	for m in _school_mats:
		m.set_shader_parameter("dalgic", diver)
		m.set_shader_parameter("isik", sun)
	if _turtle == null:
		return
	var p := _turtle_at(_t)
	var f := (_turtle_at(_t + 0.4) - p).normalized()
	_turtle.transform = Transform3D(Basis.looking_at(f, Vector3.UP).scaled(Vector3.ONE * 1.3), p)
	var s := sin(_t * 1.9)
	(_flip["yuzgec_on_sol"] as Node3D).rotation = Vector3(cos(_t * 1.9) * 0.25, 0, -s * 0.6 - 0.1)
	(_flip["yuzgec_on_sag"] as Node3D).rotation = Vector3(cos(_t * 1.9) * 0.25, 0, s * 0.6 + 0.1)
	(_flip["yuzgec_arka_sol"] as Node3D).rotation.z = s * 0.2
	(_flip["yuzgec_arka_sag"] as Node3D).rotation.z = -s * 0.2
