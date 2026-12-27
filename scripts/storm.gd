class_name Storm
extends Node3D
## Fırtına Avcısı: Poyraz Yolu'nda gezen hortum (Tornado) ve onu kovalayan av görevi.
##  - Sağanakta kıtada dolaşırken kendiliğinden iner (bazen Mercan açığında su hortumu olarak).
##  - Mercan çıkışındaki fırtına istasyonundan av başlatılır: arabana ölçüm takımı takılır, süre dolana
##    kadar hortuma yaklaş, yoluna sensör bırak, fotoğrafını çek. Veri puanı madalyayı belirler; her
##    madalya bir üst gücü (F1..F5) açar.
##  - Hortum araçları, yayaları ve oyuncuyu çeker, merkezinde havaya kaldırıp savurur. Tek başına öldürmez:
##    savrulan oyuncunun canı bir alt sınırın altına inmez.
## Hortum yereldir: online oyunda ötekilerin araçlarına dokunmaz.

const COLOR := Color(0.55, 0.85, 0.78)
const STATION := Vector3(2690.0, 0.0, 438.5)
const START := Vector3(2676.5, 0.0, 436.0)
const HUNT_TIME := 150.0
const SENSORS := 4
const SENSOR_PTS := 250.0
const FLIGHT_PTS := 150.0
const NEAR_PTS := 16.0                 # çekirdeğin dibinde saniyedeki veri
const NEAR_R := 105.0                  # veri bu uzaklıktan toplanmaya başlar
const PHOTO_PTS := 160.0
const PHOTO_R := 260.0
const MEDALS := [1500, 1000, 550]      # altın, gümüş, bronz (veri puanı)
const NAMES := ["ALTIN", "GÜMÜŞ", "BRONZ"]
const MEDAL_COL := [Color(1.0, 0.82, 0.25), Color(0.82, 0.87, 0.93), Color(0.88, 0.58, 0.34)]
const PRIZE := [900, 500, 300]         # ilk kez alınan madalya (güçle çarpılır)
const AGAIN := 120                     # yeniden kazanınca (güçle çarpılır)
const WILD_PHOTO := 200
const FLOOR := 12.0                    # savrulan oyuncunun ve aracının canı bunun altına inmez

static var dark := 0.0                 # hortumun yakınında göğün kararması (DayNightCycle okur)

var game: Game
var poyraz: Poyraz
var funnel: Tornado
var prompt := ""
var active := false
var objective := ""
var time_left := -1.0
var level := 1
var data := 0.0
var hits := 0
var left := SENSORS
var sensors: Array[Node3D] = []
var best: Array[int] = [0, 0, 0, 0, 0]
var medal: Array[int] = [3, 3, 3, 3, 3]
var wild := true                       # kendiliğinden çıkabilir (testlerde kapalı)
var wait := 40.0                       # sağanakta sıradaki hortuma kalan süre
var _car: Vehicle                      # ölçüm takımı takılı araç
var _choice := 1
var _snapped := {}                     # bu hortumda çekilen fotoğrafın puanı
var _guard: Vehicle                    # savrulan oyuncu aracı
var _guard_t := 0.0
var _flying := false
var _tossed := {}                      # araç kimliği -> son savrulma anı
var _thrown_t := -999.0
var _t := 0.0
var _mark: WorldMarker
var _cross: WorldMarker
var _cross_t := 0.0
var _cross_at := Vector3.ZERO
var _roar: AudioStreamPlayer3D
var _dome: Node3D
var _told := false
var _pop := ""                         # ortada kısa süre görünen yazı
var _pop_col := COLOR
var _pop_t := 0.0
var _layer: CanvasLayer
var _gauge: Gauge


func _ready() -> void:
	wild = not game.test_mode
	funnel = Tornado.new()
	add_child(funnel)
	_mark = _marker("FIRTINA İSTASYONU", START, 9.0)
	_cross = _marker("GEÇECEĞİ YER", START, 26.0)
	_cross.set_color(Color(1.0, 0.62, 0.2))
	_cross.visible = false
	_roar = AudioStreamPlayer3D.new()
	_roar.bus = "SFX"
	_roar.unit_size = 26.0
	_roar.max_distance = 520.0
	_roar.attenuation_filter_cutoff_hz = 7000.0
	if Sfx.inst != null and Sfx.inst.lib.has("tornado"):
		_roar.stream = Sfx.inst.lib["tornado"][0]
	add_child(_roar)
	_layer = CanvasLayer.new()
	_layer.layer = 3
	add_child(_layer)
	_gauge = Gauge.new()
	_gauge.s = self
	_gauge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_gauge)
	_build_station()


func _marker(text: String, p: Vector3, h: float) -> WorldMarker:
	var m := WorldMarker.new()
	m.color = COLOR
	m.height = h
	m.radius = 1.3
	m.label = text
	m.label_size = 0.018
	m.position = p + Vector3.UP * 0.06
	add_child(m)
	return m


