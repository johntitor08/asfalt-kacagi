class_name Prison
extends Node3D
## Firar. Üç ve daha çok yıldızla yakalanınca ya kefalet ödenir (parası yetene sorulur) ya da Kayalık Cezaevi'nde
## uyanılır. Orada ranzanın başında kefalet ödenir, ceza çekilir ya da uyunur. Dört kaçış yolu vardır:
##  - tünel: yemekhaneden kaşık, afişin arkasını kaz, toprağı bahçedeki tarha dök (kazılan yer kayda girer);
##  - kapı: çamaşırhaneden üniforma, bir gardiyanın cebinden kart, ana kapıdan yürüyüp çık;
##  - sur: atölyeden ip, gece projektörlerden (ya da elektriği kesip karanlıkta) güney surundan aş;
##  - tel: idaredeki dolaptan tel makası, doğu surunun yıkık yerindeki çiti kes.
## Bahçedeki Dayı yolları anlatır; Fitil parayla kavga çıkarır, gardiyanlar başına koşar.
## Gardiyanlar (PrisonGuard) yasak bir iş görürse kovalar; yakalarsa hücreye dönersin, üstündekiler gider.
## Dışarıda sayımın eksik çıkmasına az zaman vardır; sonra polis arar. Anakaraya çıkıp izini kaybettirince firar tamam.
## Liman'daki "TESLİM OL" işaretinden suç işlemeden de girilir.

const COLOR := Color(1.0, 0.55, 0.15)
const SPOT := [Vector2i(15, 5), Vector2i(15, 6)]
const STARS := 3                       # bu yıldızdan sonra cezaevi
const BAIL := {3: 1500, 4: 2500, 5: 4000}
const DAY := Vector2(7.0, 21.0)
const DIG_TIME := 21.0
const POCKET := 1.0 / 3.0              # toprak cebe bu kadar sığar
const DIG_NOISE := 9.5
const RUN_NOISE := 8.0                 # yasak yerde koşunca duyulur
const PICK_TIME := 2.2
const CARD_TIME := 1.1
const DARK_TIME := 45.0
const CALM := 6.0                      # kovalarken görülmeden geçen süre
const HEAD_START := {"tunel": 75.0, "kapi": 50.0, "sur": 45.0, "tel": 45.0}
const PAY_FIRST := 4000
const PAY := 1000
const PAY_CLEAN := 1500
const WAYS := ["tunel", "kapi", "sur", "tel"]
const WAY_NAMES := {"tunel": "tünel", "kapi": "ana kapı", "sur": "sur", "tel": "tel çit"}
const CUT_TIME := 8.0
const CUT_NOISE := 7.0
const ASK_TIME := 20.0                 # seçmeyen cezaevine gider
const ROPE_GAP := 0.42       # tırmanırken göğüsle ip arası
const FITIL_PAY := 150
const FITIL_WAIT := 60.0
const FIGHT := 18.0                    # Fitil bu kadar bağırır
const WATCH := 8.0                     # varan gardiyan bu kadar başında durur
const TIPS := [
	"Dayı: \"Afişin arkasındaki sıva çürük. Yemekhaneden bir kaşık al, kaz. Toprağı cebinde tutma, bahçedeki tarha dök.\"",
	"Dayı: \"Çamaşırhanede gardiyan üniforması var. Birinin arkasından yaklaşıp kartını al, ana kapıdan selam verip çık.\"",
	"Dayı: \"Atölyede ip var. Gece güney surundan aşılır. Projektörden korkuyorsan idaredeki şalteri indir.\"",
	"Dayı: \"Doğu surunun yıkık yerine tel çektiler. İdaredeki dolapta tel makası asılı. Devriye geçsin, sonra kes.\"",
	"Dayı: \"Ağırlıkların oradaki Fitil'e yüz elli ver, kavga çıkarır. Bütün gardiyanlar başına koşar, meydan sana kalır.\"",
	"Dayı: \"Üniformayla bile burunlarının dibine girme, koşma. Seni yakından tanırlar.\"",
	"Dayı: \"Doğudaki koyda, bir de iskelede tekne olur. Sayım başlamadan karşıya geç.\"",
]

var game: Game
var city: City
var enabled := true                    # false (testler): yakalanınca cezaevine düşülmez
var marker: WorldMarker
var ui: PrisonHud
var site: PrisonSite
var guards: Array[PrisonGuard] = []
var inmates: Array[PrisonInmate] = []
var state := "bos"                     # bos / ic / kacis
var active := false
var open := false                      # ranzanın başı: seçenekler
var objective := ""
var time_left := -1.0
var prompt := ""

var stars := 3
var volunteer := false
var items := {"kasik": false, "uniforma": false, "kart": false, "ip": false, "makas": false}
var dig := 0.0                         # 0..1 tünel (kayda girer)
var soil := 0.0                        # cepteki toprak (0..1)
var ways: Array[int] = [0, 0, 0, 0]       # her yoldan kaç firar
var route := ""
var digging := 0.0                     # son kazıştan beri kalan görünme süresi
var cut := 0.0                         # 0..1 kesilen tel
var cutting := 0.0                     # son kesişten beri kalan görünme süresi
var asking := false                    # yakalandı: kefalet mi cezaevi mi
var fitil_t := 0.0                     # Fitil'in yeniden kavga çıkarmasına kalan süre
var fight_t := 0.0                     # süren kavga
var chase := false
var beam_sus := 0.0
var noise_at := Vector3.ZERO
var hold := ""                         # basılı tutulan iş
var hold_t := 0.0
var picked := false                    # hücre kilidi bu gece kurcalandı
var last_end := ""                     # testler için
var _unseen := 0.0
var _dig_t := 0.0
var _step_t := 0.0
var _siren_t := 0.0
var _counted := false                  # sayım yapıldı: aranıyorsun
var _stash := {}
var _tip := 0
var _busy := false
var _choice := 0
var _ask_t := 0.0
var _heat_cd := 0.0
var _hint_cd := 0.0
var _warned := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 8.0
	marker.radius = 1.0
	marker.label = "TESLİM OL"
	marker.position = city.curb_sign_xf(SPOT[0], SPOT[1], City.BLOCK * 0.5) * Vector3(2.4, 0.0, -1.2)
	add_child(marker)
	ui = PrisonHud.new()
	ui.prison = self
	add_child(ui)


