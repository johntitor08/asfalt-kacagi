extends Node
## --soygun-test: Büyük Soygun. Krokiler (ulaşılabilirlik, bekçi rotaları), adresler, plan panosu, üç hazırlık,
## baştan sona sessiz bir soygun (yürüyerek, kasa kadranı ve ganimetle), fark edilme (bekçi, kamera, ses, ceset),
## baskın ve polis, kaçış aracı, yakalanma, kayıt.
## --soygun-shot: yalnızca görüntüler.

const FINGERPRINT := "88cdc321"

var game: Game
var heist: Heist
var shot_mode := false
var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[soygun-test] %s %s" % ["OK  " if ok else "HATA", what])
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
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://soygun_shot_%s.png" % n))
	print("[soygun-test] goruntu: %s" % n)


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


## Yeni bir oyun: oyuncu verilen yerde yaya. extra: kayda eklenecek alanlar.
func _foot(at: Vector3, hour := 22.0, extra := {}) -> OnFoot:
	var d := {"aracta": false, "para": 1000, "yaya_konum": at + Vector3.UP * 0.1, "saat": hour}
	d.merge(extra)
	game.apply_state(d)
	await _frames(15)
	_clear_traffic()
	return game.walker


## Hedefin içine doğrudan girer.
func _enter(i: int, mode := 0, hacker := 0, driver := 0, gear := false) -> OnFoot:
	await _foot(heist.marker.global_position, 22.0, {"soygun": {"kez": [1, 1, 1], "ekipman": gear}})
	heist.target_i = i
	heist.mode = mode
	heist.hacker = hacker
	heist.driver = driver
	var r := heist.start()
	if r != "":
		_check(false, "soygun baslamadi: " + r)
	heist.enter_now()
	await _frames(3)
	return game.walker


func _still_guards() -> void:
	for g in heist.crew:
		g.route = []
		g.process_mode = Node.PROCESS_MODE_DISABLED


## Kroki yolundan yürüyerek gider.
func _walk(to: Vector3, near := 0.5, limit := 1500) -> bool:
	var w := game.walker
	for k in limit:
		if not is_instance_valid(w) or w.is_destroyed:
			return false
		if Vector2(to.x - w.global_position.x, to.z - w.global_position.z).length() < near:
			w.auto_input = Vector2.ZERO
			return true
		var path := heist.site.path(w.global_position, to)
		var aim := to
		if path.size() > 2:
			aim = path[1]
		var d := aim - w.global_position
		game.camera.yaw = atan2(-d.x, -d.z)
		w.auto_input = Vector2(0, -1)
		await _frames(1)
	w.auto_input = Vector2.ZERO
	return false


func _run() -> void:
	heist = game.heist
	game.daily.set_process(false)  # günlük görev ödülü pay hesabına karışmasın
	game.daily.set_physics_process(false)
	await _frames(30)
	_clear_traffic()
	if shot_mode:
		await _shots()
	else:
		var only := ""  # --soygun-parca=seen,loud: yalnız o bölümler
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--soygun-parca="):
				only = arg.substr(15)
		for t: Callable in [_plans, _places, _board, _preps, _quiet, _seen, _bot, _loud, _escape, _busted, _saving]:
			if only != "" and not only.split(",").has(String(t.get_method()).substr(1)):
				continue
			await t.call()
			Input.action_release("talk")
			heist.reset()
	print("[soygun-test] SONUC: %s" % ("TAMAM" if _fails == 0 else "%d HATA" % _fails))
	get_tree().quit(1 if _fails else 0)


# ---------------------------------------------------------------- krokiler ve adresler

