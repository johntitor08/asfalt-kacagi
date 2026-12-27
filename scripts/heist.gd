class_name Heist
extends Node3D
## Büyük Soygun: Sanayi'deki Zula'da E ile plan panosu açılır; hedef, yaklaşım (sessiz ya da baskın) ve ekip
## seçilir, isteğe bağlı üç hazırlık yapılır (keşif, ekipman, kaçış aracı). Sonra hedefe gidilir ve içeri girilir
## (HeistSite): bekçiler (HeistGuard), kameralar, kasa kadranı (HeistDial), çantaya sığdığı kadar ganimet.
## Dışarı çıkınca polis atlatılıp Zula'ya dönülür; pay orada ödenir. Yakalanırsan ganimet gider.

const COLOR := Color(0.85, 0.4, 1.0)
const SPOT := [Vector2i(14, 13), Vector2i(15, 13)]
const OPEN_RANGE := 3.0
const DOOR_RANGE := 2.6
const RETURN_RANGE := 7.0
const SCOUT_RANGE := 14.0
const SCOUT_TIME := 7.0
const COOLDOWN := 960.0         # bir oyun günü (gerçek saniye)
const BAG_MAX := 100.0
const NIGHT_FROM := 21.0
const NIGHT_TO := 5.0
const RUN_NOISE := 8.0
const STAND := Vector3(2.4, 0.0, -1.2)   # tabelaya göre durulacak yer (kamera direğe takılmasın)
const GRACE := 3.0              # içeri girince fark edilmeden geçen ilk saniyeler
const DIAL_NOISE := 13.0
const COP_EVERY := 13.0
const MAX_COPS := 7

var game: Game
var city: City
var marker: WorldMarker              # Zula
var goal: WorldMarker                # hedefin kapısı ya da hazırlık işinin yeri
var sign: Node3D
var ui: HeistHud
var state := "bos"                   # bos / hazirlik / yol / ic / kacis
var active := false
var open := false                    # plan panosu açık
var objective := ""
var time_left := -1.0
var prompt := ""

# plan
var target_i := 0
var mode := 0                        # 0 sessiz, 1 baskın
var hacker := 0
var driver := 0
# kayda girenler
var times: Array[int] = [0, 0, 0]
var cds: Array[float] = [0.0, 0.0, 0.0]
var scouted: Array[bool] = [false, false, false]
var gear := false
var car_prep := {}                   # {"renk", "mod"}

# hazırlık
var prep := ""                       # kesif / ekipman / arac
var scout_t := 0.0
var pack: Node3D
var guards: Array[Gangster] = []

# içeride
var site: HeistSite
var crew: Array[HeistGuard] = []
var alarm := false
var police_in := false
var cam_sus := 0.0
var hacked := false                  # güvenlik masasından kameralar kapatıldı
var easy := false                    # bu soygunda ekipman var
var bag := 0
var bag_load := 0.0
var hold_k := -1                     # alınmakta olan ganimet
var hold_t := 0.0
var last_end := ""                   # testler için
var getaway: Vehicle
var _cops := 0
var _cop_t := 0.0
var _noise_t := 0.0
var _in_t := 0.0
var _bell_t := 0.0
var _hint_cd := 0.0
var _busy := false
var _kept: Array[Vehicle] = []
var _leftover: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	add_to_group("gunfire_listeners")
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 10.0
	marker.radius = 1.0
	marker.label = "ZULA"
	var xf := city.curb_sign_xf(SPOT[0], SPOT[1], City.BLOCK * 0.5)
	marker.position = xf * STAND
	add_child(marker)
	goal = WorldMarker.new()
	goal.color = COLOR
	goal.height = 26.0
	goal.radius = 1.0
	goal.visible = false
	add_child(goal)
	sign = Business.make_sign(city, "tabela_hurda", "ZULA", SPOT)
	if sign:
		add_child(sign)
	var board := HeistSite.spawn("pano")
	board.transform = xf.translated_local(Vector3(2.4, 0.0, -2.5))
	add_child(board)
	for i in HeistData.TARGETS.size():
		var t: Dictionary = HeistData.TARGETS[i]
		var s := Business.make_sign(city, t.tabela, t.etiket, t.spot)
		if s:
			add_child(s)
	ui = HeistHud.new()
	ui.heist = self
	add_child(ui)
	ui.dial.pressed.connect(func(ok: bool) -> void:
		if not ok:
			noise(site.vault_front, DIAL_NOISE))
	ui.dial.opened.connect(_on_vault)


# ---------------------------------------------------------------- sorular

func inside() -> bool:
	return state == "ic"


func door_pos(i: int) -> Vector3:
	var s: Array = HeistData.TARGETS[i].spot
	var xf := city.curb_sign_xf(s[0], s[1], City.BLOCK * 0.5)
	return xf * STAND