# ---------------------------------------------------------------- sorular

func inside() -> bool:
	return state == "ic"


func takes(n: int) -> bool:
	return enabled and not game.online.active and (n >= STARS or state == "kacis")


func is_night() -> bool:
	return game.daynight.hours < DAY.x or game.daynight.hours >= DAY.y


func bail() -> int:
	return 0 if volunteer else int(BAIL[clampi(stars, 3, 5)])


func days() -> int:
	return clampi(stars - 2, 1, 3)


## Oyuncunun yaptığı iş gardiyanın gözünde ne kadar yanlış (0: hiç).
func wrong(g: PrisonGuard) -> float:
	var w := game.walker
	if site == null or not is_instance_valid(w):
		return 0.0
	if digging > 0.0 or cutting > 0.0:
		return 2.2
	var run := Vector2(w.velocity.x, w.velocity.z).length() > 5.0
	if items.uniforma and state == "ic":
		return 1.2 if g.dist_to_target < 2.8 or (run and g.dist_to_target < 9.0) else 0.0
	var z := site.zone(w.global_position)
	if z == "hucre" or z == "dis":
		return 0.0
	if z == "yasak" or site.night:
		return 0.35 if site.dark > 0.0 else 1.0
	return 0.0


func reason() -> String:
	if digging > 0.0:
		return "Kazarken gördüler! Kaç!"
	if cutting > 0.0:
		return "Teli keserken gördüler! Kaç!"
	if items.uniforma:
		return "Üniformanın içindekini tanıdılar! Kaç!"
	return "Gardiyan seni yasak bölgede gördü! Kaç!"


func suspicion() -> float:
	if chase:
		return 1.0
	var s := beam_sus
	for g in guards:
		if is_instance_valid(g):
			s = maxf(s, g.sus)
	return s


## Anakaraya çıkıldı mı?
static func ashore(p: Vector3) -> bool:
	return p.x < City.SEA_X - 1.0 or p.x > City.COAST_X + 3.0


func target() -> Vector3:
	return Vector3(City.SEA_X - 5.0, 0.0, Marina.Z) if state == "kacis" and game.current_target() is Vehicle else Vector3.INF


func blips() -> Array:
	if state == "ic":
		return []
	if state == "kacis":
		return [[Vector3(City.SEA_X - 5.0, 0.0, Marina.Z), COLOR, 9.0, true], [PrisonSite.dock() + Vector3(-9, 0, 0), Sea.COLOR, 7.0, false],
			[PrisonSite.cove() + Vector3(14, 0, 0), Sea.COLOR, 7.0, false]]
	return [[marker.global_position, COLOR, 6.0, false], [PrisonSite.CENTER, COLOR, 7.0, false]]


func block() -> String:
	if game.online.active:
		return "Online oynarken cezaevine girilmez."
	return game.sea.busy()


# ---------------------------------------------------------------- her kare

func _physics_process(delta: float) -> void:
	prompt = ""
	var was := open
	open = asking
	if asking:
		_ask_t -= delta
		if Input.is_action_just_pressed("weapon_1"):
			_choice = 1
		elif Input.is_action_just_pressed("weapon_2") or _ask_t <= 0.0:
			_choice = 2
		return
	_heat_cd = maxf(_heat_cd - delta, 0.0)
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	var me := game.current_target()
	if not is_instance_valid(me):
		return
	_near_site(me)
	marker.visible = state == "bos"
	if game.game_state != "play" or _busy:
		return
	if site:
		_clock()
	if state != "bos" and is_instance_valid(game.walker):  # dar yerde kamera karakterin içine girmesin
		game.walker._visual.visible = game.camera._cam.global_position.distance_to(game.walker.global_position + Vector3.UP * 1.5) > 1.0
	match state:
		"bos":
			_outside(me)
		"ic":
			_inside(delta, was)
		"kacis":
			_flee(me, delta)


## İçerisi oyuncu yaklaşınca kurulur, uzaklaşınca silinir.
func _near_site(me: Node3D) -> void:
	var d := Vector2(me.global_position.x - PrisonSite.CENTER.x, me.global_position.z - PrisonSite.CENTER.z).length()
	if site == null and d < 150.0:
		_build()
	elif site and d > 200.0 and state != "ic":
		_drop()


func _build() -> void:
	site = PrisonSite.new()
	site.make(is_night())
	add_child(site)


func _drop() -> void:
	guards.clear()
	inmates.clear()
	if site:
		site.queue_free()
	site = null


func _clock() -> void:
	var n := is_night()
	if site.night != n:
		site.night = n
		picked = false
		_warned = false
		for i in inmates:
			i.settle(n)
		if state == "ic":
			Sfx.play("cezaevi_zil", Vector3.INF, -8.0)
			_say("Yat zili çaldı: hücrenden çıkman yasak." if n else "Sayım bitti. Bahçe ve yemekhane serbest.")
	elif state == "ic" and not n and not _warned and game.daynight.hours > DAY.y - 0.6:
		_warned = true
		_say("Yat ziline az kaldı: hücrene dön ya da görünme.")
	# gece hücre kapısı, oyuncu içerideyse kilitlenir
	var w := game.walker
	if state == "ic" and is_instance_valid(w):
		var c := site.cell_of(w.global_position)
		if not n or picked:
			site.set_cell_door(true)
		elif site.at(c) == "c":
			site.set_cell_door(false)


