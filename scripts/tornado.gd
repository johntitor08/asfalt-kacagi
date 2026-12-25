class_name Tornado
extends Node3D
## Hortum: önceden bilinen bir yolda dolaşan rüzgâr alanı ve görüntüsü. Yolu iki yerden birindedir:
##  "yol"   Poyraz Yolu boyunca gidip gelir, yolu bir o yana bir bu yana keser
##  "deniz" Mercan açığında dolaşan su hortumu
## Kime ne yapacağına Storm karar verir; burası bir noktadaki rüzgârı (wind) ve ivmeyi (push) hesaplar.

const ROAD_Z := 6.0 * City.BLOCK
const CORE := [5.0, 6.5, 8.0, 10.0, 12.0]        # güce göre çekirdek yarıçapı (m)
const SPEED := [5.0, 6.0, 7.0, 8.5, 10.0]        # ilerleme hızı (m/s)
const POWER := [0.84, 0.94, 1.05, 1.15, 1.25]
const CEILING := 38.0                            # kaldırma bu yükseklikte biter
const TALL := 125.0
const SPIN := 26.0                               # çekirdekte dönen havanın hızı (m/s)
const PULL := 12.0
const LIFT := 30.0
const DRAG := 1.1
const GROW := 5.0                                # inme ve dağılma süresi (s)

var level := 1
var place := "yol"
var core := 5.0
var reach := 60.0
var strength := 0.0
var time := 0.0
var life := 0.0
var pinned := Vector3.INF     # testler: yolunda gitmez, burada durur
var _s0 := 0.0
var _dying := false
var _look: Array[ShaderMaterial] = []
var _bits: ShaderMaterial
var _spray: CPUParticles3D
var _lean := Vector2.ZERO
var _was := Vector3.ZERO


static func reach_of(n: int) -> float:
	return 55.0 + 9.0 * n


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	_build()


## Hortumu indirir. from: yoldaki başlangıç (m, INF: rastgele).
func start(where: String, n: int, secs: float, from := INF) -> void:
	place = where
	level = clampi(n, 1, 5)
	core = CORE[level - 1]
	reach = reach_of(level)
	time = 0.0
	life = secs
	strength = 0.0
	pinned = Vector3.INF
	_dying = false
	_s0 = from if from != INF else randf() * 2.0 * _span()
	visible = true
	global_position = path(0.0)
	_was = global_position
	_lean = Vector2.ZERO
	var sea := place == "deniz"
	for m in _look:
		m.set_shader_parameter("cekirdek", core)
		m.set_shader_parameter("toz", Color(0.72, 0.8, 0.84) if sea else Color(0.33, 0.29, 0.235))
		m.set_shader_parameter("acik", Color(0.66, 0.72, 0.75) if sea else Color(0.52, 0.54, 0.53))
	_bits.set_shader_parameter("cekirdek", core)
	_spray.color = Color(0.85, 0.92, 0.95, 0.3) if sea else Color(0.4, 0.36, 0.3, 0.3)
	_apply()


## at_once: hemen kaybolur; yoksa birkaç saniyede dağılır.
func stop(at_once := false) -> void:
	_dying = true
	if at_once:
		strength = 0.0
		visible = false
		_spray.emitting = false


func alive() -> bool:
	return visible


## Hâlâ güçlü mü (dağılmıyor)?
func menacing() -> bool:
	return visible and not _dying


# ---------------------------------------------------------------- yol

func _span() -> float:
	return 420.0 if place == "yol" else 440.0


## Başladıktan t saniye sonraki yeri.
func path(t: float) -> Vector3:
	var s: float = _s0 + float(SPEED[level - 1]) * t
	var w := _span()
	var u := w - absf(fposmod(s, 2.0 * w) - w)   # 0..w arasında gidip gelir
	var side := 38.0 * sin(TAU * s / 180.0) + 4.0 * sin(TAU * s / 61.0 + 1.0)
	if place == "deniz":
		return Vector3(City.COAST_X - 190.0 + side, 0.0, 260.0 + u)
	var x := 38.0 * City.BLOCK + 85.0 + u
	var z := ROAD_Z + side
	return Vector3(x, Lands.ground_y(x, z), z)


