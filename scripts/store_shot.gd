extends Node
## --magaza-shot: mağaza sayfaları için görüntüler (karakter tasarımı, yumruk dövüşü, dövüş kulübü, araca
## tutunma). Lisansı belirsiz ağaçlar kapalıdır (main.gd). Pencereli çalıştırın:
##   godot --path . --resolution 1920x1080 --fixed-fps 60 -- --magaza-shot

var game: Game
var _cam: Camera3D
var _cars: Array[Vehicle] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://magaza_shot_%s.png" % name))
	print("[magaza] goruntu: %s" % name)


func _look(from: Vector3, at: Vector3, fov: float) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		game.add_child(_cam)
		_cam.top_level = true
		_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.fov = fov
	_cam.look_at_from_position(from, at)
	_cam.make_current()


func _stand(p: Vector3) -> OnFoot:
	if game.in_car():
		game._exit_car(true)
	var w := game.walker
	w.health = 100.0
	w.velocity = Vector3.ZERO
	w.global_position = p
	w.reset_physics_interpolation()
	game.arsenal.current = -1
	game.camera.yaw = 0.0
	w._visual.rotation.y = 0.0
	return w


func _ped(p: Vector3, brave: bool, face: Vector3, seed_ := 0) -> Pedestrian:
	var h: Pedestrian = game.peds._make(Vector2i.ZERO, 0, 1)
	var s := h.look_seed + seed_ * 11 * 7
	while (absi(s / 11) % 100 < int(Brawl.BRAVE * 100.0)) != brave:
		s += 11
	h.look_seed = s
	game.peds._add(h, p)
	h._resnap()
	h.post(face)
	return h


func _car(type: String, at: Vector3, color: Color) -> Vehicle:
	var v := Vehicle.new()
	v.configure(type, true)
	v.body_color = color
	v.position = at + Vector3.UP * 0.75
	v.rotation.y = -PI * 0.5  # +X yönüne
	game.add_child(v)
	v.reset_physics_interpolation()
	_cars.append(v)
	return v


func _drive(v: Vehicle, speed: float, t: float) -> void:
	var v0 := v.linear_velocity.x
	for i in int(t * 60.0):  # yavaş hızlanır: üstündeki düşmesin
		v.linear_velocity = Vector3(minf(v0 + i * 0.07, speed), v.linear_velocity.y, 0.0)
		await get_tree().physics_frame


func _run() -> void:
	await _wait(0.8)
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	game.wanted.process_mode = Node.PROCESS_MODE_DISABLED
	game.hud.visible = false
	game.daynight.rate = 0.0
	if OS.get_cmdline_user_args().has("--firar"):  # yalnızca Firar
		await _prison()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--lunapark"):  # yalnızca Lunapark
		await _lunapark()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--futbol"):  # yalnızca Halı Saha
		await _football()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--tir"):  # yalnızca Ağır Yük
		await _haul()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--firtina"):  # yalnızca Fırtına Avcısı
		await _storm()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--magara"):  # yalnızca mağaralar ve yol arkadaşı
		await _caves()
		await _buddy_ride()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--kayak"):  # yalnızca Karçam Kayak Merkezi
		await _ski()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--dalis"):  # yalnızca Derin Mavi
		await _dive()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--arena"):  # yalnızca Hurda Arenası
		await _derby()
		get_tree().quit()
		return
	await _seaplane()
	if OS.get_cmdline_user_args().has("--ucak"):  # yalnızca deniz uçağı
		get_tree().quit()
		return
	await _surf()
	await _punch()
	await _ring()
	if not OS.get_cmdline_user_args().has("--menusuz"):
		await _design()
	get_tree().quit()


func _surf() -> void:
	game.daynight.hours = 17.2
	var at := game.city.lane_point(Vector2i(7, 7), Vector2i(8, 7), 20.0)
	for k: Array in [["taxi", Color(0.95, 0.75, 0.1), "back", "arka"], ["pickup", Color(0.2, 0.45, 0.7), "top", "ust"]]:
		var v := _car(k[0], at, k[1])
		await _wait(0.4)
		_stand(v.global_transform * Vector3(0.0, -0.4, v.len_half() + 0.9))
		await _wait(0.2)
		game.surf.start(v, k[2])
		await _wait(0.7)
		await _drive(v, 14.0, 4.2)
		for i in 5:
			v.linear_velocity = Vector3(14.0, v.linear_velocity.y, 0.0)
			var b := v.get_global_transform_interpolated()
			_look(b * Vector3(-3.4, 0.9, 5.4), b * Vector3(0.3, 0.9, 0.6), 48.0)
			await get_tree().process_frame
		await _save("tutunma_" + String(k[3]))
		for i in 5:
			v.linear_velocity = Vector3(14.0, v.linear_velocity.y, 0.0)
			var b := v.get_global_transform_interpolated()
			_look(b * Vector3(3.6, 1.5, -5.2), b * Vector3(0.0, 1.1, 0.4), 50.0)
			await get_tree().process_frame
		await _save("tutunma_%s_on" % String(k[3]))
		game.surf.finish("birakti")
		v.queue_free()


func _punch() -> void:
	game.daynight.hours = 16.8
	var at: Vector3 = game.city.safe_point(game.city.lane_point(Vector2i(8, 7), Vector2i(9, 7), 25.0), true) + Vector3.UP * 0.05
	var w := _stand(at)
	var p := _ped(at + Vector3(0, 0, -1.4), true, Vector3.BACK, 3)
	var fans: Array[Pedestrian] = []
	var spots := [Vector3(-5.6, 0, -3.4), Vector3(-6.4, 0, -1.6), Vector3(-6.0, 0, 0.8), Vector3(-5.0, 0, -5.2)]
	for i in spots.size():
		var to: Vector3 = Vector3(0, 0, -0.7) - spots[i]
		fans.append(_ped(at + spots[i], false, to.normalized(), i * 2 + 1))
	await _wait(0.5)
	for i in fans.size():
		fans[i].set_emote("yes" if i % 2 == 0 else "no")
	for k in 3:
		while game.brawl._cd > 0.0:
			await get_tree().physics_frame
		game.brawl.punch()
		await _wait(0.12)
		var mid := (w.global_position + p.global_position) * 0.5
		_look(mid + Vector3(2.9, 1.45, 0.75), mid + Vector3(-0.5, 1.0, 0.0), 46.0)
		await get_tree().process_frame
		await _save("yumruk_%d" % k)
	for f in fans:
		f.queue_free()
	p.queue_free()
	game.peds.peds.clear()


func _ring() -> void:
	game.daynight.hours = 15.2
	var c := game.club
	if c.marker == null:
		print("[magaza] ring yok")
		return
	var w := _stand(c.marker.global_position + Vector3.UP * 0.1)
	await _wait(0.4)
	c.start(4)
	while c._count > 0.0:
		await get_tree().physics_frame
	var man := c.man
	game.brawl.force_guard = true
	for i in 8:
		await _wait(0.45)
		w.health = 100.0
		var to := man.global_position - w.global_position
		game.camera.yaw = atan2(-to.x, -to.z)
		if i == 4:
			game.brawl.force_guard = false
		if i >= 4:
			game.brawl.punch()
			await _wait(0.12)
		var mid := (w.global_position + man.global_position) * 0.5
		var side := (to * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)
		_look(mid + side * 3.4 + Vector3.UP * 1.6, mid + Vector3.UP * 0.95, 48.0)
		await get_tree().process_frame
		await _save("ring_%d" % i)
	c.reset()


