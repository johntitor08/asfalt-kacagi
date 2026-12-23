class_name Zombie
extends Humanoid
## Ada zombisi. Topraktan kalkar, oyuncuyu görünce (ya da silah sesi duyunca) üstüne yürür, yetişince vurur.
## Üç türü var: ağır yürüyen, koşan ve dev. Suya girmez, iskeleye çıkabilir. Vurmak suç değildir (Combat
## "monster" der), kafadan isabet 2.5 kat hasar verir. Doğuran ve ödülü veren Monsters'tır.

enum { WALKER, RUNNER, BRUTE }
const KINDS := [
	{"hp": 60.0, "speed": 1.9, "dmg": 8.0, "pay": 25, "size": 1.0, "pitch": 1.0},
	{"hp": 42.0, "speed": 5.4, "dmg": 7.0, "pay": 40, "size": 0.96, "pitch": 1.25},
	{"hp": 460.0, "speed": 2.7, "dmg": 26.0, "pay": 250, "size": 1.5, "pitch": 0.62},
]
const HEAD_MULT := 2.5
const REACH := 1.55
const WINDUP := 0.38           # kolunu kaldırması: bu sürede geri çekilen vurulmaz
const RISE_TIME := 1.5
const CORPSE := 9.0            # yerde yatma süresi, sonra toprağa çöker

static var _skins := {}        # doku -> ShaderMaterial (bütün zombiler paylaşır)
static var _shader: Shader
static var _face_mesh: ArrayMesh

var game: Game
var monsters: Monsters
var isle := 0
var kind := WALKER
var in_wave := false
var alerted := false
var wants_despawn := false
var rising := 0.0
var _swing := -1.0
var _cd := 0.0
var _think := 0.0
var _dir := Vector3.ZERO
var _push := Vector3.ZERO
var _speed := 0.0
var _wander := Vector3.INF
var _stuck := 0.0
var _side_t := 0.0
var _side := 1.0
var _moan := 0.0
var _dead_t := 0.0


func spec() -> Dictionary:
	return KINDS[kind]


func _ready() -> void:
	look_seed = randi() | 1
	super._ready()
	add_to_group("zombies")
	set_meta("canavar", self)
	health = spec().hp
	_moan = randf_range(0.5, 6.0)
	var k: float = spec().size
	_visual.scale = Vector3.ONE * k
	if kind == BRUTE:
		for cs in get_children():
			if cs is CollisionShape3D:
				var cap := (cs as CollisionShape3D).shape as CapsuleShape3D
				cap.radius = 0.55
				cap.height = 1.8 * k
				(cs as CollisionShape3D).position.y = 0.9 * k
	_visual.hold = 2  # iki kolu ileri uzanır
	_rot()
	_face()


## Kodla çizilen modelde solgun yeşil ten ve soluk giysiler.
func _customize_look(m: HumanModel) -> void:
	m.skin_color = Color(0.46, 0.58, 0.36)
	m.shirt_color = m.shirt_color.lerp(Color(0.25, 0.24, 0.2), 0.65)
	m.pants_color = m.pants_color.lerp(Color(0.16, 0.15, 0.12), 0.6)


