class_name Ambience
extends Node
## Şehir ortam sesi: uzak trafik uğultusu (gündüz daha yüksek), gece cırcır böcekleri,
## gündüz oyuncunun çevresinde rastgele ötüşen kuşlar. Limanda kuşların yerine martılar
## (gece de) ve ara sıra uzaktan gemi düdüğü.

var target: Node3D
var loops := {}  # ad -> döngü (web'de ses bankasından gelir)
var city: City
var _ship_t := 20.0
var _city: AudioStreamPlayer
var _crickets: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _bird_t := 3.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 5150
	if WebPort.bank() != null:
		loops = WebPort.bank().ambient
	else:
		loops["sehir"] = _make_city()
		loops["cirtlak"] = _make_crickets()
		loops["yagmur"] = _make_rain()
	_city = _loop_player(loops["sehir"])
	_crickets = _loop_player(loops["cirtlak"])
	_rain = _loop_player(loops["yagmur"])


## Yağmur: geniş bantlı hışırtı ve rastgele damla tıkırtıları.
func _make_rain() -> AudioStreamWAV:
	var r := _rng
	var b := Synth.noise(r, 6.0, 0.3)
	Synth.highpass(b, 500.0)
	Synth.lowpass(b, 7000.0)
	var low := Synth.noise(r, 6.0, 0.95)
	Synth.lowpass(low, 400.0)
	for i in b.size():
		b[i] = b[i] * 0.55 + low[i] * 0.6
	for k in 900:
		var at := r.randi() % b.size()
		var drop := Synth.sine(r.randf_range(2500.0, 6000.0), 0.012, 120.0, -0.4)
		Synth.mix(b, drop, at, r.randf_range(0.1, 0.35))
	Synth.normalize(b, 0.7)
	return Synth.to_wav(Synth.make_loopable(b, 0.4), true)


func _loop_player(w: AudioStreamWAV) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Ambient"
	p.stream = w
	p.volume_db = -60.0
	add_child(p)
	p.play()
	return p


func _make_city() -> AudioStreamWAV:
	var r := _rng
	var b := Synth.noise(r, 10.5, 0.985)          # alçak uğultu
	Synth.highpass(b, 30.0)
	var hiss := Synth.noise(r, 10.5, 0.6)          # uzak lastik hışırtısı
	Synth.lowpass(hiss, 1200.0)
	# uzaktan geçen araçlar: hışırtıda yavaş kabarmalar
	var n := hiss.size()
	for i in n:
		var t := float(i) / Synth.SR
		var swell := 0.35 + 0.65 * pow(0.5 + 0.5 * sin(TAU * t / 3.5 + sin(TAU * t / 9.0) * 2.0), 3.0)
		b[i] = b[i] * 1.2 + hiss[i] * swell * 0.5
	Synth.normalize(b, 0.7)
	return Synth.to_wav(Synth.make_loopable(b, 0.5), true)


func _make_crickets() -> AudioStreamWAV:
	var r := _rng
	var b := Synth.make(6.0)
	for c in 5:
		var f := r.randf_range(4200.0, 5200.0)
		var period := r.randf_range(0.35, 0.6)
		var amp := r.randf_range(0.4, 1.0)
		var pulse := Synth.sine(f, 0.018, 60.0)
		var t := r.randf() * period
		while t < 6.0:
			for k in 3:
				Synth.mix(b, pulse, int((t + k * 0.03) * Synth.SR), amp)
			t += period * r.randf_range(0.9, 1.1)
	Synth.normalize(b, 0.5)
	return Synth.to_wav(b, true)


func _process(delta: float) -> void:
	var night := DayNightCycle.night
	_city.volume_db = linear_to_db(0.55 + 0.45 * (1.0 - night)) - 4.0
	var rain := Weather.rain
	_crickets.volume_db = linear_to_db(maxf(night * (1.0 - rain), 0.0001)) - 10.0
	_rain.volume_db = linear_to_db(maxf(rain, 0.0001)) - 2.0
	_city.volume_db -= rain * 4.0
	if not is_instance_valid(target):
		return
	var port := city != null and city.district_at(target.global_position) == City.LIMAN
	var tx := target.global_position.x
	var sea_d := minf(absf(City.SEA_X - tx), absf(City.COAST_X - tx)) if city else 9999.0
	if port or sea_d < 160.0:
		_ship_t -= delta
		if _ship_t <= 0.0:
			_ship_t = _rng.randf_range(35.0, 70.0)
			Sfx.play("ship_horn", Vector3(City.SEA_X + 180.0 if tx < City.MID_SEA else City.COAST_X - 180.0, 8.0, target.global_position.z + _rng.randf_range(-200.0, 200.0)), 6.0, _rng.randf_range(0.95, 1.05), 120.0)
	if (port or night < 0.35) and rain < 0.2:
		_bird_t -= delta
		if _bird_t <= 0.0:
			_bird_t = _rng.randf_range(2.0, 5.0) if port else _rng.randf_range(2.5, 7.0)
			var a := _rng.randf() * TAU
			var pos := target.global_position + Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(10.0, 28.0) + Vector3.UP * (12.0 if port else 6.0)
			if port:
				Sfx.play("gull", pos, -3.0, _rng.randf_range(0.9, 1.12), 14.0)
			else:
				Sfx.play("bird", pos, -4.0, _rng.randf_range(0.9, 1.15), 10.0)
