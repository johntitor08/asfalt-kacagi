class_name Vigilante
extends Node
## Kanunsuz görevleri: bir polis aracındayken G'ye basınca başlar. Yakınlarda bir şüpheli
## kaçmaya başlar; mini haritada kırmızı kareyle görünür. Ona çarparak ya da ateş ederek canını
## %30'a indirirsen etkisiz kalır, ödülünü alırsın ve sıradaki (daha hızlı) şüpheli çıkar.
## Süre dolarsa, araçtan inersen, aranırsan ya da yeniden G'ye basarsan görev biter.
## Şüpheliye çarpmak ve ateş etmek bu sırada aranma getirmez.

const COLOR := Color(1.0, 0.22, 0.2)
const TIME := 150.0
const CATCH_HEALTH := 30.0
const BASE_REWARD := 250
const NEXT_DELAY := 4.0
const LANE := 2.8
const TYPES := ["sedan", "hatch", "sport", "pickup"]
const COLORS := [Color(0.1, 0.1, 0.1), Color(0.5, 0.5, 0.52), Color(0.55, 0.08, 0.08), Color(0.9, 0.9, 0.88), Color(0.15, 0.2, 0.35)]

var game: Game
var city: City
var active := false
var level := 0
var earned := 0
var time_left := -1.0
var objective := ""
var suspect: Vehicle
var sai: RacerAI
var _nodes: Array[Vector2i] = []
var _next_t := 0.0
var _flip_t := 0.0
var _rng := RandomNumberGenerator.new()
var _leftover: Array[Vehicle] = []


func _ready() -> void:
	_rng.randomize()


func reward_for(lv: int) -> int:
	return BASE_REWARD * lv


func skill_for(lv: int) -> float:
	return minf(0.5 + 0.06 * lv, 0.92)


func _block_reason() -> String:
	var car := game.player
	if not is_instance_valid(car) or not car.is_police:
		return "Kanunsuz görevi için bir polis aracına bin."
	if game.wanted.stars > 0:
		return "Aranırken kanunsuz görevi alınamaz."
	if game.story.active or game.missions.active or game.race.active or game.bounty.active or game.smuggling.active or game.fire.active or (game.heist and game.heist.active) or (game.derby and game.derby.active) or (game.haul and game.haul.active) or (game.prison and game.prison.active) or (game.football and game.football.active) or (game.lunapark and game.lunapark.active) or (game.poyraz and game.poyraz.storm.active) or (game.metro and game.metro.busy()):
		return "Önce şu anki işini bitir."
	if game.taxi.carrying:
		return "Önce yolcunu bırak."
	if game.cash_van and game.cash_van.state == "stopped":
		return "Önce para çantalarını topla."
	return ""


func start() -> bool:
	var why := _block_reason()
	if why != "":
		game.hud.show_message(why)
		return false
	active = true
	level = 1
	earned = 0
	game.player.siren_on = true
	game.hud.flash_big("KANUNSUZ", COLOR, 1.0)
	game.hud.show_message("Şüpheliyi durdur: çarparak ya da ateş ederek aracını etkisiz bırak. G: görevi bırak.")
	Sfx.play("mission_start", Vector3.INF, -4.0)
	print("[kanunsuz] basladi")
	return _spawn()


## Oyuncudan 120-220 m ötede, rastgele kavşaklardan kaçan bir şüpheli.
func _spawn() -> bool:
	var me := game.player
	var info := Havaray.spawn_clear(city, me.global_position, 120.0, 220.0)
	if info.is_empty():
		info = Havaray.spawn_clear(city, me.global_position, 60.0, 320.0)
	if info.is_empty():
		end("Şüpheli bulunamadı.")
		return false
	var a: Vector2i = info["from"]
	var b: Vector2i = info["to"]
	_nodes = [a, b]
	_extend(24)
	var pts := PackedVector3Array()
	for k in range(1, _nodes.size()):
		pts.append(city.node_pos(_nodes[k]))
	var dir: Vector3 = info["dir"]
	var pos: Vector3 = info["pos"]
	for c in game.traffic.cars:
		if is_instance_valid(c) and c.global_position.distance_to(pos) < 12.0:
			c.queue_free()
	suspect = Vehicle.new()
	suspect.configure(TYPES[_rng.randi() % TYPES.size()])
	if suspect.type != "taxi":
		suspect.body_color = COLORS[_rng.randi() % COLORS.size()]
	suspect.protected = true
	suspect.damage_scale = 0.7
	suspect.set_meta("suspect", true)
	sai = RacerAI.new()
	sai.setup(suspect, city, a, b)
	sai.skill = skill_for(level)
	sai.set_route(pts, city.node_pos(a), LANE)
	sai.racing = true
	suspect.ai = sai
	suspect.add_child(sai)
	suspect.set_driver(null, _rng)
	suspect.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), pos + Vector3.UP * 0.9)
	game.add_child(suspect)
	suspect.reset_physics_interpolation()
	suspect.linear_velocity = dir * 10.0
	time_left = TIME
	_flip_t = 0.0
	objective = "KANUNSUZ  ·  seviye %d  ·  şüpheliyi durdur (%s)" % [level, Economy.fmt(reward_for(level))]
	print("[kanunsuz] seviye %d supheli: %s" % [level, suspect.type])
	return true


