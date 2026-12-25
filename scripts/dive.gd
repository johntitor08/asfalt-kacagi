class_name Dive
extends Node3D
## Dalış (Derin Mavi): yüzerken E ile dalınır, Boşluk yükseltir, C alçaltır, baktığın yöne yüzersin.
##  - Takımsız nefes 25 sn'dir. İstasyondan alınan takım (tüp, palet, zıpkın) uzun kalmanı sağlar; hızlı yüzmek
##    havayı çabuk bitirir. Hava biterse boğulmaya başlarsın. Yüzeye çıkınca dolar.
##  - Dipte: her dalışta yenilenen istiridyeler (inci), sekiz amfora ve batıkta kaptanın kasası (birer kez).
##  - Köpekbalıkları (Shark) batığın çevresindedir; sol tıkla atılan zıpkın kaçırır.
##  - Dalgıcı polis göremez.
## Yüzme hareketi OnFoot'ta, dip DiveSite'tadır. Kamera suyun altındayken sis, ışık ve sesler değişir.

const COLOR := Color(0.25, 0.75, 1.0)
const BREATH := 25.0
const TANK := 150.0
const BIG_TANK := 270.0
const GEAR_PAY := 1200
const BIG_PAY := 2800
const FAST_USE := 1.7            # hızlı yüzerken havanın azalma çarpanı
const CHOKE := 11.0              # havasızken saniyede can kaybı
const REFILL := 45.0             # yüzeyde saniyede dolan hava
const GRAB := 2.1
const AMPHORA_PAY := 500
const AMPHORA_ALL := 5000
const SAFE_PAY := 7500
const SAFE_TIME := 4.0
const OYSTERS := 14
const OYSTER_REFILL := 240.0
const BLACK := 0.08
const EMPTY := 0.22
const BOLT_SPEED := 26.0
const RELOAD := 1.3
## Amforaların yeri (C'ye göre x, z) ve yan yatıklığı.
const AMPHORAS := [Vector3(-46, 24.5, 1), Vector3(-36, 30, 0), Vector3(-52, 26, 1), Vector3(-16, 18, 1), Vector3(52, -12, 0),
	Vector3(24, 44, 1), Vector3(-20, -44, 1), Vector3(38, -44, 0)]

static var view := -1.0          # kameranın derinliği (m); -1: su üstünde

var game: Game
var sea: Sea
var site: DiveSite
var enabled := true
var gear := 0                    # 0 yok, 1 takım, 2 büyük tüplü takım
var air := BREATH
var found: Array = []            # alınan amforaların dizinleri
var safe_open := false
var prompt := ""
var hunter: Shark
var calm := 30.0
var sharks: Array[Shark] = []
var rng := RandomNumberGenerator.new()
var marker: WorldMarker
var last_pearl := -1             # testler için: son istiridyeden çıkan para (0 boş)
var _amph: Array[Node3D] = []
var _oysters: Array = []         # {node, lid, pearl, t}
var _safe: Node3D
var _hold := 0.0
var _walker: OnFoot
var _worn: OnFoot
var _gun: Node3D
var _bolts: Array = []           # {node, vel, t}
var _reload := 0.0
var _breath_t := 0.0
var _beep_t := 0.0
var _dirty := false
var _told := false
var _down_for := 0.0
var _deepest := 0.0
var _live := false
var _surface: MeshInstance3D
var _surface_mat: ShaderMaterial
var _snow: CPUParticles3D
var _bubbles: CPUParticles3D
var _lamp: SpotLight3D
var _filters: Array[AudioEffect] = []
var _muffled := false
var _layer: CanvasLayer
var _gauge: Gauge


func _ready() -> void:
	rng.randomize()
	site = game.city.dive_site
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 9.0
	marker.radius = 0.7
	marker.label_size = 0.014
	marker.label = "DALIŞ"
	marker.position = DiveSite.SHOP
	add_child(marker)
	_make_view()
	for bus: String in ["SFX", "Ambient", "Music"]:
		var i := AudioServer.get_bus_index(bus)
		if i < 0:
			continue
		var f := AudioEffectLowPassFilter.new()
		f.cutoff_hz = 1500.0 if bus == "SFX" else 420.0
		AudioServer.add_bus_effect(i, f)
		AudioServer.set_bus_effect_enabled(i, AudioServer.get_bus_effect_count(i) - 1, false)
		_filters.append(f)
	_layer = CanvasLayer.new()
	_layer.layer = 3
	add_child(_layer)
	_gauge = Gauge.new()
	_gauge.d = self
	_gauge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_gauge)


