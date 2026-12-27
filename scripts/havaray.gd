class_name Havaray
extends Node3D
## Havaray: ana şehrin üstünden, yolların ortasındaki sütunlar üzerinde dolaşan halka raylı hat.
## Altı istasyon var; her birine kaldırımdaki merdivenden çıkılır. İki tren hep aynı yönde (haritada
## saat yönünde) döner, her istasyonda durup kapılarını açar. Perondayken duran trene E ile binilir
## (bilet FARE); trenin durduğu her istasyonda E ile inilir.
## Makinistlik: Merkez istasyonunun merdiven dibindeki masada E ile vardiya alınır. Tren oyuncunundur:
## W hızlanır, S fren yapar (dururken S geri götürür). Her istasyonda trenin burnunu peronun sonundaki
## durma çizgisine yanaştır; ödülü isabet, tarifeye uyma ve virajda yolcuları sarsmamak belirler.
## Altı istasyon (bir tur) bitince vardiya biter; bir istasyonda dururken Backspace ile bırakılabilir.

const COLOR := Color(0.1, 0.8, 0.78)
const Y := 9.0                 # rayın (kirişin) üst yüzü
const R := 18.0                # köşe kavisinin yarıçapı
const X0 := 3.0 * City.BLOCK
const X1 := 13.0 * City.BLOCK
const Z0 := 3.0 * City.BLOCK
const Z1 := 12.0 * City.BLOCK
const BEAM_W := 1.0
const BEAM_H := 1.3
const PILLAR_R := 0.55
const PILLAR_AT := 17.5        # sütunlar kavşak merkezlerinden bu kadar ötede (35 m arayla)
const RAMP_CLEAR := 12.0       # atlama rampalarına bu kadar yakın sütun dikilmez
const PLAT_LEN := 40.0
const PLAT_IN := 1.55          # peronun ray ortasına bakan kenarı
const PLAT_OUT := 5.6
const PLAT_UP := 0.3           # peron, rayın bu kadar üstünde
const STAIR_LAT := 9.0         # merdivenin ortası (yol ortasından yana)
const STAIR_W := 2.0
const STAIR_TOP := 17.0        # merdivenin üst ucu, istasyon ortasından gidiş yönünde
const STAIR_RUN := 19.0
const LANDING := 3.5
const CAR_L := 11.4
const CAR_GAP := 0.3
const CARS := 3
const TRAIN_L := CARS * CAR_L + (CARS - 1) * CAR_GAP
const BOGIE := 3.8
const V_MAX := 20.0
const V_CURVE := 9.0
const ACC := 1.0
const DEC := 1.3
const DWELL := 10.0
const FARE := 20
const SAFE_GAP := 45.0         # bundan yakına sinyal izin vermez
const SIGNAL_STOP := 36.0      # makinistin treni acil frenle öndekinin en az bu kadar gerisinde durur
const ATP_DEC := 4.0
# makinist
const DRIVE_ACC := 1.5
const DRIVE_DEC := 2.6
const DRIVE_MAX := 22.0
const REV_MAX := 3.0
const STOP_OK := 3.0           # durma çizgisine bu kadar yakın duruş kabul
const DOOR_T := 5.0
const BASE_PAY := 80
const AIM_PAY := 60
const TIME_PAY := 40
const COMFORT_PAY := 50
## [ad, kenar (0 kuzey, 1 doğu, 2 güney, 3 batı), kenarın başındaki köşeden uzaklık (m), peron yanı (+1 sağ, -1 sol)]
const STATIONS := [
	["Eski Çarşı", 0, 105.0, -1],
	["Merkez", 0, 595.0, -1],
	["Liman", 1, 315.0, -1],
	["Sanayi", 2, 105.0, -1],
	["Gölet", 2, 595.0, -1],
	["Yeşiltepe", 3, 315.0, -1],
]
const DEPOT := 1               # makinist masası bu istasyonun merdiven dibinde
const CORNERS := [Vector3(X0, 0, Z0), Vector3(X1, 0, Z0), Vector3(X1, 0, Z1), Vector3(X0, 0, Z1)]
const DIRS := [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1)]

var game: Game
var city: City
var length := 0.0
var trains: Array[Train] = []
var station_s := PackedFloat32Array()     # istasyon ortasının hat üzerindeki yeri
var stop_s := PackedFloat32Array()        # trenin burnunun durduğu yer
var markers: Array[WorldMarker] = []
var desk: WorldMarker
var pillars := PackedVector3Array()
var body: StaticBody3D
var prompt := ""
# yolcu
var riding: Train = null
var ride_from := -1
# makinist
var active := false
var objective := ""
var time_left := -1.0
var driven: Train = null
var stops_done := 0
var earned := 0
var leg_t := 0.0
var leg_target := 0.0
var comfort := 100.0
var last_stop := {}            # testler için son yanaşmanın dökümü
var _hold_t := 0.0
var _warn_t := 0.0
var _gen := 0
var force_input := Vector2.INF  # testler: (gaz, fren)
var _segs: Array = []          # [tür (0 düz, 1 kavis), boy, başlangıç s, a, b]


class Train:
	var cars: Array[AnimatableBody3D] = []
	var s := 0.0               # burnun hat üzerindeki yeri
	var v := 0.0
	var state := "dwell"       # "run" ya da "dwell"
	var dwell := 0.0
	var at := -1               # durduğu istasyon
	var next := 0              # gideceği istasyon
	var player := false


