class_name Brawl
extends Node
## Yumruk dövüşü. Silah elde değilken: sol tık üçlü kombo (sol, sağ, tekme), sağ tık gard. Yumruklar
## öldürmez, bayıltır. Yayaların bir kısmı karşılık verir, kalanı kaçar; çevredekiler durup izler.
## Fitness becerisi yumruğu güçlendirir; vurdukça fitness artar. Adalardaki canavarlara da işler.

const REACH := 1.65
const DAMAGE := [12.0, 14.0, 24.0]
const RATE := [0.34, 0.36, 0.62]
const HIT_AT := 0.13          # yumruğun değdiği an
const CHAIN := 1.0            # bu süre içinde gelen vuruş komboyu sürdürür
const GUARD_K := 0.2          # gardı aşan hasar
const KO_LEFT := 12.0         # can buna inince bayılır
const KO_TIME := 9.0
const BRAVE := 0.45           # karşılık veren yayaların oranı

var game: Game
var guarding := false
var force_guard := false      # testler için
var combo := 0
var foe: Humanoid             # son vurulan ya da bize vuran
var last_hit := ""            # testler için: bos / ped / cop / gang / monster / car / gard / nakavt
var _cd := 0.0
var _chain := 0.0
var _pending := -1.0
var _kind := 0
var _stance := 0.0
var _hint := false


## Kavga sürüyor: selam verme gibi ipuçları gizlenir.
func busy() -> bool:
	return _stance > 0.0 or game.club.active or game.football.active


func can_fight() -> bool:
	var w := game.walker
	return game.game_state == "play" and is_instance_valid(w) and w.controls_enabled and not game.arsenal.armed() and not game.fire.has_cannon() \
		and not w.swimming and not w.skiing and not w.sky and not w.is_down and not w.is_destroyed and not w.in_car_anim() and not game.surf.riding() \
		and not game.street.playing() and not game.poyraz.busy() and not game.football.active


func _physics_process(delta: float) -> void:
	_cd = maxf(_cd - delta, 0.0)
	_chain = maxf(_chain - delta, 0.0)
	_stance = maxf(_stance - delta, 0.0)
	var w := game.walker
	if not is_instance_valid(w):
		guarding = false
		_pending = -1.0
		return
	if not can_fight():
		if guarding or _pending >= 0.0:
			guarding = false
			_pending = -1.0
		w.guarding = false
		w._visual.fight_pose(false, false)
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	guarding = force_guard or (captured and Input.is_action_pressed("aim"))
	w.guarding = guarding
	if guarding:
		w.strafe = true
		_stance = maxf(_stance, 0.5)
	w._visual.fight_pose(_stance > 0.0, guarding)
	if _pending >= 0.0:
		_pending -= delta
		if _pending < 0.0:
			_strike(w)
	if captured and Input.is_action_just_pressed("fire"):
		punch()


## Bir yumruk (ya da kombonun üçüncüsünde tekme) savurur. false: henüz vuramaz.
func punch() -> bool:
	var w := game.walker
	if _cd > 0.0 or not can_fight():
		return false
	combo = (combo + 1) % 3 if _chain > 0.0 else 0
	_kind = combo
	_cd = RATE[_kind]
	_chain = CHAIN + RATE[_kind]
	_pending = HIT_AT
	_stance = 3.0
	w._visual.punch(_kind)
	if game.online:
		game.online.shots += 1
	var t := _nearest(w, 3.0)
	if t:
		var to := t.global_position - w.global_position
		to.y = 0.0
		w.face_dir(to, 1.0, 1000.0)
		if to.length() > 1.05:
			w.lunge(to.normalized() * minf((to.length() - 0.95) / 0.14, 8.0), 0.14)
	elif game.camera:
		w.face_dir(Vector3.FORWARD.rotated(Vector3.UP, game.camera.yaw), 1.0, 1000.0)
	Sfx.play("whoosh", w.global_position + Vector3.UP * 1.4, -9.0, randf_range(0.95, 1.1) - 0.15 * int(_kind == 2), 4.0)
	return true


