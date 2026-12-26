class_name Football
extends Node
## Halı Saha: Yeşiltepe'nin güneyindeki ışıklı sahada 5'e 5 maç. Altı mahalle takımıyla sırayla oynanan Mahalle
## Kupası, iki devre, beraberlikte altın gol. Oyuncu kendi karakteriyle 10 numaradır: sol tık şut (basılı tut:
## güç), sağ tık pas (topsuzken pas iste), Boşluk çalım ya da kayarak müdahale. Maç yokken saha herkese açıktır,
## ortadaki top gerçekten yuvarlanır.

const COLOR := Color(0.36, 0.95, 0.42)
const HALF := 75.0              # bir devre (sn); saatte 30 dakika görünür
const RANGE := 2.6
const SIGHT := 160.0            # maçta kamera bu uzaklıktan ötesini çizmez (şehir arkada kalır, kare hızı artar)
const NEAR := 130.0             # serbest top bu uzaklıkta işler
const CHARGE := 0.75            # şutun tam güce ulaşma süresi
const GOAL_PAY := 100
## [ad, kısa ad, forma, şort, şerit, beceri, ödül, tanıtım]
const TEAMS := [
	["Karçam Gençlik", "KARÇAM", Color(0.16, 0.5, 0.26), Color(0.95, 0.95, 0.92), Color(0.95, 0.95, 0.92), 0.08, 600, "yamaçta oynamaya alışık, düz sahada şaşkın"],
	["Çarşı Esnafı", "ESNAF", Color(0.55, 0.12, 0.16), Color(0.2, 0.2, 0.22), Color(0.95, 0.8, 0.3), 0.24, 1000, "göbekliler ama topu iyi saklarlar"],
	["Liman Yıldızı", "LİMAN", Color(0.12, 0.3, 0.62), Color(0.12, 0.3, 0.62), Color(0.95, 0.95, 0.95), 0.4, 1600, "omuz omuza oynarlar"],
	["Sanayi Demir", "SANAYİ", Color(0.93, 0.5, 0.1), Color(0.14, 0.14, 0.15), Color(0.14, 0.14, 0.15), 0.56, 2400, "çelik gibi savunma, sert şutlar"],
	["Mercan Yalı", "MERCAN", Color(0.12, 0.62, 0.62), Color(0.96, 0.96, 0.94), Color(0.96, 0.6, 0.45), 0.73, 3500, "yazlıkçılar her gün antrenman yapıyor"],
	["Merkez Plaza", "PLAZA", Color(0.13, 0.13, 0.15), Color(0.13, 0.13, 0.15), Color(0.9, 0.75, 0.3), 0.9, 6000, "son şampiyon; hata affetmez"],
]
const HOME_KIT := [Color(0.86, 0.13, 0.13), Color(0.96, 0.96, 0.94), Color(0.96, 0.96, 0.94)]
const MATES := ["Kerem", "Baran", "Umut", "Selim"]
const RIVALS := [["Çınar", "Doruk", "Yağız", "Efe", "Tuna"], ["Kasap Rıza", "Manav Nuri", "Berber Ali", "Fırıncı İdris", "Terzi Hikmet"], ["Reis", "Halat", "Dümen", "Çapa", "Martı"],
	["Örs", "Çekiç", "Kaynak", "Torna", "Perçin"], ["Sahil", "Lodos", "Poyraz", "Dalga", "Mercan"], ["Müdür", "Şef", "Uzman", "Stajyer", "Patron"]]
const MATE_SKILL := 0.46

var game: Game
var active := false
var open := false
var prompt := ""
var objective := ""
var time_left := -1.0
var level := 0                  # kazanılan kupa maçı (6: kupa bizim)
var pick := 0
var state := ""                 # tanitim / basla / oyun / gol / devre / son
var half := 1
var clock := 0.0                # bu devrede geçen süre
var golden := false
var charge := 0.0
var stamina := 1.0
var winded := false
var match_: FootballMatch
var ball: FootballBall
var marker: WorldMarker
var ui: FootballHud
var last_end := ""
var force := {}                 # testler: {"fire": bool, "pass": bool, "move": bool}

var _busy := false
var _far := 0.0                 # kameranın maçtan önceki görüşü
var _t := 0.0
var _kick := 0                  # sıradaki başlama vuruşu
var _was_fire := false
var _was_pass := false
var _buf := 0.0                 # şuta erken basıldı: top gelince vurur
var _buf_k := 0.0
var _ring: MeshInstance3D
var _mark: Label3D
var _target: FootballMatch.Man
var _target_t := 0.0
var _free_cd := 0.0
var _free_goal := 0.0
var _goal_msg := 0.0
var _view := Vector3.ZERO       # sevinç kamerasının yeri (oyuncuya göre)
var _lift: Node3D               # törende havaya kaldırılan kupa


