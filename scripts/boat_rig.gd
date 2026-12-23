class_name BoatRig
extends Node3D
## Teknenin sudaki fiziği ve görüntüsü (tools/blender/tekneler.py'nin modelleri). Vehicle türü "motorboat"
## ya da "fisher" ise tekerlek yerine bunu kurar. Gövde dört noktadan yüzer; itki, sürüklenme ve dönüş
## su içindeyken uygulanır. Dalgada sallanma, hızlanınca burnun kalkması ve viraja yatma yalnızca
## görüntüdedir (tilt). Aracın orijini su yüzünden FLOAT kadar yukarıdadır.

const DIR := "res://assets/models/araclar/"
const FILES := {"motorboat": "surat_teknesi", "fisher": "balikci_teknesi"}
const PAINT_HUE := 0.605      # araclar.py paletindeki "Boya"
const PAINT_VAL := 0.78
const FLOAT := 0.5
const LEVEL := 0.0            # su yüzü (görüntüsü -0.02'de)
const SINK_TIME := 9.0        # yanan tekne bu kadar saniyede batar
const FOAM := Color(0.93, 0.97, 1.0)

var car: Vehicle
var tilt: Node3D              # sallanan parça: model, sürücü ve lambalar bunun altında
var in_water := false
var sunk := 0.0               # 0: yüzüyor, 1: batık
var _model: Node3D
var _wake: Array[CPUParticles3D] = []
var _spray: Array[CPUParticles3D] = []
var _pitch := 0.0
var _roll := 0.0
var _phase := 0.0
var _splash_cd := 0.0
var _was_in := false


static func is_water(p: Vector3) -> bool:
	return City.is_sea(p)


static func dynamic_material(body: MeshInstance3D, file: String, c: Color) -> ShaderMaterial:
	var mat := ModelSet._material(file, body).duplicate() as ShaderMaterial
	mat.set_shader_parameter("paint_hue", PAINT_HUE)
	mat.set_shader_parameter("paint_val", PAINT_VAL)
	mat.set_shader_parameter("paint_to", Vector3(c.r, c.g, c.b))
	mat.set_shader_parameter("recolor", 1.0)
	return mat


## Fiziksiz tekne görüntüsü (demirli yelkenli). Model +Z'ye bakar, su çizgisi y = 0'dadır.
static func static_model(file: String, c: Color) -> Node3D:
	if not ResourceLoader.exists(DIR + file + ".glb"):
		return null
	var src: Node3D = ModelSet.scene(DIR + file + ".glb").instantiate()
	var body: MeshInstance3D = src.get_node("body")
	body.material_override = dynamic_material(body, file, c)
	return src


func build(v: Vehicle) -> Dictionary:
	car = v
	_phase = randf() * TAU
	tilt = Node3D.new()
	tilt.name = "Govde"
	add_child(tilt)
	var file: String = FILES[v.type]
	_model = Node3D.new()
	_model.rotation.y = PI
	_model.position.y = -FLOAT
	tilt.add_child(_model)
	var src: Node3D = ModelSet.scene(DIR + file + ".glb").instantiate()
	var body: MeshInstance3D = src.get_node("body")
	body.owner = null
	src.remove_child(body)
	src.free()
	body.material_override = dynamic_material(body, file, v.body_color)
	_model.add_child(body)
	var fisher := v.type == "fisher"
	_make_foam(fisher)
	if v.is_police:
		for s in [-1.0, 1.0]:
			var lb := Label3D.new()
			lb.text = "SAHİL POLİSİ"
			lb.font_size = 40
			lb.pixel_size = 0.0075
			lb.outline_size = 0
			lb.modulate = Color(0.05, 0.1, 0.3)
			lb.position = Vector3(s * 1.13, 0.34 - FLOAT, 0.4)
			lb.rotation = Vector3(0.12, s * PI * 0.5, 0.0)
			tilt.add_child(lb)
	# sürücünün ayak hizası: sürat teknesinde koltuk, balıkçıda dümen tezgâhının arkası (ayakta)
	var res := {
		"lights": {"hx": 0.0, "hy": 0.5, "hz": -2.6, "by": 0.5, "bz": 3.0},
		"door": null, "wheel": null, "see_through": true, "roof": 2.0, "paint": [body],
		"seat": Vector3(-0.5, 0.62 - FLOAT, 0.12), "seat2": Vector3(0.5, 0.62 - FLOAT, 0.12),
	}
	if fisher:
		res.seat = Vector3(0.0, 0.3 - FLOAT, 1.12)
		res.seat2 = Vector3(0.75, 0.3 - FLOAT, 2.5)
		res.lights.hy = 2.45 - FLOAT
		res.lights.hz = 0.6
	if v.is_police:
		res["bar"] = Vector3(0.0, 1.66 - FLOAT, 1.75)
		res["bar_size"] = Vector3(0.9, 0.13, 0.2)
	return res


