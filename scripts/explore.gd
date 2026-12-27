class_name Explore
extends Node3D
## Keşif: adalar, yeni şehirler ve simge yerler ilk gidişte küçük bir ödül verir. Sekiz kadim eser de adalara ve
## şehirlere saklıdır: yürüyerek üstüne gidince alınır, hepsi bulununca büyük ödül.

const COLOR := Color(1.0, 0.86, 0.4)
const PAY := 250
const RELIC_PAY := 750
const ALL_PAY := 10000
const GRAB := 2.0
const RELICS := ["Martı heykelciği", "Yanardağ camından hançer", "Fenerci mührü", "Sunak kâsesi", "Mercan kolye", "Çam tanrısı maskesi", "Poyraz pusulası", "Saatçinin anahtarı"]

var game: Game
var poyraz: Poyraz
var enabled := true           # false (testler): yerler ve eserler kendiliğinden sayılmaz
var places: Array = []        # [konum, ad, yarıçap]
var found: Array = []         # bulunan yerlerin adları
var relics: Array = []        # bulunan eser dizinleri
var spots: Array[Vector3] = []
var _nodes: Array[Node3D] = []
var _t := 0.0
var _spin := 0.0


func _ready() -> void:
	enabled = not game.test_mode
	var b := City.BLOCK
	places = [[Vector3(City.SEA_X + 30.0, 0, Marina.Z), "Marina", 45.0], [Marina.ISLAND, "Martı Adası", 48.0]]
	for i: Array in Isles.LIST:
		places.append([i[0], i[4], float(i[1]) + 12.0])
	places.append_array([[Vector3(32.5 * b, 0, 7.5 * b), "Mercan Meydanı", 42.0], [Lands.WHEEL, "Dönme Dolap", 36.0], [Lands.PIER, "Mercan İskelesi", 34.0],
		[Vector3(42.0 * b, 0, 6.0 * b), "Poyraz Geçidi", 60.0], [Lands.SPA, "Kaplıca", 40.0], [Vector3(48.0 * b, 0, 7.0 * b), "Karçam Çarşısı", 45.0]])
	for lm: Array in game.city.landmarks:
		places.append([lm[0], lm[1], 45.0])
	places.append([DiveSite.DECK, "Derin Mavi", 40.0])
	places.append([SkiSite.LODGE + Vector3(-30, 0, 0), "Kayak Merkezi", 60.0])
	for k in CaveSite.LIST.size():
		places.append([CaveSite.mouth(k), CaveSite.LIST[k].ad, 14.0])
	places.append([Storm.STATION, "Fırtına İstasyonu", 22.0])
	places.append([PrisonSite.CENTER, PrisonSite.NAME, 50.0])
	places.append([FootballSite.CENTER, FootballSite.NAME, 32.0])
	places.append([LunaparkSite.CENTER, LunaparkSite.NAME, 30.0])
	spots = _spots()
	for k in spots.size():
		_nodes.append(_relic(spots[k]))


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, Lands.ground_y(x, z), z)


func _spots() -> Array[Vector3]:
	var b := City.BLOCK
	var v: Vector3 = Isles.LIST[0][0]
	var f: Vector3 = Isles.LIST[1][0]
	var r: Vector3 = Isles.LIST[2][0]
	var clock := Vector3.ZERO
	for lm: Array in game.city.landmarks:
		if lm[1] == "Saat Kulesi":
			clock = lm[0]
	return [_ground(Marina.ISLAND.x + 12.0, Marina.ISLAND.z + 22.0), _ground(v.x - float(Isles.LIST[0][1]) * 0.33, v.z), _ground(f.x + 13.0, f.z - 3.0),
		Vector3(r.x, Isles.isle_y(2, r.x, r.z) + 1.56, r.z), Vector3(Lands.PIER.x - 7.0, Marina.DECK_Y, Lands.PIER.z - 4.6),
		Vector3(46.5 * b, City.CURB_H, 7.5 * b), _ground(43.5 * b, 6.0 * b - 62.0), Vector3(clock.x, City.CURB_H, clock.z - 7.0)]


