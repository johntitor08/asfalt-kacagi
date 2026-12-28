extends Node
## --walk-test: yürüyüş. Kaldırıma her açıdan ve her hızda takılmadan çıkma, kaldırım boyunca giderken dönüp
## çıkma, inme, kaldırımda blokların çevresini dolaşma. Ölçü: istenen yönde ilerleme.

const DT := 1.0 / 60.0

var game: Game
var _fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[yuru] %s %s" % ["OK  " if ok else "HATA", what])
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


## Yayayı koyar; dir yönünde n kare yürütür.
func _put(at: Vector3) -> void:
	var w := game.walker
	w.auto_input = Vector2.ZERO
	w.global_position = at
	w.velocity = Vector3.ZERO
	await _frames(8)


func _go(dir: Vector3) -> void:
	game.camera.yaw = 0.0
	game.camera._mouse_idle = 0.0
	game.walker.auto_input = Vector2(dir.x, dir.z)


## Kaldırıma çıkana dek geçen süre (saniye); çıkamazsa -1. curb: kaldırım kenarının z'si, kaldırım +z yanında.
func _climb(dir: Vector3, curb: float, limit: float) -> float:
	_go(dir)
	for k in int(limit / DT):
		await get_tree().physics_frame
		var p := game.walker.global_position
		if p.z > curb + 0.35 and p.y > City.CURB_H - 0.04:
			return k * DT
	return -1.0


func _run() -> void:
	game.menu.set_process_unhandled_input(false)
	game.arsenal.set_physics_process(false)
	game.peds.set_physics_process(false)
	game.traffic.set_physics_process(false)
	game.apply_state({"aracta": false, "yaya_konum": Vector3(3.5 * City.BLOCK, 0.1, 4.0 * City.BLOCK)})
	await _frames(20)
	for c in game.traffic.cars:
		if is_instance_valid(c):
			c.queue_free()
	game.traffic.cars.clear()
	await _frames(5)
	await _angles()
	await _along()
	await _down()
	await _others()
	await _blocks()
	Input.action_release("sprint")
	print("[yuru] SONUC: %s (%d hata)" % ["GECTI" if _fails == 0 else "KALDI", _fails])
	get_tree().quit(1 if _fails > 0 else 0)


## Yoldan kaldırıma: 0 derece dik, 85 derece neredeyse koşut.
func _angles() -> void:
	var curb := 4.0 * City.BLOCK + City.ROAD_W * 0.5
	for run in [false, true]:
		if run:
			Input.action_press("sprint")
		var line := ""
		var worst := 0.0
		for deg: int in [0, 15, 30, 45, 55, 65, 75, 82, -45, -70]:
			var a := deg_to_rad(deg)
			var dir := Vector3(sin(a), 0, cos(a))
			await _put(Vector3(3.5 * City.BLOCK - signf(a) * 14.0, 0.02, curb - 0.8))
			var ideal := (0.8 + 0.35) / (cos(a) * (OnFoot.RUN * game.walker.run_k if run else OnFoot.WALK))
			var t := await _climb(dir, curb, ideal + 2.0)
			line += " %d:%s" % [deg, "TAKILDI" if t < 0.0 else "+%.2f" % (t - ideal)]
			worst = maxf(worst, 9.0 if t < 0.0 else t - ideal)
		_check(worst < 0.35, "%s kaldirima cikis, gecikme sn:%s" % ["kosarak" if run else "yuruyerek", line])
		Input.action_release("sprint")


## Kaldırıma sürtünerek giderken dönüp çıkma.
func _along() -> void:
	var curb := 4.0 * City.BLOCK + City.ROAD_W * 0.5
	var line := ""
	var bad := 0
	for deg: int in [80, 60, 45, 30, 0]:
		var a := deg_to_rad(deg)
		await _put(Vector3(3.5 * City.BLOCK - 14.0, 0.02, curb - 0.33))
		_go(Vector3.RIGHT)
		await _frames(40)
		var t := await _climb(Vector3(sin(a), 0, cos(a)), curb, 3.0)
		line += " %d:%s" % [deg, "TAKILDI" if t < 0.0 else "%.2f" % t]
		if t < 0.0 or t > 0.68 / (cos(a) * OnFoot.WALK) + 0.35:
			bad += 1
	_check(bad == 0, "kaldirim boyunca giderken donup cikis, sn:%s" % line)


