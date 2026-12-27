class_name DropTower
extends ParkRide
## Serbest düşüş kulesi: halka 39 m'ye çıkar, belirsiz bir süre bekler, bırakılır; aşağıda manyetik fren tutar.
## Sonra bir kez daha yarı boydan düşer. Tepeden bütün şehir görünür.

const REST := 0.25
const TOP := 39.0
const HALF := 24.0
const BRAKE := 13.0             # frenin başladığı yükseklik
const UP_V := 3.6

var y := REST
var v := 0.0
var state := "bekle"            # bekle / cik / dur / dus / fren
var round_ := 0
var thrill := Thrill.new()
var gy := 1.0
var top_v := 0.0
var ring: Node3D
var me: HumanModel
var riders: Array[HumanModel] = []

var _wait := 8.0
var _goal := TOP
var _dec := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(LunaparkSite.spawn("kule"))
	ring = LunaparkSite.spawn("halka")
	add_child(ring)
	ring.position.y = y


func people() -> void:
	for k in [1, 4, 7, 10]:        # 3: oyuncunun yeri (şehre bakar)
		riders.append(_seat(k, null))
		await get_tree().process_frame


func _seat(k: int, from: HumanModel) -> HumanModel:
	var a := TAU * k / 12.0
	var d := Vector3(cos(a), 0, sin(a))
	var m := sit(ring, d * 1.92 + Vector3(0, 0.18, 0), from, 700 + k)
	m.rotation.y = atan2(-d.x, -d.z)
	return m


func home() -> void:
	y = REST
	v = 0.0
	gy = 1.0
	state = "bekle"
	round_ = 0
	_wait = 11.0
	ring.position.y = y


func _go(dt: float) -> void:
	var a := 0.0
	match state:
		"bekle":
			_wait -= dt
			if _wait <= 0.0 and not done:
				state = "cik"
				_goal = TOP
				Sfx.play("ride_bell", ring.global_position, -6.0, 1.1)
		"cik":
			var want := minf(UP_V, 0.4 + (_goal - y) * 1.5)
			v = move_toward(v, want, 3.0 * dt)
			y += v * dt
			if y >= _goal - 0.05:
				state = "dur"
				v = 0.0
				_wait = rng.randf_range(1.0, 3.6)
		"dur":
			_wait -= dt
			if _wait <= 0.0:
				state = "dus"
				Sfx.play("ride_release", ring.global_position, -2.0)
				Sfx.play("ride_scream", ring.global_position, -5.0, 1.06)
		"dus":
			a = -CoasterTrack.G
			v += a * dt
			y += v * dt
			if y <= BRAKE:
				state = "fren"
				_dec = v * v / (2.0 * (y - REST - 0.6))
		"fren":
			a = _dec
			v = minf(v + a * dt, -0.6)
			y += v * dt
			if y <= REST + 0.02:
				y = REST
				v = 0.0
				round_ += 1
				_wait = 1.2
				if round_ == 1:
					state = "cik"
					_goal = HALF
				else:
					home()
					done = park != null
	gy = lerpf(gy, 1.0 + a / CoasterTrack.G, 1.0 - exp(-dt * 25.0))
	top_v = maxf(top_v, -v)


func _run(delta: float) -> void:
	var n := maxi(ceili(delta / 0.004), 1)
	for i in n:
		_go(delta / n)
	ring.position.y = y
	for k in riders.size():
		riders[k].cheer = move_toward(riders[k].cheer, 1.0 if state == "dus" or (state == "dur" and k % 2 == 0) else 0.0, delta * 4.0)


func idle(delta: float) -> void:
	_run(delta)


func board(p: Lunapark) -> void:
	super(p)
	home()
	_wait = 1.6
	thrill = Thrill.new()
	top_v = 0.0
	me = _seat(3, p.look())
	me.visible = false             # yalnızca dışarıdan bakarken görünür
	_look = Vector2(0, -0.12)


func leave() -> void:
	if is_instance_valid(me):
		me.queue_free()
	me = null
	home()
	super()


func tick(delta: float) -> void:
	_run(delta)
	var lively := state in ["dur", "dus", "fren"]
	var sick := thrill.sick_count
	thrill.step(delta, park.hands_up(), gy, lively)
	if thrill.sick_count > sick:
		Sfx.play("ride_sick", Vector3.INF, -4.0)
		park.pop("MİDEN BULANDI", Ui.KIRMIZI)
	me.visible = wide
	me.cheer = move_toward(me.cheer, 1.0 if thrill.hands else 0.0, delta * 5.0)


func view() -> Transform3D:
	var dt := get_process_delta_time()
	var x := global_transform
	if wide:
		var at_ := ring.global_position + Vector3(0, 1.2, 0)
		return turn_head(Transform3D(Basis.IDENTITY, at_ + x.basis * Vector3(4.5, 1.4, 8.5)).looking_at(at_, Vector3.UP), dt)
	var eye := ring.global_position + x.basis * Vector3(0, 1.42, 2.12)
	return turn_head(Transform3D(x.basis * Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.16), eye), dt)


func result() -> Dictionary:
	var p := roundi(thrill.score)
	return {"puan": p, "bilet": clampi(p / 60, 1, 12), "satir": ["Düşüş hızı  %d km/sa" % roundi(top_v * 3.6), "Mide  %s" % ("sağlam" if thrill.sick_count == 0 else "bulandı")]}
