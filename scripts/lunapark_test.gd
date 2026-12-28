extends Node
## --lunapark-test: Lunapark. Yer (giriş açık, çevre kapalı, parmak izi aynı), ray ve tren fiziği, cesaret puanı,
## kule, çarpışan arabalar, poligon, atlıkarınca, biniş ve iniş, bilet, ödüller, ödül arabası, kayıt.
## --sure: işlemci yükü. --lunapark-shot: görüntüler; --lunapark-shot --yalniz=ad: yalnız adı geçenler.

var game: Game
var shot_mode := false
var _fails := 0
var _cam: Camera3D
var p: Lunapark


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[lunapark-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _until(cond: Callable, t: float) -> bool:
	for i in int(t * 60.0):
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


## Tuşa basar. just_pressed yalnızca basıldığı karede doğrudur: basış, düğümlerin _process'inden hemen önceye gelir.
func _tap(action: String) -> void:
	await get_tree().process_frame
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame


func _run() -> void:
	p = game.lunapark
	await _wait(1.0)
	if shot_mode:
		await _shots()
		get_tree().quit(1 if _fails > 0 else 0)
		return
	if OS.get_cmdline_user_args().has("--sure"):
		await _cost()
		get_tree().quit(1 if _fails > 0 else 0)
		return
	await _place()
	_track()
	_thrill()
	_tower()
	_rink()
	_gallery()
	await _flow()
	await _prizes()
	await _saves()
	print("[lunapark-test] SONUC: %s" % ("TAMAM" if _fails == 0 else "%d HATA" % _fails))
	get_tree().quit(1 if _fails else 0)


func _walk_to(at: Vector3) -> void:
	if game.in_car():
		game._exit_car()
		await _until(func() -> bool: return is_instance_valid(game.walker) and game.player == null and not game.walker.in_car_anim(), 4.0)
	game.walker.global_position = at
	game.walker.velocity = Vector3.ZERO
	game.walker.reset_physics_interpolation()
	await _wait(0.3)


func _ray(a: Vector3, b: Vector3, mask := 3) -> Dictionary:
	return game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, mask))


func _spot(key: String) -> Vector3:
	for a: Array in p._spots:
		if a[0] == key:
			return a[1]
	return Vector3.ZERO


## İşlemci yükü: meydanda dururken Lunapark açık ve kapalı.
func _cost() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _walk_to(LunaparkSite.ORIGIN + Vector3(0, 0.1, -20.0))
	await _wait(3.0)
	for part in 2:
		for on: bool in [true, false]:
			p.set_process(on)
			await _wait(0.5)
			var t0 := Time.get_ticks_usec()
			for i in 400:
				await get_tree().process_frame
			print("[lunapark-test] lunapark %s: kare %.2f ms, %d cizim, %d bin ucgen" % ["acik  " if on else "kapali", (Time.get_ticks_usec() - t0) / 400000.0,
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0])


# ---------------------------------------------------------------- yer

