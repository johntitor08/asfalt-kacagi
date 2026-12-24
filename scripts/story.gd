class_name Story
extends Node3D
## Hikâye modu: "Kayıp Defter". Bölümler StoryData'dadır. Sıradaki bölümün kişisi haritada HİKÂYE işaretiyle
## bekler; yanına gidip E ile konuşunca bölüm başlar, aşamaları sırayla oynanır. Yüz yüze konuşmalarda game_state
## "story" olur (kontroller ve öteki sistemler durur). Bölüm bitince ilerleme kaydedilir; başarısız olunca
## baştan ya da bölümün son "cp" noktasından yeniden denenir.
## Her aşama türü için iki işlev vardır: _begin_<tür> (bir kez) ve _do_<tür> (her fizik karesi).

const COLOR := StoryData.COLOR
const TALK_FOOT := 3.4
const TALK_CAR := 11.0
const SHOW := 150.0            # kişiler bu uzaklıkta belirir
const CATCH_HEALTH := 30.0     # kovalanan araç bu canın altında durur
const TAIL_NEAR := 17.0
const TAIL_FAR := 115.0
const FLEE_FROM := 45.0        # Cevat, oyuncu bu kadar yaklaşınca koşmaya başlar
const FLEE_MAX := 95.0

var game: Game
var city: City
var enabled := true            # false (testler): işaret çıkmaz, bölüm kendiliğinden sunulmaz
var talk: StoryTalk
var chapter := 0               # sıradaki bölüm (CHAPTERS.size(): hikâye bitti)
var ending := ""               # "teslim" / "para"
var resume := -1               # yarıda kalan bölümün sürdürüleceği aşama (-1: baştan)

# HUD'un okuduğu iş bilgileri
var active := false
var objective := ""
var time_left := -1.0
var target_pos := Vector3.ZERO
var has_target := false
var prompt := ""

var stage := 0
var st := {}                   # süren aşama
var npcs := {}                 # kişi -> StoryNpc
var giver: WorldMarker
var beacon: WorldMarker
var suspect: Vehicle           # kovalanan ya da izlenen araç
var sai: RacerAI
var _arrow: Label3D            # o aracın üstündeki ok
var guards: Array[Gangster] = []
var pursuers: Array[Vehicle] = []
var suspicion := 0.0
var crates: Array = []         # denizdeki kasalar: {node, box, pos}
var last_end := ""             # test: son bölümün nasıl bittiği

var _cd := 0.0
var _called := false          # ilk telefon çaldı mı?
var _call_t := 0.0
var _t := 0.0                  # aşamanın süresi
var _lost := 0.0
var _flip := 0.0
var _nodes: Array[Vector2i] = []
var _looks := {}
var _prop: Node3D
var _arac_pos := Vector3.INF   # durdurulan aracın yanı ("@arac")
var _pursuer_cd := 0.0
var _pursuers_left := 0
var _leftover: Array[Node3D] = []
var _cam_on := false
var _scene_people: Array = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	add_to_group("gunfire_listeners")
	talk = StoryTalk.new()
	add_child(talk)
	talk.spoke.connect(_on_spoke)
	giver = WorldMarker.new()
	giver.color = COLOR
	giver.height = 34.0
	giver.radius = 0.9
	giver.label = "HİKÂYE"
	giver.label_size = 0.014
	giver.visible = false
	add_child(giver)
	beacon = WorldMarker.new()
	beacon.color = COLOR
	beacon.height = 80.0
	beacon.radius = 1.3
	beacon.visible = false
	add_child(beacon)


# ---------------------------------------------------------------- durum

func finished() -> bool:
	return chapter >= StoryData.CHAPTERS.size()


func data() -> Dictionary:
	return StoryData.CHAPTERS[chapter]


func loc(key: String) -> Vector3:
	return _arac_pos if key == "@arac" else StoryData.at(city, key)


## Helikopterde yanımızda pilot var: lisans sorulmaz.
func has_pilot() -> bool:
	return active and String(st.get("yolcu", "")) == "selin"


func giver_pos() -> Vector3:
	return loc(data().asama[resume].cp if resume >= 0 else data().yer)


## Bölüm neden başlatılamaz ("" : başlatılabilir)?
func block() -> String:
	if game.online.active:
		return "Hikâye yalnızca tek kişilik oyunda sürer."
	if game.cash_van.state == "stopped":
		return "Önce para çantalarını topla."
	return game.sea.busy()


func offered() -> bool:
	return enabled and not active and not finished() and not game.online.active


# ---------------------------------------------------------------- döngü

func _physics_process(delta: float) -> void:
	prompt = ""
	_cd -= delta
	_tidy()
	if talk.open and _cam_on:
		game.camera.focus_on = true
	var me := game.current_target()
	var playing := game.game_state == "play"
	giver.visible = offered() and playing
	beacon.visible = active and has_target and playing and not String(st.t) in ["kov", "izle", "yakala"]
	if beacon.visible:
		beacon.global_position = target_pos
	if talk.open:
		_guard_talk(me)
		return
	if not playing or not is_instance_valid(me):
		return
	if not active:
		if offered():
			_offer(me)
			_ring(delta)
		return
	if Input.is_action_just_pressed("cancel_mission"):
		fail("Bölümü bıraktın.")
		return
	_t += delta
	if st.has("sure"):
		time_left -= delta
		if time_left <= 0.0:
			fail("Süre doldu.")
			return
	_passenger()
	_run_pursuers(me, delta)
	if has_method("_do_" + String(st.t)):
		call("_do_" + String(st.t), me, delta)