func unlocked(i: int) -> bool:
	return i == 0 or times[i - 1] > 0


func is_night() -> bool:
	return game.daynight.hours >= NIGHT_FROM or game.daynight.hours < NIGHT_TO


## Ekibin toplam payı (0..1).
func cut() -> float:
	return float(HeistData.HACKERS[hacker][1]) + float(HeistData.DRIVERS[driver][1])


## Yeni iş alınabilir mi? ("" : evet)
func block() -> String:
	if game.online.active:
		return "Online oynarken soygun yapılamaz."
	if game.wanted.stars > 0:
		return "Aranırken Zula'ya girilmez. Önce polisi atlat."
	if game.story.active or game.missions.active or game.race.active or game.taxi.carrying or game.bounty.active or game.smuggling.active or game.vigilante.active or game.fire.active or game.snatch.active or game.sea.job() != null or game.air.job() != null or game.haul.active or game.prison.active or game.football.active or game.lunapark.active or game.poyraz.storm.active or (game.metro and game.metro.busy()):
		return "Önce elindeki işi bitir."
	return ""


## Çantanın ağırlığı koşuyu yavaşlatır (Life ile çarpılır).
func run_k() -> float:
	return clampf(1.0 - 0.45 * bag_load / BAG_MAX, 0.55, 1.0) if state in ["ic", "kacis"] else 1.0


func suspicion() -> float:
	var s := cam_sus
	for g in crew:
		if is_instance_valid(g) and g.up():
			s = maxf(s, g.sus)
	return 1.0 if alarm else s


## GPS'in gideceği yer (yoksa INF).
func target() -> Vector3:
	match state:
		"yol":
			return goal.global_position
		"kacis":
			return marker.global_position
		"hazirlik":
			if goal.visible:
				return goal.global_position
			if prep == "ekipman" or _in_sport():
				return marker.global_position
	return Vector3.INF


func blips() -> Array:
	if inside():
		return []
	var out := [[marker.global_position, COLOR, 7.0, state == "kacis"]]
	if goal.visible:
		out.append([goal.global_position, COLOR, 9.0, true])
	return out


# ---------------------------------------------------------------- her kare

func _physics_process(delta: float) -> void:
	for i in cds.size():
		cds[i] = maxf(cds[i] - delta, 0.0)
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	prompt = ""
	var was := open
	open = false
	var me := game.current_target()
	if not is_instance_valid(me):
		return
	if site and state != "ic" and not site.holds(me.global_position):
		_drop_site()
	_clean_leftover(me)
	marker.visible = state != "ic"
	if game.game_state != "play" or _busy:
		return
	match state:
		"bos":
			_idle(me, was)
		"hazirlik":
			_prep(me, delta)
		"yol":
			_road(me)
		"ic":
			_inside(delta)
		"kacis":
			_flee(me)
	if state in ["hazirlik", "yol"] and Input.is_action_just_pressed("cancel_mission"):
		_stop("Soygun işini bıraktın.", "iptal")


func _near(p: Vector3, me: Node3D) -> float:
	return Vector2(me.global_position.x - p.x, me.global_position.z - p.z).length()


func _walker_ready() -> bool:
	var w := game.walker
	return is_instance_valid(w) and not w.in_car_anim() and not w.is_down and not w.is_destroyed and game.street.act == ""


func _hint(text: String) -> void:
	if _hint_cd <= 0.0:
		_hint_cd = 2.5
		game.hud.show_message(text)


## İçeride kamera duvara dayanıp oyuncunun kafasına girerse gövde gizlenir.
func _process(_delta: float) -> void:
	var w := game.walker
	if site and is_instance_valid(w):
		w._visual.visible = state != "ic" or game.camera._cam.global_position.distance_to(w.global_position + Vector3.UP * 1.5) > 1.2


# ---------------------------------------------------------------- pano

func _idle(me: Node3D, was: bool) -> void:
	if not _walker_ready() or _near(marker.global_position, me) > OPEN_RANGE:
		return
	open = true
	if not was:
		Sfx.play("switch", Vector3.INF, -6.0)
	prompt = "E: Soygunu başlat"
	for k in 7:
		if Input.is_action_just_pressed("weapon_%d" % (k + 1) if k < 5 else "plan_%d" % (k + 1)):
			press(k + 1)
	if state == "bos" and Input.is_action_just_pressed("talk"):
		var r := start()
		if r != "":
			game.hud.show_message(r)


