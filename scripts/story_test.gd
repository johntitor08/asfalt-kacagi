extends Node
## --story-test: hikâye modu. Yerler boş ve ulaşılır mı, konuşma ekranı, on bölümün baştan sona oynanması (ışınlanarak),
## başarısızlık ve sürdürme, peşe düşen araçlar, iki son, öteki işlerle ilişki, çevrimiçi, kayıt.
## --story-shot: yalnızca görüntüler: kişiler, konuşma, telefon, takip, deniz, harita, seçim.

const FINGERPRINT := "88cdc321"

var game: Game
var story: Story
var shot_mode := false
var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[story-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _shot(n: String) -> void:
	if not shot_mode:
		return
	for k in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://story_shot_%s.png" % n))
	print("[story-test] goruntu: %s" % n)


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


func _no_police() -> void:
	game.wanted.reset()
	game.sea.patrol.clear()
	_clear_traffic()


func _foot(at: Vector3, st := {}, money := 1000) -> OnFoot:
	story.enabled = true
	game.apply_state({"aracta": false, "para": money, "yaya_konum": at + Vector3.UP * 0.1, "hikaye": st})
	await _frames(15)
	_clear_traffic()
	return game.walker


func _drive(type: String, xf: Transform3D, st := {}, more := {}) -> Vehicle:
	story.enabled = true
	var d := {"aracta": true, "arac_tur": type, "para": 1000, "arac_konum": xf, "hikaye": st}
	d.merge(more)
	game.apply_state(d)
	await _frames(40)
	_clear_traffic()
	return game.player


func _road(a: Vector2i, b: Vector2i, along: float) -> Transform3D:
	var dir := (game.city.node_pos(b) - game.city.node_pos(a)).normalized()
	return Transform3D(Basis.looking_at(dir, Vector3.UP), game.city.lane_point(a, b, along) + Vector3.UP * 0.9)


## Yürüyeni oraya koyar.
func _go(at: Vector3) -> void:
	var w := game.walker
	w.global_position = at + Vector3.UP * 0.1
	w.velocity = Vector3.ZERO
	w.reset_physics_interpolation()
	await _frames(25)


func _near(key: String) -> Vector3:
	return story.loc(key) + Vector3(-1.8, 0, 0.6)


## Açık konuşmayı E ile bitirir; döner: söz sayısı.
func _talk(pick := 0) -> int:
	var n := 0
	var guard := 0
	while story.talk.open and guard < 400:
		guard += 1
		if story.talk.choosing():
			await _frames(30)
			await _tap("weapon_%d" % (pick + 1))
		else:
			var i := story.talk._i
			await _tap("talk")
			if story.talk._i != i:
				n += 1
	await _frames(3)
	return n


func _start_chapter(c: int, choice := "") -> void:
	await _foot(story.loc(StoryData.CHAPTERS[c].yer) + Vector3(-1.8, 0, 0.6), {"bolum": c, "son": choice})
	await _tap("talk")
	await _talk()


func _run() -> void:
	story = game.story
	await _frames(30)
	_clear_traffic()
	if shot_mode:
		await _shots()
	else:
		for t: Callable in [_places, _talking, _ch1, _ch2, _ch3, _ch4, _ch5, _ch6, _ch7, _ch8, _ch9, _ch10, _chase.bind(1, "hatch"), _chase.bind(9, "sedan"), _chase.bind(9, "hatch"), _failing, _others, _saving]:
			await t.call()
	print("[story-test] SONUC: %s" % ("TAMAM" if _fails == 0 else "%d HATA" % _fails))
	get_tree().quit(1 if _fails else 0)


# ---------------------------------------------------------------- yerler ve veriler

func _places() -> void:
	_check(StoryData.CHAPTERS.size() == 10, "on bolum var")
	var space := game.get_world_3d().direct_space_state
	var keys := {}
	for c: Dictionary in StoryData.CHAPTERS:
		keys[c.yer] = true
		for s: Dictionary in c.asama:
			if s.has("yer") and s.yer != "@arac":
				keys[s.yer] = true
			for k: Array in s.get("kisiler", []):
				keys[k[1]] = true
			for k: String in s.get("yerler", []):
				keys[k] = true
			_check(story.has_method("_do_" + s.t) or story.has_method("_begin_" + s.t), "asama turu tanimli: %s" % s.t)
			for l: Array in (s.get("metin", []) as Array) + (s.get("metin_teslim", []) as Array) + (s.get("metin_para", []) as Array):
				if not StoryData.PEOPLE.has(l[0]) or String(l[1]).length() > 130:
					_check(false, "soz kisa ve kisisi tanimli: %s" % l[1])
			for g: Array in s.get("bekci", []):
				_free_spot(space, StoryData.side(game.city, g[0], g[1], g[2], g[3]), "bekci %s" % c.ad)
	for k: String in keys:
		var p := story.loc(k)
		if k.begins_with("deniz"):
			_check(game.sea._clear(p) and p.x > City.SEA_X + 60.0, "kasa acik denizde: %s" % k)
		elif k != "ada_iskele" and k != "pist_dag":
			_free_spot(space, p, k)


func _free_spot(space: PhysicsDirectSpaceState3D, p: Vector3, what: String) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.5
	q.shape = cap
	q.transform = Transform3D(Basis(), p + Vector3.UP * 1.05)
	q.collision_mask = 1
	var hits := space.intersect_shape(q, 4)
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 1.5, 1))
	var gap := 99.0 if down.is_empty() else absf((down.position as Vector3).y - p.y)
	var name_ := "" if hits.is_empty() else String((hits[0].collider as Node).name)
	_check(hits.is_empty() and gap < 0.3, "yer bos ve zeminde: %s (%s, zemin farki %.2f)" % [what, name_, gap])


