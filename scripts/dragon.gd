class_name Dragon
extends Node3D
## Korkanat: Kızıltepe'nin ejderhası. Gündüz kraterin kenarındaki yuvasında uyur, gece adanın çevresinde uçar.
##  - Uyurken yavaş yürüyene geç uyanır; koşan, silah atan, altınlara dokunan ya da helikopterle yaklaşan uyandırır.
##  - Avlanırken döner, sonra ya üstünden geçerek ya da havada asılı durup ateş püskürtür. Alev seni ağır ağır izler:
##    koşan kurtulur, kayanın arkasına saklanan yanmaz. Yere değen alev bir süre yanar.
##  - Canı azalınca öfkelenir, daha sık saldırır. Kafası, hele ağzı açıkken, daha çok hasar alır.
##  - Yuvasından LEASH kadar uzağa kovalamaz. Vurulunca döne döne düşer.
## Modeli tools/blender/canavarlar.py üretir; eklemleri (boyun, kuyruk, kanat) burada canlandırılır.

enum { UYKU, DEVRIYE, AV, DUSUS, OLU }

const MODEL := "res://assets/models/canavar/ejderha.glb"
const HP := 2000.0
const SPEED := 24.0
const DIVE := 29.0
const ACCEL := 20.0
const LEASH := 330.0
const NOTICE := 170.0           # gece uçarken bu uzaklıktakini görür
const SLEEP_NOTICE := 34.0
const FIRE_RANGE := 46.0
const FIRE_AIM := 6.2           # alevin yerdeki hedefi izleme hızı: koşudan (7.5) yavaş
const FIRE_AIM_AIR := 15.0
const FIRE_TICK := 0.2
const FIRE_DMG := 5.0           # yayaya, FIRE_TICK başına
const FIRE_CAR := 2.6
const WINDUP := 0.9
const BLOW := 3.2
const RAGE := 0.4
const REST_Y := 1.15            # yatarken gövdesinin yerden yüksekliği
const STAND_Y := 1.85

var game: Game
var monsters: Monsters
var nest := Vector3.ZERO
var state := UYKU
var phase := "cember"
var health := HP
var vel := Vector3.ZERO
var noise := 0.0                # uyurken: 1 olunca uyanır
var blowing := false
var fire_aim := Vector3.ZERO
var fire_end := Vector3.ZERO    # alevin durduğu yer
var landed_t := 0.0
var passes := 0
var _phase_t := 0.0
var _started := false
var _run_dir := Vector3.FORWARD
var _angle := 0.0
var _spin := 1.0
var _yaw := 0.0
var _pitch := 0.0
var _roll := 0.0
var _flap := 0.0
var _flap_k := 0.0              # 0 kanatlar kapalı, 1 açık
var _jaw := 0.0
var _curl := 1.0                # 1: kıvrılmış uyuyor
var _t := 0.0
var _tick := 0.0
var _flame_t := 0.0
var _roar_t := 12.0
var _ram := 0.0
var _smoke := 0.0
var _model: Node3D
var _j := {}
var _eyes: Node3D
var _head_body: StaticBody3D
var _stream: CPUParticles3D
var _light: OmniLight3D
var _snd: AudioStreamPlayer3D
var _flames: Array[FireFlame] = []
var _flame_life: Array[float] = []


