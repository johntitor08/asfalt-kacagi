class_name Trailer
extends Node3D
## Fragman çekimi (--fragman=N). Her sahne ayrı çalıştırılır ve Godot'un film kipiyle kaydedilir:
## (kayıt boyutu proje ayarından gelir: çekerken override.cfg içinde [display] 1920x1080 verilir)
##   godot --path . --resolution 1920x1080 --fixed-fps 60 --write-movie cikti.avi -- --fragman=3
## Sahne başlayınca "[fragman] basla K" yazar (K: videodaki kare). Kurgu: tools/blender/fragman.py
## Takip ve konvoy sahnelerinde araçlar çizilmiş yollarda kinematik yürür (Vehicle.remote);
## rampa, yarış ve çatışma sahneleri oyunun kendi fiziği ve yapay zekâsıdır.

const ORANGE := Color(1.0, 0.5, 0.15)
const RED := Color(0.85, 0.1, 0.08)
const FPS := 60
const PAD := 10                  # sahnenin başına ve sonuna kurgu payı (kare)
const BAR := 4.0 * 60.0 / 102.0  # synthwave ölçüsü (sn)
const CBAR := 4.0 * 60.0 / 140.0 # kovalamaca ölçüsü
## Sahne süreleri (sn); kurgudaki sıra fragman.py'dedir (14: motosiklet, 15-16: ev, 17-18: deniz, 19-20: Poyraz,
## 21: havaray, 22-24: canavarlar ve hazine, 25: itfaiye, 26: hikâye, 27: online,
## 28: kapak görseli, yalnızca --kare ile; 29-31: büyük soygun: baskın, kasa, kaçış;
## 32: karakter tasarımı, 33: dövüş kulübü, 34: araca tutunma;
## 35: deniz uçağı kalkışı, 36: posta uçuşu; 37-38: Hurda Arenası: yandan vuruş, Buldozer;
## 39-40: Derin Mavi: batığa dalış, köpekbalığı; 41-42: kayak: rampadan atlayış, çığ;
## 43-44: mağaralar: arabayla Buz Mağarası, yarasalar; 45-46: Fırtına Avcısı: hortumu kovalama, savrulma;
## 47-48: Ağır Yük: yol kesen dorseyle savrulur, tanker virajda devrilip patlar;
## 49-50: Firar: bahçede kovalamaca, gece iple surdan aşma; 51-52: Halı Saha: gol, kupa töreni;
## 53-56: Lunapark: hız treninde ilk düşüş, takla, çarpışan arabalar, serbest düşüş).
const LENGTHS := [0.0, BAR * 2, BAR * 2, BAR, BAR, BAR * 2, CBAR * 2, CBAR * 2, CBAR * 2, CBAR * 2, BAR * 2, BAR * 2, BAR * 2, BAR * 2 + 2.0, CBAR * 2, BAR * 2, BAR * 2,
	BAR * 2, CBAR * 2, BAR * 2, BAR * 2, BAR * 2, CBAR * 3, CBAR * 3, CBAR * 2, BAR * 2, BAR * 2, BAR * 2, 1.0, CBAR * 2, CBAR * 2, CBAR * 2, BAR * 2, CBAR * 2, CBAR * 2, BAR, BAR * 2, CBAR * 2, CBAR * 2, BAR * 2, CBAR * 2, BAR * 2, CBAR * 2, BAR * 2, CBAR * 2, CBAR * 2, CBAR * 2, CBAR * 2, CBAR * 2, CBAR * 2, CBAR * 2, CBAR * 2, CBAR * 2, CBAR * 2, CBAR * 2, CBAR * 2, CBAR * 2]

var game: Game
var shot := 1
var stills := false

var cam: Camera3D
var _tick := Callable()
var _t := 0.0
var _live := false
var _frames := 0
var _cover: ColorRect
var _ui: CanvasLayer
var _actors: Array[Vehicle] = []
var _fog := 0.6                  # sis çarpanı
var _k := 1.0                    # yazıların ekran ölçeği (tasarım: 1080 satır)


static func shot_from(args: PackedStringArray) -> int:
	for a in args:
		if a.begins_with("--fragman="):
			return a.substr(10).to_int()
	return -1


func _ready() -> void:
	game.daynight.every_frame = true
	process_physics_priority = -10
	_ui = CanvasLayer.new()
	_ui.layer = 50
	add_child(_ui)
	_cover = ColorRect.new()
	_cover.color = Color.BLACK
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_cover)
	cam = Camera3D.new()
	cam.near = 0.1
	cam.far = 2500.0
	add_child(cam)
	_run.call_deferred()


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _run() -> void:
	if shot == 0:
		_write_music()
		return
	get_viewport().set_disable_input(true)  # pencereye düşen bir tuş (P/Esc) çekimi duraklatmasın
	seed(shot * 7919)
	game.rng.seed = shot * 104729
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)  # müzik kurguda eklenir
	get_viewport().msaa_3d = Viewport.MSAA_8X
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_window().content_scale_size = Vector2i(1280, 720)
	_k = 720.0 / 1080.0
	game.hud.visible = false
	game.hud.hints = false
	for n: Node in game.find_children("*", "", true, false):
		if n is WorldMarker:  # görev ve dükkân işaretleri kadraja girmesin
			n.process_mode = Node.PROCESS_MODE_DISABLED
			(n as WorldMarker).visible = false
	game.weather.set_state("acik", true, 99.0)
	for n: Node in game.city.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.visibility_range_begin > 0.0:  # uzaktaki kutu konteynerler: ayrıntılısı her uzaklıkta çizilecek
			g.visible = false
		g.visibility_range_end = 0.0  # uzak ayrıntılar da görünsün
	await _wait(0.5)
	cam.make_current()
	await call("_shot_%d" % shot)
	_begin()


func _begin() -> void:
	for v in _actors:
		v.reset_physics_interpolation()
	_t = 0.0
	_live = true
	if _tick.is_valid():
		_tick.call(0.0)
	cam.reset_physics_interpolation()
	for v in _actors:
		v.reset_physics_interpolation()
	_cover.visible = false
	_frames = 0
	print("[fragman] basla %d" % Engine.get_process_frames())


func _physics_process(delta: float) -> void:
	if _live and _tick.is_valid():
		_t += delta
		_tick.call(_t)


func _process(_delta: float) -> void:
	game._env.fog_density *= _fog  # DayNightCycle her karede yeniden yazar
	if not _live:
		return
	_frames += 1
	var total := int(float(LENGTHS[shot]) * FPS) + PAD * 2
	if stills:
		for k in 8:
			if _frames == int(total * (0.06 + 0.125 * k)):
				_still(k)
	if _frames >= total + (30 if stills else 0):
		_live = false
		print("[fragman] bitti %d kare" % _frames)
		Engine.time_scale = 1.0
		get_tree().quit()


func _still(k: int) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://fragman_shot_%d_%d.png" % [shot, k]))


func _write_music() -> void:
	var dir := ProjectSettings.globalize_path("res://build/fragman/")
	DirAccess.make_dir_recursive_absolute(dir)
	Synth.to_wav(MusicGen.synthwave()).save_to_wav(dir + "synthwave.wav")
	Synth.to_wav(MusicGen.chase()).save_to_wav(dir + "chase.wav")
	print("[fragman] muzikler yazildi")
	get_tree().quit()


# ---------------------------------------------------------------- yardımcılar

func _time(h: float) -> void:
	game.daynight.hours = h


func _look(from: Vector3, to: Vector3, fov := 55.0) -> void:
	cam.fov = fov
	cam.global_transform = Transform3D(Basis.looking_at(to - from, Vector3.UP), from)


static func _ease(u: float) -> float:
	return smoothstep(0.0, 1.0, u)


## Oyuncunun yerini değiştirir: trafik ve yayalar onun çevresinde doğar.
func _stage(pos: Vector3, vtype := "sport", color := RED) -> Vehicle:
	if is_instance_valid(game.player):
		game.player.queue_free()
		game.player = null
	if is_instance_valid(game.walker):
		game.walker.queue_free()
		game.walker = null
	game._spawn_player_car(Transform3D(Basis.IDENTITY, pos + Vector3.UP * 0.6), color, 100.0, false, -1, vtype)
	for ch in game.player.get_children():
		if ch is PlayerController:
			ch.queue_free()
	return game.player


func _car(vtype: String, color: Color, police := false) -> Vehicle:
	var v := Vehicle.new()
	v.remote = true
	v.is_police = police
	v.configure(vtype)
	v.body_color = color
	v.position = Vector3(0, -50, 0)
	game.add_child(v)
	_actors.append(v)
	return v


func _script(v: Vehicle) -> void:
	v.remote = true
	v.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	v.freeze = true
	v.set_solid(false)
	_actors.append(v)


static func _ride(v: Vehicle) -> float:
	return 0.2 + Vehicle.REST - ModelSet.REST_SINK + v.wheel_r


## Aracı fn(t) yolunda yürütür. slip: burnun gidiş yönünden kaçması (drift, rad). flags: NetState bayrakları.
func _drive(v: Vehicle, fn: Callable, t: float, flags := 0, slip := 0.0) -> void:
	var p: Vector3 = fn.call(t)
	var a: Vector3 = fn.call(t - 0.04)
	var b: Vector3 = fn.call(t + 0.04)
	var vel := (b - a) / 0.08
	var acc := (b - 2.0 * p + a) / 0.0016
	var flat := Vector3(vel.x, 0, vel.z)
	if flat.length() < 0.5:
		flat = -v.global_basis.z
	var dir := flat.normalized()
	var right := dir.cross(Vector3.UP)
	var lat := acc.dot(right)
	var sp := maxf(flat.length(), 3.0)
	var basis := Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.UP, slip)
	basis = basis * Basis(Vector3.BACK, clampf(lat * 0.006, -0.07, 0.07)) * Basis(Vector3.RIGHT, clampf(acc.dot(dir) * 0.004, -0.04, 0.04))
	var steer := clampf(-atan(2.8 * lat / (sp * sp)) / float(v.spec.steer) - slip * 1.2, -1.0, 1.0)
	v.global_transform = Transform3D(basis, p + Vector3.UP * _ride(v))
	v.throttle = 0.8
	v.apply_net({"flags": flags, "vel": vel, "health": 100.0, "steer": steer})


## Tekneyi fn(t) yolunda yürütür; yunuslama, yatma ve köpük BoatRig'indir.
func _sail(v: Vehicle, fn: Callable, t: float, flags := 0) -> void:
	var p: Vector3 = fn.call(t)
	var a: Vector3 = fn.call(t - 0.1)
	var b: Vector3 = fn.call(t + 0.1)
	var vel := (b - a) / 0.2
	var dir := vel.normalized()
	var lat := ((b - 2.0 * p + a) / 0.01).dot(dir.cross(Vector3.UP))
	v.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), Vector3(p.x, BoatRig.FLOAT, p.z))
	v.throttle = 0.9
	v.apply_net({"flags": flags, "vel": vel, "health": 100.0, "steer": clampf(-lat * 0.07, -1.0, 1.0)})


## Sahneyi perde kapalıyken biraz önceden yürütür: teknelerin arkasındaki iz oluşmuş olur.
func _lead_in(secs: float) -> void:
	var t := -secs
	while t < 0.0:
		_tick.call(t)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()


## Verilen doğru parçasının çevresindeki trafiği kaldırır.
func _clear(a: Vector3, b: Vector3, half := 6.0) -> void:
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if _actors.has(v) or v == game.player or v.protected:
			continue
		var q := Geometry3D.get_closest_point_to_segment(v.global_position, a, b)
		if q.distance_to(v.global_position) < half:
			v.global_position = Vector3(0, -80, 0)
			v.queue_free()


func _no_traffic() -> void:
	game.traffic.set_physics_process(false)


func _title(text: String, at := 0.35, out := 99.0, font_size := 84) -> void:
	if OS.get_cmdline_user_args().has("--basliksiz"):  # mağaza görüntüleri için yazısız kare
		return
	var box := Control.new()
	_ui.add_child(box)
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.9
	font.spacing_glyph = 4
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", roundi(font_size * _k))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 3)
	l.add_theme_constant_override("shadow_offset_y", 4)
	l.add_theme_constant_override("shadow_outline_size", 18)
	var h := get_viewport().get_visible_rect().size.y
	l.position = Vector2(136 * _k, h - 220.0 * _k)
	box.add_child(l)
	var bar := ColorRect.new()
	bar.color = ORANGE
	bar.position = Vector2(104 * _k, h - 208.0 * _k)
	bar.size = Vector2(10 * _k, 0)
	box.add_child(bar)
	box.modulate.a = 0.0
	var tw := box.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_interval(at + PAD / 60.0)
	tw.tween_property(box, "modulate:a", 1.0, 0.18)
	tw.parallel().tween_property(bar, "size:y", font_size * 1.1 * _k, 0.35)
	tw.parallel().tween_property(l, "position:x", 136.0 * _k, 0.4).from(96.0 * _k)
	if out < 90.0:
		tw.tween_interval(out)
		tw.tween_property(box, "modulate:a", 0.0, 0.25)


func _landmark(what: String) -> Vector3:
	for l: Array in game.city.landmarks + game.city.photo_spots:
		if l[1] == what:
			return l[0]
	return Vector3.ZERO


# ---------------------------------------------------------------- sahneler

## Gün batımında Kule.
func _shot_1() -> void:
	_time(17.28)
	_fog = 0.42
	var k := _landmark("Kule")
	_stage(game.city.lane_point(Vector2i(7, 8), Vector2i(7, 7), 30.0))
	await _wait(2.0)
	_title("KOCA BİR ŞEHİR", 1.3)
	_tick = func(t: float) -> void:
		var u := t / 5.0
		_look(k + Vector3(-205.0 + 70.0 * u, 66.0 + 14.0 * u, 215.0 - 55.0 * u), k + Vector3(0, 62, 0), 50.0)


## Alçak yan takip.
func _shot_2() -> void:
	_time(17.3)
	var z := 6 * City.BLOCK + City.LANE
	var a := Vector3(5 * City.BLOCK + 20.0, 0, z)
	var car := _stage(a)
	await _wait(2.5)
	_script(car)
	_clear(a - Vector3(40, 0, 0), a + Vector3(260, 0, 0), 2.6)
	_clear(a - Vector3(30, 0, City.LANE * 2), a + Vector3(75, 0, -City.LANE * 2), 2.6)
	var fn := func(t: float) -> Vector3: return a + Vector3(26.0 * t, 0, 0.35 * sin(t * 1.3))
	_title("DİREKSİYON SENDE", 0.5)
	_tick = func(t: float) -> void:
		_drive(car, fn, t)
		var p: Vector3 = fn.call(t)
		var u := _ease(t / 5.0)
		_look(p + Vector3(lerpf(6.5, -5.5, u), lerpf(0.75, 1.5, u), lerpf(-3.9, -4.6, u)), p + Vector3(lerpf(0.4, 1.2, u), 0.75, 0.0), lerpf(58.0, 66.0, u))


## Eski Çarşı.
func _shot_3() -> void:
	_time(10.0)
	var k := _landmark("Saat Kulesi")
	k.y = 0.0
	_stage(game.city.lane_point(Vector2i(2, 3), Vector2i(3, 3), 10.0), "hatch", Color(0.95, 0.8, 0.3))
	await _wait(3.0)
	_title("BEŞ MAHALLE", 0.15)
	_tick = func(t: float) -> void:
		_look(k + Vector3(26.0 - t * 2.0, 2.0 + t * 2.2, 30.0), k + Vector3(0, 9.0 + t * 1.0, 0), 62.0)


## Liman.
func _shot_4() -> void:
	_time(16.6)
	_fog = 0.3
	var s := _landmark("Konteyner gemisi")
	_stage(game.city.lane_point(Vector2i(16, 4), Vector2i(16, 5), 30.0), "truck", Color(0.9, 0.5, 0.1))
	await _wait(2.0)
	_tick = func(t: float) -> void:
		_look(Vector3(s.x + 92.0 - t * 6.0, 13.0 + t * 2.0, s.z + 40.0 - t * 5.0), Vector3(s.x - 30.0, 16.0, s.z - 75.0), 58.0)


