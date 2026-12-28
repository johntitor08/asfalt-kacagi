extends Node
## --land-test: Poyraz kıtası ve adalar. Yol ağı, GPS, trafik, yayalar, polis, kumsal, adalar, tekneler, feribot,
## dönme dolap, kaplıca, silah ustası, keşifler ve eserler, başarımlar, harita, kayıt.
## --land-shot: yalnızca görüntüler.

const FINGERPRINT := "88cdc321"
const B := City.BLOCK

var game: Game
var city: City
var pz: Poyraz
var shot_mode := false
var _fails := 0
var _cam: Camera3D
var _hour := -1.0             # görüntülerde saat (kayıt yükleme 17:00 yapar)


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[land-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _release() -> void:
	for a in ["accelerate", "brake", "steer_left", "steer_right", "handbrake", "sprint", "talk", "interact"]:
		Input.action_release(a)


func _tap(a: String) -> void:
	Input.action_press(a)
	await _frames(2)
	Input.action_release(a)
	await _frames(2)


func _clear_traffic(on := false) -> void:
	game.traffic.set_physics_process(on)
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.free()
	game.traffic.cars.clear()
	game.wanted._spawn_timer = INF
	for c in game.wanted.police:
		if is_instance_valid(c):
			c.free()
	game.wanted.police.clear()


func _car(at: Vector3, dir := Vector3.RIGHT, money := 5000) -> Vehicle:
	_release()
	game.apply_state({"aracta": true, "arac_tur": "sedan", "arac_renk": Color(0.85, 0.1, 0.1), "para": money,
		"arac_konum": Transform3D(Basis.looking_at(dir), Vector3(at.x, at.y + 0.9, at.z))})
	await _frames(30)
	_clear_traffic()
	if _hour >= 0.0:
		game.daynight.hours = _hour
	return game.player


## Yayayı tam verilen yere koyar (kayıt düzeltmesi onu yola taşımasın).
func _foot(at: Vector3, money := 5000) -> OnFoot:
	_release()
	game.apply_state({"aracta": false, "para": money, "yaya_konum": at})
	game.walker.global_position = at + Vector3.UP * 0.15
	game.walker.reset_physics_interpolation()
	await _frames(20)
	_clear_traffic()
	if _hour >= 0.0:
		game.daynight.hours = _hour
	return game.walker


func _walk(dir: Vector3, secs: float, stop := INF) -> void:
	var t := 0.0
	var from := game.walker.global_position
	while t < secs and game.walker.global_position.distance_to(from) < stop:
		game.camera.yaw = atan2(-dir.x, -dir.z)
		game.camera._mouse_idle = 0.0
		Input.action_press("accelerate")
		await get_tree().physics_frame
		t += 1.0 / 60.0
	Input.action_release("accelerate")


func _run() -> void:
	city = game.city
	pz = game.poyraz
	game.menu.set_process_unhandled_input(false)
	game.arsenal.set_physics_process(false)
	game.daynight.hours = 14.0
	if shot_mode:
		await _scenes()
	else:
		game.peds.set_physics_process(false)
		await _nav()
		await _ground()
		await _islands()
		await _life()
		await _ferry()
		await _fun()
		await _smith()
		await _explore()
		await _rest()
	_release()
	print("[land-test] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- yol ağı

func _on_road(p: Vector3, lim := City.ROAD_W * 0.5 + 0.1) -> bool:
	return city.road_projection(p).distance_to(Vector3(p.x, 0, p.z)) <= lim


func _nav() -> void:
	_check("%08x" % city.fingerprint() == FINGERPRINT, "ana sehrin izi degismedi: %08x" % city.fingerprint())
	_check(city.lamp_positions.size() == City.GRID * City.GRID * 4, "ana sehrin lambalari ayni")
	var nodes: Array[Vector2i] = []
	for r: Rect2i in City.NETS:
		for i in range(r.position.x, r.end.x + 1):
			for j in range(r.position.y, r.end.y + 1):
				if not nodes.has(Vector2i(i, j)):
					nodes.append(Vector2i(i, j))
	var bad := 0
	for n in nodes:
		if not city.is_valid_node(n) or city.nearest_node(city.node_pos(n)) != n:
			bad += 1
		for m: Vector2i in city.neighbors(n):
			if not city.is_valid_node(m) or not city.neighbors(m).has(n):
				bad += 1
	_check(bad == 0, "%d kavsak, komsuluklar karsilikli" % nodes.size())
	# step_toward her yerden her yere ulaşır
	var far := nodes.filter(func(n: Vector2i) -> bool: return n.x >= 30)
	bad = 0
	for a: Vector2i in far:
		for b: Vector2i in [Vector2i(30, 3), Vector2i(38, 11), Vector2i(42, 6), Vector2i(51, 8), Vector2i(46, 4)]:
			var at := a
			for k in 60:
				if at == b:
					break
				at = city.step_toward(at, b)
				if not city.is_valid_node(at):
					break
			if at != b:
				bad += 1
	_check(bad == 0, "polis her kavsaktan her kavsaga yol buluyor (%d hata)" % bad)
	# GPS yolları yol üstünde
	bad = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 300:
		var a := city.safe_point(Vector3(rng.randf_range(30, 51) * B, 0, rng.randf_range(3, 11) * B))
		var b := city.safe_point(Vector3(rng.randf_range(30, 51) * B, 0, rng.randf_range(3, 11) * B))
		if not _on_road(a) or not _on_road(b):
			bad += 1
			continue
		var pts := city.gps_route(a, b)
		for q in range(1, pts.size()):
			for u: float in [0.25, 0.5, 0.75]:
				if not _on_road(pts[q - 1].lerp(pts[q], u), City.ROAD_W * 0.5 + 1.5):
					bad += 1
	_check(bad == 0, "300 rastgele GPS rotasi yol ustunde (%d hata)" % bad)
	# binalar yola taşmıyor
	bad = 0
	for k in range(city._core, city.map_rects.size()):
		var r: Rect2 = city.map_rects[k][0]
		if r.get_center().x < City.COAST_X:
			continue
		for c: Vector2 in [r.position, r.end, r.get_center()]:
			if _on_road(Vector3(c.x, 0, c.y), City.ROAD_W * 0.5 + 1.0):
				bad += 1
	_check(bad == 0, "%d yeni yapi yollarin disinda (%d hata)" % [city.map_rects.size() - city._core, bad])
	var names := [city.district_name(city.district_at(Vector3(34.5 * B, 0, 7.5 * B))), city.district_name(city.district_at(Vector3(42.0 * B, 0, 6.0 * B))), city.district_name(city.district_at(Vector3(48.5 * B, 0, 6.5 * B)))]
	_check(names == ["Mercan", "Poyraz Yolu", "Karçam"], "mahalle adlari: %s" % [names])


# ---------------------------------------------------------------- zemin

func _ray(x: float, z: float, top := 250.0) -> Dictionary:
	return game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, top, z), Vector3(x, -10.0, z), 1))


