extends Node
## --job-test: taksi işi (yolcu çıkması, binmesi, teslim, ücret, seri, aranınca inme, görev engeli)
## ve garaj (araç koyma, dolu garaj, aranırken kapalı, çıkarma, kayıt/yükleme).
## --job-shot: ayrıca el sallayan yolcu, garaj paneli ve harita görüntüleri (pencereli).

var game: Game
var shot_mode := false
var _fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[is] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://job_shot_%s.png" % name))
	print("[is] goruntu: %s" % name)


func _teleport(car: Vehicle, pos: Vector3, dir: Vector3) -> void:
	car.global_transform = Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), pos)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.reset_physics_interpolation()


func _start(t: String, pos: Vector3, dir: Vector3) -> void:
	game.apply_state({"aracta": true, "arac_tur": t, "arac_konum": Transform3D(Basis.looking_at(dir, Vector3.UP), pos)})
	await _wait(0.6)


func _run() -> void:
	game.daynight.hours = 11.0
	await _wait(0.5)

	# --- Türkçe yönelme eki
	var cases := {"Liman": "Liman'a", "Merkez": "Merkez'e", "Eski Çarşı": "Eski Çarşı'ya", "Sanayi": "Sanayi'ye",
		"Yeşiltepe": "Yeşiltepe'ye", "Kule": "Kule'ye", "Meydan": "Meydan'a", "Deniz Feneri": "Deniz Feneri'ne",
		"Saat Kulesi": "Saat Kulesi'ne", "Gölet": "Gölet'e"}
	var bad := []
	for k: String in cases:
		if TaxiJob.dative(k) != cases[k]:
			bad.append("%s->%s" % [k, TaxiJob.dative(k)])
	_check(bad.is_empty(), "yer adlarina dogru ek geliyor %s" % str(bad))

	await _garage_tests()
	await _taxi_tests()

	print("[is] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- garaj

func _garage_tests() -> void:
	var g := game.garage
	var names := []
	for i in g.markers.size():
		names.append(g.name_of(i))
	print("[is] garajlar: ", names)
	_check(names.size() == 3 and names[0] == "Merkez garajı" and names[1] == "Liman garajı" and names[2] == "Yeşiltepe garajı", "uc garaj: Merkez, Liman, Yesiltepe")

	var spot: Array = Garage.SPOTS[0]
	var a := game.city.node_pos(spot[0])
	var b := game.city.node_pos(spot[1])
	var dir := (b - a).normalized()
	var mpos := g.markers[0].global_position
	# işarete 25 m geriden yavaşça gir
	await _start("sport", Vector3(mpos.x, 0.6, mpos.z) - dir * 25.0, dir)
	game.player.body_color = Color(0.1, 0.8, 0.2)
	var el := 0.0
	while game.in_car() and el < 20.0:
		if game.player.forward_speed < 3.0:
			Input.action_press("accelerate")
		else:
			Input.action_release("accelerate")
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
	Input.action_release("accelerate")
	_check(not game.in_car() and is_instance_valid(game.walker), "araçla garaja girince inildi")
	_check(g.slots[0][0] != null and g.slots[0][0].tur == "sport", "spor araba 1. yuvaya kondu")
	await _wait(0.4)
	# yaya garaj işaretinde: panel
	game.walker.global_position = Vector3(mpos.x, City.CURB_H + 0.3, mpos.z) + Vector3.UP * 0.2
	await _wait(0.5)
	_check(g.open == 0 and game.hud._shop.visible and game.hud._shop.text.contains("Spor araba"), "yayayken garaj paneli aciliyor")
	await _shot("garaj_panel")
	# aranırken çıkarılamaz
	game.wanted.add_heat(1.0, "")
	await _wait(0.2)
	Input.action_press("weapon_1")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("weapon_1")
	await _wait(0.2)
	_check(not game.in_car(), "aranirken garajdan arac cikmiyor")
	game.wanted.reset()
	await _wait(0.3)
	var gun_before := game.arsenal.current
	Input.action_press("weapon_1")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("weapon_1")
	await _wait(0.5)
	_check(game.in_car() and game.player.type == "sport" and game.player.body_color.is_equal_approx(Color(0.1, 0.8, 0.2)), "1'e basinca yesil spor araba cikti, icindeyiz")
	_check(g.slots[0][0] == null, "yuva bosaldi")
	_check(game.arsenal.current == gun_before, "garajda 1 tusu silah degistirmedi")

	# dolu garaj
	g.slots[0][0] = {"tur": "truck", "renk": Color(0.7, 0.1, 0.1), "can": 80.0, "polis": false, "radyo": 2}
	g.slots[0][1] = {"tur": "van", "renk": Color.WHITE, "can": 100.0, "polis": false, "radyo": 0}
	_check(not g.store(0) and game.in_car(), "dolu garaja arac konmuyor")
	# aranırken konmuyor
	g.slots[0][1] = null
	game.wanted.add_heat(1.0, "")
	await _wait(0.1)
	_check(not g.store(0) and game.in_car(), "aranirken garaja arac konmuyor")
	game.wanted.reset()
	await _wait(0.1)
	_check(g.store(0) and not game.in_car(), "bos yuvaya konuyor")

	# kayıt / yükleme
	var d := game.capture_state()
	game.apply_state({})
	await _wait(0.3)
	_check(g.used_count(0) == 0, "yeni oyunda garaj bos")
	game.apply_state(d)
	await _wait(0.3)
	_check(g.used_count(0) == 2 and g.slots[0][0].tur == "truck" and int(g.slots[0][0].radyo) == 2, "kayittan garaj icerigi geri geldi")
	# taşıma test: kamyonu çıkar
	game.walker.global_position = Vector3(mpos.x, City.CURB_H + 0.5, mpos.z)
	await _wait(0.4)
	g.take_out(0, 0)
	await _wait(0.5)
	_check(game.in_car() and game.player.type == "truck" and absf(game.player.health - 80.0) < 0.5, "kamyon hasariyla birlikte cikti")
	g.reset()


# ---------------------------------------------------------------- taksi

func _taxi_tests() -> void:
	var tx := game.taxi
	var road_z := City.BLOCK * 7.0 + City.LANE
	await _start("taxi", Vector3(City.BLOCK * 6.5, 0.6, road_z), Vector3.RIGHT)
	_check(game.player.body_color.is_equal_approx(Vehicle.TAXI_YELLOW), "taksi sari")
	var el := 0.0
	while not is_instance_valid(tx.passenger) and el < 6.0:
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
	_check(is_instance_valid(tx.passenger) and tx.passenger.hailing, "taksideyken el sallayan yolcu cikti")
	if not is_instance_valid(tx.passenger):
		return
	_check(tx.active and game.hud._objective.text.begins_with("TAKSİ"), "HUD'da taksi hedefi")
	var p := tx.passenger
	_check(tx._clear_spot(p.global_position) and not tx._clear_spot(game.missions.givers[0].global_position), "yolcu gorev isaretinin dibinde beklemiyor")
	var face := p.hail_face
	var road := p.global_position + face * 4.6
	var along := Vector3(-face.z, 0, face.x)  # seridin yonu: yolcu sagda kalir

	if shot_mode:
		_teleport(game.player, Vector3(road.x, 0.6, road.z) - along * 22.0, along)
		game.camera.yaw = atan2(-along.x, -along.z)
		await _wait(1.2)
		await _shot("yolcu")

	_teleport(game.player, Vector3(road.x, 0.6, road.z), along)
	var look := p._visual.get_look()
	var last := p.global_position
	var through := false
	el = 0.0
	while not tx.carrying and el < 8.0:
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
		if is_instance_valid(p) and not p.is_queued_for_deletion():
			last = p.global_position
			var lp := game.player.global_transform.affine_inverse() * last
			through = through or (absf(lp.x) < float(game.player.spec.wid) * 0.5 - 0.15 and absf(lp.z) < game.player.len_half())
	_check(tx.carrying, "yanasinca yolcu bindi (%.1f sn)" % el)
	if not tx.carrying:
		return
	await _passenger_ride(look, last, through, along)
	print("[is] hedef: %s, %d m, sure %.0f sn, ucret %d" % [tx.dest_name, roundi(tx._dist), tx.time_left, tx.fare()])
	_check(tx.has_target and tx._dist > 150.0, "yolcunun hedefi uzakta")
	await _wait(0.5)
	_check(game.hud.route.size() > 1, "GPS rotasi hedefe cizildi")
	# görev başlatılamaz
	game.missions._start_cd = 0.0
	game.player.global_position = game.missions.givers[0].global_position + Vector3.UP * 0.6
	await _wait(0.3)
	_check(not game.missions.active and tx.carrying, "yolcu varken gorev baslamiyor")
	# hedefe ışınla
	var money0 := game.economy.money
	_teleport(game.player, tx.target_pos + Vector3.UP * 0.6, along)
	await _wait(0.5)
	var got_off: Pedestrian = null
	for q in game.peds.peds:
		if is_instance_valid(q) and q.global_position.distance_to(game.player.global_position) < 6.0 and q._visual.get_look() == look:
			got_off = q
	_check(got_off != null, "inen, binen yolcunun kendisi")
	if got_off:
		var ol := game.player.global_transform.affine_inverse() * got_off.global_position
		_check(absf(ol.x) > float(game.player.spec.wid) * 0.5 and got_off.global_position.y > -0.3, "aracin yaninda, yerde indi (%s)" % ol.snapped(Vector3.ONE * 0.1))
	_check(game.player.rider == null, "koltuk bosaldi")
	if shot_mode:
		game.camera.yaw = game.player.global_rotation.y + 0.9
		game.camera._mouse_idle = 0.0
		await _wait(0.4)
		await _shot("yolcu_indi")
	_check(not tx.carrying and game.economy.money > money0 and int(game.stats.taksi) == 1, "hedefte yolcu indi, para alindi (+%d)" % (game.economy.money - money0))
	_check(tx.streak == 1, "seri 1")

	# kenar yollarda bile yolcu şehrin içinde, kaldırımda doğar
	var outside := 0
	var edge := City.GRID * City.BLOCK
	for k in 300:
		tx.passenger = null
		tx._spawn_passenger(Vector3(edge * 0.5 if k % 2 == 0 else 20.0, 0, 20.0 if k % 3 == 0 else edge - 20.0))
		if is_instance_valid(tx.passenger):
			var pp := tx.passenger.global_position
			if pp.x < 0.0 or pp.z < 0.0 or pp.x > edge or pp.z > edge:
				outside += 1
			tx.passenger.queue_free()
	tx.passenger = null
	tx._spawn_cd = 0.0
	_check(outside == 0, "taksi yolcusu hep sehrin icinde doguyor (300 deneme, disarida %d)" % outside)

	# yol iki yönlü: yolcu sağda da solda da olsa kendi tarafındaki kapıdan biner, arabanın içinden geçmez
	await _side_doors()

	# ikinci yolcu: aranınca iner
	game.traffic.set_physics_process(false)  # ışınlanan taksiye arkadan gelen çarpmasın
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.traffic.cars.clear()
	game.wanted._spawn_timer = INF  # devriye de çarpabilir
	for c in game.wanted.police:
		if is_instance_valid(c):
			c.queue_free()
	game.wanted.police.clear()
	game.wanted.reset()
	el = 0.0
	while not is_instance_valid(tx.passenger) and el < 8.0:
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
	if is_instance_valid(tx.passenger):
		p = tx.passenger
		road = p.global_position + p.hail_face * 4.6
		along = Vector3(-p.hail_face.z, 0, p.hail_face.x)  # seridin yonu (ters serit karsidan gelene carptirir)
		_teleport(game.player, Vector3(road.x, 0.6, road.z), along)
		Input.action_press("handbrake")
		el = 0.0
		while not tx.carrying and el < 8.0:
			await get_tree().physics_frame
			el += get_physics_process_delta_time()
		Input.action_release("handbrake")
		_check(tx.carrying, "ikinci yolcu bindi")
		game.wanted.add_heat(1.0, "")
		await _wait(0.3)
		_check(not tx.carrying and tx.streak == 0 and int(game.stats.taksi) == 1, "aranmaya baslayinca yolcu indi, seri sifirlandi")
		game.wanted.reset()
	else:
		_check(false, "ikinci yolcu cikti")

	game.traffic.set_physics_process(true)

	# taksiden başka araca geçince iş kapanır
	await _start("sedan", Vector3(City.BLOCK * 6.5, 0.6, road_z), Vector3.RIGHT)
	await _wait(0.5)
	_check(not tx.active and not is_instance_valid(tx.passenger), "sedanda taksi isi kapali")

	if shot_mode:
		game.map.open()
		await _wait(0.6)
		await _shot("harita")
		game.map.close()


## Binen yolcu: aynı görünüm, yolcu koltuğunda, aracın içinde; sürerken koltukta kalır.
func _passenger_ride(look: Dictionary, last: Vector3, through: bool, along: Vector3) -> void:
	var car := game.player
	var door := car.global_transform.affine_inverse() * last
	_check(door.x > 0.0, "yolcu sag (kaldirim) kapisindan bindi (x %.1f)" % door.x)
	_check(not through, "arabanin icinden gecmedi")
	_check(is_instance_valid(car.rider) == car.see_through, "yolcu koltukta (cami opak modellerde iceride kimse gosterilmez)")
	if not car.see_through:
		_teleport(car, car.global_position + Vector3.UP * 0.2, along)
		await _wait(0.2)
		return
	_check(car.rider.get_look() == look, "binen, kaldirimdaki yolcunun kendisi")
	var seat := car.global_transform.affine_inverse() * car.rider.global_position
	_check(seat.x > 0.15 and seat.x < float(car.spec.wid) * 0.5 - 0.15 and absf(seat.z) < car.len_half() - 0.6, "sag on koltukta (%s)" % seat.snapped(Vector3.ONE * 0.01))
	var apart := car.rider.global_position.distance_to(car.driver.global_position)
	_check(apart > 0.5, "surucuyle ic ice degil (%.2f m)" % apart)
	if shot_mode:
		for a: Array in [["yolcu_on", PI - 0.45], ["yolcu_yan", -PI * 0.5 - 0.35]]:
			for k in 40:
				game.camera.yaw = car.global_rotation.y + float(a[1])
				game.camera._pitch = -0.08
				game.camera._mouse_idle = 0.0
				await get_tree().process_frame
			await _shot(a[0])
	# sür, dön, frenle: koltuktan kaymaz
	var worst := 0.0
	for k in 180:
		Input.action_press("accelerate", 0.7)
		if k > 60:
			Input.action_press("steer_left" if k % 60 < 30 else "steer_right", 0.4)
		await get_tree().physics_frame
		if not is_instance_valid(car.rider):
			worst = 99.0
			break
		worst = maxf(worst, (car.global_transform.affine_inverse() * car.rider.global_position).distance_to(seat))
		if k % 30 == 29:
			Input.action_release("steer_left")
			Input.action_release("steer_right")
	for act in ["accelerate", "steer_left", "steer_right"]:
		Input.action_release(act)
	_check(worst < 0.15, "surerken koltukta kaliyor (kayma %.2f m)" % worst)
	_teleport(car, car.global_position + Vector3.UP * 0.2, along)
	await _wait(0.2)


func _side_doors() -> void:
	var tx := game.taxi
	for side: float in [1.0, -1.0]:
		if is_instance_valid(tx.passenger):
			tx.passenger.queue_free()
		tx.passenger = null
		tx._spawn_cd = INF
		var at := Vector3(City.BLOCK * 6.5, 0.6, City.BLOCK * 7.0 + City.LANE)
		_teleport(game.player, at, Vector3.RIGHT)
		await _wait(0.3)
		var car := game.player
		var pas := game.peds.make_passenger(car.global_transform * Vector3(side * 4.0, -0.3, 2.5))
		pas.hailing = true
		tx.passenger = pas
		var last := Vector3.ZERO
		var t := 0.0
		while not tx.carrying and t < 6.0:
			await get_tree().physics_frame
			t += 1.0 / 60.0
			if is_instance_valid(pas) and not pas.is_queued_for_deletion():
				last = car.global_transform.affine_inverse() * pas.global_position
		_check(tx.carrying and last.x * side > 0.0, "%s taraftaki yolcu kendi tarafindan bindi (x %.1f, %.1f sn)" % ["sag" if side > 0.0 else "sol", last.x, t])
		tx._finish(false)
		await _wait(0.1)
	tx._spawn_cd = 0.0