## Gece, yağmur, ıslak asfalt.
func _shot_5() -> void:
	_time(21.6)
	game.weather.set_state("yagmur", true, 99.0)
	var x := 6 * City.BLOCK + City.LANE
	var a := Vector3(x, 0, 10 * City.BLOCK - 10.0)
	var car := _stage(a)
	await _wait(3.0)
	_script(car)
	_clear(a + Vector3(0, 0, 30), a - Vector3(0, 0, 200), 2.6)
	var fn := func(t: float) -> Vector3: return a + Vector3(0.5 * sin(t * 1.1), 0, -22.0 * t)
	_title("GÜNDÜZ, GECE, YAĞMUR", 0.4)
	_tick = func(t: float) -> void:
		_drive(car, fn, t, NetState.BRAKE if t > 3.9 else 0)
		var p: Vector3 = fn.call(t)
		var u := _ease(t / 5.0)
		_look(p + Vector3(lerpf(-2.6, 1.0, u), lerpf(0.9, 2.1, u), lerpf(5.6, 7.6, u)), p + Vector3(0, 0.9, -6.0), 64.0)


func _chasers(n: int) -> Array[Vehicle]:
	var out: Array[Vehicle] = []
	for i in n:
		out.append(_car("sedan", Color(0.07, 0.09, 0.2), true))
	return out


## Kovalamaca: önden geriye bakan kamera.
func _shot_6() -> void:
	_time(23.3)
	var z := 7 * City.BLOCK
	var a := Vector3(3 * City.BLOCK + 10.0, 0, z)
	var car := _stage(a)
	var cops := _chasers(4)
	await _wait(2.5)
	_script(car)
	_no_traffic()
	_clear(a - Vector3(60, 0, 0), a + Vector3(220, 0, 0), 6.5)
	var fn := func(t: float) -> Vector3: return a + Vector3(31.0 * t, 0, 2.4 * sin(t * 1.7))
	_title("POLİS PEŞİNDE", 0.15)
	_tick = func(t: float) -> void:
		_drive(car, fn, t)
		for i in cops.size():
			var lag := 0.27 + i * 0.2
			var off := [0.8, -2.6, 2.9, -0.6][i] as float
			var cf := func(q: float) -> Vector3:
				return fn.call(q - lag) + Vector3(minf(q, 3.5) * (0.9 - i * 0.12), 0, off + 0.7 * sin(q * 2.3 + i * 2.0))
			_drive(cops[i], cf, t, NetState.SIREN | NetState.POLICE)
		var p: Vector3 = fn.call(t)
		var u := _ease(t / 3.5)
		_look(Vector3(p.x + lerpf(6.2, 7.6, u), lerpf(0.8, 1.9, u), z + lerpf(-2.8, 2.6, u)), Vector3(p.x - 5.0, 1.0, lerpf(z, p.z, 0.6)), 62.0)


## Kavşakta drift, tepeden helikopter gözüyle.
func _shot_7() -> void:
	_time(22.8)
	var n := game.city.node_pos(Vector2i(9, 7))
	var car := _stage(n + Vector3(-60, 0, 3.4))
	var cops := _chasers(3)
	await _wait(2.5)
	_script(car)
	_no_traffic()
	_clear(n - Vector3(100, 0, 0), n + Vector3(40, 0, 0), 7.0)
	_clear(n - Vector3(0, 0, 100), n + Vector3(0, 0, 40), 7.0)
	# doğudan gelip kuzeye dönen yol: düz, yay (R), düz
	var r := 11.0
	var c := n + Vector3(-r + 3.4, 0, -r + 3.4)  # yayın merkezi
	var path := func(s: float) -> Vector3:  # s: yay başından itibaren metre
		var arc := r * PI * 0.5
		if s < 0.0:
			return c + Vector3(s, 0, r)
		if s < arc:
			var w := s / r
			return c + Vector3(sin(w), 0, cos(w)) * r
		return c + Vector3(r, 0, -(s - arc))
	var sp := 19.0
	var t0 := 1.15
	_tick = func(t: float) -> void:
		var s := (t - t0) * sp
		var k := clampf(s / 7.0 + 0.5, 0.0, 1.0) * clampf((34.0 - s) / 16.0, 0.0, 1.0)
		_drive(car, func(q: float) -> Vector3: return path.call((q - t0) * sp), t, 0, 0.62 * _ease(k))
		for i in cops.size():
			var d := 12.0 + i * 8.5
			var kk := clampf((s - d) / 7.0 + 0.4, 0.0, 1.0) * clampf((26.0 - s + d) / 14.0, 0.0, 1.0)
			_drive(cops[i], func(q: float) -> Vector3: return path.call((q - t0) * sp - d) + Vector3(0.5 * sin(i * 3.0), 0, 0.6 * cos(i * 2.0)), t, NetState.SIREN | NetState.POLICE, 0.3 * _ease(kk))
		var p := car.global_position
		var u := t / 3.6
		_look(n + Vector3(10.5 - 4.0 * u, 17.0 + 5.0 * u, 10.5 - 3.0 * u), p.lerp(n, 0.5), 66.0)


## Çatışma: oyunun kendi nişan kamerası, polisi ve arayüzü.
func _shot_8() -> void:
	_time(15.5)
	var a := Vector2i(6, 9)
	var b := Vector2i(7, 9)
	_stage(game.city.lane_point(a, b, 8.0))
	await _wait(1.5)
	game._exit_car(true)
	await _wait(0.2)
	_no_traffic()
	var w := game.walker
	var base := game.city.node_pos(a) + Vector3(12.0, 0.3, 0.6)
	_clear(base - Vector3(30, 0, 0), base + Vector3(90, 0, 0), 9.0)
	w.global_position = base
	w.health = 100000.0
	game.arsenal.give_all()
	game.arsenal.select(1)
	game.wanted.add_heat(4.0, "")
	var bl := game.roadblocks.build(a, b, 40.0, "barikat")
	for i in (bl.cars as Array).size():
		var v := bl.cars[i] as Vehicle
		v.siren_on = true
		for sgn: float in [-1.0, 1.0]:
			game.wanted.spawn_officer(v.global_position + Vector3(-3.4 + sgn * 0.8, 0.2, sgn * 2.4 + 0.6), v)
	game.arsenal.force_aim = true
	game.hud.visible = true
	game.camera._cam.make_current()
	game.camera.yaw = -PI * 0.5
	game.hud.show_message("")
	var st := [0.0]
	await _wait(0.9)
	_tick = func(t: float) -> void:
		game.wanted.busted_progress = 0.0
		game.camera._pitch = -0.045
		game.camera._mouse_idle = 0.0
		var best: PoliceOfficer = null
		for o in game.wanted.officers:
			if is_instance_valid(o) and not o.is_destroyed and (best == null or absf(o.global_position.z - w.global_position.z) < absf(best.global_position.z - w.global_position.z)):
				best = o
		if best:
			game.arsenal.force_at = best.global_position + Vector3.UP * 1.15
			var d := best.global_position - w.global_position
			game.camera.yaw = lerp_angle(game.camera.yaw, atan2(-d.x, -d.z) + 0.055, 0.12)
			if t > 0.35 and t - float(st[0]) > 0.11 and fmod(t, 1.0) < 0.75:
				st[0] = t
				game.arsenal._cd = 0.0
				game.arsenal.fire(best.global_position + Vector3(randf_range(-0.5, 0.5), randf_range(0.8, 1.5), randf_range(-0.5, 0.5)))


## Polis aracı takla atıp patlar, spor araba kameranın yanından geçer.
func _shot_9() -> void:
	_time(17.35)
	var z := 8 * City.BLOCK
	var a := Vector3(5 * City.BLOCK, 0, z)
	var car := _stage(a)
	var cops := _chasers(3)
	await _wait(2.5)
	_script(car)
	_no_traffic()
	_clear(a - Vector3(40, 0, 0), a + Vector3(160, 0, 0), 6.5)
	var stop := a.x + 74.0
	var fn := func(t: float) -> Vector3: return Vector3(a.x + 36.0 + 24.0 * t, 0, z + 1.6)
	_tick = func(t: float) -> void:
		Engine.time_scale = lerpf(1.0, 0.42, clampf((t - 0.55) * 5.0, 0.0, 1.0))
		_drive(car, fn, t)
		for i in [1, 2]:
			_drive(cops[i], func(q: float) -> Vector3: return fn.call(q) + Vector3(-27.0 - i * 9.0 - 6.0 * maxf(q - 1.0, 0.0), 0, -5.0 + i * 1.6), t, NetState.SIREN | NetState.POLICE)
		var v := cops[0]
		var h := maxf(t - 0.55, 0.0)  # takla başlangıcı
		if h <= 0.0:
			_drive(v, func(q: float) -> Vector3: return fn.call(q) + Vector3(-7.5, 0, -5.2), t, NetState.SIREN | NetState.POLICE)
		else:
			var y := maxf(6.2 * h - 5.2 * h * h, 0.0)
			var p: Vector3 = fn.call(0.55) + Vector3(-7.5 + 21.0 * h - 3.5 * h * h, y + _ride(v), -5.2 - 0.3 * h)
			v.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5 + 0.5 * h) * Basis(Vector3.BACK, 4.4 * minf(h, 1.45)) * Basis(Vector3.RIGHT, -0.5 * minf(h, 0.6)), p)
			v.apply_net({"flags": NetState.POLICE | (NetState.WRECK if h > 0.42 else NetState.SIREN), "vel": Vector3(18, 0, 0), "health": 20.0, "steer": 0.5})
		_look(Vector3(stop, 0.95, z + 4.4), Vector3(lerpf(stop - 30.0, stop - 20.0, t / 1.8), 1.7, z + 0.2), 50.0)


## Rampa: gerçek fizik, oyunun kendi ağır çekimi.
func _shot_10() -> void:
	_time(10.5)
	var best := 0
	for i in game.stunts.ramps.size():  # denize / gökdelenlere bakan, uzun düzlüklü bir rampa
		if game.stunts.ramps[i].origin.distance_to(_landmark("Kule")) < game.stunts.ramps[best].origin.distance_to(_landmark("Kule")):
			best = i
	var xf := game.stunts.ramps[best]
	var f := -xf.basis.z
	var r := xf.basis.x
	var car := _stage(xf.origin - f * 45.0)
	car.tune(false)
	await _wait(2.0)
	_no_traffic()
	_clear(xf.origin - f * 60.0, xf.origin + f * 130.0, 7.0)
	car.place(Transform3D(Basis.looking_at(f, Vector3.UP), xf.origin - f * 24.0 + Vector3.UP * _ride(car)))
	car.linear_velocity = f * 31.0
	_title("UÇ", 1.6, 1.4, 120)
	var eye := xf.origin + f * 22.0 + r * 5.6 + Vector3.UP * 0.6
	_tick = func(_t2: float) -> void:
		car.throttle = 0.7
		car.steer_input = 0.0
		var p := car.global_position
		_look(eye, p + Vector3.UP * 0.4, clampf(1300.0 / maxf(eye.distance_to(p), 1.0), 16.0, 84.0))


## Sokak yarışı: oyunun kendi yarışı; kalkış anı.
func _shot_11() -> void:
	_time(17.2)
	var gi: Dictionary = game.race._giver_info[0]
	var a: Vector2i = gi["from"]
	var b: Vector2i = gi["to"]
	_stage(game.city.lane_point(a, b, 20.0))
	await _wait(1.5)
	game.race.start(0)
	var car := game.player
	_no_traffic()
	var f := (game.city.node_pos(b) - game.city.node_pos(a)).normalized()
	var r := f.cross(Vector3.UP)
	while game.race.state == "countdown" and game.race._cd > 0.55:
		await get_tree().physics_frame
	var o := game.city.node_pos(a)
	var front := 0.0
	for v: Vehicle in game.race.rivals:
		front = maxf(front, (v.global_position - o).dot(f))
	_clear(o, o + f * 140.0, 7.0)
	_title("SOKAK YARIŞI", 0.6)
	_tick = func(t: float) -> void:
		car.throttle = 1.0
		car.steer_input = clampf(-(car.global_position - o).dot(r) * 0.02 + 0.07, -0.1, 0.1)
		var lead := front
		for v: Vehicle in game.race.rivals:
			lead = maxf(lead, (v.global_position - o).dot(f))
		var d := maxf(front + 9.0, lead + lerpf(9.0, 7.5, _ease(t / 4.0)))
		_look(o + f * d + r * lerpf(-5.2, -3.4, _ease(t / 4.5)) + Vector3.UP * lerpf(0.6, 2.4, _ease(t / 4.5)), o + f * (d - 16.0) + r * 0.6 + Vector3.UP * 0.9, 60.0)


## Online: adlarıyla birlikte süren oyuncular ve sohbet.
func _shot_12() -> void:
	_time(8.6)
	var z := 5 * City.BLOCK
	var a := Vector3(4 * City.BLOCK + 14.0, 0, z)
	var car := _stage(a)
	var cfg := [["hatch", Color(0.15, 0.6, 0.9), "GeceKuşu"], ["pickup", Color(0.2, 0.65, 0.3), "Kaptan"], ["sedan", Color(0.95, 0.75, 0.1), "Rüzgar"], ["sport", Color(0.55, 0.25, 0.8), "Pelin"]]
	var fr: Array[Vehicle] = []
	for i in cfg.size():
		var v := _car(cfg[i][0], cfg[i][1])
		v.add_child(RemotePlayer.make_label(cfg[i][2], i + 1, 1.9 if cfg[i][0] != "pickup" else 2.2))
		fr.append(v)
	await _wait(3.0)
	_script(car)
	_clear(a - Vector3(50, 0, 0), a + Vector3(170, 0, 0), 6.5)
	_no_traffic()
	var on := game.online
	on.visible = true
	on._info.text = "Şehir 1  ·  5/8 oyuncu"
	on.log_lines.clear()
	var said := [0]
	var chat := [[0.5, "GeceKuşu: Toplandık mı?", 1], [1.5, "Kaptan: Limana kadar yarış!", 2], [2.5, "Sen: Hazırım", 0]]
	_title("ARKADAŞLARINLA AYNI ŞEHİRDE", 0.7, 99.0, 72)
	var fn := func(t: float) -> Vector3: return a + Vector3(17.0 * t, 0, 2.0 + 0.5 * sin(t * 1.2))
	_tick = func(t: float) -> void:
		while int(said[0]) < chat.size() and t > float(chat[said[0]][0]):
			var m: Array = chat[said[0]]
			on.add_line(m[1], RemotePlayer.color_of(m[2]))
			said[0] += 1
		_drive(car, fn, t)
		for i in fr.size():
			var dx := [-0.5, -8.5, -9.5, -17.0][i] as float
			var dz := [-5.4, 1.2, -4.6, -2.2][i] as float
			var flag := NetState.HORN if i == 1 and t > 1.4 and t < 2.0 else 0
			_drive(fr[i], func(q: float) -> Vector3: return fn.call(q) + Vector3(dx + 0.9 * sin(q * 0.8 + i), 0, dz + 0.35 * sin(q * 1.5 + i * 2.0)), t, flag)
		var p: Vector3 = fn.call(t)
		var u := _ease(t / 5.0)
		_look(Vector3(p.x + lerpf(8.5, 6.5, u), lerpf(1.6, 3.6, u), z + lerpf(5.6, -1.0, u)), Vector3(p.x - 6.0, 1.1, z - 0.4), 62.0)


