extends Node
## --plane-test: deniz uçağı. İskeleler, lisans ve kaçırma, sudan kalkış, düz uçuş, dönüş, tutunma kaybı, suya iniş,
## kazalar, onarım, posta uçuşu (otomatik pilotla), helikopter işleriyle karışmaması, ağ, kayıt.
## --plane-shot: yalnızca görüntüler: iskeleler, kalkış, uçuş, posta, iniş, harita, gece.

const FINGERPRINT := "88cdc321"
const OPEN := Vector3(City.SEA_X + 220.0, 0, 330.0)     # açık deniz (z yönünde 500 m boş)

var game: Game
var air: Air
var shot_mode := false
var _away := false              # otomatik pilot: hedefin üstünden geçti, dönmek için uzaklaşıyor
var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[plane-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://plane_shot_%s.png" % n))
	print("[plane-test] goruntu: %s" % n)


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


func _rig() -> PlaneRig:
	return game.player.air as PlaneRig


## Oyuncu i. iskelede, bağlı uçakta.
func _start(i := 0, licence := true) -> Vehicle:
	_release()
	game.apply_state({"aracta": true, "arac_tur": "ucak", "arac_renk": Color(0.95, 0.72, 0.1), "para": 9000,
		"arac_konum": air.seaplanes.spot_xf(i), "hava_isleri": {"lisans": licence}})
	await _frames(110)
	_clear_traffic()
	return game.player


## Oyuncu havada, verilen yerde uçar durumda.
func _aloft(at: Vector3, dir := Vector3.RIGHT, spd := 45.0, power := 0.8) -> Vehicle:
	var v: Vehicle = await _start()
	v.place(Transform3D(Basis.looking_at(dir), at))
	(v.air as PlaneRig).launch(spd, power)
	await _frames(3)
	return v


func _foot(at: Vector3, licence := false, money := 9000) -> OnFoot:
	_release()
	game.apply_state({"aracta": false, "para": money, "yaya_konum": at, "hava_isleri": {"lisans": licence}})
	await _frames(20)
	_clear_traffic()
	return game.walker


func _walk(dir: Vector3, secs: float) -> void:
	var t := 0.0
	while t < secs:
		game.camera.yaw = atan2(-dir.x, -dir.z)
		game.camera._mouse_idle = 0.0
		Input.action_press("accelerate")
		await get_tree().physics_frame
		t += 1.0 / 60.0
	Input.action_release("accelerate")


## Bir karelik uçuş: hedefe döner, yüksekliğini ve hızını korur. Yatay uzaklığı döner.
func _fly_step(v: Vehicle, to: Vector3, want := 45.0) -> float:
	var d := to - v.global_position
	var dy := d.y - v.linear_velocity.y * 0.8
	d.y = 0.0
	var fwd := -v.global_basis.z
	fwd.y = 0.0
	var ang := fwd.normalized().signed_angle_to(d.normalized(), Vector3.UP) if d.length() > 1.0 else 0.0
	if want > 0.0 and d.length() < 170.0 and absf(ang) > 0.9:
		_away = true
	elif d.length() > 260.0:
		_away = false
	if _away and want > 0.0:
		ang = 0.0
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	if absf(ang) > 0.02:
		Input.action_press("steer_left" if ang > 0.0 else "steer_right", minf(absf(ang) * 2.0, 1.0))
	Input.action_release("handbrake")
	Input.action_release("sprint")
	if dy > 1.5:
		Input.action_press("handbrake")
	elif dy < -1.5:
		Input.action_press("sprint")
	(v.air as PlaneRig).power = clampf(want / v.max_speed + (want - v.forward_speed) * 0.05, 0.0, 1.0)
	return d.length()


## En az h; önünde dağ ya da bina varsa onu aşan yükseklik.
func _over(v: Vehicle, h: float) -> float:
	for k in 5:
		h = maxf(h, air.mail.ground(v.global_position - v.global_basis.z * 70.0 * k) + 30.0)
	return h


## Gazı kesip süzülür, suya iner ve durur.
func _splashdown(v: Vehicle, secs := 40.0) -> void:
	_release()
	var r := v.air as PlaneRig
	var t := 0.0
	while t < secs and is_instance_valid(v) and not v.is_destroyed and (r.aloft or v.linear_velocity.length() > 3.0):
		r.power = 0.36 if r.aloft else 0.0
		if r.aloft and r.agl > 6.0:
			Input.action_press("sprint")
		else:
			Input.action_release("sprint")
		var hp := v.health
		var vel := v.linear_velocity
		await get_tree().physics_frame
		if v.health < hp - 1.0:
			print("[plane-test]      iniste hasar: %s, hiz %s -> %s, can %.0f -> %.0f, agl %.1f, degis %.1f" % [v.global_position.round(), vel.round(), v.linear_velocity.round(), hp, v.health, r.agl, r.last_touch])
		t += 1.0 / 60.0
	_release()


func _run() -> void:
	game.menu.set_process_unhandled_input(false)
	game.arsenal.set_physics_process(false)
	game.arsenal.set_process(false)
	game.daynight.hours = 14.0
	game.peds.set_physics_process(false)
	game.daily.set_physics_process(false)
	air = game.air
	if shot_mode:
		await _scenes()
	else:
		var only := ""  # --bolum=1 / --bolum=2: yarısı (aynı anda çalıştırmak için)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--bolum="):
				only = a.get_slice("=", 1)
		if only != "2":
			await _docks()
			await _licence()
			await _flight()
			await _limits()
			await _crashes()
		if only != "1":
			await _mail()
			await _others()
			await _net()
			await _save()
	_release()
	print("[plane-test] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- iskeleler, lisans

func _docks() -> void:
	_check("%08x" % game.city.fingerprint() == FINGERPRINT, "sehrin izi degismedi (online uyumu): %08x" % game.city.fingerprint())
	var space := game.get_world_3d().direct_space_state
	for i in Seaplanes.DOCKS.size():
		var nm: String = Seaplanes.DOCKS[i][2]
		var at := air.seaplanes.spot_xf(i)
		await _foot(at.origin + Vector3(at.basis.z.x * 2.0, 2.0, 0) + Vector3(0, 0, -3.65 if i == 0 else 3.4))
		_check(BoatRig.is_water(at.origin), "%s: baglama yeri denizde" % nm)
		var sh := BoxShape3D.new()
		sh.size = Vector3(12.2, 4.6, 9.6)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sh
		q.transform = Transform3D(at.basis, at.origin + Vector3(0, 2.35, 0))
		q.collision_mask = 1 | 2
		q.exclude = [game.walker.get_rid()]
		var hits := space.intersect_shape(q, 4).filter(func(h: Dictionary) -> bool: return h.collider != game.walker)
		_check(hits.is_empty(), "%s: kanatlarin yeri bos %s" % [nm, hits.map(func(h: Dictionary) -> String: return str((h.collider as Node).name))])
		# kalkış yolu: iskeleden baktığı yönde 260 m açık su
		sh.size = Vector3(12.0, 3.0, 8.0)
		q.transform.origin = at.origin + Vector3(0, 2.6, 0) - at.basis.z * 6.0
		q.motion = -at.basis.z * 260.0
		var free: float = space.cast_motion(q)[0]
		_check(free > 0.999, "%s: kalkis yolu acik (%.0f m)" % [nm, free * 260.0])
		var v := air.seaplanes.spawn(i)
		await _frames(240)
		_check(is_instance_valid(v) and v.global_position.distance_to(at.origin) < 0.5 and v.global_basis.y.y > 0.995 and v.health > 99.0 and not (v.air as PlaneRig).aloft,
			"%s: ucak yuzuyor (kayma %.2f m, y %.2f, can %.0f)" % [nm, v.global_position.distance_to(at.origin), v.global_position.y, v.health])
		var w := game.walker
		_check(absf(w.global_position.y - Marina.DECK_Y) < 0.15 and not w.swimming, "%s: iskelede duruluyor (y %.2f)" % [nm, w.global_position.y])
		_check(game._enter_prompt().contains("çağı"), "%s: iskeleden binilebiliyor: %s" % [nm, game._enter_prompt()])
	# Liman: helipistin ucundan iskeleye yürünür
	var foot: OnFoot = await _foot(Vector3(City.SEA_X + 24.0, 0.8, Helipads.QUAY_Z))
	await _walk(Vector3.RIGHT, 3.0)
	_check(foot.global_position.x > City.SEA_X + 32.0 and not foot.swimming, "pistten iskeleye yuruyor (x +%.1f, y %.2f)" % [foot.global_position.x - City.SEA_X, foot.global_position.y])


func _licence() -> void:
	var at := air.seaplanes.spot_xf(0).origin
	await _foot(Vector3(at.x, 0.6, Helipads.QUAY_Z + 0.6))
	air.seaplanes.spawn(0)
	await _frames(30)
	_check(game._enter_prompt().contains("kaçır"), "ipucu: %s" % game._enter_prompt())
	await _tap("interact")
	await _frames(20)
	_check(game.in_car() and game.player.type == "ucak" and game.wanted.stars == 2, "lisanssiz binince %d yildiz" % game.wanted.stars)
	game.wanted.clear("")
	await _foot(Vector3(at.x, 0.6, Helipads.QUAY_Z + 0.6), true)
	air.seaplanes.spawn(0)
	await _frames(30)
	_check(game._enter_prompt() == "F: Deniz uçağına bin", "ipucu: %s" % game._enter_prompt())
	await _tap("interact")
	await _frames(40)
	_check(game.in_car() and game.wanted.stars == 0, "lisansla binince yildiz yok")
	await _tap("interact")
	await _frames(40)
	_check(not game.in_car() and not game.walker.swimming and game.walker.global_position.y > 0.2, "inince iskelede (%.1f, y %.2f)" % [game.walker.global_position.x - at.x, game.walker.global_position.y])


# ---------------------------------------------------------------- uçuş

func _flight() -> void:
	var v: Vehicle = await _start()
	var r := _rig()
	_check(r.rotor > 0.99 and r.power == 0.0 and v.linear_velocity.length() < 0.5, "motor rolantide, ucak yerinde")
	Input.action_press("brake")
	await _frames(120)
	_release()
	_check(v.forward_speed < -1.5, "S ile geri geri ayriliyor (%.1f m/sn)" % v.forward_speed)
	v = await _start()
	r = _rig()
	Input.action_press("accelerate")
	var t := 0
	while v.forward_speed < PlaneRig.TAKEOFF + 1.0 and t < 900:
		await get_tree().physics_frame
		t += 1
	_check(t < 600 and not r.aloft and r.power > 0.99, "suda %.1f sn'de kalkis hizina ulasti (%.0f km/sa)" % [t / 60.0, v.forward_speed * 3.6])
	_check(air.prompt.contains("Boşluk"), "kalkis ipucu: %s" % air.prompt)
	Input.action_press("handbrake")
	await _frames(300)
	_release()
	var run := v.global_position.x - air.seaplanes.spot_xf(0).origin.x
	_check(r.aloft and v.global_position.y > 15.0 and v.health > 99.0, "havalandi: 5 sn'de %.0f m, iskeleden %.0f m sonra" % [v.global_position.y, run])
	# düz uçuş, gaz kolu yerinde kalır
	v = await _aloft(OPEN + Vector3(0, 60, 0), Vector3.BACK, 45.0, 1.0)
	r = _rig()
	await _frames(240)
	var y := v.global_position.y
	await _frames(240)
	_check(absf(v.global_position.y - y) < 1.5 and r.power > 0.99, "tuslar birakilinca duz ucuyor (yukseklik farki %.1f m)" % absf(v.global_position.y - y))
	_check(v.forward_speed > 56.0 and v.forward_speed < 64.0, "en yuksek hiz %.0f km/sa" % (v.forward_speed * 3.6))
	var head := v.rotation.y
	Input.action_press("steer_right")
	await _frames(120)
	var bank := r.tilt.basis.get_euler().z
	var side := absf(v.linear_velocity.dot(v.global_basis.x))
	_release()
	var turned := rad_to_deg(wrapf(head - v.rotation.y, -PI, PI))
	_check(turned > 35.0 and turned < 110.0 and bank < -0.3 and side < 16.0, "saga yatarak donuyor (2 sn'de %.0f derece, yatis %.2f, kayma %.0f m/sn)" % [turned, bank, side])
	_check(game.hud._speed.text.contains(" m ") and game.hud._health_lbl.text == "DENİZ UÇAĞI  ·  GAZ %100", "gosterge: %s, %s" % [game.hud._speed.text, game.hud._health_lbl.text])
	# tutunma kaybı ve toparlama
	v = await _aloft(OPEN + Vector3(0, 110, 0), Vector3.BACK, 40.0, 0.0)
	r = _rig()
	Input.action_press("handbrake")
	t = 0
	while r.lift > 0.5 and t < 1200:
		await get_tree().physics_frame
		t += 1
	_release()
	y = v.global_position.y
	await _frames(20)
	_check(t < 1200 and air.prompt.contains("TUTUNAM"), "gazsiz tirmaninca tutunamiyor (%.0f km/sa): %s" % [v.forward_speed * 3.6, air.prompt])
	Input.action_press("accelerate")
	await _frames(420)
	_release()
	_check(r.lift > 0.95 and v.global_position.y > 25.0 and v.linear_velocity.y > -1.0, "gaz verince toparladi (%.0f m kaybetti)" % (y - v.global_position.y))
	# suya iniş: elle ve kendi hâline bırakılınca
	v = await _aloft(OPEN + Vector3(0, 40, 0), Vector3.BACK, 40.0, 0.5)
	r = _rig()
	await _splashdown(v)
	_check(not r.aloft and r.in_water and v.health > 99.0 and v.global_position.y < 2.4, "suya indi (degis %.1f m/sn, can %.0f, y %.2f)" % [r.last_touch, v.health, v.global_position.y])
	v = await _aloft(OPEN + Vector3(0, 12, 0), Vector3.BACK, 40.0, 0.0)
	r = _rig()
	await _frames(900)
	_check(not r.aloft and v.health > 90.0, "gazi kesip birakinca kendisi indi (degis %.1f m/sn, can %.0f)" % [r.last_touch, v.health])
	# yeniden kalkış
	Input.action_press("accelerate")
	Input.action_press("handbrake")
	await _frames(720)
	_release()
	_check(r.aloft and v.global_position.y > 12.0, "yeniden havalandi (%.0f m)" % v.global_position.y)


func _limits() -> void:
	var v: Vehicle = await _aloft(OPEN + Vector3(0, 130, 0), Vector3.BACK, 55.0, 1.0)
	Input.action_press("handbrake")
	await _frames(600)
	_check(v.global_position.y > 155.0 and v.global_position.y < HeliRig.CEILING + 3.0, "tavan %.0f m" % v.global_position.y)
	for c: Array in [[Vector3(-100, 110, 500), Vector3.LEFT], [Vector3(500, 110, -250), Vector3.FORWARD], [Vector3(500, 110, 1290), Vector3.BACK], [Vector3(Air.BOUNDS.end.x - 100.0, 168, 500), Vector3.RIGHT]]:
		v = await _aloft(c[0], c[1], 58.0, 1.0)
		await _frames(900)
		var p := v.global_position
		_check(Air.BOUNDS.grow(90.0).has_point(Vector2(p.x, p.z)) and not v.is_destroyed, "ucus siniri tutuyor (%d, %d)" % [roundi(p.x), roundi(p.z)])


# ---------------------------------------------------------------- kazalar

func _crashes() -> void:
	# pilotsuz kalan süzülüp düşer, batar
	var v: Vehicle = await _aloft(OPEN + Vector3(0, 60, 0), Vector3.BACK)
	game._exit_car(true)
	await _frames(5)
	_check(game.walker.sky and not is_instance_valid(v.driver), "havada atlayinca bosluga dusuyor")
	await _frames(600)
	_check(not is_instance_valid(v) or v.is_destroyed, "pilotsuz ucak dustu")
	# binaya çarpma
	v = await _aloft(Vector3(City.SEA_X + 80, 14, 382), Vector3.LEFT, 50.0, 1.0)
	await _frames(240)
	_check(not is_instance_valid(v) or v.health < 60.0, "carpinca hasar aliyor (can %.0f)" % (v.health if is_instance_valid(v) else 0.0))
	# karaya iniş: kayar, hasar alır, yeniden kalkamaz
	v = await _aloft(Vector3(5.0 * City.BLOCK, 8, 9.5 * City.BLOCK), Vector3.FORWARD, 26.0, 0.3)
	Input.action_press("sprint")
	await _frames(240)
	_release()
	Input.action_press("accelerate")
	Input.action_press("handbrake")
	await _frames(240)
	_release()
	_check(is_instance_valid(v) and not (v.air as PlaneRig).aloft and v.linear_velocity.length() < 8.0, "karadan kalkamiyor (hiz %.1f, can %.0f): %s" % [v.linear_velocity.length(), v.health, air.prompt])
	# iskelede onarım
	v = await _start()
	v.health = 50.0
	await _frames(5)
	var m := game.economy.money
	_check(air.prompt.contains("onar"), "onarim ipucu: %s" % air.prompt)
	await _tap("talk")
	_check(v.health > 99.0 and game.economy.money == m - 600 and not air.mail.active, "iskelede onarildi (%d)" % (game.economy.money - m))
	# patlayınca batar, oyuncu suda
	v = await _start(2)
	v.place(Transform3D(Basis(), OPEN + Vector3(0, PlaneRig.FLOAT, 0)))
	await _frames(30)
	game._exit_car(true)
	await _frames(20)
	_check(game.walker.swimming, "acikta inen yuzuyor")
	v.take_damage(1000.0)
	await _frames(700)
	_check(not is_instance_valid(v) or v.global_position.y < -0.5, "yanan ucak batti (y %.1f)" % (v.global_position.y if is_instance_valid(v) else -9.0))


# ---------------------------------------------------------------- posta

func _mail() -> void:
	var mail := air.mail
	# atış hesabı gerçek düşüşle aynı
	var v: Vehicle = await _aloft(OPEN + Vector3(0, 50, 0), Vector3.BACK, 45.0, 0.7)
	mail.start(0)
	mail.stops[0].pos = OPEN + Vector3(0, 0, 100)
	await _frames(2)
	var guess := AirMail.predict(mail.drop_from(v), v.linear_velocity, 0.0)
	mail.stops[0].pos = guess
	mail.drop(v)
	await _frames(400)
	_check(mail.last_miss < 1.5 and mail.hits == 1, "cuval halkanin gosterdigi yere dustu (%.1f m)" % mail.last_miss)
	mail.stop("")
	# bütün adresler ulaşılır: yanlarında yüksek engel yok, ada adresleri karada
	for a: Array in AirMail.ADDRESSES:
		var y := mail.ground(a[0])
		_check(y < 45.0 and (y > 0.1 or String(a[1]) == "Marina"), "adres %s: yukseklik %.1f m" % [a[1], y])

	# otomatik pilotla bir uçuş
	v = await _start()
	_check(air.prompt.contains("Posta"), "is ipucu: %s" % air.prompt)
	var m := game.economy.money
	await _tap("talk")
	_check(mail.active and air.job() == mail and mail.stops.size() == AirMail.STOPS and game.sea.busy() != "" and game.saves.block_reason() != "", "posta basladi: %s" % game.saves.block_reason())
	Input.action_press("accelerate")
	Input.action_press("handbrake")
	await _frames(840)
	_release()
	var t := 0
	var hp := v.health
	while mail.active and not mail.returning and t < 60 * 420:
		var p := mail.target_pos()
		_fly_step(v, Vector3(p.x, _over(v, maxf(p.y + 45.0, 55.0)), p.z))
		if mail._cd <= 0.0 and mail._aim.visible:
			var hit := AirMail.predict(mail.drop_from(v), v.linear_velocity, p.y)
			if Vector2(hit.x - p.x, hit.z - p.z).length() < 9.0:
				await _tap("talk")
		await get_tree().physics_frame
		if v.health < hp - 1.0:
			print("[plane-test]      carpma: %s, adres %s, can %.0f" % [v.global_position.round(), mail.stops[mail.stop_i].ad, v.health])
		hp = v.health
		t += 1
	_check(mail.returning and mail.hits >= 3, "cuvallar atildi: %d/%d (%.0f sn, can %.0f)" % [mail.hits, mail.stops.size(), t / 60.0, v.health])
	_check(int(game.stats.get("posta", 0)) == mail.hits + 1 or int(game.stats.get("posta", 0)) == mail.hits, "istatistik: %d posta" % int(game.stats.get("posta", 0)))
	# açıktan iskeleye doğru yaklaş, suya in, iskeleye sür
	for leg: Array in [[Vector3(480, 0, 230), 50.0], [Vector3(300, 0, 130), 60.0]]:
		var out: Vector3 = Seaplanes.dock_pos(0) + leg[0]
		_away = false
		while mail.active and t < 60 * 520 and _fly_step(v, Vector3(out.x, _over(v, 45.0), out.z), 40.0) > float(leg[1]):
			await get_tree().physics_frame
			t += 1
	await _splashdown(v)
	_check(not v.is_destroyed and (v.air as PlaneRig).in_water, "iskelenin aciginda suya indi (can %.0f)" % v.health)
	while mail.active and t < 60 * 640:
		_fly_step(v, Seaplanes.dock_pos(0), 0.0)
		(v.air as PlaneRig).power = 0.3
		Input.action_release("handbrake")
		await get_tree().physics_frame
		t += 1
	_release()
	_check(not mail.active and game.economy.money > m + AirMail.HOME_PAY and int(game.stats.get("posta_ucus", 0)) == 1, "posta ucusu bitti: %+d" % (game.economy.money - m))
	# bırakma
	v = await _start()
	mail.start(0)
	await _frames(5)
	await _tap("cancel_mission")
	_check(not mail.active and air.job() == null, "posta birakilabiliyor")
	mail.start(0)
	game._exit_car(true)
	await _frames(5)
	_check(not mail.active, "ucaktan inince posta iptal")


# ---------------------------------------------------------------- öteki sistemler

func _others() -> void:
	var v: Vehicle = await _start()
	_check(air.craft() == v and air.heli() == null and air.seaplanes.plane() == v and not air.flying(), "helikopter isleri ucagi saymiyor")
	v = await _aloft(Helipads.PADS[1][0] + Vector3(0, 30, 0), Vector3.RIGHT, 40.0, 0.7)
	await _frames(5)
	_check(air.flying() and not air.prompt.contains("turunu") and not air.prompt.contains("onar"), "ucan ucak ucus sayiliyor")
	game.heli.enabled = true
	game.wanted.add_heat(9.0, "")
	game.heli.cooldown = 0.0
	await _frames(10)
	_check(game.heli.present(), "%d yildizda polis helikopteri geliyor" % game.wanted.stars)
	game.heli.reset()
	game.wanted.clear("")
	game.heli.enabled = false
	_check(game.menu.stats_text().contains("posta"), "istatistik yazisi")


func _net() -> void:
	var v: Vehicle = await _aloft(OPEN + Vector3(0, 50, 0), Vector3.BACK)
	var u := NetState.unpack(game.online.my_state())
	_check(u.type == "ucak", "ag paketinde ucak: %s" % u.type)
	var rv := Vehicle.new()
	rv.remote = true
	rv.configure("ucak")
	rv.position = v.global_position + Vector3(25, 0, 0)
	game.add_child(rv)
	rv.set_driver(game._player_look)
	for k in 120:
		rv.apply_net(u)
		await get_tree().physics_frame
	_check(rv.air is PlaneRig and (rv.air as PlaneRig).aloft and rv.air.rotor > 0.9 and is_instance_valid(rv.driver), "baska oyuncunun ucagi kuruldu, pervanesi donuyor")
	rv.free()


func _save() -> void:
	var v: Vehicle = await _start(1)
	var st := game.capture_state()
	game.apply_state({"aracta": true, "para": 10})
	await _frames(10)
	game.apply_state(st)
	await _frames(60)
	v = game.player
	_check(v.type == "ucak" and v.global_position.distance_to(air.seaplanes.spot_xf(1).origin) < 0.8 and air.licence, "iskelede kayit yerinde acildi")
	v = await _aloft(Seaplanes.dock_pos(2) + Vector3(-150, 90, 60))
	st = game.capture_state()
	game.apply_state(st)
	await _frames(60)
	v = game.player
	_check(v.type == "ucak" and v.global_position.distance_to(air.seaplanes.spot_xf(2).origin) < 0.8 and v.health > 99.0, "ucarken kayit en yakin iskelede acildi")
	await _foot(Vector3(City.SEA_X - 60.0, 0.2, Helipads.QUAY_Z))
	air.enabled = true
	game.play_time = 0.0
	await _frames(60)
	_check(is_instance_valid(air.seaplanes.planes[0]) and is_instance_valid(air.helis[0]), "yakin iskelede ucak, pistte helikopter belirdi")
	air.enabled = false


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
	if OS.get_cmdline_user_args().has("--kisa"):
		await _late_scenes()
		return
	game.daynight.hours = 10.0
	await _foot(Vector3(City.SEA_X + 27.0, 0.7, Helipads.QUAY_Z + 0.4), true)
	air.seaplanes.spawn(0)
	air.spawn(0)
	await _frames(40)
	await _look(-PI * 0.5 - 0.25, -0.12)
	await _shot("iskele_liman")
	for i in [1, 2]:
		var at := air.seaplanes.spot_xf(i).origin
		await _foot(at + Vector3(9.0, 0, 3.4), true)
		air.seaplanes.spawn(i)
		await _frames(40)
		await _look(PI * 0.5 - 0.3, -0.15)
		await _shot("iskele_%d" % i)
	var v: Vehicle = await _start()
	await _shot("bagli")
	Input.action_press("accelerate")
	await _frames(240)
	await _shot("suda_hiz")
	Input.action_press("handbrake")
	await _frames(200)
	await _shot("kalkis")
	_release()
	v = await _aloft(OPEN + Vector3(-60, 35, 0), Vector3.LEFT, 50.0, 0.9)
	await _frames(90)
	await _look(v.rotation.y + PI * 0.7, -0.08, 1.2)
	await _shot("yandan")
	v = await _aloft(Vector3(1600, 70, 250), Vector3(0.8, 0, -0.55).normalized(), 50.0, 0.9)
	await _frames(60)
	Input.action_press("steer_left")
	await _frames(45)
	await _shot("donus")
	_release()
	v = await _start()
	air.mail.start(0)
	var p := air.mail.target_pos()
	var from := (OPEN - p).normalized()
	v.place(Transform3D(Basis.looking_at(-Vector3(from.x, 0, from.z).normalized()), Vector3(p.x, p.y + 42.0, p.z) + Vector3(from.x, 0, from.z).normalized() * 230.0))
	(v.air as PlaneRig).launch(45.0, 0.75)
	await _frames(110)
	await _shot("posta_nisan")
	for k in 300:
		_fly_step(v, Vector3(p.x, p.y + 42.0, p.z))
		var hit := AirMail.predict(air.mail.drop_from(v), v.linear_velocity, p.y)
		if Vector2(hit.x - p.x, hit.z - p.z).length() < 6.0:
			break
		await get_tree().physics_frame
	await _tap("talk")
	await _frames(40)
	await _shot("posta_cuval")
	await _frames(90)
	await _shot("posta_isabet")
	air.mail.stop("")
	v = await _aloft(OPEN + Vector3(0, 9, 0), Vector3.LEFT, 32.0, 0.4)
	Input.action_press("sprint")
	for k in 300:
		if not _rig().aloft:
			break
		await get_tree().physics_frame
	_release()
	await _frames(10)
	await _shot("inis")
	await _late_scenes()


## Harita ve gece (--kisa ile yalnızca bunlar).
func _late_scenes() -> void:
	var v: Vehicle = await _start()
	game.map.open()
	await get_tree().create_timer(0.8).timeout
	await _shot("harita")
	game.map.close()
	await _frames(5)
	v = await _start()
	game.daynight.hours = 22.5
	await _look(v.rotation.y + 0.5, -0.2, 1.2)
	await _shot("gece")
