class_name Spa
extends Node3D
## Karçam kaplıcası: havuzun başında E ile girilir. Sıcak suda oturdukça zaman hızlanır, can ve ihtiyaçlar dolar;
## yeterince kalınca birkaç saatliğine "Dinç" olunur (can kendiliğinden dolar, daha hızlı koşulur).

const COLOR := Color(0.45, 0.95, 0.85)
const FARE := 60
const STAY := 12.0              # tam banyo (gerçek sn)
const RATE := 8.0
const FRESH_HOURS := 8.0
const FRESH_RUN := 1.14
const FRESH_HEAL := 1.6

var game: Game
var poyraz: Poyraz
var marker: WorldMarker
var prompt := ""
var bathing := false
var bath_t := 0.0
var fresh := 0.0                # "Dinç" için kalan oyun saati
var _seat := Vector3.ZERO
var _prev := -1.0


func _ready() -> void:
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 6.0
	marker.radius = 0.8
	marker.label_size = 0.016
	marker.label = "KAPLICA"
	marker.position = Lands.SPA + Vector3(0, Lands.SPA_DECK, 9.0)
	add_child(marker)


func _physics_process(delta: float) -> void:
	prompt = ""
	var h := game.daynight.hours
	if _prev >= 0.0 and fresh > 0.0:
		var dh := fposmod(h - _prev, 24.0)
		if dh < 6.0:
			fresh = maxf(fresh - dh, 0.0)
			if fresh <= 0.0:
				game.hud.show_message("Kaplıcanın dinçliği geçti.")
	_prev = h
	if bathing:
		_soak(delta)
		return
	var w := poyraz.on_foot_near(marker.global_position, 6.0)
	if w == null or w.global_position.y < 0.3 or game.wanted.stars > 0:
		return
	prompt = "E: Kaplıcaya gir (%s)" % Economy.fmt(FARE)
	if poyraz.pressed() and poyraz.pay(FARE):
		enter()


func enter() -> void:
	bathing = true
	bath_t = 0.0
	var w := game.walker
	var r: Rect2 = Lands.POOLS[0 if w.global_position.x < marker.global_position.x else 1]
	_seat = Lands.SPA + Vector3(r.get_center().x, 0.38, r.position.y + 1.0)
	Sfx.play("splash", _seat, -8.0, 1.2)
	poyraz.hold(w)
	w.global_position = _seat
	w.reset_physics_interpolation()
	game.daynight.rate = RATE
	game.hud.show_message("Sıcak su iyi geliyor... Çıkmak için E.")


func _soak(delta: float) -> void:
	var w := poyraz.held
	if not is_instance_valid(w) or game.game_state != "play" or game.wanted.stars > 0:
		_end(false)
		return
	bath_t += delta
	poyraz.seat(_seat, Vector3.BACK, delta)
	w.health = minf(w.health + 100.0 / STAY * delta, maxf(w.health, 100.0))
	var l := game.life
	if l.started:
		for n: Array in [["hijyen", 100.0], ["enerji", 60.0], ["eglence", 45.0]]:
			l.give(n[0], float(n[1]) / STAY * delta)
	prompt = "E: Havuzdan çık  (%%%d)" % int(minf(bath_t / STAY, 1.0) * 100.0)
	if bath_t >= STAY or (bath_t > 0.3 and poyraz.pressed()):
		_end(bath_t >= STAY * 0.6)


func _end(done: bool) -> void:
	bathing = false
	game.daynight.rate = 1.0
	poyraz.release(marker.global_position + Vector3(0, 0.1, 1.2))
	if not done:
		return
	fresh = FRESH_HOURS
	game.life.add_buff("Kaplıca keyfi", 14.0, FRESH_HOURS)
	game.stats["kaplica"] = int(game.stats.get("kaplica", 0)) + 1
	Sfx.play("mission_pass", Vector3.INF, -8.0, 1.1)
	game.hud.show_message("Dinçsin! %d oyun saati boyunca canın kendiliğinden dolar, daha hızlı koşarsın." % int(FRESH_HOURS))
	print("[kaplica] dinc")


func run_k() -> float:
	return FRESH_RUN if fresh > 0.0 else 1.0


func heal_rate() -> float:
	return FRESH_HEAL if fresh > 0.0 else 0.0


func reset() -> void:
	if bathing:
		game.daynight.rate = 1.0
	bathing = false
	fresh = 0.0
	_prev = -1.0