## Oturan ya da ayakta duran insanın ayak tabanının yeri (araç uzayı).
func feet(passenger: bool) -> Vector3:
	var p: Vector3 = car.seat2_pos if passenger else car.seat_pos
	if car.type == "fisher":
		return p
	return p - Vector3(0, 0.45 if ModelSet.small_people() else 0.92, 0)


func make_crew(look: HumanModel, rng: RandomNumberGenerator, passenger: bool) -> HumanModel:
	var m: HumanModel
	if car.type == "fisher":  # ayakta, iki eli dümende
		m = HumanModel.new()
		if look:
			m.copy_look(look)
		elif rng:
			m.randomize_look(rng)
		m.build_model()
		m.walk_pose(0.0, 0.0)
		m.emote = "" if passenger else "play"
		m.emote_pose(0.0)
	else:
		m = HumanModel.seated(look, rng)
	m.position = feet(passenger)
	tilt.add_child(m)
	return m


func add_lamps(head_mat: Material, brake_mat: Material, headlight: SpotLight3D) -> void:
	var fisher := car.type == "fisher"
	_lamp(Vector3(0.0, (4.45 if fisher else 1.72) - FLOAT, -0.55 if fisher else 1.75), Vector3(0.12, 0.1, 0.12), head_mat)
	_lamp(Vector3(0.0, (1.12 if fisher else 0.66) - FLOAT, 3.98 if fisher else 2.98), Vector3(0.1, 0.07, 0.08), brake_mat)
	for s in [-1.0, 1.0]:  # seyir fenerleri: iskele (sol) kırmızı, sancak (sağ) yeşil
		var c := Color(1.0, 0.12, 0.08) if s < 0.0 else Color(0.1, 0.95, 0.3)
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 2.2
		_lamp(Vector3(s * (1.06 if fisher else 0.78), (2.3 if fisher else 0.95) - FLOAT, 0.2 if fisher else -1.75), Vector3(0.08, 0.1, 0.14), m)
	headlight.reparent(tilt, false)
	headlight.position = Vector3(0.0, (2.5 if fisher else 1.3) - FLOAT, 0.4 if fisher else -1.2)
	headlight.rotation.x = -0.07
	headlight.spot_range = 55.0


