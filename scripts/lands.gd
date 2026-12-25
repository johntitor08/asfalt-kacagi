class_name Lands
## Poyraz kıtası: boğazın doğusundaki Mercan (sahil şehri), Poyraz Yolu ve Karçam (karlı dağ kasabası, kaplıca).
## City.generate ana şehir bittikten sonra çağırır. Kendi sabit tohumlu üretecini kullanır; ana şehrin
## yerleşimi ve parmak izi değişmez. Yol ağı City.NETS'tedir, buradaki bloklar o ağın arasına oturur.

const B := City.BLOCK
const SEED := 7301
const SNOW_X := 2930.0          # buradan doğusu karlı
const PIER := Vector3(City.COAST_X - 79.0, Marina.DECK_Y, 6 * B)        # Mercan iskelesinin ucu
const JETTY_Z := 245.0                                                  # Mercan feribot rıhtımı
const WHEEL := Vector3(30.5 * B, City.CURB_H, 6.5 * B)                  # dönme dolap
const SPA := Vector3(48.5 * B, City.CURB_H, 5.5 * B)                    # kaplıcanın blok ortası
const WHEEL_BLOCK := Vector2i(30, 6)
const PALM_BLOCK := Vector2i(30, 9)
const SQUARE_BLOCK := Vector2i(32, 7)
const SPA_BLOCK := Vector2i(48, 5)
const PINE_BLOCK := Vector2i(46, 7)
const POOLS := [Rect2(-16.0, -2.0, 13.0, 14.0), Rect2(3.0, -2.0, 13.0, 14.0)]  # SPA'ya göre (x, z)
const SPA_DECK := 0.8           # güverte (kaldırım üstünden)
const SPA_WATER := 0.62
const EDGE := Rect2(City.COAST_X, -420.0, 1840.0, 1860.0)               # kıtada dolaşılabilen alan

const WALLS := [Color(0.97, 0.96, 0.92), Color(0.95, 0.9, 0.8), Color(0.82, 0.9, 0.94), Color(0.96, 0.8, 0.7), Color(0.97, 0.97, 0.97), Color(0.86, 0.93, 0.86)]
const ROOFS := [Color(0.76, 0.36, 0.22), Color(0.2, 0.52, 0.58), Color(0.82, 0.44, 0.28), Color(0.16, 0.42, 0.56)]
const WOODS := [Color(0.5, 0.33, 0.2), Color(0.42, 0.27, 0.17), Color(0.58, 0.42, 0.28), Color(0.5, 0.2, 0.15), Color(0.34, 0.38, 0.36)]
const SNOWS := [Color(0.93, 0.95, 0.98), Color(0.88, 0.92, 0.97), Color(0.96, 0.97, 0.99)]

static var _mat: StandardMaterial3D


static func ground_mat() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.95
	return _mat


# ---------------------------------------------------------------- yükseklikler

## Kumsal: kordondan denize iner (kıyının batısında; açıkta -3).
static func shore_y(x: float, z: float) -> float:
	var t := City.COAST_X - x
	if t > 75.0:
		return -3.0
	var s := maxf(t + 4.0 * sin(z * 0.021) + 2.5 * sin(z * 0.057 + 1.0) * clampf(t / 20.0, 0.0, 1.0), 0.0)
	if t < 2.0:
		s = 0.0
	if s < 28.0:
		return 0.2 - 0.2 * s / 28.0
	return maxf(-(s - 28.0) / 22.0 * 3.1, -3.1)


static func _out(x: float, z: float, r: Rect2) -> float:
	var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
	var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
	return sqrt(dx * dx + dz * dz)


## Dağların yüksekliği (şehirlerin ve yolun çevresi düz: 0). Kayak merkezinin dağını SkiSite biçimlendirir.
static func hill_y(x: float, z: float) -> float:
	var cave := CaveSite.patch_at(x, z)
	if cave >= 0:
		return CaveSite.shape(cave, x, z)
	var h := _hill(x, z)
	return SkiSite.shape(x, z, h) if SkiSite.BOX.has_point(Vector2(x, z)) else h


static func _hill(x: float, z: float) -> float:
	var d := _out(x, z, Rect2(City.COAST_X, 3 * B - 28.0, 8 * B + 47.0, 8 * B + 56.0))
	d = minf(d, _out(x, z, Rect2(38 * B, 6 * B - 24.0, 8 * B, 48.0)))
	d = minf(d, _out(x, z, Rect2(46 * B - 26.0, 4 * B - 26.0, 5 * B + 52.0, 4 * B + 52.0)))
	if d < 4.0:
		return 0.0
	var east := smoothstep(2500.0, 3300.0, x)
	var n := 0.55 + 0.28 * sin(x * 0.011 + 1.3) * cos(z * 0.013) + 0.17 * sin(x * 0.031 - z * 0.023)
	n += 0.1 * sin(x * 0.083 + z * 0.061)
	var h := pow(clampf((d - 4.0) / lerpf(190.0, 150.0, east), 0.0, 1.0), 1.25) * lerpf(38.0, 150.0, east) * n
	return h * clampf((x - City.COAST_X) / 110.0, 0.0, 1.0)


