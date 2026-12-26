class_name Arsenal
extends Node
## Oyuncunun silahları: seçme, nişan, ateş, şarjör, silahçı dükkânı ve kayıt.
##  - Yayayken: sağ tık nişan (omuz kamerası), sol tık ateş, R şarjör değiştirir.
##  - Araçtayken: tabanca ve hafif makineliyle kameranın baktığı yere ateş (pompalı olmaz).
##  - Suç: sivili / polisi vurmak, polisin önünde ateş etmek yıldız getirir; silah sesi yayaları kaçırır.

const W := [
	{"name": "TABANCA", "title": "Tabanca", "dmg": 26.0, "rate": 0.26, "mag": 12, "spread": 0.012, "range": 140.0, "pellets": 1,
		"price": 400, "ammo_price": 60, "ammo_pack": 36, "car": true, "auto": false, "len": 0.22, "loud": 0.7, "kick": 0.012},
	{"name": "HAFİF MAKİNELİ", "title": "Hafif makineli", "dmg": 15.0, "rate": 0.085, "mag": 30, "spread": 0.03, "range": 120.0, "pellets": 1,
		"price": 1500, "ammo_price": 150, "ammo_pack": 120, "car": true, "auto": true, "len": 0.32, "loud": 0.75, "kick": 0.006},
	{"name": "POMPALI", "title": "Pompalı", "dmg": 14.0, "rate": 0.85, "mag": 6, "spread": 0.045, "range": 45.0, "pellets": 8,
		"price": 2200, "ammo_price": 120, "ammo_pack": 18, "car": false, "auto": false, "len": 0.45, "loud": 1.0, "kick": 0.05},
]
const HEAL_PRICE := 100
const RELOAD_TIME := 1.3
const SHOP_SPOTS := [[Vector2i(3, 3), Vector2i(4, 3)], [Vector2i(6, 6), Vector2i(6, 7)], [Vector2i(13, 12), Vector2i(13, 13)]]

var game: Game
var owned: Array[bool] = [true, false, false]
var mag: Array[int] = [12, 0, 0]
var reserve: Array[int] = [24, 0, 0]
var current := 0          # -1: silahsız
var force_aim := false    # testler için
var force_at := Vector3.INF   # fragman için: oyun kamerası yerine bu noktaya nişan alır
var last_off := 0.0        # testler için: son atışta namlu ile mermi yönü arasındaki açı (rad)
var shops: Array[WorldMarker] = []
var shop_open := -1       # içinde durulan silahçı (-1: yok)
var reloading := 0.0

var _cd := 0.0
var _crime_cd := 0.0
var _face_t := 0.0
var _gun_walker: OnFoot
var _gun_shown := -2
var _car_warned := false


func _ready() -> void:
	for spot in SHOP_SPOTS:
		var a: Vector2i = spot[0]
		var b: Vector2i = spot[1]
		var pa := game.city.node_pos(a)
		var pb := game.city.node_pos(b)
		var along := (pb - pa).normalized()
		var side := Vector3(-along.z, 0.0, along.x)
		var m := WorldMarker.new()
		m.color = Color(1.0, 0.45, 0.15)
		m.height = 6.0
		m.radius = 1.3
		m.label = "SİLAHÇI"
		m.position = (pa + pb) * 0.5 + side * (City.ROAD_W * 0.5 + 2.0) + Vector3.UP * City.CURB_H
		add_child(m)
		shops.append(m)


func armed() -> bool:
	return current >= 0 and owned[current]


func can_fire_here() -> bool:
	return armed() and not (game.derby and game.derby.active) and not (game.football and game.football.active) and not game.poyraz.busy() and not game.fire.has_cannon() and (not game.in_car() or W[current].car) and not (is_instance_valid(game.walker) and (game.walker.swimming or game.walker.skiing))


func total_ammo(i: int) -> int:
	return mag[i] + reserve[i]


func select(i: int) -> void:
	if i >= 0 and not owned[i]:
		return
	if i == current:
		i = -1  # aynı tuşa tekrar basınca silahı indir
	current = i
	reloading = 0.0
	_cd = 0.25
	Sfx.play("switch")


