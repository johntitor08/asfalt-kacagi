class_name DerbyAI
extends Node
## Hurda Arenası'ndaki rakip sürücü. İki işi dönüşümlü yapar: "hucum" (bir kurban seçip gideceği yeri önden
## hesaplayarak üstüne sürer) ve "acil" (vurunca ya da araçlar birbirine dolanınca geri çıkıp sahanın boş
## bir yerine açılır, hızını toplar). Yoksa araçlar itişip durur, sert çarpışma olmaz.

var car: Vehicle
var derby: Derby
var bias := 0.0          # oyuncuyu seçme isteği (lige göre artar)
var held := true         # geri sayım
var target: Vehicle
var mode := "hucum"

var _rng := RandomNumberGenerator.new()
var _t := 0.0            # bu işte geçen süre
var _limit := 5.0
var _back := 0.0         # kalan geri gitme süresi
var _back_steer := 0.0
var _slow := 0.0
var _way := Vector3.ZERO


func _ready() -> void:
	process_physics_priority = -1
	_rng.randomize()
	_limit = _rng.randf_range(4.0, 7.0)


## Çarptı: geri çekilip açılır.
func on_hit() -> void:
	if mode == "hucum" and _t > 0.4:
		_open_up()


func _charge() -> void:
	mode = "hucum"
	_t = 0.0
	_slow = 0.0
	_limit = _rng.randf_range(4.0, 7.0)
	target = _pick()


func _open_up() -> void:
	mode = "acil"
	_t = 0.0
	_slow = 0.0
	_limit = _rng.randf_range(2.6, 4.0)
	_way = _free_point()
	var local := car.global_transform.affine_inverse() * _way
	_back = 0.0
	if local.z > -4.0 or _blocked():  # yol önünde değil: önce geri çıkıp burnunu çevirir
		_back = _rng.randf_range(0.7, 1.4)
		_back_steer = -signf(local.x) * _rng.randf_range(0.5, 1.0)


func _blocked() -> bool:
	return car.obstacle_distance() < 5.0 or ArenaSite.rim(car.global_position - car.global_basis.z * 5.0) < 1.5


## Öteki araçlardan uzak, kendisine 13-34 m uzaklıkta bir yer.
func _free_point() -> Vector3:
	var best := ArenaSite.CENTER
	var bs := -INF
	for k in 10:
		var a := _rng.randf() * TAU
		var p := ArenaSite.CENTER + Vector3(cos(a) * _rng.randf_range(10.0, 26.0), 0, sin(a) * _rng.randf_range(6.0, 16.5))
		var d := p.distance_to(car.global_position)
		if d < 13.0 or d > 34.0:
			continue
		var s := 0.0
		for v: Vehicle in derby.fighters():
			if v != car:
				s += minf(v.global_position.distance_to(p), 20.0)
		s /= maxf(derby.fighters().size() - 1.0, 1.0)
		s += (p - car.global_position).normalized().dot(-car.global_basis.z) * 5.0
		if s > bs:
			bs = s
			best = p
	return best


func _physics_process(delta: float) -> void:
	car.handbrake = false
	if held or car.is_destroyed or derby == null:
		car.throttle = 0.0
		car.steer_input = 0.0
		car.handbrake = true
		return
	_t += delta
	if _back > 0.0:
		_back -= delta
		car.throttle = -1.0
		car.steer_input = _back_steer
		if ArenaSite.rim(car.global_position + car.global_basis.z * 4.0) < 1.7 or (_back < 0.6 and absf(car.forward_speed) < 0.6):
			_back = 0.0
			_slow = 0.0
		return
	_slow = _slow + delta if absf(car.forward_speed) < 1.6 else 0.0
	if mode == "acil":
		_drive(_way)
		if _t > _limit or car.global_position.distance_to(_way) < 5.5:
			_charge()
		elif _slow > 0.8:
			_open_up()
			_back = maxf(_back, 0.9)
		return
	if not derby.alive(target):
		target = _pick()
		if target == null:
			_drive(ArenaSite.CENTER)
			return
	if _t > _limit or _slow > 0.7:
		_open_up()
		return
	var d := car.global_position.distance_to(target.global_position)
	var aim := target.global_position + target.linear_velocity * clampf(d / maxf(car.forward_speed, 9.0), 0.0, 1.1)
	if ArenaSite.rim(aim) < 0.5:
		aim = target.global_position
	_drive(aim)


func _drive(aim: Vector3) -> void:
	var local := car.global_transform.affine_inverse() * aim
	var ang := atan2(local.x, -local.z)
	car.steer_input = clampf(ang * 2.4, -1.0, 1.0)
	car.throttle = 1.0
	if absf(ang) > 0.8 and car.forward_speed > 8.0:
		car.throttle = -0.4  # keskin dönüşte yavaşlar
	# duvara doğru gidiyorsa ortaya kırar
	if ArenaSite.rim(car.global_position + car.linear_velocity * 0.6) < 2.4 and local.length() > 7.0:
		var c := car.global_transform.affine_inverse() * ArenaSite.CENTER
		car.steer_input = signf(c.x)
		if car.forward_speed > 9.0:
			car.throttle = -0.6


## Kurban: yakın ve önünde olan yeğdir; oyuncuya lige göre düşkündür.
func _pick() -> Vehicle:
	var best: Vehicle = null
	var bs := INF
	var fwd := -car.global_basis.z
	for v: Vehicle in derby.fighters():
		if v == car:
			continue
		var to := v.global_position - car.global_position
		var s := absf(to.length() - 16.0) - to.normalized().dot(fwd) * 12.0 + _rng.randf_range(0.0, 9.0)
		if v == derby.car:
			s -= bias
		if s < bs:
			bs = s
			best = v
	return best
