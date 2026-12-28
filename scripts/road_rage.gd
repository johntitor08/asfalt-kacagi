class_name RoadRage
extends Node
## Öfkeli sürücü: oyuncuyla sertçe çarpışan (ya da yayayken ona çarpan) trafik aracının sürücüsü bazen
## durur, iner ve ateş etmeye başlar. Oyuncu uzaklaşırsa, aranmaya başlarsa ya da süre dolarsa aracına
## biner ve yoluna devam eder. Ona ateş etmek suç sayılmaz (Gangster: "gang"). Vurulursa aracı yolda kalır.

const COLOR := Color(1.0, 0.35, 0.15)
const MIN_IMPACT := 4.0       # çarpışmanın oyuncuda yarattığı hız değişimi (m/s)
const MIN_KNOCK := 4.0        # yayaya çarpan aracın hızı
const ROLL_WAIT := 6.0        # aynı kazadaki art arda temaslar tek zar sayılsın
const COOLDOWN := 60.0
const STOP_TIME := 6.0        # bu sürede duramayan araçtan inmez
const FIGHT_TIME := 35.0
const LEAVE_DIST := 60.0
const RETURN_TIME := 20.0
const ACCURACY := 0.45
const SHOUTS := ["Arabama ne yaptın!", "Önüne baksana!", "Bunu ödeyeceksin!", "Kör müsün sen!"]

var game: Game
var enabled := true
var fist_chance := 0.45        # sürücü silah yerine yumrukla gelir (oyuncu yayaysa ya da inerse dövüşülür)
var chance := 0.25
var state := "idle"           # idle / stopping / fight / return
var car: Vehicle              # öfkeli sürücünün aracı (çalınırsa null)
var man: Gangster
var cooldown := 0.0
var last_end := ""            # testler için: bindi / vuruldu / gitti / iptal / sifir
var _t := 0.0
var _roll_cd := 0.0
var _leftover: Array[Gangster] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


## Sürücü dışarıda ve ateş ediyor: karşılık vermek nefsi müdafaadır.
func fighting() -> bool:
	return state == "fight"


## Oyuncunun aracı bir araçla çarpıştı ya da yayayken ona bir araç çarptı.
func on_crash(v: Vehicle, impact: float) -> bool:
	if not enabled or state != "idle" or cooldown > 0.0 or _roll_cd > 0.0 or not _can_rage(v):
		return false
	if impact < (MIN_KNOCK if game.player == null else MIN_IMPACT) or _blocked():
		return false
	_roll_cd = ROLL_WAIT
	if _rng.randf() >= chance:
		return false
	car = v
	(car.ai as TrafficAI).held = game.player != null  # yayaya çarptıysa önce üstünden geçer, ötesinde durur
	state = "stopping"
	_t = 0.0
	print("[ofke] surucu duruyor")
	return true


## Yalnızca sıradan trafik araçları; motosikletten zaten düşülür.
func _can_rage(v: Vehicle) -> bool:
	return is_instance_valid(v) and not v.is_destroyed and v.moto == null and game.traffic.cars.has(v) and v.ai is TrafficAI


func _blocked() -> bool:
	var p := game.player
	if is_instance_valid(p) and (p.is_police or p.air != null or p.boat != null):
		return true
	return game.wanted.stars > 0 or game.story.active or game.missions.active or game.race.active or game.vigilante.active \
		or game.fire.active or game.club.active or game.derby.active or game.haul.active or game.prison.active or game.football.active or game.lunapark.active or game.bounty.active or game.smuggling.active or game.snatch.active or game.heist.active or game.taxi.carrying \
		or (game.metro and game.metro.busy()) or (game.cash_van and game.cash_van.state == "stopped")


func _physics_process(delta: float) -> void:
	_roll_cd = maxf(_roll_cd - delta, 0.0)
	cooldown = maxf(cooldown - delta, 0.0)
	_clean_leftover()
	if state == "idle" or game.game_state == "loading":
		return
	_t += delta
	if car != null and (not is_instance_valid(car) or car.ai == null):
		car = null
	match state:
		"stopping":
			_stopping()
		"fight":
			_fight()
		"return":
			_return()


func _stopping() -> void:
	var me := game.current_target()
	if car == null or car.is_destroyed or not is_instance_valid(me) or TargetUtil.is_dead(me) or _t > STOP_TIME:
		_finish("iptal")
		return
	var ai := car.ai as TrafficAI
	if not ai.held:
		var behind := (car.global_transform.affine_inverse() * me.global_position).z
		ai.held = behind > car.len_half() + 1.5 or _t > 2.5
		return
	if _t < 0.7 or car.linear_velocity.length() > 1.5 or (me is Humanoid and (me as Humanoid).is_down):
		return
	if car.global_basis.y.y < 0.6 or me.global_position.distance_to(car.global_position) > LEAVE_DIST:
		_finish("iptal")
		return
	_get_out(me)


