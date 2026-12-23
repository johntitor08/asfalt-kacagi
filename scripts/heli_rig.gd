class_name HeliRig
extends Node3D
## Oyuncunun uçurduğu helikopterin uçuşu ve görüntüsü (modeli tools/blender/sivil_helikopter.py üretir).
## Vehicle türü "heli" ise tekerlek yerine bunu kurar. W/S ileri / geri, A/D dönüş, Boşluk tırmanış, Shift alçalış;
## tuşlar bırakılınca olduğu yerde asılı kalır. Gövde fizikte hep diktir, öne ve yana yatma görüntüdedir (tilt).
## Pilotu yokken ya da pervane dönmüyorken taşımaz: düşer ve patlar. Suya değerse motoru durur.

const MODEL := "res://assets/models/hava/sivil_helikopter.glb"
const SKID := 1.5               # kızakların altı aracın orijininden bu kadar aşağıda
const CEILING := 170.0          # en çok bu yüksekliğe çıkar
const CLIMB := 11.0
const SINK := 11.0
const BACK := 13.0              # geri uçuş hızı
const SPOOL := 2.2              # pervanenin hızlanma süresi (sn)
const G := 9.8
const DRAG := 0.1              # projenin varsayılan hız sönümü: gaz bunu da karşılar

static var _glass: StandardMaterial3D
static var _blur_mesh: CylinderMesh

var car: Vehicle
var tilt: Node3D
var rotor := 0.0                # 0: duruyor, 1: tam devir
var agl := 0.0                  # kızakların altındaki boşluk (yere, çatıya ya da suya)
var landed := true
var over_water := false         # altında su var (iskele, ada ya da gemi değil)
var flooded := false
var pilotless_fall := false
var _model: Node3D
var _rotor: Node3D
var _tail: Node3D
var _blur: MeshInstance3D
var _paint: StandardMaterial3D
var _trim: StandardMaterial3D
var _nav: StandardMaterial3D
var _snd: AudioStreamPlayer3D
var _dust: CPUParticles3D
var _pitch := 0.0
var _roll := 0.0
var _t := 0.0


## Açılışta çağrılır: ilk helikopter görününce oyun takılmasın.
static func prepare() -> void:
	ModelSet.scene(MODEL)


static func _trim_of(c: Color) -> Color:
	return Color(0.12, 0.16, 0.28) if c.get_luminance() > 0.6 else Color(0.93, 0.93, 0.9)


func build(v: Vehicle) -> Dictionary:
	car = v
	tilt = Node3D.new()
	tilt.name = "Govde"
	add_child(tilt)
	_model = ModelSet.scene(MODEL).instantiate()
	tilt.add_child(_model)
	_rotor = _model.find_child("pervane", true, false)
	_tail = _model.find_child("kuyruk_pervane", true, false)
	_paint = v._mat(v.body_color, 0.35, 0.25)
	_trim = v._mat(_trim_of(v.body_color), 0.4, 0.15)
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.1, 0.16, 0.2, 0.34)
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.roughness = 0.06
		_glass.metallic = 0.3
		_blur_mesh = CylinderMesh.new()
		_blur_mesh.top_radius = 4.25
		_blur_mesh.bottom_radius = 4.25
		_blur_mesh.height = 0.02
		_blur_mesh.radial_segments = 28
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.albedo_color = Color(0.1, 0.1, 0.12, 0.15)
		_blur_mesh.material = bm
	_nav = v._glow(Color(1.0, 0.12, 0.08), 0.2)
	_each_surface(func(mi: MeshInstance3D, k: int, n: String) -> void:
		if n.begins_with("duvar"):
			mi.set_surface_override_material(k, _paint)
		elif n.begins_with("cati"):
			mi.set_surface_override_material(k, _trim)
		elif n.begins_with("cam"):
			mi.set_surface_override_material(k, _glass))
	_blur = MeshInstance3D.new()
	_blur.mesh = _blur_mesh
	_blur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blur.visible = false
	_rotor.add_child(_blur)
	# kuyruk ve pervane de çarpar
	for d: Array in [[Vector3(0.5, 0.8, 3.9), Vector3(0, 0.75, 4.2)], [Vector3(6.4, 0.25, 6.4), Vector3(0, 1.92, 0.25)]]:
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = d[0]
		cs.shape = bx
		cs.position = d[1]
		v.add_child(cs)
	_snd = AudioStreamPlayer3D.new()
	_snd.bus = "SFX"
	if Sfx.inst and Sfx.inst.lib.has("heli"):
		_snd.stream = Sfx.inst.lib["heli"][0]
	_snd.unit_size = 22.0
	_snd.max_distance = 320.0
	_snd.attenuation_filter_cutoff_hz = 6000.0
	add_child(_snd)
	_make_dust()
	return {
		"lights": {"hx": 0.0, "hy": -0.8, "hz": -1.8, "by": 0.8, "bz": 6.0},
		"door": null, "wheel": null, "see_through": true, "roof": 1.2, "paint": [],
		"seat": Vector3(-0.45, -0.3, -0.08), "seat2": Vector3(0.45, -0.3, -0.08),
	}


