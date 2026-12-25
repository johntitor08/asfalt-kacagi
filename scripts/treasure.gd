class_name Treasure
extends Node3D
## Canavar adalarının üç hazine sandığı. Her biri bir kez açılır, sırası vardır:
##  - Harabe Adası: tapınağın ardındaki mühürlü sandık. Mührü kırınca bekçileri kalkar; hepsi düşünce açılır.
##    İçinden Fener Adası'nın gömü haritası çıkar.
##  - Fener Adası: haritadaki çarpı. Kazınca sandık çıkar, bekçileri de.
##  - Kızıltepe: Korkanat'ın yuvasındaki sandık. Anahtarı ejderhanın boynundadır: onu bir kez yenen açar.
## Bekçiler sürerken adadan ayrılan ya da düşen oyuncu baştan başlar.

const COLOR := Color(1.0, 0.82, 0.25)
const RUINS_BOX := 0
const LIGHT_BOX := 1
const NEST_BOX := 2
const NAMES := ["Harabe sandığı", "Fener gömüsü", "Korkanat'ın hazinesi"]
const PAY := [2500, 4000, 8000]
const ISLE := [Monsters.RUINS, Monsters.LIGHT, Monsters.VOLCANO]
const GUARDS := [
	[Zombie.WALKER, Zombie.WALKER, Zombie.RUNNER, Zombie.BRUTE],
	[Zombie.WALKER, Zombie.WALKER, Zombie.WALKER, Zombie.RUNNER, Zombie.RUNNER],
	[],
]
const REACH := 2.5
const BURIED := 0.95           # gömü çıkarılmadan önce bu kadar derinde
const GIVE_UP := 5.0
const LID := 1.75               # kapağın açık duruşu
const NEST_FACE := Monsters.NEST_YAW - 0.2  # uyuyan ejderhaya değmeyen boşlukta, yüzü yuvanın ortasına

var game: Game
var monsters: Monsters
var prompt := ""
var opened: Array[int] = []
var freed: Array[int] = []     # bekçileri yenilmiş sandıklar
## Bekçi savaşı (HUD'un görev satırı bu üç alanı okur)
var active := false
var objective := ""
var time_left := -1.0
var box := -1                  # bekçileri kalkan sandık
var guards: Array[Zombie] = []
var fallen := 0
var spots: Array[Vector3] = []
var _boxes: Array[Node3D] = []
var _bodies: Array[StaticBody3D] = []
var _mark: Node3D
var _away := 0.0


## Yuva kurulduktan sonra çağrılır; nest_xf yuva modelinin yeridir.
func build(nest_xf: Transform3D) -> void:
	var r: Vector3 = Isles.LIST[Monsters.RUINS][0]
	var l: Vector3 = Isles.LIST[Monsters.LIGHT][0]
	_box(_ground(Monsters.RUINS, r.x + 6.0, r.z - 15.0), 0.35, 1.0)
	_box(_ground(Monsters.LIGHT, l.x - 9.0, l.z - 11.0), 2.5, 1.0)
	_box(nest_xf * Vector3(-0.7, 0.0, 3.5), NEST_FACE, 1.25)
	_mark = ModelSet.scene("res://assets/models/canavar/carpi.glb").instantiate()
	_mark.position = spots[LIGHT_BOX]
	add_child(_mark)
	refresh()


static func _ground(isle: int, x: float, z: float) -> Vector3:
	return Vector3(x, Isles.isle_y(isle, x, z), z)


func _box(p: Vector3, yaw: float, k: float) -> void:
	var n: Node3D = ModelSet.scene("res://assets/models/canavar/sandik.glb").instantiate()
	n.position = p
	n.rotation.y = yaw
	n.scale = Vector3.ONE * k
	add_child(n)
	var body := StaticBody3D.new()
	body.position = p
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.3, 0.8, 0.82) * k
	cs.shape = b
	cs.position.y = 0.4 * k
	body.add_child(cs)
	add_child(body)
	spots.append(p)
	_boxes.append(n)
	_bodies.append(body)


