extends Node
## --stunt-test: atlama rampaları (yerleşim, şeritlerin açık kalması, yarış rotalarının rampasız olması,
## atlayış, ödül, tekrar, yavaş giriş, hepsinin bonusu, ağır çekim, kayıt), drift puanı (puan, çarpan,
## paraya çevirme, çarpınca kaybetme, yavaş ve düz gidişin sayılmaması, gerçek el freni drifti) ve
## kapkaç olayı (başlama, kaçış, yaya yakalama, çanta, iade, saklama, ateşle durdurma, kaçma, engeller).
## --stunt-shot: ayrıca havadaki araç, drift yazısı ve kapkaç görüntüleri (pencereli).

var game: Game
var shot_mode := false
var _fails := 0
var _part := ""   # boş: hepsi


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[akro] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://stunt_shot_%s.png" % name))
	print("[akro] goruntu: %s" % name)


func _press(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
	await get_tree().physics_frame


func _base() -> Dictionary:
	return {"para": game.economy.money, "saat": game.daynight.hours, "istatistik": game.stats.duplicate(true),
		"rampa": game.stunts.get_state()}


func _in_car(t: String, xf: Transform3D) -> void:
	var d := _base()
	d["aracta"] = true
	d["arac_tur"] = t
	d["arac_konum"] = xf
	game.apply_state(d)
	await _wait(0.5)


func _on_foot(pos: Vector3) -> void:
	var d := _base()
	d["aracta"] = false
	d["yaya_konum"] = pos
	game.apply_state(d)
	await _wait(0.5)


func _clear_traffic(p: Vector3, r: float) -> void:
	for c in game.traffic.cars:
		if is_instance_valid(c) and c.global_position.distance_to(p) < r:
			c.queue_free()


func _run() -> void:
	game.daynight.hours = 12.0
	game.snatch.wait = 9999.0
	game.cash_van.wait_hours = 99.0
	await _wait(0.5)
	# --akro-parca=ad: yalnızca o parça (parçalar birbirinden bağımsız, aynı anda çalıştırılabilir)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--akro-parca="):
			_part = a.get_slice("=", 1)
	var spot := game.city.node_pos(Vector2i(2, 3)) + Vector3(9.0, City.CURB_H + 0.2, 9.0)
	if _part in ["", "rampa"]:
		await _ramp_tests()
		await _drift_tests()
	if _part in ["", "kapkac"]:
		await _snatch_tests()
	if _part in ["", "kapkac"]:
		await _snatch_empty_street(spot)
	if _part in ["", "ates"]:
		await _snatch_real(spot)
	if _part in ["", "dinc"]:
		await _snatch_foot(spot, "kosarak", 100.0)
	if _part in ["", "yorgun"]:
		await _snatch_foot(spot, "yorgun kosarak", 5.0)
	Engine.time_scale = 1.0
	print("[akro] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- rampalar

func _ramp_tests() -> void:
	var st := game.stunts
	var city := game.city
	_check(st.ramps.size() == StuntJumps.COUNT, "%d rampa yerlesti" % st.ramps.size())
	var per := {}
	var on_road := true
	var markers_ok := true
	var lanes_ok := StuntJumps.RAMP_W * 0.5 < City.LANE - 1.05
	for i in st.ramps.size():
		var xf: Transform3D = st.ramps[i]
		var dist := city.district_at(xf.origin - xf.basis.z * 20.0)
		per[dist] = int(per.get(dist, 0)) + 1
		var proj := city.road_projection(xf.origin)
		on_road = on_road and Vector2(proj.x - xf.origin.x, proj.z - xf.origin.z).length() < 0.2
		var seg: Array = st.segments[i]
		var a: Vector2i = seg[0]
		var b: Vector2i = seg[1]
		on_road = on_road and city.is_valid_node(b + (b - a))
		for m in st._marker_points():
			if StuntJumps._seg_dist(m, city.node_pos(a), city.node_pos(b + (b - a))) < 30.0:
				markers_ok = false
	_check(per.size() == 5 and per.values().all(func(v: int) -> bool: return v == 2), "her mahallede 2 rampa %s" % str(per))
	_check(on_road, "rampalar yol ortasinda, onlerinde duz devam eden yol var")
	_check(markers_ok, "rampalar gorev/dukkan isaretlerinden uzak")
	_check(lanes_ok, "trafik seritleri rampaya degmiyor (rampa yarisi %.1f m, serit %.1f m)" % [StuntJumps.RAMP_W * 0.5, City.LANE])
	var clean := true
	for k in 40:
		var from := Vector2i(randi_range(1, City.GRID - 1), randi_range(1, City.GRID - 1))
		var to: Vector2i = city.neighbors(from)[0]
		var r: Array[Vector2i] = game.race._make_route(from, to)
		for j in range(1, r.size()):
			if st.blocks(r[j - 1], r[j]):
				clean = false
	_check(clean, "sokak yarisi rotalari rampali yollardan gecmiyor")
	_check(st.blips().size() == StuntJumps.COUNT, "haritada 10 turuncu kare")

	# atlayış
	game.economy.money = 0
	var i0 := 0
	var r0: Transform3D = st.ramps[i0]
	var fwd := -r0.basis.z
	await _in_car("sport", Transform3D(r0.basis, r0.origin - fwd * 22.0 + Vector3.UP * 0.7))
	_clear_traffic(r0.origin, 120.0)
	var res := await _jump(r0, 31.0, true)
	_check(res.result == "yeni" and st.done.has(i0) and game.economy.money == StuntJumps.REWARD, "rampadan atlayis sayildi: %.0f m, +%d (%s)" % [st.last_dist, game.economy.money, res.result])
	_check(res.slow, "havadayken zaman yavasladi")
	_check(is_equal_approx(Engine.time_scale, 1.0), "inince zaman normale dondu")
	_check(st.blips().size() == StuntJumps.COUNT - 1 and float(game.stats.get("rampa_rekor", 0.0)) >= StuntJumps.MIN_DIST, "rekor yazildi, rampa haritadan kalkti")
	# tekrar
	await _in_car("sport", Transform3D(r0.basis, r0.origin - fwd * 22.0 + Vector3.UP * 0.7))
	_clear_traffic(r0.origin, 120.0)
	var m1 := game.economy.money
	res = await _jump(r0, 31.0, false)
	_check(res.result == "tekrar" and game.economy.money == m1, "ayni rampa ikinci kez odul vermiyor (%s, %.0f m)" % [res.result, st.last_dist])
	# yavaş giriş
	await _in_car("sport", Transform3D(r0.basis, r0.origin - fwd * 12.0 + Vector3.UP * 0.7))
	st.last_result = ""
	game.player.linear_velocity = fwd * 8.0
	await _wait(3.0)
	_check(st.last_result == "" and st.state == "ground", "yavas giriste atlayis sayilmiyor")
	# kayıt
	var state := game.capture_state()
	st.done.clear()
	game.apply_state(state)
	await _wait(0.3)
	_check(st.done == [i0] and st.best >= StuntJumps.MIN_DIST, "kayit yukleyince tamamlanan rampa ve rekor geri geldi")
	# son rampa: büyük ödül
	var last := st.ramps.size() - 1
	st.done.clear()
	for k in last:
		st.done.append(k)
	var rl: Transform3D = st.ramps[last]
	var fl := -rl.basis.z
	game.economy.money = 0
	await _in_car("sport", Transform3D(rl.basis, rl.origin - fl * 22.0 + Vector3.UP * 0.7))
	_clear_traffic(rl.origin, 120.0)
	res = await _jump(rl, 31.0, false)
	_check(res.result == "yeni" and game.economy.money == StuntJumps.REWARD + StuntJumps.ALL_BONUS, "son rampa: butun rampalar bonusu (+%d)" % game.economy.money)
	st.set_state({"done": [i0], "best": st.best})


## Rampaya speed (m/s) hızla girer; sonucu döndürür.
func _jump(r: Transform3D, speed: float, shoot: bool) -> Dictionary:
	var st := game.stunts
	st.last_result = ""
	var fwd := -r.basis.z
	game.player.linear_velocity = fwd * speed
	Input.action_press("accelerate")
	var slow := false
	var shot := false
	var el := 0.0
	while st.last_result == "" and el < 9.0:
		await get_tree().physics_frame
		el += 1.0 / 60.0
		slow = slow or Engine.time_scale < 0.9
		if shoot and shot_mode and not shot and st.state == "air" and st._air > 0.55:
			shot = true
			var car := game.player
			var cam := Camera3D.new()
			add_child(cam)
			cam.look_at_from_position(r.origin + r.basis.x * 6.0 - r.basis.z * 40.0 + Vector3.UP * 1.4, car.global_position + r.basis.z * 6.0, Vector3.UP)
			cam.current = true
			await _shot("rampa_havada")
			game.camera._cam.current = true
			cam.queue_free()
	Input.action_release("accelerate")
	return {"result": st.last_result, "slow": slow}


# ---------------------------------------------------------------- drift

func _drift_tests() -> void:
	var dr := game.drift
	var city := game.city
	var a := city.node_pos(Vector2i(9, 10))
	var dir := Vector3(1, 0, 0)
	var start := a + dir * 15.0 + Vector3(0, 0.7, City.LANE)
	await _in_car("sport", Transform3D(Basis.looking_at(dir, Vector3.UP), start))
	_clear_traffic(start, 150.0)
	game.economy.money = 0
	# düz gidiş ve yavaş kayma sayılmaz
	await _force(dir, 0.0, 18.0, 1.0)
	_check(dr.points == 0.0, "duz gidiste drift puani yok")
	await _force(dir, 40.0, 5.0, 1.0)
	_check(dr.points == 0.0, "yavas kaymada drift puani yok")
	# 3.5 sn kayma: çarpan artar, sonra paraya çevrilir
	await _in_car("sport", Transform3D(Basis.looking_at(dir, Vector3.UP), start))
	await _force(dir, 35.0, 15.0, 3.5)
	_check(dr.mult >= 2 and dr.points > 600.0, "kaydikca puan birikiyor, carpan x%d (%d puan)" % [dr.mult, int(dr.points)])
	_check(game.hud._drift.text.begins_with("DRIFT"), "ekranda drift yazisi: %s" % game.hud._drift.text)
	if shot_mode:
		await _shot("drift")
	var p := int(dr.points)
	game.player.linear_velocity = Vector3.ZERO
	await _wait(Drift.GRACE + 0.4)
	var want := floori(p / float(Drift.BANK_RATE))
	_check(dr.points == 0.0 and absi(game.economy.money - want) <= 2 and int(game.stats.get("drift_rekor", 0)) >= p - 50, "kayma bitince puan paraya dondu: %d puan -> $%d" % [dr.last_bank, game.economy.money])
	# çarpınca kaybolur
	var m0 := game.economy.money
	await _in_car("sport", Transform3D(Basis.looking_at(dir, Vector3.UP), start))
	await _force(dir, 35.0, 15.0, 1.5)
	var had := dr.points
	game.player.linear_velocity = Vector3.ZERO
	game.player.crashed.emit(null, 9.0)
	_check(had > 0.0 and dr.points == 0.0 and dr.last_lost, "carpinca drift puani gitti (%d)" % int(had))
	await _wait(Drift.GRACE + 0.3)
	_check(game.economy.money == m0, "kaybedilen puan para vermedi")
	# gerçek el freni drifti
	await _in_car("sport", Transform3D(Basis.looking_at(dir, Vector3.UP), start))
	game.player.linear_velocity = dir * 20.0
	Input.action_press("accelerate")
	await _wait(0.6)
	Input.action_press("steer_left")
	Input.action_press("handbrake")
	var got := false
	for k in 90:
		await get_tree().physics_frame
		got = got or dr.drifting
	Input.action_release("handbrake")
	Input.action_release("steer_left")
	Input.action_release("accelerate")
	_check(got, "el freniyle donunce drift sayiliyor (%.0f derece)" % dr.angle)
	dr.reset()


## Aracı bir süre zorla yana kaydırır: burun dir yönünde, hız deg derece sapık.
func _force(dir: Vector3, deg: float, speed: float, secs: float) -> void:
	var car := game.player
	var v := dir * speed
	var nose := Basis.looking_at(dir.rotated(Vector3.UP, deg_to_rad(deg)), Vector3.UP)
	var el := 0.0
	while el < secs:
		car.global_transform.basis = nose
		car.linear_velocity = Vector3(v.x, car.linear_velocity.y, v.z)
		car.angular_velocity = Vector3.ZERO
		await get_tree().physics_frame
		el += 1.0 / 60.0


# ---------------------------------------------------------------- kapkaç

func _snatch_tests() -> void:
	var sn := game.snatch
	var city := game.city
	var spot := city.node_pos(Vector2i(2, 3)) + Vector3(9.0, City.CURB_H + 0.2, 9.0)
	await _on_foot(spot)
	game.economy.money = 0
	var ok := await _start_event()
	_check(ok, "kapkac basladi (yayalar arasindan kurban secildi)")
	if not ok:
		return
	var th := sn.thief
	var vi := sn.victim
	_check(th.thief_run and th.has_meta("thief") and th.get_node_or_null("canta") != null, "hirsiz elinde cantayla kosuyor")
	_check(vi.hailing and not game.peds.peds.has(vi), "kurban yerinde el salliyor, yayalar silmiyor")
	await _wait(0.1)
	_check(sn.blips().size() == 1 and game.hud._objective.visible and game.hud._objective.text.contains("KAPKAÇ"), "haritada isaret ve hedef satiri")
	var p0 := th.global_position
	var d0 := th.global_position.distance_to(game.walker.global_position)
	var f0 := Engine.get_physics_frames()
	await _wait(3.0)
	var steps := Engine.get_physics_frames() - f0
	var early := th.global_position.distance_to(p0)
	while Engine.get_physics_frames() - f0 < 180:  # tarayıcı ilk karelerde takılırsa oyun saniyeden geri kalır
		await get_tree().physics_frame
	var moved := th.global_position.distance_to(p0)
	print("[akro] 3 sn'de %d fizik adimi, %.0f m; 180 adimda %.0f m" % [steps, early, moved])
	_check(moved > 12.0 and th.global_position.distance_to(game.walker.global_position) > d0, "hirsiz kaciyor (%.0f m kostu)" % moved)
	if shot_mode:
		var cam := Camera3D.new()
		add_child(cam)
		var tv := th.get_real_velocity()
		tv.y = 0.0
		var side := tv.normalized().cross(Vector3.UP) if tv.length() > 0.5 else Vector3.RIGHT
		cam.look_at_from_position(th.global_position + tv.normalized() * 4.0 + side * 3.0 + Vector3.UP * 1.8, th.global_position + Vector3.UP * 1.0, Vector3.UP)
		cam.current = true
		await _shot("kapkac")
		game.camera._cam.current = true
		cam.queue_free()
	# yaya yetiş (yanına varınca hırsız yere yatar, çanta ayağının dibine düşer)
	var tp := th.global_position
	game.walker.global_position = tp + (game.walker.global_position - tp).normalized() * 1.2 + Vector3.UP * 0.2
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(sn.state in ["bag", "carry"] and th.is_down and th.thief_run == false and game.peds.peds.has(th), "yaya yetisince hirsiz yere yatti, canta dustu (%s)" % sn.state)
	if sn.state == "idle":
		return
	_check(game.wanted.stars == 0, "aranma yok")
	if sn.state == "bag":
		game.walker.global_position = sn.bag.global_position + Vector3(0.3, 0.3, 0)
	await _wait(0.2)
	_check(sn.state == "carry" and sn.objective.contains("sahibine"), "canta alindi, sahibine gotur")
	game.walker.global_position = vi.global_position + Vector3(1.2, 0.2, 0)
	await _wait(0.2)
	_check(sn.state == "idle" and sn.last_end == "iade" and game.economy.money >= Snatch.REWARD and int(game.stats.get("kapkac_iade", 0)) == 1, "sahibine verince +%d" % game.economy.money)
	_check(sn.wait >= Snatch.WAIT_MIN and not vi.hailing and game.peds.peds.has(vi), "kurban yoluna devam ediyor, sonraki olay birkac dakika sonra")

	# ateşle durdur ve çantayı sakla
	game.economy.money = 0
	await _on_foot(spot)
	ok = await _start_event()
	if ok:
		th = sn.thief
		await _wait(2.5)
		# pompalı yakından (8 saçma x 14): durdurur ama öldürmez
		var kind := Combat.apply({"collider": th, "position": th.global_position}, 112.0, game.walker.global_position)
		var kinds: Array[String] = [kind]
		game.arsenal._judge(kinds)
		await _wait(0.2)
		_check(kind == "thief" and not th.is_destroyed and sn.state == "bag" and game.wanted.stars == 0, "hirsizi vurmak durduruyor, oldurmuyor, aranma getirmiyor (%s, can %.0f)" % [kind, th.health])
		# seri atışın devamı: yere düşmüş hırsıza gelen mermiler de suç sayılmaz
		for k in 6:
			kinds = [Combat.apply({"collider": th, "position": th.global_position}, 15.0, game.walker.global_position)]
			game.arsenal._judge(kinds)
			await _wait(0.09)
		_check(kinds[0] == "thief" and not th.is_destroyed and game.wanted.stars == 0 and game.wanted.heat < 0.01, "seri atisin devami aranma getirmiyor (%s, isi %.2f)" % [kinds[0], game.wanted.heat])
		await _wait(Snatch.CAUGHT_GRACE + 0.3)
		_check(not Snatch.is_thief(th), "bir sure sonra yere dusen hirsiz yine siradan yaya")
		if sn.state == "bag":
			game.walker.global_position = sn.bag.global_position + Vector3(0.3, 0.3, 0)
		await _wait(0.2)
		var cash := sn.cash
		await _press("vigilante")
		await _wait(0.2)
		_check(sn.last_end == "sakla" and game.economy.money == cash and game.wanted.stars == 1, "G: canta saklandi, +%d ve 1 yildiz" % cash)
		_check(not game.vigilante.active and int(game.stats.get("kapkac_sakla", 0)) == 1, "G kanunsuz gorevini baslatmadi")
	game.wanted.reset()

	# kaçar
	await _on_foot(spot)
	ok = await _start_event()
	if ok:
		game.walker.global_position = sn.thief.global_position + Vector3(0, 0.3, 200.0)
		await _wait(0.2)
		_check(sn.state == "idle" and sn.last_end == "kacti", "uzak kalinca hirsiz kacti")
	# araçla çarp: hırsız durur, aranma gelmez (tam hızda çarpıp öldürse bile)
	for speed: float in [16.0, 40.0]:
		await _in_car("sedan", Transform3D(Basis.IDENTITY, city.lane_point(Vector2i(2, 3), Vector2i(3, 3), 30.0) + Vector3.UP * 1.0))
		ok = await _start_event()
		if not ok:
			_check(false, "aracla kapkac basladi")
			continue
		await _wait(1.0)
		var th3 := sn.thief
		th3.knock_down(game.player, -game.player.global_transform.basis.z * speed)
		await _wait(0.3)
		_check(game.in_car() and sn.state == "bag" and game.wanted.stars == 0 and game.wanted.heat < 0.01,
			"araçla %d km/s carpmak hirsizi durduruyor, aranma getirmiyor (%s, isi %.2f, olu %s)" % [int(speed * 3.6), sn.state, game.wanted.heat, th3.is_destroyed])
		game.wanted.reset()
		sn.end("test", "test")
		await _wait(0.2)
	# aranırken ve gece başlamaz
	game.wanted._set_stars(1)
	sn.wait = 0.0
	await _wait(0.5)
	_check(sn.state == "idle", "aranirken kapkac olmuyor")
	game.wanted.reset()
	game.daynight.hours = 2.0
	sn.wait = 0.0
	await _wait(0.5)
	_check(sn.state == "idle", "gece kapkac olmuyor")
	game.daynight.hours = 12.0
	# kayıt yüklemek olayı siler
	ok = await _start_event()
	if ok:
		var t2 := sn.thief
		game.apply_state(game.capture_state())
		await _wait(0.2)
		_check(sn.state == "idle" and (not is_instance_valid(t2) or not t2.thief_run), "kayit yukleyince olay sifirlandi")
	var stx := game.menu.stats_text()
	if _part == "":  # drift ve rampa parçaları da oynanmış olmalı
		_check(stx.contains("Drift rekoru") and stx.contains("Atlama rampası: 1/10") and stx.contains("Kapkaç: 1 çanta sahibine, 1 kendine"), "istatistiklerde drift, rampa ve kapkac var")
	sn.wait = 9999.0


## Yakında hiç yaya yokken de (hepsi uzağa düştüyse kontenjan dolu kalır, yenisi gelmez) olay hemen başlar.
func _snatch_empty_street(spot: Vector3) -> void:
	var sn := game.snatch
	var places := {"merkez": spot}
	for d: int in [City.SANAYI, City.BAHCE, City.MERCAN, City.KARCAM]:  # tenha mahalleler ve adalar
		var c: Vector2 = game.city.district_centers[d]
		places[City.DISTRICTS[d].name] = game.city.node_pos(City.block_at(Vector3(c.x, 0, c.y))) + Vector3(9.0, City.CURB_H + 0.2, 9.0)
	for name: String in places:
		await _on_foot(places[name])
		game.wanted.reset()
		var good := 0
		var near := INF
		var far := 0.0
		for k in 5:
			_clear_street()
			if sn.start():
				await _wait(0.3)
				if sn.state == "chase" and is_instance_valid(sn.victim) and sn.victim.is_on_floor():
					good += 1
					var d := sn.victim.global_position.distance_to(game.walker.global_position)
					near = minf(near, d)
					far = maxf(far, d)
				sn.end("test", "test")
			await _wait(0.1)
		game.peds._timer = 0.0
		_check(good == 5 and near > 20.0 and far < 61.0, "bos sokakta (%s) kapkac basladi: %d/5, kurban %.0f-%.0f m uzakta" % [name, good, near, far])
	# kaldırımı olmayan yerde (açık deniz) olay kurulmaz
	game.walker.global_position = Vector3(City.MID_SEA + 200.0, 300.0, -400.0)
	_clear_street()
	_check(not sn.start(), "kaldirim olmayan yerde kapkac kurulmuyor")
	game.peds._timer = 0.0
	await _on_foot(spot)


## Sokakta yalnızca hırsız ve kurban kalsın: araya giren başka bir yayayı vurmak gerçek suçtur, ölçümü bozar.
func _clear_street() -> void:
	for n in game.find_children("*", "CharacterBody3D", true, false):  # sokak sahnelerindekiler yaya listesinde değil
		if n is Pedestrian and n != game.snatch.thief and n != game.snatch.victim:
			var p: Pedestrian = n
			p.visible = false
			p.collision_layer = 0
			if game.peds.peds.has(p):  # sonraki olayda kurban seçilmesin
				game.peds.peds.erase(p)
				p.queue_free()
	game.peds._timer = 9999.0  # yenisi gelmesin


## Hırsız durduruldu mu: çanta yerde, oyuncuda ya da (kurban yakınsa) çoktan sahibine verilmiş.
func _stopped() -> bool:
	var sn := game.snatch
	return sn.state in ["bag", "carry"] or (sn.state == "idle" and sn.last_end == "iade")


## Oyuncunun yapacağı gibi: arsenalin gerçek ateşiyle ve gerçek sürüşle (fizik çarpışması) hırsızı durdur.
func _snatch_real(spot: Vector3) -> void:
	var sn := game.snatch
	for wi in 3:
		var names := ["tabanca", "makineli", "pompali"]
		await _on_foot(spot)
		game.wanted.reset()
		if not await _start_event():
			_check(false, "%s: kapkac basladi" % names[wi])
			continue
		_clear_street()
		var th := sn.thief
		await _trail(th, 14.0)  # kurban ateş hattında kalmasın
		game.arsenal.give_all()
		game.arsenal.select(wi)
		var run := Vector3(th.velocity.x, 0, th.velocity.z).normalized()
		game.walker.global_position = th.global_position - run * 7.0 + Vector3.UP * 0.2
		game.walker.reset_physics_interpolation()
		await _wait(0.05)
		var shots: int = [3, 14, 2][wi]
		_clear_street()  # iz toplanırken yeni sokak sahnesi kurulmuş olabilir
		for k in shots:  # hırsız düştükten sonra da ateş sürer (seri atışın devamı)
			if is_instance_valid(th):
				game.arsenal.fire(th.global_position + Vector3.UP * 1.1)
			await _wait(float(Arsenal.W[wi].rate) + 0.01)
		await _wait(0.3)
		_check(_stopped() and is_instance_valid(th) and not th.is_destroyed and game.wanted.stars == 0 and game.wanted.heat < 0.01,
			"gercek ates (%s, %d atis): hirsiz durdu, oldu mu %s, yildiz %d, isi %.2f (%s)" % [names[wi], shots, th.is_destroyed if is_instance_valid(th) else true, game.wanted.stars, game.wanted.heat, sn.state])
		sn.end("test", "test")
		game.peds._timer = 0.0
		await _wait(0.2)
	# gerçek sürüş: hırsızın arkasından, geçtiği kaldırımdan gaza basarak çarp. Araba direğe takılırsa yeniden
	# denenir. Isı: hırsıza çarpmak 0; devrilen tezgâh (0.35) olabilir, yayaya çarpma (0.50) olamaz.
	var others := [0]
	var count := func(_by: Vehicle, _speed: float) -> void: others[0] += 1
	game.peds.pedestrian_hit.connect(count)
	var hit := false
	var kmh := 0
	for n in 5:
		game.wanted.reset()
		others[0] = 0
		sn.last_end = ""
		_ram_kmh = 0
		# her deneme başka blokta: bir sokakta düz ve direksiz yer çıkmayabilir
		await _in_car("sedan", Transform3D(Basis.IDENTITY, spot + Vector3([0, 1, 0, -1, 0][n], 0, [0, 0, 1, 0, -1][n]) * City.BLOCK + Vector3(0, 0.8, 0)))
		if not await _start_event():
			_check(false, "surus: kapkac basladi")
			break
		_clear_street()
		hit = await _ram(sn.thief)
		kmh = _ram_kmh
		if hit and others[0] == 0:
			break
		print("[akro] surus denemesi %d olmadi: carpti %s, %d km/s, baska yaya %d, %s %s" % [n, hit, kmh, others[0], sn.state, sn.last_end])
		sn.end("test", "test")
		game.peds._timer = 0.0
		await _wait(0.2)
	game.peds._timer = 0.0
	game.peds.pedestrian_hit.disconnect(count)
	_check(hit and _stopped() and others[0] == 0 and game.wanted.stars == 0 and game.wanted.heat < 0.5,
		"gercek surus: araba hirsiza carpti (%d km/s), canta dustu, hirsiz icin isi yok (isi %.2f, carpilan baska yaya %d, %s %s)" % [kmh, game.wanted.heat, others[0], sn.state, sn.last_end])
	if sn.state != "idle":
		sn.end("test", "test")
	game.wanted.reset()


var _ram_kmh := 0


func _ram(th: Pedestrian) -> bool:
	var back := th.global_position
	var dir := Vector3.FORWARD
	var found := false
	await _trail(th, 8.0)  # kurban arabanın çıkacağı yerde kalmasın
	for k in 14:  # düz koştuğu, arası direksiz bir an: 12 m gerisi hâlâ geçtiği kaldırım
		var tr := await _trail(th, 13.0)
		back = tr[0]
		if not is_instance_valid(th) or game.snatch.state != "chase":
			return false
		dir = th.global_position - back
		dir.y = 0.0
		if dir.length() > 12.0 and _sees(back, th.global_position, 1.2):
			found = true
			break
	if not found:
		return false
	_clear_street()
	dir = dir.normalized()
	var car := game.player
	car.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), back + Vector3.UP * 0.9)
	car.reset_physics_interpolation()
	car.linear_velocity = dir * 12.0
	Input.action_press("accelerate")
	var hit := false
	for k in 150:
		await get_tree().physics_frame
		if not is_instance_valid(th) or game.snatch.state != "chase":
			hit = is_instance_valid(th)
			break
		_ram_kmh = int(car.linear_velocity.length() * 3.6)
		var to := th.global_position - car.global_position  # oyuncu gibi burnu hırsıza çevir
		to.y = 0.0
		if to.length() > 1.0:
			var v := Vector2(car.linear_velocity.x, car.linear_velocity.z).length()
			car.global_transform.basis = Basis.looking_at(to.normalized(), Vector3.UP)
			car.linear_velocity = to.normalized() * v + Vector3.UP * car.linear_velocity.y
	Input.action_release("accelerate")
	await _wait(0.3)
	return hit


