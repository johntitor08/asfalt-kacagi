class_name CoasterTrack
extends RefCounted
## Lunapark'ın hız treni Yıldırım'ın rayı: 510 m, 34 m yükseklik, bir takla. Noktalardan geçen kapalı kübik
## B-eğrisi (eğriliği de sürekli: savrulma ani değişmez). Rayın yatıklığı, trenin o noktadaki hızında duyulan
## kuvvete göre hesaplanır. Koordinatlar Lunapark'ın yerel eksenindedir (kapı orijin, -Z içeri).

## [x, y, z, takla mı]
const POINTS := [
	[-12, 1.1, -40], [-6, 1.1, -40], [0, 1.1, -40], [6, 1.1, -40], [12, 1.1, -40], [18.5, 1.1, -40.2], [25, 1.1, -42.3], [29.8, 1.1, -47.2], [31.5, 1.1, -54],
	[31.5, 1.1, -61], [31.5, 1.1, -68], [31.5, 1.1, -75], [31.5, 1.1, -82], [29.8, 1.1, -88.8], [25, 1.1, -93.6], [18, 1.5, -95.5], [11, 2.9, -95.5], [5.7, 6.4, -95.5],
	[0.4, 10, -95.5], [-4.9, 13.5, -95.5], [-10.2, 17.1, -95.5], [-15.5, 20.6, -95.5], [-20.8, 24.2, -95.5], [-26.1, 27.7, -95.5], [-31.4, 31.3, -95.5],
	[-37.6, 33.6, -95.3], [-43.8, 34.4, -94], [-49, 34.2, -90.4], [-51.4, 33.2, -85], [-50.8, 30.8, -79.5], [-47, 26, -75.6], [-42, 20, -74.2], [-37.4, 13.4, -74],
	[-32.8, 7.2, -74], [-27.6, 3, -74], [-21.6, 1.6, -74], [-15.5, 1.5, -74], [-8.6, 1.7, -73.8, 1], [-4.1, 3, -73.5, 1], [-0.1, 5.6, -73.2, 1], [2.7, 9.4, -73, 1],
	[3.8, 14, -72.7, 1], [2.6, 18.5, -72.3, 1], [-1, 21.5, -72, 1], [-5.6, 21.5, -71.8, 1], [-9.2, 18.5, -71.5, 1], [-10.4, 13.9, -71.2, 1], [-9.3, 9.4, -70.8, 1],
	[-6.4, 5.6, -70.5, 1], [-2.5, 3, -70.2, 1], [2.1, 1.7, -70, 1], [9.5, 1.6, -69.8], [15.5, 2.6, -69.8], [21, 6.2, -69.8], [26, 10.4, -69.8], [31.5, 13.6, -69.8],
	[37.5, 15, -69.8], [47.5, 15.2, -71], [53, 14.6, -68.2], [56, 13.4, -63.2], [54.8, 11.6, -57.6], [50, 9.2, -54.2], [44, 7.6, -53.2], [38, 8.4, -53], [32, 9.6, -53],
	[26, 8.8, -53], [20.5, 5.6, -53], [15, 2.6, -53], [9, 2.2, -53], [3, 4.4, -53], [-2.5, 6.4, -53], [-8.5, 6.2, -53], [-14.5, 3.8, -53], [-20.5, 2.2, -53],
	[-26.5, 1.7, -53], [-32.5, 1.5, -53], [-38.5, 1.3, -52.6], [-43.2, 1.2, -49.8], [-44.6, 1.1, -46], [-42.6, 1.1, -42.2], [-38, 1.1, -40.3], [-31.5, 1.1, -40],
	[-25, 1.1, -40], [-18.5, 1.1, -40],
]
const PER := 16                 # iki nokta arasındaki hesap adımı
const STEP := 0.5               # örnek aralığı (m)
const G := 9.81
const MU := 0.012               # yuvarlanma sürtünmesi
const DRAG := 0.0021
const TRAIN: Array[float] = [3.0, 0.0, -3.0]   # vagonların trenin ortasına uzaklığı
const STOP := 12.0              # trenin ortası istasyonda burada durur
const CHAIN0 := 97.0            # zincir burada tutar
const KICK := 8.0               # istasyondan çıkışta itme tekerleklerinin hızı
const LIFT := 4.5
const BRAKE_V := 7.0
const RED := Color(0.8, 0.1, 0.09)
const CREAM := Color(0.93, 0.89, 0.78)
const TEAL := Color(0.05, 0.5, 0.54)
const DARK := Color(0.16, 0.17, 0.2)

