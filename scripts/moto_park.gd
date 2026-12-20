class_name MotoPark
extends Node3D
## Park hâlinde duran motosikletler: her mahallede bir tane, yolun sağ kenarında. Oyuncu yaklaşınca
## belirir, uzaklaşınca silinir. Alınan motosikletin yerine bir süre sonra yenisi gelir.

const COLOR := Color(0.55, 0.95, 1.0)
const NEAR := 170.0
const FAR := 230.0
const REFILL := 240.0        # alınan motosikletin yerine yenisinin gelme süresi (sn)
const BLIP_RANGE := 260.0
const OFFSET := 5.85         # yol ortasından uzaklık (kaldırım 7 m'de başlar)
## [a, b, ilerleme (m), renk]: a -> b yolunun sağında. İlki yeni oyunun başladığı caddede.
const SPOTS := [
	[Vector2i(5, 5), Vector2i(6, 5), 36.0, Color(0.95, 0.45, 0.05)],
	[Vector2i(2, 4), Vector2i(3, 4), 30.0, Color(0.1, 0.3, 0.85)],
	[Vector2i(13, 5), Vector2i(13, 6), 34.0, Color(0.85, 0.08, 0.08)],
	[Vector2i(12, 12), Vector2i(13, 12), 34.0, Color(0.12, 0.12, 0.14)],
	[Vector2i(3, 12), Vector2i(4, 12), 34.0, Color(0.2, 0.6, 0.3)],
	[Vector2i(30, 5), Vector2i(30, 6), 30.0, Color(0.95, 0.85, 0.2)],   # Mercan kordonu
	[Vector2i(47, 6), Vector2i(48, 6), 34.0, Color(0.85, 0.3, 0.1)],    # Karçam
]

var game: Game
var city: City
var enabled := true
var bikes: Array = []        # yer başına Vehicle ya da null
var _cd: Array[float] = []
var _t := 0.0


func _ready() -> void:
	for s in SPOTS:
		bikes.append(null)
		_cd.append(0.0)


func spot_xf(i: int) -> Transform3D:
	var a: Vector2i = SPOTS[i][0]
	var b: Vector2i = SPOTS[i][1]
	var dir := (city.node_pos(b) - city.node_pos(a)).normalized()
	var p := city.node_pos(a) + dir * float(SPOTS[i][2]) + dir.cross(Vector3.UP) * OFFSET
	return Transform3D(Basis.looking_at(dir, Vector3.UP), p + Vector3.UP * 0.9)


## Yeni oyun ya da kayıt yükleme: yerler yeniden dolar.
func reset() -> void:
	for i in bikes.size():
		if is_instance_valid(bikes[i]) and bikes[i] != game.player:
			(bikes[i] as Vehicle).queue_free()
		bikes[i] = null
		_cd[i] = 0.0


func spawn(i: int) -> Vehicle:
	var v := Vehicle.new()
	v.configure("moto")
	v.body_color = SPOTS[i][3]
	v.controls_enabled = false  # el freni çekili
	v.transform = spot_xf(i)
	game.add_child(v)
	v.reset_physics_interpolation()
	bikes[i] = v
	return v


func _physics_process(delta: float) -> void:
	for i in _cd.size():
		_cd[i] = maxf(_cd[i] - delta, 0.0)
	_t -= delta
	if _t > 0.0 or not enabled:
		return
	_t = 0.5
	var me := game.current_target()
	if not is_instance_valid(me):
		return
	for i in bikes.size():
		var d := spot_xf(i).origin.distance_to(me.global_position)
		if is_instance_valid(bikes[i]):
			var v := bikes[i] as Vehicle
			if v == game.player or v.is_destroyed or v.global_position.distance_to(spot_xf(i).origin) > 12.0:
				if v != game.player and not game.abandoned.has(v):
					game.abandoned.append(v)  # itilip sürüklendi ya da yandı: uzaklaşınca temizlensin
				bikes[i] = null
				_cd[i] = REFILL
			elif d > FAR:
				v.queue_free()
				bikes[i] = null
		elif d < NEAR and _cd[i] <= 0.0 and _clear(spot_xf(i).origin) and (d > 45.0 or game.play_time < 8.0):
			spawn(i)


func _clear(p: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("vehicles"):
		if (n as Vehicle).global_position.distance_to(p) < 4.5:
			return false
	return true


func blips() -> Array:
	var out := []
	var me := game.current_target()
	for v: Variant in bikes:
		if is_instance_valid(v) and v != game.player and is_instance_valid(me) and (v as Vehicle).global_position.distance_to(me.global_position) < BLIP_RANGE:
			out.append([(v as Vehicle).global_position, COLOR, 5.0, false])
	return out
