class_name Game
extends Node3D
## Oyunu kurar: ortam, şehir, oyuncu, kamera, trafik, yayalar, polis, görevler, para, silahlar, HUD,
## ses efektleri, radyo ve şehir ortam sesi.
## Oyuncu ya bir araçtadır (player) ya da yayadır (walker); F ile değişir.
## Komut satırı test bayrakları (oyunu "-- --bayrak" ile başlat):
##   --chase-test : 2 yıldızla başla      --autoshot : 6 sn sonra ekran görüntüsü alıp çık
##   --autodrive  : otomatik sürüş testi  --foot-test : in/bin/araç çalma testi
##   --mission-test : dört görevi ışınlanarak otomatik oynar   --time=22 : başlangıç saati
##   --combat-test / --combat-shot : çatışma testi / ekran görüntüsü   --audio-test : ses testi
##   --menu-test / --menu-shot : menü ve kayıt testi / menü ekran görüntüleri
##   --map-test / --map-shot : mahalle, GPS ve harita testi / mahalle ekran görüntüleri
##   --job-test / --job-shot : taksi işi ve garaj testi / ekran görüntüleri
##   --biz-test / --biz-shot : işletmeler, Liman ihracatı ve kayıp kasetler testi / ekran görüntüleri
##   --side-test / --side-shot : modifiye atölyesi, para nakil aracı ve kanunsuz görevleri testi / ekran görüntüleri
##   --stunt-test / --stunt-shot : atlama rampaları, drift puanı ve kapkaç olayı testi / ekran görüntüleri
##   --rage-test / --rage-shot : çarpışınca inip ateş eden öfkeli sürücü testi / ekran görüntüsü
##   --hunt-test / --hunt-shot : hız kameraları, günlük görevler ve ödül avı testi / ekran görüntüleri
##   --road-test / --road-shot : polis barikatı, çivili şerit, gece kaçakçılığı ve fotoğraf avı testi / ekran görüntüleri
##   --street-test / --street-shot : sokak hayatı (satıcılar, müzisyenler, hayvanlar, bardak oyunu) testi / ekran görüntüleri
##   --heli-test / --heli-shot : polis helikopteri (takip, ışıldak, saklanma, düşürme) testi / ekran görüntüleri
##   --moto-test / --moto-shot : motosiklet (sürüş, yatma, tek teker, makas, düşme, park yerleri) testi / ekran görüntüleri
##   --sea-test / --sea-shot : deniz (tekneler, yüzme, deniz turu, balık, kurtarma, sahil polisi) testi / ekran görüntüleri
##   --kayak-test / --kayak-shot [--sahne=pist,cig] : Karçam Kayak Merkezi testi / ekran görüntüleri
##   --firtina-test / --firtina-shot [--av=1..5] [--hiz] : hortum ve fırtına avı testi / ekran görüntüleri
##   --firar-test / --firar-shot : Firar (cezaevi, dört kaçış yolu) testi / ekran görüntüleri
##   --tir-test / --tir-shot [--surus=0..4] : Ağır Yük (tır, dorse, depolar, taşıma) testi / ekran görüntüleri
##   --dalis-test / --dalis-shot [--sahne=batik,gece] : Derin Mavi (dalış, takım, inci, amfora, köpekbalığı) testi / ekran görüntüleri
##   --walk-test : yürüyüş (kaldırıma çıkma, inme, kaldırımda dolaşma) testi
##   --davet-test / --davet-shot : eve çağırma (sokaktaki kişi, arabadaki yolcu) testi / ekran görüntüleri
##   --ezme-test : araçların yayaya çarpınca durmadan geçmesi testi
##   --fly-test / --fly-shot : helikopter (uçuş, lisans, paraşüt, hava turu, hava ambulansı) testi / ekran görüntüleri
##   --plane-test / --plane-shot : deniz uçağı (kalkış, iniş, tutunma kaybı, posta uçuşu) testi / ekran görüntüleri
##   --perf-test [--perf-ayrinti] : kare süresi ölçümü (pencere gerekir)
##   --monster-test / --monster-shot : ada canavarları (zombiler, gece sürüsü, ejderha, ödüller) testi / ekran görüntüleri
##   --land-test / --land-shot : Poyraz kıtası, adalar, feribot, dönme dolap, kaplıca, silah ustası, keşif testi / görüntüleri
##   --story-test / --story-shot : hikâye modu (konuşma, bölümler, seçim, kayıt) testi / ekran görüntüleri
##   --fire-test / --fire-shot : itfaiye (araç, su topu, yangın çağrıları) testi / ekran görüntüleri
##   --soygun-test / --soygun-shot : büyük soygun (krokiler, pano, hazırlık, bekçiler, kasa, kaçış) testi / görüntüleri
##   --havaray-test / --havaray-shot : havaray (hat, istasyonlar, trenler, yolculuk, makinistlik) testi / görüntüleri
##   --life-test / --life-shot : yaşam simülasyonu (ihtiyaçlar, ev, eşyalar, komşular, meslek) testi / ekran görüntüleri
##   --race-test / --race-shot : sokak yarışı (rota, ızgara, rakipler, sıralama, ödül) / ekran görüntüleri
##   --door-test / --door-shot : insan ve araç modelleri, araçtan inme/binme animasyonu
##   --magaza-shot : mağaza sayfası görüntüleri (karakter tasarımı, dövüş, araca tutunma; pencereli)
##   --tasarim-shot : arayüzün dolu hâllerinin görüntüleri (görev, aranma, dükkân, menü ekranları, harita)
##   --model-test / --model-shot : hazır model paketi (araç gövdesi, tekerlek, boya, insan animasyonları)
##   --classic-models          : testi kodla çizilen modellerle çalıştırır
##   --weather-test / --weather-shot : hava durumu (yağmur, sis, şimşek, ıslak yol)
##   --weather=yagmur (acik, bulutlu, yagmur, saganak, sis) : oyunu bu havayla başlatır
##   --vehicle-test / --vehicle-shot : araç türleri sürüş testi / araç dizisi ekran görüntüleri
##   --steer-test : direksiyon hassasiyeti (eski / yeni tepki karşılaştırması, ayar)
##   --online-test / --online-shot : yerel sunucu ve sanal oyuncularla online oyun testi / ekran görüntüleri
##   --fragman=N [--kare] : fragmanın N. sahnesi (--kare: video yerine deneme kareleri), --fragman=0 müzikleri yazar
##   --sunucu --port=7860 : oyunu açmaz, online sunucusu olarak çalışır
##   --weapon-test / --weapon-shot : eldeki silah (duruş, yürüyüş, nişan, araca binip inme) / yakın çekimler
## Test bayraklarıyla (menü testleri hariç) oyun menüsüz başlar ve hiçbir şey kaydedilmez.

const TRAFFIC_COLORS := [
	Color(0.9, 0.9, 0.92), Color(0.12, 0.12, 0.14), Color(0.2, 0.35, 0.7), Color(0.72, 0.72, 0.75),
	Color(0.1, 0.45, 0.3), Color(0.95, 0.75, 0.1), Color(0.55, 0.1, 0.12), Color(0.9, 0.45, 0.1),
]
const START_FROM := Vector2i(5, 5)
const START_TO := Vector2i(6, 5)
const ENTER_RANGE := 3.8
const START_COLOR := Color(0.85, 0.12, 0.1)
## Mahalleye göre trafik araç türü ağırlıkları (sedan, kompakt, spor, taksi, pikap, minibüs, kamyon, motosiklet).
const TRAFFIC_MIX := [
	[30, 20, 8, 25, 4, 10, 3, 14],   # Merkez
	[20, 30, 2, 20, 10, 20, 0, 18],  # Eski Çarşı
	[15, 5, 1, 2, 20, 22, 35, 5],   # Liman
	[15, 5, 1, 2, 25, 20, 32, 5],   # Sanayi
	[30, 30, 10, 5, 15, 10, 0, 12],  # Yeşiltepe
	[25, 28, 14, 14, 8, 12, 0, 22],  # Mercan
	[25, 35, 2, 3, 22, 24, 4, 1],    # Karçam
	[26, 22, 9, 3, 18, 14, 20, 6],   # Poyraz Yolu
	[1, 0, 0, 0, 0, 0, 0, 0],        # Açık deniz
]
const SPORT_COLORS := [Color(0.85, 0.08, 0.08), Color(0.95, 0.8, 0.1), Color(0.35, 0.85, 0.2), Color(0.1, 0.3, 0.85), Color(0.95, 0.45, 0.05), Color(0.1, 0.1, 0.1)]
const VAN_COLORS := [Color(0.95, 0.95, 0.95), Color(0.95, 0.75, 0.1), Color(0.75, 0.75, 0.78), Color(0.2, 0.35, 0.6)]
const TRUCK_COLORS := [Color(0.92, 0.92, 0.9), Color(0.7, 0.12, 0.1), Color(0.12, 0.3, 0.6), Color(0.9, 0.55, 0.1)]

var city: City
var player: Vehicle        # oyuncunun sürdüğü araç (yayayken null)
var walker: OnFoot         # oyuncunun yaya hâli (araçtayken null)
var abandoned: Array[Vehicle] = []
var camera: ChaseCamera
var hud: HUD
var wanted: WantedSystem
var traffic: TrafficManager
var peds: PedestrianManager
var audio: CarAudio
var daynight: DayNightCycle
var weather: Weather
var start_weather := "acik"  # yeni oyunun havası (--weather= ile değişir)
var economy: Economy
var missions: MissionManager
var arsenal: Arsenal
var taxi: TaxiJob
var race: StreetRace
var garage: Garage
var business: Business
var exports: ExportJob
var cassettes: Cassettes
var tuning: Tuning
var cash_van: CashVan
var vigilante: Vigilante
var fire: FireDept
var heist: Heist
var prison: Prison
var metro: Havaray
var stunts: StuntJumps
var drift: Drift
var tricks: MotoTricks
var surf: CarSurf
var brawl: Brawl
var taunt: Taunt
var buddy: Buddy
var club: FightClub
var derby: Derby
var football: Football
var lunapark: Lunapark
var haul: Haul
var moto_park: MotoPark
var sea: Sea
var poyraz: Poyraz
var air: Air
var monsters: Monsters
var story: Story
var achievements: Achievements
var snatch: Snatch
var bounty: Bounty
var rage: RoadRage
var cameras: SpeedCameras
var daily: DailyChallenges
var roadblocks: Roadblocks
var heli: PoliceHeli
var smuggling: Smuggling
var photos: PhotoHunt
var street: StreetLife
var life: Life
var home: Home
var sfx: Sfx
var radio: Radio
var ambience: Ambience
var settings: Settings
var saves: SaveSystem
var menu: GameMenu
var online: Online
var map: CityMap
var waypoint := Vector3.ZERO
var has_waypoint := false
var _wp_marker: WorldMarker
var test_mode := false
var instant_doors := false  # true: araca binip inmek anında olur (eski testler)
var _player_look: HumanModel
var play_time := 0.0
var stats := {}
var rng := RandomNumberGenerator.new()
var _last_stars := 0
var _peak_stars := 0
var _honk_cd := 0.0
var _sun: DirectionalLight3D
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var game_state := "play"

