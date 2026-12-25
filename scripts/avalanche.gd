class_name Avalanche
extends Node3D
## Çığ: zirvedeki kar kopar ve pist boyunca iner. Önünde yuvarlanan topaklar, üstünde toz bulutu. Oyuncu çok
## öne geçerse hızlanır, dibe varınca durup dağılır. Yetişirse Ski.buried çağrılır.

const CLUMPS := 230
const START := 4.0
const CRUISE := 16.5
const REACH := 46.0             # yarı genişlik

var ski: Ski
var running := false
var front := 0.0                # önünün pistteki yolu (m, çıkıştan)
var speed := 0.0
var level := 0                  # her kurtuluştan sonra biraz hızlanır
var _t := 0.0
var _mm: MultiMesh
var _view: MultiMeshInstance3D
var _seed: Array[Vector4] = []
var _dust: CPUParticles3D
var _spray: CPUParticles3D
var _rumble: AudioStreamPlayer
var _fade := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 1.7
	sm.radial_segments = 7
	sm.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.97, 0.985, 1.0)
	m.emission_enabled = true
	m.emission = Color(0.8, 0.88, 1.0)
	m.emission_energy_multiplier = 0.16
	m.roughness = 0.95
	sm.material = m
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = sm
	_mm.instance_count = CLUMPS
	_view = MultiMeshInstance3D.new()
	_view.multimesh = _mm
	_view.custom_aabb = AABB(Vector3(SkiSite.CX - 160.0, -10.0, SkiSite.END_Z - 60.0), Vector3(320.0, 260.0, SkiSite.RUN + 160.0))
	add_child(_view)
	var r := RandomNumberGenerator.new()
	r.seed = 40
	for k in CLUMPS:
		_seed.append(Vector4(r.randf_range(-1.0, 1.0), pow(r.randf(), 1.6), r.randf(), r.randf_range(0.35, 1.5)))
	_dust = _cloud(190, 2.4, 13.0, 0.85)
	_spray = _cloud(130, 1.0, 4.5, 0.9)
	_rumble = AudioStreamPlayer.new()
	_rumble.bus = "SFX"
	_rumble.volume_db = -60.0
	add_child(_rumble)


func _cloud(n: int, life: float, size: float, alpha: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(REACH * 0.8, 1.5, 5.0)
	p.direction = Vector3(0, 0.9, -0.6)
	p.spread = 35.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 9.0
	p.gravity = Vector3(0, -1.2, 0)
	p.damping_min = 1.0
	p.damping_max = 2.5
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	var c := Curve.new()
	c.add_point(Vector2(0, 0.35))
	c.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = c
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.18, Color(1, 1, 1, 1.0))
	g.add_point(0.5, Color(1, 1, 1, 0.8))
	p.color_ramp = g
	p.mesh = Dive._dot(size, Color(0.95, 0.97, 1.0, alpha))
	((p.mesh as QuadMesh).material as StandardMaterial3D).vertex_color_use_as_albedo = true
	p.emitting = false
	add_child(p)
	return p


func start() -> void:
	running = true
	visible = true
	front = -34.0
	speed = START
	_t = 0.0
	_fade = 1.0
	if _rumble.stream == null and Sfx.inst != null and Sfx.inst.lib.has("avalanche"):
		_rumble.stream = Sfx.inst.lib["avalanche"][0]
	_rumble.play()
	_dust.emitting = true
	_spray.emitting = true
	_draw(0.0)


func stop() -> void:
	running = false


func clear() -> void:
	running = false
	visible = false
	_fade = 0.0
	_rumble.stop()
	_dust.emitting = false
	_spray.emitting = false


## Oyuncunun önündeki mesafe (m); eksi: içinde.
func lead(p: Vector3) -> float:
	return SkiSite.TOP_Z - p.z - front


func step(delta: float, p: Vector3) -> void:
	_t += delta
	var gap := lead(p)
	var want := lerpf(7.5, CRUISE, smoothstep(-34.0, 110.0, front)) + (0.6 * mini(level, 4) + 3.5 * front / SkiSite.RUN) * smoothstep(20.0, 200.0, front)
	want *= 1.0 + 0.4 * smoothstep(26.0, 75.0, gap) - 0.3 * smoothstep(26.0, 8.0, gap)
	speed = move_toward(speed, want, delta * 4.5)
	front += speed * delta


func _process(delta: float) -> void:
	if not visible:
		return
	if not running:
		_fade = move_toward(_fade, 0.0, delta * 0.45)
		_dust.emitting = false
		_spray.emitting = false
		if _fade <= 0.0:
			clear()
			return
	_draw(delta)
	var cam := get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(_at(front, 0.0)) if cam else 200.0
	_rumble.volume_db = lerpf(-60.0, lerpf(-22.0, 1.0, smoothstep(160.0, 15.0, d)), sqrt(_fade))


func _at(run: float, side: float) -> Vector3:
	var z := SkiSite.TOP_Z - run
	var x := SkiSite.center_x(z) + side
	return Vector3(x, Lands.hill_y(x, z), z)


func _draw(delta: float) -> void:
	_t += delta if not running else 0.0
	var grow := smoothstep(-34.0, 60.0, front)
	for k in CLUMPS:
		var q := _seed[k]
		var roll := fposmod(q.z + _t * (0.5 + 0.35 * q.w), 1.0)      # öne yuvarlanır, sonra geride kalır
		var back := lerpf(-2.0, 30.0, q.y) - 6.0 * sin(roll * TAU)
		var side := q.x * REACH * lerpf(0.55, 1.0, grow) + sin(_t * 1.3 + k) * 1.5
		var curve := pow(absf(q.x), 2.0) * 16.0                       # uçları geride: hilal biçimi
		var p := _at(front - back - curve, side)
		var wide := Vector3(1.0 + 0.5 * q.z, 0.75, 0.8 + 0.4 * fposmod(q.z * 7.3, 1.0))
		var size := q.w * lerpf(1.0, 2.7, q.y) * lerpf(0.5, 1.0, grow) * (0.15 + 0.85 * _fade)
		p.y += size * 0.35 + absf(sin(roll * TAU)) * 2.2 * (1.0 if running else _fade)
		_mm.set_instance_transform(k, Transform3D(Basis(Vector3(0.8, 0.3, q.x).normalized(), -_t * 5.0 / q.w + k).scaled(wide * size), p))
	_dust.position = _at(front - 16.0, 0.0) + Vector3.UP * 3.0
	_spray.position = _at(front - 1.0, 0.0) + Vector3.UP * 0.8
