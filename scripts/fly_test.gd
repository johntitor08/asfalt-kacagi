extends Node
## --fly-test: helikopter. Pistler, lisans ve kaçırma, kalkış, asılı kalma, hız, iniş, sınırlar, çarpma ve suya düşme,
## paraşüt, hava turu (otomatik pilotla), hava ambulansı, polis helikopteri, yerdeki sistemler, ağ, kayıt.
## --fly-shot: yalnızca görüntüler: pistler, uçuş, kokpit yanı, tur, paraşüt, ambulans, harita, gece.

const FINGERPRINT := "88cdc321"

var game: Game
var air: Air
var shot_mode := false
var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[fly-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _shot(n: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://fly_shot_%s.png" % n))
	print("[fly-test] goruntu: %s" % n)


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


func _pad(i: int) -> Vector3:
	return Helipads.PADS[i][0]


## Oyuncu i. pistte, pervanesi dönen helikopterde.
func _start(i := 0, licence := true) -> Vehicle:
	_release()
	game.apply_state({"aracta": true, "arac_tur": "heli", "arac_renk": Color(0.1, 0.42, 0.72), "para": 9000,
		"arac_konum": air.spot_xf(i), "hava_isleri": {"lisans": licence}})
	await _frames(170)
	_clear_traffic()
	return game.player


## Oyuncu havada, verilen yerde asılı.
func _aloft(at: Vector3, dir := Vector3.RIGHT) -> Vehicle:
	var v: Vehicle = await _start()
	v.place(Transform3D(Basis.looking_at(dir), at))
	await _frames(40)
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


func _steer(s: float) -> void:
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	if s > 0.03:
		Input.action_press("steer_right", minf(s, 1.0))
	elif s < -0.03:
		Input.action_press("steer_left", minf(-s, 1.0))


func _updown(dy: float, slack := 1.0) -> void:
	if dy > slack:
		Input.action_press("handbrake")
	else:
		Input.action_release("handbrake")
	if dy < -slack:
		Input.action_press("sprint")
	else:
		Input.action_release("sprint")


## Bir karelik uçuş: hedefe döner, hızlanır, yüksekliğini hedefe getirir. Yatay uzaklığı döner.
func _fly_step(v: Vehicle, to: Vector3, stop: bool) -> float:
	var d := to - v.global_position
	var dy := d.y
	d.y = 0.0
	var dist := d.length()
	var fwd := -v.global_basis.z
	fwd.y = 0.0
	var ang := fwd.normalized().signed_angle_to(d.normalized(), Vector3.UP) if dist > 1.0 else 0.0
	_steer(-ang * 1.8)
	_updown(dy - v.linear_velocity.y * 0.5)
	Input.action_release("accelerate")
	Input.action_release("brake")
	var want := 44.0 if not stop else clampf(dist * 0.5, 0.0, 44.0)
	if absf(ang) > 0.6 and dist > 4.0:
		want = minf(want, 12.0)
	var p := clampf(want / 44.0 + (want - v.forward_speed) * 0.12, -1.0, 1.0)
	if p > 0.05:
		Input.action_press("accelerate", p)
	elif p < -0.05:
		Input.action_press("brake", -p)
	return dist


## Önce yükselir, sonra hedefin üstüne gider ve iner.
func _fly_land(v: Vehicle, to: Vector3, height: float, secs: float) -> bool:
	var t := 0.0
	while t < secs and v.global_position.y < height - 4.0:
		_updown(1000.0)
		await get_tree().physics_frame
		t += 1.0 / 60.0
	while t < secs and is_instance_valid(v) and not v.is_destroyed:
		var d := _fly_step(v, Vector3(to.x, height, to.z), true)
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if d < 1.6 and v.linear_velocity.length() < 2.5:
			break
	_release()
	while t < secs and not v.air.landed and not v.is_destroyed:
		Input.action_press("sprint")
		await get_tree().physics_frame
		t += 1.0 / 60.0
	_release()
	await _frames(20)
	return v.air.landed


func _run() -> void:
	game.menu.set_process_unhandled_input(false)
	game.arsenal.set_physics_process(false)
	game.arsenal.set_process(false)
	game.daynight.hours = 14.0
	game.peds.set_physics_process(false)
	game.daily.set_physics_process(false)  # günlük görev ödülü kasayı değiştirmesin
	air = game.air
	if shot_mode:
		if not OS.get_cmdline_user_args().has("--kisa"):
			await _scenes()
		else:
			await _late_scenes()
	else:
		await _pads()
		await _licence()
		await _flight()
		await _limits()
		await _falls()
		await _chute()
		await _tour()
		await _rescue()
		await _police()
		await _ground()
		await _net()
		await _save()
	_release()
	print("[fly-test] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- pistler, lisans

func _pads() -> void:
	_check("%08x" % game.city.fingerprint() == FINGERPRINT, "sehrin izi degismedi (online uyumu): %08x" % game.city.fingerprint())
	await _foot(Vector3(City.SEA_X - 9.0, 0.2, Helipads.QUAY_Z))
	for i in Helipads.PADS.size():
		air.spawn(i)
	await _frames(200)
	for i in air.helis.size():
		var v: Vehicle = air.helis[i]
		var at := air.spot_xf(i).origin
		_check(v.global_position.distance_to(at) < 0.25 and v.global_basis.y.y > 0.998 and v.health > 99.0 and v.air.landed and v.air.rotor == 0.0,
			"%s: helikopter duruyor (kayma %.2f m, dik %.3f, can %.0f)" % [Helipads.PADS[i][1], v.global_position.distance_to(at), v.global_basis.y.y, v.health])
		var q := PhysicsShapeQueryParameters3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 8.0
		sh.height = 80.0
		q.shape = sh
		q.transform.origin = (Helipads.PADS[i][0] as Vector3) + Vector3(0, 46.0, 0)
		q.collision_mask = 1
		_check(game.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty(), "%s: ustu acik" % Helipads.PADS[i][1])
	var w := game.walker
	await _walk(Vector3.RIGHT, 5.0)
	_check(w.global_position.x > _pad(0).x - 10.0 and absf(w.global_position.y - Helipads.SEA_TOP) < 0.1, "rihtimdan piste yuruyor (x +%.1f, y %.2f)" % [w.global_position.x - City.SEA_X, w.global_position.y])
	for i in [1, 2]:  # kara pistlerine kaldırımdan çıkılır
		w = await _foot(_pad(i) + Vector3(0, 0.2, 13.0))
		await _walk(Vector3.FORWARD, 2.5)
		_check(absf(w.global_position.y - Helipads.LAND_TOP) < 0.1 and w.global_position.z < _pad(i).z + 9.0, "%s: yuruyerek cikiliyor (%s)" % [Helipads.PADS[i][1], w.global_position - _pad(i)])
	w = await _foot(Vector3(3.5 * 70.0, 0.1, 4.0 * 70.0))
	await _walk(Vector3.BACK, 3.0)
	_check(absf(w.global_position.y - City.CURB_H) < 0.05, "kaldirima ziplamadan cikiyor (y %.2f)" % w.global_position.y)
	var car := Vehicle.new()
	car.configure("sedan")
	car.position = Vector3(City.SEA_X - 12.0, 0.6, Helipads.QUAY_Z)
	car.rotation.y = -PI * 0.5
	game.add_child(car)
	await _frames(20)
	for k in 120:
		car.apply_central_force(Vector3.RIGHT * car.mass * 8.0)
		await get_tree().physics_frame
	_check(car.global_position.x < City.SEA_X + 1.0, "araba piste giremiyor (x %+.1f)" % (car.global_position.x - City.SEA_X))
	car.free()


func _licence() -> void:
	# lisanssız kaçırma
	var w: OnFoot = await _foot(_pad(0) + Vector3(-2.6, 0.1, 0.6))
	air.spawn(0)
	await _frames(30)
	_check(game._enter_prompt().contains("kaçır"), "ipucu: %s" % game._enter_prompt())
	await _tap("interact")
	await _frames(20)
	_check(game.in_car() and game.player.type == "heli" and game.wanted.stars == 2, "lisanssiz binince %d yildiz" % game.wanted.stars)
	game.wanted.clear("")

	# lisans
	w = await _foot(Helipads.desk(0) + Vector3(0, 0.1, -1.0), false, 900)
	_check(air.prompt.contains("lisans") and air.desks[0].visible, "kulube ipucu: %s" % air.prompt)
	await _tap("talk")
	_check(not air.licence and game.economy.money == 900, "parasi yetmeyen lisans alamiyor")
	game.economy.add(5000)
	await _tap("talk")
	_check(air.licence and game.economy.money == 900 and not air.desks[0].visible, "lisans alindi, kalan para %d" % game.economy.money)
	air.spawn(0)
	w.global_position = _pad(0) + Vector3(-2.6, 0.1, 0.6)
	await _frames(20)
	_check(game._enter_prompt() == "F: Helikoptere bin", "ipucu: %s" % game._enter_prompt())
	await _tap("interact")
	await _frames(20)
	_check(game.in_car() and game.wanted.stars == 0, "lisansla binince yildiz yok")


# ---------------------------------------------------------------- uçuş

func _flight() -> void:
	var v: Vehicle = await _start()
	_check(v.air.landed and v.air.rotor > 0.99 and is_instance_valid(v.driver), "pistte, pervane donuyor")
	Input.action_press("accelerate")
	await _frames(60)
	_release()
	_check(Vector2(v.global_position.x - _pad(0).x, v.global_position.z - _pad(0).z).length() < 0.3, "yerdeyken gaz kaydirmiyor")
	Input.action_press("handbrake")
	await _frames(300)
	_release()
	var y := v.global_position.y
	_check(y > 35.0 and y < 65.0 and v.health > 99.0, "5 sn'de %.0f m'ye cikti" % y)
	await _frames(120)
	var p := v.global_position
	await _frames(240)
	_check(v.global_position.distance_to(p) < 0.6 and v.global_basis.y.y > 0.999, "tuslar birakilinca asili kaliyor (kayma %.2f m)" % v.global_position.distance_to(p))
	var head := v.rotation.y
	Input.action_press("steer_right")
	await _frames(60)
	_release()
	await _frames(30)
	var turned := wrapf(v.rotation.y - head, -PI, PI)
	_check(turned < -0.8 and turned > -1.9, "saga donuyor (1 sn'de %.0f derece)" % rad_to_deg(-turned))
	Input.action_press("accelerate")
	await _frames(420)
	var top := v.forward_speed
	_check(top > 41.0 and top < 46.0 and absf(v.global_position.y - p.y) < 3.0, "en yuksek hiz %.0f km/sa, yukseklik korunuyor" % (top * 3.6))
	Input.action_press("steer_left")
	await _frames(90)
	var side := absf(v.linear_velocity.dot(v.global_basis.x))
	_check(side < 24.0 and v.air.tilt.basis.get_euler().z > 0.15, "donuste sola yatiyor (%.2f rad), yana kayma %.0f m/sn" % [v.air.tilt.basis.get_euler().z, side])
	_release()
	await _frames(420)
	_check(v.linear_velocity.length() < 1.5, "gaz birakilinca duruyor (%.1f m/sn)" % v.linear_velocity.length())
	Input.action_press("brake")
	await _frames(180)
	_check(v.forward_speed < -9.0 and not v.braking(), "geri ucuyor (%.0f m/sn)" % v.forward_speed)
	_release()
	_check(game.hud._speed.text.contains(" m ") and game.hud._health_lbl.text == "HELİKOPTER", "gosterge: %s, %s" % [game.hud._speed.text, game.hud._health_lbl.text])

	# iniş: Mercan ve Karçam'ın pistleri de
	for i in 3:
		v = await _aloft(_pad(i) + Vector3(-70, 45, 20))
		var ok: bool = await _fly_land(v, _pad(i), 40.0, 60.0)
		_check(ok and v.global_position.distance_to(_pad(i)) < 5.0 and v.health > 99.0, "%s: indi (%.1f m, can %.0f)" % [Helipads.PADS[i][1], v.global_position.distance_to(_pad(i)), v.health])
	# çatıya iniş
	var roof := _find_roof()
	v = await _aloft(roof + Vector3(0, 12, 0))
	Input.action_press("sprint")
	await _frames(360)
	_release()
	_check(v.air.landed and v.health > 99.0 and absf(v.global_position.y - roof.y - HeliRig.SKID) < 0.4, "catiya indi (cati %.0f m, can %.0f)" % [roof.y, v.health])
	# el değmeden yerde kalma ve yeniden kalkma
	p = v.global_position
	await _frames(120)
	_check(v.global_position.distance_to(p) < 0.1, "catida kaymiyor")


## Helikopterin sığacağı düz ve yüksek bir çatı.
func _find_roof() -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 6000:
		var x := rng.randf_range(80.0, 1040.0)
		var z := rng.randf_range(80.0, 1040.0)
		var at := air.rescue.landing_spot(x, z)
		if at != Vector3.INF and at.y > 8.0:
			return at
	return Vector3(500, 0, 500)


func _limits() -> void:
	var v: Vehicle = await _aloft(Vector3(City.SEA_X + 200, 120, 400))
	Input.action_press("handbrake")
	await _frames(600)
	_check(v.global_position.y > 160.0 and v.global_position.y < HeliRig.CEILING + 2.0, "tavan %.0f m" % v.global_position.y)
	for c: Array in [[Vector3(-100, 90, 500), Vector3.LEFT], [Vector3(500, 90, -250), Vector3.FORWARD], [Vector3(500, 90, 1290), Vector3.BACK], [Vector3(Air.BOUNDS.end.x - 100.0, 168, 500), Vector3.RIGHT]]:
		v = await _aloft(c[0], c[1])
		Input.action_press("accelerate")
		await _frames(900)
		_release()
		var p := v.global_position
		_check(Air.BOUNDS.grow(60.0).has_point(Vector2(p.x, p.z)) and not v.is_destroyed, "ucus siniri tutuyor (%d, %d)" % [roundi(p.x), roundi(p.z)])
	# iki kıyı arası
	v = await _aloft(Vector3(1100, 60, 420))
	Input.action_press("accelerate")
	var t := 0
	while v.global_position.x < City.COAST_X + 20.0 and t < 2400:
		await get_tree().physics_frame
		t += 1
	_release()
	_check(v.global_position.x >= City.COAST_X + 20.0 and not v.is_destroyed, "bogazi ucarak gecti (%.0f sn)" % (t / 60.0))


# ---------------------------------------------------------------- düşme

func _falls() -> void:
	# pilotsuz kalan düşer ve patlar
	var v: Vehicle = await _aloft(Vector3(City.SEA_X - 40.0, 60, 35))
	game._exit_car(true)
	await _frames(5)
	_check(game.walker.sky and not is_instance_valid(v.driver), "havada atlayinca bosluga dusuyor")
	await _frames(420)
	_check(not is_instance_valid(v) or v.is_destroyed, "pilotsuz helikopter dusup patladi")

	# suya değen batar, oyuncu yüzer
	v = await _aloft(Vector3(City.SEA_X + 250, 12, 400))
	Input.action_press("sprint")
	await _frames(60)
	_check(air.prompt.contains("SUYA"), "su uyarisi: %s" % air.prompt)
	await _frames(400)
	_release()
	_check(is_instance_valid(game.walker) and game.walker.swimming and (not is_instance_valid(v) or v.is_destroyed), "suya dusen helikopter batti, oyuncu yuzuyor")

	# çarpma hasarı
	v = await _aloft(Vector3(City.SEA_X + 60, 14, 382), Vector3.LEFT)
	Input.action_press("accelerate")
	await _frames(240)
	_release()
	_check(v.health < 90.0, "gemiye carpinca hasar aliyor (can %.0f)" % v.health)

	# pistte onarım
	v = await _start()
	v.health = 50.0
	await _frames(5)
	var m := game.economy.money
	_check(air.prompt.contains("onar"), "onarim ipucu: %s" % air.prompt)
	await _tap("talk")
	_check(v.health > 99.0 and game.economy.money == m - 600, "pistte onarildi (%d)" % (game.economy.money - m))


# ---------------------------------------------------------------- paraşüt

## Paraşütle hedefe süzülür; indiği yerin uzaklığını döner.
func _glide(to: Vector3, secs := 60.0) -> float:
	var w := game.walker
	var t := 0.0
	while t < secs and is_instance_valid(w) and w.sky:
		var d := to - w.global_position
		d.y = 0.0
		game.camera.yaw = atan2(-d.x, -d.z)
		game.camera._mouse_idle = 0.0
		var time_left := w.gap / OnFoot.CHUTE_SINK
		if d.length() > 1.5 and (w.chute != null or d.length() > 12.0):
			Input.action_press("accelerate", clampf(d.length() / maxf(time_left, 0.5) / 7.0, 0.1, 1.0))
		else:
			Input.action_release("accelerate")
		await get_tree().physics_frame
		t += 1.0 / 60.0
	_release()
	return Vector2(w.global_position.x - to.x, w.global_position.z - to.z).length()


func _chute() -> void:
	# kendiliğinden açılır, zarar vermez
	var v: Vehicle = await _aloft(Vector3(500, 130, -60))
	await _tap("interact")
	var w := game.walker
	_check(is_instance_valid(w) and w.sky and w.jump_height > 100.0, "F ile atladi (%.0f m)" % (w.jump_height if is_instance_valid(w) else 0.0))
	_check(game._enter_prompt() == "", "havada binme ipucu yok")
	var fastest := 0.0
	var opened := 0.0
	var t := 0
	while w.sky and t < 2400:
		fastest = maxf(fastest, -w.velocity.y)
		if w.chute != null and opened == 0.0:
			opened = w.gap
		await get_tree().physics_frame
		t += 1
	_check(fastest > 30.0 and opened > 20.0 and opened < 60.0, "serbest dusus %.0f km/sa, parasut %.0f m'de kendiliginden acildi" % [fastest * 3.6, opened])
	_check(not w.sky and w.health > 99.0 and not w.is_down, "yara almadan indi (can %.0f, %.0f sn)" % [w.health, t / 60.0])
	_check(int(game.stats["parasut"]) == 1, "istatistik: %d atlayis" % int(game.stats["parasut"]))
	_check(not is_instance_valid(v) or v.is_destroyed, "bos helikopter dustu")

	# isabetli iniş
	v = await _aloft(_pad(1) + Vector3(-60, 110, 10))
	var m := game.economy.money
	game._exit_car(true)
	await _frames(40)
	Input.action_press("handbrake")
	await _frames(3)
	Input.action_release("handbrake")
	_check(game.walker.chute != null, "Bosluk parasutu aciyor")
	var off: float = await _glide(_pad(1))
	await _frames(10)
	_check(off < 7.0 and air.last_bonus >= 300 and game.economy.money == m + air.last_bonus, "pistin ortasina %.1f m, odul %d" % [off, air.last_bonus])
	# alçaktan atlama ödül vermez, can yakmaz
	v = await _aloft(_pad(2) + Vector3(0, 12, 0))
	game._exit_car(true)
	await _frames(400)
	_check(not game.walker.sky and air.last_bonus == 0 and game.walker.health > 60.0, "alcaktan atlama: can %.0f, odul yok" % game.walker.health)
	# suya iniş
	v = await _aloft(Vector3(City.SEA_X + 300, 90, 700))
	game._exit_car(true)
	await _frames(1500)
	_check(game.walker.swimming and not game.walker.sky and game.walker.health > 99.0, "denize inince yuzuyor")
	game.camera.yaw = 0.0


# ---------------------------------------------------------------- hava turu, ambulans

func _tour() -> void:
	var bad := []
	var space := game.get_world_3d().direct_space_state
	for i in AirTour.ROUTE.size():
		var sh := SphereShape3D.new()
		sh.radius = AirTour.RADIUS + 1.0
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sh
		q.transform.origin = AirTour.gate_at(i)
		q.collision_mask = 1
		if not space.intersect_shape(q, 1).is_empty():
			bad.append("halka %d" % (i + 1))
		if i > 0:
			sh.radius = 4.5
			q.transform.origin = AirTour.gate_at(i - 1)
			q.motion = AirTour.gate_at(i) - AirTour.gate_at(i - 1)
			if space.cast_motion(q)[0] < 0.999:
				bad.append("yol %d" % (i + 1))
	_check(bad.is_empty(), "halkalar ve aralari bos %s" % [bad])

	var v: Vehicle = await _start()
	_check(air.prompt.contains("turunu"), "tur ipucu: %s" % air.prompt)
	var m := game.economy.money
	await _tap("talk")
	var tour := air.tour
	_check(tour.active and air.job() == tour and game.sea.busy() != "" and game.saves.block_reason() != "", "tur basladi, baska is alinamiyor")
	var t := 0
	var hp := v.health
	while tour.active and t < 60 * 200:
		_fly_step(v, tour.gate_pos(), false)
		await get_tree().physics_frame
		if v.health < hp - 1.0:
			print("[fly-test]      carpma: %s, halka %d, can %.0f" % [v.global_position.round(), tour.gate + 1, v.health])
		hp = v.health
		t += 1
	_release()
	_check(tour.last_medal in ["ALTIN", "GÜMÜŞ", "BRONZ"] and game.economy.money > m and tour.best > 40.0, "tur bitti: %s, %.1f sn, +%d (can %.0f)" % [tour.last_medal, tour.best, game.economy.money - m, v.health])
	v = await _start()
	tour.start()
	await _frames(5)
	await _tap("cancel_mission")
	_check(not tour.active and air.job() == null, "tur birakilabiliyor")


func _rescue() -> void:
	var r := air.rescue
	# çağrı yerleri: düz, açık, ulaşılır
	await _aloft(Vector3(City.SEA_X + 300, 80, 500))
	var found := 0
	var highs := 0
	for k in 40:
		var p := r.pick_place()
		if p != Vector3.INF:
			found += 1
			highs += 1 if p.y > 3.0 else 0
	_check(found >= 37 and highs > 0, "cagri yeri bulunuyor (%d/40, %d'i yamacta)" % [found, highs])

	var v: Vehicle = await _start()
	var m := game.economy.money
	_check(r.call_out() and r.pending and air.target() == r.pos, "cagri geldi: %s" % r.pos.round())
	var place := r.pos
	await _frames(5)
	_check(game.hud.route_len() > 0 if game.hud.has_method("route_len") else true, "rota")
	var top := maxf(place.y + 45.0, 80.0)
	var ok: bool = await _fly_land(v, place, minf(top, 160.0), 150.0)
	_check(ok and v.global_position.distance_to(place) < AirRescue.REACH, "yaralinin yanina indi (%.1f m, can %.0f)" % [v.global_position.distance_to(place), v.health])
	await _frames(150)
	_check(r.active and is_instance_valid(v.rider) and not r.pending, "yarali bindi, hedef %s" % Helipads.PADS[r.pad][1])
	ok = await _fly_land(v, _pad(r.pad), minf(top, 160.0), 150.0)
	await _frames(20)
	_check(ok and not r.active and r.last_pay >= 900 and game.economy.money == m + r.last_pay and v.rider == null, "hasta yetisti: %d (kasa %+d, yolcu %s, indi %s)" % [r.last_pay, game.economy.money - m, v.rider, ok])
	_check(int(game.stats["hava_ambulans"]) == 1 and int(game.stats["hava_kazanc"]) == r.last_pay, "istatistik yazildi")

	# yarım bırakma
	r.call_out(Vector3(-80, 0, 500))
	_check(not r.call_out(Vector3(-80, 0, 500)), "ikinci cagri gelmiyor")
	r._board(v)
	v.take_damage(500.0)
	await _frames(5)
	_check(not r.active and v.is_destroyed, "helikopter patlayinca is biter")
	await get_tree().create_timer(4.5).timeout


# ---------------------------------------------------------------- polis, yerdeki sistemler

func _police() -> void:
	var v: Vehicle = await _aloft(Vector3(560, 95, 560))
	game.heli.enabled = true
	game.wanted.add_heat(9.0, "")
	var s := game.wanted.stars
	game.heli.cooldown = 0.0
	await _frames(10)
	_check(s >= 3 and game.heli.present(), "%d yildizda ucan oyuncuya polis helikopteri geliyor" % s)
	await _frames(900)
	_check(game.heli.pos().y > 85.0 and game.heli.sees, "oyuncunun yuksekligine cikti (%.0f m) ve goruyor" % game.heli.pos().y)
	game.roadblocks._cd = 0.0
	Input.action_press("accelerate")
	await _frames(120)
	_release()
	_check(game.roadblocks.blocks.is_empty(), "ucana barikat kurulmuyor")
	game.heli.reset()
	game.wanted.clear("")
	game.heli.enabled = false
	_check(v.health > 60.0, "can %.0f" % v.health)


func _ground() -> void:
	# garajın, dükkânın, görev vericinin yanına inmek bir şey başlatmaz
	var v: Vehicle = await _start()
	var shop: Vector3 = game.economy.shops[0].global_position
	var gar: Vector3 = game.garage.markers[0].global_position
	var giver: Vector3 = game.missions.givers[MissionManager.Type.RACE].global_position
	v.health = 70.0
	for p: Vector3 in [shop, gar, giver]:
		v.place(Transform3D(Basis(), p + Vector3(0, 3.0, 0)))
		await _frames(30)
	_check(game.player == v and not game.missions.active and v.health < 71.0, "garaj, dukkan ve gorev helikopteri saymiyor")
	game.set_waypoint(Vector2(300, 300))
	await _frames(40)
	_check(game.hud._map.route.size() == 2, "rota duz cizgi")
	game.clear_waypoint()


# ---------------------------------------------------------------- ağ, kayıt

func _net() -> void:
	var v: Vehicle = await _aloft(Vector3(City.SEA_X + 120, 50, 420))
	var b := game.online.my_state()
	var u := NetState.unpack(b)
	_check(NetState.valid(b) and u.type == "heli" and b.decode_u8(1) < Vehicle.TYPE_ORDER.size(), "ag paketinde helikopter: %s" % u.type)
	var rv := Vehicle.new()
	rv.remote = true
	rv.configure("heli")
	rv.position = v.global_position + Vector3(20, 0, 0)
	game.add_child(rv)
	rv.set_driver(game._player_look)
	for k in 200:
		rv.apply_net(u)
		await get_tree().physics_frame
	_check(rv.air != null and is_instance_valid(rv.driver) and rv.air.rotor > 0.9, "baska oyuncunun helikopteri kuruldu, pervanesi donuyor")
	rv.free()
	game._exit_car(true)
	await _frames(30)
	game.walker.open_chute()
	await _frames(5)
	u = NetState.unpack(game.online.my_state())
	_check(int(u.flags) & NetState.CHUTE != 0, "parasut agdan gidiyor")
	var rw := RemoteWalker.new()
	game.add_child(rw)
	rw.apply_net(u, 0.016)
	_check(rw.chute != null, "baska oyuncunun parasutu acildi")
	u.flags = int(u.flags) & ~NetState.CHUTE
	rw.apply_net(u, 0.016)
	_check(rw.chute == null, "parasut birakildi")
	rw.free()


func _save() -> void:
	var v: Vehicle = await _start(1)
	air.tour.best = 91.5
	var st := game.capture_state()
	game.apply_state({"aracta": true, "para": 10})
	await _frames(10)
	_check(not air.licence and air.tour.best == 0.0 and game.player.type == "sedan", "yeni oyunda hava verisi sifir")
	game.apply_state(st)
	await _frames(60)
	v = game.player
	_check(v.type == "heli" and v.global_position.distance_to(air.spot_xf(1).origin) < 0.6 and air.licence and absf(air.tour.best - 91.5) < 0.01, "pistte kayit yerinde acildi, lisans korundu")
	v = await _aloft(_pad(2) + Vector3(-150, 90, 60))
	st = game.capture_state()
	game.apply_state(st)
	await _frames(60)
	v = game.player
	_check(v.global_position.distance_to(air.spot_xf(2).origin) < 0.6 and v.health > 99.0, "ucarken kayit en yakin pistte acildi")
	_check(game.menu.stats_text().contains("Hava:"), "istatistik yazisi")
	# kendiliğinden gelenler
	await _foot(Vector3(City.SEA_X - 60.0, 0.2, Helipads.QUAY_Z))
	air.enabled = true
	game.play_time = 0.0
	await _frames(60)
	_check(is_instance_valid(air.helis[0]) and not is_instance_valid(air.helis[1]), "yakin pistte helikopter belirdi")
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
	game.daynight.hours = 10.0
	await _foot(Vector3(City.SEA_X - 8.0, 0.2, Helipads.QUAY_Z + 5.0))
	air.spawn(0)
	await _frames(30)
	await _look(-PI * 0.5 + 0.2, -0.1)
	await _shot("pist_rihtim")
	await _foot(_pad(0) + Vector3(-7.6, 0.1, 4.6))
	air.spawn(0)
	await _frames(30)
	await _look(-PI * 0.5 + 0.35, -0.12)
	await _shot("pist")
	for i in [1, 2]:
		await _foot(_pad(i) + Vector3(5.0, 0.1, 13.0), true)
		air.spawn(i)
		await _frames(40)
		await _look(0.45, -0.12)
		await _shot("pist_%d" % i)
	var v: Vehicle = await _start()
	await _frames(40)
	await _shot("kalkis")
	for c: Array in [["sehir", Vector3(1020, 62, 420), Vector3.LEFT], ["deniz", Vector3(City.SEA_X + 260, 45, 420), Vector3(0.8, 0, 0.5)], ["dag", Vector3(43.0 * 70.0, 110, 420), Vector3(0.9, 0, -0.3)]]:
		v = await _aloft(c[1], (c[2] as Vector3).normalized())
		for k in 200:
			Input.action_press("accelerate")
			await get_tree().physics_frame
		await _shot("ucus_" + String(c[0]))
		if c[0] == "sehir":
			Input.action_press("steer_right")
			await _frames(45)
			await _shot("donus")
		_release()
	v = await _aloft(Vector3(City.SEA_X + 60, 30, 60), Vector3.LEFT)
	await _look(v.rotation.y + PI * 0.62, -0.05, 1.2)
	await _shot("yandan")
	v = await _start()
	air.tour.start()
	Input.action_press("handbrake")
	await _frames(150)
	_release()
	for k in 130:
		_fly_step(v, air.tour.gate_pos(), false)
		await get_tree().physics_frame
	await _shot("tur")
	_release()
	air.tour.stop("")
	# ambulans
	v = await _aloft(Vector3(43.0 * 70.0, 110, 420))
	air.rescue.call_out()
	var p := air.rescue.pos
	v.place(Transform3D(Basis.looking_at(Vector3(1, 0, 0.35).normalized()), p + Vector3(-45, 22, -14)))
	await _frames(240)
	await _shot("yarali")
	v.place(Transform3D(Basis.looking_at(Vector3(0, 0, -1)), p + Vector3(0, HeliRig.SKID + 0.1, 0)))
	await _frames(30)
	await _look(v.rotation.y - PI * 0.5, -0.2, 1.0)
	await _shot("yarali_yakin")
	await _frames(120)
	await _shot("yarali_bindi")
	# atlayış
	v = await _aloft(Vector3(640, 130, 560))
	game._exit_car(true)
	await _frames(70)
	await _shot("serbest_dusus")
	game.walker.open_chute()
	await _frames(100)
	await _look(game.walker._heading, -0.35, 0.8)
	await _shot("parasut")
	await _look(game.walker._heading + 2.4, 0.05, 1.0)
	await _shot("parasut_on")
	await _late_scenes()


## Harita, menü ve gece (--kisa ile yalnızca bunlar).
func _late_scenes() -> void:
	var v: Vehicle = await _aloft(Vector3(900, 60, 300), Vector3.LEFT)
	game.map.open()
	await _frames(20)
	await get_tree().create_timer(0.5).timeout
	await _shot("harita")
	game.map.close()
	await _frames(5)
	game.menu.show_pause()
	await get_tree().create_timer(0.5).timeout
	await _shot("menu")
	game.menu.resume()
	v = await _start()
	game.daynight.hours = 22.5
	await _look(v.rotation.y + 0.5, -0.2, 1.2)
	await _shot("gece_pist")
	v = await _aloft(Vector3(900, 45, 420), Vector3.LEFT)
	game.daynight.hours = 22.5
	for k in 120:
		Input.action_press("accelerate")
		await get_tree().physics_frame
	await _shot("gece_ucus")
	_release()