func _ready() -> void:
	_model = ModelSet.scene(MODEL).instantiate()
	add_child(_model)
	for n: String in ["boyun1", "boyun2", "boyun3", "kafa", "cene", "kuyruk1", "kuyruk2", "kuyruk3", "kuyruk4", "kanat_sol", "kanat_sol_uc", "kanat_sag", "kanat_sag_uc",
			"bacak_on_sol", "bacak_on_sag", "bacak_arka_sol", "bacak_arka_sag"]:
		_j[n] = _model.find_child(n, true, false)
	_eyes = _model.find_child("gozler", true, false)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(k)
			if m and m.resource_name.begins_with("goz"):
				var e := StandardMaterial3D.new()
				e.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				e.albedo_color = Color(2.4, 1.2, 0.2)
				mi.set_surface_override_material(k, e)
	_body(self, Vector3(2.4, 2.3, 5.4), Vector3.ZERO)
	_body(_j["boyun2"], Vector3(0.95, 0.95, 2.4), Vector3(0, 0, -0.3))
	_body(_j["kuyruk2"], Vector3(0.8, 0.8, 4.2), Vector3(0, 0, 0.6))
	_body(_j["kanat_sol"], Vector3(4.2, 0.5, 3.4), Vector3(-2.3, 0, 1.3))
	_body(_j["kanat_sag"], Vector3(4.2, 0.5, 3.4), Vector3(2.3, 0, 1.3))
	_head_body = _body(_j["kafa"], Vector3(1.4, 1.3, 2.7), Vector3(0, 0.05, -0.8))
	_make_fire()
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.5, 0.15)
	_light.omni_range = 26.0
	_light.light_energy = 0.0
	_light.visible = false
	(_j["kafa"] as Node3D).add_child(_light)
	_light.position = Vector3(0, 0, -2.6)
	_snd = AudioStreamPlayer3D.new()
	_snd.bus = "SFX"
	_snd.unit_size = 26.0
	_snd.max_distance = 300.0
	if Sfx.inst and Sfx.inst.lib.has("dragon_fire"):
		_snd.stream = Sfx.inst.lib["dragon_fire"][0]
	add_child(_snd)
	_angle = randf() * TAU
	sleep()


## Oyuncunun mermileri için çarpışma kutusu (polis helikopteri gibi yalnızca mermi katmanında).
func _body(parent: Node3D, size: Vector3, at: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = PoliceHeli.LAYER
	b.collision_mask = 0
	b.set_meta("canavar", self)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	cs.position = at
	b.add_child(cs)
	parent.add_child(b)
	return b


func _make_fire() -> void:
	_stream = CPUParticles3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = mat
	_stream.mesh = sm
	_stream.amount = 120
	_stream.lifetime = 0.9
	_stream.local_coords = false
	_stream.emitting = false
	_stream.direction = Vector3.FORWARD
	_stream.spread = 4.5
	_stream.initial_velocity_min = 34.0
	_stream.initial_velocity_max = 42.0
	_stream.gravity = Vector3(0, 3.0, 0)
	_stream.angle_min = 0.0
	_stream.angle_max = 360.0
	_stream.scale_amount_min = 0.8
	_stream.scale_amount_max = 1.7
	var sc := Curve.new()
	sc.max_value = 3.0
	sc.add_point(Vector2(0.0, 0.45))
	sc.add_point(Vector2(0.6, 1.9))
	sc.add_point(Vector2(1.0, 2.6))
	_stream.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.93, 0.55, 0.95))
	g.set_color(1, Color(0.14, 0.1, 0.09, 0.0))
	g.add_point(0.25, Color(1.0, 0.62, 0.12, 0.9))
	g.add_point(0.6, Color(0.92, 0.24, 0.04, 0.65))
	_stream.color_ramp = g
	_stream.visibility_aabb = AABB(Vector3(-55, -55, -55), Vector3(110, 110, 110))
	_stream.top_level = true
	_stream.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_stream)


# ---------------------------------------------------------------- durum

func alive() -> bool:
	return state != DUSUS and state != OLU


func hunting() -> bool:
	return state == AV


func rage() -> bool:
	return health < HP * RAGE


## Yuvasında uykuya dalar.
func sleep() -> void:
	state = UYKU
	noise = 0.0
	vel = Vector3.ZERO
	_yaw = 0.6
	_curl = 1.0
	_flap_k = 0.0
	_pitch = 0.0
	_roll = 0.0
	stop_fire()
	global_position = nest + Vector3.UP * REST_Y
	_apply_xf()
	reset_physics_interpolation()


func wake() -> void:
	if state != UYKU and state != DEVRIYE:
		return
	var was := state
	state = AV
	_set_phase("cember")
	noise = 0.0
	if was == UYKU:
		vel = Vector3.UP * 4.0
	roar(6.0)
	monsters.on_dragon_wake()


