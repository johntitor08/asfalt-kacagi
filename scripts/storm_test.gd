extends Node
## --firtina-test: Poyraz Yolu'ndaki hortum (Storm, Tornado). Yol ve sınırlar, savurma, düşüş, av görevi,
## çakışmalar, kayıt. --av=1..5: o güçteki avı sürerek baştan sona oynar. --firtina-shot: yalnızca
## görüntüler. --hiz: hortumsuz ve hortumlu kare süresi (pencere ya da tarayıcı gerekir).

var game: Game
var shot_mode := false
var _fails := 0
var _cam: Camera3D


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[firtina] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _until(cond: Callable, t: float) -> bool:
	for i in int(t * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
	await get_tree().physics_frame


## Oyuncuyu bir arabayla p'ye koyar (z: baktığı yön doğu/batı).
func _car(p: Vector3, east := true, type := "sedan") -> Vehicle:
	if is_instance_valid(game.walker):
		game.walker.queue_free()
		game.walker = null
	var old := game.player if is_instance_valid(game.player) else null
	if old != null:
		old.collision_layer = 0
		old.collision_mask = 0
	var xf := Transform3D(Basis.looking_at(Vector3.RIGHT if east else Vector3.LEFT, Vector3.UP), p + Vector3.UP * 0.8)
	game._spawn_player_car(xf, Game.START_COLOR, 100.0, false, null, type)
	if old != null:
		old.queue_free()
	await _wait(0.4)
	return game.player


func _stand(p: Vector3) -> OnFoot:
	if game.in_car():
		game._exit_car(true)
	var w := game.walker
	w.health = 100.0
	w.is_down = false
	w.controls_enabled = true
	w.velocity = Vector3.ZERO
	w.auto_input = Vector2.ZERO
	w.global_position = p
	w.reset_physics_interpolation()
	await _wait(0.3)
	return w


func _run() -> void:
	game.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	game.wanted.process_mode = Node.PROCESS_MODE_DISABLED
	game.story.process_mode = Node.PROCESS_MODE_DISABLED
	game.daynight.hours = 13.0
	await _wait(0.6)
	var av := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--av="):
			av = int(a.get_slice("=", 1))
	if OS.get_cmdline_user_args().has("--hiz"):
		await _speed()
	elif av > 0:
		await _play(av)
	elif shot_mode:
		await _views()
	else:
		_check("%08x" % game.city.fingerprint() == "88cdc321", "şehrin parmak izi aynı")
		_paths()
		await _throw_car()
		await _throw_walker()
		await _boat_and_heli()
		await _wild()
		await _hunt()
		await _rules()
	print("[firtina] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


## Hortum hiçbir zaman şehirlere, mağara ağızlarına, istasyona ve kayak merkezine girmez.
func _paths() -> void:
	var t := game.poyraz.storm.funnel
	var bad := ""
	var crossings := 0
	var fastest := 0.0
	for place: String in ["yol", "deniz"]:
		for level in range(1, 6):
			t.start(place, level, 200.0)
			var last := t.path(0.0)
			for i in range(1, 2000):
				var p := t.path(i * 0.1)
				fastest = maxf(fastest, p.distance_to(last) / 0.1)
				if place == "yol" and (p.z - Tornado.ROAD_Z) * (last.z - Tornado.ROAD_Z) < 0.0:
					crossings += 1
				last = p
				var town := (p.x < 38 * City.BLOCK + 40.0 if place == "yol" else p.x > City.COAST_X - 40.0) or p.x > 46 * City.BLOCK - 40.0
				var ski := SkiSite.BOX.grow(60.0).has_point(Vector2(p.x, p.z))
				if town or ski or p.x < City.MID_SEA:
					bad = "%s F%d %s" % [place, level, p]
				if p.distance_to(Storm.STATION) < 55.0:
					bad = "istasyona girdi %s" % p
				for k in CaveSite.LIST.size():
					if p.distance_to(CaveSite.mouth(k)) < 24.0:
						bad = "mağaraya girdi %s" % p
	t.stop(true)
	_check(bad == "", "yolu şehirlerden, istasyondan, mağaradan ve pistten uzak %s" % bad)
	_check(crossings >= 60, "yolu sık sık kesiyor (%d kez)" % crossings)
	_check(fastest < 22.0, "sıçramadan ilerliyor (en hızlı %.1f m/s)" % fastest)
	t.start("yol", 3, 120.0)
	var c := t.next_crossing(40.0)
	_check(c.x > 0.0 and absf(c.y - Tornado.ROAD_Z) < 2.0 and c.z > 0.0, "geçeceği yer önceden hesaplanıyor (x %.0f, %.0f sn sonra)" % [c.x, c.z])
	var there := t.path(t.time + c.z)
	_check(Vector2(there.x - c.x, there.z - c.y).length() < 2.0, "hesap yolla tutuyor")
	t.stop(true)


## Hortumu p'de sabit tutar.
func _hold_at(p: Vector3, level: int) -> Tornado:
	var t := game.poyraz.storm.funnel
	t.start("yol", level, 60.0)
	t.pinned = p
	t.strength = 1.0
	return t


func _throw_car() -> void:
	var c := await _car(Vector3(2900, 0, Tornado.ROAD_Z + 3.4))
	var far := c.global_position
	var t := _hold_at(Vector3(2900 + Tornado.reach_of(3) + 25.0, 0, Tornado.ROAD_Z), 3)
	await _wait(1.5)
	_check(c.global_position.distance_to(far) < 0.6, "uzaktaki araba yerinde")
	# uzaklaştıkça zayıflar
	var a := t.wind(t.global_position + Vector3(t.core * 1.2, 1, 0)).length()
	var b := t.wind(t.global_position + Vector3(t.core * 3.0, 1, 0)).length()
	var d := t.wind(t.global_position + Vector3(t.reach + 1.0, 1, 0)).length()
	_check(a > b * 1.8 and b > 1.0 and d == 0.0, "rüzgâr uzaklaştıkça azalıyor (%.0f > %.0f > %.0f)" % [a, b, d])
	c = await _car(Vector3(2900, 0, Tornado.ROAD_Z + 3.4))
	var npc := Vehicle.new()
	npc.configure("sedan")
	npc.transform = Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), Vector3(2911, 0.8, Tornado.ROAD_Z - 3.4))
	game.add_child(npc)
	_hold_at(Vector3(2905, 0, Tornado.ROAD_Z), 3)
	var start := c.global_position
	var top := 0.0
	var npc_top := 0.0
	var away := 0.0
	for i in 60 * 7:
		await get_tree().physics_frame
		top = maxf(top, c.global_position.y)
		away = maxf(away, Vector2(c.global_position.x - start.x, c.global_position.z - start.z).length())
		if is_instance_valid(npc):
			npc_top = maxf(npc_top, npc.global_position.y)
		if i == 150:
			game.poyraz.storm.funnel.stop(true)
	_check(top > 6.0 and top < 60.0, "merkez arabayı havaya kaldırdı (%.0f m)" % top)
	_check(away > 14.0, "savurdu (%.0f m)" % away)
	_check(npc_top > 4.0, "trafik aracı da uçtu (%.0f m)" % npc_top)
	_check(game.game_state == "play" and not c.is_destroyed and c.health >= 10.0, "araba patlamadı (can %.0f)" % c.health)
	_check(c.min_health == 0.0 or await _until(func() -> bool: return c.min_health == 0.0, 6.0), "koruma sonra kalktı")
	_check(game.wanted.stars == 0, "savrulan araba suç sayılmadı")
	var s := game.poyraz.storm
	print("[firtina] düştüğü yer %s hız %.1f" % [c.global_position, c.linear_velocity.length()])
	c.place(Transform3D(Basis.IDENTITY, Vector3(2930, Lands.ground_y(2930, 385) + 1.0, 385)))
	await _wait(1.0)
	_check(s.stranded() and s.prompt.contains("Çekici"), "yol dışına savrulunca çekici çağrılabilir: %s" % s.prompt)
	await _tap("reset_car")
	await _wait(0.8)
	_check(absf(c.global_position.z - Tornado.ROAD_Z) < 7.0 and c.global_basis.y.y > 0.9, "R: çekici yola koydu")
	if is_instance_valid(npc):
		npc.queue_free()