func _exit_tree() -> void:
	view = -1.0
	_muffle(false)


func _make_view() -> void:
	_surface = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(260, 260)
	_surface_mat = ShaderMaterial.new()
	_surface_mat.shader = preload("res://shaders/su_yuzu.gdshader")
	pm.material = _surface_mat
	_surface.mesh = pm
	_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_surface.visible = false
	add_child(_surface)
	_snow = CPUParticles3D.new()
	_snow.amount = 150
	_snow.lifetime = 7.0
	_snow.preprocess = 6.0
	_snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_snow.emission_box_extents = Vector3(11, 7, 11)
	_snow.direction = Vector3(1, -0.3, 0.4)
	_snow.spread = 60.0
	_snow.initial_velocity_min = 0.05
	_snow.initial_velocity_max = 0.3
	_snow.gravity = Vector3.ZERO
	_snow.scale_amount_min = 0.5
	_snow.mesh = _dot(0.045, Color(0.85, 1.0, 0.95, 0.4))
	_snow.visible = false
	add_child(_snow)
	_bubbles = CPUParticles3D.new()
	_bubbles.amount = 14
	_bubbles.lifetime = 2.6
	_bubbles.one_shot = true
	_bubbles.explosiveness = 0.55
	_bubbles.local_coords = false
	_bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_bubbles.emission_sphere_radius = 0.12
	_bubbles.direction = Vector3.UP
	_bubbles.spread = 25.0
	_bubbles.initial_velocity_min = 0.7
	_bubbles.initial_velocity_max = 1.5
	_bubbles.gravity = Vector3(0, 0.9, 0)
	_bubbles.scale_amount_min = 0.35
	_bubbles.scale_amount_max = 1.3
	var sm := SphereMesh.new()
	sm.radius = 0.035
	sm.height = 0.06
	sm.radial_segments = 8
	sm.rings = 4
	var bm := StandardMaterial3D.new()
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_color = Color(0.8, 0.97, 1.0, 0.3)
	bm.roughness = 0.1
	bm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA  # kameranın dibinde görünmesin
	bm.distance_fade_min_distance = 0.6
	bm.distance_fade_max_distance = 2.4
	sm.material = bm
	_bubbles.mesh = sm
	_bubbles.emitting = false
	add_child(_bubbles)
	_lamp = SpotLight3D.new()
	_lamp.spot_range = 24.0
	_lamp.spot_angle = 30.0
	_lamp.light_color = Color(0.92, 1.0, 0.96)
	_lamp.visible = false
	add_child(_lamp)
	for n: Node3D in [_surface, _snow, _bubbles, _lamp]:
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


static func _dot(size: float, c: Color) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.albedo_texture = BoatRig.soft_dot()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	q.material = m
	return q


# ---------------------------------------------------------------- ortam

## DayNightCycle her karede çağırır: kamera suyun altındaysa sis, ışık ve renkler denizin olur.
static func tint(env: Environment, sun: DirectionalLight3D, night: float) -> void:
	if view < 0.0:
		return
	var day := 1.0 - night
	var k := exp(-view * 0.055)
	var web := WebPort.compat()
	env.fog_light_color = Color(0.012, 0.1, 0.17).lerp(Color(0.05, 0.38, 0.45), k) * lerpf(0.14, 1.0, day)
	env.fog_density = lerpf(0.046, 0.034, k)
	env.fog_sky_affect = 1.0
	env.ambient_light_color = Color(0.4, 0.68, 0.78)
	env.ambient_light_energy = lerpf(0.55, 1.05, k) * lerpf(0.35, 1.0, day) * (1.7 if web else 1.0)
	env.tonemap_exposure = 1.3 if web else 1.15
	if sun:
		sun.light_energy *= lerpf(0.35, 0.8, k)
		sun.light_color = sun.light_color.lerp(Color(0.45, 0.9, 0.95), 0.6)
	DiveSite.set_sun(day * (0.75 if web else 1.0))


