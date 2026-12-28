extends Node
## --tir-test: Ağır Yük (Haul, Dorse, HaulYard). Avlular ve duvar açıklıkları, bağlama, dorse fiziği (iz, geri
## gidiş, makas), hasar, süre, teslim (peron ve şerit), kilitler, çakışmalar, kayıt.
## --surus=0..4: o türdeki yükü yolda sürerek gardan teslime kadar kendisi götürür. --tir-shot: görüntüler.

var game: Game
var shot_mode := false
var haul: Haul
var _fails := 0
var _cam: Camera3D


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[tir] %s %s" % ["OK  " if ok else "HATA", what])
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


func _keys(f: float, b: float, l: float, r: float) -> void:
	for e: Array in [["accelerate", f], ["brake", b], ["steer_left", l], ["steer_right", r]]:
		if e[1] > 0.0:
			Input.action_press(e[0], e[1])
		else:
			Input.action_release(e[0])


## Oyuncuyu verilen yerde (yaw: ön -Z) bir araca koyar.
func _car(xf: Transform3D, type := "tir") -> Vehicle:
	if is_instance_valid(game.walker):
		game.walker.queue_free()
		game.walker = null
	var old := game.player if is_instance_valid(game.player) else null
	if old != null:
		old.collision_layer = 0
		old.collision_mask = 0
	game._spawn_player_car(xf, Color(0.12, 0.32, 0.62), 100.0, false, null, type)
	if old != null:
		old.queue_free()
	await _wait(0.5)
	return game.player


## Tırı bu dorsenin tam altına koyup bağlar.
func _hook(t: Dorse) -> Vehicle:
	var b := t.global_basis
	var o := t.global_position - b * (Dorse.FIFTH - Dorse.PIN)
	var v := await _car(Transform3D(b, o))
	await _wait(0.4)
	if not haul.begin(t):
		print("[tir] baglanmadi: mesgul '%s', tir %s, durum %s, yildiz %d" % [game.sea.busy(), haul.my_truck(), game.game_state, game.wanted.stars])
		return null
	await get_tree().physics_frame
	return v


## Bağlı katarı, dorse xf'te (dümdüz) olacak biçimde taşır.
func _carry(xf: Transform3D) -> void:
	var v := game.player
	v.trailer.global_transform = xf
	v.place(Transform3D(xf.basis, xf * (Dorse.PIN - Dorse.FIFTH) + Vector3.UP * 0.05))
	await _wait(0.9)