## Yolu bundan sonra ilk keseceği yer, en az `ahead` metre ileride: (x, z, kaç saniye sonra).
func next_crossing(ahead: float) -> Vector3:
	var dt := 0.1
	var t := time + ahead / float(SPEED[level - 1])
	var a := path(t)
	for i in 900:
		var b := path(t + dt)
		if (a.z - ROAD_Z) * (b.z - ROAD_Z) <= 0.0:
			return Vector3((a.x + b.x) * 0.5, ROAD_Z, t + dt * 0.5 - time)
		a = b
		t += dt
	return Vector3.ZERO


func flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


# ---------------------------------------------------------------- rüzgâr

## p'deki havanın hızı (m/s): çevrede döner, içeri çeker, çekirdekte yükselir.
func air(p: Vector3) -> Vector3:
	var out := Vector3(p.x - global_position.x, 0.0, p.z - global_position.z)
	var r := out.length()
	if r >= reach or strength <= 0.0:
		return Vector3.ZERO
	out = out / r if r > 0.05 else Vector3.RIGHT
	var f := _near(r)
	var h := maxf(p.y - global_position.y, 0.0)
	var up := smoothstep(core * 1.9, core * 0.7, r) * (1.0 - h / CEILING)
	return (Vector3(-out.z, 0.0, out.x) * SPIN * f - out * PULL * f * minf(r / core, 1.0) + Vector3.UP * LIFT * up) * float(POWER[level - 1]) * strength


func _near(r: float) -> float:
	return (1.0 if r < core else pow(core / r, 1.25)) * (1.0 - smoothstep(reach * 0.75, reach, r))


## Duran bir nesneye verdiği ivme.
func wind(p: Vector3) -> Vector3:
	return air(p) * DRAG


## v hızıyla giden nesnenin ivmesi: hava onu kendi hızına çeker (yakındayken daha çok).
func push(p: Vector3, v: Vector3) -> Vector3:
	var f := _near(flat_dist(p)) * strength
	return wind(p) - v * DRAG * f * f


func _physics_process(delta: float) -> void:
	if not visible:
		return
	time += delta
	if time > life:
		_dying = true
	strength = move_toward(strength, 0.0 if _dying else 1.0, delta / GROW)
	if _dying and strength <= 0.0:
		stop(true)
		return
	global_position = path(time) if pinned == Vector3.INF else pinned
	var v := (global_position - _was) / delta
	_was = global_position
	_lean = _lean.lerp(Vector2(v.x, v.z).limit_length(20.0) * -0.12, 1.0 - exp(-delta * 0.8))


# ---------------------------------------------------------------- görüntü

func _process(_delta: float) -> void:
	if visible:
		_apply()


func _apply() -> void:
	var light := lerpf(1.0, 0.16, DayNightCycle.night) + Weather.flash * 0.9
	if WebPort.compat():  # web çizim motoru düz renkleri koyu gösterir
		light *= 1.9
	for m in _look:
		m.set_shader_parameter("guc", strength)
		m.set_shader_parameter("isik", light)
		m.set_shader_parameter("yatis", _lean)
	_bits.set_shader_parameter("guc", smoothstep(0.6, 1.0, strength))
	_spray.emitting = strength > 0.7
	_spray.emission_ring_radius = core * 1.5
	_spray.emission_ring_inner_radius = core * 0.6


func _mat(shader: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	m.set_shader_parameter("doku", load("res://assets/doku/firtina.png"))
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


func _add(mesh: Mesh, m: ShaderMaterial, order: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-250, -20, -250), Vector3(500, 200, 500))
	m.render_priority = order
	add_child(mi)
	return mi


