class_name CupGame
extends Node3D
## Bardak oyunu ("bul karayı al parayı"): bilye bir bardağın altına konur, bardaklar karıştırılır, 1-3 ile
## bardak seçilir. Doğru seçim bahsi ikiye katlar; her galibiyette bahis büyür ve eller hızlanır.
## Dört el üst üste kazanılınca bardakçı tezgâhı bırakıp kaçar. Oyun hilesizdir: bilye hep aynı bardaktadır.
## Yerel +Z oyuncu tarafıdır; kamera oradan baktığı için 0. yer ekranda soldadır.

signal round_over(won: bool, amount: int, level: int)

const BETS := [50, 100, 200, 400]
const SWAPS := [5, 7, 9, 11]
const SWAP_TIME := [0.52, 0.42, 0.33, 0.26]
const X := [-0.3, 0.0, 0.3]
const TOP := 0.82

var state := "bos"        # bos / goster / karistir / sec / sonuc
var level := 0            # sıradaki bahis
var ball_cup := 1         # bilyenin altında olduğu bardak (yer değil, bardağın kimliği)
var place := [0, 1, 2]    # place[k]: k. bardağın durduğu yer
var picked := -1
var won := false

var _cups: Array[Node3D] = []
var _ball: MeshInstance3D
var _nums: Array[Label3D] = []
var _t := 0.0
var _left := 0
var _a := 0
var _b := 1
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	add_child(StreetKit.spawn("bardak_masasi"))
	for k in 3:
		var c := StreetKit.spawn("bardak", Color.WHITE, Color.WHITE, 40.0)
		add_child(c)
		_cups.append(c)
		var l := Label3D.new()
		l.text = str(k + 1)
		l.font_size = 64
		l.outline_size = 16
		l.pixel_size = 0.0016
		l.modulate = Color(1.0, 0.9, 0.4)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.position = Vector3(X[k], TOP + 0.03, 0.2)
		l.visible = false
		add_child(l)
		_nums.append(l)
	_ball = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.035
	sm.height = 0.07
	sm.material = HumanModel.mat(Color(0.95, 0.15, 0.1))
	_ball.mesh = sm
	add_child(_ball)
	_layout()


func bet() -> int:
	return BETS[mini(level, BETS.size() - 1)]


func playing() -> bool:
	return state != "bos"


## Kameranın duracağı yer (dünya).
func view_xf() -> Transform3D:
	var eye := global_transform * Vector3(-0.27, TOP + 0.85, 0.85)  # sola kayık: soldaki yazı paneli bardakları örtmesin
	return Transform3D(Basis.IDENTITY, eye).looking_at(global_transform * Vector3(-0.27, TOP + 0.04, 0.0), Vector3.UP)


func begin() -> void:
	place = [0, 1, 2]
	ball_cup = _rng.randi() % 3
	picked = -1
	state = "goster"
	_t = 1.7
	_left = SWAPS[mini(level, 3)]


func pick(slot: int) -> void:
	if state != "sec" or slot < 0 or slot > 2:
		return
	picked = slot
	won = place[ball_cup] == slot
	state = "sonuc"
	_t = 2.0
	var amount := bet()
	round_over.emit(won, amount, level)
	level = level + 1 if won else 0


func stop() -> void:
	state = "bos"
	picked = -1
	for l in _nums:
		l.visible = false


func _physics_process(delta: float) -> void:
	if state == "bos":
		_layout()
		return
	_t -= delta
	match state:
		"goster":
			if _t <= 0.0:
				state = "karistir"
				_next_swap()
		"karistir":
			if _t <= 0.0:
				var pa: int = place[_a]
				place[_a] = place[_b]
				place[_b] = pa
				_left -= 1
				if _left <= 0:
					state = "sec"
				else:
					_next_swap()
		"sonuc":
			if _t <= 0.0:
				stop()
	for l in _nums:
		l.visible = state == "sec"
	_layout()


func _next_swap() -> void:
	_a = _rng.randi() % 3
	_b = (_a + 1 + _rng.randi() % 2) % 3
	_t = SWAP_TIME[mini(level, 3)]
	Sfx.play("cup", global_position + Vector3.UP, -6.0, _rng.randf_range(0.9, 1.15), 4.0)


func _layout() -> void:
	for k in 3:
		var p := Vector3(X[place[k]], TOP, 0.0)
		var lift := 0.0
		if state == "karistir" and (k == _a or k == _b):
			var other := _b if k == _a else _a
			var u := smoothstep(0.0, 1.0, 1.0 - clampf(_t / SWAP_TIME[mini(level, 3)], 0.0, 1.0))
			p.x = lerpf(X[place[k]], X[place[other]], u)
			p.z = sin(u * PI) * (0.13 if k == _a else -0.13)
		elif state == "goster" and k == ball_cup:
			lift = 0.2 * smoothstep(0.0, 0.35, 1.7 - _t) * smoothstep(0.2, 0.55, _t)
		elif state == "sonuc" and (place[k] == picked or k == ball_cup):
			lift = 0.2 * smoothstep(0.0, 0.25, 2.0 - _t)
		_cups[k].position = p + Vector3.UP * lift
		_cups[k].rotation.x = -lift * 2.0
		if k == ball_cup:
			_ball.position = p + Vector3.UP * 0.035
			_ball.visible = lift > 0.02
