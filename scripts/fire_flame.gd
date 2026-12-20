class_name FireFlame
extends Node3D
## Tek bir alev öbeği (FireDept). hp 0..1: alevin gücü; su düşürür, sulanmayınca yavaşça büyür.
## Görüntüsü hp ile büyüyüp küçülür; hp sıfırlanınca söner (buhar çıkarır) ve kendini siler.

const MIN_SCALE := 0.3

var hp := 0.6
var out := false
var _fire: CPUParticles3D
var _t := 0.0

static var _flame_mesh: Mesh
static var _puff_mesh: Mesh


static func _meshes() -> void:
	if _flame_mesh:
		return
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var s := CylinderMesh.new()  # alçak çokgen alev dili: koni
	s.top_radius = 0.0
	s.bottom_radius = 0.42
	s.height = 1.25
	s.radial_segments = 5
	s.rings = 1
	s.material = m
	_flame_mesh = s
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.vertex_color_use_as_albedo = true
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var p := SphereMesh.new()
	p.radius = 0.45
	p.height = 0.9
	p.radial_segments = 6
	p.rings = 3
	p.material = pm
	_puff_mesh = p


func _ready() -> void:
	_meshes()
	_t = randf() * 10.0
	_fire = CPUParticles3D.new()
	_fire.mesh = _flame_mesh
	_fire.amount = 26
	_fire.lifetime = 0.95
	_fire.local_coords = true
	_fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_fire.emission_box_extents = Vector3(0.75, 0.1, 0.55)
	_fire.direction = Vector3.UP
	_fire.spread = 10.0
	_fire.initial_velocity_min = 1.8
	_fire.initial_velocity_max = 3.4
	_fire.gravity = Vector3(0, 1.4, 0)
	_fire.particle_flag_rotate_y = true
	_fire.angle_min = 0.0
	_fire.angle_max = 360.0
	_fire.scale_amount_min = 1.0
	_fire.scale_amount_max = 1.7
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.8))
	sc.add_point(Vector2(0.2, 1.0))
	sc.add_point(Vector2(1.0, 0.1))
	_fire.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.86, 0.3, 1.0))
	g.set_color(1, Color(0.35, 0.05, 0.02, 0.0))
	g.add_point(0.3, Color(1.0, 0.48, 0.06, 0.95))
	g.add_point(0.65, Color(0.85, 0.18, 0.03, 0.75))
	_fire.color_ramp = g
	_fire.visibility_aabb = AABB(Vector3(-2, -0.5, -2), Vector3(4, 5, 4))
	add_child(_fire)
	_apply()


## Suyun söndürmesi (saniyede rate). Söndüyse true.
func douse(amount: float) -> bool:
	if out:
		return false
	hp -= amount
	if hp <= 0.0:
		extinguish()
		return true
	_apply()
	return false


func grow(amount: float) -> void:
	if out:
		return
	hp = minf(hp + amount, 1.0)
	_apply()


func extinguish() -> void:
	if out:
		return
	out = true
	hp = 0.0
	_fire.emitting = false
	var puff := CPUParticles3D.new()
	puff.mesh = _puff_mesh
	puff.amount = 10
	puff.lifetime = 1.6
	puff.one_shot = true
	puff.explosiveness = 0.8
	puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	puff.emission_sphere_radius = 0.6
	puff.direction = Vector3.UP
	puff.spread = 35.0
	puff.initial_velocity_min = 1.0
	puff.initial_velocity_max = 2.4
	puff.gravity = Vector3(0, 1.2, 0)
	puff.scale_amount_min = 0.8
	puff.scale_amount_max = 1.8
	var g := Gradient.new()
	g.set_color(0, Color(0.92, 0.94, 0.96, 0.7))
	g.set_color(1, Color(0.8, 0.82, 0.85, 0.0))
	puff.color_ramp = g
	puff.position = Vector3.UP * 0.4
	add_child(puff)
	puff.emitting = true
	get_tree().create_timer(2.2, false).timeout.connect(queue_free)


func _apply() -> void:
	scale = Vector3.ONE * lerpf(MIN_SCALE, 1.0, hp)


func _process(delta: float) -> void:
	if out:
		return
	_t += delta
	_fire.speed_scale = 1.0 + 0.15 * sin(_t * 7.0)
