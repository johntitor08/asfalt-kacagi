class_name AirRescue
extends Node3D
## Hava ambulansı: helikopterle uçarken telsizden çağrı gelir. Yaralı arabanın zor gittiği bir yerdedir (dağ
## yamacı, ada, şehrin dışındaki kır). Yanına in, yaralı bindirilince bir helipiste götür. Çabuk ve hasarsız
## götürene daha çok ödenir.

const COLOR := Color(1.0, 0.35, 0.4)
const REACH := 17.0
const LOAD := 2.0              # yaralının bindirilme süresi
const WAIT := 260.0
const BASE := 900
const PER_M := 0.9
const BONUS := 600
const HURT := 8                # yolda alınan hasar puanı başına kesinti
const LINES := ["Yürüyüşte düştüm, bacağım kırık!", "Arkadaşımı arı soktu, nefes alamıyor!", "Kayalıklardan kaydım, yol yok buraya!", "Kampta kaza oldu, acele edin!"]

var game: Game
var air: Air
var active := false            # yaralı helikopterde
var pending := false           # çağrı açık, yaralı bekliyor
var objective := ""
var time_left := -1.0
var pos := Vector3.ZERO
var pad := 0
var last_pay := 0
var _marker: WorldMarker
var _who: Node3D
var _model: HumanModel
var _heli: Vehicle
var _health := 100.0
var _time := 60.0
var _wait := 0.0
var _load := 0.0
var _cd := 25.0
var _away := 0.0
var _dist := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_marker = WorldMarker.new()
	_marker.color = COLOR
	_marker.height = 90.0
	_marker.radius = 1.6
	_marker.label_size = 0.02
	_marker.label = "YARALI"
	_marker.visible = false
	add_child(_marker)


func target_pos() -> Vector3:
	return Helipads.PADS[pad][0] if active else pos


func _ground(x: float, z: float) -> Vector3:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 250.0, z), Vector3(x, -2.0, z), 1))
	return hit.position if not hit.is_empty() else Vector3.INF


## İniş için uygunsa (düz, kuru, çevresi boş) zemindeki noktayı, değilse INF döner.
func landing_spot(x: float, z: float) -> Vector3:
	var p := _ground(x, z)
	if p == Vector3.INF:
		return p
	var lo := p.y
	var hi := p.y
	for o: Vector2 in [Vector2(3.5, 0), Vector2(-3.5, 0), Vector2(0, 3.5), Vector2(0, -3.5)]:
		var q := _ground(x + o.x, z + o.y)
		if q == Vector3.INF:
			return q
		lo = minf(lo, q.y)
		hi = maxf(hi, q.y)
	if hi - lo > 1.1 or (BoatRig.is_water(p) and lo < 0.15):
		return Vector3.INF
	var sh := CylinderShape3D.new()
	sh.radius = 8.0
	sh.height = 12.0
	var box := PhysicsShapeQueryParameters3D.new()
	box.shape = sh
	box.transform.origin = p + Vector3.UP * 8.6
	box.collision_mask = 1 | 2
	return p if get_world_3d().direct_space_state.intersect_shape(box, 1).is_empty() else Vector3.INF


