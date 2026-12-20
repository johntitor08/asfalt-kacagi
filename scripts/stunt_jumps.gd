class_name StuntJumps
extends Node3D
## Atlama rampaları: şehrin düz yollarında, iki şeridin arasına (yol ortasına) konmuş 10 rampa.
## Trafik şeritlerinde gittiği için çarpmaz; sokak yarışı rotaları rampalı yollardan geçmez.
## Rampadan hızla çıkıp en az MIN_DIST metre uçar ve tekerleklerin üstüne düşersen atlayış sayılır.
## Her rampanın ilk başarılı atlayışı ödül verir; hepsi bitince büyük ödül. Havadayken zaman yavaşlar.

const COLOR := Color(1.0, 0.58, 0.12)
const COUNT := 10
const PER_DISTRICT := 2
const SEED := 1907
const RAMP_W := 2.8
const RAMP_L := 7.0
const RAMP_H := 1.8
const ALONG := 14.0          # rampanın alçak ucu, kavşak merkezinden bu kadar ileride
const MIN_SPEED := 13.0      # rampaya girerken en az bu hız (m/s) gerekir
const MIN_DIST := 25.0
const REWARD := 500
const ALL_BONUS := 5000
const SLOWMO := 0.45
const SLOWMO_SPEED := 16.0   # bu hızın üstündeki atlayışlarda zaman yavaşlar

var game: Game
var city: City
var ramps: Array[Transform3D] = []   # alçak ucun ortası; -Z rampanın tırmandığı yön
var segments: Array = []             # [a, b] (rampalı yol parçası, iki yönde de yasak)
var done: Array[int] = []
var best := 0.0                      # en uzun atlayış (m)
var last_result := ""                # testler için son atlayışın sonucu
var last_dist := 0.0

var state := "ground"                # ground / air / settle
var _armed := -1
var _armed_t := 0.0
var _ramp := -1
var _t0 := Vector3.ZERO
var _land := Vector3.ZERO
var _air := 0.0
var _peak := 0.0
var _settle := 0.0
var _slow := false
var _car: Vehicle


func _ready() -> void:
	_place()
	for i in ramps.size():
		_build(i)
	print("[rampa] %d rampa" % ramps.size())


## Sabit tohumla yol parçası seçer: ardından düz devam eden, işaretlerden uzak, birbirinden aralıklı.
func _place() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var avoid := _marker_points()
	var per := {}
	var tries := 0
	while ramps.size() < COUNT and tries < 4000:
		tries += 1
		var a := Vector2i(rng.randi_range(0, City.GRID), rng.randi_range(0, City.GRID))
		var d: Vector2i = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][rng.randi() % 4]
		var b := a + d
		var c := b + d
		if not (city.is_valid_node(a) and city.is_valid_node(b) and city.is_valid_node(c)):
			continue
		var pa := city.node_pos(a)
		var dir := (city.node_pos(b) - pa).normalized()
		var p := pa + dir * ALONG
		var dist := city.district_at(p + dir * 20.0)
		if int(per.get(dist, 0)) >= PER_DISTRICT:
			continue
		if (d.x == 0 and (a.x == 0 or a.x == City.GRID)) or (d.y == 0 and (a.y == 0 or a.y == City.GRID)):
			continue  # şehrin kenar yolları (rıhtım ve bariyer boyu) olmasın
		var ok := true
		for m in avoid:
			if _seg_dist(m, pa, city.node_pos(c)) < 30.0:
				ok = false
				break
		for s in segments:
			var sa: Vector2i = s[0]
			var sb: Vector2i = s[1]
			if city.manhattan(sa, a) < 3 or city.manhattan(sb, b) < 3 or city.manhattan(sa, b) < 2 or city.manhattan(sb, a) < 2:
				ok = false
				break
		if not ok:
			continue
		per[dist] = int(per.get(dist, 0)) + 1
		ramps.append(Transform3D(Basis.looking_at(dir, Vector3.UP), p))
		segments.append([a, b])


func _marker_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var lists: Array = [game.garage.markers, game.economy.shops, game.arsenal.shops, game.business.markers,
		game.missions.givers, game.race.givers]
	for l in lists:
		for m in l:
			out.append((m as Node3D).global_position)
	out.append(game.exports.marker.global_position)
	out.append(game.tuning.marker.global_position)
	return out


static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t := clampf(ap.dot(ab) / ab.length_squared(), 0.0, 1.0)
	return (ap - ab * t).length()


## a-b yol parçasında (iki yönde de) rampa var mı (sokak yarışı rotası için).
func blocks(a: Vector2i, b: Vector2i) -> bool:
	for s in segments:
		if (s[0] == a and s[1] == b) or (s[0] == b and s[1] == a):
			return true
	return false


func _build(i: int) -> void:
	var xf := ramps[i]
	var root: Node3D = BuildingKit.spawn("rampa") if BuildingKit.available() else null
	if root == null:
		root = _code_model()
	root.transform = xf
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visibility_range_end = 420.0
	add_child(root)
	var body := StaticBody3D.new()
	body.transform = xf
	var shape := CollisionShape3D.new()
	var cp := ConvexPolygonShape3D.new()
	var hw := RAMP_W * 0.5
	cp.points = PackedVector3Array([Vector3(-hw, 0, 0.45), Vector3(hw, 0, 0.45), Vector3(-hw, 0, -RAMP_L), Vector3(hw, 0, -RAMP_L),
		Vector3(-hw, RAMP_H, -RAMP_L), Vector3(hw, RAMP_H, -RAMP_L), Vector3(-hw, -0.3, 0.45), Vector3(hw, -0.3, 0.45),
		Vector3(-hw, -0.3, -RAMP_L), Vector3(hw, -0.3, -RAMP_L)])
	shape.shape = cp
	body.add_child(shape)
	add_child(body)