## Kaldırımdan yola inerken hız kesilmez.
func _down() -> void:
	var curb := 4.0 * City.BLOCK + City.ROAD_W * 0.5
	await _put(Vector3(3.5 * City.BLOCK, City.CURB_H + 0.02, curb + 1.5))
	_go(Vector3.FORWARD)
	await _frames(60)
	var p := game.walker.global_position
	_check(p.z < curb - 1.7 and p.y < 0.05, "kaldirimdan iniyor (kenardan %.2f m, y %.2f)" % [curb - p.z, p.y])


## Yoldaki polis, çeteci ve kaçan yaya da kaldırıma çıkar.
func _others() -> void:
	var curb := 4.0 * City.BLOCK + City.ROAD_W * 0.5
	var x := 3.5 * City.BLOCK
	await _put(Vector3(x, City.CURB_H + 0.02, curb + 2.6))
	var cop := PoliceOfficer.new()
	cop.position = Vector3(x + 7.0, 0.05, curb - 2.0)
	cop.target = game.walker
	game.add_child(cop)
	var thug := Gangster.new()
	thug.position = Vector3(x - 20.0, 0.05, curb - 2.0)
	thug.post = Vector3(x - 14.0, City.CURB_H, curb + 2.0)
	thug.returning = true
	game.add_child(thug)
	var ped := Pedestrian.new()
	ped.position = Vector3(x + 20.0, 0.05, curb - 2.0)
	game.add_child(ped)
	ped.flee(Vector3(x + 19.0, 0.0, curb - 8.0), 3.0)
	await _frames(75)
	for a: Array in [["polis", cop], ["ceteci", thug], ["kacan yaya", ped]]:
		var h: Humanoid = a[1]
		if not is_instance_valid(h):
			_check(false, "%s yok oldu" % a[0])
			continue
		var p := h.global_position
		_check(p.z > curb + 0.2 and p.y > City.CURB_H - 0.05, "%s yoldan kaldirima cikiyor (iceri %.2f m, y %.2f)" % [a[0], p.z - curb, p.y])
		h.queue_free()
	await _frames(3)


## Her mahalleden birkaç bloğun kaldırımında dört kenar boyunca yürür; durduğu yerleri ve çarptığını yazar.
func _blocks() -> void:
	var w := game.walker
	var h := (City.BLOCK - City.ROAD_W) * 0.5
	var stuck := 0
	var legs := 0
	Input.action_press("sprint")
	for b: Vector2i in [Vector2i(3, 3), Vector2i(7, 7), Vector2i(5, 9), Vector2i(10, 4), Vector2i(12, 12), Vector2i(2, 11), Vector2i(14, 6), Vector2i(8, 13)]:
		if game.city.land_parks.has(b):
			continue
		var c := Vector3((b.x + 0.5) * City.BLOCK, City.CURB_H + 0.02, (b.y + 0.5) * City.BLOCK)
		for k in 4:
			var out := Vector3.FORWARD.rotated(Vector3.UP, k * PI * 0.5)
			var side := out.cross(Vector3.UP)
			for off: float in [0.45, 1.6]:
				await _put(c + out * (h - off) - side * (h - 3.0))
				legs += 1
				_go(side)
				var last := w.global_position
				for j in 30:
					await _frames(15)
					if (w.global_position - c).dot(side) > h - 3.0:
						break
					if (w.global_position - last).dot(side) < 0.3:
						stuck += 1
						var hit := KinematicCollision3D.new()
						var what := "?"
						if w.test_move(w.global_transform, side * 0.2, hit):
							var own := hit.get_collider()
							what = "%s n=%s y=%.2f" % [own, hit.get_normal().snappedf(0.01), hit.get_position().y - City.CURB_H]
						print("[yuru] engel: blok %s kenar %d ic %.2f, %.1f m: %s" % [b, k, off, (w.global_position - c).dot(side), what])
						break
					last = w.global_position
	Input.action_release("sprint")
	print("[yuru] kaldirim turu: %d yol, %d engel" % [legs, stuck])
