extends Node
## --map-test: mahalle dağılımı, simge noktalar, GPS rotası, güvenli nokta (eski kayıtlar), yaya yoğunluğu,
## yeni dükkânlar, hedef noktası, büyük harita (aç/kapa, tıkla), varış, mahalle adı.
## --map-shot: ayrıca her mahalleden ve haritadan ekran görüntüsü + FPS / çizim çağrısı ölçümü (pencereli).

var game: Game
var shot_mode := false
var _fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[harita] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://map_shot_%s.png" % name))
	print("[harita] goruntu: %s" % name)


func _on_road(p: Vector3, extra := 0.0) -> bool:
	var hw := City.ROAD_W * 0.5 + 0.6 + extra
	var rx := roundf(p.x / City.BLOCK) * City.BLOCK
	var rz := roundf(p.z / City.BLOCK) * City.BLOCK
	return absf(p.x - rx) <= hw or absf(p.z - rz) <= hw


func _blocked(p: Vector3) -> bool:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = p + Vector3.UP * 1.0
	q.collision_mask = 1
	return not get_viewport().world_3d.direct_space_state.intersect_point(q, 1).is_empty()


func _blocker(p: Vector3) -> String:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = p + Vector3.UP * 1.0
	q.collision_mask = 1
	var hits := get_viewport().world_3d.direct_space_state.intersect_point(q, 4)
	var out := []
	for h: Dictionary in hits:
		var col: Object = h.collider
		var sh: Node = col.shape_owner_get_owner(col.shape_find_owner(h.shape)) if col is CollisionObject3D else null
		out.append("%s/%s" % [col.name if col is Node else col, (sh as Node3D).transform if sh is Node3D else ""])
	return ", ".join(out)


func _place_car(pos: Vector3, dir: Vector3) -> void:
	var car := game.player
	car.global_transform = Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), pos + Vector3.UP * 0.9)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.reset_physics_interpolation()


