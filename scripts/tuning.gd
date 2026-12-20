class_name Tuning
extends Node3D
## Modifiye atölyesi (Sanayi): araçla işaretin içinde yavaşça durunca panel açılır; 1-4 ile
## aracın motorunu, frenini, zırhını yükseltir ya da nitro taktırırsın; 5 ile patlamaz lastik (polisin
## çivili şeridinde patlamaz, patlak lastikleri de değiştirir). Yükseltmeler araçla birlikte garaja ve
## kayda yazılır. Nitro araçtayken Shift ile yanar, tüp boşalınca kendiliğinden dolar.

const COLOR := Color(0.55, 0.68, 0.85)
const SPOT := [Vector2i(10, 12), Vector2i(11, 12)]
const PARTS := [
	{"key": "motor", "ad": "Motor", "fiyat": [800, 1600, 3000], "etki": "güç +%%%d, azami hız +%%%d"},
	{"key": "fren", "ad": "Fren", "fiyat": [500, 1000, 1800], "etki": "fren gücü +%%%d"},
	{"key": "zirh", "ad": "Zırh", "fiyat": [900, 1800, 3200], "etki": "gelen hasar -%%%d"},
	{"key": "nitro", "ad": "Nitro", "fiyat": [2500], "etki": "Shift: 3 sn itiş"},
	{"key": "lastik", "ad": "Lastik", "fiyat": [2000], "etki": "patlamaz: çivili şeritten etkilenmez"},
]
const SWITCHES := ["nitro", "lastik"]  # tek seviyeli (takılı / değil) parçalar
const OPEN_RANGE := 5.5
const OPEN_SPEED := 4.0

var game: Game
var city: City
var marker: WorldMarker
var sign: Node3D
var open := false   # araçla işaretin içinde, panel açık


func _ready() -> void:
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 10.0
	marker.radius = 2.6
	marker.label = "MODİFİYE"
	marker.position = city.lane_point(SPOT[0], SPOT[1], City.BLOCK * 0.5)
	add_child(marker)
	sign = Business.make_sign(city, "tabela_atolye", "MODİFİYE ATÖLYESİ", SPOT)
	if sign:
		add_child(sign)


## Parçanın şu anki seviyesi (nitro ve lastik 0 / 1).
static func level_of(mods: Dictionary, k: String) -> int:
	if SWITCHES.has(k):
		return 1 if bool(mods.get(k, false)) else 0
	return clampi(int(mods.get(k, 0)), 0, 3)


static func max_level(i: int) -> int:
	return (PARTS[i].fiyat as Array).size()


## i. parçanın sıradaki seviyesinin fiyatı (son seviyedeyse -1).
static func price(mods: Dictionary, i: int) -> int:
	var lv := level_of(mods, String(PARTS[i].key))
	var prices: Array = PARTS[i].fiyat
	return int(prices[lv]) if lv < prices.size() else -1


## Garaj listesi için kısa özet: "  · M2 F1 Z3 N".
static func short_text(mods: Dictionary) -> String:
	var t := ""
	for i in 3:
		var lv := level_of(mods, String(PARTS[i].key))
		if lv > 0:
			t += " %s%d" % [String(PARTS[i].ad).substr(0, 1), lv]
	if level_of(mods, "nitro") > 0:
		t += " N"
	if level_of(mods, "lastik") > 0:
		t += " L"
	return "  ·" + t if t != "" else ""


static func spent(mods: Dictionary) -> int:
	var t := 0
	for i in PARTS.size():
		var prices: Array = PARTS[i].fiyat
		for k in level_of(mods, String(PARTS[i].key)):
			t += int(prices[k])
	return t


func _physics_process(_delta: float) -> void:
	var was := open
	open = false
	if game.game_state != "play" or not is_instance_valid(game.player) or game.player.air:
		return
	var car := game.player
	var d := Vector2(car.global_position.x - marker.global_position.x, car.global_position.z - marker.global_position.z).length()
	if d < OPEN_RANGE and car.linear_velocity.length() < OPEN_SPEED and not car.is_destroyed:
		open = true
	if open and not was:
		Sfx.play("switch", Vector3.INF, -6.0)
	if open:
		for i in PARTS.size():
			if Input.is_action_just_pressed("weapon_%d" % (i + 1)):
				buy(i)


