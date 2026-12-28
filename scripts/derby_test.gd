extends Node
## --derbi-test: Hurda Arenası. Yer (giriş açık, çevre kapalı, parmak izi aynı), pano, kilitli lig, maçın
## kurulması, hasar kuralları, suç sayılmaması, kutular, kazanma, kaybetme, kaçak ve çekilme, kendi aracının
## geri verilmesi, kayıt. --derbi-test --lig=N: yapay zekâ oyuncunun yerine de sürer, N. lig sonuna dek
## oynanır (ayrı ayrı, aynı anda çalıştırılabilir). --derbi-shot: görüntüler.

var game: Game
var shot_mode := false
var _fails := 0
var _cam: Camera3D
var d: Derby


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[derbi-test] %s %s" % ["OK  " if ok else "HATA", what])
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


func _tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
	await get_tree().physics_frame


func _hold(action: String, t: float) -> void:
	Input.action_press(action)
	await _wait(t)
	Input.action_release(action)


func _cam_at(from: Vector3, at: Vector3, fov := 50.0) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		game.add_child(_cam)
	_cam.fov = fov
	_cam.look_at_from_position(from, at)
	_cam.make_current()


func _save(name_: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://derbi_shot_%s.png" % name_))
	print("[derbi-test] goruntu %s" % name_)


func _run() -> void:
	d = game.derby
	await _wait(1.0)
	if shot_mode:
		await _shots()
		get_tree().quit(1 if _fails > 0 else 0)
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lig="):
			await _league(a.substr(6).to_int() - 1)
			_done()
			return
	await _place()
	await _panel()
	await _rules()
	await _ends()
	await _saves()
	_done()


func _done() -> void:
	print("[derbi-test] SONUC: %s" % ("TAMAM" if _fails == 0 else "%d HATA" % _fails))
	get_tree().quit(1 if _fails else 0)


# ---------------------------------------------------------------- yer

func _ray(a: Vector3, b: Vector3, mask := 1) -> Dictionary:
	return game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, mask))


func _place() -> void:
	var c := ArenaSite.CENTER
	_check(game.city.fingerprint() == 0x88cdc321, "sehrin parmak izi ayni: %08x" % game.city.fingerprint())
	_check(game.city.arena.crowd_count() > 600, "tribunde %d seyirci" % game.city.arena.crowd_count())
	var road_z := 16.0 * City.BLOCK
	_check(_ray(Vector3(ArenaSite.X, 0.8, road_z), c + Vector3.UP * 0.8).is_empty(), "yoldan sahaya yol acik")
	for s: float in [-1.0, 1.0]:
		_check(not _ray(Vector3(ArenaSite.X + s * 9.0, 0.8, road_z), Vector3(ArenaSite.X + s * 9.0, 0.8, road_z + 14.0)).is_empty(), "sinir duvari yanda duruyor (%d)" % int(s))
		_check(not _ray(ArenaSite.MARKER + Vector3.UP * 0.8, ArenaSite.MARKER + Vector3(s * 14.0, 0.8, 0)).is_empty(), "avlunun yani kapali (%d)" % int(s))
	var holes := 0
	for k in 72:  # duvarın çevresi (kapı dışında) deliksiz mi
		var a := TAU * k / 72.0
		var dir := Vector3(cos(a), 0, sin(a))
		if _ray(c + Vector3.UP * 0.7, c + dir * 60.0 + Vector3.UP * 0.7).is_empty():
			holes += 1
	_check(holes <= 3, "saha duvari kapali, yalniz kapi acik: %d isin gecti" % holes)
	_check(absf(ArenaSite.rim(c) - ArenaSite.HZ) < 0.1 and ArenaSite.rim(c + Vector3(40, 0, 0)) < 0.0 and ArenaSite.rim(c + Vector3(33, 0, 23)) < 0.0, "saha siniri hesabi")
	for n in [4, 5, 6, 7]:
		for i in n:
			if ArenaSite.rim(ArenaSite.grid(i, n).origin) < 4.0:
				_check(false, "baslangic yeri duvara yakin %d/%d" % [i, n])
	# oyuncu gerçekten arabayla girebiliyor mu
	var p := game.player
	p.place(Transform3D(Basis.looking_at(Vector3.BACK, Vector3.UP), Vector3(ArenaSite.X, 0.9, road_z)))
	await _wait(0.4)
	Input.action_press("accelerate")
	var into: bool = await _until(func() -> bool: return ArenaSite.rim(p.global_position) > 6.0, 9.0)
	Input.action_release("accelerate")
	_check(into and p.health > 99.0, "arabayla kapidan sahaya girildi (can %d)" % roundi(p.health))
	_check(game.hud._map.district_text == "Hurda Arenası", "haritada yer adi: %s" % game.hud._map.district_text)
	_check(game.city.safe_point(p.global_position).z < road_z + 8.0, "sahada kaydedilen yer yola cekilir")


