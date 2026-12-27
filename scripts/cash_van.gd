class_name CashVan
extends Node3D
## Para nakil aracı: gündüz (09:00-18:00) yaklaşık dört oyun saatinde bir, zırhlı bir minibüs
## şehrin bir yerinden ötekine para taşır. Mini haritada ve büyük haritada altın kareyle görünür.
## Ona saldırınca alarm verir ve hızlanır (1 yıldız); canı %40'a inince durur, arka kapısından
## üç para çantası saçılır (2 yıldız). Çantaları yayayken ya da araçla üstünden geçerek topla.
## Varış noktasına ulaşırsa fırsat kaçar.

const COLOR := Color(1.0, 0.78, 0.15)
const VAN_COLOR := Color(0.13, 0.27, 0.19)
const DAY := [9.0, 18.0]
const GAP_HOURS := 4.0
const FIRST_HOURS := 1.0    # yeni oyunda ilk sefere kadar
const STOP_HEALTH := 40.0
const BAGS := 3
const BAG_LIFE := 90.0
const SPEED_CALM := 0.42    # RacerAI hız oranı (azami hızın)
const SPEED_ALARM := 0.78
const LANE := 2.8

var game: Game
var city: City
var state := "idle"         # idle, driving, stopped
var van: Vehicle
var ai: RacerAI
var bags: Array[Node3D] = []
var bag_value: Array[int] = []
var alarmed := false
var wait_hours := FIRST_HOURS
var from_name := ""
var to_name := ""
var _last_hours := -1.0
var _bag_t := 0.0
var _flip_t := 0.0
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _leftover: Array[Vehicle] = []
var _bag_parts: Array = []


func _ready() -> void:
	_rng.randomize()
	if BuildingKit.available():
		_bag_parts = BuildingKit.parts("para_cantasi")


func active() -> bool:
	return state != "idle"


## Yeni oyun ya da kayıt yükleme: olay iptal, ilk sefer bir saat sonra.
func reset() -> void:
	_clear(true)
	wait_hours = FIRST_HOURS
	_last_hours = -1.0


func _clear(remove_van: bool) -> void:
	for b in bags:
		if is_instance_valid(b):
			b.queue_free()
	bags.clear()
	bag_value.clear()
	if is_instance_valid(van):
		if remove_van:
			van.queue_free()
		else:
			_leftover.append(van)
	van = null
	ai = null
	state = "idle"
	alarmed = false


func _can_start() -> bool:
	if game.game_state != "play" or game.wanted.stars > 0:
		return false
	if game.missions.active or game.race.active or game.taxi.carrying or (game.story and game.story.active):
		return false
	if (game.vigilante and game.vigilante.active) or (game.fire and game.fire.active) or (game.heist and game.heist.active) or (game.derby and game.derby.active) or (game.haul and game.haul.active) or (game.prison and game.prison.active) or (game.football and game.football.active) or (game.lunapark and game.lunapark.active) or (game.metro and game.metro.busy()):
		return false
	return true


func _process(delta: float) -> void:
	_t += delta
	var h := game.daynight.hours
	if _last_hours < 0.0 or game.game_state != "play":
		_last_hours = h
		return
	var dh := fposmod(h - _last_hours, 24.0)
	_last_hours = h
	if state == "idle" and dh > 0.0 and dh < 6.0:
		wait_hours -= dh
		if wait_hours <= 0.0 and h >= DAY[0] and h < DAY[1] and _can_start():
			start()
	for i in bags.size():
		var b := bags[i]
		if is_instance_valid(b) and b.visible:
			b.rotation.y = _t * 2.0 + i
			(b.get_child(0) as Node3D).position.y = 0.35 + sin(_t * 3.0 + i) * 0.08


