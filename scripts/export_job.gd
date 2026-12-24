class_name ExportJob
extends Node
## Liman ihracatı: rıhtımdaki bronz "İHRACAT" işareti her gün üç araç türü ister.
## İstenen türde bir aracı işaretin içine yavaşça getir: araç gemiye yüklenir, hasarına göre ödenir
## ve sen yanında inersin. Üçü de teslim edilince günün primi gelir. Liste her sabah 06:00'da yenilenir.
## Polis aracı, görev aracı ve aranırken araç alınmaz.

const COLOR := Color(0.78, 0.55, 0.32)
const SPOT := [Vector2i(16, 4), Vector2i(16, 5)]  # rıhtım yolu, gemi bordasında
const ORDER_SIZE := 3
const DAY_START := 6.0
const BONUS := 1500
const PRICES := {"sedan": 700, "hatch": 500, "sport": 1500, "taxi": 650, "pickup": 900, "van": 1000, "truck": 1800, "moto": 600}

var game: Game
var city: City
var marker: WorldMarker
var sign: Node3D  # Blender tabelası (modeller yoksa null)
var order: Array = []     # istenen türler
var done: Array = []      # teslim edildi mi
var open := false         # yayayken işaretin içinde mi
var _used := false
var _last_hours := -1.0
var _last_car: Vehicle = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 10.0
	marker.radius = 2.6
	marker.label = "İHRACAT"
	marker.position = city.lane_point(SPOT[0], SPOT[1], City.BLOCK * 0.5)
	add_child(marker)
	sign = Business.make_sign(city, "tabela_ihracat", "LİMAN İHRACAT", SPOT)
	if sign:
		add_child(sign)
	new_order()


## Bugünün listesi: birbirinden farklı üç tür (taksi hariç değil; her tür olabilir).
func new_order() -> void:
	var pool: Array = Vehicle.TYPE_ORDER.duplicate()
	order.clear()
	done.clear()
	for k in ORDER_SIZE:
		var t: String = pool[_rng.randi() % pool.size()]
		pool.erase(t)
		order.append(t)
		done.append(false)


func remaining() -> int:
	return done.count(false)


func wants(t: String) -> bool:
	var k := order.find(t)
	return k >= 0 and not done[k]


## Aracın şu anki ihracat değeri (hasara ve Soğuk Hava Deposu ayrıcalığına göre).
func price_for(car: Vehicle) -> int:
	var base := float(PRICES.get(car.type, 600))
	var p := base * (0.4 + 0.6 * clampf(car.health / 100.0, 0.0, 1.0))
	if game.business and game.business.owns(Business.COLD_STORE):
		p *= 1.2
	return roundi(p / 10.0) * 10


func order_text(sep := ", ") -> String:
	var parts := []
	for k in order.size():
		var nm := String(Vehicle.TYPES[order[k]].name)
		parts.append(("✓ " + nm) if done[k] else nm)
	return sep.join(parts)


func _process(_delta: float) -> void:
	var h := game.daynight.hours
	if _last_hours >= 0.0 and game.game_state in ["play", "home"]:
		var dh := fposmod(h - _last_hours, 24.0)
		if dh > 0.0 and dh < 6.0 and fposmod(DAY_START - _last_hours, 24.0) < dh:
			new_order()
			game.hud.show_message("Liman ihracatının yeni listesi: %s." % order_text())
	_last_hours = h


func _physics_process(_delta: float) -> void:
	open = false
	if game.game_state != "play":
		return
	var car := game.player
	# yeni bindiğin araç listedeyse haber ver
	if car != _last_car:
		_last_car = car
		if is_instance_valid(car) and not car.is_police and wants(car.type) and not (game.missions.active and game.missions._car == car):
			game.hud.show_message("Bu %s Liman ihracatının listesinde: rıhtıma getirirsen %s." % [car.type_name().to_lower(), Economy.fmt(price_for(car))])
	var mpos := marker.global_position
	if is_instance_valid(car):
		var d := car.global_position.distance_to(mpos) if car.air == null else INF
		if d > 14.0:
			_used = false
		elif d < 6.0 and not _used and car.linear_velocity.length() < 4.0:
			_used = true
			deliver()
	elif is_instance_valid(game.walker):
		var to := mpos - game.walker.global_position
		to.y = 0.0
		open = to.length() < 3.0


