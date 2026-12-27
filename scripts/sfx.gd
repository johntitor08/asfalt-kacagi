class_name Sfx
extends Node
## Ses efektleri: açılışta kodla üretilir, sonra hazır kayıt gibi çalınır.
##  Sfx.play("gun_pistol", konum)  -> 3B (uzaklığa ve yöne göre)
##  Sfx.play("money")              -> 2B (arayüz sesi)
## Ses kanalları: Music (radyo), SFX (efektler, hafif yankılı), Ambient (şehir ortamı).

static var inst: Sfx

var lib := {}  # ad -> Array[AudioStreamWAV] (birden çok varyasyon olabilir)
var counts := {}  # ad -> kaç kez çalındı (testler için)
var horn_player: AudioStreamPlayer3D
var _p3: Array[AudioStreamPlayer3D] = []
var _p2: Array[AudioStreamPlayer] = []
var _n3 := 0
var _n2 := 0
var _rng := RandomNumberGenerator.new()


static func setup_buses() -> void:
	if AudioServer.get_bus_index("Music") >= 0:
		return
	# add_bus() kullanma: tarayıcıda yeni kanalı ana kanalın önüne koyar, sıra kayar ve sonraki set_bus_send
	# ana kanalı hoparlörden söker (oyun tamamen sessiz kalır). bus_count sırayı bozmaz.
	var names: Array[String] = ["Music", "SFX", "Ambient"]
	var first := AudioServer.bus_count
	AudioServer.bus_count = first + names.size()
	for k in names.size():
		var i := first + k
		AudioServer.set_bus_name(i, names[k])
		AudioServer.set_bus_send(i, "Master")
	var rev := AudioEffectReverb.new()
	rev.room_size = 0.55
	rev.damping = 0.6
	rev.wet = 0.1
	rev.dry = 1.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("SFX"), rev)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), -3.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambient"), -6.0)
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())


static func play(sound: String, pos := Vector3.INF, db := 0.0, pitch := 1.0, unit := 8.0) -> void:
	if inst != null:
		inst._play(sound, pos, db, pitch, unit)


func _ready() -> void:
	inst = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 7071
	for k in 24:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.max_distance = 260.0
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		_p3.append(p)
	for k in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_p2.append(p)
	_build()
	horn_player = AudioStreamPlayer3D.new()
	horn_player.bus = "SFX"
	horn_player.stream = lib["horn"][0]
	horn_player.unit_size = 14.0
	add_child(horn_player)


func _exit_tree() -> void:
	if inst == self:
		inst = null


func _play(sound: String, pos: Vector3, db: float, pitch: float, unit: float) -> void:
	if not lib.has(sound):
		push_warning("Bilinmeyen ses: " + sound)
		return
	counts[sound] = int(counts.get(sound, 0)) + 1
	var vars: Array = lib[sound]
	var stream: AudioStreamWAV = vars[_rng.randi() % vars.size()]
	if pos == Vector3.INF:
		var p := _p2[_n2]
		_n2 = (_n2 + 1) % _p2.size()
		p.stream = stream
		p.volume_db = db
		p.pitch_scale = pitch
		p.play()
	else:
		var p := _p3[_n3]
		_n3 = (_n3 + 1) % _p3.size()
		p.stream = stream
		p.volume_db = db
		p.pitch_scale = pitch
		p.unit_size = unit
		p.global_position = pos
		p.play()


func _add(sound: String, b: PackedFloat32Array, peak := 0.9, loop := false) -> void:
	Synth.normalize(b, peak)
	if not lib.has(sound):
		lib[sound] = []
	lib[sound].append(Synth.to_wav(b, loop))


## Kısa yankı kuyruğu (sokak arasında silah sesi gibi).
func _slap(b: PackedFloat32Array, taps: Array) -> PackedFloat32Array:
	var tail_len := 0.0
	for t: Array in taps:
		tail_len = maxf(tail_len, t[0])
	var out := Synth.make(float(b.size()) / Synth.SR + tail_len)
	Synth.mix(out, b, 0, 1.0, false)
	for t: Array in taps:
		var c := b.duplicate()
		Synth.lowpass(c, 2200.0)
		Synth.mix(out, c, int(float(t[0]) * Synth.SR), t[1], false)
	return out


func _gun(dur: float, crack: float, body: float, low: float, decay: float) -> PackedFloat32Array:
	var b := Synth.make(dur)
	var lp := 0.0
	var ph := 0.0
	for i in b.size():
		var t := float(i) / Synth.SR
		var n := _rng.randf() * 2.0 - 1.0
		lp += (n - lp) * 0.35
		ph += (low + 60.0 * exp(-t * 40.0)) / Synth.SR
		b[i] = n * exp(-t * 400.0) * crack + lp * exp(-t * decay) * body + sin(ph * TAU) * exp(-t * 18.0) * 0.8
	return _slap(b, [[0.11, 0.35], [0.23, 0.18], [0.41, 0.08]])


func _metal(dur: float, freqs: Array, decay: float, noise_amt: float) -> PackedFloat32Array:
	var b := Synth.make(dur)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / Synth.SR
		var v := 0.0
		for f: float in freqs:
			v += sin(TAU * f * t) * exp(-t * decay * (f / 500.0))
		var n := _rng.randf() * 2.0 - 1.0
		lp += (n - lp) * 0.3
		b[i] = v * 0.3 + lp * exp(-t * decay * 0.6) * noise_amt
	return b


func _seq(notes: Array, voice: Callable, gap: float, tail: float) -> PackedFloat32Array:
	var b := Synth.make(gap * notes.size() + tail)
	for k in notes.size():
		Synth.mix(b, voice.call(Synth.hz(notes[k])), int(k * gap * Synth.SR), 1.0, false)
	return b


## Büyük Soygun: kadranın tıkırtısı, kasa kapısı ve alarm zili.
func _heist_sounds() -> void:
	var r := RandomNumberGenerator.new()  # öteki seslerin rastgele sırası değişmesin
	r.seed = 4242
	var dial := Synth.make(0.16)
	for i in dial.size():
		var t := float(i) / Synth.SR
		dial[i] = (sin(TAU * 2100.0 * t) * 0.5 + (r.randf() * 2.0 - 1.0)) * exp(-t * 85.0) + sin(TAU * 420.0 * t) * exp(-t * 38.0) * 0.8
	_add("dial", dial, 0.6)
	var v := Synth.make(1.7)
	for i in v.size():
		var t := float(i) / Synth.SR
		var clunk := sin(TAU * 72.0 * t) * exp(-t * 9.0) + (r.randf() * 2.0 - 1.0) * exp(-t * 60.0) * 0.6
		var u := t - 0.35
		var creak := 0.0
		if u > 0.0:
			creak = sin(TAU * (150.0 + 46.0 * sin(u * 5.0)) * u + 2.5 * sin(TAU * 31.0 * u)) * 0.28 * sin(PI * minf(u / 1.3, 1.0))
		v[i] = clunk + creak
	_add("vault", v, 0.8)
	var bell := Synth.make(1.0)
	for i in bell.size():
		var t := float(i) / Synth.SR
		var hit := fmod(t, 0.0625)
		bell[i] = (sin(TAU * 1980.0 * t) + 0.6 * sin(TAU * 2790.0 * t) + 0.35 * sin(TAU * 4210.0 * t)) * (0.35 + 0.65 * exp(-hit * 34.0)) * minf(1.0, (1.0 - t) * 12.0)
	_add("heist_bell", bell, 0.55)


