class_name CarSurf
extends Node
## Araca tutunma: yayayken yanından geçen (ya da duran) bir araca Boşluk ile atlanır. Arkadan gelinirse
## tampona basıp bagaja tutunulur, yandan gelinirse tavana ya da kasaya çıkılır. Araç giderken üstünde
## yürünür, nişan alınır, F ile direksiyona geçilir. Sert dönüş, fren ve çarpışma tutuşu azaltır; biterse
## düşersin. Sürücü bir süre sonra fark eder: kimi durur, kimi seni silkelemek için gazlar.
## Konumu her fizik karesinde aracın yerel uzayından yazılır; yayanın kendi hareketi bu sırada kapalıdır.

const REACH := 1.5            # duran araçta gövdeye en büyük uzaklık (m)
const REACH_FAST := 3.0       # yanından hızla geçen araçta
const LEAP := 0.42            # araca atlama süresi (sn)
const WALK := 1.7             # tavanda yürüme hızı
const FALL_ACC := Vector2(7.5, 10.5)  # tavanda / arkada tutuşu azaltan ivme eşiği (m/sn²)
const CRASH := 6.0            # bir karede bundan büyük hız değişimi düşürür (m/sn)
const SAFE_JUMP := 9.0        # bundan hızlı giden araçtan atlayan yuvarlanır (m/sn)
const NOTICE := Vector2(3.0, 7.0)
const MIN_PAY := 100.0        # ödül için en kısa yol (m)
const MAX_PAY := 300

var game: Game
var car: Vehicle              # üstünde olduğumuz araç
var mode := ""                # "" / "top" / "back"
var at := Vector3.ZERO        # ayakların aracın yerel uzayındaki yeri
var hold := 1.0               # tutuş (0: düşersin)
var dist := 0.0               # bu binişte gidilen yol (m)
var prompt := ""
var last_end := ""            # testler için: atladi / dustu / bindi / birakti
var last_pay := 0
var driver_mood := ""         # sürücünün tepkisi: "" / dur / kac
var _leap_t := 0.0
var _from := Vector3.ZERO
var _vel := Vector3.ZERO
var _speed := 0.0
var _acc := Vector3.ZERO
var _yaw := 0.0
var _last := Vector3.INF      # en son yazdığımız konum: başkası taşıdıysa bırakırız
var _low := 0.0               # arka kenar ne kadar alçak (0..1): eller ona göre iner
var _notice := 0.0
var _noticed := false
var _near: Vehicle
var _scan := 0.0

static var _tops := {}        # araç türü -> yükseklik ızgarası


func riding() -> bool:
	return mode != ""


# ---------------------------------------------------------------- aracın üst yüzeyi

const CELL := 0.2

## Aracın yerel (x, z) noktasındaki en üst yüzeyi (y). Tür başına bir kez modelin üçgenlerinden ölçülür.
static func top_at(v: Vehicle, x: float, z: float) -> float:
	var g := _grid(v)
	var n: Vector2i = g.n
	var fx := clampf((x + float(g.w)) / CELL, 0.0, n.x - 1.001)
	var fz := clampf((z + float(g.l)) / CELL, 0.0, n.y - 1.001)
	var h: PackedFloat32Array = g.h
	var i := int(fx)
	var k := int(fz)
	var a := lerpf(h[k * n.x + i], h[k * n.x + i + 1], fx - i)
	var b := lerpf(h[(k + 1) * n.x + i], h[(k + 1) * n.x + i + 1], fx - i)
	return lerpf(a, b, fz - k)


static func _grid(v: Vehicle) -> Dictionary:
	var key := "%s%d" % [v.type, int(v.is_police)]
	if _tops.has(key):
		return _tops[key]
	var w := float(v.spec.wid) * 0.5 - 0.25
	var l := v.len_half() - 0.25
	var n := Vector2i(ceili(w * 2.0 / CELL) + 1, ceili(l * 2.0 / CELL) + 1)
	var tris: Array = []
	var inv := v.global_transform.affine_inverse()
	for m: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or m.skin != null or not m.is_visible_in_tree() or _in_person(m, v):
			continue
		var tm := m.mesh.generate_triangle_mesh()
		if tm:
			tris.append([tm, (inv * m.global_transform).affine_inverse()])
	var cs: Vector4 = v.spec.col
	var h := PackedFloat32Array()
	for k in n.y:
		for i in n.x:
			var p := Vector3(-w + i * CELL, 6.0, -l + k * CELL)
			var best := cs.w - cs.y * 0.5 + 0.3
			for t: Array in tris:
				var xf: Transform3D = t[1]
				var hit := (t[0] as TriangleMesh).intersect_ray(xf * p, (xf.basis * Vector3.DOWN).normalized())
				if not hit.is_empty():
					best = maxf(best, (xf.affine_inverse() * (hit.position as Vector3)).y)
			h.append(best)
	_tops[key] = {"n": n, "w": w, "l": l, "h": h}
	return _tops[key]