func _ready() -> void:
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 6.0
	marker.radius = 1.2
	marker.label = "HALI SAHA"
	marker.position = FootballSite.MARKER
	add_child(marker)
	ball = FootballBall.new()
	ball.position = FootballBall.HOME
	add_child(ball)
	ui = FootballHud.new()
	ui.football = self
	add_child(ui)
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.44
	tm.outer_radius = 0.54
	tm.rings = 32
	tm.ring_segments = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.86, 0.25)
	tm.material = m
	_ring.mesh = tm
	_ring.scale.y = 0.15
	_ring.visible = false
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_mark = Label3D.new()
	_mark.text = "▼"
	_mark.font_size = 64
	_mark.pixel_size = 0.0055
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.modulate = COLOR
	_mark.outline_size = 14
	_mark.outline_modulate = Color(0, 0, 0, 0.7)
	_mark.visible = false
	add_child(_mark)


func site() -> FootballSite:
	return game.city.football


func get_state() -> Dictionary:
	return {"seviye": level}


func set_state(v: Variant) -> void:
	reset()
	level = clampi(int((v as Dictionary).get("seviye", 0)), 0, TEAMS.size()) if v is Dictionary else 0
	pick = mini(level, TEAMS.size() - 1)
	site().show_cup(level >= TEAMS.size())


## Kayıt yüklenirken ya da ölünce: maçın izi kalmaz.
func reset() -> void:
	if active:
		_clear()
	active = false
	open = false
	_busy = false
	state = ""
	objective = ""
	charge = 0.0


func prize(i: int) -> int:
	return int(TEAMS[i][6]) if i >= level else int(TEAMS[i][6]) / 3


## Yorgunluk ve top sürme koşuyu yavaşlatır (Life yazar).
func run_k() -> float:
	if not active or match_ == null:
		return 1.0
	return (0.74 if winded else 1.0) * (0.9 if match_.owner_ == match_.user else 1.0)


# ---------------------------------------------------------------- pano

func block() -> String:
	if game.online.active:
		return "Çevrimiçi oynarken maç yapılamaz."
	if game.wanted.stars > 0:
		return "Aranırken maça çıkamazsın. Önce polisi atlat."
	if game.sea.busy() != "" or game.club.active or game.life.working:
		return "Önce elindeki işi bitir."
	return ""


func panel_text() -> String:
	var s := "MAHALLE KUPASI\n5'e 5, iki devre. Beraberlikte altın gol.\n"
	for i in TEAMS.size():
		var t: Array = TEAMS[i]
		var tail := "kilitli"
		if i <= level:
			tail = Economy.fmt(prize(i)) + ("  (yenildi)" if i < level else "")
		s += "\n%d   %s%s: %s" % [i + 1, "> " if i == pick else "", t[0], tail]
	s += "\n\n%s: %s." % [TEAMS[pick][0], TEAMS[pick][7]]
	if level >= TEAMS.size():
		s += "\nKupa Yeşiltepe'de!"
	return s + "\n\nE: SAHAYA ÇIK"


func choose(i: int) -> void:
	if i > level:
		game.hud.show_message("Önce %s yenilmeli." % TEAMS[i - 1][0])
		return
	pick = i
	Sfx.play("switch", Vector3.INF, -8.0)


func _panel() -> void:
	var w := game.walker
	var near := is_instance_valid(w) and game.player == null and w.controls_enabled and not _busy and w.global_position.distance_to(marker.global_position) < RANGE
	if not near:
		open = false
		return
	if not open:
		prompt = "E: Halı saha maçı"
		if Input.is_action_just_pressed("talk"):
			open = true
			pick = mini(level, TEAMS.size() - 1)
			Sfx.play("switch", Vector3.INF, -8.0)
		return
	for k in TEAMS.size():
		if Input.is_physical_key_pressed(KEY_1 + k) and pick != k:
			choose(k)
	if Input.is_action_just_pressed("talk"):
		var why := block()
		if why != "":
			game.hud.show_message(why)
			return
		_enter()


func _enter() -> void:
	_busy = true
	open = false
	await game.home.ui.fade(true)
	_busy = false
	if game.game_state == "play" and not active and block() == "" and is_instance_valid(game.walker):
		enter_now(pick)
	game.home.ui.fade(false)


