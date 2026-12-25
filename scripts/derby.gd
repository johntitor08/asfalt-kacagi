class_name Derby
extends Node3D
## Hurda Arenası: son araç ayakta kalana kadar süren çarpışma maçı. Kapı avlusundaki işaretten lig ve araç
## seçilir (E). Yandan ve arkadan vuruş çok, burundan vuruş az yaralar; hasarı bu sınıf hesaplar.
## Oyuncunun aracı burada patlamaz: canı biterse maçı kaybeder. Dört lig sırayla açılır.

const COLOR := Color(1.0, 0.5, 0.12)
const RANGE := 5.5
const COUNT := 3.4
const IDLE_WARN := 20.0
const IDLE_OUT := 32.0
const RAGE_1 := 100.0            # bu saniyeden sonra hasar artar (maç uzamasın)
const RAGE_2 := 160.0
const PICKUP_EVERY := 13.0
const REPAIR := 32.0
const OWN_BONUS := 1.5
const HIT_CAP := 28.0

## [ad, ödül, rakip sayısı, rakip türleri, oyuncuya düşkünlük (m), aldıkları hasar çarpanı, oyuncu motoru gibi mi]
const LEAGUES := [
	["Mahalle Kupası", 800, 3, ["hatch", "sedan"], 2.0, 1.25, false],
	["Sanayi Kupası", 1500, 4, ["sedan", "taxi", "hatch", "pickup"], 6.0, 1.05, false],
	["Hurdacılar Ligi", 2800, 5, ["pickup", "sport", "sedan", "van"], 9.0, 0.95, true],
	["Buldozer'e Karşı", 5000, 5, ["pickup", "van", "sport", "sedan"], 9.0, 0.95, true],
]
## Koçbaşının yüksekliği ve dikey ölçeği: burun tampon hizasında kalsın, kaputun üstüne çıkmasın.
const RAM_FIT := {"sport": Vector2(-0.4, 0.8), "pickup": Vector2(-0.26, 1.0), "truck": Vector2(-0.12, 1.15), "itfaiye": Vector2(-0.12, 1.15)}
const NAMES := ["Kaporta Kemal", "Tampon Tahsin", "Egzoz Emine", "Krikocu Kadir", "Paslı Perihan", "Şanzıman Şaban", "Debriyaj Dilek", "Cıvata Cemal"]
const PAINTS := [Color(0.72, 0.14, 0.1), Color(0.14, 0.3, 0.6), Color(0.88, 0.68, 0.12), Color(0.2, 0.45, 0.24), Color(0.8, 0.78, 0.72), Color(0.45, 0.2, 0.5), Color(0.16, 0.17, 0.2)]
const CARS := ["sedan", "pickup", "sport"]     # arenanın verdiği araçlar

var game: Game
var active := false
var open := false                # lig panosu açık
var objective := ""
var time_left := -1.0
var prompt := ""
var level := 0                   # kazanılan lig sayısı
var league := 0                  # panoda seçili
var choice := 0                  # 0 kendi aracı, 1.. arenanın araçları
var last_end := ""               # testler için
var state := ""                  # say, mac, son
var car: Vehicle                 # oyuncunun arenadaki aracı
var rivals: Array = []           # [{car, ai, name, label, out}]
var pickups: Array = []          # [{node, kind}]
var bonus := 0
var kills := 0
var marker: WorldMarker

var _busy := false
var _count := 0.0
var _t := 0.0
var _idle := 0.0
var _own := false
var _hp0 := 100.0
var _lent := false               # kendi aracına maçlık nitro verildi
var _parked: Vehicle             # kenarda bekleyen kendi aracı
var _pick_t := 0.0
var _pair := {}                  # "a:b" -> son çarpışma anı
var _last_by := {}               # araç kimliği -> [oyuncu mu, an]
var _cheer_cd := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 5.0
	marker.radius = 1.3
	marker.position = ArenaSite.MARKER
	add_child(marker)


