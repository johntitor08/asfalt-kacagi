extends Node
## --kafadar-test: bayıltılan kişiye tükürme ve işeme (Taunt), sokaktan birini arabaya alma (Buddy).
## --kafadar-shot: ayrıca ekran görüntüleri.

var game: Game
var shot_mode := false
var _fails := 0
var _cam: Camera3D
var _at := Vector3.ZERO


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[kafadar] %s %s" % ["OK  " if ok else "HATA", what])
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
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://kafadar_shot_%s.png" % name))
	game.camera._cam.make_current()


func _stand(p: Vector3) -> OnFoot:
	if game.in_car():
		game._exit_car(true)
	var w := game.walker
	w.health = 100.0
	w.is_down = false
	w._set_pose(false)
	w.controls_enabled = true
	w.velocity = Vector3.ZERO
	w.global_position = p
	w.reset_physics_interpolation()
	game.arsenal.current = -1
	game.camera.yaw = 0.0
	w._visual.rotation.y = 0.0
	await _wait(0.2)
	return w


## brave: karşılık veren mi, kaçan mı.
func _ped(p: Vector3, brave: bool) -> Pedestrian:
	var h: Pedestrian = game.peds._make(Vector2i.ZERO, 0, 1)
	var s := h.look_seed
	while (absi(s / 11) % 100 < int(Brawl.BRAVE * 100.0)) != brave:
		s += 11
	h.look_seed = s
	game.peds._add(h, p)
	h._resnap()
	h.post(Vector3.BACK)
	return h


## Oyuncu gibi kamerayı rakibe çevirir: rakip etrafında döner, arkadan gelen yumruğa gard işlemez.
func _face(h: Variant) -> void:  # tipsiz: önceki rakip silinmiş olabilir
	if is_instance_valid(h) and is_instance_valid(game.walker):
		var to: Vector3 = h.global_position - game.walker.global_position
		game.camera.yaw = atan2(-to.x, -to.z)

func _key(on: bool) -> void:
	if on:
		Input.action_press("talk")
	else:
		Input.action_release("talk")


func _knock(brave: bool, z := -1.5) -> Pedestrian:
	var p := _ped(_at + Vector3(0, 0, z), brave)
	await _wait(0.1)
	game.brawl.knock_out(p, game.walker.global_position)
	await _until(func() -> bool: return p.is_on_floor() and game.taunt.victim == p, 2.0)
	return p


