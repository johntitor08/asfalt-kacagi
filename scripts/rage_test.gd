extends Node
## --rage-test: öfkeli sürücü (gerçek çarpışmada durup inme, görünümün korunması, ateş, karşılığın suç
## sayılmaması, vurulunca aracın sahipsiz kalması, uzaklaşınca dönüp yola devam, aracı çalınca, yayayken
## çarpılınca, engeller ve kayıt yükleme). --rage-shot: ayrıca görüntü (pencereli).

var game: Game
var shot_mode := false
var _fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[ofketest] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


## Koşul sağlanana dek (en çok t saniye) bekler.
func _until(cond: Callable, t: float) -> bool:
	var left := t
	while left > 0.0:
		if cond.call():
			return true
		await get_tree().physics_frame
		left -= 1.0 / Engine.physics_ticks_per_second
	return cond.call()


func _setup(in_car: bool) -> void:
	var d := {"para": game.economy.money, "saat": 12.0, "istatistik": game.stats.duplicate(true), "aracta": in_car}
	var xf := _road(0.0)
	if in_car:
		d["arac_tur"] = "sedan"
		d["arac_konum"] = xf
	else:
		d["yaya_konum"] = xf.origin + Vector3(1.0, 0.2, 0)
	game.apply_state(d)
	await _wait(0.5)
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.traffic.cars.clear()
	game.traffic.set_physics_process(false)  # yalnızca testin koyduğu araç olsun
	game.wanted.reset()
	game.rage.reset()
	game.rage.enabled = true
	game.rage.chance = 1.0
	game.rage.fist_chance = 0.0  # yumrukla geleni --brawl-test dener
	await _wait(0.1)


## (3,3)-(3,4) yolunun sağ şeridinde, ortadan m metre ileride (gidiş yönünde).
func _road(m: float) -> Transform3D:
	var a := game.city.node_pos(Vector2i(3, 3))
	var b := game.city.node_pos(Vector2i(3, 4))
	var dir := (b - a).normalized()
	var p := (a + b) * 0.5 + dir * m + dir.cross(Vector3.UP) * City.LANE
	return Transform3D(Basis.looking_at(dir, Vector3.UP), p + Vector3.UP * 0.5)


func _npc(m: float) -> Vehicle:
	var xf := _road(m)
	var v := game._spawn_ai_car({"pos": xf.origin - Vector3.UP * 0.5, "from": Vector2i(3, 3), "to": Vector2i(3, 4), "dir": -xf.basis.z}, false)
	game.traffic.cars.append(v)
	return v


## Sıradan (motosiklet olmayan) bir trafik aracı.
func _car(m: float) -> Vehicle:
	for k in 40:
		var v := _npc(m)
		if v.moto == null:
			return v
		game.traffic.cars.erase(v)
		v.free()
	return null


func _out(v: Vehicle) -> bool:
	game.rage.on_crash(v, 8.0)
	return await _until(func() -> bool: return game.rage.state == "fight", 6.0)