func patrol() -> void:
	state = DEVRIYE
	stop_fire()


func roar(db := 2.0, pitch := 1.0) -> void:
	_roar_t = randf_range(16.0, 32.0)
	_jaw = 1.0
	monsters.far_sound("dragon_roar", global_position, db, pitch * randf_range(0.93, 1.06), 60.0)


## Yakınında silah atıldı.
func heard(pos: Vector3) -> void:
	if (state == UYKU and pos.distance_to(global_position) < 95.0) or (state == DEVRIYE and pos.distance_to(global_position) < 200.0):
		wake()


## Mermi isabeti (Monsters.hit). Düşürdüyse true.
func shot(dmg: float, _at: Vector3, _from: Vector3, part: Node) -> bool:
	if not alive():
		return false
	var k := 1.0
	if part == _head_body:
		k = 2.0 if blowing or phase == "hazir" else 1.5
	return damage(dmg * k * (2.0 if state == UYKU else 1.0))


func damage(amount: float) -> bool:
	if not alive():
		return false
	health -= amount
	if health > 0.0:
		if state != AV:
			wake()
		elif amount > 60.0:
			_jaw = maxf(_jaw, 0.7)
		return false
	health = 0.0
	state = DUSUS
	stop_fire()
	_spin = 1.0 if randf() < 0.5 else -1.0
	monsters.far_sound("dragon_roar", global_position, 6.0, 0.72, 60.0)
	return true


# ---------------------------------------------------------------- döngü

func _physics_process(delta: float) -> void:
	_t += delta
	_ram -= delta
	_burn_flames(delta)
	var prey := monsters.prey()
	match state:
		UYKU:
			_sleep(delta, prey)
		DEVRIYE:
			_patrol(delta, prey)
		AV:
			_hunt(delta, prey)
		DUSUS:
			_fall(delta)
		OLU:
			landed_t += delta
			if landed_t > 13.0:
				global_position.y -= delta * 0.6
	_pose(delta, prey)
	_apply_xf()


func _sleep(delta: float, prey: Node3D) -> void:
	health = minf(health + 20.0 * delta, HP)
	if DayNightCycle.night > 0.55:
		state = DEVRIYE
		vel = Vector3.UP * 4.0
		roar(2.0)
		return
	if prey == null:
		noise = maxf(noise - delta * 0.2, 0.0)
		return
	var d := prey.global_position.distance_to(global_position)
	if prey is Vehicle:
		if d < 60.0 and TargetUtil.velocity(prey).length() > 1.0:
			wake()
		return
	if d > SLEEP_NOTICE:
		noise = maxf(noise - delta * 0.1, 0.0)
		return
	var sp := TargetUtil.velocity(prey).length()
	noise += delta * (0.55 if sp > 4.6 else (0.035 if sp > 0.5 else 0.0)) * (1.6 - d / SLEEP_NOTICE)
	if noise >= 1.0:
		wake()


func _patrol(delta: float, prey: Node3D) -> void:
	health = minf(health + 10.0 * delta, HP)
	_roar_t -= delta
	if _roar_t <= 0.0:
		roar()
	if DayNightCycle.night < 0.3:  # sabah: yuvaya döner
		var to := nest + Vector3.UP * STAND_Y - global_position
		if to.length() < 3.0:
			sleep()
			return
		var over := Vector3(to.x, maxf(to.y, 8.0) if Vector2(to.x, to.z).length() > 14.0 else to.y, to.z)
		_fly(delta, over.normalized() * clampf(to.length() * 0.7, 3.0, SPEED * 0.8), Vector2(to.x, to.z).length() < 14.0)
		return
	_angle += delta * 14.0 / 85.0
	var c := Isles.LIST[0][0] as Vector3
	var dest := c + Vector3(cos(_angle) * 85.0, 56.0 + sin(_t * 0.3) * 5.0, sin(_angle) * 85.0)
	_fly(delta, ((dest - global_position) * 0.6).limit_length(SPEED * 0.75))
	if prey != null and prey.global_position.distance_to(global_position) < NOTICE:
		wake()


