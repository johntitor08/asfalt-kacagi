class_name AirMail
extends Node3D
## Posta uçuşu: iskelede deniz uçağındayken E ile başlar. Beş çuval, dört adres: adresin üstünden geçerken E ile çuval
## atılır (yerdeki beyaz halka nereye düşeceğini gösterir), ortaya yakın düşen daha çok kazandırır. Sonunda kalkılan
## iskeleye inmek ek para getirir.

const COLOR := Color(1.0, 0.78, 0.25)
const SACKS := 5
const STOPS := 4
## [yer (x, z), ad]; yüksekliği oyunda ölçülür
const ADDRESSES := [
	[Vector3(Marina.ISLAND.x - 14.0, 0, Marina.ISLAND.z + 10.0), "Martı Adası"],
	[Vector3(1800.0 - 46.0, 0, 110.0 + 12.0), "Kızıltepe"],
	[Vector3(1480.0 - 14.0, 0, 1080.0 - 10.0), "Fener Adası"],
	[Vector3(1830.0 - 30.0, 0, 1010.0 + 16.0), "Harabe Adası"],
	[Vector3(31.0 * City.BLOCK, 0, 3.0 * City.BLOCK - 18.0), "Mercan Helipisti"],
	[Vector3(48.5 * City.BLOCK, 0, 4.0 * City.BLOCK - 17.5), "Karçam Helipisti"],
	[Marina.HEAD, "Marina"],
]
## [uzaklık, para çarpanı, yazı]
const RINGS := [[6.0, 1.6, "TAM İSABET"], [14.0, 1.25, "İSABET"], [28.0, 1.0, "ULAŞTI"]]
const BASE := 160
const PER_M := 0.32
const HOME_PAY := 400
const SKIP := 260.0            # kalkılan iskeleye bundan yakın adres seçilmez
const AIR_BRAKE := 0.55        # çuvalın yatay hızının sönmesi
const FALL := 17.0

var game: Game
var air: Air
var active := false
var objective := ""
var time_left := -1.0
var stops: Array = []          # {pos, ad, pay}
var stop_i := 0
var sacks := 0
var earned := 0
var hits := 0
var home := 0
var returning := false
var last_miss := INF
var _falling: Array = []       # {node, vel}
var _cd := 0.0
var _marker: WorldMarker
var _rings: Array[MeshInstance3D] = []
var _aim: MeshInstance3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for k in RINGS.size():
		_rings.append(_ring(float(RINGS[k][0]), 0.5 + k * 0.25, Color(COLOR, 0.8 - k * 0.2)))
	_aim = _ring(3.4, 0.7, Color(1, 1, 1, 0.9))


func _ring(r: float, w: float, col: Color) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = r - w
	tm.outer_radius = r
	tm.rings = 40
	tm.ring_segments = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.disable_fog = true
	m.no_depth_test = true
	m.albedo_color = col
	tm.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.scale.y = 0.05
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.visible = false
	add_child(mi)
	return mi


## Verilen noktada zeminin (ya da suyun) yüksekliği.
func ground(p: Vector3) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 120.0, p.z), Vector3(p.x, -4.0, p.z), 1))
	var y := 0.0 if BoatRig.is_water(p) else City.CURB_H
	return y if hit.is_empty() else maxf(y, (hit.position as Vector3).y)


func target_pos() -> Vector3:
	if returning:
		return Seaplanes.dock_pos(home)
	return stops[stop_i].pos


# ---------------------------------------------------------------- iş

func offer(v: Vehicle) -> void:
	var r := v.air as PlaneRig
	if r.aloft or not r.over_water or v.linear_velocity.length() > 4.0 or air.prompt.begins_with("E:"):
		return
	var i := Seaplanes.nearest(v.global_position)
	if Seaplanes.dock_pos(i).distance_to(Vector3(v.global_position.x, 0, v.global_position.z)) > Seaplanes.REACH or game.sea.busy() != "":
		return
	air.prompt = "E: Posta uçuşunu al (%d çuval)   ·   W: gaz" % SACKS
	if Input.is_action_just_pressed("talk"):
		start(i)


