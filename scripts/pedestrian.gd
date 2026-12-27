class_name Pedestrian
extends Humanoid
## Kaldırımda blok etrafında tur atan yaya. Hızla yaklaşan araçtan kaçar,
## çarpılınca düşer, kalkınca koşarak uzaklaşır.

const CORNERS := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]

var city: City
var wants_despawn := false
# Taksi yolcusu: kaldırımda durup el sallar (hailing), sonra araca yürür (walk_to).
var hailing := false
var hail_face := Vector3.FORWARD
var walk_to := Vector3.INF
var arrived := false

# Sokak hayatı: yerinde duran insan (satıcı, müzisyen, sohbet eden, bankta oturan...). Tehlikede yerini
# bırakıp sıradan yaya olur (leave_post); StreetLife bunu görünce onu PedestrianManager'a verir.
var posted := false
var post_face := Vector3.FORWARD
var post_lift := 0.0      # oturanların görüntüsü bu kadar yukarıda çizilir
var pause_t := 0.0        # selam verilen yaya kısa süre durup post_face yönüne bakar

var _block := Vector2i.ZERO
var _corner := 0
var _step := 1
var _speed := 1.5
var _flee_t := 0.0
var _dodge := Vector3.ZERO     # kaçarken önüne çıkan engelin yanından dolaşma yönü
var _dodge_t := 0.0
var _flee_from := Vector3.ZERO
var _scan := 0.0
var _far := false         # oyuncudan uzakta: çarpışma hesabı yapılmadan yürür
const FAR := 55.0
var _dead_t := 0.0
var _stuck_t := 0.0
# Kapkaççı: çaldığı çantayla, kovalayandan (chaser) uzaklaşacak şekilde köşeden köşeye koşar.
const THIEF_SPEED := 6.0
const THIEF_VS_RUN := 0.85   # yaya kovalayanın koşu hızına göre: yorgun oyuncu da yetişebilsin
const THIEF_TIRE := Vector2(12.0, 35.0)  # sn: yaya kovalanan kapkaççı bu arada yorulur
const THIEF_TIRED := 0.7
var thief_run := false
var chaser: Node3D
var _run_t := 0.0
# Yumruk dövüşü: karşılık veren yayanın aklı ve rakibi (Brawl)
var fighter: Fighter
var rival: Node3D
var _goal := Vector3.INF
var _prev_goal := Vector3.INF


func setup(c: City, block: Vector2i, corner: int, step: int, rng: RandomNumberGenerator) -> void:
	city = c
	_block = block
	_corner = corner
	_step = step
	_speed = rng.randf_range(1.2, 1.8)
	look_seed = rng.randi() | 1  # görünüm HumanModel.randomize_look ile seçilir


func corner_pos(k: int) -> Vector3:
	var r := (City.BLOCK - City.ROAD_W) * 0.5 - 1.8
	var o: Vector2 = CORNERS[k]
	return Vector3((_block.x + 0.5) * City.BLOCK + o.x * r, City.CURB_H, (_block.y + 0.5) * City.BLOCK + o.y * r)


func flee(from: Vector3, t: float) -> void:
	if is_destroyed:
		return
	if posted:
		leave_post()
	pause_t = 0.0
	_flee_from = from
	_flee_t = maxf(_flee_t, t)


## Yaya pos noktasında durur ve face yönüne bakar; lift: bankta oturma yüksekliği.
func post(face: Vector3, emote := "", lift := 0.0) -> void:
	posted = true
	post_face = face
	post_lift = lift
	_visual.rotation.y = atan2(-face.x, -face.z)
	_visual.position.y = lift
	set_emote(emote)


func leave_post() -> void:
	posted = false
	post_lift = 0.0
	_visual.position.y = 0.0
	set_emote("")
	for ch in _visual.get_children():  # çalgı gibi eldeki eşya
		if ch.has_meta("esya"):
			ch.queue_free()
	_resnap()


