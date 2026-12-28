extends Node
## --futbol-test: Halı Saha. Yer (giriş açık, çevre kapalı, parmak izi aynı), top fiziği, pano ve kilitler,
## maçın kurulması, şut, pas, pas isteme, çalım, kayarak müdahale, gol, devre, altın gol, kazanma, kaybetme,
## çekilme, kupa, kayıt, serbest top. --futbol-test --denge: on yapay zekâ oyuncusuyla aynı sahada yan yana
## birçok maç oynanır (gol sayısı ve becerinin etkisi). --futbol-shot: görüntüler.

var game: Game
var shot_mode := false
var _fails := 0
var _cam: Camera3D
var f: Football


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[futbol-test] %s %s" % ["OK  " if ok else "HATA", what])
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


func _tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
	await get_tree().physics_frame


func _cam_at(from: Vector3, at: Vector3, fov := 50.0) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		game.add_child(_cam)
	_cam.fov = fov
	_cam.look_at_from_position(from, at)
	_cam.make_current()


func _save(name_: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://futbol_shot_%s.png" % name_))
	print("[futbol-test] goruntu %s" % name_)


func _run() -> void:
	f = game.football
	await _wait(1.0)
	if shot_mode:
		await _shots()
		get_tree().quit(1 if _fails > 0 else 0)
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--denge"):  # --denge0..3: yalnız o iki eşleşme (yan yana koşturmak için)
			await _balance(int(a.trim_prefix("--denge")) if a != "--denge" else -1)
			_done()
			return
	if OS.get_cmdline_user_args().has("--hiz"):
		await _speed()
		_done()
		return
	if OS.get_cmdline_user_args().has("--sure"):
		await _cost()
		_done()
		return
	if OS.get_cmdline_user_args().has("--sut"):
		await _shot_table()
		_done()
		return
	await _place()
	await _physics()
	await _panel()
	await _controls()
	await _flow()
	await _saves()
	_done()


func _done() -> void:
	print("[futbol-test] SONUC: %s" % ("TAMAM" if _fails == 0 else "%d HATA" % _fails))
	get_tree().quit(1 if _fails else 0)


func _walk_to(p: Vector3) -> void:
	if game.in_car():
		game._exit_car()
		await _until(func() -> bool: return is_instance_valid(game.walker) and game.player == null and not game.walker.in_car_anim(), 4.0)
	game.walker.global_position = p
	game.walker.velocity = Vector3.ZERO
	game.walker.reset_physics_interpolation()
	await _wait(0.3)


# ---------------------------------------------------------------- yer ve top

func _ray(a: Vector3, b: Vector3, mask := 3) -> Dictionary:
	return game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, mask))


func _place() -> void:
	var c := FootballSite.CENTER
	var up := Vector3.UP * 0.8
	_check(game.city.fingerprint() == 0x88cdc321, "sehrin parmak izi ayni: %08x" % game.city.fingerprint())
	_check(_ray(Vector3(FootballSite.X, 0.8, 16.0 * City.BLOCK), c + up).is_empty(), "yoldan sahaya yol acik (sinir ve kafes kapisi)")
	for s: float in [-1.0, 1.0]:
		_check(not _ray(Vector3(FootballSite.X + s * 9.0, 0.8, 16.0 * City.BLOCK), Vector3(FootballSite.X + s * 9.0, 0.8, 16.0 * City.BLOCK + 11.0)).is_empty(), "sinir duvari yanda duruyor (%d)" % int(s))
		_check(not _ray(c + Vector3(0, 0.8, -18.0), c + Vector3(s * 40.0, 0.8, -18.0)).is_empty(), "avlunun yani kapali (%d)" % int(s))
	var holes := 0
	for k in 90:
		var a := TAU * k / 90.0
		if absf(angle_difference(a, -PI * 0.5)) > 0.2 and _ray(c + up, c + up + Vector3(cos(a), 0, sin(a)) * 32.0).is_empty():
			holes += 1
	_check(holes == 0, "kafes cepecevre kapali (%d delik)" % holes)
	_check(HaulYard.at(c) < 0 and not ArenaSite.inside(c) and absf(c.x - HaulYard.LIST[0].p.x) > HaulYard.HW + FootballSite.YARD, "tir gari ve arenayla cakismiyor")
	_check(game.city.football.crowd_count() > 80, "tribunde %d seyirci" % game.city.football.crowd_count())
	await _walk_to(FootballSite.MARKER + Vector3(0, 0.1, 4.0))


