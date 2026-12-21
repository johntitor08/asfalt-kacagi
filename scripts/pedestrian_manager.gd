class_name PedestrianManager
extends Node
## Oyuncunun çevresinde kaldırımlarda yürüyen yayaları tutar.

signal pedestrian_hit(by: Vehicle, speed: float)

const COUNT := 32

var city: City
var player: Node3D
var peds: Array[Pedestrian] = []
var rng := RandomNumberGenerator.new()
var _timer := 0.0


func _ready() -> void:
	rng.randomize()


func _physics_process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or not is_instance_valid(player):
		return
	_timer = 0.5
	var ppos := player.global_position
	var keep: Array[Pedestrian] = []
	for p in peds:
		if not is_instance_valid(p):
			continue
		var d := p.global_position.distance_to(ppos)
		if d > 170.0 or (p.wants_despawn and d > 40.0):
			p.queue_free()
		else:
			keep.append(p)
	peds = keep

	var pb := Vector2i(floori(ppos.x / City.BLOCK), floori(ppos.z / City.BLOCK))
	for k in mini(COUNT - peds.size(), 4):
		var block := pb + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
		if ppos.x < City.MID_SEA:
			block = block.clamp(Vector2i.ZERO, Vector2i(City.GRID - 1, City.GRID - 1))
		elif not City.is_block(block):
			continue
		if rng.randf() * 1.4 > city.ped_weight(block):  # mahalleye göre yoğunluk (çarşı kalabalık, sanayi tenha)
			continue
		var corner := rng.randi() % 4
		var step := 1 if rng.randf() < 0.5 else -1
		var p := _make(block, corner, step)
		var pos := p.corner_pos(corner).lerp(p.corner_pos(posmod(corner + step, 4)), rng.randf())
		var d := pos.distance_to(ppos)
		if d < 25.0 or d > 150.0:
			p.free()
			continue
		_add(p, pos)


## from noktasına near-far metre uzaktaki bir kaldırımda yaya oluşturur (kontenjana bakmaz); mümkünse
## kameranın görmediği yerde. Çevrede yaya gezen bir kaldırım yoksa null.
func spawn_near(from: Vector3, near: float, far: float) -> Pedestrian:
	var cam := get_viewport().get_camera_3d()
	var pb := Vector2i(floori(from.x / City.BLOCK), floori(from.z / City.BLOCK))
	var seen: Pedestrian = null
	var seen_pos := Vector3.ZERO
	for k in 80:
		var block := pb + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
		if city.ped_weight(block) <= 0.0:
			continue
		var corner := rng.randi() % 4
		var step := 1 if rng.randf() < 0.5 else -1
		var p := _make(block, corner, step)
		var pos := p.corner_pos(corner).lerp(p.corner_pos(posmod(corner + step, 4)), rng.randf())
		var d := pos.distance_to(from)
		if d <= near or d >= far:
			p.free()
			continue
		if cam and cam.is_position_in_frustum(pos + Vector3.UP):
			if seen:
				p.free()
			else:
				seen = p
				seen_pos = pos
			continue
		if seen:
			seen.free()
		_add(p, pos)
		return p
	if seen:
		_add(seen, seen_pos)
	return seen


func _make(block: Vector2i, corner: int, step: int) -> Pedestrian:
	var p := Pedestrian.new()
	p.setup(city, block, corner, step, rng)
	return p


func _add(p: Pedestrian, pos: Vector3) -> void:
	p.position = pos
	add_child(p)
	p.reset_physics_interpolation()
	p.knocked.connect(_on_knocked.bind(p))
	peds.append(p)


## Yönetilmeyen bir yayayı (taksi yolcusu) sıradan yaya olarak listeye alır.
func adopt(p: Pedestrian) -> void:
	if peds.has(p) or not is_instance_valid(p):
		return
	p.release_passenger()
	if not p.knocked.is_connected(_on_knocked):
		p.knocked.connect(_on_knocked.bind(p))
	peds.append(p)


## Taksi yolcusu: listede değildir (uzaklaşınca silinmez), çağıran yönetir.
func make_passenger(pos: Vector3) -> Pedestrian:
	var p := _make(Vector2i.ZERO, 0, 1)
	p.position = pos
	add_child(p)
	p.reset_physics_interpolation()
	p._resnap()
	return p


## Taksiden inen yolcu: aracın yanında belirir, kaldırımda yürümeye devam eder.
func spawn_walking(pos: Vector3, look := 0) -> Pedestrian:
	var p := _make(Vector2i.ZERO, 0, 1)
	if look != 0:
		p.look_seed = look
	_add(p, pos)
	p._resnap()
	return p


## Silah sesi: çevredeki yayalar kaynaktan kaçar.
func panic(pos: Vector3, radius: float) -> void:
	for p in peds:
		if is_instance_valid(p) and p.global_position.distance_to(pos) < radius:
			p.flee(pos, 6.0)


## Arabası çalınan sürücü: aracın yanında belirir ve kaçar.
func spawn_fleeing(pos: Vector3, from: Vector3) -> void:
	var p := _make(Vector2i.ZERO, 0, 1)
	_add(p, pos)
	p._resnap()
	p.flee(from, 6.0)


## Motosikletinden düşen sürücü: savrulur, kalkınca kaçar.
func spawn_thrown(pos: Vector3, bike: Vehicle, vel: Vector3, damage: float) -> Pedestrian:
	var p := _make(Vector2i.ZERO, 0, 1)
	_add(p, pos)
	p._resnap()
	p.flee(bike.global_position, 6.0)
	p.tumble(bike, vel, damage)
	return p


func _on_knocked(by: Vehicle, speed: float, p: Pedestrian) -> void:
	pedestrian_hit.emit(by, speed)
	for o in peds:
		if is_instance_valid(o) and o != p and o.global_position.distance_to(p.global_position) < 20.0:
			o.flee(p.global_position, 4.0)
