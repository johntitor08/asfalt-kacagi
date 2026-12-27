extends Node
## --firar-test: Firar (Prison, PrisonSite, PrisonGuard). Ada ve kroki, yakalanınca giriş, kefalet seçimi, ranza seçenekleri,
## gece yasağı, kuşku ve kovalama, Fitil, dört kaçış yolu baştan sona, sayım, anakaraya geçiş, canlı gardiyanlarla
## bot denemesi, kayıt. --firar-parca=ada,tunel: yalnız o bölümler. --firar-shot: görüntüler.

var game: Game
var shot_mode := false
var pr: Prison
var _fails := 0
var _cam: Camera3D


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[firar-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _until(cond: Callable, secs: float) -> bool:
	for i in int(secs * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _tap(a: String) -> void:
	Input.action_press(a)
	await _frames(2)
	Input.action_release(a)
	await _frames(2)


func _hold(a: String, cond: Callable, secs: float) -> bool:
	Input.action_press(a)
	var ok: bool = await _until(cond, secs)
	Input.action_release(a)
	await _frames(2)
	return ok


func _c(x: int, y: int) -> Vector3:
	return PrisonSite.spot(Vector2i(x, y))


func _clear() -> void:
	game.traffic.set_physics_process(false)
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.free()
	game.traffic.cars.clear()
	game.wanted._spawn_timer = INF


## Gardiyanlar yerinde durur ve görmez.
func _still(on := true) -> void:
	for g in pr.guards:
		g.set_physics_process(not on)
		g._path_t = 0.0
		g._path.clear()
		if on:
			g.sees_target = false


func _enter(hour := 12.0, stars := 3, by_will := false) -> OnFoot:
	Input.action_release("talk")
	game.daynight.hours = hour
	if pr.state != "bos":
		pr._end("test")
		pr._stash = {}
	game.game_state = "play"
	pr.arrest(stars, by_will)
	await _frames(6)
	return game.walker


func _walk(to: Vector3, near := 0.45, limit := 2400) -> bool:
	var w := game.walker
	for k in limit:
		if not is_instance_valid(w) or w != game.walker:
			return false
		if Vector2(to.x - w.global_position.x, to.z - w.global_position.z).length() < near:
			w.auto_input = Vector2.ZERO
			return true
		_step(w, to)
		await _frames(1)
	w.auto_input = Vector2.ZERO
	return false


func _step(w: OnFoot, to: Vector3) -> void:
	var path := pr.site.path(w.global_position, to)
	var aim := path[1] if path.size() > 2 else to
	var d := aim - w.global_position
	game.camera.yaw = atan2(-d.x, -d.z)
	w.auto_input = Vector2(0, -1)


func _put(p: Vector3) -> void:
	var w := game.walker
	w.global_position = p + Vector3.UP * 0.08
	w.velocity = Vector3.ZERO
	w.reset_physics_interpolation()
	await _frames(3)


func _run() -> void:
	pr = game.prison
	pr.enabled = true
	game.daily.set_process(false)
	game.daily.set_physics_process(false)
	game.story.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(30)
	_clear()
	if OS.get_cmdline_user_args().has("--hiz"):
		await _hiz()
	elif shot_mode:
		await _shots()
	else:
		var only := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--firar-parca="):
				only = arg.substr(14)
		for t: Callable in [_ada, _giris, _secim, _ranza, _gece, _kovala, _fitil, _tunel, _kapi, _sur, _tel, _deniz, _bot, _kayit]:
			if only != "" and not only.split(",").has(String(t.get_method()).substr(1)):
				continue
			await t.call()
			for a: String in ["talk", "sprint", "accelerate"]:
				Input.action_release(a)
			pr.reset()
			game.wanted.reset()
	print("[firar-test] SONUC: %s" % ("TAMAM" if _fails == 0 else "%d HATA" % _fails))
	get_tree().quit(1 if _fails else 0)


# ---------------------------------------------------------------- ada ve kroki

func _ada() -> void:
	_check("%08x" % game.city.fingerprint() == "88cdc321", "sehrin parmak izi ayni")
	_check(Isles.height(PrisonSite.CENTER.x, PrisonSite.CENTER.z) == PrisonSite.TOP, "ada yuksekligi")
	var w := PrisonSite.ROWS.all(func(r: String) -> bool: return r.length() == PrisonSite.ROWS[0].length())
	_check(w, "kroki satirlari esit")
	await _enter()
	_still()
	var s := pr.site
	var bad := []
	for r: Array in PrisonSite.ROUTES:
		for k in r.size():
			if s.path(s.center(r[k]), s.center(r[(k + 1) % r.size()])).is_empty() or s._grid.is_point_solid(r[k]):
				bad.append(r[k])
	for c: Vector2i in [PrisonSite.CELL, PrisonSite.BUNK, PrisonSite.POSTER, PrisonSite.FRONT, PrisonSite.SPOON, PrisonSite.PANEL, PrisonSite.LOCKER, PrisonSite.SOIL, PrisonSite.ROPE, PrisonSite.GATE, PrisonSite.FENCE]:
		if s.path(s.center(Vector2i(20, 8)), s.center(c)).is_empty():
			bad.append(c)
	_check(bad.is_empty(), "rotalar ve is yerleri ulasilabilir %s" % [bad])
	# zemin her yürünen hücrede var, içinde duvar yok
	var space := game.get_world_3d().direct_space_state
	var holes := []
	var shape := SphereShape3D.new()
	shape.radius = 0.25
	for y in s.size.y:
		for x in s.size.x:
			var c := Vector2i(x, y)
			if s._grid.is_point_solid(c):
				continue
			var p := s.center(c)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p + Vector3.DOWN * 3.0, 1))
			if hit.is_empty() or absf(hit.position.y - PrisonSite.TOP) > 0.32:
				holes.append(c)
	_check(holes.is_empty(), "her hucrede duz zemin %s" % [holes])
	_check(PrisonSite.dock().x < PrisonSite.corner().x and PrisonSite.cove().x > PrisonSite.corner().x + s.size.x * 1.5, "iskele batida, koy doguda")
	for i in Sea.MOORINGS.size():
		if Sea.MOORINGS[i][1] in PrisonSite.BERTHS:
			var at := game.sea.spot_xf(i).origin
			_check(PrisonSite.land_y(at.x, at.z) < -1.8, "tekne yeri derin: %.1f" % PrisonSite.land_y(at.x, at.z))


