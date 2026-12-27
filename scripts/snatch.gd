class_name Snatch
extends Node
## Kapkaç olayı: gündüz ve akşam, ara sıra yakınlardaki bir yayanın çantası çalınır. Kurban el sallayıp
## bağırır, kapkaççı kaldırımlarda köşeden köşeye, kovalayandan uzaklaşarak koşar (oyuncudan biraz yavaş).
## Yaya yetişirsen yere yatırırsın; araçla çarpmak ya da ateş etmek de onu durdurur (bunlar aranma getirmez).
## Düşen çantayı al: sahibine götürürsen ödül, G'ye basıp kendine saklarsan içindeki para senin ama 1 yıldız.

const COLOR := Color(1.0, 0.45, 0.75)
const OWNER_COLOR := Color(0.45, 0.85, 1.0)
const FIRST_WAIT := 70.0
const WAIT_MIN := 150.0
const WAIT_MAX := 280.0
const CHASE_TIME := 60.0
const RETURN_TIME := 120.0
const ESCAPE_DIST := 150.0
const TACKLE_DIST := 1.4
const REWARD := 300
const CAUGHT_GRACE := 2.5    # sn: hırsız durduktan sonra gelen mermiler (seri atışın devamı) suç sayılmaz
const HOURS := Vector2(7.0, 23.0)

var game: Game
var active := false
var state := "idle"               # idle / chase / bag / carry
var objective := ""
var time_left := -1.0
var wait := FIRST_WAIT
var victim: Pedestrian
var thief: Pedestrian
var bag: Node3D
var cash := 0
var last_end := ""                 # testler için: iade / sakla / kacti / ...
var _labels := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func _me() -> Node3D:
	if is_instance_valid(game.player):
		return game.player
	return game.walker


func _blocked() -> bool:
	var h := game.daynight.hours
	return game.story.active or game.club.active or h < HOURS.x or h > HOURS.y or game.wanted.stars > 0 or game.missions.active or game.race.active \
		or game.vigilante.active or game.fire.active or (game.heist and game.heist.active) or (game.derby and game.derby.active) or (game.haul and game.haul.active) or (game.prison and game.prison.active) or (game.football and game.football.active) or (game.lunapark and game.lunapark.active) or (game.metro and game.metro.busy()) or game.bounty.active or game.smuggling.active or game.taxi.carrying or (game.cash_van and game.cash_van.state == "stopped")


func _physics_process(delta: float) -> void:
	if game.game_state != "play":
		return
	var me := _me()
	if not is_instance_valid(me):
		return
	match state:
		"idle":
			wait -= delta
			if wait <= 0.0:
				if _blocked() or not start():
					wait = 15.0
		"chase":
			_chase(me, delta)
		"bag":
			_bag(me, delta)
		"carry":
			_carry(me, delta)


## Oyuncudan 20-60 m ötedeki bir yayayı kurban seçer; kapkaççı yanında belirip kaçar.
func start() -> bool:
	var me := _me()
	var pick: Pedestrian = null
	for p in game.peds.peds:
		if not is_instance_valid(p) or p.is_down or p.is_destroyed or p.hailing or p.walk_to != Vector3.INF:
			continue
		var d := p.global_position.distance_to(me.global_position)
		if d > 20.0 and d < 60.0:
			pick = p
			break
	if pick == null:  # yakında yaya yok (kontenjan uzakta dolmuş olabilir): kurbanı olay getirir
		pick = game.peds.spawn_near(me.global_position, 25.0, 58.0)
	if pick == null:
		return false
	victim = pick
	game.peds.peds.erase(victim)  # yönetici uzaklaşınca silmesin
	var away := _sidewalk_dir(victim.global_position, me.global_position)
	thief = game.peds.make_passenger(victim.global_position + away * 1.5 + Vector3.UP * 0.1)
	thief.set_meta("thief", true)
	thief.thief_run = true
	thief.chaser = me
	victim.hailing = true
	victim.hail_face = away
	cash = _rng.randi_range(3, 6) * 100
	_label(victim, "Hırsız! Çantam!", Color(1.0, 0.4, 0.35))
	_attach_bag(thief)
	state = "chase"
	active = true
	time_left = CHASE_TIME
	objective = "KAPKAÇ  ·  hırsızı yakala"
	game.hud.show_message("Kapkaç! Bir yayanın çantası çalındı: hırsızı yakala (yaya yetiş, araçla çarp ya da vur).")
	Sfx.play("mission_start", Vector3.INF, -6.0)
	print("[kapkac] basladi")
	return true


