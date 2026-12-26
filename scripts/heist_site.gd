class_name HeistSite
extends Node3D
## Soygun yerinin içi: HeistData krokisinden duvar, kapı, raf, vitrin, kasa ve kameraları kurar. Şehirden
## çok uzakta durur; soygun bitince silinir. Bekçilerin yolu (path) ve görüşü (sight) kroki üstünden hesaplanır.

const C := 1.5                 # hücre
const H := 3.6                 # tavan
const BASE := Vector3(-4000.0, 0.0, 3000.0)
const DIR := "res://assets/models/soygun/"
const CAM_SEE := 11.0
const CAM_HALF := 0.5          # kameranın görüş yarı açısı (radyan)
const CAM_SWEEP := 0.85
const BLOCKS_WALK := "#kmPo$aEB"
const BLOCKS_SIGHT := "#kEB"
const SIDES: Array[Vector2i] = [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]

var base := BASE               # krokinin köşesi (PrisonSite adaya kurar)
var walk_stop := BLOCKS_WALK
var sight_stop := BLOCKS_SIGHT
var data: Dictionary
var rows: Array
var size := Vector2i.ZERO
var loot: Array[Dictionary] = []     # {kind, cell, pos, value, load, taken, mal}
var cams: Array[Dictionary] = []     # {pos, yaw, base, phase, bas, cone}
var cams_off := 0.0                  # kaç saniye daha kapalı (INF: hep)
var vault := Vector2i(-1, -1)
var vault_open := false
var vault_front := Vector3.ZERO      # kasa kapısının önü (dünya)
var desk := Vector2i(-1, -1)
var front := Vector3.ZERO            # ön kapının içi (dünya)
var back := Vector3.ZERO             # arka kapının içi
var front_dir := Vector3.FORWARD     # kapıdan içeri bakış
var back_dir := Vector3.FORWARD

var _grid := AStarGrid2D.new()
var _leaf: Node3D
var _door_shape: CollisionShape3D
var _body: StaticBody3D
var _t := 0.0
var _cone_t := 0.0
static var _scenes := {}
static var _glass: StandardMaterial3D
static var _cone_mats := {}


static func spawn(name: String, wall := Color.WHITE, dir := DIR) -> Node3D:
	var key := dir + name
	if not _scenes.has(key):
		_scenes[key] = load(key + ".glb")
	var root: Node3D = (_scenes[key] as PackedScene).instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(k)
			var n := m.resource_name if m else ""
			if n.begins_with("duvar"):
				mi.set_surface_override_material(k, HumanModel.mat(wall))
			elif n.begins_with("isik"):
				mi.set_surface_override_material(k, BuildingKit.light_material())
			elif n.begins_with("cam"):
				if _glass == null:
					_glass = StandardMaterial3D.new()
					_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					_glass.albedo_color = Color(0.7, 0.85, 0.95, 0.16)
					_glass.roughness = 0.1
				mi.set_surface_override_material(k, _glass)
	return root


func build(i: int) -> void:
	data = HeistData.TARGETS[i]
	rows = data.kroki
	size = Vector2i((rows[0] as String).length(), rows.size())
	position = base
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_body = StaticBody3D.new()
	add_child(_body)
	_grid.region = Rect2i(Vector2i.ZERO, size)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for y in size.y:
		for x in size.x:
			var c := Vector2i(x, y)
			if walk_stop.contains(at(c)) or at(c) == "V":
				_grid.set_point_solid(c)
	_floors()
	_walls()
	for y in size.y:
		for x in size.x:
			_furnish(Vector2i(x, y))
	for k: Array in data.kamera:
		_camera(k[0], k[1])


# ---------------------------------------------------------------- kroki

func at(c: Vector2i) -> String:
	if c.x < 0 or c.y < 0 or c.x >= size.x or c.y >= size.y:
		return "#"
	return (rows[c.y] as String)[c.x]


func local_of(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * C, 0.0, (c.y + 0.5) * C)