func _set_phase(p: String) -> void:
	phase = p
	_phase_t = 0.0
	_started = false
	if p != "ates":
		stop_fire()


func _hunt(delta: float, prey: Node3D) -> void:
	if prey == null or prey.global_position.distance_to(nest) > LEASH:
		patrol()
		monsters.on_dragon_lost()
		return
	_phase_t += delta
	var p := global_position
	var t := prey.global_position + Vector3.UP * (1.0 if prey is Humanoid else 0.3)
	var tv := TargetUtil.velocity(prey)
	var airborne := prey is Vehicle and (prey as Vehicle).air != null and t.y > 14.0
	var flat := Vector3(p.x - t.x, 0.0, p.z - t.z)
	var out := flat.normalized() if flat.length() > 0.5 else Vector3.RIGHT
	match phase:
		"cember":  # çevresinde döner
			_angle = atan2(out.z, out.x) + 0.55
			var r := 34.0 if airborne else 42.0
			var dest := t + Vector3(cos(_angle) * r, 8.0 if airborne else 21.0, sin(_angle) * r)
			_fly(delta, ((dest - p) * 1.1 + tv * Vector3(1, 0, 1)).limit_length(SPEED * (1.2 if rage() else 1.0) + tv.length() * 0.6))
			if _phase_t > (2.0 if rage() else 4.2):
				passes += 1
				_set_phase("dalis" if passes % 2 == 1 and not airborne else "yaklas")
		"dalis":  # üstünden geçerken ateş püskürtür
			if not _started:
				_started = true
				_run_dir = -out
				roar(4.0)
			var ahead := (p - t).dot(_run_dir)  # eksi: henüz varmadı
			var dest := t + _run_dir * (ahead + 26.0) + Vector3.UP * (12.0 + maxf(ahead, 0.0) * 0.4)
			_fly(delta, (dest - p).normalized() * DIVE)
			if not blowing and _phase_t > 0.7 and flat.length() < 40.0 and ahead < -8.0:
				_open_fire(t, t - _run_dir * 9.0)
			if blowing:
				_blow(delta, t, airborne)
				if ahead > 6.0:
					stop_fire()
			if ahead > 34.0 or _phase_t > 8.0:
				_set_phase("cember")
		"yaklas":  # karşısına geçip asılı kalır
			_hover(delta, t, out, tv, airborne)
			var stand := t + out * 23.0 + Vector3.UP * (1.0 if airborne else 11.0)
			if p.distance_to(stand) < 7.0 or _phase_t > 3.0:
				_set_phase("hazir")
				Sfx.play("dragon_roar", p, 2.0, 1.35, 40.0)
		"hazir":  # ağzı parlar: kaçmak için son an
			_hover(delta, t, out, tv, airborne)
			_light.visible = true
			_light.light_energy = 5.0 * _phase_t / WINDUP
			if _phase_t > WINDUP:
				_set_phase("ates")
				_open_fire(t, t.lerp(Vector3(p.x, t.y, p.z), 0.38))
		"ates":
			_hover(delta, t, out, tv, airborne)
			_blow(delta, t, airborne)
			if _phase_t > BLOW:
				_set_phase("cember")
	if prey is Vehicle and p.distance_to(t) < 5.5 and _ram <= 0.0:  # helikopterle çarpışma
		_ram = 1.6
		(prey as Vehicle).take_damage(16.0)
		(prey as Vehicle).apply_central_impulse(-out * 9.0 * (prey as Vehicle).mass)
		vel += out * 14.0 + Vector3.UP * 4.0
		Sfx.play("crash", p, 2.0, 0.8, 16.0)
		if damage(120.0):
			monsters.on_dragon_killed()


func _hover(delta: float, t: Vector3, out: Vector3, tv: Vector3, airborne: bool) -> void:
	var stand := t + out * 23.0 + Vector3.UP * (1.0 if airborne else 11.0)
	_fly(delta, ((stand - global_position) * 1.4 + tv * Vector3(1, 0.5, 1) * (1.0 if airborne else 0.35)).limit_length(SPEED * 1.25 + tv.length()))