func site() -> ArenaSite:
	return game.city.arena


func get_state() -> Dictionary:
	return {"seviye": level}


func set_state(v: Variant) -> void:
	reset()
	level = clampi(int((v as Dictionary).get("seviye", 0)), 0, LEAGUES.size()) if v is Dictionary else 0
	league = mini(level, LEAGUES.size() - 1)


## Kayıt yüklenirken: araçları oyun siler, burada maçın izi kalmaz.
func reset() -> void:
	if active:
		_clear()
		site().set_match(false)
	active = false
	open = false
	_busy = false
	state = ""
	objective = ""
	car = null
	_parked = null


func prize(i: int) -> int:
	return int(LEAGUES[i][1]) if i >= level else int(LEAGUES[i][1]) / 3


func _payout(i: int, own: bool) -> int:
	return roundi(prize(i) * (OWN_BONUS if own else 1.0) / 50.0) * 50


func fighters() -> Array:
	var out: Array = []
	if alive(car):
		out.append(car)
	for r: Dictionary in rivals:
		if alive(r.car):
			out.append(r.car)
	return out


func alive(v: Variant) -> bool:  # tipsiz: silinmiş olabilir
	return is_instance_valid(v) and not v.is_destroyed and (v != car or v.health > v.min_health)


func left() -> int:
	return rivals.filter(func(r: Dictionary) -> bool: return alive(r.car)).size()


# ---------------------------------------------------------------- pano

func _physics_process(delta: float) -> void:
	prompt = ""
	marker.visible = not active
	if game.game_state != "play":
		open = false
		if active and game.game_state in ["busted", "dead", "wrecked", "menu"]:
			finish("iptal")
			leave_now()
		return
	if active:
		_match(delta)
		return
	var me := game.current_target()
	var near := is_instance_valid(me) and me.global_position.distance_to(marker.global_position) < RANGE and not _busy
	if near and me is Vehicle and ((me as Vehicle).air or (me as Vehicle).linear_velocity.length() > 6.0):
		near = false
	if not near:
		open = false
		return
	if not open:
		prompt = "E: Hurda Arenası'na katıl"
		if Input.is_action_just_pressed("talk"):
			show_panel()
		return
	for k in LEAGUES.size():
		if Input.is_action_just_pressed("weapon_%d" % (k + 1)):
			pick(k)
	if Input.is_action_just_pressed("weapon_5"):
		choice = (choice + 1) % (CARS.size() + 1)
		if choice == 0 and own_block() != "":
			choice = 1
		Sfx.play("switch", Vector3.INF, -8.0)
	if Input.is_action_just_pressed("talk"):
		var why := block()
		if why != "":
			game.hud.show_message(why)
			return
		_enter()


func show_panel() -> void:
	open = true
	league = mini(level, LEAGUES.size() - 1)
	choice = 0 if own_block() == "" else 1
	Sfx.play("switch", Vector3.INF, -8.0)


func pick(k: int) -> void:
	if k > level:
		game.hud.show_message("Önce %s kazanılmalı." % LEAGUES[k - 1][0])
		return
	league = k
	Sfx.play("switch", Vector3.INF, -8.0)


## Oyuncu kendi aracıyla neden giremez? ("" = girebilir)
func own_block() -> String:
	var p := game.player
	if not is_instance_valid(p):
		return "yayasın"
	if p.moto or p.boat or p.air or p.is_police or Vehicle.BIG_TYPES.has(p.type):
		return "bu araçla olmaz"
	return ""


func block() -> String:
	if game.wanted.stars > 0:
		return "Aranırken arenaya giremezsin. Önce polisi atlat."
	if game.sea.busy() != "" or game.club.active or game.life.working:
		return "Önce elindeki işi bitir."
	return ""


