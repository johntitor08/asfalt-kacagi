class_name MusicGen
extends RefCounted
## Radyo istasyonları ve kovalamaca müziği için kodla bestelenen döngüler.
## Her parça sabit tohumlu rastgele sayılarla üretilir: her açılışta aynı, ama tamamen özgün.
## Fonksiyonlar arka plan iş parçacığında çalışır ve PackedFloat32Array döndürür.


## Bir döngünün zaman ızgarası + nota önbelleği (aynı nota bir kez sentezlenir).
class Song:
	var b: PackedFloat32Array
	var step: float           # bir adımın örnek sayısı
	var steps_per_bar: int
	var bars: int
	var rng := RandomNumberGenerator.new()
	var _cache := {}

	func _init(step_secs: float, spb: int, nbars: int, seed_v: int) -> void:
		step = step_secs * Synth.SR
		steps_per_bar = spb
		bars = nbars
		rng.seed = seed_v
		b = PackedFloat32Array()
		b.resize(int(step * spb * nbars))
		b.fill(0.0)

	func secs(steps: float) -> float:
		return steps * step / Synth.SR

	func put(src: PackedFloat32Array, bar: int, st: float, g: float) -> void:
		Synth.mix(b, src, int((bar * steps_per_bar + st) * step), g)

	func cached(key: String, maker: Callable) -> PackedFloat32Array:
		if not _cache.has(key):
			_cache[key] = maker.call()
		return _cache[key]


static func _hzs(notes: Array) -> Array:
	var out := []
	for m: int in notes:
		out.append(Synth.hz(m))
	return out


## Gamdaki, akor seslerinden birine (perde sınıfı olarak) en yakın nota indeksi.
static func _nearest_tone(scale: Array, idx: int, tones: Array) -> int:
	var best := idx
	var bd := 999
	for k in scale.size():
		var pc := posmod(int(scale[k]), 12)
		for t: int in tones:
			if posmod(t, 12) == pc and absi(k - idx) < bd:
				bd = absi(k - idx)
				best = k
	return best


## Ezgi üretici: her akor bölümünde aynı ritim motifi; ilk ve son nota akor sesi,
## aradakiler gamda küçük adımlarla gezinir. voice: func(midi: int, secs: float) -> PackedFloat32Array
static func _melody(s: Song, start_bar: int, bars_per_chord: int, chords: Array, scale: Array,
		rhythm: Array, voice: Callable, g: float, swing := 0.0) -> void:
	var idx := scale.size() / 2
	for ci in chords.size():
		var tones: Array = chords[ci]
		for k in rhythm.size():
			var ev: Array = rhythm[k]
			if k == 0 or k == rhythm.size() - 1:
				idx = _nearest_tone(scale, idx, tones)
			else:
				idx = clampi(idx + [-2, -1, -1, 1, 1, 2, 0][s.rng.randi() % 7], 0, scale.size() - 1)
			var m: int = scale[idx]
			var st: float = ev[0]
			var ln: float = ev[1]
			if swing > 0.0 and int(st) % 2 == 1:
				st += swing
			var note := s.cached("mel%d_%s" % [m, ln], func() -> PackedFloat32Array: return voice.call(m, s.secs(ln)))
			s.put(note, start_bar + ci * bars_per_chord, st, g)


# ================================================================ İSTASYONLAR

