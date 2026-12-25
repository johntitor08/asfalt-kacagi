class_name OnFoot
extends Humanoid
## Oyuncunun yaya hâli: kameraya göre WASD, Shift ile koşma, Boşluk ile zıplama.

const WALK := 4.0
const RUN := 7.5

var camera: ChaseCamera
var controls_enabled := true
var run_k := 1.0  # koşu hızı çarpanı (Life: fitness ve yorgunluk)
static var look := PlayerLook.DEFAULT.duplicate()  # oyuncunun tasarladığı görünüm (PlayerLook)
var auto_input := Vector2.ZERO  # testler için
var strafe := false  # nişan alırken: kameranın baktığı yöne dön, yavaş yürü

## Araçtan inme/binme animasyonu bitti (kind: "exit" ya da "enter", ok: yarıda kesilmedi).
signal car_anim_done(kind: String, ok: bool)

## Denizde yüzme: ayaklar su yüzünün SWIM_IN altına inince başlar, karaya basınca biter. İskele, rıhtım ya da
## kıyı önündeyken ileri basınca (ya da Boşluk) tırmanır.
const SWIM := 2.7
const SWIM_FAST := 4.0
const SWIM_IN := -0.55
const SWIM_Y := -1.12          # yüzerken ayak hizası (baş suyun üstünde kalır)
const CLIMB_TIME := 0.5
var swimming := false

## Serbest düşüş ve paraşüt: havadaki helikopterden atlayınca (ya da yüksekten düşünce) başlar. Boşluk paraşütü
## açar; açılmazsa yere yaklaşınca kendiliğinden açılır. Açıkken gidilen yöne süzülür, Boşluk frenler.
signal touched_down(at: Vector3, speed: float)
const FALL_TOP := 44.0         # serbest düşüşte en yüksek hız
const CHUTE_MIN := 5.0         # bundan alçakta paraşüt açılmaz
const CHUTE_SINK := 4.6
const SAFE_FALL := 13.0        # bu hıza kadar düşüş can yakmaz
var sky := false
var chute: Parachute
var gap := 0.0                 # ayakların altındaki boşluk (sky iken)
var jump_height := 0.0         # atlanan yükseklik
var _heading := 0.0

## Araca tutunma (CarSurf): üstündeyken konumu ve duruşu o yazar.
var surf: CarSurf
var guarding := false          # yumruk dövüşünde gard (Brawl)
var _lunge := Vector3.ZERO     # yumruk atarken rakibe atılır
var _lunge_t := 0.0
var _momentum := false         # hızla giden araçtan atladı: havada hızını korur, yere inince yuvarlanır

## Dalış (Dive): yüzerken E ile başlar, yüzeye çıkınca biter. Kameranın baktığı yöne yüzülür.
const DIVE := 3.0
const DIVE_FAST := 4.4
const FINS := 1.3              # paletle hız çarpanı
const HEART := Vector3(0, 0.95, 0)  # gövdenin ortası: yatınca bunun çevresinde döner
var diving := false
var dive_fast := false
var _dive_t := 0.0
var _gear: Array[Node3D] = []

var _climb := {}
var _stroke := 0.0

var _car_anim := {}
var _saved_layers := Vector2i.ZERO


func _ready() -> void:
	shirt_color = Color(0.85, 0.15, 0.12)
	pants_color = Color(0.12, 0.14, 0.25)
	skin_color = Color(0.8, 0.6, 0.45)
	super._ready()


## Oyuncunun görünümü (araçta oturan model de bununla kurulur).
static func make_look() -> HumanModel:
	var m := HumanModel.new()
	_player_style(m)
	return m


static func _player_style(m: HumanModel) -> void:
	PlayerLook.apply(look, m)


func relook() -> void:
	if chute == null and not in_car_anim():
		super.relook()


func _customize_look(m: HumanModel) -> void:
	_player_style(m)


func in_car_anim() -> bool:
	return not _car_anim.is_empty()


## Sürücü koltuğundan kapıya: kapı açılır, karakter kalkıp dışarı adım atar.
func play_exit(car: Vehicle, out_pos: Vector3) -> void:
	_begin_car_anim({"car": car, "kind": "exit", "t": 0.0, "out": car.global_transform.affine_inverse() * out_pos, "out_g": out_pos})
	seat_k = 1.0
	global_position = car.seat_global()
	_visual.rotation.y = car.global_rotation.y
	car.open_door(0.95)


