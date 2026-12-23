class_name LookEditor
extends TextureRect
## Karakter tasarım ekranı: menünün satırlarına seçenekler (Row) koyar, sağda karakteri canlı gösterir.
## Önizleme kendi dünyası olan bir SubViewport'tur; ana menüde de duraklatmada da aynı görünür. Fareyle sürükleyince
## karakter döner, yüz ve saç bölümünde kamera yüze yaklaşır.

var look := {}

var _view: SubViewport
var _cam: Camera3D
var _stand: Node3D
var _model: HumanModel
var _box: VBoxContainer
var _rows: Array[Row] = []
var _page := 0
var _yaw := 0.0
var _spin := 0.0         # sürüklemeden kalan dönme hızı
var _zoom := 0.0
var _preset := 0
var _drag := false
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	anchor_left = 0.5
	anchor_right = 1.0
	anchor_bottom = 1.0
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	visible = false
	_rng.randomize()


func open(box: VBoxContainer, from: Variant) -> void:
	_box = box
	look = PlayerLook.clean(from)
	_preset = -1
	for i in PlayerLook.PRESETS.size():
		if PlayerLook.preset(i) == look:
			_preset = i
	_page = 0
	_yaw = 0.0
	if _view == null:
		_build_view()
	texture = _view.get_texture()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	visible = true
	_fill_rows()
	_refresh()


func close() -> void:
	visible = false
	_rows.clear()
	if _view:
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func shuffle() -> void:
	look = PlayerLook.random(_rng)
	_preset = -1
	_refresh()


func _build_view() -> void:
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.size = Vector2i(900, 1000)
	add_child(_view)
	_cam = Camera3D.new()
	var en := Environment.new()
	en.background_mode = Environment.BG_COLOR
	en.background_color = Color(0, 0, 0, 0)
	en.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	en.ambient_light_color = Color(0.62, 0.7, 0.85)
	en.ambient_light_energy = 0.45
	en.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_cam.environment = en
	_view.add_child(_cam)
	var key := DirectionalLight3D.new()  # karakterin önünden, soldan
	key.rotation = Vector3(-0.62, -0.6, 0.0)
	key.light_color = Color(1.0, 0.93, 0.83)
	key.light_energy = 0.95
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 12.0
	_view.add_child(key)
	var rim := DirectionalLight3D.new()  # arkadan sokak lambası sarısı
	rim.rotation = Vector3(-0.5, 2.6, 0.0)
	rim.light_color = Color(1.0, 0.7, 0.36)
	rim.light_energy = 0.7
	_view.add_child(rim)
	# yol üstüne boyanmış daire
	_stand = Node3D.new()
	_view.add_child(_stand)
	_disc(0.78, 0.0, Ui.SARI.darkened(0.08))
	_disc(0.70, 0.004, Color(0.16, 0.165, 0.18))


func _disc(r: float, y: float, col: Color) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 0.02
	cm.radial_segments = 48
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = HumanModel.mat(col)
	mi.position.y = y - 0.01
	_view.add_child(mi)


# ---------------------------------------------------------------- satırlar

func _fill_rows() -> void:
	for r in _rows:
		_box.remove_child(r)
		r.queue_free()
	_rows.clear()
	_add_row("", "Bölüm", 0)
	if _page == 0:
		_add_row("hazir", "Hazır karakter", 1)
	var list: Array = PlayerLook.PAGES[_page][1]
	for i in list.size():
		_add_row(list[i][0], list[i][1], _rows.size())


func _add_row(key: String, title: String, at: int) -> void:
	var r := Row.new()
	r.key = key
	r.title = title
	r.stepped.connect(_step.bind(key))
	r.picked.connect(_pick.bind(key))
	_box.add_child(r)
	_box.move_child(r, at)
	_rows.append(r)


func _step(dir: int, key: String) -> void:
	match key:
		"":
			_page = posmod(_page + dir, PlayerLook.PAGES.size())
			_fill_rows()
			_refresh(false)
			_rows[0].grab_focus()
		"hazir":
			_preset = posmod((_preset if _preset >= 0 else (-1 if dir > 0 else 0)) + dir, PlayerLook.PRESETS.size())
			look = PlayerLook.preset(_preset)
			_refresh()
		_:
			_pick(posmod(int(look[key]) + dir, PlayerLook.count(key)), key)


func _pick(i: int, key: String) -> void:
	if key == "":
		_page = i
		_step(0, "")
		return
	if key == "hazir" or int(look[key]) == i:
		return
	look[key] = i
	_preset = -1
	_refresh()


func _refresh(rebuild := true) -> void:
	for r in _rows:
		match r.key:
			"":
				r.tabs = PlayerLook.PAGES.map(func(p: Array) -> String: return p[0])
				r.index = _page
			"hazir":
				r.value = PlayerLook.PRESETS[_preset][0] if _preset >= 0 else "Kendi tasarımın"
			_:
				r.index = int(look[r.key])
				r.colors = PlayerLook.colors(r.key, look)
				r.value = PlayerLook.text(r.key, r.index)
		r.queue_redraw()
	if not rebuild:
		return
	if is_instance_valid(_model):
		_model.queue_free()
	_model = HumanModel.new()
	PlayerLook.apply(look, _model)
	_model.build_model()
	_model.rotation.y = PI
	_stand.add_child(_model)


