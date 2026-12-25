class_name CaveSite
extends Node3D
## Poyraz dağlarındaki üç mağaranın yeri ve biçimi. Dağ 23 m'lik kaba bir yüzeydir; mağara ağzının çevresindeki
## gözleri Lands örmez, burada ince bir yama örülür: ağza inen yarma, dik kaya yüzü ve ortasında açık kemer. Kemerden
## içeri tünel gider (yol noktalarından geçen halkalar), odalarda genişler. İçerinin ışığı köşelere işlenir.
## Rastgele sayı üretecini ve map_rects'i KULLANMAZ: şehrin parmak izi değişmesin. Kurallar Caves'tedir.

const STEP := 23.0
const X0 := City.COAST_X
const Z0 := -560.0
const SUB := 16                       # yamanın bir gözündeki kare sayısı
const FRONT := 3                      # yama: ağzın önünde, arkasında ve yanlarında kaç göz
const BACK := 1
const SIDE := 2
const TRENCH := 60.0                  # yarmanın boyu
const RINGS := 1.7                    # halkaların arası
const WALLS := 14                     # kemerin parça sayısı
const FLOORS := 6

## agiz: kaba ızgaradaki köşe (i, j); yon: içeri giden yön; yol: [içeri u, sağa v, zemin y, yarı genişlik, tavan]
const LIST := [
	{"ad": "Damla Mağarası", "agiz": Vector2i(42, 39), "yon": Vector2i(0, -1), "tema": 0,
		"yol": [[0, 0, 1.2, 4.2, 5.4], [12, 0, 1.0, 3.6, 5.0], [26, 5, 0.6, 4.2, 5.6], [42, 8, 0.4, 12.5, 11.0], [58, 3, 0.4, 6.0, 7.0], [74, -7, 1.2, 4.0, 5.2], [92, -10, 2.4, 11.0, 12.0], [106, -6, 3.0, 6.0, 7.0]]},
	{"ad": "Buz Mağarası", "agiz": Vector2i(67, 37), "yon": Vector2i(1, 0), "tema": 1,
		"yol": [[0, 0, 0.7, 4.4, 5.6], [14, 0, 1.4, 3.8, 5.2], [30, -6, 3.0, 5.0, 7.0], [48, -9, 4.0, 14.0, 15.0], [66, -2, 4.6, 5.0, 6.5], [84, 8, 7.0, 4.2, 6.0], [104, 9, 9.0, 13.0, 16.0], [118, 6, 9.6, 6.0, 8.0]]},
	{"ad": "Kristal Mağarası", "agiz": Vector2i(7, 65), "yon": Vector2i(0, 1), "tema": 2,
		"yol": [[0, 0, 7.0, 4.2, 5.2], [14, 0, 5.4, 3.6, 4.8], [30, 4, 2.8, 4.0, 5.4], [46, 3, 1.6, 9.0, 9.0], [62, -4, 1.0, 5.0, 6.0], [78, 0, 0.6, 13.5, 13.5], [92, 6, 0.6, 7.0, 8.0]]},
]
const ROCK := [Color(0.50, 0.43, 0.35), Color(0.52, 0.72, 0.86), Color(0.36, 0.32, 0.42)]
const FLOOR := [Color(0.42, 0.36, 0.29), Color(0.74, 0.84, 0.92), Color(0.31, 0.28, 0.34)]
const GLOW := [Color(1.0, 0.66, 0.25), Color(0.25, 0.75, 1.0), Color(0.78, 0.32, 1.0)]   # toplanan kristaller
const BASE := [0.085, 0.10, 0.075]     # hiç ışık almayan yüzey (buz ışığı geçirir)
const LAMP := Color(1.0, 0.72, 0.4)
const GEMS := 8

## Her mağara için hesaplananlar: merkez çizgisi [konum, yön, yarı genişlik, tavan], kristaller, lambalar, sandık.
static var data: Array = []
static var _noise: FastNoiseLite
static var _mat: ShaderMaterial

var inner: Array[Node3D] = []          # içerinin görünen parçaları (uzaktan çizilmez)


# ---------------------------------------------------------------- yer

static func mouth(k: int) -> Vector3:
	var a: Vector2i = LIST[k].agiz
	return Vector3(X0 + a.x * STEP, float(LIST[k].yol[0][2]), Z0 + a.y * STEP)


static func dir(k: int) -> Vector3:
	var d: Vector2i = LIST[k].yon
	return Vector3(d.x, 0.0, d.y)