func _on_knocked(v: Vehicle) -> void:
	if thief_run:
		_down_t = 7.0
		return
	flee(v.global_position, 5.0)


func _on_shot(from: Vector3) -> void:
	_stop_fight()
	if thief_run:
		surrender()
		return
	flee(from, 7.0)


## Yumruk yedi: kimi karşılık verir, kimi kaçar.
func punched(by: Node3D) -> void:
	if fighter != null:
		if health < 28.0:  # yeter: kaçar
			_stop_fight()
			flee(by.global_position, 9.0)
		return
	if hailing or walk_to != Vector3.INF or thief_run:
		return
	if absi(look_seed / 11) % 100 < int(Brawl.BRAVE * 100.0):
		fight(by)
	else:
		flee(by.global_position, 8.0)


func fight(who: Node3D) -> void:
	if posted:
		leave_post()
	pause_t = 0.0
	_flee_t = 0.0
	set_emote("")
	rival = who
	fighter = Fighter.new()
	fighter.damage = 5.0 + absi(look_seed) % 4


func _stop_fight() -> void:
	if fighter == null:
		return
	fighter = null
	rival = null
	_visual.fight_pose(false, false)
	_resnap()


## Bayıldı: kalkınca kaçar.
func beaten(from: Vector3) -> void:
	_stop_fight()
	if posted:
		leave_post()
	flee(from, 8.0)


func _fight_move(delta: float) -> void:
	var over := not is_instance_valid(rival) or TargetUtil.is_dead(rival) or fighter.last_hit > 12.0
	if not over:
		over = rival.global_position.distance_to(global_position) > 16.0 or (rival is Humanoid and (rival as Humanoid).is_down)
	if over:
		_stop_fight()
		return
	var v := fighter.step(self, rival, delta)
	velocity.x = v.x
	velocity.z = v.z
	velocity.y = -0.5 if is_on_floor() else velocity.y - GRAVITY * delta
	if is_on_floor():
		step_up(Vector3(v.x, 0.0, v.z), delta)
	move_and_slide()
	animate(delta, Vector2(v.x, v.z).length())


## Kapkaççı yakalandı (yere yatırıldı ya da vuruldu): bir süre yerde kalır.
func surrender(t := 7.0) -> void:
	if is_down:
		_down_t = maxf(_down_t, t)
		return
	is_down = true
	_down_t = t
	velocity = Vector3.ZERO
	_set_pose(true)


func _physics_process(delta: float) -> void:
	if not _far or is_down:
		check_vehicle_hits(delta)
	if update_down(delta):
		animate(delta, 0.0)
		if is_destroyed:
			_dead_t += delta
			if _dead_t > 25.0:
				wants_despawn = true
		return

	if hailing or walk_to != Vector3.INF:
		_passenger_move(delta)
		return
	if fighter != null:
		_fight_move(delta)
		return
	if thief_run:
		_thief_move(delta)
		return

	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.25
		_look_for_threats()
		var eye := get_viewport().get_camera_3d()
		_far = eye != null and eye.global_position.distance_squared_to(global_position) > FAR * FAR

	if posted or (pause_t > 0.0 and _flee_t <= 0.0):
		if not posted:
			pause_t -= delta
			if pause_t <= 0.0:
				set_emote("")
		velocity = Vector3(0.0, -0.5 if is_on_floor() else velocity.y - GRAVITY * delta, 0.0)
		if not posted or not is_on_floor():
			move_and_slide()
		face_dir(post_face, delta, 7.0)
		animate(delta, 0.0)
		return

	var dir: Vector3
	var spd: float
	if _flee_t > 0.0:
		_flee_t -= delta
		dir = global_position - _flee_from
		dir.y = 0.0
		dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
		spd = 6.0
		if _flee_t <= 0.0:
			_resnap()
	else:
		var to := corner_pos(_corner) - global_position
		to.y = 0.0
		if to.length() < 0.7:
			_corner = posmod(_corner + _step, 4)
			to = corner_pos(_corner) - global_position
			to.y = 0.0
		dir = to.normalized()
		spd = _speed
		if _far and global_position.y < City.CURB_H + 0.3:  # düz kaldırımda yürüyor: yeri doğrudan ilerletilir
			velocity = dir * spd
			var q := global_position + velocity * delta
			q.y = move_toward(q.y, City.CURB_H, delta)
			global_position = q
			_stuck_t = 0.0
			face_dir(dir, delta)
			animate(delta, spd)
			return

	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if is_on_floor():
		velocity.y = -0.5
		step_up(dir * spd, delta)
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	face_dir(dir, delta)
	animate(delta, spd)

	# Kaldırım kenarına vs. takılırsa yönetici uzaktayken siler.
	if get_real_velocity().length() < spd * 0.2:
		_stuck_t += delta
		if _stuck_t > 6.0:
			wants_despawn = true
	else:
		_stuck_t = 0.0


