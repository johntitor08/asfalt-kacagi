extends Node
## --sea-test: deniz. Marina (yürünür, araba giremez), teknelerin yüzmesi ve sürüşü, binip inme, yüzme ve tırmanma,
## suya düşen araba, deniz turu (otomatik pilotla), balık tutma ve satış, onarım, kurtarma, yüzen kasalar, gömü,
## sahil polisi, açık deniz sınırı, batma, ağ durumu, kayıt.
## --sea-shot: yalnızca görüntüler: marina, sürüş, balık, ada, sahil polisi, yüzme, harita ve gece görüntüleri.

const FINGERPRINT := "88cdc321"

var game: Game
var sea: Sea
var shot_mode := false
var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[sea-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, true).timeout


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _shot(n: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://sea_shot_%s.png" % n))
	print("[sea-test] goruntu: %s" % n)


func _release() -> void:
	for a in ["accelerate", "brake", "steer_left", "steer_right", "handbrake", "sprint", "talk", "interact"]:
		Input.action_release(a)


func _tap(a: String) -> void:
	Input.action_press(a)
	await _frames(2)
	Input.action_release(a)
	await _frames(2)


func _clear_traffic() -> void:
	game.traffic.set_physics_process(false)
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.free()
	game.traffic.cars.clear()
	game.wanted._spawn_timer = INF
	for c in game.wanted.police:
		if is_instance_valid(c):
			c.free()
	game.wanted.police.clear()


func _p(x: float, z: float, y := 0.0) -> Vector3:
	return Vector3(City.SEA_X + x, y, z)


func _start(t: String, at: Vector3, dir := Vector3.RIGHT) -> Vehicle:
	_release()
	game.apply_state({"aracta": true, "arac_tur": t, "arac_renk": Color(0.85, 0.1, 0.1), "para": 5000,
		"arac_konum": Transform3D(Basis.looking_at(dir), Vector3(at.x, 0.5, at.z))})
	await _frames(30)
	_clear_traffic()
	return game.player


func _foot(at: Vector3) -> OnFoot:
	_release()
	game.apply_state({"aracta": false, "para": 5000, "yaya_konum": at})
	await _frames(20)
	_clear_traffic()
	return game.walker


func _walk(dir: Vector3, secs: float, ashore := false) -> void:
	game.camera.yaw = atan2(-dir.x, -dir.z)
	game.camera._mouse_idle = 0.0
	var t := 0.0
	while t < secs:
		game.camera.yaw = atan2(-dir.x, -dir.z)
		Input.action_press("accelerate")
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if ashore and not game.walker.swimming and game.walker._climb.is_empty():
			break
	Input.action_release("accelerate")


## Tekneyi hedefe sürer. Kalan uzaklığı döner.
func _pilot(car: Vehicle, to: Vector3, reach: float, secs: float, stop := false) -> float:
	var t := 0.0
	var d := INF
	while t < secs and is_instance_valid(car) and not car.is_destroyed:
		var v := to - car.global_position
		v.y = 0.0
		d = v.length()
		if d < reach:
			break
		var fwd := -car.global_basis.z
		fwd.y = 0.0
		var ang := fwd.normalized().signed_angle_to(v.normalized(), Vector3.UP)
		_steer(-ang * 2.2)
		var fast := absf(ang) < 0.9
		if stop and d < 45.0 and car.forward_speed > d * 0.4 + 1.5:
			fast = false
			Input.action_press("handbrake")
		else:
			Input.action_release("handbrake")
		Input.action_press("accelerate", 1.0 if fast else 0.35)
		await get_tree().physics_frame
		t += 1.0 / 60.0
	_release()
	if stop:
		Input.action_press("handbrake")
		await _frames(60)
		_release()
	return d


func _steer(s: float) -> void:
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	if s > 0.03:
		Input.action_press("steer_right", minf(s, 1.0))
	elif s < -0.03:
		Input.action_press("steer_left", minf(-s, 1.0))


func _run() -> void:
	game.menu.set_process_unhandled_input(false)
	game.arsenal.set_physics_process(false)
	game.arsenal.set_process(false)
	game.daynight.hours = 14.0
	game.peds.set_physics_process(false)
	sea = game.sea

	if shot_mode:
		await _scenes()
	else:
		await _places()
		await _driving()
		await _swimming()
		await _race()
		await _fishing()
		await _rescue()
		await _crates()
		await _police()
		await _rest()
	_release()
	print("[sea-test] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- yerler

func _places() -> void:
	_check("%08x" % game.city.fingerprint() == FINGERPRINT, "sehrin izi degismedi (online uyumu): %08x" % game.city.fingerprint())
	for i in Sea.MOORINGS.size():
		sea.spawn(i)
	await _frames(240)
	for i in sea.boats.size():
		var v: Vehicle = sea.boats[i]
		var at := sea.spot_xf(i).origin
		var drift := Vector2(v.global_position.x - at.x, v.global_position.z - at.z).length()
		_check(absf(v.global_position.y - 0.5) < 0.12 and v.global_basis.y.y > 0.995 and drift < 0.4 and v.health > 99.0, "%d. %s bagli yuzuyor (y %.2f, dik %.3f, kayma %.2f m)" % [i + 1, v.type, v.global_position.y, v.global_basis.y.y, drift])
	var bad := []
	for i in SeaFishing.SPOTS.size():
		if not sea.open_water(SeaFishing.spot_pos(i), 9.0):
			bad.append("balik %d" % i)
	for i in SeaRace.ROUTE.size():
		if not sea.open_water(SeaRace.gate_at(i), 9.5):
			bad.append("kapi %d" % i)
		var a := SeaRace.gate_at(i - 1) if i > 0 else SeaRace.START
		for k in 12:
			if not sea.open_water(a.lerp(SeaRace.gate_at(i), k / 12.0), 5.0):
				bad.append("rota %d" % i)
				break
	_check(bad.is_empty(), "balik yerleri ve tur rotasi acik suda %s" % [bad])
	_check(sea.random_point(_p(300, 500), 50.0, 300.0) != Vector3.INF, "rastgele acik su noktasi bulunuyor")

	# iskele: yürünür, araba giremez
	var w: OnFoot = await _foot(_p(-9, Marina.Z, 0.2))
	await _walk(Vector3.RIGHT, 6.0)
	_check(w.global_position.x > City.SEA_X + 6.0 and absf(w.global_position.y - Marina.DECK_Y) < 0.1, "yoldan iskeleye yuruyor (x +%.1f, y %.2f)" % [w.global_position.x - City.SEA_X, w.global_position.y])
	var car: Vehicle = await _start("sedan", _p(-60, Marina.Z))
	car.place(Transform3D(Basis.looking_at(Vector3.RIGHT), _p(-14, Marina.Z, 0.5)))
	await _frames(10)
	car.linear_velocity = Vector3(14, 0, 0)
	for k in 150:
		Input.action_press("accelerate")
		await get_tree().physics_frame
	_release()
	_check(car.global_position.x < City.SEA_X + 1.0 and car.global_position.y > -0.2, "araba iskeleye giremiyor (x %.1f)" % (car.global_position.x - City.SEA_X))


# ---------------------------------------------------------------- sürüş, binip inme

func _driving() -> void:
	for spec: Array in [["motorboat", 25.0, 33.0, 8.0], ["fisher", 10.5, 14.5, 12.0]]:
		var car: Vehicle = await _start(spec[0], _p(140, 500), Vector3.RIGHT)
		_check(car.boat != null and is_instance_valid(car.driver) and car.boat.in_water, "%s suda, kaptan yerinde" % spec[0])
		var t := 0.0
		var t_half := -1.0
		var up := 1.0
		while t < float(spec[3]):
			Input.action_press("accelerate")
			await get_tree().physics_frame
			t += 1.0 / 60.0
			up = minf(up, car.global_basis.y.y)
			if t_half < 0.0 and car.forward_speed > float(spec[1]) * 0.5:
				t_half = t
		var top := car.forward_speed
		_check(top > float(spec[1]) and top < float(spec[2]) and up > 0.97, "%s: %.1f sn sonra %.1f m/sn (yarisina %.1f sn), dik %.3f" % [spec[0], t, top, t_half, up])
		var y0 := car.global_rotation.y
		Input.action_press("steer_right")
		await _frames(60)
		var turned := rad_to_deg(wrapf(car.global_rotation.y - y0, -PI, PI))
		var side := absf(car.linear_velocity.dot(car.global_basis.x))
		_check(turned < -14.0 and turned > -95.0 and car.global_basis.y.y > 0.95, "%s: saga 1 sn'de %.0f derece, yana kayma %.1f m/sn" % [spec[0], turned, side])
		_release()
		var p0 := car.global_position
		Input.action_press("handbrake")
		for k in 500:
			await get_tree().physics_frame
			if car.linear_velocity.length() < 1.0:
				break
		_release()
		_check(car.global_position.distance_to(p0) < 60.0, "%s: fren mesafesi %.0f m" % [spec[0], car.global_position.distance_to(p0)])
		Input.action_press("brake")
		await _frames(150)
		_check(car.forward_speed < -1.5, "%s geri gidiyor (%.1f)" % [spec[0], car.forward_speed])
		_release()
	_check(game.hud._health_lbl.text == "BALIKÇI TEKNESİ", "HUD'da BALIKÇI TEKNESİ")

	# bağlı tekneden iskeleye inme, iskeleden binme
	for i in Sea.MOORINGS.size():
		var xf := sea.spot_xf(i)
		var car: Vehicle = await _start(Sea.MOORINGS[i][0], xf.origin, Sea.MOORINGS[i][2])
		game._exit_car(false)
		await _frames(30)
		var w := game.walker
		_check(is_instance_valid(w) and not w.swimming and w.global_position.y > 0.3, "%d. yerden iskeleye indi (y %.2f)" % [i + 1, w.global_position.y if is_instance_valid(w) else -9.0])
		_check(game._enter_prompt() == "F: Tekneye bin", "ipucu: %s" % game._enter_prompt())
		game._try_enter()
		await _frames(10)
		_check(game.in_car() and game.player == car, "yeniden bindi")


# ---------------------------------------------------------------- yüzme

func _swimming() -> void:
	var car: Vehicle = await _start("motorboat", _p(140, 420))
	game._exit_car(false)
	await _frames(60)
	var w := game.walker
	_check(w.swimming and w.global_position.y < -0.8 and w.global_position.y > -1.4, "acik denizde inince yuzuyor (y %.2f)" % w.global_position.y)
	var p0 := w.global_position
	var y0 := w.global_position.y
	await _walk(Vector3.FORWARD, 2.0)
	_check(w.global_position.distance_to(p0) > 2.5 and absf(w.global_position.y - y0) < 0.3, "yuzerek %.1f m gitti" % w.global_position.distance_to(p0))
	await _walk(Vector3.BACK, 2.0)
	_check(game._try_enter(), "sudan tekneye bindi")
	await _frames(5)
	_check(game.in_car() and game.player == car, "teknede")

	# iskeleye, rıhtıma ve ada kumsalına çıkma
	for c: Array in [["iskeleye", _p(24, Marina.Z + 6.0, -1.0), Vector3(0, 0, -1), 5.0], ["rihtima", _p(6, 480, -1.0), Vector3.LEFT, 6.0], ["adaya", Marina.ISLAND + Vector3(30, -1.0, 34), Vector3(-0.66, 0, -0.75), 12.0]]:
		w = await _foot(c[1])
		_check(w.swimming, "%s: suda basladi" % c[0])
		await _walk(c[2], c[3], c[0] != "adaya")
		await _frames(10)
		_check(not w.swimming and w.global_position.y > -0.3 and w._climb.is_empty(), "%s cikti (%s)" % [c[0], w.global_position.round()])

	# suya düşen araba
	car = await _start("sedan", _p(-40, 900))
	car.place(Transform3D(Basis.looking_at(Vector3.RIGHT), _p(30, 900, 1.0)))
	await _frames(150)
	w = game.walker
	_check(not game.in_car() and is_instance_valid(w) and w.swimming and w.health > 50.0, "araba batti, oyuncu yuzuyor")
	_check(is_instance_valid(car) and car.is_destroyed and game.game_state == "play", "araba hurdaya dondu, oyun suruyor")


# ---------------------------------------------------------------- deniz turu

func _race() -> void:
	var car: Vehicle = await _start("motorboat", SeaRace.START)
	await _frames(5)
	_check(sea.prompt.begins_with("E: Deniz turunu"), "ipucu: %s" % sea.prompt)
	await _tap("talk")
	_check(sea.race.active, "tur basladi")
	_check(game.hud._objective.visible and sea.target() == SeaRace.gate_at(0), "HUD'da gorev yazisi ve rota")
	_check(game.saves.block_reason() != "", "tur surerken kayit yok")
	var money := game.economy.money
	for i in SeaRace.ROUTE.size():
		if not sea.race.active:
			break
		await _pilot(car, SeaRace.gate_at(i), 6.0, 30.0)
		await _frames(2)
	await _frames(3)
	_check(not sea.race.active and sea.race.last_medal in ["ALTIN", "GÜMÜŞ"] and game.economy.money > money, "otomatik pilot turu %.1f sn'de bitirdi: %s, +%d" % [sea.race.best, sea.race.last_medal, game.economy.money - money])
	_check(int(game.stats.deniz_tur) == 1, "istatistik")
	car = await _start("motorboat", SeaRace.START)
	sea.race.start()
	await _frames(5)
	await _tap("cancel_mission")
	_check(not sea.race.active, "geri tusu turu birakir")


# ---------------------------------------------------------------- balık

func _catch() -> bool:
	var f := sea.fishing
	await _tap("talk")
	if not f.active:
		return false
	for k in 600:
		await get_tree().physics_frame
		if f.phase == "vurdu":
			break
	await _tap("talk")
	if f.phase != "cek":
		return false
	for k in 2400:
		if not f.active:
			break
		if f.tension > 0.62:
			Input.action_release("talk")
		elif f.tension < 0.35:
			Input.action_press("talk")
		await get_tree().physics_frame
	Input.action_release("talk")
	await _frames(3)
	return not f.active and f.progress >= 1.0


func _fishing() -> void:
	var f := sea.fishing
	sea.chest_state = 0
	f.add_spot(4)
	var car: Vehicle = await _start("motorboat", SeaFishing.spot_pos(4) + Vector3(6, 0, 0))
	sea.fishing.reset()
	f.add_spot(4)
	f.spots[0].left = 99
	f._rng.seed = 5
	await _frames(5)
	_check(sea.prompt.begins_with("E: Oltayı at"), "ipucu: %s" % sea.prompt)
	var ok := 0
	for k in 5:
		if await _catch():
			ok += 1
	_check(ok >= 4 and f.hold.size() >= 3, "5 denemede %d balik cekildi, kasada %d (son: %s)" % [ok, f.hold.size(), f.last_catch])
	_check(int(game.stats.balik) == f.hold.size() and not f.seen.is_empty(), "istatistik ve turler: %s" % [f.seen])
	# basılı tutunca misina kopar
	await _tap("talk")
	for k in 600:
		await get_tree().physics_frame
		if f.phase == "vurdu":
			break
	Input.action_press("talk")
	await _frames(2)
	f._fish = SeaFishing.SPECIES[8]
	for k in 600:
		await get_tree().physics_frame
		if not f.active:
			break
	Input.action_release("talk")
	_check(f.last_catch == "koptu", "surekli cekince misina kopuyor (%s)" % f.last_catch)
	await _frames(3)
	# erken basınca toplanır
	await _tap("talk")
	_check(f.active and f.phase == "bekle", "yeniden atildi")
	await _tap("talk")
	_check(not f.active, "beklerken E oltayi topluyor")
	# büyük balık yazısı ve satış
	f.add_fish(SeaFishing.SPECIES[8], 96.0)
	var sum := 0
	for h: Dictionary in f.hold:
		sum += int(h.para)
	car.take_damage(40.0)
	var money := game.economy.money
	var hp := car.health
	car.place(Transform3D(Basis.looking_at(Vector3.FORWARD), Marina.HEAD + Vector3(8.0, 0.1, 0.0)))
	await _frames(30)
	_check(f.hold.is_empty() and game.economy.money == money + sum, "iskeleye yanasinca satildi: +%d" % sum)
	_check(sea.prompt.begins_with("E: Tekneyi onar") and hp < 90.0, "ipucu: %s" % sea.prompt)
	await _tap("talk")
	_check(car.health > 99.0, "tekne onarildi")
	# iskeleden yayan
	var w: OnFoot = await _foot(SeaFishing.PIERS[0] + Vector3(0, 0.1, 0))
	_check(sea.prompt.begins_with("E: Oltayı at") and not w.swimming, "iskelenin ucunda olta atilabiliyor")
	f._rng.seed = 11
	ok = 0
	for k in 3:
		if await _catch():
			ok += 1
	_check(ok >= 2, "yayan %d/3 (son: %s)" % [ok, f.last_catch])


# ---------------------------------------------------------------- kurtarma, kasalar, gömü

func _rescue() -> void:
	var car: Vehicle = await _start("motorboat", _p(120, 300))
	_check(sea.rescue.call_out(_p(200, 330)), "yardim cagrisi acildi")
	await _pilot(car, _p(200, 330), 5.0, 25.0, true)
	for k in 120:
		await get_tree().physics_frame
		if sea.rescue.active:
			break
	_check(sea.rescue.active and is_instance_valid(car.rider), "kazazede teknede (uzaklik %.1f m)" % car.global_position.distance_to(_p(200, 330)))
	var money := game.economy.money
	await _pilot(car, Marina.HEAD + Vector3(13.0, 0, 0), 3.0, 40.0, true)
	await _frames(60)
	_check(not sea.rescue.active and game.economy.money - money >= 700 and int(game.stats.deniz_kurtarma) == 1, "Marina'ya goturuldu: +%d" % (game.economy.money - money))
	_check(car.rider == null, "yolcu indi")


func _crates() -> void:
	var car: Vehicle = await _start("motorboat", _p(150, 560))
	sea.add_crate(_p(156, 560), false)
	var money := game.economy.money
	await _pilot(car, _p(156, 560), 3.0, 8.0)
	await _frames(5)
	_check(sea.crates.is_empty() and game.economy.money > money and game.wanted.stars == 0, "kasa alindi: +%d" % (game.economy.money - money))
	# gömü
	sea.find_map()
	var c := Marina.CHEST
	c.y = Marina.island_y(c.x, c.z) + 0.2
	var w: OnFoot = await _foot(Marina.ISLAND_DOCK + Vector3(0, 0.2, 0))
	_check(sea.chest_state == 0, "yeni oyunda gomu sifirlandi")
	sea.find_map()
	_check(w.global_position.y > 0.3, "ada iskelesinde basladi")
	await _walk(Vector3.RIGHT, 6.5)
	_check(w.global_position.x > Marina.ISLAND.x - 30.0 and w.global_position.y > 0.5, "iskeleden adaya yurudu (%s)" % w.global_position.round())
	w = await _foot(c + Vector3(-1.5, 0.3, 0))
	sea.find_map()
	await _frames(10)
	_check(sea.prompt == "E: Gömüyü aç", "ipucu: %s (y %.1f)" % [sea.prompt, w.global_position.y])
	money = game.economy.money
	await _tap("talk")
	_check(game.economy.money == money + Sea.CHEST_PAY and sea.chest_state == 2, "gomu acildi")


# ---------------------------------------------------------------- sahil polisi

func _police() -> void:
	var car: Vehicle = await _start("motorboat", _p(200, 400))
	sea.add_crate(_p(204, 400), true)
	await _pilot(car, _p(204, 400), 3.0, 8.0)
	await _frames(5)
	_check(game.wanted.stars == 2, "muhurlu kasa: %d yildiz" % game.wanted.stars)
	for k in 400:
		await get_tree().physics_frame
		if not sea.patrol.units.is_empty():
			break
	_check(sea.patrol.units.size() == 1, "sahil polisi geldi")
	if sea.patrol.units.is_empty():
		return
	var pv: Vehicle = sea.patrol.units[0].v
	_check(pv.is_police and pv.boat != null and is_instance_valid(pv.driver), "polis teknesi, iki memurlu")
	# duran oyuncuya yanaşır ve yakalar
	var t := 0.0
	var near := INF
	var busted := [false]
	game.wanted.player_busted.connect(func() -> void: busted[0] = true, CONNECT_ONE_SHOT)
	while t < 40.0 and not busted[0]:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if is_instance_valid(pv):
			near = minf(near, pv.global_position.distance_to(car.global_position) if is_instance_valid(car) else near)
	_check(busted[0] and near < 11.0 and near > 3.0, "durunca %.1f sn'de yakalandi (en yakin %.1f m)" % [t, near])
	await _wait(6.0)
	_check(game.game_state == "play" and game.current_target().global_position.x < City.SEA_X, "karakoldan devam (%s)" % game.game_state)

	# kaçan tekneyi kovalar, adanın çevresinden dolanır
	car = await _start("motorboat", Marina.ISLAND + Vector3(0, 0, -62), Vector3.RIGHT)
	game.wanted.add_heat(4.2, "")
	sea.patrol._cd = INF
	pv = sea.patrol.spawn(Marina.ISLAND + Vector3(0, 0, 80))
	t = 0.0
	near = INF
	var seen := false
	while t < 35.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		car.linear_velocity.x = clampf(car.linear_velocity.x, -4.0, 4.0)
		game.wanted.busted_progress = 0.0
		if not is_instance_valid(pv):
			break
		near = minf(near, pv.global_position.distance_to(car.global_position))
		seen = seen or game.wanted.sea_seen
		if near < 14.0:
			break
	_check(near < 14.0 and seen and is_instance_valid(pv) and pv.health > 40.0, "adanin arkasindan dolanip geldi: %.1f sn, %.1f m, can %.0f" % [t, near, pv.health if is_instance_valid(pv) else 0.0])
	# çalma
	if is_instance_valid(pv):
		pv.linear_velocity = Vector3.ZERO
		car.place(Transform3D(Basis.looking_at(Vector3.RIGHT), pv.global_position + Vector3(0, 0, 60)))
		game._exit_car(true)
		game.walker.global_position = pv.global_position + pv.global_basis.x * 2.2 + Vector3(0, -1.4, 0)
		await _frames(2)
		_check(game._enter_prompt().begins_with("F: Polis teknesini"), "ipucu: %s" % game._enter_prompt())
		game._try_enter()
		await _frames(3)
		_check(game.in_car() and game.player == pv and sea.patrol.units.is_empty(), "polis teknesi calindi")
		_check(game.hud._health_lbl.text == "SAHİL POLİSİ TEKNESİ", "HUD: %s" % game.hud._health_lbl.text)
	# 3 yıldızda ateş
	car = await _start("motorboat", _p(220, 420))
	game.wanted.add_heat(9.5, "")
	sea.patrol._cd = INF
	pv = sea.patrol.spawn(_p(255, 420))
	t = 0.0
	while t < 25.0 and is_instance_valid(car) and car.health > 99.0:
		await get_tree().physics_frame
		game.wanted.busted_progress = 0.0
		t += 1.0 / 60.0
	_check(is_instance_valid(car) and car.health < 99.0, "3 yildizda ates aciyor (%.1f sn)" % t)
	game.wanted.clear("")
	await _frames(5)
	_check(is_instance_valid(pv) and not pv.siren_on, "aranma bitince siren susuyor")


# ---------------------------------------------------------------- sınır, batma, ağ, kayıt

func _rest() -> void:
	var car: Vehicle = await _start("motorboat", _p(600, 400))
	for k in 600:
		Input.action_press("accelerate")
		await get_tree().physics_frame
	_release()
	_check(car.global_position.x < Sea.EAST + 45.0, "acik deniz siniri (x +%.0f)" % (car.global_position.x - City.SEA_X))

	# kıyıdan ve adadan içeri giremez
	car = await _start("motorboat", _p(30, 700), Vector3.LEFT)
	for k in 240:
		Input.action_press("accelerate")
		await get_tree().physics_frame
	_release()
	_check(car.global_position.x > City.SEA_X - 1.0 and car.global_position.y < 1.5, "tekne rihtima cikamiyor (x %.1f, can %.0f)" % [car.global_position.x - City.SEA_X, car.health])

	# ağ
	var b := game.online.my_state()
	var u := NetState.unpack(b)
	_check(NetState.valid(b) and b.decode_u8(1) < 7 and u.type == "motorboat", "ag paketinde tekne: %s" % u.type)
	var rv := Vehicle.new()
	rv.remote = true
	rv.configure("motorboat")
	rv.position = car.global_position + Vector3(20, 0, 0)
	game.add_child(rv)
	rv.set_driver(game._player_look)
	for k in 30:
		rv.apply_net(u)
		await get_tree().physics_frame
	_check(rv.boat != null and is_instance_valid(rv.driver), "baska oyuncunun teknesi kuruldu")
	rv.free()

	# kayıt: teknede, iskelede
	car = await _start("fisher", _p(260, 330), Vector3.BACK)
	sea.fishing.add_fish(SeaFishing.SPECIES[4], 2.5)
	sea.chest_state = 1
	sea.race.best = 71.5
	var st := game.capture_state()
	game.apply_state({"aracta": true, "para": 10})
	await _frames(10)
	_check(sea.fishing.hold.is_empty() and sea.race.best == 0.0, "yeni oyunda deniz verisi sifir")
	game.apply_state(st)
	await _frames(30)
	_check(game.player.type == "fisher" and game.player.global_position.distance_to(_p(260, 330, 0.5)) < 3.0, "teknede kayit yerinde acildi")
	_check(sea.fishing.hold.size() == 1 and sea.chest_state == 1 and absf(sea.race.best - 71.5) < 0.01, "ambar, harita, en iyi sure korundu")
	await _foot(Marina.HEAD + Vector3(-1, 0.1, 0))
	st = game.capture_state()
	game.apply_state(st)
	await _frames(20)
	_check(game.walker.global_position.distance_to(Marina.HEAD) < 3.0 and game.walker.global_position.y > 0.3, "iskelede kayit yerinde acildi")

	# batma
	car = await _start("motorboat", _p(180, 500))
	game._exit_car(true)
	await _frames(5)
	car.take_damage(500.0)
	await _frames(720)
	_check(car.is_destroyed and (not is_instance_valid(car) or car.global_position.y < -0.9), "yanan tekne batti (y %.1f)" % car.global_position.y)
	_check(game.menu.stats_text().contains("Deniz:"), "istatistik yazisi")

	# kendiliğinden gelenler
	await _foot(_p(-30, Marina.Z))
	sea.enabled = true
	game.play_time = 0.0
	await _frames(90)
	var n := 0
	for v: Variant in sea.boats:
		n += 1 if is_instance_valid(v) else 0
	_check(n >= 3 and sea.fishing.spots.size() == SeaFishing.ACTIVE_SPOTS and not sea.crates.is_empty(), "marina doldu: %d tekne, %d suru, %d kasa" % [n, sea.fishing.spots.size(), sea.crates.size()])
	sea.enabled = false


# ---------------------------------------------------------------- görüntüler

func _look(yaw: float, pitch := -0.15, secs := 0.6) -> void:
	var t := 0.0
	while t < secs:
		game.camera.yaw = yaw
		game.camera._pitch = pitch
		game.camera._mouse_idle = 0.0
		await get_tree().process_frame
		t += get_process_delta_time()


func _scenes() -> void:
	game.daynight.hours = 10.0
	await _foot(_p(-12, Marina.Z + 4.0, 0.2))
	for i in Sea.MOORINGS.size():
		sea.spawn(i)
	await _frames(60)
	await _look(-PI * 0.5 + 0.15)
	await _shot("marina")
	await _foot(Marina.HEAD + Vector3(-3, 0.1, -1.0))
	for i in Sea.MOORINGS.size():
		sea.spawn(i)
	await _frames(60)
	await _look(PI * 0.5 - 0.5)
	await _shot("iskele")
	await _look(PI + 0.3)
	await _shot("hal")
	for t: String in ["motorboat", "fisher"]:
		var car: Vehicle = await _start(t, _p(120, 330), Vector3.RIGHT)
		for k in 260:
			Input.action_press("accelerate")
			await get_tree().physics_frame
		game.camera.yaw = car.global_rotation.y
		await _shot("surus_" + t)
		Input.action_press("steer_right")
		for k in 40:
			Input.action_press("accelerate")
			game.camera.yaw = car.global_rotation.y + 2.3
			game.camera._mouse_idle = 0.0
			await get_tree().physics_frame
		await _shot("yan_" + t)
		_release()
	var car2: Vehicle = await _start("fisher", SeaFishing.spot_pos(4) + Vector3(7, 0, 0))
	sea.fishing.reset()
	sea.fishing.add_spot(4)
	sea.fishing.cast(car2)
	sea.fishing._set_phase("cek")
	sea.fishing.tension = 0.6
	sea.fishing.progress = 0.4
	Input.action_press("talk")
	await _look(car2.global_rotation.y - 0.9, -0.2, 0.5)
	await _shot("balik")
	_release()
	await _start("motorboat", Marina.ISLAND + Vector3(-75, 0, 14), Vector3.RIGHT)
	await _look(-PI * 0.5, -0.12)
	await _shot("ada")
	var c := Marina.CHEST
	c.y = Marina.island_y(c.x, c.z) + 0.3
	await _foot(c + Vector3(-1.8, 0.2, 1.0))
	sea.find_map()
	sea.open_chest()
	await _look(-PI * 0.5 + 0.4, -0.3, 1.4)
	await _shot("gomu")
	var pc: Vehicle = await _start("motorboat", _p(240, 420))
	game.wanted.add_heat(4.2, "")
	sea.patrol._cd = INF
	sea.patrol.spawn(_p(222, 428))
	for k in 80:
		Input.action_press("accelerate")
		await get_tree().physics_frame
	await _look(pc.global_rotation.y + 2.7, -0.12, 0.3)
	await _shot("sahil_polisi")
	_release()
	game.wanted.clear("")
	await _foot(_p(30, Marina.Z + 12, -1.0))
	await _walk(Vector3(0.6, 0, 0.8), 1.5)
	Input.action_press("accelerate")
	await _look(atan2(-0.6, -0.8) + 1.0, -0.2, 0.4)
	await _shot("yuzme")
	_release()
	await _start("motorboat", SeaRace.START)
	sea.race.start()
	await _look(-PI * 0.5 - 0.6, -0.12, 1.3)
	await _shot("tur")
	sea.race.stop("")
	sea.enabled = true
	await _frames(40)
	game.map.open()
	await _wait(0.6)
	await _shot("harita")
	game.map.close()
	sea.enabled = false
	await _foot(Vector3(City.SEA_X + 12, 0.6, Marina.Z))
	game.daynight.hours = 22.5
	for i in Sea.MOORINGS.size():
		sea.spawn(i)
	await _look(-PI * 0.5, -0.12, 1.2)
	await _shot("gece")