## Oynanabilecek en yüksek güç: her madalya bir üstünü açar.
func open_level() -> int:
	for i in 5:
		if medal[i] >= 3:
			return i + 1
	return 5


static func fits(car: Vehicle) -> bool:
	return is_instance_valid(car) and car.boat == null and car.air == null and car.moto == null and not car.is_destroyed


# ---------------------------------------------------------------- av

func begin(n: int) -> bool:
	if active:
		return false
	var why := game.sea.busy()
	if why == "" and not fits(game.player):
		why = "Ölçüm takımı için dört tekerli bir arabayla gel."
	if why != "":
		game.hud.show_message(why)
		return false
	level = clampi(n, 1, open_level())
	_choice = level
	active = true
	data = 0.0
	hits = 0
	left = SENSORS
	time_left = HUNT_TIME
	_snapped.clear()
	_cross_t = 0.0
	_equip(game.player)
	# batıya, istasyona doğru gelir
	funnel.start("yol", level, HUNT_TIME, 2.0 * 420.0 - 235.0)
	if not game.online.active:
		game.weather.set_state("saganak", false, 6.0)
	Sfx.play("storm_siren", Vector3.INF, -8.0)
	game.hud.flash_big("HORTUM  F%d" % level, COLOR, 2.0)
	if not _told:
		_told = true
		game.hud.show_message("Hortuma yaklaştıkça veri akar. Turuncu işarete sensör bırak (E), fotoğrafını çek (K), merkezinden uzak dur!")
	else:
		game.hud.show_message("Hortum indi: turuncu işaret yolu nerede keseceğini gösterir.")
	print("[firtina] av basladi F%d" % level)
	return true


func cancel(why: String) -> void:
	if not active:
		return
	_end()
	funnel.stop()
	if why != "":
		game.hud.show_message(why)
	print("[firtina] av bitti: %s" % why)


func _say(text: String, col: Color) -> void:
	_pop = text
	_pop_col = col
	_pop_t = 1.8


func _end() -> void:
	active = false
	objective = ""
	time_left = -1.0
	_cross.visible = false
	for s in sensors:
		s.queue_free()
	sensors.clear()
	_strip()


func rank(v: float) -> int:
	for k in 3:
		if v >= float(MEDALS[k]):
			return k
	return 3


func _finish() -> void:
	var v := roundi(data)
	var r := rank(data)
	var i := level - 1
	var record := v > best[i]
	var pay := 0
	if r < medal[i]:
		for k in range(r, medal[i]):
			pay += int(PRIZE[k]) * level if k < 3 else 0
		medal[i] = r
	elif r < 3:
		pay = AGAIN * level
	if record:
		best[i] = v
	_end()
	funnel.stop()
	if pay > 0:
		_earn(pay)
	game.stats["firtina_av"] = int(game.stats.get("firtina_av", 0)) + 1
	game.stats["firtina_altin"] = medal.count(0)
	game.life.fun(12.0)
	if r < 3:
		game.hud.flash_big("%s MADALYA   %s veri" % [NAMES[r], Ski.num(v)], MEDAL_COL[r], 2.6)
		Sfx.play("mission_pass", Vector3.INF, -3.0)
	else:
		game.hud.flash_big("HORTUM DAĞILDI", COLOR, 2.0)
	var goal := "" if r == 0 else "   %s için: %s veri" % [String(NAMES[r - 1]).to_lower().capitalize(), Ski.num(int(MEDALS[r - 1]))]
	game.hud.show_message("%s%s veri topladın.%s%s" % ["Yeni rekor! " if record and r < 3 else "", Ski.num(v), " +%s" % Economy.fmt(pay) if pay > 0 else "", goal])
	print("[firtina] bitti F%d veri %d madalya %d" % [level, v, r])
	_choice = mini(level + 1, open_level()) if r < 3 else level
	game.saves.autosave()


func _earn(n: int) -> void:
	game.economy.add(n)
	game.stats["firtina_kazanc"] = int(game.stats.get("firtina_kazanc", 0)) + n


