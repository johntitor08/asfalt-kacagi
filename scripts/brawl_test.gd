extends Node
## --brawl-test: yumruk dövüşü. Kombo ve hasar, karşılık veren ve kaçan yaya, nakavt, gard, izleyiciler,
## suç, polis, zombi, öfkeli sürücünün yumrukla gelmesi; dövüş kulübü (yer, galibiyet, sıradaki rakip,
## yenilgi, ringden çıkma, silah yasağı, kayıt). --brawl-shot: ayrıca ekran görüntüleri.

var game: Game
var shot_mode := false
var _fails := 0
var _cam: Camera3D
var _at := Vector3.ZERO


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[yumruk] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _until(cond: Callable, t: float) -> bool:
	for i in int(t * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _shot(name: String, from: Vector3, at: Vector3, fov := 45.0) -> void:
	if not shot_mode:
		return
	if _cam == null:
		_cam = Camera3D.new()
		game.add_child(_cam)
	_cam.fov = fov
	_cam.look_at_from_position(from, at)
	_cam.make_current()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://brawl_shot_%s.png" % name))
	game.camera._cam.make_current()


func _stand(p: Vector3) -> OnFoot:
	if game.in_car():
		game._exit_car(true)
	var w := game.walker
	w.health = 100.0
	w.is_down = false
	w._set_pose(false)
	w.controls_enabled = true
	w.velocity = Vector3.ZERO
	w.global_position = p
	w.reset_physics_interpolation()
	game.arsenal.current = -1
	game.camera.yaw = 0.0
	w._visual.rotation.y = 0.0
	await _wait(0.2)
	return w


## brave: karşılık veren mi, kaçan mı.
func _ped(p: Vector3, brave: bool) -> Pedestrian:
	var h: Pedestrian = game.peds._make(Vector2i.ZERO, 0, 1)
	var s := h.look_seed
	while (absi(s / 11) % 100 < int(Brawl.BRAVE * 100.0)) != brave:
		s += 11
	h.look_seed = s
	game.peds._add(h, p)
	h._resnap()
	h.post(Vector3.BACK)
	return h


## Oyuncu gibi kamerayı rakibe çevirir: rakip etrafında döner, arkadan gelen yumruğa gard işlemez.
func _face(h: Variant) -> void:  # tipsiz: önceki rakip silinmiş olabilir
	if is_instance_valid(h) and is_instance_valid(game.walker):
		var to: Vector3 = h.global_position - game.walker.global_position
		game.camera.yaw = atan2(-to.x, -to.z)


## Vurabildikçe vurur; until doğru olunca durur.
func _fight(until: Callable, t: float) -> bool:
	for i in int(t * 60.0):
		if until.call():
			return true
		_face(game.brawl.foe)
		game.brawl.punch()
		await get_tree().physics_frame
	return until.call()


func _run() -> void:
	game.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.peds.set_physics_process(false)
	for p in game.peds.peds:
		if is_instance_valid(p):
			p.queue_free()
	game.peds.peds.clear()
	game.wanted.process_mode = Node.PROCESS_MODE_DISABLED
	game.daynight.hours = 14.0
	await _wait(0.8)
	var br := game.brawl
	_at = game.city.safe_point(game.city.lane_point(Vector2i(8, 7), Vector2i(9, 7), 25.0), true) + Vector3.UP * 0.05
	var w := await _stand(_at)

	# --- boşa yumruk, silah eldeyken yumruk yok
	_check(game.hud._weapon.text == "YUMRUK", "HUD'da YUMRUK")
	_check(br.punch() and not br.punch(), "yumruk attı, hemen ikincisi atılamıyor")
	await _wait(0.4)
	_check(br.last_hit == "bos", "kimse yoksa boşa gider")
	game.arsenal.current = 0
	await _wait(0.1)
	_check(not br.punch(), "silah eldeyken yumruk yok")
	game.arsenal.current = -1
	await _wait(1.6)

	# --- karşılık veren yaya: kombo, izleyiciler, dayak, nakavt
	var p := _ped(_at + Vector3(0, 0, -1.4), true)
	var fan := _ped(_at + Vector3(0, 0, -9.0), false)
	fan.look_seed = 14 * 7
	fan.leave_post()
	fan.pause_t = 0.0
	await _wait(0.2)
	var kinds := []
	var hp := p.health
	for k in 3:
		await _until(func() -> bool: return br._cd <= 0.0, 1.0)
		br.punch()
		kinds.append(br.combo)
		await _wait(0.17)
		if k == 1:
			await _shot("sag", _at + Vector3(2.8, 1.5, -0.6), _at + Vector3(0, 1.15, -0.7))
	await _shot("tekme", _at + Vector3(2.8, 1.5, -0.6), _at + Vector3(0, 1.15, -0.7))
	_check(kinds == [0, 1, 2], "kombo: sol, sağ, tekme %s" % str(kinds))
	_check(p.health < hp - 15.0 and p.fighter != null and not p.posted, "yaya karşılık veriyor (can %d)" % roundi(p.health))
	_check(fan.pause_t > 0.0 and fan._visual.emote != "", "çevredeki durup izliyor")
	var mine := w.health
	_check(await _until(func() -> bool: return w.health < mine, 8.0), "yayanın yumruğu değdi (can %d)" % roundi(w.health))
	await _shot("kavga", w.global_position + Vector3(2.6, 1.6, 1.6), w.global_position + Vector3(0, 1.1, -0.6))
	br.force_guard = true
	for i in 12:  # gard alıp rakibe dönsün
		_face(p)
		await get_tree().physics_frame
	w.health = 100.0
	mine = 100.0
	_check(await _until(func() -> bool:
		_face(p)
		return w.health < mine, 9.0), "gardda da yumruk geliyor")
	_check(mine - w.health < 3.0, "gard hasarı azaltıyor (%.1f)" % (mine - w.health))
	await _shot("gard", w.global_position + Vector3(2.2, 1.5, -1.8), w.global_position + Vector3(0, 1.2, -0.2))
	br.force_guard = false
	w.health = 100.0
	p.health = 45.0
	p.fighter.guard_k = 0.0
	var ko := int(game.stats["nakavt"])
	for i in 400:  # canı azalınca kaçmasın diye sert vur
		if p.is_down:
			break
		if br._cd <= 0.0 and p.health > 12.0:
			p.health = minf(p.health, 13.0)
		_face(p)
		br.punch()
		await get_tree().physics_frame
	_check(p.is_down and not p.is_destroyed and p.health >= 40.0, "bayıldı, ölmedi")
	_check(int(game.stats["nakavt"]) == ko + 1 and br.last_hit == "nakavt", "nakavt sayıldı")
	await _shot("nakavt", p.global_position + Vector3(2.8, 2.0, 1.8), p.global_position + Vector3(0, 0.4, 0))
	_check(w.health > 50.0 and game.game_state == "play", "oyuncu ayakta")
	_check(await _until(func() -> bool: return not p.is_down, 11.0) and p._flee_t > 0.0, "ayılınca kaçıyor")
	p.queue_free()
	fan.queue_free()
	game.peds.peds.clear()

	# --- kaçan yaya ve suç
	game.wanted.reset()
	w = await _stand(_at)
	p = _ped(_at + Vector3(0, 0, -1.3), false)
	await _wait(0.2)
	br.punch()
	await _wait(0.3)
	_check(p.fighter == null and p._flee_t > 0.0, "bu yaya kaçtı")
	var heat := game.wanted.heat
	_check(heat > 0.0 and heat < 1.0, "görülmeyen yumruk az suç (%.2f)" % heat)
	p.queue_free()
	game.peds.peds.clear()

	# --- polis
	game.wanted.reset()
	w = await _stand(_at)
	var cop := PoliceOfficer.new()
	cop.position = _at + Vector3(0, 0, -1.3)
	game.add_child(cop)
	await _wait(0.2)
	br.punch()
	await _wait(0.3)
	_check(br.last_hit == "cop" and game.wanted.heat >= 1.0, "polise yumruk 1 yıldız")
	cop.queue_free()
	game.wanted.reset()

	# --- öfkeli sürücü yumrukla
	w = await _stand(_at)
	var g := Gangster.new()
	g.fists = Fighter.new()
	g.hostile = true
	g.target = w
	g.position = _at + Vector3(0, 0, -5.0)
	game.add_child(g)
	g.post = g.position
	_check(await _until(func() -> bool: return w.health < 100.0, 10.0), "silahsız sürücü yumruk attı")
	_check(g.weapon_kind() < 0, "elinde silah yok")
	w.health = 100.0
	g.health = 30.0
	g.fists.guard_k = 0.0
	_check(await _fight(func() -> bool: return g.is_down, 15.0) and g.beaten and not g.is_destroyed, "sürücü nakavt")
	g.queue_free()

	await _club()
	game.wanted.process_mode = Node.PROCESS_MODE_INHERIT
	print("[yumruk] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _club() -> void:
	var c := game.club
	var br := game.brawl
	_check(c.ring != Vector3.INF and c.marker != null, "kulübün yeri bulundu: %s" % c.ring)
	if c.marker == null:
		return
	print("[yumruk] ring: blok %s" % City.block_at(c.ring))
	var w := await _stand(c.marker.global_position + Vector3.UP * 0.1)
	await _wait(0.5)
	_check(c.prompt.begins_with("E: Çelimsiz Tarık"), "ipucu: %s" % c.prompt)
	await _shot("ring", c.ring + Vector3(9.5, 6.0, 12.0), c.ring + Vector3(0, 0.6, 0))
	# galibiyet
	w.health = 80.0
	var money := game.economy.money
	game.arsenal.current = 0
	_check(c.start() and c.active and is_instance_valid(c.man) and game.arsenal.current == -1, "dövüş başladı, silah bırakıldı")
	_check(w.controls_enabled == true or c._count > 0.0, "geri sayım")
	await _wait(0.5)
	_check(not w.controls_enabled and game.hud._objective.visible, "sayarken beklenir, tabelada yazar")
	await _shot("baslangic", c.ring + Vector3(6.5, 2.6, 2.5), c.ring + Vector3(0, 0.9, 0))
	await _until(func() -> bool: return c._count <= 0.0, 5.0)
	_check(w.controls_enabled and c.man.hostile, "gong çaldı")
	var man := c.man
	var t0 := Engine.get_physics_frames()  # oyun saati: hızlandırılmış çalıştırmada da doğru
	var won := await _fight(func() -> bool: return not c.active, 40.0)
	var took := (Engine.get_physics_frames() - t0) / float(Engine.physics_ticks_per_second)
	_check(won and c.last_end == "kazandi" and man.beaten and took > 3.0, "ilk rakip yenildi (%.0f sn, can %d)" % [took, roundi(w.health)])
	_check(c.level == 1 and game.economy.money == money + 200, "ödül +200, sıradaki açıldı")
	_check(int(game.capture_state().get("kulup", 0)) == 1, "kayıtta kulüp seviyesi")
	# yenilgi: hastaneye gidilmez
	await _wait(0.3)
	w = await _stand(c.marker.global_position + Vector3.UP * 0.1)
	w.health = 70.0
	c.start(4)
	await _until(func() -> bool: return c._count <= 0.0, 5.0)
	w.health = 14.0
	_check(await _until(func() -> bool: return not c.active, 15.0) and c.last_end == "kaybetti", "yenildi")
	_check(game.game_state == "play" and w.health >= 40.0 and c.level == 1, "hastaneye gitmedi, can geri geldi (%d)" % roundi(w.health))
	await _wait(3.0)
	# ringden çıkma
	w = await _stand(c.marker.global_position + Vector3.UP * 0.1)
	c.start()
	c._count = 0.01
	await _wait(0.2)
	w.global_position = c.ring + Vector3(0, 0.1, 12.0)
	await _wait(0.2)
	_check(not c.active and c.last_end == "kaybetti", "ringi terk eden kaybeder")
	# silah yasak
	w = await _stand(c.marker.global_position + Vector3.UP * 0.1)
	c.start()
	c._count = 0.01
	await _wait(0.2)
	game.arsenal.current = 0
	await _wait(0.2)
	_check(not c.active, "silah çekince diskalifiye")
	# aranırken olmaz; kayıt yükleme temizler
	game.wanted.process_mode = Node.PROCESS_MODE_INHERIT
	w = await _stand(c.marker.global_position + Vector3.UP * 0.1)
	game.wanted.add_heat(1.2, "")
	_check(not c.start(), "aranırken dövüş yok")
	game.wanted.reset()
	c.start()
	var st := game.capture_state()
	game.apply_state(st)
	await _wait(0.3)
	_check(not c.active and c.level == 1 and get_tree().get_nodes_in_group("kulup").is_empty(), "kayıt yükleme dövüşü temizler, seviye kalır")
	if shot_mode:
		for i in [3, 4]:
			w = await _stand(c.marker.global_position + Vector3.UP * 0.1)
			c.start(i)
			await _until(func() -> bool: return c._count <= 0.0, 5.0)
			await _wait(1.6)
			await _shot("rakip%d" % i, c.ring + Vector3(4.2, 1.9, 0.6), w.global_position + Vector3(0, 1.1, -0.7))
			c.reset()
