class_name HomeUI
extends CanvasLayer
## Ev modunun arayüzü: ihtiyaç çubukları, ruh hâli, saat ve hız düğmeleri, iş sırası, eşya kataloğu,
## tadilat, ilişkiler ve meslek panelleri, tıklanan eşya ya da kişinin iş menüsü, kısa haberler ve karartma.

const ACCENT := Color(0.2, 0.78, 0.66)
const DARK := Color(0.07, 0.09, 0.12, 0.88)
const PANELS := {"al": "Eşya al (B)", "tadilat": "Tadilat", "iliski": "Komşular", "is": "Meslek ve beceri"}

var home: Home
var life: Life
var game: Game
var panel := ""

var _root: Control
var _fade: ColorRect
var _bars := {}
var _bar_lbl := {}
var _mood: Label
var _mood_bar: ProgressBar
var _wish: Label
var _clock: Label
var _money: Label
var _speed_btns: Array[Button] = []
var _queue: VBoxContainer
var _queue_sig := ""
var _side: PanelContainer
var _side_box: VBoxContainer
var _side_title: Label
var _tabs := {}
var _popup: PanelContainer
var _popup_box: VBoxContainer
var _toast: Label
var _toast_tw: Tween
var _hint: Label
var _tip: Label
var _bill: Button
var _work: Button
var _auto: CheckButton
var _cat := 0
var _t := 0.0
var _fade_tw: Tween


