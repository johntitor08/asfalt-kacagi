class_name Haul
extends Node3D
## Ağır Yük: şehrin güneyindeki tır garında bekleyen çekiciye bin, geri geri bir dorsenin altına gir ve bağla (E).
## Hangi dorseyi bağlarsan o yükün işini almış olursun. Yükü yazan depoya götür:
##  - perona geri geri yanaştırırsan "usta park" (ek ödeme ve yıldız), kolay şeride de bırakabilirsin,
##  - çarpma ve sert viraj yükü bozar; süre biterse ödeme düşer (soğuk zincirde yük de bozulur),
##  - depoda başka bir garın yükü seni bekler: ara vermeden taşıdıkça sefer serisi ödemeyi artırır.
## Beş yük türü var, her tür teslim edilince bir sonraki açılır. Dorse yereldir: online oyunda ötekiler görmez.

const COLOR := Color(1.0, 0.6, 0.2)
const KINDS := [
	{"id": "konteyner", "ad": "Konteyner", "ode": 650, "m": 0.9, "hassas": 0.55, "sure": 1.55, "kutle": 5600.0, "yuk_y": 0.42, "not": "Sağlam yük: tıra alışmak için."},
	{"id": "frigo", "ad": "Soğuk zincir", "ode": 900, "m": 1.1, "hassas": 0.9, "sure": 1.0, "kutle": 5600.0, "yuk_y": 0.45, "not": "Süre dar: geciken yük bozulmaya başlar."},
	{"id": "cam", "ad": "Cam", "ode": 1250, "m": 1.3, "hassas": 2.1, "sure": 1.5, "kutle": 5000.0, "yuk_y": 0.38, "not": "Çok kırılgan: sert viraj bile çatlatır."},
	{"id": "tanker", "ad": "Akaryakıt", "ode": 1650, "m": 1.6, "hassas": 1.25, "sure": 1.4, "kutle": 6800.0, "yuk_y": 0.7, "not": "Yakıt çalkalanır; tanker dağılırsa patlar."},
	{"id": "kasa", "ad": "Değerli yük", "ode": 2300, "m": 2.0, "hassas": 0.8, "sure": 1.45, "kutle": 6200.0, "yuk_y": 0.48, "not": "Yol kesenler peşine düşer."},
]
const PACE := 11.0             # süre hesabında ortalama hız (m/sn)
const PARK_TIME := 45.0
const PARK_BONUS := 0.3
const STREAK_STEP := 0.1
const STREAK_MAX := 5
const LATE := 0.6
const GOOD := 85.0             # yıldız için gereken sağlamlık
const AWAY_TIME := 40.0
const NEAR := 330.0
const FAR := 420.0
const REFILL := 60.0
const BANDITS := 3

var game: Game
var city: City
var enabled := true            # false (testler): garda kendiliğinden tır çıkmaz
var active := false
var prompt := ""
var objective := ""
var time_left := -1.0
var late := false
var cargo := 100.0
var kind := 0
var from := 0
var dest := 0
var pay := 0
var streak := 0
var load_: Dorse               # taşınan dorse
var truck: Vehicle             # garda bekleyen tır (yoksa null)
var parked := {}               # "avlu:sıra" -> Dorse (bekleyen yükler)
var done: Array[int] = [0, 0, 0, 0, 0]     # türe göre teslim sayısı
var stars: Array[int] = [0, 0, 0, 0, 0]    # türe göre en iyi yıldız
var bandits: Array[Vehicle] = []
var near_load: Dorse           # tırın hemen önündeki/üstündeki bağlanabilir dorse (gösterge)
var last := {}                 # son teslim (gösterge ve testler): odeme, yildiz, perona, saglam
var _marker: WorldMarker
var _target: WorldMarker
var _old: Array[Dorse] = []    # bırakılmış dorseler: uzaklaşınca silinir
var _left: Array[Vehicle] = []
var _t := 0.0
var _cd := 0.0
var _away := 0.0
var _hurt_cd := 0.0
var _beep := 0.0
var _say_cd := 0.0
var _bandit_cd := 0.0
var _bandits_left := 0
var _topple := 0.0
var _told := false
var _dests := {}               # "avlu:sıra" -> [hedef avlu, tür]
var _rng := RandomNumberGenerator.new()
var _layer: CanvasLayer
var _gauge: Gauge
var _pop := ""
var _pop_t := 0.0


