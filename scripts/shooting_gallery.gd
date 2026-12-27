class_name ShootingGallery
extends ParkRide
## Atış poligonu: 45 saniye, üç rayda gezen teneke hedefler. Alttaki ördekler yavaş ve ucuz, üstteki altın
## hedefler küçük ve hızlıdır. Art arda vurdukça çarpan büyür, ıskalayınca biter. Pandayı vuran puan kaybeder.
## Yerel eksen: tezgâhın önü orijin, hedefler -Z yönündedir.

const TIME := 45.0
const CLIP := 6
const RELOAD := 1.1
const HALF := 3.7               # rayın görünen yarı boyu
## [yükseklik, z, hız, hedef, puan, aralık]
const ROWS := [[0.95, -3.46, 0.75, "ordek", 10, 1.25], [1.62, -4.26, -1.15, "yildiz", 25, 1.5], [2.3, -5.01, 1.65, "hedef", 50, 2.1]]
## Vurulan yer: [merkezin kökten yüksekliği, yarıçap]
const ZONE := {"ordek": Vector2(0.24, 0.22), "yildiz": Vector2(0.26, 0.2), "hedef": Vector2(0.28, 0.21), "panda": Vector2(0.32, 0.21)}
const PANDA := -40


class Target:
	var kind := ""
	var row := 0
	var x := 0.0
	var node: Node3D
	var fall := 0.0             # 0 ayakta, 1 devrik
	var hit := false


var targets: Array[Target] = []
var state := "bos"
var clock := 0.0
var score := 0
var shots := 0
var hits := 0
var combo := 0
var best_combo := 0
var ammo := CLIP
var reload := 0.0
var aim := Vector2.ZERO         # yaw, pitch
var fire_now := false           # testler
var _t := 0.0
var _cool := 0.0
var _kick := 0.0
var _gun: Node3D
var _calm := [0, 0, 0]          # rayda son pandadan beri geçen hedef


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(LunaparkSite.spawn("poligon"))
	rng.seed = 77
	_gun = LunaparkSite.spawn("tufek")
	_gun.position = Vector3(0.7, 1.08, -0.3)
	_gun.rotation = Vector3(0, 1.2, PI * 0.5)
	add_child(_gun)
	for r in ROWS.size():
		var n := ceili((HALF * 2.0 + 1.6) / float(ROWS[r][5]))
		for k in n:
			_spawn(r, -HALF - 0.8 + k * float(ROWS[r][5]))


func _spawn(r: int, x: float) -> void:
	var t := Target.new()
	t.row = r
	t.x = x
	targets.append(t)
	_dress(t)


## Hedefin türünü seçer: aynı rayda üst üste gelmeyen, ortalama sekizde bir panda.
func _dress(t: Target) -> void:
	var kind: String = "panda" if _calm[t.row] >= 2 and rng.randf() < 0.18 else ROWS[t.row][3]
	_calm[t.row] = 0 if kind == "panda" else int(_calm[t.row]) + 1
	t.hit = false
	t.fall = 0.0
	if kind != t.kind:
		if t.node:
			t.node.queue_free()
		t.kind = kind
		t.node = LunaparkSite.spawn(kind)
		add_child(t.node)
		if kind == "ordek" and float(ROWS[t.row][2]) < 0.0:
			t.node.scale.x = -1.0
	t.node.scale = Vector3.ONE * (1.0 if t.row == 0 else 0.92)


func _belts(delta: float, k := 1.0) -> void:
	for t in targets:
		var row: Array = ROWS[t.row]
		var v: float = row[2]
		t.x += v * k * delta
		var end := HALF + 0.8
		if t.x * signf(v) > end:
			t.x -= signf(v) * ceilf((HALF * 2.0 + 1.6) / float(row[5])) * float(row[5])
			_dress(t)
		if t.hit:
			t.fall = minf(t.fall + delta * 7.0, 1.0)
		var bob := sin(t.x * 2.6 + t.row * 2.0) * (0.03 if t.row == 0 else 0.0)
		t.node.position = Vector3(t.x, float(row[0]) - 0.12 + bob, float(row[1]))
		t.node.rotation.x = -t.fall * PI * 0.5
		t.node.visible = absf(t.x) < HALF + 0.1


func idle(delta: float) -> void:
	_belts(delta, 0.6)


# ---------------------------------------------------------------- oyuncu geçti