func _part(k: int, part: String) -> Node3D:
	return _boxes[k].find_child(part, true, false)


## Sandıkların görünüşünü duruma uydurur.
func refresh() -> void:
	for k in 3:
		var open := opened.has(k)
		_part(k, "kapak").rotation.x = LID if open else 0.0
		_part(k, "hazine").visible = false
		var up := k != LIGHT_BOX or _dug()
		_boxes[k].visible = up
		_boxes[k].position = spots[k]
		_bodies[k].collision_layer = 1 if up else 0
	refresh_mark()


func _dug() -> bool:
	return opened.has(LIGHT_BOX) or freed.has(LIGHT_BOX) or (active and box == LIGHT_BOX)


## Haritada işaretli mi?
func known(k: int) -> bool:
	match k:
		RUINS_BOX:
			return monsters.told.has("harabe") or freed.has(k)
		LIGHT_BOX:
			return opened.has(RUINS_BOX)
	return monsters.told.has("kizil") or opened.has(LIGHT_BOX)


func has_key() -> bool:
	return int(game.stats.get("ejderha", 0)) > 0


# ---------------------------------------------------------------- döngü

func update(delta: float) -> void:
	prompt = ""
	if active:
		_fight(delta)
		return
	if monsters.active or monsters.prompt != "":  # E önce altınları alır
		return
	for k in 3:
		if opened.has(k) or game.poyraz.on_foot_near(spots[k], REACH) == null:
			continue
		if k == LIGHT_BOX and not known(k):
			continue
		_use(k)
		return


func _use(k: int) -> void:
	if k == NEST_BOX and not has_key():
		prompt = "Sandık kilitli: anahtarı Korkanat'ın boynunda"
		return
	var ready := k == NEST_BOX or freed.has(k)
	if not ready and monsters.prey() == null:  # iş sürerken bekçi kalkmaz
		prompt = "Önce elindeki işi bitir"
		return
	prompt = "E: Hazineyi aç" if ready else "E: Çarpının altını kaz" if k == LIGHT_BOX else "E: Sandığın mührünü kır"
	if not game.poyraz.pressed():
		return
	if ready:
		open(k)
	else:
		wake_guards(k)