# ---------------------------------------------------------------- maçın kurulması

func enter_now(i: int) -> void:
	pick = i
	active = true
	open = false
	last_end = ""
	half = 1
	clock = 0.0
	golden = false
	stamina = 1.0
	winded = false
	charge = 0.0
	_kick = 0
	game.arsenal.current = -1
	OnFoot.uniform = "futbol"
	var w := game.walker
	w.relook()
	FootballPlayer.add_number(w._visual, 10, HOME_KIT[2])
	w.far_view = 1.0
	w.no_jump = true
	var t: Array = TEAMS[i]
	match_ = FootballMatch.new()
	match_.site = site()
	match_.ball = ball
	match_.rng.randomize()
	match_.skill = [MATE_SKILL + 0.03 * i, float(t[5])]
	add_child(match_)
	match_.add_man(w, 0, 3, "Sen", 10, true)
	match_.add_man(_player(0, 0, HOME_KIT, 1, true), 0, -1, "Kaleci Sinan", 1)
	for k in 3:
		match_.add_man(_player(0, k + 1, HOME_KIT, [4, 7, 11][k], false), 0, k, MATES[k], [4, 7, 11][k])
	var kit := [t[2], t[3], t[4]]
	match_.add_man(_player(i + 1, 0, kit, 1, true), 1, -1, RIVALS[i][4], 1)
	for k in 4:
		match_.add_man(_player(i + 1, k + 1, kit, [3, 6, 8, 9][k], false), 1, k, RIVALS[i][k], [3, 6, 8, 9][k])
	match_.scored.connect(_on_goal)
	site().set_match(true)
	marker.visible = false
	game.stats["mac"] = int(game.stats.get("mac", 0)) + 1
	Sfx.play("mission_start")
	_parade()
	print("[futbol] basladi: %s, beceri %.2f / %.2f" % [t[0], match_.skill[0], match_.skill[1]])


func _player(team: int, k: int, kit: Array, num: int, gk: bool) -> FootballPlayer:
	var r := RandomNumberGenerator.new()
	r.seed = 9000 + team * 100 + k
	var p := FootballPlayer.new()
	p.look = PlayerLook.random(r)
	p.look.gozluk = 0
	p.look.sac_renk = r.randi() % 6   # boyalı saç yok
	p.look.cins = 1 if r.randf() < 0.25 else 0
	if p.look.cins == 1:
		p.look.sac = [5, 6, 7, 8][r.randi() % 4]
		p.look.sakal = 0
	elif int(p.look.sac) >= 5:
		p.look.sac = r.randi() % 5
	p.look.boy = 2 if gk else r.randi() % 3
	p.kit = [Color(0.95, 0.85, 0.15) if team == 0 else Color(0.62, 0.35, 0.8), Color(0.12, 0.12, 0.13), Color(0.12, 0.12, 0.13)] if gk else kit
	p.number = num
	p.position = FootballSite.CENTER + Vector3(k * 1.2 - 3.0, 0.05, 6.0 if team == 0 else -6.0)
	add_child(p)
	return p


## Takımlar tribünün önünde yan yana dizilir, kamera önlerinden geçer.
func _parade() -> void:
	state = "tanitim"
	_t = 0.0
	var n := [0, 0]
	for m in match_.men:
		var x: float = (0.75 + n[m.team] * 1.05) * (-1.0 if m.team == 0 else 1.0)
		n[m.team] += 1
		match_.put(m, FootballSite.CENTER + Vector3(x, 0, 3.0), FootballSite.CENTER + Vector3(x, 0, -9.0))
	ball.place(FootballBall.HOME)
	game.walker.controls_enabled = false
	_far = game.camera._cam.far
	game.camera._cam.far = SIGHT
	game.hud.show_message("%s: %s" % [TEAMS[pick][0], TEAMS[pick][7]])
	_board()
	game.camera.focus_on = true
	game.camera.focus_xf = _look(FootballSite.CENTER + Vector3(-6.0, 1.5, -1.2), FootballSite.CENTER + Vector3(-2.6, 1.15, 3.0))
	game.camera._cam.global_transform = game.camera.focus_xf


static func _look(from: Vector3, to: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, from).looking_at(to, Vector3.UP)


func _kick_off(team: int) -> void:
	state = "basla"
	_t = 0.0
	_kick = team
	match_.line_up(team)
	charge = 0.0
	_buf = 0.0
	var w := game.walker
	w.controls_enabled = false
	w.velocity = Vector3.ZERO
	game.camera.focus_on = false
	game.camera.yaw = -match_.dir(0) * PI * 0.5
	game.camera._pitch = -0.27
	_board()


