class_name WantedSystem
extends Node
## Aranma seviyesi (0-5 yıldız), polis birimlerinin sayısı, yakalanma ve kaçış.
##  - Suçlar "ısı" (heat) ekler; ısı eşikleri aşınca yıldız artar.
##  - Polis seni görürken ısı yavaşça artar (uzayan kovalamaca = daha çok yıldız).
##  - Hiçbir polis seni belli bir süre görmezse kaçmış olursun.
##  - Polis yanındayken durursan (yayayken: yakınındaysan) yakalanma çubuğu dolar.
## Oyuncu (player) araç da olabilir, yaya da; TargetUtil ikisini aynı şekilde okur.

signal stars_changed(stars: int)
signal notify(text: String)
signal player_busted

const HEAT_FOR_STAR := [0.0, 1.0, 4.0, 9.0, 16.0, 25.0]
const UNITS := [4, 3, 5, 7, 9, 11]  # yıldız başına hedef polis sayısı (0 = devriye)

var stars := 0
var heat := 0.0
var seen := false
var ground_seen := false  # yerdeki polis (araç ya da memur) görüyor
var air_seen := false     # polis helikopteri görüyor (PoliceHeli yazar)
var sea_seen := false      # sahil polisi görüyor (SeaPatrol yazar)
var sea_near := INF        # en yakın sahil polisi teknesinin uzaklığı
var unseen_time := 0.0
var busted_progress := 0.0
var city: City
var player: CollisionObject3D
var police: Array[Vehicle] = []
var officers: Array[PoliceOfficer] = []   # araçtan inmiş memurlar
var spawn_cb: Callable  # func(info: Dictionary, police: bool) -> Vehicle

var _crime_cd := 0.0
var _spawn_timer := 0.0
var _busted := false


func set_player(p: CollisionObject3D) -> void:
	player = p
	for c in police:
		if is_instance_valid(c):
			(c.ai as PoliceAI).player = p
	for o in officers:
		if is_instance_valid(o):
			o.target = p


## PoliceAI araçtan memur indirirken çağırır.
func spawn_officer(pos: Vector3, car: Vehicle) -> PoliceOfficer:
	var o := PoliceOfficer.new()
	o.car = car
	o.target = player
	o.armed = stars >= 2
	o.position = pos
	add_child(o)
	o.reset_physics_interpolation()
	o.knocked.connect(_on_officer_knocked)
	officers.append(o)
	return o


func _on_officer_knocked(by: Vehicle, _speed: float) -> void:
	if by == player:
		add_heat(1.0, "Polis memuruna çarptın!")


## Oyuncu bir polis aracını çaldığında o araç artık polis birimi sayılmaz.
func release(v: Vehicle) -> void:
	police.erase(v)


## Belirtilen mesafe içinde oyuncuyu gören bir polis var mı?
func police_sees_player(max_dist: float) -> bool:
	for c in police:
		if is_instance_valid(c) and not c.is_destroyed:
			var ai := c.ai as PoliceAI
			if ai.is_active() and ai.sees_player and ai.dist_to_player < max_dist:
				return true
	for o in officers:
		if is_instance_valid(o) and not o.is_destroyed and not o.boarded and o.sees_target and o.dist_to_target < max_dist:
			return true
	return false


func escape_time() -> float:
	return 6.0 + stars * 2.5


func add_heat(amount: float, reason: String) -> void:
	if _busted or TargetUtil.is_dead(player):
		return
	heat += amount
	var n := stars
	while n < 5 and heat >= HEAT_FOR_STAR[n + 1]:
		n += 1
	if n > stars:
		_set_stars(n)
		if reason != "":
			notify.emit(reason)
	if stars > 0:
		unseen_time = 0.0


## Aranmayı sessizce (ya da verilen mesajla) sıfırlar: atölye, test vb.
func clear(reason: String) -> void:
	heat = 0.0
	unseen_time = 0.0
	busted_progress = 0.0
	if stars > 0:
		_set_stars(0)
		if reason != "":
			notify.emit(reason)


func reset() -> void:
	_busted = false
	heat = 0.0
	busted_progress = 0.0
	unseen_time = 0.0
	for c in police:
		if is_instance_valid(c):
			c.queue_free()
	police.clear()
	for o in officers:
		if is_instance_valid(o):
			o.queue_free()
	officers.clear()
	_set_stars(0)


func _set_stars(n: int) -> void:
	var was := stars
	stars = n
	if n != was:
		print("[wanted] yildiz: %d" % n)
		stars_changed.emit(n)
	for o in officers:
		if is_instance_valid(o):
			o.armed = n >= 2
	for c in police:
		if not is_instance_valid(c):
			continue
		var ai := c.ai as PoliceAI
		ai.stars = n
		if n > 0:
			ai.chasing = true
		elif ai.chasing:
			ai.resume_patrol()


