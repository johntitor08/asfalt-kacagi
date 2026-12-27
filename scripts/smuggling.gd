class_name Smuggling
extends Node3D
## Gece kaçakçılığı: 21:00-05:00 arasında Liman'daki "KAÇAK MAL" işaretine araçla yavaşça gir; kasalar
## aracının üstüne yüklenir. Malları uzak bir mahalledeki alıcıya 4 dakikada götür. Polis, en kısa
## yolun üzerine ve yanına kontrol noktaları kurar (haritada mavi): yakınından geçersen mallar fark
## edilir, 2 yıldız aranırsın ve kontrol noktasındaki polisler peşine düşer. Alıcı, polis peşindeyken
## malı almaz. Çarpmalar kasaları kırar: ödeme sağlam kalan malla orantılıdır; hiç fark edilmeden
## teslim edersen temiz iş primi alırsın.

const COLOR := Color(0.9, 0.6, 0.22)
const BUYER_COLOR := Color(1.0, 0.82, 0.45)
const SPOT := [Vector2i(13, 6), Vector2i(13, 7)]
## [kavşak, komşu kavşak, ad]
const BUYERS := [
	[Vector2i(1, 2), Vector2i(2, 2), "Eski Çarşı"],
	[Vector2i(5, 14), Vector2i(6, 14), "Yeşiltepe"],
	[Vector2i(12, 14), Vector2i(12, 15), "Sanayi"],
]
const OPEN_FROM := 21.0
const OPEN_TO := 5.0
const TRIGGER := 5.5
const SLOW := 4.0
const TIME := 240.0
const BASE := 2000
const PER_M := 2.0
const CLEAN_BONUS := 1000
const MIN_CARGO := 25.0
const CHECK_SPOT := 30.0   # kontrol noktasındaki polis bu yakınlıkta görürse fark eder
const CHECK_NEAR := 14.0   # bu kadar yakından geçen her durumda fark edilir
const LEAVE_DIST := 80.0
const COOLDOWN := 60.0
const CRATE_LOSS := 1.3    # araç hasarının mala yansıması

var game: Game
var city: City
var marker: WorldMarker
var buyer_markers: Array[WorldMarker] = []
var active := false
var objective := ""
var time_left := -1.0
var cargo := 100.0
var spotted := false
var buyer := -1
var reward_base := 0
var checkpoints: Array = []   # Roadblocks sözlükleri
var last_end := ""            # testler için: teslim / kirildi / sure / terk / hurda / ...
var last_pay := 0
var _car: Vehicle
var _last_health := 0.0
var _crates: Node3D
var _used := false
var _cd := 0.0
var _hint_cd := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 10.0
	marker.radius = 2.6
	marker.label = "KAÇAK MAL"
	marker.position = city.lane_point(SPOT[0], SPOT[1], City.BLOCK * 0.5)
	add_child(marker)
	for b in BUYERS:
		var m := WorldMarker.new()
		m.color = BUYER_COLOR
		m.height = 10.0
		m.radius = 2.6
		m.label = "ALICI"
		m.position = city.lane_point(b[0], b[1], City.BLOCK * 0.5)
		m.visible = false
		add_child(m)
		buyer_markers.append(m)


## Diğer sistemlerin (barikat, rampa yerleşimi) kaçınacağı sabit noktalar.
func marker_points() -> Array:
	var out: Array = [marker.global_position]
	for m in buyer_markers:
		out.append(m.global_position)
	return out


func is_open() -> bool:
	var h := game.daynight.hours
	return h >= OPEN_FROM or h < OPEN_TO


func buyer_pos() -> Vector3:
	return buyer_markers[buyer].global_position if buyer >= 0 else Vector3.ZERO


