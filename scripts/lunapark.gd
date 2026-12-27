class_name Lunapark
extends Node
## Lunapark: hız treni Yıldırım, serbest düşüş kulesi, çarpışan arabalar, atış poligonu ve atlıkarınca.
## Oyuncaklar kendi kodlarındadır (ParkRide); burası bileti, kamerayı, rekorları ve ödül gişesini yürütür.
## Her oyuncak puanına göre bilet verir; gişede pamuk şekerden caddede sürülebilen çarpışan arabaya kadar ödül var.

const COLOR := Color(1.0, 0.42, 0.62)
const RANGE := 2.2
const LIVE := 260.0             # oyuncaklar bu uzaklığa kadar işler
const CROWD := 150.0            # insanlar ilk kez bu uzaklıkta kurulur
const RECORD := 5               # rekor kırınca eklenen bilet
## anahtar -> [ad, ücret, istatistik, kamera açısı]
const RIDES := {
	"tren": ["Yıldırım", 25, "yildirim_rekor", 74.0],
	"kule": ["Serbest düşüş", 15, "kule_rekor", 72.0],
	"pist": ["Çarpışan arabalar", 15, "carpisan_rekor", 66.0],
	"poligon": ["Atış poligonu", 10, "poligon_rekor", 52.0],
	"at": ["Atlıkarınca", 5, "", 55.0],
}
## [ad, bilet]
const PRIZES := [["Pamuk şeker", 10], ["Uçan balon", 25], ["Peluş ayı", 80], ["Altın kart", 150], ["Çarpışan araba", 300]]
const CAR_XF := Vector3(17.0, 0.6, 2.0)      # kapıya göre: duvarın dibinde, yol kenarında

var game: Game
var active := false
var open := false               # ödül gişesi
var prompt := ""
var objective := ""
var time_left := -1.0
var tickets := 0
var gold := false               # altın kart: oyuncaklar bedava
var car_won := false
var ride := ""
var cur: ParkRide
var ui: LunaparkHud
var pops: Array = []            # [yazı, renk, kalan süre]
var card := {}                  # sonuç kartı
var card_t := 0.0
var force := {}                 # testler: {"eller": bool, "in": bool}
var bear_on := false            # peluş ayı sırtta
var balloon_on := false
var bear: Node3D
var balloon: Node3D
var car: Vehicle

var _busy := false
var _spots: Array = []          # [anahtar, yer]
var _marks: Array[WorldMarker] = []
var _filled := false
var _free: Array = []           # elden kaçan balonlar: [düğüm, süre]
var _tint := Color.WHITE        # balonun rengi
var _last := Vector3.ZERO       # balonun son yeri
var _who: OnFoot                # balonu taşıyan


func _ready() -> void:
	process_priority = -5       # kamera bizden sonra yerleşsin
	for a: Array in [["tren", Vector3(0, 0, -31.8)], ["kule", LunaparkSite.TOWER + Vector3(-6.0, 0, 0)], ["pist", LunaparkSite.RINK + Vector3(14.6, 0, 0)],
			["poligon", LunaparkSite.GALLERY + Vector3(0, 0, -1.7)], ["at", LunaparkSite.CAROUSEL + Vector3(-8.0, 0, 0)], ["gise", LunaparkSite.BOOTH + Vector3(2.9, 0, 0)]]:
		var at: Vector3 = LunaparkSite.ORIGIN + (a[1] as Vector3)
		_spots.append([a[0], at])
		var m := WorldMarker.new()
		m.color = COLOR if a[0] != "gise" else Color(1.0, 0.82, 0.3)
		m.height = 2.4
		m.radius = 0.42
		m.position = at
		add_child(m)
		_marks.append(m)
	ui = LunaparkHud.new()
	ui.park = self
	add_child(ui)


func site() -> LunaparkSite:
	return game.city.lunapark


func ride_of(key: String) -> ParkRide:
	var s := site()
	match key:
		"tren":
			return s.coaster
		"kule":
			return s.tower
		"pist":
			return s.rink
		"poligon":
			return s.gallery
		"at":
			return s.carousel
	return null


## Oyuncunun görünüşü (koltuktaki model bundan kopyalanır).
func look() -> HumanModel:
	return game._player_look


func hands_up() -> bool:
	return bool(force.get("eller", false)) or (game.game_state == "play" and Input.is_action_pressed("handbrake"))


## Atlıkarıncadan inmek istiyor mu?
func off() -> bool:
	return bool(force.get("in", false)) or (game.game_state == "play" and Input.is_action_just_pressed("talk"))