var _walker_health := 100.0
var _reset_cd := 0.0
var _enter_cd := 0.0
var _cleanup_t := 0.0
var _last_police_hit := -10.0
var _autoshot := -1.0
var _autodrive := false
var _foot_test := false
var _stay_foot := false
var _test_t := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--sunucu"):
		_run_server(args)
		return
	rng.randomize()
	WebPort.setup_window(get_window())
	get_tree().set_auto_accept_quit(false)  # pencere kapanırken önce otomatik kayıt
	var menu_test := args.has("--menu-test") or args.has("--menu-shot")
	for a in args:
		if a.begins_with("--") and not a.begins_with("--time=") and not a.begins_with("--weather="):
			test_mode = true
	stats = _default_stats()
	instant_doors = test_mode
	_player_look = OnFoot.make_look()
	add_child(_player_look)
	_setup_input()
	Sfx.setup_buses()
	sfx = Sfx.new()
	add_child(sfx)
	_setup_environment()
	settings = Settings.new()
	if menu_test:
		settings.path = "user://test_ayarlar.cfg"
	elif test_mode:
		settings.persist = false
	add_child(settings)
	# Model seti açılışta bir kez seçilir (oyun sırasında karışık modeller olmasın).
	ModelSet.kenney = bool(settings.get_value("ready_models"))
	if test_mode:  # testler kullanıcının ayarından bağımsız: kapı testi kodla çizilen modellerle
		ModelSet.kenney = not (args.has("--classic-models") or args.has("--door-test") or args.has("--door-shot"))

	ModelSet.preload_all()
	var trailer := Trailer.shot_from(args)
	if trailer >= 0 or args.has("--magaza-shot"):
		BuildingKit.trees_enabled = false  # lisansı belirsiz ağaçlar videoya girmesin
	city = City.new()
	add_child(city)
	city.generate(20261209)
	var quality := Quality.new()
	quality.sun = _sun
	quality.env = _env
	quality.city = city
	quality.enabled = not test_mode or args.has("--menu-test")
	add_child(quality)

	daynight = DayNightCycle.new()
	daynight.sun = _sun
	daynight.env = _env
	daynight.sky_mat = _sky_mat
	daynight.city = city
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--time="):
			daynight.hours = clampf(a.substr(7).to_float(), 0.0, 23.99)
	add_child(daynight)
	weather = Weather.new()
	weather.daynight = daynight
	weather.enabled = not test_mode  # testlerde hava kendiliğinden değişmez
	add_child(weather)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--weather="):
			start_weather = a.substr(10)
	weather.set_state(start_weather, true)

	camera = ChaseCamera.new()
	add_child(camera)
	audio = CarAudio.new()
	add_child(audio)

	traffic = TrafficManager.new()
	traffic.city = city
	traffic.spawn_cb = _spawn_ai_car
	add_child(traffic)

	peds = PedestrianManager.new()
	peds.city = city
	add_child(peds)
	peds.pedestrian_hit.connect(_on_pedestrian_hit)

	wanted = WantedSystem.new()
	wanted.city = city
	wanted.spawn_cb = _spawn_ai_car
	add_child(wanted)

	hud = HUD.new()
	hud.city = city
	hud.wanted = wanted
	hud.camera = camera
	hud.daynight = daynight
	hud.weather = weather
	add_child(hud)

	weather.hud = hud
	wanted.notify.connect(hud.show_message)
	wanted.player_busted.connect(_on_busted)
	wanted.stars_changed.connect(_on_stars_changed)

	radio = Radio.new()
	radio.hud = hud
	add_child(radio)
	ambience = Ambience.new()
	ambience.city = city
	add_child(ambience)

	_spawn_player_car()

	economy = Economy.new()
	economy.game = self
	economy.city = city
	add_child(economy)
	missions = MissionManager.new()
	missions.game = self
	missions.city = city
	add_child(missions)
	arsenal = Arsenal.new()
	arsenal.game = self
	add_child(arsenal)
	taxi = TaxiJob.new()
	taxi.game = self
	taxi.city = city
	add_child(taxi)
	race = StreetRace.new()
	race.game = self
	race.city = city
	add_child(race)
	garage = Garage.new()
	garage.game = self
	garage.city = city
	add_child(garage)
	business = Business.new()
	business.game = self
	business.city = city
	add_child(business)
	exports = ExportJob.new()
	exports.game = self
	exports.city = city
	add_child(exports)
	cassettes = Cassettes.new()
	cassettes.game = self
	cassettes.city = city
	add_child(cassettes)
	tuning = Tuning.new()
	tuning.game = self
	tuning.city = city
	add_child(tuning)
	cash_van = CashVan.new()
	cash_van.game = self
	cash_van.city = city
	add_child(cash_van)
	vigilante = Vigilante.new()
	vigilante.game = self
	vigilante.city = city
	add_child(vigilante)
	fire = FireDept.new()
	fire.game = self
	fire.city = city
	fire.enabled = not test_mode
	add_child(fire)
	heist = Heist.new()
	heist.game = self
	heist.city = city
	add_child(heist)
	stunts = StuntJumps.new()
	stunts.game = self
	stunts.city = city
	add_child(stunts)
	drift = Drift.new()
	drift.game = self
	add_child(drift)
	surf = CarSurf.new()
	surf.game = self
	add_child(surf)
	brawl = Brawl.new()
	brawl.game = self
	add_child(brawl)
	taunt = Taunt.new()
	taunt.game = self
	add_child(taunt)
	buddy = Buddy.new()
	buddy.game = self
	add_child(buddy)
	club = FightClub.new()
	club.game = self
	club.enabled = not test_mode or args.has("--brawl-test") or args.has("--brawl-shot") or args.has("--map-shot") or args.has("--magaza-shot") or trailer >= 0
	add_child(club)
	derby = Derby.new()
	derby.game = self
	add_child(derby)
	football = Football.new()
	football.game = self
	add_child(football)
	lunapark = Lunapark.new()
	lunapark.game = self
	add_child(lunapark)
	haul = Haul.new()
	haul.game = self
	haul.city = city
	haul.enabled = not test_mode
	add_child(haul)
	prison = Prison.new()
	prison.game = self
	prison.city = city
	prison.enabled = not test_mode
	add_child(prison)
	tricks = MotoTricks.new()
	tricks.game = self
	add_child(tricks)
	moto_park = MotoPark.new()
	moto_park.game = self
	moto_park.city = city
	moto_park.enabled = not test_mode  # eski testlerin yollarına araç koymasın
	add_child(moto_park)
	sea = Sea.new()
	sea.game = self
	sea.city = city
	sea.enabled = not test_mode
	add_child(sea)
	poyraz = Poyraz.new()
	poyraz.game = self
	poyraz.city = city
	add_child(poyraz)
	air = Air.new()
	air.game = self
	air.enabled = not test_mode
	add_child(air)
	monsters = Monsters.new()
	monsters.game = self
	monsters.enabled = not test_mode
	add_child(monsters)
	story = Story.new()
	story.game = self
	story.city = city
	story.enabled = not test_mode
	add_child(story)
	achievements = Achievements.new()
	achievements.game = self
	achievements.enabled = not test_mode
	add_child(achievements)
	snatch = Snatch.new()
	snatch.game = self
	add_child(snatch)
	bounty = Bounty.new()
	bounty.game = self
	bounty.city = city
	add_child(bounty)
	rage = RoadRage.new()
	rage.game = self
	rage.enabled = not test_mode  # testlerde trafik kazası çatışmaya dönmesin
	add_child(rage)
	cameras = SpeedCameras.new()
	cameras.game = self
	cameras.city = city
	add_child(cameras)
	daily = DailyChallenges.new()
	daily.game = self
	add_child(daily)
	roadblocks = Roadblocks.new()
	roadblocks.game = self
	roadblocks.city = city
	add_child(roadblocks)
	heli = PoliceHeli.new()
	heli.game = self
	heli.enabled = not test_mode  # testlerde kendiliğinden gelmez
	add_child(heli)
	smuggling = Smuggling.new()
	smuggling.game = self
	smuggling.city = city
	add_child(smuggling)
	photos = PhotoHunt.new()
	photos.game = self
	photos.city = city
	add_child(photos)
	metro = Havaray.new()
	metro.game = self
	metro.city = city
	add_child(metro)
	street = StreetLife.new()
	street.game = self
	street.city = city
	add_child(street)
	life = Life.new()
	life.game = self
	add_child(life)
	home = Home.new()
	home.game = self
	home.city = city
	home.life = life
	add_child(home)
	hud.economy = economy
	hud.missions = missions
	hud.arsenal = arsenal
	economy.money_changed.connect(hud.on_money_changed)
	economy.money_changed.connect(_on_money_sound)
	add_to_group("gunfire_listeners")

	saves = SaveSystem.new()
	saves.game = self
	if menu_test:
		saves.prefix = "user://test_kayit_"
	elif test_mode:
		saves.enabled = false
	add_child(saves)
	menu = GameMenu.new()
	menu.game = self
	add_child(menu)
	map = CityMap.new()
	map.game = self
	add_child(map)
	online = Online.new()
	online.game = self
	add_child(online)
	hud.game = self
	_wp_marker = WorldMarker.new()
	_wp_marker.color = HUD.WAYPOINT_COL
	_wp_marker.height = 70.0
	_wp_marker.radius = 1.4
	_wp_marker.visible = false
	add_child(_wp_marker)
	if not test_mode:
		saves.migrate_old()

	if test_mode and not menu_test:
		start_play("Haritadaki renkli işaretlere git, görev al ve para kazan! Turuncu işaretler: silahçı.")
	else:
		enter_menu()
	if WebPort.on():
		_warm_web()
	for a in args:
		if a.begins_with("--mission="):  # 0 kurye, 1 hırsızlık, 2 soygun, 3 yarış
			missions.start.call_deferred(clampi(a.substr(10).to_int(), 0, 3))
	if args.has("--mission-test"):
		var mt: Node = load("res://scripts/mission_test.gd").new()
		mt.set("game", self)
		add_child(mt)
	if menu_test:
		var mt2: Node = load("res://scripts/menu_test.gd").new()
		mt2.set("game", self)
		mt2.set("shot_mode", args.has("--menu-shot"))
		add_child(mt2)
	if args.has("--vehicle-test") or args.has("--vehicle-shot"):
		var vt: Node = load("res://scripts/vehicle_test.gd").new()
		vt.set("game", self)
		vt.set("shot_mode", args.has("--vehicle-shot"))
		add_child(vt)
	if args.has("--weather-test") or args.has("--weather-shot"):
		var wt: Node = load("res://scripts/weather_test.gd").new()
		wt.set("game", self)
		wt.set("shot_mode", args.has("--weather-shot"))
		add_child(wt)
	if args.has("--model-test") or args.has("--model-shot"):
		var mdt: Node = load("res://scripts/model_test.gd").new()
		mdt.set("game", self)
		mdt.set("shot_mode", args.has("--model-shot"))
		add_child(mdt)
	if args.has("--door-test") or args.has("--door-shot"):
		var dt: Node = load("res://scripts/door_test.gd").new()
		dt.set("game", self)
		dt.set("shot_mode", args.has("--door-shot"))
		add_child(dt)
	if args.has("--weapon-test") or args.has("--weapon-shot"):
		var wt2: Node = load("res://scripts/weapon_test.gd").new()
		wt2.set("game", self)
		wt2.set("shot_mode", args.has("--weapon-shot"))
		add_child(wt2)
	if trailer >= 0:
		var tr := Trailer.new()
		tr.game = self
		tr.shot = trailer
		tr.stills = args.has("--kare")
		add_child(tr)
	if args.has("--online-test") or args.has("--online-shot"):
		var ot: Node = load("res://scripts/online_test.gd").new()
		ot.set("game", self)
		ot.set("shot_mode", args.has("--online-shot"))
		add_child(ot)
	if args.has("--steer-test"):
		var st: Node = load("res://scripts/steer_test.gd").new()
		st.set("game", self)
		add_child(st)
	if args.has("--race-test") or args.has("--race-shot"):
		var rt: Node = load("res://scripts/race_test.gd").new()
		rt.game = self
		rt.shot_mode = args.has("--race-shot")
		add_child(rt)
	if args.has("--job-test") or args.has("--job-shot"):
		var jt: Node = load("res://scripts/job_test.gd").new()
		jt.set("game", self)
		jt.set("shot_mode", args.has("--job-shot"))
		add_child(jt)
	if args.has("--biz-test") or args.has("--biz-shot"):
		var bt: Node = load("res://scripts/biz_test.gd").new()
		bt.set("game", self)
		bt.set("shot_mode", args.has("--biz-shot"))
		add_child(bt)
	if args.has("--side-test") or args.has("--side-shot"):
		var sdt: Node = load("res://scripts/side_test.gd").new()
		sdt.set("game", self)
		sdt.set("shot_mode", args.has("--side-shot"))
		add_child(sdt)
	if args.has("--stunt-test") or args.has("--stunt-shot"):
		var stt: Node = load("res://scripts/stunt_test.gd").new()
		stt.set("game", self)
		stt.set("shot_mode", args.has("--stunt-shot"))
		add_child(stt)
	if args.has("--rage-test") or args.has("--rage-shot"):
		var rgt: Node = load("res://scripts/rage_test.gd").new()
		rgt.set("game", self)
		rgt.set("shot_mode", args.has("--rage-shot"))
		add_child(rgt)
	if args.has("--hunt-test") or args.has("--hunt-shot"):
		var ht: Node = load("res://scripts/hunt_test.gd").new()
		ht.set("game", self)
		ht.set("shot_mode", args.has("--hunt-shot"))
		add_child(ht)
	if args.has("--road-test") or args.has("--road-shot"):
		var rdt: Node = load("res://scripts/road_test.gd").new()
		rdt.set("game", self)
		rdt.set("shot_mode", args.has("--road-shot"))
		add_child(rdt)
	if args.has("--street-test") or args.has("--street-shot"):
		var slt: Node = load("res://scripts/street_test.gd").new()
		slt.set("game", self)
		slt.set("shot_mode", args.has("--street-shot"))
		add_child(slt)
	if args.has("--heli-test") or args.has("--heli-shot"):
		var hlt: Node = load("res://scripts/heli_test.gd").new()
		hlt.set("game", self)
		hlt.set("shot_mode", args.has("--heli-shot"))
		add_child(hlt)
	if args.has("--brawl-test") or args.has("--brawl-shot"):
		var bwt: Node = load("res://scripts/brawl_test.gd").new()
		bwt.set("game", self)
		bwt.set("shot_mode", args.has("--brawl-shot"))
		add_child(bwt)
	if args.has("--kafadar-test") or args.has("--kafadar-shot"):
		var kft: Node = load("res://scripts/buddy_test.gd").new()
		kft.set("game", self)
		kft.set("shot_mode", args.has("--kafadar-shot"))
		add_child(kft)
	if args.has("--firtina-test") or args.has("--firtina-shot"):
		var frt: Node = load("res://scripts/storm_test.gd").new()
		frt.set("game", self)
		frt.set("shot_mode", args.has("--firtina-shot"))
		add_child(frt)
	if args.has("--firar-test") or args.has("--firar-shot"):
		var prt: Node = load("res://scripts/prison_test.gd").new()
		prt.set("game", self)
		prt.set("shot_mode", args.has("--firar-shot"))
		add_child(prt)
	if args.has("--tir-test") or args.has("--tir-shot"):
		var trt: Node = load("res://scripts/haul_test.gd").new()
		trt.set("game", self)
		trt.set("shot_mode", args.has("--tir-shot"))
		add_child(trt)
	if args.has("--magara-test") or args.has("--magara-shot"):
		var mgt: Node = load("res://scripts/caves_test.gd").new()
		mgt.set("game", self)
		mgt.set("shot_mode", args.has("--magara-shot"))
		add_child(mgt)
	if args.has("--derbi-test") or args.has("--derbi-shot"):
		var dbt: Node = load("res://scripts/derby_test.gd").new()
		dbt.set("game", self)
		dbt.set("shot_mode", args.has("--derbi-shot"))
		add_child(dbt)
	if args.has("--futbol-test") or args.has("--futbol-shot"):
		var fbt: Node = load("res://scripts/football_test.gd").new()
		fbt.set("game", self)
		fbt.set("shot_mode", args.has("--futbol-shot"))
		add_child(fbt)
	if args.has("--lunapark-test") or args.has("--lunapark-shot"):
		var lpt: Node = load("res://scripts/lunapark_test.gd").new()
		lpt.set("game", self)
		lpt.set("shot_mode", args.has("--lunapark-shot"))
		add_child(lpt)
	if args.has("--surf-test") or args.has("--surf-shot"):
		var sft: Node = load("res://scripts/surf_test.gd").new()
		sft.set("game", self)
		sft.set("shot_mode", args.has("--surf-shot"))
		add_child(sft)
	if args.has("--moto-test") or args.has("--moto-shot"):
		var mtt: Node = load("res://scripts/moto_test.gd").new()
		mtt.set("game", self)
		mtt.set("shot_mode", args.has("--moto-shot"))
		add_child(mtt)
	if args.has("--sea-test") or args.has("--sea-shot"):
		var set_: Node = load("res://scripts/sea_test.gd").new()
		set_.set("game", self)
		set_.set("shot_mode", args.has("--sea-shot"))
		add_child(set_)
	if args.has("--kayak-test") or args.has("--kayak-shot"):
		var skt: Node = load("res://scripts/ski_test.gd").new()
		skt.set("game", self)
		skt.set("shot_mode", args.has("--kayak-shot"))
		add_child(skt)
	if args.has("--dalis-test") or args.has("--dalis-shot"):
		var dst: Node = load("res://scripts/dive_test.gd").new()
		dst.set("game", self)
		dst.set("shot_mode", args.has("--dalis-shot"))
		add_child(dst)
	if args.has("--davet-test") or args.has("--davet-shot"):
		var dvt: Node = load("res://scripts/invite_test.gd").new()
		dvt.set("game", self)
		dvt.set("shot_mode", args.has("--davet-shot"))
		add_child(dvt)
	if args.has("--ezme-test"):
		var ezt: Node = load("res://scripts/crush_test.gd").new()
		ezt.set("game", self)
		add_child(ezt)
	if args.has("--walk-test"):
		var wkt: Node = load("res://scripts/walk_test.gd").new()
		wkt.set("game", self)
		add_child(wkt)
	if args.has("--fly-test") or args.has("--fly-shot"):
		var flt: Node = load("res://scripts/fly_test.gd").new()
		flt.set("game", self)
		flt.set("shot_mode", args.has("--fly-shot"))
		add_child(flt)
	if args.has("--plane-test") or args.has("--plane-shot"):
		var plt: Node = load("res://scripts/plane_test.gd").new()
		plt.set("game", self)
		plt.set("shot_mode", args.has("--plane-shot"))
		add_child(plt)
	if args.has("--land-test") or args.has("--land-shot"):
		var ldt: Node = load("res://scripts/lands_test.gd").new()
		ldt.set("game", self)
		ldt.set("shot_mode", args.has("--land-shot"))
		add_child(ldt)
	if args.has("--monster-test") or args.has("--monster-shot"):
		var mst: Node = load("res://scripts/monster_test.gd").new()
		mst.set("game", self)
		mst.set("shot_mode", args.has("--monster-shot"))
		add_child(mst)
	if args.has("--fire-test") or args.has("--fire-shot"):
		var frt: Node = load("res://scripts/fire_test.gd").new()
		frt.set("game", self)
		frt.set("shot_mode", args.has("--fire-shot"))
		add_child(frt)
	if args.has("--soygun-test") or args.has("--soygun-shot"):
		var hst: Node = load("res://scripts/heist_test.gd").new()
		hst.set("game", self)
		hst.set("shot_mode", args.has("--soygun-shot"))
		add_child(hst)
	if args.has("--havaray-test") or args.has("--havaray-shot"):
		var hvt: Node = load("res://scripts/havaray_test.gd").new()
		hvt.set("game", self)
		hvt.set("shot_mode", args.has("--havaray-shot"))
		add_child(hvt)
	if args.has("--story-test") or args.has("--story-shot"):
		var syt: Node = load("res://scripts/story_test.gd").new()
		syt.set("game", self)
		syt.set("shot_mode", args.has("--story-shot"))
		add_child(syt)
	if args.has("--perf-test"):
		var pft: Node = load("res://scripts/perf_test.gd").new()
		pft.set("game", self)
		pft.set("detail", args.has("--perf-ayrinti"))
		pft.set("visual", args.has("--perf-gorsel"))
		add_child(pft)
	if args.has("--life-test") or args.has("--life-shot"):
		var lft: Node = load("res://scripts/life_test.gd").new()
		lft.set("game", self)
		lft.set("shot_mode", args.has("--life-shot"))
		add_child(lft)
	if args.has("--map-test") or args.has("--map-shot"):
		var mpt: Node = load("res://scripts/map_test.gd").new()
		mpt.set("game", self)
		mpt.set("shot_mode", args.has("--map-shot"))
		add_child(mpt)
	if args.has("--magaza-shot"):
		var mgz: Node = load("res://scripts/store_shot.gd").new()
		mgz.set("game", self)
		add_child(mgz)
	if args.has("--tasarim-shot"):
		var dst: Node = load("res://scripts/design_shot.gd").new()
		dst.set("game", self)
		add_child(dst)
	if args.has("--ses-bankasi"):  # web sürümünün seslerini üretip dosyaya yazar
		WebPort.bake(sfx, ambience)
		get_tree().quit()
	if args.has("--audio-test"):
		var at: Node = load("res://scripts/audio_test.gd").new()
		at.set("game", self)
		add_child(at)
	if args.has("--combat-test") or args.has("--combat-shot"):
		var ct: Node = load("res://scripts/combat_test.gd").new()
		ct.set("game", self)
		ct.set("shot_mode", args.has("--combat-shot"))
		add_child(ct)
	if args.has("--chase-test"):
		wanted.add_heat(4.0, "TEST: 2 yıldızla başladın")
	if args.has("--autoshot"):
		_autoshot = 6.0
	_autodrive = args.has("--autodrive")
	_foot_test = args.has("--foot-test") or args.has("--stay-foot")
	_stay_foot = args.has("--stay-foot")


