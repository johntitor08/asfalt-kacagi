class_name FireDept
extends Node3D
## İtfaiye: istasyonun önünde bekleyen itfaiye aracı, aracın su topu ve yangın çağrıları.
## Bir itfaiye aracındayken G'ye basınca nöbet başlar: şehirde bir binanın önünde yangın çıkar (dumanı
## uzaktan görünür, haritada turuncu işaret ve GPS rotası). Varış süresi geçerse yangın büyür. Sol tık
## (basılı) su topunu açar, nişanı kamera verir (fareyle çevrilir); alevlerin yakınına nişan alınca top
## kendiliğinden aleve yönelir. Sulanmayan alevler büyür ve cephe boyunca yayılır; hepsi sönünce ödül
## ve sıradaki (daha büyük) yangın gelir. Alev sayısı sınıra varır ya da süre dolarsa nöbet biter.
## Araçtan inip 10 saniye dönmezsen, aranırsan ya da yeniden G'ye basarsan da nöbet biter.

const COLOR := Color(1.0, 0.3, 0.0)
const SPOT := [Vector2i(8, 11), Vector2i(9, 11)]   # istasyon: bu yolun sağ kaldırımı
const PARK_ALONG := City.BLOCK * 0.5 + 9.0          # aracın park yeri (tabelanın biraz ilerisi)
const NEAR := 300.0
const FAR := 400.0
const REFILL := 90.0
const RANGE := 38.0          # su topunun erimi
const SPRAY_R := 3.2         # nişan noktası çevresinde söndürme yarıçapı
const DOUSE := 0.8           # saniyede sönen alev gücü
const GROW := 0.03           # sulanmayan alevin saniyede büyümesi
const ASSIST := 0.2          # kamera ışınına bu açı (radyan) içindeki alev kendiliğinden hedeflenir
const MAX_FLAMES := 14
const ARRIVE_R := 45.0
const FIGHT_TIME := 110.0
const BASE_REWARD := 300
const STEP_REWARD := 150
const NEXT_DELAY := 5.0
const AWAY := 10.0
const SITE_MIN := 220.0
const SITE_MAX := 650.0
const FACADE := City.BLOCK * 0.5 - City.ROAD_W * 0.5 - City.SIDEWALK + 1.0  # blok ortasından alev hattına

var game: Game
var city: City
var enabled := true          # false (testler): istasyonda kendiliğinden araç çıkmaz
var truck: Vehicle           # istasyonda bekleyen araç (yoksa null)
var marker: WorldMarker
var sign: Node3D
var active := false
var level := 0
var earned := 0
var put_out := 0             # bu nöbette söndürülen yangın
var time_left := -1.0
var objective := ""
var phase := ""              # "yol": yangına git, "sondur": söndür, "bekle": sıradaki çağrı
var site := Vector3.INF
var site_out := Vector3.ZERO  # alev hattından yola doğru
var flames: Array[FireFlame] = []
var spraying := false
var aim_point := Vector3.INF
var prompt := ""
var force_spray := false     # testler: sol tık basılıymış gibi
var force_aim := Vector3.INF # testler: kamera yerine bu noktaya nişan
var _cd := 0.0
var _t := 0.0
var _spread_t := 0.0
var _away_t := 0.0
var _burn_t := 0.0
var _told := false
var _rng := RandomNumberGenerator.new()
var _site_root: Node3D
var _smoke: CPUParticles3D
var _light: OmniLight3D
var _stream: CPUParticles3D
var _last_car: Vehicle


func _ready() -> void:
	_rng.randomize()
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 5.0
	marker.radius = 0.7
	marker.label_size = 0.009
	marker.label = "İTFAİYE"
	marker.position = spot_xf().origin - spot_xf().basis.z * 5.5 + Vector3.UP * 0.05
	add_child(marker)
	sign = Business.make_sign(city, "tabela_atolye", "İTFAİYE", SPOT)
	if sign:
		add_child(sign)
	_make_stream()


