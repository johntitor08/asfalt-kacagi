class_name PlaneRig
extends HeliRig
## Oyuncunun uçurduğu deniz uçağının uçuşu ve görüntüsü (modeli tools/blender/deniz_ucagi.py üretir).
## Vehicle türü "ucak" ise tekerlek yerine bunu kurar. W/S gaz kolunu ileri / geri iter (bırakılınca olduğu yerde
## kalır), A/D yatıp döner, Boşluk burnu kaldırır, Shift indirir; bırakılınca düz uçar. Sudan kalkar, suya iner.
## Yavaşlarsa tutunamaz ve düşer. Gövde fizikte hep diktir, yatma ve burnun kalkması görüntüdedir (tilt).

const PLANE_MODEL := "res://assets/models/hava/deniz_ucagi.glb"
const KEEL := 2.05              # şamandıraların altı aracın orijininden bu kadar aşağıda
const FLOAT := 1.75             # yüzerken orijinin sudan yüksekliği
const DRAFT := KEEL - FLOAT
const STALL := 15.0             # bundan yavaşken kanatlar taşımaz (m/sn)
const LIFT_V := 24.0            # bundan hızlıyken tam taşır
const TAKEOFF := 23.0           # kalkış hızı
const WATER_TOP := 42.0         # sudaki en yüksek hız
const CLIMB_ANGLE := 0.5
const DIVE_ANGLE := 0.6
const HARD := 8.0               # bundan sert inişte hasar (m/sn)
const SINK_TIME := 9.0

static var _plane_glass: StandardMaterial3D
static var _disc_mesh: CylinderMesh

var power := 0.0                # gaz kolu (0..1)
var aloft := false              # uçuyor mu (suya ya da yere değene dek)
var path := 0.0                 # uçuş yolunun ufukla açısı (rad)
var lift := 0.0                 # kanatların taşıma oranı (0..1)
var in_water := false
var sunk := 0.0
var _stuck := 0.0              # bir yere takılıp kaldığı süre
var last_touch := 0.0           # son suya değişte düşey hız
var _wake: Array[CPUParticles3D] = []


static func prepare() -> void:
	ModelSet.scene(PLANE_MODEL)


func build(v: Vehicle) -> Dictionary:
	car = v
	tilt = Node3D.new()
	tilt.name = "Govde"
	add_child(tilt)
	_model = ModelSet.scene(PLANE_MODEL).instantiate()
	tilt.add_child(_model)
	_rotor = _model.find_child("pervane", true, false)
	_paint = v._mat(v.body_color, 0.35, 0.2)
	_trim = v._mat(_trim_of(v.body_color), 0.4, 0.15)
	if _plane_glass == null:
		_plane_glass = StandardMaterial3D.new()
		_plane_glass.albedo_color = Color(0.1, 0.16, 0.2, 0.34)
		_plane_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_plane_glass.roughness = 0.06
		_plane_glass.metallic = 0.3
		_disc_mesh = CylinderMesh.new()
		_disc_mesh.top_radius = 1.14
		_disc_mesh.bottom_radius = 1.14
		_disc_mesh.height = 0.01
		_disc_mesh.radial_segments = 24
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		bm.albedo_color = Color(0.12, 0.12, 0.13, 0.2)
		_disc_mesh.material = bm
	_nav = v._glow(Color(1.0, 0.12, 0.08), 0.2)
	_each_surface(func(mi: MeshInstance3D, k: int, n: String) -> void:
		if n.begins_with("duvar"):
			mi.set_surface_override_material(k, _paint)
		elif n.begins_with("cati"):
			mi.set_surface_override_material(k, _trim)
		elif n.begins_with("cam"):
			mi.set_surface_override_material(k, _plane_glass))
	_blur = MeshInstance3D.new()
	_blur.mesh = _disc_mesh
	_blur.rotation.x = PI * 0.5
	_blur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blur.visible = false
	_rotor.add_child(_blur)
	# gövde, kanat ve kuyruk da çarpar (ana kutu şamandıralardır)
	for d: Array in [[Vector3(1.6, 1.8, 5.4), Vector3(0, 0.1, -0.6)], [Vector3(0.6, 0.8, 3.0), Vector3(0, 0.4, 3.4)], [Vector3(11.6, 0.25, 1.6), Vector3(0, 1.4, -0.3)],
			[Vector3(3.8, 0.15, 0.9), Vector3(0, 0.7, 4.5)], [Vector3(0.12, 1.5, 0.9), Vector3(0, 1.4, 4.5)]]:
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = d[0]
		cs.shape = bx
		cs.position = d[1]
		v.add_child(cs)
	var reg := Label3D.new()  # kanadın üstündeki tescil
	reg.text = "TC-KÇK"
	reg.font_size = 64
	reg.pixel_size = 0.011
	reg.outline_size = 0
	reg.modulate = _trim.albedo_color
	reg.double_sided = false
	reg.rotation.x = -PI * 0.5
	reg.position = Vector3(2.75, 1.47, -0.42)
	reg.name = "Tescil"
	tilt.add_child(reg)
	_snd = AudioStreamPlayer3D.new()
	_snd.bus = "SFX"
	if Sfx.inst and Sfx.inst.lib.has("ucak"):
		_snd.stream = Sfx.inst.lib["ucak"][0]
	_snd.unit_size = 20.0
	_snd.max_distance = 340.0
	_snd.attenuation_filter_cutoff_hz = 6000.0
	add_child(_snd)
	_make_wake()
	return {
		"lights": {"hx": 0.0, "hy": 1.3, "hz": -1.2, "by": 1.6, "bz": 5.0},
		"door": null, "wheel": null, "see_through": true, "roof": 1.1, "paint": [],
		"seat": Vector3(-0.36, -0.3, -0.08), "seat2": Vector3(0.36, -0.3, -0.08),
	}


