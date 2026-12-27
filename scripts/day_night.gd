class_name DayNightCycle
extends Node
## Oyun saatini ilerletir; güneşi/ayı, gökyüzünü, sisi ve ortam ışığını buna göre ayarlar.
## Gece değeri (0 = gündüz, 1 = tam gece) pencereler, lambalar ve farlar tarafından okunur:
##  - shader'lar "city_night" global uniform'u ile
##  - araçlar DayNightCycle.night statik değişkeni ile

static var night := 0.0

const DAY_MINUTES := 16.0  # 24 oyun saati = 16 gerçek dakika (1 oyun saati = 40 sn)
const SKIP_MULT := 40.0    # T basılıyken zaman çarpanı
const SKY_STEP := 0.008    # gökyüzü bu kadar oyun saatinde bir yenilenir (0,3 sn, güneş 0,13 derece)
const LAMP_LIGHTS := 14    # oyuncuya en yakın lambalara konan gerçek ışık sayısı

var hours := 17.0
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var city: City
var focus: Node3D
var rate := 1.0             # evdeyken zaman hızı (Home ayarlar; 0: durur)
var can_skip := true         # online oyunda saat sunucunundur

var every_frame := false     # fragman: değerleri her karede kendisi de değiştirir

var _applied := Vector4(-9, 0, 0, 0)   # son uygulanan saat, bulut, sis, yağmur
var _was_live := false
var _was_inside := false
var _lights: Array[OmniLight3D] = []
var _lamp_timer := 0.0


func _ready() -> void:
	for i in LAMP_LIGHTS:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.8, 0.52)
		l.omni_range = 17.0
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 70.0
		l.distance_fade_length = 30.0
		l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		l.visible = false
		add_child(l)
		_lights.append(l)
	_apply()


func skipping() -> bool:
	return can_skip and Input.is_action_pressed("time_skip")


func clock_text() -> String:
	var h := int(hours)
	var m := int((hours - h) * 60.0)
	return "%02d:%02d" % [h, m]


func _process(delta: float) -> void:
	var speed := 24.0 / (DAY_MINUTES * 60.0) * rate
	if skipping():
		speed *= SKIP_MULT
	hours = fmod(hours + delta * speed, 24.0)
	if _stale():
		_apply()
	_lamp_timer -= delta
	if _lamp_timer <= 0.0:
		_lamp_timer = 0.4
		_place_lamp_lights()


## Gökyüzünün rengi ya da güneşin yönü değişince motor yansıma haritasını baştan üretir; bunu her karede
## yapmak dahili ekran kartında kare başına 5-10 ms tutuyordu. Saat ve hava biraz ilerleyince yenilenir;
## hızlı değişen anlarda (şimşek, su altı, mağara, hortum) ve onlar biterken her karede.
func _stale() -> bool:
	var live := Weather.flash > 0.0 or Dive.view >= 0.0 or Caves.deep > 0.0 or Storm.dark >= 0.01
	var inside := is_instance_valid(focus) and focus.is_inside_tree() and focus.global_position.x < -2000.0
	var go := every_frame or live or _was_live or inside != _was_inside
	_was_live = live
	_was_inside = inside
	return go or absf(hours - _applied.x) >= SKY_STEP or absf(Weather.cloud - _applied.y) > 0.01 \
			or absf(Weather.fog - _applied.z) > 0.01 or absf(Weather.rain - _applied.w) > 0.01