# ---------------------------------------------------------------- konuşma

func _talking() -> void:
	await _foot(_near("nermin"))
	_check(story.giver.visible and is_instance_valid(story.npcs.get("nermin")), "ilk bolumun kisisi yerinde")
	_check(story.prompt.contains("Nermin Usta") and story.prompt.contains("1/10"), "E onerisi: %s" % story.prompt)
	_check(story.blips().size() == 1, "haritada hikaye isareti")
	await _tap("talk")
	var t := story.talk
	_check(t.open and game.game_state == "story" and not game.walker.controls_enabled and not game.hud.visible, "konusma acildi, kontroller kapali")
	await _frames(20)
	_check(t._text.visible_characters > 0 and t._text.visible_characters < t._text.text.length(), "soz harf harf yaziliyor")
	_check(game.camera.focus_on, "kamera konusana dondu")
	await _tap("talk")
	_check(t._text.visible_characters < 0 and t._i == 0, "ilk E sozu tamamlar")
	await _tap("talk")
	_check(t._i == 1, "ikinci E sonraki soze gecer")
	await _tap("cancel_mission")
	await _frames(3)
	_check(not t.open and game.game_state == "play" and game.walker.controls_enabled and game.hud.visible and not game.camera.focus_on, "Backspace konusmayi gecti, oyun suruyor")
	_check(story.active and story.stage == 0 and story.has_target, "bolum basladi (giris gecilince iptal olmadi)")
	await _tap("cancel_mission")
	_check(not story.active and story.resume < 0 and story.last_end == "basarisiz", "Backspace bolumu birakir")
	# ilk telefon
	await _foot(Vector3(400, 0.2, 400))
	await _frames(800)
	_check(t._radio_box.visible and t._radio_name.text.contains("NERMİN"), "baslamamis oyuncuyu Nermin Usta arar")
	await _foot(Vector3(400, 0.2, 400), {"bolum": 2})
	await _frames(800)
	_check(not t._radio_box.visible, "baslamis oyuncuyu aramaz")
	# konuşurken ölmek
	await _foot(_near("nermin"))
	await _tap("talk")
	game.walker.health = 0.0
	game.walker.is_destroyed = true
	await _frames(5)
	_check(not t.open and not story.active and game.game_state == "dead", "konusurken olunce konusma kapandi (%s)" % game.game_state)
	await _frames(500)  # hastaneden çıkış
	_check(game.game_state == "play", "hastaneden cikildi")


# ---------------------------------------------------------------- bölümler

func _done(n: int, pay: int, before: int) -> void:
	await _frames(5)
	_check(story.chapter == n and not story.active and story.last_end == "tamam" and game.economy.money >= before + pay, "%d. bolum bitti (+%d; bolum %d, para %d, %s)" % [n, pay, story.chapter, game.economy.money, story.last_end])


func _ch1() -> void:
	await _start_chapter(0)
	_check(story.active and story.st.t == "konus" and story.objective.contains("Tamer"), "1: Tamer'i bul")
	await _go(_near("tamer"))
	_check(story.prompt.contains("Tamer"), "1: Tamer bekliyor")
	await _tap("talk")
	var n := await _talk()
	_check(n >= 4 and story.stage == 1 and story.time_left > 170.0, "1: zarf alindi, sure basladi")
	# bağlantı: iki nokta arası sürülecek süre yeterli mi?
	var d := story.loc("tamer").distance_to(story.loc("nermin"))
	_check(story.time_left * 10.0 > d * 1.4, "1: sure yeterli (%.0f m)" % d)
	await _go(_near("nermin"))
	await _tap("talk")
	await _talk()
	await _done(1, 500, 1000)
	_check(story.offered() and story.giver_pos().distance_to(story.loc("nermin")) < 0.1, "siradaki bolum sunuldu")


