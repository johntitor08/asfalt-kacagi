class_name Cassettes
extends Node3D
## Kayıp kasetler: şehre saklanmış 24 parlayan kaset (kaldırımlarda ve parklarda).
## Yayayken ya da araçla üstünden geçince toplanır. Her biri $100; her altıda bir ek ödül,
## hepsi toplanınca büyük ödül. Haritada görünmezler; mini haritada yalnızca yakındayken belirirler.
## Yerleri her oyunda aynıdır (sabit tohum), toplananlar kayda yazılır.

const COUNT := 24
const PER_DISTRICT := [6, 5, 4, 4, 5]  # City.MERKEZ, CARSI, LIMAN, SANAYI, BAHCE
const SEED := 19072
const REWARD := 100
const STEP := 6
const STEP_REWARD := 500
const ALL_REWARD := 5000
const COLOR := Color(1.0, 0.55, 0.15)
const BLIP_RANGE := 60.0

var game: Game
var city: City
var spots := PackedVector3Array()
var taken: Array[bool] = []
var _nodes: Array[Node3D] = []
var _t := 0.0


func _ready() -> void:
	_place()
	var kit := BuildingKit.available()
	var mesh: Mesh = null if kit else _make_mesh()
	var glow := _label_mat()
	for i in spots.size():
		var n := Node3D.new()
		n.position = spots[i] + Vector3.UP * 0.9
		if kit:  # Blender kaseti; etiketi (ışık malzemesi) turuncu parlar
			var model := BuildingKit.spawn("kaset")
			for mi: MeshInstance3D in model.get_children():
				_setup(mi)
				for k in mi.mesh.get_surface_count():
					if mi.mesh.surface_get_material(k) == BuildingKit.light_material():
						mi.set_surface_override_material(k, glow)
			n.add_child(model)
		else:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			_setup(mi)
			n.add_child(mi)
		add_child(n)
		_nodes.append(n)
		taken.append(false)


func _setup(mi: MeshInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 160.0


func _label_mat() -> StandardMaterial3D:
	var label := StandardMaterial3D.new()
	label.albedo_color = COLOR
	label.emission_enabled = true
	label.emission = COLOR
	label.emission_energy_multiplier = 2.2
	return label


## Sabit tohumla her mahalleye düşen sayıda nokta: park bloklarında çimenin içinde, diğerlerinde kaldırımda.
func _place() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var by_d := {}
	for i in City.GRID:
		for j in City.GRID:
			var b := Vector2i(i, j)
			var d := City.district_of_block(b)
			if not by_d.has(d):
				by_d[d] = []
			by_d[d].append(b)
	for d in PER_DISTRICT.size():
		var blocks: Array = by_d.get(d, [])
		var n := 0
		var tries := 0
		while n < PER_DISTRICT[d] and tries < 400:
			tries += 1
			var b: Vector2i = blocks[rng.randi() % blocks.size()]
			var c := Vector3((b.x + 0.5) * City.BLOCK, 0.0, (b.y + 0.5) * City.BLOCK)
			var p: Vector3
			if city.park_blocks.has(b) and b != City.POND_BLOCK:
				p = c + Vector3(rng.randf_range(-16.0, 16.0), 0.12, rng.randf_range(-16.0, 16.0))
			else:
				var a := rng.randi() % 4
				var side := Vector3([1, -1, 0, 0][a], 0, [0, 0, 1, -1][a])
				var along := Vector3(side.z, 0, side.x) * rng.randf_range(-24.0, 24.0)
				p = c + side * (City.BLOCK * 0.5 - City.ROAD_W * 0.5 - 2.0) + along  # kaldırımın ortası
				p.y = City.CURB_H
			var ok := true
			for q in spots:
				if q.distance_to(p) < 80.0:
					ok = false
					break
			if ok:
				spots.append(p)
				n += 1


## Blender modeli yoksa kutulardan kaset.
func _make_mesh() -> Mesh:
	var st := SurfaceTool.new()
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.08, 0.08, 0.09)
	body.emission_enabled = true
	body.emission = COLOR
	body.emission_energy_multiplier = 0.25
	var label := _label_mat()
	var reel := StandardMaterial3D.new()
	reel.albedo_color = Color(0.95, 0.95, 0.9)
	reel.emission_enabled = true
	reel.emission = Color(1, 1, 1)
	reel.emission_energy_multiplier = 0.8
	var am := ArrayMesh.new()
	for part in [[Vector3(0.62, 0.4, 0.09), Vector3.ZERO, body], [Vector3(0.5, 0.2, 0.1), Vector3(0, 0.06, 0), label],
			[Vector3(0.07, 0.07, 0.11), Vector3(-0.13, 0.06, 0), reel], [Vector3(0.07, 0.07, 0.11), Vector3(0.13, 0.06, 0), reel],
			[Vector3(0.4, 0.08, 0.1), Vector3(0, -0.15, 0), body]]:
		var bm := BoxMesh.new()
		bm.size = part[0]
		st.clear()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.append_from(bm, 0, Transform3D(Basis.IDENTITY, part[1]))
		st.set_material(part[2])
		st.commit(am)
	return am