func _muffle(on: bool) -> void:
	if on == _muffled:
		return
	_muffled = on
	for bus: String in ["SFX", "Ambient", "Music"]:
		var i := AudioServer.get_bus_index(bus)
		for k in (AudioServer.get_bus_effect_count(i) if i >= 0 else 0):
			if _filters.has(AudioServer.get_bus_effect(i, k)):
				AudioServer.set_bus_effect_enabled(i, k, on)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var p := cam.global_position if cam else Vector3.ZERO
	var wet := cam != null and p.y < -0.05 and site.ready_now and DiveSite.PIT.grow(20.0).has_point(Vector2(p.x, p.z))
	view = -p.y if wet else -1.0
	site.under.visible = wet
	_surface.visible = wet
	_snow.visible = wet
	_snow.emitting = wet
	_muffle(wet)
	for s in sharks:
		s.visible = wet
	if wet:
		var day := 1.0 - DayNightCycle.night
		_surface.position = Vector3(p.x, -0.04, p.z)
		_snow.position = p
		_surface_mat.set_shader_parameter("gok", Color(0.05, 0.1, 0.18).lerp(Color(0.62, 0.92, 0.96), day))
		_surface_mat.set_shader_parameter("deniz", Color(0.006, 0.04, 0.07).lerp(Color(0.05, 0.36, 0.44), day))
	var w := diver()
	var dark := clampf(maxf(DayNightCycle.night * 1.2, depth() / 26.0) , 0.0, 1.0)
	_lamp.visible = wet and w != null and gear > 0 and dark > 0.25
	if _lamp.visible:
		_lamp.light_energy = 5.0 * smoothstep(0.2, 0.9, dark)
		var ray := game.camera.aim_ray()
		_lamp.global_transform = Transform3D(Basis.looking_at(ray[1], Vector3.UP if absf(ray[1].y) < 0.98 else Vector3.RIGHT), center() + ray[1] * 0.4 + Vector3.UP * 0.25)
	if wet:
		site.animate(delta, center() if w else Vector3(0, 900, 0))
	_layer.visible = game.hud.visible and game.game_state == "play"
	_gauge.visible = w != null
	if w != null:
		_gauge.queue_redraw()


# ---------------------------------------------------------------- durum

func diver() -> OnFoot:
	return _walker if is_instance_valid(_walker) and _walker.diving and not _walker.is_destroyed else null


func center() -> Vector3:
	return _walker.global_position + Vector3.UP * 0.9 if is_instance_valid(_walker) else Vector3(0, 900, 0)


func depth() -> float:
	return maxf(-center().y, 0.0) if diver() != null else 0.0


func capacity() -> float:
	return [BREATH, TANK, BIG_TANK][gear]


## Yüzerken burada dalınabilir mi?
func can_dive(w: OnFoot) -> bool:
	return w.swimming and not w.diving and not w.is_destroyed and DiveSite.inside(w.global_position)


func begin(w: OnFoot) -> void:
	site.wake(true)
	_wake_life()
	w.start_dive()
	_down_for = 0.0
	_deepest = 0.0
	calm = maxf(calm, rng.randf_range(14.0, 22.0))
	BoatRig.splash(game, Vector3(w.global_position.x, 0.1, w.global_position.z), 1.2)
	Sfx.play("bubble", Vector3.INF, -6.0)
	game.stats["dalis"] = int(game.stats.get("dalis", 0)) + 1
	if not _told:
		_told = true
		game.hud.show_message("Baktığın yöne yüzersin. Boşluk: yüksel, C: alçal, Shift: hızlı yüz (havayı çabuk bitirir).")
	elif gear == 0:
		game.hud.show_message("Nefesini tutuyorsun: %d saniyen var. Dalış takımı istasyonda." % int(BREATH))
	print("[dalis] daldi, hava %.0f" % air)