func _design() -> void:
	if _cam:
		_cam.queue_free()
		_cam = null
	game.enter_menu()
	await _wait(1.0)
	game.menu._open("karakter")
	await _wait(1.5)
	await _save("karakter_0")
	for i in [1, 2, 3]:
		game.menu._editor._step(1, "hazir")
		await _wait(1.0)
		await _save("karakter_%d" % i)


# ---------------------------------------------------------------- deniz uçağı

func _plane(at: Vector3, dir: Vector3, spd: float, power: float) -> Vehicle:
	game.apply_state({"aracta": true, "arac_tur": "ucak", "arac_renk": Color(0.95, 0.72, 0.1), "para": 9000,
		"arac_konum": game.air.seaplanes.spot_xf(0), "hava_isleri": {"lisans": true}})
	await _wait(0.6)
	game.hud.visible = false
	var v := game.player
	v.place(Transform3D(Basis.looking_at(dir.normalized()), at))
	(v.air as PlaneRig).launch(spd, power)
	return v


## Uçağı t sn uçurur; kamera uçağa göre from'dan at'e bakar.
func _follow(v: Vehicle, t: float, from: Vector3, at: Vector3, fov: float) -> void:
	var e := 0.0
	while e < t:
		var b := v.get_global_transform_interpolated()
		_look(b * from, b * at, fov)
		await get_tree().process_frame
		e += get_process_delta_time()


func _seaplane() -> void:
	var sea := City.SEA_X
	game.daynight.hours = 9.5
	# kalkış: arkada şehir ve liman
	var v: Vehicle = await _plane(Vector3(sea + 330.0, PlaneRig.FLOAT, 60.0), Vector3(-0.35, 0, -1), 20.0, 1.0)
	(v.air as PlaneRig).aloft = false
	await _follow(v, 0.9, Vector3(9.5, 1.0, -9.0), Vector3(-1.0, 0.6, 0.5), 52.0)
	await _save("ucak_su_0")
	Input.action_press("handbrake")
	await _follow(v, 0.55, Vector3(9.5, 0.4, -9.0), Vector3(-1.0, 0.6, 0.5), 52.0)
	await _save("ucak_su_1")
	Input.action_release("handbrake")
	# yanardağın üstünde yatarak dönüş
	for k: Array in [[Vector3(1660, 58, 60), Vector3(1, 0, 0.25), "steer_right", Vector3(-9.0, 4.0, 11.0)], [Vector3(1690, 62, 190), Vector3(1, 0, -0.5), "steer_left", Vector3(8.0, 4.5, 12.0)]]:
		v = await _plane(k[0], k[1], 48.0, 0.85)
		await _follow(v, 0.4, k[3], Vector3(0, 0.5, -4.0), 58.0)
		Input.action_press(k[2])
		await _follow(v, 0.7, k[3], Vector3(0, 0.5, -4.0), 58.0)
		await _save("ucak_ada_" + String(k[2]))
		Input.action_release(k[2])
	# posta: çuval hedefe süzülürken
	for a: int in [2, 3]:
		var mail := game.air.mail
		var p: Vector3 = AirMail.ADDRESSES[a][0]
		var dir := Vector3(1, 0, -0.35).normalized() if a == 2 else Vector3(0.6, 0, -1).normalized()
		v = await _plane(Vector3(p.x, 44, p.z) - dir * 175.0, dir, 40.0, 0.65)
		mail.start(0)
		mail.stops[0] = {"pos": Vector3(p.x, mail.ground(p), p.z), "ad": AirMail.ADDRESSES[a][1], "pay": 300}
		mail._place()
		var cam := [Vector3(7.0, 6.5, 13.0), Vector3(-0.5, -4.0, -8.0)]
		for q in 600:
			var hit := AirMail.predict(mail.drop_from(v), v.linear_velocity, mail.stops[0].pos.y)
			if Vector2(hit.x - p.x, hit.z - p.z).length() < 4.0:
				break
			await _follow(v, 0.01, cam[0], cam[1], 60.0)
		mail.drop(v)
		for n in 3:
			await _follow(v, 0.4, cam[0], cam[1], 60.0)
			await _save("ucak_posta_%d_%d" % [a, n])
		mail.stop("")
	game.hud.visible = false


# ---------------------------------------------------------------- Hurda Arenası

## Aracı sahaya koyup dir yönünde spd hızla (m/sn) salar; konumlar arenanın ortasına göredir.
func _throw(v: Vehicle, at: Vector3, dir: Vector3, spd: float) -> void:
	var d := dir.normalized()
	v.place(Transform3D(Basis.looking_at(d), ArenaSite.CENTER + at + Vector3.UP * 0.45))
	v.linear_velocity = d * spd
	v.angular_velocity = Vector3.ZERO
	v.reset_physics_interpolation()


func _derby() -> void:
	var c := ArenaSite.CENTER
	var d := game.derby
	game.apply_state({"aracta": true, "arac_tur": "sport", "arac_renk": Color(0.85, 0.08, 0.07), "para": 9000,
		"arac_konum": Transform3D(Basis.IDENTITY, ArenaSite.MARKER + Vector3.UP * 0.6), "derbi": {"lig": 3}})
	await _wait(0.6)
	d.level = 3
	d.enter_now(3, 0)
	while d.state != "mac":
		await get_tree().process_frame
	await _wait(1.2)
	game.hud.visible = false
	for ch in d.car.get_children():
		if ch is PlayerController:
			ch.set_physics_process(false)
	d.site().cheer(1.0)
	var boss: Vehicle
	var r: Array = []
	for x: Dictionary in d.rivals:
		if x.name == "BULDOZER":
			boss = x.car
		else:
			r.append(x.car)
	var hold := func(on: bool) -> void:
		for x: Dictionary in d.rivals:
			x.ai.held = on
	# yandan çarpma: arkada tribün ve skor panosu
	for k in 2:
		game.daynight.hours = 14.0
		hold.call(true)
		_throw(r[0], Vector3(2.5, 0, 6), Vector3(0.15, 0, 1), 1.0)
		_throw(d.car, Vector3(-8, 0, 5.2), Vector3(1, 0, 0.04), 21.0)
		_throw(boss, Vector3(19, 0, 12), Vector3(-1, 0, -0.3), 11.0)
		_throw(r[1], Vector3(-13, 0, 14), Vector3(1, 0, -0.3), 12.0)
		_throw(r[2], Vector3(11, 0, 19), Vector3(-1, 0, 0), 8.0)
		_throw(r[3], Vector3(-6, 0, 19), Vector3(1, 0, 0.1), 7.0)
		if k == 0:
			_look(c + Vector3(-1.5, 1.1, -2.6), c + Vector3(1.0, 1.55, 6), 58.0)
		else:
			_look(c + Vector3(7.8, 1.3, -1.2), c + Vector3(0.6, 1.3, 6), 52.0)
		for n in 6:
			await _wait(0.28 if n == 0 else 0.07)
			d.site().cheer(1.0)
			await _save("arena_vurus_%d_%d" % [k, n])
	# Buldozer kovalıyor
	game.daynight.hours = 15.5
	for k in 2:
		hold.call(true)
		_throw(d.car, Vector3(0, 0, -9), Vector3(0.1, 0, 1), 15.0)
		_throw(boss, Vector3(4.2 if k == 0 else -4.4, 0, -16.5), Vector3(-0.08 if k == 0 else 0.14, 0, 1), 17.5)
		_throw(r[0], Vector3(11, 0, -13), Vector3(-0.3, 0, 1), 12.0)
		_throw(r[1], Vector3(-10, 0, -14), Vector3(0.3, 0, 1), 12.0)
		_throw(r[2], Vector3(20, 0, -6), Vector3(-1, 0, -0.1), 6.0)
		_throw(r[3], Vector3(-20, 0, -5), Vector3(1, 0, -0.2), 6.0)
		_look(c + Vector3(-2.4 if k == 0 else 3.4, 0.9, 4.0), c + Vector3(1.0 if k == 0 else -0.6, 2.1, -6), 60.0)
		for n in 6:
			await _wait(0.26 if n == 0 else 0.07)
			d.site().cheer(1.0)
			await _save("arena_buldozer_%d_%d" % [k, n])
	# gece: ortada kapışma
	game.daynight.hours = 21.5
	hold.call(true)
	_throw(r[1], Vector3(1, 0, 3), Vector3(1, 0, 0.3), 2.0)
	_throw(d.car, Vector3(-4, 0, -7), Vector3(0.45, 0, 1), 15.0)
	_throw(boss, Vector3(13, 0, 8), Vector3(-1, 0, -0.4), 12.0)
	_throw(r[0], Vector3(-9, 0, 9), Vector3(1, 0, -0.5), 11.0)
	_throw(r[2], Vector3(12, 0, -3), Vector3(-1, 0, 0.5), 10.0)
	_throw(r[3], Vector3(-13, 0, 1), Vector3(1, 0, 0.2), 9.0)
	_look(c + Vector3(-9.5, 3.4, -10.5), c + Vector3(1.0, 1.3, 4.5), 62.0)
	for n in 8:
		await _wait(0.3 if n == 0 else 0.12)
		d.site().cheer(1.0)
		await _save("arena_gece_%d" % n)