func pop(text: String, col: Color) -> void:
	pops.append([text, col, 1.3])
	if pops.size() > 4:
		pops.pop_front()


func price(key: String) -> int:
	return 0 if gold else int(RIDES[key][1])


func block() -> String:
	if game.online.active:
		return "Çevrimiçi oynarken oyuncaklara binilemez."
	if game.wanted.stars > 0:
		return "Aranırken seni oyuncağa almazlar. Önce polisi atlat."
	# sea.busy() kullanılmaz: yakında kendiliğinden başlayan bir kapkaç da orada "iş" sayılır
	if game.sea.job() != null or game.air.job() != null or game.club.active or game.life.working or game.missions.active or game.race.active or game.story.active or game.bounty.active \
			or game.smuggling.active or game.heist.active or game.haul.active or game.prison.active or game.football.active or game.derby.active \
			or game.fire.active or game.vigilante.active or game.poyraz.storm.active or game.metro.busy() or game.taxi.carrying:
		return "Önce elindeki işi bitir."
	return ""


# ---------------------------------------------------------------- akış

func _process(delta: float) -> void:
	prompt = ""
	var s := site()
	for k in pops.size():
		pops[k][2] -= delta
	while not pops.is_empty() and pops[0][2] <= 0.0:
		pops.pop_front()
	card_t = maxf(card_t - delta, 0.0)
	_carry(delta)
	if game.game_state != "play":
		if active and game.game_state in ["busted", "dead", "wrecked", "menu"]:
			reset()
		return
	var cam := game.camera._cam
	var d := cam.global_position.distance_to(LunaparkSite.CENTER)
	if d < LIVE or active:
		for r in s.rides():
			if r != cur:
				r.idle(delta)
		if d < CROWD:
			if not _filled:
				_filled = true
				s.people()
				for r in s.rides():
					r.people()
			s.stroll(delta)
	for m in _marks:
		m.visible = not active and d < 90.0 and not (is_instance_valid(game.walker) and game.walker.global_position.distance_to(m.position) < 3.0)
	if active:
		_ride_step(delta)
	else:
		_near()


func _near() -> void:
	open = open and not _busy
	var w := game.walker
	if _busy or not is_instance_valid(w) or not LunaparkSite.inside(w.global_position):
		open = false
		return
	var key := ""
	for a: Array in _spots:
		if game.poyraz.on_foot_near(a[1], RANGE) != null:
			key = a[0]
	if key != "gise":
		open = false
	if key == "":
		return
	if key == "gise":
		_booth()
		return
	var p := price(key)
	prompt = "E: %s, %s" % [RIDES[key][0], Economy.fmt(p) if p > 0 else "altın kart"]
	if Input.is_action_just_pressed("talk"):
		start(key)


func start(key: String) -> void:
	var why := block()
	if why != "":
		game.hud.show_message(why)
		return
	if not game.poyraz.pay(price(key)):
		return
	_busy = true
	Sfx.play("pay", Vector3.INF, -6.0)
	await game.home.ui.fade(true)
	_busy = false
	if game.game_state == "play" and not active and is_instance_valid(game.walker) and not game.walker.is_down:
		enter_now(key)
	game.home.ui.fade(false)


func enter_now(key: String) -> void:
	ride = key
	cur = ride_of(key)
	active = true
	open = false
	card = {}
	card_t = 0.0
	pops.clear()
	game.poyraz.hold(game.walker)
	game.walker.visible = false
	cur.board(self)
	var cam := game.camera
	cam.focus_on = true
	cam.focus_rate = INF
	cam.focus_fov = float(RIDES[key][3])
	cam.focus_xf = cur.view()
	game.stats["lunapark_binis"] = int(game.stats.get("lunapark_binis", 0)) + 1
	print("[lunapark] bindi: %s" % key)


func _ride_step(delta: float) -> void:
	cur.tick(delta)
	if not active:
		return
	if Input.is_action_just_pressed("look_back") and ride in ["tren", "kule", "at"]:
		cur.wide = not cur.wide
	game.camera.focus_xf = cur.view()
	match ride:
		"tren":
			objective = "Eller havadayken puan toplanır. Mideni gözle."
		"kule":
			objective = "Halka ne zaman bırakılacak? Eller havada düş."
		"pist":
			objective = "Rakiplere yandan ve arkadan çarp."
		"poligon":
			objective = "Hedefleri vur, pandalara dokunma."
		"at":
			objective = "Atlıkarınca dönüyor.  E: in"
	time_left = -1.0
	if _busy:
		return
	if cur.done:
		_end(true)
	elif Input.is_action_just_pressed("cancel_mission"):
		_end(false)


