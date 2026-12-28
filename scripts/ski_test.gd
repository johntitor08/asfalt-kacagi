extends Node
## --kayak-test: Karçam Kayak Merkezi. Dağın yüzeyi, kasabanın düzlüğü, takım, telesiyej, kayma (hızlanma, fren,
## dönüş), slalom ve stil inişi (yapay sürücüyle), rampa, takla ve düşme, ağaç, çığ, araca binme, uzak oyuncu, kayıt.
## --sahne=yer,cig: yalnızca o bölümler. --kayak-shot: yalnızca görüntüler.

const FINGERPRINT := "88cdc321"

var game: Game
var ski: Ski
var shot_mode := false
var _fails := 0
var _only: PackedStringArray = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sahne="):
			_only = a.trim_prefix("--sahne=").split(",")
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[kayak-test] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _release() -> void:
	for a in ["accelerate", "brake", "steer_left", "steer_right", "handbrake", "sprint", "talk", "look_back", "vigilante", "interact", "reset_car", "cancel_mission"]:
		Input.action_release(a)


func _tap(a: String) -> void:
	Input.action_press(a)
	await _frames(2)
	Input.action_release(a)
	await _frames(2)


func _load(at: Vector3, extra := {}) -> OnFoot:
	_release()
	var d := {"aracta": false, "para": 20000, "saat": 12.0, "yaya_konum": at, "poyraz": {"kayak": {"takim": [true, true], "tanitim": true}}}
	d.merge(extra, true)
	game.apply_state(d)
	await _frames(12)
	game.traffic.set_physics_process(false)
	return game.walker


## Pistin t noktasında, yokuş aşağı bakan kayakçı.
func _on_piste(t: float, side := 0.0, kind := 0, extra := {}) -> OnFoot:
	var w: OnFoot = await _load(SkiSite.at(t, side) + Vector3.UP * 0.2, extra)
	ski.put_on(kind)
	var d := SkiSite.down_dir(w.global_position.z)
	w.ski_face(atan2(-d.x, -d.z))
	w.ski_lock = true          # yere otursun
	await _frames(15)
	w.ski_lock = false
	w.velocity = Vector3.ZERO
	return w


func _run() -> void:
	ski = game.poyraz.ski
	game.hud.hints = not shot_mode
	await _frames(5)
	if shot_mode:
		await _shots()
		get_tree().quit(1 if _fails > 0 else 0)
		return
	var parts := {"yer": _site_test, "takim": _shop_test, "telesiyej": _lift_test, "kayma": _slide_test, "slalom": _slalom_test,
		"numara": _trick_test, "agac": _crash_test, "cig": _avalanche_test, "diger": _other_test, "kayit": _state_test}
	for n: String in parts:
		if _want(n):
			await (parts[n] as Callable).call()
	print("[kayak-test] SONUC: %s" % ("TAMAM" if _fails == 0 else "%d HATA" % _fails))
	get_tree().quit(1 if _fails > 0 else 0)


func _ray_y(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 400.0, z), Vector3(x, -30, z), 1)
	var hit := game.get_world_3d().direct_space_state.intersect_ray(q)
	return -99.0 if hit.is_empty() else (hit.position as Vector3).y


