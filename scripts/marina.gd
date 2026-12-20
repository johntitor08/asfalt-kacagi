class_name Marina
## Denizdeki sabit yapılar: iskele (Marina), Martı Adası, kayalıklar, demirli yelkenliler. City.generate
## çağırır. Şehrin rastgele sayı üretecini ve map_rects listesini KULLANMAZ: yerleşimin parmak izi
## (online uyumu) eski sürümlerle aynı kalır; haritadaki izler city.sea_rects / sea_circles'a yazılır.

const Z := 177.0                  # iskelenin ekseni (rıhtım parçasının ortası)
const DECK_Y := 0.45
const X := City.SEA_X             # rıhtım çizgisi; deniz +X
const X0 := X + 2.5               # rampanın bittiği yer
const X1 := X + 58.0              # iskelenin ucu (platformun başı)
const HEAD := Vector3(X + 62.0, DECK_Y, Z)     # uçtaki platformun ortası (balık hali)
const FINGERS := [17.0, 31.0, 45.0]            # parmak iskelelerin X'ten uzaklığı
const FINGER_LEN := 11.0
const ISLAND := Vector3(X + 400.0, 0.0, 560.0)
const ISLAND_R := 36.0
const ISLAND_DOCK := Vector3(X + 400.0 - 43.0, DECK_Y, 560.0)
const CHEST := Vector3(X + 407.0, 0.0, 553.0)  # gömü (yüksekliği island_y'den)
const ROCKS := [Vector3(452, 0, 520), Vector3(459, 0, 527), Vector3(446, 0, 604), Vector3(250, 0, 800), Vector3(257, 0, 806),
	Vector3(330, 0, 130), Vector3(337, 0, 124), Vector3(180, 0, 620)]   # X'ten uzaklık, z
const SAILBOATS := [[Vector3(19.2, 0, 8.2), 0.0, Color(0.12, 0.28, 0.5)], [Vector3(47.3, 0, 8.4), 0.0, Color(0.85, 0.85, 0.82)],
	[Vector3(205, 0, 240), 0.7, Color(0.6, 0.12, 0.1)], [Vector3(352, 0, 640), -0.4, Color(0.1, 0.42, 0.4)]]  # ilk ikisi iskeleye göre
const WOOD := Color(0.5, 0.36, 0.22)
const WOOD_DARK := Color(0.32, 0.23, 0.15)
const CONCRETE := Color(0.55, 0.54, 0.51)


static func build(c: City) -> void:
	var body := c._body()
	_quay_gap(c, body)
	_pier(c, body)
	_island(c, body)
	_rocks(c, body)
	for k in SAILBOATS.size():
		var sb: Array = SAILBOATS[k]
		var o: Vector3 = sb[0]
		_sailboat(c, body, Vector3(X + o.x, 0.0, (Z + o.z) if k < 2 else o.z), sb[1], sb[2])


## Rıhtım parçasının kaldırıldığı yer: iki yanı beton, ortası iskele girişi (babalar araçları durdurur).
static func _quay_gap(c: City, body: StaticBody3D, at := Z) -> void:
	for s in [-1.0, 1.0]:
		c._box(Vector3(X - 0.75, -0.45, at + s * 5.65), Vector3(1.6, 1.34, 6.6), CONCRETE, null, 0.0, 600.0)
		c._box(Vector3(X - 0.1, 0.235, at + s * 5.65), Vector3(0.22, 0.03, 6.6), Color(0.85, 0.66, 0.1), null, 0.0, 300.0)
		c._cyl(Vector3(X - 0.75, 0.0, at + s * 4.0), 0.22, 0.75, Color(0.12, 0.12, 0.13), null, 300.0)
	for z in [-2.0, -0.7, 0.7, 2.0]:
		c._cyl(Vector3(X - 1.6, 0.0, at + z), 0.13, 0.95, Color(0.85, 0.66, 0.1), body, 300.0)