## Hurda Arenası: tribün uğultusu (döngü) ve coşma.
func _derby_sounds() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 8181
	var hum := _crowd_noise(r, 2.6, 6)
	_add("crowd", Synth.make_loopable(hum, 0.6), 0.5, true)
	var c := _crowd_noise(r, 1.8, 10)
	for i in c.size():
		var u := float(i) / c.size()
		c[i] *= minf(u * 7.0, 1.0) * pow(1.0 - u, 1.1)
	for q in 24:
		Synth.mix(c, Synth.clap(r), int(r.randf_range(0.1, 1.4) * Synth.SR), 0.05, false)
	_add("crowd_cheer", c, 0.7)


## Hakem düdüğü: bilyesi titreyen iki yakın ton.
func _football_sounds() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 1312
	var w := Synth.make(0.62)
	var ph := Vector2.ZERO
	for i in w.size():
		var t := float(i) / Synth.SR
		var trill := sin(TAU * 34.0 * t)
		ph += Vector2(2780.0 + 130.0 * trill, 2960.0 + 90.0 * trill) / Synth.SR
		var env := minf(t * 60.0, 1.0) * minf((0.62 - t) * 14.0, 1.0)
		w[i] = (sin(TAU * ph.x) + 0.7 * sin(TAU * ph.y) + 0.16 * r.randf_range(-1.0, 1.0)) * (0.68 + 0.32 * trill) * env
	_add("whistle", w, 0.4)


## Lunapark: trenin uğultusu, zincir, çığlık, mantar tüfek, pistin tamponu ve atlıkarıncanın valsi.
func _lunapark_sounds() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 1907
	# tren döngüsü: ray uğultusu, teker takırtısı
	var roar := Synth.noise(r, 2.4, 0.86)
	var hiss := Synth.noise(r, 2.4, 0.3)
	Synth.highpass(hiss, 1500.0)
	for i in roar.size():
		var t := float(i) / Synth.SR
		var clat := exp(-fposmod(t * 9.0, 1.0) * 7.0)
		roar[i] = roar[i] * (1.5 + clat) + hiss[i] * 0.1 + (sin(TAU * 71.0 * t) + 0.6 * sin(TAU * 143.0 * t)) * 0.05
	_add("ride_roar", Synth.make_loopable(roar, 0.4), 0.8, true)
	var clack := Synth.noise(r, 0.09, 0.25, 60.0)
	Synth.mix(clack, Synth.sine(410.0, 0.08, 55.0), 0, 0.7, false)
	_add("ride_clack", clack, 0.6)
	# pistin uğultusu: şebeke vızıltısı
	var hum := Synth.make(1.0)
	for i in hum.size():
		var t := float(i) / Synth.SR
		hum[i] = sin(TAU * 100.0 * t) + 0.5 * sin(TAU * 200.0 * t) + 0.35 * sin(TAU * 300.0 * t) + 0.2 * (fposmod(t * 50.0, 1.0) - 0.5)
	_add("ride_hum", hum, 0.35, true)
	var bump := Synth.noise(r, 0.3, 0.9, 16.0)
	Synth.mix(bump, Synth.sine(92.0, 0.26, 14.0, -1.2), 0, 1.2, false)
	Synth.mix(bump, Synth.sine(640.0, 0.07, 45.0, -2.0), 0, 0.2, false)
	_add("ride_bump", bump, 0.9)
	var ring := Synth.make(1.5)
	for k in 9:
		Synth.mix(ring, Synth.bell(1480.0, 0.5, 9.0), int(k * 0.085 * Synth.SR), 0.7, false)
	_add("ride_bell", ring, 0.55)
	_add("ride_ding", Synth.bell(1960.0, 0.7, 6.0), 0.6)
	var cork := Synth.noise(r, 0.12, 0.45, 48.0)
	Synth.mix(cork, Synth.sine(300.0, 0.1, 34.0, 5.0), 0, 0.9, false)
	_add("ride_cork", cork, 0.85)
	var rel := Synth.noise(r, 0.7, 0.35, 5.0)
	Synth.mix(rel, Synth.sine(130.0, 0.2, 18.0, -2.0), 0, 1.6, false)
	_add("ride_release", rel, 0.8)
	# mide: guruldayan, kayan bir ton
	var sick := Synth.make(0.9)
	var ph := 0.0
	for i in sick.size():
		var t := float(i) / Synth.SR
		ph += (150.0 - 60.0 * t + 34.0 * sin(TAU * 6.5 * t)) / Synth.SR
		sick[i] = (fmod(ph, 1.0) - 0.5) * minf(t * 14.0, 1.0) * minf((0.9 - t) * 5.0, 1.0) * (0.6 + 0.4 * sin(TAU * 13.0 * t))
	Synth.lowpass(sick, 620.0)
	_add("ride_sick", sick, 0.7)
	# çığlık: ünlü sesleri birbirine karışan sekiz kişi
	var scream := Synth.make(2.3)
	for v in 8:
		var hz := r.randf_range(620.0, 1150.0)
		var from := r.randf_range(0.0, 0.35)
		var dur := r.randf_range(1.2, 1.8)
		var p := 0.0
		var n := int(dur * Synth.SR)
		var at := int(from * Synth.SR)
		var vib := r.randf_range(5.0, 7.5)
		for i in mini(n, scream.size() - at):
			var t := float(i) / Synth.SR
			var u := t / dur
			p += hz * (0.82 + 0.3 * sin(PI * minf(u * 1.3, 1.0)) + 0.03 * sin(TAU * vib * t)) / Synth.SR
			var s := fmod(p, 1.0)
			scream[at + i] += (sin(TAU * s) + 0.55 * sin(TAU * 2.0 * s) + 0.3 * sin(TAU * 3.0 * s) + 0.13 * r.randf_range(-1.0, 1.0)) * minf(t * 12.0, 1.0) * pow(1.0 - u, 0.7) * 0.2
	Synth.lowpass(scream, 3600.0)
	_add("ride_scream", _slap(scream, [[0.11, 0.25], [0.23, 0.14]]), 0.6)
	_waltz()


