class_name HUD
extends CanvasLayer
## Hız göstergesi, hasar çubuğu, aranma yıldızları, mini harita, mesajlar ve duraklatma.

const WARM := "AEİIKLNRTOSMDUYBZÜŞGÖÇĞHVPCFJ 0123456789$+-!?:.,%→'()="  # çift sayıda harf
var _warm: Label
var _warm_i := 0
var target: Node3D       # kameranın izlediği şey (araç ya da yaya)
var vehicle: Vehicle     # oyuncunun aracı (yayayken null)
var walker: OnFoot       # oyuncunun yaya hâli (araçtayken null)
var camera: ChaseCamera
var daynight: DayNightCycle
var weather: Weather
var wanted: WantedSystem
var city: City
var economy: Economy
var missions: MissionManager
var arsenal: Arsenal
var prompt := ""

var _money: Label
var _money_delta: Label
var _objective: Label
var _timer: Label
var _delta_tween: Tween
var _big_gen := 0
var _weapon: Label
var _shop_plan := false
var _cross: Crosshair
var _hurt: ColorRect
var _hurt_tween: Tween
var _shop: Label
var _radio: Label
var _radio_tween: Tween
var _speed: Label
var _health_lbl: Label
var _prompt: Label
var _drift: Label
var _clock: Label
var _heli: Label
var _life: Label
var _weather_lbl: Label
var _msg: Label
var _big: Label
var _help: Label
var _stars: StarsView
var _map: Minimap
var _health: ProgressBar
var _health_fill: StyleBoxFlat
var _busted: ProgressBar
var _busted_lbl: Label
var _msg_tween: Tween
var _time := 0.0


const WAYPOINT_COL := Color(1.0, 0.3, 0.85)

