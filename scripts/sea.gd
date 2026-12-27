class_name Sea
extends Node3D
## Deniz: Marina'daki tekneler, balık hali ve tekne onarımı, yüzen kasalar, adadaki gömü, denizin sınırları,
## suya düşen araçlar. Alt sistemler: SeaRace (deniz turu), SeaFishing (balık tutma), SeaRescue (yardım
## çağrıları), SeaPatrol (aranırken gelen sahil polisi), Dive (Derin Mavi'de dalış). Sabit yapılar Marina'dadır, tekne fiziği BoatRig'de.

const COLOR := Color(0.3, 0.8, 1.0)
const CRATE_COLOR := Color(0.95, 0.72, 0.3)
const PLACES := [[Vector3(City.SEA_X + 30.0, 0, Marina.Z), "Marina"], [Marina.ISLAND, "Martı Adası"],
	[Isles.LIST[0][0], Isles.LIST[0][4]], [Isles.LIST[1][0], Isles.LIST[1][4]], [Isles.LIST[2][0], Isles.LIST[2][4]]]
## Teknelerin dolaşabildiği alan (rıhtımdan Poyraz kıyısına).
const EAST := City.COAST_X
const NORTH := -380.0
const SOUTH := 1480.0
## [tür, X ve Z'ye (iskele ekseni) göre yer, baktığı yön, renk]. İlk dördü Marina'da, sonrakiler adalarda ve Mercan'da.
const MOORINGS := [
	["motorboat", Vector3(19.2, 0, -7.6), Vector3(0, 0, -1), Color(0.85, 0.12, 0.1)],
	["motorboat", Vector3(33.2, 0, 7.6), Vector3(0, 0, 1), Color(0.95, 0.6, 0.08)],
	["fisher", Vector3(47.7, 0, -8.6), Vector3(0, 0, -1), Color(0.1, 0.4, 0.7)],
	["motorboat", Vector3(33.2, 0, -7.6), Vector3(0, 0, -1), Color(0.1, 0.55, 0.5)],
	["motorboat", Vector3(355.0, 0, 386.2), Vector3(-1, 0, 0), Color(0.25, 0.6, 0.2)],
	["motorboat", Vector3(Lands.PIER.x - 4.0 - City.SEA_X, 0, 420.0 - 7.6 - Marina.Z), Vector3(-1, 0, 0), Color(0.95, 0.95, 0.95)],
	["fisher", Vector3(Lands.PIER.x - 4.0 - City.SEA_X, 0, 420.0 + 8.2 - Marina.Z), Vector3(-1, 0, 0), Color(0.75, 0.2, 0.15)],
	["motorboat", Vector3(1800.0 - 62.0 - 10.0 - City.SEA_X, 0, 110.0 + 3.2 - Marina.Z), Vector3(-1, 0, 0), Color(0.15, 0.15, 0.17)],
	["motorboat", Vector3(1480.0 - 32.0 - 10.0 - City.SEA_X, 0, 1080.0 + 3.2 - Marina.Z), Vector3(-1, 0, 0), Color(0.15, 0.4, 0.75)],
	["motorboat", Vector3(1830.0 - 52.0 - 10.0 - City.SEA_X, 0, 1010.0 + 3.2 - Marina.Z), Vector3(-1, 0, 0), Color(0.5, 0.25, 0.6)],
	["motorboat", PrisonSite.BERTHS[0], Vector3(-1, 0, 0), Color(0.2, 0.3, 0.5)],
	["motorboat", PrisonSite.BERTHS[1], Vector3(1, 0, 0), Color(0.45, 0.4, 0.3)],
	["motorboat", Vector3(DiveSite.BOAT.x - City.SEA_X, 0, DiveSite.BOAT.z - Marina.Z), Vector3(-1, 0, 0), Color(0.95, 0.78, 0.12)],
]
const NEAR := 300.0
const FAR := 380.0
const REFILL := 150.0
const SELL_FOOT := 3.4
const SELL_BOAT := 11.0
const REPAIR := 7              # onarım: eksik can puanı başına
const CRATES := 7
const CRATE_REFILL := 150.0
const CONTRABAND := 0.22       # kasanın mühürlü (kaçak) çıkma olasılığı
const CHEST_PAY := 6000