func _ready() -> void:
	_build_path()
	for st: Array in STATIONS:
		var s := _edge_s(int(st[1])) + float(st[2]) - R
		station_s.append(s)
		stop_s.append(fposmod(s + TRAIN_L * 0.5, length))
	body = StaticBody3D.new()
	body.collision_layer = 1
	add_child(body)
	_build_track(body)
	for i in STATIONS.size():
		_build_station(i, body)
	city._flush_batches()
	_build_desk(body)
	var head: PackedScene = load("res://assets/models/havaray/havaray_bas.glb")
	var mid: PackedScene = load("res://assets/models/havaray/havaray_orta.glb")
	for k in 2:
		var t := Train.new()
		for c in CARS:
			t.cars.append(_make_car(mid if c > 0 and c < CARS - 1 else head, c == CARS - 1))
		var i := (k * 3) % STATIONS.size()
		t.s = stop_s[i]
		t.at = i
		t.next = i
		t.state = "dwell"
		t.dwell = DWELL * (0.4 + 0.6 * k)
		trains.append(t)
		_place(t)
		for c in t.cars:
			c.reset_physics_interpolation()
	print("[havaray] hat %.0f m, %d sutun, %d istasyon" % [length, pillars.size(), STATIONS.size()])


# ---------------------------------------------------------------- hat geometrisi

func _build_path() -> void:
	_segs.clear()
	var s := 0.0
	for k in 4:
		var c: Vector3 = CORNERS[k]
		var d: Vector3 = DIRS[k]
		var e := (X1 - X0) if k % 2 == 0 else (Z1 - Z0)
		var l := e - 2.0 * R
		_segs.append([0, l, s, c + d * R, d])
		s += l
		var cn: Vector3 = CORNERS[(k + 1) % 4]
		var dn: Vector3 = DIRS[(k + 1) % 4]
		var center := cn - d * R + dn * R
		var a0 := atan2(-dn.z, -dn.x)
		_segs.append([1, PI * 0.5 * R, s, center, a0])
		s += PI * 0.5 * R
	length = s


## k. kenarın düz parçasının başladığı s.
func _edge_s(k: int) -> float:
	return float(_segs[k * 2][2])


func _seg(s: float) -> Array:
	s = fposmod(s, length)
	for g: Array in _segs:
		if s < float(g[2]) + float(g[1]):
			return g
	return _segs[_segs.size() - 1]


## Hat üzerindeki noktanın yeri (ray üstü yüksekliğinde).
func pos(s: float) -> Vector3:
	s = fposmod(s, length)
	var g := _seg(s)
	var u := s - float(g[2])
	if int(g[0]) == 0:
		return (g[3] as Vector3) + (g[4] as Vector3) * u + Vector3.UP * Y
	var a := float(g[4]) + u / R
	return (g[3] as Vector3) + Vector3(cos(a), 0.0, sin(a)) * R + Vector3.UP * Y


func tangent(s: float) -> Vector3:
	var g := _seg(s)
	if int(g[0]) == 0:
		return g[4]
	var a := float(g[4]) + (fposmod(s, length) - float(g[2])) / R
	return Vector3(-sin(a), 0.0, cos(a))


func on_curve(s: float) -> bool:
	return int(_seg(s)[0]) == 1


## [a, b] aralığının bir kısmı kavisteyse.
func curve_between(a: float, b: float) -> bool:
	var x := a
	while x < b:
		if on_curve(x):
			return true
		x += 3.0
	return on_curve(b)


## a'dan b'ye ileri doğru mesafe (0..length).
func ahead(a: float, b: float) -> float:
	return fposmod(b - a, length)


## b, a'nın ne kadar önünde: -length/2..length/2 (geçilmişse eksi).
func signed(a: float, b: float) -> float:
	var d := fposmod(b - a, length)
	return d - length if d > length * 0.5 else d


# ---------------------------------------------------------------- yapı

func _build_track(body: StaticBody3D) -> void:
	var beam := Color(0.6, 0.6, 0.58)
	var conc := Color(0.68, 0.68, 0.65)
	for g: Array in _segs:
		if int(g[0]) == 0:
			var d: Vector3 = g[4]
			var mid: Vector3 = (g[3] as Vector3) + d * float(g[1]) * 0.5
			city._box(mid + Vector3.UP * (Y - BEAM_H * 0.5), Vector3(BEAM_W, BEAM_H, float(g[1]) + 0.4), beam, body, atan2(d.x, d.z), 900.0)
		else:
			var n := 8
			for k in n:
				var sa := float(g[2]) + float(g[1]) * k / n
				var sb := float(g[2]) + float(g[1]) * (k + 1) / n
				var pa := pos(sa)
				var pb := pos(sb)
				var d := (pb - pa)
				city._box((pa + pb) * 0.5 + Vector3.DOWN * BEAM_H * 0.5, Vector3(BEAM_W, BEAM_H, d.length() + 0.35), beam, body, atan2(d.x, d.z), 900.0)
	var ramps: Array = game.stunts.ramps if game.stunts else []
	for k in 4:
		var c: Vector3 = CORNERS[k]
		var d: Vector3 = DIRS[k]
		var e := (X1 - X0) if k % 2 == 0 else (Z1 - Z0)
		var a := PILLAR_AT
		while a < e:
			var p := c + d * a
			a += City.BLOCK * 0.5
			var near := false
			for r: Transform3D in ramps:
				if Vector2(r.origin.x - p.x, r.origin.z - p.z).length() < RAMP_CLEAR:
					near = true
			if near:
				continue
			pillars.append(p)
			city._cyl(p, PILLAR_R, Y - BEAM_H - 0.4, conc, body, 900.0)
			city._box(p + Vector3.UP * (Y - BEAM_H - 0.25), Vector3(1.7, 0.5, 1.4), conc, null, atan2(d.x, d.z), 900.0)
			city._box(p + Vector3.UP * 0.1, Vector3(1.5, 0.2, 1.5), Color(0.95, 0.8, 0.15), null, 0.0, 300.0)


