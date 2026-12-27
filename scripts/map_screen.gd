class_name CityMap
extends CanvasLayer
## Büyük harita (M / gamepad Back). Oyunu duraklatır; şehrin tamamını mahalle renkleri, binalar,
## simge noktaları ve işaretlerle çizer. Fare tekerleği: yakınlaştır, sürükle: kaydır,
## sol tık: hedef noktası koy, sağ tık: hedef noktasını kaldır. Klavye: WASD/oklar kaydır, + / - yakınlaştır.

var game: Game
var view: MapView


func _ready() -> void:
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color(Ui.ASFALT, 0.97)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	view = MapView.new()
	view.game = game
	view.city = game.city
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.clip_contents = true
	add_child(view)
	visible = false


func open() -> void:
	if game.game_state != "play":
		return
	game.menu.hide_menu()
	visible = true
	get_tree().paused = true
	game.hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	view.reset_view()
	Sfx.play("switch", Vector3.INF, -6.0)


func close() -> void:
	visible = false
	game.start_play()


func _unhandled_input(event: InputEvent) -> void:
	if visible:
		if event.is_action_pressed("map") or event.is_action_pressed("quit") or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			close()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("music_up"):
			view.zoom_by(1.25, view.size * 0.5)
		elif event.is_action_pressed("music_down"):
			view.zoom_by(0.8, view.size * 0.5)
		elif event.is_action_pressed("ui_accept"):
			game.set_waypoint(view.cam)
		return
	if event.is_action_pressed("map") and game.game_state == "play" and game.menu.mode == "":
		open()
		get_viewport().set_input_as_handled()