func _ready() -> void:
	layer = 12
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = _theme()
	add_child(_root)
	_build_top()
	_build_bottom()
	_build_side()
	_toast = _label(26, Color(1.0, 0.96, 0.8), HORIZONTAL_ALIGNMENT_CENTER)
	_place(_toast, Vector2(0.5, 0), Rect2(-600, 78, 1200, 40))
	_toast.modulate.a = 0.0
	_popup = PanelContainer.new()
	_popup.visible = false
	_root.add_child(_popup)
	_popup_box = VBoxContainer.new()
	_popup_box.add_theme_constant_override("separation", 3)
	_popup.add_child(_popup_box)
	_tip = _label(20, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_root.visible = false
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	life.changed.connect(func() -> void:
		if _root.visible:
			_refresh_panel.call_deferred())


# ---------------------------------------------------------------- kurulum

func _style(bg: Color, margin := 10, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(8)
	s.set_content_margin_all(margin)
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(2)
	return s


func _theme() -> Theme:
	var t := Theme.new()
	for type in ["Button", "CheckButton"]:
		t.set_stylebox("normal", type, _style(Color(0.16, 0.2, 0.25, 0.95), 8))
		t.set_stylebox("hover", type, _style(ACCENT.darkened(0.2), 8))
		t.set_stylebox("pressed", type, _style(ACCENT.darkened(0.35), 8))
		t.set_stylebox("hover_pressed", type, _style(ACCENT.darkened(0.2), 8))
		t.set_stylebox("disabled", type, _style(Color(0.12, 0.13, 0.15, 0.7), 8))
		t.set_stylebox("focus", type, StyleBoxEmpty.new())
		t.set_font_size("font_size", type, 19)
		t.set_color("font_color", type, Color(0.95, 0.96, 0.97))
		t.set_color("font_disabled_color", type, Color(1, 1, 1, 0.4))
	t.set_stylebox("panel", "PanelContainer", _style(DARK, 12, Color(1, 1, 1, 0.08)))
	t.set_font_size("font_size", "Label", 19)
	return t


func _label(size: int, col: Color, align: HorizontalAlignment, parent: Node = null) -> Label:
	var l := Label.new()
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent else _root).add_child(l)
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


func _btn(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE  # Boşluk ve oklar kameraya ve zamana kalsın
	b.pressed.connect(func() -> void:
		Sfx.play("switch", Vector3.INF, -12.0)
		cb.call())
	parent.add_child(b)
	return b


func _bar(col: Color, h := 14.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_stylebox_override("background", _style(Color(0, 0, 0, 0.5), 0))
	b.add_theme_stylebox_override("fill", _style(col, 0))
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _build_top() -> void:
	var p := PanelContainer.new()
	_place(p, Vector2(0, 0), Rect2(16, 14, 420, 52))
	_root.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	p.add_child(row)
	_clock = _label(24, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, row)
	_clock.custom_minimum_size = Vector2(180, 0)
	for i in 4:
		var b := _btn(row, ["II", "1x", "3x", "8x"][i], func() -> void: home.set_speed(i))
		b.custom_minimum_size = Vector2(48, 0)
		_speed_btns.append(b)
	_queue = VBoxContainer.new()
	_queue.add_theme_constant_override("separation", 6)
	_place(_queue, Vector2(0, 0), Rect2(16, 84, 320, 300))
	_queue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_queue)
	_money = _label(34, Color(0.45, 1.0, 0.5), HORIZONTAL_ALIGNMENT_RIGHT)
	_place(_money, Vector2(1, 0), Rect2(-380, 12, 360, 46))
	_hint = _label(17, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER)
	_place(_hint, Vector2(0.5, 1), Rect2(-620, -262, 1240, 28))


func _build_bottom() -> void:
	var p := PanelContainer.new()
	p.anchor_left = 0.0
	p.anchor_right = 1.0
	p.anchor_top = 1.0
	p.anchor_bottom = 1.0
	p.offset_left = 16
	p.offset_right = -16
	p.offset_top = -196
	p.offset_bottom = -14
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	p.add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(330, 0)
	row.add_child(left)
	_mood = _label(24, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, left)
	_mood_bar = _bar(Color.WHITE, 16.0)
	left.add_child(_mood_bar)
	_wish = _label(17, Color(0.85, 0.9, 1.0), HORIZONTAL_ALIGNMENT_LEFT, left)
	_wish.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wish.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var g := GridContainer.new()
	g.columns = 2
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 24)
	g.add_theme_constant_override("v_separation", 12)
	row.add_child(g)
	for n: String in LifeData.NEEDS:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(v)
		_bar_lbl[n] = _label(18, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, v)
		var b := _bar(Color.GREEN, 14.0)
		v.add_child(b)
		_bars[n] = b
	var right := GridContainer.new()
	right.columns = 2
	right.add_theme_constant_override("h_separation", 8)
	right.add_theme_constant_override("v_separation", 8)
	row.add_child(right)
	for k: String in PANELS:
		_tabs[k] = _btn(right, PANELS[k], toggle_panel.bind(k))
		(_tabs[k] as Button).custom_minimum_size = Vector2(190, 36)
	_work = _btn(right, "İşe git", func() -> void: home.go_work())
	_bill = _btn(right, "Fatura yok", func() -> void: life.pay_bill())
	_auto = CheckButton.new()
	_auto.text = "Kendi hâline bırak"
	_auto.focus_mode = Control.FOCUS_NONE
	_auto.toggled.connect(func(on: bool) -> void: life.autonomy = on)
	right.add_child(_auto)
	_btn(right, "Evden çık", func() -> void: home.ask_leave())


func _build_side() -> void:
	_side = PanelContainer.new()
	_side.anchor_left = 1.0
	_side.anchor_right = 1.0
	_side.anchor_bottom = 1.0
	_side.offset_left = -476
	_side.offset_right = -16
	_side.offset_top = 68
	_side.offset_bottom = -240
	_side.visible = false
	_root.add_child(_side)
	var v := VBoxContainer.new()
	_side.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_side_title = _label(25, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, head)
	_side_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn(head, " X ", func() -> void: close_panel())
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_side_box = VBoxContainer.new()
	_side_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_box.add_theme_constant_override("separation", 6)
	sc.add_child(_side_box)


# ---------------------------------------------------------------- aç, kapat, karart

func show_home() -> void:
	visible = true
	_root.visible = true
	_queue_sig = "-"
	_auto.set_pressed_no_signal(life.autonomy)
	close_panel()


func hide_home() -> void:
	_root.visible = false
	close_panel()
	close_popup()


func fade(out: bool) -> void:
	visible = true
	if _fade_tw:
		_fade_tw.kill()
	_fade_tw = create_tween()
	_fade_tw.tween_property(_fade, "color:a", 1.0 if out else 0.0, 0.3)
	await _fade_tw.finished


func toast(text: String) -> void:
	_toast.text = text
	if _toast_tw:
		_toast_tw.kill()
	_toast.modulate.a = 1.0
	_toast_tw = create_tween()
	_toast_tw.tween_interval(3.6)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.6)


