class_name Shark
extends Node3D
## Köpekbalığı: batığın çevresinde dolanır. Yakınındaki dalgıcı fark edince önce çevresinde döner, sonra atılıp
## ısırır ve uzaklaşır. Aynı anda yalnızca biri avlanır (Dive.hunter). Zıpkın yiyince kaçar, bir süre dönmez.
## Batığın içine ya da kayanın arkasına giremez: arada engel varsa atılmaz.

enum { GEZ, CEMBER, SALDIR, KAC }

const NOTICE := 21.0
const NOTICE_NIGHT := 28.0
const CRUISE := 2.7
const CIRCLE := 4.8
const CHARGE := 8.4
const FLEE := 7.0
const RING := 8.0
const REACH := 1.25                      # çenenin ucundan
const BITE := 24.0

var dive: Dive
var state := GEZ
var vel := Vector3.FORWARD
var hurt_t := 0.0
var _angle := 0.0
var _spin := 1.0
var _t := 0.0
var _left := 0.0
var _jaw := 0.0
var _tail := 0.0
var _los := false
var _los_t := 0.0
var _model: Node3D
var _j := {}


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_model = DiveSite.spawn("kopekbaligi")
	add_child(_model)
	for n: String in ["kuyruk1", "kuyruk2", "cene"]:
		_j[n] = _model.find_child(n, true, false)


func start(angle: float, spin: float) -> void:
	state = GEZ
	_angle = angle
	_spin = spin
	hurt_t = 0.0
	position = _path(angle)
	vel = (_path(angle + 0.1 * spin) - position).normalized() * CRUISE


func _path(a: float) -> Vector3:
	var x := DiveSite.C.x + DiveSite.WRECK.x + cos(a) * 32.0
	var z := DiveSite.C.z + DiveSite.WRECK.y + sin(a) * 30.0
	return Vector3(x, maxf(-13.0 + sin(a * 2.0) * 3.5, DiveSite.floor_y(x, z) + 3.0), z)


## Zıpkının değebileceği gövde noktaları.
func spots() -> Array[Vector3]:
	var f := -global_basis.z
	return [global_position + f * 1.2, global_position, global_position - f * 1.1]


func mouth() -> Vector3:
	return global_position - global_basis.z * 1.7


func hit() -> void:
	hurt_t = 0.6
	_run(_rand(26.0, 34.0))
	dive.calm = maxf(dive.calm, 26.0)


func _rand(a: float, b: float) -> float:
	return dive.rng.randf_range(a, b)


func _run(secs: float) -> void:
	state = KAC
	_left = secs
	if dive.hunter == self:
		dive.hunter = null
	var away := global_position - dive.center()
	_angle = atan2(away.z, away.x)


func calm_down() -> void:
	if state == CEMBER or state == SALDIR:
		_run(5.0)


func step(delta: float, prey: bool) -> void:
	_t += delta
	hurt_t = maxf(hurt_t - delta, 0.0)
	_left -= delta
	var at := global_position
	var me := dive.center()
	var d := at.distance_to(me)
	_los_t -= delta
	if _los_t <= 0.0:
		_los_t = 0.2
		_los = prey and d < 40.0 and get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, me, 1)).is_empty()
	var want := Vector3.ZERO
	var speed := CRUISE
	var turn := 1.5
	var open := 0.0
	if not prey:
		calm_down()
	match state:
		GEZ:
			_angle += delta * CRUISE / 31.0 * _spin
			want = _path(_angle + 0.16 * _spin) - at
			speed = CRUISE if want.length() < 9.0 else CIRCLE
			if prey and _los and dive.hunter == null and dive.calm <= 0.0 and d < lerpf(NOTICE, NOTICE_NIGHT, DayNightCycle.night):
				state = CEMBER
				dive.hunter = self
				_left = _rand(4.5, 7.0)
				dive.warn()
		CEMBER:
			var o := (at - me) * Vector3(1, 0, 1)
			o = (o.normalized() if o.length() > 0.5 else Vector3.RIGHT).rotated(Vector3.UP, 0.6 * _spin)
			want = me + o * RING + Vector3.UP * 0.8 - at
			speed = CIRCLE
			turn = 2.4
			if _left <= 0.0:
				if _los:
					state = SALDIR
					_left = 3.6
					Sfx.play("shark", at, 2.0, 1.0, 16.0)
				else:
					_left = 1.0
			if d > 34.0:
				_run(4.0)
				dive.calm = maxf(dive.calm, 6.0)
		SALDIR:
			want = me - at
			speed = CHARGE
			turn = 3.4
			open = smoothstep(9.0, 3.0, d)
			if mouth().distance_to(me) < REACH:
				dive.bitten(self)
				dive.calm = _rand(12.0, 20.0) * lerpf(1.0, 0.65, DayNightCycle.night)
				_run(6.0)
			elif _left <= 0.0:
				dive.calm = _rand(7.0, 12.0)
				_run(4.0)
		KAC:
			want = _path(_angle) - at
			speed = FLEE
			turn = 2.2
			if want.length() < 5.0:
				_angle += delta * 0.4 * _spin
				speed = CRUISE
			if _left <= 0.0:
				state = GEZ
	var dir := want.normalized()
	var low := DiveSite.floor_y(at.x, at.z) + 1.6
	if at.y < low + 1.4:
		dir.y = maxf(dir.y, (low + 1.4 - at.y) * 0.7)
	if at.y > -2.6:
		dir.y = minf(dir.y, -0.4)
	var hull := Vector2(at.x - DiveSite.C.x, at.z - DiveSite.C.z) - DiveSite.WRECK  # geminin içinden geçmesin
	if at.y < -13.0 and absf(hull.x) < 7.5 and absf(hull.y) < 21.0:
		dir.y = maxf(dir.y, 0.5 if state == SALDIR else 1.2)
	var cur := vel.normalized()
	var nd := cur.slerp(dir.normalized(), 1.0 - exp(-delta * turn)) if cur.dot(dir) > -0.98 else (cur + Vector3(cur.z, 0, -cur.x) * delta * 4.0).normalized()
	vel = nd * lerpf(vel.length(), speed, 1.0 - exp(-delta * 2.2))
	position += vel * delta
	position.y = clampf(position.y, low, -1.4)
	var roll := clampf(cur.cross(nd).y / maxf(delta, 0.001) * 0.3, -0.6, 0.6)
	if absf(nd.y) < 0.98:
		basis = Basis.looking_at(nd, Vector3.UP) * Basis(Vector3.BACK, roll)
	_tail += delta * (2.2 + vel.length() * 1.15)
	var sway := sin(_tail)
	(_j["kuyruk1"] as Node3D).rotation.y = sway * 0.2 + roll * 0.4
	(_j["kuyruk2"] as Node3D).rotation.y = sin(_tail - 0.9) * 0.42 + roll * 0.4
	_model.rotation.y = -sway * 0.05
	_jaw = lerpf(_jaw, open, 1.0 - exp(-delta * 10.0))
	(_j["cene"] as Node3D).rotation.x = -_jaw * 0.6
