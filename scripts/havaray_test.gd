extends Node
## --havaray-test: havaray. Hattın geometrisi, sütunlar, istasyonların ve merdivenlerin boş yerde
## durması, trenlerin kendi kendine dönmesi (durma, kavis hızı, aralık), yolculuk (binme, inme, bilet),
## merdivenin çarpışması, makinistlik (yanaşma puanı, virajda konfor, geçip geri gelme, sinyal, tur),
## öteki işlerle ilişki ve kayıt.
## --havaray-shot: yalnızca görüntüler.

const FINGERPRINT := "88cdc321"

var game: Game
var metro: Havaray
var shot_mode := false
var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[havaray-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _shot(n: String) -> void:
	if not shot_mode:
		return
	for k in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://havaray_shot_%s.png" % n))
	print("[havaray-test] goruntu: %s" % n)


func _tap(a: String) -> void:
	Input.action_press(a)
	await _frames(2)
	Input.action_release(a)
	await _frames(2)


func _clear_traffic() -> void:
	game.traffic.set_physics_process(false)
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.free()
	game.traffic.cars.clear()
	game.wanted._spawn_timer = INF
	for c in game.wanted.police:
		if is_instance_valid(c):
			c.free()
	game.wanted.police.clear()


func _foot(at: Vector3) -> OnFoot:
	game.apply_state({"aracta": false, "para": 1000, "yaya_konum": at + Vector3.UP * 0.1, "saat": game.daynight.hours})
	await _frames(15)
	_clear_traffic()
	return game.walker


func _platform(i: int, along := 0.0) -> Vector3:
	return metro._at(i, along, Havaray.PLAT_IN + 2.0, Havaray.Y + Havaray.PLAT_UP + 0.05)


## Treni i. istasyonda kapıları açık bekletir.
func _park(t: Havaray.Train, i: int, dwell := 30.0) -> void:
	t.s = metro.stop_s[i]
	t.v = 0.0
	t.state = "dwell"
	t.dwell = dwell
	t.at = i
	t.next = i


func _run() -> void:
	metro = game.metro
	await _frames(30)
	_clear_traffic()
	if shot_mode:
		await _shots()
	else:
		for t: Callable in [_geometry, _clearance, _auto, _riding, _stairs, _driving, _signal_and_loop, _others, _saving]:
			await t.call()
			metro.reset()
	print("[havaray-test] SONUC: %s" % ("TAMAM" if _fails == 0 else "%d HATA" % _fails))
	get_tree().quit(1 if _fails else 0)


# ---------------------------------------------------------------- hat

func _geometry() -> void:
	_check(absf(metro.length - 2629.1) < 1.0, "hat boyu %.1f m" % metro.length)
	var worst := 0.0
	var s := 0.0
	while s < metro.length:
		var a := metro.pos(s)
		var b := metro.pos(s + 2.0)
		worst = maxf(worst, absf(a.distance_to(b) - 2.0))
		worst = maxf(worst, (b - a).normalized().distance_to(metro.tangent(s + 1.0)))
		s += 2.0
	_check(worst < 0.02, "hat kesintisiz ve yonu tutarli (sapma %.3f)" % worst)
	_check(metro.pos(0.0).distance_to(metro.pos(metro.length)) < 0.01, "hat halka biciminde kapaniyor")
	var ok := true
	for i in Havaray.STATIONS.size():
		var c: float = metro.station_s[i]
		if metro.curve_between(c - Havaray.PLAT_LEN * 0.5, c + Havaray.PLAT_LEN * 0.5):
			ok = false
		var f := metro.frame(i)
		if (metro.pos(c) - (f[0] as Vector3) - Vector3.UP * Havaray.Y).length() > 0.05:
			ok = false
	_check(ok, "istasyonlar duz parcada ve hattin ustunde")
	var near := 0
	for p in metro.pillars:
		for r: Transform3D in game.stunts.ramps:
			if Vector2(r.origin.x - p.x, r.origin.z - p.z).length() < Havaray.RAMP_CLEAR:
				near += 1
		if absf(game.city.road_projection(p).x - p.x) > 0.01 or absf(game.city.road_projection(p).z - p.z) > 0.01:
			near += 1
	_check(metro.pillars.size() >= 60 and near == 0, "%d sutun, hepsi yol ortasinda ve rampalardan uzak" % metro.pillars.size())
	var space := game.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(metro.pillars[3] + Vector3(0, 4, 0) + Vector3(3.4, 0, 0), metro.pillars[3] + Vector3(0, 4, 0) - Vector3(3.4, 0, 0))
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	_check(not hit.is_empty() and absf((hit.position as Vector3).x - metro.pillars[3].x) < 1.0, "sutunun carpismasi var")
	var blip := 0
	for b: Array in metro.blips():
		if b[1] == Havaray.COLOR:
			blip += 1
	_check(blip == Havaray.STATIONS.size(), "haritada istasyon isaretleri")
	_check(metro.map_line().size() > 400, "haritada hat cizgisi")


func _box_hits(center: Vector3, basis: Basis, size: Vector3) -> Array:
	var space := game.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = size
	q.shape = box
	q.transform = Transform3D(basis, center)
	q.collision_mask = 1
	q.exclude = [metro.body.get_rid()]
	var out := []
	for h: Dictionary in space.intersect_shape(q, 8):
		out.append(_describe(h))
	return out


func _describe(h: Dictionary) -> String:
	var col := h.collider as CollisionObject3D
	if col == null:
		return str(h.collider)
	var txt := str(col.get_parent().name) + "/" + str(col.name)
	var owner_id := col.shape_find_owner(int(h.shape))
	var o := col.shape_owner_get_owner(owner_id) as Node3D
	if o is CollisionShape3D:
		var cs := o as CollisionShape3D
		var sz := ""
		if cs.shape is BoxShape3D:
			sz = str((cs.shape as BoxShape3D).size)
		return "%s %s @%s %s" % [txt, cs.shape.get_class(), str(cs.global_position.round()), sz]
	return txt


## Merdivenler, köprüler ve trenin geçtiği yol başka bir şeye değmiyor.
func _clearance() -> void:
	var bad := []
	for i in Havaray.STATIONS.size():
		var f := metro.frame(i)
		var b := Basis.looking_at(f[1], Vector3.UP)
		var a0 := Havaray.STAIR_TOP - Havaray.STAIR_RUN - 1.0
		var a1 := Havaray.STAIR_TOP + Havaray.LANDING
		var stair := metro._at(i, (a0 + a1) * 0.5, Havaray.STAIR_LAT, City.CURB_H + 5.0)
		var hits := _box_hits(stair, Basis(Vector3.UP, atan2((f[1] as Vector3).x, (f[1] as Vector3).z)), Vector3(Havaray.STAIR_W + 0.4, 9.0, a1 - a0))
		var land := metro._at(i, Havaray.STAIR_TOP + Havaray.LANDING * 0.5, (Havaray.PLAT_OUT + Havaray.STAIR_LAT + 1.0) * 0.5, Havaray.Y + 1.6)
		hits.append_array(_box_hits(land, Basis(Vector3.UP, atan2((f[1] as Vector3).x, (f[1] as Vector3).z)), Vector3(Havaray.STAIR_LAT + 1.0 - Havaray.PLAT_OUT, 3.0, Havaray.LANDING)))
		var plat := metro._at(i, 0.0, (Havaray.PLAT_IN + Havaray.PLAT_OUT) * 0.5, Havaray.Y + 2.0)
		hits.append_array(_box_hits(plat, Basis(Vector3.UP, atan2((f[1] as Vector3).x, (f[1] as Vector3).z)), Vector3(Havaray.PLAT_OUT - Havaray.PLAT_IN, 3.2, Havaray.PLAT_LEN)))
		if not hits.is_empty():
			bad.append("%s: %s" % [Havaray.STATIONS[i][0], str(hits)])
	_check(bad.is_empty(), "merdiven, kopru ve peron bos yerde %s" % str(bad))
	var marks := []
	for m in game.find_children("*", "WorldMarker", true, false):
		if m.get_parent() == metro:
			continue
		for p in metro.stair_points():
			if Vector2(m.global_position.x - p.x, m.global_position.z - p.z).length() < 4.0:
				marks.append(str(m.label))
				break
	_check(marks.is_empty(), "merdivenlerin ustunde baska isaret yok %s" % str(marks))
	var sites := 0
	for st in game.street.sites:
		for p in metro.stair_points():
			if Vector2(st.pos.x - p.x, st.pos.z - p.z).length() < 3.0:
				sites += 1
	_check(sites == 0, "sokak hayati merdivenlere bir sey koymuyor")
	# trenin geçtiği hacim
	var hit_at := []
	var s := 0.0
	while s < metro.length:
		var p := metro.pos(s)
		var t := metro.tangent(s)
		var h := _box_hits(p + Vector3.UP * 2.0, Basis.looking_at(t, Vector3.UP), Vector3(3.2, 3.4, 5.0))
		if not h.is_empty():
			hit_at.append("%d,%d" % [roundi(p.x), roundi(p.z)])
		s += 5.0
	_check(hit_at.is_empty(), "trenin yolu acik %s" % str(hit_at.slice(0, 6)))


## Trenleri hızlandırılmış adımlarla bir buçuk tur döndürür.
func _auto() -> void:
	metro.set_physics_process(false)
	metro.trains[0].player = false
	_park(metro.trains[0], 0, 3.0)
	_park(metro.trains[1], 3, 6.0)
	var dt := 1.0 / 30.0
	var visits := [[], []]
	var stop_err := 0.0
	var curve_v := 0.0
	var min_gap := INF
	var top := 0.0
	var dwelling := [false, false]
	var t_sim := 0.0
	while t_sim < 600.0:
		for k in 2:
			var t: Havaray.Train = metro.trains[k]
			metro._auto(t, dt)
			if t.state == "dwell" and not dwelling[k]:
				visits[k].append(t.at)
				stop_err = maxf(stop_err, absf(metro.signed(t.s, metro.stop_s[t.at])))
			dwelling[k] = t.state == "dwell"
			if metro.curve_between(t.s - Havaray.TRAIN_L, t.s):
				curve_v = maxf(curve_v, t.v)
			top = maxf(top, t.v)
		min_gap = minf(min_gap, minf(metro.gap(metro.trains[0]), metro.gap(metro.trains[1])))
		t_sim += dt
	metro.set_physics_process(true)
	var order := true
	for k in 2:
		var v: Array = visits[k]
		for j in range(1, v.size()):
			if int(v[j]) != (int(v[j - 1]) + 1) % Havaray.STATIONS.size():
				order = false
	_check(visits[0].size() >= 7 and visits[1].size() >= 7 and order, "trenler istasyonlara sirayla ugruyor %s %s" % [str(visits[0]), str(visits[1])])
	_check(stop_err < 0.1, "trenler durma cizgisinde duruyor (%.2f m)" % stop_err)
	_check(curve_v <= Havaray.V_CURVE + 0.3 and top > Havaray.V_MAX - 1.0, "kaviste yavas (%.1f), duzde hizli (%.1f)" % [curve_v, top])
	_check(min_gap > Havaray.SAFE_GAP - 5.0, "trenler arasi aciliyor (en az %.0f m)" % min_gap)
	# gerçek fizikte: vagonlar rayın üstünde ve hareket ediyor
	var c := metro.trains[0].cars[1]
	var p0 := c.global_position
	metro.trains[0].dwell = 0.0
	await _frames(120)
	var p1 := c.global_position
	_check(p0.distance_to(p1) > 1.0 and absf(p1.y - Havaray.Y) < 0.05, "vagonlar hat uzerinde ilerliyor")


# ---------------------------------------------------------------- yolculuk

func _riding() -> void:
	var w := await _foot(_platform(1))
	await _frames(20)
	_check(metro.platform_of(w.global_position) == 1 and absf(w.global_position.y - (Havaray.Y + Havaray.PLAT_UP)) < 0.3, "yaya perona basiyor")
	var t: Havaray.Train = metro.trains[0]
	_park(metro.trains[1], 4)
	t.s = metro.stop_s[1] - 120.0
	t.v = 0.0
	t.state = "run"
	t.next = 1
	t.at = -1
	await _frames(5)
	_check(metro.prompt.contains("sıradaki tren"), "peronda tren bekleniyor yazisi")
	var n := 0
	while t.state != "dwell" and n < 2400:
		await _frames(10)
		n += 10
	_check(t.state == "dwell" and t.at == 1, "tren istasyona geldi")
	await _frames(3)
	_check(metro.prompt.contains("bin"), "binme yazisi: %s" % metro.prompt)
	var money := game.economy.money
	await _tap("talk")
	_check(metro.riding == t and not w.visible and game.camera.target == t.cars[1] and game.economy.money == money - Havaray.FARE, "trene binildi, bilet alindi")
	_check(game.saves.block_reason() != "" and game.sea.busy() != "", "yolculukta kayit ve baska is yok")
	t.dwell = 0.0
	n = 0
	while (t.state != "dwell" or t.at != 2) and n < 3000:
		await _frames(10)
		n += 10
		if t.state == "run" and metro.ahead(t.s, metro.stop_s[2]) > 160.0:
			t.s = metro.stop_s[2] - 150.0  # yolu kısalt
	_check(t.at == 2 and metro.riding == t and w.global_position.distance_to(t.cars[1].global_position) < 2.0, "yolcu trenle Liman'a geldi")
	await _frames(3)
	_check(metro.prompt.contains("in"), "inme yazisi: %s" % metro.prompt)
	await _tap("talk")
	await _frames(20)
	_check(metro.riding == null and w.visible and game.camera.target == w and metro.platform_of(w.global_position) == 2, "Liman peronunda inildi")
	_check(int(game.stats.get("havaray_yolculuk", 0)) >= 1, "yolculuk sayildi")
	# kayıt yüklenince yolculuk biter
	_park(t, 2)
	await _frames(3)
	await _tap("talk")
	_check(metro.riding == t, "yeniden binildi")
	game.apply_state({"aracta": false, "para": 500, "yaya_konum": Vector3(200, 1, 200)})
	await _frames(10)
	_check(metro.riding == null and game.walker.visible and not is_instance_valid(game.poyraz.held), "kayit yuklenince yolculuk biter")


func _stairs() -> void:
	var space := game.get_world_3d().direct_space_state
	var ok := true
	for i in Havaray.STATIONS.size():
		for k in 5:
			var a := Havaray.STAIR_TOP - Havaray.STAIR_RUN + Havaray.STAIR_RUN * (k + 0.5) / 5.0
			var want := lerpf(City.CURB_H, Havaray.Y + Havaray.PLAT_UP, (k + 0.5) / 5.0)
			var p := metro._at(i, a, Havaray.STAIR_LAT, 0.0)
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 20.0, p)
			q.collision_mask = 1
			var h := space.intersect_ray(q)
			if h.is_empty() or absf((h.position as Vector3).y - want) > 0.45:
				ok = false
	_check(ok, "merdivenlerin basilacak yuzeyi var")
	# yürüyerek çıkış: merdivenin dibinden yukarı yürüt
	var f := metro.frame(0)
	var w := await _foot(metro._at(0, Havaray.STAIR_TOP - Havaray.STAIR_RUN - 2.5, Havaray.STAIR_LAT, City.CURB_H))
	var d: Vector3 = f[1]
	game.camera.yaw = atan2(-d.x, -d.z)
	await _frames(5)
	Input.action_press("accelerate")
	var n := 0
	while n < 600 and metro.platform_of(w.global_position) < 0:
		game.camera.yaw = atan2(-d.x, -d.z)
		var rel := w.global_position - metro._at(0, 0, 0, 0)
		if rel.dot(d) > Havaray.STAIR_TOP + 0.5:  # köprüye vardı: perona dön
			d = -(f[2] as Vector3)
		await _frames(5)
		n += 5
	Input.action_release("accelerate")
	_check(metro.platform_of(w.global_position) == 0, "merdivenden yurunerek perona cikildi (%.1f m)" % w.global_position.y)


