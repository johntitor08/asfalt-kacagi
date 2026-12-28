extends Node
## --hunt-test: hız kameraları (yerleşim, ölçüm, ödül, yavaş ve ters yönde geçiş, rekor, kayıt, hepsinin
## bonusu), günlük görevler (seçim, istatistikten ilerleme, ödül, üçlü bonus, gün değişimi, kayıt, polisi
## atlatma sayacı) ve ödül avı (büro, ilan, korumalar, alarm, kaçış, canlı / ölü yakalama, araçla
## kelepçe, aranma olmaması, zorluk, kayıt, engeller).
## --hunt-shot: ayrıca hız kamerası, ödül avı korumaları ve duraklatma menüsündeki günlük görev görüntüleri.

var game: Game
var shot_mode := false
var _fails := 0
var _guard_shots := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("gunfire_listeners")
	_run.call_deferred()


## Silah sesi: korumalardan birinin namlusundan geldiyse sayılır.
func on_gunfire(pos: Vector3, _loud: float) -> void:
	for g in game.bounty.guards:
		if is_instance_valid(g) and g.global_position.distance_to(pos) < 3.0:
			_guard_shots += 1
			return


func _check(ok: bool, what: String) -> void:
	print("[av] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://hunt_shot_%s.png" % name))
	print("[av] goruntu: %s" % name)