func _say(t: String) -> void:
	game.hud.show_message(t)


func _outside(me: Node3D) -> void:
	if me is OnFoot and _ready_walker() and _near(marker.global_position, me) < 2.4:
		var r := block()
		prompt = "E: Teslim ol (Kayalık Cezaevi: kaçmayı dene, istersen hemen çık)"
		if Input.is_action_just_pressed("talk"):
			if r != "":
				_say(r)
			else:
				surrender()
	elif PrisonSite.within(me.global_position) and enabled and _heat_cd <= 0.0:
		_heat_cd = 25.0
		game.wanted.add_heat(4.5, "Cezaevine izinsiz girdin!")


func _near(p: Vector3, me: Node3D) -> float:
	return Vector2(me.global_position.x - p.x, me.global_position.z - p.z).length()


func _ready_walker() -> bool:
	var w := game.walker
	return is_instance_valid(w) and not w.in_car_anim() and not w.is_down and not w.is_destroyed and w.controls_enabled


# ---------------------------------------------------------------- giriş ve çıkış

## Yakalanınca sorulur, true: kefalet. Parası yetmeyen ve firar ederken yakalanan doğrudan cezaevine gider.
func ask(n: int) -> bool:
	if state == "kacis" or game.economy.money < int(BAIL[clampi(n, 3, 5)]):
		return false
	stars = maxi(n, STARS)
	volunteer = false
	_choice = 0
	_ask_t = ASK_TIME
	asking = true
	game.hud.hide_big()
	while asking and _choice == 0:
		await get_tree().physics_frame
	asking = false
	open = false
	print("[firar] secim: ", "kefalet" if _choice == 1 else "cezaevi")
	return _choice == 1


## Kefaleti öder, cezaevine hiç girmeden şehirde devam eder.
func bail_out() -> void:
	var f := bail()
	game.economy.add(-f)
	last_end = "kefalet"
	game._respawn("Kefalet ödeyip serbest kaldın: %s. Silahların sende." % Economy.fmt(-f))


func surrender() -> void:
	_busy = true
	game.walker.controls_enabled = false
	await game.home.ui.fade(true)
	_busy = false
	if state == "bos" and is_instance_valid(game.walker):
		arrest(3, true)
	game.home.ui.fade(false)


## Oyuncu hücresinde uyanır.
func arrest(n: int, by_will := false) -> void:
	var again := state == "kacis"
	stars = maxi(n, STARS)
	volunteer = by_will or (again and volunteer)
	game.hud.hide_big()
	game.roadblocks.reset()
	game.heli.reset()
	game.sea.patrol.clear()
	game.wanted.reset()
	if _stash.is_empty():
		var a := game.arsenal
		_stash = {"own": a.owned.duplicate(), "mag": a.mag.duplicate(), "res": a.reserve.duplicate(), "cur": a.current}
	_disarm()
	OnFoot.uniform = "mahkum"
	if is_instance_valid(game.walker):
		game.walker.queue_free()
	if is_instance_valid(game.player):
		game.player.queue_free()
	game.player = null
	if site == null:
		_build()
	_people()
	game._spawn_walker(site.center(Vector2i(30, 4)) + Vector3.UP * 0.1, 100.0)
	game.camera.yaw = PI
	game.walker._visual.rotation.y = PI
	game.game_state = "play"
	state = "ic"
	active = true
	time_left = -1.0
	picked = false
	_counted = false
	chase = false
	route = ""
	_empty()
	game.stats["hapis"] = int(game.stats.get("hapis", 0)) + 1
	Sfx.play("cezaevi_kapi", Vector3.INF, -4.0)
	_say("Kayalık Cezaevi. Kefalet öde, cezanı çek ya da bir yol bul. Bahçedeki Dayı yolları bilir.")
	print("[firar] cezaevi: %d yildiz, gonullu %s" % [stars, volunteer])


func _disarm() -> void:
	var a := game.arsenal
	a.owned.assign([false, false, false])
	a.current = -1
	a.reloading = 0.0


func _empty() -> void:
	for k: String in items:
		items[k] = false
	soil = 0.0
	digging = 0.0
	cut = 0.0
	cutting = 0.0
	hold = ""
	hold_t = 0.0
	beam_sus = 0.0
	if site:
		site.uniform.visible = true
		site.rope_coil.visible = true
		site.cutter.visible = true
		site.cut_fence(false)
		site.set_gate(false)
		site.rope.visible = false
		site.hole.visible = dig >= 1.0
		site.poster.visible = dig < 1.0