## Online sunucusu: şehir kurulmaz, yalnızca Net çalışır.
func _run_server(args: PackedStringArray) -> void:
	set_process(false)
	set_physics_process(false)
	var port := Net.DEFAULT_PORT
	for a in args:
		if a.begins_with("--port="):
			port = clampi(a.substr(7).to_int(), 1, 65535)
	Engine.physics_ticks_per_second = 30
	Engine.max_fps = 60
	if Net.start_server(port) != OK:
		get_tree().quit(1)


# ---------------------------------------------------------------- kurulum

func _setup_input() -> void:
	_bind("accelerate", [KEY_W, KEY_UP])
	_bind("brake", [KEY_S, KEY_DOWN])
	_bind("steer_left", [KEY_A, KEY_LEFT])
	_bind("steer_right", [KEY_D, KEY_RIGHT])
	_bind("handbrake", [KEY_SPACE])
	_bind("reset_car", [KEY_R])
	_bind("look_back", [KEY_C])
	_bind("interact", [KEY_F])
	_bind("sprint", [KEY_SHIFT])
	_bind("time_skip", [KEY_T])
	_bind("cancel_mission", [KEY_BACKSPACE])
	_bind("plan_6", [KEY_6])  # soygun panosunun son iki satırı
	_bind("plan_7", [KEY_7])
	_bind("reload", [KEY_R])
	_bind("next_weapon", [KEY_Q])
	for k in 5:  # 5: atölyede patlamaz lastik
		_bind("weapon_%d" % (k + 1), [KEY_1 + k])
	_bind_mouse("fire", MOUSE_BUTTON_LEFT)
	_bind_mouse("aim", MOUSE_BUTTON_RIGHT)
	_bind_button("fire", JOY_BUTTON_RIGHT_SHOULDER)
	_bind_button("next_weapon", JOY_BUTTON_DPAD_RIGHT)
	_bind_button("reload", JOY_BUTTON_DPAD_DOWN)
	_bind("radio_next", [KEY_N])
	_bind_mouse("radio_next", MOUSE_BUTTON_WHEEL_DOWN)
	_bind_mouse("radio_prev", MOUSE_BUTTON_WHEEL_UP)
	_bind("music_down", [KEY_MINUS, KEY_KP_SUBTRACT])
	_bind("music_up", [KEY_EQUAL, KEY_KP_ADD])
	_bind("horn", [KEY_H])
	_bind_button("radio_next", JOY_BUTTON_DPAD_UP)
	_bind_button("horn", JOY_BUTTON_LEFT_STICK)
	_bind("pause", [KEY_P])
	_bind("quit", [KEY_ESCAPE])
	_bind("map", [KEY_M])
	_bind("players", [KEY_TAB])
	_bind("vigilante", [KEY_G])
	_bind("photo", [KEY_K])
	_bind("talk", [KEY_E])
	_bind_button("talk", JOY_BUTTON_DPAD_LEFT)
	_bind_button("photo", JOY_BUTTON_RIGHT_STICK)
	_bind_button("vigilante", JOY_BUTTON_DPAD_LEFT)
	_bind_button("map", JOY_BUTTON_BACK)
	_bind_axis("accelerate", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_bind_axis("brake", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_bind_axis("steer_left", JOY_AXIS_LEFT_X, -1.0)
	_bind_axis("steer_right", JOY_AXIS_LEFT_X, 1.0)
	_bind_axis("accelerate", JOY_AXIS_LEFT_Y, -1.0)
	_bind_axis("brake", JOY_AXIS_LEFT_Y, 1.0)
	_bind_button("handbrake", JOY_BUTTON_A)
	_bind_button("reset_car", JOY_BUTTON_Y)
	_bind_button("look_back", JOY_BUTTON_B)
	_bind_button("interact", JOY_BUTTON_X)
	_bind_button("sprint", JOY_BUTTON_LEFT_SHOULDER)
	_bind_button("pause", JOY_BUTTON_START)


func _ensure_action(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.15)


func _bind(action: String, keys: Array) -> void:
	_ensure_action(action)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)


func _bind_axis(action: String, axis: JoyAxis, value: float) -> void:
	_ensure_action(action)
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	InputMap.action_add_event(action, e)


func _bind_mouse(action: String, button: MouseButton) -> void:
	_ensure_action(action)
	var e := InputEventMouseButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)


