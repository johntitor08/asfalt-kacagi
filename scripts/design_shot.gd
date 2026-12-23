extends Node
## --tasarim-shot: arayüzün dolu hâllerinin görüntüleri (menü, görevde araba, aranırken, yaya ve dükkân,
## helikopter, büyük yazı). Eski ve yeni tasarımı aynı sahnelerde karşılaştırmak için. Pencereli çalıştırın.

var game: Game
var _car: Vehicle


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tasarim_shot_%s.png" % name))
	print("[tasarim] goruntu: %s" % name)


func _drive(t: float, speed: float) -> void:
	while t > 0.0 and game.in_car():
		var f := -game.player.global_transform.basis.z
		game.player.linear_velocity = Vector3(f.x * speed, game.player.linear_velocity.y, f.z * speed)
		await get_tree().physics_frame
		t -= get_physics_process_delta_time()


func _run() -> void:
	game.menu.set_process_unhandled_input(false)
	await _wait(0.5)
	if OS.get_cmdline_user_args().has("--yalniz-sahne"):
		game.enter_menu()
		await _wait(6.0)
		var n := OS.get_cmdline_user_args()[-1].trim_prefix("--sahne=").replace(",", "_")
		await _shot("sahne_" + n)
		get_tree().quit()
		return
	for c: Vehicle in game.traffic.cars:
		if is_instance_valid(c) and c.global_position.distance_to(game.player.global_position) < 90.0:
			c.queue_free()
	game.daynight.hours = 16.6
	game.economy.money = 12850
	game.life.started = true
	# --- görevde araba
	game.missions.start(0)
	await _drive(2.6, 21.0)
	game.economy.add(350)
	game.hud.show_message("Paketi aldın! Yeldeğirmeni sokağına götür.")
	await _drive(0.5, 21.0)
	await _shot("1_gorev")
	# --- aranırken
	game.missions.fail("", true)
	game.missions.start(3)
	game.wanted.add_heat(12.0, "")
	game.player.health = 46.0
	await _drive(1.4, 27.0)
	game.hud.show_message("Polis seni gördü!")
	await _shot("2_aranma")
	game.missions.fail("", true)
	game.wanted.reset()
	# --- yaya, silahçıda
	game.player.linear_velocity = Vector3.ZERO
	game._exit_car()
	await _wait(0.6)
	game.arsenal.give_all()
	var sp: Vector3 = game.arsenal.shops[0].global_position
	game.walker.global_position = sp + Vector3(0, 0.6, 0)
	await _wait(4.2)
	await _shot("3_dukkan")
	game.walker.health = 24.0
	game.walker.global_position = sp + Vector3(9, 0.6, 0)
	await _wait(1.0)
	game.hud.flash_big("GÖREV TAMAMLANDI", Color(0.4, 1.0, 0.5), 2.0)
	await _wait(0.7)
	await _shot("4_buyuk_yazi")
	await _wait(2.0)
	game.hud.district = City.LIMAN
	game.hud.show_district()
	game.hud._dist_tween.pause()
	game.hud._dist_lbl.modulate.a = 1.0
	game.hud._dist_tag.modulate.a = 1.0
	await _shot("5_mahalle")
	for scr in ["kontroller", "istatistik", "basarim", "online"]:
		game.menu.show_pause()
		game.menu._open(scr)
		await _wait(0.4)
		await _shot("6_" + scr)
	game.menu.resume()
	await _wait(0.2)
	game.map.open()
	await _wait(0.4)
	await _shot("7_harita")
	get_tree().quit()