# ---------------------------------------------------------------- Derin Mavi

## Takımlı dalgıcı C'ye göre p noktasına koyar; yön: gideceği yer (C'ye göre). Oyunun kamerası yönü, _look kareyi belirler.
func _dive_to(p: Vector3, to: Vector3, hour: float) -> OnFoot:
	for a in ["accelerate", "sprint"]:
		Input.action_release(a)
	var d := game.sea.dive
	game.apply_state({"aracta": false, "para": 9000, "saat": hour, "yaya_konum": DiveSite.C + Vector3(20, -0.9, -40),
		"deniz": {"dalis": {"takim": 1, "tanitim": true}}})
	await _wait(0.5)
	game.hud.visible = false
	var w := game.walker
	d.begin(w)
	d.calm = 9999.0
	w._dive_t = 0.8
	w.global_position = DiveSite.C + p
	var dir := (to - p).normalized()
	game.camera.yaw = atan2(-dir.x, -dir.z)
	game.camera._pitch = clampf(asin(dir.y) / 1.2 - 0.22, -1.1, 1.0)
	w._visual.rotation.y = game.camera.yaw
	w.velocity = dir * 3.5
	w.reset_physics_interpolation()
	Input.action_press("accelerate")
	return w


## Kamera dalgıçla birlikte gider; from/at dalgıcın ortasına göredir.
func _dive_shots(name: String, w: OnFoot, from: Vector3, at: Vector3, fov: float, first: float, count: int, each := Callable()) -> void:
	var t := 0.0
	var next := first
	var n := 0
	while n < count:
		var c := w.global_position + Vector3.UP * 0.9
		_look(c + from, c + at, fov)
		await get_tree().process_frame
		t += 1.0 / 60.0
		if each.is_valid():
			each.call(t)
		if t >= next:
			next += 0.3
			await _save("dalis_%s_%d" % [name, n])
			n += 1


func _dive() -> void:
	var d := game.sea.dive
	# batığa doğru: dalgıç önde, gemi arkada
	var w: OnFoot = await _dive_to(Vector3(-13, -14.0, -13), Vector3(4, -19.0, 4), 12.0)
	await _dive_shots("batik_a", w, Vector3(-3.0, 1.1, -3.4), Vector3(1.6, -0.6, 2.6), 62.0, 1.1, 4)
	w = await _dive_to(Vector3(-7, -17.0, -16), Vector3(-1, -18.5, 20), 12.0)
	await _dive_shots("batik_b", w, Vector3(-3.6, 0.5, -1.2), Vector3(2.6, -0.2, 2.6), 64.0, 1.1, 4)
	# köpekbalığı: dalgıcın omzundan, üstüne gelirken
	for k in 2:
		w = await _dive_to(Vector3(-22, -11.5, -14), Vector3(-14, -12.0, 4), 12.0)
		var s := d.sharks[0]
		var o := d.sharks[1]
		var go := Vector3(8, -0.5, 18).normalized()
		var side := go.cross(Vector3.UP)
		await _wait(0.5)
		Input.action_release("accelerate")
		s.position = w.global_position + go * 15.0 + side * 3.0 + Vector3.UP * 2.6
		s.vel = -go * 8.0
		s.state = Shark.SALDIR
		s._left = 9.0
		d.hunter = s
		o.position = w.global_position + go * 24.0 - side * 9.0 + Vector3.UP * 3.0
		if k == 0:
			await _dive_shots("kopek_a", w, -go * 2.6 - side * 1.7 + Vector3.UP * 0.5, go * 8.0 + side * 0.9 + Vector3.UP * 1.0, 60.0, 0.35, 5)
		else:
			await _dive_shots("kopek_b", w, go * 1.2 - side * 4.6 + Vector3.UP * -0.3, go * 2.4 + side * 1.0 + Vector3.UP * 0.7, 66.0, 0.6, 5)
	# tapınak ve balıklar
	w = await _dive_to(Vector3(-37, -14.6, 6), Vector3(-40, -15.4, 26), 12.0)
	await _dive_shots("tapinak", w, Vector3(3.2, 0.9, -3.4), Vector3(-1.6, 0.0, 3.6), 64.0, 1.1, 4)
	# yosun ormanı
	w = await _dive_to(Vector3(38, -11.0, -8), Vector3(60, -11.0, 2), 12.0)
	await _dive_shots("yosun", w, Vector3(3.8, 0.4, 2.2), Vector3(-1.4, 0.2, -1.8), 60.0, 1.1, 3)
	# gece, fener ışığında batık
	w = await _dive_to(Vector3(-9, -17.0, -20), Vector3(2, -20.0, 0), 23.0)
	await _dive_shots("gece", w, Vector3(-2.6, 1.2, -3.2), Vector3(1.6, -0.7, 3.0), 62.0, 1.1, 3)
	Input.action_release("accelerate")


# ---------------------------------------------------------------- Karçam Kayak Merkezi

## Pistin t noktasına, yana side kayık, v hızıyla inen kayakçı (kind 1: snowboard).
func _ski_to(t: float, side: float, v: float, kind: int, hour := 11.0) -> OnFoot:
	var ski := game.poyraz.ski
	game.apply_state({"aracta": false, "para": 9000, "saat": hour, "yaya_konum": SkiSite.at(t, side) + Vector3.UP * 0.1,
		"poyraz": {"kayak": {"takim": [true, true], "tanitim": true}}})
	await _wait(0.6)
	game.hud.visible = false
	for m: WorldMarker in ski.marks:
		m.label = ""
	ski.put_on(kind)
	var w := game.walker
	var d := SkiSite.down_dir(w.global_position.z)
	w.ski_face(atan2(-d.x, -d.z))
	w.velocity = d * v
	return w