func _apply() -> void:
	_applied = Vector4(hours, Weather.cloud, Weather.fog, Weather.rain)
	var h := sin((hours - 6.0) / 12.0 * PI)  # güneş yüksekliği: -1 gece yarısı, +1 öğle
	var day := smoothstep(-0.08, 0.3, h)
	var dusk := clampf(1.0 - absf(h) / 0.3, 0.0, 1.0)  # ufka yakınken turuncu
	var cl := Weather.cloud
	var fg := Weather.fog
	dusk *= 1.0 - cl * 0.8
	night = maxf(1.0 - smoothstep(-0.12, 0.15, h), Weather.gloom())
	RenderingServer.global_shader_parameter_set("city_night", night)
	if city:
		city.set_lamp_glow(night)

	if sun:
		var elev: float
		var az: float
		if h > -0.02:
			elev = 1.0 + maxf(h, 0.0) * 67.0
			az = lerpf(-100.0, 100.0, (hours - 6.0) / 12.0)
			sun.light_color = Color(1.0, 0.5, 0.25).lerp(Color(1.0, 0.95, 0.85), smoothstep(0.0, 0.45, h))
			sun.light_energy = 1.3 * day * (1.0 - 0.72 * cl) * (1.0 - 0.4 * fg)
			sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
		else:
			var mh := -h
			elev = 10.0 + mh * 45.0
			az = lerpf(-100.0, 100.0, fposmod(hours - 18.0, 24.0) / 12.0)
			sun.light_color = Color(0.55, 0.65, 1.0)
			sun.light_energy = 0.25 * smoothstep(0.0, 0.3, mh)
			sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY  # ay: gökyüzünde güneş diski çizme
		sun.light_specular = 1.0 - 0.9 * cl  # bulutun arkasındaki güneş ya da ay suda ve kaportada parlamaz
		sun.rotation_degrees = Vector3(-elev, az, 0.0)

	if sky_mat:
		var hor := Color(0.04, 0.05, 0.1).lerp(Color(0.72, 0.78, 0.86), day).lerp(Color(0.95, 0.55, 0.32), dusk * 0.8)
		var grey := Color(0.5, 0.53, 0.57) * lerpf(0.12, 1.0, day)
		hor = hor.lerp(grey, cl * 0.85).lerp(Color(0.72, 0.75, 0.8) * lerpf(0.15, 1.0, day), fg * 0.8)
		var top := Color(0.01, 0.015, 0.045).lerp(Color(0.22, 0.42, 0.78), day).lerp(grey * 0.85, cl * 0.9)
		var fl := Weather.flash
		sky_mat.sky_top_color = top.lerp(Color(0.75, 0.78, 0.95), fl * 0.7)
		hor = hor.lerp(Color(0.85, 0.87, 1.0), fl * 0.6)
		sky_mat.sky_horizon_color = hor
		sky_mat.ground_horizon_color = hor
		sky_mat.ground_bottom_color = Color(0.02, 0.02, 0.03).lerp(Color(0.3, 0.3, 0.32), day)

	if env:
		env.ambient_light_energy = lerpf(0.45, 0.75, day) * (1.0 - 0.15 * cl) + Weather.flash * 2.5
		env.ambient_light_color = Color(0.3, 0.35, 0.55).lerp(Color(0.62, 0.6, 0.58), day).lerp(Color(0.55, 0.58, 0.62), cl * 0.6)
		var fog_col := Color(0.05, 0.06, 0.1).lerp(Color(0.7, 0.76, 0.85), day).lerp(Color(0.8, 0.55, 0.4), dusk * 0.5)
		env.fog_light_color = fog_col.lerp(Color(0.6, 0.63, 0.67) * lerpf(0.12, 1.0, day), maxf(cl * 0.6, fg))
		env.fog_density = 0.0022 + Weather.rain * 0.005 + fg * fg * 0.02
		env.fog_sky_affect = 0.25 + 0.7 * maxf(fg, Weather.rain * 0.5)
		var glare := 1.0 - 0.28 * smoothstep(0.3, 0.9, h) * (1.0 - cl)  # açık öğlen kar, kumsal ve meydan beyaza kaçmasın
		if is_instance_valid(focus) and focus.is_inside_tree() and focus.global_position.x < -2000.0:  # ev ve soygun yeri: iç mekân
			glare = 1.0
		env.tonemap_exposure = 1.1 * glare
		if WebPort.compat():  # web çizim motoru gündüzü daha parlak, geceyi daha karanlık gösterir
			env.tonemap_exposure = lerpf(1.6, 0.95, day) * glare
			env.ambient_light_energy *= lerpf(1.5, 1.0, day)
		Dive.tint(env, sun, night)
		Caves.tint(env, sun)
	Storm.tint(env, sun, sky_mat)


func _place_lamp_lights() -> void:
	if night < 0.05 or city == null or not is_instance_valid(focus):
		for l in _lights:
			l.visible = false
		return
	var fp := focus.global_position
	var cand: Array = []
	var lamps := city.sea_lamps if fp.x > City.SEA_X - 25.0 else city.lamp_positions
	for p: Vector3 in lamps:
		var d := p.distance_squared_to(fp)
		if d < 110.0 * 110.0:
			cand.append([d, p])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	for i in LAMP_LIGHTS:
		var l := _lights[i]
		if i < cand.size():
			l.visible = true
			l.global_position = cand[i][1]
			l.light_energy = 2.2 * night
		else:
			l.visible = false
