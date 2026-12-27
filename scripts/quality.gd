class_name Quality
extends Node
## Görüntü kalitesi. Ayarlardan seçilir ya da "Otomatik"te kare hızına göre kendiliğinden düşürülür:
##  3 Yüksek: 4x kenar yumuşatma, ortam gölgesi, 180 m'ye dört parçalı gölge
##  2 Orta:   2x kenar yumuşatma, 120 m'ye iki parçalı gölge
##  1 Düşük:  kenar yumuşatma yok, 70 m gölge, %80 çözünürlük (en çok 864 satır), daha kısa görüş
##  0 En düşük: gölge ve parıltı da yok, %65 çözünürlük (en çok 600 satır)
## Otomatik yalnızca düşürür (her açılışta yeniden ölçer); kalite gidip gelmesin diye geri yükseltmez. Hız çok
## düşükse kademeleri tek tek denemez, yetecek olana doğrudan iner. Tek istisna: pencere odakta değilken indiyse
## odak dönünce eski kademeden yeniden ölçer (arkadaki pencereyi işletim sistemi yavaşlatmış olabilir).
## Düşük kademelerde 3B görüntünün satır sayısı da sınırlıdır: tam ekran 1080p ve 4K'da yük aynı kalır.
## Tarayıcıda gölge türü hep aynı kalır, yalnızca uzaklığı değişir: tür değişince bütün gölgelendiriciler
## yeniden derlenir ve oyun bir saniyeden uzun donar. Çözünürlük de düşürülmez: orada kazanç değil kayıp getirir.

const NAMES := ["En düşük", "Düşük", "Orta", "Yüksek"]
const AUTO := 4                  # ayardaki "Otomatik" değeri
const WINDOW := 2.0              # bir ölçümün süresi (gerçek sn)
const GAIN := [4.0, 2.4, 1.7, 1.0]   # kademenin Yüksek'e göre hızı (--perf-gorsel, dahili ekran kartı)
const MAX_LINES := [600.0, 864.0, 0.0, 0.0]   # 3B görüntünün en çok satırı (0: sınırsız)
const HITCH := 0.3               # bundan uzun kare takılma sayılır, ölçüm baştan başlar
const MAX_HITCHES := 4           # bu kadar takılmadan sonra uzun kareler de ölçülür: bilgisayar gerçekten yavaştır
const SCALE := [0.65, 0.8, 1.0, 1.0]
const VIEW := [0.55, 0.7, 0.9, 1.0]

static var inst: Quality

var sun: DirectionalLight3D
var env: Environment
var city: City
var level := 3
var auto := true
var enabled := true              # testlerde kapalı: hep Yüksek
var _t := -4.0                   # açılıştaki takılmalar ölçülmesin
var _n := 0
var _last := 0                   # önceki karenin anı (µs): oyun saati düşük hızda kırpılır, süreyi eksik gösterir
var _hitches := 0
var _focus_level := -1           # odak giderken geçerli olan kademe


func _ready() -> void:
	inst = self
	level = _start_level()
	get_window().size_changed.connect(_scale)
	refresh()


func _exit_tree() -> void:
	if inst == self:
		inst = null


## Ayar değişti: seçili kaliteyi uygular; Otomatik seçilince ölçüm baştan başlar.
func refresh() -> void:
	var want := clampi(int(Settings.inst.get_value("quality")), 0, AUTO) if enabled and Settings.inst else 3
	var was := auto
	auto = enabled and want == AUTO
	if not auto:
		level = want
	elif not was:
		level = _start_level()
		_restart()
	_apply()


## Bu hızın altında kademe düşer: 60 Hz'de 48, 30 Hz ekranda 24 kare/sn.
func _limit(l: int) -> float:
	var hz := DisplayServer.screen_get_refresh_rate()
	var cap := 60.0 if hz <= 0.0 else minf(hz, 60.0)
	return cap * 0.8 if l > 1 else cap * 0.5


## İşlemciyle bellek paylaşan dahili ekran kartında Yüksek'ten başlamak ilk saniyeleri kare kare geçirtir.
func _start_level() -> int:
	if not enabled or WebPort.compat():
		return 3
	var slow := [RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, RenderingDevice.DEVICE_TYPE_CPU]
	return 2 if RenderingServer.get_video_adapter_type() in slow else 3


func _restart() -> void:
	_t = -1.0
	_n = 0


## Ölçülen hıza göre inilecek kademe: tahmini hızı sınırı geçen en yüksek kademe, hiçbiri geçmezse en düşüğü.
func _target(fps: float) -> int:
	for l in range(level - 1, 0, -1):
		if fps * float(GAIN[l]) / float(GAIN[level]) >= _limit(l):
			return l
	return 0


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := (now - _last) / 1e6
	_last = now
	if not auto:
		return
	var focus := WebPort.on() or get_window().has_focus()
	if focus and _focus_level >= 0:
		if level < _focus_level:
			level = _focus_level
			_apply()
			_restart()
		_focus_level = -1
	elif not focus and _focus_level < 0:
		_focus_level = level
	if level == 0:
		return
	if get_tree().paused:  # menü
		_restart()
		return
	if dt > HITCH and _t >= 0.0 and _hitches < MAX_HITCHES:
		_hitches += 1
		_restart()
		return
	_t += minf(dt, 1.0)
	if _t < 0.0:
		return
	_n += 1
	if _t < WINDOW:
		return
	var fps := _n / _t
	_t = 0.0
	_n = 0
	_hitches = 0
	if fps < _limit(level):
		level = _target(fps)
		_restart()
		_apply()
		print("[kalite] %.0f kare/sn: %s" % [fps, NAMES[level]])


func _scale() -> void:
	var win := get_window()
	var k: float = SCALE[level]
	if MAX_LINES[level] > 0.0:
		k = minf(k, float(MAX_LINES[level]) / maxf(win.size.y, 1.0))
	win.scaling_3d_scale = 1.0 if WebPort.compat() else maxf(k, 0.25)


func _apply() -> void:
	var win := get_window()
	var web := WebPort.compat()
	win.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X if web else Viewport.MSAA_4X][level]
	_scale()
	env.ssao_enabled = level == 3
	env.glow_enabled = level > 0
	sun.shadow_enabled = (level > 0 or web) and (Settings.inst == null or bool(Settings.inst.get_value("shadows")))
	sun.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][2 if web else level]
	sun.directional_shadow_max_distance = [30.0 if web else 70.0, 70.0, 120.0, 180.0][level]
	RenderingServer.directional_shadow_atlas_set_size(4096 if level == 3 else 2048, true)
	if city:
		city.set_view_scale(VIEW[level])


## Ayarlar ekranındaki yazı: "Otomatik (Orta)".
static func label() -> String:
	var v := clampi(int(Settings.inst.get_value("quality")), 0, AUTO)
	if v < AUTO:
		return NAMES[v]
	return "Otomatik (%s)" % NAMES[inst.level] if inst else "Otomatik"