func _physics() -> void:
	var b := f.ball
	var c := FootballSite.CENTER
	await _until(func() -> bool: return b.is_physics_processing(), 2.0)
	b.place(c + Vector3(-15, 3.0, 5.0))
	var top := 0.0
	await _until(func() -> bool: return b.global_position.y < 0.2, 2.0)
	for i in 45:
		await get_tree().physics_frame
		top = maxf(top, b.global_position.y)
	_check(top > 0.7 and top < 1.9, "3 m'den dusen top %.2f m sekti" % top)
	b.place(c + Vector3(-15, FootballBall.R, 5.0))
	b.kick(Vector3(10, 0, 0))
	await _wait(1.0)
	var guess := 0.0
	var x1 := b.global_position.x
	b.place(c + Vector3(-15, FootballBall.R, 5.0))
	b.kick(Vector3(10, 0, 0))
	await get_tree().physics_frame
	guess = b.ahead(1.0).x
	_check(absf(x1 - guess) < 1.4, "yuvarlanma tahmini tutuyor (%.1f / %.1f m)" % [x1 - c.x + 15.0, guess - c.x + 15.0])
	await _until(func() -> bool: return b.velocity.length() < 0.05, 12.0)
	_check(b.velocity.length() < 0.05 and b.global_position.y < 0.2, "top durdu")
	b.place(c + Vector3(10, 1.0, 4.0))
	var far := 0.0
	for k in 14:  # sert vuruşlar kafesten çıkamaz
		b.kick(Vector3(26, 4, 0).rotated(Vector3.UP, k * 0.71))
		for i in 50:
			await get_tree().physics_frame
			var p := b.global_position - c
			far = maxf(far, maxf(absf(p.x) - FootballSite.CX, absf(p.z) - FootballSite.CZ))
	_check(far < 0.1, "14 sert vurusta top kafeste kaldi (en cok %.2f m)" % far)
	# serbest gol, yürüyerek itme, yumruk tuşuyla vuruş
	f._free_goal = 0.0
	b.place(c + Vector3(15, FootballBall.R, 0.3))
	b.kick(Vector3(15, 1.5, 0))
	await _wait(0.9)
	_check(int(game.stats.get("serbest_gol", 0)) == 1 and b.netted and absf(b.global_position.x - c.x) < FootballSite.HL + FootballSite.GOAL_D, "serbest top aglarda kaldi (x %.2f)" % (b.global_position.x - c.x))
	await _until(func() -> bool: return b.global_position.distance_to(FootballBall.HOME) < 0.3, 4.0)
	_check(b.global_position.distance_to(FootballBall.HOME) < 0.3, "golden sonra top orta noktada")
	await _walk_to(c + Vector3(-2.0, 0.1, 0))
	game.camera.yaw = -PI * 0.5
	Input.action_press("sprint")
	game.walker.auto_input = Vector2(0, -1)
	await _wait(0.8)
	game.walker.auto_input = Vector2.ZERO
	Input.action_release("sprint")
	_check(b.global_position.x > c.x + 2.0, "ustune kosunca top gitti (%.1f m)" % (b.global_position.x - c.x))
	b.place(c + Vector3(0, FootballBall.R, 5.0))
	await _walk_to(c + Vector3(-0.8, 0.1, 5.0))
	f._free_cd = 0.0
	game.arsenal.current = -1
	print("[futbol-test] vurus oncesi: top %.2f m, yukseklik farki %.2f, golden %.1f" % [FootballMatch.flat_d(game.walker.global_position, b.global_position), b.global_position.y - game.walker.global_position.y, f._free_goal])
	var ok := game.brawl.punch()
	await _wait(0.4)
	_check(ok and b.velocity.length() > 8.0, "yumruk tusu topa vurdu (%.1f m/sn)" % b.velocity.length())


# ---------------------------------------------------------------- pano ve kumanda

