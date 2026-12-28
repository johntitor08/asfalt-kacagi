extends Node
## --race-test: sokak yarışı. Buluşma noktası engelleri (aranma, görev, hız), ücret, rota, ızgara,
## geri sayım, rakiplerin yarışı (oyuncu aracını otopilot sürer), sıralama, ödül, istatistik,
## devrilen rakibin kurtarılması, araçtan inince yarışın kaybedilmesi.
## --race-shot: ayrıca ızgara, yarış ortası, harita ve sonuç görüntüleri (pencereli).

var game: Game
var shot_mode := false
var _fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[yt] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://race_shot_%s.png" % name))
	print("[yt] goruntu: %s" % name)


func _to_giver(i: int, speed := 0.0) -> void:
	var info: Dictionary = game.race._giver_info[i]
	var car := game.player
	var dir: Vector3 = info["dir"]
	car.place(Transform3D(Basis.looking_at(dir, Vector3.UP), info["pos"] + Vector3.UP * 0.9))
	car.linear_velocity = dir * speed


func _run() -> void:
	game.daynight.hours = 12.0
	game.apply_state({"aracta": true, "arac_tur": "sport", "para": 1000})
	await _wait(0.6)
	var race := game.race
	_check(race.givers.size() == 2 and race.givers[0].visible, "iki bulusma noktasi gorunur")
	_check(race.givers[0].position.distance_to(race.givers[1].position) >= 150.0, "noktalar birbirinden uzak")

	# --- engeller
	game.wanted.add_heat(1.0, "")
	_to_giver(0)
	await _wait(0.5)
	_check(race.state == "idle", "aranirken yaris baslamaz")
	game.wanted.reset()
	_to_giver(0, 14.0)
	await _wait(0.15)
	_check(race.state == "idle", "hizla gecerken yaris baslamaz")
	game.missions.start(0)
	await _wait(0.3)
	_check(not race.givers[0].visible and race.state == "idle", "gorev surerken yaris noktasi gizli")
	game.missions.fail("", true)
	game.missions._start_cd = 0.0
	await _wait(0.3)

	# --- başlangıç
	for n: Node in [game.drift, game.cassettes, game.stunts, game.cameras]:  # otopilotun yan ödülleri para hesabını bozmasın
		n.set_physics_process(false)
	game.economy.money = 1000
	_to_giver(0)
	await _wait(0.5)
	_check(race.state == "countdown", "durunca yaris basladi (%s)" % race.state)
	_check(game.economy.money == 1000 - StreetRace.FEE, "katilim ucreti alindi (%d)" % game.economy.money)
	_check(race.rivals.size() == 3, "uc rakip")
	var nodes := race.route_nodes
	var ok_route := nodes.size() == StreetRace.NODES and game.city.manhattan(race.start_node, nodes[0]) == 1
	var seen := {race.start_node: true}
	for k in nodes.size():
		if Havaray.blocks(race.start_node if k == 0 else nodes[k - 1], nodes[k]):
			ok_route = false  # havaray sütunlarının altından geçmez
		if seen.has(nodes[k]) or (k > 0 and game.city.manhattan(nodes[k - 1], nodes[k]) != 1):
			ok_route = false
		seen[nodes[k]] = true
	_check(ok_route, "rota: %d komsu kavsak, tekrar yok" % nodes.size())
	var total: float = race.cum[race.cum.size() - 1]
	print("[yt] rota: ", race.route_nodes, " bas ", race.start_node)
	_check(total > 600.0 and total < 900.0, "rota uzunlugu %d m" % roundi(total))
	var cars: Array[Vehicle] = race.rivals.duplicate()
	cars.append(game.player)
	var grid_ok := true
	for a in cars.size():
		var p := cars[a].global_position
		if game.city.safe_point(Vector3(p.x, 0, p.z)).distance_to(Vector3(p.x, 0, p.z)) > 0.1:
			grid_ok = false
		for b in range(a + 1, cars.size()):
			if p.distance_to(cars[b].global_position) < 5.0:
				grid_ok = false
	_check(grid_ok, "izgara yolda ve araclar ayrik")
	var p0 := race._progress(0, game.player.global_position)
	var behind := true
	for v in race.rivals:
		if race._progress(0, v.global_position) < p0 - 0.1:
			behind = false
	_check(behind, "oyuncu arka sirada")
	_check(not game.player.controls_enabled, "geri sayimda oyuncu kilitli")
	_check(not game.missions.givers[0].visible, "yarista gorev noktalari gizli")
	if shot_mode:
		await _wait(1.4)
		await _shot("izgara")
	var moved := game.player.global_position
	await _wait(StreetRace.COUNTDOWN + 1.3 - (1.4 if shot_mode else 0.0))
	_check(race.state == "racing", "geri sayim bitti, yaris basladi")
	_check(game.player.controls_enabled and (race.rivals[0].ai as RacerAI).racing, "kontroller acildi")
	_check(game.player.global_position.distance_to(moved) < 1.0, "geri sayimda arac yerinde durdu")

	# --- yarış: oyuncu aracını otopilot sürer
	for ch in game.player.get_children():
		if ch is PlayerController:
			game.player.remove_child(ch)
			ch.queue_free()
	var pilot := RacerAI.new()
	pilot.setup(game.player, game.city, race.start_node, nodes[0])
	pilot.set_route(race.route, game.city.node_pos(race.start_node), City.LANE)
	pilot.skill = 0.93
	pilot.autopilot = true
	pilot.racing = true
	game.player.add_child(pilot)
	if not shot_mode:
		Engine.time_scale = 3.0
	var t := 0.0
	var log_t := 0.0
	var rub_ok := true
	var min_speed := INF
	var flipped := false
	var flip_ok := false
	var shot_mid := false
	var heat := 0
	while race.state == "racing" and t < 200.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		log_t += dt
		if game.wanted.stars > 0:  # test yarışı ölçer: polis karışmasın
			heat += 1
			game.wanted.reset()
		for v in race.rivals:
			var ai := v.ai as RacerAI
			if ai.rubber < 0.84 or ai.rubber > 1.13:
				rub_ok = false
		if t > 12.0 and not flipped:
			flipped = true
			var v := race.rivals[2]
			v.global_transform = Transform3D(Basis(Vector3.FORWARD, PI) * v.global_transform.basis, v.global_position + Vector3.UP * 1.5)
		if flipped and not flip_ok and t > 12.5 and race.rivals[2].global_transform.basis.y.y > 0.9:
			flip_ok = true
			print("[yt] devrilen rakip dogruldu t=%.1f" % t)
		if shot_mode and not shot_mid and t > 9.0:
			shot_mid = true
			await _shot("yaris")
			game.map.open()
			await _wait(0.4)
			await _shot("harita")
			game.map.close()
		if log_t >= 5.0:
			log_t = 0.0
			var line := "[yt] t=%.0f oyuncu %d/%d sira %d" % [t, race.player_idx, nodes.size(), race.place]
			for k in race.rivals.size():
				var v := race.rivals[k]
				var ai := v.ai as RacerAI
				line += " | %s %d %.0fkm/s r%.2f" % [StreetRace.RIVALS[k].name, ai.idx, v.forward_speed * 3.6, ai.rubber]
				if absf(v.forward_speed) < 3.0:
					var oc := v.obstacle_car()
					line += " [TAKILI %s st%.1f eng=%s up%.2f thr%.2f hb%s]" % [str(Vector2(v.global_position.x, v.global_position.z).round()), ai.stalled, str(oc.get_meta("racer", "trafik") if oc else ("polis" if oc and oc.is_police else "-")), v.global_transform.basis.y.y, v.throttle, v.handbrake]
			print(line)
			for v in race.rivals + [game.player]:
				if absf(v.forward_speed) < 3.0:
					var near := ""
					for o in get_tree().get_nodes_in_group("vehicles"):
						var ov := o as Vehicle
						if ov == v or ov.global_position.distance_to(v.global_position) > 18.0:
							continue
						var kind := "yaris" if ov.has_meta("racer") or ov == game.player else ("polis" if ov.is_police else ("trafik" if ov.ai is TrafficAI else "terk"))
						var rel: Vector3 = v.global_transform.affine_inverse() * ov.global_position
						near += " %s(%.0f,%.0f v%.0f yaw%.0f%s)" % [kind, rel.x, rel.z, ov.linear_velocity.length(), rad_to_deg(ov.global_rotation.y), " HURDA" if ov.is_destroyed else ""]
					print("[yt]   %s @%s yaw%.0f yakin:%s" % [v.get_meta("racer", "oyuncu"), str(Vector2(v.global_position.x, v.global_position.z).round()), rad_to_deg(v.global_rotation.y), near])
	Engine.time_scale = 1.0
	game.wanted.reset()
	print("[yt] yarista aranma %d kez sifirlandi, oyuncu araci can %d" % [heat, roundi(game.player.health)])
	var res: Dictionary = race.last_result
	print("[yt] sonuc: ", res)
	_check(race.state == "idle" and res.get("place", 0) >= 1, "oyuncu bitirdi (%.0f sn)" % t)
	_check(flip_ok, "devrilen rakip yeniden dogruldu")
	_check(rub_ok, "yetisme ayari sinirlar icinde")
	var p := int(res.get("place", 0))
	_check(game.economy.money == 1000 - StreetRace.FEE + race.prize_for(p), "odul dogru: %d. sira, para %d" % [p, game.economy.money])
	_check(int(game.stats.get("yaris", 0)) == 1 and int(game.stats.get("yaris_birinci", 0)) == (1 if p == 1 else 0), "istatistik islendi")
	var order: Array = res.get("order", [])
	_check(order.size() >= p and order[p - 1] == "Sen", "sira listesi tutarli %s" % str(order))
	var rivals_done := 0
	for v in race._leftover:
		var ai := v.ai as RacerAI
		if ai.finished or ai.idx >= StreetRace.NODES / 2:
			rivals_done += 1
	_check(rivals_done >= 2, "rakipler rotanin yarisini gecti (%d/3)" % rivals_done)
	_check(not race.beacon.visible and not race.finish_flag.visible, "yaris isaretleri kalkti")
	await _shot("sonuc")
	pilot.queue_free()
	game.player.add_child(PlayerController.new())
	# Yarış bir görev noktasının yanında bitmiş olabilir: bekleme sırasında görev başlamasın.
	game.missions.process_mode = Node.PROCESS_MODE_DISABLED
	await _wait(4.5)
	while game.game_state != "play":
		await _wait(0.5)
	game.missions.process_mode = Node.PROCESS_MODE_INHERIT
	_check(race.givers[0].visible, "yaris sonrasi noktalar yeniden gorunur")

	# --- ikinci yarış: araçtan inince kaybedilir
	game.economy.money = 1000
	game.wanted.reset()  # yarıştan sonra süzülen araç bir şeye sürtünüp aranma almış olabilir
	_to_giver(1)
	await _wait(0.5)
	_check(race.state == "countdown", "ikinci noktada yaris basladi")
	await _wait(StreetRace.COUNTDOWN + 1.5)
	game._exit_car(true)
	await _wait(0.3)
	_check(race.state == "idle" and int(race.last_result.get("place", -1)) == 0, "aractan inince yaris kaybedildi")
	_check(game.economy.money == 1000 - StreetRace.FEE, "ucret geri verilmedi")
	_check(game.taxi.active == false and not game.missions.active, "is ve gorev durumu bozulmadi")
	await _wait(2.0)

	print("[yt] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)
