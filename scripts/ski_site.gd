class_name SkiSite
extends Node3D
## Karçam Kayak Merkezi'nin yeri: kasabanın güneyindeki dağ, 640 m'lik kıvrımlı pist, atlama rampaları, slalom
## bayrakları, kayak evi, ağaçlar. Dağın biçimini Lands.hill_y buradan alır (shape); pistin çevresi kaba arazi
## ızgarası yerine burada ince ve yumuşak bir yüzeyle örülür. Kuralları Ski, telesiyeji SkiLift yürütür.

const DIR := "res://assets/models/kayak/"
const CX := 3425.0               # pistin ortalama x'i
const TOP_Z := 1290.0            # çıkış çizgisi
const END_Z := 650.0             # varış
const RUN := TOP_Z - END_Z
const TOP_Y := 165.0
const HALF := 20.0               # pistin yarı genişliği
const BASE_HALF := 100.0         # dipteki düzlüğün yarı genişliği
const SPREAD := 120.0            # dağın yamacı bu kadarda doğal araziye karışır
const BOX := Rect2(3180.0, 586.0, 490.0, 890.0)
const LODGE := Vector3(3472.0, 0.0, 622.0)
const LIFT_A := Vector2(3338.0, 640.0)   # telesiyejin dibi ve tepesi (x, z)
const LIFT_B := Vector2(3373.0, 1318.0)
const GATES := 20
## Atlama rampaları: pistteki yeri (0 tepe, 1 dip), yana kayma, yükseklik.
const KICKERS := [[0.17, 13.5, 1.7], [0.31, -13.5, 2.0], [0.46, 13.5, 2.3], [0.60, -13.5, 2.0], [0.74, 13.5, 2.5], [0.87, -13.5, 1.8]]
const KICK_LEN := 8.5
const KICK_W := 5.2
# ince yüzeyin kapladığı kaba ızgara gözleri (Lands._terrain: x0 = COAST_X, z0 = -560, adım 23 m)
const CELLS := Rect2i(53, 50, 11, 34)
const SUB := 5

static var _scenes := {}
static var _mat: ShaderMaterial

var gate_mm: Array[MultiMeshInstance3D] = []


# ---------------------------------------------------------------- dağın biçimi

## Pist boyunca yer: 0 çıkış, 1 varış.
static func t_of(z: float) -> float:
	return clampf((TOP_Z - z) / RUN, 0.0, 1.0)


static func center_x(z: float) -> float:
	return CX + 44.0 * sin(PI * 3.0 * t_of(z))


static func line_y(z: float) -> float:
	var v := clampf((z - END_Z) / RUN, 0.0, 1.0)
	# çıkıştan sonra hemen dikleşir (~17 derece), ortada dalgalanır, dipte yatar
	return TOP_Y * (v * (0.35 + v * (1.5 - v * 0.7833)) / 1.0667 + 0.011 * sin(TAU * 4.0 * v))


static func half_width(z: float) -> float:
	return HALF + (BASE_HALF - HALF) * smoothstep(712.0, 660.0, z) + 45.0 * smoothstep(1258.0, 1296.0, z)


## Pistin ortasından yana uzaklık (sağ +x) ve pistin dışına taşma (0: pistte).
static func off(x: float, z: float) -> float:
	var side := maxf(absf(x - center_x(z)) - half_width(z), 0.0)
	return Vector2(side, maxf(z - (TOP_Z + 50.0), 0.0)).length()


static func shape(x: float, z: float, raw: float) -> float:
	var d := minf(off(x, z), maxf(lift_gap(x, z) - 14.0, 0.0))   # telesiyejin altı da pistle aynı eğimde
	if d >= SPREAD:
		return raw
	var bump := (sin(x * 0.19) * cos(z * 0.17) * 0.5 + sin(x * 0.07 + z * 0.09)) * smoothstep(4.0, 30.0, d) * smoothstep(600.0, 720.0, z)
	return lerpf(line_y(z) + bump, raw, smoothstep(0.0, SPREAD, d))


static func at(t: float, side: float) -> Vector3:
	var z := TOP_Z - RUN * t
	var x := center_x(z) + side
	return Vector3(x, Lands.hill_y(x, z), z)


## Pistin iniş yönü (yatay).
static func down_dir(z: float) -> Vector3:
	return Vector3(center_x(z - 2.0) - center_x(z + 2.0), 0.0, -4.0).normalized()


static func normal(x: float, z: float) -> Vector3:
	var e := 1.5
	return Vector3(Lands.hill_y(x - e, z) - Lands.hill_y(x + e, z), 2.0 * e, Lands.hill_y(x, z - e) - Lands.hill_y(x, z + e)).normalized()