func _physics_process(delta: float) -> void:
	_cd -= delta
	_hint_cd -= delta
	if game.game_state != "play":
		return
	marker.visible = not active and is_open()
	var me := game.current_target()
	if not is_instance_valid(me):
		return
	if not active:
		var car := game.player
		if not marker.visible or not is_instance_valid(car) or car.air:
			_used = false
			return
		var d := Vector2(car.global_position.x - marker.global_position.x, car.global_position.z - marker.global_position.z).length()
		if d > 12.0:
			_used = false
		elif d < TRIGGER and car.linear_velocity.length() < SLOW and not _used:
			_used = true
			_try_start()
		return
	_update(me, delta)


func _try_start() -> void:
	var why := ""
	if _cd > 0.0:
		why = "Yeni mal henüz gelmedi. Biraz bekle."
	elif game.wanted.stars > 0:
		why = "Polis peşindeyken mal yüklenmez. Önce polisi atlat."
	elif game.player.is_police:
		why = "Polis aracına kaçak mal yüklenmez."
	elif game.story.active or game.missions.active or game.race.active or game.vigilante.active or game.bounty.active or game.snatch.active or game.fire.active or (game.heist and game.heist.active) or (game.derby and game.derby.active) or (game.haul and game.haul.active) or (game.prison and game.prison.active) or (game.football and game.football.active) or (game.lunapark and game.lunapark.active) or (game.poyraz and game.poyraz.storm.active) or (game.metro and game.metro.busy()):
		why = "Önce elindeki işi bitir."
	elif game.taxi.carrying:
		why = "Araçta yolcun var. Önce onu bırak."
	if why != "":
		if _hint_cd <= 0.0:
			_hint_cd = 3.0
			game.hud.show_message(why)
		return
	start()


## Malları oyuncunun aracına yükler, alıcıyı seçer ve kontrol noktalarını kurar.
func start(force_buyer := -1) -> bool:
	if active or not is_instance_valid(game.player):
		return false
	var from := marker.global_position
	buyer = force_buyer if force_buyer >= 0 else _rng.randi() % BUYERS.size()
	var to := buyer_pos()
	_car = game.player
	_last_health = _car.health
	cargo = 100.0
	spotted = false
	active = true
	time_left = TIME
	reward_base = BASE + roundi(from.distance_to(to) * PER_M / 100.0) * 100
	buyer_markers[buyer].visible = true
	_place_checkpoints(from, to)
	_load_crates()
	_refresh_objective()
	game.hud.show_message("Kasalar yüklendi! Mavi kontrol noktalarından uzak dur, çarpma.")
	Sfx.play("mission_start", Vector3.INF, -4.0)
	print("[kacak] basladi: %s, %d kontrol noktasi, taban %d, aliciya %.0f m" % [BUYERS[buyer][2], checkpoints.size(), reward_base, _car.global_position.distance_to(to)])
	return true


## En kısa yolun (GPS) üstüne iki, bir blok yanındaki paralel yola bir kontrol noktası. Seçilen parça
## uygun değilse (Havaray hattının altı, rampa, işaret...) rotadaki en yakın uygun parçaya kayar.
func _place_checkpoints(from: Vector3, to: Vector3) -> void:
	var segs := route_segments(from, to)
	if segs.is_empty():
		return
	if segs.size() < 3:
		_place_on_route(segs, 0, from, to)
		return
	_place_on_route(segs, floori(segs.size() / 3.0), from, to)
	_place_on_route(segs, floori(segs.size() * 2.0 / 3.0), from, to)
	var mid: Array = segs[floori(segs.size() / 2.0)]
	var a: Vector2i = mid[0]
	var b: Vector2i = mid[1]
	var side := Vector2i(b.y - a.y, a.x - b.x)  # parçaya dik
	for s: int in [1, -1, 2, -2]:
		if _try_checkpoint(a + side * s, b + side * s, from, to):
			break


## Rotanın want numaralı parçasına, olmazsa ona en yakın uygun parçaya kontrol noktası kurar.
func _place_on_route(segs: Array, want: int, from: Vector3, to: Vector3) -> void:
	for off in segs.size():
		for i: int in ([want] if off == 0 else [want + off, want - off]):
			if i >= 0 and i < segs.size() and _try_checkpoint(segs[i][0], segs[i][1], from, to):
				return