## Hikâyeye hiç başlamamış oyuncuyu Nermin Usta arar (oyun açıldıktan biraz sonra, bir kez).
func _ring(delta: float) -> void:
	if _called or chapter > 0 or resume >= 0:
		return
	_call_t += delta
	if _call_t > 12.0 and game.wanted.stars == 0 and block() == "":
		_called = true
		talk.radio(StoryData.CALL)


## Sıradaki bölümün kişisi (ya da sürdürme noktası): E ile başlar.
func _offer(me: Node3D) -> void:
	var p := giver_pos()
	giver.global_position = p
	if resume < 0:
		_need(data().veren, p, me)
	if _cd > 0.0 or not _near(me, p):
		return
	var ch := "%d/%d: %s" % [chapter + 1, StoryData.CHAPTERS.size(), data().isim]
	prompt = ("E: Bölümü kaldığı yerden sürdür  (%s)" % ch) if resume >= 0 else ("E: %s ile konuş  (Hikâye %s)" % [StoryData.PEOPLE[data().veren].isim, ch])
	if Input.is_action_just_pressed("talk"):
		var why := block()
		if why != "":
			game.hud.show_message(why)
			return
		begin()


func _near(me: Node3D, p: Vector3) -> bool:
	var d := me.global_position - p
	if absf(d.y) > 4.0:
		return false
	var flat := Vector2(d.x, d.z).length()
	if me is Vehicle:
		return flat < TALK_CAR and (me as Vehicle).linear_velocity.length() < 2.5
	return flat < TALK_FOOT and not (me as OnFoot).in_car_anim() and not (me as OnFoot).is_down


## Bölümü başlatır (sürdürülüyorsa giriş konuşması olmadan).
func begin() -> void:
	active = true
	_called = true
	talk.clear_radio()
	last_end = ""
	prompt = ""
	game.clear_waypoint()
	if resume >= 0:
		_title()
		_enter(resume)
		return
	st = {"t": "bekle"}
	has_target = false
	objective = ""
	converse(data().giris, func() -> void:
		_title()
		_enter(0))


func _title() -> void:
	game.hud.flash_big(data().ad, COLOR, 2.2)
	Sfx.play("mission_start")
	print("[hikaye] bolum %d: %s" % [chapter + 1, data().ad])


## k. aşamaya geçer; aşama kalmadıysa bölüm biter.
func _enter(k: int) -> void:
	_drop_stage()
	if k >= (data().asama as Array).size():
		_complete()
		return
	stage = k
	st = data().asama[k]
	_t = 0.0
	_lost = 0.0
	_flip = 0.0
	if st.has("cp"):
		resume = k
	time_left = float(st.sure) if st.has("sure") else -1.0
	objective = _line(String(st.get("gorev", "")))
	has_target = st.has("yer")
	if has_target:
		target_pos = loc(st.yer)
	if bool(st.get("silah", false)):
		var a := game.arsenal
		a.owned[0] = true
		a.reserve[0] = maxi(a.reserve[0], 48)
		if a.current < 0:
			a.current = 0
	_pursuers_left = int(st.get("takipci", 0))
	_pursuer_cd = 6.0
	print("[hikaye] asama %d: %s" % [k, st.t])
	if st.t == "git" and st.has("metin"):
		talk.radio(st.metin, st.get("yolcu", ""))
	if has_method("_begin_" + String(st.t)):
		call("_begin_" + String(st.t))


func _next() -> void:
	if active:
		_enter(stage + 1)


func _line(t: String) -> String:
	return "HİKÂYE  ·  %s" % t


func _complete() -> void:
	var pay := int(data().odul)
	var title: String = data().isim
	_close(true)
	chapter += 1
	resume = -1
	last_end = "tamam"
	_cd = 3.0
	game.economy.add(pay)
	game.stats["hikaye_kazanc"] = int(game.stats.get("hikaye_kazanc", 0)) + pay
	game.life.fun(15.0)
	Sfx.play("mission_pass")
	if finished():
		_finale()
	else:
		game.hud.flash_big("BÖLÜM TAMAM: +%s" % Economy.fmt(pay), COLOR, 2.2)
		var nxt: Dictionary = data()
		game.hud.show_message("%s bitti. Sıradaki bölüm: %s (%s)." % [title, nxt.isim, StoryData.PEOPLE[nxt.veren].isim])
	print("[hikaye] bolum %d bitti" % chapter)
	game.saves.autosave.call_deferred()


func _finale() -> void:
	game.hud.flash_big("KAYIP DEFTER: SON", COLOR, 4.0)
	Sfx.play("applause", Vector3.INF, -6.0)
	if ending == "para":
		game.hud.show_message("Hikâyeyi bitirdin. Cevat kaçtı, para sende kaldı.")
		return
	var car := {"tur": "sport", "renk": Color(0.95, 0.78, 0.2), "can": 100.0, "mod": {"motor": 3, "fren": 3, "zirh": 2, "nitro": true, "lastik": true}}
	for i in game.garage.slots.size():
		for k in Garage.SLOTS:
			if game.garage.slots[i][k] == null:
				game.garage.slots[i][k] = car
				game.hud.show_message("Hikâyeyi bitirdin! Yusuf'un arabası artık senin: %s." % game.garage.name_of(i))
				return
	game.economy.add(12000)
	game.hud.show_message("Hikâyeyi bitirdin! Garajların dolu: Yusuf arabasını satıp parasını sana verdi.")


func fail(reason: String) -> void:
	if not active:
		return
	var again := resume >= 0
	_close()
	last_end = "basarisiz"
	_cd = 2.0
	if reason != "":
		game.hud.show_message("%s  %s" % [reason, "HİKÂYE işaretinden kaldığın yerden sürdürebilirsin." if again else "HİKÂYE işaretinden yeniden deneyebilirsin."])
		Sfx.play("mission_fail", Vector3.INF, -4.0)
	print("[hikaye] basarisiz: %s" % reason)


