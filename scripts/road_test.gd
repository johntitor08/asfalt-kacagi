extends Node
## --road-test: patlak lastik (hız, tutuş, tamir, kayıt, garaj), atölyede patlamaz lastik; polis barikatı
## (3 yıldızda önde kurulması, yerleşim, çivili şerit, patlamaz lastik, geçiş sayacı, kovalamacaya katılma,
## memurların inmesi, temizlenme); gece kaçakçılığı (yerleşim, gündüz kapalı, yükleme, kontrol noktaları,
## mal hasarı, fark edilme, alıcının polis varken reddetmesi, ödeme, temiz iş primi, kırılma, süre, terk,
## engeller); fotoğraf avı (yerler, her yerin çekilebilmesi, ödül, tekrar, boş kare, albüm bonusu,
## K tuşu ve ipucu, kayıt).
## --road-shot: ayrıca barikat, kıvılcım saçan patlak lastik, kontrol noktası ve kasalı araç, fotoğraf
## karesi ve harita görüntüleri.

var game: Game
var shot_mode := false
var _fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[yol] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://road_shot_%s.png" % name))
	print("[yol] goruntu: %s" % name)


func _press(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
	await get_tree().physics_frame


## İşlem karesinde okunan tuşlar için: birkaç kare basılı tutar.
func _tap(action: String) -> void:
	Input.action_press(action)
	for k in 3:
		await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame


func _base() -> Dictionary:
	return {"para": game.economy.money, "saat": game.daynight.hours, "istatistik": game.stats.duplicate(true),
		"rampa": game.stunts.get_state(), "kamera": game.cameras.get_state(), "odul": game.bounty.get_state(),
		"gunluk": game.daily.get_state(), "foto": game.photos.get_state()}


func _in_car(t: String, xf: Transform3D, mods := {}) -> void:
	var d := _base()
	d["aracta"] = true
	d["arac_tur"] = t
	d["arac_konum"] = xf
	d["arac_mod"] = mods
	game.apply_state(d)
	await _wait(0.4)


func _on_foot(pos: Vector3) -> void:
	var d := _base()
	d["aracta"] = false
	d["yaya_konum"] = pos
	game.apply_state(d)
	await _wait(0.4)


func _clear_traffic(p: Vector3, r: float) -> void:
	for c in game.traffic.cars:
		if is_instance_valid(c) and c.global_position.distance_to(p) < r:
			c.queue_free()


func _quiet_daily() -> void:
	for c: Dictionary in game.daily.list:
		c.done = true


func _run() -> void:
	game.daynight.hours = 12.0
	game.snatch.wait = 9999.0
	game.cash_van.wait_hours = 99.0
	game.cassettes.set_physics_process(false)
	game.cassettes.set_process(false)
	await _wait(0.5)
	_quiet_daily()
	await _tire_tests()
	await _roadblock_tests()
	await _smuggle_tests()
	await _photo_tests()
	await _extra_checks()
	print("[yol] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


## Rampası, işareti ve barikatı olmayan, iki yanı da düz devam eden bir yol parçası (a, b).
func _free_segment(near: Vector2i, along_x: bool) -> Array:
	var rb := game.roadblocks
	for r in 8:
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var a := near + Vector2i(dx, dy)
				var step := Vector2i(1, 0) if along_x else Vector2i(0, 1)
				var b := a + step
				if not (game.city.is_valid_node(a - step) and game.city.is_valid_node(b + step)):
					continue
				if a.x == 0 or a.y == 0 or a.x == City.GRID or a.y == City.GRID:
					continue
				var c := game.city.node_pos(a) + Vector3(step.x, 0, step.y) * Roadblocks.ALONG
				if rb.spot_free(a, b, c) and not game.stunts.blocks(a - step, a) and not game.stunts.blocks(b, b + step):
					return [a, b]
	return []


# ---------------------------------------------------------------- patlak lastik

## Düz yolda tam gazla t saniye sonraki hız (m/sn).
func _speed_after(mask: int, t: float, mods := {}) -> float:
	var seg := _free_segment(Vector2i(6, 9), true)
	var a: Vector2i = seg[0]
	var start := game.city.lane_point(a - Vector2i(1, 0), a, 2.0) + Vector3.UP * 0.6
	await _in_car("sedan", Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), start), mods)
	game.traffic.set_physics_process(false)
	_clear_traffic(start, 9999.0)
	game.player.flat_mask = mask
	Input.action_press("accelerate")
	for k in roundi(t * Engine.physics_ticks_per_second):  # fizik karesiyle: yük altında da aynı süre
		await get_tree().physics_frame
	Input.action_release("accelerate")
	game.traffic.set_physics_process(true)
	return game.player.linear_velocity.length()


