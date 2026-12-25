class_name Caves
extends Node3D
## Poyraz'ın üç mağarasının oyun tarafı: kafa feneri, içerinin karanlığı, kırılıp satılan kristaller (bir oyun günü
## sonra yeniden büyür), dipteki sandıklar, ürkünce ağza doğru uçan yarasalar, damlayan su. Biçimleri CaveSite'tadır.

const COLOR := Color(0.75, 0.6, 1.0)
const GEM_PAY := [90, 140, 220]
const FULL_PAY := 500
const CHEST_PAY := [2500, 3500, 5000]
const REGROW := 24.0                  # oyun saati
const REACH := 1.9
const BATS := 20
const BAT_CAVES := [0, 2]

static var deep := 0.0                # kamera mağarada: 0 dışarıda, 1 iyice içeride
static var deep_theme := 0

var game: Game
var poyraz: Poyraz
var prompt := ""
var here := -1                        # oyuncunun bulunduğu mağara
var depth := 0.0
var taken: Array = [[], [], []]
var age: Array = [0.0, 0.0, 0.0]      # son kristal kırılalı geçen oyun saati
var opened: Array[int] = []
var lamp: SpotLight3D
var bats_out: Array = [false, false, false]
var _gems: Array = [[], [], []]
var _chests: Array[Node3D] = []
var _glow: OmniLight3D
var _bats: Array = [null, null, null]
var _bat_t: Array = [0.0, 0.0, 0.0]
var _busy := -1.0
var _pick := -1
var _t := 0.0
var _drip := 2.0
var _last_h := -1.0
var _told := false


func _ready() -> void:
	CaveSite._plan()
	for k in CaveSite.LIST.size():
		var theme: int = CaveSite.LIST[k].tema
		var mat := CaveSite.gem_mat(theme)
		for g: Vector3 in CaveSite.data[k].kristal:
			var i: int = _gems[k].size()
			var mi := MeshInstance3D.new()
			mi.mesh = CaveSite.gem_mesh(60 + k * 10 + i, 6, 1.05)
			mi.mesh.surface_set_material(0, mat)
			mi.position = g
			mi.rotation.y = i * 1.3
			mi.visibility_range_end = 160.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_gems[k].append(mi)
		_chest(k)
		if BAT_CAVES.has(k):
			_bats[k] = _make_bats()
			_roost(k)
	lamp = SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.93, 0.8)
	lamp.light_energy = 5.0
	lamp.spot_range = 26.0
	lamp.spot_angle = 40.0
	lamp.spot_attenuation = 0.8
	lamp.visible = false
	add_child(lamp)
	_glow = OmniLight3D.new()
	_glow.omni_range = 6.5
	_glow.light_energy = 1.4
	_glow.visible = false
	add_child(_glow)


func _chest(k: int) -> void:
	var p: Vector3 = CaveSite.data[k].sandik
	var face: Vector3 = CaveSite.data[k].bak
	var n: Node3D = ModelSet.scene("res://assets/models/canavar/sandik.glb").instantiate()
	n.position = p
	n.rotation.y = atan2(-face.x, -face.z)   # modelin önü -Z
	add_child(n)
	(n.find_child("hazine", true, false) as Node3D).visible = false
	_chests.append(n)
	var body := StaticBody3D.new()
	body.position = p
	body.rotation.y = n.rotation.y
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.3, 0.8, 0.82)
	cs.shape = b
	cs.position.y = 0.4
	body.add_child(cs)
	add_child(body)


# ---------------------------------------------------------------- karanlık

## Gün ışığını ve sisi kameranın derinliğine göre kısar (DayNightCycle çağırır).
static func tint(env: Environment, sun: DirectionalLight3D) -> void:
	if deep <= 0.0:
		return
	var g: Color = CaveSite.GLOW[deep_theme]
	env.ambient_light_energy = lerpf(env.ambient_light_energy, 0.3 if deep_theme == 1 else 0.2, deep)
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.8, 0.78, 0.76).lerp(g, 0.35), deep)
	env.fog_density *= 1.0 - 0.9 * deep
	env.tonemap_exposure = lerpf(env.tonemap_exposure, 0.9, deep)   # içeride gece gündüz aynı
	if sun:
		sun.light_energy *= 1.0 - deep


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var want := 0.0
	if cam and cam.global_position.x > City.COAST_X:
		var at := CaveSite.locate(cam.global_position)
		if int(at[0]) >= 0:
			deep_theme = CaveSite.LIST[at[0]].tema
			want = smoothstep(2.0, 20.0, float(at[1]))
	deep = move_toward(deep, want, delta * 1.6)
	var w := game.walker
	var on := here >= 0 and is_instance_valid(w) and game.game_state != "home"
	lamp.visible = on and depth > 5.0
	if lamp.visible:
		var look := Vector3.FORWARD.rotated(Vector3.RIGHT, clampf(game.camera.pitch(), -0.6, 0.5) + 0.05).rotated(Vector3.UP, game.camera.yaw)
		lamp.global_position = w.global_position + Vector3.UP * 1.75 + look * 0.35
		lamp.look_at(lamp.global_position + look, Vector3.UP)
	for k: int in BAT_CAVES:
		_fly(k, delta)


