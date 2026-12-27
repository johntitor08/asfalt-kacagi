class_name TrafficManager
extends Node
## Oyuncunun çevresinde sabit sayıda sivil araç tutar: uzaklaşanı siler, yenisini doğurur.

const COUNT := 24
const COUNT_LOW := 16  # En düşük görüntü kalitesinde: yavaş bilgisayarda işlemci de yetişmez

var city: City
var player: Node3D  # araç ya da yaya
var spawn_cb: Callable  # func(info: Dictionary, police: bool) -> Vehicle
var cars: Array[Vehicle] = []
var clear_at := Vector3.INF  # ana menü sahnesi: çevresinde araç bulunmaz
var _timer := 0.0


## Oyuncu bu aracı çaldı: artık trafik aracı değil, silinmesin.
func release(v: Vehicle) -> void:
	cars.erase(v)


func _physics_process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or not is_instance_valid(player):
		return
	_timer = 0.5
	var ppos := player.global_position
	var keep: Array[Vehicle] = []
	for c in cars:
		if not is_instance_valid(c):
			continue
		var ai := c.ai as TrafficAI
		var d := c.global_position.distance_to(ppos)
		if d > 240.0 or (ai.wants_despawn and d > 50.0) or (c.is_destroyed and d > 80.0) or c.global_position.distance_to(clear_at) < 58.0:
			c.queue_free()
		else:
			keep.append(c)
	cars = keep

	var want := COUNT_LOW if Quality.inst and Quality.inst.level == 0 else COUNT
	var to_spawn := mini(want - cars.size(), 3)
	for k in to_spawn:
		var min_d := 70.0 if cars.size() > 8 else 35.0
		var info := city.random_spawn(ppos, min_d, 200.0, get_tree().get_nodes_in_group("vehicles"))
		if info.is_empty():
			break
		if (info.pos as Vector3).distance_to(clear_at) < 75.0:
			continue
		var car: Vehicle = spawn_cb.call(info, false)
		cars.append(car)