## Önümüzdeki (120°) ayakta duran en yakın kişi.
func _nearest(w: OnFoot, reach: float) -> Humanoid:
	var look := Vector3.FORWARD.rotated(Vector3.UP, game.camera.yaw)
	var best: Humanoid = null
	var bs := INF
	for n in get_tree().get_nodes_in_group("humans"):
		var h := n as Humanoid
		if h == null or h == w or h.is_down or h.is_destroyed or not h.visible or h is StoryNpc:
			continue
		var to := h.global_position - w.global_position
		if absf(to.y) > 1.3:
			continue
		to.y = 0.0
		var d := to.length()
		if d > reach or (d > 0.7 and to.normalized().dot(look) < 0.2 and to.normalized().dot(w.facing()) < 0.5):
			continue
		var s := d - to.normalized().dot(look) * 0.8 - (0.6 if h == foe else 0.0)
		if s < bs:
			bs = s
			best = h
	return best


func power(kind: int) -> float:
	var fit := game.life.level("fitness") if game.life.started else 0
	return float(DAMAGE[kind]) * (1.0 + 0.06 * fit)


func _strike(w: OnFoot) -> void:
	if game.football.boot(w):  # halı sahadaki topa vurur
		return
	var h := _nearest(w, REACH)
	if h == null:
		_strike_world(w)
		return
	last_hit = hit(h, power(_kind), w)
	game.hud.hit_marker()
	game.camera.add_shake(0.1 + 0.08 * _kind)


## Kimse yoksa araca gelebilir.
func _strike_world(w: OnFoot) -> void:
	last_hit = "bos"
	var a := w.global_position + Vector3.UP * 1.0
	var r := Combat.ray(game.get_world_3d(), a, a + w.facing() * 1.1, [w.get_rid()], 1 | 2)
	if r.is_empty():
		return
	var v := r["collider"] as Vehicle
	if v:
		last_hit = "car"
		v.take_damage(1.5)
		Sfx.play("crash_light", r["position"], -8.0, 1.2, 5.0)
		if v.is_police and not v.remote:
			game.wanted.add_heat(0.4, "Polis aracına vurdun!")
	else:
		Sfx.play("punch", r["position"], -10.0, 1.3, 4.0)


## Oyuncunun yumruğu birine değdi.
func hit(h: Humanoid, dmg: float, w: OnFoot) -> String:
	var from := w.global_position
	var at := h.global_position + Vector3.UP * 1.45
	foe = h
	if h.has_meta("canavar"):
		Sfx.play("punch", at, 0.0, randf_range(0.9, 1.05), 6.0)
		Combat.apply({"collider": h, "position": at}, dmg, from)
		return "monster"
	if h is Pedestrian and (h as Pedestrian).thief_run:  # kapkaççı ve ödül avı kaçağı: yere yatırır, öldürmez
		Sfx.play("punch", at, 0.0, 1.0, 6.0)
		return Combat.apply({"collider": h, "position": at}, minf(dmg, maxf(h.health - 1.0, 0.0)), from)
	if h is Gangster and (h as Gangster).fists == null:  # silahlı koruma, bekçi: yere serilince kalkmaz
		h._visual.flinch()
		Sfx.play("punch", at, 1.0, 1.0, 6.0)
		return Combat.apply({"collider": h, "position": at}, dmg * 1.4, from)
	var brain := brain_of(h)
	var k := brain.struck(from, h) if brain else 1.0
	h._visual.flinch()
	Sfx.play("punch", at, -7.0 if k < 1.0 else 1.0, randf_range(0.92, 1.1) * (0.85 if _kind == 2 else 1.0), 6.0)
	if game.life.started:
		game.life.learn("fitness", 0.8)
	var out := "gard" if k < 1.0 else _name(h)
	if not h.is_down:
		_crime(h)
	h.health = maxf(h.health - dmg * k, 1.0)
	h.hurt.emit(dmg * k)
	if h.health <= KO_LEFT:
		knock_out(h, from)
		return "nakavt"
	if h is Pedestrian:
		(h as Pedestrian).punched(w)
		_crowd(h)
	elif h is Gangster:
		(h as Gangster).alert()
	return out


