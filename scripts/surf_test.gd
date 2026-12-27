extends Node
## --surf-test: araca tutunma. Üst yüzey ölçümü (bütün türler), arkadan tutunma, üstüne tırmanma, tavanda
## yürüme, giderken yerinde kalma, trafikteki araca atlama, sürücünün tepkisi, F ile direksiyona geçme,
## hızlı araçtan atlayınca yuvarlanma, sert dönüş ve çarpışmada düşme, ödül ve kayıt.
## --surf-shot: ayrıca ekran görüntüleri.

var game: Game
var shot_mode := false
var _fails := 0
var _cam: Camera3D
var _z := 0.0
var _cars: Array[Vehicle] = []


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[sorf] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _until(cond: Callable, t: float) -> bool:
	for i in int(t * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _shot(name: String, from: Vector3, at: Vector3, fov := 45.0) -> void:
	if not shot_mode:
		return
	if _cam == null:
		_cam = Camera3D.new()
		game.add_child(_cam)
		_cam.top_level = true
		_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.fov = fov
	_cam.make_current()
	for i in 4:  # giden aracı izle
		var c := game.surf.car
		var base := c.get_global_transform_interpolated() if is_instance_valid(c) else game.walker.get_global_transform_interpolated()
		_cam.look_at_from_position(base * from, base * at)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://surf_shot_%s.png" % name))
	game.camera._cam.make_current()


func _car(x: float, type := "sedan", speed := 0.0) -> Vehicle:
	var v := Vehicle.new()
	v.configure(type, true)
	v.body_color = Color(0.15, 0.45, 0.75)
	v.position = Vector3(x, 1.2 if Vehicle.BIG_TYPES.has(type) else 0.75, _z)
	v.rotation.y = -PI * 0.5  # +X yönüne
	game.add_child(v)
	v.linear_velocity = Vector3(speed, 0, 0)
	v.reset_physics_interpolation()
	_cars.append(v)
	return v


func _clear() -> void:
	game.surf.finish("birakti")
	for v in _cars:
		if is_instance_valid(v):
			v.queue_free()
	_cars.clear()
	Input.action_release("handbrake")


## Yayayı yerde, verilen yerde hazır eder.
func _stand(p: Vector3) -> OnFoot:
	if game.in_car():
		game._exit_car(true)
	game.surf.finish("birakti")
	var w := game.walker
	w.auto_input = Vector2.ZERO
	w.health = 100.0
	w.is_down = false
	w._momentum = false
	w._set_pose(false)
	w.velocity = Vector3.ZERO
	w.global_position = p
	w.reset_physics_interpolation()
	await _frames(3)
	return w


func _press_space() -> void:
	Input.action_press("handbrake")
	await _frames(2)
	Input.action_release("handbrake")


func _keep(v: Vehicle, speed: float, secs: float) -> float:
	var worst := 0.0
	for i in int(secs * 60.0):
		if is_instance_valid(v):
			v.linear_velocity = Vector3(move_toward(v.linear_velocity.x, speed, 0.1), v.linear_velocity.y, 0.0)  # 6 m/sn²: tutuşu bozmaz
			v.angular_velocity.y = 0.0
		await get_tree().physics_frame
		if game.surf.riding():
			worst = maxf(worst, (v.global_transform * game.surf.at - v.linear_velocity / 60.0).distance_to(game.walker.global_position))
	return worst


func _run() -> void:
	game.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	game.peds.process_mode = Node.PROCESS_MODE_DISABLED
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.daynight.hours = 15.0
	_z = City.BLOCK * 7.0 + City.LANE
	await _wait(1.0)
	game._exit_car(true)
	game.player = null
	await _wait(0.3)
	var surf := game.surf
	var x0 := 60.0

	# --- üst yüzeyler
	var i := 0
	for t: String in Vehicle.TYPE_ORDER:
		if t == "moto":
			continue
		var v := _car(x0 + 12.0 * i, t)
		i += 1
		await _frames(2)
		var t0 := Time.get_ticks_usec()
		var s := CarSurf.stand_spot(v)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		var b := CarSurf.back_spot(v)
		_check(s.y > 0.1 and s.y < 3.2 and b.z > v.len_half(), "%s: ust %.2f m (z %.2f), arka z %.2f, %.0f ms" % [t, s.y, s.z, b.z, ms])
		if shot_mode:
			await _stand(v.global_position + Vector3(0, -0.4, 2.5))
			surf.start(v, "top")
			await _wait(0.8)
			await _shot("ust_" + t, Vector3(-4.6, 2.2, 3.6), Vector3(0, 1.1, 0.4))
			surf.finish("birakti")
			await _stand(v.global_position + Vector3(0, -0.4, 2.5))
			surf.start(v, "back")
			await _wait(0.8)
			await _shot("arka_" + t, Vector3(-4.6, 1.3, 4.2), Vector3(0, 0.7, 1.4))
			surf.finish("birakti")
	_clear()
	await _frames(3)

	# --- duran araç: arkadan yaklaş, Boşluk
	var car := _car(x0)
	await _wait(0.5)
	var w := await _stand(car.global_transform * Vector3(0.0, -0.4, car.len_half() + 0.9))
	await _wait(0.2)
	_check(surf.prompt.begins_with("Boşluk") and game.hud.prompt.contains("Boşluk"), "ipucu: %s" % game.hud.prompt)
	await _press_space()
	_check(surf.mode == "back" and surf.car == car, "arkadan gelince bagaja tutundu")
	await _wait(0.7)
	var worst := await _keep(car, 14.0, 3.0)
	_check(worst < 0.03 and surf.mode == "back" and surf.dist > 20.0, "araç giderken yerinde (sapma %.3f m, %d m)" % [worst, int(surf.dist)])
	_check(not w.is_down and w.health > 99.0, "araç üstündekine çarpmıyor")
	await _shot("giderken_arka", Vector3(-4.2, 1.3, 4.6), Vector3(0, 0.6, 1.2))
	game.camera.yaw = car.global_rotation.y
	w.auto_input = Vector2(0, -1)
	await _keep(car, 14.0, 0.2)
	_check(surf.mode == "top", "ileri basınca üstüne tırmandı")
	w.auto_input = Vector2.ZERO
	await _keep(car, 14.0, 0.8)
	var at0 := surf.at
	w.auto_input = Vector2(0, -1)
	await _keep(car, 14.0, 0.4)
	w.auto_input = Vector2.ZERO
	_check(surf.at.z < at0.z - 0.3, "tavanda öne yürüdü (%.2f m)" % (at0.z - surf.at.z))
	await _shot("giderken_ust", Vector3(-4.6, 2.2, 3.8), Vector3(0, 1.1, 0.2))
	# atlama: 14 m/sn'de yuvarlanır
	await _press_space()
	_check(not surf.riding() and surf.last_end == "atladi" and w._momentum, "Boşluk ile atladı")
	_check(await _until(func() -> bool: return w.is_down, 2.5), "hızlı giderken atlayınca yuvarlandı")
	_check(w.health < 100.0 and w.health > 60.0, "can %d" % roundi(w.health))
	_check(await _until(func() -> bool: return not w.is_down, 5.0) and w.collision_mask == 3, "sonra kalktı")
	_clear()

	# --- yavaş araçtan atlama: ayakta iner
	car = _car(x0)
	await _wait(0.4)
	w = await _stand(car.global_transform * Vector3(1.7, -0.4, 0.0))
	await _press_space()
	_check(surf.mode == "top", "yandan gelince üstüne çıktı")
	await _wait(0.7)
	await _press_space()
	await _wait(1.2)
	_check(not w.is_down and w.health > 99.0 and w.is_on_floor(), "duran araçtan sağlam indi")
	_clear()

	# --- yanından geçen trafik aracına atlama
	car = _car(x0, "van", 11.0)
	var ai := TrafficAI.new()
	car.ai = ai
	var g := game.city.segment_ends(car.global_position)
	var a: Vector2i = g[0]
	var b2: Vector2i = g[1]
	if game.city.node_pos(b2).x < game.city.node_pos(a).x:
		a = g[1]
		b2 = g[0]
	ai.setup(car, game.city, a, b2)
	car.add_child(ai)
	w = await _stand(Vector3(x0 + 14.0, 0.2, _z + 2.6))
	var seen := await _until(func() -> bool: return surf.find() == car, 3.0)
	_check(seen and not w.is_down, "yaklaşan araca atlanabiliyor (%.0f km/sa, yaya %s, araç %s, yerde %s)" % [car.linear_velocity.length() * 3.6, w.global_position, car.global_position, w.is_down])
	_check(surf.grab() and surf.riding(), "giden araca atladı (%s)" % surf.mode)
	await _wait(1.0)
	_check(surf.riding() and not w.is_down, "üstünde kaldı")
	surf.react("kac")
	var v0 := car.linear_velocity.length()
	await _wait(1.5)
	_check(surf.driver_mood == "kac" and (not surf.riding() or car.linear_velocity.length() > v0), "sürücü silkelemek için gazladı (%.0f > %.0f km/sa)" % [v0 * 3.6, car.linear_velocity.length() * 3.6])
	if surf.riding():
		surf.react("dur")
		_check(await _until(func() -> bool: return car.linear_velocity.length() < 1.0, 5.0), "kızan sürücü durdu")
	# F: direksiyona geç
	if not surf.riding():
		await _stand(car.global_position + Vector3(0, -0.4, 2.2))
		surf.start(car, "top")
		await _wait(0.6)
	var stolen := int(game.stats["calinan"])
	_check(game._enter_prompt() == "F: Aracı çal" and game._try_enter(), "üstündeyken F ile çalınıyor")
	_check(game.player == car and not surf.riding() and int(game.stats["calinan"]) == stolen + 1 and surf.last_end == "bindi", "direksiyon oyuncuda")
	await _wait(0.3)
	game._exit_car(true)
	_clear()
	game.wanted.reset()  # çalınan araç için gelen polis sonraki bölümlerde yakalamasın
	await _wait(0.3)

	# --- sert dönüş düşürür
	car = _car(x0)
	await _wait(0.4)
	w = await _stand(car.global_transform * Vector3(1.7, -0.4, 0.0))
	surf.start(car, "top")
	await _keep(car, 15.0, 3.0)
	var ang := 0.0
	for k in 200:
		ang += 1.0 / 60.0
		car.linear_velocity = Vector3(cos(ang), 0, sin(ang)) * 15.0
		await get_tree().physics_frame
		if not surf.riding():
			break
	_check(not surf.riding() and surf.last_end == "dustu" and w.is_down, "sert virajda düştü (%.1f sn)" % ang)
	_check(w.health < 100.0 and w.health > 40.0, "düşünce can %d" % roundi(w.health))
	_clear()
	await _until(func() -> bool: return not w.is_down, 5.0)

	# --- çarpışma düşürür
	car = _car(x0)
	await _wait(0.4)
	w = await _stand(car.global_transform * Vector3(1.7, -0.4, 0.0))
	surf.start(car, "back")
	await _keep(car, 13.0, 2.6)
	car.linear_velocity = Vector3.ZERO
	await _frames(3)
	_check(not surf.riding() and surf.last_end == "dustu" and w.is_down, "çarpınca düştü")
	_clear()
	await _until(func() -> bool: return not w.is_down, 5.0)

	# --- araç yok olursa boşlukta kalmaz
	car = _car(x0)
	await _wait(0.3)
	w = await _stand(car.global_transform * Vector3(1.7, -0.4, 0.0))
	surf.start(car, "top")
	await _wait(0.6)
	car.queue_free()
	await _wait(1.2)
	_check(not surf.riding() and w.global_position.y < 0.6 and w.collision_mask == 3, "araç yok olunca yere indi")
	_clear()

	# --- ışınlanma (ev, hastane, kayıt) bırakır
	car = _car(x0)
	await _wait(0.3)
	w = await _stand(car.global_transform * Vector3(1.7, -0.4, 0.0))
	surf.start(car, "top")
	await _wait(0.6)
	w.global_position += Vector3(0, 0, 9.0)
	await _frames(3)
	_check(not surf.riding() and surf.last_end == "birakti", "taşınınca bırakıyor")
	_clear()

	# --- ödül, rekor, başarım
	car = _car(x0)
	await _wait(0.3)
	w = await _stand(car.global_transform * Vector3(1.7, -0.4, 0.0))
	surf.start(car, "top")
	await _wait(0.6)
	surf.dist = 520.0
	var money := game.economy.money
	surf.jump(w)
	_check(surf.last_pay == 208 and game.economy.money == money + 208, "520 m için %d" % surf.last_pay)
	_check(int(game.stats["araba_sorf_rekor"]) >= 520, "rekor yazıldı")
	var row: Array = Achievements.LIST.filter(func(r: Array) -> bool: return r[0] == "sorf")[0]
	_check(int(game.stats[row[3]]) >= int(row[4]), "başarım koşulu tutuyor")
	_clear()

	print("[sorf] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)
