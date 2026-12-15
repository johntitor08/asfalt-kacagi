class_name PoliceAI
extends TrafficAI
## Devriyede trafik gibi sürer. Kovalamacada oyuncuyu görüyorsa doğrudan önünü keser,
## göremiyorsa yol ızgarası üzerinden kavşak kavşak oyuncuya doğru yol bulur.
## holding: barikatta ya da kontrol noktasında yolun karşısında park etmiş bekler (Roadblocks).

const NO_ROUTE := Vector2i(-1, -1)

var player: CollisionObject3D  # araç ya da yaya
var chasing := false
var sees_player := false
var dist_to_player := INF
var stars := 0                 # WantedSystem günceller
var crew := 2                  # araçtaki memur sayısı
var dismounted := false        # memurlar dışarıda, araç bekliyor
var officers: Array[PoliceOfficer] = []
var spawn_officer: Callable    # func(pos: Vector3, car: Vehicle) -> PoliceOfficer
var holding := false           # barikat / kontrol noktası: yerinden kıpırdamaz
var _hold_min := INF

var _shoot_cd := 1.5

var _los_timer := 0.0
var _route := NO_ROUTE
var _route_timer := 0.0


func setup(c: Vehicle, cty: City, a: Vector2i, b: Vector2i) -> void:
	super.setup(c, cty, a, b)
	cruise_speed = _rng.randf_range(12.0, 15.0)
	stuck_limit = 1.5


## Kovalamacada sayılır mı? (hurda değil ve içinde ya da dışarıda canlı memuru var)
func is_active() -> bool:
	return not car.is_destroyed and (crew > 0 or dismounted)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		player = null  # oyuncunun eski aracı / yaya hâli silindi
	_update_perception(delta)
	if TargetUtil.is_dead(player):
		chasing = false
	if dismounted:
		_wait_for_crew()
		return
	if car.is_destroyed:
		car.throttle = 0.0
		car.siren_on = false
		return
	if crew == 0:  # memurları öldü: araç boş kalır
		car.siren_on = false
		car.throttle = 0.0
		car.handbrake = true
		return
	if holding:
		_hold()
		return
	car.siren_on = chasing
	if chasing:
		_chase(delta)
		if _should_dismount():
			_dismount()
		elif stars >= 3 and sees_player and dist_to_player < 40.0:
			_shoot_cd -= delta
			if _shoot_cd <= 0.0:
				_shoot_cd = randf_range(0.9, 1.5)
				var tv := TargetUtil.velocity(player).length()
				var chance := clampf(0.5 - dist_to_player * 0.01 - tv * 0.015, 0.08, 0.5)
				var side := car.global_transform.basis.x * (1.0 if (player.global_position - car.global_position).dot(car.global_transform.basis.x) > 0.0 else -1.0)
				Combat.npc_shot(car, car.global_position + Vector3.UP * 1.3 + side * 0.9, player, chance, 9.0, [car.get_rid()])
	else:
		_drive_lane(delta, cruise_speed * Weather.ai_speed())


## Barikatta bekler: oyuncu yanından geçip uzaklaşınca, geri dönünce ya da araca dayanınca kovalamacaya
## katılır; oyuncu barikatın önünde durursa memurlar iner. Kontrol noktasında (kovalamaca yokken) bekler.
func _hold() -> void:
	car.throttle = 0.0
	car.steer_input = 0.0
	car.handbrake = true
	car.siren_on = true
	if not chasing:
		return
	if _should_dismount():
		holding = false
		_dismount()
		return
	_hold_min = minf(_hold_min, dist_to_player)
	var passed := _hold_min < 45.0 and dist_to_player > _hold_min + 20.0
	var ram := dist_to_player < 7.0 and TargetUtil.velocity(player).length() > 5.0
	if passed or ram:
		holding = false
		car.handbrake = false


func _should_dismount() -> bool:
	if crew == 0 or not sees_player or absf(car.forward_speed) > 3.0 or not spawn_officer.is_valid():
		return false
	if TargetUtil.on_foot(player):
		return stars >= 1 and dist_to_player < 24.0
	return stars >= 2 and dist_to_player < 18.0 and TargetUtil.velocity(player).length() < 3.0


func _dismount() -> void:
	var b := car.global_transform.basis
	for k in crew:
		var side := -1.0 if k == 0 else 1.0
		var pos := car.global_position + b.x * side * 2.0 + b.z * 0.3
		pos.y = car.global_position.y - 0.6
		var o: PoliceOfficer = spawn_officer.call(pos, car)
		officers.append(o)
	crew = 0
	car.seat_officers(0)
	dismounted = true
	car.throttle = 0.0