var game: Game
var blips: Array = []                    # [dünya konumu, renk, boyut, kenara sabitle?] (büyük harita da kullanır)
var route := PackedVector3Array()        # GPS rotası (görev hedefi ya da hedef noktası)
var route_color := WAYPOINT_COL
var district := -1
var _route_t := 0.0
var _dist_lbl: Label
var _dist_tag: Label
var _dist_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_speed = _label(root, 52, HORIZONTAL_ALIGNMENT_RIGHT)
	_anchor(_speed, Vector2(1, 1), Rect2(-340, -140, 310, 70))

	_health = ProgressBar.new()
	_health.max_value = 100.0
	_health.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	_health.add_theme_stylebox_override("background", bg)
	_health_fill = StyleBoxFlat.new()
	_health_fill.bg_color = Color(0.3, 0.9, 0.4)
	_health.add_theme_stylebox_override("fill", _health_fill)
	_anchor(_health, Vector2(1, 1), Rect2(-250, -62, 220, 14))
	root.add_child(_health)
	_health_lbl = _label(root, 16, HORIZONTAL_ALIGNMENT_RIGHT)
	_anchor(_health_lbl, Vector2(1, 1), Rect2(-460, -68, 200, 24))

	_prompt = _label(root, 26, HORIZONTAL_ALIGNMENT_CENTER)
	_anchor(_prompt, Vector2(0.5, 1), Rect2(-400, -210, 800, 40))
	_prompt.add_theme_color_override("font_color", Color(1.0, 0.9, 0.4))
	_drift = _label(root, 34, HORIZONTAL_ALIGNMENT_CENTER)
	_anchor(_drift, Vector2(0.5, 1), Rect2(-400, -104, 800, 50))
	_drift.add_theme_color_override("font_color", Color(1.0, 0.62, 0.2))

	_stars = StarsView.new()
	_anchor(_stars, Vector2(1, 0), Rect2(-250, 20, 230, 48))
	root.add_child(_stars)

	_heli = _label(root, 20, HORIZONTAL_ALIGNMENT_RIGHT)
	_anchor(_heli, Vector2(1, 0), Rect2(-660, 32, 400, 28))

	_clock = _label(root, 28, HORIZONTAL_ALIGNMENT_RIGHT)
	_anchor(_clock, Vector2(1, 0), Rect2(-250, 72, 230, 40))
	_weather_lbl = _label(root, 18, HORIZONTAL_ALIGNMENT_RIGHT)
	_anchor(_weather_lbl, Vector2(1, 0), Rect2(-470, 82, 310, 26))
	_weather_lbl.add_theme_color_override("font_color", Color(0.78, 0.85, 0.95))

	_money = _label(root, 38, HORIZONTAL_ALIGNMENT_RIGHT)
	_money.add_theme_color_override("font_color", Color(0.45, 1.0, 0.5))
	_anchor(_money, Vector2(1, 0), Rect2(-350, 110, 330, 50))
	_money_delta = _label(root, 28, HORIZONTAL_ALIGNMENT_RIGHT)
	_anchor(_money_delta, Vector2(1, 0), Rect2(-350, 158, 330, 40))
	_money_delta.modulate.a = 0.0

	_life = _label(root, 18, HORIZONTAL_ALIGNMENT_RIGHT)
	_anchor(_life, Vector2(1, 0), Rect2(-660, 200, 640, 26))
	_life.add_theme_color_override("font_color", Color(1.0, 0.8, 0.92))
	_objective = _label(root, 26, HORIZONTAL_ALIGNMENT_CENTER)
	_objective.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55))
	_anchor(_objective, Vector2(0.5, 0), Rect2(-600, 132, 1200, 40))
	_timer = _label(root, 40, HORIZONTAL_ALIGNMENT_CENTER)
	_anchor(_timer, Vector2(0.5, 0), Rect2(-200, 170, 400, 54))

	_map = Minimap.new()
	_map.clip_contents = true
	_anchor(_map, Vector2(0, 1), Rect2(24, -264, 240, 240))
	root.add_child(_map)

	_dist_lbl = _label(root, 52, HORIZONTAL_ALIGNMENT_RIGHT)
	_anchor(_dist_lbl, Vector2(1, 1), Rect2(-1000, -320, 960, 66))
	_dist_tag = _label(root, 22, HORIZONTAL_ALIGNMENT_RIGHT)
	_dist_tag.add_theme_color_override("font_color", Color(1.0, 0.8, 0.45))
	_anchor(_dist_tag, Vector2(1, 1), Rect2(-1000, -258, 960, 32))
	_dist_lbl.modulate.a = 0.0
	_dist_tag.modulate.a = 0.0

	_msg = _label(root, 30, HORIZONTAL_ALIGNMENT_CENTER)
	_anchor(_msg, Vector2(0.5, 0), Rect2(-600, 80, 1200, 50))
	_msg.modulate.a = 0.0

	_big = _label(root, 110, HORIZONTAL_ALIGNMENT_CENTER)
	_anchor(_big, Vector2(0.5, 0.5), Rect2(-700, -110, 1400, 140))
	_big.visible = false

	_busted = ProgressBar.new()
	_busted.max_value = 1.0
	_busted.show_percentage = false
	var bfill := StyleBoxFlat.new()
	bfill.bg_color = Color(0.3, 0.5, 1.0)
	_busted.add_theme_stylebox_override("fill", bfill)
	_busted.add_theme_stylebox_override("background", bg)
	_anchor(_busted, Vector2(0.5, 1), Rect2(-200, -120, 400, 16))
	root.add_child(_busted)
	_busted_lbl = _label(root, 22, HORIZONTAL_ALIGNMENT_CENTER)
	_busted_lbl.text = "YAKALANIYORSUN — HAREKET ET!"
	_anchor(_busted_lbl, Vector2(0.5, 1), Rect2(-300, -158, 600, 34))

	_hurt = ColorRect.new()
	_hurt.color = Color(0.8, 0.0, 0.0, 0.0)
	_hurt.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hurt)
	root.move_child(_hurt, 0)

	_cross = Crosshair.new()
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_cross, Vector2(0.5, 0.5), Rect2(-20, -20, 40, 40))
	root.add_child(_cross)

	_weapon = _label(root, 26, HORIZONTAL_ALIGNMENT_RIGHT)
	_anchor(_weapon, Vector2(1, 1), Rect2(-560, -190, 530, 40))

	_shop = _label(root, 24, HORIZONTAL_ALIGNMENT_LEFT)
	_shop.add_theme_constant_override("line_spacing", 6)
	_anchor(_shop, Vector2(0, 0.5), Rect2(40, -150, 620, 300))
	var sbg := StyleBoxFlat.new()
	sbg.bg_color = Color(0.05, 0.05, 0.06, 0.82)
	sbg.border_color = Color(1.0, 0.45, 0.15)
	sbg.set_border_width_all(2)
	sbg.set_content_margin_all(16)
	_shop.add_theme_stylebox_override("normal", sbg)
	_shop.visible = false

	_radio = _label(root, 22, HORIZONTAL_ALIGNMENT_LEFT)
	_radio.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	_anchor(_radio, Vector2(0, 1), Rect2(24, -300, 900, 34))
	_radio.modulate.a = 0.0

	_help = _label(root, 17, HORIZONTAL_ALIGNMENT_LEFT)
	_help.text = "W/S veya oklar: gaz / fren-geri   A/D: direksiyon   Boşluk: el freni (yayayken zıpla)\nF: araçtan in / araca bin   E: konuş, satın al, hayvan sev, evine gir   Shift: koş, motosiklette ön tekeri kaldır   Fare: kamera   C: arkaya bak   R: aracı düzelt\nSağ tık: nişan al   Sol tık: ateş et   1-3 / Q: silah seç   R (yayayken): şarjör değiştir\nN / fare tekerleği: radyo istasyonu   H: korna   - / +: müzik sesi   M: harita\nHelikopter: Boşluk tırman, Shift alçal, F paraşütle atla   T (basılı): zamanı hızlandır   Backspace: görevi iptal et   Esc / P: menü"
	_anchor(_help, Vector2(0, 0), Rect2(20, 16, 1100, 145))