func _each_surface(f: Callable) -> void:
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if mi == _blur:
			continue
		for k in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(k)
			f.call(mi, k, m.resource_name if m else "")


func paint(c: Color) -> void:
	_paint.albedo_color = c
	_trim.albedo_color = _trim_of(c)


func burn() -> void:
	_blur.visible = false
	_snd.stop()
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if mi != _blur:
			mi.material_override = HumanModel.mat(Color(0.06, 0.06, 0.06))


func feet(passenger: bool) -> Vector3:
	return (car.seat2_pos if passenger else car.seat_pos) - Vector3(0, 0.45 if ModelSet.small_people() else 0.92, 0)


func make_crew(look: HumanModel, rng: RandomNumberGenerator, passenger: bool) -> HumanModel:
	var m := HumanModel.seated(look, rng)
	m.position = feet(passenger)
	tilt.add_child(m)
	return m


## İniş ışığı burnun altında, yanıp sönen kırmızı ışık kuyruğun tepesinde ve kabinin altındadır.
func add_lamps(head_mat: Material, _brake_mat: Material, headlight: SpotLight3D) -> void:
	_each_surface(func(mi: MeshInstance3D, k: int, n: String) -> void:
		if n.begins_with("isik"):
			mi.set_surface_override_material(k, head_mat))
	for p: Vector3 in [Vector3(0, 2.0, 5.98), Vector3(0, -0.84, 0.5)]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.1, 0.1, 0.14)
		bm.material = _nav
		mi.mesh = bm
		mi.position = p
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tilt.add_child(mi)
	headlight.reparent(tilt, false)
	headlight.position = Vector3(0, -0.85, -1.9)
	headlight.rotation.x = -0.62
	headlight.spot_range = 110.0
	headlight.spot_angle = 30.0


# ---------------------------------------------------------------- uçuş

func flying() -> bool:
	return not landed


## Pilotu var ve motoru çalışıyor mu? (Menüde ya da yakalanınca kumanda kapalıdır; yine de havada asılı kalır.)
func manned() -> bool:
	return is_instance_valid(car.driver) and not car.driver.is_queued_for_deletion() and not car.is_destroyed


func _measure() -> void:
	var p := car.global_position
	var sea := BoatRig.is_water(p)
	var top := 0.0 if sea else -1.0
	var q := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 260.0, 1 | 2, [car.get_rid()])
	var hit := car.get_world_3d().direct_space_state.intersect_ray(q)
	over_water = sea and (hit.is_empty() or (hit.position as Vector3).y < -0.02)
	if not hit.is_empty():
		top = maxf(top, (hit.position as Vector3).y)
	agl = p.y - SKID - top
	landed = not over_water and (agl < 0.25 or (agl < 1.3 and car.get_contact_count() > 0)) and absf(car.linear_velocity.y) < 2.5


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
	var crew := manned()
	if over_water and agl < -0.5 and not flooded:
		flooded = true
		rotor = 0.0
	rotor = move_toward(rotor, 1.0 if crew and not flooded else 0.0, delta / (SPOOL if crew else 4.0))
	var active := crew and v.controls_enabled
	var thr := v.throttle if active else 0.0
	var st := v.steer_input if active else 0.0
	var up := active and v.handbrake
	var down := active and v.nitro_on
	var m := v.mass
	if not crew and not v.is_destroyed and not landed:  # pilotsuz: sert düşerse patlar
		pilotless_fall = pilotless_fall or vel.y < -9.0
	if pilotless_fall and not v.is_destroyed and (v._prev_vel - vel).length() > 6.0:
		v.take_damage(1000.0)
		return
	if v.is_destroyed or flooded:
		v._steer = move_toward(v._steer, 0.0, delta * 2.0)
		return
	_keep_upright(0.4 if not crew else 1.0)
	if rotor < 0.75 or not crew:
		v.apply_central_force(Vector3.UP * m * G * rotor * 0.45)
		if landed:
			_rest(vel, m)
		return

	var k := smoothstep(0.75, 1.0, rotor)
	var air := clampf(agl / 1.5, 0.0, 1.0)
	if landed and not up:
		v.apply_central_force(Vector3.UP * m * G * 0.5)
		_rest(vel, m)
	else:
		var want := (CLIMB if up else 0.0) - (SINK if down else 0.0)
		want = minf(want, (CEILING - v.global_position.y) * 0.6)
		want = maxf(want, -(1.2 + maxf(agl, 0.0) * 0.8))  # yere yaklaşınca yavaşlar
		var ay := clampf((want - vel.y) * 2.6, -9.0, 9.0)
		v.apply_central_force(Vector3.UP * m * (G + ay) * k)
	# ileri / geri, yana kaymayı kesme
	var acc := v.engine_force / m
	var spd := v.forward_speed
	var top := v.max_speed if thr >= 0.0 else BACK
	var a := clampf((thr * top - spd) * 0.85, -acc, acc) + spd * DRAG if absf(thr) > 0.05 else clampf(-spd * 0.5, -7.0, 7.0)
	var lat := vel.dot(right)
	var gust := Weather.rain * 2.2 * sin(_t * 0.9) * sin(_t * 2.3 + 1.0)
	v.apply_central_force((flat * a + right * (clampf(-lat * float(v.spec.grip), -12.0, 12.0) + gust)) * m * air)
	# dönüş
	var sens := maxf(v.steer_sens, 0.7)
	v._steer = move_toward(v._steer, -st * float(v.spec.steer), delta * 4.0 * sens * float(v.spec.steer))
	var turn := v._steer * air * (1.0 - 0.35 * clampf(absf(spd) / v.max_speed, 0.0, 1.0))
	var err := clampf(turn - v.angular_velocity.y, -2.5, 2.5)
	v.apply_torque(_torque(Vector3.UP * err * 5.0))


