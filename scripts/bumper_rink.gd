class_name BumperRink
extends ParkRide
## Çarpışan arabalar: 24 x 16 m pistte 7 araba, 75 saniye. Çarpan, hızına göre puan alır; yandan ve arkadan
## çarpmak daha değerlidir. Araçlar düz pistte kayan disklerdir (kütleleri eşit, esnek çarpışma). Rakipler kendi
## aralarında da çarpışır. Oyuncu yokken arabalar puansız dolaşır.

const HX := 12.0
const HZ := 8.0
const FLOOR := 0.12
const R := 0.93                 # tamponun yarıçapı
const COUNT := 7
const TIME := 75.0
const TOP := 5.6
const ACC := 7.0
const HIT_V := 1.5              # bundan yavaş değen puan almaz
const NAMES := ["Sen", "Pala", "Cimcime", "Dayı", "Fırtına", "Kaptan", "Bücür"]
const COLS := [Color(0.86, 0.12, 0.1), Color(0.1, 0.35, 0.8), Color(0.95, 0.45, 0.7), Color(0.15, 0.6, 0.3), Color(0.98, 0.72, 0.1), Color(0.1, 0.65, 0.7), Color(0.55, 0.25, 0.75)]


class Car:
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var yaw := 0.0
	var spin := 0.0
	var gas := 0.0
	var turn := 0.0
	var node: Node3D
	var man: HumanModel
	var points := 0
	var hits := 0
	var foe := -1               # kovaladığı araba
	var think := 0.0
	var back := 0.0             # sıkışınca geri gider
	var stuck := 0.0
	var skill := 1.0
	var tilt := Vector2.ZERO

	func fwd() -> Vector2:
		return Vector2(sin(yaw), cos(yaw))


var cars: Array[Car] = []
var clock := 0.0
var state := "bos"              # bos / say / oyun / son
var drive := Vector2.INF        # testler: (direksiyon, gaz)
var _t := 0.0
var _cd := {}                   # son çarpışmanın süresi, "a:b"
var _hum: AudioStreamPlayer3D
var _spark: OmniLight3D
var _cam_p := Vector3.ZERO
var _cam_yaw := 0.0
var _last := 0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(LunaparkSite.spawn("pist"))
	rng.seed = 55
	for k in COUNT:
		var c := Car.new()
		c.node = LunaparkSite.spawn("carpisan", COLS[k])
		add_child(c.node)
		c.skill = 0.72 + 0.045 * k
		cars.append(c)
	_hum = AudioStreamPlayer3D.new()
	_hum.bus = "SFX"
	_hum.unit_size = 7.0
	_hum.max_distance = 60.0
	_hum.position.y = 1.5
	add_child(_hum)
	_spark = OmniLight3D.new()
	_spark.light_color = Color(0.7, 0.85, 1.0)
	_spark.omni_range = 7.0
	_spark.visible = false
	add_child(_spark)
	line_up()


func people() -> void:
	for k in range(1, COUNT):
		cars[k].man = sit(cars[k].node, Vector3(0, -0.06, -0.46), null, 500 + k)
		await get_tree().process_frame


func line_up() -> void:
	for k in COUNT:
		var c := cars[k]
		var a := TAU * k / COUNT + PI * 0.5
		c.p = Vector2(cos(a) * 8.0, sin(a) * 5.0)
		c.v = Vector2.ZERO
		c.yaw = atan2(-c.p.x, -c.p.y)
		c.spin = 0.0
		c.points = 0
		c.hits = 0
		c.foe = -1
		c.think = 0.0
		c.back = 0.0
		c.stuck = 0.0
	_cd.clear()
	_place()


func _place() -> void:
	for c in cars:
		c.node.position = Vector3(c.p.x, FLOOR, c.p.y)
		c.node.rotation = Vector3(c.tilt.y, c.yaw, c.tilt.x)


## Bir fizik adımı: önce motorlar, sonra çarpışmalar.
func sim(dt: float, live: bool) -> void:
	for k in COUNT:
		var c := cars[k]
		if k > 0:
			_brain(k, dt, live)
		c.yaw += (c.turn * 2.7 * (0.45 + 0.55 * clampf(c.v.length() / 2.5, 0.0, 1.0)) * (1.0 if c.gas >= 0.0 else -1.0) + c.spin) * dt
		c.spin *= exp(-dt * 3.2)
		var f := c.fwd()
		var along := c.v.dot(f)
		var side := c.v - f * along
		along += c.gas * ACC * (c.skill if k > 0 and live else (0.45 if not live else 1.0)) * dt * clampf(1.0 - along * signf(c.gas) / TOP, 0.0, 1.0)
		along *= exp(-dt * (0.25 if c.gas != 0.0 else 1.1))
		c.v = f * along + side * exp(-dt * 3.4)
		c.p += c.v * dt
		c.tilt = c.tilt.lerp(Vector2.ZERO, 1.0 - exp(-dt * 9.0))
		_wall(c)
	for key: String in _cd.keys():
		_cd[key] -= dt
		if _cd[key] <= 0.0:
			_cd.erase(key)
	for a in COUNT:
		for b in range(a + 1, COUNT):
			_touch(a, b, live)