static func right(k: int) -> Vector3:
	return dir(k).cross(Vector3.UP)


## (x, z) → mağaranın kendi ekseni: x içeri, y sağa.
static func local(k: int, x: float, z: float) -> Vector2:
	var p := Vector3(x, 0.0, z) - mouth(k) * Vector3(1, 0, 1)
	return Vector2(p.dot(dir(k)), p.dot(right(k)))


static func world(k: int, u: float, v: float, y: float) -> Vector3:
	var m := mouth(k)
	return Vector3(m.x, y, m.z) + dir(k) * u + right(k) * v


## Bu noktanın yaması (-1: yok).
static func patch_at(x: float, z: float) -> int:
	for k in LIST.size():
		var l := local(k, x, z)
		if l.x >= -FRONT * STEP - 0.01 and l.x <= BACK * STEP + 0.01 and absf(l.y) <= SIDE * STEP + 0.01:
			return k
	return -1


## Kaba arazinin (i, j) gözü yamanın mı?
static func covers(i: int, j: int) -> bool:
	return patch_at(X0 + (i + 0.5) * STEP, Z0 + (j + 0.5) * STEP) >= 0


## Yamanın yüzeyi. raw: doğal arazi (Lands._hill).
static func shape(k: int, x: float, z: float, up_side := false) -> float:
	var gx := (x - X0) / STEP
	var gz := (z - Z0) / STEP
	var i := floorf(gx + 0.0001)
	var j := floorf(gz + 0.0001)
	var fx := clampf(gx - i, 0.0, 1.0)
	var fz := clampf(gz - j, 0.0, 1.0)
	var c := func(a: float, b: float) -> float: return Lands._hill(X0 + (i + a) * STEP, Z0 + (j + b) * STEP)
	var h: float = lerpf(lerpf(c.call(0.0, 0.0), c.call(1.0, 0.0), fx), lerpf(c.call(0.0, 1.0), c.call(1.0, 1.0), fx), fz)
	var l := local(k, x, z)
	var edge := minf(minf(l.x + FRONT * STEP, BACK * STEP - l.x), SIDE * STEP - absf(l.y))
	var in_k := smoothstep(0.0, 9.0, edge)
	h += _rough(x, z) * in_k * minf(h * 0.06, 0.45)
	var floor_y := mouth(k).y
	if l.x < -0.001 or (l.x < 0.001 and not up_side):   # yarma
		var t := -l.x
		if t >= TRENCH:
			return h
		var y := lerpf(floor_y, h, smoothstep(TRENCH * 0.3, TRENCH, t))
		var w := float(LIST[k].yol[0][3]) + 1.4 + t * 0.05
		var slope := 2.0 + absf(h - y) * 0.75
		return lerpf(h, y, 1.0 - smoothstep(w, w + slope, absf(l.y)))
	# ağzın üstünde kaya alnı: kemer hep arazinin altında kalır
	var brow := (1.0 - smoothstep(6.0, 17.0, absf(l.y))) * (1.0 - smoothstep(6.0, 21.0, l.x))
	return maxf(h, lerpf(h, maxf(h + 1.5, floor_y + float(LIST[k].yol[0][4]) + 3.4 + _rough(x * 1.7, z * 1.7) * 0.9), brow))


static func _rough(x: float, z: float) -> float:
	return sin(x * 0.61 + z * 0.23) * 0.5 + sin(z * 0.83 - x * 0.37 + 1.7) * 0.5


# ---------------------------------------------------------------- merkez çizgisi

static func _noise3(p: Vector3) -> float:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 77
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 1.0
		_noise.fractal_octaves = 2
	return _noise.get_noise_3dv(p)


