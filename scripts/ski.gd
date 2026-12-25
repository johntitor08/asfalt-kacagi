class_name Ski
extends Node3D
## Kayak merkezi (Karçam): takım kayak evinden alınır, G ile takılır ve çıkarılır, telesiyejle zirveye çıkılır.
##  - Serbest iniş: dağın her yerinde; hareketler puan verir.
##  - SLALOM: 20 kapı, kaçırılan her kapı +3 sn. STİL: rampalarda yapılan hareketlerin toplam puanı.
##    İkisinde de bronz, gümüş, altın madalya. ÇIĞ: zirveden kopan çığdan önce dibe var.
## Kayma hareketi OnFoot'ta, dağ ve pist SkiSite'tadır.

const COLOR := Color(0.55, 0.85, 1.0)
const NAMES := ["Kayak", "Snowboard"]
const COST := [600, 900]
const SLALOM := [50.0, 55.0, 64.0]        # altın, gümüş, bronz (sn)
const STYLE := [3600, 2000, 900]          # altın, gümüş, bronz (puan)
const PRIZE := [2500, 1200, 500]
const AGAIN := 150                        # madalyayı yineleyen
const MISS := 3.0
const ESCAPE := [2000, 700]               # ilk kurtuluş, sonrakiler
const MEDALS := ["ALTIN", "GÜMÜŞ", "BRONZ"]
const MEDAL_COL := [Color(1.0, 0.82, 0.25), Color(0.82, 0.88, 0.95), Color(0.9, 0.58, 0.32)]
const MODES := ["slalom", "stil", "cig"]
const SKIERS := 4

var game: Game
var poyraz: Poyraz
var site: SkiSite
var lift: SkiLift
var slide: Avalanche
var prompt := ""
var owned: Array = [false, false]
var kind := 0
var on := false                  # takım ayakta (düşünce de kalır)
var mode := ""                   # "" serbest
var count := 0.0                 # geri sayım
var time := 0.0
var next_gate := 0
var missed := 0
var points := 0
var tricks := 0
var best := {"slalom": 0.0, "stil": 0}
var medal := {"slalom": 3, "stil": 3}   # 0 altın .. 2 bronz, 3 yok
var last_trick := ""             # testler için
var escapes := 0
var marks: Array[WorldMarker] = []
var _shop: Array[WorldMarker] = []
var _swap: WorldMarker
var _gate_mark: WorldMarker
var _w: OnFoot
var _told := false
var _pop := ""                   # hareketin adı (göstergede)
var _pop_t := 0.0
var _slow_t := 0.0
var _layer: CanvasLayer
var _gauge: Gauge
var _white: ColorRect
var _wind: AudioStreamPlayer
var _carve: AudioStreamPlayer
var _spray: CPUParticles3D
var _trail: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _track: Array = []           # [sol, sağ, normal] izler; null: kopuk
var _npc: Array = []


func _ready() -> void:
	site = game.city.ski_site
	slide = Avalanche.new()
	slide.ski = self
	add_child(slide)
	lift = SkiLift.new()
	lift.game = game
	lift.ski = self
	add_child(lift)
	for k in 2:
		_shop.append(_mark(NAMES[k].to_upper(), shop_at(k), 5.0))
	_shop[1].label = "SNOWBOARD"
	for k in 3:
		marks.append(_mark(["SLALOM", "STİL", "ÇIĞ"][k], start_at(k), 7.0))
	_swap = _mark("", SkiSite.rack_top() + Vector3(0, 0, -1.6), 0.6)
	_gate_mark = WorldMarker.new()
	_gate_mark.color = Color(1.0, 0.85, 0.2)
	_gate_mark.height = 9.0
	_gate_mark.radius = 0.5
	add_child(_gate_mark)
	_gate_mark.visible = false
	_layer = CanvasLayer.new()
	_layer.layer = 3
	add_child(_layer)
	_white = ColorRect.new()
	_white.color = Color(1, 1, 1, 0)
	_white.set_anchors_preset(Control.PRESET_FULL_RECT)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_white)
	_gauge = Gauge.new()
	_gauge.s = self
	_gauge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_gauge)
	_make_fx()
	_make_skiers()