## Atlıkarıncanın valsi (kendi bestemiz): 16 ölçü, do majör, org ve çan.
func _waltz() -> void:
	const BEAT := 0.36
	const TUNE := [[76, 2], [79, 1], [77, 1], [76, 1], [74, 1], [72, 2], [67, 1], [69, 3], [74, 2], [77, 1], [76, 1], [74, 1], [72, 1], [71, 2], [74, 1], [67, 3],
		[76, 2], [79, 1], [84, 2], [83, 1], [81, 2], [77, 1], [81, 3], [79, 1], [77, 1], [76, 1], [74, 1], [79, 1], [71, 1], [72, 3], [72, 2], [0, 1]]
	const CHORDS := [48, 48, 48, 53, 50, 43, 43, 43, 48, 48, 53, 53, 48, 43, 48, 48]
	const MINOR := [50]
	var b := Synth.make(BEAT * 48.0)
	var cache := {}
	var organ := func(m: int, dur: float) -> PackedFloat32Array:
		var key := "%d:%.2f" % [m, dur]
		if not cache.has(key):
			var f := Synth.hz(m)
			var o := Synth.make(dur)
			for i in o.size():
				var t := float(i) / Synth.SR
				var trem := 1.0 + 0.012 * sin(TAU * 6.2 * t)
				o[i] = (sin(TAU * f * t) + 0.55 * sin(TAU * 2.0 * f * t * 1.001) + 0.3 * sin(TAU * 3.0 * f * t) + 0.18 * sin(TAU * 4.0 * f * t * 0.999)) * trem * minf(t * 70.0, 1.0) * minf((dur - t) * 40.0, 1.0)
			cache[key] = o
		return cache[key]
	var at := 0
	for n: Array in TUNE:
		if n[0] > 0:
			var from := int(at * BEAT * Synth.SR)
			Synth.mix(b, organ.call(n[0], n[1] * BEAT * 0.94), from, 0.5)
			Synth.mix(b, Synth.bell(Synth.hz(n[0] + 12), 0.5, 7.0), from, 0.16)
		at += int(n[1])
	for k in CHORDS.size():
		var root: int = CHORDS[k]
		var third := 3 if root in MINOR else 4
		Synth.mix(b, organ.call(root - 12 if root > 46 else root, BEAT * 0.8), int(k * 3 * BEAT * Synth.SR), 0.55)
		for beat: int in [1, 2]:
			for iv: int in [12, 12 + third, 19]:
				Synth.mix(b, organ.call(root + iv, BEAT * 0.4), int((k * 3 + beat) * BEAT * Synth.SR), 0.17)
	Synth.lowpass(b, 5200.0)
	_add("lunapark", b, 0.6, true)


## Kalabalık: perdesi yavaşça gezinen çok sayıda ünlü sesi ve nefes gürültüsü.
func _crowd_noise(r: RandomNumberGenerator, dur: float, voices: int) -> PackedFloat32Array:
	var b := Synth.noise(r, dur, 0.7)
	Synth.lowpass(b, 1300.0)
	for i in b.size():
		b[i] *= 0.5
	for v in voices:
		var hz := r.randf_range(150.0, 420.0)
		var wob := r.randf_range(0.3, 1.1)
		var ph := r.randf()
		var off := r.randf() * TAU
		var g := r.randf_range(0.05, 0.1)
		for i in b.size():
			var t := float(i) / Synth.SR
			ph += hz * (1.0 + 0.09 * sin(TAU * wob * t + off)) / Synth.SR
			b[i] += (fmod(ph, 1.0) * 2.0 - 1.0) * g * (0.55 + 0.45 * sin(TAU * wob * 1.7 * t + off * 2.0))
	Synth.lowpass(b, 1900.0)
	return b


