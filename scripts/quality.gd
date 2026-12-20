class_name Quality
extends Node
## Görüntü kalitesi. Ayarlardan seçilir ya da "Otomatik"te kare hızına göre kendiliğinden düşürülür:
##  3 Yüksek: 4x kenar yumuşatma, ortam gölgesi, 180 m'ye dört parçalı gölge
##  2 Orta:   2x kenar yumuşatma, 120 m'ye iki parçalı gölge
##  1 Düşük:  kenar yumuşatma yok, 70 m gölge, %80 çözünürlük, daha kısa görüş
##  0 En düşük: gölge ve parıltı da yok, %65 çözünürlük
## Otomatik yalnızca düşürür (her açılışta yeniden ölçer); kalite gidip gelmesin diye geri yükseltmez.
## Tarayıcıda gölge türü hep aynı kalır, yalnızca uzaklığı değişir: tür değişince bütün gölgelendiriciler
## yeniden derlenir ve oyun bir saniyeden uzun donar. Çözünürlük de düşürülmez: orada kazanç değil kayıp getirir.

const NAMES := ["En düşük", "Düşük", "Orta", "Yüksek"]
const AUTO := 4                  # ayardaki "Otomatik" değeri
const WINDOW := 3.0              # bir ölçümün süresi (sn)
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


func _ready() -> void:
	inst = self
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
		level = 3
		_t = -1.0
		_n = 0
	_apply()


## Bu hızın altında kademe düşer: 60 Hz'de 48, 30 Hz ekranda 24 kare/sn.
func _limit() -> float:
	var hz := DisplayServer.screen_get_refresh_rate()
	var cap := 60.0 if hz <= 0.0 else minf(hz, 60.0)
	return cap * 0.8 if level > 1 else cap * 0.5


func _process(delta: float) -> void:
	if not auto or level == 0:
		return
	if delta > 0.3 or get_tree().paused or (not WebPort.on() and not get_window().has_focus()):  # yükleme, menü ya da arka plan
		_t = -1.0
		_n = 0
		return
	_t += delta
	if _t < 0.0:
		return
	_n += 1
	if _t < WINDOW:
		return
	var fps := _n / _t
	_t = 0.0
	_n = 0
	if fps < _limit():
		level -= 1
		_t = -1.0
		_apply()
		print("[kalite] %.0f kare/sn: %s" % [fps, NAMES[level]])


func _apply() -> void:
	var win := get_window()
	var web := WebPort.compat()
	win.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X if web else Viewport.MSAA_4X][level]
	win.scaling_3d_scale = 1.0 if web else SCALE[level]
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
