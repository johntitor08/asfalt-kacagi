class_name Home
extends Node3D
## Oyuncunun Yeşiltepe'deki evi. Şehirde bir işaret (E: Evine gir); içeride oyun yaşam simülasyonuna döner:
## yukarıdan bakan kamera, fareyle tıklanan eşyalar ve kişiler, sıraya giren işler, zaman hızı ve eşya alma modu.
## Evin içi şehirden çok uzakta kuruludur; içerideyken oyun durumu "home" olur ve şehirdeki işler bekler.

const BASE := Vector3(-4000.0, 0.0, -4000.0)
const SPOT := [Vector2i(1, 6), Vector2i(2, 6)]
const COLOR := Color(1.0, 0.72, 0.9)
const SPEEDS := [0.0, 1.0, 3.0, 8.0]
const SLEEP_RATE := 26.0
const WORK_RATE := 42.0
const MAX_QUEUE := 6
const STAY := 5.0                     # misafirin kalma süresi (oyun saati)
const GATE := Vector2i(7, 20)         # bahçe kapısının içi
const YARD := Vector2i(7, 13)         # sokak kapısının önü

var game: Game
var city: City
var life: Life
var ui: HomeUI
var grid := HomeGrid.new()
var shell: HomeShell
var marker: WorldMarker
var inside := false
var prompt := ""
var mode := "yasa"                    # "yasa" ya da "al" (eşya alma, taşıma)
var speed_i := 1
var me: HomeSim
var folk: Array[HomeSim] = []         # misafirler ve eş
var coming: Array = []                # [komşu, geliş zamanı (life.clock)]
var ghost: HomeGrid.Item              # imlecin ucundaki eşya
var ghost_new := false
var ghost_from: Array = []
var ghost_error := ""
var cam: Camera3D
var cam_yaw := 0.55
var cam_dist := 17.0
var cam_at := Vector3(5.5, 0.0, 3.6)
var _world: Node3D
var _pad: MeshInstance3D              # yerleştirirken eşyanın altındaki yeşil/kırmızı alan
var _lines: MeshInstance3D
var _rng := RandomNumberGenerator.new()
var _left_at := {}                    # komşu -> gideceği zaman
var _job_told := -1
var _walkers: Array = []              # arabandan inip kapında bekleyen misafirler: [Pedestrian, yürüme süresi, id]
var _busy := false                    # geçiş karartması sürüyor
var _aabbs := {}


func _ready() -> void:
	_rng.randomize()
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 9.0
	marker.radius = 1.0
	marker.label = "EVİN"
	var xf := city.curb_sign_xf(SPOT[0], SPOT[1], City.BLOCK * 0.5)
	marker.position = xf.origin - xf.basis.z * 1.2
	add_child(marker)
	_world = Node3D.new()
	_world.position = BASE
	_world.visible = false
	_world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_world)
	cam = Camera3D.new()
	cam.fov = 38.0
	cam.far = 400.0
	_world.add_child(cam)
	_pad = MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3.ONE
	_pad.mesh = pm
	_pad.visible = false
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pad.material_override = m
	_world.add_child(_pad)
	_lines = MeshInstance3D.new()
	_lines.visible = false
	_world.add_child(_lines)
	ui = HomeUI.new()
	ui.home = self
	ui.life = life
	ui.game = game
	add_child(ui)
	life.note.connect(func(t: String) -> void:
		if inside:
			ui.toast(t)
		elif game.game_state == "play":
			game.hud.show_message(t))


# ---------------------------------------------------------------- kapı: giriş, çıkış

## Şu an eve girilebilir mi? ("" : evet, yoksa nedeni)
func enter_block() -> String:
	if game.wanted.stars > 0:
		return "Polisi evine getiremezsin! Önce onları atlat."
	if game.story.active or game.missions.active or game.race.active or game.taxi.carrying or game.bounty.active or game.smuggling.active or game.vigilante.active or game.fire.active or (game.heist and game.heist.active) or (game.derby and game.derby.active) or (game.haul and game.haul.active) or (game.prison and game.prison.active) or (game.football and game.football.active) or (game.lunapark and game.lunapark.active) or (game.poyraz and game.poyraz.storm.active) or game.snatch.active or (game.metro and game.metro.busy()):
		return "Önce elindeki işi bitir."
	return ""


# ---------------------------------------------------------------- eve çağırma

const NO_HOME := ["Tanımadığım birinin evine gitmem.", "Bugün olmaz, işim var.", "Belki başka zaman."]
const YES_HOME := ["Olur, bir çayını içerim!", "Ne iyi olur, birazdan gelirim!", "Tamam, adresi biliyorum!"]

## Şu an biri eve çağrılabilir mi? ("" : evet, yoksa nedeni)
func invite_block() -> String:
	if game.wanted.stars > 0:
		return "Peşinde polis varken kimse evine gelmez."
	if life.expected.size() >= 3:
		return "Evine zaten üç kişi çağırdın."
	return ""


## Bu yaya gelir mi? Karizma ve çiçek işe yarar; tanıdık her zaman gelir.
func accepts(look: int, charm := 0) -> bool:
	return life.met.has("m%d" % look) or absi(look / 19) % 100 < 55 + 8 * life.level("karizma") + charm


## Sokaktaki birini eve çağırır. Döner: geliyor mu.
func invite(p: Pedestrian, charm := 0) -> bool:
	var why := invite_block()
	if why != "":
		game.hud.show_message(why)
		return false
	p.set_meta("eve_soruldu", true)
	var h := 1.75 if p.post_lift != 0.0 else 2.15
	if not accepts(p.look_seed, charm):
		StreetKit.say(p, NO_HOME[_rng.randi() % NO_HOME.size()], 2.8, Color.WHITE, h)
		return false
	var id := life.meet(p.look_seed)
	life.expect(id)
	StreetKit.say(p, YES_HOME[_rng.randi() % YES_HOME.size()], 2.8, Color.WHITE, h)
	game.hud.show_message("%s evine gelecek. Yeşiltepe'deki evine gir (EVİN işareti), kapıyı çalar." % life.npc(id).ad)
	Sfx.play("checkpoint", Vector3.INF, -6.0, 1.2)
	print("[ev] cagrildi: %s" % id)
	return true