# ---------------------------------------------------------------- akış

func _physics_process(delta: float) -> void:
	prompt = ""
	if not active:
		_free_ball(delta)
	if game.game_state != "play":
		open = false
		if active and game.game_state in ["busted", "dead", "wrecked", "menu"]:
			leave_now()
		return
	if not active:
		_panel()
		return
	if not is_instance_valid(game.walker) or match_.user.node != game.walker or game.walker.is_destroyed:
		leave_now()
		return
	_play(delta)


func _play(delta: float) -> void:
	_t += delta
	var w := game.walker
	objective = "MAHALLE KUPASI  ·  %d. maç" % (pick + 1)
	_marks(delta)
	if state != "son" and (Input.is_action_just_pressed("cancel_mission") or game.online.active):
		finish("cekildi")
		return
	match state:
		"tanitim":
			var u := clampf(_t / 4.2, 0.0, 1.0)
			var x := lerpf(-6.0, 6.0, smoothstep(0.0, 1.0, u))
			game.camera.focus_xf = _look(FootballSite.CENTER + Vector3(x, 1.5, -1.4), FootballSite.CENTER + Vector3(x * 0.72, 1.1, 3.0))
			if _t > 4.4 or (_t > 0.6 and Input.is_action_just_pressed("fire")):
				_fade_to(func() -> void: _kick_off(0))
		"basla":
			w.velocity = Vector3.ZERO
			if _t > 1.3:
				state = "oyun"
				_t = 0.0
				w.controls_enabled = true
				match_.live = true
				Sfx.play("whistle", Vector3.INF, -4.0)
		"oyun":
			_stamina(delta)
			_controls(delta)
			clock += delta
			_board()
			if golden:
				match_.tired = clampf(clock / 90.0, 0.0, 0.7)
			elif clock >= HALF:
				_half_time()
		"gol":
			_goal_view()
			if _t > 1.2:
				game.hud.hide_big()   # sevinç görünsün
			if _t > 3.4:
				if golden:
					finish("bitti")
				else:
					_fade_to(func() -> void: _kick_off(_kick))
		"devre":
			if _t > 2.2:
				_fade_to(func() -> void: _kick_off(_kick))
		"son":
			_end_view()
			if _t > 2.2:
				game.hud.hide_big()
			if _t > (7.0 if is_instance_valid(_lift) else 4.6):
				_leave()


## Kararır, işi yapar, aydınlanır. Bu sırada akış durur.
func _fade_to(what: Callable) -> void:
	if state == "gecis":
		return
	state = "gecis"
	await game.home.ui.fade(true)
	if active and state == "gecis":
		what.call()
	game.home.ui.fade(false)


func minute() -> int:
	if golden:
		return 60 + int(clock / HALF * 30.0)
	return mini(int(clock / HALF * 30.0), 29) + 1 + (30 if half == 2 else 0)


func _board() -> void:
	site().board("YEŞİLTEPE  %d - %d  %s" % [match_.score[0], match_.score[1], TEAMS[pick][1]])


func _half_time() -> void:
	# hücum sürüyorsa atak bitene dek (en çok 6 sn) bekle
	var o := match_.owner_
	if clock < HALF + 6.0 and o and match_.uv(o.team, o.pos()).x > 8.0:
		return
	match_.halt()
	_still()
	Sfx.play("whistle", Vector3.INF, -3.0)
	Sfx.play("whistle", Vector3.INF, -3.0, 0.92)
	if half == 1:
		half = 2
		clock = 0.0
		state = "devre"
		_t = 0.0
		stamina = 1.0
		winded = false
		game.hud.show_big("DEVRE  %d - %d" % [match_.score[0], match_.score[1]], Ui.BOYA)
		match_.side = -1.0
		_kick = 1
		return
	if match_.score[0] == match_.score[1]:
		golden = true
		clock = 0.0
		state = "devre"
		_t = 0.0
		stamina = 1.0
		_kick = 0
		game.hud.show_big("ALTIN GOL", Ui.SARI)
		game.hud.show_message("Berabere! İlk golü atan kazanır.")
		return
	finish("bitti")


func _still() -> void:
	charge = 0.0
	var w := game.walker
	w.controls_enabled = false
	w.velocity = Vector3.ZERO