# ---------------------------------------------------------------- giriş

func _giris() -> void:
	game.arsenal.owned.assign([true, true, false])
	game.arsenal.current = 1
	game.wanted.add_heat(4.5, "")
	_check(not pr.takes(game.wanted.stars), "iki yildizda cezaevi yok")
	game.wanted.add_heat(6.0, "")
	_check(game.wanted.stars == 3 and pr.takes(3), "uc yildizda cezaevi")
	game.economy.money = 5000
	game._on_busted()
	_check(await _until(func() -> bool: return pr.asking, 5.0), "yakalaninca soruluyor")
	await _frames(4)
	_check(game.hud._shop.visible and game.hud._shop.text.contains("1.500") and pr.state == "bos", "secim panosu: %s" % game.hud._shop.text.replace("\n", " | "))
	await _tap("weapon_2")
	_check(await _until(func() -> bool: return pr.state == "ic", 3.0), "2: cezaevi")
	_check(game.economy.money == 5000 and not pr.asking, "para odenmedi")
	await _frames(20)
	var w := game.walker
	_check(game.game_state == "play" and is_instance_valid(w) and pr.site.zone(w.global_position) == "hucre" and w.global_position.y > PrisonSite.TOP - 0.1, "hucrede uyandi %s" % w.global_position)
	_check(game.wanted.stars == 0 and not game.arsenal.owned.has(true) and w.weapon_kind() == -1, "silahlar alindi, aranma bitti")
	_check(OnFoot.uniform == "mahkum" and w._visual.shirt_color.is_equal_approx(PlayerLook.TOPS[2]), "turuncu tulum")
	_check(pr.guards.size() == 5 and pr.inmates.size() == 6 and not game.hud._map.visible and pr.ui.visible, "gardiyanlar, mahkumlar, kat plani")
	_check(game.saves.block_reason() != "", "icerideyken kayit yok: %s" % game.saves.block_reason())
	await _tap("weapon_1")
	_check(not game.arsenal.owned.has(true), "1 silah cekmiyor")


## Kefaleti seçmek, süreyi geçirmek, parasızlık, soru açıkken kayıt yüklenmesi.
func _secim() -> void:
	game.arsenal.owned.assign([true, true, true])
	game.economy.money = 6000
	var busted := func(heat: float) -> void:
		game.game_state = "play"
		game.wanted.reset()
		game.wanted.add_heat(heat, "")
		game._on_busted()
	busted.call(9.5)
	_check(await _until(func() -> bool: return pr.asking, 5.0), "soruldu")
	await _tap("weapon_1")
	_check(await _until(func() -> bool: return game.game_state == "play", 3.0), "kefaletle hemen cikti")
	await _frames(10)
	_check(game.economy.money == 4500 and pr.state == "bos" and game.in_car() and game.arsenal.owned[1] and game.arsenal.owned[2] and game.wanted.stars == 0, "para gitti, silahlar duruyor: %d" % game.economy.money)
	busted.call(9.5)
	await _until(func() -> bool: return pr.asking, 5.0)
	pr._ask_t = 0.1
	_check(await _until(func() -> bool: return pr.state == "ic", 3.0) and game.economy.money == 4500, "sure dolunca cezaevi")
	pr._end("test")
	pr._stash = {}
	game._respawn("")
	await _frames(6)
	game.economy.money = 300
	busted.call(9.5)
	var asked := false
	for k in 60 * 5:
		asked = asked or pr.asking
		await _frames(1)
	_check(not asked and pr.state == "ic" and game.economy.money == 300, "parasi yetmeyen dogrudan cezaevinde")
	pr._end("test")
	pr._stash = {}
	game._respawn("")
	await _frames(6)
	game.economy.money = 6000
	var d := game.capture_state()
	busted.call(9.5)
	await _until(func() -> bool: return pr.asking, 5.0)
	game.apply_state(d)
	game.game_state = "play"
	await _frames(30)
	_check(not pr.asking and not pr.open and pr.state == "bos" and game.economy.money == 6000, "soru acikken kayit yuklenince kapandi")
	game.wanted.reset()
	game.wanted.add_heat(4.5, "")
	game._on_busted()
	await _frames(60 * 4)
	_check(not pr.asking and pr.state == "bos" and game.economy.money < 6000 and game.game_state == "play", "iki yildizda eski kefalet")


func _ranza() -> void:
	game.arsenal.owned.assign([true, true, false])
	game.economy.money = 200
	await _enter(12.0, 4)
	_still()
	await _walk(pr.site.center(PrisonSite.BUNK), 0.6)
	await _frames(4)
	_check(pr.open and game.hud._shop.text.contains("Kefalet") and game.hud._shop.text.contains("2.500"), "ranza secenekleri: %s" % game.hud._shop.text.replace("\n", " | "))
	await _tap("weapon_1")
	_check(pr.state == "ic", "para yetmeyince kefalet yok")
	game.economy.money = 5000
	await _tap("weapon_1")
	_check(await _until(func() -> bool: return pr.state == "bos", 5.0), "kefaletle cikti")
	await _frames(20)
	_check(game.economy.money == 2500 and game.arsenal.owned[1] and game.in_car() and OnFoot.uniform == "", "kefalet odendi, silahlar geri, sehirde")
	await _enter(12.0, 3)
	await _walk(pr.site.center(PrisonSite.BUNK), 0.6)
	await _tap("weapon_3")
	_check(await _until(func() -> bool: return pr.is_night() and not pr._busy, 5.0), "geceye kadar uyudu")
	await _frames(4)
	_check(pr.site.night and not pr.site.door_open, "gece hucre kapisi kilitli")
	await _tap("weapon_2")
	_check(await _until(func() -> bool: return pr.state == "bos", 5.0), "cezasini cekti")
	await _frames(20)
	_check(game.arsenal.owned[0] and not game.arsenal.owned[1] and absf(game.daynight.hours - 9.0) < 0.5, "agir silahlar gitti, sabah")


# ---------------------------------------------------------------- gece yasağı, kovalama

