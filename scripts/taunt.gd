class_name Taunt
extends Node3D
## Yumrukla bayılttığın kişiye hakaret: yanındayken E'ye basınca tükürür, basılı tutunca üstüne işer (oyuncunun
## arkası dönüktür, ayrıntı gösterilmez). Çevredekiler tepki verir; cesur olan kalkınca kaçmaz, hıncını almaya gelir.

const REACH := 2.3            # yerde yatanın gövdesine uzaklık
const HOLD := 0.35            # E bu kadar basılı kalırsa işer
const STAND := 1.15           # işerken gövdeden bu kadar uzakta durur
const PEE_TIME := 3.4
const SPIT_TIME := 0.75
const REVENGE := 0.6          # aşağılanan cesurlar kalkınca saldırır (oran: Brawl.BRAVE'den fazlası)

var game: Game
var prompt := ""
var mode := ""                # "" / spit / pee
var victim: Humanoid          # yerde yatan, sıradaki hedef
var _t := 0.0
var _press := -1.0
var _wait_up := false         # işlem bitti: tuş bırakılana dek yenisi başlamaz
var _angry: Array[Humanoid] = []
var _stream: CPUParticles3D
var _puddle: MeshInstance3D
var _scan := 0.0
var _hp := 0.0               # başlarken: dayak yerse yarıda kesilir


## Yerde, başında durulan biri var: E başka işlere (selam, tezgâh) gitmez.
func ready_now() -> bool:
	return mode != "" or is_instance_valid(victim)


## Nakavt: hakaret edilebilir (Brawl çağırır).
static func mark(h: Humanoid) -> void:
	h.set_meta("dovuldu", true)
	for k: String in ["tukuruldu", "isendi"]:
		h.remove_meta(k)


## Yüzüstü yatanın sırtı.
static func body_mid(h: Humanoid) -> Vector3:
	var up := h._visual.global_basis.y
	return h.global_position + Vector3(up.x, 0.0, up.z).limit_length(1.0) * 0.95 + Vector3.UP * 0.2


func _find(w: OnFoot) -> Humanoid:
	var best: Humanoid = null
	var bd := REACH
	for n in get_tree().get_nodes_in_group("humans"):
		var h := n as Humanoid
		if h == null or h == w or not h.is_down or h.is_destroyed or not h.has_meta("dovuldu") or not h.is_on_floor():
			continue
		if h.has_meta("isendi") and h.has_meta("tukuruldu"):
			continue
		var d := body_mid(h) - w.global_position
		if absf(d.y) < 1.2 and Vector2(d.x, d.z).length() < bd:
			bd = Vector2(d.x, d.z).length()
			best = h
	return best


func _physics_process(delta: float) -> void:
	prompt = ""
	_revenge()
	if not Input.is_action_pressed("talk"):
		_wait_up = false
	var w := game.walker
	var ok: bool = is_instance_valid(w) and game.brawl.can_fight()
	if mode != "":
		if not ok or not is_instance_valid(victim) or victim.is_destroyed:
			_stop()
		else:
			_act(w, delta)
		return
	_scan -= delta
	if not ok:
		victim = null
		_press = -1.0
		return
	if _scan <= 0.0 or (victim != null and (not is_instance_valid(victim) or not victim.is_down)):
		_scan = 0.12
		victim = _find(w)
	var held := Input.is_action_pressed("talk")
	if victim == null:
		_press = -1.0
		return
	var tips := []
	if not victim.has_meta("tukuruldu"):
		tips.append("E: tükür")
	if not victim.has_meta("isendi"):
		tips.append("E basılı tut: işe")
	prompt = "   ·   ".join(tips)
	if _wait_up:
		return
	if held and _press < 0.0 and Input.is_action_just_pressed("talk"):
		_press = 0.0
	elif held and _press >= 0.0:
		_press += delta
		if _press >= HOLD:
			_press = -1.0
			start("pee")
	elif not held and _press >= 0.0:
		_press = -1.0
		start("spit")


func start(what: String) -> bool:
	var w := game.walker
	if mode != "" or not is_instance_valid(w) or not game.brawl.can_fight() or not is_instance_valid(victim):
		return false
	if victim.has_meta("isendi" if what == "pee" else "tukuruldu"):
		return false
	mode = what
	_t = 0.0
	_wait_up = true
	_hp = w.health
	victim._down_t = maxf(victim._down_t, 5.5 if what == "pee" else 2.0)  # bitene kadar yerde kalır
	game.brawl._stance = 0.0
	w.set_emote(what)
	return true


func _act(w: OnFoot, delta: float) -> void:
	var before := _t
	_t += delta
	var at := body_mid(victim)
	var to := at - w.global_position
	to.y = 0.0
	w.face_dir(to, delta, 14.0)
	var moved := Input.get_vector("steer_left", "steer_right", "accelerate", "brake").length() > 0.5 and w.controls_enabled
	if (moved and _t > 0.4) or w.health < _hp - 0.5:
		_stop()
		return
	if mode == "spit":
		w.lunge(Vector3.ZERO, 0.05)
		if before < 0.34 and _t >= 0.34:
			_spit(w, at)
		if _t >= SPIT_TIME:
			_stop()
		return
	var gap := to.length() - STAND
	w.lunge(to.normalized() * clampf(gap * 5.0, -2.0, 2.0) if absf(gap) > 0.08 else Vector3.ZERO, 0.05)
	if game.camera and _t < 0.7:  # kamera arkada kalır
		game.camera.yaw = lerp_angle(game.camera.yaw, atan2(-to.x, -to.z), 1.0 - exp(-delta * 6.0))
	if before < 0.55 and _t >= 0.55:
		_pee(w, at)
	if _t >= PEE_TIME:
		_stop()