func _lamp(p: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = p
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tilt.add_child(mi)


# ---------------------------------------------------------------- fizik

func physics(delta: float) -> void:
	var v := car
	var up := v.global_basis.y
	var fwd := -v.global_basis.z
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	flat = flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
	v.forward_speed = v.linear_velocity.dot(flat)
	var spd := v.forward_speed
	var active := v.controls_enabled and not v.is_destroyed
	var thr := v.throttle if active else 0.0
	var st := v.steer_input if active else 0.0
	var m := v.mass
	if v.is_destroyed:
		sunk = minf(sunk + delta / SINK_TIME, 1.0)

	# dört köşeden yüzdürme: dururken her nokta "draft" kadar batıktır
	var draft: float = v.spec.draft
	var k := m * 9.8 / (4.0 * draft) * (1.0 - sunk * 1.25 if sunk < 0.8 else 0.0)
	var damp := 1.1 * sqrt(m * 9.8 / draft * m) / 4.0
	var hw := float(v.spec.wid) * 0.42
	var hl := float(v.spec.len) * 0.4
	var wet := 0
	for c: Vector2 in [Vector2(-hw, -hl), Vector2(hw, -hl), Vector2(-hw, hl), Vector2(hw, hl)]:
		var off := v.global_basis * Vector3(c.x, -FLOAT - draft, c.y)
		var p := v.global_position + off
		var depth := LEVEL - p.y
		if depth <= 0.0 or not is_water(p):
			continue
		wet += 1
		var vel := v.linear_velocity + v.angular_velocity.cross(off)
		v.apply_force(Vector3.UP * maxf(minf(depth, draft * 3.5) * k - vel.y * damp, -m * 2.0), off)
	in_water = wet >= 2
	v.grounded_wheels = 0
	if not in_water:
		if v.global_position.y < 1.6 and v.global_position.x > City.MID_SEA:  # karaya savrulmuş
			v.apply_central_force(-v.linear_velocity * Vector3(1, 0, 1) * m * 3.5)
		v._steer = move_toward(v._steer, 0.0, delta * 3.0)
		return

	# sığlık (yalnızca kıtanın yatık kumsalı; adalar diktir): kumsala oturan tekne sürtünerek durur, yalnızca geri çıkabilir
	var shoal := Isles.height(v.global_position.x, v.global_position.z) if absf(v.global_position.x - City.COAST_X + 60.0) < 60.0 else -9.0
	if shoal > -0.35:
		v.apply_central_force(-v.linear_velocity * Vector3(1, 0, 1) * m * (3.5 if thr >= -0.05 else 0.3))
		if thr > 0.0:
			thr = 0.0
	var top := v.max_speed
	var acc := v.engine_force / m
	var a := -spd * 0.02
	if thr > 0.05:
		a += thr * acc * (1.3 if spd < 0.0 else clampf((1.0 - spd / top) * 2.6, 0.0, 1.0))
	elif thr < -0.05:
		a += thr * acc * (1.15 if spd > 0.5 else 0.6 * clampf(1.0 + spd / (top * 0.2), 0.0, 1.0))
	else:
		a -= spd * 0.16 + spd * absf(spd) * 0.004
	if v.handbrake and active:  # tornistan: suyu ileri basıp keser
		a -= clampf(spd * 2.0, -acc * 1.2, acc * 1.2)
	if v.is_destroyed:
		a -= spd * 0.8
	var right := flat.cross(Vector3.UP)
	var lat := v.linear_velocity.dot(right)
	v.apply_central_force((flat * a - right * lat * float(v.spec.grip)) * m)

	# dönüş: pervane itkisi dümeni besler; durunca yalnızca gaz verilince döner
	var sens := maxf(v.steer_sens, 0.7)
	v._steer = move_toward(v._steer, -st * float(v.spec.steer), delta * 4.0 * sens * float(v.spec.steer))
	var bite := clampf(absf(spd) / 7.0, 0.0, 1.0) * (1.0 - 0.38 * clampf(absf(spd) / top, 0.0, 1.0))
	var want := v._steer * (bite * signf(spd) if absf(spd) > 0.5 else 0.0)
	want += v._steer * maxf(thr, 0.0) * 0.4 * (1.0 - clampf(absf(spd) / 7.0, 0.0, 1.0))
	if v.handbrake and active:
		want *= 1.35
	var err := clampf(want - v.angular_velocity.dot(up), -2.0, 2.0)
	var inv: Vector3 = v.get_inverse_inertia_tensor() * up
	v.apply_torque(up * err * 4.0 / maxf(inv.dot(up), 0.000001))


# ---------------------------------------------------------------- görüntü

func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var sp := car.forward_speed
	var top := maxf(float(car.spec.max), 1.0)
	var k := clampf(absf(sp) / top, 0.0, 1.0)
	_phase += delta * (1.0 + k * 1.6)
	var rough := 1.0 + Weather.rain * 1.6 + Weather.cloud * 0.4
	var calm := 1.0 if car.type == "motorboat" else 0.75
	var bob := sin(_phase * 1.1) * 0.035 * rough
	var want_p := sin(_phase * 0.9 + 1.0) * 0.016 * rough + (0.115 * sin(minf(k * 1.7, 1.0) * PI * 0.5) * (1.0 - 0.45 * k) if sp > 0.0 else -0.03 * k)
	want_p += sin(_phase * 6.5) * 0.012 * k * rough
	if car.braking():
		want_p -= 0.07 * k
	var want_r := sin(_phase * 0.7) * 0.03 * rough + car.steer_amount() * 0.3 * k
	_pitch = lerpf(_pitch, want_p * calm, 1.0 - exp(-delta * 3.5))
	_roll = lerpf(_roll, want_r * calm, 1.0 - exp(-delta * 4.0))
	tilt.transform = Transform3D(Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _roll), Vector3(0.0, bob + 0.1 * k * calm, 0.0))
	_update_foam(delta, k, sp)


const WAKE := 0.5               # köpük lekesinin boyu: sürat teknesi, balıkçı, pruvadan sıçrayan
const WAKE_BIG := 0.62
const SPRAY := 0.6

static var _foam_meshes := {}      # "boy|düz mü" -> köpük lekesi: bütün tekneler aynı mesh ve malzemeyi kullanır


## Açılışta çağrılır: ilk tekne görününce oyun takılmasın.
static func prepare() -> void:
	for s: float in [WAKE, WAKE_BIG]:
		_foam_mesh(s, true)
	_foam_mesh(SPRAY, false)
	for f: String in FILES.values():
		if ResourceLoader.exists(DIR + f + ".glb"):
			var src: Node3D = ModelSet.scene(DIR + f + ".glb").instantiate()
			ModelSet._material(f, src.get_node("body"))
			src.free()


static func _foam_mesh(size: float, flat: bool) -> Mesh:
	var key := "%.2f|%s" % [size, flat]
	if _foam_meshes.has(key):
		return _foam_meshes[key]
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = FOAM
	mat.roughness = 1.0
	mat.albedo_texture = soft_dot()
	var m: PrimitiveMesh
	if flat:
		var d := PlaneMesh.new()
		d.size = Vector2(size, size) * 2.6
		m = d
	else:
		var q := QuadMesh.new()
		q.size = Vector2(size, size)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true  # henüz doğmamış taneciğin boyu sıfırdır; yoksa siyah leke olarak çizilir
		m = q
	m.material = mat
	_foam_meshes[key] = m
	return m


