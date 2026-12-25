class_name TaxiJob
extends Node
## Taksi yan işi. Oyuncu bir taksideyken (ve görev yokken) yakınlarda el sallayan bir yolcu belirir.
## Yanına yavaşça yanaşınca yolcu biner; istediği yere süre dolmadan götürünce ücret + bahşiş alınır.
## Art arda başarılı seferler ücreti artırır. Aranmaya başlarsan, araçtan inersen ya da geç kalırsan yolcu iner.

const COLOR := Color(1.0, 1.0, 0.55)
const PICKUP_R := 9.0
const DROP_R := 9.0
const GREETINGS := [
	"\"%s lütfen, acelem var!\"",
	"\"%s gidelim.\"",
	"\"Beni %s bırakır mısın?\"",
	"\"%s. Kısa yoldan lütfen.\"",
]

var game: Game
var city: City
var passenger: Pedestrian     # bekleyen ya da binmekte olan yolcu
var carrying := false          # yolcu araçta
var active := false            # HUD için: taksideyiz ve iş açık
var objective := ""
var time_left := -1.0
var target_pos := Vector3.ZERO
var has_target := false
var dest_name := ""
var streak := 0
var beacon: WorldMarker
var pickup_marker: WorldMarker

var _rng := RandomNumberGenerator.new()
var _spawn_cd := 1.5
var _dist := 0.0
var _health0 := 100.0
var _car: Vehicle
var _was_taxi := false
var _walk_t := 0.0             # yolcunun kapıya yürüme süresi
var _look_seed := 0            # binen yolcunun görünümü: inerken aynı kişi çıkar


func _ready() -> void:
	_rng.randomize()
	beacon = WorldMarker.new()
	beacon.color = COLOR
	beacon.height = 90.0
	beacon.radius = 1.6
	beacon.ring = true
	beacon.visible = false
	add_child(beacon)
	pickup_marker = WorldMarker.new()
	pickup_marker.color = COLOR
	pickup_marker.height = 7.0
	pickup_marker.radius = 1.0
	pickup_marker.label = "YOLCU"
	pickup_marker.visible = false
	add_child(pickup_marker)


func in_taxi() -> bool:
	return is_instance_valid(game.player) and game.player.type == "taxi" and not game.player.is_destroyed


func _physics_process(delta: float) -> void:
	_spawn_cd -= delta
	var playing := game.game_state == "play"
	var taxi := in_taxi()
	if taxi and not _was_taxi and playing:
		game.hud.show_message("Taksi! Kaldırımda el sallayan yolculara yanaş, istedikleri yere götür.")
	_was_taxi = taxi

	if carrying:
		_update_ride(delta)
	elif taxi and playing and not game.buddy.busy() and not game.missions.active and not game.race.active and not (game.story and game.story.active):
		_update_waiting()
	else:
		_drop_waiting()
	active = carrying or (taxi and not game.buddy.busy() and not game.missions.active and not game.race.active and not (game.story and game.story.active) and playing)
	has_target = carrying or is_instance_valid(passenger)
	if not carrying and is_instance_valid(passenger):
		target_pos = passenger.global_position
	beacon.visible = carrying
	if carrying:
		beacon.global_position = target_pos
	pickup_marker.visible = not carrying and is_instance_valid(passenger) and passenger.hailing
	if pickup_marker.visible:
		pickup_marker.global_position = passenger.global_position + Vector3.UP * 0.1


# ---------------------------------------------------------------- yolcu bekleme

func _update_waiting() -> void:
	var car := game.player
	time_left = -1.0
	if not is_instance_valid(passenger):
		objective = "TAKSİ: yolcu aranıyor..."
		if _spawn_cd <= 0.0:
			_spawn_passenger(car.global_position)
		return
	if passenger.is_down or passenger.is_destroyed:
		_lose_passenger()
		return
	var d := passenger.global_position.distance_to(car.global_position)
	if d > 420.0:
		_drop_waiting()
		return
	objective = "TAKSİ: yolcuyu al  (%d m)" % roundi(d)
	if game.wanted.stars > 0:
		objective = "TAKSİ: aranırken yolcu binmez"
		passenger.walk_to = Vector3.INF
		passenger.hailing = true
		return
	var slow := car.linear_velocity.length() < 3.0
	if d < PICKUP_R and slow:
		passenger.hailing = false
		# bulunduğu taraftaki kapıya yürür (arabanın öbür yanına geçmeye çalışırsa gövdeye takılırdı)
		var here := car.global_transform.affine_inverse() * passenger.global_position
		var side := _door_point(car, 1.0 if here.x >= 0.0 else -1.0)
		passenger.walk_to = Vector3(side.x, passenger.global_position.y, side.z)
		objective = "TAKSİ: yolcu biniyor..."
		_walk_t += get_physics_process_delta_time()
		if passenger.arrived or (_walk_t > 5.0 and d < 4.5):  # yolu kapalıysa en yakın yerden biner
			_board()
	elif passenger.walk_to != Vector3.INF and d > PICKUP_R + 6.0:
		passenger.walk_to = Vector3.INF   # araç uzaklaştı: yeniden el sallar
		passenger.hailing = true
		_walk_t = 0.0