# ---------------------------------------------------------------- pano

func _to_marker() -> void:
	game.player.place(Transform3D(Basis.looking_at(Vector3.BACK, Vector3.UP), ArenaSite.MARKER + Vector3.UP * 0.9))
	await _wait(0.6)


func _panel() -> void:
	await _to_marker()
	_check(d.prompt != "", "isarette ipucu: %s" % d.prompt)
	await _tap("talk")
	_check(d.open and d.panel_text().contains("Mahalle Kupası") and game.hud._shop.visible, "pano acildi")
	await _tap("weapon_3")
	_check(d.league == 0, "kilitli lig secilmedi")
	_check(d.choice == 0, "kendi araci secili")
	await _tap("weapon_5")
	_check(d.choice == 1 and d.panel_text().contains("arenanın sedan"), "arena araci secildi")
	game.wanted.add_heat(2.0, "")
	_check(d.block() != "", "aranirken giris yok: %s" % d.block())
	game.wanted.reset()
	var mine := game.player
	await _tap("talk")
	var ok: bool = await _until(func() -> bool: return d.active, 3.0)
	_check(ok and d.rivals.size() == 3 and game.player == d.car and d.car != mine, "mac kuruldu: %d rakip, arena araci" % d.rivals.size())
	_check(is_instance_valid(mine) and mine.protected, "kendi araci avluda bekliyor")
	_check(game.saves.block_reason() != "", "macta kayit yok")
	_check(game.city.arena.shut and game.city.arena._crowd.visible, "kapi kapandi, tribun doldu")
	await _tap("interact")
	_check(game.in_car(), "macta aractan inilmez")
	await _until(func() -> bool: return d.state == "mac", 5.0)
	_check(d.state == "mac" and d.car.controls_enabled, "geri sayim bitti")
	await _wait(2.0)
	await _tap("cancel_mission")
	_check(d.last_end == "cekildi", "Backspace ile cekildi")
	await _until(func() -> bool: return not d.active, 5.0)
	_check(game.player == mine and not mine.protected and is_equal_approx(mine.damage_scale, 0.6), "kendi aracina dondu")
	await _wait(0.5)
	_check(game.get_tree().get_nodes_in_group("vehicles").filter(func(v: Vehicle) -> bool: return v.ai is DerbyAI).is_empty(), "rakipler temizlendi")
	_check(mine.global_position.distance_to(ArenaSite.MARKER) < 5.0, "kapinin onunde")


# ---------------------------------------------------------------- kurallar

func _start(i: int, choice: int, freeze := true) -> void:
	d.enter_now(i, choice)
	d._count = 0.01
	await _until(func() -> bool: return d.state == "mac", 1.0)
	if freeze:
		for r: Dictionary in d.rivals:
			(r.ai as DerbyAI).held = true
	await _wait(0.3)