## Bölümle ilgili her şeyi kapatır (ilerlemeye dokunmaz).
func _close(keep_radio := false) -> void:
	_drop_stage()
	_calm_pursuers()
	if talk.open:
		talk.close()
		_end_talk()
	if not keep_radio:
		talk.clear_radio()
	_unseat()
	active = false
	st = {}
	objective = ""
	time_left = -1.0
	has_target = false
	_arac_pos = Vector3.INF
	_scene_people = []


## Aşamanın dünyaya koyduklarını toplar.
func _drop_stage() -> void:
	if st.has("yolcu"):
		_unseat()
	for g in guards:
		if is_instance_valid(g):
			g.set_physics_process(true)
			_leftover.append(g)
	guards.clear()
	_release_suspect()
	if is_instance_valid(_prop):
		_prop.queue_free()
	_prop = null
	for c: Dictionary in crates:
		(c.node as Node3D).queue_free()
	crates.clear()
	if st.has("takipci"):
		_calm_pursuers()


func reset() -> void:
	if active or talk.open:
		_close()
	for n: Node3D in npcs.values() + _leftover:
		if is_instance_valid(n):
			n.queue_free()
	npcs.clear()
	_leftover.clear()
	talk.clear_radio()
	_cd = 0.0
	_called = false
	_call_t = 0.0


func get_state() -> Dictionary:
	return {"bolum": chapter, "son": ending, "devam": resume}


func set_state(d: Dictionary) -> void:
	chapter = clampi(int(d.get("bolum", 0)), 0, StoryData.CHAPTERS.size())
	ending = String(d.get("son", ""))
	resume = int(d.get("devam", -1))
	if finished() or resume >= (data().asama as Array).size() or (resume >= 0 and not (data().asama[resume] as Dictionary).has("cp")):
		resume = -1


# ---------------------------------------------------------------- kişiler

## Kişi yerinde dursun (oyuncu yakınsa belirir, yüzünü oyuncuya döner).
func _need(kim: String, p: Vector3, me: Node3D, near := SHOW) -> StoryNpc:
	var n: StoryNpc = npcs.get(kim)
	if not is_instance_valid(n):
		if me.global_position.distance_to(p) > near:
			return null
		n = StoryNpc.make(city, kim, p)
		game.add_child(n)
		n.reset_physics_interpolation()
		npcs[kim] = n
	var face := me.global_position - p
	face.y = 0.0
	n.stand(p, face.normalized() if face.length() > 0.5 and face.length() < 40.0 else n.hail_face)
	n.set_meta("gerek", Engine.get_physics_frames())
	return n


## Artık gerekmeyen kişiler oyuncu uzaklaşınca silinir; geride kalan adamlar ve araçlar da öyle.
func _tidy() -> void:
	if Engine.get_physics_frames() % 20 != 0:
		return
	var me := game.current_target()
	for k: String in npcs.keys():
		if not is_instance_valid(npcs[k]):
			npcs.erase(k)
			continue
		var n: StoryNpc = npcs[k]
		var chase := active and String(st.t) == "yakala"
		if Engine.get_physics_frames() - int(n.get_meta("gerek", 0)) > 30 and not talk.open and not chase \
				and (not is_instance_valid(me) or me.global_position.distance_to(n.global_position) > 45.0):
			n.queue_free()
			npcs.erase(k)
	var keep: Array[Node3D] = []
	for n in _leftover:
		if not is_instance_valid(n) or n == game.player:
			continue
		var far := not is_instance_valid(me) or n.global_position.distance_to(me.global_position) > 150.0
		if far or (n is Gangster and (n as Gangster).wants_despawn):
			n.queue_free()
		else:
			if n is Gangster:
				(n as Gangster).target = null  # iş bitti: yerlerine dönerler
			keep.append(n)
	_leftover = keep


func _look(kim: String) -> HumanModel:
	if not _looks.has(kim):
		var m := HumanModel.new()
		StoryData.dress(kim, m)
		_looks[kim] = m
	return _looks[kim]


func _exit_tree() -> void:
	for m: HumanModel in _looks.values():
		m.free()
	_looks.clear()


## Aşamanın yolcusu, oyuncunun bindiği araçta yanına oturur.
func _passenger() -> void:
	var kim := String(st.get("yolcu", ""))
	var car := game.player
	if kim != "" and is_instance_valid(car) and _fits(car, st.arac) and String(car.get_meta("hikaye_yolcu", "")) != kim:
		_unseat()
		car.set_rider(_look(kim))
		car.set_meta("hikaye_yolcu", kim)


func _unseat() -> void:
	for n in get_tree().get_nodes_in_group("vehicles"):
		if n.has_meta("hikaye_yolcu"):
			n.remove_meta("hikaye_yolcu")
			(n as Vehicle).set_rider(null)


static func _fits(car: Vehicle, kind: String) -> bool:
	match kind:
		"araba":
			return car.boat == null and car.air == null and car.moto == null
		"tekne":
			return car.boat != null
		"heli":
			return car.type == "heli"
	return true


# ---------------------------------------------------------------- konuşma

## Yüz yüze konuşma: oyun durmaz ama oyuncunun kontrolleri kapanır, kamera konuşana döner.
func converse(lines: Array, done: Callable, options: Array = []) -> void:
	if lines.is_empty():
		done.call()
		return
	game.game_state = "story"
	game._set_controls(false)
	game.sfx.horn_player.stop()
	game.hud.visible = false
	for n: Variant in npcs.values():
		if is_instance_valid(n):
			(n as StoryNpc).show_name(false)
	talk.start(lines, func() -> void:
		_end_talk()
		done.call(), options)