func _ch2() -> void:
	await _start_chapter(1)
	_check(story.st.t == "kov" and is_instance_valid(story.suspect), "2: minibus kaciyor")
	var v := story.suspect
	var p0 := v.global_position
	await _frames(240)
	_check(v.global_position.distance_to(p0) > 15.0, "2: minibus ilerliyor (%.0f m)" % v.global_position.distance_to(p0))
	v.health = 20.0
	await _frames(5)
	_check(story.st.t == "al" and story.suspect == null and not v.controls_enabled, "2: minibus durdu")
	await _frames(60)
	await _go(story.target_pos + Vector3(0, 0, 1.0))
	_check(story.prompt == "E: Al", "2: sayfalar alinabilir (%s)" % story.prompt)
	await _tap("talk")
	await _frames(5)
	_check(story.st.t == "konus" and game.wanted.stars >= 2, "2: polis pesinde (%d yildiz)" % game.wanted.stars)
	await _go(_near("nermin"))
	_check(story.prompt == "" and story.objective.contains("polisi atlat"), "2: yildizla konusulmaz")
	_no_police()
	await _frames(5)
	await _tap("talk")
	await _talk()
	await _done(2, 800, 1000)


func _ch3() -> void:
	await _start_chapter(2)
	_check(story.st.t == "catis" and story.guards.size() == 4 and game.arsenal.owned[0] and game.arsenal.reserve[0] >= 48, "3: dort bekci, tabanca verildi")
	await _go(story.loc("depo") + Vector3(0, 0, 25))
	_check(not story.guards.any(func(g: Gangster) -> bool: return g.hostile), "3: bekciler nobette, henuz fark etmedi")
	for g: Gangster in story.guards.duplicate():
		_down(g)
		await _frames(2)
	await _frames(5)
	_check(story.st.t == "al" and story.resume == 1, "3: bekciler bitti, kontrol noktasi")
	# burada bırakınca kasadan sürer
	await _tap("cancel_mission")
	await _frames(130)
	_check(not story.active and story.resume == 1 and story.giver_pos().distance_to(story.loc("depo")) < 0.1, "3: kontrol noktasi isaretlendi")
	_no_police()
	await _go(_near("depo"))
	_check(story.prompt.contains("sürdür"), "3: surdurme onerisi")
	await _tap("talk")
	await _frames(3)
	_check(story.active and story.st.t == "al", "3: bolum kasadan surdu")
	await _tap("talk")
	await _frames(5)
	_check(story.st.t == "konus" and not story.talk.radio_queue.is_empty(), "3: kasa alindi, telefon caliyor")
	await _frames(80)
	_check(story.talk._radio_box.visible and story.talk._radio_name.text.contains("telefonda"), "3: telefon kutusu gorunuyor")
	await _go(_near("hidir"))
	await _tap("talk")
	await _talk()
	await _done(3, 1100, 1000)


func _down(g: Gangster) -> void:
	g.take_hit(999.0, g.global_position + Vector3.FORWARD)


func _ch4() -> void:
	await _start_chapter(3)
	_check(story.st.arac == "tekne" and story.objective.contains("tekneye bin"), "4: once tekneye binilecek (%s)" % story.objective)
	await _frames(5)
	_check(story.target_pos.distance_to(game.sea.spot_xf(0).origin) < 60.0, "4: tekne gosteriliyor")
	await _drive("motorboat", Transform3D(Basis(), Marina.ISLAND_DOCK + Vector3(-60, 0.6, 0)), {"bolum": 3}, {})
	_check(game.player.boat != null, "4: tekne suda")
	story.begin()
	await _talk()
	_check(story.st.t == "git" and story.objective.contains("Martı Adası"), "4: adaya git")
	game.player.global_position = Marina.ISLAND_DOCK + Vector3(-8, 0.4, 0)
	await _frames(5)
	_check(story.st.t == "al" and story.resume == 1, "4: adaya varildi")
	await _foot(_near("ada"), {"bolum": 3, "devam": 1})
	_check(story.giver_pos().distance_to(story.loc("hidir")) < 0.1, "4: surdurme Kaptan Hidir'dan")
	story.begin()
	await _frames(20)
	_check(story.prompt == "E: Al", "4: kutu kulubenin onunde (%s)" % story.prompt)
	await _tap("talk")
	await _frames(5)
	_check(story.st.t == "konus" and game.wanted.stars >= 2, "4: sahil polisi")
	_no_police()
	await _go(_near("hidir"))
	await _tap("talk")
	await _talk()
	await _done(4, 1300, 1000)


