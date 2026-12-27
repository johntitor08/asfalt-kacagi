class_name Dorse
extends RigidBody3D
## Tırın (Vehicle "tir") çektiği yarı römork. Park hâlinde ayaklarının üstünde donmuş durur; bağlanınca ön ucu
## çekicinin tablasına (FIFTH) bir bilya mafsalıyla oturur, arkası kendi tekerlerinin yayları üstünde gider.
## Sabit yön yoktur: virajda içeri keser, geri giderken ters döner, fazla kırılınca makaslar.
## Yerel eksen: ön -Z. Ölçüler tools/blender/tir.py ile AYNI olmalı.

signal bumped(other: Node, impact: float)

const DIR := "res://assets/models/tir/"
const LEN := 10.0
const WID := 2.5
const GROUND := 1.045                        # gövde başlangıcının yerden yüksekliği (Vehicle'ınkiyle aynı)
const PIN := Vector3(0, 0.12, -3.9)          # askı pimi (yerel)
const FIFTH := Vector3(0, 0.12, 1.7)         # çekicideki tabla (yerel)
const AXLES := [2.3, 3.5]
const WHEEL_X := 1.03
const WHEEL_R := 0.5
const REST := 0.45
const SINK := 0.105
const GRIP := 1.35
const BRAKE := 7.5                           # m/sn²: kendi freni
const FOLD := 1.3                            # rad: çekiciyle arasındaki açı bunu geçince mafsal dirençle karşılar

static var _scenes := {}

var kind := "konteyner"
var truck: Vehicle                           # bağlı olduğu çekici (yoksa null)
var slosh := 0.0                             # sıvı yük: yana çalkalanma (m/sn²), Haul açar
var side_g := 0.0                            # yumuşatılmış yanal ivme (m/sn²)
var _joint: PinJoint3D
var _rays: Array[RayCast3D] = []
var _wheels: Array[Node3D] = []
var _roll := 0.0
var _prev := Vector3.ZERO
var _tide := 0.0
var _tide_v := 0.0
var _lamps: StandardMaterial3D
var _glow := -1.0


static func scene(k: String) -> PackedScene:
	if not _scenes.has(k):
		_scenes[k] = load(DIR + k + ".glb")
	return _scenes[k]


static func create(k: String) -> Dorse:
	var d := Dorse.new()
	d.kind = k
	return d


## Pimi verilen noktaya gelen, yaw yönünde (ön -Z) düz duran dorsenin yeri.
static func xf_from_pin(pin: Vector3, yaw: float) -> Transform3D:
	var b := Basis(Vector3.UP, yaw)
	return Transform3D(b, pin - b * PIN)


func _init() -> void:
	mass = 6000.0
	collision_layer = 2
	collision_mask = 1 | 2
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.05, 0.4)
	angular_damp = 0.6
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 4
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.25
	pm.bounce = 0.05
	physics_material_override = pm