func _panel() -> void:
	await _walk_to(FootballSite.MARKER + Vector3(0.5, 0.1, 0))
	await _wait(0.2)
	_check(f.prompt != "" and not f.open, "isarette ipucu: %s" % f.prompt)
	await _tap("talk")
	_check(f.open and f.pick == 0 and f.panel_text().contains("kilitli"), "pano acildi")
	f.choose(3)
	_check(f.pick == 0, "yenilmeyen rakipten sonrasi kilitli")
	game.wanted.add_heat(1.0, "")
	_check(f.block() != "", "aranirken mac yok: %s" % f.block())
	game.wanted.clear("")
	await _tap("talk")
	_check(await _until(func() -> bool: return f.active, 2.0), "mac kuruldu")
	await _wait(0.5)
	var m := f.match_
	_check(m.men.size() == 10 and m.mates(0).size() == 4 and m.mates(1).size() == 4 and m.user.node == game.walker, "5'e 5: %d oyuncu" % m.men.size())
	_check(OnFoot.uniform == "futbol" and game.walker._visual.kenney_id.ends_with("-forma"), "oyuncu formali: %s" % game.walker._visual.kenney_id)
	_check(game.saves.block_reason() != "" and game.hud._objective.text != "", "mac surerken kayit yok: %s" % game.saves.block_reason())
	_check(not game.brawl.can_fight() and not game.arsenal.can_fire_here(), "macta yumruk ve silah yok")
	_check(await _until(func() -> bool: return f.state == "oyun", 9.0), "tanitimdan sonra baslama vurusu")


## Sahayı boşaltıp yalnız gerekenleri bırakır (ötekiler uzakta donar).
func _clear_pitch() -> void:
	var k := 0
	for m in f.match_.men:
		if not m.user:
			m.stun = 1000.0
			f.match_.put(m, FootballSite.CENTER + Vector3(-18.0 + k * 0.9, 0, -11.5), FootballSite.CENTER)
			k += 1
	f.match_.owner_ = null
	f.match_.receiver = null
	f.match_.last = null


func _me(u: float, v: float, with_ball := true) -> void:
	var m := f.match_
	m.user.lock = 0.0
	m.user.stun = 0.0
	m.user.cd = 0.0
	m.user.slide = 0.0
	m.put(m.user, m.at(0, u, v), m.at(0, u + 2.0, v))
	game.camera.yaw = -m.dir(0) * PI * 0.5
	m.ball.place(m.at(0, u + 0.5, v) + Vector3.UP * FootballBall.R)
	if with_ball:
		m.take(m.user)
	else:
		m.owner_ = null


func _shot(hold: float, yaw_off := 0.0) -> void:
	game.camera.yaw += yaw_off
	f.force["fire"] = true
	await _wait(hold)
	f.force["fire"] = false
	await get_tree().physics_frame
	await get_tree().physics_frame