## Asfalt FM — synthwave, 102 bpm, La minör (Am F C G).
static func synthwave() -> PackedFloat32Array:
	var s := Song.new(60.0 / 102.0 / 4.0, 16, 16, 98401)
	var r := s.rng
	var kick := Synth.kick(r, 1.0)
	var snare := Synth.snare(r, 180.0, 8.0)
	var hat := Synth.hat(r, 75.0)
	var ohat := Synth.hat(r, 18.0)
	for bar in 16:
		for st in [0, 4, 8, 12]:
			s.put(kick, bar, st, 0.85)
		for st in [4, 12]:
			s.put(snare, bar, st, 0.55)
		for st in range(0, 16, 2):
			s.put(hat if st % 4 == 0 else ohat, bar, st + 1, 0.12 if st % 4 == 0 else 0.1)
	var prog := [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]]
	var chords := []
	for ci in 8:
		var tones: Array = prog[ci % 4]
		chords.append(tones)
		var root: int = tones[0]
		var bar0 := ci * 2
		var p := s.cached("pad%d" % root, func() -> PackedFloat32Array: return Synth.pad(_hzs(tones), s.secs(32) + 0.5, 1400.0))
		s.put(p, bar0, 0, 0.32)
		for k in 16:
			var m := root - 24 + (12 if k % 4 == 3 else 0)
			var bs := s.cached("bass%d" % m, func() -> PackedFloat32Array: return Synth.saw(Synth.hz(m), s.secs(1.8), 320.0, 1100.0, 9.0))
			s.put(bs, bar0, k * 2, 0.55)
		var arp := [tones[0] + 12, tones[1] + 12, tones[2] + 12, tones[0] + 24, tones[2] + 12, tones[1] + 12]
		for k in 32:
			var m: int = arp[k % arp.size()]
			var a := s.cached("arp%d" % m, func() -> PackedFloat32Array: return Synth.square(Synth.hz(m), 0.2, 2400.0, 13.0, 0.3))
			s.put(a, bar0, k, 0.16 if k % 4 == 0 else 0.1)
	var scale := []
	for m in range(64, 86):
		if posmod(m - 57, 12) in [0, 2, 3, 5, 7, 8, 10]:
			scale.append(m)
	var rhythm := [[0, 3], [3, 3], [6, 2], [8, 4], [12, 2], [14, 2], [16, 6], [22, 2], [24, 4], [28, 4]]
	var lead := func(m: int, secs: float) -> PackedFloat32Array: return Synth.saw(Synth.hz(m), secs + 0.15, 1800.0, 1200.0, 1.2, 0.012, 0.01)
	_melody(s, 8, 2, chords.slice(4, 8), scale, rhythm, lead, 0.3)
	Synth.echo(s.b, s.secs(3), 0.35, 0.28)
	Synth.normalize(s.b, 0.85)
	return s.b


## Gece Dalgası — lo-fi, 78 bpm, salınımlı (swing) ritim, caz akorları, plak cızırtısı.
static func lofi() -> PackedFloat32Array:
	var s := Song.new(60.0 / 78.0 / 4.0, 16, 16, 91207)
	var r := s.rng
	var kick := Synth.kick(r, 0.9, 50.0)
	var snare := Synth.snare(r, 210.0, 18.0, 0.55)
	var hat := Synth.hat(r, 90.0)
	var sw := 0.32
	for bar in 16:
		for st in [0, 7, 10]:
			s.put(kick, bar, st + (sw if st % 2 == 1 else 0.0), 0.75)
		for st in [4, 12]:
			s.put(snare, bar, st, 0.45)
		for st in 16:
			if st % 2 == 0 or r.randf() < 0.25:
				s.put(hat, bar, st + (sw if st % 2 == 1 else 0.0), 0.14 if st % 4 == 2 else 0.09)
	var voicings := [[53, 57, 60, 64], [53, 57, 59, 64], [52, 55, 59, 62], [55, 58, 61, 64]]
	var basses := [38, 43, 36, 45]
	for ci in 8:
		var v: Array = voicings[ci % 4]
		var root: int = basses[ci % 4]
		var bar0 := ci * 2
		var chord := s.cached("ch%d" % (ci % 4), func() -> PackedFloat32Array:
			var c := Synth.make(s.secs(26))
			for m: int in v:
				Synth.mix(c, Synth.keys(Synth.hz(m), s.secs(26), 1.1), 0, 0.3, false)
			return c)
		var stab := s.cached("st%d" % (ci % 4), func() -> PackedFloat32Array:
			var c := Synth.make(s.secs(6))
			for m: int in v:
				Synth.mix(c, Synth.keys(Synth.hz(m + 12), s.secs(6), 0.8), 0, 0.2, false)
			return c)
		s.put(chord, bar0, 0, 0.8)
		s.put(stab, bar0 + 1, 6 + sw, 0.5)
		var bass_notes := [[0, root, 6], [10, root + 7, 4], [16, root, 6], [28, basses[(ci + 1) % 4] - 1, 3]]
		for bn: Array in bass_notes:
			var m: int = bn[1]
			var ln: float = bn[2]
			var bs := s.cached("b%d_%s" % [m, ln], func() -> PackedFloat32Array: return Synth.saw(Synth.hz(m), s.secs(ln), 220.0, 200.0, 1.5))
			s.put(bs, bar0, bn[0], 0.6)
	var penta := [69, 72, 74, 76, 79, 81, 84, 86]
	var rhythm := [[2, 2], [5, 1], [6, 4], [14, 2], [18, 3], [22, 6]]
	var key := func(m: int, secs: float) -> PackedFloat32Array: return Synth.keys(Synth.hz(m), secs + 0.4, 0.9)
	_melody(s, 8, 2, [[53, 57, 60, 64], [53, 57, 59, 64], [52, 55, 59, 62], [55, 58, 61, 64]], penta, rhythm, key, 0.22, sw)
	# plak cızırtısı ve hışırtı
	var n := s.b.size()
	for i in int(n / float(Synth.SR) * 9.0):
		var at := r.randi() % n
		var amp := r.randf_range(0.03, 0.12)
		for k in 18:
			s.b[(at + k) % n] += (r.randf() * 2.0 - 1.0) * amp * exp(-k * 0.3)
	Synth.mix(s.b, Synth.noise(r, float(n) / Synth.SR, 0.3), 0, 0.012)
	Synth.lowpass(s.b, 3600.0)
	Synth.normalize(s.b, 0.8)
	return s.b