# ---------------------------------------------------------------- dipteki şeyler

func _wake_life() -> void:
	if _live:
		return
	_live = true
	for i in AMPHORAS.size():
		var a: Vector3 = AMPHORAS[i]
		var n := DiveSite.spawn("amfora")
		n.transform = Transform3D(Basis(Vector3.UP, i * 1.3) * Basis(Vector3.RIGHT, 1.35 if a.z > 0.0 else 0.18), DiveSite.on_floor(a.x, a.y) + Vector3(0, 0.22 if a.z > 0.0 else -0.05, 0))
		add_child(n)
		n.visible = not found.has(i)
		_amph.append(n)
	var r := RandomNumberGenerator.new()
	r.seed = 9021
	while _oysters.size() < OYSTERS:
		var q := site._spot(r, 0.2, 0.8)
		var at := DiveSite.on_floor(q.x, q.y)
		var close := false
		for o: Dictionary in _oysters:
			close = close or (o.node as Node3D).position.distance_to(at) < 11.0
		if close or not _free(at):
			continue
		var n := DiveSite.spawn("istiridye")
		n.transform = Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * 1.25), at + Vector3(0, 0.2, 0))
		add_child(n)
		_oysters.append({"node": n, "lid": n.find_child("kapak", true, false), "pearl": n.find_child("inci", true, false), "t": 0.0})
	_safe = DiveSite.spawn("kasa")
	_safe.transform = site.safe_xf
	add_child(_safe)
	_show_safe()
	for k in 2:
		var s := Shark.new()
		s.dive = self
		add_child(s)
		s.start(k * PI + 0.8, 1.0 if k == 0 else -1.0)
		sharks.append(s)