func _ground() -> void:
	var bad := 0
	for n: Array in [[Vector2i(30, 3), Vector2i(38, 11)], [Vector2i(46, 4), Vector2i(51, 8)]]:
		for i in range(n[0].x, n[1].x + 1):
			for j in range(n[0].y, n[1].y + 1):
				var hit := _ray(i * B, j * B)
				if hit.is_empty() or absf((hit.position as Vector3).y) > 0.02:
					bad += 1
	var x := 38.0 * B
	while x < 46.0 * B:
		for s: float in [-5.0, 0.0, 5.0]:
			var hit := _ray(x, 6.0 * B + s, 5.0)
			if hit.is_empty() or absf((hit.position as Vector3).y) > 0.02:
				bad += 1
		x += 3.0
	_check(bad == 0, "kavsaklar ve otoyol duz, ustunde engel yok (%d hata)" % bad)

	# otoyolda son hız
	var car: Vehicle = await _car(city.lane_point(Vector2i(38, 6), Vector2i(39, 6), 20.0))
	for k in 1200:
		Input.action_press("accelerate")
		var off := car.global_position.z - (6.0 * B + City.LANE * 0.5)
		Input.action_release("steer_left")
		Input.action_release("steer_right")
		var want := clampf(off * 0.08 + car.linear_velocity.z * 0.12, -0.5, 0.5)
		Input.action_press("steer_left" if want > 0.0 else "steer_right", absf(want))
		await get_tree().physics_frame
		if car.global_position.x > 45.0 * B:
			break
	_release()
	_check(car.global_position.x > 45.0 * B and car.health > 95.0, "otoyolu arabayla gecti (x %.0f, can %.0f, %.0f km/sa)" % [car.global_position.x, car.health, car.forward_speed * 3.6])

	# denizden kumsala çıkış, kordona yürüyüş
	var w: OnFoot = await _foot(Vector3(City.COAST_X - 62.0, -1.0, 9.5 * B))
	_check(w.swimming, "kiyinin aciginda yuzuyor (y %.2f)" % w.global_position.y)
	await _walk(Vector3.RIGHT, 60.0, 66.0)
	_check(not w.swimming and w.global_position.x > City.COAST_X - 3.0 and w.global_position.y > 0.1, "kumsaldan kordona yurudu (x kiyi%+.1f, y %.2f)" % [w.global_position.x - City.COAST_X, w.global_position.y])

	# kıyıdan iskeleye yürüyüş
	w = await _foot(Vector3(City.COAST_X + 8.0, 0.2, Lands.PIER.z))
	await _walk(Vector3.LEFT, 60.0, 89.5)
	_check(w.global_position.x < Lands.PIER.x + 1.0 and absf(w.global_position.y - Marina.DECK_Y) < 0.1, "Mercan iskelesinin ucuna yurudu (x %.0f, y %.2f)" % [w.global_position.x, w.global_position.y])

	# dağda kaydedilen yaya yola taşınır
	game.apply_state({"aracta": false, "yaya_konum": Vector3(42.0 * B, 40.0, 4.0 * B)})
	await _frames(10)
	_check(_on_road(game.walker.global_position, 12.0), "dagda kaydedilen oyuncu yolda basliyor")


