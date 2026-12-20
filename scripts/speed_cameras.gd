class_name SpeedCameras
extends Node3D
## Hız kameraları: şehrin düz yollarında, kaldırım kenarında 8 radar direği. Önünden hangi yönde
## geçersen geç hızını ölçer, flaş patlatır. Her kameranın bir hedef hızı vardır (direğin üstünde yazar);
## hedefi ilk kez geçince ödül, hepsini geçince büyük ödül. Her kameranın en yüksek ölçümü saklanır.
## Rampalı yol parçalarına ve görev / dükkân işaretlerinin yakınına konmaz.

const COLOR := Color(0.92, 0.94, 1.0)
const DONE_COLOR := Color(0.45, 1.0, 0.5)
const COUNT := 8
const PER_DISTRICT := 2
const SEED := 2718
const TARGETS := [110, 120, 130, 140, 150]   # km/sa
const REWARD := 400
const ALL_BONUS := 4000
const MIN_SHOW := 50.0       # bunun altındaki geçişlerde ölçüm gösterilmez (km/sa)
const NEAR := 45.0
const FLASH := Vector3(0.13, 3.8, 0.46)      # flaş panelinin model içindeki yeri

var game: Game
var city: City
var cams: Array[Transform3D] = []    # direğin dibi; +Z gelen trafiğe bakar
var dirs: Array[Vector3] = []        # yolun yönü (a -> b)
var mids: Array[Vector3] = []        # ölçüm çizgisinin yol ortasındaki noktası
var targets: Array[int] = []
var segments: Array = []
var done: Array[int] = []
var best: Array[float] = []
var last_kmh := 0.0
var last_cam := -1
var last_result := ""                # testler için: yeni / tekrar / yavas
var _labels: Array[Label3D] = []
var _flashes: Array[OmniLight3D] = []
var _prev := {}                       # kamera -> son karedeki ilerleme (çizginin hangi yanında)
var _cd := {}


func _ready() -> void:
	_place()
	for i in cams.size():
		best.append(0.0)
		_build(i)
	print("[kamera] %d hiz kamerasi" % cams.size())


func _place() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var avoid := game.stunts._marker_points()
	avoid.append(game.bounty.marker.global_position)
	var per := {}
	var tries := 0
	while cams.size() < COUNT and tries < 4000:
		tries += 1
		var a := Vector2i(rng.randi_range(1, City.GRID - 1), rng.randi_range(1, City.GRID - 1))
		var d: Vector2i = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][rng.randi() % 4]
		var b := a + d
		if not (city.is_valid_node(b) and city.is_valid_node(a - d) and city.is_valid_node(b + d)):
			continue  # ölçümden önce ve sonra düz yol olsun
		var pa := city.node_pos(a)
		var pb := city.node_pos(b)
		var mid := (pa + pb) * 0.5
		var dist := city.district_at(mid + (pb - pa).normalized().cross(Vector3.UP) * 20.0)
		if int(per.get(dist, 0)) >= PER_DISTRICT:
			continue
		if game.stunts.blocks(a, b) or game.stunts.blocks(a - d, a) or game.stunts.blocks(b, b + d):
			continue
		var ok := true
		for m in avoid:
			if Vector2(m.x - mid.x, m.z - mid.z).length() < 40.0:
				ok = false
				break
		for s in segments:
			if city.manhattan(s[0], a) < 3 or city.manhattan(s[1], b) < 3:
				ok = false
				break
		if not ok:
			continue
		per[dist] = int(per.get(dist, 0)) + 1
		var dir := (pb - pa).normalized()
		var right := dir.cross(Vector3.UP)
		var p := mid + right * (City.ROAD_W * 0.5 + 0.8) + Vector3.UP * City.CURB_H
		cams.append(Transform3D(Basis.looking_at(dir, Vector3.UP), p))
		dirs.append(dir)
		mids.append(mid)
		targets.append(int(TARGETS[rng.randi() % TARGETS.size()]))
		segments.append([a, b])


func _build(i: int) -> void:
	var xf := cams[i]
	var root: Node3D = BuildingKit.spawn("hiz_kamerasi") if BuildingKit.available() else null
	if root == null:
		root = _code_model()
	root.transform = xf
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visibility_range_end = 380.0
	add_child(root)
	var body := StaticBody3D.new()
	body.transform = xf
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.2
	sh.height = 3.6
	cs.shape = sh
	cs.position.y = 1.8
	body.add_child(cs)
	add_child(body)
	var fl := OmniLight3D.new()
	fl.light_color = Color(0.95, 0.97, 1.0)
	fl.light_energy = 0.0
	fl.omni_range = 16.0
	fl.shadow_enabled = false
	fl.position = FLASH
	root.add_child(fl)
	_flashes.append(fl)
	var lb := Label3D.new()
	lb.font_size = 64
	lb.outline_size = 14
	lb.pixel_size = 0.009
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.visibility_range_end = 110.0
	lb.position = Vector3(0, 4.75, 0)
	root.add_child(lb)
	_labels.append(lb)
	_refresh_label(i)