func _build() -> void:
	if WebPort.bank() != null:
		lib = WebPort.bank().sfx
		return
	var r := _rng
	# silahlar
	_add("gun_pistol", _gun(0.65, 0.9, 0.9, 85.0, 28.0))
	_add("gun_pistol", _gun(0.65, 1.0, 0.8, 95.0, 30.0))
	_add("gun_smg", _gun(0.5, 0.8, 0.7, 110.0, 40.0))
	_add("gun_smg", _gun(0.5, 0.9, 0.6, 120.0, 42.0))
	_add("gun_shotgun", _gun(0.9, 1.0, 1.3, 60.0, 12.0))
	# patlama: koyu gürültü + gümleme
	var ex := Synth.noise(r, 2.2, 0.93, 2.2)
	Synth.mix(ex, Synth.noise(r, 0.3, 0.2, 18.0), 0, 0.6, false)
	Synth.mix(ex, Synth.sine(50.0, 1.5, 3.0, -0.2), 0, 1.2, false)
	_add("explosion", ex)
	# çarpışma: metal tınısı + gürültü + gümleme
	var cr := _metal(0.9, [310.0, 523.0, 797.0, 1130.0, 1610.0], 9.0, 1.2)
	Synth.mix(cr, Synth.sine(70.0, 0.4, 10.0), 0, 1.0, false)
	_add("crash", cr)
	var cr2 := _metal(0.9, [420.0, 610.0, 955.0, 1390.0], 10.0, 1.0)
	Synth.mix(cr2, Synth.sine(80.0, 0.4, 10.0), 0, 0.9, false)
	_add("crash", cr2)
	_add("crash_light", _metal(0.35, [640.0, 1020.0, 1530.0], 16.0, 0.8), 0.6)
	# ayak sesleri
	for k in 4:
		var st := Synth.noise(r, 0.09, 0.55, 55.0)
		Synth.mix(st, Synth.sine(90.0 + k * 12.0, 0.08, 40.0), 0, 0.6, false)
		_add("step", st, 0.7)
	# araç kapısı: tık + tok kapanma
	var door := Synth.make(0.45)
	Synth.mix(door, _metal(0.08, [1800.0, 2600.0], 50.0, 0.5), 0, 0.5, false)
	Synth.mix(door, Synth.noise(r, 0.2, 0.85, 25.0), int(0.18 * Synth.SR), 1.0, false)
	Synth.mix(door, Synth.sine(75.0, 0.2, 20.0), int(0.18 * Synth.SR), 0.8, false)
	_add("door", door, 0.7)
	# silah mekaniği
	var click := func(f: float) -> PackedFloat32Array: return _metal(0.06, [f, f * 1.5, f * 2.3], 60.0, 0.6)
	var rl := Synth.make(1.2)
	Synth.mix(rl, click.call(1600.0), 0, 1.0, false)
	Synth.mix(rl, click.call(1100.0), int(0.55 * Synth.SR), 1.0, false)
	Synth.mix(rl, click.call(2000.0), int(1.05 * Synth.SR), 0.9, false)
	_add("reload", rl, 0.6)
	_add("dry", click.call(2400.0), 0.45)
	for k in 3:  # yumruk: tok bir vuruş, üstünde kısa şak sesi
		var pn := Synth.noise(r, 0.16, 0.7, 34.0)
		Synth.lowpass(pn, 2100.0 - 300.0 * k)
		Synth.mix(pn, Synth.sine(120.0 - 14.0 * k, 0.16, 26.0, -0.55), 0, 1.1, false)
		_add("punch", pn, 0.75)
	var wh := Synth.noise(r, 0.2, 0.75, 6.0)
	Synth.lowpass(wh, 1300.0)
	for i in wh.size():
		wh[i] *= pow(sin(PI * float(i) / wh.size()), 2.0)
	_add("whoosh", wh, 0.4)
	_add("switch", click.call(1300.0), 0.45)
	# arayüz
	var money := Synth.noise(r, 0.12, 0.1, 40.0)
	Synth.gain(money, 0.4)
	Synth.mix(money, Synth.bell(1318.5, 0.7, 5.0), int(0.04 * Synth.SR), 0.7, false)
	Synth.mix(money, Synth.bell(1760.0, 0.8, 4.0), int(0.12 * Synth.SR), 0.7, false)
	_add("money", money, 0.55)
	_add("pay", _seq([67, 60], func(f: float) -> PackedFloat32Array: return Synth.square(f, 0.25, 1500.0, 10.0), 0.09, 0.25), 0.4)
	_add("checkpoint", Synth.bell(1568.0, 0.9, 4.5), 0.55)
	_add("chime", _seq([76, 72, 67], func(f: float) -> PackedFloat32Array: return Synth.bell(f, 0.9, 3.5), 0.3, 0.9), 0.5)  # havaray kapı uyarısı
	# hız kamerası: deklanşör tıkı, flaş vızıltısı ve iki kısa bip
	var cam := Synth.make(0.45)
	Synth.mix(cam, Synth.noise(r, 0.05, 0.05, 90.0), 0, 1.0, false)
	Synth.mix(cam, Synth.noise(r, 0.04, 0.3, 120.0), int(0.06 * Synth.SR), 0.8, false)
	Synth.mix(cam, Synth.sine(2600.0, 0.35, 9.0, -0.5), int(0.02 * Synth.SR), 0.25, false)
	Synth.mix(cam, Synth.square(1975.5, 0.08, 4000.0, 30.0), int(0.2 * Synth.SR), 0.35, false)
	Synth.mix(cam, Synth.square(1975.5, 0.08, 4000.0, 30.0), int(0.32 * Synth.SR), 0.35, false)
	_add("camera", cam, 0.55)
	# fotoğraf makinesi: perde tıkı, ayna çarpması ve kısa film sarma vızıltısı
	var sh := Synth.make(0.4)
	Synth.mix(sh, _metal(0.05, [2400.0, 3600.0], 70.0, 0.6), 0, 0.9, false)
	Synth.mix(sh, Synth.noise(r, 0.06, 0.15, 70.0), int(0.05 * Synth.SR), 0.8, false)
	Synth.mix(sh, _metal(0.05, [1900.0, 2900.0], 70.0, 0.6), int(0.09 * Synth.SR), 0.7, false)
	Synth.mix(sh, Synth.square(180.0, 0.18, 900.0, 12.0, 0.3), int(0.16 * Synth.SR), 0.18, false)
	_add("shutter", sh, 0.5)
	# lastik patlaması: sert patlama, ardından hava kaçağı tıslaması
	var pop := Synth.make(1.0)
	Synth.mix(pop, Synth.noise(r, 0.12, 0.6, 30.0), 0, 1.2, false)
	Synth.mix(pop, Synth.sine(95.0, 0.15, 25.0, -0.4), 0, 1.0, false)
	Synth.mix(pop, Synth.noise(r, 0.8, 0.02, 3.5), int(0.05 * Synth.SR), 0.35, false)
	_add("tire_pop", pop, 0.8)
	_add("mission_start", _seq([67, 74], func(f: float) -> PackedFloat32Array: return Synth.bell(f, 0.6, 5.0), 0.13, 0.6), 0.6)
	var pass_j := _seq([60, 64, 67, 72], func(f: float) -> PackedFloat32Array: return Synth.square(f, 0.5, 2200.0, 5.0), 0.12, 1.1)
	Synth.mix(pass_j, Synth.pad(MusicGen._hzs([48, 55, 64, 72]), 1.4, 1800.0, 0.05), int(0.36 * Synth.SR), 1.2, false)
	Synth.mix(pass_j, Synth.bell(2093.0, 1.0, 3.0), int(0.36 * Synth.SR), 0.5, false)
	_add("mission_pass", pass_j, 0.7)
	_add("mission_fail", _seq([64, 62, 61, 57], func(f: float) -> PackedFloat32Array: return Synth.saw(f, 0.5, 900.0, 300.0, 3.0), 0.2, 0.8), 0.6)
	var alert := Synth.make(0.6)
	for k in 4:
		Synth.mix(alert, Synth.square(880.0 if k % 2 == 0 else 660.0, 0.13, 2500.0, 6.0), int(k * 0.13 * Synth.SR), 1.0, false)
	_add("star_up", alert, 0.45)
	_add("escape", _seq([62, 66, 69, 74], func(f: float) -> PackedFloat32Array: return Synth.bell(f, 0.8, 4.0), 0.1, 0.8), 0.55)
	var busted := Synth.pad(MusicGen._hzs([38, 45, 50]), 1.8, 900.0, 0.01)
	Synth.mix(busted, Synth.sine(700.0, 1.2, 1.5, -0.5), int(0.2 * Synth.SR), 0.35, false)
	Synth.mix(busted, Synth.kick(r, 1.2, 40.0), 0, 1.0, false)
	_add("busted", busted, 0.8)
	var wasted := Synth.saw(110.0, 2.2, 600.0, 0.0, 0.9, 0.0, 0.01)
	Synth.mix(wasted, Synth.sine(220.0, 2.2, 1.0, -0.28), 0, 0.5, false)
	Synth.mix(wasted, Synth.kick(r, 1.3, 38.0), 0, 1.0, false)
	_add("wasted", wasted, 0.8)
	# radyo istasyon değiştirme cızırtısı
	var tune := Synth.make(0.35)
	var lp := 0.0
	for i in tune.size():
		var t := float(i) / Synth.SR
		lp += (r.randf() * 2.0 - 1.0 - lp) * (0.05 + 0.6 * t / 0.35)
		tune[i] = lp * sin(PI * t / 0.35)
	_add("radio_tune", tune, 0.4)
	# korna (döngü): iki tonlu kare dalga
	var horn := Synth.make(0.5)
	Synth.mix(horn, Synth.square(415.0, 0.5, 1800.0, 0.0), 0, 0.5, false)
	Synth.mix(horn, Synth.square(523.0, 0.5, 1800.0, 0.0), 0, 0.5, false)
	_add("horn", horn, 0.6, true)
	# kuşlar
	for k in 3:
		var bird := Synth.make(0.6)
		var notes := 2 + k
		for j in notes:
			var f0 := 2800.0 + 900.0 * k + r.randf_range(-200.0, 200.0)
			var chirp := Synth.sine(f0, 0.09, 30.0, r.randf_range(-3.0, 3.0))
			Synth.mix(bird, chirp, int(j * 0.11 * Synth.SR), 1.0, false)
		_add("bird", bird, 0.35)
	# martı: tizden pese kayan, hırıltılı "kii-yoo" çığlıkları
	for k in 3:
		var calls := 1 + k
		var gull := Synth.make(0.42 * calls + 0.1)
		for c in calls:
			var dur := r.randf_range(0.3, 0.4)
			var g := Synth.make(dur)
			var ph := 0.0
			var f_hi := r.randf_range(1300.0, 1600.0)
			for i in g.size():
				var t := float(i) / Synth.SR
				var u := t / dur
				var f := lerpf(f_hi, f_hi * 0.55, pow(u, 0.7)) * (1.0 + 0.03 * sin(TAU * 38.0 * t))
				ph += f / Synth.SR
				var env := sin(PI * minf(u * 1.4, 1.0)) * (1.0 - u * 0.3)
				var s := sin(TAU * ph) * 0.6 + sin(TAU * ph * 2.0) * 0.3 + sin(TAU * ph * 3.0) * 0.18
				g[i] = s * env * (0.75 + 0.25 * (r.randf() * 2.0 - 1.0))
			Synth.mix(gull, g, int(c * 0.42 * Synth.SR), 1.0, false)
		Synth.lowpass(gull, 4000.0)
		_add("gull", gull, 0.4)
	# gemi düdüğü: derin, iki tonlu, uzun
	var ship := Synth.make(3.2)
	Synth.mix(ship, Synth.saw(98.0, 3.2, 700.0, 0.0, 0.25, 0.002, 0.25), 0, 0.6, false)
	Synth.mix(ship, Synth.saw(146.8, 3.2, 700.0, 0.0, 0.25, 0.002, 0.25), 0, 0.45, false)
	_add("ship_horn", ship, 0.7)
	# gök gürültüsü: keskin çatırtı ve uzun, dalgalanan gürleme
	for k in 2:
		var th := Synth.noise(r, 4.5, 0.97, 0.7)
		Synth.lowpass(th, 260.0 + k * 80.0)
		var crack := Synth.noise(r, 0.5, 0.2, 9.0)
		Synth.lowpass(crack, 2500.0)
		Synth.mix(th, crack, 0, 0.5, false)
		for i in th.size():
			var t := float(i) / Synth.SR
			th[i] *= 0.6 + 0.4 * sin(TAU * t * (0.9 + k * 0.3) + sin(TAU * t * 0.35) * 3.0)
		_add("thunder", th, 0.95)
	_street_sounds(r)
	_heli_sound(r)
	_sea_sounds(r)
	_monster_sounds(r)
	_plane_sound()
	_dive_sounds(r)
	_ski_sounds(r)
	_storm_sounds()
	_haul_sounds()
	_prison_sounds()


