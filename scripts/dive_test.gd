extends Node
## --dalis-test: Derin Mavi. Çukurun dibi, istasyon, dalma ve yüzeye çıkma, nefes ve takım, istiridye, amfora,
## kasa (batığın içinden ulaşılır), köpekbalığı ve zıpkın, çukurun sınırı, polisten saklanma, sis, kayıt.
## --dalis-shot: yalnızca görüntüler.

const FINGERPRINT := "88cdc321"

var game: Game
var dive: Dive
var shot_mode := false
var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[dalis-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://dalis_shot_%s.png" % n))
	print("[dalis-test] goruntu: %s" % n)


func _release() -> void:
	for a in ["accelerate", "brake", "steer_left", "steer_right", "handbrake", "sprint", "talk", "look_back"]:
		Input.action_release(a)


func _tap(a: String) -> void:
	Input.action_press(a)
	await _frames(2)
	Input.action_release(a)
	await _frames(2)


func _state(extra := {}) -> Dictionary:
	var d := {"aracta": false, "para": 20000, "saat": 12.0, "yaya_konum": DiveSite.DECK + Vector3(4, 0.1, 1)}
	d.merge(extra, true)
	return d


func _load(extra := {}) -> OnFoot:
	_release()
	game.apply_state(_state(extra))
	await _frames(15)
	game.traffic.set_physics_process(false)
	dive.calm = 9999.0
	return game.walker


## C'ye göre (x, z) noktasında dalmış durumda; y: derinlik (dipten değil, yüzeyden).
func _under(x: float, z: float, y: float, extra := {}) -> OnFoot:
	var w: OnFoot = await _load({"yaya_konum": Vector3(DiveSite.C.x + 30.0, -0.9, DiveSite.C.z - 30.0)}.merged(extra))
	await _frames(20)
	dive.begin(w)
	await _frames(2)
	w._dive_t = 0.7
	w.global_position = Vector3(DiveSite.C.x + x, y, DiveSite.C.z + z)
	w.velocity = Vector3.ZERO
	w.reset_physics_interpolation()
	await _frames(3)
	return w


func _look(w: OnFoot, at: Vector3) -> void:
	var d := at - w.global_position - Vector3.UP
	game.camera.yaw = atan2(-d.x, -d.z)
	game.camera._pitch = clampf(asin(d.normalized().y) / 1.2 - 0.22, -1.1, 1.05)


func _gear(n: int) -> Dictionary:
	return {"deniz": {"dalis": {"takim": n, "tanitim": true}}}


func _run() -> void:
	dive = game.sea.dive
	game.hud.hints = not shot_mode
	await _frames(5)
	if shot_mode:
		await _shots()
		get_tree().quit(1 if _fails > 0 else 0)
		return
	await _site_test()
	await _breath_test()
	await _shop_test()
	await _loot_test()
	await _shark_test()
	await _edge_test()
	_remote_test()
	await _state_test()
	print("[dalis-test] SONUC: %s" % ("TAMAM" if _fails == 0 else "%d HATA" % _fails))
	get_tree().quit(1 if _fails > 0 else 0)


func _ray_y(x: float, z: float, from := -3.4) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, -60, z), 1)
	var hit := game.get_world_3d().direct_space_state.intersect_ray(q)
	return -99.0 if hit.is_empty() else (hit.position as Vector3).y