## Kalkılan iskeleden uzak dört adres, birbirine en yakın sırayla.
func start(dock: int) -> void:
	home = dock
	stops.clear()
	var from := Seaplanes.dock_pos(dock)
	var pool: Array = ADDRESSES.filter(func(a: Array) -> bool: return (a[0] as Vector3).distance_to(from) > SKIP)
	while pool.size() > STOPS:
		pool.remove_at(_rng.randi() % pool.size())
	var at := from
	while not pool.is_empty():
		var best: Array = pool[0]
		for a: Array in pool:
			if at.distance_to(a[0]) < at.distance_to(best[0]):
				best = a
		pool.erase(best)
		var p: Vector3 = best[0]
		stops.append({"pos": Vector3(p.x, ground(p), p.z), "ad": best[1], "pay": BASE + roundi(at.distance_to(p) * PER_M / 10.0) * 10})
		at = p
	active = true
	returning = false
	stop_i = 0
	sacks = SACKS
	earned = 0
	hits = 0
	_cd = 0.0
	_place()
	game.hud.flash_big("POSTA UÇUŞU", COLOR, 1.2)
	game.hud.show_message("Adresin üstünden geçerken E ile çuvalı at. Beyaz halka nereye düşeceğini gösterir.")
	Sfx.play("checkpoint", Vector3.INF, -2.0, 1.2)
	print("[posta] basladi: %s" % ", ".join(stops.map(func(s: Dictionary) -> String: return s.ad)))


func _place() -> void:
	if is_instance_valid(_marker):
		_marker.queue_free()
	_marker = WorldMarker.new()
	_marker.color = COLOR
	_marker.height = 80.0
	_marker.radius = 2.0
	_marker.label_size = 0.05
	_marker.label = "İSKELE" if returning else String(stops[stop_i].ad).to_upper()
	_marker.position = target_pos()
	add_child(_marker)
	for r in _rings:
		r.visible = not returning
		r.position = target_pos() + Vector3.UP * 0.6
	_aim.visible = false


## Düşüşün bir adımı: hem gerçek çuval hem nişan halkası bunu kullanır.
static func fall(vel: Vector3, dt: float) -> Vector3:
	var k := exp(-AIR_BRAKE * dt)
	return Vector3(vel.x * k, move_toward(vel.y, -FALL, 11.0 * dt), vel.z * k)


## Şimdi bırakılsa çuvalın y yüksekliğine değeceği yer.
static func predict(p: Vector3, vel: Vector3, y: float) -> Vector3:
	for k in 600:
		if p.y <= y:
			break
		vel = fall(vel, 1.0 / 30.0)
		p += vel / 30.0
	return Vector3(p.x, y, p.z)


func drop_from(v: Vehicle) -> Vector3:
	return v.global_position + Vector3.DOWN * 1.2


func drop(v: Vehicle) -> void:
	if _cd > 0.0 or sacks <= 0:
		return
	_cd = 0.8
	sacks -= 1
	var n := _sack()
	add_child(n)
	n.global_position = drop_from(v)
	_falling.append({"node": n, "vel": v.linear_velocity, "stop": stop_i})
	Sfx.play("ball", n.global_position, 0.0, 0.7, 12.0)


## Bez çuval, sarı şerit ve küçük fren paraşütü.
func _sack() -> Node3D:
	var n := Node3D.new()
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for d: Array in [[0.42, 0.95, 0.0, Color(0.72, 0.6, 0.42), 0.3], [0.44, 0.16, 0.05, Color(0.95, 0.7, 0.1), 0.44], [0.9, 0.35, 1.5, Color(0.95, 0.3, 0.15), 0.2]]:
		var cm := CylinderMesh.new()
		cm.bottom_radius = d[0]
		cm.top_radius = d[4]
		cm.height = d[1]
		cm.radial_segments = 10
		var m := StandardMaterial3D.new()
		m.albedo_color = d[3]
		m.roughness = 0.9
		cm.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.position.y = d[2]
		n.add_child(mi)
	return n


func _physics_process(delta: float) -> void:
	_cd -= delta
	_fall_all(delta)
	if not active:
		return
	var v := air.seaplanes.plane()
	if v == null:
		stop("Posta uçuşu iptal: uçaktan ayrıldın.")
		return
	time_left = -1.0
	var r := v.air as PlaneRig
	if returning:
		objective = "POSTA  ·  %s iskelesine dön ve suya in: +%s" % [Seaplanes.DOCKS[home][2], Economy.fmt(HOME_PAY)]
		var d := Vector2(v.global_position.x - target_pos().x, v.global_position.z - target_pos().z).length()
		if d < 90.0 and not r.aloft and r.over_water:
			_finish(true)
		return
	var s: Dictionary = stops[stop_i]
	objective = "POSTA  ·  %s (%d/%d)  ·  %d çuval" % [s.ad, stop_i + 1, stops.size(), sacks]
	var waiting := _falling.any(func(f: Dictionary) -> bool: return f.stop == stop_i)
	if sacks <= 0 and not waiting:
		_next("Çuvalın kalmadı.")
		return
	var p: Vector3 = s.pos
	var near := Vector2(v.global_position.x - p.x, v.global_position.z - p.z).length() < 420.0
	_aim.visible = r.aloft and near and not waiting
	if r.aloft and near and not waiting and game.game_state == "play":
		var at := predict(drop_from(v), v.linear_velocity, p.y)
		_aim.position = at + Vector3.UP * 0.7
		if air.prompt == "":
			air.prompt = "E: Çuvalı at"
		if Input.is_action_just_pressed("talk"):
			drop(v)