static func brain_of(h: Humanoid) -> Fighter:
	if h is Pedestrian:
		return (h as Pedestrian).fighter
	return (h as Gangster).fists if h is Gangster else null


func _name(h: Humanoid) -> String:
	return "cop" if h is PoliceOfficer else ("gang" if h is Gangster or h.has_meta("bounty") else "ped")


## Suç: polise vurmak her zaman; sivile ilk vuruş, dövüşü o başlatmadıysa.
func _crime(h: Humanoid) -> void:
	if h is PoliceOfficer:
		game.wanted.add_heat(1.0, "Polise yumruk attın!")
	elif _name(h) == "ped" and not h.has_meta("yumruk"):
		h.set_meta("yumruk", true)
		if game.wanted.police_sees_player(45.0):
			game.wanted.add_heat(1.0, "Polisin önünde kavga çıkardın!")
		else:
			game.wanted.add_heat(0.2, "Bir sivile yumruk attın!")


func knock_out(h: Humanoid, from: Vector3) -> void:
	var away := h.global_position - from
	away.y = 0.0
	h.is_down = true
	h._down_t = KO_TIME
	h.velocity = away.normalized() * 2.4 + Vector3.UP * 2.0
	h.health = maxf(h.health, 40.0)
	h._set_pose(true)
	h._visual.fight_pose(false, false)
	Sfx.play("punch", h.global_position + Vector3.UP, 4.0, 0.75, 9.0)
	game.camera.add_shake(0.35)
	if h is Pedestrian:
		(h as Pedestrian).beaten(from)
	elif h is Gangster:
		(h as Gangster).beaten = true
	if game.club.owns(h):
		return
	Taunt.mark(h)
	game.stats["nakavt"] = int(game.stats.get("nakavt", 0)) + 1
	if game.life.started:
		game.life.learn("fitness", 4.0)


## Yapay zekânın yumruğu hedefe ulaştı (Fighter çağırır).
static func land(by: Humanoid, foe_: Node3D, dmg: float, kind: int) -> void:
	var at := by.global_position + Vector3.UP * 1.4 - by._visual.global_basis.z * 0.5
	if foe_ is OnFoot:
		var w := foe_ as OnFoot
		if w.is_down or w.is_destroyed:
			return
		var to := by.global_position - w.global_position
		var block := w.guarding and w.facing().dot((to * Vector3(1, 0, 1)).normalized()) > 0.2
		Sfx.play("punch", at, -6.0 if block else 1.0, randf_range(0.9, 1.1), 6.0)
		w._visual.flinch()
		var b := w.game_brawl()
		if b:
			b.foe = by
			b._stance = 3.0
			b.take(w, dmg * (GUARD_K if block else (1.5 if kind == 2 else 1.0)), by)
	elif foe_ is Vehicle:
		(foe_ as Vehicle).take_damage(1.5)
		Sfx.play("crash_light", at, -8.0, 1.2, 5.0)


## Oyuncu yumruk yedi. Kulüpte yenilgi sayılır; sokakta can biterse hastanelik olur.
func take(w: OnFoot, dmg: float, by: Humanoid) -> void:
	if game.club.owns(by) and w.health - dmg <= FightClub.LOSE_AT:
		game.club.lose("Yere serildin.")
		return
	w.take_hit(dmg, by.global_position)
	if not _hint and not game.arsenal.armed():
		_hint = true
		game.hud.show_message("Sol tık: yumruk   ·   Sağ tık: gard al")


## Çevredeki yayalar durup izler; dibindekiler uzaklaşır.
func _crowd(h: Humanoid) -> void:
	for p in game.peds.peds:
		if not is_instance_valid(p) or p == h or p.is_down or p.posted or p.fighter != null or p.pause_t > 0.0:
			continue
		var d := h.global_position - p.global_position
		d.y = 0.0
		if d.length() < 4.5:
			p.flee(h.global_position, 1.6)
		elif d.length() < 15.0 and (p.look_seed / 7) % 10 < 7:
			p.pause_t = 5.0
			p.post_face = d.normalized()
			p.set_emote("yes" if (p.look_seed / 3) % 2 == 0 else "no")