# ---------------------------------------------------------------- makinist

## Durma çizgisine yanaştıran basit sürücü. fast: kavise aldırmadan hızlı gider.
func _drive_to_stop(t: Havaray.Train, fast := false, overshoot := 0.0) -> bool:
	var n := 0
	while t.state != "run" and n < 600:
		await _frames(5)
		n += 5
	var target := t.next
	n = 0
	while n < 9000:
		if t.state == "dwell" and t.at == target:
			metro.force_input = Vector2.INF
			return true
		var d := metro.signed(t.s, metro.stop_s[target]) + overshoot
		var want := minf(18.0, sqrt(2.0 * 1.6 * maxf(d - 0.3, 0.0)))
		if not fast:
			want = minf(want, metro.allowed_speed(t.s) - 0.8)
		if d < -0.3:
			want = -minf(2.5, sqrt(2.0 * 0.5 * -d))
		if overshoot > 0.0 and d <= 0.3:
			overshoot = 0.0  # çizgiyi geçti: şimdi geri dön
		if t.v < want - 0.15:
			metro.force_input = Vector2(1, 0) if t.v >= -0.05 else Vector2(1, 0)
		elif t.v > want + 0.15:
			metro.force_input = Vector2(0, 1) if t.v > 0.05 else Vector2(0, 0)
			if t.v <= 0.05 and want < 0.0:
				metro.force_input = Vector2(0, 1)
		else:
			metro.force_input = Vector2(0, 0)
		if want < 0.0 and t.v > want:
			metro.force_input = Vector2(0, 1)
		elif want < 0.0 and t.v < want - 0.15:
			metro.force_input = Vector2(1, 0)
		await _frames(1)
		n += 1
	metro.force_input = Vector2.INF
	return false


