extends Node
## --street-test: sokak hayatı. Yerleşim (sayı, kaldırımda olma, çakışma yok, saatler), sahnelerin kurulup
## kalkması, satıcılar (para, can, cepte simit, aranma), müzisyen ve bahşiş, sohbet, bank, park topu,
## hayvanlar (sevme, dostluk ödülü, besleme, araçtan kaçma), selam ve ipucu, silah sesinde dağılma,
## devrilen tezgâh, bardak oyunu (hilesizlik, bahis, kazanma, kaybetme, dört el) ve kayıt.
## --street-shot: ayrıca her sahnenin ekran görüntüsü.

var game: Game
var shot_mode := false
var _fails := 0
var st: StreetLife
var _cam: Camera3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[sokak-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


## Ekran görüntüsü: kamera at noktasına from noktasından bakar.
func _shot(name: String, from: Vector3, at: Vector3, fov := 50.0) -> void:
	if not shot_mode:
		return
	if _cam == null:
		_cam = Camera3D.new()
		add_child(_cam)
	_cam.fov = fov
	_cam.look_at_from_position(from, at)
	_cam.make_current()
	await _wait(0.4)
	await _grab(name)
	game.camera._cam.make_current()


func _grab(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://street_shot_%s.png" % name))


func _on_foot(pos: Vector3) -> void:
	var d := {"para": game.economy.money, "saat": game.daynight.hours, "istatistik": game.stats.duplicate(true), "sokak": st.get_state(),
		"aracta": false, "yaya_konum": pos}
	game.apply_state(d)
	game.walker.global_position = pos + Vector3.UP * 0.05
	await _wait(0.6)


func _sites(kind: String, sub := "") -> Array:
	return st.sites.filter(func(s: StreetLife.Site) -> bool: return s.kind == kind and (sub == "" or s.sub == sub))


## Oyuncuyu sahnenin önüne koyar ve kurulmasını bekler.
func _go(s: StreetLife.Site, front: float) -> void:
	await _on_foot(s.pos + s.face * front)
	for k in 12:
		if s.root:
			break
		await _wait(0.4)
	await _wait(0.2)


func _money(m: int) -> void:
	game.economy.money = m


func _run() -> void:
	st = game.street
	game.daynight.hours = 12.0
	game.snatch.wait = 9999.0
	game.cash_van.wait_hours = 99.0
	for c: Dictionary in game.daily.list:
		c.done = true
	game.cassettes.set_physics_process(false)
	await _wait(0.5)
	_placement()
	await _vendors()
	await _scenes()
	await _animals()
	await _greetings()
	await _cup()
	await _danger()
	_saving()
	print("[sokak-test] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- yerleşim

func _placement() -> void:
	var n := {}
	var curb_ok := true
	var near_ok := true
	var pts: Array = []
	for s in st.sites:
		n[s.kind] = int(n.get(s.kind, 0)) + 1
		if s.kind in ["satici", "sohbet", "bardak"]:
			var b := City.block_at(s.pos)
			var off := s.pos - StreetLife.block_mid(b)
			var m := maxf(absf(off.x), absf(off.z))
			curb_ok = curb_ok and m > 26.8 and m < 27.4 and minf(absf(off.x), absf(off.z)) <= 20.0
			for q: Vector3 in pts:
				near_ok = near_ok and q.distance_to(s.pos) > 2.9
			pts.append(s.pos)
	print("[sokak-test] sahneler: %s, hayvan %d" % [n, st.homes.size()])
	_check(int(n.get("satici", 0)) > 50 and int(n.get("sohbet", 0)) > 70 and int(n.get("bardak", 0)) == StreetData.CUP_BLOCKS.size(), "satici, sohbet ve bardak oyunu yerleri")
	_check(int(n.get("muzik", 0)) == 3 and int(n.get("bank", 0)) >= 6 and int(n.get("top", 0)) >= 2, "muzisyen, bank ve park topu yerleri")
	_check(curb_ok, "kaldirim sahneleri bordur tarafinda, koselerden uzak")
	_check(near_ok, "sahneler ust uste degil")
	var names := {}
	for h: Dictionary in st.homes:
		if int(h.friend) >= 0:
			names[int(h.friend)] = City.district_of_block(City.block_at(h.home)) == int(StreetData.FRIENDS[int(h.friend)][2])
	_check(names.size() == StreetData.FRIENDS.size() and not names.values().has(false), "%d adli hayvan kendi mahallesinde" % names.size())
	var busy := st._busy()
	var clear := true
	for q: Vector3 in pts:
		for e: Array in busy:
			clear = clear and Vector2(q.x - e[0].x, q.z - e[0].z).length() > float(e[1])
	_check(clear, "isaretlerin, kameralarin ve kasetlerin onu acik")
	_check(StreetLife.in_hours(0.5, Vector2(16, 1)) and not StreetLife.in_hours(2.0, Vector2(16, 1)) and StreetLife.in_hours(12.0, Vector2(6, 19)), "gece yarisini asan saatler")


# ---------------------------------------------------------------- satıcılar

func _vendors() -> void:
	var simit: StreetLife.Site = _sites("satici", "simit")[0]
	await _go(simit, 1.4)
	_check(simit.manned() and is_instance_valid(simit.cart), "simitci kuruldu")
	_check(st.act == "al" and game.hud.prompt.contains("Simit al"), "ipucu: %s" % game.hud.prompt)
	_money(100)
	game.walker.health = 50.0
	st.use()
	_check(game.economy.money == 90 and game.walker.health == 70.0 and st.simit == 0, "simit: 10 dolar, can 50 -> 70")
	game.walker.health = 100.0
	for k in 4:
		st.use()
	_check(st.simit == 3 and game.economy.money == 60, "can doluyken simit cebe girer (en cok 3)")
	_money(5)
	st.simit = 0
	st.use()
	_check(st.simit == 0 and game.economy.money == 5, "parasiz alinmaz")
	_money(500)
	game.wanted.add_heat(4.0, "")
	st.use()
	_check(st.simit == 0 and game.economy.money == 500, "aranirken satis yok")
	game.wanted.reset()
	var f := simit.face
	var r := f.cross(Vector3.UP)
	game.walker.global_position = simit.pos + f * 2.6 - r * 3.0
	await _shot("simit", simit.pos + f * 4.2 + r * 2.6 + Vector3.UP * 1.9, simit.pos + Vector3.UP * 0.9)
	for v: String in ["kestane", "balik", "cicek"]:
		if v == "kestane":
			game.daynight.hours = 18.0
		var s: StreetLife.Site = _sites("satici", v)[0]
		await _go(s, 1.4)
		_check(s.manned() and st.act == "al", "%s kuruldu" % v)
		game.walker.health = 20.0
		var m := game.economy.money
		st.use()
		var d: Dictionary = StreetData.VENDORS[v]
		_check(game.economy.money == m - int(d.fiyat) and game.walker.health == 20.0 + float(d.can), "%s: fiyat ve can" % v)
		f = s.face
		r = f.cross(Vector3.UP)
		game.walker.global_position = s.pos + f * 2.6 - r * 3.0
		await _shot(v, s.pos + f * 4.2 + r * 2.6 + Vector3.UP * 1.9, s.pos + Vector3.UP * 0.9)
	game.walker.health = 100.0
	_check(st.flower, "cicek elde")
	game.daynight.hours = 3.0
	await _on_foot(simit.pos + simit.face * 45.0)
	await _wait(1.5)
	_check(simit.root == null, "gece simitci yok")
	game.daynight.hours = 12.0


# ---------------------------------------------------------------- müzik, sohbet, bank, top

func _scenes() -> void:
	var mz: StreetLife.Site = _sites("muzik", "sokak_gitar")[0]
	for k in 60:
		if st._songs.size() == 2:
			break
		await _wait(0.5)
	_check(st._songs.size() == 2, "iki sokak muzigi bestelendi")
	await _go(mz, 2.0)
	_check(mz.manned() and mz.people.size() == 6 and mz.music.playing, "muzisyen caliyor, 5 dinleyici")
	_check(st.act == "bahsis", "bahsis ipucu")
	var m := game.economy.money
	var ap := int(Sfx.inst.counts.get("applause", 0))
	st.use()
	_check(game.economy.money == m - StreetLife.TIP and int(Sfx.inst.counts.get("applause", 0)) == ap + 1, "bahsis: para gitti, alkis caldi")
	for k in 4:  # duraklatma: müzik durur, sonra kaldığı yerden sürer (web'de ses düğümleri de denenir)
		print("[sokak-test] duraklat %d" % k)
		get_tree().paused = true
		await _wait(0.4 + k * 0.5)
		get_tree().paused = false
		await _wait(0.4)
	_check(mz.music.playing, "duraklatmadan sonra muzik suruyor")
	game.walker.global_position = mz.pos - mz.face * 3.0
	await _wait(0.8)
	var side := mz.face.cross(Vector3.UP)
	await _shot("muzik", mz.pos + mz.face * 4.0 + side * 4.5 + Vector3.UP * 2.2, mz.pos + mz.face * 1.2 + Vector3.UP * 0.8)
	await _shot("gitar", mz.pos + mz.face * 2.3 + side * 1.0 + Vector3.UP * 1.4, mz.pos + Vector3.UP * 0.9)
	var bank: StreetLife.Site = _sites("bank")[0]
	await _go(bank, 2.5)
	_check(bank.root != null and bank.people[0]._visual.emote == "sit", "bankta oturan var")
	side = bank.face.cross(Vector3.UP)
	game.walker.global_position = bank.pos + bank.face * 6.0
	await _shot("bank", bank.pos + bank.face * 2.4 + side * 2.2 + Vector3.UP * 1.3, bank.pos + Vector3.UP * 0.6)
	await _shot("bank_yan", bank.pos + side * 3.6 + Vector3.UP * 0.9, bank.pos + Vector3.UP * 0.6)
	await _fps(mz)
	var ch: StreetLife.Site = _sites("sohbet").filter(func(s: StreetLife.Site) -> bool: return s.count == 3)[0]
	await _go(ch, 3.0)
	ch.t = 0.0
	await _wait(0.3)
	_check(ch.people.size() == 3 and ch.people.any(func(p: Pedestrian) -> bool: return StreetKit.said(p) != ""), "ucu sohbet ediyor")
	side = ch.face.cross(Vector3.UP)
	await _shot("sohbet", ch.pos - ch.face * 3.6 + side * 1.5 + Vector3.UP * 1.8, ch.pos + Vector3.UP * 1.3)
	var done := false
	for s: StreetLife.Site in _sites("top"):
		await _on_foot(s.pos + Vector3(0, 0, 30.0))
		for k in 10:
			if s.root:
				break
			await _wait(0.4)
		if s.ball == null:
			continue
		done = true
		var from := s.from
		var kicks := int(Sfx.inst.counts.get("ball", 0))
		await _wait(2.2)
		_check(int(Sfx.inst.counts.get("ball", 0)) > kicks and s.from != from, "top elden ele geciyor")
		await _shot("top", s.root.position + Vector3(3.2, 1.7, 3.2), s.root.position + Vector3.UP * 0.5)
		# araya gir
		for k in 200:
			if s.t < -0.3 and s.t > -0.5:
				break
			await get_tree().physics_frame
		var t0 := s.t
		game.walker.global_position = Vector3(s.ball.global_position.x, City.CURB_H + 0.05, s.ball.global_position.z)
		await get_tree().physics_frame
		await get_tree().physics_frame
		_check(s.t > t0, "oyuncu pasi kesti")
		break
	_check(done, "park sahnesi bulundu")


## Meydanda sokak hayatı varken ve yokken kare hızı (yalnızca görüntülü çalıştırmada).
func _fps(s: StreetLife.Site) -> void:
	if not shot_mode:
		return
	var old := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _go(s, 6.0)
	await _wait(3.0)
	var out := []
	for on: bool in [true, false]:
		st.enabled = on
		if not on:
			st.reset()
			await _wait(1.0)
		var n := Engine.get_frames_drawn()
		await _wait(3.0)
		out.append("%d FPS (%d kisi)" % [(Engine.get_frames_drawn() - n) / 3.0, st.people_count()])
	print("[sokak-test] meydan: sokak hayatiyla %s, onsuz %s" % out)
	st.enabled = true
	DisplayServer.window_set_vsync_mode(old)


# ---------------------------------------------------------------- hayvanlar

func _animal(h: Dictionary) -> StreetAnimal:
	await _on_foot(h.home)
	for k in 10:
		if is_instance_valid(h.node):
			break
		await _wait(0.3)
	return h.node


func _beside(a: StreetAnimal) -> void:
	a.state = "dur"
	a._t = 30.0
	game.walker.global_position = a.global_position + a.along * 1.1 + Vector3.UP * 0.05
	await _wait(0.15)


func _animals() -> void:
	game.daynight.hours = 12.0
	var named: Array = st.homes.filter(func(h: Dictionary) -> bool: return int(h.friend) >= 0)
	var cat := await _animal(named[0])
	await _beside(cat)
	_check(st.act == "sev" and st.prompt == "E: Pamuk: sev", "kedi ipucu: %s" % st.prompt)
	var m := game.economy.money
	var n := int(game.stats["hayvan_sev"])
	_check(st.near_blips(game.walker.global_position).size() >= 1, "taninmamis dost mini haritada")
	st.use()
	_check(st.friends == [0] and game.economy.money == m + 50 and int(game.stats["hayvan_sev"]) == n + 1, "Pamuk: ilk sevgide 50 dolar")
	await _wait(2.5)
	await _beside(cat)
	st.use()
	_check(st.friends.size() == 1 and game.economy.money == m + 50, "ikinci sevgide odul yok")
	var side := cat.along.cross(Vector3.UP)
	await _wait(2.3)
	cat._model.rotation.y = 0.6
	await _shot("kedi", cat.global_position + Vector3(0.9, 0.75, 1.5), cat.global_position + Vector3.UP * 0.2, 40.0)
	cat.state = "otur"
	cat._t = 30.0
	await _wait(0.8)
	await _shot("kedi_otur", cat.global_position + Vector3(0.9, 0.6, 1.5), cat.global_position + Vector3.UP * 0.2, 40.0)
	_check(side.length() > 0.9, "yon")
	# araç yaklaşınca kaçar, ezilmez
	cat.state = "dur"
	cat._t = 30.0
	var car := Vehicle.new()
	car.configure("sedan")
	var dir := cat.along
	for d: Vector3 in [cat.along, -cat.along, side, -side]:  # önü duvarsız olan yönden gelsin
		var eye := cat.global_position + Vector3.UP * 0.9
		if Combat.ray(game.get_world_3d(), eye - d * 18.0, eye, [game.walker.get_rid()], 1).is_empty() \
				and Combat.ray(game.get_world_3d(), eye - d * 18.0 + d.cross(Vector3.UP) * 1.2, eye, [game.walker.get_rid()], 1).is_empty() \
				and Combat.ray(game.get_world_3d(), eye - d * 18.0 - d.cross(Vector3.UP) * 1.2, eye, [game.walker.get_rid()], 1).is_empty():
			dir = d
			break
	car.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), cat.global_position - dir * 16.0 + Vector3.UP * 0.8)
	game.add_child(car)
	car.linear_velocity = dir * 14.0
	var fled := false
	for k in 60:
		await get_tree().physics_frame
		fled = fled or cat.fleeing()
	_check(fled, "kedi gelen aractan kacti")
	car.queue_free()
	var dog := await _animal(named.filter(func(h: Dictionary) -> bool: return h.dog)[0])
	await _beside(dog)
	st.simit = 1
	await _wait(0.1)
	_check(st.act == "besle", "kopege simit ipucu")
	await _shot("kopek", dog.global_position + Vector3(1.4, 1.0, 1.9), dog.global_position + Vector3.UP * 0.35, 42.0)
	st.use()
	_check(st.simit == 0 and dog.follow_t > 80.0, "kopek simidi yedi")
	await _wait(2.5)
	game.walker.global_position += dog.along * 12.0
	await _wait(3.5)
	_check(dog.global_position.distance_to(game.walker.global_position) < 3.0, "kopek pesinden geldi (%.1f m)" % dog.global_position.distance_to(game.walker.global_position))
	# hepsini bul
	st.friends.assign(range(StreetData.FRIENDS.size()).filter(func(i: int) -> bool: return i != dog.friend))
	await _beside(dog)
	m = game.economy.money
	st.use()
	_check(st.friends.size() == StreetData.FRIENDS.size() and game.economy.money == m + 50 + StreetLife.FRIENDS_ALL, "butun dostlar: buyuk odul")


# ---------------------------------------------------------------- selam, ipucu

func _greetings() -> void:
	var p := game.peds.spawn_walking(StreetLife.sidewalk(Vector2i(6, 8), 0, 0.0, 1.8)[0])
	await _on_foot(p.global_position + Vector3(0, 0, 1.2) if is_instance_valid(p) else Vector3.ZERO)
	await _wait(0.2)
	game.walker.global_position = p.global_position + p.facing() * 1.2
	await _wait(0.1)
	_check(st.act == "selam", "yayaya selam ipucu (%s, %s)" % [st.act, st.prompt])
	st._hint_cd = 99.0
	st.flower = false
	st.use()
	var target := st.act_node
	var at := p.global_position
	await _wait(1.0)
	_check(StreetKit.said(p) != "" and p.global_position.distance_to(at) < 0.4, "yaya durup karsilik verdi: %s" % StreetKit.said(p))
	await _wait(2.6)
	_check(p.pause_t <= 0.0 and p.global_position.distance_to(at) > 0.4, "sonra yoluna devam etti")
	_check(target != null, "selamlanan kisi")
	st.flower = true
	game.clear_waypoint()
	game.walker.global_position = p.global_position + p.facing() * 1.2
	await _wait(0.1)
	_check(st.prompt == "E: Çiçeği ver", "cicek ipucu")
	st.use()
	_check(not st.flower and game.has_waypoint and st.last_hint != "", "cicek karsiligi kaset ipucu: %s" % st.last_hint)
	var best := INF
	for q in game.cassettes.spots:
		best = minf(best, Vector2(q.x - game.waypoint.x, q.z - game.waypoint.z).length())
	_check(best < 0.5, "hedef noktasi bir kasetin uzerinde")
	game.clear_waypoint()


# ---------------------------------------------------------------- bardak oyunu

func _cup() -> void:
	game.daynight.hours = 12.0
	var s: StreetLife.Site = _sites("bardak")[0]
	await _go(s, 1.5)
	_check(s.manned() and st.act == "bardak", "bardakci kuruldu")
	var w := game.walker
	_money(1000)
	await _shot("bardak_disari", s.pos + s.face * 3.6 + s.face.cross(Vector3.UP) * 2.4 + Vector3.UP * 1.9, s.pos + Vector3.UP * 0.9)
	st.use()
	_check(st.playing() and not w.controls_enabled and game.camera.focus_on, "oyuna oturuldu")
	await _wait(0.9)
	_check(game.camera._cam.global_position.distance_to(s.cup.view_xf().origin) < 0.1, "kamera masada")
	_check(st.start_round() and game.economy.money == 950, "bahis 50")
	await _wait(0.9)
	_check(s.cup._ball.visible, "bilye gosterildi")
	await _grab("bardak_bilye")
	await _wait(1.0)
	_check(not s.cup._ball.visible, "bilye bardagin altinda")
	# bilye karıştırma boyunca hep aynı bardakla gider
	var same := true
	for k in 600:
		if s.cup.state != "karistir":
			break
		var c := s.cup._cups[s.cup.ball_cup].position
		same = same and Vector2(c.x - s.cup._ball.position.x, c.z - s.cup._ball.position.z).length() < 0.001
		await get_tree().physics_frame
	_check(same and s.cup.state == "sec", "hilesiz karistirildi")
	await _wait(0.2)
	await _grab("bardak_sec")
	s.cup.pick(s.cup.place[s.cup.ball_cup])
	_check(s.cup.won and game.economy.money == 1050 and s.cup.bet() == 100, "bildi: +50, yeni bahis 100")
	await _wait(0.6)
	await _grab("bardak_sonuc")
	await _wait(1.7)
	_check(st.start_round() and game.economy.money == 950, "ikinci el, bahis 100")
	await _to_pick(s)
	s.cup.pick((int(s.cup.place[s.cup.ball_cup]) + 1) % 3)
	_check(not s.cup.won and game.economy.money == 950 and s.cup.bet() == 50, "bilemedi: bahis gitti, bahis 50'ye indi")
	_check(int(game.stats["bardak_kazanc"]) == -50, "istatistik")
	await _wait(2.2)
	st.start_round()
	await _wait(0.3)
	st._leave_cup()
	_check(game.economy.money == 950 and w.visible and w.controls_enabled and not game.camera.focus_on, "yarim kalan elin bahsi geri geldi")
	await _wait(0.7)
	st.use()
	for k in 4:
		st.start_round()
		await _to_pick(s)
		s.cup.pick(s.cup.place[s.cup.ball_cup])
		await _wait(2.2)
	await _wait(0.4)
	_check(game.economy.money == 950 + 750 and not st.playing() and not s.manned(), "dort el: +750, bardakci kacti")
	await _wait(0.5)
	_check(game.camera._cam.position.length() < 6.0 and game.camera._cam.rotation.length() < 0.01, "kamera eski yerinde")


func _to_pick(s: StreetLife.Site) -> void:
	for k in 1500:
		if s.cup == null or s.cup.state == "sec":
			return
		await get_tree().physics_frame


# ---------------------------------------------------------------- tehlike

func _danger() -> void:
	var mz: StreetLife.Site = _sites("muzik", "sokak_saz")[0]
	await _go(mz, 2.0)
	_check(mz.manned(), "saz calan kuruldu")
	var folk := mz.people.duplicate()
	game.walker.global_position = mz.pos + mz.face * 12.0 + Vector3.UP * 0.05
	await _wait(0.3)
	game.arsenal.current = 0
	game.arsenal.mag[0] = 5
	game.arsenal.fire(mz.pos + Vector3.UP * 40.0)
	await _wait(0.5)
	var ran := folk.all(func(p: Pedestrian) -> bool: return not p.posted and game.peds.peds.has(p))
	_check(ran and not mz.music.playing and mz.people.is_empty(), "silah sesi: herkes kacti, muzik sustu")
	game.clear_waypoint()
	var s: StreetLife.Site = _sites("satici", "simit")[1]
	await _go(s, 6.0)
	_check(s.manned(), "ikinci simitci kuruldu")
	var along := s.face.cross(Vector3.UP)
	if along.dot(s.pos - StreetLife.block_mid(City.block_at(s.pos))) < 0.0:
		along = -along  # bloğun ortasından köşeye doğru gidilir: arada lamba yok
	var at := Transform3D(Basis.looking_at(along, Vector3.UP), s.pos - along * 11.0 + Vector3.UP * 0.6)
	var d := {"para": 500, "saat": 12.0, "aracta": true, "arac_konum": at, "sokak": st.get_state()}
	game.apply_state(d)
	for k in 12:
		if s.root:
			break
		await _wait(0.3)
	for c in game.traffic.cars:
		if is_instance_valid(c) and c.global_position.distance_to(s.pos) < 30.0:
			c.queue_free()
	game.player.place(at)  # yükleme aracı kaldırımdan yola taşır; buradan doğrudan tezgâha
	await _wait(0.3)
	var start := s.cart.global_position
	game.player.linear_velocity = along * 13.0
	await _wait(1.6)
	_check(s.tipped and s.cart.global_position.distance_to(start) > 0.5, "tezgah devrildi (%.1f m)" % s.cart.global_position.distance_to(start))
	_check(not s.manned(), "simitci kacti")
	_check(game.wanted.heat > 0.0, "tezgah devirmek suc")
	await _shot("devrik", s.cart.global_position + Vector3(4, 2.5, 4), s.cart.global_position)
	game.wanted.reset()
	Weather.rain = 0.0
	var sites := _sites("sohbet")
	Weather.rain = 0.9
	_check(not st._open_now(sites[0]) and st._open_now(_sites("satici", "simit")[3]), "yagmurda sohbet yok, satici var")
	Weather.rain = 0.0


func _saving() -> void:
	st.friends.assign([2, 5])
	st.simit = 2
	st.flower = true
	var d: Dictionary = game.capture_state()
	st.set_state({})
	_check(st.friends.is_empty() and st.simit == 0 and not st.flower, "bos kayit")
	st.set_state(d["sokak"])
	_check(st.friends == [2, 5] and st.simit == 2 and st.flower, "kayit geri yuklendi")
	st.set_state({"dost": [1, 1, 99, -2], "simit": 50})
	_check(st.friends == [1] and st.simit == 3, "bozuk kayit duzeltildi")
	_check(game.menu.stats_text().contains("Sokak dostları: 1/18"), "istatistik satiri")