func _rules() -> void:
	game.player.health = 80.0
	var had := game.player.has_nitro()
	await _start(0, 0)
	var me := d.car
	_check(me == game.player and me.health == 100.0 and me.has_nitro(), "kendi araciyla: can 100, macilik nitro")
	_check(me.get_node_or_null("Koc") != null, "kocbasi takildi")
	var foe: Vehicle = d.rivals[0].car
	# yandan tam hız vuruş
	foe.place(Transform3D(Basis.IDENTITY, ArenaSite.CENTER + Vector3(0, 0.9, 4)))
	me.place(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), ArenaSite.CENTER + Vector3(-18, 0.9, 4)))
	await _wait(0.3)
	me.linear_velocity = Vector3(15, 0, 0)
	Input.action_press("accelerate")
	await _until(func() -> bool: return foe.health < 100.0, 3.0)
	Input.action_release("accelerate")
	await _wait(0.2)
	var d_foe := 100.0 - foe.health
	var d_me := 100.0 - me.health
	_check(d_foe > 12.0 and d_foe > d_me * 2.5, "yandan vuran az, vurulan cok yaralandi: %.1f / %.1f" % [d_me, d_foe])
	_check(d.bonus > 0 and d._idle < 1.0, "bonus: %d" % d.bonus)
	_check(game.wanted.stars == 0 and game.wanted.heat < 0.01, "arenada carpma suc degil")
	# kutular
	me.health = 40.0
	me.nitro = 0.0
	d._pick_t = 99.0
	d.drop("tamir", me.global_position)
	d.drop("nitro", me.global_position)
	await _wait(0.2)
	_check(is_equal_approx(me.health, 40.0 + Derby.REPAIR) and me.nitro > 0.9, "tamir ve nitro kutusu alindi: can %d" % roundi(me.health))
	# oyuncu düşürürse bonus
	var h0 := int(game.stats.derbi_hurda)
	foe.health = 1.0
	d._last_by[foe.get_instance_id()] = [true, d._t]
	foe.take_damage(5.0)
	await _wait(0.2)
	_check(foe.is_destroyed and d.kills == 1 and int(game.stats.derbi_hurda) == h0 + 1 and d.left() == 2, "rakip hurda oldu, sayildi")
	_check(game.city.arena._board.text == "SON 3 ARAÇ", "skor tabelasi: %s" % game.city.arena._board.text)
	# kazan
	var m := game.economy.money
	for r: Dictionary in d.rivals:
		if d.alive(r.car):
			r.car.take_damage(500.0)
	await _until(func() -> bool: return d.last_end != "", 1.0)
	_check(d.last_end == "kazandi" and d.level == 1 and game.economy.money == m + 1200 + d.bonus, "kazandi: odul 800 x 1.5 + bonus = %d" % (game.economy.money - m))
	me.health = 50.0
	await _until(func() -> bool: return not d.active, 7.0)
	_check(game.player == me and absf(me.health - 55.0) < 0.5 and me.min_health == 0.0, "arac geri: can 80 - yarim hasar = %d" % roundi(me.health))
	_check(me.has_nitro() == had and me.get_node_or_null("Koc") == null, "nitro ve kocbasi sokuldu")
	_check(d._payout(0, false) == 250, "tekrar odulu ucte bir: %d" % d._payout(0, false))


func _ends() -> void:
	# kaybetme: araç patlamaz, oyun "hurda" durumuna düşmez
	await _start(0, 1)
	var hurda := int(game.stats.hurda)
	d.car.take_damage(900.0)
	await _until(func() -> bool: return d.last_end != "", 1.0)
	_check(d.last_end == "kaybetti" and not d.car.is_destroyed and int(game.stats.hurda) == hurda and game.game_state == "play", "can bitince mac kaybedildi, arac patlamadi")
	await _until(func() -> bool: return not d.active, 7.0)
	# kaçak
	await _start(0, 1)
	d._idle = Derby.IDLE_WARN + 1.0
	await _wait(0.1)
	_check(d.objective.begins_with("KAÇAK"), "uyari: %s" % d.objective)
	d._idle = Derby.IDLE_OUT + 0.1
	await _until(func() -> bool: return d.last_end != "", 1.0)
	_check(d.last_end == "kacak", "kacan diskalifiye")
	await _until(func() -> bool: return not d.active, 7.0)
	# yaya gelen
	game._exit_car(true)
	await _wait(0.3)
	_check(d.own_block() != "", "yaya kendi araciyla giremez")
	await _start(0, 2)
	_check(game.in_car() and d.car.type == "pickup", "yaya arenanin pikabiyla girdi")
	d.finish("cekildi")
	await _until(func() -> bool: return not d.active, 5.0)
	_check(is_instance_valid(game.walker) and game.walker.global_position.distance_to(ArenaSite.MARKER) < 4.0, "yaya olarak dondu")
	# motosikletle ve polis aracıyla kendi aracı olmaz
	game._walker_health = 100.0
	game.walker.queue_free()
	game.walker = null
	game._spawn_player_car(Transform3D(Basis.IDENTITY, ArenaSite.MARKER + Vector3.UP), Color.RED, 100.0, false, null, "moto")
	_check(d.own_block() != "", "motosikletle giris yok")
	game._release_control()
	game._spawn_player_car(Transform3D(Basis.IDENTITY, ArenaSite.MARKER + Vector3.UP), Color.RED)


func _saves() -> void:
	d.level = 2
	var s := game.capture_state()
	await _start(1, 1)
	game.apply_state(s)
	await _wait(0.4)
	_check(not d.active and d.level == 2 and not game.city.arena.shut and is_instance_valid(game.player), "kayit yuklenince mac kapandi, lig %d" % d.level)
	_check(game.get_tree().get_nodes_in_group("vehicles").filter(func(v: Vehicle) -> bool: return v.ai is DerbyAI).is_empty(), "yuklemede rakipler gitti")
	game.apply_state({})
	_check(d.level == 0, "yeni oyunda lig sifir")


