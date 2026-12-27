class_name StreetRace
extends Node
## Sokak yarışı. Şehirdeki deniz yeşili buluşma noktasına araçla gelip içinde durunca katılım ücreti ödenir,
## oyuncu ve üç rakip ızgaraya dizilir (oyuncu arka sırada). Geri sayımdan sonra kavşaklardaki
## kontrol noktalarından bitişe yarışılır; trafik açıktır. Birinci ve ikinci ödül alır.
## Araçtan inersen, araç hurdaya dönerse, yakalanırsan ya da iptal tuşuna basarsan yarışı kaybedersin.

const COLOR := Color(0.1, 0.78, 0.62)
const FEE := 150
const TRIGGER := 7.0
const NODES := 11          # rotadaki kontrol noktası sayısı (~750 m)
const COUNTDOWN := 3.0
const GIVERS := 2
const RIVALS := [
	{"name": "Şimşek", "type": "sport", "color": Color(0.98, 0.8, 0.08), "blip": Color(1.0, 0.85, 0.2), "skill": 0.97, "slot": 0, "lane": 2.6},
	{"name": "Gölge", "type": "sport", "color": Color(0.26, 0.1, 0.42), "blip": Color(0.7, 0.45, 1.0), "skill": 0.95, "slot": 1, "lane": -2.2},
	{"name": "Kurt", "type": "hatch", "color": Color(0.4, 0.82, 0.12), "blip": Color(0.5, 1.0, 0.3), "skill": 1.0, "slot": 2, "lane": -1.0},
]
## Izgara: [yol boyunca uzaklık, şerit] — 0-2 rakipler, 3 oyuncu (arka sıra, sağ)
const GRID_SLOTS := [[36.0, City.LANE], [36.0, -City.LANE], [26.0, -City.LANE], [26.0, City.LANE]]

var game: Game
var city: City
var givers: Array[WorldMarker] = []
var beacon: WorldMarker
var finish_flag: WorldMarker

var state := "idle"            # idle | countdown | racing
var active := false            # HUD için: yarış sürüyor (geri sayım dahil)
var objective := ""
var time_left := -1.0          # süre sınırı yok (HUD bunun yerine timer_text kullanır)
var has_target := false
var target_pos := Vector3.ZERO
var route := PackedVector3Array()
var route_nodes: Array[Vector2i] = []
var cum := PackedFloat32Array()  # başlangıçtan her kontrol noktasına yol uzunluğu
var start_node := Vector2i.ZERO
var player_idx := 0
var elapsed := 0.0
var place := 0                 # oyuncunun anlık sırası (1..4)
var finish_order: Array[String] = []
var rivals: Array[Vehicle] = []
var last_result := {}          # test ve özet için: sıra, ödül, süre

var _giver_info: Array[Dictionary] = []
var _used_giver := 0
var _car: Vehicle
var _cd := 0.0
var _start_cd := 0.0
var _hint_cd := 0.0
var _flip_t: Array[float] = []
var _leftover: Array[Vehicle] = []
var _cleanup_t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for i in GIVERS:
		var m := WorldMarker.new()
		m.color = COLOR
		m.height = 14.0
		m.radius = 1.0
		m.label = "SOKAK YARIŞI"
		add_child(m)
		givers.append(m)
		_giver_info.append({})
		_place_giver(i)
	beacon = WorldMarker.new()
	beacon.color = COLOR
	beacon.height = 90.0
	beacon.radius = 1.6
	beacon.ring = true
	beacon.visible = false
	add_child(beacon)
	finish_flag = WorldMarker.new()
	finish_flag.color = Color.WHITE
	finish_flag.height = 30.0
	finish_flag.radius = 1.2
	finish_flag.label = "BİTİŞ"
	finish_flag.visible = false
	add_child(finish_flag)


# ---------------------------------------------------------------- buluşma noktaları

func _center() -> Vector3:
	var t: Node3D = game.current_target() if game else null
	return t.global_position if is_instance_valid(t) else Vector3(City.GRID * City.BLOCK * 0.5, 0, City.GRID * City.BLOCK * 0.5)


func _place_giver(i: int) -> void:
	for attempt in 20:
		var info := city.random_spawn(_center(), 120.0, 420.0, [])
		if info.is_empty():
			continue
		var dir: Vector3 = info["dir"]
		var p: Vector3 = info["pos"] + dir.cross(Vector3.UP) * 4.6
		p.y = City.CURB_H
		var ok := not Havaray.blocks(info["from"], info["to"])
		for j in givers.size():
			if j != i and givers[j].position.distance_to(p) < 150.0:
				ok = false
		if game and game.missions:
			for g in game.missions.givers:
				if g.position.distance_to(p) < 40.0:
					ok = false
		if ok or attempt == 19:
			givers[i].position = p
			_giver_info[i] = info
			return