## Panodaki bir satır (1-7).
func press(n: int) -> void:
	Sfx.play("switch", Vector3.INF, -8.0, 1.2)
	match n:
		1:
			for k in HeistData.TARGETS.size():
				target_i = (target_i + 1) % HeistData.TARGETS.size()
				if unlocked(target_i):
					break
		2:
			mode = 1 - mode
		3:
			hacker = (hacker + 1) % HeistData.HACKERS.size()
		4:
			driver = (driver + 1) % HeistData.DRIVERS.size()
		5, 6, 7:
			var r := start_prep(["kesif", "ekipman", "arac"][n - 5])
			if r != "":
				game.hud.show_message(r)


func panel_text() -> String:
	var t: Dictionary = HeistData.TARGETS[target_i]
	var h: Array = HeistData.HACKERS[hacker]
	var d: Array = HeistData.DRIVERS[driver]
	var next := -1
	for i in HeistData.TARGETS.size():
		if not unlocked(i):
			next = i
			break
	var s := "ZULA  ·  PLAN PANOSU\n"
	s += "\n1   Hedef: %s (%s), içeride %s" % [t.ad, t.semt, Economy.fmt(HeistData.total(target_i))]
	s += "\n2   Yaklaşım: %s" % ("SESSİZ, gece 21:00-05:00" if mode == 0 else "BASKIN, her saat; alarm baştan çalar")
	s += "\n3   Bilişimci: %s" % _crew_text(h)
	s += "\n4   Şoför: %s" % _crew_text(d)
	s += "\n        Hazırlık (isteğe bağlı)"
	s += "\n5   Keşif: %s" % ("TAMAM" if scouted[target_i] else "bekçiler planda görünür")
	s += "\n6   Ekipman: %s" % ("TAMAM" if gear else "kasa kolay, toplama hızlı")
	s += "\n7   Kaçış aracı: %s" % ("TAMAM" if not car_prep.is_empty() else "bir spor araba getir, kapıda beklesin")
	if cds[target_i] > 0.0:
		s += "\n\nBurası hâlâ alarmda: %d dk sonra." % ceili(cds[target_i] / 60.0)
	else:
		s += "\n\nE: BAŞLA   ·   senin payın %%%d" % roundi((1.0 - cut()) * 100.0)
	if next >= 0:
		s += "\nSıradaki hedef: %s (%s soyulunca)" % [HeistData.TARGETS[next].ad, HeistData.TARGETS[next - 1].ad]
	return s


func _crew_text(a: Array) -> String:
	return "%s, %s" % [a[0], a[2]] if float(a[1]) <= 0.0 else "%s (%%%d), %s" % [a[0], roundi(float(a[1]) * 100.0), a[2]]


# ---------------------------------------------------------------- hazırlık

func start_prep(kind: String) -> String:
	var r := block()
	if r != "":
		return r
	if kind == "kesif" and scouted[target_i] or kind == "ekipman" and gear or kind == "arac" and not car_prep.is_empty():
		return "Bu hazırlık zaten tamam."
	prep = kind
	scout_t = 0.0
	_begin("hazirlik")
	match kind:
		"kesif":
			_set_goal(door_pos(target_i), "KEŞİF")
			objective = "KEŞİF  ·  %s kapısını yaya olarak gözle" % HeistData.TARGETS[target_i].ad
		"ekipman":
			_place_pack()
			objective = "EKİPMAN  ·  Kaçakçıların deposundaki çantayı al"
		"arac":
			objective = "KAÇIŞ ARACI  ·  Bir spor araba bul, polissiz Zula'ya getir"
	game.hud.show_message(objective)
	print("[soygun] hazirlik: ", kind)
	return ""


func _begin(st: String) -> void:
	state = st
	active = true
	open = false
	time_left = -1.0
	Sfx.play("mission_start", Vector3.INF, -4.0)


func _set_goal(p: Vector3, label: String) -> void:
	goal.position = p
	goal.visible = true
	if goal._label:
		goal._label.text = label
	goal.label = label


func _in_sport() -> bool:
	return is_instance_valid(game.player) and game.player.type == "sport"


## Çanta, Liman ya da Sanayi'de bir köşede üç silahlı adamın arasında.
func _place_pack() -> void:
	var p := Vector3.INF
	var ox := 1.0
	var oz := 1.0
	for _k in 400:
		var b := Vector2i(_rng.randi_range(0, City.GRID - 1), _rng.randi_range(0, City.GRID - 1))
		ox = [-1.0, 1.0][_rng.randi() % 2]
		oz = [-1.0, 1.0][_rng.randi() % 2]
		var r := (City.BLOCK - City.ROAD_W) * 0.5 - 1.8
		var q := Vector3((b.x + 0.5) * City.BLOCK + ox * r, City.CURB_H, (b.y + 0.5) * City.BLOCK + oz * r)
		if city.district_at(q) not in [City.LIMAN, City.SANAYI] or q.distance_to(marker.global_position) < 220.0:
			continue
		p = q
		break
	if p == Vector3.INF:
		p = door_pos(1)
	_set_goal(p, "EKİPMAN")
	pack = BuildingKit.spawn("para_cantasi") if BuildingKit.available() else Node3D.new()
	pack.position = p
	add_child(pack)
	for i in 3:
		var arm := Vector3(-ox, 0, 0) if i % 2 == 0 else Vector3(0, 0, -oz)
		var g := Gangster.new()
		g.post = p + arm * (2.4 + 2.4 * floorf(i / 2.0)) + Vector3.UP * 0.1
		g.face = -arm
		g.accuracy = 0.45
		g.position = g.post
		game.add_child(g)
		g.reset_physics_interpolation()
		g.alerted.connect(_on_pack_alarm)
		guards.append(g)