func _hunt(delta: float) -> void:
	if not is_instance_valid(_car) or _car.is_destroyed:
		cancel("Ölçüm aracı gitti: av bitti.")
		return
	if game.story.active or game.missions.active or game.heist.active or game.derby.active:
		cancel("")
		return
	if Input.is_action_just_pressed("cancel_mission"):
		cancel("Avı bıraktın.")
		return
	time_left -= delta
	if time_left <= 0.0:
		_finish()
		return
	var d := funnel.flat_dist(_car.global_position)
	if funnel.strength > 0.5 and d < NEAR_R:
		data += NEAR_PTS * pow(1.0 - clampf((d - funnel.core) / (NEAR_R - funnel.core), 0.0, 1.0), 2.0) * delta
	for s in sensors:
		if not s.has_meta("bitti") and funnel.flat_dist(s.global_position) < funnel.core + 5.0 and funnel.strength > 0.5:
			s.set_meta("bitti", true)
			hits += 1
			data += SENSOR_PTS
			Sfx.play("checkpoint", Vector3.INF, -3.0, 1.2)
			_say("SENSÖR ÖLÇTÜ   +%d" % int(SENSOR_PTS), COLOR)
			var tw := s.create_tween()
			tw.tween_property(s, "global_position", s.global_position + Vector3(6, 26, 4), 1.1)
			tw.parallel().tween_property(s, "rotation", Vector3(9, 14, 7), 1.1)
			tw.tween_property(s, "visible", false, 0.0)
	objective = "Hortum F%d  ·  %s" % [level, "uzaklaş!" if d < funnel.core * 2.6 else ("veri akıyor" if d < NEAR_R else "yaklaş: %d m" % roundi(d))]
	# yolu keseceği yer
	_cross_t -= delta
	var gone := _cross_at.z - (funnel.time - _cross_at.y)
	if _cross_t <= 0.0 or gone < 0.0:
		_cross_t = 6.0 if _cross_at.z > 0.0 else 1.0
		var c := funnel.next_crossing(26.0)
		_cross_t = maxf(c.z, 1.0)
		_cross_at = Vector3(c.x, funnel.time, c.z)
		_cross.global_position = Vector3(c.x, 0.08, c.y)
	_cross.visible = funnel.menacing() and _cross_at.z > 0.0
	if game.in_car() and game.player == _car:
		if left > 0 and _car.grounded_wheels > 1:
			prompt = "E: Sensör bırak (%d)" % left
			if poyraz.pressed():
				_drop()


## Arabanın arkasına, yere sensör bırakır.
func _drop() -> void:
	left -= 1
	var back := _car.global_basis.z
	back.y = 0.0
	var p := _car.global_position + back.normalized() * (float(_car.spec.len) * 0.5 + 0.9)
	p.y = Lands.ground_y(p.x, p.z)
	var n := _mesh([["cyl", Vector3(0, 0.08, 0), Vector3(1.1, 0.16, 1.1), Color(0.16, 0.17, 0.18)], ["cone", Vector3(0, 0.42, 0), Vector3(0.9, 0.55, 0.9), Color(0.95, 0.45, 0.1)],
		["cyl", Vector3(0, 0.62, 0), Vector3(0.5, 0.1, 0.5), Color(0.95, 0.95, 0.92)], ["cyl", Vector3(0, 1.0, 0), Vector3(0.05, 0.8, 0.05), Color(0.7, 0.72, 0.75)], ["ball", Vector3(0, 1.42, 0), Vector3(0.16, 0.16, 0.16), Color(1.0, 0.2, 0.12)]])
	add_child(n)
	n.global_position = p
	sensors.append(n)
	Sfx.play("ski_clip", p, 0.0, 0.8)
	print("[firtina] sensor %s" % p)


# ---------------------------------------------------------------- ölçüm takımı

## Tavana radar kubbesi, rüzgârölçer ve turuncu tepe lambası.
func _equip(car: Vehicle) -> void:
	_car = car
	car.set_meta("firtina_korumali", car.protected)
	car.protected = true
	var n := _mesh([["box", Vector3(0, 0.05, 0), Vector3(1.25, 0.07, 1.3), Color(0.14, 0.15, 0.16)], ["cyl", Vector3(0, 0.16, 0.25), Vector3(0.62, 0.16, 0.62), Color(0.75, 0.77, 0.78)],
		["ball", Vector3(0, 0.36, 0.25), Vector3(0.66, 0.6, 0.66), Color(0.94, 0.95, 0.95)], ["box", Vector3(0, 0.15, -0.42), Vector3(1.05, 0.14, 0.2), Color(1.0, 0.5, 0.08)],
		["cyl", Vector3(0.5, 0.55, 0.5), Vector3(0.05, 1.0, 0.05), Color(0.7, 0.72, 0.75)], ["box", Vector3(0.5, 1.06, 0.5), Vector3(0.5, 0.05, 0.07), Color(0.9, 0.35, 0.1)]])
	n.name = "Olcum"
	n.position = CarSurf.stand_spot(car)
	car.add_child(n)


func _strip() -> void:
	if is_instance_valid(_car):
		_car.protected = bool(_car.get_meta("firtina_korumali", false))
		_car.remove_meta("firtina_korumali")
		var n := _car.get_node_or_null("Olcum")
		if n != null:
			_car.remove_child(n)
			n.queue_free()
	_car = null


# ---------------------------------------------------------------- fotoğraf

