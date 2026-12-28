extends Node
## --ezme-test: araç bir yayaya çarpınca ne yapıyor? Trafik aracı ve oyuncunun aracı ayakta duran, yerde yatan
## ve kalkmakta olan yayanın üstünden hız kesmeden geçmeli; araç yayanın üstünde durup beklememeli.

const X0 := 236.0

var game: Game
var _fails := 0
var _z := 7.0 * City.BLOCK + City.LANE


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[ezme] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _traffic(x: float) -> Vehicle:
	var a := Vector2i(floori(x / City.BLOCK), 7)
	var v: Vehicle = game._spawn_ai_car({"pos": Vector3(x, 0.0, _z), "from": a, "to": a + Vector2i.RIGHT, "dir": Vector3.RIGHT}, false)
	game.traffic.cars.append(v)
	(v.ai as TrafficAI).cruise_speed = 10.0
	if v.moto != null:  # motosiklet yayaya çarpınca devrilebilir: burada araba ölçülür
		game.traffic.cars.erase(v)
		v.free()
		return _traffic(x)
	return v


func _ped(x: float, down := false) -> Pedestrian:
	var p := Pedestrian.new()
	p.city = game.city
	p.position = Vector3(x, 0.05, _z)
	p.posted = true
	p._scan = 1e9  # kaçmasın, yerinde dursun
	game.add_child(p)
	if down:
		p.surrender(60.0)
	return p


## Araç kurbanın üstünden geçip arkasında bırakana dek izler.
## Döner: [geçti mi, yolun kaç katı hızla (en düşük / çarpma hızı), kurbanın sürüklendiği yol (m), süre]
func _watch(v: Vehicle, h: Humanoid, secs: float) -> Array:
	var x0 := h.global_position.x
	var first := 0.0
	var lo := INF
	for k in int(secs * 60.0):
		await get_tree().physics_frame
		if not is_instance_valid(v) or not is_instance_valid(h):
			print("[ezme] silindi: arac %s, insan %s" % [is_instance_valid(v), is_instance_valid(h)], " t=", k)
			return [false, 0.0, 0.0, k / 60.0]
		var gap := h.global_position.x - v.global_position.x
		if gap < 5.0 and first == 0.0:
			first = v.forward_speed
		if first > 0.0:
			lo = minf(lo, v.forward_speed)
		if gap < -(v.len_half() + 1.5):
			return [true, lo / first, h.global_position.x - x0, k / 60.0]
	return [false, lo / maxf(first, 0.1), h.global_position.x - x0, secs]


func _result(what: String, r: Array, drag: float) -> void:
	_check(r[0] and r[1] > 0.75 and r[2] < drag, "%s: %s, hiz %%%d, suruklenme %.1f m, %.1f sn" % [what, "ustunden gecti" if r[0] else "GECMEDI", roundi(r[1] * 100.0), r[2], r[3]])


## Yayayı ayağa kaldırıp ya da yatırıp yolun ortasına koyar.
func _me(down: bool) -> OnFoot:
	var w := game.walker
	w.health = 100.0
	w.is_down = down
	w._down_t = 2.0
	w._hit_cd = 0.0
	w._set_pose(down)
	w.velocity = Vector3.ZERO
	w.global_position = Vector3(X0, 0.05, _z)
	return w


func _run() -> void:
	game.peds.set_physics_process(false)
	game.traffic.set_physics_process(false)
	game.rage.enabled = false
	game.daynight.hours = 15.0
	await _frames(30)
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.traffic.cars.clear()
	if game.in_car():
		game._exit_car(true)
	game.walker.global_position = Vector3(X0, 0.3, _z + 14.0)
	await _frames(90)  # kamera gelsin: uzaktaki yaya çarpmayı hesaplamaz
	for down in [false, true]:
		var st := "yatan" if down else "ayaktaki"
		var v := _traffic(X0 - 20.0)
		var p := _ped(X0, down)
		_result("trafik, %s yaya" % st, await _watch(v, p, 6.0), 9.0)
		v.queue_free()
		p.queue_free()
		await _frames(5)
		v = _traffic(X0 - 20.0)
		var w := _me(down)
		_result("trafik, %s oyuncu" % st, await _watch(v, w, 6.0), 9.0)
		v.queue_free()
		await _frames(5)
	_me(false).global_position.z += 14.0  # yoldan çekil
	for type: String in ["truck", "van"]:
		var v := _drive(9.0, type)
		var p := _ped(X0)
		_result("%s, ayaktaki yaya" % type, await _watch(v, p, 6.0), 9.0)
		v.queue_free()
		p.queue_free()
		await _frames(5)
	for speed: float in [6.0, 14.0, 25.0]:
		for down in [false, true]:
			var v := _drive(speed)
			var p := _ped(X0, down)
			_result("%d m/sn, %s yaya" % [speed, "yatan" if down else "ayaktaki"], await _watch(v, p, 6.0), 4.0 + speed * 0.7)
			v.queue_free()
			p.queue_free()
			await _frames(5)
	await _parked()
	await _rage()
	print("[ezme] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _drive(speed: float, type := "sedan") -> Vehicle:
	var v := Vehicle.new()
	v.configure(type, true)
	v.position = Vector3(X0 - 14.0, 1.2 if Vehicle.BIG_TYPES.has(type) else 0.75, _z)
	v.rotation.y = -PI * 0.5
	game.add_child(v)
	v.linear_velocity = Vector3(speed, 0, 0)
	v.throttle = 0.35
	return v


## Öfkeli sürücü: önce çarptığı kişinin üstünden geçer, ötesinde durur ve iner.
func _rage() -> void:
	var r := game.rage
	r.reset()
	r.enabled = true
	r.chance = 1.0
	var w := _me(false)
	await _frames(2)
	var v := _traffic(X0 - 20.0)
	_result("ofkeli surucu", await _watch(v, w, 6.0), 9.0)
	var out := false
	for k in 420:
		await get_tree().physics_frame
		if r.state == "fight":
			out = true
			break
	_check(out and not w.is_down, "ofkeli surucu ileride durup indi (%.1f m otede)" % (v.global_position.x - w.global_position.x))
	r.reset()
	r.enabled = false


## Araç yatanın üstünde durursa kişi yanından sürünerek çıkar, aracın içinde kalkmaz.
func _parked() -> void:
	var p := _ped(X0)
	var v := _drive(0.0)
	v.position.x = X0
	v.throttle = 0.0
	v.handbrake = true
	p._let_over(v)
	p.surrender(0.5)
	var up := false
	for k in 360:
		await get_tree().physics_frame
		if not p.is_down:
			up = true
			break
	var side := absf(p.global_position.z - v.global_position.z)
	_check(up and side > 1.2, "ustunde arac duran yaya yandan cikip kalkti (%.1f m)" % side)
	await _frames(20)
	_check(p._over.is_empty() and p.get_collision_exceptions().is_empty(), "kalkinca araclara yeniden carpiyor")
	v.queue_free()
	p.queue_free()
	await _frames(5)