func _site_test() -> void:
	_check("%08x" % game.city.fingerprint() == FINGERPRINT, "yerlesimin parmak izi ayni")
	var worst := 0.0
	for k in 240:
		var t := randf_range(0.0, 1.0)
		var p := SkiSite.at(t, randf_range(-6.5, 6.5))
		worst = maxf(worst, absf(_ray_y(p.x, p.z) - p.y))
	_check(worst < 0.3, "pistte carpisma gorunen yuzeyde (en cok %.2f m)" % worst)
	var hole := 0
	var x0 := City.COAST_X + SkiSite.CELLS.position.x * 23.0
	var z0 := -560.0 + SkiSite.CELLS.position.y * 23.0
	for k in 400:                                    # ince yüzeyin kenarı boyunca: delik ya da basamak yok
		var u := randf()
		var w := SkiSite.CELLS.size.x * 23.0
		var h := SkiSite.CELLS.size.y * 23.0
		var e: Vector2 = [Vector2(x0, z0 + u * h), Vector2(x0 + w, z0 + u * h), Vector2(x0 + u * w, z0), Vector2(x0 + u * w, z0 + h)][k % 4]
		var out: Vector2 = [Vector2(1, 0), Vector2(1, 0), Vector2(0, 1), Vector2(0, 1)][k % 4]
		var a := _ray_y(e.x - out.x * 0.05, e.y - out.y * 0.05)
		var b := _ray_y(e.x + out.x * 0.05, e.y + out.y * 0.05)
		if a < -5.0 or b < -5.0 or absf(a - b) > 0.35:
			hole += 1
	_check(hole <= 6, "kenarda delik ve basamak yok (%d/400)" % hole)
	var flat := 0.0
	for k in 300:
		flat = maxf(flat, Lands.hill_y(randf_range(3200.0, 3550.0), randf_range(262.0, 588.0)))
	_check(flat == 0.0, "Karcam'in zemini duz kaldi")
	var steep := 0.0
	for k in 100:
		var p := SkiSite.at(k / 99.0, 0.0)
		steep = maxf(steep, rad_to_deg(SkiSite.fall(p)))
	_check(steep > 18.0 and steep < 30.0, "en dik yer %.0f derece" % steep)
	var clear := INF
	var l := ski.lift
	for k in 200:
		var s := l.length * k / 199.0
		clear = minf(clear, l.rope_y(s) - 3.3 - l.ground(s) if s > 25.0 and s < l.length - 25.0 else INF)
	_check(clear > 2.5, "koltuklar yamaca degmiyor (en az %.1f m)" % clear)


func _shop_test() -> void:
	var w: OnFoot = await _load(Ski.shop_at(0) + Vector3(0, 0.1, 0), {"poyraz": {}})
	_check(not ski.has_gear() and ski.prompt.contains("Kayak takımı al"), "dukkan: %s" % ski.prompt)
	var money := game.economy.money
	await _tap("talk")
	_check(ski.owned[0] and game.economy.money == money - Ski.COST[0], "kayak alindi")
	await _tap("vigilante")
	_check(w.skiing and w.ski_kind == 0 and w._planks.size() == 4, "G ile takildi (2 kayak, 2 baton)")
	w.global_position = Ski.shop_at(1)
	await _frames(20)
	await _tap("talk")
	_check(ski.owned[1], "snowboard da alindi")
	await _frames(3)
	await _tap("vigilante")
	_check(not w.skiing and w._planks.is_empty() and absf(w._visual.rotation.x) < 0.01, "G ile cikti")
	w = await _load(Vector3(3430.0, 0.3, 562.0))
	await _frames(20)
	_check(not ski.prompt.contains("tak"), "asfaltta takilmiyor")


func _lift_test() -> void:
	var l := ski.lift
	var w: OnFoot = await _load(l.board_at() + Vector3(0.5, 0.2, 0))
	var money := game.economy.money
	await _tap("talk")
	_check(l.riding and game.economy.money == money - SkiLift.FARE and game.poyraz.busy(), "telesiyeje binildi")
	await _frames(240)
	var under := w.global_position.y - Lands.hill_y(w.global_position.x, w.global_position.z)
	_check(under > 3.0 and w.global_position.z > SkiSite.LIFT_A.y + 15.0, "koltuk yukseliyor (yerden %.1f m, z %.0f)" % [under, w.global_position.z])
	await _tap("handbrake")
	var n := 0
	while l.riding and n < 900:
		n += 1
		await _frames(1)
	await _frames(20)
	var top := w.global_position.y
	_check(not l.riding and top > SkiSite.TOP_Y - 6.0 and top < SkiSite.TOP_Y + 6.0, "zirvede indi (y %.0f)" % top)
	_check(w.skiing and not game.poyraz.busy(), "takim zirvede kendiliginden takildi")
	w = await _load(l.board_at() + Vector3(0.5, 0.2, 0))
	await _tap("talk")
	n = 0
	while l.riding and n < 6000:
		n += 1
		await _frames(1)
	_check(not l.riding and n > 2400 and n < 5400, "atlamadan %.0f sn suruyor" % (n / 60.0))