func _plans() -> void:
	for i in HeistData.TARGETS.size():
		var t: Dictionary = HeistData.TARGETS[i]
		var s := HeistSite.new()
		s.build(i)
		add_child(s)
		var bad := []
		for r: String in s.rows:
			if r.length() != s.size.x:
				bad.append("satir boyu %d" % r.length())
		for x in s.size.x:
			for y in s.size.y:
				if (x == 0 or y == 0 or x == s.size.x - 1 or y == s.size.y - 1) and not "#EB".contains(s.at(Vector2i(x, y))):
					bad.append("dis duvar acik %d,%d" % [x, y])
		if s.front == Vector3.ZERO or s.back == Vector3.ZERO or s.vault.x < 0 or s.desk.x < 0:
			bad.append("kapi, kasa ya da masa yok")
		for r: Array in t.bekci:
			for k in r.size():
				if HeistSite.BLOCKS_WALK.contains(s.at(r[k])) or s.path(s.center(r[k]), s.center(r[(k + 1) % r.size()])).size() < 2:
					bad.append("bekci yolu %s" % r[k])
		for k: Array in t.kamera:
			if s.at(k[0]) != ".":
				bad.append("kamera yeri %s" % k[0])
		if s.path(s.front, s.back).is_empty() or s.path(s.front, s.vault_front).is_empty():
			bad.append("kapidan kasaya yol yok")
		if s.path(s.front, s.center(s.desk)).size() < 3:
			bad.append("masaya yol yok")
		_check(bad.is_empty(), "%s krokisi duzgun %s" % [t.ad, bad])
		var locked := 0
		var open := 0
		for l in s.loot:
			var ok := _reach(s, l.cell)
			if ok:
				open += 1
			else:
				locked += 1
		s.open_vault()
		var lost := s.loot.filter(func(l: Dictionary) -> bool: return not _reach(s, l.cell)).size()
		_check(open >= 5 and locked >= 3 and lost == 0, "%s: %d parca disarida, %d parca kasada, kasa acilinca hepsine ulasiliyor (%d eksik), toplam %s" % [t.ad, open, locked, lost, Economy.fmt(HeistData.total(i))])
		var spawn_seen := false
		for r: Array in t.bekci:
			if s.center(r[0]).distance_to(s.back) < 7.0 and s.sight(s.center(r[0]), s.back):
				spawn_seen = true
		_check(not spawn_seen, "%s: arka kapinin dibinde bekci yok" % t.ad)
		s.free()
	_check(HeistData.total(0) < HeistData.total(1) and HeistData.total(1) < HeistData.total(2), "hedefler gittikce degerleniyor")


## Ganimetin yanındaki bir hücreye ön kapıdan yürünebiliyor mu?
func _reach(s: HeistSite, c: Vector2i) -> bool:
	for d in HeistSite.SIDES:
		if s.at(c + d) in [".", "D"] and not s._grid.get_id_path(s.cell_of(s.front), c + d).is_empty():
			return true
	return false


func _places() -> void:
	_check("%08x" % game.city.fingerprint() == FINGERPRINT, "sehrin izi degismedi")
	var spots := {"Zula": heist.marker.global_position}
	for i in 3:
		spots[HeistData.TARGETS[i].ad] = heist.door_pos(i)
	var want := {"Zula": City.SANAYI, "Altın Han Kuyumcusu": City.CARSI, "Gümrük Antreposu": City.LIMAN, "Kule Bank": City.MERKEZ}
	for n: String in spots:
		var p: Vector3 = spots[n]
		_check(game.city.district_at(p) == want[n], "%s dogru semtte" % n)
		var near := []
		for e: Array in game.street._busy():
			var q: Vector3 = e[0]
			var d := Vector2(p.x - q.x, p.z - q.z).length()
			if d > 0.5 and d < 7.0:
				near.append("%.1f m" % d)
		for h: Dictionary in game.street.homes:
			if Vector2(p.x - h.home.x, p.z - h.home.z).length() < 5.0:
				near.append("hayvan")
		for st in game.street.sites:
			if Vector2(p.x - st.pos.x, p.z - st.pos.z).length() < 5.0:
				near.append(st.kind)
		for q: Vector3 in game.metro.pillars:
			if Vector2(p.x - q.x, p.z - q.z).length() < 5.0:
				near.append("sutun")
		_check(near.is_empty(), "%s cevresi bos %s" % [n, near])
		var q2 := PhysicsShapeQueryParameters3D.new()
		var sh := SphereShape3D.new()
		sh.radius = 0.45
		q2.shape = sh
		q2.transform.origin = p + Vector3.UP * 0.9
		q2.collision_mask = 1
		_check(game.get_world_3d().direct_space_state.intersect_shape(q2).is_empty(), "%s isaretinde durulabiliyor" % n)


# ---------------------------------------------------------------- pano ve hazırlık

func _board() -> void:
	var w := await _foot(heist.marker.global_position, 14.0)
	await _frames(5)
	_check(heist.open and game.hud._shop.visible and game.hud._shop.text.contains("PLAN PANOSU"), "Zula'da pano aciliyor")
	var gun := game.arsenal.current
	await _tap("weapon_1")
	_check(heist.target_i == 0, "ilk soygundan once yalniz ilk hedef secilir")
	await _tap("weapon_2")
	_check(heist.mode == 1 and game.arsenal.current == gun, "2 yaklasimi degistirir, silah degismez")
	await _tap("weapon_2")
	await _tap("weapon_3")
	await _tap("weapon_4")
	await _tap("weapon_4")
	_check(heist.mode == 0 and heist.hacker == 1 and heist.driver == 2 and is_equal_approx(heist.cut(), 0.18), "ekip seciliyor, pay %%%d" % roundi(heist.cut() * 100.0))
	_check(game.hud._shop.text.contains("%82") or game.hud._shop.text.contains("Rüzgâr Meltem"), "panoda ekip yaziyor")
	game.wanted.add_heat(1.5, "")
	await _frames(2)
	_check(heist.start() != "" and heist.state == "bos", "aranirken baslamaz")
	game.wanted.reset()
	w.global_position += Vector3(8, 0, 0)
	await _frames(3)
	_check(not heist.open, "uzaklasinca pano kapanir")