## Pistin ortasından side kadar yanda, d metre ilerideki noktaya döner.
func _ski_steer(w: OnFoot, d: float, side: float, push := 0.0) -> void:
	var to := SkiSite.at(SkiSite.t_of(w.global_position.z - d), side) - w.global_position
	var err := wrapf(atan2(-to.x, -to.z) - w.ski_heading(), -PI, PI)
	w.auto_input = Vector2(clampf(-err * 3.2, -1.0, 1.0), push)


## Kamera kayakçıyla gider; from/at iniş yönüne göredir (x sağ, y yukarı, z ileri).
func _ski_shots(name: String, w: OnFoot, from: Vector3, at: Vector3, fov: float, first: float, count: int, each: Callable, gap := 0.2) -> void:
	var t := 0.0
	var next := first
	var n := 0
	while n < count:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		each.call(t)
		var f := SkiSite.down_dir(w.global_position.z)
		var r := f.cross(Vector3.UP)
		var c := w.global_position + Vector3.UP
		var cam := c + r * from.x + Vector3.UP * from.y + f * from.z
		cam.y = maxf(cam.y, Lands.hill_y(cam.x, cam.z) + 0.5)
		_look(cam, c + r * at.x + Vector3.UP * at.y + f * at.z, fov)
		if t >= next:
			next += gap
			await _save("kayak_%s_%d" % [name, n])
			n += 1


func _ski() -> void:
	var ski := game.poyraz.ski
	var w: OnFoot
	# çığ: önde kaçan kayakçı, arkasında kar duvarı
	for k in 2:
		w = await _ski_to(0.34, 0.0, 19.0, k)
		ski.mode = "cig"
		ski.slide.start()
		ski.slide.front = SkiSite.TOP_Z - w.global_position.z - 21.0
		ski.slide.speed = 19.0
		await _ski_shots("cig_%s" % ["a", "b"][k], w, [Vector3(1.6, 0.2, 5.2), Vector3(-3.4, 0.5, 4.6)][k], [Vector3(-0.6, 1.5, -6.0), Vector3(1.2, 1.3, -6.0)][k], 62.0, 1.2, 5,
			func(t: float) -> void: _ski_steer(w, 16.0, 5.0 * sin(t * 2.0), -0.5))
		ski.mode = ""
		ski.slide.clear()
	# rampadan atlayış: aşağıda kasaba
	for k in 3:
		var no := [4, 4, 2][k] as int
		w = await _ski_to(0.6, 0.0, 0.0, [1, 0, 1][k])
		var xf := SkiSite.kicker_xf(no)
		var foot := xf * Vector3(0, 0, 11.0)
		w.global_position = Vector3(foot.x, Lands.hill_y(foot.x, foot.z) + 0.03, foot.z)
		w.velocity = -xf.basis.z * 20.0
		w._ski_n = xf.basis.y
		w.ski_face(atan2(xf.basis.z.x, xf.basis.z.z))
		w.reset_physics_interpolation()
		await _ski_shots("atla_%s" % ["a", "b", "c"][k], w, [Vector3(2.4, -0.9, -3.6), Vector3(-3.0, -0.8, -3.0), Vector3(3.6, -1.2, 2.6)][k], [Vector3(-0.8, 0.5, 6.0), Vector3(1.2, 0.5, 6.0), Vector3(-0.6, 0.6, -1.0)][k], 66.0, 0.95, 6,
			func(_t: float) -> void:
				w.auto_input = Vector2(1.0 if k != 1 else 0.0, 1.0 if k == 1 else 0.0) if w.ski_air and w._ski_air_t < 0.75 else Vector2.ZERO
				w.ski_auto = {"grab": w.ski_air}, 0.14)
		w.ski_auto = {}
	# slalom: kapıya yatan kayakçı
	for k in 2:
		w = await _ski_to(0.30, 0.0, 15.0, k)
		await _ski_shots("slalom_%s" % ["a", "b"][k], w, [Vector3(-2.6, 0.0, 4.0), Vector3(2.4, 0.9, -4.4)][k], [Vector3(0.6, 0.3, -2.0), Vector3(-0.4, 0.2, 5.0)][k], 60.0, 0.5, 8,
			func(t: float) -> void: w.auto_input = Vector2(0.95 * signf(sin(t * 3.4)), 0.0), 0.25)
	# telesiyej
	w = await _ski_to(0.99, 0.0, 0.0, 0)
	ski.take_off()
	w.global_position = ski.lift.board_at()
	await _wait(0.2)
	ski.lift.board()
	ski.lift.s0 += 150.0
	await _wait(0.8)
	await _ski_shots("telesiyej", w, Vector3(2.6, 1.0, -3.6), Vector3(-0.8, 0.0, 5.0), 64.0, 0.5, 3, func(_t: float) -> void: pass, 0.6)


# ---------------------------------------------------------------- mağaralar, yol arkadaşı

## Mağaranın merkez çizgisinde i. halkadan ilerideki noktaya bakan oyuncu.
func _cave_at(k: int, i: int, ahead := 4) -> OnFoot:
	var line: Array = CaveSite.data[k].yol
	var w := _stand((line[i][0] as Vector3) + Vector3.UP * 0.25)
	var d: Vector3 = line[mini(i + ahead, line.size() - 1)][0] - line[i][0]
	game.camera.yaw = atan2(-d.x, -d.z)
	w._visual.rotation.y = game.camera.yaw
	return w


## Yürürken çeker; from/at oyuncuya göredir (x sağ, y yukarı, z ileri).
func _cave_shots(name: String, w: OnFoot, from: Vector3, at: Vector3, fov: float, first: float, count: int, walk := true) -> void:
	var f := Vector3.FORWARD.rotated(Vector3.UP, game.camera.yaw)
	var r := f.cross(Vector3.UP)
	var n := 0
	for i in int(first * 60.0) + count * 14:
		w.auto_input = Vector2(0, -1) if walk else Vector2.ZERO
		var c := w.global_position
		_look(c + r * from.x + Vector3.UP * from.y + f * from.z, c + r * at.x + Vector3.UP * at.y + f * at.z, fov)
		await get_tree().physics_frame
		if i >= int(first * 60.0) and (i - int(first * 60.0)) % 14 == 0:
			await _save("magara_%s_%d" % [name, n])
			n += 1
	w.auto_input = Vector2.ZERO