## Helikopter döngüsü (4 sn): pervane vuruşları, türbin vınlaması ve hava uğultusu.
func _heli_sound(r: RandomNumberGenerator) -> void:
	var beat := Synth.SR / 11  # 11 vuruş/sn
	var fade := beat / 2       # make_loopable sonu başa bu kadar karıştırıp keser: geriye tam 44 vuruş kalır
	var b := PackedFloat32Array()
	b.resize(44 * beat + fade)
	var wash := Synth.noise(r, 4.0, 0.9)
	Synth.lowpass(wash, 900.0)
	for i in b.size():
		var u := float(i % beat) / beat
		var t := float(i) / Synth.SR
		b[i] = wash[i % wash.size()] * (0.35 + 0.65 * exp(-u * 5.0)) * 0.8 + sin(TAU * 612.0 * t) * 0.035 + sin(TAU * 918.0 * t) * 0.02
	for k in 45:
		var chop := Synth.noise(r, 0.07, 0.75, 45.0)
		Synth.mix(chop, Synth.sine(72.0, 0.08, 30.0, -0.4), 0, 1.3, false)
		Synth.mix(b, chop, k * beat, 0.85 if k % 2 == 0 else 0.7, false)
	_heist_sounds()
	_derby_sounds()
	_football_sounds()
	_lunapark_sounds()
	_add("heli", Synth.make_loopable(b, (fade + 0.5) / Synth.SR), 0.8, true)


## Pervaneli uçak döngüsü (2 sn): yıldız motorun ateşlemeleri, pervanenin vızıltısı ve hava uğultusu.
func _plane_sound() -> void:
	var r := RandomNumberGenerator.new()  # ayrı üreteç: öteki sesler değişmesin
	r.seed = 415
	var b := PackedFloat32Array()
	b.resize(Synth.SR * 2)
	var wash := Synth.noise(r, 2.0, 0.6)
	Synth.lowpass(wash, 1400.0)
	for i in b.size():
		var t := float(i) / Synth.SR
		var u := fposmod(t * 88.0, 1.0)
		var beat := 1.0 + 0.16 * sin(TAU * 11.0 * t) + 0.1 * sin(TAU * 22.0 * t + 0.7)
		b[i] = (exp(-u * 5.5) * 0.9 - 0.16 + sin(TAU * 88.0 * t) * 0.3 + sin(TAU * 176.0 * t + 0.4) * 0.22 + sin(TAU * 264.0 * t + 1.1) * 0.1) * beat * 0.7 + wash[i] * 0.3 * beat
	Synth.lowpass(b, 2600.0)
	_add("ucak", b, 0.8, true)