## Verilen açısal ivme için gereken tork.
func _torque(acc: Vector3) -> Vector3:
	return car.get_inverse_inertia_tensor().inverse() * acc


func _keep_upright(k: float) -> void:
	var e := car.global_basis.y.cross(Vector3.UP)
	var w := car.angular_velocity
	car.apply_torque(_torque((e * 45.0 - Vector3(w.x, 0.0, w.z) * 11.0) * k))


## Yerde durur: kızaklar kaymaz.
func _rest(vel: Vector3, m: float) -> void:
	car.apply_central_force(-Vector3(vel.x, 0.0, vel.z) * m * 5.0)
	car.apply_torque(_torque(Vector3(0.0, -car.angular_velocity.y * 6.0, 0.0)))


# ---------------------------------------------------------------- görüntü

func _process(delta: float) -> void:
	_t += delta
	if car.remote:
		rotor = move_toward(rotor, 0.0 if car.is_destroyed else 1.0, delta / SPOOL)
	if _snd.stream:
		if rotor > 0.03 and not car.is_destroyed:
			_snd.pitch_scale = 0.45 + 0.55 * rotor + clampf(absf(car.throttle) * 0.04, 0.0, 0.04)
			_snd.volume_db = linear_to_db(0.55 * rotor)
			if not _snd.playing:
				_snd.play()
		elif _snd.playing:
			_snd.stop()
	if car.is_destroyed:
		_dust.emitting = false
		_blur.visible = false
		return
	_rotor.rotate_object_local(Vector3.UP, 26.0 * rotor * delta)
	_tail.rotate_object_local(Vector3.RIGHT, 33.0 * rotor * delta)
	_blur.visible = rotor > 0.55
	_nav.emission_energy_multiplier = 6.0 if rotor > 0.05 and fmod(_t, 1.0) < 0.13 else 0.15
	var vel := car.velocity_now()
	var local := vel * car.global_basis
	var k := clampf(-local.z / float(car.spec.max), -0.4, 1.0)
	var want_p := 0.0
	var want_r := 0.0
	var in_air := not landed or car.remote
	if in_air:
		want_p = -0.05 * absf(k) - 0.2 * k
		if not car.remote:
			want_p -= (car.throttle if car.controls_enabled else 0.0) * 0.1
		want_r = car.steer_amount() * (0.1 + 0.36 * absf(k)) + sin(_t * 1.3) * 0.012
		want_p += sin(_t * 1.1) * 0.01
	_pitch = lerpf(_pitch, want_p, 1.0 - exp(-delta * 3.2))
	_roll = lerpf(_roll, want_r, 1.0 - exp(-delta * 3.6))
	tilt.basis = Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _roll)
	_update_dust()


## Alçakta pervane rüzgârı yerden toz, denizden su kaldırır.
func _make_dust() -> void:
	_dust = CPUParticles3D.new()
	_dust.amount = 36
	_dust.lifetime = 1.1
	_dust.local_coords = false
	_dust.emitting = false
	_dust.top_level = true
	_dust.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_dust.emission_ring_axis = Vector3.UP
	_dust.emission_ring_radius = 4.4
	_dust.emission_ring_inner_radius = 3.2
	_dust.emission_ring_height = 0.1
	_dust.direction = Vector3.UP
	_dust.spread = 60.0
	_dust.radial_accel_min = 9.0
	_dust.radial_accel_max = 14.0
	_dust.initial_velocity_min = 0.4
	_dust.initial_velocity_max = 1.4
	_dust.gravity = Vector3(0, 0.4, 0)
	_dust.scale_amount_min = 0.8
	_dust.scale_amount_max = 2.0
	_dust.mesh = BoatRig._foam_mesh(BoatRig.SPRAY, false)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.add_point(0.2, Color(1, 1, 1, 0.32))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
	_dust.color_ramp = g
	add_child(_dust)


func _update_dust() -> void:
	var on := rotor > 0.7 and agl < 9.0 and agl > -0.4 and not car.remote
	_dust.emitting = on
	if not on:
		return
	var p := car.get_global_transform_interpolated().origin
	_dust.global_position = Vector3(p.x, p.y - SKID - agl + 0.15, p.z)
	_dust.color = Color(0.95, 0.98, 1.0) if over_water else Color(0.72, 0.66, 0.55)
