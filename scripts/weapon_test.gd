extends Node
## --weapon-test: eldeki silah. Silahsızken elde bir şey yok; seçilen silah (tabanca, hafif
## makineli, pompalı) dururken, yürürken, koşarken ve nişan alırken karakterin sağ elinde durur,
## silahlar birbirinden farklı görünür; araçtayken silah görünmez, inince geri gelir.
## --weapon-shot: ayrıca yakın çekim görüntüler (pencereli).

var game: Game
var shot_mode := false
var _fails := 0
var _cam: Camera3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[silah] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://weapon_shot_%s.png" % name))
	print("[silah] goruntu: %s" % name)


func _view(pos: Vector3, at: Vector3, fov := 40.0) -> void:
	if not shot_mode:
		return
	if _cam == null:
		_cam = Camera3D.new()
		game.add_child(_cam)
	_cam.fov = fov
	_cam.global_position = pos
	_cam.look_at(at)
	_cam.make_current()
	await _wait(0.3)


## Sağ elin avuç noktası (kol kemiğinin pozundan). Silahın kabzası buraya oturmalı.
func _hand_pos(w: OnFoot) -> Vector3:
	var hm: HumanModel = w._visual
	if hm.is_kenney():
		var sk := hm._skel
		return sk.global_transform * sk.get_bone_global_pose(hm._arm_bone) * hm.elbow_r.transform * hm.hand_r.position
	return hm.hand_r.global_position