## İstasyonun yerel ekseni: [orta (yol ortasında, yerde), gidiş yönü, peron yanı].
func frame(i: int) -> Array:
	var st: Array = STATIONS[i]
	var k := int(st[1])
	var d: Vector3 = DIRS[k]
	var p: Vector3 = (CORNERS[k] as Vector3) + d * float(st[2])
	var side := d.cross(Vector3.UP) * float(st[3])
	return [p, d, side]


func _at(i: int, along: float, lat: float, h: float) -> Vector3:
	var f := frame(i)
	return (f[0] as Vector3) + (f[1] as Vector3) * along + (f[2] as Vector3) * lat + Vector3.UP * h


## Merdivenin kapladığı kaldırım noktaları (sokak hayatı buralara bir şey koymaz).
func stair_points() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in STATIONS.size():
		var a := STAIR_TOP - STAIR_RUN - 2.0
		while a <= STAIR_TOP + LANDING:
			out.append(_at(i, a, STAIR_LAT, City.CURB_H))
			a += 3.0
	return out


func _build_station(i: int, body: StaticBody3D) -> void:
	var f := frame(i)
	var d: Vector3 = f[1]
	var n: Vector3 = f[2]
	var yaw := atan2(d.x, d.z)
	var top := Y + PLAT_UP
	var floor_c := Color(0.52, 0.53, 0.55)
	var rail := Color(0.78, 0.8, 0.83)
	var roof := COLOR.darkened(0.35)
	var w := PLAT_OUT - PLAT_IN
	# peron döşemesi, sarı çizgi, altındaki taşıyıcılar
	city._box(_at(i, 0, (PLAT_IN + PLAT_OUT) * 0.5, top - 0.2), Vector3(w, 0.4, PLAT_LEN), floor_c, body, yaw, 900.0)
	city._box(_at(i, 0, PLAT_IN + 0.3, top + 0.01), Vector3(0.25, 0.02, PLAT_LEN), Color(0.95, 0.8, 0.1), null, yaw, 300.0)
	for a: float in [-PILLAR_AT, PILLAR_AT]:
		city._box(_at(i, a, PLAT_OUT * 0.5, top - 0.75), Vector3(PLAT_OUT, 0.7, 0.8), Color(0.62, 0.62, 0.6), null, yaw, 900.0)
	# durma çizgisi: trenin burnu buraya gelir
	city._box(_at(i, TRAIN_L * 0.5, PLAT_IN + 0.9, top + 0.02), Vector3(1.4, 0.03, 0.3), Color(0.95, 0.2, 0.15), null, yaw, 300.0)
	city._box(_at(i, TRAIN_L * 0.5, PLAT_IN + 0.5, top + 1.0), Vector3(0.08, 2.0, 0.08), rail, null, yaw, 300.0)
	city._box(_at(i, TRAIN_L * 0.5, PLAT_IN + 0.5, top + 2.1), Vector3(0.12, 0.5, 0.5), Color(0.95, 0.2, 0.15), null, yaw, 300.0)
	# dış korkuluk (köprünün olduğu uç açık), uç korkulukları
	var open_from := STAIR_TOP
	city._box(_at(i, (-PLAT_LEN * 0.5 + open_from) * 0.5, PLAT_OUT - 0.05, top + 0.55), Vector3(0.1, 1.1, open_from + PLAT_LEN * 0.5), rail, body, yaw, 600.0)
	city._box(_at(i, -PLAT_LEN * 0.5 + 0.05, (PLAT_IN + PLAT_OUT) * 0.5, top + 0.55), Vector3(w, 1.1, 0.1), rail, body, yaw, 600.0)
	city._box(_at(i, PLAT_LEN * 0.5 - 0.05, (PLAT_IN + PLAT_OUT) * 0.5, top + 0.55), Vector3(w, 1.1, 0.1), rail, body, yaw, 600.0)
	# saçak ve direkleri
	for a: float in [-15.0, -5.0, 5.0, 15.0]:
		city._box(_at(i, a, PLAT_OUT - 0.4, top + 1.6), Vector3(0.2, 3.2, 0.2), rail, body, yaw, 600.0)
	city._box(_at(i, 0, (PLAT_IN + PLAT_OUT) * 0.5 + 0.2, top + 3.3), Vector3(w + 0.8, 0.2, PLAT_LEN - 2.0), roof, null, yaw, 900.0)
	# köprü (peron ile merdiven başı arası)
	var lw := STAIR_LAT + STAIR_W * 0.5 - PLAT_OUT
	var lc := PLAT_OUT + lw * 0.5
	city._box(_at(i, STAIR_TOP + LANDING * 0.5, lc - 0.2, top - 0.2), Vector3(lw + 0.4, 0.4, LANDING), floor_c, body, yaw, 900.0)
	city._box(_at(i, STAIR_TOP + LANDING, lc, top + 0.55), Vector3(lw, 1.1, 0.1), rail, body, yaw, 600.0)
	city._box(_at(i, STAIR_TOP + LANDING * 0.5, STAIR_LAT + STAIR_W * 0.5, top + 0.55), Vector3(0.1, 1.1, LANDING), rail, body, yaw, 600.0)
	city._box(_at(i, STAIR_TOP + LANDING * 0.5, STAIR_LAT, (top - 0.4) * 0.5), Vector3(0.6, top - 0.4, 0.6), Color(0.62, 0.62, 0.6), body, yaw, 900.0)
	# merdiven: eğik çarpışma tabanı, basamaklar, korkuluklar
	var rise := top - City.CURB_H
	var lo := _at(i, STAIR_TOP - STAIR_RUN, STAIR_LAT, City.CURB_H)
	var hi := _at(i, STAIR_TOP, STAIR_LAT, top)
	var slope := (hi - lo)
	var sl := slope.length()
	var bz := slope.normalized()
	var bx := n
	var by := bz.cross(bx).normalized()
	if by.y < 0.0:
		by = -by
		bx = -bx
	var b := Basis(bx, by, bz)
	var mid := (lo + hi) * 0.5 - by * 0.15
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(STAIR_W, 0.3, sl + 0.2)
	cs.shape = sh
	cs.transform = Transform3D(b, mid)
	body.add_child(cs)
	city._inst(city._box_mesh, Transform3D(b * Basis.from_scale(Vector3(STAIR_W, 0.3, sl)), mid - by * 0.15), Color(0.6, 0.6, 0.58), 600.0)
	var steps := ceili(rise / 0.3)
	for k in steps:
		var t := (k + 0.5) / steps
		var p := lo.lerp(hi, t)
		city._box(p - Vector3.UP * 0.12, Vector3(STAIR_W, 0.25, STAIR_RUN / steps + 0.02), Color(0.7, 0.7, 0.68), null, yaw, 300.0)
	for sgn: float in [-1.0, 1.0]:
		var off := n * (STAIR_W * 0.5 * sgn)
		city._inst(city._box_mesh, Transform3D(b * Basis.from_scale(Vector3(0.08, 0.08, sl)), mid + off + by * 1.05), rail, 400.0)
		for t: float in [0.1, 0.5, 0.9]:
			city._box(lo.lerp(hi, t) + off + Vector3.UP * 0.5, Vector3(0.07, 1.0, 0.07), rail, null, yaw, 400.0)
	# tabelalar
	var l := Label3D.new()
	l.text = "HAVARAY  ·  %s" % STATIONS[i][0]
	l.font_size = 96
	l.pixel_size = 0.012
	l.outline_size = 12
	l.modulate = Color(0.95, 0.98, 1.0)
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.double_sided = true
	l.position = _at(i, 0, PLAT_OUT + 0.45, top + 3.0)
	l.rotation.y = atan2(n.x, n.z)
	add_child(l)
	var m := WorldMarker.new()
	m.color = COLOR
	m.height = 4.0
	m.radius = 0.6
	m.label_size = 0.008
	m.label = "HAVARAY"
	m.position = _at(i, STAIR_TOP - STAIR_RUN - 1.6, STAIR_LAT, City.CURB_H + 0.05)
	add_child(m)
	markers.append(m)