## Turbo 126 — tekno, Fa minör: dörtlük davul, filtresi açılıp kapanan asit bas.
static func techno() -> PackedFloat32Array:
	var s := Song.new(60.0 / 126.0 / 4.0, 16, 16, 12626)
	var r := s.rng
	var kick := Synth.kick(r, 1.1, 42.0)
	var clap := Synth.clap(r)
	var ohat := Synth.hat(r, 14.0)
	var hat := Synth.hat(r, 110.0)
	var notes := [29, 29, 29, 32, 34, 36, 39, 41]
	var pattern := []
	for k in 16:
		pattern.append([-1 if r.randf() < 0.22 else notes[r.randi() % notes.size()], r.randf() < 0.3])
	pattern[0] = [29, true]
	for bar in 16:
		for st in [0, 4, 8, 12]:
			s.put(kick, bar, st, 0.9)
		if bar >= 2:
			for st in [4, 12]:
				s.put(clap, bar, st, 0.45)
		for st in 16:
			if st % 4 == 2:
				s.put(ohat, bar, st, 0.2)
			elif bar >= 1:
				s.put(hat, bar, st, 0.07)
		var cut := 260.0 + 1600.0 * (0.5 - 0.5 * cos(TAU * bar / 16.0))
		var bucket := int(cut / 120.0)
		for st in 16:
			var ev: Array = pattern[st]
			var m: int = ev[0]
			if bar % 4 == 3 and st >= 12:
				m = [41, 39, 36, 34][st - 12]
			if m < 0:
				continue
			var acc: bool = ev[1]
			var c := bucket * 120.0
			var bs := s.cached("acid%d_%d_%s" % [m, bucket, acc], func() -> PackedFloat32Array:
				return Synth.saw(Synth.hz(m), s.secs(1.1), c, 2200.0 if acc else 700.0, 11.0))
			s.put(bs, bar, st, 0.55 if acc else 0.4)
	var stab := Synth.make(0.35)
	for m: int in [53, 56, 60, 63]:
		Synth.mix(stab, Synth.saw(Synth.hz(m), 0.35, 1800.0, 1500.0, 10.0), 0, 0.3, false)
	for bar in 16:
		if (bar / 4) % 2 == 1:
			s.put(stab, bar, 3, 0.4)
			s.put(stab, bar, 10, 0.32)
	var drone := Synth.pad(_hzs([53, 56, 60]), s.secs(128) + 0.5, 900.0, 1.5)
	s.put(drone, 8, 0, 0.22)
	Synth.echo(s.b, s.secs(3), 0.3, 0.2)
	Synth.normalize(s.b, 0.85)
	return s.b