## want hızına yaklaşır; yerden ve yamaçtan yüksekte kalır.
func _fly(delta: float, want: Vector3, landing := false) -> void:
	var p := global_position
	if not landing:
		var top := 0.0
		for k: float in [0.0, 0.45, 0.9]:
			var q := p + Vector3(vel.x, 0.0, vel.z) * k
			top = maxf(top, Isles.height(q.x, q.z))
		if p.y < top + 7.0:
			want.y = maxf(want.y, (top + 7.0 - p.y) * 2.2 + 1.0)
	vel = vel.move_toward(want, ACCEL * delta)
	global_position = p + vel * delta


func _fall(delta: float) -> void:
	vel = vel.move_toward(Vector3(vel.x * 0.6, -26.0, vel.z * 0.6), 13.0 * delta)
	_yaw += _spin * 2.2 * delta
	_roll = lerpf(_roll, _spin * 1.1, 1.0 - exp(-delta * 1.5))
	_pitch = lerpf(_pitch, -0.5, 1.0 - exp(-delta * 1.5))
	global_position += vel * delta
	_smoke -= delta
	if _smoke <= 0.0:
		_smoke = 0.09
		Combat.puff(game, global_position + Vector3(randf_range(-1, 1), randf_range(-0.5, 1), randf_range(-1, 1)), Color(0.12, 0.1, 0.1, 0.7), 0.8, 1.2, false)
	var g := Isles.height(global_position.x, global_position.z)
	var water := g < 0.0
	if global_position.y < maxf(g, 0.0) + (0.0 if water else 1.0):
		state = OLU
		landed_t = 10.0 if water else 0.0
		global_position.y = maxf(g, 0.0) + (-0.4 if water else 1.0)
		vel = Vector3.ZERO
		if water:
			BoatRig.splash(game, Vector3(global_position.x, 0.1, global_position.z), 4.0)
		else:
			for k in 6:
				Combat.puff(game, global_position + Vector3(randf_range(-3, 3), 0.0, randf_range(-3, 3)), Color(0.3, 0.24, 0.2, 0.7), 1.5, 1.4, false)
		Sfx.play("explosion", global_position, 0.0, 0.6, 24.0)
		var me := game.current_target()
		if is_instance_valid(me) and me.global_position.distance_to(global_position) < 90.0:
			game.camera.add_shake(0.8)


# ---------------------------------------------------------------- ateş

func mouth() -> Vector3:
	return (_j["kafa"] as Node3D).global_transform * Vector3(0, -0.05, -2.0)


func _open_fire(_t_pos: Vector3, start: Vector3) -> void:
	blowing = true
	fire_aim = start
	_tick = 0.0
	_flame_t = 0.0
	_stream.emitting = true
	_light.visible = true
	_snd.play()


func stop_fire() -> void:
	blowing = false
	if _stream:
		_stream.emitting = false
	if _light:
		_light.visible = false
	if _snd:
		_snd.stop()


func _blow(delta: float, t: Vector3, airborne: bool) -> void:
	fire_aim = fire_aim.move_toward(t, (FIRE_AIM_AIR if airborne else FIRE_AIM * (1.12 if rage() else 1.0)) * delta)
	var from := mouth()
	var dir := (fire_aim - from).normalized()
	var reach := minf(from.distance_to(fire_aim) + 3.0, FIRE_RANGE)
	var hit := Combat.ray(get_world_3d(), from, from + dir * reach, [], 1)
	fire_end = from + dir * reach if hit.is_empty() else (hit.position as Vector3)
	_stream.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.FORWARD), from)
	_stream.lifetime = clampf(from.distance_to(fire_end) / 38.0 + 0.12, 0.2, 1.3)
	_light.light_energy = 7.0 + sin(_t * 40.0) * 1.5
	_tick -= delta
	if _tick <= 0.0:
		_tick = FIRE_TICK
		_scorch(from)
	_flame_t -= delta
	if _flame_t <= 0.0 and not hit.is_empty() and (hit.normal as Vector3).y > 0.5 and fire_end.y > 0.05:
		_flame_t = 0.45
		_ignite(fire_end)