func _mark(text: String, p: Vector3, h: float) -> WorldMarker:
	var m := WorldMarker.new()
	m.color = COLOR
	m.height = h
	m.radius = 0.65
	m.label_size = 0.013
	m.label = text
	m.position = p
	add_child(m)
	return m


static func shop_at(k: int) -> Vector3:
	return SkiSite.LODGE + Vector3(-11.0, 0.06, -4.6 if k == 0 else 4.6)


static func start_at(k: int) -> Vector3:
	var p := SkiSite.at(0.0, -5.0 + 5.0 * k)
	p.z += 4.0
	p.y = Lands.hill_y(p.x, p.z) + 0.06
	return p


func _loop_player(sound: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "SFX"
	p.volume_db = -60.0
	if Sfx.inst != null and Sfx.inst.lib.has(sound):
		p.stream = Sfx.inst.lib[sound][0]
	add_child(p)
	return p


func _make_fx() -> void:
	_wind = _loop_player("ski_wind")
	_carve = _loop_player("ski_slide")
	_spray = CPUParticles3D.new()
	_spray.amount = 70
	_spray.lifetime = 0.7
	_spray.local_coords = false
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_spray.emission_sphere_radius = 0.35
	_spray.spread = 28.0
	_spray.initial_velocity_min = 2.0
	_spray.initial_velocity_max = 5.5
	_spray.gravity = Vector3(0, -7.0, 0)
	_spray.scale_amount_min = 0.4
	_spray.scale_amount_max = 1.3
	_spray.mesh = Dive._dot(0.5, Color(0.96, 0.98, 1.0, 0.75))
	_spray.emitting = false
	_spray.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_spray)
	_trail_mesh = ImmediateMesh.new()
	_trail = MeshInstance3D.new()
	_trail.mesh = _trail_mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.58, 0.72) if WebPort.compat() else Color(0.66, 0.75, 0.9)
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail.material_override = m
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_trail)


# ---------------------------------------------------------------- takım

func rider() -> OnFoot:
	return _w if OnFoot.on_skis(_w) and not _w.is_destroyed else null


func has_gear() -> bool:
	return owned.has(true)


func put_on(k := -1) -> bool:
	if k >= 0:
		kind = k
	if not owned[kind]:
		kind = owned.find(true)
	if kind < 0:
		kind = 0
		return false
	if not is_instance_valid(_w) or _w.is_down or _w.swimming or _w.sky or _w.in_car_anim():
		return false
	on = true
	_w.start_ski(kind)
	if not _w.ski_landed.is_connected(_landed):
		_w.ski_landed.connect(_landed)
		_w.ski_fell.connect(_fell)
	Sfx.play("ski_clip", _w.global_position, -2.0, 1.0, 5.0)
	if not _told:
		_told = true
		game.hud.show_message("A/D: dön, W: çömel, S: frenle, Boşluk: zıpla. Havada A/D döndürür, W/S takla attırır, Shift tutar.")
	return true


func take_off() -> void:
	on = false
	if is_instance_valid(_w) and _w.skiing:
		_w.end_ski()


func buy(k: int) -> bool:
	if owned[k]:
		return false
	if not poyraz.pay(COST[k]):
		return false
	owned[k] = true
	kind = k
	Sfx.play("money", Vector3.INF, -4.0)
	game.hud.show_message("%s takımı senin. G ile tak, telesiyejle zirveye çık." % NAMES[k])
	game.saves.autosave()
	print("[kayak] takim %d" % k)
	return true


func at_top() -> void:
	if has_gear():
		put_on()


func flash() -> void:
	_white.color.a = 1.0
	create_tween().tween_property(_white, "color:a", 0.0, 0.6)


# ---------------------------------------------------------------- yarışlar

