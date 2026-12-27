class_name Bounty
extends Node3D
## Ödül avı: Merkez'deki "Ödül Avcıları" bürosunun işaretine gir, aranan bir kaçağın ilanını al.
## Kaçak başka bir mahallede, bir köşede silahlı korumalarıyla bekler. Yaklaşınca (ya da silah atılınca)
## korumalar ateş açar, kaçak kaldırımlarda kaçar. Araçla çarp, vur ya da yaya yetiş: yere düşünce yanına
## gidip kelepçele (canlı: tam ödül). Ölürse yarı ödül. Korumaları ve kaçağı vurmak aranma getirmez.
## Her başarılı avdan sonra ilanlar zorlaşır: daha çok koruma, daha yüksek ödül.

const COLOR := Color(0.95, 0.12, 0.45)
const GUARD_COLOR := Color(1.0, 0.25, 0.2)
const SPOT := [Vector2i(10, 7), Vector2i(10, 8)]
const TRIGGER := 5.5
const TIME := 300.0
const MIN_DIST := 350.0
const ESCAPE_DIST := 170.0
const CUFF_FOOT := 2.4
const CUFF_CAR := 5.0
const TACKLE := 1.4
const BASE_REWARD := 1500
const STEP_REWARD := 500
const COOLDOWN := 45.0
const NAMES := ["Çakal Cemil", "Kör Nuri", "Topal Selim", "Sinsi Rıza", "Kara Haydar", "Kel Ferruh",
	"Bıçkın Orhan", "Tilki Necmi", "Pala Sedat", "Kuzgun İlyas"]

var game: Game
var city: City
var marker: WorldMarker
var sign: Node3D
var active := false
var state := "idle"            # idle / hunt / chase / down
var objective := ""
var time_left := -1.0
var target: Pedestrian
var guards: Array[Gangster] = []
var target_name := ""
var reward := 0
var level := 0                 # tamamlanan av sayısı (zorluk)
var last_end := ""             # testler için: canli / olu / kacti / sure / ...
var spot := Vector3.ZERO
var _leftover: Array[Node3D] = []   # av bitince kalan korumalar ve ceset (uzaklaşınca silinir)
var _label: Label3D
var _cd := 0.0
var _hint_cd := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	add_to_group("gunfire_listeners")
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 10.0
	marker.radius = 2.4
	marker.label = "ÖDÜL AVI"
	marker.position = city.lane_point(SPOT[0], SPOT[1], City.BLOCK * 0.5)
	add_child(marker)
	sign = Business.make_sign(city, "tabela_kulup", "ÖDÜL AVCILARI", SPOT)
	if sign:
		add_child(sign)


func _me() -> Node3D:
	return game.current_target()


func reward_for(lv: int) -> int:
	return BASE_REWARD + STEP_REWARD * mini(lv, 6)


func guard_count(lv: int) -> int:
	return 2 + mini(lv, 3)


func _physics_process(delta: float) -> void:
	_cd -= delta
	_hint_cd -= delta
	_clean_leftover()
	if game.game_state != "play":
		return
	var me := _me()
	if not is_instance_valid(me):
		return
	marker.visible = state == "idle"
	match state:
		"idle":
			if _cd <= 0.0 and marker.global_position.distance_to(me.global_position) < TRIGGER:
				_try_accept()
		"hunt", "chase", "down":
			_update(me, delta)


func _try_accept() -> void:
	var why := ""
	if game.wanted.stars > 0:
		why = "Aranırken ilan alamazsın. Önce polisi atlat."
	elif game.story.active or game.missions.active or game.race.active or game.vigilante.active or game.snatch.active or game.smuggling.active or game.fire.active or (game.heist and game.heist.active) or (game.derby and game.derby.active) or (game.haul and game.haul.active) or (game.prison and game.prison.active) or (game.football and game.football.active) or (game.lunapark and game.lunapark.active) or (game.poyraz and game.poyraz.storm.active) or (game.metro and game.metro.busy()):
		why = "Önce elindeki işi bitir."
	elif game.taxi.carrying:
		why = "Araçta yolcun var. Önce onu bırak."
	if why != "":
		if _hint_cd <= 0.0:
			_hint_cd = 3.0
			game.hud.show_message(why)
		return
	start()