## Kamera hortumu görüyorsa fotoğrafın adını döndürür ve değerini verir; görmüyorsa "".
func snap(cam: Camera3D) -> String:
	if cam == null or not funnel.alive() or funnel.strength < 0.5:
		return ""
	var d := funnel.flat_dist(cam.global_position)
	if d > PHOTO_R:
		return ""
	var at := cam.global_transform.affine_inverse() * (funnel.global_position + Vector3.UP * clampf(d * 0.25, 6.0, 40.0))
	var off := absf(atan2(at.x, -at.z)) / (deg_to_rad(cam.fov) * 0.5)
	if at.z > 0.0 or off > 1.1:
		return ""
	var name_ := "%s F%d, %d m" % ["Su hortumu" if funnel.place == "deniz" else "Hortum", funnel.level, roundi(d)]
	var worth := roundf(PHOTO_PTS * (1.0 - 0.75 * smoothstep(30.0, PHOTO_R, d)) * (1.0 - 0.35 * clampf(off, 0.0, 1.0)))
	var old: float = _snapped.get("puan", 0.0)
	if worth <= old + 1.0:
		return name_
	_snapped["puan"] = worth
	if old == 0.0:
		game.stats["hortum_foto"] = int(game.stats.get("hortum_foto", 0)) + 1
	if active:
		data += worth - old
		game.hud.show_message("Hortum fotoğrafı: +%d veri" % int(worth - old))
	elif old == 0.0:
		_earn(WILD_PHOTO)
		game.hud.show_message("Hortumun fotoğrafını gazeteye sattın: +%s" % Economy.fmt(WILD_PHOTO))
	return name_


## Arabadan da fotoğraf çekilebilen an (PhotoHunt sorar).
func in_sight() -> bool:
	var me := game.current_target()
	return funnel.alive() and is_instance_valid(me) and funnel.flat_dist(me.global_position) < PHOTO_R


# ---------------------------------------------------------------- kendiliğinden çıkan hortum

func _scripted() -> bool:
	return game.haul.active or game.prison.active or game.football.active or game.lunapark.active or game.story.active or game.heist.active or game.derby.active or game.missions.active or game.race.active or game.air.job() != null or game.metro.busy()


func _wild(delta: float) -> void:
	if funnel.alive() or not wild or active or game.game_state != "play" or _scripted():
		return
	var me := game.current_target()
	if not is_instance_valid(me) or Weather.rain < 0.75 or poyraz.busy() or poyraz.caves.here >= 0:
		return
	var p := me.global_position
	var sea := p.x > City.MID_SEA + 60.0 and p.x < 32.0 * City.BLOCK
	if (not sea and (p.x < 36.0 * City.BLOCK or p.x > 48.5 * City.BLOCK)) or p.z < 40.0 or p.z > 900.0:
		return
	wait -= delta
	if wait > 0.0:
		return
	wait = randf_range(110.0, 240.0)
	var n := [1, 1, 2, 2, 3][randi() % 5] as int
	for k in 30:
		funnel.start("deniz" if sea else "yol", n, 95.0)
		if funnel.flat_dist(p) > 130.0:
			break
	_snapped.clear()
	game.stats["hortum"] = int(game.stats.get("hortum", 0)) + 1
	Sfx.play("storm_siren", Vector3.INF, -10.0)
	game.hud.show_message("Uyarı: %s! Uzak dur ya da fotoğrafını çek (K)." % ("Mercan açığında su hortumu" if sea else "Poyraz Yolu'nda hortum"))
	print("[firtina] kendiliginden F%d %s" % [n, funnel.place])


# ---------------------------------------------------------------- savurma

## Bu araç az önce hortumla savruldu mu (çarpması suç ve kavga sayılmaz)?
func tossed(v: Vehicle) -> bool:
	return v != null and _t - float(_tossed.get(v.get_instance_id(), -99.0)) < 4.0


func _blow(delta: float) -> void:
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v == null or v.remote or v.freeze:
			continue
		var r := funnel.flat_dist(v.global_position)
		if r >= funnel.reach:
			continue
		var a := funnel.push(v.global_position, v.linear_velocity) * clampf(sqrt(1300.0 / v.mass), 0.5, 1.15)
		if a.length() < 0.4:
			continue
		v.sleeping = false
		v.apply_central_force(a * v.mass)
		if r < funnel.core * 2.2:
			_tossed[v.get_instance_id()] = _t
			if v.angular_velocity.length() < 3.5 and r < funnel.core * 1.6:
				v.apply_torque(Vector3(sin(_t * 2.1), 1.4, cos(_t * 1.7)) * v.mass * 3.2)
			if v == game.player:
				_protect(v)
	_blow_walker(delta)
	for p: Pedestrian in game.peds.peds:
		if not is_instance_valid(p) or p.is_destroyed:
			continue
		var r := funnel.flat_dist(p.global_position)
		if r < funnel.core * 1.5 and not p.is_down:
			p.tumble(null, funnel.air(p.global_position) * 0.4 + Vector3.UP * 8.0, 10.0)
		elif r < funnel.reach and not p.is_down and fmod(_t, 1.0) < delta:
			p.flee(funnel.global_position, 3.0)