func _on_pack_alarm() -> void:
	for g in guards:
		if is_instance_valid(g):
			g.alert()


func _prep(me: Node3D, delta: float) -> void:
	for g in guards:
		if is_instance_valid(g):
			g.target = game.current_target()
	match prep:
		"kesif":
			if _near(goal.position, me) < SCOUT_RANGE and me is OnFoot:
				if game.wanted.stars > 0:
					_hint("Aranırken keşif olmaz.")
					return
				scout_t += delta
				objective = "KEŞİF  ·  %s gözleniyor: %%%d" % [HeistData.TARGETS[target_i].ad, roundi(minf(scout_t / SCOUT_TIME, 1.0) * 100.0)]
				if scout_t >= SCOUT_TIME:
					scouted[target_i] = true
					_prep_done("Keşif tamam: bekçilerin yerini ve baktığı yönü planda göreceksin.")
			elif is_instance_valid(game.player) and _near(goal.position, me) < SCOUT_RANGE:
				_hint("Araçtan in, kapıyı yaya olarak gözle.")
		"ekipman":
			if not is_instance_valid(pack):
				_stop("Çanta kayboldu.", "iptal")
			elif not pack.has_meta("alindi"):
				if me is OnFoot and _near(pack.global_position, me) < 1.9 and not (me as OnFoot).is_down:
					pack.set_meta("alindi", true)
					pack.visible = false
					goal.visible = false
					objective = "EKİPMAN  ·  Çantayı Zula'ya götür"
					game.hud.show_message("Ekipman sende. Zula'ya götür.")
					Sfx.play("checkpoint", Vector3.INF, -4.0)
			elif _near(marker.global_position, me) < RETURN_RANGE:
				gear = true
				_prep_done("Ekipman Zula'da: kasa kolay açılır, ganimet hızlı toplanır.")
		"arac":
			if _in_sport() and _near(marker.global_position, me) < RETURN_RANGE and absf(game.player.forward_speed) < 2.0:
				if game.wanted.stars > 0:
					_hint("Peşinde polis var. Önce onları atlat.")
				elif game.player.is_destroyed or game.player.health < 30.0:
					_hint("Bu araç kaçışı çıkarmaz. Daha sağlamını bul.")
				else:
					car_prep = {"renk": game.player.body_color, "mod": game.player.mods.duplicate()}
					game.deliver_car(game.player)
					_prep_done("Araç Zula'da: soygun gecesi kapıda bekleyecek.")


func _prep_done(msg: String) -> void:
	Sfx.play("mission_pass", Vector3.INF, -5.0)
	_stop(msg, "hazir")
	game.saves.autosave()


# ---------------------------------------------------------------- yol ve giriş

## Soygunu başlatır. "" : başladı, yoksa nedeni.
func start() -> String:
	var r := block()
	if r != "":
		return r
	if cds[target_i] > 0.0:
		return "Burası hâlâ alarmda. %d dk sonra yeniden dene." % ceili(cds[target_i] / 60.0)
	var t: Dictionary = HeistData.TARGETS[target_i]
	_begin("yol")
	_set_goal(door_pos(target_i), "GİRİŞ")
	objective = "BÜYÜK SOYGUN  ·  %s (%s)" % [t.ad, t.semt]
	game.hud.show_message("Plan hazır: %s. %s" % [t.ad, "Gece arka kapıdan sessizce gireceksin." if mode == 0 else "Baskın: silahını hazırla."])
	print("[soygun] basladi: %s, %s, bilisim %d, sofor %d" % [t.ad, "sessiz" if mode == 0 else "baskin", hacker, driver])
	return ""


