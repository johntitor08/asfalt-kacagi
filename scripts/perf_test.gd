extends Node
## --perf-test: oyunun hızını ölçer (pencere gerekir; dikey eşleme ve kare sınırı kapatılır). Altı sahnede
## ortalama kare süresi, %99'luk kare, betik/fizik/çizim süreleri ve çizim çağrıları yazılır.
## --perf-ayrinti eklenirse her alt sistem sırayla durdurulup betik süresine katkısı da ölçülür.

const SECS := 6.0

var game: Game
var detail := false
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
	await _scene("Merkez", Vector2i(7, 7), Vector2i(8, 7))
	if detail:
		await _systems()
	await _scene("Eski Carsi", Vector2i(2, 2), Vector2i(3, 2))
	await _scene("Yesiltepe", Vector2i(4, 12), Vector2i(5, 12))
	await _scene("Liman", Vector2i(16, 5), Vector2i(16, 6))
	await _scene("Mercan", Vector2i(31, 6), Vector2i(32, 6))
	await _scene("Karcam", Vector2i(47, 6), Vector2i(48, 6))
	print("[perf] dugum %d, bellek %.0f MB, ekran karti bellegi %.0f MB" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	get_tree().quit()


func _scene(n: String, a: Vector2i, b: Vector2i) -> void:
	_car(a, b)
	await _wait(4.0)
	var r := await _measure(SECS)
	print("[perf] %-12s %8.2f %8.2f %8.2f %8.2f %8.2f %8.2f %8d %7d %9d" % [n, r.frame, r.p99, r.script, r.phys, r.rcpu, r.gpu, r.calls, r.objs, r.prims])


func _measure(secs: float) -> Dictionary:
	var frames: Array[float] = []
	var s := {"script": 0.0, "phys": 0.0, "rcpu": 0.0, "gpu": 0.0, "calls": 0.0, "objs": 0.0, "prims": 0.0}
	var t0 := Time.get_ticks_usec()
	var last := t0
	while last - t0 < secs * 1e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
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
	frames.sort()
	s["p99"] = frames[int(frames.size() * 0.99)]
	return s


## Alt sistemleri tek tek durdurup kare ve fizik süresindeki farkı yazar.
func _systems() -> void:
	game.player.freeze = true
	var rows: Array = []
	for n in game.get_children():
		if n == self or n is Vehicle or n is City or not n.can_process():
			continue
		var base := await _measure(0.7)
		var m := n.process_mode
		n.process_mode = Node.PROCESS_MODE_DISABLED
		await _wait(0.1)
		var off := await _measure(0.7)
		n.process_mode = m
		var nm := String(n.name)
		if n.get_script() != null:
			nm = (n.get_script() as Script).resource_path.get_file()
		rows.append([base.frame - off.frame, base.phys - off.phys, nm])
	rows.sort_custom(func(x: Array, y: Array) -> bool: return absf(x[0]) + absf(x[1]) > absf(y[0]) + absf(y[1]))
	for r: Array in rows.slice(0, 16):
		print("[perf]   %-24s kare %+.2f ms   fizik adimi %+.2f ms" % [r[2], r[0], r[1]])
