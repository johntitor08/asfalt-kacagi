class_name SeaRace
extends Node3D
## Deniz turu: Marina'nın açığındaki başlangıç işaretinde dur, E ile başlat; şamandıra kapılarından
## sırayla geç. Süreye göre altın, gümüş ya da bronz ödül. En iyi süre kaydedilir.

const COLOR := Color(0.25, 0.95, 0.85)
const START := Vector3(City.SEA_X + 98.0, 0.0, Marina.Z)
## Kapıların ortası (X'ten uzaklık, z). Ada, kayalıklar ve demirli yelkenlilerin çevresinden dolaşır.
const ROUTE := [Vector2(190, 110), Vector2(285, 55), Vector2(400, 85), Vector2(490, 190), Vector2(535, 330), Vector2(530, 480),
	Vector2(510, 620), Vector2(400, 700), Vector2(290, 710), Vector2(190, 730), Vector2(110, 640), Vector2(110, 510), Vector2(160, 380), Vector2(130, 270), Vector2(98, 177)]
const HALF := 9.0             # kapının yarı genişliği
const REACH := 11.0
const MEDALS := [["ALTIN", 80.0, 1500, Color(1.0, 0.84, 0.25)], ["GÜMÜŞ", 95.0, 800, Color(0.82, 0.88, 0.95)], ["BRONZ", 120.0, 400, Color(0.88, 0.56, 0.3)]]
const LIMIT := 200.0

var game: Game
var sea: Sea
var active := false
var objective := ""
var time_left := -1.0
var best := 0.0               # en iyi süre (0: yok)
var gate := 0
var clock := 0.0
var last_medal := ""
var start_marker: WorldMarker
var _marker: WorldMarker
var _buoys: Array = []        # kapı başına [sol, sağ]
var _t := 0.0


func _ready() -> void:
	start_marker = WorldMarker.new()
	start_marker.color = COLOR
	start_marker.height = 9.0
	start_marker.radius = 1.6
	start_marker.label_size = 0.018
	start_marker.label = "DENİZ TURU"
	start_marker.position = START
	add_child(start_marker)
	_marker = WorldMarker.new()
	_marker.color = COLOR
	_marker.height = 22.0
	_marker.radius = 1.2
	_marker.ring = true
	_marker.visible = false
	add_child(_marker)


func _buoy(p: Vector3, col: Color) -> Node3D:
	var n := Node3D.new()
	n.position = p
	for part: Array in [[0.55, 0.55, 0.6, 0.15, col], [0.12, 0.4, 1.5, 1.1, col], [0.18, 0.18, 0.22, 1.95, Color.WHITE]]:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = part[0]
		cm.bottom_radius = part[1]
		cm.height = part[2]
		cm.radial_segments = 12
		var m := StandardMaterial3D.new()
		m.albedo_color = part[4]
		m.emission_enabled = true
		m.emission = part[4]
		m.emission_energy_multiplier = 0.35
		cm.material = m
		mi.mesh = cm
		mi.position.y = part[3]
		n.add_child(mi)
	add_child(n)
	return n


static func gate_at(i: int) -> Vector3:
	var g: Vector2 = ROUTE[clampi(i, 0, ROUTE.size() - 1)]
	return Vector3(City.SEA_X + g.x, 0.0, g.y)


## Kapının baktığı yön: önceki ile sonraki kapının arası.
static func gate_dir(i: int) -> Vector3:
	var a := gate_at(i - 1) if i > 0 else START
	var b := gate_at(i + 1) if i < ROUTE.size() - 1 else gate_at(i)
	return (b - a).normalized()


func gate_pos() -> Vector3:
	return gate_at(gate)


func start() -> void:
	active = true
	gate = 0
	clock = 0.0
	last_medal = ""
	for i in ROUTE.size():
		var side := gate_dir(i).cross(Vector3.UP) * HALF
		_buoys.append([_buoy(gate_at(i) - side, Color(0.9, 0.15, 0.1)), _buoy(gate_at(i) + side, Color(0.1, 0.65, 0.25))])
	start_marker.visible = false
	_place()
	game.hud.flash_big("BAŞLA!", COLOR, 0.9)
	Sfx.play("checkpoint", Vector3.INF, -2.0, 1.3)
	print("[deniz] tur basladi")