static func _in_person(n: Node, v: Vehicle) -> bool:
	while n != null and n != v:
		if n is HumanModel:
			return true
		n = n.get_parent()
	return false


## Tavana çıkınca durulacak yer: pikapta kasa, ötekilerde gövdenin en yüksek düzlüğünün ortası.
static func stand_spot(v: Vehicle) -> Vector3:
	if v.type == "pickup":
		var z := v.len_half() - 1.1
		return Vector3(0.0, top_at(v, 0.0, z), z)
	var l := v.len_half() - 0.3
	var top := -INF
	var z := -l
	while z <= l:
		top = maxf(top, top_at(v, 0.0, z))
		z += CELL
	var sum := 0.0
	var cnt := 0
	z = -l
	while z <= l:
		if top_at(v, 0.0, z) > top - 0.14:
			sum += z
			cnt += 1
		z += CELL
	z = sum / maxf(cnt, 1.0)
	return Vector3(0.0, top_at(v, 0.0, z), z)


## Arkada tutunurken ayakların yeri: tampon hizası, gövdenin hemen arkası.
static func back_spot(v: Vehicle) -> Vector3:
	var cs: Vector4 = v.spec.col
	return Vector3(0.0, maxf(cs.w - cs.y * 0.5 + 0.12, -0.25), v.len_half() + 0.2)


# ---------------------------------------------------------------- araca atlama

func _can_ride(v: Vehicle) -> bool:
	return is_instance_valid(v) and not v.is_destroyed and v.moto == null and v.boat == null and v.air == null and v.global_basis.y.y > 0.7


func _me() -> OnFoot:
	return game.walker if is_instance_valid(game.walker) else null


## Atlanabilecek en yakın araç (yoksa null).
func find() -> Vehicle:
	var w := _me()
	if w == null or w.sky or w.swimming or w.skiing or w.is_down or w.is_destroyed or w.in_car_anim():
		return null
	var best: Vehicle = null
	var bd := INF
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v == null or v.global_position.distance_squared_to(w.global_position) > 81.0 or not _can_ride(v):
			continue
		var l := v.global_transform.affine_inverse() * w.global_position
		var cs: Vector4 = v.spec.col
		if absf(l.y - (cs.w - cs.y * 0.5)) > 1.9 + maxf(w.velocity.y, 0.0) * 0.1:
			continue
		var d := Vector2(maxf(absf(l.x) - cs.x * 0.5, 0.0), maxf(absf(l.z) - cs.z * 0.5, 0.0)).length()
		var fast := clampf((v.velocity_now() - w.velocity).length() / 8.0, 0.0, 1.0)
		if d < lerpf(REACH, REACH_FAST, fast) and d < bd:
			bd = d
			best = v
	return best


## Boşluk: yakında araç varsa ona atlar. true: atladı (zıplama yapılmaz).
func grab() -> bool:
	if riding() or game.game_state != "play" or game.street.playing() or game.poyraz.busy():
		return false
	var v := find()
	if v == null:
		return false
	var l := v.global_transform.affine_inverse() * _me().global_position
	start(v, "back" if l.z > v.len_half() - 0.35 and absf(l.x) < float(v.spec.wid) * 0.75 else "top")
	return true


func start(v: Vehicle, how: String) -> void:
	var w := _me()
	car = v
	mode = how
	_from = v.global_transform.affine_inverse() * w.global_position
	at = _target()
	_leap_t = 0.0
	_vel = v.velocity_now()
	_speed = _vel.length()
	_acc = Vector3.ZERO
	_low = clampf((1.15 - (top_at(v, 0.0, v.len_half() - 0.3) - back_spot(v).y)) / 0.6, 0.0, 1.0)
	_yaw = v.global_rotation.y
	_last = w.global_position
	hold = 1.0
	dist = 0.0
	last_end = ""
	last_pay = 0
	driver_mood = ""
	_noticed = false
	_notice = randf_range(NOTICE.x, NOTICE.y)
	w.begin_ride(v)
	Sfx.play("step", w.global_position, -6.0, 0.8, 5.0)
	if v.is_police and v.ai != null:
		game.wanted.add_heat(1.0, "Polis aracının üstüne çıktın!")