## İlanı alır: uzak bir mahallede kaçağı ve korumalarını bir köşeye yerleştirir.
func start() -> bool:
	if state != "idle":
		return false
	var me := _me()
	var home := city.district_at(marker.global_position)
	var corner := Vector3.INF
	var ox := 0.0
	var oz := 0.0
	for _k in 300:
		var b := Vector2i(_rng.randi_range(0, City.GRID - 1), _rng.randi_range(0, City.GRID - 1))
		ox = [-1.0, 1.0][_rng.randi() % 2]
		oz = [-1.0, 1.0][_rng.randi() % 2]
		var r := (City.BLOCK - City.ROAD_W) * 0.5 - 1.8
		var p := Vector3((b.x + 0.5) * City.BLOCK + ox * r, City.CURB_H, (b.y + 0.5) * City.BLOCK + oz * r)
		if city.district_at(p) == home or p.distance_to(me.global_position) < MIN_DIST:
			continue
		if [City.TOWER_BLOCK, City.PLAZA_BLOCK, City.CLOCK_BLOCK, City.POND_BLOCK].has(b):
			continue
		corner = p
		break
	if corner == Vector3.INF:
		return false
	spot = corner
	target_name = NAMES[_rng.randi() % NAMES.size()]
	reward = reward_for(level)
	target = game.peds.make_passenger(corner + Vector3.UP * 0.1)
	target.set_meta("bounty", true)
	target.walk_to = target.global_position
	target.hail_face = Vector3(-ox, 0, -oz).normalized()
	target.health = 160.0
	target.knocked.connect(_on_alarm.unbind(2))
	target.hurt.connect(_on_alarm.unbind(1))
	_label = Label3D.new()
	_label.text = "ARANAN: %s" % target_name
	_label.font_size = 64
	_label.outline_size = 16
	_label.modulate = COLOR.lightened(0.3)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.008
	_label.position = Vector3(0, 2.6, 0)
	_label.visibility_range_end = 120.0
	target.add_child(_label)
	var n := guard_count(level)
	for i in n:
		# korumalar köşeden iki kaldırım kolu boyunca dizilir
		var arm := Vector3(-ox, 0, 0) if i % 2 == 0 else Vector3(0, 0, -oz)
		var p := corner + arm * (2.6 + 2.4 * floorf(i / 2.0)) + Vector3.UP * 0.1
		var g := Gangster.new()
		g.post = p
		g.face = -arm
		g.accuracy = 0.5 + 0.04 * mini(level, 5)
		g.position = p
		game.add_child(g)
		g.reset_physics_interpolation()
		g.alerted.connect(_on_alarm)
		guards.append(g)
	state = "hunt"
	active = true
	time_left = TIME
	objective = "ÖDÜL AVI  ·  %s  ·  canlı %s, ölü %s" % [target_name, Economy.fmt(reward), Economy.fmt(floori(reward / 2.0))]
	game.hud.show_message("İlan alındı: %s aranıyor. Yanında %d silahlı koruma var. Canlı yakalarsan %s." % [target_name, n, Economy.fmt(reward)])
	Sfx.play("mission_start", Vector3.INF, -4.0)
	print("[odul] basladi: %s, %d koruma, %s" % [target_name, n, Economy.fmt(reward)])
	return true


## Korumalardan biri alarm verdi, kaçak vuruldu ya da yakında ateş edildi: hepsi harekete geçer.
func _on_alarm() -> void:
	if state != "hunt":
		return
	state = "chase"
	for g in guards:
		if is_instance_valid(g):
			g.alert()
	if is_instance_valid(target) and not target.is_destroyed:
		target.walk_to = Vector3.INF
		target.thief_run = true
		target.chaser = _me()
	objective = "ÖDÜL AVI  ·  %s kaçıyor: yere düşür" % target_name
	game.hud.show_message("Korumalar ateş açtı, %s kaçıyor!" % target_name)
	print("[odul] alarm")


## Silah sesi (Combat / Arsenal): av yerinin yakınındaysa alarm.
func on_gunfire(pos: Vector3, _loud: float) -> void:
	if state == "hunt" and pos.distance_to(spot) < 45.0:
		_on_alarm.call_deferred()


