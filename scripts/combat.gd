class_name Combat
extends RefCounted
## Atış yardımcıları: mermi ışını, isabetin kime gittiği ve görsel efektler
## (mermi izi, namlu alevi, isabet kıvılcımı / kan). Hem oyuncu hem polis kullanır.

const MASK := 1 | 2 | 4 | PoliceHeli.LAYER  # dünya, araçlar, insanlar, polis helikopteri

static var _tracer_mat: StandardMaterial3D
static var _blood_mat: StandardMaterial3D


## from -> to arası ışın. Dönüş: {pos, normal, collider} ya da boş (ıska).
static func ray(world: World3D, from: Vector3, to: Vector3, exclude: Array[RID], mask := MASK) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = mask
	q.exclude = exclude
	return world.direct_space_state.intersect_ray(q)


## İsabeti uygular ve neye denk geldiğini söyler:
## "monster" / "monster_kill" (ada canavarları: suç sayılmaz), "heli" / "heli_kill" (polis helikopteri), "ped", "cop", "player", "gang" (ödül avı korumaları ve kaçak: suç sayılmaz), "car", "police_car", "world".
static func apply(hit: Dictionary, dmg: float, from: Vector3) -> String:
	var c: Object = hit.get("collider")
	if c is Node and (c as Node).has_meta("canavar"):
		return Monsters.hit(hit, dmg, from)
	if c is Node and (c as Node).has_meta("heli"):
		return "heli_kill" if ((c as Node).get_meta("heli") as PoliceHeli).take_hit(dmg) else "heli"
	if c is Gangster or (c is Pedestrian and (c as Node).has_meta("bounty")):
		(c as Humanoid).take_hit(dmg, from)
		return "gang"
	if c is PoliceOfficer:
		(c as Humanoid).take_hit(dmg, from)
		return "cop"
	if c is OnFoot:
		(c as Humanoid).take_hit(dmg, from)
		return "player"
	if c is Pedestrian and Snatch.is_thief(c as Node):  # kapkaççı: durdurmak suç değil; durduran atış onu öldürmez
		var h := c as Humanoid
		h.take_hit(minf(dmg, maxf(h.health - 1.0, 0.0)), from)
		return "thief"
	if c is Humanoid:
		(c as Humanoid).take_hit(dmg, from)
		return "ped"
	if c is Vehicle:
		var v := c as Vehicle
		v.take_damage(dmg * 0.35)
		return "police_car" if v.is_police and not v.remote else "car"
	return "world"


## Yapay zekâ atışı (polis): isabet şansına göre hedefe ya da yanına ateş eder.
static func npc_shot(shooter: Node3D, from: Vector3, target: Node3D, chance: float, dmg: float, exclude: Array[RID], reach := 70.0) -> void:
	var aim := target.global_position + Vector3.UP * (1.1 if target is Humanoid else 0.8)
	if target is Vehicle and (target as Vehicle).boat:  # teknenin çarpışma kutusu alçak
		aim = target.global_position
	elif target is OnFoot and (target as OnFoot).swimming:
		aim.y = target.global_position.y + 1.45
	if randf() > chance:
		aim += Vector3(randf_range(-1, 1), randf_range(-0.2, 1.0), randf_range(-1, 1)).normalized() * randf_range(1.0, 2.5)
	if shooter is Humanoid:
		(shooter as Humanoid).aim_now(aim)
		from = (shooter as Humanoid).muzzle_pos()
	var end := from + (aim - from).normalized() * reach
	var hit := ray(shooter.get_world_3d(), from, end, exclude, MASK & ~PoliceHeli.LAYER)
	var fx := shooter.get_tree().current_scene
	var stop: Vector3 = end
	if not hit.is_empty():
		stop = hit["position"]
		impact(fx, stop, apply(hit, dmg, from))
	tracer(fx, from, stop)
	muzzle_flash(fx, from)
	Sfx.play("gun_pistol", from, 0.0, randf_range(0.88, 1.08), 14.0)
	shooter.get_tree().call_group("gunfire_listeners", "on_gunfire", from, 0.55)


static func _unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = c
	return m


static func tracer(parent: Node, from: Vector3, to: Vector3) -> void:
	if _tracer_mat == null:
		_tracer_mat = _unshaded(Color(1.0, 0.85, 0.5, 0.9))
	var len := from.distance_to(to)
	if len < 0.3:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.035, 0.035, len)
	bm.material = _tracer_mat
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var up := Vector3.UP if absf((to - from).normalized().y) < 0.95 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(to - from, up), (from + to) * 0.5)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(0.2, 0.2, 1.0), 0.07)
	tw.tween_callback(mi.queue_free)


static func muzzle_flash(parent: Node, pos: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.75, 0.35)
	l.light_energy = 4.0
	l.omni_range = 7.0
	l.shadow_enabled = false
	parent.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.06)
	tw.tween_callback(l.queue_free)
	puff(parent, pos, Color(1.0, 0.8, 0.4, 0.9), 0.22, 0.05)


static func impact(parent: Node, pos: Vector3, kind: String) -> void:
	if kind in ["ped", "cop", "player", "gang", "thief"]:
		puff(parent, pos, Color(0.7, 0.02, 0.02, 0.9), 0.35, 0.25, false)
	elif kind.begins_with("monster"):
		puff(parent, pos, Color(0.16, 0.3, 0.05, 0.9), 0.35, 0.25, false)
	else:
		puff(parent, pos, Color(1.0, 0.85, 0.5, 0.9), 0.16, 0.12)


## Patlama: dışa savrulan alev topları; alev söndükçe koyu dumana döner, yükselir ve dağılır.
static func fireball(parent: Node, pos: Vector3) -> void:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 9
	sm.rings = 5
	for i in 16:
		var flame := i < 11
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(3.2, randf_range(1.0, 2.2), 0.35) if flame else Color(0.16, 0.14, 0.13, 0.85)
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		parent.add_child(mi)
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.1, 1.2), randf_range(-1.0, 1.0)).normalized()
		mi.global_position = pos + dir * 0.4
		mi.rotation = Vector3(randf() * TAU, randf() * TAU, 0.0)
		mi.scale = Vector3.ONE * 0.3
		var life := randf_range(0.7, 1.3) if flame else randf_range(1.6, 2.6)
		var reach := randf_range(1.4, 3.6)
		var tw := mi.create_tween().set_parallel(true)
		tw.tween_property(mi, "global_position", pos + dir * reach + Vector3.UP * life * randf_range(0.8, 2.0), life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(mi, "scale", Vector3.ONE * randf_range(0.9, 1.9), life * 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		if flame:
			tw.tween_property(m, "albedo_color", Color(0.13, 0.11, 0.1, 0.7), life * 0.6).set_delay(life * 0.15)
		tw.tween_property(m, "albedo_color:a", 0.0, life * 0.35).set_delay(life * 0.75)
		tw.chain().tween_callback(mi.queue_free)


static func puff(parent: Node, pos: Vector3, c: Color, size: float, life: float, glow := true) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size * 2.0
	sm.radial_segments = 8
	sm.rings = 4
	var m: StandardMaterial3D
	if glow:
		m = _unshaded(c)
	else:
		if _blood_mat == null:
			_blood_mat = StandardMaterial3D.new()
			_blood_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_blood_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m = _blood_mat.duplicate()
		m.albedo_color = c
	sm.material = m
	mi.mesh = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 2.2, life)
	tw.tween_property(m, "albedo_color:a", 0.0, life)
	tw.chain().tween_callback(mi.queue_free)