func _ch5() -> void:
	await _drive("sedan", _road(Vector2i(11, 12), Vector2i(10, 12), 40.0), {"bolum": 4})
	story.begin()
	await _talk()
	_check(story.st.t == "izle" and is_instance_valid(story.suspect) and story.suspect.see_through == (is_instance_valid(story.suspect.driver)), "5: Tamer yola cikti")
	var me := game.player
	var t := 0
	var worst := 0.0
	while story.active and story.st.t == "izle" and t < 9000:
		# oyuncu hep 45 m geride: rotanın gerisinden ışınlanarak izler
		if t % 30 == 0 and is_instance_valid(story.suspect):
			var back := story.suspect.global_basis.z * 45.0
			me.place(Transform3D(me.global_basis, story.suspect.global_position + Vector3(back.x, 0.5, back.z)))
		worst = maxf(worst, story.suspicion)
		await get_tree().physics_frame
		t += 1
	_check(story.active and story.st.t == "sahne", "5: bulusmaya varildi (%d sn, suphe %.2f, %s)" % [t / 60, worst, story.last_end])
	_check(t > 30 * 60 and t < 150 * 60, "5: takip suresi uygun")
	await _frames(10)
	_check(story.talk.open and is_instance_valid(story.npcs.get("cevat")) and is_instance_valid(story.npcs.get("tamer")), "5: Cevat ve Tamer konusuyor")
	await _talk()
	_check(not story.npcs.has("cevat"), "5: sahne bitince gittiler")
	_check(not story.talk.radio_queue.is_empty() or story.talk._radio_t > 0.0, "5: son telefon bolum bitince kesilmedi")
	await _done(5, 1200, 1000)
	# çok yaklaşınca fark edilir
	await _drive("sedan", _road(Vector2i(11, 12), Vector2i(10, 12), 40.0), {"bolum": 4})
	story.begin()
	await _talk()
	for k in 600:
		if not story.active:
			break
		if k % 20 == 0 and is_instance_valid(story.suspect):
			var b := story.suspect.global_basis.z * 9.0
			game.player.place(Transform3D(game.player.global_basis, story.suspect.global_position + Vector3(b.x, 0.5, b.z)))
		await get_tree().physics_frame
	_check(not story.active and story.last_end == "basarisiz" and story.chapter == 4, "5: cok yaklasinca fark edildi")


func _ch6() -> void:
	await _start_chapter(5)
	await _frames(5)
	_check(story.st.t == "catis" and story.guards.size() == 5 and story.guards.all(func(g: Gangster) -> bool: return g.hostile), "6: saldiranlar dusmanca")
	var hp := game.walker.health
	await _frames(360)
	_check(is_instance_valid(game.walker) and (game.walker.health < hp or game.walker.is_down), "6: ates ediyorlar (%.0f -> %.0f)" % [hp, game.walker.health if is_instance_valid(game.walker) else 0.0])
	_check(is_instance_valid(game.walker) and not game.walker.is_destroyed, "6: alti saniyede oldurmuyorlar")
	for g: Gangster in story.guards.duplicate():
		_down(g)
	await _frames(5)
	_check(story.st.t == "bindir", "6: Nermin Usta alinacak")
	await _drive("sedan", _road(Vector2i(10, 12), Vector2i(11, 12), 50.0), {"bolum": 5, "devam": 1})
	story.begin()
	await _frames(40)
	_check(story.st.t == "git" and is_instance_valid(game.player.rider) == game.player.see_through and not is_instance_valid(story.npcs.get("nermin")), "6: Nermin Usta arabada")
	var t := 0
	while story.pursuers.size() < 2 and t < 2400:
		game.player.controls_enabled = false
		await get_tree().physics_frame
		t += 1
	_check(story.pursuers.size() >= 1, "6: pesindekiler geldi (%d arac, %d sn)" % [story.pursuers.size(), t / 60])
	await _frames(600)
	var near := story._pursuer_near(game.player)
	_check(near < 60.0 or story.pursuers.is_empty() or not story.active, "6: yaklastilar (%.0f m)" % near)
	_check(game.wanted.stars == 0, "6: takipciler aranma getirmedi")
	if story.active:
		game.player.health = 100.0
		for v: Vehicle in story.pursuers.duplicate():
			v.health = 10.0
		await _frames(3)
		_check(story.pursuers.is_empty() and story.objective != "", "6: hurdaya donenler birakti")
		story._pursuers_left = 0
		game.player.place(_road(Vector2i(2, 13), Vector2i(1, 13), 30.0))
		game.player.controls_enabled = true
		await _frames(90)
	_check(story.active and story.st.t == "konus" and not is_instance_valid(game.player.rider), "6: siginaga varildi, yolcu indi (%s)" % story.last_end)
	await _frames(5)
	await _tap("talk")
	await _talk()
	await _done(6, 1700, 1000)


