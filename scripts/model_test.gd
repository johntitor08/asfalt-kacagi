extends Node
## --model-test: hazır model paketi (Kenney). Her araç türünün gövdesi, tekerlekleri, yere oturması,
## boya rengi, boyahanede renk değişimi, yanma; insanların model çeşitliliği, oyuncu ve polis modeli,
## animasyonlar (durma, yürüme, koşma, sürme), silah doğrultma, araçtan inme ve binme.
## --model-shot: ayrıca araç dizisi, polis ve taksi, yayalar, nişan alan oyuncu ve gece görüntüleri.

var game: Game
var shot_mode := false
var _fails := 0
var _cam: Camera3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[model] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://model_shot_%s.png" % name))
	print("[model] goruntu: %s" % name)


func _clear_traffic() -> void:
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.traffic.cars.clear()


func _view(pos: Vector3, at: Vector3, fov := 50.0) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		game.add_child(_cam)
	_cam.fov = fov
	_cam.global_position = pos
	_cam.look_at(at)
	_cam.make_current()
	await _wait(0.3)


func _spawn(t: String, col: Color, xf: Transform3D) -> Vehicle:
	var v := Vehicle.new()
	v.configure("sedan" if t == "police" else t)
	v.is_police = t == "police"
	if t != "taxi":
		v.body_color = col
	v.controls_enabled = false
	v.transform = xf
	game.add_child(v)
	return v