func _site_test() -> void:
	_check("%08x" % game.city.fingerprint() == FINGERPRINT, "yerlesimin parmak izi ayni")
	var bad := 0
	for k in 200:
		var p := Vector2(randf_range(-95, 95), randf_range(-85, 85))
		var want := DiveSite.floor_y(DiveSite.C.x + p.x, DiveSite.C.z + p.y)
		if want < -4.5 and absf(_ray_y(DiveSite.C.x + p.x, DiveSite.C.z + p.y) - want) > 1.0:
			bad += 1
	_check(bad <= 2, "dibin carpismasi gorunen yuzeyde (%d/200 sapti)" % bad)
	_check(absf(_ray_y(DiveSite.C.x + 140.0, DiveSite.C.z, -1.0) + 3.0) < 0.05 and absf(_ray_y(DiveSite.C.x - 300.0, DiveSite.C.z + 40.0, -1.0) + 3.0) < 0.05, "cukurun disinda deniz tabani 3 m")
	var t0 := Time.get_ticks_msec()
	dive.site.wake(true)
	dive._wake_life()
	print("[dalis-test] dip %d ms'de kuruldu" % (Time.get_ticks_msec() - t0))
	await _frames(3)
	_check(dive._oysters.size() == Dive.OYSTERS and dive._amph.size() == Dive.AMPHORAS.size(), "%d istiridye, %d amfora" % [dive._oysters.size(), dive._amph.size()])
	for i in dive._amph.size():
		_check(dive._free(dive._amph[i].global_position + Vector3(0, 0.2, 0)) and DiveSite.inside(dive._amph[i].global_position, 0.88), "amfora %d acikta (%.0f m)" % [i, -dive._amph[i].global_position.y])
	var w: OnFoot = await _load()
	_check(w.global_position.y > 0.3 and not w.swimming, "istasyonun guvertesinde duruyor")
	await _frames(40)
	var i := Sea.MOORINGS.size() - 1
	_check(is_instance_valid(game.sea.boats[i]) or not game.sea.enabled, "istasyonun teknesi bagli")
	var wreck := DiveSite.on_floor(DiveSite.WRECK.x, DiveSite.WRECK.y)
	_check(_ray_y(wreck.x + 1.0, wreck.z - 9.0) > wreck.y + 1.0, "batik kati")


func _breath_test() -> void:
	var w: OnFoot = await _load({"yaya_konum": Vector3(DiveSite.C.x + 30.0, -0.9, DiveSite.C.z - 30.0)})
	await _frames(20)
	_check(w.swimming and dive.prompt == "E: Dal", "suda \"E: Dal\" yaziyor")
	await _tap("talk")
	await _frames(40)
	_check(w.diving and dive.depth() > 1.5, "dalti (%.1f m)" % dive.depth())
	await _frames(20)
	_check(game.camera._cam.global_position.y < -0.2 and Dive.view > 0.0, "kamera suyun altinda (%.2f)" % game.camera._cam.global_position.y)
	_check(game.daynight.env.fog_density > 0.02 and dive.site.under.visible, "su alti sisi acik")
	_check(game.saves.block_reason() != "", "su altinda kayit yok")
	game.camera._pitch = -1.0
	Input.action_press("accelerate")
	await _frames(240)
	_check(dive.depth() > 8.0, "asagi bakip ileri: %.1f m" % dive.depth())
	Input.action_release("accelerate")
	var a0 := dive.air
	await _frames(60)
	_check(absf(a0 - dive.air - 1.0) < 0.1, "saniyede 1 sn hava gider")
	dive.air = 0.2
	var h0 := w.health
	await _frames(120)
	_check(w.health < h0 - 10.0 and w.health > h0 - 30.0, "havasiz can azalir (%.0f -> %.0f)" % [h0, w.health])
	Input.action_press("handbrake")
	for k in 600:
		await get_tree().physics_frame
		if not w.diving:
			break
	Input.action_release("handbrake")
	_check(not w.diving and w.swimming, "Bosluk ile yuzeye cikti")
	await _frames(60)
	_check(is_equal_approx(dive.air, Dive.BREATH) and Dive.view < 0.0, "yuzeyde nefes doldu, goruntu normale dondu")
	_check(game.daynight.env.fog_density < 0.02, "sis normale dondu")
	_check(absf(w._visual.position.length()) < 0.8, "govde yerinde")


func _shop_test() -> void:
	var w: OnFoot = await _load({"yaya_konum": DiveSite.SHOP + Vector3(0, 0.1, 1.0), "para": 5000})
	await _frames(10)
	_check(dive.prompt.contains("Dalış takımı"), "istasyonda takim satilir: %s" % dive.prompt)
	await _tap("talk")
	_check(dive.gear == 1 and game.economy.money == 5000 - Dive.GEAR_PAY, "takim alindi")
	await _tap("talk")
	_check(dive.gear == 2 and game.economy.money == 5000 - Dive.GEAR_PAY - Dive.BIG_PAY and dive.capacity() == Dive.BIG_TANK, "buyuk tup alindi")
	await _tap("talk")
	_check(dive.gear == 2 and is_instance_valid(w), "fazlasi satilmaz")