func _people() -> void:
	if guards.is_empty():
		for r: Array in PrisonSite.ROUTES:
			var g := PrisonGuard.new()
			g.site = site
			g.prison = self
			g.route = r
			g.position = site.center(r[0]) + Vector3.UP * 0.06
			site.add_guard(g)
			guards.append(g)
	else:
		for k in guards.size():
			guards[k].global_position = site.center(PrisonSite.ROUTES[k][0]) + Vector3.UP * 0.06
			guards[k].reset_physics_interpolation()
	for g in guards:
		g.chasing = false
		g.has_card = true
		g.calm()
	fight_t = 0.0
	if inmates.is_empty():
		var c := func(x: float, y: float) -> Vector3: return PrisonSite.corner() + Vector3(x * HeistSite.C, 0.06, y * HeistSite.C)
		var seat := StreetLife.seat_lift()
		var e := Vector3(1, 0, 0)
		var s := Vector3(0, 0, 1)
		for q: Array in [[[c.call(12.6, 20.4), e, "", 0.0], [c.call(24.5, 5.2), s, "", 0.0], "Dayı"], [[c.call(22.3, 18.5), e, "yes", 0.0], [c.call(12.3, 5.2), s, "", 0.0]],
				[[c.call(22.1, 19.6), Vector3(0.8, 0, -0.6), "", 0.0], [c.call(13.5, 5.4), s, "", 0.0]], [[c.call(13.0, 13.92), -s, "sit", seat], [c.call(16.4, 5.2), s, "", 0.0]],
				[[c.call(16.3, 13.08), s, "sit", seat], [c.call(17.5, 5.4), s, "", 0.0]], [[c.call(9.5, 20.5), s, "yes", 0.0], [c.call(20.6, 5.3), s, "", 0.0], "Fitil"]]:
			var i := PrisonInmate.new()
			i.setup(city, Vector2i.ZERO, 0, 1, _rng)
			i.title = q[2] if q.size() > 2 else ""
			i.day_at = q[0]
			i.night_at = q[1]
			i.position = (q[0][0] as Vector3) - site.base
			site.add_child(i)
			inmates.append(i)
	for i in inmates:
		i.settle(site.night)


## Cezaevinden kurallı çıkış: şehirde yeni bir araçla devam edilir.
func _release(text: String, why: String) -> void:
	_end(why)
	game._respawn(text)


func pay_bail() -> bool:
	var f := bail()
	if game.economy.money < f:
		_say("Kefalet %s. Paran yetmiyor: cezanı çek ya da kaç." % Economy.fmt(f))
		return false
	if f > 0:
		game.economy.add(-f)
	_give_back()
	_release("Serbestsin. " + ("Ziyaretin bitti." if volunteer else "Kefalet: %s. Silahların geri verildi." % Economy.fmt(-f)), "kefalet")
	return true


func serve() -> void:
	var lost := false
	if not volunteer:
		for i in [1, 2]:
			lost = lost or bool(_stash.own[i])
	_give_back()
	if not volunteer:
		game.arsenal.confiscate()
	game.daynight.hours = 9.0
	_release("Cezanı çektin: %d gün.%s" % [days(), " Ağır silahlarına el konuldu." if lost else ""], "ceza")


func _give_back() -> void:
	if not _stash.is_empty():
		game.arsenal.set_state(_stash.own, _stash.mag, _stash.res, _stash.cur)
	_stash = {}


func _end(why: String) -> void:
	last_end = why
	print("[firar] bitti: ", why)
	state = "bos"
	active = false
	open = false
	objective = ""
	time_left = -1.0
	chase = false
	_empty()
	_dress("")
	if is_instance_valid(game.walker):
		game.walker._visual.visible = true
	game.weather._rain_fx.visible = true
	for g in guards:
		if is_instance_valid(g):
			g.queue_free()
	for i in inmates:
		if is_instance_valid(i):
			i.queue_free()
	guards.clear()
	inmates.clear()


func _dress(kind: String) -> void:
	if OnFoot.uniform == kind:
		return
	OnFoot.uniform = kind
	if is_instance_valid(game.walker) and not game.walker.is_queued_for_deletion():
		game.walker.relook()


## Dışarıda ölmek, aracın patlaması: firar yarım kalır (ağır silahlar cezaevinde kalır).
func fail(_msg: String) -> void:
	if state == "bos":
		return
	_give_back()
	if not volunteer:
		game.arsenal.confiscate()
	_end("yarim")


# ---------------------------------------------------------------- içeride

func _inside(delta: float, was: bool) -> void:
	var w := game.walker
	if not is_instance_valid(w):
		return
	var p := w.global_position
	digging = maxf(digging - delta, 0.0)
	cutting = maxf(cutting - delta, 0.0)
	_fight(delta)
	game.weather._rain_fx.visible = not site.roofed(game.camera._cam.global_position) and not site.roofed(p)
	for g in guards:
		g.target = w
	if site.zone(p) == "dis":
		_out(side(p))
		return
	_beams(p, delta)
	_step_t -= delta
	if _step_t <= 0.0 and not chase and not items.uniforma and Vector2(w.velocity.x, w.velocity.z).length() > 5.0 and (site.night or site.zone(p) == "yasak"):
		_step_t = 0.5
		noise(p, RUN_NOISE)
	if chase:
		_chase(delta)
	_objective(p)
	if not _ready_walker():
		hold = ""
		return
	if site.at(site.cell_of(p)) == "c" and site.center(PrisonSite.BUNK).distance_to(p) < 2.1 and not chase:
		_board(was)
	_use(w, p, delta)


## Dışarı hangi yandan çıkıldı?
static func side(p: Vector3) -> String:
	var x := (p.x - PrisonSite.corner().x) / HeistSite.C
	return "kapi" if x < 2.0 else ("tel" if x > PrisonSite.ROWS[0].length() - 2.0 else "sur")


func _objective(p: Vector3) -> void:
	var have: Array[String] = []
	for e: Array in [["kasik", "kaşık"], ["uniforma", "üniforma"], ["kart", "kart"], ["ip", "ip"], ["makas", "tel makası"]]:
		if items[e[0]]:
			have.append(e[1])
	var z := site.zone(p)
	var head := "KOVALANIYORSUN  ·  gözden kaybol" if chase else ("CEZAEVİ" if z != "yasak" or items.uniforma else "YASAK BÖLGE  ·  görünme")
	if site.night and z != "hucre" and not chase and not items.uniforma:
		head = "GECE YASAĞI  ·  görünme"
	objective = head + ("  ·  üstünde: " + ", ".join(have) if have.size() > 0 else "") + ("  ·  cebin toprak dolu" if soil >= 1.0 else "")
	if fight_t > 0.0 and not chase:
		objective = head + "  ·  gardiyanlar Fitil'in başında"
	elif have.is_empty() and not chase and z != "yasak":
		objective = head + "  ·  " + ("tünel %%%d" % roundi(dig * 100.0) if dig > 0.0 else "ranzada seçenekler, bahçede Dayı")


