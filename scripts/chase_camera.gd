class_name ChaseCamera
extends Node3D
## Araçtayken aracı arkadan izler (fareyle etrafa bakılabilir, 1.5 sn sonra geri hizalanır).
## Yayayken fare/sağ çubuk ile serbest omuz kamerası. SpringArm sayesinde binalara girmez.

const CAR_PITCH := -0.227  # ~ -13 derece
const AIR_PITCH := -0.3     # helikopterde biraz daha yukarıdan: aşağısı görünsün

const PITCH_UP := 1.05  # en çok bu kadar yukarı bakılır (60°): tepedeki helikoptere nişan alınabilsin
var target: Node3D
var yaw := 0.0
var aim_mode := false   # yayayken sağ tık: omuz üstü yakın nişan kamerası
var showcase := false   # ana menü: hedefin etrafında yavaşça döner
var focus_on := false    # sokak oyunu: kamera sabit bir noktaya (focus_xf) kayar
var focus_xf := Transform3D()
var focus_rate := 7.0    # kaymanın hızı; INF: gecikmeden (lunapark)
var focus_fov := 50.0
var _focused := false
var _aim_k := 0.0
var _pitch := CAR_PITCH
var _arm: SpringArm3D
var _cam: Camera3D
var _shake := 0.0
var _mouse_idle := 10.0
var _under := false      # dalgıcı izliyor


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_arm = SpringArm3D.new()
	_arm.spring_length = 7.0
	_arm.margin = 0.4
	_arm.collision_mask = 1 | City.WATER_LAYER  # araçları değil, yalnızca binaları dikkate al
	_arm.rotation.x = CAR_PITCH
	var sh := SphereShape3D.new()
	sh.radius = 0.35
	_arm.shape = sh
	add_child(_arm)
	_cam = Camera3D.new()
	_cam.far = 1500.0
	_cam.fov = 70.0
	_cam.current = true
	_arm.add_child(_cam)


func set_target(t: Node3D) -> void:
	if is_instance_valid(target) and target is CollisionObject3D:
		_arm.remove_excluded_object((target as CollisionObject3D).get_rid())
	target = t
	if t is CollisionObject3D:
		_arm.add_excluded_object((t as CollisionObject3D).get_rid())
	if t is Vehicle:
		var fwd := -t.global_transform.basis.z
		yaw = atan2(-fwd.x, -fwd.z)
		_mouse_idle = 10.0
	else:
		_pitch = -0.3


## Bakışın yukarı/aşağı açısı (dalgıç baktığı yöne yüzer).
func pitch() -> float:
	return _pitch


func take_view() -> void:
	_cam.make_current()


func add_shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel := (event as InputEventMouseMotion).relative
		if showcase:
			return
		var sens := (0.6 if aim_mode else 1.0) * Settings.mouse_sens
		yaw -= rel.x * 0.004 * sens
		_pitch = clampf(_pitch - rel.y * 0.003 * sens, -1.1, PITCH_UP)
		_mouse_idle = 0.0