func _gece() -> void:
	var w := await _enter(23.0)
	_still()
	await _frames(40)
	_check(not pr.site.door_open and not await _walk(pr.site.center(PrisonSite.FRONT), 0.45, 200), "kilitli kapidan gecilmez")
	await _put(_c(30, 5))
	_check(pr.prompt.contains("Kilidi"), "ipucu: %s" % pr.prompt)
	_check(await _hold("talk", func() -> bool: return pr.picked, 4.0), "kilit kurcalandi")
	_check(await _walk(pr.site.center(PrisonSite.FRONT)), "koridora cikti")
	var g := pr.guards[0]
	g.global_position = _c(24, 8) + Vector3.UP * 0.05
	g._leg = 1
	g._visual.rotation.y = -PI * 0.5
	g.set_physics_process(true)
	_check(await _until(func() -> bool: return pr.chase, 4.0), "gece koridorda gorulunce kovaliyor")
	_check(await _until(func() -> bool: return pr.last_end == "yakalandi", 8.0), "yakalandi")
	await _frames(30)
	w = game.walker
	_check(pr.site.zone(w.global_position) == "hucre" and not pr.chase and not pr.site.door_open and w.controls_enabled, "hucrede, kapi yine kilitli")
	await _enter(12.0)
	_still()
	await _put(_c(24, 7))
	g = pr.guards[0]
	g.global_position = _c(20, 8) + Vector3.UP * 0.05
	g._visual.rotation.y = -PI * 0.5
	g.set_physics_process(true)
	await _frames(60)
	_check(not pr.chase and g.sus == 0.0, "gunduz koridor serbest")


func _kovala() -> void:
	await _enter(12.0)
	_still()
	await _put(_c(4, 13))
	var g := pr.guards[3]
	g.global_position = _c(7, 12) + Vector3.UP * 0.05
	g.route = [Vector2i(7, 12), Vector2i(2, 12)]
	g._leg = 1
	g._visual.rotation.y = PI * 0.5
	g.set_physics_process(true)
	_check(await _until(func() -> bool: return pr.chase, 5.0), "yasak alanda gorulunce kovaliyor")
	_still()
	await _put(_c(20, 14))
	_check(await _until(func() -> bool: return not pr.chase, Prison.CALM + 2.0), "gozden kaybolunca vazgecti")
	# projektör
	await _enter(23.0)
	_still()
	pr.picked = true
	var t := 0
	while not pr.chase and t < 600:
		await _put(Vector3(pr.site.beams[0].at.x, PrisonSite.TOP, pr.site.beams[0].at.z))
		t += 1
		if pr.site.roofed(pr.site.beams[0].at):
			t += 0
	_check(pr.chase, "projektor yakaladi")
	pr.chase = false
	pr.site.cut_power(5.0)
	pr.beam_sus = 0.0
	await _put(Vector3(pr.site.beams[0].at.x, PrisonSite.TOP, pr.site.beams[0].at.z))
	_check(not pr.site.lit(game.walker.global_position), "elektrik kesikken projektor yok")
	_check(await _until(func() -> bool: return pr.site.dark <= 0.0, 7.0) and pr.site._lamps[0].light_energy > 1.0, "elektrik geri geldi")


# ---------------------------------------------------------------- yollar

## Fitil: para verince gardiyanlar başına koşar, sonra rotalarına döner.
func _fitil() -> void:
	await _enter(12.0)
	var f: PrisonInmate = pr.inmates.filter(func(i: PrisonInmate) -> bool: return i.title == "Fitil")[0]
	var day: PrisonInmate = pr.inmates.filter(func(i: PrisonInmate) -> bool: return i.title == "Dayı")[0]
	await _put(day.global_position + Vector3(1.3, 0, 0))
	var tips := {}
	for k in Prison.TIPS.size():
		await _tap("talk")
		tips[pr._tip] = true
	_check(pr.prompt.contains("Dayı") and tips.size() == Prison.TIPS.size(), "Dayi butun yollari anlatiyor")
	await _put(f.global_position + Vector3(0, 0, 1.4))
	_check(pr.prompt.contains("Fitil") and pr.prompt.contains("150"), "ipucu: %s" % pr.prompt)
	game.economy.money = 100
	await _tap("talk")
	_check(game.economy.money == 100 and pr.fight_t <= 0.0, "parasiz kavga yok")
	game.economy.money = 1000
	await _tap("talk")
	_check(game.economy.money == 850 and pr.fight_t > 0.0 and f._visual.emote == "kavga", "kavga basladi")
	var near := {}
	var peak := 0
	for k in 60 * 40:
		await _frames(1)
		var n := 0
		for g in pr.guards:
			if g.global_position.distance_to(f.global_position) < 5.0:
				near[g] = true
				n += 1
		peak = maxi(peak, n)
	_check(near.size() == pr.guards.size(), "butun gardiyanlar geldi (%d, ayni anda %d)" % [near.size(), peak])
	_check(not pr.chase and pr.fight_t <= 0.0 and f._visual.emote == "yes" and pr.guards.all(func(g: PrisonGuard) -> bool: return g.heard == Vector3.INF), "kavga bitti, rotalara donduler")
	await _put(f.global_position + Vector3(0, 0, 1.4))
	_check(pr.prompt.contains("soluklan"), "ara: %s" % pr.prompt)
	_check(await _until(func() -> bool: return pr.prompt.contains("150"), 30.0), "yeniden cikarabilir")