## Bekleyen aracın yeri: kaldırımda, yola koşut, burnu yolun gidiş yönünde.
func spot_xf() -> Transform3D:
	var pa := city.node_pos(SPOT[0])
	var dir := (city.node_pos(SPOT[1]) - pa).normalized()
	var right := dir.cross(Vector3.UP)
	var h := City.CURB_H + 0.2 + Vehicle.REST - ModelSet.REST_SINK + 0.48 + 0.1
	return Transform3D(Basis.looking_at(dir, Vector3.UP), pa + dir * PARK_ALONG + right * (City.ROAD_W * 0.5 + 1.7) + Vector3.UP * h)


## Oyuncunun sürdüğü itfaiye aracı (yoksa null).
func my_truck() -> Vehicle:
	var c := game.player
	return c if is_instance_valid(c) and c.type == "itfaiye" and not c.is_destroyed and game.in_car() else null


func has_cannon() -> bool:
	return my_truck() != null


func target() -> Vector3:
	return site if active and phase == "yol" else Vector3.INF


func reward_for(lv: int) -> int:
	return BASE_REWARD + STEP_REWARD * lv


func flame_count_for(lv: int) -> int:
	return mini(2 + lv, 9)


func spread_time_for(lv: int) -> float:
	return maxf(10.0 - 0.6 * lv, 5.0)


func live_flames() -> Array[FireFlame]:
	var out: Array[FireFlame] = []
	for f in flames:
		if is_instance_valid(f) and not f.out:
			out.append(f)
	return out


# ---------------------------------------------------------------- istasyondaki araç

func spawn_truck() -> Vehicle:
	var v := Vehicle.new()
	v.configure("itfaiye")
	v.controls_enabled = false
	v.transform = spot_xf()
	game.add_child(v)
	v.reset_physics_interpolation()
	truck = v
	return v


func parked(v: Vehicle) -> bool:
	return is_instance_valid(truck) and v == truck


func _update_truck(me: Node3D) -> void:
	var at := spot_xf().origin
	var d := Vector2(at.x - me.global_position.x, at.z - me.global_position.z).length()
	if is_instance_valid(truck):
		if truck == game.player or truck.is_destroyed or truck.global_position.distance_to(at) > 5.0:
			if truck != game.player and not game.abandoned.has(truck):
				game.abandoned.append(truck)
			truck = null
			_cd = REFILL
		elif d > FAR:
			truck.queue_free()
			truck = null
	elif d < NEAR and _cd <= 0.0 and (d > 70.0 or game.play_time < 8.0) and _clear(at):
		spawn_truck()