func center(c: Vector2i) -> Vector3:
	return base + local_of(c)


func cell_of(p: Vector3) -> Vector2i:
	var q := p - base
	return Vector2i(floori(q.x / C), floori(q.z / C))


func holds(p: Vector3) -> bool:
	return Rect2i(Vector2i.ZERO, size).has_point(cell_of(p)) and p.y > base.y - 3.0


## a ile b arasında duvar, raf ya da kapalı kasa kapısı var mı? (bankoların üstünden görülür)
func sight(a: Vector3, b: Vector3) -> bool:
	var d := Vector2(b.x - a.x, b.z - a.z).length()
	return reach(a, b - a, d) >= d - 0.01


## p'den dir yönünde, görüşü kesen ilk şeye kadar uzaklık (en çok far).
func reach(p: Vector3, dir: Vector3, far: float) -> float:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var s := 0.0
	while s < far:
		s = minf(s + 0.25, far)
		var ch := at(cell_of(p + d * s))
		if sight_stop.contains(ch) or (ch == "V" and not vault_open):
			return maxf(s - 0.25, 0.0)
	return far


func _free_near(c: Vector2i) -> Vector2i:
	c = c.clamp(Vector2i.ZERO, size - Vector2i.ONE)
	if not _grid.is_point_solid(c):
		return c
	for r in range(1, 5):
		var best := Vector2i(-1, -1)
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var q := c + Vector2i(x, y)
				if Rect2i(Vector2i.ZERO, size).has_point(q) and not _grid.is_point_solid(q) and (best.x < 0 or (q - c).length_squared() < (best - c).length_squared()):
					best = q
		if best.x >= 0:
			return best
	return c