func begin(m: String) -> bool:
	if not has_gear():
		game.hud.show_message("Önce dağın dibindeki kayak evinden takım al.")
		return false
	if rider() == null and not put_on():
		return false
	mode = m
	count = 3.0
	time = 0.0
	next_gate = 0
	missed = 0
	points = 0
	tricks = 0
	_slow_t = 0.0
	var p := SkiSite.at(0.0, 0.0)
	_w.global_position = p
	_w.velocity = Vector3.ZERO
	_w.start_ski(kind)
	var d := SkiSite.down_dir(p.z)
	_w.ski_face(atan2(-d.x, -d.z))
	_w.ski_lock = true
	_w.reset_physics_interpolation()
	_track.clear()
	game.camera.yaw = _w.ski_heading()
	game.camera._mouse_idle = 10.0
	slide.clear()
	if m == "cig":
		slide.level = escapes
		slide.start()
		count = 1.6
		game.camera.add_shake(1.2)
		game.hud.flash_big("ÇIĞ KOPTU! KAÇ!", Color(1.0, 0.45, 0.35), 1.8)
	elif m == "slalom":
		game.hud.show_message("Bayrakların arasından geç: kırmızılar sağda, maviler solda. Kaçırılan kapı +%d sn. R: baştan" % int(MISS))
	else:
		game.hud.show_message("Rampalardan atla, dön, takla at. Aynı atlayışta ne kadar çok, o kadar puan. R: baştan")
	print("[kayak] basladi: %s" % m)
	return true


func cancel(why: String) -> void:
	if mode == "":
		return
	mode = ""
	count = 0.0
	slide.stop()
	if is_instance_valid(_w):
		_w.ski_lock = false
	if why != "":
		game.hud.show_message(why)


func rank(m: String, v: float) -> int:
	for k in 3:
		if (m == "slalom" and v <= float(SLALOM[k])) or (m == "stil" and v >= float(STYLE[k])):
			return k
	return 3


func _finish() -> void:
	var m := mode
	mode = ""
	game.stats["kayak_inis"] = int(game.stats.get("kayak_inis", 0)) + 1
	game.life.fun(15.0)
	if m == "cig":
		slide.stop()
		var pay: int = ESCAPE[0 if escapes == 0 else 1]
		escapes += 1
		_earn(pay)
		game.stats["cig"] = escapes
		game.hud.flash_big("KURTULDUN: +%s" % Economy.fmt(pay), COLOR, 2.2)
		Sfx.play("mission_pass", Vector3.INF, -3.0)
		print("[kayak] cigdan kurtuldu %d" % escapes)
		game.saves.autosave()
		return
	var v := time + missed * MISS if m == "slalom" else float(points)
	var r := rank(m, v)
	var old: int = medal[m]
	var record: bool = float(best[m]) == 0.0 or (v < float(best[m]) if m == "slalom" else v > float(best[m]))
	if record:
		best[m] = snappedf(v, 0.01) if m == "slalom" else int(v)
	var pay := 0
	if r < old:
		for k in range(r, old):
			pay += PRIZE[k] if k < 3 else 0
		medal[m] = r
	elif r < 3:
		pay = AGAIN
	if pay > 0:
		_earn(pay)
	game.stats["kayak_altin"] = medal.values().count(0)
	var txt := secs(v) if m == "slalom" else "%s puan" % num(int(v))
	if r < 3:
		game.hud.flash_big("%s MADALYA   %s" % [MEDALS[r], txt], MEDAL_COL[r], 2.6)
		Sfx.play("mission_pass", Vector3.INF, -3.0)
	else:
		game.hud.flash_big(txt, Ui.BOYA, 2.2)
	var goal := ""
	if r > 0:
		var k := mini(r, 3) - 1
		goal = "   %s için: %s" % [MEDALS[k].to_lower().capitalize(), secs(SLALOM[k]) if m == "slalom" else "%s puan" % num(STYLE[k])]
	game.hud.show_message("%s%s%s%s" % ["Yeni rekor! " if record else "", "%d kapı kaçtı (+%d sn). " % [missed, missed * int(MISS)] if missed > 0 else "", "+%s" % Economy.fmt(pay) if pay > 0 else "", goal])
	print("[kayak] bitti %s %.2f madalya %d" % [m, v, r])
	game.saves.autosave()


static func secs(t: float) -> String:
	return ("%.2f sn" % t).replace(".", ",")


static func num(n: int) -> String:
	return Economy.fmt(n).trim_prefix("$")


func _earn(n: int) -> void:
	game.economy.add(n)
	game.stats["kayak_kazanc"] = int(game.stats.get("kayak_kazanc", 0)) + n