func _slide_test() -> void:
	var w: OnFoot = await _on_piste(0.0)
	w.global_position = Ski.start_at(1)
	await _frames(90)
	_check(w.ski_speed() < 0.3, "cikis cizgisinde kendiliginden kaymiyor (%.1f)" % w.ski_speed())
	for kind in 2:
		var tops: Array = []
		for tuck in 2:
			w = await _on_piste(0.03, 0.0, kind)
			w.velocity = Vector3(0, 0, -4)
			var top := 0.0
			for k in 3000:
				_steer(w, _ahead(w, 14.0), -1.0 if tuck == 1 else 0.0)
				await _frames(1)
				top = maxf(top, w.ski_speed())
				if w.global_position.z < SkiSite.END_Z + 60.0 or w.is_down:
					break
			tops.append(top * 3.6)
			_check(w.global_position.z < SkiSite.END_Z + 60.0, "%s dibe vardi (t %.2f)" % [Ski.NAMES[kind], SkiSite.t_of(w.global_position.z)])
		print("[kayak-test] hiz %s" % [tops])
		_check(tops[0] > 50.0 and tops[0] < 90.0 and tops[1] > tops[0] + 8.0 and tops[1] < 125.0, "%s hizi: %.0f, comelince %.0f km/sa" % [Ski.NAMES[kind], tops[0], tops[1]])
	w = await _on_piste(0.4)
	w.velocity = SkiSite.down_dir(w.global_position.z) * 18.0
	var from := w.global_position
	w.auto_input = Vector2(0, 1)
	var n := 0
	while w.ski_speed() > 0.5 and n < 600:
		n += 1
		await _frames(1)
	_check(n < 300 and not w.is_down, "S ile durdu: %.1f sn, %.0f m" % [n / 60.0, w.global_position.distance_to(from)])
	w.auto_input = Vector2.ZERO
	w = await _on_piste(0.35)
	w.velocity = SkiSite.down_dir(w.global_position.z) * 14.0
	var h := w.ski_heading()
	w.auto_input = Vector2(1, 0)
	await _frames(30)
	w.auto_input = Vector2.ZERO
	var turned := wrapf(h - w.ski_heading(), -PI, PI)
	var along := Vector2(w.velocity.x, w.velocity.z).normalized().dot(Vector2(-sin(w.ski_heading()), -cos(w.ski_heading())))
	_check(turned > 0.5 and along > 0.9, "D saga dondu (%.0f derece), kenarlar tutuyor (%.2f)" % [rad_to_deg(turned), along])
	w = await _load(Vector3(3430.0, 0.3, 562.0))
	w.start_ski(0)
	ski.on = true
	w.velocity = Vector3(8, 0, 0)
	await _frames(60)
	_check(w.ski_speed() < 0.5, "asfaltta kaymiyor")
	await _frames(90)
	_check(not w.skiing, "kar bitince takim kendiliginden cikti")


## Pistin ortasında d metre ilerisi.
func _ahead(w: OnFoot, d: float, side := 0.0) -> Vector3:
	return SkiSite.at(SkiSite.t_of(w.global_position.z - d), side)


func _steer(w: OnFoot, to: Vector3, push := 0.0) -> void:
	var d := to - w.global_position
	var err := wrapf(atan2(-d.x, -d.z) - w.ski_heading(), -PI, PI)
	w.auto_input = Vector2(clampf(-err * 3.2, -1.0, 1.0), push)


## Slalomu kapı kapı iner. tuck: düz yerde çömelir.
func _run_slalom(kind: int, tuck: float) -> void:
	ski.kind = kind
	ski.begin("slalom")
	var w := game.walker
	var n := 0
	while ski.mode == "slalom" and n < 6000:
		n += 1
		var to := _ahead(w, 12.0) if w.global_position.z > SkiSite.END_Z + 14.0 else Vector3(SkiSite.center_x(SkiSite.END_Z), 0, SkiSite.END_Z - 14.0)
		if ski.next_gate < SkiSite.GATES:
			var g := SkiSite.gate(ski.next_gate)
			var side := g.x - SkiSite.center_x(g.z)
			to = g - Vector3(signf(side) * 1.6, 0, 0)
		var d := to - w.global_position
		var err := absf(wrapf(atan2(-d.x, -d.z) - w.ski_heading(), -PI, PI))
		_steer(w, to, -tuck if err < 0.12 or w.ski_speed() < 5.0 else 0.0)
		await _frames(1)
	w.auto_input = Vector2.ZERO


