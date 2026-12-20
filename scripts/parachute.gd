class_name Parachute
extends Node3D
## Kanat paraşüt: dokuz gözlü, önden arkaya kavisli kubbe ve ipleri (yalnızca görüntü). OnFoot ve RemoteWalker
## taşır; open() ile açılır, drop() ile sırttan ayrılıp yere süzülür ve silinir.

const SPAN := 7.6
const CHORD := 2.5
const CELLS := 9
const LIFT := 5.6             # kubbenin ayaklardan yüksekliği
const ARC := 1.15             # kanadın iki ucu arasındaki açı (rad)
const RISER := 1.45           # iplerin birleştiği omuz hizası

static var _canopy: ArrayMesh
static var _lines: ArrayMesh

var _k := 0.0
var _t := 0.0
var _falling := false


func _ready() -> void:
	if _canopy == null:
		_make_meshes()
	for m: Mesh in [_canopy, _lines]:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		add_child(mi)
	_fit()


static func _point(u: float, v: float, under: bool) -> Vector3:
	var a := (u - 0.5) * ARC * 2.0
	var r := SPAN / (ARC * 2.0)
	var y := LIFT - r + cos(a) * r + (0.0 if under else 0.3 * sin(clampf(v * 1.15 + 0.12, 0.0, 1.0) * PI))
	return Vector3(sin(a) * r, y - v * 0.35, (v - 0.4) * CHORD)


static func _make_meshes() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for c in CELLS:
		var col := Color(0.92, 0.2, 0.14) if c % 2 == 0 else Color(0.97, 0.96, 0.92)
		if c == CELLS / 2:
			col = Color(0.98, 0.74, 0.12)
		var u0 := float(c) / CELLS
		var u1 := float(c + 1) / CELLS
		for s in 4:
			var v0 := s / 4.0
			var v1 := (s + 1) / 4.0
			for under: bool in [false, true]:
				var q: Array[Vector3] = [_point(u0, v0, under), _point(u1, v0, under), _point(u1, v1, under), _point(u0, v1, under)]
				var order := [0, 1, 2, 0, 2, 3] if not under else [0, 2, 1, 0, 3, 2]
				st.set_color(col.darkened(0.25) if under else col)
				for i: int in order:
					st.add_vertex(q[i])
	st.generate_normals()
	_canopy = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_canopy.surface_set_material(0, m)
	var ln := SurfaceTool.new()
	ln.begin(Mesh.PRIMITIVE_LINES)
	for c in range(0, CELLS + 1, 2):
		var u := minf(float(c) / CELLS, 1.0)
		for v: float in [0.1, 0.8]:
			ln.add_vertex(_point(u, v, true))
			ln.add_vertex(Vector3(-0.22 if u < 0.5 else 0.22, RISER, 0.0))
	_lines = ln.commit()
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(0.16, 0.16, 0.18)
	_lines.surface_set_material(0, lm)


func _fit() -> void:
	var w := lerpf(0.12, 1.0, _k)
	scale = Vector3(w * (1.0 + sin(_t * 9.0) * 0.06 * (1.0 - _k)), lerpf(0.75, 1.0, _k), w)


func _process(delta: float) -> void:
	_t += delta
	if _falling:
		return
	_k = move_toward(_k, 1.0, delta / 0.7)
	_fit()


## Sırttan ayrılır: kubbe söner, yere süzülür.
func drop() -> void:
	if _falling:
		return
	_falling = true
	var at := global_transform
	var home := get_tree().current_scene
	get_parent().remove_child(self)
	home.add_child(self)
	global_transform = at
	reset_physics_interpolation()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "scale:y", 0.06, 1.3).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "position", position + at.basis.z.normalized() * 3.0 + Vector3.UP * 0.1, 1.3)
	tw.chain().tween_interval(2.5)
	tw.chain().tween_property(self, "scale", Vector3.ONE * 0.01, 0.4)
	tw.chain().tween_callback(queue_free)
