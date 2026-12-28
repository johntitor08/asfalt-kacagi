extends Node
## --moto-test: motosiklet. Model ve sürücü, hızlanma, virajda yatma ve dik kalma, rampa, tek teker (kalkma, inme,
## geriye devrilme), makas puanı ve çarpanı, duvara çarpınca düşme ve yeniden binme, hafif çarpışmada düşmeme,
## trafikteki motosikletlinin düşmesi, patlak lastik, park yerleri, ağ durumu, kayıt ve garaj.
## --moto-shot: ayrıca park hâli, sürüş, viraj, tek teker, düşme ve gece görüntüleri.

var game: Game
var shot_mode := false
var _fails := 0
var _road_z := City.BLOCK * 7.0 + City.LANE


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[moto-test] %s %s" % ["OK  " if ok else "HATA", what])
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
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://moto_shot_%s.png" % n))
	print("[moto-test] goruntu: %s" % n)


func _release() -> void:
	for a in ["accelerate", "brake", "steer_left", "steer_right", "handbrake", "sprint"]:
		Input.action_release(a)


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


func _start(x: float, t := "moto") -> Vehicle:
	_release()
	game.apply_state({"aracta": true, "arac_tur": t, "arac_renk": Color(0.95, 0.35, 0.05), "para": 1000,
		"arac_konum": Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(x, 0.4, _road_z))})
	await _frames(30)
	_clear_traffic()
	return game.player


func _block_car(pos: Vector3, dir: Vector3, t := "sedan") -> Vehicle:
	var v := Vehicle.new()
	v.configure(t)
	v.transform = Transform3D(Basis.looking_at(dir), pos)
	v.controls_enabled = false
	game.add_child(v)
	v.reset_physics_interpolation()
	return v


func _speed_up(car: Vehicle, v: float) -> void:
	car.linear_velocity = -car.global_basis.z * v


