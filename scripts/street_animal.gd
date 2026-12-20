class_name StreetAnimal
extends Node3D
## Sokak kedisi ya da köpeği (fiziksiz): evinin çevresindeki kaldırımda gezer, oturur, yaklaşan araçtan ve
## silah sesinden kaçar (hiçbir zaman ezilmez), yanından koşarak geçene kedi ürker. Simit verilince bir süre
## oyuncunun peşinden gelir.

const WALK := 0.9
const RUN := 6.5
const FOLLOW_TIME := 90.0
const CAT_COATS := [[Color(0.82, 0.5, 0.22), Color(0.95, 0.88, 0.78)], [Color(0.45, 0.43, 0.42), Color(0.3, 0.28, 0.27)],
	[Color(0.13, 0.12, 0.13), Color(0.2, 0.19, 0.2)], [Color(0.93, 0.91, 0.87), Color(0.85, 0.6, 0.35)], [Color(0.55, 0.42, 0.3), Color(0.35, 0.25, 0.17)]]
const DOG_COATS := [[Color(0.78, 0.6, 0.38), Color(0.94, 0.87, 0.74)], [Color(0.2, 0.18, 0.17), Color(0.7, 0.5, 0.3)],
	[Color(0.88, 0.85, 0.8), Color(0.5, 0.36, 0.25)], [Color(0.5, 0.33, 0.2), Color(0.85, 0.75, 0.6)]]

var dog := false
var friend := -1          # StreetLife.FRIENDS sırası; -1: adsız sokak hayvanı
var home := Vector3.ZERO
var along := Vector3.RIGHT  # kaldırım boyunca yön; gezinti bu çizgidedir
var reach := 6.0
var coat := 0
var state := "dur"        # dur / otur / yuru / kac / izle / sevil
var target: Node3D        # izlenen ya da bakılan oyuncu
var follow_t := 0.0
var speed := 0.0

var _model: Node3D
var _head: Node3D
var _tail: Node3D
var _legs: Array[Node3D] = []
var _t := 0.0
var _phase := 0.0
var _goal := Vector3.ZERO
var _scan := 0.0
var _flee_dir := Vector3.ZERO
var _sit_k := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	add_to_group("sokak_hayvani")
	var coats: Array = DOG_COATS if dog else CAT_COATS
	var c: Array = coats[coat % coats.size()]
	_model = StreetKit.spawn("kopek" if dog else "kedi", c[0], c[1], 90.0)
	add_child(_model)
	_head = StreetKit.part(_model, "kafa")
	_tail = StreetKit.part(_model, "kuyruk")
	for k in 4:
		_legs.append(StreetKit.part(_model, "bacak_%d" % k))
	_model.rotation.y = _rng.randf() * TAU
	_goal = global_position
	_pick()


func fleeing() -> bool:
	return state == "kac"


func flee(from: Vector3, t := 2.0) -> void:
	_flee_dir = global_position - from
	_flee_dir.y = 0.0
	if _flee_dir.length() < 0.05:
		_flee_dir = along
	# evinin çizgisi boyunca kaçar: yola ya da duvara dalmaz
	var d := _flee_dir.dot(along)
	_flee_dir = (along * (signf(d) if absf(d) > 0.01 else 1.0)).normalized()
	state = "kac"
	_t = t


func pet() -> void:
	state = "sevil"
	_t = 2.2
	Sfx.play("bark" if dog else "meow", global_position, -4.0, _rng.randf_range(0.92, 1.12), 5.0)


func feed() -> void:
	follow_t = FOLLOW_TIME
	state = "izle"


## Sırada ne yapacağını seçer.
func _pick() -> void:
	if follow_t > 0.0:
		state = "izle"
		return
	var r := _rng.randf()
	if r < 0.4:
		state = "otur"
		_t = _rng.randf_range(4.0, 12.0)
	elif r < 0.6:
		state = "dur"
		_t = _rng.randf_range(1.5, 4.0)
	else:
		state = "yuru"
		_goal = home + along * _rng.randf_range(-reach, reach)
		_t = 14.0


static func ground_y(p: Vector3) -> float:
	var h := City.ROAD_W * 0.5
	var fx := fposmod(p.x, City.BLOCK)
	var fz := fposmod(p.z, City.BLOCK)
	return City.CURB_H if fx > h and fx < City.BLOCK - h and fz > h and fz < City.BLOCK - h else 0.0