func _bind_button(action: String, button: JoyButton) -> void:
	_ensure_action(action)
	var e := InputEventJoypadButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)


func _setup_environment() -> void:
	# Renk/ışık değerleri her karede DayNightCycle tarafından güncellenir.
	var sky_mat := ProceduralSkyMaterial.new()
	_sky_mat = sky_mat
	sky_mat.sky_top_color = Color(0.22, 0.42, 0.78)
	sky_mat.sky_horizon_color = Color(0.72, 0.78, 0.86)
	sky_mat.ground_horizon_color = Color(0.72, 0.78, 0.86)
	sky_mat.ground_bottom_color = Color(0.3, 0.3, 0.32)
	sky_mat.ground_curve = 0.14  # yüksekten bakınca dünyanın ucunda koyu bir şerit görünmesin
	var sky := Sky.new()
	sky.sky_material = sky_mat
	if not WebPort.compat():  # yansıma haritası tek karede yenilensin; otomatik kip işi karelere yayar ve hiç bitirmez
		sky.process_mode = Sky.PROCESS_MODE_REALTIME

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.ambient_light_color = Color(0.62, 0.6, 0.58)
	env.ambient_light_sky_contribution = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.ssao_enabled = true
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.76, 0.85)
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.25
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-64.0, -30.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 180.0
	add_child(sun)
	_sun = sun


# ---------------------------------------------------------------- araç doğurma

func _start_transform() -> Transform3D:
	var pos := city.lane_point(START_FROM, START_TO, 20.0)
	var dir := (city.node_pos(START_TO) - city.node_pos(START_FROM)).normalized()
	return Transform3D(Basis.looking_at(dir, Vector3.UP), pos + Vector3.UP * 0.9)


func _warm_web() -> void:
	await WebPort.warm_lights(camera)
	await poyraz.storm.funnel.warm(camera)


## Oyuncunun aracını doğurur. Parametresiz: başlangıç noktasında yeni kırmızı araç.
## Kayıttan yüklerken konum, renk, hasar, polis aracı olup olmadığı ve radyo istasyonu verilir.
func _spawn_player_car(xf := Transform3D(), color := START_COLOR, health := 100.0, police := false, station: Variant = null, vtype := "sedan", mods := {}) -> void:
	if xf == Transform3D():
		xf = _start_transform()
	var car := Vehicle.new()
	car.mods = mods.duplicate()
	car.configure(vtype)
	if vtype != "taxi":  # taksi hep sarı
		car.body_color = color
	car.is_police = police  # motor ayarı _take_control'da (polis aracı da oyuncu ayarıyla)
	var fwd := -xf.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.1:
		fwd = Vector3.FORWARD
	car.transform = Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), xf.origin + Vector3.UP * (0.5 if Vehicle.BIG_TYPES.has(vtype) else 0.3))
	add_child(car)
	car.reset_physics_interpolation()
	car.health = clampf(health, 10.0, 100.0)
	if station != null:
		car.set_meta("radio", int(station))
	_take_control(car)


func _spawn_walker(pos: Vector3, health: float) -> void:
	walker = OnFoot.new()
	walker.camera = camera
	walker.surf = surf
	walker.health = health
	walker.position = pos
	add_child(walker)
	walker.reset_physics_interpolation()
	walker.died.connect(_on_walker_died)
	walker.knocked.connect(_on_walker_knocked)
	walker.hurt.connect(_on_walker_hurt)
	_set_target(walker)
	radio.leave_car()


func _spawn_ai_car(info: Dictionary, police: bool) -> Vehicle:
	var car := Vehicle.new()
	car.is_police = police
	var ai: TrafficAI
	if police:
		car.body_color = Color(0.07, 0.09, 0.2)
		car.engine_force = 8800.0
		car.max_speed = 50.0
		var pai := PoliceAI.new()
		pai.player = current_target()
		ai = pai
	else:
		var vt := pick_traffic_type(info["pos"])
		car.configure(vt, true)
		match vt:
			"sport":
				car.body_color = SPORT_COLORS[rng.randi() % SPORT_COLORS.size()]
			"van":
				car.body_color = VAN_COLORS[rng.randi() % VAN_COLORS.size()]
			"moto":
				car.body_color = SPORT_COLORS[rng.randi() % SPORT_COLORS.size()]
				car.rider_thrown.connect(_on_ai_thrown.bind(car))
			"truck":
				car.body_color = TRUCK_COLORS[rng.randi() % TRUCK_COLORS.size()]
			"taxi":
				pass
			_:
				car.body_color = TRAFFIC_COLORS[rng.randi() % TRAFFIC_COLORS.size()]
		ai = TrafficAI.new()
	ai.setup(car, city, info["from"], info["to"])
	if not police:
		ai.cruise_speed *= minf(float(car.spec.ai), 1.0)
	car.ai = ai
	car.add_child(ai)
	if police:
		car.seat_officers(2)
	else:
		car.set_driver(null, rng)
	var dir: Vector3 = info["dir"]
	var pos: Vector3 = info["pos"]
	car.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), pos + Vector3.UP * 0.9)
	add_child(car)
	car.reset_physics_interpolation()
	car.linear_velocity = dir * 8.0
	return car