# ---------------------------------------------------------------- adalar ve tekneler

func _islands() -> void:
	for i in Isles.LIST.size():
		var o: Vector3 = Isles.LIST[i][0]
		var d := Isles.dock(i)
		var w: OnFoot = await _foot(d + Vector3(-4.0, 0.05, 0))
		await _walk(Vector3.RIGHT, 9.0)
		var p := w.global_position
		_check(p.x > o.x - float(Isles.LIST[i][1]) + 2.0 and not w.swimming and p.y > Isles.isle_y(i, p.x, p.z) - 0.6 and p.y < Isles.isle_y(i, p.x, p.z) + 2.0, "%s: iskeleden adaya cikti (y %.1f)" % [Isles.LIST[i][4], p.y])
	var v: OnFoot = await _foot(Vector3(1750.0, Isles.isle_y(0, 1750.0, 110.0) + 0.2, 110.0))
	await _walk(Vector3.RIGHT, 40.0, 38.0)
	_check(v.global_position.y > 9.0, "yanardagin kraterine tirmanildi (y %.1f)" % v.global_position.y)
	v.global_position = Isles.lava() + Vector3(0, 0.3, 0)
	await _frames(60)
	_check(v.health < 85.0, "lav yakiyor (can %.0f)" % v.health)
	await _walk(Vector3.LEFT, 10.0, 20.0)
	_check(v.global_position.x < Isles.lava().x - 14.0 and not v.is_destroyed, "kraterden cikilabiliyor (can %.0f)" % v.health)
	await _foot(Vector3(Lands.PIER.x - 2.0, 0.5, Lands.PIER.z))
	for i in range(5, Sea.MOORINGS.size()):
		game.sea.spawn(i)
	await _frames(200)
	for i in range(5, Sea.MOORINGS.size()):
		var b: Vehicle = game.sea.boats[i]
		var at := game.sea.spot_xf(i).origin
		_check(Vector2(b.global_position.x - at.x, b.global_position.z - at.z).length() < 0.6 and absf(b.global_position.y - 0.5) < 0.15 and b.health > 99.0, "%d. tekne iskelesinde yuzuyor (y %.2f)" % [i + 1, b.global_position.y])
	var bad := []
	for i in SeaFishing.SPOTS.size():
		if not game.sea.open_water(SeaFishing.spot_pos(i), 10.0):
			bad.append(i)
	_check(bad.is_empty(), "balik suruleri acik suda %s" % [bad])
	# kumsala sürülen tekne karaya oturur, şehre giremez
	_release()
	game.apply_state({"aracta": true, "arac_tur": "motorboat", "arac_konum": Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(City.COAST_X - 90.0, 0.5, 8.5 * B))})
	await _frames(20)
	for k in 420:
		Input.action_press("accelerate")
		await get_tree().physics_frame
	_release()
	_check(game.player.global_position.x < City.COAST_X - 6.0, "tekne kumsalda kaldi (kiyi%+.1f)" % (game.player.global_position.x - City.COAST_X))
	for k in 420:
		Input.action_press("brake")
		await get_tree().physics_frame
	_release()
	_check(game.player.global_position.x < City.COAST_X - 45.0, "tekne geri geri denize dondu (kiyi%+.1f)" % (game.player.global_position.x - City.COAST_X))


