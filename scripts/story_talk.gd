class_name StoryTalk
extends CanvasLayer
## Hikâye konuşmaları. Yüz yüze konuşma (start): üstte ve altta siyah şerit, konuşanın adı, harf harf yazılan söz;
## E ilerletir, Backspace ya da Esc hepsini geçer. Son sözden sonra seçenekler gösterilebilir (1 / 2 ya da W/S + E).
## Telefon (radio): oyun sürerken alt ortada kendiliğinden akan sözler.

signal spoke(kim: String)      # sıradaki sözü söyleyen (kamera ona döner)

const CPS := 48.0              # saniyede yazılan harf

var open := false
var choice := -1               # seçilen yanıt (seçenekli konuşmada)
var radio_queue: Array = []    # [kişi, söz, not]

var _lines: Array = []
var _i := 0
var _options: Array = []
var _pick := 0
var _done: Callable
var _typed := 0.0
var _age := 0.0
var _closing := false
var _radio_t := 0.0
var _radio_gap := 0.0

var _root: Control
var _bars: Array[ColorRect] = []
var _panel: PanelContainer
var _name: Label
var _text: Label
var _hint: Label
var _opts: Label
var _radio_box: PanelContainer
var _radio_name: Label
var _radio_text: Label


func _ready() -> void:
	layer = 5
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	for k in 2:
		var b := ColorRect.new()
		b.color = Color.BLACK
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.anchor_right = 1.0
		b.anchor_top = float(k)
		b.anchor_bottom = float(k)
		b.offset_top = 0.0 if k == 0 else -70.0
		b.offset_bottom = 70.0 if k == 0 else 0.0
		b.visible = false
		_root.add_child(b)
		_bars.append(b)
	_panel = _box(520.0, -90.0, 26)
	var col := _panel.get_child(0) as VBoxContainer
	_name = _label(col, 26)
	_text = _label(col, 28)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(980, 78)
	_opts = _label(col, 24)
	_hint = _label(col, 17)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.modulate = Color(1, 1, 1, 0.6)
	_radio_box = _box(400.0, -228.0, 14)
	var rc := _radio_box.get_child(0) as VBoxContainer
	_radio_name = _label(rc, 18)
	_radio_text = _label(rc, 22)
	_radio_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_radio_text.custom_minimum_size = Vector2(770, 30)


## Alt ortada, alt kenarı `bottom` hizasında duran ve içeriğine göre yukarı büyüyen kutu.
func _box(half: float, bottom: float, margin: int) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.04, 0.05, 0.07, 0.86)
	s.border_color = StoryData.COLOR
	s.border_width_left = 5
	s.set_corner_radius_all(6)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin * 0.55
	s.content_margin_bottom = margin * 0.5
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 1.0
	p.anchor_bottom = 1.0
	p.offset_left = -half
	p.offset_right = half
	p.offset_top = bottom
	p.offset_bottom = bottom
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.visible = false
	_root.add_child(p)
	p.add_child(VBoxContainer.new())
	return p