func _label(parent: Control, font_size: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_constant_override("outline_size", maxi(4, font_size / 7))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _anchor(c: Control, anchor: Vector2, r: Rect2) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.position.x + r.size.x
	c.offset_bottom = r.position.y + r.size.y


## Radyo istasyonu / müzik sesi bilgisi (mini haritanın üstünde, birkaç saniye).
func show_radio(text: String) -> void:
	_radio.text = text
	if _radio_tween:
		_radio_tween.kill()
	_radio.modulate.a = 1.0
	_radio_tween = create_tween()
	_radio_tween.tween_interval(3.0)
	_radio_tween.tween_property(_radio, "modulate:a", 0.0, 0.8)


## Vurulunca ekran kızarır.
func damage_flash(amount: float) -> void:
	if _hurt_tween:
		_hurt_tween.kill()
	_hurt.color.a = clampf(0.12 + amount * 0.012, 0.12, 0.4)
	_hurt_tween = create_tween()
	_hurt_tween.tween_property(_hurt, "color:a", 0.0, 0.5)


## Atış bir şeye isabet etti: nişangâh kısa süre kırmızı olur.
func hit_marker() -> void:
	_cross.hit_t = 0.18


## Saatin solundaki hava yazısı; yol ıslaksa belirtilir.
func weather_text() -> String:
	var t := Weather.state_name(weather.state)
	if Weather.wet > 0.3 and not weather.is_raining():
		t += " · ıslak yol"
	return t


func show_message(text: String) -> void:
	_msg.text = text
	if _msg_tween:
		_msg_tween.kill()
	_msg.modulate.a = 1.0
	_msg_tween = create_tween()
	_msg_tween.tween_interval(3.0)
	_msg_tween.tween_property(_msg, "modulate:a", 0.0, 0.8)


## Büyük yazıyı birkaç saniye gösterip kendiliğinden kaldırır.
func flash_big(text: String, color: Color, secs: float) -> void:
	show_big(text, color)
	var gen := _big_gen
	await get_tree().create_timer(secs).timeout
	if gen == _big_gen:
		hide_big()


func on_money_changed(_money_now: int, delta: int) -> void:
	if delta == 0:
		return
	_money_delta.text = ("+" if delta > 0 else "") + Economy.fmt(delta)
	_money_delta.add_theme_color_override("font_color", Color(0.45, 1.0, 0.5) if delta > 0 else Color(1.0, 0.4, 0.35))
	if _delta_tween:
		_delta_tween.kill()
	_money_delta.modulate.a = 1.0
	_delta_tween = create_tween()
	_delta_tween.tween_interval(2.5)
	_delta_tween.tween_property(_money_delta, "modulate:a", 0.0, 0.8)


func show_big(text: String, color: Color) -> void:
	_big_gen += 1
	_big.text = text
	_big.add_theme_color_override("font_color", color)
	_big.visible = true
	_big.modulate.a = 0.0
	create_tween().tween_property(_big, "modulate:a", 1.0, 0.4)


func hide_big() -> void:
	_big.visible = false


## Büyük yazıların harfleri ilk kullanıldıkları anda çizilip belleğe alınır; uzun bir yazı oyunu takar.
## Açılıştan sonra her karede iki harf görünmez bir yazıyla önceden hazırlanır.
func _warm_glyphs() -> void:
	if _warm_i >= WARM.length() * 2:
		if _warm:
			_warm.queue_free()
			_warm = null
		return
	var big := _warm_i < WARM.length()
	if _warm == null or _warm_i == WARM.length():
		if _warm:
			_warm.queue_free()
		_warm = (_big if big else _msg).duplicate() as Label
		_warm.visible = true
		_warm.modulate.a = 0.0
		_big.get_parent().add_child(_warm)
	var t := WARM.substr(_warm_i % WARM.length(), 2)
	_warm.text = t if big else t + t.to_lower()
	_warm_i += 2


func _process(delta: float) -> void:
	_warm_glyphs()
	_time += delta
	_help.modulate.a = 1.0 if _time < 12.0 else 0.45
	_map.player = target
	_map.heading = camera.yaw if camera else 0.0
	_map.city = city
	_map.wanted = wanted
	_prompt.text = prompt
	if game and game.drift:
		_drift.text = game.drift.label_text()
		_drift.modulate.a = 1.0 if game.drift.drifting else 0.6
		if game.tricks.points >= 1.0:  # motosiklet hareketleri aynı yerde gösterilir
			_drift.text = game.tricks.label_text()
			_drift.modulate.a = 1.0 if game.tricks.active else 0.6
	if economy:
		_money.text = Economy.fmt(economy.money)
	blips = []
	if missions:
		var job: Variant = missions
		if not missions.active and game:
			if game.heist.active:
				job = game.heist
			elif game.story.active:
				job = game.story
			elif game.race.active:
				job = game.race
			elif game.vigilante.active:
				job = game.vigilante
			elif game.fire.active:
				job = game.fire
			elif game.metro.active:
				job = game.metro
			elif game.bounty.active:
				job = game.bounty
			elif game.smuggling.active:
				job = game.smuggling
			elif game.snatch.active:
				job = game.snatch
			elif game.sea.job() != null:
				job = game.sea.job()
			elif game.air.job() != null:
				job = game.air.job()
			elif game.taxi.active:
				job = game.taxi
			elif game.monsters.job() != null:
				job = game.monsters.job()
		_objective.visible = job.active
		_objective.text = job.objective
		_timer.visible = job.active and job.time_left >= 0.0
		if job is StreetRace and job.active:
			_timer.visible = true
			_timer.text = job.timer_text()
			_timer.add_theme_color_override("font_color", Color(0.4, 1.0, 0.5) if job.place == 1 else Color.WHITE)
		elif _timer.visible:
			var s := ceili(job.time_left)
			_timer.text = "%d:%02d" % [s / 60, s % 60]
			_timer.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3) if s <= 15 else Color.WHITE)
		if missions.active:
			if missions.has_target:
				blips.append([missions.target_pos, MissionManager.COLORS[missions.type], 9.0, true])
		elif not (game and (game.race.active or game.story.active)):
			for i in missions.givers.size():
				blips.append([missions.givers[i].global_position, MissionManager.COLORS[i], 7.0, true])
	if game and game.race.active:
		blips.append_array(game.race.rival_blips())
		blips.append([game.race.target_pos, StreetRace.COLOR, 9.0, true])
	elif game and game.race.givers[0].visible:
		for g in game.race.givers:
			blips.append([g.global_position, StreetRace.COLOR, 7.0, true])
	if game and game.taxi.has_target and not missions.active:
		blips.append([game.taxi.target_pos, TaxiJob.COLOR, 9.0, true])
	if game:
		for m in game.garage.markers:
			blips.append([m.global_position, Garage.COLOR, 6.0, false])
		for m in game.business.markers:
			blips.append([m.global_position, Business.COLOR, 6.0, false])
		blips.append([game.exports.marker.global_position, ExportJob.COLOR, 6.0, false])
		blips.append([game.tuning.marker.global_position, Tuning.COLOR, 6.0, false])
		blips.append_array(game.cash_van.blips())
		blips.append_array(game.vigilante.blips())
		blips.append_array(game.fire.blips())
		blips.append_array(game.heist.blips())
		blips.append_array(game.metro.blips())
		blips.append_array(game.snatch.blips())
		blips.append_array(game.stunts.blips())
		blips.append_array(game.moto_park.blips())
		blips.append_array(game.cameras.blips())
		blips.append_array(game.bounty.blips())
		blips.append_array(game.rage.blips())
		blips.append_array(game.smuggling.blips())
		blips.append_array(game.roadblocks.blips())
		blips.append_array(game.heli.blips())
		blips.append_array(game.sea.blips())
		blips.append_array(game.air.blips())
		blips.append_array(game.poyraz.blips())
		blips.append_array(game.monsters.blips())
		blips.append_array(game.story.blips())
		_heli.text = game.heli.status_text()
		_heli.modulate = Color(1.0, 0.4, 0.35) if game.heli.sees else Color(1.0, 0.85, 0.45)
		blips.append_array(game.photos.blips())
		blips.append_array(game.home.blips())
		_life.text = game.life.city_text()
		if game.online:
			blips.append_array(game.online.blips())
		var me: Node3D = game.player if is_instance_valid(game.player) else game.walker
		if is_instance_valid(me):
			blips.append_array(game.street.near_blips(me.global_position))
			blips.append_array(game.cassettes.near_blips(me.global_position))
	if economy:
		for s in economy.shops:
			blips.append([s.global_position, Color(0.3, 1.0, 0.45), 6.0, false])
	if arsenal:
		for s in arsenal.shops:
			blips.append([s.global_position, Color(1.0, 0.45, 0.15), 6.0, false])
		_update_weapon()
	if game and game.has_waypoint:
		blips.append([game.waypoint, WAYPOINT_COL, 9.0, true])
	_map.blips = blips
	_update_route(delta)
	_update_district()
	if daynight:
		_clock.text = daynight.clock_text() + (" »" if daynight.skipping() else "")
	if weather:
		_weather_lbl.text = weather_text()
	var in_car := is_instance_valid(vehicle)
	_speed.visible = in_car
	var hp := 0.0
	if in_car:
		_speed.text = "%d km/sa" % roundi(absf(vehicle.forward_speed) * 3.6)
		var size := 34 if vehicle.air else 52
		if _speed.get_theme_font_size("font_size") != size:
			_speed.add_theme_font_size_override("font_size", size)
		if vehicle.air:
			_speed.text = "%d m  ·  %s" % [maxi(roundi(vehicle.air.agl), 0), _speed.text]
		hp = vehicle.health
		_health_lbl.text = ("SAHİL POLİSİ TEKNESİ" if vehicle.boat else "POLİS ARACI") if vehicle.is_police else String(vehicle.spec.upper)
		if vehicle.flat_mask != 0:
			_health_lbl.text += "  ·  LASTİK PATLAK"
	elif is_instance_valid(walker):
		hp = walker.health
		_health_lbl.text = "CAN"
	_health.value = hp
	_health_fill.bg_color = Color(0.95, 0.25, 0.2).lerp(Color(0.3, 0.9, 0.4), clampf(hp / 100.0, 0.0, 1.0))
	if wanted:
		_stars.stars = wanted.stars
		_stars.flashing = wanted.stars > 0 and not wanted.seen
		var show_busted := wanted.busted_progress > 0.01
		_busted.visible = show_busted
		_busted_lbl.visible = show_busted
		_busted.value = wanted.busted_progress