## Hırsız kaçarken geçtiği noktaları toplar; en az metre kadar yol koşunca izi döndürür.
func _trail(th: Pedestrian, metre: float) -> PackedVector3Array:
	var tr := PackedVector3Array([th.global_position])
	var run := 0.0
	for k in 60 * 20:
		await get_tree().physics_frame
		if not is_instance_valid(th) or not th.thief_run:
			break
		var d := th.global_position.distance_to(tr[-1])
		if d >= 1.0:
			run += d
			tr.append(th.global_position)
		if run >= metre:
			break
	return tr


## Oradan oraya half yarı genişliğiyle (yaya 0.5, araba 1.2 m) engelsiz gidilebilir mi?
func _sees(from: Vector3, to: Vector3, half := 0.5) -> bool:
	var side := (to - from).cross(Vector3.UP).normalized() * half
	for h: float in [0.5, 1.2]:
		for k: float in [-1.0, 0.0, 1.0]:
			var off := side * k + Vector3.UP * h
			var q := PhysicsRayQueryParameters3D.create(from + off, to + off, 1)
			if not game.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				return false
	return true


## Gerçek yaya kovalaması: oyuncu hırsızın 25, 40 ve 55 m gerisinden başlar, W ve Shift basılı koşar; hırsızı
## görüyorsa ona, görmüyorsa geçtiği yola yönelir. enerji < 15 iken yorgundur (Life koşu hızını düşürür).
func _snatch_foot(spot: Vector3, what: String, enerji: float) -> void:
	var sn := game.snatch
	for metre: float in [25.0, 40.0, 55.0]:
		var tr := PackedVector3Array()
		for n in 3:  # iz toplanırken trafikten bir araç hırsıza çarparsa yeniden kur
			await _on_foot(spot)
			game.wanted.reset()
			if not await _start_event():
				break
			tr = await _trail(sn.thief, metre)
			if sn.state == "chase":
				break
			print("[akro] iz toplanirken hirsiz durdu (%s), yeniden" % sn.state)
			sn.end("test", "test")
			await _wait(0.2)
		if sn.state != "chase":
			_check(false, "%s: kapkac kovalamasi kuruldu" % what)
			continue
		game.life.started = true
		game.life.needs.enerji = enerji
		var w := game.walker
		var th := sn.thief
		w.global_position = tr[0] + Vector3.UP * 0.2
		w.velocity = Vector3.ZERO
		w.reset_physics_interpolation()
		var at := 0
		var t := 0.0
		var top := 0.0
		Input.action_press("accelerate")
		Input.action_press("sprint")
		while sn.state == "chase" and t < Snatch.CHASE_TIME:
			w.health = 100.0  # trafik ölçümü bozmasın
			game.life.needs.enerji = enerji
			if th.global_position.distance_to(tr[-1]) >= 1.0:
				tr.append(th.global_position)
			var goal := th.global_position
			if not _sees(w.global_position, goal):
				var ahead := at
				for k in range(mini(at + 12, tr.size() - 1), at, -1):
					if _sees(w.global_position, tr[k]):
						ahead = k
						break
				if ahead == at and at < tr.size() - 1 and Vector2(tr[at].x - w.global_position.x, tr[at].z - w.global_position.z).length() < 0.8:
					ahead = at + 1  # önü kapalı (direk, köşe): hırsızın bastığı yerden devam
				at = ahead
				goal = tr[at]
			else:
				at = maxi(at, tr.size() - 12)
			var to := goal - w.global_position
			game.camera.yaw = atan2(-to.x, -to.z)
			await get_tree().physics_frame
			t += 1.0 / 60.0
			if not w.is_down:
				top = maxf(top, Vector2(w.velocity.x, w.velocity.z).length())
		Input.action_release("accelerate")
		Input.action_release("sprint")
		var ok := sn.state in ["bag", "carry"]
		_check(ok and game.wanted.stars == 0, "yaya %s, %.0f m geriden: %s (%.1f sn, kosu carpani %.2f, en cok %.1f m/s, kalan %.0f m)" % [
			what, metre, "yakaladi" if ok else "yakalayamadi", t, w.run_k, top, 0.0 if ok or not is_instance_valid(th) else th.global_position.distance_to(w.global_position)])
		if not ok:
			print("[akro]   oyuncu %s (hiz %.1f, yerde %s), izde %d/%d, bitis: %s" % [w.global_position.snappedf(0.1), w.get_real_velocity().length(), w.is_down, at, tr.size(), sn.last_end])
		if sn.state != "idle":
			sn.end("test", "test")
		await _wait(0.3)


func _start_event() -> bool:
	var sn := game.snatch
	for k in 40:
		if sn.state == "chase":
			return true
		if sn.state == "idle" and sn.start():
			return true
		await _wait(0.25)
	var m := game.current_target().global_position
	print("[akro] kapkac baslamadi: olay %s, oyun %s, oyuncu %s, yonetici %s, bekleme %.1f, yaya uzakliklari %s" % [sn.state, game.game_state, m.snappedf(1.0),
		game.peds.player.global_position.snappedf(1.0) if is_instance_valid(game.peds.player) else "yok", game.peds._timer,
		game.peds.peds.map(func(p: Pedestrian) -> String: return "%.0f%s%s" % [p.global_position.distance_to(m), "d" if p.is_down else "", "h" if p.hailing or p.walk_to != Vector3.INF else ""])])
	return false