# ---------------------------------------------------------------- döngü

func _physics_process(delta: float) -> void:
	prompt = ""
	var h := game.daynight.hours
	var dh := fposmod(h - _last_h, 24.0) if _last_h >= 0.0 else 0.0
	_last_h = h
	if dh < 6.0:
		_grow(dh)
	var w := game.walker
	_t -= delta
	if _t <= 0.0:
		_t = 0.12
		var me := game.current_target()
		var at: Array = CaveSite.locate(me.global_position) if is_instance_valid(me) and me.global_position.x > City.COAST_X else [-1, 0.0]
		if int(at[0]) >= 0 and here < 0 and not _told:
			_told = true
			game.hud.show_message("Kafa feneri yandı. Parlayan kristalleri E ile kır, dipte bir sandık var.")
		here = at[0]
		depth = at[1]
		if here < 0:
			_told = _told and is_instance_valid(me) and me.global_position.distance_to(CaveSite.mouth(0)) < 3000.0
	_glow.visible = false
	if _busy >= 0.0:
		_breaking(w, delta)
		return
	if here < 0 or game.game_state != "play":
		return
	_drip -= delta
	if _drip <= 0.0 and is_instance_valid(game.current_target()):
		_drip = randf_range(1.2, 4.5)
		var p := game.current_target().global_position
		Sfx.play("drip", p + Vector3(randf_range(-9, 9), 3.0, randf_range(-9, 9)), -9.0, randf_range(0.8, 1.3), 7.0)
	var near := _nearest_gem()
	if near >= 0:
		_glow.visible = true
		_glow.light_color = CaveSite.GLOW[CaveSite.LIST[here].tema]
		_glow.global_position = CaveSite.data[here].kristal[near] + Vector3.UP * 0.9
	if not opened.has(here) and poyraz.on_foot_near(CaveSite.data[here].sandik, 2.4) != null:
		prompt = "E: sandığı aç"
		if poyraz.pressed():
			open_chest(here)
		return
	if near >= 0 and poyraz.on_foot_near(CaveSite.data[here].kristal[near], REACH) != null and not game.taunt.ready_now():
		prompt = "E: kristali kır  (%s)" % Economy.fmt(GEM_PAY[here])
		if poyraz.pressed():
			break_gem(near)


## Bulunduğun mağaranın en yakın, kırılmamış kristali.
func _nearest_gem() -> int:
	var me := game.current_target()
	var best := -1
	var bd := 14.0
	for i in CaveSite.GEMS:
		if taken[here].has(i):
			continue
		var d: float = me.global_position.distance_to(CaveSite.data[here].kristal[i])
		if d < bd:
			bd = d
			best = i
	return best


func break_gem(i: int) -> void:
	_pick = i
	_busy = 0.0
	game.walker.set_emote("pick")


func _breaking(w: OnFoot, delta: float) -> void:
	if here < 0 or not is_instance_valid(w) or w.is_down or w.is_destroyed or game.game_state != "play":
		_busy = -1.0
		if is_instance_valid(w):
			w.set_emote("")
		return
	var at: Vector3 = CaveSite.data[here].kristal[_pick]
	w.face_dir(at - w.global_position, delta, 12.0)
	w.lunge(Vector3.ZERO, 0.05)
	_busy += delta
	if _busy < 0.7:
		return
	_busy = -1.0
	w.set_emote("")
	taken[here].append(_pick)
	age[here] = 0.0
	_gems[here][_pick].visible = false
	var pay: int = GEM_PAY[here]
	Combat.puff(self, at + Vector3.UP * 0.5, Color(CaveSite.GLOW[CaveSite.LIST[here].tema], 0.9), 0.8, 0.5)
	Sfx.play("crystal", at, 0.0, randf_range(0.92, 1.1), 8.0)
	game.stats["kristal"] = int(game.stats.get("kristal", 0)) + 1
	var n: int = taken[here].size()
	if n == CaveSite.GEMS:
		pay += FULL_PAY
		game.hud.flash_big("MAĞARA TEMİZLENDİ  +%s" % Economy.fmt(pay), COLOR, 2.4)
		game.hud.show_message("Kristaller bir gün sonra yeniden büyür.")
	else:
		game.hud.show_message("Kristal  +%s   (%d/%d)" % [Economy.fmt(pay), n, CaveSite.GEMS])
	game.economy.add(pay)
	game.stats["magara_kazanc"] = int(game.stats.get("magara_kazanc", 0)) + pay


