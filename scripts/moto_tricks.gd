class_name MotoTricks
extends Node
## Motosiklet hareketleri: tek teker (Shift + gaz ile ön tekeri kaldırarak gitmek) ve makas (hızla giden
## motosikletle bir aracın dibinden geçmek). İkisi aynı puanda birikir; art arda yapılan her makas çarpanı
## artırır (en fazla ×8). Hareket bitince GRACE saniye içinde yenisi gelmezse puan paraya çevrilir;
## düşersen ya da sert çarparsan hepsi gider.

const COLOR := Color(0.55, 0.95, 1.0)
const WHEELIE_MIN := 0.25     # rad: bundan sonra tek teker sayılır
const WHEELIE_RATE := 14.0    # puan / (m/sn · sn)
const PASS_SPEED := 15.0      # m/sn (54 km/sa)
const PASS_REL := 5.0         # geçilen araçla hız farkı (m/sn)
const PASS_GAP := 1.3         # iki gövde arasındaki en büyük boşluk (m)
const PASS_POINTS := 250
const MAX_MULT := 8
const GRACE := 3.0
const MIN_BANK := 200
const BANK_RATE := 25
const CRASH_IMPACT := 5.0
const STAT_WHEELIE := 1.0     # bu süreden kısa kalkışlar rekora yazılmaz (sn)

var game: Game
var points := 0.0
var mult := 1
var passes := 0               # bu zincirdeki makas sayısı
var wheelie_t := 0.0          # süren tek tekerin süresi
var active := false
var last_bank := 0            # testler için
var last_lost := false
var _idle := 0.0
var _car: Vehicle
var _side := {}               # araç -> önümüzde miydi (motosikletin yerel z'si)


func label_text() -> String:
	if points < 1.0:
		return ""
	var what := "TEK TEKER  %.1f sn" % wheelie_t if wheelie_t > 0.2 else ("MAKAS  %d" % passes if passes > 0 else "TEK TEKER")
	return "%s   %s  ×%d" % [what, Economy.fmt(int(points)).substr(1), mult]


func reset() -> void:
	points = 0.0
	mult = 1
	passes = 0
	wheelie_t = 0.0
	_idle = 0.0
	active = false


func _physics_process(delta: float) -> void:
	var car := game.player
	if car != _car:
		if is_instance_valid(_car) and _car.crashed.is_connected(_on_crash):
			_car.crashed.disconnect(_on_crash)
		_car = car
		_side.clear()
		if is_instance_valid(car) and car.moto:
			car.crashed.connect(_on_crash)
		if points > 0.0:
			bank()
	if game.game_state != "play" or not is_instance_valid(car) or car.moto == null or car.is_destroyed:
		active = false
		return
	var speed := car.forward_speed
	var up := car.wheelie > WHEELIE_MIN and speed > 4.0
	if up:
		wheelie_t += delta
		points += speed * WHEELIE_RATE * mult * delta
	elif wheelie_t > 0.0:
		_end_wheelie()
	var passed := _scan(car, speed)
	active = up or passed
	if active:
		_idle = 0.0
	elif points > 0.0:
		_idle += delta
		if _idle > GRACE:
			bank()


func _end_wheelie() -> void:
	if wheelie_t >= STAT_WHEELIE:
		game.stats["moto_teker"] = maxf(float(game.stats.get("moto_teker", 0.0)), snappedf(wheelie_t, 0.1))
	wheelie_t = 0.0


## Yakındaki araçlardan biri bu karede yanımızdan geride mi kaldı?
func _scan(car: Vehicle, speed: float) -> bool:
	var found := false
	var inv := car.global_transform.affine_inverse()
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v == car or v.is_destroyed:
			continue
		var p := inv * v.global_position
		if absf(p.z) > 14.0 or absf(p.x) > 6.0:
			_side.erase(v)
			continue
		var was: Variant = _side.get(v)
		_side[v] = p.z
		if was == null or float(was) > 0.0 or p.z <= 0.0:
			continue
		# gövdeler arasındaki yan boşluk (aracın bize göre açısı hesaba katılır)
		var ax := absf(car.global_basis.x.dot(v.global_basis.x))
		var half := float(v.spec.wid) * 0.5 * ax + float(v.spec.len) * 0.5 * (1.0 - ax)
		var gap := absf(p.x) - half - float(car.spec.wid) * 0.5
		var rel := (car.linear_velocity - v.velocity_now()).length()
		if gap < PASS_GAP and speed > PASS_SPEED and rel > PASS_REL and absf(p.y) < 2.5:
			_pass()
			found = true
	for k: Variant in _side.keys():
		if not is_instance_valid(k):
			_side.erase(k)
	return found


func _pass() -> void:
	passes += 1
	points += PASS_POINTS * mult
	mult = mini(mult + 1, MAX_MULT)
	game.stats["moto_makas"] = int(game.stats.get("moto_makas", 0)) + 1
	Sfx.play("checkpoint", Vector3.INF, -12.0, 1.0 + 0.06 * mult)


func _on_crash(_other: Node, impact: float) -> void:
	if points > 0.0 and impact > CRASH_IMPACT:
		lose("Çarptın!")


func lose(msg: String) -> void:
	_end_wheelie()
	if int(points) >= MIN_BANK:
		game.hud.show_message("%s %s puan gitti." % [msg, Economy.fmt(int(points)).substr(1)])
	last_lost = true
	last_bank = 0
	reset()


func bank() -> void:
	_end_wheelie()
	var p := int(points)
	last_lost = false
	last_bank = p
	reset()
	if p < MIN_BANK:
		return
	var money := floori(p / float(BANK_RATE))
	game.economy.add(money)
	game.stats["moto_rekor"] = maxi(int(game.stats.get("moto_rekor", 0)), p)
	game.stats["moto_kazanc"] = int(game.stats.get("moto_kazanc", 0)) + money
	game.life.fun(6.0)
	game.hud.show_message("Motosiklet: %s puan → +%s" % [Economy.fmt(p).substr(1), Economy.fmt(money)])
	print("[moto] %d puan, +%d" % [p, money])
