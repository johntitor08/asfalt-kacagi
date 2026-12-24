class_name Business
extends Node
## İşletmeler: her mahallede bir satılık işletme (açık yeşil "SATILIK" işareti).
## Yayayken işaretin içinde dur, 1 ile satın al. Sahip olduğun işletme her oyun saati kasasına
## gelir koyar (en fazla KASA_SAAT saatlik birikir). İşarete yayayken ya da araçla yavaşça uğrayınca
## kasa toplanır. Aranırken satın alınmaz, kasa toplanmaz. Bazı işletmelerin ayrıcalığı var.

const COLOR := Color(0.75, 1.0, 0.3)
const KASA_SAAT := 12.0
const LIST := [
	{"ad": "Köşe Kahvesi", "etiket": "KÖŞE KAHVESİ", "fiyat": 2500, "gelir": 50, "spot": [Vector2i(2, 4), Vector2i(3, 4)], "tabela": "tabela_kahve",
		"ayricalik": "Yayayken uğrayınca canın dolar."},
	{"ad": "Oto Yıkama", "etiket": "OTO YIKAMA", "fiyat": 4000, "gelir": 80, "spot": [Vector2i(1, 9), Vector2i(1, 10)], "tabela": "tabela_yikama",
		"ayricalik": "Boya & tamir atölyeleri yarı fiyatına."},
	{"ad": "Hurdalık", "etiket": "HURDALIK", "fiyat": 6000, "gelir": 120, "spot": [Vector2i(11, 14), Vector2i(12, 14)], "tabela": "tabela_hurda",
		"ayricalik": "Aracın hurdaya dönünce hurdalık sana $250 hurda parası öder."},
	{"ad": "Soğuk Hava Deposu", "etiket": "SOĞUK HAVA DEPOSU", "fiyat": 7500, "gelir": 150, "spot": [Vector2i(14, 8), Vector2i(15, 8)], "tabela": "tabela_soguk",
		"ayricalik": "Liman ihracatı %20 fazla öder."},
	{"ad": "Gece Kulübü", "etiket": "GECE KULÜBÜ", "fiyat": 15000, "gelir": 300, "spot": [Vector2i(9, 5), Vector2i(10, 5)], "tabela": "tabela_kulup",
		"ayricalik": "Gece (22:00-06:00) iki kat gelir."},
]
const CAFE := 0
const CARWASH := 1
const SCRAPYARD := 2
const COLD_STORE := 3
const SCRAP_PAY := 250
const CLUB := 4

var game: Game
var city: City
var markers: Array[WorldMarker] = []
var signs: Array[Node3D] = []  # Blender tabelaları (modeller yoksa boş)
var owned: Array[bool] = []
var kasa: Array[float] = []
var open := -1          # içinde yaya olarak durulan işletme (-1: yok)
var _used: Array[bool] = []
var _last_hours := -1.0


func _ready() -> void:
	for it: Dictionary in LIST:
		var m := WorldMarker.new()
		m.color = COLOR
		m.height = 9.0
		m.radius = 2.4
		m.label = "SATILIK"
		m.position = city.lane_point(it.spot[0], it.spot[1], City.BLOCK * 0.5)
		add_child(m)
		markers.append(m)
		_used.append(false)
		var sg := make_sign(city, String(it.tabela), String(it.etiket), it.spot)
		if sg:
			add_child(sg)
			signs.append(sg)
	reset()


## Kaldırım kenarında, işaretin yanında Blender tabelası: direk, asma tabla (iki yüzünde ad), simge.
## Direğin çarpışması vardır. Blender modelleri yoksa null.
static func make_sign(c: City, model: String, text: String, spot: Array) -> Node3D:
	if not BuildingKit.available():
		return null
	var root := BuildingKit.spawn(model)
	root.transform = c.curb_sign_xf(spot[0], spot[1], City.BLOCK * 0.5)
	for mi: MeshInstance3D in root.get_children():
		mi.visibility_range_end = 450.0
	for s: float in [-1.0, 1.0]:
		var lb := Label3D.new()
		lb.text = text
		lb.font_size = 64
		lb.outline_size = 14
		lb.pixel_size = 0.0058 if text.length() <= 13 else 0.0044  # uzun ad iki satıra sığsın
		lb.width = 2.2 / lb.pixel_size
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lb.modulate = Color(1.0, 0.97, 0.9)
		lb.outline_modulate = Color(0, 0, 0, 0.85)
		lb.visibility_range_end = 220.0
		lb.position = BuildingKit.SIGN_BOARD + Vector3(0.095 * s, 0, 0)
		lb.rotation.y = PI * 0.5 * s
		root.add_child(lb)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.15
	sh.height = 4.3
	cs.shape = sh
	cs.position = Vector3(0, 2.15, 0)
	body.add_child(cs)
	root.add_child(body)
	return root


func reset() -> void:
	owned.clear()
	kasa.clear()
	for i in LIST.size():
		owned.append(false)
		kasa.append(0.0)
	_refresh_labels()


func name_of(i: int) -> String:
	return String(LIST[i].ad)


## Büyük harfli ad (Godot'nun to_upper'ı Türkçe i'yi İ yapmaz).
func label_of(i: int) -> String:
	return String(LIST[i].etiket)


func owns(i: int) -> bool:
	return i >= 0 and i < owned.size() and owned[i]


func owned_count() -> int:
	return owned.count(true)


func cap(i: int) -> float:
	return float(LIST[i].gelir) * KASA_SAAT


static func is_night(h: float) -> bool:
	return h >= 22.0 or h < 6.0


## i. işletmenin şu anki saatlik geliri.
func rate(i: int, h: float) -> float:
	var r := float(LIST[i].gelir)
	if i == CLUB and is_night(h):
		r *= 2.0
	return r