func panel_text() -> String:
	var s := "HURDA ARENASI\nSon çalışan araç kazanır.\n"
	for i in LEAGUES.size():
		var l: Array = LEAGUES[i]
		var tail := "%d rakip, %s" % [int(l[2]) + (1 if i == 3 else 0), Economy.fmt(_payout(i, choice == 0))]
		if i > level:
			tail = "kilitli"
		elif i < level:
			tail += "  (kazanıldı)"
		s += "\n%d   %s%s: %s" % [i + 1, "> " if i == league else "", l[0], tail]
	if choice == 0:
		s += "\n\n5   Araç: kendi aracın (ödül 1,5 katı, hasarın yarısı kalır)"
	else:
		s += "\n\n5   Araç: arenanın %s aracı" % String(Vehicle.TYPES[CARS[choice - 1]].name).to_lower()
	return s + "\n\nE: MAÇA GİR"


func _enter() -> void:
	_busy = true
	open = false
	await game.home.ui.fade(true)
	_busy = false
	if game.game_state == "play" and not active and block() == "":
		enter_now(league, choice)
	game.home.ui.fade(false)


# ---------------------------------------------------------------- maç

func enter_now(i: int, with_choice: int) -> bool:
	if with_choice == 0 and own_block() != "":
		with_choice = 1
	league = i
	_own = with_choice == 0
	var l: Array = LEAGUES[i]
	var types: Array = l[3]
	var n := int(l[2]) + 1 + (1 if i == 3 else 0)
	var xf := ArenaSite.grid(0, n)
	_parked = null
	if _own:
		car = game.player
	else:
		if game.in_car():
			_parked = game.player
			game.sfx.horn_player.stop()
			game._release_control()
			_parked.protected = true
		elif is_instance_valid(game.walker):
			game._walker_health = game.walker.health
			game.walker.queue_free()
			game.walker = null
		game._spawn_player_car(xf, COLOR, 100.0, false, null, CARS[with_choice - 1], {"nitro": true})
		car = game.player
	active = true
	open = false
	last_end = ""
	state = "say"
	_count = COUNT
	_t = 0.0
	_idle = 0.0
	_pick_t = PICKUP_EVERY * 0.6
	bonus = 0
	kills = 0
	_pair.clear()
	_last_by.clear()
	_hp0 = car.health
	car.health = 100.0
	car.place(xf)
	car.min_health = 1.0
	car.damage_scale = 0.0  # çarpışma hasarını _on_crash hesaplar
	car.controls_enabled = false
	_lent = _own and not car.has_nitro()
	if _lent:
		car.mods["nitro"] = true
	car.nitro = 1.0
	_arm(car)
	game._set_target(car)
	for k in n - 1:
		_rival(k, "truck" if i == 3 and k == n / 2 - 1 else String(types[k % types.size()]), ArenaSite.grid(k + 1, n), l)
	site().set_match(true)
	_board()
	Sfx.play("mission_start")
	game.hud.show_message("%s: rakiplerine yandan ve arkadan çarp, burnunla vur. Shift: nitro" % l[0])
	print("[derbi] basladi: %s, %d rakip, %s" % [l[0], rivals.size(), "kendi araci" if _own else car.type])
	return true


func _rival(k: int, type: String, xf: Transform3D, l: Array) -> void:
	var boss := type == "truck"
	var v := Vehicle.new()
	v.configure(type, not bool(l[6]))
	if type != "taxi":
		v.body_color = Color(0.95, 0.72, 0.08) if boss else PAINTS[(k + league * 2) % PAINTS.size()]
	v.transform = xf
	var look := HumanModel.new()
	look.randomize_look(_rng)
	v.set_driver(look)
	look.free()
	var ai := DerbyAI.new()
	ai.car = v
	ai.derby = self
	ai.bias = float(l[4])
	v.ai = ai
	v.add_child(ai)
	v.damage_scale = 0.0
	v.protected = true
	game.add_child(v)
	v.reset_physics_interpolation()
	_arm(v)
	var nm: String = "BULDOZER" if boss else NAMES[(k + league * 3) % NAMES.size()]
	var lb := _tag(nm, Color(1.0, 0.4, 0.3) if boss else COLOR)
	lb.position.y = 3.1 if boss else (2.3 if type == "van" else 1.75)
	v.add_child(lb)
	rivals.append({"car": v, "ai": ai, "name": nm, "label": lb, "out": false, "k": 1.5 if boss else float(l[5])})


