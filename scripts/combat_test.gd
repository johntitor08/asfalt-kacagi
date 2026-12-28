extends Node
## Otomatik çatışma testi.
##  --combat-test : yayayı vur, polis memurlarının inip ateş etmesini bekle, memuru vur,
##                  silahçıdan alışveriş, yakalanınca el koyma, araçtan ateş. Kayda dokunmaz.
##  --combat-shot : yayayken nişan alıp polisle çatışırken ekran görüntüsü alır (combat_shot.png).

var game: Game
var shot_mode := false
var _fails := 0


func _ready() -> void:
	game.economy.money = 6000
	game.arsenal.give_all()
	game.arsenal.current = 0
	if shot_mode:
		_shot()
	else:
		_run()


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


## Yerde yatan ölüye ateş etmek yeni suç değildir: ısı artmaz.
func _corpse(what: String, h: Humanoid) -> void:
	var a := game.arsenal
	var hits := 0
	var up := 0.0
	a.current = 0
	var home := game.walker.global_position
	h.global_position = home + Vector3(0, 60, -3)  # havada: araya başka memur, araç ya da duvar girmesin
	game.walker.global_position = home + Vector3(0, 60, 0)
	for k in 3:  # yeni yerleri fizik dünyasına işlensin
		await get_tree().physics_frame
	game.walker.face_dir(h.global_position - game.walker.global_position, 1.0, 1000.0)
	for k in 3:
		var from := game.walker.muzzle_pos()
		var hit := Combat.ray(game.get_world_3d(), from, from + (_chest(h) - from) * 1.5, [game.walker.get_rid()])
		if hit.get("collider") == h:
			hits += 1
		a.mag[a.current] = 5
		var heat := game.wanted.heat
		a.fire(_chest(h))
		up += game.wanted.heat - heat
	game.walker.global_position = home
	game.walker.velocity = Vector3.ZERO
	var ok := h.is_destroyed and hits > 0 and up < 0.001
	if not ok:
		_fails += 1
	print("[ctest] %s olu %s: %d isabet, isi +%.2f" % ["OK  " if ok else "HATA", what, hits, up])


func _chest(h: Node3D) -> Vector3:
	return h.global_position + Vector3.UP * 1.2


func _nearest_officer() -> PoliceOfficer:
	var best: PoliceOfficer = null
	var bd := INF
	for o in game.wanted.officers:
		if is_instance_valid(o) and not o.is_destroyed and not o.boarded:
			var d := o.global_position.distance_to(game.walker.global_position)
			if d < bd:
				bd = d
				best = o
	return best


## Polis memuru inene kadar bekler (en fazla t sn). Arada test polisini yakına getirir.
func _wait_officers(t: float) -> bool:
	var waited := 0.0
	while waited < t:
		await _wait(0.5)
		waited += 0.5
		if _nearest_officer() != null:
			return true
	return false


func _run() -> void:
	var a := game.arsenal
	await _wait(1.0)
	game._exit_car()
	await _wait(0.5)
	var w := game.walker
	w.health = 1000.0  # testte ölmesin, hasarı ölçelim

	# 1) Sivili vur
	var p := Pedestrian.new()
	p.setup(game.city, Vector2i(5, 5), 0, 1, RandomNumberGenerator.new())
	game.peds._add(p, w.global_position + w.facing() * 7.0)
	await _wait(0.3)
	for k in 4:
		a.fire(_chest(p))
		await _wait(0.3)
	print("[ctest] sivil: can=%d olu=%s yildiz=%d mermi=%d" % [roundi(p.health), p.is_destroyed, game.wanted.stars, a.mag[0]])

	await _corpse("sivil", p)

	# 2) 2 yıldız: polis gelip insin, ateş etsin
	game.wanted.add_heat(4.0 - game.wanted.heat, "")
	var hp_before := w.health
	var found := await _wait_officers(30.0)
	print("[ctest] memur indi=%s yildiz=%d memur_sayisi=%d" % [found, game.wanted.stars, game.wanted.officers.size()])
	for k in 60:  # 6 sn: yakalanmayı engelle, yalnızca hasarı ölç
		game.wanted.busted_progress = 0.0
		await _wait(0.1)
	print("[ctest] memur atesi: oyuncu hasari=%d yakalanma=%.2f durum=%s" % [roundi(hp_before - w.health), game.wanted.busted_progress, game.game_state])

	# 3) Memuru vur (pompalı)
	var o := _nearest_officer()
	if o:
		a.select(2)
		var heat0 := game.wanted.heat
		for k in 4:
			if o.is_destroyed:
				break
			w.global_position = o.global_position - (o.global_position - w.global_position).normalized() * 6.0
			await _wait(0.05)
			a._cd = 0.0
			a.fire(_chest(o))
			await _wait(0.9)
		print("[ctest] memur: olu=%s isi %.1f -> %.1f yildiz=%d pompali_mermi=%d" % [o.is_destroyed, heat0, game.wanted.heat, game.wanted.stars, a.mag[2]])
		if not o.is_destroyed:
			o.take_hit(1000.0, w.global_position)
		await _corpse("memur", o)
	else:
		_fails += 1
		print("[ctest] HATA memur bulunamadi")

	# 4) Silahçı
	game.wanted.clear("")
	await _wait(0.2)
	w.global_position = a.shops[0].global_position + Vector3.UP * 0.3
	w.health = 40.0
	await _wait(0.4)
	var m0 := game.economy.money
	var r0 := a.reserve[1]
	var ok_ammo := a.buy(1)
	var ok_heal := a.buy(3)
	print("[ctest] silahci: acik=%d mermi_alindi=%s (+%d) can=%d odenen=%d" % [a.shop_open, ok_ammo, a.reserve[1] - r0, roundi(w.health), m0 - game.economy.money])

	# 5) Yakalanınca el koyma
	game.wanted.add_heat(1.0, "")
	game._on_busted()
	await _wait(4.0)
	print("[ctest] el koyma: tabanca=%s smg=%s pompali=%s secili=%d durum=%s" % [a.owned[0], a.owned[1], a.owned[2], a.current, game.game_state])

	# 6) Araçtan ateş (tabanca)
	a.current = 0
	a.mag[0] = 12
	var car := game.player
	a.fire(car.global_position - car.global_transform.basis.z * 20.0 + Vector3.UP)
	print("[ctest] arac_ici_ates: aracta=%s mermi=%d" % [game.in_car(), a.mag[0]])
	get_tree().quit(1 if _fails > 0 else 0)


func _shot() -> void:
	var a := game.arsenal
	a.current = 1
	await _wait(0.8)
	game._exit_car()
	await _wait(0.3)
	game.walker.health = 1000.0
	game.wanted.add_heat(4.0, "")
	a.force_aim = true
	var found := await _wait_officers(30.0)
	print("[cshot] memur=%s" % found)
	var o0 := _nearest_officer()
	if o0 and is_instance_valid(o0.car):
		var away := game.walker.global_position - o0.car.global_position
		away.y = 0.0
		game.walker.global_position += away.normalized() * 12.0
	await _wait(2.0)
	for k in 30:
		var o := _nearest_officer()
		if o:
			var flat := o.global_position - game.walker.global_position
			game.camera.yaw = atan2(-flat.x, -flat.z) + 0.12
			if k % 3 == 0 and k < 20:
				a._cd = 0.0
				a.fire(_chest(o) + Vector3(randf_range(-1, 1), 0.3, randf_range(-1, 1)))
		await _wait(0.1)
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://combat_shot.png"))
	print("[cshot] ekran goruntusu kaydedildi")
	get_tree().quit(1 if _fails > 0 else 0)
