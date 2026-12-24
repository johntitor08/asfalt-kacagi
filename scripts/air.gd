class_name Air
extends Node3D
## Havacılık: helipistlerdeki helikopterler, pilot lisansı, paraşütle isabetli iniş ödülü, uçuş alanının sınırı.
## Alt sistemler: AirTour (halkalardan geçilen hava turu), AirRescue (hava ambulansı), Seaplanes (deniz uçakları),
## AirMail (posta uçuşu). Pistlerin yapısı
## Helipads'te, uçuş HeliRig'de, paraşüt OnFoot'tadır.

const COLOR := Color(0.62, 0.78, 1.0)
const LICENCE := 5000
const DESK_R := 2.6
const NEAR := 300.0
const FAR := 400.0
const REFILL := 120.0
const BOUNDS := Rect2(-220.0, -340.0, City.COAST_X + 1820.0 + 220.0, 1720.0)
const REPAIR := 12             # onarım: eksik can puanı başına
## Paraşütle pistin ortasına iniş: [uzaklık, ödül, yazı]
const ACCURACY := [[2.5, 600, "TAM İSABET"], [7.0, 300, "İSABETLİ İNİŞ"], [16.0, 120, "PİSTE İNİŞ"]]
const JUMP_MIN := 45.0         # ödül için en az atlama yüksekliği

var game: Game
var enabled := true            # false (testler): kendiliğinden helikopter ve çağrı gelmez
var licence := false
var tour: AirTour
var rescue: AirRescue
var seaplanes: Seaplanes
var mail: AirMail
var helis: Array = []          # pist başına Vehicle ya da null
var desks: Array[WorldMarker] = []
var prompt := ""
var last_bonus := 0
var _cd: Array[float] = []
var _t := 0.0
var _told_fly := false
var _limit_cd := 0.0
var _walker: OnFoot


func _ready() -> void:
	for i in Helipads.PADS.size():
		helis.append(null)
		_cd.append(0.0)
		var m := WorldMarker.new()
		m.color = COLOR
		m.height = 5.0
		m.radius = 0.7
		m.label_size = 0.009
		m.label = "PİLOT LİSANSI"
		m.position = Helipads.desk(i)
		add_child(m)
		desks.append(m)
	tour = AirTour.new()
	rescue = AirRescue.new()
	seaplanes = Seaplanes.new()
	mail = AirMail.new()
	for s: Node in [tour, rescue, seaplanes, mail]:
		s.set("game", game)
		s.set("air", self)
		add_child(s)


# ---------------------------------------------------------------- ortak

## Oyuncunun uçurduğu helikopter ya da deniz uçağı (yoksa null).
func craft() -> Vehicle:
	var c := game.player
	return c if is_instance_valid(c) and c.air != null and not c.is_destroyed else null


## Oyuncunun uçurduğu helikopter (yoksa null).
func heli() -> Vehicle:
	var v := craft()
	return v if v != null and v.type == "heli" else null


func flying() -> bool:
	var v := craft()
	return v != null and v.air.flying()


## HUD'un göstereceği sürmekte olan hava işi (yoksa null).
func job() -> Variant:
	for s: Variant in [tour, rescue, mail]:
		if s.active:
			return s
	return null


func target() -> Vector3:
	if tour.active:
		return tour.gate_pos()
	if mail.active:
		return mail.target_pos()
	if rescue.active or rescue.pending:
		return rescue.target_pos()
	return Vector3.INF


## Parası yetiyorsa lisansı alır.
func buy_licence() -> bool:
	if licence:
		return false
	if game.economy.money < LICENCE:
		game.hud.show_message("Pilot lisansı %s. Paran yetmiyor." % Economy.fmt(LICENCE))
		Sfx.play("dry", Vector3.INF, -4.0)
		return false
	game.economy.add(-LICENCE)
	licence = true
	_show_desks()
	game.hud.flash_big("PİLOT LİSANSI ALINDI", COLOR, 1.8)
	game.hud.show_message("Artık helipistlerdeki bütün helikopterleri ve iskelelerdeki deniz uçaklarını uçurabilirsin. Helikopterdeyken telsizden ambulans çağrıları gelir.")
	Sfx.play("mission_pass", Vector3.INF, -4.0)
	game.saves.autosave()
	print("[hava] lisans alindi")
	return true


func _show_desks() -> void:
	for d in desks:
		d.visible = not licence