func _clear(p: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("vehicles"):
		if (n as Vehicle).global_position.distance_to(p) < 8.0:
			return false
	return true


# ---------------------------------------------------------------- nöbet

func _block_reason() -> String:
	if my_truck() == null:
		return "Yangın çağrıları için bir itfaiye aracına bin."
	if game.wanted.stars > 0:
		return "Aranırken itfaiye nöbeti alınamaz."
	if game.story.active or game.missions.active or game.race.active or game.vigilante.active or game.bounty.active or game.smuggling.active or (game.heist and game.heist.active) or (game.derby and game.derby.active) or (game.haul and game.haul.active) or (game.prison and game.prison.active) or (game.football and game.football.active) or (game.lunapark and game.lunapark.active) or (game.poyraz and game.poyraz.storm.active):
		return "Önce şu anki işini bitir."
	if game.sea.job() != null or game.air.job() != null:
		return "Önce şu anki işini bitir."
	if game.taxi.carrying:
		return "Önce yolcunu bırak."
	if game.cash_van and game.cash_van.state == "stopped":
		return "Önce para çantalarını topla."
	return ""


func start() -> bool:
	var why := _block_reason()
	if why != "":
		game.hud.show_message(why)
		return false
	active = true
	level = 1
	earned = 0
	put_out = 0
	_away_t = 0.0
	game.hud.flash_big("İTFAİYE", COLOR, 1.0)
	game.hud.show_message("Telsiz: yangın ihbarı! Dumanı izle, sol tıkla su topunu aç. G: nöbeti bırak.")
	Sfx.play("mission_start", Vector3.INF, -4.0)
	print("[itfaiye] basladi")
	return new_call()


## Oyuncudan SITE_MIN-SITE_MAX metre ötede, ana şehirde bir binanın önünde yangın çıkarır.
func new_call() -> bool:
	_clear_site()
	var me := game.current_target()
	var from: Vector3 = me.global_position if is_instance_valid(me) else Vector3.ZERO
	var best := Vector3.INF
	var out_dir := Vector3.ZERO
	for attempt in 60:
		var b := Vector2i(_rng.randi_range(0, City.GRID - 1), _rng.randi_range(0, City.GRID - 1))
		var c := Vector3((b.x + 0.5) * City.BLOCK, City.CURB_H, (b.y + 0.5) * City.BLOCK)
		var dirs := [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]
		var o: Vector3 = dirs[_rng.randi() % 4]
		var p := c + o * FACADE
		var d := Vector2(p.x - from.x, p.z - from.z).length()
		if d < SITE_MIN or d > SITE_MAX or p.distance_to(spot_xf().origin) < 60.0:
			continue
		var along := o.cross(Vector3.UP)
		var flat := true
		for k in range(-6, 7):
			if not _ground_ok(p + along * (k * 2.0)) or not _ground_ok(p + along * (k * 2.0) + o * 1.2):
				flat = false
				break
		if not flat:
			continue
		best = p
		out_dir = o
		break
	if best == Vector3.INF:
		end("Telsiz sustu: yangın ihbarı yok.")
		return false
	site = best
	site_out = out_dir
	_site_root = Node3D.new()
	_site_root.position = site
	add_child(_site_root)
	_make_site_fx()
	var along := site_out.cross(Vector3.UP)
	var n := flame_count_for(level)
	for k in n:
		var off := (float(k) - (n - 1) * 0.5) * 2.3 + _rng.randf_range(-0.3, 0.3)
		_add_flame(site + along * off + site_out * _rng.randf_range(-0.2, 0.6), _rng.randf_range(0.55, 0.8))
	phase = "yol"
	var dist := from.distance_to(site)
	time_left = dist / 11.0 + 30.0
	_spread_t = spread_time_for(level)
	objective = "İTFAİYE  ·  yangın %d  ·  yangın yerine yetiş" % level
	print("[itfaiye] cagri %d: %s (%d m, %d alev)" % [level, city.district_name(city.district_at(site)), roundi(dist), n])
	return true


func _add_flame(p: Vector3, hp: float) -> FireFlame:
	var f := FireFlame.new()
	f.hp = hp
	f.position = p
	add_child(f)
	flames.append(f)
	return f


func _make_site_fx() -> void:
	_smoke = CPUParticles3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.4
	sm.height = 2.6
	sm.radial_segments = 6
	sm.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_fog = true  # uzaktan (sisin ardından) da görünsün: yangının yerini gösterir
	sm.material = mat
	_smoke.mesh = sm
	_smoke.amount = 40
	_smoke.lifetime = 9.0
	_smoke.preprocess = 8.0  # ihbar gelir gelmez duman sütunu yükselmiş olsun
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_smoke.emission_box_extents = Vector3(5.0, 0.5, 5.0)
	_smoke.position = Vector3.UP * 3.0
	_smoke.direction = Vector3.UP
	_smoke.spread = 12.0
	_smoke.initial_velocity_min = 5.0
	_smoke.initial_velocity_max = 7.0
	_smoke.gravity = Vector3(0.6, 0.8, 0.3)
	_smoke.scale_amount_min = 2.0
	_smoke.scale_amount_max = 3.6
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.4))
	sc.add_point(Vector2(1.0, 3.2))
	_smoke.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(0.07, 0.065, 0.06, 0.92))
	g.set_color(1, Color(0.3, 0.3, 0.3, 0.0))
	g.add_point(0.5, Color(0.16, 0.15, 0.14, 0.7))
	_smoke.color_ramp = g
	_smoke.visibility_aabb = AABB(Vector3(-20, -2, -20), Vector3(50, 90, 50))
	_site_root.add_child(_smoke)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.5, 0.15)
	_light.omni_range = 16.0
	_light.shadow_enabled = false
	_light.position = site_out * 3.0 + Vector3.UP * 2.0
	_site_root.add_child(_light)


