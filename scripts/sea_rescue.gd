class_name SeaRescue
extends Node3D
## Denizde yardım çağrısı: teknedeyken telsizden gelir. İşaretin yanında yavaşla, can simidindeki kişi
## tekneye çıkar; Marina'ya (iskelenin ucuna) götür. Çabuk olursan ek ödül.

const COLOR := Color(1.0, 0.45, 0.25)
const PICK := 7.5
const DROP := 15.0
const SLOW := 3.0
const WAIT := 210.0           # çağrı bu kadar saniye açık kalır
const TIME := 150.0
const BASE := 700
const PER_M := 0.8
const BONUS := 400
const LINES := ["Motorum durdu, akıntıya kapıldım!", "Şişme botum patladı, yardım edin!", "Yelkenlimden düştüm, görüyor musunuz?", "Kıyıdan çok açıldım, dönemiyorum!"]

var game: Game
var sea: Sea
var active := false           # kazazede teknede
var pending := false          # çağrı açık, kazazede suda
var objective := ""
var time_left := -1.0
var pos := Vector3.ZERO
var last_pay := 0
var _marker: WorldMarker
var _who: Node3D
var _model: HumanModel
var _boat: Vehicle
var _wait := 0.0
var _cd := 35.0
var _away := 0.0
var _dist := 0.0
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_marker = WorldMarker.new()
	_marker.color = COLOR
	_marker.height = 26.0
	_marker.radius = 1.0
	_marker.label_size = 0.016
	_marker.label = "İMDAT"
	_marker.visible = false
	add_child(_marker)


func target_pos() -> Vector3:
	return Marina.HEAD if active else pos


## Yeni çağrı. at verilmezse oyuncudan uzakta bir yer seçilir.
func call_out(at := Vector3.INF) -> bool:
	if pending or active:
		return false
	if at == Vector3.INF:
		at = sea.random_point(game.current_target().global_position, 160.0, 420.0, 6.0)
		if at == Vector3.INF:
			return false
	pos = Vector3(at.x, 0.0, at.z)
	pending = true
	_wait = WAIT
	_who = Node3D.new()
	_who.position = pos
	add_child(_who)
	_model = HumanModel.new()
	_model.randomize_look(_rng)
	_model.build_model()
	_model.emote = "yes"
	_model.position.y = -1.05
	_who.add_child(_model)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.36
	tm.outer_radius = 0.62
	tm.rings = 20
	tm.ring_segments = 10
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.36, 0.08)
	m.roughness = 0.6
	tm.material = m
	ring.mesh = tm
	ring.position.y = 0.05
	_who.add_child(ring)
	_marker.position = pos
	_marker.visible = true
	Sfx.play("bite", Vector3.INF, -4.0, 0.7)
	game.hud.show_message("Telsiz: \"%s\" Yeri haritada turuncu." % LINES[_rng.randi() % LINES.size()])
	print("[deniz] yardim cagrisi %s" % pos.round())
	return true


func _process(delta: float) -> void:
	_t += delta
	if is_instance_valid(_who):
		_who.position.y = sin(_t * 1.2) * 0.07
		_who.rotation = Vector3(sin(_t * 0.9) * 0.08, _t * 0.15, cos(_t * 1.1) * 0.08)


func _physics_process(delta: float) -> void:
	var v := sea.boat()
	if active:
		_carry(delta, v)
		return
	if pending:
		_wait -= delta
		if _wait <= 0.0:
			_end_call()
			game.hud.show_message("Telsiz: Kazazedeyi sahil güvenlik kurtardı.")
			return
		if v and game.game_state == "play" and Vector2(v.global_position.x - pos.x, v.global_position.z - pos.z).length() < PICK and v.linear_velocity.length() < SLOW:
			var why := sea.busy()
			if why == "":
				_board(v)
			else:
				sea.prompt = why
		return
	if sea.enabled and v and Sea.at_sea(v) and sea.busy() == "":
		_cd -= delta
		if _cd <= 0.0:
			_cd = _rng.randf_range(60.0, 110.0) if call_out() else 10.0


func _board(v: Vehicle) -> void:
	_boat = v
	_dist = pos.distance_to(Marina.HEAD)
	v.set_rider(_model)
	_end_call()
	active = true
	time_left = TIME
	_away = 0.0
	BoatRig.splash(game, Vector3(pos.x, 0.1, pos.z), 0.7)
	game.hud.show_message("\"Teşekkürler! Beni Marina'ya götürür müsün?\"")


func _end_call() -> void:
	pending = false
	_marker.visible = false
	if is_instance_valid(_who):
		_who.queue_free()
	_who = null
	_model = null


func _carry(delta: float, v: Vehicle) -> void:
	if not is_instance_valid(_boat) or _boat.is_destroyed:
		stop("Tekne battı: kurtarma yarım kaldı.")
		return
	time_left = maxf(time_left - delta, 0.0)
	if v != _boat:
		_away += delta
		objective = "KURTARMA  ·  Tekneye geri dön"
		if _away > 25.0:
			stop("Kurtarma yarım kaldı: kazazedeyi başka bir tekne aldı.")
		return
	_away = 0.0
	objective = "KURTARMA  ·  Kazazedeyi Marina'ya götür" + ("" if time_left > 0.0 else "  ·  geciktin, ek ödül yok")
	if game.game_state != "play":
		return
	var d := Vector2(v.global_position.x - Marina.HEAD.x, v.global_position.z - Marina.HEAD.z).length()
	if d < DROP:
		if v.linear_velocity.length() < SLOW:
			_done()
		else:
			objective = "KURTARMA  ·  Yavaşla, iskeleye yanaş"


func _done() -> void:
	var pay := BASE + roundi(_dist * PER_M) + roundi(BONUS * time_left / TIME)
	pay = roundi(pay / 10.0) * 10
	last_pay = pay
	var quick := time_left > 0.0
	stop("")
	game.economy.add(pay)
	game.stats["deniz_kurtarma"] = int(game.stats.get("deniz_kurtarma", 0)) + 1
	game.stats["deniz_kazanc"] = int(game.stats.get("deniz_kazanc", 0)) + pay
	game.hud.flash_big("KURTARILDI: +%s" % Economy.fmt(pay), COLOR, 1.6)
	game.hud.show_message("Kazazede güvende%s" % (". Hızlı davrandın, ek ödül aldın." if quick else "."))
	Sfx.play("mission_pass", Vector3.INF, -4.0)
	game.life.fun(12.0)
	game.saves.autosave()
	print("[deniz] kurtarma odulu %d" % pay)


func cancel(why: String) -> void:
	stop(why)


func stop(why: String) -> void:
	if pending and why == "":
		_end_call()
	if not active:
		return
	active = false
	objective = ""
	time_left = -1.0
	_cd = _rng.randf_range(60.0, 110.0)
	if is_instance_valid(_boat) and not _boat.is_destroyed:
		_boat.set_rider(null)
	_boat = null
	if why != "":
		game.hud.show_message(why)


func blips() -> Array:
	if active:
		return [[Marina.HEAD, COLOR, 9.0, true]]
	if pending:
		return [[pos, COLOR, 9.0, true]]
	return []