func _run() -> void:
	game.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	game.peds.process_mode = Node.PROCESS_MODE_DISABLED
	game.wanted.process_mode = Node.PROCESS_MODE_DISABLED
	game.daynight.hours = 11.0
	await _wait(1.0)
	var road_z := City.BLOCK * 7.0 + City.LANE
	var x0 := 120.0
	game.apply_state({"aracta": true, "arac_tur": "sedan", "arac_konum": Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(x0, 0.6, road_z))})
	await _wait(0.8)
	var a := game.arsenal
	for k in 3:
		a.owned[k] = true
		a.mag[k] = int(Arsenal.W[k].mag)
	game._exit_car(true)
	await _wait(0.3)
	var w := game.walker
	w.global_position = Vector3(x0 + 4.0, 0.3, road_z - 6.0)
	await _wait(0.5)

	a.current = -1
	await _wait(0.2)
	_check(w._gun == null or not w._gun.visible, "silahsizken elde silah yok")

	var looks := {}
	for k in 3:
		a.current = k
		await _wait(0.4)
		var g: Node3D = w._gun
		var ok := g != null and g.visible
		var d := g.global_position.distance_to(_hand_pos(w)) if ok else 99.0
		print("[silah] %s: elden uzaklik %.2f m" % [Arsenal.W[k].title, d])
		_check(ok and d < 0.2, "%s dururken sag elde" % Arsenal.W[k].title)
		if ok:
			var aabb := _aabb(g)
			looks[k] = aabb.size
			print("[silah]   boyut %s" % aabb.size)
		var p0 := w.global_position
		var f := w.facing()
		var side := f.cross(Vector3.UP)
		await _view(p0 + side * 3.6 + f * 1.6 + Vector3.UP * 1.3, p0 + Vector3.UP * 0.8)
		await _shot("durus_%d" % k)
		await _view(p0 - f * 3.0 + side * 1.0 + Vector3.UP * 1.9, p0 + Vector3.UP * 0.8 + f * 0.5, 45.0)
		await _shot("arka_%d" % k)
	_check((w._gun as GunModel).from_file and ResourceLoader.exists(GunModel.MODEL_DIR + "pompali.glb"), "silahlar Blender modelinden (glb) yuklendi")
	_check(looks.size() == 3 and looks[0].length() < looks[1].length() and looks[1].length() < looks[2].length(),
		"tabanca < hafif makineli < pompali boyutta")

	# yürürken / koşarken / nişan alırken elde kalır
	a.current = 1
	var far := 0.0
	var el := 0.0
	while el < 1.5:
		Input.action_press("accelerate")
		if el > 0.8:
			Input.action_press("sprint")
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
		if w._gun.visible:
			far = maxf(far, w._gun.global_position.distance_to(_hand_pos(w)))
		if is_equal_approx(el, 0.5) or (el > 0.5 and el < 0.52):
			var p0 := w.global_position + w.velocity * 0.3  # kamera kurulurken yürümeye devam eder
			var side := w.facing().cross(Vector3.UP)
			await _view(p0 + side * 3.6 + w.facing() * 1.8 + Vector3.UP * 1.3, p0 + Vector3.UP * 0.8)
			await _shot("yuruyus")
			await _view(p0 - w.facing() * 3.2 + side * 1.2 + Vector3.UP * 2.0 + w.velocity * 0.3, p0 + Vector3.UP * 0.9 + w.velocity * 0.6, 50.0)
			await _shot("arkadan")
	Input.action_release("accelerate")
	Input.action_release("sprint")
	_check(far < 0.2, "yururken ve kosarken silah elde kaliyor (en uzak %.2f m)" % far)
	await _wait(0.6)
	a.current = 2
	a.force_aim = true
	await _wait(0.5)
	var f2 := w.facing()
	var rel: Vector3 = w._gun.global_position - w.global_position
	_check(rel.dot(f2) > 0.15 and w._gun.global_position.distance_to(_hand_pos(w)) < 0.2, "nisan alinca silah one dogrultuluyor")
	var p1 := w.global_position
	await _view(p1 + f2.cross(Vector3.UP) * 3.4 + f2 * 2.2 + Vector3.UP * 1.4, p1 + f2 * 0.3 + Vector3.UP * 0.9)
	await _shot("nisan")
	a.force_aim = false
	await _wait(0.3)
	await _barrel(w)

	# araçta silah görünmez, inince geri gelir
	var car := game.abandoned[0] if not game.abandoned.is_empty() else null
	if car:
		w.global_position = car.global_transform * Vector3(-2.6, -0.8, 0.8)
		await _wait(0.2)
		game._try_enter()
		await _wait(1.0)
		_check(game.player == car, "araca bindi")
		game._exit_car(true)
		await _wait(0.4)
		w = game.walker
		_check(is_instance_valid(w) and w._gun != null and w._gun.visible, "inince secili silah yine elde")

	print("[silah] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


## Mermi namlunun gösterdiği yöne gider: üç silah, yukarı / düz / aşağı bakan kamera, nişanda ve belden (ilk atış).
func _barrel(w: OnFoot) -> void:
	var a := game.arsenal
	w.global_position = Vector3(124.0, 0.3, City.BLOCK * 7.0)
	w.health = 1000.0
	for k in 3:
		a.current = k
		for hip in [false, true]:
			var worst := 0.0
			var txt := ""
			for pitch: float in [-0.3, -0.08, 0.25]:
				a.force_aim = not hip
				await _wait(0.9)  # belden atışta silah inmiş olsun
				game.camera.yaw = 1.2 + pitch
				for i in 25:
					game.camera._pitch = pitch
					game.camera._mouse_idle = 0.0
					await get_tree().physics_frame
				a.mag[k] = 5
				a.fire()
				worst = maxf(worst, rad_to_deg(a.last_off))
				txt += " %.1f" % rad_to_deg(a.last_off)
			_check(worst < 3.0, "%s %s: mermi namlunun yonunde (aci%s derece)" % [Arsenal.W[k].title, "belden" if hip else "nisanda", txt])
	a.force_aim = false
	a.current = 2
	await _wait(0.8)


func _aabb(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var stack: Array[Node] = [n]
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		stack.append_array(c.get_children())
		if c is MeshInstance3D and (c as MeshInstance3D).visible:
			var mi := c as MeshInstance3D
			var b := mi.global_transform * mi.get_aabb()
			if first:
				box = b
				first = false
			else:
				box = box.merge(b)
	return box