# ---------------------------------------------------------------- araç / yaya geçişi

func pick_traffic_type(pos: Vector3) -> String:
	var w: Array = TRAFFIC_MIX[city.district_at(pos)]
	var total := 0
	for x in w:
		total += int(x)
	var r := rng.randi() % total
	for k in w.size():
		r -= int(w[k])
		if r < 0:
			return Vehicle.TYPE_ORDER[k]
	return "sedan"


func current_target() -> CollisionObject3D:
	if is_instance_valid(player):
		return player
	return walker


func in_car() -> bool:
	return is_instance_valid(player)


## Görev aracı teslim edildi: oyuncu iner, araç garajda kalır (silinir).
func deliver_car(car: Vehicle) -> void:
	if player == car:
		_exit_car(true)
	abandoned.erase(car)
	car.queue_free()


func _set_target(t: CollisionObject3D) -> void:
	camera.set_target(t)
	wanted.set_player(t)
	traffic.player = t
	peds.player = t
	hud.target = t
	hud.vehicle = player
	hud.walker = walker
	audio.car = player
	daynight.focus = t
	ambience.target = t


func _take_control(car: Vehicle) -> void:
	player = car
	car.set_driver(_player_look)
	car.damage_scale = 0.6
	car.controls_enabled = true
	car.tune(false)  # çalınan trafik / polis aracı: tam motor gücü ve azami hız
	_note_vehicle_type(car)
	car.add_child(PlayerController.new())
	car.crashed.connect(_on_player_crashed)
	car.destroyed.connect(_on_player_destroyed)
	if car.moto:
		car.rider_thrown.connect(_on_player_thrown)
	abandoned.erase(car)
	_set_target(car)
	radio.enter_car(car)


func _release_control() -> void:
	var car := player
	for ch in car.get_children():
		if ch is PlayerController:
			car.remove_child(ch)
			ch.queue_free()
	if car.crashed.is_connected(_on_player_crashed):
		car.crashed.disconnect(_on_player_crashed)
	if car.destroyed.is_connected(_on_player_destroyed):
		car.destroyed.disconnect(_on_player_destroyed)
	if car.rider_thrown.is_connected(_on_player_thrown):
		car.rider_thrown.disconnect(_on_player_thrown)
	car.controls_enabled = false  # sürücüsüz araç el frenini çeker
	car.set_driver(null)
	car.throttle = 0.0
	car.steer_input = 0.0
	car.handbrake = false
	car.damage_scale = 1.0
	abandoned.append(car)
	player = null


## Aracın solunda (doluysa sağında, o da doluysa tavanında) boş bir yer.
func _exit_point(car: Vehicle) -> Vector3:
	if car.boat:
		return sea.exit_point(car)
	if car.type == "ucak" and car.air.agl < 1.0:  # yüzerken: iskele, kıyı ya da su
		return sea.exit_point(car)
	if car.air and car.air.agl > 2.5:  # havada: kapının altından boşluğa
		return car.global_transform * Vector3(-2.4, -2.2, -0.1)
	var space := get_world_3d().direct_space_state
	var c := car.global_position
	var dl := car.door_outside_local()
	for side in [-1.0, 1.0]:
		var p: Vector3 = car.global_transform * Vector3(side * absf(dl.x), 0.0, dl.z)
		var q := PhysicsRayQueryParameters3D.create(c, p)
		q.collision_mask = 1
		q.exclude = [car.get_rid()]
		if space.intersect_ray(q).is_empty():
			return Vector3(p.x, c.y - 0.8, p.z)
	return c + Vector3.UP * 1.3


func _exit_car(instant := false) -> void:
	var car := player
	var pos := _exit_point(car)
	sfx.horn_player.stop()
	var anim := not instant and not instant_doors and _door_side_free(car, pos) and car.linear_velocity.length() < 4.0
	var falling := car.air != null and car.air.agl > 4.0
	var vel := car.linear_velocity
	_release_control()
	_spawn_walker(pos, _walker_health)
	if falling:
		walker.skydive(vel)
	elif anim:
		walker.play_exit(car, pos)
	else:
		_door_sound(car)


## Arabada kapı, teknede güverteye basma sesi.
func _door_sound(car: Vehicle) -> void:
	if car.boat:
		Sfx.play("step", car.global_position, 2.0, 0.75, 5.0)
	else:
		Sfx.play("door", car.global_position, -4.0, randf_range(0.95, 1.05), 4.0)


## Kapı tarafındaki (sol) iniş noktası boş mu? Değilse animasyonsuz inilir.
func _door_side_free(car: Vehicle, pos: Vector3) -> bool:
	if car.boat or car.air:
		return false
	var local := car.global_transform.affine_inverse() * pos
	return local.x < -0.5 and local.y < 0.5


## Garaj: oyuncunun aracı silinir (verisi garajda), oyuncu yanında yaya olarak kalır.
func park_player_car() -> void:
	var car := player
	var pos := _exit_point(car)
	Sfx.play("door", car.global_position, -4.0, randf_range(0.95, 1.05), 4.0)
	sfx.horn_player.stop()
	_release_control()
	abandoned.erase(car)
	car.queue_free()
	_spawn_walker(pos, _walker_health)


## Garajdan çıkan araç: yolu tıkayan trafik aracı kaldırılır, oyuncu araca biner.
func unpark_car(d: Dictionary, xf: Transform3D) -> void:
	for c in traffic.cars:
		if is_instance_valid(c) and c.global_position.distance_to(xf.origin) < 7.0:
			c.queue_free()
	for c in abandoned:
		if is_instance_valid(c) and not c.protected and c.global_position.distance_to(xf.origin) < 7.0:
			c.queue_free()
	_walker_health = walker.health
	walker.queue_free()
	walker = null
	Sfx.play("door", xf.origin, -4.0, randf_range(0.95, 1.05), 4.0)
	_spawn_player_car(xf, d.get("renk", START_COLOR), float(d.get("can", 100.0)), bool(d.get("polis", false)), d.get("radyo", null), String(d.get("tur", "sedan")), d.get("mod", {}))
	player.flat_mask = int(d.get("lastik", 0))


func _nearest_enterable() -> Vehicle:
	if not is_instance_valid(walker):
		return null
	if surf.riding():
		return surf.car if is_instance_valid(surf.car) and not surf.car.remote and not surf.car.is_destroyed else null
	var best: Vehicle = null
	var bd := ENTER_RANGE
	var probe := walker.global_position + Vector3.UP * 0.9
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v.is_destroyed or v.remote:
			continue
		var d := v.global_position.distance_to(probe)
		if v.boat or v.type == "ucak":  # uzun gövdenin en yakın yerine uzaklık
			var l := v.global_transform.affine_inverse() * probe
			var hl := v.len_half() * 0.8
			d = Vector2(l.x, l.z - clampf(l.z, -hl, hl)).length()
		if d < bd:
			bd = d
			best = v
	return best


func _try_enter() -> bool:
	if is_instance_valid(walker) and (walker.in_car_anim() or walker.sky or walker.diving or (walker.skiing and walker.ski_speed() > 3.0)):
		return false
	var car := _nearest_enterable()
	if car == null:
		return false
	if car.ai:
		stats["calinan"] += 1
		var was_police := car.is_police
		var driver_out := rage.car_taken(car)
		_strip_ai(car)
		if was_police:
			wanted.add_heat(2.0, "Polis aracı çaldın!")
		else:
			if not driver_out:
				peds.spawn_fleeing(_exit_point(car) + car.global_basis.z * 1.4, car.global_position)
			if wanted.police_sees_player(60.0):
				wanted.add_heat(1.0, "Polisin gözü önünde araba çaldın!")
			else:
				hud.show_message("Araç senin artık.")
	elif car.boat and sea.patrol.release(car):
		stats["calinan"] += 1
		wanted.add_heat(2.0, "Sahil polisinin teknesini çaldın!")
	elif car.air:
		air.take(car)
	if surf.riding():  # üstündeki araca kapıdan dalar: araç durmadan direksiyon onun
		surf.finish("bindi")
		_door_sound(car)
		_finish_enter(car)
		return true
	var door_pos := _exit_point(car)
	if instant_doors or not _door_side_free(car, door_pos) or walker.global_position.distance_to(door_pos) > 4.5:
		_door_sound(car)
		_finish_enter(car)
		return true
	walker.play_enter(car, door_pos)
	walker.car_anim_done.connect(_on_enter_anim_done.bind(car), CONNECT_ONE_SHOT)
	return true


## Yapay zekâ sürücüsünü araçtan ayırır: araç boş ve frenli kalır.
func _strip_ai(car: Vehicle) -> void:
	traffic.release(car)
	wanted.release(car)
	var ai_node := car.ai
	car.remove_child(ai_node)
	ai_node.queue_free()
	car.ai = null
	car.siren_on = false
	car.controls_enabled = false  # binene kadar fren
	car.throttle = 0.0
	car.set_driver(null)
	car.set_rider(null)


## Motosikletten düşme: oyuncu yere savrulur, kask başını korur; canı çarpmanın şiddetine göre azalır.
func _on_player_thrown(_other: Node, impact: float) -> void:
	var car := player
	if not is_instance_valid(car) or car.moto == null or car.is_destroyed or game_state != "play":
		return
	stats["moto_dusme"] = int(stats.get("moto_dusme", 0)) + 1
	var fwd := -car.global_basis.z
	var vel := (car.linear_velocity + car._prev_vel) * 0.4 + fwd * minf(impact, 14.0) * 0.35 + Vector3.UP * 4.0
	var pos := car.global_position + Vector3.UP * 0.35
	tricks.lose("Düştün!")
	sfx.horn_player.stop()
	_release_control()
	car.moto.fall()
	_spawn_walker(pos, _walker_health)
	walker.tumble(car, vel, clampf((impact - 5.0) * 2.6, 4.0, 70.0))
	_walker_health = maxf(walker.health, 1.0)
	audio.crash(maxf(impact, 9.0))
	camera.add_shake(0.8)
	hud.show_message("Motosikletten düştün!")
	print("[moto] dustu: darbe %.1f, can %d" % [impact, roundi(walker.health)])


