class_name SkiLift
extends Node3D
## Karçam telesiyeji: dipteki istasyondan zirveye kapalı bir halat, üstünde ikili koltuklar. E ile binilir,
## zirvede kendiliğinden inilir; Boşluk yolu atlar. Oyuncu binince halat hızlanır.

const FARE := 25
const SLOW := 2.6
const FAST := 11.0
const LANE := 2.4
const GAP := 24.0               # koltuk arası
const SEAT := -3.54             # oturanın ayak hizası (halata göre)
const RIDERS := 5

var game: Game
var ski: Ski
var prompt := ""
var riding := false
var s0 := 0.0                   # halatın kaydığı yol
var mine := 0                   # bindiğim koltuk
var marker: WorldMarker
var length := 0.0               # bir yönün uzunluğu
var loop := 0.0
var _speed := SLOW
var _dir := Vector3.ZERO
var _side := Vector3.ZERO
var _a := Vector3.ZERO
var _pts: Array[Vector2] = []   # (yol, halat yüksekliği)
var _mm: MultiMesh
var _view: MultiMeshInstance3D
var _people: Array[HumanModel] = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var a := SkiSite.LIFT_A
	var b := SkiSite.LIFT_B
	_a = Vector3(a.x, 0.0, a.y)
	_dir = Vector3(b.x - a.x, 0.0, b.y - a.y).normalized()
	_side = -_dir.cross(Vector3.UP)      # çıkan koltukların tarafı: pist yönü (+x)
	length = a.distance_to(b)
	loop = 2.0 * length + TAU * LANE
	_build()


func ground(s: float) -> float:
	var p := _a + _dir * s
	return Lands.hill_y(p.x, p.z)


func _build() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var yaw := atan2(_dir.x, _dir.z)
	for e: Array in [[0.0, yaw], [length, yaw + PI]]:
		var p := _a + _dir * float(e[0])
		p.y = ground(e[0])
		var n := SkiSite.spawn("istasyon")
		n.transform = Transform3D(Basis(Vector3.UP, e[1]), p)
		add_child(n)
		for box: Array in [[Vector3(0, 2.0, -3.4), Vector3(2.6, 4.0, 1.4)], [Vector3(-5.6, 1.5, -1.6), Vector3(2.4, 3.0, 2.6)]]:
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = box[1]
			cs.shape = bs
			cs.transform = n.transform * Transform3D(Basis.IDENTITY, box[0])
			body.add_child(cs)
	_pts.append(Vector2(-9.0, ground(0.0) + 3.8))
	_pts.append(Vector2(5.0, ground(0.0) + 3.8))
	var spots: Array[float] = [20.0]
	while spots[-1] + 90.0 < length:
		spots.append(spots[-1] + 56.0)
	spots.append(length - 20.0)
	var xfs := []
	for k in spots.size():
		var s := spots[k]
		var tall := 0.72 if k == 0 or k == spots.size() - 1 else 1.0
		var p := _a + _dir * s
		p.y = ground(s)
		xfs.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(1, tall, 1)), p))
		_pts.append(Vector2(s, p.y + 10.02 * tall))
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.5
		cy.height = 9.0
		cs.shape = cy
		cs.position = p + Vector3.UP * 4.0
		body.add_child(cs)
	_pts.append(Vector2(length - 5.0, ground(length) + 3.8))
	_pts.append(Vector2(length + 9.0, ground(length) + 3.8))
	ski.site._many(SkiSite.mesh_of("direk"), xfs, 1100.0)
	_cable()
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = SkiSite.mesh_of("koltuk")
	_mm.instance_count = floori(loop / GAP)
	_view = MultiMeshInstance3D.new()
	_view.multimesh = _mm
	_view.custom_aabb = AABB(Vector3(SkiSite.LIFT_A.x - 30.0, -5.0, SkiSite.LIFT_A.y - 30.0), Vector3(110.0, 220.0, length + 60.0))
	add_child(_view)
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for k in RIDERS:
		var m := HumanModel.new()
		m.randomize_look(r)
		m.build_model()
		m.set_meta("koltuk", 3 + k * 5)
		add_child(m)
		m.walk_pose(0.0, 0.0)
		m.seat_pose(1.0)
		_people.append(m)
	marker = WorldMarker.new()
	marker.color = Ski.COLOR
	marker.height = 7.0
	marker.radius = 0.7
	marker.label_size = 0.014
	marker.label = "TELESİYEJ"
	marker.position = board_at()
	add_child(marker)
	_place()


## Halat: her aralıkta hafif sarkar.
func _cable() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for lane: float in [-1.0, 1.0]:
		var prev := Vector3.INF
		var s := 0.0
		while s <= length:
			var p := _a + _dir * s + _side * LANE * lane
			p.y = rope_y(s)
			if prev != Vector3.INF:
				for w: Vector3 in [_side * 0.035, Vector3.UP * 0.035]:
					for q: Vector3 in [prev - w, p - w, p + w, prev - w, p + w, prev + w]:
						st.set_normal(Vector3.UP)
						st.add_vertex(q)
			prev = p
			s += 5.0
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.13, 0.15)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	add_child(mi)