func _target() -> Vector3:
	return back_spot(car) if mode == "back" else stand_spot(car)


# ---------------------------------------------------------------- her kare

func _physics_process(delta: float) -> void:
	prompt = ""
	if not riding():
		_scan -= delta
		if _scan <= 0.0:
			_scan = 0.1
			_near = find() if game.game_state == "play" and not game.in_car() else null
		if is_instance_valid(_near) and _me() != null and not game.street.playing():
			prompt = "Boşluk: Arabaya atla" if _near.velocity_now().length() > 3.0 else "Boşluk: Arabanın üstüne çık"
		return
	if game.game_state != "play":
		return
	var tips := ["Boşluk: Atla"]
	if mode == "back":
		tips.append("İleri: Üstüne tırman")
	if hold < 0.6:
		tips.push_front("DÜŞÜYORSUN, TUTUN!")
	elif dist > 20.0:
		tips.append("%d m" % int(dist))
	prompt = "   ·   ".join(tips)


## Yayanın fizik karesi (OnFoot çağırır). inp: x sağ, y geri; yaw: kameranın yönü.
func ride_step(w: OnFoot, delta: float, inp: Vector2, yaw: float) -> void:
	if not is_instance_valid(car):
		_drop(w, _vel, "dustu")
		return
	if w.is_destroyed or w.is_down:
		_leave(w, "dustu")
		return
	if _last.distance_to(w.global_position) > 2.5:  # başka bir olay (ev, hastane, kayıt) bizi taşıdı
		_leave(w, "birakti")
		return
	var v := car.velocity_now()
	var jolt := (v - _vel).length()
	var raw := (v - _vel) / maxf(delta, 0.001)
	_speed = maxf(v.length(), _vel.length())  # çarpınca araç durur ama biz o hızla savruluruz
	var before := _vel
	_vel = v
	_acc = _acc.lerp(raw * Vector3(1, 0, 1), 1.0 - exp(-delta * 7.0))
	if car.is_destroyed or jolt > CRASH or car.global_basis.y.y < 0.45:
		_drop(w, before * 0.6 + Vector3.UP * 4.0, "dustu")
		return
	var turn := wrapf(car.global_rotation.y - _yaw, -PI, PI)
	_yaw = car.global_rotation.y
	if w.camera:
		w.camera.yaw += turn
	_leap_t += delta
	var land := _leap_t >= LEAP
	if land:
		dist += Vector2(v.x, v.z).length() * delta
		_grip(delta, w)
		if hold <= 0.0:
			_drop(w, v * 0.75 + Vector3.UP * 3.0, "dustu")
			return
		if w.controls_enabled and Input.is_action_just_pressed("handbrake"):
			jump(w, inp, yaw)
			return
		_move(w, delta, inp, yaw)
		_driver(delta)
	var u := clampf(_leap_t / LEAP, 0.0, 1.0)
	var p := _from.lerp(at, smoothstep(0.0, 1.0, u))
	p.y += sin(u * PI) * 0.45
	var world := car.global_transform * p
	if land and _blocked(w.global_position + Vector3.UP * 1.1, world + Vector3.UP * 1.1):
		_drop(w, v * -0.15 + Vector3.UP * 2.0, "dustu")
		return
	w.global_position = world
	w.velocity = v
	_last = world
	var local_acc := car.global_basis.inverse() * _acc
	w.ride_pose(delta, "" if not land else mode, Vector2(local_acc.x, local_acc.z), v.length(), car, _low, inp.length() if mode == "top" else 0.0)


## Tavandayken alçak bir üst geçide ya da duvara çarpmak.
func _blocked(a: Vector3, b: Vector3) -> bool:
	if a.distance_squared_to(b) < 0.0025:
		return false
	return not game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()


func _grip(delta: float, w: OnFoot) -> void:
	var lim := FALL_ACC.x if mode == "top" else FALL_ACC.y
	if w.aiming:
		lim -= 1.5
	var over := _acc.length() - lim
	if over > 0.0:
		hold = maxf(hold - (0.25 + over * 0.14) * delta, 0.0)
	else:
		hold = minf(hold + 0.35 * delta, 1.0)