func _grow(dh: float) -> void:
	for k in 3:
		if taken[k].is_empty():
			continue
		age[k] += dh
		if age[k] >= REGROW and here != k:
			taken[k].clear()
			age[k] = 0.0
			refresh()


func open_chest(k: int) -> void:
	opened.append(k)
	var lid := _chests[k].find_child("kapak", true, false) as Node3D
	var gold := _chests[k].find_child("hazine", true, false) as Node3D
	gold.visible = true
	var tw := create_tween()
	tw.tween_property(lid, "rotation:x", Treasure.LID, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(8.0)
	tw.tween_callback(func() -> void: gold.visible = false)
	var pay: int = CHEST_PAY[k]
	game.economy.add(pay)
	game.stats["magara_sandik"] = opened.size()
	game.stats["magara_kazanc"] = int(game.stats.get("magara_kazanc", 0)) + pay
	Sfx.play("mission_pass", Vector3.INF, -3.0)
	game.hud.flash_big("%s  +%s" % ["MAĞARANIN SANDIĞI" if opened.size() < 3 else "BÜTÜN MAĞARALAR TAMAM", Economy.fmt(pay)], COLOR, 2.4)
	game.hud.show_message("%s: sandık açıldı  (%d/3)" % [CaveSite.LIST[k].ad, opened.size()])
	game.saves.autosave()
	print("[magara] sandik %d +%d" % [k, pay])


# ---------------------------------------------------------------- yarasalar

func _make_bats() -> MultiMeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [-1.0, 1.0]:    # gövdeden iki kanat; düz dururken açık, x ölçeği çırpar
		for t: Array in [[Vector3(0, 0, -0.12), Vector3(s * 0.2, 0.05, -0.14), Vector3(s * 0.12, 0, 0.08)], [Vector3(s * 0.2, 0.05, -0.14), Vector3(s * 0.42, 0.0, 0.02), Vector3(s * 0.12, 0, 0.08)],
				[Vector3(0, 0, -0.12), Vector3(s * 0.12, 0, 0.08), Vector3(0, 0, 0.12)]]:
			for v: Vector3 in t:
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
	for t: Array in [[Vector3(-0.05, 0.02, -0.08), Vector3(0.05, 0.02, -0.08), Vector3(0, 0.0, 0.14)], [Vector3(-0.05, 0.02, -0.08), Vector3(0, 0.09, -0.16), Vector3(0.05, 0.02, -0.08)]]:
		for v: Vector3 in t:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.09, 0.07, 0.08)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	var mesh := st.commit()
	mesh.surface_set_material(0, m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = BATS
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.custom_aabb = AABB(Vector3(2000, -20, -600), Vector3(2000, 200, 2200))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Tünelin ortasında, ilk büyük odanın çıkışındaki halka.
func _roost_ring(k: int) -> int:
	return int(CaveSite.data[k].yol.size() * 0.5)


## Tavana baş aşağı asılırlar.
func _roost(k: int) -> void:
	bats_out[k] = false
	_bat_t[k] = 0.0
	var mm: MultiMesh = _bats[k].multimesh
	var ring: Array = CaveSite.data[k].yol[_roost_ring(k)]
	var side := (ring[1] as Vector3).cross(Vector3.UP)
	for i in BATS:
		var a := fposmod(i * 0.618, 1.0) * 2.0 - 1.0
		var b := fposmod(i * 0.377, 1.0) * 2.0 - 1.0
		var p: Vector3 = ring[0] + side * a * float(ring[2]) * 0.45 + (ring[1] as Vector3) * b * 2.4 + Vector3.UP * (float(ring[3]) * (0.93 - 0.16 * a * a))
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, i * 1.7) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(0.35, 1.0, 1.3)), p))
	_bats[k].visible = true