func _place() -> void:
	var o := LunaparkSite.ORIGIN
	var up := Vector3.UP * 1.3
	_check(game.city.fingerprint() == 0x88cdc321, "sehrin parmak izi ayni: %08x" % game.city.fingerprint())
	_check(_ray(o + up + Vector3(1.2, 0, 8), o + up + Vector3(1.2, 0, -20)).is_empty(), "yoldan meydana yol acik (sinir, kapi, babalar)")
	for s: float in [-1.0, 1.0]:
		_check(not _ray(o + Vector3(s * 14.0, 0.8, 8), o + Vector3(s * 14.0, 0.8, -4)).is_empty(), "sinir duvari yanda duruyor (%d)" % int(s))
		_check(not _ray(o + Vector3(0, 1.5, -20), o + Vector3(s * 70.0, 1.5, -20)).is_empty(), "meydanin yani kapali (%d)" % int(s))
		_check(not _ray(o + Vector3(s * 30.0, 2.0, -31.5), o + Vector3(s * 30.0, 2.0, -45)).is_empty(), "trenin bahcesi citle ayrili (%d)" % int(s))
	# araç kapıdan giremez: babaların arası dar
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.5, 0.5, 1.0)
	q.shape = box
	q.collision_mask = 1
	var gaps := 0
	for k in 60:
		q.transform = Transform3D(Basis.IDENTITY, o + Vector3(-9.0 + 0.3 * k, 0.8, -6.4))
		if game.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			gaps += 1
	_check(gaps <= 12, "babalarin arasi (%d bosluk)" % gaps)
	for h: Dictionary in HaulYard.LIST:
		_check((h.p as Vector3).distance_to(LunaparkSite.CENTER) > HaulYard.HW + LunaparkSite.HW, "depoyla cakismiyor (%.0f m)" % (h.p as Vector3).distance_to(LunaparkSite.CENTER))
	for a: Array in p._spots:   # her durağa yürünebiliyor
		var at: Vector3 = a[1]
		q.shape = CapsuleShape3D.new()
		(q.shape as CapsuleShape3D).radius = 0.35
		(q.shape as CapsuleShape3D).height = 1.8
		q.collision_mask = 3
		q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 1.0, 0))
		_check(game.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty(), "%s duraginin yeri bos" % a[0])
	await _walk_to(o + Vector3(0, 0.1, 6.0))
	_check(game.city.lunapark.is_inside_tree(), "lunapark kuruldu")


func _track() -> void:
	CoasterTrack.setup()
	_check(CoasterTrack.length > 480.0 and CoasterTrack.length < 540.0, "ray %.0f m" % CoasterTrack.length)
	var s := CoasterTrack.STOP
	var v := 0.0
	var t := 0.0
	var top := 0.0
	var g := Vector2(9, -9)
	var side := 0.0
	var slow := 99.0
	while s < CoasterTrack.length + CoasterTrack.STOP - 0.03 and t < 200.0:
		v = CoasterTrack.advance(s, v, 0.004)
		s += v * 0.004
		t += 0.004
		var f := CoasterTrack.felt(s, v)
		top = maxf(top, v)
		g = Vector2(minf(g.x, f.y), maxf(g.y, f.y))
		side = maxf(side, absf(f.x))
		if s > CoasterTrack.top_s + 5.0 and s < CoasterTrack.brake_s:
			slow = minf(slow, v)
	print("[lunapark-test] tur %.0f sn, en hizli %.0f km/sa, g %.2f..%.2f, yan %.2f, en yavas %.1f m/s, tepe %.0f, fren %.0f, takla %s" % [t, top * 3.6, g.x, g.y, side, slow, CoasterTrack.top_s, CoasterTrack.brake_s, CoasterTrack.loop_s])
	_check(t > 45.0 and t < 100.0, "tren turu bitiriyor (%.0f sn)" % t)
	_check(g.y < 5.3 and g.x > -1.0 and side < 1.1, "kuvvetler sinirda")
	_check(slow > 4.0, "hicbir tepede kalmiyor (%.1f m/s)" % slow)
	var low := INF
	var turn := 0.0
	for i in CoasterTrack.pos.size():
		low = minf(low, CoasterTrack.pos[i].y)
		turn = maxf(turn, CoasterTrack.up[i].angle_to(CoasterTrack.up[(i + 1) % CoasterTrack.up.size()]))
		if absf(CoasterTrack.pos[i].x) > LunaparkSite.HW - 1.5 or CoasterTrack.pos[i].z < -LunaparkSite.DEPTH + 1.5 or CoasterTrack.pos[i].z > LunaparkSite.YARD_Z - 1.0:
			_check(false, "ray citin disinda: %s" % CoasterTrack.pos[i])
			break
	_check(low > 0.6, "ray yere degmiyor (%.2f m)" % low)
	_check(turn < 0.15, "yatiklik ani degismiyor (%.3f rad)" % turn)
	var sup := CoasterTrack.supports()
	var seen := {}
	var gap := 0.0
	var last := 0.0
	for a: Array in sup:
		seen[a[0]] = true
	for i in range(0, CoasterTrack.pos.size(), 2):   # direksiz en uzun aralık
		var x := CoasterTrack.at(i * CoasterTrack.ds)
		if seen.has(x * Vector3(0, -0.78, 0)):
			last = i * CoasterTrack.ds
		gap = maxf(gap, i * CoasterTrack.ds - last)
	_check(sup.size() > 40, "%d direk" % sup.size())


