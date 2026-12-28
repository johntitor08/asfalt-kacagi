extends Node
## --heli-test: polis helikopteri. Ne zaman geldiği (yıldız, bekleme, hava), yaklaşması ve çatılardan yüksek
## uçması, havadan görülünce kaçışın sayılmaması, binanın görüşü kesmesi, gece ışıldağı (leke, yetişme hızı,
## arama), kaçış ve sayacı, yakıt, 5 yıldızda nişancı, silahla düşürme (isabet sayısı, düşüş, enkaz, bekleme),
## polis mermisinin ona değmemesi, yukarı nişan ve sıfırlama.
## --heli-shot: ayrıca gündüz, gece ışıldağı, düşüş ve enkaz görüntüleri.

var game: Game
var shot_mode := false
var _fails := 0
var h: PoliceHeli


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[heli-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, true).timeout


func _shot(n: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://heli_shot_%s.png" % n))
	print("[heli-test] goruntu: %s" % n)


## Yerdeki polisi kaldırır ki yalnızca helikopter sınansın.
func _no_ground() -> void:
	var w := game.wanted
	w._spawn_timer = INF
	for c in w.police:
		if is_instance_valid(c):
			c.queue_free()
	w.police.clear()
	for o in w.officers:
		if is_instance_valid(o):
			o.queue_free()
	w.officers.clear()
	game.roadblocks.reset()
	game.roadblocks.set_physics_process(false)


func _stars(n: int) -> void:
	game.wanted.clear("")
	if n > 0:
		game.wanted.add_heat(WantedSystem.HEAT_FOR_STAR[n], "")


func _road_xf(n: Vector2i) -> Transform3D:
	var a := game.city.node_pos(n)
	var b := game.city.node_pos(n + Vector2i(0, 1))
	return Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP), a.lerp(b, 0.4) + Vector3(3.0, 0.9, 0.0))


## Helikopteri koşul sağlanana dek izler; en küçük çatı payını döndürür.
func _until(secs: float, cond: Callable) -> Dictionary:
	var t := 0.0
	var gap := INF
	while t < secs:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if h.flying():
			gap = minf(gap, h.pos().y - h._height_at(h.pos()))
		if cond.call():
			return {"ok": true, "t": t, "gap": gap}
	return {"ok": false, "t": t, "gap": gap}