func _build_desk(body: StaticBody3D) -> void:
	var at := _at(DEPOT, STAIR_TOP - STAIR_RUN - 9.0, STAIR_LAT + 0.4, City.CURB_H)
	var f := frame(DEPOT)
	var yaw := atan2((f[1] as Vector3).x, (f[1] as Vector3).z)
	var kiosk := Node3D.new()
	kiosk.position = at
	kiosk.rotation.y = yaw
	add_child(kiosk)
	var mats := [Color(0.2, 0.22, 0.25), COLOR.darkened(0.2), Color(0.85, 0.88, 0.9)]
	var parts := [[Vector3(1.6, 1.0, 0.7), Vector3(0, 0.5, 0), 0], [Vector3(1.7, 0.08, 0.8), Vector3(0, 1.04, 0), 1], [Vector3(0.6, 0.4, 0.05), Vector3(0.3, 1.3, -0.2), 2]]
	for p: Array in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[0]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = mats[int(p[2])]
		bm.material = mat
		mi.mesh = bm
		mi.position = p[1]
		kiosk.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.6, 1.0, 0.7)
	cs.shape = sh
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * 0.5)
	body.add_child(cs)
	desk = WorldMarker.new()
	desk.color = COLOR
	desk.height = 5.6
	desk.radius = 0.6
	desk.label_size = 0.008
	desk.label = "MAKİNİST"
	desk.position = at - (f[2] as Vector3) * 1.2 + Vector3.UP * 0.05
	add_child(desk)