## Kaçan ya da az önce durdurulmuş kapkaççı mı? Ona isabet suç sayılmaz ve onu öldürmez.
static func is_thief(n: Node) -> bool:
	if n is Pedestrian and (n as Pedestrian).thief_run:
		return true
	return n.has_meta("caught_until") and Engine.get_physics_frames() < int(n.get_meta("caught_until"))


## Kaldırım boyunca, oyuncudan uzaklaşan yön (hırsız kurbanın yanında bu yönde belirir).
func _sidewalk_dir(p: Vector3, from: Vector3) -> Vector3:
	var cx := (floorf(p.x / City.BLOCK) + 0.5) * City.BLOCK
	var cz := (floorf(p.z / City.BLOCK) + 0.5) * City.BLOCK
	var t := Vector3(0, 0, 1) if absf(p.x - cx) > absf(p.z - cz) else Vector3(1, 0, 0)
	return t if (p - from).dot(t) >= 0.0 else -t


func _chase(me: Node3D, delta: float) -> void:
	if not is_instance_valid(thief):
		end("Hırsız ortadan kayboldu.", "kayip")
		return
	thief.chaser = me
	if is_instance_valid(game.walker) and me == game.walker and not thief.is_down \
			and game.walker.global_position.distance_to(thief.global_position) < TACKLE_DIST:
		thief.surrender()
		game.hud.show_message("Hırsızı yere yatırdın!")
	if thief.is_down or thief.is_destroyed:
		_drop()
		return
	time_left -= delta
	if time_left <= 0.0 or thief.global_position.distance_to(me.global_position) > ESCAPE_DIST:
		end("Hırsız kaçtı.", "kacti")


## Hırsız durdu: çanta yere düşer, hırsız kalkınca sıradan yaya gibi uzaklaşır.
func _drop() -> void:
	var p := thief.global_position
	thief.thief_run = false
	thief.remove_meta("thief")
	thief.set_meta("caught_until", Engine.get_physics_frames() + int(CAUGHT_GRACE * Engine.physics_ticks_per_second))
	var held := thief.get_node_or_null("canta")
	if held:
		held.queue_free()
	thief.surrender(6.0)
	game.peds.adopt(thief)
	thief = null
	bag = _make_bag()
	game.add_child(bag)
	bag.global_position = Vector3(p.x, City.CURB_H if _on_curb(p) else 0.02, p.z) + Vector3(0.6, 0, 0.3)
	state = "bag"
	time_left = RETURN_TIME
	objective = "KAPKAÇ  ·  çantayı al"
	game.hud.show_message("Hırsız durdu, çantayı düşürdü!")
	print("[kapkac] hirsiz durdu")


func _on_curb(p: Vector3) -> bool:
	var fx := fposmod(p.x, City.BLOCK)
	var fz := fposmod(p.z, City.BLOCK)
	var h := City.ROAD_W * 0.5
	return fx > h and fx < City.BLOCK - h and fz > h and fz < City.BLOCK - h


func _bag(me: Node3D, delta: float) -> void:
	bag.rotate_y(delta * 2.0)
	time_left -= delta
	if time_left <= 0.0 or not _victim_ok():
		end("Çantanın sahibi gitti." if time_left <= 0.0 else "Çantanın sahibi yaralandı.", "sure")
		return
	var reach := 3.2 if me is Vehicle else 1.8
	var d := Vector2(bag.global_position.x - me.global_position.x, bag.global_position.z - me.global_position.z).length()
	if d < reach:
		bag.queue_free()
		bag = null
		state = "carry"
		objective = "KAPKAÇ  ·  çantayı sahibine götür (%s)  ·  G: kendine sakla" % Economy.fmt(REWARD)
		game.hud.show_message("Çanta sende. Sahibine götür ya da G ile kendine sakla (1 yıldız).")
		Sfx.play("money", Vector3.INF, -4.0)


func _carry(me: Node3D, delta: float) -> void:
	time_left -= delta
	if not _victim_ok():
		end("Çantanın sahibi yaralandı.", "kurban")
		return
	if time_left <= 0.0:
		end("Çantanın sahibi beklemekten vazgeçip gitti.", "sure")
		return
	if Input.is_action_just_pressed("vigilante"):
		_keep()
		return
	var d := Vector2(victim.global_position.x - me.global_position.x, victim.global_position.z - me.global_position.z).length()
	var ok := d < 2.2 if me is OnFoot else (d < 5.0 and absf((me as Vehicle).forward_speed) < 4.0)
	if ok:
		_return_bag()


