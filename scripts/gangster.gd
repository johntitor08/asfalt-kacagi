class_name Gangster
extends Humanoid
## Ödül avındaki silahlı koruma. Önce nöbet yerinde bekler; oyuncu yaklaşıp görünürse, biri vurulursa
## ya da yakında silah atılırsa (hostile) oyuncuya ateş eder, uzaktaysa yaklaşır, görmüyorsa son görüldüğü
## yere gider. Öfkeli sürücü (RoadRage) de budur. Onu vurmak ya da ezmek aranma getirmez (Combat "gang" der).

signal alerted

const RUN := 5.0
const SHOOT_RANGE := 34.0
const SPOT_RANGE := 28.0
const DAMAGE := 4.0

var target: CollisionObject3D
var post := Vector3.ZERO
var face := Vector3.FORWARD
var hostile := false
var accuracy := 0.6
var sees_target := false
var dist_to_target := INF
var wants_despawn := false
var returning := false        # post'a koşar, oyuncuyla ilgilenmez (vurulursa yeniden saldırır)
var look_from: HumanModel     # doluysa görünüm buradan (araçtaki sürücü)
var fists: Fighter             # doluysa silahsızdır, yumrukla dövüşür
var beaten := false           # yumrukla bayıltıldı
var own_car: Vehicle          # siper aldığı kendi aracı; mermileri ona çarpmaz

var _los_t := 0.0
var _fire_cd := 1.0
var _last_seen := Vector3.INF
var _dead_t := 0.0


func _ready() -> void:
	shirt_color = [Color(0.1, 0.1, 0.11), Color(0.32, 0.12, 0.1), Color(0.18, 0.2, 0.16)][randi() % 3]
	pants_color = Color(0.08, 0.08, 0.1)
	skin_color = [Color(0.95, 0.78, 0.65), Color(0.8, 0.6, 0.45), Color(0.55, 0.38, 0.27)][randi() % 3]
	super._ready()
	if fists == null:
		set_weapon(0)
	_fire_cd = randf_range(0.6, 1.4)


## Koyu ceket, kısa saç ya da kel; hazır modellerden işçi olmayan bir erkek.
func _customize_look(m: HumanModel) -> void:
	if is_instance_valid(look_from):
		m.copy_look(look_from)
		return
	m.hair_style = [HumanModel.HAIR_SHORT, HumanModel.HAIR_BALD][randi() % 2]
	m.hair_color = [Color(0.06, 0.05, 0.04), Color(0.2, 0.13, 0.07)][randi() % 2]
	m.kenney_id = ["character-male-a", "character-male-b", "character-male-f"][randi() % 3]
	m.long_sleeves = true
	m.build = 1.12


func alert() -> void:
	if hostile or is_destroyed:
		return
	hostile = true
	returning = false
	alerted.emit()


func _on_shot(_from: Vector3) -> void:
	alert()


func _on_knocked(_v: Vehicle) -> void:
	alert()


func _physics_process(delta: float) -> void:
	check_vehicle_hits(delta)
	if update_down(delta):
		aiming = false
		animate(delta, 0.0)
		if is_destroyed:
			_dead_t += delta
			if _dead_t > 40.0:
				wants_despawn = true
		return

	var dir := Vector3.ZERO
	var spd := 0.0
	aiming = false
	var target_ok := is_instance_valid(target) and not TargetUtil.is_dead(target)
	if target_ok:
		dist_to_target = global_position.distance_to(target.global_position)
		_los_t -= delta
		if _los_t <= 0.0:
			_los_t = 0.3
			sees_target = _check_los()
		if sees_target:
			_last_seen = target.global_position
			if not hostile and not returning and dist_to_target < SPOT_RANGE:
				alert()
	else:
		sees_target = false
		dist_to_target = INF

	if fists != null and not hostile:
		_visual.fight_pose(false, false)
	if not hostile or not target_ok:
		var to_post := post - global_position
		to_post.y = 0.0
		if to_post.length() > 1.0:
			dir = to_post.normalized()
			spd = RUN if returning else 2.0
	else:
		var to := target.global_position - global_position
		to.y = 0.0
		if fists != null:
			var v := fists.step(self, target, delta) if dist_to_target < 6.0 or sees_target else Vector3.ZERO
			velocity = Vector3(v.x, -0.5 if is_on_floor() else velocity.y - GRAVITY * delta, v.z)
			if is_on_floor():
				step_up(Vector3(v.x, 0.0, v.z), delta)
			move_and_slide()
			animate(delta, Vector2(v.x, v.z).length())
			return
		if sees_target and dist_to_target < SHOOT_RANGE:
			aiming = true
			_visual.aim_at = target.global_position + Vector3.UP * 1.1
			face_dir(to, delta, 10.0)
			if dist_to_target > 15.0:
				dir = to.normalized()
				spd = 2.0
			_fire_cd -= delta
			if _fire_cd <= 0.0:
				_fire_cd = randf_range(0.9, 1.5)
				_shoot()
		elif _last_seen != Vector3.INF:
			var g := _last_seen - global_position
			g.y = 0.0
			if g.length() > 2.5:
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
		if spd > 0.0:
			face_dir(dir, delta)
		else:
			face_dir(face, delta, 4.0)
	animate(delta, spd)


func _check_los() -> bool:
	if dist_to_target > 80.0:
		return false
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.6, target.global_position + Vector3.UP * 1.0)
	q.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _shoot() -> void:
	var tv := TargetUtil.velocity(target).length()
	var chance := clampf(accuracy - dist_to_target * 0.012 - tv * 0.03, 0.08, accuracy)
	var ex: Array[RID] = [get_rid()]
	if is_instance_valid(own_car):
		ex.append(own_car.get_rid())
	Combat.npc_shot(self, muzzle_pos(), target, chance, DAMAGE, ex)