func _slalom_test() -> void:
	var w: OnFoot = await _on_piste(0.0)
	w.global_position = Ski.start_at(0)
	await _frames(20)
	_check(ski.prompt.contains("Slalom"), "cikis isareti: %s" % ski.prompt)
	await _tap("talk")
	_check(ski.mode == "slalom" and w.ski_lock, "E ile geri sayim basladi")
	Input.action_press("accelerate")
	await _frames(60)
	_check(w.ski_speed() < 0.1, "geri sayimda duruyor")
	Input.action_release("accelerate")
	ski.cancel("")
	for run: Array in [[0, 0.0], [0, 1.0], [1, 0.0], [1, 1.0]]:
		var money := game.economy.money
		ski.medal = {"slalom": 3, "stil": 3}
		ski.best = {"slalom": 0.0, "stil": 0}
		await _run_slalom(run[0], run[1])
		_check(ski.mode == "" and ski.next_gate == SkiSite.GATES and ski.missed <= 1 and ski.medal.slalom < 3 and game.economy.money > money,
			"%s%s: %.2f sn, %d dusme, %d kacan kapi, madalya %d, +%d" % [Ski.NAMES[run[0]], " (comelerek)" if run[1] > 0.0 else "", ski.time, int(game.stats.get("kayak_dusme", 0)), ski.missed, ski.medal.slalom, game.economy.money - money])
	# kapıları umursamadan düz inen
	ski.begin("slalom")
	w = game.walker
	var n := 0
	while ski.mode == "slalom" and n < 6000:
		n += 1
		_steer(w, _ahead(w, 14.0) if w.global_position.z > SkiSite.END_Z + 16.0 else w.global_position + Vector3(0, 0, -20))
		await _frames(1)
	_check(ski.missed > 12, "kapilara girmeyen ceza aldi (%d kapi)" % ski.missed)
	await _frames(5)
	ski.begin("slalom")
	await _frames(200)
	await _tap("reset_car")
	_check(ski.mode == "slalom" and ski.count > 2.5 and w.global_position.distance_to(SkiSite.at(0.0, 0.0)) < 1.0, "R bastan baslatti")
	await _tap("cancel_mission")
	_check(ski.mode == "" and not w.ski_lock, "Backspace birakti")


## k. rampadan v hızıyla atlar; havadayken girdi uygulanır, süre sonunda bırakılır.
func _kick(k: int, v: float, input: Vector2, secs: float, grab := false, kind := 0) -> Dictionary:
	var w: OnFoot = await _on_piste(0.5, 0.0, kind)
	var xf := SkiSite.kicker_xf(k)
	var foot := xf * Vector3(0, 0, 12.0)
	w.global_position = Vector3(foot.x, Lands.hill_y(foot.x, foot.z) + 0.03, foot.z)
	w.velocity = -xf.basis.z * v
	w._ski_n = xf.basis.y
	w.ski_face(atan2(xf.basis.z.x, xf.basis.z.z))
	w.reset_physics_interpolation()
	var out := {"info": {}, "fell": false, "high": 0.0, "far": 0.0}
	var a := func(i: Dictionary) -> void:
		if out.info.is_empty() and float(i.time) > 0.4:
			out.info = i
	var b := func(_s: float) -> void: out.fell = true
	w.ski_landed.connect(a)
	w.ski_fell.connect(b)
	ski.points = 0
	var from := Vector3.ZERO
	for n in 260:
		await _frames(1)
		if w.ski_air:
			if from == Vector3.ZERO:
				from = w.global_position
			w.auto_input = input if w._ski_air_t < secs else Vector2.ZERO
			w.ski_auto = {"grab": grab}
			out.high = maxf(out.high, w.global_position.y - Lands.hill_y(w.global_position.x, w.global_position.z))
		else:
			w.auto_input = Vector2.ZERO
		if out.fell or not (out.info as Dictionary).is_empty():
			out.far = w.global_position.distance_to(from)
			break
	w.ski_auto = {}
	w.auto_input = Vector2.ZERO
	return out