func _preps() -> void:
	# keşif
	var w := await _foot(heist.marker.global_position, 14.0)
	await _frames(3)
	await _tap("weapon_5")
	_check(heist.state == "hazirlik" and heist.prep == "kesif" and game.hud._objective.visible, "5 kesfi baslatir")
	_check(heist.target().distance_to(heist.door_pos(0)) < 0.1, "GPS hedefin kapisina gider")
	w.global_position = heist.door_pos(0) + Vector3(3, 0.1, 0)
	await _frames(roundi(Heist.SCOUT_TIME * 60.0) + 20)
	_check(heist.scouted[0] and heist.state == "bos", "kesif tamamlaniyor")
	_check(heist.start_prep("kesif") != "", "ayni kesif iki kez yapilmaz")
	# ekipman
	w = await _foot(heist.marker.global_position, 14.0)
	await _frames(3)
	await _tap("plan_6")
	_check(heist.prep == "ekipman" and heist.guards.size() == 3 and is_instance_valid(heist.pack), "6 ekipman isini baslatir, uc adam bekliyor")
	_check(game.city.district_at(heist.pack.global_position) in [City.LIMAN, City.SANAYI], "canta Liman ya da Sanayi'de")
	w.global_position = heist.pack.global_position + Vector3.UP * 0.1
	await _frames(4)
	_check(heist.pack.has_meta("alindi") and heist.target().distance_to(heist.marker.global_position) < 0.1, "canta alindi, GPS Zula'ya doner")
	_check(heist.guards.all(func(g: Gangster) -> bool: return is_instance_valid(g)), "adamlar yerinde")
	w.global_position = heist.marker.global_position + Vector3.UP * 0.1
	await _frames(4)
	_check(heist.gear and heist.state == "bos", "ekipman Zula'da")
	_check(game.wanted.stars == 0, "ekipman isi aranma getirmez")
	# kaçış aracı
	w = await _foot(heist.marker.global_position, 14.0)
	await _frames(3)
	await _tap("plan_7")
	_check(heist.prep == "arac" and heist.target() == Vector3.INF, "7 arac isini baslatir")
	w.queue_free()
	game.walker = null
	game._spawn_player_car(Transform3D(Basis(), game.city.lane_point(Heist.SPOT[0], Heist.SPOT[1], City.BLOCK * 0.5)), Color.RED, 100.0, false, null, "sedan")
	await _frames(40)
	_check(heist.car_prep.is_empty(), "sedan sayilmaz")
	game.player.queue_free()
	game.player = null
	game._spawn_player_car(Transform3D(Basis(), game.city.lane_point(Heist.SPOT[0], Heist.SPOT[1], City.BLOCK * 0.5)), Color.GREEN, 100.0, false, null, "sport", {"motor": 2})
	await _frames(60)
	_check(heist.car_prep.get("renk") == Color.GREEN and is_instance_valid(game.walker) and heist.state == "bos", "spor araba teslim edildi, oyuncu yaya")
	# iptal
	heist.start_prep("ekipman")
	await _frames(2)
	await _tap("cancel_mission")
	_check(heist.state == "bos" and heist.pack == null and heist.guards.is_empty(), "Backspace isi birakir")


# ---------------------------------------------------------------- sessiz soygun, baştan sona

