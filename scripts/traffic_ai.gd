class_name TrafficAI
extends Node
## Sağ şeritte kavşaktan kavşağa giden sivil sürücü. Kavşakta rastgele yön seçer,
## öndeki araca göre yavaşlar, sıkışınca geri manevra yapar.

var car: Vehicle
var city: City
var from_node: Vector2i
var to_node: Vector2i
var next_node: Vector2i
var cruise_speed := 11.0
var stuck_limit := 3.0
var wants_despawn := false
var held := false            # sürücü dışarıda ya da inmek üzere (RoadRage): araç frenli bekler

var _mood := ""               # üstüne biri çıktı (CarSurf): "dur" durup inmesini bekler, "kac" silkelemeye çalışır
var _mood_t := 0.0

var _rng := RandomNumberGenerator.new()
var _stuck := 0.0
var _reverse := 0.0
var _flipped := 0.0


func setup(c: Vehicle, cty: City, a: Vector2i, b: Vector2i) -> void:
	car = c
	city = cty
	from_node = a
	to_node = b
	_rng.randomize()
	cruise_speed = _rng.randf_range(9.0, 13.0)
	next_node = _pick_next(a, b)


func _ready() -> void:
	process_physics_priority = -1


func _physics_process(delta: float) -> void:
	if car.is_destroyed:
		car.throttle = 0.0
		return
	if held:
		car.throttle = 0.0
		car.steer_input = 0.0
		car.handbrake = true
		return
	var want := cruise_speed * Weather.ai_speed()
	if _mood != "":
		_mood_t += delta
		if _mood == "dur":
			want = 0.0 if _mood_t < 5.0 else want
		else:
			want *= 1.65
	_drive_lane(delta, want)
	if _mood == "kac" and _mood_t < 9.0 and car.forward_speed > 5.0:
		car.steer_input = clampf(car.steer_input + sin(_mood_t * 4.2) * 0.3, -1.0, 1.0)
	elif _mood != "" and _mood_t > 9.0:
		_mood = ""


func shake_off(mood: String) -> void:
	_mood = mood
	_mood_t = 0.0


func calm_down() -> void:
	_mood = ""


func _pick_next(prev: Vector2i, cur: Vector2i) -> Vector2i:
	var straight := cur + (cur - prev)
	var choices: Array[Vector2i] = []
	for n in city.neighbors(cur):
		if n != prev:
			choices.append(n)
	if choices.is_empty():
		return prev
	if choices.has(straight) and _rng.randf() < 0.5:
		return straight
	return choices[_rng.randi() % choices.size()]


func _advance() -> void:
	from_node = to_node
	to_node = next_node
	next_node = _pick_next(from_node, to_node)


## Aracın bulunduğu yere göre şeridi yeniden belirler (kovalamaca sonrası devriyeye dönüş vb.).
func relocate() -> void:
	var ends := city.segment_ends(car.global_position)
	var a: Vector2i = ends[0]
	var b: Vector2i = ends[1]
	if a == b:
		var nb := city.neighbors(a)
		b = nb[_rng.randi() % nb.size()]
	var fwd := -car.global_transform.basis.z
	if (city.node_pos(b) - city.node_pos(a)).dot(fwd) < 0.0:
		var tmp := a
		a = b
		b = tmp
	from_node = a
	to_node = b
	next_node = _pick_next(a, b)


func _drive_lane(delta: float, speed_target: float) -> void:
	var a := city.node_pos(from_node)
	var seg := city.node_pos(to_node) - a
	var seg_len := seg.length()
	var dir := seg / seg_len
	var right := dir.cross(Vector3.UP)
	var rel := car.global_position - a
	var along := rel.dot(dir)
	if absf(rel.dot(right)) > City.BLOCK * 0.5 or along < -City.BLOCK * 0.3 or along > seg_len + City.BLOCK * 0.3:
		relocate()
		return
	var remaining := seg_len - along
	if remaining < City.ROAD_W * 0.5 + 2.0:
		_advance()
		return

	var look := clampf(along + 9.0 + maxf(car.forward_speed, 0.0) * 0.4, 0.0, seg_len + 6.0)
	_steer_to(a + dir * look + right * City.LANE)

	var desired := speed_target
	if City.on_highway(from_node, to_node):
		desired *= 1.7  # Poyraz Yolu: kavşaksız, hızlı
	var turning := (next_node - to_node) != (to_node - from_node)
	if turning and remaining < 25.0:
		desired = minf(desired, 6.5)
	var obs := car.obstacle_distance()
	if obs < 12.0:
		desired = minf(desired, maxf((obs - 4.0) * 1.2, 0.0))
	_speed_to(desired)
	_check_stuck(delta, desired)


func _steer_to(target: Vector3) -> float:
	var local := car.global_transform.affine_inverse() * target
	var ang := atan2(local.x, -local.z)
	car.steer_input = clampf(ang * 2.2, -1.0, 1.0)
	return ang


func _speed_to(desired: float) -> void:
	car.handbrake = false
	if desired <= 0.5:
		car.throttle = -1.0 if car.forward_speed > 0.8 else 0.0
		car.handbrake = car.forward_speed <= 0.8
		return
	car.throttle = clampf((desired - car.forward_speed) * 0.35, -1.0, 1.0)


## Sıkıştıysa kısa bir süre ters direksiyonla geri gider. true dönerse girdiler ezildi.
func _check_stuck(delta: float, desired: float) -> bool:
	if car.global_transform.basis.y.y < 0.4:
		_flipped += delta
		if _flipped > 4.0:
			wants_despawn = true
	else:
		_flipped = 0.0
	if _reverse > 0.0:
		_reverse -= delta
		car.throttle = -0.8
		car.handbrake = false
		car.steer_input = -car.steer_input
		return true
	if desired > 3.0 and absf(car.forward_speed) < 0.8:
		_stuck += delta
	else:
		_stuck = maxf(_stuck - delta, 0.0)
	if _stuck > stuck_limit:
		_stuck = 0.0
		_reverse = 1.4
	return false