## Poyraz tarafında zemin (kordon ve plaj dahil).
static func ground_y(x: float, z: float) -> float:
	return hill_y(x, z) if x >= City.COAST_X else Isles.height(x, z)


# ---------------------------------------------------------------- kurulum

static func build(c: City) -> void:
	var keep := c.rng
	c.rng = RandomNumberGenerator.new()
	c.rng.seed = SEED
	var lamps := c.lamp_positions.size()
	var body := c._body()
	Isles.build(c, body)
	_terrain(c, body)
	_shore(c, body)
	_roads(c, body)
	var deco := RandomNumberGenerator.new()
	deco.seed = SEED + 1

	c.pal_wall = WALLS
	c.pal_roof = ROOFS
	c.pal_row = WALLS
	c.pal_tile = ROOFS
	c.pal_grass = Color(0.34, 0.5, 0.22)
	c.pal_lot = Color(0.36, 0.5, 0.24)
	c.tree_cb = func(p: Vector3, _a: float, _b: float, _s: float) -> void: Marina._palm(c, body, p, deco)
	for i in range(30, 38):
		for j in range(3, 11):
			_block(c, Vector2i(i, j))
	_kordon(c, body, deco)
	_pier(c, body)
	_jetty(c, body)

	c.pal_wall = WOODS
	c.pal_roof = SNOWS
	c.pal_row = WOODS
	c.pal_tile = SNOWS
	c.pal_grass = Color(0.9, 0.93, 0.97)
	c.pal_lot = Color(0.88, 0.92, 0.96)
	c.tree_cb = func(p: Vector3, _a: float, _b: float, s: float) -> void: pine(c, body, p, deco, s * 0.85, true)
	for i in range(46, 51):
		for j in range(4, 8):
			_block(c, Vector2i(i, j))
	_woods(c, deco)
	c.ski_site = SkiSite.build(c, body)
	c.cave_site = CaveSite.build(c, body)

	c.pal_wall = City.PASTEL
	c.pal_roof = City.HOUSE_ROOFS
	c.pal_row = City.WARM
	c.pal_tile = City.TILES
	c.tree_cb = Callable()
	for k in range(lamps, c.lamp_positions.size()):  # yakın lambalara ışık: deniz listesi
		c.sea_lamps.append(c.lamp_positions[k])
	c.lamp_positions.resize(lamps)
	c.rng = keep


static func _block(c: City, b: Vector2i) -> void:
	var center := Vector3((b.x + 0.5) * B, 0.0, (b.y + 0.5) * B)
	var bs := B - City.ROAD_W
	var body := c._body()
	c._box(center + Vector3(0, City.CURB_H * 0.5, 0), Vector3(bs, City.CURB_H, bs), City.DISTRICTS[City.district_of_block(b)].walk, body, 0.0, 0.0)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			c._make_lamp(center + Vector3(sx * (bs * 0.5 - 0.8), City.CURB_H, sz * (bs * 0.5 - 0.8)), body, City.BAHCE, Vector3(sx, 0, sz).normalized())
	var inner := bs - City.SIDEWALK * 2.0
	var g := center + Vector3.UP * City.CURB_H
	match b:
		WHEEL_BLOCK:
			_funfair(c, g, inner, body)
		SQUARE_BLOCK:
			_square(c, g, inner, body)
		SPA_BLOCK:
			_spa(c, g, inner, body)
		PALM_BLOCK, PINE_BLOCK:
			c._park(b, g, inner, body, Vector2i(14, 18))
		_:
			if b.x == 30:
				_hotels(c, g, inner, body)
			elif b.x < 34 or (b.x >= 46 and (b == Vector2i(49, 6) or b == Vector2i(47, 5))):
				c._carsi(b, g, inner, body)
			else:
				c._bahce(b, g, inner, body)


## Deniz kıyısı blokları: iki otel, arada yüzme havuzu.
static func _hotels(c: City, g: Vector3, inner: float, body: StaticBody3D) -> void:
	c._box(g + Vector3(0, 0.04, 0), Vector3(inner, 0.08, inner), Color(0.8, 0.74, 0.62), null, 0.0, 0.0)
	for s: float in [-1.0, 1.0]:
		var p := g + Vector3(3.0, 0, s * (inner * 0.5 - 8.0))
		var size := Vector3(inner - 10.0, c.rng.randf_range(16.0, 34.0), 15.0)
		var col := c._pick(WALLS)
		if c._kit_on:
			c._office_floors(body, p, size, col)
		else:
			c._building(body, p, size, col)
	var w := Vector3(inner * 0.42, 0.0, 9.0)
	c._box(g + Vector3(-4.0, 0.12, 0), Vector3(w.x + 1.4, 0.12, w.z + 1.4), Color(0.93, 0.92, 0.88), null, 0.0, 420.0)
	_water(c, g + Vector3(-4.0, 0.2, 0), Vector2(w.x, w.z), Color(0.1, 0.55, 0.68, 0.92))
	for k in 4:
		_sunbed(c, g + Vector3(-12.0 + k * 5.0, 0.08, 6.6), PI)
	for k in 3:
		c._tree(g + Vector3(-inner * 0.5 + 2.0, 0, -8.0 + k * 8.0), body)