## Kapanış: gece şehri ve oyunun adı.
func _shot_13() -> void:
	_time(20.6)
	var k := _landmark("Kule")
	_stage(game.city.lane_point(Vector2i(7, 8), Vector2i(7, 7), 30.0))
	await _wait(2.0)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.01, 0.03, 0.0)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(dim)
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 1.1
	font.spacing_glyph = 10
	var rows := []
	for e: Array in [["ASFALT KAÇAĞI", 168, Color.WHITE, 360.0], ["Tarayıcıda ücretsiz oyna", 58, ORANGE, 610.0], ["johntitortheprog.itch.io/asfalt-kacagi", 46, Color(0.9, 0.92, 0.96), 704.0]]:
		var l := Label.new()
		l.text = e[0]
		if e[1] > 100:
			l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", roundi(e[1] * _k))
		l.add_theme_color_override("font_color", e[2])
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
		l.add_theme_constant_override("shadow_outline_size", 14)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.position = Vector2(0, e[3] * _k)
		l.size = Vector2(get_viewport().get_visible_rect().size.x, 80)
		l.modulate.a = 0.0
		_ui.add_child(l)
		rows.append(l)
	var line := ColorRect.new()
	line.color = ORANGE
	_ui.add_child(line)
	var wide := get_viewport().get_visible_rect().size.x
	_tick = func(t: float) -> void:
		var u := t / 7.0
		_look(k + Vector3(sin(0.6 + u * 0.35) * 250.0, 92.0, cos(0.6 + u * 0.35) * 250.0), k + Vector3(0, 55, 0), 52.0)
		dim.color.a = 0.45 * _ease(t / 1.2)
		(rows[0] as Label).modulate.a = _ease((t - 0.35) / 0.5)
		(rows[1] as Label).modulate.a = _ease((t - 1.5) / 0.5)
		(rows[2] as Label).modulate.a = _ease((t - 2.1) / 0.5)
		var lw := 900.0 * _k * _ease((t - 0.7) / 0.8)
		line.size = Vector2(lw, 6)
		line.position = Vector2((wide - lw) * 0.5, 582.0 * _k)


## Motosiklet: tek teker, sonra iki aracın arasından makas.
func _shot_14() -> void:
	_time(16.4)
	var z := 6 * City.BLOCK
	var a := Vector3(4 * City.BLOCK + 16.0, 0, z)
	var bike := _stage(a + Vector3(0, 0, City.LANE), "moto", Color(0.95, 0.35, 0.05))
	var cfg := [["taxi", Color(0.98, 0.78, 0.1), 13.0, City.LANE, 1.75], ["van", Color(0.9, 0.92, 0.95), -15.0, -City.LANE, 2.05],
		["hatch", Color(0.2, 0.55, 0.85), 13.0, City.LANE, 2.75], ["pickup", Color(0.25, 0.6, 0.3), -15.0, -City.LANE, 3.35]]
	var cars: Array[Vehicle] = []
	for c: Array in cfg:
		cars.append(_car(c[0], c[1]))
	await _wait(2.5)
	_script(bike)
	_no_traffic()
	_clear(a - Vector3(60, 0, 0), a + Vector3(220, 0, 0), 7.5)
	var sp := 27.0
	var zs := func(t: float) -> float:  # sağ şerit, orta çizgi, sağa dönüş, yine orta
		return City.LANE - 3.0 * (smoothstep(1.0, 1.6, t) - 0.75 * smoothstep(1.95, 2.35, t) + 0.75 * smoothstep(2.35, 2.75, t))
	var fn := func(t: float) -> Vector3: return a + Vector3(sp * t, 0, zs.call(t))
	_title("MOTOSİKLETE ATLA", 0.15)
	_tick = func(t: float) -> void:
		_drive(bike, fn, t, NetState.WHEELIE if t < 1.0 else 0)
		for i in cars.size():
			var c: Array = cfg[i]
			_drive(cars[i], func(q: float) -> Vector3: return a + Vector3(sp * float(c[4]) + float(c[2]) * (q - float(c[4])), 0, c[3]), t)
		var p: Vector3 = fn.call(t)
		var u := _ease((t - 0.5) / 1.1)
		var ang := lerpf(0.75, PI - 0.06, u)
		var d := lerpf(4.6, 5.0, u)
		_look(Vector3(p.x + cos(ang) * d, lerpf(0.7, 2.1, u), lerpf(p.z, a.z + 0.9, u * 0.5) - sin(ang) * d * 0.8), p + Vector3(lerpf(0.0, 4.0, u), 1.05, 0), lerpf(56.0, 68.0, u))


## Döşenmiş bir eve girer; arayüz gizlidir, sahneyi fragman kamerası çeker.
func _home(hour: float) -> Home:
	var h := game.home
	game._exit_car(true)
	await _wait(0.3)
	var l := game.life
	l.rooms = [1, 2, 3, 4, 5]
	l.wall = 4
	l.items = [["buzdolabi", 0, 0, 0], ["ocak", 5, 0, 0], ["tezgah", 2, 0, 0], ["masa", 3, 6, 0], ["sandalye", 3, 5, 0], ["sandalye", 5, 8, 2],
		["kanepe_luks", 10, 6, 2], ["tv", 10, 0, 0], ["hali", 10, 3, 0], ["lamba", 9, 0, 0], ["telefon", 15, 11, 3], ["tablo", 0, 2, 1], ["pikap", 13, 11, 2], ["akvaryum", 15, 5, 3],
		["yatak_cift", 19, 0, 0], ["dolap", 23, 5, 3], ["lamba", 18, 0, 0], ["hali", 19, 4, 0], ["dus", 23, 7, 3], ["klozet", 21, 7, 0], ["lavabo", 18, 7, 0],
		["bilgisayar", -8, 0, 0], ["kitaplik", -4, 0, 0], ["kosu_bandi", -10, 6, 1], ["baglama", -2, 11, 2], ["koltuk", -8, 10, 2], ["hali", -6, 5, 0], ["lamba", -1, 0, 0],
		["bitki", 0, -9, 0], ["bitki", 15, -9, 0], ["koltuk", 6, -9, 0], ["hali", 6, -6, 0], ["lamba", 5, -9, 0]]
	_time(hour)
	h.enter_now()
	l.autonomy = false
	h.speed_i = 0
	h.ui._root.visible = false
	h.ui.visible = false
	cam.make_current()
	return h


func _home_item(id: String) -> HomeGrid.Item:
	for it in game.home.grid.items:
		if it.id == id:
			return it
	return null


## Herkes işinin başına geçene kadar evi ileri sarar: [kim ("": oyuncu), iş, eşya, durduğu kare]
func _busy(who: Array, secs := 9.0) -> void:
	var h := game.home
	for a: Array in who:
		var s := h.me if a[0] == "" else h.arrive(a[0])
		s.clear()
		s.position = HomeGrid.center(a[3])
		s.add(h._task(a[1], _home_item(a[2]), s))
	var t := 0.0
	while t < secs:
		h.step(0.05)
		t += 0.05
	for n: String in LifeData.NEEDS:
		game.life.needs[n] = 80.0
	h.speed_i = 1


func _home_look(at: Vector3, yaw: float, pitch: float, dist: float, fov := 50.0) -> void:
	var h := game.home
	h.cam_yaw = yaw
	var back := Vector3(0, sin(pitch), cos(pitch)).rotated(Vector3.UP, yaw)
	_look(Home.BASE + at + back * dist, Home.BASE + at, fov)


## Ev: akşam, herkes bir işte; kamera dönerek yaklaşır.
func _shot_15() -> void:
	await _home(19.6)
	await _busy([["", "pisir", "ocak", Vector2i(5, 3)], ["elif", "tv", "tv", Vector2i(9, 5)], ["deniz", "kos", "kosu_bandi", Vector2i(-6, 8)], ["murat", "dans", "pikap", Vector2i(12, 9)], ["zeynep", "kitap", "kitaplik", Vector2i(-4, 3)]])
	_title("KENDİ EVİN", 0.4)
	_tick = func(t: float) -> void:
		var u := _ease(t / 5.0)
		_home_look(Vector3(lerpf(3.6, 4.2, u), 0.4, lerpf(1.0, 2.2, u)), lerpf(0.36, 0.66, u), lerpf(0.86, 0.62, u), lerpf(19.0, 11.5, u))


## Ev hayatı: yarım ölçüde bir değişen dört kısa an.
func _shot_16() -> void:
	await _home(20.4)
	await _busy([["", "cal", "baglama", Vector2i(-3, 9)], ["elif", "dans", "pikap", Vector2i(13, 9)], ["deniz", "kos", "kosu_bandi", Vector2i(-6, 8)], ["murat", "pisir", "ocak", Vector2i(6, 3)]])
	var cuts := [[Vector3(-0.6, 0.8, 5.2), 0.5, 0.35, 4.2], [Vector3(2.8, 0.8, 1.0), -0.5, 0.4, 4.6], [Vector3(-4.2, 0.9, 3.8), 0.9, 0.35, 4.6], [Vector3(6.9, 0.8, 4.9), -0.4, 0.35, 4.6]]
	_title("KENDİ HAYATIN", 0.2)
	_tick = func(t: float) -> void:
		var q := (t - PAD / 60.0) / (BAR * 0.5)
		var i := clampi(floori(q), 0, 3)
		var c: Array = cuts[i]
		var u := clampf(q - i, 0.0, 1.0)
		_home_look(c[0], float(c[1]) + 0.12 * u, c[2], float(c[3]) - 0.5 * u, 52.0)


## Deniz: sürat teknesi marinadan açılır, arkada şehir.
func _shot_17() -> void:
	_time(16.9)
	_fog = 0.4
	var a := Vector3(City.SEA_X + 78.0, 0, Marina.Z + 26.0)
	var boat := _stage(a, "motorboat", RED)
	boat.set_driver(game._player_look)
	await _wait(2.5)
	_script(boat)
	var fn := func(t: float) -> Vector3: return a + Vector3(23.0 * t, 0, 9.0 * sin(t * 0.75))
	_tick = func(t: float) -> void:
		_sail(boat, fn, t)
		var p: Vector3 = fn.call(t)
		var u := _ease(t / 5.0)
		_look(p + Vector3(lerpf(10.0, 5.0, u), lerpf(1.3, 3.2, u), lerpf(4.4, 6.4, u)), p + Vector3(lerpf(-2.0, -0.6, u), lerpf(1.6, 1.0, u), 0), lerpf(52.0, 62.0, u))
	await _lead_in(3.0)
	_title("DENİZE AÇIL", 0.4)


## Sahil polisi: akşam, yanardağ adasının çevresinde tekne kovalamacası.
func _shot_18() -> void:
	_time(17.55)
	_fog = 0.4
	var c: Vector3 = Isles.LIST[0][0]
	var fn := func(t: float) -> Vector3:
		var w := 2.75 - t * 0.27
		return c + Vector3(cos(w), 0, sin(w)) * (100.0 + 3.0 * sin(t * 1.6))
	var boat := _stage(fn.call(0.0), "motorboat", RED)
	boat.set_driver(game._player_look)
	var cops: Array[Vehicle] = []
	for i in 3:
		var v := _car("motorboat", Color(0.1, 0.22, 0.5), true)
		v.seat_officers(2)
		cops.append(v)
	await _wait(2.5)
	_script(boat)
	_tick = func(t: float) -> void:
		_sail(boat, fn, t)
		for i in cops.size():
			var lag := 0.42 + i * 0.27
			var off := [4.0, -4.5, 1.0][i] as float
			_sail(cops[i], func(q: float) -> Vector3:
				var p: Vector3 = fn.call(q - lag)
				return p + (p - c).normalized() * (off + 1.2 * sin(q * 1.9 + i * 2.0)), t, NetState.SIREN | NetState.POLICE)
		var p: Vector3 = fn.call(t)
		var out := (p - c).normalized()
		var fwd := (fn.call(t + 0.1) as Vector3 - p).normalized()
		var u := _ease(t / 3.5)
		_look(p + fwd * lerpf(7.5, 4.5, u) + out * lerpf(7.5, 10.0, u) + Vector3.UP * lerpf(1.4, 2.8, u), p - fwd * 4.0 - out * 5.0 + Vector3.UP * lerpf(2.8, 3.4, u), 66.0)
	await _lead_in(3.0)
	_title("DENİZDE DE PEŞİNDELER", 0.15)


## Mercan: denizden sahil şehrine ve dönme dolaba yaklaşan kamera.
func _shot_19() -> void:
	_time(7.9)
	_fog = 0.35
	_stage(game.city.lane_point(Vector2i(30, 7), Vector2i(30, 6), 20.0), "hatch", Color(0.95, 0.8, 0.3))
	await _wait(3.0)
	_title("YENİ KITA: POYRAZ", 0.4)
	var x := City.COAST_X
	_tick = func(t: float) -> void:
		var u := t / 5.0
		_look(Vector3(x - 135.0 + 100.0 * u, 27.0 - 13.0 * u, 345.0 + 62.0 * u), Vector3(x + 40.0, 9.0, 430.0).lerp(Lands.WHEEL + Vector3(0, 13.0, 0), u), 56.0)


## Karçam: karlı kasaba yolunda sürüş, ikinci ölçüde kaplıca.
func _shot_20() -> void:
	_time(16.2)
	_fog = 0.5
	var z := 6 * City.BLOCK + City.LANE
	var a := Vector3(46 * City.BLOCK + 16.0, 0, z)
	var car := _stage(a, "pickup", Color(0.85, 0.2, 0.1))
	await _wait(1.5)
	game._exit_car(true)  # oyuncu ikinci ölçüde havuzdadır
	await _wait(0.3)
	game.walker.global_position = Lands.SPA + Vector3(2.0, Lands.SPA_DECK + 0.2, 9.0)
	game.poyraz.spa.enter()
	game.daynight.rate = 1.0
	await _wait(2.5)
	_script(car)
	_no_traffic()
	_clear(a - Vector3(40, 0, 0), a + Vector3(160, 0, 0), 7.0)
	var fn := func(t: float) -> Vector3: return a + Vector3(19.0 * t, 0, 0.3 * sin(t * 1.4))
	_title("KARLI DAĞLARA ÇIK", 0.3)
	_tick = func(t: float) -> void:
		_drive(car, fn, t)
		var p: Vector3 = fn.call(t)
		var q := t - PAD / 60.0
		if q < BAR:
			var u := _ease(q / BAR)
			_look(p + Vector3(lerpf(8.5, 6.5, u), lerpf(1.0, 2.0, u), lerpf(-5.4, -3.4, u)), p + Vector3(-2.0, 1.4, -0.6), 62.0)
		else:
			var u := (q - BAR) / BAR
			_look(Lands.SPA + Vector3(17.0 - 3.5 * u, 5.2 - 1.2 * u, 16.0 - 4.5 * u), Lands.SPA + Vector3(8.0, 1.9, -2.0), 60.0)


# ---------------------------------------------------------------- 1.8-1.12: havaray, canavarlar, hazine, itfaiye, hikâye, online

## Oyuncuyu yaya olarak p'ye koyar.
func _on_foot(p: Vector3) -> OnFoot:
	game.apply_state({"aracta": false, "para": 1000, "yaya_konum": p + Vector3.UP * 0.15, "silah_var": [true, true, true],
		"silah_sarjor": [12, 30, 6], "silah_yedek": [400, 900, 90], "silah_secili": 1})
	await _wait(0.4)
	game.hud.visible = false
	cam.make_current()
	return game.walker


## Oyun kamerasını (karakter nişanda onun yönüne bakar) hedefe çevirir. true: silah hedefe dönük, ateş edilebilir.
func _aim_at(w: OnFoot, p: Vector3, k := 0.22) -> bool:
	var d := p - w.global_position
	var want := atan2(-d.x, -d.z)
	game.arsenal.force_aim = true
	game.arsenal.force_at = p + Vector3.UP * 1.15
	game.camera.yaw = lerp_angle(game.camera.yaw, want, k)
	return absf(angle_difference(game.camera.yaw, want)) < 0.1 and absf(angle_difference(w._visual.global_rotation.y, want)) < 0.2


func _on_isle(isle: int, x: float, z: float) -> Vector3:
	var c: Vector3 = Isles.LIST[isle][0]
	return Vector3(c.x + x, Isles.isle_y(isle, c.x + x, c.z + z), c.z + z)