func rope_y(s: float) -> float:
	for k in range(1, _pts.size()):
		if s <= _pts[k].x or k == _pts.size() - 1:
			var a := _pts[k - 1]
			var b := _pts[k]
			var u := clampf((s - a.x) / (b.x - a.x), 0.0, 1.0)
			return lerpf(a.y, b.y, u) - 4.0 * u * (1.0 - u) * (b.x - a.x) * 0.011
	return 0.0


func board_at() -> Vector3:
	return _a + _side * LANE + _dir * 1.0


## Halkadaki s yolundaki koltuğun yeri ve yönü (-Z gidiş yönü).
func chair_xf(s: float) -> Transform3D:
	s = fposmod(s, loop)
	var half := PI * LANE
	var p: Vector3
	var d: Vector3
	var y: float
	if s < length:                       # çıkış
		p = _a + _dir * s + _side * LANE
		d = _dir
		y = rope_y(s)
	elif s < length + half:              # tepede dönüş
		var a := (s - length) / LANE
		p = _a + _dir * (length + sin(a) * LANE) + _side * LANE * cos(a)
		d = _dir * cos(a) - _side * sin(a)
		y = rope_y(length)
	elif s < 2.0 * length + half:        # iniş
		var u := length - (s - length - half)
		p = _a + _dir * u - _side * LANE
		d = -_dir
		y = rope_y(u)
	else:
		var a := (s - 2.0 * length - half) / LANE
		p = _a - _dir * sin(a) * LANE - _side * LANE * cos(a)
		d = -_dir * cos(a) + _side * sin(a)
		y = rope_y(0.0)
	p.y = y
	return Transform3D(Basis.looking_at(d, Vector3.UP), p)


func chair_s(k: int) -> float:
	return fposmod(s0 + k * loop / _mm.instance_count, loop)


func _place() -> void:
	for k in _mm.instance_count:
		_mm.set_instance_transform(k, chair_xf(chair_s(k)))
	for m in _people:
		var s := chair_s(int(m.get_meta("koltuk")))
		m.visible = s < length + 1.0 and not (riding and int(m.get_meta("koltuk")) == mine)
		if m.visible:
			var xf := chair_xf(s)
			m.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0.4, SEAT, 0.1))


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var near := cam != null and cam.global_position.distance_to(_a + _dir * length * 0.5 + Vector3.UP * 80.0) < 1100.0
	_view.visible = near
	for m in _people:
		m.visible = m.visible and near
	_speed = move_toward(_speed, FAST if riding else SLOW, delta * 3.0)
	s0 = fposmod(s0 + _speed * delta, loop)
	if near:
		_place()


func seat_xf() -> Transform3D:
	return chair_xf(chair_s(mine)) * Transform3D(Basis.IDENTITY, Vector3(-0.4, SEAT, 0.1))


func _physics_process(delta: float) -> void:
	prompt = ""
	var po := game.poyraz
	if riding:
		if not is_instance_valid(po.held) or game.game_state != "play":
			riding = false
			return
		var xf := seat_xf()
		po.seat(xf.origin, -xf.basis.z, delta)
		var s := chair_s(mine)
		if s > length - 4.0 and s < length + 12.0:
			_leave()
		elif s < length - 90.0:
			prompt = "Boşluk: zirveye atla"
			if Input.is_action_just_pressed("handbrake"):
				skip()
		return
	if game.wanted.stars > 0 or ski.mode != "" or po.on_foot_near(marker.global_position, 3.4) == null:
		return
	prompt = "E: Telesiyeje bin (%s)" % Economy.fmt(FARE)
	if po.pressed() and po.pay(FARE):
		board()


func board() -> void:
	var w := game.walker
	ski.take_off()
	riding = true
	mine = 0
	for k in _mm.instance_count:         # biniş yerine en yakın koltuk
		if absf(wrapf(chair_s(k) - 1.0, -loop * 0.5, loop * 0.5)) < absf(wrapf(chair_s(mine) - 1.0, -loop * 0.5, loop * 0.5)):
			mine = k
	s0 = fposmod(s0 + 1.0 - chair_s(mine), loop)
	game.poyraz.hold(w)
	var xf := seat_xf()
	game.poyraz.seat(xf.origin, -xf.basis.z, 1.0)
	w.reset_physics_interpolation()
	game.camera.yaw = atan2(xf.basis.z.x, xf.basis.z.z)
	game.stats["telesiyej"] = int(game.stats.get("telesiyej", 0)) + 1
	Sfx.play("step", w.global_position, 0.0, 0.7, 5.0)
	if not ski.owned.has(true):
		game.hud.show_message("Zirvede takım satılmıyor: kaymak istiyorsan önce kayak evine uğra.")


func skip() -> void:
	ski.flash()
	s0 = fposmod(s0 + (length - 24.0) - chair_s(mine), loop)
	var xf := seat_xf()
	game.poyraz.seat(xf.origin, -xf.basis.z, 1.0)
	game.walker.reset_physics_interpolation()


func _leave() -> void:
	riding = false
	var p := _a + _dir * (length - 6.0) + _side * 7.0
	p.y = Lands.hill_y(p.x, p.z) + 0.1
	game.poyraz.release(p)
	game.camera.yaw = atan2(-_side.x, -_side.z)
	game.life.fun(6.0)
	ski.at_top()


func reset() -> void:
	riding = false
	_speed = SLOW