## Oyuncunun aracını teslim etmeye çalışır. Başarılıysa ödenen tutar, değilse 0.
func deliver() -> int:
	var car := game.player
	if not is_instance_valid(car):
		return 0
	if game.wanted.stars > 0:
		game.hud.show_message("Gemiye polisi getiremezsin! Önce onları atlat.")
		return 0
	if car.is_police:
		game.hud.show_message("Polis aracı ihraç edilmez. Bugün istenenler: %s." % order_text())
		return 0
	if game.missions.active and game.missions._car == car:
		game.hud.show_message("Görev aracını gemiye yükleyemezsin.")
		return 0
	if game.taxi.carrying:
		game.hud.show_message("Önce yolcunu bırak.")
		return 0
	if not wants(car.type):
		if remaining() == 0:
			game.hud.show_message("Bugünün ihracatı tamam. Yeni liste sabah 06:00'da.")
		else:
			game.hud.show_message("Bu araç istenmiyor. Bugün istenenler: %s." % order_text())
		return 0
	var pay := price_for(car)
	var nm := car.type_name()
	var tp := car.type
	done[order.find(tp)] = true
	game.park_player_car()
	game.economy.add(pay)
	game.stats["ihracat"] = int(game.stats.get("ihracat", 0)) + 1
	var total := pay
	if remaining() == 0:
		game.economy.add(BONUS)
		total += BONUS
		game.hud.flash_big("İHRACAT TAMAM", COLOR, 2.0)
		game.hud.show_message("%s gemiye yüklendi: %s. Günün listesi tamamlandı, prim %s! Yeni liste sabah 06:00'da." % [nm, Economy.fmt(pay), Economy.fmt(BONUS)])
		Sfx.play("mission_pass", Vector3.INF, -4.0)
	else:
		game.hud.show_message("%s gemiye yüklendi: %s. Kalan: %d araç (%s)." % [nm, Economy.fmt(pay), remaining(), order_text()])
		Sfx.play("ship_horn", marker.global_position, -6.0)
	game.stats["ihracat_kazanc"] = int(game.stats.get("ihracat_kazanc", 0)) + total
	print("[ihracat] teslim: %s %d (kalan %d)" % [tp, pay, remaining()])
	if game.saves:
		game.saves.autosave.call_deferred()
	return total


func panel_text() -> String:
	var lines := "LİMAN İHRACATI\n"
	for k in order.size():
		var t: String = order[k]
		lines += "\n%s   %s   %s" % ["✓" if done[k] else "•", String(Vehicle.TYPES[t].name), "teslim edildi" if done[k] else "≈ " + Economy.fmt(int(PRICES[t]))]
	lines += "\n\nİstenen türde bir aracı işaretin içine yavaşça getir.\nÖdeme hasara göre azalır. Üçü de gelince %s prim.\nListe her sabah 06:00'da yenilenir." % Economy.fmt(BONUS)
	return lines


func get_state() -> Dictionary:
	return {"liste": order.duplicate(), "teslim": done.duplicate()}


func set_state(d: Dictionary) -> void:
	var o: Array = d.get("liste", [])
	var t: Array = d.get("teslim", [])
	var ok := o.size() == ORDER_SIZE and t.size() == ORDER_SIZE
	for x in o:
		if not PRICES.has(String(x)):
			ok = false
	if not ok:
		new_order()
		return
	order = o.duplicate()
	done = []
	for x in t:
		done.append(bool(x))
	_last_hours = -1.0