## Merkez meydanı: süs havuzu, tezgâhlar, banklar.
static func _square(c: City, g: Vector3, inner: float, body: StaticBody3D) -> void:
	c._box(g + Vector3(0, 0.03, 0), Vector3(inner, 0.06, inner), Color(0.82, 0.74, 0.62), null, 0.0, 0.0)
	for k in 7:
		c._box(g + Vector3(0, 0.065, -inner * 0.5 + 3.4 + k * 6.9), Vector3(inner, 0.02, 0.5), Color(0.62, 0.42, 0.32), null, 0.0, 260.0)
	if c._kit_on:
		c._kit("meydan_havuz", g, 0.0, Vector3.ONE * 0.8, Color(0.9, 0.86, 0.78), Color.WHITE, 450.0)
	c._col_cyl(body, g, 7.0, 1.0)
	for k in 6:
		var a := TAU * k / 6.0 + 0.5
		c._bench(g + Vector3(cos(a), 0, sin(a)) * 11.0, -a + PI * 0.5)
	for s: float in [-1.0, 1.0]:
		for k in 3:
			c._stall(g + Vector3(-14.0 + k * 14.0, 0, s * 18.5), Vector3(0, 0, -s), 6.0, body)
			c._tree(g + Vector3(-19.0 + k * 19.0, 0, s * 12.0), body)


## Dönme dolabın meydanı (dönen kısım: FerrisWheel).
static func _funfair(c: City, g: Vector3, inner: float, body: StaticBody3D) -> void:
	c._box(g + Vector3(0, 0.03, 0), Vector3(inner, 0.06, inner), Color(0.78, 0.7, 0.64), null, 0.0, 0.0)
	for s: float in [-1.0, 1.0]:  # A biçimli ayaklar
		for k: float in [-1.0, 1.0]:
			var a := g + Vector3(s * 2.6, 0.0, k * 8.0)
			var b := g + Vector3(s * 1.9, FerrisWheel.AXLE, 0.0)
			var d := b - a
			c._inst(c._box_mesh, Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())) * Basis.from_scale(Vector3(0.55, d.length(), 0.55)), (a + b) * 0.5), Color(0.95, 0.95, 0.95), 0.0)
			c._col_box(body, a + Vector3.UP * 1.5, Vector3(1.0, 3.0, 1.0))
	c._box(g + Vector3(0, 0.3, 0), Vector3(7.0, 0.5, 5.0), Color(0.3, 0.34, 0.42), body, 0.0, 400.0)
	# gişe ve renkli büfeler
	var cols := [Color(0.86, 0.22, 0.2), Color(0.2, 0.5, 0.75), Color(0.95, 0.72, 0.15), Color(0.25, 0.62, 0.42)]
	for k in 4:
		var p := g + Vector3(17.0, 0, -16.5 + k * 11.0)
		c._box(p + Vector3(0, 1.2, 0), Vector3(4.0, 2.4, 5.0), cols[k].lightened(0.55), body, 0.0, 420.0)
		c._box(p + Vector3(0, 0.6, 0), Vector3(4.1, 0.9, 5.1), cols[k], null, 0.0, 420.0)
		c._prism(p + Vector3(0, 2.4, 0), Vector3(5.0, 1.2, 5.8), cols[k], 0.0, 420.0)
		c._box(p + Vector3(-2.02, 1.65, 0), Vector3(0.08, 0.9, 3.4), Color(0.12, 0.13, 0.15), null, 0.0, 260.0)
	for x: float in [-19.0, 6.0]:
		for z: float in [-19.0, 19.0]:
			c._tree(g + Vector3(x, 0, z), body)
	c._foot(g, 8.0, 18.0, Color(0.85, 0.35, 0.4))


# ---------------------------------------------------------------- arazi, kumsal, yollar

static func _snowy(x: float, z: float) -> float:
	return smoothstep(SNOW_X - 110.0, SNOW_X + 110.0, x + 40.0 * sin(z * 0.017) + 22.0 * sin(x * 0.05 + z * 0.041))


static func _land_col(p: Vector3, up: float, k: float) -> Color:
	var snow := _snowy(p.x, p.z)
	var base := Color(0.4, 0.5, 0.24).lerp(Color(0.32, 0.45, 0.2), fposmod(sin(p.x * 0.01) * 3.0 + p.z * 0.004, 1.0))
	if p.x < City.COAST_X + 30.0:
		base = Color(0.6, 0.58, 0.38)
	if up < 0.83:
		base = Color(0.47, 0.43, 0.37)
	if p.y > 70.0:
		snow = 1.0
	base = base.lerp(Color(0.92, 0.94, 0.98) if up > 0.72 else Color(0.56, 0.57, 0.6), snow)
	return base.darkened(k * 0.08)


