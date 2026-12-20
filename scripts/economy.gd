class_name Economy
extends Node
## Oyuncunun parası (diske kaydedilir) ve boya-tamir atölyeleri.
## Atölye: araçla içine yavaşça gir; ücret ödenir, araç tamir edilip boyanır, aranma sıfırlanır.

signal money_changed(money: int, delta: int)

const START_MONEY := 500
const SHOP_SPOTS := [[Vector2i(1, 1), Vector2i(1, 2)], [Vector2i(8, 8), Vector2i(9, 8)], [Vector2i(3, 8), Vector2i(2, 8)], [Vector2i(8, 2), Vector2i(8, 1)],
	[Vector2i(13, 5), Vector2i(13, 6)], [Vector2i(6, 13), Vector2i(7, 13)],
	[Vector2i(34, 5), Vector2i(35, 5)], [Vector2i(49, 7), Vector2i(50, 7)]]  # Mercan, Karçam
const PAINTS := [Color(0.1, 0.3, 0.75), Color(0.9, 0.9, 0.92), Color(0.1, 0.1, 0.12), Color(0.15, 0.5, 0.25),
	Color(0.9, 0.7, 0.1), Color(0.6, 0.1, 0.5), Color(0.85, 0.35, 0.1), Color(0.5, 0.52, 0.55)]

var money := START_MONEY
var game: Game
var city: City
var shops: Array[WorldMarker] = []
var _shop_used: Array[bool] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for spot in SHOP_SPOTS:
		var m := WorldMarker.new()
		m.color = Color(0.3, 1.0, 0.45)
		m.height = 8.0
		m.radius = 2.2
		m.label = "BOYA & TAMİR"
		m.position = city.lane_point(spot[0], spot[1], City.BLOCK * 0.5)
		add_child(m)
		shops.append(m)
		_shop_used.append(false)


static func fmt(amount: int) -> String:
	var s := str(absi(amount))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if amount < 0 else "") + "$" + s + out


func add(amount: int) -> void:
	var before := money
	money = maxi(money + amount, 0)
	money_changed.emit(money, money - before)


func shop_cost() -> int:
	var c := 150 + 200 * game.wanted.stars
	if game.business and game.business.owns(Business.CARWASH):
		c /= 2  # Oto Yıkama sahibine yarı fiyat
	return c


func _physics_process(_delta: float) -> void:
	var car := game.player
	for i in shops.size():
		var shop := shops[i]
		if not is_instance_valid(car) or car.air:
			_shop_used[i] = false
			continue
		var d := car.global_position.distance_to(shop.global_position)
		if d > 14.0:
			_shop_used[i] = false
		elif d < 6.0 and not _shop_used[i] and car.linear_velocity.length() < 6.0 and game.game_state == "play":
			_shop_used[i] = true
			_use_shop(car)


func _use_shop(car: Vehicle) -> void:
	var cost := shop_cost()
	if money < cost:
		game.hud.show_message("Yeterli paran yok: %s gerekli." % fmt(cost))
		return
	add(-cost)
	car.repair_and_paint(PAINTS[_rng.randi() % PAINTS.size()])
	var had_stars := game.wanted.stars > 0
	game.wanted.clear("")
	game.hud.show_message("Araç tamir edildi ve boyandı%s  (%s)" % [", polis izini kaybetti!" if had_stars else "", fmt(-cost)])