## Havaray: tren gökdelenlerin arasından geçer; kamera önce sokaktan, sonra yanından bakar.
func _shot_21() -> void:
	_time(17.3)
	_fog = 0.45
	var m := game.metro
	_stage(game.city.lane_point(Vector2i(6, 3), Vector2i(7, 3), 10.0), "sedan", Color(0.9, 0.7, 0.2))
	await _wait(3.0)
	for i in m.trains.size():  # çekimdeki trenden başkası uzakta beklesin
		if i > 0:
			m.trains[i].s = m.stop_s[2 + i]
			m.trains[i].state = "dwell"
			m.trains[i].dwell = 99.0
	var tr: Havaray.Train = m.trains[0]
	tr.s = m.stop_s[0] + 215.0
	tr.v = Havaray.V_MAX
	tr.state = "run"
	tr.next = 1
	var s0 := tr.s
	var low := m.pos(s0 + 52.0)
	var d := m.tangent(s0 + 52.0)
	var side := d.cross(Vector3.UP)
	_title("HAVARAYA BİN", 0.4)
	_tick = func(t: float) -> void:
		var q := t - PAD / 60.0
		var nose := m.pos(tr.s)
		if q < BAR:
			_look(Vector3(low.x, 1.5, low.z) + side * 7.0, nose - d * 12.0 + Vector3.UP * 1.0, 62.0)
		else:
			var u := (q - BAR) / BAR
			_look(nose + side * lerpf(9.5, 11.5, u) + d * lerpf(12.0, 5.0, u) + Vector3.UP * lerpf(3.5, 6.5, u), nose - d * 14.0 + Vector3.UP * 0.5, 58.0)


## Harabe adasında gece: sürü yaklaşırken oyuncu ateş eder.
func _shot_22() -> void:
	_time(23.0)
	_fog = 0.5
	var mon := game.monsters
	var w := await _on_foot(_on_isle(Monsters.RUINS, -6.0, 26.0))
	_time(23.0)
	mon.enabled = false
	var f := (_on_isle(Monsters.RUINS, 4.0, 4.0) - w.global_position) * Vector3(1, 0, 1)
	f = f.normalized()
	var r := f.cross(Vector3.UP)
	for k in 11:
		var p := w.global_position + f * (9.0 + 2.1 * (k % 6)) + r * (-7.0 + 1.5 * k)
		mon.spawn_zombie(Monsters.RUINS, _on_isle(Monsters.RUINS, p.x - Isles.LIST[Monsters.RUINS][0].x, p.z - Isles.LIST[Monsters.RUINS][0].z),
			[Zombie.WALKER, Zombie.RUNNER, Zombie.WALKER, Zombie.BRUTE][k % 4], false)
	var lamp := OmniLight3D.new()  # ay ışığı yetmiyor: soluk dolgu
	lamp.light_color = Color(0.55, 0.75, 1.0)
	lamp.light_energy = 5.0
	lamp.omni_range = 42.0
	lamp.omni_attenuation = 0.6
	lamp.position = w.global_position + f * 7.0 + Vector3.UP * 9.0
	add_child(lamp)
	await _wait(0.6)
	_title("ADALARDA ZOMBİLER VAR", 0.2)
	var gun := [0.0]
	var prey: Array[Zombie] = [null]
	_aim_at(w, w.global_position + f, 1.0)
	_tick = func(t: float) -> void:
		w.health = 100.0
		var near := prey[0]
		if not is_instance_valid(near) or near.is_destroyed:  # biri düşmeden ötekine geçmez
			near = null
			for z in mon.zombies:
				if is_instance_valid(z) and not z.is_destroyed and (near == null or z.global_position.distance_to(w.global_position) < near.global_position.distance_to(w.global_position)):
					near = z
			prey[0] = near
		if near and _aim_at(w, near.global_position) and t > 0.4 and t >= float(gun[0]):
			gun[0] = t + 0.1
			game.arsenal.mag[1] = 30
			game.arsenal.fire(near.global_position + Vector3.UP * 1.15)
		var u := _ease(t / 5.0)
		var at := w.global_position
		_look(at - f * lerpf(3.6, 2.7, u) + r * lerpf(1.5, 1.1, u) + Vector3.UP * lerpf(2.1, 1.8, u), at + f * 8.0 + Vector3.UP * 1.0, 64.0)


## Kızıltepe'nin ejderhası: karşına geçip ateş püskürtür.
func _shot_23() -> void:
	_time(17.75)
	_fog = 0.4
	var mon := game.monsters
	mon.enabled = false
	var w := await _on_foot(_on_isle(Monsters.VOLCANO, -45.0, 14.0))
	_time(17.75)
	mon.enabled = true
	await _wait(1.0)
	var d := mon.dragon
	if not is_instance_valid(d):
		d = mon.spawn_dragon()
	d.wake()
	d.passes = 1  # ilk saldırısı karşıdan olsun
	for k in 60 * 25:
		await get_tree().physics_frame
		w.health = 100.0
		if d.phase == "hazir":
			break
	_title("EJDERHAYLA YÜZLEŞ", 0.3)
	var from := d.global_position
	var out := ((from - w.global_position) * Vector3(1, 0, 1)).normalized()
	var r := out.cross(Vector3.UP)
	_tick = func(t: float) -> void:
		w.health = 100.0
		if d.phase == "ates":  # alev sahnenin sonuna dek sürsün
			d._phase_t = minf(d._phase_t, 2.5)
		var u := _ease(t / 5.2)
		var at := w.global_position
		w.face_dir(out, 1.0, 1000.0)
		_look(at - out * lerpf(6.5, 9.0, u) + r * lerpf(3.0, 8.5, u) + Vector3.UP * lerpf(1.5, 3.4, u), at.lerp(d.global_position, 0.62) + Vector3.UP * 0.5, lerpf(50.0, 56.0, u))


## Harabe sandığı açılır: altınlar.
func _shot_24() -> void:
	_time(16.6)
	_fog = 0.5
	var tr := game.monsters.treasure
	game.monsters.enabled = false
	game.monsters.set_state({})
	var c: Vector3 = tr.spots[0]
	var front: Vector3 = -tr._boxes[0].global_basis.z.normalized()
	var w := await _on_foot(c + front * 1.5 + front.cross(Vector3.UP) * 0.9)
	_time(16.6)
	tr.freed.assign([0])
	tr.refresh()
	game.arsenal.current = -1
	w.face_dir(c - w.global_position, 1.0, 1000.0)
	_title("HAZİNEYİ BUL", 0.3)
	var done := [false]
	var side := front.cross(Vector3.UP)
	_tick = func(t: float) -> void:
		if t > 0.75 and not done[0]:
			done[0] = true
			tr.open(0)
		var u := _ease(t / 4.8)
		_look(c + front * lerpf(4.6, 2.7, u) - side * lerpf(2.6, 1.2, u) + Vector3.UP * lerpf(2.4, 1.9, u), c + Vector3.UP * lerpf(0.8, 0.5, u), 52.0)


## İtfaiye: akşam karanlığında su topu alevleri döver.
func _shot_25() -> void:
	_time(19.4)
	_fog = 0.6
	var fire := game.fire
	var car := _stage(game.city.lane_point(Vector2i(3, 9), Vector2i(4, 9), 20.0), "itfaiye", Color(0.8, 0.08, 0.06))
	await _wait(1.0)
	fire.start()
	fire.level = 6  # daha büyük yangın
	fire.new_call()
	var along := fire.site_out.cross(Vector3.UP)
	var at := fire.site + fire.site_out * 10.0
	at.y = 0.9
	car.place(Transform3D(Basis.looking_at(along, Vector3.UP), at))
	_no_traffic()
	_clear(at - along * 60.0, at + along * 60.0, 8.0)
	await _wait(2.5)
	car.siren_on = true
	fire.force_spray = true
	fire.force_aim = fire.live_flames()[0].global_position + Vector3.UP * 0.6
	await _wait(0.6)
	game.hud.visible = false
	_title("YANGINLARI SÖNDÜR", 0.35)
	_tick = func(t: float) -> void:
		var u := _ease(t / 5.0)
		for f in fire.live_flames():  # yangın sahnenin sonuna dek yavaş yavaş sönsün
			f.hp = maxf(f.hp, 1.0 - 0.09 * t)
		if not fire.live_flames().is_empty():
			fire.force_aim = (fire.force_aim as Vector3).lerp(fire.live_flames()[0].global_position + Vector3.UP * 0.6, 0.06)
		_look(at + fire.site_out * lerpf(9.0, 6.5, u) - along * lerpf(8.0, 3.5, u) + Vector3.UP * lerpf(2.2, 5.6, u), fire.site.lerp(at, 0.3) + Vector3.UP * 2.6, 60.0)


## Hikâye: kişiler yan yana, sonra Nermin Usta'yla konuşma.
func _shot_26() -> void:
	_time(17.2)
	_fog = 0.5
	var st := game.story
	st.enabled = false
	var base := st.loc("nermin")
	var out := ((game.city.road_projection(base) - base) * Vector3(1, 0, 1)).normalized()
	var dir := out.cross(Vector3.UP)
	var w := await _on_foot(base - out * 2.0)
	_time(17.2)
	w.visible = false
	var line: Array[StoryNpc] = []
	for kim: String in StoryData.PEOPLE:
		if kim != "sen":
			var n := StoryNpc.make(game.city, kim, base + dir * (line.size() * 1.7 - 5.1))
			game.add_child(n)
			n.stand(n.position, out)
			n._visual.rotation.y = atan2(-out.x, -out.z)
			line.append(n)
	_no_traffic()
	_clear(base - dir * 40.0 + out * 6.0, base + dir * 40.0 + out * 6.0, 12.0)
	for p in game.peds.peds:
		if is_instance_valid(p) and p.global_position.distance_to(base) < 25.0:
			p.visible = false
	await _wait(0.5)
	_title("HİKÂYE MODU: KAYIP DEFTER", 0.35)
	_tick = func(t: float) -> void:
		var u := _ease(t / 5.0)
		var x := lerpf(-4.6, 4.6, u)
		for i in line.size():  # adlar üst üste binmesin: yalnızca ortadakiler
			line[i].show_name(absf(i * 1.7 - 5.1 - x) < 1.0)
		_look(base + dir * x + out * lerpf(4.0, 5.2, u) + Vector3.UP * 1.65, base + dir * (x * 0.8) + Vector3.UP * 1.25, 50.0)


## Aynı süreçte ikinci bir ağ ucu: kendi MultiplayerAPI'si olan kutunun içinde "Net" adlı düğüm.
func _endpoint(box_name: String) -> Node:
	var box := Node.new()
	box.name = box_name
	get_tree().root.add_child(box)
	get_tree().set_multiplayer(SceneMultiplayer.new(), box.get_path())
	var n: Node = load("res://scripts/net.gd").new()
	n.name = "Net"
	box.add_child(n)
	return n


## Online: bu bilgisayardaki yerel sunucuda, uydurma adlı dört oyuncu yan yana sürer ve yazışır.
func _shot_27() -> void:
	_time(17.6)
	_fog = 0.45
	const LOCAL := "ws://127.0.0.1:17861"
	_stage(Vector3(4 * City.BLOCK, 0, 5 * City.BLOCK))
	var server := _endpoint("Sunucu")
	assert(server.call("start_server", 17861) == OK)
	Net.connect_to(LOCAL, "Kaptan", "sahil")
	var on := game.online
	for k in 300:
		await get_tree().process_frame
		if on.active:
			break
	var names := ["MaviRüzgar", "HızlıKedi", "Turbo06"]
	var clients: Array[Node] = []
	for n: String in names:
		var c := _endpoint(n)
		c.call("connect_to", LOCAL, n, "sahil")
		clients.append(c)
	for k in 400:
		await get_tree().process_frame
		if on.remotes.size() == names.size():
			break
	print("[fragman] online: %s, %d oyuncu" % [on.city_text, on.remotes.size() + 1])
	var a := Vector3(4 * City.BLOCK + 14.0, 0, 5 * City.BLOCK + 2.2)
	var car := _stage(a)
	car.add_child(RemotePlayer.make_label("Kaptan", on.my_slot, 1.75))
	await _wait(1.0)
	_script(car)
	_no_traffic()
	_clear(a - Vector3(40, 0, 0), a + Vector3(180, 0, 0), 8.0)
	game.hud.visible = false
	on.set_process(false)  # sunucunun saati çekimin ışığını değiştirmesin; arayüzü _tick yürütür
	_time(17.6)
	on.log_lines.clear()
	for c in on._log_box.get_children():
		c.queue_free()
	var fn := func(q: float) -> Vector3: return a + Vector3(21.0 * q, 0, 0)
	var spec := [["hatch", Color(0.15, 0.45, 0.95), Vector3(5.0, 0, -4.4)], ["sport", Color(0.98, 0.75, 0.1), Vector3(-9.0, 0, -6.4)], ["pickup", Color(0.2, 0.75, 0.4), Vector3(-13.0, 0, 0.6)]]
	var rps: Array = on.remotes.values()
	for r: RemotePlayer in rps:  # konumlar film karesine göre verilsin (kayıt gerçek zamanlı değildir)
		r.set_physics_process(false)
	var chat := [[0.35, 0, "Sahile kadar yarış?"], [1.35, 1, "Varım, kaybeden ısmarlar!"], [2.3, 2, "Beni bekleyin"]]
	var said := [0]
	var place := func(t: float) -> void:
		_drive(car, fn, t)
		for i in rps.size():
			var r: RemotePlayer = rps[i]
			var kind := String(spec[i][0])
			var off: Vector3 = spec[i][2]
			var path := func(q: float) -> Vector3: return fn.call(q) + off + Vector3(1.4 * sin(q * 0.9 + i * 2.0), 0, 0.25 * sin(q * 1.3 + i))
			var s := {"car": true, "type": kind, "flags": 0, "t": 0, "color": spec[i][1], "pos": path.call(t), "rot": Quaternion.IDENTITY,
				"vel": Vector3(21, 0, 0), "steer": 0.0, "health": 100.0, "weapon": -1, "shots": 0}
			r._ensure_body(s)
			r._update_extras(s, r.body())
			if not r.car.freeze:
				r.car.set_solid(false)
			_drive(r.car, path, t)
	place.call(0.0)
	await _wait(0.8)
	place.call(0.0)
	for r: RemotePlayer in rps:
		r.car.reset_physics_interpolation()
	_title("AYNI ŞEHİR KODUNU YAZ, BİRLİKTE OYNA", 1.9, 99.0, 74)
	_tick = func(t: float) -> void:
		place.call(t)
		on._update_ui(1.0 / FPS)
		if said[0] < chat.size() and t >= float(chat[said[0]][0]):
			var e: Array = chat[said[0]]
			clients[int(e[1])].call("send_chat", e[2])
			said[0] += 1
		var p: Vector3 = fn.call(t)
		var u := _ease(t / 5.0)
		_look(p + Vector3(lerpf(13.5, 10.0, u), lerpf(1.7, 4.4, u), lerpf(3.6, 4.0, u)), p + Vector3(-3.0, 1.1, -1.6), 58.0)


