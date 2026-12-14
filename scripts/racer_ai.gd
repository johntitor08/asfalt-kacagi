class_name RacerAI
extends TrafficAI
## Sokak yarışı rakibi. Kavşaklardaki kontrol noktalarından oluşan rotayı yarış hızında sürer:
## sonraki iki virajı hesaba katarak önceden fren yapar, öndeki araçtan şerit değiştirip kaçar.
## Bitişten sonra yavaşlayıp sıradan trafiğe karışır.

const CP_RADIUS := 12.0   # kontrol noktasına (kavşak merkezi) bu kadar yaklaşınca geçilmiş sayılır
const DECEL := 6.0        # fren planlamasında varsayılan yavaşlama (m/sn²)

var route := PackedVector3Array()   # kontrol noktaları (kavşak merkezleri)
var start_pos := Vector3.ZERO       # başlangıç yolunun arka kavşağı (ilk parçanın başı)
var idx := 0                        # sıradaki kontrol noktası
var lane := 0.0                     # yol ortasına göre yanal kayma (sağ +)
var skill := 1.0
var rubber := 1.0                   # yarış yöneticisi ayarlar: öndeyse yavaşlar, gerideyse hızlanır
var racing := false                 # false: ızgarada bekliyor
var finished := false
var autopilot := false              # test: oyuncunun aracını sürer, bitişte durur
var stalled := 0.0                  # ilerleyemediği süre (yönetici kurtarmak için okur)

var _avoid := 0.0
var _avoid_side := 1.0
var _lane_now := 0.0
var _cruising := false
var _best := INF


func set_route(points: PackedVector3Array, start: Vector3, lane_offset: float) -> void:
	route = points
	start_pos = start
	lane = lane_offset
	_lane_now = lane_offset
	idx = 0
	_best = INF


## Yarış bitti ya da iptal edildi: sıradan trafik gibi sürmeye geçer.
func to_traffic() -> void:
	racing = false
	if autopilot:
		return
	_cruising = true
	cruise_speed = _rng.randf_range(11.0, 14.0)
	relocate()


func is_cruising() -> bool:
	return _cruising


func _physics_process(delta: float) -> void:
	if car.is_destroyed:
		car.throttle = 0.0
		return
	if _cruising:
		_drive_lane(delta, cruise_speed * Weather.ai_speed())
		return
	if not racing or route.is_empty():
		return
	if finished:
		car.steer_input = 0.0
		_speed_to(0.0)
		if not autopilot and absf(car.forward_speed) < 1.5:
			to_traffic()
		return
	_race(delta)


## Önündeki en yakın araç ve uzaklığı: aracın önünden, gövde genişliğinde üç ışın.
func _scan() -> Array:
	var space := car.get_world_3d().direct_space_state
	var b := car.global_transform.basis
	var fwd := -b.z
	var reach := 8.0 + maxf(car.forward_speed, 0.0) * 0.9
	var best: Vehicle = null
	var best_d := INF
	for side in [-0.85, 0.0, 0.85]:
		var from: Vector3 = car.global_position + Vector3.UP * 0.35 + b.x * side + fwd * car.len_half()
		var q := PhysicsRayQueryParameters3D.create(from, from + fwd * reach)
		q.collision_mask = 2
		q.exclude = [car.get_rid()]
		var hit := space.intersect_ray(q)
		if hit and hit.collider is Vehicle:
			var d := from.distance_to(hit.position)
			if d < best_d:
				best_d = d
				best = hit.collider
	return [best, best_d]


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _point(k: int) -> Vector3:
	return _flat(start_pos if k < 0 else route[k])


## k. kontrol noktasındaki dönüşün keskinliği (0 düz, 1 dik viraj, 2 geri dönüş).
func _turn_at(k: int) -> float:
	if k < 0 or k + 1 >= route.size():
		return 0.0
	var din := (_point(k) - _point(k - 1)).normalized()
	var dout := (_point(k + 1) - _point(k)).normalized()
	return 1.0 - din.dot(dout)


func _race(delta: float) -> void:
	var pos := _flat(car.global_position)
	var b := _point(idx)
	var d_b := pos.distance_to(b)
	if d_b < CP_RADIUS:
		idx += 1
		_best = INF
		stalled = 0.0
		if idx >= route.size():
			finished = true
			return
		b = _point(idx)
		d_b = pos.distance_to(b)
	if d_b < _best - 1.0:
		_best = d_b
		stalled = 0.0
	else:
		stalled += delta

	var a := _point(idx - 1)
	var seg := b - a
	var seg_len := seg.length()
	var dir := seg / seg_len
	var dir2 := (_point(idx + 1) - b).normalized() if idx + 1 < route.size() else dir
	var along := (pos - a).dot(dir)
	var rem := maxf(seg_len - along, 0.0)

	# öndeki araçtan kaç (duvarlar değil, yalnızca araçlar; bakış mesafesi hızla uzar)
	var fwd := -car.global_transform.basis.z
	var scan := _scan()
	var ahead: Vehicle = scan[0]
	var obs: float = scan[1]
	var closing := 0.0
	if ahead != null:
		closing = car.forward_speed - ahead.linear_velocity.dot(fwd)
	if ahead != null and _avoid <= 0.0 and (obs < 8.0 or (closing > 1.0 and obs / closing < 2.2)):
		_avoid = 1.4
		var side := (ahead.global_position - car.global_position).dot(dir.cross(Vector3.UP))
		_avoid_side = -signf(side) if absf(side) > 0.4 else (-signf(_lane_now) if absf(_lane_now) > 0.5 else 1.0)
	var lane_goal := lane
	if _avoid > 0.0:
		_avoid -= delta
		lane_goal = 3.6 * _avoid_side
	_lane_now = move_toward(_lane_now, lane_goal, delta * 5.0)

	# hedef nokta: yol boyunca ileride, virajı geçince sonraki parçaya taşar
	var look := 6.0 + maxf(car.forward_speed, 0.0) * 0.42
	var target: Vector3
	if along + look <= seg_len:
		target = a + dir * (along + look) + dir.cross(Vector3.UP) * _lane_now
	else:
		target = b + dir2 * (along + look - seg_len) + dir2.cross(Vector3.UP) * _lane_now
	_steer_to(target + Vector3.UP * car.global_position.y)

	# hız: düzlükte en yüksek, önümüzdeki iki virajdan önce fren mesafesine göre
	var grip := sqrt(float(car.spec.grip) / 1.5 * Weather.grip_mult())
	var pace := skill * rubber
	var desired := car.max_speed * pace
	var dist := rem
	for k in range(idx, mini(idx + 3, route.size())):
		var sharp := _turn_at(k)
		if sharp > 0.2:
			var vc := lerpf(24.0, 11.5, clampf(sharp, 0.0, 1.0)) * grip * lerpf(1.0, pace, 0.6)
			if sharp > 1.2:
				vc = 7.0
			var reach := maxf(dist - 5.0, 0.0)
			desired = minf(desired, sqrt(vc * vc + 2.0 * DECEL * reach))
		if k + 1 < route.size():
			dist += _point(k).distance_to(_point(k + 1))
	if ahead != null:
		# önündekine çarpmadan durabileceği hız
		var v_ahead := maxf(ahead.linear_velocity.dot(fwd), 0.0)
		desired = minf(desired, maxf(v_ahead + sqrt(2.0 * DECEL * maxf(obs - 4.0, 0.0)), 3.0))
	_speed_to(desired)
	_check_stuck(delta, desired)
