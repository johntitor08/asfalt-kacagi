class_name Ferry
extends Node3D
## Arabalı feribot: Liman (güney rıhtımı) ile Mercan arasında. Yürüyerek ya da araçla rampaya yanaş, E ile geç.
## Geçiş 40 oyun dakikası sürer; polis peşindeyken ya da elinde iş varken kalkmaz.

const COLOR := Color(0.55, 0.85, 1.0)
const FOOT := 80
const CAR := 150
const TRIP := 40.0 / 60.0
const REACH := 6.5
## [yanaşılan yer, geminin ortası, rampanın baktığı yön (x), ad, "...'a geç", varışta yol: a, b, ilerleme]
const STOPS := [
	[Vector3(City.SEA_X - 5.2, 0.0, 875.0), Vector3(City.SEA_X + 8.0, 0.0, 875.0), -1.0, "Liman", "Liman'a", Vector2i(16, 12), Vector2i(16, 13), 14.0],
	[Vector3(City.COAST_X - 8.0, City.CURB_H, Lands.JETTY_Z), Vector3(City.COAST_X - 51.6, 0.0, Lands.JETTY_Z), 1.0, "Mercan", "Mercan'a", Vector2i(30, 3), Vector2i(30, 4), 12.0],
]

var game: Game
var poyraz: Poyraz
var markers: Array[WorldMarker] = []
var prompt := ""
var moving := false
var _gen := 0


func _ready() -> void:
	for s: Array in STOPS:
		var m := WorldMarker.new()
		m.color = COLOR
		m.height = 9.0
		m.radius = 1.8
		m.label_size = 0.02
		m.label = "FERİBOT"
		m.position = s[0]
		add_child(m)
		markers.append(m)
		_ship(s[1], s[2])


func _part(n: Node3D, size: Vector3, p: Vector3, col: Color, body: StaticBody3D = null, b := Basis.IDENTITY) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.7
	bm.material = m
	mi.mesh = bm
	mi.transform = Transform3D(b, p)
	n.add_child(mi)
	if body:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.transform = mi.transform
		body.add_child(cs)


## Gemi z boyunca durur; yan rampası face yönündeki (x) iskeleye iner.
func _ship(p: Vector3, face: float) -> void:
	var n := Node3D.new()
	n.position = p
	if face > 0.0:
		n.rotation.y = PI
	add_child(n)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	n.add_child(body)
	var hull := Color(0.1, 0.22, 0.4)
	var white := Color(0.94, 0.95, 0.95)
	_part(n, Vector3(11.0, 2.6, 34.0), Vector3(0, -0.45, 0), hull, body)
	_part(n, Vector3(11.1, 0.35, 34.1), Vector3(0, 0.55, 0), Color(0.85, 0.2, 0.15))
	for s: float in [-1.0, 1.0]:  # baş ve kıç
		var pm := PrismMesh.new()
		pm.size = Vector3(11.0, 6.0, 2.6)
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		var m := StandardMaterial3D.new()
		m.albedo_color = hull
		mi.material_override = m
		mi.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5 * s), Vector3(0, -0.45, s * 20.0))
		n.add_child(mi)
		_part(n, Vector3(10.4, 1.0, 0.16), Vector3(0, 1.35, s * 16.8), white, body)
	_part(n, Vector3(10.6, 0.06, 33.6), Vector3(0, 0.88, 0), Color(0.3, 0.32, 0.34))
	_part(n, Vector3(0.18, 1.0, 33.6), Vector3(5.3, 1.35, 0), white, body)
	for s: float in [-1.0, 1.0]:
		_part(n, Vector3(0.18, 1.0, 13.0), Vector3(-5.3, 1.35, s * 10.3), white, body)
	for z: float in [-12.0, -4.5, 4.5, 12.0]:
		for x: float in [-4.9, 4.9]:
			_part(n, Vector3(0.35, 4.2, 0.35), Vector3(x, 2.95, z), white)
	_part(n, Vector3(10.8, 0.3, 27.0), Vector3(0, 5.1, 0), white)
	_part(n, Vector3(8.6, 2.5, 17.0), Vector3(0, 6.4, 0), white)
	_part(n, Vector3(8.7, 0.95, 16.0), Vector3(0, 6.6, 0), Color(0.12, 0.2, 0.28))
	_part(n, Vector3(6.2, 2.1, 4.2), Vector3(0, 8.6, -5.0), white)
	_part(n, Vector3(6.3, 0.9, 4.3), Vector3(0, 8.9, -5.0), Color(0.12, 0.2, 0.28))
	_part(n, Vector3(1.7, 3.2, 2.2), Vector3(0, 9.0, 4.0), Color(0.85, 0.2, 0.15))
	_part(n, Vector3(1.75, 0.6, 2.25), Vector3(0, 10.2, 4.0), white)
	for x: float in [-4.1, 4.1]:  # filikalar
		_part(n, Vector3(1.0, 0.8, 3.4), Vector3(x, 5.8, 10.6), Color(0.95, 0.45, 0.1))
	# yan rampa
	_part(n, Vector3(3.6, 0.2, 7.0), Vector3(-7.0, 0.55, 0), Color(0.45, 0.47, 0.5), body, Basis(Vector3.BACK, 0.2))
	var l := Label3D.new()
	l.text = "POYRAZ  ·  ARABALI FERİBOT"
	l.font_size = 96
	l.pixel_size = 0.011
	l.modulate = white
	l.outline_size = 0
	l.position = Vector3(-5.56, 0.1, 0)
	l.rotation.y = -PI * 0.5
	n.add_child(l)