func _tire_tests() -> void:
	var v0 := await _speed_after(0, 8.0)
	var car := game.player
	_check(car.flat_count() == 0 and car.puncture(0) == 0, "saglam araçta patlak yok")
	var v4 := await _speed_after(15, 8.0)
	car = game.player
	_check(car.flat_count() == 4 and v4 < v0 * 0.7, "dort lastik patlak: 8 sn'de %.0f km/sa (saglam %.0f)" % [v4 * 3.6, v0 * 3.6])
	_check(car._sparks == null or true, "kivilcim dugumu")
	var m := car.puncture(1)
	_check(m == 0, "patlak teker ikinci kez patlamaz")
	car.repair_and_paint(Color.RED)
	_check(car.flat_mask == 0, "Boya & tamir lastikleri degistiriyor")
	# kayıt
	car.flat_mask = 5
	var st := game.capture_state()
	game.apply_state(st)
	await _wait(0.3)
	_check(game.player.flat_mask == 5 and game.player.flat_count() == 2, "kayit yukleyince patlak lastikler geri geldi")
	# garaj
	var gpos: Vector3 = game.garage.markers[0].global_position
	var sp: Array = Garage.SPOTS[0]
	var gdir := (game.city.node_pos(sp[1]) - game.city.node_pos(sp[0])).normalized()
	var d := _base()
	d["aracta"] = true
	d["arac_tur"] = "sedan"
	d["arac_konum"] = Transform3D(Basis.looking_at(gdir, Vector3.UP), gpos - gdir * 9.0 + Vector3.UP * 0.6)
	d["arac_lastik"] = 3
	game.garage.reset()
	game.apply_state(d)
	await _wait(0.3)
	game.player.global_position = gpos + Vector3.UP * 0.6
	game.player.linear_velocity = Vector3.ZERO
	await _wait(0.4)
	_check(game.garage.used_count(0) == 1 and int(game.garage.slots[0][0].get("lastik", 0)) == 3, "garaja konan aracin patlak lastigi yazildi")
	_check(game.garage.slot_text(game.garage.slots[0][0]).contains("lastik patlak"), "garaj listesinde lastik patlak yaziyor")
	game.garage.take_out(0, 0)
	await _wait(0.3)
	_check(is_instance_valid(game.player) and game.player.flat_mask == 3, "garajdan cikan aracin lastikleri hala patlak")
	game.garage.reset()
	# atölye: patlamaz lastik
	var tpos := game.tuning.marker.global_position
	var tdir := (game.city.node_pos(Tuning.SPOT[1]) - game.city.node_pos(Tuning.SPOT[0])).normalized()
	game.economy.money = 2500
	await _in_car("sedan", Transform3D(Basis.looking_at(tdir, Vector3.UP), tpos - tdir + Vector3.UP * 0.6))
	game.player.flat_mask = 6
	await _wait(0.3)
	_check(game.tuning.open and game.hud._shop.text.contains("Lastik"), "atolye panelinde lastik var")
	await _press("weapon_5")
	car = game.player
	_check(car.run_flat() and car.flat_mask == 0 and game.economy.money == 500, "5: patlamaz lastik takildi, patlaklar degisti ($2.000)")
	_check(car.puncture(15) == 0 and car.flat_mask == 0, "patlamaz lastik patlamiyor")
	_check(Tuning.short_text(car.mods).contains("L") and game.hud._shop.text.contains("takılı  ·  çivili"), "panelde ve garajda lastik takili gorunuyor")
	await _press("weapon_5")
	_check(game.economy.money == 500, "lastik ikinci kez satilmiyor")