# ---------------------------------------------------------------- puanlar

## Bir turu benzetir; plan(g, mide, s) elleri kaldırır mı?
func _lap(plan: Callable) -> Thrill:
	var th := Thrill.new()
	var s := CoasterTrack.STOP
	var v := 0.0
	var g := 1.0
	while s < CoasterTrack.length + CoasterTrack.STOP - 0.03:
		for i in 4:
			v = CoasterTrack.advance(s, v, 1.0 / 240.0)
			s += v / 240.0
		g = lerpf(g, CoasterTrack.felt(s + 3.0, v).y, 1.0 - exp(-14.0 / 60.0))
		th.step(1.0 / 60.0, plan.call(g, th.belly, s), g, s > CoasterTrack.top_s - 6.0 and s < CoasterTrack.brake_s)
	return th


func _thrill() -> void:
	var never := _lap(func(_g: float, _b: float, _s: float) -> bool: return false)
	var always := _lap(func(_g: float, _b: float, _s: float) -> bool: return true)
	var smart := _lap(func(g: float, b: float, _s: float) -> bool: return b < 0.93 and (g < 1.6 or b < 0.35))
	print("[lunapark-test] tren puani: hic %.0f, hep %.0f (%d bulanti), akilli %.0f (%d)" % [never.score, always.score, always.sick_count, smart.score, smart.sick_count])
	_check(never.score < 1.0, "elini kaldirmayan puan almaz")
	_check(always.sick_count >= 1, "hep kaldiranin midesi bulanir")
	_check(smart.sick_count == 0 and smart.score > always.score * 1.25, "zamaninda indiren daha cok alir")


func _tower() -> void:
	var t := DropTower.new()
	game.add_child(t)
	t.rng.seed = 4
	t.park = p
	t._wait = 0.5
	var top := 0.0
	var g := Vector2(9, -9)
	var v := 0.0
	var secs := 0.0
	var score := Thrill.new()
	var sick := Thrill.new()
	while not t.done and secs < 120.0:
		t._run(1.0 / 60.0)
		secs += 1.0 / 60.0
		top = maxf(top, t.y)
		v = maxf(v, -t.v)
		g = Vector2(minf(g.x, t.gy), maxf(g.y, t.gy))
		var live: bool = t.state in ["dur", "dus", "fren"]
		sick.step(1.0 / 60.0, true, t.gy, live)
		score.step(1.0 / 60.0, t.state != "fren" or score.belly < 0.5, t.gy, live)
	print("[lunapark-test] kule: %.0f sn, %.1f m, %.0f km/sa, g %.2f..%.2f, puan %.0f, hep %.0f (%d)" % [secs, top, v * 3.6, g.x, g.y, score.score, sick.score, sick.sick_count])
	_check(t.done and top > 38.5 and secs < 70.0, "iki kez dusup yere iniyor")
	_check(v * 3.6 > 70.0 and g.x < 0.1 and g.y < 5.0, "serbest dusus ve fren")
	t.park = null
	t.queue_free()