func _end_talk() -> void:
	if game.game_state == "story":
		game.game_state = "play"
		game._set_controls(true)
		game.hud.visible = true
	_cam_on = false
	game.camera.focus_on = false
	for n: Variant in npcs.values():
		if is_instance_valid(n):
			(n as StoryNpc).show_name(true)
			(n as StoryNpc).set_emote("")


## Konuşurken de başa iş gelebilir: araba çarptı, araç yandı.
func _guard_talk(me: Node3D) -> void:
	if is_instance_valid(me) and not TargetUtil.is_dead(me):
		return
	var on_foot := is_instance_valid(game.walker)
	fail("")
	if talk.open:
		talk.close()
		_end_talk()
	if on_foot:
		game._on_walker_died()
	else:
		game._on_player_destroyed()


func _on_spoke(kim: String) -> void:
	var w := game.walker
	var n: StoryNpc = npcs[kim] if is_instance_valid(npcs.get(kim)) else null
	if n:
		var other := n.global_position + n.hail_face * 3.0
		for p: Array in _scene_people:
			if p[0] != kim and is_instance_valid(npcs.get(p[0])):
				other = (npcs[p[0]] as StoryNpc).global_position
		_frame(n.face_point(), other)
		n.set_emote(["yes", "give", "no", ""][_rng.randi() % 4])
	elif kim == "sen" and is_instance_valid(w) and not w.swimming:
		var to := Vector3.INF
		for m: Variant in npcs.values():
			if is_instance_valid(m) and (m as Node3D).global_position.distance_to(w.global_position) < 12.0:
				to = (m as Node3D).global_position
		if to != Vector3.INF:
			var d := to - w.global_position
			w._visual.rotation.y = atan2(-d.x, -d.z)
			_frame(w.global_position + Vector3.UP * 1.62, to)


## Kamera: yüzün önünden, konuşulan kişinin yanından.
func _frame(face: Vector3, other: Vector3) -> void:
	var dir := other - face
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.2 else Vector3.FORWARD
	var at := face + dir.rotated(Vector3.UP, 0.78) * 2.3 + Vector3.UP * 0.1
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(face, at, 1))
	if not hit.is_empty():
		at = face.lerp(hit.position, 0.85)
	game.camera.focus_xf = Transform3D(Basis.looking_at(face - Vector3.UP * 0.34 - at, Vector3.UP), at)
	_cam_on = true


# ---------------------------------------------------------------- aşamalar

func _lose_police() -> bool:
	objective = _line("Önce polisi atlat" if game.wanted.stars > 0 else String(st.gorev))
	return game.wanted.stars == 0


func _do_konus(me: Node3D, _delta: float) -> void:
	var p := loc(st.yer)
	var n := _need(st.kim, p, me)
	var k := 0
	for other: String in st.get("yan", []):
		k += 1
		_need(other, p + Vector3(1.5 * k, 0, 0.2), me)
	if not _lose_police() or n == null or not _near(me, p):
		return
	prompt = "E: %s ile konuş" % StoryData.PEOPLE[st.kim].isim
	if Input.is_action_just_pressed("talk"):
		converse(st["metin_" + ending] if st.has("metin_" + ending) else st.metin, _next)


func _do_git(me: Node3D, _delta: float) -> void:
	var p := loc(st.yer)
	var kind := String(st.get("arac", ""))
	var car := game.player
	if kind != "" and (not is_instance_valid(car) or not _fits(car, kind)):
		_need_ride(kind, me)
		return
	target_pos = p
	var d := Vector2(me.global_position.x - p.x, me.global_position.z - p.z).length()
	if d > float(st.r):
		objective = _line(String(st.gorev))
		return
	if not _lose_police():
		return
	if _pursuer_near(me) < 45.0:
		objective = _line("Önce peşindekilerden kurtul")
	elif kind == "heli" and not car.air.landed:
		objective = _line("Piste in")
	elif bool(st.get("dur", false)) and car.linear_velocity.length() > 2.5:
		objective = _line("Dur")
	else:
		_next()


## Aşamanın istediği araç: tekne ve helikopter için en yakını gösterir (bağlı yeri boşsa getirir).
func _need_ride(kind: String, me: Node3D) -> void:
	if kind == "araba" or kind == "":
		objective = _line("Bir arabaya bin")
		return
	var boat := kind == "tekne"
	var sys: Variant = game.sea if boat else game.air
	var home: Vector3 = sys.spot_xf(0).origin
	var parked: Array = sys.boats if boat else sys.helis
	objective = _line("Marina'dan bir tekneye bin" if boat else "Helikoptere bin")
	if me.global_position.distance_to(home) < 200.0 and not is_instance_valid(parked[0]) and sys._clear(home):
		sys.spawn(0)
	target_pos = home
	var bd := INF
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v.is_destroyed or v.remote or v.is_police or (v.boat == null if boat else v.type != "heli"):
			continue
		var d := v.global_position.distance_to(me.global_position)
		if d < bd:
			bd = d
			target_pos = v.global_position


# ---------------- yolcu al

func _begin_bindir() -> void:
	if not bool(st.get("kamyonet", false)):
		return
	var p := city.lane_point(Vector2i(48, 4), Vector2i(49, 4), 38.0)
	for c: Vehicle in game.abandoned:  # yeri dolu olmasın
		if is_instance_valid(c) and c != game.player and c.global_position.distance_to(p) < 7.0:
			c.queue_free()
	_clear_road(p, 9.0)
	var car := _car("pickup", Color(0.5, 0.22, 0.16), p, Vector3(1, 0, 0))
	car.controls_enabled = false
	car.protected = false
	car.remove_meta("suspect")
	game.abandoned.append(car)


