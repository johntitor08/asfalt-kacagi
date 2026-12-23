class_name Fighter
extends RefCounted
## Yumrukla dövüşen birinin aklı (yaya, öfkeli sürücü, kulüp rakibi): yaklaşır, kolunu gererek yumruğunu
## belli eder, sonra vurur; ara sıra gard alır. Yumruk yiyince kısa süre sersemler. Yürütmeyi sahibi yapar:
## step() istenen yatay hızı döndürür.

const REACH := 1.45
const SPEED := 3.6
const WINDUP := 0.34          # yumruğun geleceği bu süre önceden görünür (gard almak için)
const STUN := 0.42

var damage := 7.0
var pace := 1.15              # iki yumruk arası (sn)
var guard_k := 0.25           # yumruk yiyince gard alma olasılığı
var guarding := 0.0           # gardın kalan süresi
var stun := 0.0
var t := 0.0                  # dövüşün süresi
var last_hit := 0.0           # iki tarafın son isabetinden beri
var _cd := 0.8
var _wind := -1.0
var _shove := Vector3.ZERO
var _side := 1.0
var _kind := 0
var _row := 0                  # art arda yediği yumruk
var _row_t := 0.0


func step(h: Humanoid, foe: Node3D, delta: float) -> Vector3:
	t += delta
	last_hit += delta
	stun = maxf(stun - delta, 0.0)
	guarding = maxf(guarding - delta, 0.0)
	_shove = _shove.move_toward(Vector3.ZERO, 14.0 * delta)
	h._visual.fight_pose(true, guarding > 0.0)
	var to := foe.global_position - h.global_position
	var gap := Vector2(to.x, to.z).length()
	to.y = 0.0
	h.face_dir(to, delta, 14.0)
	if stun > 0.0:
		_wind = -1.0
		return _shove
	if _wind >= 0.0:
		_wind += delta
		if _wind >= WINDUP:
			_wind = -1.0
			_cd = pace * randf_range(0.75, 1.3)
			if gap < REACH + 0.25 and absf(foe.global_position.y - h.global_position.y) < 1.2:
				last_hit = 0.0
				Brawl.land(h, foe, damage * randf_range(0.85, 1.15), _kind)
			else:
				Sfx.play("whoosh", h.global_position + Vector3.UP * 1.4, -10.0, randf_range(0.9, 1.1), 4.0)
		return _shove
	_cd -= delta
	if gap > REACH:
		return to.normalized() * (SPEED if gap > 3.0 else 2.2) + _shove
	if _cd <= 0.0 and guarding <= 0.0 and not (foe is Humanoid and (foe as Humanoid).is_down):
		_wind = 0.0
		_kind = [0, 1, 1, 2][randi() % 4]
		h._visual.punch(_kind, WINDUP)
		return _shove
	if randf() < delta * 0.7:
		_side = -_side
	var round_ := to.normalized().cross(Vector3.UP) * _side * 0.7  # etrafında döner
	return round_ + (-to.normalized() * 0.9 if gap < 0.95 else Vector3.ZERO) + _shove


## Yumruk yedi. Dönüş: hasar çarpanı (gardı varsa az işler).
func struck(from: Vector3, me: Humanoid) -> float:
	last_hit = 0.0
	var away := me.global_position - from
	away.y = 0.0
	if guarding > 0.0:
		_shove = away.normalized() * 1.2
		return 0.25
	_shove = away.normalized() * 2.6
	stun = STUN
	_row = _row + 1 if t - _row_t < 1.2 else 1
	_row_t = t
	if _row >= 3:  # kombodan sonra toparlanır: gard alır ve hemen karşılık verir
		_row = 0
		stun = 0.15
		guarding = randf_range(0.9, 1.3)
		_cd = 0.0
		_shove *= 1.6
		return 1.0
	_cd = maxf(_cd, 0.25)
	if randf() < guard_k:
		guarding = randf_range(0.8, 1.5)
	return 1.0