## Trafikteki motosikletli düştü: yerde kalır, sonra kalkıp kaçar; motosiklet yolda kalır.
func _on_ai_thrown(other: Node, impact: float, car: Vehicle) -> void:
	if car.ai == null or car.is_destroyed:
		return
	_strip_ai(car)
	car.moto.fall()
	abandoned.append(car)
	var vel := car.linear_velocity * 0.5 + Vector3.UP * 3.5
	peds.spawn_thrown(car.global_position + Vector3.UP * 0.35, car, vel, clampf((impact - 5.0) * 2.0, 2.0, 60.0))
	if other != null and other == player:
		wanted.add_heat(0.4, "Motosikletliyi devirdin!")


func _on_enter_anim_done(_kind: String, ok: bool, car: Vehicle) -> void:
	if not ok or not is_instance_valid(car) or car.is_destroyed or not is_instance_valid(walker):
		return
	car.close_door()
	_finish_enter(car)


func _finish_enter(car: Vehicle) -> void:
	_walker_health = walker.health
	walker.queue_free()
	walker = null
	_take_control(car)


func _enter_prompt() -> String:
	if is_instance_valid(walker) and (walker.in_car_anim() or walker.sky or walker.diving or (walker.skiing and walker.ski_speed() > 3.0)):
		return ""
	var car := _nearest_enterable()
	if car == null:
		return ""
	if car.boat:
		return "F: Polis teknesini çal (+2 yıldız)" if sea.patrol.has(car) else "F: Tekneye bin"
	if car.type == "ucak":
		return "F: Deniz uçağına bin" if air.licensed() or not air.parked(car) else "F: Uçağı kaçır (+2 yıldız)"
	if car.air:
		return "F: Helikoptere bin" if air.licensed() or not air.parked(car) else "F: Helikopteri kaçır (+2 yıldız)"
	if car.ai == null:
		return "F: Motosiklete bin" if car.moto else "F: Araca bin"
	if car.is_police:
		return "F: Polis aracını çal (+2 yıldız)"
	if car.moto:
		return "F: Motosikleti çal"
	return "F: Aracı çal"


# ---------------------------------------------------------------- oyun akışı

func _on_player_crashed(other: Node, impact: float) -> void:
	audio.crash(impact)
	camera.add_shake(clampf(impact / 15.0, 0.0, 1.0))
	if derby.active or poyraz.storm.tossed(player) or poyraz.storm.tossed(other as Vehicle):  # arenada ya da hortumda çarpışmak suç değil
		return
	haul.on_crash(impact)
	var v := other as Vehicle
	if v == null or v.remote:
		return
	rage.on_crash(v, impact)
	var now := Time.get_ticks_msec() / 1000.0
	if v.is_police and v.ai != null and impact > 3.0 and now - _last_police_hit > 4.0:
		_last_police_hit = now
		wanted.add_heat(1.0 if wanted.stars == 0 else 0.5, "Polis aracına çarptın!")
	elif not v.is_police and impact > 5.0 and not (v.has_meta("suspect") and (vigilante.active or story.active or haul.active)):
		wanted.add_heat(0.35, "Kaza yapıp kaçıyorsun!")


func _on_pedestrian_hit(by: Vehicle, speed: float) -> void:
	if by == player and is_instance_valid(player):
		audio.crash(speed * 0.6)
		camera.add_shake(0.3)
		wanted.add_heat(0.5, "Yayaya çarptın!")


func _on_walker_knocked(by: Vehicle, speed: float) -> void:
	audio.crash(speed)
	camera.add_shake(0.8)
	rage.on_crash(by, speed)


func _on_walker_hurt(amount: float) -> void:
	hud.damage_flash(amount)
	camera.add_shake(0.25)


## Birisi ateş etti (Combat / Arsenal "gunfire_listeners" grubunu çağırır).
func on_gunfire(pos: Vector3, loud: float) -> void:
	var t := current_target()
	var d := pos.distance_to(t.global_position) if is_instance_valid(t) else 100.0
	peds.panic(pos, 30.0)
	monsters.gunfire(pos)


func _on_stars_changed(n: int) -> void:
	if n > _last_stars:
		Sfx.play("star_up", Vector3.INF, -2.0)
	elif n == 0 and _last_stars > 0 and game_state == "play":
		Sfx.play("escape")
		if _peak_stars >= 2:
			stats["kacis"] = int(stats.get("kacis", 0)) + 1
	_peak_stars = 0 if n == 0 else maxi(_peak_stars, n)
	_last_stars = n


func _on_money_sound(_money: int, delta: int) -> void:
	if delta > 0:
		Sfx.play("money")
	elif delta < 0:
		Sfx.play("pay", Vector3.INF, -3.0)


func _on_busted() -> void:
	if game_state != "play":
		return
	game_state = "busted"
	var jail := prison.takes(wanted.stars)
	var caught_stars := wanted.stars
	stats["yakalanma"] += 1
	print("[game] yakalandin")
	if is_instance_valid(player):
		player.controls_enabled = false
	if is_instance_valid(walker):
		walker.controls_enabled = false
	missions.fail("Yakalandın.", true)
	race.fail("Yakalandın.", true)
	bounty.fail("")
	heist.fail("")
	smuggling.fail("")
	sea.fail_jobs()
	air.fail_jobs()
	poyraz.storm.cancel("")
	haul.fail("")
	story.fail("")
	Sfx.play("busted")
	hud.show_big("YAKALANDIN!", Color(0.35, 0.55, 1.0))
	if jail:
		await get_tree().create_timer(3.0).timeout
		var paid: bool = game_state == "busted" and await prison.ask(caught_stars)
		if game_state != "busted":  # bu arada kayıt yüklendi
			return
		if paid:
			prison.bail_out()
		else:
			prison.arrest(caught_stars)
		return
	var fine := mini(maxi(100, economy.money / 10), economy.money)
	await get_tree().create_timer(3.5).timeout
	economy.add(-fine)
	var lost := arsenal.confiscate()
	_respawn("Kefalet ödeyip serbest bırakıldın: %s%s" % [Economy.fmt(-fine), "  · Ağır silahlarına el konuldu." if lost else ""])


func _on_player_destroyed() -> void:
	if game_state != "play":
		return
	game_state = "wrecked"
	stats["hurda"] += 1
	print("[game] arac hurda")
	missions.fail("Aracın hurdaya döndü.", true)
	race.fail("Aracın hurdaya döndü.", true)
	bounty.fail("")
	heist.fail("")
	smuggling.fail("")
	sea.fail_jobs()
	air.fail_jobs()
	poyraz.storm.cancel("")
	haul.fail("")
	story.fail("")
	prison.fail("")
	Sfx.play("wasted")
	hud.show_big("ARAÇ HURDAYA DÖNDÜ", Color(1.0, 0.35, 0.2))
	var scrap := business.owns(Business.SCRAPYARD)
	await get_tree().create_timer(3.5).timeout
	if scrap:
		economy.add(Business.SCRAP_PAY)
		_respawn("Yeni bir araçla yeniden başladın. Hurdalığın hurda parası ödedi: %s." % Economy.fmt(Business.SCRAP_PAY))
	else:
		_respawn("Yeni bir araçla yeniden başladın.")


func _on_walker_died() -> void:
	if game_state != "play":
		return
	game_state = "dead"
	stats["yaralanma"] += 1
	print("[game] yaya yaralandi")
	missions.fail("Ağır yaralandın.", true)
	race.fail("Ağır yaralandın.", true)
	bounty.fail("")
	heist.fail("")
	smuggling.fail("")
	sea.fail_jobs()
	air.fail_jobs()
	poyraz.storm.cancel("")
	haul.fail("")
	story.fail("")
	prison.fail("")
	Sfx.play("wasted")
	hud.show_big("AĞIR YARALANDIN", Color(1.0, 0.35, 0.2))
	var bill := mini(200, economy.money)
	await get_tree().create_timer(3.5).timeout
	economy.add(-bill)
	_respawn("Taburcu oldun. Hastane masrafı: %s" % Economy.fmt(-bill))


# ---------------------------------------------------------------- menü, kayıt, istatistik

func _default_stats() -> Dictionary:
	return {"gorev": 0, "gorev_tur": [0, 0, 0, 0], "kazanc": 0, "calinan": 0,
		"yakalanma": 0, "yaralanma": 0, "hurda": 0, "km": 0.0, "araclar": [], "taksi": 0, "taksi_kazanc": 0,
		"yaris": 0, "yaris_birinci": 0, "yaris_kazanc": 0, "isletme_kazanc": 0, "ihracat": 0, "ihracat_kazanc": 0,
		"modifiye_harcama": 0, "nakil_soygun": 0, "nakil_kazanc": 0, "kanunsuz_seviye": 0, "kanunsuz_kazanc": 0,
		"drift_rekor": 0, "drift_kazanc": 0, "araba_sorf": 0.0, "araba_sorf_rekor": 0, "nakavt": 0, "hakaret": 0, "kristal": 0, "firar": 0, "firar_temiz": 0, "firar_kazanc": 0, "hapis": 0, "lunapark_binis": 0, "lunapark_bilet": 0, "lunapark_araba": 0, "yildirim_rekor": 0, "kule_rekor": 0, "carpisan_rekor": 0, "carpisan_birinci": 0, "poligon_rekor": 0, "tir_teslim": 0, "tir_kazanc": 0, "tir_yildiz": 0, "tir_seri": 0, "firtina_av": 0, "firtina_altin": 0, "firtina_kazanc": 0, "hortum": 0, "hortum_ucus": 0, "hortum_foto": 0, "magara_sandik": 0, "magara_kazanc": 0, "kafadar": 0, "kafadar_kazanc": 0, "kulup_galibiyet": 0, "kulup_kazanc": 0, "derbi": 0, "derbi_galibiyet": 0, "derbi_hurda": 0, "derbi_kazanc": 0, "rampa_rekor": 0.0, "kapkac_iade": 0, "kapkac_sakla": 0, "kapkac_kazanc": 0,
		"drift_puan": 0, "rampa_atlayis": 0, "kamera_gecis": 0, "kamera_rekor": 0, "kacis": 0, "odul_avi": 0, "odul_kazanc": 0,
		"buyuk_soygun": 0, "buyuk_soygun_kazanc": 0, "buyuk_soygun_rekor": 0, "temiz_soygun": 0, "kule_soygun": 0, "bayiltilan": 0,
		"hayvan_sev": 0, "bardak_kazanc": 0, "sokak_alis": 0,
		"moto_rekor": 0, "moto_kazanc": 0, "moto_makas": 0, "moto_teker": 0.0, "moto_dusme": 0, "maas": 0,
		"gunluk": 0, "lastik_patlak": 0, "barikat_gecis": 0, "kacak": 0, "kacak_kazanc": 0, "heli_dusurme": 0, "balik": 0, "balik_kazanc": 0, "balik_rekor": 0.0, "deniz_tur": 0, "deniz_kurtarma": 0, "deniz_kazanc": 0, "deniz_kasa": 0, "heli_atlatma": 0, "foto": 0, "foto_cekim": 0,
		"feribot": 0, "kaplica": 0, "dolap": 0, "usta": 0,
		"hikaye_kazanc": 0, "itfaiye_sondurulen": 0, "itfaiye_kazanc": 0, "itfaiye_seviye": 0,
		"parasut": 0, "hava_tur": 0, "hava_ambulans": 0, "hava_kazanc": 0,
		"zombi": 0, "ejderha": 0, "suru_rekor": 0, "hazine": 0, "canavar_kazanc": 0}


