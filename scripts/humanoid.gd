class_name Humanoid
extends CharacterBody3D
## İnsan: görüntüsü HumanModel (eklemli uzuvlar, yüz, saç); yürüme animasyonu,
## araç çarpınca yere düşme ve kalkma, araca binip inerken oturma pozuna geçiş.
## Oyuncu yayası (OnFoot) ve kaldırım yayaları (Pedestrian) bundan türer.
## Fizik katmanı 3 (değer 4): araçlar insanlara fiziksel olarak takılmaz;
## çarpma, aracın kutusuyla mesafe kontrolü yapılarak algılanır.

signal knocked(by: Vehicle, speed: float)
signal hurt(amount: float)
signal died

const GRAVITY := 20.0
const STEP := 0.26             # zıplamadan çıkılan en yüksek basamak

var shirt_color := Color(0.2, 0.4, 0.8)
var pants_color := Color(0.15, 0.15, 0.2)
var skin_color := Color(0.85, 0.65, 0.5)
var health := 100.0
var is_destroyed := false
var is_down := false
var aiming := false       # sağ kol ileri uzanır (silah doğrultma)
var look_seed := 0        # 0 değilse görünüm (saç, renkler, boy) bu tohumla rastgele seçilir
var seat_k := 0.0         # 0 ayakta, 1 araçta oturur (binme/inme animasyonu)

var _visual: HumanModel
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _phase := 0.0
var _down_t := 0.0
var _hit_cd := 0.0
var _bike: Vehicle        # düştüğü motosiklet
var _over: Array[Vehicle] = []  # üstünden geçen araçlar: yerdekine çarpmaz, onu önünde sürüklemez
var _pose_tween: Tween
var _gun: GunModel
var _gun_kind := -1
var _step_s := 0.0
var _emote_t := 0.0


func _ready() -> void:
	add_to_group("humans")
	collision_layer = 4
	collision_mask = 1 | 2
	floor_snap_length = 0.3
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	_build_visual()


func _mat(c: Color) -> StandardMaterial3D:
	return HumanModel.mat(c)


func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(col)
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)


## Alt sınıflar görünümü kurulmadan önce değiştirebilir (saç, kasket...).
func _customize_look(_m: HumanModel) -> void:
	pass


func _build_visual() -> void:
	_visual = HumanModel.new()
	if look_seed != 0:
		var r := RandomNumberGenerator.new()
		r.seed = look_seed
		_visual.randomize_look(r)
	else:
		_visual.shirt_color = shirt_color
		_visual.pants_color = pants_color
		_visual.skin_color = skin_color
	_customize_look(_visual)
	shirt_color = _visual.shirt_color
	pants_color = _visual.pants_color
	skin_color = _visual.skin_color
	_visual.build_model()
	add_child(_visual)
	_leg_l = _visual.leg_l
	_leg_r = _visual.leg_r
	_arm_l = _visual.arm_l
	_arm_r = _visual.arm_r


## Görünüm değişti: gövde yeniden kurulur, eldeki silah kalır.
func relook() -> void:
	var kind := _gun_kind
	set_weapon(-1)
	var old := _visual
	_build_visual()
	_visual.transform = old.transform
	old.queue_free()
	set_weapon(kind)


## Eldeki silah: -1 silahsız, 0 tabanca, 1 hafif makineli, 2 pompalı (GunModel). Model sağ ele
## konur; kollar silahı taşıma ya da doğrultma pozuna geçer (HumanModel.hold).
func set_weapon(kind: int) -> void:
	if kind == _gun_kind and (kind < 0 or is_instance_valid(_gun)):
		return
	_gun_kind = kind
	if is_instance_valid(_gun):
		_gun.free()
	_gun = null
	_visual.hold = 0
	_visual.gun = null
	if kind < 0:
		return
	_gun = GunModel.make(kind)
	_gun.visible = false  # ilk hizalamaya kadar
	_visual.hand_r.add_child(_gun)  # elle birlikte hareket eder; yönünü HumanModel ayarlar
	_visual.gun = _gun
	_visual.hold = 2 if _gun.two_handed else 1


func weapon_kind() -> int:
	return _gun_kind


func facing_yaw() -> float:
	return _visual.rotation.y


