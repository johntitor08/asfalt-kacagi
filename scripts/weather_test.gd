extends Node
## --weather-test: hava durumları, yavaş geçiş, ıslanma ve kuruma, tutuş ve fren mesafesi,
## şimşek, sis, ortam sesi, ekran yazısı, sıradaki havanın seçimi, kayıt/yükleme.
## --weather-shot: ayrıca yağmur, sağanak gecesi, sabah sisi ve şimşek görüntüleri (pencereli).

var game: Game
var shot_mode := false
var _fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[hava] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://weather_shot_%s.png" % name))
	print("[hava] goruntu: %s" % name)


func _start(pos: Vector3, dir: Vector3) -> void:
	game.apply_state({"aracta": true, "arac_tur": "sedan", "saat": game.daynight.hours, "hava": game.weather.get_state(),
		"arac_konum": Transform3D(Basis.looking_at(dir, Vector3.UP), pos)})
	await _wait(0.8)


## 80 km/sa'den tam frenle durma mesafesi.
func _brake_distance(pos: Vector3) -> float:
	await _start(pos, Vector3.RIGHT)
	var car := game.player
	car.linear_velocity = Vector3.RIGHT * 22.2
	await get_tree().physics_frame
	var p0 := car.global_position
	var el := 0.0
	while car.linear_velocity.length() > 0.5 and el < 10.0:
		Input.action_press("brake")
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
	Input.action_release("brake")
	return car.global_position.distance_to(p0)