func _on_goal(team: int, by: FootballMatch.Man) -> void:
	state = "gol"
	_t = 0.0
	_view = Vector3.ZERO
	_kick = 1 - team
	_still()
	site().shake_net(ball.global_position.x > FootballSite.X)
	site().cheer(1.0 if team == 0 else 0.5)
	Sfx.play("whistle", Vector3.INF, -5.0)
	Sfx.play("crowd_cheer", Vector3.INF, -2.0 if team == 0 else -9.0)
	game.camera.add_shake(0.25 if team == 0 else 0.1)
	var own := by == null or by.team != team
	var who := "Kendi kalesine!" if own else ("Sen attın!" if by.user else by.name)
	if team == 0 and not own:
		if by.user:
			game.stats["gol"] = int(game.stats.get("gol", 0)) + 1
			game.stats["gol_mac"] = maxi(int(game.stats.get("gol_mac", 0)), by.goals)
		elif match_.helper and match_.helper.user:
			game.stats["asist"] = int(game.stats.get("asist", 0)) + 1
			who += "  ·  Asist: sen"
	game.hud.show_big("GOL!" if team == 0 else "GOL YEDİN", COLOR if team == 0 else Color(1.0, 0.45, 0.35))
	game.hud.show_message("%s   %d - %d" % [who, match_.score[0], match_.score[1]])
	for m in match_.men:
		m.node._visual.act("sevin" if m.team == team else ("uzul" if m.keeper or m == by else ""))
	_board()
	print("[futbol] gol: takim %d, %s, %d-%d, %d. dk" % [team, by.name if by else "?", match_.score[0], match_.score[1], minute()])
	match_.set_meta("golcu", by if by and by.team == team else null)


## Golü atanı önden gösterir.
func _goal_view() -> void:
	var by: Variant = match_.get_meta("golcu") if match_.has_meta("golcu") else null
	if _t < 0.7 or by == null:
		return
	_watch((by as FootballMatch.Man).node, 3.5)


## Kamerayı oyuncunun önüne koyar; araya başka oyuncu ya da kafes girmeyen bir açı seçer.
func _watch(n: Humanoid, d: float, look_h := 1.15) -> void:
	var p := n.global_position
	if not game.camera.focus_on or _view == Vector3.ZERO:
		var f := n.facing().slide(Vector3.UP).normalized()
		var bs := -INF
		for a: float in [0.25, -0.25, 0.7, -0.7, 1.2, -1.2, 1.8, -1.8]:
			var v := f.rotated(Vector3.UP, a) * d
			var c := p + v
			c.x = clampf(c.x, FootballSite.X - 21.5, FootballSite.X + 21.5)
			c.z = clampf(c.z, FootballSite.CENTER.z - 12.8, FootballSite.CENTER.z + 12.8)
			var free := 1.5
			for m in match_.men:
				if m.node != n:
					var q := Geometry3D.get_closest_point_to_segment(m.pos(), p.lerp(c, 0.25), c)
					free = minf(free, FootballMatch.flat_d(m.pos(), q))
			var s := free * 2.0 - absf(a) * 0.3 + minf(FootballMatch.flat_d(c, p), d) * 0.6
			if s > bs:
				bs = s
				_view = c - p
	var from := p + _view + Vector3.UP * 1.5
	var x := _look(from, p + Vector3.UP * look_h)
	if not game.camera.focus_on:
		game.camera.focus_on = true
		game.camera._cam.global_transform = x
	game.camera.focus_xf = x


# ---------------------------------------------------------------- oyuncunun hareketleri

func _stamina(delta: float) -> void:
	var w := game.walker
	var fast := Vector2(w.velocity.x, w.velocity.z).length() > 4.8
	if fast:
		stamina = maxf(stamina - delta * 0.095, 0.0)
		if stamina <= 0.0:
			winded = true
	else:
		stamina = minf(stamina + delta * 0.17, 1.0)
		if stamina > 0.3:
			winded = false


func aim_dir() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, game.camera.yaw)


func _move_dir() -> Vector3:
	var w := game.walker
	var v := Vector3(w.velocity.x, 0, w.velocity.z)
	return v.normalized() if v.length() > 0.8 else w.facing().slide(Vector3.UP).normalized()