## a-b yolu uygunsa (başlangıca ve alıcıya uzak, boş) kontrol noktasını kurar.
func _try_checkpoint(a: Vector2i, b: Vector2i, from: Vector3, to: Vector3) -> bool:
	if not (city.is_valid_node(a) and city.is_valid_node(b)):
		return false
	var dir := (city.node_pos(b) - city.node_pos(a)).normalized()
	for along: float in [Roadblocks.ALONG, City.BLOCK - Roadblocks.ALONG]:
		var c := city.node_pos(a) + dir * along
		if c.distance_to(from) > 120.0 and c.distance_to(to) > 90.0 and game.roadblocks.spot_free(a, b, c):
			checkpoints.append(game.roadblocks.build(a, b, along, "kontrol"))
			return true
	return false


## GPS rotasının geçtiği yol parçaları (kavşak çiftleri), sırasıyla.
func route_segments(from: Vector3, to: Vector3) -> Array:
	var pts := city.gps_route(from, to)
	var nodes: Array[Vector2i] = []
	for q in pts:
		var n := Vector2i(roundi(q.x / City.BLOCK), roundi(q.z / City.BLOCK))
		if absf(q.x - n.x * City.BLOCK) < 0.5 and absf(q.z - n.y * City.BLOCK) < 0.5:
			if nodes.is_empty() or nodes[nodes.size() - 1] != n:
				nodes.append(n)
	var out: Array = []
	for i in range(1, nodes.size()):
		var a := nodes[i - 1]
		var b := nodes[i]
		var step := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
		var n := a
		while n != b:
			out.append([n, n + step])
			n += step
	return out


func _load_crates() -> void:
	_crates = Node3D.new()
	var col: Vector4 = _car.spec.col
	var top := col.w + col.y * 0.5
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.55, 0.38, 0.2)
	var tarp := StandardMaterial3D.new()
	tarp.albedo_color = Color(0.2, 0.3, 0.22)
	var strap := StandardMaterial3D.new()
	strap.albedo_color = Color(0.08, 0.08, 0.08)
	for k in 2:
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.8, 0.5, 0.7)
		bm.material = wood
		box.mesh = bm
		box.position = Vector3(-0.42 + k * 0.84, top + 0.25, 0.35)
		_crates.add_child(box)
	var cover := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.75, 0.08, 0.8)
	cm.material = tarp
	cover.mesh = cm
	cover.position = Vector3(0, top + 0.54, 0.35)
	_crates.add_child(cover)
	for z in [0.15, 0.55]:
		var s := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(1.8, 0.56, 0.05)
		sm.material = strap
		s.mesh = sm
		s.position = Vector3(0, top + 0.27, z)
		_crates.add_child(s)
	_car.add_child(_crates)


func _refresh_objective() -> void:
	var c := "mal %%%d" % roundi(cargo)
	if not is_instance_valid(_car) or game.player != _car:
		objective = "KAÇAKÇILIK  ·  Mallar araçta kaldı: geri dön  ·  %s" % c
	elif game.wanted.stars > 0:
		objective = "KAÇAKÇILIK  ·  Polisi atlat, sonra alıcıya git  ·  %s" % c
	else:
		objective = "KAÇAKÇILIK  ·  Malları %s'deki alıcıya götür  ·  %s" % [BUYERS[buyer][2], c]


