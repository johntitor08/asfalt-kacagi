class_name OnFoot
extends Humanoid
## Oyuncunun yaya hâli: kameraya göre WASD, Shift ile koşma, Boşluk ile zıplama.

const WALK := 4.0
const RUN := 7.5

var camera: ChaseCamera
var controls_enabled := true
var run_k := 1.0  # koşu hızı çarpanı (Life: fitness ve yorgunluk)
static var outfit := 0  # gardıropta seçilen kıyafet (LifeData.OUTFITS)
var auto_input := Vector2.ZERO  # testler için
var strafe := false  # nişan alırken: kameranın baktığı yöne dön, yavaş yürü

## Araçtan inme/binme animasyonu bitti (kind: "exit" ya da "enter", ok: yarıda kesilmedi).
signal car_anim_done(kind: String, ok: bool)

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
	m.shirt_color = Color(0.85, 0.15, 0.12)
	m.skin_color = Color(0.8, 0.6, 0.45)
	_player_style(m)
	return m


static func _player_style(m: HumanModel) -> void:
	m.hair_style = HumanModel.HAIR_SHORT
	m.hair_color = Color(0.1, 0.07, 0.05)
	m.long_sleeves = true
	m.shoe_color = Color(0.15, 0.1, 0.07)
	m.pants_color = Color(0.16, 0.22, 0.38)
	m.kenney_id = LifeData.OUTFITS[outfit][1]
	m.shirt_color = LifeData.OUTFITS[outfit][2]


## Oyuncunun görünümü: kırmızı ceket, kot pantolon, koyu kısa saç.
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
	check_vehicle_hits(delta)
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
	var spd := RUN * run_k if Input.is_action_pressed("sprint") else WALK
	if strafe:
		spd = 2.6
	var hv := Vector3(velocity.x, 0.0, velocity.z).lerp(dir * spd, 1.0 - exp(-delta * 10.0))
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		velocity.y = 0.0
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