## Seferi başlatır: oyuncudan 250-500 m uzakta bir kavşaktan, en az 8 blok ötedeki kavşağa.
func start() -> bool:
	var me := game.current_target()
	var center := me.global_position if is_instance_valid(me) else Vector3(560, 0, 560)
	var a := Vector2i(-1, -1)
	for attempt in 60:
		var n := Vector2i(_rng.randi_range(1, City.GRID - 1), _rng.randi_range(1, City.GRID - 1))
		var d := city.node_pos(n).distance_to(Vector3(center.x, 0, center.z))
		if d > 250.0 and d < 500.0:
			a = n
			break
	if a.x < 0:
		return false
	var b := a
	for attempt in 60:
		var n := Vector2i(_rng.randi_range(0, City.GRID), _rng.randi_range(0, City.GRID))
		if city.manhattan(a, n) >= 8:
			b = n
			break
	if b == a:
		return false
	var nodes := route_toward(city, _rng, a, b)
	if nodes.size() < 4:
		return false
	var pts := PackedVector3Array()
	for n in nodes:
		pts.append(city.node_pos(n))
	var pa := city.node_pos(a)
	var dir := (pts[0] - pa).normalized()
	var spawn := pa + dir * 14.0 + dir.cross(Vector3.UP) * LANE
	for c in game.traffic.cars:
		if is_instance_valid(c) and c.global_position.distance_to(spawn) < 14.0:
			c.queue_free()
	van = Vehicle.new()
	van.configure("van")
	van.body_color = VAN_COLOR
	van.protected = true
	van.damage_scale = 0.45
	van.set_meta("cash_van", true)
	ai = RacerAI.new()
	ai.setup(van, city, a, nodes[0])
	ai.skill = SPEED_CALM
	ai.set_route(pts, pa, LANE)
	ai.racing = true
	van.ai = ai
	van.add_child(ai)
	van.set_driver(null, _rng)
	van.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), spawn + Vector3.UP * 0.9)
	game.add_child(van)
	van.reset_physics_interpolation()
	van.linear_velocity = dir * 6.0
	_add_labels(van)
	state = "driving"
	alarmed = false
	_flip_t = 0.0
	from_name = city.district_name(city.district_at(pa))
	to_name = city.district_name(city.district_at(pts[pts.size() - 1]))
	game.hud.show_message("Para nakil aracı yola çıktı: %s → %s. Durdurursan içindeki para senin (haritada altın kare)." % [from_name, to_name])
	game.hud.flash_big("PARA NAKİL ARACI", COLOR, 1.2)
	Sfx.play("mission_start", Vector3.INF, -4.0)
	print("[nakil] basladi: %s -> %s, %d kavsak" % [str(a), str(b), nodes.size()])
	return true


## Yan yüzlerde "PARA NAKİL" yazısı.
func _add_labels(v: Vehicle) -> void:
	var half := float(v.spec.wid) * 0.5 + 0.03
	for s: float in [-1.0, 1.0]:
		var lb := Label3D.new()
		lb.text = "PARA NAKİL"
		lb.font_size = 72
		lb.outline_size = 10
		lb.pixel_size = 0.007
		lb.modulate = Color(1.0, 0.85, 0.3)
		lb.outline_modulate = Color(0, 0, 0, 0.8)
		lb.double_sided = false  # öbür yandaki yazı tavanın üstünden ters görünmesin
		lb.position = Vector3(half * s, 1.15, 0.2)
		lb.rotation.y = PI * 0.5 * s
		lb.visibility_range_end = 120.0
		v.add_child(lb)


## a'dan b'ye, her adımda b'ye yaklaşan (x ya da z yönünde) kavşak listesi; a dahil değil.
## Düz gitmeyi biraz yeğler, böylece rota birkaç kez döner ama zikzak çizmez.
static func route_toward(c: City, rng: RandomNumberGenerator, a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var cur := a
	var last := Vector2i.ZERO
	while cur != b and out.size() < 64:
		var opts: Array[Vector2i] = []
		if b.x != cur.x:
			opts.append(Vector2i(signi(b.x - cur.x), 0))
		if b.y != cur.y:
			opts.append(Vector2i(0, signi(b.y - cur.y)))
		var step: Vector2i = opts[rng.randi() % opts.size()]
		if opts.has(last) and rng.randf() < 0.7:
			step = last
		cur += step
		last = step
		if not c.is_valid_node(cur):
			break
		out.append(cur)
	return out


func _physics_process(delta: float) -> void:
	_cleanup()
	if game.game_state != "play":
		return
	match state:
		"driving":
			_drive(delta)
		"stopped":
			_loot(delta)


func _player_near(r: float) -> bool:
	var me := game.current_target()
	return is_instance_valid(me) and is_instance_valid(van) and me.global_position.distance_to(van.global_position) < r


func _drive(delta: float) -> void:
	if not is_instance_valid(van):
		_clear(true)
		wait_hours = GAP_HOURS
		return
	if not alarmed and van.health < 97.0 and _player_near(60.0):
		alarmed = true
		ai.skill = SPEED_ALARM
		game.wanted.add_heat(1.0, "Para nakil aracına saldırdın!")
		game.hud.show_message("Nakil aracı alarm verdi ve kaçıyor! Canı %40'a inince durur.")
	if van.health <= STOP_HEALTH or van.is_destroyed:
		_stop()
		return
	if ai.finished:
		game.hud.show_message("Para nakil aracı varış noktasına ulaştı (%s). Fırsat kaçtı." % to_name)
		Sfx.play("mission_fail", Vector3.INF, -6.0)
		print("[nakil] vardi")
		van.protected = false
		_clear(false)
		wait_hours = GAP_HOURS
		return
	# devrilirse doğrul; oyuncu uzaktayken takılırsa yola geri koy
	_flip_t = _flip_t + delta if van.global_transform.basis.y.y < 0.4 else 0.0
	if _flip_t > 2.5:
		_flip_t = 0.0
		van.reset_upright()
	elif ai.stalled > 8.0 and not _player_near(60.0):
		var b := ai.route[ai.idx]
		var a := ai.start_pos if ai.idx == 0 else ai.route[ai.idx - 1]
		var dir := (b - a).normalized()
		van.place(Transform3D(Basis.looking_at(dir, Vector3.UP), b - dir * 25.0 + dir.cross(Vector3.UP) * LANE + Vector3.UP * 0.9))
		van.linear_velocity = dir * 6.0
		ai.stalled = 0.0


## Araç durdu: arka kapısından para çantaları saçılır, aranma 2 yıldıza çıkar.
func _stop() -> void:
	state = "stopped"
	ai.racing = false
	van.controls_enabled = false
	van.siren_on = false
	_bag_t = BAG_LIFE
	var per := _rng.randi_range(8, 12) * 100
	var total := per * BAGS
	var back := van.global_transform.basis.z
	var side := van.global_transform.basis.x
	var rear := van.global_position + back * (float(van.spec.len) * 0.5 + 1.6)
	for k in BAGS:
		var p := rear + side * (k - 1) * 1.4 + back * _rng.randf_range(0.0, 1.2)
		p = Vector3(p.x, maxf(van.global_position.y - 0.6, 0.0), p.z)
		var bag := _make_bag()
		bag.position = p
		add_child(bag)
		bags.append(bag)
		bag_value.append(per)
	game.wanted.add_heat(maxf(WantedSystem.HEAT_FOR_STAR[2] - game.wanted.heat, 0.5), "Para nakil aracını durdurdun!")
	game.stats["nakil_soygun"] = int(game.stats.get("nakil_soygun", 0)) + 1
	game.hud.show_message("Nakil aracı durdu! Para çantalarını topla (%d çanta, toplam %s) ve polisten kaç." % [BAGS, Economy.fmt(total)])
	game.hud.flash_big("PARA ÇANTALARI", COLOR, 1.0)
	Sfx.play("explosion", van.global_position, -6.0, 1.4, 10.0)
	print("[nakil] durdu: %d" % total)


func _make_bag() -> Node3D:
	var root := Node3D.new()
	var holder := Node3D.new()
	holder.position = Vector3(0, 0.35, 0)
	root.add_child(holder)
	if not _bag_parts.is_empty():
		for pt: Dictionary in _bag_parts:
			var mi := MeshInstance3D.new()
			mi.mesh = pt.mesh
			mi.transform = pt.xf
			holder.add_child(mi)
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.6, 0.45, 0.4)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.35, 0.3, 0.2)
		bm.material = m
		mi.mesh = bm
		holder.add_child(mi)
	var glow := OmniLight3D.new()
	glow.light_color = COLOR
	glow.light_energy = 0.8
	glow.omni_range = 2.5
	glow.position = Vector3(0, 0.9, 0)
	root.add_child(glow)
	return root