func _ch7() -> void:
	await _foot(_near("selin"), {"bolum": 6})
	await _frames(5)
	_check(not game.air.licence, "7: lisans yok")
	await _tap("talk")
	await _talk()
	await _frames(5)
	_check(story.st.t == "git" and story.has_pilot() and game.air.licensed(), "7: Selin yaninda, lisans sorulmuyor")
	var heli: Vehicle = game.air.helis[0]
	_check(is_instance_valid(heli) and story.target_pos.distance_to(heli.global_position) < 2.0, "7: helikopter pistte ve isaretli")
	if is_instance_valid(heli):
		await _go(heli.global_position + Vector3(-3.0, -0.6, 0.4))
		await _tap("interact")
		await _frames(150)
		_check(game.player == heli and game.wanted.stars == 0 and is_instance_valid(heli.rider), "7: lisanssiz binildi, polis gelmedi")
		Input.action_press("handbrake")
		await _frames(420)
		Input.action_release("handbrake")
		_check(heli.air.flying(), "7: havalandi")
		_check(is_instance_valid(heli.rider) == heli.see_through, "7: Selin yan koltukta")
		heli.place(Transform3D(Basis(), Helipads.PADS[2][0] + Vector3(0, 3.0, 0)))
		await _frames(2)
		_check(story.objective.contains("Piste in"), "7: inmesi isteniyor (%s)" % story.objective)
		Input.action_press("sprint")
		await _frames(300)
		Input.action_release("sprint")
		_check(story.st.t == "konus", "7: Karcam'a inildi")
	await _foot(_near("dag"), {"bolum": 6})
	story.active = true
	story._enter(1)
	await _frames(20)
	await _tap("talk")
	await _talk()
	await _done(7, 1700, 1000)


func _ch8() -> void:
	await _start_chapter(7)
	await _frames(5)
	_check(story.st.t == "catis" and story.guards.size() == 4, "8: dagda catisma")
	for g: Gangster in story.guards.duplicate():
		_down(g)
	await _frames(40)
	_check(story.st.t == "bindir" and story.resume == 1, "8: Yusuf alinacak")
	var truck: Vehicle
	for c in game.abandoned:
		if is_instance_valid(c) and c.type == "pickup":
			truck = c
	_check(truck != null and truck.global_basis.y.y > 0.95 and game.walker.global_position.distance_to(truck.global_position) < 60.0, "8: kamyonet yolda duruyor")
	if truck:
		await _go(truck.global_position - truck.global_basis.x * 2.2 + Vector3.DOWN * 0.5)
		await _tap("interact")
		await _frames(150)
		_check(game.player == truck and game.wanted.stars == 0, "8: kamyonete binildi, hirsizlik sayilmadi (%d)" % game.wanted.stars)
		truck.place(_road(Vector2i(49, 4), Vector2i(48, 4), 26.0))
		await _frames(60)
		_check(story.st.t == "git" and is_instance_valid(truck.rider) == truck.see_through, "8: Yusuf bindi")
		story._pursuers_left = 0
		truck.place(_road(Vector2i(31, 6), Vector2i(30, 6), 45.0))
		await _frames(60)
		_check(story.st.t == "konus" and story.st.kim == "yusuf", "8: Mercan'a varildi")
		await _frames(10)
		await _tap("talk")
		await _talk()
		await _done(8, 2000, 1000)


func _ch9() -> void:
	await _drive("motorboat", Transform3D(Basis(), story.loc("deniz1") + Vector3(-40, 0.6, 0)), {"bolum": 8})
	story.begin()
	await _talk()
	_check(story.st.t == "topla" and story.crates.size() == 4 and story.blips().size() == 5, "9: dort kasa denizde")
	for k in 4:
		var p := story.target_pos
		game.player.global_position = Vector3(p.x - 5.0, 0.5, p.z)
		game.player.linear_velocity = Vector3.ZERO
		await _frames(4)
	_check(story.st.t == "konus" and story.st.kim == "aras" and story.crates.is_empty(), "9: kasalar toplandi")
	await _foot(_near("aras_rihtim"), {"bolum": 8})
	story.active = true
	story._enter(2)
	await _frames(20)
	await _tap("talk")
	await _talk()
	await _done(9, 2400, 1000)
	# süre biterse
	await _drive("motorboat", Transform3D(Basis(), story.loc("deniz1") + Vector3(-40, 0.6, 0)), {"bolum": 8})
	story.begin()
	await _talk()
	story.time_left = 0.05
	await _frames(8)
	_check(not story.active and story.crates.is_empty() and story.chapter == 8, "9: sure dolunca basarisiz, kasalar silindi")


