extends Node
## --menu-test: ana menü, yeni oyun, kaydet/yükle, kayıt engelleri, duraklatma, ayarlar,
## otomatik kayıt, devam et ve eski kaydın taşınması. Test kendi dosyalarını kullanır
## (user://test_kayit_*.cfg, user://test_ayarlar.cfg) ve sonunda siler.
## --menu-shot: ayrıca menü ekranlarının görüntülerini kaydeder (pencereli çalıştırın).

var game: Game
var shot_mode := false
var _fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cleanup()
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[mtest] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


## Uzun sayfalar: satırlar üst üste binmez, sığmayan kısım tekerlekle kaydırılır.
func _sheet_test() -> void:
	for page: String in ["kontroller", "basarim", "istatistik"]:
		game.menu._open(page)
		var sh: GameMenu.Sheet = game.menu._sheet
		await _wait(0.1)
		if DisplayServer.get_name() == "headless":
			sh.over = 300.0  # penceresizken çizim yok, ölçülmez
		if sh.over > 0.0:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_WHEEL_DOWN
			ev.pressed = true
			Input.parse_input_event(ev)
			await _wait(0.4)
			_check(sh.top > 40.0, "%s sayfasi tekerlekle kayiyor (%.0f / %.0f)" % [page, sh.top, sh.over])
		game.menu.back()
		await _wait(0.1)
		_check(sh.top == 0.0 and sh.over == 0.0, "%s kapaninca basa sardi" % page)


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://menu_shot_%s.png" % name))
	print("[mtest] goruntu: %s" % name)


func _buttons() -> Array[String]:
	var out: Array[String] = []
	for c in game.menu._box.get_children():
		if c is Button:
			out.append((c as Button).text)
	return out