func wake_guards(k: int) -> void:
	active = true
	box = k
	fallen = 0
	_away = 0.0
	guards.clear()
	for i in (GUARDS[k] as Array).size():
		var p := _guard_point(k, i)
		var z := monsters.spawn_zombie(ISLE[k], p, GUARDS[k][i])
		z.in_wave = true
		z.died.connect(_on_guard_died)
		guards.append(z)
	refresh()
	if k == LIGHT_BOX:
		var n := _boxes[k]
		n.position.y = spots[k].y - BURIED
		create_tween().tween_property(n, "position:y", spots[k].y, 1.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_line()
	Sfx.play("zombie", spots[k] + Vector3.UP, 4.0, 0.55, 20.0)
	game.hud.show_message("Hazinenin bekçileri kalktı! Hepsini devir, sandık açılsın.")
	print("[canavar] %s: %d bekci" % [NAMES[k], guards.size()])


## Bekçiler sandığın çevresinden, oyuncunun dibinden değil.
func _guard_point(k: int, i: int) -> Vector3:
	var me := monsters.prey()
	for t in 24:
		var a := TAU * i / (GUARDS[k] as Array).size() + t * 0.55
		var r := 8.0 + (t % 4) * 1.5
		var p := _ground(ISLE[k], spots[k].x + cos(a) * r, spots[k].z + sin(a) * r)
		if p.y > 0.4 and Monsters._free(ISLE[k], p) and monsters._empty(p) and (me == null or p.distance_to(me.global_position) > 5.0):
			return p
	return Monsters.isle_point(ISLE[k], 0.3, 0.6)


func _line() -> void:
	objective = "%s  ·  kalan bekçi: %d" % [NAMES[box], guards.size() - fallen]


func _on_guard_died() -> void:
	if not active:
		return
	fallen += 1
	_line()
	if fallen >= guards.size():
		freed.append(box)
		active = false
		guards.clear()
		refresh()
		Sfx.play("star_up", Vector3.INF, -4.0, 0.9)
		game.hud.show_message("Bekçiler düştü, sandığın kilidi çözüldü. E ile aç.")


func _fight(delta: float) -> void:
	var w := monsters.prey() as OnFoot
	if w != null and not w.swimming and Monsters._on_isle(ISLE[box], w.global_position):
		_away = 0.0
		return
	_away += delta
	if _away > GIVE_UP or monsters.prey() == null:
		give_up()


func give_up(say := true) -> void:
	if not active:
		return
	active = false
	for z in guards:
		if is_instance_valid(z) and z.alive():
			z.wants_despawn = true
	guards.clear()
	refresh()
	if say and game.game_state == "play":
		game.hud.show_message("Bekçiler toprağa döndü, sandık yine mühürlü.")


func open(k: int) -> void:
	opened.append(k)
	prompt = ""
	refresh()
	var lid := _part(k, "kapak")
	lid.rotation.x = 0.0
	_part(k, "hazine").visible = true
	var tw := create_tween()
	tw.tween_property(lid, "rotation:x", LID, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(9.0)  # altınlar biraz parlar, sonra cebe
	tw.tween_callback(func() -> void: _part(k, "hazine").visible = false)
	Combat.puff(self, spots[k] + Vector3.UP * 0.9, Color(1.0, 0.85, 0.3, 0.9), 0.9, 0.6)
	game.stats["hazine"] = opened.size()
	monsters._earn(PAY[k])
	Sfx.play("mission_pass", Vector3.INF, -3.0)
	game.hud.flash_big("HAZİNE BULUNDU" if opened.size() < 3 else "BÜTÜN HAZİNELER SENİN", COLOR, 2.4)
	var text := "%s: +%s." % [NAMES[k], Economy.fmt(PAY[k])]
	if k == RUINS_BOX and not opened.has(LIGHT_BOX):
		text += " İçinden bir harita çıktı: Fener Adası'nda çarpı işareti var."
	elif k == LIGHT_BOX and not opened.has(NEST_BOX):
		text += " Dibinde bir not: \"En büyüğü Kızıltepe'de, anahtarı ejderhanın boynunda.\""
	game.hud.show_message(text)
	if k == NEST_BOX and is_instance_valid(monsters.dragon) and monsters.dragon.state == Dragon.UYKU:
		monsters.dragon.wake()
	game.saves.autosave()
	print("[canavar] hazine acildi: %s +%d" % [NAMES[k], PAY[k]])


func refresh_mark() -> void:
	_mark.visible = known(LIGHT_BOX) and not _dug()


# ---------------------------------------------------------------- harita, kayıt

func blips() -> Array:
	var out := []
	for k in 3:
		if known(k) and not opened.has(k):
			out.append([spots[k], COLOR, 6.0, active and box == k])
	return out


## Büyük harita: altın çarpı.
func draw_map(v: Control, to_screen: Callable) -> void:
	for k in 3:
		if not known(k) or opened.has(k):
			continue
		var p: Vector2 = to_screen.call(Vector2(spots[k].x, spots[k].z))
		for e: Array in [[6.0, Color(0, 0, 0, 0.9)], [3.0, COLOR]]:
			for s: float in [-1.0, 1.0]:
				v.draw_line(p + Vector2(-10, -10 * s), p + Vector2(10, 10 * s), e[1], e[0])


func get_state() -> Dictionary:
	return {"acik": opened.duplicate(), "cozuk": freed.duplicate()}


func set_state(d: Dictionary) -> void:
	opened.assign(d.get("acik", []))
	freed.assign(d.get("cozuk", []))
	refresh()


func reset() -> void:
	active = false
	box = -1
	fallen = 0
	guards.clear()
	prompt = ""
	refresh()
