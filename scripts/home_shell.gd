class_name HomeShell
extends Node3D
## Evin duvarları, zemini, bahçesi ve tavan lambaları. Çatı yoktur; kameranın önünü kapatan duvarlar
## kesilip alçak çizilir (cut_for). Kapılar ve pencereler HomeGrid'deki kenarlardan kurulur.

const H := 2.5
const LOW := 0.22
const T := 0.07                       # duvarın bir yüzünün kalınlığı
const OUTSIDE := Color(0.86, 0.8, 0.7)
const BATH_WALL := Color(0.72, 0.86, 0.9)
const BATH_FLOOR := ["", "karo", Color(0.62, 0.74, 0.78)]

var _runs: Array = []                 # {tall, low, n: Vector3, a: oda, b: oda}
var _lamps: Array[OmniLight3D] = []
var _last_dir := Vector3.INF
static var _mats := {}


func build(grid: HomeGrid, wall_i: int, floor_i: int) -> void:
	for c in get_children():
		c.queue_free()
	_runs.clear()
	_lamps.clear()
	_last_dir = Vector3.INF
	_garden(grid)
	for id: int in grid.rooms:
		var r: Rect2i = LifeData.ROOMS[id].r
		var f: Array = BATH_FLOOR if id == LifeData.BATH else LifeData.FLOORS[floor_i]
		var sz := Vector3(r.size.x * HomeGrid.C, 0.1, r.size.y * HomeGrid.C)
		var mid := Vector3((r.position.x + r.size.x * 0.5) * HomeGrid.C, 0.0, (r.position.y + r.size.y * 0.5) * HomeGrid.C)
		_box(self, mid + Vector3(0, -0.05, 0), sz, floor_mat(f[1], f[2]))
		var l := OmniLight3D.new()
		l.position = mid + Vector3(0, 2.3, 0)
		l.omni_range = maxf(sz.x, sz.z) * 0.75 + 1.5
		l.omni_attenuation = 0.8
		l.light_color = Color(1.0, 0.9, 0.74)
		l.visible = false
		add_child(l)
		_lamps.append(l)
	_walls(grid, LifeData.WALLS[wall_i][1])


func lights(energy: float) -> void:
	for l in _lamps:
		l.visible = energy > 0.02
		l.light_energy = energy


## Kameranın baktığı yöne göre önde kalan duvarları alçaltır. fwd: kameranın yatay bakış yönü.
func cut_for(fwd: Vector3) -> void:
	if _last_dir != Vector3.INF and fwd.angle_to(_last_dir) < 0.03:
		return
	_last_dir = fwd
	for r: Dictionary in _runs:
		var k := fwd.dot(r.n)
		var far: int = r.b if k > 0.0 else r.a  # duvarın arkasında kalan oda
		var cut := far != 0 and absf(k) > 0.2
		(r.tall as Node3D).visible = not cut
		(r.low as Node3D).visible = cut


# ---------------------------------------------------------------- duvar

func _walls(grid: HomeGrid, paint: Color) -> void:
	var done := {}
	for src: Dictionary in [grid.walls, grid.doors]:
		for e: Vector3i in src:
			if done.has(e):
				continue
			var step := Vector3i(0, 1, 0) if e.z == 1 else Vector3i(1, 0, 0)
			var kind := _kind(grid, e)
			var ab := grid.sides(e)
			var a := e
			while _kind(grid, a - step) == kind and grid.sides(a - step) == ab:
				a -= step
			var n := 0
			var q := a
			while _kind(grid, q) == kind and grid.sides(q) == ab:
				done[q] = true
				q += step
				n += 1
			_run(a, n, kind, ab, paint)


static func _kind(grid: HomeGrid, e: Vector3i) -> String:
	if grid.doors.has(e):
		return "kapi%d" % int(grid.doors[e])
	return String(grid.walls.get(e, ""))