func _code_model() -> Node3D:
	var n := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.47, 0.5)
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.08
	cm.bottom_radius = 0.09
	cm.height = 3.5
	cm.material = mat
	pole.mesh = cm
	pole.position.y = 1.75
	n.add_child(pole)
	var head := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.54, 0.56, 0.84)
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.9, 0.72, 0.1)
	bm.material = hm
	head.mesh = bm
	head.position.y = 3.8
	n.add_child(head)
	return n


func _refresh_label(i: int) -> void:
	var lb := _labels[i]
	if done.has(i):
		lb.text = "REKOR %d km/sa" % roundi(best[i])
		lb.modulate = DONE_COLOR
	else:
		lb.text = "RADAR %d" % targets[i]
		lb.modulate = Color(1.0, 0.85, 0.3)


func count() -> int:
	return done.size()


func get_state() -> Dictionary:
	return {"done": done.duplicate(), "best": best.duplicate()}


func set_state(d: Variant) -> void:
	done.clear()
	for i in best.size():
		best[i] = 0.0
	if d is Dictionary:
		for v in (d as Dictionary).get("done", []):
			if int(v) >= 0 and int(v) < cams.size() and not done.has(int(v)):
				done.append(int(v))
		var b: Array = (d as Dictionary).get("best", [])
		for i in mini(b.size(), best.size()):
			best[i] = float(b[i])
	for i in cams.size():
		_refresh_label(i)
	_prev.clear()
	_cd.clear()


func blips() -> Array:
	var out := []
	for i in cams.size():
		if not done.has(i):
			out.append([cams[i].origin, COLOR, 5.0, false])
	return out


func _physics_process(delta: float) -> void:
	for k in _cd.keys():
		_cd[k] = float(_cd[k]) - delta
	var car := game.player
	if game.game_state != "play" or not is_instance_valid(car) or car.is_destroyed or car.air:
		_prev.clear()
		return
	var p := car.global_position
	for i in cams.size():
		var rel := p - mids[i]
		rel.y = 0.0
		if rel.length() > NEAR:
			_prev.erase(i)
			continue
		var along := rel.dot(dirs[i])
		var side := absf(rel.dot(dirs[i].cross(Vector3.UP)))
		if _prev.has(i) and signf(float(_prev[i])) != signf(along) and side < City.ROAD_W * 0.5 + 1.5 \
				and float(_cd.get(i, 0.0)) <= 0.0:
			var v := car.linear_velocity
			_measure(i, Vector2(v.x, v.z).length() * 3.6)
		_prev[i] = along


## Araç ölçüm çizgisini geçti: flaş, ölçüm ve (hedef geçildiyse) ödül.
func _measure(i: int, kmh: float) -> void:
	_cd[i] = 2.0
	last_cam = i
	last_kmh = kmh
	if kmh < MIN_SHOW:
		last_result = "yavas"
		return
	_flash(i)
	var record := kmh > best[i]
	best[i] = maxf(best[i], kmh)
	game.stats["kamera_rekor"] = maxi(int(game.stats.get("kamera_rekor", 0)), roundi(kmh))
	var tgt := targets[i]
	if kmh < tgt:
		last_result = "yavas"
		game.hud.show_message("Hız kamerası: %d km/sa  ·  hedef %d km/sa" % [roundi(kmh), tgt])
		_refresh_label(i)
		return
	game.stats["kamera_gecis"] = int(game.stats.get("kamera_gecis", 0)) + 1
	if not done.has(i):
		done.append(i)
		last_result = "yeni"
		game.economy.add(REWARD)
		var msg := "Hız kamerası: %d km/sa (hedef %d)  ·  +%s (%d/%d)" % [roundi(kmh), tgt, Economy.fmt(REWARD), done.size(), cams.size()]
		if done.size() == cams.size():
			game.economy.add(ALL_BONUS)
			msg = "Bütün hız kameraları geçildi! Büyük ödül +%s" % Economy.fmt(ALL_BONUS)
		game.hud.flash_big("%d km/sa" % roundi(kmh), COLOR, 1.1)
		game.hud.show_message(msg)
		Sfx.play("checkpoint", Vector3.INF, -4.0)
		game.saves.autosave()
	else:
		last_result = "tekrar"
		game.hud.show_message("Hız kamerası: %d km/sa%s" % [roundi(kmh), "  ·  YENİ REKOR!" if record else "  (rekor %d)" % roundi(best[i])])
	_refresh_label(i)
	print("[kamera] %d: %s %d km/sa (hedef %d)" % [i, last_result, roundi(kmh), tgt])


func _flash(i: int) -> void:
	var fl := _flashes[i]
	fl.light_energy = 9.0
	var tw := fl.create_tween()
	tw.tween_property(fl, "light_energy", 0.0, 0.25)
	Sfx.play("camera", fl.global_position, 2.0, 1.0, 18.0)