func _make_car(scene: PackedScene, reversed: bool) -> AnimatableBody3D:
	var b := AnimatableBody3D.new()
	b.collision_layer = 2
	b.collision_mask = 0
	b.set_meta("cam_len", 15.0)
	b.set_meta("cam_up", 3.6)
	var m := scene.instantiate() as Node3D
	if reversed:
		m.rotation.y = PI
	b.add_child(m)
	for e: Array in [[Vector3(2.8, 3.05, CAR_L), Vector3(0, 1.78, 0)], [Vector3(1.9, 1.4, CAR_L - 2.4), Vector3(0, -0.45, 0)]]:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = e[0]
		cs.shape = sh
		cs.position = e[1]
		b.add_child(cs)
	add_child(b)
	return b


## Vagonları trenin burnuna göre hatta dizer (her vagon iki boji noktası arasındaki kirişe oturur).
func _place(t: Train) -> void:
	for c in t.cars.size():
		var sc := t.s - CAR_L * 0.5 - c * (CAR_L + CAR_GAP)
		var pf := pos(sc + BOGIE)
		var pr := pos(sc - BOGIE)
		var fwd := (pf - pr).normalized()
		t.cars[c].global_transform = Transform3D(Basis.looking_at(-fwd, Vector3.UP), (pf + pr) * 0.5)


func car_center_s(t: Train, c: int) -> float:
	return t.s - CAR_L * 0.5 - c * (CAR_L + CAR_GAP)


## a-b yol parçası (iki yönde de) hattın altında mı: ortasında sütun var, yarış ve barikat oraya kurulmaz.
static func blocks(a: Vector2i, b: Vector2i) -> bool:
	var lo := Vector2i(roundi(X0 / City.BLOCK), roundi(Z0 / City.BLOCK))
	var hi := Vector2i(roundi(X1 / City.BLOCK), roundi(Z1 / City.BLOCK))
	if a.y == b.y and (a.y == lo.y or a.y == hi.y):
		return mini(a.x, b.x) >= lo.x and maxi(a.x, b.x) <= hi.x
	if a.x == b.x and (a.x == lo.x or a.x == hi.x):
		return mini(a.y, b.y) >= lo.y and maxi(a.y, b.y) <= hi.y
	return false


## City.random_spawn, ama elden geldiğince hattın altında olmayan bir yolda (hızlı kaçan araçlar için).
static func spawn_clear(c: City, center: Vector3, min_d: float, max_d: float) -> Dictionary:
	var info := {}
	for attempt in 8:
		info = c.random_spawn(center, min_d, max_d, [])
		if info.is_empty() or not blocks(info["from"], info["to"]):
			break
	return info


## Trenin önündeki trenle arası (öndekinin kuyruğuna kadar).
func gap(t: Train) -> float:
	var best := length
	for o in trains:
		if o != t:
			best = minf(best, ahead(t.s, o.s - TRAIN_L))
	return best


# ---------------------------------------------------------------- döngü

func _physics_process(delta: float) -> void:
	prompt = ""
	_warn_t = maxf(_warn_t - delta, 0.0)
	for t in trains:
		if t.player:
			_drive(t, delta)
		else:
			_auto(t, delta)
		_place(t)
	if active:
		_shift(delta)
	elif riding != null:
		_ride(delta)
	else:
		_idle()


## Kendi kendine giden tren: kavislerde yavaşlar, öndeki trenle arayı korur, istasyonda durur.
func _auto(t: Train, delta: float) -> void:
	if t.state == "dwell":
		t.dwell -= delta
		if t.dwell <= 0.0 and gap(t) > SAFE_GAP:
			t.state = "run"
			t.next = (t.at + 1) % STATIONS.size()
			t.at = -1
			if riding == t:
				Sfx.play("chime", Vector3.INF, -8.0)
		return
	var d := ahead(t.s, stop_s[t.next])
	if d > length - 5.0:
		d = 0.0
	var allow := sqrt(2.0 * DEC * d)
	allow = minf(allow, allowed_speed(t.s))
	allow = minf(allow, sqrt(2.0 * DEC * maxf(gap(t) - SAFE_GAP, 0.0)))
	if allow > t.v:
		t.v = minf(t.v + ACC * delta, allow)
	else:
		t.v = maxf(t.v - DEC * 2.5 * delta, allow)
	var step := t.v * delta
	if d <= maxf(step, 0.05) + 0.02 and t.v < 1.5:
		t.s = stop_s[t.next]
		t.v = 0.0
		t.state = "dwell"
		t.dwell = DWELL
		t.at = t.next
		if riding == t:
			Sfx.play("chime", Vector3.INF, -8.0)
		return
	t.s = fposmod(t.s + step, length)


## Burnu s'deki trenin hızı için sınır: şu anki kavis ve frenle varılabilecek ilerideki kavisler.
func allowed_speed(s: float) -> float:
	if curve_between(s - TRAIN_L, s):
		return V_CURVE
	return minf(V_MAX, sqrt(V_CURVE * V_CURVE + 2.0 * DEC * to_curve(s)))


## s düz bir parçadaysa ilerideki kavise kalan mesafe (kavisteyse 0).
func to_curve(s: float) -> float:
	var g := _seg(s)
	if int(g[0]) == 1:
		return 0.0
	return float(g[2]) + float(g[1]) - fposmod(s, length)


# ---------------------------------------------------------------- yolcu

