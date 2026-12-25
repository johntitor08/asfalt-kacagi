extends Node
## --magara-test: Poyraz'ın mağaraları (CaveSite, Caves). Biçim, dibe kadar yürüyüş, karanlık, kristal, sandık,
## yarasa, kayıt. --magara=0..2 yalnızca o mağarayı sınar. --magara-shot: ayrıca ekran görüntüleri.

var game: Game
var shot_mode := false
var _fails := 0
var _cam: Camera3D


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[magara] %s %s" % ["OK  " if ok else "HATA", what])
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


func _shot(name: String, from: Vector3, at: Vector3, fov := 45.0) -> void:
	if not shot_mode:
		return
	if _cam == null:
		_cam = Camera3D.new()
		game.add_child(_cam)
	_cam.fov = fov
	_cam.look_at_from_position(from, at)
	_cam.make_current()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://magara_shot_%s.png" % name))
	game.camera._cam.make_current()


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
	game.daynight.hours = 13.0
	await _wait(0.6)
	_check("%08x" % game.city.fingerprint() == "88cdc321", "şehrin parmak izi aynı")
	var only := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--magara="):
			only = int(a.get_slice("=", 1))
	for k in CaveSite.LIST.size():
		if only < 0 or only == k:
			_shape(k)
			await _views(k)
			await _walk(k)
			await _drive(k)
	if only < 0:
		await _rules()
	print("[magara] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))


## Tünel dağın içinde mi, yamada delik ya da basamak var mı?
func _shape(k: int) -> void:
	var line: Array = CaveSite.data[k].yol
	var least := INF
	var low := INF
	for i in range(4, line.size()):
		var c: Vector3 = line[i][0]
		var r := (line[i][1] as Vector3).cross(Vector3.UP)
		for v: float in [-0.75, 0.0, 0.75]:
			var p := c + r * v * float(line[i][2])
			least = minf(least, Lands.hill_y(p.x, p.z) - c.y - float(line[i][3]) * (1.0 if v == 0.0 else 0.72))
		low = minf(low, c.y)
	_check(least > 1.0, "%s: üstünde en az %.1f m kaya" % [CaveSite.LIST[k].ad, least])
	_check(low > 0.25, "zemini düz taban üstünde (%.2f)" % low)
	var bad := 0
	var worst := 0.0
	for i in 60:
		for j in 60:
			var p := CaveSite.world(k, lerpf(-68.0, 22.0, i / 59.0) + 0.21, lerpf(-45.0, 45.0, j / 59.0), 0.0)
			var h := _ray(p + Vector3.UP * 260.0, p - Vector3.UP * 5.0)
			var ground := maxf(Lands.hill_y(p.x, p.z), 0.0)
			if not h.is_empty() and (h["position"] as Vector3).y > ground + 2.2:   # üstünde bir nesne var: altındaki zemine bak
				h = _ray(Vector3(p.x, ground + 0.7, p.z), p - Vector3.UP * 5.0)
			var gap: float = 99.0 if h.is_empty() else absf((h["position"] as Vector3).y - ground)
			if gap > 2.2 and absf(CaveSite.local(k, p.x, p.z).x) > 2.5:
				bad += 1
				worst = maxf(worst, gap)
				print("[magara] fark u=%.1f v=%.1f %.1f m" % [CaveSite.local(k, p.x, p.z).x, CaveSite.local(k, p.x, p.z).y, gap])
	_check(bad == 0, "yamada delik yok (%d, en kötü %.1f)" % [bad, worst])
	var m := CaveSite.mouth(k)
	var hit := _ray(m - CaveSite.dir(k) * 8.0 + Vector3.UP * 2.0, m + CaveSite.dir(k) * 9.0 + Vector3.UP * 2.0)
	_check(hit.is_empty(), "ağzı açık")


func _views(k: int) -> void:
	if not shot_mode:
		return
	var line: Array = CaveSite.data[k].yol
	var m := CaveSite.mouth(k)
	var d := CaveSite.dir(k)
	var r := CaveSite.right(k)
	await _stand(m - d * 14.0 + Vector3.UP * 1.0)
	await _shot("%d_uzak" % k, m - d * 62.0 + r * 16.0 + Vector3.UP * 15.0, m + Vector3.UP * 6.0, 55.0)
	await _shot("%d_agiz" % k, m - d * 21.0 + r * 3.0 + Vector3.UP * 3.2, m + Vector3.UP * 3.4, 60.0)
	var big := 0
	for i in line.size():
		if float(line[i][2]) > float(line[big][2]):
			big = i
	var stops := [6, 16, big - 7, big, line.size() - 9]
	for n in stops.size():
		var i: int = stops[n]
		var j := mini(i + 5, line.size() - 1)
		var w := await _stand((line[i][0] as Vector3).lerp(line[j][0], 0.8) + Vector3.UP * 0.4)
		var to: Vector3 = line[j][0] - line[i][0]
		game.camera.yaw = atan2(-to.x, -to.z)
		w._visual.rotation.y = game.camera.yaw
		Caves.deep = 1.0 if i > 12 else 0.4
		await _wait(0.4)
		await _shot("%d_ic%d" % [k, n], (line[i][0] as Vector3) + Vector3.UP * 2.3, (line[j][0] as Vector3) + Vector3.UP * 2.0, 72.0)


## Yoldan başlayıp dibe kadar yürür; içeride karanlık ve fener.
func _walk(k: int) -> void:
	var line: Array = CaveSite.data[k].yol
	var p := CaveSite.world(k, -46.0, 0.0, 0.0)
	var w := await _stand(Vector3(p.x, Lands.hill_y(p.x, p.z) + 0.3, p.z))
	var goals: Array[Vector3] = [CaveSite.world(k, -20.0, 0.0, 0.0), CaveSite.mouth(k)]
	for i in range(3, line.size() - 5, 3):
		goals.append(line[i][0])
	var stuck := ""
	Input.action_press("sprint")
	for g in goals:
		var ok := false
		for f in 600:
			var to := g - w.global_position
			to.y = 0.0
			if to.length() < 1.3:
				ok = true
				break
			game.camera.yaw = atan2(-to.x, -to.z)
			w.auto_input = Vector2(0, -1)
			await get_tree().physics_frame
		if not ok:
			stuck = "%s, hedef %s" % [w.global_position, g]
			break
	Input.action_release("sprint")
	w.auto_input = Vector2.ZERO
	_check(stuck == "", "%s: dibe yürünüyor %s" % [CaveSite.LIST[k].ad, stuck])
	await _wait(0.8)
	var c := game.poyraz.caves
	_check(c.here == k and c.depth > 50.0 and c.lamp.visible, "içeride, derinlik %.0f m, fener yanıyor" % c.depth)
	_check(absf(w.global_position.y - (line[line.size() - 6][0] as Vector3).y) < 1.6, "zeminde duruyor")
	_check(Caves.deep > 0.9, "karanlık (%.2f)" % Caves.deep)
	if Caves.BAT_CAVES.has(k):
		_check(c.bats_out[k], "yarasalar ürktü")


## Yoldan arabayla girer, dipteki büyük odaya kadar sürer.
func _drive(k: int) -> void:
	var line: Array = CaveSite.data[k].yol
	game.walker.queue_free()
	game.walker = null
	var p := CaveSite.world(k, -46.0, 0.0, 0.0)
	game._spawn_player_car(Transform3D(Basis.looking_at(CaveSite.dir(k), Vector3.UP), Vector3(p.x, Lands.hill_y(p.x, p.z) + 0.9, p.z)))
	var car := game.player
	var goals: Array[Vector3] = [CaveSite.world(k, -18.0, 0.0, 0.0), CaveSite.mouth(k)]
	for i in range(4, line.size() - 9, 4):
		goals.append(line[i][0])
	var stuck := ""
	for g in goals:
		var ok := false
		for f in 900:
			var to := g - car.global_position
			to.y = 0.0
			if to.length() < 3.6:
				ok = true
				break
			var turn := (-car.global_basis.z).signed_angle_to(to, Vector3.UP)
			Input.action_press("steer_left", clampf(turn * 1.6, 0.0, 1.0))
			Input.action_press("steer_right", clampf(-turn * 1.6, 0.0, 1.0))
			Input.action_press("accelerate", 0.55 if car.forward_speed < 7.0 else 0.0)
			await get_tree().physics_frame
		if not ok:
			stuck = "%s, hedef %s" % [car.global_position, g]
			break
	for a in ["steer_left", "steer_right", "accelerate"]:
		Input.action_release(a)
	_check(stuck == "" and car.global_basis.y.y > 0.8, "%s: arabayla giriliyor (hasar %.0f) %s" % [CaveSite.LIST[k].ad, 100.0 - car.health, stuck])
	await _wait(0.6)
	_check(game.poyraz.caves.here == k, "araba içeride sayılıyor")
	game._exit_car(true)


func _tap() -> void:
	Input.action_press("talk")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("talk")


func _rules() -> void:
	var c := game.poyraz.caves
	c.reset()
	var money := game.economy.money
	var g: Vector3 = CaveSite.data[0].kristal[2]
	var ring: Array = CaveSite.data[0].yol[20]
	var w := await _stand(g + (((ring[0] as Vector3) - g) * Vector3(1, 0, 1)).normalized() * 1.2 + Vector3.UP * 0.3)
	_check(c.prompt.contains("kristali kır"), "ipucu: %s" % c.prompt)
	await _tap()
	await _wait(1.0)
	_check(c.taken[0] == [2] and game.economy.money == money + Caves.GEM_PAY[0] and not c._gems[0][2].visible, "kristal kırıldı, parası geldi")
	_check(w._visual.emote == "" and int(game.stats["kristal"]) == 1, "duruş normale döndü, istatistik")
	for i in CaveSite.GEMS:
		if not c.taken[0].has(i):
			c.break_gem(i)
			await _wait(0.8)
	_check(c.taken[0].size() == CaveSite.GEMS and game.economy.money == money + 8 * Caves.GEM_PAY[0] + Caves.FULL_PAY, "sekizi de kırılınca ek ödül")
	# sandık
	w = await _stand(CaveSite.data[0].sandik + CaveSite.data[0].bak * 1.7 + Vector3.UP * 0.4)
	_check(c.prompt.contains("sandığı"), "sandık ipucu: %s" % c.prompt)
	for k in 3:   # modelin önü -Z: kilit gelene bakar, kapak arkaya açılır
		_check((-c._chests[k].global_basis.z).dot(CaveSite.data[k].bak) > 0.95, "%d. sandığın yüzü gelene dönük" % (k + 1))
	money = game.economy.money
	await _tap()
	await _wait(0.2)
	_check(c.opened == [0] and game.economy.money == money + Caves.CHEST_PAY[0], "sandık açıldı")
	# kayıt: mağarada kaydedilince olduğu yerde başlar
	var at := w.global_position
	var d := game.capture_state()
	d = str_to_var(var_to_str(d))
	game.apply_state(d)
	await _wait(0.6)
	_check(game.walker.global_position.distance_to(at) < 1.5, "kayıttan mağarada başlıyor (%.1f m)" % game.walker.global_position.distance_to(at))
	_check(c.opened == [0] and c.taken[0].size() == 8 and not c._gems[0][0].visible, "kristaller ve sandık kayıtta")
	c._grow(5.0)
	c.here = 0
	c._grow(20.0)
	_check(c.taken[0].size() == 8, "içerideyken büyümez")
	c.here = -1
	c._grow(0.1)
	_check(c.taken[0].is_empty() and c._gems[0][0].visible, "bir gün sonra yeniden büyüdü")
	game.apply_state({})
	await _wait(0.4)
	_check(c.opened.is_empty(), "yeni oyunda temiz")
	_check(game.poyraz.explore.places.any(func(p: Array) -> bool: return p[1] == "Buz Mağarası"), "haritada keşfedilecek yer")
	await _wait(1.0)
	_check(Caves.deep < 0.05 and not c.lamp.visible, "dışarıda karanlık kalktı")