func _tel() -> void:
	game.arsenal.owned.assign([true, true, false])
	await _enter(12.0)
	_still()
	await _put(pr.site.center(PrisonSite.FENCE))
	_check(pr.prompt.contains("kesecek"), "makassiz kesilmez: %s" % pr.prompt)
	var w := game.walker
	game.camera.yaw = -PI * 0.5
	w.auto_input = Vector2(0, -1)
	await _frames(60)
	w.auto_input = Vector2.ZERO
	_check(pr.state == "ic" and pr.site.zone(w.global_position) == "yasak", "cit gecirmiyor")
	await _put(pr.site.center(Vector2i(5, 8)))
	_check(await _walk(pr.site.center(PrisonSite.LOCKER), 0.6), "dolaba yurudu")
	await _frames(3)
	await _tap("talk")
	_check(pr.items.makas and not pr.site.cutter.visible and pr.objective.contains("makas"), "makas alindi: %s" % pr.objective)
	_check(await _walk(pr.site.center(PrisonSite.FENCE), 0.5), "cite yurudu")
	await _hold("talk", func() -> bool: return pr.cut > 0.4, 6.0)
	var half := pr.cut
	await _frames(30)
	_check(half > 0.3 and pr.cut == half and pr.hold == "", "birakinca kesik kaliyor: %.2f" % pr.cut)
	# keserken görülürse
	var g := pr.guards[3]
	g.global_position = _c(34, 17) + Vector3.UP * 0.05
	g.route = [Vector2i(34, 17), Vector2i(34, 2)]
	g._leg = 1
	g._visual.rotation.y = PI
	g.set_physics_process(true)
	Input.action_press("talk")
	_check(await _until(func() -> bool: return pr.chase, 5.0), "keserken gorulunce kovaliyor")
	Input.action_release("talk")
	_check(await _until(func() -> bool: return pr.last_end == "yakalandi", 10.0), "yakalandi")
	await _frames(20)
	_check(pr.cut == 0.0 and not pr.items.makas and pr.site.cutter.visible, "yakalaninca cit onarildi, makas dolapta")
	# baştan sona
	await _enter(12.0)
	_still()
	pr.items.makas = true
	await _put(pr.site.center(PrisonSite.FENCE))
	_check(await _hold("talk", func() -> bool: return pr.site.fence_cut, Prison.CUT_TIME + 2.0), "tel kesildi")
	await _frames(40)
	w = game.walker
	game.camera.yaw = -PI * 0.5
	w.auto_input = Vector2(0, -1)
	_check(await _until(func() -> bool: return pr.state == "kacis", 5.0) and pr.route == "tel", "citten cikti: %s" % pr.route)
	await _until(func() -> bool: return w.global_position.x > PrisonSite.corner().x + 57.0, 4.0)
	for p: Vector3 in [Vector3(PrisonSite.corner().x + 57.0, 0, PrisonSite.cove().z), PrisonSite.cove()]:
		for k in 600:
			var to := p - w.global_position
			to.y = 0.0
			if to.length() < 0.6:
				break
			game.camera.yaw = atan2(-to.x, -to.z)
			w.auto_input = Vector2(0, -1)
			await _frames(1)
	w.auto_input = Vector2.ZERO
	_check(Vector2(w.global_position.x - PrisonSite.cove().x, w.global_position.z - PrisonSite.cove().z).length() < 1.0 and pr.time_left > 20.0, "koya yurudu, kalan %.0f sn" % pr.time_left)
	var money := game.economy.money
	await _put(Vector3(City.SEA_X - 8.0, 1.0, Marina.Z))
	await _frames(5)
	_check(pr.last_end == "firar" and pr.ways == [0, 0, 0, 1] and game.economy.money == money + Prison.PAY_FIRST + Prison.PAY_CLEAN, "tel yolundan firar")
	_check(not pr.site.fence_cut if pr.site else true, "cit onarildi")
	pr.set_state({})
	# üniformayla kart alıp kapıyı açtıktan sonra yakalanınca kapı kapanır
	await _enter(12.0)
	_still()
	pr.site.set_gate(true)
	pr._back_to_cell()
	await _frames(5)
	_check(not pr.site.gate_open and not PrisonSite.gate_box.disabled, "yakalaninca ana kapi kapandi")


func _tunel() -> void:
	game.arsenal.owned.assign([true, false, true])
	await _enter(12.0)
	_still()
	await _walk(pr.site.center(PrisonSite.POSTER), 0.5)
	_check(pr.prompt.contains("kazacak"), "kasiksiz kazilmaz: %s" % pr.prompt)
	_check(await _walk(pr.site.center(PrisonSite.SPOON), 0.6), "yemekhaneye gitti")
	await _tap("talk")
	_check(pr.items.kasik, "kasik alindi")
	for k in 3:
		_check(await _walk(pr.site.center(PrisonSite.POSTER), 0.5), "hucreye dondu")
		var full: bool = await _hold("talk", func() -> bool: return pr.soil >= 1.0 or pr.dig >= 1.0, 9.0)
		_check(full, "%d. tur kazildi: %%%d" % [k + 1, roundi(pr.dig * 100.0)])
		if pr.dig >= 1.0:
			break
		var before := pr.dig
		await _hold("talk", func() -> bool: return false, 0.5)
		_check(pr.dig == before, "cep doluyken kazilmaz")
		_check(await _walk(pr.site.center(Vector2i(17, 20)), 0.6), "bahceye gitti")
		await _tap("talk")
		_check(pr.soil == 0.0, "toprak dokuldu")
	_check(pr.dig >= 1.0 and pr.site.hole.visible and not pr.site.poster.visible, "tunel hazir")
	_check(is_equal_approx(float(pr.get_state().tunel), 1.0), "tunel kayitta")
	await _tap("talk")
	_check(await _until(func() -> bool: return pr.state == "kacis", 5.0), "tunelden cikti")
	await _frames(60)
	var w := game.walker
	_check(w.is_on_floor() and w.global_position.x > PrisonSite.corner().x + 54.0 and w.global_position.y > 0.3, "koyda, ayakta %s" % w.global_position)
	var boat: Vehicle = null
	for b: Variant in game.sea.boats:
		if is_instance_valid(b) and (b as Vehicle).global_position.distance_to(w.global_position) < 25.0:
			boat = b
	_check(boat != null, "koyda tekne var")
	if boat == null:
		return
	# iskelede yürüyerek tekneye
	for p: Vector3 in [Vector3(1600.5, 0, PrisonSite.cove().z), Vector3(1607.0, 0, PrisonSite.cove().z + 0.3)]:
		for k in 500:
			var d := p - w.global_position
			d.y = 0.0
			if d.length() < 0.4:
				break
			game.camera.yaw = atan2(-d.x, -d.z)
			w.auto_input = Vector2(0, -1)
			await _frames(1)
	w.auto_input = Vector2.ZERO
	_check(not w.swimming and w.global_position.y > 0.3, "iskelede %s" % w.global_position)
	_check(game._enter_prompt().contains("Tekneye"), "ipucu: %s" % game._enter_prompt())
	await _tap("interact")
	_check(await _until(func() -> bool: return game.in_car(), 5.0), "tekneye bindi")
	_check(pr.target() != Vector3.INF and pr.objective.contains("FİRAR"), "hedef: %s" % pr.objective)
	var money := game.economy.money
	game.player.global_position = Vector3(City.SEA_X - 6.0, 1.5, Marina.Z)
	await _frames(4)
	_check(pr.last_end == "firar" and pr.ways == [1, 0, 0, 0] and game.economy.money == money + Prison.PAY_FIRST + Prison.PAY_CLEAN, "sayimdan once karaya: firar, +%d" % (game.economy.money - money))
	_check(game.arsenal.owned[2] and OnFoot.uniform == "" and pr.dig == 0.0 and int(game.stats.firar_temiz) >= 1, "silahlar geri, tunel kapandi")