func _controls(delta: float) -> void:
	var me := match_.user
	var w := game.walker
	w.controls_enabled = me.stun <= 0.0 and me.slide <= 0.0
	var cap := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var fire: bool = force.get("fire", cap and Input.is_action_pressed("fire"))
	var pass_: bool = force.get("pass", cap and Input.is_action_pressed("aim"))
	var move: bool = force.get("move", Input.is_action_just_pressed("handbrake"))
	var mine := match_.owner_ == me
	_buf = maxf(_buf - delta, 0.0)
	if fire:
		charge = minf(charge + delta / CHARGE, 1.0)
	elif _was_fire:
		if mine or _reach():
			shoot(charge)
		else:
			_buf = 0.4
			_buf_k = charge
		charge = 0.0
	if _buf > 0.0 and (mine or _reach()):
		_buf = 0.0
		shoot(_buf_k)
	if pass_ and not _was_pass:
		if mine or _reach():
			var r := match_.pass_target(aim_dir())
			if r:
				match_.give(me, r, true)
		else:
			match_.call_t = 1.4
			game.hud.show_message("\"Buraya, buraya!\"")
	if move and me.cd <= 0.0 and me.able():
		if mine:
			var d := _move_dir()
			w.lunge(d * 9.0, 0.26)
			if match_.feint(me) > 0:
				site().cheer(0.3)
				game.stats["calim"] = int(game.stats.get("calim", 0)) + 1
			Sfx.play("whoosh", w.global_position, -10.0, 1.2, 4.0)
		else:
			var d := _move_dir()
			var to := (ball.global_position - w.global_position).slide(Vector3.UP)
			if to.length() < 4.0 and to.normalized().dot(d) > 0.3:  # topa doğru hafifçe yardım
				d = d.slerp(to.normalized(), 0.6)
			w.face_dir(d, 1.0, 1000.0)
			match_.start_slide(me, d)
	_was_fire = fire
	_was_pass = pass_


## Sahipsiz top vuruş uzaklığında mı (gelişine vuruş, kafa)?
func _reach() -> bool:
	var me := match_.user
	return match_.owner_ == null and me.lock <= 0.0 and me.able() and ball.global_position.y < 2.3 and FootballMatch.flat_d(me.pos(), ball.global_position) < 1.15


## Güce göre kaleye giden topun yüksekliği: tam güç üstten gider.
static func shot_height(k: float) -> float:
	return lerpf(0.2, 2.75, pow(k, 1.7))


## Bakılan yöne şut. Kaleye bakılıyorsa top o noktaya gider (kenara taşan nişan direğin içine çekilir).
func shoot(k: float) -> void:
	var me := match_.user
	var b := ball.global_position
	var d := aim_dir()
	var g := match_.goal(0)
	var out := match_.dir(0)
	var sp := 13.0 + 13.0 * k
	var header := b.y > 1.3
	var v := d * sp + Vector3.UP * (1.0 + 5.0 * k)
	if d.x * out > 0.15:
		var l := (g.x - b.x) / d.x
		var z := b.z + d.z * l - g.z
		if l > 0.0 and absf(z) < FootballSite.GOAL_HW + 2.0:
			var lim := FootballSite.GOAL_HW - 0.3
			var over := maxf(absf(z) - lim, 0.0)
			z = signf(z) * (minf(absf(z), lim) + maxf(over - 1.0, 0.0))
			var press := 0.35 if match_._near_foe(me) < 1.4 else 0.12
			z += randfn(0.0, press) * clampf(l / 12.0, 0.3, 1.5)
			v = match_.lofted(Vector3(g.x, shot_height(k), g.z + z), sp * (0.8 if header else 1.0))
			match_.stats.sut[0] += 1

	game.walker.face_dir(d, 1.0, 1000.0)
	match_.strike(me, v, 0.0, "kafa" if header else "sut")
	game.camera.add_shake(0.06 + 0.12 * k)
	if k > 0.5:
		site().cheer(0.25)


## Halka oyuncunun altında; pas hedefinin üstünde ok.
func _marks(delta: float) -> void:
	var w := game.walker
	_ring.visible = state in ["oyun", "basla"]
	_ring.global_position = Vector3(w.global_position.x, 0.05, w.global_position.z)
	_target_t -= delta
	if _target_t <= 0.0:
		_target_t = 0.12
		_target = match_.pass_target(aim_dir()) if state == "oyun" and match_.owner_ == match_.user else null
	_mark.visible = _target != null
	if _target:
		_mark.global_position = _target.pos() + Vector3.UP * (2.25 + 0.08 * sin(Time.get_ticks_msec() * 0.008))


# ---------------------------------------------------------------- bitiş