func _throw_walker() -> void:
	var w := await _stand(Vector3(2900, 0.1, Tornado.ROAD_Z))
	var t := _hold_at(Vector3(2900 + 26.0, 0, Tornado.ROAD_Z), 2)
	var x0 := w.global_position
	await _wait(1.0)
	_check(w.global_position.distance_to(x0) > 0.7 and not w.sky, "yayayı çekiyor (%.1f m)" % w.global_position.distance_to(x0))
	t.pinned = w.global_position + Vector3(3, 0, 0)
	var top := 0.0
	var chute := false
	for i in 60 * 14:
		await get_tree().physics_frame
		top = maxf(top, w.global_position.y)
		chute = chute or w.chute != null
		if i == 120:
			t.stop(true)
		if i > 240 and not w.sky and w.is_on_floor():
			break
	_check(top > 8.0, "yayayı havalandırdı (%.0f m)" % top)
	_check(not w.is_destroyed and w.health >= 8.0 and game.game_state == "play", "ölmedi (can %.0f, paraşüt %s)" % [w.health, chute])
	_check(w.wind == Vector3.ZERO, "hortum gidince rüzgâr durdu")
	_check(int(game.stats.get("hortum_ucus", 0)) >= 1, "uçuş istatistiğe yazıldı (%d)" % int(game.stats.get("hortum_ucus", 0)))