func _quiet() -> void:
	var w := await _foot(heist.marker.global_position, 14.0, {"soygun": {"ekipman": true}})
	await _frames(3)
	heist.hacker = 2
	await _tap("talk")
	_check(heist.state == "yol" and heist.goal.visible, "E soygunu baslatir")
	_check(game.saves.block_reason() != "" or not game.saves.enabled, "soygunda kayit kapali")
	w.global_position = heist.goal.global_position + Vector3.UP * 0.1
	await _frames(3)
	_check(heist.prompt.contains("Arka kapıdan"), "kapida giris yazisi")
	await _tap("talk")
	_check(heist.state == "yol", "gunduz sessiz giris yok")
	game.daynight.hours = 23.0
	await _tap("talk")
	await _frames(45)
	_check(heist.inside() and heist.site.holds(game.walker.global_position), "gece iceri girildi")
	_check(not game.hud._map.visible and heist.ui.visible, "kat plani mini haritanin yerinde")
	_check(not heist.site.cams_on() and not heist.gear and heist.easy, "Nalan kameralari kapatti, ekipman kullanildi")
	_still_guards()
	for g in heist.crew:
		g.global_position = heist.site.center(Vector2i(1, 2 + heist.crew.find(g)))  # vitrinlerin arkasına çekilir
		g._visual.rotation.y = 0.0
	w = game.walker
	_check(await _walk(heist.site.vault_front), "arka kapidan kasaya yuruyerek varildi")
	_check(w.global_position.y > -0.3 and w.global_position.y < 0.5, "zeminde yuruyor (y %.2f)" % w.global_position.y)
	await _frames(2)
	_check(heist.prompt.contains("Kasayı"), "kasa yazisi")
	await _tap("talk")
	var dial := heist.ui.dial
	_check(dial.active and dial.need == 2, "kadran acildi, ekipmanla 2 pim")
	var before := dial.done
	for k in 200:
		if not dial.in_zone():
			break
		await _frames(1)
	await _tap("talk")
	_check(dial.active and dial.done == maxi(before - 1, 0), "dilim disinda basmak pim oturtmaz")
	for n in 2:
		for k in 600:
			if absf(wrapf(dial.angle - dial.zone, -PI, PI)) < dial.half * 0.5:
				break
			await _frames(1)
		await _tap("talk")
	_check(heist.site.vault_open and not dial.active, "kasa acildi")
	await _frames(90)
	var gold := -1
	for k in heist.site.loot.size():
		if heist.site.loot[k].kind == "a":
			gold = k
	var beside: Vector3 = heist.site.path(w.global_position, heist.site.loot[gold].pos)[-1]
	_check(await _walk(beside, 0.35), "acik kapidan kasanin icine girildi")
	await _frames(2)
	var k0 := heist.loot_near(w.global_position)
	Input.action_press("talk")
	await _frames(20)
	_check(heist.hold_t > 0.05 and heist.bag == 0, "E basili tutulunca halka doluyor")
	await _frames(roundi(heist.take_time(maxi(k0, 0)) * 60.0) + 10)
	Input.action_release("talk")
	_check(heist.bag > 0 and heist.site.loot[k0].taken, "ganimet cantada: %s, agirlik %d" % [Economy.fmt(heist.bag), roundi(heist.bag_load)])
	var got := heist.bag
	_check(not heist.alarm and game.wanted.stars == 0, "alarm calmadi")
	_check(await _walk(heist.site.back, 0.5), "kasadan arka kapiya yuruyerek donuldu")
	await _frames(2)
	_check(heist.prompt.contains("Dışarı çık"), "cikis yazisi")
	await _tap("talk")
	await _frames(45)
	_check(heist.state == "kacis" and game.walker.global_position.distance_to(heist.door_pos(0)) < 2.0 and heist.site == null, "disari cikildi, ic mekan silindi")
	_check(game.wanted.stars == 0 and game.hud._map.visible, "sessiz cikis: yildiz yok, mini harita geri geldi")
	_check(heist.target().distance_to(heist.marker.global_position) < 0.1, "GPS Zula'yi gosterir")
	var money := game.economy.money
	game.walker.global_position = heist.marker.global_position + Vector3.UP * 0.1
	await _frames(4)
	var net := roundi(got * 0.86)
	_check(game.economy.money - money == net and heist.last_end == "vurgun", "pay odendi: %s (%%14 Nalan'in)" % Economy.fmt(net))
	_check(heist.times[0] == 1 and heist.unlocked(1) and not heist.unlocked(2), "siradaki hedef acildi")
	_check(int(game.stats.temiz_soygun) == 1 and int(game.stats.buyuk_soygun) == 1, "istatistik: temiz soygun")
	_check(heist.start() != "", "ayni yer hemen yeniden soyulmaz")


# ---------------------------------------------------------------- fark edilme