## Blender modeli yoksa: kodla çizilen kama.
func _code_model() -> Node3D:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.left_to_right = 1.0
	pm.size = Vector3(RAMP_L, RAMP_H, RAMP_W)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.15, 0.16)
	pm.material = mat
	mi.mesh = pm
	mi.rotation.y = -PI * 0.5
	mi.position = Vector3(0, RAMP_H * 0.5, -RAMP_L * 0.5)
	n.add_child(mi)
	return n


func count() -> int:
	return done.size()


func get_state() -> Dictionary:
	return {"done": done.duplicate(), "best": best}


func set_state(d: Variant) -> void:
	done.clear()
	best = 0.0
	if d is Dictionary:
		for v in (d as Dictionary).get("done", []):
			if int(v) >= 0 and int(v) < ramps.size() and not done.has(int(v)):
				done.append(int(v))
		best = float((d as Dictionary).get("best", 0.0))
	reset()


func reset() -> void:
	_set_slow(false)
	state = "ground"
	_armed = -1
	_ramp = -1


func blips() -> Array:
	var out := []
	for i in ramps.size():
		if not done.has(i):
			out.append([ramps[i].origin, COLOR, 5.0, false])
	return out


func _set_slow(on: bool) -> void:
	if on == _slow:
		return
	_slow = on
	Engine.time_scale = SLOWMO if on else 1.0


func _physics_process(delta: float) -> void:
	var car := game.player
	if game.game_state != "play" or not is_instance_valid(car) or car.is_destroyed or car.air:
		if state != "ground" or _slow:
			reset()
		return
	if car != _car:
		_car = car
		reset()
	match state:
		"ground":
			_watch(car, delta)
		"air":
			_fly(car, delta)
		"settle":
			_settle_check(car, delta)


## Rampanın üstünde ileri doğru hızla gidiyorsa "kurulur"; tekerlekler yerden kesilince havadadır.
func _watch(car: Vehicle, delta: float) -> void:
	_armed_t -= delta
	if _armed_t <= 0.0:
		_armed = -1
	for i in ramps.size():
		var xf := ramps[i]
		var lp := xf.affine_inverse() * car.global_position
		if absf(lp.x) < RAMP_W * 0.5 + 0.6 and lp.z < 1.0 and lp.z > -RAMP_L - 1.5 and lp.y < RAMP_H + 2.0:
			var fwd := -xf.basis.z
			if car.linear_velocity.dot(fwd) > MIN_SPEED:
				_armed = i
				_armed_t = 0.5
	if _armed >= 0 and car.grounded_wheels == 0:
		state = "air"
		_ramp = _armed
		_armed = -1
		_t0 = car.global_position
		_air = 0.0
		_peak = car.global_position.y


func _fly(car: Vehicle, delta: float) -> void:
	_air += delta
	_peak = maxf(_peak, car.global_position.y)
	var hv := Vector2(car.linear_velocity.x, car.linear_velocity.z).length()
	if _air > 0.25 and hv > SLOWMO_SPEED:
		_set_slow(true)
	if (car.grounded_wheels >= 2 and _air > 0.2) or _air > 7.0:
		_set_slow(false)
		_land = car.global_position
		state = "settle"
		_settle = 0.0


## İnişten sonra kısa süre bekler: araç ters dönmediyse atlayış sayılır.
func _settle_check(car: Vehicle, delta: float) -> void:
	_settle += delta
	if _settle < 0.7:
		return
	state = "ground"
	var dist := Vector2(_land.x - _t0.x, _land.z - _t0.z).length()
	last_dist = dist
	if car.global_transform.basis.y.y < 0.5:
		last_result = "ters"
		game.hud.show_message("Ters düştün, atlayış sayılmadı (%d m)." % roundi(dist))
		return
	if dist < MIN_DIST:
		last_result = "kisa"
		game.hud.show_message("Kısa kaldı: %d m (en az %d m gerekir)." % [roundi(dist), int(MIN_DIST)])
		return
	var record := dist > best
	best = maxf(best, dist)
	game.stats["rampa_atlayis"] = int(game.stats.get("rampa_atlayis", 0)) + 1
	game.stats["rampa_rekor"] = maxf(float(game.stats.get("rampa_rekor", 0.0)), dist)
	var info := "%d m · %.1f sn havada · %.1f m yükseklik" % [roundi(dist), _air, _peak - _t0.y]
	if not done.has(_ramp):
		done.append(_ramp)
		last_result = "yeni"
		game.economy.add(REWARD)
		var msg := "Akrobasi atlayışı! %s · +%s (%d/%d)" % [info, Economy.fmt(REWARD), done.size(), ramps.size()]
		if done.size() == ramps.size():
			game.economy.add(ALL_BONUS)
			msg = "Bütün rampalar tamam! Büyük ödül +%s" % Economy.fmt(ALL_BONUS)
		game.hud.flash_big("AKROBASİ", COLOR, 1.4)
		game.hud.show_message(msg)
		Sfx.play("mission_pass", Vector3.INF, -4.0)
		game.saves.autosave()
	else:
		last_result = "tekrar"
		game.hud.show_message("Atlayış: %s%s" % [info, "  ·  YENİ REKOR!" if record else "  (rekor %d m)" % roundi(best)])
	print("[rampa] %d: %s (%s)" % [_ramp, last_result, info])