func _controls() -> void:
	var m := f.match_
	f.force = {"fire": false, "pass": false, "move": false}
	_clear_pitch()
	_me(4.0, 0.0)
	game.walker.auto_input = Vector2(0, -1)
	await _wait(1.2)
	game.walker.auto_input = Vector2.ZERO
	var d := FootballMatch.flat_d(m.user.pos(), f.ball.global_position)
	_check(m.owner_ == m.user and d < 1.0 and m.uv(0, m.user.pos()).x > 7.0, "top suruluyor (%.2f m onunde)" % d)
	# şut: orta güç gol, tam güç üstten
	_me(9.0, 1.0)
	await _shot(0.4)
	_check(m.owner_ == null and f.ball.velocity.length() > 14.0, "sut cekildi (%.1f m/sn)" % f.ball.velocity.length())
	_check(await _until(func() -> bool: return m.score[0] == 1, 2.0), "bos kaleye gol")
	_check(f.state == "gol" and int(game.stats.get("gol", 0)) == 1 and m.user.goals == 1, "gol oyuncuya yazildi")
	_check(await _until(func() -> bool: return f.state == "oyun", 8.0), "golden sonra yeniden basladi")
	_check(m.last.team == 1, "baslama vurusu gol yiyenin")
	_clear_pitch()
	_me(9.0, 0.0)
	await _shot(0.95)
	await _wait(1.0)
	_check(m.score[0] == 1, "asiri guclu sut ustten gitti")
	var in_ := 0
	for k in 6:  # nişan nereye, top oraya
		_me(8.0, 0.0)
		m.score[0] = 0
		m.live = true
		f.state = "oyun"
		var off := (k - 2.5) * 0.045
		await _shot(0.3, off)
		if await _until(func() -> bool: return m.score[0] == 1, 1.6):
			in_ += 1
	_check(in_ == 6, "koseden koseye 6 sutun %d'i gol" % in_)
	_check(await _until(func() -> bool: return f.state == "oyun", 8.0), "oyun surdu")
	# pas ve asist hedefi
	_clear_pitch()
	var mate := m.mates(0)[1]
	mate.stun = 0.0
	m.put(mate, m.at(0, 6.0, -5.0), m.at(0, 0, 0))
	_me(-2.0, 0.0)
	var to := mate.pos() - m.user.pos()
	game.camera.yaw = atan2(-to.x, -to.z)
	_check(m.pass_target(f.aim_dir()) == mate, "bakilan arkadas hedef")
	f.force["pass"] = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	f.force["pass"] = false
	_check(m.receiver == mate, "pas verildi")
	_check(await _until(func() -> bool: return m.owner_ == mate, 3.0), "arkadas pasi aldi")
	_me(8.0, 4.0, false)
	m.owner_ = null
	m.put(mate, m.at(0, -4.0, 0.0), m.at(0, 4.0, 0))
	m.ball.place(m.at(0, -3.5, 0.0) + Vector3.UP * FootballBall.R)
	m.take(mate)
	f.force["pass"] = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	f.force["pass"] = false
	_check(m.call_t > 0.0, "pas istendi")
	_check(await _until(func() -> bool: return m.receiver == m.user, 2.0), "arkadas pasi verdi")
	_check(await _until(func() -> bool: return m.owner_ == m.user, 3.0), "top geldi (en son %.1f m uzakta)" % FootballMatch.flat_d(m.user.pos(), m.ball.global_position))
	# çalım ve kayarak müdahale
	_clear_pitch()
	var foe := m.mates(1)[0]
	foe.stun = 0.0
	_me(0.0, 0.0)
	m.put(foe, m.at(0, 1.9, 0.2), m.at(0, 0, 0))
	m.rng.seed = 3
	f.force["move"] = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	f.force["move"] = false
	_check(foe.stun > 0.3 and m.user.dash > 0.0, "calim rakibi dondurdu")
	await _wait(0.4)
	_check(m.owner_ == m.user, "calimdan sonra top ayakta")
	foe.stun = 0.0
	_me(0.0, 0.0, false)
	m.put(foe, m.at(0, 3.0, 0.0), m.at(0, 0, 0))
	m.ball.place(m.at(0, 2.5, 0.0) + Vector3.UP * FootballBall.R)
	m.take(foe)
	foe.think = 9.0
	f.force["move"] = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	f.force["move"] = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(game.walker._visual.acting() == "kay" and not game.walker.controls_enabled, "kaydi")
	_check(await _until(func() -> bool: return m.owner_ != foe, 0.8) and foe.stun > 0.0, "kayarak topu kapti")
	await _wait(0.9)
	_check(game.walker.controls_enabled, "kaymadan sonra ayakta")
	# kaleci: yavaş top elinde kalır, köşeye giden sert top uçurur
	_clear_pitch()
	var gk := m.keeper(1)
	gk.stun = 0.0
	m.put(gk, m.at(0, 19.0, 0.0), m.at(0, 0, 0))
	_me(6.0, 0.0)
	await _shot(0.05)
	_check(await _until(func() -> bool: return m.owner_ == gk and f.ball.held, 2.5), "kaleci yavas topu tuttu")
	var before: Array = m.score.duplicate()
	var saves := 0
	m.skill[1] = 0.9
	for k in 10:
		m.live = true
		f.state = "oyun"
		gk.stun = 0.0
		gk.dive = 0.0
		gk.lock = 0.0
		m.drop()
		m.put(gk, m.at(0, 18.8, 0.0), m.at(0, 0, 0))
		_me(7.0, 0.0)
		m.score = [0, 0]
		await _shot(0.55, 0.155 if k % 2 == 0 else -0.155)
		await _wait(1.3)
		if m.score[0] == 0:
			saves += 1
	m.score = before
	_check(saves >= 1 and saves <= 9, "usta kaleci 10 kose sutunun %d'ini cikardi" % saves)
	_check(await _until(func() -> bool: return f.state == "oyun", 8.0), "oyun surdu")