func _free(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.9
	q.shape = sh
	q.transform.origin = at + Vector3.UP * 1.6
	q.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _show_safe() -> void:
	if _safe == null:
		return
	(_safe.find_child("kapak", true, false) as Node3D).rotation.y = -1.9 if safe_open else 0.0
	(_safe.find_child("ganimet", true, false) as Node3D).visible = not safe_open


func _open(o: Dictionary) -> void:
	o.t = OYSTER_REFILL
	create_tween().tween_property(o.lid, "rotation:x", 0.95, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var at := (o.node as Node3D).global_position
	Sfx.play("cup", at, 0.0, 0.7, 6.0)
	var q := rng.randf()
	(o.pearl as Node3D).visible = q >= EMPTY
	if q < EMPTY:
		last_pearl = 0
		game.hud.show_message("İstiridye boş çıktı.")
		return
	var black := q < EMPTY + BLACK
	last_pearl = 900 if black else rng.randi_range(9, 24) * 10
	(o.pearl as MeshInstance3D).material_override = _dark_pearl() if black else DiveSite.model_mat()
	_earn(last_pearl)
	game.stats["inci"] = int(game.stats.get("inci", 0)) + 1
	Sfx.play("checkpoint", Vector3.INF, -6.0, 0.8 if black else 1.25)
	if black:
		game.hud.flash_big("SİYAH İNCİ: +%s" % Economy.fmt(last_pearl), Color(0.75, 0.7, 1.0), 1.5)
	else:
		game.hud.show_message("İnci: +%s" % Economy.fmt(last_pearl))
	var pearl := o.pearl as Node3D
	get_tree().create_timer(1.0).timeout.connect(func() -> void:
		if is_instance_valid(pearl):
			pearl.visible = false)
	print("[dalis] inci %d" % last_pearl)


static func _dark_pearl() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.1, 0.18)
	m.metallic = 0.6
	m.roughness = 0.15
	return m


func _earn(n: int) -> void:
	game.economy.add(n)
	game.stats["dalis_kazanc"] = int(game.stats.get("dalis_kazanc", 0)) + n
	_dirty = true


func _take_amphora(i: int) -> void:
	found.append(i)
	_amph[i].visible = false
	_earn(AMPHORA_PAY)
	game.stats["amfora"] = found.size()
	Sfx.play("money", Vector3.INF, -4.0)
	if found.size() < AMPHORAS.size():
		game.hud.show_message("Batık amfora %d/%d: +%s" % [found.size(), AMPHORAS.size(), Economy.fmt(AMPHORA_PAY)])
	else:
		_earn(AMPHORA_ALL)
		game.hud.flash_big("KOLEKSİYON TAMAM: +%s" % Economy.fmt(AMPHORA_ALL), COLOR, 1.8)
		game.hud.show_message("Sekiz amforanın hepsi müzede. Müze ek ödül gönderdi.")
		Sfx.play("mission_pass", Vector3.INF, -3.0)
	game.life.fun(6.0)
	print("[dalis] amfora %d/%d" % [found.size(), AMPHORAS.size()])


func _crack() -> void:
	safe_open = true
	(_safe.find_child("kapak", true, false) as Node3D).rotation.y = 0.0
	create_tween().tween_property(_safe.find_child("kapak", true, false), "rotation:y", -1.9, 0.9).set_trans(Tween.TRANS_CUBIC)
	get_tree().create_timer(2.5).timeout.connect(_show_safe)
	_earn(SAFE_PAY)
	game.stats["batik_kasa"] = 1
	game.hud.flash_big("KAPTANIN KASASI: +%s" % Economy.fmt(SAFE_PAY), Color(1.0, 0.8, 0.3), 1.8)
	Sfx.play("mission_pass", Vector3.INF, -3.0)
	game.life.fun(20.0)
	print("[dalis] kasa acildi")


# ---------------------------------------------------------------- döngü

func _physics_process(delta: float) -> void:
	prompt = ""
	_walker = game.walker if is_instance_valid(game.walker) else null
	var me := game.current_target()
	if not is_instance_valid(me):
		return
	_reload = maxf(_reload - delta, 0.0)
	calm = maxf(calm - delta, 0.0)
	for o: Dictionary in _oysters:
		if float(o.t) > 0.0:
			o.t = float(o.t) - delta
			if float(o.t) <= 0.0:
				(o.lid as Node3D).rotation.x = 0.0
				(o.pearl as Node3D).visible = true
	if enabled and not site.ready_now and Vector2(me.global_position.x - DiveSite.C.x, me.global_position.z - DiveSite.C.z).length() < 260.0:
		site.wake()
	_fly_bolts(delta)
	var w := diver()
	_dress(w)
	if w == null:
		_on_top(delta)
		return
	_down_for += delta
	_deepest = maxf(_deepest, depth())
	for s in sharks:
		s.step(delta, game.game_state == "play")
	_breathe(delta, w)
	if game.game_state != "play":
		return
	_reach(delta, w)
	if gear > 0 and _reload <= 0.0 and Input.is_action_just_pressed("fire") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		shoot()


## Su üstündeyken: hava dolar, kazanç kaydedilir, istasyonda takım satılır.
func _on_top(delta: float) -> void:
	air = minf(air + REFILL * delta, capacity())
	_hold = 0.0
	hunter = null
	for s in sharks:
		if s.state != Shark.GEZ:
			s.state = Shark.GEZ
	if _down_for > 0.0:
		_down_for = 0.0
		if _deepest > float(game.stats.get("dalis_derin", 0.0)):
			game.stats["dalis_derin"] = snappedf(_deepest, 0.1)
	if game.game_state != "play" or not is_instance_valid(_walker):
		return
	if _dirty and _walker.swimming:
		_dirty = false
		game.saves.autosave()
	if can_dive(_walker):
		if sea.job() == null:
			prompt = "E: Dal"
			if Input.is_action_just_pressed("talk"):
				begin(_walker)
		return
	if _walker.global_position.distance_to(DiveSite.SHOP) < 3.2 and _walker.global_position.y > 0.0:
		_shop()


func _shop() -> void:
	if gear >= 2:
		prompt = "Takımın tam. Suya atla, E ile dal."
		return
	var cost := GEAR_PAY if gear == 0 else BIG_PAY
	prompt = ("E: Dalış takımı al (%s)" if gear == 0 else "E: Büyük tüpe geç (%s)") % Economy.fmt(cost)
	if Input.is_action_just_pressed("talk"):
		buy()


func buy() -> bool:
	var cost := GEAR_PAY if gear == 0 else BIG_PAY
	if gear >= 2:
		return false
	if game.economy.money < cost:
		game.hud.show_message("Paran yetmiyor: %s gerek." % Economy.fmt(cost))
		return false
	game.economy.add(-cost)
	gear += 1
	air = capacity()
	Sfx.play("money", Vector3.INF, -4.0)
	game.hud.show_message("Tüp, palet, maske ve zıpkın senin. Suya atla, E ile dal; sol tık zıpkın atar." if gear == 1 else "Büyük tüp: dört buçuk dakikalık hava.")
	game.saves.autosave()
	print("[dalis] takim %d" % gear)
	return true


func _breathe(delta: float, w: OnFoot) -> void:
	air = maxf(air - delta * (FAST_USE if w.dive_fast else 1.0), 0.0)
	_breath_t -= delta
	if _breath_t <= 0.0 and air > 0.0:
		_breath_t = 2.6 if w.dive_fast else 3.8
		if gear > 0:
			Sfx.play("regulator", Vector3.INF, -13.0, rng.randf_range(0.94, 1.06))
			_bubbles.global_position = w.head_pos()
			_bubbles.restart()
			Sfx.play("bubble", Vector3.INF, -15.0, rng.randf_range(0.9, 1.15))
	var low := air / capacity()
	if low < 0.25:
		_beep_t -= delta
		if _beep_t <= 0.0:
			_beep_t = lerpf(0.55, 1.6, low * 4.0)
			Sfx.play("bite", Vector3.INF, -12.0, 1.3)
	if air <= 0.0:
		w.choke(CHOKE * delta)


## Yakındaki en yakın şey: istiridye, amfora ya da kasa.
func _reach(delta: float, _w: OnFoot) -> void:
	var c := center()
	var best := GRAB
	var kind := ""
	var idx := -1
	for i in _oysters.size():
		var d := (_oysters[i].node as Node3D).global_position.distance_to(c)
		if float(_oysters[i].t) <= 0.0 and d < best:
			best = d
			kind = "inci"
			idx = i
	for i in _amph.size():
		var d := _amph[i].global_position.distance_to(c)
		if not found.has(i) and d < best:
			best = d
			kind = "amfora"
			idx = i
	if not safe_open and (_safe.global_position + _safe.global_basis.y * 0.5).distance_to(c) < GRAB + 0.4:
		kind = "kasa"
	if kind != "kasa" or not Input.is_action_pressed("talk"):
		_hold = maxf(_hold - delta * 2.0, 0.0)
	match kind:
		"inci":
			prompt = "E: İstiridyeyi aç"
			if Input.is_action_just_pressed("talk"):
				_open(_oysters[idx])
		"amfora":
			prompt = "E: Amforayı al"
			if Input.is_action_just_pressed("talk"):
				_take_amphora(idx)
		"kasa":
			prompt = "E (basılı tut): Kaptanın kasasını aç"
			if Input.is_action_pressed("talk"):
				_hold += delta
				if fmod(_hold, 0.35) < delta:
					Sfx.play("cup", Vector3.INF, -8.0, 1.7)
				if _hold >= SAFE_TIME:
					_hold = 0.0
					_crack()


# ---------------------------------------------------------------- köpekbalığı ve zıpkın

func warn() -> void:
	Sfx.play("shark", Vector3.INF, -5.0, 0.8)
	game.hud.show_message("Köpekbalığı seni fark etti! %s" % ("Sol tık: zıpkın." if gear > 0 else "Yüzeye çık ya da batığa saklan."))


func bitten(s: Shark) -> void:
	var w := diver()
	if w == null:
		return
	Sfx.play("chomp", w.global_position, 2.0, 1.0, 12.0)
	game.camera.add_shake(1.1)
	w.velocity += s.vel * 0.7
	_puff(center(), Color(0.55, 0.05, 0.05, 0.5))
	game.stats["kopek_isirik"] = int(game.stats.get("kopek_isirik", 0)) + 1
	w.take_hit(Shark.BITE, s.global_position)
	print("[dalis] isirdi, can %.0f" % w.health)


func _puff(at: Vector3, c: Color) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 16
	p.lifetime = 1.6
	p.spread = 180.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.4
	p.damping_min = 1.0
	p.damping_max = 1.5
	p.gravity = Vector3.ZERO
	p.mesh = _dot(0.7, c)
	p.position = at
	add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


func loaded() -> bool:
	return _reload <= 0.0


## Zıpkını nişangâha atar.
func shoot() -> void:
	var w := diver()
	if w == null or gear == 0 or _reload > 0.0:
		return
	_reload = RELOAD
	var ray := game.camera.aim_ray()
	var far := ray[0] + ray[1] * 30.0
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ray[0] + ray[1] * 3.0, far, 1))
	if not hit.is_empty():
		far = hit.position
	for s in sharks:                       # nişangâhın üstündeki köpekbalığının uzaklığına atılır
		var along := (s.global_position - ray[0]).dot(ray[1])
		if along > 3.0 and along < ray[0].distance_to(far) and (ray[0] + ray[1] * along).distance_to(s.global_position) < 1.6:
			far = ray[0] + ray[1] * along
	var from := _gun.global_position if is_instance_valid(_gun) else center()
	fire_at(from, far)