func _kapi() -> void:
	await _enter(12.0)
	_still()
	await _put(pr.site.center(Vector2i(31, 15)))
	await _tap("talk")
	_check(pr.items.uniforma and OnFoot.uniform == "gardiyan" and not pr.site.uniform.visible, "uniforma giyildi")
	var g := pr.guards[0]
	g.global_position = _c(20, 8) + Vector3.UP * 0.05
	g._visual.rotation.y = -PI * 0.5     # doğuya bakar
	await _put(_c(19, 8) + Vector3(0.4, 0, 0))
	_check(pr.pocket_target(game.walker.global_position) == g and pr.prompt.contains("kart"), "arkasindan: %s" % pr.prompt)
	_check(await _hold("talk", func() -> bool: return pr.items.kart, 3.0), "kart alindi")
	# üniforma: uzaktan tanımaz, dibinde tanır
	await _put(_c(3, 13))
	g = pr.guards[3]
	g.global_position = _c(7, 13) + Vector3.UP * 0.05
	g._visual.rotation.y = PI * 0.5
	g.set_physics_process(true)
	g.route = [Vector2i(7, 13)]
	g._leg = 0
	await _frames(90)
	_check(not pr.chase and g.sus == 0.0 and g.dist_to_target < 8.0, "uniforma yasak alanda taninmadi")
	g.set_physics_process(false)
	_check(await _walk(pr.site.center(PrisonSite.GATE), 0.6), "kapiya yurudu")
	await _frames(3)
	_check(pr.prompt.contains("Kartı"), "ipucu: %s" % pr.prompt)
	await _tap("talk")
	_check(pr.site.gate_open, "kapi acildi")
	await _frames(20)
	var w := game.walker
	game.camera.yaw = PI * 0.5
	w.auto_input = Vector2(0, -1)
	_check(await _until(func() -> bool: return pr.state == "kacis", 6.0) and pr.route == "kapi", "kapidan yuruyup cikti")
	_check(await _until(func() -> bool: return w.global_position.x < PrisonSite.dock().x - 9.0, 25.0), "iskeleye yurudu %s" % w.global_position)
	game.camera.yaw = PI
	await _frames(12)
	w.auto_input = Vector2.ZERO
	await _frames(30)
	_check(not w.swimming and game._enter_prompt().contains("Tekneye"), "iskelede tekne: %s" % game._enter_prompt())
	# sayım
	pr.time_left = 0.5
	_check(await _until(func() -> bool: return game.wanted.stars >= 3, 3.0), "sayim: uc yildiz")
	_check(pr.takes(1), "kacarken az yildizla da geri doner")
	game._on_busted()
	_check(await _until(func() -> bool: return pr.state == "ic", 8.0) and OnFoot.uniform == "mahkum", "yakalaninca geri dondu")


func _sur() -> void:
	await _enter(23.0)
	_still()
	pr.picked = true
	await _put(pr.site.center(PrisonSite.BENCH))
	await _tap("talk")
	_check(pr.items.ip, "ip alindi")
	await _put(pr.site.center(PrisonSite.PANEL))
	await _tap("talk")
	_check(pr.site.dark > 40.0, "salter indi")
	_check(await _walk(pr.site.center(PrisonSite.ROPE), 0.5), "idareden sura yurudu")
	await _tap("talk")
	# tırmanırken eller ipte, ayaklar duvarda olmalı
	var m := game.walker._visual
	var ip := pr.site.center(PrisonSite.ROPE) + Vector3(0, 0, PrisonSite.C * 0.5)
	var el := 0.0
	var ayak := 0.0
	var diz := INF
	var n := 0
	var y0 := game.walker.global_position.y
	for k in 260:
		await _frames(1)
		var y := game.walker.global_position.y - y0
		if y > 3.6:
			break
		if y < 1.0:
			continue
		n += 1
		for j: int in [11, 14]:
			var d := m.joint(j).global_position - ip
			el = maxf(el, Vector2(d.x, d.z).length())
		for j: int in [5, 8]:
			ayak = maxf(ayak, absf(ip.z - m.joint(j).global_position.z))
			diz = minf(diz, m.joint(j - 1).global_position.z - (m.joint(j - 2).global_position.z + m.joint(j).global_position.z) * 0.5)
	_check(n > 30 and el < 0.2 and ayak < 0.25 and diz > 0.0, "tirmanirken eller ipte, ayaklar duvarda (el %.2f, ayak %.2f, diz %.2f m, %d kare)" % [el, ayak, diz, n])
	_check(await _until(func() -> bool: return pr.state == "kacis", 8.0) and pr.route == "sur", "surdan asti")
	await _frames(40)
	var w := game.walker
	_check(w.is_on_floor() and w.global_position.z > PrisonSite.corner().z + 39.0 and w.global_position.y > 1.0, "surun disinda ayakta %s" % w.global_position)
	pr.time_left = 0.2
	await _until(func() -> bool: return game.wanted.stars >= 3, 3.0)
	await _put(Vector3(City.SEA_X - 8.0, 1.0, Marina.Z))
	await _frames(5)
	_check(pr.state == "kacis", "yildiz varken bitmedi")
	game.wanted.clear("")
	await _frames(4)
	_check(pr.last_end == "firar" and pr.ways[2] == 1, "polisi atlatinca firar")