func count() -> int:
	return taken.count(true)


func _process(delta: float) -> void:
	_t += delta
	for i in _nodes.size():
		if not taken[i]:
			var n := _nodes[i]
			n.rotation.y = _t * 2.0 + i
			n.position.y = spots[i].y + 0.9 + sin(_t * 2.5 + i) * 0.12


func _physics_process(_delta: float) -> void:
	if game.game_state != "play":
		return
	var p := Vector3.INF
	var r := 1.6
	if is_instance_valid(game.player):
		p = game.player.global_position
		r = 2.8
	elif is_instance_valid(game.walker):
		p = game.walker.global_position
	if p == Vector3.INF:
		return
	for i in spots.size():
		if taken[i]:
			continue
		var d := Vector2(p.x - spots[i].x, p.z - spots[i].z).length()
		if d < r and absf(p.y - spots[i].y) < 3.0:
			pick(i)


func pick(i: int) -> void:
	if taken[i]:
		return
	taken[i] = true
	_nodes[i].visible = false
	var n := count()
	var pay := REWARD
	var extra := ""
	if n == COUNT:
		pay += ALL_REWARD
		game.hud.flash_big("BÜTÜN KASETLER", COLOR, 2.4)
		extra = "  Hepsini buldun! Büyük ödül %s." % Economy.fmt(ALL_REWARD)
		Sfx.play("mission_pass", Vector3.INF, -4.0)
	elif n % STEP == 0:
		pay += STEP_REWARD
		extra = "  %d kaset: ek ödül %s." % [n, Economy.fmt(STEP_REWARD)]
		Sfx.play("money", Vector3.INF, -4.0)
	else:
		Sfx.play("checkpoint", Vector3.INF, -4.0, 1.4)
	game.economy.add(pay)
	game.hud.show_message("Kayıp kaset bulundu: %d/%d  (%s).%s" % [n, COUNT, Economy.fmt(REWARD), extra])
	print("[kaset] %d. kaset toplandi (%d/%d)" % [i, n, COUNT])


## Mini harita için: yakındaki toplanmamış kasetler.
func near_blips(p: Vector3) -> Array:
	var out := []
	for i in spots.size():
		if not taken[i] and spots[i].distance_to(p) < BLIP_RANGE:
			out.append([spots[i], COLOR, 5.0, false])
	return out


func get_state() -> Array:
	var out := []
	for i in taken.size():
		if taken[i]:
			out.append(i)
	return out


func set_state(a: Array) -> void:
	for i in taken.size():
		taken[i] = false
		_nodes[i].visible = true
	for x in a:
		var i := int(x)
		if i >= 0 and i < taken.size():
			taken[i] = true
			_nodes[i].visible = false
