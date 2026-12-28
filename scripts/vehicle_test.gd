extends Node
## --vehicle-test: her araç türünü düz yolda sürer: 0-100 süresi, 8 sn'deki hız, fren mesafesi,
## hızlı zikzakta devrilmeme. Ayrıca kayıt/yükleme, HUD adı ve mahalleye göre trafik dağılımı.
## --vehicle-shot: ayrıca bütün türleri yan yana dizip ekran görüntüsü alır (pencereli).

var game: Game
var shot_mode := false
var _fails := 0
var _results := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[arac] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://vehicle_shot_%s.png" % name))
	print("[arac] goruntu: %s" % name)


func _clear_traffic() -> void:
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.traffic.cars.clear()
	for n in get_tree().get_nodes_in_group("vehicles"):  # yolda kalan polis / terk edilmiş araçlar
		if n != game.player and not n.is_queued_for_deletion():
			n.queue_free()


func _release_all() -> void:
	for a in ["accelerate", "brake", "steer_left", "steer_right", "handbrake"]:
		Input.action_release(a)


func _run() -> void:
	game.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	game.peds.process_mode = Node.PROCESS_MODE_DISABLED
	game.wanted.process_mode = Node.PROCESS_MODE_DISABLED  # devriye polisi test yoluna çıkmasın
	game.daynight.hours = 11.0
	await _wait(0.5)
	_clear_traffic()

	# --- trafik dağılımı
	var count := func(pos: Vector3) -> Dictionary:
		var d := {}
		for k in 3000:
			var t := game.pick_traffic_type(pos)
			d[t] = int(d.get(t, 0)) + 1
		return d
	var port: Dictionary = count.call(Vector3(City.BLOCK * 13.5, 0, City.BLOCK * 4.5))
	var center: Dictionary = count.call(Vector3(City.BLOCK * 7.5, 0, City.BLOCK * 6.5))
	var suburb: Dictionary = count.call(Vector3(City.BLOCK * 3.5, 0, City.BLOCK * 13.5))
	print("[arac] liman: ", port, "\n[arac] merkez: ", center, "\n[arac] yesiltepe: ", suburb)
	_check(int(port.get("truck", 0)) > 800 and int(center.get("taxi", 0)) > 500 and int(suburb.get("truck", 0)) == 0, "mahalleye gore trafik dagilimi (limanda kamyon, merkezde taksi, Yesiltepe'de kamyon yok)")

	# --- her türü sür
	var road_z := City.BLOCK * 7.0 + City.LANE
	for t: String in Vehicle.TYPE_ORDER:
		await _drive_test(t, road_z)

	var s: Dictionary = _results
	_check(float(s.sport.top) > float(s.sedan.top) and float(s.sedan.top) > float(s.truck.top), "spor > sedan > kamyon azami hizi")
	_check(float(s.sport.t100) < float(s.sedan.t100) and float(s.truck.t100) > float(s.sedan.t100), "spor en cabuk, kamyon en yavas hizlaniyor")

	# --- çalınan trafik aracı oyuncu motor ayarına geçer
	await _stolen_test(road_z)

	# --- kayıt / yükleme türü korur
	game.apply_state({"aracta": true, "arac_tur": "van", "arac_renk": Color(0.95, 0.75, 0.1), "arac_konum": Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(200, 0.6, road_z))})
	await _wait(0.6)
	var d := game.capture_state()
	_check(d.get("arac_tur", "") == "van", "kayit araci turunu yaziyor")
	game.apply_state({})
	await _wait(0.4)
	_check(game.player.type == "sedan", "yeni oyun sedanla basliyor")
	game.apply_state(d)
	await _wait(0.6)
	_check(game.player.type == "van" and game.hud._health_lbl.text == "MİNİBÜS", "yuklenen arac minibus, HUD'da 'MİNİBÜS'")

	# --- istatistik: sürülen türler
	_check((game.stats.get("araclar", []) as Array).has("van"), "surulen turler istatistige yazildi")

	if shot_mode:
		await _lineup(road_z)

	_release_all()
	print("[arac] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _drive_test(t: String, road_z: float) -> void:
	_release_all()
	game.apply_state({"aracta": true, "arac_tur": t, "arac_renk": Color(0.8, 0.2, 0.2), "arac_konum": Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(30.0, 0.6, road_z))})
	await _wait(1.0)
	_clear_traffic()
	var car := game.player
	var x0 := car.global_position.x
	car.crashed.connect(func(other: Node, imp: float) -> void:
		var who := ""
		if other is Vehicle:
			var o := other as Vehicle
			who = " [%s polis=%s ai=%s koruma=%s @%s]" % [o.type, o.is_police, o.ai.get_script().get_global_name() if o.ai else "-", o.protected, o.global_position.round()]
		print("[arac]   %s carpti: %s (%s)%s darbe %.1f, konum x=%.0f" % [t, other.name, other.get_class(), who, imp, car.global_position.x]))
	# hızlanma
	Input.action_press("accelerate")
	var t100 := -1.0
	var el := 0.0
	var upright := true
	while el < 8.0:
		Input.action_press("accelerate")  # pencere odak değiştirince basılı tuşlar bırakılır
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
		if t100 < 0.0 and car.forward_speed * 3.6 >= 100.0:
			t100 = el
		if car.global_transform.basis.y.y < 0.7:
			upright = false
	var top := car.forward_speed * 3.6
	var travelled := car.global_position.x - x0
	Input.action_release("accelerate")
	# fren
	var v0 := car.forward_speed
	var bx := car.global_position.x
	Input.action_press("brake")
	el = 0.0
	var x80 := INF
	var max_pitch := 0.0
	var brake_up := true
	while car.forward_speed > 0.5 and el < 10.0:
		Input.action_press("brake")
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
		if x80 == INF and car.forward_speed * 3.6 <= 80.0:
			x80 = car.global_position.x
		var b := car.global_transform.basis
		max_pitch = maxf(max_pitch, rad_to_deg(asin(clampf(-b.z.y, -1.0, 1.0))) * -1.0)
		if b.y.y < 0.7:
			brake_up = false
	Input.action_release("brake")
	var brake_d := car.global_position.x - bx
	var b80 := car.global_position.x - x80 if x80 != INF else -1.0
	print("[arac] %-7s fren 80->0: %.1f m, en buyuk one yatma %.1f derece" % [t, b80, max_pitch])
	_check(brake_up and max_pitch < 6.0, "%s sert frende takla atmadi, one asiri yatmadi" % Vehicle.TYPES[t].name)
	_check(b80 > 0.0 and b80 < 20.0, "%s 80 km/sa'ten 20 m'den kisa durdu (eski fren ~25.5 m)" % Vehicle.TYPES[t].name)
	# zikzak (yaklaşık 70 km/sa)
	var z_ok := true
	var heading_ok := true
	game.apply_state({"aracta": true, "arac_tur": t, "arac_konum": Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(260.0, 0.6, road_z))})
	await _wait(0.8)
	car = game.player
	el = 0.0
	var max_roll := 0.0
	while el < 7.0:
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
		if car.forward_speed < 19.0:
			Input.action_press("accelerate")
		else:
			Input.action_release("accelerate")
		var left := fmod(el, 1.2) < 0.6
		if el > 2.0:
			if left:
				Input.action_press("steer_left")
				Input.action_release("steer_right")
			else:
				Input.action_press("steer_right")
				Input.action_release("steer_left")
		max_roll = maxf(max_roll, rad_to_deg(acos(clampf(car.global_transform.basis.y.y, -1.0, 1.0))))
		if car.global_transform.basis.y.y < 0.5:
			z_ok = false
	_release_all()
	_results[t] = {"top": top, "t100": t100 if t100 > 0.0 else 99.0, "brake": brake_d, "b80": b80}
	print("[arac] %-7s 0-100: %s  8sn hiz: %3.0f km/sa  (%3.0f m)  fren(%.0f km/sa): %4.1f m  zikzak en buyuk yatma: %4.1f derece" % [
		t, ("%.1f sn" % t100) if t100 > 0.0 else " --  ", top, travelled, v0 * 3.6, brake_d, max_roll])
	_check(upright and z_ok, "%s duz yolda ve zikzakta devrilmedi" % Vehicle.TYPES[t].name)