func fire_at(from: Vector3, to: Vector3) -> void:
	var n := DiveSite.spawn("ok")
	var dir := (to - from).normalized()
	add_child(n)
	n.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT), from + dir * 0.8)
	_bolts.append({"node": n, "vel": dir * BOLT_SPEED, "t": 1.4})
	Sfx.play("harpoon", from, -1.0, 1.0, 10.0)


func _fly_bolts(delta: float) -> void:
	for b: Dictionary in _bolts.duplicate():
		var n: Node3D = b.node
		b.t = float(b.t) - delta
		var a := n.global_position
		var v: Vector3 = b.vel
		var done := float(b.t) <= 0.0
		if v != Vector3.ZERO:
			var e := a + v * delta
			for s in sharks:
				for p: Vector3 in s.spots():
					if not done and Geometry3D.get_closest_point_to_segment(p, a, e).distance_to(p) < 0.72:
						done = true
						_puff(p, Color(0.5, 0.06, 0.06, 0.45))
						s.hit()
						game.stats["kopek_kovma"] = int(game.stats.get("kopek_kovma", 0)) + 1
						game.hud.show_message("İsabet! Köpekbalığı uzaklaşıyor.")
						print("[dalis] kopekbaligi vuruldu")
			var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, e, 1))
			if not hit.is_empty():        # saplanır, biraz durur
				e = hit.position
				b.vel = Vector3.ZERO
				b.t = 2.5
			n.global_position = e
		if done:
			_bolts.erase(b)
			n.queue_free()