func _beams(p: Vector3, delta: float) -> void:
	var bad: bool = site.lit(p) and not items.uniforma and site.zone(p) != "hucre"
	beam_sus = clampf(beam_sus + (1.0 if bad else -0.4) * delta, 0.0, 1.0)
	if beam_sus >= 1.0 and not chase:
		beam_sus = 0.0
		start_chase("Projektör seni buldu! Kaç!")


func start_chase(msg: String) -> void:
	if state != "ic" or chase:
		return
	chase = true
	_unseen = 0.0
	_siren_t = 0.0
	hold = ""
	var p := game.walker.global_position
	for g in guards:
		g.chasing = g.global_position.distance_to(p) < 30.0
		g.heard = Vector3.INF
		g.fight_t = 0.0
	_say(msg)
	print("[firar] kovalama: ", msg)


func _chase(delta: float) -> void:
	_siren_t -= delta
	if _siren_t <= 0.0:
		_siren_t = 2.4
		Sfx.play("cezaevi_siren", PrisonSite.CENTER + Vector3.UP * 10.0, -4.0, 1.0, 60.0)
	var seen := site.lit(game.walker.global_position)
	for g in guards:
		seen = seen or (g.chasing and g.sees_target)
	_unseen = 0.0 if seen else _unseen + delta
	if _unseen > CALM:
		chase = false
		for g in guards:
			g.chasing = false
			g.sus = 0.0
			g._path_t = 0.0
		_say("İzini kaybettiler.")
		print("[firar] kovalama bitti")


## Gardiyan yetişti: hücreye dönüş.
func capture() -> void:
	if state != "ic" or _busy:
		return
	_busy = true
	game.walker.controls_enabled = false
	Sfx.play("cezaevi_duduk", game.walker.global_position + Vector3.UP * 1.6, 0.0)
	await game.home.ui.fade(true)
	_busy = false
	if state == "ic" and is_instance_valid(game.walker):
		_back_to_cell()
	game.home.ui.fade(false)


func _back_to_cell() -> void:
	var found := digging > 0.0
	chase = false
	if found:
		dig = maxf(dig - POCKET, 0.0)
	_empty()
	_dress("mahkum")
	picked = false
	_people()
	var w := game.walker
	w.global_position = site.center(Vector2i(30, 4)) + Vector3.UP * 0.1
	w.velocity = Vector3.ZERO
	w.controls_enabled = true
	w.reset_physics_interpolation()
	game._set_target(w)
	last_end = "yakalandi"
	_say("Yakalandın: hücrene döndün, üstündekiler gitti." + (" Deliğin bir kısmını kapattılar." if found else ""))
	print("[firar] hucreye dondu")


## Gürültü: yakındaki gardiyan bakmaya gelir.
func noise(p: Vector3, far: float) -> void:
	noise_at = p
	var goal := site.center(PrisonSite.FRONT) if site.zone(p) == "hucre" else p
	var best: PrisonGuard = null
	for g in guards:
		var d := g.global_position.distance_to(p)
		if d < far and not g.chasing and (best == null or d < best.global_position.distance_to(p)):
			best = g
	if best and best.heard == Vector3.INF:
		best.hear(goal)


# ---------------------------------------------------------------- ranza

func _board(was: bool) -> void:
	open = true
	if not was:
		Sfx.play("switch", Vector3.INF, -8.0)
	for k in 3:
		if Input.is_action_just_pressed("weapon_%d" % (k + 1)):
			press(k + 1)
			return


func press(n: int) -> void:
	if state != "ic" or _busy:
		return
	match n:
		1:
			if game.economy.money < bail():
				pay_bail()
			else:
				_fade_then(pay_bail)
		2:
			_fade_then(serve)
		3:
			_fade_then(_sleep)


func _fade_then(f: Callable) -> void:
	_busy = true
	if is_instance_valid(game.walker):
		game.walker.controls_enabled = false
	await game.home.ui.fade(true)
	_busy = false
	if state == "ic":
		if is_instance_valid(game.walker):
			game.walker.controls_enabled = true
		f.call()
	game.home.ui.fade(false)


func _sleep() -> void:
	game.daynight.hours = 7.2 if is_night() else 22.0
	_people()


func panel_text() -> String:
	if asking:
		return "YAKALANDIN  ·  %d YILDIZ\n\n1   Kefalet öde: %s\n     Hemen çıkarsın, silahların sende kalır.\n\n2   Kayalık Cezaevi'ne gir\n     Para ödemezsin. Kaçarsan ödül senin,\n     silahların da geri gelir.\n\n%d saniye içinde seçmezsen cezaevine gidersin." % [stars, Economy.fmt(bail()), ceili(_ask_t)]
	var s := "KAYALIK CEZAEVİ  ·  HÜCRE 5   (%s)\n" % game.daynight.clock_text()
	s += "\n1   " + ("Ziyareti bitir: serbest çık" if volunteer else "Kefalet öde: %s, silahların geri verilir" % Economy.fmt(bail()))
	s += "\n2   " + ("Uyu ve çık" if volunteer else "Cezanı çek: %d gün, bedava; ağır silahların gider" % days())
	s += "\n3   Uyu: %s kadar" % ("sabaha" if is_night() else "geceye")
	s += "\n\n        Kaçış yolları"
	s += "\nTünel: %s" % ("HAZIR, afişin yerindeki delikten gir" if dig >= 1.0 else ("kaşık bul, afişin arkasını kaz" if dig <= 0.0 else "%%%d kazıldı" % roundi(dig * 100.0)))
	s += "\nKapı: üniforma %s, kart %s" % ["TAMAM" if items.uniforma else "(çamaşırhane)", "TAMAM" if items.kart else "(gardiyanın cebi)"]
	s += "\nSur: ip %s, gece güney surundan" % ("TAMAM" if items.ip else "(atölye)")
	s += "\nTel çit: makas %s, doğu surundan" % ("TAMAM" if items.makas else "(idare)")
	return s


