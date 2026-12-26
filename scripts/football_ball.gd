class_name FootballBall
extends CharacterBody3D
## Halı sahanın topu: yer çekimi, hava direnci, falso, sekme ve yuvarlanma. Direklere, ağa, panolara ve
## araçlara çarpar; insanlara çarpmayı maç (FootballMatch) ya da serbest top (Football) hesaplar.

const R := 0.125
const G := 9.8
const BOUNCE := 0.62
const ROLL := 1.7               # yerde yuvarlanırken yavaşlama (m/sn²)
const AIR := 0.012              # hava direnci
const HOME := FootballSite.CENTER + Vector3(0, R, 0)

var spin := 0.0                 # falso: + sola kıvrılır
var held := false               # kalecinin elinde: konumu başkası yazar
var netted := false             # ağlara gitti: orada söner
var kicked := 0                 # testler için
var _mesh: Node3D
var _snd := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | 2
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = R
	cs.shape = sh
	add_child(cs)
	_mesh = FootballSite.spawn("top")
	_mesh.scale = Vector3.ONE * R
	add_child(_mesh)


func place(p: Vector3) -> void:
	global_position = p
	velocity = Vector3.ZERO
	spin = 0.0
	held = false
	netted = false
	reset_physics_interpolation()


func kick(v: Vector3, falso := 0.0) -> void:
	velocity = v
	spin = falso
	held = false
	netted = false
	kicked += 1
	Sfx.play("ball", global_position, clampf(v.length() * 0.45 - 9.0, -9.0, 3.0), randf_range(0.95, 1.12), 9.0)


func grounded() -> bool:
	return global_position.y < R + 0.05


func _physics_process(delta: float) -> void:
	_snd -= delta
	if held:
		return
	step(delta)


func step(delta: float) -> void:
	var low := grounded() and absf(velocity.y) < 0.6
	if low:
		velocity.y = 0.0
		var h := Vector2(velocity.x, velocity.z)
		h = h.move_toward(Vector2.ZERO, (ROLL if not netted else 14.0) * delta)
		velocity.x = h.x
		velocity.z = h.y
	else:
		velocity.y -= G * delta
	var sp := velocity.length()
	velocity -= velocity * sp * AIR * delta
	if absf(spin) > 0.01 and sp > 3.0:
		velocity += Vector3.UP.cross(velocity.normalized()) * spin * sp * 0.05 * delta * 6.0
		spin = move_toward(spin, 0.0, delta * 1.2)
	var left := velocity * delta
	for i in 3:
		var c := move_and_collide(left, false, 0.001)
		if c == null:
			break
		var n := c.get_normal()
		var vn := velocity.dot(n)
		if vn >= 0.0:
			break
		var soft := netted or (c.get_collider() is Node and absf(global_position.x - FootballSite.X) > FootballSite.HL + 0.15 and absf(global_position.z - FootballSite.CENTER.z) < FootballSite.GOAL_HW + 0.1)
		var e := 0.08 if soft else (BOUNCE if n.y > 0.7 else 0.55)
		if n.y > 0.7 and vn > -1.1:
			e = 0.0
		velocity -= n * vn * (1.0 + e)
		if n.y > 0.7:  # sekerken yer sürtünmesi
			velocity.x *= 0.93
			velocity.z *= 0.93
		if soft and n.y < 0.7:
			velocity *= 0.35
		spin *= 0.4
		if vn < -2.0 and _snd <= 0.0:
			_snd = 0.08
			Sfx.play("ball" if n.y > 0.7 else "step", global_position, clampf(-vn * 0.8 - 14.0, -14.0, 0.0), 0.85, 7.0)
		left = c.get_remainder().bounce(n) * 0.5
	if global_position.y < R:
		global_position.y = R
	_roll(velocity * delta)


func _roll(d: Vector3) -> void:
	d.y = 0.0
	var l := d.length()
	if l > 0.0005:
		_mesh.global_basis = (Basis(Vector3.UP.cross(d / l), l / R) * _mesh.global_basis.orthonormalized()).scaled(Vector3.ONE * R)


## t saniye sonra nerede olur (yalnız yuvarlanma; engeller sayılmaz)?
func ahead(t: float) -> Vector3:
	var v := Vector3(velocity.x, 0, velocity.z)
	var sp := v.length()
	if sp < 0.05:
		return global_position
	var stop := sp / ROLL
	var u := minf(t, stop)
	return global_position + v / sp * (sp * u - 0.5 * ROLL * u * u)