func _seen() -> void:
	var w := await _enter(1, 0)
	heist.site.cams_off = INF
	var g: HeistGuard = heist.crew[0]
	heist._in_t = 99.0
	for o in heist.crew:
		o.route = []
		if o != g:
			o.global_position = heist.site.center(Vector2i(18, 6))
			o.process_mode = Node.PROCESS_MODE_DISABLED
	# bekçi (16,9)'da batıya bakar
	g.global_position = heist.site.center(Vector2i(14, 9))
	g._visual.rotation.y = atan2(1.0, 0.0)
	w.global_position = heist.site.center(Vector2i(16, 9))
	await _frames(50)
	_check(g.facing().x < -0.9 and g.sus < 0.05 and not heist.alarm, "arkasindakini gormez")
	await _frames(2)
	_check(heist.takedown_target(w.global_position) == null, "3 m uzaktan etkisizlestirilmez")
	w.global_position = heist.site.center(Vector2i(7, 5))
	await _frames(30)
	_check(g.sus < 0.3, "koni disinda kusku dolmaz (%.2f)" % g.sus)
	# rafın arkası
	g.global_position = heist.site.center(Vector2i(7, 11))
	w.global_position = heist.site.center(Vector2i(3, 11))
	g._visual.rotation.y = atan2(1.0, 0.0)
	await _frames(30)
	_check(not heist.site.sight(g.global_position, w.global_position) and g.sus < 0.05, "raf gorusu keser")
	# önünde
	w.global_position = heist.site.center(Vector2i(9, 4))
	g.global_position = heist.site.center(Vector2i(14, 4))
	g._visual.rotation.y = atan2(1.0, 0.0)
	await _frames(25)
	_check(g.sus > 0.2 and not heist.alarm, "onunde kusku doluyor (%.2f), hemen alarm yok" % g.sus)
	w.global_position = heist.site.center(Vector2i(16, 13))
	await _frames(60)
	_check(g.sus < 0.3 and not heist.alarm, "saklaninca kusku azaliyor (%.2f)" % g.sus)
	# ses
	g.heard = Vector3.INF
	g.sus = 0.0
	g.global_position = heist.site.center(Vector2i(12, 9))
	var from := g.global_position
	heist.noise(heist.site.center(Vector2i(8, 8)), 30.0)
	await _frames(90)
	_check(g.global_position.distance_to(from) > 2.0 and not heist.alarm, "sesi duyan bekci bakmaya gidiyor")
	await _frames(400)
	_check(g.heard == Vector3.INF, "bir sey bulamayinca vazgeciyor")
	# etkisizleştirme ve ceset
	g._visual.rotation.y = atan2(1.0, 0.0)
	w.global_position = g.global_position + Vector3(1.3, 0, 0)
	await _frames(3)
	_check(heist.prompt.contains("etkisizleştir"), "arkadan yaklasinca yazi cikiyor")
	await _tap("talk")
	_check(not g.up() and not heist.alarm and game.wanted.stars == 0, "bekci bayildi, alarm yok")
	await _frames(400)
	_check(not g.up(), "bayilan bekci kalkmiyor")
	var b: HeistGuard = heist.crew[1]
	b.process_mode = Node.PROCESS_MODE_INHERIT
	b.global_position = g.global_position + Vector3(4, 0, 0)
	b._visual.rotation.y = atan2(1.0, 0.0)
	w.global_position = heist.site.center(Vector2i(22, 13))
	await _frames(20)
	_check(heist.alarm, "yerde yatani goren alarm verir")
	# kamera
	w = await _enter(1, 0)
	_still_guards()
	for o in heist.crew:
		o.global_position = heist.site.center(Vector2i(18, 6))
	w.global_position = heist.site.center(Vector2i(16, 4))
	await _frames(2)
	_check(heist.site.cams_on(), "bilisimci yoksa kameralar acik")
	await _frames(400)
	_check(heist.alarm, "kamera onunde duran yakalanir")
	w = await _enter(1, 0)
	_still_guards()
	for o in heist.crew:
		o.global_position = heist.site.center(Vector2i(1, 2))
	w.global_position = heist.site.center(heist.site.desk + Vector2i(0, 1))
	await _frames(3)
	_check(heist.prompt.contains("Kameraları"), "guvenlik masasi yazisi")
	await _tap("talk")
	_check(heist.hacked and not heist.site.cams_on(), "masadan kameralar kapandi")
	# silah sesi
	get_tree().call_group("gunfire_listeners", "on_gunfire", w.global_position, 0.7)
	await _frames(4)
	_check(heist.alarm and game.wanted.stars == 0, "silah sesi alarm getirir")
	# kapıda beklemek: girer girmez yakalanılmaz
	for i in 3:
		w = await _enter(i, 0)
		await _frames(420)
		_check(not heist.alarm, "%s: arka kapida 7 sn durunca yakalanilmiyor (kusku %.2f)" % [HeistData.TARGETS[i].ad, heist.suspicion()])
	# rotalar: bekçiler dolaşıyor
	for i in 3:
		w = await _enter(i, 0)
		w.process_mode = Node.PROCESS_MODE_DISABLED
		for o in heist.crew:
			o.target = null
		heist.set_physics_process(false)
		var start := heist.crew.map(func(o: HeistGuard) -> Vector3: return o.global_position)
		var far := []
		far.resize(heist.crew.size())
		far.fill(0.0)
		for k in 40:
			await _frames(45)
			for o in heist.crew.size():
				far[o] = maxf(far[o], heist.crew[o].global_position.distance_to(start[o]))
		_check(far.min() > 3.0 and heist.crew.all(func(o: HeistGuard) -> bool: return absf(o.global_position.y) < 0.4), "%s: %d bekci rotasini yuruyor (en az %.1f m)" % [HeistData.TARGETS[i].ad, far.size(), far.min()])
		heist.set_physics_process(true)


# ---------------------------------------------------------------- oynanış: bekçileri arkadan avlayan bot