func _do_bindir(me: Node3D, _delta: float) -> void:
	var p := loc(st.yer)
	var n := _need(st.kim, p, me)
	target_pos = p
	var car := game.player
	if not is_instance_valid(car) or not _fits(car, "araba"):
		_need_ride("araba", me)
		return
	if _lose_police() and n != null and _near(car, p):
		n.queue_free()
		npcs.erase(st.kim)
		Sfx.play("door", p, -3.0, 1.0, 4.0)
		_next()


# ---------------- eşya

const PROPS := {"zarf": [Vector3(0.36, 0.06, 0.26), Color(0.85, 0.75, 0.55)], "kasa": [Vector3(0.7, 0.55, 0.5), Color(0.22, 0.26, 0.24)],
	"kutu": [Vector3(0.42, 0.26, 0.3), Color(0.55, 0.2, 0.15)]}


static func _block(parent: Node3D, size: Vector3, at: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = HumanModel.mat(col)
	mi.mesh = bm
	mi.position = at
	parent.add_child(mi)
	return mi


func _begin_al() -> void:
	_prop = Node3D.new()
	var size: Vector3 = PROPS[st.esya][0]
	var col: Color = PROPS[st.esya][1]
	_block(_prop, size, Vector3.UP * size.y * 0.5, col)
	if st.esya != "zarf":  # kapak çizgisi ve kilit
		_block(_prop, Vector3(size.x * 1.04, 0.03, size.z * 1.04), Vector3.UP * size.y * 0.72, col.darkened(0.4))
		_block(_prop, Vector3(0.09, 0.1, 0.03), Vector3(0, size.y * 0.66, size.z * 0.53), Color(0.85, 0.7, 0.3))
	game.add_child(_prop)
	_prop.global_position = target_pos


func _do_al(me: Node3D, _delta: float) -> void:
	var d := me.global_position - target_pos
	var flat := Vector2(d.x, d.z).length()
	if me is Vehicle:
		if flat < 12.0:
			prompt = "İn ve eşyayı al"
		return
	var w := me as OnFoot
	if flat > 2.6 or absf(d.y) > 2.5 or w.is_down or w.in_car_anim():
		return
	prompt = "E: Al"
	if Input.is_action_just_pressed("talk"):
		Sfx.play("money", Vector3.INF, -6.0, 0.8)
		_next()


# ---------------- araçlar

func _car(type: String, col: Color, pos: Vector3, dir: Vector3) -> Vehicle:
	var v := Vehicle.new()
	v.configure(type)
	v.body_color = col
	v.protected = true
	v.set_meta("suspect", true)
	v.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), pos + Vector3.UP * 0.9)
	game.add_child(v)
	v.reset_physics_interpolation()
	return v


func _clear_road(pos: Vector3, r := 12.0) -> void:
	for c in game.traffic.cars:
		if is_instance_valid(c) and c.global_position.distance_to(pos) < r:
			c.queue_free()


## Aracı verilen kavşaklardan geçen rotada süren bir sürücü oturtur.
func _drive(v: Vehicle, nodes: Array, skill: float, kim := "") -> void:
	var pts := PackedVector3Array()
	for k in range(1, nodes.size()):
		pts.append(city.node_pos(nodes[k]))
	sai = RacerAI.new()
	sai.setup(v, city, nodes[0], nodes[1])
	sai.skill = skill
	sai.set_route(pts, city.node_pos(nodes[0]), 2.8)
	sai.racing = true
	v.ai = sai
	v.add_child(sai)
	v.set_driver(_look(kim) if kim != "" else null, _rng)
	_arrow = Label3D.new()
	_arrow.text = "▼"
	_arrow.font_size = 96
	_arrow.outline_size = 20
	_arrow.fixed_size = true  # uzaktan da aynı büyüklükte görünür
	_arrow.pixel_size = 0.0006
	_arrow.modulate = COLOR
	_arrow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_arrow.position.y = 3.1
	v.add_child(_arrow)
	suspect = v
	has_target = true
	target_pos = v.global_position


## Kaçan araç: oyuncunun 80-160 m ötesinde, rastgele kavşaklardan kaçar (Vigilante gibi).
func _begin_kov() -> void:
	var me := game.current_target()
	var info := {}
	for r: Vector2 in [Vector2(80, 160), Vector2(50, 280)]:
		if info.is_empty():
			info = Havaray.spawn_clear(city, me.global_position, r.x, r.y)
	if info.is_empty():
		fail.call_deferred("Araç bulunamadı.")
		return
	_nodes = [info["from"], info["to"]]
	_extend(24)
	_clear_road(info["pos"])
	var v := _car(st.tur, st.renk, info["pos"], info["dir"])
	v.linear_velocity = (info["dir"] as Vector3) * 8.0
	_drive(v, _nodes, float(st.hiz), "cevat" if st.tur == "sport" else "")


func _extend(n: int) -> void:
	for k in n:
		var cur := _nodes[_nodes.size() - 1]
		var prev := _nodes[_nodes.size() - 2]
		var recent := _nodes.slice(maxi(_nodes.size() - 8, 0))
		var opts: Array[Vector2i] = []
		for nb in city.neighbors(cur):
			if nb != prev and not recent.has(nb) and not Havaray.blocks(cur, nb):
				opts.append(nb)
		if opts.is_empty():
			for nb in city.neighbors(cur):
				if nb != prev:
					opts.append(nb)
		var straight := cur + (cur - prev)
		_nodes.append(straight if opts.has(straight) and _rng.randf() < 0.45 else opts[_rng.randi() % opts.size()])