func _ready() -> void:
	_rng.randomize()
	_marker = WorldMarker.new()
	_marker.color = COLOR
	_marker.height = 9.0
	_marker.radius = 0.9
	_marker.label = "AĞIR YÜK"
	_marker.label_size = 0.016
	_marker.position = HaulYard.spot(0, HaulYard.TRUCK_AT + Vector3(0, 0.05, -5.6))
	add_child(_marker)
	_target = WorldMarker.new()
	_target.color = COLOR
	_target.height = 40.0
	_target.radius = 1.6
	_target.label = "TESLİM"
	_target.label_size = 0.02
	_target.visible = false
	add_child(_target)
	_layer = CanvasLayer.new()
	_layer.layer = 3
	add_child(_layer)
	_gauge = Gauge.new()
	_gauge.h = self
	_gauge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_gauge)


## Taşınabilen en ileri tür: her türün ilk teslimi bir sonrakini açar.
func open_kind() -> int:
	for i in KINDS.size():
		if done[i] == 0:
			return i
	return KINDS.size() - 1


func my_truck() -> Vehicle:
	var c := game.player
	return c if is_instance_valid(c) and c.type == "tir" and not c.is_destroyed and game.in_car() else null


func target() -> Vector3:
	return HaulYard.LIST[dest].p if active else Vector3.INF


func pay_for(k: int, a: int, b: int) -> int:
	return roundi((float(KINDS[k].ode) + road(a, b) * float(KINDS[k].m)) / 10.0) * 10


## İki avlu arasındaki yol (m).
func road(a: int, b: int) -> float:
	var r := city.gps_route(HaulYard.LIST[a].p, HaulYard.LIST[b].p)
	var m := 0.0
	for i in range(1, r.size()):
		m += r[i].distance_to(r[i - 1])
	return m


# ---------------------------------------------------------------- bekleyen tır ve dorseler

func spawn_truck() -> Vehicle:
	var v := Vehicle.new()
	v.configure("tir")
	v.body_color = [Color(0.82, 0.2, 0.12), Color(0.12, 0.32, 0.62), Color(0.1, 0.42, 0.34), Color(0.86, 0.55, 0.1)][_rng.randi() % 4]
	v.controls_enabled = false
	v.transform = HaulYard.truck_xf()
	game.add_child(v)
	v.reset_physics_interpolation()
	truck = v
	return v


func _stream(me: Node3D) -> void:
	var p := me.global_position
	var gar := HaulYard.truck_xf().origin
	var d := gar.distance_to(p)
	if is_instance_valid(truck):
		if truck == game.player or truck.is_destroyed or truck.global_position.distance_to(gar) > 6.0:
			if truck != game.player and not game.abandoned.has(truck):
				game.abandoned.append(truck)
			truck = null
			_cd = REFILL
		elif d > FAR:
			truck.queue_free()
			truck = null
	elif enabled and not active and my_truck() == null and d < NEAR and _cd <= 0.0 and (d > 50.0 or game.play_time < 8.0) and _clear(gar):
		spawn_truck()
	for y in HaulYard.LIST.size():
		var far := HaulYard.spot(y, Vector3(0, 0, 30)).distance_to(p)
		for i in HaulYard.PICKS[y].size():
			var key := "%d:%d" % [y, i]
			var t: Dorse = parked.get(key) if is_instance_valid(parked.get(key)) else null
			if t == null:
				if enabled and far < NEAR and (far > 90.0 or not _dests.has(key)) and not (active and _on_dock(load_, y, i)):
					_fill(y, i)
			elif far > FAR:
				t.queue_free()
				parked.erase(key)
	for q in _old.duplicate():
		if not is_instance_valid(q):
			_old.erase(q)
		elif q.global_position.distance_to(p) > 75.0:
			q.queue_free()
			_old.erase(q)


## Perona yeni bir yük koyar. Garda her tür kendi peronundadır; depolarda açılmış türlerden biri bekler.
func _fill(y: int, i: int) -> Dorse:
	var k: int = i if y == 0 else _rng.randi_range(0, open_kind())
	var to := y
	while to == y:
		to = _rng.randi_range(0 if y != 0 else 1, HaulYard.LIST.size() - 1)
	return put(y, i, k, to)