func _run() -> void:
	if shot_mode:
		game.menu.set_process_unhandled_input(false)  # pencereye ulaşan gerçek tuşlar menü açmasın
	var w := game.weather
	w.enabled = false  # testte hava kendiliğinden değişmesin
	game.daynight.hours = 12.0
	await _wait(0.5)
	for t in game.traffic.cars:
		if is_instance_valid(t):
			t.queue_free()
	game.traffic.cars.clear()
	var road_z := City.BLOCK * 7.0 + City.LANE
	var x0 := City.BLOCK * 3.3

	# --- durumlar ve değerleri
	w.set_state("acik", true)
	await _wait(0.2)
	var sun_clear := game._sun.light_energy
	var fog_clear := game._env.fog_density
	_check(Weather.grip_mult() == 1.0 and Weather.rain == 0.0 and DayNightCycle.night < 0.05, "acik havada yol kuru, tutus tam")
	_check(game.hud._weather_lbl.text == "Açık", "ekranda hava yazisi: %s" % game.hud._weather_lbl.text)

	w.set_state("saganak", true)
	await _wait(0.3)
	_check(Weather.rain == 1.0 and Weather.wet > 0.95, "saganakta yol islak (%.2f)" % Weather.wet)
	_check(Weather.grip_mult() < 0.8 and Weather.ai_speed() < 0.8, "islakta tutus %.2f, trafik hizi %.2f" % [Weather.grip_mult(), Weather.ai_speed()])
	_check(game._sun.light_energy < sun_clear * 0.4, "bulutlar gunesi kisti (%.2f -> %.2f)" % [sun_clear, game._sun.light_energy])
	_check(game._env.fog_density > fog_clear * 2.5, "yagmurda gorus azaldi (sis %.4f -> %.4f)" % [fog_clear, game._env.fog_density])
	_check(DayNightCycle.night > 0.4, "sagnakta oglen lambalar ve farlar yandi (%.2f)" % DayNightCycle.night)
	_check(w._rain_fx.emitting and w._rain_fx.amount_ratio > 0.95, "yagmur damlalari yagiyor")
	_check(game.ambience._rain.volume_db > -6.0 and game.ambience._crickets.volume_db < -60.0, "yagmur sesi duyuluyor (%.1f dB)" % game.ambience._rain.volume_db)
	_check(game.hud._weather_lbl.text == "Sağanak", "ekranda: %s" % game.hud._weather_lbl.text)
	w.strike()
	var peak := 0.0
	for k in 12:
		await get_tree().process_frame
		peak = maxf(peak, game._env.ambient_light_energy)
	_check(peak > 1.0, "simsek cakti (ortam isigi en fazla %.2f)" % peak)
	await _wait(3.2)
	_check(w._thunder_t < 0.0 and Weather.flash == 0.0, "gok gurultusu geldi, parlama sondu")

	w.set_state("sis", true)
	await _wait(0.2)
	_check(game._env.fog_density > 0.018 and Weather.rain == 0.0, "siste gorus cok kisa (sis %.4f)" % game._env.fog_density)

	# --- yavaş geçiş, ıslanma, kuruma
	w.set_state("acik", true)
	w.set_state("yagmur")
	w.advance(0.5)
	_check(Weather.rain > 0.2 and Weather.rain < 0.5, "yagmur yavas basliyor (%.2f)" % Weather.rain)
	for k in 10:
		w.advance(0.2)
	_check(is_equal_approx(Weather.rain, 0.55) and Weather.wet > 0.9, "yagmur oturdu, yol islandi (%.2f)" % Weather.wet)
	w.set_state("acik")
	for k in 8:
		w.advance(0.25)
	var wet2 := Weather.wet
	_check(Weather.rain == 0.0 and wet2 > 0.2 and wet2 < 0.9, "yagmur dindi, yol kuruyor (2 saatte %.2f)" % wet2)
	await _wait(0.1)
	_check(game.hud._weather_lbl.text == "Açık · ıslak yol", "ekranda: %s" % game.hud._weather_lbl.text)
	for k in 20:
		w.advance(0.25)
	_check(Weather.wet == 0.0, "yol tamamen kurudu")

	# --- sıradaki hava: sabah sis daha olası; değişim süresi
	var fog_morning := 0
	var fog_noon := 0
	for k in 3000:
		if w.pick_next("acik", 5.0) == "sis":
			fog_morning += 1
		if w.pick_next("acik", 14.0) == "sis":
			fog_noon += 1
	_check(fog_morning > fog_noon * 2, "sabah sis daha sik (%d / %d)" % [fog_morning, fog_noon])
	var bad := []
	for s: String in Weather.NEXT:
		for k in 200:
			var n := w.pick_next(s, 12.0)
			if not (Weather.NEXT[s] as Dictionary).has(n):
				bad.append("%s->%s" % [s, n])
	_check(bad.is_empty(), "gecisler tanimli sirayla")
	w.enabled = true
	w.set_state("acik", true, 0.05)
	w.advance(0.1)
	_check(w.next_in >= 3.0 and w.next_in <= 8.0, "sure dolunca yeni hava secildi (%s, %.1f saat)" % [w.state, w.next_in])
	w.enabled = false

	# --- fren mesafesi: kuru ve ıslak
	w.set_state("acik", true)
	var dry := await _brake_distance(Vector3(x0, 0.6, road_z))
	w.set_state("saganak", true)
	var wetd := await _brake_distance(Vector3(x0, 0.6, road_z))
	_check(wetd > dry * 1.15, "islakta fren mesafesi uzun (kuru %.1f m, islak %.1f m)" % [dry, wetd])

	# --- kayıt / yükleme
	w.set_state("sis", true, 4.5)
	var d := game.capture_state()
	w.set_state("acik", true)
	game.apply_state(d)
	await _wait(0.3)
	_check(w.state == "sis" and Weather.fog > 0.95 and absf(w.next_in - 4.5) < 0.2, "hava kayittan geri geldi (%s, %.1f saat)" % [w.state, w.next_in])
	game.apply_state({})
	await _wait(0.3)
	_check(w.state == game.start_weather, "yeni oyun acik havayla basliyor")

	# parlama: öğlen pozlama kısılır, bulutlu havada güneş ve ay parlamaz, su kendi sınırlı yansımasını kullanır
	var dn := game.daynight
	dn.hours = 7.0
	dn._apply()
	var early := game._env.tonemap_exposure
	dn.hours = 12.0
	dn._apply()
	_check(game._env.tonemap_exposure < early * 0.8 and game._sun.light_specular > 0.99, "oglen pozlama kisiliyor (%.2f -> %.2f)" % [early, game._env.tonemap_exposure])
	w.set_state("saganak", true)
	dn.hours = 23.5
	dn._apply()
	_check(game._sun.light_specular < 0.2, "bulutlu gecede ay suda parlamiyor (%.2f)" % game._sun.light_specular)
	_check(game.city._water_mat.shader.code.contains("void light()"), "suyun yansimasi sinirli")
	w.set_state("acik", true)

	if shot_mode:
		await _shots(road_z)
	print("[hava] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _shots(road_z: float) -> void:
	var w := game.weather
	var spots := [["yagmur", 14.0, "gunduz_yagmur"], ["saganak", 22.0, "gece_saganak"], ["sis", 7.0, "sabah_sis"], ["bulutlu", 16.0, "bulutlu"]]
	for s in spots:
		game.daynight.hours = s[1]
		w.set_state(s[0], true)
		await _start(Vector3(City.BLOCK * 6.0, 0.6, road_z), Vector3.RIGHT)
		var car := game.player
		Input.action_press("accelerate")
		for k in 90:
			Input.action_press("accelerate")
			await get_tree().physics_frame
		Input.action_release("accelerate")
		await _wait(0.6)
		await _shot(s[2])
	game.daynight.hours = 21.0
	w.set_state("saganak", true)
	await _wait(0.5)
	w.strike()
	await _wait(0.06)
	await _shot("simsek")
