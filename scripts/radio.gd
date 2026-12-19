class_name Radio
extends Node
## Araç radyosu ve kovalamaca müziği.
##  - Dört istasyon; parçalar açılışta arka planda bestelenir (oyun beklemez).
##  - Her araç kendi istasyonunu hatırlar; çalınan araç rastgele bir istasyonla açılır.
##  - İstasyonlar "yayında kalır": geri döndüğünde parça kaldığı yerden değil, o anki yerinden çalar.
##  - Aranırken yayaysan ya da radyo kapalıysa kovalamaca müziği girer.
##  - N / fare tekerleği: istasyon değiştir, - / +: müzik sesi.

const STATIONS := [
	{"name": "Asfalt FM 98.4", "genre": "synthwave", "fn": "synthwave"},
	{"name": "Gece Dalgası 91.2", "genre": "lo-fi", "fn": "lofi"},
	{"name": "Turbo 126", "genre": "tekno", "fn": "techno"},
	{"name": "Bozkır Radyo 103.5", "genre": "Anadolu ezgileri", "fn": "anatolian"},
]

var hud: HUD
var station := 0          # -1: kapalı
var in_car := false
var chase_on := false
var menu_music := false   # ana menüde Asfalt FM çalar
var home_music := false   # evde pikap çalarken Bozkır Radyo duyulur
var car: Vehicle
var streams: Array = [null, null, null, null]
var chase_stream: AudioStreamWAV
var render_ms := {}       # parça -> üretim süresi (ms)
var stats := {}           # parça -> Vector2(tepe, rms)

var _mutex := Mutex.new()
var _done := {}           # iş parçacığından gelen hazır akışlar
var _task := -1
var _cancel := false
var _radio: AudioStreamPlayer
var _chase: AudioStreamPlayer
var _radio_gain := 0.0
var _chase_gain := 0.0
var _playing := -2
var _air_time := 0.0


func _ready() -> void:
	_radio = AudioStreamPlayer.new()
	_radio.bus = "Music"
	add_child(_radio)
	_chase = AudioStreamPlayer.new()
	_chase.bus = "Music"
	add_child(_chase)


func _exit_tree() -> void:
	_cancel = true
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func ready_count() -> int:
	var n := 0
	for s in streams:
		if s != null:
			n += 1
	return n + (1 if chase_stream != null else 0)


# ---------------------------------------------------------------- arka planda besteleme

func _start_render() -> void:
	if WebPort.bank() != null:  # web: parçalar pakette hazır
		for fn: String in WebPort.bank().music.keys():
			_done[fn] = WebPort.bank().music[fn]
		_task = -2
		return
	var order: Array[String] = []
	if station >= 0:
		order.append(STATIONS[station].fn)
	if menu_music and not order.has("synthwave"):
		order.push_front("synthwave")
	order.append("chase")
	for st in STATIONS:
		if not order.has(st.fn):
			order.append(st.fn)
	_task = WorkerThreadPool.add_task(_render_all.bind(order), false, "radyo")


func _render_all(order: Array[String]) -> void:
	for fn in order:
		if _cancel:
			return
		var t0 := Time.get_ticks_msec()
		var b: PackedFloat32Array
		match fn:
			"synthwave": b = MusicGen.synthwave()
			"lofi": b = MusicGen.lofi()
			"techno": b = MusicGen.techno()
			"anatolian": b = MusicGen.anatolian()
			_: b = MusicGen.chase()
		var peak := 0.0
		var sq := 0.0
		for v in b:
			peak = maxf(peak, absf(v))
			sq += v * v
		var wav := Synth.to_wav(b, true)
		_mutex.lock()
		_done[fn] = wav
		render_ms[fn] = Time.get_ticks_msec() - t0
		stats[fn] = Vector2(peak, sqrt(sq / b.size()))
		_mutex.unlock()


func _collect() -> void:
	_mutex.lock()
	for fn: String in _done.keys():
		var wav: AudioStreamWAV = _done[fn]
		if fn == "chase":
			chase_stream = wav
		else:
			for i in STATIONS.size():
				if STATIONS[i].fn == fn:
					streams[i] = wav
	_done.clear()
	_mutex.unlock()
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -2


# ---------------------------------------------------------------- araç ve istasyon

func enter_car(c: Vehicle) -> void:
	car = c
	in_car = true
	if not c.has_meta("radio"):
		c.set_meta("radio", -1 if c.is_police else randi() % STATIONS.size())
	station = c.get_meta("radio")
	_show()


func leave_car() -> void:
	in_car = false
	car = null


func set_station(i: int) -> void:
	station = i
	if is_instance_valid(car):
		car.set_meta("radio", i)
	Sfx.play("radio_tune")
	_show()


func step_station(d: int) -> void:
	var i := station + d
	if i >= STATIONS.size():
		i = -1
	elif i < -1:
		i = STATIONS.size() - 1
	set_station(i)


func _show() -> void:
	if hud == null:
		return
	if station < 0:
		hud.show_radio("RADYO KAPALI")
	else:
		var st: Dictionary = STATIONS[station]
		var t := "RADYO: %s  ·  %s" % [st.name, st.genre]
		if streams[station] == null:
			t += "  (ayarlanıyor...)"
		hud.show_radio(t)


func adjust_volume(d: float) -> void:
	if Settings.inst == null:
		return
	var v := clampf(snappedf(float(Settings.inst.get_value("music")) + d, 0.05), 0.0, 1.0)
	Settings.inst.set_value("music", v)
	if hud:
		hud.show_radio("Müzik sesi: %%%d" % roundi(v * 100.0))


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if menu_music:
		return
	if in_car and event.is_action_pressed("radio_next"):
		step_station(1)
	elif in_car and event.is_action_pressed("radio_prev"):
		step_station(-1)
	elif event.is_action_pressed("music_down"):
		adjust_volume(-0.1)
	elif event.is_action_pressed("music_up"):
		adjust_volume(0.1)


# ---------------------------------------------------------------- çalma

func _process(delta: float) -> void:
	if _task == -1:
		_start_render()
	_collect()
	_air_time += delta

	var st := 0 if menu_music else (3 if home_music else station)
	var want_radio := (menu_music or in_car or home_music) and st >= 0 and streams[st] != null
	if want_radio and _playing != st:
		var was_silent := _playing < 0
		var s: AudioStreamWAV = streams[st]
		_radio.stream = s
		_radio.play(fmod(_air_time + st * 13.7, s.get_length()))
		_playing = st
		if not was_silent:
			_radio_gain = 1.0
		if hud and was_silent and not menu_music:
			_show()
	_radio_gain = move_toward(_radio_gain, 1.0 if want_radio else 0.0, delta * (2.5 if want_radio else 3.0))
	_radio.volume_db = linear_to_db(maxf(_radio_gain, 0.0001))
	if _radio_gain <= 0.0 and _radio.playing:
		_radio.stop()
		_playing = -2

	var want_chase := chase_on and not menu_music and (not in_car or station < 0) and chase_stream != null
	if want_chase and not _chase.playing:
		_chase.stream = chase_stream
		_chase.play()
	_chase_gain = move_toward(_chase_gain, 1.0 if want_chase else 0.0, delta * (0.8 if want_chase else 0.35))
	_chase.volume_db = linear_to_db(maxf(_chase_gain, 0.0001)) - 1.5
	if _chase_gain <= 0.0 and _chase.playing:
		_chase.stop()
