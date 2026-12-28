extends Node
## --online-test: sunucu, oyunun kendisi ve sanal oyuncular aynı süreçte, gerçek WebSocket üzerinden.
## Katılma, ad çakışması, uzak araç / yaya, yumuşatma, hayalet, çarpışma, sohbet, saat ve hava,
## duraklatma, bozuk paket, sürüm reddi, şehir kodu, dolu şehir, ayrılma ve kopma.
## --online-shot: ayrıca uzak oyuncu, sohbet, liste, harita ve menü görüntüleri.

const PORT := 17860
const URL := "ws://127.0.0.1:17860"

var game: Game
var shot_mode := false
var _fails := 0
var _server: Node
var _boxes: Array[Node] = []
var _movers: Array = []       # [istemci, Callable() -> Dictionary]
var _send_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[online] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


## Koşul sağlanana dek (en çok t sn) bekler.
func _until(t: float, cond: Callable) -> bool:
	var end := Time.get_ticks_msec() + int(t * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


func _shot(shot_name: String) -> void:
	if not shot_mode:
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://online_shot_%s.png" % shot_name))
	print("[online] goruntu: %s" % shot_name)


## Aynı süreçte ikinci bir ağ ucu: kendi MultiplayerAPI'si olan kutunun içinde "Net" adlı düğüm.
func _endpoint(box_name: String) -> Node:
	var box := Node.new()
	box.name = box_name
	box.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(box)
	get_tree().set_multiplayer(SceneMultiplayer.new(), box.get_path())
	var n: Node = load("res://scripts/net.gd").new()
	n.name = "Net"
	box.add_child(n)
	_boxes.append(box)
	return n


func _client(box_name: String, player_name: String, code := "") -> Node:
	var n := _endpoint(box_name)
	n.call("connect_to", URL, player_name, code)
	await _until(5.0, func() -> bool: return n.call("in_city"))
	return n


func _physics_process(delta: float) -> void:
	_send_t -= delta
	if _send_t > 0.0:
		return
	_send_t += 1.0 / 15.0
	for m: Array in _movers:
		if is_instance_valid(m[0]):
			(m[0] as Node).call("send_state", NetState.pack((m[1] as Callable).call()))


func _state(car: bool, pos: Vector3, extra := {}) -> Dictionary:
	var s := {"car": car, "type": "sedan", "flags": 0, "t": Time.get_ticks_msec(), "color": Color(0.1, 0.6, 0.9), "pos": pos,
		"rot": Quaternion.IDENTITY, "vel": Vector3.ZERO, "steer": 0.0, "health": 100.0, "weapon": -1, "shots": 0}
	s.merge(extra, true)
	return s


func _circle(centre: Vector3, r: float, speed: float, vtype: String, t_ms := -1) -> Dictionary:
	var t := (Time.get_ticks_msec() if t_ms < 0 else t_ms) / 1000.0
	var a := t * speed / r
	var dir := Vector3(-sin(a), 0, cos(a))
	return _state(true, centre + Vector3(cos(a), 0, sin(a)) * r, {"type": vtype, "vel": dir * speed,
		"rot": Basis.looking_at(dir).get_rotation_quaternion()})


func _run() -> void:
	await _wait(1.5)
	_packets()
	_server = _endpoint("Sunucu")
	_check(_server.call("start_server", PORT) == OK, "sunucu acildi")
	# --- katılma
	var joined := [0]
	Net.joined.connect(func(_i: Dictionary) -> void: joined[0] += 1)
	game.enter_menu()
	Net.connect_to(URL, "Deniz", "")
	_check(await _until(6.0, func() -> bool: return joined[0] == 1), "sehre girildi")
	var on := game.online
	_check(on.active and on.visible and game.game_state == "play" and not game.menu.visible, "oyun basladi, online katman acik")
	_check(on.my_name == "Deniz" and on.my_slot == 0 and on.city_text == "Şehir 1", "ad, sira ve sehir: %s" % on.city_text)
	var b := await _client("B", "Deniz")
	_check(await _until(2.0, func() -> bool: return on.remotes.size() == 1), "ikinci oyuncu goruldu")
	var rp: RemotePlayer = on.remotes.values()[0]
	_check(rp.player_name == "Deniz 2" and rp.slot == 1, "ayni ad ayrildi: %s" % rp.player_name)
	await _remote_car(b, rp)
	await _remote_foot(b, rp)
	await _local_state(b)
	await _home(b, rp)
	await _chat(b)
	await _sync()
	await _bad_packets(b, rp)
	await _reject_and_codes()
	await _leaving(b, rp)
	print("[online] SONUC: %s" % ("TAMAM" if _fails == 0 else "%d HATA" % _fails))
	for x in _boxes:
		x.queue_free()
	await _wait(0.2)
	get_tree().quit(1 if _fails > 0 else 0)


func _packets() -> void:
	var s := _state(true, Vector3(123.5, 4.25, -987.0), {"type": "police" if Vehicle.TYPE_ORDER.has("police") else Vehicle.TYPE_ORDER[-1],
		"flags": NetState.SIREN | NetState.WRECK, "rot": Quaternion(Vector3.UP, 1.2), "vel": Vector3(31, -2, 8), "steer": -0.5, "health": 37.0, "weapon": 2, "shots": 300})
	var p := NetState.pack(s)
	var u := NetState.unpack(p)
	_check(p.size() == NetState.SIZE and NetState.valid(p) and u.car and u.type == s.type and u.flags == s.flags and u.pos == s.pos
		and (u.rot as Quaternion).angle_to(s.rot) < 0.01 and (u.vel as Vector3).distance_to(s.vel) < 0.02 and absf(float(u.steer) + 0.5) < 0.01
		and u.health == 37 and u.weapon == 2 and u.shots == 44, "paket gidis donus")
	var nan := p.duplicate()
	nan.encode_float(12, NAN)
	var far := p.duplicate()
	far.encode_float(20, 1e9)
	var typ := p.duplicate()
	typ.encode_u8(1, 200)
	_check(not NetState.valid(nan) and not NetState.valid(far) and not NetState.valid(typ) and not NetState.valid(p.slice(1)), "bozuk paketler geri cevriliyor")
	_check(ServerAddress.normalize(" 10.0.0.5 ") == "ws://10.0.0.5:7860" and ServerAddress.normalize("") == ""
		and ServerAddress.normalize("wss://a.b") == "wss://a.b", "sunucu adresi tamamlama")


func _remote_car(b: Node, rp: RemotePlayer) -> void:
	var me := game.player
	# aynı yerde doğan araç hayalet kalmalı
	var spawn := me.global_position
	var same := func() -> Dictionary: return _state(true, spawn, {"type": "taksi" if Vehicle.TYPE_ORDER.has("taksi") else "sedan"})
	_movers.assign([[b, same]])
	_check(await _until(2.0, func() -> bool: return is_instance_valid(rp.car)), "uzak arac kuruldu")
	await _wait(0.6)
	_check(rp.car.collision_layer == 0 and me.global_position.distance_to(spawn) < 1.0 and me.health > 99.0, "ust uste dogus: carpisma yok")
	# daire çizen araç: konum yumuşak ve doğru mu
	var centre := spawn
	var vt: String = Vehicle.TYPE_ORDER[2]
	_movers.assign([[b, func() -> Dictionary: return _circle(centre, 22.0, 16.0, vt)]])
	await _wait(1.2)
	var worst := 0.0
	var jerk := 0.0
	var prev := Vector3.INF
	var last_v := Vector3.INF
	for i in 90:
		await get_tree().physics_frame
		var p := rp.car.global_position
		worst = maxf(worst, absf(Vector2(p.x - centre.x, p.z - centre.z).length() - 22.0))
		if prev != Vector3.INF:
			var v := (p - prev)
			if last_v != Vector3.INF:
				jerk = maxf(jerk, v.distance_to(last_v))
			last_v = v
		prev = p
	_check(jerk < 0.12, "hareket yumusak")
	_check(rp.car.type == vt and worst < 0.4, "uzak arac rotada: tur %s, en cok %.2f m sapma" % [rp.car.type, worst])
	print("[online] kareler arasi en buyuk hiz oynamasi %.2f m" % jerk)
	_check(rp.car.collision_layer == 2 and rp.car.velocity_now().length() > 14.0, "ayrilinca carpisma acik, hiz %.1f" % rp.car.velocity_now().length())
	_check(rp.car.get_node_or_null("../") == game and game._nearest_enterable() != rp.car, "uzak araca binilemiyor")
	await _shot("arac")
	# çarpma: uzak araç hasar almaz, aranma artmaz
	var heat := game.wanted.heat
	game.wanted.reset()
	heat = game.wanted.heat
	var front := me.global_position - me.global_basis.z * 14.0
	var rot := me.global_basis.get_rotation_quaternion()
	_movers.assign([[b, func() -> Dictionary: return _state(true, front, {"type": vt, "rot": rot})]])
	await _wait(0.8)
	me.linear_velocity = -me.global_basis.z * 16.0
	var hp := me.health
	await _wait(1.2)
	_check(rp.car.health == 100.0 and not rp.car.is_destroyed and game.wanted.heat <= heat + 0.01, "carpisma: uzak arac hasarsiz, aranma yok")
	_check(me.health < hp and me.global_position.distance_to(front) > 2.0, "carpisma bizim araca isledi: can %.0f" % me.health)
	me.repair_and_paint(me.body_color)
	# patlama ve yenilenme
	_movers.assign([[b, func() -> Dictionary: return _state(true, front + Vector3(0, 0, 30), {"type": vt, "flags": NetState.WRECK, "health": 0.0})]])
	_check(await _until(2.0, func() -> bool: return is_instance_valid(rp.car) and rp.car.is_destroyed), "uzak arac patladi")
	_movers.assign([[b, func() -> Dictionary: return _state(true, front, {"type": vt, "flags": NetState.HORN | NetState.SIREN | NetState.BRAKE | NetState.POLICE, "rot": rot})]])
	_check(await _until(2.0, func() -> bool: return is_instance_valid(rp.car) and not rp.car.is_destroyed and rp.car.is_police), "yeni arac kuruldu")
	await _wait(0.4)
	_check(rp.car.siren_on and rp.car.braking() and rp._horn != null and rp._horn.playing, "siren, stop ve korna")


func _remote_foot(b: Node, rp: RemotePlayer) -> void:
	var me := game.player
	var at := me.global_position + me.global_basis.x * 5.0 - me.global_basis.z * 7.0
	var shots := [0]
	_movers.assign([[b, func() -> Dictionary: return _state(false, at, {"weapon": 1, "shots": shots[0], "flags": NetState.AIM, "rot": Quaternion(Vector3.UP, 2.0)})]])
	_check(await _until(2.0, func() -> bool: return is_instance_valid(rp.walker) and not is_instance_valid(rp.car)), "uzak oyuncu araciyi birakti, yaya")
	await _wait(0.8)
	_check(rp.walker.weapon_kind() == 1 and rp.walker.aiming and rp.walker.collision_layer == 0 and absf(angle_difference(rp.walker.facing_yaw(), 2.0)) < 0.1, "yaya: silah, nisan, yon")
	shots[0] = 1
	await _wait(0.5)
	_check(rp._shots == 1, "atis sayaci islendi")
	await _shot("yaya")
	# görünüm ve araca tutunma: altındaki trafik aracı bizim ekranda da kurulur
	var lkr := RandomNumberGenerator.new()
	lkr.seed = 5
	var lk := PlayerLook.random(lkr)
	var code := PlayerLook.encode(lk)
	var base := at + Vector3.UP * 1.0
	_movers.assign([[b, func() -> Dictionary: return _state(false, base, {"type": "van", "look": code, "flags": NetState.TOP, "steer": 0.5})]])
	await _wait(0.9)
	_check(rp._look_code == code and rp.walker._visual.kenney_id == PlayerLook.model_id(PlayerLook.decode(code)), "tasarlanan gorunum ulasti")
	_check(is_instance_valid(rp.under) and rp.under.type == "van" and rp.under.remote and absf(rp.under.to_local(rp.walker.global_position).y - CarSurf.top_at(rp.under, 0.0, 0.0)) < 0.05, "ustunde durdugu arac kuruldu")
	await _shot("ustunde")
	_movers.assign([[b, func() -> Dictionary: return _state(false, base, {"type": "van", "look": code, "flags": NetState.TOP, "steer": -1.0})]])
	await _wait(0.6)
	_check(not is_instance_valid(rp.under), "arac bir oyuncununkiyse ikincisi kurulmuyor")
	_movers.assign([[b, func() -> Dictionary: return _state(false, at, {"look": code})]])
	await _wait(0.4)


func _local_state(b: Node) -> void:
	var got := [{}]
	b.connect("states_received", func(batch: PackedByteArray) -> void: got[0] = NetState.unpack(batch, 4))
	await _wait(0.4)
	var s: Dictionary = got[0]
	_check(not s.is_empty() and s.car and s.type == game.player.type and (s.pos as Vector3).distance_to(game.player.global_position) < 1.0, "aracimiz oteki oyuncuya ulasti")
	get_tree().paused = true
	await _wait(0.4)
	_check(int((got[0] as Dictionary).flags) & NetState.PAUSED != 0, "duraklatma bildirildi")
	get_tree().paused = false
	game._exit_car(true)
	await _wait(0.6)
	s = got[0]
	_check(is_instance_valid(game.walker) and not s.car and (s.pos as Vector3).distance_to(game.walker.global_position) < 1.0, "yaya halimiz ulasti")


## Ev online'da: girilir, saat sunucuda kalır, işler hızlanır, öteki oyuncu "evde" görür; onunki de bizde.
func _home(b: Node, rp: RemotePlayer) -> void:
	var on := game.online
	var home := game.home
	var life := game.life
	var got := [{}]
	b.connect("states_received", func(batch: PackedByteArray) -> void: got[0] = NetState.unpack(batch, 4))
	_server.set("_hours", 13.0)
	_server.set("_sync_t", 0.0)
	await _until(2.0, func() -> bool: return absf(game.daynight.hours - 13.0) < 0.2)
	game.wanted.reset()
	var back := game.walker.global_position
	game.walker.global_position = home.marker.global_position + Vector3.UP * 0.1
	game.walker.velocity = Vector3.ZERO
	await _wait(0.4)
	_check(home.enter_block() == "" and game.hud.prompt.contains("Evine gir"), "online'da kapi acik: %s" % game.hud.prompt)
	home.enter_now()
	await _wait(0.6)
	var s: Dictionary = got[0]
	_check(home.inside and on.active and int(s.flags) & NetState.HOME != 0 and int(s.flags) & NetState.PAUSED != 0 and (s.pos as Vector3).distance_to(home.marker.global_position) < 2.0, "evdeyken oteki oyunculara evde gidiyor")
	life.needs.enerji = 30.0
	life.needs.tuvalet = 90.0
	life.needs.aclik = 90.0
	var bed: HomeGrid.Item = null
	for it in home.grid.items:
		if it.id.begins_with("yatak"):
			bed = it
	life.autonomy = false
	home.speed_i = 3
	_check(home.do("uyu", bed), "yatmaya gidiyor")
	var h0 := game.daynight.hours
	var t0 := Time.get_ticks_msec()
	_check(await _until(30.0, func() -> bool: return float(life.needs.enerji) > 90.0), "uyku hizli gecti, enerji %d" % roundi(life.needs.enerji))
	var real := (Time.get_ticks_msec() - t0) / 1000.0
	var want := real * 24.0 / (DayNightCycle.DAY_MINUTES * 60.0)
	_check(absf(game.daynight.hours - h0 - want) < 0.1 and game.daynight.rate == 1.0, "saat sunucuda kaldi: %.0f sn'de %.2f saat" % [real, game.daynight.hours - h0])
	home.me.clear()
	home.speed_i = 1
	var ev := InputEventKey.new()
	ev.keycode = KEY_ENTER
	ev.physical_keycode = KEY_ENTER
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(0.2)
	_check(on.typing, "evden sohbet")
	on.add_line("Deniz 2: Evde misin?", RemotePlayer.color_of(1))
	on._edit.text = "Evet, çay demliyorum"
	await _shot("ev")
	on._set_typing(false)
	home.leave_now()
	await _wait(0.5)
	s = got[0]
	_check(int(s.flags) & (NetState.HOME | NetState.PAUSED) == 0 and not game.daynight.can_skip, "cikinca yeniden sokakta")
	# öteki oyuncu evinde
	var door := home.marker.global_position
	_movers.assign([[b, func() -> Dictionary: return _state(false, door, {"flags": NetState.HOME | NetState.PAUSED})]])
	game.walker.global_position = door + Vector3(0, 0.1, 5.0)
	await _wait(0.8)
	_check(rp.at_home and not rp.walker._visual.visible and rp._label.visible and rp._label.text.contains("(evde)") and on.list_text().contains("evde"), "oteki oyuncu evde: %s" % rp._label.text)
	await _shot("evde")
	_movers.assign([[b, func() -> Dictionary: return _state(false, door)]])
	await _wait(0.6)
	_check(not rp.at_home and rp.walker._visual.visible, "evden cikti, goruluyor")
	game.walker.global_position = back
	await _wait(0.4)


func _chat(b: Node) -> void:
	var on := game.online
	var got: Array[String] = []
	b.connect("chat_received", func(_id: int, t: String) -> void: got.append(t))
	var ev := InputEventKey.new()
	ev.keycode = KEY_ENTER
	ev.physical_keycode = KEY_ENTER
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(0.2)
	_check(on.typing, "Enter sohbeti acti")
	var w := InputEventKey.new()
	w.physical_keycode = KEY_W
	w.keycode = KEY_W
	w.unicode = 119
	w.pressed = true
	Input.parse_input_event(w)
	await _wait(0.15)
	_check(Input.get_action_strength("accelerate") == 0.0 and on._edit.text == "w", "yazarken oyun tuslari sustu: '%s'" % on._edit.text)
	w = w.duplicate()
	w.pressed = false
	Input.parse_input_event(w)
	on.submit("Selam, köprüde buluşalım mı? ğüşıöç")
	await _until(2.0, func() -> bool: return got.size() == 1)
	_check(got == ["Selam, köprüde buluşalım mı? ğüşıöç"] and not on.typing, "sohbet gitti")
	_check(InputMap.action_get_events("accelerate").any(func(e: InputEvent) -> bool: return e is InputEventKey), "oyun tuslari geri geldi")
	b.call("send_chat", "Geliyorum" + char(0x202E) + " " + "x".repeat(300))
	await _wait(0.4)
	var line := String(on.log_lines[-1][0])
	_check(line.begins_with("Deniz 2: Geliyorum") and line.length() <= 129 and not line.contains(char(0x202E)), "gelen sohbet kirpildi ve temizlendi (%d)" % line.length())
	got.clear()
	for i in 12:
		b.call("send_chat", "yagmur %d" % i)
	await _wait(0.6)
	_check(got.size() >= 2 and got.size() <= 4, "sohbet yagmuru sinirlandi: %d / 12" % got.size())
	_check(on.list_text().contains("Deniz 2") and on.list_text().contains("sen"), "oyuncu listesi")
	if shot_mode:
		on.add_line("Deniz 2: Köprünün altındayım, geliyor musun?", RemotePlayer.color_of(1))
		on._set_typing(true)
		on._edit.text = "Geliyorum, iki dakika"
		await _wait(0.3)
		await _shot("sohbet")
		on._set_typing(false)
		Input.action_press("players")
		await _wait(0.2)
		await _shot("liste")
		Input.action_release("players")
		game.map.open()
		await _wait(0.4)
		await _shot("harita")
		game.map.close()
		await _wait(0.2)


func _sync() -> void:
	_server.set("_hours", 22.5)
	(_server.get("_sky") as Weather).set_state("yagmur")
	_server.set("_sync_t", 0.0)
	await _until(2.0, func() -> bool: return game.weather.state == "yagmur")
	_check(absf(game.daynight.hours - 22.5) < 0.1 and game.weather.state == "yagmur", "saat ve hava sunucudan: %.2f %s" % [game.daynight.hours, game.weather.state])
	Input.action_press("time_skip")
	await _wait(0.5)
	Input.action_release("time_skip")
	_check(absf(game.daynight.hours - 22.5) < 0.1, "T online'da saati ilerletmiyor")


func _bad_packets(b: Node, rp: RemotePlayer) -> void:
	_movers.clear()
	await _wait(0.4)
	var n := rp._buf.size()
	var bad := NetState.pack(_state(true, Vector3.ZERO))
	bad.encode_float(16, INF)
	b.call("send_state", bad)
	b.call("send_state", bad.slice(0, 10))
	await _wait(0.4)
	_check(rp._buf.size() == n, "sunucu bozuk paketi yaymadi")
	await _wait(3.0)
	_check(rp.stale() and rp.paused, "paket kesilince oyuncu durgun sayildi")


func _reject_and_codes() -> void:
	var old := _endpoint("Eski")
	old.set("hello_version", 0)
	var why := [""]
	old.connect("failed", func(m: String) -> void: why[0] = m)
	old.call("connect_to", URL, "Eski", "")
	await _until(4.0, func() -> bool: return why[0] != "")
	_check(why[0].contains("sürüm") and not old.call("in_city"), "eski surum geri cevrildi: %s" % why[0])
	var on := game.online
	var c := await _client("C", "Ada", "gizli 1")
	_check(c.call("in_city") and on.remotes.size() == 1, "kodlu sehir ayri")
	var d := await _client("D", "Can", "GIZLI 1")
	_check(d.call("in_city") and (_server.get("_cities") as Array).size() == 2, "ayni kod ayni sehir")
	for i in 6:
		await _client("X%d" % i, "Kalabalık%d" % i)
	_check(await _until(2.0, func() -> bool: return on.remotes.size() == 7), "sehir doldu: %d uzak oyuncu" % on.remotes.size())
	var slots := {}
	for r: RemotePlayer in on.remotes.values():
		slots[r.slot] = true
	_check(slots.size() == 7 and not slots.has(0), "sira numaralari ayri")
	var e := await _client("E", "Dokuzuncu")
	_check(e.call("in_city") and on.remotes.size() == 7 and (_server.get("_cities") as Array).size() == 3, "dokuzuncu oyuncu ikinci sehre")


func _leaving(b: Node, rp: RemotePlayer) -> void:
	var on := game.online
	b.call("leave")
	_check(await _until(3.0, func() -> bool: return on.remotes.size() == 6 and not on.remotes.values().has(rp)), "ayrilan oyuncu silindi")
	var gone := [""]
	Net.lost.connect(func(m: String) -> void: gone[0] = m)
	_server.set("is_server", false)
	_server.call("leave")
	_check(await _until(5.0, func() -> bool: return gone[0] != ""), "sunucu kapaninca haber verildi: %s" % gone[0])
	await _wait(0.3)
	_check(not on.active and on.remotes.is_empty() and game.weather.enabled and game.daynight.can_skip and game.game_state == "play", "oyun tek kisilik surdu")
	var why := [""]
	Net.failed.connect(func(m: String) -> void: why[0] = m)
	Net.connect_to(URL, "Deniz", "")
	_check(await _until(20.0, func() -> bool: return why[0] != ""), "kapali sunucu: %s" % why[0])
	game.enter_menu()
	game.menu._open("online")
	await _wait(0.4)
	_check(game.menu.screen == "online" and game.menu._name_edit.text.length() >= 2, "menude online ekrani")
	await _shot("menu")