# ---------------------------------------------------------------- takımın görüntüsü

func _dress(w: OnFoot) -> void:
	if w != null and gear > 0 and _worn != w:
		_worn = w
		_gun = w.wear_dive_gear()
	elif w == null and _worn != null:
		if is_instance_valid(_worn):
			_worn.drop_dive_gear()
		_worn = null
		_gun = null
	if is_instance_valid(_gun):
		var d := game.camera.aim_ray()[1]
		_gun.global_basis = Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.98 else Vector3.RIGHT)


# ---------------------------------------------------------------- kayıt, harita

func get_state() -> Dictionary:
	return {"takim": gear, "amfora": found.duplicate(), "kasa": safe_open, "tanitim": _told}


func set_state(d: Dictionary) -> void:
	gear = clampi(int(d.get("takim", 0)), 0, 2)
	found = (d.get("amfora", []) as Array).duplicate()
	safe_open = bool(d.get("kasa", false))
	_told = bool(d.get("tanitim", false))
	air = capacity()
	for i in _amph.size():
		_amph[i].visible = not found.has(i)
	_show_safe()


func reset() -> void:
	hunter = null
	calm = 30.0
	_dirty = false
	_down_for = 0.0
	_hold = 0.0
	air = capacity()
	for o: Dictionary in _oysters:
		o.t = 0.0
		(o.lid as Node3D).rotation.x = 0.0
		(o.pearl as Node3D).visible = true
	for k in sharks.size():
		sharks[k].start(k * PI + 0.8, 1.0 if k == 0 else -1.0)
	for b: Dictionary in _bolts:
		(b.node as Node3D).queue_free()
	_bolts.clear()