func put(y: int, i: int, k: int, to: int) -> Dorse:
	var key := "%d:%d" % [y, i]
	if is_instance_valid(parked.get(key)):
		parked[key].queue_free()
	for q in _old.duplicate():  # peronda bırakılmış dorse yenisinin içinde kalmasın
		if is_instance_valid(q) and _on_dock(q, y, i):
			q.queue_free()
			_old.erase(q)
	var t := Dorse.create(KINDS[k].id)
	t.mass = float(KINDS[k].kutle)
	t.center_of_mass.y = float(KINDS[k].yuk_y)  # yüksek yük: hızlı virajda devrilir
	t.transform = HaulYard.dock_xf(y, HaulYard.PICKS[y][i])
	t.set_meta("yer", key)
	add_child(t)
	t.reset_physics_interpolation()
	parked[key] = t
	_dests[key] = [to, k]
	return t


## Dorse bu peronun yerini kaplıyor mu? İç içe konan iki dorseyi fizik motoru fırlatarak ayırır.
func _on_dock(t: Dorse, y: int, i: int) -> bool:
	if not is_instance_valid(t):
		return false
	var o := HaulYard.dock_xf(y, HaulYard.PICKS[y][i]).affine_inverse() * t.global_position
	return absf(o.x) < 3.0 and absf(o.z) < Dorse.LEN + 0.5