func _loot(delta: float) -> void:
	_bag_t -= delta
	var me := game.current_target()
	if is_instance_valid(me):
		var r := 3.0 if is_instance_valid(game.player) else 1.8
		for i in bags.size():
			var b := bags[i]
			if not is_instance_valid(b) or not b.visible:
				continue
			var d := Vector2(me.global_position.x - b.global_position.x, me.global_position.z - b.global_position.z).length()
			if d < r and absf(me.global_position.y - b.global_position.y) < 3.0:
				pick(i)
	var left := 0
	for b in bags:
		if is_instance_valid(b) and b.visible:
			left += 1
	if left == 0 or _bag_t <= 0.0:
		if left > 0:
			game.hud.show_message("Para çantaları kayboldu.")
		if is_instance_valid(van):
			van.protected = false
			game.abandoned.append(van)
			van = null
		_clear(false)
		wait_hours = GAP_HOURS


func pick(i: int) -> void:
	var b := bags[i]
	if not is_instance_valid(b) or not b.visible:
		return
	b.visible = false
	var v := bag_value[i]
	game.economy.add(v)
	game.stats["nakil_kazanc"] = int(game.stats.get("nakil_kazanc", 0)) + v
	var left := 0
	for x in bags:
		if is_instance_valid(x) and x.visible:
			left += 1
	game.hud.show_message("Para çantası: +%s%s" % [Economy.fmt(v), ("  (%d çanta kaldı)" % left) if left > 0 else "  Hepsi senin!"])
	Sfx.play("money", Vector3.INF, -2.0)
	print("[nakil] canta +%d (%d kaldi)" % [v, left])


## Varan ya da bırakılan araç oyuncudan uzaklaşınca silinir.
func _cleanup() -> void:
	if _leftover.is_empty():
		return
	var me := game.current_target()
	var keep: Array[Vehicle] = []
	for v in _leftover:
		if not is_instance_valid(v):
			continue
		if v != game.player and (not is_instance_valid(me) or v.global_position.distance_to(me.global_position) > 220.0):
			v.queue_free()
			continue
		if v == game.player:
			continue
		keep.append(v)
	_leftover = keep


func blips() -> Array:
	var out := []
	if state == "driving" and is_instance_valid(van):
		out.append([van.global_position, COLOR, 9.0, true])
	elif state == "stopped":
		for b in bags:
			if is_instance_valid(b) and b.visible:
				out.append([b.global_position, COLOR, 6.0, true])
	return out