## Oyuncunun aracına i. parçanın sıradaki seviyesini takar.
func buy(i: int) -> bool:
	var car := game.player
	if not is_instance_valid(car):
		return false
	if game.wanted.stars > 0:
		game.hud.show_message("Aranırken atölye çalışmaz. Önce polisi atlat.")
		return false
	var p := price(car.mods, i)
	var part: Dictionary = PARTS[i]
	if p < 0:
		game.hud.show_message("%s zaten en üst seviyede." % part.ad)
		return false
	if game.economy.money < p:
		game.hud.show_message("%s için %s gerekiyor." % [part.ad, Economy.fmt(p)])
		Sfx.play("dry", Vector3.INF, -4.0)
		return false
	game.economy.add(-p)
	var k := String(part.key)
	if k == "nitro":
		car.mods["nitro"] = true
		car.nitro = 1.0
	elif k == "lastik":
		car.mods["lastik"] = true
		car.repair_tires()
	else:
		car.mods[k] = level_of(car.mods, k) + 1
	car.tune(false)
	game.stats["modifiye_harcama"] = int(game.stats.get("modifiye_harcama", 0)) + p
	var lv := level_of(car.mods, k)
	if k == "nitro":
		game.hud.show_message("Nitro takıldı (%s). Gaza basarken Shift'i basılı tut; tüp 20 saniyede dolar." % Economy.fmt(p))
	elif k == "lastik":
		game.hud.show_message("Patlamaz lastik takıldı (%s). Polisin çivili şeridinden artık korkma." % Economy.fmt(p))
	else:
		game.hud.show_message("%s %d. seviyeye çıktı (%s)." % [part.ad, lv, Economy.fmt(p)])
	Sfx.play("pay", Vector3.INF, -4.0)
	print("[atolye] %s -> %d (%d)" % [k, lv, p])
	game.saves.autosave()
	return true


func _effect(i: int, lv: int) -> String:
	match i:
		0:
			return String(PARTS[0].etki) % [roundi((Vehicle.MOD_ENGINE[lv] - 1.0) * 100.0), roundi((Vehicle.MOD_TOP[lv] - 1.0) * 100.0)]
		1:
			return String(PARTS[1].etki) % roundi((Vehicle.MOD_BRAKE[lv] - 1.0) * 100.0)
		2:
			return String(PARTS[2].etki) % roundi((1.0 - Vehicle.MOD_ARMOR[lv]) * 100.0)
	return String(PARTS[i].etki)


func panel_text() -> String:
	var car := game.player
	if not is_instance_valid(car):
		return ""
	var lines := "MODİFİYE ATÖLYESİ  ·  %s\n" % ("Polis aracı" if car.is_police else car.type_name())
	if game.wanted.stars > 0:
		return lines + "\nAranırken atölye çalışmaz.\nÖnce polisi atlat."
	for i in PARTS.size():
		var k := String(PARTS[i].key)
		var lv := level_of(car.mods, k)
		var mx := max_level(i)
		var bar := "■".repeat(lv) + "□".repeat(mx - lv)
		var p := price(car.mods, i)
		var next := "en üst seviye" if p < 0 else ("%s  →  %s" % [Economy.fmt(p), _effect(i, 1 if SWITCHES.has(k) else lv + 1)])
		if k == "nitro" and lv > 0:
			next = "takılı  ·  Shift ile yanar"
		elif k == "lastik" and lv > 0:
			next = "takılı  ·  çivili şeritte patlamaz"
		lines += "\n%d   %-6s %s   %s" % [i + 1, String(PARTS[i].ad), bar, next]
	lines += "\n\nYükseltmeler araçla birlikte garaja ve kayda yazılır."
	return lines