## Araçtaki yolcu evin önünde iner, kapıda bekler ve oyuncuyla birlikte girer.
func near_door(p: Vector3) -> bool:
	return Vector2(p.x - marker.global_position.x, p.z - marker.global_position.z).length() < 22.0


func bring(car: Vehicle, look: int) -> void:
	var id := life.meet(look)
	life.add_rel(id, 6.0, 0.0)
	life.expect(id, true)
	var p := game.taxi.let_out(car, look)
	game.peds.peds.erase(p)
	var side := city.curb_sign_xf(SPOT[0], SPOT[1], City.BLOCK * 0.5).basis.x
	p.walk_to = marker.global_position + side * (1.5 + 0.9 * _walkers.size())  # işaretin içi oyuncuya kalsın
	_walkers.append([p, 14.0, id])
	game.hud.show_message("\"%s\"  %s kapıda seni bekliyor: evine gir." % [YES_HOME[0], life.npc(id).ad])
	print("[ev] yolcu eve geldi: %s" % id)


func _walk_in(delta: float) -> void:
	for a: Array in _walkers.duplicate():
		a[1] -= delta
		var p: Pedestrian = a[0] if is_instance_valid(a[0]) else null
		if p == null or p.is_down or p.is_destroyed:  # başına iş geldi: gelmekten vazgeçer
			_walkers.erase(a)
			for e: Array in life.expected.duplicate():
				if e[0] == a[2]:
					life.expected.erase(e)
			if p:
				p.leave_post()
				p.walk_to = Vector3.INF
				game.peds.adopt(p)
			continue
		if not p.posted and (p.arrived or float(a[1]) < 0.0):
			p.walk_to = Vector3.INF
			p.post(Vector3.FORWARD)
		if p.posted:
			var me := game.walker.global_position if is_instance_valid(game.walker) else game.player.global_position if is_instance_valid(game.player) else p.global_position
			var to := (me - p.global_position) * Vector3(1, 0, 1)
			if to.length() > 70.0:  # oyuncu gitti: içeride bekler
				_walkers.erase(a)
				p.queue_free()
			elif to.length() > 0.5:
				p.post_face = to.normalized()


func _clear_walkers() -> void:
	for a: Array in _walkers:
		if is_instance_valid(a[0]):
			(a[0] as Node).queue_free()
	_walkers.clear()


func _physics_process(delta: float) -> void:
	prompt = ""
	if not _walkers.is_empty():
		_walk_in(delta)
	if inside or _busy or game.game_state != "play" or not is_instance_valid(game.walker):
		return
	var w := game.walker
	if w.in_car_anim() or w.is_down or game.street.act != "":
		return
	var d := w.global_position - marker.global_position
	if Vector2(d.x, d.z).length() > 2.4:
		return
	prompt = "E: Evine gir"
	if Input.is_action_just_pressed("talk"):
		var r := enter_block()
		if r != "":
			game.hud.show_message(r)
			return
		_busy = true
		w.controls_enabled = false
		await ui.fade(true)
		_busy = false
		if game.game_state == "play" and is_instance_valid(game.walker) and not game.walker.is_down and not game.walker.in_car_anim() and enter_block() == "":
			enter_now()
		elif is_instance_valid(game.walker):
			game.walker.controls_enabled = true
		ui.fade(false)


func enter_now() -> void:
	var first := not life.started
	life.start()
	life.at_home = true
	inside = true
	game.game_state = "home"
	var w := game.walker
	w.visible = false
	w.controls_enabled = false
	w.velocity = Vector3.ZERO
	w.process_mode = Node.PROCESS_MODE_DISABLED
	game.hud.visible = false
	game.daynight.can_skip = false
	game.weather._rain_fx.visible = false
	_world.visible = true
	mode = "yasa"
	speed_i = 1
	rebuild(true)
	me = _spawn("", HomeGrid.center(Vector2i(7, 10)))
	me.rotation.y = 0.0
	var sp := life.spouse()
	if sp != "" and (game.daynight.hours >= 17.0 or game.daynight.hours < 9.0):  # eş zaten evde
		var s := arrive(sp)
		s.clear()
		s.position = HomeGrid.center(Vector2i(9, 8))
	_clear_walkers()
	for e: Array in life.expected.duplicate():  # birlikte gelinenler
		if bool(e[2]) and guest(e[0]) == null:
			life.expected.erase(e)
			arrive(e[0])
			life.event("davet")
	cam.current = true
	_place_cam()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ui.show_home()
	if not life.expected.is_empty() and not _visit_hour():
		ui.toast("Çağırdığın misafir sabah 8'den sonra gelir.")
	Sfx.play("door", Vector3.INF, -6.0)
	print("[ev] girildi")
	if first:
		ui.toast("Evine hoş geldin! Eşyalara ve kişilere tıklayıp ne yapacağını seç.")


## Evden çıkar; oyuncu kapının önünde yaya olur.
func leave_now() -> void:
	if not inside:
		return
	_close()
	var w := game.walker
	var pos := marker.global_position
	var hp := 100.0
	if is_instance_valid(w):
		pos = w.global_position
		hp = w.health
		w.queue_free()
	game.walker = null
	game._spawn_walker(pos, hp)
	game.game_state = "play"
	game.hud.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	print("[ev] cikildi")