func _foam_part(amount: int, life: float, size: float, flat: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.emitting = false
	p.top_level = true
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.mesh = _foam_mesh(size, flat)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.add_point(0.08, Color(1, 1, 1, 0.5 if flat else 0.65))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
	p.color_ramp = g
	add_child(p)
	return p


## İz: kıçtan yayılan köpük lekeleri; pruvanın iki yanından sıçrayan su.
func _make_foam(big: bool) -> void:
	for s in [-1.0, 1.0]:
		var w := _foam_part(70, 3.2, WAKE_BIG if big else WAKE, true)
		var c := Curve.new()
		c.add_point(Vector2(0, 0.45))
		c.add_point(Vector2(1, 1.7))
		w.scale_amount_curve = c
		w.scale_amount_min = 0.7
		w.scale_amount_max = 1.3
		w.direction = Vector3(s, 0, 0)
		w.spread = 12.0
		w.flatness = 1.0
		w.gravity = Vector3.ZERO
		w.damping_min = 0.3
		w.damping_max = 0.6
		w.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		w.emission_box_extents = Vector3(0.4, 0.0, 0.3)
		_wake.append(w)
		var b := _foam_part(34, 0.7, SPRAY, false)
		b.direction = Vector3(s * 1.0, 0.8, 0.3)
		b.spread = 18.0
		b.gravity = Vector3(0, -9.0, 0)
		b.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		b.emission_box_extents = Vector3(0.1, 0.05, 0.9)
		_spray.append(b)


func _update_foam(delta: float, k: float, sp: float) -> void:
	var t := car.get_global_transform_interpolated() if car.is_inside_tree() else Transform3D()
	var wet := in_water or (car.remote and is_water(t.origin) and t.origin.y < 1.2)
	var fwd := -t.basis.z
	var yaw := Basis(Vector3.UP, atan2(-fwd.x, -fwd.z))
	var hw := float(car.spec.wid) * 0.5
	var hl := float(car.spec.len) * 0.5
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var w := _wake[i]
		w.emitting = wet and absf(sp) > 1.5 and not car.is_destroyed
		w.global_transform = Transform3D(yaw, Vector3(t.origin.x, 0.02 + i * 0.006, t.origin.z) + yaw * Vector3(s * hw * 0.55, 0.0, hl * 0.95 if sp >= 0.0 else -hl))
		w.initial_velocity_min = 0.2 + k * 0.9
		w.initial_velocity_max = 0.5 + k * 1.7
		var b := _spray[i]
		b.emitting = wet and sp > 5.0 and not car.is_destroyed
		b.global_transform = Transform3D(yaw, Vector3(t.origin.x, 0.12, t.origin.z) + yaw * Vector3(s * hw * 0.85, 0.0, -hl * lerpf(0.5, 0.12, k)))
		b.initial_velocity_min = 0.8 + k * 1.8
		b.initial_velocity_max = 1.6 + k * 3.2
	_splash_cd -= delta
	if wet and not _was_in and _splash_cd <= 0.0 and car.linear_velocity.y < -2.5:
		splash(get_tree().current_scene, Vector3(t.origin.x, 0.1, t.origin.z), 1.6)
		_splash_cd = 1.5
	_was_in = wet


static var _dot: GradientTexture2D


## Kenarı yumuşak yuvarlak leke: köpük ve su damlası.
static func soft_dot() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.add_point(0.45, Color(1, 1, 1, 0.75))
		g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.width = 64
		_dot.height = 64
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
	return _dot


## Suya düşen bir şeyin sıçrattığı su (bir kerelik).
static func splash(parent: Node, p: Vector3, k := 1.0) -> void:
	Sfx.play("splash", p, linear_to_db(clampf(0.45 * k, 0.1, 1.0)), randf_range(0.9, 1.1), 10.0)
	var c := CPUParticles3D.new()
	c.one_shot = true
	c.explosiveness = 0.9
	c.amount = int(26 * k)
	c.lifetime = 1.0
	c.direction = Vector3.UP
	c.spread = 42.0
	c.initial_velocity_min = 2.0 * sqrt(k)
	c.initial_velocity_max = 5.0 * sqrt(k)
	c.gravity = Vector3(0, -9.8, 0)
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5) * sqrt(k)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(FOAM.r, FOAM.g, FOAM.b, 0.8)
	mat.albedo_texture = soft_dot()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true  # henüz doğmamış taneciğin boyu sıfırdır; yoksa siyah leke olarak çizilir
	q.material = mat
	c.mesh = q
	c.position = p
	parent.add_child(c)
	c.emitting = true
	c.finished.connect(c.queue_free)