## Uçmasında sakınca yok mu? (lisansı var ya da hikâyede yanında pilot oturuyor)
func licensed() -> bool:
	return licence or game.story.has_pilot()


func parked(v: Vehicle) -> bool:
	return helis.has(v) or seaplanes.planes.has(v)


## Pistteki helikoptere ya da iskeledeki uçağa binildi: lisans yoksa suçtur. true: çalındı.
func take(v: Vehicle) -> bool:
	if licensed() or not parked(v):
		return false
	game.stats["calinan"] += 1
	game.wanted.add_heat(4.2, "Lisanssız uçuş: %s kaçırdın!" % ("uçağı" if v.type == "ucak" else "helikopteri"))
	return true


# ---------------------------------------------------------------- pistlerdeki helikopterler

func spot_xf(i: int) -> Transform3D:
	var pad: Array = Helipads.PADS[i]
	return Transform3D(Basis.looking_at(pad[2], Vector3.UP), (pad[0] as Vector3) + Vector3.UP * (HeliRig.SKID + 0.03))


func spawn(i: int) -> Vehicle:
	var v := Vehicle.new()
	v.configure("heli")
	v.body_color = Helipads.PADS[i][3]
	v.controls_enabled = false
	v.transform = spot_xf(i)
	game.add_child(v)
	v.reset_physics_interpolation()
	helis[i] = v
	return v


func _update_helis(me: Node3D) -> void:
	for i in helis.size():
		var at := spot_xf(i).origin
		var d := Vector2(at.x - me.global_position.x, at.z - me.global_position.z).length()
		if is_instance_valid(helis[i]):
			var v := helis[i] as Vehicle
			if v == game.player or v.is_destroyed or v.global_position.distance_to(at) > 5.0:
				if v != game.player and not game.abandoned.has(v):
					game.abandoned.append(v)
				helis[i] = null
				_cd[i] = REFILL
			elif d > FAR:
				v.queue_free()
				helis[i] = null
		elif d < NEAR and _cd[i] <= 0.0 and (d > 70.0 or game.play_time < 8.0) and _clear(at):
			spawn(i)


