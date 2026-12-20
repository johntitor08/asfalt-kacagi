class_name WebPort
## Tarayıcı sürümüne özgü ayarlar: ses bankası, arayüz ölçeği ve web'in ışık dengesi.

const BANK := "res://assets/ses_web/banka.res"
const ENGINE_HZ := 22050.0 / 270.0  # bankadaki motor döngüsünün temel frekansı

static var _bank: SoundBank


static func on() -> bool:
	return OS.has_feature("web")


static func compat() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


static func bank() -> SoundBank:
	if _bank == null and on() and ResourceLoader.exists(BANK):
		_bank = load(BANK)
	return _bank


## Çerçeve küçük olsa da arayüz 1600x900'e göre ölçeklenir, 3B görüntü gerçek çözünürlükte çizilir.
static func setup_window(w: Window) -> void:
	if not on():
		return
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	w.content_scale_size = Vector2i(1600, 900)
	w.msaa_3d = Viewport.MSAA_2X


## Tarayıcı, bir yüzeye ilk kez far ya da polis ışığı vurunca gölgelendiriciyi derler ve oyun bir saniye kadar
## donar. Görünmeyecek kadar sönük ışıkları açılışta, menü ekrandayken dener: donma oyunun ortasına kalmaz.
static func warm_lights(cam: Node3D) -> void:
	var tree := cam.get_tree()
	for k in 3:  # önce menü görünsün
		await tree.process_frame
	var t := Time.get_ticks_msec()
	var omni := OmniLight3D.new()
	omni.omni_range = 300.0
	var spot := SpotLight3D.new()
	spot.spot_range = 300.0
	spot.spot_angle = 85.0
	for l: Light3D in [omni, spot]:
		l.light_energy = 0.0005
		l.visible = false
		cam.add_child(l)
	for on: Array in [[true, false], [true, true], [false, true]]:
		omni.visible = on[0]
		spot.visible = on[1]
		for k in 2:
			await tree.process_frame
	omni.queue_free()
	spot.queue_free()
	print("[web] isiklar hazir: %d ms" % (Time.get_ticks_msec() - t))


## Bütün sesleri sıkıştırıp (QOA) bankaya yazar: godot --headless --path . -- --ses-bankasi
static func bake(sfx: Sfx, amb: Ambience) -> void:
	var b := SoundBank.new()
	for n: String in sfx.lib.keys():
		b.sfx[n] = (sfx.lib[n] as Array).map(func(w: AudioStreamWAV) -> AudioStreamWAV: return _pack(w))
	for n: String in amb.loops.keys():
		b.ambient[n] = _pack(_repeat(amb.loops[n], 4))
	b.music = {
		"synthwave": _pack(Synth.to_wav(MusicGen.synthwave(), true)),
		"lofi": _pack(Synth.to_wav(MusicGen.lofi(), true)),
		"techno": _pack(Synth.to_wav(MusicGen.techno(), true)),
		"anatolian": _pack(Synth.to_wav(MusicGen.anatolian(), true)),
		"chase": _pack(Synth.to_wav(MusicGen.chase(), true)),
	}
	for n: String in MusicGen.STREET:
		b.music[n] = _pack(Synth.to_wav(MusicGen.street(n), true))
	b.engine = {"motor": _pack(_repeat(_engine_loop(), 80)), "siren": _pack(_repeat(_siren_loop(), 12))}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BANK.get_base_dir()))
	var err := ResourceSaver.save(b, BANK, ResourceSaver.FLAG_COMPRESS)
	var size := FileAccess.open(BANK, FileAccess.READ).get_length() if err == OK else 0
	print("[web] ses bankasi: hata=%d, %.1f MB, %d efekt, %d parca" % [err, size / 1048576.0, b.sfx.size(), b.music.size()])


## Tarayıcıda döngü her turda yeniden başlatılır ve arada ufak bir boşluk duyulur: turu uzatarak seyrekleştirir.
static func _repeat(w: AudioStreamWAV, times: int) -> AudioStreamWAV:
	var o: AudioStreamWAV = w.duplicate()
	var d := PackedByteArray()
	for k in times:
		d.append_array(w.data)
	o.data = d
	o.loop_end = w.loop_end * times
	return o


static func _pack(w: AudioStreamWAV) -> AudioStreamWAV:
	var loop := w.loop_mode == AudioStreamWAV.LOOP_FORWARD
	var frames := w.loop_end
	var o := AudioStreamWAV.load_from_buffer(_riff(w), {"compress/mode": 2})
	if loop:
		o.loop_mode = AudioStreamWAV.LOOP_FORWARD
		o.loop_begin = 0
		o.loop_end = frames
	return o


## 16 bit mono WAV dosyası (başlık + veri).
static func _riff(w: AudioStreamWAV) -> PackedByteArray:
	var n := w.data.size()
	var h := PackedByteArray()
	h.resize(44)
	for k: Array in [[0, "RIFF"], [8, "WAVE"], [12, "fmt "], [36, "data"]]:
		var s := String(k[1]).to_ascii_buffer()
		for i in 4:
			h[int(k[0]) + i] = s[i]
	h.encode_u32(4, 36 + n)
	h.encode_u32(16, 16)
	h.encode_u16(20, 1)
	h.encode_u16(22, 1)
	h.encode_u32(24, w.mix_rate)
	h.encode_u32(28, w.mix_rate * 2)
	h.encode_u16(32, 2)
	h.encode_u16(34, 16)
	h.encode_u32(40, n)
	h.append_array(w.data)
	return h


## CarAudio'nun canlı ürettiği motor dalgasının döngüsü (perdesi pitch_scale ile değişir).
static func _engine_loop() -> AudioStreamWAV:
	var b := PackedFloat32Array()
	b.resize(540 * 20)
	var lp := 0.0
	for turn in 2:  # ilk tur süzgeci oturtur: döngü noktasında tık olmasın
		for i in b.size():
			var p := fmod(i / 270.0, 1.0)
			var p2 := fmod(i / 540.0, 1.0)
			lp += ((p * 2.0 - 1.0) * 0.6 + (1.0 if p2 < 0.5 else -1.0) * 0.4 - lp) * 0.18
			b[i] = lp
	var w := Synth.to_wav(b, true)
	w.mix_rate = 22050
	return w


static func _siren_loop() -> AudioStreamWAV:
	var b := PackedFloat32Array()
	b.resize(63000)
	var ph := 0.0
	for i in b.size():
		ph = fmod(ph + (650.0 + 450.0 * (0.5 + 0.5 * sin(TAU * i / 63000.0))) / 22050.0, 1.0)
		b[i] = sin(ph * TAU) * 0.9
	var w := Synth.to_wav(b, true)
	w.mix_rate = 22050
	return w