func _arg(name: String, def: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return int(a.get_slice("=", 1))
	return def


func _run() -> void:
	haul = game.haul
	game.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	game.wanted.process_mode = Node.PROCESS_MODE_DISABLED
	game.story.process_mode = Node.PROCESS_MODE_DISABLED
	game.snatch.process_mode = Node.PROCESS_MODE_DISABLED  # rastgele kapkaç, tır işini "meşgul" diye engeller
	game.daynight.hours = 13.0
	await _wait(0.6)
	if shot_mode:
		await _shots()
	elif _arg("surus", -1) >= 0:
		await _drive(_arg("surus", 0))
	else:
		await _yards()
		await _hitching()
		await _physics()
		await _lean()
		await _damage()
		await _delivery()
		await _rules()
		await _saving()
	_keys(0, 0, 0, 0)
	print("[tir] SONUC: %s" % ("TAMAM" if _fails == 0 else "%d HATA" % _fails))
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- avlular

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return game.get_world_3d().direct_space_state.intersect_ray(q)


func _yards() -> void:
	_check("%08x" % game.city.fingerprint() == "88cdc321", "sehrin parmak izi ayni")
	for i in HaulYard.LIST.size():
		var ad: String = HaulYard.LIST[i].ad
		var open := true
		for x: float in [-6.0, 0.0, 6.0]:
			if not _ray(HaulYard.spot(i, Vector3(x, 1.0, -7.0)), HaulYard.spot(i, Vector3(x, 1.0, 40.0))).is_empty():
				open = false
		_check(open, "%s: kapidan yol acik" % ad)
		_check(not _ray(HaulYard.spot(i, Vector3(15.0, 1.0, -5.0)), HaulYard.spot(i, Vector3(15.0, 1.0, 6.0))).is_empty(), "%s: kapinin yani cit" % ad)
		_check(not _ray(HaulYard.spot(i, Vector3(0, 1.0, 40.0)), HaulYard.spot(i, Vector3(0, 1.0, 50.0))).is_empty(), "%s: peron duvari" % ad)
		_check(not _ray(HaulYard.spot(i, Vector3(20.0, 5.0, 20.0)), HaulYard.spot(i, Vector3(20.0, -3.0, 20.0))).is_empty(), "%s: zemin var" % ad)
		_check(HaulYard.at(HaulYard.spot(i, Vector3(3, 0, 20))) == i and HaulYard.at(HaulYard.spot(i, Vector3(3, 0, -20))) == -1, "%s: icerisi / disarisi" % ad)
	var ok := true
	for a in 4:
		for b in 4:
			if a != b and (haul.road(a, b) < 300.0 or haul.road(a, b) > 3500.0):
				ok = false
	_check(ok, "avlular arasi yol makul (gar-kuzey %d m, gar-liman %d m, gar-bati %d m)" % [haul.road(0, 1), haul.road(0, 2), haul.road(0, 3)])


# ---------------------------------------------------------------- bağlama

func _hitching() -> void:
	await _car(HaulYard.xf(0) * Transform3D(Basis.IDENTITY, Vector3(-30, 1.0, 14)), "sedan")
	var t := haul.put(0, 0, 0, 1)
	await _wait(0.3)
	_check(haul.prompt == "", "tir degilse baglama yok")
	# tır, dorseye düz bakan yerinden geri geri gelir
	var v := await _car(HaulYard.truck_xf())
	_check(v.type == "tir" and v.global_position.y > 0.6 and v.global_position.y < 1.4, "tir tekerlerinin ustunde (%.2f)" % v.global_position.y)
	var gap := Dorse.fifth_of(v).distance_to(t.pin_global())
	_check(gap > 3.0 and haul.prompt.begins_with("Geri geri"), "ilk dorse duz geride: %.1f m, '%s'" % [gap, haul.prompt])
	_check(absf((v.global_transform.affine_inverse() * t.pin_global()).x) < 0.1, "tir dorseyle ayni hizada")
	_keys(0, 0.45, 0, 0)
	var got := await _until(func() -> bool: return t.reach(v) > 0.45, 12.0)
	_keys(0, 0, 0, 0)
	Input.action_press("handbrake")
	await _wait(0.8)
	Input.action_release("handbrake")
	_check(got and t.reach(v) > 0.0, "geri geri altina girdi (%.2f)" % t.reach(v))
	_check(t.freeze and t.global_position.distance_to(HaulYard.dock_xf(0, -30.0).origin) < 0.05, "park eden dorse oynamadi")
	_check(haul.prompt.begins_with("E: Ba"), "baglama ipucu: %s" % haul.prompt)
	await _tap("talk")
	_check(haul.active and v.trailer == t and t.truck == v and not t.freeze, "E ile baglandi")
	_check(haul.dest == 1 and haul.kind == 0 and haul.pay > 700 and haul.time_left > 60.0, "is: %d TL, %.0f sn" % [haul.pay, haul.time_left])
	await _wait(1.0)
	_check(t.pin_global().distance_to(Dorse.fifth_of(v)) < 0.12, "pim tablada (%.3f m)" % t.pin_global().distance_to(Dorse.fifth_of(v)))
	_check(absf(t.global_position.y - Dorse.GROUND) < 0.2 and t.global_basis.y.y > 0.995, "dorse duz duruyor (y %.2f)" % t.global_position.y)
	_check(haul.target() == HaulYard.LIST[1].p and game.sea.busy() != "" and game.saves.block_reason() != "", "hedef, mesgul, kayit engeli")
	# çekip çıkar
	_keys(1, 0, 0, 0)
	await _wait(3.0)
	_check(v.forward_speed > 3.0 and t.pin_global().distance_to(Dorse.fifth_of(v)) < 0.2, "yuku cekiyor: %.1f m/sn" % v.forward_speed)
	_keys(0, 0, 0, 0)
	haul.fail("")
	_check(not haul.active and v.trailer == null and t.freeze and game.saves.block_reason() == "", "birakinca coruldu ve durdu")


# ---------------------------------------------------------------- sürüş

func _physics() -> void:
	haul.reset()
	# uzun düz yol: hız ve düzgünlük
	var x := 8.0 * City.BLOCK
	var xf := Transform3D(Basis(Vector3.UP, 0.0), Vector3(x + 3.5, Dorse.GROUND, 1050.0))
	var t := haul.put(0, 0, 0, 1)
	var v := await _hook(t)
	await _carry(xf)
	_check(t.pin_global().distance_to(Dorse.fifth_of(v)) < 0.15, "tasininca kopmadi (%.2f)" % t.pin_global().distance_to(Dorse.fifth_of(v)))
	_keys(1, 0, 0, 0)
	var t30 := 0.0
	var top := 0.0
	for i in 60 * 22:
		await get_tree().physics_frame
		if v.forward_speed > 14.0 and t30 == 0.0:
			t30 = i / 60.0
		top = maxf(top, v.forward_speed)
	_check(t30 > 2.5 and t30 < 14.0 and top > 19.0 and top < 32.0, "yuklu hizlanma: 50 km/sa %.1f sn, en cok %.0f km/sa" % [t30, top * 3.6])
	_check(absf(t.fold()) < 0.12 and t.global_basis.y.y > 0.99, "duz yolda katar duzgun (acı %.2f)" % t.fold())
	# fren
	var z0 := v.global_position.z
	var v0 := v.forward_speed
	_keys(0, 1, 0, 0)
	await _until(func() -> bool: return v.forward_speed < 0.5, 12.0)
	_check(absf(v.global_position.z - z0) < v0 * v0 / 8.0 and absf(t.fold()) < 0.3, "fren: %.0f m/sn'den %.0f m, acı %.2f" % [v0, absf(v.global_position.z - z0), t.fold()])
	_keys(0, 0, 0, 0)
	# viraj: dorse içeri keser
	await _carry(HaulYard.xf(0) * Transform3D(Basis(Vector3.UP, PI), Vector3(-12, Dorse.GROUND, 14)))
	_keys(0.5, 0, 0, 1)
	var most := 0.0
	var tip := 1.0
	for i in 60 * 6:
		await get_tree().physics_frame
		if v.forward_speed > 4.0:
			_keys(0, 0, 0, 1)
		most = maxf(most, absf(t.fold()))
		tip = minf(tip, t.global_basis.y.y)
	_check(most > 0.25 and most < 1.7 and tip > 0.95, "viraj: katlanma %.2f, diklik %.3f" % [most, tip])
	# geri: direksiyon sağa kırılınca dorsenin arkası sola gider (yani sapma büyür)
	await _carry(HaulYard.xf(0) * Transform3D(Basis(Vector3.UP, 0.0), Vector3(-2, Dorse.GROUND, 20)))
	var y0 := t.global_rotation.y
	_keys(0, 0.5, 0, 0.6)
	await _wait(3.0)
	var turned := angle_difference(y0, t.global_rotation.y)
	_check(absf(turned) > 0.04 and signf(turned) != signf(angle_difference(y0, v.global_rotation.y)) or absf(t.fold()) > 0.2, "geri giderken ters doner (dorse %.2f, tır %.2f)" % [turned, angle_difference(y0, v.global_rotation.y)])
	# makas: sonuna dek geri kır
	_keys(0, 0.7, 0, 1)
	var worst := 0.0
	for i in 60 * 7:
		await get_tree().physics_frame
		worst = maxf(worst, absf(t.fold()))
	_check(worst > 1.0 and worst < 1.95 and is_instance_valid(t) and t.pin_global().distance_to(Dorse.fifth_of(v)) < 0.4, "makas siniri: %.2f rad, pim %.2f m" % [worst, t.pin_global().distance_to(Dorse.fifth_of(v))])
	_keys(0, 0, 0, 0)
	haul.fail("")


## Hızlı girilen sert viraj dorseyi yatırır, yavaş girilen yatırmaz (avlunun boş ortasında, yük yük).
func _lean() -> void:
	haul.done.assign([1, 1, 1, 1, 1])
	var fell := {}
	for e: Array in [[0, 9.0], [0, 22.0], [3, 9.0], [3, 22.0]]:
		haul.reset()
		haul.done.assign([1, 1, 1, 1, 1])
		await _until(func() -> bool: return game.game_state == "play", 8.0)
		var t := haul.put(0, e[0], e[0], 1)
		var v := await _hook(t)
		if v == null:
			_check(false, "viraj olcumu kurulamadi")
			continue
		await _carry(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(700.0, Dorse.GROUND, 1300.0)))
		v.linear_velocity = -v.global_basis.z * float(e[1])
		t.linear_velocity = v.linear_velocity
		var least := 1.0
		var g := 0.0
		_keys(0.5, 0, 0, 1)
		for i in 60 * 3:
			await get_tree().physics_frame
			if not is_instance_valid(t) or t.freeze:
				break
			least = minf(least, t.global_basis.y.y)
			g = maxf(g, absf(t.side_g))
		_keys(0, 0, 0, 0)
		fell["%d:%d" % e] = least
		print("[tir] viraj: %s %d km/sa, en az diklik %.2f, yanal %.1f m/sn2, tir y %.2f" % [Haul.KINDS[e[0]].id, roundi(e[1] * 3.6), least, g, v.global_position.y if is_instance_valid(v) else -99.0])
	_check(fell.get("0:9", 0.0) > 0.95 and fell.get("3:9", 0.0) > 0.9, "yavas virajda yatmaz")
	_check(fell.get("3:22", 1.0) < 0.5, "tanker hizli sert virajda devrilir")
	haul.reset()