func _base() -> Dictionary:
	return {"para": game.economy.money, "saat": game.daynight.hours, "istatistik": game.stats.duplicate(true),
		"rampa": game.stunts.get_state(), "kamera": game.cameras.get_state(), "odul": game.bounty.get_state(),
		"gunluk": game.daily.get_state()}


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
	_quiet_daily()
	game.cassettes.set_physics_process(false)  # yoldaki kaset ödülü sonuçlara karışmasın
	game.cassettes.set_process(false)
	await _camera_tests()
	await _daily_tests()
	await _bounty_tests()
	print("[av] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


## Günlük görevlerin hepsini bitmiş say: diğer testlerde ödül karışmasın.
func _quiet_daily() -> void:
	for c: Dictionary in game.daily.list:
		c.done = true


# ---------------------------------------------------------------- hız kameraları

func _camera_tests() -> void:
	var sc := game.cameras
	var city := game.city
	_check(sc.cams.size() == SpeedCameras.COUNT, "%d hiz kamerasi yerlesti" % sc.cams.size())
	var per := {}
	var curb_ok := true
	var far_ok := true
	var ramp_ok := true
	var avoid := game.stunts._marker_points()
	avoid.append(game.bounty.marker.global_position)
	for i in sc.cams.size():
		var p: Vector3 = sc.cams[i].origin
		var mid: Vector3 = sc.mids[i]
		var dist := city.district_at(p)
		per[dist] = int(per.get(dist, 0)) + 1
		var off := Vector2(p.x - mid.x, p.z - mid.z).length()
		curb_ok = curb_ok and absf(off - (City.ROAD_W * 0.5 + 0.8)) < 0.05 and absf(p.y - City.CURB_H) < 0.01
		for m in avoid:
			if Vector2(m.x - mid.x, m.z - mid.z).length() < 40.0:
				far_ok = false
		var seg: Array = sc.segments[i]
		ramp_ok = ramp_ok and not game.stunts.blocks(seg[0], seg[1])
		for r in game.stunts.ramps:
			if (r as Transform3D).origin.distance_to(mid) < 40.0:
				ramp_ok = false
	_check(per.values().all(func(v: int) -> bool: return v <= SpeedCameras.PER_DISTRICT) and per.size() >= 4, "kameralar mahallelere dagildi %s" % str(per))
	_check(curb_ok, "kameralar kaldirim kenarinda")
	_check(far_ok, "kameralar gorev/dukkan/buro isaretlerinden uzak")
	_check(ramp_ok, "kameralar rampali yollarda degil")
	_check(sc.blips().size() == SpeedCameras.COUNT and sc._labels[0].text.begins_with("RADAR"), "haritada %d kamera, diregin ustunde hedef hiz" % sc.blips().size())

	# hızlı geçiş
	game.economy.money = 0
	var i0 := 0
	var dir: Vector3 = sc.dirs[i0]
	var mid0: Vector3 = sc.mids[i0]
	var res := await _pass(i0, dir, 45.0, true)
	_check(res == "yeni" and sc.done.has(i0) and game.economy.money == SpeedCameras.REWARD, "hedefin ustunde gecis: %d km/sa (hedef %d), +%d" % [roundi(sc.last_kmh), sc.targets[i0], game.economy.money])
	_check(int(game.stats.get("kamera_gecis", 0)) == 1 and int(game.stats.get("kamera_rekor", 0)) >= sc.targets[i0], "istatistik: gecis ve en yuksek olcum")
	_check(sc._labels[i0].text.begins_with("REKOR") and sc.blips().size() == SpeedCameras.COUNT - 1, "direkte rekor yaziyor, kamera haritadan kalkti")
	# yavaş geçiş
	var m1 := game.economy.money
	res = await _pass(i0, dir, 22.0, false)
	_check(res == "yavas" and game.economy.money == m1, "yavas gecis odul vermiyor (%d km/sa)" % roundi(sc.last_kmh))
	# ters yönde hızlı geçiş
	res = await _pass(i0, -dir, 45.0, false)
	_check(res == "tekrar" and game.economy.money == m1 and int(game.stats.get("kamera_gecis", 0)) == 2, "ters yonde de olcuyor, ikinci kez odul yok (%s)" % res)
	# kayıt
	var best0: float = sc.best[i0]
	var state := game.capture_state()
	sc.done.clear()
	sc.best[i0] = 0.0
	game.apply_state(state)
	await _wait(0.3)
	_check(sc.done == [i0] and is_equal_approx(sc.best[i0], best0), "kayit yukleyince gecilen kamera ve rekor geri geldi")
	# son kamera: büyük ödül
	var last := sc.cams.size() - 1
	sc.done.clear()
	for k in last:
		sc.done.append(k)
	game.economy.money = 0
	res = await _pass(last, sc.dirs[last], 45.0, false)
	_check(res == "yeni" and game.economy.money == SpeedCameras.REWARD + SpeedCameras.ALL_BONUS, "son kamera: butun kameralar bonusu (+%d)" % game.economy.money)
	sc.set_state({"done": [i0], "best": sc.best})
	print("[av] kamera ornegi: %s" % str(mid0))


## Kameranın önünden dir yönünde speed (m/s) hızla geçer; sonucu döndürür.
func _pass(i: int, dir: Vector3, speed: float, shoot: bool) -> String:
	var sc := game.cameras
	var mid: Vector3 = sc.mids[i]
	var right := dir.cross(Vector3.UP)
	var start := mid - dir * 55.0 + right * City.LANE + Vector3.UP * 0.7
	await _in_car("sport", Transform3D(Basis.looking_at(dir, Vector3.UP), start))
	_clear_traffic(mid, 120.0)
	sc.last_cam = -1
	sc.last_result = ""
	game.player.linear_velocity = dir * speed
	if speed > 30.0:
		Input.action_press("accelerate")
	var shot := false
	var el := 0.0
	while sc.last_cam != i and el < 6.0:
		await get_tree().physics_frame
		el += 1.0 / 60.0
		if speed <= 30.0:
			game.player.linear_velocity = dir * speed
		if shoot and shot_mode and not shot and (game.player.global_position - mid).dot(dir) > -16.0:
			shot = true
			var cam := Camera3D.new()
			add_child(cam)
			var pole: Vector3 = sc.cams[i].origin
			cam.look_at_from_position(pole + dir * 9.0 + right * 3.0 + Vector3.UP * 2.2, game.player.global_position + Vector3.UP * 1.2, Vector3.UP)
			cam.current = true
			await _shot("radar")
			game.camera._cam.current = true
			cam.queue_free()
	Input.action_release("accelerate")
	return sc.last_result


# ---------------------------------------------------------------- günlük görevler

func _daily_tests() -> void:
	var dc := game.daily
	await _on_foot(game.city.node_pos(Vector2i(5, 5)) + Vector3(9.0, City.CURB_H + 0.2, 9.0))
	var ids: Array = dc.list.map(func(c: Dictionary) -> String: return String(c.id))
	var distinct: bool = ids.size() == 3 and ids[0] != ids[1] and ids[1] != ids[2] and ids[0] != ids[2]
	_check(distinct and dc.day >= 1, "gunun uc farkli gorevi secildi: %s" % str(ids))
	_check(dc.menu_text().begins_with("GÜNLÜK GÖREVLER") and dc.menu_text().count("\n") == 4, "menu metni")
	# belirli üç görev
	game.economy.money = 0
	dc.list = [{"id": "rampa", "start": float(game.stats.get("rampa_atlayis", 0)), "done": false},
		{"id": "kamera", "start": float(game.stats.get("kamera_gecis", 0)), "done": false},
		{"id": "km", "start": float(game.stats.get("km", 0.0)), "done": false}]
	game.stats["rampa_atlayis"] = int(game.stats.get("rampa_atlayis", 0)) + 1
	await _wait(0.7)
	_check(not bool(dc.list[0].done) and dc.text(dc.list[0]).contains("1/2"), "ilerleme yaziyor: %s" % dc.text(dc.list[0]))
	game.stats["rampa_atlayis"] = int(game.stats.get("rampa_atlayis", 0)) + 1
	await _wait(0.7)
	var r0 := int(DailyChallenges.entry("rampa").odul)
	_check(bool(dc.list[0].done) and game.economy.money == r0, "gorev bitince odul (+%d)" % game.economy.money)
	game.stats["kamera_gecis"] = int(game.stats.get("kamera_gecis", 0)) + 2
	game.stats["km"] = float(game.stats.get("km", 0.0)) + 12.5
	await _wait(0.7)
	var total := r0 + int(DailyChallenges.entry("kamera").odul) + int(DailyChallenges.entry("km").odul) + DailyChallenges.ALL_BONUS
	_check(dc.all_done() and game.economy.money == total and int(game.stats.get("gunluk", 0)) == 3, "ucu de bitince ek odul (+%d, beklenen %d)" % [game.economy.money, total])
	_check(dc.menu_text().contains("[TAMAM]") and dc.menu_text().contains("Hepsi tamam"), "menude tamamlananlar isaretli")
	# kayıt
	var st := game.capture_state()
	var before: Array = dc.list.duplicate(true)
	dc.list.clear()
	game.apply_state(st)
	await _wait(0.3)
	_check(dc.list.size() == 3 and String(dc.list[1].id) == String(before[1].id) and bool(dc.list[2].done), "kayit yukleyince gunun gorevleri geri geldi")
	# gün değişimi
	var d0 := dc.day
	game.daynight.hours = 5.95
	await _wait(0.3)
	game.daynight.hours = 6.05
	await _wait(0.3)
	var nids: Array = dc.list.map(func(c: Dictionary) -> String: return String(c.id))
	_check(dc.day == d0 + 1 and dc.list.size() == 3 and not dc.list.any(func(c: Dictionary) -> bool: return bool(c.done)), "06:00'da yeni gun, yeni gorevler: %s" % str(nids))
	_check(not nids.has("rampa") and not nids.has("kamera") and not nids.has("km"), "dunku gorevler tekrar gelmedi")
	game.daynight.hours = 12.0
	await _wait(0.2)
	_check(dc.day == d0 + 1, "oglen ikinci kez gun degismiyor")
	# polisi atlatma sayacı
	var k0 := int(game.stats.get("kacis", 0))
	game._on_stars_changed(1)
	game._on_stars_changed(2)
	game._on_stars_changed(0)
	game._on_stars_changed(1)
	game._on_stars_changed(0)
	_check(int(game.stats.get("kacis", 0)) == k0 + 1, "2 yildizla kacis sayildi, 1 yildizla kacis sayilmadi")


# ---------------------------------------------------------------- ödül avı

func _bounty_tests() -> void:
	_quiet_daily()
	var bt := game.bounty
	var city := game.city
	var office := bt.marker.global_position
	var near := false
	for r in game.stunts.ramps:
		if (r as Transform3D).origin.distance_to(office) < 40.0:
			near = true
	for m in game.stunts._marker_points():
		if m.distance_to(office) < 40.0:
			near = true
	_check(not near and city.district_at(office) == City.MERKEZ, "buro Merkez'de, rampa ve diger isaretlerden uzak")
	_check(bt.blips().size() == 1 and bt.state == "idle", "haritada buro isareti")

	# engel: aranırken ilan yok
	await _on_foot(office + Vector3(0, 0.3, 25.0))
	game.wanted.add_heat(WantedSystem.HEAT_FOR_STAR[1] + 0.1, "test")
	await _wait(0.3)
	game.walker.global_position = office + Vector3(0, 0.3, 0)
	await _wait(0.5)
	_check(game.wanted.stars > 0 and bt.state == "idle", "aranirken ilan alinmiyor")
	game.wanted.reset()

	# ilan al (yaya)
	game.economy.money = 0
	await _on_foot(office + Vector3(0, 0.3, 0))
	await _wait(0.4)
	_check(bt.state == "hunt" and is_instance_valid(bt.target), "isarete girince ilan alindi: %s" % bt.target_name)
	if bt.state != "hunt":
		return
	var tg := bt.target
	_check(bt.guards.size() == bt.guard_count(0) and tg.global_position.distance_to(office) >= Bounty.MIN_DIST - 30.0, "%d koruma, kacak uzak bir mahallede (%.0f m)" % [bt.guards.size(), tg.global_position.distance_to(office)])
	_check(city.district_at(tg.global_position) != City.MERKEZ, "kacak baska mahallede (%s)" % city.district_name(city.district_at(tg.global_position)))
	await _wait(1.5)
	var still := tg.global_position.distance_to(bt.spot) < 1.5
	var posts := bt.guards.all(func(g: Gangster) -> bool: return g.global_position.distance_to(g.post) < 1.6 and not g.hostile)
	_check(still and posts, "kacak ve korumalar yerinde bekliyor")
	await _wait(0.1)
	_check(game.hud._objective.visible and game.hud._objective.text.contains("ÖDÜL AVI") and bt.blips().size() == 1, "hedef satiri ve haritada kacak isareti")
	# yaklaş: korumalar görür, ateş açar; kaçak kaçar
	var arm: Vector3 = (bt.guards[0].post - bt.spot).normalized()
	game.walker.global_position = bt.spot + arm * 22.0 + Vector3.UP * 0.3
	_guard_shots = 0
	var el := 0.0
	while bt.state == "hunt" and el < 4.0:
		await get_tree().physics_frame
		el += 1.0 / 60.0
	_check(bt.state == "chase" and bt.guards.all(func(g: Gangster) -> bool: return g.hostile) and tg.thief_run, "yaklasinca alarm: korumalar saldiriyor, kacak kaciyor (%.1f sn)" % el)
	if shot_mode:
		var cam := Camera3D.new()
		add_child(cam)
		var arm2: Vector3 = (bt.guards[1].post - bt.spot).normalized()
		var outward := -(arm + arm2).normalized()  # köşeden kavşağa doğru
		cam.look_at_from_position(bt.spot + outward * 11.0 + Vector3.UP * 3.0, bt.spot + Vector3.UP * 1.0, Vector3.UP)
		cam.current = true
		await _wait(0.6)
		await _shot("korumalar")
		game.camera._cam.current = true
		cam.queue_free()
	await _wait(3.0)
	_check(tg.global_position.distance_to(bt.spot) > 8.0, "kacak kostu (%.0f m)" % tg.global_position.distance_to(bt.spot))
	_check(_guard_shots >= 2, "korumalar ates etti (%d atis, can %.0f)" % [_guard_shots, game.walker.health])
	game.walker.health = 100.0
	# bir korumayı vur: aranma yok
	var g0: Gangster = bt.guards[0]
	var kind := Combat.apply({"collider": g0, "position": g0.global_position}, 500.0, game.walker.global_position)
	_check(kind == "gang" and g0.is_destroyed and game.wanted.stars == 0, "koruma vuruldu, aranma yok (%s)" % kind)
	# kaçağı vur: yere düşer, aranma yok
	kind = Combat.apply({"collider": tg, "position": tg.global_position}, 20.0, game.walker.global_position)
	await _wait(0.2)
	_check(kind == "gang" and tg.is_down and not tg.is_destroyed and bt.state == "down" and game.wanted.stars == 0, "kacak vuruldu, yerde (%s, %s)" % [kind, bt.state])
	# kelepçe
	game.walker.global_position = tg.global_position + Vector3(1.5, 0.3, 0)
	await _wait(0.3)
	var rw := bt.reward_for(0)
	_check(bt.state == "idle" and bt.last_end == "canli" and game.economy.money == rw and bt.level == 1 and int(game.stats.get("odul_avi", 0)) == 1, "canli yakalandi: +%d" % game.economy.money)
	_check(not is_instance_valid(tg) or tg.is_queued_for_deletion(), "kacak teslim edildi (sahneden kalkti)")
	_check(bt.marker.visible == false or bt._cd > 0.0, "yeni ilan icin bekleme suresi")

	# ikinci av: ölü, yarı ödül, daha çok koruma
	game.economy.money = 0
	bt._cd = 0.0
	_check(bt.start(), "ikinci ilan")
	_check(bt.guards.size() == bt.guard_count(1) and bt.reward == bt.reward_for(1), "zorluk artti: %d koruma, odul %d" % [bt.guards.size(), bt.reward])
	tg = bt.target
	kind = Combat.apply({"collider": tg, "position": tg.global_position}, 999.0, game.walker.global_position)
	await _wait(0.2)
	_check(bt.last_end == "olu" and game.economy.money == floori(bt.reward_for(1) / 2.0) and game.wanted.stars == 0, "olu ele gecti: yari odul +%d, aranma yok" % game.economy.money)
	_check(bt.level == 2, "seviye 2")

	# kaçma
	bt.start()
	bt._on_alarm()
	game.walker.global_position = game.city.safe_point(bt.spot + Vector3(Bounty.ESCAPE_DIST + 40.0, 0, 0), true) + Vector3.UP * 0.3
	await _wait(0.4)
	_check(bt.state == "idle" and bt.last_end == "kacti", "uzaklasinca kacak kacti (%s)" % bt.last_end)
	await _wait(0.5)
	_check(bt._leftover.is_empty() or bt._leftover.all(func(n: Variant) -> bool: return not is_instance_valid(n) or (n as Node).is_queued_for_deletion()), "uzaktaki korumalar silindi")

	# araçla: yere düşen kaçağın yanında dur
	game.economy.money = 0
	await _in_car("sedan", Transform3D(Basis.IDENTITY, office + Vector3.UP * 0.7))
	bt._cd = 0.0
	if bt.state == "idle" and not bt.start():
		_check(false, "ucuncu ilan")
		return
	tg = bt.target
	bt._on_alarm()
	tg.surrender(10.0)
	var side := Vector3(tg.global_position.x, 0.7, tg.global_position.z)
	game.player.global_position = game.city.road_projection(side) + Vector3.UP * 0.7
	game.player.linear_velocity = Vector3.ZERO
	await _wait(0.2)
	var dcar := Vector2(game.player.global_position.x - tg.global_position.x, game.player.global_position.z - tg.global_position.z).length()
	if dcar > Bounty.CUFF_CAR:
		game.player.global_position = tg.global_position + (game.player.global_position - tg.global_position).normalized() * 3.5 + Vector3.UP * 0.5
		await _wait(0.3)
	_check(bt.last_end == "canli" and game.economy.money == bt.reward_for(2), "aracla yaninda durunca kelepcelendi (+%d)" % game.economy.money)

	# kayıt ve sıfırlama
	var st := game.capture_state()
	bt.level = 0
	game.apply_state(st)
	await _wait(0.3)
	_check(bt.level == 3, "kayit yukleyince zorluk seviyesi geri geldi")
	bt._cd = 0.0
	bt.start()
	var gs := bt.guards.duplicate()
	game.apply_state(_base())
	await _wait(0.3)
	_check(bt.state == "idle" and gs.all(func(g: Variant) -> bool: return not is_instance_valid(g) or (g as Node).is_queued_for_deletion()), "kayit yukleyince av iptal, korumalar silindi")

	if shot_mode:
		game.menu.show_pause()
		await _wait(0.4)
		await _shot("menu")
		game.menu.resume()