func _clear_site() -> void:
	for f in flames:
		if is_instance_valid(f):
			f.queue_free()
	flames.clear()
	if is_instance_valid(_site_root):
		_site_root.queue_free()
	_site_root = null
	_smoke = null
	_light = null
	site = Vector3.INF


func _done_site() -> void:
	var r := reward_for(level) + roundi(maxf(time_left, 0.0) * 3.0)
	game.economy.add(r)
	earned += r
	put_out += 1
	game.stats["itfaiye_sondurulen"] = int(game.stats.get("itfaiye_sondurulen", 0)) + 1
	game.stats["itfaiye_kazanc"] = int(game.stats.get("itfaiye_kazanc", 0)) + r
	game.stats["itfaiye_seviye"] = maxi(int(game.stats.get("itfaiye_seviye", 0)), level)
	game.hud.flash_big("YANGIN SÖNDÜ", COLOR, 1.2)
	game.hud.show_message("Yangın söndü! +%s. Telsiz yeni bir ihbar bekliyor (yangın %d)." % [Economy.fmt(r), level + 1])
	Sfx.play("mission_pass", Vector3.INF, -4.0)
	print("[itfaiye] yangin %d sondu (+%d)" % [level, r])
	if is_instance_valid(_smoke):
		_smoke.emitting = false
	if is_instance_valid(_light):
		_light.visible = false
	level += 1
	phase = "bekle"
	time_left = NEXT_DELAY
	objective = "İTFAİYE  ·  sıradaki ihbar bekleniyor"


func end(msg: String) -> void:
	if not active:
		return
	active = false
	phase = ""
	time_left = -1.0
	objective = ""
	spraying = false
	_stream.emitting = false
	_clear_site()
	if is_instance_valid(game.player) and game.player.type == "itfaiye":
		game.player.siren_on = false
	game.hud.show_message("%s  %d yangın söndürdün, toplam %s." % [msg, put_out, Economy.fmt(earned)] if put_out > 0 else msg)
	Sfx.play("mission_fail" if put_out == 0 else "checkpoint", Vector3.INF, -6.0)
	print("[itfaiye] bitti: %s (%d)" % [msg, put_out])


func reset() -> void:
	active = false
	phase = ""
	objective = ""
	time_left = -1.0
	spraying = false
	if _stream:
		_stream.emitting = false
	_clear_site()


# ---------------------------------------------------------------- döngü

func _physics_process(delta: float) -> void:
	prompt = ""
	_cd = maxf(_cd - delta, 0.0)
	var me := game.current_target()
	if not is_instance_valid(me):
		return
	_t -= delta
	if _t <= 0.0:
		_t = 0.5
		if enabled:
			_update_truck(me)
	var car := my_truck()
	if car != _last_car:
		_last_car = car
		if car and game.game_state == "play" and not _told:
			_told = true
			game.hud.show_message("İtfaiye aracı: sol tık (basılı) su topu, fareyle nişan al. G: yangın çağrılarını al.")
	_spray(car, delta)
	if game.game_state != "play":
		return
	if not active:
		if car and Input.is_action_just_pressed("vigilante") and not (game.snatch and game.snatch.state == "carry"):
			start()
		elif car:
			prompt = "G: Yangın çağrılarını al"
		return
	if car == null:
		_away_t += delta
		if _away_t > AWAY or (is_instance_valid(game.walker) and game.walker.is_destroyed):
			end("İtfaiye aracından ayrıldın, nöbet bitti.")
			return
	else:
		_away_t = 0.0
		if Input.is_action_just_pressed("vigilante") or Input.is_action_just_pressed("cancel_mission"):
			end("İtfaiye nöbetini bıraktın.")
			return
	if game.wanted.stars > 0:
		end("Aranıyorsun, itfaiye nöbeti bitti.")
		return
	if car:
		car.siren_on = phase == "yol"
	_burn(delta)
	match phase:
		"bekle":
			time_left -= delta
			if time_left <= 0.0:
				new_call()
		"yol":
			_fire_life(delta, false)
			time_left -= delta
			var who: Node3D = car if car else me
			if Vector2(who.global_position.x - site.x, who.global_position.z - site.z).length() < ARRIVE_R:
				_arrive("Yangın yerindesin: alevleri söndür!")
			elif time_left <= 0.0:
				var along := site_out.cross(Vector3.UP)
				for f in live_flames():
					f.grow(0.5)
				for k in 3:
					_spread(along)
				_arrive("Geç kaldın, yangın büyüdü! Hemen söndür.")
		"sondur":
			_fire_life(delta, true)
			var live := live_flames()
			if live.is_empty():
				_done_site()
				return
			time_left -= delta
			if live.size() >= MAX_FLAMES:
				end("Yangın kontrolden çıktı!")
			elif time_left <= 0.0:
				end("Yangını zamanında söndüremedin!")
			else:
				objective = "İTFAİYE  ·  yangın %d  ·  %d alev kaldı  (%s)" % [level, live.size(), Economy.fmt(reward_for(level))]


