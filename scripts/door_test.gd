extends Node
## --door-test: insan modeli (eklemler, poz, çeşitlilik), araç modelleri (kapı, koltuk, sürücü),
## araçtan inme ve binme animasyonu, sürücülü aracı çalma, polis memurları, yarıda kesilen binme.
## --door-shot: ayrıca yakın çekim ekran görüntüleri (pencereli çalıştırın).

var game: Game
var shot_mode := false
var _fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[kapi] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://door_shot_%s.png" % name))
	print("[kapi] goruntu: %s" % name)


## Trafik durdurulur: rastgele geçen bir araç sahneye girince karakter ona biniyor, kamyonu itiyordu.
func _start(t: String, pos: Vector3, dir: Vector3) -> void:
	game.traffic.set_process(false)
	game.traffic.set_physics_process(false)
	for c in game.traffic.cars:
		if is_instance_valid(c) and c != game.player:
			c.queue_free()
	game.traffic.cars.clear()
	game.apply_state({"aracta": true, "arac_tur": t, "arac_konum": Transform3D(Basis.looking_at(dir, Vector3.UP), pos)})
	await _wait(0.8)


func _clear_traffic() -> void:
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.traffic.cars.clear()


func _meshes(n: Node) -> int:
	return n.find_children("*", "MeshInstance3D", true, false).size()


