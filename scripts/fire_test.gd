extends Node
## --fire-test: itfaiye. İstasyon ve bekleyen araç, aracın modeli ve sürüşü, su topu (nişan, araç itme),
## yangın çağrısı (varış, söndürme, ödül, sıradaki çağrı), geç kalma, yayılma, başarısızlık, araçtan inme,
## öteki işlerle ilişki, ağ ve kayıt.
## --fire-shot: yalnızca görüntüler: istasyon, gece sireni, söndürme, uzaktan duman, harita.

const FINGERPRINT := "88cdc321"

var game: Game
var fire: FireDept
var shot_mode := false
var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[fire-test] %s %s" % ["OK  " if ok else "HATA", what])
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
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://fire_shot_%s.png" % n))
	print("[fire-test] goruntu: %s" % n)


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


func _road(a: Vector2i, b: Vector2i, along: float) -> Transform3D:
	var dir := (game.city.node_pos(b) - game.city.node_pos(a)).normalized()
	return Transform3D(Basis.looking_at(dir, Vector3.UP), game.city.lane_point(a, b, along) + Vector3.UP * 0.9)


func _drive(type: String, xf: Transform3D, more := {}) -> Vehicle:
	var d := {"aracta": true, "arac_tur": type, "para": 1000, "arac_konum": xf, "saat": game.daynight.hours}
	d.merge(more)
	game.apply_state(d)
	await _frames(40)
	_clear_traffic()
	return game.player


func _foot(at: Vector3) -> OnFoot:
	game.apply_state({"aracta": false, "para": 1000, "yaya_konum": at + Vector3.UP * 0.1, "saat": game.daynight.hours})
	await _frames(15)
	_clear_traffic()
	return game.walker


## Aracı yangın yerinin önündeki yola koyar (alev hattına bakan şeritte).
func _to_site() -> void:
	var car := game.player
	var p := fire.site + fire.site_out * 9.0
	p.y = 0.9
	var along := fire.site_out.cross(Vector3.UP)
	car.place(Transform3D(Basis.looking_at(along, Vector3.UP), p))
	car.linear_velocity = Vector3.ZERO
	await _frames(20)


## Bütün alevleri sırayla sular; döner: geçen kare sayısı.
func _douse_all(limit := 3600) -> int:
	var n := 0
	fire.force_spray = true
	while n < limit and not fire.live_flames().is_empty() and fire.phase == "sondur":
		var best: FireFlame = null
		for f in fire.live_flames():
			if best == null or f.hp < best.hp:
				best = f
		fire.force_aim = best.global_position + Vector3.UP * 0.6
		await _frames(10)
		n += 10
	fire.force_spray = false
	fire.force_aim = Vector3.INF
	await _frames(2)
	return n


func _run() -> void:
	fire = game.fire
	await _frames(30)
	_clear_traffic()
	if shot_mode:
		await _shots()
	else:
		for t: Callable in [_station, _vehicle, _cannon, _call, _late_and_spread, _failing, _leaving, _others, _saving]:
			await t.call()
			fire.reset()
	print("[fire-test] SONUC: %s" % ("TAMAM" if _fails == 0 else "%d HATA" % _fails))
	get_tree().quit(1 if _fails else 0)


# ---------------------------------------------------------------- istasyon

func _station() -> void:
	_check(not Vehicle.TYPE_ORDER.has("itfaiye") and Vehicle.TYPES.has("itfaiye"), "itfaiye trafige karismayan bir arac turu")
	var xf := fire.spot_xf()
	var space := game.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.2, 7.2)
	q.shape = box
	q.transform = Transform3D(xf.basis, xf.origin + Vector3.UP * 0.9)
	q.collision_mask = 1
	var hits := space.intersect_shape(q, 8)
	_check(hits.is_empty(), "park yeri bos (%d engel)" % hits.size())
	_check(game.city.district_at(xf.origin) >= 0 and absf(xf.origin.y - 1.5) < 1.0, "park yeri kaldirimda")
	var close := 999.0
	for m in game.find_children("*", "WorldMarker", true, false):
		if m != fire.marker and (m as Node3D).visible:
			close = minf(close, (m as Node3D).global_position.distance_to(fire.marker.global_position))
	_check(close > 25.0, "istasyon isareti oteki isaretlerden uzak (%.0f m)" % close)
	_check(fire.sign != null, "istasyon tabelasi var")
	# oyuncu gelince araç çıkar
	fire.enabled = true
	await _foot(xf.origin + xf.basis.x * 6.0 + Vector3.UP * 0.3)
	game.play_time = 1.0
	await _frames(60)
	_check(is_instance_valid(fire.truck), "istasyonda itfaiye araci bekliyor")
	if is_instance_valid(fire.truck):
		await _frames(120)
		var t := fire.truck
		_check(t.global_position.distance_to(xf.origin) < 0.8 and t.global_basis.y.y > 0.97, "bekleyen arac yerinde ve dik duruyor")
		_check(t.type == "itfaiye" and absf(t.body_color.r - Vehicle.FIRE_RED.r) < 0.01, "arac kirmizi itfaiye araci")
	fire.enabled = false
	if is_instance_valid(fire.truck):
		fire.truck.queue_free()
		fire.truck = null