func _arrive(msg: String) -> void:
	phase = "sondur"
	time_left = FIGHT_TIME
	_spread_t = spread_time_for(level)
	game.hud.show_message(msg)
	Sfx.play("checkpoint", Vector3.INF, -6.0)
	print("[itfaiye] varis: %d alev" % live_flames().size())


## Alevler büyür; söndürme aşamasında güçlü bir alevin yanına yenisi sıçrar.
func _fire_life(delta: float, spreading: bool) -> void:
	var live := live_flames()
	var sprayed := spraying and aim_point != Vector3.INF
	for f in live:
		if not (sprayed and _flat(f.global_position, aim_point) < SPRAY_R):
			f.grow(GROW * delta)
	if is_instance_valid(_light):
		_light.visible = not live.is_empty()
		_light.light_energy = (1.2 + 0.25 * live.size()) * (0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.02))
	if is_instance_valid(_smoke):
		_smoke.emitting = not live.is_empty()
	if not spreading:
		return
	_spread_t -= delta
	if _spread_t <= 0.0:
		_spread_t = spread_time_for(level)
		_spread(site_out.cross(Vector3.UP))


func _spread(along: Vector3) -> void:
	var strong: Array[FireFlame] = []
	for f in live_flames():
		if f.hp > 0.8:
			strong.append(f)
	if strong.is_empty() or live_flames().size() >= MAX_FLAMES:
		return
	for attempt in 16:
		var src: FireFlame = strong[_rng.randi() % strong.size()]
		var p := src.position + along * (2.3 if _rng.randf() < 0.5 else -2.3) * _rng.randf_range(0.9, 1.2) + site_out * _rng.randf_range(-0.3, 1.2)
		if _flat(p, site) > 14.0 or not _ground_ok(p):
			continue
		var ok := true
		for f in live_flames():
			if _flat(f.position, p) < 1.6:
				ok = false
				break
		if ok:
			_add_flame(p, 0.45)
			return


## Alevlerin dibindeki yaya yanar.
func _burn(delta: float) -> void:
	_burn_t -= delta
	if _burn_t > 0.0:
		return
	_burn_t = 0.5
	var w := game.walker
	if not is_instance_valid(w) or w.is_destroyed:
		return
	for f in live_flames():
		if f.hp > 0.25 and _flat(f.global_position, w.global_position) < 1.3:
			w.take_hit(6.0, f.global_position)
			game.hud.show_message("Alevlerin içindesin! Uzaklaş.")
			return


## Alev buraya konabilir mi: altı düz kaldırım, üstü boş.
func _ground_ok(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 4.0, p + Vector3.DOWN * 1.0)
	q.collision_mask = 1
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return not h.is_empty() and absf(h.position.y - p.y) < 0.3


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ---------------------------------------------------------------- su topu

