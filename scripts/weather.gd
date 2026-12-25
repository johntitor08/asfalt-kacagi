class_name Weather
extends Node3D
## Hava durumu: açık, bulutlu, yağmurlu, sağanak (şimşekli) ve sisli.
## Durumlar oyun saatine göre birkaç saatte bir değişir; değerler yavaşça yeni duruma kayar.
## Değerler statik değişkenlerde tutulur, böylece araç fiziği, gün döngüsü, ortam sesi
## ve yapay zekâ başvuru taşımadan okuyabilir:
##  - cloud: bulut örtüsü (güneşi ve gökyüzünü karartır)
##  - rain: yağmur şiddeti (damlalar, ses, sis)
##  - fog: sis yoğunluğu
##  - wet: yolun ıslaklığı (yağmurla artar, yağmur dinince yavaşça kurur; tutuşu düşürür)
##  - flash: şimşek parlaması (kısa süre 1'e çıkar)
## Yol shader'ı "city_wet" ve "city_rain" global uniform'larını okur.

static var cloud := 0.0
static var rain := 0.0
static var fog := 0.0
static var wet := 0.0
static var flash := 0.0

const STATES := {
	"acik": {"name": "Açık", "cloud": 0.0, "rain": 0.0, "fog": 0.0},
	"bulutlu": {"name": "Bulutlu", "cloud": 0.65, "rain": 0.0, "fog": 0.06},
	"yagmur": {"name": "Yağmurlu", "cloud": 0.85, "rain": 0.55, "fog": 0.15},
	"saganak": {"name": "Sağanak", "cloud": 1.0, "rain": 1.0, "fog": 0.28},
	"sis": {"name": "Sisli", "cloud": 0.4, "rain": 0.0, "fog": 1.0},
}
## Bir durumdan sonra gelebilecekler ve ağırlıkları.
const NEXT := {
	"acik": {"acik": 2.0, "bulutlu": 3.0, "sis": 0.6},
	"bulutlu": {"acik": 2.0, "yagmur": 2.5, "bulutlu": 0.6},
	"yagmur": {"bulutlu": 2.0, "saganak": 1.2, "yagmur": 0.6},
	"saganak": {"yagmur": 1.0},
	"sis": {"acik": 1.5, "bulutlu": 1.0},
}
const CHANGE_MSG := {
	"yagmur": "Yağmur başladı. Yollar kayganlaşıyor.",
	"saganak": "Sağanak! Fren mesafesi uzar.",
	"sis": "Sis çöküyor.",
}
const BLEND_RATE := 0.8      # oyun saati başına değer değişimi (1,25 oyun saatinde tam geçiş)
const WET_RATE := 2.2        # yağmurda ıslanma hızı (oyun saati başına)
const DRY_RATE := 0.3        # kuruma hızı (gündüz, oyun saati başına)

var daynight: DayNightCycle
var hud: HUD
var state := "acik"
var next_in := 6.0           # bir sonraki değişime kalan oyun saati
var enabled := true          # false: hava değişmez (testler)

var _prev_hours := -1.0
var _rng := RandomNumberGenerator.new()
var _rain_fx: GPUParticles3D
var _rain_mat: StandardMaterial3D
var _bolt_t := 8.0
var _thunder_t := -1.0
var _thunder_db := 0.0
var _flash_t := 0.0


static func state_name(s: String) -> String:
	return String(STATES.get(s, STATES["acik"])["name"])


## Araç tutuşu çarpanı: kuru yolda 1, tamamen ıslakta 0,75.
static func grip_mult() -> float:
	return 1.0 - 0.25 * wet


## Trafiğin ve devriyenin seyir hızı çarpanı: ıslakta daha temkinli giderler.
static func ai_speed() -> float:
	return 1.0 - 0.2 * wet - 0.2 * fog


## Gün ışığını bastıran kasvet (lambalar ve farlar bununla erken yanar).
static func gloom() -> float:
	return clampf(0.5 * cloud * rain + 0.3 * fog, 0.0, 0.55)


func _ready() -> void:
	_rng.randomize()
	_build_rain()
	_apply_globals()


func _build_rain() -> void:
	_rain_fx = GPUParticles3D.new()
	_rain_fx.amount = 3200
	_rain_fx.lifetime = 0.85
	_rain_fx.preprocess = 0.85
	_rain_fx.local_coords = false
	_rain_fx.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 50, 60))
	_rain_fx.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(24.0, 1.0, 24.0)
	pm.direction = Vector3(0.1, -1.0, 0.04)
	pm.spread = 2.0
	pm.initial_velocity_min = 22.0
	pm.initial_velocity_max = 27.0
	pm.gravity = Vector3(0.0, -9.8, 0.0)
	_rain_fx.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.75)
	_rain_mat = StandardMaterial3D.new()
	_rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rain_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	_rain_mat.albedo_color = Color(0.78, 0.82, 0.9, 0.32)
	_rain_mat.disable_receive_shadows = true
	q.material = _rain_mat
	_rain_fx.draw_pass_1 = q
	_rain_fx.emitting = false
	add_child(_rain_fx)


