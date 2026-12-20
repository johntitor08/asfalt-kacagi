extends Node
## --perf-test: oyunun hızını ölçer (pencere gerekir; dikey eşleme ve kare sınırı kapatılır). Sekiz sahnede (ikisi helikopterden)
## ortalama kare süresi, %99'luk kare, betik/fizik/çizim süreleri ve çizim çağrıları yazılır.
## --perf-ayrinti ve Godot'ya -d eklenirse her sahnede en çok süre alan işlevler de yazılır.

const SECS := 6.0

var game: Game
var detail := false
var visual := false
var _vp: RID


func _ready() -> void:
	_run.call_deferred()


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, true).timeout


func _car(a: Vector2i, b: Vector2i) -> void:
	var p := game.city.lane_point(a, b, 25.0)
	var dir := (game.city.node_pos(b) - game.city.node_pos(a)).normalized()
	game.apply_state({"aracta": true, "arac_tur": "sedan", "saat": 15.0, "arac_konum": Transform3D(Basis.looking_at(dir), p + Vector3.UP * 0.9)})


func _run() -> void:
	game.menu.set_process_unhandled_input(false)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	game.sea.enabled = true
	game.moto_park.enabled = true
	print("[perf] %-12s %8s %8s %8s %8s %8s %8s %8s %7s %9s" % ["sahne", "kare ms", "%99 ms", "betik", "fizik", "cizimCPU", "cizimGPU", "cagri", "nesne", "ucgen"])
	if visual:
		await _visual()
		get_tree().quit()
		return
	await _spawns()
	await _scene("Merkez", Vector2i(7, 7), Vector2i(8, 7))
	await _scene("Eski Carsi", Vector2i(2, 2), Vector2i(3, 2))
	await _scene("Yesiltepe", Vector2i(4, 12), Vector2i(5, 12))
	await _scene("Liman", Vector2i(16, 5), Vector2i(16, 6))
	await _scene("Mercan", Vector2i(31, 6), Vector2i(32, 6))
	await _scene("Karcam", Vector2i(47, 6), Vector2i(48, 6))
	await _sky_scene("Havadan", Vector3(1150, 90, 560), Vector3.LEFT)
	await _sky_scene("Tavandan", Vector3(1150, 165, 560), Vector3.LEFT)
	print("[perf] dugum %d, bellek %.0f MB, ekran karti bellegi %.0f MB" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	get_tree().quit()


func _scene(n: String, a: Vector2i, b: Vector2i) -> void:
	_car(a, b)
	await _wait(4.0)
	var r := await _measure(SECS)
	print("[perf] %-12s %8.2f %8.2f %8.2f %8.2f %8.2f %8.2f %8d %7d %9d" % [n, r.frame, r.p99, r.script, r.phys, r.rcpu, r.gpu, r.calls, r.objs, r.prims])
	if detail:
		await _profile()


## Helikopterle havada asılı: şehrin çoğu kadrajda.
func _sky_scene(n: String, at: Vector3, dir: Vector3) -> void:
	game.apply_state({"aracta": true, "arac_tur": "heli", "saat": 15.0, "arac_konum": game.air.spot_xf(0), "hava_isleri": {"lisans": true}})
	await _wait(3.0)
	game.player.place(Transform3D(Basis.looking_at(dir), at))
	await _wait(3.0)
	var r := await _measure(SECS)
	print("[perf] %-12s %8.2f %8.2f %8.2f %8.2f %8.2f %8.2f %8d %7d %9d" % [n, r.frame, r.p99, r.script, r.phys, r.rcpu, r.gpu, r.calls, r.objs, r.prims])


func _measure(secs: float) -> Dictionary:
	var frames: Array[float] = []
	var s := {"script": 0.0, "phys": 0.0, "rcpu": 0.0, "gpu": 0.0, "calls": 0.0, "objs": 0.0, "prims": 0.0}
	var long: Array[String] = []   # 8 ms'den uzun kareler; döngüde yazdırmak ölçümü bozar
	var t0 := Time.get_ticks_usec()
	var last := t0
	while last - t0 < secs * 1e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		if frames[-1] > 8.0:
			long.append("%.1f (kare %d)" % [frames[-1], frames.size()])
		s.script += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		s.phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		s.rcpu += RenderingServer.viewport_get_measured_render_time_cpu(_vp) + RenderingServer.get_frame_setup_time_cpu()
		s.gpu += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
		s.calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		s.objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		s.prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	for k: String in s:
		s[k] /= frames.size()
	s["frame"] = (last - t0) / 1000.0 / frames.size()
	if not long.is_empty():
		print("[perf]   %d uzun kare: %s" % [long.size(), ", ".join(long.slice(0, 8))])
	frames.sort()
	if DisplayServer.get_name() == "headless":
		print("[perf]   islemci: ort %.3f ms, medyan %.3f, %%95 %.3f, %%99 %.3f, en cok %.2f" % [s.frame, frames[frames.size() / 2], frames[int(frames.size() * 0.95)], frames[int(frames.size() * 0.99)], frames[-1]])
	s["p99"] = frames[int(frames.size() * 0.99)]
	return s


## Godot'nun betik profilcisi: en çok süre alan işlevler (oyun "-d" ile açılmalı).
func _profile() -> void:
	print("[perf] PROFIL ekleme")
	EngineDebugger.profiler_enable("scripts", true, [45])
	await _wait(6.0)
	EngineDebugger.profiler_enable("scripts", false)


## --perf-gorsel: oyun durdurulur, görüntü özellikleri tek tek kapatılıp ekran kartı süresi ölçülür;
## en çok üçgen çizen modeller de listelenir.
func _visual() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_car(Vector2i(7, 7), Vector2i(8, 7))
	await _wait(4.0)
	get_tree().paused = true
	var win := get_window()
	var sun := game._sun
	var env := game._env
	var ways: Array = [
		["tam", func(_on: bool) -> void: pass],
		["golge yok", func(on: bool) -> void: sun.shadow_enabled = on],
		["golge 2 parca", func(on: bool) -> void: sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if on else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS],
		["golge 110 m", func(on: bool) -> void: sun.directional_shadow_max_distance = 180.0 if on else 110.0],
		["msaa yok", func(on: bool) -> void: win.msaa_3d = Viewport.MSAA_4X if on else Viewport.MSAA_DISABLED],
		["msaa 2x", func(on: bool) -> void: win.msaa_3d = Viewport.MSAA_4X if on else Viewport.MSAA_2X],
		["ssao yok", func(on: bool) -> void: env.ssao_enabled = on],
		["glow yok", func(on: bool) -> void: env.glow_enabled = on],
		["olcek 0.75", func(on: bool) -> void: win.scaling_3d_scale = 1.0 if on else 0.75],
		["uzak 450 m", func(on: bool) -> void: get_viewport().get_camera_3d().far = 1500.0 if on else 450.0],
		["sehir yok", func(on: bool) -> void: game.city.visible = on],
		["insan yok", func(on: bool) -> void: _show("HumanModel", on)],
		["arac yok", func(on: bool) -> void: _show("Vehicle", on)],
	]
	var eye := get_viewport().get_camera_3d()
	for w: Array in ways:
		(w[1] as Callable).call(false)
		await _wait(0.3)
		var r := await _measure(1.2)
		(w[1] as Callable).call(true)
		eye.far = 1500.0
		print("[gorsel] %-14s kare %5.2f  gpu %5.2f  cpu %5.2f  cagri %5d  ucgen %8d" % [w[0], r.frame, r.gpu, r.rcpu, r.calls, r.prims])
	for l: int in [3, 2, 1, 0]:
		Quality.inst.level = l
		Quality.inst._apply()
		await _wait(0.5)
		var r := await _measure(1.2)
		print("[gorsel] kalite %-9s kare %5.2f  gpu %5.2f  cpu %5.2f  cagri %5d  ucgen %8d" % [Quality.NAMES[l], r.frame, r.gpu, r.rcpu, r.calls, r.prims])
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://perf_shot_%d.png" % l))
	# otomatik kademe: kare hızı 20'ye kilitlenince Yüksek'ten En düşük'e inmeli
	get_tree().paused = false
	Settings.inst.values["quality"] = Quality.AUTO
	Quality.inst.enabled = true
	Quality.inst.auto = false
	Quality.inst.refresh()
	Engine.max_fps = 20
	await _wait(18.0)
	Engine.max_fps = 0
	print("[gorsel] otomatik: 20 kare/sn'de 18 sn sonra %s" % Quality.label())
	_triangles()


func _show(cls: String, on: bool) -> void:
	for n: Node3D in game.find_children("*", "Node3D", true, false):
		if (cls == "HumanModel" and n is HumanModel) or (cls == "Vehicle" and n is Vehicle):
			n.visible = on


func _tris(m: Mesh) -> int:
	var t := 0
	for k in m.get_surface_count():
		var ar := m.surface_get_arrays(k)
		t += (ar[Mesh.ARRAY_INDEX].size() if ar[Mesh.ARRAY_INDEX] != null else ar[Mesh.ARRAY_VERTEX].size()) / 3
	return t


func _triangles() -> void:
	var by := {}
	var cam := get_viewport().get_camera_3d().global_position
	var skipped := 0
	for n: GeometryInstance3D in game.find_children("*", "GeometryInstance3D", true, false):
		var m: Mesh = null
		var cnt := 1
		if n is MultiMeshInstance3D:
			m = n.multimesh.mesh
			cnt = n.multimesh.instance_count
		elif n is MeshInstance3D:
			m = n.mesh
		if m == null or not n.is_visible_in_tree():
			continue
		var c := n.global_transform * n.get_aabb().get_center()
		var lim := n.visibility_range_end
		if lim > 0.0 and c.distance_to(cam) > lim:
			skipped += 1
			continue
		var key := "%s|%s" % [m.get_instance_id(), n.get_class()]
		if not by.has(key):
			by[key] = [0, 0, 0, _tris(m), n, 0.0]
		by[key][0] += cnt
		by[key][1] += 1
		by[key][2] += cnt * int(by[key][3])
		by[key][5] = maxf(by[key][5], lim)
	var rows: Array = by.values()
	rows.sort_custom(func(x: Array, y: Array) -> bool: return x[2] > y[2])
	var tot := 0
	for r: Array in rows:
		tot += r[2]
	print("[gorsel] menzildeki toplam ucgen %d, %d farkli model, %d dugum menzil disi" % [tot, rows.size(), skipped])
	for r: Array in rows.slice(0, 30):
		var n: GeometryInstance3D = r[4]
		var nm := String(n.get_parent().name) + "/" + String(n.name)
		var mm: Mesh = n.multimesh.mesh if n is MultiMeshInstance3D else (n as MeshInstance3D).mesh
		print("[gorsel] %8d ucgen = %6d x %5d  dugum %4d  menzil %4d  %s  %s %s" % [r[2], r[0], r[3], r[1], r[5], n.get_class(), nm, mm.resource_name if mm.resource_name != "" else mm.resource_path.get_file()])


## Araç ve yaya doğurma süresi (tek karede harcanır: uzun sürerse oyun takılır).
func _spawns() -> void:
	for kind: String in ["sedan", "van", "taxi", "truck", "moto", "motorboat"]:
		if not Vehicle.TYPES.has(kind):
			continue
		var parts := PackedStringArray()
		for k in 3:
			await get_tree().physics_frame
			var t0 := Time.get_ticks_usec()
			var v := Vehicle.new()
			v.configure(kind)
			var t1 := Time.get_ticks_usec()
			v.position = Vector3(500, 60, 500)
			game.add_child(v)
			var t2 := Time.get_ticks_usec()
			v.set_driver(null, RandomNumberGenerator.new())
			var t3 := Time.get_ticks_usec()
			parts.append("%.1f (kur %.1f, ekle %.1f, surucu %.1f)" % [(t3 - t0) / 1000.0, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0])
			v.queue_free()
		print("[perf] dogurma %-10s ms: %s" % [kind, "  ".join(parts)])
	var t := Time.get_ticks_usec()
	var p := game.peds.make_passenger(Vector3(500, 60, 500))
	print("[perf] dogurma yaya %.1f ms" % [(Time.get_ticks_usec() - t) / 1000.0])
	p.queue_free()
	for w: Array in [
			["bos kare", func() -> void: pass],
			["kucuk yazi", func() -> void: game.hud.show_message("Para nakil aracı yola çıktı: Merkez → Liman. Durdurursan içindeki para senin (haritada altın kare).")],
			["buyuk yazi", func() -> void: game.hud.flash_big("PARA NAKİL ARACI", Color.WHITE, 0.1)],
			["ses", func() -> void: Sfx.play("mission_start", Vector3.INF, -4.0)],
			["arac yazisi", func() -> void: game.cash_van._add_labels(game.player)],
			["print", func() -> void: print("[perf] deneme yazisi")],
			["nakil", func() -> void: game.cash_van.start()],
			["nakil 2", func() -> void: game.cash_van.reset(); game.cash_van.start()]]:
		var line := PackedStringArray()
		t = Time.get_ticks_usec()
		(w[1] as Callable).call()
		line.append("cagri %.1f" % [(Time.get_ticks_usec() - t) / 1000.0])
		for k in 3:
			t = Time.get_ticks_usec()
			await get_tree().process_frame
			line.append("%.1f" % [(Time.get_ticks_usec() - t) / 1000.0])
		print("[perf] %-12s ms: %s" % [w[0], "  ".join(line)])