## Su hortumu tekneyi, hortum helikopteri sarsar; oyuncu ölmez, koruma sonra kalkar.
func _boat_and_heli() -> void:
	for a: Array in [["motorboat", Vector3(1891, 0.2, 480), "deniz"], ["heli", Vector3(2900, 22, Tornado.ROAD_Z), "yol"]]:
		var c := await _car(a[1], true, a[0])
		var t := game.poyraz.storm.funnel
		t.start(a[2], 3, 60.0)
		t.pinned = c.global_position * Vector3(1, 0, 1) + Vector3(5, 0, 0)
		t.strength = 1.0
		var from := c.global_position
		var moved := 0.0
		for i in 60 * 9:
			await get_tree().physics_frame
			if not is_instance_valid(c):
				break
			moved = maxf(moved, c.global_position.distance_to(from))
			if i == 150:
				t.stop(true)
		_check(moved > 6.0, "%s savruldu (%.0f m)" % [a[0], moved])
		_check(is_instance_valid(c) and not c.is_destroyed and c.health >= 10.0 and game.game_state == "play", "%s dayandı (can %.0f)" % [a[0], c.health if is_instance_valid(c) else 0.0])
		_check(is_instance_valid(c) and c.min_health == 0.0, "%s koruması kalktı" % a[0])


func _frames(what: String, secs: float) -> void:
	var list: Array[float] = []
	var last := Time.get_ticks_usec()
	var end := last + int(secs * 1e6)
	while last < end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		list.append((now - last) / 1000.0)
		last = now
	var sum := 0.0
	for x in list:
		sum += x
	var peak: float = list.max()
	list.sort()
	print("[firtina] HIZ %s: ort %.1f ms, ortanca %.1f, %%95 %.1f, en uzun %.0f (%d kare)" % [what, sum / list.size(), list[list.size() / 2], list[int(list.size() * 0.95)], peak, list.size()])


func _speed() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game.weather.set_state("saganak", true)
	var c := await _car(Vector3(2820, 0, Tornado.ROAD_Z + 3.4))
	c.freeze = true
	game.camera.yaw = -PI * 0.5
	await _wait(3.0)
	await _frames("hortumsuz", 5.0)
	var t := _hold_at(Vector3(2872, 0, Tornado.ROAD_Z), 5)
	await _frames("ilk saniye (derleme)", 1.0)
	await _frames("hortum 52 m", 5.0)
	t.pinned = Vector3(2836, 0, Tornado.ROAD_Z)
	await _frames("hortum 16 m", 5.0)