## Yürünebilir hücrelerin ortalarından geçen yol (dünya noktaları). Yol yoksa boş.
func path(a: Vector3, b: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for c: Vector2i in _grid.get_id_path(_free_near(cell_of(a)), _free_near(cell_of(b))):
		out.append(center(c))
	return out


# ---------------------------------------------------------------- yapı

func _shape(at_pos: Vector3, sz: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = sz
	cs.shape = b
	cs.position = at_pos
	_body.add_child(cs)
	return cs


func _box(pos: Vector3, sz: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = HumanModel.mat(col)
	mi.mesh = bm
	mi.position = pos
	add_child(mi)
	return mi


## Zemin ve tavan 6 x 6 hücrelik parçalar: web çiziminde bir yüzeye düşen ışık sayısı sınırlıdır.
func _floors() -> void:
	var full := Vector3(size.x * C, 0.4, size.y * C)
	_shape(Vector3(full.x * 0.5, -0.2, full.z * 0.5), full)
	_shape(Vector3(full.x * 0.5, H + 0.2, full.z * 0.5), full)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.6
	var tiles: Array = data.zemin
	for by in range(0, size.y, 6):
		for bx in range(0, size.x, 6):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for y in range(by, mini(by + 6, size.y)):
				for x in range(bx, mini(bx + 6, size.x)):
					_quad(st, x, y, 0.0, tiles[(x + y) % 2], true)
					_quad(st, x, y, H, Color(0.86, 0.86, 0.84), false)
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			var c := _lit_cell(Vector2i(mini(bx + 3, size.x - 2), mini(by + 3, size.y - 2)))
			if c.x < 0:
				continue
			var p := local_of(c)
			var panel := _box(p + Vector3(0, H - 0.03, 0), Vector3(1.3, 0.06, 0.5), Color.WHITE)
			panel.material_override = BuildingKit.light_material()
			panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var l := OmniLight3D.new()
			l.position = p + Vector3(0, H - 0.7, 0)
			l.omni_range = 9.5
			l.omni_attenuation = 0.9
			l.light_energy = 1.15
			l.light_color = Color(1.0, 0.95, 0.86)
			add_child(l)


## Lambanın konacağı, duvar olmayan en yakın hücre.
func _lit_cell(c: Vector2i) -> Vector2i:
	for d: Vector2i in [Vector2i.ZERO, Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-2, 0), Vector2i(0, -2)]:
		if not "#kEBVD".contains(at(c + d)):
			return c + d
	return Vector2i(-1, -1)


func _quad(st: SurfaceTool, x: int, y: int, h: float, col: Color, up: bool) -> void:
	var a := Vector3(x * C, h, y * C)
	var q := [a, a + Vector3(C, 0, 0), a + Vector3(C, 0, C), a + Vector3(0, 0, C)]
	for k: int in ([0, 1, 2, 0, 2, 3] if up else [0, 2, 1, 0, 3, 2]):
		st.set_normal(Vector3.UP if up else Vector3.DOWN)
		st.set_color(col)
		st.add_vertex(q[k])


## Duvar hücrelerini uzun kutularda birleştirir; hiçbir odaya bakmayanlar çizilmez.
func _walls() -> void:
	var todo := {}
	for y in size.y:
		for x in size.x:
			var c := Vector2i(x, y)
			if at(c) != "#":
				continue
			for d in 9:
				if at(c + Vector2i(d % 3 - 1, d / 3 - 1)) != "#":
					todo[c] = true
					break
	for y in size.y:
		for x in size.x:
			var c := Vector2i(x, y)
			if not todo.has(c):
				continue
			var nx := 1
			while todo.has(c + Vector2i(nx, 0)) and nx < 10:
				nx += 1
			var ny := 1
			while todo.has(c + Vector2i(0, ny)) and ny < 10:
				ny += 1
			var n := Vector2i(nx, 1) if nx >= ny else Vector2i(1, ny)
			for j in n.y:
				for i in n.x:
					todo.erase(c + Vector2i(i, j))
			var sz := Vector3(n.x * C, H, n.y * C)
			var mid := Vector3((c.x + n.x * 0.5) * C, H * 0.5, (c.y + n.y * 0.5) * C)
			_shape(mid, sz)
			_box(mid, sz, data.duvar)
			_box(Vector3(mid.x, 0.5, mid.z), Vector3(sz.x + 0.04, 1.0, sz.z + 0.04), data.bant)


## Kapının iki yanı x boyunca mı duvar? (true: kapıdan z yönünde geçilir)
func _along_x(c: Vector2i) -> bool:
	return "#EV".contains(at(c + Vector2i(1, 0))) or "#EV".contains(at(c + Vector2i(-1, 0)))


func _furnish(c: Vector2i) -> void:
	var ch := at(c)
	var p := local_of(c)
	match ch:
		"D":
			var ax := _along_x(c)
			var lintel := Vector3(C, H - 2.5, C)
			_box(p + Vector3(0, 2.5 + lintel.y * 0.5, 0), lintel, data.duvar)
			_shape(p + Vector3(0, 2.5 + lintel.y * 0.5, 0), lintel)
			for s: float in [-1.0, 1.0]:
				var off := Vector3(s * (C * 0.5 - 0.05), 1.25, 0) if ax else Vector3(0, 1.25, s * (C * 0.5 - 0.05))
				_box(p + off, Vector3(0.1, 2.5, C + 0.06) if ax else Vector3(C + 0.06, 2.5, 0.1), (data.bant as Color).darkened(0.2))
		"E", "B":
			_outer_door(c, ch)
		"V":
			_vault_door(c)
		"m":
			_prop("banko", p, 1.07, (data.duvar as Color).lightened(0.2), 0.0)
		"k":
			_prop(data.k, p, H if data.k == "sutun" else 2.7, Color.WHITE, 0.0)
		"P":
			desk = c
			_prop("masa", p, 1.2, Color.WHITE, _face_open(c))
		"o", "$", "a":
			var kind: String = {"o": data.o, "$": "para", "a": "altin"}[ch]
			var n := _prop(kind, p, 1.15 if ch == "o" else 0.8, Color.WHITE, _face_open(c))
			loot.append({"kind": ch, "cell": c, "pos": center(c), "value": int(data.deger[ch]), "load": float(data.yuk[ch]), "taken": false,
				"mal": n.find_child("mal", true, false)})


func _prop(kind: String, p: Vector3, height: float, wall: Color, yaw: float) -> Node3D:
	var n := spawn(kind, wall)
	n.position = p
	n.rotation.y = yaw
	add_child(n)
	var full := kind in ["raf", "banko"]
	var cs := _shape(p + Vector3(0, height * 0.5, 0), Vector3(C, height, C) if full else Vector3(1.24, height, 1.24 if kind == "sutun" else 0.9))
	cs.rotation.y = yaw
	return n


## Boş tarafa bakacak dönüş (model +Z'ye bakar).
func _face_open(c: Vector2i) -> float:
	for d in SIDES:
		if at(c + d) == "." and at(c - d) == "#":
			return atan2(float(d.x), float(d.y))
	for d in SIDES:
		if at(c + d) == ".":
			return atan2(float(d.x), float(d.y))
	return 0.0


func _inward(c: Vector2i) -> Vector2i:
	for d in SIDES:
		if at(c + d) == ".":
			return d
	return Vector2i(0, -1)


func _outer_door(c: Vector2i, ch: String) -> void:
	var d := _inward(c)
	var dir := Vector3(d.x, 0, d.y)
	var p := local_of(c)
	_shape(p + Vector3(0, H * 0.5, 0), Vector3(C, H, C))
	_box(p + Vector3(0, H * 0.5, 0), Vector3(C, H, C), data.duvar)
	var side := Vector3(-dir.z, 0, dir.x)
	var face := p + dir * (C * 0.5 + 0.02)
	var sz := side.abs() * 1.3 + dir.abs() * 0.08 + Vector3.UP * 2.3
	_box(face + Vector3(0, 1.15, 0), sz, Color(0.35, 0.18, 0.1) if ch == "E" else Color(0.32, 0.35, 0.38))
	_box(face + dir * 0.06 + side * 0.45 + Vector3(0, 1.05, 0), Vector3(0.08, 0.16, 0.08), Color(0.85, 0.68, 0.3))
	var lb := Label3D.new()
	lb.text = "ÇIKIŞ"
	lb.font_size = 48
	lb.pixel_size = 0.005
	lb.modulate = Color(0.35, 1.0, 0.5)
	lb.outline_size = 10
	lb.position = face + dir * 0.05 + Vector3(0, 2.6, 0)
	lb.rotation.y = atan2(dir.x, dir.z)
	add_child(lb)
	var spot := center(c) + dir * (C * 1.05)
	if ch == "E":
		front = spot if front == Vector3.ZERO else (front + spot) * 0.5
		front_dir = dir
	else:
		back = spot
		back_dir = dir


func _vault_door(c: Vector2i) -> void:
	vault = c
	var ax := _along_x(c)
	# kapının dış yüzü: ön kapıdan (kasa kapalıyken) yürünerek ulaşılan taraf
	var d := Vector2i(0, 1) if ax else Vector2i(1, 0)
	var from := Vector2i(-1, -1)
	for y in size.y:
		for x in size.x:
			if at(Vector2i(x, y)) == "E":
				from = Vector2i(x, y) + _inward(Vector2i(x, y))
	if _grid.get_id_path(from, c + d).is_empty():
		d = -d
	var dir := Vector3(d.x, 0, d.y)
	var n := spawn("kasa_kapisi")
	n.position = local_of(c)
	n.rotation.y = atan2(dir.x, dir.z)
	add_child(n)
	_leaf = n.find_child("kanat", true, false) as Node3D
	_door_shape = _shape(local_of(c) + Vector3(0, 1.4, 0), Vector3(C, 2.8, 0.5) if ax else Vector3(0.5, 2.8, C))
	var top := Vector3(C, H - 2.88, C)
	_box(local_of(c) + Vector3(0, 2.88 + top.y * 0.5, 0), top, data.duvar)
	_shape(local_of(c) + Vector3(0, 2.88 + top.y * 0.5, 0), top)
	vault_front = center(c) + dir * (C * 0.95)


## Bekçiyi içeri koyar (bekçi konumu dünya ölçüsündedir).
func add_guard(g: Node3D) -> void:
	g.position -= base
	add_child(g)
	g.reset_physics_interpolation()


func open_vault() -> void:
	if vault_open:
		return
	vault_open = true
	_grid.set_point_solid(vault, false)
	_door_shape.set_deferred("disabled", true)
	Sfx.play("vault", center(vault) + Vector3.UP, 2.0, 1.0, 12.0)
	create_tween().tween_property(_leaf, "rotation:y", -1.75, 1.4).set_trans(Tween.TRANS_SINE)


func take(k: int) -> void:
	loot[k].taken = true
	if loot[k].mal:
		(loot[k].mal as Node3D).visible = false


# ---------------------------------------------------------------- kameralar

func _camera(c: Vector2i, dir: Vector2) -> void:
	var n := spawn("kamera")
	n.position = local_of(c) + Vector3(0, H - 0.3, 0)
	n.scale = Vector3.ONE * 1.5
	add_child(n)
	_box(n.position + Vector3(0, 0.17, 0), Vector3(0.12, 0.3, 0.12), Color(0.2, 0.2, 0.22))
	var yaw := atan2(dir.x, dir.y)
	var cone := MeshInstance3D.new()
	cone.mesh = ImmediateMesh.new()
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cone)
	cams.append({"pos": center(c) + Vector3(0, H - 0.6, 0), "yaw": yaw, "base": yaw, "phase": cams.size() * 1.7, "bas": n.find_child("bas", true, false), "cone": cone})


func cams_on() -> bool:
	return cams_off <= 0.0


## Kamera p noktasını görüyor mu?
func cam_sees(k: int, p: Vector3) -> bool:
	if not cams_on():
		return false
	var c: Dictionary = cams[k]
	var to := p - (c.pos as Vector3)
	var flat := Vector2(to.x, to.z)
	if flat.length() > CAM_SEE or absf(wrapf(atan2(flat.x, flat.y) - float(c.yaw), -PI, PI)) > CAM_HALF:
		return false
	return sight(c.pos, p)


func _physics_process(delta: float) -> void:
	_t += delta
	if cams_off > 0.0:
		cams_off -= delta
	_cone_t -= delta
	var redraw := _cone_t <= 0.0
	if redraw:
		_cone_t = 0.1
	var on := cams_on()
	for c in cams:
		if on:
			c.yaw = float(c.base) + sin(_t * 0.75 + float(c.phase)) * CAM_SWEEP
		(c.bas as Node3D).rotation = Vector3(0.38 if on else 0.9, float(c.yaw), 0.0)
		(c.cone as Node3D).visible = on
		if redraw and on:
			draw_cone(c.cone, c.pos, c.yaw, CAM_SEE, CAM_HALF, Color(1.0, 0.75, 0.2, 0.2))


## Görüş alanını zeminde yelpaze olarak çizer (duvarlarda kesilir). from: dünya, yaw: +Z'den ölçülür.
func draw_cone(mi: MeshInstance3D, from: Vector3, yaw: float, far: float, half: float, col: Color) -> void:
	var im := mi.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, cone_mat(col))
	var o := Vector3(from.x - base.x, 0.06, from.z - base.z)
	var prev := Vector3.INF
	for k in 13:
		var a := yaw - half + half * 2.0 * k / 12.0
		var d := Vector3(sin(a), 0.0, cos(a))
		var q := o + d * reach(Vector3(from.x, 0.0, from.z), d, far)
		if prev != Vector3.INF:
			im.surface_add_vertex(o)
			im.surface_add_vertex(prev)
			im.surface_add_vertex(q)
		prev = q
	im.surface_end()


static func cone_mat(col: Color) -> StandardMaterial3D:
	var key := col.to_html()
	if not _cone_mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = col
		_cone_mats[key] = m
	return _cone_mats[key]