## Son bölüm; pick 0: teslim, 1: para.
func _last(pick: int, money: int) -> void:
	await _start_chapter(9)
	_check(story.st.t == "kov" and story.suspect.type == "sport", "10: Cevat'in arabasi")
	await _frames(60)
	story.suspect.health = 10.0
	await _frames(5)
	_check(story.st.t == "yakala" and is_instance_valid(story.npcs.get("cevat")), "10: Cevat yaya kaciyor")
	var n: StoryNpc = story.npcs["cevat"]
	await _go(n.global_position + Vector3(70, 0.2, 0))
	_check(story.active and not n.thief_run, "10: uzaktayken arabasinin basinda bekliyor")
	await _go(n.global_position + Vector3(30, 0.2, 0))
	await _go(n.global_position - (n._goal - n.global_position).normalized() * 12.0 + Vector3.UP * 0.2)  # kaçtığı yönün tersi
	var p0 := n.global_position
	await _frames(90)
	_check(n.global_position.distance_to(p0) > 3.0 and story.st.t == "yakala", "10: kosuyor (%.0f m, %s, yerde %s, %.1f m, %s)" % [n.global_position.distance_to(p0), story.st.get("t", "-"), n.is_down, n.global_position.distance_to(game.walker.global_position), story.last_end])
	await _go(n.global_position + Vector3(1.0, 0.2, 0))
	await _frames(40)
	for k in 8:
		if story.st.get("t", "") == "yakala":
			await _go(n.global_position + Vector3(0.9, 0.2, 0))
	_check(story.st.get("t", "") == "secim" and story.talk.open, "10: yakalandi, secim (%s)" % story.st.get("t", story.last_end))
	await _talk(pick)
	await _frames(5)
	_check(story.ending == StoryData.CHOICES[pick] and story.st.get("t", "") == "konus", "10: secim: %s" % story.ending)
	if pick == 1:
		_check(game.economy.money >= money + StoryData.BRIBE and game.wanted.stars >= 3, "10: para alindi, polis pesinde")
	else:
		_check(game.wanted.stars == 0 and game.economy.money < money + StoryData.BRIBE, "10: teslim edildi, para yok")
	_no_police()
	await _go(_near("nermin"))
	_check(is_instance_valid(story.npcs.get("yusuf")), "10: Yusuf da garajda")
	await _tap("talk")
	_check(story.talk._text.text == StoryData.CHAPTERS[9].asama[3]["metin_" + story.ending][0][1], "10: sona uygun konusma")
	await _talk()
	await _done(10, 3000, money)


func _ch10() -> void:
	await _last(0, 1000)
	var got := false
	for g: Array in game.garage.slots:
		for s: Variant in g:
			got = got or (s is Dictionary and s.tur == "sport" and int(s.mod.motor) == 3)
	_check(got, "10: Yusuf'un arabasi garajda")
	_check(story.finished() and not story.offered() and story.blips().is_empty() and story.menu_text().contains("teslim"), "hikaye bitti, isaret kalkti (%s)" % story.menu_text())
	await _frames(5)
	_check(not story.giver.visible, "bitince yeni bolum yok")
	await _last(1, 1000)
	_check(story.menu_text().contains("para"), "ikinci son")