func _move(w: OnFoot, delta: float, inp: Vector2, yaw: float) -> void:
	if inp.length() < 0.2:
		if mode == "top":
			at.y = move_toward(at.y, top_at(car, at.x, at.z), delta * 3.0)
		return
	var dir := car.global_basis.inverse() * Vector3(inp.x, 0.0, inp.y).rotated(Vector3.UP, yaw)
	if mode == "back":
		if dir.z < -0.45 and _leap_t > LEAP + 0.35:  # öne doğru: üstüne tırman
			mode = "top"
			_from = at
			at = _target()
			_leap_t = 0.0
		return
	var n := at + Vector3(dir.x, 0.0, dir.z) * WALK * delta
	var w2 := float(car.spec.wid) * 0.5 - 0.28
	var l2 := car.len_half() - 0.28
	if n.z > l2 and dir.z > 0.5 and car.type != "pickup":  # arka kenardan aşağı: bagaja tutun
		mode = "back"
		_from = at
		at = _target()
		_leap_t = 0.0
		return
	n.x = clampf(n.x, -w2, w2)
	n.z = clampf(n.z, -l2, l2)
	n.y = move_toward(at.y, top_at(car, n.x, n.z), delta * 3.5)
	at = n


## Sürücü bir süre sonra üstündekini fark eder.
func _driver(delta: float) -> void:
	if _noticed or car.ai == null or car.is_police or not car.ai is TrafficAI or _vel.length() < 2.0:
		return
	_notice -= delta
	if _notice > 0.0:
		return
	_noticed = true
	react(["", "dur", "kac"][[0, 0, 0, 1, 1, 2, 2, 2][randi() % 8]])


func react(mood: String) -> void:
	driver_mood = mood
	if mood == "" or not is_instance_valid(car) or not car.ai is TrafficAI:
		return
	(car.ai as TrafficAI).shake_off(mood)
	_shout("İn arabamın üstünden!" if mood == "dur" else "Tutunamazsın orada!")


func _shout(text: String) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 72
	l.outline_size = 16
	l.modulate = Color(1.0, 0.45, 0.3)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.006
	l.position = Vector3(0, 1.6, -car.len_half())
	car.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(3.0)
	tw.tween_callback(l.queue_free)
	var h := AudioStreamPlayer3D.new()  # korna sesi döngülüdür: kısa çalıp susar
	h.bus = "SFX"
	h.stream = game.sfx.horn_player.stream
	h.unit_size = 10.0
	car.add_child(h)
	h.play()
	var ht := h.create_tween()
	ht.tween_interval(0.7)
	ht.tween_callback(h.queue_free)


# ---------------------------------------------------------------- inme ve düşme

func jump(w: OnFoot, inp := Vector2.ZERO, yaw := 0.0) -> void:
	var side := Vector3(inp.x, 0.0, inp.y).rotated(Vector3.UP, yaw)
	if side.length() < 0.2:
		side = car.global_basis.z if mode == "back" else car.global_basis.x
	var c := car
	var v := _vel
	_leave(w, "atladi")
	w.leap_off(c, v + side.normalized() * 3.2 + Vector3.UP * 4.6)


func _drop(w: OnFoot, vel: Vector3, why: String) -> void:
	var c := car if is_instance_valid(car) else null
	var speed := maxf(_speed, _vel.length())
	_leave(w, why)
	game.camera.add_shake(0.5)
	game.audio.crash(clampf(speed * 0.6, 4.0, 12.0))
	if speed < 3.0:
		w.leap_off(c, vel)
		return
	w.tumble(c, vel, clampf((speed - 5.0) * 2.2, 3.0, 45.0))
	game.hud.show_message("Arabadan düştün!")


## Araca geçiş (F), taşınma ya da ölüm: hareket yayanındır.
func finish(why: String) -> void:
	if riding():
		var w := _me()
		if w:
			_leave(w, why)
		else:
			mode = ""
			car = null


func _leave(w: OnFoot, why: String) -> void:
	if is_instance_valid(car) and car.ai is TrafficAI:
		(car.ai as TrafficAI).calm_down()
	last_end = why
	mode = ""
	car = null
	_scan = 0.4
	_near = null
	w.end_ride()
	var m := int(dist)
	game.stats["araba_sorf"] = float(game.stats.get("araba_sorf", 0.0)) + dist
	if m > int(game.stats.get("araba_sorf_rekor", 0)):
		game.stats["araba_sorf_rekor"] = m
	if (why == "atladi" or why == "bindi") and dist >= MIN_PAY:
		last_pay = mini(int(dist * 0.4), MAX_PAY)
		game.economy.add(last_pay)
		game.hud.show_message("Araba sörfü: %d m, +%s" % [m, Economy.fmt(last_pay)])