## p'deki yamacın dikliği (radyan).
static func fall(p: Vector3) -> float:
	return acos(clampf(normal(p.x, p.z).y, 0.0, 1.0))


static func groomed(p: Vector3) -> bool:
	return p.z > 588.0 and p.z < TOP_Z + 50.0 and absf(p.x - center_x(p.z)) < half_width(p.z)


## Kayılabilen kar: Karçam'ın dağları ve pistin dibindeki düzlük.
static func snowy(p: Vector3) -> bool:
	if p.x < Lands.SNOW_X or p.x > Lands.EDGE.end.x:
		return false
	return Lands.hill_y(p.x, p.z) > 0.25 or (p.z > 592.0 and groomed(p))


## Slalom kapısının ortası: sağa ve sola nöbetleşe.
static func gate(i: int) -> Vector3:
	return at(0.075 + 0.86 * i / (GATES - 1.0), 7.0 if i % 2 == 0 else -7.0)


## p kayak merkezinde mi (kayıttan yüklenince olduğu yerde kalır)?
static func covers_point(p: Vector3) -> bool:
	return p.z > 592.0 and BOX.has_point(Vector2(p.x, p.z)) and Lands.hill_y(p.x, p.z) < TOP_Y + 40.0


static func covers(i: int, j: int) -> bool:
	return CELLS.has_point(Vector2i(i, j))


# ---------------------------------------------------------------- modeller

static func spawn(name_: String) -> Node3D:
	if not _scenes.has(name_):
		_scenes[name_] = load(DIR + name_ + ".glb")
	return (_scenes[name_] as PackedScene).instantiate()


static func mesh_of(name_: String) -> Mesh:
	var n := spawn(name_)
	var m: Mesh = (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	n.free()
	return m


static func snow_mat() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/kar.gdshader")
		_mat.set_shader_parameter("web", WebPort.compat())
	return _mat


# ---------------------------------------------------------------- kurulum

static func build(c: City, body: StaticBody3D) -> SkiSite:
	var s := SkiSite.new()
	c.add_child(s)
	s._slope(body)
	s._kickers(body)
	s._flags()
	s._village(c, body)
	s._forest(c, body)
	for k in 81:                        # haritada pist, altında telesiyej hattı
		var z := lerpf(TOP_Z, END_Z, k / 80.0)
		var l := LIFT_A.lerp(LIFT_B, k / 80.0)
		if k % 3 == 0:
			c.sea_circles.append([l, 3.0, Color(0.16, 0.18, 0.22)])
		c.sea_circles.append([Vector2(center_x(z), z), HALF * 0.8, Color(0.82, 0.88, 0.95)])
	return s


## Pist ve çevresi: 4.6 m'lik yumuşak ızgara. Kenar noktaları kaba arazinin kenar çizgisine oturur.
func _slope(body: StaticBody3D) -> void:
	var step := 23.0
	var fine := step / SUB
	var nx := CELLS.size.x * SUB
	var nz := CELLS.size.y * SUB
	var ox := City.COAST_X + CELLS.position.x * step
	var oz := -560.0 + CELLS.position.y * step
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	for i in nx + 1:
		for j in nz + 1:
			var x := ox + i * fine
			var z := oz + j * fine
			var h := Lands.hill_y(x, z)
			if i == 0 or j == 0 or i == nx or j == nz:
				if i == 0 or i == nx:
					var a := floorf(float(j) / SUB) * step + oz
					h = lerpf(Lands.hill_y(x, a), Lands.hill_y(x, a + step), float(j % SUB) / SUB)
				else:
					var a := floorf(float(i) / SUB) * step + ox
					h = lerpf(Lands.hill_y(a, z), Lands.hill_y(a + step, z), float(i % SUB) / SUB)
				h -= 0.08
			var p := Vector3(x, h, z)
			var nn := normal(x, z)
			var g := 1.0 - smoothstep(half_width(z) - 2.0, half_width(z) + 2.5, absf(x - center_x(z)))
			g *= 1.0 - smoothstep(TOP_Z + 44.0, TOP_Z + 50.0, z)
			var base := Lands._land_col(p, nn.y + 0.1, fposmod(sin(i * 12.9 + j * 78.2) * 43758.5, 1.0))
			base = base.lerp(Color(0.96, 0.975, 1.0), g)
			v.append(p)
			n.append(nn)
			col.append(Color(base.r, base.g, base.b, g))
			uv.append(Vector2(x - center_x(z), TOP_Z - z))
	var idx := PackedInt32Array()
	var hard := PackedVector3Array()
	var row := nz + 1
	for i in nx:
		for j in nz:
			var a := i * row + j
			var q := [a, a + row, a + row + 1, a + 1]
			var high := maxf(maxf(v[q[0]].y, v[q[1]].y), maxf(v[q[2]].y, v[q[3]].y)) > 0.0
			for t: Array in ([[0, 1, 2], [0, 2, 3]] if (i + j) % 2 == 0 else [[0, 1, 3], [1, 2, 3]]):
				for k: int in t:
					idx.append(q[k])
					if high:
						hard.append(v[q[k]])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	_surface(arr, hard, body)


func _surface(arr: Array, hard: PackedVector3Array, body: StaticBody3D) -> void:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, snow_mat())
	var mi := MeshInstance3D.new()
	mi.mesh = m
	add_child(mi)
	var tri := ConcavePolygonShape3D.new()
	tri.backface_collision = true
	tri.set_faces(hard)
	var cs := CollisionShape3D.new()
	cs.shape = tri
	body.add_child(cs)