## Alevin değdiği yaya ve araç yanar.
func _scorch(from: Vector3) -> void:
	var prey := monsters.prey()
	if prey == null:
		return
	var c := prey.global_position + Vector3.UP * (0.9 if prey is Humanoid else 0.2)
	var near := Geometry3D.get_closest_point_to_segment(c, from, fire_end)
	if near.distance_to(c) > (2.0 if prey is Humanoid else 3.0):
		return
	if prey is OnFoot:
		(prey as OnFoot).take_hit(FIRE_DMG * (0.4 if (prey as OnFoot).swimming else 1.0), from)
	elif prey is Vehicle:
		(prey as Vehicle).take_damage(FIRE_CAR)
		game.hud.damage_flash(4.0)


func _ignite(at: Vector3) -> void:
	for f in _flames:
		if is_instance_valid(f) and f.global_position.distance_to(at) < 1.8:
			return
	if _flames.size() >= 9:
		return
	var f := FireFlame.new()
	f.hp = 0.75
	game.add_child(f)
	f.global_position = at
	f.reset_physics_interpolation()
	_flames.append(f)
	_flame_life.append(randf_range(4.0, 6.0))


func _burn_flames(delta: float) -> void:
	var w := game.walker
	for k in range(_flames.size() - 1, -1, -1):
		_flame_life[k] -= delta
		var f := _flames[k]
		if not is_instance_valid(f) or _flame_life[k] <= 0.0:
			if is_instance_valid(f):
				f.extinguish()
			_flames.remove_at(k)
			_flame_life.remove_at(k)
			continue
		if is_instance_valid(w) and not w.is_destroyed and w.global_position.distance_to(f.global_position) < 1.2:
			w.take_hit(9.0 * delta, f.global_position)


func clear_flames() -> void:
	for f in _flames:
		if is_instance_valid(f):
			f.queue_free()
	_flames.clear()
	_flame_life.clear()


func _exit_tree() -> void:
	clear_flames()


# ---------------------------------------------------------------- görüntü

func _apply_xf() -> void:
	global_basis = Basis.from_euler(Vector3(_pitch, _yaw, _roll))


func _joint(n: String, e: Vector3, k: float) -> void:
	var j := _j[n] as Node3D
	j.rotation = Vector3(lerp_angle(j.rotation.x, e.x, k), lerp_angle(j.rotation.y, e.y, k), lerp_angle(j.rotation.z, e.z, k))