## Kapıya yürür, kapı açılır, karakter koltuğa oturur.
func play_enter(car: Vehicle, door_pos: Vector3) -> void:
	_begin_car_anim({"car": car, "kind": "enter", "t": 0.0, "start": global_position, "door": car.global_transform.affine_inverse() * door_pos})
	car.open_door(0.0)


func _begin_car_anim(a: Dictionary) -> void:
	if _car_anim.is_empty():
		_saved_layers = Vector2i(collision_layer, collision_mask)
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	aiming = false
	_car_anim = a


func _update_car_anim(delta: float) -> void:
	var a := _car_anim
	var car: Vehicle = a["car"] if is_instance_valid(a["car"]) else null
	if car == null or car.is_destroyed or is_destroyed:
		if a["kind"] == "exit":
			global_position = a["out_g"]
		_end_car_anim(false)
		return
	a["t"] = float(a["t"]) + delta
	var t: float = a["t"]
	var seat := car.seat_global()
	var fwd := -car.global_basis.z
	if a["kind"] == "exit":
		var out: Vector3 = car.global_transform * (a["out"] as Vector3)
		var u := smoothstep(0.25, 0.8, t)
		var p := seat.lerp(out, u)
		p.y += sin(u * PI) * 0.12
		global_position = p
		seat_k = 1.0 - smoothstep(0.28, 0.72, t)
		if t < 0.3:
			face_dir(fwd, delta, 20.0)
		else:
			face_dir((out - seat) * Vector3(1, 0, 1), delta, 9.0)
		animate(delta, 2.2 if u > 0.05 and u < 0.98 else 0.0)
		if t >= 0.85:
			global_position = out
			_end_car_anim(true)
	else:
		var door: Vector3 = car.global_transform * (a["door"] as Vector3)
		var start: Vector3 = a["start"]
		if t < 0.32:
			var u := smoothstep(0.0, 0.32, t)
			global_position = start.lerp(door, u)
			face_dir((door - start) * Vector3(1, 0, 1), delta, 14.0)
			animate(delta, start.distance_to(door) / 0.32)
		else:
			var u := smoothstep(0.32, 0.85, t)
			var p := door.lerp(seat, u)
			p.y += sin(u * PI) * 0.12
			global_position = p
			seat_k = smoothstep(0.4, 0.8, t)
			face_dir(fwd, delta, 9.0)
			animate(delta, 1.8 if u < 0.9 else 0.0)
		if t >= 0.92:
			_end_car_anim(true)


func _end_car_anim(ok: bool) -> void:
	var kind: String = _car_anim["kind"]
	var car: Vehicle = _car_anim["car"] if is_instance_valid(_car_anim["car"]) else null
	_car_anim = {}
	collision_layer = _saved_layers.x
	collision_mask = _saved_layers.y
	if kind == "exit" or not ok:
		seat_k = 0.0
		_visual.walk_pose(0.0, 0.0)
		if car and not ok:
			car.close_door()
	car_anim_done.emit(kind, ok)


func _on_step(speed: float) -> void:
	if is_on_floor():
		Sfx.play("step", global_position, -16.0 + speed * 1.2, randf_range(0.9, 1.15), 3.0)