func _protect(v: Vehicle) -> void:
	_thrown_t = _t
	if _guard != v:
		_unguard()
		if v.min_health > 0.0:
			return
		_guard = v
		v.min_health = minf(FLOOR, v.health)
	_guard_t = 3.0


func _unguard() -> void:
	if is_instance_valid(_guard):
		_guard.min_health = 0.0
	_guard = null


func _blow_walker(delta: float) -> void:
	var w := game.walker
	if not is_instance_valid(w) or w.is_destroyed:
		return
	var p := w.global_position
	var r := funnel.flat_dist(p)
	w.wind = Vector3.ZERO
	if r >= funnel.reach or poyraz.busy() or w.swimming or w.diving or w.in_car_anim() or (w.surf and w.surf.riding()):
		return
	var a := funnel.air(p)
	if w.sky:
		w.velocity += funnel.push(p, w.velocity) * delta
		if r < funnel.core * 2.2:
			w.fall_floor = FLOOR
			_thrown_t = _t
	elif r < funnel.core * 1.5 and not w.is_down and not w.skiing and funnel.strength > 0.5:
		w.fall_floor = FLOOR
		_thrown_t = _t
		w.skydive(a * 0.45 + Vector3.UP * 11.0)
	else:
		w.wind = Vector3(a.x, 0.0, a.z).limit_length(20.0) * 0.32


## Oyuncu (araçla ya da yayan) hortumda yerden kesildi mi: uçuş sayılır, avda veri kazandırır.
func _flight() -> void:
	var up := false
	var me := game.current_target()
	if is_instance_valid(me) and _t - _thrown_t < 1.5:
		var h := me.global_position.y - maxf(Lands.ground_y(me.global_position.x, me.global_position.z), 0.0)
		up = h > (2.6 if not _flying else 1.6)
	if up and not _flying:
		game.stats["hortum_ucus"] = int(game.stats.get("hortum_ucus", 0)) + 1
		_say("HAVALANDIN!", Color(1.0, 0.62, 0.3))
		game.camera.add_shake(0.8)
		if active:
			data += FLIGHT_PTS
			game.hud.show_message("Hortumun içinden ölçüm: +%d veri" % int(FLIGHT_PTS))
	_flying = up


## Savrulan araba yolun dışında mı kaldı (çekici çağrılabilir)?
func stranded() -> bool:
	var c := game.player
	if not fits(c) or _t - _thrown_t > 120.0 or c.linear_velocity.length() > 4.0:
		return false
	var p := c.global_position
	if c.grounded_wheels > 2 and absf(p.z - Tornado.ROAD_Z) < 6.0 and _t - _thrown_t > 2.0:
		_thrown_t = -999.0   # kendi yola döndü
		return false
	return p.x > 38.0 * City.BLOCK and p.x < 46.0 * City.BLOCK and absf(p.z - Tornado.ROAD_Z) > 7.6 and p.z > 200.0 and p.z < 640.0


func _tow() -> void:
	var c := game.player
	var x := clampf(c.global_position.x, 38.0 * City.BLOCK + 12.0, 46.0 * City.BLOCK - 12.0)
	var east := funnel.global_position.x > x if funnel.alive() else true
	c.place(Transform3D(Basis.looking_at(Vector3.RIGHT if east else Vector3.LEFT, Vector3.UP), Vector3(x, 0.9, Tornado.ROAD_Z + (City.LANE if east else -City.LANE))))
	_thrown_t = -999.0
	game.hud.show_message("Çekici arabanı yola koydu.")


# ---------------------------------------------------------------- akış

func _physics_process(delta: float) -> void:
	_t += delta
	prompt = ""
	var playing := game.game_state == "play"
	if funnel.alive():
		if playing:
			_blow(delta)
		if not active and _scripted():
			funnel.stop()
	elif is_instance_valid(game.walker):
		game.walker.wind = Vector3.ZERO
	if is_instance_valid(_guard):
		_guard_t -= delta if _guard.grounded_wheels > 0 or not fits(_guard) or _guard.linear_velocity.length() < 1.0 else 0.0
		if _guard_t <= 0.0 or _guard.is_destroyed:
			_unguard()
	if is_instance_valid(game.walker) and game.walker.fall_floor > 0.0 and _t - _thrown_t > 3.0 and not game.walker.sky and not game.walker.is_down:
		game.walker.fall_floor = 0.0
	_flight()
	if active:
		_hunt(delta)
	else:
		_wild(delta)
		_offer(playing)
	if playing and stranded():
		prompt = "R: Çekici çağır" + ("   ·   " + prompt if prompt != "" else "")
		if Input.is_action_just_pressed("reset_car"):
			_tow()
	_mark.visible = not active