func _caves() -> void:
	game._exit_car(true)
	game.daynight.hours = 11.0
	var c := game.poyraz.caves
	var w: OnFoot
	await _wait(0.4)
	# Kristal Mağarası: önde büyük kristal, arkada yürüyen oyuncu
	for i in [3, 4, 6]:
		var g: Vector3 = CaveSite.data[2].kristal[i]
		var line: Array = CaveSite.data[2].yol
		var near := 0
		for q in line.size():
			if (line[q][0] as Vector3).distance_to(g) < (line[near][0] as Vector3).distance_to(g):
				near = q
		w = _cave_at(2, maxi(near - 1, 2))
		var mid: Vector3 = line[near][0]
		var side := ((g - mid) * Vector3(1, 0, 1)).normalized()
		var fwd: Vector3 = line[near][1]
		_look(g - side * 0.5 + fwd * 3.6 + Vector3.UP * 0.8, g.lerp(mid, 0.42) - fwd * 0.6 + Vector3.UP * 1.25, 66.0)
		await _wait(1.6)
		await _save("magara_kristal_%d" % i)
	# Buz Mağarası: büyük oda
	for i: int in [17, 25, 58]:
		w = _cave_at(1, i)
		await _cave_shots("buz_%d" % i, w, Vector3(1.5, 1.5, -4.6), Vector3(-0.6, 2.1, 5.0), 68.0, 1.4, 2)
	# yarasalar: ağza koşan oyuncunun üstünden
	for k: int in [0, 2]:
		c._roost(k)
		w = _cave_at(k, c._roost_ring(k) - 6, -4)
		await _wait(1.2)
		c._roost(k)
		c.scare(k)
		await _cave_shots("yarasa_%d" % k, w, Vector3(0.9, 0.7, 3.4), Vector3(-0.2, 2.5, -4.0), 78.0, 0.75, 8)
	# sandık
	var box: Vector3 = CaveSite.data[1].sandik
	var bak: Vector3 = CaveSite.data[1].bak
	w = _stand(box + bak * 1.7 + bak.cross(Vector3.UP) * 0.5 + Vector3.UP * 0.25)
	w._visual.rotation.y = atan2(bak.x, bak.z)
	game.camera.yaw = w._visual.rotation.y
	_look(box + bak * 3.3 + bak.cross(Vector3.UP) * -1.9 + Vector3.UP * 1.8, box + bak * 0.5 + Vector3.UP * 0.75, 55.0)
	await _wait(1.4)
	c.open_chest(1)
	await _wait(1.3)
	await _save("magara_sandik")
	# ağız: Buz Mağarası'na giren araba
	game.walker.queue_free()
	game.walker = null
	var m := CaveSite.mouth(1)
	var d := CaveSite.dir(1)
	var p := m - d * 26.0
	game._spawn_player_car(Transform3D(Basis.looking_at(d, Vector3.UP), Vector3(p.x, Lands.hill_y(p.x, p.z) + 0.8, p.z)), Color(0.8, 0.12, 0.1))
	await _wait(1.0)
	var r := CaveSite.right(1)
	for i in 5:
		game.player.linear_velocity = d * 7.0
		_look(m - d * 24.0 + r * 5.5 + Vector3.UP * 3.0, m - d * 3.0 + Vector3.UP * 2.6, 52.0)
		await _wait(0.35)
		await _save("magara_agiz_%d" % i)


## Motosikletin arkasında oturan yol arkadaşı, akşamüstü caddede.
func _buddy_ride() -> void:
	game.daynight.hours = 18.2
	game.player.queue_free()
	var xf := Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), game.city.lane_point(Vector2i(6, 7), Vector2i(7, 7), 12.0) + Vector3.UP * 0.9)
	game._spawn_player_car(xf, Color(0.75, 0.1, 0.1), 100.0, false, null, "moto")
	var bike := game.player
	await _wait(2.5)
	var h := _ped(bike.global_position + bike.global_basis.x * 3.0 - Vector3.UP * 0.4, false, Vector3.LEFT)
	h.set_meta("kafadar_tip", "gaz")
	print("[magaza] davet: ", game.buddy.invite(h))
	for i in 600:
		await get_tree().physics_frame
		if game.buddy.state == "icinde":
			break
	print("[magaza] yolcu: ", game.buddy.state)
	for i in 100:
		bike.linear_velocity = Vector3(minf(i * 0.2, 14.0), bike.linear_velocity.y, 0.0)
		var c := bike.global_position
		_look(c + Vector3(3.6, 0.7, 2.6), c + Vector3(-0.3, 0.75, 0.0), 45.0)
		await get_tree().physics_frame
		if i >= 60 and i % 12 == 0:
			await _save("magara_motor_%d" % (i / 12))


# ---------------------------------------------------------------- Fırtına Avcısı

## Oyuncuyu p'de, dir'e bakan bir araca bindirir.
func _storm_car(type: String, p: Vector3, dir: Vector3, color: Color) -> Vehicle:
	if is_instance_valid(game.walker):
		game.walker.queue_free()
		game.walker = null
	var old := game.player if is_instance_valid(game.player) else null
	if old != null:
		old.collision_layer = 0
		old.collision_mask = 0
	game._spawn_player_car(Transform3D(Basis.looking_at(dir, Vector3.UP), p), color, 100.0, false, null, type)
	if old != null:
		old.queue_free()
	await _wait(0.5)
	game.hud.visible = false
	return game.player


func _funnel(where: String, level: int, at: Vector3) -> Tornado:
	var t := game.poyraz.storm.funnel
	t.start(where, level, 90.0)
	t.pinned = at
	t.strength = 1.0
	return t


## Aracı v hızıyla sürerken çeker; from/at araca göredir (x sağ, y yukarı, z geri).
func _storm_run(name: String, c: Vehicle, v: float, from: Vector3, at: Vector3, fov: float, first: float, count: int) -> void:
	var n := 0
	for i in int(first * 60.0) + count * 12:
		var f := -c.global_basis.z
		c.linear_velocity = Vector3(f.x * v, c.linear_velocity.y, f.z * v)
		var b := Transform3D(Basis.looking_at(Vector3(f.x, 0, f.z)), c.get_global_transform_interpolated().origin)
		_look(b * from, b * at, fov)
		await get_tree().physics_frame
		if i >= int(first * 60.0) and (i - int(first * 60.0)) % 12 == 0:
			await _save("firtina_%s_%d" % [name, n])
			n += 1