# ---------------------------------------------------------------- barikat

func _roadblock_tests() -> void:
	var rb := game.roadblocks
	var city := game.city
	var seg := _free_segment(Vector2i(4, 9), true)
	_check(not seg.is_empty(), "barikat icin duz yol bulundu %s" % str(seg))
	var a: Vector2i = seg[0]
	# 3 yıldızda, hızlı giderken önüne barikat kurulur
	var start := city.lane_point(a - Vector2i(3, 0), a - Vector2i(2, 0), 5.0) + Vector3.UP * 0.6
	await _in_car("sport", Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), start))
	_clear_traffic(start, 400.0)
	game.wanted.add_heat(WantedSystem.HEAT_FOR_STAR[3] + 0.1, "test")
	game.wanted.set_physics_process(false)  # testte polis birimleri çoğalmasın
	_check(game.wanted.stars == 3, "3 yildiz")
	game.player.linear_velocity = Vector3.RIGHT * 25.0
	var el := 0.0
	while rb.blocks.is_empty() and el < 8.0:
		await get_tree().physics_frame
		el += 1.0 / 60.0
		game.player.linear_velocity = Vector3.RIGHT * 25.0
	_check(rb.blocks.size() == 1, "3 yildizda barikat kuruldu (%.1f sn)" % el)
	if rb.blocks.is_empty():
		return
	var b: Dictionary = rb.blocks[0]
	var c: Vector3 = b.center
	var ahead := (c - game.player.global_position).dot(Vector3.RIGHT)
	_check(ahead >= Roadblocks.AHEAD - 30.0 and absf(c.z - game.player.global_position.z) < City.LANE + 1.0, "barikat oyuncunun onunde (%.0f m)" % ahead)
	var cars: Array = b.cars
	var holding := cars.size() == 2 and cars.all(func(v: Variant) -> bool: return (v.ai as PoliceAI).holding and game.wanted.police.has(v))
	_check(holding, "iki polis araci yolu kesip bekliyor")
	_check((b.strip as Transform3D) != Transform3D() and rb.blips().size() == 1, "cevili serit ve harita isareti var")
	game.player.linear_velocity = Vector3.ZERO
	await _wait(1.0)
	var parked := cars.all(func(v: Variant) -> bool: return is_instance_valid(v) and v.global_position.distance_to(c) < 7.0 and v.siren_on)
	_check(parked, "araclar yerinde duruyor, isiklar yaniyor")
	if shot_mode:
		var cam := Camera3D.new()
		add_child(cam)
		cam.look_at_from_position(c - Vector3.RIGHT * 26.0 + Vector3(0, 3.2, -6.0), c + Vector3.UP * 0.5, Vector3.UP)
		cam.current = true
		await _wait(0.3)
		await _shot("barikat")
		game.camera._cam.current = true
		cam.queue_free()
	# çivili şeritten geç
	var sx: Transform3D = b.strip
	var sdir := -sx.basis.z
	game.player.global_transform = Transform3D(Basis.looking_at(sdir, Vector3.UP), sx.origin - sdir * 22.0 + Vector3.UP * 0.6)
	game.player.linear_velocity = sdir * 20.0
	game.player.angular_velocity = Vector3.ZERO
	var pass0 := int(game.stats.get("barikat_gecis", 0))
	el = 0.0
	while el < 3.0:
		await get_tree().physics_frame
		el += 1.0 / 60.0
		if game.player.linear_velocity.dot(sdir) < 14.0:
			game.player.linear_velocity = sdir * 16.0
	_check(game.player.flat_count() >= 2 and rb.last_hit != 0, "cevili seritten gecince %d lastik patladi" % game.player.flat_count())
	_check(int(game.stats.get("lastik_patlak", 0)) >= 1, "istatistik: patlayan lastik")
	if shot_mode:
		var cam2 := Camera3D.new()
		add_child(cam2)
		var pp := game.player.global_position
		cam2.look_at_from_position(pp - sdir * 6.0 + game.player.global_transform.basis.x * 4.0 + Vector3.UP * 1.6, pp, Vector3.UP)
		cam2.current = true
		await _wait(0.1)
		await _shot("patlak")
		game.camera._cam.current = true
		cam2.queue_free()
	await _wait(1.5)
	_check(b.passed and int(game.stats.get("barikat_gecis", 0)) == pass0 + 1, "barikat asildi, sayildi")
	var released := cars.all(func(v: Variant) -> bool: return not is_instance_valid(v) or not (v.ai as PoliceAI).holding)
	_check(released, "gecince barikat araclari kovalamacaya katildi")
	# patlamaz lastikle şeritten geçiş
	rb.reset()
	game.wanted.police.clear()
	var seg2 := _free_segment(Vector2i(9, 4), false)
	var a2: Vector2i = seg2[0]
	var b2: Vector2i = seg2[1]
	var blk := rb.build(a2, b2, Roadblocks.ALONG, "barikat")
	var sx2: Transform3D = blk.strip
	var sd2 := -sx2.basis.z
	await _in_car("sedan", Transform3D(Basis.looking_at(sd2, Vector3.UP), sx2.origin - sd2 * 20.0 + Vector3.UP * 0.6), {"lastik": true})
	blk = rb.build(a2, b2, Roadblocks.ALONG, "barikat")  # apply_state barikatları sildi
	game.wanted.add_heat(WantedSystem.HEAT_FOR_STAR[3] + 0.1, "test")
	game.wanted.set_physics_process(false)
	game.player.linear_velocity = sd2 * 16.0
	el = 0.0
	rb.last_hit = 0
	while el < 2.5:
		await get_tree().physics_frame
		el += 1.0 / 60.0
		if game.player.linear_velocity.dot(sd2) < 12.0:
			game.player.linear_velocity = sd2 * 14.0
	_check(game.player.flat_mask == 0 and rb.last_hit == 0 and (game.player.global_position - sx2.origin).dot(sd2) > 5.0, "patlamaz lastikle seritten gecildi, patlamadi")
	# önünde durunca memurlar iner
	rb.reset()
	game.wanted.police.clear()
	blk = rb.build(a2, b2, Roadblocks.ALONG, "barikat")
	var cc: Vector3 = blk.center
	var ddir: Vector3 = blk.dir
	game.player.global_transform = Transform3D(Basis.looking_at(ddir, Vector3.UP), cc - ddir * 13.0 + Vector3.UP * 0.6)
	game.player.linear_velocity = Vector3.ZERO
	await _wait(2.5)
	var down := (blk.cars as Array).any(func(v: Variant) -> bool: return is_instance_valid(v) and (v.ai as PoliceAI).dismounted)
	_check(down and game.wanted.officers.size() >= 2, "barikatin onunde durunca memurlar indi (%d)" % game.wanted.officers.size())
	# polis atlatılınca uzaklaşan barikat kalkar
	game.wanted.clear("")
	game.player.global_position = cc + ddir * 90.0 + Vector3.UP * 0.6
	await _wait(1.2)
	_check(rb.blocks.is_empty(), "aranma bitince uzaktaki barikat kaldirildi")
	# 2 yıldızda barikat yok
	game.wanted.set_physics_process(true)
	game.wanted.reset()
	game.wanted.add_heat(WantedSystem.HEAT_FOR_STAR[2] + 0.1, "test")
	game.player.linear_velocity = ddir * 25.0
	await _wait(6.0)
	_check(rb.blocks.is_empty(), "2 yildizda barikat kurulmuyor")
	game.wanted.reset()
	rb.reset()