## Sokak hayatı: miyav, havlama, alkış, top vuruşu ve masada kayan bardak.
func _street_sounds(r: RandomNumberGenerator) -> void:
	for k in 2:
		var dur := 0.55 + 0.2 * k
		var cat := Synth.make(dur)
		var ph := 0.0
		var f0 := 620.0 + 110.0 * k
		for i in cat.size():
			var t := float(i) / Synth.SR
			var u := t / dur
			ph += f0 * (1.0 + 0.45 * sin(PI * pow(u, 0.6)) - 0.25 * u) / Synth.SR
			var open := sin(PI * u)  # ağız açılınca üst sesler güçlenir
			cat[i] = (sin(TAU * ph) * 0.5 + sin(TAU * ph * 2.0) * (0.15 + 0.4 * open) + sin(TAU * ph * 3.0) * 0.3 * open) * pow(sin(PI * minf(u * 1.2, 1.0)), 0.7)
		_add("meow", cat, 0.45)
	for k in 2:
		var dog := Synth.make(0.62)
		for b in 2:
			var w := Synth.make(0.16)
			var ph := 0.0
			for i in w.size():
				var u := float(i) / w.size()
				ph += (430.0 - 60.0 * k) * (1.0 + 0.5 * sin(PI * u) - 0.3 * u) / Synth.SR
				var s := fmod(ph, 1.0) * 2.0 - 1.0
				w[i] = (s * 0.7 + (r.randf() * 2.0 - 1.0) * 0.45) * sin(PI * minf(u * 1.5, 1.0))
			Synth.lowpass(w, 2100.0)
			Synth.mix(dog, w, int(b * 0.3 * Synth.SR), 1.0, false)
		_add("bark", dog, 0.6)
	var ap := Synth.make(2.2)
	for k in 70:
		var at := r.randf() * 1.9
		Synth.mix(ap, Synth.clap(r), int(at * Synth.SR), r.randf_range(0.25, 0.7) * (1.0 - at / 2.6), false)
	_add("applause", ap, 0.5)
	var kick := Synth.noise(r, 0.12, 0.8, 35.0)
	Synth.mix(kick, Synth.sine(130.0, 0.18, 22.0, -0.8), 0, 1.0, false)
	_add("ball", kick, 0.6)
	var slide := Synth.noise(r, 0.2, 0.55)
	for i in slide.size():
		slide[i] *= sin(PI * float(i) / slide.size())
	_add("cup", slide, 0.35)
	var spit := Synth.noise(r, 0.3, 0.9)   # "h-tü": önce boğaz, sonra kısa patlama
	for i in spit.size():
		var t := float(i) / Synth.SR
		spit[i] *= 0.28 * sin(PI * clampf(t / 0.17, 0.0, 1.0)) * (0.6 + 0.4 * sin(t * 260.0)) + exp(-maxf(t - 0.19, 0.0) * 34.0) * float(t > 0.19)
	Synth.lowpass(spit, 4200.0)
	_add("spit", spit, 0.5)
	var pee := Synth.noise(r, 2.9, 0.9)    # ince, dalgalı akış; sonunda kesik kesik
	for i in pee.size():
		var t := float(i) / Synth.SR
		var tail := 1.0 if t < 2.35 else maxf(sin((t - 2.35) * 17.0), 0.0) * (2.9 - t) / 0.55
		pee[i] *= smoothstep(0.0, 0.15, t) * tail * (0.62 + 0.2 * sin(t * 21.0) + 0.18 * sin(t * 57.0 + 1.0))
	Synth.lowpass(pee, 2600.0)
	_add("pee", pee, 0.3)
	for k in 2:                            # mağara: yankılı damla
		var drip := Synth.make(0.9)
		var tone := Synth.sine(1250.0 + 420.0 * k, 0.12, 30.0, 0.5)
		for e in 4:
			Synth.mix(drip, tone, int((0.17 * e) * Synth.SR), pow(0.4, e), false)
		_add("drip", drip, 0.4)
	var gem := Synth.make(0.9)             # kristal kırılması
	for q in 9:
		Synth.mix(gem, Synth.sine(1500.0 + r.randf() * 3800.0, 0.5, r.randf_range(9.0, 22.0)), int(r.randf() * 0.14 * Synth.SR), 0.5, false)
	Synth.mix(gem, Synth.noise(r, 0.1, 0.05, 40.0), 0, 0.9, false)
	_add("crystal", gem, 0.6)
	var bats := Synth.make(2.2)            # yarasa sürüsü: ciyaklama ve kanat
	for q in 34:
		var sq := Synth.sine(3300.0 + r.randf() * 1900.0, 0.05, 40.0, -0.4)
		var at := r.randf() * 1.8
		Synth.mix(bats, sq, int(at * Synth.SR), r.randf_range(0.3, 0.8) * (1.0 - at / 2.3), false)
	for q in 40:
		var at := r.randf() * 1.95
		Synth.mix(bats, Synth.noise(r, 0.05, 0.8, 50.0), int(at * Synth.SR), 1.4 * (1.0 - at / 2.3), false)
	_add("bats", bats, 0.55)


## Dalış: kabarcık, solunum aygıtı, zıpkın, köpekbalığının uyarısı ve ısırığı.
func _dive_sounds(r: RandomNumberGenerator) -> void:
	for k in 2:
		var b := Synth.make(1.3)
		for n in 16:
			var f := r.randf_range(240.0, 760.0)
			Synth.mix(b, Synth.sine(f, r.randf_range(0.05, 0.12), 26.0, 0.9), int(pow(r.randf(), 1.4) * 1.05 * Synth.SR), r.randf_range(0.2, 0.7), false)
		_add("bubble", b, 0.55)
	var g := Synth.noise(r, 1.15, 0.8)
	Synth.highpass(g, 700.0)
	Synth.lowpass(g, 3600.0)
	for i in g.size():
		var u := float(i) / g.size()
		g[i] *= pow(sin(PI * pow(u, 0.7)), 1.5) * (0.85 + 0.15 * sin(u * 210.0))
	_add("regulator", g, 0.4)
	var h := Synth.noise(r, 0.5, 0.6, 9.0)
	Synth.lowpass(h, 2400.0)
	Synth.mix(h, Synth.sine(190.0, 0.22, 20.0, -0.6), 0, 1.0, false)
	_add("harpoon", h, 0.7)
	var s := Synth.make(1.7)
	for n: Array in [[0.0, 41.2], [0.42, 43.7], [0.84, 41.2], [1.12, 43.7]]:
		Synth.mix(s, Synth.saw(n[1], 0.5, 260.0, 0.3, 4.5), int(float(n[0]) * Synth.SR), 0.9, false)
		Synth.mix(s, Synth.sine(float(n[1]) * 2.0, 0.45, 6.0), int(float(n[0]) * Synth.SR), 0.6, false)
	_add("shark", s, 0.8)
	var c := Synth.noise(r, 0.4, 0.5, 14.0)
	Synth.lowpass(c, 1500.0)
	Synth.mix(c, Synth.sine(75.0, 0.3, 12.0, -0.4), 0, 1.2, false)
	Synth.mix(c, Synth.noise(r, 0.06, 0.2, 50.0), int(0.07 * Synth.SR), 0.8, false)
	_add("chomp", c, 0.85)