class MapView extends Control:
	const GRASS := Color(0.15, 0.2, 0.155)
	const ROAD := Color(0.6, 0.61, 0.62)
	const WATER := Color(0.09, 0.2, 0.31)
	const WAYPOINT := Color(1.0, 0.3, 0.85)

	var game: Game
	var city: City
	var cam := Vector2.ZERO
	var zoom := 0.6
	var fit := 0.6
	var hover := Vector2(-1, -1)
	var _drag := false
	var _press := Vector2.ZERO
	var _moved := false
	var _t := 0.0

	func reset_view() -> void:
		var s := city.extent()
		var vs := get_viewport_rect().size
		fit = maxf(minf(vs.x - 420.0, vs.y - 120.0) / (s + 60.0), 0.1)
		zoom = fit
		cam = Vector2(s * 0.5 + 170.0 / zoom, s * 0.5)  # sağdaki açıklama paneli için sola kaydır
		var t := game.current_target()
		if is_instance_valid(t) and t.global_position.x > City.SEA_X + 250.0:  # denizde ya da Poyraz'da: oyuncunun çevresi
			var east := t.global_position.x > City.MID_SEA
			zoom = fit * (0.62 if east else 1.0)
			cam = Vector2((2780.0 if east else 1500.0) + 170.0 / zoom, s * 0.5)

	func to_world(sp: Vector2) -> Vector2:
		return (sp - size * 0.5) / zoom + cam

	func to_screen(w: Vector2) -> Vector2:
		return (w - cam) * zoom + size * 0.5

	func zoom_by(k: float, at: Vector2) -> void:
		var before := to_world(at)
		zoom = clampf(zoom * k, fit * 0.3, 4.0)  # fit her zaman pozitif
		cam += before - to_world(at)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton:
			var mb := e as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				zoom_by(1.15, mb.position)
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				zoom_by(1.0 / 1.15, mb.position)
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_drag = true
					_moved = false
					_press = mb.position
				else:
					if _drag and not _moved:
						game.set_waypoint(to_world(mb.position))
					_drag = false
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
				game.clear_waypoint()
			accept_event()
		elif e is InputEventMouseMotion:
			var mm := e as InputEventMouseMotion
			hover = to_world(mm.position)
			if _drag:
				cam -= mm.relative / zoom
				if mm.position.distance_to(_press) > 6.0:
					_moved = true
			accept_event()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_t += delta
		var d := Vector2.ZERO
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			d.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			d.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			d.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			d.y += 1.0
		var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
		if stick.length() > 0.2:
			d += stick
		cam += d * 520.0 / zoom * delta
		var tr := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
		if absf(tr) > 0.2:
			zoom_by(1.0 + tr * delta * 1.5, size * 0.5)
		var s := city.extent()
		cam = cam.clamp(Vector2(-300, -300), Vector2(Lands.EDGE.end.x + 500.0, s + 300))
		queue_redraw()

	func _draw() -> void:
		var font := Ui.METIN
		draw_rect(Rect2(Vector2.ZERO, size), GRASS)
		var view_r := Rect2(to_world(Vector2.ZERO), size / zoom).abs()
		draw_set_transform(size * 0.5 - cam * zoom, 0.0, Vector2(zoom, zoom))
		for w: Rect2 in city.map_water:
			if w.size.x > 500.0:  # haritanın kenarına kadar uzanır
				draw_rect(Rect2(w.position.x, -2000.0, w.size.x, 6000.0), WATER)
		draw_rect(Rect2(City.COAST_X, -2000.0, Lands.SNOW_X - City.COAST_X, 6000.0), Color(0.2, 0.27, 0.16))
		draw_rect(Rect2(Lands.SNOW_X, -2000.0, 3000.0, 6000.0), Color(0.4, 0.44, 0.49))
		var bs := City.BLOCK - City.ROAD_W
		var hw := City.ROAD_W * 0.5
		for n: Rect2i in City.NETS:
			for i in range(n.position.x, n.end.x):
				for j in range(n.position.y, n.end.y):
					var bk := Vector2i(i, j)
					var col: Color = City.DISTRICTS[City.district_of_block(bk)].map
					if city.park_blocks.has(bk) or city.land_parks.has(bk):
						col = Color(0.24, 0.44, 0.22)
					draw_rect(Rect2(i * City.BLOCK + hw, j * City.BLOCK + hw, bs, bs), col.lerp(Ui.ASFALT, 0.45))
		for e in city.map_rects:
			var r: Rect2 = e[0]
			if view_r.intersects(r):
				draw_rect(r, (e[1] as Color).lerp(Ui.ASFALT, 0.3))
		for w: Rect2 in city.map_water:
			if w.size.x <= 500.0:
				draw_circle(w.get_center(), w.size.x * 0.5, WATER)
		for e in city.sea_circles:
			draw_circle(e[0], e[1], e[2])
		for e in city.sea_rects:
			draw_rect(e[0], e[1])
		for n: Rect2i in City.NETS:
			var lo := Vector2(n.position) * City.BLOCK
			var hi := Vector2(n.end) * City.BLOCK
			for i in n.size.x + 1:
				if n.size.y > 0:
					draw_line(Vector2(lo.x + i * City.BLOCK, lo.y - hw), Vector2(lo.x + i * City.BLOCK, hi.y + hw), ROAD, City.ROAD_W)
			for j in n.size.y + 1:
				draw_line(Vector2(lo.x - hw, lo.y + j * City.BLOCK), Vector2(hi.x + hw, lo.y + j * City.BLOCK), ROAD, City.ROAD_W)
		if game.metro:  # havaray hattı
			var hl := game.metro.map_line()
			draw_polyline(hl, Color(0, 0, 0, 0.55), 7.0)
			draw_polyline(hl, Havaray.COLOR, 4.0)
		# rota
		var route := game.hud.route
		if route.size() >= 2:
			var pts := PackedVector2Array()
			for p in route:
				pts.append(Vector2(p.x, p.z))
			draw_polyline(pts, Color(0, 0, 0, 0.6), 10.0 / sqrt(zoom) + 3.0)
			draw_polyline(pts, game.hud.route_color, 10.0 / sqrt(zoom))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# mahalle adları ve simge noktaları
		for d in City.DISTRICTS.size():
			var c := to_screen(city.district_centers[d])
			var nm: String = City.DISTRICTS[d].upper
			var fs := clampi(roundi(34.0 * zoom / fit), 16, 40)
			Ui.draw(self, Ui.DAR, c - Vector2(Ui.text_w(Ui.DAR, nm, fs) * 0.5, 0), nm, fs, Ui.BOYA, 9)
		var known := game.poyraz.explore.found
		for lm: Array in game.poyraz.explore.places:
			var p: Vector3 = lm[0]
			var sp := to_screen(Vector2(p.x, p.z))
			var seen := known.has(lm[1]) or city.landmarks.any(func(q: Array) -> bool: return q[1] == lm[1])
			draw_circle(sp, 4.0, Color(1, 1, 1, 0.9) if seen else Explore.COLOR)
			if zoom < fit * 0.5 and not seen:
				continue
			var nm: String = lm[1] if seen else "?"
			draw_string_outline(font, sp + Vector2(8, 5), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color(0, 0, 0, 0.8))
			draw_string(font, sp + Vector2(8, 5), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.95, 0.95, 0.9) if seen else Explore.COLOR)

		game.monsters.draw_map(self, to_screen)
		var hud := game.hud
		for b in hud.blips:
			var wp: Vector3 = b[0]
			var sp := to_screen(Vector2(wp.x, wp.z))
			var sz: float = b[2] * 0.75
			draw_circle(sp, sz + 2.0, Color(0.03, 0.035, 0.04), true, -1.0, true)
			draw_circle(sp, sz, b[1], true, -1.0, true)
		for n in get_tree().get_nodes_in_group("vehicles"):
			var v := n as Vehicle
			if v == null or not v.is_police or v.is_destroyed or v.remote or v == game.player:
				continue
			var col := Color(0.3, 0.5, 1.0)
			if v.siren_on:
				col = Color(1, 0.2, 0.2) if fmod(_t, 0.5) < 0.25 else Color(0.25, 0.45, 1.0)
			draw_circle(to_screen(Vector2(v.global_position.x, v.global_position.z)), 5.0, col)
		for r: RemotePlayer in game.online.remotes.values():
			if r.seen:
				var sp := to_screen(Vector2(r.position_now.x, r.position_now.z)) + Vector2(10, 6)
				draw_string_outline(font, sp, r.player_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 6, Color(0, 0, 0, 0.85))
				draw_string(font, sp, r.player_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, RemotePlayer.color_of(r.slot))
		if game.has_waypoint:
			var sp := to_screen(Vector2(game.waypoint.x, game.waypoint.z))
			draw_line(sp, sp + Vector2(0, -26), Color(0, 0, 0, 0.8), 4.0)
			draw_line(sp, sp + Vector2(0, -26), WAYPOINT, 2.0)
			draw_circle(sp + Vector2(0, -28), 8.0, WAYPOINT)
			draw_arc(sp + Vector2(0, -28), 8.0, 0, TAU, 20, Color(0, 0, 0, 0.8), 2.0)
		var t := game.current_target()
		if is_instance_valid(t):
			var sp := to_screen(Vector2(t.global_position.x, t.global_position.z))
			var f := (t as Humanoid).facing() if t is Humanoid else -t.global_transform.basis.z
			var a := atan2(f.x, -f.z)
			var pts := PackedVector2Array([Vector2(0, -13), Vector2(9, 10), Vector2(0, 5), Vector2(-9, 10)])
			for k in pts.size():
				pts[k] = sp + pts[k].rotated(a)
			draw_colored_polygon(pts, Ui.SARI)
			pts.append(pts[0])
			draw_polyline(pts, Color(0, 0, 0, 0.9), 2.0)

		_draw_panel(font)

	func _draw_panel(font: Font) -> void:
		var px := size.x - 330.0
		draw_rect(Rect2(px - 16, 24, 322, size.y - 48), Color(Ui.ASFALT, 0.94))
		var y := 74.0
		draw_string(Ui.DAR, Vector2(px, y), "HARİTA", HORIZONTAL_ALIGNMENT_LEFT, -1, 48, Ui.BOYA)
		y += 34.0
		var dname := "—"
		var hb := Vector2i(floori(hover.x / City.BLOCK), floori(hover.y / City.BLOCK))
		if City.is_block(hb):
			dname = city.district_name(City.district_of_block(hb))
		elif City.is_sea(Vector3(hover.x, 0, hover.y)):
			dname = "Deniz"
		elif hover.x > City.COAST_X:
			dname = "Poyraz kıtası"
		draw_string(font, Vector2(px, y), "İmleç: " + dname, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Ui.SARI)
		y += 40.0
		var items := [
			[Ui.SARI, "Sen"],
			[WAYPOINT, "Hedef noktası"],
			[Story.COLOR, "Hikâye"],
			[Color(1.0, 0.82, 0.2), "Kurye görevi"],
			[Color(0.75, 0.4, 1.0), "Araç hırsızlığı"],
			[Color(1.0, 0.3, 0.25), "Soygun"],
			[Color(0.25, 0.9, 1.0), "Zamana karşı"],
			[StreetRace.COLOR, "Sokak yarışı"],
			[Color(1.0, 0.45, 0.15), "Silahçı"],
			[Color(0.3, 1.0, 0.45), "Boya & tamir"],
			[Color(0.7, 0.78, 0.95), "Garaj"],
			[Business.COLOR, "İşletme"],
			[ExportJob.COLOR, "Liman ihracatı"],
			[Tuning.COLOR, "Modifiye atölyesi"],
			[CashVan.COLOR, "Para nakil aracı / çanta"],
			[Vigilante.COLOR, "Kanunsuz: şüpheli"],
			[FireDept.COLOR, "İtfaiye / yangın"],
			[Heist.COLOR, "Zula: büyük soygun"],
			[Derby.COLOR, "Hurda Arenası"],
			[Haul.COLOR, "Tır garı / yük deposu"],
			[Football.COLOR, "Halı saha"],
			[Lunapark.COLOR, "Lunapark"],
			[Prison.COLOR, "Kayalık Cezaevi / teslim ol"],
			[Ski.COLOR, "Kayak merkezi"],
			[Storm.COLOR, "Fırtına istasyonu / hortum"],
			[Havaray.COLOR, "Havaray istasyonu / makinist"],
			[Snatch.COLOR, "Kapkaç: hırsız / çanta"],
			[StuntJumps.COLOR, "Atlama rampası"],
			[SpeedCameras.COLOR, "Hız kamerası"],
			[MotoPark.COLOR, "Park hâlinde motosiklet"],
			[Bounty.COLOR, "Ödül avı: büro / kaçak"],
			[Smuggling.COLOR, "Kaçak mal (gece) / alıcı"],
			[Roadblocks.CHECK_COLOR, "Barikat / kontrol noktası"],
			[PhotoHunt.COLOR, "Fotoğraf: çekilmemiş yer"],
			[Home.COLOR, "Evin"],
			[Sea.COLOR, "Tekne / deniz turu"],
			[SeaFishing.COLOR, "Balık sürüsü / balık hali"],
			[SeaRescue.COLOR, "Denizde yardım çağrısı"],
			[Air.COLOR, "Helipist / deniz uçağı"],
			[AirMail.COLOR, "Posta uçuşu: adres"],
			[AirRescue.COLOR, "Hava ambulansı: yaralı / pist"],
			[Ferry.COLOR, "Feribot iskelesi"],
			[FerrisWheel.COLOR, "Dönme dolap"],
			[Spa.COLOR, "Kaplıca"],
			[Gunsmith.COLOR, "Silah ustası"],
			[Explore.COLOR, "Keşfedilmemiş yer / kadim eser"],
			[Monsters.ZOMBIE_COL, "Canavar adası / zombi"],
			[Monsters.DRAGON_COL, "Ejderha"],
			[Treasure.COLOR, "Ada hazinesi"],
			[Color(1.0, 1.0, 0.55), "Taksi yolcusu / hedefi"],
			[Color(0.3, 0.5, 1.0), "Polis"],
		]
		# liste, mahalleler ve alttaki yardım yazısı üst üste binmesin diye satır aralığı gerekirse daralır
		var rows := ceili(City.DISTRICTS.size() / 2.0)
		var room := size.y - 124.0 - 21.0 - 29.0 - (rows - 1) * 18.0 - 12.0 - y
		var cols := 1 if room / items.size() >= 13.0 else 2  # sığmazsa iki sütun
		var per := ceili(float(items.size()) / cols)
		var step := clampf(room / per, 10.0, 17.0 if cols == 2 else 14.0)
		var fs := mini(15, roundi(step) + 1)
		if cols == 2:  # yazılar sütuna sığana dek küçülür
			for it in items:
				while fs > 9 and font.get_string_size(it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 130.0:
					fs -= 1
		var box := minf(12.0, step - 2.0) if cols == 1 else 9.0
		var tx := 24.0 if cols == 1 else 15.0
		for k in items.size():
			var at := Vector2(px + floorf(float(k) / per) * 148.0, y + (k % per) * step)
			draw_circle(at + Vector2(box * 0.5, -box * 0.45), box * 0.5, items[k][0], true, -1.0, true)
			draw_string(font, at + Vector2(tx, 0), items[k][1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Ui.BOYA, 0.9))
		y += per * step + 20.0
		draw_string(Ui.DAR, Vector2(px, y), "MAHALLELER", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Ui.BOYA)
		y += 21.0
		for k in City.DISTRICTS.size():  # iki sütun
			var d: Dictionary = City.DISTRICTS[k]
			var at := Vector2(px + (k % 2) * 150.0, y + floorf(k / 2.0) * 18.0)
			draw_rect(Rect2(at.x, at.y - 11, 12, 12), d.map)
			draw_string(font, at + Vector2(24, 0), d.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(Ui.BOYA, 0.9))
		var help := "Tekerlek / + -: yakınlaştır\nSürükle / WASD: kaydır\nSol tık: hedef noktası koy\nSağ tık: hedef noktasını kaldır\nM / Esc: kapat"
		var hy := size.y - 124.0
		for line in help.split("\n"):
			draw_string(font, Vector2(px, hy), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.6))
			hy += 21.0
