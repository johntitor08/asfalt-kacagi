class_name GameMenu
extends CanvasLayer
## Ana menü ve duraklatma menüsü (Esc / P / gamepad Start).
## Ekranlar: kök (ana ya da duraklatma), kaydet, kayıt yükle, ayarlar. Klavye, fare ve
## gamepad ile gezilir; Esc / B bir önceki ekrana döner. Riskli düğmeler iki kez basmayı ister.

const ACCENT := Color(1.0, 0.5, 0.15)

var game: Game
var mode := ""      # "", "main", "pause"
var screen := ""    # "root", "save", "load", "settings", "online"

var _root: Control
var _shade: TextureRect
var _title: Label
var _sub: Label
var _box: VBoxContainer
var _status: Label
var _side: Label
var _foot: Label
var _daily: Label
var _confirm: Button
var _name_edit: LineEdit   # online ekranı
var _code_edit: LineEdit
var _addr_edit: LineEdit


var _was_locked := false  # web: fare tarayıcıda kilitli miydi


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = _make_theme()
	add_child(_root)

	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.9))
	g.set_color(1, Color(0, 0, 0, 0.0))
	g.add_point(0.5, Color(0, 0, 0, 0.6))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 4
	_shade = TextureRect.new()
	_shade.texture = gt
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_shade)

	_title = _label(86, Color.WHITE)
	_place(_title, Vector2(0, 0), Rect2(88, 60, 1100, 110))
	_sub = _label(24, ACCENT)
	_place(_sub, Vector2(0, 0), Rect2(94, 168, 1100, 36))

	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	_place(_box, Vector2(0, 0), Rect2(88, 236, 660, 560))
	_root.add_child(_box)

	_status = _label(22, Color(1.0, 0.8, 0.45))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	_place(_status, Vector2(0, 1), Rect2(90, -130, 900, 60))
	_side = _label(20, Color(0.92, 0.92, 0.95))
	_place(_side, Vector2(1, 0), Rect2(-620, 230, 580, 640))
	_daily = _label(18, Color(0.62, 0.9, 1.0))
	_place(_daily, Vector2(1, 0), Rect2(-620, 58, 580, 160))
	_foot = _label(18, Color(1, 1, 1, 0.55))
	_foot.text = "Yön tuşları / fare: seç    Enter: onayla    Esc: geri"
	_place(_foot, Vector2(0, 1), Rect2(90, -56, 1000, 30))
	visible = false


# ---------------------------------------------------------------- yardımcılar

func _label(size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", maxi(4, size / 8))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(l)
	return l


func _place(c: Control, anchor: Vector2, r: Rect2) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.position.x + r.size.x
	c.offset_bottom = r.position.y + r.size.y


func _make_theme() -> Theme:
	var t := Theme.new()
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.06, 0.065, 0.08, 0.8)
	n.set_content_margin_all(10)
	n.content_margin_left = 22
	n.border_width_left = 4
	n.border_color = Color(1, 1, 1, 0.15)
	n.set_corner_radius_all(3)
	var h: StyleBoxFlat = n.duplicate()
	h.bg_color = ACCENT
	h.border_color = Color(1.0, 0.9, 0.7)
	var pr: StyleBoxFlat = h.duplicate()
	pr.bg_color = ACCENT.lightened(0.2)
	var dis: StyleBoxFlat = n.duplicate()
	dis.bg_color = Color(0.06, 0.06, 0.07, 0.45)
	for type in ["Button", "CheckButton"]:
		t.set_stylebox("normal", type, n)
		t.set_stylebox("hover", type, h)
		t.set_stylebox("focus", type, h)
		t.set_stylebox("pressed", type, pr)
		t.set_stylebox("hover_pressed", type, pr)
		t.set_stylebox("disabled", type, dis)
		t.set_font_size("font_size", type, 28)
		t.set_color("font_color", type, Color(0.95, 0.95, 0.95))
		t.set_color("font_focus_color", type, Color(0.08, 0.05, 0.02))
		t.set_color("font_hover_color", type, Color(0.08, 0.05, 0.02))
		t.set_color("font_pressed_color", type, Color(0.08, 0.05, 0.02))
		t.set_color("font_hover_pressed_color", type, Color(0.08, 0.05, 0.02))
		t.set_color("font_disabled_color", type, Color(1, 1, 1, 0.35))
	# Açık anahtar "basılı" sayılır: seçili düğme gibi turuncu görünmesin
	t.set_stylebox("pressed", "CheckButton", n)
	t.set_stylebox("hover_pressed", "CheckButton", h)
	t.set_color("font_pressed_color", "CheckButton", Color(0.95, 0.95, 0.95))
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.2)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := StyleBoxFlat.new()
	fill.bg_color = ACCENT
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var sf := StyleBoxFlat.new()
	sf.bg_color = Color(1, 1, 1, 0.08)
	sf.set_border_width_all(2)
	sf.border_color = ACCENT
	t.set_stylebox("focus", "HSlider", sf)
	t.set_font_size("font_size", "Label", 24)
	return t


