class_name WorldMarker
extends Node3D
## Uzaktan görülen parlak ışık sütunu + yerde nabız atan halka + (isteğe bağlı) yazı.
## ring = true ise ayrıca yarış kontrol noktası çemberi gösterir (set_ring_dir ile yönlenir).

var color := Color(1.0, 0.85, 0.2)
var height := 60.0
var radius := 1.4
var label := ""
var ring := false
var label_size := 0.03    # yazının boyu (m/piksel)

var _disc: MeshInstance3D
var _ring: MeshInstance3D
var _mats: Array[StandardMaterial3D] = []
var _t := 0.0
var _rest := 0.0
var _pillar_mat: StandardMaterial3D
var _disc_mat: StandardMaterial3D
var _label: Label3D
var _fade := 1.0


func _glow_mat(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	m.no_depth_test = false
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	_mats.append(m)
	return m


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var pillar := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius * 0.6
	cm.bottom_radius = radius
	cm.height = height
	cm.cap_top = false
	cm.cap_bottom = false
	_pillar_mat = _glow_mat(0.28)
	cm.material = _pillar_mat
	pillar.mesh = cm
	pillar.position.y = height * 0.5
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pillar)

	_disc = MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = radius * 2.6
	dm.bottom_radius = radius * 2.6
	dm.height = 0.05
	_disc_mat = _glow_mat(0.45)
	dm.material = _disc_mat
	_disc.mesh = dm
	_disc.position.y = 0.3
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_disc)

	if ring:
		_ring = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 4.3
		tm.outer_radius = 5.0
		tm.material = _glow_mat(0.7)
		_ring.mesh = tm
		_ring.position.y = 4.8
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ring)

	if label != "":
		var l := Label3D.new()
		l.text = label
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.font_size = 72
		l.pixel_size = label_size
		l.outline_size = 18
		l.modulate = color.lightened(0.3)
		l.position.y = 4.5 if label_size > 0.02 else 3.2
		add_child(l)
		_label = l


func set_color(c: Color) -> void:
	color = c
	for m in _mats:
		m.albedo_color = Color(c.r, c.g, c.b, m.albedo_color.a)


## Yarış çemberini verilen yöne baksın diye döndürür.
func set_ring_dir(dir: Vector3) -> void:
	if _ring == null:
		return
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	_ring.basis = Basis.looking_at(dir.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)


func _process(delta: float) -> void:
	_t += delta
	_rest -= delta
	if _rest > 0.0:
		return
	var eye := get_viewport().get_camera_3d()
	if not is_visible_in_tree() or (eye and eye.global_position.distance_squared_to(global_position) > 62500.0):
		_rest = 0.4  # uzaktaki ya da gizli işaret canlandırılmaz
		_fade = 1.0
	var s := 1.0 + sin(_t * 3.0) * 0.12
	_disc.scale = Vector3(s, 1.0, s)
	# Kamera sütunun içine/yakınına girince sütun ve yazı soluklaşır (ekranı kaplamasın)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var d := Vector2(cam.global_position.x - global_position.x, cam.global_position.z - global_position.z).length()
		var target := clampf((d - radius * 1.5) / (radius * 3.0), 0.12, 1.0)
		_fade = move_toward(_fade, target, delta * 4.0)
		_pillar_mat.albedo_color.a = 0.28 * _fade
		_disc_mat.albedo_color.a = 0.45 * maxf(_fade, 0.45)
		if _label:
			var la := clampf(_fade * 1.4 - 0.2, 0.0, 1.0)
			_label.modulate.a = la
			_label.outline_modulate.a = la
