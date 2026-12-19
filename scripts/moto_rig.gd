class_name MotoRig
extends Node3D
## Motosikletin görüntüsü (tools/blender/motosiklet.py'nin modeli) ve sürücüsünün bağlandığı iskelet.
## Fizik gövdesi (Vehicle) hep dik durur; virajda yatma, ön tekerin kalkması, yan ayakta durma ve yere
## devrilme yalnızca burada, görüntüde olur. Orijin iki tekerin ortasında, zemindedir; ön taraf -Z.

const PATH := "res://assets/models/araclar/motosiklet.glb"
const AXLE := 0.7            # dingil mesafesinin yarısı
const HEAD := Vector3(0.0, 0.93, 0.44)   # direksiyon boynu (model uzayı, +Z ön)
const HUB := Vector3(0.0, 0.31, 0.70)    # ön teker göbeği
const SEAT := Vector3(0.0, 0.80, 0.24)   # sürücünün kalçası (araç yönünde: +Z arka)
const MAX_LEAN := 0.82
const PARK_LEAN := 0.17      # yan ayakta, sola
const FALL_LEAN := 1.38

var car: Vehicle
var lean := 0.0              # + sola yatık (rad)
var fallen := false          # devrildi, biri binene kadar yerde yatar
var susp := [Vehicle.REST, Vehicle.REST]  # ön ve arka süspansiyon boyu (Vehicle yazar)

var _model: Node3D
var _steer_node: Node3D
var _front: Node3D
var _rear: Node3D
var _spin_f: Node3D
var _spin_r: Node3D
var _fall_side := 1.0
var _yaw := INF
var _yaw_rate := 0.0
var _rake := Basis()


## Modeli kurar; ModelSet.build_car ile aynı anahtarları döndürür.
func build(v: Vehicle) -> Dictionary:
	car = v
	var nominal := Vehicle.REST - ModelSet.REST_SINK
	position.y = -0.2 - nominal - v.wheel_r
	var src: Node3D = ModelSet.scene(PATH).instantiate()
	_model = Node3D.new()
	_model.name = "Govde"
	_model.rotation.y = PI
	add_child(_model)
	var body: MeshInstance3D = src.get_node("body")
	var mat := ModelSet._material("motosiklet", body).duplicate() as ShaderMaterial
	mat.set_shader_parameter("paint_to", Vector3(v.body_color.r, v.body_color.g, v.body_color.b))
	mat.set_shader_parameter("recolor", 1.0)
	var d := HUB - HEAD
	_rake = Basis(Vector3.RIGHT, -atan2(d.z, -d.y))  # yerel -Y, boyundan göbeğe iner
	_steer_node = Node3D.new()
	_steer_node.transform = Transform3D(_rake, HEAD)
	_model.add_child(_steer_node)
	_front = Node3D.new()
	_front.transform = Transform3D(_rake.inverse(), Vector3(0.0, -d.length(), 0.0))
	_steer_node.add_child(_front)
	_spin_f = Node3D.new()
	_front.add_child(_spin_f)
	_rear = Node3D.new()
	_rear.position = Vector3(0.0, HUB.y, -AXLE)
	_model.add_child(_rear)
	_spin_r = Node3D.new()
	_rear.add_child(_spin_r)
	var paint: Array[MeshInstance3D] = []
	for part: Array in [["body", _model, Transform3D.IDENTITY], ["fork", _steer_node, Transform3D(_rake.inverse(), Vector3.ZERO)],
			["wheel-front", _spin_f, Transform3D.IDENTITY], ["wheel-back", _spin_r, Transform3D.IDENTITY]]:
		var mi: MeshInstance3D = src.get_node(String(part[0]))
		mi.owner = null
		src.remove_child(mi)
		(part[1] as Node3D).add_child(mi)
		mi.transform = part[2]
		mi.material_override = mat
		paint.append(mi)
	src.free()
	var y := position.y
	return {
		"lights": {"hx": 0.0, "hy": y + 0.9, "hz": -0.62, "by": y + 0.845, "bz": 0.945},
		"door": null, "wheel": null, "see_through": true, "roof": y + 1.9, "paint": paint,
		"seat": SEAT + Vector3(0.0, y, 0.0), "seat2": SEAT + Vector3(0.0, y + 0.05, 0.35),
	}


## Far ve stop gövdeyle birlikte yatar; far gidonla döner.
func add_lamps(head_mat: Material, brake_mat: Material, headlight: SpotLight3D) -> void:
	var inv := Transform3D(_rake, HEAD).affine_inverse()
	_lamp(_steer_node, inv * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.9, 0.61)), Vector3(0.165, 0.135, 0.02), head_mat)
	_lamp(_model, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.845, -0.942)), Vector3(0.145, 0.055, 0.02), brake_mat)
	headlight.reparent(self, false)
	headlight.position = Vector3(0.0, 0.95, -0.75)


func _lamp(parent: Node3D, xf: Transform3D, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.transform = xf
	parent.add_child(mi)


## Sert çarpışma: motosiklet yan yatar ve biri binene kadar öyle kalır.
func fall() -> void:
	fallen = true
	_fall_side = signf(lean) if absf(lean) > 0.1 else (1.0 if randf() < 0.5 else -1.0)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var yaw := car.global_rotation.y
	if _yaw != INF:
		_yaw_rate = lerpf(_yaw_rate, clampf(wrapf(yaw - _yaw, -PI, PI) / delta, -4.0, 4.0), 1.0 - exp(-delta * 9.0))
	_yaw = yaw
	var ridden := is_instance_valid(car.driver)
	if ridden:
		fallen = false
	var want := 0.0
	if fallen or car.is_destroyed:
		want = FALL_LEAN * _fall_side
	elif not ridden:
		want = PARK_LEAN if absf(car.forward_speed) < 2.0 else 0.0
	else:
		var v := car.forward_speed
		want = clampf(atan(v * _yaw_rate / 9.8), -MAX_LEAN, MAX_LEAN)
		if car.grounded_wheels == 0 and not car.remote:
			want *= 0.3
	lean = lerpf(lean, want, 1.0 - exp(-delta * (6.0 if fallen else 9.0)))
	var pitch := car.wheelie
	var xf := Transform3D(Basis(Vector3.BACK, lean), Vector3(0.0, -0.2 - (Vehicle.REST - ModelSet.REST_SINK) - car.wheel_r, 0.0))
	if fallen or car.is_destroyed:
		xf.origin.y += 0.16 * absf(lean) / FALL_LEAN  # depo ve gidon yere gömülmesin
	# ön teker kalkınca gövde arka tekerin yere bastığı noktada döner
	xf = xf * Transform3D(Basis(Vector3.RIGHT, pitch), Vector3(0.0, 0.0, AXLE)) * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -AXLE))
	transform = xf
	var nominal := Vehicle.REST - ModelSet.REST_SINK
	_steer_node.basis = _rake * Basis(Vector3.UP, car._steer)
	var fs: float = susp[0] if pitch < 0.04 else Vehicle.REST
	_front.position.y = -(HUB - HEAD).length() + clampf(nominal - fs, -0.1, 0.1)
	_rear.position.y = HUB.y + clampf(nominal - float(susp[1]), -0.1, 0.1)
	_spin_r.rotation.x = -car._roll
	if pitch < 0.04:
		_spin_f.rotation.x = -car._roll
	if ridden:
		car.driver.ride_lean(lean)