func _physics_process(delta: float) -> void:
	if not _car_anim.is_empty():
		_update_car_anim(delta)
		return
	if surf and surf.riding():
		var stick := auto_input
		if controls_enabled and stick == Vector2.ZERO:
			stick = Vector2(
				Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left"),
				Input.get_action_strength("brake") - Input.get_action_strength("accelerate"))
		surf.ride_step(self, delta, (stick if controls_enabled else Vector2.ZERO).limit_length(1.0), camera.yaw if camera else 0.0)
		return
	if not sky:
		check_vehicle_hits(delta)
	elif is_down or is_destroyed:
		_end_sky()
	if is_down and not is_destroyed and BoatRig.is_water(global_position) and global_position.y < SWIM_IN:
		is_down = false  # suya düşen yerde yatamaz
		_set_pose(false)
	if update_down(delta):
		animate(delta, 0.0)
		return

	var inp := auto_input
	if controls_enabled and inp == Vector2.ZERO:
		inp = Vector2(
			Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left"),
			Input.get_action_strength("brake") - Input.get_action_strength("accelerate"))
	if not controls_enabled:
		inp = Vector2.ZERO
	if inp.length() > 1.0:
		inp = inp.normalized()

	var yaw := camera.yaw if camera else 0.0
	var dir := Vector3(inp.x, 0.0, inp.y).rotated(Vector3.UP, yaw)
	if _in_sea(delta, dir):
		return
	if sky or (velocity.y < -19.0 and not is_on_floor()):
		_in_sky(delta, dir)
		return
	if _momentum:
		_fly_off(delta, dir)
		return
	if surf and controls_enabled and Input.is_action_just_pressed("handbrake") and surf.grab():
		return
	var spd := RUN * run_k if Input.is_action_pressed("sprint") else WALK
	if strafe:
		spd = 2.6
	var hv := Vector3(velocity.x, 0.0, velocity.z).lerp(dir * spd, 1.0 - exp(-delta * 10.0))
	if _lunge_t > 0.0:
		_lunge_t -= delta
		hv = _lunge
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		velocity.y = 0.0
		step_up(hv, delta)
		if controls_enabled and Input.is_action_just_pressed("handbrake"):
			velocity.y = 6.0
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if strafe:
		face_dir(Vector3.FORWARD.rotated(Vector3.UP, yaw), delta, 25.0)
	else:
		face_dir(dir, delta)
	animate(delta, hv.length())


# ---------------------------------------------------------------- araca tutunma

## Aracın üstündeyken yayanın kendi çarpışması kapanır; mermiler yine isabet eder (katman 4 kalır).
func game_brawl() -> Brawl:
	return surf.game.brawl if surf else null


func lunge(v: Vector3, t: float) -> void:
	_lunge = v
	_lunge_t = t


func begin_ride(_v: Vehicle) -> void:
	collision_mask = 0
	velocity = Vector3.ZERO
	_visual.rotation.x = 0.0
	_visual.position.y = 0.0


func end_ride() -> void:
	collision_mask = 1 | 2
	_visual.cling_pose("", Vector2.ZERO, 0.0)
	_visual.rotation.z = 0.0


## mode: "top" / "back" / "" (atlarken). acc: aracın yerel ivmesi (x sağ, z geri), speed: aracın hızı.
func ride_pose(delta: float, mode: String, acc: Vector2, speed: float, car: Vehicle, low: float, walk: float) -> void:
	var fwd := -car.global_basis.z
	if strafe and camera:
		face_dir(Vector3.FORWARD.rotated(Vector3.UP, camera.yaw), delta, 25.0)
	else:
		face_dir(fwd, delta, 14.0)
	_visual.cling_pose(mode, acc, speed, low)
	animate(delta, 3.0 if mode == "" else walk * CarSurf.WALK)


## Araçtan atlar: verilen hızla uçar. Araç, inene dek çarpmaz.
func leap_off(car: Vehicle, vel: Vector3) -> void:
	velocity = vel
	_hit_cd = 1.0
	_momentum = Vector2(vel.x, vel.z).length() > 4.0
	if is_instance_valid(car):
		_bike = car
		add_collision_exception_with(car)
		get_tree().create_timer(0.9, false).timeout.connect(_forget_car.bind(car))


func _forget_car(car: Variant) -> void:
	if is_instance_valid(car) and not is_down:
		remove_collision_exception_with(car as Vehicle)


func _fly_off(delta: float, dir: Vector3) -> void:
	velocity += dir * 3.0 * delta
	velocity.y -= GRAVITY * delta
	var speed := Vector2(velocity.x, velocity.z).length()
	move_and_slide()
	animate(delta, 2.0)
	if not is_on_floor():
		if velocity.y < -19.0:
			_momentum = false
		return
	_momentum = false
	if speed > CarSurf.SAFE_JUMP and not is_down:
		tumble(_bike if is_instance_valid(_bike) else null, velocity * 0.8 + Vector3.UP * 1.5, clampf((speed - CarSurf.SAFE_JUMP) * 2.0, 2.0, 40.0))