func paint(c: Color) -> void:
	super(c)
	(tilt.get_node("Tescil") as Label3D).modulate = _trim_of(c)


## Kanat uçlarında kırmızı (iskele) ve yeşil (sancak) seyir ışığı, kuyruğun tepesinde yanıp sönen kırmızı.
func add_lamps(head_mat: Material, _brake_mat: Material, headlight: SpotLight3D) -> void:
	_each_surface(func(mi: MeshInstance3D, k: int, n: String) -> void:
		if n.begins_with("isik"):
			mi.set_surface_override_material(k, head_mat))
	for d: Array in [[Vector3(-5.92, 1.42, -0.3), car._glow(Color(1.0, 0.12, 0.08), 2.4)], [Vector3(5.92, 1.42, -0.3), car._glow(Color(0.1, 0.95, 0.3), 2.4)], [Vector3(0, 2.2, 4.65), _nav]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.09, 0.09, 0.2)
		bm.material = d[1]
		mi.mesh = bm
		mi.position = d[0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tilt.add_child(mi)
	headlight.reparent(tilt, false)
	headlight.position = Vector3(0, 0.9, -3.6)
	headlight.rotation.x = -0.22
	headlight.spot_range = 110.0
	headlight.spot_angle = 30.0


# ---------------------------------------------------------------- uçuş

func flying() -> bool:
	return aloft


## Gösterge: gaz kolunun yeri.
func gauge() -> String:
	return "GAZ %%%d" % roundi(power * 100.0)


## Yüzerken bağlı durur: gaz kapalı, uçuş durumu sıfır (aracı bir yere koyduktan sonra).
func settle() -> void:
	power = 0.0
	path = 0.0
	aloft = false


## Havada, verilen hızla uçar durumda başlatır (testler, fragman).
func launch(spd: float, p := 0.8) -> void:
	aloft = true
	power = p
	rotor = 1.0
	path = 0.0
	car.linear_velocity = -car.global_basis.z * spd
	car._prev_vel = car.linear_velocity


func _measure() -> void:
	var p := car.global_position
	var sea := BoatRig.is_water(p)
	var top := 0.0 if sea else -1.0
	var q := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 260.0, 1 | 2, [car.get_rid()])
	var hit := car.get_world_3d().direct_space_state.intersect_ray(q)
	over_water = sea and (hit.is_empty() or (hit.position as Vector3).y < -0.02)
	if not hit.is_empty():
		top = maxf(top, (hit.position as Vector3).y)
	agl = p.y - KEEL - top
	landed = agl < 0.6 and absf(car.linear_velocity.y) < 2.5