## İçeriyi kapatır (kayıt yüklenirken de çağrılır; yayaya dokunmaz).
func _close() -> void:
	inside = false
	life.at_home = false
	life.asleep = false
	life.working = false
	cancel_ghost()
	_world.visible = false
	for s in folk:
		if is_instance_valid(s):
			s.queue_free()
	folk.clear()
	for c: Array in coming:  # kapıyı çalmadan çıktın: sonra yine gelir
		life.expect(c[0])
	coming.clear()
	_left_at.clear()
	if is_instance_valid(me):
		me.queue_free()
	me = null
	for it in grid.items:
		it.users.clear()
	ui.hide_home()
	game.radio.home_music = false
	game.daynight.rate = 1.0
	game.daynight.can_skip = not game.online.active
	game.weather._rain_fx.visible = true
	game.camera._cam.current = true


func reset() -> void:
	if inside:
		_close()
	_clear_walkers()
	prompt = ""
	_job_told = -1


func ask_leave() -> void:
	if _busy or life.working:
		return
	_busy = true
	await ui.fade(true)
	_busy = false
	leave_now()
	ui.fade(false)


## Duraklatma menüsünden dönüş.
func resume() -> void:
	game.game_state = "home"
	game.hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ui.visible = true


# ---------------------------------------------------------------- kurulum

## Evi yeniden kurar. with_items: eşyalar da baştan (girişte).
func rebuild(with_items := false) -> void:
	if with_items:
		for it in grid.items:
			if is_instance_valid(it.node):
				it.node.queue_free()
		grid.items.clear()
		for a: Array in life.items:
			var it := HomeGrid.make_item(a)
			_dress(it)
			grid.items.append(it)
	grid.setup(life.rooms)
	if shell == null:
		shell = HomeShell.new()
		_world.add_child(shell)
	shell.build(grid, life.wall, life.floor_i)
	_draw_grid()


func _dress(it: HomeGrid.Item) -> void:
	it.node = (load("res://assets/models/ev/%s.glb" % it.id) as PackedScene).instantiate()
	it.node.transform = it.xf()
	_world.add_child(it.node)
	if it.id == "bitki":  # yapraklar duvara girmesin
		(it.node.get_child(0) as Node3D).scale = Vector3.ONE * 0.72
	if it.id == "lamba":
		var l := OmniLight3D.new()
		l.name = "isik"
		l.position = Vector3(0, 1.5, 0)
		l.omni_range = 4.5
		l.light_color = Color(1.0, 0.85, 0.6)
		it.node.add_child(l)


func _spawn(id: String, p: Vector3) -> HomeSim:
	var s := HomeSim.new()
	_world.add_child(s)
	s.setup(self, id)
	s.position = p
	return s


func _draw_grid() -> void:
	var im := ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 1, 1, 0.22)
	im.surface_begin(Mesh.PRIMITIVE_LINES, m)
	for c: Vector2i in grid.room_of:
		var p := Vector3(c.x, 0.0, c.y) * HomeGrid.C + Vector3(0, 0.035, 0)
		for e: Vector3 in [Vector3(HomeGrid.C, 0, 0), Vector3(0, 0, HomeGrid.C)]:
			im.surface_add_vertex(p)
			im.surface_add_vertex(p + e)
	im.surface_end()
	_lines.mesh = im


# ---------------------------------------------------------------- her kare

func rate() -> float:
	if mode == "al" or speed_i == 0:
		return 0.0
	if life.working:
		return WORK_RATE
	if life.asleep and folk.filter(func(s: HomeSim) -> bool: return s.who != life.spouse()).is_empty():
		return SLEEP_RATE
	return SPEEDS[speed_i]


func _process(delta: float) -> void:
	if not inside or game.game_state != "home":
		return
	var dt := delta * rate()
	# online'da saat sunucunundur: hızlandırınca yalnızca evdekilerin işleri hızlanır
	game.daynight.rate = 1.0 if game.online.active else rate()
	var lit := clampf(DayNightCycle.night * 1.5, 0.0, 1.4) if life.power_on() else 0.0
	shell.lights(lit)
	for it in grid.items:
		if it.id == "lamba" and is_instance_valid(it.node):
			var l := it.node.get_node("isik") as OmniLight3D
			l.visible = lit > 0.02
			l.light_energy = lit * 1.2
	if dt > 0.0:
		step(dt)
	game.radio.home_music = life.power_on() and me.current().get("id", "") in ["dinle", "dans"] and not me.walking() and dt > 0.0
	_move_cam(delta)
	if ghost:
		_move_ghost()


## Evdekileri dt hızlandırılmış saniye ilerletir (saat ve ihtiyaçlar DayNightCycle ve Life'ta akar).
func step(dt: float) -> void:
	life.asleep = me.pose == "yat" and me.current().get("id", "") in ["uyu", "kestir", "bayil"]
	me.tick(dt)
	for s in folk.duplicate():
		if is_instance_valid(s):
			s.tick(dt)
			_brain(s)
	_visits()
	_accidents()
	_autonomy()


func _move_cam(delta: float) -> void:
	var v := Vector2(Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left"),
		Input.get_action_strength("brake") - Input.get_action_strength("accelerate"))
	if v.length() > 0.1:
		cam_at += Vector3(v.x, 0, v.y).rotated(Vector3.UP, cam_yaw) * delta * cam_dist * 0.7
	var turn := (1.0 if Input.is_physical_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_Q) else 0.0)
	if game.online.typing:
		turn = 0.0
	cam_yaw += turn * delta * 1.8
	cam_at.x = clampf(cam_at.x, -6.0, 14.0)
	cam_at.z = clampf(cam_at.z, -5.0, 9.0)
	_place_cam()


