extends Node
## İnsan modellerinin önizlemesi (oyunu açmadan):
##   godot --path . res://tools/insan_onizleme.tscn -- KLASOR [dizi|yuz|tasarim|bas|yurume|kosma|silah|hareket ...]
## Her sahneyi KLASOR/insan_<ad>.png olarak kaydeder ve kapanır.

var _cam: Camera3D
var _root: Node3D
var _out := "."


func _ready() -> void:
	_go.call_deferred()


func _person(id: String, pos: Vector3, yaw: float, sd: int) -> HumanModel:
	var m := HumanModel.new()
	var r := RandomNumberGenerator.new()
	r.seed = sd
	m.randomize_look(r)
	m.build = 1.0
	m.height = 1.0
	m.kenney_id = id
	if id == ModelSet.PLAYER:
		m.hair_color = Color(0.1, 0.07, 0.05)
		m.skin_color = Color(0.8, 0.6, 0.45)
		m.shoe_color = Color(0.15, 0.1, 0.07)
		m.pants_color = Color(0.16, 0.22, 0.38)
		m.shirt_color = Color(0.85, 0.15, 0.12)
	elif id == ModelSet.OFFICER:
		m.shirt_color = Color(0.12, 0.17, 0.38)
		m.pants_color = Color(0.07, 0.08, 0.13)
	m.build_model()
	m.position = pos
	m.rotation.y = yaw
	_root.add_child(m)
	return m


func _gun(m: HumanModel, kind: int) -> void:
	var gn := GunModel.make(kind)
	m.hand_r.add_child(gn)
	m.gun = gn
	m.hold = 2 if gn.two_handed else 1


func _snap(nm: String, from: Vector3, at: Vector3, fov: float) -> void:
	_cam.fov = fov
	_cam.look_at_from_position(from, at)
	for k in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join("insan_%s.png" % nm))
	for c in _root.get_children():
		c.queue_free()
	await get_tree().process_frame