func _road(me: Node3D) -> void:
	objective = "BÜYÜK SOYGUN  ·  %s: kapıya git%s" % [HeistData.TARGETS[target_i].ad, "" if mode == 1 or is_night() else " (gece girilir, T zamanı hızlandırır)"]
	if not _walker_ready() or _near(goal.position, me) > DOOR_RANGE:
		return
	prompt = "E: Arka kapıdan gir" if mode == 0 else "E: Baskını başlat"
	if not Input.is_action_just_pressed("talk"):
		return
	var r := enter_block()
	if r != "":
		game.hud.show_message(r)
		return
	_busy = true
	game.walker.controls_enabled = false
	await game.home.ui.fade(true)
	_busy = false
	if state == "yol" and game.game_state == "play" and _walker_ready() and enter_block() == "":
		enter_now()
	elif is_instance_valid(game.walker):
		game.walker.controls_enabled = true
	game.home.ui.fade(false)


func enter_block() -> String:
	if game.wanted.stars > 0:
		return "Peşinde polis var. Önce onları atlat."
	if mode == 0 and not is_night():
		return "Sessiz giriş için gece olmalı (21:00-05:00). T ile zamanı hızlandır."
	return ""


func enter_now() -> void:
	_drop_site()
	site = HeistSite.new()
	site.build(target_i)
	add_child(site)
	state = "ic"
	goal.visible = false
	alarm = false
	police_in = false
	cam_sus = 0.0
	hacked = false
	bag = 0
	bag_load = 0.0
	hold_k = -1
	_in_t = 0.0
	_cops = 0
	easy = gear
	gear = false
	if hacker == 1:
		site.cams_off = 30.0
	elif hacker == 2:
		site.cams_off = INF
	_kept.clear()
	for c in game.abandoned:
		if is_instance_valid(c) and not c.protected and c.global_position.distance_to(door_pos(target_i)) < 60.0:
			c.protected = true
			_kept.append(c)
	var routes: Array = HeistData.TARGETS[target_i].bekci
	for r: Array in routes:
		_guard(site.center(r[0]), r, false)
	var at := site.back if mode == 0 else site.front
	var dir := site.back_dir if mode == 0 else site.front_dir
	if site.path(at, at + dir * 2.0).size() > 1 and site.at(site.cell_of(at + dir * 2.0)) == ".":
		at += dir * 2.0  # kamera arkadaki duvara sıkışmasın
	_move_walker(at, dir)
	game.weather._rain_fx.visible = false
	Sfx.play("door", Vector3.INF, -4.0)
	objective = "İÇERİDESİN  ·  Görünmeden kasayı bul"
	print("[soygun] iceride: %s, %d bekci, %d kamera" % [site.data.ad, crew.size(), site.cams.size()])
	if mode == 1:
		raise_alarm("Baskın! Alarm çalıyor.")


func _guard(p: Vector3, route: Array, cop: bool) -> HeistGuard:
	var g := HeistGuard.new()
	g.site = site
	g.route = route
	g.cop = cop
	g.accuracy = 0.52 + 0.05 * target_i
	g.mates = crew
	g.position = p + Vector3.UP * 0.05
	g.target = game.walker
	site.add_guard(g)
	crew.append(g)
	g.alerted.connect(func() -> void: raise_alarm("Bekçi seni fark etti: alarm!"))
	return g


func _move_walker(p: Vector3, dir: Vector3) -> void:
	var w := game.walker
	w.global_position = p + Vector3.UP * 0.05
	w.velocity = Vector3.ZERO
	w._visual.rotation.y = atan2(-dir.x, -dir.z)
	w.controls_enabled = true
	w.reset_physics_interpolation()
	game._set_target(w)
	game.camera.yaw = atan2(-dir.x, -dir.z)


# ---------------------------------------------------------------- içeride

## Bekçilerin duyduğu ses.
func noise(p: Vector3, far: float) -> void:
	for g in crew:
		if is_instance_valid(g) and g.global_position.distance_to(p) < far:
			g.hear(p)


func on_gunfire(pos: Vector3, _loud: float) -> void:
	if state == "ic" and site and site.holds(pos) and not alarm:
		raise_alarm.call_deferred("Silah sesi duyuldu: alarm!")
	elif state == "hazirlik" and is_instance_valid(pack) and pos.distance_to(pack.global_position) < 45.0:
		_on_pack_alarm.call_deferred()


func raise_alarm(msg: String) -> void:
	if alarm or state != "ic":
		return
	alarm = true
	time_left = float(site.data.sure) + (20.0 if hacker == 2 else 0.0) + (15.0 if mode == 1 else 0.0)
	_bell_t = 0.0
	for g in crew:
		if is_instance_valid(g):
			g.alert()
	game.hud.show_message(msg)
	print("[soygun] alarm: ", msg)