## Kapak görseli: kıyıda iki oyuncunun arabası, arkada Kızıltepe ve üstünde ejderha. Yazılar sonradan eklenir.
func _shot_28() -> void:
	_time(17.3)
	_fog = 0.12
	var z := 70.0
	var x := City.SEA_X - 9.0
	var car := _stage(Vector3(x, 0, z))
	var other := _car("hatch", Color(0.1, 0.42, 0.98))
	var tag := RemotePlayer.make_label("MaviRüzgar", 1, 2.05)
	tag.pixel_size *= 0.85
	other.add_child(tag)
	game.monsters.enabled = false
	var d := game.monsters.spawn_dragon()
	d.set_physics_process(false)
	d.clear_flames()
	d.state = Dragon.AV
	d.phase = "ates"
	d.blowing = true
	d._flap = 0.9
	d._yaw = 1.1
	var prey := Node3D.new()
	add_child(prey)
	prey.global_position = Vector3(x + 20.0, 4.0, z - 22.0)
	d.fire_aim = prey.global_position
	await _wait(1.5)
	_script(car)
	_no_traffic()
	_clear(Vector3(x, 0, z - 60.0), Vector3(x, 0, z + 60.0), 14.0)
	for v: Vehicle in [car, other]:
		var me := v == car
		var at := Vector3(x + 1.0, _ride(v), z + 2.0) if me else Vector3(x + 6.0, _ride(v), z - 4.6)
		v.global_transform = Transform3D(Basis.looking_at(Vector3(-1.0, 0, -0.75 if me else -0.35).normalized(), Vector3.UP), at)
		v.apply_net({"flags": 0, "vel": Vector3.ZERO, "health": 100.0, "steer": 0.35})
	d._stream.emitting = true
	d._light.visible = true
	d._light.light_energy = 7.0
	_tick = func(_t2: float) -> void:
		d.global_position = Vector3(x + 28.0, 10.8, z + 7.4)
		d._t += 1.0 / FPS
		d._pose(1.0 / FPS, prey)
		d._flap = 0.9  # kanatlar açık dursun
		d._apply_xf()
		var from := d.mouth()
		d._stream.global_transform = Transform3D(Basis.looking_at(d.fire_aim - from, Vector3.UP), from)
		d._stream.lifetime = 0.7
		_look(Vector3(x - 15.5, 1.15, z - 0.8), Vector3(x + 10.0, 4.6, z - 0.2), 32.0)


## Kule Bank'ın içi (mode 0 sessiz, 1 baskın). Bekçilerin görüş konileri kadraja girmesin diye kameralar kapalı.
func _heist(mode: int) -> Heist:
	var h := game.heist
	await _on_foot(h.marker.global_position)
	h.set_state({"kez": [1, 1, 1]})
	_time(22.0)
	h.target_i = 2
	h.mode = mode
	h.hacker = 2
	h.driver = 2
	var why := h.start()
	assert(why == "", why)
	h.enter_now()
	await _wait(0.1)
	cam.make_current()
	return h


## Büyük soygun: kapıdan baskın.
func _shot_29() -> void:
	var h := await _heist(1)
	var s := h.site
	var w := game.walker
	var f := s.front_dir
	var r := f.cross(Vector3.UP)
	w.global_position = s.front + f * 2.5
	w.reset_physics_interpolation()
	for k in 60 * 6:
		await get_tree().physics_frame
		w.health = 100.0
		if k > 40 and h.crew.any(func(g: HeistGuard) -> bool: return g.sees_target and g.dist_to_target < 14.0):
			break
	_title("BÜYÜK SOYGUN", 0.15)
	var gun := [0.35]
	_aim_at(w, w.global_position + f, 1.0)
	var pan := [game.camera.yaw]
	_tick = func(t: float) -> void:
		w.health = 100.0
		var near: HeistGuard = null
		for g in h.crew:
			if is_instance_valid(g) and g.up() and g.sees_target and (g.global_position - w.global_position).dot(f) > 1.0 and (near == null or g.dist_to_target < near.dist_to_target):
				near = g
		if near and _aim_at(w, near.global_position) and t >= float(gun[0]):
			gun[0] = t + 0.1
			game.arsenal.mag[1] = 30
			game.arsenal.fire(near.global_position + Vector3.UP * 1.15)
		var u := _ease(t / 3.6)
		var at := s.front + f * 2.5
		pan[0] = lerp_angle(pan[0], game.camera.yaw, 0.07)  # kamera nişanı izler: hedef hep kadrajda
		var a := Vector3.FORWARD.rotated(Vector3.UP, pan[0])
		_look(at - a * lerpf(1.9, 2.3, u) + a.cross(Vector3.UP) * lerpf(1.4, 1.0, u) + Vector3.UP * lerpf(2.2, 2.0, u), at + a * 8.0 + Vector3.UP * 1.0, 68.0)


## Kasa kapısı döner, içerideki altınlar görünür.
func _shot_30() -> void:
	var h := await _heist(0)
	var s := h.site
	for g in h.crew:
		g.queue_free()
	h.crew.clear()
	var w := game.walker
	var door := s.center(s.vault)
	var f := ((door - s.vault_front) * Vector3(1, 0, 1)).normalized()
	var r := f.cross(Vector3.UP)
	w.global_position = s.vault_front - f * 0.2 + r * 0.95
	w.reset_physics_interpolation()
	await _wait(0.4)
	_title("KASAYI BOŞALT", 0.5)
	var gold := door + f * 6.0
	for l: Dictionary in s.loot:
		if l.kind == "a" and (l.pos as Vector3).distance_to(door) < gold.distance_to(door) + 3.0:
			gold = l.pos
			break
	var opened := [false]
	_tick = func(t: float) -> void:
		w.face_dir(f, 1.0, 1000.0)
		if t > 0.3 and not opened[0]:
			opened[0] = true
			s.open_vault()
		# önce kapıdan dümdüz geçer, sonra altınlara döner
		var from := s.vault_front - f * 2.6 + Vector3.UP * 1.7
		_look(from.lerp(door + f * 1.9 + Vector3.UP * 1.9, _ease((t - 0.6) / 2.0)), (door + f * 6.0 + Vector3.UP * 1.3).lerp(gold + Vector3.UP * 0.5, _ease((t - 1.5) / 1.3)), 64.0)


## Bankanın önünden siyah spor arabayla kaçış; polis arkada.
func _shot_31() -> void:
	_time(22.0)
	_fog = 0.5
	var door := game.heist.door_pos(2)
	var x := 8 * City.BLOCK
	var car := _stage(Vector3(x + City.LANE, 0, door.z), "sport", Color(0.62, 0.65, 0.7))
	var cops := _chasers(3)
	await _wait(2.5)
	_script(car)
	_no_traffic()
	_clear(Vector3(x, 0, door.z + 70.0), Vector3(x, 0, door.z - 130.0), 8.0)
	Sfx.play("heist_bell", door, 2.0, 1.0, 20.0)
	var fn := func(t: float) -> Vector3:
		var q := maxf(t, 0.0)
		return Vector3(x + lerpf(5.2, 1.4, smoothstep(0.3, 1.6, q)), 0, door.z - 4.0 - 5.0 * q - 5.2 * q * q)
	var cop := func(i: int, t: float) -> Vector3:
		return Vector3(x + [-1.6, 3.2, 0.6][i], 0, door.z + 29.0 + 10.0 * i - 27.0 * t)
	_title("VE ORTADAN KAYBOL", 0.3)
	for n: Node in game.find_children("*", "Node3D", true, false):
		if n is WorldMarker:  # görev yöneticisi işareti her karede yeniden açıyor: parçalarını gizle
			for c in n.get_children():
				if c is Node3D:
					(c as Node3D).visible = false
	_tick = func(t: float) -> void:
		_drive(car, fn, t, NetState.NITRO if t < 1.6 else 0)
		for i in cops.size():
			_drive(cops[i], func(q: float) -> Vector3: return cop.call(i, q), t, NetState.SIREN | NetState.POLICE)
		var p: Vector3 = fn.call(t)
		var u := _ease(t / 3.4)
		_look(Vector3(x - 4.5, lerpf(1.1, 1.9, u), minf(door.z - 13.0, p.z - 7.0)), p + Vector3(lerpf(1.0, 0.0, u), 0.9, lerpf(1.0, 3.0, u)), lerpf(60.0, 56.0, u))


# ---------------------------------------------------------------- 1.15: karakter tasarımı, dövüş, araca tutunma

## Karakter tasarım ekranı: her vuruşta başka bir karakter, ikinci ölçüde yüze yaklaşıp saç değiştirir.
func _shot_32() -> void:
	game.enter_menu()
	await _wait(3.6)  # menü kamerası yerine otursun
	game.menu._open("karakter")
	var ed := game.menu._editor
	await _wait(1.2)
	for n in ed._box.get_children():  # başlık yazısı düğmelerin üstüne binmesin
		if not n is LookEditor.Row and n is CanvasItem:
			(n as CanvasItem).modulate.a = 0.0
	_title("KARAKTERİNİ TASARLA", 0.3)
	var beat := BAR / 4.0
	var done := [0]
	_tick = func(t: float) -> void:
		var q := t - PAD / 60.0
		while done[0] < 7 and q >= beat * (int(done[0]) + 1):
			done[0] += 1
			match int(done[0]):
				1, 2, 3:
					ed._step(1, "hazir")
				4:
					ed._step(1, "")
				5:
					ed._pick(0, "gozluk")
				6:
					ed._pick(7, "sac")
				7:
					ed._pick(6, "sac_renk")


## Dövüş kulübü: gard, kombo ve nakavt. Yumruklar, rakip ve hasar oyunundur; rakibin canı sahneye göre kısalır.
func _shot_33() -> void:
	_time(15.4)
	var c := game.club
	await _on_foot(c.ring + Vector3(0, 0, FightClub.R + 1.6))
	_time(15.4)
	_no_traffic()
	var w := game.walker
	game.arsenal.current = -1
	c.start(4)
	c._count = 0.05
	var man := c.man
	w.global_position = c.ring + Vector3(0, FightClub.MAT_H + 0.03, 0.75)
	w.reset_physics_interpolation()
	man.global_position = c.ring + Vector3(0, FightClub.MAT_H + 0.03, -0.75)
	man.reset_physics_interpolation()
	game.brawl.force_guard = true
	await _wait(0.5)
	man.fists.guard_k = 0.0
	_title("DÖVÜŞ KULÜBÜNE GİR", 0.15)
	var mid := [(w.global_position + man.global_position) * 0.5]
	var fall := [0.0]
	_tick = func(t: float) -> void:
		w.health = 100.0
		if is_instance_valid(man):
			var to := (man.global_position - w.global_position) * Vector3(1, 0, 1)
			if to.length() > 0.2:
				game.camera.yaw = atan2(-to.x, -to.z)
			if t < 2.45:
				man.health = maxf(man.health, 80.0)
			else:
				man.health = minf(man.health, 20.0)
			mid[0] = (mid[0] as Vector3).lerp((w.global_position + man.global_position) * 0.5, 0.08)
		game.brawl.force_guard = t < 0.55
		if t >= 0.6 and is_instance_valid(man) and not man.is_down:
			game.brawl.punch()
		elif is_instance_valid(man) and man.is_down and float(fall[0]) < 0.8:  # nakavt eden vuruş geriye savurur
			var step := 3.2 * (1.0 - float(fall[0])) / FPS
			fall[0] += step
			man.global_position += (man.global_position - w.global_position).slide(Vector3.UP).normalized() * step
		var u := _ease(t / 3.7)
		var ang := lerpf(0.35, -0.5, u)
		_look(mid[0] + Vector3(cos(ang) * 3.5, lerpf(1.25, 1.75, u), sin(ang) * 3.5), mid[0] + Vector3.UP * lerpf(1.05, 0.9, u), 50.0)


## Araca tutunma: taksinin arkasına asılı gider, sonra üstüne çıkar.
func _shot_34() -> void:
	_time(17.2)
	var z := 7 * City.BLOCK + City.LANE
	var a := Vector3(5 * City.BLOCK + 16.0, 0, z)
	await _on_foot(a + Vector3(-4.0, 0.2, 0))
	_time(17.2)
	var w := game.walker
	game.arsenal.current = -1
	var taxi := _car("taxi", Color(0.98, 0.78, 0.1))
	game.street.visible = false  # sokak sahnelerinin konuşma yazıları kadraja girmesin
	var others := [["hatch", Color(0.2, 0.5, 0.85), -15.0, -City.LANE, 1.5], ["van", Color(0.9, 0.92, 0.95), -15.0, -City.LANE, 2.9]]
	var cars: Array[Vehicle] = []
	for c: Array in others:
		cars.append(_car(c[0], c[1]))
	await _wait(1.0)
	_no_traffic()
	_clear(a - Vector3(80, 0, 0), a + Vector3(200, 0, 0), 7.5)
	var sp := 17.0
	var fn := func(t: float) -> Vector3: return a + Vector3(sp * t, 0, 0.25 * sin(t * 1.5))
	var up := [false]
	_tick = func(t: float) -> void:
		_drive(taxi, fn, t)
		for i in cars.size():
			var c: Array = others[i]
			_drive(cars[i], func(q: float) -> Vector3: return a + Vector3(sp * float(c[4]) + float(c[2]) * (q - float(c[4])), 0, c[3]), t)
		game.surf.hold = 1.0
		if t > 1.75 and not up[0]:
			up[0] = true
			game.surf.mode = "top"
			game.surf._from = game.surf.at
			game.surf.at = game.surf._target()
			game.surf._leap_t = 0.0
		var p: Vector3 = fn.call(t)
		var u := _ease((t - 0.4) / 2.8)
		var hop := sin(u * PI)  # tavana sıçrarken kadraj genişler
		_look(p + Vector3(lerpf(-5.6, 5.8, u), lerpf(1.3, 1.9, u), lerpf(3.4, 3.2, u) + 2.4 * hop), p + Vector3(lerpf(-1.2, 0.0, u) - 0.5 * hop, lerpf(1.05, 1.5, u) + 0.35 * hop, 0), 56.0)
	_tick.call(-1.5)
	taxi.reset_physics_interpolation()
	w.global_position = taxi.global_transform * Vector3(0.0, 0.0, taxi.len_half() + 0.7)
	w.reset_physics_interpolation()
	game.surf.start(taxi, "back")
	await _lead_in(1.5)
	_title("GİDEN ARABAYA TUTUN", 0.15)


# ---------------------------------------------------------------- 1.16: deniz uçağı

## Uçağı oyuncuya verir; uçuş oyunun kendi fiziğidir.
func _seaplane(at: Vector3, dir: Vector3) -> Vehicle:
	var v := _stage(at, "ucak", Color(0.95, 0.72, 0.1))
	v.set_driver(game._player_look)
	await _wait(1.5)
	v.place(Transform3D(Basis.looking_at(dir), at))
	return v


## Limanın önünde sudan kalkış: köpük, burun yukarı, kameranın üstünden geçiş.
func _shot_35() -> void:
	_time(17.05)
	_fog = 0.4
	var dir := Vector3(-0.35, 0, -1).normalized()
	var right := dir.cross(Vector3.UP)
	var v: Vehicle = await _seaplane(Vector3(City.SEA_X + 330.0, PlaneRig.FLOAT, 110.0), dir)
	var r := v.air as PlaneRig
	r.launch(23.0, 1.0)
	r.aloft = false
	_tick = func(t: float) -> void:
		v.handbrake = t > 0.55
		var p := v.global_position
		var u := _ease(t / 2.7)
		var c := p + dir * lerpf(15.0, 3.0, u) + right * lerpf(6.5, 10.0, u)
		c.y = maxf(1.1, p.y * 0.8 + lerpf(-0.4, 1.8, u))  # uçakla yükselir: liman kadrajda kalır
		_look(c, p + Vector3.UP * lerpf(0.9, 0.2, u), lerpf(46.0, 62.0, u))
	await _lead_in(1.2)
	_title("DENİZDEN HAVALAN", 0.1)