## Bekçiler ve rotalar canlıyken bot içeri girer, herkesi arkadan etkisizleştirip kasaya varır.
func _bot() -> void:
	for i in 3:
		var note := []
		var won := false
		for n in 8:
			var t := await _bot_run(i, n % 4)
			note.append("%d sn" % roundi(t) if t > 0.0 else "yakalandi")
			if t > 0.0:
				won = true
				break
		_check(won, "%s canli bekcilerle sessizce soyulabiliyor: %s" % [HeistData.TARGETS[i].ad, note])


## Bekçi yolun ilk birkaç hücresini ya da varılacak yeri görüyor mu?
func _open_ahead(g: HeistGuard, path: PackedVector3Array, goal: Vector3) -> bool:
	for k in range(1, mini(path.size(), 5)):
		if g.sees_point(path[k]):
			return true
	return g.sees_point(goal)


func _bot_run(i: int, wait: int) -> float:
	var w := await _enter(i, 0, 2)
	var site := heist.site
	await _frames(60 * wait * 2 + 1)
	var t := 0
	while t < 60 * 200:
		if heist.alarm or w.is_destroyed:
			return 0.0
		var up := heist.crew.filter(func(g: HeistGuard) -> bool: return g.up())
		if up.is_empty():
			w.auto_input = Vector2.ZERO
			return t / 60.0 if await _walk(site.vault_front, 0.6) else 0.0
		if heist.takedown_target(w.global_position):
			w.auto_input = Vector2.ZERO
			await _tap("talk")
			t += 4
			continue
		var goal := Vector3.INF
		var best := INF
		var danger := false
		for g: HeistGuard in up:
			danger = danger or g.sees_point(w.global_position)
			var d := g.global_position.distance_to(w.global_position)
			if d < best:
				best = d
				goal = g.global_position - g.facing() * 1.2
		if danger:  # görüşü kesen en yakın hücreye kaç
			var c := site.cell_of(w.global_position)
			best = INF
			for y in range(-5, 6):
				for x in range(-5, 6):
					var q := c + Vector2i(x, y)
					if site.at(q) == "." and Vector2(x, y).length() < best:
						var qp := site.center(q)
						if not up.any(func(g: HeistGuard) -> bool: return g.sees_point(qp)):
							best = Vector2(x, y).length()
							goal = qp
		elif up.any(func(g: HeistGuard) -> bool: return _open_ahead(g, site.path(w.global_position, goal), goal)):
			w.auto_input = Vector2.ZERO  # başka bekçi bakıyor: bekle
			await _frames(6)
			t += 6
			continue
		var path := site.path(w.global_position, goal)
		var aim := path[1] if path.size() > 2 else goal
		var dir := aim - w.global_position
		game.camera.yaw = atan2(-dir.x, -dir.z)
		w.auto_input = Vector2(0, -1) if Vector2(dir.x, dir.z).length() > 0.15 else Vector2.ZERO
		await _frames(1)
		t += 1
	return 0.0


# ---------------------------------------------------------------- baskın

func _loud() -> void:
	var w := await _enter(0, 1)
	_check(heist.alarm and heist.time_left > 60.0 and heist.crew.all(func(g: HeistGuard) -> bool: return g.hostile), "baskinda alarm bastan calar, sure %d sn" % ceili(heist.time_left))
	_check(w.global_position.distance_to(heist.site.front) < 2.5, "on kapidan girildi")
	await _frames(2)
	_check(game.hud._timer.visible and game.hud._objective.text.contains("ALARM"), "sayac ve ALARM yazisi")
	var dmg := [0.0]
	w.hurt.connect(func(x: float) -> void: dmg[0] += x)
	var seen := 0
	for k in 600:
		await _frames(1)
		if heist.crew.any(func(g: HeistGuard) -> bool: return g.aiming):
			seen += 1
	_check(dmg[0] > 0.0 and seen > 200, "bekciler gelip ates ediyor (10 sn: %d hasar, %.1f sn nisan)" % [roundi(dmg[0]), seen / 60.0])
	w.health = 100.0
	var g: HeistGuard = heist.crew[0]
	var hit := {"collider": g}
	Combat.apply(hit, 500.0, w.global_position)
	_check(g.is_destroyed and game.wanted.stars == 0, "bekciyi vurmak icerideyken yildiz getirmez")
	for o in heist.crew:
		o.process_mode = Node.PROCESS_MODE_DISABLED
	heist.time_left = 0.1
	await _frames(20)
	_check(heist.police_in and heist.crew.size() >= 4 and heist.time_left < 0.0, "sure dolunca polis iceri giriyor")
	for o in heist.crew:
		o.process_mode = Node.PROCESS_MODE_DISABLED
	heist.driver = 0
	_check(heist.exit_stars() == 4, "polis varken baskindan 4 yildizla cikilir")
	heist.driver = 2
	_check(heist.exit_stars() == 3, "Meltem bir yildiz eksiltir")
	heist.bag = 3000
	heist.exit_now()
	await _frames(5)
	_check(game.wanted.stars == 3 and heist.state == "kacis", "disarida %d yildiz" % game.wanted.stars)
	_check(is_instance_valid(heist.getaway) and heist.getaway.type == "sport" and int(heist.getaway.mods.get("motor", 0)) == 2, "Meltem'in guclu spor arabasi kapida")
	var money := game.economy.money
	game.walker.global_position = heist.marker.global_position + Vector3.UP * 0.1
	await _frames(5)
	_check(heist.state == "kacis" and game.economy.money == money, "aranirken Zula'da pay alinmaz")
	game.wanted.reset()
	await _frames(3)
	_check(heist.state == "bos" and game.economy.money - money == roundi(3000 * 0.88), "polis atlatilinca pay odendi")
	_check(int(game.stats.get("temiz_soygun", 0)) == 0, "gurultulu soygun temiz sayilmaz")