func _trick_test() -> void:
	for k in SkiSite.KICKERS.size():
		var o: Dictionary = await _kick(k, 17.0, Vector2.ZERO, 0.0)
		_check(not o.fell and not (o.info as Dictionary).is_empty() and float(o.info.time) > 0.8, "rampa %d: %.2f sn havada, %.1f m yuksek, %.0f m uzak" % [k, o.info.get("time", 0.0), o.high, o.far])
	var t360 := TAU / OnFoot.SPIN + 0.08
	var o: Dictionary = await _kick(4, 20.0, Vector2(1, 0), t360)
	_check(not o.fell and roundi(absf(float(o.info.get("spin", 0.0))) / PI) == 2 and ski.points > 200, "360 derece: %d puan (%s)" % [ski.points, ski.last_trick])
	var plain := ski.points
	o = await _kick(4, 20.0, Vector2(0, 1), TAU / OnFoot.FLIP + 0.08, true)
	_check(not o.fell and ski.last_trick.contains("ters takla") and ski.last_trick.contains("tutuş") and ski.points > plain, "ters takla + tutus: %d puan (%s)" % [ski.points, ski.last_trick])
	o = await _kick(4, 20.0, Vector2(0, -1), TAU / OnFoot.FLIP + 0.08, false, 1)
	_check(not o.fell and ski.last_trick.contains("ön takla"), "snowboard: %s, %d puan" % [ski.last_trick, ski.points])
	o = await _kick(4, 20.0, Vector2(0, 1), 0.75)
	_check(o.fell, "yarim takla dusurdu")
	var w := game.walker
	await _frames(20)
	_check(w.is_down and w.skiing, "yerde yatiyor")
	await _frames(200)
	_check(not w.is_down and w.skiing and ski.on and w.health > 70.0, "kalkti, takim ayaginda (can %.0f)" % w.health)
	w = await _on_piste(0.4)
	w.velocity = SkiSite.down_dir(w.global_position.z) * 10.0
	Input.action_press("handbrake")
	await _frames(25)
	Input.action_release("handbrake")
	var air := 0
	for k in 60:
		await _frames(1)
		air += 1 if w.ski_air else 0
	_check(air > 15 and not w.is_down, "Bosluk zipladi (%.2f sn havada)" % (air / 60.0))


func _crash_test() -> void:
	var w: OnFoot = await _on_piste(0.4)
	# en yakın çam gövdesini bul
	var space := game.get_world_3d().direct_space_state
	var tree := Vector3.INF
	for k in 4000:
		var p := SkiSite.at(randf_range(0.15, 0.8), randf_range(24.0, 60.0) * (1.0 if k % 2 == 0 else -1.0))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(3, 1.4, 0), p + Vector3(-3, 1.4, 0), 1))
		if not hit.is_empty() and absf((hit.normal as Vector3).y) < 0.05:
			tree = (hit.position as Vector3) - (hit.normal as Vector3) * 0.25
			break
	_check(tree != Vector3.INF, "agac bulundu")
	var d := SkiSite.down_dir(tree.z)
	var at := tree - d * 9.0
	w.global_position = Vector3(at.x, Lands.hill_y(at.x, at.z) + 0.4, at.z)
	var to := tree - w.global_position
	w.velocity = to.normalized() * 15.0
	w.ski_face(atan2(-to.x, -to.z))
	var fell := [false]
	w.ski_fell.connect(func(_s: float) -> void: fell[0] = true)
	for k in 90:
		_steer(w, tree)
		await _frames(1)
		if fell[0]:
			break
	_check(fell[0] and w.health < 99.0 and w.health > 60.0, "agaca carpan dustu (can %.0f)" % w.health)


func _avalanche_test() -> void:
	var w: OnFoot = await _on_piste(0.0)
	ski.begin("cig")
	await _frames(1500)
	_check(ski.mode == "" and w.global_position.distance_to(SkiSite.LODGE) < 25.0 and not w.skiing and w.health > 10.0 and w.health < 75.0, "duran cigin altinda kaldi, dibe indirildi (can %.0f)" % w.health)
	for level: int in [0, 4]:
		w = await _on_piste(0.0)
		ski.escapes = level
		ski.begin("cig")
		var log := []
		var money := game.economy.money
		var low := INF
		var n := 0
		while ski.mode == "cig" and n < 5000:
			n += 1
			_steer(w, _ahead(w, 16.0) if w.global_position.z > SkiSite.END_Z + 18.0 else w.global_position + Vector3(0, 0, -20), -1.0 if n % 200 < 150 else 0.0)
			await _frames(1)
			low = minf(low, ski.slide.lead(w.global_position))
			if n % 180 == 0:
				log.append([snappedf(w.ski_speed(), 0.1), snappedf(ski.slide.speed, 0.1), roundi(ski.slide.lead(w.global_position))])
		print("[kayak-test] cig: %s" % [log])
		_check(ski.escapes == level + 1 and game.economy.money > money, "iyi kayan kurtuldu (seviye %d, en yakin %.0f m, +%d)" % [level, low, game.economy.money - money])
		_check(low < 60.0, "cig ensesindeydi")
	for fall: bool in [false, true]:                  # hiç çömelmeyen; bir kez düşen
		w = await _on_piste(0.0)
		ski.escapes = 0
		ski.begin("cig")
		var n := 0
		var low := INF
		while ski.mode == "cig" and n < 5000:
			n += 1
			_steer(w, _ahead(w, 16.0) if w.global_position.z > SkiSite.END_Z + 18.0 else w.global_position + Vector3(0, 0, -20), -1.0 if fall else 0.0)
			if fall and n == 1000:
				w._ski_crash(15.0)
			await _frames(1)
			low = minf(low, ski.slide.lead(w.global_position))
		print("[kayak-test] cig %s: kurtuldu %d, t %.2f, en yakin %.0f" % ["dusen" if fall else "comelmeyen", ski.escapes, SkiSite.t_of(w.global_position.z), low])
	await _frames(200)
	_check(not ski.slide.visible, "cig dagildi")