func _passenger_move(delta: float) -> void:
	var dir := Vector3.ZERO
	var spd := 0.0
	if walk_to != Vector3.INF:
		var to := walk_to - global_position
		to.y = 0.0
		arrived = to.length() < 0.6
		if not arrived:
			dir = to.normalized()
			spd = 2.6
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	velocity.y = -0.5 if is_on_floor() else velocity.y - GRAVITY * delta
	if is_on_floor():
		step_up(dir * spd, delta)
	move_and_slide()
	if spd > 0.0:
		_visual.hail = false
		face_dir(dir, delta)
		animate(delta, spd)
	else:
		face_dir(hail_face, delta, 6.0)
		animate(delta, 0.0)
		_visual.hail = hailing
		if hailing:  # sağ kol havada sallanır
			_phase += delta
			_arm_r.rotation.x = PI * 0.85
			_arm_r.rotation.z = sin(_phase * 9.0) * 0.35


## Taksi yolcusu olmaktan çıkar, sıradan yaya gibi yürümeye devam eder.
func release_passenger() -> void:
	hailing = false
	_visual.hail = false
	walk_to = Vector3.INF
	arrived = false
	_arm_r.rotation.z = 0.0
	_resnap()


## Kaçanın hızı. Kapkaççı ("thief" işaretli) yaya kovalanırken kovalayanın koşu hızından hep biraz
## yavaştır ve koştukça yorulur; ödül avı ve hikâye kaçakları hep THIEF_SPEED ile koşar.
func thief_speed() -> float:
	if not (has_meta("thief") and is_instance_valid(chaser) and chaser is OnFoot):
		return THIEF_SPEED
	var tired := lerpf(1.0, THIEF_TIRED, clampf(inverse_lerp(THIEF_TIRE.x, THIEF_TIRE.y, _run_t), 0.0, 1.0))
	return minf(THIEF_SPEED, OnFoot.RUN * (chaser as OnFoot).run_k * THIEF_VS_RUN) * tired


func _thief_move(delta: float) -> void:
	var me := global_position
	if is_instance_valid(chaser) and chaser is OnFoot:
		_run_t += delta
	var speed := thief_speed()
	if _goal == Vector3.INF or Vector2(_goal.x - me.x, _goal.z - me.z).length() < 1.0:
		_pick_goal()
	var dir := _goal - me
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	if _dodge_t > 0.0:
		_dodge_t -= delta
		dir = (dir * 0.5 + _dodge).normalized()
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	velocity.y = -0.5 if is_on_floor() else velocity.y - GRAVITY * delta
	if is_on_floor():
		step_up(dir * speed, delta)
	move_and_slide()
	if is_on_wall() and _dodge_t <= 0.0:
		var n := get_wall_normal()
		if n.dot(dir) < -0.6:  # direğe, ağaca, tezgâha karşıdan çarptı: yakın olan yanından dolaş
			_dodge = n.cross(Vector3.UP).normalized()
			if _dodge.dot(dir) < 0.0:
				_dodge = -_dodge
			_dodge_t = 0.25
	face_dir(dir, delta)
	animate(delta, speed)
	if get_real_velocity().length() < 1.0:
		_stuck_t += delta
		if _stuck_t > 0.8:  # bir şeye takıldı: başka köşeye yönel
			_stuck_t = 0.0
			_prev_goal = _goal
			_goal = Vector3.INF
	else:
		_stuck_t = 0.0