# ---------------------------------------------------------------- trafik, yayalar, polis

func _life() -> void:
	for at: Array in [["Mercan", Vector2i(34, 7), Vector2i(35, 7)], ["Poyraz Yolu", Vector2i(41, 6), Vector2i(42, 6)], ["Karçam", Vector2i(48, 6), Vector2i(49, 6)]]:
		await _car(city.lane_point(at[1], at[2], 30.0))
		game.player.freeze = true
		_clear_traffic(true)
		game.peds.set_physics_process(true)
		await _frames(60 * 30)
		var n := 0
		var off := 0
		var fast := 0.0
		for c in game.traffic.cars:
			if is_instance_valid(c):
				n += 1
				fast = maxf(fast, c.linear_velocity.length())
				if c.global_position.y < -0.5 or not _on_road(c.global_position, 9.0):
					off += 1
		var pn := 0
		var pbad := 0
		for p in game.peds.peds:
			if is_instance_valid(p) and p.global_position.x > City.COAST_X:
				pn += 1
				if p.global_position.y < -0.5:
					pbad += 1
		_check(n >= 4 and off <= 1, "%s: %d arac trafikte, %d yoldan cikmis (en hizlisi %.0f km/sa)" % [at[0], n, off, fast * 3.6])
		_check((pn >= 4 or at[0] == "Poyraz Yolu") and pbad == 0, "%s: %d yaya" % [at[0], pn])
	game.peds.set_physics_process(false)
	# polis: ana şehirde nasıl geliyorsa burada da öyle gelmeli
	for at: Array in [["ana sehir", Vector2i(8, 7), Vector2i(9, 7)], ["Mercan", Vector2i(34, 7), Vector2i(35, 7)], ["Karcam", Vector2i(48, 6), Vector2i(49, 6)]]:
		var car: Vehicle = await _car(city.lane_point(at[1], at[2], 30.0))
		car.freeze = true
		game.wanted._spawn_timer = 0.0
		game.wanted.add_heat(2.2, "")
		var near := INF
		var officers := 0
		var secs := 0.0
		while secs < 60.0 and officers == 0:
			await get_tree().physics_frame
			secs += 1.0 / 60.0
			if game.wanted.stars < 2:  # polis bulamadan aranma bitmesin
				game.wanted.add_heat(4.2, "")
			game.wanted.busted_progress = 0.0
			officers = game.wanted.officers.size()
			for c in game.wanted.police:
				if is_instance_valid(c):
					near = minf(near, c.global_position.distance_to(car.global_position))
		_check(near < 18.5 and officers > 0, "%s: polis geldi, memurlar indi (%.0f m, %.0f sn)" % [at[0], near, secs])
		game.wanted.clear("")
	await _car(city.lane_point(Vector2i(36, 6), Vector2i(37, 6), 30.0))
	# hastane: Poyraz'da yeniden doğuş
	game._respawn("")
	await _frames(20)
	_check(game.player.global_position.x > City.COAST_X and _on_road(game.player.global_position), "Poyraz'da yeniden baslama Mercan'da (x %.0f)" % game.player.global_position.x)


# ---------------------------------------------------------------- feribot

