extends Node
## --davet-test: eve çağırma. Selamdan sonra sokaktaki kişiyi çağırma, kabul ve ret, eve gelmesi, sohbet, rehber,
## kayıt, gece ve kaçırılan ziyaret, arabadaki yolcuyu kapıda indirip içeri alma.
## --davet-shot: ayrıca ekran görüntüleri.

var game: Game
var shot_mode := false
var _fails := 0
var life: Life
var home: Home


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[davet] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _until(cond: Callable, t: float) -> bool:
	for i in int(t * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _shot(name: String) -> void:
	if not shot_mode:
		return
	for k in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://davet_shot_%s.png" % name))


func _press() -> void:
	await get_tree().process_frame
	Input.action_press("talk")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("talk")


## Geliyor ya da gelmiyor olan yaya.
func _ped(p: Vector3, yes: bool, kind := "") -> Pedestrian:
	var h: Pedestrian = game.peds._make(Vector2i.ZERO, 0, 1)
	while absi(h.look_seed / 19) % 100 not in (range(0, 50) if yes else range(60, 100)) or (kind != "" and (Buddy.kind_of(h.look_seed) != kind or absi(h.look_seed / 13) % 100 < 20)):
		h.look_seed += 1
	game.peds._add(h, p)
	h._resnap()
	h.pause_t = 0.0
	return h


## Kapının önündeki kaldırımda, verilen kadar ötede bir yer.
func _spot(d: float) -> Vector3:
	var xf := game.city.curb_sign_xf(Home.SPOT[0], Home.SPOT[1], City.BLOCK * 0.5)
	return home.marker.global_position + xf.basis.x * d


## Selam verip hemen ardından eve çağırır.
func _ask(p: Pedestrian) -> String:
	var w := game.walker
	w.global_position = p.global_position + p.facing() * 1.3
	w.velocity = Vector3.ZERO
	game.camera.yaw = atan2(p.facing().x, p.facing().z)
	await _until(func() -> bool: return game.street.act == "selam", 1.0)
	await _press()
	await _wait(0.9)
	return game.street.prompt


func _enter() -> void:
	home.enter_now()
	home.speed_i = 3


func _run() -> void:
	life = game.life
	home = game.home
	game.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.traffic.cars.clear()
	game.peds.set_physics_process(false)
	for p in game.peds.peds:
		if is_instance_valid(p):
			p.queue_free()
	game.peds.peds.clear()
	game.wanted.process_mode = Node.PROCESS_MODE_DISABLED
	game.daynight.hours = 13.0
	await _wait(0.8)
	if game.in_car():
		game._exit_car(true)
	game.street._hint_cd = 9999.0
	var at := _spot(9.0)
	game.walker.global_position = at
	await _wait(0.6)
	# reddeden
	var no := _ped(at + Vector3(0, 0, 0.1), false)
	var pr: String = await _ask(no)
	_check(pr == "E: Eve çağır", "selamdan sonra ipucu: %s" % pr)
	await _press()
	_check(life.expected.is_empty() and no.has_meta("eve_soruldu") and StreetKit.said(no) in Home.NO_HOME, "kimi gelmiyor: %s" % StreetKit.said(no))
	await _wait(0.6)
	_check(not game.street.prompt.contains("çağır"), "ayni kisiye bir daha sorulmuyor")
	no.queue_free()
	game.peds.peds.clear()
	await _wait(0.5)
	# gelen
	var p := _ped(at, true)
	pr = await _ask(p)
	await _shot("sokak")
	await _press()
	var id := "m%d" % p.look_seed
	var nm: String = life.npc(id).ad
	_check(life.expected.size() == 1 and life.met.has(id) and StreetKit.said(p) in Home.YES_HOME, "%s cagrildi: %s" % [nm, StreetKit.said(p)])
	await _wait(0.5)
	await _shot("kabul")
	var model := p._visual.kenney_id
	_check(ModelSet.is_female(model) == (nm in LifeData.MET_F), "adi gorunusune uyuyor (%s, %s)" % [nm, model])
	p.queue_free()
	game.peds.peds.clear()
	# polis varken çağrılmaz
	game.wanted.stars = 2
	_check(home.invite_block() != "", "aranirken: %s" % home.invite_block())
	game.wanted.stars = 0
	# kayıt
	var st: Dictionary = life.get_state().duplicate(true)
	life.set_state(st)
	_check(life.met.has(id) and life.expected.size() == 1 and life.friend(id) >= 11.0, "kayitta duruyor")
	life.set_state({"basladi": true})
	_check(life.met.is_empty() and life.expected.is_empty() and life.people().size() == 5, "eski kayit sorunsuz")
	life.set_state(st)
	# evde
	_enter()
	_check(await _until(func() -> bool: return home.guest(id) != null and home.guest(id).queue.is_empty(), 25.0), "%s eve geldi" % nm)
	var g := home.guest(id)
	_check(g != null and g.model.kenney_id == model and g.title() == nm, "sokaktaki gorunusuyle, adiyla")
	_check(home.social("sohbet", g), "sohbet edilebiliyor")
	var f := life.friend(id)
	_check(await _until(func() -> bool: return life.friend(id) != f and home.me.queue.is_empty(), 25.0), "dostluk %d -> %d" % [f, life.friend(id)])
	_check(life.social_block("flort", id) == "gizli", "sokaktan tanidik yalniz dost")
	home.speed_i = 1
	home.ui.npc_menu(g, Vector2(760, 330))
	await _shot("evde")
	home.ui.close_popup()
	home.ui.toggle_panel("iliski")
	await _shot("panel")
	home.ui.toggle_panel("iliski")
	home.leave_now()
	await _wait(0.3)
	# gece gelmez, çağırıp eve gitmeyince uğrayıp döner
	life.expect(id)
	game.daynight.hours = 23.0
	_enter()
	await _wait(2.0)
	_check(home.folk.is_empty() and home.coming.is_empty() and life.expected.size() == 1, "gece gelmiyor")
	home.leave_now()
	f = life.friend(id)
	life.pass_time(Life.WAIT + 1.0, 23.9)
	_check(life.expected.is_empty() and life.friend(id) < f, "eve gitmeyince ugrayip dondu")
	# telefonla yeniden
	game.daynight.hours = 13.0
	_enter()
	home._call_npc(id)
	_check(home.coming.size() == 1, "rehberden aranabiliyor")
	home.leave_now()
	_check(life.expected.size() == 1, "kapiyi calmadan cikinca sonra yine gelir")
	life.expected.clear()
	# rehber sınırı
	for k in 9:
		life.meet(5000 + k * 7)
	_check(life.met.size() == Life.MAX_MET and life.rel.size() == 5 + Life.MAX_MET and life.met.has("m%d" % (5000 + 8 * 7)), "rehber %d kisi" % life.met.size())
	await _wait(0.3)
	await _car()
	print("[davet] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _car() -> void:
	if is_instance_valid(game.walker):
		game.walker.queue_free()
		game.walker = null
	var a: Vector2i = Home.SPOT[0]
	var b: Vector2i = Home.SPOT[1]
	var lane := game.city.lane_point(a, b, 35.0)
	if lane.distance_to(home.marker.global_position) > game.city.lane_point(b, a, 35.0).distance_to(home.marker.global_position):
		lane = game.city.lane_point(b, a, 35.0)
	game._spawn_player_car(Transform3D(Basis.looking_at(Vector3.RIGHT, Vector3.UP), lane + Vector3.UP * 0.9))
	var car := game.player
	await _wait(1.0)
	var to := (home.marker.global_position - car.global_position) * Vector3(1, 0, 1)
	var p := _ped(car.global_position + to.normalized() * 4.0 - Vector3.UP * 0.6, true, "sakin")
	p.pause_t = 60.0
	_check(game.buddy.invite(p) and await _until(func() -> bool: return game.buddy.state == "icinde", 10.0), "yolcu bindi")
	var id := "m%d" % game.buddy._look
	game.buddy.target_pos = car.global_position + Vector3(300, 0, 0)
	await _wait(1.2)
	_check(game.buddy.prompt.contains("eve çağır") and game.hud.prompt.contains("eve çağır"), "evin onunde ipucu: %s" % game.buddy.prompt)
	await _press()
	_check(game.buddy.state == "" and life.expected.size() == 1 and not is_instance_valid(car.rider), "yolcu indi")
	_check(await _until(func() -> bool: return home._walkers[0][0].posted, 15.0), "kapida bekliyor")
	game._exit_car(true)
	game.walker.global_position = home.marker.global_position + Vector3.UP * 0.1
	await _wait(1.0)
	var q: Pedestrian = home._walkers[0][0]
	var to_me := (game.walker.global_position - q.global_position) * Vector3(1, 0, 1)
	_check(q.facing().dot(to_me.normalized()) > 0.9 and to_me.length() < 2.6, "oyuncuya bakiyor (%.1f m)" % to_me.length())
	_check(game.hud.prompt.contains("Evine gir"), "misafir ipucunu kapatmiyor: %s" % game.hud.prompt)
	await _shot("kapi")
	_enter()
	await get_tree().physics_frame
	_check(home.guest(id) != null and life.expected.is_empty() and home._walkers.is_empty(), "birlikte girdiler")
	await _until(func() -> bool: return home.guest(id).queue.is_empty(), 8.0)
	home.speed_i = 1
	await _shot("birlikte")
	home.leave_now()
	await _wait(0.2)
	_check(game.game_state == "play" and game.hud.visible, "cikildi")
	# kapıda beklerken yere serilirse gelmez; oyuncu uzaklaşırsa ortada kalmaz
	home.bring(car, 4242)
	q = home._walkers[0][0]
	await _until(func() -> bool: return q.posted, 15.0)
	q.knock_down(car, Vector3(2, 1, 0))
	await _wait(0.2)
	_check(home._walkers.is_empty() and life.expected.is_empty() and q in game.peds.peds, "yere serilen misafir vazgecti")
	home.bring(car, 4243)
	q = home._walkers[0][0]
	await _until(func() -> bool: return q.posted, 15.0)
	game.walker.global_position += Vector3(90, 0, 0)
	await _wait(0.3)
	_check(home._walkers.is_empty() and life.expected.size() == 1 and not is_instance_valid(q), "uzaklasinca iceride bekliyor")