static var pos := PackedVector3Array()
static var tan := PackedVector3Array()
static var up := PackedVector3Array()
static var bend := PackedVector3Array()      # eğrilik vektörü (1/m)
static var speed := PackedFloat32Array()     # trenin beklenen hızı
static var length := 0.0
static var ds := STEP
static var top_s := 0.0         # zincirin bittiği tepe
static var brake_s := 0.0       # frenlerin başı
static var loop_s := Vector2.ZERO


static func setup() -> void:
	if length > 0.0:
		return
	var n := POINTS.size()
	var raw := PackedVector3Array()
	var weight := PackedFloat32Array()
	var c: Array[Vector3] = []
	var w := PackedFloat32Array()
	for q: Array in POINTS:
		c.append(Vector3(q[0], q[1], q[2]))
		w.append(1.0 if q.size() > 3 else 0.0)
	for i in n:
		var a := c[posmod(i - 1, n)]
		var b := c[i]
		var d := c[(i + 1) % n]
		var e := c[(i + 2) % n]
		for k in PER:
			var t := float(k) / PER
			var u := Vector4(pow(1.0 - t, 3.0), 3.0 * t * t * t - 6.0 * t * t + 4.0, -3.0 * t * t * t + 3.0 * t * t + 3.0 * t + 1.0, t * t * t) / 6.0
			raw.append(a * u.x + b * u.y + d * u.z + e * u.w)
			weight.append(w[posmod(i - 1, n)] * u.x + w[i] * u.y + w[(i + 1) % n] * u.z + w[(i + 2) % n] * u.w)
	# eşit aralıklı örnekler
	var m := raw.size()
	var cum := PackedFloat32Array([0.0])
	for i in m:
		cum.append(cum[i] + raw[i].distance_to(raw[(i + 1) % m]))
	length = cum[m]
	var cnt := roundi(length / STEP)
	ds = length / cnt
	var loop := PackedFloat32Array()
	var j := 0
	for i in cnt:
		var s := i * ds
		while cum[j + 1] < s:
			j += 1
		var f := (s - cum[j]) / (cum[j + 1] - cum[j])
		pos.append(raw[j].lerp(raw[(j + 1) % m], f))
		loop.append(clampf(lerpf(weight[j], weight[(j + 1) % m], f), 0.0, 1.0))
	var best := 0
	for i in cnt:
		tan.append((pos[(i + 1) % cnt] - pos[posmod(i - 1, cnt)]).normalized())
		bend.append((pos[(i + 1) % cnt] - pos[i] * 2.0 + pos[posmod(i - 1, cnt)]) / (ds * ds))
		if pos[i].y > pos[best].y:
			best = i
		if loop[i] > 0.5:
			loop_s = Vector2(i * ds if loop_s == Vector2.ZERO else loop_s.x, i * ds)
	bend = _smooth(bend, 3, 1.0)
	top_s = best * ds
	for i in range(cnt - 1, best, -1):   # dönüş düzlüğünde x = -14'ün solu
		if pos[i].z < -52.0 and pos[i].x > -14.0:
			brake_s = i * ds
			break
	# beklenen hız: istasyondan bir tur
	speed.resize(cnt)
	var v := 0.5
	for i in cnt:
		var s := fposmod(STOP + i * ds, length)
		v = maxf(advance(s, v, ds / maxf(v, 0.5), false), 0.5)
		speed[int(s / ds) % cnt] = v
	for i in cnt:
		var a := bend[i] * speed[i] * speed[i]
		var flat := Vector3(a.x, 0.0, a.z)
		var u := Vector3.UP * G + flat.lerp(a, loop[i])
		up.append(u.slide(tan[i]).normalized())
	up = _smooth(up, 12, 2.0)
	for i in cnt:
		up[i] = up[i].slide(tan[i]).normalized()