func _place_cam() -> void:
	var pitch := lerpf(0.72, 0.98, clampf((cam_dist - 6.0) / 16.0, 0.0, 1.0))
	var back := Vector3(0, sin(pitch), cos(pitch)).rotated(Vector3.UP, cam_yaw)
	cam.position = cam_at + back * cam_dist + Vector3(0, 0.4, 0)
	cam.look_at(BASE + cam_at + Vector3(0, 0.4, 0))
	cam.v_offset = -cam_dist * 0.035  # alttaki panel evi örtmesin
	shell.cut_for(Vector3(0, 0, -1).rotated(Vector3.UP, cam_yaw))


func zoom(k: float) -> void:
	cam_dist = clampf(cam_dist * k, 5.0, 21.0)


# ---------------------------------------------------------------- girdi

func _unhandled_input(event: InputEvent) -> void:
	if not inside or game.game_state != "home" or game.menu.visible:
		return
	var used := true
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			match mb.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					zoom(0.9)
				MOUSE_BUTTON_WHEEL_DOWN:
					zoom(1.11)
				MOUSE_BUTTON_LEFT:
					click(mb.position)
				MOUSE_BUTTON_RIGHT:
					if ghost:
						cancel_ghost()
					else:
						ui.close_popup()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			cam_yaw -= mm.relative.x * 0.006
		elif mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			cam_at += Vector3(-mm.relative.x, 0, -mm.relative.y).rotated(Vector3.UP, cam_yaw) * cam_dist * 0.0009
	elif event.is_action_pressed("quit") or event.is_action_pressed("pause"):
		if ghost:
			cancel_ghost()
		elif not ui.close_any():
			game.menu.show_pause()
	elif event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).physical_keycode:
			KEY_SPACE:
				set_speed(1 if speed_i == 0 else 0)
			KEY_1, KEY_2, KEY_3:
				set_speed((event as InputEventKey).physical_keycode - KEY_0)
			KEY_R:
				rotate_ghost()
			KEY_B:
				ui.toggle_panel("al")
			KEY_DELETE:
				sell_ghost()
			_:
				used = not (event.is_action("music_up") or event.is_action("music_down"))
	else:
		used = false
	if used:
		get_viewport().set_input_as_handled()


func set_speed(i: int) -> void:
	speed_i = clampi(i, 0, SPEEDS.size() - 1)
	Sfx.play("switch", Vector3.INF, -12.0)


func ray(at: Vector2) -> Array[Vector3]:
	return [cam.project_ray_origin(at) - BASE, cam.project_ray_normal(at)]


func ground(at: Vector2) -> Vector3:
	var r := ray(at)
	if r[1].y > -0.01:
		return Vector3.INF
	return r[0] - r[1] * (r[0].y / r[1].y)


func pick_sim(at: Vector2) -> HomeSim:
	var r := ray(at)
	var best: HomeSim = null
	var bd := 0.45
	for s: HomeSim in folk + [me]:
		if not is_instance_valid(s) or not s.visible:
			continue
		var c := s.position + Vector3(0, 0.9 if s.pose != "yat" else 0.6, 0)
		var d := (c - r[0]).cross(r[1]).length()
		if d < bd:
			bd = d
			best = s
	return best


func pick_item(at: Vector2) -> HomeGrid.Item:
	var r := ray(at)
	var best: HomeGrid.Item = null
	var bd := INF
	for it in grid.items:
		if it == ghost:
			continue
		var inv := it.xf().affine_inverse()
		var box := item_box(it.id)
		var hit: Variant = box.intersects_ray(inv * r[0], inv.basis * r[1])
		if hit == null:
			continue
		var d := (it.xf() * (hit as Vector3)).distance_to(r[0]) + (50.0 if it.data().has("hali") else 0.0)
		if d < bd:
			bd = d
			best = it
	return best


func item_box(id: String) -> AABB:
	if not _aabbs.has(id):
		var n: Node3D = (load("res://assets/models/ev/%s.glb" % id) as PackedScene).instantiate()
		var b := AABB()
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			b = b.merge(mi.mesh.get_aabb()) if b.size != Vector3.ZERO else mi.mesh.get_aabb()
		n.free()
		_aabbs[id] = b
	return _aabbs[id]


func click(at: Vector2) -> void:
	if ui.close_popup() and mode == "yasa":
		return
	if ghost:
		drop_ghost()
		return
	if mode == "al":
		var it := pick_item(at)
		if it:
			lift(it)
		return
	var s := pick_sim(at)
	if s == me:
		ui.self_menu(at)
	elif s:
		ui.npc_menu(s, at)
	else:
		var it := pick_item(at)
		if it and (it.data().isler as Array).size() > 0:
			ui.item_menu(it, at)
		else:
			var g := ground(at)
			if g != Vector3.INF:
				go_to(g)


# ---------------------------------------------------------------- işler

func go_to(p: Vector3) -> void:
	if life.working or not HomeGrid.AREA.has_point(grid.cell_at(p)):
		return
	if me.current().get("id", "") == "git":
		me.clear()
	_enqueue({"ad": "Buraya git", "id": "git", "adimlar": [{"yer": "nokta", "nokta": p, "poz": "stand", "dk": 0.0}]})


func _enqueue(t: Dictionary) -> bool:
	if life.working:
		return false
	if me.current().get("oto", false) and not t.get("oto", false):
		me.clear()  # oyuncunun isteği kendiliğinden yapılan işin önüne geçer
	if me.queue.size() >= MAX_QUEUE:
		ui.toast("Sıra dolu. Önce birini iptal et.")
		return false
	me.add(t)
	return true