func _run() -> void:
	game.instant_doors = false
	if shot_mode:
		game.menu.set_process_unhandled_input(false)  # pencereye ulaşan gerçek tuşlar menü açmasın
	game.daynight.hours = 11.0
	await _wait(0.5)
	var road_z := City.BLOCK * 7.0 + City.LANE
	var x0 := City.BLOCK * 6.3

	# --- insan modeli
	var m := HumanModel.new()
	m.build_model()
	add_child(m)
	_check(_meshes(m) >= 24, "insan modeli ayrintili (%d parca)" % _meshes(m))
	m.walk_pose(PI * 1.5, 4.0)
	var k1 := m.knee_l.rotation.x
	m.walk_pose(PI * 0.5, 4.0)
	var k2 := m.knee_r.rotation.x
	_check(k1 < -0.3 and k2 < -0.3, "yururken dizler bukuluyor (%.2f, %.2f)" % [k1, k2])
	m.walk_pose(0.0, 7.5)
	_check(m.elbow_l.rotation.x > 0.9, "kosarken dirsekler bukuluyor")
	m.walk_pose(0.0, 0.0)
	m.seat_pose(1.0)
	_check(absf(m.leg_l.rotation.x - 1.45) < 0.01 and m.knee_l.rotation.x < -1.3, "oturma pozu")
	m.queue_free()
	await _wait(3.0)  # yayalar birkaç saniyede çoğalır
	var styles := {}
	var shirts := {}
	for k in 5:  # ilk yayalar rastgele benzer çıkabilir: yenilerini bekle
		for p in game.peds.peds:
			if is_instance_valid(p):
				styles[p._visual.hair_style] = true
				shirts[p._visual.shirt_color.to_html()] = true
		if styles.size() >= 3 and shirts.size() >= 4:
			break
		await _wait(1.5)
	_check(styles.size() >= 3 and shirts.size() >= 4, "yayalar farkli gorunuyor (%d yaya: %d sac, %d gomlek)" % [game.peds.peds.size(), styles.size(), shirts.size()])

	# --- araç modelleri: kapı, koltuk, sürücü başı tavanın altında
	_clear_traffic()
	for t: String in Vehicle.TYPE_ORDER:
		await _start(t, Vector3(x0, 0.6, road_z), Vector3.RIGHT)
		var car := game.player
		var cs: Vector4 = car.spec.col
		var seat_in := absf(car.seat_pos.x) < cs.x * 0.5 and absf(car.seat_pos.z) < cs.z * 0.5
		var ok := car.door != null and seat_in
		var drv := ""
		if car.see_through:
			ok = ok and is_instance_valid(car.driver)
			var head_top := car.seat_pos.y - 0.92 + 1.86 * car.driver.height
			var roof := car.roof_y
			ok = ok and head_top < roof - 0.03
			drv = "bas %.2f / tavan %.2f" % [head_top, roof]
		else:
			ok = ok and car.driver == null
			drv = "kapali kabin"
		if car.moto:  # kapısı ve tavanı yok: sürücü seleye oturur
			ok = car.door == null and seat_in and is_instance_valid(car.driver)
			drv = "motosiklet"
		_check(ok, "%s: kapi, koltuk ve surucu (%s, %d parca)" % [car.type_name(), drv, _meshes(car)])

	# --- inme animasyonu (sedan)
	await _start("sedan", Vector3(x0, 0.6, road_z), Vector3.RIGHT)
	var car := game.player
	game._exit_car()
	var w := game.walker
	_check(is_instance_valid(w) and w.in_car_anim() and car.driver == null, "inerken animasyon basladi, koltuktaki model kalkti")
	_check(w.global_position.distance_to(car.seat_global()) < 0.3 and w.seat_k > 0.9, "karakter koltukta oturur halde basliyor")
	await _wait(0.4)
	_check(car.door_amount() > 0.5, "kapi acildi (%.2f)" % car.door_amount())
	if shot_mode:
		await _close_cam(car, Vector3(-4.2, 1.6, -2.5))
		await _shot("iniyor")
	await _wait(0.65)
	var local := car.global_transform.affine_inverse() * w.global_position
	_check(not w.in_car_anim() and w.seat_k == 0.0 and w.collision_layer == 4, "inme bitti, karakter ayakta ve carpisma acik")
	_check(local.x < -1.4 and local.x > -2.4, "karakter surucu kapisinin yaninda (x=%.2f)" % local.x)
	await _wait(1.2)
	_check(car.door_amount() == 0.0, "kapi kendiliginden kapandi")
	if shot_mode:
		game.camera._cam.make_current()

	# --- binme animasyonu
	w.global_position = car.global_transform * Vector3(-2.8, -0.8, 1.2)
	await _wait(0.3)
	_check(game._try_enter(), "binme basladi")
	_check(w.in_car_anim() and game.player == null, "binerken animasyon suruyor")
	await _wait(0.35)
	_check(car.door_amount() > 0.4, "binerken kapi acik")
	if shot_mode:
		await _close_cam(car, Vector3(-4.2, 1.6, -2.5))
		await _shot("biniyor")
	await _wait(0.9)
	_check(game.player == car and not is_instance_valid(game.walker) and is_instance_valid(car.driver), "bindi; direksiyonda oyuncu modeli")
	await _wait(1.0)
	_check(car.door_amount() == 0.0, "binince kapi kapandi")
	if shot_mode:
		game.camera._cam.make_current()

	# --- hızlı giderken inince animasyon yok
	car.linear_velocity = -car.global_basis.z * 12.0
	await get_tree().physics_frame
	game._exit_car()
	_check(is_instance_valid(game.walker) and not game.walker.in_car_anim(), "hizliyken animasyonsuz inis")

	# --- sürücülü trafik aracını çalmak
	await _start("sedan", Vector3(x0, 0.6, road_z), Vector3.RIGHT)
	var info := {"pos": Vector3(x0 + 30.0, 0.0, road_z), "dir": Vector3.RIGHT, "from": Vector2i(6, 7), "to": Vector2i(7, 7)}
	var tc := game._spawn_ai_car(info, false)
	for k in 12:  # camı saydam bir tür gelsin (minibüs/kamyonda sürücü görünmez)
		if tc.see_through:
			break
		tc.free()
		tc = game._spawn_ai_car(info, false)
	game.traffic.cars.append(tc)
	await _wait(0.5)
	_check(is_instance_valid(tc.driver), "trafik aracinda surucu var")
	game._exit_car(true)
	tc.linear_velocity = Vector3.ZERO
	game.walker.global_position = tc.global_transform * Vector3(-3.0, -0.8, 1.0)
	await _wait(0.2)
	var before := game.peds.peds.size()
	var near := game._nearest_enterable()
	if near == tc:
		_check(game._try_enter(), "surucu olan araci calma basladi")
		_check(tc.driver == null and game.peds.peds.size() > before, "surucu kacti, koltuk bosaldi")
		await _wait(1.3)
		_check(game.player == tc and is_instance_valid(tc.driver), "calinan araca bindi")
	else:
		_check(false, "calinacak arac en yakinda")

	# --- polis aracında iki memur; inince koltuklar boşalır, binince dolar
	var pinfo := {"pos": Vector3(x0 - 40.0, 0.0, road_z), "dir": Vector3.RIGHT, "from": Vector2i(5, 7), "to": Vector2i(6, 7)}
	var pc := game._spawn_ai_car(pinfo, true)
	await _wait(0.3)
	_check(is_instance_valid(pc.driver) and is_instance_valid(pc.rider), "polis aracinda iki memur oturuyor")
	var pai := pc.ai as PoliceAI
	pai.spawn_officer = game.wanted.spawn_officer
	pai._dismount()
	_check(pc.driver == null and pc.rider == null and pai.officers.size() == 2, "memurlar inince koltuklar bos")
	await _wait(1.5)  # kovalamaca yok: memurlar geri biner
	_check(pai.crew == 2 and is_instance_valid(pc.driver) and is_instance_valid(pc.rider), "memurlar geri binince koltuklar dolu")
	pc.queue_free()

	# --- araç binerken patlarsa binme yarıda kalır
	await _start("hatch", Vector3(x0, 0.6, road_z), Vector3.RIGHT)
	car = game.player
	game._exit_car()
	await _wait(1.2)
	w = game.walker
	w.global_position = car.global_transform * Vector3(-3.0, -0.8, 0.5)
	await _wait(0.2)
	game._try_enter()
	await _wait(0.2)
	car.take_damage(1000.0)
	await _wait(0.2)
	_check(is_instance_valid(game.walker) and not game.walker.in_car_anim() and game.player == null and game.walker.collision_layer == 4, "arac patlayinca binme iptal, karakter disarida (%s)" % _enter_state())

	# --- kamyon: yüksek kabinden iniş
	await _start("truck", Vector3(x0, 0.9, road_z), Vector3.RIGHT)
	car = game.player
	game._exit_car()
	await _wait(1.6)
	w = game.walker
	local = car.global_transform.affine_inverse() * w.global_position
	_check(not w.in_car_anim() and local.x < -1.6 and absf(local.z - car.seat_pos.z) < 1.0, "kamyondan inis kapinin yaninda (x=%.2f z=%.2f; %s)" % [local.x, local.z, _enter_state()])
	var floor_ok := w.is_on_floor() or w.global_position.y < car.global_position.y - 0.4
	_check(floor_ok, "kamyondan inen karakter yere indi")

	if shot_mode:
		await _gallery(road_z)

	print("[kapi] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


var _cam: Camera3D


func _close_cam(car: Vehicle, offset: Vector3) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 55.0
		game.add_child(_cam)
	_cam.global_position = car.global_transform * offset
	_cam.look_at(car.global_transform * Vector3(-0.6, 0.2, 0.3))
	_cam.make_current()
	await get_tree().process_frame


## Yakın çekimler: araç dizisi (sürücüleriyle), yayalar.
func _gallery(road_z: float) -> void:
	_clear_traffic()
	var x0 := 300.0
	var cars: Array[Vehicle] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var specs := [["sport", Color(0.95, 0.8, 0.1)], ["hatch", Color(0.2, 0.55, 0.85)], ["sedan", Color(0.85, 0.12, 0.1)], ["taxi", Vehicle.TAXI_YELLOW],
		["police", Color(0.07, 0.09, 0.2)], ["pickup", Color(0.15, 0.4, 0.25)], ["van", Color(0.95, 0.95, 0.95)], ["truck", Color(0.12, 0.3, 0.6)]]
	for k in specs.size():
		var v := Vehicle.new()
		var t: String = specs[k][0]
		v.configure("sedan" if t == "police" else t)
		v.is_police = t == "police"
		v.body_color = specs[k][1]
		v.controls_enabled = false
		var len_h := float(v.spec.len) * 0.5
		v.transform = Transform3D(Basis.looking_at(Vector3(0, 0, 1), Vector3.UP), Vector3(x0 + k * 3.9, 1.0 + (0.3 if t == "truck" else 0.0), road_z - 3.4 - 4.5 + len_h))
		game.add_child(v)
		if t == "police":
			v.seat_officers(2)
		else:
			v.set_driver(null, rng)
		cars.append(v)
	game.current_target().global_position = Vector3(x0 - 60.0, 1.0, road_z)
	await _wait(2.0)
	var cam := Camera3D.new()
	game.add_child(cam)
	cam.fov = 60.0
	cam.global_position = Vector3(x0 + 13.6, 5.5, road_z + 6.0)
	cam.look_at(Vector3(x0 + 13.6, 0.8, road_z - 4.0))
	cam.make_current()
	await _wait(0.3)
	await _shot("dizi")
	cam.fov = 45.0
	cam.global_position = Vector3(x0 - 4.0, 2.2, road_z + 1.5)
	cam.look_at(Vector3(x0 + 4.0, 0.6, road_z - 5.0))
	await _wait(0.3)
	await _shot("onden")
	cam.global_position = Vector3(x0 + 18.0, 1.9, road_z - 0.5)
	cam.look_at(Vector3(x0 + 14.0, 0.9, road_z - 6.0))
	await _wait(0.3)
	await _shot("polis_taksi")
	# yayalar yakından
	var peds: Array[Pedestrian] = []
	for k in 6:
		var p: Pedestrian = game.peds.make_passenger(Vector3(x0 + 4.0 + k * 1.1, 0.2, road_z + 9.0))
		p.hail_face = Vector3(0, 0, 1)
		p.hailing = k == 2
		peds.append(p)
	await _wait(0.8)
	cam.fov = 40.0
	cam.global_position = Vector3(x0 + 6.8, 1.6, road_z + 14.0)
	cam.look_at(Vector3(x0 + 6.8, 1.0, road_z + 9.0))
	await _wait(0.3)
	await _shot("yayalar")
	for p in peds:
		p.queue_free()
	game.camera._cam.make_current()
	cam.queue_free()
	for v in cars:
		v.queue_free()


## Hata olursa nedeni günlükten okunsun: karakterin durumu ve yakındaki araçlar.
func _enter_state() -> String:
	var w := game.walker
	var out := "arac %s" % game.player
	if is_instance_valid(w):
		out += ", animasyon %s, katman %d, can %.0f" % [w.in_car_anim(), w.collision_layer, w.health]
	for n in get_tree().root.find_children("*", "RigidBody3D", true, false):
		var v := n as Vehicle
		if v and is_instance_valid(w) and v.global_position.distance_to(w.global_position) < 14.0:
			out += ", %s %.1f m" % [v.name, v.global_position.distance_to(w.global_position)]
	return out