func physics(delta: float) -> void:
	var v := car
	_measure()
	var flat := -v.global_basis.z
	flat.y = 0.0
	flat = flat.normalized() if flat.length() > 0.05 else Vector3.FORWARD
	var right := flat.cross(Vector3.UP)
	var vel := v.linear_velocity
	v.forward_speed = vel.dot(flat)
	v.grounded_wheels = 0
	var spd := maxf(v.forward_speed, 0.0)
	var m := v.mass
	var crew := manned()
	rotor = move_toward(rotor, 1.0 if crew else 0.0, delta / (1.4 if crew else 4.0))
	lift = smoothstep(STALL, LIFT_V, spd)
	if not crew and not v.is_destroyed and agl > 4.0:
		pilotless_fall = true
	if pilotless_fall and not v.is_destroyed and (agl < 0.4 or (v._prev_vel - vel).length() > 6.0):
		v.take_damage(1000.0)
	_buoyancy(delta)
	if v.is_destroyed:
		aloft = false
		v._steer = move_toward(v._steer, 0.0, delta * 2.0)
		if in_water:
			v.apply_central_force(-Vector3(vel.x, 0, vel.z) * m * 0.9)
		return
	var active := crew and v.controls_enabled
	var thr := v.throttle if active else 0.0
	var st := v.steer_input if active else (0.5 if crew and aloft else 0.0)  # kumandasız kalan pilot daire çizer
	var up := active and v.handbrake
	var down := active and v.nitro_on
	if not crew:
		power = move_toward(power, 0.0, delta * 0.5)
	elif absf(thr) > 0.05:
		power = clampf(power + thr * delta * (0.75 if thr > 0.0 else 1.0), 0.0, 1.0)
	_keep_upright(1.0)
	var touching := agl < 0.25 if not over_water else agl < 0.0
	_stuck = _stuck + delta if vel.length() < 1.5 else 0.0  # çatıya, direğe takılan uçak uçmuyordur
	if aloft:
		if (touching and not up and vel.y < 0.6) or _stuck > 0.5:
			_touchdown(vel)
	elif (up and spd > TAKEOFF) or (agl > 1.2 and _stuck == 0.0 and vel.length() > 5.0):
		aloft = true
		path = maxf(path, 0.0)
	if v.is_destroyed:
		return
	var turn: float
	if aloft:
		turn = _fly(delta, flat, right, vel, spd, up, down, crew)
	else:
		turn = _taxi(delta, flat, right, vel, thr)
	var sens := maxf(v.steer_sens, 0.7)
	v._steer = move_toward(v._steer, -st * float(v.spec.steer), delta * 3.2 * sens * float(v.spec.steer))
	var err := clampf(v._steer * turn - v.angular_velocity.y, -2.5, 2.5)
	v.apply_torque(_torque(Vector3.UP * err * 5.0))


## Havadaki kuvvetler; dönüşün hız çarpanını döndürür.
func _fly(delta: float, flat: Vector3, right: Vector3, vel: Vector3, spd: float, up: bool, down: bool, crew: bool) -> float:
	var v := car
	var m := v.mass
	var want := (CLIMB_ANGLE if up else 0.0) - (DIVE_ANGLE if down else 0.0) - (1.0 - lift) * 0.5
	if not crew:
		want = -0.45
	path = move_toward(path, want, delta * 1.1)
	var vy := spd * sin(path) * lift - (1.0 - lift) * 15.0
	vy = minf(vy, (CEILING - v.global_position.y) * 0.6)
	if crew and (over_water or lift > 0.5):  # yere yaklaşınca burnunu kendiliğinden toplar; tutunamayan uçak suya daha sert iner
		vy = maxf(vy, -(lerpf(5.0, 1.6, lift) + maxf(agl, 0.0) * 0.8))
	var ay := clampf((vy - vel.y) * 3.0, -16.0, 14.0)
	v.apply_central_force(Vector3.UP * m * (G + ay))
	var a := clampf((power * v.max_speed - spd) * 0.4, -4.0, v.engine_force / m) - sin(path) * 5.0 + spd * DRAG
	var gust := Weather.rain * 2.6 * sin(_t * 0.9) * sin(_t * 2.3 + 1.0)
	v.apply_central_force((flat * a + right * (clampf(-vel.dot(right) * float(v.spec.grip), -45.0, 45.0) + gust)) * m)
	return (0.45 + 0.55 * lift) * (1.0 - 0.3 * clampf(spd / v.max_speed, 0.0, 1.0))


