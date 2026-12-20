class_name Helipads
## Helikopter pistleri (sabit yapılar): Liman'ın açığında ayaklı pist, Mercan'ın ve Karçam'ın kuzeyinde birer pist.
## Marina gibi şehrin rastgele sayı üretecini ve map_rects listesini KULLANMAZ (yerleşimin parmak izi değişmesin).

const B := City.BLOCK
const QUAY_Z := 34.53                     # Liman pistinin rıhtıma bağlandığı yer (rıhtım parçasının ortası)
const HALF := 9.0                         # pistin yarı kenarı
const SEA_TOP := 0.45
const LAND_TOP := 0.2
## [pistin ortası (üst yüzey), ad, helikopterin baktığı yön, helikopterin rengi, pist kulübesinin (lisans) yeri]
const PADS := [
	[Vector3(City.SEA_X + 19.0, SEA_TOP, QUAY_Z), "Liman Helipisti", Vector3(0, 0, -1), Color(0.1, 0.42, 0.72), Vector3(-7.4, 0, 6.4)],
	[Vector3(31.0 * B, LAND_TOP, 3.0 * B - 18.0), "Mercan Helipisti", Vector3(-1, 0, 0), Color(0.95, 0.58, 0.1), Vector3(-7.4, 0, 6.4)],
	[Vector3(48.5 * B, LAND_TOP, 4.0 * B - 17.5), "Karçam Helipisti", Vector3(-1, 0, 0), Color(0.8, 0.14, 0.12), Vector3(-7.4, 0, 6.4)],
]
const CONCRETE := Color(0.5, 0.51, 0.52)
const YELLOW := Color(0.95, 0.75, 0.12)
const RAIL := Color(0.85, 0.86, 0.88)


static func desk(i: int) -> Vector3:
	return (PADS[i][0] as Vector3) + (PADS[i][4] as Vector3)


## p'ye en yakın pistin sırası (min_d'den yakın olanlar sayılmaz).
static func nearest(p: Vector3, min_d := 0.0) -> int:
	var best := 0
	var bd := INF
	for i in PADS.size():
		var d := (PADS[i][0] as Vector3).distance_to(p)
		if d >= min_d and d < bd:
			bd = d
			best = i
	return best


static func build(c: City) -> void:
	var body := c._body()
	_sea_walk(c, body)
	for i in PADS.size():
		_pad(c, body, i)


## Liman pistine rıhtımdan uzanan yürüyüş yolu ve pistin ayakları.
static func _sea_walk(c: City, body: StaticBody3D) -> void:
	var p: Vector3 = PADS[0][0]
	var x0 := City.SEA_X + 2.5
	var x1 := p.x - HALF
	Marina._quay_gap(c, body, QUAY_Z)
	Isles.ramp(c, body, Vector3(City.SEA_X - 1.9, 0.02, QUAY_Z), Vector3(x0, SEA_TOP, QUAY_Z), 3.6, CONCRETE)
	c._box(Vector3((x0 + x1) * 0.5, SEA_TOP - 0.15, QUAY_Z), Vector3(x1 - x0, 0.3, 3.6), CONCRETE, body, 0.0, 0.0)
	for s: float in [-1.0, 1.0]:
		c._box(Vector3((x0 + x1) * 0.5, SEA_TOP + 0.95, QUAY_Z + s * 1.72), Vector3(x1 - x0, 0.07, 0.07), RAIL, null, 0.0, 300.0)
		for k in 3:
			c._box(Vector3(x0 + 0.7 + k * 3.0, SEA_TOP + 0.48, QUAY_Z + s * 1.72), Vector3(0.07, 0.96, 0.07), RAIL, null, 0.0, 300.0)
	for sx: float in [-1.0, 0.0, 1.0]:
		for sz: float in [-1.0, 0.0, 1.0]:
			c._box(Vector3(p.x + sx * (HALF - 1.0), -1.5, p.z + sz * (HALF - 1.0)), Vector3(0.9, 3.0, 0.9), Color(0.42, 0.42, 0.43), null, 0.0, 500.0)
	c.sea_rects.append([Rect2(City.SEA_X, QUAY_Z - 1.8, x1 - City.SEA_X, 3.6), CONCRETE])


