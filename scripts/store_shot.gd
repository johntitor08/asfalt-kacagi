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