static func _smooth(a: PackedVector3Array, times: int, mid: float) -> PackedVector3Array:
	var n := a.size()
	for t in times:
		var b := a.duplicate()
		for i in n:
			b[i] = (a[posmod(i - 1, n)] + a[i] * mid + a[(i + 1) % n]) / (2.0 + mid)
		a = b
	return a


## Trenin dt sonraki hızı. s: trenin ortası. home: istasyonda duracak mı (değilse yalnızca yavaşlar).
static func advance(s: float, v: float, dt: float, home := true) -> float:
	var sl := 0.0
	for o in TRAIN:
		sl += tan[int(fposmod(s + o, length) / ds) % tan.size()].y
	v += (-G * sl / TRAIN.size() - MU * G - DRAG * v * v) * dt
	if s < CHAIN0:
		v = move_toward(v, KICK, 4.0 * dt) if s >= STOP - 0.01 else _brake(v, STOP - s, dt, home)
	elif s < top_s:
		v = maxf(v, LIFT)
	elif s > brake_s:
		v = _brake(v, length + STOP - s, dt, home)
	return maxf(v, 0.0)


static func _brake(v: float, left: float, dt: float, home: bool) -> float:
	var want := BRAKE_V
	if home:
		want = clampf(sqrt(maxf(2.0 * 2.2 * left, 0.0)), 0.7, BRAKE_V)
	return maxf(v - 8.0 * dt, want) if v > want else want


static func _i(s: float) -> Vector2:
	var u := fposmod(s, length) / ds
	return Vector2(floorf(u), u - floorf(u))


static func point(s: float) -> Vector3:
	var k := _i(s)
	var n := pos.size()
	return pos[int(k.x) % n].lerp(pos[(int(k.x) + 1) % n], k.y)


## Rayın çatısı: +Z gidiş yönü, +Y rayın yukarısı.
static func at(s: float) -> Transform3D:
	var k := _i(s)
	var n := pos.size()
	var a := int(k.x) % n
	var b := (a + 1) % n
	var f := tan[a].lerp(tan[b], k.y).normalized()
	var u := up[a].lerp(up[b], k.y).slide(f).normalized()
	return Transform3D(Basis(u.cross(f), u, f), pos[a].lerp(pos[b], k.y))


## Oturanın duyduğu kuvvet (g): x yana, y koltuğa doğru. Durunca (0, 1).
static func felt(s: float, v: float) -> Vector2:
	var x := at(s)
	var f := bend[int(_i(s).x) % bend.size()] * v * v + Vector3.UP * G
	return Vector2(f.dot(x.basis.x), f.dot(x.basis.y)) / G


# ---------------------------------------------------------------- görüntü

class Build:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()

	## Rayı izleyen boru: at_ rayın çatısındaki yeri (x, y).
	func rail(at_: Vector2, r: float, sides: int, col: Color, from: float, to: float, step: float) -> void:
		var rings := maxi(ceili((to - from) / step), 1)
		var base := v.size()
		for i in rings + 1:
			var x := CoasterTrack.at(from + (to - from) * i / rings)
			for k in sides:
				var a := TAU * k / sides
				var d := x.basis.x * cos(a) + x.basis.y * sin(a)
				v.append(x * Vector3(at_.x, at_.y, 0) + d * r)
				n.append(d)
				c.append(col)
		for i in rings:
			for k in sides:
				var a := base + i * sides + k
				var b := base + i * sides + (k + 1) % sides
				ix.append_array([a, a + sides, b, b, a + sides, b + sides])

	func beam(a: Vector3, b: Vector3, t: float, col: Color) -> void:
		var d := (b - a).normalized()
		var p := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var q := d.cross(p)
		for s: Vector3 in [p, q, -p, -q]:
			var o := s.cross(d) * t * 0.5
			var base := v.size()
			for e: Vector3 in [a - o, a + o, b + o, b - o]:
				v.append(e + s * t * 0.5)
				n.append(s)
				c.append(col)
			ix.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

	func mesh() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = ix
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m