func hourly_total(h: float) -> int:
	var t := 0.0
	for i in LIST.size():
		if owned[i]:
			t += rate(i, h)
	return roundi(t)


func _refresh_labels() -> void:
	for i in markers.size():
		var l := markers[i]._label
		if l:
			l.text = label_of(i) if owned[i] else "SATILIK"


func _process(_delta: float) -> void:
	var h := game.daynight.hours
	if _last_hours < 0.0 or not (game.game_state in ["play", "home"]):
		_last_hours = h
		return
	var dh := fposmod(h - _last_hours, 24.0)
	_last_hours = h
	if dh <= 0.0 or dh > 6.0:  # kayıt yükleme gibi sıçramalar sayılmaz
		return
	for i in LIST.size():
		if owned[i]:
			kasa[i] = minf(kasa[i] + rate(i, h) * dh, cap(i))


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
			var d := car.global_position.distance_to(mpos) if car.air == null else INF
			if d > 12.0:
				_used[i] = false
			elif d < 5.5 and not _used[i] and car.linear_velocity.length() < 5.0:
				_used[i] = true
				if owned[i]:
					collect(i)
				else:
					game.hud.show_message("Satılık: %s (%s). Yayayken işaretin içinde 1'e basıp satın alabilirsin." % [name_of(i), Economy.fmt(int(LIST[i].fiyat))])
		elif is_instance_valid(walker):
			var to := mpos - walker.global_position
			to.y = 0.0
			if to.length() < 3.0:
				open = i
	if open >= 0 and was != open:
		_enter_on_foot(open)
	if open >= 0 and not owned[open] and Input.is_action_just_pressed("weapon_1"):
		buy(open)


func _enter_on_foot(i: int) -> void:
	if not owned[i]:
		return
	collect(i)
	if i == CAFE and is_instance_valid(game.walker) and game.walker.health < 100.0:
		game.walker.health = 100.0
		game.hud.show_message("Köşe Kahvesi'nde bir çay içtin, canın doldu.")


## Kasayı toplar; toplanan miktarı döndürür.
func collect(i: int) -> int:
	if not owned[i]:
		return 0
	if game.wanted.stars > 0:
		game.hud.show_message("Aranırken kasaya uğrayamazsın. Önce polisi atlat.")
		return 0
	var amount := floori(kasa[i])
	if amount < 1:
		game.hud.show_message("%s kasası boş. Saatte %s birikir." % [name_of(i), Economy.fmt(roundi(rate(i, game.daynight.hours)))])
		return 0
	kasa[i] -= amount
	game.economy.add(amount)
	game.stats["isletme_kazanc"] = int(game.stats.get("isletme_kazanc", 0)) + amount
	game.hud.show_message("%s kasasından %s aldın." % [name_of(i), Economy.fmt(amount)])
	print("[isletme] %s kasasi toplandi: %d" % [name_of(i), amount])
	return amount


func buy(i: int) -> bool:
	if owned[i]:
		return false
	if game.wanted.stars > 0:
		game.hud.show_message("Aranırken kimse sana işletme satmaz. Önce polisi atlat.")
		return false
	var price := int(LIST[i].fiyat)
	if game.economy.money < price:
		game.hud.show_message("%s için %s gerekli (paran %s)." % [name_of(i), Economy.fmt(price), Economy.fmt(game.economy.money)])
		return false
	game.economy.add(-price)
	owned[i] = true
	kasa[i] = 0.0
	_refresh_labels()
	Sfx.play("mission_pass", Vector3.INF, -4.0)
	var perk := String(LIST[i].ayricalik)
	game.hud.flash_big("%s SENİN" % label_of(i), COLOR, 2.2)
	game.hud.show_message("Saatte %s kazandırır, kasada en fazla %d saatlik birikir.%s" % [
		Economy.fmt(int(LIST[i].gelir)), int(KASA_SAAT), ("  " + perk) if perk != "" else ""])
	print("[isletme] satin alindi: %s" % name_of(i))
	if game.saves:
		game.saves.autosave.call_deferred()
	return true


func panel_text() -> String:
	var i := open
	var it: Dictionary = LIST[i]
	var lines := "%s  ·  %s\n" % [label_of(i), city.district_name(city.district_at(markers[i].global_position))]
	if owned[i]:
		lines += "\nSahibi: sen\nSaatlik gelir: %s\nKasa: %s / %s" % [Economy.fmt(roundi(rate(i, game.daynight.hours))), Economy.fmt(floori(kasa[i])), Economy.fmt(roundi(cap(i)))]
	else:
		lines += "\nFiyat: %s   (paran %s)\nSaatlik gelir: %s" % [Economy.fmt(int(it.fiyat)), Economy.fmt(game.economy.money), Economy.fmt(int(it.gelir))]
	if String(it.ayricalik) != "":
		lines += "\nAyrıcalık: %s" % it.ayricalik
	if not owned[i]:
		lines += "\n\n" + ("Aranırken satın alınamaz." if game.wanted.stars > 0 else "Satın almak için 1'e bas.")
	return lines


func get_state() -> Dictionary:
	return {"sahip": owned.duplicate(), "kasa": kasa.duplicate()}


func set_state(d: Dictionary) -> void:
	reset()
	var o: Array = d.get("sahip", [])
	var k: Array = d.get("kasa", [])
	for i in mini(o.size(), owned.size()):
		owned[i] = bool(o[i])
	for i in mini(k.size(), kasa.size()):
		kasa[i] = clampf(float(k[i]), 0.0, cap(i))
	_refresh_labels()
	_last_hours = -1.0
