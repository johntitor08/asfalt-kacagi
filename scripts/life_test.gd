extends Node
## --life-test: yaşam simülasyonu. Verilerin tutarlılığı, evin ızgarası ve yol bulma, kapıdan giriş,
## tıklama ve iş menüsü, bütün eşyaların işleri, eşya alma / taşıma / satma, oda ve boya, meslek ve terfi,
## misafir, ilişki, evlilik, fatura ve elektrik, kazalar, kendi hâline bırakma, istekler, duraklatma, kayıt
## ve şehirdeki etkiler. Zaman elle ilerletilir (_sim), gerçek hızda akış ayrıca denenir.
## --life-shot: ayrıca ekran görüntüleri.

var game: Game
var shot_mode := false
var _fails := 0
var life: Life
var home: Home


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[yasam-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _frames(n: int) -> void:
	for k in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await _frames(4)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://life_shot_%s.png" % name))


## Evi m oyun dakikası ilerletir (zaman durdurulmuşken). until: erken bitiş koşulu. Geçen dakikayı döndürür.
func _sim(m: float, until := Callable()) -> float:
	home.speed_i = 0
	var t := 0.0
	var k := 0
	while t < m:
		var dt := 0.1  # saniye = 0,15 dk
		home.step(dt)
		game.daynight.hours = fmod(game.daynight.hours + dt / 40.0, 24.0)
		life._last_hours = game.daynight.hours
		life.pass_time(dt / 40.0, game.daynight.hours)
		t += dt * 1.5
		k += 1
		if until.is_valid() and bool(until.call()):
			break
		if k % 400 == 0:
			await get_tree().process_frame
	return t


func _idle() -> bool:
	return home.me.queue.is_empty()


func _item(id: String) -> HomeGrid.Item:
	for it in home.grid.items:
		if it.id == id:
			return it
	return null


func _all_needs(v: float) -> void:
	for n: String in LifeData.NEEDS:
		life.needs[n] = v


## Eşyayı doğrudan yerine koyar (satın alma yolu ayrıca sınanır).
func _put(id: String, x: int, z: int, r: int) -> bool:
	home.buy(id)
	if home.ghost == null:
		return false
	home.ghost.x = x
	home.ghost.z = z
	home.ghost.r = r
	var ok := home.drop_ghost()
	if not ok:
		print("[yasam-test]   %s konamadi: %s" % [id, home.ghost_error])
	home.set_mode("yasa")
	return ok


func _press(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)


func _run() -> void:
	life = game.life
	home = game.home
	home._rng.seed = 7
	life._rng.seed = 7
	await _wait(1.0)
	_data()
	await _door()
	life.autonomy = false
	await _real_mouse()
	await _clicks()
	await _acts()
	await _build()
	await _more_acts()
	await _job()
	await _people()
	await _troubles()
	await _save_and_city()
	if shot_mode:
		await _scenes()
	print("[yasam-test] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- veriler

func _data() -> void:
	var bad: Array[String] = []
	for id: String in LifeData.ITEMS:
		var d: Dictionary = LifeData.ITEMS[id]
		var b := home.item_box(id)
		if id == "bitki":
			b.size *= 0.72
		if b.size.x > int(d.w) * 0.5 + 0.06 or b.size.z > int(d.d) * 0.5 + 0.12 or b.size.y < 0.005:
			bad.append("%s %.2fx%.2f" % [id, b.size.x, b.size.z])
		for a: String in d.isler:
			if not LifeData.ACTS.has(a):
				bad.append("%s: %s yok" % [id, a])
			elif String(LifeData.ACTS[a].yer) == "ust" and not d.has("yer"):
				bad.append("%s: yeri yok" % id)
	_check(bad.is_empty(), "%d esya modeli tabanina siyor, isleri tanimli %s" % [LifeData.ITEMS.size(), bad])
	bad.clear()
	for n: String in LifeData.AUTO:
		for a: String in LifeData.AUTO[n]:
			if not LifeData.ACTS.has(a):
				bad.append(a)
	for a: String in LifeData.WISH_ITEM.values():
		if not LifeData.ITEMS.has(a):
			bad.append(a)
	for a: String in LifeData.SOCIAL:
		if not LifeData.LINES.has(a) or not Home.SOCIAL_POSE.has(a):
			bad.append(a)
	_check(bad.is_empty(), "kendiliginden isler, istekler ve sozler tanimli %s" % [bad])

	var g := HomeGrid.new()
	g.setup([1, 2, 3])
	bad.clear()
	for a: Array in LifeData.START_ITEMS:
		var it := HomeGrid.make_item(a)
		var e := g.place_error(it)
		if e != "":
			bad.append("%s: %s" % [it.id, e])
		g.items.append(it)
		g.rebuild()
	_check(bad.is_empty(), "baslangic esyalari kurallara uygun yerlesik %s" % [bad])
	var door := HomeGrid.center(Home.GATE)
	for it in g.items:
		if (it.data().isler as Array).size() > 0 and g.path(door, g.around(it)).is_empty():
			bad.append(it.id)
	_check(bad.is_empty(), "bahce kapisindan her esyaya yol var %s" % [bad])
	_check(not g.open_between(Vector2i(15, 1), Vector2i(16, 1)) and g.open_between(Vector2i(15, 3), Vector2i(16, 3)), "oda duvari kapali, kapisi acik")
	var p := g.path(HomeGrid.center(Vector2i(12, 3)), [Vector2i(18, 5)])
	var ok := p.size() > 1
	for i in range(1, p.size()):
		var a := g.cell_at(p[i - 1])
		var b := g.cell_at(p[i])
		if (a.x != b.x) != (a.y != b.y) and not g.open_between(a, b):
			ok = false
	_check(ok, "yol duvardan gecmiyor (%d kare)" % p.size())
	_check(not g.walls.is_empty() and g.walls.values().count("pencere") > 12 and g.doors.size() == 6, "pencereler ve uc kapi")
	var g2 := HomeGrid.new()
	g2.setup([1, 2, 3, 4, 5])
	_check(g2.doors.size() == 10 and not g2.path(door, [Vector2i(-5, 5)]).is_empty() and not g2.path(door, [Vector2i(5, -5)]).is_empty(), "eklenen odalarin kapisi aciliyor")


# ---------------------------------------------------------------- kapı

func _door() -> void:
	game.daynight.hours = 18.0
	game.economy.money = 5000
	game._exit_car(true)
	await _wait(0.3)
	var before: Dictionary = life.needs.duplicate()
	var w := game.walker
	w.global_position = home.marker.global_position + Vector3(0.6, 0.1, 0.0)
	await _wait(0.6)
	_check(game.city.district_at(home.marker.global_position) == City.BAHCE, "ev Yesiltepe'de")
	_check(game.hud.prompt.contains("Evine gir"), "kapida ipucu: %s" % game.hud.prompt)
	_check(not life.started and life.needs == before and life.city_text() == "", "eve girmeden ihtiyaclar baslamiyor")
	if shot_mode:
		game.camera.yaw = 0.6
		await _wait(0.8)
		await _shot("kapi")
	game.wanted.stars = 2
	await _press("talk")
	await _wait(0.5)
	_check(not home.inside and game.hud._msg.text.contains("Polis"), "aranirken eve girilmiyor")
	game.wanted.reset()
	await _wait(0.2)
	await _press("talk")
	await _wait(1.0)
	_check(home.inside and game.game_state == "home" and life.started and life.at_home, "E ile girildi")
	_check(not game.hud.visible and home.ui._root.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and home.cam.current, "ev arayuzu ve kamerasi acik")
	_check(not game.walker.visible and home.me != null and home.grid.items.size() == LifeData.START_ITEMS.size(), "kisi iceride, %d esya" % home.grid.items.size())
	_check(life.wishes.size() == 2, "iki istek var: %s" % [life.wishes])
	# gerçek hızda akış
	var h := game.daynight.hours
	home.set_speed(3)
	home.go_to(HomeGrid.center(Vector2i(13, 8)))
	var p0 := home.me.position
	await _wait(2.0)
	var dh := fposmod(game.daynight.hours - h, 24.0)
	_check(dh > 0.25 and dh < 0.6, "8x hizda 2 saniyede %.2f oyun saati" % dh)
	_check(home.me.position.distance_to(p0) > 2.0 and home.grid.cell_at(home.me.position) == Vector2i(13, 8), "tiklanan yere yurudu")
	home.set_speed(0)
	await _frames(2)
	h = game.daynight.hours
	await _wait(0.5)
	_check(is_equal_approx(h, game.daynight.hours), "zaman durunca saat de durdu")
	await _shot("ilk")


func _screen(p: Vector3) -> Vector2:
	return home.cam.unproject_position(Home.BASE + p)


## Gerçek fare olayı (arayüz ve _unhandled_input yolundan geçer).
func _mouse(p: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = button
		mb.pressed = down
		mb.position = p
		mb.global_position = p
		get_viewport().push_input(mb, true)
		await _frames(2)


func _real_mouse() -> void:
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1600, 900)  # ekransızken pencere 64x64: düğmeler dışarıda kalır
		await _frames(3)
	var b: Button = home.ui._tabs["tadilat"]
	await _mouse(b.get_global_rect().get_center())
	_check(home.ui.panel == "tadilat" and not home.ui._popup.visible, "dugmeye gercek tiklama paneli acti")
	await _mouse(b.get_global_rect().get_center())
	_check(home.ui.panel == "", "ikinci tiklama kapatti")
	var it := _item("telefon")
	await _mouse(_screen(it.xf() * Vector3(0, 0.55, 0)))
	_check(home.ui._popup.visible and (home.ui._popup_box.get_child(0) as Label).text == "Telefon", "dunyada gercek tiklama menuyu acti")
	await _mouse((home.ui._popup_box.get_child(3) as Button).get_global_rect().get_center())
	_check(home.ui._popup.visible and home.ui._popup_box.get_child_count() == LifeData.CAREERS.size() + 1, "Is bul alt menusu")
	home.ui.close_popup()
	var d := home.cam_dist
	var st := game.radio.station
	await _mouse(Vector2(900, 400), MOUSE_BUTTON_WHEEL_UP)
	_check(home.cam_dist < d and game.radio.station == st, "tekerlek yaklastirdi, radyoya dokunmadi")
	await _mouse(Vector2(900, 400), MOUSE_BUTTON_WHEEL_DOWN)
	var yaw := home.cam_yaw
	var mm := InputEventMouseMotion.new()
	mm.position = Vector2(900, 400)
	mm.relative = Vector2(80, 0)
	mm.button_mask = MOUSE_BUTTON_MASK_RIGHT
	get_viewport().push_input(mm, true)
	_check(not is_equal_approx(home.cam_yaw, yaw), "sag tusla surukleyince kamera dondu")
	home.cam_yaw = yaw
	_check(home.ui._root.get_rect().encloses(home.ui._bill.get_global_rect()) and home.ui._work.get_global_rect().end.y < home.ui._root.size.y, "dugmeler ekrana sigiyor")
	await _frames(2)


func _clicks() -> void:
	home.set_speed(0)
	await _frames(2)
	var it := _item("buzdolabi")
	home.click(_screen(it.xf() * Vector3(0, 0.8, 0.2)))
	_check(home.ui._popup.visible and (home.ui._popup_box.get_child(0) as Label).text == "Buzdolabı", "buzdolabina tiklayinca menu acildi")
	await _shot("menu")
	(home.ui._popup_box.get_child(1) as Button).pressed.emit()
	_check(not home.ui._popup.visible and home.me.current().get("id", "") == "atistir", "menuden is siraya girdi")
	home.me.clear()
	home.click(_screen(home.me.position + Vector3(0, 0.9, 0)))
	_check(home.ui._popup.visible and (home.ui._popup_box.get_child(0) as Label).text.begins_with("Sen"), "kendine tiklayinca kendi menun")
	home.ui.close_popup()
	var g := HomeGrid.center(Vector2i(8, 5))
	home.click(_screen(g))
	_check(home.me.current().get("id", "") == "git", "bos yere tiklayinca yurume")
	home.me.clear()
	for id: String in ["yatak_eski", "klozet", "ocak", "koltuk", "telefon"]:
		it = _item(id)
		var b := home.item_box(id)
		var got := home.pick_item(_screen(it.xf() * b.get_center()))
		if got != it:
			_check(false, "%s secilemedi (%s)" % [id, got.id if got else "-"])


# ---------------------------------------------------------------- işler

## İşi yaptırır ve bitmesini bekler; süren oyun dakikasını döndürür (-1: başlayamadı).
func _do(act: String, id: String, arg: Variant = null, lim := 900.0) -> float:
	var it := _item(id)
	if it == null or not home.do(act, it, arg):
		return -1.0
	var t: float = await _sim(lim, _idle)
	return t if home.me.queue.is_empty() else -2.0


func _acts() -> void:
	game.daynight.hours = 10.0
	_all_needs(50.0)
	var m := game.economy.money
	var t: float = await _do("atistir", "buzdolabi")
	_check(t > 8.0 and float(life.needs.aclik) > 75.0 and game.economy.money <= m - 8 + 100, "atistirma: tokluk %d, %.0f dk" % [life.needs.aclik, t])
	_check(home.me.pose == "sit" and home.me.seat_item() != null, "yemegi oturarak yedi (%s)" % (home.me.seat_item().id if home.me.seat_item() else "-"))
	life.needs.aclik = 30.0
	life.skills.asci = 700.0
	t = await _do("pisir", "ocak")
	_check(t > 40.0 and float(life.needs.aclik) > 95.0 and float(life.skills.asci) > 720.0, "yemek pisirme: tokluk %d, ascilik %d" % [life.needs.aclik, life.skills.asci])
	life.needs.tuvalet = 20.0
	t = await _do("tuvalet", "klozet")
	_check(t > 5.0 and float(life.needs.tuvalet) > 95.0, "tuvalet: %d" % life.needs.tuvalet)
	life.needs.hijyen = 10.0
	t = await _do("dus", "dus")
	_check(t > 15.0 and float(life.needs.hijyen) > 90.0, "dus: temizlik %d" % life.needs.hijyen)
	for a: Array in [["elyika", "lavabo"], ["ayna", "lavabo"], ["kahve", "tezgah"], ["otur", "koltuk"], ["sula", "bitki"], ["kestir", "koltuk"], ["otur", "sandalye"]]:
		_all_needs(60.0)
		t = await _do(a[0], a[1])
		_check(t >= float(LifeData.ACTS[a[0]].dk), "%s (%s): %.0f dk" % [LifeData.ACTS[a[0]].ad, a[1], t])
	_check(float(life.skills.karizma) > 30.0, "aynada karizma artti: %d" % life.skills.karizma)
	_all_needs(90.0)
	life.needs.enerji = 20.0
	game.daynight.hours = 23.0
	t = await _do("uyu", "yatak_eski")
	_check(t > 330.0 and t < 480.0 and float(life.needs.enerji) > 98.0 and float(life.needs.aclik) > 60.0, "uyku: %.1f saat, enerji %d" % [t / 60.0, life.needs.enerji])
	_check(home.act_block("uyu", _item("yatak_eski")) != "", "dinlenmisken uyunmuyor")
	# iptal ve sıra
	home.me.clear()
	for k in 8:
		home.do("elyika", _item("lavabo"))
	_check(home.me.queue.size() == Home.MAX_QUEUE, "sira en cok %d is" % home.me.queue.size())
	home.me.cancel(2)
	home.me.cancel(0)
	_check(home.me.queue.size() == Home.MAX_QUEUE - 2, "isler tek tek iptal edilebiliyor")
	home.me.clear()


# ---------------------------------------------------------------- eşya, tadilat

func _build() -> void:
	game.economy.money = 20000
	home.ui.toggle_panel("al")
	await _frames(3)
	_check(home.mode == "al" and home.rate() == 0.0 and home.ui._side.visible and home._lines.visible, "katalog acildi, zaman durdu")
	await _shot("katalog")
	home.buy("tv")
	_check(home.ghost != null and game.economy.money == 20000, "esya imlecte, para odenmedi")
	home.ghost.x = 4
	home.ghost.z = 5
	_check(not home.drop_ghost() and home.ghost_error == "Burası dolu", "dolu yere konmuyor")
	home.ghost.x = 14
	home.ghost.z = 3
	_check(not home.drop_ghost() and home.ghost_error != "", "duvarin icine konmuyor: %s" % home.ghost_error)
	home.rotate_ghost()
	home.ghost.x = 15
	home.ghost.z = 2
	_check(not home.drop_ghost() and home.ghost_error == "Kapıyı kapatıyor", "kapinin onune konmuyor")
	home.ghost.r = 0
	home.ghost.x = 10
	home.ghost.z = 0
	var n := life.items.size()
	var m := game.economy.money
	_check(home.drop_ghost() and life.items.size() == n + 1 and game.economy.money <= m - 500 + 80, "televizyon alindi ve yerine kondu")
	home.set_mode("al")
	var tv := _item("tv")
	_check(home.lift(tv) and home.ghost == tv and not home.grid.items.has(tv), "esya yerinden kalkti")
	home.cancel_ghost()
	_check(tv.x == 10 and tv.z == 0 and home.grid.items.has(tv) and life.items.size() == n + 1, "vazgecince eski yerine dondu")
	_check(_put("tablo", 14, 0, 0) and not _put("tablo", 5, 5, 0), "tablo duvara asiliyor, ortaya konmuyor")
	home.cancel_ghost()
	_check(_put("hali", 9, 6, 0), "kilim serildi")
	_check(_put("masa", 11, 6, 0) == true, "kilimin ustune masa konuyor")
	home.set_mode("al")
	home.lift(_item("hali"))
	m = game.economy.money
	home.sell_ghost()
	_check(game.economy.money == m + 108 and _item("hali") == null, "kilim %%60'ina satildi")
	home.set_mode("yasa")
	home.ui.close_panel()
	m = game.economy.money
	_check(life.buy_room(4) and life.buy_room(5) and game.economy.money <= m - 9500 + 100, "calisma odasi ve kis bahcesi alindi")
	home.renovate()
	_check(life.set_wall(2) and life.set_floor(3) and not life.set_wall(2), "duvar ve zemin degisti")
	home.renovate()
	await _frames(3)
	_check(home.shell._runs.size() > 20, "ev %d duvar parcasiyla yeniden kuruldu" % home.shell._runs.size())
	var cut := 0
	for r: Dictionary in home.shell._runs:
		if (r.low as Node3D).visible:
			cut += 1
	_check(cut > 3 and cut < home.shell._runs.size() - 3, "kameranin onundeki %d duvar alcaldi" % cut)
	await _shot("tadilat")


func _more_acts() -> void:
	game.economy.money = 20000
	var put := [["bilgisayar", -8, 0, 0], ["kitaplik", -4, 0, 0], ["kosu_bandi", -10, 6, 1], ["baglama", -2, 11, 2], ["pikap", 14, 0, 0], ["akvaryum", 2, -9, 0],
		["yatak_cift", 20, 2, 0], ["dolap", 16, 0, 0], ["kanepe_luks", 8, -5, 2]]
	var ok := true
	for p: Array in put:
		ok = _put(p[0], p[1], p[2], p[3]) and ok
	_check(ok, "butun katalog turleri yerlesti")
	game.daynight.hours = 9.0
	life.skills.muzik = 400.0
	life.skills.bilgi = 80.0
	for a: Array in [["tv", "tv"], ["yemekprog", "tv"], ["kitap", "kitaplik"], ["yemekkitabi", "kitaplik"], ["oyun", "bilgisayar"], ["serbest", "bilgisayar"], ["kos", "kosu_bandi"],
			["cal", "baglama"], ["kayit", "baglama"], ["dinle", "pikap"], ["dans", "pikap"], ["yemle", "akvaryum"], ["bak", "tablo"], ["kestir", "yatak_cift"], ["pizza", "telefon"]]:
		_all_needs(70.0)
		life.needs.eglence = 40.0
		game.daynight.hours = 9.0
		var m := game.economy.money
		var t: float = await _do(a[0], a[1])
		var earned := game.economy.money - m
		_check(t >= float(LifeData.ACTS[a[0]].dk) and t < float(LifeData.ACTS[a[0]].dk) + 60.0, "%s: %.0f dk, eglence %d, para %+d" % [LifeData.ACTS[a[0]].ad, t, life.needs.eglence, earned])
		if a[0] == "tv":
			_check(home.me.pose == "sit", "televizyonu oturarak izledi")
		if a[0] == "kayit":
			_check(earned >= 360, "beste satildi")
	await _do("kiyafet", "dolap", 2)
	_check(life.outfit == 2 and int(OnFoot.look.kiyafet) == 2 and game._player_look.kenney_id == PlayerLook.model_id(OnFoot.look) and home.me.model.kenney_id == game._player_look.kenney_id, "kiyafet degisti")


# ---------------------------------------------------------------- meslek

func _job() -> void:
	_all_needs(95.0)
	game.daynight.hours = 8.0
	_check(life.work_block() != "", "isi yokken ise gidilmiyor")
	await _do("isbul", "telefon", "yazilim")
	_check(life.job == "yazilim" and life.job_title() == "Stajyer", "ise girdi: %s" % life.job_title())
	_check(life.work_block() == "", "mesai saati: ise gidilebilir (%s)" % life.work_block())
	life.perf = 90.0
	life.skills.bilgi = 200.0
	game.daynight.hours = 9.0
	var m := game.economy.money
	home.go_work()
	await _sim(60.0, func() -> bool: return life.working)
	_check(life.working and not home.me.visible and home.me.queue[0].has("kilit"), "ise gitti")
	_check(game.saves.block_reason() != "", "mesaide kayit yok")
	home.speed_i = 1
	_check(home.rate() == Home.WORK_RATE, "mesaide zaman hizli")
	var t: float = await _sim(700.0, func() -> bool: return not life.working)
	_check(absf(t - 480.0) < 5.0 and home.me.visible and game.economy.money >= m + 160 + 290, "8 saat calisti, +%d" % (game.economy.money - m))
	_check(life.job_level == 1 and life.job_title() == "Yazılımcı", "terfi aldi")
	_check(life.work_block().contains("bitti"), "ayni gun ikinci mesai yok")
	await _sim(30.0, _idle)
	game.daynight.hours = 9.0
	life.clock += 24.0 - 8.5
	var p := life.perf
	life._check_shift(12.0)
	_check(life.perf < p, "ise gitmeyince performans dustu")


# ---------------------------------------------------------------- komşular

func _people() -> void:
	_all_needs(90.0)
	game.daynight.hours = 13.0
	life.clock = maxf(life.clock, 30.0)
	await _do("davet", "telefon", "elif")
	_check(home.coming.size() == 1, "Elif davet edildi")
	await _sim(60.0, func() -> bool: return home.guest("elif") != null and home.guest("elif").queue.is_empty())
	var e := home.guest("elif")
	_check(e != null and home.grid.room_of.get(home.grid.cell_at(e.position), 0) == 1, "Elif eve geldi")
	if e == null:
		return
	var f := life.friend("elif")
	_check(home.social("sohbet", e), "sohbet siraya girdi")
	await _sim(90.0, _idle)
	_check(life.friend("elif") != f and StreetKit.said(e) != "", "sohbet edildi: dostluk %d, \"%s\"" % [life.friend("elif"), StreetKit.said(e)])
	_check(home.me.position.distance_to(e.position) < 2.5 or not e.queue.is_empty(), "yan yana konustular")
	home.ui.npc_menu(e, Vector2(700, 300))
	await _shot("sosyal")
	home.ui.close_popup()
	_check(life.social_block("flort", "elif") != "" and life.social_block("teklif", "kemal") == "gizli", "flort dostluk ister, Kemal Amca yalniz dost")
	var f1 := life.friend("elif")
	_check(not life.social_result("saka", "elif", 0.999) and life.friend("elif") < f1, "kotu saka dostlugu azaltti")
	life.add_rel("elif", 60.0, 0.0)
	_check(life.status_name("elif") == "arkadaş", "arkadas oldular")
	for k in 9:
		life.social_result("flort", "elif", 0.0)
	_check(life.social_result("teklif", "elif", 0.0) and life.partner() == "elif", "sevgili oldular")
	_check(life.social_block("flort", "murat") == "gizli", "sevgilin varken baskasina flort yok")
	_check(life.social_block("op", "murat") == "gizli" and life.social_block("op", "kemal") == "gizli", "opucuk yalniz sevgiliyle")
	for act: String in ["saril", "op"]:
		home.me.clear()
		var love := life.love("elif") + life.friend("elif")
		life.rel.elif.ask = 60.0
		_check(home.social(act, e), "%s siraya girdi" % act)
		var poz: String = Home.SOCIAL_POSE[act]
		await _sim(60.0, func() -> bool: return home.me.pose == poz)
		_check(home.me.pose == poz and e.pose == poz, "%s: ikisi birden" % act)
		await _sim(4.0)
		var d := home.me.model.global_position.distance_to(e.model.global_position)
		_check(d > 0.3 and d < 0.5 and home.me.model.global_basis.z.normalized().dot(e.model.global_basis.z.normalized()) < -0.95, "yuz yuze, %.2f m" % d)
		var old := [home.cam_at, home.cam_dist, home.cam_yaw]
		home.cam_at = home.me.position + Vector3(0, 0.6, 0)
		home.cam_dist = 4.5
		home.cam_yaw = home.me.rotation.y + PI * 0.5
		await _shot(act)
		home.cam_at = old[0]
		home.cam_dist = old[1]
		home.cam_yaw = old[2]
		await _sim(20.0, _idle)
		_check(home.me.pose == "stand" and e.pose == "stand" and absf(home.me.model.position.z) < 0.01 and love > 0.0, "%s bitti, ayrildilar" % act)
	life.add_rel("elif", 40.0, 40.0)
	_check(life.social_block("evlen", "elif") == "" and life.social_result("evlen", "elif", 0.0) and life.spouse() == "elif", "evlendiler")
	# sofra
	await _do("sofra", "ocak")
	_check(home.guest("elif") != null and float(life.needs.aclik) > 95.0, "sofra kuruldu, tokluk %d" % life.needs.aclik)
	# eş gündüz işe gider, akşam döner, gece uyur
	e.clear()
	game.daynight.hours = 9.1
	await _sim(60.0, func() -> bool: return home.guest("elif") == null)
	_check(home.guest("elif") == null, "es ise gitti")
	game.daynight.hours = 17.2
	await _sim(30.0)
	_check(home.guest("elif") != null, "es eve dondu")
	game.daynight.hours = 23.2
	e = home.guest("elif")
	e.clear()
	await _sim(60.0, func() -> bool: return e.pose == "yat")
	_check(e.pose == "yat" and e.seat_item() != null and e.seat_item().id == "yatak_cift", "es yatakta uyuyor")
	life.needs.enerji = 40.0
	_check(home.do("uyu", _item("yatak_cift")), "yatagin obur yani bos")
	await _sim(60.0, func() -> bool: return home.me.pose == "yat")
	_check(home.me.pose == "yat" and home.me.position.distance_to(e.position) > 0.7, "ayni yatakta ayri yerlerde")
	home.speed_i = 1
	await _frames(2)
	_check(home.rate() == Home.SLEEP_RATE, "herkes uyurken zaman hizli")
	home.speed_i = 0
	await _shot("uyku")
	home.me.clear()
	# misafir vakti gelince gider
	game.daynight.hours = 14.0
	e.clear()
	var mu := home.arrive("murat")
	await _sim(30.0)
	life.clock += 6.0
	await _sim(150.0, func() -> bool: return home.guest("murat") == null)
	await _frames(2)
	_check(home.guest("murat") == null and not is_instance_valid(mu), "misafir vakti gelince gitti")
	life.break_up("elif")
	_check(life.spouse() == "" and life.friend("elif") <= 25.0, "ayrildilar")


# ---------------------------------------------------------------- fatura, kaza, kendi hâli, istek

func _troubles() -> void:
	for s in home.folk.duplicate():
		home.send_home(s)
	game.daynight.hours = 10.0
	await _sim(60.0, func() -> bool: return home.folk.is_empty())
	life.bill = 0
	life.next_bill = life.clock + 0.1
	await _sim(12.0)
	_check(life.bill > 30 and life.power_on(), "fatura geldi: %d" % life.bill)
	life.clock = life.bill_due + 0.1
	_check(not life.power_on() and home.act_block("tv", _item("tv")) == "elektrik kesik" and not home.do("oyun", _item("bilgisayar")), "odenmeyince elektrik kesildi")
	var m := game.economy.money
	var b := life.bill
	_check(life.pay_bill() and game.economy.money == m - b and life.power_on(), "fatura odendi, elektrik geldi")
	_all_needs(60.0)
	life.needs.tuvalet = 0.05
	home.go_to(HomeGrid.center(Vector2i(2, 9)))
	await _sim(6.0)
	_check(float(life.needs.hijyen) < 20.0 and life.buffs.size() > 0 and float(life.needs.tuvalet) > 50.0, "tuvalete yetisemedi")
	_all_needs(60.0)
	life.needs.enerji = 0.05
	await _sim(6.0)
	_check(home.me.current().get("id", "") == "bayil" and home.me.pose == "yat", "yorgunluktan sizdi")
	await _sim(160.0, _idle)
	_check(float(life.needs.enerji) > 15.0 and home.me.pose == "stand", "kalkti: enerji %d" % life.needs.enerji)
	# kendi hâline bırak: bir gün boyunca hiçbir ihtiyaç dibe vurmaz
	life.autonomy = true
	_all_needs(60.0)
	game.daynight.hours = 8.0
	home.me.idle = 0.0
	var low := 100.0
	var did := {}
	for k in 96:
		await _sim(15.0)
		did[home.me.current().get("id", "-")] = true
		for n: String in ["aclik", "enerji", "hijyen", "tuvalet", "eglence"]:
			low = minf(low, float(life.needs[n]))
	_check(low > 12.0 and did.size() >= 5, "kendi halinde bir gun: en dusuk ihtiyac %d, isler %s" % [roundi(low), did.keys()])
	life.autonomy = false
	home.me.clear()
	# istek
	life.wishes = ["dans", "kitap"]
	m = game.economy.money
	_all_needs(80.0)
	game.daynight.hours = 10.0
	await _do("dans", "pikap")
	await _frames(2)
	_check(not life.wishes.has("dans") and life.wishes.size() == 2 and game.economy.money == m + 50, "istek oldu, odul geldi, yenisi geldi: %s" % [life.wishes])
	life.buffs.clear()
	_all_needs(100.0)
	var hi := life.mood()
	_all_needs(5.0)
	var lo := life.mood()
	_check(hi > 80.0 and lo < 30.0, "ruh hali ihtiyaca gore: %d / %d" % [roundi(hi), roundi(lo)])
	_all_needs(70.0)


# ---------------------------------------------------------------- duraklatma, kayıt, şehir

func _save_and_city() -> void:
	var ev := InputEventAction.new()
	ev.action = "quit"
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(0.3)
	_check(game.menu.visible and get_tree().paused and not home.ui.visible, "Esc duraklatma menusunu acti")
	_check(game.menu.stats_text().contains("Yazılımcı"), "istatistikte meslek yaziyor")
	game.menu.resume()
	await _wait(0.2)
	_check(game.game_state == "home" and not get_tree().paused and home.ui.visible and not game.hud.visible, "eve geri donuldu")
	_check(game.saves.block_reason() == "", "evde kayit yapilabiliyor")
	var d := game.capture_state()
	var n := life.items.size()
	var sk: float = life.skills.muzik
	game.apply_state({})
	await _wait(0.3)
	_check(not home.inside and not life.started and game.in_car() and life.items.size() == LifeData.START_ITEMS.size() and int(OnFoot.look.kiyafet) == 0, "yeni oyun: hayat sifirlandi, disarida")
	game.apply_state(d)
	await _wait(0.3)
	_check(life.started and life.items.size() == n and is_equal_approx(life.skills.muzik, sk) and life.job == "yazilim" and life.rooms.size() == 5 and life.outfit == 2, "kayittan hayat geri geldi")
	_check(is_instance_valid(game.walker) and game.walker.global_position.distance_to(home.marker.global_position) < 4.0 and game.game_state == "play", "kapinin onunde")
	d["yasam"] = {"basladi": true, "esya": [["yok_boyle", 1, 1, 0], ["tv", 3, 3, 7], "bozuk"], "oda": [9, 2], "is": "kral", "istek": ["hop"], "duvar": 99}
	game.apply_state(d)
	_check(life.items.size() == 1 and life.items[0][3] == 3 and life.job == "" and life.rooms.size() == 3 and life.wall < LifeData.WALLS.size(), "bozuk kayit oyunu bozmuyor")
	# şehirde
	_all_needs(50.0)
	life.needs.enerji = 10.0
	life.skills.fitness = 0.0
	await _frames(3)
	_check(game.walker.run_k < 0.9 and game.hud._life.text.contains("yorgun"), "yorgunken yavas kosulur: \"%s\"" % game.hud._life.text)
	_all_needs(100.0)
	life.skills.fitness = 900.0
	game.walker.health = 60.0
	await _wait(1.5)
	_check(game.walker.run_k > 1.1 and game.walker.health > 60.5, "keyif yerindeyken can doluyor (%.1f), fitness hizlandiriyor (%.2f)" % [game.walker.health, game.walker.run_k])
	life.needs.aclik = 30.0
	life.wishes = ["sokak"]
	game.walker.health = 100.0
	game.street.enabled = true
	var v: StreetLife.Site = null
	for s in game.street.sites:
		if s.kind == "satici" and s.sub == "simit":
			v = s
			break
	game.daynight.hours = 10.0
	game.walker.global_position = v.pos + v.face * 1.2 + Vector3.UP * 0.1
	for k in 15:
		await _wait(0.4)
		if v.manned():
			break
	life.needs.aclik = 30.0
	if v.manned():
		game.street._buy(v)
		_check(float(life.needs.aclik) > 45.0 and not life.wishes.has("sokak"), "simit karnini doyurdu: %d" % life.needs.aclik)
	else:
		_check(false, "simitci kurulmadi")
	# eve dön, kapıdan çık
	game.walker.global_position = home.marker.global_position + Vector3.UP * 0.1
	await _wait(0.4)
	home.enter_now()
	await _frames(3)
	home.ask_leave()
	await _wait(1.0)
	_check(not home.inside and game.game_state == "play" and game.hud.visible and game.walker.visible and game.camera._cam.current and game.daynight.rate == 1.0, "evden cikildi, oyun suruyor")
	_check(game.walker.global_position.distance_to(home.marker.global_position) < 3.0 and game.walker.global_position.y > -0.5, "kapinin onunde yaya")
	home.enter_now()
	game.to_main_menu()
	await _wait(0.3)
	_check(game.game_state == "menu" and not home.inside and not home.ui._root.visible and game.menu.mode == "main", "evden ana menuye donuldu")
	game.start_play()


# ---------------------------------------------------------------- görüntüler

func _scenes() -> void:
	game.apply_state({})
	await _wait(0.5)
	game.economy.money = 60000
	game._exit_car(true)
	game.walker.global_position = home.marker.global_position + Vector3.UP * 0.1
	await _wait(0.4)
	life.rooms = [1, 2, 3, 4, 5]
	life.wall = 4
	life.items = [["buzdolabi", 0, 0, 0], ["ocak", 5, 0, 0], ["tezgah", 2, 0, 0], ["masa", 3, 6, 0], ["sandalye", 3, 5, 0], ["sandalye", 5, 8, 2], ["sandalye", 4, 5, 0],
		["kanepe_luks", 10, 6, 2], ["tv", 10, 0, 0], ["hali", 10, 3, 0], ["lamba", 9, 0, 0], ["telefon", 15, 11, 3], ["tablo", 0, 2, 1], ["pikap", 13, 11, 2], ["akvaryum", 15, 5, 3],
		["yatak_cift", 19, 0, 0], ["dolap", 23, 5, 3], ["lamba", 18, 0, 0], ["hali", 19, 4, 0], ["dus", 23, 7, 3], ["klozet", 21, 7, 0], ["lavabo", 18, 7, 0],
		["bilgisayar", -8, 0, 0], ["kitaplik", -4, 0, 0], ["kosu_bandi", -10, 6, 1], ["baglama", -2, 11, 2], ["koltuk", -8, 10, 2], ["hali", -6, 5, 0],
		["bitki", 0, -9, 0], ["bitki", 15, -9, 0], ["koltuk", 6, -9, 0], ["bitki", 1, -2, 0], ["hali", 6, -6, 0]]
	game.daynight.hours = 13.0
	home.enter_now()
	life.autonomy = false
	home.cam_dist = 21.0
	home.cam_at = Vector3(4.0, 0, 2.0)
	await _wait(0.3)
	home.speed_i = 0
	await _shot("ev_gunduz")
	home.cam_yaw = 2.4
	await _shot("ev_arka")
	home.cam_yaw = 0.45
	home.cam_dist = 8.0
	var e := home.arrive("elif")
	e.position = HomeGrid.center(Vector2i(9, 9))
	e.clear()
	e.add(home._task("tv", _item("tv"), e))
	home.do("tv", _item("tv"))
	await _sim(14.0)
	home.cam_at = Vector3(5.6, 0, 2.0)
	home.cam_yaw = 0.8
	await _shot("tv")
	home.me.clear()
	home.do("pisir", _item("ocak"))
	await _sim(14.0)
	home.cam_at = Vector3(2.2, 0, 1.8)
	home.cam_yaw = -0.5
	await _shot("mutfak")
	await _sim(32.0)
	await _shot("yemek")
	home.me.clear()
	for a: Array in [["kos", "kosu_bandi", Vector3(-3.2, 0, 3.0), 0.5], ["oyun", "bilgisayar", Vector3(-3.0, 0, 1.0), -0.6], ["tuvalet", "klozet", Vector3(10.5, 0, 4.4), 0.3],
			["dus", "dus", Vector3(11.0, 0, 4.4), -0.4], ["cal", "baglama", Vector3(-1.0, 0, 5.0), 0.4], ["kestir", "kanepe_luks", Vector3(5.8, 0, 2.6), 0.4]]:
		_all_needs(60.0)
		home.do(a[0], _item(a[1]))
		var pose: String = LifeData.ACTS[a[0]].poz
		await _sim(40.0, func() -> bool: return home.me.pose == pose and not home.me.walking())
		await _sim(1.5)  # duruş yerine otursun
		home.cam_at = a[2]
		home.cam_yaw = a[3]
		home.cam_dist = 6.0
		await _frames(20)
		await _shot(a[0])
		home.me.clear()
	game.daynight.hours = 22.0
	life.needs.enerji = 30.0
	home.do("uyu", _item("yatak_cift"))
	await _sim(40.0, func() -> bool: return home.me.pose == "yat")
	home.cam_at = Vector3(10.0, 0, 1.4)
	home.cam_dist = 6.5
	home.cam_yaw = 0.5
	await _frames(20)
	await _shot("yatak")
	home.cam_dist = 18.0
	home.cam_at = Vector3(4.0, 0, 2.0)
	await _shot("ev_gece")
	home.me.clear()
	home.ui.toggle_panel("iliski")
	await _shot("komsular")
	home.ui.toggle_panel("is")
	await _shot("meslek")
	home.ui.toggle_panel("tadilat")
	await _shot("tadilat_panel")
	home.ui.toggle_panel("al")
	home.buy("kitaplik")
	home.ghost.x = 7
	home.ghost.z = 0
	await _frames(3)
	await _shot("yerlestir")