# ---------------------------------------------------------------- devre, bitiş, kupa

func _flow() -> void:
	var m := f.match_
	m.score = [1, 1]
	m.drop()
	f.clock = Football.HALF + 6.0
	_check(await _until(func() -> bool: return f.state == "devre" and f.half == 2, 1.0), "ilk devre bitti")
	_check(await _until(func() -> bool: return f.state == "oyun", 8.0) and m.side < 0.0, "ikinci devrede kaleler degisti")
	f.clock = Football.HALF + 6.0
	_check(await _until(func() -> bool: return f.golden, 1.0), "berabere: altin gol")
	await _until(func() -> bool: return f.state == "oyun", 8.0)
	_clear_pitch()
	var cash := game.economy.money
	_me(12.0, 0.0)
	await _shot(0.3)
	_check(await _until(func() -> bool: return f.state == "son", 8.0) and f.last_end == "kazandi", "altin golle kazandi")
	_check(f.level == 1 and game.economy.money >= cash + int(Football.TEAMS[0][6]) + Football.GOAL_PAY, "odul +%d, sonraki rakip acildi" % (game.economy.money - cash))
	_check(await _until(func() -> bool: return not f.active, 9.0), "sahadan cikildi")
	_check(game.camera._cam.far > 1000.0, "kameranin gorusu geri geldi")
	_check(OnFoot.uniform == "" and game.walker.controls_enabled and not game.camera.focus_on and game.walker.global_position.distance_to(FootballSite.MARKER) < 2.0, "oyuncu kendi kiyafetiyle disarida")
	_check(f.find_children("*", "FootballPlayer", true, false).filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).is_empty(), "oyuncular silindi")
	await _wait(0.5)
	# kaybetme ve tekrar ödülü
	_check(f.prize(0) == int(Football.TEAMS[0][6]) / 3, "yenilen rakibin odulu ucte bir")
	f.enter_now(1)
	await _until(func() -> bool: return f.state == "oyun", 9.0)
	cash = game.economy.money
	f.match_.score = [0, 2]
	f.half = 2
	f.match_.drop()
	f.clock = Football.HALF + 6.0
	_check(await _until(func() -> bool: return f.last_end == "kaybetti", 2.0) and f.level == 1 and game.economy.money == cash, "kaybedince kupa ilerlemez")
	await _until(func() -> bool: return not f.active, 9.0)
	await _wait(0.4)
	# çekilme
	f.enter_now(1)
	await _until(func() -> bool: return f.state == "oyun", 9.0)
	await _tap("cancel_mission")
	_check(await _until(func() -> bool: return not f.active, 3.0) and f.last_end == "cekildi", "Backspace: cekildi")
	await _wait(0.4)
	# final ve kupa
	f.level = 5
	f.enter_now(5)
	await _until(func() -> bool: return f.state == "oyun", 9.0)
	f.match_.score = [3, 0]
	f.half = 2
	f.match_.drop()
	f.clock = Football.HALF + 6.0
	_check(await _until(func() -> bool: return f.last_end == "kazandi", 2.0) and f.level == 6 and is_instance_valid(f._lift) and game.city.football._cup.visible, "final kazanildi, kupa kaldirildi")
	_check(game.achievements.value("@kupa") >= 6.0, "kupa basarimi")
	await _until(func() -> bool: return not f.active, 10.0)


func _saves() -> void:
	var d := game.capture_state()
	_check(int(d.futbol.seviye) == 6, "kayitta seviye")
	f.set_state({})
	_check(f.level == 0 and not game.city.football._cup.visible, "eski kayitta sifir")
	f.set_state(d.futbol)
	_check(f.level == 6, "kayittan yuklendi")
	f.enter_now(2)
	await _wait(1.0)
	f.reset()
	await _wait(0.2)
	_check(not f.active and OnFoot.uniform == "" and not game.city.football.on and game.walker.controls_enabled, "mac ortasinda yukleme iz birakmaz")
	_check(Sfx.inst.lib.has("whistle"), "duduk sesi var")