func _start_shift() -> Havaray.Train:
	await _foot(metro.desk.global_position + (metro.frame(Havaray.DEPOT)[2] as Vector3) * 0.5)
	await _frames(5)
	_check(metro.prompt.contains("Makinist"), "masada vardiya yazisi")
	await _tap("talk")
	await _frames(5)
	return metro.driven


func _driving() -> void:
	var money := game.economy.money
	var t := await _start_shift()
	_check(metro.active and t == metro.trains[0] and t.player and t.at == Havaray.DEPOT and not game.walker.visible and game.camera.target == t.cars[0], "vardiya basladi, tren Merkez'de")
	_check(metro.gap(t) > Havaray.SAFE_GAP and metro.trains[1].at == (Havaray.DEPOT + 3) % 6, "oteki tren yarim tur ileride")
	_check(game.saves.block_reason() != "" and game.vigilante.active == false, "vardiyada kayit yapilmaz")
	# 1. ayak: Merkez -> Liman, kavise hızlı gir
	var ok := await _drive_to_stop(t, true)
	var ls: Dictionary = metro.last_stop
	_check(ok and int(ls.get("istasyon", -1)) == 2, "Liman'a yanasildi")
	_check(float(ls.get("isabet", 9.0)) < 1.0, "yanasma isabeti %.2f m" % float(ls.get("isabet", 9.0)))
	_check(float(ls.get("konfor", 100.0)) < 85.0, "kavise hizli girince konfor dustu (%%%d)" % roundi(float(ls.get("konfor", 0.0))))
	_check(game.economy.money == money + int(ls.get("odul", 0)) and int(ls.get("odul", 0)) > Havaray.BASE_PAY, "durak odulu odendi (%d)" % int(ls.get("odul", 0)))
	_check(game.walker.global_position.distance_to(t.cars[0].global_position) < 7.0, "makinist kabinde")
	# 2. ayak: Liman -> Sanayi, kavise yavaş, çizgiyi 12 m geçip geri gel
	var before := int(game.stats.get("havaray_durak", 0))
	ok = await _drive_to_stop(t, false, 12.0)
	ls = metro.last_stop
	_check(ok and int(ls.get("istasyon", -1)) == 3 and int(game.stats.get("havaray_durak", 0)) == before + 1, "cizgiyi gecip geri gelerek Sanayi'ye yanasildi")
	_check(float(ls.get("konfor", 0.0)) > 95.0, "kavise yavas girince konfor yerinde (%%%d)" % roundi(float(ls.get("konfor", 0.0))))
	# istasyonda bırak
	await _tap("cancel_mission")
	await _frames(10)
	_check(not metro.active and not t.player and game.walker.visible and metro.platform_of(game.walker.global_position) == 3 and game.camera.target == game.walker, "Sanayi'de vardiya birakildi, perondasin")