func _end(paid: bool) -> void:
	_busy = true
	if paid and ride != "at":
		_reward()
		await get_tree().create_timer(0.7).timeout
	if game.game_state == "play" and active:
		await game.home.ui.fade(true)
		finish()
		game.home.ui.fade(false)
	_busy = false


func _reward() -> void:
	var r := cur.result()
	var stat: String = RIDES[ride][2]
	var pts := int(r.puan)
	var best := int(game.stats.get(stat, 0))
	var n := int(r.bilet)
	r["rekor"] = pts > best and pts > 0
	if r.rekor:
		game.stats[stat] = pts
		if best > 0:
			n += RECORD
	r["eski"] = best
	r["bilet"] = n
	r["ad"] = RIDES[ride][0]
	if int(r.get("yer", 0)) == 1:
		game.stats["carpisan_birinci"] = int(game.stats.get("carpisan_birinci", 0)) + 1
	add_tickets(n)
	game.life.fun(16.0 if ride == "tren" else 11.0, 3.0)
	card = r
	card_t = 9.0
	Sfx.play("mission_pass" if r.rekor else "chime", Vector3.INF, -5.0)
	print("[lunapark] %s: %d puan, %d bilet" % [ride, pts, n])


func add_tickets(n: int) -> void:
	tickets += n
	game.stats["lunapark_bilet"] = int(game.stats.get("lunapark_bilet", 0)) + n


## Oyuncaktan iner: oyuncu bindiği yerde durur.
func finish() -> void:
	if not active:
		return
	if ride == "at":
		game.life.fun(8.0, 1.0)
	_leave()


func _leave() -> void:
	active = false
	objective = ""
	time_left = -1.0
	cur.leave()
	cur = null
	var at := Vector3.ZERO
	for a: Array in _spots:
		if a[0] == ride:
			at = a[1]
	ride = ""
	var cam := game.camera
	cam.focus_on = false
	cam.focus_rate = 7.0
	if is_instance_valid(game.poyraz.held):
		game.poyraz.held.visible = true
		game.poyraz.release(at + Vector3(0, 0.1, 0))
		cam._pitch = -0.2


## Kayıt yüklenirken, ölünce ya da yakalanınca.
func reset() -> void:
	if active:
		_leave()
	open = false
	_busy = false
	card = {}
	card_t = 0.0
	pops.clear()


# ---------------------------------------------------------------- ödül gişesi

func _booth() -> void:
	if not open:
		prompt = "E: Ödül gişesi  (%d bilet)" % tickets
		if Input.is_action_just_pressed("talk"):
			open = true
			Sfx.play("switch", Vector3.INF, -8.0)
		return
	for k in PRIZES.size():
		if Input.is_action_just_pressed("weapon_%d" % (k + 1)):
			buy(k)
	if Input.is_action_just_pressed("talk"):
		open = false


func panel_text() -> String:
	var s := "ÖDÜL GİŞESİ   (%d bilet)\n" % tickets
	for k in PRIZES.size():
		var tail := "%d bilet" % PRIZES[k][1]
		if k == 2 and bear_on:
			tail = "sırtında"
		elif k == 3 and gold:
			tail = "senin"
		elif k == 4 and car_won:
			tail = "senin, kapıya getir"
		s += "\n%d   %s: %s" % [k + 1, PRIZES[k][0], tail]
	s += "\n\nAltın kartla bütün oyuncaklar bedava."
	return s + "\n\nE: KAPAT"


func buy(k: int) -> bool:
	if k == 4 and car_won:
		return _fetch_car()
	if (k == 3 and gold) or (k == 2 and bear_on) or (k == 1 and balloon_on):
		game.hud.show_message("Bu zaten sende.")
		return false
	var cost := int(PRIZES[k][1])
	if tickets < cost:
		game.hud.show_message("%d bilet daha gerekli." % (cost - tickets))
		Sfx.play("dry", Vector3.INF, -8.0)
		return false
	tickets -= cost
	Sfx.play("ride_ding", Vector3.INF, -4.0)
	var w := game.walker
	match k:
		0:
			if is_instance_valid(w):
				w.health = maxf(w.health, minf(w.health + 30.0, 100.0))
			game.life.fun(10.0)
			game.life.add_buff("Pamuk şeker", 6.0, 3.0)
			game.hud.show_message("Pamuk şeker: dişine yapıştı ama iyi geldi.")
		1:
			balloon_on = true
			_tint = BumperRink.COLS[randi() % BumperRink.COLS.size()]
			game.life.fun(8.0)
			game.hud.show_message("Balonu sıkı tut. Araca binersen uçar gider.")
		2:
			bear_on = true
			game.life.fun(20.0)
			game.life.add_buff("Peluş ayı", 8.0, 24.0)
			game.hud.show_message("Kocaman peluş ayı artık sırtında.")
		3:
			gold = true
			game.hud.show_message("Altın kart: bütün oyuncaklar artık bedava.")
		4:
			car_won = true
			game.stats["lunapark_araba"] = 1
			_fetch_car()
	return true


