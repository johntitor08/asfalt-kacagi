class_name SeaPatrol
extends Node
## Sahil polisi: aranırken denizdeysen sürat tekneleriyle gelir. Oyuncunun önünü keser, iskele, ada ve
## kayalıkların çevresinden dolaşır; yanında durursan yakalar, 3 yıldızdan sonra ateş eder.
## Görme ve yakınlık WantedSystem'e yazılır (sea_seen, sea_near).

const COUNT := [0, 1, 1, 2, 3, 3]
const SEE := 130.0
const FAR := 420.0

var game: Game
var sea: Sea
var units: Array = []        # {v, shoot, stuck, back, side, los, los_t}
var _cd := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func clear() -> void:
	for u: Dictionary in units:
		if is_instance_valid(u.v) and u.v != game.player:
			(u.v as Vehicle).queue_free()
	units.clear()
	_report(false, INF)


func _report(seen: bool, near: float) -> void:
	game.wanted.sea_seen = seen
	game.wanted.sea_near = near


func has(v: Vehicle) -> bool:
	return units.any(func(u: Dictionary) -> bool: return u.v == v)


## Oyuncu bu tekneyi ele geçiriyorsa (Game._try_enter) birlikten düşülür.
func release(v: Vehicle) -> bool:
	for u: Dictionary in units:
		if u.v == v:
			units.erase(u)
			v.siren_on = false
			v.throttle = 0.0
			v.set_driver(null)
			v.set_rider(null)
			return true
	return false


func spawn(p: Vector3) -> Vehicle:
	var v := Vehicle.new()
	v.configure("motorboat")
	v.is_police = true
	v.body_color = Color(0.1, 0.22, 0.5)
	v.tune(false)
	v.max_speed *= 0.94
	var to := game.current_target().global_position - p
	to.y = 0.0
	v.transform = Transform3D(Basis.looking_at(to.normalized() if to.length() > 1.0 else Vector3.FORWARD, Vector3.UP), Vector3(p.x, BoatRig.FLOAT, p.z))
	game.add_child(v)
	v.reset_physics_interpolation()
	v.seat_officers(2)
	v.siren_on = true
	units.append({"v": v, "shoot": 2.0, "stuck": 0.0, "back": 0.0, "side": 1.0, "los": false, "los_t": 0.0})
	print("[deniz] sahil polisi geldi (%d)" % units.size())
	return v


func _physics_process(delta: float) -> void:
	var me := game.current_target()
	if not is_instance_valid(me):
		_report(false, INF)
		return
	var stars := game.wanted.stars
	var wet := Sea.at_sea(me)
	_cd -= delta
	if _cd <= 0.0:
		_cd = 1.5
		if stars > 0 and wet and units.size() < COUNT[stars]:
			var p := sea.random_point(me.global_position, 95.0, 170.0, 7.0)
			if p != Vector3.INF:
				spawn(p)
	var seen := false
	var near := INF
	for u: Dictionary in units.duplicate():
		if not is_instance_valid(u.v):
			units.erase(u)
			continue
		var v := u.v as Vehicle
		if v.is_destroyed:
			units.erase(u)
			game.abandoned.append(v)
			continue
		var d := v.global_position.distance_to(me.global_position)
		if d > FAR or (stars == 0 and d > 150.0) or (not wet and stars > 0 and d > 220.0):
			units.erase(u)
			v.queue_free()
			continue
		u.los_t = float(u.los_t) - delta
		if float(u.los_t) <= 0.0:
			u.los_t = 0.25
			u.los = _sees(v, me)
		if stars > 0 and bool(u.los) and d < SEE:
			seen = true
		if wet:
			near = minf(near, d)
		v.siren_on = stars > 0
		_drive(u, v, me, delta, stars, d, wet)
		if stars >= 3 and bool(u.los) and d < 50.0 and not TargetUtil.is_dead(me):
			u.shoot = float(u.shoot) - delta
			if float(u.shoot) <= 0.0:
				u.shoot = _rng.randf_range(1.1, 1.9)
				var chance := clampf(0.42 - d * 0.006 - TargetUtil.velocity(me).length() * 0.008, 0.07, 0.4)
				Combat.npc_shot(v, v.global_position + Vector3.UP * 1.7, me, chance, 8.0, [v.get_rid()])
	_report(seen, near)


func _sees(v: Vehicle, me: Node3D) -> bool:
	if OnFoot.under(me):
		return false
	var q := PhysicsRayQueryParameters3D.create(v.global_position + Vector3.UP * 1.6, me.global_position + Vector3.UP * 1.2, 1)
	return v.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Verilen yönde engele (iskele, ada, kaya) uzaklık; engel yoksa reach.
func _clear_dist(v: Vehicle, dir: Vector3, reach: float) -> float:
	var from := v.global_position
	from.y = 0.25
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, 1)
	var hit := v.get_world_3d().direct_space_state.intersect_ray(q)
	return reach if hit.is_empty() else from.distance_to(hit.position)


func _drive(u: Dictionary, v: Vehicle, me: Node3D, delta: float, stars: int, d: float, wet: bool) -> void:
	var fwd := -v.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var aim := me.global_position + TargetUtil.velocity(me) * clampf(d / 30.0, 0.0, 2.2)
	if stars == 0:  # iş bitti: açığa döner
		aim = v.global_position + Vector3(60.0, 0, 0)
	aim.x = clampf(aim.x, City.SEA_X + 12.0, Sea.EAST - 15.0)
	var to := aim - v.global_position
	to.y = 0.0
	var speed := v.forward_speed
	if float(u.back) > 0.0:  # sıkıştı: geri çık
		u.back = float(u.back) - delta
		v.throttle = -1.0
		v.handbrake = false
		v.steer_input = float(u.side)
		return
	var want := to.normalized() if to.length() > 1.0 else fwd
	var reach := clampf(absf(speed) * 1.8 + 10.0, 14.0, 60.0)
	var need := minf(reach, to.length())
	if d > 14.0 and _clear_dist(v, want, need) < need - 0.5:
		var best := want
		var bs := -INF
		for k in range(-6, 7):
			var dir := want.rotated(Vector3.UP, k * 0.26)
			var s := _clear_dist(v, dir, reach) / reach * 2.2 - absf(k) * 0.11 + dir.dot(fwd) * 0.15
			if s > bs:
				bs = s
				best = dir
		want = best
	var ang := fwd.signed_angle_to(want, Vector3.UP)
	v.steer_input = clampf(-ang * 1.8, -1.0, 1.0)
	var goal := v.max_speed
	if stars > 0 and wet and TargetUtil.velocity(me).length() < 4.0:
		goal = clampf((d - 7.0) * 0.6, 0.0, v.max_speed)
	elif not wet and stars > 0:
		goal = 6.0 if d > 30.0 else 0.0
	if absf(ang) > 1.0:
		goal = minf(goal, 10.0)
	var ahead := _clear_dist(v, fwd, reach)
	if ahead < reach * 0.6:
		goal = minf(goal, maxf(ahead * 0.45, 3.0))
	v.throttle = clampf((goal - speed) * 0.4, -1.0, 1.0)
	v.handbrake = speed > goal + 5.0
	if goal > 3.0 and absf(speed) < 1.0:
		u.stuck = float(u.stuck) + delta
		if float(u.stuck) > 2.0:
			u.stuck = 0.0
			u.back = 2.0
			u.side = -float(u.side)
	else:
		u.stuck = 0.0
