class_name Roadblocks
extends Node3D
## Polis barikatları ve kontrol noktaları.
##  - Barikat: 3 yıldız ve üstünde, araçla hızlı giderken önündeki yolun bir parçasına iki polis aracı
##    çapraz park eder; aralarındaki boşluğa çivili şerit serilir. Şeritten geçen tekerler patlar
##    (patlamaz lastikte patlamaz). Kenarlardan kaldırıma çıkarak ya da polis aracını iterek de geçilir.
##    Barikatın önünde durursan memurlar iner; geçip uzaklaşınca araçlar kovalamacaya katılır.
##  - Kontrol noktası: kaçakçılık işinde yola kurulan barikat (çivisiz). Polisler yerinde bekler;
##    Smuggling yakına gelen oyuncuyu fark ettirip kovalamacaya katar (release).

const COLOR := Color(0.25, 0.45, 1.0)
const CHECK_COLOR := Color(0.2, 0.75, 1.0)
const MIN_STARS := 3
const FIRST_DELAY := 5.0
const INTERVAL := [0.0, 0.0, 0.0, 26.0, 20.0, 15.0]
const MIN_SPEED := 12.0
const AHEAD := 95.0      # barikat oyuncunun en az bu kadar önüne kurulur
const ALONG := 24.0      # kavşaktan uzaklığı (yol ortasındaki işaretlere ve kavşağa değmesin)
const KEEP := 300.0      # oyuncu bu kadar uzaklaşınca kaldırılır
const CAR_OFF := 4.2     # araçların yol ortasından uzaklığı
const CAR_ANGLE := 1.13  # araçların yola göre açısı (65°)
const STRIP_W := 4.4
const STRIP_D := 0.55

var game: Game
var city: City
## Her biri: {"root": Node3D, "cars": Array[Vehicle], "kind": "barikat"/"kontrol", "a", "b", "center",
## "dir", "strip": Transform3D (çivili şerit, yoksa boş), "passed": bool, "released": bool}
var blocks: Array = []
var last_hit := 0        # testler: son patlayan tekerlerin maskesi
var _cd := FIRST_DELAY
var _t := 0.0
var _was_on := false


func _physics_process(delta: float) -> void:
	if game.game_state != "play":
		return
	_check_strips()
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	var me := game.current_target()
	if not is_instance_valid(me):
		return
	_cleanup(me)
	var on := game.wanted.stars >= MIN_STARS
	if on and not _was_on:
		_cd = FIRST_DELAY
	_was_on = on
	_cd -= 0.5
	if not on or _cd > 0.0 or not is_instance_valid(game.player) or game.player.air:
		return
	if game.player.linear_velocity.length() < MIN_SPEED:
		return
	for b: Dictionary in blocks:
		if b.kind == "barikat" and not b.passed:
			return
	if place_ahead():
		_cd = INTERVAL[game.wanted.stars]
	else:
		_cd = 2.0


## Oyuncunun gittiği yönde, en az AHEAD metre ileride düz bir yol parçasına barikat kurar.
func place_ahead() -> bool:
	var car := game.player
	if not is_instance_valid(car):
		return false
	var v := car.linear_velocity
	v.y = 0.0
	if v.length() < 1.0:
		return false
	var hd := v.normalized()
	var pos := car.global_position
	var step := Vector2i(signi(roundi(signf(hd.x))), 0) if absf(hd.x) >= absf(hd.z) else Vector2i(0, signi(roundi(signf(hd.z))))
	var a := Vector2i(-1, -1)
	var best := -INF
	for n in city.segment_ends(pos):
		var dd := (city.node_pos(n) - pos).dot(hd)
		if dd > best:
			best = dd
			a = n
	for _k in 4:
		var b := a + step
		if not city.is_valid_node(b):
			return false
		var dir := (city.node_pos(b) - city.node_pos(a)).normalized()
		var c := city.node_pos(a) + dir * ALONG
		if c.distance_to(pos) >= AHEAD and spot_free(a, b, c):
			build(a, b, ALONG, "barikat")
			return true
		a = b
	return false


## Yol parçası barikata uygun mu? (rampa yok, yakında işaret ya da başka barikat yok)
func spot_free(a: Vector2i, b: Vector2i, c: Vector3) -> bool:
	if game.stunts.blocks(a, b) or Havaray.blocks(a, b):
		return false
	var marks: Array = game.stunts._marker_points()
	marks.append(game.bounty.marker.global_position)
	if game.smuggling:
		marks.append_array(game.smuggling.marker_points())
	for m: Vector3 in marks:
		if Vector2(m.x - c.x, m.z - c.z).length() < 18.0:
			return false
	for bl: Dictionary in blocks:
		if (bl.center as Vector3).distance_to(c) < 40.0:
			return false
	return true