## Suda (ya da karada sürünerek) giden uçak.
func _taxi(delta: float, flat: Vector3, right: Vector3, vel: Vector3, thr: float) -> float:
	var v := car
	var m := v.mass
	var fs := v.forward_speed
	path = move_toward(path, 0.0, delta * 1.5)
	if over_water or in_water:
		var want := power * WATER_TOP * rotor
		if thr < -0.1 and power <= 0.0:  # dururken S: geri geri iskeleden ayrılır
			want = -3.5
		var a := clampf((want - fs) * 0.7, -7.0, v.engine_force / m) + fs * DRAG
		v.apply_central_force((flat * a - right * vel.dot(right) * 2.4) * m)
		return (0.4 + 0.6 * clampf(absf(fs) / 9.0, 0.0, 1.0)) * (1.0 - 0.45 * clampf(fs / WATER_TOP, 0.0, 1.0))
	if agl > 0.4:
		return 0.2
	var flat_v := Vector3(vel.x, 0, vel.z)  # kara: şamandıralar sürtünür, suya kadar ancak sürünür
	var k := flat_v.length()
	if k > 6.0:
		v.take_damage(k * 0.35 * delta)
	v.apply_central_force((flat * (clampf(minf(power * WATER_TOP, 4.0) - fs, -5.0, 5.0) * 2.0 + (-3.0 if thr < -0.1 and power <= 0.0 else 0.0)) - right * vel.dot(right) * 3.0) * m)
	return 0.45


func _touchdown(vel: Vector3) -> void:
	last_touch = -vel.y
	if -vel.y > HARD:
		car.take_damage((-vel.y - HARD) * 7.0)
	if over_water:
		BoatRig.splash(car.get_parent(), Vector3(car.global_position.x, 0.1, car.global_position.z), clampf(0.6 + last_touch * 0.25, 0.8, 2.4))
	aloft = false


## Dört köşeden yüzdürme (BoatRig'deki gibi); yanan uçak yavaşça batar.
func _buoyancy(delta: float) -> void:
	var v := car
	var m := v.mass
	in_water = false
	if v.global_position.y > FLOAT + 1.5:
		return
	var k := m * G / (4.0 * DRAFT) * (1.0 - sunk * 1.25 if sunk < 0.8 else 0.0)
	var damp := 1.1 * sqrt(m * G / DRAFT * m) / 4.0
	var wet := 0
	for c: Vector2 in [Vector2(-1.3, -2.5), Vector2(1.3, -2.5), Vector2(-1.3, 2.5), Vector2(1.3, 2.5)]:
		var off := v.global_basis * Vector3(c.x, -KEEL, c.y)
		var p := v.global_position + off
		if p.y >= 0.0 or not BoatRig.is_water(p):
			continue
		wet += 1
		var pv := v.linear_velocity + v.angular_velocity.cross(off)
		v.apply_force(Vector3.UP * maxf(minf(-p.y, DRAFT * 4.0) * k - pv.y * damp, -m * 2.0), off)
	in_water = wet >= 2
	if in_water and v.is_destroyed:
		sunk = minf(sunk + delta / SINK_TIME, 1.0)


# ---------------------------------------------------------------- görüntü