func _run() -> void:
	game.instant_doors = false
	if shot_mode:
		game.menu.set_process_unhandled_input(false)  # pencereye ulaşan gerçek tuşlar menü açmasın
	game.daynight.hours = 11.0
	_check(ModelSet.kenney, "hazir model paketi acik")
	_check(bool(Settings.DEFAULTS["ready_models"]), "ayarlarda varsayilan: hazir modeller")
	await _wait(0.5)
	_clear_traffic()
	var road_z := City.BLOCK * 7.0 + City.LANE
	var x0 := City.BLOCK * 6.3

	# --- araçlar
	var kinds := ["sedan", "hatch", "sport", "taxi", "police", "pickup", "van", "truck"]
	var cars: Array[Vehicle] = []
	for k in kinds.size():
		var t: String = kinds[k]
		var len_h := float(Vehicle.TYPES["sedan" if t == "police" else t].len) * 0.5
		var xf := Transform3D(Basis.looking_at(Vector3(0, 0, 1), Vector3.UP), Vector3(x0 + k * 3.9, 1.2, road_z - 3.4 - 4.5 + len_h))
		cars.append(_spawn(t, Color(0.15, 0.45, 0.9), xf))
	game.current_target().global_position = Vector3(x0 - 60.0, 1.0, road_z)
	await _wait(2.5)
	for v in cars:
		var nm := ("POLIS " if v.is_police else "") + v.type_name()
		var root := v.get_node_or_null("Govde")
		var wheels_ok := true
		var ground_err := 0.0
		for w in v._wheels:
			var spin := w.get_child(0)  # dönen parça; tekerlek modeli onun içinde
			var km := spin.get_child(0) as MeshInstance3D
			wheels_ok = wheels_ok and km != null and w.get_child_count() == 1 and spin.get_child_count() == 1 and absf(w.position.x) < float(v.spec.wid) * 0.5
			var ab := km.global_transform * km.get_aabb()
			ground_err = maxf(ground_err, absf(ab.position.y - 0.0))
		var top := v.global_position.y + v.roof_y + 0.1
		_check(root != null and root.find_children("*", "MeshInstance3D", true, false).size() >= 1 and v.door == null and not v.see_through,
			"%s: hazir govde kuruldu (%s)" % [nm, ModelSet.car_file(v)])
		_check(wheels_ok and v._wheels.size() == v.wheel_pos.size(), "%s: %d tekerlek modelin kendi tekerlegi, govdenin icinde" % [nm, v._wheels.size()])
		_check(ground_err < 0.12, "%s: tekerlekler yere basiyor (en fazla %.2f m sapma)" % [nm, ground_err])
		_check(top > 1.2 and top < 3.6, "%s: govde yuksekligi makul (%.2f m)" % [nm, top])
	var sedan := cars[0]
	var mat := (sedan._paint[0] as MeshInstance3D).material_override as ShaderMaterial
	var hue := float(mat.get_shader_parameter("paint_hue"))
	var truck := cars[7]
	var th := float(((truck._paint[0] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("paint_hue"))
	var blender := true
	for f in ModelSet.CAR_FILES.values() + [ModelSet.POLICE_CAR]:
		blender = blender and ModelSet.car_path(f).begins_with(ModelSet.BLENDER_CAR_DIR)
	if ModelSet.car_path("sedan").begins_with(ModelSet.BLENDER_CAR_DIR):
		_check(blender, "butun araclar Blender modelinden yuklendi")
		_check(absf(hue - 0.605) < 0.02 and absf(th - 0.605) < 0.02,
			"sedan ve kamyonda boya Blender paletinin boya tonunda bulundu (%.3f, %.3f)" % [hue, th])
	else:
		_check(hue < 0.08 or hue > 0.95, "sedanin boya tonu kirmizi-turuncu bulundu (%.3f)" % hue)
		_check(th > 0.3 and th < 0.5, "kamyonun kasasi yesil tonda bulundu (%.3f)" % th)
	var pc: Vector3 = ((sedan._paint[0] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("paint_to")
	_check(pc.distance_to(Vector3(0.15, 0.45, 0.9)) < 0.01, "arac kendi rengine boyandi")
	_check(float(((cars[4]._paint[0] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("recolor")) == 0.0
		and float(((cars[3]._paint[0] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("recolor")) == 0.0, "polis ve taksi kendi renginde kaliyor")
	sedan.repair_and_paint(Color(0.9, 0.85, 0.1))
	pc = ((sedan._paint[0] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("paint_to")
	_check(pc.distance_to(Vector3(0.9, 0.85, 0.1)) < 0.01, "boyahane rengi hazir modele de uygulaniyor")
	_check(is_instance_valid(cars[4]._light_red) and cars[4]._light_red != null, "polis aracinin yanip sonen lambalari var")
	if shot_mode:
		sedan.repair_and_paint(Color(0.85, 0.12, 0.1))
		await _view(Vector3(x0 + 13.6, 5.5, road_z + 6.0), Vector3(x0 + 13.6, 0.8, road_z - 4.0), 60.0)
		await _shot("dizi")
		await _view(Vector3(x0 - 4.0, 2.2, road_z + 1.5), Vector3(x0 + 4.0, 0.6, road_z - 5.0), 45.0)
		await _shot("onden")
		await _view(Vector3(x0 + 18.0, 1.9, road_z - 0.5), Vector3(x0 + 14.0, 0.9, road_z - 6.0), 45.0)
		await _shot("polis_taksi")
		await _view(Vector3(x0 + 30.0, 3.0, road_z - 12.0), Vector3(x0 + 25.0, 0.8, road_z - 5.0), 45.0)
		await _shot("arkadan")
		cars[4].siren_on = true
		game.daynight.hours = 22.0
		await _wait(1.0)
		await _view(Vector3(x0 + 13.6, 5.5, road_z + 6.0), Vector3(x0 + 13.6, 0.8, road_z - 4.0), 60.0)
		await _shot("gece")
		game.daynight.hours = 11.0
		cars[4].siren_on = false
	var burn := cars[2]
	burn.take_damage(500.0)
	_check(float(((burn._paint[0] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("burnt")) > 0.5, "patlayan arac karariyor")

	# --- insanlar
	await _wait(2.5)
	var ids := {}
	var all_kenney := true
	for p in game.peds.peds:
		if is_instance_valid(p):
			ids[p._visual.kenney_id] = true
			all_kenney = all_kenney and p._visual.is_rigged()
	_check(all_kenney, "yayalar kendi modellerimizle cizildi")
	_check(ids.size() >= 4 and not ids.has(ModelSet.PLAYER) and not ids.has(ModelSet.OFFICER),
		"yayalar farkli modellerde (%d yaya, %d model)" % [game.peds.peds.size(), ids.size()])
	var po: Node = load("res://scripts/police_officer.gd").new()
	var lk := HumanModel.new()
	po._customize_look(lk)
	var r := RandomNumberGenerator.new()
	var lk2 := HumanModel.officer(r)
	_check(lk.kenney_id == ModelSet.OFFICER and lk2.kenney_id == ModelSet.OFFICER, "polis memurlari polis modeliyle")
	po.free()
	lk.free()
	lk2.free()

	# oyuncu: araçtan inme, animasyonlar, nişan
	game.apply_state({"aracta": true, "arac_tur": "sedan", "arac_konum": Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), Vector3(x0 - 30.0, 0.8, road_z))})
	await _wait(0.8)
	var car := game.player
	_check(car.door == null and car.get_node_or_null("Govde") != null, "oyuncunun araci hazir modelle")
	game._exit_car()
	var w := game.walker
	_check(is_instance_valid(w) and w.in_car_anim(), "hazir modelde de inme animasyonu oynuyor")
	_check(w._visual.kenney_id == PlayerLook.model_id(OnFoot.look), "oyuncu tasarladigi modelle")
	await _wait(0.1)
	_check(w._visual.current_anim() == "drive", "inerken once oturur pozda (%s)" % w._visual.current_anim())
	await _wait(1.2)
	var local := car.global_transform.affine_inverse() * w.global_position
	_check(not w.in_car_anim() and local.x < -1.0 and local.x > -2.4, "karakter aracin solunda indi (x=%.2f)" % local.x)
	await _wait(0.3)
	_check(w._visual.current_anim() == "idle", "dururken bekleme animasyonu (%s)" % w._visual.current_anim())
	var solo := HumanModel.new()
	solo.kenney_id = ModelSet.PEDS[0]
	solo.build_model()
	solo.position = w.global_position + Vector3(0, 0, 3.0)
	game.add_child(solo)
	solo.walk_pose(0.0, 2.0)
	await _wait(0.1)
	_check(solo.current_anim() == "walk", "yururken yurume animasyonu")
	solo.walk_pose(0.0, 7.0)
	await _wait(0.1)
	_check(solo.current_anim() == "sprint", "kosarken kosma animasyonu")
	solo.seat_pose(1.0)
	await _wait(0.1)
	_check(solo.current_anim() == "drive", "oturunca surme animasyonu")
	solo.queue_free()
	var hm: HumanModel = w._visual
	var sk := hm._skel
	var arm := sk.find_bone("kol_sag")
	var base := sk.get_bone_pose_rotation(arm)
	game.arsenal.current = 0
	game.arsenal.force_aim = true
	await _wait(0.4)
	var arm_rot := sk.get_bone_pose_rotation(arm)
	var gun := w._gun
	var fwd := w.facing()
	var rel := gun.global_position - w.global_position
	_check(arm_rot.angle_to(base) > 1.0, "nisan alinca sag kol ileri uzaniyor (%.2f rad)" % arm_rot.angle_to(base))
	_check(rel.y > 0.9 and rel.y < 1.75 and rel.dot(fwd) > 0.15, "silah elde ve onde (yukseklik %.2f, ileri %.2f)" % [rel.y, rel.dot(fwd)])
	if shot_mode:
		w.global_position = car.global_transform * Vector3(-7.0, -0.8, 0.0)  # arabadan uzakta, açık yerde
		await _wait(0.3)
		fwd = w.facing()
		var p0 := w.global_position
		await _view(p0 + fwd * 0.6 + fwd.cross(Vector3.UP) * 2.8 + Vector3.UP * 1.1, p0 + fwd * 0.4 + Vector3.UP * 0.8, 50.0)
		await _shot("nisan")
	game.arsenal.force_aim = false
	await _wait(0.2)
	var back := sk.get_bone_pose_rotation(arm).angle_to(base)
	_check(back < 0.5, "nisan birakilinca kol iner (%.2f rad)" % back)

	# binme
	w.global_position = car.global_transform * Vector3(-2.6, -0.8, 0.8)
	await _wait(0.3)
	_check(game._try_enter(), "binme basladi")
	_check(w.in_car_anim(), "hazir modelde de binme animasyonu oynuyor")
	await _wait(1.3)
	_check(game.player == car and not is_instance_valid(game.walker), "araca bindi")

	if shot_mode:
		var peds: Array[Pedestrian] = []
		for k in 7:
			var p: Pedestrian = game.peds.make_passenger(Vector3(x0 + 4.0 + k * 1.2, 0.2, road_z + 9.0))
			p.hail_face = Vector3(0, 0, -1)
			p.hailing = k == 2
			peds.append(p)
		await _wait(0.8)
		await _view(Vector3(x0 + 7.6, 1.6, road_z + 3.0), Vector3(x0 + 7.6, 1.0, road_z + 9.0), 40.0)
		await _shot("yayalar")
		for p in peds:
			p.queue_free()

	for v in cars:
		if is_instance_valid(v):
			v.queue_free()
	game.camera._cam.make_current()
	print("[model] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)