## Oyuncunun yanaştığı iskele (yoksa -1).
func stop_near() -> int:
	var t := game.current_target()
	if game.game_state != "play" or moving or not is_instance_valid(t) or is_instance_valid(poyraz.held):
		return -1
	if t is Vehicle and ((t as Vehicle).boat != null or (t as Vehicle).air != null or (t as Vehicle).is_destroyed or (t as Vehicle).linear_velocity.length() > 5.0):
		return -1
	if t is OnFoot and ((t as OnFoot).in_car_anim() or (t as OnFoot).is_down):
		return -1
	for i in STOPS.size():
		var d: Vector3 = t.global_position - STOPS[i][0]
		if Vector2(d.x, d.z).length() < REACH and absf(d.y) < 3.0:
			return i
	return -1


func _physics_process(_delta: float) -> void:
	prompt = ""
	var i := stop_near()
	if i < 0:
		return
	var fare := CAR if game.in_car() else FOOT
	prompt = "E: Feribotla %s geç (%s)" % [STOPS[1 - i][4], Economy.fmt(fare)]
	if not poyraz.pressed():
		return
	var why := game.sea.busy()
	if why != "":
		game.hud.show_message("Feribot kalkmıyor. " + why)
	elif poyraz.pay(fare):
		cross(i)


func cross(i: int) -> void:
	moving = true
	_gen += 1
	var gen := _gen
	var t := game.current_target()
	game._set_controls(false)
	Sfx.play("ship_horn", Vector3.INF, -6.0)
	await game.home.ui.fade(true)
	if gen != _gen:  # bu sırada kayıt yüklendi
		game.home.ui.fade(false)
		return
	if is_instance_valid(t) and t == game.current_target() and game.game_state == "play":
		game.daynight.hours = fmod(game.daynight.hours + TRIP, 24.0)
		_arrive(t, 1 - i)
		game.stats["feribot"] = int(game.stats.get("feribot", 0)) + 1
	await get_tree().create_timer(0.7).timeout
	if gen == _gen:
		moving = false
		game._set_controls(game.game_state == "play")
	game.home.ui.fade(false)


func _arrive(t: CollisionObject3D, i: int) -> void:
	var s: Array = STOPS[i]
	var dir := (game.city.node_pos(s[6]) - game.city.node_pos(s[5])).normalized()
	if t is Vehicle:
		var v := t as Vehicle
		var p := game.city.lane_point(s[5], s[6], s[7])
		for n in get_tree().get_nodes_in_group("vehicles"):  # iniş yerindeki trafiği kaldır
			var o := n as Vehicle
			if o != v and o.ai != null and o.global_position.distance_to(p) < 16.0:
				o.queue_free()
		v.linear_velocity = Vector3.ZERO
		v.angular_velocity = Vector3.ZERO
		v.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), p + Vector3.UP * 0.7)
		v.reset_physics_interpolation()
	else:
		(t as OnFoot).velocity = Vector3.ZERO
		(t as OnFoot).global_position = (s[0] as Vector3) + Vector3(0, 0.1, 2.4)
		(t as OnFoot).reset_physics_interpolation()
	game.camera.set_target(t)
	game.hud._route_t = 0.0
	game.hud.show_message("%s iskelesine vardın." % s[3])
	print("[feribot] %s" % s[3])


func blips() -> Array:
	var out := []
	for m in markers:
		out.append([m.global_position, COLOR, 7.0, false])
	return out


func reset() -> void:
	_gen += 1
	moving = false