# ---------------------------------------------------------------- çanta, kaçış aracı

func _escape() -> void:
	await _foot(heist.marker.global_position, 22.0, {"soygun": {"kez": [1, 1, 0], "arac": {"renk": Color.GREEN, "mod": {"motor": 1}}}})
	heist.target_i = 2
	# oyuncunun kendi aracı kapıda dururken
	var s: Array = HeistData.TARGETS[2].spot
	game.walker.queue_free()
	game.walker = null
	game._spawn_player_car(Transform3D(Basis.looking_at(heist._road_dir(), Vector3.UP), game.city.lane_point(s[0], s[1], City.BLOCK * 0.5 - 14.0)), Color.BLUE)
	await _frames(30)
	var own := game.player
	game._exit_car(true)
	await _frames(3)
	_check(heist.start() == "", "Kule Bank soygunu basladi")
	heist.enter_now()
	_still_guards()
	await _frames(300)
	_check(is_instance_valid(own), "oyuncunun araci iceride beklerken silinmez")
	var w := game.walker
	heist.site.open_vault()
	heist.site.cams_off = INF
	for k in heist.site.loot.size():
		var l: Dictionary = heist.site.loot[k]
		if l.kind != "a":
			continue
		for d in HeistSite.SIDES:
			var c: Vector2i = l.cell
			if heist.site.at(c + d) == "." and heist.loot_near(heist.site.center(c + d) - Vector3(d.x, 0, d.y) * 0.3) == k:
				w.global_position = heist.site.center(c + d) - Vector3(d.x, 0, d.y) * 0.3
		Input.action_press("talk")
		await _frames(230)
		Input.action_release("talk")
		await _frames(2)
	_check(heist.bag == 27000 and is_equal_approx(heist.bag_load, 84.0), "uc altin yigini cantada: %s, agirlik %d" % [Economy.fmt(heist.bag), roundi(heist.bag_load)])
	await _frames(3)
	_check(w.run_k < 0.8 and w.run_k > 0.5, "agir canta yavaslatir (%.2f)" % w.run_k)
	var gold := heist.bag_load
	var got := heist.bag
	heist.bag_load = 95.0
	for k in heist.site.loot.size():
		if heist.site.loot[k].kind == "$":
			w.global_position = heist.site.path(heist.site.vault_front, heist.site.loot[k].pos)[-1]
	await _frames(3)
	_check(heist.prompt.contains("sığmaz"), "dolu cantaya sigmaz")
	heist.bag_load = gold
	heist.exit_now()
	await _frames(5)
	_check(game.wanted.stars == 1, "Kule Bank sessizce de 1 yildiz getirir")
	var v := heist.getaway
	_check(is_instance_valid(v) and v.type == "sport" and v.body_color == Color.GREEN and int(v.mods.motor) == 1, "getirilen spor araba kapida")
	_check(heist.car_prep.is_empty() and v.global_position.distance_to(game.walker.global_position) < 14.0 and is_instance_valid(own), "arac yakinda (%.1f m), oteki arac da duruyor" % v.global_position.distance_to(game.walker.global_position))
	await _frames(60)
	_check(v.global_transform.basis.y.y > 0.95 and v.linear_velocity.length() < 0.5, "arac duzgun duruyor")
	game.walker.global_position = v.global_transform * Vector3(-1.9, -0.5, 0.0)
	await _frames(3)
	_check(game._try_enter(), "araca biniliyor")
	await _frames(5)
	game.wanted.reset()
	if is_instance_valid(game.player):
		game.player.global_position = game.city.lane_point(Heist.SPOT[0], Heist.SPOT[1], City.BLOCK * 0.5) + Vector3.UP * 0.5
	else:
		game.walker.global_position = heist.marker.global_position
	var money := game.economy.money
	await _frames(6)
	_check(game.economy.money - money == got and int(game.stats.kule_soygun) == 1, "aracla Zula'ya donunce pay odendi")


