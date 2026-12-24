class_name Drift
extends Node
## Drift puanı: araç yana kayarak (gidiş yönü ile burnu arasında 15-100 derece) hızla giderken
## puan birikir. Kesintisiz sürdükçe çarpan artar (her 2 saniyede bir, en fazla ×5).
## Kayma bitince GRACE saniye içinde yeniden başlamazsan puan paraya çevrilir (BANK_RATE puan = $1);
## bu sırada bir yere çarparsan puanın tamamı gider.

const MIN_SPEED := 9.0        # m/s (~32 km/sa)
const MIN_ANGLE := 15.0
const MAX_ANGLE := 100.0
const RATE := 0.5             # puan / (m/s · derece · sn)
const STEP := 2.0             # çarpanın arttığı süre
const MAX_MULT := 5
const GRACE := 1.3
const MIN_BANK := 200
const BANK_RATE := 25
const CRASH_IMPACT := 5.0

var game: Game
var points := 0.0
var mult := 1
var angle := 0.0
var drifting := false
var last_bank := 0            # son çevrilen puan (testler için)
var last_lost := false
var _chain := 0.0
var _idle := 0.0
var _car: Vehicle


func label_text() -> String:
	if points < 1.0:
		return ""
	return "DRIFT  %s  ×%d" % [Economy.fmt(int(points)).substr(1), mult]


func reset() -> void:
	points = 0.0
	mult = 1
	_chain = 0.0
	_idle = 0.0
	drifting = false


func _physics_process(delta: float) -> void:
	var car := game.player
	if car != _car:
		if is_instance_valid(_car) and _car.crashed.is_connected(_on_crash):
			_car.crashed.disconnect(_on_crash)
		_car = car
		if is_instance_valid(car):
			car.crashed.connect(_on_crash)
		if points > 0.0:
			_bank()
	if game.game_state != "play" or not is_instance_valid(car) or car.is_destroyed:
		drifting = false
		if points > 0.0 and (not is_instance_valid(car) or car.is_destroyed):
			_lose("")
		return
	var v := car.linear_velocity
	v.y = 0.0
	var speed := v.length()
	var fwd := -car.global_transform.basis.z
	fwd.y = 0.0
	angle = 0.0
	if speed > 0.5 and fwd.length() > 0.1:
		angle = rad_to_deg(v.normalized().angle_to(fwd.normalized()))
	drifting = not game.derby.active and car.boat == null and car.air == null and car.grounded_wheels >= 3 and speed > MIN_SPEED and angle > MIN_ANGLE and angle < MAX_ANGLE
	if drifting:
		_idle = 0.0
		_chain += delta
		mult = mini(1 + int(_chain / STEP), MAX_MULT)
		points += speed * angle * RATE * mult * delta
	elif points > 0.0:
		_idle += delta
		if _idle > GRACE:
			_bank()


func _on_crash(_other: Node, impact: float) -> void:
	if points > 0.0 and impact > CRASH_IMPACT:
		_lose("Çarptın, drift bozuldu!")


func _lose(msg: String) -> void:
	if msg != "":
		game.hud.show_message("%s (%s puan gitti)" % [msg, Economy.fmt(int(points)).substr(1)])
	last_lost = true
	last_bank = 0
	reset()


func _bank() -> void:
	var p := int(points)
	last_lost = false
	last_bank = p
	reset()
	if p < MIN_BANK:
		return
	var money := floori(p / float(BANK_RATE))
	game.economy.add(money)
	game.stats["drift_rekor"] = maxi(int(game.stats.get("drift_rekor", 0)), p)
	game.stats["drift_kazanc"] = int(game.stats.get("drift_kazanc", 0)) + money
	game.life.fun(6.0)
	game.stats["drift_puan"] = int(game.stats.get("drift_puan", 0)) + p
	game.hud.show_message("Drift: %s puan → +%s" % [Economy.fmt(p).substr(1), Economy.fmt(money)])
	print("[drift] %d puan, +%d" % [p, money])