func _clear(p: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("vehicles"):
		if (n as Vehicle).global_position.distance_to(p) < 8.0:
			return false
	return true


# ---------------------------------------------------------------- döngü

func _physics_process(delta: float) -> void:
	prompt = ""
	_limit_cd -= delta
	for i in _cd.size():
		_cd[i] = maxf(_cd[i] - delta, 0.0)
	var me := game.current_target()
	if not is_instance_valid(me):
		return
	_t -= delta
	if _t <= 0.0:
		_t = 0.5
		if enabled:
			_update_helis(me)
			seaplanes.update(me)
	if game.walker != _walker:
		_walker = game.walker
		if is_instance_valid(_walker):
			_walker.touched_down.connect(_on_touched_down)
	if game.game_state != "play":
		return
	var v := craft()
	if v:
		_limits(v)
	if v and v.type == "ucak":
		seaplanes.tick(v)
		if not mail.active:
			mail.offer(v)
	elif v:
		_pad_service(v)
		_hints(v)
	elif is_instance_valid(_walker):
		if _walker.sky:
			prompt = "%d m   ·   %s" % [roundi(_walker.gap), "Boşluk: paraşütü aç" if _walker.chute == null else "WASD: süzül, Boşluk: fren, Shift: hızlı in"]
		else:
			_desk(_walker)


func _desk(w: OnFoot) -> void:
	if licence or w.in_car_anim():
		return
	for i in desks.size():
		if w.global_position.distance_to(Helipads.desk(i)) < DESK_R:
			prompt = "E: Pilot lisansı al (%s)" % Economy.fmt(LICENCE)
			if Input.is_action_just_pressed("talk"):
				buy_licence()
			return


## Uçuş alanının ucunda rüzgâr geri iter.
func _limits(v: Vehicle) -> void:
	var p := v.global_position
	var push := Vector3(maxf(BOUNDS.position.x - p.x, 0.0) + minf(BOUNDS.end.x - p.x, 0.0), 0.0,
		maxf(BOUNDS.position.y - p.z, 0.0) + minf(BOUNDS.end.y - p.z, 0.0))
	if push == Vector3.ZERO:
		return
	v.apply_central_force((push.limit_length(16.0) * 2.2 - v.linear_velocity * Vector3(0.4, 0, 0.4)) * v.mass)
	if _limit_cd <= 0.0:
		_limit_cd = 5.0
		game.hud.show_message("Uçuş alanının sonundasın: rüzgâr seni geri itiyor.")


## Hasarlı helikopter pistte onarılır.
func _pad_service(v: Vehicle) -> void:
	if not v.air.landed or v.health > 99.0 or game.wanted.stars > 0:
		return
	var pad: Vector3 = Helipads.PADS[Helipads.nearest(v.global_position)][0]
	if pad.distance_to(v.global_position) > 9.0:
		return
	var cost := maxi(roundi((100.0 - v.health) * REPAIR), 10)
	prompt = "E: Helikopteri onar (%s)" % Economy.fmt(cost)
	if Input.is_action_just_pressed("talk") and game.poyraz.pay(cost):
		v.repair_and_paint(v.body_color)
		Sfx.play("checkpoint", Vector3.INF, -6.0, 0.9)


func _hints(v: Vehicle) -> void:
	var r := v.air
	if r.over_water and r.agl < 7.0 and v.linear_velocity.y < 1.0 and not r.flooded:
		prompt = "SUYA ÇOK YAKINSIN: Boşluk ile tırman"
	elif r.rotor < 0.75 and r.landed:
		prompt = "Pervane hızlanıyor..."
	elif r.landed and prompt == "" and not _told_fly:
		prompt = "Boşluk: havalan"
	if not r.landed and r.agl > 12.0 and not _told_fly:
		_told_fly = true
		game.hud.show_message("Shift: alçal   ·   Boşluk: tırman   ·   F: paraşütle atla")


## Paraşütle indi: yüksekten atlayıp pistin ortasına yakın inene ödül.
func _on_touched_down(at: Vector3, speed: float) -> void:
	last_bonus = 0
	var w := _walker
	if not is_instance_valid(w) or w.is_destroyed or w.jump_height < JUMP_MIN or speed > OnFoot.SAFE_FALL or game.game_state != "play":
		return
	game.stats["parasut"] = int(game.stats.get("parasut", 0)) + 1
	game.life.fun(8.0)
	var pad: Vector3 = Helipads.PADS[Helipads.nearest(at)][0]
	var d := Vector2(at.x - pad.x, at.z - pad.z).length()
	if w.swimming or absf(at.y - pad.y) > 1.0:
		return
	for a: Array in ACCURACY:
		if d <= float(a[0]):
			last_bonus = a[1]
			game.economy.add(last_bonus)
			game.stats["hava_kazanc"] = int(game.stats.get("hava_kazanc", 0)) + last_bonus
			game.hud.flash_big("%s: +%s" % [a[2], Economy.fmt(last_bonus)], COLOR, 1.6)
			game.hud.show_message("Paraşütle pistin ortasına %.1f m uzağa indin." % d)
			Sfx.play("applause", Vector3.INF, -8.0)
			print("[hava] parasut isabeti %.1f m, %d" % [d, last_bonus])
			return


# ---------------------------------------------------------------- kayıt, harita

func get_state() -> Dictionary:
	return {"lisans": licence, "tur": tour.best, "tanitim": _told_fly, "ucak_tanitim": seaplanes._told}


func set_state(d: Dictionary) -> void:
	licence = bool(d.get("lisans", false))
	tour.best = float(d.get("tur", 0.0))
	_told_fly = bool(d.get("tanitim", false))
	seaplanes._told = bool(d.get("ucak_tanitim", false))
	_show_desks()


func reset() -> void:
	fail_jobs()
	for i in helis.size():
		if is_instance_valid(helis[i]) and helis[i] != game.player:
			(helis[i] as Vehicle).queue_free()
		helis[i] = null
		_cd[i] = 0.0
	seaplanes.reset()


## Yakalanma, hurda, hastane: süren hava işi biter.
func fail_jobs() -> void:
	tour.stop("")
	rescue.stop("")
	mail.stop("")


func blips() -> Array:
	var out := []
	var up := heli() != null
	for i in Helipads.PADS.size():
		out.append([Helipads.PADS[i][0], COLOR, 6.5, up and i == Helipads.nearest(game.player.global_position)])
	out.append_array(tour.blips())
	out.append_array(rescue.blips())
	out.append_array(seaplanes.blips())
	out.append_array(mail.blips())
	return out