func _ready() -> void:
	add_to_group("dorseler")
	body_entered.connect(_on_hit)
	# kasa (çekicinin alçak şasisi altına girebilsin) ve ayakların arkasındaki alçak kısım
	for q: Array in [[Vector3(WID - 0.04, 2.7, LEN), Vector3(0, 1.5, 0)], [Vector3(2.2, 0.55, 5.6), Vector3(0, -0.15, 2.0)]]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = q[0]
		cs.shape = bs
		cs.position = q[1]
		add_child(cs)
	var root := scene(kind).instantiate() as Node3D
	root.rotation.y = PI
	root.position.y = -GROUND
	add_child(root)
	var tyre := {}
	for side: String in ["sol", "sag"]:
		var w := root.get_node("teker-" + side) as MeshInstance3D
		tyre[side] = w.mesh
		w.queue_free()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "cam":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for z: float in AXLES:
		for s: float in [-1.0, 1.0]:
			var ray := RayCast3D.new()
			ray.enabled = false  # yalnızca force_raycast_update ile atılır
			ray.position = Vector3(s * WHEEL_X, -0.2, z)
			ray.target_position = Vector3(0, -(REST + WHEEL_R), 0)
			ray.add_exception(self)
			add_child(ray)
			_rays.append(ray)
			var pivot := Node3D.new()
			pivot.position = Vector3(s * WHEEL_X, -0.2 - (REST - SINK), z)
			add_child(pivot)
			var m := MeshInstance3D.new()
			m.mesh = tyre["sol" if s < 0.0 else "sag"]
			m.rotation.y = PI
			pivot.add_child(m)
			_wheels.append(pivot)
	_lamps = StandardMaterial3D.new()
	_lamps.albedo_color = Color(0.85, 0.06, 0.05)
	_lamps.emission_enabled = true
	_lamps.emission = Color(1.0, 0.08, 0.05)
	for s: float in [-1.0, 1.0]:
		var lm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.27, 0.13, 0.02)
		bm.material = _lamps
		lm.mesh = bm
		lm.position = Vector3(s * 1.02, 0.72 - GROUND, LEN * 0.5 - 0.005)
		add_child(lm)


func hitched() -> bool:
	return is_instance_valid(truck)


## Çekicinin tablasının dünyadaki yeri.
static func fifth_of(v: Vehicle) -> Vector3:
	return v.global_transform * FIFTH


func pin_global() -> Vector3:
	return global_transform * PIN


## Çekiciyle arasındaki açı (rad, -PI..PI): 0 düz.
func fold() -> float:
	return angle_difference(truck.global_rotation.y, global_rotation.y) if hitched() else 0.0


## v bu dorseye bağlanabilecek yerde mi? 1: tam altında, 0: uzak.
func reach(v: Vehicle) -> float:
	var d := fifth_of(v) - pin_global()
	var flat := Vector2(d.x, d.z).length()
	if flat > 1.1 or absf(d.y) > 0.6 or absf(angle_difference(v.global_rotation.y, global_rotation.y)) > 1.0:
		return 0.0
	return 1.0 - flat / 1.1


## Çekiciye bağlar: pim tablaya oturtulur, dorse çözülür.
func hitch(v: Vehicle) -> void:
	truck = v
	v.trailer = self
	add_collision_exception_with(v)
	global_transform = xf_from_pin(fifth_of(v), global_rotation.y)
	reset_physics_interpolation()
	freeze = false
	linear_velocity = v.linear_velocity
	angular_velocity = Vector3.ZERO
	_prev = linear_velocity
	_tide = 0.0
	_tide_v = 0.0
	_make_joint()


func _make_joint() -> void:
	_joint = PinJoint3D.new()
	_joint.top_level = true
	add_child(_joint)
	_joint.global_position = pin_global()
	_joint.node_a = _joint.get_path_to(truck)
	_joint.node_b = _joint.get_path_to(self)


func _drop_joint() -> void:
	if is_instance_valid(_joint):
		remove_child(_joint)
		_joint.queue_free()
	_joint = null


## Çözer; park ederse olduğu yerde ayaklarının üstünde donar.
func release(park := true) -> void:
	_drop_joint()
	if is_instance_valid(truck):
		remove_collision_exception_with(truck)
		if truck.trailer == self:
			truck.trailer = null
	truck = null
	if park:
		freeze = true
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO


## Çekici t'ye taşınıyor (düzeltme, ışınlanma): dorse kendi yönünü koruyarak onunla gider.
func carry_to(t: Transform3D) -> void:
	if not hitched():
		return
	_drop_joint()
	var flat := global_basis.z
	flat.y = 0.0
	var yaw := atan2(flat.x, flat.z) if flat.length() > 0.2 else t.basis.get_euler().y
	var ty := t.basis.get_euler().y
	yaw = ty + clampf(angle_difference(ty, yaw), -1.0, 1.0)
	global_transform = xf_from_pin(t * FIFTH, yaw)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev = Vector3.ZERO
	reset_physics_interpolation()
	_make_joint.call_deferred()