## Aracın verilen yanındaki (1 sağ, -1 sol) yolcu kapısının önü.
func _door_point(car: Vehicle, side: float) -> Vector3:
	var p := car.global_transform * Vector3(side * absf(car.door_outside_local().x), 0.0, car.seat2_pos.z)
	return Vector3(p.x, car.global_position.y - 0.8, p.z)


func _spawn_passenger(center: Vector3) -> void:
	_spawn_cd = 2.0
	var info := city.random_spawn(center, 70.0, 220.0, [])
	if info.is_empty():
		return
	var dir: Vector3 = info["dir"]
	var right := dir.cross(Vector3.UP)
	var p: Vector3 = info["pos"] + right * 4.6
	if not City.is_block(Vector2i(floori(p.x / City.BLOCK), floori(p.z / City.BLOCK))):
		# şehrin kenar yolu: dış taraf şehir sınırının dışında, yolcu oradan arabaya yürüyemez
		right = -right
		p = info["pos"] + right * (4.6 + 2.0 * City.LANE)  # karşı şerit boyunca öbür kaldırıma
		if not City.is_block(Vector2i(floori(p.x / City.BLOCK), floori(p.z / City.BLOCK))):
			_spawn_cd = 0.2  # Poyraz Yolu: kaldırım yok
			return
	if not _clear_spot(p):
		_spawn_cd = 0.2  # başka bir yer dene
		return
	passenger = game.peds.make_passenger(Vector3(p.x, City.CURB_H + 0.05, p.z))
	passenger.hailing = true
	passenger.hail_face = -right
	passenger.knocked.connect(_on_passenger_knocked)


## Görev, yarış, dükkân gibi işaretlerin (yanaşınca başka iş başlardı) ve tezgâhların dibinde yolcu beklemez.
func _clear_spot(p: Vector3) -> bool:
	for m in game.stunts._marker_points():
		if Vector2(p.x - m.x, p.z - m.z).length() < 16.0:
			return false
	for s in game.street.sites:
		if Vector2(p.x - s.pos.x, p.z - s.pos.z).length() < 4.0:
			return false
	return true


func _on_passenger_knocked(by: Vehicle, speed: float) -> void:
	if by != null and by == game.player:
		game.hud.show_message("Yolcuya çarptın! Başka müşteri bul.")
	game.peds.pedestrian_hit.emit(by, speed)
	_lose_passenger()


## Bekleyen yolcu sıradan yayaya döner (yere düştü, uzaklaştın, görev başladı...).
func _lose_passenger() -> void:
	if is_instance_valid(passenger):
		if passenger.knocked.is_connected(_on_passenger_knocked):
			passenger.knocked.disconnect(_on_passenger_knocked)
		game.peds.adopt(passenger)
	passenger = null
	_spawn_cd = 3.0


func _drop_waiting() -> void:
	if is_instance_valid(passenger) and not carrying:
		_lose_passenger()


func _board() -> void:
	var car := game.player
	_car = car
	carrying = true
	if passenger.knocked.is_connected(_on_passenger_knocked):
		passenger.knocked.disconnect(_on_passenger_knocked)
	_walk_t = 0.0
	_look_seed = passenger.look_seed
	car.set_rider(passenger._visual)  # yolcu ön koltukta oturur
	passenger.queue_free()
	passenger = null
	Sfx.play("door", car.global_position, -4.0, randf_range(0.95, 1.05), 4.0)
	_pick_destination(car.global_position)
	_health0 = car.health
	time_left = _dist / 10.0 + 22.0
	beacon.set_color(COLOR)
	var g: String = GREETINGS[_rng.randi() % GREETINGS.size()] % dative(dest_name)
	game.hud.show_message(g)
	Sfx.play("checkpoint", Vector3.INF, -3.0, 1.15)
	print("[taksi] yolcu bindi -> %s (%d m)" % [dest_name, roundi(_dist)])


func _pick_destination(from: Vector3) -> void:
	# Bazen bilinen bir yere (Kule, Meydan, Deniz Feneri...), çoğunlukla bir mahalleye
	var lm: Array = []
	for l in city.landmarks:
		var d: float = (l[0] as Vector3).distance_to(from)
		if d > 220.0 and d < 800.0:
			lm.append(l)
	if not lm.is_empty() and _rng.randf() < 0.35:
		var pick: Array = lm[_rng.randi() % lm.size()]
		target_pos = _sidewalk_near(pick[0], 0.0, 70.0)
		dest_name = pick[1]
	else:
		target_pos = _sidewalk_near(from, 220.0, 650.0)
		dest_name = city.district_name(city.district_at(target_pos))
	_dist = from.distance_to(target_pos)