func _loot_test() -> void:
	var w: OnFoot = await _under(0, 0, -10.0, _gear(1))
	_check(dive.gear == 1 and w._gear.size() >= 5, "takim uzerinde (%d parca)" % w._gear.size())
	var m := game.economy.money
	var o: Node3D = dive._oysters[0].node
	w.global_position = o.global_position + Vector3(0.5, -0.1, 0.5)
	await _frames(3)
	_check(dive.prompt.contains("İstiridye"), "istiridye ipucu")
	await _tap("talk")
	_check(game.economy.money == m + dive.last_pearl and dive.last_pearl >= 0, "istiridye: %d" % dive.last_pearl)
	await _frames(3)
	_check(not dive.prompt.contains("İstiridye"), "ayni istiridye hemen dolmaz")
	var n := {"bos": 0, "beyaz": 0, "siyah": 0}
	for k in 600:
		dive._open(dive._oysters[1])
		n["bos" if dive.last_pearl == 0 else ("siyah" if dive.last_pearl == 900 else "beyaz")] += 1
	_check(n.bos > 90 and n.bos < 180 and n.siyah > 22 and n.siyah < 80, "inci oranlari %s" % n)
	m = game.economy.money
	for i in Dive.AMPHORAS.size():
		w.global_position = dive._amph[i].global_position + Vector3(0, 0.1, 0.9)
		w.velocity = Vector3.ZERO
		await _frames(3)
		await _tap("talk")
	_check(dive.found.size() == 8 and game.economy.money == m + 8 * Dive.AMPHORA_PAY + Dive.AMPHORA_ALL, "sekiz amfora toplandi (%d)" % dive.found.size())
	# batığın kırık ağzından kasaya yüzülebiliyor mu?
	var s := dive.site.safe_xf
	var arka: Node3D = dive.site.under.find_child("arka", true, false)
	var mouth: Vector3 = arka.global_transform * Vector3(0.2, 2.4, 0.2)
	w.global_position = mouth - Vector3.UP * 0.9 - arka.global_basis.z * 2.0
	w.velocity = Vector3.ZERO
	Input.action_press("accelerate")
	var reached := false
	for k in 500:
		_look(w, s.origin + s.basis.y * 0.8)
		await get_tree().physics_frame
		if dive.prompt.contains("kasa"):
			reached = true
			break
	Input.action_release("accelerate")
	_check(absf(s.origin.y - DiveSite.floor_y(s.origin.x, s.origin.z)) < 0.15, "kasa kuma gomulu degil")
	_check(reached, "batigin icinden kasaya ulasilir (kalan %.1f m)" % dive.center().distance_to(s.origin))
	m = game.economy.money
	Input.action_press("talk")
	await _frames(int(Dive.SAFE_TIME * 60.0) - 20)
	_check(not dive.safe_open, "kasa hemen acilmaz")
	await _frames(40)
	Input.action_release("talk")
	_check(dive.safe_open and game.economy.money == m + Dive.SAFE_PAY, "kaptanin kasasi acildi")
	_check(int(game.stats.get("amfora", 0)) == 8, "istatistik")