func _storm() -> void:
	var s := game.poyraz.storm
	s.wild = false
	s._layer.visible = false
	var z := Tornado.ROAD_Z
	var red := Color(0.78, 0.09, 0.07)
	game.daynight.hours = 12.5
	game.weather.set_state("saganak", true)
	# kaçış: hortum arkada, ölçüm takımlı araba kameraya doğru gelir
	var c := await _storm_car("pickup", Vector3(2860, 0.8, z + 3.4), Vector3.LEFT, red)
	s._equip(c)
	_funnel("yol", 4, Vector3(2925, 0, z - 9))
	await _wait(1.0)
	await _storm_run("kacis", c, 24.0, Vector3(-3.6, 1.1, -8.5), Vector3(1.2, 3.6, 4.0), 66.0, 0.5, 5)
	# kovalama: arkadan, hortuma doğru
	c = await _storm_car("pickup", Vector3(2780, 0.8, z + 3.4), Vector3.RIGHT, red)
	s._equip(c)
	_funnel("yol", 5, Vector3(2905, 0, z - 4))
	await _wait(1.0)
	await _storm_run("kovala", c, 20.0, Vector3(3.2, 2.0, 8.5), Vector3(-1.0, 6.5, -10.0), 70.0, 0.4, 5)
	s._strip()
	# uçan araçlar
	c = await _storm_car("sedan", Vector3(2897, 0.8, z + 3.4), Vector3.RIGHT, red)
	_car("pickup", Vector3(2901, 0, z - 6.0), Color(0.16, 0.32, 0.6))
	_car("taxi", Vector3(2899, 0, z + 6.0), Color(0.95, 0.72, 0.1))
	_funnel("yol", 4, Vector3(2905, 0, z))
	for i in 16:
		for k in 12:
			var p := c.get_global_transform_interpolated().origin
			_look(Vector3(2872, 3.4, z + 5.0), Vector3(2904, 2, z).lerp(p, 0.4) + Vector3.UP * 5.0, 58.0)
			await get_tree().physics_frame
		await _save("firtina_ucus_%d" % i)
	# su hortumu ve sürat teknesi
	game.daynight.hours = 13.0
	c = await _storm_car("motorboat", Vector3(1905, 0.3, 480), Vector3(-1, 0, 0.25).normalized(), red)
	_funnel("deniz", 4, Vector3(1968, 0, 455))
	await _wait(1.0)
	await _storm_run("deniz", c, 17.0, Vector3(-4.2, 1.5, -9.5), Vector3(1.6, 4.2, 4.0), 66.0, 0.6, 5)
	# gece, şimşek
	game.daynight.hours = 21.8
	c = await _storm_car("sport", Vector3(2850, 0.8, z + 3.4), Vector3.RIGHT, red)
	_funnel("yol", 5, Vector3(2935, 0, z - 5))
	await _wait(1.0)
	c.freeze = true
	for i in 3:
		game.weather._flash_t = 0.42
		_look(Vector3(2838 - i * 5, 2.2, z + 7.5), Vector3(2905, 21, z - 1), 66.0)
		await get_tree().physics_frame
		await get_tree().process_frame
		await _save("firtina_gece_%d" % i)
		await _wait(0.8)
	# istasyon
	game.daynight.hours = 12.0
	c = await _storm_car("pickup", Storm.START + Vector3.UP * 0.8, Vector3.RIGHT, red)
	s._equip(c)
	_funnel("yol", 3, Vector3(2800, 0, z - 20))
	await _wait(1.0)
	_look(Storm.START + Vector3(-11, 3.2, -5), Storm.STATION + Vector3(2, 4.5, -4), 66.0)
	await _wait(0.4)
	await _save("firtina_istasyon")


## Garda i. sıradaki dorseyi tırın arkasına bağlar, katarı xf'e (dorsenin yeri) taşır.
func _haul_rig(i: int, xf: Transform3D, color: Color) -> Vehicle:
	var t: Dorse = game.haul.parked["0:%d" % i]
	var b := t.global_basis
	var v := await _storm_car("tir", t.global_position - b * (Dorse.FIFTH - Dorse.PIN), -b.z, color)
	await _wait(0.5)
	if not game.haul.begin(t):
		print("ERROR: dorse baglanmadi")
	await get_tree().physics_frame
	v.trailer.global_transform = xf
	v.place(Transform3D(xf.basis, xf * (Dorse.PIN - Dorse.FIFTH) + Vector3.UP * 0.05))
	await _wait(0.9)
	return v


## Katar yolda gazla giderken çeker; from/at tıra göredir (x sağ, y yukarı, z geri).
func _haul_run(name: String, v: Vehicle, from: Vector3, at: Vector3, fov: float, first: float, count: int, each := Callable()) -> void:
	Input.action_press("accelerate", 1.0)
	var n := 0
	for i in int(first * 60.0) + count * 24:
		if each.is_valid():
			each.call()
		var o := v.get_global_transform_interpolated().origin
		_look(o + from, o + at, fov)
		await get_tree().physics_frame
		if i >= int(first * 60.0) and (i - int(first * 60.0)) % 24 == 0:
			await _save("tir_%s_%d" % [name, n])
			n += 1
	Input.action_release("accelerate")
	v.linear_velocity = Vector3.ZERO


func _haul() -> void:
	var h := game.haul
	var red := Color(0.78, 0.09, 0.07)
	var road := func(z: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(8.0 * City.BLOCK + 3.5, Dorse.GROUND, z))
	game.story.process_mode = Node.PROCESS_MODE_DISABLED
	h.done.assign([1, 1, 1, 1, 1])
	h._layer.visible = false
	for i in 5:
		h.put(0, i, i, 1 + i % 3)
	# tır garı: çekici ve beş dorse
	game.daynight.hours = 10.0
	await _storm_car("tir", HaulYard.spot(0, Vector3(3, 1.1, 25)), Vector3(0.75, 0, -1).normalized(), red)
	await _wait(1.2)
	for k: Array in [["gar_0", Vector3(13.5, 2.6, 17), Vector3(-12, 2.0, 38), 60.0], ["gar_1", Vector3(9, 4.6, 12), Vector3(-10, 0.6, 40), 58.0], ["gar_2", Vector3(-37, 2.4, 25), Vector3(-10, 2.4, 40), 58.0]]:
		_look(HaulYard.spot(0, k[1]), HaulYard.spot(0, k[2]), k[3])
		await _wait(0.3)
		await _save("tir_" + str(k[0]))
	# yolda: akaryakıt tankeri, öğleden sonra
	game.daynight.hours = 16.6
	var v := await _haul_rig(3, road.call(800.0), red)
	await _haul_run("yol", v, Vector3(-7.0, 1.4, -8.5), Vector3(0.6, 1.8, 5.0), 56.0, 5.0, 4)
	h.fail("")
	# değerli yük: yol kesenler, akşam
	game.daynight.hours = 18.1
	v = await _haul_rig(4, road.call(800.0), red)
	var foes: Array[Vehicle] = []
	for k: Array in [["pickup", Vector3(-4.2, 0, 13.0)], ["sedan", Vector3(4.4, 0, 19.0)]]:
		var c := _car(k[0], v.global_position + (k[1] as Vector3), Color(0.09, 0.08, 0.08))
		c.rotation.y = 0.0
		c.reset_physics_interpolation()
		foes.append(c)
	var chase := func() -> void:
		for i in 2:
			var want: Vector3 = v.global_position + [Vector3(-4.6, 0, 3.0), Vector3(3.6, 0, 17.0)][i]
			var d := want - foes[i].global_position
			foes[i].linear_velocity = Vector3(clampf(d.x, -3, 3), foes[i].linear_velocity.y, v.linear_velocity.z + clampf(d.z * 1.2, -7, 7))
			foes[i].angular_velocity = Vector3.ZERO
	await _haul_run("kasa", v, Vector3(-7.6, 2.2, -11.0), Vector3(-0.6, 1.4, 5.0), 60.0, 5.0, 4, chase)
	h.fail("")
	# perona geri yanaşma: soğuk zincir, Liman Antreposu
	game.daynight.hours = 11.0
	v = await _haul_rig(1, HaulYard.xf(2) * Transform3D(Basis(Vector3.UP, 0.2), Vector3(HaulYard.DOCK_X - 1.6, Dorse.GROUND, 30)), red)
	h.dest = 2
	await _wait(0.5)
	for k: Array in [["peron_0", Vector3(-7, 3.4, 16), Vector3(9, 1.8, 36), 60.0], ["peron_1", Vector3(23, 5.0, 14), Vector3(7, 1.6, 36), 58.0], ["peron_2", Vector3(-9, 7.5, 22), Vector3(11, 0.5, 36), 58.0]]:
		_look(HaulYard.spot(2, k[1]), HaulYard.spot(2, k[2]), k[3])
		await _wait(0.3)
		await _save("tir_" + str(k[0]))


# ---------------------------------------------------------------- Firar

func _jail(hour: float) -> void:
	var pr := game.prison
	Input.action_release("talk")
	game.daynight.hours = hour
	if pr.state != "bos":
		pr._end("test")
		pr._stash = {}
	game.game_state = "play"
	pr.arrest(3)
	await _wait(0.3)
	pr.picked = true
	game.hud.visible = false


