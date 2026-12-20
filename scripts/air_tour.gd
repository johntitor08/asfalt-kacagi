class_name AirTour
extends Node3D
## Hava turu: Liman pistinde helikopterdeyken E ile başlar; havadaki halkalardan sırayla geçilip piste dönülür.
## Süreye göre altın, gümüş ya da bronz ödül. En iyi süre kaydedilir.

const COLOR := Color(0.55, 0.8, 1.0)
const B := City.BLOCK
## Dalgakıranın üstünden limana, bir caddenin üstünden şehrin batısına ve kuzey mahallelerinden geri.
const ROUTE := [
	Vector3(City.SEA_X + 95.0, 46.0, -45.0), Vector3(City.SEA_X + 190.0, 26.0, 70.0), Vector3(City.SEA_X + 80.0, 26.0, 290.0),
	Vector3(14.5 * B, 46.0, 6.0 * B), Vector3(11.0 * B, 44.0, 6.0 * B), Vector3(8.5 * B, 34.0, 6.0 * B), Vector3(6.0 * B, 40.0, 6.0 * B),
	Vector3(3.5 * B, 46.0, 4.5 * B), Vector3(2.5 * B, 42.0, 2.5 * B), Vector3(5.0 * B, 44.0, 0.5 * B), Vector3(9.0 * B, 52.0, 0.6 * B),
	Vector3(13.0 * B, 40.0, 0.5 * B), Vector3(City.SEA_X + 19.0, 20.0, Helipads.QUAY_Z)]
const REACH := 10.5
const RADIUS := 9.0
const MEDALS := [["ALTIN", 80.0, 2000, Color(1.0, 0.84, 0.25)], ["GÜMÜŞ", 100.0, 1100, Color(0.82, 0.88, 0.95)], ["BRONZ", 130.0, 600, Color(0.88, 0.56, 0.3)]]
const LIMIT := 220.0

var game: Game
var air: Air
var active := false
var objective := ""
var time_left := -1.0
var best := 0.0
var gate := 0
var clock := 0.0
var last_medal := ""
var _rings: Array[MeshInstance3D] = []   # sıradaki ve ondan sonraki
var _t := 0.0


func _ready() -> void:
	for k in 2:
		var tm := TorusMesh.new()
		tm.inner_radius = RADIUS - 0.9
		tm.outer_radius = RADIUS
		tm.rings = 40
		tm.ring_segments = 8
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.disable_fog = true
		m.albedo_color = Color(COLOR, 0.85 if k == 0 else 0.25)
		tm.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = tm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mi.visible = false
		add_child(mi)
		_rings.append(mi)


static func gate_at(i: int) -> Vector3:
	return ROUTE[clampi(i, 0, ROUTE.size() - 1)]


static func gate_dir(i: int) -> Vector3:
	var d := gate_at(i + 1) - (gate_at(i - 1) if i > 0 else gate_at(ROUTE.size() - 1))
	d.y = 0.0
	return d.normalized()


func gate_pos() -> Vector3:
	return gate_at(gate)


func start() -> void:
	active = true
	gate = 0
	clock = 0.0
	last_medal = ""
	_place()
	game.hud.flash_big("KALKIŞ!", COLOR, 0.9)
	Sfx.play("checkpoint", Vector3.INF, -2.0, 1.3)
	print("[hava] tur basladi")


func _place() -> void:
	for k in 2:
		var i := gate + k
		_rings[k].visible = i < ROUTE.size()
		if i < ROUTE.size():
			_rings[k].global_transform = Transform3D(Basis.looking_at(gate_dir(i), Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5), gate_at(i))


func _process(delta: float) -> void:
	if active:
		_t += delta
		_rings[0].scale = Vector3.ONE * (1.0 + sin(_t * 4.0) * 0.03)


func _physics_process(delta: float) -> void:
	var v := air.heli()
	if not active:
		_offer(v)
		return
	if v == null:
		stop("Hava turu iptal: helikopterden ayrıldın.")
		return
	clock += delta
	time_left = LIMIT - clock if clock > LIMIT - 30.0 else -1.0
	if clock > LIMIT:
		stop("Hava turu iptal: süre doldu.")
		return
	var medal := medal_for(clock)
	objective = "HAVA TURU  ·  Halka %d/%d  ·  %s" % [gate + 1, ROUTE.size(), SeaRace.fmt(clock)]
	if not medal.is_empty():
		objective += "  ·  %s: %s" % [medal[0], SeaRace.fmt(medal[1])]
	if v.global_position.distance_to(gate_pos()) < REACH:
		gate += 1
		Sfx.play("checkpoint", Vector3.INF, -5.0, 1.0 + gate * 0.025)
		if gate >= ROUTE.size():
			_finish()
		else:
			_place()


## Bu sürenin yeteceği madalya (yoksa boş).
static func medal_for(t: float) -> Array:
	for m: Array in MEDALS:
		if t <= m[1]:
			return m
	return []


func _offer(v: Vehicle) -> void:
	if v == null or game.game_state != "play" or not v.air.landed or v.air.rotor < 0.75 or air.prompt.begins_with("E:"):
		return
	if (Helipads.PADS[0][0] as Vector3).distance_to(v.global_position) > 9.0 or game.sea.busy() != "":
		return
	air.prompt = "E: Hava turunu başlat%s" % (" (en iyi %s)" % SeaRace.fmt(best) if best > 0.0 else "")
	if Input.is_action_just_pressed("talk"):
		start()


func _finish() -> void:
	var t := clock
	var record := best <= 0.0 or t < best
	if record:
		best = t
	var medal := medal_for(t)
	_clean()
	game.stats["hava_tur"] = int(game.stats.get("hava_tur", 0)) + 1
	var rec := "  ·  Yeni rekor!" if record else "  ·  En iyi: %s" % SeaRace.fmt(best)
	if medal.is_empty():
		last_medal = "yok"
		game.hud.flash_big("TUR BİTTİ", COLOR, 1.6)
		game.hud.show_message("Hava turu: %s. Ödül için %s altında bitir.%s" % [SeaRace.fmt(t), SeaRace.fmt(MEDALS[2][1]), rec])
	else:
		last_medal = medal[0]
		game.economy.add(medal[2])
		game.stats["hava_kazanc"] = int(game.stats.get("hava_kazanc", 0)) + int(medal[2])
		game.hud.flash_big("%s: +%s" % [medal[0], Economy.fmt(medal[2])], medal[3], 1.8)
		game.hud.show_message("Hava turu: %s%s" % [SeaRace.fmt(t), rec])
	Sfx.play("mission_pass", Vector3.INF, -4.0)
	game.life.fun(16.0)
	game.saves.autosave()
	print("[hava] tur bitti: %.1f sn, %s" % [t, last_medal])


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
	objective = ""
	time_left = -1.0
	for r in _rings:
		r.visible = false


func blips() -> Array:
	return [[gate_pos(), COLOR, 9.0, true]] if active else []