## Büyük haritadan hedef noktası (dünya x, z). Şehrin dışındaysa sınıra çekilir.
func set_waypoint(w: Vector2) -> void:
	var s := city.extent()
	if w.x > City.COAST_X:  # Poyraz kıtası
		var e := Lands.EDGE
		waypoint = Vector3(minf(w.x, e.end.x), City.CURB_H, clampf(w.y, e.position.y, e.end.y))
	elif w.x > City.SEA_X + 8.0:  # denizde bir nokta
		waypoint = Vector3(minf(w.x, Sea.EAST), 0.0, clampf(w.y, Sea.NORTH, Sea.SOUTH))
	else:
		waypoint = Vector3(clampf(w.x, 0.0, s), City.CURB_H, clampf(w.y, 0.0, s))
	has_waypoint = true
	_wp_marker.position = waypoint
	_wp_marker.visible = true
	hud._route_t = 0.0
	Sfx.play("checkpoint", Vector3.INF, -8.0, 1.3)


func clear_waypoint() -> void:
	if not has_waypoint:
		return
	has_waypoint = false
	_wp_marker.visible = false
	hud._route_t = 0.0


## Yeni bir araç türü ilk kez sürülünce kaydeder ve haber verir.
func _note_vehicle_type(car: Vehicle) -> void:
	var t := ("police" if car.is_police else car.type)
	var seen: Array = stats.get("araclar", [])
	if seen.has(t):
		return
	seen.append(t)
	stats["araclar"] = seen
	if game_state == "play" and car.boat:
		hud.show_message("%s: W gaz, S geri, Boşluk: fren (tornistan), F: in" % ("Sahil polisinin teknesi" if car.is_police else car.type_name()))
	elif game_state == "play" and car.type == "ucak":
		hud.show_message("Deniz uçağı: W/S gazı artır / kes, A/D dön, Boşluk burnu kaldır, Shift indir")
	elif game_state == "play" and car.air:
		hud.show_message("Helikopter: Boşluk tırman, Shift alçal, W/S ileri / geri, A/D dön")
	elif game_state == "play" and car.type == "carpisan":
		hud.show_message("Çarpışan araba: tamponu kalın, çarpınca az hasar alır.")
	elif game_state == "play" and seen.size() > 1:
		var known := 0
		for k in Vehicle.TYPE_ORDER:
			if seen.has(k):
				known += 1
		var tip := "  ·  Shift + gaz: ön tekeri kaldır" if car.moto else ""
		hud.show_message("Yeni araç türü: %s  (%d/%d)" % ["Polis aracı" if car.is_police else car.type_name(), known, Vehicle.TYPE_ORDER.size()] + tip)


func note_mission_complete(type: int, reward: int) -> void:
	stats["gorev"] += 1
	life.fun(20.0)
	stats["gorev_tur"][type] += 1
	stats["kazanc"] += reward
	saves.autosave.call_deferred()  # görev kapandıktan sonra


func _set_controls(on: bool) -> void:
	if is_instance_valid(player):
		player.controls_enabled = on
	if is_instance_valid(walker):
		walker.controls_enabled = on


## Ana menü: dünya arkada yaşamaya devam eder, kamera oyuncunun etrafında döner.
func enter_menu() -> void:
	game_state = "menu"
	get_tree().paused = false
	hud.visible = false
	_set_controls(false)
	camera.showcase = true
	radio.menu_music = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.show_main()


func start_play(msg := "") -> void:
	game_state = "play"
	get_tree().paused = false
	hud.visible = true
	_set_controls(true)
	camera.showcase = false
	radio.menu_music = false
	menu.hide_menu()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if msg != "":
		hud.show_message(msg)


## look: karakter tasarım ekranında seçilen görünüm (PlayerLook); boşsa varsayılan.
func new_game(look := {}) -> void:
	apply_state({"karakter": look})
	start_play("Yeni oyun! Haritadaki renkli işaretlere git, görev al ve para kazan. Turuncu işaretler: silahçı.")


func continue_game() -> void:
	var slot := saves.latest()
	if slot != "" and saves.load_slot(slot):
		start_play("Kaldığın yerden devam: %s" % SaveSystem.slot_title(slot))
	else:
		new_game()


## Online şehre girildi: ilerleme son kayıttan sürer. Yeni başlayanlar aynı noktaya yığılmasın diye
## sırasına göre yol boyunca dizilir.
func start_online(slot: int) -> void:
	var last := saves.latest() if saves.enabled else ""
	if last == "" or not saves.load_slot(last):
		apply_state({"karakter": settings.get_value("karakter")})
		var xf := player.global_transform
		player.place(xf.translated(-xf.basis.z * 9.0 * (slot % 5)))
	start_play()


func load_game(slot: String) -> bool:
	if not saves.load_slot(slot):
		return false
	start_play("Kayıt yüklendi: %s" % SaveSystem.slot_title(slot))
	return true


func to_main_menu() -> void:
	get_tree().paused = false
	saves.autosave()
	online.leave()
	home.leave_now()
	enter_menu()


func quit_game() -> void:
	print("[game] oyundan cikiliyor (durum: %s)" % game_state)
	get_tree().paused = false
	if game_state in ["play", "home"]:
		saves.autosave()
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		print("[game] pencere kapatma istegi geldi")
		quit_game()


func capture_state() -> Dictionary:
	var d := {
		"para": economy.money,
		"silah_var": arsenal.owned.duplicate(),
		"silah_sarjor": arsenal.mag.duplicate(),
		"silah_yedek": arsenal.reserve.duplicate(),
		"silah_secili": arsenal.current,
		"saat": daynight.hours,
		"hava": weather.get_state(),
		"oynama_suresi": play_time,
		"istatistik": stats.duplicate(true),
		"aracta": in_car(),
		"yaya_can": _walker_health,
		"garaj": garage.get_state(),
		"isletme": business.get_state(),
		"ihracat": exports.get_state(),
		"kaset": cassettes.get_state(),
		"rampa": stunts.get_state(),
		"kamera": cameras.get_state(),
		"odul": bounty.get_state(),
		"soygun": heist.get_state(),
		"firar": prison.get_state(),
		"kulup": club.get_state(),
		"derbi": derby.get_state(),
		"futbol": football.get_state(),
		"lunapark": lunapark.get_state(),
		"tir": haul.get_state(),
		"gunluk": daily.get_state(),
		"foto": photos.get_state(),
		"sokak": street.get_state(),
		"yasam": life.get_state(),
		"karakter": OnFoot.look.duplicate(),
		"deniz": sea.get_state(),
		"poyraz": poyraz.get_state(),
		"hava_isleri": air.get_state(),
		"canavar": monsters.get_state(),
		"hikaye": story.get_state(),
		"basarim": achievements.done.duplicate(),
	}
	if in_car():
		d["arac_konum"] = player.global_transform
		d["arac_renk"] = player.body_color
		d["arac_can"] = player.health
		d["arac_polis"] = player.is_police
		d["arac_tur"] = player.type
		d["arac_radyo"] = int(player.get_meta("radio", 0))
		d["arac_mod"] = player.mods.duplicate()
		d["arac_lastik"] = player.flat_mask
		d["arac_havada"] = player.air != null and player.air.flying()
	elif is_instance_valid(walker):
		d["yaya_konum"] = walker.global_position
		d["yaya_can"] = walker.health
	return d