## Namlunun dünya konumu: eldeki silahın namlu ağzı; silah görünmüyorsa göğüs hizasında, bakılan yönde.
func muzzle_pos() -> Vector3:
	if is_instance_valid(_gun) and _gun.visible and aiming:
		return _gun.muzzle.global_position
	var fwd := -_visual.global_transform.basis.z
	var hgt := 0.85 if _visual.is_kenney() else 1.45  # hazır karakterin eli daha aşağıda
	return global_position + Vector3.UP * hgt + fwd * 0.75 + _visual.global_transform.basis.x * 0.3


## Atıştan hemen önce: namluyu p noktasına çevirir (mermi silahın gösterdiği yöne gitsin).
func aim_now(p: Vector3) -> void:
	aiming = true
	_visual.aim_now(p)


## Dururken oynayan hareket ("" : bekleme). Bkz. HumanModel.EMOTES.
func set_emote(e: String) -> void:
	if _visual.emote == e:
		return
	_visual.emote = e
	_emote_t = 0.0
	if _visual.head and not _visual.is_kenney():
		_visual.head.rotation = Vector3.ZERO


func facing() -> Vector3:
	return -_visual.global_transform.basis.z


func animate(delta: float, speed: float) -> void:
	_phase += delta * speed * HumanModel.stride(speed)
	_visual.walk_pose(_phase, speed, aiming and not is_down)
	_visual.seat_pose(seat_k)
	if _visual.emote != "" and speed < 0.35:
		_emote_t += delta
		_visual.emote_pose(_emote_t)
	var s := sin(_phase)
	if speed > 0.8 and signf(s) != signf(_step_s):
		_on_step(speed)
	_step_s = s


func face_dir(dir: Vector3, delta: float, rate := 12.0) -> void:
	if Vector2(dir.x, dir.z).length() < 0.1:
		return
	_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-delta * rate))


## Kaldırım gibi alçak basamağa zıplamadan çıkar. Adım basamağın üstüne dik atılır: yürüyüş yönüne atılırsa
## verev yaklaşınca ayak kenarın üstüne varmıyor, basamak duvar gibi kalıyordu.
func step_up(hv: Vector3, delta: float) -> void:
	var hit := KinematicCollision3D.new()
	if hv.length() < 0.6 or not test_move(global_transform, hv * delta, hit):
		return
	var into := -hit.get_normal() * Vector3(1, 0, 1)
	if into.length() > 0.1 and into.dot(hv) > 0.0 and _step_onto(into.normalized()):
		return
	_step_onto(hv.normalized())


func _step_onto(dir: Vector3) -> bool:
	var up := Vector3.UP * STEP
	var fwd := dir * 0.13
	if test_move(global_transform, up) or test_move(global_transform.translated(up), fwd):
		return false
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform.translated(up + fwd), -up, hit) or hit.get_normal().y < 0.75:
		return false
	global_position += up + fwd + hit.get_travel()
	return true


## Hızla gelen bir aracın kutusunun içine girdiysek yere düş.
func check_vehicle_hits(delta: float) -> void:
	_hit_cd -= delta
	if not _over.is_empty():
		_clear_over()
	if is_down or _hit_cd > 0.0:
		return
	var probe := global_position + Vector3.UP * 0.9
	for v in Vehicle.fast_ones(get_tree()):
		if not is_instance_valid(v) or v.global_position.distance_squared_to(probe) > (16.0 if v.len_half() < 3.0 else 64.0):
			continue
		var vel := v.velocity_now()
		if vel.length() < 4.0:
			continue
		var local := v.global_transform.affine_inverse() * probe
		# uzun araçta kutu burnu da kapsar: yoksa kamyon ayaktaki insanı düşürmeden önünde iterdi
		var half := Vector2(maxf(1.35, float(v.spec.wid) * 0.5 + 0.4), maxf(2.6, v.len_half() + 0.5)) if v.moto == null else Vector2(0.75, 1.35)
		if absf(local.x) < half.x and absf(local.z) < half.y and absf(local.y) < 1.8:
			knock_down(v, vel)
			return


## Yerdeki insan araçlara çarpmaz: yoksa tamponun önünde sürüklenir, araç üstünden geçemezdi.
func _let_over(v: Vehicle) -> void:
	if not _over.has(v):
		_over.append(v)
		add_collision_exception_with(v)


## v aracının kutusu insanın durduğu yerin üstünde mi?
func _under(v: Vehicle, pad := 0.0) -> bool:
	var l := v.global_transform.affine_inverse() * (global_position + Vector3.UP * 0.5)
	return absf(l.x) < float(v.spec.wid) * 0.5 + 0.35 + pad and absf(l.z) < v.len_half() + 0.35 + pad and absf(l.y) < 2.2