static func _plan() -> void:
	if not data.is_empty():
		return
	for k in LIST.size():
		var pts: Array = LIST[k].yol
		var line := []
		for i in pts.size() - 1:
			var a: Array = pts[i]
			var b: Array = pts[i + 1]
			var pre: Array = pts[maxi(i - 1, 0)]
			var post: Array = pts[mini(i + 2, pts.size() - 1)]
			var n := maxi(roundi(Vector2(b[0] - a[0], b[1] - a[1]).length() / RINGS), 1)
			for s in n + (1 if i == pts.size() - 2 else 0):
				var t := float(s) / n
				var v := []
				for q in 5:
					v.append(cubic_interpolate(float(a[q]), float(b[q]), float(pre[q]), float(post[q]), t) if q < 3 else lerpf(float(a[q]), float(b[q]), smoothstep(0.0, 1.0, t)))
				line.append([world(k, v[0], v[1], v[2]), Vector3.ZERO, v[3], v[4]])
		for i in line.size():
			var d: Vector3 = line[mini(i + 1, line.size() - 1)][0] - line[maxi(i - 1, 0)][0]
			d.y = 0.0
			line[i][1] = dir(k) if i == 0 else d.normalized()
		var gems := []
		var lamps := []
		var n := line.size()
		for g in GEMS:   # duvar diplerinde, nöbetleşe iki yanda
			var i := clampi(roundi(lerpf(n * 0.2, n * 0.93, (g + 0.5) / GEMS)), 0, n - 1)
			var side := 1.0 if g % 2 == 0 else -1.0
			gems.append(_wall_spot(line[i], side, 1.15))
		for g in 5:      # eski madenci lambaları: öbür yanda
			var i := clampi(roundi(lerpf(5.0, n * 0.95, g / 4.0)), 0, n - 1)
			lamps.append(_wall_spot(line[i], -1.0 if g % 2 == 0 else 1.0, 0.55) + Vector3.UP * 2.1)
		var last: Array = line[n - 3]
		data.append({"yol": line, "kristal": gems, "lamba": lamps, "sandik": (last[0] as Vector3), "bak": -(last[1] as Vector3)})


static func _wall_spot(ring: Array, side: float, gap: float) -> Vector3:
	var r := (ring[1] as Vector3).cross(Vector3.UP)
	return (ring[0] as Vector3) + r * side * (float(ring[2]) * 0.9 - gap)


## p hangi mağarada: [k, derinlik (ağızdan m)], dışarıda [-1, 0].
static func locate(p: Vector3) -> Array:
	_plan()
	for k in LIST.size():
		if p.distance_squared_to(mouth(k)) > 22500.0:
			continue
		var line: Array = data[k].yol
		for i in line.size():
			var q: Array = line[i]
			var d: Vector3 = p - q[0]
			if d.y < -1.5 or d.y > float(q[3]) + 0.8:
				continue
			if absf(d.dot(q[1])) < RINGS and Vector2(d.x, d.z).length() < float(q[2]) + 1.2 and local(k, p.x, p.z).x > -0.2:
				return [k, i * RINGS]
	return [-1, 0.0]


# ---------------------------------------------------------------- kurulum

static func build(c: City, body: StaticBody3D) -> CaveSite:
	_plan()
	var s := CaveSite.new()
	c.add_child(s)
	for k in LIST.size():
		var edge := s._patch(k, body)
		s._cliff(k, edge, body)
		s._tunnel(k, body)
		s._sign(k, body)
	return s


static func mat() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/magara.gdshader")
	return _mat


func _add(mesh: ArrayMesh, m: Material, hard: PackedVector3Array, body: StaticBody3D) -> MeshInstance3D:
	mesh.surface_set_material(0, m)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	if hard.size() > 0:
		var tri := ConcavePolygonShape3D.new()
		tri.backface_collision = true
		tri.set_faces(hard)
		var cs := CollisionShape3D.new()
		cs.shape = tri
		body.add_child(cs)
	return mi