## a -> b yolunda a'dan along metre ileride barikat (kind "barikat": çivili şeritli, kovalamacaya katılır)
## ya da kontrol noktası (kind "kontrol": çivisiz, yerinde bekler) kurar.
func build(a: Vector2i, b: Vector2i, along: float, kind: String) -> Dictionary:
	var pa := city.node_pos(a)
	var dir := (city.node_pos(b) - pa).normalized()
	var right := dir.cross(Vector3.UP)
	var c := pa + dir * along
	for t in game.traffic.cars:
		if is_instance_valid(t) and t.global_position.distance_to(c) < 16.0:
			t.queue_free()
	var root := Node3D.new()
	root.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), c)
	add_child(root)
	var cars: Array[Vehicle] = []
	var chase := kind == "barikat"
	for side: float in [-1.0, 1.0]:
		var cd := (dir * cos(CAR_ANGLE) - right * side * sin(CAR_ANGLE)).normalized()
		var p := c + right * side * CAR_OFF
		var car := game._spawn_ai_car({"pos": p, "from": a, "to": b, "dir": cd}, true)
		car.linear_velocity = Vector3.ZERO
		var ai := car.ai as PoliceAI
		ai.holding = true
		ai.player = game.current_target()
		ai.spawn_officer = game.wanted.spawn_officer
		ai.stars = game.wanted.stars
		ai.chasing = chase
		if chase:
			game.wanted.police.append(car)
		cars.append(car)
	# dubalar: araçların dış uçlarında ve önünde
	for x in [-6.6, -5.6, 5.6, 6.6]:
		_cone(root, Vector3(x, 0.0, 3.4))
	for x in [-2.6, 2.6]:
		_cone(root, Vector3(x, 0.0, 7.0))
	var strip := Transform3D()
	if kind == "barikat":
		strip = Transform3D(root.transform.basis, c - dir * 3.0)
		_spikes(root, Vector3(0, 0, 3.0))
	else:
		var l := Label3D.new()
		l.text = "POLİS KONTROL"
		l.font_size = 72
		l.pixel_size = 0.01
		l.outline_size = 14
		l.modulate = CHECK_COLOR
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.position = Vector3(0, 3.4, 0)
		root.add_child(l)
	var d := {"root": root, "cars": cars, "kind": kind, "a": a, "b": b, "center": c, "dir": dir,
		"strip": strip, "passed": false, "released": false}
	blocks.append(d)
	if kind == "barikat":
		game.hud.show_message("Polis önünde barikat kurdu! Çivili şeride dikkat.")
	print("[barikat] %s %s-%s" % [kind, a, b])
	return d


func _cone(root: Node3D, p: Vector3) -> void:
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.03
	cm.bottom_radius = 0.2
	cm.height = 0.7
	cm.radial_segments = 8
	cm.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.42, 0.05)
	cm.material = mat
	m.mesh = cm
	m.position = p + Vector3.UP * 0.35
	root.add_child(m)
	var band := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.1
	bm.bottom_radius = 0.125
	bm.height = 0.12
	bm.radial_segments = 8
	bm.rings = 1
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.95, 0.95, 0.95)
	bm.material = wm
	band.mesh = bm
	band.position = p + Vector3.UP * 0.45
	root.add_child(band)