## Posta uçuşu: çuval Fener Adası'ndaki halkaya süzülür; kamera uçaktan çuvala geçer.
func _shot_36() -> void:
	_time(15.6)
	_fog = 0.4
	var mail := game.air.mail
	var a: Array = AirMail.ADDRESSES[2]
	var dir := Vector3(1, 0, -0.35).normalized()
	var right := dir.cross(Vector3.UP)
	var goal: Vector3 = a[0]
	var v: Vehicle = await _seaplane(goal + Vector3.UP * 36.0 - dir * 170.0, dir)
	goal.y = mail.ground(goal)
	mail.start(0)
	mail.stops = [{"pos": goal, "ad": a[1], "pay": 300}, {"pos": goal, "ad": "", "pay": 300}]  # rota rastgele değil; çuval inince halkalar yerinde kalır
	mail._place()
	for l: Label3D in mail._marker.find_children("*", "Label3D", true, false):
		l.visible = false  # ışık sütununun içinde kalıyor
	v.place(Transform3D(Basis.looking_at(dir), goal + Vector3.UP * 42.0 - dir * 118.0))
	(v.air as PlaneRig).launch(40.0, 0.65)
	var sack: Array[Node3D] = [null]
	var seen := [goal]
	var cut := [0.0]
	_tick = func(t: float) -> void:
		var hit := AirMail.predict(mail.drop_from(v), v.linear_velocity, goal.y)
		if sack[0] == null and (hit - goal).dot(dir) > -1.0:
			mail.drop(v)
			sack[0] = mail._falling[-1].node
			cut[0] = t
			print("[fragman] cuval %.2f" % t)
		var p := v.global_position
		var c1 := p - dir * 13.0 + right * 7.0 + Vector3.UP * 6.5
		var l1 := p + dir * 8.0 - right * 0.5 - Vector3.UP * 4.0
		var u := 0.0
		if sack[0] != null:
			u = _ease((t - float(cut[0]) - 0.25) / 1.5)
			seen[0] = sack[0].global_position
		var q: Vector3 = seen[0]
		var c2 := q - dir * 11.0 + right * 5.0 + Vector3.UP * 6.0
		_look(c1.lerp(c2, u), l1.lerp(q + Vector3.UP * 0.5, u), 60.0)
	_title("ADALARA POSTA AT", 0.3)


# ---------------------------------------------------------------- Hurda Arenası

## Son ligin maçını kurar; rakipler sahne bırakana kadar bekler. Dönen: [Buldozer, ötekiler...]
func _derby(hour: float) -> Array[Vehicle]:
	_time(hour)
	_no_traffic()
	var d := game.derby
	_stage(ArenaSite.MARKER)
	await _wait(1.0)
	d.level = 3
	d.enter_now(3, 0)
	d._count = 0.05
	d._pick_t = 99.0  # nitro ve tamir ışığı kadraja düşmesin
	await _wait(0.3)
	var out: Array[Vehicle] = [null]
	for x: Dictionary in d.rivals:
		(x.ai as DerbyAI).held = true
		if x.name == "BULDOZER":
			out[0] = x.car
		else:
			out.append(x.car as Vehicle)
	_time(hour)
	return out


func _throw(v: Vehicle, at: Vector3, dir: Vector3, spd: float) -> void:
	var d := dir.normalized()
	v.place(Transform3D(Basis.looking_at(d), ArenaSite.CENTER + at + Vector3.UP * 0.45))
	v.linear_velocity = d * spd
	v.angular_velocity = Vector3.ZERO
	_actors.append(v)


func _release() -> void:
	for x: Dictionary in game.derby.rivals:
		(x.ai as DerbyAI).held = false


## Hızı korur: sürücüsüz araç vuruşa kadar yavaşlamasın.
static func _push(v: Vehicle, dir: Vector3, spd: float) -> void:
	var d := dir.normalized() * spd
	v.linear_velocity = Vector3(d.x, v.linear_velocity.y, d.z)


## Yandan vuruş: rakip yan yatar, çarpma anı ağır çekim; skor panosu bir eksilir.
func _shot_37() -> void:
	var r: Array[Vehicle] = await _derby(14.0)
	var c := ArenaSite.CENTER
	var me := game.derby.car
	var run := Vector3(1, 0, 0.03).normalized()
	_throw(me, Vector3(-20, 0, 5.4), run, 21.0)
	_throw(r[1], Vector3(2.5, 0, 6), Vector3(0.1, 0, 1), 0.5)
	_throw(r[0], Vector3(20, 0, 14), Vector3(-1, 0, -0.1), 7.0)
	_throw(r[2], Vector3(-14, 0, 15), Vector3(1, 0, 0.05), 9.0)
	_throw(r[3], Vector3(14, 0, 19), Vector3(-1, 0, 0), 6.0)
	_throw(r[4], Vector3(-3, 0, 19), Vector3(1, 0, 0.1), 6.0)
	r[1].health = 12.0
	var hit := [-1.0, 0.0]
	r[1].crashed.connect(func(o: Node, _dv: float) -> void:
		if hit[0] < 0.0 and o == me:
			hit[0] = 0.0
			print("[fragman] vurus"))
	_title("SON ARAÇ SEN KAL", 0.15)
	_tick = func(t: float) -> void:
		if hit[0] < 0.0:
			_push(me, run, 21.0)
		else:
			hit[0] += 1.0 / FPS  # gerçek süre: ağır çekimden bağımsız
			Engine.time_scale = lerpf(0.28, 1.0, smoothstep(0.9, 1.4, hit[0]))
			if hit[0] > 1.0 and hit[1] == 0.0:
				hit[1] = 1.0
				_release()
		game.derby.site().cheer(1.0)
		var u := _ease(t / 2.2)
		_look(c + Vector3(lerpf(-4.5, 5.5, u), lerpf(0.8, 1.35, u), lerpf(-1.0, -2.4, u)), c + Vector3(lerpf(-1.5, 5.2, u), 1.5, 6), lerpf(62.0, 56.0, u))


## Gece, ışıklar altında: nitroyla Buldozer'in böğrüne dalış. Kamyonun savrulması sahneye göre güçlendirilir.
func _shot_38() -> void:
	var r: Array[Vehicle] = await _derby(21.0)
	var c := ArenaSite.CENTER
	var me := game.derby.car
	var boss := r[0]
	var run := Vector3(0.04, 0, 1).normalized()
	_throw(me, Vector3(-1.0, 0, -20), run, 25.0)
	_throw(boss, Vector3(4.6, 0, 6.5), Vector3(-1, 0, 0), 6.0)
	_throw(r[1], Vector3(-15, 0, 15), Vector3(1, 0, 0.1), 8.0)
	_throw(r[2], Vector3(17, 0, 17), Vector3(-1, 0, 0), 8.0)
	_throw(r[3], Vector3(-20, 0, 4), Vector3(1, 0, 0.5), 7.0)
	_throw(r[4], Vector3(22, 0, 9), Vector3(-1, 0, 0.4), 6.0)
	var hit := [-1.0, 0.0]
	me.crashed.connect(func(o: Node, _dv: float) -> void:
		if hit[0] < 0.0 and o == boss:
			hit[0] = 0.0
			print("[fragman] vurus"))
	_title("BULDOZER'İ DEVİR", 0.15)
	_tick = func(t: float) -> void:
		if hit[0] < 0.0:
			me.nitro = 1.0
			me.nitro_on = true
			me.throttle = 1.0
			_push(me, run, 25.0)
			_push(boss, Vector3(-1, 0, 0), 6.0)
		else:
			if hit[0] == 0.0:
				boss.linear_velocity = Vector3(-3.0, 3.6, 6.5)
				boss.angular_velocity = Vector3(2.3, 0.2, 0.0)
			hit[0] += 1.0 / FPS
			me.nitro_on = false
			me.throttle = 0.0
			Engine.time_scale = lerpf(0.35, 1.0, smoothstep(0.8, 1.4, hit[0]))
			if hit[0] > 1.2 and hit[1] == 0.0:
				hit[1] = 1.0
				_release()
		game.derby.site().cheer(1.0)
		var u := _ease(t / 2.4)
		_look(c + Vector3(lerpf(8.2, 5.4, u), lerpf(0.9, 1.2, u), lerpf(-4.8, 1.4, u)), c + Vector3(-0.6, 2.2, lerpf(7.0, 9.5, u)), 56.0)


# ---------------------------------------------------------------- Derin Mavi

## Takımlı dalgıcı p'ye koyar, to'ya doğru yüzdürür (konumlar DiveSite.C'ye göre).
func _diver(p: Vector3, to: Vector3, hour: float) -> OnFoot:
	_fog = 1.0  # su altının sisi Dive'ındır
	game.apply_state({"aracta": false, "para": 9000, "saat": hour, "yaya_konum": DiveSite.C + Vector3(20, -0.9, -40),
		"deniz": {"dalis": {"takim": 1, "tanitim": true}}})
	await _wait(0.5)
	game.hud.visible = false
	_time(hour)
	var w := game.walker
	var d := game.sea.dive
	d.begin(w)
	d.calm = 9999.0
	w._dive_t = 0.8
	w.global_position = DiveSite.C + p
	w.velocity = (to - p).normalized() * 3.5
	_steer(to - p)
	w._visual.rotation.y = game.camera.yaw
	w.reset_physics_interpolation()
	Input.action_press("accelerate")
	cam.make_current()
	return w


## Dalgıcın yüzdüğü ve zıpkını doğrulttuğu yön: oyunun (çizmeyen) kamerasıdır.
func _steer(dir: Vector3) -> void:
	var d := dir.normalized()
	game.camera.yaw = atan2(-d.x, -d.z)
	game.camera._pitch = clampf(asin(d.y) / 1.2 - 0.22, -1.1, 1.0)


## Batığa dalış: arkadan süzülür, yana geçince gemi ve balıklar açılır.
func _shot_39() -> void:
	var from := Vector3(0, -11.0, -33)
	var to := Vector3(4.5, -16.2, 0)
	var w: OnFoot = await _diver(from, to, 12.0)
	var dir := (to - from).normalized()
	var right := dir.cross(Vector3.UP).normalized()
	_tick = func(t: float) -> void:
		_steer(to - from)
		var u := _ease(t / 4.8)
		var c := w.global_position + Vector3.UP * 0.9
		_look(c - dir * lerpf(4.4, 1.2, u) + right * lerpf(0.6, 4.0, u) + Vector3.UP * lerpf(1.3, 0.9, u),
			c + dir * lerpf(4.0, 2.6, u) - right * lerpf(0.2, 1.8, u) - Vector3.UP * lerpf(0.8, 0.9, u), lerpf(58.0, 66.0, u))
	await _lead_in(1.0)
	_title("DERİN MAVİ'YE DAL", 0.3)


## Köpekbalığı üstüne gelir; zıpkın ağır çekimde değer, hayvan döner kaçar.
func _shot_40() -> void:
	var w: OnFoot = await _diver(Vector3(-22, -11.5, -14), Vector3(-14, -12.0, 4), 12.0)
	Input.action_release("accelerate")
	var d := game.sea.dive
	var s := d.sharks[0]
	var go := Vector3(8, -0.5, 18).normalized()
	var side := go.cross(Vector3.UP).normalized()
	d.sharks[1].position = w.global_position + go * 27.0 - side * 9.0 + Vector3.UP * 3.0
	s.position = w.global_position + go * 14.5 + side * 2.2 + Vector3.UP * 2.4
	s.vel = -go * 8.0
	s.state = Shark.SALDIR
	s._left = 9.0
	d.hunter = s
	var shot_at := [-1.0, -1.0]
	_title("DİPTE YALNIZ DEĞİLSİN", 0.15)
	_tick = func(t: float) -> void:
		var me := w.global_position + Vector3.UP * 0.9
		if shot_at[1] < 0.0:
			_steer(s.global_position - me)
		if shot_at[0] < 0.0 and s.global_position.distance_to(me) < 5.4:
			shot_at[0] = t
			var gun: Vector3 = d._gun.global_position
			d.fire_at(gun, s.global_position + s.vel * (gun.distance_to(s.global_position) / Dive.BOLT_SPEED))
			print("[fragman] vurus atis %.2f" % t)
		if shot_at[1] < 0.0 and s.state == Shark.KAC:
			shot_at[1] = 0.0
			print("[fragman] vurus degdi %.2f" % t)
		if shot_at[0] >= 0.0:
			if shot_at[1] >= 0.0:
				shot_at[1] += 1.0 / FPS  # gerçek süre: ağır çekimden bağımsız
			Engine.time_scale = lerpf(0.4, 1.0, smoothstep(0.5, 1.1, shot_at[1]))
		var u := _ease(t / 2.4)
		var back := _ease((shot_at[1] - 0.1) / 1.6)  # vurunca kamera açılır, kaçanı izler
		var c := me + go * lerpf(0.4, 1.8, u) - side * lerpf(4.2, 5.0, u) - Vector3.UP * lerpf(0.5, 0.2, u)
		var at := me + go * lerpf(4.0, 2.6, u) + side * 1.0 + Vector3.UP * lerpf(1.0, 0.6, u)
		_look(c - side * 2.6 * back - go * 1.2 * back, at.lerp(s.global_position, back * 0.3), lerpf(58.0, 62.0, u))


# ---------------------------------------------------------------- Karçam Kayak Merkezi

## Takımlı kayakçıyı pistin t oranına koyar; iniş oyunun kendi fiziğidir.
func _skier(t: float, side: float, speed: float, kind: int, hour: float) -> OnFoot:
	var ski := game.poyraz.ski
	game.apply_state({"aracta": false, "para": 9000, "saat": hour, "yaya_konum": SkiSite.at(t, side) + Vector3.UP * 0.1,
		"poyraz": {"kayak": {"takim": [true, true], "tanitim": true}}})
	await _wait(0.6)
	game.hud.visible = false
	_time(hour)
	for m: WorldMarker in ski.marks:
		m.visible = false
	ski.put_on(kind)
	var w := game.walker
	var d := SkiSite.down_dir(w.global_position.z)
	w.ski_face(atan2(-d.x, -d.z))
	w.velocity = d * speed
	cam.make_current()
	return w


## Kamera inişe göre konur (x sağ, y yukarı, z ileri) ve kara gömülmez.
func _ski_look(w: OnFoot, from: Vector3, at: Vector3, fov: float) -> void:
	var f := SkiSite.down_dir(w.global_position.z)
	var side := f.cross(Vector3.UP)
	var o := w.global_position + Vector3.UP
	var c := o + side * from.x + Vector3.UP * from.y + f * from.z
	c.y = maxf(c.y, Lands.hill_y(c.x, c.z) + 0.5)
	_look(c, o + side * at.x + Vector3.UP * at.y + f * at.z, fov)


## Rampadan atlayış: havada döner ve tutar, aşağıda kasaba açılır.
func _shot_41() -> void:
	_fog = 0.5
	var w: OnFoot = await _skier(0.6, 0.0, 0.0, 1, 11.0)
	var xf := SkiSite.kicker_xf(4)
	var foot := xf * Vector3(0, 0, 24.0)
	w.global_position = Vector3(foot.x, Lands.hill_y(foot.x, foot.z) + 0.03, foot.z)
	w.velocity = -xf.basis.z * 19.0
	w._ski_n = xf.basis.y
	w.ski_face(atan2(xf.basis.z.x, xf.basis.z.z))
	w.reset_physics_interpolation()
	var air := [-1.0]
	_tick = func(t: float) -> void:
		if w.ski_air and air[0] < 0.0:
			air[0] = t
			print("[fragman] ucus %.2f" % t)
		var a: float = t - air[0] if air[0] >= 0.0 else -1.0
		w.auto_input = Vector2(1.0, 0.0) if w.ski_air and w._ski_air_t < 0.75 else Vector2.ZERO
		w.ski_auto = {"grab": w.ski_air}
		Engine.time_scale = lerpf(1.0, 0.55, smoothstep(0.1, 0.3, a) - smoothstep(1.3, 1.6, a))
		var u := _ease((a + 0.4) / 1.6) if air[0] >= 0.0 else _ease(0.0)
		_ski_look(w, Vector3(lerpf(1.6, 3.0, u), lerpf(0.5, -0.9, u), lerpf(-5.2, -3.4, u)), Vector3(lerpf(-0.4, -0.8, u), lerpf(0.1, 0.5, u), 6.0), lerpf(58.0, 68.0, u))
	_title("KARÇAM'DA UÇ", 0.3)


