class_name PoliceHeli
extends Node3D
## Polis helikopteri: 4 yıldızdan itibaren gelir, seni havadan izler.
##  - Sen de uçuyorsan 3 yıldızda gelir ve senin yüksekliğine çıkar.
##  - Gördüğü sürece aranma bitmez. Binalar görüşünü keser; hızlı gidip köşe dönünce izini kaybeder,
##    seni son gördüğü yerin çevresinde arar.
##  - Gece yalnızca ışıldağının aydınlattığı yeri (ve çok yakınını) görür; ışıldağın yetişme hızı sınırlıdır.
##  - 5 yıldızda içindeki nişancı ateş eder.
##  - Sağanakta ve siste uçamaz, yakıtı bitince de bir süreliğine gider.
##  - Vurularak düşürülebilir: duman çıkarır, dönerek düşer ve patlar. Yenisi bir süre gelmez.

enum {YOK, TAKIP, ARAMA, AYRILIS, DUSUS, ENKAZ}

const MODEL := "res://assets/models/hava/polis_helikopteri.glb"
const LAYER := 8                # yalnızca oyuncunun mermileri görür (Combat.MASK)
const COLOR := Color(0.55, 0.85, 1.0)
const MIN_STARS := 4
const AIR_STARS := 3            # oyuncu uçuyorsa daha erken gelir: yerdeki polis yetişemez
const FIRST_DELAY := 8.0
const FUEL := 100.0             # bu kadar saniye kalır
const REFUEL := 50.0            # sonra bu kadar saniye yoktur
const RESPAWN := 120.0          # düşürülünce yenisi bu kadar sonra gelebilir
const SPAWN_DIST := 300.0
const SPEED := 40.0
const ACCEL := 14.0
const CLIMB := 16.0
const SINK := 6.0
const CRUISE := 42.0            # yerden yüksekliği
const ROOF_GAP := 14.0          # çatıların en az bu kadar üstünden uçar
const ORBIT := 40.0             # hedefin çevresinde bu uzaklıkta döner
const SIGHT := 135.0
const BEAM_R := 9.0             # ışık lekesinin yarıçapı
const BEAM_SPEED := 34.0        # ışıldak yerde en çok bu hızla kayar (m/sn)
const MEMORY := 1.5             # gözden kaybolunca bu kadar saniye daha tahminle izler
const ARMOR := 0.4

var game: Game
var enabled := true
var state := YOK
var health := 100.0
var sees := false               # şu an seni görüyor mu
var fuel := FUEL
var vel := Vector3.ZERO
var known := Vector3.ZERO       # seni son bildiği yer
var light_pos := Vector3.ZERO   # ışıldağın yerde baktığı nokta
var cooldown := FIRST_DELAY

var _known_vel := Vector3.ZERO
var _lost := 0.0
var _body: StaticBody3D
var _model: Node3D
var _rotor: Node3D
var _tail: Node3D
var _lamp: Node3D
var _spot: SpotLight3D
var _beam: MeshInstance3D
var _disc: MeshInstance3D
var _beam_mat: ShaderMaterial
var _disc_mat: ShaderMaterial
var _nav: StandardMaterial3D
var _glass: StandardMaterial3D
var _lens: StandardMaterial3D
var _snd: AudioStreamPlayer3D
var _yaw := 0.0
var _angle := 0.0
var _radius := ORBIT
var _roof := 0.0
var _scan := 0.0
var _los := 0.0
var _search_a := 0.0
var _search_t := 0.0
var _shot_cd := 3.0
var _smoke := 0.0
var _wreck := 0.0
var _spin := 0.0
var _was_chased := false
var _told := false


func flying() -> bool:
	return state == TAKIP or state == ARAMA


func present() -> bool:
	return state != YOK


func pos() -> Vector3:
	return _body.global_position if is_instance_valid(_body) else Vector3.ZERO


## Gece mi? Gece ışıldak yanar ve görüş ışık lekesiyle sınırlıdır.
func dark() -> bool:
	return game.daynight.night > 0.45


func sight_range() -> float:
	return SIGHT * (1.0 - 0.5 * Weather.fog - 0.2 * Weather.rain)