func blips() -> Array:
	var out := []
	if diver() == null:
		out.append([marker.global_position, COLOR, 6.5, false])
		return out
	var c := center()
	for i in _amph.size():
		if not found.has(i) and c.distance_to(_amph[i].global_position) < 45.0:
			out.append([_amph[i].global_position, Color(1.0, 0.62, 0.3), 6.0, false])
	for o: Dictionary in _oysters:
		if float(o.t) <= 0.0 and c.distance_to((o.node as Node3D).global_position) < 30.0:
			out.append([(o.node as Node3D).global_position, Color(0.95, 0.9, 1.0), 4.0, false])
	if not safe_open:
		out.append([_safe.global_position, Color(1.0, 0.84, 0.3), 7.0, false])
	for s in sharks:
		if c.distance_to(s.global_position) < 45.0:
			out.append([s.global_position, Color(1.0, 0.25, 0.2), 8.0 if hunter == s else 6.0, false])
	return out


## Derinlik, hava ve amfora göstergesi.
class Gauge extends Control:
	var d: Dive

	func _draw() -> void:
		if d == null or d.diver() == null:
			return
		var w := 380.0
		var o := Vector2((size.x - w) * 0.5, size.y - 176.0)
		var low := d.air / d.capacity()
		var blink := low < 0.25 and fmod(Time.get_ticks_msec() * 0.001, 0.6) < 0.3
		draw_rect(Rect2(o, Vector2(w, 72)), Color(Ui.ASFALT, 0.82))
		draw_rect(Rect2(o, Vector2(5, 72)), Ui.KIRMIZI if low < 0.25 else Dive.COLOR)
		Ui.draw(self, Ui.DAR, o + Vector2(20, 40), "%d m" % roundi(d.depth()), 34, Ui.BOYA)
		var left := ceili(d.air)
		var txt := ("%d:%02d" % [left / 60, left % 60]) if d.air > 0.0 else "HAVA BİTTİ"
		Ui.draw(self, Ui.DAR, o + Vector2(w - 18.0 - Ui.text_w(Ui.DAR, txt, 34), 40), txt, 34, Ui.KIRMIZI if blink or d.air <= 0.0 else Ui.BOYA)
		if d.air > 0.0 and low < 0.25:
			var s := "HAVA AZALDI: YÜKSEL"
			Ui.draw(self, Ui.DAR, o + Vector2((w - Ui.text_w(Ui.DAR, s, 18)) * 0.5, 34), s, 18, Ui.KIRMIZI)
		elif d.hunter != null:
			var s := "KÖPEKBALIĞI"
			Ui.draw(self, Ui.DAR, o + Vector2((w - Ui.text_w(Ui.DAR, s, 20)) * 0.5, 34), s, 20, Color(1.0, 0.55, 0.3))
		else:
			var s := "Amfora %d/%d" % [d.found.size(), Dive.AMPHORAS.size()]
			Ui.draw(self, Ui.DAR, o + Vector2((w - Ui.text_w(Ui.DAR, s, 18)) * 0.5, 34), s, 18, Color(Ui.BOYA, 0.75))
		var bar := Rect2(o + Vector2(20, 52), Vector2(w - 38, 9))
		draw_rect(bar, Color(1, 1, 1, 0.14))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * low, bar.size.y)), Ui.KIRMIZI if low < 0.25 else Dive.COLOR)
		if d._hold > 0.0:
			var c := Vector2(size.x * 0.5, size.y * 0.5)
			draw_arc(c, 34.0, 0.0, TAU, 40, Color(0, 0, 0, 0.5), 9.0, true)
			draw_arc(c, 34.0, -PI * 0.5, -PI * 0.5 + TAU * d._hold / Dive.SAFE_TIME, 40, Ui.SARI, 6.0, true)