## Çığın altında kaldı: kurtarma ekibi dibe indirir.
func buried() -> void:
	print("[kayak] cig yetisti")
	mode = ""
	slide.stop()
	_white.color.a = 1.0
	create_tween().tween_property(_white, "color:a", 0.0, 2.2).set_delay(0.7)
	Sfx.play("ski_fall", Vector3.INF, 2.0, 0.6)
	_w.health = maxf(_w.health - 30.0, minf(_w.health, 15.0))
	game.hud.damage_flash(30.0)
	take_off()
	_w.velocity = Vector3.ZERO
	_w.global_position = SkiSite.LODGE + Vector3(-14.0, 0.2, 0.0)
	_w.reset_physics_interpolation()
	game.hud.flash_big("ÇIĞ ALTINDA KALDIN", Color(0.75, 0.88, 1.0), 2.4)
	game.hud.show_message("Kurtarma ekibi seni kardan çıkarıp kayak evine getirdi.")


# ---------------------------------------------------------------- hareketler

func _landed(i: Dictionary) -> void:
	var air: float = i.time
	Sfx.play("ski_land", _w.global_position, clampf(float(i.slam) - 7.0, -10.0, 2.0), randf_range(0.9, 1.1), 7.0)
	game.camera.add_shake(clampf(float(i.slam) * 0.05, 0.0, 0.5))
	_puff(_w.global_position, 14)
	if air < 0.45:
		return
	var names: Array = []
	var pts := 60.0 * air
	var turns := roundi(absf(float(i.spin)) / PI)
	var flips := roundi(absf(float(i.flip)) / TAU)
	if flips > 0:
		names.append(("" if flips == 1 else "%d× " % flips) + ("ters takla" if float(i.flip) > 0.0 else "ön takla"))
		pts += 380.0 * flips * (1.0 + 0.4 * (flips - 1))
	if turns > 0:
		names.append("%d derece" % (turns * 180))
		pts += 130.0 * turns * (1.0 + 0.2 * (turns - 1))
	if float(i.grab) > 0.3:
		names.append("tutuş")
		pts += 150.0 * minf(float(i.grab), 1.6)
	if names.size() > 1:
		pts *= 1.0 + 0.35 * (names.size() - 1)
	if i.clean:
		pts *= 1.15
	if names.is_empty():
		if air < 0.9:
			return
		names.append("atlayış")
	var n := roundi(pts / 10.0) * 10
	last_trick = " + ".join(names)
	points += n
	tricks += 1
	game.stats["kayak_numara"] = int(game.stats.get("kayak_numara", 0)) + (1 if turns + flips > 0 else 0)
	if n > int(game.stats.get("kayak_en_numara", 0)):
		game.stats["kayak_en_numara"] = n
	_pop = "%s   +%s" % [last_trick.to_upper().replace("I", "I"), num(n)]
	_pop_t = 2.2
	Sfx.play("checkpoint", Vector3.INF, -9.0, 1.0 + minf(n / 2500.0, 0.6))


func _fell(speed: float) -> void:
	Sfx.play("ski_fall", _w.global_position, 0.0, randf_range(0.9, 1.1), 9.0)
	game.camera.add_shake(clampf(speed * 0.04, 0.2, 1.0))
	_puff(_w.global_position, 36)
	_pop = "DÜŞTÜN"
	_pop_t = 1.4
	_track.append(null)
	game.stats["kayak_dusme"] = int(game.stats.get("kayak_dusme", 0)) + 1


func _puff(at: Vector3, n: int) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = n
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -7.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6
	p.mesh = _spray.mesh
	p.position = at + Vector3.UP * 0.2
	add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


# ---------------------------------------------------------------- döngü