func _clear() -> void:
	_confirm = null
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()


## confirm verilirse ilk basış yalnızca uyarı yazar, ikinci basış işi yapar.
func _button(text: String, cb: Callable, confirm := "") -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 54)
	b.clip_text = true
	b.mouse_entered.connect(func() -> void: b.grab_focus())
	b.pressed.connect(func() -> void:
		if confirm != "" and _confirm != b:
			if is_instance_valid(_confirm):
				_confirm.text = _confirm.get_meta("label")
			_confirm = b
			b.set_meta("label", text)
			b.text = confirm
			return
		_confirm = null
		Sfx.play("switch", Vector3.INF, -6.0)
		cb.call())
	_box.add_child(b)
	return b


func _focus_first() -> void:
	for c in _box.get_children():
		var ctl := c as Control
		if ctl is BaseButton and not (ctl as BaseButton).disabled:
			ctl.grab_focus()
			return
		if ctl is HBoxContainer:
			for cc in ctl.get_children():
				if cc is Range:
					(cc as Control).grab_focus()
					return


# ---------------------------------------------------------------- ekranlar

func show_main() -> void:
	mode = "main"
	visible = true
	_shade.modulate.a = 0.85
	_title.text = "ASFALT KAÇAĞI"
	_open("root")


func show_pause() -> void:
	mode = "pause"
	visible = true
	get_tree().paused = true
	game.hud.visible = false
	game.home.ui.visible = not game.home.inside
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_shade.modulate.a = 1.0
	_title.text = "DURAKLATILDI"
	_open("root")


func hide_menu() -> void:
	mode = ""
	visible = false
	_confirm = null


func resume() -> void:
	if game.home.inside:
		hide_menu()
		get_tree().paused = false
		game.home.resume()
		return
	game.start_play()


func back() -> void:
	if screen == "online" and Net.busy():
		Net.leave()
	if screen != "root":
		_open("root")
	elif mode == "pause":
		resume()


func _open(scr: String) -> void:
	screen = scr
	_clear()
	_status.text = ""
	_side.text = ""
	var stats := scr == "root" and mode != "main"  # istatistikler uzun: küçük ve sık yazılır
	_side.add_theme_font_size_override("font_size", 15 if stats else 20)
	_side.add_theme_constant_override("line_spacing", -1 if stats else 3)
	_daily.text = ""
	match scr:
		"root":
			if mode == "main":
				_main_root()
			else:
				_pause_root()
		"save":
			_slots(true)
		"load":
			_slots(false)
		"settings":
			_settings()
		"online":
			_online()
		"basarim":
			_sub.text = "başarımlar ve unvan"
			_button("Geri", _open.bind("root"))
			_side.text = game.achievements.menu_text()
	_focus_first.call_deferred()


func _main_root() -> void:
	_sub.text = "açık dünya  ·  kovalamaca  ·  görevler"
	var last := game.saves.latest()
	if last != "":
		_button("Devam et", game.continue_game)
		_side.text = "SON KAYIT\n\n" + game.saves.describe(last).replace("   ·   ", "\n")
	_button("Yeni oyun", game.new_game)
	_button("Online oyna", _open.bind("online"))
	_button("Kayıt yükle", _open.bind("load"))
	_button("Ayarlar", _open.bind("settings"))
	if not WebPort.on():
		_button("Çıkış", game.quit_game)


