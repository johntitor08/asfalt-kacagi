extends Node
## --monster-test: ada canavarları. Modeller, zombi türleri, isabet (gövde, kafa), suç sayılmaması, kovalama ve vurma,
## denize girmemeleri, gece ve gündüz sayıları, gece sürüsü (dalgalar, ödül, rekor, bitiş), karışılmayan anlar,
## ejderha (uyku, uyanma, av, ateş, siper, peşi bırakma, çarpma, düşürme, ödül, dönüş), altınlar,
## hazine sandıkları (mühür, bekçiler, gömü haritası, anahtar, ödüller), harita, kayıt.
## --monster-shot: yalnızca görüntüler.

const RUINS := Monsters.RUINS
const LIGHT := Monsters.LIGHT

var game: Game
var mon: Monsters
var shot_mode := false
var _fails := 0
var _cam: Camera3D


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[monster-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _until(secs: float, cond: Callable) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call():
			return true
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	return cond.call()


func _tap(a: String) -> void:
	Input.action_press(a)
	await _frames(2)
	Input.action_release(a)
	await _frames(2)


func _hour(h: float) -> void:
	game.daynight.hours = h
	game.daynight._apply()


func _clear_traffic() -> void:
	game.traffic.set_physics_process(false)
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.free()
	game.traffic.cars.clear()
	game.wanted._spawn_timer = INF


## Canavarları temizleyip oyuncuyu yaya olarak p'ye koyar.
func _foot(p: Vector3, hour := 12.0) -> OnFoot:
	for a in ["accelerate", "brake", "steer_left", "steer_right", "sprint", "talk", "interact"]:
		Input.action_release(a)
	game.apply_state({"aracta": false, "para": 1000, "yaya_konum": p, "istatistik": game.stats.duplicate(true), "oynama_suresi": game.play_time,
		"canavar": mon.get_state(), "silah_var": [true, true, true], "silah_sarjor": [12, 30, 6], "silah_yedek": [400, 900, 90], "silah_secili": 0})
	game.walker.global_position = p + Vector3.UP * 0.15
	game.walker.reset_physics_interpolation()
	_hour(hour)
	await _frames(15)
	return game.walker


func _on(isle: int, x: float, z: float) -> Vector3:
	var c: Vector3 = Isles.LIST[isle][0]
	return Vector3(c.x + x, Isles.isle_y(isle, c.x + x, c.z + z), c.z + z)


func _heli(at: Vector3) -> Vehicle:
	game.apply_state({"aracta": true, "arac_tur": "heli", "arac_konum": Transform3D(Basis.IDENTITY, at), "istatistik": game.stats.duplicate(true),
		"oynama_suresi": game.play_time, "canavar": mon.get_state()})
	game.player.global_position = at
	game.player.reset_physics_interpolation()
	await _frames(3)
	return game.player


func _run() -> void:
	mon = game.monsters
	await _frames(30)
	_clear_traffic()
	game.daynight.set_process(false)
	if shot_mode:
		await _scenes()
		print("[monster-test] SONUC: GORUNTULER ALINDI")
		get_tree().quit(1 if _fails > 0 else 0)
		return
	_models()
	await _zombies()
	await _numbers()
	await _waves()
	await _calm()
	await _treasure()
	await _dragon_ai()
	await _dragon_fight()
	await _records()
	print("[monster-test] SONUC: %s (%d hata)" % ["TAMAM" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- modeller

func _models() -> void:
	_check(mon.zombies.is_empty() and mon.dragon == null and not mon.enabled, "testlerde kendiliginden canavar dogmaz")
	_check(mon.graves.size() == 11 and mon.graves.all(func(g: Vector3) -> bool: return Isles.isle_y(RUINS, g.x, g.z) > 0.5), "Harabe Adasi'nda 11 mezar, hepsi karada")
	var rim := Isles.isle_y(0, mon.nest.x, mon.nest.z)
	_check(mon.nest.y - rim > -0.5 and mon.nest.y - rim < 6.0 and mon._gold_node != null, "yuva kraterin kenarinda (y %.1f, zemin %.1f)" % [mon.nest.y, rim])
	var ok := true
	for s: String in ["zombie", "zombie_hit", "dragon_roar", "dragon_fire", "wing"]:
		ok = ok and Sfx.inst.lib.has(s)
	_check(ok, "canavar sesleri hazir")
	_check(Monsters.wave_kinds(1).size() == 6 and Monsters.wave_kinds(9).size() == 16 and not Monsters.wave_kinds(1).has(Zombie.RUNNER)
		and Monsters.wave_kinds(2).has(Zombie.RUNNER) and Monsters.wave_kinds(3).has(Zombie.BRUTE), "dalgalar buyuyor: kosanlar 2., dev 3. dalgada")


# ---------------------------------------------------------------- zombiler

func _zombies() -> void:
	var w := await _foot(_on(RUINS, -8.0, 24.0))
	var z := mon.spawn_zombie(RUINS, w.global_position + Vector3(9, 0, 0), Zombie.WALKER, false)
	z.set_physics_process(false)
	await _frames(3)
	z.global_position.y = Isles.isle_y(RUINS, z.global_position.x, z.global_position.z) + 0.1
	await _frames(2)
	var hits0 := z.health
	game.arsenal.current = 0
	game.arsenal.fire(z.global_position + Vector3.UP * 0.9)
	_check(z.health < hits0 and z.health > 20.0 and z.alerted, "govdeden isabet: can %.0f -> %.0f, fark etti" % [hits0, z.health])
	_check(mon.fighting(), "yakinda canavar savasi: silah sesi suc degil")
	z.health = z.spec().hp
	var money := game.economy.money
	for k in 4:  # tabanca hafif sapar
		if z.is_destroyed:
			break
		await _frames(20)
		z.health = z.spec().hp
		game.arsenal.fire(z.global_position + Vector3.UP * 1.55)
	_check(z.is_destroyed, "kafadan tek mermiyle dustu")
	_check(game.economy.money == money + 25 and int(game.stats.zombi) == 1 and int(game.stats.canavar_kazanc) == 25, "odul ve sayac (+%d)" % (game.economy.money - money))
	_check(game.wanted.stars == 0 and game.wanted.heat <= 0.0, "canavar vurmak suc degil")
	z.set_physics_process(true)
	_check(await _until(20.0, func() -> bool: return mon.zombies.is_empty()), "ceset topraga karisiyor")

	# kovalama ve vurma
	w = await _foot(_on(RUINS, -8.0, 24.0))
	z = mon.spawn_zombie(RUINS, w.global_position + Vector3(10, 0, 3))
	_check(z.rising > 0.0 and z._visual.position.y < -1.0, "topraktan kalkiyor")
	var bit := await _until(25.0, func() -> bool: return w.health < 99.5)
	_check(bit and w.health > 85.0, "yetisip vurdu (can %.0f)" % w.health)
	var far := true
	w.health = 100.0
	var out := w.global_position + Vector3(0, 0, 34.0)  # güneydeki suya
	w.global_position = Vector3(out.x, -1.0, out.z)
	for k in 240:
		await get_tree().physics_frame
		far = far and is_instance_valid(z) and z.global_position.y > -0.3
	_check(far and w.health > 99.0, "denize girene karsi kiyida kaliyor")

	# koşan yetişir, dev dayanıklıdır, araba ezer
	w = await _foot(_on(RUINS, -8.0, 24.0))
	var run := mon.spawn_zombie(RUINS, _on(RUINS, 14.0, 24.0), Zombie.RUNNER, false)
	var slow := mon.spawn_zombie(RUINS, _on(RUINS, 14.0, 27.0), Zombie.WALKER, false)
	run.alerted = true
	slow.alerted = true
	await _until(3.0, func() -> bool: return run.global_position.distance_to(w.global_position) < 6.0)
	_check(run.global_position.distance_to(w.global_position) + 4.0 < slow.global_position.distance_to(w.global_position), "kosan yuruyeni geciyor (%.1f / %.1f m)" % [run.global_position.distance_to(w.global_position), slow.global_position.distance_to(w.global_position)])
	var big := mon.spawn_zombie(RUINS, _on(RUINS, 14.0, 22.0), Zombie.BRUTE, false)
	_check(big.health > 400.0 and big._visual.scale.x > 1.4, "dev zombi buyuk ve dayanikli")
	# adadaki tapınağa çıkana ulaşır
	w = await _foot(Vector3(1830.0, Isles.isle_y(RUINS, 1830.0, 1010.0) + 0.8, 1010.0 + 3.0))
	z = mon.spawn_zombie(RUINS, _on(RUINS, 19.0, 0.0), Zombie.RUNNER, false)
	z.alerted = true
	bit = await _until(20.0, func() -> bool: return w.health < 99.5)
	_check(bit, "tapinaga cikana rampadan ulasti (%.1f sn icinde)" % 20.0)


# ---------------------------------------------------------------- sayılar

func _numbers() -> void:
	mon.enabled = true
	await _foot(_on(RUINS, -40.0, 0.0))
	var ok := await _until(8.0, func() -> bool: return mon.living(RUINS) >= 1)
	mon._fill_t = 0.0
	for k in 12:
		mon._fill_t = 0.0
		await _frames(3)
	_check(ok and mon.living(RUINS) == int(Monsters.DAY[RUINS]) and mon.living(LIGHT) == 0, "gunduz Harabe'de %d zombi" % mon.living(RUINS))
	await _foot(_on(LIGHT, -20.0, 0.0))
	await _frames(30)
	_check(mon.living(LIGHT) == 0, "gunduz Fener Adasi bos")
	await _foot(_on(LIGHT, -20.0, 0.0), 23.5)
	for k in 14:
		mon._fill_t = 0.0
		await _frames(3)
	_check(mon.living(LIGHT) == int(Monsters.NIGHT[LIGHT]), "gece Fener Adasi'nda %d zombi" % mon.living(LIGHT))
	_check(mon.zombies.all(func(z: Zombie) -> bool: return Monsters.walkable(z.isle, z.global_position)), "hepsi karada")
	var bl := mon.blips()
	_check(bl.size() >= 5, "haritada %d canavar isareti" % bl.size())
	game.walker.global_position = Vector3(1100.0, -1.0, 600.0)
	await _frames(5)
	_check(mon.living() == 0, "uzaklasinca kaldirildilar")
	mon.enabled = false


# ---------------------------------------------------------------- gece sürüsü

func _kill_all() -> void:
	for z in mon.zombies.duplicate():
		if is_instance_valid(z) and z.alive() and z.rising <= 0.0:
			z.take_hit(9999.0, z.global_position + Vector3.RIGHT)


func _clear_wave() -> bool:
	var n := mon.wave
	return await _until(60.0, func() -> bool:
		if mon.cleared >= n:
			return true
		_kill_all()
		game.walker.health = 80.0
		return false)


func _waves() -> void:
	mon.enabled = true
	var w := await _foot(_on(RUINS, -18.0, 16.0), 13.0)
	await _until(9.0, func() -> bool: return mon.active)
	_check(not mon.active, "gunduz suru baslamaz")
	_hour(23.0)
	var ok := await _until(14.0, func() -> bool: return mon.active)
	_check(ok, "gece adada kalinca suru basladi")
	_check(await _until(6.0, func() -> bool: return mon.wave == 1 and mon.living(RUINS) + mon.queue.size() >= 6), "1. dalga: %d zombi" % (mon.living(RUINS) + mon.queue.size()))
	await _frames(3)
	_check(game.hud._objective.visible and game.hud._objective.text.contains("1. dalga"), "ekranda: %s" % game.hud._objective.text)
	var money := game.economy.money
	var ammo := game.arsenal.reserve[0]
	_check(await _clear_wave(), "1. dalga temizlendi")
	_check(game.economy.money >= money + 150 + 6 * 25 and game.arsenal.reserve[0] == ammo + 24 and w.health > 90.0, "dalga odulu: para +%d, mermi, can" % (game.economy.money - money))
	_check(await _until(20.0, func() -> bool: return mon.wave == 2 and mon.queue.is_empty()), "2. dalga geldi")
	_check(mon.zombies.any(func(z: Zombie) -> bool: return is_instance_valid(z) and z.kind == Zombie.RUNNER), "2. dalgada kosanlar var")
	_check(await _clear_wave(), "2. dalga temizlendi")
	_check(await _until(25.0, func() -> bool: return mon.wave == 3 and mon.living(RUINS) >= 8), "3. dalga geldi")
	var most := 0
	for k in 300:
		w.health = 100.0
		await get_tree().physics_frame
		most = maxi(most, mon.living(RUINS))
	_check(most <= Monsters.max_alive(), "ayni anda en cok %d zombi" % most)
	w.global_position = Isles.dock(RUINS) + Vector3(-22.0, -1.4, 0.0)
	_check(await _until(8.0, func() -> bool: return not mon.active), "adadan ayrilinca bitti")
	_check(int(game.stats.suru_rekor) == 2, "rekor: %d dalga" % int(game.stats.suru_rekor))
	# şafak
	await _foot(_on(RUINS, -18.0, 16.0), 23.0)
	mon.start_waves()
	await _frames(20)
	_hour(8.0)
	_check(await _until(3.0, func() -> bool: return not mon.active), "safakta bitti")
	# ölünce
	w = await _foot(_on(RUINS, -18.0, 16.0), 23.0)
	mon.start_waves()
	await _frames(10)
	w.take_hit(500.0, w.global_position + Vector3.RIGHT)
	_check(await _until(5.0, func() -> bool: return not mon.active), "oyuncu dusunce bitti")
	_check(await _until(10.0, func() -> bool: return game.game_state == "play"), "oyuncu taburcu oldu")
	mon.enabled = false


# ---------------------------------------------------------------- karışılmayan anlar

func _calm() -> void:
	await _foot(_on(RUINS, -18.0, 16.0))
	_check(mon.prey() == game.walker, "adadaki oyuncu av")
	game.sea.fishing.set_physics_process(false)  # kendisi kapatmasın
	game.air.rescue.set_physics_process(false)
	game.sea.fishing.active = true
	await _frames(2)
	_check(mon.prey() == null and mon.quiet(), "deniz isi surerken karismiyorlar")
	game.sea.fishing.active = false
	game.air.rescue.active = true
	await _frames(2)
	_check(mon.prey() == null, "yarali tasirken karismiyorlar")
	game.air.rescue.active = false
	await _foot(Vector3(City.COAST_X + 6.0, 0.2, 200.0))
	_check(mon.prey() == null, "Mercan kiyisindaki oyuncuya ilismezler")
	await _foot(Vector3(500.0, 0.3, 500.0))
	_check(mon.prey() == null, "sehirdeki oyuncuya ilismezler")


# ---------------------------------------------------------------- hazineler

## Sandığın önünde, r uzakta durulacak yer.
func _by_box(k: int, r := 1.7) -> Vector3:
	var n := mon.treasure._boxes[k]
	return mon.treasure.spots[k] - n.global_basis.z.normalized() * r + Vector3.UP * 0.3


func _kill_guards() -> bool:
	return await _until(40.0, func() -> bool:
		game.walker.health = 100.0
		if not mon.treasure.active:
			return true
		for z in mon.treasure.guards:
			if is_instance_valid(z) and z.alive() and z.rising <= 0.0:
				z.take_hit(9999.0, z.global_position + Vector3.RIGHT)
		return false)


func _treasure() -> void:
	var tr := mon.treasure
	mon.set_state({})
	for k in 3:  # yerleri: eğim, çevredeki boşluk
		var p := tr.spots[k]
		var lo := INF
		var hi := -INF
		var free := 0
		var space := game.get_world_3d().direct_space_state
		for j in 8:
			var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * j / 8.0)
			if k != Treasure.NEST_BOX:
				var y := Isles.isle_y(Treasure.ISLE[k], p.x + d.x * 0.7, p.z + d.z * 0.7)
				lo = minf(lo, y)
				hi = maxf(hi, y)
			var q := PhysicsRayQueryParameters3D.create(p + d * 0.9 + Vector3.UP * 1.1, p + d * 3.0 + Vector3.UP * 1.1, 1)
			q.exclude = [tr._bodies[k].get_rid()]
			if space.intersect_ray(q).is_empty():
				free += 1
		_check(free >= 6 and (k == Treasure.NEST_BOX or hi - lo < 0.5), "%s: cevresi acik (%d/8), egim %.2f m" % [Treasure.NAMES[k], free, 0.0 if k == Treasure.NEST_BOX else hi - lo])
	_check(tr.blips().is_empty() and not tr._boxes[1].visible and not tr._mark.visible, "baslangicta isaret yok, gomu gizli")

	# gömü haritasız bulunmaz, yuva sandığı anahtarsız açılmaz
	await _foot(tr.spots[1] + Vector3(1.5, 0.2, 0.0))
	await _tap("talk")
	_check(tr.prompt == "" and not tr.active, "gomu haritasiz bulunmuyor")
	var w := await _foot(_by_box(2))
	await _frames(20)
	_check(w.global_position.y > mon.nest.y - 0.3 and mon.prompt.contains("kilitli"), "yuvadaki sandik kilitli: %s" % mon.prompt)
	await _tap("talk")
	_check(tr.opened.is_empty(), "anahtarsiz acilmadi")

	# Harabe: mühür, bekçiler, vazgeçme, ödül, harita
	w = await _foot(_by_box(0))
	_check(mon.prompt.contains("mühr") and game.hud.prompt.contains("mühr"), "ipucu: %s" % mon.prompt)
	await _tap("talk")
	_check(tr.active and mon.living(RUINS) == 4 and mon.job() == tr and tr.opened.is_empty(), "muhur kirilinca %d bekci kalkti" % mon.living(RUINS))
	_check(tr.guards.any(func(z: Zombie) -> bool: return z.kind == Zombie.BRUTE), "aralarinda dev var")
	_check(tr.guards.all(func(z: Zombie) -> bool: return z.global_position.distance_to(w.global_position) > 4.0 and Monsters.walkable(z.isle, z.global_position)), "bekciler oyuncunun dibinde degil")
	await _frames(5)
	_check(game.hud._objective.visible and game.hud._objective.text.contains("kalan bekçi: 4"), "ekranda: %s" % game.hud._objective.text)
	w.health = 100.0
	w.global_position = Isles.dock(RUINS) + Vector3(-22.0, -1.4, 0.0)
	_check(await _until(9.0, func() -> bool: return not tr.active) and tr.freed.is_empty() and await _until(3.0, func() -> bool: return mon.living() == 0), "adadan ayrilinca bekciler dondu, sandik yine muhurlu")
	w = await _foot(_by_box(0))
	await _tap("talk")
	_check(tr.active and await _kill_guards() and tr.freed == [0], "bekciler dusunce kilit cozuldu")
	w = await _foot(_by_box(0))
	_check(tr.freed == [0] and mon.prompt.contains("Hazineyi aç"), "cozulmus kilit kayitta kaldi: %s" % mon.prompt)
	var money := game.economy.money
	await _tap("talk")
	_check(game.economy.money == money + 2500 and tr.opened == [0] and int(game.stats.hazine) == 1 and game.wanted.stars == 0, "Harabe sandigi +%d" % (game.economy.money - money))
	_check(await _until(2.0, func() -> bool: return tr._part(0, "kapak").rotation.x > 1.6) and tr._part(0, "hazine").visible, "kapak acildi, altinlar gorunuyor")
	_check(tr._mark.visible and tr.blips().size() == 1, "icinden cikan harita Fener'i isaretledi")
	await _tap("talk")
	_check(mon.prompt == "" and game.economy.money == money + 2500, "ikinci kez acilmiyor")

	# Fener: kazma
	w = await _foot(tr.spots[1] + Vector3(1.6, 0.2, 0.0))
	_check(mon.prompt.contains("kaz"), "ipucu: %s" % mon.prompt)
	await _tap("talk")
	_check(tr.active and mon.living(LIGHT) == 5 and tr._boxes[1].visible and not tr._mark.visible, "gomu cikti, %d bekci" % mon.living(LIGHT))
	_check(await _kill_guards(), "Fener bekcileri dustu")
	w = await _foot(_by_box(1))
	money = game.economy.money
	await _tap("talk")
	_check(game.economy.money == money + 4000 and tr.opened == [0, 1] and tr.known(2), "gomu +%d, not Kizitepe'yi gosteriyor" % (game.economy.money - money))

	# bekçi savaşında düşme
	tr.set_state({"acik": [], "cozuk": []})
	w = await _foot(_by_box(0))
	await _tap("talk")
	w.take_hit(500.0, w.global_position + Vector3.RIGHT)
	_check(await _until(5.0, func() -> bool: return not tr.active) and tr.freed.is_empty(), "oyuncu dusunce bekci savasi bitti")
	_check(await _until(10.0, func() -> bool: return game.game_state == "play"), "oyuncu taburcu oldu")

	# Kızıltepe: anahtar
	tr.set_state({"acik": [0, 1], "cozuk": [0, 1]})
	game.stats["ejderha"] = 1
	w = await _foot(_by_box(2))
	mon.spawn_dragon()
	await _frames(5)
	_check(mon.dragon.state == Dragon.UYKU and mon.prompt.contains("Hazineyi aç"), "ejderhayi yenen acabiliyor")
	money = game.economy.money
	await _tap("talk")
	_check(game.economy.money == money + 8000 and tr.opened.size() == 3 and game.achievements.value("hazine") >= 3.0, "Korkanat'in hazinesi +%d, basarim olcusu tamam" % (game.economy.money - money))
	_check(mon.dragon.state == Dragon.AV and tr.blips().is_empty(), "donen ejderha uyaniyor, haritada isaret kalmadi")
	mon.set_state({})
	mon.reset()
	game.stats["ejderha"] = 0
	game.stats["hazine"] = 0
	await _frames(3)
	_check(not tr._boxes[1].visible and tr._part(0, "kapak").rotation.x == 0.0, "sifirlaninca sandiklar kapali, gomu gizli")


# ---------------------------------------------------------------- ejderha

func _rim() -> Vector3:
	return _on(0, -17.4, 0.0)


func _dragon_ai() -> void:
	mon.enabled = true
	game.play_time = 100.0
	mon.set_state({})
	var w := await _foot(_rim(), 12.0)
	await _frames(20)
	var d := mon.dragon
	_check(d != null and d.state == Dragon.UYKU and d.global_position.distance_to(mon.nest) < 3.0, "gunduz yuvasinda uyuyor")
	_check(not mon._bar_layer.visible, "uyurken can cubugu yok")
	w.global_position = mon.nest + Vector3(-9.0, 0.5, 4.0)
	await _frames(90)
	_check(d.state == Dragon.UYKU, "kipirdamayan oyuncuya uyanmadi")
	game.arsenal.current = 0
	game.arsenal.fire(w.global_position + Vector3(-40, 30, 0))
	await _frames(3)
	_check(d.state == Dragon.AV, "silah sesine uyandi")
	_check(mon._bar_layer.visible, "can cubugu acildi")
	var blew := await _until(30.0, func() -> bool:
		w.health = 100.0
		return d.blowing)
	_check(blew, "ates puskurttu")
	var low := 100.0
	var air := INF
	for k in 60 * 22:
		await get_tree().physics_frame
		low = minf(low, w.health)
		w.health = 100.0
		air = minf(air, d.global_position.y - Isles.height(d.global_position.x, d.global_position.z))
	_check(low < 99.0, "acikta duran yaniyor")
	_check(air > 2.0, "yere girmiyor (en az %.1f m)" % air)
	# siper
	d.set_physics_process(false)
	d.stop_fire()
	d.clear_flames()
	w = game.walker
	w.global_position = _on(0, -45.0, 14.0) + Vector3.UP * 0.2
	await _frames(10)
	d.global_position = w.global_position + Vector3(0, 11.0, 23.0)
	d._yaw = 0.0
	d._apply_xf()
	await _frames(2)
	var chest := w.global_position + Vector3.UP
	w.health = 100.0
	for k in 10:
		d.fire_aim = chest
		d._blow(0.21, chest, false)
	var burnt := 100.0 - w.health
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(5, 6, 0.6)
	cs.shape = bx
	wall.add_child(cs)
	game.add_child(wall)
	wall.global_position = w.global_position + Vector3(0, 2.0, 4.0)
	await _frames(3)
	w.health = 100.0
	d.clear_flames()
	for k in 10:
		d.fire_aim = chest
		d._blow(0.21, chest, false)
	_check(burnt > 30.0 and w.health > 99.0, "siper alevi kesiyor (acikta %.0f, siperde %.0f hasar)" % [burnt, 100.0 - w.health])
	_check(Dragon.FIRE_AIM * 1.12 < OnFoot.RUN, "kosan alevden kurtulur")
	wall.free()
	d.stop_fire()
	d.clear_flames()
	d.set_physics_process(true)
	# peşini bırakma
	w.global_position = Vector3(mon.nest.x - 380.0, -1.2, mon.nest.z)
	_check(await _until(4.0, func() -> bool: return d.state == Dragon.DEVRIYE), "uzaklasinca pesini birakti")
	_check(await _until(60.0, func() -> bool: return d.state == Dragon.UYKU), "gunduz yuvasina dondu")
	_hour(23.5)
	_check(await _until(3.0, func() -> bool: return d.state == Dragon.DEVRIYE), "gece ucuyor")
	await _frames(240)
	_check(d.state == Dragon.DEVRIYE and d.global_position.y > 25.0, "adanin cevresinde donuyor (y %.0f)" % d.global_position.y)
	game.sea.fishing.active = true
	w.global_position = Vector3(mon.nest.x - 100.0, -1.2, mon.nest.z)
	await _frames(60)
	_check(d.state == Dragon.DEVRIYE, "is yapan oyuncuya saldirmiyor")
	game.sea.fishing.active = false
	game.sea.fishing.set_physics_process(true)
	game.air.rescue.set_physics_process(true)
	_check(await _until(8.0, func() -> bool: return d.state == Dragon.AV), "gece yaklasani goruyor")


func _dragon_fight() -> void:
	mon.set_state({})
	# helikopterle uyandırma ve çarpma
	_hour(12.0)
	var h := await _heli(mon.nest + Vector3(-30.0, 22.0, -10.0))
	await _frames(5)
	var d := mon.dragon
	_check(d != null, "helikopterdeyken de var")
	h.linear_velocity = Vector3(6, 0, 0)
	_check(await _until(5.0, func() -> bool:
		h.linear_velocity = Vector3(2, 0, 0)
		return d.state == Dragon.AV), "helikopter sesine uyandi")
	var hp := d.health
	var car := h.health
	d.global_position = h.global_position + Vector3(3.0, 1.0, 0)
	await _frames(3)
	_check(d.health < hp and h.health < car, "carpisma ikisini de yaraliyor (ejderha %.0f, helikopter %.0f)" % [hp - d.health, car - h.health])

	await _dragon_call()

	# silahla düşürme
	var w := await _foot(_on(0, -45.0, 14.0), 12.0)
	await _frames(10)
	d = mon.dragon
	d.wake()
	d.set_physics_process(false)
	d.global_position = w.global_position + Vector3(4.0, 9.0, 18.0)
	d._yaw = 0.0
	d._curl = 0.0
	for k in 60:
		d._pose(1.0 / 60.0, w)
	d._apply_xf()
	await _frames(4)
	hp = d.health
	game.arsenal.current = 0
	game.arsenal.fire(d.global_position)
	var body := hp - d.health
	hp = d.health
	var skull := d._head_body.global_transform * Vector3(0, 0.05, -0.8)
	for k in 6:
		await _frames(20)
		if d.health < hp:
			break
		game.arsenal.fire(skull)
	var head := hp - d.health
	_check(body > 20.0 and head > body * 1.3, "govde %.0f, kafa %.0f hasar" % [body, head])
	d.set_physics_process(true)
	var money := game.economy.money
	var shots := 0
	game.arsenal.current = 1
	while d.alive() and shots < 900:
		w.health = 100.0
		game.arsenal.mag[1] = 30
		game.arsenal.fire(d.global_position + d.vel * 0.02)
		shots += 1
		await _frames(5)
	_check(d.state == Dragon.DUSUS or d.state == Dragon.OLU, "hafif makineliyle dusuruldu (%d atis)" % shots)
	_check(shots > 40, "bir anda olmuyor")
	_check(game.economy.money == money + Monsters.DRAGON_FIRST and int(game.stats.ejderha) == 1 and game.wanted.stars == 0, "ilk odul +%d, suc degil" % (game.economy.money - money))
	_check(game.achievements.value("ejderha") >= 1.0, "basarim olcusu tamam")
	w.health = 100.0
	_check(await _until(15.0, func() -> bool: return d.state == Dragon.OLU), "yere ya da suya dustu (y %.1f)" % d.global_position.y)
	_check(await _until(25.0, func() -> bool: return mon.dragon == null), "cesedi kayboldu")
	await _frames(20)
	_check(mon.dragon == null and mon.dragon_t > game.play_time + 1000.0, "yenisi hemen gelmiyor")
	# altın
	w.global_position = mon.gold_spot + Vector3.UP * 0.4
	w.velocity = Vector3.ZERO
	await _frames(30)
	_check(w.global_position.y > mon.nest.y - 0.3, "yuvanin ustunde duruluyor (y %.1f)" % w.global_position.y)
	_check(mon.prompt.contains("altın") and game.hud.prompt.contains("altın"), "ipucu: %s" % mon.prompt)
	money = game.economy.money
	await _tap("talk")
	_check(game.economy.money == money + Monsters.GOLD and not mon._gold_node.visible and mon.prompt == "", "altinlar alindi")
	# dönüş
	game.play_time += Monsters.DRAGON_BACK + 60.0
	await _frames(10)
	_check(mon.dragon != null and mon.gold_ready() and mon.dragon.state == Dragon.UYKU, "sonra ejderha ve altinlar geri geliyor")
	mon.take_gold()
	_check(mon.dragon.state == Dragon.AV, "altina dokununca uyaniyor")
	money = game.economy.money
	if mon.dragon.damage(99999.0):
		mon.on_dragon_killed()
	_check(game.economy.money == money + Monsters.DRAGON_PAY, "sonraki odul +%d" % (game.economy.money - money))
	mon.enabled = false


## Uçarken kendiliğinden gelen ambulans çağrısı açıkken de ejderha görür, düşünce sandığı açılır.
func _dragon_call() -> void:
	mon.reset()
	mon.set_state({})
	_hour(12.0)
	var h := await _heli(mon.nest + Vector3(-30.0, 22.0, -10.0))
	_check(game.air.rescue.call_out(Vector3(-80, 0, 500)) and game.air.rescue.pending, "ucarken telsizden cagri geldi")
	_check(await _until(5.0, func() -> bool:
		h.linear_velocity = Vector3(2, 0, 0)
		return mon.dragon != null and mon.dragon.state == Dragon.AV), "cagri acikken de helikopteri goruyor")
	await _frames(30)
	_check(mon.dragon != null and mon.dragon.state == Dragon.AV, "pesini birakmiyor")
	if mon.dragon and mon.dragon.damage(99999.0):
		mon.on_dragon_killed()
	var w := await _foot(_by_box(2))
	game.air.rescue.pending = true  # yükleme çağrıyı kapatır
	await _frames(3)
	_check(is_instance_valid(w) and mon.prompt.contains("Hazineyi aç"), "ejderha dusunce sandik aciliyor: '%s'" % mon.prompt)
	var money := game.economy.money
	await _tap("talk")
	_check(game.economy.money == money + Treasure.PAY[2], "sandiktan +%d" % (game.economy.money - money))
	game.air.rescue.pending = false
	# başka bir iş sürerken de anahtarlı sandık açılır, mühürlü olan nedenini söyler
	mon.treasure.set_state({})
	game.air.rescue.set_physics_process(false)  # kendisi kapatmasın
	game.air.rescue.active = true
	await _frames(3)
	_check(mon.prompt.contains("Hazineyi aç"), "is surerken de aciliyor: '%s'" % mon.prompt)
	await _foot(_by_box(0))
	game.air.rescue.active = true
	await _frames(3)
	_check(mon.prompt.contains("elindeki işi"), "muhurlu sandik nedenini soyluyor: '%s'" % mon.prompt)
	game.air.rescue.active = false
	game.air.rescue.set_physics_process(true)
	var bad := 0
	for k in 40:
		var p := game.air.rescue.pick_place()
		if p != Vector3.INF and (Monsters._on_isle(Monsters.VOLCANO, p) or Monsters._on_isle(RUINS, p)):
			bad += 1
	_check(bad == 0, "yarali canavar adalarina dusmuyor (%d)" % bad)
	mon.reset()
	mon.set_state({})
	game.stats["ejderha"] = 0
	game.stats["hazine"] = 0


# ---------------------------------------------------------------- kayıt, harita, menü

func _records() -> void:
	mon.set_state({"altin": 500.0, "ejderha": 900.0, "soylendi": ["suru"], "hazine": {"acik": [0], "cozuk": [0, 1]}})
	game.stats["zombi"] = 7
	var s := game.capture_state()
	_check(s.has("canavar") and float(s.canavar.ejderha) == 900.0, "kayda yaziliyor")
	game.apply_state({})
	_check(mon.dragon_t == 0.0 and mon.told.is_empty() and mon.treasure.opened.is_empty() and mon.zombies.is_empty() and mon.dragon == null and int(game.stats.zombi) == 0, "yeni oyunda sifir")
	game.apply_state(s)
	_check(mon.dragon_t == 900.0 and mon.gold_t == 500.0 and mon.told == ["suru"] and mon.treasure.opened == [0] and mon.treasure.freed == [0, 1] and mon.treasure._boxes[1].visible and int(game.stats.zombi) == 7, "kayittan geri geldi")
	_check(game.menu.stats_text().contains("Canavarlar: 7 zombi"), "istatistik satiri")
	mon.enabled = true
	game.map.open()
	await _frames(5)
	game.map.close()
	var bl := mon.blips()
	_check(bl.any(func(b: Array) -> bool: return b[1] == Monsters.ZOMBIE_COL), "Harabe Adasi haritada isaretli")
	mon.enabled = false


# ---------------------------------------------------------------- görüntüler

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://monster_shot_%s.png" % n))
	print("[monster-test] goruntu: %s" % n)


func _view(n: String, eye: Vector3, to: Vector3, fov := 65.0, hud := false) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 2500.0
		add_child(_cam)
	_cam.fov = fov
	_cam.global_position = eye
	_cam.look_at(to)
	_cam.reset_physics_interpolation()
	_cam.current = true
	game.hud.visible = hud
	for k in 6:
		await get_tree().process_frame
	await _shot(n)
	game.hud.visible = true


func _look(yaw: float, pitch: float, secs := 0.6) -> void:
	if _cam:
		_cam.current = false
	game.camera._cam.current = true
	var t := 0.0
	while t < secs:
		game.camera.yaw = yaw
		game.camera._pitch = pitch
		game.camera._mouse_idle = 0.0
		await get_tree().process_frame
		t += get_process_delta_time()


func _scenes() -> void:
	# türler, yakından
	var w := await _foot(_on(RUINS, -8.0, 24.0), 11.0)
	var row := _on(RUINS, 2.0, 22.0)
	for k in 5:
		var z := mon.spawn_zombie(RUINS, _on(RUINS, 0.0 + k * 1.7, 22.0), [0, 0, 1, 2, 0][k], false)
		z.set_physics_process(false)
		z._visual.rotation.y = PI
		z.aiming = k != 1
		z.global_position.y = Isles.isle_y(RUINS, z.global_position.x, z.global_position.z)
		for j in 20:
			z.animate(0.03, 1.0)
	await _view("turler", row + Vector3(1.4, 1.9, 6.5), row + Vector3(1.4, 1.0, 0), 55.0)
	await _view("yuz", row + Vector3(-0.6, 1.6, 3.4), row + Vector3(-0.4, 1.1, 0), 50.0)
	mon.reset()
	await _view("mezarlik", _on(RUINS, -24.0, 34.0) + Vector3.UP * 4.0, _on(RUINS, 2.0, 18.0), 65.0)
	# gece sürüsü
	mon.enabled = true
	w = await _foot(_on(RUINS, -6.0, 26.0), 23.0)
	mon.start_waves()
	mon.wave = 2
	await _until(14.0, func() -> bool:
		w.health = 100.0
		return mon.living(RUINS) >= 9)
	await _look(-0.6, -0.12)
	for z in mon.zombies:
		z._cd = 9.0  # hasar kızarıklığı görüntüyü boyamasın
	await _look(-0.6, -0.12, 1.2)
	w.health = 100.0
	await _shot("suru")
	game.arsenal.force_aim = true
	game.arsenal.current = 1
	await _look(-0.6, -0.08, 0.5)
	game.arsenal.fire()
	await _shot("nisan")
	game.arsenal.force_aim = false
	mon.enabled = false
	# hazineler
	var tr := mon.treasure
	mon.set_state({})
	w = await _foot(_by_box(0), 11.0)
	await _view("sandik_uzak", tr.spots[0] + Vector3(-9.0, 5.0, -17.0), tr.spots[0], 60.0)
	tr.wake_guards(0)
	await _frames(100)
	w.health = 100.0
	await _view("bekciler", tr.spots[0] + Vector3(-7.0, 4.0, -9.0), tr.spots[0] + Vector3.UP, 65.0, true)
	tr.give_up(false)
	w = await _foot(_by_box(0), 11.0)
	w.global_position += Vector3(-7.0, 0.3, -7.0)
	await _view("sandik", tr.spots[0] + Vector3(-1.6, 1.9, -3.4), tr.spots[0] + Vector3.UP * 0.4, 55.0)
	tr.open(0)
	await _frames(70)
	await _view("sandik_acik", tr.spots[0] + Vector3(-1.2, 2.1, -2.8), tr.spots[0] + Vector3.UP * 0.5, 55.0)
	await _view("carpi", tr.spots[1] + Vector3(-3.0, 3.0, -5.0), tr.spots[1], 55.0)
	await _view("carpi_uzak", tr.spots[1] + Vector3(-14.0, 8.0, -14.0), tr.spots[1], 60.0)
	await _view("yuva_sandik", tr.spots[2] - tr._boxes[2].global_basis.z.normalized() * 6.0 + Vector3(0, 4.0, 0), tr.spots[2] + Vector3.UP * 0.6, 60.0)
	# ejderha uyurken
	w = await _foot(_on(0, 10.0, 6.0), 11.0)
	mon.enabled = true
	mon.set_state({})
	await _frames(40)
	var d := mon.dragon
	var n := mon.nest
	await _view("uyuyor_sandik", n + (tr.spots[2] - n) * 2.4 + Vector3.UP * 5.5, n + Vector3.UP * 0.5, 60.0)
	await _view("uyuyor", n + Vector3(-9.0, 6.5, 9.0), n + Vector3(0, 0.8, 0), 60.0)
	await _view("yuva_uzak", n + Vector3(-52.0, 20.0, 40.0), n, 60.0)
	w = await _foot(_on(0, -45.0, 14.0), 17.6)
	d = mon.dragon
	d.wake()
	await _frames(60)
	await _view("kalkis", d.global_position + Vector3(-15.0, 2.0, 12.0), d.global_position, 60.0)
	for k in 2:
		await _until(20.0, func() -> bool:
			w.health = 100.0
			return d.blowing)
		await _frames(35)
		var mid := (d.global_position + w.global_position) * 0.5
		var side := (d.global_position - w.global_position).cross(Vector3.UP).normalized()
		await _view("ates_%d" % k, mid + side * 24.0 + Vector3.UP * 5.0, mid, 65.0)
		await _until(6.0, func() -> bool:
			w.health = 100.0
			return not d.blowing)
	# oyuncunun gözünden, gece
	_hour(22.5)
	await _until(20.0, func() -> bool:
		w.health = 100.0
		return d.blowing and d.phase == "ates")
	await _frames(20)
	var v := d.global_position - w.global_position
	await _look(atan2(-v.x, -v.z), 0.1, 0.4)
	await _shot("oyuncu_gece")
	_hour(11.0)
	if d.damage(99999.0):
		mon.on_dragon_killed()
	await _frames(35)
	await _view("dusus", d.global_position + Vector3(-13.0, 3.0, 10.0), d.global_position, 65.0, true)
	await _until(12.0, func() -> bool: return d.state == Dragon.OLU)
	await _frames(50)
	await _view("yerde", d.global_position + Vector3(-9.0, 6.0, 9.0), d.global_position, 60.0)
	mon.set_state({"soylendi": ["harabe", "kizil"], "hazine": {"acik": [0], "cozuk": [0]}})
	await _look(0.0, -0.1, 0.2)
	game.map.open()
	await _frames(20)
	await _shot("harita")
	game.map.view.zoom = game.map.view.fit * 1.6
	game.map.view.cam = Vector2(1700.0, 620.0)
	await _frames(20)
	await _shot("harita_adalar")
	game.map.close()
	game.menu.show_pause()
	await _frames(20)
	await _shot("menu")
	game.menu.resume()