func _physics_process(delta: float) -> void:
	_t -= delta
	follow_t = maxf(follow_t - delta, 0.0)
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.15
		_watch()
	var dir := Vector3.ZERO
	var want := 0.0
	match state:
		"kac":
			dir = _flee_dir
			want = RUN
		"yuru":
			dir = _goal - global_position
			want = WALK if follow_t <= 0.0 else 2.0
			dir.y = 0.0
			if dir.length() < 0.25:
				_pick()
				want = 0.0
		"izle":
			if follow_t <= 0.0 or not is_instance_valid(target):
				home = global_position
				_pick()
			else:
				dir = target.global_position - global_position
				dir.y = 0.0
				var d := dir.length()
				want = 0.0 if d < 1.9 else clampf((d - 1.4) * 1.8, 1.2, 8.5)
	if _t <= 0.0 and state != "izle":
		if state == "kac":
			home = global_position if follow_t > 0.0 else home
		_pick()
	speed = move_toward(speed, want, delta * 14.0)
	if want > 0.0 and dir.length() > 0.01:
		dir = _steer(dir.normalized())
		_model.rotation.y = lerp_angle(_model.rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-delta * 9.0))
		global_position += dir * speed * delta
	var p := global_position
	global_position.y = lerpf(p.y, ground_y(p), 1.0 - exp(-delta * 14.0))
	_animate(delta)


## Duvara ya da tezgâha gelince yana kayar.
func _steer(dir: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 0.35
	for a: float in [0.0, 0.7, -0.7, 1.4, -1.4]:
		var d := dir.rotated(Vector3.UP, a)
		var q := PhysicsRayQueryParameters3D.create(from, from + d * 0.9)
		q.collision_mask = 1 | 2
		if space.intersect_ray(q).is_empty():
			return d
	return Vector3.ZERO


## Üstüne gelen araç ya da yanında koşan insan var mı?
func _watch() -> void:
	if state == "kac":
		return
	for v in Vehicle.fast_ones(get_tree()):
		if not is_instance_valid(v):
			continue
		var vel := v.velocity_now()
		var to := global_position - v.global_position
		to.y = 0.0
		if vel.length() < 2.5 or to.length() > 6.0 + vel.length() * 0.8:
			continue
		var f := vel.normalized()
		var ahead := to.dot(f)
		if ahead > 0.0 and (to - f * ahead).length() < 2.4:
			flee(v.global_position, 1.4)
			return
	var w := target as OnFoot
	if not dog and follow_t <= 0.0 and state != "sevil" and is_instance_valid(w):
		if w.velocity.length() > 5.5 and w.global_position.distance_to(global_position) < 3.2:
			flee(w.global_position, 1.6)


func _animate(delta: float) -> void:
	_phase += delta * speed * (5.5 if dog else 9.0)
	var amp := clampf(speed / 2.0, 0.0, 1.0) * (0.5 + 0.06 * speed)
	var gallop := speed > 3.5
	for k in 4:
		var off := (PI if k >= 2 else 0.0) if gallop else (PI if k == 0 or k == 3 else 0.0)
		_legs[k].rotation.x = sin(_phase + off) * amp
	_sit_k = move_toward(_sit_k, 1.0 if (state == "otur" or (state == "izle" and speed < 0.1)) else 0.0, delta * 3.0)
	var s := smoothstep(0.0, 1.0, _sit_k)
	_model.rotation.x = -0.5 * s
	_model.position.y = (-0.1 if dog else -0.055) * s
	if s > 0.0:
		for k in [2, 3]:
			_legs[k].rotation.x = lerpf(_legs[k].rotation.x, -1.0, s)
		for k in [0, 1]:
			_legs[k].rotation.x = lerpf(_legs[k].rotation.x, 0.5, s)
	var wag := 9.0 if dog and (state == "sevil" or state == "izle") else 2.0
	_tail.rotation.y = sin(Time.get_ticks_msec() * 0.001 * wag) * (0.6 if wag > 5.0 else 0.3)
	# baş: yakındaki oyuncuya döner; sevilirken keyifle sallanır
	var hy := 0.0
	var hx := 0.45 * s
	if is_instance_valid(target) and target.global_position.distance_to(global_position) < 6.0 and state != "kac":
		var to := _model.global_basis.orthonormalized().inverse() * (target.global_position - global_position)
		hy = clampf(atan2(to.x, to.z), -1.0, 1.0)
		hx -= 0.25
	if state == "sevil":
		hx += sin(_t * 9.0) * 0.18
	_head.rotation.y = lerpf(_head.rotation.y, hy, 1.0 - exp(-delta * 6.0))
	_head.rotation.x = lerpf(_head.rotation.x, hx, 1.0 - exp(-delta * 8.0))