func _ferry() -> void:
	var f := pz.ferry
	var car: Vehicle = await _car(Vector3(City.SEA_X - 6.0, 0.0, 870.0), Vector3.BACK)
	await _frames(20)
	_check(f.prompt.contains("Mercan'a") and f.prompt.contains("150"), "rihtimda feribot yazisi: \"%s\"" % f.prompt)
	var route := game.hud._sea_route(car.global_position, Vector3(48.5 * B, 0, 5.0 * B))
	_check(route.size() > 5 and route[route.size() - 1].x > 46.0 * B, "GPS feribottan gecip Karcam'a uzaniyor (%d nokta)" % route.size())
	game.wanted.add_heat(1.2, "")
	game.wanted._spawn_timer = INF
	await _tap("talk")
	_check(not f.moving and game.economy.money == 5000, "aranirken feribot kalkmiyor")
	game.wanted.clear("")
	await _frames(5)
	var h := game.daynight.hours
	await _tap("talk")
	_check(f.moving and game.economy.money == 4850, "araba ucreti odendi: %d" % game.economy.money)
	await _frames(110)
	var p := car.global_position
	_check(not f.moving and game.player == car and p.x > City.COAST_X and _on_road(p) and car.controls_enabled, "araba Mercan'da, yolda (%.0f, %.0f)" % [p.x, p.z])
	var dh := fposmod(game.daynight.hours - h, 24.0)
	_check(dh > 0.6 and dh < 0.85, "yolculuk %.0f oyun dakikasi surdu" % (dh * 60.0))
	var w: OnFoot = await _foot(Vector3(City.COAST_X - 8.0, 0.3, Lands.JETTY_Z))
	_check(f.prompt.contains("Liman'a") and f.prompt.contains("80"), "Mercan'da feribot yazisi: \"%s\"" % f.prompt)
	await _tap("talk")
	await _frames(110)
	_check(w.global_position.x < City.SEA_X and w.global_position.y > -0.2 and w.controls_enabled and not f.moving, "yuruyerek Liman'a donuldu (%.0f, %.0f)" % [w.global_position.x, w.global_position.z])
	await _foot(Vector3(City.COAST_X - 8.0, 0.3, Lands.JETTY_Z), 30)
	await _tap("talk")
	_check(not f.moving and game.economy.money == 30, "parasi yetmeyen binemiyor")


# ---------------------------------------------------------------- dönme dolap ve kaplıca

func _fun() -> void:
	var m := pz.wheel.marker.global_position
	var w: OnFoot = await _foot(m + Vector3(-1.0, 0, 0))
	_check(pz.prompt.contains("Dönme dolaba"), "dolap yazisi: \"%s\"" % pz.prompt)
	await _tap("talk")
	_check(pz.wheel.riding and game.economy.money == 4980 and pz.busy(), "dolaba binildi")
	var top := 0.0
	for k in 60 * 70:
		await get_tree().physics_frame
		top = maxf(top, w.global_position.y)
		if not pz.wheel.riding:
			break
	await _frames(30)
	_check(top > 26.0 and not pz.wheel.riding and w.global_position.distance_to(m) < 2.0 and w.controls_enabled, "tam tur atildi (tepe %.1f m), yerine indi" % top)
	await _walk(Vector3.LEFT, 1.0)
	_check(w.global_position.distance_to(m) > 1.5, "indikten sonra yuruyebiliyor")
	# kaplıca: rampadan güverteye yürünür
	w = await _foot(Lands.SPA + Vector3(0, 0.0, 25.0))
	await _walk(Vector3.FORWARD, 7.0)
	_check(w.global_position.y > City.CURB_H + Lands.SPA_DECK - 0.1, "rampadan kaplica guvertesine cikildi (y %.2f)" % w.global_position.y)
	w.global_position = pz.spa.marker.global_position + Vector3(-0.6, 0.1, 0)
	w.health = 30.0
	await _frames(5)
	_check(pz.prompt.contains("Kaplıcaya"), "kaplica yazisi: \"%s\"" % pz.prompt)
	await _tap("talk")
	_check(pz.spa.bathing and game.economy.money == 4940 and w.seat_k == 1.0, "havuza girildi")
	for k in 60 * 14:
		await get_tree().physics_frame
		if not pz.spa.bathing:
			break
	await _frames(10)
	_check(not pz.spa.bathing and w.health > 95.0 and pz.spa.fresh > 7.5 and game.daynight.rate == 1.0 and w.controls_enabled, "banyo bitti: can %.0f, dinclik %.1f saat" % [w.health, pz.spa.fresh])
	w.health = 50.0
	await _frames(120)
	_check(w.health > 52.5 and w.run_k > 1.1, "dincken can doluyor (%.1f), kosu hizli (%.2f)" % [w.health, w.run_k])
	game.daynight.hours = fmod(game.daynight.hours + 5.0, 24.0)
	await _frames(3)
	game.daynight.hours = fmod(game.daynight.hours + 4.0, 24.0)
	await _frames(3)
	_check(pz.spa.fresh == 0.0, "dinclik zamanla gecti")
	# havuzdan yürüyerek çıkılabilir
	w.global_position = Lands.SPA + Vector3(-9.5, 0.2, 3.0)
	await _walk(Vector3.BACK, 8.0, 11.5)
	_check(w.global_position.y > City.CURB_H + Lands.SPA_DECK - 0.1, "havuzdan yuruyerek cikildi (y %.2f)" % w.global_position.y)