func finish(why: String) -> void:
	if not active or state == "son":
		return
	match_.halt()
	_still()
	state = "son"
	_t = 0.0
	_view = Vector3.ZERO
	_ring.visible = false
	_mark.visible = false
	var a: int = match_.score[0]
	var b: int = match_.score[1]
	last_end = why if why != "bitti" else ("kazandi" if a > b else "kaybetti")
	var st := game.stats
	var extra: int = match_.user.goals * GOAL_PAY
	match last_end:
		"kazandi":
			var pay := prize(pick) + extra
			var first := pick >= level
			level = maxi(level, pick + 1)
			st["mac_galibiyet"] = int(st.get("mac_galibiyet", 0)) + 1
			st["mac_kazanc"] = int(st.get("mac_kazanc", 0)) + pay
			game.economy.add(pay)
			game.life.fun(25.0, 15.0)
			site().cheer(1.0)
			Sfx.play("mission_pass")
			Sfx.play("applause", Vector3.INF, -4.0)
			Sfx.play("crowd_cheer", Vector3.INF, -3.0)
			var cup := first and level == TEAMS.size()
			game.hud.show_big("KUPA YEŞİLTEPE'NİN!" if cup else "KAZANDINIZ  %d - %d" % [a, b], Color(1.0, 0.8, 0.25))
			var text := "+%s" % Economy.fmt(pay)
			if extra > 0:
				text += " (%d gol primi)" % match_.user.goals
			if first and not cup:
				text += "   Sıradaki rakip: %s" % TEAMS[level][0]
			game.hud.show_message(text)
			for m in match_.men:
				m.node._visual.act("sevin" if m.team == 0 else "uzul")
			if cup:
				_ceremony()
		"kaybetti":
			if extra > 0:
				game.economy.add(extra)
				st["mac_kazanc"] = int(st.get("mac_kazanc", 0)) + extra
			game.life.fun(8.0, 10.0)
			game.hud.show_big("KAYBETTİNİZ  %d - %d" % [a, b], Color(1.0, 0.45, 0.35))
			game.hud.show_message("Olsun, rövanşı var." + ("  Gol primi: +%s" % Economy.fmt(extra) if extra > 0 else ""))
			Sfx.play("mission_fail")
			for m in match_.men:
				m.node._visual.act("uzul" if m.team == 0 else "sevin")
		"cekildi":
			_t = 4.0
			game.hud.show_message("Maçtan çekildin.")
	print("[futbol] bitti: %s, %d-%d, gol %d, sut %s, kurtaris %s, pas %s" % [last_end, a, b, match_.user.goals, match_.stats.sut, match_.stats.kurtaris, match_.stats.pas])


## Kupa töreni: takım yan yana, kupa oyuncunun başının üstünde.
func _ceremony() -> void:
	site().show_cup(true)
	var x := 0.0
	var c := FootballSite.CENTER + Vector3(0, 0, 4.0)
	var k := 0
	for m in match_.men:
		if m.team == 0:
			x = 0.0 if m.user else [-1.0, 1.0, -2.0, 2.0][k]
			if not m.user:
				k += 1
			match_.put(m, c + Vector3(x, 0, 0.0 if m.user else 0.5), c + Vector3(x, 0, -9.0))
		else:
			match_.put(m, c + Vector3(-8.0 - m.slot * 1.1, 0, -5.0), c)
		m.node._visual.act("sevin" if m.team == 0 else "")
	_lift = FootballSite.spawn("kupa")
	var j := game.walker._visual.joint(1)
	if j:
		j.add_child(_lift)
		_lift.position = Vector3(0, 1.02, -0.12)


func _end_view() -> void:
	if last_end == "cekildi":
		return
	_view = _view.rotated(Vector3.UP, 0.0012)
	_watch(game.walker, 3.9, 1.45 if is_instance_valid(_lift) else 1.15)


func _leave() -> void:
	if _busy:
		return
	_busy = true
	await game.home.ui.fade(true)
	_busy = false
	if active:
		leave_now()
	game.home.ui.fade(false)


## Sahayı boşaltır; oyuncu kendi kıyafetiyle soyunma odasının önünde kalır.
func leave_now() -> void:
	if not active:
		return
	var won := last_end == "kazandi"
	_clear()
	active = false
	state = ""
	objective = ""
	game.hud.hide_big()
	var w := game.walker
	if is_instance_valid(w) and not w.is_destroyed:
		w.global_position = FootballSite.MARKER + Vector3(0.6, 0.05, -0.4)
		w.velocity = Vector3.ZERO
		w.reset_physics_interpolation()
		w._visual.rotation.y = 0.0
		game.camera.yaw = 0.0
	if won:
		game.saves.autosave.call_deferred()