# ---------------------------------------------------------------- hasar, süre

func _damage() -> void:
	haul.reset()
	var t := haul.put(0, 0, 0, 1)
	var v := await _hook(t)
	await _wait(1.2)
	haul.on_crash(9.0)
	var a := 100.0 - haul.cargo
	haul.fail("")
	haul.done.assign([1, 1, 1, 1, 1])
	t = haul.put(0, 2, 2, 1)
	v = await _hook(t)
	await _wait(1.2)
	haul.on_crash(9.0)
	var b := 100.0 - haul.cargo
	_check(a > 5.0 and b > a * 2.5, "cam konteynerden cok daha kirilgan (%.0f / %.0f)" % [a, b])
	# gerçek çarpma: dorsenin yanına araç
	var c0 := haul.cargo
	await _wait(0.6)
	var hit := Vehicle.new()
	hit.configure("sedan")
	hit.transform = Transform3D(Basis.looking_at(t.global_basis.x * -1.0, Vector3.UP), t.global_transform * Vector3(5.5, 0.1, 1.0))
	game.add_child(hit)
	await get_tree().physics_frame
	hit.linear_velocity = -t.global_basis.x * 16.0
	await _wait(1.0)
	_check(haul.cargo < c0, "dorseye carpan arac yuku bozdu (%.0f -> %.0f)" % [c0, haul.cargo])
	hit.queue_free()
	haul.fail("")
	# frigo: süre bitince bozulur
	t = haul.put(0, 1, 1, 1)
	v = await _hook(t)
	haul.time_left = 0.2
	await _wait(2.5)
	_check(haul.late and haul.cargo < 98.5 and haul.cargo > 80.0, "gec kalan frigo bozuluyor (%.1f)" % haul.cargo)
	haul.fail("")
	# tanker: yük bitince patlar, iş düşer
	t = haul.put(0, 3, 3, 1)
	v = await _hook(t)
	await _wait(1.2)
	_check(t.slosh > 0.0, "tankerde calkalanma acik")
	haul.on_crash(60.0)
	await _wait(0.5)
	_check(not haul.active and (not is_instance_valid(v) or v.trailer == null), "tanker patladi, is bitti")
	await _until(func() -> bool: return game.game_state == "play", 8.0)
	# devrilme
	t = haul.put(0, 0, 0, 1)
	v = await _hook(t)
	await _wait(0.5)
	t.angular_velocity = -t.global_basis.z * 0.1
	t.global_transform = Transform3D(t.global_basis.rotated(t.global_basis.z.normalized(), 1.5), t.global_position + Vector3.UP * 1.5)
	var fell := await _until(func() -> bool: return not haul.active, 6.0)
	_check(fell, "devrilince is bitti")