func _offer(playing: bool) -> void:
	var me := game.current_target()
	if not playing or not is_instance_valid(me) or Vector2(me.global_position.x - START.x, me.global_position.z - START.z).length() > (5.0 if game.in_car() else 3.0) or absf(me.global_position.y) > 3.0:
		return
	if not fits(game.player):
		prompt = "Fırtına avı: dört tekerli bir arabayla gel"
		return
	if game.player.linear_velocity.length() > 5.0:
		return
	var top := open_level()
	_choice = clampi(_choice, 1, top)
	for k in top:
		if Input.is_physical_key_pressed((KEY_1 + k) as Key):
			_choice = k + 1
	var b := best[_choice - 1]
	prompt = "E: Fırtına avı F%d%s%s" % [_choice, "  (rekor %s)" % Ski.num(b) if b > 0 else "", "   ·   1-%d: güç seç" % top if top > 1 else ""]
	if poyraz.pressed():
		begin(_choice)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var d := funnel.flat_dist(cam.global_position) if cam != null and funnel.alive() else 9999.0
	dark = lerpf(dark, funnel.strength * (1.0 - smoothstep(140.0, 520.0, d)) if funnel.alive() else 0.0, 1.0 - exp(-delta * 1.5))
	_layer.visible = game.hud.visible and game.game_state == "play"
	_pop_t = maxf(_pop_t - delta, 0.0)
	_gauge.visible = active or (funnel.alive() and d < 620.0)
	if _gauge.visible:
		_gauge.queue_redraw()
	_dome.rotation.y += delta * 1.4
	# uğultu ve sarsıntı
	if _roar.stream != null:
		if funnel.alive() != _roar.playing:
			if funnel.alive():
				_roar.play()
			else:
				_roar.stop()
		if funnel.alive():
			_roar.global_position = funnel.global_position + Vector3.UP * 8.0
			_roar.volume_db = lerpf(-40.0, 5.0, sqrt(funnel.strength))
			_roar.pitch_scale = lerpf(1.08, 0.84, (funnel.level - 1) / 4.0)
	if d < funnel.reach and funnel.strength > 0.3 and game.game_state == "play":
		game.camera.add_shake(0.32 * pow(1.0 - d / funnel.reach, 2.0))


## Hortumun çevresinde yeşilimsi, karanlık fırtına ışığı.
static func tint(env: Environment, sun: DirectionalLight3D, sky: ProceduralSkyMaterial) -> void:
	if dark < 0.01:
		return
	var lit := lerpf(1.0, 0.2, DayNightCycle.night)
	var c := Color(0.3, 0.36, 0.33) * lit
	c.a = 1.0
	if env:
		env.fog_light_color = env.fog_light_color.lerp(c, 0.65 * dark)
		env.ambient_light_energy *= 1.0 - 0.2 * dark
	if sun:
		sun.light_energy *= 1.0 - 0.6 * dark
	if sky:
		sky.sky_top_color = sky.sky_top_color.lerp(c * 0.62, 0.75 * dark)
		sky.sky_horizon_color = sky.sky_horizon_color.lerp(c * 1.35, 0.7 * dark)
		sky.ground_horizon_color = sky.sky_horizon_color


# ---------------------------------------------------------------- istasyon