## Rotaya, aynı kavşağa kısa sürede dönmeyen n kavşak daha ekler (geri dönüş yok).
func _extend(n: int) -> void:
	for k in n:
		var cur: Vector2i = _nodes[_nodes.size() - 1]
		var prev: Vector2i = _nodes[_nodes.size() - 2]
		var recent := _nodes.slice(maxi(_nodes.size() - 8, 0))
		var opts: Array[Vector2i] = []
		for nb in city.neighbors(cur):
			if nb != prev and not recent.has(nb) and not Havaray.blocks(cur, nb):
				opts.append(nb)
		if opts.is_empty():
			for nb in city.neighbors(cur):
				if nb != prev:
					opts.append(nb)
		var straight := cur + (cur - prev)
		var nxt: Vector2i = opts[_rng.randi() % opts.size()]
		if opts.has(straight) and _rng.randf() < 0.4:
			nxt = straight
		_nodes.append(nxt)


func _physics_process(delta: float) -> void:
	_cleanup()
	if game.game_state != "play":
		return
	if not active:
		if Input.is_action_just_pressed("vigilante") and not (game.snatch and game.snatch.state == "carry") and not game.fire.has_cannon():
			start()
		return
	var car := game.player
	if not is_instance_valid(car) or not car.is_police or car.is_destroyed:
		end("Polis aracından ayrıldın, kanunsuz görevi bitti.")
		return
	if game.wanted.stars > 0:
		end("Aranıyorsun, kanunsuz görevi bitti.")
		return
	if Input.is_action_just_pressed("vigilante") or Input.is_action_just_pressed("cancel_mission"):
		end("Kanunsuz görevini bıraktın.")
		return
	car.siren_on = true
	if _next_t > 0.0:
		_next_t -= delta
		if _next_t <= 0.0:
			_spawn()
		return
	if not is_instance_valid(suspect):
		_spawn()
		return
	if suspect.health <= CATCH_HEALTH or suspect.is_destroyed:
		_caught()
		return
	time_left -= delta
	if time_left <= 0.0:
		end("Şüpheli kaçtı!")
		return
	# rota bitmesin
	if sai.idx >= sai.route.size() - 4:
		var before := _nodes.size()
		_extend(16)
		for k in range(before, _nodes.size()):
			sai.route.append(city.node_pos(_nodes[k]))
	_recover(delta)


func _recover(delta: float) -> void:
	_flip_t = _flip_t + delta if suspect.global_transform.basis.y.y < 0.4 else 0.0
	if _flip_t > 2.5:
		_flip_t = 0.0
		suspect.reset_upright()
		return
	var far := suspect.global_position.distance_to(game.player.global_position) > 60.0
	if sai.stalled > 6.0 and far:
		var b := sai.route[sai.idx]
		var a := sai.start_pos if sai.idx == 0 else sai.route[sai.idx - 1]
		var dir := (b - a).normalized()
		suspect.place(Transform3D(Basis.looking_at(dir, Vector3.UP), b - dir * 25.0 + dir.cross(Vector3.UP) * LANE + Vector3.UP * 0.9))
		suspect.linear_velocity = dir * 8.0
		sai.stalled = 0.0


func _caught() -> void:
	var r := reward_for(level)
	game.economy.add(r)
	earned += r
	game.stats["kanunsuz_kazanc"] = int(game.stats.get("kanunsuz_kazanc", 0)) + r
	game.stats["kanunsuz_seviye"] = maxi(int(game.stats.get("kanunsuz_seviye", 0)), level)
	_release_suspect(false)
	game.hud.show_message("Şüpheli etkisiz! +%s. Sıradaki şüpheli geliyor (seviye %d)." % [Economy.fmt(r), level + 1])
	Sfx.play("mission_pass", Vector3.INF, -4.0)
	print("[kanunsuz] seviye %d tamam (+%d)" % [level, r])
	level += 1
	_next_t = NEXT_DELAY
	objective = "KANUNSUZ  ·  sıradaki şüpheli bekleniyor"
	time_left = -1.0


## Şüpheli araç: yakalanınca terk edilmiş araç olur, görev bitince kaçmayı bırakıp trafiğe karışır.
func _release_suspect(to_traffic: bool) -> void:
	if not is_instance_valid(suspect):
		suspect = null
		return
	suspect.remove_meta("suspect")
	suspect.protected = false
	if to_traffic and not suspect.is_destroyed:
		sai.to_traffic()
		_leftover.append(suspect)
	else:
		sai.racing = false
		suspect.controls_enabled = false
		game.abandoned.append(suspect)
	suspect = null
	sai = null


func end(msg: String) -> void:
	if not active:
		return
	active = false
	_next_t = 0.0
	time_left = -1.0
	objective = ""
	_release_suspect(true)
	if is_instance_valid(game.player) and game.player.is_police:
		game.player.siren_on = false
	var done := maxi(level - 1, 0)
	game.hud.show_message("%s  %d şüpheli durdurdun, toplam %s." % [msg, done, Economy.fmt(earned)] if done > 0 else msg)
	Sfx.play("mission_fail" if done == 0 else "checkpoint", Vector3.INF, -6.0)
	print("[kanunsuz] bitti: %s (%d)" % [msg, done])


func reset() -> void:
	if active:
		active = false
		objective = ""
		time_left = -1.0
		_next_t = 0.0
		if is_instance_valid(suspect):
			suspect.queue_free()
		suspect = null
		sai = null


func _cleanup() -> void:
	if _leftover.is_empty():
		return
	var me := game.current_target()
	var keep: Array[Vehicle] = []
	for v in _leftover:
		if not is_instance_valid(v):
			continue
		if v != game.player and (not is_instance_valid(me) or v.global_position.distance_to(me.global_position) > 220.0):
			v.queue_free()
			continue
		if v != game.player:
			keep.append(v)
	_leftover = keep


func blips() -> Array:
	if active and is_instance_valid(suspect):
		return [[suspect.global_position, COLOR, 9.0, true]]
	return []