# ---------------------------------------------------------------- yüzme

## Suda mı? Yüzmeyi ve sudan çıkmayı işler; true dönerse bu karede yürüme hareketi yapılmaz.
func _in_sea(delta: float, dir: Vector3) -> bool:
	if not _climb.is_empty():
		_climb["t"] = float(_climb["t"]) + delta / CLIMB_TIME
		var t := minf(float(_climb["t"]), 1.0)
		var a: Vector3 = _climb["from"]
		var b: Vector3 = _climb["to"]
		var flat := a.lerp(b, smoothstep(0.45, 1.0, t))
		global_position = Vector3(flat.x, lerpf(a.y, b.y + 0.05, smoothstep(0.0, 0.7, t)), flat.z)
		animate(delta, 3.0)
		if t >= 1.0:
			_climb = {}
			velocity = Vector3.ZERO
		return true
	var deep := BoatRig.is_water(global_position) and global_position.y < SWIM_IN
	if not deep:
		if diving:
			end_dive()
		if swimming:
			_set_swimming(false)
		return false
	if diving:
		_dive_step(delta)
		return true
	if sky:
		touched_down.emit(global_position, -velocity.y)
		_end_sky()
	if not swimming:
		_set_swimming(true)
	var speed := (SWIM_FAST if Input.is_action_pressed("sprint") else SWIM) * run_k
	var hv := Vector3(velocity.x, 0.0, velocity.z).lerp(dir * speed, 1.0 - exp(-delta * 3.0))
	velocity = Vector3(hv.x, clampf((SWIM_Y - global_position.y) * 4.0, -3.0, 2.4), hv.z)
	move_and_slide()
	face_dir(dir, delta, 6.0)
	animate(delta, hv.length() * 1.5)
	var lean := clampf(hv.length() / SWIM, 0.0, 1.0)
	_visual.rotation.x = lerpf(_visual.rotation.x, -1.05 * lean, 1.0 - exp(-delta * 5.0))
	_visual.position.y = lerpf(_visual.position.y, 0.62 * lean + sin(Time.get_ticks_msec() * 0.002) * 0.04, 1.0 - exp(-delta * 5.0))
	_stroke -= delta * maxf(hv.length(), 0.3)
	if _stroke <= 0.0 and hv.length() > 1.0:
		_stroke = 2.6
		Sfx.play("stroke", global_position, -12.0, randf_range(0.9, 1.1), 5.0)
	if dir.length() > 0.2 or (controls_enabled and Input.is_action_just_pressed("handbrake")):
		_try_climb(dir if dir.length() > 0.2 else facing())
	return true


func _set_swimming(on: bool) -> void:
	swimming = on
	if on:
		BoatRig.splash(get_parent(), Vector3(global_position.x, 0.1, global_position.z), 1.0)
		velocity.y = maxf(velocity.y, -4.0)
	else:
		_visual.rotation.x = 0.0
		_visual.position.y = 0.0


## Önünde, su yüzünden en çok 1.8 m yukarıda basılacak bir yer varsa üstüne çıkar.
func _try_climb(dir: Vector3) -> bool:
	var f := Vector3(dir.x, 0.0, dir.z).normalized()
	var space := get_world_3d().direct_space_state
	for reach: float in [0.7, 1.05]:
		var p := global_position + f * reach
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 2.6, p.z), Vector3(p.x, -0.5, p.z), 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var at: Vector3 = hit.position
		if (hit.normal as Vector3).y < 0.7 or at.y > 1.85:
			continue
		_climb = {"t": 0.0, "from": global_position, "to": at + f * 0.25}
		_set_swimming(false)
		return true
	return false


# ---------------------------------------------------------------- dalış

static func under(n: Variant) -> bool:
	return is_instance_valid(n) and n is OnFoot and (n as OnFoot).diving


func start_dive() -> void:
	diving = true
	_dive_t = 0.0
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	velocity = Vector3(velocity.x, -3.6, velocity.z)