func _stop() -> void:
	mode = ""
	_t = 0.0
	if is_instance_valid(_stream):
		_stream.emitting = false
		get_tree().create_timer(1.0, false).timeout.connect(_stream.queue_free)
	_stream = null
	if is_instance_valid(game.walker):
		game.walker.set_emote("")


func _spit(w: OnFoot, at: Vector3) -> void:
	victim.set_meta("tukuruldu", true)
	Sfx.play("spit", w.global_position + Vector3.UP * 1.6, -2.0, randf_range(0.94, 1.08), 5.0)
	var from := w.global_position + Vector3.UP * 1.6 + w.facing() * 0.2
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.028
	sm.height = 0.05
	sm.radial_segments = 8
	sm.rings = 4
	sm.material = _wet(Color(0.9, 0.95, 0.97, 0.85))
	mi.mesh = sm
	add_child(mi)
	mi.global_position = from
	var tw := create_tween()
	tw.tween_method(func(u: float) -> void: mi.global_position = from.lerp(at, u) + Vector3.UP * 0.35 * 4.0 * u * (1.0 - u) * 0.5, 0.0, 1.0, 0.24)
	tw.tween_property(mi, "scale", Vector3(2.2, 0.3, 2.2), 0.06)
	tw.tween_interval(4.0)
	tw.tween_callback(mi.queue_free)
	_shame(w, "Yerde yatan birine tükürdün!", 0.5)


func _pee(w: OnFoot, at: Vector3) -> void:
	victim.set_meta("isendi", true)
	Sfx.play("pee", at, 0.0, randf_range(0.95, 1.05), 4.0)
	_stream = CPUParticles3D.new()
	_stream.amount = 90
	_stream.lifetime = 0.42
	_stream.local_coords = false
	_stream.randomness = 0.6
	_stream.lifetime_randomness = 0.2
	_stream.direction = Vector3(0, 0.28, -1)
	_stream.spread = 2.6
	_stream.initial_velocity_min = 2.5
	_stream.initial_velocity_max = 2.7
	_stream.gravity = Vector3(0, -9.8, 0)
	var m := SphereMesh.new()
	m.radius = 0.012
	m.height = 0.024
	m.radial_segments = 6
	m.rings = 3
	m.material = _wet(Color(0.98, 0.87, 0.35, 0.8))
	_stream.mesh = m
	w._visual.add_child(_stream)
	_stream.position = Vector3(0, 0.8, -0.1)
	_puddle = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.62
	disc.bottom_radius = 0.66
	disc.height = 0.012
	disc.radial_segments = 20
	disc.rings = 0
	var wet := _wet(Color(0.85, 0.74, 0.3, 0.5))
	disc.material = wet
	_puddle.mesh = disc
	add_child(_puddle)
	_puddle.global_position = Vector3(at.x, victim.global_position.y + 0.02, at.z)
	_puddle.scale = Vector3(0.1, 1.0, 0.1)
	var tw := _puddle.create_tween()
	tw.tween_property(_puddle, "scale", Vector3(1.15, 1.0, 0.95), PEE_TIME - 0.5)
	tw.tween_interval(16.0)
	tw.tween_property(wet, "albedo_color:a", 0.0, 4.0)
	tw.tween_callback(_puddle.queue_free)
	if game.life.started:
		game.life.give("tuvalet", 70.0)
		game.life.give("hijyen", -3.0)
	_shame(w, "Yerde yatan birinin üstüne işedin!", 1.0)


func _wet(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.1
	return m


## Tanıklar: yakındakiler tiksinip uzaklaşır, kalanlar başını sallar; polis görürse aranma artar.
func _shame(w: OnFoot, crime: String, heat: float) -> void:
	game.stats["hakaret"] = int(game.stats.get("hakaret", 0)) + 1
	if not _angry.has(victim):
		_angry.append(victim)
	if game.wanted.police_sees_player(45.0):
		game.wanted.add_heat(heat, crime)
	for p in game.peds.peds:
		if not is_instance_valid(p) or p == victim or p.is_down or p.posted or p.fighter != null:
			continue
		var d := w.global_position - p.global_position
		d.y = 0.0
		if d.length() < 5.0:
			p.flee(w.global_position, 2.5)
		elif d.length() < 16.0 and p._flee_t <= 0.0:
			p.pause_t = 4.0
			p.post_face = d.normalized()
			p.set_emote("no")


## Ayağa kalkan kurban: gözü pek olan kaçmak yerine üstüne yürür.
func _revenge() -> void:
	_angry = _angry.filter(func(h: Variant) -> bool: return is_instance_valid(h) and not h.is_destroyed)
	for h: Humanoid in _angry.duplicate():
		var p := h
		if p.is_down:
			continue
		_angry.erase(h)
		if p is Pedestrian and is_instance_valid(game.walker) and brave(p) and p.global_position.distance_to(game.walker.global_position) < 14.0:
			p.health = maxf(p.health, 60.0)
			(p as Pedestrian).fight(game.walker)
			(p as Pedestrian).fighter.damage *= 1.3
			game.hud.show_message("\"Bunu yanına bırakmam!\"  Hıncını almaya geliyor.")


static func brave(h: Humanoid) -> bool:
	return absi(h.look_seed / 11) % 100 < int(REVENGE * 100.0)


func reset() -> void:
	if mode != "":
		_stop()
	victim = null
	_angry.clear()
	_press = -1.0
	for n in get_children():
		n.queue_free()