## Ray ve direkleri tek ağ örgüsüdür.
static func build_mesh() -> ArrayMesh:
	setup()
	var b := Build.new()
	for s: float in [-1.0, 1.0]:
		b.rail(Vector2(s * 0.55, -0.05), 0.075, 5, CREAM, 0.0, length, 1.0)
	b.rail(Vector2(0, -0.62), 0.2, 6, RED, 0.0, length, 1.0)
	var k := 0.0
	while k < length:
		var x := at(k)
		var mid := x * Vector3(0, -0.5, 0)
		var l := x * Vector3(-0.55, -0.08, 0)
		var r := x * Vector3(0.55, -0.08, 0)
		b.beam(mid, l, 0.09, RED)
		b.beam(mid, r, 0.09, RED)
		b.beam(l, r, 0.07, RED)
		k += 1.5
	b.rail(Vector2(0, -0.1), 0.06, 4, DARK, CHAIN0, top_s, 2.0)          # zincir yatağı
	# zincirli rampanın yanında yürüme yolu
	for y: float in [-0.15, 0.85]:
		b.rail(Vector2(1.75 if y > 0.0 else 1.4, y), 0.04, 4, TEAL, CHAIN0 + 6.0, top_s, 2.0)
	k = CHAIN0 + 6.0
	while k < top_s:
		var x := at(k)
		b.beam(x * Vector3(0.6, -0.2, 0), x * Vector3(1.8, -0.2, 0), 0.16, CREAM)
		b.beam(x * Vector3(1.75, -0.15, 0), x * Vector3(1.75, 0.85, 0), 0.045, TEAL)
		k += 1.0
	for p: Array in supports():
		var top: Vector3 = p[0]
		var foot: Vector3 = p[1]
		b.beam(foot, foot + Vector3(0, 0.35, 0), 0.9, Color(0.55, 0.54, 0.51))
		b.beam(foot, Vector3(foot.x, top.y, foot.z), 0.3 if top.y > 12.0 else 0.24, CREAM)
		if Vector2(top.x - foot.x, top.z - foot.z).length() > 0.1:
			b.beam(Vector3(foot.x, top.y - 0.6, foot.z), top, 0.2, CREAM)
			b.beam(Vector3(foot.x, top.y, foot.z), top, 0.16, CREAM)
		if top.y > 9.0:   # yan payanda
			var side := Vector3(tan[0].x, 0, 0)
			b.beam(foot + side * minf(top.y * 0.2, 4.0), Vector3(foot.x, top.y * 0.72, foot.z), 0.17, CREAM)
	return b.mesh()


## Direkler: [rayın altındaki bağlantı, ayağı]. Trenin geçtiği hacme girmeyenler seçilir.
static func supports() -> Array:
	setup()
	var out := []
	var s := 3.0
	while s < length:
		var x := at(s)
		var top := x * Vector3(0, -0.78, 0)
		s += 8.0 if x.origin.y > 4.0 else 6.0
		if top.y < 0.4 or x.basis.y.y < -0.75:
			continue
		var side := Vector3(x.basis.z.z, 0, -x.basis.z.x).normalized()
		for o: float in [0.0, 1.9, -1.9, 2.8, -2.8, 4.0, -4.0]:
			var foot := Vector3(top.x, 0, top.z) + side * o
			if clear(foot, top.y, s - (8.0 if x.origin.y > 4.0 else 6.0)):
				out.append([top, foot])
				break
	return out


## foot'tan y yüksekliğine çıkan dikme trene (yarı eni 1,1 m, üstü 2,3 m) değmiyor mu?
static func clear(foot: Vector3, y: float, own: float) -> bool:
	for i in range(0, pos.size(), 2):
		var p := pos[i]
		if absf(p.x - foot.x) > 4.0 or absf(p.z - foot.z) > 4.0:
			continue
		var far := absf(fposmod(i * ds - own + length * 0.5, length) - length * 0.5)
		for h: float in [-0.7, 0.4, 1.4, 2.3]:   # trenin gövdesi boyunca
			var q := p + up[i] * h
			if q.y < y + (0.3 if far > 3.0 else -0.35) and Vector2(q.x - foot.x, q.z - foot.z).length() < (1.45 if h > -0.5 else 0.6) and far > 1.2:
				return false
	return true