func _pause_root() -> void:
	_sub.text = "%s   ·   %s" % [game.daynight.clock_text(), Economy.fmt(game.economy.money)]
	if game.online.active:
		_sub.text += "   ·   %s" % game.online.city_text
	_button("Devam et", resume)
	if not game.home.inside:
		_button("Harita", func() -> void: game.map.open())
	_button("Başarımlar (%s)" % game.achievements.title(), _open.bind("basarim"))
	_button("Kaydet", _open.bind("save"))
	_button("Kayıt yükle", _open.bind("load"))
	_button("Ayarlar", _open.bind("settings"))
	_button("Şehirden ayrıl (ana menü)" if game.online.active else "Ana menü", game.to_main_menu, "Ana menüye dönmek için tekrar bas")
	if not WebPort.on():
		_button("Oyundan çık", game.quit_game, "Çıkmak için tekrar bas")
	_side.text = stats_text()
	_daily.text = game.daily.menu_text()
	var r := game.saves.block_reason()
	if r != "":
		_status.text = r + "  (Kaydedilmemiş ilerleme menüye dönünce ya da çıkınca kaybolur.)"


func stats_text() -> String:
	var s := game.stats
	var tur: Array = s.get("gorev_tur", [0, 0, 0, 0])
	return "İSTATİSTİKLER\n\nOynama süresi: %s\nHikâye: %s\nTamamlanan görev: %d\n    kurye %d · hırsızlık %d · soygun %d · zamana karşı %d\nGörevlerden kazanç: %s\nTaksi seferi: %d   ·   taksiden kazanç: %s\nSokak yarışı: %d   ·   birincilik: %d   ·   kazanç: %s\nİşletme: %d/%d   ·   saatlik gelir: %s   ·   toplam: %s\nİhraç edilen araç: %d   ·   kazanç: %s\nBugünün ihracat listesi: %s\nKayıp kaset: %d/%d   ·   modifiyeye harcanan: %s\nPara nakil: %d soygun, %s   ·   kanunsuz: seviye %d, %s\nİtfaiye: %d yangın söndürüldü, en büyüğü %d   ·   kazanç: %s\nBüyük soygun: %d vurgun (%d temiz), en büyüğü %s   ·   kazanç: %s\nHavaray: %d yolculuk   ·   makinist: %d durak (%d tam çizgide), %d tur, %s\nDrift rekoru: %s puan   ·   driftten kazanç: %s\nMotosiklet: rekor %s puan   ·   makas: %d   ·   en uzun tek teker: %.1f sn   ·   kazanç: %s\nAtlama rampası: %d/%d   ·   en uzun atlayış: %d m\nKapkaç: %d çanta sahibine, %d kendine   ·   kazanç: %s\nHız kamerası: %d/%d   ·   en yüksek ölçüm: %d km/sa\nÖdül avı: %d kaçak   ·   kazanç: %s   ·   günlük görev: %d\nKaçakçılık: %d teslim, %s   ·   aşılan barikat: %d   ·   albüm: %d/%d\nSokak dostları: %d/%d   ·   sevilen hayvan: %d   ·   bardak oyunu: %s\nEv hayatı: %s   ·   maaş: %s   ·   gerçekleşen istek: %d\nDeniz: %d balık (en ağırı %.1f kg, %d/%d tür), %s   ·   %d kurtarma, %d tur, %s\nHava: %d ambulans, %d tur (en iyi %s), %d paraşüt   ·   kazanç: %s\nKeşif: %d/%d yer   ·   kadim eser: %d/%d   ·   feribot: %d\nCanavarlar: %d zombi, %d ejderha   ·   sürü: %d dalga   ·   hazine: %d/3   ·   %s\nÇalınan araç: %d   ·   sürülen türler: %d/%d   ·   yol: %.1f km\nPolis helikopteri: %d kez atlatıldı, %d kez düşürüldü\nYakalanma: %d   ·   hastanelik: %d   ·   hurdaya dönen araç: %d" % [
		SaveSystem.fmt_time(game.play_time), game.story.menu_text(), int(s.gorev), int(tur[0]), int(tur[1]), int(tur[2]), int(tur[3]),
		Economy.fmt(int(s.kazanc)), int(s.get("taksi", 0)), Economy.fmt(int(s.get("taksi_kazanc", 0))), int(s.get("yaris", 0)), int(s.get("yaris_birinci", 0)), Economy.fmt(int(s.get("yaris_kazanc", 0))),
		game.business.owned_count(), Business.LIST.size(), Economy.fmt(game.business.hourly_total(game.daynight.hours)), Economy.fmt(int(s.get("isletme_kazanc", 0))),
		int(s.get("ihracat", 0)), Economy.fmt(int(s.get("ihracat_kazanc", 0))), game.exports.order_text(), game.cassettes.count(), Cassettes.COUNT, Economy.fmt(int(s.get("modifiye_harcama", 0))),
		int(s.get("nakil_soygun", 0)), Economy.fmt(int(s.get("nakil_kazanc", 0))), int(s.get("kanunsuz_seviye", 0)), Economy.fmt(int(s.get("kanunsuz_kazanc", 0))),
		int(s.get("itfaiye_sondurulen", 0)), int(s.get("itfaiye_seviye", 0)), Economy.fmt(int(s.get("itfaiye_kazanc", 0))),
		int(s.get("buyuk_soygun", 0)), int(s.get("temiz_soygun", 0)), Economy.fmt(int(s.get("buyuk_soygun_rekor", 0))), Economy.fmt(int(s.get("buyuk_soygun_kazanc", 0))),
		int(s.get("havaray_yolculuk", 0)), int(s.get("havaray_durak", 0)), int(s.get("havaray_tam", 0)), int(s.get("havaray_tur", 0)), Economy.fmt(int(s.get("havaray_kazanc", 0))),
		Economy.fmt(int(s.get("drift_rekor", 0))).substr(1), Economy.fmt(int(s.get("drift_kazanc", 0))),
		Economy.fmt(int(s.get("moto_rekor", 0))).substr(1), int(s.get("moto_makas", 0)), float(s.get("moto_teker", 0.0)), Economy.fmt(int(s.get("moto_kazanc", 0))), game.stunts.count(), StuntJumps.COUNT, roundi(float(s.get("rampa_rekor", 0.0))),
		int(s.get("kapkac_iade", 0)), int(s.get("kapkac_sakla", 0)), Economy.fmt(int(s.get("kapkac_kazanc", 0))),
		game.cameras.count(), SpeedCameras.COUNT, int(s.get("kamera_rekor", 0)),
		int(s.get("odul_avi", 0)), Economy.fmt(int(s.get("odul_kazanc", 0))), int(s.get("gunluk", 0)),
		int(s.get("kacak", 0)), Economy.fmt(int(s.get("kacak_kazanc", 0))), int(s.get("barikat_gecis", 0)), game.photos.count(), game.photos.total(),
		game.street.friends.size(), StreetLife.FRIENDS.size(), int(s.get("hayvan_sev", 0)), Economy.fmt(int(s.get("bardak_kazanc", 0))),
		game.life.job_title() if game.life.job != "" else "işsiz", Economy.fmt(int(s.get("maas", 0))), game.life.wishes_done,
		int(s.get("balik", 0)), float(s.get("balik_rekor", 0.0)), game.sea.fishing.seen.size(), SeaFishing.SPECIES.size(), Economy.fmt(int(s.get("balik_kazanc", 0))), int(s.get("deniz_kurtarma", 0)), int(s.get("deniz_tur", 0)), Economy.fmt(int(s.get("deniz_kazanc", 0))),
		int(s.get("hava_ambulans", 0)), int(s.get("hava_tur", 0)), SeaRace.fmt(game.air.tour.best) if game.air.tour.best > 0.0 else "-", int(s.get("parasut", 0)), Economy.fmt(int(s.get("hava_kazanc", 0))),
		game.poyraz.explore.found.size(), game.poyraz.explore.places.size(), game.poyraz.explore.relics.size(), Explore.RELICS.size(), int(s.get("feribot", 0)),
		int(s.get("zombi", 0)), int(s.get("ejderha", 0)), int(s.get("suru_rekor", 0)), int(s.get("hazine", 0)), Economy.fmt(int(s.get("canavar_kazanc", 0))),
		int(s.calinan), _types_driven(), Vehicle.TYPE_ORDER.size(), float(s.km), int(s.get("heli_atlatma", 0)), int(s.get("heli_dusurme", 0)), int(s.yakalanma), int(s.yaralanma), int(s.hurda)]


