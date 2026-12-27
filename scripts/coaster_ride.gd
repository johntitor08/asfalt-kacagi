class_name CoasterRide
extends ParkRide
## Yıldırım: üç vagonlu tren rayda yalnızca yerçekimi, sürtünme, zincir ve frenle ilerler. Oyuncu ön sıradadır;
## elini havada tuttukça cesaret puanı kazanır. İlk düşüşte ray kenarındaki kamera fotoğraf çeker.

const WAIT := 14.0              # boş tren istasyonda bekler
const SEAT_Y := 0.05

var s := CoasterTrack.STOP
var v := 0.0
var going := false
var thrill := Thrill.new()
var g := Vector2(0, 1)
var top_v := 0.0
var top_g := 1.0
var min_g := 1.0
var shot_ok := false
var cars: Array[Node3D] = []
var me: HumanModel
var mate: HumanModel            # oyuncunun yanında oturan
var riders: Array[HumanModel] = []

var _wait := 5.0
var _clack := 0.0
var _photo_s := 0.0
var _loop_done := false
var _roar: AudioStreamPlayer3D
var _vp: SubViewport
var _vp_cam: Camera3D
var _flash: OmniLight3D
var _cam_up := Vector3.UP
var _far := Vector3.ZERO


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	CoasterTrack.setup()
	for k in 3:
		var c := LunaparkSite.spawn("vagon_on" if k == 0 else "vagon")
		add_child(c)
		cars.append(c)
	_photo_s = CoasterTrack.top_s + 42.0
	_roar = AudioStreamPlayer3D.new()
	_roar.bus = "SFX"
	_roar.unit_size = 10.0
	_roar.max_distance = 150.0
	cars[1].add_child(_roar)
	_vp = SubViewport.new()
	_vp.size = Vector2i(512, 320)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_vp_cam = Camera3D.new()
	_vp_cam.fov = 46.0
	_vp_cam.far = 400.0
	_vp_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # tek kare çekilir: eski yerinden kaymasın
	_vp.add_child(_vp_cam)
	_flash = OmniLight3D.new()
	_flash.omni_range = 16.0
	_flash.light_energy = 0.0
	_flash.visible = false
	add_child(_flash)
	_place()


func people() -> void:
	for k in 3:
		for row in 2:
			for side in 2:
				if k == 0 and row == 1:
					continue       # kameranın yeri
				var at_ := Vector3(-0.42 if side == 0 else 0.42, SEAT_Y, 0.4 if row == 0 else -0.8)
				if k == 0 and side == 0:
					continue       # oyuncunun yeri
				if k > 0 and (k * 7 + row * 3 + side * 5) % 4 == 0:
					continue
				var m := sit(cars[k], at_, null, 300 + k * 10 + row * 2 + side)
				riders.append(m)
				await get_tree().process_frame
				if k == 0:
					mate = m


func _place() -> void:
	for k in 3:
		var c := s + CoasterTrack.TRAIN[k]
		var a := CoasterTrack.at(c - 0.95)
		var b := CoasterTrack.at(c + 0.95)
		var f := (b.origin - a.origin).normalized()
		var u := (a.basis.y + b.basis.y).slide(f).normalized()
		cars[k].transform = Transform3D(Basis(u.cross(f), u, f), (a.origin + b.origin) * 0.5)


func home() -> void:
	s = CoasterTrack.STOP
	v = 0.0
	going = false
	_wait = WAIT
	_place()


func depart() -> void:
	if going:
		return
	going = true
	_loop_done = false
	shot_ok = false
	Sfx.play("ride_bell", cars[0].global_position, -4.0)


## Treni dt kadar ilerletir (küçük adımlarla: sonuç kare hızına bağlı olmasın).
func _run(delta: float) -> void:
	if going:
		var n := maxi(ceili(delta / 0.004), 1)
		var dt := delta / n
		for i in n:
			v = CoasterTrack.advance(s, v, dt)
			s += v * dt
			if s >= CoasterTrack.length + CoasterTrack.STOP - 0.03:
				home()
				done = park != null
				Sfx.play("ride_bell", cars[0].global_position, -8.0, 0.8)
				break
		g = g.lerp(CoasterTrack.felt(s + 3.0, v), 1.0 - exp(-delta * 14.0))
	else:
		g = Vector2(0, 1)
	_place()
	_sounds(delta)


func _sounds(delta: float) -> void:
	var on := going and (park != null or _near(160.0))
	if on and not _roar.playing and Sfx.inst and Sfx.inst.lib.has("ride_roar"):
		_roar.stream = Sfx.inst.lib["ride_roar"][0]
		_roar.play()
	elif not on and _roar.playing:
		_roar.stop()
	_roar.volume_db = linear_to_db(clampf(v / 24.0, 0.02, 1.0)) + (-5.0 if park else -2.0)
	_roar.pitch_scale = clampf(0.55 + v / 40.0, 0.5, 1.3)
	if on and s > CoasterTrack.CHAIN0 and s < CoasterTrack.top_s:
		_clack -= delta * v
		if _clack <= 0.0:
			_clack = 0.9
			Sfx.play("ride_clack", cars[0].global_position, -9.0 if park else -5.0, randf_range(0.95, 1.05))


