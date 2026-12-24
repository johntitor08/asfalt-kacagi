class_name Seaplanes
extends Node3D
## Deniz uçakları: üç iskele (Liman helipistinin ucu, Mercan iskelesi, Fener Adası), bağlı uçaklar, onarım, ipuçları.
## Lisans helikopterinkiyle aynıdır (Air). Uçuş PlaneRig'de, posta işi AirMail'dedir. İskelelerin yapısı sabittir;
## Helipads gibi şehrin rastgele sayı üretecini kullanmaz.

const COLOR := Color(0.62, 0.78, 1.0)
const PIER_X := City.SEA_X + 47.0         # Liman'daki uçak iskelesinin ucu
## [uçağın yeri (x, z), baktığı yön, ad, renk]
const DOCKS := [
	[Vector3(City.SEA_X + 40.0, 0, Helipads.QUAY_Z + 3.65), Vector3(1, 0, 0), "Liman", Color(0.95, 0.72, 0.1)],
	[Vector3(Lands.PIER.x - 16.0, 0, Lands.PIER.z - 3.4), Vector3(-1, 0, 0), "Mercan", Color(0.9, 0.3, 0.2)],
	[Vector3(1428.5, 0, 1080.0 - 3.4), Vector3(-1, 0, 0), "Fener Adası", Color(0.93, 0.94, 0.95)],
]
const NEAR := 320.0
const FAR := 420.0
const REFILL := 120.0
const REPAIR := 12
const REACH := 22.0            # iskelenin yanı: onarım ve posta işi

var game: Game
var air: Air
var planes: Array = []         # iskele başına Vehicle ya da null
var _cd: Array[float] = []
var _t := 0.0
var _told := false


func _ready() -> void:
	for d in DOCKS:
		planes.append(null)
		_cd.append(0.0)


# ---------------------------------------------------------------- iskeleler (City.generate çağırır)

static func build(c: City) -> void:
	var body := c._body()
	var z := Helipads.QUAY_Z
	var x0 := (Helipads.PADS[0][0] as Vector3).x + Helipads.HALF
	Marina._deck(c, body, Vector3((x0 + PIER_X) * 0.5, 0, z), Vector2(PIER_X - x0, 3.0))
	for x: float in [x0 + 2.0, x0 + 8.0, x0 + 14.0, PIER_X - 0.3]:
		Marina._pile(c, x, z - 1.42, 0.8)
	Marina._pile(c, PIER_X - 0.3, z + 1.42, 0.8)
	Marina._lamp(c, Vector3(PIER_X - 0.6, Marina.DECK_Y, z - 1.1))
	_sign(c, body, Vector3(x0 + 1.4, Marina.DECK_Y, z - 1.25))
	var mx := Lands.PIER.x - 8.0  # Mercan iskelesinin platformundan denize
	Marina._deck(c, body, Vector3(mx - 6.5, 0, Lands.PIER.z), Vector2(13.0, 2.4))
	for x: float in [mx - 6.0, mx - 12.7]:
		Marina._pile(c, x, Lands.PIER.z + 1.1, 0.8)
	_sign(c, body, Vector3(mx - 1.0, Marina.DECK_Y, Lands.PIER.z + 0.95))
	var f := Isles.dock(1)  # Fener Adası iskelesinin ucundan
	Marina._deck(c, body, Vector3(f.x - 7.0 - 5.0, 0, f.z), Vector2(10.0, 2.4))
	for x: float in [f.x - 12.0, f.x - 16.7]:
		Marina._pile(c, x, f.z + 1.1, 0.8)
	_sign(c, body, Vector3(f.x - 5.5, Marina.DECK_Y, f.z + 0.95))


static func _sign(c: City, body: StaticBody3D, p: Vector3) -> void:
	c._box(p + Vector3(0, 1.0, 0), Vector3(0.1, 2.0, 0.1), Color(0.85, 0.86, 0.88), body, 0.0, 260.0)
	c._box(p + Vector3(0, 1.75, 0), Vector3(2.0, 0.62, 0.08), Color(0.12, 0.32, 0.5), null, 0.0, 260.0)
	for s: float in [-1.0, 1.0]:
		Marina._label(c, "DENİZ UÇAĞI", p + Vector3(0, 1.75, s * 0.05), 0.0 if s > 0.0 else PI, 42, Color.WHITE)