func _inside(delta: float) -> void:
	var w := game.walker
	if not is_instance_valid(w):
		return
	var p := w.global_position
	_in_t += delta
	for g in crew:
		if is_instance_valid(g):
			g.target = w
			if _in_t < GRACE:
				g.sus = 0.0
			if g.up() and not alarm:
				if g.found_body:
					raise_alarm("Yerde yatan bekçiyi buldular: alarm!")
				elif g.sus >= 1.0:
					raise_alarm("Bekçi seni gördü: alarm!")
	if not alarm:
		var seen := false
		for k in site.cams.size():
			seen = seen or (_in_t > GRACE and site.cam_sees(k, p))
		cam_sus = clampf(cam_sus + (0.7 if seen else -0.25) * delta, 0.0, 1.0)
		if cam_sus >= 1.0:
			raise_alarm("Kamera seni yakaladı: alarm!")
		_noise_t -= delta
		if _noise_t <= 0.0 and Vector2(w.velocity.x, w.velocity.z).length() > 5.0:
			_noise_t = 0.4
			noise(p, RUN_NOISE)
	else:
		_run_alarm(delta)
	_objective()
	if w.is_down or w.is_destroyed or w.controls_enabled == false:
		ui.dial.stop()
		hold_k = -1
		return
	_use(w, p, delta)


func _run_alarm(delta: float) -> void:
	_bell_t -= delta
	if _bell_t <= 0.0:
		_bell_t = 1.1
		Sfx.play("heist_bell", site.center(site.vault) + Vector3.UP * 3.0, -2.0, 1.0, 26.0)
	if not police_in:
		time_left -= delta
		if time_left <= 0.0:
			police_in = true
			time_left = -1.0
			_cop_t = 0.0
			game.hud.show_message("Polis içeri girdi! Hemen çık.")
			print("[soygun] polis geldi")
	else:
		_cop_t -= delta
		if _cop_t <= 0.0 and _cops < MAX_COPS:
			_cop_t = COP_EVERY
			for k in (2 if _cops == 0 else 1):
				_cops += 1
				var g := _guard(site.front + site.front_dir.cross(Vector3.UP) * (k - 0.5) * 1.2, [], true)
				g.hostile = true


func _objective() -> void:
	var head := "ALARM! Polis yolda" if alarm else "İÇERİDESİN"
	if police_in:
		head = "POLİS İÇERİDE"
	var tail := "kasayı aç" if not site.vault_open else "çantanı doldur ve çık"
	objective = "%s  ·  %s  ·  çanta %s" % [head, tail, Economy.fmt(bag)]


## E tuşunun yaptıkları: bekçiyi etkisizleştir, kasa, masa, ganimet, çıkış.
func _use(w: OnFoot, p: Vector3, delta: float) -> void:
	var hit := Input.is_action_just_pressed("talk")
	if ui.dial.active:
		ui.dial.step(delta)
		prompt = "E: ibre renkli dilimdeyken bas"
		if _near(site.vault_front, w) > 1.7:
			ui.dial.stop()
		elif hit:
			ui.dial.press()
		return
	var g := takedown_target(p)
	if g:
		prompt = "E: Bekçiyi sessizce etkisizleştir"
		if hit:
			g.knock_out()
			game.stats["bayiltilan"] = int(game.stats.get("bayiltilan", 0)) + 1
		return
	if not site.vault_open and _near(site.vault_front, w) < 1.3:
		prompt = "E: Kasayı kurcala"
		if hit:
			ui.dial.begin(int(site.data.pim) - (1 if easy else 0), easy)
		return
	if not hacked and site.cams_off != INF and not alarm and site.desk.x >= 0 and _near(site.center(site.desk), w) < 1.9:
		prompt = "E: Kameraları kapat"
		if hit:
			hacked = true
			site.cams_off = INF
			cam_sus = 0.0
			Sfx.play("switch", Vector3.INF, -2.0)
			game.hud.show_message("Kameralar kapandı; bekçiler artık planda görünüyor.")
		return
	var k := loot_near(p)
	if k >= 0:
		_loot(k, delta)
		return
	hold_k = -1
	for front: bool in [true, false]:
		if _near(site.front if front else site.back, w) < 1.6:
			prompt = "E: Dışarı çık" + (" (çanta %s)" % Economy.fmt(bag) if bag > 0 else " (çantan boş)")
			if hit:
				_exit()
			return


func takedown_target(p: Vector3) -> HeistGuard:
	for g in crew:
		if is_instance_valid(g) and g.up() and not g.hostile and g.global_position.distance_to(p) < 1.9 and g.back_to(p) and site.sight(p, g.global_position):
			return g
	return null


func loot_near(p: Vector3) -> int:
	var best := -1
	var bd := 1.75
	for k in site.loot.size():
		var l: Dictionary = site.loot[k]
		var q: Vector3 = l.pos
		var d := Vector2(p.x - q.x, p.z - q.z).length()
		if not l.taken and d < bd and site.sight(p, q):
			bd = d
			best = k
	return best