## Oyuncudan 250 - 1300 m uzakta, yolların dışında bir yer.
func pick_place() -> Vector3:
	var me := game.current_target().global_position
	var e := City.GRID * City.BLOCK
	for k in 60:
		var p := Vector3.ZERO
		match _rng.randi() % 4:
			0:  # ana şehrin çevresindeki kır
				match _rng.randi() % 3:
					0:
						p = Vector3(_rng.randf_range(-130.0, -35.0), 0, _rng.randf_range(0.0, e))
					1:
						p = Vector3(_rng.randf_range(0.0, e), 0, _rng.randf_range(-130.0, -35.0))
					_:
						p = Vector3(_rng.randf_range(0.0, e), 0, e + _rng.randf_range(35.0, 130.0))
			1:  # adalar
				var isles := [[Marina.ISLAND, Marina.ISLAND_R]]
				if DayNightCycle.night < 0.3:  # canavarların arasına değil: Kızıltepe ve Harabe hiç, Fener yalnızca gündüz
					isles.append([Isles.LIST[Monsters.LIGHT][0], Isles.LIST[Monsters.LIGHT][1]])
				var isle: Array = isles[_rng.randi() % isles.size()]
				var a := _rng.randf() * TAU
				p = (isle[0] as Vector3) + Vector3(cos(a), 0, sin(a)) * float(isle[1]) * _rng.randf_range(0.2, 0.8)
			_:  # Poyraz'ın dağları
				p = Vector3(_rng.randf_range(City.COAST_X + 40.0, Lands.EDGE.end.x - 60.0), 0, _rng.randf_range(-260.0, 1260.0))
				if Lands.hill_y(p.x, p.z) < 3.0:
					continue
		var d := Vector2(p.x - me.x, p.z - me.z).length()
		if d < 250.0 or d > 1300.0:
			continue
		var at := landing_spot(p.x, p.z)
		if at != Vector3.INF and at.y < 120.0:
			return at
	return Vector3.INF


## Yeni çağrı. at verilmezse yer seçilir.
func call_out(at := Vector3.INF) -> bool:
	if pending or active:
		return false
	if at == Vector3.INF:
		at = pick_place()
		if at == Vector3.INF:
			return false
	pos = at
	pending = true
	_wait = WAIT
	_load = 0.0
	_who = Node3D.new()
	var side := _ground(pos.x + 6.2, pos.z)
	_who.position = side if side != Vector3.INF else pos
	add_child(_who)
	_model = HumanModel.new()
	_model.randomize_look(_rng)
	_model.build_model()
	_model.rotation.x = -PI * 0.5
	_model.position = Vector3(0, 0.18, 0.8)
	_who.add_child(_model)
	var friend := HumanModel.new()  # başında bekleyen arkadaşı
	friend.randomize_look(_rng)
	friend.build_model()
	friend.emote = "yes"
	friend.position = Vector3(1.4, 0, 0.4)
	friend.rotation.y = PI * 0.5
	_who.add_child(friend)
	_who.add_child(_smoke_signal())
	_marker.position = pos
	_marker.visible = true
	Sfx.play("bite", Vector3.INF, -4.0, 0.7)
	game.hud.show_message("Telsiz: \"%s\" Yeri haritada kırmızı; turuncu dumanı izle." % LINES[_rng.randi() % LINES.size()])
	print("[hava] ambulans cagrisi %s" % pos.round())
	return true


func _smoke_signal() -> CPUParticles3D:
	var c := CPUParticles3D.new()
	c.amount = 40
	c.lifetime = 5.0
	c.position = Vector3(2.6, 0.2, -1.6)
	c.direction = Vector3.UP
	c.spread = 8.0
	c.initial_velocity_min = 2.6
	c.initial_velocity_max = 3.6
	c.gravity = Vector3(0.5, 0.25, 0.2)
	c.scale_amount_min = 1.6
	c.scale_amount_max = 3.4
	c.color = Color(1.0, 0.45, 0.1)
	c.mesh = BoatRig._foam_mesh(BoatRig.SPRAY, false)
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.add_point(0.08, Color(1, 1, 1, 0.75))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
	c.color_ramp = g
	return c


func _physics_process(delta: float) -> void:
	var v := air.heli()
	if active:
		_carry(delta, v)
	elif pending:
		_waiting(delta, v)
	elif air.enabled and v and v.air.flying() and game.game_state == "play" and game.sea.busy() == "":
		_cd -= delta
		if _cd <= 0.0:
			_cd = _rng.randf_range(60.0, 110.0) if call_out() else 10.0


