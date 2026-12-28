class_name Online
extends CanvasLayer
## Online oyunun oyun içi tarafı: kendi durumumuzu yollar, öteki oyuncuları (RemotePlayer) yaşatır,
## saati ve havayı sunucuya uydurur; sohbeti (Enter) ve oyuncu listesini (Tab) çizer.
## Polis, görevler, trafik ve para her oyuncunun kendi oyunundadır.

const SEND_EVERY := 1.0 / 15.0
const CHAT_LINES := 7
const CHAT_SHOW := 14.0       # sn: mesajın ekranda kalma süresi

var game: Game
var remotes := {}             # id -> RemotePlayer
var active := false
var my_name := ""
var my_slot := 0
var city_text := ""
var shots := 0                # Arsenal her atışta artırır
var typing := false
var log_lines: Array = []     # [metin, renk, kalan süre]

var _send_t := 0.0
var _base_hours := 0.0
var _base_ms := 0
var _weather := "acik"
var _keys := {}               # sohbet açıkken susturulan tuşlar
var _log_box: VBoxContainer
var _line_bg := StyleBoxFlat.new()
var _edit: LineEdit
var _list: Label
var _info: Label


func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_log_box = VBoxContainer.new()
	_log_box.alignment = BoxContainer.ALIGNMENT_END
	_log_box.add_theme_constant_override("separation", 0)
	_line_bg.bg_color = Color(0.03, 0.04, 0.06, 0.5)
	_line_bg.content_margin_left = 10.0
	_line_bg.content_margin_right = 10.0
	_line_bg.content_margin_top = 2.0
	_line_bg.content_margin_bottom = 2.0
	_log_box.grow_vertical = Control.GROW_DIRECTION_BEGIN  # uzun mesajlar yukarı taşsın
	_log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_log_box, Vector2(0, 1), Rect2(24, -610, 480, 256))
	root.add_child(_log_box)
	_edit = LineEdit.new()
	_edit.max_length = Net.MAX_CHAT
	_edit.placeholder_text = "Mesaj yaz (Enter: gönder, Esc: vazgeç)"
	_edit.add_theme_font_size_override("font_size", 20)
	_edit.visible = false
	_place(_edit, Vector2(0, 1), Rect2(24, -346, 560, 42))
	root.add_child(_edit)
	_info = _label(root, 17, HORIZONTAL_ALIGNMENT_RIGHT)
	_place(_info, Vector2(1, 0), Rect2(-420, 196, 400, 26))
	_info.modulate = Color(0.85, 0.95, 1.0)
	_list = _label(root, 24, HORIZONTAL_ALIGNMENT_LEFT)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.04, 0.05, 0.07, 0.82)
	bg.set_content_margin_all(22)
	_list.add_theme_stylebox_override("normal", bg)
	_place(_list, Vector2(0.5, 0), Rect2(-280, 190, 560, 60))
	_list.visible = false
	visible = false
	Net.joined.connect(_on_joined)
	Net.lost.connect(_on_lost)
	Net.member_joined.connect(_on_member_joined)
	Net.member_left.connect(_on_member_left)
	Net.states_received.connect(_on_states)
	Net.chat_received.connect(_on_chat)
	Net.synced.connect(_on_sync)


func _exit_tree() -> void:
	_set_typing(false)


