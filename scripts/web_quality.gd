class_name WebQuality
extends Node
## Web sürümünde otomatik kalite: ilk saniyelerde kare hızı düşükse görüntüyü kademe kademe hafifletir.
##  1: kenar yumuşatma kapalı, tek parça yakın gölge   2: gölgeler de kapalı
## Yalnızca düşürür; gölgeler ayarlar ekranından yeniden açılabilir.

const WINDOW := 3.0              # bir ölçümün süresi (sn)
const LIMIT := [45.0, 25.0]      # bu kademeden aşağı inilen kare hızı

var sun: DirectionalLight3D
var level := 0
var _t := -2.0                   # açılıştaki takılmalar ölçülmesin
var _n := 0


func _process(delta: float) -> void:
	if delta > 0.3:              # sekme arka plandaydı ya da yükleme oldu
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
	if level < LIMIT.size() and fps < float(LIMIT[level]):
		level += 1
		_t = -1.0
		_apply()
		print("[web] %.0f kare/sn: goruntu kademesi %d" % [fps, level])


func _apply() -> void:
	if level == 1:
		get_window().msaa_3d = Viewport.MSAA_DISABLED
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 70.0
	elif level == 2:
		sun.shadow_enabled = false