# ---------------------------------------------------------------- araç

func _vehicle() -> void:
	var car := await _drive("itfaiye", _road(Vector2i(3, 9), Vector2i(4, 9), 8.0))
	_check(car.type == "itfaiye" and car.wheel_pos.size() == 4, "itfaiye araci dort tekerli")
	_check(car.cannon != null, "modelde su topu var")
	_check(car._light_red != null and car._light_blue != null, "tepe lambasi var")
	_check(not car.is_police, "itfaiye polis sayilmiyor")
	_check(fire.has_cannon() and fire.my_truck() == car, "oyuncu itfaiye aracinda")
	var n := NetState.unpack(game.online.my_state())
	_check(n.type == "truck", "agda kamyon olarak gorunur")
	# sürüş
	Input.action_press("accelerate")
	await _frames(240)
	Input.action_release("accelerate")
	_check(car.linear_velocity.length() > 12.0, "itfaiye araci hizlaniyor (%.1f m/sn)" % car.linear_velocity.length())
	_check(car.global_basis.y.y > 0.95, "suruste dik")
	var v0 := car.linear_velocity.length()
	Input.action_press("brake")
	await _frames(90)
	Input.action_release("brake")
	_check(car.linear_velocity.length() < v0 * 0.4, "fren tutuyor (%.1f -> %.1f)" % [v0, car.linear_velocity.length()])
	# silah bu araçtan kullanılmaz
	game.arsenal.owned[0] = true
	game.arsenal.select(0)
	_check(not game.arsenal.can_fire_here(), "itfaiye aracindan ates edilmez")
	game.arsenal.select(-1)
	# G kanunsuz görevini değil itfaiyeyi başlatır
	await _tap("vigilante")
	_check(fire.active and not game.vigilante.active, "G itfaiye nobetini baslatir")
	fire.end("test")
	# polis aracında G yine kanunsuz görevidir
	await _drive("sedan", _road(Vector2i(3, 9), Vector2i(4, 9), 8.0), {"arac_polis": true})
	if game.player.is_police:
		await _tap("vigilante")
		_check(game.vigilante.active and not fire.active, "polis aracinda G kanunsuz gorevi")
		game.vigilante.reset()


# ---------------------------------------------------------------- su topu

func _cannon() -> void:
	var car := await _drive("itfaiye", _road(Vector2i(3, 9), Vector2i(4, 9), 20.0))
	var right := car.global_basis.x
	var aim := car.global_position + right * 14.0 + Vector3.DOWN * 0.8
	fire.force_aim = aim
	await _frames(10)
	var c := car.cannon
	var fwd := c.global_basis.z.normalized()  # namlu modelde +Z
	var want := (aim - c.global_position)
	want.y = 0.0
	fwd.y = 0.0
	_check(fwd.normalized().dot(want.normalized()) > 0.95, "su topu nisana donuyor")
	_check(not fire._stream.emitting, "basilmadan su akmiyor")
	# yandaki aracı iter
	var other := Vehicle.new()
	other.configure("hatch", true)
	other.transform = Transform3D(car.global_basis, car.global_position - right * 7.0 + Vector3.UP * 0.2)
	game.add_child(other)
	await _frames(60)
	var before := other.global_position
	fire.force_aim = other.global_position + Vector3.UP * 0.3
	fire.force_spray = true
	await _frames(90)
	_check(fire._stream.emitting and fire.spraying and fire.aim_point != Vector3.INF, "su topu calisiyor")
	_check(other.global_position.distance_to(before) > 0.4, "su araci itiyor (%.2f m)" % other.global_position.distance_to(before))
	# erim sınırı
	fire.force_aim = car.global_position + right * 200.0
	await _frames(5)
	_check(fire.nozzle(car).distance_to(fire.aim_point) <= FireDept.RANGE + 0.1, "su erimi sinirli")
	fire.force_spray = false
	fire.force_aim = Vector3.INF
	await _frames(5)
	_check(not fire._stream.emitting, "birakinca su kesiliyor")
	other.queue_free()
	# araçtan inince top susar
	fire.force_spray = true
	await _tap("interact")
	await _frames(60)
	_check(not game.in_car() and not fire.spraying, "aractan inince su topu calismaz")
	fire.force_spray = false