## Sağanakta kendiliğinden çıkar, hava açıkken ve şehirdeyken çıkmaz.
func _wild() -> void:
	var s := game.poyraz.storm
	await _car(Vector3(2700, 0, Tornado.ROAD_Z + 3.4))
	s.wild = true
	s.wait = 0.3
	await _wait(1.0)
	_check(not s.funnel.alive(), "hava açıkken çıkmıyor")
	game.weather.set_state("saganak", true)
	s.wait = 0.3
	await _wait(1.0)
	_check(s.funnel.alive() and not s.active, "sağanakta kendiliğinden çıktı")
	_check(s.blips().any(func(b: Array) -> bool: return (b[0] as Vector3).distance_to(s.funnel.global_position) < 1.0), "haritada simgesi var")
	_check(s.funnel.global_position.distance_to(game.player.global_position) > 90.0, "oyuncunun tepesinde başlamıyor")
	s.funnel.stop(true)
	await _car(Vector3(560, 0, 423))
	s.wait = 0.3
	await _wait(1.0)
	_check(not s.funnel.alive(), "ana şehirde çıkmıyor")
	s.wild = false


func _hunt() -> void:
	var s := game.poyraz.storm
	game.weather.set_state("acik", true)
	# yaya: görev verilmez
	await _stand(Storm.START + Vector3(0, 0.1, 0))
	_check(s.prompt.contains("arabayla"), "yayaya: %s" % s.prompt)
	var c := await _car(Storm.START)
	_check(s.prompt.contains("E:"), "arabaya: %s" % s.prompt)
	var money := game.economy.money
	await _tap("talk")
	await _wait(0.3)
	_check(s.active and s.level == 1 and s.funnel.alive() and s.funnel.level == 1, "av başladı")
	_check(c.get_node_or_null("Olcum") != null, "ölçüm takımı takıldı")
	_check(game.saves.block_reason() != "" and game.sea.busy() != "", "av sürerken kayıt ve başka iş yok")
	_check(s.time_left > 60.0 and s.objective != "", "süre ve hedef: %s" % s.objective)
	# yakında durunca veri toplanır, uzakta toplanmaz
	var f := s.funnel
	f.pinned = Vector3(3100, 0, Tornado.ROAD_Z)
	f.strength = 1.0
	c.place(Transform3D(Basis.IDENTITY, Vector3(2720, 0.7, Tornado.ROAD_Z + 3.4)))
	await _wait(0.2)
	var d0 := s.data
	await _wait(1.0)
	_check(s.data == d0, "uzakta veri yok")
	c.place(Transform3D(Basis.IDENTITY, Vector3(3050, 0.7, Tornado.ROAD_Z + 3.4)))
	c.freeze = true
	await _wait(1.0)
	_check(s.data > d0 + 1.0, "yakında veri akıyor (+%.0f)" % (s.data - d0))
	# sensör: hortum üstünden geçince ölçer
	c.global_position = Vector3(2900, 0.7, Tornado.ROAD_Z + 3.4)
	await _tap("talk")
	await _wait(0.2)
	_check(s.sensors.size() == 1 and s.left == Storm.SENSORS - 1, "E: sensör bırakıldı")
	c.global_position = Vector3(2760, 0.7, Tornado.ROAD_Z + 3.4)
	await _wait(0.2)
	d0 = s.data
	f.pinned = Vector3(2900, 0, Tornado.ROAD_Z + 3.0)
	await _wait(0.4)
	_check(s.data >= d0 + Storm.SENSOR_PTS and s.hits == 1, "hortum sensörün üstünden geçti (+%.0f)" % (s.data - d0))
	# fotoğraf
	d0 = s.data
	var cam := Camera3D.new()
	game.add_child(cam)
	cam.look_at_from_position(Vector3(2800, 3, Tornado.ROAD_Z + 6), f.global_position + Vector3.UP * 20.0)
	var shot := s.snap(cam)
	_check(shot != "" and s.data > d0, "fotoğraf: %s (+%.0f)" % [shot, s.data - d0])
	d0 = s.data
	s.snap(cam)
	_check(s.data == d0, "aynı fotoğraf ikinci kez puan vermiyor")
	cam.look_at_from_position(Vector3(2800, 3, Tornado.ROAD_Z + 6), Vector3(2700, 3, Tornado.ROAD_Z))
	_check(s.snap(cam) == "", "kadrajda yoksa sayılmaz")
	cam.queue_free()
	c.freeze = false
	# bitiş: altın
	s.data = float(Storm.MEDALS[0]) + 5.0
	s.time_left = 0.05
	await _wait(0.5)
	_check(not s.active and s.medal[0] == 0 and s.best[0] >= Storm.MEDALS[0], "altın madalya ve rekor")
	_check(game.economy.money > money and int(game.stats.get("firtina_av", 0)) == 1 and int(game.stats.get("firtina_altin", 0)) == 1, "ödül geldi (+%d)" % (game.economy.money - money))
	_check(c.get_node_or_null("Olcum") == null and s.sensors.is_empty(), "takım ve sensörler toplandı")
	_check(s.open_level() == 2, "bir üst güç açıldı")
	# kayıt
	s.funnel.stop(true)
	var d := game.capture_state()
	d = str_to_var(var_to_str(d))
	var b: int = s.best[0]
	game.apply_state({})
	await _wait(0.4)
	_check(s.best[0] == 0 and s.open_level() == 1, "yeni oyunda temiz")
	game.apply_state(d)
	await _wait(0.4)
	_check(s.best[0] == b and s.medal[0] == 0 and s.open_level() == 2, "rekor ve madalya kayıtta")
	(d["poyraz"] as Dictionary).erase("firtina")
	game.apply_state(d)
	await _wait(0.4)
	_check(s.open_level() == 1, "eski kayıt (fırtınasız) yükleniyor")