func _update(me: Node3D, delta: float) -> void:
	for g in guards:
		if is_instance_valid(g):
			g.target = game.current_target()
	if not is_instance_valid(target):
		end("Kaçağın izi kayboldu.", "kayip")
		return
	if target.is_destroyed:
		_pay(false)
		return
	time_left -= delta
	if time_left <= 0.0:
		end("Süre doldu: %s ortadan kayboldu." % target_name, "sure")
		return
	var d := target.global_position.distance_to(me.global_position)
	if state == "hunt":
		return
	target.chaser = me
	if state == "chase" and d > ESCAPE_DIST:
		end("%s kaçtı." % target_name, "kacti")
		return
	if not target.is_down and is_instance_valid(game.walker) and me == game.walker and d < TACKLE:
		target.surrender()
	if target.is_down:
		if state != "down":
			state = "down"
			objective = "ÖDÜL AVI  ·  %s yerde: yanına git, kelepçele" % target_name
			game.hud.show_message("%s yere düştü! Kalkmadan yanına git." % target_name)
		var ok := d < CUFF_FOOT if me is OnFoot else (d < CUFF_CAR and absf((me as Vehicle).forward_speed) < 4.0)
		if ok:
			_pay(true)
	elif state == "down":
		state = "chase"
		objective = "ÖDÜL AVI  ·  %s kaçıyor: yere düşür" % target_name


func _pay(alive: bool) -> void:
	var r := reward if alive else floori(reward / 2.0)
	game.economy.add(r)
	level += 1
	game.stats["odul_avi"] = int(game.stats.get("odul_avi", 0)) + 1
	game.stats["odul_kazanc"] = int(game.stats.get("odul_kazanc", 0)) + r
	if alive:
		game.hud.flash_big("YAKALANDI", COLOR, 1.3)
		Sfx.play("mission_pass", Vector3.INF, -3.0)
		end("%s kelepçelendi ve polise teslim edildi: +%s" % [target_name, Economy.fmt(r)], "canli")
	else:
		game.hud.flash_big("ÖLÜ ELE GEÇTİ", COLOR, 1.2)
		Sfx.play("mission_pass", Vector3.INF, -6.0)
		end("%s öldü. Yarı ödül: +%s" % [target_name, Economy.fmt(r)], "olu")
	game.saves.autosave()


## Avı bitirir. Kaçak (yaşıyorsa) sıradan yaya olur; korumalar uzaklaşınca silinir.
func end(msg: String, why: String) -> void:
	last_end = why
	if msg != "":
		game.hud.show_message(msg)
	print("[odul] bitti: %s" % why)
	if why != "canli" and why != "sifir" and why != "olu" and why != "kayip":
		Sfx.play("mission_fail", Vector3.INF, -6.0)
	if is_instance_valid(target):
		if why == "canli" or why == "sifir":
			target.queue_free()
		else:
			target.thief_run = false
			if is_instance_valid(_label):
				_label.queue_free()
			if target.has_meta("bounty"):
				target.remove_meta("bounty")
			if not target.is_destroyed:
				game.peds.adopt(target)
			else:
				_leftover.append(target)
	for g in guards:
		if is_instance_valid(g):
			if why == "sifir":
				g.queue_free()
			else:
				_leftover.append(g)
	guards.clear()
	target = null
	_label = null
	state = "idle"
	active = false
	time_left = -1.0
	objective = ""
	_cd = COOLDOWN if why != "sifir" else 0.0


## Oyuncu yakalandı / öldü / araç hurda olduysa.
func fail(reason: String) -> void:
	if state != "idle":
		end(reason, "basarisiz")


func reset() -> void:
	if state != "idle":
		end("", "sifir")
	for g in _leftover:
		if is_instance_valid(g):
			g.queue_free()
	_leftover.clear()
	_cd = 0.0


func _clean_leftover() -> void:
	if _leftover.is_empty():
		return
	var me := _me()
	var keep: Array[Node3D] = []
	for g in _leftover:
		if not is_instance_valid(g):
			continue
		var far := not is_instance_valid(me) or g.global_position.distance_to(me.global_position) > 140.0
		if far or (g is Gangster and (g as Gangster).wants_despawn):
			g.queue_free()
		else:
			keep.append(g)
	_leftover = keep


func get_state() -> Dictionary:
	return {"seviye": level}


func set_state(d: Variant) -> void:
	level = 0
	if d is Dictionary:
		level = maxi(int((d as Dictionary).get("seviye", 0)), 0)


func blips() -> Array:
	var out := []
	if state == "idle":
		out.append([marker.global_position, COLOR, 7.0, false])
		return out
	if is_instance_valid(target):
		out.append([target.global_position, COLOR, 9.0, true])
	if state != "hunt":
		for g in guards:
			if is_instance_valid(g) and not g.is_destroyed:
				out.append([g.global_position, GUARD_COLOR, 4.0, false])
	return out