func _get_out(me: CollisionObject3D) -> void:
	man = Gangster.new()
	man.look_from = car.driver
	man.own_car = car
	man.target = me
	man.accuracy = ACCURACY
	man.hostile = true
	if _rng.randf() < fist_chance:
		man.fists = Fighter.new()
		man.fists.damage = 8.0
	man.position = game._exit_point(car)
	game.add_child(man)
	man.reset_physics_interpolation()
	man.face_dir(me.global_position - man.global_position, 1.0, 50.0)
	car.set_driver(null)
	game._door_sound(car)
	_shout(SHOUTS[_rng.randi() % SHOUTS.size()])
	game.hud.show_message("Öfkeli sürücü arabasından indi: %s! Kaç ya da karşılık ver." % ("yumruklarını sıkmış" if man.fists else "silahı var"))
	state = "fight"
	_t = 0.0
	print("[ofke] surucu indi")


func _fight() -> void:
	if _man_gone():
		return
	var me := game.current_target()
	man.target = me
	if man.beaten:  # nakavt: kalkınca süklüm püklüm arabasına döner
		man.returning = true
		man.hostile = false
		state = "return"
		_t = 0.0
		return
	var gone := not is_instance_valid(me) or TargetUtil.is_dead(me) or game.game_state != "play" \
		or me.global_position.distance_to(man.global_position) > LEAVE_DIST
	if gone or _t > FIGHT_TIME or game.wanted.stars > 0:
		man.returning = true
		man.hostile = false
		state = "return"
		_t = 0.0
		print("[ofke] surucu donuyor")


func _return() -> void:
	if _man_gone():
		return
	if man.hostile:  # dönerken vuruldu ya da ezildi: yeniden saldırır
		state = "fight"
		_t = 0.0
		return
	var me := game.current_target()
	var far := not is_instance_valid(me) or me.global_position.distance_to(man.global_position) > 45.0
	if car == null or car.is_destroyed:  # aracı yok: yürüyerek uzaklaşır, gözden uzakta silinir
		if is_instance_valid(me):
			var away := man.global_position - me.global_position
			away.y = 0.0
			man.post = man.global_position + away.normalized() * 30.0
		if far or (_t > RETURN_TIME and not _in_view(man)):
			man.queue_free()
			_finish("gitti")
		return
	man.post = game._exit_point(car)
	var d := Vector2(man.global_position.x - car.global_position.x, man.global_position.z - car.global_position.z).length()
	if not man.is_down and (d < 2.8 or (_t > RETURN_TIME and (far or not _in_view(man))) or _t > RETURN_TIME * 2.0):
		_get_in()


func _get_in() -> void:
	car.set_driver(man._visual)
	game._door_sound(car)
	man.queue_free()
	var ai := car.ai as TrafficAI
	ai.held = false
	ai.relocate()
	_finish("bindi")


## Sürücü vurulduysa aracı sahipsiz kalır.
func _man_gone() -> bool:
	if is_instance_valid(man) and not man.is_destroyed:
		return false
	if is_instance_valid(man):
		_leftover.append(man)
	if car != null:
		game._strip_ai(car)
		game.abandoned.append(car)
	_finish("vuruldu")
	return true


## Oyuncu bu aracı aldı. Sürücü dışarıdaysa true: içinden ayrıca kaçan biri çıkmaz.
func car_taken(v: Vehicle) -> bool:
	if car == null or v != car:
		return false
	car = null
	if state == "stopping":
		_finish("iptal")
		return false
	if state == "return":  # aracı çalınan sürücü yeniden öfkelenir
		man.returning = false
		man.hostile = true
		state = "fight"
	_t = 0.0
	_shout("Hırsız! Arabam!")
	return true


func _finish(why: String) -> void:
	last_end = why
	if car != null and is_instance_valid(car) and car.ai is TrafficAI:
		(car.ai as TrafficAI).held = false
	car = null
	man = null
	state = "idle"
	cooldown = COOLDOWN
	print("[ofke] bitti: %s" % why)


func reset() -> void:
	if is_instance_valid(man):
		man.queue_free()
	for g in _leftover:
		if is_instance_valid(g):
			g.queue_free()
	_leftover.clear()
	if state != "idle":
		_finish("sifir")
	cooldown = 0.0
	_roll_cd = 0.0


func _clean_leftover() -> void:
	if _leftover.is_empty():
		return
	var me := game.current_target()
	var keep: Array[Gangster] = []
	for g in _leftover:
		if not is_instance_valid(g):
			continue
		if g.wants_despawn or not is_instance_valid(me) or g.global_position.distance_to(me.global_position) > 90.0:
			g.queue_free()
		else:
			keep.append(g)
	_leftover = keep


func _in_view(n: Node3D) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(n.global_position + Vector3.UP)


func _shout(text: String) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 72
	l.outline_size = 16
	l.modulate = Color(1.0, 0.45, 0.3)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.007
	l.position = Vector3(0, 2.4, 0)
	man.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(3.0)
	tw.tween_callback(l.queue_free)


func blips() -> Array:
	return [[man.global_position, COLOR, 7.0, true]] if state == "fight" and is_instance_valid(man) else []