func _busted() -> void:
	var w := await _enter(0, 1)
	heist.bag = 5000
	w.take_hit(500.0, w.global_position + Vector3(1, 0, 0))
	await _frames(20)
	_check(game.game_state == "dead" and heist.state == "bos" and heist.bag == 0 and heist.site != null, "iceride olunce ganimet gider, yer hemen silinmez")
	await get_tree().create_timer(4.0).timeout
	await _frames(10)
	_check(game.game_state == "play" and heist.site == null and game.current_target().global_position.x > -100.0, "hastaneden sonra sehirde")
	_check(game.hud._map.visible and heist.cds[0] > 0.0, "mini harita geri geldi, yer alarmda")
	await _enter(0, 0)
	heist.bag = 5000
	heist.exit_now()
	await _frames(3)
	game.wanted.add_heat(2.0, "")
	game._on_busted()
	_check(heist.state == "bos" and heist.bag == 0, "yakalaninca ganimet gider")
	await get_tree().create_timer(4.0).timeout


func _saving() -> void:
	await _foot(heist.marker.global_position, 22.0, {"soygun": {"kez": [2, 1, 0], "cd": [100.0, 0.0, 0.0], "kesif": [true, false, false], "ekipman": true, "arac": {"renk": Color.RED, "mod": {}}}})
	var d := game.capture_state()
	game.apply_state({"aracta": false, "yaya_konum": heist.marker.global_position})
	_check(heist.times == [0, 0, 0] and not heist.gear and heist.car_prep.is_empty() and not heist.unlocked(1), "eski kayit: soygun bastan")
	game.apply_state(d)
	_check(heist.times == [2, 1, 0] and heist.cds[0] > 90.0 and heist.scouted[0] and heist.gear and not heist.car_prep.is_empty() and heist.unlocked(2), "ilerleme kaydediliyor")
	game.apply_state({"aracta": false, "yaya_konum": heist.marker.global_position, "soygun": {"kez": ["x"], "cd": 4, "arac": []}})
	_check(heist.times == [0, 0, 0], "bozuk kayit oyunu bozmaz")
	await _enter(1, 0)
	_check(heist.site != null, "iceride")
	game.apply_state(d)
	await _frames(5)
	_check(heist.site == null and heist.state == "bos" and game.current_target().global_position.x > -100.0, "icerideyken kayit yuklenince sehre donulur")
	_check(game.missions.givers.size() > 0 and game.menu.stats_text().contains("Büyük soygun"), "istatistik sayfasi aciliyor")


# ---------------------------------------------------------------- görüntüler

func _look(yaw_dir: Vector3, pitch := -0.3) -> void:
	game.camera.yaw = atan2(-yaw_dir.x, -yaw_dir.z)
	game.camera._pitch = pitch


func _shots() -> void:
	await _foot(heist.marker.global_position, 14.0, {"soygun": {"kez": [1, 1, 0], "ekipman": true}})
	var r := game.city.curb_sign_xf(Heist.SPOT[0], Heist.SPOT[1], City.BLOCK * 0.5)
	_look(-r.basis.z, -0.15)
	await _frames(60)
	await _shot("zula")
	for i in 3:
		await _foot(heist.door_pos(i), 14.0 if i != 2 else 22.0)
		var s: Array = HeistData.TARGETS[i].spot
		_look(-game.city.curb_sign_xf(s[0], s[1], City.BLOCK * 0.5).basis.z + heist._road_dir() * 1.6, -0.1)
		await _frames(60)
		await _shot("kapi%d" % i)
		await _enter(i, 0)
		heist.scouted[i] = true
		_look(heist.site.back_dir, -0.35)
		await _frames(50)
		await _shot("ic%d" % i)
		_still_guards()
		game.walker.global_position = heist.site.vault_front
		_look(heist.site.center(heist.site.vault) - heist.site.vault_front, -0.25)
		await _frames(30)
		if i == 0:
			await _tap("talk")
			await _frames(20)
		await _shot("kasa%d" % i)
		heist.ui.dial.stop()
		heist.site.open_vault()
		for l in heist.site.loot:
			if l.kind == "a":
				game.walker.global_position = heist.site.path(heist.site.vault_front, l.pos)[-1]
				_look((l.pos as Vector3) - game.walker.global_position, -0.45)
				break
		await _frames(100)
		Input.action_press("talk")
		await _frames(60)
		await _shot("ganimet%d" % i)
		Input.action_release("talk")
	await _enter(2, 1)
	game.walker.global_position = heist.site.front + heist.site.front_dir * 5.0
	_look(heist.site.front_dir, -0.2)
	await _frames(240)
	game.walker.health = 100.0
	await _shot("baskin")
	await _foot(heist.marker.global_position)