func cycle() -> void:
	var i := current
	for k in W.size() + 1:
		i += 1
		if i >= W.size():
			i = -1
		if i == -1 or owned[i]:
			break
	current = i
	reloading = 0.0
	_cd = 0.25
	Sfx.play("switch")


func _physics_process(delta: float) -> void:
	_cd = maxf(_cd - delta, 0.0)
	_crime_cd = maxf(_crime_cd - delta, 0.0)
	_face_t = maxf(_face_t - delta, 0.0)
	var walker := game.walker
	_update_shop(walker)
	_update_gun_visual(walker)

	var playing := game.game_state == "play"
	var aim := playing and is_instance_valid(walker) and armed() and (force_aim or Input.is_action_pressed("aim"))
	game.camera.aim_mode = aim
	if is_instance_valid(walker):
		walker.aiming = (aim or _face_t > 0.0) and armed() and not walker.swimming and not walker.skiing
		walker.strafe = walker.aiming
		if walker.aiming:
			walker._visual.aim_at = _camera_point()
	if not playing:
		return

	if (game.garage and game.garage.open >= 0) or (game.business and game.business.open >= 0) or (game.tuning and game.tuning.open) or (game.heist and game.heist.open) or (game.derby and game.derby.open) or (game.prison and game.prison.active) or (game.football and (game.football.active or game.football.open)) or (game.street and game.street.playing()):
		pass  # 1-2 garajdan araç çıkarır, 1 işletme satın alır, 1-4 atölyede parça takar, 1-3 bardak seçer
	elif shop_open >= 0:
		for k in 4:
			if Input.is_action_just_pressed("weapon_%d" % (k + 1)):
				buy(k)
	else:
		for k in W.size():
			if Input.is_action_just_pressed("weapon_%d" % (k + 1)):
				select(k)
		if Input.is_action_just_pressed("next_weapon"):
			cycle()

	if not armed():
		return
	if reloading > 0.0:
		reloading -= delta
		if reloading <= 0.0:
			_finish_reload()
		return
	if mag[current] == 0 and reserve[current] > 0:
		_start_reload()
		return
	if is_instance_valid(walker) and Input.is_action_just_pressed("reload") and mag[current] < W[current].mag and reserve[current] > 0:
		_start_reload()
		return

	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var want: bool = Input.is_action_pressed("fire") if W[current].auto else Input.is_action_just_pressed("fire")
	if captured and want and _cd <= 0.0 and not (game.street and game.street.playing()):
		if not can_fire_here():
			if not _car_warned:
				_car_warned = true
				game.hud.show_message("%s araçtan kullanılamaz (1-2 ile başka silah seç)." % W[current].title)
			return
		if mag[current] <= 0:
			_cd = 0.3
			Sfx.play("dry")
			game.hud.show_message("Mermin bitti. Silahçıdan mermi al.")
			return
		fire()


func _start_reload() -> void:
	reloading = RELOAD_TIME
	Sfx.play("reload", Vector3.INF, -4.0)


func _finish_reload() -> void:
	reloading = 0.0
	var need: int = W[current].mag - mag[current]
	var take := mini(need, reserve[current])
	mag[current] += take
	reserve[current] -= take


