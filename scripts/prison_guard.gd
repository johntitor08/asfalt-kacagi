class_name PrisonGuard
extends HeistGuard
## Kayalık'ın gardiyanı. Rotasını yürür; yasak bir iş görürse kuşkusu dolar, dolunca kovalar (ateş etmez).
## Yetişirse mahkûm hücresine döner. Arkasından yaklaşılınca cebindeki geçiş kartı alınabilir.

const CHASE := 5.3             # oyuncunun koşusundan (7.5) yavaş
const GRAB := 1.35
const RUSH := 4.2              # kavgaya koşarken

var prison: Prison
var chasing := false
var has_card := true
var fight_t := 0.0             # Fitil'in kavgasının başında bekleyeceği süre


func _ready() -> void:
	health = 100000.0           # yumrukla yere serilmez
	super._ready()
	set_weapon(-1)


## Kavgaya koşar, varınca secs saniye başında durur.
func rush(p: Vector3, secs: float) -> void:
	heard = p
	_look_t = LOOK
	_path_t = 0.0
	fight_t = secs


func calm() -> void:
	sus = 0.0
	heard = Vector3.INF
	fight_t = 0.0


func alert() -> void:
	if prison and not chasing:
		prison.start_chase("Gardiyana dokundun!")


func _physics_process(delta: float) -> void:
	if update_down(delta):
		animate(delta, 0.0)
		return
	var ok := is_instance_valid(target) and not TargetUtil.is_dead(target) and PrisonSite.within(target.global_position)
	var to := (target.global_position - global_position) if ok else Vector3.ZERO
	to.y = 0.0
	dist_to_target = to.length() if ok else INF
	sees_target = ok and sees_point(target.global_position)
	var dir := Vector3.ZERO
	var spd := 0.0
	if chasing and ok:
		if dist_to_target < GRAB and site.sight(global_position, target.global_position):
			prison.capture()
		else:
			dir = to.normalized() if sees_target and dist_to_target < 4.0 else _toward(target.global_position, delta)
			spd = CHASE
	else:
		var k := prison.wrong(self) if sees_target else 0.0
		if k > 0.0:
			sus = minf(sus + lerpf(1.5, 0.3, dist_to_target / SEE) * k * delta, 1.0)
			if sus >= 1.0:
				prison.start_chase(prison.reason())
		else:
			sus = maxf(sus - 0.3 * delta, 0.0)
		if k > 0.0 and sus > 0.25:
			face_dir(to, delta, 6.0)
		elif heard != Vector3.INF:
			if _look_t >= LOOK:
				dir = _toward(heard, delta)
				spd = RUSH if fight_t > 0.0 else WALK_SPEED * 1.4
				if dir == Vector3.ZERO or Vector2(heard.x - global_position.x, heard.z - global_position.z).length() < 1.0:
					_look_t = LOOK - 0.01
					spd = 0.0
			elif fight_t > 0.0:
				fight_t -= delta
				face_dir(prison.noise_at - global_position, delta, 6.0)
			else:
				_look_t -= delta
				if _look_t > LOOK - 1.0:  # önce sesin geldiği hücreye bakar
					face_dir(prison.noise_at - global_position, delta, 5.0)
				if _look_t <= 0.0:
					heard = Vector3.INF
		elif not route.is_empty():
			var goal := site.center(route[_leg])
			if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < 0.5:
				_leg = (_leg + 1) % route.size()
				goal = site.center(route[_leg])
			if route.size() > 1:
				dir = _toward(goal, delta)
				spd = WALK_SPEED
			elif Vector2(goal.x - global_position.x, goal.z - global_position.z).length() > 0.5:
				dir = _toward(goal, delta)
				spd = WALK_SPEED
			else:  # kapı nöbetçisi: ağır ağır sağa sola bakar
				_visual.rotation.y = lerp_angle(_visual.rotation.y, -PI * 0.5 + sin(site._t * 0.4) * 1.2, 1.0 - exp(-delta * 3.0))
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	velocity.y = -0.5 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	if spd > 0.0 and dir != Vector3.ZERO:
		face_dir(dir, delta, 9.0 if chasing else 7.0)
	animate(delta, spd)
	_mark.text = "!" if chasing else ("?" if sus > 0.12 or heard != Vector3.INF else "")
	_mark.modulate = Color(1.0, 0.25, 0.2) if chasing else Color(1.0, 0.9, 0.3).lerp(Color(1.0, 0.35, 0.2), sus)
	_cone.visible = prison.state == "ic" and dist_to_target < 40.0
	_cone_t -= delta
	if _cone_t <= 0.0 and _cone.visible:
		_cone_t = 0.1
		var f := facing()
		site.draw_cone(_cone, global_position, atan2(f.x, f.z), SEE, HALF, Color(1.0, 0.3, 0.2, 0.3) if chasing or sus > 0.3 else Color(0.5, 0.85, 1.0, 0.16))