var game: Game
var city: City
var enabled := true            # false (testler): kendiliğinden tekne, kasa ve çağrı gelmez
var race: SeaRace
var fishing: SeaFishing
var rescue: SeaRescue
var patrol: SeaPatrol
var dive: Dive
var boats: Array = []          # bağlama yeri başına Vehicle ya da null
var crates: Array = []         # {node, sealed, phase}
var prompt := ""
var chest_state := 0           # 0: bilinmiyor, 1: şişedeki harita bulundu, 2: açıldı
var market: WorldMarker
var _cd: Array[float] = []
var _t := 0.0
var _hint_cd := 0.0
var _limit_cd := 0.0
var _sell_cd := 0.0
var _crate_cd := 0.0
var _told := false
var _chest: Node3D
var _lid: Node3D
var _time := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for m in MOORINGS:
		boats.append(null)
		_cd.append(0.0)
	market = WorldMarker.new()
	market.color = SeaFishing.COLOR
	market.height = 7.0
	market.radius = 0.7
	market.label_size = 0.014
	market.label = "BALIK HALİ"
	market.position = Marina.HEAD + Vector3(0.6, 0.0, 0.0)
	add_child(market)
	_make_chest()
	race = SeaRace.new()
	fishing = SeaFishing.new()
	rescue = SeaRescue.new()
	patrol = SeaPatrol.new()
	dive = Dive.new()
	dive.enabled = enabled
	for s: Node in [race, fishing, rescue, patrol, dive]:
		s.set("game", game)
		s.set("sea", self)
		add_child(s)


# ---------------------------------------------------------------- ortak

## Oyuncunun sürdüğü tekne (yoksa null).
func boat() -> Vehicle:
	var c := game.player
	return c if is_instance_valid(c) and c.boat != null and not c.is_destroyed else null


static func at_sea(n: Node3D) -> bool:
	return is_instance_valid(n) and n.global_position.x > City.SEA_X + 2.0 and n.global_position.x < City.COAST_X and n.global_position.y < 0.9 and (n is Vehicle or n.global_position.y < -0.3)


## HUD'un göstereceği sürmekte olan deniz işi (yoksa null).
func job() -> Variant:
	for s: Variant in [race, rescue, fishing]:
		if s.active:
			return s
	return null


## Rotanın gösterileceği yer (yoksa INF).
func target() -> Vector3:
	if race.active:
		return race.gate_pos()
	if rescue.active:
		return rescue.target_pos()
	return Vector3.INF


## Yeni bir deniz işine başlanamıyorsa nedeni.
func busy() -> String:
	if game.missions.active or game.race.active or game.vigilante.active or game.bounty.active or game.snatch.active or game.smuggling.active or game.taxi.carrying or game.story.active or (game.fire and game.fire.active) or (game.heist and game.heist.active) or (game.derby and game.derby.active) or (game.haul and game.haul.active) or (game.prison and game.prison.active) or (game.football and game.football.active) or (game.lunapark and game.lunapark.active) or (game.poyraz and game.poyraz.storm.active) or (game.metro and game.metro.busy()) or job() != null or game.air.job() != null:
		return "Önce elindeki işi bitir."
	if game.wanted.stars > 0:
		return "Polis peşindeyken olmaz."
	return ""


static func inside(p: Vector3, margin := 0.0) -> bool:
	return p.x > City.SEA_X + margin and p.x < EAST - margin and p.z > NORTH + margin and p.z < SOUTH - margin


## p çevresinde (r metre) tekneye yetecek açık su var mı?
func open_water(p: Vector3, r := 7.0) -> bool:
	if not inside(p, r):
		return false
	for a: float in [0.0, 1.57, 3.14, 4.71]:
		if Isles.height(p.x + cos(a) * r, p.z + sin(a) * r) > -1.2:
			return false
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = r
	q.shape = sh
	q.transform.origin = Vector3(p.x, maxf(r - 2.5, 0.5), p.z)  # tabana (-3) değmesin
	q.collision_mask = 1 | 2
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## near noktasına min_d ile max_d arası uzaklıkta açık su (bulunamazsa INF).
func random_point(near: Vector3, min_d: float, max_d: float, r := 8.0) -> Vector3:
	for k in 40:
		var a := _rng.randf() * TAU
		var p := Vector3(near.x, 0, near.z) + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(min_d, max_d)
		if p.x > City.SEA_X + 30.0 and open_water(p, r):
			return p
	return Vector3.INF


