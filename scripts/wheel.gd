class_name FerrisWheel
extends Node3D
## Mercan'ın dönme dolabı: hep döner; E ile binilir, tam bir tur atınca (ya da yeniden E) inilir.

const COLOR := Color(1.0, 0.45, 0.75)
const AXLE := 17.0
const R := 13.6
const CABINS := 12
const SPEED := TAU / 64.0       # tam tur 64 sn
const FARE := 20
const COLS := [Color(0.9, 0.2, 0.2), Color(0.95, 0.7, 0.1), Color(0.2, 0.55, 0.85), Color(0.3, 0.7, 0.4), Color(0.95, 0.95, 0.92), Color(0.6, 0.3, 0.7)]
const BULBS := [Color(1.0, 0.85, 0.4), Color(1.0, 0.4, 0.6), Color(0.4, 0.8, 1.0)]

var game: Game
var poyraz: Poyraz
var marker: WorldMarker
var prompt := ""
var riding := false
var cabin := 0
var turned := 0.0
var _ang := 0.0
var _rot: Node3D
var _cabs: Array[Node3D] = []


func _ready() -> void:
	position = Lands.WHEEL
	_rot = Node3D.new()
	_rot.position.y = AXLE
	add_child(_rot)
	_build()
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 6.0
	marker.radius = 0.8
	marker.label_size = 0.016
	marker.label = "DÖNME DOLAP"
	marker.position = Vector3(-6.0, 0.06, 0.0)
	add_child(marker)
	_place()


func _mesh(parent: Node3D, m: Mesh, xf: Transform3D, col: Color, glow := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.5
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = glow
	mi.mesh = m
	mi.material_override = mat
	mi.transform = xf
	mi.visibility_range_end = 900.0
	parent.add_child(mi)


func _box(parent: Node3D, size: Vector3, p: Vector3, col: Color, b := Basis.IDENTITY, glow := 0.0) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	_mesh(parent, bm, Transform3D(b, p), col, glow)


func _build() -> void:
	var white := Color(0.94, 0.95, 0.97)
	for s: float in [-1.0, 1.0]:
		for rad: float in [R, R * 0.55]:
			var tm := TorusMesh.new()
			tm.inner_radius = rad - 0.16
			tm.outer_radius = rad + 0.16
			tm.rings = 48
			tm.ring_segments = 8
			_mesh(_rot, tm, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(s * 1.25, 0, 0)), white if rad == R else COLOR.lightened(0.2))
		for k in CABINS:
			var a := TAU * k / CABINS
			_box(_rot, Vector3(0.14, R, 0.14), Vector3(s * 1.25, cos(a) * R * 0.5, sin(a) * R * 0.5), white, Basis(Vector3.RIGHT, a))
	for k in CABINS * 3:  # çember ampulleri
		var a := TAU * k / (CABINS * 3.0)
		_box(_rot, Vector3(2.75, 0.22, 0.22), Vector3(0, cos(a) * R, sin(a) * R), BULBS[k % 3], Basis(Vector3.RIGHT, a), 1.4)
	var hub := CylinderMesh.new()
	hub.top_radius = 1.1
	hub.bottom_radius = 1.1
	hub.height = 4.4
	_mesh(_rot, hub, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO), COLOR)
	for k in CABINS:
		var c := Node3D.new()
		add_child(c)
		_cabs.append(c)
		var col: Color = COLS[k % COLS.size()]
		_box(c, Vector3(1.9, 0.1, 1.9), Vector3(0, -2.2, 0), col.darkened(0.3))
		for s: float in [-1.0, 1.0]:
			_box(c, Vector3(1.9, 0.75, 0.08), Vector3(0, -1.8, s * 0.94), col)
			_box(c, Vector3(0.08, 0.75, 1.9), Vector3(s * 0.94, -1.8, 0), col)
			_box(c, Vector3(0.07, 2.1, 0.07), Vector3(s * 0.9, -1.1, s * 0.9), white)
			_box(c, Vector3(0.07, 2.1, 0.07), Vector3(s * 0.9, -1.1, -s * 0.9), white)
		_box(c, Vector3(0.5, 0.4, 1.6), Vector3(0.66, -1.95, 0), col.lightened(0.4))
		var pm := PrismMesh.new()
		pm.size = Vector3(2.3, 0.6, 2.3)
		_mesh(c, pm, Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 0)), col.lightened(0.15))


func _cab_pos(k: int) -> Vector3:
	var a := _ang + TAU * k / CABINS
	return Vector3(0.0, AXLE + cos(a) * R, sin(a) * R)


func _place() -> void:
	_rot.rotation.x = _ang
	for k in CABINS:
		_cabs[k].position = _cab_pos(k)


func lowest() -> int:
	var best := 0
	for k in CABINS:
		if _cab_pos(k).y < _cab_pos(best).y:
			best = k
	return best


func seat_at() -> Vector3:
	return global_position + _cab_pos(cabin) + Vector3(0.45, -2.15, 0)


func _physics_process(delta: float) -> void:
	prompt = ""
	_ang = fposmod(_ang + SPEED * delta, TAU)
	_place()
	if riding:
		if not is_instance_valid(poyraz.held) or game.game_state != "play":
			riding = false
			poyraz.release(marker.global_position)
			return
		turned += SPEED * delta
		poyraz.seat(seat_at(), Vector3.LEFT, delta)
		prompt = "E: Dolaptan in"
		if turned >= TAU * 0.985 or (turned > 0.02 and poyraz.pressed()):
			_leave()
		return
	if game.wanted.stars > 0 or poyraz.on_foot_near(marker.global_position, 3.4) == null:
		return
	prompt = "E: Dönme dolaba bin (%s)" % Economy.fmt(FARE)
	if poyraz.pressed() and poyraz.pay(FARE):
		board()


func board() -> void:
	riding = true
	turned = 0.0
	cabin = lowest()
	poyraz.hold(game.walker)
	poyraz.seat(seat_at(), Vector3.LEFT, 1.0)
	poyraz.held.reset_physics_interpolation()
	game.stats["dolap"] = int(game.stats.get("dolap", 0)) + 1
	game.hud.show_message("Yukarıdan bütün Mercan görünüyor. İnmek için E.")


func _leave() -> void:
	var long_ride := turned >= TAU * 0.5
	riding = false
	poyraz.release(marker.global_position + Vector3(0, 0.1, 0))
	if long_ride:
		game.life.fun(30.0)
		game.life.add_buff("Dönme dolap keyfi", 8.0, 5.0)
		game.hud.show_message("Manzara iyi geldi.")


func reset() -> void:
	riding = false
