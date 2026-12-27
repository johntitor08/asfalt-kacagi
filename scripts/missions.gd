class_name MissionManager
extends Node
## Görev noktaları ve aktif görevin akışı. Her görev türü için şehirde bir başlangıç
## işareti vardır; içine girince görev başlar (aranırken başlamaz). Bitince işaret yer değiştirir.
##   KURYE     : paketi al -> süre dolmadan teslim et
##   HIRSIZLIK : işaretli aracı çal (alarm: 1 yıldız) -> polisi atlat -> garaja getir (ödül hasara göre)
##   SOYGUN    : bankaya git -> 5 sn bölgede kal -> 3 yıldız -> polisi atlat -> saklanma yerine git
##   YARIŞ     : araçla kontrol noktalarından süre dolmadan geç

enum Type { COURIER, THEFT, HEIST, RACE }

const NAMES := ["KURYE", "ARAÇ HIRSIZLIĞI", "SOYGUN", "ZAMANA KARŞI"]
const COLORS := [Color(1.0, 0.82, 0.2), Color(0.75, 0.4, 1.0), Color(1.0, 0.3, 0.25), Color(0.25, 0.9, 1.0)]
const DESCS := [
	"Paketi al, süre dolmadan teslim et.",
	"İşaretli aracı çal ve mümkün olduğunca hasarsız garaja getir.",
	"Bankayı soy, polisi atlat, saklanma yerine ulaş.",
	"Kontrol noktalarından süre dolmadan geç.",
]
const TRIGGER := 6.0
const HEIST_TIME := 5.0

var game: Game
var city: City
var givers: Array[WorldMarker] = []
var beacon: WorldMarker

var active := false
var type := 0
var stage := 0
var time_left := -1.0  # eksi: süre sınırı yok
var objective := ""
var target_pos := Vector3.ZERO
var has_target := false

var _rng := RandomNumberGenerator.new()
var _points: Array[Vector3] = []
var _car: Vehicle
var _hold := 0.0
var _dist := 0.0
var _start_cd := 0.0
var _hint_cd := 0.0


func _ready() -> void:
	_rng.randomize()
	for i in NAMES.size():
		var m := WorldMarker.new()
		m.color = COLORS[i]
		m.height = 14.0
		m.radius = 1.0
		m.label = NAMES[i]
		add_child(m)
		givers.append(m)
		_place_giver(i)
	beacon = WorldMarker.new()
	beacon.height = 90.0
	beacon.radius = 1.6
	beacon.ring = true
	beacon.visible = false
	add_child(beacon)


# ---------------------------------------------------------------- konum yardımcıları

func _center() -> Vector3:
	var t := game.current_target()
	return t.global_position if is_instance_valid(t) else Vector3(City.GRID * City.BLOCK * 0.5, 0, City.GRID * City.BLOCK * 0.5)


func _road_point(center: Vector3, min_d: float, max_d: float) -> Vector3:
	var info := city.random_spawn(center, min_d, max_d, [])
	if info.is_empty():
		info = city.random_spawn(center, 0.0, max_d * 2.0, [])
	if info.is_empty():
		return city.lane_point(Vector2i(2, 2), Vector2i(3, 2), 30.0)
	return info["pos"]


## Yolun kenarındaki kaldırımda bir nokta (arabayla yanaşınca da tetiklenir).
func _sidewalk_point(center: Vector3, min_d: float, max_d: float) -> Vector3:
	var info := city.random_spawn(center, min_d, max_d, [])
	if info.is_empty():
		info = city.random_spawn(center, 0.0, max_d * 2.0, [])
	if info.is_empty():
		return city.lane_point(Vector2i(2, 2), Vector2i(3, 2), 30.0)
	var dir: Vector3 = info["dir"]
	var p: Vector3 = info["pos"] + dir.cross(Vector3.UP) * 4.6
	return Vector3(p.x, City.CURB_H, p.z)


func _place_giver(i: int) -> void:
	for attempt in 10:
		var p := _sidewalk_point(_center(), 90.0, 380.0)
		var ok := true
		for j in givers.size():
			if j != i and givers[j].position.distance_to(p) < 80.0:
				ok = false
		if ok or attempt == 9:
			givers[i].position = p
			return


func _hint(text: String) -> void:
	if _hint_cd <= 0.0:
		_hint_cd = 3.0
		game.hud.show_message(text)


# ---------------------------------------------------------------- akış