# ---------------------------------------------------------------- Marina'daki tekneler

func spot_xf(i: int) -> Transform3D:
	var o: Vector3 = MOORINGS[i][1]
	return Transform3D(Basis.looking_at(MOORINGS[i][2], Vector3.UP), Vector3(City.SEA_X + o.x, BoatRig.FLOAT, Marina.Z + o.z))


func spawn(i: int) -> Vehicle:
	var v := Vehicle.new()
	v.configure(MOORINGS[i][0])
	v.body_color = MOORINGS[i][3]
	v.controls_enabled = false
	v.transform = spot_xf(i)
	game.add_child(v)
	v.reset_physics_interpolation()
	boats[i] = v
	return v


func _update_boats(me: Node3D) -> void:
	for i in boats.size():
		var at := spot_xf(i).origin
		var d := at.distance_to(me.global_position)
		if is_instance_valid(boats[i]):
			var v := boats[i] as Vehicle
			if v == game.player or v.is_destroyed or v.global_position.distance_to(at) > 9.0:
				if v != game.player and not game.abandoned.has(v):
					game.abandoned.append(v)
				boats[i] = null
				_cd[i] = REFILL
			elif d > FAR:
				v.queue_free()
				boats[i] = null
		elif d < NEAR and _cd[i] <= 0.0 and (d > 60.0 or game.play_time < 8.0 or not _told) and _clear(at):
			spawn(i)


func _clear(p: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("vehicles"):
		if (n as Vehicle).global_position.distance_to(p) < 6.0:
			return false
	return true


## Tekneden inilecek yer: yakındaki iskele, rıhtım, ada kıyısı; yoksa teknenin yanındaki su.
func exit_point(v: Vehicle) -> Vector3:
	var space := get_world_3d().direct_space_state
	var hw := float(v.spec.wid) * 0.5
	var hl := v.len_half()
	var best := Vector3.INF
	var bd := INF
	for side: float in [-1.0, 1.0]:
		for out: float in [0.6, 1.2, 1.9, 2.7]:
			for z: float in [0.0, -0.35, 0.35, -0.7, 0.7]:
				best = _try_land(space, v, Vector3(side * (hw + out), 0, z * hl), best, bd)
				bd = best.distance_to(v.global_position) if best != Vector3.INF else INF
	for e: float in [-1.0, 1.0]:
		for out: float in [0.6, 1.4, 2.3]:
			best = _try_land(space, v, Vector3(0, 0, e * (hl + out)), best, bd)
			bd = best.distance_to(v.global_position) if best != Vector3.INF else INF
	if best != Vector3.INF:
		return best
	var w: Vector3 = v.global_transform * Vector3(-(hw + 0.8), 0, 0)
	return Vector3(w.x, -0.9, w.z)


func _try_land(space: PhysicsDirectSpaceState3D, v: Vehicle, local: Vector3, best: Vector3, bd: float) -> Vector3:
	var p: Vector3 = v.global_transform * local
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 3.2, p.z), Vector3(p.x, -0.3, p.z), 1))
	if hit.is_empty():
		return best
	var at: Vector3 = hit.position
	if (hit.normal as Vector3).y < 0.75 or at.y > 1.9 or at.distance_to(v.global_position) >= bd:
		return best
	return at + Vector3.UP * 0.05


# ---------------------------------------------------------------- döngü

func _physics_process(delta: float) -> void:
	_time += delta
	prompt = ""
	for i in _cd.size():
		_cd[i] = maxf(_cd[i] - delta, 0.0)
	_hint_cd -= delta
	_limit_cd -= delta
	_sell_cd -= delta
	_crate_cd -= delta
	_float_crates(delta)
	var me := game.current_target()
	if not is_instance_valid(me):
		return
	_t -= delta
	if _t <= 0.0:
		_t = 0.5
		if enabled:
			_update_boats(me)
			_fill_crates(me)
		_drown()
	if game.game_state != "play":
		return
	_limits(me)
	_take_crates(me)
	_market(me)
	_chest_use(me)
	if enabled and not _told and not game.in_car() and me.global_position.distance_to(Vector3(Marina.X0, 0, Marina.Z)) < 7.0:
		_told = true
		game.hud.show_message("Marina: teknelere F ile bin. Denizde balık tutabilir, deniz turu yapabilir, yardım çağrılarına gidebilirsin.")