func _types_driven() -> int:
	var seen: Array = game.stats.get("araclar", [])
	var n := 0
	for k in Vehicle.TYPE_ORDER:
		if seen.has(k):
			n += 1
	return n


func _slots(save_mode: bool) -> void:
	_sub.text = "Kaydet" if save_mode else "Kayıt yükle"
	var saves := game.saves
	for slot: String in SaveSystem.SLOTS:
		if save_mode and slot == "oto":
			continue
		var has := saves.exists(slot)
		var b := _button(saves.describe(slot), _slot_pressed.bind(slot, save_mode), "Üzerine yazmak için tekrar bas" if save_mode and has else "")
		b.add_theme_font_size_override("font_size", 21)
		b.disabled = not save_mode and not has
	_button("Geri", back)
	if save_mode:
		var r := saves.block_reason()
		if r != "":
			_status.text = r
	elif mode == "pause":
		_status.text = "Yüklemek, kaydedilmemiş ilerlemeyi siler."
	_side.text = "Otomatik kayıt görev bitince, 2 dakikada bir,\nana menüye dönerken ve çıkarken yapılır.\n\nAranırken ya da görev sürerken\nkayıt yapılamaz."


func _slot_pressed(slot: String, save_mode: bool) -> void:
	var saves := game.saves
	if save_mode:
		var r := saves.block_reason()
		if r == "" and saves.save(slot):
			_open("save")
			_status.text = "Kaydedildi: %s" % SaveSystem.slot_title(slot)
			Sfx.play("checkpoint", Vector3.INF, -4.0)
		else:
			_status.text = r if r != "" else "Kayıt yazılamadı."
	elif not game.load_game(slot):
		_status.text = "Kayıt okunamadı."