## İş şu an yapılabilir mi? ("" : evet, yoksa nedeni)
func act_block(act: String, it: HomeGrid.Item) -> String:
	var a: Dictionary = LifeData.ACTS[act]
	if it.data().has("elektrik") and not life.power_on():
		return "elektrik kesik"
	if game.economy.money < int(a.get("para", 0)):
		return "%s gerekli" % Economy.fmt(int(a.para))
	if a.has("seviye") and life.level(a.seviye[0]) < int(a.seviye[1]):
		return "%s seviyesi %d gerekli" % [LifeData.SKILLS[a.seviye[0]], int(a.seviye[1])]
	if act in ["uyu", "kestir"] and float(life.needs.enerji) > 90.0:
		return "uykun yok"
	if act == "sofra" and _awake_folk().is_empty():
		return "misafirin yok"
	if act == "davet" and coming.size() + folk.size() >= 3:
		return "ev kalabalık"
	if act == "kos" and float(life.needs.enerji) < 15.0:
		return "çok yorgunsun"
	if String(a.yer) == "ust" and free_place(it) < 0:
		return "dolu"
	return ""


func free_place(it: HomeGrid.Item, who: HomeSim = null) -> int:
	for i in (it.data().get("yer", []) as Array).size():
		if not it.users.has(i) or not is_instance_valid(it.users[i]) or it.users[i] == (who if who else me):
			return i
	return -1


func _awake_folk() -> Array:
	return folk.filter(func(s: HomeSim) -> bool: return is_instance_valid(s) and not s.leaving and s.pose != "yat")


## Oyuncuya iş verir. arg: davet edilen komşu, seçilen meslek ya da kıyafet.
func do(act: String, it: HomeGrid.Item, arg: Variant = null, auto := false) -> bool:
	var why := act_block(act, it)
	if why != "":
		ui.toast("%s: %s" % [LifeData.ACTS[act].ad, why])
		return false
	return _enqueue(_task(act, it, me, arg, auto))


func _task(act: String, it: HomeGrid.Item, s: HomeSim, arg: Variant = null, auto := false) -> Dictionary:
	var a: Dictionary = LifeData.ACTS[act]
	var mine := s == me
	var main := {"yer": "on", "esya": it, "poz": a.poz, "dk": float(a.dk), "ver": (a.ver as Dictionary).duplicate()}
	if a.has("xp"):
		main["xp"] = a.xp
	var steps: Array = []
	match String(a.yer):
		"ust":
			main["yer"] = "ust"
			main["yuva"] = maxi(free_place(it, s), 0)
		"otur":
			if it.id == "kitaplik":
				steps.append({"yer": "on", "esya": it, "poz": "give", "dk": 2.0})
			var seat := find_seat(it, s)
			if not seat.is_empty():
				main["yer"] = "ust"
				main["esya"] = seat[0]
				main["yuva"] = seat[1]
			else:
				main["poz"] = "play" if it.id == "kitaplik" else "stand"
	steps.append(main)
	var t := {"ad": a.ad, "id": act, "adimlar": steps, "oto": auto, "esya": it}
	if not mine:
		return t
	var bas: Array[Callable] = []
	if it.data().has("elektrik"):
		bas.append(func() -> bool:
			if not life.power_on():
				ui.toast("Elektrik kesik. Önce faturayı öde.")
				return false
			return true)
	if a.has("para"):
		bas.append(func() -> bool: return life.pay(int(a.para)))
	(steps[0] as Dictionary)["bas"] = func() -> bool:
		for c in bas:
			if not bool(c.call()):
				return false
		return true
	match act:
		"uyu":
			var q := float(it.data().get("kalite", 1.0))
			main["tik"] = func(dm: float) -> void: life.give("enerji", dm / 60.0 * 12.5 * q)
			main["dur"] = func() -> bool: return float(life.needs.enerji) >= 99.5 or float(life.needs.tuvalet) < 6.0 or float(life.needs.aclik) < 6.0
			t["bit"] = func() -> void:
				if q > 1.2 and float(life.needs.enerji) > 90.0:
					life.add_buff("Mis gibi uyudum", 6.0, 8.0)
		"atistir", "pisir":
			var eat := _eat_step(35.0 if act == "atistir" else 50.0 + 9.0 * life.level("asci"), 10.0 if act == "atistir" else 20.0)
			steps.append(eat)
			if act == "pisir":
				main["bit"] = func() -> void:
					if _rng.randf() < 0.3 - 0.1 * life.level("asci"):
						eat["ver"] = {"aclik": 22.0, "eglence": -6.0}
						me.say("Yemek yandı!", 2.4, Color(1.0, 0.7, 0.6))
					else:
						eat["ver"] = {"aclik": 50.0 + 9.0 * life.level("asci"), "eglence": 3.0 * life.level("asci")}
						life.event("pisir")
		"sofra":
			var eat2 := _eat_step(55.0 + 9.0 * life.level("asci"), 25.0)
			eat2["ver"]["sosyal"] = 25.0
			steps.append(eat2)
			main["bit"] = func() -> void:
				life.event("sofra")
				for g: HomeSim in _awake_folk():
					g.clear()
					g.add({"ad": "Yemek", "id": "ye", "adimlar": [_eat_step(0.0, 25.0, g)]})
					g.say(["Ellerine sağlık!", "Mis gibi kokuyor!", "Çok acıkmıştım!"][_rng.randi() % 3])
					life.add_rel(g.who, 9.0 + 1.5 * life.level("asci"), 0.0)
		"pizza":
			steps.append({"yer": "nokta", "nokta": HomeGrid.center(Vector2i(7, 11)), "poz": "stand", "dk": 20.0, "bit": func() -> void: me.say("Pizza geldi!")})
			steps.append(_eat_step(60.0, 18.0))
		"dus", "kitap", "kos", "cal", "dans":
			t["bit"] = func() -> void: life.event(act)
		"serbest":
			t["bit"] = func() -> void: _earn(40 + 35 * life.level("bilgi"), "Serbest iş teslim edildi")
		"kayit":
			t["bit"] = func() -> void: _earn(120 * life.level("muzik"), "Besten satıldı")
		"kiyafet":
			t["ad"] = "Giyin: %s" % LifeData.OUTFITS[int(arg)][0]
			t["bit"] = func() -> void:
				life.outfit = int(arg)
				game.refresh_look()
				me.relook()
		"davet":
			t["ad"] = "Ara: %s" % life.npc(arg).ad
			t["bit"] = func() -> void: _call_npc(String(arg))
		"isbul":
			t["ad"] = "İşe başvur: %s" % LifeData.CAREERS[arg].ad
			t["bit"] = func() -> void: life.set_job(String(arg))
	return t


