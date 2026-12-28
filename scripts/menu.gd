class_name GameMenu
extends CanvasLayer
## Ana menü ve duraklatma menüsü (Esc / P / gamepad Start).
## Ekranlar: kök (ana ya da duraklatma), kaydet, kayıt yükle, ayarlar, kontroller, istatistikler, başarımlar, online, karakter.
## Klavye, fare ve gamepad ile gezilir; Esc / B bir önceki ekrana döner. Riskli düğmeler iki kez basmayı ister.
## Ana menünün arkasında MenuStage durur: oyunun adı yola boyanmıştır. Seçili satırı soldan gelen sarı şerit gösterir.

const X := 96.0   # sol hiza
const KEYS := [
	["Arabada", "W S: gaz, fren ve geri|A D: direksiyon|Boşluk: el freni|Shift: nitro|F: in|H: korna|C: arkaya bak|E (dururken, yayanın yanında): arabaya davet et, indir|R: aracı düzelt|N: radyo istasyonu"],
	["Yayayken", "WASD: yürü, yüz|Shift: koş|Boşluk: zıpla|F: araca bin|Boşluk (arabanın yanında): arkasına tutun, üstüne çık|E: konuş, satın al, eve gir|E (selam verdikten sonra): evine çağır|E (baygın birinin yanında): tükür, basılı tut: işe|Fare: kamera"],
	["Silah", "Sağ tık: nişan al|Sol tık: ateş et|1-3: silah seç|Q: sıradaki silah|R: şarjör değiştir"],
	["Yumruk", "Q ya da silah tuşu: silahı bırak|Sol tık: yumruk, art arda üçüncüsü tekme|Sağ tık: gard al"],
	["Motosiklet", "Shift: ön tekeri kaldır|Boşluk: el freni"],
	["Helikopter", "Boşluk: tırman|Shift: alçal|F: havada paraşütle atla"],
	["Dalış", "E: yüzerken dal|W S A D: baktığın yöne yüz|Boşluk / C: yüksel, alçal|Shift: hızlı yüz|Sol tık: zıpkın at"],
	["Kayak", "G: kayağı tak, çıkar|A / D: dön|W: çömelip hızlan|S: frenle|Boşluk: basılı tut, bırakınca zıpla|A D (havada): dön|W S (havada): takla at|Shift (havada): tutuş yap"],
	["Fırtına avı", "E: sensör bırak|K: fotoğraf çek|R (yol dışına savrulunca): çekici çağır"],
	["Tır", "S A D: geri geri dorsenin altına gir|E: dorseyi bağla, yükü teslim et|R: aracı düzelt|Backspace: yükü bırak"],
	["Halı saha", "Sol tık (basılı tut): şut, uzun basınca sert ve yüksek|Sağ tık: baktığın arkadaşına pas; top sende değilken pas iste|Boşluk: topla çalım, topsuz kayarak müdahale|Shift: koş (nefesin biter)|Backspace: çekil"],
	["Lunapark", "Boşluk (basılı tut): elleri havaya kaldır, puan topla|C: dışarıdan bak|W S A D: çarpışan arabayı sür|Sol tık / R: poligonda ateş, doldur|Backspace: oyuncaktan in"],
	["Cezaevi", "1-3 (ranzanın yanında): kefalet, ceza, uyku|E: al, konuş, kapıyı aç|E (basılı tut): kaz, teli kes, kilidi kurcala, gardiyanın kartını al|Shift: koş (duyulur)"],
	["Deniz uçağı", "W S: gazı artır, kes|Boşluk: havalan, tırman|Shift: alçal|E: posta çuvalını at"],
	["Her zaman", "M: harita|T: basılı tut, zaman hızlansın|G: meslek işini al ya da bırak|- +: müzik sesi|Backspace: görevi iptal et|Esc: menü"],
]

var game: Game
var mode := ""      # "", "main", "pause"
var screen := ""    # "root", "save", "load", "settings", "online"

var _root: Control
var _dim: ColorRect
var _shade: TextureRect
var _lane: Lane
var _title: Label
var _sub: Label
var _box: VBoxContainer
var _status: Label
var _side: Label
var _foot: Ui.KeyRow
var _daily: Label
var _daily_head: Label
var _figures: Figures
var _sheet: Sheet
var _editor: LookEditor   # karakter tasarımı: seçenek satırları ve canlı önizleme
var _confirm: Button
var _name_edit: LineEdit   # online ekranı
var _code_edit: LineEdit
var _addr_edit: LineEdit
var _stage: MenuStage