# ---------------------------------------------------------------- online

func _online() -> void:
	_sub.text = "Online oyna"
	var ad := str(Settings.inst.get_value("online_ad"))
	if ad == "":
		ad = "Oyuncu%d" % randi_range(100, 999)
	_name_edit = _field("Adın", ad, Net.MAX_NAME, "öteki oyuncular bu adı görür")
	_code_edit = _field("Şehir kodu", "", Net.MAX_CODE, "boş: herkese açık şehir")
	_addr_edit = null
	if not WebPort.on():  # tarayıcı güvenli sayfadan yalnızca resmî (wss) adrese bağlanabilir
		_addr_edit = _field("Sunucu", str(Settings.inst.get_value("online_adres")), 100, "boş: resmî sunucu")
	_button("Bağlan", _connect)
	_button("Geri", back)
	_side.text = "Aynı şehirde en çok %d oyuncu. Birbirinizi,\naraçlarınızı ve haritadaki yerinizi görür,\nEnter ile sohbet edersiniz.\n\nArkadaşlarınla buluşmak için hepiniz aynı\nşehir kodunu yazın (kodu kendiniz uydurun).\n\nPolis, görevler, trafik ve para herkesin\nkendinedir. İlerlemen son kaydından sürer." % Net.CITY_SIZE
	if not Net.failed.is_connected(_on_net_failed):
		Net.failed.connect(_on_net_failed)


func _field(text: String, value: String, limit: int, hint: String) -> LineEdit:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(170, 0)
	row.add_child(l)
	var e := LineEdit.new()
	e.text = value
	e.max_length = limit
	e.placeholder_text = hint
	e.custom_minimum_size = Vector2(440, 50)
	e.add_theme_font_size_override("font_size", 24)
	e.text_submitted.connect(func(_t: String) -> void: _connect())
	row.add_child(e)
	_box.add_child(row)
	return e


func _connect() -> void:
	if Net.busy():
		return
	var ad := _name_edit.text.strip_edges()
	if ad.length() < 2:
		_status.text = "Adın en az 2 harf olmalı."
		return
	Settings.inst.set_value("online_ad", ad)
	var code := _code_edit.text
	var address := ""
	if _addr_edit:
		Settings.inst.set_value("online_adres", _addr_edit.text.strip_edges())
		address = ServerAddress.normalize(_addr_edit.text)
	if address != "":
		_status.text = "Bağlanılıyor…"
		Net.connect_to(address, ad, code)
		return
	_status.text = "Sunucu aranıyor…"
	ServerAddress.fetch(self, func(found: String) -> void:
		if mode != "main" or screen != "online" or Net.busy():
			return  # bu arada geri dönüldü
		if found == "":
			_status.text = "Online sunucu şu an kapalı. Biraz sonra yeniden dene."
			return
		_status.text = "Bağlanılıyor…"
		Net.connect_to(found, ad, code))


func _on_net_failed(message: String) -> void:
	if screen == "online":
		_status.text = message