## Hazır karakterin dokusu: ten yeşile döner, giysiler solar ve kirlenir.
func _rot() -> void:
	if not _visual.is_kenney():
		return
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_nearest;
void fragment() {
	vec3 c = texture(tex, UV).rgb;
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	float warm = smoothstep(0.015, 0.07, c.r - c.b) * step(c.b, c.r);
	vec3 cloth = mix(c, vec3(g) * vec3(1.0, 0.94, 0.8), 0.65) * 0.5;
	ALBEDO = mix(cloth, vec3(0.3, 0.43, 0.2) * (0.35 + pow(g, 0.7) * 0.75), warm);
	ROUGHNESS = 0.95;
}
"""
	for mi: MeshInstance3D in _visual.find_children("*", "MeshInstance3D", true, false):
		var src := mi.get_active_material(0) as BaseMaterial3D
		if src == null or src.albedo_texture == null:
			continue
		if not _skins.has(src.albedo_texture):
			var m := ShaderMaterial.new()
			m.shader = _shader
			m.set_shader_parameter("tex", src.albedo_texture)
			_skins[src.albedo_texture] = m
		mi.material_override = _skins[src.albedo_texture]


## Karanlıkta parlayan çatık gözler ve dişli ağız: tek ağ, bütün zombiler paylaşır.
func _face() -> void:
	if _face_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k: float in [-1.0, 1.0]:
			_quad(st, Vector3(k * 0.082, 0.128, 0.176), Vector2(0.078, 0.05), k * 0.38, Color(0.05, 0.05, 0.03))
			_quad(st, Vector3(k * 0.082, 0.126, 0.178), Vector2(0.056, 0.03), k * 0.38, Color(1.0, 0.75, 0.1))
			_quad(st, Vector3(k * 0.024, 0.066, 0.178), Vector2(0.014, 0.018), 0.2, Color(0.75, 0.72, 0.5))
		_quad(st, Vector3(0.0, 0.056, 0.176), Vector2(0.11, 0.05), 0.06, Color(0.16, 0.02, 0.02))
		_quad(st, Vector3(-0.006, 0.043, 0.178), Vector2(0.014, 0.016), -0.15, Color(0.7, 0.66, 0.45))
		_face_mesh = st.commit()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_face_mesh.surface_set_material(0, m)
	var mi := MeshInstance3D.new()
	mi.mesh = _face_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _visual.is_kenney():
		var b := BoneAttachment3D.new()
		b.bone_name = "head"
		_visual._skel.add_child(b)
		b.add_child(mi)
	elif _visual.is_ready_made():  # kendi modelimiz: baş ekleminden göz hizasına
		_visual.head.add_child(mi)
		mi.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 0.72), Vector3(0, 0.055, 0.012))
	else:
		_visual.head.add_child(mi)
		mi.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 0.52), Vector3(0, 0.084, -0.043))


static func _quad(st: SurfaceTool, at: Vector3, size: Vector2, roll: float, col: Color) -> void:
	var b := Basis(Vector3.BACK, roll)
	var p: Array[Vector3] = []
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		p.append(at + b * Vector3(c.x * size.x * 0.5, c.y * size.y * 0.5, 0.0))
	st.set_normal(Vector3.BACK)
	st.set_color(col)
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.add_vertex(p[k])


## Topraktan kalkarak doğar.
func rise() -> void:
	rising = RISE_TIME
	_visual.position.y = -1.9 * float(spec().size)
	Combat.puff(get_parent(), global_position + Vector3.UP * 0.2, Color(0.24, 0.18, 0.12, 0.8), 0.7, 0.9, false)
	Sfx.play("zombie", global_position, -2.0, float(spec().pitch) * randf_range(0.85, 1.0), 10.0)


## Mermi isabeti (Monsters.hit). Öldüyse true.
func shot(dmg: float, at: Vector3, from: Vector3, _part: Node) -> bool:
	if is_destroyed:
		return false
	var head := at.y - global_position.y > (1.42 if _visual.is_ready_made() and not _visual.is_kenney() else 1.3) * float(spec().size)
	take_hit(dmg * (HEAD_MULT if head else 1.0), from)
	return is_destroyed


func _on_shot(_from: Vector3) -> void:
	alerted = true


func _on_knocked(_v: Vehicle) -> void:
	alerted = true


func alive() -> bool:
	return not is_destroyed and not is_queued_for_deletion()


# ---------------------------------------------------------------- hareket

func _physics_process(delta: float) -> void:
	if rising > 0.0:
		rising -= delta
		var u := clampf(1.0 - rising / RISE_TIME, 0.0, 1.0)
		_visual.position.y = lerpf(-1.9 * float(spec().size), 0.0, smoothstep(0.0, 1.0, u))
		aiming = true
		animate(delta, 0.6)
		if is_destroyed:
			rising = 0.0
			_visual.position.y = 0.0
		return
	check_vehicle_hits(delta)
	if update_down(delta):
		aiming = false
		animate(delta, 0.0)
		if is_destroyed:
			_dead_t += delta
			if _dead_t > CORPSE:
				_visual.position.y -= delta * 0.35
				wants_despawn = _dead_t > CORPSE + 3.0
		return
	if global_position.y < -0.7:  # suya düştü
		wants_despawn = true
		return
	_cd = maxf(_cd - delta, 0.0)
	_side_t -= delta
	_think -= delta
	if _think <= 0.0:
		_think = 0.14
		_decide()
	_moan -= delta
	if _moan <= 0.0:
		_moan = randf_range(4.0, 10.0)
		Sfx.play("zombie", global_position + Vector3.UP * 1.5, -5.0 if alerted else -9.0, float(spec().pitch) * randf_range(0.88, 1.12), 9.0)
	_attack(delta)

	var dir := _dir
	var spd := _speed if _swing < 0.0 else 0.0
	if _side_t > 0.0:  # bir şeye takıldı: yandan dolan
		dir = dir.rotated(Vector3.UP, _side * 1.2)
	dir = _steer(dir)
	velocity.x = dir.x * spd + _push.x
	velocity.z = dir.z * spd + _push.z
	if is_on_floor():
		velocity.y = -0.5
		step_up(Vector3(velocity.x, 0.0, velocity.z), delta)
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	face_dir(dir, delta, 7.0)
	aiming = alerted
	animate(delta, spd)
	if spd > 0.5 and dir != Vector3.ZERO and get_real_velocity().length() < spd * 0.25:
		_stuck += delta
		if _stuck > 0.45:
			_stuck = 0.0
			_side_t = randf_range(0.5, 1.1)
			_side = 1.0 if randf() < 0.5 else -1.0
	else:
		_stuck = 0.0


## Hedefi seçer: gördüyse oyuncu, yoksa adada ağır ağır dolaşır.
func _decide() -> void:
	var t := monsters.prey()
	_push = monsters.crowd_push(self)
	if t != null:
		var d := global_position.distance_to(t.global_position)
		if d < monsters.notice() or in_wave:
			alerted = true
		if alerted and Vector2(t.global_position.x - global_position.x, t.global_position.z - global_position.z).length() < 90.0:
			var to := t.global_position - global_position
			to.y = 0.0
			_dir = to.normalized()
			_speed = 0.0 if to.length() < _reach(t) * 0.75 else float(spec().speed)
			return
	alerted = false
	if _wander == Vector3.INF or Vector2(_wander.x - global_position.x, _wander.z - global_position.z).length() < 1.5 or randf() < 0.004:
		_wander = Monsters.isle_point(isle, 0.35, 0.72)
	_dir = (_wander - global_position) * Vector3(1, 0, 1)
	_dir = _dir.normalized()
	_speed = 0.8


func _reach(t: Node3D) -> float:
	return REACH * (1.35 if kind == BRUTE else 1.0) + (1.6 if t is Vehicle else 0.0)


## Suya doğru gitmez: önü denizse kıyı boyunca döner.
func _steer(dir: Vector3) -> Vector3:
	if dir == Vector3.ZERO:
		return dir
	for a: float in [0.0, 0.7, -0.7, 1.4, -1.4]:
		var d := dir.rotated(Vector3.UP, a)
		if Monsters.walkable(isle, global_position + d * 0.9):
			return d
	return Vector3.ZERO


func _attack(delta: float) -> void:
	var t := monsters.prey()
	if _swing >= 0.0:
		_swing += delta
		if _swing >= WINDUP:
			_swing = -1.0
			_cd = 1.0
			if t != null and _close(t, _reach(t) + 0.35):
				Sfx.play("zombie_hit", global_position + Vector3.UP, -2.0, randf_range(0.9, 1.1), 6.0)
				if t is OnFoot:
					(t as OnFoot).take_hit(spec().dmg, global_position)
				elif t is Vehicle:
					(t as Vehicle).take_damage(float(spec().dmg) * 0.35)
		return
	if t != null and alerted and _cd <= 0.0 and _close(t, _reach(t)):
		_swing = 0.0
		face_dir(t.global_position - global_position, 1.0, 100.0)


func _close(t: Node3D, r: float) -> bool:
	var d := t.global_position - global_position
	return absf(d.y) < 1.7 * float(spec().size) and Vector2(d.x, d.z).length() < r


func _on_step(speed: float) -> void:
	if kind == BRUTE and is_on_floor():
		Sfx.play("step", global_position, -4.0 + speed, 0.5, 7.0)