func _inmate(p: Vector3, yaw: float) -> OnFoot:
	var w := game.walker
	w.global_position = p + Vector3.UP * 0.08
	w.velocity = Vector3.ZERO
	w.reset_physics_interpolation()
	game.camera.yaw = yaw
	w._visual.rotation.y = yaw
	return w


func _cell(x: int, y: int, h := 0.0) -> Vector3:
	return PrisonSite.spot(Vector2i(x, y)) + Vector3.UP * h


func _freeze_guards() -> void:
	for g in game.prison.guards:
		g.set_physics_process(false)
		g.sees_target = false


func _prison() -> void:
	var pr := game.prison
	var o := PrisonSite.CENTER
	game.weather.set_state("acik", true)
	if game.in_car():
		game._exit_car(true)
	await _wait(0.4)
	# ada: gündüz ve gece kuşbakışı
	await _jail(16.8)
	for i in Sea.MOORINGS.size():
		if Sea.MOORINGS[i][1] in PrisonSite.BERTHS:
			game.sea.spawn(i)
	await _wait(1.0)
	_look(o + Vector3(-62, 27, 52), o + Vector3(-2, 0, 3), 50.0)
	await _wait(0.3)
	await _save("firar_ada_0")
	_look(o + Vector3(70, 20, 34), o + Vector3(4, 1, -2), 50.0)
	await _wait(0.2)
	await _save("firar_ada_1")
	# Fitil'in kavgası: gardiyanlar başına toplanır, oyuncu sıvışır
	await _jail(12.0)
	var f: PrisonInmate = null
	for i in pr.inmates:
		if i.title == "Fitil":
			f = i
	var fp := f.global_position
	_inmate(fp + Vector3(3.0, 0, 1.8), -PI * 0.5)
	pr.distract(f)
	for n in 6:
		await _wait(1.1)
		_look(fp + Vector3(5.6, 1.7, 3.0), fp + Vector3(0.4, 1.05, 0.2), 55.0)
		await _wait(0.1)
		await _save("firar_kavga_%d" % n)
	# tünel: afişin arkasını kaşıkla kazar
	await _jail(12.0)
	_freeze_guards()
	pr.dig = 0.35
	pr.items.kasik = true
	_inmate(pr.site.center(PrisonSite.POSTER), -PI * 0.5)
	Input.action_press("talk")
	await _wait(1.2)
	game.hud.visible = false
	_look(_cell(29, 4, 1.7) + Vector3(0, 0, -0.6), _cell(32, 5, 0.95), 58.0)
	await _wait(0.2)
	await _save("firar_kaz")
	Input.action_release("talk")
	# tel çit: dışarıdan keserken, sonra açıklıktan koşarken
	await _jail(15.5)
	_freeze_guards()
	pr.items.makas = true
	_inmate(pr.site.center(PrisonSite.FENCE), -PI * 0.5)
	Input.action_press("talk")
	for i in 40:
		if pr.site.fence_cut:
			break
		await _wait(0.25)
	Input.action_release("talk")
	var w := game.walker
	w.auto_input = Vector2(0, -1)
	for n in 8:
		await _wait(0.35)
		var p := w.global_position
		_look(p + Vector3(5.2, 1.5, 3.0), p + Vector3(-1.5, 1.3, -0.4), 60.0)
		await _wait(0.05)
		await _save("firar_cikis_%d" % n)
	w.auto_input = Vector2.ZERO
	# kovalamaca: gardiyanlar bahçede peşinde
	await _jail(16.5)
	w = _inmate(_cell(13, 20), -PI * 0.5)
	pr.start_chase("")
	for g in 3:
		pr.guards[g].global_position = _cell(11, 19 + g, 0.1)
		pr.guards[g].reset_physics_interpolation()
	w.auto_input = Vector2(0, -1)
	Input.action_press("sprint")
	for n in 8:
		for k in 15:
			var p := w.get_global_transform_interpolated().origin
			_look(p + Vector3(3.9, 1.35, 1.7), p + Vector3(-2.0, 1.15, 0.0), 58.0)
			await get_tree().physics_frame
		await _save("firar_kovala_%d" % n)
	Input.action_release("sprint")
	w.auto_input = Vector2.ZERO
	# gece: ada, sonra iple surdan aşma
	await _jail(22.8)
	_freeze_guards()
	pr.items.ip = true
	await _wait(1.0)
	_look(o + Vector3(-46, 24, 50), o + Vector3(0, 0, 6), 52.0)
	await _wait(0.2)
	await _save("firar_gece")
	_inmate(_cell(20, 24), PI)
	await _wait(0.2)
	Input.action_press("talk")
	await _wait(0.05)
	Input.action_release("talk")
	for n in 16:
		await _wait(0.2)
		game.hud.visible = false
		var c := game.walker.global_position
		if n % 2 == 0:
			_look(c + Vector3(-2.5, 0.4, -1.6), c + Vector3(0, 1.1, 0.3), 58.0)
		else:
			_look(c + Vector3(1.9, 1.5, -2.2), c + Vector3(0, 1.1, 0.3), 58.0)
		await _wait(0.02)
		await _save("firar_tirman_%d" % n)