## Ödül arabası kapının önündeki yol kenarına gelir.
func _fetch_car() -> bool:
	if is_instance_valid(car) and not car.is_destroyed and car == game.player:
		return false
	if is_instance_valid(car) and not car.is_destroyed and car.global_position.distance_to(LunaparkSite.ORIGIN + CAR_XF) < 12.0:
		game.hud.show_message("Araban zaten kapının önünde.")
		return false
	if is_instance_valid(car) and not car.is_destroyed:
		game.abandoned.erase(car)
		car.queue_free()
	car = Vehicle.new()
	car.configure("carpisan")
	car.body_color = BumperRink.COLS[0]
	car.controls_enabled = false
	car.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), LunaparkSite.ORIGIN + CAR_XF)
	game.add_child(car)
	car.reset_physics_interpolation()
	game.abandoned.append(car)
	game.hud.show_message("Çarpışan araban kapının sağında, yol kenarında. Anahtarı üstünde.")
	return true


## Taşınan ödüller: ayı her yeni yürüyen modelin sırtına biner; balon, taşıyan yok olunca (araca binince,
## ölünce) elden kaçar ve gökyüzüne süzülür.
func _carry(delta: float) -> void:
	var w := game.walker
	var ok := is_instance_valid(w) and is_instance_valid(w._visual)
	if bear_on and ok and not is_instance_valid(bear):
		bear = LunaparkSite.spawn("ayi")
		bear.position = Vector3(0, 0.82, 0.3)
		w._visual.add_child(bear)
	if balloon_on:
		if is_instance_valid(balloon):
			_last = balloon.global_position
			var t := Time.get_ticks_msec() * 0.001
			balloon.rotation = Vector3(sin(t * 1.3) * 0.09, 0, sin(t * 1.7) * 0.12)
		elif ok and (_last == Vector3.ZERO or _who == w):
			_who = w
			balloon = LunaparkSite.spawn("balon", _tint)
			balloon.position = Vector3(0.34, 0.95, -0.12)
			w._visual.add_child(balloon)
		else:
			balloon_on = false
			var b := LunaparkSite.spawn("balon", _tint)
			b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(b)
			b.global_position = _last
			_free.append([b, 0.0])
			_last = Vector3.ZERO
			_who = null
	for k in range(_free.size() - 1, -1, -1):
		var b: Node3D = _free[k][0]
		_free[k][1] += delta
		b.position += Vector3(0.7, minf(float(_free[k][1]) * 1.5, 2.6), 0.25) * delta
		if float(_free[k][1]) > 25.0:
			b.queue_free()
			_free.remove_at(k)


# ---------------------------------------------------------------- harita ve kayıt

func blips() -> Array:
	if active:
		return []
	var out := [[LunaparkSite.ORIGIN, COLOR, 6.0, false]]
	if is_instance_valid(game.walker) and LunaparkSite.inside(game.walker.global_position):
		for a: Array in _spots:
			out.append([a[1], COLOR if a[0] != "gise" else Color(1.0, 0.82, 0.3), 4.0, false])
	return out


func get_state() -> Dictionary:
	return {"bilet": tickets, "altin": gold, "araba": car_won, "ayi": bear_on}


func set_state(v: Variant) -> void:
	reset()
	var d: Dictionary = v if v is Dictionary else {}
	tickets = maxi(int(d.get("bilet", 0)), 0)
	gold = bool(d.get("altin", false))
	car_won = bool(d.get("araba", false))
	car = null
	balloon_on = false
	_last = Vector3.ZERO
	_who = null
	if is_instance_valid(balloon):
		balloon.queue_free()
	if is_instance_valid(bear):
		bear.queue_free()
	bear = null
	bear_on = bool(d.get("ayi", false))