func _run() -> void:
	game.menu.set_process_unhandled_input(false)
	game.arsenal.set_physics_process(false)  # pencereye düşen gerçek fare tıklamaları ateş etmesin
	game.arsenal.set_process(false)
	game.daynight.hours = 13.0
	game.peds.set_physics_process(false)

	# --- model ve sürücü
	var car: Vehicle = await _start(40.0)
	_check(car.type == "moto" and car.moto != null and is_instance_valid(car.driver), "motosiklet kuruldu, surucu selede")
	var sit := car.driver.global_position.y
	_check(car.driver.ride and car.driver.leg_l.visible and car.driver.is_rigged() and sit > -0.35 and sit < 0.6, "surucu binis pozunda (ayak hizasi %.2f m)" % sit)
	var lo := INF
	for mi: MeshInstance3D in [car.moto._spin_f.get_child(0), car.moto._spin_r.get_child(0)]:
		var ab := mi.global_transform * mi.get_aabb()
		lo = minf(lo, ab.position.y)
		_check(absf(ab.position.y) < 0.06, "teker yere basiyor (%.3f m)" % ab.position.y)
	_check(game.hud._health_lbl.text == "MOTOSİKLET", "HUD'da MOTOSİKLET")

	# --- hızlanma, dik durma
	Input.action_press("accelerate")
	var t := 0.0
	var t100 := -1.0
	var min_up := 1.0
	while t < 7.0:
		await get_tree().physics_frame
		Input.action_press("accelerate")
		t += 1.0 / 60.0
		min_up = minf(min_up, car.global_basis.y.y)
		if t100 < 0.0 and car.forward_speed * 3.6 >= 100.0:
			t100 = t
	var top := car.forward_speed * 3.6
	_check(t100 > 1.5 and t100 < 4.0, "0-100: %.1f sn" % t100)
	_check(top > 150.0 and top < 215.0, "7 sn sonra %d km/sa" % roundi(top))
	_check(min_up > 0.97 and absf(car.global_position.z - _road_z) < 1.5, "duz yolda dik ve seritte (dik %.3f, sapma %.2f m)" % [min_up, car.global_position.z - _road_z])
	if shot_mode:
		await _shot("surus")
	Input.action_release("accelerate")
	Input.action_press("brake")
	var x0 := car.global_position.x
	for k in 400:
		await get_tree().physics_frame
		if car.forward_speed < 1.0:
			break
	_release()
	_check(car.global_position.x - x0 < 130.0 and is_instance_valid(game.player), "durma mesafesi %d m, surucu dusmedi" % roundi(car.global_position.x - x0))

	# --- virajda yatma: sağa dönerken sağa yatar, gövde devrilmez
	for side: String in ["steer_right", "steer_left"]:
		car = await _start(40.0)
		_speed_up(car, 15.0)
		Input.action_press("accelerate", 0.5)
		Input.action_press(side)
		var lean := 0.0
		min_up = 1.0
		var y0 := car.global_rotation.y
		for k in 36:
			await get_tree().physics_frame
			min_up = minf(min_up, car.global_basis.y.y)
		lean = car.moto.lean
		var turned := wrapf(car.global_rotation.y - y0, -PI, PI)
		_release()
		var s := -1.0 if side == "steer_right" else 1.0
		_check(lean * s > 0.3 and turned * s > 0.25 and min_up > 0.95, "%s: %.0f derece yatti, %.0f derece dondu, govde dik %.2f" % [side, rad_to_deg(lean), rad_to_deg(turned), min_up])

	# --- tek teker: kalkar, bırakınca iner
	car = await _start(40.0)
	_speed_up(car, 14.0)
	Input.action_press("accelerate", 0.6)
	Input.action_press("sprint")
	var peak := 0.0
	for k in 240:
		await get_tree().physics_frame
		peak = maxf(peak, car.wheelie)
		if car.wheelie > 0.6 or k > 155:
			Input.action_release("sprint")
		elif car.wheelie < 0.45 and car._wheelie_v < 0.3 and k < 170:
			Input.action_press("sprint")
		if k == 150:
			_check(car.wheelie > MotoTricks.WHEELIE_MIN and game.tricks.points > 200.0 and game.hud._drift.text.begins_with("TEK TEKER"), "tek teker suruyor: %.0f derece, %s" % [rad_to_deg(car.wheelie), game.hud._drift.text])
			_check(car.moto._front.global_position.y > 0.6, "on teker havada (%.2f m)" % car.moto._front.global_position.y)
			if shot_mode:
				game.camera.yaw = car.global_rotation.y + 1.3
				game.camera._mouse_idle = 0.0
				await _frames(2)
				await _shot("tek_teker")
	Input.action_release("sprint")
	_check(car.wheelie == 0.0 and game.player == car, "birakinca on teker indi (en cok %.0f derece)" % rad_to_deg(peak))
	var money := game.economy.money
	for k in 240:
		await get_tree().physics_frame
	_check(game.tricks.last_bank >= MotoTricks.MIN_BANK and game.economy.money == money + game.tricks.last_bank / MotoTricks.BANK_RATE, "puan paraya cevrildi (%d puan)" % game.tricks.last_bank)
	_check(float(game.stats["moto_teker"]) > 1.5 and int(game.stats["moto_rekor"]) == game.tricks.last_bank, "rekorlar yazildi (%.1f sn)" % float(game.stats["moto_teker"]))

	# --- sürekli basılı: geriye devrilir
	car = await _start(40.0)
	_speed_up(car, 12.0)
	Input.action_press("accelerate", 0.5)
	Input.action_press("sprint")
	t = 0.0
	while t < 5.0 and game.player != null:
		await get_tree().physics_frame
		t += 1.0 / 60.0
	_release()
	_check(game.player == null and is_instance_valid(game.walker) and game.walker.is_down, "basili tutunca %.1f sn'de geriye devrildi" % t)
	_check(t > 0.8 and t < 4.0 and game.tricks.last_lost, "devrilince puan gitti")

	# --- makas
	car = await _start(40.0)
	for k in 3:
		_block_car(Vector3(90.0 + k * 22.0, 0.9, _road_z + 2.3), Vector3.RIGHT)
	_block_car(Vector3(178.0, 0.9, _road_z + 4.6), Vector3.RIGHT)  # uzak: sayılmaz
	await _frames(20)
	_speed_up(car, 24.0)
	Input.action_press("accelerate", 0.4)
	for k in 340:
		await get_tree().physics_frame
		if car.global_position.x > 190.0:
			break
	_release()
	var want := MotoTricks.PASS_POINTS * (1 + 2 + 3)
	_check(game.tricks.passes == 3 and int(game.tricks.points) == want and game.tricks.mult == 4, "3 makas: %d puan, x%d (uzaktaki sayilmadi)" % [int(game.tricks.points), game.tricks.mult])
	_check(int(game.stats["moto_makas"]) == 3, "makas istatistigi")

	# --- yavaş geçiş sayılmaz
	car = await _start(40.0)
	_block_car(Vector3(70.0, 0.9, _road_z + 2.3), Vector3.RIGHT)
	await _frames(20)
	for k in 300:
		_speed_up(car, 10.0)
		await get_tree().physics_frame
		if car.global_position.x > 80.0:
			break
	_check(game.tricks.passes == 0, "yavas gecis makas degil")

	# --- sert çarpma: düşme, can, puan
	car = await _start(40.0)
	game.tricks.points = 900.0
	var wall := _block_car(Vector3(78.0, 1.3, _road_z), Vector3(0, 0, 1), "truck")
	await _frames(20)
	_speed_up(car, 20.0)
	for k in 150:
		await get_tree().physics_frame
		if game.player == null:
			break
	_check(game.player == null and is_instance_valid(game.walker) and game.walker.is_down, "72 km/sa ile kamyona carpinca dustu")
	var w := game.walker
	var hp := w.health if is_instance_valid(w) else 0.0
	_check(hp > 25.0 and hp < 90.0 and int(game.stats["moto_dusme"]) == 1 and game.tricks.points == 0.0, "can %d, puan gitti" % roundi(hp))
	await _wait(0.5)
	_check(car.moto.fallen and absf(car.moto.lean) > 1.0 and car.driver == null and game.abandoned.has(car), "motosiklet yerde yatiyor (%.0f derece)" % rad_to_deg(car.moto.lean))
	if shot_mode:
		await _shot("dusme")
	await _wait(3.2)
	_check(not w.is_down and w.global_position.y > -0.2 and w.global_position.y < 1.0 and game.game_state == "play", "oyuncu ayaga kalkti (y=%.2f)" % w.global_position.y)
	wall.queue_free()
	w.global_position = car.global_position + Vector3(0, -0.6, 1.3)
	await _frames(5)
	_check(game._enter_prompt() == "F: Motosiklete bin", "ipucu: %s" % game._enter_prompt())
	_check(game._try_enter() and game.player == car, "yeniden bindi")
	await _wait(0.6)
	_check(not car.moto.fallen and absf(car.moto.lean) < 0.1 and is_instance_valid(car.driver), "motosiklet dogruldu")

	# --- hafif çarpma düşürmez
	car = await _start(40.0)
	var soft := _block_car(Vector3(60.0, 0.9, _road_z), Vector3(0, 0, 1))
	await _frames(20)
	_speed_up(car, 5.0)
	await _wait(3.0)
	_check(game.player == car and soft.global_position.distance_to(car.global_position) < 8.0, "18 km/sa carpma dusurmedi")

	# --- rampadan atlama: iner, sürücü düşmez
	var r: Transform3D = game.stunts.ramps[0]
	var rf := -r.basis.z
	car = await _start(40.0)
	car.place(Transform3D(Basis.looking_at(rf), r.origin - rf * 14.0 + Vector3.UP * 0.8))
	await _frames(20)
	_speed_up(car, 20.0)
	Input.action_press("accelerate")
	var air := 0
	min_up = 1.0
	for k in 260:
		await get_tree().physics_frame
		if not is_instance_valid(game.player):
			break
		if car.grounded_wheels == 0:
			air += 1
		min_up = minf(min_up, absf(car.global_basis.y.y))
	_release()
	_check(air > 20 and game.player == car and min_up > 0.6, "rampadan %.1f sn uctu, dusmedi (dik %.2f)" % [air / 60.0, min_up])

	# --- patlak lastik: iki ışın bir teker
	car = await _start(40.0)
	_check(car.puncture(1) == 3 and car.flat_mask == 3 and car.puncture(8) == 12, "lastik tekerce patliyor")

	# --- trafikteki motosikletli
	car = await _start(40.0, "sedan")
	var info := {"from": Vector2i(1, 7), "to": Vector2i(2, 7), "pos": Vector3(95.0, 0.0, _road_z), "dir": Vector3.RIGHT}
	var ai_bike: Vehicle = null
	for k in 400:
		var c := game._spawn_ai_car(info, false)
		if c.type == "moto":
			ai_bike = c
			break
		c.free()
	_check(ai_bike != null and is_instance_valid(ai_bike.driver), "trafikte motosiklet var")
	game.traffic.cars.append(ai_bike)
	await _wait(2.5)
	_check(ai_bike.forward_speed > 4.0 and absf(ai_bike.global_position.z - _road_z) < 1.2, "yapay zeka motosikleti seritte suruyor (%d km/sa)" % roundi(ai_bike.forward_speed * 3.6))
	if shot_mode:
		game.player.global_position = ai_bike.global_position + Vector3(-4.5, 0.1, 3.0)
		await _frames(3)
		await _shot("trafik")
	var n := game.peds.peds.size()
	car.place(Transform3D(Basis.looking_at(Vector3.RIGHT), ai_bike.global_position - Vector3(8.0, -0.1, 0)))
	await get_tree().physics_frame
	_speed_up(car, 26.0)
	for k in 90:
		await get_tree().physics_frame
		if ai_bike.ai == null:
			break
	_check(ai_bike.ai == null and ai_bike.moto.fallen and game.peds.peds.size() == n + 1 and game.peds.peds[-1].is_down, "arkadan vurunca motosikletli dustu")
	_check(game.abandoned.has(ai_bike) and not game.traffic.cars.has(ai_bike), "motosikleti yolda kaldi, binilebilir")
	game.wanted.reset()

	# --- park yerleri
	game.moto_park.enabled = true
	for i in MotoPark.SPOTS.size():
		var xf := game.moto_park.spot_xf(i)
		var q := PhysicsShapeQueryParameters3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.9, 0.8, 2.2)
		q.shape = box
		q.transform = xf
		q.collision_mask = 1
		_check(game.get_world_3d().direct_space_state.intersect_shape(q).is_empty(), "park yeri %d bos (%s)" % [i, game.city.district_name(game.city.district_at(xf.origin))])
	game.apply_state({})
	_clear_traffic()
	await _wait(1.2)
	var pb: Vehicle = game.moto_park.bikes[0]
	_check(is_instance_valid(pb) and pb.moto != null and pb.driver == null and pb.global_position.distance_to(game.player.global_position) < 30.0, "yeni oyunda yakinda park halinde motosiklet var")
	_check(game.moto_park.blips().size() >= 1 and absf(pb.moto.lean - MotoRig.PARK_LEAN) < 0.05, "haritada gorunuyor, yan ayakta")
	if shot_mode:
		game.camera.yaw += 0.5
		await _shot("park")
	game._exit_car(true)
	game.walker.global_position = pb.global_position + pb.global_basis.x * -1.3 - Vector3.UP * 0.6
	await _frames(3)
	_check(game._try_enter() and game.player == pb, "park halindeki motosiklete binildi")
	await _wait(0.8)
	_check(game.moto_park.bikes[0] == null and game.moto_park._cd[0] > 200.0 and is_instance_valid(pb), "yeri bosaldi, yenisi sonra gelecek")
	game.moto_park.enabled = false

	# --- kayıt, ağ durumu
	var d := game.capture_state()
	game.apply_state({})
	await _frames(10)
	game.apply_state(d)
	await _frames(10)
	_check(game.player.type == "moto" and game.player.body_color.is_equal_approx(MotoPark.SPOTS[0][3]), "kayittan motosiklet geri geldi")
	game.player.wheelie = 0.5
	var b := game.online.my_state()
	var u := NetState.unpack(b)
	_check(NetState.valid(b) and b.decode_u8(1) < 7 and u.type == "moto" and int(u.flags) & NetState.WHEELIE != 0, "ag paketinde motosiklet; eski sunucu da kabul eder")
	var rv := Vehicle.new()
	rv.remote = true
	rv.configure("moto")
	rv.position = Vector3(60.0, 0.75, _road_z)
	game.add_child(rv)
	rv.set_driver(game._player_look)
	for k in 40:
		rv.apply_net(u)
		await get_tree().physics_frame
	_check(rv.wheelie > 0.5 and is_instance_valid(rv.driver), "baska oyuncunun motosikleti on tekeri kaldiriyor")
	rv.free()

	if shot_mode:
		await _scenes()
	_release()
	print("[moto-test] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _scenes() -> void:
	var car: Vehicle = await _start(40.0)
	game.camera.yaw = -PI * 0.5 + 2.2
	game.camera._pitch = -0.12
	game.camera._mouse_idle = 0.0
	await _wait(0.6)
	await _shot("onden")
	_speed_up(car, 17.0)
	Input.action_press("accelerate", 0.5)
	Input.action_press("steer_right")
	await _frames(30)
	await _shot("viraj")
	_release()
	car = await _start(40.0)
	game.daynight.hours = 22.0
	game.camera.yaw = car.global_rotation.y + 0.6
	game.camera._mouse_idle = 0.0
	await _wait(1.0)
	await _shot("gece")