## Kayak: rüzgâr ve karda kayma döngüleri, bağın kapanması, iniş, düşme, çığın uğultusu.
func _ski_sounds(r: RandomNumberGenerator) -> void:
	for a: Array in [["ski_wind", 3.0, 130.0, 900.0, 0.55], ["ski_slide", 2.0, 1100.0, 5200.0, 0.5], ["avalanche", 4.0, 24.0, 210.0, 0.95]]:
		var fade := 0.3
		var b := Synth.noise(r, float(a[1]) + fade, 0.9)
		Synth.highpass(b, a[2])
		Synth.lowpass(b, a[3])
		var n := int(float(a[1]) * Synth.SR)
		var out := Synth.make(a[1])
		var edge := b.size() - n
		for i in n:                        # sonu başına karışır: döngüde tık sesi olmaz
			var v := b[i]
			if i < edge:
				var u := float(i) / edge
				v = b[i] * sqrt(u) + b[n + i] * sqrt(1.0 - u)
			var t := float(i) / n
			out[i] = v * (1.0 + 0.3 * sin(TAU * t * 2.0) + 0.18 * sin(TAU * t * 5.0 + 1.0))
		_add(a[0], out, a[4], true)
	var clip := _metal(0.25, [1450.0, 2300.0], 34.0, 0.5)
	Synth.mix(clip, _metal(0.2, [980.0, 1900.0], 40.0, 0.6), int(0.09 * Synth.SR), 0.9, false)
	_add("ski_clip", clip, 0.5)
	var land := Synth.noise(r, 0.35, 0.6, 13.0)
	Synth.lowpass(land, 1900.0)
	Synth.mix(land, Synth.sine(85.0, 0.2, 18.0, -0.5), 0, 0.9, false)
	_add("ski_land", land, 0.7)
	var fall := Synth.noise(r, 1.0, 0.7, 4.0)
	Synth.lowpass(fall, 1500.0)
	for k in 4:
		Synth.mix(fall, Synth.sine(r.randf_range(70.0, 120.0), 0.16, 20.0, -0.5), int((0.05 + k * 0.17) * Synth.SR), 1.0 - k * 0.2, false)
	_add("ski_fall", fall, 0.8)


## Hortum: uğultu, yük treni gümbürtüsü ve ıslık (döngü); istasyonun sireni.
func _storm_sounds() -> void:
	var r := RandomNumberGenerator.new()  # ayrı üreteç: öteki sesler değişmesin
	r.seed = 1907
	var low := Synth.noise(r, 4.4, 0.9)
	Synth.lowpass(low, 150.0)
	Synth.lowpass(low, 260.0)
	Synth.normalize(low, 1.0)
	var mid := Synth.noise(r, 4.4, 0.8)
	Synth.highpass(mid, 260.0)
	Synth.lowpass(mid, 900.0)
	Synth.normalize(mid, 0.5)
	var ph := 0.0
	for i in low.size():
		var t := float(i) / Synth.SR
		var gust := 0.72 + 0.2 * sin(TAU * t * 0.75) + 0.1 * sin(TAU * t * 2.25 + 1.0)
		ph += (310.0 + 46.0 * sin(TAU * t * 0.5) + 20.0 * sin(TAU * t * 1.25)) / Synth.SR
		var train := 0.78 + 0.22 * absf(sin(PI * t * 5.5))
		low[i] = low[i] * train + mid[i] * gust + sin(TAU * ph) * 0.07 * gust
	_add("tornado", Synth.make_loopable(low, 0.4), 0.9, true)
	var s := Synth.make(4.6)
	var p := 0.0
	for i in s.size():
		var t := float(i) / Synth.SR
		var u := smoothstep(0.0, 1.5, t) * (1.0 - smoothstep(2.9, 4.6, t))
		p += (190.0 + 330.0 * u) / Synth.SR
		s[i] = (sin(TAU * p) + 0.4 * sin(TAU * p * 2.0) + 0.22 * sin(TAU * p * 3.0)) * u
	Synth.lowpass(s, 2200.0)
	_add("storm_siren", _slap(s, [[0.28, 0.3], [0.61, 0.16]]), 0.6)


## Tır: dorse kilidi, havalı fren ve geri vites uyarısı.
func _haul_sounds() -> void:
	var r := RandomNumberGenerator.new()  # ayrı üreteç: öteki sesler değişmesin
	r.seed = 3410
	var lock := Synth.make(1.1)
	Synth.mix(lock, _metal(0.5, [96.0, 171.0, 262.0], 11.0, 0.7), 0, 1.0, false)
	Synth.mix(lock, Synth.sine(58.0, 0.35, 12.0, -0.4), 0, 1.0, false)
	Synth.mix(lock, _metal(0.4, [310.0, 545.0, 880.0], 15.0, 0.5), int(0.3 * Synth.SR), 0.7, false)
	_add("tir_bagla", _slap(lock, [[0.07, 0.25], [0.15, 0.12]]), 0.85)
	var air := Synth.noise(r, 1.1, 0.25, 3.4)
	Synth.highpass(air, 1100.0)
	Synth.lowpass(air, 7200.0)
	for i in mini(air.size(), 400):
		air[i] *= i / 400.0
	Synth.mix(air, Synth.sine(92.0, 0.12, 26.0, -0.3), 0, 0.5, false)
	_add("tir_hava", air, 0.55)
	var beep := Synth.square(1180.0, 0.4, 3200.0, 0.0)
	for i in beep.size():
		beep[i] *= minf(1.0, minf(i, beep.size() - 1 - i) / 220.0)
	_add("tir_geri", beep, 0.45)


## Cezaevi: demir kapı, şalter, siren, yat zili, düdük, kaşıkla kazma, ip.
func _prison_sounds() -> void:
	var r := RandomNumberGenerator.new()  # ayrı üreteç: öteki sesler değişmesin
	r.seed = 1908
	var slide := Synth.noise(r, 1.2, 0.35, 0.6)
	Synth.lowpass(slide, 1500.0)
	Synth.highpass(slide, 240.0)
	for i in slide.size():
		var u := float(i) / slide.size()
		slide[i] *= (0.5 + 0.5 * absf(sin(u * 46.0))) * (1.0 if u < 0.45 else 0.0) * minf(1.0, u * 12.0)
	Synth.mix(slide, _metal(0.7, [118.0, 203.0, 331.0, 487.0], 8.0, 0.8), int(0.54 * Synth.SR), 1.0, false)
	_add("cezaevi_kapi", _slap(slide, [[0.09, 0.3], [0.19, 0.16]]), 0.85)
	var sw := _metal(0.35, [240.0, 415.0, 690.0], 18.0, 0.7)
	Synth.mix(sw, Synth.sine(70.0, 0.3, 11.0, -0.3), 0, 0.9, false)
	_add("cezaevi_salter", sw, 0.8)
	var horn := Synth.make(2.4)
	var ph := 0.0
	for i in horn.size():
		var t := float(i) / Synth.SR
		var f := 330.0 + 260.0 * sin(PI * minf(t / 2.4, 1.0))
		ph += TAU * f / Synth.SR
		horn[i] = (sin(ph) + 0.5 * sin(ph * 2.0) + 0.3 * sin(ph * 3.0)) * minf(1.0, minf(t * 9.0, (2.4 - t) * 7.0))
	_add("cezaevi_siren", horn, 0.7)
	var bell := Synth.make(1.5)
	for k in 13:
		Synth.mix(bell, _metal(0.22, [1050.0, 1610.0, 2380.0], 17.0, 0.5), int(k * 0.075 * Synth.SR), 0.7, false)
	_add("cezaevi_zil", bell, 0.55)
	var wh := Synth.make(0.55)
	ph = 0.0
	for i in wh.size():
		var t := float(i) / Synth.SR
		ph += TAU * (2750.0 + 190.0 * signf(sin(TAU * 34.0 * t))) / Synth.SR
		wh[i] = sin(ph) * minf(1.0, minf(t * 40.0, (0.55 - t) * 14.0))
	_add("cezaevi_duduk", wh, 0.45)
	for k in 2:
		var dig := Synth.noise(r, 0.42, 0.5, 9.0)
		Synth.lowpass(dig, 2100.0 - 400.0 * k)
		Synth.highpass(dig, 420.0)
		for d in 6:
			var g := Synth.noise(r, 0.03, 0.3, 90.0)
			Synth.lowpass(g, 1500.0)
			Synth.mix(dig, g, int(r.randf_range(0.12, 0.36) * Synth.SR), 0.5, false)
		_add("cezaevi_kaz", dig, 0.6)
	var rope := Synth.noise(r, 0.5, 0.3, 5.0)
	Synth.highpass(rope, 700.0)
	Synth.mix(rope, _metal(0.4, [620.0, 1010.0, 1540.0], 16.0, 0.5), int(0.42 * Synth.SR), 0.8, false)
	_add("cezaevi_ip", rope, 0.6)