# ---------------------------------------------------------------- E tuşu

## Basılı tutulan iş: 0..1 dolunca true döner.
func _held(what: String, secs: float, delta: float) -> bool:
	if not Input.is_action_pressed("talk"):
		hold = ""
		hold_t = 0.0
		return false
	if hold != what:
		hold = what
		hold_t = 0.0
	hold_t += delta / secs
	if hold_t >= 1.0:
		hold = ""
		hold_t = 0.0
		return true
	return false


func _at(c: Vector2i, r := 1.5) -> bool:
	return _near(site.center(c), game.walker) < r


func _use(w: OnFoot, p: Vector3, delta: float) -> void:
	var hit := Input.is_action_just_pressed("talk")
	if chase:
		hold = ""
	var g := pocket_target(p)
	if g:
		prompt = "E (basılı tut): Gardiyanın kartını al"
		if _held("kart", CARD_TIME, delta):
			g.has_card = false
			items.kart = true
			_take("Geçiş kartı sende. Ana kapıyı açar; üniformasız yaklaşma.")
		return
	if _at(PrisonSite.POSTER, 1.3):
		_tunnel(delta, hit)
		return
	if not site.door_open and _near(site.center(Vector2i(30, 6)), w) < 1.6:
		prompt = "E (basılı tut): Kilidi kurcala"
		if _held("kilit", PICK_TIME, delta):
			picked = true
			noise(site.center(PrisonSite.FRONT), 7.0)
			_say("Kilit açıldı. Gece dışarıda görünme.")
		return
	hold = "" if not Input.is_action_pressed("talk") else hold
	if not items.kasik and _at(PrisonSite.SPOON):
		prompt = "E: Kaşık al"
		if hit:
			items.kasik = true
			_take("Kaşık cebinde. Hücrendeki afişin arkasını kaz.")
	elif soil > 0.0 and _at(PrisonSite.SOIL, 2.6):
		prompt = "E: Cebindeki toprağı tarha dök"
		if hit:
			soil = 0.0
			Sfx.play("cezaevi_kaz", p, -4.0, 0.7)
			_say("Toprak karıştı gitti. Kazmaya devam.")
	elif not items.uniforma and _at(PrisonSite.BASKET, 1.6):
		prompt = "E: Gardiyan üniformasını giy"
		if hit:
			items.uniforma = true
			site.uniform.visible = false
			_dress("gardiyan")
			_take("Üniforma üstünde: uzaktan tanımazlar. Koşma, dibine girme.")
	elif not items.ip and _at(PrisonSite.BENCH, 1.9):
		prompt = "E: Çengelli ipi al"
		if hit:
			items.ip = true
			site.rope_coil.visible = false
			_take("İp sende. Gece güney surunun ortasından aş.")
	elif site.dark <= 0.0 and _at(PrisonSite.PANEL, 1.5):
		prompt = "E: Şalteri indir (%d sn karanlık)" % roundi(DARK_TIME)
		if hit:
			site.cut_power(DARK_TIME)
			noise(p, 14.0)
			_say("Elektrik kesildi: projektörler söndü, gardiyanlar zor görüyor.")
	elif not items.makas and _at(PrisonSite.LOCKER, 1.6):
		prompt = "E: Tel makasını al"
		if hit:
			items.makas = true
			site.cutter.visible = false
			_take("Tel makası sende. Doğu surunun yıkık yerindeki çiti kes; devriyeyi kolla.")
	elif not site.fence_cut and _at(PrisonSite.FENCE, 1.5):
		_fence(p, delta)
	elif _at(PrisonSite.GATE, 2.6):
		_gate(hit)
	elif _at(PrisonSite.ROPE, 2.0):
		_wall(w, hit)
	elif not site.night and not chase:
		_talk(w, hit)


func _talk(w: OnFoot, hit: bool) -> void:
	for i in inmates:
		if i.title == "" or i.is_down or (i.title == "Fitil" and fight_t > 0.0) or _near(i.global_position, w) > 2.0:
			continue
		if i.title == "Dayı":
			prompt = "E: Dayı ile konuş"
			if hit:
				_say(TIPS[_tip % TIPS.size()])
				_tip += 1
		elif fitil_t > 0.0:
			prompt = "Fitil: \"Dur biraz, soluklanayım.\""
		else:
			prompt = "E: Fitil'e %s ver, kavga çıkarsın" % Economy.fmt(FITIL_PAY)
			if hit and game.economy.money < FITIL_PAY:
				_say("Fitil: \"Parasız kavga mı olur?\"")
			elif hit:
				game.economy.add(-FITIL_PAY)
				distract(i)
		return