func _rules() -> void:
	var s := game.poyraz.storm
	# aranırken verilmez
	await _car(Storm.START)
	game.wanted.stars = 2
	s.begin(1)
	_check(not s.active, "aranırken av yok")
	game.wanted.stars = 0
	# başka iş sürerken verilmez
	game.missions.active = true
	s.begin(1)
	_check(not s.active, "görev sürerken av yok")
	game.missions.active = false
	# iptal
	s.begin(1)
	_check(s.active, "başladı")
	await _tap("cancel_mission")
	await _wait(0.2)
	_check(not s.active, "Backspace ile bırakıldı")
	# hikâye başlayınca hortum ve av biter
	s.begin(1)
	game.story.active = true
	await _wait(0.3)
	_check(not s.active and not s.funnel.menacing(), "hikâye başlayınca fırtına dağılıyor")
	game.story.active = false
	# araç hurdaya dönünce av biter
	s.funnel.stop(true)
	var c := await _car(Storm.START)
	s.begin(1)
	_check(s.active, "yeniden başladı")
	c.take_damage(500.0)
	await _wait(0.3)
	_check(not s.active, "araç hurdaya dönünce av bitti")


## Avı gerçek tuşlarla oynar: geçeceği yere sensör bırakır, sonra 45 m kadar geri durup veri toplar.
func _play(n: int) -> void:
	var s := game.poyraz.storm
	var c := await _car(Storm.START)
	s.medal.assign([2, 2, 2, 2, 2])
	s._choice = n
	await _tap("talk")
	_check(s.active and s.level == n, "F%d avı başladı" % n)
	c.place(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), Vector3(2690, 0.7, Tornado.ROAD_Z + 3.4)))
	var flights := int(game.stats.get("hortum_ucus", 0))
	var towed := 0
	var note := 0
	while s.active:
		var f := s.funnel.global_position
		var p := c.global_position
		var side := -1.0 if p.x < f.x else 1.0
		var goal := f.x + side * (s.funnel.core + 34.0)
		var cross := s._cross.global_position
		var busy := s.sensors.any(func(q: Node3D) -> bool: return not q.has_meta("bitti") and absf(q.global_position.x - cross.x) < 9.0)
		if s.left > 0 and s._cross.visible and not busy and s._cross_at.z > 3.0 and (cross.x - f.x) * side > 0.0:
			goal = cross.x
			if absf(p.x - goal) < 6.0:
				await _tap("talk")
		if s.stranded():
			await _tap("reset_car")
			towed += 1
			await _wait(0.4)
			continue
		var gap := clampf(goal, 2672.0, 3205.0) - p.x
		var want := clampf(gap * 0.9, -14.0, 26.0)
		var east := -c.global_basis.z.x
		var speed := c.linear_velocity.x
		var thr := clampf((want - speed) * 0.5, -1.0, 1.0)
		var off := (Tornado.ROAD_Z + 3.4 - p.z) * 0.07 * signf(east) - c.global_basis.z.z * -1.0
		var turn := clampf(off * (1.6 if speed * east > -0.5 else -1.6), -1.0, 1.0)
		for a: Array in [["accelerate", thr], ["brake", -thr], ["steer_right", turn], ["steer_left", -turn]]:
			if float(a[1]) > 0.02:
				Input.action_press(a[0], a[1])
			else:
				Input.action_release(a[0])
		if int(s.time_left / 15.0) != note:
			note = int(s.time_left / 15.0)
			print("[firtina] F%d kalan %.0f veri %.0f sensor %d/%d uzaklik %.0f can %.0f" % [n, s.time_left, s.data, s.hits, 4 - s.left, s.funnel.flat_dist(p), c.health])
		await get_tree().physics_frame
	for a: String in ["accelerate", "brake", "steer_left", "steer_right"]:
		Input.action_release(a)
	await _wait(0.5)
	_check(game.game_state == "play" and s.best[n - 1] > 0, "F%d avı sonuna kadar oynandı: %d veri, %d sensör, %d uçuş, %d çekici, can %.0f" % [n, s.best[n - 1], s.hits, int(game.stats.get("hortum_ucus", 0)) - flights, towed, c.health])