func saved() -> void:
	if _toast.modulate.a < 0.05:
		toast("Oyun otomatik kaydedildi")


func toggle_panel(k: String) -> void:
	if panel == k:
		close_panel()
		return
	close_popup()
	panel = k
	home.set_mode("al" if k == "al" else "yasa")
	_side.visible = true
	_refresh_panel()


func close_panel() -> void:
	panel = ""
	_side.visible = false
	home.set_mode("yasa")


func close_popup() -> bool:
	var was := _popup.visible
	_popup.visible = false
	return was


## Esc: önce menü, sonra panel kapanır. Kapanan bir şey varsa true.
func close_any() -> bool:
	if close_popup():
		return true
	if panel != "":
		close_panel()
		return true
	return false


# ---------------------------------------------------------------- iş menüsü

## rows: [[yazı, Callable ya da null, devre dışı mı]]
func open_popup(title: String, rows: Array, at: Vector2) -> void:
	for c in _popup_box.get_children():
		_popup_box.remove_child(c)
		c.queue_free()
	_label(21, ACCENT.lightened(0.35), HORIZONTAL_ALIGNMENT_LEFT, _popup_box).text = title
	for r: Array in rows:
		var cb: Callable = r[1]
		var b := _btn(_popup_box, r[0], func() -> void:
			close_popup()
			cb.call())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(250, 0)
		b.disabled = r.size() > 2 and bool(r[2])
	_popup.visible = true
	_popup.reset_size()
	var vs := _root.size
	var sz := _popup.get_combined_minimum_size()
	_popup.position = Vector2(clampf(at.x + 14.0, 8.0, vs.x - sz.x - 8.0), clampf(at.y - 20.0, 8.0, maxf(vs.y - sz.y - 238.0, 8.0)))


func item_menu(it: HomeGrid.Item, at: Vector2) -> void:
	var rows: Array = []
	for act: String in it.data().isler:
		var a: Dictionary = LifeData.ACTS[act]
		var why := home.act_block(act, it)
		var text := String(a.ad)
		if a.has("para"):
			text += "  (%s)" % Economy.fmt(int(a.para))
		if why != "":
			text += "  · " + why
		var cb := func() -> void: home.do(act, it)
		match act:
			"davet":
				text += "..."
				cb = func() -> void: _pick_friend(it, at)
			"isbul":
				text += "..."
				cb = func() -> void: _pick_job(it, at)
			"kiyafet":
				text += "..."
				cb = func() -> void: _pick_outfit(it, at)
		rows.append([text, cb, why != ""])
	open_popup(it.data().ad, rows, at)


func _pick_friend(it: HomeGrid.Item, at: Vector2) -> void:
	var rows: Array = []
	for id: String in life.people():
		if home.guest(id) == null and life.rel[id].durum != "es":
			rows.append(["%s  ·  %s" % [life.npc(id).ad, life.status_name(id)], func() -> void: home.do("davet", it, id)])
	open_popup("Kimi arayacaksın?", rows, at)


func _pick_job(it: HomeGrid.Item, at: Vector2) -> void:
	var rows: Array = []
	for id: String in LifeData.CAREERS:
		var c: Dictionary = LifeData.CAREERS[id]
		rows.append(["%s: %s  ·  %s/gün  ·  %02d:00" % [c.ad, c.unvan[0], Economy.fmt(int(c.ucret[0])), int(c.saat)], func() -> void: home.do("isbul", it, id), life.job == id])
	open_popup("Hangi iş?", rows, at)


func _pick_outfit(it: HomeGrid.Item, at: Vector2) -> void:
	var rows: Array = []
	for i in LifeData.OUTFITS.size():
		rows.append([String(LifeData.OUTFITS[i][0]), func() -> void: home.do("kiyafet", it, i), life.outfit == i])
	open_popup("Ne giyeceksin?", rows, at)


func npc_menu(s: HomeSim, at: Vector2) -> void:
	var rows: Array = []
	for act: String in LifeData.SOCIAL:
		var why := life.social_block(act, s.who)
		if why == "gizli":
			continue
		var a: Dictionary = LifeData.SOCIAL[act]
		rows.append([String(a.ad) + ("  (%s)" % Economy.fmt(int(a.para)) if a.has("para") else "") + ("  · " + why if why != "" else ""),
			func() -> void: home.social(act, s), why != ""])
	open_popup("%s  ·  %s" % [s.title(), life.status_name(s.who)], rows, at)