# ---------------------------------------------------------------- önizleme

func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	var want := Vector2i((size * get_viewport_rect().size.y / maxf(size.y, 1.0)).clamp(Vector2(64, 64), Vector2(1400, 1400)))
	if want != _view.size:
		_view.size = want
	if not _drag:
		_yaw += _spin * delta
		_spin = lerpf(_spin, 0.0, 1.0 - exp(-delta * 3.0))
	_stand.rotation.y = _yaw - 0.32 + sin(_t * 0.4) * 0.1
	_zoom = lerpf(_zoom, 1.0 if _page == 1 else 0.0, 1.0 - exp(-delta * 5.0))
	var at := Vector3(0.0, lerpf(0.92, 1.6, _zoom), 0.0)
	_cam.fov = lerpf(30.0, 17.0, _zoom)
	_cam.look_at_from_position(at + Vector3(0.0, lerpf(0.3, 0.05, _zoom), lerpf(4.7, 2.3, _zoom)), at)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = event.pressed
		accept_event()
	elif event is InputEventMouseMotion and _drag:
		_yaw += event.relative.x * 0.01
		_spin = clampf(event.velocity.x * 0.004, -6.0, 6.0)
		accept_event()


## Bir seçenek satırı. Sol ve sağ oklarla (ya da oklara tıklayarak) gezilir; renkler kutucuk olarak dizilir ve tıklanır.
class Row extends Control:
	signal stepped(dir: int)
	signal picked(i: int)

	const LEFT := 190.0
	const H := 46.0
	var key := ""
	var title := ""
	var value := ""
	var index := 0
	var colors: Array = []
	var tabs: Array = []

	func _init() -> void:
		custom_minimum_size = Vector2(0, H)
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void: grab_focus())
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _swatch(i: int) -> Rect2:
		var w := minf(34.0, (size.x - LEFT - 8.0) / maxf(colors.size(), 1.0))
		return Rect2(LEFT + i * w, 9.0, w - 6.0, H - 18.0)

	func _tab_x(i: int) -> float:
		var x := 0.0
		for k in i:
			x += Ui.text_w(Ui.DAR, String(tabs[k]).to_upper(), 30) + 34.0
		return x

	func _gui_input(event: InputEvent) -> void:
		var dir := 0
		if event.is_action_pressed("ui_right", true) or event.is_action_pressed("ui_accept"):
			dir = 1
		elif event.is_action_pressed("ui_left", true):
			dir = -1
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var x: float = event.position.x
			if not tabs.is_empty():
				for i in range(tabs.size() - 1, -1, -1):
					if x >= _tab_x(i) - 10.0:
						_say()
						picked.emit(i)
						accept_event()
						return
			for i in colors.size():
				if _swatch(i).grow(4.0).has_point(event.position):
					_say()
					picked.emit(i)
					accept_event()
					return
			if x >= LEFT - 10.0:
				dir = -1 if x < LEFT + 30.0 else 1
		if dir != 0:
			accept_event()
			_say()
			stepped.emit(dir)

	func _say() -> void:
		Sfx.play("switch", Vector3.INF, -10.0)

	func _draw() -> void:
		var hot := has_focus()
		var base := H * 0.5 + 10.0
		if not tabs.is_empty():
			for i in tabs.size():
				var on := i == index
				var t := String(tabs[i]).to_upper()
				Ui.draw(self, Ui.DAR, Vector2(_tab_x(i), base), t, 30, (Ui.SARI if hot else Ui.BOYA) if on else Color(Ui.BOYA, 0.45))
				if on:
					draw_rect(Rect2(_tab_x(i), H - 6.0, Ui.text_w(Ui.DAR, t, 30), 4.0), Ui.SARI)
			return
		Ui.draw(self, Ui.METIN, Vector2(0, base - 2.0), title, 23, Ui.SARI if hot else Color(Ui.BOYA, 0.8))
		if not colors.is_empty():
			for i in colors.size():
				var r := _swatch(i)
				if i == index:
					draw_style_box(Ui.box(Ui.SARI if hot else Ui.BOYA, 0.0, 5), r.grow(4.0))
					draw_style_box(Ui.box(Ui.ASFALT, 0.0, 4), r.grow(2.0))
				draw_style_box(Ui.box(colors[i], 0.0, 3), r)
			return
		var col := Ui.SARI if hot else Color(Ui.BOYA, 0.5)
		var my := H * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(LEFT + 11, my - 9), Vector2(LEFT + 11, my + 9), Vector2(LEFT, my)]), col)
		Ui.draw(self, Ui.DAR, Vector2(LEFT + 30.0, base), value, 30, Ui.BOYA)
		var x := maxf(LEFT + 44.0 + Ui.text_w(Ui.DAR, value, 30), LEFT + 230.0)
		draw_colored_polygon(PackedVector2Array([Vector2(x, my - 9), Vector2(x, my + 9), Vector2(x + 11, my)]), col)