## Rampanın kökü: yamaca yatık, -Z iniş yönü.
static func kicker_xf(k: int) -> Transform3D:
	var d: Array = KICKERS[k]
	var p := at(float(d[0]), float(d[1]))
	var n := normal(p.x, p.z)
	var f := down_dir(p.z)
	f = (f - n * f.dot(n)).normalized()
	return Transform3D(Basis(f.cross(n), n, -f), p)


func _kickers(body: StaticBody3D) -> void:
	for k in KICKERS.size():
		var xf := kicker_xf(k)
		var h := float(KICKERS[k][2])
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		var hard := PackedVector3Array()
		var snow := Color(0.93, 0.955, 1.0, 0.0)
		var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
			for tri: Array in [[a, b, c], [a, c, d]]:
				var e1: Vector3 = tri[1] - tri[0]
				var e2: Vector3 = tri[2] - tri[0]
				var nrm := e2.cross(e1).normalized()
				for q: Vector3 in tri:
					st.set_color(col)
					st.set_normal((xf.basis * nrm).normalized())
					st.set_uv(Vector2(q.x, q.z))
					st.add_vertex(xf * q)
					hard.append(xf * q)
		var seg := 8
		var w := KICK_W * 0.5
		for i in seg:
			var u0 := float(i) / seg
			var u1 := float(i + 1) / seg
			var a := Vector3(0, h * u0 * u0 + 0.02, KICK_LEN * (0.5 - u0))
			var b := Vector3(0, h * u1 * u1 + 0.02, KICK_LEN * (0.5 - u1))
			var r := Vector3(w, 0, 0)
			var deep := Vector3(w + 0.7, -0.7, 0)
			var blue := Color(0.2, 0.5, 0.95, 0.0)
			quad.call(a - r, b - r, b + r, a + r, blue if i == seg - 1 else snow)   # üst
			quad.call(a + r, b + r, Vector3(deep.x, deep.y, b.z), Vector3(deep.x, deep.y, a.z), snow.darkened(0.06))
			quad.call(b - r, a - r, Vector3(-deep.x, deep.y, a.z), Vector3(-deep.x, deep.y, b.z), snow.darkened(0.06))
			if i == seg - 1:
				quad.call(b + r, b - r, Vector3(-deep.x, deep.y, b.z), Vector3(deep.x, deep.y, b.z), snow.darkened(0.1))
		var m := st.commit()
		m.surface_set_material(0, snow_mat())
		var mi := MeshInstance3D.new()
		mi.mesh = m
		add_child(mi)
		var tri := ConcavePolygonShape3D.new()
		tri.backface_collision = true
		tri.set_faces(hard)
		var cs := CollisionShape3D.new()
		cs.shape = tri
		body.add_child(cs)