func _other_test() -> void:
	var w: OnFoot = await _on_piste(0.5, 0.0, 0, {"silahlar": {}})
	game.arsenal.owned[0] = true
	game.arsenal.current = 0
	await _frames(5)
	_check(not game.arsenal.can_fire_here() and w.weapon_kind() == -1, "kayarken silah cikmiyor")
	w = await _load(Vector3(3400.0, 0.3, 612.0))
	var car := Vehicle.new()
	car.type = "sedan"
	game.add_child(car)
	car.global_position = Vector3(3403.0, 1.0, 612.0)
	await _frames(40)
	ski.put_on(0)
	await _frames(5)
	await _tap("interact")
	await _frames(120)
	_check(game.in_car() and not ski.on, "kayakla araca binince takim cikti")
	var rw := RemoteWalker.new()
	game.add_child(rw)
	rw.global_position = SkiSite.at(0.5, 0.0)
	var s := {"flags": 0, "vel": SkiSite.down_dir(rw.global_position.z) * 15.0, "weapon": -1, "rot": Quaternion.IDENTITY}
	for k in 10:
		rw.apply_net(s, 0.016)
	_check(rw.planks.size() > 0 and rw._visual._want_cl == "ski", "uzak oyuncu kayakla gorunuyor")
	s.vel = Vector3.ZERO
	rw.global_position = SkiSite.LODGE + Vector3(-60, 0, -80)
	for k in 10:
		rw.apply_net(s, 0.016)
	_check(rw.planks.is_empty(), "duzde kayagi yok")
	rw.queue_free()


func _state_test() -> void:
	await _load(SkiSite.LODGE + Vector3(-20, 0.2, 0))
	ski.best = {"slalom": 47.31, "stil": 2400}
	ski.medal = {"slalom": 1, "stil": 1}
	ski.escapes = 2
	ski.kind = 1
	var d := game.poyraz.get_state().duplicate(true)
	ski.reset()
	_check(not ski.has_gear() and ski.medal.stil == 3, "sifirlandi")
	game.poyraz.set_state(JSON.parse_string(JSON.stringify(d)))
	_check(ski.owned == [true, true] and ski.best.stil == 2400 and is_equal_approx(ski.best.slalom, 47.31) and ski.medal.slalom == 1 and ski.escapes == 2 and ski.kind == 1, "kayit geri yuklendi")
	game.poyraz.set_state({})
	_check(not ski.has_gear() and ski.escapes == 0, "eski kayit: takim yok")


# ---------------------------------------------------------------- görüntüler

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://kayak_shot_%s.png" % n))
	print("[kayak-test] goruntu: %s" % n)


func _want(n: String) -> bool:
	return _only.is_empty() or _only.has(n)


func _cam_at(from: Vector3, to: Vector3) -> void:
	game.camera.focus_on = true
	game.camera.focus_xf = Transform3D(Basis.IDENTITY, from).looking_at(to, Vector3.UP)
	await _frames(70)