func scare(k: int) -> void:
	if bats_out[k]:
		return
	bats_out[k] = true
	_bat_t[k] = 0.0
	Sfx.play("bats", CaveSite.data[k].yol[_roost_ring(k)][0] + Vector3.UP * 3.0, 2.0, 1.0, 12.0)


func _fly(k: int, delta: float) -> void:
	var line: Array = CaveSite.data[k].yol
	var start := _roost_ring(k)
	var me := game.current_target()
	if not bats_out[k]:
		if here == k and is_instance_valid(me) and me.global_position.distance_to(line[start][0]) < 13.0:
			scare(k)
		return
	_bat_t[k] += delta
	var t: float = _bat_t[k]
	if t > 90.0 and here != k:
		_roost(k)
		return
	if t > 14.0:
		_bats[k].visible = false
		return
	var mm: MultiMesh = _bats[k].multimesh
	for i in BATS:
		var tt := maxf(t - 0.05 * i, 0.0)
		var s := start * CaveSite.RINGS - tt * (9.0 + (i % 5) * 0.8)   # ağza kalan yol
		var p := _bat_at(k, line, s, i, tt)
		var q := _bat_at(k, line, s - 0.6, i, tt + 0.06)
		var f := (q - p).normalized()
		var flap := 0.62 + 0.38 * sin(tt * 26.0 + i * 1.9)
		mm.set_instance_transform(i, Transform3D(Basis.looking_at(f, Vector3.UP) * Basis.from_scale(Vector3(flap, 1.0 + (1.0 - flap) * 2.0, 1.0)), p))


func _bat_at(k: int, line: Array, s: float, i: int, t: float) -> Vector3:
	var a := i * 2.4 + t * (1.6 + 0.2 * (i % 3))
	var swirl := Vector2(cos(a), sin(a * 1.3))
	if s <= 0.0:   # dışarıda yükselip dağılırlar
		var o := -s
		return CaveSite.world(k, s, swirl.x * (1.6 + o * 0.16) + (i % 7 - 3) * o * 0.05, CaveSite.mouth(k).y + 3.2 + swirl.y * 0.8 + o * 0.42)
	var g := clampf(s / CaveSite.RINGS, 0.0, line.size() - 1.001)
	var r0: Array = line[int(g)]
	var r1: Array = line[int(g) + 1]
	var u := g - int(g)
	var c := (r0[0] as Vector3).lerp(r1[0], u)
	var side := (r0[1] as Vector3).cross(Vector3.UP)
	var out := smoothstep(0.0, 0.9, t)
	return c + side * swirl.x * float(r0[2]) * 0.42 + Vector3.UP * (lerpf(float(r0[3]) * 0.9, float(r0[3]) * 0.55 + swirl.y * 0.9, out))


# ---------------------------------------------------------------- harita, kayıt

func refresh() -> void:
	for k in 3:
		for i in CaveSite.GEMS:
			_gems[k][i].visible = not taken[k].has(i)
		(_chests[k].find_child("kapak", true, false) as Node3D).rotation.x = Treasure.LID if opened.has(k) else 0.0
		(_chests[k].find_child("hazine", true, false) as Node3D).visible = false


func blips() -> Array:
	var out := []
	var me := game.current_target()
	if not is_instance_valid(me):
		return out
	for k in 3:
		if me.global_position.distance_to(CaveSite.mouth(k)) < 260.0:
			out.append([CaveSite.mouth(k), COLOR, 6.0, false])
	return out


func get_state() -> Dictionary:
	return {"kristal": taken.duplicate(true), "yas": age.duplicate(), "sandik": opened.duplicate()}


func set_state(d: Dictionary) -> void:
	reset()
	var t: Array = d.get("kristal", [])
	var a: Array = d.get("yas", [])
	for k in mini(t.size(), 3):
		for i: Variant in t[k]:
			if int(i) >= 0 and int(i) < CaveSite.GEMS and not taken[k].has(int(i)):
				taken[k].append(int(i))
		age[k] = float(a[k]) if k < a.size() else 0.0
	for k: Variant in d.get("sandik", []):
		if int(k) in [0, 1, 2] and not opened.has(int(k)):
			opened.append(int(k))
	refresh()


func reset() -> void:
	taken = [[], [], []]
	age = [0.0, 0.0, 0.0]
	opened.clear()
	_busy = -1.0
	here = -1
	_told = false
	for k: int in BAT_CAVES:
		_roost(k)
	refresh()