func _run(a: Vector3i, n: int, kind: String, ab: Vector2i, paint: Color) -> void:
	var vertical := a.z == 1
	var ln := n * HomeGrid.C
	var root := Node3D.new()
	root.position = Vector3(a.x * HomeGrid.C, 0.0, a.y * HomeGrid.C) + (Vector3(0, 0, ln * 0.5) if vertical else Vector3(ln * 0.5, 0, 0))
	if vertical:
		root.rotation.y = -PI * 0.5  # yerel x duvar boyunca, yerel -z: dünya +x... yüzler aşağıda sides'a göre
	add_child(root)
	var tall := Node3D.new()
	var low := Node3D.new()
	root.add_child(tall)
	root.add_child(low)
	# yerel +z: yatayda (x, z) tarafı (b); dikeyde dünya -x tarafı (a)
	var plus: int = ab.x if vertical else ab.y
	var minus: int = ab.y if vertical else ab.x
	var mp := _wall_mat(plus, paint)
	var mm := _wall_mat(minus, paint)
	if kind.begins_with("kapi"):
		_slab(tall, ln, 2.1, H, mp, mm, 0.0)
		for s: float in [-1.0, 1.0]:
			_box(tall, Vector3(s * (ln * 0.5 - 0.03), 1.05, 0), Vector3(0.06, 2.1, 0.2), mat(Color(0.95, 0.95, 0.93)))
		if kind == "kapi0":  # sokak kapısı: içeri doğru açık duran kanat
			var leaf := Node3D.new()
			leaf.position = Vector3(ln * 0.5 - 0.05, 0, 0)
			leaf.rotation.y = -1.25
			tall.add_child(leaf)
			_box(leaf, Vector3(-0.45, 1.02, 0), Vector3(0.9, 2.04, 0.05), mat(Color(0.55, 0.2, 0.15)))
			_box(leaf, Vector3(-0.8, 1.0, 0.05), Vector3(0.05, 0.12, 0.05), mat(Color(0.85, 0.75, 0.4)))
	elif kind == "pencere":
		_slab(tall, ln, 0.0, 0.85, mp, mm, 0.0)
		_slab(tall, ln, 2.0, H, mp, mm, 0.0)
		var white := mat(Color(0.96, 0.96, 0.95))
		_box(tall, Vector3(0, 0.87, 0), Vector3(ln, 0.05, 0.24), white)
		_box(tall, Vector3(0, 1.98, 0), Vector3(ln, 0.05, 0.18), white)
		var parts := maxi(1, roundi(ln / 0.8))
		for k in parts + 1:
			_box(tall, Vector3(-ln * 0.5 + ln * k / parts, 1.42, 0), Vector3(0.05, 1.1, 0.12), white)
		_box(tall, Vector3(0, 1.42, 0), Vector3(ln, 1.1, 0.02), _glass())
		_slab(low, ln, 0.0, LOW, mp, mm, 0.0)
	else:
		_slab(tall, ln, 0.0, H, mp, mm, T)
		_slab(low, ln, 0.0, LOW, mp, mm, T)
	low.visible = false
	# a -> b yönü (kare koordinatı artan)
	_runs.append({"tall": tall, "low": low, "n": Vector3.RIGHT if vertical else Vector3.BACK, "a": ab.x, "b": ab.y})


## Duvar parçası: iki yüzü ayrı boyalı iki ince levha ve beyaz üst kenar.
func _slab(parent: Node3D, ln: float, y0: float, y1: float, mp: Material, mm: Material, grow: float) -> void:
	var h := y1 - y0
	_box(parent, Vector3(0, y0 + h * 0.5, T * 0.5), Vector3(ln + grow * 2.0, h, T), mp)
	_box(parent, Vector3(0, y0 + h * 0.5, -T * 0.5), Vector3(ln + grow * 2.0, h, T), mm)
	if y1 == H or y1 == LOW:
		_box(parent, Vector3(0, y1 + 0.01, 0), Vector3(ln + grow * 2.0, 0.02, T * 2.0), mat(Color(0.3, 0.3, 0.33)))


func _wall_mat(room: int, paint: Color) -> Material:
	if room == 0:
		return mat(OUTSIDE)
	return mat(BATH_WALL) if room == LifeData.BATH else mat(paint)


# ---------------------------------------------------------------- bahçe