## Fitil bağırır: kovalamayan bütün gardiyanlar başına koşar, bir süre orada kalır.
func distract(i: PrisonInmate) -> void:
	fitil_t = FITIL_WAIT
	fight_t = FIGHT
	noise_at = i.global_position
	i.set_emote("kavga")
	Sfx.play("crowd_cheer", i.global_position + Vector3.UP, 0.0, 0.8, 20.0)
	Sfx.play("cezaevi_duduk", i.global_position + Vector3.UP * 1.6, -3.0, 1.0, 14.0)
	var c := site.cell_of(i.global_position)
	var spots: Array[Vector2i] = []
	for y: int in [-1, 1]:
		for x in [0, -1, 1, -2, 2]:
			if not site._grid.is_point_solid(c + Vector2i(x, y)):
				spots.append(c + Vector2i(x, y))
	for k in guards.size():
		if not guards[k].chasing:
			guards[k].rush(site.center(spots[k % spots.size()]), WATCH)
	_say("Fitil: \"Bana mı baktın sen?!\" Gardiyanlar ona koşuyor, fırsat bu fırsat.")
	print("[firar] Fitil kavga cikardi")


func _fight(delta: float) -> void:
	fitil_t = maxf(fitil_t - delta, 0.0)
	if fight_t <= 0.0:
		return
	var old := fight_t
	fight_t -= delta
	for i in inmates:
		if i.title == "Fitil" and not site.night:
			if fight_t <= 0.0:
				i.settle(false)
			elif floori(old / 1.7) != floori(fight_t / 1.7):
				Sfx.play("punch", i.global_position + Vector3.UP, -4.0, randf_range(0.8, 1.1), 10.0)


func _take(text: String) -> void:
	Sfx.play("checkpoint", Vector3.INF, -6.0, 1.2)
	_say(text)
	print("[firar] ", items)


func pocket_target(p: Vector3) -> PrisonGuard:
	if items.kart or chase:
		return null
	for g in guards:
		if g.has_card and g.global_position.distance_to(p) < 1.7 and g.back_to(p) and site.sight(p, g.global_position):
			return g
	return null


func _tunnel(delta: float, hit: bool) -> void:
	if dig >= 1.0:
		prompt = "E: Tünele gir"
		if hit and not chase:
			_crawl()
		return
	if not items.kasik:
		prompt = "Afişin arkasındaki sıva çürük: kazacak bir şey gerek"
		return
	if soil >= 1.0:
		prompt = "Cebin toprak dolu: bahçedeki tarha dök"
		return
	prompt = "E (basılı tut): Kaz  ·  %%%d" % roundi(dig * 100.0)
	if not Input.is_action_pressed("talk") or chase:
		return
	digging = 0.7
	dig = minf(dig + delta / DIG_TIME, 1.0)
	soil = minf(soil + delta / DIG_TIME / POCKET, 1.0)
	hold = "kaz"
	hold_t = dig
	_dig_t -= delta
	if _dig_t <= 0.0:
		_dig_t = 1.1
		Sfx.play("cezaevi_kaz", site.center(PrisonSite.POSTER) + Vector3.UP, -5.0, _rng.randf_range(0.9, 1.1), 6.0)
		if _rng.randf() < 0.3:
			noise(site.center(PrisonSite.POSTER), DIG_NOISE)
	if dig >= 1.0:
		digging = 0.0
		soil = 0.0
		site.hole.visible = true
		site.poster.visible = false
		_say("Tünel açıldı! Kimse bakmıyorken gir.")
		print("[firar] tunel hazir")
	elif soil >= 1.0:
		_say("Cebin toprak doldu. Bahçedeki tarha dök, sonra devam et.")


func _crawl() -> void:
	_busy = true
	game.walker.controls_enabled = false
	await game.home.ui.fade(true)
	_busy = false
	if state == "ic" and is_instance_valid(game.walker):
		var w := game.walker
		w.global_position = PrisonSite.cove() + Vector3(0.6, 0.15, 0)
		w.velocity = Vector3.ZERO
		w._visual.rotation.y = -PI * 0.5
		w.controls_enabled = true
		w.reset_physics_interpolation()
		game._set_target(w)
		game.camera.yaw = -PI * 0.5
		_out("tunel")
	game.home.ui.fade(false)


func _fence(p: Vector3, delta: float) -> void:
	if not items.makas:
		prompt = "Sur burada yıkık, tel çekmişler: kesecek bir şey gerek"
		return
	prompt = "E (basılı tut): Teli kes  ·  %%%d" % floori(cut * 100.0)
	if not Input.is_action_pressed("talk") or chase:
		return
	cutting = 0.7
	cut += delta / CUT_TIME
	hold = "tel"
	hold_t = cut
	_dig_t -= delta
	if _dig_t <= 0.0:
		_dig_t = 1.0
		Sfx.play("ski_clip", p + Vector3.UP, -5.0, _rng.randf_range(0.65, 0.8), 7.0)
		if _rng.randf() < 0.3:
			noise(p, CUT_NOISE)
	if cut >= 1.0:
		cutting = 0.0
		hold = ""
		hold_t = 0.0
		site.cut_fence(true)
		_say("Tel açıldı! Çık, kuzeydoğudaki koyda tekne bekliyor.")
		print("[firar] tel kesildi")


func _gate(hit: bool) -> void:
	if site.gate_open:
		return
	if not items.kart:
		prompt = "Kapı gardiyan kartıyla açılır"
		return
	prompt = "E: Kartı okut, kapıyı aç"
	if hit:
		site.set_gate(true)
		_say("Kapı açıldı. Acele etmeden yürü." if items.uniforma else "Kapı açıldı! Koş!")


func _wall(w: OnFoot, hit: bool) -> void:
	if not items.ip:
		prompt = "Sur burada alçak: çengelli bir ip gerek"
		return
	if not site.night:
		prompt = "Gündüz kuleden görürler: geceyi bekle"
		return
	prompt = "E: İpi at ve tırman"
	if hit and not chase:
		_climb(w)