var _was_locked := false  # web: fare tarayıcıda kilitli miydi


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = _make_theme()
	add_child(_root)

	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dim)
	var g := Gradient.new()
	g.set_color(0, Color(Ui.ASFALT.darkened(0.45), 0.94))
	g.set_color(1, Color(Ui.ASFALT.darkened(0.45), 0.0))
	g.add_point(0.45, Color(Ui.ASFALT.darkened(0.45), 0.66))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 4
	_shade = TextureRect.new()
	_shade.texture = gt
	_shade.anchor_right = 0.62
	_shade.anchor_bottom = 1.0
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_shade)
	_lane = Lane.new()
	_lane.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_lane)

	_title = Ui.label(_root, 104, HORIZONTAL_ALIGNMENT_LEFT, Ui.DAR)
	Ui.place(_title, Vector2(0, 0), Rect2(X - 4.0, 44, 1100, 110))
	_sub = Ui.label(_root, 22, HORIZONTAL_ALIGNMENT_LEFT, Ui.METIN, Color(Ui.BOYA, 0.85))
	_sub.add_theme_constant_override("line_spacing", 2)

	_box = VBoxContainer.new()
	_root.add_child(_box)
	_lane.box = _box

	_status = Ui.label(_root, 21, HORIZONTAL_ALIGNMENT_LEFT, Ui.METIN, Ui.SARI)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	Ui.place(_status, Vector2(0, 1), Rect2(X, -104, 860, 64))
	_side = Ui.label(_root, 21, HORIZONTAL_ALIGNMENT_LEFT, Ui.METIN, Color(Ui.BOYA, 0.88))
	_side.add_theme_constant_override("line_spacing", 5)
	Ui.place(_side, Vector2(1, 0), Rect2(-600, 196, 540, 560))
	_daily_head = Ui.label(_root, 34, HORIZONTAL_ALIGNMENT_LEFT, Ui.DAR)
	Ui.place(_daily_head, Vector2(1, 0), Rect2(-600, 190, 540, 40))
	_daily = Ui.label(_root, 21, HORIZONTAL_ALIGNMENT_LEFT, Ui.METIN, Color(Ui.BOYA, 0.88))
	_daily.add_theme_constant_override("line_spacing", 7)
	Ui.place(_daily, Vector2(1, 0), Rect2(-600, 234, 540, 170))
	_figures = Figures.new()
	_figures.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.place(_figures, Vector2(1, 0), Rect2(-600, 446, 540, 300))
	_root.add_child(_figures)
	_sheet = Sheet.new()
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.anchor_right = 1.0
	_sheet.anchor_bottom = 1.0
	_sheet.offset_left = X
	_sheet.offset_right = -60.0
	_sheet.offset_top = 178.0
	_sheet.offset_bottom = -112.0
	_root.add_child(_sheet)
	_editor = LookEditor.new()
	_root.add_child(_editor)
	_foot = Ui.KeyRow.new(17, false, 1.0)
	_foot.text = "Oklar: gez   ·   Enter: seç   ·   Esc: geri"
	Ui.place(_foot, Vector2(1, 1), Rect2(-660, -58, 600, 32))
	_root.add_child(_foot)
	visible = false


# ---------------------------------------------------------------- yardımcılar