## Kovalama, sıradan bir arabayla ve orta karar bir sürücüyle kazanılabiliyor mu?
func _chase(c: int, type: String) -> void:
	await _drive(type, _road(Vector2i(8, 8), Vector2i(8, 9), 30.0), {"bolum": c})
	story.begin()
	await _talk()
	var v := story.suspect
	var me := game.player
	me.place(Transform3D(v.global_basis, v.global_position + v.global_basis.z * 60.0))
	me.linear_velocity = v.linear_velocity
	var ai := RacerAI.new()
	ai.setup(me, game.city, story._nodes[0], story._nodes[1])
	ai.skill = 0.9
	ai.set_route(story.sai.route.duplicate(), game.city.node_pos(story._nodes[0]), 2.8)
	ai.racing = true
	me.add_child(ai)
	me.ai = ai
	var t := 0
	var near := INF
	var far := 0.0
	var touch := -1
	while story.active and story.st.t == "kov" and t < 12000:
		if t % 60 == 0:
			for k in range(ai.route.size(), story.sai.route.size()):
				ai.route.append(story.sai.route[k])
		var d := me.global_position.distance_to(v.global_position)
		near = minf(near, d)
		far = maxf(far, d)
		if d < 8.0 or ai.idx > story.sai.idx:  # yanına geldi ya da önüne geçti
			touch = t / 60
			break
		await get_tree().physics_frame
		t += 1
	_check(touch >= 0 and touch < StoryData.CHAPTERS[c].asama[0].sure * 0.75, "%d: %s ile yetisilebiliyor (%d. sn, en yakin %.0f m, en uzak %.0f m)" % [c + 1, type, touch, near, far])
	_check(story.active and story.st.t == "kov" and v.health > 60.0, "%d: arac kendi kendine durmadi (can %.0f)" % [c + 1, v.health if is_instance_valid(v) else 0.0])
	if story.active:
		story.fail("")


# ---------------------------------------------------------------- ötekiler

func _failing() -> void:
	# kovalanan araç uzaklaşınca
	await _start_chapter(1)
	await _frames(5)
	await _go(Vector3(60, 0.2, 60) if story.suspect.global_position.distance_to(Vector3(60, 0, 60)) > 500.0 else Vector3(980, 0.2, 980))
	var t := 0
	while story.active and t < 1500:
		await get_tree().physics_frame
		t += 1
	_check(not story.active and story.last_end == "basarisiz" and story.suspect == null, "uzaklasan minibus kacti (%d sn)" % (t / 60))
	# oyuncu ölünce
	await _start_chapter(2)
	await _frames(5)
	game.walker.health = 0.0
	game._on_walker_died()
	await _frames(5)
	_check(not story.active and story.guards.is_empty() and story.chapter == 2, "olunce bolum basarisiz, ilerleme durur")
	await _frames(500)
	# tutuklanınca
	await _start_chapter(2)
	game._on_busted()
	await _frames(5)
	_check(not story.active, "tutuklaninca bolum basarisiz")
	await _frames(500)
	# yeni oyun / başka kayıt yüklenince artık kalmaz
	await _start_chapter(2)
	var gs := story.guards.duplicate()
	await _foot(Vector3(400, 0.2, 400), {"bolum": 3})
	_check(not story.active and not gs.any(func(g: Variant) -> bool: return is_instance_valid(g)) and story.chapter == 3, "kayit yuklenince adamlar silindi")


func _others() -> void:
	await _start_chapter(0)
	_check(story.active, "bolum suruyor")
	_check(game.saves.block_reason().contains("Hikâye"), "bolumde kayit yok: %s" % game.saves.block_reason())
	_check(game.sea.busy() != "" and game.home.enter_block() != "" and game.vigilante._block_reason() != "", "deniz/hava isleri, ev ve kanun kacagi avi kapali")
	await _frames(5)
	_check(not game.race._can_offer(), "yaris sunulmuyor")
	await _tap("cancel_mission")
	_check(game.saves.block_reason() == "", "bitince kayit acik (%s)" % game.saves.block_reason())
	# başka iş sürerken hikâye başlamaz
	await _foot(_near("nermin"))
	game.missions.active = true
	await _tap("talk")
	_check(not story.active and not story.talk.open, "gorev surerken hikaye baslamaz (%s)" % story.block())
	game.missions.active = false
	game.online.active = true
	await _frames(3)
	_check(not story.giver.visible and story.blips().is_empty() and story.prompt == "", "cevrimicinde hikaye gizli")
	game.online.active = false
	# arabayla yanaşıp konuşmak
	await _drive("sedan", _road(Vector2i(10, 12), Vector2i(11, 12), 50.0))
	await _frames(5)
	_check(story.prompt.contains("Nermin"), "arabadan da konusulur (%s, %.1f m, hiz %.1f, %s, cevrimici %s, %s, cd %.1f)" % [story.prompt, game.player.global_position.distance_to(story.giver_pos()), game.player.linear_velocity.length(), game.game_state, game.online.active, story.active, story._cd])
	await _tap("talk")
	_check(story.talk.open and not game.player.controls_enabled, "arabada konusma")
	await _talk()
	_check(story.active and game.player.controls_enabled, "kontroller geri geldi")
	_check("%08x" % game.city.fingerprint() == FINGERPRINT, "sehrin izi degismedi")