func _earn(n: int, text: String) -> void:
	game.economy.add(n)
	game.stats["maas"] = int(game.stats.get("maas", 0)) + n
	ui.toast("%s: +%s" % [text, Economy.fmt(n)])


## Yemek yeme adımı: önce masadaki sandalye, sonra koltuk, yoksa ayakta.
func _eat_step(food: float, dk: float, s: HomeSim = null) -> Dictionary:
	var st := {"yer": "burada", "poz": "give", "dk": dk, "ver": {"aclik": food}}
	var best := find_eat_seat(s if s else me)
	if not best.is_empty():
		st["yer"] = "ust"
		st["esya"] = best[0]
		st["yuva"] = best[1]
		st["poz"] = "sit"
	return st


func find_eat_seat(s: HomeSim) -> Array:
	var best: Array = []
	var bs := -INF
	for it in grid.items:
		if not it.id in ["sandalye", "koltuk", "kanepe_luks"] or grid.around(it).is_empty():
			continue
		var i := free_place(it, s)
		if i < 0:
			continue
		var score := -it.xf().origin.distance_to(s.position) * 0.1
		for t in grid.items:
			if t.id == "masa" and t.xf().origin.distance_to(it.xf().origin) < 1.3:
				score += 10.0
		if score > bs:
			bs = score
			best = [it, i]
	return best


## İzlemek ya da okumak için yer: eşyaya bakan, yakın ve boş koltuk / sandalye. [eşya, yer] ya da [].
func find_seat(target: HomeGrid.Item, s: HomeSim) -> Array:
	var best: Array = []
	var bs := -INF
	var tp := target.xf().origin
	var book := target.id in ["kitaplik", "pikap"]
	for it in grid.items:
		if not it.id in ["sandalye", "koltuk", "kanepe_luks"] or grid.around(it).is_empty():
			continue
		var i := free_place(it, s)
		if i < 0:
			continue
		var to := tp - it.xf().origin
		var d := to.length()
		var face := it.xf().basis.z.dot(to / maxf(d, 0.01))
		if d > 7.0 or (not book and (face < 0.45 or grid.room_at(it) != grid.room_at(target))):
			continue
		var score := float(it.data().get("kalite", 1.0)) * 3.0 - d * 0.35 + (0.0 if book else face)
		if score > bs:
			bs = score
			best = [it, i]
	return best


# ---------------------------------------------------------------- işe gitme

func go_work() -> void:
	var why := life.work_block()
	if why != "":
		ui.toast(why)
		return
	me.clear()
	var dk := float(LifeData.CAREERS[life.job].sure) * 60.0
	_enqueue({"ad": "İş: %s" % life.job_title(), "id": "is", "kilit": true, "adimlar": [
		{"yer": "nokta", "nokta": HomeGrid.center(GATE), "poz": "stand", "dk": 0.0},
		{"yer": "burada", "poz": "stand", "dk": dk, "bas": func() -> void:
			me.visible = false
			life.begin_work(), "bit": _back_from_work},
		{"yer": "nokta", "nokta": HomeGrid.center(Vector2i(7, 10)), "poz": "stand", "dk": 0.0}]})


func _back_from_work() -> void:
	me.visible = true
	var title := life.job_title()
	var r := life.finish_work()
	if r.terfi:
		ui.toast("TERFİ! Yeni unvanın: %s  (+%s)" % [life.job_title(), Economy.fmt(int(r.ucret))])
		Sfx.play("mission_pass", Vector3.INF, -4.0)
	else:
		ui.toast("Mesai bitti (%s): +%s" % [title, Economy.fmt(int(r.ucret))])
	print("[ev] mesai bitti: %s +%d" % [title, int(r.ucret)])


# ---------------------------------------------------------------- kişiler

func guest(id: String) -> HomeSim:
	for s in folk:
		if is_instance_valid(s) and s.who == id:
			return s
	return null


func _call_npc(id: String) -> void:
	var nm := String(life.npc(id).ad)
	var h := game.daynight.hours
	if h < 8.0 or h >= 22.0:
		ui.toast("%s: Bu saatte olmaz, gündüz ara." % nm)
		return
	for c: Array in coming:
		if c[0] == id:
			return
	if guest(id) == null:
		coming.append([id, life.clock + 0.4])
		ui.toast("%s birazdan geliyor." % nm)


func arrive(id: String) -> HomeSim:
	var s := _spawn(id, HomeGrid.center(GATE))
	folk.append(s)
	_left_at[id] = life.clock + STAY
	s.add({"ad": "Gel", "id": "gel", "adimlar": [{"yer": "nokta", "nokta": HomeGrid.center(Vector2i(8, 8)), "poz": "stand", "dk": 1.0,
		"bit": func() -> void: s.say(_line("gelis") if life.spouse() != id else "Ben geldim!")}]})
	return s


func _line(k: String) -> String:
	var a: Array = LifeData.LINES[k]
	return a[_rng.randi() % a.size()]


func _visit_hour() -> bool:
	return game.daynight.hours >= 8.0 and game.daynight.hours < 22.0