## Nişangâhın gösterdiği yere (ya da test için verilen noktaya) bir atış.
func fire(aim_point := Vector3.INF) -> void:
	var w: Dictionary = W[current]
	var walker := game.walker
	var car := game.player
	var exclude: Array[RID] = []
	var muzzle: Vector3
	if is_instance_valid(walker):
		exclude.append(walker.get_rid())
		if game.surf.riding():  # altındaki araca isabet etmesin
			exclude.append(game.surf.car.get_rid())
	if is_instance_valid(car):
		exclude.append(car.get_rid())

	if aim_point == Vector3.INF:
		aim_point = _camera_point()
	var from := Vector3.INF

	if is_instance_valid(walker):
		var flat := aim_point - walker.global_position
		flat.y = 0.0
		if walker.facing().angle_to(flat) > 0.3:
			walker.face_dir(flat, 1.0, 1000.0)  # anında dön
		_face_t = 0.6
		walker.aim_now(aim_point)
		muzzle = walker.muzzle_pos()
		if (aim_point - muzzle).dot(flat) <= 0.0:  # hedef namludan yakında: mermi göğüsten çıkmış sayılır
			from = Vector3(walker.global_position.x, muzzle.y, walker.global_position.z)
	else:
		var to := aim_point - car.global_position
		var side := car.global_transform.basis.x * (1.0 if to.dot(car.global_transform.basis.x) >= 0.0 else -1.0)
		muzzle = car.global_position + Vector3.UP * 1.25 + side * 0.95

	mag[current] -= 1
	_cd = w.rate
	if from == Vector3.INF:
		from = muzzle
	var dir := (aim_point - from).normalized()
	if is_instance_valid(walker) and is_instance_valid(walker._gun):
		last_off = (-walker._gun.global_basis.z).angle_to(dir)
	var kinds: Array[String] = []
	var victims: Array[Humanoid] = []
	var fx := game
	for p in int(w.pellets):
		var sp: float = w.spread
		var d := (dir + Vector3(randf_range(-sp, sp), randf_range(-sp, sp), randf_range(-sp, sp))).normalized()
		var end: Vector3 = from + d * float(w.range)
		var hit := Combat.ray(game.get_world_3d(), from, end, exclude)
		var stop := end
		if not hit.is_empty():
			stop = hit["position"]
			var victim := hit["collider"] as Humanoid
			var was_alive := victim != null and not victim.is_destroyed
			var kind := Combat.apply(hit, float(w.dmg) * game.poyraz.smith.mult(current), muzzle)
			Combat.impact(fx, stop, kind)
			if kind == "cop" or kind == "ped":
				if not was_alive:
					kind = "dead"  # yerde yatan ölüye isabet yeni suç değil
				elif victim.is_destroyed:
					kind += "_kill"
				victims.append(victim)
			kinds.append(kind)
		if p < 3 and (stop - muzzle).dot(d) > 0.0:
			Combat.tracer(fx, muzzle, stop)
	Combat.muzzle_flash(fx, muzzle)
	if game.online:
		game.online.shots += 1
	Sfx.play(["gun_pistol", "gun_smg", "gun_shotgun"][current], muzzle, 2.0, randf_range(0.95, 1.05), 14.0)
	game.camera.add_shake(0.06 + float(w.kick))
	game.camera.kick(float(w.kick))
	game.peds.panic(muzzle, 45.0)
	game.street.scare(muzzle, 45.0)
	game.monsters.gunfire(muzzle)
	if kinds.any(func(k: String) -> bool: return k != "world"):
		game.hud.hit_marker()
	_judge(kinds)


## Nişangâhın gösterdiği dünya noktası.
func _camera_point() -> Vector3:
	if force_at != Vector3.INF:
		return force_at
	var skip: Array[RID] = []
	if is_instance_valid(game.walker):
		skip.append(game.walker.get_rid())
		if game.surf.riding():
			skip.append(game.surf.car.get_rid())
	if is_instance_valid(game.player):
		skip.append(game.player.get_rid())
	var r := game.camera.aim_ray()
	var far: Vector3 = r[0] + r[1] * 200.0
	var hit := Combat.ray(game.get_world_3d(), r[0], far, skip)
	return far if hit.is_empty() else hit["position"]


## Atışın suç karşılığı. Ada canavarlarını vurmak suç değildir.
func _judge(kinds: Array[String]) -> void:
	var wanted := game.wanted
	if kinds.has("cop_kill"):
		wanted.add_heat(3.0, "Bir polis memurunu vurdun!")
	elif kinds.has("cop"):
		wanted.add_heat(1.2, "Polise ateş ettin!")
	if kinds.has("heli_kill"):
		wanted.add_heat(4.0, "Polis helikopterini düşürdün!")
	elif kinds.has("heli"):
		wanted.add_heat(0.3, "Polis helikopterine ateş ettin!")
	if kinds.has("ped_kill"):
		wanted.add_heat(1.0, "Bir sivili öldürdün!")
	elif kinds.has("ped"):
		wanted.add_heat(0.5, "Bir sivili vurdun!")
	if kinds.has("police_car"):
		wanted.add_heat(0.4, "Polis aracına ateş ettin!")
	var chasing_thief := kinds.has("thief") or (game.snatch and game.snatch.state == "chase")  # kapkaççıya ateş: suç değil
	if wanted.stars == 0 and _crime_cd <= 0.0 and not (game.vigilante and game.vigilante.active) and not chasing_thief and not game.monsters.fighting() and not (game.rage and game.rage.fighting()) and wanted.police_sees_player(60.0):
		_crime_cd = 4.0
		wanted.add_heat(1.0, "Polisin önünde ateş açtın!")