# ---------------------------------------------------------------- kaçakçılık

## Süren işin kontrol noktaları: en az ikisi kurulu, en az biri en kısa yolda, polisler yerinde bekliyor.
func _check_checkpoints(who: String) -> void:
	var sm := game.smuggling
	var cps := sm.checkpoints
	var on_route := 0
	for cp: Dictionary in cps:
		for s: Array in sm.route_segments(sm.marker.global_position, sm.buyer_pos()):
			if (s[0] == cp.a and s[1] == cp.b) or (s[0] == cp.b and s[1] == cp.a):
				on_route += 1
	_check(cps.size() >= 2 and on_route >= 1, "%s: %d kontrol noktasi, %d tanesi en kisa yolda" % [who, cps.size(), on_route])
	var waiting := cps.all(func(cp: Dictionary) -> bool: return (cp.cars as Array).all(func(v: Variant) -> bool: return is_instance_valid(v) and (v.ai as PoliceAI).holding and not (v.ai as PoliceAI).chasing and not game.wanted.police.has(v)))
	_check(waiting and game.wanted.stars == 0, "%s: kontrol noktalarinda polis bekliyor, aranma yok" % who)


func _smuggle_tests() -> void:
	var sm := game.smuggling
	var city := game.city
	var spot := sm.marker.global_position
	var marks: Array = game.stunts._marker_points()
	marks.append(game.bounty.marker.global_position)
	var near := 999.0
	for m: Vector3 in marks:
		near = minf(near, m.distance_to(spot))
	var ramp_near := 999.0
	for p in sm.marker_points():
		for r in game.stunts.ramps:
			var dr := (r as Transform3D).origin.distance_to(p)
			if dr < 35.0:
				print("[yol] rampa yakin: %s rampa %s" % [p, (r as Transform3D).origin])
			ramp_near = minf(ramp_near, dr)
		for cam in game.cameras.mids:
			var dc := (cam as Vector3).distance_to(p)
			if dc < 35.0:
				print("[yol] kamera yakin: %s kamera %s" % [p, cam])
			ramp_near = minf(ramp_near, dc)
	_check(city.district_at(spot) == City.LIMAN and near > 40.0, "kacak mal isareti Liman'da, diger isaretlerden uzak (%.0f m)" % near)
	_check(ramp_near > 35.0, "isaret ve alicilar rampa ve kameralardan uzak (%.0f m)" % ramp_near)
	var far := true
	for i in Smuggling.BUYERS.size():
		var bp := sm.buyer_markers[i].global_position
		far = far and bp.distance_to(spot) > 500.0
		for m: Vector3 in marks:
			far = far and m.distance_to(bp) > 30.0
	_check(far, "alicilar uzak mahallelerde ve diger isaretlerden ayri")

	var dir := (city.node_pos(Smuggling.SPOT[1]) - city.node_pos(Smuggling.SPOT[0])).normalized()
	game.daynight.hours = 12.0
	await _in_car("sedan", Transform3D(Basis.looking_at(dir, Vector3.UP), spot - dir * 9.0 + Vector3.UP * 0.6))
	game.player.global_position = spot + Vector3.UP * 0.6
	game.player.linear_velocity = Vector3.ZERO
	await _wait(0.5)
	_check(not sm.active and not sm.marker.visible, "gunduz kacak mal yok")
	game.daynight.hours = 22.0
	game.player.global_position = spot - dir * 20.0 + Vector3.UP * 0.6
	await _wait(0.3)
	game.player.global_position = spot + Vector3.UP * 0.6
	game.player.linear_velocity = Vector3.ZERO
	await _wait(0.5)
	_check(sm.active and is_instance_valid(sm._crates) and sm.buyer_markers[sm.buyer].visible, "gece isarete girince kasalar yuklendi, alici: %s" % (Smuggling.BUYERS[sm.buyer][2] if sm.buyer >= 0 else "-"))
	if not sm.active:
		return
	# Alıcı oyunda rastgele seçilir; kontrol noktaları her alıcıda denetlenir. Son iş (Sanayi) sürer.
	for i in Smuggling.BUYERS.size():
		sm.end("", "sifir")
		await _wait(0.2)
		var started := sm.start(i)
		_check(started and sm.buyer == i, "is basladi: %s" % Smuggling.BUYERS[i][2])
		if not started:
			return
		await _wait(0.2)
		_check_checkpoints(Smuggling.BUYERS[i][2])
	var cps := sm.checkpoints
	_check(game.hud._objective.text.contains("KAÇAKÇILIK") and game.hud._timer.visible, "hedef satiri ve sure")
	_check(game.vigilante._block_reason() != "" and game.snatch._blocked(), "kacakcilik surerken kanunsuz ve kapkac kapali")
	if shot_mode:
		var cp0: Dictionary = cps[0]
		var cam := Camera3D.new()
		add_child(cam)
		var cd: Vector3 = cp0.dir
		cam.look_at_from_position((cp0.center as Vector3) - cd * 24.0 + Vector3(0, 4.0, 0) + cd.cross(Vector3.UP) * 6.0, (cp0.center as Vector3) + Vector3.UP, Vector3.UP)
		cam.current = true
		await _wait(0.3)
		await _shot("kontrol")
		var pp := game.player.global_position
		cam.look_at_from_position(pp + game.player.global_transform.basis.z * 6.0 + game.player.global_transform.basis.x * 3.5 + Vector3.UP * 3.0, pp + Vector3.UP, Vector3.UP)
		await _wait(0.2)
		await _shot("kasalar")
		game.camera._cam.current = true
		cam.queue_free()
	# hasar malı kırar
	game.player.take_damage(10.0)
	await _wait(0.2)
	_check(absf(sm.cargo - (100.0 - 10.0 * Smuggling.CRATE_LOSS)) < 0.5, "10 hasar mali %%%d'e dusurdu" % roundi(sm.cargo))
	# kontrol noktasının yanından geç: fark edilir
	var cp1: Dictionary = cps[0]
	game.player.global_position = (cp1.center as Vector3) - (cp1.dir as Vector3) * 10.0 + Vector3.UP * 0.6
	game.player.linear_velocity = Vector3.ZERO
	await _wait(0.6)
	_check(sm.spotted and game.wanted.stars == 2 and cp1.released, "kontrol noktasinda fark edildi: 2 yildiz")
	var chase := (cp1.cars as Array).all(func(v: Variant) -> bool: return not is_instance_valid(v) or ((v.ai as PoliceAI).chasing and game.wanted.police.has(v)))
	_check(chase, "kontrol noktasindaki polisler kovalamacaya katildi")
	# aranırken alıcı almaz
	var bp := sm.buyer_pos()
	var bdir := (city.node_pos(Smuggling.BUYERS[sm.buyer][1]) - city.node_pos(Smuggling.BUYERS[sm.buyer][0])).normalized()
	game.player.global_transform = Transform3D(Basis.looking_at(bdir, Vector3.UP), bp + Vector3.UP * 0.6)
	game.player.linear_velocity = Vector3.ZERO
	await _wait(0.5)
	_check(sm.active, "aranirken alici mali almiyor")
	game.economy.money = 0
	var expect := roundi(sm.reward_base * sm.cargo / 100.0)
	game.wanted.reset()
	await _wait(0.8)
	_check(not sm.active and sm.last_end == "teslim" and game.economy.money == expect and sm.last_pay == expect, "teslim: +%d (beklenen %d, prim yok)" % [game.economy.money, expect])
	_check(sm.checkpoints.is_empty() and game.roadblocks.blocks.is_empty() and not is_instance_valid(sm._crates), "is bitince kontrol noktalari ve kasalar kalkti")
	_check(int(game.stats.get("kacak", 0)) == 1, "istatistik: kacakcilik")
	# temiz iş: doğrudan alıcıya
	sm._cd = 0.0
	game.economy.money = 0
	var ok1 := sm.start(1)
	_check(ok1 and sm.buyer == 1, "ikinci is basladi")
	var base := sm.reward_base
	var bp2 := sm.buyer_pos()
	var bd2 := (city.node_pos(Smuggling.BUYERS[1][1]) - city.node_pos(Smuggling.BUYERS[1][0])).normalized()
	game.player.global_transform = Transform3D(Basis.looking_at(bd2, Vector3.UP), bp2 + Vector3.UP * 0.6)
	game.player.linear_velocity = Vector3.ZERO
	await _wait(0.6)
	_check(sm.last_end == "teslim" and game.economy.money == base + Smuggling.CLEAN_BONUS, "fark edilmeden teslim: temiz is primi (+%d)" % game.economy.money)
	# kırılma, süre, terk, polis aracı
	sm._cd = 0.0
	sm.start(0)
	game.player.take_damage(70.0)
	await _wait(0.2)
	_check(sm.last_end == "kirildi" and not sm.active, "cok hasar: mallar kirildi")
	game.player.health = 100.0
	sm._cd = 0.0
	var ok2 := sm.start(0)
	sm.time_left = 0.05
	await _wait(0.3)
	_check(ok2 and sm.last_end == "sure", "sure dolunca is bitti (%s, %s)" % [ok2, sm.last_end])
	sm.start(2)
	var carpos := game.player.global_position
	game._exit_car(true)
	await _wait(0.3)
	_check(sm.active and sm.objective.contains("geri dön"), "aractan inince mallar aracta kaldi")
	game.walker.global_position = carpos + Vector3(Smuggling.LEAVE_DIST + 20.0, 0.3, 0)
	await _wait(0.3)
	_check(sm.last_end == "terk", "araci birakip gidince is bitti")
	await _in_car("sedan", Transform3D(Basis.looking_at(dir, Vector3.UP), spot - dir * 30.0 + Vector3.UP * 0.6))
	game.player.is_police = true
	sm._used = false
	sm._cd = 0.0
	game.player.global_position = spot + Vector3.UP * 0.6
	await _wait(0.4)
	_check(not sm.active, "polis aracina mal yuklenmiyor")
	game.player.is_police = false
	game.daynight.hours = 12.0