func end_dive() -> void:
	diving = false
	dive_fast = false
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	_visual.cling_pose("", Vector2.ZERO, 0.0)
	_visual.position = Vector3.ZERO
	_visual.rotation.x = 0.0
	drop_dive_gear()


func _dive_step(delta: float) -> void:
	_dive_t += delta
	var stick := auto_input
	if controls_enabled and stick == Vector2.ZERO:
		stick = Vector2(
			Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left"),
			Input.get_action_strength("brake") - Input.get_action_strength("accelerate"))
	if not controls_enabled:
		stick = Vector2.ZERO
	stick = stick.limit_length(1.0)
	var tilt := clampf((camera.pitch() + 0.22) * 1.2, -1.35, 1.35) if camera else 0.0
	var want := Vector3(stick.x, 0, 0) + Vector3.FORWARD.rotated(Vector3.RIGHT, tilt) * -stick.y
	want = want.rotated(Vector3.UP, camera.yaw if camera else 0.0)
	if controls_enabled:
		want.y += Input.get_action_strength("handbrake") - Input.get_action_strength("look_back")
	want = want.limit_length(1.0)
	dive_fast = controls_enabled and Input.is_action_pressed("sprint") and want.length() > 0.2
	var speed := (DIVE_FAST if dive_fast else DIVE) * (FINS if not _gear.is_empty() else 1.0) * run_k
	if _dive_t > 0.55:
		velocity = velocity.lerp(want * speed, 1.0 - exp(-delta * 2.6))
	var out := DiveSite.rim(global_position.x, global_position.z)
	if out > DiveSite.EDGE:        # çukurun kenarında akıntı içeri iter
		velocity += ((DiveSite.C - global_position) * Vector3(1, 0, 1)).normalized() * (out - DiveSite.EDGE) * 220.0 * delta
	move_and_slide()
	var v := velocity
	var s := clampf(v.length() / DIVE, 0.0, 1.0)
	face_dir(v if Vector2(v.x, v.z).length() > 0.4 else Vector3.ZERO, delta, 5.0)
	# gövde gidilen yöne yatar; durunca hafif öne eğik kalır
	var up := asin(clampf(v.y / maxf(v.length(), 0.01), -1.0, 1.0))
	var lie := lerpf(-0.45, clampf(up, -1.2, 1.1) - PI * 0.5, smoothstep(0.15, 0.7, s))
	_visual.rotation.x = lerp_angle(_visual.rotation.x, lie, 1.0 - exp(-delta * 4.0))
	_visual.position = HEART - _visual.basis * HEART + Vector3.UP * sin(_dive_t * 1.3) * 0.05 * (1.0 - s)
	_visual.cling_pose("dive", Vector2.ZERO, v.length(), 1.0 if not _gear.is_empty() else 0.0)
	animate(delta, 0.0)
	if _dive_t > 1.0 and global_position.y > SWIM_Y - 0.35:
		end_dive()
		BoatRig.splash(get_parent(), Vector3(global_position.x, 0.1, global_position.z), 0.8)


func head_pos() -> Vector3:
	return _visual.head.global_position if is_instance_valid(_visual.head) else global_position + Vector3.UP * 1.6


## Havasız kaldı: can yavaş yavaş biter.
func choke(amount: float) -> void:
	if is_destroyed:
		return
	health -= amount
	if health <= 0.0:
		health = 0.0
		is_destroyed = true
		hurt.emit(amount)
		died.emit()


## Tüp, maske, paletler ve zıpkın; zıpkın düğümü döner (yönünü Dive yazar).
func wear_dive_gear() -> Node3D:
	drop_dive_gear()
	var gun := DiveSite.spawn("zipkin")
	_hang(gun, _visual.hand_r, Vector3.ZERO)
	if _visual.is_rigged():
		_hang(DiveSite.spawn("tup"), _visual.joint(1), Vector3(0, 0.25, 0.1))
		_hang(DiveSite.spawn("maske"), _visual.joint(2), Vector3(0, 0.12, -0.005))
		for k: int in [5, 8]:
			_hang(DiveSite.spawn("palet"), _visual.joint(k), Vector3.ZERO)
	return gun


func _hang(n: Node3D, parent: Node3D, at: Vector3) -> void:
	if parent == null:
		parent = _visual
	n.position = at
	parent.add_child(n)
	_gear.append(n)


