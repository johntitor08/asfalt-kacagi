class_name HeistGuard
extends Gangster
## Soygun yerinin bekçisi. Rotasını yürür; önündeki koni içinde seni görürse kuşkusu dolar, dolunca alarm
## verir. Koşma ve gürültü sesine bakmaya gider, yerde yatan bekçiyi görürse de alarm verir. Arkasından
## sessizce yaklaşıp etkisizleştirilebilir (bayılır). Alarmdan sonra krokideki yollardan gelip ateş eder.

const SEE := 12.0
const HALF := 0.6              # görüş yarı açısı (radyan)
const WALK_SPEED := 1.5
const LOOK := 2.6              # sesin geldiği yerde bakınma süresi

var site: HeistSite
var cop := false               # alarmdan sonra gelen polis
var route: Array = []          # hücreler
var sus := 0.0                 # 0..1
var heard := Vector3.INF
var mates: Array = []          # öteki bekçiler (yerde yatanı görmek için)
var found_body := false

var _leg := 0
var _path := PackedVector3Array()
var _pi := 0
var _path_goal := Vector3.INF
var _path_t := 0.0
var _look_t := 0.0
var _cone: MeshInstance3D
var _cone_t := 0.0
var _mark: Label3D


func _ready() -> void:
	super._ready()
	_cone = MeshInstance3D.new()
	_cone.mesh = ImmediateMesh.new()
	_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	site.add_child(_cone)
	_mark = Label3D.new()
	_mark.font_size = 96
	_mark.outline_size = 20
	_mark.pixel_size = 0.006
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.position = Vector3(0, 2.25, 0)
	add_child(_mark)


func _customize_look(m: HumanModel) -> void:
	super._customize_look(m)
	m.shirt_color = Color(0.16, 0.24, 0.4)
	m.pants_color = Color(0.1, 0.11, 0.16)
	m.kenney_id = ModelSet.OFFICER  # üniformalı


func up() -> bool:
	return not is_down and not is_destroyed


## Arkadan yaklaşan oyuncu bayıltır.
func knock_out() -> void:
	is_down = true
	_down_t = INF
	velocity = facing() * 0.8
	_set_pose(true)
	Sfx.play("ball", global_position, -4.0, 0.7, 4.0)


## p noktası görüş konisinde mi?
func sees_point(p: Vector3) -> bool:
	var to := p - global_position
	to.y = 0.0
	return to.length() < SEE and (to.length() < 0.6 or facing().angle_to(to) < HALF) and site.sight(global_position, p)


## Sırtı verilen noktaya dönük mü?
func back_to(p: Vector3) -> bool:
	var to := p - global_position
	to.y = 0.0
	return facing().dot(to.normalized()) < -0.15


func hear(p: Vector3) -> void:
	if up() and not hostile:
		heard = p
		_look_t = LOOK


func _physics_process(delta: float) -> void:
	if update_down(delta):
		aiming = false
		animate(delta, 0.0)
		_cone.visible = false
		_mark.text = ""
		return
	var spd := 0.0
	var dir := Vector3.ZERO
	aiming = false
	var ok := is_instance_valid(target) and not TargetUtil.is_dead(target)
	var to := (target.global_position - global_position) if ok else Vector3.ZERO
	to.y = 0.0
	dist_to_target = to.length() if ok else INF
	if hostile:
		sees_target = ok and dist_to_target < SHOOT_RANGE and site.sight(global_position, target.global_position)
		if sees_target:
			aiming = true
			_visual.aim_at = target.global_position + Vector3.UP * 1.1
			face_dir(to, delta, 10.0)
			if dist_to_target > 5.0:  # bankonun arkasına saklananı da bulur
				dir = _toward(target.global_position, delta)
				spd = 2.0
			_fire_cd -= delta
			if _fire_cd <= 0.0:
				_fire_cd = randf_range(0.9, 1.5)
				_shoot()
		elif ok:
			dir = _toward(target.global_position, delta)
			spd = RUN * 0.8
	else:
		sees_target = ok and sees_point(target.global_position)
		if sees_target:
			sus = minf(sus + lerpf(1.7, 0.3, dist_to_target / SEE) * delta, 1.0)
		else:
			sus = maxf(sus - 0.28 * delta, 0.0)
		for m: HeistGuard in mates:
			if m != self and is_instance_valid(m) and not m.up() and sees_point(m.global_position):
				found_body = true
		if sees_target and sus > 0.3:
			face_dir(to, delta, 6.0)
		elif heard != Vector3.INF:
			if _look_t >= LOOK:
				dir = _toward(heard, delta)
				spd = WALK_SPEED * 1.5
				if dir == Vector3.ZERO or Vector2(heard.x - global_position.x, heard.z - global_position.z).length() < 1.7:
					_look_t = LOOK - 0.01  # vardı: bakınmaya başlar
					spd = 0.0
			else:
				_look_t -= delta
				_visual.rotation.y += sin(_look_t * 3.2) * delta * 1.6
				if _look_t <= 0.0:
					heard = Vector3.INF
		elif not route.is_empty():
			var goal := site.center(route[_leg])
			if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < 0.5:
				_leg = (_leg + 1) % route.size()
				goal = site.center(route[_leg])
			dir = _toward(goal, delta)
			spd = WALK_SPEED
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	velocity.y = -0.5 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	if not aiming and spd > 0.0 and dir != Vector3.ZERO:
		face_dir(dir, delta, 7.0)
	animate(delta, spd)
	_mark.text = "!" if hostile else ("?" if sus > 0.15 or heard != Vector3.INF else "")
	_mark.modulate = (Color(0.35, 0.6, 1.0) if cop else Color(1.0, 0.25, 0.2)) if hostile else Color(1.0, 0.9, 0.3).lerp(Color(1.0, 0.35, 0.2), sus)
	_cone.visible = not hostile
	_cone_t -= delta
	if _cone_t <= 0.0 and not hostile:
		_cone_t = 0.1
		var f := facing()
		site.draw_cone(_cone, global_position, atan2(f.x, f.z), SEE, HALF, Color(1.0, 0.3, 0.2, 0.3) if sus > 0.3 else Color(0.5, 0.85, 1.0, 0.18))


## Kroki yolunu izleyerek hedefe doğru yön (varınca sıfır).
func _toward(goal: Vector3, delta: float) -> Vector3:
	_path_t -= delta
	if _path_goal.distance_to(goal) > 1.2 or _path_t <= 0.0:
		_path_goal = goal
		_path_t = 2.0
		_path = site.path(global_position, goal)
		_pi = 1 if _path.size() > 1 else 0
	while _pi < _path.size():
		var d := _path[_pi] - global_position
		d.y = 0.0
		if d.length() > 0.35:
			return d.normalized()
		_pi += 1
	return Vector3.ZERO


func _check_los() -> bool:
	return is_instance_valid(target) and site.sight(global_position, target.global_position)


func _exit_tree() -> void:
	if is_instance_valid(_cone):
		_cone.queue_free()