func _stolen_test(road_z: float) -> void:
	_release_all()
	game.apply_state({"aracta": true, "arac_tur": "sedan", "arac_konum": Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(30.0, 0.6, road_z))})
	await _wait(0.8)
	_clear_traffic()
	var info := {"pos": Vector3(60.0, 0.0, road_z), "dir": Vector3.RIGHT, "from": Vector2i(0, 7), "to": Vector2i(1, 7)}
	var tc := game._spawn_ai_car(info, false)
	game.traffic.cars.append(tc)
	var t := tc.type
	var ai_engine := tc.engine_force
	var ai_max := tc.max_speed
	await _wait(0.4)
	game._exit_car(true)
	tc.linear_velocity = Vector3.ZERO
	game.walker.global_position = tc.global_transform * Vector3(-3.0, -0.8, 1.0)
	await _wait(0.2)
	game._try_enter()
	await _wait(1.5)
	var ok := game.player == tc
	_check(ok, "trafik aracini caldi (%s)" % t)
	if not ok:
		return
	var fresh := Vehicle.new().configure(t)
	print("[arac] calinan %s: trafikte motor %.0f azami %.0f km/sa -> oyuncuda motor %.0f azami %.0f km/sa" % [t, ai_engine, ai_max * 3.6, tc.engine_force, tc.max_speed * 3.6])
	_check(tc.engine_force == fresh.engine_force and tc.max_speed == fresh.max_speed and tc.power_curve == fresh.power_curve and tc.brake_mult == fresh.brake_mult and tc.engine_force > ai_engine, "calinan arac tam motor gucu, guclu fren ve azami hizla gidiyor")
	fresh.free()