func _rink() -> void:
	var r := BumperRink.new()
	game.add_child(r)
	# oyuncu ortalama bir rakip gibi sürerse / hiç sürmezse
	var places := [0, 0]
	var pts := [0, 0]
	var far := -99.0
	var total := 0
	for mode in 2:
		for n in 8:
			r.rng.seed = 100 + n
			r.line_up()
			r.cars[0].skill = 0.9
			for i in int(BumperRink.TIME * 100.0):
				if mode == 0:
					r._brain(0, 0.01, true)
				else:
					r.cars[0].gas = 0.0
					r.cars[0].turn = 0.0
				r.sim(0.01, true)
				if i % 20 == 0:
					for c in r.cars:
						far = maxf(far, maxf(absf(c.p.x) - BumperRink.HX, absf(c.p.y) - BumperRink.HZ))
			places[mode] += r.ranking().find(0) + 1
			pts[mode] += r.cars[0].points
			for c in r.cars:
				total += c.points
	print("[lunapark-test] pist: suren ort. %.1f. (%.0f puan), durup bekleyen ort. %.1f. (%.0f puan), araba basina %.0f" % [places[0] / 8.0, pts[0] / 8.0, places[1] / 8.0, pts[1] / 8.0, total / 112.0])
	_check(places[0] < places[1] and pts[0] > pts[1] * 3, "surmek beklemekten iyi")
	_check(far < 0.0, "arabalar pistte kaliyor (%.2f m)" % far)
	# vuruş yönü: arkadan vuran puan alır, vurulan almaz
	r.line_up()
	for k in range(2, BumperRink.COUNT):
		r.cars[k].p = Vector2(-10.0 + k * 0.1, -7.0 + k * 2.0)
	r.cars[0].p = Vector2(0, -3)
	r.cars[0].yaw = 0.0
	r.cars[0].v = Vector2(0, 5)
	r.cars[1].p = Vector2(0, -1.2)
	r.cars[1].yaw = 0.0
	r._touch(0, 1, true)
	_check(r.cars[0].points == 3 and r.cars[1].points == 0, "arkadan sert vurus 3 puan (%d, %d)" % [r.cars[0].points, r.cars[1].points])
	_check(r.cars[1].v.y > 3.0 and r.cars[0].v.y < 2.0, "carpilan one savrulur")
	r.queue_free()


func _gallery() -> void:
	var res := []
	for bot: Array in [[0.55, 0.16], [0.8, 0.3], [1.3, 0.5]]:   # [iki atış arası, nişan hatası (hedef yarıçapına göre 1 = kenar)]
		var g := ShootingGallery.new()
		game.add_child(g)
		g.rng.seed = 9
		g.board(p)
		var t := 0.0
		var next := 1.2
		var rr := RandomNumberGenerator.new()
		rr.seed = 3
		while not g.done and t < 80.0:
			t += 1.0 / 60.0
			if g.state == "oyun" and t > next and g.reload <= 0.0:
				var best: ShootingGallery.Target = null
				for q in g.targets:
					if q.hit or q.kind == "panda" or absf(q.x) > 3.2:
						continue
					if best == null or q.row > best.row:
						best = q
				if best:
					next = t + float(bot[0])
					var z: Vector2 = ShootingGallery.ZONE[best.kind]
					var at := Vector3(best.x, best.node.position.y + z.x, best.node.position.z) + Vector3(rr.randfn(0.0, 1.0), rr.randfn(0.0, 1.0), 0) * z.y * float(bot[1]) * 1.4
					var d := (at - g.eye().origin).normalized()
					g.aim = Vector2(atan2(-d.x, -d.z), asin(d.y))
					g._kick = 0.0
					g.fire_now = true
			g.tick(1.0 / 60.0)
		res.append([g.score, g.shots, g.hits])
		g.park = null
		g.queue_free()
	print("[lunapark-test] poligon [puan, atis, isabet]: usta %s, orta %s, acemi %s" % res)
	_check(res[0][0] > res[1][0] and res[1][0] > res[2][0], "iyi nisanci daha cok alir")
	_check(res[0][2] > res[0][1] * 0.8, "nisan alinan hedef vuruluyor")
	p.pops.clear()


# ---------------------------------------------------------------- akış