static func bad_weather() -> bool:
	return Weather.fog > 0.6 or Weather.rain > 0.8


func _physics_process(delta: float) -> void:
	var me := game.current_target()
	if not enabled or game.game_state == "menu" or game.game_state == "loading" or not is_instance_valid(me):
		return
	var stars := game.wanted.stars
	_count_escape(stars)
	match state:
		YOK:
			_wait(delta, stars, me)
		TAKIP, ARAMA:
			_look(delta, me)
			_hunt(delta, stars, me)
		AYRILIS:
			_leave(delta, me)
		DUSUS:
			_fall(delta)
		ENKAZ:
			_wreck -= delta
			if _wreck <= 0.0 or pos().distance_to(me.global_position) > 220.0:
				_free()
	game.wanted.air_seen = flying() and sees
	if is_instance_valid(_body) and state != ENKAZ:
		_animate(delta)


func _count_escape(stars: int) -> void:
	if flying() and stars > 0:
		_was_chased = true
	elif stars == 0 and _was_chased:
		_was_chased = false
		if game.game_state == "play" and flying():
			game.stats["heli_atlatma"] = int(game.stats.get("heli_atlatma", 0)) + 1
			print("[heli] atlatildi")


func _wait(delta: float, stars: int, me: Node3D) -> void:
	var need := AIR_STARS if game.air.flying() else MIN_STARS
	cooldown = maxf(cooldown - delta, FIRST_DELAY if stars < need else 0.0)
	if stars < need or cooldown > 0.0 or game.game_state != "play" or bad_weather():
		return
	var back := -TargetUtil.velocity(me)
	back.y = 0.0
	if back.length() < 4.0:
		back = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	spawn(me.global_position + back.normalized() * SPAWN_DIST + Vector3.UP * 110.0)


## Helikopteri verilen yerde oluşturur ve peşine takar.
func spawn(at: Vector3) -> void:
	_free()
	var me := game.current_target()
	_build()
	_body.global_position = at
	_body.reset_physics_interpolation()
	state = TAKIP
	health = 100.0
	fuel = FUEL
	sees = false
	vel = Vector3.ZERO
	known = me.global_position
	_known_vel = Vector3.ZERO
	_lost = 0.0
	_los = 0.0
	_scan = 0.0
	_roof = 0.0
	_shot_cd = 4.0
	light_pos = known + (at - known) * Vector3(0.2, 0.0, 0.2)
	var to := known - at
	_yaw = atan2(-to.x, -to.z)
	_angle = atan2(-to.z, -to.x)
	if not _told:
		_told = true
		game.hud.show_message("Polis helikopteri geliyor! Binaların arasında izini kaybettir ya da onu düşür.")
	else:
		game.hud.show_message("Polis helikopteri yeniden havada!")
	print("[heli] geldi")


func _look(delta: float, me: Node3D) -> void:
	_los -= delta
	if _los <= 0.0:
		_los = 0.12
		sees = can_see(me)
	if sees:
		known = me.global_position
		_known_vel = TargetUtil.velocity(me)
		_lost = 0.0
		if state == ARAMA:
			state = TAKIP
		return
	_lost += delta
	if game.wanted.ground_seen:  # yerdeki polis telsizle yerini bildirir
		known = me.global_position
		_known_vel = TargetUtil.velocity(me)
		_lost = minf(_lost, MEMORY)
	elif _lost < MEMORY:
		known += _known_vel * delta
	elif state == TAKIP and pos().distance_to(known) < 120.0:
		state = ARAMA
		_search_t = 0.0
		_search_a = atan2(light_pos.z - known.z, light_pos.x - known.x)