func _process(delta: float) -> void:
	_t += delta
	var t := car.get_global_transform_interpolated() if car.is_inside_tree() else Transform3D()
	var vel := car.velocity_now()
	var spd := vel.length()
	if car.remote:
		rotor = move_toward(rotor, 0.0 if car.is_destroyed else 1.0, delta / 1.4)
		aloft = t.origin.y > FLOAT + 1.2
		in_water = not aloft and BoatRig.is_water(t.origin)
		path = asin(clampf(vel.y / maxf(spd, 1.0), -0.8, 0.8)) if aloft and spd > 5.0 else 0.0
		lift = smoothstep(STALL, LIFT_V, spd)
		power = clampf(spd / float(car.spec.max), 0.0, 1.0)
	if _snd.stream:
		if rotor > 0.03 and not car.is_destroyed:
			_snd.pitch_scale = lerpf(_snd.pitch_scale, 0.4 + 0.2 * rotor + 0.36 * power + 0.1 * clampf(spd / 62.0, 0.0, 1.0), 1.0 - exp(-delta * 5.0))
			_snd.volume_db = linear_to_db((0.28 + 0.24 * power) * rotor)
			if not _snd.playing:
				_snd.play()
		elif _snd.playing:
			_snd.stop()
	_update_wake(t, spd)
	if car.is_destroyed:
		_blur.visible = false
		return
	_rotor.rotate_object_local(Vector3.BACK, (9.0 + 26.0 * power) * rotor * delta)
	_blur.visible = rotor > 0.55
	_nav.emission_energy_multiplier = 6.0 if rotor > 0.05 and fmod(_t, 1.0) < 0.13 else 0.15
	var want_p := 0.0
	var want_r := 0.0
	var bob := 0.0
	if aloft:
		want_p = path * 0.9 + (1.0 - lift) * 0.16 + sin(_t * 1.1) * 0.008
		want_r = car.steer_amount() * 0.85 + sin(_t * 0.8) * 0.012
	else:
		var k := clampf(spd / LIFT_V, 0.0, 1.0)
		var rough := 1.0 + Weather.rain * 1.6
		want_p = sin(_t * 0.9 + 1.0) * 0.014 * rough + 0.09 * sin(k * PI)
		want_r = sin(_t * 0.7) * 0.02 * rough - car.steer_amount() * 0.07 * k
		bob = sin(_t * 1.1) * 0.03 * rough if in_water else 0.0
	_pitch = lerpf(_pitch, want_p, 1.0 - exp(-delta * 4.0))
	_roll = lerpf(_roll, want_r, 1.0 - exp(-delta * 3.4))
	tilt.transform = Transform3D(Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _roll), Vector3(0, bob, 0))


## Şamandıraların yanından sıçrayan su.
func _make_wake() -> void:
	for s: float in [-1.0, 1.0]:
		var p := CPUParticles3D.new()
		p.amount = 40
		p.lifetime = 0.8
		p.local_coords = false
		p.emitting = false
		p.top_level = true
		p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.mesh = BoatRig._foam_mesh(BoatRig.SPRAY, false)
		p.direction = Vector3(s * 0.8, 0.8, 0.5)
		p.spread = 20.0
		p.gravity = Vector3(0, -9.0, 0)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.25, 0.05, 1.2)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.0))
		g.add_point(0.08, Color(1, 1, 1, 0.6))
		g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
		p.color_ramp = g
		add_child(p)
		_wake.append(p)


func _update_wake(t: Transform3D, spd: float) -> void:
	var on := in_water and not aloft and spd > 4.0 and not car.is_destroyed
	var fwd := -t.basis.z
	var yaw := Basis(Vector3.UP, atan2(-fwd.x, -fwd.z))
	var k := clampf(spd / WATER_TOP, 0.0, 1.0)
	for i in 2:
		var p := _wake[i]
		p.emitting = on
		if on:
			p.global_transform = Transform3D(yaw, Vector3(t.origin.x, 0.1, t.origin.z) + yaw * Vector3((-1.5 if i == 0 else 1.5), 0.0, 1.2))
			p.initial_velocity_min = 0.8 + k * 2.6
			p.initial_velocity_max = 1.6 + k * 5.0
