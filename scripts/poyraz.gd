class_name Poyraz
extends Node3D
## Poyraz kıtası ve adaların canlı tarafı: feribot, dönme dolap, kaplıca, silah ustası, keşifler ve kadim
## eserler, mağaralar, hortum, Karçam'ın karı. Sabit yapılar Lands ve Isles'tadır; buradaki alt sistemler oyuncuyla konuşur.

const FLAKES := 1500

var game: Game
var city: City
var ferry: Ferry
var wheel: FerrisWheel
var spa: Spa
var smith: Gunsmith
var explore: Explore
var ski: Ski
var caves: Caves
var storm: Storm
var prompt := ""
var held: OnFoot                 # oturtulan (dolap, kaplıca) oyuncu
var snow: GPUParticles3D
var _flake_mat: StandardMaterial3D
var _layers := Vector2i.ZERO
var _burn_cd := 0.0


func _ready() -> void:
	ferry = Ferry.new()
	wheel = FerrisWheel.new()
	spa = Spa.new()
	smith = Gunsmith.new()
	explore = Explore.new()
	ski = Ski.new()
	caves = Caves.new()
	storm = Storm.new()
	for s: Node in [ferry, wheel, spa, smith, explore, ski, caves, storm]:
		s.set("game", game)
		s.set("poyraz", self)
		add_child(s)
	_make_snow()


## Oyuncu bir yere oturtulmuşken ya da feribottayken başka bir şeye binemez.
func busy() -> bool:
	return is_instance_valid(held) or ferry.moving


## Yürüyen oyuncu, p'ye en çok r uzaklıktaysa (yoksa null).
func on_foot_near(p: Vector3, r: float) -> OnFoot:
	var w := game.walker
	if game.game_state != "play" or busy() or not is_instance_valid(w) or w.is_down or w.is_destroyed or w.in_car_anim():
		return null
	if absf(w.global_position.y - p.y) > 3.0 or Vector2(w.global_position.x - p.x, w.global_position.z - p.z).length() > r:
		return null
	return w


func pressed() -> bool:
	return game.game_state == "play" and Input.is_action_just_pressed("talk")


## Ücreti öder; para yetmezse söyler ve false döner.
func pay(cost: int) -> bool:
	if game.economy.money < cost:
		game.hud.show_message("Yeterli paran yok: %s gerekli." % Economy.fmt(cost))
		return false
	game.economy.add(-cost)
	return true


func hold(w: OnFoot) -> void:
	held = w
	_layers = Vector2i(w.collision_layer, w.collision_mask)
	w.controls_enabled = false
	w.aiming = false
	w.velocity = Vector3.ZERO
	w.collision_layer = 0
	w.collision_mask = 0
	w.set_physics_process(false)
	w.seat_k = 1.0


func seat(p: Vector3, facing: Vector3, delta: float) -> void:
	held.global_position = p
	held.face_dir(facing, delta, 20.0)
	held.animate(delta, 0.0)


func release(p: Vector3) -> void:
	if is_instance_valid(held):
		held.collision_layer = _layers.x
		held.collision_mask = _layers.y
		held.set_physics_process(true)
		held.seat_k = 0.0
		held.controls_enabled = game.game_state == "play"
		held.velocity = Vector3.ZERO
		held.global_position = p
		held.reset_physics_interpolation()
	held = null


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var on := cam != null and game.game_state != "home" and Caves.deep < 0.1 and cam.global_position.x > Lands.SNOW_X + 20.0
	snow.emitting = on
	snow.visible = Caves.deep < 0.4
	if not on:
		return
	snow.global_position = cam.global_position + Vector3.UP * 9.0
	var l := lerpf(1.0, 0.45, DayNightCycle.night)
	_flake_mat.albedo_color = Color(l, l, l, 0.85)


## Kraterdeki lav: üstüne basanı yakar ve geri savurur.
func _lava(delta: float) -> void:
	var w := game.walker
	if game.game_state != "play" or not is_instance_valid(w) or w.is_destroyed:
		return
	var l := Isles.lava()
	var d := w.global_position - l
	if Vector2(d.x, d.z).length() < float(Isles.LIST[0][1]) * (Isles.CRATER - 0.02) and d.y < 0.5 and d.y > -3.0:
		_burn_cd -= delta
		if _burn_cd <= 0.0:
			_burn_cd = 0.5
			w.take_hit(10.0, l)
			game.hud.show_message("Lav! Hemen çık!")


func _physics_process(delta: float) -> void:
	_lava(delta)
	var out: Array = [ferry.prompt, wheel.prompt, spa.prompt, smith.prompt, ski.prompt, caves.prompt, storm.prompt].filter(func(s: String) -> bool: return s != "")
	prompt = "   ·   ".join(out)


func _make_snow() -> void:
	snow = GPUParticles3D.new()
	snow.amount = FLAKES
	snow.lifetime = 7.0
	snow.preprocess = 7.0
	snow.local_coords = false
	snow.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 60, 80))
	snow.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(28.0, 7.0, 28.0)
	pm.direction = Vector3(0.3, -1.0, 0.1)
	pm.spread = 14.0
	pm.initial_velocity_min = 1.3
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3(0.12, -0.1, 0.05)
	snow.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	_flake_mat = StandardMaterial3D.new()
	_flake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flake_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = _flake_mat
	snow.draw_pass_1 = q
	snow.emitting = false
	add_child(snow)


func blips() -> Array:
	return ferry.blips() + [[wheel.marker.global_position, FerrisWheel.COLOR, 6.0, false], [spa.marker.global_position, Spa.COLOR, 6.0, false],
		[smith.marker.global_position, Gunsmith.COLOR, 6.0, false]] + explore.blips() + ski.blips() + caves.blips() + storm.blips()


func reset() -> void:
	ferry.reset()
	wheel.reset()
	spa.reset()
	if is_instance_valid(held):
		release(held.global_position)
	held = null
	smith.reset()
	explore.reset()
	ski.reset()
	caves.reset()
	storm.reset()


func get_state() -> Dictionary:
	return {"silah": smith.levels.duplicate(), "dinc": spa.fresh, "yer": explore.found.duplicate(), "eser": explore.relics.duplicate(), "kayak": ski.get_state(), "magara": caves.get_state(), "firtina": storm.get_state()}


func set_state(d: Dictionary) -> void:
	var lv: Array = d.get("silah", [])
	for i in mini(lv.size(), smith.levels.size()):
		smith.levels[i] = clampi(int(lv[i]), 0, Gunsmith.MAX)
	spa.fresh = maxf(float(d.get("dinc", 0.0)), 0.0)
	explore.set_state(d.get("yer", []), d.get("eser", []))
	ski.set_state(d.get("kayak", {}))
	caves.set_state(d.get("magara", {}))
	storm.set_state(d.get("firtina", {}))