func _physics_process(delta: float) -> void:
	prompt = lift.prompt
	_w = game.walker if is_instance_valid(game.walker) else null
	if _w == null:
		on = false
		cancel("")
		return
	if on and not _w.skiing and not lift.riding:   # araca bindi, ışınlandı: takım çıkar
		on = false
	if game.game_state != "play":
		return
	if not _w.skiing:
		cancel("Takımı çıkardın, iniş yarım kaldı.")
		_on_foot()
		return
	if _w.swimming or _w.is_destroyed:
		take_off()
		cancel("")
		return
	var speed := _w.ski_speed()
	game.stats["kayak_km"] = float(game.stats.get("kayak_km", 0.0)) + (speed * delta / 1000.0 if speed > 2.0 else 0.0)
	if mode == "":
		_free(speed)
	else:
		_race(delta)


func _on_foot() -> void:
	if poyraz.busy() or _w.is_down or _w.in_car_anim():
		return
	if prompt == "":
		_stands()
	if prompt == "" and has_gear() and SkiSite.snowy(_w.global_position) and _w.is_on_floor():
		prompt = "G: %s tak" % ("Kayakları" if kind == 0 else "Snowboard'u")
		if Input.is_action_just_pressed("vigilante"):
			put_on()


func _free(speed: float) -> void:
	_slow_t = _slow_t + get_physics_process_delta_time() if speed < 0.6 and not SkiSite.snowy(_w.global_position) else 0.0
	if _slow_t > 0.8 and not _w.is_down:      # kar bitti: takım kendiliğinden çıkar
		_slow_t = 0.0
		take_off()
		return
	if speed < 4.0 and not _w.ski_air and not _w.is_down:
		_stands()
		if prompt == "":
			prompt = "G: Takımı çıkar"
		if Input.is_action_just_pressed("vigilante"):
			take_off()


## Dükkân, raf ve çıkış işaretleri.
func _stands() -> void:
	for k in 2:
		if poyraz.on_foot_near(_shop[k].global_position, 2.4) == null:
			continue
		if not owned[k]:
			prompt = "E: %s takımı al (%s)" % [NAMES[k], Economy.fmt(COST[k])]
			if poyraz.pressed():
				buy(k)
		elif kind != k:
			prompt = "E: %s kullan" % NAMES[k]
			if poyraz.pressed():
				_switch(k)
		return
	if owned[0] and owned[1] and poyraz.on_foot_near(_swap.global_position, 2.4) != null:
		prompt = "E: %s geç" % ("Snowboard'a" if kind == 0 else "Kayağa")
		if poyraz.pressed():
			_switch(1 - kind)
		return
	for k in 3:
		if poyraz.on_foot_near(marks[k].global_position, 2.3) == null:
			continue
		prompt = _offer(k)
		if poyraz.pressed():
			begin(MODES[k])
		return


func _offer(k: int) -> String:
	var m: String = MODES[k]
	if m == "cig":
		return "E: Çığdan kaç (%s)" % Economy.fmt(ESCAPE[0 if escapes == 0 else 1])
	var r: int = medal[m]
	var goal := r - 1 if r > 0 else 0
	var aim := secs(SLALOM[goal]) if m == "slalom" else "%s puan" % num(STYLE[goal])
	return "E: %s   ·   %s: %s" % ["Slalom" if m == "slalom" else "Stil inişi", MEDALS[goal].to_lower().capitalize(), aim]


func _switch(k: int) -> void:
	var worn := _w.skiing
	kind = k
	if worn:
		_w.end_ski()
		put_on(k)
	else:
		Sfx.play("ski_clip", _w.global_position, -2.0, 1.0, 5.0)
	game.hud.show_message("%s seçildi." % NAMES[k])


func _race(delta: float) -> void:
	if Input.is_action_just_pressed("cancel_mission"):
		cancel("İnişi bıraktın.")
		return
	if mode != "cig" and Input.is_action_just_pressed("reset_car"):
		begin(mode)
		return
	if count > 0.0:
		var b := ceili(count)
		count -= delta
		if mode != "cig" and (ceili(count) != b or count + delta >= 3.0):
			var go := count <= 0.0
			game.hud.flash_big("BAŞLA!" if go else str(ceili(count)), Ui.SARI, 0.8)
			Sfx.play("checkpoint", Vector3.INF, -4.0, 1.5 if go else 1.0)
		if count <= 0.0:
			_w.ski_lock = false
			_w.velocity = SkiSite.down_dir(_w.global_position.z) * 4.0    # çıkıştan kendini iter
		return
	time += delta
	var p := _w.global_position
	if SkiSite.off(p.x, p.z) > 85.0:
		cancel("Pistten çok uzaklaştın.")
		return
	if mode == "slalom":
		_gates(p)
	elif mode == "cig":
		slide.step(delta, p)
		var gap := slide.lead(p)
		game.camera.add_shake(0.5 * smoothstep(55.0, 5.0, gap))
		if gap < 0.0:
			buried()
			return
	if p.z < SkiSite.END_Z and not _w.ski_air:
		_finish()
		return
	_slow_t = _slow_t + delta if _w.ski_speed() < 1.0 else 0.0
	if _slow_t > 25.0 or time > 240.0:
		cancel("İniş iptal oldu.")


