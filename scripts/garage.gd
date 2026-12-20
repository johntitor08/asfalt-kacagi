class_name Garage
extends Node
## Oyuncunun garajları. Araçla işaretin içine yavaşça gir: araç garaja konur (kayda yazılır), sen inersin.
## Yayayken işaretin içinde dur: 1-2 ile sakladığın aracı çıkarıp binersin. Aranırken garaj kapalıdır.

const COLOR := Color(0.7, 0.78, 0.95)
const SLOTS := 2
## [kavşak, komşu kavşak] (yol üzerinde, iki kavşağın ortası)
const SPOTS := [[Vector2i(5, 6), Vector2i(6, 6)], [Vector2i(13, 3), Vector2i(13, 4)], [Vector2i(3, 12), Vector2i(4, 12)]]

var game: Game
var city: City
var markers: Array[WorldMarker] = []
var slots: Array = []          # her garaj için SLOTS uzunluğunda dizi; boş yuva: null, dolu: araç sözlüğü
var open := -1                 # içinde yaya olarak durulan garaj (-1: yok)
var _used: Array[bool] = []


func _ready() -> void:
	for spot in SPOTS:
		var m := WorldMarker.new()
		m.color = COLOR
		m.height = 9.0
		m.radius = 2.4
		m.label = "GARAJ"
		m.position = city.lane_point(spot[0], spot[1], City.BLOCK * 0.5)
		add_child(m)
		markers.append(m)
		_used.append(false)
	reset()


func reset() -> void:
	slots.clear()
	for k in SPOTS.size():
		var row := []
		row.resize(SLOTS)
		slots.append(row)


func name_of(i: int) -> String:
	return "%s garajı" % city.district_name(city.district_at(markers[i].global_position))


func used_count(i: int) -> int:
	var n := 0
	for s in slots[i]:
		if s != null:
			n += 1
	return n


func _physics_process(_delta: float) -> void:
	var was := open
	open = -1
	if game.game_state != "play":
		return
	var car := game.player
	var walker := game.walker
	for i in markers.size():
		var mpos := markers[i].global_position
		if is_instance_valid(car):
			var d := car.global_position.distance_to(mpos) if car.air == null else INF  # helikopter sığmaz
			if d > 12.0:
				_used[i] = false
			elif d < 5.5 and not _used[i] and car.linear_velocity.length() < 4.0:
				_used[i] = true
				store(i)
		elif is_instance_valid(walker):
			var to := mpos - walker.global_position
			to.y = 0.0
			if to.length() < 3.0:
				open = i
	if open >= 0 and was < 0 and game.wanted.stars > 0:
		game.hud.show_message("Aranırken garaj kapalı. Önce polisi atlat.")
	if open >= 0 and game.wanted.stars == 0:
		for k in SLOTS:
			if Input.is_action_just_pressed("weapon_%d" % (k + 1)):
				take_out(open, k)


## Oyuncunun aracını i. garaja koyar. Başarılıysa true.
func store(i: int) -> bool:
	var car := game.player
	if not is_instance_valid(car):
		return false
	if game.wanted.stars > 0:
		game.hud.show_message("Garaja polisi getiremezsin! Önce onları atlat.")
		return false
	if game.missions.active and game.missions._car == car:
		game.hud.show_message("Görev aracını garaja koyamazsın.")
		return false
	if game.taxi.carrying:
		game.hud.show_message("Önce yolcunu bırak.")
		return false
	var k: int = slots[i].find(null)
	if k < 0:
		game.hud.show_message("%s dolu (%d/%d). Yayayken gelip bir aracı çıkarabilirsin." % [name_of(i), SLOTS, SLOTS])
		return false
	slots[i][k] = {
		"tur": car.type, "renk": car.body_color, "can": car.health,
		"polis": car.is_police, "radyo": int(car.get_meta("radio", 0)), "mod": car.mods.duplicate(),
		"lastik": car.flat_mask,
	}
	game.park_player_car()
	game.hud.show_message("Araç %sna kondu (%d/%d). Kayda yazıldı; yayayken gelip 1-2 ile çıkarabilirsin." % [name_of(i), used_count(i), SLOTS])
	Sfx.play("checkpoint", Vector3.INF, -6.0, 0.8)
	print("[garaj] %d. garaja kondu: %s" % [i, slots[i][k].tur])
	return true


## i. garajın k. yuvasındaki aracı çıkarıp oyuncuyu bindirir.
func take_out(i: int, k: int) -> bool:
	var d: Variant = slots[i][k]
	if d == null:
		game.hud.show_message("Bu yuva boş.")
		return false
	if not is_instance_valid(game.walker):
		return false
	var spot: Array = SPOTS[i]
	var a := city.node_pos(spot[0])
	var b := city.node_pos(spot[1])
	var dir := (b - a).normalized()
	var pos := markers[i].global_position
	slots[i][k] = null
	game.unpark_car(d, Transform3D(Basis.looking_at(dir, Vector3.UP), Vector3(pos.x, 0.6, pos.z)))
	_used[i] = true  # çıkar çıkmaz geri konmasın
	print("[garaj] %d. garajdan cikti: %s" % [i, d.tur])
	return true


func slot_text(d: Variant) -> String:
	if d == null:
		return "boş"
	var t := "Polis aracı" if bool(d.polis) else String(Vehicle.TYPES.get(d.tur, Vehicle.TYPES.sedan).name)
	var dmg := roundi(100.0 - float(d.can))
	return t + Tuning.short_text(d.get("mod", {})) + ("   (hasar %%%d)" % dmg if dmg > 0 else "") + ("   (lastik patlak)" if int(d.get("lastik", 0)) != 0 else "")


func panel_text() -> String:
	var lines := "GARAJ  ·  %s\n" % name_of(open)
	if game.wanted.stars > 0:
		return lines + "\nAranırken garaj kapalı.\nÖnce polisi atlat."
	for k in SLOTS:
		lines += "\n%d   %s" % [k + 1, slot_text(slots[open][k])]
	lines += "\n\nAracı çıkarmak için numaraya bas.\nAraç koymak için araçla işaretin içine yavaşça gir."
	return lines


func get_state() -> Array:
	return slots.duplicate(true)


func set_state(a: Array) -> void:
	reset()
	for i in mini(a.size(), slots.size()):
		var row: Array = a[i]
		for k in mini(row.size(), SLOTS):
			slots[i][k] = row[k]
