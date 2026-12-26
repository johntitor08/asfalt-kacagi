class_name Isles
## Boğazdaki adalar (Martı Adası Marina'dadır): Kızıltepe (yanardağ), Fener Adası, Harabe Adası.
## Yerleşim sabittir; şehrin rastgele sayı üretecini kullanmaz.

enum { VOLCANO, LIGHT, RUINS }
## [merkez, yarıçap, tepe yüksekliği, tür, ad]
const LIST := [
	[Vector3(1800.0, 0.0, 110.0), 62.0, 30.0, VOLCANO, "Kızıltepe"],
	[Vector3(1480.0, 0.0, 1080.0), 32.0, 5.0, LIGHT, "Fener Adası"],
	[Vector3(1830.0, 0.0, 1010.0), 52.0, 7.5, RUINS, "Harabe Adası"],
]
const CRATER := 0.24         # kraterin yarıçapı (adanın yarıçapına oranı)
const STONE := Color(0.78, 0.74, 0.64)


## Deniz tarafındaki herhangi bir noktada zemin yüksekliği (adalar ve Mercan plajı; açık denizde -3).
static func height(x: float, z: float) -> float:
	var h := Marina.island_y(x, z)
	for i in LIST.size():
		h = maxf(h, isle_y(i, x, z))
	h = maxf(h, PrisonSite.land_y(x, z))
	return maxf(h, Lands.shore_y(x, z))


static func isle_y(i: int, x: float, z: float) -> float:
	var c: Vector3 = LIST[i][0]
	var rad: float = LIST[i][1]
	var peak: float = LIST[i][2]
	var d := Vector2(x - c.x, z - c.z)
	if absf(d.x) > rad * 1.6 or absf(d.y) > rad * 1.6:
		return -3.0
	var a := atan2(d.y, d.x)
	var r := d.length() / (rad * (1.0 + 0.09 * sin(a * 3.0 + i * 1.7) + 0.06 * sin(a * 5.0 + i)))
	if r > 1.35:
		return -3.0
	var h: float
	if LIST[i][3] == VOLCANO:
		h = peak * pow(maxf(1.0 - r * 1.08, 0.0), 1.15) - 0.1 + 1.3 * clampf((0.98 - r) * 6.0, 0.0, 1.0)
		if r < CRATER + 0.08:  # krater: kenarı düz, içi çukur
			var rim := peak * pow(1.0 - (CRATER + 0.08) * 1.08, 1.15) + 1.2
			h = rim - 4.6 * smoothstep(0.0, 1.0, clampf((CRATER - r) / 0.15, 0.0, 1.0))
	else:
		h = peak * pow(maxf(1.0 - r * r * 0.82, 0.0), 1.7) - 0.25
		if LIST[i][3] == RUINS:  # ortası düz tapınak tepesi
			h = minf(h, peak * 0.72)
	if LIST[i][3] != RUINS or h < peak * 0.6:
		h += 0.3 * sin(x * 0.4) * cos(z * 0.35) * clampf(1.2 - r, 0.0, 1.0)
	return h - maxf(r - 0.92, 0.0) * 5.5


## Kraterdeki lavın ortası.
static func lava() -> Vector3:
	var c: Vector3 = LIST[0][0]
	return Vector3(c.x, isle_y(0, c.x, c.z) + 0.9, c.z)


static func dock(i: int) -> Vector3:
	var c: Vector3 = LIST[i][0]
	return Vector3(c.x - float(LIST[i][1]) - 7.0, Marina.DECK_Y, c.z)


static func build(c: City, body: StaticBody3D) -> void:
	for i in LIST.size():
		_ground(c, body, i)
		_dock(c, body, i)
	_volcano(c, body)
	_light(c, body)
	_ruins(c, body)
	PrisonSite.build_isle(c, body)