func _pose(delta: float, prey: Node3D) -> void:
	var ease := 1.0 - exp(-delta * 6.0)
	var flying := state == AV or state == DEVRIYE
	var down := state == OLU or state == DUSUS
	_curl = move_toward(_curl, 1.0 if state == UYKU else 0.0, delta * 1.2)
	_flap_k = move_toward(_flap_k, 1.0 if flying else (0.75 if state == DUSUS else 0.0), delta * 1.6)
	var h := Vector2(vel.x, vel.z).length()
	var hovering := flying and state == AV and phase in ["yaklas", "hazir", "ates"]
	_eyes.visible = flying
	# gövde: gittiği yöne döner; asılı kalınca avına bakar ve dikleşir
	if flying:
		var want := _yaw
		if hovering and prey != null:
			var to := prey.global_position - global_position
			want = atan2(-to.x, -to.z)
		elif h > 2.0:
			want = atan2(-vel.x, -vel.z)
		var turn := wrapf(want - _yaw, -PI, PI)
		_yaw += turn * (1.0 - exp(-delta * 3.2))
		_roll = lerpf(_roll, clampf(turn * 1.1, -0.75, 0.75) if not hovering else 0.0, 1.0 - exp(-delta * 3.0))
		_pitch = lerpf(_pitch, 0.42 if hovering else clampf(atan2(vel.y, maxf(h, 6.0)) * 0.8, -0.6, 0.6), 1.0 - exp(-delta * 3.0))
	elif state != DUSUS:
		_pitch = lerpf(_pitch, 0.0, ease)
		_roll = lerpf(_roll, 0.35 if state == OLU else 0.0, ease)
	# kanatlar
	var gliding := flying and not hovering and h > 17.0 and vel.y < 3.0
	var was := _flap
	_flap += delta * (7.5 if hovering or vel.y > 4.0 else (2.6 if gliding else 5.0)) if flying else 0.0
	if flying and floorf(_flap / TAU) != floorf(was / TAU):
		Sfx.play("wing", global_position, -1.0, randf_range(0.9, 1.1), 22.0)
	var amp := 0.22 if gliding else 0.62
	var s := sin(_flap) * amp + 0.12
	var tip := sin(_flap - 0.9) * amp * 0.9
	if down:
		s = 0.7 + sin(_t * 9.0) * 0.2 if state == DUSUS else -0.12
		tip = 0.5 if state == DUSUS else -0.1
	var fold := 1.0 - _flap_k if state != OLU else 0.25
	for side: float in [-1.0, 1.0]:
		var n := "kanat_sol" if side < 0.0 else "kanat_sag"
		(_j[n] as Node3D).rotation = Vector3(0.0, -side * 0.95 * fold, side * lerpf(s, 0.35, fold))
		(_j[n + "_uc"] as Node3D).rotation = Vector3(0.0, -side * 0.62 * fold, side * lerpf(tip, -0.25, fold))
	# boyun ve kafa: avına bakar
	var ly := 0.0
	var lp := 0.0
	if flying and prey != null and state == AV:
		var aim := fire_aim if blowing else prey.global_position + Vector3.UP
		var local := global_transform.affine_inverse() * aim - Vector3(0, 0.3, -3.5)
		ly = clampf(atan2(-local.x, -local.z), -1.5, 1.5)
		lp = clampf(atan2(local.y, Vector2(local.x, local.z).length()), -1.5, 0.9)
	var breath := sin(_t * 1.3) * 0.03
	for k in 3:
		var e := Vector3(lp * 0.26 + sin(_t * 1.7 + k) * 0.03, ly * 0.26, 0.0)
		if state == OLU:
			e = Vector3(-0.1, 0.35, 0.0)
		elif state == DUSUS:
			e = Vector3(sin(_t * 6.0 + k) * 0.35, cos(_t * 5.0 + k) * 0.3, 0.0)
		e = e.lerp(Vector3([-0.24, -0.02, 0.1][k] + breath, 0.86, 0.0), _curl)
		_joint("boyun%d" % (k + 1), e, ease)
	_joint("kafa", Vector3(lp * 0.22, ly * 0.22, 0.0).lerp(Vector3(0.1, 0.35, 0.0), _curl), ease)
	_jaw = move_toward(_jaw, 1.0 if blowing or phase == "hazir" and state == AV else 0.0, delta * (5.0 if blowing else 1.1))
	if state == OLU:
		_jaw = 0.5
	(_j["cene"] as Node3D).rotation.x = -0.62 * _jaw
	# kuyruk
	for k in 4:
		var e := Vector3(-_pitch * 0.18 + sin(_t * 2.0 - k * 0.8) * 0.07, sin(_t * 1.6 - k * 0.9) * 0.16 - _roll * 0.2, 0.0)
		if state == OLU:
			e = Vector3(0.0, -0.2, 0.0)
		e = e.lerp(Vector3([0.1, 0.03, 0.0, 0.0][k], -0.72, 0.0), _curl)
		_joint("kuyruk%d" % (k + 1), e, ease)
	# bacaklar: uçarken arkaya toplanır, yatarken altına kıvrılır
	for n: String in ["bacak_on_sol", "bacak_on_sag", "bacak_arka_sol", "bacak_arka_sag"]:
		var a := 1.15 if flying and not hovering else (0.55 if hovering else 0.0)
		if down:
			a = 0.9
		_joint(n, Vector3(lerpf(-a, 1.35 if n.contains("on") else -1.35, _curl), 0.0, 0.0), ease)