## Ayağa kalkan ve üstünden araç çekilen insan araçlara yeniden çarpar.
func _clear_over() -> void:
	for i in range(_over.size() - 1, -1, -1):
		if not is_instance_valid(_over[i]):
			_over.remove_at(i)
		elif not is_down and not _under(_over[i]):
			remove_collision_exception_with(_over[i])
			_over.remove_at(i)


## Yaklaşan araçlara yol verir. Üstünde bir araç durduysa kalkmadan yanından sürünerek çıkar.
func _crawl_out(delta: float) -> bool:
	for v in Vehicle.fast_ones(get_tree()):
		if is_instance_valid(v) and not _over.has(v) and v.global_position.distance_squared_to(global_position) < 120.0:
			_let_over(v)
	if _down_t > delta or _down_t < -4.0 or is_destroyed:
		return false
	for i in _over.size():
		if is_instance_valid(_over[i]) and _under(_over[i], 0.1):
			var v := _over[i]
			var x := v.global_basis.x * Vector3(1, 0, 1)
			var side := signf((global_position - v.global_position).dot(x))
			velocity = x.normalized() * (side if side != 0.0 else 1.0) * 1.6 + Vector3.UP * velocity.y
			_down_t -= delta
			return true
	return false


func knock_down(v: Vehicle, vel: Vector3) -> void:
	is_down = true
	_down_t = 2.5
	_hit_cd = 3.0
	velocity = vel * 0.7 + Vector3.UP * (3.0 + vel.length() * 0.15)
	_let_over(v)
	health -= vel.length() * 3.0
	if not v.remote:
		v.apply_central_impulse(-vel.normalized() * 300.0)
	_set_pose(true)
	_on_knocked(v)
	knocked.emit(v, vel.length())
	if health <= 0.0 and not is_destroyed:
		health = 0.0
		is_destroyed = true
		died.emit()


## Motosikletten düşme: verilen hızla savrulur, yerde yatar ve kalkar. Kalkana dek motosiklete takılmaz.
func tumble(bike: Vehicle, vel: Vector3, damage: float) -> void:
	is_down = true
	_down_t = 2.2
	_hit_cd = 3.0
	velocity = vel
	_bike = bike
	if bike:
		add_collision_exception_with(bike)
	if Vector2(vel.x, vel.z).length() > 0.5:
		_visual.rotation.y = atan2(-vel.x, -vel.z)
	_set_pose(true)
	health -= damage
	if health <= 0.0 and not is_destroyed:
		health = 0.0
		is_destroyed = true
		died.emit()


## Mermi isabeti. Can biterse yere yığılır ve kalkmaz.
func take_hit(amount: float, from: Vector3) -> void:
	if is_destroyed:
		return
	health -= amount
	hurt.emit(amount)
	_on_shot(from)
	if health <= 0.0:
		health = 0.0
		is_destroyed = true
		is_down = true
		var away := global_position - from
		away.y = 0.0
		velocity = away.normalized() * 2.0 + Vector3.UP * 1.5
		_set_pose(true)
		died.emit()


## Alt sınıflar için kancalar.
func _on_knocked(_v: Vehicle) -> void:
	pass


func _on_shot(_from: Vector3) -> void:
	pass


func _on_step(_speed: float) -> void:
	pass


func _set_pose(lying: bool) -> void:
	if _pose_tween:
		_pose_tween.kill()
	_pose_tween = create_tween().set_parallel(true)
	_pose_tween.tween_property(_visual, "rotation:x", -PI * 0.5 if lying else 0.0, 0.3)
	_pose_tween.tween_property(_visual, "position:y", 0.15 if lying else 0.0, 0.3)


## Yerdeyken fiziği işler. true dönerse karakter yerde demektir (normal hareketi atla).
func update_down(delta: float) -> bool:
	if not is_down:
		return false
	velocity.y -= GRAVITY * delta
	if is_on_floor():
		velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
	var crawling := _crawl_out(delta)
	move_and_slide()
	if not is_destroyed and not crawling:
		_down_t -= delta
		if _down_t <= 0.0:
			is_down = false
			if is_instance_valid(_bike):
				remove_collision_exception_with(_bike)
			_bike = null
			_set_pose(false)
	return true
