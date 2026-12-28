extends Node
## --side-test: modifiye atölyesi (panel, seviyeler, para ve aranma engeli, motor/fren/zırh etkisi,
## nitro itişi ve tüpü, kayıt ve garaj), para nakil aracı (gündüz sefer, rota, alarm, durma,
## çantalar, varış, sıfırlama) ve kanunsuz görevleri (polis aracı şartı, şüpheli, rota uzatma,
## çarpışmanın aranma getirmemesi, yakalama ve sıradaki seviye, süre, araçtan inme).
## --side-shot: ayrıca atölye paneli, nakil aracı, para çantaları ve kanunsuz kovalamaca görüntüleri.

var game: Game
var shot_mode := false
var _fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[yan] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://side_shot_%s.png" % name))
	print("[yan] goruntu: %s" % name)


func _press(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
	await get_tree().physics_frame


func _in_car(t: String, pos: Vector3, dir: Vector3, police := false, mods := {}) -> void:
	game.apply_state({"aracta": true, "arac_tur": t, "arac_polis": police, "arac_mod": mods,
		"arac_konum": Transform3D(Basis.looking_at(dir, Vector3.UP), pos), "para": game.economy.money,
		"saat": game.daynight.hours, "garaj": game.garage.get_state(), "istatistik": game.stats.duplicate(true)})
	await _wait(0.5)


func _advance_hours(h: float, step := 0.1) -> void:
	for k in ceili(h / step):
		game.daynight.hours = fmod(game.daynight.hours + step, 24.0)
		await get_tree().process_frame


func _run() -> void:
	game.daynight.hours = 11.0
	game.cash_van.wait_hours = 99.0  # atölye testinde nakil aracı çıkmasın
	await _wait(0.5)
	await _tuning_tests()
	await _van_tests()
	await _vigilante_tests()
	print("[yan] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- modifiye atölyesi

func _tuning_tests() -> void:
	var t := game.tuning
	var city := game.city
	var mpos := t.marker.global_position
	_check(city.district_at(mpos) == City.SANAYI and t.sign != null, "atolye Sanayi'de, tabelasi var")
	var others: Array[Vector3] = []
	for m in game.garage.markers:
		others.append(m.global_position)
	for m in game.economy.shops:
		others.append(m.global_position)
	for m in game.arsenal.shops:
		others.append(m.global_position)
	for m in game.business.markers:
		others.append(m.global_position)
	others.append(game.exports.marker.global_position)
	var close := 999.0
	for o in others:
		close = minf(close, mpos.distance_to(o))
	_check(close > 30.0, "atolye diger sabit isaretlerden uzak (en yakin %.0f m)" % close)

	var dir := (city.node_pos(Tuning.SPOT[1]) - city.node_pos(Tuning.SPOT[0])).normalized()
	game.economy.money = 1000
	await _in_car("sedan", mpos - dir * 1.0, dir)
	await _wait(0.4)
	_check(t.open and game.hud._shop.visible and game.hud._shop.text.contains("MODİFİYE ATÖLYESİ"), "aracla isarette durunca atolye paneli aciliyor")
	var car := game.player
	var e0 := car.engine_force
	var v0 := car.max_speed
	var gun := game.arsenal.current
	await _press("weapon_1")
	_check(car.mod_level("motor") == 1 and game.economy.money == 200, "1: motor 1. seviye, $800 (kalan %d)" % game.economy.money)
	_check(is_equal_approx(car.engine_force, e0 * 1.12) and is_equal_approx(car.max_speed, v0 * 1.04), "motor gucu %12, azami hiz %4 artti")
	_check(game.arsenal.current == gun, "atolyede 1 tusu silah degistirmedi")
	await _press("weapon_2")
	_check(car.mod_level("fren") == 0 and game.economy.money == 200, "para yetmeyince fren takilmiyor")
	game.economy.money = 50000
	await _press("weapon_1")
	await _press("weapon_1")
	var m3 := game.economy.money
	await _press("weapon_1")
	_check(car.mod_level("motor") == 3 and game.economy.money == m3, "motor 3'te kaliyor, fazlasi satilmiyor")
	_check(is_equal_approx(car.engine_force, e0 * 1.4), "motor 3: guc %40 fazla")
	var b0 := car.brake_mult
	await _press("weapon_2")
	_check(car.mod_level("fren") == 1 and is_equal_approx(car.brake_mult, b0 * 1.15), "fren 1: fren gucu %15 fazla")
	for k in 3:
		await _press("weapon_3")
	_check(car.mod_level("zirh") == 3 and is_equal_approx(car.armor, 0.5), "zirh 3: hasar yariya iniyor")
	car.health = 100.0
	car.take_damage(20.0)
	_check(is_equal_approx(car.health, 90.0), "zirhli araca 20 hasar 10 olarak islendi (%.0f)" % car.health)
	await _press("weapon_4")
	_check(car.has_nitro() and is_equal_approx(car.nitro, 1.0), "nitro takildi, tup dolu")
	_check(game.stats.get("modifiye_harcama", 0) == Tuning.spent(car.mods), "harcama istatistige yazildi (%s)" % Economy.fmt(int(game.stats.get("modifiye_harcama", 0))))
	_check(game.hud._shop.text.contains("■■■") and game.hud._shop.text.contains("takılı"), "panelde seviyeler ve nitro gorunuyor")
	if shot_mode:
		await _shot("atolye_panel")
	# aranırken satılmaz
	game.wanted._set_stars(1)
	var mw := game.economy.money
	car.mods["fren"] = 1
	await _press("weapon_2")
	_check(car.mod_level("fren") == 1 and game.economy.money == mw, "aranirken atolye calismiyor")
	game.wanted.reset()

	# nitro itişi: aynı düz yolda 2.5 sn gaz, nitrolu ve nitrosuz
	var a := city.node_pos(Vector2i(2, 5))
	var road := Vector3(1, 0, 0)
	var start := a + road * 20.0 + road.cross(Vector3.UP) * City.LANE + Vector3.UP * 0.6
	var mods := {"nitro": true}
	var speeds: Array[float] = []
	var drained := 1.0
	for use in [false, true]:
		await _in_car("sedan", start, road, false, mods)
		for c in game.traffic.cars:
			if is_instance_valid(c) and c.global_position.distance_to(start) < 200.0:
				c.queue_free()
		await _wait(0.3)
		Input.action_press("accelerate")
		if use:
			Input.action_press("sprint")
		await _wait(2.5)
		speeds.append(game.player.forward_speed)
		if use:
			drained = game.player.nitro
		Input.action_release("accelerate")
		Input.action_release("sprint")
	_check(speeds[1] > speeds[0] * 1.12, "nitro hizlandiriyor: 2.5 sn'de %.0f yerine %.0f km/sa" % [speeds[0] * 3.6, speeds[1] * 3.6])
	_check(drained < 0.3, "nitro tupu 3 sn'de bosaliyor (kalan %.2f)" % drained)
	var n0 := game.player.nitro
	await _wait(2.0)
	_check(game.player.nitro > n0 + 0.05, "nitro tupu kendiliginden doluyor")

	# kayıt ve garaj
	var full := {"motor": 2, "fren": 3, "zirh": 1, "nitro": true}
	await _in_car("sport", start, road, false, full)
	var st := game.capture_state()
	_check(st.has("arac_mod") and st.arac_mod == full, "kayitta aracin modifiyesi var")
	game.apply_state(st)
	await _wait(0.4)
	_check(game.player.mods == full and game.player.mod_level("fren") == 3 and is_equal_approx(game.player.armor, 0.8), "kayittan modifiyeli arac geri geldi")
	var gpos := game.garage.markers[0].global_position
	var gs: Array = Garage.SPOTS[0]
	var gdir := (city.node_pos(gs[1]) - city.node_pos(gs[0])).normalized()
	await _in_car("sport", gpos - gdir * 8.0, gdir, false, full)
	var el := 0.0
	while game.in_car() and el < 12.0:
		var to := gpos - game.player.global_position
		to.y = 0.0
		if to.length() < 2.0:
			Input.action_release("accelerate")
			Input.action_press("brake")
		elif game.player.forward_speed < 3.0:
			Input.action_release("brake")
			Input.action_press("accelerate")
		else:
			Input.action_release("accelerate")
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
	Input.action_release("accelerate")
	Input.action_release("brake")
	var slot: Variant = game.garage.slots[0][0]
	_check(slot != null and (slot as Dictionary).get("mod", {}) == full and game.garage.slot_text(slot).contains("M2 F3 Z1 N"), "garaja konan arac modifiyesini koruyor (%s)" % (game.garage.slot_text(slot) if slot != null else "bos"))
	game.garage.reset()


# ---------------------------------------------------------------- para nakil aracı

func _van_tests() -> void:
	var cv := game.cash_van
	var city := game.city
	var p0 := city.node_pos(Vector2i(8, 8)) + Vector3(20, 0.6, City.LANE)
	await _in_car("sedan", p0, Vector3(1, 0, 0))
	game.economy.money = 0
	# gece çıkmaz
	game.daynight.hours = 20.0
	cv.wait_hours = 0.05
	await _advance_hours(0.5)
	_check(cv.state == "idle", "gece nakil araci cikmiyor")
	# gündüz çıkar
	game.daynight.hours = 10.0
	cv.wait_hours = 0.05
	await _advance_hours(0.3)
	_check(cv.state == "driving" and is_instance_valid(cv.van), "gunduz bekleme dolunca nakil araci yola cikti")
	if cv.state != "driving":
		return
	var van := cv.van
	var d0 := van.global_position.distance_to(game.player.global_position)
	_check(d0 > 200.0 and d0 < 560.0, "oyuncudan uzakta basliyor (%.0f m)" % d0)
	_check(van.find_children("*", "Label3D", false, false).size() == 2 and van.type == "van", "minibus, yanlarinda PARA NAKIL yazisi")
	var has_blip := false
	for b in cv.blips():
		has_blip = has_blip or (b[1] == CashVan.COLOR)
	_check(has_blip, "haritada altin kare")
	var s0 := van.global_position
	await _wait(4.0)
	_check(van.global_position.distance_to(s0) > 20.0 and cv.ai.idx >= 0, "rotasinda ilerliyor (%.0f m)" % van.global_position.distance_to(s0))
	_check(cv.ai.route.size() >= 4 and city.manhattan(city.nearest_node(cv.ai.start_pos), city.nearest_node(cv.ai.route[cv.ai.route.size() - 1])) >= 8, "en az 8 blok oteye gidiyor")
	# saldırı: oyuncu yanında, araç hasar alır -> alarm, 1 yıldız, hızlanır
	var behind := van.global_position - (-van.global_transform.basis.z) * 12.0
	game.player.place(Transform3D(van.global_transform.basis, Vector3(behind.x, van.global_position.y + 0.3, behind.z)))
	await _wait(0.2)
	van.take_damage(10.0)
	await _wait(0.2)
	_check(cv.alarmed and is_equal_approx(cv.ai.skill, CashVan.SPEED_ALARM) and game.wanted.stars >= 1, "saldiriya ugrayinca alarm, kacis hizi ve yildiz")
	if shot_mode:
		var cam := Camera3D.new()
		add_child(cam)
		var side := van.global_transform.basis.x
		cam.look_at_from_position(van.global_position + side * 7.0 + van.global_transform.basis.z * 4.0 + Vector3.UP * 2.0, van.global_position + Vector3.UP, Vector3.UP)
		cam.current = true
		await _wait(0.1)
		await _shot("nakil_araci")
		game.camera._cam.current = true
		cam.queue_free()
	# durdurma
	van.take_damage(200.0)
	await _wait(0.3)
	_check(cv.state == "stopped" and cv.bags.size() == CashVan.BAGS and not van.controls_enabled, "can %40'a inince durdu, uc canta sacildi")
	_check(game.wanted.stars >= 2, "durdurunca 2 yildiz (%d)" % game.wanted.stars)
	var total := 0
	for v in cv.bag_value:
		total += v
	_check(total >= 2400 and total <= 3600, "cantalarda toplam %s" % Economy.fmt(total))
	if shot_mode:
		var cam2 := Camera3D.new()
		add_child(cam2)
		var bp := cv.bags[1].global_position
		cam2.look_at_from_position(bp + Vector3(4.0, 2.5, 4.0), bp + Vector3.UP * 0.4, Vector3.UP)
		cam2.current = true
		await _wait(0.3)
		await _shot("para_cantalari")
		game.camera._cam.current = true
		cam2.queue_free()
	var m0 := game.economy.money
	var bag_pos: Array[Vector3] = []
	for b in cv.bags:
		bag_pos.append(b.global_position)
	for bp in bag_pos:
		game.player.place(Transform3D(game.player.global_transform.basis, bp + Vector3.UP * 0.8))
		await _wait(0.15)
	_check(game.economy.money == m0 + total and int(game.stats.get("nakil_kazanc", 0)) == total, "cantalar toplandi (+%d)" % (game.economy.money - m0))
	await _wait(0.2)
	_check(cv.state == "idle" and cv.wait_hours > CashVan.GAP_HOURS - 0.1 and int(game.stats.get("nakil_soygun", 0)) == 1, "hepsi toplaninca olay bitti, sonraki sefer 4 saat sonra (%.2f, %d)" % [cv.wait_hours, int(game.stats.get("nakil_soygun", 0))])
	game.wanted.reset()
	# varış: fırsat kaçar
	cv.wait_hours = 0.0
	game.daynight.hours = 12.0
	await _advance_hours(0.2)
	_check(cv.state == "driving", "ikinci sefer basladi")
	if cv.state == "driving":
		cv.ai.finished = true
		await _wait(0.2)
		_check(cv.state == "idle" and cv.van == null and game.wanted.stars == 0, "varis noktasina ulasinca olay bitti, aranma yok")
	# kayıt yüklemek olayı siler
	cv.wait_hours = 0.0
	await _advance_hours(0.2)
	var v2 := cv.van
	game.apply_state(game.capture_state())
	await _wait(0.2)
	_check(cv.state == "idle" and not is_instance_valid(v2) and cv.wait_hours >= 0.9, "kayit yukleyince nakil olayi sifirlandi")
	# aranırken çıkmaz
	game.wanted._set_stars(1)
	cv.wait_hours = 0.0
	await _advance_hours(0.3)
	_check(cv.state == "idle", "aranirken nakil araci cikmiyor")
	game.wanted.reset()
	cv.wait_hours = 99.0


# ---------------------------------------------------------------- kanunsuz

func _vigilante_tests() -> void:
	var vg := game.vigilante
	var city := game.city
	var p0 := city.node_pos(Vector2i(7, 7)) + Vector3(20, 0.6, City.LANE)
	await _in_car("sedan", p0, Vector3(1, 0, 0))
	await _press("vigilante")
	_check(not vg.active, "sivil aracta G kanunsuz gorevini baslatmiyor")
	await _in_car("sedan", p0, Vector3(1, 0, 0), true)
	_check(game.player.is_police, "polis aracindayiz")
	game.economy.money = 0
	await _press("vigilante")
	_check(vg.active and is_instance_valid(vg.suspect) and vg.suspect.has_meta("suspect"), "polis aracinda G: kanunsuz basladi, supheli var")
	if not vg.active or not is_instance_valid(vg.suspect):
		return
	var sus := vg.suspect
	var d := sus.global_position.distance_to(game.player.global_position)
	_check(d > 55.0 and d < 330.0, "supheli %.0f m otede" % d)
	_check(game.player.siren_on and vg.objective.contains("seviye 1") and game.hud._objective.visible, "siren acik, hedef satiri gorunuyor")
	_check(vg.blips().size() == 1, "haritada kirmizi kare")
	var s0 := sus.global_position
	await _wait(4.0)
	_check(sus.global_position.distance_to(s0) > 25.0, "supheli kaciyor (%.0f m)" % sus.global_position.distance_to(s0))
	var n0 := vg.sai.route.size()
	vg.sai.idx = n0 - 3
	await _wait(0.1)
	_check(vg.sai.route.size() > n0, "rota bitmeden uzatiliyor (%d -> %d)" % [n0, vg.sai.route.size()])
	vg.sai.idx = mini(vg.sai.idx, n0 - 3)
	game._on_player_crashed(sus, 12.0)
	_check(game.wanted.stars == 0, "supheliye carpmak aranma getirmiyor")
	if shot_mode:
		var behind := sus.global_position + sus.global_transform.basis.z * 14.0
		game.player.place(Transform3D(sus.global_transform.basis, Vector3(behind.x, sus.global_position.y + 0.3, behind.z)))
		await _wait(0.8)
		await _shot("kanunsuz")
	sus.take_damage(90.0)
	await _wait(0.2)
	_check(game.economy.money == Vigilante.BASE_REWARD and vg.level == 2 and not is_instance_valid(vg.suspect), "supheli etkisiz: +%d, seviye 2" % game.economy.money)
	_check(not sus.has_meta("suspect") and game.abandoned.has(sus), "yakalanan arac terk edilmis araca dondu")
	await _wait(Vigilante.NEXT_DELAY + 0.3)
	_check(is_instance_valid(vg.suspect) and is_equal_approx(vg.sai.skill, vg.skill_for(2)) and vg.skill_for(2) > vg.skill_for(1), "siradaki supheli geldi, daha hizli")
	_check(int(game.stats.get("kanunsuz_seviye", 0)) == 1 and int(game.stats.get("kanunsuz_kazanc", 0)) == 250, "istatistik yazildi")
	# süre dolarsa biter
	var s2 := vg.suspect
	# 220 m'den uzaktaki şüpheli görev bitince silinir; burada yakında dursun
	var near := game.player.global_position + game.player.global_transform.basis.z * 60.0
	s2.place(Transform3D(s2.global_transform.basis, Vector3(near.x, s2.global_position.y + 0.3, near.z)))
	vg.time_left = 0.05
	await _wait(0.2)
	_check(not vg.active and is_instance_valid(s2) and not s2.has_meta("suspect") and vg.sai == null, "sure dolunca gorev bitti, supheli trafige karisti")
	_check(not game.player.siren_on, "siren kapandi")
	# araçtan inince biter
	await _press("vigilante")
	_check(vg.active, "yeniden basladi")
	game._exit_car(true)
	await _wait(0.2)
	_check(not vg.active, "aractan inince gorev bitti")
	# aranırken başlamaz
	await _in_car("sedan", p0, Vector3(1, 0, 0), true)
	game.wanted._set_stars(1)
	await _press("vigilante")
	_check(not vg.active, "aranirken kanunsuz alinmiyor")
	game.wanted.reset()
	var st := game.menu.stats_text()
	_check(st.contains("modifiyeye harcanan") and st.contains("Para nakil: 1 soygun") and st.contains("kanunsuz: seviye 1"), "istatistiklerde modifiye, nakil ve kanunsuz var")