func _physics_process(delta: float) -> void:
	_start_cd -= delta
	_hint_cd -= delta
	var t := game.current_target()
	if not is_instance_valid(t) or game.game_state != "play":
		return
	if active:
		_update(delta, t)
	else:
		var free := not game.race.active and not (game.story and game.story.active) and not (game.fire and game.fire.active) and not (game.heist and game.heist.active) and not (game.derby and game.derby.active) and not (game.haul and game.haul.active) and not (game.prison and game.prison.active) and not (game.football and game.football.active) and not (game.lunapark and game.lunapark.active) and not (game.poyraz and game.poyraz.storm.active) and not (game.metro and game.metro.busy())
		for g in givers:
			g.visible = free
		if free:
			_check_givers(t)
	beacon.visible = active and has_target
	if beacon.visible:
		beacon.global_position = target_pos


func _check_givers(t: Node3D) -> void:
	if _start_cd > 0.0:
		return
	for i in givers.size():
		if givers[i].global_position.distance_to(t.global_position) > TRIGGER:
			continue
		if game.wanted.stars > 0:
			_hint("Aranırken görev alamazsın. Önce polisi atlat.")
			return
		if game.bounty.active:
			_hint("Önce ödül avını bitir.")
			return
		if game.smuggling.active:
			_hint("Önce kaçak malı teslim et.")
			return
		if game.taxi.carrying:
			_hint("Araçta yolcun var. Önce onu bırak.")
			return
		if i == Type.RACE and not game.in_car():
			_hint("Bu görev için bir araç lazım.")
			return
		if game.in_car() and game.player.air:
			_hint("Görevlere helikopterle başlanmaz. İn, yürüyerek ya da araçla gel.")
			return
		start(i)
		return


func start(i: int) -> void:
	active = true
	type = i
	stage = 0
	time_left = -1.0
	has_target = true
	_hold = 0.0
	_points.clear()
	for g in givers:
		g.visible = false
	beacon.set_color(COLORS[i])
	game.hud.flash_big(NAMES[i], COLORS[i], 2.0)
	game.hud.show_message(DESCS[i])
	Sfx.play("mission_start")
	var c := _center()
	match i:
		Type.COURIER:
			target_pos = _sidewalk_point(c, 150.0, 320.0)
			_dist = c.distance_to(target_pos)
			time_left = _dist / 11.0 + 25.0
			objective = "Paketi teslim al"
		Type.THEFT:
			var info := city.random_spawn(c, 180.0, 380.0, get_tree().get_nodes_in_group("vehicles"))
			if info.is_empty():
				_end()
				return
			_car = Vehicle.new()
			_car.configure("sport")
			_car.body_color = Color(0.55, 0.2, 0.85)
			_car.controls_enabled = false
			_car.protected = true
			var dir: Vector3 = info["dir"]
			_car.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), info["pos"] + Vector3.UP * 0.9)
			game.add_child(_car)
			_car.reset_physics_interpolation()
			objective = "İşaretli aracı çal"
		Type.HEIST:
			target_pos = _sidewalk_point(c, 200.0, 400.0)
			objective = "Bankaya git"
		Type.RACE:
			var prev := city.nearest_node(c)
			var cur := prev
			var first := true
			var t := game.current_target()
			var fwd := -t.global_transform.basis.z if t is Vehicle else Vector3.ZERO
			for k in 8:
				var opts: Array[Vector2i] = []
				for n in city.neighbors(cur):
					if first:
						# ilk nokta mümkünse aracın baktığı yönde olsun
						if fwd == Vector3.ZERO or (city.node_pos(n) - c).dot(fwd) > 0.0:
							opts.append(n)
					elif n != prev:
						opts.append(n)
				if opts.is_empty():
					opts = city.neighbors(cur)
				first = false
				var nxt: Vector2i = opts[_rng.randi() % opts.size()]
				prev = cur
				cur = nxt
				_points.append(city.node_pos(cur))
			_dist = c.distance_to(_points[0])
			for k in range(1, _points.size()):
				_dist += _points[k - 1].distance_to(_points[k])
			time_left = _dist / 15.0 + 15.0
			_race_target()
	print("[gorev] basladi: %s" % NAMES[i])