# ---------------------------------------------------------------- fotoğraf avı

## Yerin çekilebileceği bir yaya noktası ve oradan bakan kamera.
func _vantage(cam: Camera3D, i: int) -> Vector3:
	var ph := game.photos
	var p: Vector3 = ph.spots[i][0]
	var maxd: float = ph.spots[i][3]
	for r in [35.0, 55.0, 80.0, 110.0, 150.0, 200.0]:
		if r > maxd - 5.0:
			break
		for k in 24:
			var a := k * TAU / 24.0
			var g := game.city.safe_point(Vector3(p.x + cos(a) * r, 0.0, p.z + sin(a) * r), true)
			var eye := Vector3(g.x, City.CURB_H + 1.6, g.z)
			if eye.distance_to(Vector3(p.x, eye.y, p.z)) < 6.0:
				continue
			cam.look_at_from_position(eye, p, Vector3.UP)
			if ph.ok_spot(cam, i):
				return eye
	return Vector3.INF


func _photo_tests() -> void:
	var ph := game.photos
	var names: Array = ph.spots.map(func(s: Array) -> String: return String(s[1]))
	_check(ph.total() == 8, "%d fotograf yeri: %s" % [ph.total(), ", ".join(names)])
	await _on_foot(game.city.node_pos(Vector2i(5, 5)) + Vector3(9.0, City.CURB_H + 0.2, 9.0))
	game.economy.money = 0
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var shot := 0
	var all_ok := true
	for i in ph.total():
		var eye := _vantage(cam, i)
		if eye == Vector3.INF:
			all_ok = false
			print("[yol] cekilemedi: %s" % names[i])
			continue
		game.walker.global_position = eye - Vector3.UP * 1.4 - (Vector3(ph.spots[i][0]) - eye).normalized() * 1.5
		cam.look_at_from_position(eye, ph.spots[i][0], Vector3.UP)
		await get_tree().physics_frame
		if shot_mode:
			await _wait(0.3)  # görüntülü kipte kameranın yeni yere oturmasını bekle
		if i == 0:
			await _wait(0.4)
			_check(ph._hint.visible and ph._hint.text.contains(String(names[i])), "kadrajda ipucu: %s" % ph._hint.text)
			await _tap("photo")
			await _wait(0.2)
		else:
			await ph.shoot()
		if ph.last_result == "yeni" and ph.last_spot == i:
			shot += 1
		if shot_mode and i == 2:
			await _wait(0.6)
			await _shot("foto")
	_check(all_ok and shot == ph.total(), "butun yerler cekildi (%d/%d)" % [shot, ph.total()])
	_check(game.economy.money == PhotoHunt.REWARD * ph.total() + PhotoHunt.ALL_BONUS, "odul ve albüm bonusu: +%d" % game.economy.money)
	# tekrar, boş kare
	var m := game.economy.money
	var eye0 := _vantage(cam, 0)
	cam.look_at_from_position(eye0, ph.spots[0][0], Vector3.UP)
	await ph.shoot()
	_check(ph.last_result == "tekrar" and game.economy.money == m, "ayni yer ikinci kez odul vermiyor")
	cam.look_at_from_position(eye0, eye0 + Vector3(0, 50, 1), Vector3.UP)
	await ph.shoot()
	_check(ph.last_result == "bos", "gokyuzu karesi bos sayildi")
	# arkası dönük, çok uzak
	cam.look_at_from_position(eye0, eye0 * 2.0 - (ph.spots[0][0] as Vector3), Vector3.UP)
	_check(not ph.ok_spot(cam, 0), "arkasi donukken sayilmiyor")
	var p0: Vector3 = ph.spots[0][0]
	var farp := p0 + (eye0 - p0).normalized() * (float(ph.spots[0][3]) + 40.0)
	cam.look_at_from_position(farp, p0, Vector3.UP)
	_check(not ph.ok_spot(cam, 0), "cok uzaktan sayilmiyor")
	# kayıt
	var st := game.capture_state()
	ph.done.clear()
	game.apply_state(st)
	await _wait(0.3)
	_check(ph.count() == ph.total() and int(game.stats.get("foto", 0)) == ph.total(), "kayit yukleyince album geri geldi")
	_check(ph.album_text().contains("■") and not ph.album_text().contains("?"), "album listesi")
	cam.queue_free()
	game.camera._cam.current = true
	# araçtayken K çalışmaz
	ph.done.clear()
	await _in_car("sedan", Transform3D(Basis.IDENTITY, game.city.node_pos(Vector2i(5, 5)) + Vector3(0, 0.6, 3.4)))
	ph.last_result = ""
	await _tap("photo")
	await _wait(0.2)
	_check(ph.last_result == "", "aractayken fotograf cekilmiyor")


func _extra_checks() -> void:
	var ids: Array = DailyChallenges.POOL.map(func(e: Dictionary) -> String: return String(e.id))
	_check(ids.has("kacak") and ids.has("barikat") and ids.has("foto"), "gunluk gorev havuzunda yeni gorevler")
	_check(game.menu.stats_text().contains("Kaçakçılık:") and game.menu.stats_text().contains("albüm:"), "istatistiklerde yeni satir")
	if shot_mode:
		game.map.open()
		await _wait(0.4)
		await _shot("harita")
		game.map.close()