# ---------------------------------------------------------------- teslim

func _delivery() -> void:
	haul.reset()
	await _until(func() -> bool: return game.game_state == "play", 8.0)
	_check(haul.open_kind() == 0, "basta yalnizca konteyner acik")
	# kilitli yük bağlanmaz
	var lock := haul.put(0, 1, 1, 1)
	var b := lock.global_basis
	await _car(Transform3D(b, lock.global_position - b * (Dorse.FIFTH - Dorse.PIN)))
	await _wait(0.4)
	_check(haul.prompt.contains("kilitli"), "kilitli yuk: %s" % haul.prompt)
	await _tap("talk")
	_check(not haul.active, "kilitli yuk baglanmadi")
	# perona
	var t := haul.put(0, 0, 0, 1)
	var v := await _hook(t)
	await _carry(HaulYard.xf(1) * Transform3D(Basis.IDENTITY, Vector3(HaulYard.DOCK_X, Dorse.GROUND, 26)))
	_check(HaulYard.at(t.global_position) == 1 and not haul.fit()[4], "avluda ama yerinde degil")
	await _tap("talk")
	_check(haul.active, "yerine girmeden teslim olmaz")
	var bay := HaulYard.dock_xf(1, HaulYard.DOCK_X)
	_keys(0, 0.4, 0, 0)
	var in_bay := await _until(func() -> bool: return haul.fit()[4] and haul.fit()[2] > -0.9, 14.0)
	_keys(0, 0, 0, 0)
	Input.action_press("handbrake")
	await _wait(1.0)
	_check(in_bay and haul.fit()[0], "geri geri perona yanasti (kayma %.2f / %.2f, aci %.2f)" % [haul.fit()[1], haul.fit()[2], haul.fit()[3]])
	_check(haul.cargo > 97.0, "peron tamponu yuku bozmadi (%.0f)" % haul.cargo)
	game.wanted.stars = 1
	await _wait(0.2)
	await _tap("talk")
	_check(haul.active and haul.prompt.begins_with("Polis"), "aranirken teslim yok")
	game.wanted.stars = 0
	await _wait(0.2)
	var m0 := game.economy.money
	await _tap("talk")
	Input.action_release("handbrake")
	_check(not haul.active and game.economy.money > m0 and int(haul.last.yildiz) == 3 and bool(haul.last.peron), "peron teslimi: +%d TL, %d yildiz" % [game.economy.money - m0, haul.last.yildiz])
	_check(v.trailer == null and game.player == v and haul.open_kind() == 1 and int(game.stats.tir_teslim) == 1, "tir bosaldi, yeni yuk acildi")
	_check(absf(bay.origin.distance_to(t.global_position)) < 1.8 and t.freeze, "dorse peronda kaldi")
	var dock_pay := int(haul.last.odeme)
	# dönüş yükü: seri
	t = haul.put(1, 0, 0, 0)
	v = await _hook(t)
	await _carry(HaulYard.lane_xf(0))
	await _wait(0.4)
	_check(haul.fit()[4] and not haul.fit()[0], "kolay serit kabul")
	m0 = game.economy.money
	var base := haul.pay
	await _tap("talk")
	_check(int(haul.last.yildiz) == 2 and haul.streak == 2 and game.economy.money - m0 == roundi(base * 1.1 / 10.0) * 10, "seritte 2 yildiz, seri primi: %d TL (peron %d)" % [haul.last.odeme, dock_pay])
	_check(haul.stars[0] == 3, "en iyi yildiz saklanir")