## Denizin ucuna gelen tekneyi (ve yüzeni) akıntı geri iter.
func _limits(me: Node3D) -> void:
	var p := me.global_position
	if p.x < City.SEA_X + 5.0 or p.x > City.COAST_X:
		return
	var push := Vector3(minf(EAST - p.x, 0.0), 0, maxf(NORTH - p.z, 0.0) + minf(SOUTH - p.z, 0.0))
	if push == Vector3.ZERO:
		return
	if me is Vehicle:
		var v := me as Vehicle
		if v.boat:
			v.apply_central_force((push.limit_length(14.0) * 1.6 - v.linear_velocity * 0.25) * v.mass)
	elif me is OnFoot:
		(me as OnFoot).velocity += push.limit_length(6.0) * 0.1
	if _limit_cd <= 0.0:
		_limit_cd = 5.0
		game.hud.show_message("Açık denize çıkıyorsun: akıntı seni geri itiyor.")


## Suya düşen araba batar; içindeki oyuncu dışarı çıkıp yüzer. Suya düşen memurlar olaydan çekilir.
func _drown() -> void:
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v.boat != null or v.remote or v.is_destroyed or not BoatRig.is_water(v.global_position) or v.global_position.y > -0.7:
			continue
		var mine := v == game.player
		if mine:
			game._exit_car(true)
			game.walker.global_position = Vector3(v.global_position.x, -0.9, v.global_position.z)
			game.walker.reset_physics_interpolation()
			game.hud.show_message("Araç suya gömüldü! İskeleye ya da kıyıya yüz.")
		BoatRig.splash(game, Vector3(v.global_position.x, 0.1, v.global_position.z), 2.4)
		v.sink()
		var id := v.get_instance_id()
		get_tree().create_timer(12.0).timeout.connect(func() -> void:
			var o := instance_from_id(id) as Vehicle
			if o != null and o != game.player:
				o.queue_free())
		print("[deniz] arac batti: %s%s" % [v.type, " (oyuncu)" if mine else ""])
	for o in game.wanted.officers:
		if is_instance_valid(o) and BoatRig.is_water(o.global_position) and o.global_position.y < -1.2:
			o.queue_free()


# ---------------------------------------------------------------- balık hali ve onarım

func _market(me: Node3D) -> void:
	var d := Vector2(me.global_position.x - market.global_position.x, me.global_position.z - market.global_position.z).length()
	var v := boat()
	if v == null and (game.in_car() or d > SELL_FOOT or me.global_position.y < 0.0):
		return
	if v != null and (d > SELL_BOAT or v.linear_velocity.length() > 3.0):
		return
	if fishing.hold.size() > 0 and _sell_cd <= 0.0:
		_sell_cd = 1.5
		fishing.sell()
		return
	if v != null and v.health < 99.5 and not fishing.active:
		var cost := maxi(roundi((100.0 - v.health) * REPAIR), 10)
		prompt = "E: Tekneyi onar (%s)" % Economy.fmt(cost)
		if Input.is_action_just_pressed("talk"):
			if game.economy.money < cost:
				game.hud.show_message("Onarım için paran yetmiyor: %s gerek." % Economy.fmt(cost))
				return
			game.economy.add(-cost)
			v.repair_and_paint(v.body_color)
			Sfx.play("checkpoint", Vector3.INF, -6.0, 0.9)
			game.hud.show_message("Tekne onarıldı: -%s" % Economy.fmt(cost))
	elif fishing.hold.is_empty() and _hint_cd <= 0.0 and v == null:
		_hint_cd = 14.0
		game.hud.show_message("Balık hali: tuttuğun balıkları buraya getir, parası peşin.")


# ---------------------------------------------------------------- yüzen kasalar