func _place() -> void:
	_marker.visible = true
	_marker.position = gate_pos()
	_marker.set_ring_dir(gate_dir(gate))


func _physics_process(delta: float) -> void:
	if not active:
		_offer()
		return
	var v := sea.boat()
	if v == null:
		cancel("Deniz turu iptal: tekneden ayrıldın.")
		return
	clock += delta
	time_left = LIMIT - clock if clock > LIMIT - 30.0 else -1.0
	if clock > LIMIT:
		cancel("Deniz turu iptal: süre doldu.")
		return
	var aim: Array = []
	for m: Array in MEDALS:
		if clock <= m[1]:
			aim = m
			break
	objective = "DENİZ TURU  ·  Kapı %d/%d  ·  %s%s" % [gate + 1, ROUTE.size(), fmt(clock), "  ·  %s: %s" % [aim[0], fmt(aim[1])] if not aim.is_empty() else ""]
	var g := gate_pos()
	if Vector2(v.global_position.x - g.x, v.global_position.z - g.z).length() < REACH:
		gate += 1
		Sfx.play("checkpoint", Vector3.INF, -5.0, 1.0 + gate * 0.02)
		if gate >= ROUTE.size():
			_finish()
		else:
			_place()


func _offer() -> void:
	var v := sea.boat()
	if v == null or game.game_state != "play" or v.linear_velocity.length() > 5.0:
		return
	if Vector2(v.global_position.x - START.x, v.global_position.z - START.z).length() > 9.0:
		return
	var why := sea.busy()
	if why != "":
		return
	sea.prompt = "E: Deniz turunu başlat%s" % (" (en iyi %s)" % fmt(best) if best > 0.0 else "")
	if Input.is_action_just_pressed("talk"):
		start()


static func fmt(t: float) -> String:
	return "%d:%04.1f" % [int(t / 60.0), fmod(t, 60.0)]


func _finish() -> void:
	var t := clock
	var record := best <= 0.0 or t < best
	if record:
		best = t
	var medal: Array = []
	for m: Array in MEDALS:
		if t <= m[1]:
			medal = m
			break
	_clean()
	game.stats["deniz_tur"] = int(game.stats.get("deniz_tur", 0)) + 1
	var rec := "  ·  Yeni rekor!" if record else "  ·  En iyi: %s" % fmt(best)
	if medal.is_empty():
		last_medal = "yok"
		game.hud.flash_big("TUR BİTTİ", COLOR, 1.6)
		game.hud.show_message("Deniz turu: %s. Ödül için %s altında bitir.%s" % [fmt(t), fmt(MEDALS[2][1]), rec])
	else:
		last_medal = medal[0]
		game.economy.add(medal[2])
		game.stats["deniz_kazanc"] = int(game.stats.get("deniz_kazanc", 0)) + int(medal[2])
		game.hud.flash_big("%s: +%s" % [medal[0], Economy.fmt(medal[2])], medal[3], 1.8)
		game.hud.show_message("Deniz turu: %s%s" % [fmt(t), rec])
	Sfx.play("mission_pass", Vector3.INF, -4.0)
	game.life.fun(14.0)
	game.saves.autosave()
	print("[deniz] tur bitti: %.1f sn, %s" % [t, last_medal])


func cancel(why: String) -> void:
	stop(why)


func stop(why: String) -> void:
	if not active:
		return
	_clean()
	if why != "":
		game.hud.show_message(why)


func _clean() -> void:
	active = false
	objective = ""
	time_left = -1.0
	for b: Array in _buoys:
		(b[0] as Node3D).queue_free()
		(b[1] as Node3D).queue_free()
	_buoys.clear()
	_marker.visible = false
	start_marker.visible = true


func _process(delta: float) -> void:
	_t += delta
	for i in _buoys.size():
		for k in 2:
			var n: Node3D = _buoys[i][k]
			n.position.y = sin(_t * 1.3 + i + k) * 0.08
			n.rotation.z = sin(_t * 0.9 + i * 2.0 + k) * 0.09


func blips() -> Array:
	if active:
		return [[gate_pos(), COLOR, 9.0, true]]
	return [[START, COLOR, 6.5, false]]