## Küçük parçaları tek ağda birleştirir: [biçim, yer, boyut, renk].
func _mesh(parts: Array) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for q: Array in parts:
		var pm: PrimitiveMesh
		match String(q[0]):
			"box":
				pm = BoxMesh.new()
			"ball":
				var sm := SphereMesh.new()
				sm.radial_segments = 14
				sm.rings = 7
				pm = sm
			_:
				var cm := CylinderMesh.new()
				cm.top_radius = 0.18 if q[0] == "cone" else 0.5
				cm.height = 1.0
				cm.radial_segments = 12
				cm.rings = 1
				pm = cm
		var arr := pm.get_mesh_arrays()
		var size: Vector3 = q[2]
		var first := verts.size()
		for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
			verts.append(v * size + (q[1] as Vector3))
			cols.append(q[3])
		for v: Vector3 in arr[Mesh.ARRAY_NORMAL]:
			norms.append((v / size).normalized())
		for k: int in arr[Mesh.ARRAY_INDEX]:
			idx.append(first + k)
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = norms
	out[Mesh.ARRAY_COLOR] = cols
	out[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.7
	mesh.surface_set_material(0, m)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi


## Mercan çıkışında, yolun güney yanında: römork laboratuvar, dönen radar kubbesi ve ölçüm direği.
func _build_station() -> void:
	var white := Color(0.88, 0.89, 0.87)
	var teal := Color(0.13, 0.42, 0.42)
	var grey := Color(0.5, 0.52, 0.54)
	var darkc := Color(0.13, 0.14, 0.15)
	var parts: Array = [
		["box", Vector3(0, 0.05, 0), Vector3(15.0, 0.1, 8.0), Color(0.56, 0.55, 0.52)],          # beton
		["box", Vector3(0, 1.95, 1.4), Vector3(8.4, 2.6, 2.7), white],                              # römork
		["box", Vector3(0, 1.15, 1.4), Vector3(8.46, 0.5, 2.76), teal],
		["box", Vector3(0, 3.3, 1.4), Vector3(8.7, 0.12, 3.0), grey],
		["box", Vector3(-2.7, 1.6, 0.03), Vector3(0.95, 1.9, 0.06), teal.darkened(0.35)],          # kapı
		["box", Vector3(-2.7, 0.4, -0.45), Vector3(1.3, 0.5, 0.9), grey],
		["box", Vector3(-0.4, 2.35, 0.03), Vector3(1.7, 0.9, 0.06), darkc],                         # pencereler
		["box", Vector3(2.2, 2.35, 0.03), Vector3(1.7, 0.9, 0.06), darkc],
		["box", Vector3(0.9, 3.0, -0.75), Vector3(5.2, 0.07, 1.6), Color(0.95, 0.5, 0.12)],         # gölgelik
		["cyl", Vector3(3.3, 1.55, -1.45), Vector3(0.07, 2.9, 0.07), grey],
		["cyl", Vector3(-1.5, 1.55, -1.45), Vector3(0.07, 2.9, 0.07), grey],
		["box", Vector3(1.6, 0.85, -0.9), Vector3(1.9, 0.08, 0.8), Color(0.45, 0.33, 0.22)],        # masa ve ekranlar
		["box", Vector3(0.8, 0.45, -0.9), Vector3(0.08, 0.8, 0.7), darkc],
		["box", Vector3(2.4, 0.45, -0.9), Vector3(0.08, 0.8, 0.7), darkc],
		["box", Vector3(1.2, 1.15, -0.8), Vector3(0.62, 0.42, 0.06), darkc],
		["box", Vector3(2.0, 1.15, -0.8), Vector3(0.62, 0.42, 0.06), darkc],
		["cyl", Vector3(5.9, 5.0, 1.6), Vector3(0.22, 10.0, 0.22), grey],                            # direk
		["cyl", Vector3(5.9, 0.35, 1.6), Vector3(1.1, 0.5, 1.1), grey.darkened(0.3)],
		["box", Vector3(5.9, 8.4, 1.6), Vector3(1.8, 0.07, 0.07), grey],
		["box", Vector3(5.9, 6.4, 1.6), Vector3(0.07, 0.07, 1.5), grey],
		["ball", Vector3(5.9, 10.1, 1.6), Vector3(0.3, 0.3, 0.3), Color(1.0, 0.16, 0.1)],
		["cyl", Vector3(1.9, 3.7, 1.4), Vector3(1.5, 0.7, 1.5), grey],
	]
	for k in 4:   # tekerler ve sensör yığını
		parts.append(["cyl", Vector3(-1.4 + 0.95 * k if k < 2 else 1.2 + 0.95 * (k - 2), 0.42, 0.25), Vector3(0.72, 0.72, 0.72), darkc])
		parts.append(["cone", Vector3(-6.3 + 1.1 * (k % 2), 0.38, 0.6 + 1.1 * floorf(k / 2.0)), Vector3(0.9, 0.55, 0.9), Color(0.95, 0.45, 0.1)])
	var st := _mesh(parts)
	st.position = STATION
	st.rotation.y = 0.0
	add_child(st)
	_dome = _mesh([["ball", Vector3(0, 0.75, 0), Vector3(2.1, 1.9, 2.1), white], ["box", Vector3(0, 0.75, 0), Vector3(2.16, 0.12, 0.9), teal]])
	_dome.position = STATION + Vector3(1.9, 4.0, 1.4)
	add_child(_dome)
	var sign_ := Label3D.new()
	sign_.text = "POYRAZ FIRTINA İSTASYONU"
	sign_.font = Ui.DAR
	sign_.font_size = 64
	sign_.pixel_size = 0.0095
	sign_.modulate = teal.darkened(0.2)
	sign_.outline_size = 0
	sign_.position = STATION + Vector3(0.4, 1.17, 0.0)
	sign_.rotation.y = PI
	sign_.shaded = true
	sign_.modulate = Color(0.95, 0.95, 0.9)
	add_child(sign_)
	var body := StaticBody3D.new()
	body.position = STATION
	for b: Array in [[Vector3(0, 1.7, 1.4), Vector3(8.4, 3.4, 2.7)], [Vector3(5.9, 5.0, 1.6), Vector3(0.4, 10.0, 0.4)], [Vector3(1.6, 0.5, -0.9), Vector3(1.9, 1.0, 0.8)], [Vector3(0, 0.03, 0), Vector3(15.0, 0.14, 8.0)]]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = b[1]
		cs.shape = bs
		cs.position = b[0]
		body.add_child(cs)
	add_child(body)


# ---------------------------------------------------------------- kayıt, harita

func get_state() -> Dictionary:
	return {"rekor": best.duplicate(), "madalya": medal.duplicate(), "tanitim": _told}


func set_state(d: Dictionary) -> void:
	var b: Array = d.get("rekor", [])
	var m: Array = d.get("madalya", [])
	for i in 5:
		best[i] = maxi(int(b[i]), 0) if i < b.size() else 0
		medal[i] = clampi(int(m[i]), 0, 3) if i < m.size() else 3
	_told = bool(d.get("tanitim", false))
	_choice = open_level()


func reset() -> void:
	if active:
		_end()
	_unguard()
	funnel.stop(true)
	_tossed.clear()
	_thrown_t = -999.0
	_flying = false
	dark = 0.0
	wait = 40.0
	set_state({})


func blips() -> Array:
	var out: Array = []
	if not active:
		out.append([START, COLOR, 6.0, false])
	if funnel.alive():
		out.append([funnel.global_position, Color(1.0, 0.4, 0.3) if fmod(_t, 0.8) < 0.4 else COLOR, 10.0, true])
	if active:
		if _cross.visible:
			out.append([_cross.global_position, Color(1.0, 0.62, 0.2), 7.0, true])
		for s in sensors:
			if not s.has_meta("bitti"):
				out.append([s.global_position, Color(1.0, 0.8, 0.5), 5.0, false])
	return out


## Alttaki gösterge: hortumun yönü ve uzaklığı; avda veri, sensörler ve madalya çizgisi.
class Gauge extends Control:
	var s: Storm

	func _draw() -> void:
		var me := s.game.current_target()
		if not is_instance_valid(me):
			return
		var w := 400.0 if s.active else 220.0
		var h := 74.0 if s.active else 56.0
		var o := Vector2((size.x - w) * 0.5, size.y - 204.0)
		if s._pop_t > 0.0:
			Ui.draw(self, Ui.DAR, Vector2((size.x - Ui.text_w(Ui.DAR, s._pop, 40)) * 0.5, size.y * 0.3), s._pop, 40, Color(s._pop_col, clampf(s._pop_t * 2.5, 0.0, 1.0)), 9)
		var d := s.funnel.flat_dist(me.global_position)
		var hot := s.funnel.alive() and d < s.funnel.core * 2.6
		var col := Ui.KIRMIZI if hot else Storm.COLOR
		draw_rect(Rect2(o, Vector2(w, h)), Color(Ui.ASFALT, 0.82))
		draw_rect(Rect2(o, Vector2(5, h)), col)
		# yön oku: kameranın baktığı yöne göre
		var to := s.funnel.global_position - me.global_position
		var a := atan2(to.x, -to.z) + s.game.camera.yaw
		var c := o + Vector2(36, 28)
		var f := Vector2(sin(a), -cos(a))
		var r := Vector2(-f.y, f.x)
		if s.funnel.alive():
			draw_colored_polygon(PackedVector2Array([c + f * 17.0, c - f * 11.0 + r * 11.0, c - f * 5.0, c - f * 11.0 - r * 11.0]), col)
		var dist := "%d" % roundi(d)
		Ui.draw(self, Ui.DAR, o + Vector2(66, 40), dist, 34, Ui.BOYA)
		Ui.draw(self, Ui.DAR, o + Vector2(70 + Ui.text_w(Ui.DAR, dist, 34), 40), "m", 17, Color(Ui.BOYA, 0.7))
		if not s.active:
			var t := "HORTUM F%d" % s.funnel.level
			Ui.draw(self, Ui.DAR, o + Vector2(w - 14.0 - Ui.text_w(Ui.DAR, t, 18), 34), t, 18, col)
			return
		var mid := "Sensör %d" % s.left
		Ui.draw(self, Ui.DAR, o + Vector2((w - Ui.text_w(Ui.DAR, mid, 17)) * 0.5 + 8.0, 38), mid, 17, Color(Ui.BOYA, 0.78))
		var pts := Ski.num(roundi(s.data))
		Ui.draw(self, Ui.DAR, o + Vector2(w - 60.0 - Ui.text_w(Ui.DAR, pts, 32), 40), pts, 32, Ui.BOYA)
		Ui.draw(self, Ui.DAR, o + Vector2(w - 54.0, 40), "veri", 17, Color(Ui.BOYA, 0.7))
		var bar := Rect2(o + Vector2(20, 56), Vector2(w - 38, 8))
		var full := float(Storm.MEDALS[0]) * 1.08
		draw_rect(bar, Color(1, 1, 1, 0.14))
		var k := s.rank(s.data)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(s.data / full, 0.0, 1.0), bar.size.y)), Storm.MEDAL_COL[k] if k < 3 else Storm.COLOR)
		for i in 3:
			var x := bar.position.x + bar.size.x * float(Storm.MEDALS[i]) / full
			draw_rect(Rect2(x - 1.5, bar.position.y - 4.0, 3.0, 16.0), Storm.MEDAL_COL[i])