func self_menu(at: Vector2) -> void:
	var rows: Array = [["Sırayı temizle", func() -> void: home.me.clear(), life.working]]
	if life.job != "":
		rows.append(["İşe git", func() -> void: home.go_work(), life.work_block() != ""])
	open_popup("Sen  ·  keyfin: %s" % Life.lower(life.mood_name()), rows, at)


# ---------------------------------------------------------------- yan paneller

func _refresh_panel() -> void:
	if panel == "" or not _side.visible:
		return
	for c in _side_box.get_children():
		_side_box.remove_child(c)
		c.queue_free()
	_side_title.text = String(PANELS[panel]).replace(" (B)", "")
	match panel:
		"al":
			_panel_buy()
		"tadilat":
			_panel_renovate()
		"iliski":
			_panel_people()
		"is":
			_panel_job()


func _text(t: String, size := 18, col := Color(0.9, 0.93, 0.96)) -> Label:
	var l := _label(size, col, HORIZONTAL_ALIGNMENT_LEFT, _side_box)
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(410, 0)
	return l


func _panel_buy() -> void:
	var tabs := GridContainer.new()
	tabs.columns = 3
	_side_box.add_child(tabs)
	for i in LifeData.CATS.size():
		var b := _btn(tabs, LifeData.CATS[i], func() -> void:
			_cat = i
			_refresh_panel())
		b.custom_minimum_size = Vector2(134, 0)
		if i == _cat:
			b.add_theme_stylebox_override("normal", _style(ACCENT.darkened(0.3), 8))
	for id: String in LifeData.ITEMS:
		var d: Dictionary = LifeData.ITEMS[id]
		if int(d.kat) != _cat:
			continue
		var b := _btn(_side_box, "%s   %s" % [d.ad, Economy.fmt(int(d.fiyat))], func() -> void: home.buy(id))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = game.economy.money < int(d.fiyat)
		var what: Array[String] = []
		for act: String in d.isler:
			what.append(Life.lower(LifeData.ACTS[act].ad))
		if int(d.dekor) > 0:
			what.append("dekor +%d" % int(d.dekor))
		if what.size() > 0:
			_text("    " + ", ".join(what), 15, Color(0.7, 0.78, 0.84))
	_text("Evdeki bir eşyaya tıklarsan yerinden kaldırırsın.\nR: döndür   Sol tık: koy   Delete: sat (%%%d)   Sağ tık: vazgeç" % roundi(Life.SELL * 100.0), 16, Color(1.0, 0.9, 0.6))


func _panel_renovate() -> void:
	_text("Yeni odalar", 21, ACCENT.lightened(0.3))
	for id: int in LifeData.ROOMS:
		var r: Dictionary = LifeData.ROOMS[id]
		if int(r.fiyat) == 0:
			continue
		var have := life.rooms.has(id)
		var b := _btn(_side_box, "%s   %s" % [r.ad, "senin" if have else Economy.fmt(int(r.fiyat))], func() -> void:
			if life.buy_room(id):
				home.renovate())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = have or game.economy.money < int(r.fiyat)
	_text("Duvar boyası  (%s)" % Economy.fmt(LifeData.PAINT_COST), 21, ACCENT.lightened(0.3))
	_swatches(LifeData.WALLS, 1, life.wall, func(i: int) -> void:
		if life.set_wall(i):
			home.renovate())
	_text("Döşeme  (%s)" % Economy.fmt(LifeData.FLOOR_COST), 21, ACCENT.lightened(0.3))
	_swatches(LifeData.FLOORS, 2, life.floor_i, func(i: int) -> void:
		if life.set_floor(i):
			home.renovate())


func _swatches(list: Array, col_i: int, cur: int, cb: Callable) -> void:
	var g := GridContainer.new()
	g.columns = 2
	_side_box.add_child(g)
	for i in list.size():
		var col: Color = list[i][col_i]
		var b := _btn(g, ("● " if i == cur else "") + String(list[i][0]), func() -> void: cb.call(i))
		b.custom_minimum_size = Vector2(202, 40)
		b.add_theme_stylebox_override("normal", _style(col, 8, Color.WHITE if i == cur else Color.TRANSPARENT))
		b.add_theme_stylebox_override("hover", _style(col.lightened(0.15), 8, ACCENT))
		var fc := Color(0.08, 0.08, 0.1) if col.get_luminance() > 0.42 else Color.WHITE
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, fc)


