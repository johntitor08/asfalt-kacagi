class_name FightClub
extends Node3D
## Dövüş kulübü: bir parkın açıklığındaki ring. Beş rakip sırayla zorlaşır; yendikçe sıradaki açılır, hepsi
## bitince şampiyonla yeniden dövüşülür. Silah yasak; ringden çıkan ya da canı LOSE_AT'e inen kaybeder
## (hastaneye gidilmez). İlk galibiyet tam ödül, tekrarlar üçte bir.

const COLOR := Color(1.0, 0.35, 0.2)
const R := 4.6                # ringin yarı kenarı
const LOSE_AT := 8.0
const MAT_H := 0.17
const TALK := 3.4
const LEAVE := 3.0            # ringin dışında bu kadar uzaklaşınca çekilmiş sayılır
## ad, can, yumruk, tempo, gard, ödül, boy, yapı, gömlek
const FOES := [
	["Çelimsiz Tarık", 105.0, 5.0, 1.45, 0.1, 200, 0.98, 0.9, Color(0.85, 0.75, 0.25)],
	["Taksici Rasim", 140.0, 7.0, 1.25, 0.22, 400, 1.0, 1.05, Color(0.3, 0.55, 0.85)],
	["Hamal Yaşar", 190.0, 9.5, 1.2, 0.3, 700, 1.05, 1.16, Color(0.45, 0.5, 0.3)],
	["Sol Kanca Suna", 210.0, 9.0, 0.82, 0.42, 1100, 1.0, 1.0, Color(0.75, 0.2, 0.45)],
	["Demir Bilek Kadir", 280.0, 12.0, 0.9, 0.48, 2000, 1.08, 1.2, Color(0.12, 0.12, 0.14)],
]

var game: Game
var enabled := true
var active := false
var objective := ""
var time_left := -1.0
var prompt := ""
var level := 0                # yenilen rakip sayısı
var last_end := ""            # testler için: kazandi / kaybetti / cekildi / iptal
var ring := Vector3.INF       # ortası (yer hizasında)
var man: Gangster
var marker: WorldMarker
var _which := 0
var _hp := 100.0
var _count := 0.0
var _leftover: Gangster
var _ready_t := 0


func owns(h: Humanoid) -> bool:
	return active and h != null and h == man


func get_state() -> int:
	return level


func set_state(v: Variant) -> void:
	level = clampi(int(v), 0, FOES.size()) if v is int or v is float else 0


func reset() -> void:
	if active:
		_end("iptal")
	if is_instance_valid(_leftover):
		_leftover.queue_free()
	_leftover = null


# ---------------------------------------------------------------- ringin yeri

## Başlangıca en yakın parkta, ağaçsız ve sokak sahnesi olmayan düz yer.
func _find_place() -> Vector3:
	var start := game.city.node_pos(Vector2i(8, 7))
	var parks := game.city.park_blocks.filter(func(b: Vector2i) -> bool: return b != City.POND_BLOCK)
	parks.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _mid(a).distance_squared_to(start) < _mid(b).distance_squared_to(start))
	var space := get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(R * 2.0 + 2.0, 2.4, R * 2.0 + 6.0)  # giriş işaretinin önü de açık olsun
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 1
	for b: Vector2i in parks:
		for off: Vector2 in [Vector2(0, 0), Vector2(-11, -11), Vector2(11, 11), Vector2(-11, 11), Vector2(11, -11), Vector2(0, 12), Vector2(12, 0), Vector2(0, -12), Vector2(-12, 0)]:
			var p := _mid(b) + Vector3(off.x, 0, off.y)
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 5.0, p + Vector3.DOWN, 1))
			if down.is_empty():
				continue
			p = down["position"]
			q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 1.5, 1.5))
			if not space.intersect_shape(q, 1).is_empty():
				continue
			if game.street.sites.any(func(s: StreetLife.Site) -> bool: return s.pos.distance_to(p) < 11.0):
				continue
			return p
	return Vector3.INF


func _mid(b: Vector2i) -> Vector3:
	return Vector3((b.x + 0.5) * City.BLOCK, 0.0, (b.y + 0.5) * City.BLOCK)


