class_name Thrill
extends RefCounted
## Cesaret puanı (hız treni ve serbest düşüş): elleri havada tutunca puan birikir, en çok da havada kalırken
## (g < 1). Aynı anda mide bulanır: ağır dönüşlerde hızla, eller aşağıdayken yatışır. Dolarsa eller iner,
## puanın yarısı gider.

const SICK := 3.5

var score := 0.0
var belly := 0.0
var hands := false
var sick := 0.0                 # bulantının kalan süresi
var sick_count := 0
var up_time := 0.0


func step(dt: float, want: bool, gy: float, lively: bool) -> void:
	if sick > 0.0:
		sick -= dt
		hands = false
		belly = maxf(belly - dt * 0.2, 0.3)
		return
	hands = want
	var air := clampf(1.0 - gy, 0.0, 1.6)
	var heavy := maxf(gy - 1.0, 0.0)
	if hands and lively:
		up_time += dt
		score += (14.0 + 150.0 * air + 15.0 * heavy) * dt
		belly += (0.05 + 0.1 * heavy) * dt
		if belly >= 1.0:
			sick = SICK
			sick_count += 1
			hands = false
			score *= 0.5
	elif not hands:
		belly = maxf(belly - dt * 0.15, 0.0)


func bonus(points: float) -> void:
	score += points