func _do_kov(me: Node3D, delta: float) -> void:
	if not is_instance_valid(suspect):
		fail("Araç gözden kayboldu.")
		return
	target_pos = suspect.global_position
	objective = _line("%s  ·  dayanıklılık %%%d" % [st.gorev, ceili(clampf((suspect.health - CATCH_HEALTH) / (100.0 - CATCH_HEALTH), 0.0, 1.0) * 100.0)])
	if suspect.health <= CATCH_HEALTH or suspect.is_destroyed:
		_stop_suspect()
		_next()
		return
	if sai.idx >= sai.route.size() - 4:
		var before := _nodes.size()
		_extend(16)
		for k in range(before, _nodes.size()):
			sai.route.append(city.node_pos(_nodes[k]))
	_recover(delta, 60.0)
	var d := me.global_position.distance_to(target_pos)
	# arayı açınca ağırdan alır; kovalama uzadıkça da yavaşlar (sıradan arabayla da yetişilsin)
	sai.rubber = clampf(1.0 - (d - 50.0) / 220.0, 0.55, 1.0) * (1.0 - 0.45 * clampf((_t - 20.0) / 100.0, 0.0, 1.0))
	suspect.damage_scale = 0.75 if d < 45.0 else 0.1  # uzakta kendi kendine çarpıp durmasın
	_lost = _lost + delta if d > 330.0 else 0.0
	if _lost > 12.0:
		fail("Araç gözden kayboldu.")


## Durdurulan araç yolda kalır; yanındaki boş yer "@arac" olur.
func _stop_suspect() -> void:
	var v := suspect
	var side := Vector3(v.global_basis.x.x, 0, v.global_basis.x.z).normalized()
	var space := get_world_3d().direct_space_state
	_arac_pos = v.global_position + side * 2.4
	for s: float in [1.0, -1.0]:
		var p := v.global_position + side * 2.4 * s
		var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(v.global_position + Vector3.UP * 0.6, p + Vector3.UP * 0.6 + side * s * 0.5, 1))
		if wall.is_empty():
			_arac_pos = p
			break
	_arac_pos.y = 0.05
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(_arac_pos + Vector3.UP * 1.2, _arac_pos + Vector3.DOWN * 3.0, 1))
	if not hit.is_empty():
		_arac_pos = hit.position
	_release_suspect()


func _release_suspect() -> void:
	if is_instance_valid(suspect):
		sai.racing = false
		_arrow.queue_free()
		suspect.remove_meta("suspect")
		suspect.protected = false
		suspect.controls_enabled = false
		game.abandoned.append(suspect)
	suspect = null
	sai = null


func _recover(delta: float, far: float) -> void:
	_flip = _flip + delta if suspect.global_basis.y.y < 0.4 else 0.0
	if _flip > 2.0:
		_flip = 0.0
		suspect.reset_upright()
		return
	if sai.stalled > 6.0 and suspect.global_position.distance_to(game.current_target().global_position) > far:
		var b := sai.route[sai.idx]
		var a := sai.start_pos if sai.idx == 0 else sai.route[sai.idx - 1]
		var dir := (b - a).normalized()
		_clear_road(b - dir * 25.0, 9.0)
		suspect.place(Transform3D(Basis.looking_at(dir, Vector3.UP), b - dir * 25.0 + dir.cross(Vector3.UP) * 2.8 + Vector3.UP * 0.9))
		suspect.linear_velocity = dir * 8.0
		sai.stalled = 0.0


# ---------------- takip

func _begin_izle() -> void:
	var a: Vector2i = st.rota[0]
	var b: Vector2i = st.rota[1]
	var p := city.lane_point(a, b, 22.0)
	_clear_road(p)
	suspicion = 0.0
	_drive(_car(st.tur, st.renk, p, (city.node_pos(b) - city.node_pos(a)).normalized()), st.rota, 0.3, "tamer")


func _do_izle(me: Node3D, delta: float) -> void:
	if not is_instance_valid(suspect) or suspect.is_destroyed:
		fail("Tamer'in arabası durdu, iş bozuldu.")
		return
	target_pos = suspect.global_position
	var d := me.global_position.distance_to(target_pos)
	if suspect.health < 94.0:
		suspicion = 1.0
	elif d < TAIL_NEAR:
		suspicion += delta * (0.22 if me is Vehicle else 0.12)
	elif Input.is_action_pressed("horn") and d < 40.0:
		suspicion += delta * 0.5
	else:
		suspicion = maxf(suspicion - delta * 0.12, 0.0)
	if suspicion >= 1.0:
		fail("Tamer seni fark etti.")
		return
	sai.rubber = clampf(1.0 - (d - 55.0) / 120.0, 0.6, 1.0)  # oyuncu gerideyse ağırdan alır
	_lost = _lost + delta if d > TAIL_FAR else 0.0
	if _lost > 14.0:
		fail("Tamer'i gözden kaçırdın.")
		return
	var note := "şüphe %%%d" % roundi(suspicion * 100.0)
	if d < TAIL_NEAR:
		note = "ÇOK YAKINSIN  ·  " + note
	elif d > TAIL_FAR:
		note = "UZAKLAŞIYOR"
	objective = _line("%s  ·  %s" % [st.gorev, note])
	_recover(delta, 45.0)
	if sai.finished or (sai.idx == sai.route.size() - 1 and target_pos.distance_to(loc("bulusma")) < 20.0):
		_next()


func _begin_sahne() -> void:
	_scene_people = st.kisiler
	for p: Array in _scene_people:
		_need(p[0], loc(p[1]), game.current_target(), INF)
	for p: Array in _scene_people:  # birbirlerine dönerler
		for q: Array in _scene_people:
			if p[0] != q[0]:
				(npcs[p[0]] as StoryNpc).stand(loc(p[1]), (loc(q[1]) - loc(p[1])).normalized())
	converse(st.metin, func() -> void:
		for p: Array in _scene_people:
			if is_instance_valid(npcs.get(p[0])):
				(npcs[p[0]] as Node).queue_free()
			npcs.erase(p[0])
		_scene_people = []
		_next())