func _wall(c: Car) -> void:
	for ax in 2:
		var lim: float = ((HX if ax == 0 else HZ) - R)
		if absf(c.p[ax]) > lim:
			var s := signf(c.p[ax])
			c.p[ax] = lim * s
			if c.v[ax] * s > 0.0:
				var u := c.v[ax] * s
				c.v[ax] = -c.v[ax] * 0.55
				if u > 1.2:
					c.spin += c.fwd().cross(Vector2.RIGHT if ax == 0 else Vector2.DOWN) * s * u * 0.25
					_thud(c.p, u * 0.6)


func _touch(a: int, b: int, live: bool) -> void:
	var x := cars[a]
	var y := cars[b]
	var d := y.p - x.p
	var l := d.length()
	if l >= R * 2.0 or l < 0.001:
		return
	var n := d / l
	x.p -= n * (R * 2.0 - l) * 0.5
	y.p += n * (R * 2.0 - l) * 0.5
	var va := x.v.dot(n)            # x'in y'ye yaklaşma hızı
	var vb := -y.v.dot(n)
	var u := va + vb
	if u <= 0.0:
		return
	var j := u * 0.94               # esneklik 0,88
	x.v -= n * j
	y.v += n * j
	x.spin += x.fwd().cross(n) * u * 0.22
	y.spin -= y.fwd().cross(n) * u * 0.22
	x.tilt += Vector2(-n.dot(Vector2(cos(x.yaw), -sin(x.yaw))), n.dot(x.fwd())) * u * 0.02
	y.tilt -= Vector2(-n.dot(Vector2(cos(y.yaw), -sin(y.yaw))), n.dot(y.fwd())) * u * 0.02
	_thud((x.p + y.p) * 0.5, u)
	var key := "%d:%d" % [a, b]
	if not live or u < HIT_V or _cd.has(key):
		return
	_cd[key] = 0.7
	var who := a if va >= vb else b
	var hit := b if who == a else a
	var dir := n if who == a else -n
	if cars[who].v.length() < 0.01 and maxf(va, vb) < HIT_V * 0.6:
		return
	var pts := 1 + (1 if u > 4.0 else 0) + (1 if u > 6.5 else 0)
	var rear := cars[hit].fwd().dot(dir) > -0.35    # karşıdan değil: yandan ya da arkadan
	if rear:
		pts += 1
	cars[who].points += pts
	cars[who].hits += 1
	if who == 0 and park:
		park.pop("+%d%s" % [pts, "  ARKADAN" if cars[hit].fwd().dot(dir) > 0.5 else ("  YANDAN" if rear else "")], Ui.SARI)
		park.game.camera.add_shake(0.2)
	elif hit == 0 and park:
		park.pop("%s çarptı" % NAMES[who], Ui.KIRMIZI)


func _thud(p: Vector2, u: float) -> void:
	if u < 0.8 or not _near(45.0):
		return
	Sfx.play("ride_bump", global_transform * Vector3(p.x, 0.5, p.y), linear_to_db(clampf(u / 7.0, 0.12, 1.0)) - 3.0, rng.randf_range(0.9, 1.12))


func _near(r: float) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(global_position) < r


## Rakip: birini seçer, önünü kesecek noktaya sürer, sıkışırsa geri çekilir.
func _brain(k: int, dt: float, live: bool) -> void:
	var c := cars[k]
	c.think -= dt
	if c.think <= 0.0 or c.foe < 0:
		c.think = rng.randf_range(2.0, 4.5)
		var best := INF
		for o in COUNT:
			if o == k or (o == 0 and not live):
				continue
			var cost := cars[o].p.distance_to(c.p) + rng.randf_range(0.0, 9.0) - (2.0 if o == 0 else 0.0)
			if cost < best:
				best = cost
				c.foe = o
	if c.back > 0.0:
		c.back -= dt
		c.gas = -0.9
		return
	c.stuck = c.stuck + dt if c.v.length() < 0.6 else 0.0
	if c.stuck > 0.6:
		c.stuck = 0.0
		c.back = rng.randf_range(0.5, 0.9)
		c.turn = 1.0 if rng.randf() < 0.5 else -1.0
		return
	var foe := cars[c.foe]
	var to := foe.p + foe.v * clampf(c.p.distance_to(foe.p) / 7.0, 0.0, 0.7) - c.p
	var off := wrapf(atan2(to.x, to.y) - c.yaw, -PI, PI)
	c.turn = clampf(off * 2.2, -1.0, 1.0)
	c.gas = 1.0 if absf(off) < 1.5 else 0.55