func _relic(p: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = p + Vector3.UP * 0.75
	add_child(n)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.78, 0.28)
	gold.metallic = 0.6
	gold.roughness = 0.3
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.65, 0.2)
	gold.emission_energy_multiplier = 0.5
	# küçük amfora: karın, omuz, boyun, ağız, kulplar
	for part: Array in [[0.2, 0.1, 0.26, -0.13], [0.13, 0.2, 0.16, 0.08], [0.07, 0.11, 0.12, 0.2], [0.11, 0.07, 0.05, 0.28]]:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = part[0]
		cm.bottom_radius = part[1]
		cm.height = part[2]
		cm.radial_segments = 14
		cm.material = gold
		mi.mesh = cm
		mi.position.y = part[3]
		n.add_child(mi)
	for s: float in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.06
		tm.outer_radius = 0.085
		tm.rings = 14
		tm.ring_segments = 6
		tm.material = gold
		mi.mesh = tm
		mi.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(s * 0.16, 0.17, 0))
		n.add_child(mi)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.75, 0.35)
	l.omni_range = 4.0
	l.light_energy = 1.2
	l.distance_fade_enabled = true
	l.distance_fade_begin = 40.0
	l.distance_fade_length = 12.0
	n.add_child(l)
	return n


func _process(delta: float) -> void:
	_spin += delta
	for k in _nodes.size():
		if _nodes[k].visible:
			_nodes[k].rotation.y = _spin * 1.4 + k
			_nodes[k].position.y = spots[k].y + 0.75 + sin(_spin * 2.0 + k) * 0.08


func _physics_process(delta: float) -> void:
	if game.game_state != "play" or not enabled:
		return
	var me := game.current_target()
	if not is_instance_valid(me):
		return
	var p := me.global_position
	if me is OnFoot:
		for k in spots.size():
			if not relics.has(k) and p.distance_to(spots[k]) < GRAB:
				_take(k)
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.4
	for pl: Array in places:
		var at: Vector3 = pl[0]
		if not found.has(pl[1]) and Vector2(p.x - at.x, p.z - at.z).length() < float(pl[2]):
			_t = 3.5  # iki haber üst üste binmesin
			found.append(pl[1])
			game.economy.add(PAY)
			Sfx.play("checkpoint", Vector3.INF, -4.0, 0.8)
			game.hud.show_message("Yeni yer keşfedildi: %s  (%d/%d)   +%s" % [pl[1], found.size(), places.size(), Economy.fmt(PAY)])
			print("[kesif] %s" % pl[1])
			return


func _take(k: int) -> void:
	relics.append(k)
	_nodes[k].visible = false
	game.economy.add(RELIC_PAY)
	Sfx.play("mission_pass", Vector3.INF, -4.0)
	if relics.size() == spots.size():
		game.economy.add(ALL_PAY)
		game.hud.flash_big("KOLEKSİYON TAMAMLANDI", COLOR, 4.0)
		game.hud.show_message("Sekiz kadim eserin hepsi sende: +%s" % Economy.fmt(ALL_PAY))
	else:
		game.hud.show_message("Kadim eser: %s  (%d/%d)   +%s" % [RELICS[k], relics.size(), spots.size(), Economy.fmt(RELIC_PAY)])
	print("[kesif] eser %d" % k)


## Yakındaki eserler küçük haritada görünür.
func blips() -> Array:
	var out := []
	var me := game.current_target()
	if not is_instance_valid(me):
		return out
	for k in spots.size():
		if not relics.has(k) and spots[k].distance_to(me.global_position) < 110.0:
			out.append([spots[k], COLOR, 6.0, false])
	return out


func set_state(yer: Array, eser: Array) -> void:
	found = yer.duplicate()
	relics.clear()
	for k: Variant in eser:
		if int(k) >= 0 and int(k) < spots.size() and not relics.has(int(k)):
			relics.append(int(k))
	for k in _nodes.size():
		_nodes[k].visible = not relics.has(k)


func reset() -> void:
	set_state([], [])
