class_name MenuStage
extends Node3D
## Ana menünün sahnesi: oyunun adı bir caddenin asfaltına yol boyasıyla yazılmıştır, arkasında farları yanan
## araba durur. Menü kapanınca (oyun başlayınca) araba, boya ve kamera kaldırılır.

const FROM := Vector2i(7, 7)      # cadde: buradan TO'ya doğru bakılır (iki yanı apartman, ucu açık gökyüzü)
const TO := Vector2i(7, 6)
const HOUR := 18.3               # alacakaranlık
const PAINT := preload("res://assets/yazi/yol_yazisi.png")

var game: Game
var _cam: Camera3D
var _car: Vehicle
var _props: Node3D
var _t := 0.0
var on := false


func start() -> void:
	if on:
		return
	on = true
	_t = 0.0
	var a := game.city.node_pos(FROM)
	var dir := (game.city.node_pos(TO) - a).normalized()
	global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), a + dir * 27.0)
	_props = Node3D.new()
	add_child(_props)
	# koyu asfalt yama: ortadaki sarı çizgiyi örter, yazı üstünde okunur
	var patch := StandardMaterial3D.new()
	patch.albedo_color = Color(0.17, 0.172, 0.18)
	patch.roughness = 0.92
	_plane(Vector2(13.0, 5.9), 0.012, patch)
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = PAINT
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.roughness = 0.6
	paint.emission_enabled = true  # gece de seçilsin
	paint.emission_texture = PAINT
	paint.emission_energy_multiplier = 0.3
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_plane(Vector2(12.0, 5.0), 0.03, paint)
	_car = Vehicle.new()
	_car.configure("sedan")
	_car.body_color = Game.START_COLOR
	_car.remote = true   # donuk, çarpışmasız
	_car.controls_enabled = false
	_car.transform = Transform3D(Basis(Vector3.UP, PI - 0.72), Vector3(3.9, 0.2 + Vehicle.REST - ModelSet.REST_SINK + _car.wheel_r, -7.6))
	_props.add_child(_car)
	var lamp := OmniLight3D.new()  # sokak lambasının ışığı: yazı ve arabanın önü karanlıkta kalmasın
	lamp.light_color = Color(1.0, 0.72, 0.42)
	lamp.light_energy = 2.6
	lamp.omni_range = 15.0
	lamp.omni_attenuation = 0.8
	lamp.position = Vector3(1.0, 6.5, -1.0)
	_props.add_child(lamp)
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.fov = 46.0
	_cam.far = 1500.0
	add_child(_cam)
	_place_cam()
	_cam.make_current()
	game.traffic.clear_at = global_position
	game.traffic.player = self
	game.peds.player = self
	game.daynight.focus = self


func stop() -> void:
	if not on:
		return
	on = false
	_props.queue_free()
	_cam.queue_free()
	game.camera.take_view()
	game.traffic.clear_at = Vector3.INF
	var t := game.current_target()
	game.traffic.player = t
	game.peds.player = t
	game.daynight.focus = t


func _plane(size: Vector2, y: float, mat: Material) -> void:
	var pm := PlaneMesh.new()
	pm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat
	mi.position.y = y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_props.add_child(mi)


func _process(delta: float) -> void:
	if not on:
		return
	_t += delta
	game.daynight.hours = HOUR
	_place_cam()


## Açılışta öne doğru süzülür, sonra çok hafif salınır.
func _place_cam() -> void:
	var k := 1.0 - pow(1.0 - minf(_t / 3.5, 1.0), 3.0)
	var eye := Vector3(-1.9 + sin(_t * 0.23) * 0.2, 3.5 + (1.0 - k) * 1.6, 13.4 + (1.0 - k) * 4.0)
	_cam.position = eye
	_cam.rotation = Vector3(-0.105, sin(_t * 0.19) * 0.006, 0.0)
