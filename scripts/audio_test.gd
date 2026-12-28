extends Node
## Otomatik ses testi (-- --audio-test): radyo parçalarının üretim süresi ve seviyeleri,
## efekt kütüphanesi, istasyon değiştirme, araçtan inince radyonun susması, kovalamaca müziği,
## ayak sesleri ve ortam sesi. Kayda dokunmaz.

var game: Game
var _max_dt := 0.0
var _measure := true
var _fails := 0


func _ready() -> void:
	_run()


func _process(delta: float) -> void:
	if _measure:
		_max_dt = maxf(_max_dt, delta)


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _run() -> void:
	var r := game.radio
	var t0 := Time.get_ticks_msec()
	while r.ready_count() < 5 and Time.get_ticks_msec() - t0 < 90000:
		await _wait(0.25)
	_measure = false
	print("[atest] radyo hazir: %d/5 parca, %.1f sn, uretim sirasinda en uzun kare %.0f ms" % [r.ready_count(), (Time.get_ticks_msec() - t0) / 1000.0, _max_dt * 1000.0])
	for fn: String in r.render_ms.keys():
		var st: Vector2 = r.stats[fn]
		print("[atest]   %-10s uretim=%5d ms  tepe=%.2f rms=%.3f" % [fn, r.render_ms[fn], st.x, st.y])
	for i in Radio.STATIONS.size():
		var s: AudioStreamWAV = r.streams[i]
		print("[atest]   istasyon %d '%s' uzunluk=%.1f sn dongu=%s" % [i, Radio.STATIONS[i].name, s.get_length(), s.loop_mode == AudioStreamWAV.LOOP_FORWARD])

	var lib := game.sfx.lib
	var names := lib.keys()
	names.sort()
	print("[atest] efekt sayisi=%d: %s" % [names.size(), ", ".join(names)])
	for n: String in names:
		if n != "horn":
			Sfx.play(n, game.player.global_position + Vector3(3, 1, 0))
	await _wait(0.2)

	r.set_station(2)
	await _wait(0.6)
	print("[atest] istasyon 2: calan=%d caliyor=%s" % [r._playing, r._radio.playing])
	r.step_station(1)
	await _wait(0.4)
	print("[atest] sonraki istasyon: secili=%d calan=%d" % [r.station, r._playing])
	r.step_station(1)
	await _wait(0.6)
	print("[atest] kapali: secili=%d caliyor=%s" % [r.station, r._radio.playing])
	r.set_station(0)
	await _wait(0.6)

	game._exit_car()
	await _wait(1.0)
	print("[atest] aractan inince radyo caliyor=%s" % r._radio.playing)
	game.walker.auto_input = Vector2(0, -1)
	var steps0 := int(game.sfx.counts.get("step", 0))
	await _wait(1.5)
	game.walker.auto_input = Vector2.ZERO
	print("[atest] ayak sesi: %d adim" % (int(game.sfx.counts.get("step", 0)) - steps0))

	game.wanted.add_heat(1.0, "")
	await _wait(2.5)
	print("[atest] kovalamaca muzigi: caliyor=%s kazanc=%.2f yildiz_sesi=%d" % [r._chase.playing, r._chase_gain, int(game.sfx.counts.get("star_up", 0))])
	game.wanted.clear("")
	await _wait(0.5)

	var doors := int(game.sfx.counts.get("door", 0))
	var car: Vehicle = game.abandoned.back()
	game.walker.global_position = car.global_position + car.global_transform.basis.x * 2.2 - Vector3.UP * 0.8
	await _wait(0.2)
	game._try_enter()
	await _wait(0.5)
	print("[atest] araca binince istasyon=%d caliyor=%s kapı_sesi=%d" % [r.station, r._radio.playing, int(game.sfx.counts.get("door", 0)) - doors])
	var before := float(Settings.inst.get_value("music"))
	r.adjust_volume(-0.3)
	print("[atest] muzik sesi %.2f -> %.2f bus_db=%.1f" % [before, float(Settings.inst.get_value("music")), AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))])
	Settings.inst.set_value("music", before)
	# motor sesi silinince ses iş parçacığı son parçayı karıştırmayı sürdürür; akışı o bitene dek yaşamalı
	var engine := CarAudio.new()
	game.add_child(engine)
	var playback := engine.get_stream_playback()
	var gen: WeakRef = weakref(engine.stream)
	engine.free()
	if gen.get_ref() == null:
		_fails += 1
	print("[atest] %s motor sesinin akisi calan sesle birlikte yasiyor" % ("OK  " if gen.get_ref() != null else "HATA"))
	playback = null
	print("[atest] ortam: sehir=%s circir=%s" % [game.ambience._city.playing, game.ambience._crickets.playing])
	get_tree().quit(1 if _fails > 0 else 0)