func board(p: Lunapark) -> void:
	super(p)
	for t in targets:
		_dress(t)
	state = "say"
	clock = TIME
	score = 0
	shots = 0
	hits = 0
	combo = 0
	best_combo = 0
	ammo = CLIP
	reload = 0.0
	aim = Vector2(0.0, 0.08)
	_t = 0.0
	_cool = 0.3
	_kick = 0.0


func leave() -> void:
	state = "bos"
	_gun.position = Vector3(0.7, 1.08, -0.3)
	_gun.rotation = Vector3(0, 1.2, PI * 0.5)
	super()


func eye() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, aim.x) * Basis(Vector3.RIGHT, aim.y + _kick * 0.02), Vector3(0, 1.62, 0.75))


func mult() -> int:
	return mini(1 + combo / 3, 5)


func tick(delta: float) -> void:
	_t += delta
	var cam := park.game.camera
	aim = Vector2(clampf(aim.x + cam.yaw * 0.55, -0.72, 0.72), clampf(aim.y + cam._pitch * 0.55, -0.3, 0.42))
	cam.yaw = 0.0
	cam._pitch = 0.0
	_belts(delta, 1.0 + 0.35 * (1.0 - clock / TIME))   # sona doğru hızlanır
	_cool -= delta
	_kick = maxf(_kick - delta * 7.0, 0.0)
	if state == "say":
		if _t > 1.2:
			state = "oyun"
			Sfx.play("ride_bell", global_position, -3.0)
	elif state == "oyun":
		clock = maxf(clock - delta, 0.0)
		if reload > 0.0:
			reload -= delta
			if reload <= 0.0:
				ammo = CLIP
				Sfx.play("switch", Vector3.INF, -6.0, 1.2)
		elif ammo < CLIP and Input.is_action_just_pressed("reload"):
			reload = RELOAD
		if reload <= 0.0 and _cool <= 0.0 and (fire_now or Input.is_action_just_pressed("fire")):
			fire_now = false
			shoot()
		if clock <= 0.0:
			state = "son"
			_t = 0.0
			Sfx.play("ride_bell", global_position, -3.0, 0.85)
	else:
		done = _t > 1.2
	# tüfek elde: dolarken aşağı iner
	var low := sin(clampf(1.0 - reload / RELOAD, 0.0, 1.0) * PI) if reload > 0.0 else 0.0
	_gun.transform = eye() * Transform3D(Basis(Vector3.RIGHT, -low * 0.7 + _kick * 0.12), Vector3(0.17, -0.17 - low * 0.16, -0.34 + _kick * 0.05))


## Namludan çıkan mantarın değdiği hedef (yoksa null): ışının hedef düzlemini kestiği yer.
func trace() -> Target:
	var x := eye()
	var d := -x.basis.z
	for r in ROWS.size():          # öndeki ray önce
		var u := (float(ROWS[r][1]) - x.origin.z) / d.z
		var q := x.origin + d * u
		for t in targets:
			if t.row != r or t.hit or absf(t.x) > HALF:
				continue
			var z: Vector2 = ZONE[t.kind] * t.node.scale.y
			if Vector2(q.x - t.x, q.y - t.node.position.y - z.x).length() < z.y:
				return t
	return null


func shoot() -> void:
	_cool = 0.22
	_kick = 1.0
	shots += 1
	ammo -= 1
	if ammo <= 0:
		reload = RELOAD
	Sfx.play("ride_cork", Vector3.INF, -5.0, rng.randf_range(0.95, 1.08))
	var t := trace()
	if t == null:
		combo = 0
		return
	t.hit = true
	if t.kind == "panda":
		combo = 0
		score = maxi(score + PANDA, 0)
		park.pop("PANDA!  %d" % PANDA, Ui.KIRMIZI)
		Sfx.play("ride_sick", Vector3.INF, -8.0, 1.5)
		return
	hits += 1
	combo += 1
	best_combo = maxi(best_combo, combo)
	var pts: int = int(ROWS[t.row][4]) * mult()
	score += pts
	Sfx.play("ride_ding", global_transform * t.node.position, 0.0, 0.85 + 0.2 * t.row + 0.03 * mini(combo, 10))
	park.pop("+%d%s" % [pts, "   x%d" % mult() if mult() > 1 else ""], Ui.SARI)


func view() -> Transform3D:
	return global_transform * eye()


func result() -> Dictionary:
	return {"puan": score, "bilet": clampi(score / 110, 1, 30), "satir": ["%d atış, %d isabet  (%%%d)" % [shots, hits, roundi(100.0 * hits / maxi(shots, 1))], "En uzun seri  %d" % best_combo]}