func _update(delta: float, t: Node3D) -> void:
	if time_left >= 0.0:
		time_left -= delta
		if time_left <= 0.0:
			fail("Süre doldu.")
			return
	var near := t.global_position.distance_to(target_pos) < TRIGGER
	match type:
		Type.COURIER:
			if near and stage == 0:
				stage = 1
				var from := target_pos
				target_pos = _sidewalk_point(from, 300.0, 550.0)
				var d := from.distance_to(target_pos)
				_dist += d
				time_left = d / 11.0 + 20.0
				objective = "Paketi teslim et"
				game.hud.show_message("Paket alındı! Şimdi teslimat noktasına.")
				Sfx.play("checkpoint")
			elif near and stage == 1:
				complete(250 + int(_dist * 1.0) + int(time_left * 8.0))
		Type.THEFT:
			_update_theft(t)
		Type.HEIST:
			_update_heist(delta, t, near)
		Type.RACE:
			if near and game.in_car():
				stage += 1
				if stage >= _points.size():
					complete(400 + int(time_left * 15.0))
				else:
					Sfx.play("checkpoint", Vector3.INF, 0.0, 1.0 + stage * 0.04)
					_race_target()


func _race_target() -> void:
	target_pos = _points[stage]
	objective = "Kontrol noktası %d / %d" % [stage + 1, _points.size()]
	var nxt := _points[stage + 1] if stage + 1 < _points.size() else target_pos + (target_pos - _center())
	beacon.set_ring_dir(nxt - target_pos)


func _update_theft(_t: Node3D) -> void:
	if not is_instance_valid(_car) or _car.is_destroyed:
		fail("Hedef araç hurdaya döndü.")
		return
	var in_target := game.player == _car
	if stage == 0:
		target_pos = _car.global_position
		if in_target:
			stage = 1
			Sfx.play("checkpoint")
			game.wanted.add_heat(1.0, "Aracın alarmı çaldı!")
			_points.clear()
			_points.append(_road_point(_car.global_position, 300.0, 550.0))
			game.hud.show_message("Aracı garaja getir. Ne kadar az hasar, o kadar çok para.")
	if stage == 1:
		if not in_target:
			target_pos = _car.global_position
			objective = "Hedef araca geri dön"
			return
		target_pos = _points[0]
		objective = "Aracı garaja getir  (hasar: %%%d)" % roundi(100.0 - _car.health)
		if _car.global_position.distance_to(target_pos) < 7.0:
			if game.wanted.stars > 0:
				_hint("Garaja polisi getiremezsin. Önce onları atlat!")
			elif _car.linear_velocity.length() < 6.0:
				var reward := 300 + int(900.0 * _car.health / 100.0)
				var car := _car
				_car = null
				game.deliver_car(car)
				complete(reward)


func _update_heist(delta: float, t: Node3D, near: bool) -> void:
	match stage:
		0:
			if near:
				stage = 1
				Sfx.play("checkpoint")
				game.hud.show_message("Soygun başladı! Bölgeden ayrılma.")
		1:
			if t.global_position.distance_to(target_pos) < TRIGGER + 3.0:
				_hold += delta
			else:
				_hold = maxf(_hold - delta * 2.0, 0.0)
			objective = "Soygun sürüyor... %d sn (bölgede kal)" % ceili(HEIST_TIME - _hold)
			if _hold >= HEIST_TIME:
				stage = 2
				game.wanted.add_heat(maxf(9.0 - game.wanted.heat, 0.0) + 0.05, "Alarm çaldı! Polis yolda!")
				target_pos = _sidewalk_point(target_pos, 350.0, 600.0)
		2:
			objective = "Polisi atlat" if game.wanted.stars > 0 else "Saklanma yerine git"
			if near and game.wanted.stars == 0:
				complete(2500)
			elif near:
				_hint("Polisi saklanma yerine getiremezsin!")


# ---------------------------------------------------------------- bitiş

func complete(reward: int) -> void:
	print("[gorev] tamamlandi: %s +%d" % [NAMES[type], reward])
	game.economy.add(reward)
	game.note_mission_complete(type, reward)
	game.hud.flash_big("GÖREV TAMAMLANDI", Color(0.4, 1.0, 0.5), 2.5)
	Sfx.play("mission_pass")
	game.hud.show_message("%s  %s" % [NAMES[type], Economy.fmt(reward)])
	_end()


func fail(reason: String, quiet := false) -> void:
	if not active:
		return
	print("[gorev] basarisiz: %s (%s)" % [NAMES[type], reason])
	if not quiet:
		game.hud.flash_big("GÖREV BAŞARISIZ", Color(1.0, 0.35, 0.25), 2.5)
		Sfx.play("mission_fail")
		game.hud.show_message(reason)
	_end()


func _end() -> void:
	active = false
	has_target = false
	beacon.visible = false
	if is_instance_valid(_car):
		_car.protected = false
		if game.player != _car and not game.abandoned.has(_car):
			game.abandoned.append(_car)
	_car = null
	_place_giver(type)
	for g in givers:
		g.visible = true
	_start_cd = 4.0