## Çığ: kayakçı kameraya doğru kaçar, kar duvarı arkasından yetişir.
func _shot_42() -> void:
	_fog = 0.6
	var ski := game.poyraz.ski
	var w: OnFoot = await _skier(0.34, 0.0, 19.0, 0, 11.0)
	ski.mode = "cig"
	ski.slide.start()
	ski.slide.front = SkiSite.TOP_Z - w.global_position.z - 24.0
	ski.slide.speed = 19.0
	_tick = func(t: float) -> void:
		var side := 2.4 * sin(t * 2.2)  # kapı direklerine değmesin
		var to := SkiSite.at(SkiSite.t_of(w.global_position.z - 16.0), side) - w.global_position
		var err := wrapf(atan2(-to.x, -to.z) - w.ski_heading(), -PI, PI)
		w.auto_input = Vector2(clampf(-err * 3.2, -1.0, 1.0), -0.5)
		var u := _ease(t / 3.4)
		ski.slide.front = SkiSite.TOP_Z - w.global_position.z - lerpf(24.0, 7.5, clampf(t / 3.6, 0.0, 1.0))  # adım adım yetişir
		_ski_look(w, Vector3(lerpf(2.0, 1.0, u), lerpf(0.7, -0.1, u), lerpf(6.6, 4.4, u)), Vector3(-0.6, lerpf(1.7, 1.5, u), -6.0), lerpf(56.0, 66.0, u))
	await _lead_in(0.8)
	_title("ÇIĞ GELİYOR", 0.2)


# ---------------------------------------------------------------- mağaralar

## Arabayla Buz Mağarası'na: karlı yarmadan kemere, oradan büyük odaya tek çekim.
func _shot_43() -> void:
	_time(11.0)
	_fog = 0.5
	var m := CaveSite.mouth(1)
	var d := CaveSite.dir(1)
	var path := Curve3D.new()
	for k in 14:
		var p := m - d * (54.0 - k * 4.0)
		path.add_point(Vector3(p.x, Lands.hill_y(p.x, p.z), p.z))
	for i in range(1, 40, 3):
		path.add_point(CaveSite.data[1].yol[i][0])
	for i in range(1, path.point_count - 1):
		var tan := (path.get_point_position(i + 1) - path.get_point_position(i - 1)) / 6.0
		path.set_point_in(i, -tan)
		path.set_point_out(i, tan)
	var car := _stage(m - d * 30.0)
	await _wait(2.0)
	_script(car)
	var fn := func(t: float) -> Vector3: return path.sample_baked(20.0 + 15.5 * t, true)
	_tick = func(t: float) -> void:
		_drive(car, fn, t)
		var u := _ease(t / 3.0)
		var back: Vector3 = path.sample_baked(20.0 + 15.5 * t - lerpf(10.5, 7.6, u), true)
		var ahead: Vector3 = path.sample_baked(20.0 + 15.5 * t + 7.0, true)
		_look(back + d.cross(Vector3.UP) * lerpf(1.6, 0.2, u) + Vector3.UP * lerpf(3.0, 2.1, u), ahead + Vector3.UP * lerpf(1.6, 1.4, u), lerpf(52.0, 66.0, u))
	await _lead_in(0.6)
	_title("DAĞLARIN İÇİNE GİR", 0.3)


## Yarasalar: dar tünelde ağza koşan oyuncuya yetişir, üstünden ve kameranın yanından geçerler.
func _shot_44() -> void:
	_time(11.0)
	var c := game.poyraz.caves
	var line: Array = CaveSite.data[0].yol
	var from := 24
	game.poyraz.snow.layers = 0  # ağza yakın yerde kar taneleri görünmesin
	game.apply_state({"aracta": false, "saat": 11.0, "yaya_konum": (line[from][0] as Vector3) + Vector3.UP * 0.2})
	await _wait(0.4)
	game.hud.visible = false
	game.arsenal.select(-1)
	var w := game.walker
	var along := func(p: Vector3, ahead: float) -> Vector3:  # merkez çizgisinde ağza doğru ahead metre
		var u := CaveSite.local(0, p.x, p.z).x - ahead
		for i in range(1, line.size()):
			var a := CaveSite.local(0, line[i - 1][0].x, line[i - 1][0].z).x
			var b := CaveSite.local(0, line[i][0].x, line[i][0].z).x
			if b >= u:
				return (line[i - 1][0] as Vector3).lerp(line[i][0], clampf((u - a) / maxf(b - a, 0.01), 0.0, 1.0))
		return line[-1][0]
	var turn := func() -> void:
		var to: Vector3 = along.call(w.global_position, 5.0) - w.global_position
		game.camera.yaw = atan2(-to.x, -to.z)
	turn.call()
	w._visual.rotation.y = game.camera.yaw
	cam.make_current()
	_look(line[from - 4][0] + Vector3.UP * 1.6, w.global_position + Vector3.UP * 1.6, 66.0)
	await _wait(1.0)
	c._roost(0)
	c.scare(0)
	await _wait(2.6)  # sürü yoldadır: koşu başlayınca yetişir
	Input.action_press("sprint")
	_tick = func(t: float) -> void:
		turn.call()
		w.auto_input = Vector2(0, -1)
		var u := _ease(t / 3.4)
		var p := w.global_position
		var front: Vector3 = along.call(p, lerpf(4.2, 3.4, u))
		var back: Vector3 = along.call(p, -6.0)
		var side := (back - front).cross(Vector3.UP).normalized()
		_look(front + side * lerpf(0.9, -0.5, u) + Vector3.UP * lerpf(1.0, 0.7, u), back + Vector3.UP * 2.7, lerpf(70.0, 78.0, u))
	_title("YARASALARI UYANDIRDIN", 0.15)


# ---------------------------------------------------------------- Fırtına Avcısı

## Sağanakta Poyraz Yolu'nda, at noktasında duran tam güçte bir hortum.
func _twister(level: int, at: Vector3) -> Storm:
	_time(12.5)
	game.weather.set_state("saganak", true, 99.0)
	var s := game.poyraz.storm
	s.wild = false
	s._layer.visible = false
	s.funnel.start("yol", level, 90.0)
	s.funnel.pinned = at
	s.funnel.strength = 1.0
	return s


## Hortumun rüzgârına bırakılan boş araç (yolunu fizik belirler).
func _loose(vtype: String, color: Color, p: Vector3, dir := Vector3.RIGHT) -> Vehicle:
	var v := Vehicle.new()
	v.configure(vtype)
	v.body_color = color
	v.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), p + Vector3.UP * 0.8)
	game.add_child(v)
	v.reset_physics_interpolation()
	return v


## Ölçüm takımlı kamyonet hortuma doğru sürer; karşıdan gelenler kaçar.
func _shot_45() -> void:
	var z := Tornado.ROAD_Z
	var car := _stage(Vector3(2800, 0, z + 3.4), "pickup")
	await _wait(1.5)
	_no_traffic()
	var s := _twister(5, Vector3(2925, 0, z - 5.0))
	s._equip(car)
	_script(car)
	_clear(Vector3(2740, 0, z), Vector3(2960, 0, z), 14.0)
	var away: Array[Vehicle] = [_car("taxi", Color(0.95, 0.72, 0.1)), _car("hatch", Color(0.2, 0.42, 0.7))]
	var fn := func(t: float) -> Vector3: return Vector3(2790.0 + 21.0 * t, 0, z + 3.4 + 0.5 * sin(t * 1.6))
	_tick = func(t: float) -> void:
		_drive(car, fn, t)
		for i in 2:
			_drive(away[i], func(q: float) -> Vector3: return Vector3(2856.0 + 26.0 * i - 27.0 * q, 0, z - 3.6 + 0.7 * sin(q * 2.0 + i)), t)
		var u := _ease(t / 3.2)
		var o: Vector3 = fn.call(t)
		_look(o + Vector3(lerpf(-3.0, -9.0, u), lerpf(1.1, 2.3, u), lerpf(4.4, 2.6, u)), o + Vector3(lerpf(4.0, 14.0, u), lerpf(1.4, 7.5, u), lerpf(-1.0, -2.0, u)), lerpf(60.0, 72.0, u))
	await _lead_in(0.6)
	_title("HORTUMU KOVALA", 0.2)


## Merkeze giren araba havalanıp savrulur (oyunun kendi rüzgârı); kamera dış yanından onunla döner, ağır çekim.
func _shot_46() -> void:
	var z := Tornado.ROAD_Z
	var car := _stage(Vector3(2860, 0, z + 3.4), "sport")
	await _wait(1.5)
	_no_traffic()
	_clear(Vector3(2800, 0, z), Vector3(2960, 0, z), 14.0)
	var eye := Vector3(2905, 0, z)
	_twister(4, eye)
	car.freeze = true
	await _wait(1.0)
	car.freeze = false
	car.place(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), Vector3(2873, 0.7, z + 3.4)))
	_loose("taxi", Color(0.95, 0.72, 0.1), Vector3(2897, 0, z + 6.0))
	_loose("pickup", Color(0.16, 0.32, 0.6), Vector3(2901, 0, z - 6.0))
	var up := [-1.0]
	var out := [Vector3(-1, 0, 0.1).normalized()]
	var mid := [car.global_position]
	_tick = func(t: float) -> void:
		var p := car.global_position
		if p.x < 2891.0 and up[0] < 0.0:
			car.linear_velocity = Vector3(27.0, car.linear_velocity.y, 0.0)
		if p.y > 2.5 and up[0] < 0.0:
			up[0] = t
			print("[fragman] havada %.2f" % t)
		var a: float = t - up[0] if up[0] >= 0.0 else -1.0
		Engine.time_scale = lerpf(1.0, 0.55, smoothstep(0.0, 0.25, a))
		var d := (p - eye) * Vector3(1, 0, 1)
		if d.length() > 1.0:
			out[0] = (out[0] as Vector3).slerp(d.normalized(), 0.12).normalized()
		mid[0] = (mid[0] as Vector3).lerp(p, 0.35)
		var u := smoothstep(0.0, 0.8, a)
		var c: Vector3 = mid[0] + out[0] * lerpf(7.5, 9.5, u) + Vector3.UP * lerpf(1.4, -0.6, u)
		c.y = maxf(c.y, 1.3)
		_look(c, (mid[0] as Vector3) - out[0] * 6.0 + Vector3.UP * lerpf(1.8, 1.4, u), lerpf(64.0, 72.0, u))
	_title("GÖĞE SAVRUL", 0.9)


# ---------------------------------------------------------------- Ağır Yük

## Çekiciyi yolun başına koyar, arkasına dorse bağlar. Çekici çizilmiş yolda yürür, dorseyi oyunun fiziği savurur.
func _haul(kind: String, truck: Vehicle, fn: Callable, lead: float) -> Dorse:
	_script(truck)
	_drive(truck, fn, -lead)
	truck.reset_physics_interpolation()
	for i in 4:  # ışınlanma hızı sönsün: yoksa pim dorseyi fırlatır
		await get_tree().physics_frame
	var d := Dorse.create(kind)
	d.rotation.y = truck.global_rotation.y
	d.position = truck.global_position + truck.global_basis.z * 6.0
	game.add_child(d)
	d.hitch(truck)
	d.linear_velocity = truck.velocity_now()
	return d


## Akşam, değerli yük: ateş eden kamyoneti dorse yandan süpürür; vuruş ağır çekim.
func _shot_47() -> void:
	_time(17.8)
	var x := 8.0 * City.BLOCK
	var truck := _stage(Vector3(x, 0, 830), "tir")
	await _wait(2.0)
	_no_traffic()
	_clear(Vector3(x, 0, 860), Vector3(x, 0, 640), 9.0)
	var spd := 22.0
	var hit := [-1.0, 0.0, 0.0]
	var fn := func(t: float) -> Vector3:
		return Vector3(x - 1.8 + 3.4 * smoothstep(0.75, 1.65, t) - 2.4 * smoothstep(1.9, 3.1, t), 0, 790.0 - spd * t)
	var d := await _haul("kasa", truck, fn, 1.2)
	var foe := _loose("pickup", Color(0.07, 0.07, 0.08), Vector3(x + 4.0, 0, 790.0 + spd * 1.2 + 9.0), Vector3.FORWARD)
	var tail := _car("sedan", Color(0.08, 0.08, 0.1))
	_title("YOL KESENLERİ SAVUR", 0.15)
	_tick = func(t: float) -> void:
		_drive(truck, fn, t)
		var zt := 790.0 - spd * t
		_drive(tail, func(q: float) -> Vector3: return Vector3(x - 1.4 + 0.8 * sin(q * 1.7), 0, 790.0 - spd * q + 25.0 - 1.4 * q), t)
		if hit[0] < 0.0:
			var want := Vector3(x + 3.9, 0, zt + lerpf(9.0, 5.2, _ease((t + 0.4) / 1.4)))
			foe.linear_velocity = Vector3((want.x - foe.global_position.x) * 5.0, foe.linear_velocity.y, -spd + clampf((want.z - foe.global_position.z) * 5.0, -9.0, 9.0))
			foe.angular_velocity = Vector3.ZERO
			if t > hit[2] and t > 0.15:  # yolcu dorseye ateş eder
				hit[2] = t + 0.13
				var m := foe.global_transform * Vector3(-0.95, 0.75, -0.3)
				Combat.muzzle_flash(game, m)
				Combat.tracer(game, m, d.global_transform * Vector3(1.2, 1.6 + 0.8 * sin(t * 31.0), -2.0))
			var l := d.global_transform.affine_inverse() * foe.global_position
			if t > 1.0 and absf(l.x) < 2.45 and absf(l.z) < 6.0:
				hit[0] = 0.0
				print("[fragman] vurus %.2f" % t)
				foe.linear_velocity = Vector3(6.5, 5.2, -spd * 0.8)
				foe.angular_velocity = Vector3(-0.6, 1.2, -5.2)
				Combat.puff(game, foe.global_position + Vector3(-1.0, 0.4, 0), Color(1.0, 0.8, 0.5), 0.5, 0.14)
				Sfx.play("crash", foe.global_position, 4.0, 0.9, 20.0)
		else:
			hit[0] += 1.0 / FPS
			Engine.time_scale = lerpf(0.38, 1.0, smoothstep(0.7, 1.2, hit[0]))
			if hit[0] > 1.0 and hit[1] == 0.0:
				hit[1] = 1.0
				foe.take_damage(500.0)
		var u := _ease(t / 2.2)
		_look(Vector3(x + lerpf(4.4, 6.4, u), lerpf(1.0, 1.6, u), zt - lerpf(8.0, 5.6, u)), Vector3(x + lerpf(0.4, 1.9, u), 1.5, zt + 5.0), lerpf(58.0, 64.0, u))
	await _lead_in(1.2)


## Akaryakıt tankeri viraja hızlı girer: yatar, kopar, patlar; çekici alevin önünden kaçar.
func _shot_48() -> void:
	_time(17.2)
	var n := game.city.node_pos(Vector2i(9, 7))
	var truck := _stage(n + Vector3(-70, 0, 3.4), "tir")
	await _wait(2.5)
	_no_traffic()
	_clear(n - Vector3(110, 0, 0), n + Vector3(60, 0, 0), 9.0)
	_clear(n - Vector3(0, 0, 90), n + Vector3(0, 0, 60), 9.0)
	var r := 14.0
	var c := n + Vector3(-r + 3.6, 0, -r + 3.6)
	var sp := 16.5
	var t0 := 0.35
	var fn := func(t: float) -> Vector3:
		var s := (t - t0) * sp
		var arc := r * PI * 0.5
		if s < 0.0:
			return c + Vector3(s, 0, r)
		if s < arc:
			return c + Vector3(sin(s / r), 0, cos(s / r)) * r
		return c + Vector3(r, 0, -(s - arc))
	var d := await _haul("tanker", truck, fn, 1.4)
	d.slosh = 2.4
	var st := [-1.0, 0.0]
	_title("YÜKÜ DEVİRMEDEN YETİŞTİR", 0.15)
	_tick = func(t: float) -> void:
		_drive(truck, fn, t)
		if st[0] < 0.0:
			if t > t0 + 0.15 and d.global_basis.y.y > 0.3:  # sahne zamanında yatsın
				d.apply_torque(-d.global_basis.z * 120000.0)
			if d.global_basis.y.y < 0.45:
				st[0] = 0.0
				print("[fragman] devrildi %.2f" % t)
				d.release(false)
				Sfx.play("crash", d.global_position, 5.0, 0.7, 30.0)
		else:
			st[0] += 1.0 / FPS
			var a: float = st[0]
			Engine.time_scale = lerpf(1.0, 0.45, smoothstep(0.0, 0.25, a))
			if a < 0.75:
				Combat.impact(game, d.global_transform * Vector3(1.3, 0.9, 3.0 - a * 8.0), "metal")
			elif st[1] == 0.0:
				st[1] = 1.0
				d.visible = false
				for q: float in [-3.5, 0.0, 3.5]:
					var o := d.global_transform * Vector3(0, 1.2, q)
					Combat.fireball(game, o)
					Combat.fireball(game, o + Vector3(0, 2.2, 0))
				Sfx.play("explosion", d.global_position, 8.0, 0.8, 30.0)
		var u := _ease(t / 3.0)
		var p := truck.global_position.lerp(d.global_position, _ease((t - 0.5) / 0.7) * 0.75)
		_look(n + Vector3(lerpf(15.0, 19.0, u), lerpf(1.2, 2.0, u), lerpf(-1.5, -3.5, u)), Vector3(p.x, 2.1, p.z), lerpf(46.0, 62.0, u))
	await _lead_in(1.4)