func _visits() -> void:
	if _visit_hour():
		for e: Array in life.expected.duplicate():
			if coming.size() + folk.size() >= 3:
				break
			life.expected.erase(e)
			if guest(e[0]) == null and not coming.any(func(c: Array) -> bool: return c[0] == e[0]):
				coming.append([e[0], life.clock + _rng.randf_range(0.1, 0.35)])
	for c: Array in coming.duplicate():
		if life.clock >= float(c[1]):
			coming.erase(c)
			arrive(String(c[0]))
			life.event("davet")
	var sp := life.spouse()
	if sp != "" and guest(sp) == null:
		var h := game.daynight.hours
		if h >= 17.0 or h < 9.0:
			arrive(sp)


func send_home(s: HomeSim, text := "") -> void:
	if s.leaving:
		return
	s.leaving = true
	s.busy_with = null
	s.clear()
	if text != "":
		s.say(text)
	s.add({"ad": "Git", "id": "git", "adimlar": [{"yer": "nokta", "nokta": HomeGrid.center(GATE), "poz": "stand", "dk": 0.0, "bit": func() -> void:
		s.leave_seat()
		folk.erase(s)
		s.queue_free()}]})


## Misafir ve eşin kendi hâli: oturur, izler, okur, gezinir; eş gece uyur, gündüz işe gider.
func _brain(s: HomeSim) -> void:
	if not is_instance_valid(s) or s.leaving or s.busy_with != null:
		return
	var h := game.daynight.hours
	var home_folk := s.who == life.spouse()
	if s.queue.size() > 0 and not (home_folk and s.pose == "yat" and h >= 7.0 and h < 12.0):
		return
	if home_folk:
		if h >= 9.0 and h < 10.0:  # sabah işe gider; gündüz evlenen o gün evde kalır
			send_home(s, "İşe gidiyorum, akşam görüşürüz!")
			return
		if h >= 23.0 or h < 7.0:
			var beds := grid.items.filter(func(b: HomeGrid.Item) -> bool: return b.id.begins_with("yatak"))
			beds.sort_custom(func(a: HomeGrid.Item, b: HomeGrid.Item) -> bool: return float(a.data().kalite) > float(b.data().kalite))
			for it: HomeGrid.Item in beds:
				if free_place(it, s) >= 0 and not grid.around(it).is_empty():
					s.add({"ad": "Uyu", "id": "uyu", "adimlar": [{"yer": "ust", "esya": it, "yuva": free_place(it, s) if free_place(it, s) == 0 and not it.users.has(0) else (it.data().yer as Array).size() - 1, "poz": "yat", "dk": 420.0}]})
					return
		if s.pose == "yat":
			s.clear()
	elif life.clock > float(_left_at.get(s.who, 0.0)) or h >= 23.5 or h < 7.0:
		send_home(s, _line("gidis"))
		return
	if s.idle < 4.0:
		return
	s.idle = 0.0
	var pool: Array = []
	for it in grid.items:
		for act: String in it.data().isler:
			if act in ["otur", "tv", "dinle", "dans", "bak", "yemle", "kitap"] and not (it.data().has("elektrik") and not life.power_on()):
				if String(LifeData.ACTS[act].yer) != "ust" or free_place(it, s) >= 0:
					pool.append([act, it])
	if pool.is_empty() or _rng.randf() < 0.2:
		var r: Rect2i = LifeData.ROOMS[1].r
		var c := Vector2i(_rng.randi_range(r.position.x, r.end.x - 1), _rng.randi_range(r.position.y, r.end.y - 1))
		s.add({"ad": "Gez", "id": "gez", "adimlar": [{"yer": "nokta", "nokta": HomeGrid.center(c), "poz": "stand", "dk": 8.0}]})
		return
	var p: Array = pool[_rng.randi() % pool.size()]
	s.add(_task(p[0], p[1], s))


const SOCIAL_POSE := {"sohbet": "yes", "saka": "play", "iltifat": "give", "dertles": "yes", "cay": "give", "muzik": "play", "hediye": "give",
	"flort": "give", "saril": "hug", "op": "kiss", "teklif": "give", "evlen": "give", "ugurla": "yes"}

func social(act: String, s: HomeSim, auto := false) -> bool:
	if not is_instance_valid(s) or s.leaving or life.social_block(act, s.who) != "":
		return false
	var a: Dictionary = LifeData.SOCIAL[act]
	var id := s.who
	return _enqueue({"ad": "%s: %s" % [s.title(), a.ad], "id": "sosyal", "hedef": s, "oto": auto, "adimlar": [
		{"yer": "kisi", "kisi": s, "poz": SOCIAL_POSE[act], "dk": float(a.dk), "kalk": act in ["saril", "op"],
			"bas": func() -> bool:
				if a.has("para") and not life.pay(int(a.para)):
					return false
				if s.pose == "stand":
					s.set_pose(SOCIAL_POSE[act] if act in ["saril", "op"] else "yes")
				return true,
			"bit": func() -> void:
				if not is_instance_valid(s):
					return
				var ok := life.social_result(act, id)
				s.say(_line(act if ok else "kotu"), 2.8, Color.WHITE if ok else Color(1.0, 0.75, 0.65))
				if s.pose in ["yes", "hug", "kiss"]:
					s.set_pose("stand")
				if act == "ugurla":
					send_home(s)}]})


# ---------------------------------------------------------------- kazalar, kendi hâline bırakma