## Oyuncu bir istasyonun peronundaysa istasyonun sırası (yoksa -1).
func platform_of(p: Vector3) -> int:
	for i in STATIONS.size():
		var f := frame(i)
		var rel := p - (f[0] as Vector3)
		var a := rel.dot(f[1])
		var l := rel.dot(f[2])
		if absf(a) < PLAT_LEN * 0.5 + 1.0 and l > PLAT_IN - 0.5 and l < PLAT_OUT + 0.6 and absf(p.y - (Y + PLAT_UP)) < 1.6:
			return i
	return -1


func train_at(i: int) -> Train:
	for t in trains:
		if t.state == "dwell" and t.at == i and not t.player:
			return t
	return null


## i. istasyona sıradaki trenin kabaca kaç saniyede geleceği.
func eta(i: int) -> float:
	var best := INF
	for t in trains:
		var d := ahead(t.s, stop_s[i])
		var k := 0.0
		if t.state == "dwell":
			k += maxf(t.dwell, 0.0)
		var st := 0
		for j in STATIONS.size():
			if j != i and ahead(t.s, stop_s[j]) < d and ahead(t.s, stop_s[j]) > 1.0:
				st += 1
		best = minf(best, k + d / 13.0 + st * (DWELL + 8.0))
	return best


func _idle() -> void:
	var w := game.walker
	if game.game_state != "play" or game.in_car() or not is_instance_valid(w) or w.is_down or w.is_destroyed:
		return
	if is_instance_valid(game.poyraz.held):
		return
	if game.poyraz.on_foot_near(desk.global_position, 2.6) != null:
		prompt = "E: Makinist vardiyası al (Merkez'den bir tur)"
		if game.poyraz.pressed():
			start_shift()
		return
	var i := platform_of(w.global_position)
	if i < 0:
		return
	var t := train_at(i)
	if t == null:
		prompt = "Havaray %s · sıradaki tren yaklaşık %d sn" % [STATIONS[i][0], ceili(eta(i))]
		return
	prompt = "E: Havaraya bin (%s)" % Economy.fmt(FARE)
	if game.poyraz.pressed():
		if game.wanted.stars > 0:
			game.hud.show_message("Aranırken havaraya binemezsin: kapılarda güvenlik var.")
		elif game.poyraz.pay(FARE):
			board(t, i)


func board(t: Train, i: int) -> void:
	riding = t
	ride_from = i
	var w := game.walker
	game.poyraz.hold(w)
	w.visible = false
	_seat(1.0)
	w.reset_physics_interpolation()
	game.camera.set_target(t.cars[1])
	Sfx.play("pay", Vector3.INF, -6.0)
	game.hud.show_message("Havaraydasın. Tren her istasyonda durur; inmek için orada E.")
	print("[havaray] bindi: %s" % STATIONS[i][0])


func _seat(delta: float) -> void:
	if riding == null or not is_instance_valid(game.poyraz.held):
		return
	var c := riding.cars[1]
	var xf := c.global_transform
	game.poyraz.seat(xf.origin + Vector3.UP * 0.3, xf.basis.z, delta)


func _ride(delta: float) -> void:
	if not is_instance_valid(game.poyraz.held):
		riding = null
		return
	_seat(delta)
	var t := riding
	if t.state == "dwell" and t.at >= 0:
		prompt = "E: %s istasyonunda in" % STATIONS[t.at][0]
		if game.poyraz.pressed():
			leave(t.at)
	else:
		prompt = "Havaray · sonraki durak: %s" % STATIONS[t.next][0]


func leave(i: int) -> void:
	var t := riding
	riding = null
	var a := signed(station_s[i], car_center_s(t, 1)) if t else 0.0
	var p := _at(i, clampf(a, -PLAT_LEN * 0.5 + 2.0, PLAT_LEN * 0.5 - 2.0), PLAT_IN + 2.0, Y + PLAT_UP + 0.1)
	var w := game.walker
	game.poyraz.release(p)
	if is_instance_valid(w):
		w.visible = true
		game.camera.set_target(w)
	if i != ride_from:
		game.stats["havaray_yolculuk"] = int(game.stats.get("havaray_yolculuk", 0)) + 1
	game.hud.show_message("%s istasyonu. Merdivenden sokağa inebilirsin." % STATIONS[i][0])
	print("[havaray] indi: %s" % STATIONS[i][0])


# ---------------------------------------------------------------- makinist

func block_reason() -> String:
	if game.wanted.stars > 0:
		return "Aranırken vardiya verilmez."
	if game.story.active or game.missions.active or game.race.active or game.vigilante.active or game.bounty.active or game.smuggling.active or game.fire.active or game.heist.active or game.derby.active or game.haul.active or game.prison.active or game.football.active or game.lunapark.active or game.poyraz.storm.active:
		return "Önce şu anki işini bitir."
	if game.sea.job() != null or game.air.job() != null:
		return "Önce şu anki işini bitir."
	if game.taxi.carrying:
		return "Önce yolcunu bırak."
	return ""