## Çivili şerit: yere serili koyu bant ve üstünde iki sıra sivri çivi.
func _spikes(root: Node3D, p: Vector3) -> void:
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(STRIP_W, 0.04, STRIP_D)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.12, 0.13)
	bm.material = mat
	base.mesh = bm
	base.position = p + Vector3.UP * 0.03
	root.add_child(base)
	var spike := PrismMesh.new()
	spike.size = Vector3(0.07, 0.13, 0.07)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.78, 0.78, 0.8)
	sm.metallic = 0.8
	sm.roughness = 0.3
	spike.material = sm
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = spike
	var n := 22
	mm.instance_count = n * 2
	for row in 2:
		for k in n:
			var x := -STRIP_W * 0.5 + 0.1 + k * (STRIP_W - 0.2) / (n - 1)
			mm.set_instance_transform(row * n + k, Transform3D(Basis.IDENTITY, Vector3(x, 0.115, (row - 0.5) * 0.24)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = p
	root.add_child(mi)
	# iki ucunda sarı-siyah tutamak
	for s in [-1.0, 1.0]:
		var h := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(0.25, 0.08, STRIP_D + 0.1)
		var hmat := StandardMaterial3D.new()
		hmat.albedo_color = Color(0.95, 0.78, 0.1)
		hm.material = hmat
		h.mesh = hm
		h.position = p + Vector3(s * (STRIP_W * 0.5 + 0.12), 0.05, 0)
		root.add_child(h)


## Oyuncunun aracının tekerleri çivili şeridin üstünden geçiyor mu?
func _check_strips() -> void:
	var car := game.player
	if not is_instance_valid(car) or car.is_destroyed:
		return
	for b: Dictionary in blocks:
		var sx: Transform3D = b.strip
		if sx == Transform3D() or sx.origin.distance_to(car.global_position) > 12.0:
			continue
		var inv := sx.affine_inverse()
		var mask := 0
		for i in car.wheel_pos.size():
			var w := inv * car.to_global(car.wheel_pos[i])
			if absf(w.x) < STRIP_W * 0.5 and absf(w.z) < STRIP_D * 0.5 + 0.45 and w.y < 1.2:
				mask |= 1 << i
		if mask == 0:
			continue
		var fresh := car.puncture(mask)
		if fresh != 0:
			last_hit = fresh
			Sfx.play("tire_pop", car.global_position, 2.0, randf_range(0.95, 1.05), 12.0)
			game.stats["lastik_patlak"] = int(game.stats.get("lastik_patlak", 0)) + 1
			game.hud.show_message("Lastiğin patladı! Araç yavaşladı ve kayıyor; Boya & tamir'de değiştirebilirsin.")
			print("[barikat] lastik patladi: maske %d (toplam %d)" % [fresh, car.flat_count()])


## Barikatı geçti mi, araçlar duruyor mu, oyuncu uzaklaştı mı?
func _cleanup(me: Node3D) -> void:
	var keep: Array = []
	for b: Dictionary in blocks:
		var c: Vector3 = b.center
		var live: Array[Vehicle] = []
		for car in b.cars:
			if is_instance_valid(car) and car != game.player and (car as Vehicle).ai != null:
				live.append(car)
		b.cars = live
		var rel := me.global_position - c
		if b.kind == "barikat" and not b.passed and rel.dot(b.dir) > 15.0 and absf(rel.dot((b.dir as Vector3).cross(Vector3.UP))) < City.ROAD_W * 0.5 + City.SIDEWALK + 2.0 and rel.length() < 60.0:
			b.passed = true
			if game.wanted.stars > 0:
				game.stats["barikat_gecis"] = int(game.stats.get("barikat_gecis", 0)) + 1
				game.hud.show_message("Barikatı aştın!")
				print("[barikat] gecildi")
		var far: bool = b.kind == "barikat" and rel.length() > KEEP  # kontrol noktalarını kaçakçılık kaldırır
		var over: bool = b.kind == "barikat" and game.wanted.stars == 0 and rel.length() > 60.0
		if far or over or (live.is_empty() and b.kind == "barikat"):
			_free(b)
		else:
			keep.append(b)
	blocks = keep


func _free(b: Dictionary) -> void:
	for car in b.cars:
		if is_instance_valid(car) and car != game.player:
			var ai := car.ai as PoliceAI
			if ai and ai.holding:  # yerinden kalkmamış araçlar barikatla gider
				game.wanted.police.erase(car)
				car.queue_free()
	if is_instance_valid(b.root):
		(b.root as Node3D).queue_free()


## Kontrol noktasındaki polisler kovalamacaya katılır (kaçakçılıkta fark edilince).
func release(b: Dictionary) -> void:
	if b.released:
		return
	b.released = true
	for car in b.cars:
		if not is_instance_valid(car):
			continue
		var ai := car.ai as PoliceAI
		ai.player = game.current_target()
		ai.chasing = true
		ai.stars = game.wanted.stars
		if not game.wanted.police.has(car):
			game.wanted.police.append(car)


## Kontrol noktalarındaki polislerin hedefini günceller (araçtan inip binince).
func update_targets() -> void:
	for b: Dictionary in blocks:
		for car in b.cars:
			if is_instance_valid(car) and car.ai:
				(car.ai as PoliceAI).player = game.current_target()


func remove(b: Dictionary) -> void:
	if blocks.has(b):
		blocks.erase(b)
		if b.released:  # kovalamacaya katılan araçlar wanted'ta kalır, yalnızca dubalar gider
			if is_instance_valid(b.root):
				(b.root as Node3D).queue_free()
		else:
			for car in b.cars:
				if is_instance_valid(car) and car != game.player:
					game.wanted.police.erase(car)
					car.queue_free()
			if is_instance_valid(b.root):
				(b.root as Node3D).queue_free()


func reset() -> void:
	for b: Dictionary in blocks.duplicate():
		for car in b.cars:
			if is_instance_valid(car) and car != game.player:
				game.wanted.police.erase(car)
				car.queue_free()
		if is_instance_valid(b.root):
			(b.root as Node3D).queue_free()
	blocks.clear()
	_cd = FIRST_DELAY
	_was_on = false
	last_hit = 0


func blips() -> Array:
	var out := []
	for b: Dictionary in blocks:
		out.append([b.center, COLOR if b.kind == "barikat" else CHECK_COLOR, 6.0, b.kind == "kontrol"])
	return out