static func _terrain(c: City, body: StaticBody3D) -> void:
	# düz zemin: şehirlerin ve yolun altı
	c._col_box(body, Vector3(EDGE.position.x + 1100.0, -2.0, 510.0), Vector3(2200.0, 4.0, 2400.0))
	var draw := SurfaceTool.new()
	draw.begin(Mesh.PRIMITIVE_TRIANGLES)
	draw.set_smooth_group(-1)
	var hard := PackedVector3Array()
	var x0 := City.COAST_X
	var z0 := -560.0
	var step := 23.0
	var nx := 88
	var nz := 94
	var pts: Array = []
	for i in nx + 1:
		var row := PackedVector3Array()
		for j in nz + 1:
			var x := x0 + i * step
			var z := z0 + j * step
			var h := hill_y(x, z)
			# kenar dışında dağlar yükselir: ufuk kapanır
			h += pow(maxf(maxf(x - EDGE.end.x, EDGE.position.y - z), maxf(z - EDGE.end.y, 0.0)) / 60.0, 1.2) * 9.0 * clampf((x - x0) / 300.0, 0.0, 1.0) if (x > EDGE.end.x or z < EDGE.position.y or z > EDGE.end.y) else 0.0
			row.append(Vector3(x, h - 0.08, z))
		pts.append(row)
	for i in nx:
		for j in nz:
			if SkiSite.covers(i, j) or CaveSite.covers(i, j):   # pist ve mağara ağızları: ince yüzeyi SkiSite, CaveSite örer
				continue
			var q: Array[Vector3] = [pts[i][j], pts[i + 1][j], pts[i + 1][j + 1], pts[i][j + 1]]
			var top := maxf(maxf(q[0].y, q[1].y), maxf(q[2].y, q[3].y))
			for t: Array in ([[0, 1, 2], [0, 2, 3]] if (i + j) % 2 == 0 else [[0, 1, 3], [1, 2, 3]]):
				var nrm := (q[t[2]] - q[t[0]]).cross(q[t[1]] - q[t[0]]).normalized()
				var mid := (q[t[0]] + q[t[1]] + q[t[2]]) / 3.0
				draw.set_color(_land_col(mid, nrm.y, fposmod(sin(i * 12.9 + j * 78.2 + int(t[0]) * 3.1) * 43758.5, 1.0)))
				draw.set_normal(nrm)
				for v: int in t:
					draw.add_vertex(q[v])
					if top > 0.0:
						hard.append(q[v])
	var mesh := draw.commit()
	mesh.surface_set_material(0, ground_mat())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	c.add_child(mi)
	var cs := CollisionShape3D.new()
	var tri := ConcavePolygonShape3D.new()
	tri.set_faces(hard)
	cs.shape = tri
	body.add_child(cs)
	# görünmez sınır duvarları
	var mid2 := EDGE.get_center()
	c._col_box(body, Vector3(EDGE.end.x, 100.0, mid2.y), Vector3(4.0, 260.0, EDGE.size.y))
	for z: float in [EDGE.position.y, EDGE.end.y]:
		c._col_box(body, Vector3(mid2.x, 100.0, z), Vector3(EDGE.size.x, 260.0, 4.0))