# ---------------------------------------------------------------- kurallar

func _rules() -> void:
	haul.reset()
	var t := haul.put(0, 0, 0, 1)
	var v := await _hook(t)
	await _tap("cancel_mission")
	_check(not haul.active, "Backspace yuku birakir")
	haul.reset()
	t = haul.put(0, 0, 0, 1)
	v = await _hook(t)
	game._exit_car(true)
	await _wait(0.5)
	_check(haul.active and haul.objective.contains("dön"), "inince geri sayim: %s" % haul.objective)
	haul._away = Haul.AWAY_TIME - 0.1
	await _wait(0.4)
	_check(not haul.active and not v.protected, "tirdan uzun kalinca is biter")
	haul.reset()
	# başka iş varken bağlanmaz
	t = haul.put(0, 0, 0, 1)
	v = await _hook(t)
	haul.reset()
	t = haul.put(0, 0, 0, 1)
	game.vigilante.active = true
	_check(not haul.begin(t) and not haul.active, "baska is varken baglanmaz")
	game.vigilante.active = false
	# bağlı dorse perondayken uzaklaşınca üstüne yenisi konmaz, bırakılmış olan yenisinin içinde kalmaz
	haul.reset()
	t = haul.put(0, 0, 0, 1)
	v = await _hook(t)
	var uzak := Node3D.new()
	game.add_child(uzak)
	uzak.global_position = HaulYard.spot(0, Vector3(0, 0, 30)) + Vector3(100.0, 0, 0)
	var acik := haul.enabled
	haul.enabled = true
	haul._stream(uzak)
	haul.enabled = acik
	_check(haul.active and not is_instance_valid(haul.parked.get("0:0")) and is_instance_valid(haul.parked.get("0:1")), "bagli dorsenin ustune yenisi konmaz (aktif %s, 0:0 %s, 0:1 %s)" % [haul.active, haul.parked.get("0:0"), haul.parked.get("0:1")])
	uzak.queue_free()
	haul.fail("")
	haul.put(0, 0, 0, 1)
	_check(t.is_queued_for_deletion(), "peronda birakilan dorse yenisine yer acar")
	# yol kesenler
	haul.reset()
	haul.done.assign([1, 1, 1, 1, 0])
	t = haul.put(0, 4, 4, 1)
	v = await _hook(t)
	await _carry(Transform3D(Basis(Vector3.UP, 0.0), Vector3(8.0 * City.BLOCK + 3.5, Dorse.GROUND, 700.0)))
	haul._bandit_cd = 0.1
	var came := await _until(func() -> bool: return not haul.bandits.is_empty(), 12.0)
	_check(came, "degerli yukte yol kesen geldi")
	if came:
		var b: Vehicle = haul.bandits[0]
		var d0 := b.global_position.distance_to(v.global_position)
		await _until(func() -> bool: return is_instance_valid(b) and b.global_position.distance_to(v.global_position) < 16.0, 25.0)
		_check(is_instance_valid(b) and b.global_position.distance_to(v.global_position) < d0, "yol kesen yaklasti (%.0f -> %.0f m)" % [d0, b.global_position.distance_to(v.global_position) if is_instance_valid(b) else -1.0])
	haul.fail("")
	_check(haul.bandits.is_empty(), "is bitince yol kesen kalmaz")
	# yayaya çarpan dorse
	t = haul.put(0, 0, 0, 1)
	v = await _hook(t)
	await _carry(Transform3D(Basis(Vector3.UP, 0.0), Vector3(8.0 * City.BLOCK + 3.5, Dorse.GROUND, 700.0)))
	_keys(1, 0, 0, 0)
	await _until(func() -> bool: return v.forward_speed > 8.0, 8.0)
	_keys(0, 0, 0, 0)
	var ped := game.peds.spawn_walking(t.global_position + Vector3.DOWN * 0.8 + t.global_basis.x * 1.2)
	var down := await _until(func() -> bool: return not is_instance_valid(ped) or ped.is_down, 1.0)
	_check(down, "dorse yayayi devirdi")
	_check(haul.blips().size() > 0 and Haul._upper("Değerli yük") == "DEĞERLİ YÜK", "harita izi ve buyuk harf")
	haul.fail("")
	# akış: gar dolunca dorseler ve tır gelir, uzaklaşınca gider
	haul.reset()
	await _car(HaulYard.xf(0) * Transform3D(Basis.IDENTITY, Vector3(0, 1.0, -30)), "sedan")
	haul.enabled = true
	await _wait(1.5)
	_check(haul.parked.size() == 5 and is_instance_valid(haul.truck), "garda 5 dorse ve tir hazir")
	# yürüyüp F ile tıra biner
	game._exit_car(true)
	game.walker.global_position = haul.truck.global_transform * Vector3(-2.2, -0.6, -1.6)
	game.walker.reset_physics_interpolation()
	await _wait(0.8)
	_check(game._enter_prompt() == "F: Araca bin", "tirin yaninda ipucu: %s" % game._enter_prompt())
	var parked := haul.truck
	await _tap("interact")
	await _until(func() -> bool: return haul.my_truck() != null, 6.0)
	_check(haul.my_truck() == parked and game.wanted.stars == 0, "F ile tira binildi, suc degil")
	await _wait(0.6)
	_check(haul.prompt.begins_with("Geri geri") and haul.near_load != null, "binince yol gosterir: %s" % haul.prompt)
	await _car(Transform3D(Basis.IDENTITY, Vector3(350, 1.0, 350)), "sedan")
	await _wait(1.2)
	_check(not is_instance_valid(haul.truck) and not is_instance_valid(haul.parked.get("0:0")), "uzaklasinca silindi")
	haul.enabled = false