## Bozkır Radyo — Hicaz makamında (Re) aksak 9/8 (2+2+2+3): darbuka, saz, ney.
static func anatolian() -> PackedFloat32Array:
	var s := Song.new(60.0 / 280.0, 9, 16, 35103)
	var r := s.rng
	var dum := Synth.darbuka(r, "dum")
	var tek := Synth.darbuka(r, "tek")
	var ka := Synth.darbuka(r, "ka")
	var def := Synth.kick(r, 0.6, 62.0)
	for bar in 16:
		s.put(def, bar, 0, 0.35)
		s.put(dum, bar, 0, 0.7)
		s.put(tek, bar, 2, 0.5)
		s.put(ka, bar, 3, 0.25)
		s.put(tek, bar, 4, 0.45)
		s.put(dum, bar, 6, 0.6)
		s.put(tek, bar, 7, 0.45)
		s.put(ka, bar, 8, 0.35)
		if bar % 4 == 3:
			for st in [5.0, 5.5, 7.5, 8.0, 8.5]:
				s.put(ka, bar, st, 0.3)
		elif r.randf() < 0.5:
			s.put(ka, bar, 1, 0.2)
	# Hicaz: Re Mi♭ Fa♯ Sol La Si♭ Do
	var scale := []
	for m in range(57, 81):
		if posmod(m - 62, 12) in [0, 1, 4, 5, 7, 8, 10]:
			scale.append(m)
	var chords := [[62, 66, 69], [60, 63, 67], [55, 58, 62], [62, 66, 69]]
	var roots := [38, 36, 43, 38]
	for ci in 8:
		var root: int = roots[ci % 4]
		for bar in [ci * 2, ci * 2 + 1]:
			for st in [0, 2, 4, 6]:
				var m := root + (7 if st == 4 else 0)
				var bp := s.cached("bp%d" % m, func() -> PackedFloat32Array: return Synth.pluck(r, Synth.hz(m), 0.6, 0.4, 0.995))
				s.put(bp, bar, st, 0.45)
		var drone := s.cached("dr%d" % root, func() -> PackedFloat32Array: return Synth.pad(_hzs([root + 12, root + 19]), s.secs(18) + 0.5, 700.0, 0.6))
		s.put(drone, ci * 2, 0, 0.18)
	# saz: iki ölçülük motif, uzun notalarda tremolo (hızlı tekrar)
	var rhythm := [[0, 2], [2, 1], [3, 1], [4, 2], [6, 3], [9, 1], [10, 1], [11, 2], [13, 2], [15, 3]]
	var saz := func(m: int, secs: float) -> PackedFloat32Array:
		var out := Synth.pluck(r, Synth.hz(m), secs + 0.5, 0.75, 0.997)
		var steps := int(secs / s.secs(0.5))
		for k in range(1, steps):
			Synth.mix(out, Synth.pluck(r, Synth.hz(m), 0.3, 0.75, 0.995), int(k * s.step * 0.5), 0.45, false)
		return out
	var all_chords := []
	for ci in 8:
		all_chords.append(chords[ci % 4])
	_melody(s, 0, 2, all_chords, scale, rhythm, saz, 0.42)
	# ney: ikinci yarıda uzun, titreşimli notalar
	var ney_r := [[0, 6], [6, 3], [9, 5], [14, 4]]
	var ney := func(m: int, secs: float) -> PackedFloat32Array: return Synth.flute(r, Synth.hz(m), secs + 0.2)
	_melody(s, 8, 2, all_chords.slice(4, 8), scale, ney_r, ney, 0.3)
	Synth.echo(s.b, 0.21, 0.25, 0.18)
	Synth.normalize(s.b, 0.85)
	return s.b


## Kovalamaca — 140 bpm, Re minör, gergin yaylı ostinato ve tomlar.
static func chase() -> PackedFloat32Array:
	var s := Song.new(60.0 / 140.0 / 4.0, 16, 8, 14099)
	var r := s.rng
	var kick := Synth.kick(r, 1.1, 48.0)
	var snare := Synth.snare(r, 190.0, 11.0)
	var hat := Synth.hat(r, 120.0)
	var toms := [Synth.tom(r, 160.0), Synth.tom(r, 130.0), Synth.tom(r, 105.0), Synth.tom(r, 85.0)]
	var roots := [50, 46, 48, 45]
	var osti := [0, 0, 12, 0, 3, 0, 12, 0, 1, 0, 12, 0, -1, 0, 12, 0]
	for bar in 8:
		for st in [0, 3, 8, 10]:
			s.put(kick, bar, st, 0.85)
		for st in [4, 12]:
			s.put(snare, bar, st, 0.55)
		for st in 16:
			s.put(hat, bar, st, 0.08 if st % 2 else 0.12)
		if bar % 4 == 3:
			for k in 4:
				s.put(toms[k], bar, 12 + k, 0.6)
		var root: int = roots[(bar / 2) % 4]
		for st in 16:
			var m: int = root + osti[st]
			var n := s.cached("o%d" % m, func() -> PackedFloat32Array: return Synth.saw(Synth.hz(m), 0.16, 1400.0, 900.0, 16.0))
			s.put(n, bar, st, 0.3)
		if bar % 2 == 0:
			var br := s.cached("br%d" % root, func() -> PackedFloat32Array: return Synth.pad(_hzs([root - 12, root - 5]), s.secs(28), 700.0, 0.03))
			s.put(br, bar, 0, 0.45)
	Synth.normalize(s.b, 0.85)
	return s.b