func _run() -> void:
	var r := game.rage
	_check(not r.enabled, "eski testlerde kapali")

	# --- gerçek çarpışma, ateş, vurulma
	await _setup(true)
	var v := _car(9.0)
	v.linear_velocity = Vector3.ZERO
	var look: Color = v.driver.shirt_color if is_instance_valid(v.driver) else Color.BLACK
	var had := is_instance_valid(v.driver)
	game.player.linear_velocity = -game.player.global_basis.z * 20.0
	_check(await _until(func() -> bool: return r.state == "stopping", 3.0), "gercek carpisma surucuyu kizdirdi")
	_check(await _until(func() -> bool: return r.state == "fight", 6.0), "surucu durup indi")
	_check(r.car == v and v.linear_velocity.length() < 2.0 and not is_instance_valid(v.driver) or not had, "arac duruyor, koltuk bos")
	_check(not had or r.man._visual.shirt_color == look, "inen adam direksiyondaki surucuyle ayni")
	_check(r.man.weapon_kind() == 0 and r.blips().size() == 1, "elinde tabanca, haritada isaretli")
	await _wait(0.6)
	if shot_mode:
		await _photo()
	game.player.health = 100.0
	var hp := game.player.health
	_check(await _until(func() -> bool: return game.player.health < hp, 14.0), "oyuncunun aracina ates etti")
	_check(is_instance_valid(v) and not v.is_destroyed, "kendi aracini vurmadi")
	game.wanted.clear("")
	var man := r.man
	var kind := Combat.apply({"collider": man, "position": man.global_position}, 10.0, game.player.global_position)
	game.arsenal._judge([kind] as Array[String])
	_check(kind == "gang" and game.wanted.heat == 0.0, "ona ates etmek suc degil (%s)" % kind)
	man.take_hit(500.0, game.player.global_position)
	await _wait(0.2)
	_check(r.state == "idle" and r.last_end == "vuruldu" and r.cooldown > 50.0, "vurulunca olay bitti")
	_check(v.ai == null and game.abandoned.has(v) and not game.traffic.cars.has(v), "araci sahipsiz kaldi")
	_check(not r.on_crash(_car(40.0), 9.0), "hemen ardindan yenisi baslamaz")

	# --- uzaklaşınca döner ve yola devam eder
	await _setup(true)
	v = _car(14.0)
	_check(await _out(v), "ikinci surucu indi")
	await _wait(1.0)
	game.player.place(_road(-75.0))
	_check(await _until(func() -> bool: return r.state == "return", 2.0), "oyuncu uzaklasinca vazgecti")
	_check(await _until(func() -> bool: return r.state == "idle", 25.0) and r.last_end == "bindi", "aracina bindi (%s)" % r.last_end)
	_check(not had or is_instance_valid(v.driver), "yeniden direksiyonda")
	_check(await _until(func() -> bool: return v.forward_speed > 4.0, 12.0), "yoluna devam etti")

	# --- süre dolunca döner; dönerken vurulursa yeniden saldırır
	await _setup(true)
	v = _car(14.0)
	await _out(v)
	r.man.global_position = _road(34.0).origin  # aracından uzakta: dönmesi sürsün
	r._t = RoadRage.FIGHT_TIME + 1.0
	await _wait(0.1)
	_check(r.state == "return" and not r.man.hostile, "sure dolunca vazgecti")
	r.man.take_hit(5.0, game.player.global_position)
	await _wait(0.1)
	_check(r.state == "fight" and r.man.hostile, "donerken vurulunca yeniden saldirdi")
	game.wanted.add_heat(1.2, "")
	await _wait(0.1)
	_check(r.state == "return", "oyuncu aranmaya baslayinca vazgecti")

	# --- yayayken çarpılma, aracını çalma
	await _setup(false)
	v = _car(-12.0)
	game.walker.knock_down(v, Vector3(0, 0, 6.0))
	_check(r.state == "stopping", "yayaya carpan surucu durdu")
	_check(await _until(func() -> bool: return r.state == "fight", 6.0) and not game.walker.is_down, "yaya kalkinca indi")
	var n := game.peds.get_child_count()
	game.walker.health = 100.0
	game.walker.global_position = game._exit_point(v) + Vector3.UP * 0.2
	await get_tree().physics_frame
	_check(game._try_enter() and game.player == v, "oyuncu araci aldi")
	_check(game.peds.get_child_count() <= n and r.state == "fight" and r.car == null, "icinden ikinci bir surucu cikmadi, adam saldirmayi surduruyor")
	game.player.place(_road(-80.0))
	_check(await _until(func() -> bool: return r.state == "idle", 5.0) and r.last_end == "gitti", "araci calinan surucu geride kaldi (%s)" % r.last_end)

	# --- engeller
	await _setup(true)
	v = _car(20.0)
	r.chance = 0.0
	_check(not r.on_crash(v, 9.0) and not r.on_crash(v, 9.0), "her carpisma kizdirmaz")
	r.chance = 1.0
	_check(not r.on_crash(v, 9.0), "ayni kazada ikinci zar yok")
	r.reset()
	_check(not r.on_crash(v, 2.0), "hafif temas saymaz")
	game.wanted.add_heat(1.2, "")
	_check(not r.on_crash(v, 9.0), "aranirken olmaz")
	game.wanted.reset()
	game.snatch.active = true
	_check(not r.on_crash(v, 9.0), "kapkac surerken olmaz")
	game.snatch.active = false
	game.heist.active = true
	_check(not r.on_crash(v, 9.0), "soygun surerken olmaz")
	game.heist.active = false
	game.player.is_police = true
	_check(not r.on_crash(v, 9.0), "polis aracindaki oyuncuya olmaz")
	game.player.is_police = false
	game.traffic.cars.erase(v)
	_check(not r.on_crash(v, 9.0), "trafik disi araca olmaz")
	game.traffic.cars.append(v)
	_check(await _out(v), "engeller kalkinca oldu")
	var g := r.man
	await _setup(true)
	_check(r.state == "idle" and not is_instance_valid(g) and r.cooldown == 0.0, "kayit yuklenince sifirlandi")

	# --- gerçek olasılık: yaklaşık dört çarpışmada bir
	v = _car(20.0)
	r.chance = 0.25
	var hits := 0
	for k in 600:
		r._roll_cd = 0.0
		if r.on_crash(v, 9.0):
			hits += 1
			r.reset()
	_check(hits > 100 and hits < 200, "yaklasik dort carpismadan biri (%d/600)" % hits)

	print("[ofketest] SONUC: %s" % ("TAMAM" if _fails == 0 else "%d HATA" % _fails))
	get_tree().quit(1 if _fails > 0 else 0)


func _photo() -> void:
	var man := game.rage.man
	var cam := Camera3D.new()
	add_child(cam)
	var side := man.facing().cross(Vector3.UP)
	cam.look_at_from_position(man.global_position + side * 4.2 + man.facing() * 2.6 + Vector3.UP * 2.0, man.global_position + Vector3.UP * 1.3 - man.facing() * 0.4)
	cam.fov = 60.0
	cam.current = true
	for k in 3:
		await _wait(0.5)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://rage_shot_%d.png" % k))
	cam.current = false
	cam.queue_free()
	game.camera._cam.make_current()