func _sidewalk_near(center: Vector3, min_d: float, max_d: float) -> Vector3:
	var info := city.random_spawn(center, min_d, max_d, [])
	for k in 12:  # Poyraz Yolu'nun kenarında inilmez
		if info.is_empty() or city.district_at(info["pos"]) != City.GECIT:
			break
		info = city.random_spawn(center, min_d, max_d, [])
	if info.is_empty():
		info = city.random_spawn(center, 0.0, max_d * 2.0 + 100.0, [])
	if info.is_empty():
		return city.lane_point(Vector2i(2, 2), Vector2i(3, 2), 30.0)
	var dir: Vector3 = info["dir"]
	var p: Vector3 = info["pos"] + dir.cross(Vector3.UP) * 4.6
	return Vector3(p.x, City.CURB_H, p.z)


# ---------------------------------------------------------------- yolculuk

func _update_ride(delta: float) -> void:
	var car := game.player
	if car != _car or not is_instance_valid(car) or car.is_destroyed:
		_end_ride("Yolcu indi: araçtan ayrıldın.", false)
		return
	if game.wanted.stars > 0:
		_end_ride("Yolcu korkup indi! Ücret yok.", true)
		return
	if game.game_state != "play":
		return
	time_left -= delta
	if time_left <= 0.0:
		_end_ride("Yolcu söylenerek indi: çok geç kaldın. Ücret yok.", true)
		return
	objective = "TAKSİ: %s  ·  taksimetre %s" % [dest_name, Economy.fmt(fare())]
	if car.global_position.distance_to(target_pos) < DROP_R and car.linear_velocity.length() < 3.0:
		var base := fare()
		var tip := tip_amount()
		streak += 1
		var bonus := int((base + tip) * minf(streak - 1, 5) * 0.1)
		var total := base + tip + bonus
		game.economy.add(total)
		game.stats["taksi"] = int(game.stats.get("taksi", 0)) + 1
		game.stats["taksi_kazanc"] = int(game.stats.get("taksi_kazanc", 0)) + total
		var parts := "ücret %s" % Economy.fmt(base)
		if tip > 0:
			parts += " + bahşiş %s" % Economy.fmt(tip)
		if bonus > 0:
			parts += " + seri x%d %s" % [streak, Economy.fmt(bonus)]
		game.hud.flash_big("YOLCU İNDİ  %s" % Economy.fmt(total), COLOR, 2.0)
		game.hud.show_message(parts)
		Sfx.play("mission_pass", Vector3.INF, -4.0, 1.1)
		print("[taksi] teslim: %s +%d (seri %d)" % [dest_name, total, streak])
		_finish(true)


## Yönelme hâli: "Liman'a", "Merkez'e", "Eski Çarşı'ya", "Deniz Feneri'ne".
static func dative(name: String) -> String:
	if name.ends_with("Feneri") or name.ends_with("Kulesi"):
		return name + "'ne"
	var back := true
	for k in range(name.length() - 1, -1, -1):
		var ch := name[k]
		if "aıou".contains(ch):
			back = true
			break
		if "eiöü".contains(ch):
			back = false
			break
	var last := name[name.length() - 1]
	var buf := "y" if "aıoueiöü".contains(last) else ""
	return "%s'%s%s" % [name, buf, "a" if back else "e"]


func fare() -> int:
	return 60 + int(_dist * 0.8)


## Bahşiş: kalan süreye göre, araca gelen hasarla azalır.
func tip_amount() -> int:
	var dmg := maxf(_health0 - game.player.health, 0.0) if is_instance_valid(game.player) else 100.0
	return maxi(int(time_left * 4.0 - dmg * 6.0), 0)


func _end_ride(reason: String, loud: bool) -> void:
	print("[taksi] basarisiz: %s" % reason)
	streak = 0
	game.hud.show_message(reason)
	if loud:
		Sfx.play("mission_fail", Vector3.INF, -6.0)
	_finish(false)


## Araçtan biri iner ve yürüyüp gider: kaldırım tarafından; orası doluysa öbür yandan.
func let_out(car: Vehicle, look: int) -> Pedestrian:
	var out := _door_point(car, 1.0)
	var q := PhysicsRayQueryParameters3D.create(car.global_position, out + Vector3.UP * 0.8, 1 | 2, [car.get_rid()])
	if not car.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		out = _door_point(car, -1.0)
	Sfx.play("door", car.global_position, -4.0, randf_range(0.95, 1.05), 4.0)
	return game.peds.spawn_walking(out, look)


func _finish(_ok: bool) -> void:
	if is_instance_valid(_car):
		_car.set_rider(null)
		let_out(_car, _look_seed)
	carrying = false
	_car = null
	has_target = false
	time_left = -1.0
	objective = ""
	_spawn_cd = 3.0


## Kayıt yüklenirken / yeni oyunda: her şey sıfırlanır.
func reset() -> void:
	carrying = false
	_car = null
	streak = 0
	if is_instance_valid(passenger):
		passenger.queue_free()
	passenger = null
	has_target = false
	time_left = -1.0
	objective = ""
	_spawn_cd = 1.5