func _update_gun_visual(walker: OnFoot) -> void:
	if not is_instance_valid(walker):
		_gun_walker = null
		return
	var show := current if armed() and not walker.swimming and not walker.skiing else -1
	if walker != _gun_walker or show != _gun_shown:
		_gun_walker = walker
		_gun_shown = show
		walker.set_weapon(show)


# ---------------------------------------------------------------- silahçı

func _update_shop(walker: OnFoot) -> void:
	var was := shop_open
	shop_open = -1
	if is_instance_valid(walker) and game.game_state == "play":
		for i in shops.size():
			var d := shops[i].global_position - walker.global_position
			d.y = 0.0
			if d.length() < 2.4:
				shop_open = i
	if shop_open >= 0 and was < 0 and game.wanted.stars > 0:
		game.hud.show_message("Aranırken silahçı sana satış yapmaz!")


func item_text(k: int) -> String:
	if k < W.size():
		var w: Dictionary = W[k]
		if owned[k]:
			return "%s mermisi (+%d)  %s" % [String(w.title), int(w.ammo_pack), Economy.fmt(int(w.ammo_price))]
		return "%s  %s" % [String(w.title), Economy.fmt(int(w.price))]
	return "İlk yardım (can doldur)  %s" % Economy.fmt(HEAL_PRICE)


func buy(k: int) -> bool:
	var eco := game.economy
	if game.wanted.stars > 0:
		game.hud.show_message("Aranırken silahçı sana satış yapmaz!")
		return false
	var cost: int
	if k < W.size():
		cost = int(W[k].ammo_price) if owned[k] else int(W[k].price)
	else:
		cost = HEAL_PRICE
		if is_instance_valid(game.walker) and game.walker.health >= 100.0:
			game.hud.show_message("Canın zaten dolu.")
			return false
	if eco.money < cost:
		game.hud.show_message("Yeterli paran yok: %s gerekli." % Economy.fmt(cost))
		return false
	eco.add(-cost)
	if k < W.size():
		if owned[k]:
			reserve[k] += int(W[k].ammo_pack)
			game.hud.show_message("%s mermisi alındı." % String(W[k].title))
		else:
			owned[k] = true
			reserve[k] += int(W[k].ammo_pack) - int(W[k].mag)
			mag[k] = int(W[k].mag)
			current = k
			game.hud.show_message("%s satın aldın!" % String(W[k].title))
	elif is_instance_valid(game.walker):
		game.walker.health = 100.0
		game.hud.show_message("Yaraların sarıldı.")
	return true


## Yakalanınca ağır silahlara el konur (tabanca kalır).
func confiscate() -> bool:
	var lost := false
	for i in [1, 2]:
		if owned[i]:
			lost = true
		owned[i] = false
		mag[i] = 0
		reserve[i] = 0
	if current > 0:
		current = 0 if owned[0] else -1
	reloading = 0.0
	return lost


func give_all() -> void:  # testler için
	for i in W.size():
		owned[i] = true
		mag[i] = int(W[i].mag)
		reserve[i] = int(W[i].ammo_pack)


# ---------------------------------------------------------------- kayıt (SaveSystem kullanır)

func reset_state() -> void:
	owned.assign([true, false, false])
	mag.assign([12, 0, 0])
	reserve.assign([24, 0, 0])
	current = 0
	reloading = 0.0


func set_state(own: Array, m: Array, r: Array, cur: int) -> void:
	reset_state()
	for i in mini(W.size(), own.size()):
		owned[i] = bool(own[i])
	for i in mini(W.size(), m.size()):
		mag[i] = maxi(int(m[i]), 0)
	for i in mini(W.size(), r.size()):
		reserve[i] = maxi(int(r[i]), 0)
	current = cur if cur >= -1 and cur < W.size() and (cur == -1 or owned[cur]) else -1