# ---------------------------------------------------------------- denge

## On yapay zekâ oyuncusuyla maçlar: aynı sahada yan yana (birbirlerini görmezler).
func _balance(part: int) -> void:
	f.ball.visible = false
	f.set_physics_process(false)
	game.city.football.set_match(true)
	var rows := [[0.5, 0.08], [0.5, 0.24], [0.5, 0.4], [0.55, 0.56], [0.6, 0.73], [0.6, 0.9], [0.5, 0.5], [0.9, 0.1]]
	if part >= 0:
		rows = rows.slice(part * 2, part * 2 + 2)
	var all: Array[FootballMatch] = []
	for r: Array in rows:
		for g in 2:
			var m := FootballMatch.new()
			m.site = game.city.football
			m.rng.seed = all.size() * 77 + 5
			m.skill = r.duplicate()
			m.ball = FootballBall.new()
			game.add_child(m)
			game.add_child(m.ball)
			for t in 2:
				m.add_man(f._player(t, 0, Football.HOME_KIT, 1, true), t, -1, "K", 1)
				for k in 4:
					m.add_man(f._player(t, k + 1, Football.HOME_KIT, k + 2, false), t, k, str(k), k + 2)
			m.set_meta("own", [0.0, 0.0])
			m.set_meta("dur", 0.0)
			all.append(m)
			m.scored.connect(func(team: int, _b: FootballMatch.Man) -> void:
				m.line_up.call_deferred(1 - team)
				m.set_deferred("live", true))
			m.line_up(g)
			m.live = true
	var secs := 100
	for s in secs * 60:
		await get_tree().physics_frame
		if s == secs * 30:
			for m in all:
				m.side = -1.0
				m.line_up(1)
		if s % 6 == 0:
			for m in all:
				if m.owner_:
					m.get_meta("own")[m.owner_.team] += 0.1
	var goals := 0
	var i := 0
	for r: Array in rows:
		var a := all[i]
		var b := all[i + 1]
		i += 2
		goals += a.score[0] + a.score[1] + b.score[0] + b.score[1]
		print("[denge] %.2f - %.2f:  %d-%d  %d-%d   sut %s %s  kurtaris %s %s  pas %s %s  kapma %s  top %s" % [r[0], r[1], a.score[0], a.score[1], b.score[0], b.score[1],
			a.stats.sut, b.stats.sut, a.stats.kurtaris, b.stats.kurtaris, a.stats.pas, b.stats.pas, a.stats.kapma, a.get_meta("own").map(func(x: float) -> int: return roundi(x))])
	var avg := goals / float(all.size())
	_check(avg > 1.0 and avg < 11.0, "mac basina %.1f gol" % avg)
	if part >= 0:
		return
	var weak: int = all[14].score[0] + all[15].score[0]
	_check(weak > all[14].score[1] + all[15].score[1], "usta takim acemiyi yener (%d - %d)" % [weak, all[14].score[1] + all[15].score[1]])


## Maç görüntüsünün parça parça kare süresi (web'de çalıştırılır).
func _speed() -> void:
	game.daynight.hours = 21.5
	await _walk_to(FootballSite.MARKER + Vector3(0, 0.1, 1.0))
	await _frame_ms("mactan once, yaya")
	f.enter_now(3)
	await _until(func() -> bool: return f.state == "oyun", 12.0)
	var site := game.city.football
	await _frame_ms("mac")
	f.match_.live = false
	await _frame_ms("oyuncular duruyor")
	f.ui.set_process(false)
	f.ui.visible = false
	await _frame_ms("+ gosterge kapali")
	for l in site._lights:
		l.visible = false
	site.set_process(false)
	await _frame_ms("+ isiklar kapali")
	for m in f.match_.men:
		m.node.visible = false
	await _frame_ms("+ oyuncular gizli")
	site._crowd.visible = false
	await _frame_ms("+ seyirci gizli")
	for n in site.get_children():
		if n is Label3D:
			(n as Label3D).visible = false
	await _frame_ms("+ yazilar gizli")
	site.visible = false
	await _frame_ms("+ saha gizli")