func _hint(text: String) -> void:
	if _hint_cd <= 0.0:
		_hint_cd = 3.0
		game.hud.show_message(text)


func _can_offer() -> bool:
	return not game.missions.active and not (game.story and game.story.active) and not game.taxi.carrying and not (game.fire and game.fire.active) and not (game.heist and game.heist.active) and not (game.derby and game.derby.active) and not (game.haul and game.haul.active) and not (game.prison and game.prison.active) and not (game.football and game.football.active) and not (game.lunapark and game.lunapark.active) and not (game.poyraz and game.poyraz.storm.active) and not (game.metro and game.metro.busy())


# ---------------------------------------------------------------- akış

func _physics_process(delta: float) -> void:
	_start_cd -= delta
	_hint_cd -= delta
	_cleanup(delta)
	var show := state == "idle" and _can_offer()
	for g in givers:
		g.visible = show
	if state == "idle":
		if game.game_state == "play" and show:
			_check_givers()
		return
	if state == "countdown":
		_update_countdown(delta)
	elif state == "racing":
		_update_race(delta)


func _check_givers() -> void:
	if _start_cd > 0.0:
		return
	var t := game.current_target()
	if not is_instance_valid(t):
		return
	for i in givers.size():
		if givers[i].global_position.distance_to(t.global_position) > TRIGGER:
			continue
		if not game.in_car() or game.player.air:
			_hint("Sokak yarışı için bir araç lazım.")
			return
		if game.wanted.stars > 0:
			_hint("Aranırken yarışa katılamazsın. Önce polisi atlat.")
			return
		if game.bounty.active:
			_hint("Önce ödül avını bitir.")
			return
		if game.smuggling.active:
			_hint("Önce kaçak malı teslim et.")
			return
		if game.economy.money < FEE:
			_hint("Katılım ücreti %s. Paran yetmiyor." % Economy.fmt(FEE))
			return
		if game.player.linear_velocity.length() > 5.0:
			_hint("Yarışa katılmak için işaretin içinde dur. Katılım: %s" % Economy.fmt(FEE))
			return
		start(i)
		return


## i. buluşma noktasında yarışı başlatır: ücret, rota, ızgara, rakipler, geri sayım.
func start(i: int) -> void:
	var info: Dictionary = _giver_info[i]
	if info.is_empty():
		return
	_used_giver = i
	var from: Vector2i = info["from"]
	var to: Vector2i = info["to"]
	route_nodes = _make_route(from, to)
	if route_nodes.size() < 5:
		_hint("Burada yarış düzenlenemedi.")
		_start_cd = 3.0
		return
	game.economy.add(-FEE)
	start_node = from
	route = PackedVector3Array()
	cum = PackedFloat32Array()
	var prev := city.node_pos(from)
	var total := 0.0
	for n in route_nodes:
		var p := city.node_pos(n)
		total += prev.distance_to(p)
		route.append(p)
		cum.append(total)
		prev = p
	_car = game.player
	_clear_grid(from, to)
	var dir := (city.node_pos(to) - city.node_pos(from)).normalized()
	var basis := Basis.looking_at(dir, Vector3.UP)
	_car.place(Transform3D(basis, _slot_pos(from, to, 3) + Vector3.UP * 0.9))
	_car.controls_enabled = false
	rivals.clear()
	_flip_t.clear()
	for r in RIVALS:
		var car := Vehicle.new()
		car.configure(r.type)
		car.body_color = r.color
		car.protected = true
		car.damage_scale = 0.4  # yarışçılar kolay hurdaya dönmesin
		car.set_meta("racer", r.name)
		var ai := RacerAI.new()
		ai.setup(car, city, from, to)
		ai.skill = r.skill
		ai.set_route(route, city.node_pos(from), r.lane)
		car.ai = ai
		car.add_child(ai)
		car.set_driver(null, _rng)
		car.transform = Transform3D(basis, _slot_pos(from, to, r.slot) + Vector3.UP * 0.9)
		game.add_child(car)
		car.reset_physics_interpolation()
		car.controls_enabled = false
		rivals.append(car)
		_flip_t.append(0.0)
	state = "countdown"
	active = true
	has_target = true
	player_idx = 0
	elapsed = 0.0
	place = 4
	finish_order.clear()
	last_result = {}
	_cd = COUNTDOWN + 1.0  # ilk saniye başlık görünür, sonra 3-2-1
	_update_target()
	finish_flag.global_position = route[route.size() - 1]
	finish_flag.visible = true
	beacon.set_color(COLOR)
	objective = "SOKAK YARIŞI  ·  hazırlan"
	game.clear_waypoint()
	game.hud.flash_big("SOKAK YARIŞI", COLOR, 1.0)
	var msg := "Katılım %s ödendi. %d kontrol noktası, %d m. Birinciye %s!" % [Economy.fmt(FEE), route.size(), roundi(total), Economy.fmt(prize_for(1))]
	if _car.type == "van" or _car.type == "truck":
		msg += "  Bu araçla kazanmak zor!"
	game.hud.show_message(msg)
	Sfx.play("mission_start")
	print("[yaris] basladi: %d nokta, %d m, oyuncu %s" % [route.size(), roundi(total), _car.type])


