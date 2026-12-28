extends Node
## --steer-test: direksiyon hassasiyeti. Her türde eski tepkiyi (hassasiyet 0, yapay zekânın
## kullandığı) yeni oyuncu tepkisiyle karşılaştırır: 70 km/sa'te dönüşe giriş süresi ve
## 0,5 sn'deki yön değişimi, bırakınca düzelme süresi, 110 km/sa'te şerit değiştirme ve tam
## kırmada devrilme / savrulma olmaması. Ayrıca ayar kaydırıcısının araca ulaştığını, en
## yüksek hassasiyette aracın kararlı kaldığını denetler. Polis, görev, yarış ve taksi kapalıdır.
## Ölçümler şehrin üstünde, boş ve düz bir zeminde yapılır: caddede dönen araç kaldırıma ve
## binaya çarpıyor, düzelme süresi çarpışmayı ölçüyordu.

const PAD_Y := 300.0  # ölçüm zemininin üstü

var game: Game
var _fails := 0
var _road_z := City.BLOCK * 7.0 + City.LANE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[dir] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _release_all() -> void:
	for a in ["accelerate", "brake", "steer_left", "steer_right", "handbrake"]:
		Input.action_release(a)


func _clear_traffic() -> void:
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.traffic.cars.clear()


## Boş, düz ölçüm zemini.
func _add_pad() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(1200.0, 2.0, 1200.0)
	var shape := CollisionShape3D.new()
	shape.shape = box
	var pad := StaticBody3D.new()
	pad.add_child(shape)
	pad.position = Vector3(300.0, PAD_Y - 1.0, _road_z)
	add_child(pad)


func _run() -> void:
	game.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	game.peds.process_mode = Node.PROCESS_MODE_DISABLED
	for n: Node in [game.wanted, game.missions, game.race, game.taxi]:  # yalnızca sürüş ölçülsün
		n.process_mode = Node.PROCESS_MODE_DISABLED
	game.daynight.hours = 11.0
	await _wait(1.5)
	_clear_traffic()
	_add_pad()

	_check(absf(Settings.steer_sens - 1.0) < 0.001, "varsayilan direksiyon hassasiyeti 1.0")
	for t: String in ["sedan", "sport", "truck", "hatch", "van"]:
		var old: Dictionary = await _measure(t, 0.0)
		var neu: Dictionary = await _measure(t, 1.0)
		print("[dir] %-6s eski: giris %.2f sn, 0.5sn'de %4.1f derece, duzelme %.2f sn, serit %.1f m, tam kirma %4.1f d/sn  (yatma %.0f, kayma %.1f m/sn)" % [t, old.rise, old.yaw05, old.settle, old.lane, old.full, old.roll, old.slip])
		print("[dir] %-6s yeni: giris %.2f sn, 0.5sn'de %4.1f derece, duzelme %.2f sn, serit %.1f m, tam kirma %4.1f d/sn  (yatma %.0f, kayma %.1f m/sn)" % [t, neu.rise, neu.yaw05, neu.settle, neu.lane, neu.full, neu.roll, neu.slip])
		_check(not bool(old.hit) and not bool(neu.hit), "%s: olcum boyunca hicbir seye carpmadi" % t)
		_check(float(neu.yaw05) > float(old.yaw05) * 1.3, "%s: yeni direksiyon donuse daha cabuk giriyor" % t)
		_check(float(neu.settle) <= float(old.settle) + 0.05, "%s: birakinca en az eskisi kadar cabuk duzeliyor" % t)
		_check(float(neu.lane) > float(old.lane), "%s: 110 km/sa'te serit degistirme daha keskin" % t)
		_check(bool(neu.upright) and bool(old.upright), "%s: tam kirmada devrilmedi" % t)
		_check(float(neu.slip) < maxf(float(old.slip) * 1.15, 6.0), "%s: tam kirmada eskisinden fazla kaymiyor" % t)

	# Ayar kaydırıcısı: hassasiyet araca ulaşıyor, araçtan inince sıfırlanıyor.
	Settings.inst.set_value("steer", 1.6)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(absf(game.player.steer_sens - 1.6) < 0.001, "ayar oyuncu aracina ulasti")
	var car := game.player
	var low: Dictionary = await _measure("sedan", 0.6)
	var high: Dictionary = await _measure("sedan", 1.6)
	print("[dir] sedan hassasiyet 0.6: 0.5sn'de %.1f derece, 1.6: %.1f derece" % [low.yaw05, high.yaw05])
	_check(float(high.yaw05) > float(low.yaw05), "yuksek hassasiyet daha cabuk donduruyor")
	for t: String in ["sport", "van"]:
		var top: Dictionary = await _measure(t, 2.0)
		print("[dir] %-6s en yuksek hassasiyet (2.0): 0.5sn'de %.1f derece, duzelme %.2f sn, yatma %.0f, kayma %.1f m/sn" % [t, top.yaw05, top.settle, top.roll, top.slip])
		_check(bool(top.upright) and float(top.settle) < 1.0 and float(top.slip) < 6.0, "%s: en yuksek hassasiyette de kararli (devrilmiyor, salinmiyor, savrulmuyor)" % t)
	Settings.inst.set_value("steer", 1.0)
	car = game.player
	car.place(Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(40.0, 0.6, _road_z)))  # yere in
	await _wait(0.5)
	game._exit_car(true)
	await _wait(1.0)
	_check(game.player == null and car.steer_sens == 0.0, "aractan inince arac eski (yapay zeka) tepkisine dondu")

	_release_all()
	print("[dir] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _place(t: String, x: float) -> Vehicle:
	_release_all()
	if game.player == null or game.player.type != t:
		game.apply_state({"aracta": true, "arac_tur": t, "arac_renk": Color(0.8, 0.2, 0.2), "arac_konum": Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(x, PAD_Y + 0.6, _road_z))})
		await _wait(0.8)
	var car := game.player
	car.damage_scale = 0.0  # kaldırıma sürtünse de hurdaya dönmesin
	car.place(Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(x, PAD_Y + 0.6 + (0.3 if t == "truck" else 0.0), _road_z)))
	await _wait(0.5)
	_clear_traffic()
	return game.player