func _build() -> void:
	ring = _find_place()
	if ring == Vector3.INF:
		push_warning("dövüş kulübü için yer yok")
		return
	var floor_ := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(R * 2.0, MAT_H, R * 2.0)
	bm.material = _mat(Color(0.32, 0.36, 0.42))
	floor_.mesh = bm
	floor_.position = ring + Vector3.UP * MAT_H * 0.5
	floor_.visibility_range_end = 220.0
	add_child(floor_)
	var body := StaticBody3D.new()  # minder çimden yüksektir: üstünde durulur
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = bm.size
	cs.shape = sh
	body.add_child(cs)
	body.position = floor_.position
	add_child(body)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(st, Vector3(sx * R, 0.62, sz * R), Vector3(0.14, 1.24, 0.14))
	var posts := MeshInstance3D.new()
	st.generate_normals()
	posts.mesh = st.commit()
	posts.material_override = _mat(Color(0.75, 0.14, 0.1))
	posts.position = ring
	posts.visibility_range_end = 220.0
	add_child(posts)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y: float in [0.5, 0.82, 1.14]:
		for s: float in [-1.0, 1.0]:
			_box(st, Vector3(s * R, y, 0.0), Vector3(0.035, 0.035, R * 2.0))
			if s < 0.0:
				_box(st, Vector3(0.0, y, s * R), Vector3(R * 2.0, 0.035, 0.035))  # güney kenarı giriş: ip yok
	var ropes := MeshInstance3D.new()
	st.generate_normals()
	ropes.mesh = st.commit()
	ropes.material_override = _mat(Color(0.93, 0.92, 0.88))
	ropes.position = ring
	ropes.visibility_range_end = 120.0
	add_child(ropes)
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 8.0
	marker.radius = 1.2
	marker.label = "DÖVÜŞ KULÜBÜ"
	marker.position = ring + Vector3(0, 0, R + 1.6)
	add_child(marker)


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