func _signal_and_loop() -> void:
	var t := await _start_shift()
	var o: Havaray.Train = metro.trains[1]
	_park(o, Havaray.DEPOT + 1, 9999.0)
	o.s = metro.stop_s[Havaray.DEPOT] + 110.0
	t.dwell = 0.0
	await _frames(3)
	metro.force_input = Vector2(1, 0)
	await _frames(900)
	var g := metro.gap(t)
	_check(g > Havaray.SAFE_GAP - 12.0 and absf(t.v) < 0.2, "sinyal: tam gazda bile ondeki trene carpilmadi (%.0f m)" % g)
	metro.force_input = Vector2(0, 1)
	await _frames(30)
	metro.force_input = Vector2.INF
	# yarıda bırakılamaz
	await _tap("cancel_mission")
	_check(metro.active, "istasyon disinda vardiya birakilmaz")
	# tur tamamlama
	_park(o, (Havaray.DEPOT + 3) % 6, 9999.0)
	metro.stops_done = Havaray.STATIONS.size() - 1
	var ok := await _drive_to_stop(t)
	_check(ok and not metro.active and int(game.stats.get("havaray_tur", 0)) == 1 and game.walker.visible, "alti durakta tur tamam, vardiya bitti")
	for k in 40:
		if not game.achievements.check():
			break
	_check(game.achievements.done.has("havaray"), "basari: Raydaki usta")