## Rakibin üstündeki ad ve can çubuğu.
func _tag(text: String, col: Color) -> Node3D:
	var root := Node3D.new()
	var l := Label3D.new()
	l.text = text
	l.font = Ui.DAR
	l.font_size = 64
	l.pixel_size = 0.0062
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.outline_size = 14
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.modulate = Ui.BOYA
	l.position.y = 0.36
	root.add_child(l)
	var bar := MeshInstance3D.new()
	bar.name = "Can"
	var q := QuadMesh.new()
	q.size = Vector2(1.7, 0.17)
	bar.mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/can_cubugu.gdshader")
	m.set_shader_parameter("renk", col)
	bar.material_override = m
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bar)
	return root


## Koçbaşını takar ve çarpışmalarını dinler.
func _arm(v: Vehicle) -> void:
	var ram := ArenaSite.spawn("koc")
	ram.name = "Koc"
	var c: Vector4 = v.spec.col
	var fit: Vector2 = RAM_FIT.get(v.type, Vector2(-0.31, 1.0))
	ram.scale = Vector3(float(v.spec.wid) / 2.05, fit.y, 1.0)
	ram.position = Vector3(0, fit.x, -c.z * 0.5 - 0.02)
	v.add_child(ram)
	v.crashed.connect(_on_crash.bind(v))


func _disarm(v: Vehicle) -> void:
	var ram := v.get_node_or_null("Koc")
	if ram:
		v.remove_child(ram)
		ram.queue_free()
	if v.crashed.is_connected(_on_crash):
		v.crashed.disconnect(_on_crash)


func _match(delta: float) -> void:
	if not is_instance_valid(car) or car.is_destroyed or game.player != car:
		if state != "son":
			finish("iptal")
		leave_now()
		return
	_cheer_cd = maxf(_cheer_cd - delta, 0.0)
	match state:
		"say":
			var before := ceili(_count - 0.4)
			_count -= delta
			var now := ceili(_count - 0.4)
			objective = "%s  ·  %d" % [String(LEAGUES[league][0]).to_upper(), maxi(now, 1)]
			if now != before and now > 0:
				Sfx.play("chime", Vector3.INF, -6.0)
				game.hud.show_big(str(now), COLOR)
			if _count <= 0.0:
				_go()
		"mac":
			_play(delta)
		"son":
			_count -= delta
			if _count <= 0.0 and not _busy:
				_leave()


func _go() -> void:
	state = "mac"
	car.controls_enabled = true
	for r: Dictionary in rivals:
		(r.ai as DerbyAI).held = false
	Sfx.play("heist_bell", Vector3.INF, -6.0)
	Sfx.play("crowd_cheer", Vector3.INF, -8.0)
	site().cheer(1.0)
	game.hud.flash_big("ÇARPIŞ!", COLOR, 0.9)


func _play(delta: float) -> void:
	var t0 := _t
	_t += delta
	_idle += delta
	for limit: float in [RAGE_1, RAGE_2]:
		if t0 < limit and _t >= limit:
			game.hud.show_message("Seyirci sabırsız: çarpışmalar artık %s yaralıyor!" % ("daha çok" if limit == RAGE_1 else "iki kat"))
	_update_pickups(delta)
	for r: Dictionary in rivals:
		if not bool(r.out) and not alive(r.car):
			_knocked_out(r)
	objective = "%s  ·  rakip: %d  ·  bonus %s" % [String(LEAGUES[league][0]).to_upper(), left(), Economy.fmt(bonus)]
	if Input.is_action_just_pressed("cancel_mission"):
		finish("cekildi")
	elif left() == 0:
		finish("kazandi")
	elif not alive(car):
		finish("kaybetti")
	elif _idle > IDLE_OUT:
		finish("kacak")
	elif _idle > IDLE_WARN:
		objective = "KAÇAK DÖVÜŞME! %d sn içinde birine çarp" % ceili(IDLE_OUT - _idle)