func _many(mesh: Mesh, xfs: Array, far: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.visibility_range_end = far
	add_child(mi)
	return mi


static func _stand(p: Vector3, dir: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(dir, Vector3.UP), p)


func _flags() -> void:
	var red := []
	var blue := []
	for i in GATES:
		var g := gate(i)
		var d := down_dir(g.z)
		var r := d.cross(Vector3.UP)
		for s: float in [-1.0, 1.0]:
			var p := g + r * s * 2.9
			p.y = Lands.hill_y(p.x, p.z)
			(red if i % 2 == 0 else blue).append(_stand(p, d))
	gate_mm = [_many(mesh_of("bayrak_k"), red, 420.0), _many(mesh_of("bayrak_m"), blue, 420.0)]
	# virajların dışına ağ
	var net := []
	for k in 60:
		var t := 0.06 + 0.86 * k / 59.0
		var bend := sin(PI * 3.0 * t)
		if absf(bend) < 0.55:
			continue
		var p := at(t, signf(bend) * (HALF + 1.6))
		var d := down_dir(p.z)
		var n := normal(p.x, p.z)
		d = (d - n * d.dot(n)).normalized()
		net.append(Transform3D(Basis(d, d.cross(Vector3.UP).cross(d).normalized(), d.cross(Vector3.UP).normalized()), p))
	_many(mesh_of("ag"), net, 320.0)


func _put(name_: String, xf: Transform3D, far := 900.0) -> Node3D:
	var n := spawn(name_)
	n.transform = xf
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = far
	add_child(n)
	return n


func _village(c: City, body: StaticBody3D) -> void:
	# kayak evi pistin dibinde, yüzü piste (batıya) bakar
	var yaw := -PI * 0.5
	var xf := Transform3D(Basis(Vector3.UP, yaw), LODGE)
	_put("kayak_evi", xf)
	var solid := func(p: Vector3, size: Vector3) -> void:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = size
		cs.shape = b
		cs.transform = xf * Transform3D(Basis.IDENTITY, p)
		body.add_child(cs)
	solid.call(Vector3(0, 0.4, 0), Vector3(14.4, 0.8, 10.4))
	solid.call(Vector3(0, 0.4, 6.6), Vector3(14.4, 0.8, 3.2))
	solid.call(Vector3(0, 3.6, 0), Vector3(13.2, 6.0, 9.6))
	var ramp := CollisionShape3D.new()        # basamaklar: eğik düzlem
	var rb := BoxShape3D.new()
	rb.size = Vector3(3.2, 0.3, 1.7)
	ramp.shape = rb
	ramp.transform = xf * Transform3D(Basis(Vector3.RIGHT, 0.62), Vector3(0, 0.27, 8.8))
	body.add_child(ramp)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.76, 0.42)
	lamp.omni_range = 15.0
	lamp.light_energy = 1.6
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 90.0
	lamp.distance_fade_length = 25.0
	lamp.position = xf * Vector3(0, 3.4, 7.4)
	add_child(lamp)
	c.sea_lamps.append(xf * Vector3(5.5, 3.4, 7.6))
	for a: Array in [[TOP_Z - 4.0, "ÇIKIŞ"], [END_Z + 3.0, "VARIŞ"]]:
		var z: float = a[0]
		var p := Vector3(center_x(z), Lands.hill_y(center_x(z), z), z)
		var ax := _stand(p, down_dir(z))
		_put("tak", ax, 1200.0)
		for s: float in [-1.0, 1.0]:
			c._col_cyl(body, ax * Vector3(s * 7.6, 0, 0), 0.5, 5.0)
			var l := Label3D.new()
			l.text = a[1]
			l.font = Ui.DAR
			l.font_size = 150
			l.outline_size = 0
			l.pixel_size = 0.0065
			l.modulate = Color(1.0, 0.86, 0.25)
			l.transform = ax * Transform3D(Basis(Vector3.UP, 0.0 if s > 0.0 else PI), Vector3(0, 5.02, s * 0.23))
			l.visibility_range_end = 260.0
			add_child(l)
	_put("kardan_adam", Transform3D(Basis(Vector3.UP, 0.7), Vector3(3452.0, 0.0, 604.0)), 220.0)
	c._col_cyl(body, Vector3(3452.0, 0.0, 604.0), 0.6, 2.0)
	var up := at(0.0, 0.0)
	_put("raf", Transform3D(Basis(Vector3.UP, PI), rack_top()), 220.0)
	_put("kardan_adam", Transform3D(Basis(Vector3.UP, PI + 0.4), Vector3(3462.0, Lands.hill_y(3462.0, 1312.0), 1312.0)), 220.0)
	c._col_cyl(body, Vector3(3462.0, up.y, 1312.0), 0.6, 2.0)


static func rack_top() -> Vector3:
	return Vector3(3398.0, Lands.hill_y(3398.0, 1308.0), 1308.0)


## Telesiyej hattına yatay uzaklık.
static func lift_gap(x: float, z: float) -> float:
	var p := Vector2(x, z)
	return Geometry2D.get_closest_point_to_segment(p, LIFT_A, LIFT_B).distance_to(p)


## Pistin iki yanında çamlar: gövdeleri serttir, çarpan düşer.
func _forest(c: City, body: StaticBody3D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5519
	var n := 0
	for k in 1500:
		if n >= 250:
			break
		var z := r.randf_range(668.0, TOP_Z + 90.0)
		var side := half_width(z) + 5.0 + absf(r.randfn(0.0, 26.0))
		var x := center_x(z) + (side if r.randf() < 0.5 else -side)
		if x < 3225.0 or x > 3640.0 or lift_gap(x, z) < 8.0:
			continue
		n += 1
		Lands.pine(c, body, Vector3(x, Lands.hill_y(x, z) - 0.3, z), r, r.randf_range(0.8, 1.45), true)