# ---------------------------------------------------------------- Firar

## Oyuncuyu mahkûm olarak adaya koyar: at noktasında, yaw yönüne dönük.
func _jail(hour: float, at: Vector3, yaw: float) -> OnFoot:
	if game.in_car():
		game._exit_car(true)
	await _wait(0.4)
	var pr := game.prison
	_time(hour)
	pr.arrest(3)
	await _wait(0.4)
	pr.picked = true
	game.hud.visible = false
	var w := game.walker
	w.global_position = at + Vector3.UP * 0.08
	w.velocity = Vector3.ZERO
	w.reset_physics_interpolation()
	game.camera.yaw = yaw
	w._visual.rotation.y = yaw
	cam.make_current()
	return w


## Akşamüstü bahçede üç gardiyan peşinde; kamera önlerinden geri çekilir.
func _shot_49() -> void:
	var w := await _jail(16.5, PrisonSite.spot(Vector2i(4, 21)), -PI * 0.5)
	var pr := game.prison
	pr.start_chase("")
	for g in 3:
		pr.guards[g].global_position = PrisonSite.spot(Vector2i(2, 20 + g)) + Vector3(0.7 * absf(g - 1.0), 0.1, 0)
		pr.guards[g].reset_physics_interpolation()
	w.auto_input = Vector2(0, -1)
	Input.action_press("sprint")
	_title("CEZAEVİNDEN KAÇ", 0.15)
	_tick = func(t: float) -> void:
		var u := _ease(t / 3.4)
		var p := w.global_position
		for g in 3:  # gardiyanlar ensesinde kalsın
			var gp := pr.guards[g].global_position
			gp.x = maxf(gp.x, p.x - lerpf(3.4, 2.2, u) - 0.8 * absf(g - 1.0) - 0.3 * g)
			pr.guards[g].global_position = gp
		_look(p + Vector3(lerpf(3.2, 3.6, u), lerpf(0.9, 1.5, u), lerpf(2.3, 1.7, u)), p + Vector3(-1.8, lerpf(1.25, 1.0, u), 0.0), lerpf(56.0, 62.0, u))
	await _wait(0.35)


## Gece: ipe tırmanır, surun üstünden denize doğru aşar; kamera onunla yükselir, önünde deniz açılır.
func _shot_50() -> void:
	var w := await _jail(22.6, PrisonSite.spot(Vector2i(20, 24)), PI)
	var pr := game.prison
	for g in pr.guards:
		g.set_physics_process(false)
		g.sees_target = false
	pr.items.ip = true
	var blind := func() -> void:  # projektör görmesin: kovalamacada ip atılmaz
		pr.beam_sus = 0.0
	get_tree().physics_frame.connect(blind)
	for i in Sea.MOORINGS.size():
		if Sea.MOORINGS[i][1] in PrisonSite.BERTHS:
			game.sea.spawn(i)
	await _wait(1.0)
	Input.action_press("talk")
	await _wait(0.05)
	Input.action_release("talk")
	_title("GECE SURDAN AŞ", 0.15)
	_tick = func(t: float) -> void:
		var p := w.global_position
		var u := _ease(t / 2.1)
		var o := _ease((t - 2.0) / 1.6)
		p.y = maxf(p.y, PrisonSite.TOP + PrisonSite.WALL_H - 1.0 if t > 2.6 else 0.0)
		var foot := PrisonSite.spot(Vector2i(20, 24))
		# aşağıdan başlar, surun üstüne çıkar, orada bekler: karakter denize doğru uzaklaşır
		var from := foot + Vector3(lerpf(-2.3, -2.0, u), lerpf(0.9, PrisonSite.WALL_H + 1.9, u), lerpf(-1.5, -1.9, u) + 1.4 * o)
		_look(from, p + Vector3(0, lerpf(1.5, 0.9, u), lerpf(0.2, 1.0, o)), lerpf(62.0, 58.0, u))
	await _wait(0.4)


# ---------------------------------------------------------------- Halı Saha

## Gece maçı başlatır ve oyun akana kadar bekler. Çevrenin çizimi ve top saha kenarından girince açılır.
func _pitch(rival: int) -> FootballMatch:
	await _on_foot(FootballSite.MARKER)
	_time(21.0)
	game.arsenal.current = -1
	await _wait(0.5)
	var f := game.football
	f.enter_now(rival)
	f.match_.rng.seed = 77 + rival
	for i in 900:
		if f.state == "oyun":
			break
		await get_tree().physics_frame
	game.hud.visible = false
	cam.make_current()
	return f.match_


## Kayan savunmacının üstünden şut: ağır çekim, kamera topla kaleye döner, sonra gole sevinen oyuncuya.
func _shot_51() -> void:
	var m := await _pitch(3)
	var f := game.football
	f.force = {"fire": false, "pass": false, "move": false}
	var foes := m.mates(1)
	m.put(foes[0], m.at(0, 5.0, 2.0), m.at(0, 9.0, 0.4))
	m.put(foes[1], m.at(0, 9.9, 2.9), m.at(0, 11.6, 0.4))
	m.put(foes[2], m.at(0, 12.5, 6.5), m.at(0, 9.0, 0.4))
	for q in foes:   # şutun önünü ve kamerayı kapatmasınlar
		q.stun = 1000.0
	m.put(m.keeper(1), m.at(0, 18.8, 0.2), m.at(0, 0, 0))
	var k := 0
	for q in m.mates(0):
		if not q.user:
			m.put(q, m.at(0, [11.0, 7.5, 5.0][k], [-6.0, 5.6, -3.0][k]), m.at(0, 19, 0))
			k += 1
	m.user.lock = 0.0
	m.user.stun = 0.0
	m.put(m.user, m.at(0, 8.0, 0.4), m.at(0, 19, 0))
	m.ball.place(m.at(0, 8.5, 0.4) + Vector3.UP * FootballBall.R)
	m.take(m.user)
	game.camera.yaw = -m.dir(0) * PI * 0.5 + 0.12
	game.walker.auto_input = Vector2(0, -1)
	var st := [-1.0, m.at(0, 9.0, 0.4) + Vector3.UP, -1.0]
	_title("HALI SAHADA GOLÜ AT", 0.15)
	_tick = func(t: float) -> void:
		f.force["fire"] = t > 0.22 and t < 0.6
		var me := m.user.pos()
		var b := m.ball.global_position
		if st[0] < 0.0 and t >= 0.6:
			st[0] = 0.0
			foes[1].stun = 0.0
			m.start_slide(foes[1], m.at(0, 11.4, 0.4) - foes[1].pos())
		var a: float = st[0]
		var want := me + Vector3.UP
		if a >= 0.0:
			st[0] += 1.0 / FPS
			m.keeper(1).late = 0.32   # köşeye yetişemesin
			if f.state == "gol" and st[2] < 0.0:
				st[2] = 0.0
				print("[fragman] gol %.2f" % t)
			var g: float = st[2]
			Engine.time_scale = lerpf(1.0, 0.3, smoothstep(0.0, 0.05, a)) if a < 0.22 else lerpf(0.3, 0.75, smoothstep(0.22, 0.4, a))
			want = me.lerp(b, smoothstep(0.05, 0.3, a) * 0.9) + Vector3.UP * 0.8
			if g >= 0.0:
				st[2] += 1.0 / FPS
				Engine.time_scale = 1.0
				want = b.lerp(me + Vector3.UP * 1.2, smoothstep(0.35, 0.8, g))
		st[1] = (st[1] as Vector3).lerp(want, 0.3 if a >= 0.0 else 0.15)
		_look(m.at(0, 14.8, -3.8) + Vector3.UP * 0.85, st[1], 48.0)
	await _wait(0.1)


## Kupa töreni: takım yan yana, kupa oyuncunun başının üstünde; kamera önlerinden geçer.
func _shot_52() -> void:
	var m := await _pitch(5)
	var f := game.football
	f.level = 5
	f.half = 2
	m.score = [3, 1]
	m.drop()
	f.clock = Football.HALF + 6.0
	for i in 300:
		if f.state == "son":
			break
		await get_tree().physics_frame
	var w := game.walker
	await _wait(1.0)
	var fwd := -w._visual.global_basis.z * Vector3(1, 0, 1)
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP)
	_title("MAHALLE KUPASI'NI KALDIR", 0.15)
	_tick = func(t: float) -> void:
		game.hud.visible = false
		var u := _ease(t / 3.4)
		var p := w.global_position
		_look(p + fwd * lerpf(3.4, 5.2, u) + side * lerpf(-2.4, 1.8, u) + Vector3.UP * lerpf(0.7, 1.5, u), p + Vector3.UP * lerpf(1.75, 1.45, u), lerpf(52.0, 60.0, u))


# ---------------------------------------------------------------- Lunapark

## Oyuncuyu oyuncağa bindirir. Oyuncaklar her karede yürür, fizik aradeğerlemesi yoktur: kamera da öyle olmalı.
func _park(key: String, hour: float) -> LunaparkSite:
	await _on_foot(LunaparkSite.ORIGIN + Vector3(0, 0.1, -9.0))
	_time(hour)
	game.arsenal.current = -1
	await _wait(0.6)
	game.lunapark.enter_now(key)
	game.lunapark.force = {"eller": true}
	game.hud.visible = false
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.make_current()
	return game.city.lunapark


## Treni rayın s metresine, orada olması gereken hızla koyar.
func _train(tr: CoasterRide, s: float) -> void:
	tr.depart()
	tr.s = s
	tr.v = CoasterTrack.speed[int(s / CoasterTrack.ds)]
	for m in tr.riders + [tr.me]:
		m.cheer = 1.0


## Tepeden ilk düşüş: kamera ön vagonun önünde, treni karşısına alıp onunla birlikte iner.
func _shot_53() -> void:
	var site := await _park("tren", 16.4)
	var tr := site.coaster
	_title("LUNAPARK'TA HIZ TRENİNE BİN", 0.15)
	var st := [false]
	_tick = func(t: float) -> void:
		if not st[0]:
			st[0] = true
			_train(tr, CoasterTrack.top_s + 9.0)
		var u := _ease(t / 3.4)
		var x := tr.cars[0].global_transform
		var from := x * Vector3(lerpf(2.6, 2.1, u), lerpf(1.3, 2.4, u), lerpf(5.2, 6.4, u))
		_look(from, x * Vector3(0, 0.75, -1.4), lerpf(50.0, 64.0, u))


## Takla: kamera halkanın önünde yerde, gözü trende.
func _shot_54() -> void:
	var site := await _park("tren", 17.2)
	var tr := site.coaster
	_title("BAŞ AŞAĞI DÖN", 0.15)
	var o := LunaparkSite.ORIGIN
	var st := [false, Vector3.ZERO]
	_tick = func(t: float) -> void:
		if not st[0]:
			st[0] = true
			_train(tr, CoasterTrack.loop_s.x - 14.0)
			st[1] = tr.cars[1].global_position
		st[1] = (st[1] as Vector3).lerp(tr.cars[1].global_position, 0.25)
		var u := _ease(t / 3.4)
		var mid := o + Vector3(-3.5, 11.0, -72.0)
		_look(o + Vector3(lerpf(-13.0, -8.0, u), 3.2, -57.0), mid.lerp(st[1], 0.7), lerpf(58.0, 52.0, u))


## Çarpışan arabalar: oyuncu sarı arabaya yandan bindirir; vuruş anı ağır çekim.
func _shot_55() -> void:
	var site := await _park("pist", 20.2)
	var rk := site.rink
	for i in 600:
		if rk.state == "oyun":
			break
		await get_tree().physics_frame
	_title("ÇARPIŞAN ARABALARDA KAPIŞ", 0.15)
	var put := func(k: int, p: Vector2, to: Vector2, v: float) -> void:
		var c := rk.cars[k]
		var d := (to - p).normalized()
		c.p = p
		c.yaw = atan2(d.x, d.y)
		c.v = d * v
		c.spin = 0.0
	var hit := Vector2(2.4, 3.4)
	var st := [false, 0.0, Vector2.ZERO]
	_tick = func(t: float) -> void:
		if not st[0]:
			st[0] = true
			put.call(1, Vector2(-10.0, 3.4), Vector2(2, 4.4), 3.0)
			put.call(2, Vector2(-7.0, 6.6), Vector2(2, 6.4), 2.0)
			put.call(3, Vector2(-9.5, 1.0), Vector2(0, 5), 2.0)
			put.call(5, Vector2(-10.0, -4.0), Vector2(-3, 4), 1.5)
			put.call(6, Vector2(-10.6, -6.6), Vector2(-4, 0), 1.5)
			st[2] = hit
		if st[1] == 0.0:   # vuruşa kadar ikisi de çizilmiş yolda
			var a := 1.15 - t
			put.call(0, hit + Vector2(-4.9 * a - 1.0, 0.0), hit + Vector2(9, 0), 5.2)
			put.call(4, hit + Vector2(0.75, 2.8 * a), hit + Vector2(0.75, -20.0), 2.8)
			if a <= 0.02:
				st[1] = 0.001
				rk.drive = Vector2(0.25, 1.0)
				rk.cars[4].back = 1.7   # geri çekilsin: oyuncunun önünü kapatmasın
		else:
			st[1] += 1.0 / FPS
			Engine.time_scale = 0.3 if st[1] < 0.45 else lerpf(0.3, 1.0, smoothstep(0.45, 0.7, st[1]))
		var c0 := rk.cars[0].p.lerp(rk.cars[4].p, 0.4 if st[1] < 0.6 else 0.12)
		st[2] = (st[2] as Vector2).lerp(c0, 0.06)
		var u := _ease(t / 3.4)
		var g := rk.global_transform
		var m: Vector2 = st[2]
		_look(g * Vector3(lerpf(5.8, 5.0, u), lerpf(1.0, 1.7, u), lerpf(-0.6, -2.0, u)), g * Vector3(m.x, 0.8, m.y), lerpf(54.0, 58.0, u))


## Serbest düşüş: halka tepede bekler, bırakılır; kamera üstünden bakarak peşinden düşer, altta park.
func _shot_56() -> void:
	var site := await _park("kule", 15.6)
	var tw := site.tower
	tw.wide = true
	_title("39 METREDEN DÜŞ", 0.15)
	var st := [false, 0.0]
	_tick = func(t: float) -> void:
		if not st[0]:
			st[0] = true
			tw.y = DropTower.TOP
			tw.v = 0.0
			tw.state = "dur"
			tw._wait = 0.95
			st[1] = tw.global_position.y + tw.y
		var at_ := tw.ring.global_position
		st[1] = maxf(lerpf(st[1], at_.y, 0.16), at_.y - 1.0)
		var u := _ease(t / 3.4)
		_look(Vector3(at_.x + lerpf(3.0, 2.2, u), st[1] + lerpf(1.6, 2.8, u), at_.z + lerpf(6.0, 5.4, u)), at_ + Vector3(-0.6, 0.7, 0.0), lerpf(58.0, 68.0, u))