# ================================================================ SOKAK MÜZİSYENLERİ

const STREET := ["sokak_gitar", "sokak_saz"]


static func street(name: String) -> PackedFloat32Array:
	return sokak_gitar() if name == "sokak_gitar" else sokak_saz()


## Sokak gitarı — 3/4, 108 bpm, Re majör: parmakla çalınan eşlik ve üstünde sakin bir ezgi.
static func sokak_gitar() -> PackedFloat32Array:
	var s := Song.new(60.0 / 108.0 / 2.0, 6, 16, 77120)
	var r := s.rng
	var chords := [[50, 57, 62, 66], [47, 54, 59, 62], [43, 55, 59, 62], [45, 57, 61, 64]]
	var all := []
	for ci in 8:
		var c: Array = chords[ci % 4]
		all.append([c[1], c[2], c[3]])
		for bar in [ci * 2, ci * 2 + 1]:
			for k in 6:
				var m: int = c[[0, 1, 2, 3, 2, 1][k]]
				var n := s.cached("g%d" % m, func() -> PackedFloat32Array: return Synth.pluck(r, Synth.hz(m), 1.3, 0.45, 0.996))
				s.put(n, bar, k, 0.5 if k == 0 else 0.3)
	var scale := []
	for m in range(66, 84):
		if posmod(m - 62, 12) in [0, 2, 4, 7, 9]:
			scale.append(m)
	var voice := func(m: int, secs: float) -> PackedFloat32Array: return Synth.pluck(r, Synth.hz(m), secs + 0.9, 0.7, 0.997)
	_melody(s, 0, 2, all, scale, [[0, 3], [3, 1], [4, 2], [6, 2], [8, 1], [9, 3]], voice, 0.5)
	Synth.echo(s.b, 0.16, 0.2, 0.15)
	Synth.normalize(s.b, 0.8)
	return s.b


## Sokak sazı — 9/8 (2+2+2+3), Hicaz: tek saz, gövdeye vurulan ritim.
static func sokak_saz() -> PackedFloat32Array:
	var s := Song.new(60.0 / 250.0, 9, 16, 40517)
	var r := s.rng
	var ka := Synth.darbuka(r, "ka")
	for bar in 16:
		for st in [0, 2, 4, 6]:
			var dm := s.cached("dem", func() -> PackedFloat32Array: return Synth.pluck(r, Synth.hz(50), 0.8, 0.5, 0.996))
			s.put(dm, bar, st, 0.4 if st == 0 else 0.22)
		s.put(ka, bar, 8, 0.18)
	var scale := []
	for m in range(61, 80):
		if posmod(m - 62, 12) in [0, 1, 4, 5, 7, 8, 10]:
			scale.append(m)
	var voice := func(m: int, secs: float) -> PackedFloat32Array:
		var out := Synth.pluck(r, Synth.hz(m), secs + 0.5, 0.8, 0.997)
		for k in range(1, int(secs / s.secs(0.5))):
			Synth.mix(out, Synth.pluck(r, Synth.hz(m), 0.3, 0.8, 0.995), int(k * s.step * 0.5), 0.4, false)
		return out
	var tones := [[62, 66, 69], [62, 67, 70], [60, 63, 67], [62, 66, 69]]
	_melody(s, 0, 2, tones + tones, scale, [[0, 2], [2, 2], [4, 1], [5, 1], [6, 3], [9, 2], [11, 2], [13, 2], [15, 3]], voice, 0.55)
	Synth.normalize(s.b, 0.8)
	return s.b