## Halı saha: şut anı, kaleci uçuşu, oyun kamerasından top sürme, kupa töreni, sahanın gecesi.
func _football() -> void:
	var f := game.football
	game.weather.set_state("acik", true)
	if game.in_car():
		game._exit_car(true)
	await _wait(0.4)
	game.daynight.hours = 21.0
	_stand(FootballSite.MARKER + Vector3.UP * 0.1)  # top yalnız sahanın yakınındayken görünür
	await _wait(0.5)
	f.enter_now(3)
	await _wait(0.1)
	await _state("oyun", 14.0)
	var m := f.match_
	game.hud.visible = false
	f.force = {"fire": false, "pass": false, "move": false}
	# şut: bir savunmacı üstüne gelir, bir arkadaşı boşa kaçar
	for take in 4:
		await _state("oyun", 14.0)
		game.hud.visible = false
		var foes := m.mates(1)
		var pals := m.mates(0)
		m.put(foes[0], m.at(0, 5.0, 2.0), m.at(0, 9.0, 0.4))
		m.put(foes[1], m.at(0, 9.9, 2.9), m.at(0, 11.6, 0.4))
		m.put(foes[2], m.at(0, 12.0, 5.5), m.at(0, 9.0, 0.4))
		for q in foes:   # şuta kadar beklerler: topu kesmesinler
			q.stun = 0.5
		m.put(m.keeper(1), m.at(0, 18.8, 0.2), m.at(0, 0, 0))
		var k := 0
		for q in pals:
			if not q.user:
				m.put(q, m.at(0, [11.0, 7.5, 5.0][k], [-6.0, 5.6, -3.0][k]), m.at(0, 19, 0))
				k += 1
		m.user.lock = 0.0
		m.user.stun = 0.0
		m.put(m.user, m.at(0, 9.4, 0.4), m.at(0, 19, 0))
		m.ball.place(m.at(0, 9.9, 0.4) + Vector3.UP * FootballBall.R)
		m.take(m.user)
		game.camera.yaw = -m.dir(0) * PI * 0.5 + (0.12 if take % 2 == 0 else -0.12)
		game.walker.auto_input = Vector2(0, -1)
		if take < 2:
			_look(m.at(0, 14.6, -3.4) + Vector3.UP * 0.7, m.at(0, 11.7, 0.3) + Vector3.UP * 0.95, 44.0)
		else:
			_look(m.at(0, 14.5, -5.0) + Vector3.UP * 1.5, m.at(0, 18.2, 0.4) + Vector3.UP * 0.9, 52.0)
		f.force["fire"] = true
		await _wait(0.36)
		f.force["fire"] = false
		if take < 2:
			foes[1].stun = 0.0
			m.start_slide(foes[1], m.at(0, 11.6, 0.4) - foes[1].pos())
		for n in 10:
			await _wait(0.03 if take < 2 else 0.05)
			game.hud.visible = false
			await _save("futbol_sut%d_%d" % [take, n])
		game.walker.auto_input = Vector2.ZERO
		await _wait(1.0)
	# top sürme: oyunun kendi kamerası, göstergeler açık
	await _state("oyun", 14.0)
	for q in m.men:
		if not q.user and not q.keeper:
			var fwd: float = [4.5, 6.5, 9.0, 3.0][q.slot] if q.team == 1 else [6.5, 3.0, 5.5, 0.0][q.slot]
			m.put(q, m.at(0, fwd, [-2.6, 4.2, 0.8, -6.5][q.slot] if q.team == 1 else [-5.0, 6.0, 2.6, 0.0][q.slot]), m.at(0, 0, 0))
	m.user.lock = 0.0
	m.user.stun = 0.0
	m.put(m.user, m.at(0, 0.0, 0.0), m.at(0, 19, 0))
	m.ball.place(m.at(0, 0.5, 0.0) + Vector3.UP * FootballBall.R)
	m.take(m.user)
	game.camera.yaw = -m.dir(0) * PI * 0.5
	game.camera.take_view()
	game.hud.visible = true
	game.walker.auto_input = Vector2(0, -1)
	for n in 8:
		await _wait(0.12)
		await _save("futbol_oyun_%d" % n)
	game.walker.auto_input = Vector2.ZERO
	game.hud.visible = false
	# kupa
	await _state("oyun", 14.0)
	f.pick = 5
	f.level = 5
	f.half = 2
	m.score = [3, 1]
	m.drop()
	f.clock = Football.HALF + 6.0
	await _state("son", 4.0)
	game.camera.take_view()
	await _wait(3.4)
	for n in 3:
		game.hud.visible = false
		await _wait(0.6)
		await _save("futbol_kupa_%d" % n)
	# saha, gece ve akşamüstü
	await _wait(6.0)
	var c := FootballSite.CENTER
	for n in 2:
		game.daynight.hours = [20.6, 17.6][n]
		_look(c + Vector3(27, 13, -34), c + Vector3(-1, 0, -2), 52.0)
		await _wait(1.0)
		game.hud.visible = false
		await _save("futbol_saha_%d" % n)


func _state(s: String, t: float) -> void:
	for i in int(t * 60.0):
		if game.football.state == s:
			return
		await get_tree().physics_frame


## Lunapark: trenin önünden ve dışarıdan hız treni, serbest düşüş, çarpışan arabalar, gece kapısı.
func _lunapark() -> void:
	var p := game.lunapark
	var site := game.city.lunapark
	var o := LunaparkSite.ORIGIN
	game.weather.set_state("acik", true)
	_stand(o + Vector3(0, 0.1, -9.0))
	game.daynight.hours = 16.4
	await _wait(1.2)
	var tr := site.coaster
	# kare anları: ray üstünde yer, kameranın vagona (yerel) ya da parka göre yeri, bakılan nokta, açı
	var mid := (CoasterTrack.loop_s.x + CoasterTrack.loop_s.y) * 0.5
	p.enter_now("tren")
	p.force = {"eller": true}
	for a: Array in [
			["tepe", CoasterTrack.top_s + 6.0, Vector3(2.0, 1.7, 5.4), 50.0], ["inis", CoasterTrack.top_s + 26.0, Vector3(-2.2, 2.0, 5.6), 52.0],
			["inis2", CoasterTrack.top_s + 34.0, Vector3(2.4, 2.4, 6.0), 55.0], ["takla", mid - 16.0, Vector3(-7.0, 1.0, 11.0), 60.0],
			["takla2", mid - 2.0, Vector3(9.0, -5.0, 12.0), 62.0], ["viraj", CoasterTrack.loop_s.y + 55.0, Vector3(2.6, 2.0, 6.0), 55.0]]:
		while tr.s < float(a[1]) - 0.5 and p.active:
			await get_tree().physics_frame
		for n in 4:
			game.hud.visible = false
			var x := tr.cars[0].global_transform
			var from := x * (a[2] as Vector3)
			from.y = maxf(from.y, 1.2)
			_look(from, x * Vector3(0, 0.6, -1.6), a[3])
			await _save("luna_%s_%d" % [a[0], n])
			await _wait(0.05)
	p.force = {}
	p.finish()
	# taklanın bütünü: sabit kameradan
	p.enter_now("tren")
	p.force = {"eller": true}
	while tr.s < mid - 9.0:
		await get_tree().physics_frame
	for n in 8:
		game.hud.visible = false
		_look(o + Vector3(-17, 5.5, -51), o + Vector3(-3.5, 11.5, -72), 58.0)
		await _save("luna_halka_%d" % n)
		await _wait(0.07)
	p.force = {}
	p.finish()
	# çarpışan arabalar: akşamüstü ve oyunun kendi kamerası
	game.daynight.hours = 19.4
	p.enter_now("pist")
	while site.rink.state != "oyun":
		await get_tree().physics_frame
	site.rink.drive = Vector2(0.25, 1.0)
	for n in 24:
		await _wait(0.4)
		game.hud.visible = false
		var c := site.rink.cars[0]
		var at_ := site.rink.global_transform * Vector3(c.p.x, 0.75, c.p.y)
		var near := Vector3.ZERO
		var best := 99.0
		for q in site.rink.cars:
			if q != c and q.p.distance_to(c.p) < best:
				best = q.p.distance_to(c.p)
				near = site.rink.global_transform * Vector3(q.p.x, 0.75, q.p.y)
		var look := at_.lerp(near, 0.45)
		var d := (Vector3(LunaparkSite.RINK.x, 0, LunaparkSite.RINK.z) + o - look) * Vector3(1, 0, 1)
		d = d.normalized() if d.length() > 1.0 else Vector3(0, 0, 1)
		_look(look + d * 5.2 + Vector3.UP * 1.3, look, 56.0)
		await _save("luna_pist_%02d" % n)
	site.rink.drive = Vector2.INF
	p.finish()
	# gece: kapı, meydan, kule
	game.daynight.hours = 21.6
	_stand(o + Vector3(1.5, 0.1, -3.0)).visible = true
	for a: Array in [["kapi", Vector3(7, 1.9, 15), Vector3(1, 6.5, -20), 68.0], ["at", Vector3(8.5, 1.9, -13), Vector3(22, 4.2, -23), 62.0],
			["ust", Vector3(-26, 17, 26), Vector3(4, 7, -30), 60.0], ["ust2", Vector3(30, 13, 20), Vector3(2, 8, -38), 66.0]]:
		_look(o + (a[1] as Vector3), o + (a[2] as Vector3), a[3])
		await _wait(0.8)
		game.hud.visible = false
		await _save("luna_gece_%s" % a[0])