func _clear(p: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("vehicles"):
		if (n as Vehicle).global_position.distance_to(p) < 8.0:
			return false
	return true


# ---------------------------------------------------------------- bağlama

func _look_for_load(v: Vehicle) -> void:
	near_load = null
	var best := 13.0
	var at := Dorse.fifth_of(v)
	for key: String in parked:
		var t: Dorse = parked[key] if is_instance_valid(parked[key]) else null
		if t == null:
			continue
		var d := at.distance_to(t.pin_global())
		if d < best and (at - t.pin_global()).dot(-t.global_basis.z) > -1.2:
			best = d
			near_load = t
	if near_load == null:
		return
	var e: Array = _dests[near_load.get_meta("yer")]
	var k: int = e[1]
	var y := int(String(near_load.get_meta("yer")).get_slice(":", 0))
	var what := "%s  ·  %s  ·  %s" % [KINDS[k].ad, HaulYard.LIST[e[0]].ad, Economy.fmt(pay_for(k, y, e[0]))]
	if k > open_kind():
		prompt = "%s: kilitli (önce %s teslim et)" % [KINDS[k].ad, KINDS[k - 1].ad]
	elif near_load.reach(v) > 0.0 and absf(v.forward_speed) < 2.0:
		prompt = "E: Bağla  ·  " + what
		if pressed():
			begin(near_load)
	else:
		prompt = "Geri geri altına gir: " + what


func pressed() -> bool:
	return game.game_state == "play" and Input.is_action_just_pressed("talk")


## Dorseyi oyuncunun tırına bağlar ve işi başlatır.
func begin(t: Dorse) -> bool:
	var v := my_truck()
	if active or v == null:
		return false
	var why := game.sea.busy()
	if why != "":
		game.hud.show_message(why)
		return false
	var key := String(t.get_meta("yer"))
	var e: Array = _dests[key]
	dest = e[0]
	kind = e[1]
	from = int(key.get_slice(":", 0))
	parked.erase(key)
	load_ = t
	t.slosh = 2.4 if KINDS[kind].id == "tanker" else 0.0
	t.bumped.connect(_on_bump)
	t.hitch(v)
	v.protected = true
	active = true
	cargo = 100.0
	late = false
	pay = pay_for(kind, from, dest)
	time_left = roundf(road(from, dest) / PACE * float(KINDS[kind].sure)) + PARK_TIME
	_away = 0.0
	_topple = 0.0
	_hurt_cd = 1.0
	_bandits_left = BANDITS if KINDS[kind].id == "kasa" else 0
	_bandit_cd = 9.0
	Sfx.play("tir_bagla", t.pin_global(), 2.0)
	game.hud.flash_big(_upper(KINDS[kind].ad), COLOR, 1.6)
	var tip := "" if _told else " Virajı geniş al, dorse içeri keser."
	_told = true
	game.hud.show_message("%s, %s. %s%s" % [KINDS[kind].ad, HaulYard.LIST[dest].ad, KINDS[kind].not, tip])
	_place_target()
	print("[tir] basladi: %s, %s -> %s, %d TL, %d sn" % [KINDS[kind].id, HaulYard.LIST[from].ad, HaulYard.LIST[dest].ad, pay, roundi(time_left)])
	return true


static func _upper(s: String) -> String:
	return s.replace("i", "İ").replace("ı", "I").to_upper()


func _place_target() -> void:
	_target.visible = active
	if active:
		_target.global_position = HaulYard.spot(dest, Vector3(0, 0.05, -3.0))


# ---------------------------------------------------------------- yolda

func _on_bump(other: Node, dv: float) -> void:
	hurt(maxf(dv - 1.6, 0.0) * 5.0)
	if active and dv > 4.0:
		Sfx.play("crash_light", load_.global_position, -4.0, 0.8, 12.0)
	var v := other as Vehicle
	if active and v and not v.is_police and v.ai != null and not v.has_meta("suspect") and dv > 5.0:
		game.wanted.add_heat(0.35, "Kaza yapıp kaçıyorsun!")


## Çekicinin çarpması da yükü sarsar (Game._on_player_crashed çağırır).
func on_crash(dv: float) -> void:
	if active:
		hurt(maxf(dv - 2.5, 0.0) * 3.0)


func hurt(n: float) -> void:
	if not active or n <= 0.0 or _hurt_cd > 0.0:
		return
	_hurt_cd = 0.45
	_lose(n * float(KINDS[kind].hassas))


func _lose(n: float) -> void:
	var was := cargo
	cargo = maxf(cargo - n, 0.0)
	if was - cargo >= 1.0:
		_gauge.flash = 1.0
		if KINDS[kind].id == "cam":
			Sfx.play("crystal", load_.global_position, -4.0, 1.5, 10.0)
	if cargo <= 0.0:
		if KINDS[kind].id == "tanker":
			_blow_up()
		fail("Tanker patladı!" if KINDS[kind].id == "tanker" else "Yükten sağlam bir şey kalmadı.")


func _blow_up() -> void:
	var p := load_.global_position + Vector3.UP
	Combat.fireball(game, p)
	Sfx.play("explosion", p, 8.0, 0.8, 30.0)
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v.remote or v.freeze:
			continue
		var to := v.global_position - load_.global_position
		if to.length() < 16.0:
			v.apply_central_impulse((to.normalized() + Vector3.UP * 0.8) * v.mass * 7.0 * (1.0 - to.length() / 16.0))
			v.take_damage.call_deferred(70.0 * (1.0 - to.length() / 16.0))
	load_.visible = false


func fail(why: String) -> void:
	if not active:
		return
	streak = 0
	_end(true)
	if why != "":
		game.hud.show_message(why)
		Sfx.play("mission_fail", Vector3.INF, -4.0)
	print("[tir] bitti: %s" % why)


## Dorseyi çözer ve işi kapatır.
func _end(stop: bool) -> void:
	active = false
	objective = ""
	time_left = -1.0
	_target.visible = false
	if is_instance_valid(load_):
		var v := load_.truck
		load_.bumped.disconnect(_on_bump)
		load_.release(true)
		if load_.visible:
			_old.append(load_)
		else:
			load_.queue_free()
		if is_instance_valid(v):
			v.protected = false
	load_ = null
	for b in bandits:
		if is_instance_valid(b) and b != game.player:
			b.protected = false
			b.remove_meta("suspect")
			if b.ai is PursuerAI and not b.is_destroyed:
				(b.ai as PursuerAI).calm()
			_left.append(b)
	bandits.clear()
	_bandits_left = 0
	if stop:
		prompt = ""


## Dorse teslim yerinde mi? Döner: [peron mu, yana kayma (m), boyuna kayma (m), açı (rad), tamam mı]
func fit() -> Array:
	var best: Array = []
	for dock: bool in [true, false]:
		var bay := HaulYard.dock_xf(dest, HaulYard.DOCK_X) if dock else HaulYard.lane_xf(dest)
		var l := bay.affine_inverse() * load_.global_position
		var a := angle_difference(bay.basis.get_euler().y, load_.global_rotation.y)
		if not dock and absf(a) > PI * 0.5:  # şeride iki yönden de girilir
			a = angle_difference(PI, a)
		var ok := (absf(l.x) < 1.15 and l.z > -1.7 and absf(a) < 0.14) if dock else (absf(l.x) < 1.6 and absf(l.z) < HaulYard.LANE_SLACK and absf(a) < 0.25)
		var e := [dock, l.x, l.z, a, ok]
		if best.is_empty() or Vector2(l.x, l.z).length() < Vector2(best[1], best[2]).length():
			best = e
	return best


func _deliver(dock: bool) -> void:
	var whole := cargo / 100.0
	var k := (0.35 + 0.65 * whole) * (LATE if late else 1.0) * (1.0 + (PARK_BONUS if dock else 0.0) + STREAK_STEP * mini(streak, STREAK_MAX))
	var got := roundi(pay * k / 10.0) * 10
	var st := int(cargo >= GOOD) + int(not late) + int(dock)
	var first := done[kind] == 0
	done[kind] += 1
	stars[kind] = maxi(stars[kind], st)
	streak += 1
	last = {"odeme": got, "yildiz": st, "peron": dock, "saglam": cargo, "tur": kind}
	game.economy.add(got)
	game.stats["tir_teslim"] = int(game.stats.get("tir_teslim", 0)) + 1
	game.stats["tir_kazanc"] = int(game.stats.get("tir_kazanc", 0)) + got
	game.stats["tir_yildiz"] = stars.reduce(func(a: int, b: int) -> int: return a + b, 0)
	game.stats["tir_seri"] = maxi(int(game.stats.get("tir_seri", 0)), streak)
	Sfx.play("tir_hava", load_.global_position, 2.0)
	_end(false)
	game.hud.flash_big("%s   +%s" % ["★".repeat(st) + "☆".repeat(3 - st), Economy.fmt(got)], COLOR, 2.4)
	Sfx.play("mission_pass", Vector3.INF, -4.0)
	var next := ""
	if first and kind + 1 < KINDS.size():
		next = " Yeni yük açıldı: %s." % KINDS[kind + 1].ad
	var back := " Dönüş yükü 2 numaralı peronda." if dest != 0 else " Yeni yükler peronlarda."
	game.hud.show_message("Teslim edildi: yük %%%d sağlam%s%s.%s%s" % [roundi(last.saglam), ", usta park" if dock else "", ", geç kaldın" if late else "", next, back])
	print("[tir] teslim: %s yildiz %d, %d TL, saglam %.0f, seri %d" % [KINDS[kind].id, st, got, last.saglam, streak])
	game.saves.autosave()


func _work(delta: float) -> void:
	var v := load_.truck if is_instance_valid(load_) else null
	if not is_instance_valid(v) or v.is_destroyed:
		fail("Tır gitti: iş bitti.")
		return
	if game.story.active or game.missions.active or game.heist.active or game.derby.active:
		fail("")
		return
	if Input.is_action_just_pressed("cancel_mission"):
		fail("Yükü bıraktın.")
		return
	_topple = _topple + delta if load_.toppled() else 0.0
	if _topple > 1.5:
		fail("Dorse devrildi.")
		return
	time_left = maxf(time_left - delta, 0.0)
	if time_left <= 0.0:
		if not late:
			late = true
			game.hud.show_message("Geç kaldın: ödeme düştü." + (" Soğuk zincir kırıldı, yük bozuluyor!" if KINDS[kind].id == "frigo" else ""))
		if KINDS[kind].id == "frigo":
			_lose(1.6 * delta)
			if not active:
				return
	if KINDS[kind].id == "cam" and absf(load_.side_g) > 6.2:
		_lose((absf(load_.side_g) - 6.2) * 2.2 * delta)
		if not active:
			return
		if _say_cd <= 0.0:
			_say_cd = 4.0
			_pop = "CAMLAR KAYIYOR"
			_pop_t = 1.4
	if load_.global_basis.y.y < 0.985 and load_.linear_velocity.length() > 4.0:
		_pop = "DORSE YATIYOR"
		_pop_t = 0.6
	_run_over()
	if _bandits_left > 0 or not bandits.is_empty():
		_raid(delta, v)
	var in_yard := HaulYard.at(load_.global_position) == dest
	_target.visible = not in_yard
	if my_truck() != v:
		_away += delta
		objective = "Ağır yük  ·  tıra dön (%d)" % ceili(AWAY_TIME - _away)
		if _away > AWAY_TIME:
			fail("Yükü yolda bıraktın.")
		return
	_away = 0.0
	if not in_yard:
		objective = "%s  ·  %s" % [KINDS[kind].ad, HaulYard.LIST[dest].ad]
		return
	var f := fit()
	objective = "%s  ·  sarı perona geri geri yanaş ya da sağdaki şeride bırak" % KINDS[kind].ad
	if f[4] and absf(v.forward_speed) < 0.8:
		if game.wanted.stars > 0:
			prompt = "Polis peşindeyken yük teslim edilmez"
			return
		prompt = "E: Teslim et" + ("  ·  usta park +%30" if f[0] else "")
		if pressed():
			_deliver(f[0])


## Dorsenin süpürdüğü yayalar (çekicinin çarptıklarını Vehicle halleder).
func _run_over() -> void:
	if load_.linear_velocity.length() < 3.0:
		return
	var inv := load_.global_transform.affine_inverse()
	for p: Pedestrian in game.peds.peds:
		if not is_instance_valid(p) or p.is_destroyed or p.is_down:
			continue
		var l := inv * p.global_position
		if absf(l.x) < 1.7 and absf(l.z) < Dorse.LEN * 0.5 + 0.4 and absf(l.y) < 2.5:
			p.tumble(null, load_.linear_velocity * 0.7 + Vector3.UP * 2.5, 18.0)
			game.wanted.add_heat(0.5, "Yayaya çarptın!")


## Değerli yükün peşindeki araçlar: arkadan gelir, çarpar ve ateş eder.
func _raid(delta: float, v: Vehicle) -> void:
	for b in bandits.duplicate():
		if not is_instance_valid(b):
			bandits.erase(b)
		elif b.is_destroyed or b == game.player or (b.global_position.distance_to(v.global_position) > 240.0):
			bandits.erase(b)
			b.remove_meta("suspect")
			b.protected = false
			if b != game.player:
				b.controls_enabled = false
				if b.ai:
					b.ai.set_physics_process(false)
				game.abandoned.append(b)
	_bandit_cd -= delta
	if _bandits_left <= 0 or _bandit_cd > 0.0 or HaulYard.at(v.global_position) >= 0:
		return
	var info := city.random_spawn(v.global_position, 60.0, 120.0, get_tree().get_nodes_in_group("vehicles"))
	if info.is_empty():
		_bandit_cd = 1.0
		return
	_bandit_cd = 13.0
	if _bandits_left == BANDITS:
		game.hud.show_message("Yol kesenler! Durma, dorseyi üstlerine savur.")
	_bandits_left -= 1
	var b := Vehicle.new()
	b.configure("pickup" if _bandits_left % 2 == 0 else "sedan")
	b.body_color = Color(0.09, 0.08, 0.08)
	b.protected = true
	b.set_meta("suspect", true)
	b.transform = Transform3D(Basis.looking_at(info["dir"], Vector3.UP), (info["pos"] as Vector3) + Vector3.UP * 0.9)
	game.add_child(b)
	b.reset_physics_interpolation()
	var ai := PursuerAI.new()
	ai.player = v
	ai.setup(b, city, info["from"], info["to"])
	b.ai = ai
	b.add_child(ai)
	b.set_driver(null, _rng)
	b.set_rider(null, _rng)
	bandits.append(b)
	print("[tir] yol kesen geldi")


func _physics_process(delta: float) -> void:
	prompt = ""
	_cd -= delta
	_t -= delta
	_hurt_cd -= delta
	_say_cd -= delta
	_pop_t -= delta
	near_load = null
	var me := game.current_target()
	if not is_instance_valid(me) or game.game_state == "menu":
		return
	if _t <= 0.0:
		_t = 0.4
		_stream(me)
		var keep: Array[Vehicle] = []
		for b in _left:
			if is_instance_valid(b) and b != game.player:
				if b.global_position.distance_to(me.global_position) > 160.0:
					b.queue_free()
				else:
					keep.append(b)
		_left = keep
	_marker.visible = not active and is_instance_valid(truck) and my_truck() == null
	if game.game_state != "play":
		return
	if active:
		_work(delta)
	var v := my_truck()
	if v == null:
		return
	if not active:
		_look_for_load(v)
	# geri vites uyarısı
	_beep -= delta
	if v.forward_speed < -0.4 and v.throttle < -0.05 and _beep <= 0.0:
		_beep = 0.95
		Sfx.play("tir_geri", v.global_transform * Vector3(0, 0, 3), -14.0, 1.0, 6.0)


func _process(delta: float) -> void:
	_gauge.flash = maxf(_gauge.flash - delta * 2.0, 0.0)
	var v := my_truck()
	_gauge.visible = game.game_state == "play" and (active or (v != null and near_load != null))
	if _gauge.visible:
		_gauge.queue_redraw()


# ---------------------------------------------------------------- kayıt, harita

func get_state() -> Dictionary:
	return {"teslim": done.duplicate(), "yildiz": stars.duplicate(), "tanitim": _told}


func set_state(d: Dictionary) -> void:
	var a: Array = d.get("teslim", [])
	var b: Array = d.get("yildiz", [])
	for i in KINDS.size():
		done[i] = maxi(int(a[i]), 0) if i < a.size() else 0
		stars[i] = clampi(int(b[i]), 0, 3) if i < b.size() else 0
	_told = bool(d.get("tanitim", false))


func reset() -> void:
	if active:
		_end(true)
	for key: String in parked:
		if is_instance_valid(parked[key]):
			parked[key].queue_free()
	parked.clear()
	_dests.clear()
	for q in _old:
		if is_instance_valid(q):
			q.queue_free()
	_old.clear()
	for b in _left:
		if is_instance_valid(b):
			b.queue_free()
	_left.clear()
	if is_instance_valid(truck):
		truck.queue_free()
	truck = null
	streak = 0
	_cd = 0.0
	set_state({})


func blips() -> Array:
	var out: Array = []
	if active:
		out.append([_target.global_position, COLOR, 9.0, true])
		for b in bandits:
			if is_instance_valid(b):
				out.append([b.global_position, Color(1.0, 0.3, 0.2), 6.0, false])
	else:
		out.append([HaulYard.spot(0, Vector3(0, 0, 8)), COLOR, 6.0, false])
		if my_truck() != null:
			for y in range(1, HaulYard.LIST.size()):
				out.append([HaulYard.spot(y, Vector3(0, 0, 8)), COLOR.darkened(0.2), 5.0, false])
	return out


## Gösterge: yükün durumu ve seri; avluda ve bağlarken tırla dorsenin kuşbakışı görünüşü.
class Gauge extends Control:
	var h: Haul
	var flash := 0.0

	func _draw() -> void:
		var v := h.my_truck()
		if h.active:
			_cargo()
		if h._pop_t > 0.0:
			Ui.draw(self, Ui.DAR, Vector2((size.x - Ui.text_w(Ui.DAR, h._pop, 38)) * 0.5, size.y * 0.3), h._pop, 38, Color(1.0, 0.62, 0.3, clampf(h._pop_t * 2.5, 0.0, 1.0)), 9)
		if v == null:
			return
		if h.active and is_instance_valid(h.load_) and HaulYard.at(h.load_.global_position) == h.dest:
			var f := h.fit()
			var bay := HaulYard.dock_xf(h.dest, HaulYard.DOCK_X) if f[0] else HaulYard.lane_xf(h.dest)
			if f[0] or Vector2(f[1], f[2]).length() < 16.0:
				_plan(bay, h.load_, v, f[4], f[0])
		elif not h.active and h.near_load != null:
			_plan(h.near_load.global_transform, h.near_load, v, h.near_load.reach(v) > 0.0, false)

	func _cargo() -> void:
		var w := 330.0
		var o := Vector2((size.x - w) * 0.5, size.y - 198.0)
		var k := h.cargo / 100.0
		var col := Ui.KIRMIZI if k < 0.4 or flash > 0.5 else Haul.COLOR
		draw_rect(Rect2(o, Vector2(w, 62)), Color(Ui.ASFALT, 0.82))
		draw_rect(Rect2(o, Vector2(5, 62)), col)
		Ui.draw(self, Ui.DAR, o + Vector2(20, 29), Haul.KINDS[h.kind].ad, 24, Ui.BOYA)
		var pct := "%%%d" % ceili(h.cargo)
		Ui.draw(self, Ui.DAR, o + Vector2(w - 16.0 - Ui.text_w(Ui.DAR, pct, 26), 30), pct, 26, col)
		if h.streak > 0:
			var s := "seri x%d" % (h.streak + 1)
			Ui.draw(self, Ui.DAR, o + Vector2(w - 84.0 - Ui.text_w(Ui.DAR, s, 17), 28), s, 17, Color(Ui.BOYA, 0.75))
		var bar := Rect2(o + Vector2(20, 43), Vector2(w - 36, 8))
		draw_rect(bar, Color(1, 1, 1, 0.14))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * k, 8)), col)
		var x := bar.position.x + bar.size.x * Haul.GOOD / 100.0
		draw_rect(Rect2(x - 1.0, bar.position.y - 3.0, 2.0, 14.0), Color(Ui.BOYA, 0.8))

	## ref: yukarı baktırılan yer (peron ya da dorse; ön -Z yukarıda).
	func _plan(ref: Transform3D, d: Dorse, v: Vehicle, ok: bool, dock: bool) -> void:
		var box := Rect2(24.0, size.y * 0.5 - 158.0, 212.0, 268.0)
		draw_rect(box, Color(Ui.ASFALT, 0.86))
		var c := box.position + Vector2(box.size.x * 0.5, box.size.y * 0.64)
		var inv := ref.affine_inverse()
		var m := 9.6
		var green := Color(0.45, 0.95, 0.5)
		var goal := green if ok else Color(1.0, 0.82, 0.25)
		var hw := 1.75 if dock or not h.active else 2.1
		var hl := Dorse.LEN * 0.5 + (0.4 if dock or not h.active else 4.6)
		if h.active:
			draw_rect(Rect2(c - Vector2(hw, hl) * m, Vector2(hw, hl) * 2.0 * m), Color(goal, 0.16))
			draw_rect(Rect2(c - Vector2(hw, hl) * m, Vector2(hw, hl) * 2.0 * m), goal, false, 2.0)
			if dock:
				draw_rect(Rect2(box.position.x + 14.0, c.y + (hl + 0.1) * m, box.size.x - 28.0, 7.0), Color(Ui.BOYA, 0.65))
		_shape(inv * d.global_transform, c, m, box, 1.25, -Dorse.LEN * 0.5, Dorse.LEN * 0.5, Color(Haul.COLOR, 0.9))
		_shape(inv * v.global_transform, c, m, box, 1.2, -3.0, -0.5, Color(0.92, 0.93, 0.95))
		_shape(inv * v.global_transform, c, m, box, 0.55, -0.5, 3.0, Color(0.6, 0.63, 0.68))
		if not h.active:
			var a := inv * d.pin_global()
			draw_circle(c + Vector2(a.x, a.z) * m, 5.0, goal)
			var q := inv * Dorse.fifth_of(v)
			var at := c + Vector2(q.x, q.z) * m
			if box.has_point(at):
				draw_arc(at, 8.0, 0.0, TAU, 20, goal, 2.5)
		draw_rect(box, Color(goal, 0.5), false, 1.5)

	func _shape(t: Transform3D, c: Vector2, m: float, box: Rect2, hw: float, z0: float, z1: float, col: Color) -> void:
		var pts := PackedVector2Array()
		for q: Vector2 in [Vector2(-hw, z0), Vector2(hw, z0), Vector2(hw, z1), Vector2(-hw, z1)]:
			var p := t * Vector3(q.x, 0, q.y)
			pts.append(c + Vector2(p.x, p.z) * m)
		var clip := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
		for poly: PackedVector2Array in Geometry2D.intersect_polygons(pts, clip):
			draw_colored_polygon(poly, col)