func _run() -> void:
	h = game.heli
	await _wait(1.0)
	_no_ground()
	game.daynight.set_process(false)
	game.daynight.hours = 12.0
	game.daynight._apply()
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.traffic.set_physics_process(false)
	game.traffic.set_process(false)

	# --- ne zaman gelir
	_stars(5)
	await _wait(0.3)
	_check(not h.present(), "testlerde kendiliginden gelmez")
	h.enabled = true
	_stars(3)
	h.cooldown = 0.0
	await _wait(0.5)
	_check(not h.present(), "3 yildizda gelmez")
	_stars(4)
	_check(h.cooldown > 5.0, "4 yildizda once bekler (%.1f sn)" % h.cooldown)
	game.weather.set_state("saganak", true)
	h.cooldown = 0.0
	await _wait(0.3)
	_check(not h.present(), "saganakta kalkmaz")
	game.weather.set_state("acik", true)
	await _wait(0.3)
	_check(h.flying(), "hava acilinca geldi")
	var r := await _until(40.0, func() -> bool: return h.sees)
	_check(r.ok, "oyuncuyu buldu (%.1f sn)" % r.t)

	# --- havadan görülünce kaçış sayılmaz
	_stars(4)
	game.wanted.unseen_time = 0.0
	var seen_t := 0
	var up_ok := 0
	for k in 20:
		await _wait(0.5)
		seen_t += int(h.sees)
		var to := h.pos() - game.player.global_position
		up_ok += int(atan2(to.y, Vector2(to.x, to.z).length()) < ChaseCamera.PITCH_UP)
	_check(seen_t >= 10 and game.wanted.stars >= 4 and game.wanted.unseen_time < 6.0, "acikta duran oyuncuyu izliyor (%d/20), aranma suruyor" % seen_t)
	_check(up_ok >= 18, "kamera helikoptere kadar kalkiyor (%d/20)" % up_ok)
	_check(h.status_text().contains("SENİ GÖRÜYOR") or not h.sees, "ekran uyarisi: %s" % h.status_text())
	_check(h.blips().size() == 1 and (h.blips()[0][0] as Vector3).distance_to(h.pos()) < 0.1, "haritada gorunuyor")
	if shot_mode:
		game.camera.yaw = atan2(-(h.pos() - game.player.global_position).x, -(h.pos() - game.player.global_position).z)
		for k in 25:
			var v := h.pos() - game.player.global_position
			game.camera.yaw = atan2(-v.x, -v.z)
			game.camera._pitch = atan2(v.y, Vector2(v.x, v.z).length()) - 0.12
			game.camera._mouse_idle = 0.0
			await get_tree().process_frame
		await _shot("gunduz")

	# --- yüksek binaların arasında sürerken çatılara girmez
	var low := INF
	for n: Vector2i in [Vector2i(6, 6), Vector2i(8, 7), Vector2i(7, 9), Vector2i(10, 8)]:
		game.player.place(_road_xf(n))
		_stars(4)
		h.fuel = 100.0
		var m := await _until(9.0, func() -> bool: return false)
		low = minf(low, m.gap)
	_check(low > 2.0, "merkezde catilarin ustunde kaldi (en az %.1f m)" % low)

	# --- bina görüşü keser
	var me := game.player
	h.set_physics_process(false)
	var found := false
	for n: Vector2i in [Vector2i(6, 6), Vector2i(8, 7), Vector2i(7, 9)]:
		me.place(_road_xf(n))
		await _wait(0.2)
		var side := me.global_position + Vector3(70.0, 16.0, 20.0)
		h._body.global_position = side
		await get_tree().physics_frame
		await get_tree().physics_frame
		if not h.can_see(me):
			h._body.global_position = me.global_position + Vector3(4.0, 60.0, 8.0)
			await get_tree().physics_frame
			await get_tree().physics_frame
			found = found or h.can_see(me)
	_check(found, "bina gorusu kesiyor, ustunden goruyor")

	# --- gece: yalnızca ışıldağın aydınlattığı yer
	game.daynight.hours = 0.5
	game.daynight._apply()
	me.place(_road_xf(Vector2i(3, 5)))
	await _wait(0.2)
	h._body.global_position = me.global_position + Vector3(6.0, 55.0, 20.0)
	h.light_pos = me.global_position + Vector3(30.0, 0.0, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var dark_seen := h.can_see(me)
	h.light_pos = me.global_position
	_check(h.dark() and not dark_seen and h.can_see(me), "gece isildagin disinda gorunmez, icinde gorunur")
	h.set_physics_process(true)
	h.known = me.global_position
	h.state = PoliceHeli.TAKIP
	h.fuel = 100.0
	_stars(4)
	await _wait(3.0)
	_check(h._spot.visible and h._beam.visible and h.light_pos.distance_to(Vector3(me.global_position.x, 0, me.global_position.z)) < 4.0, "isildak oyuncunun ustunde")
	if shot_mode:
		for view: Array in [["gece", 2.4, -0.02], ["gece_yukari", 0.4, 0.35]]:
			for k in 30:
				game.camera.yaw = view[1]
				game.camera._pitch = view[2]
				game.camera._mouse_idle = 0.0
				await get_tree().process_frame
			await _shot(view[0])

	# --- 30 m yana kaçınca ışık yetişir, uzağa gidince arar
	var p0 := me.global_position
	var far_xf := _road_xf(Vector2i(3, 7))
	me.place(far_xf)
	h._los = 0.0
	await _wait(0.3)
	_check(not h.sees, "isiktan cikinca gormuyor")
	r = await _until(8.0, func() -> bool: return h.state == PoliceHeli.ARAMA)
	_check(r.ok and h.known.distance_to(p0) < 60.0 and h.status_text().begins_with("Helikopter seni arıyor"), "son gordugu yerde ariyor")
	var spread := 0.0
	for k in 12:
		await _wait(0.5)
		spread = maxf(spread, h.light_pos.distance_to(Vector3(h.known.x, 0, h.known.z)))
	_check(spread > 20.0, "isildak cevreyi tariyor (%.0f m)" % spread)

	# --- kaçış
	me.place(_road_xf(Vector2i(13, 13)))
	_stars(4)
	game.wanted.unseen_time = 0.0
	var n0 := int(game.stats.get("heli_atlatma", 0))
	r = await _until(40.0, func() -> bool: return game.wanted.stars == 0)
	_check(r.ok and int(game.stats.heli_atlatma) == n0 + 1, "helikopterden kacildi (%.0f sn), sayaca yazildi" % r.t)
	r = await _until(40.0, func() -> bool: return not h.present())
	_check(r.ok, "kacinca uzaklasip gitti")

	# --- telsiz: yerdeki polis görünce helikopter de yerini öğrenir
	h.spawn(me.global_position + Vector3(150, 80, 0))
	_stars(4)
	h.set_physics_process(false)
	h.sees = false
	h.known = Vector3.ZERO
	game.wanted.ground_seen = true
	h._los = 10.0
	h._look(0.02, me)
	_check(h.known.distance_to(me.global_position) < 1.0, "yerdeki polis yerini bildiriyor")
	h.set_physics_process(true)

	# --- yakıt
	game.daynight.hours = 12.0
	game.daynight._apply()
	h.fuel = 0.1
	await _wait(0.4)
	_check(h.state == PoliceHeli.AYRILIS and h.cooldown > 40.0 and not h.sees, "yakiti bitince gidiyor")

	# --- 5 yıldızda nişancı
	h.spawn(me.global_position + Vector3(30, 60, 10))
	_stars(5)
	me.health = 100.0
	r = await _until(45.0, func() -> bool: return me.health < 99.0)
	_check(r.ok, "5 yildizda helikopterden ates ediliyor (%.0f sn)" % r.t)

	# --- polis mermisi helikoptere değmez
	var hp := h.health
	h.set_physics_process(false)
	await get_tree().physics_frame
	for k in 5:
		Combat.npc_shot(me, me.global_position + Vector3.UP * 2.0, h._body, 1.0, 50.0, [me.get_rid()], 170.0)
	_check(is_equal_approx(h.health, hp), "polis mermisi helikoptere zarar vermez")
	h.set_physics_process(true)

	# --- düşürme
	game._exit_car()
	await _wait(1.0)
	game.arsenal.give_all()
	game.arsenal.current = 0
	_stars(4)
	var walker := game.walker
	walker.global_position += (walker.global_position - game.city.node_pos(Vector2i(13, 13))).normalized() * 9.0  # araç kamerayı kapatmasın
	h.health = 100.0
	h.fuel = 100.0
	await _until(20.0, func() -> bool: return h.sees and h.pos().distance_to(walker.global_position) < 110.0)
	if shot_mode:
		game.arsenal.force_aim = true
		for k in 40:
			var v := h.pos() - game.camera._cam.global_position
			game.camera.yaw = atan2(-v.x, -v.z)
			game.camera._pitch = atan2(v.y, Vector2(v.x, v.z).length())
			await get_tree().process_frame
	var heat0 := game.wanted.heat
	var shots := 0
	while h.flying() and shots < 60:
		walker.health = 100.0
		game.arsenal.mag[0] = 12
		game.arsenal.fire(h.pos() + h.vel * 0.02)
		shots += 1
		if shots == 2 and shot_mode:
			await _shot("ates")
		await _wait(0.27)
	_check(h.state == PoliceHeli.DUSUS and shots >= 9 and shots < 30, "tabancayla dusuruldu (%d atis)" % shots)
	_check(game.wanted.heat > heat0 + 3.5 and int(game.stats.heli_dusurme) == 1, "agir suc sayildi, sayaca yazildi")
	if shot_mode:
		for k in 20:
			var v := h.pos() - walker.global_position
			game.camera.yaw = atan2(-v.x, -v.z)
			game.camera._pitch = atan2(v.y, Vector2(v.x, v.z).length()) - 0.1
			await get_tree().process_frame
		await _shot("dusus")
	r = await _until(15.0, func() -> bool: return h.state == PoliceHeli.ENKAZ)
	_check(r.ok and h.pos().y < 130.0 and not h._snd.playing and not h._spot.visible, "dusup patladi (%.1f sn, y=%.1f)" % [r.t, h.pos().y])
	_check(h.cooldown > 100.0, "yenisi hemen gelmiyor (%.0f sn)" % h.cooldown)
	if shot_mode:
		h.reset()
		h.spawn(walker.global_position + Vector3(0, 30, -16))
		h._model.rotation.y = 0.6
		h.take_hit(1000.0)
		h.vel = Vector3.ZERO
		await _until(15.0, func() -> bool: return h.state == PoliceHeli.ENKAZ)
		for k in 50:
			var v := h.pos() - walker.global_position
			walker.health = 100.0
			game.camera.yaw = atan2(-v.x, -v.z)
			game.camera._pitch = -0.1
			await get_tree().process_frame
		await _shot("enkaz")

	# --- sıfırlama, ses, günlük görev
	_check(Sfx.inst.lib.has("heli") and (Sfx.inst.lib["heli"][0] as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD, "pervane sesi dongulu")
	_check(not DailyChallenges.entry("heli").is_empty() and game.menu.stats_text().contains("Polis helikopteri: "), "gunluk gorev ve istatistik satiri")
	h.reset()
	_stars(4)
	h.spawn(walker.global_position + Vector3(60, 60, 0))
	await _wait(0.2)
	game.apply_state({})
	await _wait(0.3)
	_check(not h.present() and not game.wanted.air_seen, "oyun yuklenince helikopter kalkiyor")
	print("[heli-test] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)