func _flow() -> void:
	game.economy.money = 1000
	var w := game.walker
	await _walk_to(_spot("tren") + Vector3(0.3, 0.1, 0))
	await _until(func() -> bool: return p.prompt != "", 1.0)
	_check(p.prompt.begins_with("E: Yıldırım"), "tren duraginda yazi: %s" % p.prompt)
	game.wanted.stars = 2
	_check(p.block() != "", "aranirken binilmez")
	game.wanted.reset()
	var snatch := game.snatch.active
	game.snatch.active = true
	_check(p.block() == "", "yakindaki kapkac binmeyi engellemez")
	game.snatch.active = snatch
	await _tap("talk")
	await _until(func() -> bool: return p.active, 2.0)
	_check(p.active and p.ride == "tren" and game.economy.money == 975, "bindi, 25 odedi (kalan %d)" % game.economy.money)
	_check(game.poyraz.busy() and not w.visible and game.camera.focus_on, "oyuncu koltukta, kamera trende")
	_check(game.saves.block_reason() != "", "oyuncaktayken kayit yok: %s" % game.saves.block_reason())
	var c := game.city.lunapark.coaster
	await _until(func() -> bool: return c.going and c.s > CoasterTrack.top_s - 20.0, 40.0)
	_check(game.camera._cam.global_position.distance_to(c.cars[0].global_position) < 4.0, "kamera vagonla gidiyor (%.1f m)" % game.camera._cam.global_position.distance_to(c.cars[0].global_position))
	p.force = {"eller": true}
	await _until(func() -> bool: return c.s > CoasterTrack.top_s + 60.0, 20.0)
	p.force = {}
	_check(c.shot_ok and c.thrill.score > 150.0, "dususte fotograf ve puan (%.0f)" % c.thrill.score)
	await _until(func() -> bool: return not p.active, 60.0)
	_check(not p.active and p.tickets > 0 and int(game.stats.yildirim_rekor) > 150, "tur bitti: %d bilet, rekor %d" % [p.tickets, int(game.stats.yildirim_rekor)])
	_check(p.card_t > 0.0 and p.card.has("foto"), "sonuc karti fotografli")
	await _wait(0.5)
	_check(w.visible and w.controls_enabled and not game.poyraz.busy() and not game.camera.focus_on and w.global_position.distance_to(_spot("tren")) < 1.0, "indi, yuruyebiliyor")
	# öteki oyuncaklar: bin, oyna, bitir
	for key: String in ["kule", "pist", "poligon", "at"]:
		await _walk_to(_spot(key) + Vector3(0, 0.1, 0))
		await _tap("talk")
		await _until(func() -> bool: return p.active, 2.0)
		_check(p.active and p.ride == key, "%s: bindi (%s)" % [key, "" if p.active else "%s | %s | yer %s, yildiz %d, mesgul %s, yazi %s" % [p.block(), game.hud._msg.text, w.global_position - _spot(key), game.wanted.stars, p._busy, p.prompt]])
		if key == "pist":
			await _until(func() -> bool: return game.city.lunapark.rink.state == "oyun", 5.0)
			var r := game.city.lunapark.rink
			var from := r.cars[0].p
			r.drive = Vector2(0.3, 1.0)
			await _wait(1.2)
			_check(r.cars[0].p.distance_to(from) > 1.0, "pist: araba yuruyor (%.1f m)" % r.cars[0].p.distance_to(from))
			r.clock = minf(r.clock, 1.0)
		elif key == "poligon":
			var g := game.city.lunapark.gallery
			await _until(func() -> bool: return g.state == "oyun", 3.0)
			await _tap("fire")
			_check(g.shots == 1 and g.ammo == ShootingGallery.CLIP - 1, "poligon: ates etti")
			g.clock = minf(g.clock, 0.5)
		elif key == "at":
			await _wait(2.0)
			await _tap("talk")
		var ok: bool = await _until(func() -> bool: return not p.active, 75.0)
		_check(ok, "%s: bitti ve indi" % key)
		await _wait(0.6)
		game.city.lunapark.rink.drive = Vector2.INF
	_check(int(game.stats.lunapark_binis) == 5, "5 binis sayildi")
	# yarıda inme
	await _walk_to(_spot("kule") + Vector3(0, 0.1, 0))
	await _tap("talk")
	await _until(func() -> bool: return p.active, 2.0)
	var n := p.tickets
	await _wait(1.0)
	await _tap("cancel_mission")
	await _until(func() -> bool: return not p.active, 3.0)
	_check(not p.active and p.tickets == n and game.walker.visible, "Backspace: yarida indi, bilet yok")
	await _wait(0.6)