# ---------------------------------------------------------------- çağrı

func _call() -> void:
	await _drive("itfaiye", _road(Vector2i(3, 9), Vector2i(4, 9), 20.0))
	var m0 := game.economy.money
	var s0 := int(game.stats.get("itfaiye_sondurulen", 0))
	await _tap("vigilante")
	_check(fire.active and fire.phase == "yol" and fire.level == 1, "nobet basladi, yangina gidiliyor")
	var d := game.player.global_position.distance_to(fire.site)
	_check(d > FireDept.SITE_MIN - 20.0 and d < FireDept.SITE_MAX + 20.0, "yangin uygun uzaklikta (%d m)" % roundi(d))
	_check(fire.live_flames().size() == fire.flame_count_for(1), "ilk yanginda %d alev" % fire.flame_count_for(1))
	_check(fire.target() == fire.site, "GPS yangina gosteriyor")
	await _frames(30)
	_check(game.hud.route.size() > 1, "rota cizildi")
	var has_blip := false
	for b: Array in game.hud.blips:
		if (b[0] as Vector3).distance_to(fire.site) < 1.0:
			has_blip = true
	_check(has_blip, "haritada yangin isareti")
	_check(game.player.siren_on, "yola cikinca siren acik")
	_check(game.hud._objective.visible and game.hud._objective.text.contains("İTFAİYE"), "gorev yazisi gorunuyor")
	# alevler duvarın dibinde, kaldırımda
	var space := game.get_world_3d().direct_space_state
	var bad := 0
	for f in fire.live_flames():
		var q := PhysicsRayQueryParameters3D.create(f.global_position + Vector3.UP * 3.0, f.global_position + Vector3.DOWN * 1.0)
		q.collision_mask = 1
		var h := space.intersect_ray(q)
		if h.is_empty() or absf(h.position.y - f.global_position.y) > 0.4:
			bad += 1
	_check(bad == 0, "alevler kaldirimda (%d sorunlu)" % bad)
	await _to_site()
	await _frames(5)
	_check(fire.phase == "sondur" and absf(fire.time_left - FireDept.FIGHT_TIME) < 1.0, "yangin yerine varildi")
	_check(not game.player.siren_on, "yangin yerinde siren kapali")
	var used := await _douse_all()
	_check(fire.phase == "bekle", "butun alevler sondu (%.1f sn)" % (used / 60.0))
	_check(game.economy.money > m0 + fire.reward_for(1) - 1, "odul verildi")
	_check(int(game.stats.get("itfaiye_sondurulen", 0)) == s0 + 1 and fire.put_out == 1, "istatistik yazildi")
	await _frames(int(FireDept.NEXT_DELAY * 60) + 10)
	_check(fire.phase == "yol" and fire.level == 2 and fire.live_flames().size() == fire.flame_count_for(2), "sonraki ihbar geldi, yangin buyudu")
	await _to_site()
	var used2 := await _douse_all()
	_check(fire.phase == "bekle" and fire.put_out == 2, "ikinci yangin da sondu (%.1f sn)" % (used2 / 60.0))
	_check(fire.flame_count_for(20) <= 9 and fire.spread_time_for(30) >= 5.0, "zorluk sinirli")
	fire.end("test")
	_check(not fire.active and fire.site == Vector3.INF and fire.flames.is_empty(), "nobet bitince yangin temizlendi")


# ---------------------------------------------------------------- geç kalma, yayılma