func _knocked_out(r: Dictionary) -> void:
	r.out = true
	if is_instance_valid(r.label):
		r.label.visible = false
	site().cheer(0.8)
	Sfx.play("crowd_cheer", ArenaSite.CENTER + Vector3.UP * 3.0, 0.0, _rng.randf_range(0.95, 1.05), 30.0)
	var by: Array = _last_by.get((r.car as Node).get_instance_id(), [false, -99.0]) if is_instance_valid(r.car) else [false, -99.0]
	if bool(by[0]) and _t - float(by[1]) < 5.0:
		kills += 1
		var pay := 100 * (league + 1)
		bonus += pay
		game.stats["derbi_hurda"] = int(game.stats.get("derbi_hurda", 0)) + 1
		game.hud.show_message("%s hurdaya döndü! Bonus +%s" % [r.name, Economy.fmt(pay)])
	else:
		game.hud.show_message("%s hurdaya döndü." % r.name)
	_board()


func _board() -> void:
	site().board("SON %d ARAÇ" % (left() + 1) if left() > 0 else "ŞAMPİYON!")


func _rage() -> float:
	return 2.0 if _t > RAGE_2 else (1.4 if _t > RAGE_1 else 1.0)


## İki aracın çarpışması bir kez işlenir (ikisi de haber verir); hasar yaklaşma hızından ve vurulan
## yerden hesaplanır: burun 0.4, yan 1.6, arka 1.2.
func _on_crash(other: Node, dv: float, v: Vehicle) -> void:
	if state != "mac":
		return
	var o := other as Vehicle
	if o == null:
		_hurt(v, maxf(dv - 8.0, 0.0) * 0.9)
		return
	if not alive(v) or not alive(o):
		return
	var a := v.get_instance_id()
	var b := o.get_instance_id()
	var key := "%d:%d" % [mini(a, b), maxi(a, b)]
	if _t - float(_pair.get(key, -9.0)) < 0.35:
		return
	_pair[key] = _t
	var closing := (v._prev_vel - o._prev_vel).length()
	var d_v := damage(closing, v, o)
	var d_o := damage(closing, o, v)
	var with_me := v == car or o == car
	if with_me:
		_idle = 0.0
		var foe := o if v == car else v
		var dealt := d_o if v == car else d_v
		if dealt > 1.0:
			_last_by[foe.get_instance_id()] = [true, _t]
			bonus += roundi(dealt / 2.0) * 5
	else:
		if d_v > 1.0:
			_last_by[a] = [false, _t]
		if d_o > 1.0:
			_last_by[b] = [false, _t]
		if closing > 5.0:
			Sfx.play("crash" if closing > 11.0 else "crash_light", (v.global_position + o.global_position) * 0.5, -2.0, _rng.randf_range(0.9, 1.1), 12.0)
	_hurt(v, d_v)
	_hurt(o, d_o)
	for x: Vehicle in [v, o]:
		if x.ai is DerbyAI:
			(x.ai as DerbyAI).on_hit()
	var hard := maxf(d_v, d_o)
	site().cheer(hard / 60.0)
	if hard > 15.0 and _cheer_cd <= 0.0:
		_cheer_cd = 2.5
		Sfx.play("crowd_cheer", ArenaSite.CENTER + Vector3.UP * 3.0, -3.0, _rng.randf_range(0.92, 1.08), 26.0)