func _cleanup() -> void:
	for s: String in SaveSystem.SLOTS:
		for ext: String in ["", ".yedek", ".gecici"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_kayit_%s.cfg%s" % [s, ext]))
	for f in ["user://test_ayarlar.cfg", "user://test_eski.cfg", "user://test_eski_tasindi.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))


func _break(p: String) -> void:
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string("[oyun]\npara={\"yarim")
	f.close()


func _run() -> void:
	await _wait(1.0)
	# --- ana menü, kayıt yokken
	_check(game.game_state == "menu" and game.menu.mode == "main", "oyun ana menuyle aciliyor")
	_check(not game.hud.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "menude HUD gizli, fare serbest")
	var b := _buttons()
	print("[mtest] ana menu: ", b)
	_check(not b.has("Devam et") and b.has("Yeni oyun"), "kayit yokken 'Devam et' yok")
	await _wait(2.5)
	await _shot("ana_menu")

	# --- karakter tasarımı: satırlar, hazır karakter, bölümler, rastgele
	game.menu._open("karakter")
	await _wait(0.4)
	var ed := game.menu._editor
	var row0 := func(key: String) -> LookEditor.Row:
		for r in ed._rows:
			if r.key == key:
				return r
		return null
	_check(ed.visible and ed.look == PlayerLook.DEFAULT and row0.call("hazir").value == "Deniz", "karakter ekrani hazir karakterle acildi")
	_check(_buttons().has("Oyuna başla") and _buttons().has("Rastgele"), "karakter ekraninda basla ve rastgele var")
	await _wait(1.0)
	await _shot("karakter_govde")
	for i in PlayerLook.PRESETS.size() - 1:
		row0.call("hazir").stepped.emit(1)
		_check(is_instance_valid(ed._model) and ed.look == PlayerLook.preset(i + 1), "hazir karakter: %s" % PlayerLook.PRESETS[i + 1][0])
		await _wait(0.1)
	row0.call("hazir").stepped.emit(1)
	row0.call("hazir").stepped.emit(1)  # Ada
	row0.call("").stepped.emit(1)
	await _wait(0.1)
	row0.call("sac").picked.emit(6)
	row0.call("sac_renk").picked.emit(4)
	var key_ev := InputEventAction.new()  # sağ ok seçili satırı ilerletir
	key_ev.action = "ui_right"
	key_ev.pressed = true
	row0.call("goz").grab_focus()
	Input.parse_input_event(key_ev)
	await _wait(1.2)
	_check(ed.look.cins == 1 and ed.look.sac == 6 and ed.look.sac_renk == 4 and ed.look.goz == 3, "yuz ve sac secimleri islendi")
	await _shot("karakter_yuz")
	row0.call("").stepped.emit(1)
	await _wait(0.1)
	row0.call("kiyafet").picked.emit(8)
	row0.call("ust").picked.emit(8)
	await _wait(1.2)
	await _shot("karakter_kiyafet")
	for i in 40:
		ed.shuffle()
		if ed.look != PlayerLook.clean(ed.look) or PlayerLook.decode(PlayerLook.encode(ed.look)).kiyafet != ed.look.kiyafet:
			_check(false, "rastgele gorunum gecersiz: %s" % ed.look)
	_check(PlayerLook.decode(PlayerLook.UNKNOWN).is_empty() and PlayerLook.clean({"sac": 99, "ten": "x"}).sac == PlayerLook.HAIR_NAMES.size() - 1, "bozuk gorunum duzeltiliyor")
	ed.look = PlayerLook.preset(1)
	ed.look.boy = 2

	# --- yeni oyun
	game.menu._character_done()
	await _wait(0.5)
	_check(OnFoot.look.cins == 1 and OnFoot.look.boy == 2 and game.life.outfit == 7 and game._player_look.kenney_id == "kadin-kapuson", "tasarlanan karakterle baslandi")
	_check(not ed.visible and PlayerLook.clean(Settings.inst.get_value("karakter")) == OnFoot.look, "karakter ayarlarda hatirlaniyor")
	_check(game.game_state == "play" and game.hud.visible and not game.menu.visible, "yeni oyun basladi")
	_check(game.economy.money == Economy.START_MONEY and game.in_car(), "yeni oyun: $500, aracta")

	# --- durumu değiştir ve kaydet (araçta)
	for c: Dictionary in game.daily.list:
		c.done = true  # elle yazılan istatistik günlük görev ödülü getirmesin
	game.economy.money = 4321
	game.arsenal.give_all()
	game.daynight.hours = 22.5
	game.player.health = 61.0
	game.stats["calinan"] = 3
	game.play_time = 754.0
	game.player.set_meta("radio", 2)
	await _wait(0.5)
	var car_pos := game.player.global_position
	_check(game.saves.save("1"), "yuva 1'e kaydedildi (aracta)")
	print("[mtest] yuva 1: ", game.saves.describe("1"))

	# --- kayıt engelleri
	game.wanted.add_heat(4.0, "")
	await _wait(0.1)
	_check(not game.saves.save("2") and game.saves.block_reason().begins_with("Aranırken"), "aranirken kayit engellendi")
	game.wanted.clear("")
	await _wait(0.1)
	game.missions.start(0)
	await _wait(0.1)
	_check(not game.saves.save("2") and game.saves.block_reason().begins_with("Görev"), "gorev surerken kayit engellendi")
	game.missions.fail("", true)
	await _wait(0.1)

	# --- yaya olarak kaydet
	game.player.linear_velocity = Vector3.ZERO
	game._exit_car()
	await _wait(1.2)
	_check(is_instance_valid(game.walker), "aractan inildi")
	var walk_pos := game.walker.global_position
	game.walker.health = 47.0
	_check(game.saves.save("2"), "yuva 2'ye kaydedildi (yaya)")

	game.menu.show_pause()  # yayayken duraklatma menüsünden değiştir
	game.menu._open("karakter")
	await _wait(0.2)
	game.menu._editor.look.sapka = 1
	game.menu._character_done()
	game.menu.resume()
	await _wait(0.3)
	_check(game.walker._visual.design.sapka == 1 and OnFoot.look.sapka == 1, "oyun sirasinda gorunum degisti")

	# --- yeni oyun her şeyi sıfırlar
	game.new_game()
	await _wait(0.5)
	_check(OnFoot.look == PlayerLook.DEFAULT, "yeni oyun: varsayilan gorunum")
	_check(game.economy.money == 500 and not game.arsenal.owned[1] and game.stats.calinan == 0 and game.abandoned.is_empty(), "yeni oyun durumu sifirladi")

	# --- yuva 1 yükle
	_check(game.load_game("1"), "yuva 1 yuklendi")
	await _wait(0.6)
	var dp := game.player.global_position.distance_to(car_pos) if game.in_car() else 999.0
	_check(OnFoot.look.cins == 1 and OnFoot.look.boy == 2 and OnFoot.look.sapka == 0, "gorunum kayittan geri geldi")
	_check(game.in_car() and dp < 2.0, "arac kayitli yerde (fark %.2f m)" % dp)
	_check(game.economy.money == 4321 and game.arsenal.owned[1] and game.arsenal.owned[2], "para ve silahlar geri geldi (%d %s)" % [game.economy.money, game.arsenal.owned])
	_check(absf(game.daynight.hours - 22.5) < 0.1 and absf(game.player.health - 61.0) < 0.5, "saat ve arac hasari geri geldi")
	_check(int(game.player.get_meta("radio", -1)) == 2 and game.radio.station == 2, "aracin radyo istasyonu geri geldi")
	_check(game.stats.calinan == 3 and absf(game.play_time - 754.0) < 2.0, "istatistik ve oynama suresi geri geldi")

	# --- yuva 2 yükle (yaya)
	_check(game.load_game("2"), "yuva 2 yuklendi")
	await _wait(0.6)
	var dw := game.walker.global_position.distance_to(walk_pos) if is_instance_valid(game.walker) else 999.0
	_check(not game.in_car() and dw < 1.5, "yaya kayitli yerde (fark %.2f m)" % dw)
	_check(is_instance_valid(game.walker) and absf(game.walker.health - 47.0) < 0.5, "yaya cani geri geldi (%.1f)" % (game.walker.health if is_instance_valid(game.walker) else -1.0))
	_check(not game.radio.in_car, "yayayken radyo kapali")

	# --- duraklatma menüsü
	var ev := InputEventAction.new()
	ev.action = "quit"
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(0.2)
	_check(get_tree().paused and game.menu.mode == "pause", "Esc duraklatma menusunu acti")
	print("[mtest] duraklatma: ", _buttons())
	_check(_buttons().has("Kaydet") and _buttons().has("Ana menü"), "duraklatmada kaydet ve ana menu var")
	await _shot("duraklatma")
	await _sheet_test()
	if shot_mode:
		for page: String in ["kontroller", "basarim", "istatistik"]:
			game.menu._open(page)
			await _shot(page)
			game.menu._sheet.scroll_by(9999.0)
			await _wait(0.6)
			await _shot(page + "_alt")
			game.menu.back()
	game.menu._open("save")
	await _wait(0.2)
	print("[mtest] kaydet ekrani: ", _buttons())
	_check(not _buttons().has(SaveSystem.slot_title("oto")) and _buttons().size() == 4, "kaydet ekraninda 3 yuva + geri")
	await _shot("kaydet")
	game.menu._open("settings")
	await _wait(0.2)
	await _shot("ayarlar")
	var row := game.menu._box.get_child(4) as HBoxContainer  # fare hassasiyeti
	var sl := row.get_child(1) as HSlider
	sl.value = 1.5
	_check(absf(Settings.mouse_sens - 1.5) < 0.01, "fare hassasiyeti kaydiriciyla degisti")
	var row2 := game.menu._box.get_child(1) as HBoxContainer  # müzik
	(row2.get_child(1) as HSlider).value = 0.4
	var music_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))
	_check(absf(music_db - (linear_to_db(0.4) - 2.0)) < 0.1, "muzik kaydiricisi Music kanalini degistirdi (%.1f dB)" % music_db)
	var cf := ConfigFile.new()
	_check(cf.load("user://test_ayarlar.cfg") == OK and absf(float(cf.get_value("ayar", "mouse", 0.0)) - 1.5) < 0.01, "ayarlar dosyaya yazildi")
	Input.parse_input_event(ev)  # Esc: ayarlardan kök ekrana
	await _wait(0.2)
	_check(game.menu.screen == "root" and get_tree().paused, "Esc ayarlardan geri dondu")
	Input.parse_input_event(ev)  # Esc: oyuna dön
	await _wait(0.2)
	_check(not get_tree().paused and game.menu.mode == "" and game.game_state == "play", "Esc oyuna dondurdu")

	# --- görev tamamlanınca istatistik + otomatik kayıt
	_check(not game.saves.exists("oto"), "henuz otomatik kayit yok")
	game.note_mission_complete(1, 900)
	await _wait(0.3)
	_check(game.saves.exists("oto") and game.stats.gorev == 1 and game.stats.kazanc == 900, "gorev sonrasi istatistik ve otomatik kayit")

	# --- ana menüye dön, devam et
	game.economy.money = 999
	game.to_main_menu()
	await _wait(0.5)
	_check(game.game_state == "menu" and game.saves.info("oto").para == 999, "ana menuye donerken otomatik kaydedildi")
	_check(_buttons().has("Devam et"), "kayit varken 'Devam et' gorunuyor")
	print("[mtest] yan panel: ", game.menu._side.text.replace("\n", " | "))
	game.menu._open("load")
	await _wait(0.3)
	print("[mtest] yukle ekrani: ", _buttons())
	await _shot("yukle")
	game.menu._open("root")
	game.economy.money = 1
	game.continue_game()
	await _wait(0.5)
	_check(game.game_state == "play" and game.economy.money == 999, "devam et en son kaydi yukledi")

	# --- "Yeni oyun" otomatik kayıt varken onay ister
	game.to_main_menu()
	await _wait(0.3)
	var fresh: Button = null
	for c in game.menu._box.get_children():
		if c is Button and (c as Button).text == "Yeni oyun":
			fresh = c
	fresh.pressed.emit()
	_check(game.menu.screen == "root" and fresh.text.begins_with("Oto kayıt silinir"), "yeni oyun once onay istiyor")
	fresh.pressed.emit()
	_check(game.menu.screen == "karakter", "ikinci basista karakter ekrani acildi")
	game.menu._open("root")

	# --- bozuk kayıt: yedekten okunur, bozuk dosya yedeğin üstüne geçmez
	game.continue_game()
	await _wait(0.3)
	game.economy.money = 1111
	_check(game.saves.save("3"), "yuva 3'e kaydedildi")
	game.economy.money = 2222
	_check(game.saves.save("3") and game.saves.info("3").para == 2222, "yuva 3'un ustune yazildi")
	_break(game.saves.path("3"))
	_check(game.saves.info("3").para == 1111 and not game.saves.unreadable("3"), "bozuk kayit yedekten okundu")
	_check(game.load_game("3") and game.economy.money == 1111, "yedek yuklendi")
	await _wait(0.3)
	game.economy.money = 3333
	_check(game.saves.save("3") and game.saves.info("3").para == 3333, "bozuk kaydin ustune yazildi")
	_break(game.saves.path("3"))
	_check(game.saves.info("3").para == 1111, "saglam yedek korundu")
	_break(game.saves.backup_path("3"))
	_check(game.saves.unreadable("3") and not game.load_game("3") and game.saves.describe("3").ends_with("okunamıyor"), "yedek de bozuksa bildiriliyor")
	game.saves.delete_slot("3")
	_check(not game.saves.exists("3"), "yuva yedegiyle silindi")

	# --- eski tek dosyalık kaydın taşınması
	game.saves.delete_slot("oto")
	var old := ConfigFile.new()
	old.set_value("oyun", "para", 777)
	old.set_value("silah", "var_1", true)
	old.set_value("silah", "sarjor_1", 30)
	old.set_value("silah", "yedek_1", 60)
	old.set_value("silah", "secili", 1)
	old.set_value("ayar", "muzik", 0.3)
	old.save("user://test_eski.cfg")
	game.saves.migrate_old("user://test_eski.cfg")
	var inf := game.saves.info("oto")
	_check(not inf.is_empty() and inf.para == 777, "eski kayit otomatik kayda tasindi")
	_check(absf(float(Settings.inst.get_value("music")) - 0.3) < 0.01, "eski muzik sesi ayarlara tasindi")
	_check(not FileAccess.file_exists("user://test_eski.cfg") and FileAccess.file_exists("user://test_eski_tasindi.cfg"), "eski dosya yeniden adlandirildi")
	_check(game.load_game("oto") and game.arsenal.owned[1] and game.arsenal.mag[1] == 30, "tasinan kayit yuklendi (makineli var)")

	# --- istatistik metni
	game.menu.show_pause()
	await _wait(0.1)
	print("[mtest] istatistik: ", game.menu._side.text.replace("\n", " | "))
	game.menu.resume()

	print("[mtest] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	_cleanup()
	get_tree().quit(1 if _fails > 0 else 0)