static func _pad(c: City, body: StaticBody3D, i: int) -> void:
	var p: Vector3 = PADS[i][0]
	var h := 0.5 if i == 0 else 0.9
	c._box(p - Vector3(0, h * 0.5, 0), Vector3(HALF * 2.0, h, HALF * 2.0), CONCRETE, body, 0.0, 0.0)
	if i > 0:  # dört kenarı eğimli: yürüyerek çıkılır
		for d2: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			Isles.ramp(c, body, Vector3(p.x, 0.0, p.z) + d2 * (HALF + 1.2), p + d2 * HALF, HALF * 2.0, CONCRETE)
	c.sea_rects.append([Rect2(p.x - HALF, p.z - HALF, HALF * 2.0, HALF * 2.0), CONCRETE])
	var white := Color(0.95, 0.95, 0.92)  # haritada H
	c.sea_rects.append([Rect2(p.x - 4.4, p.z - 5.5, 2.0, 11.0), white])
	c.sea_rects.append([Rect2(p.x + 2.4, p.z - 5.5, 2.0, 11.0), white])
	c.sea_rects.append([Rect2(p.x - 2.4, p.z - 1.0, 4.8, 2.0), white])
	_paint(c, p)
	for sx: float in [-1.0, 1.0]:  # köşe ışıkları
		for sz: float in [-1.0, 1.0]:
			_light(c, p + Vector3(sx * (HALF - 0.35), 0.12, sz * (HALF - 0.35)))
	# kulübe: lisans ve pist görevlisi
	var d := desk(i)
	c._box(d + Vector3(-0.6, 1.2, 1.1), Vector3(1.7, 2.4, 1.7), Color(0.93, 0.93, 0.9), body, 0.0, 0.0)
	c._box(d + Vector3(-0.6, 2.5, 1.1), Vector3(2.1, 0.2, 2.1), Color(0.12, 0.32, 0.5), null, 0.0, 0.0)
	c._box(d + Vector3(-0.6, 1.4, 0.24), Vector3(1.2, 0.8, 0.04), Color(0.1, 0.14, 0.18), null, 0.0, 200.0)
	Marina._label(c, "HELİPİST", d + Vector3(-0.6, 2.1, 0.22), PI, 44, Color(0.1, 0.2, 0.32))
	# rüzgâr tulumu
	var w := p + Vector3(HALF - 0.6, 0.0, HALF - 1.6)
	c._box(w + Vector3(0, 2.3, 0), Vector3(0.1, 4.6, 0.1), RAIL, null, 0.0, 420.0)
	for k in 4:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.34 - k * 0.055
		cm.bottom_radius = cm.top_radius - 0.055
		cm.height = 0.5
		cm.radial_segments = 10
		var m := _mat(Color(0.95, 0.35, 0.1) if k % 2 == 0 else Color(0.96, 0.96, 0.94))
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		cm.material = m
		var mi := _mesh(c, cm, w + Vector3(0.32 + k * 0.48, 4.4 - k * 0.07, 0), 260.0)
		mi.rotation.z = PI * 0.5 - 0.14


## Yerdeki boya: sarı çember ve beyaz H.
static func _paint(c: City, p: Vector3) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = 6.5
	tm.outer_radius = 7.1
	tm.rings = 48
	tm.ring_segments = 4
	tm.material = _mat(YELLOW)
	_mesh(c, tm, p + Vector3(0, 0.012, 0), 600.0).scale.y = 0.04
	for part: Array in [[Vector3(-1.9, 0, 0), Vector2(0.9, 6.2)], [Vector3(1.9, 0, 0), Vector2(0.9, 6.2)], [Vector3.ZERO, Vector2(2.9, 0.9)]]:
		var pm := PlaneMesh.new()
		pm.size = part[1]
		pm.material = _mat(Color(0.95, 0.95, 0.93))
		_mesh(c, pm, p + (part[0] as Vector3) + Vector3(0, 0.025, 0), 600.0)


static func _light(c: City, p: Vector3) -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	sm.radial_segments = 8
	sm.rings = 4
	var m := _mat(Color(0.3, 1.0, 0.45))
	m.emission_enabled = true
	m.emission = Color(0.2, 1.0, 0.4)
	m.emission_energy_multiplier = 2.5
	sm.material = m
	_mesh(c, sm, p, 500.0)


static func _mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	return m


static func _mesh(c: City, mesh: Mesh, p: Vector3, far: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = p
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = far
	c.add_child(mi)
	return mi