func _others() -> void:
	game.apply_state({"aracta": false, "para": 1000, "yaya_konum": metro.desk.global_position + Vector3.UP * 0.2, "aranma": 2})
	await _frames(10)
	_clear_traffic()
	game.wanted.stars = 2
	_check(not await metro.start_shift() and not metro.active, "aranirken vardiya verilmez")
	game.wanted.stars = 0
	await metro.start_shift()
	_check(metro.active and game.sea.busy() != "", "vardiyada deniz isi alinmaz")
	game.apply_state({"aracta": false, "para": 1000, "yaya_konum": Vector3(200, 1, 200)})
	await _frames(10)
	_check(not metro.active and not metro.trains[0].player and game.walker.visible, "kayit yuklenince vardiya biter")
	_check(Sfx.inst.lib.has("chime"), "kapi uyari sesi var (web'de ses bankasinda)")


func _saving() -> void:
	game.stats["havaray_yolculuk"] = 4
	var d := game.capture_state()
	game.apply_state({"aracta": false, "para": 10, "yaya_konum": Vector3(200, 1, 200)})
	await _frames(10)
	game.apply_state(d)
	await _frames(20)
	_check(int(game.stats.get("havaray_yolculuk", 0)) == 4, "istatistik kayitta")
	_check("%08x" % game.city.fingerprint() == FINGERPRINT, "sehrin izi degismedi")