func _frame_ms(what: String) -> void:
	await _wait(0.6)
	var t := Time.get_ticks_usec()
	var n := 0
	while Time.get_ticks_usec() - t < 2200000:
		await get_tree().process_frame
		n += 1
	print("[hiz] %-22s %5.1f ms, cizim %d, ucgen %d, betik %.1f ms, fizik %.1f ms" % [what, 2200.0 / n, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])


## Maç hesabının bir fizik adımındaki süresi (µs).
func _cost() -> void:
	await _walk_to(FootballSite.MARKER + Vector3(0, 0.1, 1.0))
	f.enter_now(3)
	await _until(func() -> bool: return f.state == "oyun", 9.0)
	var m := f.match_
	m.set_physics_process(false)
	var sum := 0
	var top := 0
	var n := 0
	for i in 1500:
		await get_tree().physics_frame
		if not m.live:
			continue
		var t := Time.get_ticks_usec()
		m.tick(1.0 / 60.0)
		t = Time.get_ticks_usec() - t
		sum += t
		top = maxi(top, t)
		n += 1
	print("[sure] mac adimi ortalama %d us, en cok %d us (%d adim)" % [sum / maxi(n, 1), top, n])
	_check(sum / maxi(n, 1) < 500, "mac hesabi hafif")


## Oyuncunun şutlarının gol olma oranı: kaleci becerisi x nişan x güç. Her hücre 24 şut, hepsi aynı anda.
func _shot_table() -> void:
	f.ball.visible = false
	f.set_physics_process(false)
	game.city.football.set_match(true)
	var cells: Array = []
	for sk: float in [0.08, 0.4, 0.9]:
		for z: float in [0.0, 1.0, 1.6, 1.9]:
			for k: float in [0.3, 0.6, 0.8]:
				for d: float in [7.0, 12.0]:
					var m := FootballMatch.new()
					m.site = game.city.football
					m.rng.seed = cells.size()
					m.skill = [0.5, sk]
					m.ball = FootballBall.new()
					game.add_child(m)
					game.add_child(m.ball)
					m.add_man(f._player(0, 1, Football.HOME_KIT, 9, false), 0, 3, "S", 9)
					m.add_man(f._player(1, 0, Football.HOME_KIT, 1, true), 1, -1, "K", 1)
					cells.append([sk, z, k, d, m, 0])
	for n in 24:
		for c: Array in cells:
			var m: FootballMatch = c[4]
			m.live = true
			m.ball.netted = false
			m.score = [0, 0]
			for x in m.men:
				x.stun = 0.0
				x.dive = 0.0
				x.lock = 0.0
			m.drop()
			m.put(m.men[1], m.at(0, 20.0 - clampf(c[3] * 0.1, 0.6, 1.6), 0.0), m.at(0, 0, 0))   # oyundaki yeri
			m.put(m.men[0], m.at(0, 20.0 - c[3], 0.0), m.at(0, 20, 0))
			m.ball.place(m.at(0, 20.5 - c[3], 0.0) + Vector3.UP * FootballBall.R)
			m.men[0].stun = 5.0
			var sp: float = 13.0 + 13.0 * c[2]
			m.strike(m.men[0], m.lofted(Vector3(m.goal(0).x, Football.shot_height(c[2]), m.goal(0).z + c[1] * (1.0 if n % 2 else -1.0) + randfn(0.0, 0.12)), sp))
		await _wait(1.5)
		for c: Array in cells:
			c[5] += (c[4] as FootballMatch).score[0]
	for sk: float in [0.08, 0.4, 0.9]:
		for d: float in [7.0, 12.0]:
			var line := ""
			for z: float in [0.0, 1.0, 1.6, 1.9]:
				line += "  z%.1f:" % z
				for c: Array in cells:
					if c[0] == sk and c[1] == z and c[3] == d:
						line += " %3d" % roundi(c[5] / 24.0 * 100.0)
			print("[sut] kaleci %.2f, %2.0f m (guc .3 .6 .8) %s" % [sk, d, line])


# ---------------------------------------------------------------- görüntüler