# ---------------------------------------------------------------- silah ustası

func _smith() -> void:
	var s := pz.smith
	var w: OnFoot = await _foot(Gunsmith.SPOT + Vector3(0.4, 0, 0), 20000)
	_check(pz.prompt.contains("+1") and pz.prompt.contains("%100"), "usta yazisi: \"%s\"" % pz.prompt)
	await _tap("talk")
	await _frames(100)
	_check(s.levels[0] == 1 and game.economy.money == 19600 and is_equal_approx(s.mult(0), 1.1), "tabanca +1, hasar x%.2f" % s.mult(0))
	s._weapon = 0
	s.finish(0.99)
	_check(s.levels[0] == 1, "basarisiz is seviyeyi dusurmuyor")
	for k in 4:
		s.finish(0.0)
	await _frames(5)
	_check(s.levels[0] == 5 and pz.prompt.contains("en üst"), "+5'te is bitti: \"%s\"" % pz.prompt)
	_check(game.hud._weapon.text.contains("+5"), "silah yazisi: \"%s\"" % game.hud._weapon.text)
	_check(is_instance_valid(w), "usta bitti")


# ---------------------------------------------------------------- keşif, eserler, başarımlar

func _explore() -> void:
	var e := pz.explore
	var bad := []
	for k in e.spots.size():
		var p := e.spots[k]
		var hit := _ray(p.x, p.z, p.y + 3.0)
		if hit.is_empty() or absf((hit.position as Vector3).y - p.y) > 0.45:
			bad.append([k, p, hit.get("position", Vector3.INF)])
	_check(bad.is_empty(), "8 eser yerin ustunde, engel yok %s" % [bad])
	await _foot(Marina.HEAD + Vector3(-6, 0, 0), 0)
	e.enabled = true
	for k in e.spots.size():
		game.walker.global_position = e.spots[k] + Vector3(1.0, 0.3, 0)
		await _frames(4)
	_check(e.relics.size() == 8 and game.economy.money >= 8 * Explore.RELIC_PAY + Explore.ALL_PAY, "8 eser toplandi (%d), para %d" % [e.relics.size(), game.economy.money])
	for pl: Array in e.places:
		e._t = 0.0
		game.walker.global_position = (pl[0] as Vector3) + Vector3(3, 30.0, 3)
		await _frames(3)
	_check(e.found.size() == e.places.size(), "%d/%d yer kesfedildi" % [e.found.size(), e.places.size()])
	e.enabled = false
	var a := game.achievements
	a.done.clear()
	var money := game.economy.money
	var n := 0
	while a.check():
		n += 1
	_check(n >= 2 and a.done.has("kesif") and a.done.has("eser") and game.economy.money == money + n * Achievements.PAY, "%d basarim acildi, unvan %s" % [n, a.title()])
	_check(a.menu_text().contains("✓  Gezgin"), "basarim sayfasi")


# ---------------------------------------------------------------- harita, kayıt