# ---------------------------------------------------------------- kayıt

func _saving() -> void:
	haul.reset()
	haul.done.assign([3, 2, 1, 0, 0])
	haul.stars.assign([3, 2, 1, 0, 0])
	var d: Dictionary = JSON.parse_string(JSON.stringify(haul.get_state()))
	haul.reset()
	_check(haul.open_kind() == 0, "sifirlandi")
	haul.set_state(d)
	_check(haul.done == [3, 2, 1, 0, 0] and haul.stars == [3, 2, 1, 0, 0] and haul.open_kind() == 3, "kayittan dondu")
	haul.set_state({})
	_check(haul.open_kind() == 0, "eski kayit: bos")
	_check(game.capture_state().has("tir"), "oyun kaydinda yer var")
	_check(game.menu.stats_text().contains("Ağır yük"), "istatistik satiri")


# ---------------------------------------------------------------- baştan sona sürüş

## Yolu izleyerek hedef avluya gider, geri geri perona yanaşır; olmazsa şeride bırakır.
func _drive(kind: int) -> void:
	if kind > 0:
		for i in kind:
			haul.done[i] = 1
	var to := 1 + kind % 3
	var t := haul.put(0, kind, kind, to)
	var v := await _hook(t)
	_check(v != null, "baglandi: %s -> %s" % [Haul.KINDS[kind].ad, HaulYard.LIST[to].ad])
	var x: float = HaulYard.PICKS[0][kind]
	var pts: Array[Vector3] = [HaulYard.spot(0, Vector3(x, 0, 20)), HaulYard.spot(0, Vector3(x * 0.5, 0, 14)), HaulYard.spot(0, Vector3(0, 0, 4)), HaulYard.spot(0, Vector3(0, 0, -5))]
	var route := game.city.gps_route(HaulYard.spot(0, Vector3(0, 0, -8)), HaulYard.spot(to, Vector3(0, 0, -8)))
	for i in range(1, route.size()):
		pts.append(route[i])
	pts.append(HaulYard.spot(to, Vector3(0, 0, -4)))
	pts.append(HaulYard.spot(to, Vector3(3, 0, 6)))
	pts.append(HaulYard.spot(to, HaulYard.LANE + Vector3(0, 0, -13)))
	pts.append(HaulYard.spot(to, HaulYard.LANE + Vector3(0, 0, 30)))
	var t0 := haul.time_left
	var most := 0.0
	var seg := 0
	var stuck := 0.0
	var back := 0.0
	var takilma := 0
	for i in 60 * 260:
		await get_tree().physics_frame
		if not haul.active:
			break
		most = maxf(most, absf(t.fold()))
		if i % 180 == 0:
			print("[tir] yol: %.0f sn, yer (%.0f, %.0f), hiz %.0f, parca %d/%d, yuk %.0f" % [i / 60.0, v.global_position.x, v.global_position.z, v.forward_speed, seg, pts.size(), haul.cargo])
		if haul.fit()[4] and HaulYard.at(t.global_position) == to:
			break
		# yol üstünde ileri bakılan nokta
		var p := v.global_position
		p.y = 0.0
		while seg < pts.size() - 2 and (_along(pts[seg], pts[seg + 1], p) >= 1.0 or (HaulYard.at(p) == to and seg < pts.size() - 4)):
			seg += 1
		var look := 7.0 + maxf(v.forward_speed, 0.0) * 0.55
		var u := clampf(_along(pts[seg], pts[seg + 1], p), 0.0, 1.0)
		var at := pts[seg].lerp(pts[seg + 1], u)
		var s := seg
		var left := look
		while s < pts.size() - 1:
			var d := at.distance_to(pts[s + 1])
			if d >= left or s == pts.size() - 2:
				at += (pts[s + 1] - at).normalized() * minf(left, d)
				break
			left -= d
			at = pts[s + 1]
			s += 1
		var l := v.global_transform.affine_inverse() * at
		var ang := atan2(l.x, -l.z)
		var near_turn := INF
		for k in range(seg + 1, mini(seg + 4, pts.size() - 1)):
			var a := (pts[k] - pts[k - 1]).normalized().angle_to((pts[k + 1] - pts[k]).normalized())
			if a > 0.3:
				near_turn = minf(near_turn, p.distance_to(pts[k]))
		var want := clampf(sqrt(2.0 * 2.2 * maxf(near_turn - 14.0, 0.0)) + 6.0, 6.0, 20.0)
		if absf(ang) > 0.25:
			want = minf(want, 7.0)
		if HaulYard.at(p) == to:
			want = 4.0
		var st := clampf(ang * 2.2, -1.0, 1.0)
		if back > 0.0:
			back -= 1.0 / 60.0
			_keys(0, 0.7, maxf(st, 0.0), maxf(-st, 0.0))
			continue
		_keys(0.9 if v.forward_speed < want else 0.0, 0.6 if v.forward_speed > want + 2.5 else 0.0, maxf(-st, 0.0), maxf(st, 0.0))
		stuck = stuck + 1.0 / 60.0 if absf(v.forward_speed) < 0.4 else 0.0
		if stuck > 3.0:
			stuck = 0.0
			back = 2.5
			takilma += 1
			if takilma > 5:
				break
			print("[tir] takildi: %s, hedef %s" % [v.global_position, at])
	_keys(0, 0, 0, 0)
	Input.action_press("handbrake")
	await _wait(1.5)
	print("[tir] vardi mi: avlu %d, sure kaldi %.0f / %.0f, yuk %.0f, en cok katlanma %.2f, uyum %s" % [HaulYard.at(t.global_position), haul.time_left, t0, haul.cargo, most, haul.fit() if haul.active else []])
	_check(haul.active and haul.fit()[4], "seride girdi")
	_check(haul.time_left > 0.0, "sure yetti")
	await _tap("talk")
	Input.action_release("handbrake")
	_check(not haul.active and haul.last.get("tur", -1) == kind, "teslim edildi")