## Deniz: suya düşme, kulaç, makara ve balığın vurması.
func _sea_sounds(r: RandomNumberGenerator) -> void:
	for k in 2:
		var b := Synth.noise(r, 1.1, 0.55, 3.2)
		Synth.lowpass(b, 2600.0 - 500.0 * k)
		Synth.mix(b, Synth.sine(85.0 + 20.0 * k, 0.3, 14.0, -0.5), 0, 0.8, false)
		for d in 9:  # geri düşen damlalar
			Synth.mix(b, Synth.sine(r.randf_range(500.0, 1300.0), 0.05, 60.0, 0.5), int(r.randf_range(0.25, 0.95) * Synth.SR), r.randf_range(0.05, 0.16), false)
		_add("splash", b, 0.75)
	for k in 2:
		var s := Synth.noise(r, 0.55, 0.6)
		Synth.lowpass(s, 1700.0 + 300.0 * k)
		for i in s.size():
			var u := float(i) / s.size()
			s[i] *= pow(sin(PI * pow(u, 0.6)), 2.0)
		_add("stroke", s, 0.5)
	var reel := Synth.make(0.34)
	for k in 9:
		var c := Synth.noise(r, 0.018, 0.1, 190.0)
		Synth.mix(c, Synth.sine(2300.0, 0.02, 160.0), 0, 0.5, false)
		Synth.mix(reel, c, int(k * 0.037 * Synth.SR), 0.8, false)
	_add("reel", reel, 0.5)
	var bite := Synth.make(0.45)
	Synth.mix(bite, Synth.bell(1320.0, 0.4, 9.0), 0, 0.6, false)
	Synth.mix(bite, Synth.bell(1760.0, 0.32, 9.0), int(0.1 * Synth.SR), 0.6, false)
	_add("bite", bite, 0.55)


## Ada canavarları: zombi iniltisi ve vuruşu, ejderhanın kükremesi, alevi ve kanat sesi.
func _monster_sounds(r: RandomNumberGenerator) -> void:
	for k in 3:  # gırtlaktan inilti: pürüzlü alçak ses, ağız açılıp kapanır
		var dur := 1.25 + 0.25 * k
		var z := _growl(r, dur, 78.0 + 14.0 * k, 0.16, 0.35, 620.0 + 120.0 * k)
		for i in z.size():
			var u := float(i) / z.size()
			z[i] *= pow(sin(PI * pow(u, 0.65)), 1.3) * (0.75 + 0.25 * sin(TAU * u * (3.0 + k)))
		_add("zombie", z, 0.6)
	var h := Synth.noise(r, 0.22, 0.6, 24.0)
	Synth.lowpass(h, 1500.0)
	Synth.mix(h, Synth.sine(95.0, 0.2, 20.0, -0.6), 0, 1.2, false)
	Synth.mix(h, _growl(r, 0.2, 120.0, 0.2, 0.5, 900.0), 0, 0.4, false)
	_add("zombie_hit", h, 0.7)
	for k in 2:
		var dur := 2.6 + 0.4 * k
		var g := _growl(r, dur, 62.0 - 8.0 * k, 0.3, 0.75, 1500.0)
		Synth.mix(g, _growl(r, dur, 187.0 - 20.0 * k, 0.12, 0.5, 2600.0), 0, 0.45, false)
		for i in g.size():
			var u := float(i) / g.size()
			g[i] *= minf(u * 9.0, 1.0) * pow(1.0 - u, 0.8) * (0.8 + 0.2 * sin(TAU * u * dur * 11.0))
		_add("dragon_roar", _slap(g, [[0.19, 0.3], [0.43, 0.2], [0.8, 0.1]]), 0.95)
	var f := Synth.noise(r, 2.4, 0.9)  # alev uğultusu (döngü)
	var lick := 0.0
	for i in f.size():
		if i % 260 == 0:
			lick = lerpf(lick, r.randf_range(0.45, 1.0), 0.35)
		f[i] *= lick
	Synth.lowpass(f, 1100.0)
	_add("dragon_fire", Synth.make_loopable(f, 0.4), 0.8, true)
	for k in 2:
		var w := Synth.noise(r, 0.5, 0.8)
		Synth.lowpass(w, 420.0 + 90.0 * k)
		for i in w.size():
			w[i] *= pow(sin(PI * pow(float(i) / w.size(), 0.7)), 2.0)
		_add("wing", w, 0.7)


## Pürüzlü testere sesi: perdesi ve gücü rastgele titrer, gürültüyle karışır.
func _growl(r: RandomNumberGenerator, dur: float, hz: float, wobble: float, breath: float, cutoff: float) -> PackedFloat32Array:
	var b := Synth.make(dur)
	var ph := 0.0
	var bend := 0.0
	var goal := 0.0
	var amp := 1.0
	for i in b.size():
		var u := float(i) / b.size()
		if i % 330 == 0:
			goal = r.randf_range(-wobble, wobble)
			amp = lerpf(amp, r.randf_range(0.45, 1.0), 0.6)
		bend = lerpf(bend, goal, 0.004)
		ph += hz * (1.0 + bend + 0.25 * sin(PI * u) - 0.2 * u) / Synth.SR
		b[i] = ((fmod(ph, 1.0) * 2.0 - 1.0) * 0.7 + (r.randf() * 2.0 - 1.0) * breath) * amp
	Synth.lowpass(b, cutoff)
	Synth.lowpass(b, cutoff * 1.6)
	return b