func _meter(text: String, v: float, col: Color) -> void:
	var row := HBoxContainer.new()
	_side_box.add_child(row)
	var l := _label(17, Color(0.85, 0.89, 0.93), HORIZONTAL_ALIGNMENT_LEFT, row)
	l.text = text
	l.custom_minimum_size = Vector2(170, 0)
	var b := _bar(col, 12.0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.value = v
	row.add_child(b)


func _panel_people() -> void:
	for id: String in life.people():
		var d := life.npc(id)
		_text("%s, %s  ·  %s%s" % [d.ad, d.tanim, life.status_name(id), "  (evde)" if home.guest(id) else ""], 19, Color.WHITE)
		_meter("Dostluk", life.friend(id), Color(0.4, 0.85, 0.5))
		if life.love(id) > 0.0:
			_meter("Aşk", life.love(id), Color(1.0, 0.45, 0.6))
		if life.rel[id].durum != "":
			_btn(_side_box, "Ayrıl", func() -> void:
				life.break_up(id)
				var s := home.guest(id)
				if s:
					home.send_home(s, "Hoşça kal."))
	_text("Bir komşunu telefondan davet et ya da sokakta selam verdiğin birini evine çağır. Misafire tıklayıp sohbet edebilir, şaka yapabilir, çay ikram edebilirsin.", 16, Color(1.0, 0.9, 0.6))


func _panel_job() -> void:
	if life.job == "":
		_text("Şu an işin yok.\nTelefondan ya da bilgisayardan \"İş bul\" ile bir meslek seç.")
	else:
		var c: Dictionary = LifeData.CAREERS[life.job]
		_text("%s  (%d/5)" % [life.job_title(), life.job_level + 1], 22, Color.WHITE)
		_text("%s  ·  %s/gün  ·  mesai %02d:00-%02d:00" % [c.ad, Economy.fmt(life.job_pay()), int(c.saat), (int(c.saat) + int(c.sure)) % 24])
		_meter("Performans", life.perf, Color(1.0, 0.8, 0.35))
		_text(life.promo_text(), 16, Color(1.0, 0.9, 0.6))
		_btn(_side_box, "İşten ayrıl", func() -> void: life.set_job(""))
	_text("Beceriler", 21, ACCENT.lightened(0.3))
	for s: String in LifeData.SKILLS:
		_meter("%s  %d/5" % [LifeData.SKILLS[s], life.level(s)], life.level_progress(s) * 100.0, ACCENT)
	_text("Ev", 21, ACCENT.lightened(0.3))
	_text("Eşyaların değeri: %s\nBir sonraki fatura: %s (%d saat sonra)\nGüzel ev keyfi: +%d" % [Economy.fmt(life.home_value()), Economy.fmt(life.bill_amount()), ceili(life.next_bill - life.clock), roundi(life.decor())])
	if life.buffs.size() > 0:
		_text("Ruh hâlini etkileyenler", 21, ACCENT.lightened(0.3))
		for b: Array in life.buffs:
			_text("%s  %+d  (%d saat)" % [b[0], roundi(float(b[1])), ceili(float(b[2]) - life.clock)], 17, Color(0.6, 1.0, 0.65) if float(b[1]) > 0.0 else Color(1.0, 0.65, 0.55))


# ---------------------------------------------------------------- her kare

func _process(delta: float) -> void:
	if not _root.visible or not home.inside:
		return
	_t += delta
	var m := life.mood()
	var row := LifeData.mood_row(m)
	_mood.text = "Keyfin: %s" % row[1]
	_mood.add_theme_color_override("font_color", row[2])
	_mood_bar.value = m
	(_mood_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = row[2]
	var ws := "İstekler"
	for w: String in life.wishes:
		ws += "\n• %s  (+%s)" % [LifeData.WISHES[w][0], Economy.fmt(int(LifeData.WISHES[w][1]))]
	_wish.text = ws
	for n: String in LifeData.NEEDS:
		var v := float(life.needs[n])
		var b: ProgressBar = _bars[n]
		b.value = v
		var col := Color(0.95, 0.3, 0.25).lerp(Color(0.95, 0.8, 0.3), clampf(v / 45.0, 0.0, 1.0)).lerp(Color(0.35, 0.85, 0.45), clampf((v - 45.0) / 35.0, 0.0, 1.0))
		(b.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = col
		var low := v < 20.0 and fmod(_t, 0.8) < 0.4
		(_bar_lbl[n] as Label).text = LifeData.NEED_NAMES[n]
		(_bar_lbl[n] as Label).add_theme_color_override("font_color", Color(1.0, 0.45, 0.4) if low else Color.WHITE)
	_clock.text = "%s  ·  %d. gün" % [game.daynight.clock_text(), life.today() + 1]
	_money.text = Economy.fmt(game.economy.money)
	for i in _speed_btns.size():
		_speed_btns[i].modulate = Color.WHITE if i == home.speed_i else Color(1, 1, 1, 0.5)
	for k: String in _tabs:
		(_tabs[k] as Button).modulate = Color(0.6, 1.0, 0.9) if panel == k else Color.WHITE
	_bill.text = "Fatura öde  %s" % Economy.fmt(life.bill) if life.bill > 0 else "Fatura yok"
	_bill.disabled = life.bill <= 0
	_bill.modulate = Color(1.0, 0.6, 0.5) if life.bill > 0 and fmod(_t, 1.0) < 0.5 else Color.WHITE
	_work.disabled = life.job == "" or life.work_block() != "" or life.working
	_work.text = "İştesin..." if life.working else ("İşe git" if life.job == "" or not _work.disabled else "Mesai %02d:00" % int(LifeData.CAREERS[life.job].saat))
	_update_queue()
	_update_hint()


func _update_hint() -> void:
	var t := "Tıkla: yap / git    Sağ tuşla sürükle ya da Q-E: döndür    WASD: kaydır    Tekerlek: yakınlaştır    Boşluk: durdur    Esc: menü"
	if home.mode == "yasa" and life.working:
		t = "İştesin, zaman hızlı akıyor..."
	elif home.mode == "yasa" and life.asleep:
		t = "Uyuyorsun, zaman hızlı akıyor..."
	elif not life.power_on():
		t = "ELEKTRİK KESİK: faturayı öde"
	elif home.ghost:
		t = "R: döndür    Sol tık: koy    Sağ tık: vazgeç" + ("    Delete: sat (%s)" % Economy.fmt(roundi(float(home.ghost.data().fiyat) * Life.SELL)) if not home.ghost_new else "")
		if home.ghost_error != "":
			t = home.ghost_error + "    ·    " + t
	elif home.mode == "al":
		t = "Katalogdan eşya seç ya da evdeki eşyaya tıklayıp taşı. Zaman durdu."
	_hint.text = t
	# imlecin altındakinin adı
	var at := _root.get_local_mouse_position()
	_tip.visible = false
	if _popup.visible or home.ghost or get_viewport().gui_get_hovered_control() != null:
		return
	var s := home.pick_sim(get_viewport().get_mouse_position()) if home.mode == "yasa" else null
	var it: HomeGrid.Item = null if s else home.pick_item(get_viewport().get_mouse_position())
	if s or it:
		_tip.visible = true
		_tip.text = s.title() if s else String(it.data().ad)
		_tip.position = at + Vector2(18, -8)


func _update_queue() -> void:
	var sig := ""
	for t in home.me.queue:
		sig += String(t.ad) + "|"
	if sig != _queue_sig:
		_queue_sig = sig
		for c in _queue.get_children():
			_queue.remove_child(c)
			c.queue_free()
		for i in home.me.queue.size():
			var t: Dictionary = home.me.queue[i]
			var b := _btn(_queue, t.ad, func() -> void: home.me.cancel(i))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.tooltip_text = "İptal et"
			b.disabled = t.has("kilit")
			b.custom_minimum_size = Vector2(300, 38)
			if i == 0:
				var pb := _bar(ACCENT, 5.0)
				pb.name = "ilerleme"
				pb.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
				pb.offset_top = -5
				b.add_child(pb)
	if _queue.get_child_count() > 0:
		var pb := _queue.get_child(0).get_node_or_null("ilerleme") as ProgressBar
		if pb:
			pb.value = home.me.progress() * 100.0