## Bulunduğu köşeden gidilebilecek köşeler: bloğun iki komşu köşesi ve yolun karşısındaki iki köşe.
## Kovalayandan en uzak olanı seçer (geldiği köşeye dönmez).
func _pick_goal() -> void:
	if _goal != Vector3.INF:
		_prev_goal = _goal
	_resnap()
	var here := corner_pos(_corner)
	var o: Vector2 = CORNERS[_corner]
	var opts: Array = []
	var mid := here.distance_to(global_position) > 2.0
	if mid:
		# kaldırımın ortasında: yalnızca bulunduğu kenarın iki ucu (blok içinden kestirme yok)
		var dx := global_position.x - (_block.x + 0.5) * City.BLOCK
		var dz := global_position.z - (_block.y + 0.5) * City.BLOCK
		for k in 4:
			var ck: Vector2 = CORNERS[k]
			if (absf(dx) > absf(dz) and ck.x == signf(dx)) or (absf(dx) <= absf(dz) and ck.y == signf(dz)):
				opts.append([corner_pos(k), _block, k])
	else:
		for st in [1, -1]:
			opts.append([corner_pos(posmod(_corner + st, 4)), _block, posmod(_corner + st, 4)])
	for axis in (0 if mid else 2):  # köşedeyse yolun karşısındaki iki köşe de seçenek
		var nb := _block + (Vector2i(int(o.x), 0) if axis == 0 else Vector2i(0, int(o.y)))
		if not City.is_block(nb):
			continue
		var no := Vector2(-o.x, o.y) if axis == 0 else Vector2(o.x, -o.y)
		var k := CORNERS.find(no)
		var r := (City.BLOCK - City.ROAD_W) * 0.5 - 1.8
		opts.append([Vector3((nb.x + 0.5) * City.BLOCK + no.x * r, City.CURB_H, (nb.y + 0.5) * City.BLOCK + no.y * r), nb, k])
	var from := chaser.global_position if is_instance_valid(chaser) else global_position
	var best: Array = opts[0]
	var bs := -INF
	for op in opts:
		var p: Vector3 = op[0]
		var sc := p.distance_to(from) + randf() * 6.0
		if _prev_goal != Vector3.INF and p.distance_to(_prev_goal) < 1.0:
			sc -= 1000.0
		if sc > bs:
			bs = sc
			best = op
	_goal = best[0]
	_block = best[1]
	_corner = best[2]


func _look_for_threats() -> void:
	for v in Vehicle.fast_ones(get_tree()):
		if not is_instance_valid(v):
			continue
		var to_me := global_position - v.global_position
		if to_me.length_squared() > 196.0:
			continue
		var vel := v.velocity_now()
		if vel.length() < 8.0:
			continue
		# yalnızca üstüne gelen araçtan kaçar: yoldan düz geçen trafik kaldırımdakini ürkütmez
		var ahead := to_me.dot(vel.normalized())
		if to_me.length() < 14.0 and ahead > 0.0 and (to_me - vel.normalized() * ahead).length() < 2.6:
			flee(v.global_position, 3.0)
			return


func _resnap() -> void:
	_block = City.block_at(global_position)
	var best := 0
	var bd := INF
	for k in 4:
		var d := corner_pos(k).distance_to(global_position)
		if d < bd:
			bd = d
			best = k
	_corner = best