func toppled() -> bool:
	return global_basis.y.y < 0.35


func _physics_process(delta: float) -> void:
	if freeze:
		return
	if not is_instance_valid(truck):
		if _joint != null:
			release(false)
	var up := global_basis.y
	var fwd := -global_basis.z
	var right := global_basis.x
	var acc := (linear_velocity - _prev) / delta
	_prev = linear_velocity
	side_g = lerpf(side_g, clampf(acc.dot(right), -30.0, 30.0), 1.0 - exp(-delta * 6.0))
	var share := mass * 0.62
	var k := share * 9.8 / 4.0 / SINK
	var c := 2.0 * 0.55 * sqrt(k * share / 4.0)
	var grip := GRIP * Weather.grip_mult()
	var stop := 1.0
	if hitched():
		stop = 0.0
		if not truck.controls_enabled or truck.handbrake or truck.is_destroyed:
			stop = 1.0
		elif truck.throttle < -0.05 and truck.forward_speed > 1.0:
			stop = -truck.throttle
		elif truck.throttle > 0.05 and truck.forward_speed < -1.0:
			stop = truck.throttle
	for i in 4:
		var ray := _rays[i]
		ray.force_raycast_update()
		var dist := REST
		if ray.is_colliding():
			var origin := ray.global_position
			var off := origin - global_position
			dist = maxf(origin.distance_to(ray.get_collision_point()) - WHEEL_R, 0.0)
			var vel := linear_velocity + angular_velocity.cross(off)
			var spring := maxf((REST - dist) * k - up.dot(vel) * c, 0.0)
			apply_force(up * spring, off)
			var m := share / 4.0
			var limit := minf(spring, m * 9.8 * 2.5) * grip
			var lat := clampf(-vel.dot(right) * m * 9.0, -limit, limit)
			var lon_v := vel.dot(fwd)
			var lon := -clampf(lon_v * m * 10.0, -BRAKE * m * stop, BRAKE * m * stop) - lon_v * 10.0
			apply_force(right * lat + fwd * lon, off - up * 0.1)
		_wheels[i].position.y = -0.2 - dist
	if slosh > 0.0:  # sıvı: gecikmeli sarkaç gibi yana vurur
		_tide_v += (-_tide * 7.0 - _tide_v * 1.1 - side_g) * delta
		_tide += _tide_v * delta
		_tide = clampf(_tide, -1.6, 1.6)
		apply_force(right * clampf(_tide * slosh, -slosh, slosh) * mass, up * 0.5)
	if hitched():
		_limit_fold(up)


## Makaslama: açı FOLD'u geçince iki gövdeyi birbirinden uzağa iter (kabin dorseye girmesin).
func _limit_fold(up: Vector3) -> void:
	var a := fold()
	var over := absf(a) - FOLD
	if over <= 0.0:
		return
	var rel := (angular_velocity - truck.angular_velocity).dot(up) * signf(a)
	var t := (over * 420000.0 + maxf(rel, 0.0) * 160000.0) * signf(a)
	apply_torque(-up * t)
	truck.apply_torque(up * t)


func _process(delta: float) -> void:
	var v := linear_velocity.dot(-global_basis.z)
	if not freeze and absf(v) > 0.2:
		_roll = fposmod(_roll - v * delta / WHEEL_R, TAU)
		for w in _wheels:
			w.rotation.x = _roll
	var e := 0.5
	if hitched():
		e = 4.0 if truck.braking() else lerpf(0.5, 1.6, DayNightCycle.night)
	if e != _glow:
		_glow = e
		_lamps.emission_energy_multiplier = e


func _on_hit(other: Node) -> void:
	if freeze or other == truck:
		return
	var dv := (_prev - linear_velocity).length()
	if dv > 1.6:
		bumped.emit(other, dv)


func _exit_tree() -> void:
	if is_instance_valid(truck) and truck.trailer == self:
		truck.trailer = null