func _portraits(n: int, nm: String, fov := 17.0) -> void:
	var sheet := Image.create(1600, 960, false, Image.FORMAT_RGB8)
	for k in n:
		var at := Vector3((k % 5 - 2) * 30.0, 1.56 if fov > 10.0 else 1.6, k / 5 * 30.0)
		_cam.fov = fov
		_cam.look_at_from_position(at + Vector3(0, 0.06, 2.4), at)
		for f in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img = img.get_region(Rect2i(200, 0, 1200, 900))
		img.resize(427, 320, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(53, 0, 320, 320), Vector2i(k % 5 * 320, k / 5 * 320))
	sheet.save_png(_out.path_join("insan_%s.png" % nm))
	for c in _root.get_children():
		c.queue_free()
	await get_tree().process_frame


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	var want := args.slice(1)
	get_window().size = Vector2i(1600, 900)
	_root = Node3D.new()
	add_child(_root)
	_cam = Camera3D.new()
	add_child(_cam)
	_cam.make_current()
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)
	var we := WorldEnvironment.new()
	var en := Environment.new()
	en.background_mode = Environment.BG_COLOR
	en.background_color = Color(0.55, 0.62, 0.7)
	en.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	en.ambient_light_color = Color(0.6, 0.67, 0.8)
	en.ambient_light_energy = 0.7
	en.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = en
	add_child(we)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300, 300)
	pm.material = HumanModel.mat(Color(0.42, 0.43, 0.45))
	fl.mesh = pm
	add_child(fl)
	var ids: Array = [ModelSet.PLAYER, ModelSet.OFFICER] + ModelSet.peds()
	var on := func(s: String) -> bool: return want.is_empty() or want.has(s)
	if on.call("dizi"):
		for k in ids.size():
			_person(ids[k], Vector3((k % 9 - 4.0) * 0.85, 0, 0.0 if k < 9 else -1.8 * (k / 9)), PI - (k % 9 - 4.0) * 0.06, k + 3)
		await _snap("dizi", Vector3(0, 3.0, 8.0), Vector3(0, 0.6, -1.0), 38.0)
		for k in ids.size():
			_person(ids[k], Vector3((k % 9 - 4.0) * 0.85, 0, 0.0 if k < 9 else -1.8 * (k / 9)), 0.5, k + 3)
		await _snap("arka", Vector3(0, 3.0, 8.0), Vector3(0, 0.6, -1.0), 38.0)
	if on.call("yuz"):
		for k in ids.size():  # baş ve omuzlar: her kişi kendi karesinde
			_person(ids[k], Vector3((k % 5 - 2) * 30.0, 0, k / 5 * 30.0), PI + 0.45, k + 3)
		await _portraits(mini(ids.size(), 15), "yuz")
	if on.call("tasarim"):  # hazır karakterler ve rastgele tasarımlar
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for k in 15:
			var m := HumanModel.new()
			PlayerLook.apply(PlayerLook.preset(k) if k < PlayerLook.PRESETS.size() else PlayerLook.random(rng), m)
			m.build_model()
			m.position = Vector3((k % 5 - 2) * 30.0, 0, k / 5 * 30.0)
			m.rotation.y = PI + 0.45
			_root.add_child(m)
		await _portraits(15, "tasarim")
	if on.call("bas"):  # uzun saçlı baş, çepeçevre
		for k in 15:
			var m := HumanModel.new()
			var lk := PlayerLook.preset(3)
			lk.gozluk = k % 3
			lk.sac = [6, 5, 9][k / 5]
			PlayerLook.apply(lk, m)
			m.build_model()
			m.position = Vector3((k % 5 - 2) * 30.0, 0, k / 5 * 30.0)
			m.rotation.y = PI + k % 5 * 0.7
			_root.add_child(m)
		await _portraits(15, "bas", 9.0)
	for run: Array in [["yurume", 1.6], ["kosma", 6.5]]:
		if on.call(run[0]):
			for k in 8:
				var m := _person(ModelSet.PLAYER if k < 8 else ids[k], Vector3((k - 3.5) * 1.05, 0, 0), PI * 0.5 + 0.25, 3)
				m.walk_pose(TAU * k / 8.0, run[1])
				m._pose_rig(0.0)
				m.set_process(false)
			await _snap(run[0], Vector3(0, 1.2, 8.5), Vector3(0, 0.85, 0), 30.0)
	if on.call("silah"):
		for k in 6:
			for row in 2:
				var m := _person([ModelSet.PLAYER, ModelSet.OFFICER][row], Vector3((k - 2.5) * 1.35, 0, -2.0 * row), PI * (0.5 if row == 0 else 0.85), 3)
				_gun(m, k / 2)
				m.walk_pose(0.0, 0.0, k % 2 == 1)
				m._pose_rig(0.0)
				m.set_process(false)
		await _snap("silah", Vector3(0, 2.0, 7.5), Vector3(0, 0.9, -0.6), 34.0)
	if on.call("hareket"):
		var em := ["sit", "yes", "no", "give", "play", "pick", "kick", "drive", "ride", "zombi"]
		for k in em.size():
			var m := _person(ids[(k * 3 + 2) % ids.size()], Vector3((k % 5 - 2) * 1.5, 0, -2.4 * (k / 5)), PI * 0.72, k + 9)
			m._clock = 0.3
			if em[k] == "drive" or em[k] == "ride":
				m.ride = em[k] == "ride"
				m.seat_pose(1.0)
			elif em[k] == "zombi":
				m.hold = 2
				m.walk_pose(0.8, 1.2, true)
			else:
				m.emote = em[k]
				if em[k] == "sit":
					m.position.y = -0.42
			m._pose_rig(0.0)
			m.set_process(false)
		await _snap("hareket", Vector3(0, 2.2, 7.5), Vector3(0, 0.75, -0.9), 38.0)
	get_tree().quit()