func _saving() -> void:
	await _foot(Vector3(400, 0.2, 400), {"bolum": 5, "son": "", "devam": 1})
	var d: Dictionary = game.capture_state()
	_check(int(d.hikaye.bolum) == 5 and int(d.hikaye.devam) == 1, "ilerleme kayda girdi")
	d.erase("hikaye")
	game.apply_state(d)
	await _frames(5)
	_check(story.chapter == 0 and story.resume == -1, "eski kayit: hikaye bastan")
	story.set_state({"bolum": 99, "devam": 7})
	_check(story.finished() and story.resume == -1, "bozuk kayit sinirlandi")
	story.set_state({"bolum": 5, "devam": 0})
	_check(story.resume == -1, "kontrol noktasi olmayan asama bastan baslar")


# ---------------------------------------------------------------- görüntüler

func _cam(at: Vector3, look: Vector3) -> Camera3D:
	var c := Camera3D.new()
	c.fov = 45.0
	game.add_child(c)
	c.global_position = at
	c.look_at(look)
	c.make_current()
	return c


func _shots() -> void:
	game.daynight.hours = 11.0
	var w := await _foot(_near("nermin"))
	# kişiler yan yana
	var base := story.loc("nermin") + Vector3(0, 0, 0)
	var dir := (game.city.node_pos(Vector2i(11, 12)) - game.city.node_pos(Vector2i(10, 12))).normalized()
	var out := (game.city.road_projection(base) - base) * Vector3(1, 0, 1)
	out = out.normalized()
	var line: Array = []
	var k := 0
	story.enabled = false
	for kim: String in StoryData.PEOPLE:
		if kim == "sen":
			continue
		var n := StoryNpc.make(game.city, kim, base + dir * (k * 1.3 - 3.9))
		game.add_child(n)
		n.stand(n.position, out)
		n._visual.rotation.y = atan2(-out.x, -out.z)
		line.append(n)
		k += 1
	await _frames(30)
	w.visible = false
	game.hud.visible = false
	var c := _cam(base + out * 7.5 + Vector3.UP * 1.5, base + Vector3.UP * 1.1)
	await _frames(5)
	await _shot("kisiler")
	c.queue_free()
	game.camera._cam.make_current()
	for n: Node in line:
		n.queue_free()
	w.visible = true
	game.hud.visible = true
	await _foot(_near("nermin"))
	await _frames(40)
	await _shot("isaret")
	await _tap("talk")
	await _frames(100)
	await _shot("konusma")
	await _tap("talk")
	await _tap("talk")
	await _frames(100)
	await _shot("konusma_sen")
	await _tap("cancel_mission")
	await _frames(50)
	await _shot("bolum")
	# telefon + harita
	await _foot(_near("depo"), {"bolum": 2, "devam": 1})
	story.begin()
	await _frames(30)
	await _shot("kasa")
	await _tap("talk")
	await _frames(110)
	await _shot("telefon")
	game.map.open()
	await _frames(20)
	await _shot("harita")
	game.map.close()
	# takip
	await _drive("sedan", _road(Vector2i(11, 12), Vector2i(10, 12), 40.0), {"bolum": 4})
	story.begin()
	await _talk()
	await _frames(150)
	await _shot("takip")
	story.sai.idx = story.sai.route.size() - 1
	story._next()
	await _frames(100)
	await _shot("sahne")
	await _talk()
	# çatışma
	await _start_chapter(5)
	await _frames(120)
	await _shot("catisma")
	# helikopter pisti
	await _foot(_near("selin"), {"bolum": 6})
	await _frames(40)
	await _tap("talk")
	await _frames(100)
	await _shot("selin")
	# deniz
	await _drive("motorboat", Transform3D(Basis.looking_at(Vector3.RIGHT), story.loc("deniz1") + Vector3(-22, 0.6, 3)), {"bolum": 8})
	story.begin()
	await _talk()
	await _frames(30)
	await _shot("kasalar")
	# seçim
	await _foot(_near("aras"), {"bolum": 9})
	story.active = true
	story._enter(1)
	await _frames(5)
	var cv: StoryNpc = story.npcs["cevat"]
	await _go(cv.global_position + Vector3(1.2, 0.2, 0))
	await _frames(60)
	while story.talk.open and not story.talk.choosing():
		await _tap("talk")
	await _frames(20)
	await _shot("secim")
	await _talk(0)
	game.daynight.hours = 22.0
	await _go(_near("nermin"))
	await _frames(40)
	await _tap("talk")
	await _frames(90)
	await _shot("son")
	await _talk()
	await _frames(40)
	await _shot("bitti")