static func _deck(c: City, body: StaticBody3D, center: Vector3, size: Vector2) -> void:
	c._box(Vector3(center.x, DECK_Y - 0.12, center.z), Vector3(size.x, 0.24, size.y), WOOD, body, 0.0, 0.0)
	# tahta araları ve yan kirişler
	var along_x := size.x > size.y
	var n := int((size.x if along_x else size.y) / 1.2)
	for k in range(1, n):
		var u := -0.5 + float(k) / n
		c._box(Vector3(center.x + (u * size.x if along_x else 0.0), DECK_Y + 0.004, center.z + (0.0 if along_x else u * size.y)),
			Vector3(0.05 if along_x else size.x, 0.012, size.y if along_x else 0.05), WOOD_DARK, null, 0.0, 130.0)
	c.sea_rects.append([Rect2(center.x - size.x * 0.5, center.z - size.y * 0.5, size.x, size.y), Color(0.52, 0.4, 0.27)])


static func _pile(c: City, x: float, z: float, top := 1.05) -> void:
	c._cyl(Vector3(x, -2.0, z), 0.17, top + 2.0, WOOD_DARK, null, 320.0)
	c._cyl(Vector3(x, top, z), 0.19, 0.06, Color(0.85, 0.85, 0.82), null, 160.0)


static func _pier(c: City, body: StaticBody3D) -> void:
	# yoldan güverteye rampa
	var run := X0 - (X - 1.9)
	var ang := atan2(DECK_Y, run)
	var xf := Transform3D(Basis(Vector3.BACK, ang), Vector3((X0 + X - 1.9) * 0.5, DECK_Y * 0.5 - 0.1, Z))
	var rs := Vector3(run / cos(ang) + 0.1, 0.2, 3.6)
	c._inst(c._box_mesh, xf * Transform3D(Basis.from_scale(rs), Vector3.ZERO), WOOD, 0.0)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = rs
	cs.shape = sh
	cs.transform = xf
	body.add_child(cs)
	_deck(c, body, Vector3((X0 + X1) * 0.5, 0, Z), Vector2(X1 - X0, 3.6))
	_deck(c, body, Vector3(HEAD.x, 0, Z), Vector2(8.0, 13.0))
	var x := X0 + 1.0
	while x < X1:
		for s in [-1.0, 1.0]:
			_pile(c, x, Z + s * 1.72)
		x += 7.0
	for f: float in FINGERS:
		for s in [-1.0, 1.0]:
			_deck(c, body, Vector3(X + f, 0, Z + s * (1.8 + FINGER_LEN * 0.5)), Vector2(1.5, FINGER_LEN))
			for u in [4.5, 8.5, FINGER_LEN]:
				_pile(c, X + f + 0.68, Z + s * (1.8 + u))
			# suya inen merdiven ve bağlama kolonu
			c._box(Vector3(X + f, DECK_Y + 0.42, Z + s * 2.6), Vector3(0.24, 0.84, 0.24), Color(0.88, 0.88, 0.86), null, 0.0, 160.0)
			c._box(Vector3(X + f, DECK_Y + 0.72, Z + s * 2.6), Vector3(0.26, 0.1, 0.26), Color(0.15, 0.45, 0.75), null, 0.0, 160.0)
	for sx in [-3.9, 3.9]:
		for sz in [-6.4, 0.0, 6.4]:
			if sx > 0.0 or sz != 0.0:
				_pile(c, HEAD.x + sx, Z + sz)
	# iskele lambaları
	for lx: float in [10.0, 24.0, 38.0, 52.0]:
		_lamp(c, Vector3(X + lx, DECK_Y, Z - 1.6))
	_lamp(c, HEAD + Vector3(3.6, 0.0, -6.0))
	# giriş takı ve tabela
	for s in [-1.0, 1.0]:
		c._box(Vector3(X0 + 0.3, 1.9, Z + s * 2.0), Vector3(0.26, 3.8, 0.26), Color(0.93, 0.93, 0.9), body, 0.0, 0.0)
	c._box(Vector3(X0 + 0.3, 3.75, Z), Vector3(0.2, 0.85, 5.0), Color(0.08, 0.28, 0.46), null, 0.0, 0.0)
	for s in [-1.0, 1.0]:
		c._box(Vector3(X0 + 0.3, 3.75 + s * 0.45, Z), Vector3(0.26, 0.08, 5.1), Color(0.93, 0.93, 0.9), null, 0.0, 0.0)
	for s in [-1.0, 1.0]:
		_label(c, "MARİNA", Vector3(X0 + 0.3 + s * 0.13, 3.75, Z), PI * 0.5 * s, 92, Color.WHITE)
	# balık hali kulübesi
	var h := HEAD + Vector3(1.2, 0.0, 4.2)
	c._box(h + Vector3(0, 1.25, 0), Vector3(4.2, 2.5, 3.0), Color(0.86, 0.9, 0.92), body, 0.0, 0.0)
	c._box(h + Vector3(0, 0.3, 0), Vector3(4.3, 0.6, 3.1), Color(0.12, 0.36, 0.56), null, 0.0, 0.0)
	c._box(h + Vector3(0, 2.6, -0.3), Vector3(4.8, 0.16, 4.0), Color(0.12, 0.36, 0.56), null, 0.0, 0.0)
	c._box(h + Vector3(0, 1.55, -1.5), Vector3(3.0, 1.1, 0.06), Color(0.1, 0.12, 0.14), null, 0.0, 300.0)
	c._box(h + Vector3(0, 0.98, -1.75), Vector3(3.4, 0.1, 0.6), Color(0.8, 0.82, 0.84), null, 0.0, 300.0)
	_label(c, "BALIK HALİ", h + Vector3(0, 2.28, -1.54), PI, 52, Color(1.0, 0.92, 0.55))
	for k in 4:
		var bx := h + Vector3(-1.2 + k * 0.8, 1.1, -1.78)
		c._box(bx, Vector3(0.66, 0.16, 0.44), Color(0.75, 0.8, 0.86) if k % 2 == 0 else Color(0.2, 0.4, 0.62), null, 0.0, 120.0)
	for k in 3:
		c._box(HEAD + Vector3(-3.2, 0.2 + (0.4 if k == 2 else 0.0), -5.6 + (0.5 if k == 2 else k * 1.0)), Vector3(0.9, 0.4, 0.9), Color(0.16, 0.42, 0.36), body, 0.2 * k, 200.0)