static func _ground(c: City, body: StaticBody3D, i: int) -> void:
	var o: Vector3 = LIST[i][0]
	var rad: float = LIST[i][1]
	var kind: int = LIST[i][3]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var n := 44 if kind == VOLCANO else 36
	var ext := rad * 1.45
	var step := ext * 2.0 / n
	var pts: Array = []
	for a in n + 1:
		var row := PackedVector3Array()
		for b in n + 1:
			var x := o.x - ext + a * step
			var z := o.z - ext + b * step
			row.append(Vector3(x, isle_y(i, x, z), z))
		pts.append(row)
	for a in n:
		for b in n:
			var q: Array[Vector3] = [pts[a][b], pts[a + 1][b], pts[a + 1][b + 1], pts[a][b + 1]]
			if maxf(maxf(q[0].y, q[1].y), maxf(q[2].y, q[3].y)) < -1.9:
				continue
			for t: Array in ([[0, 1, 2], [0, 2, 3]] if (a + b) % 2 == 0 else [[0, 1, 3], [1, 2, 3]]):
				var my := (q[t[0]].y + q[t[1]].y + q[t[2]].y) / 3.0
				var nrm := (q[t[2]] - q[t[0]]).cross(q[t[1]] - q[t[0]]).normalized()
				var k := fposmod(sin(a * 12.9 + b * 78.2 + int(t[0]) * 3.1) * 43758.5, 1.0)
				st.set_color(_tint(kind, my, nrm.y).darkened(k * 0.1))
				st.set_normal(nrm)
				for v: int in t:
					st.add_vertex(q[v])
	var mesh := st.commit()
	mesh.surface_set_material(0, Lands.ground_mat())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	c.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	var flat := Vector2(o.x, o.z)
	c.sea_circles.append([flat, rad, [Color(0.3, 0.26, 0.25), Color(0.6, 0.57, 0.5), Color(0.74, 0.66, 0.44)][kind]])
	c.sea_circles.append([flat, rad * 0.62, [Color(0.42, 0.24, 0.2), Color(0.36, 0.44, 0.3), Color(0.32, 0.47, 0.24)][kind]])
	if kind == VOLCANO:
		c.sea_circles.append([flat, rad * CRATER, Color(1.0, 0.45, 0.1)])


static func _tint(kind: int, y: float, up: float) -> Color:
	if kind == VOLCANO:
		if y < 1.1:
			return Color(0.2, 0.19, 0.2)  # kara kum
		if y < 8.0 and up > 0.9:
			return Color(0.3, 0.34, 0.2)
		return Color(0.36, 0.22, 0.18) if up > 0.8 else Color(0.28, 0.18, 0.16)
	if y < 0.12:
		return Color(0.62, 0.55, 0.38)
	if kind == LIGHT:
		return Color(0.4, 0.47, 0.27) if y > 1.6 and up > 0.85 else Color(0.56, 0.54, 0.5)
	if y > 1.25:
		return Color(0.38, 0.52, 0.24) if up > 0.8 else Color(0.5, 0.47, 0.42)
	return Color(0.84, 0.75, 0.52)


## Batı kıyısında küçük iskele, kıyıya kadar.
static func _dock(c: City, body: StaticBody3D, i: int) -> void:
	var d := dock(i)
	var o: Vector3 = LIST[i][0]
	var x1 := d.x  # kıyı: zeminin güverteye yetiştiği yer
	while x1 < o.x and isle_y(i, x1, o.z) < Marina.DECK_Y - 0.05:
		x1 += 0.5
	var x0 := d.x - 7.0
	Marina._deck(c, body, Vector3((x0 + x1 + 0.6) * 0.5, Marina.DECK_Y, o.z), Vector2(x1 + 0.6 - x0, 2.4))
	for s: float in [-1.0, 1.0]:
		for u: float in [0.4, 5.4, 10.4]:
			Marina._pile(c, x0 + u, o.z + s * 1.1)
	Marina._lamp(c, Vector3(x0 + 0.5, Marina.DECK_Y, o.z - 0.9))