func _lineup(road_z: float) -> void:
	game.daynight.hours = 10.0
	_clear_traffic()
	var x0 := 300.0
	var cars: Array[Vehicle] = []
	var specs := [["sport", Color(0.95, 0.8, 0.1)], ["hatch", Color(0.2, 0.55, 0.85)], ["sedan", Color(0.85, 0.12, 0.1)], ["taxi", Vehicle.TAXI_YELLOW],
		["police", Color(0.07, 0.09, 0.2)], ["pickup", Color(0.15, 0.4, 0.25)], ["van", Color(0.95, 0.95, 0.95)], ["truck", Color(0.12, 0.3, 0.6)]]
	for k in specs.size():
		var v := Vehicle.new()
		var t: String = specs[k][0]
		v.configure("sedan" if t == "police" else t)
		v.is_police = t == "police"
		v.body_color = specs[k][1]
		v.controls_enabled = false
		var len_h := float(v.spec.len) * 0.5
		v.transform = Transform3D(Basis.looking_at(Vector3(0, 0, 1), Vector3.UP), Vector3(x0 + k * 3.9, 1.0 + (0.3 if t == "truck" else 0.0), road_z - 3.4 - 4.5 + len_h))
		game.add_child(v)
		cars.append(v)
	game.player.global_position = Vector3(x0 - 60.0, 1.0, road_z)
	await _wait(2.0)
	var cam := Camera3D.new()
	cam.fov = 55.0
	game.add_child(cam)
	cam.fov = 66.0
	cam.global_position = Vector3(x0 + 13.6, 7.0, road_z + 7.0)
	cam.look_at(Vector3(x0 + 13.6, 0.8, road_z - 3.0))
	cam.make_current()
	await _wait(0.3)
	await _shot("dizi")
	cam.global_position = Vector3(x0 + 36.0, 3.2, road_z + 6.0)
	cam.look_at(Vector3(x0 + 14.0, 1.0, road_z - 3.0))
	await _wait(0.3)
	await _shot("dizi2")
	game.camera._cam.make_current()
	cam.queue_free()
	for v in cars:
		v.queue_free()
	# kamyonla sürüş ve gece taksi
	game.apply_state({"aracta": true, "arac_tur": "truck", "arac_renk": Color(0.7, 0.12, 0.1), "arac_konum": Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(420.0, 0.6, road_z))})
	await _wait(2.5)
	await _shot("kamyon")
	game.daynight.hours = 21.5
	game.apply_state({"aracta": true, "arac_tur": "taxi", "arac_konum": Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(420.0, 0.6, road_z))})
	game.daynight.hours = 21.5
	await _wait(2.5)
	await _shot("taksi_gece")
