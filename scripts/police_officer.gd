class_name PoliceOfficer
extends Humanoid
## Araçtan inen polis memuru. 1 yıldızda oyuncuyu yakalamak için koşar;
## 2+ yıldızda (armed) görüş hattı varsa belli mesafeden ateş eder.
## Oyuncu uzaklaşınca ya da kovalamaca bitince aracına döner (boarded olunca PoliceAI geri alır).

const RUN := 5.6
const SHOOT_RANGE := 38.0
const DAMAGE := 5.0

var target: CollisionObject3D
var car: Vehicle
var armed := false
var returning := false
var boarded := false
var sees_target := false
var dist_to_target := INF
var wants_despawn := false

var _los_t := 0.0
var _fire_cd := 1.2
var _last_seen := Vector3.ZERO
var _dead_t := 0.0


func _ready() -> void:
	shirt_color = Color(0.12, 0.17, 0.38)
	pants_color = Color(0.07, 0.08, 0.13)
	skin_color = [Color(0.95, 0.78, 0.65), Color(0.8, 0.6, 0.45), Color(0.5, 0.35, 0.25)][randi() % 3]
	super._ready()
	if not _visual.is_ready_made():  # hazır polis modelinin kasketi ve rozeti kendinde var
		_box(_visual, Vector3(0.34, 0.1, 0.36), Vector3(0, 1.84, -0.02), Color(0.06, 0.07, 0.12))  # kasket
		_box(_visual, Vector3(0.12, 0.08, 0.04), Vector3(-0.12, 1.36, -0.14), Color(0.85, 0.7, 0.2))  # rozet
	set_weapon(0)  # tabanca
	_fire_cd = randf_range(0.8, 1.6)


## Üniforma: uzun kollu lacivert gömlek, siyah ayakkabı, kasketin altında kısa saç.
func _customize_look(m: HumanModel) -> void:
	m.hair_style = HumanModel.HAIR_SHORT
	m.hair_color = [Color(0.08, 0.06, 0.05), Color(0.25, 0.16, 0.08), Color(0.5, 0.5, 0.5)][randi() % 3]
	m.kenney_id = ModelSet.OFFICER
	m.long_sleeves = true
	m.shoe_color = Color(0.05, 0.05, 0.05)


func _physics_process(delta: float) -> void:
	if boarded:
		return
	check_vehicle_hits(delta)
	if update_down(delta):
		aiming = false
		animate(delta, 0.0)
		if is_destroyed:
			_dead_t += delta
			if _dead_t > 30.0:
				wants_despawn = true
		return

	var dir := Vector3.ZERO
	var spd := 0.0
	aiming = false
	var target_ok := is_instance_valid(target) and not TargetUtil.is_dead(target)
	var car_ok := is_instance_valid(car) and not car.is_destroyed and car.ai != null
	if target_ok:
		dist_to_target = global_position.distance_to(target.global_position)
		_los_t -= delta
		if _los_t <= 0.0:
			_los_t = 0.3
			sees_target = _check_los()
		if sees_target:
			_last_seen = target.global_position
	else:
		sees_target = false
		dist_to_target = INF

	if returning or not target_ok:
		if car_ok:
			var to_car := car.global_position - global_position
			to_car.y = 0.0
			if to_car.length() < 2.8:
				boarded = true
				visible = false
				return
			dir = to_car.normalized()
			spd = RUN
	else:
		var to := target.global_position - global_position
		to.y = 0.0
		if armed and sees_target and dist_to_target < SHOOT_RANGE:
			aiming = true
			_visual.aim_at = target.global_position + Vector3.UP * 1.1
			face_dir(to, delta, 10.0)
			if dist_to_target > 16.0:
				dir = to.normalized()
				spd = 2.2
			_fire_cd -= delta
			if _fire_cd <= 0.0:
				_fire_cd = randf_range(1.0, 1.6)
				_shoot()
		else:
			var goal := target.global_position if sees_target else _last_seen
			var g := goal - global_position
			g.y = 0.0
			if g.length() > (1.6 if not armed else 3.0):
				dir = g.normalized()
				spd = RUN

	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if is_on_floor():
		velocity.y = -0.5
		step_up(dir * spd, delta)
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if not aiming:
		face_dir(dir, delta)
	animate(delta, spd)


func _check_los() -> bool:
	if dist_to_target > 90.0:
		return false
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.6, target.global_position + Vector3.UP * 1.0)
	q.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _shoot() -> void:
	var tv := TargetUtil.velocity(target).length()
	var chance := clampf(0.7 - dist_to_target * 0.012 - tv * 0.03, 0.1, 0.7)
	var ex: Array[RID] = [get_rid()]
	if is_instance_valid(car):
		ex.append(car.get_rid())
	Combat.npc_shot(self, muzzle_pos(), target, chance, DAMAGE, ex)