func _settings() -> void:
	_sub.text = "Ayarlar"
	_slider("Ana ses", "master", 0.0, 1.0, 0.05, true)
	_slider("Müzik", "music", 0.0, 1.0, 0.05, true)
	_slider("Efektler", "sfx", 0.0, 1.0, 0.05, true)
	_slider("Şehir ortamı", "ambient", 0.0, 1.0, 0.05, true)
	_slider("Fare hassasiyeti", "mouse", 0.3, 2.0, 0.05, false)
	_slider("Direksiyon hassasiyeti", "steer", 0.5, 2.0, 0.05, false)
	_toggle("Tam ekran", "fullscreen")
	_choice("Görüntü kalitesi", "quality", Quality.AUTO + 1, Quality.label)
	_toggle("Gölgeler", "shadows")
	_toggle("Dikey senkron (VSync)", "vsync")
	_toggle("Hazır modeller (yeniden başlatınca)", "ready_models")
	_button("Varsayılanlara dön", func() -> void:
		for k: String in Settings.DEFAULTS.keys():
			if k.begins_with("online_"):
				continue
			Settings.inst.values[k] = Settings.DEFAULTS[k]
		Settings.inst.apply()
		Settings.inst.save_file()
		_open("settings"))
	_button("Geri", back)
	_side.text = "Ayarlar anında uygulanır ve kaydedilir.\n\nGörüntü kalitesi: Otomatik, oyun yavaşlarsa\nkaliteyi kendiliğinden düşürür.\n\nOyun içinde - / + tuşları müzik sesini,\nN ya da fare tekerleği radyo istasyonunu değiştirir.\n\nHazır modeller: araçlar ve insanlar Kenney model\npaketiyle çizilir. Kapalıyken kodla çizilen modeller\nkullanılır (açılan kapı, camdan görünen sürücü).\nOyunu yeniden açınca geçerli olur."


func _slider(text: String, key: String, lo: float, hi: float, stp: float, percent: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(250, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = stp
	s.value = float(Settings.inst.get_value(key))
	s.custom_minimum_size = Vector2(260, 34)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var v := Label.new()
	v.custom_minimum_size = Vector2(80, 0)
	var show := func(x: float) -> void: v.text = ("%%%d" % roundi(x * 100.0)) if percent else ("%.2f" % x)
	show.call(s.value)
	row.add_child(v)
	s.value_changed.connect(func(x: float) -> void:
		Settings.inst.set_value(key, x)
		show.call(x))
	s.mouse_entered.connect(func() -> void: s.grab_focus())
	_box.add_child(row)


## Basıldıkça sıradaki seçeneğe geçen düğme (0 .. count-1); label güncel seçeneğin adını verir.
func _choice(text: String, key: String, count: int, label: Callable) -> void:
	var b := Button.new()
	b.text = "%s:  %s" % [text, label.call()]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 50)
	b.pressed.connect(func() -> void:
		Settings.inst.set_value(key, posmod(int(Settings.inst.get_value(key)) - 1, count))
		b.text = "%s:  %s" % [text, label.call()])
	b.mouse_entered.connect(func() -> void: b.grab_focus())
	_box.add_child(b)


func _toggle(text: String, key: String) -> void:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = bool(Settings.inst.get_value(key))
	c.custom_minimum_size = Vector2(0, 50)
	c.toggled.connect(func(on: bool) -> void: Settings.inst.set_value(key, on))
	c.mouse_entered.connect(func() -> void: c.grab_focus())
	_box.add_child(c)


# ---------------------------------------------------------------- girdi

## Web: fare kilitliyken Esc'yi tarayıcı yutar ve yalnızca kilidi bırakır; bunu duraklatma sayarız.
func _process(_delta: float) -> void:
	if not WebPort.on():
		return
	var locked := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _was_locked and not locked and mode == "" and game.game_state == "play" and not game.map.visible:
		show_pause()
		game.saves.autosave()  # sekme kapanırsa ilerleme kalsın
	_was_locked = locked


func _unhandled_input(event: InputEvent) -> void:
	var esc := event.is_action_pressed("quit") or event.is_action_pressed("pause")
	if game.map and game.map.visible:
		return
	if mode == "":
		if esc and game.game_state == "play":
			show_pause()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.is_pressed() and game.game_state == "play" \
				and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # pencereye tıklayınca fareyi geri yakala
		return
	if esc or event.is_action_pressed("ui_cancel"):
		if mode == "main" and screen == "root":
			return
		back()
		get_viewport().set_input_as_handled()