func _victim_ok() -> bool:
	return is_instance_valid(victim) and not victim.is_destroyed


func _return_bag() -> void:
	game.economy.add(REWARD)
	game.stats["kapkac_iade"] = int(game.stats.get("kapkac_iade", 0)) + 1
	game.stats["kapkac_kazanc"] = int(game.stats.get("kapkac_kazanc", 0)) + REWARD
	_label(victim, "Çok teşekkürler!", Color(0.5, 1.0, 0.55))
	game.hud.flash_big("ÇANTA SAHİBİNDE", OWNER_COLOR, 1.2)
	Sfx.play("mission_pass", Vector3.INF, -4.0)
	end("Çantayı sahibine verdin: +%s" % Economy.fmt(REWARD), "iade", 2.5)


func _keep() -> void:
	game.economy.add(cash)
	game.stats["kapkac_sakla"] = int(game.stats.get("kapkac_sakla", 0)) + 1
	game.stats["kapkac_kazanc"] = int(game.stats.get("kapkac_kazanc", 0)) + cash
	game.wanted.add_heat(maxf(WantedSystem.HEAT_FOR_STAR[1] - game.wanted.heat, 0.2), "Çalıntı çantayı kendine sakladın!")
	_label(victim, "Polis! Polis!", Color(1.0, 0.4, 0.35))
	victim.flee(_me().global_position, 6.0)
	end("Çantadaki para senin: +%s" % Economy.fmt(cash), "sakla", 2.5)


## Olayı bitirir: kurban ve hırsız sıradan yaya olur, yerdeki çanta kalkar.
func end(msg: String, why: String, label_secs := 0.0) -> void:
	last_end = why
	if msg != "":
		game.hud.show_message(msg)
	print("[kapkac] bitti: %s" % why)
	if is_instance_valid(thief):
		thief.thief_run = false
		if thief.has_meta("thief"):
			thief.remove_meta("thief")
		var held := thief.get_node_or_null("canta")
		if held:
			held.queue_free()
		game.peds.adopt(thief)
	if is_instance_valid(victim):
		var hl: Node = _labels.get(victim)
		if hl and label_secs > 0.0:
			var tw := hl.create_tween()
			tw.tween_interval(label_secs)
			tw.tween_callback(hl.queue_free)
		elif hl:
			hl.queue_free()
		if victim.hailing:
			game.peds.adopt(victim)
		elif not game.peds.peds.has(victim):
			game.peds.peds.append(victim)
	if is_instance_valid(bag):
		bag.queue_free()
	_labels.clear()
	thief = null
	victim = null
	bag = null
	state = "idle"
	active = false
	time_left = -1.0
	objective = ""
	wait = _rng.randf_range(WAIT_MIN, WAIT_MAX)


func reset() -> void:
	if state != "idle":
		end("", "sifir")
	wait = FIRST_WAIT


func blips() -> Array:
	var out := []
	match state:
		"chase":
			if is_instance_valid(thief):
				out.append([thief.global_position, COLOR, 8.0, true])
		"bag":
			if is_instance_valid(bag):
				out.append([bag.global_position, COLOR, 8.0, true])
		"carry":
			if is_instance_valid(victim):
				out.append([victim.global_position, OWNER_COLOR, 8.0, true])
	return out


func _label(p: Node3D, text: String, col: Color) -> void:
	var old: Node = _labels.get(p)
	if old and is_instance_valid(old):
		old.queue_free()
	var l := Label3D.new()
	l.text = text
	l.font_size = 72
	l.outline_size = 16
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.007
	l.position = Vector3(0, 2.5, 0)
	p.add_child(l)
	_labels[p] = l


func _attach_bag(p: Node3D) -> void:
	var b := _bag_model(0.55)
	b.name = "canta"
	b.position = Vector3(0.32, 0.75, 0.05)
	p.add_child(b)


func _make_bag() -> Node3D:
	var root := Node3D.new()
	var m := _bag_model(0.8)
	root.add_child(m)
	var light := OmniLight3D.new()
	light.light_color = COLOR
	light.light_energy = 1.6
	light.omni_range = 3.5
	light.position = Vector3(0, 0.8, 0)
	root.add_child(light)
	return root


func _bag_model(s: float) -> Node3D:
	var m: Node3D = BuildingKit.spawn("para_cantasi") if BuildingKit.available() else null
	if m == null:
		m = Node3D.new()
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.6, 0.34, 0.34)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.15, 0.3)
		bm.material = mat
		mi.mesh = bm
		mi.position.y = 0.17
		m.add_child(mi)
	m.scale = Vector3.ONE * s
	return m