func _along(a: Vector3, b: Vector3, p: Vector3) -> float:
	var d := b - a
	d.y = 0.0
	return (p - a).dot(d) / maxf(d.length_squared(), 0.01)


# ---------------------------------------------------------------- görüntüler

func _shot(name: String, from: Vector3, at: Vector3, fov := 60.0) -> void:
	if from != Vector3.INF:
		if _cam == null:
			_cam = Camera3D.new()
			game.add_child(_cam)
			_cam.far = 1500.0
		_cam.fov = fov
		_cam.look_at_from_position(from, at)
		_cam.make_current()
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tir_shot_%s.png" % name))
	game.camera._cam.make_current()


func _shots() -> void:
	haul.done.assign([1, 1, 1, 1, 0])
	for i in 5:
		haul.put(0, i, i, 1 + i % 3)
	var v := await _car(HaulYard.truck_xf())
	await _wait(2.0)
	var g := func(x: float, y: float, z: float) -> Vector3: return HaulYard.spot(0, Vector3(x, y, z))
	await _shot("gar", g.call(24, 15, 6), g.call(-12, 1, 36), 62.0)
	await _shot("kapi", g.call(9, 3.2, -16), g.call(-2, 4.0, 14), 62.0)
	await _shot("dorseler", g.call(8, 2.4, 25), g.call(-16, 2.0, 41), 55.0)
	await _shot("cekici", g.call(-24.5, 2.2, 14.5), g.call(-30, 1.5, 22), 48.0)
	game.camera.snap_behind() if game.camera.has_method("snap_behind") else null
	await _wait(1.5)
	await _shot("oyun_geri", Vector3.INF, Vector3.ZERO)
	v = await _hook(haul.parked["0:3"])
	await _carry(Transform3D(Basis.IDENTITY, Vector3(8.0 * City.BLOCK + 3.5, Dorse.GROUND, 900.0)))
	_keys(1, 0, 0, 0)
	await _wait(6.0)
	var o := v.global_position
	await _shot("yol", o + Vector3(-9, 2.6, -9), o + Vector3(0, 1.2, 4), 58.0)
	await _shot("oyun_yol", Vector3.INF, Vector3.ZERO)
	_keys(0, 0, 0, 0)
	await _carry(HaulYard.xf(1) * Transform3D(Basis(Vector3.UP, 0.18), Vector3(HaulYard.DOCK_X - 1.5, Dorse.GROUND, 31)))
	haul.dest = 1
	_keys(0, 0.35, 0.3, 0)
	await _wait(1.6)
	await _shot("oyun_peron", Vector3.INF, Vector3.ZERO)
	_keys(0, 0, 0, 0)
	var h := func(x: float, y: float, z: float) -> Vector3: return HaulYard.spot(1, Vector3(x, y, z))
	await _shot("peron", h.call(24, 6, 22), h.call(6, 1.5, 40), 58.0)
	game.daynight.hours = 22.0
	await _wait(2.0)
	await _shot("gece", h.call(26, 9, 8), h.call(-6, 2, 38), 64.0)