func _label(parent: Control, size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", 4)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _set_bars(on: bool) -> void:
	for b in _bars:
		b.visible = on


# ---------------------------------------------------------------- yüz yüze konuşma

## Konuşmayı açar. done, kapanınca çağrılır.
func start(lines: Array, done: Callable, options: Array = []) -> void:
	_lines = lines
	_options = options
	_done = done
	_i = -1
	_pick = 0
	choice = -1
	open = true
	_closing = false
	_panel.visible = true
	_radio_box.visible = false
	_set_bars(true)
	_next()


func _next() -> void:
	_i += 1
	if _i >= _lines.size():
		_closing = true
		return
	_typed = 0.0
	_age = 0.0
	var who: String = _lines[_i][0]
	_name.text = StoryData.PEOPLE[who].ad
	_name.add_theme_color_override("font_color", StoryData.PEOPLE[who].renk)
	_text.text = _lines[_i][1]
	_text.visible_characters = 0
	_opts.visible = false
	_hint.text = "E: devam   ·   Backspace: geç"
	Sfx.play("switch", Vector3.INF, -16.0, 0.8)
	spoke.emit(who)


func choosing() -> bool:
	return open and not _options.is_empty() and _i == _lines.size() - 1 and _text.visible_characters < 0


func _show_options() -> void:
	var t := ""
	for k in _options.size():
		t += "%s%s  %d   %s" % ["\n" if k > 0 else "", "▶" if k == _pick else "    ", k + 1, _options[k]]
	_opts.text = t
	_opts.visible = true
	_hint.text = "1 / 2 ya da W / S ve E ile seç"


func _finish_choice(k: int) -> void:
	choice = k
	_closing = true
	Sfx.play("checkpoint", Vector3.INF, -8.0)


func skip_all() -> void:
	if _options.is_empty():
		_closing = true
	elif not choosing():  # seçim atlanamaz
		_i = _lines.size() - 2
		_next()
		_text.visible_characters = -1


func close() -> void:
	open = false
	_closing = false
	_panel.visible = false
	_set_bars(false)


func _physics_process(delta: float) -> void:
	if not open:
		_run_radio(delta)
		return
	if _closing:  # basılan tuş öteki sistemlere geçmesin diye bir kare sonra kapanır
		close()
		if _done.is_valid():
			_done.call()
		return
	_age += delta
	if _text.visible_characters >= 0:
		_typed += delta * CPS
		_text.visible_characters = int(_typed) if _typed < _text.text.length() else -1
	if Input.is_action_just_pressed("cancel_mission"):
		skip_all()
		return
	if choosing():
		_show_options()
		for k in _options.size():
			if Input.is_action_just_pressed("weapon_%d" % (k + 1)):
				_finish_choice(k)
				return
		if Input.is_action_just_pressed("accelerate") or Input.is_action_just_pressed("brake"):
			_pick = posmod(_pick + (1 if Input.is_action_just_pressed("brake") else -1), _options.size())
			Sfx.play("switch", Vector3.INF, -10.0)
		if Input.is_action_just_pressed("talk") and _age > 0.4:
			_finish_choice(_pick)
	elif Input.is_action_just_pressed("talk") and _age > 0.1:
		if _text.visible_characters < 0:
			_next()
		else:
			_text.visible_characters = -1


func _unhandled_input(e: InputEvent) -> void:
	if open and (e.is_action_pressed("pause") or e.is_action_pressed("quit")):
		skip_all()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- telefon

## beside: konuşan arabada yanımızda (telefonda değil).
func radio(lines: Array, beside := "") -> void:
	for l: Array in lines:
		radio_queue.append([l[0], l[1], "" if l[0] == "sen" or l[0] == beside else "  ·  telefonda"])
	_radio_gap = maxf(_radio_gap, 0.8)


func clear_radio() -> void:
	radio_queue.clear()
	_radio_t = 0.0
	_radio_box.visible = false


func _run_radio(delta: float) -> void:
	if _radio_t > 0.0:
		_radio_t -= delta
		_radio_box.visible = _radio_t > 0.0
		_radio_box.modulate.a = clampf(_radio_t * 3.0, 0.0, 1.0)
		if _radio_t <= 0.0:
			_radio_gap = 0.35
		return
	if radio_queue.is_empty():
		return
	_radio_gap -= delta
	if _radio_gap > 0.0:
		return
	var l: Array = radio_queue.pop_front()
	_radio_name.text = "%s%s" % [StoryData.PEOPLE[l[0]].ad, l[2]]
	_radio_name.add_theme_color_override("font_color", StoryData.PEOPLE[l[0]].renk)
	_radio_text.text = l[1]
	_radio_box.visible = true
	_radio_box.modulate.a = 1.0
	_radio_t = 2.0 + String(l[1]).length() * 0.052
	Sfx.play("radio_tune", Vector3.INF, -18.0, 1.4)