# ---------------------------------------------------------------- uçaklar

static func dock_pos(i: int) -> Vector3:
	return DOCKS[i][0]


static func nearest(p: Vector3) -> int:
	var best := 0
	var bd := INF
	for i in DOCKS.size():
		var d := Vector2(p.x - dock_pos(i).x, p.z - dock_pos(i).z).length()
		if d < bd:
			bd = d
			best = i
	return best


func spot_xf(i: int) -> Transform3D:
	return Transform3D(Basis.looking_at(DOCKS[i][1], Vector3.UP), dock_pos(i) + Vector3.UP * PlaneRig.FLOAT)


## Oyuncunun uçurduğu deniz uçağı (yoksa null).
func plane() -> Vehicle:
	var v := air.craft()
	return v if v != null and v.type == "ucak" else null


func spawn(i: int) -> Vehicle:
	var v := Vehicle.new()
	v.configure("ucak")
	v.body_color = DOCKS[i][3]
	v.controls_enabled = false
	v.transform = spot_xf(i)
	game.add_child(v)
	v.reset_physics_interpolation()
	planes[i] = v
	return v


func update(me: Node3D) -> void:
	for i in planes.size():
		var at := spot_xf(i).origin
		var d := Vector2(at.x - me.global_position.x, at.z - me.global_position.z).length()
		if is_instance_valid(planes[i]):
			var v := planes[i] as Vehicle
			if v == game.player or v.is_destroyed or v.global_position.distance_to(at) > 6.0:
				if v != game.player and not game.abandoned.has(v):
					game.abandoned.append(v)
				planes[i] = null
				_cd[i] = REFILL
			elif d > FAR:
				v.queue_free()
				planes[i] = null
		elif d < NEAR and _cd[i] <= 0.0 and (d > 80.0 or game.play_time < 8.0) and air._clear(at):
			spawn(i)


func _physics_process(delta: float) -> void:
	for i in _cd.size():
		_cd[i] = maxf(_cd[i] - delta, 0.0)


## Air her adımda, oyuncu uçaktayken çağırır: onarım ve ipuçları.
func tick(v: Vehicle) -> void:
	var r := v.air as PlaneRig
	var i := nearest(v.global_position)
	var docked := r.landed and not r.aloft and v.linear_velocity.length() < 4.0 and \
		Vector2(v.global_position.x - dock_pos(i).x, v.global_position.z - dock_pos(i).z).length() < REACH
	if docked and v.health < 99.0 and game.wanted.stars == 0:
		var cost := maxi(roundi((100.0 - v.health) * REPAIR), 10)
		air.prompt = "E: Uçağı onar (%s)" % Economy.fmt(cost)
		if Input.is_action_just_pressed("talk") and game.poyraz.pay(cost):
			v.repair_and_paint(v.body_color)
			Sfx.play("checkpoint", Vector3.INF, -6.0, 0.9)
		return
	if r.aloft:
		if r.lift < 0.6 and r.agl > 3.0:
			air.prompt = "TUTUNAMIYORSUN: W ile hızlan"
		elif not _told and r.agl > 15.0:
			_told = true
			game.hud.show_message("İnmek için denizin üstünde S ile gazı kes, Shift ile alçal. Uçak suya değmeden burnunu toplar.")
	elif not r.over_water and r.agl < 0.6:
		air.prompt = "Uçak yalnızca sudan kalkar: W ile denize sürün"
	elif v.forward_speed > PlaneRig.TAKEOFF and r.power > 0.6:
		air.prompt = "ŞİMDİ: Boşluk ile havalan"
	elif not _told:
		air.prompt = "W: gaz ver, %d km/sa'te Boşluk ile havalan" % roundi(PlaneRig.TAKEOFF * 3.6)


func reset() -> void:
	for i in planes.size():
		if is_instance_valid(planes[i]) and planes[i] != game.player:
			(planes[i] as Vehicle).queue_free()
		planes[i] = null
		_cd[i] = 0.0


func blips() -> Array:
	var out := []
	var v := plane()
	for i in DOCKS.size():
		out.append([dock_pos(i), COLOR, 5.5, v != null and not air.mail.active and i == nearest(v.global_position)])
	return out