func _rest() -> void:
	pz.smith.levels[1] = 3
	pz.spa.fresh = 4.0
	var d := game.capture_state()
	d["yaya_konum"] = Vector3(48.0 * B + 9.0, 0.3, 6.5 * B)
	d["aracta"] = false
	var done := game.achievements.done.duplicate()
	game.apply_state({})
	await _frames(5)
	_check(pz.smith.levels[1] == 0 and pz.explore.relics.is_empty() and pz.spa.fresh == 0.0, "yeni oyunda her sey sifir")
	game.apply_state(d)
	await _frames(10)
	_check(pz.smith.levels[1] == 3 and pz.explore.relics.size() == 8 and pz.spa.fresh > 3.5 and game.achievements.done == done and game.walker.global_position.x > 47.0 * B, "kayit geri geldi")
	d.erase("poyraz")
	d.erase("basarim")
	game.apply_state(d)
	await _frames(5)
	_check(pz.explore.found.is_empty(), "eski kayit sorunsuz aciliyor")
	game.map.open()
	await get_tree().process_frame
	game.set_waypoint(Vector2(48.5 * B, 6.5 * B))
	_check(game.has_waypoint and is_equal_approx(game.waypoint.x, 48.5 * B), "haritadan Karcam'a hedef noktasi")
	game.clear_waypoint()
	game.map.close()
	_check(game.menu.stats_text().contains("Keşif:"), "istatistik yazisi")
	for k in 5:  # dolapta ve havuzdayken kayıt yükleme
		var w: OnFoot = await _foot(pz.wheel.marker.global_position)
		pz.wheel.board()
		await _frames(10)
		game.apply_state({})
		await _frames(5)
		_check(not pz.busy() and not is_instance_valid(w) and game.daynight.rate == 1.0, "dolaptayken kayit yuklendi (%d)" % k)
		if k == 0:
			break


# ---------------------------------------------------------------- görüntüler

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://land_shot_%s.png" % n))
	print("[land-test] goruntu: %s" % n)


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, true).timeout


## Serbest kamerayla görüntü.
func _view(n: String, eye: Vector3, to: Vector3, fov := 65.0, hud := false) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 2500.0
		add_child(_cam)
	_cam.fov = fov
	_cam.global_position = eye
	_cam.look_at(to)
	_cam.current = true
	game.hud.visible = hud
	await _wait(0.7)
	await _shot(n)
	game.hud.visible = true


func _follow() -> void:
	if _cam:
		_cam.current = false
	game.camera._cam.current = true


func _look(yaw: float, pitch := -0.15, secs := 0.8) -> void:
	_follow()
	var t := 0.0
	while t < secs:
		game.camera.yaw = yaw
		game.camera._pitch = pitch
		game.camera._mouse_idle = 0.0
		await get_tree().process_frame
		t += get_process_delta_time()