func _clear() -> void:
	if is_instance_valid(_lift):
		_lift.queue_free()
	_lift = null
	if match_:
		for m in match_.men:
			if is_instance_valid(m.node) and m.node is FootballPlayer:
				m.node.queue_free()
		match_.live = false
		match_.queue_free()
	match_ = null
	_target = null
	_ring.visible = false
	_mark.visible = false
	marker.visible = true
	site().set_match(false)
	ball.place(FootballBall.HOME)
	game.camera.focus_on = false
	if _far > 0.0:
		game.camera._cam.far = _far
	_far = 0.0
	OnFoot.uniform = ""
	var w: Variant = game.walker
	if is_instance_valid(w) and not (w as Node).is_queued_for_deletion():
		var f := w as OnFoot
		f._visual.act("")
		f.relook()
		f.far_view = 0.0
		f.no_jump = false
		f.controls_enabled = true


# ---------------------------------------------------------------- serbest top

## Maç yokken top: üstüne yürüyen iter, koşan vurur; araç çarpınca uçar. Uzağa giderse yerine döner.
func _free_ball(delta: float) -> void:
	var me := game.current_target()
	var near := is_instance_valid(me) and me.global_position.distance_to(FootballSite.CENTER) < NEAR
	ball.set_physics_process(near)
	ball.visible = near
	if not near:
		if ball.global_position.distance_to(FootballBall.HOME) > 0.5:
			ball.place(FootballBall.HOME)
		return
	_free_cd -= delta
	_goal_msg -= delta
	var b := ball.global_position
	if _free_goal > 0.0:
		_free_goal -= delta
		if _free_goal <= 0.0:
			ball.place(FootballBall.HOME)
		return
	var p := b - FootballSite.CENTER
	if absf(p.x) > FootballSite.HL + FootballBall.R and absf(p.x) < FootballSite.HL + FootballSite.GOAL_D + 0.1 and absf(p.z) < FootballSite.GOAL_HW and p.y < FootballSite.GOAL_H:
		ball.netted = true
		_free_goal = 2.5
		site().shake_net(p.x > 0.0)
		game.stats["serbest_gol"] = int(game.stats.get("serbest_gol", 0)) + 1
		if _goal_msg <= 0.0:
			_goal_msg = 25.0
			game.hud.show_message("Gol! Gerçek maç için soyunma odasının önüne gel.")
			game.life.fun(4.0)
		return
	if b.y < -1.0 or b.distance_to(FootballBall.HOME) > 90.0:
		ball.place(FootballBall.HOME)
		return
	if _free_cd > 0.0:
		return
	var w: OnFoot = game.walker if is_instance_valid(game.walker) else null
	if w and not w.is_down and FootballMatch.flat_d(w.global_position, b) < 0.55 and absf(b.y - w.global_position.y - 0.3) < 1.0:
		var v := Vector3(w.velocity.x, 0, w.velocity.z)
		var d := (b - w.global_position).slide(Vector3.UP).normalized()
		if v.length() > 0.5:
			d = d.slerp(v.normalized(), 0.65) if d.dot(v.normalized()) > -0.9 else v.normalized()
		var hard := v.length() > 5.5
		ball.kick(d * (1.6 + v.length() * (1.35 if hard else 1.2)) + Vector3.UP * (1.8 if hard else 0.0))
		if hard:
			w._visual.act("pas")
		_free_cd = 0.25
	elif is_instance_valid(game.player):
		var car := game.player
		var l := car.global_transform.affine_inverse() * b
		if absf(l.x) < 1.2 and absf(l.z) < float(car.spec.len) * 0.5 + 0.35 and absf(l.y) < 1.4 and car.linear_velocity.length() > 1.0:
			ball.kick(car.linear_velocity * 1.25 + Vector3.UP * (1.0 + car.linear_velocity.length() * 0.18))
			_free_cd = 0.3


## Yumruk tuşu topun yanındayken şut olur (Brawl sorar).
func boot(w: OnFoot) -> bool:
	if active or not ball.visible or _free_goal > 0.0 or FootballMatch.flat_d(w.global_position, ball.global_position) > 1.35 or ball.global_position.y > w.global_position.y + 1.6:
		return false
	var d := aim_dir()
	w.face_dir(d, 1.0, 1000.0)
	w._visual.act("sut")
	ball.kick(d * 17.0 + Vector3.UP * (2.6 + maxf(game.camera.pitch(), 0.0) * 8.0))
	_free_cd = 0.4
	return true


func blips() -> Array:
	if active:
		return []
	return [[FootballSite.MARKER, COLOR, 6.0, false]]