## Koydan Marina'ya gerçekten tekneyle, sayımdan önce yetişilebiliyor mu?
func _deniz() -> void:
	await _enter(12.0)
	_still()
	await _put(PrisonSite.dock() + Vector3(-10, 0.2, 0))
	_check(pr.state == "kacis", "surun disi: kacis")
	await _frames(20)
	await _tap("interact")
	_check(await _until(func() -> bool: return game.in_car(), 5.0), "tekneye bindi")
	if not game.in_car():
		return
	var v := game.player
	pr.time_left = 60.0
	var t := 0
	while t < 60 * 90 and pr.state == "kacis":
		var goal := Vector3(City.SEA_X + 4.0, 0, Marina.Z - 24.0)
		var d := (goal - v.global_position) * Vector3(1, 0, 1)
		var a := (-v.global_basis.z * Vector3(1, 0, 1)).normalized().signed_angle_to(d.normalized(), Vector3.UP)
		Input.action_press("accelerate", 1.0)
		for e: Array in [["steer_left", a], ["steer_right", -a]]:
			if float(e[1]) > 0.04:
				Input.action_press(e[0], clampf(float(e[1]) * 2.0, 0.0, 1.0))
			else:
				Input.action_release(e[0])
		if d.length() < 9.0:
			break
		await _frames(1)
		t += 1
	for a: String in ["accelerate", "steer_left", "steer_right"]:
		Input.action_release(a)
	print("[firar-test] iskeleden Marina'ya %.0f sn, kalan %.0f" % [t / 60.0, pr.time_left])
	_check(t < 60 * 45, "karsiya %.0f sn'de gecildi" % (t / 60.0))


# ---------------------------------------------------------------- canlı gardiyanlarla

func _bot() -> void:
	for way: String in ["tunel", "kapi", "sur", "tel"]:
		var note := []
		var won := false
		for n in 6:
			var t := await _bot_run(way, n)
			note.append("%d sn" % roundi(t) if t > 0.0 else "yakalandi")
			if t > 0.0:
				won = true
				break
		_check(won, "%s yolu canli gardiyanlarla: %s" % [way, note])


func _seen_by(p: Vector3) -> bool:
	return pr.guards.any(func(g: PrisonGuard) -> bool: return g.sees_point(p))


func _danger(p: Vector3) -> bool:
	if pr.items.uniforma:
		return pr.guards.any(func(g: PrisonGuard) -> bool: return g.sees_point(p) and g.global_position.distance_to(p) < 3.4)
	var z := pr.site.zone(p)
	if z == "hucre" or (z != "yasak" and not pr.site.night):
		return false
	if pr.site.night and pr.site.dark <= 0.0 and not pr.site.roofed(p):
		for b in pr.site.beams:
			if Vector2(p.x - b.at.x, p.z - b.at.z).length() < 6.0:
				return true
	return _seen_by(p)


## Hedefe yürür; önündeki hücreler görülüyorsa bekler, görülüyorsa görülmeyen yere çekilir.
func _sneak(to: Vector3, near: float, limit: float) -> bool:
	var w := game.walker
	var t := 0.0
	while t < limit:
		if pr.last_end == "yakalandi" or w != game.walker:
			return false
		if Vector2(to.x - w.global_position.x, to.z - w.global_position.z).length() < near:
			w.auto_input = Vector2.ZERO
			return true
		var path := pr.site.path(w.global_position, to)
		var goal := to
		var wait := false
		if pr.chase or _danger(w.global_position):
			var best := INF
			for y in range(-5, 6):
				for x in range(-5, 6):
					var q := pr.site.cell_of(w.global_position) + Vector2i(x, y)
					if pr.site.holds(pr.site.center(q)) and not pr.site._grid.is_point_solid(q) and Vector2(x, y).length() < best and not _danger(pr.site.center(q)) and not _seen_by(pr.site.center(q)):
						best = Vector2(x, y).length()
						goal = pr.site.center(q)
			if best == INF:
				goal = to
		else:
			for k in range(1, mini(path.size(), 6)):
				wait = wait or _danger(path[k])
		if wait:
			w.auto_input = Vector2.ZERO
		else:
			_step(w, goal)
		await _frames(1)
		t += 1.0 / 60.0
	w.auto_input = Vector2.ZERO
	return false