func _climb(w: OnFoot) -> void:
	_busy = true
	site.rope.visible = true
	Sfx.play("cezaevi_ip", w.global_position + Vector3.UP * 2.0, 0.0)
	w.controls_enabled = false
	w.velocity = Vector3.ZERO
	w.set_physics_process(false)
	w._visual.rotation.y = PI
	var rope_z := PrisonSite.C * 0.5 - 0.02
	var foot := site.center(PrisonSite.ROPE) + Vector3(0, 0, rope_z - ROPE_GAP)
	var top := foot + Vector3(0, PrisonSite.WALL_H + 0.4, 0)
	var over := top + Vector3(0, 0, 2.4)
	var down := Vector3(over.x, 0, over.z + 1.6)
	down.y = PrisonSite.land_y(down.x, down.z) + 0.1
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(w, "global_position", foot, 0.25)
	tw.tween_property(w, "global_position", top, 3.0)
	tw.parallel().tween_method(func(h: float) -> void:
		if is_instance_valid(w):
			w._visual.rope_pose(h, PrisonSite.WALL_H, ROPE_GAP), 0.0, top.y - foot.y, 3.0)
	tw.tween_callback(func() -> void:
		if is_instance_valid(w):
			w._visual.cling_pose("", Vector2.ZERO, 0.0))
	tw.tween_property(w, "global_position", over, 0.5)
	tw.parallel().tween_method(func(_t: float) -> void:
		if is_instance_valid(w):
			w.animate(1.0 / 60.0, 3.5), 0.0, 1.0, 0.5)
	tw.tween_property(w, "global_position", down, 0.75).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_method(func(t: float) -> void:
		if is_instance_valid(w):
			w.animate(1.0 / 60.0, 2.5), 0.0, 1.0, 0.75)
	await tw.finished
	_busy = false
	if not is_instance_valid(w):
		return
	w.set_physics_process(true)
	w.controls_enabled = true
	w.reset_physics_interpolation()
	Sfx.play("step", down, 0.0)
	if state == "ic":
		_out("sur")


# ---------------------------------------------------------------- dışarıda

func _out(way: String) -> void:
	route = way
	state = "kacis"
	_counted = false
	time_left = 6.0 if chase else float(HEAD_START[way])
	chase = false
	beam_sus = 0.0
	for g in guards:
		g.chasing = false
		g.sus = 0.0
	game.weather._rain_fx.visible = true
	for i in Sea.MOORINGS.size():  # koydaki ve iskeledeki tekne hazır
		if Sea.MOORINGS[i][1] in PrisonSite.BERTHS and not is_instance_valid(game.sea.boats[i]) and game.sea._clear(game.sea.spot_xf(i).origin):
			game.sea.spawn(i)
	Sfx.play("mission_start", Vector3.INF, -4.0)
	_say("Dışarıdasın! %d saniye sonra sayımda yokluğun anlaşılır. Tekneye bin, karşıya geç." % roundi(time_left))
	print("[firar] disarida: ", way)


func _flee(me: Node3D, delta: float) -> void:
	var p := me.global_position
	if not _counted:
		time_left -= delta
		objective = "FİRAR  ·  Sayımdan önce tekneyle anakaraya geç"
		if ashore(p):
			_done(true)
			return
		if time_left <= 0.0:
			_counted = true
			time_left = -1.0
			Sfx.play("cezaevi_siren", Vector3.INF, -6.0)
			game.wanted.add_heat(9.5, "Sayım eksik! Kayalık'tan firar anonsu yapıldı.")
			print("[firar] sayim: araniyor")
		return
	var hot := game.wanted.stars > 0
	objective = "FİRAR  ·  " + ("Polisi atlat" if hot else "Anakaraya çık")
	if not hot and ashore(p):
		_done(false)


func _done(clean: bool) -> void:
	var k := WAYS.find(route)
	var first := ways[k] == 0
	ways[k] += 1
	if route == "tunel":  # deliği bulup kapatırlar
		dig = 0.0
	var pay := (PAY_FIRST if first else PAY) + (PAY_CLEAN if clean else 0)
	game.economy.add(pay)
	var s := game.stats
	s["firar"] = int(s.get("firar", 0)) + 1
	s["firar_kazanc"] = int(s.get("firar_kazanc", 0)) + pay
	if clean:
		s["firar_temiz"] = int(s.get("firar_temiz", 0)) + 1
	_give_back()
	game.hud.flash_big("FİRAR!", COLOR, 2.0)
	Sfx.play("mission_pass", Vector3.INF, -2.0)
	var left: Array[String] = []
	for i in WAYS.size():
		if ways[i] == 0:
			left.append(WAY_NAMES[WAYS[i]])
	_end("firar")
	_say("%s yolundan %s: +%s.%s" % [String(WAY_NAMES[WAYS[k]]).capitalize(), "kimse fark etmeden kaçtın" if clean else "kaçtın", Economy.fmt(pay),
		"" if left.is_empty() else " Denenmemiş yol: %s." % ", ".join(left)])
	game.saves.autosave()


func routes_done() -> int:
	return ways.filter(func(n: int) -> bool: return n > 0).size()


# ---------------------------------------------------------------- kayıt

func get_state() -> Dictionary:
	return {"tunel": dig, "yollar": ways.duplicate()}


func set_state(d: Variant) -> void:
	dig = 0.0
	ways.assign([0, 0, 0, 0])
	if d is Dictionary:
		dig = clampf(float((d as Dictionary).get("tunel", 0.0)), 0.0, 1.0)
		var y: Array = (d as Dictionary).get("yollar", [])
		for i in mini(ways.size(), y.size()):
			ways[i] = maxi(int(y[i]), 0)


func reset() -> void:
	asking = false
	fitil_t = 0.0
	if state != "bos":
		_stash = {}
		_end("sifir")
	OnFoot.uniform = ""
	set_state({})