func _loot(k: int, delta: float) -> void:
	var l: Dictionary = site.loot[k]
	if bag_load + float(l.load) > BAG_MAX:
		prompt = "Çanta dolu: bu %s sığmaz" % HeistData.KIND[l.kind]
		hold_k = -1
		return
	prompt = "E (basılı tut): %s al  ·  %s  ·  ağırlık %d" % [HeistData.KIND[l.kind], Economy.fmt(l.value), roundi(l.load)]
	if not Input.is_action_pressed("talk"):
		hold_k = -1
		return
	if hold_k != k:
		hold_k = k
		hold_t = 0.0
	hold_t += delta / take_time(k)
	if hold_t >= 1.0:
		hold_k = -1
		site.take(k)
		bag += int(l.value)
		bag_load += float(l.load)
		Sfx.play("money", Vector3.INF, -4.0)
		if l.kind == "o":
			noise(l.pos, 5.0)


func take_time(k: int) -> float:
	return float(HeistData.TAKE[site.loot[k].kind]) * (0.6 if easy else 1.0)


func _on_vault() -> void:
	if state != "ic":
		return
	site.open_vault()
	game.hud.show_message("Kasa açıldı!")
	print("[soygun] kasa acildi")


func _exit() -> void:
	_busy = true
	game.walker.controls_enabled = false
	await game.home.ui.fade(true)
	_busy = false
	if state == "ic" and game.game_state == "play" and is_instance_valid(game.walker) and not game.walker.is_destroyed:
		exit_now()
	game.home.ui.fade(false)


## Çıkarken gelecek yıldız sayısı.
func exit_stars() -> int:
	var n := int(HeistData.TARGETS[target_i].yildiz)
	if alarm:
		n += 2 + (1 if police_in else 0) + (1 if mode == 1 else 0)
	if driver == 2:
		n -= 1
	return clampi(n, 0, 5)


func exit_now() -> void:
	var stars := exit_stars()
	var clean := not alarm
	ui.dial.stop()
	hold_k = -1
	_move_walker(door_pos(target_i), _road_dir())
	_drop_site()
	for c in _kept:
		if is_instance_valid(c):
			c.protected = false
	_kept.clear()
	set_meta("temiz", clean)
	state = "kacis"
	time_left = -1.0
	if bag <= 0:
		cds[target_i] = COOLDOWN * 0.3
		_stop("Eli boş çıktın.", "bos")
	else:
		cds[target_i] = COOLDOWN
		_getaway()
		objective = "KAÇIŞ  ·  Ganimeti Zula'ya götür"
		game.hud.show_message("Çantada %s var. %s" % [Economy.fmt(bag), "Kimse fark etmedi, sakince Zula'ya dön." if stars == 0 else "Polisi atlat, sonra Zula'ya dön!"])
	if stars > 0:
		game.wanted.add_heat(float(WantedSystem.HEAT_FOR_STAR[stars]) + 0.5, "Soygun ihbarı!")
	print("[soygun] cikis: canta %d, yildiz %d, temiz %s" % [bag, stars, clean])


func _road_dir() -> Vector3:
	var s: Array = HeistData.TARGETS[target_i].spot
	return (city.node_pos(s[1]) - city.node_pos(s[0])).normalized()


## Şoförün ya da hazırlıkta getirilen aracın kapıya konması.
func _getaway() -> void:
	if car_prep.is_empty() and driver == 0:
		return
	var s: Array = HeistData.TARGETS[target_i].spot
	var dir := _road_dir()
	var v := Vehicle.new()
	v.mods = (car_prep.get("mod", {}) as Dictionary).duplicate()
	if driver == 2:
		for k: String in ["motor", "fren", "zirh"]:
			v.mods[k] = maxi(int(v.mods.get(k, 0)), 2)
		v.mods["nitro"] = true
	v.configure("sport" if driver == 2 or not car_prep.is_empty() else "sedan")
	v.body_color = car_prep.get("renk", Color(0.09, 0.09, 0.11))
	car_prep = {}
	v.controls_enabled = false
	v.protected = true
	var at := city.lane_point(s[0], s[1], City.BLOCK * 0.5 + 4.0)
	at += dir.cross(Vector3.UP) * 1.6  # kaldırıma yanaşık
	for n in get_tree().get_nodes_in_group("vehicles"):
		var o := n as Vehicle
		if o != v and o.global_position.distance_to(at) < 6.5:
			if o.ai != null and not o.is_police:
				o.queue_free()
			else:
				at += dir * 7.0
	v.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), at + Vector3.UP * 0.4)
	game.add_child(v)
	v.reset_physics_interpolation()
	game.abandoned.append(v)
	getaway = v


# ---------------------------------------------------------------- kaçış ve pay