func _escape() -> void:
	heat = 0.0
	unseen_time = 0.0
	busted_progress = 0.0
	_set_stars(0)
	notify.emit("Polisi atlattın!")


func _physics_process(delta: float) -> void:
	if _busted or not is_instance_valid(player):
		return
	_crime_cd = maxf(_crime_cd - delta, 0.0)
	var alive: Array[Vehicle] = []
	for c in police:
		if is_instance_valid(c):
			alive.append(c)
	police = alive
	var men: Array[PoliceOfficer] = []
	for o in officers:
		if is_instance_valid(o) and not o.boarded:
			men.append(o)
	officers = men

	seen = false
	var nearest := INF
	var nearest_man := INF
	for o in officers:
		if o.is_down:
			continue
		nearest_man = minf(nearest_man, o.dist_to_target)
		if o.sees_target and o.dist_to_target < 70.0:
			seen = true
	var pspeed := TargetUtil.velocity(player).length()
	var on_foot := TargetUtil.on_foot(player)
	var flying := player is Vehicle and (player as Vehicle).air != null
	for c in police:
		var ai := c.ai as PoliceAI
		if not ai.is_active() or ai.dismounted:
			continue
		nearest = minf(nearest, ai.dist_to_player)
		if ai.sees_player and ai.dist_to_player < 70.0 + stars * 15.0:
			seen = true
		if stars == 0 and _crime_cd <= 0.0 and not flying and ai.sees_player and ai.dist_to_player < 45.0 and pspeed > 30.0:
			_crime_cd = 5.0
			add_heat(1.0, "Polisin önünde aşırı hız yaptın!")

	ground_seen = seen
	seen = seen or air_seen or sea_seen
	if stars > 0 and not TargetUtil.is_dead(player):
		if seen:
			unseen_time = 0.0
			add_heat(delta * 0.12, "Kovalamaca kızışıyor!")
		else:
			unseen_time += delta
			if unseen_time > escape_time():
				_escape()
		# 1 yıldızda araç da memur da yakalar; 2+ yıldızda yayayı yalnızca dibine gelen memur yakalar.
		var caught := false
		if on_foot:
			caught = (nearest_man < (3.0 if stars >= 2 else 4.5) and (stars < 2 or pspeed < 1.5)) or (stars < 2 and nearest < 8.0)
		else:
			caught = pspeed < 2.5 and (minf(nearest, nearest_man) < 8.0 or sea_near < 11.0)
		if on_foot and sea_near < 7.0:  # yüzerken tekneye alınır
			caught = true
		if caught:
			busted_progress += delta / (2.0 if on_foot else 2.5)
		else:
			busted_progress = maxf(busted_progress - delta, 0.0)
		if busted_progress >= 1.0:
			_busted = true
			busted_progress = 1.0
			player_busted.emit()
			return
	else:
		busted_progress = 0.0

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_timer = 1.0
		_manage_units()


func _manage_units() -> void:
	var ppos := player.global_position
	var keep: Array[Vehicle] = []
	var active := 0
	for c in police:
		var ai := c.ai as PoliceAI
		var d := c.global_position.distance_to(ppos)
		var limit := 320.0 if stars > 0 else 260.0
		var dead := not ai.is_active()
		if (d > limit and not ai.dismounted) or ai.wants_despawn or (dead and d > 80.0):
			c.queue_free()
		else:
			keep.append(c)
			if not dead:
				active += 1
	police = keep
	var men: Array[PoliceOfficer] = []
	for o in officers:
		var d := o.global_position.distance_to(ppos)
		if d > 260.0 or (o.wants_despawn and d > 50.0) or ((not is_instance_valid(o.car) or o.car.ai == null or o.car.is_destroyed) and stars == 0 and d > 90.0):
			o.queue_free()
		else:
			men.append(o)
	officers = men

	var target: int = UNITS[stars]
	var n := mini(target - active, 2 if stars > 0 else 1)
	for k in n:
		var near := 70.0 if stars > 0 else 90.0
		var info := city.random_spawn(ppos, near, near + 90.0, get_tree().get_nodes_in_group("vehicles"))
		if info.is_empty():
			return
		var car: Vehicle = spawn_cb.call(info, true)
		var ai := car.ai as PoliceAI
		ai.player = player
		ai.chasing = stars > 0
		ai.stars = stars
		ai.spawn_officer = spawn_officer
		police.append(car)