func _bot_run(way: String, n: int) -> float:
	await _enter(12.0 if way != "sur" else 23.0)
	pr.last_end = ""
	var t0 := game.play_time
	await _frames(60 * 5 * n + 1)
	var s := pr.site
	match way:
		"tunel":
			pr.dig = 0.0
			if not await _sneak(s.center(PrisonSite.SPOON), 0.6, 60.0):
				return 0.0
			await _tap("talk")
			while pr.dig < 1.0:
				if game.play_time - t0 > 400.0 or not await _sneak(s.center(PrisonSite.POSTER), 0.5, 60.0):
					return 0.0
				while pr.soil < 1.0 and pr.dig < 1.0:
					if pr.last_end == "yakalandi" or game.play_time - t0 > 400.0:
						Input.action_release("talk")
						return 0.0
					# koridorda hücreyi görebilecek ya da yaklaşan gardiyan varken durur
					var near := pr.guards.any(func(g: PrisonGuard) -> bool: return g.global_position.distance_to(game.walker.global_position) < 9.0 and s.roofed(g.global_position) or g.sees_target)
					if near:
						Input.action_release("talk")
					else:
						Input.action_press("talk")
					await _frames(1)
				Input.action_release("talk")
				if pr.dig < 1.0:
					if not await _sneak(s.center(Vector2i(17, 20)), 0.6, 60.0):
						return 0.0
					await _tap("talk")
			await _tap("talk")
		"kapi":
			if not await _sneak(s.center(Vector2i(31, 15)), 0.6, 90.0):
				return 0.0
			await _tap("talk")
			var t := 0.0
			while not pr.items.kart:
				if pr.last_end == "yakalandi" or t > 120.0:
					return 0.0
				var g := pr.guards[0]
				for o in pr.guards:
					if o.global_position.distance_to(game.walker.global_position) < g.global_position.distance_to(game.walker.global_position):
						g = o
				if pr.pocket_target(game.walker.global_position):
					Input.action_press("talk")
				else:
					Input.action_release("talk")
				var goal := g.global_position - g.facing() * 1.1
				if goal.distance_to(game.walker.global_position) > 0.35 and not g.sees_point(goal):
					_step(game.walker, goal)
				else:
					game.walker.auto_input = Vector2.ZERO
				await _frames(1)
				t += 1.0 / 60.0
			Input.action_release("talk")
			if not await _sneak(s.center(PrisonSite.GATE), 0.8, 90.0):
				return 0.0
			await _tap("talk")
			await _frames(30)
			game.camera.yaw = PI * 0.5
			game.walker.auto_input = Vector2(0, -1)
		"sur":
			await _hold("talk", func() -> bool: return pr.picked, 0.1)
			if not await _sneak(s.center(Vector2i(30, 5)), 0.4, 20.0):
				return 0.0
			await _hold("talk", func() -> bool: return pr.picked, 4.0)
			if not await _sneak(s.center(PrisonSite.BENCH), 0.8, 120.0):
				return 0.0
			await _tap("talk")
			if not await _sneak(s.center(PrisonSite.ROPE), 0.6, 120.0):
				return 0.0
			await _tap("talk")
		"tel":  # Fitil'e para, dolap, sonra çit
			game.economy.money = 1000
			if not await _sneak(pr.inmates[5].global_position + Vector3(0, 0, 1.4), 0.6, 60.0):
				return 0.0
			await _tap("talk")
			await _frames(60 * 4)
			if not await _sneak(s.center(PrisonSite.LOCKER), 0.9, 90.0):
				return 0.0
			await _tap("talk")
			if not await _sneak(s.center(PrisonSite.FENCE), 0.6, 120.0):
				return 0.0
			var t := 0.0
			while not s.fence_cut:
				if pr.last_end == "yakalandi" or t > 120.0:
					Input.action_release("talk")
					return 0.0
				var risk := _seen_by(game.walker.global_position) or pr.guards.any(func(g: PrisonGuard) -> bool: return g.global_position.x > _c(33, 0).x and g.global_position.distance_to(game.walker.global_position) < 16.0)
				if risk and not pr.chase:
					Input.action_release("talk")
					await _sneak(s.center(Vector2i(28, 17)), 0.8, 6.0)
				elif await _sneak(s.center(PrisonSite.FENCE), 0.6, 20.0):
					Input.action_press("talk")
				await _frames(1)
				t += 1.0 / 60.0
			Input.action_release("talk")
			await _frames(30)
			game.camera.yaw = -PI * 0.5
			game.walker.auto_input = Vector2(0, -1)
	var out: bool = await _until(func() -> bool: return pr.state == "kacis" or pr.last_end == "yakalandi", 8.0)
	return game.play_time - t0 if out and pr.state == "kacis" else 0.0


# ---------------------------------------------------------------- kayıt

func _kayit() -> void:
	pr.dig = 0.5
	pr.ways.assign([1, 0, 2, 1])
	var d := game.capture_state()
	pr.reset()
	_check(pr.dig == 0.0 and pr.routes_done() == 0, "sifirlandi")
	game.apply_state(d)
	await _frames(5)
	_check(is_equal_approx(pr.dig, 0.5) and pr.ways == [1, 0, 2, 1] and pr.routes_done() == 3, "tunel ve yollar kayittan geldi")
	pr.set_state({"yollar": [1]})
	_check(pr.ways == [1, 0, 0, 0] and pr.dig == 0.0, "eksik kayit")
	pr.set_state({"tunel": 0.3, "yollar": [1, 2, 0]})
	_check(pr.ways == [1, 2, 0, 0] and is_equal_approx(pr.dig, 0.3), "1.23 kaydi (uc yol)")
	# gönüllü giriş ve reset
	if game.in_car():
		game._exit_car(false)
	await _frames(10)
	await _put(pr.marker.global_position)
	_check(pr.prompt.contains("Teslim"), "ipucu: %s" % pr.prompt)
	game.wanted.add_heat(4.5, "test")
	await _tap("talk")
	await _frames(90)
	_check(game.wanted.stars > 0 and pr.state == "bos" and not pr._busy, "aranirken teslim olunmaz")
	game.wanted.reset()  # önceki kaçışın yıldızları kayıttan da gelir
	await _tap("talk")
	_check(await _until(func() -> bool: return pr.state == "ic" and not pr._busy, 5.0) and pr.volunteer and pr.bail() == 0, "teslim oldu, cikis bedava")
	await _enter(12.0, 3)
	game.apply_state(d)
	await _frames(5)
	_check(pr.state == "bos" and OnFoot.uniform == "" and game.in_car() == bool(d.get("aracta", true)), "icerideyken kayit yuklenince temiz")
	# içeride ölmek
	await _enter(12.0, 3)
	game.walker.take_hit(500.0, game.walker.global_position + Vector3.RIGHT)
	_check(await _until(func() -> bool: return pr.state == "bos", 8.0), "olunce firar yarim")


# ---------------------------------------------------------------- görüntüler

func _shot(name: String, from := Vector3.INF, at := Vector3.ZERO, fov := 60.0) -> void:
	if from != Vector3.INF:
		if _cam == null:
			_cam = Camera3D.new()
			game.add_child(_cam)
			_cam.far = 1500.0
		_cam.fov = fov
		_cam.look_at_from_position(from, at)
		_cam.make_current()
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://firar_shot_%s.png" % name))
	game.camera._cam.make_current()


## --hiz: kare süresi (ms): şehirde, adanın dışında, koğuşta, bahçede, gece bahçede.
func _hiz() -> void:
	for e: Array in [["sehir", null, 12.0], ["kogus", _c(12, 8), 12.0], ["bahce", _c(8, 21), 12.0], ["gece bahce", _c(8, 21), 23.0]]:
		if e[1] != null:
			await _enter(e[2])
			_still()
			pr.picked = true
			await _put(e[1])
			game.camera.yaw = -PI * 0.5 if e[0] != "bahce" else -0.7
		await _frames(60)
		var t := Time.get_ticks_usec()
		var n := 0
		while Time.get_ticks_usec() - t < 4000000:
			await get_tree().process_frame
			n += 1
		print("[firar-test] HIZ %s: %.1f kare/sn, %.0f cizim, bellek %.0f MB" % [e[0], n * 1000000.0 / (Time.get_ticks_usec() - t), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), OS.get_static_memory_usage() / 1048576.0])