## Durumu değiştirir. instant: değerler bir anda yeni duruma geçer (yükleme, test).
func set_state(s: String, instant := false, hours_left := -1.0) -> void:
	if not STATES.has(s):
		s = "acik"
	var changed := s != state
	state = s
	next_in = hours_left if hours_left > 0.0 else _rng.randf_range(3.0, 8.0)
	if instant:
		var t: Dictionary = STATES[s]
		cloud = t["cloud"]
		rain = t["rain"]
		fog = t["fog"]
		wet = clampf(rain * 1.6, 0.0, 1.0)
		flash = 0.0
		_apply_globals()
	elif changed and hud and CHANGE_MSG.has(s):
		hud.show_message(CHANGE_MSG[s])


func get_state() -> Dictionary:
	return {"durum": state, "kalan": next_in}


func load_state(d: Dictionary) -> void:
	set_state(String(d.get("durum", "acik")), true, float(d.get("kalan", -1.0)))


## Bir sonraki durumu seçer. Sabah erken saatlerde sis daha olası.
func pick_next(from: String, hours: float) -> String:
	var w: Dictionary = (NEXT[from] as Dictionary).duplicate()
	if hours >= 3.0 and hours < 8.0 and w.has("sis"):
		w["sis"] = float(w["sis"]) * 4.0
	var total := 0.0
	for k: String in w:
		total += float(w[k])
	var r := _rng.randf() * total
	for k: String in w:
		r -= float(w[k])
		if r <= 0.0:
			return k
	return from


## Oyun saatinin ilerlemesine göre havayı günceller (dh: geçen oyun saati).
func advance(dh: float) -> void:
	if enabled:
		next_in -= dh
		if next_in <= 0.0:
			var h := daynight.hours if daynight else 12.0
			set_state(pick_next(state, h))
	var t: Dictionary = STATES[state]
	var step := BLEND_RATE * dh
	cloud = move_toward(cloud, t["cloud"], step)
	rain = move_toward(rain, t["rain"], step)
	fog = move_toward(fog, t["fog"], step)
	if rain > 0.15:
		wet = minf(wet + WET_RATE * rain * dh, 1.0)
	else:
		var day := 1.0 - DayNightCycle.night
		wet = maxf(wet - DRY_RATE * (0.4 + 0.6 * day) * (1.0 - cloud * 0.5) * dh, 0.0)


func _process(delta: float) -> void:
	var h := daynight.hours if daynight else 12.0
	if _prev_hours >= 0.0:
		var dh := fposmod(h - _prev_hours, 24.0)
		if dh < 6.0:  # yükleme gibi büyük sıçramalar havayı karıştırmasın
			advance(dh)
	_prev_hours = h
	_update_lightning(delta)
	_apply_globals()
	_update_rain_fx()


func _update_lightning(delta: float) -> void:
	if _thunder_t >= 0.0:
		_thunder_t -= delta
		if _thunder_t < 0.0:
			Sfx.play("thunder", Vector3.INF, _thunder_db, _rng.randf_range(0.85, 1.1))
	if _flash_t > 0.0:
		_flash_t -= delta
		# iki kez çakan kısa parlama
		var u := 1.0 - _flash_t / 0.45
		flash = (1.0 - u) * (0.6 + 0.4 * sin(u * 30.0))
		flash = maxf(flash, 0.0)
	else:
		flash = 0.0
	if state == "saganak" and rain > 0.7:
		_bolt_t -= delta
		if _bolt_t <= 0.0:
			strike()


## Şimşek çaktırır; gök gürültüsü uzaklığa göre gecikmeli ve daha kısık gelir.
func strike() -> void:
	_bolt_t = _rng.randf_range(7.0, 20.0)
	_flash_t = 0.45
	var far := _rng.randf()
	_thunder_t = lerpf(0.3, 3.0, far)
	_thunder_db = lerpf(0.0, -9.0, far)


func _apply_globals() -> void:
	RenderingServer.global_shader_parameter_set("city_wet", wet)
	RenderingServer.global_shader_parameter_set("city_rain", rain)


func _update_rain_fx() -> void:
	var cam := get_viewport().get_camera_3d()
	var on := rain > 0.02 and Dive.view < 0.0 and Caves.deep < 0.1 and cam != null and cam.global_position.x < Lands.SNOW_X + 20.0  # Karçam'da kar yağar
	_rain_fx.emitting = on
	if not on:
		return
	_rain_fx.amount_ratio = clampf(rain, 0.05, 1.0)
	# kameranın biraz önünde ve üstünde yağdır: hızlı giderken de damlalar görünsün
	var ahead := -cam.global_basis.z
	ahead.y = 0.0
	_rain_fx.global_position = cam.global_position + ahead.normalized() * 8.0 + Vector3.UP * 14.0
	var light := lerpf(1.0, 0.4, DayNightCycle.night) + flash * 0.8
	_rain_mat.albedo_color = Color(0.78 * light, 0.82 * light, 0.9 * light, 0.22 + 0.14 * rain)


func is_raining() -> bool:
	return rain > 0.15