# ---------------- çatışma

func _begin_catis() -> void:
	var attack := bool(st.get("saldir", false))
	for n: Variant in npcs.values():  # konuştuğumuz kişi ateş hattından çekilir
		if is_instance_valid(n):
			(n as Node).queue_free()
	npcs.clear()
	var c := loc(st.yer)
	for s: Array in st.bekci:
		var p := StoryData.side(city, s[0], s[1], s[2], s[3])
		var g := Gangster.new()
		g.post = p
		g.face = ((c if attack else city.road_projection(p)) - p) * Vector3(1, 0, 1)
		g.accuracy = 0.5
		g.position = p + Vector3.UP * 0.1
		game.add_child(g)
		g.reset_physics_interpolation()
		g.alerted.connect(_alarm)
		guards.append(g)
	if attack:
		_alarm.call_deferred()


func _alarm() -> void:
	for g in guards:
		if is_instance_valid(g):
			g.hostile = true


func _do_catis(me: Node3D, _delta: float) -> void:
	var left := 0
	var near := Vector3.INF
	var bd := INF
	var here := me.global_position.distance_to(loc(st.yer)) < 220.0
	for g in guards:
		if not is_instance_valid(g) or g.is_destroyed:
			continue
		g.target = game.current_target()
		g.set_physics_process(here)  # oyuncu uzaktayken boşuna işlem harcamazlar
		left += 1
		var d := g.global_position.distance_to(me.global_position)
		if d < bd:
			bd = d
			near = g.global_position
	objective = _line("%s  ·  %d kişi" % [st.gorev, left])
	if left == 0:
		_next()
		return
	target_pos = near if bd < 90.0 else loc(st.yer)


## Silah sesi: yakındaki bekçiler ayağa kalkar.
func on_gunfire(pos: Vector3, _loud: float) -> void:
	if String(st.get("t", "")) == "catis" and pos.distance_to(loc(st.yer)) < 50.0:
		_alarm.call_deferred()


# ---------------- peşindekiler

func _pursuer_near(me: Node3D) -> float:
	var d := INF
	for v in pursuers:
		if is_instance_valid(v) and not v.is_destroyed:
			d = minf(d, v.global_position.distance_to(me.global_position))
	return d


func _run_pursuers(me: Node3D, delta: float) -> void:
	var keep: Array[Vehicle] = []
	for v in pursuers:
		if not is_instance_valid(v):
			continue
		var ai := v.ai as PursuerAI
		if v.is_destroyed or v.health < 22.0 or v == game.player or ai == null:
			_drop_pursuer(v)
			continue
		ai.player = game.current_target()
		var d := v.global_position.distance_to(me.global_position)
		if d > 260.0 or (ai.wants_despawn and d > 60.0):
			v.queue_free()
			continue
		keep.append(v)
	pursuers = keep
	if _pursuers_left <= 0 or not is_instance_valid(game.player) or not _fits(game.player, "araba"):
		return
	_pursuer_cd -= delta
	if _pursuer_cd > 0.0 or me.global_position.distance_to(target_pos) < 160.0:
		return
	_pursuer_cd = 9.0
	var info := city.random_spawn(me.global_position, 70.0, 130.0, [])
	if info.is_empty():
		_pursuer_cd = 1.5
		return
	_pursuers_left -= 1
	_clear_road(info["pos"], 9.0)
	var v := _car("sedan", Color(0.05, 0.05, 0.06), info["pos"], info["dir"])
	var ai := PursuerAI.new()
	ai.player = game.current_target()
	ai.setup(v, city, info["from"], info["to"])
	v.ai = ai
	v.add_child(ai)
	v.set_driver(null, _rng)
	v.set_rider(null, _rng)
	v.linear_velocity = (info["dir"] as Vector3) * 10.0
	pursuers.append(v)
	print("[hikaye] takipci geldi")


## Hurdaya dönen (ya da oyuncunun aldığı) takipçi aracı.
func _drop_pursuer(v: Vehicle) -> void:
	v.remove_meta("suspect")
	v.protected = false
	if v == game.player:
		return
	v.controls_enabled = false
	v.throttle = 0.0
	if v.ai:
		v.ai.set_physics_process(false)
	game.abandoned.append(v)


func _calm_pursuers() -> void:
	for v in pursuers:
		if is_instance_valid(v) and v != game.player:
			v.protected = false
			v.remove_meta("suspect")
			if v.ai is PursuerAI and not v.is_destroyed:
				(v.ai as PursuerAI).calm()
			_leftover.append(v)
	pursuers.clear()
	_pursuers_left = 0


# ---------------- deniz

func _begin_topla() -> void:
	for key: String in st.yerler:
		var n := WorldMarker.new()
		n.color = COLOR
		n.height = 40.0
		n.radius = 1.0
		add_child(n)
		n.global_position = loc(key)
		var box := _block(n, Vector3(1.5, 1.1, 1.1), Vector3.ZERO, Color(0.42, 0.3, 0.18))
		_block(box, Vector3(1.54, 0.16, 1.14), Vector3.ZERO, Color(0.75, 0.12, 0.1))
		crates.append({"node": n, "box": box, "pos": loc(key)})
	has_target = true
	target_pos = crates[0].pos