func _prizes() -> void:
	await _walk_to(_spot("gise") + Vector3(0, 0.1, 0))
	await _tap("talk")
	_check(p.open and p.panel_text().contains("Çarpışan araba"), "gise acildi")
	p.tickets = 5
	_check(not p.buy(4) and p.tickets == 5, "bilet yetmezse verilmez")
	p.tickets = 600
	game.walker.health = 50.0
	await _tap("weapon_1")
	_check(p.tickets == 590 and game.walker.health > 75.0, "pamuk seker: can %.0f" % game.walker.health)
	p.buy(1)
	p.buy(2)
	p.buy(3)
	await _wait(0.2)
	_check(is_instance_valid(p.balloon) and is_instance_valid(p.bear) and p.gold and p.price("tren") == 0, "balon, ayi, altin kart")
	_check(p.buy(4) and is_instance_valid(p.car) and p.car.type == "carpisan", "odul arabasi geldi")
	_check(p.tickets == 590 - 25 - 80 - 150 - 300, "kalan %d bilet" % p.tickets)
	await _tap("talk")
	_check(not p.open, "gise kapandi")
	await _wait(1.5)
	var v := p.car
	_check(v.global_basis.y.y > 0.95 and v.grounded_wheels >= 3 and v.global_position.distance_to(LunaparkSite.ORIGIN + Lunapark.CAR_XF) < 1.5, "araba tekerlerinin ustunde (%d teker, %s)" % [v.grounded_wheels, v.global_position - LunaparkSite.ORIGIN])
	await _walk_to(v.global_position + Vector3(0, 0.2, -1.6))
	await _tap("interact")
	await _until(func() -> bool: return game.player == v, 5.0)
	_check(game.player == v and is_instance_valid(v.driver), "arabaya bindi, surucu gorunuyor")
	await _wait(0.3)
	_check(p._free.size() == 1 and not p.balloon_on, "balon elden kacti")
	var from := v.global_position
	Input.action_press("accelerate")
	await _wait(3.0)
	_check(v.global_position.distance_to(from) > 15.0 and v.global_basis.y.y > 0.8, "gidiyor: %.0f m, %.0f km/sa" % [v.global_position.distance_to(from), v.linear_velocity.length() * 3.6])
	var top := 0.0
	for i in 300:
		await get_tree().physics_frame
		top = maxf(top, v.linear_velocity.length() * 3.6)
	Input.action_release("accelerate")
	print("[lunapark-test] odul arabasi en cok %.0f km/sa" % top)
	var b := NetState.pack({"car": true, "type": "carpisan", "flags": 0, "t": 1, "color": Color.RED, "pos": from, "rot": Quaternion.IDENTITY, "vel": Vector3.ZERO, "steer": 0.0, "health": 100.0, "look": 0, "weapon": -1, "shots": 0})
	_check(b.size() == NetState.SIZE and NetState.unpack(b).type == "hatch", "agda kompakt arac gorunur")
	Input.action_press("handbrake")
	await _wait(2.5)
	Input.action_release("handbrake")
	game._exit_car()
	await _until(func() -> bool: return is_instance_valid(game.walker) and game.player == null and not game.walker.in_car_anim(), 5.0)
	await _wait(0.2)
	_check(is_instance_valid(p.bear) and game.walker.is_ancestor_of(p.bear), "ayi yine sirtta")
	_check(p.buy(4) and p.car != v and p.tickets == 35, "arabayi kapiya geri getirmek bedava")


func _saves() -> void:
	var d := game.capture_state()
	_check(int(d.lunapark.bilet) == 35 and d.lunapark.altin and d.lunapark.araba and d.lunapark.ayi, "kayitta: %s" % d.lunapark)
	p.set_state({})
	_check(p.tickets == 0 and not p.gold and not p.bear_on, "eski kayitta sifir")
	p.set_state(d.lunapark)
	_check(p.tickets == 35 and p.gold and p.car_won and p.bear_on, "kayittan yuklendi")
	await _walk_to(_spot("tren") + Vector3(0, 0.1, 0))
	p.enter_now("tren")
	await _wait(6.0)
	game.apply_state(d)
	await _wait(1.0)
	_check(not p.active and not game.camera.focus_on and not game.poyraz.busy() and p.cur == null, "tren giderken yukleme iz birakmaz")
	_check(is_instance_valid(game.walker) and game.walker.visible and game.walker.controls_enabled, "yuklemeden sonra yuruyor")
	for s: String in ["ride_roar", "ride_clack", "ride_hum", "ride_bump", "ride_bell", "ride_ding", "ride_cork", "ride_release", "ride_sick", "ride_scream", "lunapark"]:
		if not Sfx.inst.lib.has(s):
			_check(false, "ses yok: %s" % s)
	_check(game.achievements.value("yildirim_rekor") > 0.0, "basarim olcusu")