func start_shift() -> bool:
	var why := block_reason()
	if why != "":
		game.hud.show_message(why)
		return false
	var w := game.walker
	if not is_instance_valid(w):
		return false
	_gen += 1
	var gen := _gen
	game._set_controls(false)
	if not game.test_mode:
		await game.home.ui.fade(true)
	if gen != _gen:
		if not game.test_mode:
			game.home.ui.fade(false)
		return false
	var t := trains[0]
	var o := trains[1]
	t.s = stop_s[DEPOT]
	t.v = 0.0
	t.state = "dwell"
	t.dwell = DOOR_T
	t.at = DEPOT
	t.next = DEPOT
	t.player = true
	var oi := (DEPOT + 3) % STATIONS.size()
	o.s = stop_s[oi]
	o.v = 0.0
	o.state = "dwell"
	o.dwell = DWELL
	o.at = oi
	o.next = oi
	for x in trains:
		_place(x)
		for c in x.cars:
			c.reset_physics_interpolation()
	driven = t
	active = true
	stops_done = 0
	earned = 0
	comfort = 100.0
	leg_t = 0.0
	leg_target = 0.0
	last_stop = {}
	game.poyraz.hold(w)
	w.visible = false
	_cab()
	w.reset_physics_interpolation()
	game.camera.set_target(t.cars[0])
	game._set_controls(true)
	if not game.test_mode:
		game.home.ui.fade(false)
	game.hud.flash_big("HAVARAY", COLOR, 1.0)
	game.hud.show_message("Makinistsin. W: hızlan, S: fren (dururken geri). Burnu peron sonundaki kırmızı çizgiye yanaştır.")
	Sfx.play("mission_start", Vector3.INF, -4.0)
	print("[havaray] vardiya basladi")
	return true


func _cab() -> void:
	if driven == null or not is_instance_valid(game.poyraz.held):
		return
	var xf := driven.cars[0].global_transform
	game.poyraz.seat(xf.origin + xf.basis.z * (CAR_L * 0.5 - 1.6) + Vector3.UP * 0.3, xf.basis.z, 1.0)


func _next_leg(t: Train) -> void:
	t.next = (t.at + 1) % STATIONS.size()
	var d := ahead(t.s, stop_s[t.next])
	leg_target = d / 12.0 + 8.0
	leg_t = 0.0
	comfort = 100.0
	_hold_t = 0.0


## Oyuncunun sürdüğü tren.
func _drive(t: Train, delta: float) -> void:
	if t.state == "dwell":
		t.dwell -= delta
		t.v = 0.0
		if t.dwell <= 0.0:
			t.state = "run"
			_next_leg(t)
			t.at = -1
			Sfx.play("chime", Vector3.INF, -8.0)
		return
	leg_t += delta
	var v0 := t.v
	var thr := Input.get_action_strength("accelerate") if game.game_state == "play" else 0.0
	var brk := Input.get_action_strength("brake") if game.game_state == "play" else 0.0
	if force_input != Vector2.INF:
		thr = force_input.x
		brk = force_input.y
	if thr > 0.05 and t.v >= -0.05:
		t.v = minf(t.v + DRIVE_ACC * thr * delta, DRIVE_MAX)
	elif brk > 0.05:
		if t.v > 0.05:
			t.v = maxf(t.v - DRIVE_DEC * brk * delta, 0.0)
		else:
			t.v = maxf(t.v - 0.8 * brk * delta, -REV_MAX)
	elif thr > 0.05 and t.v < 0.0:
		t.v = minf(t.v + DRIVE_DEC * delta, 0.0)
	else:
		t.v = move_toward(t.v, 0.0, 0.08 * delta)
	# sinyal: öndeki trenin SIGNAL_STOP gerisinde durabilecek hızdan hızlıysa acil fren (gaz kesilir)
	if t.v > 0.0 and t.v > sqrt(2.0 * ATP_DEC * maxf(gap(t) - SIGNAL_STOP, 0.0)):
		t.v = maxf(minf(t.v, v0) - 5.0 * delta, 0.0)
		if _warn_t <= 0.0:
			_warn_t = 4.0
			comfort = maxf(comfort - 10.0, 0.0)
			game.hud.show_message("Sinyal kırmızı: öndeki trene çok yaklaştın, acil fren!")
	# virajda hız: yolcular sarsılır
	if absf(t.v) > V_CURVE + 1.0 and curve_between(t.s - TRAIN_L, t.s):
		comfort = maxf(comfort - (absf(t.v) - V_CURVE) * 6.0 * delta, 0.0)
		if _warn_t <= 0.0:
			_warn_t = 3.0
			game.hud.show_message("Virajda çok hızlısın, yolcular sarsılıyor! (sınır %d km/s)" % roundi(V_CURVE * 3.6))
	if t.v < 0.0:  # geri giderken arkadaki trene yaslanmasın
		for o in trains:
			if o != t and ahead(o.s, t.s - TRAIN_L) < 12.0:
				t.v = 0.0
	t.s = fposmod(t.s + t.v * delta, length)
	var d := signed(t.s, stop_s[t.next])
	if absf(t.v) < 0.15 and absf(d) <= STOP_OK:
		_hold_t += delta
		if _hold_t >= 0.6:
			_arrive(t, d)
	else:
		_hold_t = 0.0