func can_see(me: Node3D) -> bool:
	if TargetUtil.is_dead(me) or game.game_state != "play" or OnFoot.under(me):
		return false
	var eye := pos() + Vector3.DOWN * 1.6
	var p := me.global_position + Vector3.UP
	var d := eye.distance_to(p)
	if d > sight_range():
		return false
	if dark():
		var off := Vector2(p.x - light_pos.x, p.z - light_pos.z).length()
		if off > BEAM_R + 1.0 and d > 30.0:
			return false
	var q := PhysicsRayQueryParameters3D.create(eye, p, 1, [me.get_rid()] if me is CollisionObject3D else [])
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _hunt(delta: float, stars: int, me: Node3D) -> void:
	fuel -= delta
	if stars == 0:
		_go("")
		return
	if bad_weather():
		_go("Hava bozdu, polis helikopteri geri dönüyor.")
		return
	if fuel <= 0.0:
		_go("Polis helikopteri yakıt ikmaline gidiyor.")
		return
	if game.game_state != "play":
		_steer(delta, known, Vector3.ZERO)
		return

	# görüşü bina kesiyorsa tepesine sokulur
	_radius = lerpf(_radius, ORBIT if _lost < 0.6 or state == ARAMA else 14.0, 1.0 - exp(-delta * 1.5))
	# durgun hedefin çevresinde döner, hareket edenin arkasından gider
	var kv := _known_vel if _lost < MEMORY else Vector3.ZERO
	kv.y = 0.0
	if kv.length() > 9.0:
		_angle = lerp_angle(_angle, atan2(-kv.z, -kv.x), 1.0 - exp(-delta * 1.2))
	else:
		_angle += delta * (0.16 if state == TAKIP else 0.3)
	_steer(delta, known + Vector3(cos(_angle), 0.0, sin(_angle)) * _radius, kv)

	# ışıldak: gördüğünü izler, göremeyince son bildiği yerin çevresinde genişleyen daireler çizer
	var aim := known + kv * 0.25
	if state == ARAMA:
		_search_t += delta
		_search_a += delta * 1.1
		aim = known + Vector3(cos(_search_a), 0.0, sin(_search_a)) * (10.0 + 30.0 * (0.5 - 0.5 * cos(_search_t * 0.35)))
	aim.y = known.y if game.air.flying() else 0.0
	light_pos = Vector3(light_pos.x, aim.y, light_pos.z).move_toward(aim, BEAM_SPEED * delta)

	if stars >= 5 and sees:
		_shot_cd -= delta
		if _shot_cd <= 0.0:
			_shot_cd = randf_range(1.5, 2.4)
			var chance := clampf(0.45 - TargetUtil.velocity(me).length() * 0.012, 0.1, 0.45)
			Combat.npc_shot(self, pos() + _model.global_transform.basis * Vector3(1.4 * signf(_side(me)), -0.1, 0.2), me, chance, 7.0, [_body.get_rid()], 170.0)


func _side(me: Node3D) -> float:
	return (me.global_position - pos()).dot(_model.global_transform.basis.x)


## dest'in üstüne uçar. Önündeki ve altındaki çatılardan yüksekte kalır; tırmanamadığı binanın önünde yavaşlar.
func _steer(delta: float, dest: Vector3, lead: Vector3) -> void:
	var p := pos()
	var to := dest - p
	to.y = 0.0
	var want := (to * 0.55 + lead).limit_length(SPEED)
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.1
		var f := Vector3(vel.x, 0.0, vel.z)
		if f.length() < 4.0:
			f = want.limit_length(4.0)
		_roof = _height_at(p)
		for d: Vector3 in [f, want]:  # gittiği ve döneceği yön; dar kuleler noktaların arasında kalmasın diye sık
			for k: float in [0.2, 0.4, 0.65, 0.9, 1.3, 1.7]:
				_roof = maxf(_roof, _height_at(p + d * k))
	var need := maxf(CRUISE, _roof + ROOF_GAP)
	if flying() and game.air.flying():
		need = maxf(need, minf(known.y + 10.0, HeliRig.CEILING))
	if p.y < need - 4.0:  # çatıyı aşamadan önce ileri gitme
		want *= clampf(1.0 - (need - 4.0 - p.y) / 18.0, 0.0, 1.0)
	var h := Vector3(vel.x, 0.0, vel.z).move_toward(want, ACCEL * delta)
	var vy := move_toward(vel.y, clampf((need + 2.0 - p.y) * 0.8, -SINK, CLIMB), 12.0 * delta)
	vel = Vector3(h.x, vy, h.z)
	_body.global_position = p + vel * delta