static func _volcano(c: City, _body: StaticBody3D) -> void:
	var l := lava()
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = float(LIST[0][1]) * (CRATER - 0.015)
	cm.bottom_radius = cm.top_radius
	cm.height = 0.1
	cm.radial_segments = 26
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded;
varying vec3 w;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float a = n(w.xz * 0.45 + vec2(TIME * 0.06, 0.0)) * 0.6 + n(w.xz * 1.1 - vec2(0.0, TIME * 0.09)) * 0.4;
	float crust = smoothstep(0.42, 0.58, a);
	ALBEDO = mix(vec3(2.6, 0.75, 0.08), vec3(0.16, 0.05, 0.03), crust);
}
"""
	m.shader = sh
	cm.material = m
	mi.mesh = cm
	mi.position = l
	c.add_child(mi)
	var li := OmniLight3D.new()
	li.light_color = Color(1.0, 0.45, 0.12)
	li.light_energy = 4.0
	li.omni_range = 26.0
	li.distance_fade_enabled = true
	li.distance_fade_begin = 260.0
	li.distance_fade_length = 60.0
	li.position = l + Vector3.UP * 4.0
	c.add_child(li)
	c._smoke(l + Vector3.UP * 5.0)
	c._smoke(l + Vector3(4.0, 8.0, 2.0))
	var r := RandomNumberGenerator.new()
	r.seed = 512
	var o: Vector3 = LIST[0][0]
	for k in 60:
		var a := r.randf() * TAU
		var d := float(LIST[0][1]) * r.randf_range(0.34, 0.95)
		var p := o + Vector3(cos(a) * d, 0, sin(a) * d)
		if p.x < o.x and absf(p.z - o.z) < 5.0:
			continue  # patika
		p.y = isle_y(0, p.x, p.z)
		var s := r.randf_range(0.4, 1.5)
		c._inst(c._box_mesh, Transform3D(Basis.from_euler(Vector3(r.randf(), r.randf() * 6.0, r.randf())) * Basis.from_scale(Vector3(s, s * 0.8, s * 1.1)), p), Color(0.22, 0.17, 0.16).lightened(r.randf() * 0.1), 300.0)


static func _light(c: City, body: StaticBody3D) -> void:
	var o: Vector3 = LIST[1][0]
	var p := Vector3(o.x + 4.0, 0, o.z)
	p.y = isle_y(1, p.x, p.z) - 0.5
	if c._kit_on:
		c._kit("liman_fener", p, 0.0, Vector3.ONE, Color.WHITE, Color.WHITE, 0.0)
	else:
		c._cyl(p, 2.6, 26.0, Color(0.95, 0.95, 0.93), null, 0.0)
	c._col_cyl(body, p, 6.0, 1.6)
	c._col_cyl(body, p + Vector3.UP * 1.6, 2.6, 24.0)
	c._inst(c._glow_mesh, Transform3D(Basis.from_scale(Vector3(2.2, 2.2, 2.2)), p + Vector3.UP * 27.6), Color.WHITE, 0.0)
	# bekçi kulübesi
	var h := Vector3(o.x - 8.0, 0, o.z + 10.0)
	h.y = isle_y(1, h.x, h.z)
	c._box(h + Vector3(0, 1.3, 0), Vector3(5.0, 3.2, 4.0), Color(0.93, 0.92, 0.88), body, 0.2, 0.0)
	c._prism(h + Vector3(0, 2.9, 0), Vector3(5.8, 1.6, 4.8), Color(0.62, 0.2, 0.15), 0.2, 0.0)
	c._box(h + Vector3(0.4, 1.0, -2.0), Vector3(1.0, 2.0, 0.14), Color(0.16, 0.36, 0.52), null, 0.2, 260.0)
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for k in 26:
		var a := r.randf() * TAU
		var d := float(LIST[1][1]) * r.randf_range(0.6, 1.0)
		var q := o + Vector3(cos(a) * d, 0, sin(a) * d)
		if q.x < o.x and absf(q.z - o.z) < 4.0:
			continue
		q.y = isle_y(1, q.x, q.z)
		var s := r.randf_range(0.6, 2.0)
		c._inst(c._box_mesh, Transform3D(Basis.from_euler(Vector3(r.randf(), r.randf() * 6.0, r.randf())) * Basis.from_scale(Vector3(s, s, s * 1.2)), q), Color(0.52, 0.5, 0.47).darkened(r.randf() * 0.2), 300.0)


static func _ruins(c: City, body: StaticBody3D) -> void:
	var o: Vector3 = LIST[2][0]
	var top := isle_y(2, o.x, o.z)
	var g := Vector3(o.x, top, o.z)
	for k in 3:  # basamaklı taban
		c._box(g + Vector3(0, 0.1 + k * 0.22, 0), Vector3(22.0 - k * 1.2, 0.24, 14.0 - k * 1.2), STONE.darkened(0.06 * k), body, 0.0, 0.0)
	for s: float in [-1.0, 1.0]:  # basamaklara çıkan rampa
		ramp(c, body, g + Vector3(s * 13.4, 0.05, 0), g + Vector3(s * 9.6, 0.66, 0), 5.0, STONE.darkened(0.12))
	var fl := g + Vector3.UP * 0.66
	var r := RandomNumberGenerator.new()
	r.seed = 3021
	for sx in 6:
		for s: float in [-1.0, 1.0]:
			var p := fl + Vector3(-8.4 + sx * 3.36, 0, s * 4.9)
			var h := 5.2 if r.randf() < 0.6 else r.randf_range(1.0, 3.4)  # bir kısmı kırık
			c._cyl(p, 0.62, 0.3, STONE, null, 420.0)
			c._cyl(p + Vector3.UP * 0.3, 0.45, h, STONE.lightened(0.06), body, 420.0)
			if h > 5.0:
				c._box(p + Vector3.UP * (h + 0.45), Vector3(1.3, 0.35, 1.3), STONE, null, 0.0, 420.0)
	c._box(fl + Vector3(-5.0, 6.2, -4.9), Vector3(8.4, 0.8, 1.2), STONE.darkened(0.05), null, 0.0, 420.0)
	c._box(fl + Vector3(0, 0.45, 0), Vector3(2.6, 0.9, 1.6), STONE.darkened(0.12), body, 0.0, 300.0)  # sunak
	for k in 26:
		var a := r.randf() * TAU
		var d := float(LIST[2][1]) * r.randf_range(0.36, 0.72)
		var p := o + Vector3(cos(a) * d, 0, sin(a) * d)
		if p.x < o.x and absf(p.z - o.z) < 5.0:
			continue
		p.y = isle_y(2, p.x, p.z) - 0.1
		if k % 3 == 0:
			Marina._palm(c, body, p, r)
		elif k % 3 == 1:
			Marina._bush(c, p, r)
		else:
			c._inst(c._cyl_mesh, Transform3D(Basis.from_euler(Vector3(PI * 0.5, r.randf() * 6.0, 0)) * Basis.from_scale(Vector3(0.9, r.randf_range(0.9, 2.4), 0.9)), p + Vector3.UP * 0.4), STONE, 300.0)


## a'dan b'ye eğimli yürüme/sürme yüzeyi (üst yüzleri a ve b yüksekliğinde).
static func ramp(c: City, body: StaticBody3D, a: Vector3, b: Vector3, width: float, col: Color) -> void:
	var d := b - a
	var basis := Basis.looking_at(d.normalized(), Vector3.UP)
	var size := Vector3(width, 0.24, d.length() + 0.06)
	var xf := Transform3D(basis, (a + b) * 0.5 - basis.y * 0.12)
	c._inst(c._box_mesh, xf * Transform3D(Basis.from_scale(size), Vector3.ZERO), col, 0.0)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = xf
	body.add_child(cs)