func _run() -> void:
	game.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.peds.set_physics_process(false)
	for p in game.peds.peds:
		if is_instance_valid(p):
			p.queue_free()
	game.peds.peds.clear()
	game.wanted.process_mode = Node.PROCESS_MODE_DISABLED
	game.daynight.hours = 14.0
	await _wait(0.8)
	_at = game.city.safe_point(game.city.lane_point(Vector2i(8, 7), Vector2i(9, 7), 25.0), true) + Vector3.UP * 0.05
	await _taunts()
	await _rides()
	print("[kafadar] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _taunts() -> void:
	var t := game.taunt
	var w := await _stand(_at)
	var up := _ped(_at + Vector3(0, 0, -1.6), true)
	await _wait(0.3)
	_check(t.prompt == "" and not t.start("spit"), "ayaktaki kişiye yapılmıyor")
	up.queue_free()
	await _wait(0.1)
	var fan := _ped(_at + Vector3(6.0, 0, -7.0), false)
	fan.leave_post()
	fan.pause_t = 0.0
	var p := await _knock(false)
	await _wait(0.2)
	_check(t.prompt.contains("tükür") and t.prompt.contains("işe") and game.hud.prompt.contains("tükür"), "ipucu: %s" % t.prompt)
	# kısa basış: tükürür
	_key(true)
	await _wait(0.1)
	_key(false)
	_check(await _until(func() -> bool: return t.mode == "spit", 0.5), "E'ye dokununca tükürüyor")
	await _wait(0.3)
	await _shot("tukurme", _at + Vector3(2.6, 1.6, -0.4), _at + Vector3(0, 1.0, -1.0))
	_check(await _until(func() -> bool: return t.mode == "" and p.has_meta("tukuruldu"), 2.0) and w._visual.emote == "", "tükürdü, duruş normale döndü")
	var nod := 0.0
	for i in 36:  # hareket sönerken baş yeniden geriye gidip öne savrulmamalı
		await get_tree().physics_frame
		nod = maxf(nod, absf(w._visual.head.rotation.x))
	_check(nod < 0.1, "tükürme bir kez oynadı (sonrasında baş %.2f rad)" % nod)
	_check(fan.pause_t > 0.0 and fan._visual.emote == "no", "gören başını sallıyor")
	_check(not t.prompt.contains("tükür"), "aynı kişiye ikinci kez tükürülmez")
	# basılı tutunca işer
	game.life.started = true
	game.life.needs.tuvalet = 20.0
	_key(true)
	_check(await _until(func() -> bool: return t.mode == "pee", 1.0), "basılı tutunca işiyor")
	await _wait(1.9)
	var gap := Taunt.body_mid(p) - w.global_position
	_check(is_instance_valid(t._stream) and absf(Vector2(gap.x, gap.z).length() - Taunt.STAND) < 0.3, "gövdenin başında duruyor (%.2f m)" % Vector2(gap.x, gap.z).length())
	_check(w.facing().dot(Vector3(gap.x, 0, gap.z).normalized()) > 0.95, "kurbana dönük")
	var back := -w.facing()
	var side := back.cross(Vector3.UP)
	await _shot("iseme", w.global_position + back * 3.0 + side * 1.6 + Vector3.UP * 1.9, w.global_position - back * 0.6 + Vector3.UP * 0.8)
	await _shot("iseme_yan", w.global_position + side * 3.0 + back * 0.6 + Vector3.UP * 1.5, w.global_position - back * 0.6 + Vector3.UP * 0.7)
	_check(p.is_down, "bitene kadar yerde")
	_check(await _until(func() -> bool: return t.mode == "", 4.0) and p.has_meta("isendi"), "bitti")
	_check(float(game.life.needs.tuvalet) > 80.0, "tuvalet ihtiyacı giderildi (%d)" % roundi(float(game.life.needs.tuvalet)))
	await _wait(0.4)
	_check(t.mode == "" and t.prompt == "", "tuş basılı kalsa da yeniden başlamıyor")
	_key(false)
	_check(int(game.stats["hakaret"]) == 2, "istatistik")
	p.queue_free()
	fan.queue_free()
	game.peds.peds.clear()
	# cesur olan kalkınca saldırır; hareket edince yarıda kesilir
	w = await _stand(_at)
	p = await _knock(true)
	_check(t.start("pee"), "ikinci kişi")
	await _wait(1.0)
	w.health -= 5.0
	_check(await _until(func() -> bool: return t.mode == "", 0.5) and w._visual.emote == "", "dayak yiyince kesiliyor")
	_check(await _until(func() -> bool: return not p.is_down, 11.0), "kalktı")
	await _wait(0.2)
	_check(p.fighter != null and p.rival == w, "hıncını almaya geliyor")
	p.queue_free()
	game.peds.peds.clear()
	game.life.started = false


## İstenen türde ve biniyor ya da binmiyor olan yaya.
func _rider(p: Vector3, kind: String, yes: bool) -> Pedestrian:
	var h: Pedestrian = game.peds._make(Vector2i.ZERO, 0, 1)
	while Buddy.kind_of(h.look_seed) != kind or (absi(h.look_seed / 13) % 100 >= 20) != yes:
		h.look_seed += 1
	game.peds._add(h, p)
	h._resnap()
	h.pause_t = 60.0
	return h


func _rides() -> void:
	var b := game.buddy
	game.wanted.reset()
	var xf := Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), game.city.lane_point(Vector2i(8, 7), Vector2i(9, 7), 25.0) + Vector3.UP * 0.9)
	if is_instance_valid(game.walker):
		game.walker.queue_free()
		game.walker = null
	game._spawn_player_car(xf)
	var car := game.player
	await _wait(1.0)
	var side := car.global_basis.x * 4.6
	var no := _rider(car.global_position + side - Vector3.UP * 0.6, "sakin", false)
	await _wait(0.4)
	_check(b.prompt != "", "ipucu: %s" % b.prompt)
	_check(not b.invite(no) and b.state == "" and no.has_meta("binmez"), "kimi binmek istemiyor")
	no.queue_free()
	game.peds.peds.clear()
	await _wait(1.2)
	# yere giden yolcu
	var p := _rider(car.global_position + side - Vector3.UP * 0.6, "sakin", true)
	await _wait(0.4)
	_key(true)
	await _wait(0.05)
	_key(false)
	_check(b.state == "geliyor", "E ile çağrıldı")
	await _wait(0.7)
	await _shot("biniyor", car.global_position + car.global_basis.x * 6.0 + Vector3(-3.0, 2.0, 0), car.global_position)
	_check(await _until(func() -> bool: return b.state == "icinde", 9.0) and is_instance_valid(car.rider) == car.see_through, "bindi")
	await _wait(0.1)
	_check(b.has_target and b.dest_name != "" and b.objective.contains(b.dest_name), "gideceği yer: %s" % b.objective)
	await _shot("icinde", car.global_position - car.global_basis.z * 4.6 + car.global_basis.x * 1.6 + Vector3.UP * 1.3, car.global_position + Vector3.UP * 0.2, 40.0)
	_check(not game.taxi.carrying and b.prompt != "E: \"Atla, gidelim!\"", "ikinci kişi çağrılmaz")
	var j := b.joy
	b._on_crash(null, 8.0)
	_check(b.joy < j, "çarpınca keyfi kaçtı (%d)" % roundi(b.joy))
	b.joy = 80.0
	var money := game.economy.money
	car.global_position = b.target_pos + Vector3.UP * 0.9 + (car.global_position - b.target_pos).normalized() * 5.0
	car.linear_velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	_check(await _until(func() -> bool: return b.state == "", 4.0) and game.economy.money > money, "vardı, yakıt parası +%d" % (game.economy.money - money))
	_check(not is_instance_valid(car.rider) and game.peds.peds.size() == 1 and game.peds.peds[0].has_meta("binmez"), "indi, yürüyüp gidiyor")
	await _wait(0.2)
	game.peds.peds[0].queue_free()
	game.peds.peds.clear()
	# gaz isteyen
	car.global_transform = xf
	car.linear_velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	await _wait(3.0)
	p = _rider(car.global_position + side - Vector3.UP * 0.6, "gaz", true)
	_check(b.invite(p) and await _until(func() -> bool: return b.state == "icinde", 9.0) and not b.has_target, "gaz isteyen bindi")
	j = b.joy
	b._feel(car, 38.0, 1.0)
	_check(b.joy > j + 5.0, "hızdan keyif alıyor")
	b.joy = 100.0
	money = game.economy.money
	await _wait(0.2)
	_check(b.done and game.economy.money > money, "doyunca ödüyor")
	_check(await _until(func() -> bool: return b.state == "", 6.0), "durunca indi")
	game.peds.peds.clear()
	# motosiklette arkada oturur
	game.player.queue_free()
	game._spawn_player_car(xf, Color(0.75, 0.1, 0.1), 100.0, false, null, "moto")
	await _wait(3.0)
	var bike := game.player
	p = _rider(bike.global_position + bike.global_basis.x * 3.0 - Vector3.UP * 0.4, "gaz", true)
	_check(b.invite(p) and await _until(func() -> bool: return b.state == "icinde", 9.0) and is_instance_valid(bike.rider), "motosiklette arkana biniyor")
	await _wait(0.3)
	await _shot("motor", bike.global_position - bike.global_basis.x * 3.0 + bike.global_basis.z * 0.8 + Vector3.UP * 1.0, bike.global_position + Vector3.UP * 0.5)
	b.reset()
	_check(not is_instance_valid(bike.rider), "sıfırlanınca iner")
	bike.queue_free()
	game._spawn_player_car(xf)
	car = game.player
	game.peds.peds.clear()
	# araçtan uzaklaşınca, polis varken, hurda
	await _wait(3.0)
	p = _rider(car.global_position + side - Vector3.UP * 0.6, "geveze", true)
	b.invite(p)
	await _until(func() -> bool: return b.state == "icinde", 9.0)
	_check(game.capture_state().size() > 0, "yolcu varken kayıt alınıyor")
	game._exit_car(true)
	await _wait(0.3)
	_check(b.state == "icinde", "sen inince bekliyor")
	game.walker.global_position += Vector3(40, 0, 0)
	_check(await _until(func() -> bool: return b.state == "", 2.0) and not is_instance_valid(car.rider), "uzaklaşınca indi")
	game.wanted.add_heat(1.2, "")
	game.walker.queue_free()
	game.walker = null
	game._spawn_player_car(xf)
	await _wait(3.0)
	p = _rider(game.player.global_position + side - Vector3.UP * 0.6, "sakin", true)
	_check(not b.invite(p) and b.state == "", "polis peşindeyken kimse binmez")
	game.wanted.reset()
	await _wait(1.2)
	b.invite(p)
	b.reset()
	_check(b.state == "" and not b.has_target, "sıfırlanınca temiz")