func _shots() -> void:
	get_window().size = Vector2i(1280, 720)
	var w: OnFoot
	if _want("dag"):
		await _load(Vector3(3400.0, 0.2, 600.0))
		await _cam_at(Vector3(3395.0, 30.0, 545.0), Vector3(3425.0, 70.0, 900.0))
		await _shot("dag")
		await _cam_at(Vector3(3440.0, 5.0, 596.0), Vector3(3420.0, 9.0, 680.0))
		await _shot("dip")
		await _cam_at(Vector3(3444.0, 4.5, 606.0), SkiSite.LODGE + Vector3(0, 3.0, 2.0))
		await _shot("ev")
		game.camera.focus_on = false
	if _want("telesiyej"):
		w = await _load(ski.lift.board_at() + Vector3(0.5, 0.2, 0))
		await _cam_at(ski.lift.board_at() + Vector3(9, 3.0, -9), ski.lift.board_at() + Vector3(-2, 3.0, 6))
		await _shot("istasyon")
		game.camera.focus_on = false
		await _tap("talk")
		await _frames(500)
		await _shot("koltuk")
		game.camera.focus_on = false
	if _want("pist"):
		for kind in 2:
			w = await _on_piste(0.25, 0.0, kind)
			w.velocity = SkiSite.down_dir(w.global_position.z) * 15.0
			for k in 100:
				w.auto_input = Vector2(1.0 if k < 50 else -1.0, 0)
				await _frames(1)
			await _shot("donus%d" % kind)
			for k in 60:
				_steer(w, _ahead(w, 14.0), -1.0)
				await _frames(1)
			await _shot("comel%d" % kind)
			for side: float in [-1.0, 1.0]:
				w = await _on_piste(0.4, 0.0, kind)
				w.velocity = SkiSite.down_dir(w.global_position.z) * 14.0
				w.auto_input = Vector2(0.8, 0)
				await _frames(22)
				var f := SkiSite.down_dir(w.global_position.z)
				var p := w.global_position + f * 5.0
				game.camera.focus_on = true
				game.camera.focus_xf = Transform3D(Basis.IDENTITY, p + f * 4.0 + f.cross(Vector3.UP) * side * 2.5 + Vector3.UP * 0.4).looking_at(p + Vector3.UP * 0.4, Vector3.UP)
				await _frames(20)
				await _shot("yakin%d_%d" % [kind, int(side)])
				game.camera.focus_on = false
	if _want("hava"):
		for kind in 2:
			w = await _on_piste(0.5, 0.0, kind)
			var xf := SkiSite.kicker_xf(4)
			var foot := xf * Vector3(0, 0, 12.0)
			w.global_position = Vector3(foot.x, Lands.hill_y(foot.x, foot.z) + 0.03, foot.z)
			w._ski_n = xf.basis.y
			w.velocity = -xf.basis.z * 20.0
			w.ski_face(atan2(xf.basis.z.x, xf.basis.z.z))
			game.camera.yaw = w.ski_heading()
			for k in 200:
				await _frames(1)
				if w.ski_air:
					w.ski_auto = {"grab": true}
					w.auto_input = Vector2(0, 1) if kind == 0 else Vector2(1, 0)
					if w._ski_air_t > 0.55:
						break
			await _shot("hava%d" % kind)
			w.ski_auto = {}
	if _want("slalom"):
		w = await _on_piste(0.0)
		ski.begin("slalom")
		await _frames(40)
		await _shot("cikis")
		for k in 900:
			var g := SkiSite.gate(ski.next_gate)
			_steer(w, g)
			await _frames(1)
			if ski.next_gate == 5:
				break
		await _shot("slalom")
		ski.cancel("")
	if _want("cig"):
		w = await _on_piste(0.0)
		ski.begin("cig")
		for k in 900:
			_steer(w, _ahead(w, 16.0), 0.0)
			await _frames(1)
		Input.action_press("look_back")
		for k in 40:
			_steer(w, _ahead(w, 16.0), 0.0)
			await _frames(1)
		await _shot("cig_arka")
		Input.action_release("look_back")
		var p := w.global_position
		await _shot("cig_oyun")
		game.camera.focus_on = true
		game.camera.focus_xf = Transform3D(Basis.IDENTITY, p + Vector3(30, 14, -45)).looking_at(p + Vector3(0, 6, 15), Vector3.UP)
		for k in 45:
			_steer(w, _ahead(w, 16.0), 0.0)
			await _frames(1)
		await _shot("cig")
		game.camera.focus_on = false
		ski.cancel("")
	if _want("harita"):
		w = await _on_piste(0.6)
		await _frames(30)
		game.map.open()
		await _frames(30)
		await _shot("harita")
	if _want("gece"):
		w = await _on_piste(0.75, 0.0, 0, {"saat": 22.0})
		w.velocity = SkiSite.down_dir(w.global_position.z) * 12.0
		await _frames(60)
		await _shot("gece")