## Kaydı (ya da boş sözlükle yeni oyunu) dünyaya uygular. Kovalamaca ve görev sıfırlanır.
func apply_state(d: Dictionary) -> void:
	home.reset()
	game_state = "loading"
	get_tree().paused = false
	missions.fail("", true)
	race.reset()
	taxi.reset()
	vigilante.reset()
	fire.reset()
	heist.reset()
	prison.reset()
	metro.reset()
	cash_van.reset()
	snatch.reset()
	drift.reset()
	tricks.reset()
	moto_park.reset()
	sea.reset()
	lunapark.reset()  # poyraz oturanı bırakmadan önce
	poyraz.reset()
	air.reset()
	monsters.reset()
	story.reset()
	bounty.reset()
	rage.reset()
	club.reset()
	taunt.reset()
	buddy.reset()
	derby.reset()
	football.reset()
	haul.reset()
	smuggling.reset()
	street.reset()
	roadblocks.reset()
	heli.reset()
	wanted.reset()
	clear_waypoint()
	hud.hide_big()
	for c in abandoned:
		if is_instance_valid(c):
			c.queue_free()
	abandoned.clear()
	if is_instance_valid(walker):
		walker.queue_free()
	walker = null
	if is_instance_valid(player):
		player.queue_free()
	player = null
	sfx.horn_player.stop()

	economy.money = int(d.get("para", Economy.START_MONEY))
	economy.money_changed.emit(economy.money, 0)
	if d.has("silah_var"):
		arsenal.set_state(d["silah_var"], d.get("silah_sarjor", []), d.get("silah_yedek", []), int(d.get("silah_secili", 0)))
	else:
		arsenal.reset_state()
	daynight.hours = float(d.get("saat", 17.0))
	weather.load_state(d.get("hava", {"durum": start_weather}))
	play_time = float(d.get("oynama_suresi", 0.0))
	stats = _default_stats()
	var st: Dictionary = d.get("istatistik", {})
	for k: String in st.keys():
		stats[k] = st[k]
	_walker_health = clampf(float(d.get("yaya_can", 100.0)), 10.0, 100.0)
	garage.set_state(d.get("garaj", []))
	business.set_state(d.get("isletme", {}))
	if d.has("ihracat"):
		exports.set_state(d["ihracat"])
	else:
		exports.new_order()
	cassettes.set_state(d.get("kaset", []))
	stunts.set_state(d.get("rampa", {}))
	cameras.set_state(d.get("kamera", {}))
	bounty.set_state(d.get("odul", {}))
	club.set_state(d.get("kulup", 0))
	derby.set_state(d.get("derbi", {}))
	football.set_state(d.get("futbol", {}))
	lunapark.set_state(d.get("lunapark", {}))
	haul.set_state(d.get("tir", {}))
	heist.set_state(d.get("soygun", {}))
	prison.set_state(d.get("firar", {}))
	daily.set_state(d.get("gunluk", {}))
	photos.set_state(d.get("foto", []))
	street.set_state(d.get("sokak", {}))
	life.set_state(d.get("yasam", null))
	sea.set_state(d.get("deniz", {}))
	poyraz.set_state(d.get("poyraz", {}))
	air.set_state(d.get("hava_isleri", {}))
	monsters.set_state(d.get("canavar", {}))
	story.set_state(d.get("hikaye", {}))
	achievements.set_state(d.get("basarim", null))
	OnFoot.look = PlayerLook.clean(d.get("karakter"))
	if not d.has("yasam"):
		life.outfit = OnFoot.look.kiyafet
	refresh_look()
	_last_stars = 0
	_peak_stars = 0
	if bool(d.get("aracta", true)):
		var xf: Transform3D = d.get("arac_konum", _start_transform())
		if Vehicle.BOAT_TYPES.has(String(d.get("arac_tur", ""))):
			if not Sea.inside(xf.origin, 1.0):
				xf = sea.spot_xf(0)
			xf.origin.y = BoatRig.FLOAT - 0.3
		elif String(d.get("arac_tur", "")) == "ucak":
			if bool(d.get("arac_havada", false)) or not Sea.inside(xf.origin, 1.0):  # uçarken kaydedildi: en yakın iskelede başlar
				xf = air.seaplanes.spot_xf(Seaplanes.nearest(xf.origin))
		elif Vehicle.AIR_TYPES.has(String(d.get("arac_tur", ""))):
			if bool(d.get("arac_havada", false)):  # uçarken kaydedildi: en yakın pistte başlar
				xf = air.spot_xf(Helipads.nearest(xf.origin))
		else:
			var sp := city.safe_point(xf.origin)  # eski kayıt yeni bir binanın içine düşmesin
			xf.origin = Vector3(sp.x, xf.origin.y, sp.z)
		var col: Color = d.get("arac_renk", START_COLOR)
		_spawn_player_car(xf, col, float(d.get("arac_can", 100.0)), bool(d.get("arac_polis", false)), d.get("arac_radyo", null), String(d.get("arac_tur", "sedan")), d.get("arac_mod", {}))
		player.flat_mask = int(d.get("arac_lastik", 0))
	else:
		var pos: Vector3 = d.get("yaya_konum", _start_transform().origin)
		if SkiSite.covers_point(pos):   # kayak pistinde kaydedildiyse yamaçta, telesiyejdeyse altında başlar
			pos.y = clampf(pos.y, Lands.hill_y(pos.x, pos.z), Lands.hill_y(pos.x, pos.z) + 1.2)
		elif int(CaveSite.locate(pos)[0]) >= 0:   # mağarada kaydedildiyse olduğu yerde başlar
			pass
		elif not Sea.inside(pos):  # iskelede, adada ya da yüzerken kaydedildiyse olduğu yerde başlar
			pos = city.safe_point(pos, true)
		_spawn_walker(pos + Vector3.UP * 0.2, _walker_health)
	game_state = "play"


## Oyuncunun kıyafeti değişti (gardırop ya da kayıt): araçtaki ve evdeki model de bununla kurulur.
func refresh_look() -> void:
	OnFoot.look.kiyafet = life.outfit
	OnFoot._player_style(_player_look)


## Karakter tasarım ekranında seçilen görünümü oyunun ortasında uygular.
func set_look(look: Dictionary) -> void:
	OnFoot.look = PlayerLook.clean(look)
	life.outfit = OnFoot.look.kiyafet
	refresh_look()
	if in_car():
		player.set_driver(_player_look)
	elif is_instance_valid(walker):
		walker.relook()
	if home.inside:
		home.me.relook()


func _respawn(text: String) -> void:
	var t := current_target()
	var far := is_instance_valid(t) and t.global_position.x > City.MID_SEA  # Poyraz tarafında: Mercan'dan devam
	hud.hide_big()
	roadblocks.reset()
	heli.reset()
	wanted.reset()
	if is_instance_valid(walker):
		walker.queue_free()
	walker = null
	if is_instance_valid(player):
		player.queue_free()
	player = null
	_walker_health = 100.0
	var xf := Transform3D()
	if far:
		xf = Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), city.lane_point(Vector2i(32, 6), Vector2i(33, 6), 20.0) + Vector3.UP * 0.9)
	_spawn_player_car(xf)
	game_state = "play"
	hud.show_message(text)


func _physics_process(delta: float) -> void:
	_reset_cd = maxf(_reset_cd - delta, 0.0)
	_enter_cd = maxf(_enter_cd - delta, 0.0)
	var t := current_target()
	if not is_instance_valid(t):
		return

	if game_state == "home":
		play_time += delta
	if game_state == "play":
		play_time += delta
		if has_waypoint and Vector2(t.global_position.x - waypoint.x, t.global_position.z - waypoint.z).length() < 18.0:
			clear_waypoint()
			hud.show_message("Hedef noktasına vardın.")
			Sfx.play("checkpoint", Vector3.INF, -4.0)
		if is_instance_valid(player):
			stats["km"] += absf(player.forward_speed) * delta / 1000.0
		if _enter_cd <= 0.0 and not street.playing() and not poyraz.busy() and not football.active and Input.is_action_just_pressed("interact"):
			_enter_cd = 0.6
			if derby.active:
				hud.show_message("Maç bitmeden araçtan inilmez (Backspace: çekil).")
			elif is_instance_valid(player):
				_exit_car()
			else:
				_try_enter()
			t = current_target()
		if missions.active and Input.is_action_just_pressed("cancel_mission"):
			missions.fail("Görevi iptal ettin.")
		elif race.active and Input.is_action_just_pressed("cancel_mission"):
			race.fail("Yarıştan çekildin.")
		elif sea.job() != null and Input.is_action_just_pressed("cancel_mission"):
			sea.job().cancel("Bıraktın.")
		elif air.job() != null and Input.is_action_just_pressed("cancel_mission"):
			air.job().cancel("Bıraktın.")
		if is_instance_valid(player) and _reset_cd <= 0.0 and Input.is_action_just_pressed("reset_car"):
			_reset_cd = 2.0
			player.reset_upright()
	var tips: Array = ["" if poyraz.busy() or football.active else _enter_prompt(), surf.prompt, club.prompt, derby.prompt, football.prompt, lunapark.prompt, haul.prompt, prison.prompt, taunt.prompt, buddy.prompt, "" if brawl.busy() or taunt.ready_now() or buddy.offering() else street.prompt, home.prompt, sea.prompt, sea.dive.prompt, poyraz.prompt, air.prompt, monsters.prompt, story.prompt, fire.prompt, heist.prompt, metro.prompt].filter(func(s: String) -> bool: return s != "")
	hud.prompt = "   ·   ".join(tips) if game_state == "play" else ""
	radio.chase_on = wanted.stars > 0 and game_state == "play"
	_update_horn(delta)

	var nearest := INF
	for p in wanted.police:
		if is_instance_valid(p) and p.siren_on:
			nearest = minf(nearest, p.global_position.distance_to(t.global_position))
	audio.siren_level = clampf(1.0 - nearest / 170.0, 0.0, 1.0)
	if in_car() and player.siren_on and not player.is_police:  # itfaiye aracının kendi sireni
		audio.siren_level = maxf(audio.siren_level, 0.55)

	_cleanup_t -= delta
	if _cleanup_t <= 0.0:
		_cleanup_t = 2.0
		var keep: Array[Vehicle] = []
		for c in abandoned:
			if not is_instance_valid(c):
				continue
			if not c.protected and c.global_position.distance_to(t.global_position) > 250.0:
				c.queue_free()
			else:
				keep.append(c)
		abandoned = keep

	_run_tests(delta)


## H basılıyken korna çalar; önündeki yayalar kenara kaçar.
func _update_horn(delta: float) -> void:
	_honk_cd = maxf(_honk_cd - delta, 0.0)
	var hp := sfx.horn_player
	var honk := is_instance_valid(player) and game_state == "play" and Input.is_action_pressed("horn")
	if honk:
		hp.global_position = player.global_position
		if not hp.playing:
			hp.play()
		if _honk_cd <= 0.0:
			_honk_cd = 0.6
			var fwd := -player.global_transform.basis.z
			for p in peds.peds:
				if is_instance_valid(p):
					var to := p.global_position - player.global_position
					if to.length() < 18.0 and to.dot(fwd) > 0.0:
						p.flee(player.global_position, 1.5)
	elif hp.playing:
		hp.stop()


func _run_tests(delta: float) -> void:
	if _autodrive and is_instance_valid(player):  # 6 sn düz gaz, sonra sağa sert viraj + el freni
		_test_t += delta
		player.throttle = 1.0
		player.steer_input = 1.0 if _test_t > 6.0 and _test_t < 7.5 else 0.0
		player.handbrake = _test_t > 6.3 and _test_t < 7.0
		if fmod(_test_t, 1.0) < delta:
			print("[test] t=%.0f hiz=%d km/sa dik=%.2f can=%d" % [_test_t, roundi(player.forward_speed * 3.6), player.global_transform.basis.y.y, roundi(player.health)])
	if _foot_test:
		var prev := _test_t
		_test_t += delta
		var crossed := func(x: float) -> bool: return prev < x and _test_t >= x
		if crossed.call(1.0):
			_exit_car()
			print("[test] aractan indi, yaya=%s" % is_instance_valid(walker))
		if is_instance_valid(walker):
			walker.auto_input = Vector2(0, -1) if _test_t > 1.2 and _test_t < 1.7 else Vector2.ZERO
		if _stay_foot:
			return
		if crossed.call(2.5):
			print("[test] kendi aracina bindi=%s" % _try_enter())
		if crossed.call(4.0):
			_exit_car()
		if crossed.call(4.5):
			for c in traffic.cars:
				if is_instance_valid(c) and not c.is_destroyed:
					walker.global_position = c.global_position + c.global_transform.basis.x * 2.2 - Vector3.UP * 0.8
					break
		if crossed.call(4.7):
			print("[test] trafik araci calindi=%s" % _try_enter())
		if crossed.call(6.0):
			var downs := 0
			for p in peds.peds:
				if is_instance_valid(p) and p.is_down:
					downs += 1
			print("[test] yaya sayisi=%d yerde=%d trafik=%d terk=%d" % [peds.peds.size(), downs, traffic.cars.size(), abandoned.size()])


func _process(delta: float) -> void:
	if _autoshot > 0.0:
		_autoshot -= delta
		if _autoshot <= 0.0:
			var img := get_viewport().get_texture().get_image()
			img.save_png(ProjectSettings.globalize_path("res://autoshot.png"))
			print("[test] ekran goruntusu kaydedildi")
			get_tree().quit()