func _update(me: Node3D, delta: float) -> void:
	if not is_instance_valid(_car) or _car.is_destroyed:
		end("Araç hurdaya döndü, mallar yandı.", "hurda")
		return
	time_left -= delta
	if time_left <= 0.0:
		end("Süre doldu: alıcı beklemedi, mallar elinde kaldı.", "sure")
		return
	if _car.health < _last_health:
		cargo -= (_last_health - _car.health) * CRATE_LOSS
		if cargo <= MIN_CARGO:
			end("Kasalar paramparça oldu. Alıcı kırık mal almaz.", "kirildi")
			return
	_last_health = _car.health
	var in_it := game.player == _car
	if not in_it and me.global_position.distance_to(_car.global_position) > LEAVE_DIST:
		end("Kaçak malı bırakıp gittin.", "terk")
		return
	game.roadblocks.update_targets()
	for cp: Dictionary in checkpoints:
		if cp.released:
			continue
		var d := me.global_position.distance_to(cp.center)
		if d > CHECK_SPOT:
			continue
		var seen := d < CHECK_NEAR
		for c in cp.cars:
			if is_instance_valid(c) and (c as Vehicle).ai and ((c as Vehicle).ai as PoliceAI).sees_player:
				seen = true
		if seen:
			_spotted(cp)
	_refresh_objective()
	if in_it and game.wanted.stars == 0:
		var bp := buyer_pos()
		var bd := Vector2(_car.global_position.x - bp.x, _car.global_position.z - bp.z).length()
		if bd < TRIGGER and _car.linear_velocity.length() < SLOW:
			_deliver()
	elif in_it and game.wanted.stars > 0:
		var bp2 := buyer_pos()
		if Vector2(_car.global_position.x - bp2.x, _car.global_position.z - bp2.z).length() < TRIGGER * 2.0 and _hint_cd <= 0.0:
			_hint_cd = 4.0
			game.hud.show_message("Alıcı polisi görünce kaçar. Önce polisi atlat.")


func _spotted(cp: Dictionary) -> void:
	var need: float = WantedSystem.HEAT_FOR_STAR[2] + 0.1 - game.wanted.heat
	game.wanted.add_heat(maxf(need, 0.5), "Kontrol noktasında kaçak mal fark edildi!")
	game.roadblocks.release(cp)
	spotted = true
	print("[kacak] kontrol noktasinda fark edildi")


func _deliver() -> void:
	var pay := roundi(reward_base * cargo / 100.0)
	var bonus := 0 if spotted else CLEAN_BONUS
	last_pay = pay + bonus
	game.economy.add(last_pay)
	game.stats["kacak"] = int(game.stats.get("kacak", 0)) + 1
	game.stats["kacak_kazanc"] = int(game.stats.get("kacak_kazanc", 0)) + last_pay
	game.hud.flash_big("MAL TESLİM", COLOR, 1.3)
	Sfx.play("mission_pass", Vector3.INF, -3.0)
	var txt := "Mallar teslim edildi (%%%d sağlam): +%s" % [roundi(cargo), Economy.fmt(pay)]
	if bonus > 0:
		txt += "  · temiz iş primi +%s" % Economy.fmt(bonus)
	end(txt, "teslim")
	game.saves.autosave()


func end(msg: String, why: String) -> void:
	last_end = why
	if msg != "":
		game.hud.show_message(msg)
	print("[kacak] bitti: %s" % why)
	if why != "teslim" and why != "sifir":
		Sfx.play("mission_fail", Vector3.INF, -6.0)
	for cp: Dictionary in checkpoints:
		game.roadblocks.remove(cp)
	checkpoints.clear()
	if is_instance_valid(_crates):
		_crates.queue_free()
	_crates = null
	_car = null
	if buyer >= 0:
		buyer_markers[buyer].visible = false
	buyer = -1
	active = false
	time_left = -1.0
	objective = ""
	_cd = COOLDOWN if why == "teslim" else 0.0


func fail(reason: String) -> void:
	if active:
		end(reason, "basarisiz")


func reset() -> void:
	if active:
		end("", "sifir")
	_cd = 0.0
	_used = false


func blips() -> Array:
	var out := []
	if active:
		out.append([buyer_pos(), BUYER_COLOR, 9.0, true])
		if is_instance_valid(_car) and game.player != _car:
			out.append([_car.global_position, COLOR, 7.0, true])
	elif marker.visible:
		out.append([marker.global_position, COLOR, 7.0, false])
	return out