func _gates(p: Vector3) -> void:
	while next_gate < SkiSite.GATES:
		var g := SkiSite.gate(next_gate)
		var d := SkiSite.down_dir(g.z)
		var to := p - g
		if to.dot(d) < 0.0:
			return
		next_gate += 1
		if absf(to.dot(d.cross(Vector3.UP))) < 3.1:
			Sfx.play("checkpoint", Vector3.INF, -8.0, 1.0 + 0.02 * next_gate)
		else:
			missed += 1
			Sfx.play("bite", Vector3.INF, -6.0, 0.7)
			_pop = "KAPI KAÇTI   +%d SN" % int(MISS)
			_pop_t = 1.3


func _process(delta: float) -> void:
	_pop_t = maxf(_pop_t - delta, 0.0)
	var r := rider()
	var playing := game.game_state == "play"
	_layer.visible = game.hud.visible and playing
	_gauge.visible = r != null
	if r != null:
		_gauge.queue_redraw()
	var gate_on := mode == "slalom" and next_gate < SkiSite.GATES
	_gate_mark.visible = gate_on
	if gate_on:
		_gate_mark.global_position = SkiSite.gate(next_gate)
	for m in marks:
		m.visible = mode == ""
	_noise(delta, r if playing else null)
	_leave_track(r)
	_ski_down(delta)


func _noise(delta: float, r: OnFoot) -> void:
	var v := r.ski_speed() if r != null and not r.is_down else 0.0
	var wind := lerpf(-60.0, -9.0, sqrt(smoothstep(2.0, 28.0, v)))
	var edge := 0.0 if r == null or r.ski_air else smoothstep(1.0, 12.0, v) * (0.35 + 0.65 * maxf(absf(r.ski_edge), r.ski_brake))
	for a: Array in [[_wind, wind, 0.8 + v * 0.018], [_carve, lerpf(-60.0, -6.0, sqrt(edge)), 0.75 + v * 0.016]]:
		var pl: AudioStreamPlayer = a[0]
		pl.volume_db = lerpf(pl.volume_db, a[1], 1.0 - exp(-delta * 10.0))
		pl.pitch_scale = a[2]
		if pl.stream != null and pl.playing != (pl.volume_db > -50.0):
			if pl.playing:
				pl.stop()
			else:
				pl.play()
	var hard := maxf(absf(r.ski_edge) * 1.2 - 0.25, r.ski_brake) if r != null and not r.ski_air and not r.is_down else 0.0
	_spray.emitting = hard > 0.15 and v > 5.0
	if _spray.emitting:
		var f := Vector3.FORWARD.rotated(Vector3.UP, r.ski_heading())
		_spray.global_position = r.get_global_transform_interpolated().origin + Vector3.UP * 0.1
		_spray.direction = (f.cross(Vector3.UP) * signf(r.ski_edge) * absf(r.ski_edge) + f * r.ski_brake + Vector3.UP * 0.7).normalized()
		_spray.speed_scale = 1.0