func _build() -> void:
	var tube := _tube(40, 34)
	var skirt := _tube(36, 6)
	for a: Array in [[tube, {"kat": 0.0, "boy": TALL}, 1], [tube, {"kat": 1.0, "boy": TALL}, 2], [skirt, {"etek": 1.0, "boy": TALL}, 3], [skirt, {"etek": 1.0, "kat": 1.0, "hiz": 0.7, "boy": TALL}, 4]]:
		var m := _mat("hortum", a[1])
		_look.append(m)
		_add(a[0], m, a[2])
	var cloud := _mat("hortum_bulut", {})
	_look.append(cloud)
	_add(_disc(230.0, 40, 12), cloud, 0).position.y = TALL + 4.0
	# dönen döküntü
	_bits = _mat("hortum_dokuntu", {})
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = 46
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var cols := [Color(0.42, 0.3, 0.19), Color(0.3, 0.22, 0.15), Color(0.24, 0.33, 0.16), Color(0.55, 0.56, 0.58), Color(0.5, 0.16, 0.12)]
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_color(i, cols[r.randi() % cols.size()])
		mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), r.randf(), r.randf()))
	var bits := MultiMeshInstance3D.new()
	bits.multimesh = mm
	bits.material_override = _bits
	bits.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bits.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 60, 120))
	add_child(bits)
	# yerden savrulan toz (denizde serpinti)
	_spray = CPUParticles3D.new()
	_spray.amount = 80
	_spray.lifetime = 1.6
	_spray.local_coords = false
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_spray.emission_ring_axis = Vector3.UP
	_spray.emission_ring_height = 1.5
	_spray.direction = Vector3.UP
	_spray.spread = 35.0
	_spray.initial_velocity_min = 5.0
	_spray.initial_velocity_max = 12.0
	_spray.orbit_velocity_min = 0.0
	_spray.gravity = Vector3(0, -4.0, 0)
	_spray.tangential_accel_min = 14.0
	_spray.tangential_accel_max = 26.0
	_spray.scale_amount_min = 2.0
	_spray.scale_amount_max = 5.0
	_spray.angle_max = 360.0
	_spray.scale_amount_curve = _swell()
	_spray.mesh = _soft_dot()
	_spray.emitting = false
	add_child(_spray)


## Tarayıcı gölgelendiricileri ilk çizişte derler ve oyun yarım saniyeyi aşkın donar. Görünmez bir kopyayı
## açılışta, menüdeyken kameranın önünde birkaç kare çizdirir (WebPort.warm_lights'tan sonra).
func warm(cam: Node3D) -> void:
	if visible:
		return
	var t := Time.get_ticks_msec()
	for m in _look:
		m.set_shader_parameter("guc", 0.0)
	_bits.set_shader_parameter("guc", 0.0)
	var copy := Node3D.new()
	cam.add_child(copy)
	for c in get_children():
		var d := c.duplicate() as GeometryInstance3D
		copy.add_child(d)
		if d is CPUParticles3D:
			var p := d as CPUParticles3D
			p.color = Color(1, 1, 1, 0)
			p.custom_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 120, 120))
			p.emitting = true
		for k in 2:
			await get_tree().process_frame
	copy.queue_free()
	print("[web] hortum hazir: %d ms" % (Time.get_ticks_msec() - t))


## Toz tanesi büyüyerek açılır, sonunda söner.
func _swell() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.25))
	c.add_point(Vector2(0.45, 1.0))
	c.add_point(Vector2(1.0, 0.0))
	return c


func _soft_dot() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var g := GradientTexture2D.new()
	g.width = 48
	g.height = 48
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.8))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	g.gradient = ramp
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = g
	q.material = m
	return q


## Birim silindir ağı: biçimini gölgelendirici verir. UV.x çevre, UV.y yükseklik.
static func _tube(around: int, up: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in up + 1:
		for i in around + 1:
			var a := TAU * i / around
			st.set_uv(Vector2(float(i) / around, float(j) / up))
			st.set_normal(Vector3(cos(a), 0, sin(a)))
			st.add_vertex(Vector3(cos(a), float(j) / up, sin(a)))
	_grid(st, around, up)
	return st.commit()


static func _disc(radius: float, around: int, rings: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rings + 1:
		for i in around + 1:
			var a := TAU * i / around
			var p := Vector2(cos(a), sin(a)) * float(j) / rings
			st.set_uv(p)
			st.set_normal(Vector3.DOWN)
			st.add_vertex(Vector3(p.x * radius, 0.0, p.y * radius))
	_grid(st, around, rings)
	return st.commit()


static func _grid(st: SurfaceTool, around: int, rows: int) -> void:
	for j in rows:
		for i in around:
			var k := j * (around + 1) + i
			for q: int in [k, k + 1, k + around + 1, k + 1, k + around + 2, k + around + 1]:
				st.add_index(q)