func _process(delta: float) -> void:
	if not is_instance_valid(target):
		return
	if focus_on:
		if not _focused:
			_focused = true
			_arm.set_physics_process_internal(false)
			_cam.h_offset = 0.0
			_cam.v_offset = 0.0
		_cam.global_transform = _cam.global_transform.orthonormalized().interpolate_with(focus_xf, 1.0 - exp(-delta * focus_rate)) if focus_rate < INF else focus_xf
		_cam.fov = lerpf(_cam.fov, focus_fov, 1.0 - exp(-delta * 6.0))
		if focus_rate == INF and _shake > 0.0:
			_shake = maxf(_shake - delta * 2.0, 0.0)
			_cam.global_position += _cam.global_basis * Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * _shake * 0.12
		return
	if _focused:
		_focused = false
		focus_rate = 7.0
		focus_fov = 50.0
		_cam.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0, _arm.spring_length))
		_arm.set_physics_process_internal(true)
	var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if absf(rx) > 0.2 or absf(ry) > 0.2:
		yaw -= rx * 2.5 * delta
		_pitch = clampf(_pitch - ry * 1.5 * delta, -1.1, PITCH_UP)
		_mouse_idle = 0.0
	_mouse_idle += delta

	var t := target.get_global_transform_interpolated()
	if showcase:
		yaw += delta * 0.09
		_pitch = lerpf(_pitch, -0.3, 1.0 - exp(-delta * 2.0))
		global_position = t.origin + Vector3.UP * 1.5
		_cam.fov = lerpf(_cam.fov, 62.0, 1.0 - exp(-delta * 2.0))
		_arm.spring_length = lerpf(_arm.spring_length, 11.0, 1.0 - exp(-delta * 2.0))
		_mouse_idle = 0.0
	elif target is Vehicle:
		var car := target as Vehicle
		var rest := CAR_PITCH if car.air == null else AIR_PITCH
		if car.trailer:  # dorsenin üstünden; geri giderken daha yukarıdan
			rest = -0.62 if car.forward_speed < -0.3 else -0.38
		var fwd := -t.basis.z
		var desired := atan2(-fwd.x, -fwd.z)
		if Input.is_action_pressed("look_back"):
			yaw = desired + PI
			_pitch = rest
		elif _mouse_idle > 1.5:
			yaw = lerp_angle(yaw, desired, 1.0 - exp(-delta * 5.0))
			_pitch = lerpf(_pitch, rest, 1.0 - exp(-delta * 4.0))
		# büyük araçlarda (minibüs, kamyon) kamera daha yüksek ve uzak
		var cs: Vector4 = car.spec.col
		var size_k := clampf(float(car.spec.len) / 4.4, 1.0, 1.8) if car.moto == null else 0.72
		if car.boat:
			size_k *= 1.12
		elif car.air:  # kuyruğu uzun
			size_k = 1.85 if car.type == "heli" else 2.0
		elif car.trailer:
			size_k = 2.6
		global_position = t.origin + Vector3.UP * (1.4 + maxf(cs.y - 1.1, 0.0) * 0.8)
		var k := clampf(car.linear_velocity.length() / 45.0, 0.0, 1.0)
		_cam.fov = lerpf(_cam.fov, lerpf(68.0, 86.0, k), 1.0 - exp(-delta * 3.0))
		_arm.spring_length = lerpf(_arm.spring_length, lerpf(6.5, 8.0, k) * size_k, 1.0 - exp(-delta * 4.0))
	elif target.has_meta("cam_len"):  # havaray vagonu: model +Z'ye bakar
		var fwd := t.basis.z
		var desired := atan2(-fwd.x, -fwd.z)
		if Input.is_action_pressed("look_back"):
			yaw = desired + PI
		elif _mouse_idle > 1.5:
			yaw = lerp_angle(yaw, desired, 1.0 - exp(-delta * 3.0))
			_pitch = lerpf(_pitch, -0.32, 1.0 - exp(-delta * 3.0))
		global_position = t.origin + Vector3.UP * float(target.get_meta("cam_up"))
		_cam.fov = lerpf(_cam.fov, 72.0, 1.0 - exp(-delta * 3.0))
		_arm.spring_length = lerpf(_arm.spring_length, float(target.get_meta("cam_len")), 1.0 - exp(-delta * 4.0))
	elif OnFoot.on_skis(target):  # kayakçının arkasından; yokuş aşağı bakar, hızlandıkça açılır
		var w := target as OnFoot
		_aim_k = 0.0
		var v := w.velocity
		var flat := Vector2(v.x, v.z).length()
		if flat > 2.5 or not w.is_down:
			var desired := atan2(-v.x, -v.z) if flat > 2.5 else w.ski_heading()
			if Input.is_action_pressed("look_back"):
				yaw = desired + PI
				_pitch = lerpf(_pitch, clampf(SkiSite.fall(t.origin) - 0.16, -0.05, 0.35), 1.0 - exp(-delta * 9.0))   # yamacın yukarısı
			elif _mouse_idle > 1.0:
				yaw = lerp_angle(yaw, desired, 1.0 - exp(-delta * (2.0 if w.ski_air else 4.5)))
				_pitch = lerpf(_pitch, clampf(-SkiSite.fall(t.origin) - 0.2, -0.8, -0.1), 1.0 - exp(-delta * 2.5))
		var k := clampf(flat / 28.0, 0.0, 1.0)
		global_position = t.origin + Vector3.UP * 1.5
		_cam.fov = lerpf(_cam.fov, lerpf(68.0, 88.0, k), 1.0 - exp(-delta * 3.0))
		_arm.spring_length = lerpf(_arm.spring_length, lerpf(4.8, 6.4, k) + (1.2 if w.ski_air else 0.0), 1.0 - exp(-delta * 3.0))
	elif target is OnFoot and (target as OnFoot).diving:
		_aim_k = 0.0
		global_position = Vector3(t.origin.x, minf(t.origin.y + 1.75, -0.55), t.origin.z)  # dalgıç nişangâhın altında kalsın
		_cam.fov = lerpf(_cam.fov, 72.0, 1.0 - exp(-delta * 5.0))
		_arm.spring_length = lerpf(_arm.spring_length, 4.6, 1.0 - exp(-delta * 5.0))
	else:
		_aim_k = move_toward(_aim_k, 1.0 if aim_mode else 0.0, delta * 6.0)
		global_position = t.origin + Vector3.UP * (lerpf(1.6, 1.55, _aim_k) + (0.9 * (target as OnFoot).far_view if target is OnFoot else 0.0))
		_cam.fov = lerpf(_cam.fov, lerpf(70.0, 52.0, _aim_k), 1.0 - exp(-delta * 8.0))
		_arm.spring_length = lerpf(_arm.spring_length, lerpf(_foot_arm(), 2.3, _aim_k), 1.0 - exp(-delta * 8.0))
	if _pitch > 0.0 and not showcase:  # yukarı bakarken (helikoptere nişan) kamera yere ve aracın içine girmesin
		global_position += Vector3.UP * _pitch * (2.6 if target is Vehicle else 0.5)
	rotation = Vector3(0.0, yaw, 0.0)
	_arm.rotation.x = _pitch
	var dive := target is OnFoot and (target as OnFoot).diving
	if dive:  # kamera suyun altında kalsın
		_arm.rotation.x = maxf(_pitch, -asin(clampf((-0.45 - global_position.y) / _arm.spring_length, -1.0, 1.0)))
	if dive != _under:
		_under = dive
		_arm.collision_mask = 1 if dive else (1 | City.WATER_LAYER)
		_cam.far = 170.0 if dive else 1500.0

	var shoulder := 0.0 if target is Vehicle else maxf(_aim_k * 0.75, clampf((_pitch - 0.25) * 2.2, 0.0, 1.0))  # yukarı bakınca kafa görüşü kapatmasın
	var roll := 0.0
	if target is Vehicle and (target as Vehicle).moto and not showcase:
		roll = (target as Vehicle).moto.lean * 0.16 if not (target as Vehicle).moto.fallen else 0.0
	_cam.rotation.z = lerpf(_cam.rotation.z, roll, 1.0 - exp(-delta * 8.0))  # motosiklette ufuk hafifçe yatar
	if _shake > 0.0:
		_shake = maxf(_shake - delta * 2.0, 0.0)
		_cam.h_offset = shoulder + randf_range(-1.0, 1.0) * _shake * 0.3
		_cam.v_offset = randf_range(-1.0, 1.0) * _shake * 0.3
	else:
		_cam.h_offset = shoulder
		_cam.v_offset = 0.0


## Yayada kamera uzaklığı: serbest düşüşte ve giden aracın üstünde geriden bakar.
func _foot_arm() -> float:
	var w := target as OnFoot
	if w == null:
		return 4.0
	if w.sky:
		return 9.0
	return 6.4 if w.surf and w.surf.riding() else 4.0 + 3.4 * w.far_view


## Ekranın ortasından (nişangâhtan) çıkan ışın: [başlangıç, yön].
func aim_ray() -> Array[Vector3]:
	var c := get_viewport().get_visible_rect().size * 0.5
	return [_cam.project_ray_origin(c), _cam.project_ray_normal(c)]


## Hafif geri tepme: kamerayı biraz yukarı kaldırır.
func kick(amount: float) -> void:
	_pitch = clampf(_pitch + amount, -1.1, PITCH_UP)