func _accidents() -> void:
	var id: String = me.current().get("id", "")
	if life.working:
		return
	if float(life.needs.tuvalet) <= 0.0 and not (id == "tuvalet" and me.pose == "sit"):
		life.needs.tuvalet = 80.0
		life.needs.hijyen = minf(float(life.needs.hijyen), 12.0)
		life.add_buff("Rezil oldum", -10.0, 4.0)
		me.say("Eyvah, yetişemedim!", 3.0, Color(1.0, 0.8, 0.5))
	if float(life.needs.enerji) <= 0.0 and not life.asleep and id != "bayil":
		me.clear()
		me.stand_up()
		me.say("Çok... yorgunum...", 2.4)
		me.add({"ad": "Yerde sızdın", "id": "bayil", "adimlar": [{"yer": "burada", "poz": "yat", "dk": 120.0, "ver": {"enerji": 26.0, "hijyen": -10.0}, "bit": me.stand_up}]})


func _autonomy() -> void:
	if life.job != "" and _job_told != life.today() and life.work_block() == "":
		_job_told = life.today()
		ui.toast("Mesai zamanı: %s. \"İşe git\" düğmesine bas." % life.job_title())
	if not life.autonomy or life.working or me.queue.size() > 0 or me.idle < 14.0:
		return
	me.idle = 0.0
	var order := LifeData.NEEDS.duplicate()
	order.sort_custom(func(a: String, b: String) -> bool: return float(life.needs[a]) < float(life.needs[b]))
	var h := game.daynight.hours
	if (h >= 23.0 or h < 6.0) and float(life.needs.enerji) < 75.0:
		order.erase("enerji")
		order.push_front("enerji")
	for n: String in order:
		if float(life.needs[n]) > 60.0 and not (n == "enerji" and (h >= 23.0 or h < 6.0)):
			continue
		if n == "sosyal":
			var g := _awake_folk()
			if g.size() > 0 and social("sohbet", g[0], true):
				return
			continue
		for act: String in LifeData.AUTO[n]:
			for it in grid.items:
				if (it.data().isler as Array).has(act) and act_block(act, it) == "" and not grid.around(it).is_empty():
					do(act, it, null, true)
					return


# ---------------------------------------------------------------- eşya alma ve taşıma

func set_mode(m: String) -> void:
	if mode == m:
		return
	cancel_ghost()
	mode = m
	_lines.visible = m == "al"


## Katalogdan yeni eşya: imlecin ucuna gelir, para yerleştirince ödenir.
func buy(id: String) -> void:
	cancel_ghost()
	set_mode("al")
	if game.economy.money < int(LifeData.ITEMS[id].fiyat):
		ui.toast("Yeterli paran yok: %s gerekli." % Economy.fmt(int(LifeData.ITEMS[id].fiyat)))
		return
	ghost = HomeGrid.make_item([id, 4, 4, 0])
	ghost_new = true
	_dress(ghost)


## Evdeki eşyayı yerinden kaldırır.
func lift(it: HomeGrid.Item) -> bool:
	for u: Variant in it.users.values():
		if is_instance_valid(u):
			ui.toast("%s şu an kullanılıyor." % it.data().ad)
			return false
	ghost = it
	ghost_new = false
	ghost_from = it.to_array()
	grid.items.erase(it)
	grid.rebuild()
	Sfx.play("switch", Vector3.INF, -10.0, 0.8)
	return true


func rotate_ghost() -> void:
	if ghost:
		ghost.r = (ghost.r + 1) % 4


func _move_ghost(at := Vector2.INF) -> void:
	var g := ground(get_viewport().get_mouse_position() if at == Vector2.INF else at)
	if g != Vector3.INF:
		var s := ghost.size()
		ghost.x = roundi(g.x / HomeGrid.C - s.x * 0.5)
		ghost.z = roundi(g.z / HomeGrid.C - s.y * 0.5)
	_show_ghost()


func _show_ghost() -> void:
	ghost_error = grid.place_error(ghost)
	ghost.node.transform = ghost.xf()
	var s := ghost.size()
	_pad.visible = true
	_pad.position = ghost.xf().origin + Vector3(0, 0.03, 0)
	_pad.scale = Vector3(s.x * HomeGrid.C, 0.03, s.y * HomeGrid.C)
	(_pad.material_override as StandardMaterial3D).albedo_color = Color(0.3, 1.0, 0.4, 0.45) if ghost_error == "" else Color(1.0, 0.25, 0.2, 0.5)


func drop_ghost() -> bool:
	if ghost == null:
		return false
	ghost_error = grid.place_error(ghost)
	if ghost_error != "":
		ui.toast(ghost_error)
		return false
	if ghost_new and not life.pay(int(ghost.data().fiyat)):
		return false
	ghost.node.transform = ghost.xf()
	grid.items.append(ghost)
	grid.rebuild()
	var was_new := ghost_new
	ghost = null
	_pad.visible = false
	_store()
	Sfx.play("checkpoint" if was_new else "switch", Vector3.INF, -9.0, 0.9)
	if was_new:
		life.event("esya")
	return true


func cancel_ghost() -> void:
	if ghost == null:
		return
	_pad.visible = false
	if ghost_new:
		ghost.node.queue_free()
	else:
		ghost.x = int(ghost_from[1])
		ghost.z = int(ghost_from[2])
		ghost.r = int(ghost_from[3])
		ghost.node.transform = ghost.xf()
		grid.items.append(ghost)
		grid.rebuild()
	ghost = null


## Kaldırılan eşyayı satar.
func sell_ghost() -> void:
	if ghost == null or ghost_new:
		return
	var n := roundi(float(ghost.data().fiyat) * Life.SELL)
	ui.toast("%s satıldı: +%s" % [ghost.data().ad, Economy.fmt(n)])
	ghost.node.queue_free()
	ghost = null
	_pad.visible = false
	game.economy.add(n)
	_store()


func _store() -> void:
	life.items.clear()
	for it in grid.items:
		life.items.append(it.to_array())
	life.changed.emit()


## Oda, boya ya da zemin değişti.
func renovate() -> void:
	rebuild()
	_place_cam()


func blips() -> Array:
	return [[marker.global_position, COLOR, 7.0, life.started]]