## Karda bırakılan iz: son 220 adım.
func _leave_track(r: OnFoot) -> void:
	var moved := false
	if r != null and not r.ski_air and not r.is_down and SkiSite.snowy(r.global_position):
		var p := r.global_position
		var last: Variant = _track.back() if not _track.is_empty() else null
		if last == null or p.distance_to(last[0]) > 0.7:
			if last != null and p.distance_to(last[0]) > 6.0:
				_track.append(null)
			var s := Vector3.FORWARD.rotated(Vector3.UP, r.ski_heading()).cross(Vector3.UP)
			_track.append([p + r._ski_n * 0.025, s])
			moved = true
	elif not _track.is_empty() and _track.back() != null:
		_track.append(null)
	while _track.size() > 220:
		_track.pop_front()
		moved = true
	if not moved:
		return
	_trail_mesh.clear_surfaces()
	var lanes: Array = [[-0.115, 0.05], [0.115, 0.05]] if kind == 0 else [[0.0, 0.12]]
	var any := false
	for k in range(1, _track.size()):
		if _track[k] == null or _track[k - 1] == null:
			continue
		if not any:
			any = true
			_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var a: Array = _track[k - 1]
		var b: Array = _track[k]
		for l: Array in lanes:
			var a0: Vector3 = a[0] + a[1] * (float(l[0]) - float(l[1]))
			var a1: Vector3 = a[0] + a[1] * (float(l[0]) + float(l[1]))
			var b0: Vector3 = b[0] + b[1] * (float(l[0]) - float(l[1]))
			var b1: Vector3 = b[0] + b[1] * (float(l[0]) + float(l[1]))
			for q: Vector3 in [a0, b0, b1, a0, b1, a1]:
				_trail_mesh.surface_set_normal(Vector3.UP)
				_trail_mesh.surface_add_vertex(q)
	if any:
		_trail_mesh.surface_end()


# ---------------------------------------------------------------- pistteki diğer kayakçılar

func _make_skiers() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 311
	for k in SKIERS:
		var m := HumanModel.new()
		m.randomize_look(r)
		m.build_model()
		m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(m)
		var b := k % 2
		for s: float in ([0.0] if b == 1 else [-1.0, 1.0]):
			var n := SkiSite.spawn("snowboard" if b == 1 else "kayak")
			n.position.x = s * 0.115
			m.add_child(n)
		_npc.append({"m": m, "run": SkiSite.RUN * k / SKIERS, "v": r.randf_range(9.0, 12.5), "w": r.randf_range(5.0, 9.0), "ph": r.randf() * TAU, "side": r.randf_range(-6.0, 6.0), "board": b == 1})