static func _shore(c: City, body: StaticBody3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var nx := 10
	var sx := 7.6
	var nz := 214
	var sz := 10.0
	var pt := func(i: int, j: int) -> Vector3:
		var x := City.COAST_X + 0.5 - i * sx
		var z := -560.0 + j * sz
		return Vector3(x, shore_y(x, z) if i > 0 else 0.2, z)
	for i in nx:
		for j in nz:
			var q: Array[Vector3] = [pt.call(i + 1, j), pt.call(i, j), pt.call(i, j + 1), pt.call(i + 1, j + 1)]
			if maxf(maxf(q[0].y, q[1].y), maxf(q[2].y, q[3].y)) < -2.6:
				continue
			for t: Array in ([[0, 1, 2], [0, 2, 3]] if (i + j) % 2 == 0 else [[0, 1, 3], [1, 2, 3]]):
				var nrm := (q[t[2]] - q[t[0]]).cross(q[t[1]] - q[t[0]]).normalized()
				var my := (q[t[0]].y + q[t[1]].y + q[t[2]].y) / 3.0
				var k := fposmod(sin(i * 12.9 + j * 78.2 + int(t[0]) * 3.1) * 43758.5, 1.0)
				st.set_color((Color(0.88, 0.79, 0.57) if my > 0.04 else Color(0.66, 0.58, 0.41)).darkened(k * 0.07))
				st.set_normal(nrm)
				for v: int in t:
					st.add_vertex(q[v])
	var mesh := st.commit()
	mesh.surface_set_material(0, ground_mat())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	c.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	c.sea_rects.append([Rect2(City.COAST_X - 28.0, -560.0, 28.0, 2140.0), Color(0.78, 0.7, 0.48)])


static func _road(c: City, center: Vector3, size: Vector2, highway := false) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/road.gdshader")
	m.set_shader_parameter("block", City.BLOCK)
	m.set_shader_parameter("road_w", City.ROAD_W)
	m.set_shader_parameter("highway", highway)
	pm.material = m
	mi.mesh = pm
	mi.position = center
	c.add_child(mi)


static func _roads(c: City, body: StaticBody3D) -> void:
	var rw := City.ROAD_W
	for k: int in [1, 3]:
		var r: Rect2i = City.NETS[k]
		_road(c, Vector3(r.position.x + r.size.x * 0.5, 0, r.position.y + r.size.y * 0.5) * B, Vector2(r.size) * B + Vector2(rw, rw))
	var z := 6 * B
	var x0 := 38 * B + rw * 0.5
	var x1 := 46 * B - rw * 0.5
	_road(c, Vector3((x0 + x1) * 0.5, 0, z), Vector2(x1 - x0, rw), true)
	for s: float in [-1.0, 1.0]:  # korkuluk
		var ln := x1 - x0 - 8.0
		var gap := CaveSite.mouth(0).x                 # kuzeyde Damla Mağarası'nın patikasına açıklık
		var parts := [[x0 + 4.0, x1 - 4.0]] if s > 0.0 else [[x0 + 4.0, gap - 6.0], [gap + 6.0, x1 - 4.0]]
		for r: Array in parts:
			var mid := (float(r[0]) + float(r[1])) * 0.5
			ln = float(r[1]) - float(r[0])
			c._box(Vector3(mid, 0.62, z + s * 8.4), Vector3(ln, 0.32, 0.12), Color(0.75, 0.77, 0.8), null, 0.0, 0.0)
			c._col_box(body, Vector3(mid, 0.6, z + s * 8.4), Vector3(ln, 1.2, 0.3))
		var x := x0 + 5.0
		while x < x1 - 4.0:
			if s > 0.0 or absf(x - gap) > 5.9:
				c._box(Vector3(x, 0.4, z + s * 8.55), Vector3(0.14, 0.8, 0.14), Color(0.5, 0.52, 0.55), null, 0.0, 300.0)
			x += 7.0
		for k in 6:  # yol lambaları
			var p := Vector3(x0 + 45.0 + k * 90.0 + (0.0 if s > 0.0 else 45.0), 0.0, z + s * 9.6)
			if p.x < x1 - 6.0:
				c._make_lamp(p, body, City.MERKEZ, Vector3(0, 0, -s))
	# yön tabelaları
	_gantry(c, body, Vector3(x0 + 36.0, 0, z), -1.0, "KARÇAM  ·  KAPLICA")
	_gantry(c, body, Vector3(x1 - 36.0, 0, z), 1.0, "MERCAN  ·  PLAJ  ·  FERİBOT")


## Yolun üstünde tabela; face: yazının baktığı x yönü.
static func _gantry(c: City, body: StaticBody3D, p: Vector3, face: float, text: String) -> void:
	for s: float in [-1.0, 1.0]:
		c._box(p + Vector3(0, 3.6, s * 9.2), Vector3(0.35, 7.2, 0.35), Color(0.6, 0.62, 0.65), body, 0.0, 0.0)
	c._box(p + Vector3(0, 7.0, 0), Vector3(0.3, 0.3, 18.4), Color(0.6, 0.62, 0.65), null, 0.0, 0.0)
	c._box(p + Vector3(face * 0.2, 6.6, 0), Vector3(0.12, 2.0, 12.5), Color(0.05, 0.3, 0.2), null, 0.0, 0.0)
	Marina._label(c, text, p + Vector3(face * 0.3, 6.6, 0), PI * 0.5 * face, 118, Color.WHITE)


# ---------------------------------------------------------------- Mercan: kordon, iskele, feribot rıhtımı

static func _kordon(c: City, body: StaticBody3D, r: RandomNumberGenerator) -> void:
	var x0 := City.COAST_X
	var w := 30 * B - City.ROAD_W * 0.5 - x0
	var z0 := 3 * B - 7.0
	var z1 := 11 * B + 7.0
	c._box(Vector3(x0 + w * 0.5, 0.1, (z0 + z1) * 0.5), Vector3(w, City.CURB_H, z1 - z0), Color(0.82, 0.76, 0.66), body, 0.0, 0.0)
	var k := 0
	var z := z0 + 8.0
	while z < z1 - 6.0:
		if absf(z - JETTY_Z) > 11.0 and absf(z - PIER.z) > 5.0:
			match k % 3:
				0:
					Marina._palm(c, body, Vector3(x0 + 2.6, City.CURB_H - 0.05, z), r)
				1:
					c._bench(Vector3(x0 + 1.6, City.CURB_H, z), -PI * 0.5)
				2:
					Marina._lamp(c, Vector3(x0 + 3.0, City.CURB_H, z))
		k += 1
		z += 9.0
	c.sea_rects.append([Rect2(x0, z0, w, z1 - z0), Color(0.8, 0.74, 0.62)])
	# şemsiyeler ve şezlonglar
	var cols := [Color(0.9, 0.25, 0.2), Color(0.95, 0.95, 0.92), Color(0.15, 0.5, 0.72), Color(0.97, 0.75, 0.2)]
	for n in 34:
		var p := Vector3(x0 - r.randf_range(7.0, 19.0), 0, z0 + 14.0 + n * 16.0 + r.randf_range(-3.0, 3.0))
		if absf(p.z - JETTY_Z) < 14.0 or absf(p.z - PIER.z) < 7.0 or p.z > z1:
			continue
		p.y = shore_y(p.x, p.z)
		c._box(p + Vector3(0, 1.1, 0), Vector3(0.07, 2.2, 0.07), Color(0.9, 0.9, 0.88), null, 0.0, 260.0)
		c._inst(c._pyramid_mesh, Transform3D(Basis(Vector3.UP, r.randf()) * Basis.from_scale(Vector3(2.6, 0.6, 2.6)), p + Vector3(0, 2.4, 0)), cols[n % 4], 360.0)
		_sunbed(c, p + Vector3(0.2, 0, 1.3), PI * 0.5)
		if r.randf() < 0.6:
			_sunbed(c, p + Vector3(0.2, 0, -1.3), PI * 0.5)
	# cankurtaran kulesi
	var t := Vector3(x0 - 15.0, 0, 8 * B + 20.0)
	t.y = shore_y(t.x, t.z)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			c._box(t + Vector3(sx, 1.2, sz), Vector3(0.16, 2.6, 0.16), Color(0.9, 0.9, 0.88), null, 0.0, 400.0)
	c._box(t + Vector3(0, 2.5, 0), Vector3(2.6, 0.16, 2.6), Color(0.8, 0.2, 0.15), null, 0.0, 400.0)
	c._box(t + Vector3(0.3, 3.4, 0), Vector3(1.7, 1.7, 1.9), Color(0.96, 0.95, 0.9), null, 0.0, 400.0)
	c._box(t + Vector3(0, 4.4, 0), Vector3(2.7, 0.2, 2.7), Color(0.8, 0.2, 0.15), null, 0.0, 400.0)
	c._col_box(body, t + Vector3(0, 1.2, 0), Vector3(2.2, 2.4, 2.2))


static func _sunbed(c: City, p: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	c._box(p + Vector3(0, 0.28, 0), Vector3(0.7, 0.1, 1.5), Color(0.96, 0.94, 0.88), null, yaw, 200.0)
	c._inst(c._box_mesh, Transform3D(b * Basis(Vector3.RIGHT, 0.7) * Basis.from_scale(Vector3(0.7, 0.08, 0.8)), p + b * Vector3(0, 0.52, -0.95)), Color(0.96, 0.94, 0.88), 200.0)


static func _pier(c: City, body: StaticBody3D) -> void:
	var x1 := City.COAST_X - 2.4
	Isles.ramp(c, body, Vector3(City.COAST_X + 0.2, City.CURB_H, PIER.z), Vector3(x1, Marina.DECK_Y, PIER.z), 3.6, Marina.WOOD)
	Marina._deck(c, body, Vector3((PIER.x + x1) * 0.5, 0, PIER.z), Vector2(x1 - PIER.x, 3.6))
	Marina._deck(c, body, Vector3(PIER.x - 4.0, 0, PIER.z), Vector2(8.0, 11.0))
	var x := PIER.x + 2.0
	while x < x1 - 8.0:
		for s: float in [-1.0, 1.0]:
			Marina._pile(c, x, PIER.z + s * 1.72)
		x += 8.0
	for sx: float in [-7.8, 0.0]:
		for sz: float in [-5.4, 5.4]:
			Marina._pile(c, PIER.x + sx, PIER.z + sz)
	for k in 4:
		Marina._lamp(c, Vector3(PIER.x + 4.0 + k * 18.0, Marina.DECK_Y, PIER.z - 1.6))
	Marina._lamp(c, Vector3(PIER.x - 7.4, Marina.DECK_Y, PIER.z + 4.9))
	c._bench(Vector3(PIER.x - 6.6, Marina.DECK_Y, PIER.z), -PI * 0.5)
	for s: float in [-1.0, 1.0]:
		c._box(Vector3(x1 + 0.4, 2.0, PIER.z + s * 2.1), Vector3(0.24, 3.6, 0.24), Color(0.95, 0.95, 0.92), body, 0.0, 0.0)
	c._box(Vector3(x1 + 0.4, 3.7, PIER.z), Vector3(0.18, 0.8, 5.4), Color(0.1, 0.42, 0.5), null, 0.0, 0.0)
	for s: float in [-1.0, 1.0]:
		Marina._label(c, "MERCAN İSKELESİ", Vector3(x1 + 0.4 + s * 0.12, 3.7, PIER.z), PI * 0.5 * s, 62, Color.WHITE)


static func _jetty(c: City, body: StaticBody3D) -> void:
	var x0 := City.COAST_X - 44.0
	c._box(Vector3((x0 + City.COAST_X) * 0.5, -1.4, JETTY_Z), Vector3(44.0, 3.2, 17.0), Marina.CONCRETE, body, 0.0, 0.0)
	c.sea_rects.append([Rect2(x0, JETTY_Z - 8.5, 44.0, 17.0), Color(0.55, 0.54, 0.51)])
	for s: float in [-1.0, 1.0]:
		c._box(Vector3((x0 + City.COAST_X) * 0.5, 0.23, JETTY_Z + s * 8.1), Vector3(44.0, 0.06, 0.3), Color(0.9, 0.7, 0.1), null, 0.0, 360.0)
		for k in 4:
			c._cyl(Vector3(x0 + 2.0 + k * 12.0, 0.2, JETTY_Z + s * 7.2), 0.24, 0.6, Color(0.12, 0.12, 0.13), null, 260.0)
		Marina._lamp(c, Vector3(x0 + 12.0, City.CURB_H, JETTY_Z + s * 7.4))


# ---------------------------------------------------------------- Karçam: kaplıca, çamlar

static func _water(c: City, p: Vector3, size: Vector2, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.08
	m.metallic_specular = 0.7
	pm.material = m
	mi.mesh = pm
	mi.position = p
	mi.visibility_range_end = 450.0
	c.add_child(mi)


## Kaplıca: ahşap güverteye gömülü iki sıcak havuz (güneyden rampayla girilir), arkada hamam binası.
static func _spa(c: City, g: Vector3, inner: float, body: StaticBody3D) -> void:
	c._box(g + Vector3(0, 0.02, 0), Vector3(inner, 0.04, inner), Color(0.9, 0.93, 0.97), null, 0.0, 0.0)
	var wood := Color(0.46, 0.31, 0.2)
	for r: Rect2 in [Rect2(-20, -8, 40, 6), Rect2(-20, 12, 40, 5), Rect2(-20, -2, 4, 14), Rect2(-3, -2, 6, 14), Rect2(16, -2, 4, 14)]:
		var m := r.get_center()
		c._box(g + Vector3(m.x, SPA_DECK * 0.5, m.y), Vector3(r.size.x, SPA_DECK, r.size.y), wood, body, 0.0, 0.0)
		for k in int(r.size.y / 1.6):
			c._box(g + Vector3(m.x, SPA_DECK + 0.004, r.position.y + 0.8 + k * 1.6), Vector3(r.size.x, 0.01, 0.06), wood.darkened(0.35), null, 0.0, 110.0)
	Isles.ramp(c, body, g + Vector3(0, 0, 23.0), g + Vector3(0, SPA_DECK, 16.9), 5.0, wood.lightened(0.06))
	var rock := RandomNumberGenerator.new()
	rock.seed = 91
	for p: Rect2 in POOLS:
		var m := p.get_center()
		c._box(g + Vector3(m.x, 0.05, m.y), Vector3(p.size.x, 0.06, p.size.y), Color(0.36, 0.5, 0.5), null, 0.0, 0.0)
		Isles.ramp(c, body, g + Vector3(m.x, 0.04, p.end.y - 5.4), g + Vector3(m.x, SPA_DECK - 0.02, p.end.y + 0.1), 3.0, Color(0.55, 0.6, 0.6))
		_water(c, g + Vector3(m.x, SPA_WATER, m.y), p.size, Color(0.22, 0.68, 0.66, 0.72))
		_steam(c, g + Vector3(m.x, SPA_WATER + 0.2, m.y), p.size)
		for k in 16:  # havuzun kenar taşları
			var u := rock.randf()
			var e := Vector2(p.position.x + u * p.size.x, p.position.y) if k % 2 == 0 else Vector2(p.position.x if k % 4 == 1 else p.end.x, p.position.y + u * p.size.y)
			var s := rock.randf_range(0.5, 1.0)
			c._inst(c._box_mesh, Transform3D(Basis(Vector3.UP, rock.randf() * 6.0) * Basis.from_scale(Vector3(s, s * 0.6, s)), g + Vector3(e.x, SPA_DECK + 0.1, e.y)), Color(0.42, 0.43, 0.45), 260.0)
	# hamam binası
	var h := g + Vector3(0, 0, -16.0)
	c._box(h + Vector3(0, 2.4, 0), Vector3(30.0, 4.8, 12.0), Color(0.5, 0.33, 0.2), body, 0.0, 0.0)
	for k in 6:
		c._box(h + Vector3(0, 0.6 + k * 0.8, 0), Vector3(30.08, 0.06, 12.08), Color(0.36, 0.23, 0.14), null, 0.0, 300.0)
	c._prism(h + Vector3(0, 4.8, 0), Vector3(14.4, 4.4, 32.4), Color(0.94, 0.96, 0.99), PI * 0.5, 0.0)
	c._prism(h + Vector3(0, 4.7, 0), Vector3(14.0, 4.2, 32.6), Color(0.4, 0.26, 0.16), PI * 0.5, 0.0)
	c._box(h + Vector3(0, 1.5, 6.04), Vector3(2.6, 3.0, 0.14), Color(0.26, 0.17, 0.1), null, 0.0, 400.0)
	var win := BoxMesh.new()
	win.size = Vector3(2.0, 1.5, 0.1)
	win.material = BuildingKit.light_material()
	for x: float in [-11.5, -8.0, -4.5, 4.5, 8.0, 11.5]:
		c._box(h + Vector3(x, 2.3, 6.03), Vector3(2.4, 1.9, 0.08), Color(0.24, 0.16, 0.1), null, 0.0, 400.0)
		var mi := MeshInstance3D.new()
		mi.mesh = win
		mi.position = h + Vector3(x, 2.3, 6.06)
		mi.visibility_range_end = 500.0
		c.add_child(mi)
	c._box(h + Vector3(0, 4.1, 6.3), Vector3(10.5, 1.2, 0.2), Color(0.12, 0.3, 0.32), null, 0.0, 0.0)
	Marina._label(c, "KARÇAM KAPLICASI", h + Vector3(0, 4.1, 6.42), 0.0, 100, Color(1.0, 0.95, 0.8))
	for x: float in [-9.0, 9.0]:
		c._cyl(h + Vector3(x, 7.0, -1.0), 0.6, 3.0, Color(0.5, 0.45, 0.42), null, 0.0)
		c._smoke(h + Vector3(x, 10.6, -1.0))
	c._foot(h, 30.0, 12.0, Color(0.5, 0.36, 0.26))
	for p: Rect2 in POOLS:
		c.map_rects.append([Rect2(g.x + p.position.x, g.z + p.position.y, p.size.x, p.size.y), Color(0.2, 0.62, 0.62)])
	for x: float in [-19.0, 0.0, 19.0]:
		Marina._lamp(c, g + Vector3(x, SPA_DECK, -7.0))
	for x: float in [-21.5, 21.5]:
		for z: float in [-21.0, 6.0, 20.5]:
			c._tree(g + Vector3(x, 0, z), body)


static func _steam(c: City, p: Vector3, size: Vector2) -> void:
	var ps := CPUParticles3D.new()
	ps.position = p
	ps.amount = 26
	ps.lifetime = 4.5
	ps.preprocess = 4.5
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ps.emission_box_extents = Vector3(size.x * 0.45, 0.05, size.y * 0.45)
	ps.direction = Vector3.UP
	ps.spread = 20.0
	ps.initial_velocity_min = 0.3
	ps.initial_velocity_max = 0.7
	ps.gravity = Vector3(0.12, 0.1, 0.05)
	ps.scale_amount_min = 0.6
	ps.scale_amount_max = 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.0))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	ramp.add_point(0.35, Color(1, 1, 1, 0.22))
	ps.color_ramp = ramp
	var qm := QuadMesh.new()
	qm.size = Vector2(3.0, 3.0)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = c._puff_tex
	m.roughness = 1.0
	qm.material = m
	ps.mesh = qm
	ps.visibility_range_end = 220.0
	c.add_child(ps)


## Çam: gövde ve üst üste koniler; karlıysa uçları beyaz.
static func pine(c: City, body: StaticBody3D, p: Vector3, r: RandomNumberGenerator, k := 1.0, snow := false) -> void:
	var h := r.randf_range(6.0, 10.0) * k
	if body:
		c._col_cyl(body, p, 0.3, 3.0)
	c._inst(c._cyl_mesh, Transform3D(Basis.from_scale(Vector3(0.4 * k, h * 0.3, 0.4 * k)), p + Vector3.UP * h * 0.15), Color(0.33, 0.23, 0.15), 600.0)
	var green := Color(0.13, 0.32, 0.2).lerp(Color(0.18, 0.38, 0.2), r.randf())
	for s in 3:
		var w := h * (0.46 - s * 0.11)
		var y := h * (0.36 + s * 0.22)
		var yaw := Basis(Vector3.UP, r.randf() * 1.5)
		c._inst(c._pyramid_mesh, Transform3D(yaw * Basis.from_scale(Vector3(w, h * 0.4, w)), p + Vector3.UP * y), green.lightened(s * 0.05), 900.0)
		if snow:
			c._inst(c._pyramid_mesh, Transform3D(yaw * Basis.from_scale(Vector3(w * 0.62, h * 0.25, w * 0.62)), p + Vector3.UP * (y + h * 0.085)), Color(0.93, 0.95, 0.99), 900.0)


## Dağların etekleri: kıyıda palmiye ve çalı, içeride çam ormanı.
static func _woods(c: City, r: RandomNumberGenerator) -> void:
	var n := 0
	for k in 2600:
		if n >= 420:
			break
		var p := Vector3(r.randf_range(City.COAST_X + 30.0, EDGE.end.x - 20.0), 0, r.randf_range(-150.0, 1080.0))
		p.y = hill_y(p.x, p.z)
		if p.y < 0.6 or p.y > 62.0:
			continue
		var near := _out(p.x, p.z, Rect2(38 * B, 5 * B, 13 * B, 3 * B))
		if r.randf() < clampf(near / 420.0, 0.0, 0.85):
			continue
		if CaveSite.patch_at(p.x, p.z) >= 0 and CaveSite.local(CaveSite.patch_at(p.x, p.z), p.x, p.z).abs().y < 16.0:  # mağaranın önü açık
			continue
		if SkiSite.BOX.has_point(Vector2(p.x, p.z)) and SkiSite.off(p.x, p.z) < 75.0:  # pistin ağaçlarını SkiSite diker
			continue
		n += 1
		if p.x < 2560.0:
			if n % 3 == 0:
				Marina._bush(c, p - Vector3.UP * 0.2, r)
			else:
				var s := r.randf_range(0.8, 1.5)
				c._inst(c._trunk_mesh, Transform3D(Basis.IDENTITY, p + Vector3(0, 1.2, 0)), Color.WHITE, 700.0)
				c._inst(c._leaf_mesh, Transform3D(Basis.from_scale(Vector3(s, s, s)), p + Vector3(0, 3.9, 0)), Color(0.28, 0.44, 0.18).lerp(Color(0.4, 0.5, 0.2), r.randf()), 700.0)
		else:
			pine(c, null, p - Vector3.UP * 0.3, r, r.randf_range(0.9, 1.5), _snowy(p.x, p.z) > 0.5)