func drop_dive_gear() -> void:
	for n in _gear:
		if is_instance_valid(n):
			n.queue_free()
	_gear.clear()


# ---------------------------------------------------------------- serbest düşüş, paraşüt

## Havada araçtan ayrılır: verilen hızla düşmeye başlar.
func skydive(vel: Vector3) -> void:
	sky = true
	velocity = vel
	_heading = atan2(-vel.x, -vel.z) if Vector2(vel.x, vel.z).length() > 1.0 else _visual.rotation.y
	_measure_gap()
	jump_height = gap


func _measure_gap() -> void:
	var p := global_position
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.3, p + Vector3.DOWN * 300.0, 1))
	var top := 0.0 if BoatRig.is_water(p) else -1.0
	if not hit.is_empty():
		top = maxf(top, (hit.position as Vector3).y)
	gap = p.y - top


func open_chute() -> void:
	if chute != null or not sky:
		return
	chute = Parachute.new()
	_visual.add_child(chute)
	Sfx.play("ball", global_position, 2.0, 0.55, 10.0)
	_heading = atan2(-velocity.x, -velocity.z) if Vector2(velocity.x, velocity.z).length() > 1.0 else _heading


func _in_sky(delta: float, dir: Vector3) -> void:
	if not sky:
		skydive(velocity)
	_measure_gap()
	var press := controls_enabled and Input.is_action_just_pressed("handbrake")
	if chute == null:
		velocity.y = maxf(velocity.y - GRAVITY * 0.7 * delta, -FALL_TOP)
		var hv := Vector3(velocity.x, 0.0, velocity.z).lerp(dir * 15.0, 1.0 - exp(-delta * 0.9))
		velocity = Vector3(hv.x, velocity.y, hv.z)
		face_dir(hv, delta, 3.0)
		# yere yaklaşınca kendiliğinden açılır: hızlı düşen daha yüksekte
		var auto := gap < clampf(-velocity.y * 1.15, 12.0, 46.0) and velocity.y < -9.0
		if (press or auto) and gap > CHUTE_MIN:
			open_chute()
	else:
		var brake := controls_enabled and Input.is_action_pressed("handbrake")
		var fast := controls_enabled and Input.is_action_pressed("sprint")
		if dir.length() > 0.1:
			_heading = lerp_angle(_heading, atan2(-dir.x, -dir.z), 1.0 - exp(-delta * 1.8))
		var run := (3.0 + 7.0 * dir.length()) * (0.35 if brake else 1.0)
		var sink := CHUTE_SINK * (0.55 if brake else (1.9 if fast else 1.0))
		var want := Vector3.FORWARD.rotated(Vector3.UP, _heading) * run
		var hv := Vector3(velocity.x, 0.0, velocity.z).lerp(want, 1.0 - exp(-delta * 1.7))
		velocity = Vector3(hv.x, lerpf(velocity.y, -sink, 1.0 - exp(-delta * 3.2)), hv.z)
		_visual.rotation.y = _heading
	var lean := -1.25 if chute == null else -0.1
	_visual.rotation.x = lerpf(_visual.rotation.x, lean, 1.0 - exp(-delta * 4.0))
	_visual.position.y = lerpf(_visual.position.y, 0.7 if chute == null else 0.0, 1.0 - exp(-delta * 4.0))
	animate(delta, 0.0)
	var down := -velocity.y
	move_and_slide()
	if is_on_floor():
		_touch(down)


func _touch(down: float) -> void:
	_end_sky()
	velocity *= 0.3
	Sfx.play("step", global_position, 0.0, 0.7, 6.0)
	if down > SAFE_FALL and not is_destroyed:
		health -= (down - SAFE_FALL) * 5.5
		hurt.emit((down - SAFE_FALL) * 5.5)
		is_down = true
		_down_t = 1.6
		_set_pose(true)
		if health <= 0.0:
			health = 0.0
			is_destroyed = true
			died.emit()
	touched_down.emit(global_position, down)


func _end_sky() -> void:
	sky = false
	if chute != null:
		chute.drop()
	chute = null
	_visual.rotation.x = 0.0
	_visual.position.y = 0.0