static func _lamp(c: City, p: Vector3) -> void:
	c._box(p + Vector3(0, 1.5, 0), Vector3(0.1, 3.0, 0.1), Color(0.2, 0.22, 0.25), null, 0.0, 400.0)
	c._box(p + Vector3(0, 3.05, 0), Vector3(0.34, 0.1, 0.34), Color(0.2, 0.22, 0.25), null, 0.0, 400.0)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.2, 0.22)
	bm.material = BuildingKit.light_material()
	mi.mesh = bm
	mi.position = p + Vector3(0, 2.9, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.add_child(mi)
	c.sea_lamps.append(p + Vector3(0, 2.8, 0))


static func _label(c: City, text: String, p: Vector3, yaw: float, size: int, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.0075
	l.outline_size = 0
	l.modulate = col
	l.position = p
	l.rotation.y = yaw
	l.visibility_range_end = 220.0
	c.add_child(l)


# ---------------------------------------------------------------- ada

## Adanın (dünya konumundaki) yüksekliği; dışında eksi değer döner.
static func island_y(x: float, z: float) -> float:
	var d := Vector2(x - ISLAND.x, z - ISLAND.z)
	var a := atan2(d.y, d.x)
	var r := d.length() / (ISLAND_R * (1.0 + 0.1 * sin(a * 3.0 + 0.6) + 0.06 * sin(a * 5.0)))
	if r > 1.35:
		return -3.0
	var h := 5.6 * pow(maxf(1.0 - r * r * 0.82, 0.0), 1.7) - 0.25
	h += 0.28 * sin(x * 0.42) * cos(z * 0.37) * clampf(1.2 - r, 0.0, 1.0)
	return h - maxf(r - 0.92, 0.0) * 5.5


static func _island(c: City, body: StaticBody3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var n := 34
	var ext := ISLAND_R * 1.45
	var step := ext * 2.0 / n
	var pt := func(i: int, j: int) -> Vector3:
		var x := ISLAND.x - ext + i * step
		var z := ISLAND.z - ext + j * step
		return Vector3(x, island_y(x, z), z)
	for i in n:
		for j in n:
			var q: Array[Vector3] = [pt.call(i, j), pt.call(i + 1, j), pt.call(i + 1, j + 1), pt.call(i, j + 1)]
			if maxf(maxf(q[0].y, q[1].y), maxf(q[2].y, q[3].y)) < -1.9:
				continue
			for t: Array in ([[0, 1, 2], [0, 2, 3]] if (i + j) % 2 == 0 else [[0, 1, 3], [1, 2, 3]]):
				var my := (q[t[0]].y + q[t[1]].y + q[t[2]].y) / 3.0
				var nrm := (q[t[2]] - q[t[0]]).cross(q[t[1]] - q[t[0]]).normalized()
				var k := fposmod(sin(i * 12.9 + j * 78.2 + int(t[0]) * 3.1) * 43758.5, 1.0)
				var col := Color(0.82, 0.73, 0.5)
				if my < 0.12:
					col = Color(0.62, 0.55, 0.38)  # ıslak kum
				elif my > 1.25 and nrm.y > 0.8:
					col = Color(0.36, 0.5, 0.22)
				elif my > 1.25:
					col = Color(0.5, 0.47, 0.42)
				st.set_color(col.darkened(k * 0.1))
				st.set_normal(nrm)
				for v: int in t:
					st.add_vertex(q[v])
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	c.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	c.sea_circles.append([Vector2(ISLAND.x, ISLAND.z), ISLAND_R, Color(0.72, 0.64, 0.42)])
	c.sea_circles.append([Vector2(ISLAND.x, ISLAND.z), ISLAND_R * 0.62, Color(0.3, 0.45, 0.22)])

	var r := RandomNumberGenerator.new()
	r.seed = 4107
	for k in 17:
		var a := r.randf() * TAU
		var d := sqrt(r.randf()) * ISLAND_R * 0.66
		var p := ISLAND + Vector3(cos(a), 0, sin(a)) * d
		if Vector2(p.x - CHEST.x, p.z - CHEST.z).length() < 5.0 or (p.x < ISLAND.x and absf(p.z - ISLAND.z) < 5.0):
			continue
		p.y = island_y(p.x, p.z) - 0.1
		_palm(c, body, p, r) if k % 3 != 0 else _bush(c, p, r)
	# kulübe, sandal ve ateş yeri
	var hp := Vector3(ISLAND.x - 6.0, 0, ISLAND.z + 10.0)
	hp.y = island_y(hp.x, hp.z)
	c._box(hp + Vector3(0, 1.0, 0), Vector3(4.4, 2.6, 3.4), Color(0.55, 0.4, 0.26), body, 0.35, 0.0)
	c._prism(hp + Vector3(0, 2.3, 0), Vector3(5.2, 1.5, 4.2), Color(0.62, 0.53, 0.3), 0.35, 0.0)
	c._box(hp + Vector3(-0.58, 0.85, -1.62), Vector3(1.0, 1.9, 0.12), Color(0.25, 0.17, 0.11), null, 0.35, 260.0)
	var fp := Vector3(ISLAND.x - 4.0, 0, ISLAND.z + 2.5)
	fp.y = island_y(fp.x, fp.z)
	for k in 7:
		var a := TAU * k / 7.0
		c._box(fp + Vector3(cos(a) * 0.7, 0.1, sin(a) * 0.7), Vector3(0.34, 0.3, 0.3), Color(0.4, 0.4, 0.4), null, a, 120.0)
	for k in 3:
		c._box(fp + Vector3(0, 0.15, 0), Vector3(1.0, 0.14, 0.14), Color(0.2, 0.13, 0.08), null, k * 1.05, 120.0)
	# ada iskelesi (batı kıyısı, şehre bakar)
	_deck(c, body, ISLAND_DOCK, Vector2(17.0, 2.4))
	var rx := ISLAND_DOCK.x + 8.4
	for s in [-1.0, 1.0]:
		for dx in [-8.0, -2.5, 3.0]:
			_pile(c, ISLAND_DOCK.x + dx, ISLAND_DOCK.z + s * 1.1)
	c._box(Vector3(rx + 1.2, island_y(rx + 1.2, ISLAND.z) * 0.5 + 0.12, ISLAND.z), Vector3(3.2, 0.5, 2.2), Color(0.5, 0.45, 0.36), body, 0.0, 300.0)
	_lamp(c, ISLAND_DOCK + Vector3(-7.6, 0.0, -0.9))


static func _palm(c: City, body: StaticBody3D, p: Vector3, r: RandomNumberGenerator) -> void:
	var h := r.randf_range(4.2, 6.4)
	var lean := Vector3(r.randf_range(-0.9, 0.9), 0, r.randf_range(-0.9, 0.9))
	var prev := p
	for k in 4:
		var u := (k + 1) / 4.0
		var q := p + lean * u * u + Vector3.UP * h * u
		var d := q - prev
		var b := Basis(Quaternion(Vector3.UP, d.normalized())) * Basis.from_scale(Vector3(0.34 - k * 0.05, d.length() + 0.06, 0.34 - k * 0.05))
		c._inst(c._cyl_mesh, Transform3D(b, (prev + q) * 0.5), Color(0.46, 0.35, 0.22).darkened(0.08 * (k % 2)), 0.0)
		prev = q
	c._col_cyl(body, p, 0.25, 3.0)
	var off := r.randf() * TAU
	for k in 8:
		var a := off + TAU * k / 8.0
		var green := Color(0.2, 0.44, 0.16).lerp(Color(0.34, 0.52, 0.18), r.randf())
		var dir := Vector3(cos(a), 0, sin(a))
		var at := prev
		for s in 3:  # yaprak: gittikçe aşağı kıvrılan üç parça
			var dd: Vector3 = (dir + Vector3.UP * [0.35, -0.25, -0.95][s]).normalized() * [0.85, 0.85, 0.7][s]
			var nb := Basis.looking_at(dd.normalized(), Vector3.UP) * Basis.from_scale(Vector3([0.4, 0.5, 0.28][s], 0.05, dd.length() + 0.05))
			c._inst(c._box_mesh, Transform3D(nb, at + dd * 0.5), green, 0.0)
			at += dd


static func _bush(c: City, p: Vector3, r: RandomNumberGenerator) -> void:
	for k in 3:
		var s := r.randf_range(0.28, 0.5)
		c._inst(c._leaf_mesh, Transform3D(Basis.from_scale(Vector3(s, s * 0.8, s)), p + Vector3(r.randf_range(-0.9, 0.9), 0.4, r.randf_range(-0.9, 0.9))), Color(0.24, 0.42, 0.18), 300.0)


static func _rocks(c: City, body: StaticBody3D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 88
	for o: Vector3 in ROCKS:
		var p := Vector3(X + o.x, 0.0, o.z)
		c._col_cyl(body, p + Vector3(0, -1.5, 0), 2.3, 3.2)
		for k in 5:
			var s := Vector3(r.randf_range(1.5, 3.0), r.randf_range(1.2, 2.8), r.randf_range(1.5, 3.0))
			var b := Basis.from_euler(Vector3(r.randf_range(-0.4, 0.4), r.randf() * TAU, r.randf_range(-0.4, 0.4))) * Basis.from_scale(s)
			c._inst(c._box_mesh, Transform3D(b, p + Vector3(r.randf_range(-1.1, 1.1), r.randf_range(-0.3, 0.5), r.randf_range(-1.1, 1.1))), Color(0.33, 0.33, 0.35).lightened(r.randf() * 0.14), 0.0)
		c.sea_circles.append([Vector2(p.x, p.z), 2.6, Color(0.45, 0.45, 0.48)])


static func _sailboat(c: City, body: StaticBody3D, p: Vector3, yaw: float, col: Color) -> void:
	var sb := BoatRig.static_model("yelkenli", col)
	if sb == null:
		return
	sb.transform = Transform3D(Basis(Vector3.UP, yaw), p)
	c.add_child(sb)
	c._col_box(body, p + Vector3(0, 0.4, 0), Vector3(2.5, 2.2, 8.0), yaw)
	c.sea_rects.append([Rect2(p.x - 1.4, p.z - 3.8, 2.8, 7.6), Color(0.85, 0.85, 0.82)])