func _slot_pos(from: Vector2i, to: Vector2i, slot: int) -> Vector3:
	var s: Array = GRID_SLOTS[slot]
	var a := city.node_pos(from)
	var dir := (city.node_pos(to) - a).normalized()
	return a + dir * float(s[0]) + dir.cross(Vector3.UP) * float(s[1])


## Izgaranın çevresindeki trafik araçlarını ve terk edilmiş araçları kaldırır.
func _clear_grid(from: Vector2i, to: Vector2i) -> void:
	var c := (city.node_pos(from) + city.node_pos(to)) * 0.5
	var keep: Array[Vehicle] = []
	for v in game.traffic.cars:
		if is_instance_valid(v) and v.global_position.distance_to(c) < 60.0:
			v.queue_free()
		elif is_instance_valid(v):
			keep.append(v)
	game.traffic.cars = keep
	for v in game.abandoned.duplicate():
		if is_instance_valid(v) and v != _car and not v.protected and v.global_position.distance_to(c) < 45.0:
			game.abandoned.erase(v)
			v.queue_free()


## Başlangıç yolunun ucundan itibaren kavşaklardan geçen, aynı kavşağa iki kez uğramayan rota.
func _make_route(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	for attempt in 30:
		var path: Array[Vector2i] = [to]
		var visited := {from: true, to: true}
		var prev := from
		var cur := to
		while path.size() < NODES:
			var straight := cur + (cur - prev)
			var opts: Array[Vector2i] = []
			for n in city.neighbors(cur):
				if not visited.has(n) and not (game and game.stunts and game.stunts.blocks(cur, n)) and not Havaray.blocks(cur, n):
					opts.append(n)
			if opts.is_empty():
				break
			var nxt: Vector2i = opts[_rng.randi() % opts.size()]
			if opts.has(straight) and _rng.randf() < 0.45:
				nxt = straight
			visited[nxt] = true
			path.append(nxt)
			prev = cur
			cur = nxt
		if path.size() > best.size():
			best = path
		if best.size() >= NODES:
			break
	return best


func _update_countdown(delta: float) -> void:
	if _check_abort():
		return
	var before := ceili(_cd)
	_cd -= delta
	_car.controls_enabled = false
	if ceili(_cd) != before and _cd > 0.0:
		game.hud.flash_big(str(ceili(_cd)), COLOR, 0.8)
		Sfx.play("checkpoint", Vector3.INF, -2.0, 0.8)
	objective = "SOKAK YARIŞI  ·  hazırlan"
	if _cd <= 0.0:
		state = "racing"
		_car.controls_enabled = true
		for v in rivals:
			v.controls_enabled = true
			(v.ai as RacerAI).racing = true
		game.hud.flash_big("BAŞLA!", Color(0.4, 1.0, 0.5), 1.2)
		Sfx.play("checkpoint", Vector3.INF, 0.0, 1.4)
		print("[yaris] basla")


## Oyuncu yarıştan düştü mü (araçtan indi, araç hurda, yakalandı)?
func _check_abort() -> bool:
	if game.game_state != "play":
		return false
	if game.player != _car or not is_instance_valid(_car):
		fail("Araçtan indin: yarışı bıraktın.")
		return true
	if _car.is_destroyed:
		fail("Aracın hurdaya döndü.", true)
		return true
	return false


func _update_race(delta: float) -> void:
	if _check_abort():
		return
	if game.game_state != "play":
		return
	elapsed += delta
	# oyuncunun kontrol noktası
	var pp := _car.global_position
	if Vector2(pp.x - route[player_idx].x, pp.z - route[player_idx].z).length() < RacerAI.CP_RADIUS:
		player_idx += 1
		if player_idx >= route.size():
			finish_order.append("Sen")
			_finish_player()
			return
		Sfx.play("checkpoint", Vector3.INF, 0.0, 1.0 + player_idx * 0.03)
		_update_target()
	# rakipler: bitirenler, yetişme ayarı, kurtarma
	var my := _progress(player_idx, pp)
	for k in rivals.size():
		var v := rivals[k]
		if not is_instance_valid(v):
			continue
		var ai := v.ai as RacerAI
		if ai.finished and not finish_order.has(RIVALS[k].name):
			finish_order.append(RIVALS[k].name)
			game.hud.show_message("%s bitirdi (%d.)" % [RIVALS[k].name, finish_order.size()])
		if v.is_destroyed or ai.finished:
			continue
		var theirs := _progress(ai.idx, v.global_position)
		ai.rubber = clampf(1.0 + (my - theirs) / 300.0 * 0.2, 0.85, 1.12)
		_recover(k, v, ai, delta)
	# anlık sıra
	place = 1 + finish_order.size()
	for k in rivals.size():
		var v := rivals[k]
		if not is_instance_valid(v) or finish_order.has(RIVALS[k].name):
			continue
		var ai := v.ai as RacerAI
		if not v.is_destroyed and _progress(ai.idx, v.global_position) > my:
			place += 1
	objective = "SOKAK YARIŞI  ·  kontrol noktası %d / %d" % [mini(player_idx + 1, route.size()), route.size()]
	var running := 0
	for k in rivals.size():
		if is_instance_valid(rivals[k]) and not rivals[k].is_destroyed and not finish_order.has(RIVALS[k].name):
			running += 1
	if running == 0 and finish_order.size() == rivals.size():
		finish_order.append("Sen")
		_finish_player(true)


## Rotada kat edilen yol (metre, yaklaşık).
func _progress(idx: int, pos: Vector3) -> float:
	if idx >= route.size():
		return cum[cum.size() - 1] + 1000.0
	var p := route[idx]
	return cum[idx] - Vector2(pos.x - p.x, pos.z - p.z).length()


## Takılan ya da devrilen rakibi yola geri koyar (devrilme her yerde, ışınlama yalnızca oyuncu uzaktayken).
func _recover(k: int, v: Vehicle, ai: RacerAI, delta: float) -> void:
	if v.global_transform.basis.y.y < 0.4:
		_flip_t[k] += delta
	else:
		_flip_t[k] = 0.0
	if _flip_t[k] > 2.0:
		_flip_t[k] = 0.0
		v.reset_upright()
		return
	var far := v.global_position.distance_to(_car.global_position) > 50.0
	if ai.stalled > 8.0 and far:
		var b := route[ai.idx]
		var a := city.node_pos(start_node) if ai.idx == 0 else route[ai.idx - 1]
		var dir := (b - a).normalized()
		var p := b - dir * 25.0 + dir.cross(Vector3.UP) * ai.lane
		v.place(Transform3D(Basis.looking_at(dir, Vector3.UP), p + Vector3.UP * 0.9))
		v.linear_velocity = dir * 8.0
		ai.stalled = 0.0
		print("[yaris] %s yola geri kondu" % RIVALS[k].name)


func _update_target() -> void:
	target_pos = route[player_idx]
	beacon.global_position = target_pos
	beacon.visible = player_idx < route.size() - 1
	var nxt := route[player_idx + 1] if player_idx + 1 < route.size() else target_pos + (target_pos - (route[player_idx - 1] if player_idx > 0 else city.node_pos(start_node)))
	beacon.set_ring_dir(nxt - target_pos)


func prize_for(p: int) -> int:
	if p == 1:
		var length := cum[cum.size() - 1] if cum.size() > 0 else 750.0
		return 300 + int(length * 0.8)
	if p == 2:
		return FEE * 2
	return 0


func _finish_player(last := false) -> void:
	var p := finish_order.find("Sen") + 1
	var prize := prize_for(p)
	if prize > 0:
		game.economy.add(prize)
	game.stats["yaris"] = int(game.stats.get("yaris", 0)) + 1
	if p == 1:
		game.stats["yaris_birinci"] = int(game.stats.get("yaris_birinci", 0)) + 1
	game.stats["yaris_kazanc"] = int(game.stats.get("yaris_kazanc", 0)) + prize
	last_result = {"place": p, "prize": prize, "time": elapsed, "order": finish_order.duplicate()}
	var order := ""
	for k in finish_order.size():
		order += "%s%d. %s" % ["   " if k > 0 else "", k + 1, finish_order[k]]
	for k in rivals.size():
		if not finish_order.has(RIVALS[k].name):
			order += "   –  %s" % RIVALS[k].name
	var t := "%d:%04.1f" % [int(elapsed) / 60, fmod(elapsed, 60.0)]
	if p == 1:
		game.hud.flash_big("BİRİNCİ OLDUN!  %s" % Economy.fmt(prize), Color(0.4, 1.0, 0.5), 3.0)
		Sfx.play("mission_pass")
	elif prize > 0:
		game.hud.flash_big("%d. OLDUN  %s" % [p, Economy.fmt(prize)], COLOR, 3.0)
		Sfx.play("mission_pass", Vector3.INF, -3.0, 0.9)
	else:
		game.hud.flash_big("%d. OLDUN" % p, Color(1.0, 0.55, 0.35), 3.0)
		Sfx.play("mission_fail", Vector3.INF, -6.0)
	game.hud.show_message(("Rakiplerin hepsi bitirdi.  " if last else "") + "Süre %s   ·   %s" % [t, order])
	print("[yaris] bitti: %d. sira, odul %d, sure %.1f, sira %s" % [p, prize, elapsed, str(finish_order)])
	game.saves.autosave.call_deferred()
	_end()


func fail(reason: String, quiet := false) -> void:
	if state == "idle":
		return
	print("[yaris] basarisiz: %s" % reason)
	last_result = {"place": 0, "prize": 0, "time": elapsed, "reason": reason}
	if not quiet and reason != "":
		game.hud.flash_big("YARIŞ KAYBEDİLDİ", Color(1.0, 0.35, 0.25), 2.5)
		Sfx.play("mission_fail")
		game.hud.show_message(reason)
	if is_instance_valid(_car) and not _car.is_destroyed and game.player == _car:
		_car.controls_enabled = true
	_end()


func _end() -> void:
	state = "idle"
	active = false
	has_target = false
	objective = ""
	beacon.visible = false
	finish_flag.visible = false
	for v in rivals:
		if not is_instance_valid(v):
			continue
		v.controls_enabled = true
		var ai := v.ai as RacerAI
		if not ai.racing or ai.finished:
			ai.to_traffic()
		# yarışanlar bitişe kadar sürer, sonra trafiğe karışır
		_leftover.append(v)
	rivals.clear()
	_car = null
	_place_giver(_used_giver)
	_start_cd = 4.0


## Yarış bitince rakipler oyuncudan uzaklaşınca silinir.
func _cleanup(delta: float) -> void:
	_cleanup_t -= delta
	if _cleanup_t > 0.0:
		return
	_cleanup_t = 1.0
	var t := game.current_target()
	var keep: Array[Vehicle] = []
	for v in _leftover:
		if not is_instance_valid(v):
			continue
		if not is_instance_valid(t) or v.global_position.distance_to(t.global_position) > 220.0:
			if game.player != v:
				v.queue_free()
				continue
		if game.player == v:
			v.protected = false  # oyuncu bir rakibin aracını aldı: artık onun
			continue
		keep.append(v)
	_leftover = keep


## HUD'daki büyük satır: sıra ve geçen süre.
func timer_text() -> String:
	if state == "countdown":
		return "%d" % clampi(ceili(_cd), 1, ceili(COUNTDOWN))
	return "%d. / %d    %d:%04.1f" % [place, rivals.size() + 1, int(elapsed) / 60, fmod(elapsed, 60.0)]


## Mini harita için rakiplerin konumu ve rengi.
func rival_blips() -> Array:
	var out := []
	for k in rivals.size():
		var v := rivals[k]
		if is_instance_valid(v) and not v.is_destroyed:
			out.append([v.global_position, RIVALS[k].blip, 6.0, false])
	return out


## Kayıt yüklenirken / yeni oyunda: yarış ve rakipler silinir.
func reset() -> void:
	for v in rivals + _leftover:
		if is_instance_valid(v) and v != game.player:
			v.queue_free()
	rivals.clear()
	_leftover.clear()
	state = "idle"
	active = false
	has_target = false
	objective = ""
	_car = null
	beacon.visible = false
	finish_flag.visible = false
	_start_cd = 2.0