func _near(r: float) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(cars[1].global_position) < r


func idle(delta: float) -> void:
	if not going:
		_wait -= delta
		if _wait <= 0.0:
			depart()
	_run(delta)
	_cheer(delta, false)


func _cheer(delta: float, mine: bool) -> void:
	var fun := going and s > CoasterTrack.top_s and s < CoasterTrack.brake_s
	for k in riders.size():
		var want := 1.0 if fun and (g.y < 1.4 or k % 3 == 0) else 0.0
		riders[k].cheer = move_toward(riders[k].cheer, want, delta * 3.5)
	if mine and is_instance_valid(me):
		me.cheer = move_toward(me.cheer, 1.0 if thrill.hands else 0.0, delta * 5.0)


# ---------------------------------------------------------------- oyuncu bindi

func board(p: Lunapark) -> void:
	super(p)
	home()
	thrill = Thrill.new()
	top_v = 0.0
	top_g = 1.0
	min_g = 1.0
	me = sit(cars[0], Vector3(-0.42, SEAT_Y, 0.4), p.look())
	_cam_up = Vector3.UP
	_wait = 2.6


func leave() -> void:
	if is_instance_valid(me):
		me.queue_free()
	me = null
	_flash.visible = false
	home()
	super()


func lively() -> bool:
	return going and s > CoasterTrack.top_s - 6.0 and s < CoasterTrack.brake_s


func tick(delta: float) -> void:
	if not going and not done:
		_wait -= delta
		if _wait <= 0.0:
			depart()
	var was := s
	_run(delta)
	if going:
		var sick := thrill.sick_count
		thrill.step(delta, park.hands_up(), g.y, lively())
		if thrill.sick_count > sick:
			Sfx.play("ride_sick", Vector3.INF, -4.0)
			park.pop("MİDEN BULANDI", Ui.KIRMIZI)
		top_v = maxf(top_v, v)
		top_g = maxf(top_g, g.y)
		min_g = minf(min_g, g.y)
		if was < _photo_s and s >= _photo_s:
			_photo()
		var mid := (CoasterTrack.loop_s.x + CoasterTrack.loop_s.y) * 0.5
		if not _loop_done and s > mid:
			_loop_done = true
			if thrill.hands:
				thrill.bonus(100.0)
				park.pop("BAŞ AŞAĞI  +100", Ui.SARI)
		if was < CoasterTrack.top_s + 14.0 and s >= CoasterTrack.top_s + 14.0:
			Sfx.play("ride_scream", cars[1].global_position, -3.0)
	_cheer(delta, true)
	if _flash.visible:
		_flash.light_energy = maxf(_flash.light_energy - delta * 60.0, 0.0)
		_flash.visible = _flash.light_energy > 0.0


## Ray kenarındaki kamera: ön vagon tam karşısındayken deklanşöre basar.
func _photo() -> void:
	shot_ok = thrill.hands
	var x := cars[0].global_transform
	var from := x * Vector3(-2.6, 2.1, 6.2)
	_vp_cam.look_at_from_position(from, x * Vector3(0, 0.75, 0.2), Vector3.UP)
	if is_instance_valid(me):
		me.cheer = 1.0 if shot_ok else me.cheer
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_flash.global_position = from
	_flash.light_energy = 14.0
	_flash.visible = true
	Sfx.play("camera", Vector3.INF, -4.0)
	if shot_ok:
		thrill.bonus(150.0)
		park.pop("POZ VERDİN  +150", Ui.SARI)


func view() -> Transform3D:
	var dt := get_process_delta_time()
	var x := cars[0].global_transform
	if wide:
		var f := x.basis.z
		var flat := Vector3(f.x, 0, f.z)
		var want := x.origin - (flat.normalized() * 9.5 if flat.length() > 0.2 else Vector3.ZERO) + Vector3(0, 4.2, 0) + x.basis.x * 5.0
		want.y = maxf(want.y, 2.0)
		_far = want if _far == Vector3.ZERO or _far.distance_to(want) > 40.0 else _far.lerp(want, 1.0 - exp(-dt * 3.5))
		return turn_head(Transform3D(Basis.IDENTITY, _far).looking_at(x * Vector3(0, 0.8, -1.5), Vector3.UP), dt)
	_far = Vector3.ZERO
	_cam_up = _cam_up.slerp(x.basis.y, 1.0 - exp(-dt * 16.0)).normalized()
	var ahead := CoasterTrack.at(s + 3.0 + 5.0 + v * 0.18)
	var eye := x * Vector3(0.1, 1.76, -1.2)
	var to := (get_parent() as Node3D).global_transform * (ahead * Vector3(0, 0.9, 0))
	return turn_head(Transform3D(Basis.IDENTITY, eye).looking_at(to, _cam_up), dt)


func result() -> Dictionary:
	var p := roundi(thrill.score)
	return {"puan": p, "bilet": clampi(p / 70, 2, 30), "foto": _vp.get_texture(), "satir": [
		"Hız  %d km/sa" % roundi(top_v * 3.6), "En ağır  %.1f g   ·   havada  %.1f g" % [top_g, min_g],
		"Mide  %s" % ("sağlam" if thrill.sick_count == 0 else "%d kez bulandı" % thrill.sick_count)]}