func _ski_down(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	for n: Dictionary in _npc:
		n.run = fposmod(float(n.run) + float(n.v) * delta, SkiSite.RUN + 90.0)
		var m: HumanModel = n.m
		var p := _npc_at(n, n.run)
		var show := float(n.run) < SkiSite.RUN - 4.0 and mode == "" and not slide.visible and cam != null and cam.global_position.distance_to(p) < 260.0
		m.visible = show
		if not show:
			continue
		var q := _npc_at(n, float(n.run) + 0.8)
		var d := q - p
		var up := SkiSite.normal(p.x, p.z)
		d = (d - up * d.dot(up)).normalized()
		var lean := cos(float(n.run) * 0.11 + float(n.ph) + PI * 0.5) * 0.42
		m.transform = Transform3D(Basis(d.cross(up), up, -d) * Basis(Vector3.BACK, lean), p)
		m.cling_pose("board" if n.board else "ski", Vector2(lean, 0.0), n.v)
		m.walk_pose(0.0, 0.0)


func _npc_at(n: Dictionary, run: float) -> Vector3:
	return SkiSite.at(clampf(run / SkiSite.RUN, 0.0, 1.0), float(n.side) + sin(run * 0.11 + float(n.ph)) * float(n.w))


# ---------------------------------------------------------------- kayıt, harita

func get_state() -> Dictionary:
	return {"takim": owned.duplicate(), "tur": kind, "rekor": best.duplicate(), "madalya": medal.duplicate(), "cig": escapes, "tanitim": _told}


func set_state(d: Dictionary) -> void:
	var o: Array = d.get("takim", [])
	owned = [o.size() > 0 and bool(o[0]), o.size() > 1 and bool(o[1])]
	kind = clampi(int(d.get("tur", 0)), 0, 1)
	var b: Dictionary = d.get("rekor", {})
	best = {"slalom": maxf(float(b.get("slalom", 0.0)), 0.0), "stil": maxi(int(b.get("stil", 0)), 0)}
	var m: Dictionary = d.get("madalya", {})
	medal = {"slalom": clampi(int(m.get("slalom", 3)), 0, 3), "stil": clampi(int(m.get("stil", 3)), 0, 3)}
	escapes = maxi(int(d.get("cig", 0)), 0)
	_told = bool(d.get("tanitim", false))


func reset() -> void:
	on = false
	mode = ""
	count = 0.0
	_pop_t = 0.0
	_white.color.a = 0.0
	_track.clear()
	_trail_mesh.clear_surfaces()
	slide.clear()
	lift.reset()
	set_state({})


func blips() -> Array:
	var out := [[lift.marker.global_position, COLOR, 6.5, false]]
	var me := game.current_target()
	if is_instance_valid(me) and me.global_position.distance_to(marks[1].global_position) < 160.0:
		for m in marks:
			out.append([m.global_position, COLOR, 5.0, false])
	if is_instance_valid(me) and me.global_position.distance_to(SkiSite.LODGE) < 200.0:
		for m in _shop:
			out.append([m.global_position, Color(1.0, 0.75, 0.4), 5.0, false])
	return out


## Hız, süre, puan ve çığın uzaklığı.
class Gauge extends Control:
	var s: Ski

	func _draw() -> void:
		var r := s.rider() if s != null else null
		if r == null:
			return
		var w := 380.0
		var o := Vector2((size.x - w) * 0.5, size.y - 176.0)
		draw_rect(Rect2(o, Vector2(w, 72)), Color(Ui.ASFALT, 0.82))
		draw_rect(Rect2(o, Vector2(5, 72)), Ski.COLOR)
		var kmh := "%d" % roundi(r.velocity.length() * 3.6)
		Ui.draw(self, Ui.DAR, o + Vector2(20, 42), kmh, 36, Ui.BOYA)
		Ui.draw(self, Ui.DAR, o + Vector2(24 + Ui.text_w(Ui.DAR, kmh, 36), 42), "km/sa", 17, Color(Ui.BOYA, 0.7))
		var big := ""
		var small := ""
		var fill := clampf(r.velocity.length() / 32.0, 0.0, 1.0)
		var col := Ski.COLOR
		match s.mode:
			"slalom":
				big = "%d:%05.2f" % [int(s.time) / 60, fmod(s.time, 60.0)]
				small = "Kapı %d/%d%s" % [s.next_gate, SkiSite.GATES, "   +%d sn" % (s.missed * int(Ski.MISS)) if s.missed > 0 else ""]
			"stil":
				big = Ski.num(s.points)
				small = "%d hareket" % s.tricks
			"cig":
				var gap := maxf(s.slide.lead(r.global_position), 0.0)
				big = "%d m" % roundi(gap)
				small = "ÇIĞ ARKANDA"
				fill = clampf(gap / 80.0, 0.0, 1.0)
				col = Ui.KIRMIZI if gap < 25.0 else Ui.SARI
			_:
				big = Ski.NAMES[s.kind]
				small = "Eğim %d°" % roundi(rad_to_deg(SkiSite.fall(r.global_position)))
		Ui.draw(self, Ui.DAR, o + Vector2(w - 18.0 - Ui.text_w(Ui.DAR, big, 32), 40), big, 32, col if s.mode == "cig" else Ui.BOYA)
		Ui.draw(self, Ui.DAR, o + Vector2((w - Ui.text_w(Ui.DAR, small, 17)) * 0.5, 40), small, 17, Color(Ui.BOYA, 0.78))
		var bar := Rect2(o + Vector2(20, 54), Vector2(w - 38, 8))
		draw_rect(bar, Color(1, 1, 1, 0.14))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * fill, bar.size.y)), col)
		if s._pop_t > 0.0:
			var a := clampf(s._pop_t * 2.5, 0.0, 1.0)
			var f := 34
			Ui.draw(self, Ui.DAR, Vector2((size.x - Ui.text_w(Ui.DAR, s._pop, f)) * 0.5, size.y * 0.33), s._pop, f, Color(Ui.KIRMIZI if s._pop.begins_with("DÜŞ") or s._pop.begins_with("KAPI") else Ui.SARI, a), 9)