## Memurlar dışarıdayken araç bekler; hepsi dönünce (ya da ölünce) yola devam eder.
func _wait_for_crew() -> void:
	car.throttle = 0.0
	car.steer_input = 0.0
	car.handbrake = true
	car.siren_on = chasing and not car.is_destroyed
	var alive: Array[PoliceOfficer] = []
	for o in officers:
		if is_instance_valid(o) and not o.is_destroyed:
			alive.append(o)
	officers = alive
	if alive.is_empty():
		dismounted = false
		return
	var all_in := true
	for o in alive:
		o.target = player
		o.armed = stars >= 2
		var far := not is_instance_valid(player) or o.global_position.distance_to(player.global_position) > 55.0
		var fleeing := TargetUtil.velocity(player).length() > 12.0 and o.dist_to_target > 25.0
		o.returning = not chasing or far or fleeing
		if not o.boarded:
			all_in = false
	if all_in and not car.is_destroyed:
		for o in alive:
			o.queue_free()
		crew = alive.size()
		car.seat_officers(crew)
		officers.clear()
		dismounted = false
		car.handbrake = false


func resume_patrol() -> void:
	chasing = false
	holding = false
	if dismounted:
		return  # memurlar dönünce kendiliğinden devriyeye geçer
	_route = NO_ROUTE
	relocate()


func _update_perception(delta: float) -> void:
	if not is_instance_valid(player):
		sees_player = false
		dist_to_player = INF
		return
	dist_to_player = car.global_position.distance_to(player.global_position)
	_los_timer -= delta
	if _los_timer > 0.0:
		return
	_los_timer = 0.25
	if dist_to_player > 160.0:
		sees_player = false
		return
	var space := car.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(car.global_position + Vector3.UP * 1.2, player.global_position + Vector3.UP * 1.0)
	q.collision_mask = 1  # yalnızca binalar/dünya görüşü keser
	q.exclude = [car.get_rid(), player.get_rid()]
	sees_player = space.intersect_ray(q).is_empty()


func _chase(delta: float) -> void:
	var target: Vector3
	var cornering := false
	var pvel := TargetUtil.velocity(player)
	var on_foot := TargetUtil.on_foot(player)
	if sees_player or dist_to_player < 20.0:
		_route = NO_ROUTE
		var lead := clampf(dist_to_player / 35.0, 0.0, 1.2)
		target = player.global_position + pvel * lead
	else:
		target = _route_target(delta)
		cornering = car.global_position.distance_to(target) < 30.0
	var ang := _steer_to(target)

	var desired := car.max_speed
	if absf(ang) > 0.7 and car.forward_speed > 14.0:
		desired = 10.0
	if cornering:
		desired = minf(desired, 15.0)
	if on_foot and dist_to_player < 30.0:
		desired = clampf((dist_to_player - 6.0) * 0.8, 0.0, 14.0)  # yayayı ezmeden yanına yanaş
	elif dist_to_player < 12.0 and pvel.length() < 3.0:
		desired = 4.0  # durmuş oyuncunun etrafını sar
	var obs := car.obstacle_distance()
	if obs < 6.0 and dist_to_player > 15.0:
		desired = minf(desired, 5.0)
	_speed_to(desired)
	if not _check_stuck(delta, desired) and not on_foot:
		car.handbrake = absf(ang) > 1.2 and car.forward_speed > 12.0


func _route_target(delta: float) -> Vector3:
	var pnode := city.nearest_node(player.global_position)
	_route_timer -= delta
	if _route == NO_ROUTE or _route_timer <= 0.0:
		_route_timer = 4.0
		var best := NO_ROUTE
		var best_score := INF
		for n in city.segment_ends(car.global_position):
			var score := city.manhattan(n, pnode) * City.BLOCK + car.global_position.distance_to(city.node_pos(n))
			if score < best_score:
				best_score = score
				best = n
		_route = best
	if car.global_position.distance_to(city.node_pos(_route)) < 9.0:
		var d := pnode - _route
		if d == Vector2i.ZERO:
			return player.global_position
		if absi(d.x) >= absi(d.y):
			_route += Vector2i(signi(d.x), 0)
		else:
			_route += Vector2i(0, signi(d.y))
	return city.node_pos(_route)