## Aracı hızlandırıp sabit hızda tutar; settle bitince döner.
func _cruise(car: Vehicle, kmh: float, max_t: float) -> void:
	var el := 0.0
	while el < max_t and car.forward_speed * 3.6 < kmh:
		Input.action_press("accelerate")
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
	Input.action_release("accelerate")


func _hold_speed(car: Vehicle, kmh: float) -> void:
	if car.forward_speed * 3.6 < kmh:
		Input.action_press("accelerate")
	else:
		Input.action_release("accelerate")


func _yaw(car: Vehicle) -> float:
	var f := -car.global_transform.basis.z
	return atan2(-f.z, f.x)


func _measure(t: String, sens: float) -> Dictionary:
	Settings.steer_sens = sens
	var r := {"upright": true, "roll": 0.0, "slip": 0.0, "hit": false}
	# 1) 70 km/sa: sağa kır, giriş ve 0,5 sn'deki yön değişimi; sonra bırak, düzelme süresi.
	var car := await _place(t, 40.0)
	await _cruise(car, 70.0, 8.0)
	var y0 := _yaw(car)
	var el := 0.0
	var peak := 0.0
	var rise := -1.0
	var rates: Array[float] = []
	while el < 1.0:
		_hold_speed(car, 70.0)
		Input.action_press("steer_left")
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
		r.hit = bool(r.hit) or car.get_contact_count() > 0
		var w := absf(car.angular_velocity.y)
		rates.append(w)
		peak = maxf(peak, w)
		if el <= 0.5 + 0.001:
			r.yaw05 = rad_to_deg(absf(wrapf(_yaw(car) - y0, -PI, PI)))
	for i in rates.size():
		if rates[i] >= peak * 0.9:
			rise = (i + 1) * get_physics_process_delta_time()
			break
	r.rise = rise
	Input.action_release("steer_left")
	el = 0.0
	var settle := -1.0
	while el < 3.0:
		_hold_speed(car, 70.0)
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
		r.hit = bool(r.hit) or car.get_contact_count() > 0
		if settle < 0.0 and absf(car.angular_velocity.y) < 0.05:
			settle = el
	r.settle = settle if settle > 0.0 else 9.0

	# 2) 110 km/sa: 0,35 sn sola dokun, 1 sn sonra yan kayma (şerit değiştirme).
	car = await _place(t, 40.0)
	await _cruise(car, 110.0, 14.0)
	var z0 := car.global_position.z
	el = 0.0
	while el < 1.0:
		_hold_speed(car, 110.0)
		if el < 0.35:
			Input.action_press("steer_left")
		else:
			Input.action_release("steer_left")
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
		r.hit = bool(r.hit) or car.get_contact_count() > 0
	r.lane = absf(car.global_position.z - z0)
	Input.action_release("steer_left")

	# 3) Aynı hızda 0,9 sn tam kırma (sola: yolun geniş tarafı): devrilme / savrulma.
	car = await _place(t, 40.0)
	await _cruise(car, 110.0, 14.0)
	el = 0.0
	var full := 0.0
	while el < 0.9:
		Input.action_press("steer_left")
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
		r.hit = bool(r.hit) or car.get_contact_count() > 0
		var b := car.global_transform.basis
		full = maxf(full, rad_to_deg(absf(car.angular_velocity.y)))
		r.roll = maxf(float(r.roll), rad_to_deg(acos(clampf(b.y.y, -1.0, 1.0))))
		r.slip = maxf(float(r.slip), absf(car.linear_velocity.dot(b.x)))
		if b.y.y < 0.5:
			r.upright = false
	r.full = full
	_release_all()
	await _wait(0.5)
	Settings.steer_sens = float(Settings.inst.get_value("steer"))
	return r