func _fall_all(delta: float) -> void:
	for f: Dictionary in _falling.duplicate():
		var n: Node3D = f.node
		var a := n.global_position
		f.vel = fall(f.vel, delta)
		var b: Vector3 = a + f.vel * delta
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))
		var at := Vector3.INF
		if not hit.is_empty():
			at = hit.position
		elif b.y <= 0.0:
			at = Vector3(b.x, 0.0, b.z)
		if at == Vector3.INF:
			n.global_position = b
			n.rotation.y += delta * 1.5
			continue
		_falling.erase(f)
		n.global_position = at + Vector3.UP * 0.35
		n.get_child(2).queue_free()
		get_tree().create_timer(14.0).timeout.connect(func() -> void:
			if is_instance_valid(n):
				n.queue_free())
		if BoatRig.is_water(at) and at.y < 0.05:
			BoatRig.splash(game, at, 1.0)
		else:
			Sfx.play("ball", at, 2.0, 0.5, 14.0)
		if active and not returning and f.stop == stop_i:
			_landed(at)


func _landed(at: Vector3) -> void:
	var s: Dictionary = stops[stop_i]
	last_miss = Vector2(at.x - s.pos.x, at.z - s.pos.z).length()
	for q: Array in RINGS:
		if last_miss <= float(q[0]):
			var pay := roundi(int(s.pay) * float(q[1]) / 10.0) * 10
			earned += pay
			hits += 1
			game.economy.add(pay)
			game.stats["posta"] = int(game.stats.get("posta", 0)) + 1
			game.stats["hava_kazanc"] = int(game.stats.get("hava_kazanc", 0)) + pay
			game.hud.flash_big("%s: +%s" % [q[2], Economy.fmt(pay)], COLOR, 1.3)
			Sfx.play("checkpoint", Vector3.INF, -4.0, 1.0 + stop_i * 0.08)
			_next("%s: hedefe %d m." % [s.ad, roundi(last_miss)])
			return
	game.hud.show_message("Iska: hedefe %d m. %s" % [roundi(last_miss), "Dönüp yeniden dene." if sacks > 0 else ""])
	Sfx.play("dry", Vector3.INF, -4.0)


func _next(why: String) -> void:
	stop_i += 1
	if stop_i < stops.size() and sacks > 0:
		game.hud.show_message(why)
		_place()
		return
	if hits == 0:
		stop("Posta uçuşu başarısız: hiçbir çuval adresine ulaşmadı.")
		return
	returning = true
	game.hud.show_message(why + " Şimdi iskeleye dön.")
	_place()


func _finish(landed: bool) -> void:
	var full := hits == stops.size()
	if landed:
		game.economy.add(HOME_PAY)
		earned += HOME_PAY
		game.stats["hava_kazanc"] = int(game.stats.get("hava_kazanc", 0)) + HOME_PAY
	game.stats["posta_ucus"] = int(game.stats.get("posta_ucus", 0)) + 1
	var pay := earned
	_clean()
	game.hud.flash_big("POSTA TAMAM: %s" % Economy.fmt(pay), COLOR, 1.8)
	game.hud.show_message("%d/%d adres%s. Bu uçuştan kazancın %s." % [hits, stops.size(), ", eksiksiz" if full else "", Economy.fmt(pay)])
	Sfx.play("mission_pass", Vector3.INF, -4.0)
	game.life.fun(16.0)
	game.saves.autosave()
	print("[posta] bitti: %d/%d, %d" % [hits, stops.size(), pay])


func cancel(why: String) -> void:
	stop(why)


func stop(why: String) -> void:
	if not active:
		return
	_clean()
	if why != "":
		game.hud.show_message(why)


func _clean() -> void:
	active = false
	returning = false
	objective = ""
	if is_instance_valid(_marker):
		_marker.queue_free()
	_marker = null
	for r in _rings:
		r.visible = false
	_aim.visible = false


func blips() -> Array:
	return [[target_pos(), COLOR, 9.0, true]] if active else []