func _shots() -> void:
	var c := FootballSite.CENTER
	game.daynight.hours = 16.5
	await _walk_to(FootballSite.MARKER + Vector3(-1.5, 0.1, -2.0))
	_cam_at(c + Vector3(-34, 17, -40), c + Vector3(0, 0, -2), 55.0)
	await _wait(1.2)
	await _save("01_genel")
	f.marker.visible = false
	_cam_at(c + Vector3(1.0, 2.2, -22.5), c + Vector3(-11, 1.3, -17), 62.0)
	await _wait(0.4)
	await _save("02_oda")
	f.marker.visible = true
	_cam_at(f.ball.global_position + Vector3(0.7, 0.45, -0.6), f.ball.global_position, 40.0)
	await _wait(0.3)
	await _save("03_top")
	game.camera.take_view()
	game.camera.yaw = -0.4
	await _walk_to(FootballSite.MARKER + Vector3(0.4, 0.1, 0))
	await _wait(0.3)
	await _tap("talk")
	await _wait(0.4)
	await _save("04_pano")
	game.daynight.hours = 12.0 if OS.get_cmdline_user_args().has("--gunduz") else 21.5
	f.open = false
	f.enter_now(3)
	await _wait(2.6)
	await _save("05_tanitim")
	await _until(func() -> bool: return f.state == "basla", 6.0)
	await _wait(0.9)
	await _save("06_basla")
	await _until(func() -> bool: return f.state == "oyun", 6.0)
	f.force = {"fire": false, "pass": false, "move": false}
	await _wait(1.0)
	await _save("07_oyun")
	for k in 3:
		await _wait(3.0)
		await _save("08_oyun%d" % k)
	_cam_at(c + Vector3(-8, 7.5, -13.2), c + Vector3(3, 0, 1.0), 62.0)
	await _wait(2.0)
	await _save("09_yandan")
	# şut anı, kaleci uçuşu
	var m := f.match_
	game.camera.take_view()
	_clear_pitch()
	var gk := m.keeper(1)
	gk.stun = 0.0
	m.put(gk, m.at(0, 18.8, 0.0), m.at(0, 0, 0))
	_me(8.0, 0.0)
	f.force["fire"] = true
	await _wait(0.42)
	await _save("10_guc")
	game.camera.yaw += 0.13
	f.force["fire"] = false
	await _wait(0.12)
	_cam_at(m.at(0, 14.5, -5.0) + Vector3.UP * 1.5, m.at(0, 18.2, 0.4) + Vector3.UP * 0.9, 52.0)
	await _save("11_sut")
	await _wait(0.17)
	await _save("12_ucus")
	await _wait(0.12)
	await _save("13_ucus2")
	await _until(func() -> bool: return f.state == "oyun", 8.0)
	_clear_pitch()
	var foe := m.mates(1)[0]
	_me(0.0, 0.0, false)
	m.put(foe, m.at(0, 3.0, 0.0), m.at(0, 0, 0))
	m.ball.place(m.at(0, 2.5, 0.0) + Vector3.UP * FootballBall.R)
	_cam_at(m.at(0, 1.6, -3.6) + Vector3.UP * 1.0, m.at(0, 1.6, 0) + Vector3.UP * 0.5, 50.0)
	f.force["move"] = true
	await _wait(0.05)
	f.force["move"] = false
	await _wait(0.16)
	await _save("14_kayma")
	await _wait(1.0)
	game.camera.take_view()
	_clear_pitch()
	_me(12.0, 0.0)
	await _shot(0.3)
	await _until(func() -> bool: return f.state == "gol", 3.0)
	await _wait(0.35)
	await _save("15_gol")
	await _wait(1.3)
	await _save("16_sevinc")
	f.pick = 5
	f.level = 5
	f.half = 2
	await _until(func() -> bool: return f.state == "oyun", 8.0)
	m.score = [3, 1]
	m.drop()
	f.clock = Football.HALF + 6.0
	await _until(func() -> bool: return f.state == "son", 3.0)
	await _wait(1.6)
	await _save("17_kupa")
	await _wait(3.0)
	await _save("18_kupa2")
	await _until(func() -> bool: return not f.active, 8.0)
	await _wait(1.0)
	_cam_at(c + Vector3(30, 15, -36), c + Vector3(0, 0, 0), 55.0)
	await _wait(0.6)
	await _save("19_gece")
