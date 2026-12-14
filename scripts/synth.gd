class_name Synth
extends RefCounted
## Ses dosyası kullanmadan ses üretmek için küçük bir sentez kitaplığı.
## Her fonksiyon 22050 Hz mono PackedFloat32Array döndürür; to_wav() bunu çalınabilir
## AudioStreamWAV'a çevirir. Fonksiyonlar saf (paylaşılan durum yok), arka plan iş
## parçacığında güvenle çalışır; gürültü için çağırana ait RandomNumberGenerator kullanılır.

const SR := 22050


static func hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


static func make(secs: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(maxi(1, int(secs * SR)))
	b.fill(0.0)
	return b


static func _lp_alpha(fc: float) -> float:
	return 1.0 - exp(-TAU * clampf(fc, 10.0, SR * 0.45) / SR)


# ---------------------------------------------------------------- davullar

static func kick(rng: RandomNumberGenerator, punch := 1.0, low := 45.0) -> PackedFloat32Array:
	var b := make(0.42)
	var ph := 0.0
	for i in b.size():
		var t := float(i) / SR
		ph += (low + 115.0 * exp(-t * 26.0)) / SR
		b[i] = sin(ph * TAU) * exp(-t * 6.5) * punch + (rng.randf() * 2.0 - 1.0) * exp(-t * 320.0) * 0.25
	return b


static func snare(rng: RandomNumberGenerator, tone := 185.0, decay := 13.0, noise_amt := 0.8) -> PackedFloat32Array:
	var b := make(minf(0.6, 7.0 / decay))
	var lp := 0.0
	for i in b.size():
		var t := float(i) / SR
		var n := rng.randf() * 2.0 - 1.0
		lp += (n - lp) * 0.3
		b[i] = (n - lp) * exp(-t * decay) * noise_amt + sin(TAU * tone * t) * exp(-t * 28.0) * 0.55
	return b


static func clap(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := make(0.35)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / SR
		var n := rng.randf() * 2.0 - 1.0
		lp += (n - lp) * 0.45
		var bp := n - lp
		var env := exp(-fmod(t, 0.011) * 260.0) if t < 0.033 else exp(-(t - 0.033) * 16.0)
		b[i] = bp * env * 0.9
	return b


static func hat(rng: RandomNumberGenerator, decay := 55.0) -> PackedFloat32Array:
	var b := make(minf(0.5, 6.0 / decay))
	var last := 0.0
	for i in b.size():
		var t := float(i) / SR
		var n := rng.randf() * 2.0 - 1.0
		b[i] = (n - last) * 0.5 * exp(-t * decay)
		last = n
	return b


static func tom(rng: RandomNumberGenerator, f: float) -> PackedFloat32Array:
	var b := make(0.45)
	var ph := 0.0
	for i in b.size():
		var t := float(i) / SR
		ph += f * (1.0 + 0.6 * exp(-t * 20.0)) / SR
		b[i] = sin(ph * TAU) * exp(-t * 8.0) + (rng.randf() * 2.0 - 1.0) * exp(-t * 90.0) * 0.15
	return b


## Darbuka: "düm" (pes, tok), "tek" (tiz, kuru), "ka" (daha yumuşak tek).
static func darbuka(rng: RandomNumberGenerator, kind: String) -> PackedFloat32Array:
	var b := make(0.4 if kind == "dum" else 0.12)
	var ph := 0.0
	var lp := 0.0
	for i in b.size():
		var t := float(i) / SR
		var n := rng.randf() * 2.0 - 1.0
		lp += (n - lp) * 0.5
		if kind == "dum":
			ph += (78.0 + 40.0 * exp(-t * 30.0)) / SR
			b[i] = sin(ph * TAU) * exp(-t * 7.0) + lp * exp(-t * 60.0) * 0.2
		else:
			var f := 640.0 if kind == "tek" else 520.0
			var g := 0.8 if kind == "tek" else 0.45
			b[i] = (sin(TAU * f * t) * 0.6 + (n - lp) * 0.8) * exp(-t * 45.0) * g
	return b


# ---------------------------------------------------------------- melodik sesler

## Karplus-Strong telli çalgı (saz / gitar benzeri).
static func pluck(rng: RandomNumberGenerator, freq: float, dur: float, bright := 0.6, damp := 0.996) -> PackedFloat32Array:
	var b := make(dur)
	var p := maxi(2, int(SR / freq))
	var ring := PackedFloat32Array()
	ring.resize(p)
	var lp := 0.0
	for k in p:
		var n := rng.randf() * 2.0 - 1.0
		lp += (n - lp) * bright
		ring[k] = lp
	var idx := 0
	for i in b.size():
		var a := ring[idx]
		var nx := idx + 1
		if nx >= p:
			nx = 0
		ring[idx] = (a + ring[nx]) * 0.5 * damp
		b[i] = a
		idx = nx
	_fade_tail(b, 0.03)
	return b


## FM elektrikli piyano (lo-fi akorları).
static func keys(freq: float, dur: float, index := 1.3) -> PackedFloat32Array:
	var b := make(dur)
	var w := TAU * freq / SR
	for i in b.size():
		var t := float(i) / SR
		var env := minf(t * 200.0, 1.0) * exp(-t * 1.6)
		var m := sin(w * i) * index * exp(-t * 3.0)
		b[i] = sin(w * i + m) * env * (1.0 + 0.12 * sin(TAU * 4.5 * t))
	_fade_tail(b, 0.05)
	return b


## Filtreli testere dalga: bas, asit bas, lead, kısa akor vuruşu.
## cutoff + env_amt * zarf, filtre kesimini belirler (iki kutuplu alçak geçiren).
static func saw(freq: float, dur: float, cutoff: float, env_amt := 0.0, decay := 3.0, vibrato := 0.0, attack := 0.004) -> PackedFloat32Array:
	var b := make(dur)
	var ph := 0.0
	var l1 := 0.0
	var l2 := 0.0
	var inc := freq / SR
	for i in b.size():
		var t := float(i) / SR
		var f := inc
		if vibrato > 0.0:
			f *= 1.0 + vibrato * sin(TAU * 5.5 * t) * minf(t * 3.0, 1.0)
		ph += f
		if ph >= 1.0:
			ph -= 1.0
		var x := ph * 2.0 - 1.0
		var env := exp(-t * decay)
		var a := _lp_alpha(cutoff + env_amt * env)
		l1 += (x - l1) * a
		l2 += (l1 - l2) * a
		b[i] = l2 * minf(t / attack, 1.0) * env
	_fade_tail(b, 0.02)
	return b


static func square(freq: float, dur: float, cutoff := 2500.0, decay := 8.0, duty := 0.5) -> PackedFloat32Array:
	var b := make(dur)
	var ph := 0.0
	var l1 := 0.0
	var a := _lp_alpha(cutoff)
	var inc := freq / SR
	for i in b.size():
		var t := float(i) / SR
		ph += inc
		if ph >= 1.0:
			ph -= 1.0
		var x := 1.0 if ph < duty else -1.0
		l1 += (x - l1) * a
		b[i] = l1 * minf(t * 300.0, 1.0) * exp(-t * decay)
	_fade_tail(b, 0.01)
	return b


## Yumuşak pad: her nota için iki hafif akort dışı testere, yavaş giriş/çıkış.
static func pad(freqs: Array, dur: float, cutoff := 1300.0, attack := 0.35) -> PackedFloat32Array:
	var b := make(dur)
	var n := b.size()
	var a := _lp_alpha(cutoff)
	var rel := int(0.5 * SR)
	for f: float in freqs:
		for det: float in [0.996, 1.004]:
			var inc := f * det / SR
			var ph := fmod(f * det * 0.013, 1.0)
			var l1 := 0.0
			for i in n:
				ph += inc
				if ph >= 1.0:
					ph -= 1.0
				l1 += (ph * 2.0 - 1.0 - l1) * a
				b[i] += l1
	var g := 0.5 / maxf(1.0, freqs.size())
	for i in n:
		var t := float(i) / SR
		b[i] *= g * minf(t / attack, 1.0) * clampf(float(n - i) / rel, 0.0, 1.0)
	return b


## Ney benzeri üflemeli: titreşimli sinüs + nefes gürültüsü.
static func flute(rng: RandomNumberGenerator, freq: float, dur: float) -> PackedFloat32Array:
	var b := make(dur)
	var ph := 0.0
	var lp := 0.0
	var n := b.size()
	for i in n:
		var t := float(i) / SR
		ph += freq * (1.0 + 0.006 * sin(TAU * 5.0 * t) * minf(t * 2.0, 1.0)) / SR
		var nz := rng.randf() * 2.0 - 1.0
		lp += (nz - lp) * 0.08
		var env := minf(t / 0.12, 1.0) * clampf(float(n - i) / (0.15 * SR), 0.0, 1.0)
		b[i] = (sin(ph * TAU) + sin(ph * TAU * 2.0) * 0.15 + lp * 0.9) * env * 0.6
	return b


## FM çan (arayüz sesleri).
static func bell(freq: float, dur: float, decay := 4.0) -> PackedFloat32Array:
	var b := make(dur)
	var w := TAU * freq / SR
	for i in b.size():
		var t := float(i) / SR
		b[i] = sin(w * i + sin(w * 3.5 * i) * 1.8 * exp(-t * 6.0)) * exp(-t * decay) * minf(t * 500.0, 1.0)
	return b


static func sine(freq: float, dur: float, decay := 3.0, sweep := 0.0) -> PackedFloat32Array:
	var b := make(dur)
	var ph := 0.0
	for i in b.size():
		var t := float(i) / SR
		ph += freq * (1.0 + sweep * t) / SR
		b[i] = sin(ph * TAU) * exp(-t * decay) * minf(t * 400.0, 1.0)
	_fade_tail(b, 0.01)
	return b


## Gürültü: renk 0 = beyaz, 1'e yaklaştıkça koyulaşır (kahverengi gürültü).
static func noise(rng: RandomNumberGenerator, dur: float, color: float, decay := 0.0) -> PackedFloat32Array:
	var b := make(dur)
	var lp := 0.0
	var a := 1.0 - color
	for i in b.size():
		lp += (rng.randf() * 2.0 - 1.0 - lp) * a
		b[i] = lp * (exp(-float(i) / SR * decay) if decay > 0.0 else 1.0)
	return b


# ---------------------------------------------------------------- karıştırma ve efektler

## src'yi dst'nin at noktasına ekler. wrap: döngü sonunu taşan kısım başa sarılır (kesintisiz döngü).
static func mix(dst: PackedFloat32Array, src: PackedFloat32Array, at: int, gain := 1.0, wrap := true) -> void:
	var n := dst.size()
	var m := src.size()
	at = posmod(at, n)
	var first := mini(m, n - at)
	for i in first:
		dst[at + i] += src[i] * gain
	if wrap and m > first:
		for i in mini(m - first, n):
			dst[i] += src[first + i] * gain


## Geri beslemeli yankı (döngü başına sarar).
static func echo(b: PackedFloat32Array, secs: float, feedback: float, wet: float) -> void:
	var n := b.size()
	var d := int(secs * SR)
	var tail := PackedFloat32Array()
	tail.resize(n)
	tail.fill(0.0)
	for pass_i in 2:
		for i in n:
			var j := i - d
			if j < 0:
				j += n
			tail[i] = b[j] + tail[j] * feedback
	for i in n:
		b[i] += tail[i] * wet


static func lowpass(b: PackedFloat32Array, fc: float) -> void:
	var a := _lp_alpha(fc)
	var l := b[b.size() - 1]
	for i in b.size():
		l += (b[i] - l) * a
		b[i] = l


static func highpass(b: PackedFloat32Array, fc: float) -> void:
	var a := _lp_alpha(fc)
	var l := 0.0
	for i in b.size():
		l += (b[i] - l) * a
		b[i] -= l


static func gain(b: PackedFloat32Array, g: float) -> void:
	for i in b.size():
		b[i] *= g


## Tepe değerini peak'e getirir, hafif yumuşak sınırlama uygular. [tepe, rms] döndürür.
static func normalize(b: PackedFloat32Array, peak := 0.85) -> Vector2:
	var mx := 0.0001
	for v in b:
		mx = maxf(mx, absf(v))
	var g := peak / mx
	var sq := 0.0
	for i in b.size():
		var v := b[i] * g
		b[i] = v
		sq += v * v
	return Vector2(mx, sqrt(sq / b.size()))


static func _fade_tail(b: PackedFloat32Array, secs: float) -> void:
	var n := b.size()
	var f := mini(int(secs * SR), n)
	for k in f:
		b[n - 1 - k] *= float(k) / f


## Döngünün sonunu başıyla çapraz geçişle birleştirir (döngü noktasında tık olmasın).
static func make_loopable(b: PackedFloat32Array, secs: float) -> PackedFloat32Array:
	var x := int(secs * SR)
	var n := b.size() - x
	var out := b.slice(0, n)
	for i in x:
		var k := float(i) / x
		out[i] = b[i] * sqrt(k) + b[n + i] * sqrt(1.0 - k)
	return out


## Çalınabilir akışa çevirir (16 bit PCM).
static func to_wav(b: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(b.size() * 2)
	for i in b.size():
		data.encode_s16(i * 2, int(clampf(b[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = b.size()
	return w