# ---------------------------------------------------------------- dört lig, yapay zekâ oyuncunun yerine sürer

func _league(i: int) -> void:
	d.level = i
	await _start(i, 1 if i < 2 else 2, false)
	for ch in d.car.get_children():
		if ch is PlayerController:
			ch.set_physics_process(false)
	var ai := DerbyAI.new()
	ai.car = d.car
	ai.derby = d
	ai.held = false
	d.car.add_child(ai)
	var hits := [0, 0.0]
	for v: Vehicle in d.fighters():
		v.crashed.connect(func(o: Node, dv: float) -> void:
			if o is Vehicle:
				hits[0] += 1
				hits[1] = maxf(hits[1], dv))
	var up := 0
	var out := 0
	var slow := 0
	var n := 0
	var t := 0
	while d.active and d.last_end == "" and t < 60 * 240:
		t += 1
		d._idle = 0.0  # kaçak kuralı _ends()'te sınanır
		await get_tree().physics_frame
		for v: Vehicle in d.fighters():
			n += 1
			if absf(v.forward_speed) < 1.0:
				slow += 1
			if ArenaSite.rim(v.global_position) < -0.6:
				out += 1
			if v.global_position.y > 4.0:
				up += 1
		if t % 600 == 0:
			var line := ""
			for v: Vehicle in d.fighters():
				line += "  %d(%d,%d v%d)" % [roundi(v.health), roundi(v.global_position.x - ArenaSite.X), roundi(v.global_position.z - ArenaSite.CENTER.z), roundi(v.forward_speed)]
			print("[derbi-test] %3d sn, %d temas, en sert %.1f:%s" % [t / 60, hits[0], hits[1], line])
	_check(d.last_end in ["kazandi", "kaybetti"] and d._t > 25.0 and d._t < 200.0, "lig %d: %s, %.0f sn, kalan rakip %d, bonus %d" % [i + 1, d.last_end, d._t, d.left(), d.bonus])
	_check(out == 0 and up == 0, "lig %d: kimse sahadan cikmadi (%d, %d)" % [i + 1, out, up])
	_check(float(slow) / n < 0.3, "lig %d: durarak gecen sure %%%d" % [i + 1, roundi(100.0 * slow / n)])


# ---------------------------------------------------------------- görüntüler

func _shots() -> void:
	var c := ArenaSite.CENTER
	game.daynight.hours = 15.5
	game.hud.visible = false
	_cam_at(c + Vector3(-62, 34, -78), c + Vector3(0, 0, -4))
	await _wait(1.0)
	await _save("1_disaridan")
	_cam_at(Vector3(ArenaSite.X - 9.0, 3.0, 16.0 * City.BLOCK - 7.0), ArenaSite.MARKER + Vector3(1, 4.6, 5), 62.0)
	await _wait(0.4)
	await _save("2_kapi")
	game.hud.visible = true
	await _to_marker()
	game.camera.take_view()
	d.level = 2
	await _wait(1.0)
	await _tap("talk")
	await _wait(0.4)
	await _save("3_pano")
	d.open = false
	d.level = 3
	d.enter_now(3, 0)
	await _wait(1.4)
	await _save("4_geri_sayim")
	for ch in d.car.get_children():
		if ch is PlayerController:
			ch.set_physics_process(false)
	await _until(func() -> bool: return d.state == "mac", 5.0)
	var ai := DerbyAI.new()
	ai.car = d.car
	ai.derby = d
	ai.held = false
	d.car.add_child(ai)
	await _wait(4.0)
	await _save("5_mac")
	await _wait(5.0)
	await _save("6_mac")
	game.hud.visible = false
	_cam_at(c + Vector3(24, 7, 19), c + Vector3(-2, 0, -2), 58.0)
	await _wait(1.0)
	await _save("7_tribun")
	game.daynight.hours = 22.5
	await _wait(3.0)
	await _save("8_gece")
	_cam_at(c + Vector3(-20, 3.0, -16), c + Vector3(4, 3, 14), 62.0)
	await _wait(1.0)
	await _save("9_gece_saha")
	_cam_at(c + Vector3(-70, 40, -90), c)
	await _wait(0.5)
	await _save("10_gece_uzak")