static func _box(st: SurfaceTool, at: Vector3, size: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = size
	st.append_from(b, 0, Transform3D(Basis.IDENTITY, at))


# ---------------------------------------------------------------- dövüş

func _physics_process(delta: float) -> void:
	prompt = ""
	if marker == null:
		_ready_t += 1
		if enabled and _ready_t == 3:  # şehrin çarpışması yerine otursun
			_build()
		return
	if is_instance_valid(_leftover):
		var me := game.current_target()
		if not is_instance_valid(me) or me.global_position.distance_to(_leftover.global_position) > 40.0:
			_leftover.queue_free()
			_leftover = null
	marker.visible = not active
	if game.game_state != "play":
		return
	var w := game.walker
	if active:
		_bout(w, delta)
	elif is_instance_valid(w) and w.global_position.distance_to(marker.global_position) < 2.6 and not w.is_down:
		var i := mini(level, FOES.size() - 1)
		prompt = "E: %s ile dövüş (%s)" % [FOES[i][0], Economy.fmt(prize(i))]
		if Input.is_action_just_pressed("talk"):
			start()


func prize(i: int) -> int:
	return int(FOES[i][5]) if i >= level else int(FOES[i][5]) / 3


func _why_not() -> String:
	if game.wanted.stars > 0:
		return "Aranırken dövüşemezsin. Önce polisi atlat."
	if game.story.active or game.missions.active or game.race.active or game.vigilante.active or game.fire.active or game.bounty.active \
			or game.smuggling.active or game.snatch.active or game.heist.active or game.haul.active or game.prison.active or game.football.active or game.lunapark.active or game.metro.busy() or game.taxi.carrying:
		return "Önce elindeki işi bitir."
	return ""


func start(i := -1) -> bool:
	var w := game.walker
	if active or not is_instance_valid(w) or ring == Vector3.INF:
		return false
	var why := _why_not()
	if why != "":
		game.hud.show_message(why)
		return false
	reset()
	_which = mini(level, FOES.size() - 1) if i < 0 else i
	var f: Array = FOES[_which]
	_hp = w.health
	w.health = 100.0
	game.arsenal.current = -1
	active = true
	last_end = ""
	_count = TALK
	w.velocity = Vector3.ZERO
	w.global_position = ring + Vector3(0, MAT_H + 0.03, R * 0.55)
	w.reset_physics_interpolation()
	w._visual.rotation.y = 0.0
	game.camera.yaw = 0.0
	man = Gangster.new()
	man.look_from = _look(f, _which)
	man.fists = Fighter.new()
	man.fists.damage = f[2]
	man.fists.pace = f[3]
	man.fists.guard_k = f[4]
	man.health = f[1]
	man.position = ring + Vector3(0, MAT_H + 0.03, -R * 0.55)
	man.post = man.position
	man.face = Vector3.BACK
	man.add_to_group("kulup")
	game.add_child(man)
	man.look_from.free()
	man.look_from = null
	man._visual.rotation.y = PI
	man.set_meta("kulup", true)
	man.reset_physics_interpolation()
	var l := RemotePlayer.make_label(f[0], 0, 2.15)
	l.modulate = COLOR
	man.add_child(l)
	Sfx.play("mission_start")
	game.hud.show_message("%s karşında! Sol tık: yumruk   ·   Sağ tık: gard al" % f[0])
	return true


func _look(f: Array, i: int) -> HumanModel:
	var m := HumanModel.new()
	m.kenney_id = ["character-male-b", "character-male-e", "erkek-tulum", "kadin-tisort", "erkek-esofman"][i]
	m.shirt_color = f[8]
	m.pants_color = Color(0.13, 0.13, 0.16)
	m.hair_color = [Color(0.3, 0.18, 0.08), Color(0.5, 0.5, 0.5), Color(0.1, 0.07, 0.05), Color(0.45, 0.12, 0.05), Color(0.07, 0.06, 0.05)][i]
	m.skin_color = [Color(0.95, 0.78, 0.65), Color(0.8, 0.6, 0.45), Color(0.6, 0.42, 0.3), Color(0.88, 0.68, 0.53), Color(0.72, 0.52, 0.38)][i]
	m.height = f[6]
	m.build = f[7]
	m.long_sleeves = false
	return m


func _bout(w: OnFoot, delta: float) -> void:
	if not is_instance_valid(w) or w.is_destroyed or not is_instance_valid(man) or game.in_car():
		_end("cekildi")
		return
	objective = "%s   %s" % [String(FOES[_which][0]).to_upper(), bar(man.health - Brawl.KO_LEFT, float(FOES[_which][1]) - Brawl.KO_LEFT)]
	if _count > 0.0:
		_count -= delta
		w.controls_enabled = _count <= 0.0
		objective = "DÖVÜŞ BAŞLIYOR: %d" % ceili(_count)
		if _count <= 0.0:
			man.target = w
			man.hostile = true
			Sfx.play("heist_bell", Vector3.INF, -6.0)
		return
	if game.arsenal.armed():
		lose("Silah yasak! Diskalifiye oldun.")
		return
	var d := w.global_position - ring
	if maxf(absf(d.x), absf(d.z)) > R + LEAVE:
		lose("Ringi terk ettin.")
		return
	if man.beaten or man.is_destroyed:
		_win(w)


static func bar(v: float, full: float) -> String:
	var n := clampi(ceili(v / full * 10.0), 0, 10)
	return "█".repeat(n) + "░".repeat(10 - n)


func _win(w: OnFoot) -> void:
	var pay := prize(_which)
	var first := _which >= level
	level = maxi(level, _which + 1)
	game.stats["kulup_galibiyet"] = int(game.stats.get("kulup_galibiyet", 0)) + 1
	game.stats["kulup_kazanc"] = int(game.stats.get("kulup_kazanc", 0)) + pay
	game.economy.add(pay)
	w.health = maxf(_hp, w.health)
	Sfx.play("mission_pass")
	Sfx.play("applause", Vector3.INF, -4.0)
	var extra := ""
	if first and level == FOES.size():
		extra = "  Kulübün yeni şampiyonu sensin!"
	elif first:
		extra = "  Sıradaki: %s" % FOES[level][0]
	game.hud.show_message("%s nakavt! +%s%s" % [FOES[_which][0], Economy.fmt(pay), extra])
	_end("kazandi")


func lose(why: String) -> void:
	if not active:
		return
	var w := game.walker
	if is_instance_valid(w):
		w.health = maxf(_hp, 40.0)
		if why.begins_with("Yere"):
			w.is_down = true
			w._down_t = 2.5
			w.velocity = Vector3.ZERO
			w._set_pose(true)
	Sfx.play("mission_fail")
	game.hud.show_message(why + " Toparlanınca yeniden dene.")
	_end("kaybetti")


func _end(why: String) -> void:
	last_end = why
	active = false
	objective = ""
	if is_instance_valid(game.walker):
		game.walker.controls_enabled = true
	if is_instance_valid(man):
		man.hostile = false
		man.target = null
		_leftover = man
	man = null
	print("[kulup] bitti: %s" % why)


func blips() -> Array:
	return [[ring + Vector3(0, 0, R + 1.6), COLOR, 6.0, false]] if marker != null else []