func _flee(me: Node3D) -> void:
	var hot := game.wanted.stars > 0
	objective = "KAÇIŞ  ·  %s  ·  çanta %s" % ["Polisi atlat" if hot else "Ganimeti Zula'ya götür", Economy.fmt(bag)]
	if _near(marker.global_position, me) > RETURN_RANGE:
		return
	if hot:
		_hint("Polisi Zula'ya getirme! Önce onları atlat.")
		return
	pay()


func pay() -> void:
	var net := roundi(bag * (1.0 - cut()))
	var gross := bag
	var clean: bool = get_meta("temiz", false)
	game.economy.add(net)
	times[target_i] += 1
	var s := game.stats
	s["buyuk_soygun"] = int(s.get("buyuk_soygun", 0)) + 1
	s["buyuk_soygun_kazanc"] = int(s.get("buyuk_soygun_kazanc", 0)) + net
	s["buyuk_soygun_rekor"] = maxi(int(s.get("buyuk_soygun_rekor", 0)), gross)
	if clean:
		s["temiz_soygun"] = int(s.get("temiz_soygun", 0)) + 1
	if target_i == 2:
		s["kule_soygun"] = int(s.get("kule_soygun", 0)) + 1
	game.hud.flash_big("VURGUN!", COLOR, 1.6)
	Sfx.play("mission_pass", Vector3.INF, -2.0)
	var extra := ""
	if times[target_i] == 1 and target_i + 1 < HeistData.TARGETS.size():
		extra = "  Yeni hedef: %s." % HeistData.TARGETS[target_i + 1].ad
	_stop("Ganimet %s, senin payın %s.%s" % [Economy.fmt(gross), Economy.fmt(net), extra], "vurgun")
	game.saves.autosave()


# ---------------------------------------------------------------- bitiş

func _stop(msg: String, why: String) -> void:
	last_end = why
	if msg != "":
		game.hud.show_message(msg)
	print("[soygun] bitti: ", why)
	state = "bos"
	active = false
	prep = ""
	objective = ""
	time_left = -1.0
	bag = 0
	bag_load = 0.0
	alarm = false
	goal.visible = false
	ui.dial.stop()
	if is_instance_valid(getaway):
		getaway.protected = false
	getaway = null
	if is_instance_valid(pack):
		pack.queue_free()
	pack = null
	for g in guards:
		if is_instance_valid(g):
			_leftover.append(g)
	guards.clear()


## Oyuncu yakalandı ya da ağır yaralandı: ganimet gider.
func fail(_reason: String) -> void:
	if state == "bos":
		return
	if state in ["ic", "kacis"]:
		cds[target_i] = maxf(cds[target_i], COOLDOWN * 0.3)
	_stop("", "basarisiz")


func reset() -> void:
	if state != "bos":
		_stop("", "sifir")
	for g in _leftover:
		if is_instance_valid(g):
			g.queue_free()
	_leftover.clear()
	_drop_site()
	open = false
	prompt = ""


func _drop_site() -> void:
	if site == null:
		return
	crew.clear()
	if is_instance_valid(game.walker):
		game.walker._visual.visible = true
	site.queue_free()
	site = null
	game.weather._rain_fx.visible = true


func _clean_leftover(me: Node3D) -> void:
	for k in range(_leftover.size() - 1, -1, -1):
		var g := _leftover[k]
		if not is_instance_valid(g):
			_leftover.remove_at(k)
		elif g.global_position.distance_to(me.global_position) > 140.0 or (g as Gangster).wants_despawn:
			g.queue_free()
			_leftover.remove_at(k)


func get_state() -> Dictionary:
	return {"kez": times.duplicate(), "cd": cds.duplicate(), "kesif": scouted.duplicate(), "ekipman": gear, "arac": car_prep.duplicate(true)}


func set_state(d: Variant) -> void:
	times.assign([0, 0, 0])
	cds.assign([0.0, 0.0, 0.0])
	scouted.assign([false, false, false])
	gear = false
	car_prep = {}
	target_i = 0
	mode = 0
	hacker = 0
	driver = 0
	if not d is Dictionary:
		return
	var s := d as Dictionary
	for i in 3:
		times[i] = maxi(int(_item(s.get("kez"), i, 0)), 0)
		cds[i] = clampf(float(_item(s.get("cd"), i, 0.0)), 0.0, COOLDOWN)
		scouted[i] = bool(_item(s.get("kesif"), i, false))
	gear = bool(s.get("ekipman", false))
	var a: Variant = s.get("arac", {})
	car_prep = (a as Dictionary).duplicate(true) if a is Dictionary else {}
	for i in 3:
		if unlocked(i):
			target_i = i


func _item(a: Variant, i: int, def: Variant) -> Variant:
	return a[i] if a is Array and i < (a as Array).size() else def