func _height_at(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 260.0, p.z), Vector3(p.x, 0.0, p.z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return 0.0 if hit.is_empty() else (hit["position"] as Vector3).y


func _go(msg: String) -> void:
	state = AYRILIS
	sees = false
	cooldown = REFUEL
	if msg != "":
		game.hud.show_message(msg)
	print("[heli] ayriliyor")


func _leave(delta: float, me: Node3D) -> void:
	var away := pos() - me.global_position
	away.y = 0.0
	if away.length() < 1.0:
		away = Vector3.RIGHT
	_steer(delta, pos() + away.normalized() * 120.0, Vector3.ZERO)
	vel.y = maxf(vel.y, 5.0)
	if away.length() > 330.0:
		_free()


## Oyuncunun mermisi isabet etti (Combat). Düşürdüyse true döner.
func take_hit(dmg: float) -> bool:
	if state == YOK or state == DUSUS or state == ENKAZ:
		return false
	health -= dmg * ARMOR
	if health > 0.0:
		return false
	health = 0.0
	state = DUSUS
	sees = false
	cooldown = RESPAWN
	_was_chased = false
	_spin = 0.0
	vel = vel * 0.6 + Vector3.UP * 2.0
	game.stats["heli_dusurme"] = int(game.stats.get("heli_dusurme", 0)) + 1
	game.hud.show_message("Polis helikopterini düşürdün!")
	Combat.fireball(game, pos() + Vector3.UP * 1.2)
	Sfx.play("explosion", pos(), 0.0, 1.25, 25.0)
	print("[heli] vuruldu")
	return true


func _fall(delta: float) -> void:
	_spin = minf(_spin + delta * 3.0, 5.0)
	vel.y -= 8.0 * delta
	vel.x *= exp(-delta * 0.4)
	vel.z *= exp(-delta * 0.4)
	var p := pos()
	var n := p + vel * delta
	var q := PhysicsRayQueryParameters3D.create(p, n + vel.normalized() * 1.6, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() and n.y > 1.4:
		_body.global_position = n
		return
	_crash(p if hit.is_empty() else hit["position"])


func _crash(at: Vector3) -> void:
	state = ENKAZ
	_wreck = 30.0
	_body.global_position = at + Vector3.UP * 0.9
	_body.reset_physics_interpolation()
	_model.rotation = Vector3(0.12, _yaw, 0.35)
	_rotor.rotation.x = 0.25
	_rotor.get_node("bulanik").visible = false
	_body.collision_layer = 1  # enkaz yolda durur; patlamadan sonra çarpılabilir
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = HumanModel.mat(Color(0.06, 0.06, 0.06))
	_spot.visible = false
	_beam.visible = false
	_disc.visible = false
	_snd.stop()
	for k in 2:
		Combat.fireball(game, at + Vector3(k * 1.6 - 0.8, 1.0, 0.0))
	Sfx.play("explosion", at, 8.0, 0.8, 30.0)
	for v in get_tree().get_nodes_in_group("vehicles"):
		var car := v as Vehicle
		if car and not car.remote:
			var d := car.global_position.distance_to(at)
			if d < 10.0:
				car.take_damage(70.0 * (1.0 - d / 10.0))
	var w := game.walker
	if is_instance_valid(w) and w.global_position.distance_to(at) < 9.0:
		w.take_hit(90.0 * (1.0 - w.global_position.distance_to(at) / 9.0), at)
	game.peds.panic(at, 60.0)
	game.street.scare(at, 60.0)
	game.camera.add_shake(clampf(1.2 - at.distance_to(game.current_target().global_position) / 90.0, 0.0, 1.0))
	print("[heli] dustu")


# ---------------------------------------------------------------- görünüş

func _build() -> void:
	_body = StaticBody3D.new()
	_body.collision_layer = LAYER
	_body.collision_mask = 0
	_body.set_meta("heli", self)
	add_child(_body)
	_model = Node3D.new()
	_body.add_child(_model)
	var m: Node3D = (load(MODEL) as PackedScene).instantiate()
	_model.add_child(m)
	_rotor = m.find_child("pervane", true, false)
	_tail = m.find_child("kuyruk_pervane", true, false)
	_lamp = m.find_child("isildak", true, false)
	if _nav == null:
		_make_materials()
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(k)
			var n := sm.resource_name if sm else ""
			if n.begins_with("cam"):
				mi.set_surface_override_material(k, _glass)
			elif n.begins_with("isik"):
				mi.set_surface_override_material(k, _lens if mi.name.begins_with("isildak") else _nav)
	for s: float in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "POLİS"
		l.font_size = 96
		l.pixel_size = 0.006
		l.outline_size = 0
		l.modulate = Color(0.1, 0.2, 0.45)
		l.double_sided = false
		l.position = Vector3(s * 0.31, 0.62, 3.1)
		l.rotation = Vector3(0.0, s * PI * 0.5 - s * 0.07, 0.0)
		l.scale = Vector3.ONE * 0.62
		_model.add_child(l)
	# dönen pervanenin bulanık diski
	var blur := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 4.7
	bm.bottom_radius = 4.7
	bm.height = 0.02
	bm.radial_segments = 28
	var blm := StandardMaterial3D.new()
	blm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blm.albedo_color = Color(0.1, 0.1, 0.12, 0.16)
	bm.material = blm
	blur.mesh = bm
	blur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blur.name = "bulanik"
	_rotor.add_child(blur)
	for d: Array in [[Vector3(2.6, 3.0, 5.4), Vector3(0, 0.1, -0.1)], [Vector3(0.9, 1.0, 4.2), Vector3(0, 0.75, 4.5)], [Vector3(6.0, 0.4, 6.0), Vector3(0, 1.95, 0.2)]]:
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = d[0]
		cs.shape = bx
		cs.position = d[1]
		_body.add_child(cs)

	_spot = SpotLight3D.new()
	_spot.light_color = Color(0.86, 0.93, 1.0)
	_spot.spot_range = 170.0
	_spot.spot_attenuation = 0.3
	_spot.shadow_enabled = not WebPort.compat()
	_spot.top_level = true
	_body.add_child(_spot)
	var sh: Shader = load("res://shaders/isildak.gdshader")
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = sh
	var cone := CylinderMesh.new()  # tepesi ışıldakta, tabanı yerde (birim boy)
	cone.top_radius = 0.03
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.cap_top = false
	cone.cap_bottom = false
	cone.radial_segments = 24
	cone.rings = 1
	cone.material = _beam_mat
	_beam = _flat_mesh(cone)
	_disc_mat = _beam_mat.duplicate()
	_disc_mat.set_shader_parameter("leke", true)
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	pm.material = _disc_mat
	_disc = _flat_mesh(pm)

	_snd = AudioStreamPlayer3D.new()
	_snd.bus = "SFX"
	_snd.stream = Sfx.inst.lib["heli"][0]
	_snd.unit_size = 70.0
	_snd.max_distance = 500.0
	_snd.attenuation_filter_cutoff_hz = 6000.0
	_snd.volume_db = 2.0
	_snd.max_db = 6.0
	_body.add_child(_snd)
	_snd.play()


## Camlar, uçuş ışıkları ve ışıldak camı (her helikopter aynılarını kullanır).
func _make_materials() -> void:
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = Color(0.07, 0.1, 0.14)
	_glass.roughness = 0.12
	_glass.metallic = 0.4
	_nav = StandardMaterial3D.new()
	_nav.albedo_color = Color(0.2, 0.02, 0.02)
	_nav.emission_enabled = true
	_nav.emission = Color(1.0, 0.1, 0.08)
	_lens = StandardMaterial3D.new()
	_lens.albedo_color = Color(0.9, 0.95, 1.0)
	_lens.emission_enabled = true
	_lens.emission = Color(0.85, 0.93, 1.0)
	_lens.emission_energy_multiplier = 2.5


func _flat_mesh(mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(mi)
	return mi


func _animate(delta: float) -> void:
	_rotor.rotate_y(24.0 * delta)
	_tail.rotate_x(31.0 * delta)
	if state == DUSUS:
		_yaw += _spin * delta
		_model.rotation = Vector3(0.25, _yaw, 0.2)
	else:
		var look := Vector3(vel.x, 0.0, vel.z)
		if look.length() < 8.0:
			look = known - pos()
		_yaw = lerp_angle(_yaw, atan2(-look.x, -look.z), 1.0 - exp(-delta * 1.8))
		var lv := Vector3(vel.x, 0.0, vel.z).rotated(Vector3.UP, -_yaw)
		var tilt := Vector3(clampf(lv.z * 0.009, -0.35, 0.35), _yaw, clampf(-lv.x * 0.009, -0.3, 0.3))
		var k := 1.0 - exp(-delta * 3.0)
		_model.rotation = Vector3(lerpf(_model.rotation.x, tilt.x, k), _yaw, lerpf(_model.rotation.z, tilt.z, k))
	_nav.emission_energy_multiplier = 5.0 if fmod(Time.get_ticks_msec() * 0.001, 0.9) < 0.14 else 0.2
	if health < 55.0:
		_smoke -= delta
		if _smoke <= 0.0:
			_smoke = 0.09 if state == DUSUS else lerpf(0.12, 0.3, health / 55.0)
			Combat.puff(game, pos() + Vector3.UP * 1.3 + _model.global_transform.basis.z * 1.6, Color(0.12, 0.11, 0.11, 0.55), 0.55, 1.3, false)
	_update_light()


func _update_light() -> void:
	var on := flying() and dark()
	_spot.visible = on
	_beam.visible = on
	_disc.visible = on
	if not on:
		return
	var src := _lamp.global_position
	var to := light_pos - src
	var q := PhysicsRayQueryParameters3D.create(src, src + to * 1.1, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var end: Vector3 = light_pos if hit.is_empty() else hit["position"]
	var up: Vector3 = Vector3.UP if hit.is_empty() else hit["normal"]
	var d := maxf(src.distance_to(end), 1.0)
	var r := BEAM_R * d / maxf(to.length(), 1.0)
	var dir := (end - src) / d
	var side := Vector3.RIGHT if absf(dir.y) > 0.98 else Vector3.UP
	var b := Basis.looking_at(dir, side)
	_lamp.global_basis = b
	_spot.global_transform = Transform3D(b, src)
	_spot.spot_angle = clampf(rad_to_deg(atan(BEAM_R / maxf(to.length(), 1.0))), 2.0, 30.0)
	_spot.light_energy = 4.5 if WebPort.compat() else 14.0
	# koninin ekseni yereldeki Y: tepesi (+Y) ışıldakta
	var y := -dir
	var x := y.cross(b.x).normalized()
	_beam.global_transform = Transform3D(Basis(x * r, y * d, x.cross(y) * r), src + dir * d * 0.5)
	var fog := 1.0 + Weather.fog + Weather.rain * 0.5
	_beam_mat.set_shader_parameter("guc", 0.11 * fog)
	_disc.visible = up.y > 0.7 and not (hit.is_empty() and game.air.flying())
	if _disc.visible:
		_disc.global_transform = Transform3D(Basis.from_scale(Vector3(r, 1.0, r)), end + Vector3.UP * 0.07)
	_disc_mat.set_shader_parameter("guc", 0.08 if WebPort.compat() else 0.12)


func _free() -> void:
	if is_instance_valid(_body):
		_body.queue_free()
	_body = null
	state = YOK
	sees = false


func reset() -> void:
	_free()
	cooldown = FIRST_DELAY
	_was_chased = false
	game.wanted.air_seen = false


## Aranma yıldızlarının yanındaki kısa uyarı.
func status_text() -> String:
	match state:
		TAKIP, ARAMA:
			if sees:
				return "HELİKOPTER SENİ GÖRÜYOR"
			return "Helikopter seni arıyor" if pos().distance_to(known) < 150.0 else "Helikopter yaklaşıyor"
	return ""


func blips() -> Array:
	return [[pos(), COLOR, 9.0, true]] if state != YOK and state != ENKAZ else []