func _shots() -> void:
	game._exit_car(false)
	await _frames(20)
	await _put(pr.marker.global_position + Vector3(5, 0, 3))
	await _shot("teslim", pr.marker.global_position + Vector3(9, 4, 8), pr.marker.global_position + Vector3(0, 1.5, 0))
	game.map.open()
	await _shot("harita")
	game.map.close()
	await _enter(12.0)
	await _frames(100)
	await _shot("oyun_hucre")
	for i in Sea.MOORINGS.size():
		if Sea.MOORINGS[i][1] in PrisonSite.BERTHS:
			game.sea.spawn(i)
	var o := PrisonSite.CENTER
	await _shot("ada", o + Vector3(-75, 38, 62), o + Vector3(0, 0, 0), 55.0)
	await _shot("ada_dogu", o + Vector3(85, 22, 20), o + Vector3(0, 0, -5), 55.0)
	await _shot("iskele", PrisonSite.dock() + Vector3(-22, 5, 12), PrisonSite.dock() + Vector3(10, 4, 0), 60.0)
	await _shot("koy", PrisonSite.cove() + Vector3(22, 5, 9), PrisonSite.cove() + Vector3(-2, 1.5, 0), 55.0)
	await _shot("bahce", _c(2, 23) + Vector3(0, 5, 0), _c(20, 16) + Vector3(0, 1, 0), 65.0)
	await _shot("hucre", _c(28, 6) + Vector3(-0.4, 2.4, 0.9), _c(32, 3) + Vector3(0, 0.6, 0), 80.0)
	await _shot("kogus", _c(11, 9) + Vector3(0, 2.6, 0.3), _c(30, 6) + Vector3(0, 1, 0), 70.0)
	await _shot("yemekhane", _c(21, 15) + Vector3(0, 2.8, 0), _c(12, 12) + Vector3(0, 0.6, 0), 75.0)
	await _shot("camasir", _c(23, 12) + Vector3(0, 2.8, 0), _c(32, 14) + Vector3(0, 0.6, 0), 75.0)
	await _shot("atolye", _c(27, 19) + Vector3(0, 2.8, 0), _c(31, 22) + Vector3(0, 0.6, 0), 80.0)
	await _shot("idare", _c(7, 8) + Vector3(0, 2.8, 0), _c(4, 4) + Vector3(0, 0.8, 0), 80.0)
	await _put(pr.site.center(PrisonSite.BUNK))
	await _frames(40)
	await _shot("oyun_ranza")
	await _put(_c(14, 19))
	await _frames(4)
	await _shot("makas", _c(6, 8) + Vector3(0, 1.8, 0), _c(3, 7) + Vector3(0, 1.0, 0), 60.0)
	await _shot("cit_ic", _c(34, 17) + Vector3(-0.3, 2.2, 0), _c(35, 12) + Vector3(0, 1.8, 0), 65.0)
	await _shot("cit_dis", _c(41, 15) + Vector3(0, 3.0, 0), _c(35, 12) + Vector3(0, 2.0, 0), 65.0)
	await _put(pr.inmates[5].global_position + Vector3(0, 0, 1.5))
	game.camera.yaw = 0.3
	game.economy.money = 1000
	await _frames(40)
	await _shot("oyun_fitil")
	await _tap("talk")
	await _frames(60 * 9)
	await _shot("oyun_kavga")
	await _shot("kavga", pr.inmates[5].global_position + Vector3(4.5, 2.6, 5.0), pr.inmates[5].global_position + Vector3(0, 1.0, 0), 60.0)
	await _put(pr.inmates[0].global_position + Vector3(1.2, 0, 0.8))
	game.camera.yaw = 0.9
	await _frames(40)
	await _tap("talk")
	await _shot("oyun_dayi")
	await _shot("dayi", pr.inmates[0].global_position + Vector3(2.4, 1.7, 0.6), pr.inmates[0].global_position + Vector3(0, 1.3, 0), 45.0)
	_still()
	pr.items.makas = true
	await _put(pr.site.center(PrisonSite.FENCE))
	game.camera.yaw = -PI * 0.5
	Input.action_press("talk")
	await _frames(150)
	await _shot("oyun_tel")
	await _until(func() -> bool: return pr.site.fence_cut, 9.0)
	Input.action_release("talk")
	await _frames(50)
	await _shot("cit_acik", _c(40, 9) + Vector3(0, 2.6, 0), _c(35, 12) + Vector3(0, 1.8, 0), 65.0)
	_still(false)
	await _put(_c(14, 19))
	game.camera.yaw = 0.3
	await _frames(60)
	await _shot("oyun_bahce")
	pr.items.uniforma = true
	pr._dress("gardiyan")
	await _put(_c(4, 18))
	game.camera.yaw = PI * 0.5
	await _frames(60)
	await _shot("oyun_kapi")
	await _enter(12.0)
	pr.dig = 0.4
	await _put(pr.site.center(PrisonSite.POSTER))
	pr.items.kasik = true
	game.camera.yaw = -PI * 0.5
	Input.action_press("talk")
	await _frames(70)
	await _shot("oyun_kaz")
	Input.action_release("talk")
	await _put(_c(4, 13))
	game.camera.yaw = -1.0
	pr.start_chase("Gardiyan seni yasak bölgede gördü! Kaç!")
	await _frames(40)
	await _shot("oyun_kovala")
	await _enter(22.8)
	_still()
	pr.picked = true
	pr.items.ip = true
	await _put(_c(20, 22))
	game.camera.yaw = PI
	await _frames(90)
	await _shot("oyun_gece")
	await _shot("gece_ada", o + Vector3(-50, 34, 60), o + Vector3(0, 0, 6), 55.0)
	pr.site.cut_power(40.0)
	await _put(_c(20, 24))
	await _frames(6)
	await _tap("talk")
	await _frames(85)
	await _shot("oyun_tirman")
	await _shot("tirman_yan", _c(16, 21) + Vector3(0, 3, 0), _c(20, 24) + Vector3(0, 3, 0), 65.0)
	await _until(func() -> bool: return pr.state == "kacis", 6.0)
	await _frames(30)
	await _shot("oyun_disari")
	pr._end("test")
	pr._stash = {}
	game._respawn("")
	await _frames(60)
	game.economy.money = 5000
	game.wanted.add_heat(9.5, "")
	game._on_busted()
	await _until(func() -> bool: return pr.asking, 5.0)
	await _frames(20)
	await _shot("oyun_secim")