func _arrive(t: Train, d: float) -> void:
	var i := t.next
	var aim := absf(d)
	var p_aim := roundi(AIM_PAY * clampf(1.0 - aim / STOP_OK, 0.0, 1.0))
	var late := maxf(leg_t - leg_target, 0.0)
	var p_time := roundi(maxf(TIME_PAY - late * 2.0, 0.0))
	var p_comf := roundi(COMFORT_PAY * comfort / 100.0)
	var pay := BASE_PAY + p_aim + p_time + p_comf
	last_stop = {"istasyon": i, "isabet": aim, "sure": leg_t, "hedef": leg_target, "konfor": comfort, "odul": pay}
	t.v = 0.0
	t.state = "dwell"
	t.dwell = DOOR_T
	t.at = i
	stops_done += 1
	earned += pay
	game.economy.add(pay)
	game.stats["havaray_durak"] = int(game.stats.get("havaray_durak", 0)) + 1
	game.stats["havaray_kazanc"] = int(game.stats.get("havaray_kazanc", 0)) + pay
	if aim < 0.5:
		game.stats["havaray_tam"] = int(game.stats.get("havaray_tam", 0)) + 1
	var note := "tam çizgide" if aim < 0.5 else "%.1f m %s" % [aim, "geride" if d > 0.0 else "ileride"]
	var when := "tarifede" if late <= 0.0 else "%d sn rötar" % ceili(late)
	game.hud.show_message("%s: +%s  (%s, %s, konfor %%%d)" % [STATIONS[i][0], Economy.fmt(pay), note, when, roundi(comfort)])
	Sfx.play("chime", Vector3.INF, -6.0)
	print("[havaray] durak %s isabet %.2f odul %d" % [STATIONS[i][0], aim, pay])
	if stops_done >= STATIONS.size():
		end_shift("Tur tamam!")


func _shift(delta: float) -> void:
	var t := driven
	if t == null:
		return
	if not is_instance_valid(game.poyraz.held):
		end_shift("")
		return
	_cab()
	var kmh := roundi(absf(t.v) * 3.6)
	if t.state == "dwell":
		objective = "HAVARAY  ·  %s  ·  kapılar açık  ·  %d/%d durak  ·  %s" % [STATIONS[t.at][0], stops_done, STATIONS.size(), Economy.fmt(earned)]
		time_left = -1.0
	else:
		var d := signed(t.s, stop_s[t.next])
		var lim := roundi((V_CURVE if curve_between(t.s - TRAIN_L, t.s + 30.0) else DRIVE_MAX) * 3.6)
		objective = "HAVARAY  ·  sonraki: %s %s  ·  %d km/s (sınır %d)  ·  konfor %%%d" % [STATIONS[t.next][0], ("%d m" % roundi(d)) if d >= 0.0 else ("%d m geçtin" % roundi(-d)), kmh, lim, roundi(comfort)]
		time_left = maxf(leg_target - leg_t, 0.0)
	if Input.is_action_just_pressed("cancel_mission") and game.game_state == "play":
		if absf(t.v) < 0.2 and (t.state == "dwell" or absf(signed(t.s, stop_s[t.next])) <= STOP_OK):
			end_shift("Vardiyayı bıraktın.")
		else:
			game.hud.show_message("Vardiya ancak bir istasyonda dururken bırakılır.")


func end_shift(msg: String) -> void:
	if not active:
		return
	var t := driven
	active = false
	objective = ""
	time_left = -1.0
	driven = null
	var i := DEPOT
	if t:
		t.player = false
		if t.state != "dwell":
			t.next = posmod(t.next, STATIONS.size())
			i = t.next
			t.s = stop_s[i]
			t.v = 0.0
			t.state = "dwell"
			t.dwell = DWELL
			t.at = i
		else:
			i = t.at
	var w := game.walker
	if is_instance_valid(game.poyraz.held):
		game.poyraz.release(_at(i, 0.0, PLAT_IN + 2.2, Y + PLAT_UP + 0.1))
	if is_instance_valid(w):
		w.visible = true
		game.camera.set_target(w)
	if stops_done >= STATIONS.size():
		game.stats["havaray_tur"] = int(game.stats.get("havaray_tur", 0)) + 1
	if msg != "":
		game.hud.show_message("%s  %d durak, toplam %s." % [msg, stops_done, Economy.fmt(earned)] if stops_done > 0 else msg)
		Sfx.play("mission_pass" if stops_done >= STATIONS.size() else "checkpoint", Vector3.INF, -6.0)
	print("[havaray] vardiya bitti: %s (%d durak, %d)" % [msg, stops_done, earned])


func blips() -> Array:
	var out := []
	for m in markers:
		out.append([m.global_position, COLOR, 6.0, false])
	out.append([desk.global_position, COLOR.lightened(0.3), 6.0, false])
	if active and driven and driven.state == "run":
		out.append([_at(driven.next, 0.0, 0.0, 0.0), COLOR, 9.0, true])
	return out


## Büyük haritada hattın çizgisi.
func map_line() -> PackedVector2Array:
	var out := PackedVector2Array()
	var s := 0.0
	while s < length:
		var p := pos(s)
		out.append(Vector2(p.x, p.z))
		s += 6.0
	out.append(out[0])
	return out


func busy() -> bool:
	return active or riding != null


func reset() -> void:
	_gen += 1
	var w := game.walker
	if riding != null or active:
		if is_instance_valid(game.poyraz.held):
			game.poyraz.release(_at(DEPOT, 0.0, PLAT_IN + 2.2, Y + PLAT_UP + 0.1))
		if is_instance_valid(w):
			w.visible = true
	riding = null
	active = false
	objective = ""
	time_left = -1.0
	if driven:
		driven.player = false
		driven.state = "dwell"
		driven.v = 0.0
		driven.dwell = DWELL
		driven.at = driven.next
		driven.s = stop_s[driven.next]
	driven = null