func _shark_test() -> void:
	var w: OnFoot = await _under(-30, -20, -10.0, _gear(1))
	for s in dive.sharks:
		var low := INF
		for k in 1500:  # tam tur: dibe girmesin, gemiye çarpmasın
			s.step(1.0 / 15.0, false)
			low = minf(low, s.global_position.y - DiveSite.floor_y(s.global_position.x, s.global_position.z))
		_check(low > 1.0 and DiveSite.inside(s.global_position, 0.95), "kopekbaligi dolaniyor (dipten en az %.1f m)" % low)
	var s := dive.sharks[0]
	s.position = dive.center() + Vector3(14, 0, 0)
	s.state = Shark.GEZ
	dive.sharks[1].position = DiveSite.C + Vector3(60, -12, 0)
	dive.calm = 0.0
	var h := w.health
	var saw_circle := false
	var saw_charge := false
	for k in 1200:
		await get_tree().physics_frame
		saw_circle = saw_circle or (dive.hunter != null and dive.hunter.state == Shark.CEMBER)
		saw_charge = saw_charge or (dive.hunter != null and dive.hunter.state == Shark.SALDIR)
		if w.health < h:
			break
	_check(saw_circle and saw_charge and is_equal_approx(w.health, h - Shark.BITE), "once dondu, sonra isirdi (can %.0f)" % w.health)
	_check(dive.hunter == null and dive.calm > 5.0, "isirinca uzaklasir")
	s.position = dive.center() + Vector3(0, 0, -9)
	s.vel = Vector3.RIGHT * 2.0
	s.state = Shark.CEMBER
	s._left = 99.0
	dive.hunter = s
	await _frames(1)
	dive.fire_at(dive.center(), s.global_position + s.vel * 0.3)
	await _frames(40)
	_check(s.state == Shark.KAC and dive.hunter == null and dive.calm > 20.0, "zipkin kacirdi")
	_check(dive._bolts.is_empty() or (dive._bolts[0].t as float) < 3.0, "ok temizlenir")
	dive.calm = 0.0
	dive.hunter = null
	s.state = Shark.SALDIR
	s._left = 3.0
	s.position = dive.center() + Vector3(0, -2, -14)
	w.global_position.y = -1.6
	Input.action_press("handbrake")
	await _frames(70)
	Input.action_release("handbrake")
	_check(not w.diving and s.state == Shark.GEZ and w.health > 70.0, "yuzeye cikani kovalamaz")


func _edge_test() -> void:
	var w: OnFoot = await _under(70, 0, -8.0, _gear(2))
	game.camera.yaw = -PI * 0.5
	game.camera._pitch = -0.22
	Input.action_press("accelerate")
	Input.action_press("sprint")
	await _frames(900)
	_check(w.diving, "kenarda su altinda kaldi (%.1f m)" % -w.global_position.y)
	_check(DiveSite.rim(w.global_position.x, w.global_position.z) < 1.0, "cukurdan disari yuzulemez (%.2f)" % DiveSite.rim(w.global_position.x, w.global_position.z))
	_release()
	game.wanted.add_heat(4.0, "")
	_check(not game.sea.patrol._sees(game.sea.boats[-1] if is_instance_valid(game.sea.boats[-1]) else game.sea.spawn(0), w), "sahil polisi dalgici goremez")
	game.wanted.reset()
	var car: Vehicle = game.sea.boats[-1]
	_check(car == null or not game._try_enter(), "su altindan tekneye binilmez")


## Online: suyun altındaki başka oyuncu yüzer gibi yatay görünür, çıkınca doğrulur.
func _remote_test() -> void:
	var r := RemoteWalker.new()
	game.add_child(r)
	r.global_position = DiveSite.C + Vector3(0, -9, 0)
	var s := {"flags": 0, "vel": Vector3(0, 0, -3), "weapon": -1, "rot": Quaternion.IDENTITY}
	for k in 90:
		r.apply_net(s, 1.0 / 60.0)
	_check(r._visual.rotation.x < -1.1, "online dalgic yatay (%.2f)" % r._visual.rotation.x)
	r.global_position.y = -0.9
	r.apply_net(s, 1.0 / 60.0)
	_check(is_zero_approx(r._visual.rotation.x) and r._visual.position == Vector3.ZERO, "yuzeyde dogrulur")
	r.queue_free()


func _state_test() -> void:
	await _load(_gear(2).merged({"deniz": {"dalis": {"takim": 2, "amfora": [0, 3], "kasa": true}}}, true))
	var d := game.capture_state()
	_check(int(d.deniz.dalis.takim) == 2 and d.deniz.dalis.amfora == [0, 3] and d.deniz.dalis.kasa, "kayit yazildi")
	_check(not dive._amph[0].visible and dive._amph[1].visible, "alinan amfora gorunmez")
	await _load({"deniz": {}})
	_check(dive.gear == 0 and dive.found.is_empty() and not dive.safe_open and dive.air == Dive.BREATH, "yeni oyunda sifirlanir")
	var w: OnFoot = await _under(0, 0, -12.0)
	w.take_hit(500.0, w.global_position + Vector3.UP)
	await _frames(260)
	_check(game.game_state == "play" and Dive.view < 0.0 and dive.diver() == null, "derinde yaralanan hastaneye doner")
	_check(game.daynight.env.fog_density < 0.02, "sis temiz")