func _make_theme() -> Theme:
	var t := Theme.new()
	var n := StyleBoxEmpty.new()
	n.content_margin_top = 2
	n.content_margin_bottom = 2
	for type in ["Button", "CheckButton"]:
		for st in ["normal", "hover", "focus", "pressed", "hover_pressed", "disabled"]:
			t.set_stylebox(st, type, n)
		t.set_font("font", type, Ui.DAR)
		t.set_font_size("font_size", type, 44)
		t.set_constant("outline_size", type, 6)
		t.set_color("font_outline_color", type, Color(0.03, 0.035, 0.04, 0.55))
		t.set_color("font_color", type, Color(Ui.BOYA, 0.82))
		t.set_color("font_disabled_color", type, Color(Ui.BOYA, 0.32))
		for st in ["font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			t.set_color(st, type, Ui.SARI)
	t.set_color("font_pressed_color", "CheckButton", Color(Ui.BOYA, 0.82))
	t.set_icon("checked", "CheckButton", _switch_icon(true))
	t.set_icon("unchecked", "CheckButton", _switch_icon(false))
	var track := Ui.box(Color(Ui.BOYA, 0.22), 0.0, 2)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := Ui.box(Ui.BOYA, 0.0, 2)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	var hot := Ui.box(Ui.SARI, 0.0, 2)
	hot.content_margin_top = 3
	hot.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", hot)
	t.set_stylebox("focus", "HSlider", StyleBoxEmpty.new())
	t.set_icon("grabber", "HSlider", _svg('<svg xmlns="http://www.w3.org/2000/svg" width="14" height="26"><rect width="14" height="26" rx="3" fill="#f5f2e8"/></svg>'))
	t.set_icon("grabber_highlight", "HSlider", _svg('<svg xmlns="http://www.w3.org/2000/svg" width="14" height="26"><rect width="14" height="26" rx="3" fill="#ffc20d"/></svg>'))
	t.set_font_size("font_size", "Label", 25)
	t.set_color("font_color", "Label", Color(Ui.BOYA, 0.9))
	var le := Ui.box(Color(Ui.ASFALT, 0.85), 10.0, 4)
	le.border_width_bottom = 3
	le.border_color = Color(Ui.BOYA, 0.4)
	var lf: StyleBoxFlat = le.duplicate()
	lf.border_color = Ui.SARI
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", lf)
	t.set_color("font_color", "LineEdit", Ui.BOYA)
	t.set_color("caret_color", "LineEdit", Ui.SARI)
	return t


func _svg(code: String) -> ImageTexture:
	var img := Image.new()
	if img.load_svg_from_string(code) != OK:
		img = Image.create(14, 26, false, Image.FORMAT_RGBA8)
		img.fill(Ui.BOYA)
	return ImageTexture.create_from_image(img)


func _switch_icon(on: bool) -> ImageTexture:
	return _svg('<svg xmlns="http://www.w3.org/2000/svg" width="58" height="28"><rect x="1.5" y="1.5" width="55" height="25" rx="5" fill="%s" stroke="%s" stroke-width="3"/><rect x="%d" y="7" width="18" height="14" rx="2" fill="%s"/></svg>'
		% (["#ffc20d", "#ffc20d", 33, "#16181b"] if on else ["none", "#8f8d86", 7, "#8f8d86"]))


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
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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
		if ctl is LookEditor.Row:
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
	if _stage == null:
		_stage = MenuStage.new()
		_stage.game = game
		game.add_child(_stage)
	_stage.start()
	_open("root")


func show_pause() -> void:
	mode = "pause"
	visible = true
	get_tree().paused = true
	game.hud.visible = false
	game.home.ui.visible = not game.home.inside
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_open("root")


func hide_menu() -> void:
	if _stage:
		_stage.stop()
	mode = ""
	visible = false
	_editor.close()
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
	_daily.text = ""
	_daily_head.text = ""
	_figures.items = []
	_editor.close()
	_sheet.set_items([])
	_sheet.offset_top = 178.0
	_box.add_theme_constant_override("separation", 6)
	var main_root := scr == "root" and mode == "main"
	var wide := scr in ["kontroller", "istatistik", "basarim"]  # tablo bütün ekranı kaplar, "Geri" altta kalır
	_dim.color = Color(Ui.ASFALT.darkened(0.3), 0.0 if main_root else (0.86 if wide else 0.62))
	_title.text = {"root": "" if mode == "main" else "DURAKLATILDI", "save": "KAYDET", "load": "KAYIT YÜKLE", "settings": "AYARLAR",
		"online": "ONLİNE", "basarim": "BAŞARIMLAR", "kontroller": "KONTROLLER", "istatistik": "İSTATİSTİKLER", "karakter": "KARAKTERİN"}[scr]
	_sub.text = ""
	if wide:
		Ui.place(_box, Vector2(0, 1), Rect2(X, -92, 400, 54))
	else:
		Ui.place(_box, Vector2(0, 0), Rect2(X, 300 if main_root else 200, 640, 540))
	Ui.place(_sub, Vector2(0, 0), Rect2(X, 206, 700, 60) if main_root else Rect2(X, 154, 900, 30))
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
		"kontroller":
			_controls()
		"istatistik":
			_stats()
		"basarim":
			_achievements()
		"karakter":
			_character()
	_focus_first.call_deferred()


func _main_root() -> void:
	var last := game.saves.latest()
	if last != "":
		_sub.text = "Son kayıt\n" + game.saves.describe(last)
		_side.text = ""
		_button("Devam et", game.continue_game)
	# Yeni oyunun ilk otomatik kaydı eskisinin üstüne yazılır.
	_button("Yeni oyun", _open.bind("karakter"), "Oto kayıt silinir, tekrar bas" if game.saves.exists("oto") else "")
	for s: String in SaveSystem.SLOTS:
		if game.saves.unreadable(s):
			_status.text = "%s okunamadı: dosya bozulmuş." % SaveSystem.slot_title(s)
	_button("Online oyna", _open.bind("online"))
	_button("Kayıt yükle", _open.bind("load"))
	_button("Ayarlar", _open.bind("settings"))
	_button("Kontroller", _open.bind("kontroller"))
	if not WebPort.on():
		_button("Çıkış", game.quit_game)


func _pause_root() -> void:
	_sub.text = "%s   ·   %s   ·   %s" % [game.daynight.clock_text(), Economy.fmt(game.economy.money), game.achievements.title()]
	if game.online.active:
		_sub.text += "   ·   %s" % game.online.city_text
	_button("Devam et", resume)
	if not game.home.inside:
		_button("Harita", func() -> void: game.map.open())
	_button("Karakter", _open.bind("karakter"))
	_button("Başarımlar", _open.bind("basarim"))
	_button("İstatistikler", _open.bind("istatistik"))
	_button("Kaydet", _open.bind("save"))
	_button("Kayıt yükle", _open.bind("load"))
	_button("Ayarlar", _open.bind("settings"))
	_button("Kontroller", _open.bind("kontroller"))
	_button("Şehirden ayrıl (ana menü)" if game.online.active else "Ana menü", game.to_main_menu, "Ana menüye dönmek için tekrar bas")
	if not WebPort.on():
		_button("Oyundan çık", game.quit_game, "Çıkmak için tekrar bas")
	_fit_rows()
	var d := game.daily.menu_text()
	var cut := d.find("\n")
	_daily_head.text = "GÜNLÜK GÖREVLER"
	var rows := d.substr(cut + 1).split("\n")
	for i in rows.size():
		if rows[i].begins_with("·  [TAMAM]"):
			rows[i] = "✓ " + rows[i].trim_prefix("·  [TAMAM]")
		elif rows[i].begins_with("·  "):
			rows[i] = "□  " + rows[i].trim_prefix("·  ")
	_daily.text = "\n".join(rows)
	var s := game.stats
	_figures.items = [
		[SaveSystem.fmt_time(game.play_time), "oynama süresi"],
		[game.story.menu_text().get_slice(" ", 0), "hikâye bölümü"],
		[str(int(s.gorev)), "tamamlanan görev"],
		[("%.1f" % float(s.km)).replace(".", ","), "km yol"],
		["%d/%d" % [game.achievements.done.size(), Achievements.LIST.size()], "başarım"],
		[str(int(s.yakalanma)), "yakalanma"],
	]
	var r := game.saves.block_reason()
	if r != "":
		_status.text = r + "  (Kaydedilmemiş ilerleme menüye dönünce ya da çıkınca kaybolur.)"


## Kısa pencerede on satır da sığsın.
func _fit_rows() -> void:
	var row := clampf((_root.size.y - 200.0 - 70.0) / _box.get_child_count() - 6.0, 30.0, 54.0)
	for b in _box.get_children():
		if b is Button:
			(b as Button).custom_minimum_size.y = row
			(b as Button).add_theme_font_size_override("font_size", roundi(row * 0.81))


func _controls() -> void:
	_button("Geri", back)
	_sheet.set_keys(KEYS)


## Yeni oyunun başında ya da duraklatma menüsünden: hazır bir karakter seç ya da kendininkini tasarla.
func _character() -> void:
	_box.add_theme_constant_override("separation", 2)
	var start := mode == "main"
	_sub.text = "Hazır birini seç ya da baştan yarat. Sonradan duraklatma menüsünden değiştirebilirsin." if start else ""
	_editor.open(_box, Settings.inst.get_value("karakter") if start else OnFoot.look)
	_button("Rastgele", _editor.shuffle)
	_button("Oyuna başla" if start else "Tamam", _character_done)
	_button("Geri", back)
	for b in _box.get_children():
		if b is Button:
			(b as Button).custom_minimum_size.y = 46
			(b as Button).add_theme_font_size_override("font_size", 38)


func _character_done() -> void:
	var look := _editor.look.duplicate()
	Settings.inst.set_value("karakter", look)
	if mode == "main":
		game.new_game(look)
	else:
		game.set_look(look)
		_open("root")


func _stats() -> void:
	_button("Geri", back)
	var items: Array = []
	for line in stats_text().split("\n").slice(2):
		var i := line.find(": ")
		if line.begins_with("    ") and not items.is_empty():
			items[-1][1] += "   ·   " + line.strip_edges()
		elif i > 0:
			items.append([line.substr(0, i), line.substr(i + 2), true])
	_sheet.set_items(items)


func _achievements() -> void:
	_button("Geri", back)
	var a := game.achievements
	_sheet.offset_top = 208.0
	_sub.text = "Unvanın: %s   ·   %d/%d" % [a.title(), a.done.size(), Achievements.LIST.size()]
	var items: Array = []
	for e: Array in Achievements.LIST:
		var got := a.done.has(e[0])
		var more := "  (%d/%d)" % [int(minf(a.value(e[3]), float(e[4]))), int(e[4])] if int(e[4]) > 1 and not got else ""
		items.append([("✓ " if got else "") + String(e[1]), String(e[2]) + more, got])
	_sheet.set_items(items)


func stats_text() -> String:
	var s := game.stats
	var tur: Array = s.get("gorev_tur", [0, 0, 0, 0])
	return "İSTATİSTİKLER\n\nOynama süresi: %s\nHikâye: %s\nTamamlanan görev: %d\n    kurye %d · hırsızlık %d · soygun %d · zamana karşı %d\nGörevlerden kazanç: %s\nTaksi seferi: %d   ·   taksiden kazanç: %s\nSokak yarışı: %d   ·   birincilik: %d   ·   kazanç: %s\nİşletme: %d/%d   ·   saatlik gelir: %s   ·   toplam: %s\nİhraç edilen araç: %d   ·   kazanç: %s\nBugünün ihracat listesi: %s\nKayıp kaset: %d/%d   ·   modifiyeye harcanan: %s\nPara nakil: %d soygun, %s   ·   kanunsuz: seviye %d, %s\nİtfaiye: %d yangın söndürüldü, en büyüğü %d   ·   kazanç: %s\nBüyük soygun: %d vurgun (%d temiz), en büyüğü %s   ·   kazanç: %s\nHavaray: %d yolculuk   ·   makinist: %d durak (%d tam çizgide), %d tur, %s\nDrift rekoru: %s puan   ·   driftten kazanç: %s\nMotosiklet: rekor %s puan   ·   makas: %d   ·   en uzun tek teker: %.1f sn   ·   kazanç: %s\nAtlama rampası: %d/%d   ·   en uzun atlayış: %d m\nKapkaç: %d çanta sahibine, %d kendine   ·   kazanç: %s\nYumruk dövüşü: %d nakavt   ·   kulüp: %d/%d rakip, %s   ·   araba sörfü: en uzun %d m\nYol arkadaşı: %d kişi memnun indi, %s   ·   yerdekine hakaret: %d\nHurda Arenası: %d/%d lig   ·   %d galibiyet, %d hurda   ·   kazanç: %s\nHız kamerası: %d/%d   ·   en yüksek ölçüm: %d km/sa\nÖdül avı: %d kaçak   ·   kazanç: %s   ·   günlük görev: %d\nKaçakçılık: %d teslim, %s   ·   aşılan barikat: %d   ·   albüm: %d/%d\nSokak dostları: %d/%d   ·   sevilen hayvan: %d   ·   bardak oyunu: %s\nEv hayatı: %s   ·   maaş: %s   ·   gerçekleşen istek: %d\nDeniz: %d balık (en ağırı %.1f kg, %d/%d tür), %s   ·   %d kurtarma, %d tur, %s\nDalış: %d dalış (en derin %.0f m), %d inci, %d/%d amfora   ·   kazanç: %s\nKayak: slalom %s, stil %s   ·   %d inişte altın   ·   çığdan kaçış: %d   ·   %.1f km   ·   kazanç: %s\nHava: %d ambulans, %d tur (en iyi %s), %d paraşüt, %d posta   ·   kazanç: %s\nKeşif: %d/%d yer   ·   kadim eser: %d/%d   ·   feribot: %d\nMağaralar: %d kristal   ·   sandık: %d/3   ·   kazanç: %s\nFırtına avı: %d av, %d altın   ·   hortumla uçuş: %d   ·   kazanç: %s\nAğır yük: %d teslim, %d/%d yıldız   ·   en uzun seri: %d   ·   kazanç: %s\nCezaevi: %d kez girdin   ·   firar: %d (%d kimse fark etmeden), %d/4 yol   ·   kazanç: %s\nHalı saha: %d maç, %d galibiyet   ·   %d gol, %d asist   ·   kupa: %d/6   ·   kazanç: %s\nLunapark: %d biniş, %d bilet   ·   rekorlar: tren %d, kule %d, pist %d, poligon %d\nCanavarlar: %d zombi, %d ejderha   ·   sürü: %d dalga   ·   hazine: %d/3   ·   %s\nÇalınan araç: %d   ·   sürülen türler: %d/%d   ·   yol: %.1f km\nPolis helikopteri: %d kez atlatıldı, %d kez düşürüldü\nYakalanma: %d   ·   hastanelik: %d   ·   hurdaya dönen araç: %d" % [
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
		int(s.get("nakavt", 0)), game.club.level, FightClub.FOES.size(), Economy.fmt(int(s.get("kulup_kazanc", 0))), int(s.get("araba_sorf_rekor", 0)),
		int(s.get("kafadar", 0)), Economy.fmt(int(s.get("kafadar_kazanc", 0))), int(s.get("hakaret", 0)),
		game.derby.level, Derby.LEAGUES.size(), int(s.get("derbi_galibiyet", 0)), int(s.get("derbi_hurda", 0)), Economy.fmt(int(s.get("derbi_kazanc", 0))),
		game.cameras.count(), SpeedCameras.COUNT, int(s.get("kamera_rekor", 0)),
		int(s.get("odul_avi", 0)), Economy.fmt(int(s.get("odul_kazanc", 0))), int(s.get("gunluk", 0)),
		int(s.get("kacak", 0)), Economy.fmt(int(s.get("kacak_kazanc", 0))), int(s.get("barikat_gecis", 0)), game.photos.count(), game.photos.total(),
		game.street.friends.size(), StreetLife.FRIENDS.size(), int(s.get("hayvan_sev", 0)), Economy.fmt(int(s.get("bardak_kazanc", 0))),
		game.life.job_title() if game.life.job != "" else "işsiz", Economy.fmt(int(s.get("maas", 0))), game.life.wishes_done,
		int(s.get("balik", 0)), float(s.get("balik_rekor", 0.0)), game.sea.fishing.seen.size(), SeaFishing.SPECIES.size(), Economy.fmt(int(s.get("balik_kazanc", 0))), int(s.get("deniz_kurtarma", 0)), int(s.get("deniz_tur", 0)), Economy.fmt(int(s.get("deniz_kazanc", 0))),
		int(s.get("dalis", 0)), float(s.get("dalis_derin", 0.0)), int(s.get("inci", 0)), game.sea.dive.found.size(), Dive.AMPHORAS.size(), Economy.fmt(int(s.get("dalis_kazanc", 0))),
		Ski.secs(game.poyraz.ski.best.slalom) if float(game.poyraz.ski.best.slalom) > 0.0 else "-", "%s puan" % Ski.num(int(game.poyraz.ski.best.stil)), int(s.get("kayak_altin", 0)), int(s.get("cig", 0)), float(s.get("kayak_km", 0.0)), Economy.fmt(int(s.get("kayak_kazanc", 0))),
		int(s.get("hava_ambulans", 0)), int(s.get("hava_tur", 0)), SeaRace.fmt(game.air.tour.best) if game.air.tour.best > 0.0 else "-", int(s.get("parasut", 0)), int(s.get("posta", 0)), Economy.fmt(int(s.get("hava_kazanc", 0))),
		game.poyraz.explore.found.size(), game.poyraz.explore.places.size(), game.poyraz.explore.relics.size(), Explore.RELICS.size(), int(s.get("feribot", 0)),
		int(s.get("kristal", 0)), int(s.get("magara_sandik", 0)), Economy.fmt(int(s.get("magara_kazanc", 0))),
		int(s.get("firtina_av", 0)), int(s.get("firtina_altin", 0)), int(s.get("hortum_ucus", 0)), Economy.fmt(int(s.get("firtina_kazanc", 0))),
		int(s.get("tir_teslim", 0)), int(s.get("tir_yildiz", 0)), Haul.KINDS.size() * 3, int(s.get("tir_seri", 0)), Economy.fmt(int(s.get("tir_kazanc", 0))),
		int(s.get("hapis", 0)), int(s.get("firar", 0)), int(s.get("firar_temiz", 0)), game.prison.routes_done(), Economy.fmt(int(s.get("firar_kazanc", 0))),
		int(s.get("mac", 0)), int(s.get("mac_galibiyet", 0)), int(s.get("gol", 0)), int(s.get("asist", 0)), game.football.level, Economy.fmt(int(s.get("mac_kazanc", 0))), int(s.get("lunapark_binis", 0)), int(s.get("lunapark_bilet", 0)), int(s.get("yildirim_rekor", 0)), int(s.get("kule_rekor", 0)), int(s.get("carpisan_rekor", 0)), int(s.get("poligon_rekor", 0)),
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
	var saves := game.saves
	for slot: String in SaveSystem.SLOTS:
		if save_mode and slot == "oto":
			continue
		var has := saves.exists(slot)
		var b := _button(saves.describe(slot), _slot_pressed.bind(slot, save_mode), "Üzerine yazmak için tekrar bas" if save_mode and has else "")
		b.add_theme_font_override("font", Ui.METIN)
		b.add_theme_font_size_override("font_size", 23)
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
	e.custom_minimum_size = Vector2(430, 50)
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
	_box.add_theme_constant_override("separation", 0)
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
			if k.begins_with("online_") or k == "karakter":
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
	l.custom_minimum_size = Vector2(300, 44)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = stp
	s.value = float(Settings.inst.get_value(key))
	s.custom_minimum_size = Vector2(240, 34)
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
	_setting_font(b)
	b.text = "%s:  %s" % [text, label.call()]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(func() -> void:
		Settings.inst.set_value(key, posmod(int(Settings.inst.get_value(key)) - 1, count))
		b.text = "%s:  %s" % [text, label.call()])
	b.mouse_entered.connect(func() -> void: b.grab_focus())
	_box.add_child(b)


func _toggle(text: String, key: String) -> void:
	var c := CheckButton.new()
	_setting_font(c)
	c.text = text
	c.button_pressed = bool(Settings.inst.get_value(key))
	c.custom_minimum_size = Vector2(0, 44)
	c.toggled.connect(func(on: bool) -> void: Settings.inst.set_value(key, on))
	c.mouse_entered.connect(func() -> void: c.grab_focus())
	_box.add_child(c)


func _setting_font(b: Button) -> void:
	b.add_theme_font_override("font", Ui.METIN)
	b.add_theme_font_size_override("font_size", 25)


# ---------------------------------------------------------------- parçalar

## Seçili satıra soldan uzanan sarı yol çizgisi.
class Lane extends Control:
	var box: Control
	var _y := -1.0
	var _k := 0.0
	var _drawn := Vector2(-1, -1)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			_y = -1.0
			_k = 0.0
			return
		var f := get_viewport().gui_get_focus_owner()
		if f == null or box == null or not box.is_ancestor_of(f):
			_k = move_toward(_k, 0.0, delta * 6.0)
		else:
			var y := f.global_position.y + f.size.y * 0.5
			_y = y if _y < 0.0 else lerpf(_y, y, 1.0 - exp(-delta * 22.0))
			_k = move_toward(_k, 1.0, delta * 5.0)
		var now := Vector2(roundf(_y * 2.0), roundf(_k * 50.0))
		if now != _drawn:
			_drawn = now
			queue_redraw()

	func _draw() -> void:
		if _k > 0.0:
			draw_rect(Rect2(0, _y - 5.0, (X - 22.0) * ease(_k, 0.4), 10), Ui.SARI)


## Büyük rakamlar, altında küçük açıklama (3 sütun).
class Figures extends Control:
	var items: Array = []:
		set(v):
			items = v
			queue_redraw()

	func _draw() -> void:
		for i in items.size():
			var at := Vector2((i % 3) * size.x / 3.0, floorf(i / 3.0) * 118.0)
			var fs := 58
			while fs > 26 and Ui.text_w(Ui.DAR, items[i][0], fs) > size.x / 3.0 - 16.0:
				fs -= 2
			Ui.draw(self, Ui.DAR, at + Vector2(0, 52), items[i][0], fs, Ui.BOYA)
			Ui.draw(self, Ui.METIN, at + Vector2(0, 80), items[i][1], 18, Color(Ui.BOYA, 0.7))


## Tam ekran tablo: üç sütunda başlık ve açıklama (istatistik, başarım) ya da tuş listeleri (kontroller).
## Pencereye sığmayan liste tekerlekle, yukarı/aşağı tuşlarıyla kaydırılır.
class Sheet extends Control:
	var _items: Array = []   # [başlık, yazı, parlak?]
	var _keys: Array = []
	var over := 0.0          # sığmayan yükseklik (0: hepsi görünüyor)
	var top := 0.0           # kaydırma
	var _want := 0.0

	func _init() -> void:
		clip_contents = true

	func set_items(v: Array) -> void:
		_items = v
		_keys = []
		_rewind()

	func set_keys(v: Array) -> void:
		_items = []
		_keys = v
		_rewind()

	func _rewind() -> void:
		over = 0.0
		top = 0.0
		_want = 0.0
		queue_redraw()

	func scroll_by(px: float) -> void:
		_want = clampf(_want + px, 0.0, over)

	func _process(delta: float) -> void:
		_want = minf(_want, over)
		if not is_equal_approx(top, _want):
			top = _want if absf(top - _want) < 0.5 else lerpf(top, _want, 1.0 - exp(-delta * 18.0))
			queue_redraw()

	func _input(e: InputEvent) -> void:
		if over <= 0.0 or not is_visible_in_tree():
			return
		var d := 0.0
		if e is InputEventMouseButton and e.is_pressed():
			var b := (e as InputEventMouseButton).button_index
			d = 1.0 if b == MOUSE_BUTTON_WHEEL_DOWN else (-1.0 if b == MOUSE_BUTTON_WHEEL_UP else 0.0)
		elif e.is_action_pressed("ui_down", true):
			d = 1.0
		elif e.is_action_pressed("ui_up", true):
			d = -1.0
		if d != 0.0:
			scroll_by(d * 92.0)
			get_viewport().set_input_as_handled()

	func _bar(tall: float) -> void:
		over = maxf(tall - size.y, 0.0)
		if over <= 0.0:
			return
		var h := size.y * size.y / tall
		draw_rect(Rect2(size.x - 6.0, 0, 4, size.y), Color(Ui.BOYA, 0.12))
		draw_rect(Rect2(size.x - 6.0, minf(top, over) / over * (size.y - h), 4, h), Ui.SARI)

	func _draw() -> void:
		var cols := 3 if size.x > 1150.0 else 2
		var cw := size.x / cols
		if not _keys.is_empty():
			_draw_keys(cols, cw)
			return
		if _items.is_empty():
			return
		var rows := ceili(float(_items.size()) / cols)
		var rh := clampf(size.y / rows, 47.0, 58.0)
		_bar(rows * rh)
		for i in _items.size():
			var it: Array = _items[i]
			var at := Vector2(floorf(float(i) / rows) * cw, (i % rows) * rh)
			if over > 0.0:         # kaydırılırken soldan sağa okunur
				at = Vector2((i % cols) * cw, floorf(float(i) / cols) * rh - top)
				if at.y < -rh or at.y > size.y:
					continue
			var on: bool = it[2]
			Ui.draw(self, Ui.DAR, at + Vector2(0, 20), it[0], 21, Ui.SARI if on else Color(Ui.BOYA, 0.62), 0)
			var fs := 18
			while fs > 12 and Ui.text_w(Ui.METIN, it[1], fs) > cw - 26.0:
				fs -= 1
			Ui.draw(self, Ui.METIN, at + Vector2(0, 41), it[1], fs, Color(Ui.BOYA, 0.95 if on else 0.6), 0)

	func _draw_keys(cols: int, cw: float) -> void:
		var x := 0
		var y: Array[float] = []
		y.resize(cols)
		y.fill(0.0)
		for g: Array in _keys:
			x = y.find(y.min())
			var at := Vector2(x * cw, y[x] - top)
			Ui.draw(self, Ui.DAR, at + Vector2(0, 26), String(g[0]), 32, Ui.SARI, 0)
			at.y += 40.0
			for line in String(g[1]).split("|"):
				var i := line.find(": ")
				var key := line.substr(0, i)
				var kw := maxf(Ui.text_w(Ui.DAR, key, 18) + 14.0, 28.0)
				draw_style_box(Ui.box(Color(0.55, 0.54, 0.5), 0.0, 4), Rect2(at.x, at.y + 5.0, kw, 24))
				draw_style_box(Ui.box(Ui.BOYA, 0.0, 4), Rect2(at.x, at.y + 2.0, kw, 24))
				draw_string(Ui.DAR, at + Vector2((kw - Ui.text_w(Ui.DAR, key, 18)) * 0.5, 20.5), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Ui.ASFALT)
				Ui.draw(self, Ui.METIN, at + Vector2(maxf(kw + 12.0, 104.0), 21.0), line.substr(i + 2), 20, Color(Ui.BOYA, 0.92), 0)
				at.y += 32.0
			y[x] = at.y + top + 22.0
		_bar(y.max() - 22.0)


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