func _run() -> void:
	await _wait(1.0)
	var city := game.city
	var s := city.extent()

	# --- mahalleler
	var counts := [0, 0, 0, 0, 0]
	for i in City.GRID:
		for j in City.GRID:
			counts[City.district_of_block(Vector2i(i, j))] += 1
	print("[harita] blok sayilari (merkez, carsi, liman, sanayi, yesiltepe): ", counts)
	_check(counts.min() >= 10, "her mahallede en az 10 blok")
	_check(City.district_of_block(City.TOWER_BLOCK) == City.MERKEZ and City.district_of_block(City.CLOCK_BLOCK) == City.CARSI \
		and City.district_of_block(City.POND_BLOCK) == City.BAHCE and City.district_of_block(Vector2i(15, 4)) == City.LIMAN \
		and City.district_of_block(Vector2i(13, 13)) == City.SANAYI, "simge bloklar dogru mahallede")
	var names := []
	for lm in city.landmarks:
		names.append(lm[1])
	print("[harita] simge noktalar: ", names)
	_check(names.has("Kule") and names.has("Meydan") and names.has("Saat Kulesi") and names.has("Gölet") and names.has("Deniz Feneri"), "5 simge nokta var")
	_check(city.map_rects.size() > 1000 and city.chimneys.size() >= 3, "haritada %d bina/nesne, %d baca" % [city.map_rects.size(), city.chimneys.size()])
	# Blender bina modelleri: hepsi yükleniyor, duvar/çatı boyanabilir, camlar gece ışığı malzemesinde
	_check(city._kit_on, "Blender bina modelleri kullaniliyor")
	var kit_ok := true
	var kit_names: Array = BuildingKit.HOUSES + BuildingKit.ROWS + BuildingKit.ROOF_PROPS + BuildingKit.FACTORIES + BuildingKit.YARD_PROPS \
		+ ["ofis_giris", "depo_kepenk", "fab_baca", "fab_tank", "fab_kapi", "liman_ambar", "konteyner", "liman_vinc", "liman_fener", "liman_gemi", "kule_tepe", "meydan_havuz", "carsi_tezgah", "saat_kulesi", "bahce_giris", "bank", "golet", "kameriye"] + BuildingKit.FENCES \
		+ BuildingKit.STREET_PROPS + BuildingKit.SIGNS
	for st: String in BuildingKit.OFFICE_STYLES:
		for w in [20, 40]:
			for part in ["lobi", "kat", "tepe"]:
				kit_names.append("of%s_%s_%d" % [st, part, w])
	for nm: String in kit_names:
		var ps := BuildingKit.parts(nm)
		var glass := false
		var tint := false
		for pt: Dictionary in ps:
			var mesh: Mesh = pt.mesh
			for k in mesh.get_surface_count():
				var m := mesh.surface_get_material(k)
				glass = glass or m is ShaderMaterial
				tint = tint or (m is StandardMaterial3D and (m as StandardMaterial3D).vertex_color_use_as_albedo)
		var sz := BuildingKit.size(nm)
		var needs := BuildingKit.HOUSES.has(nm) or BuildingKit.ROWS.has(nm) or BuildingKit.FACTORIES.has(nm) or nm == "liman_ambar" or (nm.begins_with("of") and nm.contains("_kat_"))
		var ok := not ps.is_empty() and sz.x > 0.05 and sz.y > 0.05 and (not needs or (glass and tint))
		if not ok:
			print("[harita] bina modeli sorunlu: ", nm)
		kit_ok = kit_ok and ok
	_check(kit_ok, "%d bina modeli yuklendi; ev, carsi, ofis, fabrika ve ambar binalarinda boyanan duvar ve gece yanan cam var" % kit_names.size())
	var lit := true
	for nm: String in ["lamba_modern", "lamba_klasik", "tabela_kulup", "kaset"]:
		var has := false
		for pt: Dictionary in BuildingKit.parts(nm):
			var mesh: Mesh = pt.mesh
			for k in mesh.get_surface_count():
				has = has or mesh.surface_get_material(k) == BuildingKit.light_material()
		lit = lit and has
	_check(lit and city.lamp_mat == BuildingKit.light_material(), "lambalarin, neon tabelanin ve kasetin isigi gece parlayan malzemede")
	_check(city.lamp_positions.size() == City.GRID * City.GRID * 4, "%d sokak lambasi" % city.lamp_positions.size())
	var trees_ok: bool = city._trees_on
	if not BuildingKit.trees_available():  # ağaç modelleri depoda yok (lisans): kodla çizilen ağaçlar
		print("[harita] hazir agac modelleri yok, kodla cizilen agaclar kullaniliyor")
		trees_ok = not city._trees_on
	for i in (BuildingKit.TREE_COUNT if BuildingKit.trees_available() else 0):
		var tp := BuildingKit.tree_parts(i)
		var ab := AABB()
		for pt: Dictionary in tp:
			ab = ab.merge((pt.xf as Transform3D) * (pt.mesh as Mesh).get_aabb())
		trees_ok = trees_ok and not tp.is_empty() and absf(ab.position.y) < 0.05 and absf(ab.end.y - BuildingKit.TREE_HEIGHT) < 0.1 \
			and absf(ab.get_center().x) < 1.5 and absf(ab.get_center().z) < 1.5
	_check(trees_ok, "agaclar dogru: %s" % ("%d hazir model (dibi zeminde, 8 m boyunda)" % BuildingKit.TREE_COUNT if BuildingKit.trees_available() else "kodla cizilen"))
	_check(city.ped_weight(Vector2i(1, 1)) > city.ped_weight(Vector2i(13, 13)), "carsi sanayiden kalabalik")
	_check(game.economy.shops.size() == 8 and game.arsenal.shops.size() == 3, "8 boya-tamir, 3 silahci")

	# --- GPS rotası: ara noktalar yolda, yalnızca dik dönüşler, gereksiz uzun değil
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bad := 0
	var worst := 0.0
	for k in 300:
		var a := Vector3(rng.randf() * s, 0, rng.randf() * s)
		var b := Vector3(rng.randf() * s, 0, rng.randf() * s)
		var r := city.gps_route(a, b)
		var ok := r.size() >= 2 and r[0] == a and r[r.size() - 1].distance_to(b) < 1.0
		var ln := 0.0
		for q in range(1, r.size()):
			ln += r[q - 1].distance_to(r[q])
		for q in range(1, r.size() - 1):
			if not _on_road(r[q]):
				ok = false
		for q in range(2, r.size() - 1):
			var dd := r[q] - r[q - 1]
			if absf(dd.x) > 0.01 and absf(dd.z) > 0.01:
				ok = false
		var ideal := absf(a.x - b.x) + absf(a.z - b.z)
		worst = maxf(worst, ln - ideal)
		if ln > ideal + City.BLOCK * 2.2:
			ok = false
		if not ok:
			bad += 1
			if bad <= 3:
				print("[harita]   kotu rota: ", a, " -> ", b, " ", r)
	_check(bad == 0, "300 rastgele GPS rotasi gecerli (en fazla sapma %.0f m)" % worst)

	# --- güvenli nokta: yol/kaldırım, engelsiz
	var bad_car := 0
	var bad_walk := 0
	for k in 300:
		var p := Vector3(rng.randf() * s, City.CURB_H, rng.randf() * s)
		var q := city.safe_point(p)
		if not _on_road(q):
			bad_car += 1
		var w := city.safe_point(p, true)
		if not _on_road(w, City.SIDEWALK) or _blocked(w):
			bad_walk += 1
			print("[harita]   yaya noktasi sorunlu: ", w, " yolda=", _on_road(w, City.SIDEWALK), " engel=", _blocker(w), " mahalle=", city.district_name(city.district_at(w)))
	_check(bad_car == 0 and bad_walk == 0, "300 rastgele noktada guvenli nokta yol/kaldirimda (arac %d, yaya %d hata)" % [bad_car, bad_walk])

	# --- eski kayıt: bina içine düşen yaya kaldırıma taşınır
	var inside := Vector3.ZERO
	for e in city.map_rects:
		var r: Rect2 = e[0]
		if r.size.x > 14.0 and r.size.y > 14.0 and city.district_at(Vector3(r.get_center().x, 0, r.get_center().y)) == City.MERKEZ:
			inside = Vector3(r.get_center().x, 0.2, r.get_center().y)
			break
	_check(_blocked(inside), "secilen nokta gercekten bina icinde")
	game.apply_state({"aracta": false, "yaya_konum": inside})
	await _wait(0.6)
	_check(is_instance_valid(game.walker) and not _blocked(game.walker.global_position) and game.walker.global_position.distance_to(inside) < 60.0,
		"bina icine kaydedilmis yaya kaldirima tasindi (%.0f m)" % (game.walker.global_position.distance_to(inside) if is_instance_valid(game.walker) else -1.0))
	game.apply_state({})
	await _wait(0.5)

	# --- hedef noktası ve rota
	game.set_waypoint(Vector2(1000.0, 600.0))
	await _wait(0.5)
	_check(game.has_waypoint and game.hud.route.size() >= 3 and game.hud.route_color == HUD.WAYPOINT_COL, "hedef noktasi rotasi (%d nokta)" % game.hud.route.size())
	var has_blip := false
	for b in game.hud.blips:
		if b[1] == HUD.WAYPOINT_COL:
			has_blip = true
	_check(has_blip, "hedef noktasi mini haritada")

	# --- büyük harita
	var ev := InputEventAction.new()
	ev.action = "map"
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(0.4)
	var m := game.map
	_check(m.visible and get_tree().paused and not game.hud.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "M haritayi acti, oyun durdu")
	await _shot("harita")
	var target := Vector2(300.0, 900.0)
	var sp := m.view.to_screen(target)
	for pressed in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = pressed
		mb.position = sp
		m.view._gui_input(mb)
	_check(game.has_waypoint and Vector2(game.waypoint.x, game.waypoint.z).distance_to(target) < 2.0, "haritaya tiklayinca hedef noktasi tasindi")
	var z0 := m.view.zoom
	var wh := InputEventMouseButton.new()
	wh.button_index = MOUSE_BUTTON_WHEEL_UP
	wh.pressed = true
	wh.position = m.view.size * 0.5
	m.view._gui_input(wh)
	_check(m.view.zoom > z0, "tekerlek yakinlastirdi")
	var rc := InputEventMouseButton.new()
	rc.button_index = MOUSE_BUTTON_RIGHT
	rc.pressed = true
	m.view._gui_input(rc)
	_check(not game.has_waypoint, "sag tik hedef noktasini kaldirdi")
	m.view._gui_input(InputEventMouseButton.new())
	game.set_waypoint(Vector2(City.BLOCK * 9.0 + 3.0, City.BLOCK * 8.5))
	Input.parse_input_event(ev)
	await _wait(0.3)
	_check(not m.visible and not get_tree().paused and game.hud.visible and game.game_state == "play", "M haritayi kapatti, oyun devam")

	# --- pause menüsünden harita
	game.menu.show_pause()
	await _wait(0.1)
	var hb: Button = null
	for c in game.menu._box.get_children():
		if c is Button and (c as Button).text == "Harita":
			hb = c
	_check(hb != null, "duraklatma menusunde Harita dugmesi")
	if hb:
		hb.pressed.emit()
		await _wait(0.2)
		_check(m.visible and not game.menu.visible and get_tree().paused, "menuden harita acildi")
		m.close()
		await _wait(0.2)

	# --- varış
	_place_car(Vector3(City.BLOCK * 9.0 - City.LANE, 0, City.BLOCK * 8.5 - 8.0), Vector3(0, 0, 1))
	await _wait(1.5)
	_check(not game.has_waypoint, "hedef noktasina varinca kalkti")

	# --- mahalle adı
	_place_car(Vector3(City.BLOCK * 14.0 + City.LANE, 0, City.BLOCK * 5.5), Vector3(0, 0, -1))
	await _wait(0.6)
	_check(game.hud.district == City.LIMAN and game.hud._dist_lbl.text == "LİMAN" and game.hud._dist_lbl.modulate.a > 0.1, "limana girince 'LİMAN' yazdi")
	_check(game.hud._map.district_text == "Liman", "mini haritada mahalle adi")

	if shot_mode:
		await _scenes()

	print("[harita] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _heading_err(dir: Vector3) -> float:
	var f := -game.player.global_transform.basis.z
	return rad_to_deg(Vector2(f.x, f.z).angle_to(Vector2(dir.x, dir.z)))


func _scenes() -> void:
	game.daynight.hours = 10.5
	var B := City.BLOCK
	var specs := [
		["merkez", Vector3(B * 7.0 - City.LANE, 0, B * 10.3), Vector3(0, 0, -1), 0.02],
		["carsi", Vector3(B * 0.0 + 30.0, 0, B * 2.0 + City.LANE), Vector3(1, 0, 0.35), -0.12],
		["liman", Vector3(B * 13.6, 0, B * 4.0 + City.LANE), Vector3(1, 0, 0.12), 0.05],
		["sanayi", Vector3(B * 12.0 - City.LANE, 0, B * 15.6), Vector3(0.2, 0, -1), -0.1],
		["yesiltepe", Vector3(B * 2.0, 0, B * 13.0 + City.LANE), Vector3(1, 0, 0.3), -0.2],
	]
	for sp in specs:
		_place_car(sp[1], sp[2])
		game.camera.yaw = atan2(-sp[2].x, -sp[2].z)
		var y0 := _heading_err(sp[2])
		await _wait(0.5)
		var y1 := _heading_err(sp[2])
		_place_car(sp[1], sp[2])
		await _wait(2.0)
		print("[harita]   %s yon sapmasi: hemen %.0f, 0.5 sn %.0f, sonra %.0f derece" % [sp[0], y0, y1, _heading_err(sp[2])])
		game.camera._pitch = sp[3]
		var fps := 0.0
		var n := 0
		var dc := 0
		for k in 30:
			await get_tree().process_frame
			game.camera._pitch = sp[3]
			fps += Performance.get_monitor(Performance.TIME_FPS)
			dc = maxi(dc, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			n += 1
		print("[harita] %s: fps=%.0f cizim=%d" % [sp[0], fps / n, dc])
		await _shot(sp[0])
	# sanayi bloklarına ve limana yukarıdan bakış
	var top := Camera3D.new()
	game.add_child(top)
	var found := 0
	for j in range(City.GRID - 1, -1, -1):
		for i in range(City.GRID - 1, -1, -1):
			var bc := Vector3((i + 0.5) * B, 0, (j + 0.5) * B)
			if found < 2 and game.city.district_name(game.city.district_at(bc)) == "Sanayi":
				top.look_at_from_position(bc + Vector3(38, 62, 52), bc, Vector3.UP)
				top.current = true
				await _wait(0.4)
				await _shot("sanayi_ust_%d" % found)
				found += 1
	# liman: vinçli rıhtım bloğu, gemi ve deniz feneri
	var cb := Vector3((City.GRID - 0.5) * B, 0, (City.CRANE_ROWS[1] + 0.5) * B)
	top.look_at_from_position(cb + Vector3(-70, 55, 75), cb + Vector3(10, 10, 0), Vector3.UP)
	await _wait(0.4)
	await _shot("liman_ust")
	var sh := Vector3(City.SEA_X + 13.0, 0, 4.6 * B)
	top.look_at_from_position(sh + Vector3(-55, 40, 85), sh + Vector3(0, 6, 15), Vector3.UP)
	await _wait(0.4)
	await _shot("gemi")
	var lh := Vector3(City.SEA_X + 95.0, 0, -45.0)
	top.look_at_from_position(lh + Vector3(-30, 18, 32), lh + Vector3(0, 15, 0), Vector3.UP)
	await _wait(0.4)
	await _shot("fener")
	# yeşiltepe: bahçeli evler ve gölet
	var yb := Vector3(2.5 * B, 0, 13.5 * B)
	top.look_at_from_position(yb + Vector3(-30, 26, 38), yb, Vector3.UP)
	await _wait(0.4)
	await _shot("yesiltepe_ust")
	var pd := Vector3((City.POND_BLOCK.x + 0.5) * B, 0, (City.POND_BLOCK.y + 0.5) * B)
	top.look_at_from_position(pd + Vector3(-20, 22, 34), pd + Vector3(6, 0, 4), Vector3.UP)
	await _wait(0.4)
	await _shot("golet")
	# eski çarşı: saat kulesi meydanı
	var ck := Vector3((City.CLOCK_BLOCK.x + 0.5) * B + 5.0, 0, (City.CLOCK_BLOCK.y + 0.5) * B + 5.0)
	top.look_at_from_position(ck + Vector3(24, 14, 22), ck + Vector3(0, 12, 0), Vector3.UP)
	await _wait(0.4)
	await _shot("saat_kulesi")
	# merkez: meydan havuzu ve kule tepesi
	var pz := Vector3((City.PLAZA_BLOCK.x + 0.5) * B, 0, (City.PLAZA_BLOCK.y + 0.5) * B)
	top.look_at_from_position(pz + Vector3(-22, 12, 26), pz + Vector3(0, 2, 0), Vector3.UP)
	await _wait(0.4)
	await _shot("meydan")
	var tw := Vector3((City.TOWER_BLOCK.x + 0.5) * B, 0, (City.TOWER_BLOCK.y + 0.5) * B)
	top.look_at_from_position(tw + Vector3(-60, 150, 70), tw + Vector3(0, 140, 0), Vector3.UP)
	await _wait(0.4)
	await _shot("kule")
	top.queue_free()
	game.camera._cam.current = true
	game.daynight.hours = 21.5
	_place_car(specs[0][1], specs[0][2])
	await _wait(2.5)
	game.camera._pitch = -0.02
	await get_tree().process_frame
	await _shot("merkez_gece")
	# çarşıda gece: klasik fenerli lambalar
	var cg := Vector3(1.0 * B, 0, 3.0 * B)
	var night_cam := Camera3D.new()
	add_child(night_cam)
	night_cam.look_at_from_position(cg + Vector3(4, 3.2, 3), cg + Vector3(40, 2.0, -2), Vector3.UP)
	night_cam.current = true
	await _wait(0.6)
	await _shot("carsi_gece")
	# rıhtım kenarı yakından
	var qp := Vector3(City.SEA_X, 0, 3.2 * B)
	night_cam.look_at_from_position(qp + Vector3(-6, 4, -14), qp + Vector3(0, 0.5, 6), Vector3.UP)
	game.daynight.hours = 12.0
	await _wait(0.6)
	await _shot("rihtim")
	game.camera._cam.current = true
	night_cam.queue_free()
	game.daynight.hours = 21.5
	game.set_waypoint(Vector2(B * 2.5, B * 2.5))
	await _wait(0.6)
	await _shot("rota")