# ---------------------------------------------------------------- görüntüler

func _hold(secs: float) -> void:
	await get_tree().create_timer(secs, true, true).timeout


func _shots() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sahne="):
			only = a.substr(8)
	var list := {"istasyon": _s_station, "dalis": _s_swim, "batik": _s_wreck, "tapinak": _s_temple, "kopek": _s_shark, "yosun": _s_kelp, "kasa": _s_safe, "gece": _s_night, "yuzey": _s_up, "inci": _s_pearl, "harita": _s_map}
	for k: String in list:
		if only == "" or only.split(",").has(k):
			await (list[k] as Callable).call()
			await _shot(k)
			_release()


func _view(w: OnFoot, yaw_deg: float, pitch: float, secs := 1.0) -> void:
	game.camera.yaw = deg_to_rad(yaw_deg)
	game.camera._pitch = pitch
	w.reset_physics_interpolation()
	await _hold(secs)


func _s_station() -> void:
	var w: OnFoot = await _load({"yaya_konum": DiveSite.DECK + Vector3(5.5, 0.1, 3.4)})
	await _view(w, 38, -0.12, 2.0)


func _s_swim() -> void:
	var w: OnFoot = await _under(-18, -30, -7.0, _gear(1))
	Input.action_press("accelerate")
	await _view(w, 205, -0.25, 1.6)


func _s_wreck() -> void:
	var w: OnFoot = await _under(-12, -14, -15.0, _gear(1))
	Input.action_press("accelerate")
	await _view(w, 232, -0.2, 1.2)


func _s_temple() -> void:
	var w: OnFoot = await _under(-38, 8, -13.5, _gear(1))
	Input.action_press("accelerate")
	await _view(w, 170, -0.25, 1.0)


func _s_shark() -> void:
	var w: OnFoot = await _under(-24, -10, -11.0, _gear(1))
	game.camera.yaw = deg_to_rad(200)
	game.camera._pitch = -0.05
	await _hold(0.6)
	var f := -Vector3.FORWARD.rotated(Vector3.UP, game.camera.yaw)
	var s := dive.sharks[0]
	s.position = dive.center() - f * 7.5 + Vector3(-3.2, 0.9, 0)
	s.vel = (dive.center() - s.position).normalized().rotated(Vector3.UP, 0.7) * 5.0
	s.state = Shark.SALDIR
	s._left = 3.0
	dive.hunter = s
	await _hold(0.3)


func _s_kelp() -> void:
	var w: OnFoot = await _under(40, -2, -10.0, _gear(1))
	Input.action_press("accelerate")
	await _view(w, 285, 0.0, 1.2)


func _s_safe() -> void:
	var w: OnFoot = await _under(0, 0, -20.0, _gear(1))
	var arka: Node3D = dive.site.under.find_child("arka", true, false)
	w.global_position = arka.global_transform * Vector3(0.2, 1.9, 4.6) - Vector3.UP * 0.6
	_look(w, dive.site.safe_xf.origin)
	w.reset_physics_interpolation()
	await _hold(1.0)


func _s_night() -> void:
	var w: OnFoot = await _under(-4, -20, -17.0, _gear(1).merged({"saat": 23.5}))
	Input.action_press("accelerate")
	await _view(w, 200, -0.3, 1.2)


func _s_up() -> void:
	var w: OnFoot = await _under(-6, -20, -6.0, _gear(1))
	await _view(w, 40, 0.75, 1.2)


func _s_pearl() -> void:
	var w: OnFoot = await _under(0, 0, -10.0, _gear(1))
	var o: Node3D = dive._oysters[2].node
	w.global_position = o.global_position + Vector3(1.1, 0.0, 0.9)
	_look(w, o.global_position)
	w.reset_physics_interpolation()
	await _hold(0.8)
	dive._open(dive._oysters[2])
	await _hold(0.6)


func _s_map() -> void:
	var w: OnFoot = await _load({"yaya_konum": DiveSite.DECK + Vector3(5.5, 0.1, 3.4)})
	await _view(w, 38, -0.9, 0.5)