func _garden(grid: HomeGrid) -> void:
	_box(self, Vector3(4, -0.11, 1), Vector3(160, 0.1, 160), mat(Color(0.33, 0.52, 0.26)))
	var door: Array = LifeData.DOORS[0]
	var dx := (float(door[2]) + 1.0) * HomeGrid.C
	var z0 := float(door[1]) * HomeGrid.C
	for k in 8:  # sokak kapısından bahçe kapısına taş yol
		_box(self, Vector3(dx + (0.06 if k % 2 else -0.06), -0.045, z0 + 0.4 + k * 0.58), Vector3(1.1, 0.05, 0.46), mat(Color(0.68, 0.66, 0.62)))
	var fz := float(HomeGrid.AREA.end.y) * HomeGrid.C - 0.3
	if BuildingKit.available():
		var x0 := HomeGrid.AREA.position.x * HomeGrid.C
		var x1 := HomeGrid.AREA.end.x * HomeGrid.C
		var zb := HomeGrid.AREA.position.y * HomeGrid.C
		var n := roundi((x1 - x0) / 4.0)
		for k in n:
			var x := x0 + (x1 - x0) * (k + 0.5) / n
			var sx := (x1 - x0) / n / 4.0
			_fence(Vector3(x, 0, zb), 0.0, sx)
			if absf(x - dx) > 2.2:
				_fence(Vector3(x, 0, fz), 0.0, sx)
		var m := roundi((fz - zb) / 4.0)
		for k in m:
			var z := zb + (fz - zb) * (k + 0.5) / m
			_fence(Vector3(x0, 0, z), PI * 0.5, (fz - zb) / m / 4.0)
			_fence(Vector3(x1, 0, z), PI * 0.5, (fz - zb) / m / 4.0)
	# posta kutusu
	_box(self, Vector3(dx + 1.3, 0.45, fz - 0.6), Vector3(0.08, 1.0, 0.08), mat(Color(0.5, 0.36, 0.22)))
	_box(self, Vector3(dx + 1.3, 1.05, fz - 0.6), Vector3(0.3, 0.26, 0.46), mat(Color(0.8, 0.2, 0.16)))
	# çiçek tarhları
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for k in 26:
		var p := Vector3(rng.randf_range(-6.5, 14.0), 0.0, rng.randf_range(z0 + 1.2, fz - 1.0))
		if absf(p.x - dx) < 1.6:
			continue
		var col: Color = [Color(0.92, 0.35, 0.4), Color(0.98, 0.82, 0.3), Color(0.95, 0.95, 0.95), Color(0.7, 0.45, 0.85)][rng.randi() % 4]
		_box(self, p + Vector3(0, 0.08, 0), Vector3(0.05, 0.22, 0.05), mat(Color(0.2, 0.42, 0.18)))
		_box(self, p + Vector3(0, 0.22, 0), Vector3(0.15, 0.1, 0.15), mat(col))


func _fence(p: Vector3, yaw: float, sx: float) -> void:
	var f := BuildingKit.spawn("cit_ahsap")
	f.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(sx, 1, 1)), p)
	add_child(f)


# ---------------------------------------------------------------- malzeme

static func _box(parent: Node3D, pos: Vector3, size: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = m
	mi.mesh = b
	mi.position = pos
	parent.add_child(mi)
	return mi


static func mat(c: Color) -> StandardMaterial3D:
	return HumanModel.mat(c)


static func steam() -> StandardMaterial3D:
	if not _mats.has("buhar"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.95, 0.98, 1.0, 0.82)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mats["buhar"] = m
	return _mats["buhar"]


static func _glass() -> StandardMaterial3D:
	if not _mats.has("cam"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.65, 0.85, 0.95, 0.25)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.1
		_mats["cam"] = m
	return _mats["cam"]


## Zemin döşemesi: küçük üretilmiş doku, dünya konumuna göre döşenir.
static func floor_mat(kind: String, c: Color) -> StandardMaterial3D:
	var key := kind + c.to_html()
	if _mats.has(key):
		return _mats[key]
	var n := 64
	var img := Image.create(n, n, true, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tone := []
	for k in 16:
		tone.append(rng.randf_range(-0.07, 0.07))
	for y in n:
		for x in n:
			var q := c
			match kind:
				"parke":  # 4 sıra tahta, ekleri kaydırmalı
					var row := y / 16
					var xx := (x + row * 23) % n
					q = c.lightened(float(tone[row * 4 + xx / 32])) if float(tone[row * 4 + xx / 32]) > 0.0 else c.darkened(-float(tone[row * 4 + xx / 32]))
					if y % 16 == 0 or xx % 32 == 0:
						q = c.darkened(0.28)
				"karo":
					if x % 32 == 0 or y % 32 == 0:
						q = c.darkened(0.22)
				"dama":
					q = c if (x / 32 + y / 32) % 2 == 0 else Color(0.25, 0.27, 0.3)
				_:
					q = c.darkened(rng.randf_range(0.0, 0.1))
			img.set_pixel(x, y, q)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * (0.8 if kind != "karo" else 1.0)
	m.roughness = 0.65
	_mats[key] = m
	return m