class StarsView extends Control:
	var stars := 0
	var flashing := false
	var _t := 0.0
	var _drawn := Vector2i(-1, 0)

	func _process(delta: float) -> void:  # yalnızca görüntü değişince yeniden çizilir
		_t += delta
		var now := Vector2i(stars, 1 if flashing and fmod(_t, 0.7) < 0.35 else 0)
		if now != _drawn:
			_drawn = now
			queue_redraw()

	func _draw() -> void:
		for i in 5:
			var c := Vector2(22.0 + i * 46.0, size.y * 0.5)
			var col := Color(1, 1, 1, 0.18)
			if i < stars:
				col = Color(1.0, 0.82, 0.2)
				if flashing and fmod(_t, 0.7) < 0.35:
					col = Color(1, 1, 1, 0.45)
			var pts := _star(c, 19.0, 8.0)
			draw_colored_polygon(pts, col)
			pts.append(pts[0])
			draw_polyline(pts, Color(0, 0, 0, 0.85), 2.0, true)

	func _star(c: Vector2, r1: float, r2: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for k in 10:
			var r := r1 if k % 2 == 0 else r2
			var a := -PI * 0.5 + k * PI / 5.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		return pts


class Minimap extends Control:
	const SCALE := 0.55
	var city: City
	var player: Node3D
	var heading := 0.0
	var wanted: WantedSystem
	var blips: Array = []  # [dünya konumu, renk, boyut, kenara sabitle?]
	var route := PackedVector3Array()
	var route_color := Color.WHITE
	var district_text := ""
	var _t := 0.0
	# Yollar, bloklar ve deniz oyuncunun çevresi için bir kez çizilir (_base), sonra yalnızca kaydırılıp
	# döndürülür; 40 m'de bir yenilenir. İşaretler, rota ve çerçeve (_top) her karede çizilir.
	const REACH := 360.0
	var _base := Control.new()
	var _top := Control.new()
	var _base_o := Vector2.INF

	func _ready() -> void:
		for l: Control in [_base, _top]:
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(l)
		_base.draw.connect(_draw_base)
		_top.draw.connect(_draw_top)

	func _process(delta: float) -> void:
		_t += delta
		if city == null or not is_instance_valid(player) or not is_visible_in_tree():
			return
		var o := Vector2(player.global_position.x, player.global_position.z)
		if _base_o == Vector2.INF or _base_o.distance_squared_to(o) > 1600.0:
			_base_o = o
			_base.queue_redraw()
		_base.scale = Vector2(SCALE, SCALE)
		_base.rotation = heading
		_base.position = size * 0.5 + (_base_o - o).rotated(heading) * SCALE
		_top.queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.17, 0.16, 0.88))

	func _draw_base() -> void:
		if city == null or _base_o == Vector2.INF:
			return
		var o := _base_o
		var p := Vector3(o.x, 0.0, o.y)
		var hw := City.ROAD_W * 0.5
		var view := REACH
		for w: Rect2 in city.map_water:
			if w.size.x > 500.0:
				_base.draw_rect(Rect2(w.position - o, w.size), Color(0.12, 0.25, 0.36))
		if p.x > City.COAST_X - view:  # Poyraz: çayır ve kar
			_base.draw_rect(Rect2(Vector2(City.COAST_X, -900.0) - o, Vector2(Lands.SNOW_X - City.COAST_X, 2800.0)), Color(0.2, 0.26, 0.17))
			_base.draw_rect(Rect2(Vector2(Lands.SNOW_X, -900.0) - o, Vector2(1400.0, 2800.0)), Color(0.42, 0.46, 0.5))
		var pb0 := City.block_at(p)
		var bs := City.BLOCK - City.ROAD_W
		for i in range(pb0.x - 6, pb0.x + 7):
			for j in range(pb0.y - 6, pb0.y + 7):
				if not City.is_block(Vector2i(i, j)):
					continue
				var bc: Color = City.DISTRICTS[City.district_of_block(Vector2i(i, j))].map
				if city.park_blocks.has(Vector2i(i, j)) or city.land_parks.has(Vector2i(i, j)):
					bc = Color(0.2, 0.4, 0.2)
				_base.draw_rect(Rect2(Vector2(i * City.BLOCK + hw, j * City.BLOCK + hw) - o, Vector2(bs, bs)), bc.darkened(0.25))
		for e in city.rects_near(p, view):
			var r: Rect2 = e[0]
			_base.draw_rect(Rect2(r.position - o, r.size), (e[1] as Color).darkened(0.1))
		for w: Rect2 in city.map_water:
			if w.size.x <= 500.0:
				_base.draw_circle(w.get_center() - o, w.size.x * 0.5, Color(0.12, 0.25, 0.36))
		if p.x > City.SEA_X - view:
			for e in city.sea_circles:
				if (e[0] as Vector2).distance_to(o) < view + e[1]:
					_base.draw_circle((e[0] as Vector2) - o, e[1], e[2])
			for e in city.sea_rects:
				var r: Rect2 = e[0]
				_base.draw_rect(Rect2(r.position - o, r.size), e[1])
		var road_col := Color(0.5, 0.5, 0.53)
		for r: Rect2i in City.NETS:
			var lo := Vector2(r.position) * City.BLOCK - o
			var hi := Vector2(r.end) * City.BLOCK - o
			if lo.x > view * 1.5 or hi.x < -view * 1.5:
				continue
			for i in r.size.x + 1:
				if r.size.y > 0:
					_base.draw_line(Vector2(lo.x + i * City.BLOCK, lo.y - hw), Vector2(lo.x + i * City.BLOCK, hi.y + hw), road_col, City.ROAD_W)
			for j in r.size.y + 1:
				_base.draw_line(Vector2(lo.x - hw, lo.y + j * City.BLOCK), Vector2(hi.x + hw, lo.y + j * City.BLOCK), road_col, City.ROAD_W)

	func _draw_top() -> void:
		if city == null or not is_instance_valid(player):
			return
		var yaw := heading
		var c := size * 0.5
		var o := Vector2(player.global_position.x, player.global_position.z)
		_top.draw_set_transform(c, yaw, Vector2(SCALE, SCALE))
		if route.size() >= 2:
			var pts := PackedVector2Array()
			for q in route:
				pts.append(Vector2(q.x, q.z) - o)
			_top.draw_polyline(pts, route_color, 6.0)
		for n in get_tree().get_nodes_in_group("vehicles"):
			var v := n as Vehicle
			if v == null or v == player or not v.is_police or v.is_destroyed or v.remote:
				continue
			var col := Color(0.3, 0.5, 1.0)
			if v.siren_on:
				col = Color(1, 0.2, 0.2) if fmod(_t, 0.5) < 0.25 else Color(0.25, 0.45, 1.0)
			_top.draw_circle(Vector2(v.global_position.x, v.global_position.z) - o, 9.0, col)
		_top.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# Görev / atölye işaretleri: harita dışındaysa kenara yapıştırılır (yön gösterir).
		var half := size * 0.5 - Vector2(10, 10)
		for b in blips:
			var wp: Vector3 = b[0]
			var d := (Vector2(wp.x, wp.z) - o).rotated(yaw) * SCALE
			var k := minf(half.x / maxf(absf(d.x), 0.001), half.y / maxf(absf(d.y), 0.001))
			if k < 1.0:
				if not b[3]:
					continue
				d *= k
			var sz: float = b[2]
			var col: Color = b[1]
			if fmod(_t, 0.8) < 0.15 and sz > 8.0:
				col = Color.WHITE
			_top.draw_rect(Rect2(c + d - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), col)
			_top.draw_rect(Rect2(c + d - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Color(0, 0, 0, 0.8), false, 1.5)
		var arrow := PackedVector2Array([c + Vector2(0, -10), c + Vector2(8, 9), c + Vector2(0, 4), c + Vector2(-8, 9)])
		_top.draw_colored_polygon(arrow, Color.WHITE)
		var border := Color(1, 1, 1, 0.6)
		if wanted and wanted.stars > 0:
			border = Color(1, 0.2, 0.2) if fmod(_t, 0.6) < 0.3 else Color(0.25, 0.45, 1.0)
		_top.draw_rect(Rect2(Vector2.ZERO, size), border, false, 3.0)
		if district_text != "":
			var f := ThemeDB.fallback_font
			_top.draw_string_outline(f, Vector2(0, size.y - 10), district_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 17, 5, Color(0, 0, 0, 0.9))
			_top.draw_string(f, Vector2(0, size.y - 10), district_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 17, Color(1, 1, 1, 0.92))


## Görev hedefi varsa ona, yoksa hedef noktasına GPS rotası (0,3 saniyede bir yenilenir).
func _update_route(delta: float) -> void:
	_route_t -= delta
	if _route_t > 0.0:
		return
	_route_t = 0.3
	route = PackedVector3Array()
	if city == null or not is_instance_valid(target):
		_map.route = route
		return
	var dest := Vector3.INF
	if missions and missions.active and missions.has_target:
		dest = missions.target_pos
		route_color = MissionManager.COLORS[missions.type]
	elif game and game.heist.target() != Vector3.INF:
		dest = game.heist.target()
		route_color = Heist.COLOR
	elif game and game.story.target() != Vector3.INF:
		dest = game.story.target()
		route_color = Story.COLOR
	elif game and game.fire.target() != Vector3.INF:
		dest = game.fire.target()
		route_color = FireDept.COLOR
	elif game and game.race.has_target:
		dest = game.race.target_pos
		route_color = StreetRace.COLOR
	elif game and game.taxi.has_target:
		dest = game.taxi.target_pos
		route_color = TaxiJob.COLOR
	elif game and game.has_waypoint:
		dest = game.waypoint
		route_color = WAYPOINT_COL
	elif game and game.sea.target() != Vector3.INF:
		dest = game.sea.target()
		route_color = Sea.COLOR
	elif game and game.air.target() != Vector3.INF:
		dest = game.air.target()
		route_color = Air.COLOR
	if dest != Vector3.INF and target.global_position.distance_to(dest) > 25.0:
		if is_instance_valid(vehicle) and vehicle.air:  # helikopter yol izlemez
			route = PackedVector3Array([target.global_position, dest])
		else:
			route = _sea_route(target.global_position, dest)
	_map.route = route
	_map.route_color = route_color


## 0: ana şehir, 1: deniz, 2: Poyraz kıtası.
static func _side_of(p: Vector3) -> int:
	return 0 if p.x <= City.SEA_X else (1 if p.x < City.COAST_X else 2)


## Denizde düz çizgi; kara ile deniz arasında yol iskelenin ucundan, iki kara arasında feribottan geçer.
func _sea_route(from: Vector3, dest: Vector3) -> PackedVector3Array:
	var a := _side_of(from)
	var b := _side_of(dest)
	if a == b:
		return PackedVector3Array([from, dest]) if a == 1 else city.gps_route(from, dest)
	if a != 1 and b != 1:
		var s0: Vector3 = Ferry.STOPS[0 if a == 0 else 1][0]
		var s1: Vector3 = Ferry.STOPS[0 if b == 0 else 1][0]
		return city.gps_route(from, s0) + city.gps_route(s1, dest)
	var land := a if b == 1 else b
	var root := Vector3(City.SEA_X - 8.0, 0.0, Marina.Z) if land == 0 else Vector3(City.COAST_X + 14.0, 0.0, Lands.PIER.z)
	var head := Marina.HEAD if land == 0 else Lands.PIER
	if b == 1:
		return city.gps_route(from, root) + PackedVector3Array([head, dest])
	return PackedVector3Array([from, head]) + city.gps_route(root, dest)


## Yeni bir mahalleye girince adını gösterir.
func _update_district() -> void:
	if city == null or not is_instance_valid(target):
		return
	if game and game.heist.inside():
		return
	var d := city.district_at(target.global_position)
	var p := target.global_position
	if City.is_sea(p):
		if p.x < City.SEA_X + 72.0:
			d = City.LIMAN
		elif p.x > City.COAST_X - 86.0 and p.z > 3.0 * City.BLOCK - 20.0 and p.z < 11.0 * City.BLOCK + 20.0:
			d = City.MERCAN
		else:
			d = City.DENIZ
	_map.district_text = city.district_name(d)
	if d == district:
		return
	var first := district < 0
	district = d
	if first or (game and game.game_state != "play"):
		return
	show_district()


func show_district() -> void:
	_dist_lbl.text = City.DISTRICTS[district].upper
	_dist_tag.text = City.DISTRICTS[district].tag
	if _dist_tween:
		_dist_tween.kill()
	_dist_lbl.modulate.a = 0.0
	_dist_tag.modulate.a = 0.0
	_dist_tween = create_tween().set_parallel(true)
	_dist_tween.tween_property(_dist_lbl, "modulate:a", 1.0, 0.5)
	_dist_tween.tween_property(_dist_tag, "modulate:a", 1.0, 0.5)
	_dist_tween.chain().tween_interval(2.8)
	_dist_tween.chain().tween_property(_dist_lbl, "modulate:a", 0.0, 1.0)
	_dist_tween.parallel().tween_property(_dist_tag, "modulate:a", 0.0, 1.0)


func _update_weapon() -> void:
	var playing := is_instance_valid(target) and not get_tree().paused
	var a := arsenal
	if a.armed():
		var w: Dictionary = Arsenal.W[a.current]
		var t := "%s%s   %d | %d" % [w.name, game.poyraz.smith.tag(a.current) if game else "", a.mag[a.current], a.reserve[a.current]]
		if a.reloading > 0.0:
			t = "%s   ŞARJÖR DEĞİŞİYOR..." % w.name
		elif game and game.poyraz.busy():
			t = "%s   (kılıfta)" % w.name
		elif not a.can_fire_here():
			t = "%s   (%s kullanılamaz)" % [w.name, "suda" if is_instance_valid(game.walker) and game.walker.swimming else "araçtan"]
		_weapon.text = t
		_weapon.add_theme_color_override("font_color", Color(1.0, 0.5, 0.4) if a.total_ammo(a.current) == 0 else Color.WHITE)
	else:
		_weapon.text = "SİLAHSIZ" if a.owned.has(true) else ""
		_weapon.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	_cross.visible = playing and a.can_fire_here() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	_cross.spread = 1.0 if is_instance_valid(vehicle) else (0.35 if Input.is_action_pressed("aim") else 0.7)
	_shop.visible = a.shop_open >= 0 or (game and (game.garage.open >= 0 or game.business.open >= 0 or game.exports.open or game.tuning.open or game.heist.open or game.street.playing()))
	var plan: bool = game != null and game.heist.open  # soygun panosu uzundur: mini haritanın üstünde kalsın
	if plan != _shop_plan:
		_shop_plan = plan
		_shop.add_theme_font_size_override("font_size", 20 if plan else 24)
		_shop.add_theme_constant_override("line_spacing", 4 if plan else 6)
		_shop.size.y = 0.0
		_shop.offset_top = -280.0 if plan else -150.0
		_shop.offset_bottom = 100.0 if plan else 150.0
	if game and game.street.playing():
		_shop.text = game.street.panel_text()
	elif game and game.garage.open >= 0:
		_shop.text = game.garage.panel_text()
	elif game and game.business.open >= 0:
		_shop.text = game.business.panel_text()
	elif game and game.exports.open:
		_shop.text = game.exports.panel_text()
	elif game and game.tuning.open:
		_shop.text = game.tuning.panel_text()
	elif game and game.heist.open:
		_shop.text = game.heist.panel_text()
	elif _shop.visible:
		var lines := "SİLAHÇI   (paran: %s)\n" % Economy.fmt(economy.money if economy else 0)
		if wanted and wanted.stars > 0:
			lines += "\nAranırken satış yapılmaz.\nÖnce polisi atlat."
		else:
			for k in 4:
				lines += "\n%d   %s" % [k + 1, a.item_text(k)]
			lines += "\n\nSatın almak için numaraya bas."
		_shop.text = lines


class Crosshair extends Control:
	var spread := 0.7
	var hit_t := 0.0
	var _drawn := -1.0

	func _process(delta: float) -> void:
		var was := hit_t > 0.0
		hit_t = maxf(hit_t - delta, 0.0)
		if was != (hit_t > 0.0) or spread != _drawn or was:
			_drawn = spread
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var col := Color(1.0, 0.25, 0.2) if hit_t > 0.0 else Color(1, 1, 1, 0.9)
		var gap := 4.0 + spread * 8.0
		var ln := 7.0
		for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			var v: Vector2 = d
			draw_line(c + v * gap, c + v * (gap + ln), Color(0, 0, 0, 0.7), 4.0)
			draw_line(c + v * gap, c + v * (gap + ln), col, 2.0)
		draw_circle(c, 1.8, col)