# ---------------------------------------------------------------- görüntüler

func _shot(name: String, from: Vector3, at: Vector3, fov := 60.0) -> void:
	if from != Vector3.INF:
		if _cam == null:
			_cam = Camera3D.new()
			game.add_child(_cam)
			_cam.far = 1500.0
		_cam.fov = fov
		_cam.look_at_from_position(from, at)
		_cam.make_current()
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://firtina_shot_%s.png" % name))
	game.camera._cam.make_current()


func _views() -> void:
	var s := game.poyraz.storm
	var z := Tornado.ROAD_Z
	await _car(Storm.START)
	await _wait(0.6)
	await _shot("0_istasyon", Storm.START + Vector3(-13, 5, -16), Storm.STATION + Vector3(0, 2, 0))
	game.weather.set_state("saganak", true)
	s.medal.assign([2, 2, 2, 2, 3])
	s.begin(3)
	await _wait(3.0)
	await _shot("1_oyun", Vector3.INF, Vector3.ZERO)
	var c := game.player
	c.place(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), Vector3(2820, 0.7, z + 3.4)))
	s.funnel.pinned = Vector3(2905, 0, z - 6)
	s.funnel.strength = 1.0
	game.camera.yaw = -PI * 0.5
	await _wait(1.6)
	await _shot("2_yakin", Vector3.INF, Vector3.ZERO)
	c.freeze = true
	await _shot("3_yan", Vector3(2830, 9, z + 75), Vector3(2905, 38, z), 75.0)
	await _shot("4_uzak", Vector3(2690, 7, z + 2), Vector3(2905, 45, z), 60.0)
	await _shot("5_dip", Vector3(2872, 3, z + 4), Vector3(2905, 9, z - 6), 70.0)
	c.freeze = false
	c.place(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), Vector3(2897, 0.7, z)))
	await _wait(1.5)
	await _shot("6_ucus", Vector3(2850, 8, z + 24), c.global_position, 65.0)
	await _shot("7_ucus_oyun", Vector3.INF, Vector3.ZERO)
	await _wait(3.0)
	s.funnel.start("deniz", 2, 60.0)
	s.funnel.strength = 1.0
	s.funnel.pinned = Vector3(1960, 0, 480)
	await _wait(0.8)
	await _shot("8_deniz", Vector3(2085, 6, 470), Vector3(1960, 32, 480), 65.0)
	game.weather.set_state("acik", true)
	game.daynight.hours = 21.5
	s.funnel.start("yol", 5, 60.0)
	s.funnel.strength = 1.0
	s.funnel.pinned = Vector3(2905, 0, z)
	await _wait(0.8)
	await _shot("9_gece", Vector3(2770, 5, z + 4), Vector3(2905, 38, z), 70.0)
	game.map.open()
	await _wait(0.5)
	await _shot("a_harita", Vector3.INF, Vector3.ZERO)
