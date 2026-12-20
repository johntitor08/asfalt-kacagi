class_name CarAudio
extends AudioStreamPlayer
## Ses dosyası kullanmadan, kodla üretilen motor sesi + siren. Çarpışma sesi Sfx'ten çalınır.

var car: Vehicle
var siren_level := 0.0

var _pb: AudioStreamGeneratorPlayback
var _rate := 22050.0
var _phase := 0.0
var _phase2 := 0.0
var _lp := 0.0
var _freq := 40.0
var _load := 0.0
var _siren_phase := 0.0
var _siren_lfo := 0.0
var _gain := 1.0
var _siren: AudioStreamPlayer  # yalnızca web: hazır siren döngüsü


func _ready() -> void:
	if WebPort.bank() != null:  # tarayıcıda canlı üretim takılır: hazır döngülerin perdesi ve sesi değişir
		stream = WebPort.bank().engine["motor"]
		volume_linear = 0.0
		play()
		_siren = AudioStreamPlayer.new()
		_siren.stream = WebPort.bank().engine["siren"]
		_siren.volume_linear = 0.0
		add_child(_siren)
		return
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = _rate
	gen.buffer_length = 0.1
	stream = gen
	volume_db = -6.0
	play()
	_pb = get_stream_playback() as AudioStreamGeneratorPlayback
	# Motor, çalan sese üretecini canlı tutturmuyor: düğüm silinince (oyun kapanırken) ses iş parçacığı
	# silinmiş üreteci okuyup oyunu çökertebiliyordu. Üreteç artık çalan sesle birlikte yaşar.
	_pb.set_meta("gen", gen)


## Çarpışma sesi (Sfx kütüphanesinden, şiddete göre).
func crash(impact: float) -> void:
	var k := clampf(impact / 18.0, 0.0, 1.0)
	if k < 0.05:
		return
	Sfx.play("crash" if impact > 7.0 else "crash_light", Vector3.INF, linear_to_db(0.35 + 0.65 * k), randf_range(0.9, 1.1))


func _process(delta: float) -> void:
	if _pb == null and _siren == null:
		return
	var target_f := 35.0
	var target_load := 0.0
	if is_instance_valid(car) and not car.is_destroyed:
		var v := absf(car.forward_speed)
		var gear_len := 11.0 * clampf(car.max_speed / 47.0, 0.7, 1.3)
		var g := floorf(v / gear_len)
		var frac := (v - g * gear_len) / gear_len
		var rpm := 0.2 + frac * 0.8 if g == 0.0 else 0.45 + frac * 0.55
		if car.boat:  # vites yok: devir gazı ve hızı izler
			rpm = 0.12 + 0.38 * absf(car.throttle) + 0.5 * clampf(v / maxf(car.max_speed, 1.0), 0.0, 1.0)
			if not car.boat.in_water:
				rpm += 0.25 * absf(car.throttle)
		target_f = (38.0 + rpm * 95.0) * car.engine_pitch
		target_load = absf(car.throttle)
	_freq = lerpf(_freq, target_f, 1.0 - exp(-delta * 10.0))
	_load = lerpf(_load, target_load, 1.0 - exp(-delta * 8.0))

	var engine_on := is_instance_valid(car) and not car.is_destroyed and car.air == null  # helikopterin sesi HeliRig'de
	_gain = lerpf(_gain, 1.0 if engine_on else 0.0, 1.0 - exp(-delta * 6.0))
	var inc := _freq / _rate
	var amp := (0.5 + _load * 0.5) * _gain
	var siren_amp := siren_level * 0.22
	if _siren != null:
		pitch_scale = maxf(_freq / WebPort.ENGINE_HZ, 0.05)
		volume_linear = 0.35 * amp * 0.5  # masaüstündeki -6 dB
		_siren.volume_linear = siren_amp * 0.5
		if siren_amp > 0.001 and not _siren.playing:
			_siren.play()
		elif siren_amp <= 0.001 and _siren.playing:
			_siren.stop()
		return
	# Örnekler tek tek hesaplanır: yerel değişkenler ve toplu gönderim bu döngüyü hızlandırır.
	var n := _pb.get_frames_available()
	if n <= 0:
		return
	var buf := PackedVector2Array()
	buf.resize(n)
	var p1 := _phase
	var p2 := _phase2
	var lp := _lp
	var half := inc * 0.5
	var gain := 0.35 * amp
	var wail := siren_amp > 0.001
	for i in n:
		p1 += inc
		if p1 >= 1.0:
			p1 -= 1.0
		p2 += half
		if p2 >= 1.0:
			p2 -= 1.0
		lp += (p1 * 1.2 - 0.6 + (0.4 if p2 < 0.5 else -0.4) - lp) * 0.18
		var s := lp * gain
		if wail:
			_siren_lfo += 1.0 / _rate
			var sf := 650.0 + 450.0 * (0.5 + 0.5 * sin(_siren_lfo * TAU * 0.35))
			_siren_phase = fmod(_siren_phase + sf / _rate, 1.0)
			s = clampf(s + sin(_siren_phase * TAU) * siren_amp, -1.0, 1.0)
		buf[i] = Vector2(s, s)
	_phase = p1
	_phase2 = p2
	_lp = lp
	_pb.push_buffer(buf)