func _do_topla(me: Node3D, _delta: float) -> void:
	var total: int = st.yerler.size()
	var boat := game.sea.boat()
	var best := Vector3.INF
	var bd := INF
	for c: Dictionary in crates.duplicate():
		var p: Vector3 = c.pos
		var sunk := clampf(1.0 - time_left / float(st.sure), 0.0, 1.0)  # süre ilerledikçe suya gömülür
		(c.box as Node3D).position.y = 0.2 + sin(_t * 1.6 + p.x) * 0.12 - 0.45 * sunk
		(c.box as Node3D).rotation = Vector3(sin(_t * 1.1 + p.z) * 0.1, p.x, cos(_t * 1.3) * 0.08)
		var d := Vector2(p.x - me.global_position.x, p.z - me.global_position.z).length()
		if boat and d < 7.5:
			crates.erase(c)
			(c.node as Node).queue_free()
			Sfx.play("checkpoint", Vector3.INF, -3.0, 1.1)
			game.hud.show_message("Kasa teknede: %d/%d" % [total - crates.size(), total])
		elif d < bd:
			bd = d
			best = p
	if crates.is_empty():
		_next()
	elif boat == null:
		_need_ride("tekne", me)
	else:
		objective = _line("%s  ·  %d/%d" % [st.gorev, total - crates.size(), total])
		target_pos = best


# ---------------- yaya kaçan

func _begin_yakala() -> void:
	var me := game.current_target()
	var p := _arac_pos if _arac_pos != Vector3.INF else me.global_position + Vector3(12, 0, 0)
	var n := _need(st.kim, p + Vector3.UP * 0.1, me, INF)
	n.set_meta("bounty", true)  # vurmak suç sayılmaz (Combat)
	has_target = true


func _do_yakala(me: Node3D, _delta: float) -> void:
	var n: StoryNpc = npcs[st.kim] if is_instance_valid(npcs.get(st.kim)) else null
	if n == null:
		fail("Cevat kaçtı.")
		return
	target_pos = n.global_position
	n.chaser = me
	var d := target_pos.distance_to(me.global_position)
	if not n.thief_run and not n.is_down:  # arabasının başında sersemlemiş durur
		if d > FLEE_FROM:
			objective = _line("Cevat arabasından indi: yanına git")
			return
		n.walk_to = Vector3.INF
		n.thief_run = true
	if d > FLEE_MAX:
		fail("Cevat kaçtı.")
		return
	if not n.is_down and me == game.walker and d < 1.9:
		n.surrender(9.0)
	objective = _line("Cevat yerde: yanına git" if n.is_down else String(st.gorev))
	if not n.is_down:
		return
	if (me is OnFoot and d < 2.4 and not (me as OnFoot).is_down) or (me is Vehicle and d < 6.0 and absf((me as Vehicle).forward_speed) < 4.0):
		n._down_t = 0.0  # ayağa kalkar
		n.remove_meta("bounty")
		var to := ((me.global_position - n.global_position) * Vector3(1, 0, 1)).normalized()
		n.stand(me.global_position * Vector3(1, 0, 1) + Vector3.UP * n.global_position.y - to * (2.0 if me is OnFoot else d), to)
		_next()


func _begin_secim() -> void:
	has_target = false
	var me := game.current_target()
	if not is_instance_valid(npcs.get("cevat")):
		_need("cevat", me.global_position + Vector3(2.0, 0, 0), me, INF)
	converse(st.metin, _choose, st.secenek)


func _choose() -> void:
	ending = StoryData.CHOICES[maxi(talk.choice, 0)]
	var n: StoryNpc = npcs.get("cevat")
	if ending == "para":
		game.economy.add(StoryData.BRIBE)
		game.wanted.add_heat(WantedSystem.HEAT_FOR_STAR[3] + 0.3, "Biri seni Cevat'la görmüş, polis peşinde!")
		talk.radio([["aras", "Cevat nerede? ... Anladım. Demek herkesin bir fiyatı varmış."]])
		if is_instance_valid(n):
			n.chaser = game.current_target()
			n.walk_to = Vector3.INF
			n.thief_run = true
	else:
		talk.radio([["aras", "Cevat Demir gözaltında. Defter de, kasalar da dosyaya girdi."], ["aras", "Teşkilattaki adamını da aldık. Abine söyle, artık saklanmasına gerek yok."]])
		if is_instance_valid(n):
			n.queue_free()
		npcs.erase("cevat")
	print("[hikaye] son: %s" % ending)
	_next()


# ---------------- anlık aşamalar

func _begin_yildiz() -> void:
	var w := game.wanted
	if w.stars < int(st.n):
		w.add_heat(maxf(WantedSystem.HEAT_FOR_STAR[int(st.n)] + 0.3 - w.heat, 0.1), st.neden)
	_next.call_deferred()


func _begin_telsiz() -> void:
	talk.radio(st.metin)
	_next.call_deferred()


# ---------------------------------------------------------------- harita

func blips() -> Array:
	if not active:
		return [[giver_pos(), COLOR, 9.0, true]] if offered() else []
	var out := []
	for g in guards:
		if is_instance_valid(g) and not g.is_destroyed and g.hostile:
			out.append([g.global_position, Bounty.GUARD_COLOR, 4.0, false])
	for v in pursuers:
		if is_instance_valid(v) and not v.is_destroyed:
			out.append([v.global_position, Bounty.GUARD_COLOR, 6.0, true])
	for c: Dictionary in crates:
		out.append([c.pos, COLOR, 6.0, false])
	if has_target:
		out.append([target_pos, COLOR, 10.0, true])
	return out


func target() -> Vector3:
	return target_pos if active and has_target else Vector3.INF


func menu_text() -> String:
	if finished():
		return "bitti (%s)" % ("Cevat teslim edildi" if ending == "teslim" else "parayı aldın")
	return "%d/%d bölüm  ·  sıradaki: %s" % [chapter, StoryData.CHAPTERS.size(), data().isim]