func _scenes() -> void:
	_hour = 11.0
	await _car(city.lane_point(Vector2i(34, 6), Vector2i(35, 6), 20.0))
	_clear_traffic(true)
	await _view("mercan_hava", Vector3(City.COAST_X - 150.0, 75.0, 250.0), Vector3(City.COAST_X + 120.0, 0, 480.0))
	await _view("mercan_kumsal", Vector3(City.COAST_X - 22.0, 4.5, 640.0), Vector3(City.COAST_X + 4.0, 5.0, 430.0))
	await _view("mercan_dolap", Vector3(2100.0 - 12.0, 6.0, 418.0), Lands.WHEEL + Vector3(0, 13, 0), 75.0)
	await _view("mercan_iskele", Vector3(Lands.PIER.x - 26.0, 7.0, 398.0), Vector3(City.COAST_X, 6.0, 430.0))
	await _view("mercan_meydan", Vector3(32.0 * B + 9.0, 9.0, 7.0 * B + 9.0), Vector3(32.6 * B, 0.0, 7.7 * B), 75.0)
	await _view("mercan_sokak", Vector3(35.0 * B + 3.0, 2.2, 8.0 * B + 12.0), Vector3(35.0 * B, 3.0, 5.0 * B))
	await _view("feribot_mercan", Vector3(City.COAST_X + 2.0, 8.0, 285.0), Vector3(City.COAST_X - 45.0, 2.0, Lands.JETTY_Z))
	await _view("feribot_liman", Vector3(City.SEA_X - 24.0, 8.0, 850.0), Vector3(City.SEA_X + 6.0, 2.0, 877.0))
	await _car(city.lane_point(Vector2i(41, 6), Vector2i(42, 6), 20.0))
	_clear_traffic(true)
	await _wait(1.5)
	await _look(-PI * 0.5 - 0.2, -0.1)
	await _shot("otoyol")
	await _view("otoyol_hava", Vector3(41.0 * B, 60.0, 6.0 * B + 130.0), Vector3(45.0 * B, 0, 6.0 * B))
	await _car(city.lane_point(Vector2i(48, 6), Vector2i(49, 6), 20.0))
	await _view("karcam_hava", Vector3(45.6 * B, 65.0, 8.8 * B), Vector3(49.0 * B, 0, 5.4 * B))
	await _view("karcam_sokak", Vector3(49.0 * B - 12.0, 2.3, 6.0 * B - 3.0), Vector3(47.0 * B, 4.0, 6.0 * B))
	await _view("karcam_usta", Gunsmith.SPOT + Vector3(6.5, 2.4, 5.0), Gunsmith.SPOT + Vector3(-1.0, 1.0, 0))
	await _view("kaplica", Lands.SPA + Vector3(14.0, 9.0, 27.0), Lands.SPA + Vector3(-1.0, 1.0, -4.0), 70.0)
	await _foot(pz.spa.marker.global_position)
	pz.spa.enter()
	await _look(2.6, -0.2, 1.2)
	await _shot("banyo")
	pz.spa._end(true)
	await _foot(pz.wheel.marker.global_position)
	pz.wheel.board()
	for k in 60 * 25:
		await get_tree().physics_frame
	await _look(PI * 0.5 + 0.5, -0.25, 1.0)
	await _shot("dolapta")
	pz.wheel._leave()
	await _foot(Isles.dock(0) + Vector3(-5, 0.1, 0))
	for i in range(5, Sea.MOORINGS.size()):
		game.sea.spawn(i)
	await _view("ada_yanardag", Vector3(1680.0, 22.0, 40.0), Vector3(1800.0, 8.0, 110.0))
	await _view("ada_krater", Vector3(1778.0, 36.0, 95.0), Isles.lava(), 75.0)
	await _foot(Isles.dock(1) + Vector3(-5, 0.1, 0))
	await _view("ada_fener", Vector3(1425.0, 12.0, 1045.0), Vector3(1480.0, 10.0, 1080.0))
	await _foot(Isles.dock(2) + Vector3(-5, 0.1, 0))
	await _view("ada_harabe", Vector3(1766.0, 16.0, 970.0), Vector3(1830.0, 5.0, 1010.0))
	await _foot(pz.explore.spots[3] + Vector3(-3.0, 0, 2.0))
	await _look(-PI * 0.5 - 0.5, -0.1)
	await _shot("eser")
	_follow()
	await _foot(Vector3(City.COAST_X + 8.0, 0.3, 6.0 * B + 20.0))
	await _look(PI * 0.5, -0.1)
	await _shot("hud_mercan")
	pz.explore.found = ["Marina", "Mercan Meydanı", "Dönme Dolap"]
	game.map.open()
	await _wait(0.6)
	await _shot("harita_poyraz")
	game.map.view.zoom = game.map.view.fit * 0.32
	game.map.view.cam = Vector2(2150.0, 560.0)
	await _wait(0.3)
	await _shot("harita_dunya")
	game.map.close()
	game.menu.show_pause()
	game.menu._open("basarim")
	await _wait(0.5)
	await _shot("basarim")
	game.menu._open("root")
	await _wait(0.4)
	await _shot("menu")
	game.menu.resume()
	_hour = 21.8
	await _car(city.lane_point(Vector2i(31, 6), Vector2i(30, 6), 20.0), Vector3.LEFT)
	await _view("gece_mercan", Vector3(City.COAST_X - 60.0, 14.0, 360.0), Lands.WHEEL + Vector3(0, 10, 0))
	await _car(city.lane_point(Vector2i(48, 6), Vector2i(49, 6), 20.0))
	await _view("gece_karcam", Lands.SPA + Vector3(-18.0, 7.0, 26.0), Lands.SPA + Vector3(0, 2.0, -6.0), 70.0)