## v'nin o'dan aldığı hasar (dayanıklılık dahil, zırh hariç).
func damage(closing: float, v: Vehicle, o: Vehicle) -> float:
	var local := v.global_transform.affine_inverse() * o.global_position
	var ang := absf(atan2(local.x, -local.z))
	var where := 0.4 if ang < 0.7 else (1.2 if ang > 2.5 else 1.6)
	var heavy := clampf(sqrt(o.mass / v.mass), 0.7, 1.5)
	var k := 0.65
	for r: Dictionary in rivals:
		if r.car == v:
			k = float(r.k)
	return minf(maxf(closing - 3.5, 0.0) * 1.05 * where * heavy * v.durability * k * _rage(), HIT_CAP)


func _hurt(v: Vehicle, amount: float) -> void:
	if amount <= 0.0:
		return
	v.take_damage(amount)
	_relabel(v)


## Rakibin can çubuğunu yeniler.
func _relabel(v: Vehicle) -> void:
	for r: Dictionary in rivals:
		if r.car == v and is_instance_valid(r.label):
			((r.label.get_node("Can") as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("dolu", v.health / 100.0)


# ---------------------------------------------------------------- kutular

func _update_pickups(delta: float) -> void:
	_pick_t -= delta
	if _pick_t <= 0.0:
		_pick_t = PICKUP_EVERY
		if pickups.size() < 2:
			drop("tamir" if _rng.randf() < 0.6 else "nitro")
	for p: Dictionary in pickups.duplicate():
		var n: Node3D = p.node
		n.rotation.y += delta * 1.8
		n.position.y = 0.45 + 0.15 * sin(_t * 3.0)
		for v: Vehicle in fighters():
			if Vector2(v.global_position.x - n.global_position.x, v.global_position.z - n.global_position.z).length() < 2.7:
				_take(p, v)
				break


func drop(kind: String, at := Vector3.INF) -> void:
	if at == Vector3.INF:
		at = ArenaSite.CENTER + Vector3(_rng.randf_range(-22.0, 22.0), 0, _rng.randf_range(-14.0, 14.0))
	var n := ArenaSite.spawn(kind)
	n.position = at
	n.scale = Vector3.ONE * 1.25
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(n)
	var glow := WorldMarker.new()
	glow.color = Color(0.35, 1.0, 0.4) if kind == "tamir" else Color(0.3, 0.7, 1.0)
	glow.height = 7.0
	glow.radius = 0.7
	n.add_child(glow)
	pickups.append({"node": n, "kind": kind})


func _take(p: Dictionary, v: Vehicle) -> void:
	pickups.erase(p)
	(p.node as Node).queue_free()
	if p.kind == "tamir":
		v.health = minf(v.health + REPAIR, 100.0)
		_relabel(v)
	else:
		v.nitro = 1.0
	if v == car:
		Sfx.play("checkpoint", Vector3.INF, -3.0)
		game.hud.show_message("Tamir: +%d can" % roundi(REPAIR) if p.kind == "tamir" else "Nitro tüpü doldu.")


# ---------------------------------------------------------------- bitiş

func finish(why: String) -> void:
	if not active or state == "son":
		return
	last_end = why
	state = "son"
	_count = 3.4
	var place := left() + 1
	var st := game.stats
	var ok := is_instance_valid(car)
	for r: Dictionary in rivals:
		if is_instance_valid(r.ai):
			(r.ai as DerbyAI).held = true
	if why != "iptal":
		st["derbi"] = int(st.get("derbi", 0)) + 1
	var text := ""
	match why:
		"kazandi":
			var pay := _payout(league, _own) + bonus
			var first := league >= level
			level = maxi(level, league + 1)
			st["derbi_galibiyet"] = int(st.get("derbi_galibiyet", 0)) + 1
			st["derbi_kazanc"] = int(st.get("derbi_kazanc", 0)) + pay
			game.economy.add(pay)
			game.hud.show_big("SON ARAÇ SENSİN!", Color(1.0, 0.8, 0.25))
			Sfx.play("mission_pass")
			Sfx.play("applause", Vector3.INF, -4.0)
			Sfx.play("crowd_cheer", Vector3.INF, -3.0)
			site().cheer(1.0)
			text = "%s senin! +%s" % [LEAGUES[league][0], Economy.fmt(pay)]
			if first and level < LEAGUES.size():
				text += "  Açıldı: %s" % LEAGUES[level][0]
			elif first:
				text += "  Arenanın yeni kralı sensin!"
			game.life.fun(20.0)
		"kaybetti":
			var pay := bonus / 2 + (prize(league) / 4 if place == 2 else 0)
			game.economy.add(pay)
			st["derbi_kazanc"] = int(st.get("derbi_kazanc", 0)) + pay
			game.hud.show_big("ARACIN BİTTİ", Color(1.0, 0.35, 0.2))
			Sfx.play("mission_fail")
			text = "%d. oldun.%s" % [place, "  Teselli: +%s" % Economy.fmt(pay) if pay > 0 else ""]
		"kacak":
			game.hud.show_big("DİSKALİFİYE", Color(1.0, 0.35, 0.2))
			Sfx.play("mission_fail")
			text = "Çarpışmadan kaçtın, hakem seni sahadan attı."
		"cekildi":
			_count = 0.6
			text = "Maçtan çekildin."
	objective = "MAÇ BİTTİ"
	if ok:
		car.controls_enabled = false
	if text != "":
		game.hud.show_message(text)
	print("[derbi] bitti: %s, %.0f sn, yer %d, bonus %d, can %d" % [why, _t, place, bonus, roundi(car.health) if ok else 0])


func _leave() -> void:
	_busy = true
	await game.home.ui.fade(true)
	_busy = false
	if active:
		leave_now()
	game.home.ui.fade(false)


## Sahayı boşaltır; oyuncu kapının önünde kendi aracında ya da yaya olarak kalır.
func leave_now() -> void:
	if not active:
		return
	active = false
	state = ""
	objective = ""
	game.hud.hide_big()
	site().set_match(false)
	var mine := car
	var took: float = 0.0
	if is_instance_valid(mine):
		took = 100.0 - mine.health
	_clear()
	var out := Transform3D(Basis.IDENTITY, ArenaSite.MARKER + Vector3(0, 0.9, -1.0))  # yola bakar
	if is_instance_valid(mine) and game.player == mine:
		if _own:
			mine.health = clampf(_hp0 - took * 0.5, 15.0, 100.0)
			mine.damage_scale = 0.6
			mine.controls_enabled = true
			mine.place(out)
			game._set_target(mine)
		else:
			game.sfx.horn_player.stop()
			game._release_control()
			game.abandoned.erase(mine)
			mine.queue_free()
			if is_instance_valid(_parked) and not _parked.is_destroyed:
				_parked.protected = false
				game._take_control(_parked)
			else:
				game._spawn_walker(ArenaSite.MARKER + Vector3(1.6, 0.1, 0), game._walker_health)
	elif is_instance_valid(_parked):
		_parked.protected = false
	_parked = null
	car = null
	if last_end == "kazandi":
		game.saves.autosave.call_deferred()


func _clear() -> void:
	for p: Dictionary in pickups:
		if is_instance_valid(p.node):
			p.node.queue_free()
	pickups.clear()
	for r: Dictionary in rivals:
		if is_instance_valid(r.car):
			r.car.queue_free()
	rivals.clear()
	if is_instance_valid(car):
		_disarm(car)
		car.min_health = 0.0
		if _lent:
			car.mods.erase("nitro")
	_lent = false


func blips() -> Array:
	if not active:
		return [[ArenaSite.MARKER, COLOR, 7.0, false]]
	var out: Array = []
	for r: Dictionary in rivals:
		if alive(r.car):
			out.append([r.car.global_position, Color(1.0, 0.3, 0.25), 7.0, false])
	for p: Dictionary in pickups:
		out.append([p.node.global_position, Color(0.35, 1.0, 0.4) if p.kind == "tamir" else Color(0.3, 0.7, 1.0), 5.0, false])
	return out