## Arazi yaması. Ağız çizgisinin iki yanındaki yükseklikleri döndürür: v -> [yarma, dağ].
func _patch(k: int, body: StaticBody3D) -> Dictionary:
	var fine := STEP / SUB
	var nu := (FRONT + BACK) * SUB
	var nv := SIDE * 2 * SUB
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var hard := PackedVector3Array()
	var rows := []
	for i in nu + 1:
		var low := PackedVector3Array()
		var high := PackedVector3Array()
		for j in nv + 1:
			var p := world(k, i * fine - FRONT * STEP, j * fine - SIDE * STEP, 0.0)
			low.append(Vector3(p.x, shape(k, p.x, p.z) - 0.08, p.z))
			high.append(Vector3(p.x, shape(k, p.x, p.z, true) - 0.08, p.z) if i == FRONT * SUB else low[j])
		rows.append([low, high])
	for i in nu:
		for j in nv:
			var a: PackedVector3Array = rows[i][1]
			var b: PackedVector3Array = rows[i + 1][0]
			var q: Array[Vector3] = [a[j], b[j], b[j + 1], a[j + 1]]
			for t: Array in ([[0, 1, 2], [0, 2, 3]] if (i + j) % 2 == 0 else [[0, 1, 3], [1, 2, 3]]):
				var tri: Array[Vector3] = [q[t[0]], q[t[1]], q[t[2]]]
				var nrm := (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
				if nrm.y < 0.0:   # Godot'da ön yüz saat yönündedir
					tri = [tri[0], tri[2], tri[1]]
					nrm = -nrm
				var mid := (tri[0] + tri[1] + tri[2]) / 3.0
				var col := Lands._land_col(mid, nrm.y, fposmod(sin(i * 12.9 + j * 78.2 + int(t[0]) * 3.1) * 43758.5, 1.0))
				var l := local(k, mid.x, mid.z)
				if l.x < 0.0:   # ağza giden patika: çiğnenmiş toprak, karda ezik kar
					var road := (1.0 - smoothstep(2.0, 4.6, absf(l.y) + _rough(mid.x, mid.z) * 0.7)) * smoothstep(-TRENCH, -TRENCH + 14.0, l.x)
					col = col.lerp(Color(0.5, 0.42, 0.31) if mid.x < Lands.SNOW_X else Color(0.8, 0.84, 0.9), road * 0.85)
				st.set_color(col)
				st.set_normal(nrm)
				for v in tri:
					st.add_vertex(v)
					hard.append(v)
	_add(st.commit(), Lands.ground_mat(), hard, body)
	var out := {}
	for j in nv + 1:
		out[j * fine - SIDE * STEP] = [rows[FRONT * SUB][0][j].y, rows[FRONT * SUB][1][j].y]
	return out


static func _edge_y(edge: Dictionary, v: float, side: int) -> float:
	var fine := STEP / SUB
	var a := floorf(v / fine + 0.0001) * fine
	if not edge.has(a) or not edge.has(a + fine):
		for q: float in edge:   # kayan nokta: en yakın anahtar
			if absf(q - a) < 0.01:
				a = q
				break
	var b := a
	for q: float in edge:
		if absf(q - a - fine) < 0.01:
			b = q
			break
	return lerpf(edge[a][side], edge[b][side], clampf((v - a) / fine, 0.0, 1.0)) if edge.has(a) else 0.0


## Kemerin noktaları (halkanın duvar ve tavanı): t 0 solda, 1 sağda.
static func _arch(w: float, h: float, t: float) -> Vector2:
	var a := PI * t
	return Vector2(-cos(a) * w, pow(sin(a), 0.72) * h)


## Dik kaya yüzü: ağız çizgisinde yarmanın tabanından dağın kenarına, kemerin yeri açık.
func _cliff(k: int, edge: Dictionary, body: StaticBody3D) -> void:
	var w := float(LIST[k].yol[0][3])
	var h := float(LIST[k].yol[0][4])
	var fy := mouth(k).y
	var vs: Array = []           # [v, alt, kemerde mi]
	for q: float in edge:
		if absf(q) > w + 0.02:
			vs.append([q, edge[q][0]])
	for i in WALLS + 1:
		var a := _arch(w, h, float(i) / WALLS)
		vs.append([a.x, fy + a.y])
	vs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var hard := PackedVector3Array()
	var d := dir(k)
	var snow := mouth(k).x > Lands.SNOW_X
	for i in vs.size() - 1:
		var v0: float = vs[i][0]
		var v1: float = vs[i + 1][0]
		var lo := [world(k, 0.0, v0, vs[i][1]), world(k, 0.0, v1, vs[i + 1][1])]
		var hi := [world(k, 0.0, v0, _edge_y(edge, v0, 1)), world(k, 0.0, v1, _edge_y(edge, v1, 1))]
		if hi[0].y - lo[0].y < 0.01 and hi[1].y - lo[1].y < 0.01:
			continue
		var n := 5               # dikine bölünür: ortası dışarı taşan kaya çıkıntıları
		for j in n:
			var q: Array[Vector3] = []
			for c: Array in [[0, j], [1, j], [1, j + 1], [0, j + 1]]:
				var u := float(c[1]) / n
				var p: Vector3 = (lo[c[0]] as Vector3).lerp(hi[c[0]], u)
				var bulge := sin(PI * u) * (0.55 + 0.75 * _noise3(p * 0.33)) * minf(((hi[c[0]] as Vector3).y - (lo[c[0]] as Vector3).y) * 0.22, 1.0)
				q.append(p - d * bulge)
			for t: Array in ([[0, 1, 2], [0, 2, 3]] if (i + j) % 2 == 0 else [[0, 1, 3], [1, 2, 3]]):
				var tri: Array[Vector3] = [q[t[0]], q[t[1]], q[t[2]]]
				var nrm := (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
				if nrm.dot(d) > 0.0:
					tri = [tri[0], tri[2], tri[1]]
					nrm = -nrm
				var g := fposmod(sin(i * 12.9 + j * 78.2 + int(t[0]) * 3.1) * 43758.5, 1.0)
				var col := (Color(0.47, 0.43, 0.37) if not snow else Color(0.5, 0.53, 0.58)).darkened(g * 0.22)
				if snow and nrm.y > 0.35:
					col = Color(0.9, 0.93, 0.97)
				st.set_color(col)
				st.set_normal(nrm)
				for v in tri:
					st.add_vertex(v)
					hard.append(v)
	_add(st.commit(), Lands.ground_mat(), hard, body)


## Tünelin içi.
func _tunnel(k: int, body: StaticBody3D) -> void:
	var line: Array = data[k].yol
	var theme: int = LIST[k].tema
	var rings := []
	for i in line.size():
		var c: Vector3 = line[i][0]
		var r := (line[i][1] as Vector3).cross(Vector3.UP)
		var w: float = line[i][2]
		var h: float = line[i][3]
		var rough := smoothstep(0.0, 6.0, i * RINGS)
		var ring := PackedVector3Array()
		for q in WALLS + 1:
			var a := _arch(w, h, float(q) / WALLS)
			var p := c + r * a.x + Vector3.UP * a.y
			var out := (r * a.x / w + Vector3.UP * a.y / h * 0.9)
			var up := smoothstep(0.0, 1.2, a.y)
			ring.append(p + out * (_noise3(p * 0.16) * 0.30 * minf(w, h) + _noise3(p * 0.55 + Vector3.ONE * 9.0) * 0.45) * rough * up)
		for q in range(1, FLOORS):  # sağdan sola zemin
			var v := lerpf(w, -w, float(q) / FLOORS)
			var p := c + r * v
			ring.append(p + Vector3.UP * (_noise3(p * 0.3) * 0.22 * rough + (absf(v) / w) ** 4.0 * 0.12))
		rings.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var hard := PackedVector3Array()
	var m := WALLS + FLOORS
	for i in line.size() - 1:
		var mid := (line[i][0] as Vector3) + Vector3.UP * float(line[i][3]) * 0.45
		for j in m:
			var q: Array[Vector3] = [rings[i][j], rings[i][(j + 1) % m], rings[i + 1][(j + 1) % m], rings[i + 1][j]]
			for t: Array in ([[0, 1, 2], [0, 2, 3]] if (i + j) % 2 == 0 else [[0, 1, 3], [1, 2, 3]]):
				_face(st, k, theme, [q[t[0]], q[t[1]], q[t[2]]], mid, i * RINGS, j >= WALLS, hard)
	var e := line.size() - 1       # dip duvarı
	var back := (line[e][0] as Vector3) + (line[e][1] as Vector3) * 1.4 + Vector3.UP * float(line[e][3]) * 0.4
	for j in m:
		_face(st, k, theme, [rings[e][j], rings[e][(j + 1) % m], back], line[e][0] + Vector3.UP * 2.0, e * RINGS, false, hard)
	var lip := [world(k, 0.0, -float(line[0][2]), mouth(k).y), world(k, 0.0, float(line[0][2]), mouth(k).y)]
	for t: Array in [[lip[0], lip[1], lip[1] + Vector3.DOWN * 0.5], [lip[0], lip[1] + Vector3.DOWN * 0.5, lip[0] + Vector3.DOWN * 0.5]]:
		var tri: Array[Vector3] = [t[0], t[1], t[2]]   # eşik: patikayla zemin arasındaki aralığı kapatır
		_face(st, k, theme, tri, mouth(k) - dir(k) * 5.0, 0.0, true, hard)
	_spikes(st, k, theme, rings, hard)
	var mi := _add(st.commit(), mat(), hard, body)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 260.0
	inner.append(mi)
	_glints(k, theme)


## Tek üçgen: içe bakar, ışığı köşelerine işlenir.
func _face(st: SurfaceTool, k: int, theme: int, tri: Array[Vector3], mid: Vector3, depth: float, ground: bool, hard: PackedVector3Array) -> void:
	var nrm := (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
	var c := (tri[0] + tri[1] + tri[2]) / 3.0
	if nrm.dot(mid - c) < 0.0:
		tri = [tri[0], tri[2], tri[1]]
		nrm = -nrm
	var g := _noise3(c * 0.4) * 0.5 + 0.5
	var col: Color = (FLOOR[theme] if ground or nrm.y > 0.7 else ROCK[theme]).darkened(g * 0.35)
	if theme == 1:   # buzun içindeki süt beyazı damarlar
		col = col.lerp(Color(0.78, 0.9, 0.97), smoothstep(0.5, 0.85, g) * 0.6)
	col.a = 1.0 if theme != 1 else 0.6
	for v in tri:
		var l := light_at(k, v, nrm, depth)
		st.set_color(col)
		st.set_normal(nrm)
		st.set_uv(Vector2(l.r, l.g))
		st.set_uv2(Vector2(l.b, l.a))
		st.add_vertex(v)
		hard.append(v)


## İşlenmiş ışık: rgb lamba ve kristaller, a gün ışığı.
static func light_at(k: int, p: Vector3, n: Vector3, depth: float) -> Color:
	var theme: int = LIST[k].tema
	var b := float(BASE[theme])
	var out := Color(b, b, b * 1.15, 0.0)
	var m := mouth(k) + Vector3.UP * 2.5
	out.a = exp(-depth / 9.0) * (0.45 + 0.4 * maxf(n.dot((m - dir(k) * 6.0 - p).normalized()), 0.0))
	for s: Array in [[data[k].kristal, GLOW[theme], 1.7, 0.6], [data[k].lamba, LAMP, 1.9, -0.1]]:
		for q: Vector3 in s[0]:
			var d := q + Vector3.UP * float(s[3]) - p
			var l := d.length_squared()
			if l > 340.0:
				continue
			var f := float(s[2]) / (1.0 + l * 0.22) * (0.3 + 0.7 * maxf(n.dot(d.normalized()), 0.0)) * (1.0 - l / 340.0)
			out.r += (s[1] as Color).r * f
			out.g += (s[1] as Color).g * f
			out.b += (s[1] as Color).b * f
	return out


## Sarkıtlar, dikitler; buzda yerden tavana sütunlar.
func _spikes(st: SurfaceTool, k: int, theme: int, rings: Array, hard: PackedVector3Array) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 500 + k
	var line: Array = data[k].yol
	var none := PackedVector3Array()
	for i in range(5, line.size() - 2):
		var w: float = line[i][2]
		var h: float = line[i][3]
		for q in (4 if w > 7.0 else 2):
			var j := r.randi_range(4, WALLS - 4)
			var top: Vector3 = (rings[i][j] as Vector3).lerp(rings[i][j + 1], r.randf())
			var size := r.randf_range(0.12, 0.3) * minf(h, 9.0) * (1.25 if theme == 1 else 1.0)
			if top.y - size < (line[i][0] as Vector3).y + 2.6:
				continue
			_cone(st, k, theme, top + Vector3.UP * 0.35, Vector3.DOWN * (size + 0.35), size * r.randf_range(0.1, 0.17) + 0.05, i * RINGS, none, r)
		if w > 7.0 and r.randf() < 0.6 or r.randf() < 0.18:   # dikit: duvar dibinde, yolu kapatmaz
			var side := 1.0 if r.randf() < 0.5 else -1.0
			var p := _wall_spot(line[i], side, r.randf_range(0.2, 0.9 if w < 7.0 else 3.4))
			var near := false
			for g: Vector3 in data[k].kristal:
				near = near or Vector2(g.x - p.x, g.z - p.z).length() < 1.9
			if near or p.distance_to(data[k].sandik) < 3.0:
				continue
			var size := r.randf_range(0.5, 1.9) * (1.3 if w > 9.0 else 0.8)
			_cone(st, k, theme, p - Vector3.UP * 0.3, Vector3.UP * (size + 0.3), size * 0.22 + 0.08, i * RINGS, hard, r)
	for i in range(8, line.size() - 6):    # büyük odalarda birkaç sütun
		if float(line[i][2]) < 9.5 or i % 3 != 0:
			continue
		var p := _wall_spot(line[i], 1.0 if i % 2 == 0 else -1.0, float(line[i][2]) * 0.42)
		if p.distance_to(data[k].sandik) < 4.0:
			continue
		var h: float = float(line[i][3]) * 1.1
		var rad := r.randf_range(0.45, 0.8)
		_cone(st, k, theme, p - Vector3.UP * 0.3, Vector3.UP * h * 0.62, rad, i * RINGS, hard, r, 0.38)
		_cone(st, k, theme, p + Vector3.UP * (h + 0.5), Vector3.DOWN * h * 0.62, rad * 1.15, i * RINGS, none, r, 0.38)


func _cone(st: SurfaceTool, k: int, theme: int, base: Vector3, axis: Vector3, rad: float, depth: float, hard: PackedVector3Array, r: RandomNumberGenerator, tip := 0.0) -> void:
	var n := 6
	var turn := r.randf() * TAU
	var lean := Vector3(r.randf_range(-0.08, 0.08), 0.0, r.randf_range(-0.08, 0.08)) * axis.length()
	var top := base + axis + (lean if tip == 0.0 else Vector3.ZERO)
	for i in n:
		var a := [turn + TAU * i / n, turn + TAU * (i + 1) / n]
		var lo := [base + Vector3(cos(a[0]), 0, sin(a[0])) * rad, base + Vector3(cos(a[1]), 0, sin(a[1])) * rad]
		var c := base + axis * 0.5
		var tris := [[lo[0], lo[1], top]]
		if tip > 0.0:
			var hi := [top + Vector3(cos(a[0]), 0, sin(a[0])) * rad * tip, top + Vector3(cos(a[1]), 0, sin(a[1])) * rad * tip]
			tris = [[lo[0], lo[1], hi[1]], [lo[0], hi[1], hi[0]]]
		for t: Array in tris:
			var tri: Array[Vector3] = [t[0], t[1], t[2]]
			var m := (tri[0] + tri[1] + tri[2]) / 3.0
			_face(st, k, theme, tri, m * 2.0 - c, depth, false, hard)


## Kristal kümesi: her biri altıgen, ucu sivri birkaç çubuk. Orijini zeminde.
static func gem_mesh(seed_: int, count: int, size: float) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for c in count:
		var len_ := size * (1.0 if c == 0 else r.randf_range(0.35, 0.75))
		var rad := len_ * r.randf_range(0.13, 0.18)
		var tilt := Basis(Vector3(cos(c * 2.4), 0, sin(c * 2.4)), 0.12 if c == 0 else r.randf_range(0.4, 0.95))
		var at := tilt * Vector3(0, -0.1, 0)
		for i in 6:
			var a0 := TAU * i / 6.0
			var a1 := TAU * (i + 1) / 6.0
			var p := [Vector3(cos(a0) * rad, 0, sin(a0) * rad), Vector3(cos(a1) * rad, 0, sin(a1) * rad)]
			var hi := [p[0] * 0.92 + Vector3.UP * len_ * 0.74, p[1] * 0.92 + Vector3.UP * len_ * 0.74]
			for t: Array in [[p[0], hi[0], hi[1]], [p[0], hi[1], p[1]], [hi[0], Vector3.UP * len_, hi[1]]]:
				var nrm: Vector3 = ((t[2] as Vector3) - t[0]).cross((t[1] as Vector3) - t[0]).normalized()
				var out: Vector3 = ((t[0] as Vector3) + t[1] + t[2]) / 3.0 * Vector3(1, 0.2, 1)
				var tri: Array = t if nrm.dot(out) > 0.0 else [t[0], t[2], t[1]]
				if nrm.dot(out) < 0.0:
					nrm = -nrm
				st.set_normal(tilt * nrm)
				st.set_color(Color(1, 1, 1).darkened(0.35 * (0.5 - 0.5 * nrm.dot(Vector3(0.4, 0.8, 0.3).normalized()))))
				for v: Vector3 in tri:
					st.add_vertex(at + tilt * v)
	return st.commit()


static func gem_mat(theme: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var g: Color = GLOW[theme]
	m.vertex_color_use_as_albedo = true
	m.albedo_color = g.lerp(Color.WHITE, 0.25)
	m.roughness = 0.12
	m.emission_enabled = true
	m.emission = g
	m.emission_energy_multiplier = 0.95
	m.disable_fog = true
	return m


## Süs: küçük kristaller, lambalar, Damla'nın göleti.
func _glints(k: int, theme: int) -> void:
	var line: Array = data[k].yol
	var r := RandomNumberGenerator.new()
	r.seed = 900 + k
	var small := gem_mesh(40 + k, 4, 0.42)
	small.surface_set_material(0, gem_mat(theme))
	var xfs := []
	for g: Vector3 in data[k].kristal:
		for q in 3:
			var a := r.randf() * TAU
			var p := g + Vector3(cos(a), 0, sin(a)) * r.randf_range(0.5, 1.0)
			xfs.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3.ONE * r.randf_range(0.5, 1.0)), p))
	inner.append(_many(small, xfs))
	var box := BoxMesh.new()
	box.size = Vector3(0.2, 0.3, 0.2)
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(1.0, 0.85, 0.6)
	lm.emission_enabled = true
	lm.emission = LAMP
	lm.emission_energy_multiplier = 2.6
	lm.disable_fog = true
	box.material = lm
	var post := BoxMesh.new()
	post.size = Vector3(0.12, 2.4, 0.12)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.24, 0.16, 0.1)
	post.material = wood
	var a := []
	var b := []
	for p: Vector3 in data[k].lamba:
		a.append(Transform3D(Basis.IDENTITY, p))
		b.append(Transform3D(Basis.IDENTITY, p + Vector3(0.0, -0.95, 0.0)))
		b.append(Transform3D(Basis.from_scale(Vector3(2.4, 0.05, 2.4)), p + Vector3(0, 0.2, 0)))
	inner.append(_many(box, a))
	inner.append(_many(post, b))
	if theme != 1:   # gölet: büyük odanın bir yanında, zemine yayılmış su
		var i := line.size() / 2 - 6 if theme == 0 else line.size() - 14
		for q in line.size():
			if float(line[q][2]) > float(line[i][2]):
				i = q
		var side := _wall_spot(line[i], 1.0, float(line[i][2]) * 0.5)
		var mi := MeshInstance3D.new()
		var disc := PlaneMesh.new()        # köşeleri gölgelendirici keser; ölçek düğümde
		disc.size = Vector2(2.0, 2.0)
		var wm := ShaderMaterial.new()
		wm.shader = preload("res://shaders/magara_su.gdshader")
		wm.set_shader_parameter("renk", Color(0.1, 0.62, 0.6) if theme == 0 else Color(0.5, 0.25, 0.85))
		disc.material = wm
		mi.scale = Vector3(1.0, 1.0, 0.8) * float(line[i][2]) * 0.42
		mi.mesh = disc
		mi.position = side + Vector3.UP * 0.16
		add_child(mi)
		inner.append(mi)
	for n in inner:
		if n is GeometryInstance3D:
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _many(mesh: Mesh, xfs: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.visibility_range_end = 220.0
	add_child(mi)
	return mi


## Patikanın başında tahta tabela, ağzın iki yanında fener.
func _sign(k: int, body: StaticBody3D) -> void:
	var w := float(LIST[k].yol[0][3])
	var c := get_parent() as City
	var p := world(k, -9.0, w - 0.2, 0.0)
	p.y = shape(k, p.x, p.z)
	var yaw := atan2(-dir(k).x, -dir(k).z)
	var wood := Color(0.42, 0.28, 0.17)
	for s: float in [-1.5, 1.5]:
		c._box(p + right(k) * s + Vector3.UP * 0.9, Vector3(0.14, 2.0, 0.14), wood.darkened(0.3), body, yaw, 260.0)
	c._box(p + Vector3.UP * 1.75, Vector3(3.9, 0.75, 0.1), wood, null, yaw, 300.0)
	Marina._label(c, String(LIST[k].ad).replace("i", "İ").to_upper(), p + Vector3.UP * 1.75 - dir(k) * 0.07, yaw, 44, Color(1.0, 0.95, 0.8))
	for s: float in [-1.0, 1.0]:
		var q := world(k, -1.2, s * (w + 0.9), 0.0)
		q.y = shape(k, q.x, q.z)
		c._box(q + Vector3.UP * 1.1, Vector3(0.12, 2.4, 0.12), wood.darkened(0.4), null, yaw, 260.0)
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.24, 0.34, 0.24)
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(1.0, 0.85, 0.6)
		lm.emission_enabled = true
		lm.emission = LAMP
		lm.emission_energy_multiplier = 2.4
		box.material = lm
		mi.mesh = box
		mi.position = q + Vector3.UP * 2.45
		mi.visibility_range_end = 500.0
		add_child(mi)