func _waiting(delta: float, v: Vehicle) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_end_call()
		game.hud.show_message("Telsiz: Yaralıya kara ekibi ulaştı.")
		return
	if v == null or game.game_state != "play" or not v.air.landed or v.global_position.distance_to(pos) > REACH:
		_load = 0.0
		if v and v.global_position.distance_to(pos) < 60.0 and air.prompt == "":
			air.prompt = "Yaralının yanına in"
		return
	var why := game.sea.busy()
	if why != "":
		air.prompt = why
		return
	_load += delta
	air.prompt = "Yaralı bindiriliyor..."
	if _load >= LOAD:
		_board(v)


func _board(v: Vehicle) -> void:
	_heli = v
	_health = v.health
	pad = Helipads.nearest(pos, 200.0)
	_dist = pos.distance_to(Helipads.PADS[pad][0])
	v.set_rider(_model)
	_end_call()
	active = true
	_time = 30.0 + _dist / 17.0
	time_left = _time
	_away = 0.0
	game.hud.show_message("Yaralı bindi. Ambulans pistte bekliyor: %s." % Helipads.PADS[pad][1])
	Sfx.play("checkpoint", Vector3.INF, -4.0)


func _end_call() -> void:
	pending = false
	_marker.visible = false
	if is_instance_valid(_who):
		_who.queue_free()
	_who = null
	_model = null


func _carry(delta: float, v: Vehicle) -> void:
	if not is_instance_valid(_heli) or _heli.is_destroyed:
		stop("Helikopter düştü: hasta taşınamadı.")
		return
	time_left = maxf(time_left - delta, 0.0)
	if v != _heli:
		_away += delta
		objective = "HAVA AMBULANSI  ·  Helikoptere geri dön"
		if _away > 20.0 or _heli.air.flying():
			stop("Hava ambulansı yarım kaldı: hastayı başka bir ekip aldı.")
		return
	_away = 0.0
	var place: Vector3 = Helipads.PADS[pad][0]
	objective = "HAVA AMBULANSI  ·  Hedef: %s%s" % [Helipads.PADS[pad][1], "" if time_left > 0.0 else "  ·  geciktin, ek ödül yok"]
	var flat := Vector2(v.global_position.x - place.x, v.global_position.z - place.z).length()
	if game.game_state == "play" and v.air.landed and flat < 10.0 and v.global_position.y < place.y + 4.0:
		_done()


func _done() -> void:
	var hurt := maxf(_health - _heli.health, 0.0)
	var pay := BASE + roundi(_dist * PER_M) + roundi(BONUS * time_left / _time) - roundi(hurt * HURT)
	pay = maxi(roundi(pay / 10.0) * 10, 200)
	last_pay = pay
	var quick := time_left > 0.0
	stop("")
	game.economy.add(pay)
	game.stats["hava_ambulans"] = int(game.stats.get("hava_ambulans", 0)) + 1
	game.stats["hava_kazanc"] = int(game.stats.get("hava_kazanc", 0)) + pay
	game.hud.flash_big("HASTA YETİŞTİ: +%s" % Economy.fmt(pay), COLOR, 1.6)
	game.hud.show_message("Hasta hastaneye götürüldü.%s" % (" Hızlı uçtun, ek ödül aldın." if quick else ""))
	Sfx.play("mission_pass", Vector3.INF, -4.0)
	game.life.fun(12.0)
	game.saves.autosave()
	print("[hava] ambulans odulu %d" % pay)


func cancel(why: String) -> void:
	stop(why)


func stop(why: String) -> void:
	if pending:
		_end_call()
	if not active:
		return
	active = false
	objective = ""
	time_left = -1.0
	_cd = _rng.randf_range(60.0, 110.0)
	if is_instance_valid(_heli) and not _heli.is_destroyed:
		_heli.set_rider(null)
	_heli = null
	if why != "":
		game.hud.show_message(why)


func blips() -> Array:
	return [[target_pos(), COLOR, 9.0, true]] if active or pending else []
