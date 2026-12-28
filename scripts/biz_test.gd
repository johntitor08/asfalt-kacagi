extends Node
## --biz-test: işletmeler (satın alma, gelir, kasa sınırı, toplama, ayrıcalıklar, kayıt),
## Liman ihracatı (teslim, yanlış tür, polis/aranma engeli, prim, gün dönümü, kayıt) ve
## kayıp kasetler (yerleşim, toplama, ara ödüller, kayıt).
## --biz-shot: ayrıca işletme paneli, ihracat paneli ve kaset görüntüleri (pencereli).

var game: Game
var shot_mode := false
var _fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[isl] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _shot(name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://biz_shot_%s.png" % name))
	print("[isl] goruntu: %s" % name)


func _press(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
	await get_tree().physics_frame


## Ekranın ortasındaki büyük yazı çıkmalı, birkaç saniye sonra da kendiliğinden kaybolmalı.
func _banner_gone(text: String) -> void:
	var seen: bool = game.hud._big.visible and game.hud._big.text.contains(text)
	await _wait(3.0)
	_check(seen and not game.hud._big.visible, "buyuk yazi cikip kayboluyor: %s" % text)


func _on_foot(pos: Vector3) -> void:
	game.apply_state({"aracta": false, "yaya_konum": pos, "para": game.economy.money, "isletme": game.business.get_state(),
		"ihracat": game.exports.get_state(), "kaset": game.cassettes.get_state(), "saat": game.daynight.hours})
	await _wait(0.5)


func _in_car(t: String, pos: Vector3, dir: Vector3) -> void:
	game.apply_state({"aracta": true, "arac_tur": t, "arac_konum": Transform3D(Basis.looking_at(dir, Vector3.UP), pos),
		"para": game.economy.money, "isletme": game.business.get_state(), "ihracat": game.exports.get_state(),
		"kaset": game.cassettes.get_state(), "saat": game.daynight.hours})
	await _wait(0.5)


## Oyun saatini adım adım ilerletir (işletmeler aradaki farkı toplar).
func _advance_hours(h: float, step := 0.25) -> void:
	var n := ceili(h / step)
	for k in n:
		game.daynight.hours = fmod(game.daynight.hours + step, 24.0)
		await get_tree().process_frame


func _drive_into(pos: Vector3, max_t := 20.0) -> void:
	var el := 0.0
	while game.in_car() and el < max_t:
		var to := pos - game.player.global_position
		to.y = 0.0
		if to.length() < 2.0:
			Input.action_release("accelerate")
			Input.action_press("brake")
		elif game.player.forward_speed < 3.0:
			Input.action_release("brake")
			Input.action_press("accelerate")
		else:
			Input.action_release("accelerate")
		await get_tree().physics_frame
		el += get_physics_process_delta_time()
	Input.action_release("accelerate")
	Input.action_release("brake")


func _run() -> void:
	game.daynight.hours = 11.0
	await _wait(0.5)
	await _business_tests()
	await _export_tests()
	await _cassette_tests()
	await _sign_tests()
	print("[isl] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- işletmeler

func _business_tests() -> void:
	var b := game.business
	var city := game.city
	var want := [City.CARSI, City.BAHCE, City.SANAYI, City.LIMAN, City.MERKEZ]
	var wrong := []
	for i in b.markers.size():
		if city.district_at(b.markers[i].global_position) != want[i]:
			wrong.append(b.name_of(i))
	_check(b.markers.size() == 5 and wrong.is_empty(), "bes isletme kendi mahallesinde %s" % str(wrong))
	var others: Array[Vector3] = []
	for m in game.garage.markers:
		others.append(m.global_position)
	for m in game.economy.shops:
		others.append(m.global_position)
	for m in game.arsenal.shops:
		others.append(m.global_position)
	others.append(game.exports.marker.global_position)
	var close := 999.0
	for m in b.markers:
		for o in others:
			close = minf(close, m.global_position.distance_to(o))
	_check(close > 30.0, "isletme isaretleri diger sabit isaretlerden uzak (en yakin %.0f m)" % close)

	var mpos := b.markers[0].global_position
	game.economy.money = 1000
	await _on_foot(mpos)
	_check(b.open == 0 and game.hud._shop.visible and game.hud._shop.text.contains("KÖŞE KAHVESİ"), "yayayken isletme paneli aciliyor")
	await _shot("isletme_satilik")
	var gun := game.arsenal.current
	await _press("weapon_1")
	_check(not b.owns(0) and game.economy.money == 1000, "para yetmeyince satin alinmiyor")
	game.economy.money = 5000
	game.wanted.add_heat(1.0, "")
	await _wait(0.1)
	await _press("weapon_1")
	_check(not b.owns(0), "aranirken satin alinmiyor")
	game.wanted.reset()
	await _wait(0.2)
	await _press("weapon_1")
	await _banner_gone("SENİN")
	_check(b.owns(0) and game.economy.money == 2500, "1'e basinca kahve 2.500'e alindi")
	_check(game.arsenal.current == gun, "isletmede 1 tusu silah degistirmedi")
	_check(b.markers[0]._label.text == "KÖŞE KAHVESİ", "isaretin yazisi isletme adina dondu")

	# gelir ve sınır
	b.kasa[0] = 0.0
	await _advance_hours(2.0)
	_check(b.kasa[0] > 95.0 and b.kasa[0] < 112.0, "2 saatte kasaya ~100 birikti (%.1f)" % b.kasa[0])
	await _advance_hours(20.0, 0.5)
	_check(is_equal_approx(b.kasa[0], b.cap(0)), "kasa 12 saatlik gelirde doluyor (%.0f)" % b.kasa[0])
	# toplama: çık, geri gir
	var m0 := game.economy.money
	game.walker.global_position = mpos + Vector3(0, 0.3, 12.0)
	await _wait(0.3)
	game.walker.health = 40.0
	game.walker.global_position = mpos + Vector3.UP * 0.3
	await _wait(0.4)
	_check(game.economy.money == m0 + 600 and b.kasa[0] < 1.0, "isarete girince kasa toplandi (+%d)" % (game.economy.money - m0))
	_check(int(game.stats.get("isletme_kazanc", 0)) == 600, "isletme kazanci istatistige yazildi")
	_check(game.walker.health >= 100.0, "kahve ayricaligi: can doldu")
	await _shot("isletme_sahip")
	# aranırken kasa alınmaz
	b.kasa[0] = 200.0
	game.wanted.add_heat(1.0, "")
	await _wait(0.1)
	_check(b.collect(0) == 0 and b.kasa[0] >= 200.0, "aranirken kasa toplanmiyor")
	game.wanted.reset()
	await _wait(0.1)

	# ayrıcalıklar
	_check(b.rate(Business.CLUB, 23.0) == 600.0 and b.rate(Business.CLUB, 12.0) == 300.0, "gece kulubu gece iki kat gelir")
	var c0 := game.economy.shop_cost()
	b.owned[Business.CARWASH] = true
	_check(c0 == 150 and game.economy.shop_cost() == 75, "oto yikama sahibine boya-tamir yari fiyat (%d -> %d)" % [c0, game.economy.shop_cost()])
	b.owned[Business.CARWASH] = false
	_check(b.hourly_total(12.0) == 50, "saatlik toplam gelir 50")

	# hurdalık: araç hurdaya dönünce para
	b.owned[Business.SCRAPYARD] = true
	await _in_car("sedan", Vector3(City.BLOCK * 6.5, 0.6, City.BLOCK * 7.0 + City.LANE), Vector3.RIGHT)
	var m1 := game.economy.money
	game.player.take_damage(1000.0)
	await _wait(4.5)
	_check(game.economy.money == m1 + Business.SCRAP_PAY and game.in_car(), "hurdalik ayricaligi: hurda parasi odendi (+%d)" % (game.economy.money - m1))
	b.owned[Business.SCRAPYARD] = false

	# kayıt
	b.kasa[0] = 321.0
	var d := game.capture_state()
	game.apply_state({})
	await _wait(0.2)
	_check(b.owned_count() == 0, "yeni oyunda isletme yok")
	game.apply_state(d)
	await _wait(0.2)
	_check(b.owns(0) and absf(b.kasa[0] - 321.0) < 1.0 and b.markers[0]._label.text == "KÖŞE KAHVESİ", "kayittan isletme ve kasasi geri geldi")


# ---------------------------------------------------------------- ihracat

func _export_tests() -> void:
	var x := game.exports
	var city := game.city
	var mpos := x.marker.global_position
	_check(city.district_at(mpos) == City.LIMAN, "ihracat isareti Liman'da")
	var dir := Vector3(0, 0, 1)  # rıhtım yolu +z boyunca, sağ şerit
	x.order = ["sport", "truck", "hatch"]
	x.done = [false, false, false]
	game.economy.money = 0
	await _in_car("sport", Vector3(mpos.x, 0.6, mpos.z) - dir * 25.0, dir)
	await _drive_into(mpos)
	_check(not game.in_car() and is_instance_valid(game.walker), "spor araba teslim edilince inildi")
	_check(x.done[0] and game.economy.money >= 1300 and game.economy.money <= 1500, "spor araba icin odeme (%d)" % game.economy.money)
	_check(int(game.stats.get("ihracat", 0)) == 1, "ihracat istatistige yazildi")
	await _wait(0.4)
	game.walker.global_position = mpos + Vector3.UP * 0.3
	await _wait(0.4)
	_check(x.open and game.hud._shop.visible and game.hud._shop.text.contains("LİMAN İHRACATI") and game.hud._shop.text.contains("Kamyon"), "yayayken ihracat paneli aciliyor")
	await _shot("ihracat_panel")

	# yanlış tür
	await _in_car("sedan", Vector3(mpos.x, 0.6, mpos.z) - dir * 10.0, dir)
	_check(x.deliver() == 0 and game.in_car(), "listede olmayan sedan alinmiyor")
	# polis aracı
	game.apply_state({"aracta": true, "arac_tur": "sedan", "arac_polis": true, "arac_konum": Transform3D(Basis.looking_at(dir, Vector3.UP), Vector3(mpos.x, 0.6, mpos.z) - dir * 10.0),
		"para": game.economy.money, "isletme": game.business.get_state(), "ihracat": x.get_state(), "kaset": game.cassettes.get_state()})
	await _wait(0.4)
	_check(x.deliver() == 0 and game.in_car(), "polis araci alinmiyor")
	# aranırken
	await _in_car("truck", Vector3(mpos.x, 0.6, mpos.z) - dir * 10.0, dir)
	game.wanted.add_heat(1.0, "")
	await _wait(0.1)
	_check(x.deliver() == 0 and game.in_car(), "aranirken teslim alinmiyor")
	game.wanted.reset()
	await _wait(0.1)
	# Soğuk Hava Deposu ayrıcalığı
	var p0 := x.price_for(game.player)
	game.business.owned[Business.COLD_STORE] = true
	var p1 := x.price_for(game.player)
	game.business.owned[Business.COLD_STORE] = false
	_check(p0 == 1800 and p1 == 2160, "soguk hava deposu ihracata %%20 ekliyor (%d -> %d)" % [p0, p1])
	# hasarlı kamyon: daha az öder
	game.player.health = 50.0
	var m0 := game.economy.money
	var got := x.deliver()
	_check(got == 1260 and game.economy.money == m0 + 1260, "yari hasarli kamyon 1.260 odedi (%d)" % got)
	# son araç: prim
	await _in_car("hatch", Vector3(mpos.x, 0.6, mpos.z) - dir * 10.0, dir)
	m0 = game.economy.money
	got = x.deliver()
	_check(got == 500 + ExportJob.BONUS and x.remaining() == 0, "liste tamamlaninca prim geldi (%d)" % got)
	await _banner_gone("İHRACAT TAMAM")
	# kayıt
	var d := game.capture_state()
	x.new_order()
	game.apply_state(d)
	await _wait(0.2)
	_check(x.order == ["sport", "truck", "hatch"] and x.remaining() == 0, "kayittan ihracat listesi geri geldi")
	# gün dönümü
	game.daynight.hours = 5.5
	await get_tree().process_frame
	await _advance_hours(1.0, 0.1)
	_check(x.remaining() == 3 and x.order.size() == 3, "sabah 06:00'da yeni liste (%s)" % str(x.order))
	var uniq := {}
	for t in x.order:
		uniq[t] = true
	_check(uniq.size() == 3, "listedeki turler birbirinden farkli")


# ---------------------------------------------------------------- kasetler

func _cassette_tests() -> void:
	var c := game.cassettes
	var city := game.city
	_check(c.spots.size() == Cassettes.COUNT, "%d kaset yerlestirildi" % c.spots.size())
	var per := [0, 0, 0, 0, 0]
	var min_gap := 999.0
	for i in c.spots.size():
		per[city.district_at(c.spots[i])] += 1
		for j in range(i + 1, c.spots.size()):
			min_gap = minf(min_gap, c.spots[i].distance_to(c.spots[j]))
	_check(per == Cassettes.PER_DISTRICT, "mahallelere dagilim %s" % str(per))
	_check(min_gap >= 80.0, "kasetler birbirinden en az 80 m uzak (%.0f)" % min_gap)
	# hiçbiri bir engelin içinde değil
	var space := game.get_viewport().get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.45
	q.shape = sh
	var blocked := []
	for i in c.spots.size():
		q.transform = Transform3D(Basis.IDENTITY, c.spots[i] + Vector3.UP * 0.9)
		for hit in space.intersect_shape(q, 8):
			if hit.collider is StaticBody3D:
				blocked.append(i)
				break
	_check(blocked.is_empty(), "kasetlerin hicbiri bir engelin icinde degil %s" % str(blocked))
	# aynı tohum aynı yerler
	var c2 := Cassettes.new()
	c2.game = game
	c2.city = city
	add_child(c2)
	c2.set_physics_process(false)
	var same := c2.spots == c.spots
	c2.queue_free()
	_check(same, "kaset yerleri her oyunda ayni")

	# yayayken topla
	c.set_state([])
	game.economy.money = 0
	await _on_foot(c.spots[0] + Vector3(0, 0, 6))
	if shot_mode:
		game.daynight.hours = 21.5
		var cam := Camera3D.new()
		add_child(cam)
		cam.look_at_from_position(c.spots[0] + Vector3(2.2, 1.6, 2.2), c.spots[0] + Vector3.UP * 0.9, Vector3.UP)
		cam.current = true
		await _wait(0.5)
		await _shot("kaset")
		game.camera._cam.current = true
		cam.queue_free()
		game.daynight.hours = 11.0
	game.walker.global_position = c.spots[0] + Vector3.UP * 0.3
	await _wait(0.3)
	_check(c.taken[0] and c.count() == 1 and game.economy.money == Cassettes.REWARD and not c._nodes[0].visible, "yayayken kaset toplandi (+%d)" % game.economy.money)
	# araçla topla
	var p := c.spots[1]
	await _in_car("sedan", Vector3(p.x, 0.6, p.z), Vector3.RIGHT)
	game.player.global_position = Vector3(p.x, p.y + 0.6, p.z)  # kaldırıma çık
	game.player.reset_physics_interpolation()
	await _wait(0.3)
	_check(c.taken[1], "aracla uzerinden gecince kaset toplandi")
	# altıncı: ek ödül
	for i in range(2, 5):
		c.taken[i] = true
	var m0 := game.economy.money
	c.pick(5)
	_check(game.economy.money == m0 + Cassettes.REWARD + Cassettes.STEP_REWARD, "6. kasette ek odul")
	# sonuncu: büyük ödül
	for i in range(6, Cassettes.COUNT - 1):
		c.taken[i] = true
	m0 = game.economy.money
	c.pick(Cassettes.COUNT - 1)
	_check(c.count() == Cassettes.COUNT and game.economy.money == m0 + Cassettes.REWARD + Cassettes.ALL_REWARD, "hepsi toplaninca buyuk odul")
	await _banner_gone("BÜTÜN KASETLER")
	# kayıt
	c.set_state([0, 1])
	var d := game.capture_state()
	game.apply_state({})
	await _wait(0.2)
	_check(c.count() == 0 and c._nodes[0].visible, "yeni oyunda kasetler yerinde")
	game.apply_state(d)
	await _wait(0.2)
	_check(c.count() == 2 and c.taken[0] and c.taken[1] and not c._nodes[1].visible, "kayittan toplanan kasetler geri geldi")
	# mini harita: yakındakiler
	_check(c.near_blips(c.spots[2]).size() >= 1 and c.near_blips(c.spots[0]).size() == 0, "mini haritada yalnizca yakindaki toplanmamis kaset")
	# istatistik metni
	var st: String = game.menu.stats_text()
	_check(st.contains("Kayıp kaset: 2/24") and st.contains("İşletme: 1/5") and st.contains("Bugünün ihracat listesi"), "istatistiklerde isletme, ihracat ve kaset var")


# ---------------------------------------------------------------- tabelalar

func _sign_tests() -> void:
	var b := game.business
	var all: Array[Node3D] = b.signs.duplicate()
	all.append(game.exports.sign)
	var marks: Array[Vector3] = []
	for m in b.markers:
		marks.append(m.global_position)
	marks.append(game.exports.marker.global_position)
	var texts: Array[String] = []
	for i in Business.LIST.size():
		texts.append(b.label_of(i))
	texts.append("LİMAN İHRACAT")
	_check(b.signs.size() == 5 and game.exports.sign != null, "bes isletme ve ihracat noktasinin Blender tabelasi var")
	var ok := true
	var curb := true
	var named := true
	for i in all.size():
		var sg := all[i]
		var p := sg.global_position
		ok = ok and Vector2(p.x - marks[i].x, p.z - marks[i].z).length() < 5.0
		# kaldırımda, kaldırım kenarından 0.6 m içeride (yol ortasından 7.6 m)
		var rx := roundf(p.x / City.BLOCK) * City.BLOCK
		var rz := roundf(p.z / City.BLOCK) * City.BLOCK
		var off := minf(absf(p.x - rx), absf(p.z - rz))
		curb = curb and absf(off - (City.ROAD_W * 0.5 + 0.6)) < 0.05 and is_equal_approx(p.y, City.CURB_H)
		var labels := sg.find_children("*", "Label3D", false, false)
		named = named and labels.size() == 2 and (labels[0] as Label3D).text == texts[i]
		# tabla yola dik: iki yüzü yolun iki yönüne bakar; +Z yola
		var to_road := Vector3(marks[i].x - p.x, 0, marks[i].z - p.z).normalized()
		ok = ok and sg.global_basis.z.dot(to_road) > 0.95
	_check(ok, "tabelalar islerinin yaninda, yola bakiyor")
	_check(curb, "tabelalar kaldirim kenarinda")
	_check(named, "tabelalarda isletmenin adi yaziyor")
	var near := 999.0
	for sg in all:
		for q in game.cassettes.spots:
			near = minf(near, Vector2(sg.global_position.x - q.x, sg.global_position.z - q.z).length())
	_check(near > 1.5, "tabelalar kasetlerin ustunde degil (en yakin %.1f m)" % near)
	# direk çarpışır, tablanın altından yaya geçer
	var space := game.get_viewport().get_world_3d().direct_space_state
	var q := PhysicsPointQueryParameters3D.new()
	q.position = all[0].global_position + Vector3.UP * 1.0
	var pole := not space.intersect_point(q, 1).is_empty()
	q.position = all[0].global_transform * (BuildingKit.SIGN_BOARD + Vector3(0, -1.3, 0))
	var under := space.intersect_point(q, 1).is_empty()
	_check(pole and under, "tabela diregi carpisiyor, tablanin alti bos")
	if shot_mode:
		var cam := Camera3D.new()
		add_child(cam)
		for i in [0, 3, 4, 5]:
			var sg := all[i]
			game.daynight.hours = 21.5 if i == 4 else 11.0
			var side := sg.global_basis.x
			cam.look_at_from_position(sg.global_position + side * 6.0 + sg.global_basis.z * 3.0 + Vector3.UP * 2.6,
				sg.global_transform * (BuildingKit.SIGN_BOARD + Vector3(0, 0.4, 0)), Vector3.UP)
			cam.current = true
			await _wait(0.5)
			await _shot("tabela_%d" % i)
		game.camera._cam.current = true
		cam.queue_free()
		game.daynight.hours = 11.0