# ---------------------------------------------------------------- görüntü

func _cam_at(from: Vector3, at: Vector3, fov := 55.0) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_cam.far = 1500.0
		game.add_child(_cam)
	_cam.fov = fov
	_cam.look_at_from_position(LunaparkSite.ORIGIN + from, LunaparkSite.ORIGIN + at)
	_cam.make_current()


func _save(name_: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://lunapark_shot_%s.png" % name_))
	print("[lunapark-test] goruntu %s" % name_)


func _shots() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--yalniz="):
			only = a.trim_prefix("--yalniz=")
	game.daynight.hours = 16.0
	await _walk_to(LunaparkSite.ORIGIN + Vector3(0, 0.1, -9.0))
	await _wait(1.5)
	if only == "" or only == "alan":
		await _site_shots()
	if only == "" or only == "surus":
		await _ride_shots()
	if only == "" or only == "odul":
		await _prize_shots()
	if only == "" or only == "gece":
		await _night_shots()


func _site_shots() -> void:
	game.hud.visible = false
	_cam_at(Vector3(-48, 40, 34), Vector3(4, 4, -40), 62.0)
	await _wait(0.6)
	await _save("01_genel")
	_cam_at(Vector3(5, 2.2, 14), Vector3(-1, 5.5, -20), 65.0)
	await _wait(0.3)
	await _save("02_kapi")
	_cam_at(Vector3(6, 2.4, -10), Vector3(-9, 2.4, -36), 70.0)
	await _wait(0.3)
	await _save("03_meydan")
	_cam_at(Vector3(-4, 2.2, -31), Vector3(-34, 2.0, -17), 65.0)
	await _wait(0.3)
	await _save("04_pist")
	_cam_at(Vector3(9, 2.6, -12), Vector3(24, 2.2, -22), 65.0)
	await _wait(0.3)
	await _save("05_at")
	_cam_at(Vector3(14, 2.0, -13), Vector3(19, 1.8, -4), 62.0)
	await _wait(0.3)
	await _save("06_poligon")
	_cam_at(Vector3(-4, 2.0, -5), Vector3(-14, 1.8, -10), 60.0)
	await _wait(0.3)
	await _save("07_gise")
	_cam_at(Vector3(30, 12, -36), Vector3(-10, 12, -80), 78.0)
	await _wait(0.3)
	await _save("08_ray")
	_cam_at(Vector3(33, 1.8, -8), Vector3(44, 16, -20), 75.0)
	await _wait(0.3)
	await _save("09_kule")
	game.hud.visible = true
	game.camera.take_view()


func _ride_shots() -> void:
	var s := game.city.lunapark
	game.camera.take_view()
	p.enter_now("tren")
	await _wait(1.0)
	await _save("10_istasyon")
	await _until(func() -> bool: return s.coaster.s > CoasterTrack.top_s - 14.0, 60.0)
	await _save("11_rampa")
	p.force = {"eller": true}
	for a: Array in [["12_dusus", CoasterTrack.top_s + 24.0], ["13_foto", CoasterTrack.top_s + 44.0], ["14_takla", (CoasterTrack.loop_s.x + CoasterTrack.loop_s.y) * 0.5 - 6.0], ["15_viraj", CoasterTrack.loop_s.y + 60.0]]:
		await _until(func() -> bool: return s.coaster.s > float(a[1]), 30.0)
		await _save(a[0])
	s.coaster.wide = true
	await _wait(1.6)
	await _save("16_disari")
	p.force = {}
	await _until(func() -> bool: return not p.active, 60.0)
	await _wait(1.2)
	await _save("17_kart")
	p.card_t = 0.0
	p.enter_now("kule")
	p.force = {"eller": true}
	await _until(func() -> bool: return s.tower.state == "dur", 40.0)
	await _save("20_kule_tepe")
	await _until(func() -> bool: return s.tower.state == "dus" and s.tower.y < 26.0, 10.0)
	await _save("21_kule_dusus")
	s.tower.wide = true
	await _wait(0.5)
	await _save("22_kule_disari")
	p.force = {}
	p.finish()
	p.enter_now("pist")
	await _wait(1.2)
	await _save("23_pist_say")
	s.rink.drive = Vector2(0.15, 1.0)
	await _until(func() -> bool: return s.rink.state == "oyun", 4.0)
	await _wait(4.0)
	await _save("24_pist")
	await _wait(5.0)
	await _save("25_pist2")
	s.rink.drive = Vector2.INF
	p.finish()
	p.enter_now("poligon")
	await _wait(2.0)
	s.gallery.aim = Vector2(0.12, -0.02)
	s.gallery.fire_now = true
	await _wait(0.12)
	await _save("26_poligon")
	await _wait(2.0)
	await _save("27_poligon2")
	p.finish()
	p.enter_now("at")
	await _wait(3.0)
	await _save("28_at")
	p.finish()
	await _wait(0.3)


func _prize_shots() -> void:
	game.camera.take_view()
	p.tickets = 640
	await _walk_to(_spot("gise") + Vector3(0.2, 0.1, 0.3))
	game.camera.yaw = PI * 0.5
	await _tap("talk")
	await _wait(0.6)
	await _save("30_gise")
	p.buy(1)
	p.buy(2)
	p.buy(4)
	p.open = false
	await _wait(0.4)
	game.hud.visible = false
	var at := game.walker.global_position - LunaparkSite.ORIGIN
	_cam_at(at + Vector3(2.2, 1.7, 2.0), at + Vector3(0, 1.2, 0), 50.0)
	await _wait(0.4)
	await _save("31_oduller")
	_cam_at(at + Vector3(-1.2, 1.7, -2.6), at + Vector3(0, 1.2, 0), 50.0)
	await _wait(0.3)
	await _save("32_oduller2")
	game.hud.visible = true
	game.camera.take_view()
	await _walk_to(p.car.global_position + Vector3(0, 0.2, -1.6))
	await _tap("interact")
	await _until(func() -> bool: return game.in_car(), 5.0)
	await _wait(1.5)
	await _save("33_araba")
	Input.action_press("accelerate")
	await _wait(3.0)
	await _save("34_araba2")
	var v := game.player
	var o := v.global_position - LunaparkSite.ORIGIN
	Input.action_release("accelerate")
	Input.action_press("handbrake")
	await _wait(2.0)
	o = v.global_position - LunaparkSite.ORIGIN
	_cam_at(o - v.global_basis.z * 3.0 + v.global_basis.x * 2.2 + Vector3(0, 1.1, 0), o + Vector3(0, 0.1, 0), 45.0)
	await _wait(0.3)
	await _save("35_araba_yakin")
	Input.action_release("handbrake")


func _night_shots() -> void:
	game.daynight.hours = 21.8
	await _walk_to(LunaparkSite.ORIGIN + Vector3(0, 0.1, -9.0))
	game.hud.visible = false
	_cam_at(Vector3(-48, 40, 34), Vector3(4, 4, -40), 62.0)
	await _wait(1.0)
	await _save("40_gece_genel")
	_cam_at(Vector3(5, 2.2, 14), Vector3(-1, 5.5, -20), 65.0)
	await _wait(0.4)
	await _save("41_gece_kapi")
	_cam_at(Vector3(6, 2.4, -10), Vector3(-9, 2.4, -36), 70.0)
	await _wait(0.4)
	await _save("42_gece_meydan")
	_cam_at(Vector3(9, 2.6, -12), Vector3(24, 2.2, -22), 65.0)
	await _wait(0.4)
	await _save("43_gece_at")
	game.hud.visible = true
	game.camera.take_view()