func _late_and_spread() -> void:
	await _drive("itfaiye", _road(Vector2i(3, 9), Vector2i(4, 9), 20.0))
	fire.start()
	var n0 := fire.live_flames().size()
	fire.time_left = 0.05
	await _frames(5)
	_check(fire.phase == "sondur", "gec kalinca yangin buyudu ve sondurme basladi")
	_check(fire.live_flames().size() > n0, "gec kalinca alev artti (%d > %d)" % [fire.live_flames().size(), n0])
	# sulanmayan alevler büyür ve yayılır
	var n1 := fire.live_flames().size()
	for f in fire.live_flames():
		f.hp = 0.5
	await _frames(240)
	var grew := true
	for f in fire.live_flames():
		if f.hp <= 0.5:
			grew = false
	_check(grew, "sulanmayan alev buyuyor")
	n1 = fire.live_flames().size()
	for f in fire.live_flames():
		f.hp = 1.0
	fire._spread_t = 0.01
	await _frames(5)
	_check(fire.live_flames().size() == n1 + 1, "guclu alev yanina sicradi (%d -> %d)" % [n1, fire.live_flames().size()])
	var p := fire.live_flames()
	var tight := false
	for i in p.size():
		for j in range(i + 1, p.size()):
			if FireDept._flat(p[i].position, p[j].position) < 1.5:
				tight = true
	_check(not tight, "alevler ust uste binmiyor")
	fire.end("test")


# ---------------------------------------------------------------- başarısızlık

func _failing() -> void:
	await _drive("itfaiye", _road(Vector2i(3, 9), Vector2i(4, 9), 20.0))
	fire.start()
	await _to_site()
	fire.time_left = 0.05
	await _frames(5)
	_check(not fire.active, "sure dolunca nobet biter")
	fire.start()
	await _to_site()
	var most := 0
	for k in 200:
		if not fire.active:
			break
		fire._spread(fire.site_out.cross(Vector3.UP))
		most = maxi(most, fire.live_flames().size())
		for f in fire.live_flames():
			f.hp = 1.0
		if most >= FireDept.MAX_FLAMES:
			await _frames(3)
	_check(not fire.active and most >= FireDept.MAX_FLAMES, "alev siniri asilinca nobet biter (%d alev)" % most)
	# yanan yerde yaya yanar
	fire.start()
	await _to_site()
	var f0: FireFlame = fire.live_flames()[0]
	f0.hp = 1.0
	await _tap("interact")
	await _frames(60)
	var w := game.walker
	var h0 := w.health
	w.global_position = f0.global_position + Vector3.UP * 0.1
	w.velocity = Vector3.ZERO
	await _frames(70)
	_check(w.health < h0, "alevin icindeki yaya yaniyor (%.0f -> %.0f)" % [h0, w.health])
	fire.end("test")


# ---------------------------------------------------------------- araçtan inme, aranma

func _leaving() -> void:
	await _drive("itfaiye", _road(Vector2i(3, 9), Vector2i(4, 9), 20.0))
	fire.start()
	await _tap("interact")
	await _frames(60)
	_check(fire.active, "kisa sure inmek nobeti bitirmez")
	await _frames(int(FireDept.AWAY * 60) + 20)
	_check(not fire.active, "araca donmeyince nobet biter")
	await _drive("itfaiye", _road(Vector2i(3, 9), Vector2i(4, 9), 20.0))
	fire.start()
	game.wanted.add_heat(2.0, "test")
	await _frames(5)
	_check(not fire.active, "aranınca nobet biter")
	game.wanted.reset()
	_clear_traffic()
	await _drive("itfaiye", _road(Vector2i(3, 9), Vector2i(4, 9), 20.0))
	fire.start()
	await _tap("vigilante")
	_check(not fire.active, "G ile nobet birakilir")


# ---------------------------------------------------------------- öteki işler