# ---------------------------------------------------------------- görüntüler

func _look(yaw: float, pitch: float) -> void:
	game.camera.yaw = yaw
	game.camera._pitch = pitch
	game.camera._mouse_idle = 0.0


func _shots() -> void:
	game.daynight.hours = 10.5
	# sokaktan istasyon ve tren
	var f := metro.frame(1)
	var d: Vector3 = f[1]
	var n: Vector3 = f[2]
	_park(metro.trains[0], 1, 999.0)
	var w := await _foot(metro._at(1, -32.0, Havaray.STAIR_LAT - 1.0, City.CURB_H))
	game.play_time = 1.0
	await _frames(60)
	for k in 30:
		_look(atan2(-d.x, -d.z) - 0.35, 0.28)
		await _frames(2)
	await _shot("1_istasyon")
	# peronda, gelen tren
	await _foot(_platform(4, -14.0))
	var t: Havaray.Train = metro.trains[1]
	t.s = metro.stop_s[4] - 75.0
	t.state = "run"
	t.v = 9.0
	t.next = 4
	f = metro.frame(4)
	for k in 70:
		_look(atan2((f[1] as Vector3).x, (f[1] as Vector3).z) + 0.5, -0.05)
		await _frames(2)
	await _shot("2_peron")
	# yolculuk: Gölet -> Yeşiltepe, kavis
	var nn := 0
	while t.state != "dwell" and nn < 900:
		await _frames(10)
		nn += 10
	await _tap("talk")
	t.dwell = 0.0
	await _frames(400)
	await _shot("3_yolculuk")
	# makinist, akşam
	metro.reset()
	game.daynight.hours = 19.2
	var dt := await _start_shift()
	dt.dwell = 0.0
	metro.force_input = Vector2(1, 0)
	await _frames(420)
	metro.force_input = Vector2(0, 0)
	await _frames(30)
	await _shot("4_makinist")
	metro.reset()
	# gece, yukarıdan hat
	game.daynight.hours = 22.0
	await _foot(metro._at(1, -40.0, Havaray.STAIR_LAT, City.CURB_H))
	var cam := Camera3D.new()
	game.add_child(cam)
	var c := metro._at(1, 30.0, 0.0, 0.0)
	cam.global_position = metro._at(1, -60.0, -40.0, 45.0)
	cam.look_at(c + Vector3.UP * 8.0, Vector3.UP)
	cam.make_current()
	_park(metro.trains[0], 1, 999.0)
	await _frames(30)
	await _shot("5_gece")
	game.daynight.hours = 12.0
	cam.global_position = Vector3(560, 260, 1080)
	cam.look_at(Vector3(560, 0, 500), Vector3.UP)
	await _frames(30)
	await _shot("6_kus_bakisi")
	cam.queue_free()
	game.camera._cam.make_current()
	game.map.open()
	await _frames(20)
	await get_tree().create_timer(0.5).timeout
	await _shot("7_harita")
	game.map.close()
	print(n, w)