func _label(parent: Control, font_size: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_constant_override("outline_size", 4)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _place(c: Control, anchor: Vector2, r: Rect2) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.end.x
	c.offset_bottom = r.end.y


# ---------------------------------------------------------------- bağlantı

func _on_joined(info: Dictionary) -> void:
	_clear_remotes()
	active = true
	visible = true
	my_name = str(info.name)
	my_slot = int(info.slot)
	city_text = "Özel şehir: %s" % info.code if str(info.code) != "" else "Şehir %d" % int(info.city)
	log_lines.clear()
	for m: Array in info.members:
		_add_remote(int(m[0]), str(m[1]), int(m[2]))
	game.daynight.can_skip = false
	game.weather.enabled = false
	game.start_online(my_slot)
	_on_sync(float(info.hours), str(info.weather))
	game.weather.set_state(_weather, true)
	var n := remotes.size()
	var blue := Color(0.6, 0.85, 1.0)
	add_line("%s. %s" % [city_text, "Senden başka %d oyuncu var." % n if n > 0 else "Şimdilik yalnızsın."], blue)
	add_line("Enter: sohbet   ·   Tab: oyuncular", blue)


## Şehirden ayrılır; oyun tek kişilik olarak sürer.
func leave() -> void:
	Net.leave()
	_stop()


func _stop() -> void:
	if not active:
		return
	active = false
	_set_typing(false)
	visible = false
	_clear_remotes()
	game.daynight.can_skip = not game.home.inside
	game.weather.enabled = true


func _on_lost(message: String) -> void:
	_stop()
	if game.home.inside:
		game.home.ui.toast(message + " Tek kişilik devam ediyorsun.")
	elif game.game_state != "menu":
		game.hud.show_message(message + " Tek kişilik devam ediyorsun.")


func _clear_remotes() -> void:
	for r: RemotePlayer in remotes.values():
		r.queue_free()
	remotes.clear()


func _add_remote(id: int, player_name: String, slot: int) -> void:
	var r := RemotePlayer.new()
	r.game = game
	r.id = id
	r.player_name = player_name
	r.slot = slot
	remotes[id] = r
	add_child(r)


func _on_member_joined(id: int, player_name: String, slot: int) -> void:
	_add_remote(id, player_name, slot)
	add_line("%s şehre geldi." % player_name, RemotePlayer.color_of(slot))


func _on_member_left(id: int) -> void:
	var r: RemotePlayer = remotes.get(id)
	if r == null:
		return
	remotes.erase(id)
	add_line("%s ayrıldı." % r.player_name, Color(0.7, 0.7, 0.7))
	r.queue_free()


func _on_states(batch: PackedByteArray) -> void:
	for o in range(0, batch.size(), Net.ENTRY):
		var r: RemotePlayer = remotes.get(batch.decode_u32(o))
		if r:
			r.push(NetState.unpack(batch, o + 4))


func _on_sync(hours: float, weather: String) -> void:
	_base_hours = hours
	_base_ms = Time.get_ticks_msec()
	_weather = weather


# ---------------------------------------------------------------- her kare

func _process(delta: float) -> void:
	if not active:
		return
	var secs := (Time.get_ticks_msec() - _base_ms) / 1000.0
	game.daynight.hours = fposmod(_base_hours + secs * 24.0 / (DayNightCycle.DAY_MINUTES * 60.0), 24.0)
	if game.weather.state != _weather:
		game.weather.set_state(_weather)
	_send_t -= delta
	if _send_t <= 0.0:
		_send_t = maxf(_send_t + SEND_EVERY, 0.0)
		var b := my_state()
		if not b.is_empty():
			Net.send_state(b)
	_update_ui(delta)


func my_state() -> PackedByteArray:
	var f := 0
	if get_tree().paused or game.game_state == "menu":
		f |= NetState.PAUSED
	var s := {"t": Time.get_ticks_msec(), "type": "sedan", "color": Color.WHITE, "steer": 0.0, "weapon": -1, "shots": shots}
	if is_instance_valid(game.player):
		var c := game.player
		s.merge({"car": true, "type": c.type, "color": c.body_color, "pos": c.global_position,
			"rot": c.global_basis.get_rotation_quaternion(), "vel": c.linear_velocity,
			"steer": c.steer_amount(), "health": c.health}, true)
		f |= NetState.POLICE if c.is_police else 0
		f |= NetState.SIREN if c.siren_on else 0
		f |= NetState.BRAKE if c.braking() else 0
		f |= NetState.NITRO if c.nitro_active else 0
		f |= NetState.WRECK if c.is_destroyed else 0
		f |= NetState.WHEELIE if c.wheelie > 0.2 else 0
		f |= NetState.HORN if game.sfx.horn_player.playing else 0
	elif is_instance_valid(game.walker):
		var w := game.walker
		s.merge({"car": false, "look": PlayerLook.encode(OnFoot.look), "pos": w.global_position, "vel": w.velocity, "health": w.health, "weapon": w.weapon_kind(),
			"rot": Quaternion(Vector3.UP, w.facing_yaw())}, true)
		f |= NetState.AIM if w.aiming or w.guarding else 0
		f |= NetState.DOWN if w.is_down else 0
		f |= NetState.HOME | NetState.PAUSED if game.home.inside else 0
		f |= NetState.CHUTE if w.chute != null else 0
		if game.surf.riding() and is_instance_valid(game.surf.car):  # altındaki araç da gider: karşıda boşlukta durmasın
			var c := game.surf.car
			f |= NetState.TOP if game.surf.mode == "top" else NetState.BACK
			s["type"] = c.type
			s["steer"] = -1.0 if c.remote else clampf(game.surf.at.z / 8.0, -0.5, 0.5) * 0.5 + 0.5
			s["rot"] = c.global_basis.get_rotation_quaternion()
	else:
		return PackedByteArray()
	s["flags"] = f
	return NetState.pack(s)


## HUD ve büyük harita işaretleri (HUD.blips biçiminde).
func blips() -> Array:
	var out := []
	for r: RemotePlayer in remotes.values():
		if r.seen:
			out.append([r.position_now, RemotePlayer.color_of(r.slot), 8.0, true])
	return out


# ---------------------------------------------------------------- sohbet ve liste

func add_line(text: String, color: Color) -> void:
	log_lines.append([text, color, CHAT_SHOW])
	if log_lines.size() > CHAT_LINES:
		log_lines.pop_front()
	for c in _log_box.get_children():
		_log_box.remove_child(c)
		c.queue_free()
	for e: Array in log_lines:
		var l := _label(_log_box, 20, HORIZONTAL_ALIGNMENT_LEFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_stylebox_override("normal", _line_bg)
		l.text = e[0]
		l.add_theme_color_override("font_color", (e[1] as Color).lerp(Color.WHITE, 0.5))


func _on_chat(id: int, text: String) -> void:
	if id == Net.my_id:
		add_line("%s: %s" % [my_name, text], RemotePlayer.color_of(my_slot))
	elif remotes.has(id):
		var r: RemotePlayer = remotes[id]
		add_line("%s: %s" % [r.player_name, text], RemotePlayer.color_of(r.slot))
		Sfx.play("switch", Vector3.INF, -10.0, 1.3)


func _update_ui(delta: float) -> void:
	var in_menu := game.menu.visible or game.map.visible
	if typing and in_menu:
		_set_typing(false)
	_info.visible = not in_menu
	_info.text = "%s  ·  %d/%d oyuncu" % [city_text, remotes.size() + 1, Net.CITY_SIZE]
	_log_box.visible = not in_menu
	for i in log_lines.size():
		log_lines[i][2] = float(log_lines[i][2]) - delta
		(_log_box.get_child(i) as Label).modulate.a = 1.0 if typing else clampf(float(log_lines[i][2]), 0.0, 1.0)
	_list.visible = not in_menu and not typing and Input.is_action_pressed("players")
	if _list.visible:
		_list.text = list_text()
		_list.size = Vector2(560, 0)


func list_text() -> String:
	var me := game.current_target()
	var out := "%s   (%d/%d)\n\n%s   —   sen" % [city_text.to_upper(), remotes.size() + 1, Net.CITY_SIZE, my_name]
	for r: RemotePlayer in remotes.values():
		var what := "bağlanıyor"
		if r.seen:
			what = "evde" if r.at_home else "duraklattı" if r.paused else (r.car.type_name() if is_instance_valid(r.car) else "yaya")
			if is_instance_valid(me):
				var d := me.global_position.distance_to(r.position_now)
				what += "  ·  " + ("%d m" % roundi(d) if d < 1000.0 else "%.1f km" % (d / 1000.0))
		out += "\n%s   —   %s" % [r.player_name, what]
	return out


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if not active or k == null or not k.pressed or k.echo:
		return
	var enter := k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER
	if typing:
		if k.keycode == KEY_ESCAPE:
			_set_typing(false)
		elif enter:
			submit(_edit.text)
		else:
			return
	elif enter and game.game_state in ["play", "home"] and not game.menu.visible and not game.map.visible:
		_set_typing(true)
	else:
		return
	get_viewport().set_input_as_handled()


func submit(text: String) -> void:
	if text.strip_edges() != "":
		Net.send_chat(text)
	_set_typing(false)


## Sohbet yazılırken oyun tuşları susar: W yazınca araç gaza basmasın.
func _set_typing(on: bool) -> void:
	if on == typing:
		return
	typing = on
	_edit.visible = on
	if on:
		_edit.text = ""
		for a in InputMap.get_actions():
			if a.begins_with("ui_"):
				continue
			var keys: Array[InputEvent] = []
			for e in InputMap.action_get_events(a):
				if e is InputEventKey:
					keys.append(e)
			if keys.is_empty():
				continue
			_keys[a] = keys
			for e in keys:
				InputMap.action_erase_event(a, e)
			Input.action_release(a)
		_edit.grab_focus()
		_edit.edit()
	else:
		_edit.unedit()
		_edit.release_focus()
		for a: StringName in _keys:
			for e: InputEvent in _keys[a]:
				InputMap.action_add_event(a, e)
		_keys.clear()