func _others() -> void:
	await _drive("itfaiye", _road(Vector2i(3, 9), Vector2i(4, 9), 20.0))
	fire.start()
	_check(game.saves.block_reason() != "", "nobette kayit yapilmaz")
	_check(game.sea.busy() != "", "nobette deniz isi alinmaz")
	_check(not game.vigilante.start(), "nobette kanunsuz gorevi alinmaz")
	_check(not game.cash_van._can_start(), "nobette para nakli cikmaz")
	await _frames(5)
	var vis := 0
	for g in game.missions.givers:
		if g.visible:
			vis += 1
	_check(vis == 0, "nobette gorev isaretleri gizli")
	fire.end("test")
	# başka iş sürerken nöbet alınmaz
	game.story.enabled = true
	game.story.active = true
	_check(not fire.start(), "hikaye surerken nobet alinmaz")
	game.story.active = false
	game.story.enabled = false
	var found := false
	for a: Array in Achievements.LIST:
		if a[0] == "itfaiye":
			found = true
	_check(found, "itfaiye basarimi var")


# ---------------------------------------------------------------- kayıt

func _saving() -> void:
	await _drive("itfaiye", _road(Vector2i(3, 9), Vector2i(4, 9), 20.0))
	game.stats["itfaiye_sondurulen"] = 7
	var d := game.capture_state()
	_check(String(d.get("arac_tur", "")) == "itfaiye", "kayitta arac turu itfaiye")
	game.apply_state({"aracta": false, "para": 10, "yaya_konum": Vector3(200, 1, 200)})
	await _frames(20)
	game.apply_state(d)
	await _frames(40)
	_check(game.in_car() and game.player.type == "itfaiye" and game.player.cannon != null, "kayittan itfaiye araciyla donuldu")
	_check(int(game.stats.get("itfaiye_sondurulen", 0)) == 7, "istatistik kayitta")
	_check(game.player.global_basis.y.y > 0.95, "yuklenen arac dik")
	_check("%08x" % game.city.fingerprint() == FINGERPRINT, "sehrin izi degismedi")


# ---------------------------------------------------------------- görüntüler

func _shots() -> void:
	game.daynight.hours = 11.0
	fire.enabled = true
	var xf := fire.spot_xf()
	await _foot(xf.origin + xf.basis.x * 9.0 + xf.basis.z * 9.0)
	game.play_time = 1.0
	await _frames(90)
	game.camera.yaw = atan2(-xf.basis.x.x, -xf.basis.x.z) + 0.5
	await _frames(40)
	await _shot("1_istasyon")
	fire.enabled = false
	# gece, siren
	game.daynight.hours = 22.0
	var car := await _drive("itfaiye", _road(Vector2i(3, 9), Vector2i(4, 9), 20.0))
	fire.start()
	Input.action_press("accelerate")
	await _frames(100)
	Input.action_release("accelerate")
	await _shot("2_gece_siren")
	# yangın yerinde, alevler
	await _to_site()
	await _frames(30)
	game.camera.yaw = car.global_rotation.y + 0.9
	await _frames(40)
	await _shot("3_yangin_gece")
	fire.force_spray = true
	fire.force_aim = fire.live_flames()[0].global_position + Vector3.UP * 0.6
	await _frames(60)
	await _shot("4_su_topu_gece")
	fire.force_spray = false
	fire.end("test")
	# gündüz söndürme
	game.daynight.hours = 15.0
	car = await _drive("itfaiye", _road(Vector2i(3, 9), Vector2i(4, 9), 20.0))
	fire.start()
	await _to_site()
	await _frames(30)
	game.camera.yaw = car.global_rotation.y + 0.7
	await _frames(40)
	await _shot("5_yangin_gunduz")
	fire.force_spray = true
	fire.force_aim = fire.live_flames()[1].global_position + Vector3.UP * 0.6
	await _frames(70)
	await _shot("6_su_topu_gunduz")
	fire.force_spray = false
	fire.end("test")
	# uzaktan duman
	car = await _drive("itfaiye", _road(Vector2i(3, 9), Vector2i(4, 9), 20.0))
	fire.start()
	await _frames(60)
	var to := fire.site - car.global_position
	car.place(Transform3D(Basis.looking_at(Vector3(to.x, 0, to.z).normalized(), Vector3.UP), car.global_position))
	await _frames(90)
	var cam := Camera3D.new()  # yukarıdan, yangın yönüne bakan ayrı kamera
	game.add_child(cam)
	cam.global_position = car.global_position + Vector3.UP * 30.0
	cam.look_at(fire.site + Vector3.UP * 30.0, Vector3.UP)
	cam.make_current()
	await _frames(10)
	await _shot("7_uzaktan_duman")
	cam.queue_free()
	game.camera._cam.make_current()
	fire.end("test")