func _run(delta: float, live: bool) -> void:
	var n := maxi(ceili(delta / 0.0085), 1)
	for i in n:
		sim(delta / n, live)
	_place()
	for c in cars:
		if c.man:
			c.man.seat_pose(1.0, -c.turn)
	_t += delta
	if _near(40.0) and fmod(_t, 0.7) < 0.05 and not _spark.visible:   # antenden sıçrayan kıvılcım
		var c := cars[rng.randi() % COUNT]
		_spark.position = Vector3(c.p.x, 3.9, c.p.y)
		_spark.light_energy = 3.0
		_spark.visible = true
	elif _spark.visible:
		_spark.light_energy -= delta * 30.0
		_spark.visible = _spark.light_energy > 0.0
	var on := _near(55.0)
	if on and not _hum.playing and Sfx.inst and Sfx.inst.lib.has("ride_hum"):
		_hum.stream = Sfx.inst.lib["ride_hum"][0]
		_hum.play()
	elif not on and _hum.playing:
		_hum.stop()
	_hum.volume_db = -9.0
	_hum.pitch_scale = 0.8 + 0.05 * cars[0].v.length()


func idle(delta: float) -> void:
	state = "bos"
	cars[0].gas = 0.0
	cars[0].turn = 0.0
	_run(delta, false)


# ---------------------------------------------------------------- oyuncu bindi

func board(p: Lunapark) -> void:
	super(p)
	line_up()
	cars[0].man = sit(cars[0].node, Vector3(0, -0.06, -0.46), p.look())
	(cars[0].node.find_child("anten", true, false) as Node3D).visible = false   # kameranın önünü kapatmasın
	state = "say"
	clock = TIME
	_t = 0.0
	_last = 3
	_cam_yaw = cars[0].yaw
	_cam_p = Vector3.ZERO


func leave() -> void:
	if cars[0].man:
		cars[0].man.queue_free()
		cars[0].man = null
	(cars[0].node.find_child("anten", true, false) as Node3D).visible = true
	line_up()
	state = "bos"
	super()


func tick(delta: float) -> void:
	match state:
		"say":
			_t += delta
			var left := 3 - int(_t)
			if left != _last:
				_last = left
				Sfx.play("switch", Vector3.INF, -4.0, 0.8)
			if _t >= 3.0:
				state = "oyun"
				Sfx.play("ride_bell", global_position, 0.0)
		"oyun":
			var c := cars[0]
			var d := drive if drive != Vector2.INF else Vector2(Input.get_axis("steer_right", "steer_left"), Input.get_axis("brake", "accelerate"))
			c.turn = clampf(d.x, -1.0, 1.0)
			c.gas = clampf(d.y, -0.8, 1.0)
			clock -= delta
			_run(delta, true)
			if clock <= 0.0:
				clock = 0.0
				state = "son"
				_t = 0.0
				Sfx.play("ride_bell", global_position, 0.0, 0.85)
		"son":
			_t += delta
			for c in cars:
				c.gas = 0.0
				c.v *= exp(-delta * 2.0)
				c.think = 9.0
			_place()
			done = _t > 1.4


## Sıralama: araba numaraları, çok puandan aza. Eşitlikte oyuncu önde sayılır.
func ranking() -> Array:
	var r := range(COUNT)
	r.sort_custom(func(a: int, b: int) -> bool: return cars[a].points > cars[b].points or (cars[a].points == cars[b].points and a < b))
	return r


func view() -> Transform3D:
	var dt := get_process_delta_time()
	var c := cars[0]
	var at_ := Vector3(c.p.x, FLOOR + 1.15, c.p.y)
	_cam_yaw = lerp_angle(_cam_yaw, c.yaw, 1.0 - exp(-dt * 4.0))
	var want := at_ + Vector3(-sin(_cam_yaw) * 4.6, 1.75, -cos(_cam_yaw) * 4.6)
	want.x = clampf(want.x, -HX - 0.6, HX + 0.6)
	want.z = clampf(want.z, -HZ - 0.4, HZ + 0.4)
	_cam_p = want if _cam_p == Vector3.ZERO else _cam_p.lerp(want, 1.0 - exp(-dt * 9.0))
	var x := Transform3D(Basis.IDENTITY, _cam_p).looking_at(at_ + Vector3(sin(_cam_yaw), 0.0, cos(_cam_yaw)) * 1.8, Vector3.UP)
	return turn_head(global_transform * x, dt)


func result() -> Dictionary:
	var place := ranking().find(0) + 1
	var t: int = [22, 14, 9, 5, 3, 2, 1][place - 1] + cars[0].points / 8
	return {"puan": cars[0].points, "bilet": t, "yer": place, "satir": ["%d. oldun   ·   %d çarpma" % [place, cars[0].hits], "Birinci: %s, %d puan" % [NAMES[ranking()[0]], cars[ranking()[0]].points]]}