func add_crate(p: Vector3, sealed: bool) -> void:
	var n := Node3D.new()
	var col := Color(0.16, 0.16, 0.18) if sealed else Color(0.58, 0.42, 0.24)
	var trim := Color(0.8, 0.1, 0.08) if sealed else Color(0.4, 0.28, 0.16)
	for part: Array in [[Vector3(1.3, 0.8, 1.0), Vector3.ZERO, col], [Vector3(1.36, 0.12, 1.06), Vector3(0, 0.3, 0), trim], [Vector3(1.36, 0.12, 1.06), Vector3(0, -0.25, 0), trim],
			[Vector3(0.14, 0.84, 1.07), Vector3(-0.4, 0, 0), trim], [Vector3(0.14, 0.84, 1.07), Vector3(0.4, 0, 0), trim]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = part[2]
		m.roughness = 0.85
		bm.material = m
		mi.mesh = bm
		mi.position = part[1]
		n.add_child(mi)
	n.position = p
	n.rotation.y = _rng.randf() * TAU
	add_child(n)
	crates.append({"node": n, "sealed": sealed, "phase": _rng.randf() * TAU})


func _fill_crates(me: Node3D) -> void:
	if _crate_cd > 0.0 or crates.size() >= CRATES or me.global_position.x < City.SEA_X - 200.0 or me.global_position.x > City.COAST_X + 100.0:
		return
	_crate_cd = CRATE_REFILL / CRATES if crates.size() >= 4 else 0.0
	var center := Vector3(clampf(me.global_position.x, City.SEA_X + 320.0, City.COAST_X - 280.0), 0, clampf(me.global_position.z, 0.0, 1150.0))
	var p := random_point(center, 20.0, 420.0, 5.0)
	if p != Vector3.INF and p.distance_to(me.global_position) > 70.0:
		add_crate(p, _rng.randf() < CONTRABAND)


func _float_crates(_delta: float) -> void:
	for c: Dictionary in crates:
		var n: Node3D = c.node
		var a: float = _time * 1.1 + float(c.phase)
		n.position.y = 0.1 + sin(a) * 0.07
		n.rotation.x = sin(a * 0.8) * 0.1
		n.rotation.z = cos(a * 0.9) * 0.1


func _take_crates(me: Node3D) -> void:
	var v := boat()
	var swimmer := me is OnFoot and (me as OnFoot).swimming
	if v == null and not swimmer:
		return
	for c: Dictionary in crates.duplicate():
		var n: Node3D = c.node
		var d := Vector2(n.position.x - me.global_position.x, n.position.z - me.global_position.z).length()
		if d > (4.2 if v else 1.8):
			continue
		crates.erase(c)
		n.queue_free()
		game.stats["deniz_kasa"] = int(game.stats.get("deniz_kasa", 0)) + 1
		if bool(c.sealed):
			var pay := _rng.randi_range(9, 15) * 100
			game.economy.add(pay)
			var need: float = WantedSystem.HEAT_FOR_STAR[2] + 0.1 - game.wanted.heat
			game.wanted.add_heat(maxf(need, 0.5), "Mühürlü kasa kaçak çıktı: sahil polisi peşinde!")
			game.hud.show_message("Mühürlü kaçak kasa: +%s. Sahil polisi bunu gözlüyordu!" % Economy.fmt(pay))
			print("[deniz] muhurlu kasa %d" % pay)
		else:
			var pay := _rng.randi_range(6, 26) * 10
			game.economy.add(pay)
			game.hud.show_message("Yüzen kasa: +%s" % Economy.fmt(pay))
			print("[deniz] kasa %d" % pay)


# ---------------------------------------------------------------- gömü

func _make_chest() -> void:
	_chest = Node3D.new()
	var p := Marina.CHEST
	p.y = Marina.island_y(p.x, p.z) + 0.02
	_chest.position = p
	_chest.rotation.y = 0.5
	add_child(_chest)
	_chest_box(_chest, Vector3(1.1, 0.5, 0.7), Vector3(0, 0.22, 0), Color(0.42, 0.26, 0.13))
	for x: float in [-0.42, 0.0, 0.42]:
		_chest_box(_chest, Vector3(0.08, 0.52, 0.72), Vector3(x, 0.22, 0), Color(0.75, 0.6, 0.2))
	_lid = Node3D.new()
	_lid.position = Vector3(0, 0.47, 0.35)
	_chest.add_child(_lid)
	_chest_box(_lid, Vector3(1.12, 0.22, 0.72), Vector3(0, 0.1, -0.35), Color(0.46, 0.29, 0.15))
	_chest_box(_lid, Vector3(0.16, 0.18, 0.05), Vector3(0, 0.02, -0.73), Color(0.8, 0.65, 0.2))
	_chest.visible = false


func _chest_box(parent: Node3D, size: Vector3, p: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	bm.material = m
	mi.mesh = bm
	mi.position = p
	parent.add_child(mi)


func find_map() -> void:
	chest_state = 1
	_show_chest()


func _show_chest() -> void:
	_chest.visible = chest_state > 0
	_lid.rotation.x = 1.9 if chest_state == 2 else 0.0


func _chest_use(me: Node3D) -> void:
	if chest_state != 1 or not (me is OnFoot) or me.global_position.distance_to(_chest.global_position) > 2.6:
		return
	prompt = "E: Gömüyü aç"
	if Input.is_action_just_pressed("talk"):
		open_chest()


func open_chest() -> void:
	chest_state = 2
	create_tween().tween_property(_lid, "rotation:x", 1.9, 0.8).set_trans(Tween.TRANS_BACK)
	game.economy.add(CHEST_PAY)
	game.hud.flash_big("GÖMÜ BULUNDU", CRATE_COLOR, 1.6)
	game.hud.show_message("Martı Adası'nın gömüsü: +%s" % Economy.fmt(CHEST_PAY))
	Sfx.play("mission_pass", Vector3.INF, -3.0)
	game.life.fun(25.0)
	game.saves.autosave()
	print("[deniz] gomu acildi")


# ---------------------------------------------------------------- kayıt, harita

func get_state() -> Dictionary:
	return {"ambar": fishing.hold.duplicate(true), "gomu": chest_state, "tur": race.best, "tanitim": _told, "cins": fishing.seen.duplicate(), "dalis": dive.get_state()}


func set_state(d: Dictionary) -> void:
	fishing.hold = (d.get("ambar", []) as Array).duplicate(true)
	fishing.seen = (d.get("cins", []) as Array).duplicate()
	chest_state = clampi(int(d.get("gomu", 0)), 0, 2)
	race.best = float(d.get("tur", 0.0))
	_told = bool(d.get("tanitim", false))
	dive.set_state(d.get("dalis", {}))
	_show_chest()


## Yeni oyun ya da kayıt yükleme.
func reset() -> void:
	race.stop("")
	rescue.stop("")
	fishing.cancel("")
	fishing.reset()
	patrol.clear()
	dive.reset()
	for c: Dictionary in crates:
		(c.node as Node3D).queue_free()
	crates.clear()
	for i in boats.size():
		if is_instance_valid(boats[i]) and boats[i] != game.player:
			(boats[i] as Vehicle).queue_free()
		boats[i] = null
		_cd[i] = 0.0


## Yakalanma, hurda, hastane: süren deniz işi biter.
func fail_jobs() -> void:
	race.stop("")
	rescue.stop("")
	fishing.cancel("")


func blips() -> Array:
	var out := []
	var me := game.current_target()
	if not is_instance_valid(me):
		return out
	var p := me.global_position
	var sailing := p.x > City.SEA_X - 12.0 and p.x < City.COAST_X + 12.0
	out.append([market.global_position, SeaFishing.COLOR if not fishing.hold.is_empty() else COLOR, 6.5, not fishing.hold.is_empty() and sailing])
	for v: Variant in boats:
		if is_instance_valid(v) and v != game.player and p.distance_to((v as Vehicle).global_position) < 300.0:
			out.append([(v as Vehicle).global_position, COLOR, 4.5, false])
	if chest_state == 1:
		out.append([_chest.global_position, CRATE_COLOR, 8.0, sailing])
	if sailing:
		for c: Dictionary in crates:
			if p.distance_to((c.node as Node3D).position) < 260.0:
				out.append([(c.node as Node3D).position, CRATE_COLOR, 4.5, false])
		out.append_array(fishing.blips())
		out.append_array(race.blips())
	out.append_array(rescue.blips())
	if sailing:
		out.append_array(dive.blips())
	return out