func _make_stream() -> void:
	_stream = CPUParticles3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	sm.radial_segments = 6
	sm.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = mat
	_stream.mesh = sm
	_stream.amount = 90
	_stream.lifetime = 1.2
	_stream.local_coords = false
	_stream.emitting = false
	_stream.direction = Vector3.FORWARD
	_stream.spread = 2.5
	_stream.initial_velocity_min = 25.0
	_stream.initial_velocity_max = 28.0
	_stream.gravity = Vector3(0, -6.0, 0)
	_stream.scale_amount_min = 0.7
	_stream.scale_amount_max = 1.6
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.6))
	sc.add_point(Vector2(1.0, 2.2))
	_stream.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(0.85, 0.93, 1.0, 0.85))
	g.set_color(1, Color(0.9, 0.95, 1.0, 0.25))
	_stream.color_ramp = g
	_stream.visibility_aabb = AABB(Vector3(-45, -20, -45), Vector3(90, 40, 90))
	add_child(_stream)


func nozzle(car: Vehicle) -> Vector3:
	if is_instance_valid(car.cannon):
		return car.cannon.global_transform * Vector3(0, 0.43, 1.05)
	return car.global_transform * Vector3(0, 2.9, -1.0)


func _spray(car: Vehicle, delta: float) -> void:
	var want := force_spray or (Input.is_action_pressed("fire") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	spraying = car != null and want and game.game_state == "play"
	aim_point = Vector3.INF
	if car == null:
		_stream.emitting = false
		return
	var from := nozzle(car)
	var aim := _aim(car, from)
	_turn_cannon(car, aim)
	if not spraying:
		_stream.emitting = false
		return
	var to := aim - from
	var d := minf(to.length(), RANGE)
	var dir := to.normalized()
	aim_point = from + dir * d
	# su yere ya da duvara çarpınca durur
	var hit := Combat.ray(get_world_3d(), from, aim_point, [car.get_rid()], 3)
	var struck: Vehicle = null
	if not hit.is_empty():
		aim_point = hit.position
		d = from.distance_to(aim_point)
		struck = hit.collider as Vehicle
	_stream.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.FORWARD), from)
	_stream.lifetime = clampf(d / 26.0 + 0.08, 0.15, 1.6)
	_stream.emitting = true
	for f in live_flames():
		if _flat(f.global_position, aim_point) < SPRAY_R and absf(f.global_position.y - aim_point.y) < 3.5:
			if f.douse(DOUSE * delta):
				Sfx.play("splash", f.global_position, -8.0, 1.6, 30.0)
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v and v != car and not v.remote and (v == struck or v.global_position.distance_to(aim_point) < 3.0):
			v.apply_central_force(Vector3(dir.x, 0.0, dir.z).normalized() * v.mass * 16.0)


## Nişan noktası: kamera ışınının çarptığı yer; ışına yakın bir alev varsa o alev.
func _aim(car: Vehicle, from: Vector3) -> Vector3:
	if force_aim != Vector3.INF:
		return force_aim
	var r := game.camera.aim_ray()
	var o: Vector3 = r[0]
	var dir: Vector3 = r[1]
	var best := Vector3.INF
	var best_a := ASSIST
	for f in live_flames():
		var p := f.global_position + Vector3.UP * 0.6
		if p.distance_to(from) > RANGE + 4.0:
			continue
		var a := dir.angle_to(p - o)
		if a < best_a:
			best_a = a
			best = p
	if best != Vector3.INF:
		return best
	var hit := Combat.ray(get_world_3d(), o, o + dir * 120.0, [car.get_rid()], 3)
	return hit.position if not hit.is_empty() else o + dir * 120.0


## Topu yalnızca dikey eksende hedefe çevirir.
func _turn_cannon(car: Vehicle, aim: Vector3) -> void:
	var c := car.cannon
	if not is_instance_valid(c):
		return
	var local: Vector3 = (c.get_parent() as Node3D).global_transform.affine_inverse() * aim
	var rel: Vector3 = local - c.position
	if Vector2(rel.x, rel.z).length() > 0.5:
		c.rotation.y = atan2(rel.x, rel.z)


# ---------------------------------------------------------------- harita

func blips() -> Array:
	var out := [[marker.global_position, COLOR, 6.0, false]]
	if active and site != Vector3.INF and phase != "bekle":
		out.append([site, COLOR, 9.0, true])
	return out
