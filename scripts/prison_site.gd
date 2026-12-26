class_name PrisonSite
extends HeistSite
## Kayalık Cezaevi: Boğaz'ın kuzeyindeki ada. Ada, surlar, binaların kabuğu ve kuleler City ile birlikte bir kez
## kurulur (build_isle); koğuş, yemekhane, atölye eşyaları, ışıklar ve projektörler oyuncu yaklaşınca (make).
## Kroki harfleri (bir hücre 1.5 m):
##   W sur   # bina duvarı   G ana kapı   P parmaklık (arkası görünür)   K oyuncunun hücre kapısı   D kapı boşluğu
##   c oyuncunun hücresi   b öteki hücreler   . serbest iç mekân   r yasak oda   , bahçe   ; yasak dış alan
##   x eşya (üstünden görülür)   k raf, makine (görüşü keser)   F surun yıkık yerindeki tel çit (arkası görünür)

const CENTER := Vector3(1560.0, 0.0, -190.0)
const TOP := 2.6                     # adanın düz tepesi
const HALF := Vector2(34.0, 27.0)    # düzlüğün yarı ölçüleri
const NAME := "Kayalık Cezaevi"
const PDIR := "res://assets/models/cezaevi/"
const WALL_H := 5.6
const ROWS := [
	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
	"W;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;W",
	"W;;;;;;;;;########################;W",
	"W;#######;#bbb#bbb#bbb#bbbb#xxccx#;W",
	"W;#xrrxr#;#bbb#bbb#bbb#bbbb#ccccc#;W",
	"W;#rrrrr#;#bbb#bbb#bbb#bbbb#ccccc#;W",
	"W;#rrrrr#;#PPP#PPP#PPP#PPPP#PPKPP#;W",
	"W;#xrrrr#;#......................#;W",
	"W;#rrrrr#;#......................#;W",
	"W;###D###;#......................#;W",
	"W;;;;;;;;;##########D####D########;W",
	"W;;;;;;;;;#..xx.......#rrrrrkkkkk#;F",
	"W;;;;;;;;;#...........#rrrrrrrrrr#;F",
	"W;;;;;;;;;#.xx.xx.xx..#rkkrrrrrrr#;F",
	"W;;;;;;;;;#...........#rrrrrrrrxr#;W",
	"W;;;;;;;;;#.xx....xx..#rkkrrrrrrr#;W",
	"W;;;;;;;;;#####DD############D####;W",
	"W;;;;;,,,,,,,,,,,,,,,,,,,;;;;;;;;;;W",
	"G;;;;;,,,,,,,,,,,,,,,,,,,;########;W",
	"G;;;;;,,,,,,,,,,,,,,,,,,,;#rrrrkk#;W",
	"W;;;;;,,x,x,,,,,,,,,,,,,,;Drrrrrr#;W",
	"W;;;;;,,,,,,,,,,,,,,,,,,,;#rrrrrr#;W",
	"W;;;;;,,,,,,,,,,,,,,,,,,,;#kkrxxr#;W",
	"W;;;;;;;;;;;;;;;;;;;;;;;;;########;W",
	"W;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;W",
	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
]
## Çatılar: hücre dikdörtgenleri (idare, koğuş ve yemekhane, atölye).
const ROOFS := [Rect2i(2, 3, 7, 7), Rect2i(10, 2, 24, 15), Rect2i(26, 18, 8, 6)]
const WALL_COL := Color(0.68, 0.66, 0.6)
const BLOCK_COL := Color(0.79, 0.76, 0.67)
const BAND := Color(0.24, 0.4, 0.42)
const TOWERS := [Vector2i(0, 0), Vector2i(35, 0), Vector2i(35, 25), Vector2i(0, 25)]
# iş yerleri (hücre)
const BUNK := Vector2i(29, 4)
const POSTER := Vector2i(32, 5)
const CELL := Vector2i(30, 5)
const FRONT := Vector2i(30, 7)       # hücre kapısının önü
const SPOON := Vector2i(14, 12)
const BASKET := Vector2i(31, 14)
const BENCH := Vector2i(30, 21)
const PANEL := Vector2i(6, 5)
const LOCKER := Vector2i(4, 7)
const SOIL := Vector2i(17, 21)
const ROPE := Vector2i(20, 24)
const FENCE := Vector2i(34, 12)      # çitin kesilecek yerinin önü
const FENCE_H := 4.4
const GATE := Vector2i(1, 18)
const ROUTES := [
	[Vector2i(12, 8), Vector2i(31, 8)],
	[Vector2i(7, 18), Vector2i(23, 18), Vector2i(23, 22), Vector2i(7, 22)],
	[Vector2i(20, 8), Vector2i(20, 12), Vector2i(12, 12), Vector2i(16, 15), Vector2i(20, 12), Vector2i(25, 9), Vector2i(26, 12), Vector2i(32, 12), Vector2i(29, 15), Vector2i(26, 12), Vector2i(25, 9)],
	[Vector2i(1, 24), Vector2i(1, 1), Vector2i(34, 1), Vector2i(34, 24)],
	[Vector2i(3, 20)],
]
const LIT := [Vector2i(30, 4), Vector2i(14, 8), Vector2i(21, 8), Vector2i(28, 8), Vector2i(14, 13), Vector2i(19, 13), Vector2i(25, 13), Vector2i(30, 13), Vector2i(5, 6), Vector2i(29, 20)]
const BEAM_R := 3.0
## İskeledeki ve gizli koydaki tekne (Sea.MOORINGS düzeninde).
const BERTHS := [Vector3(1508.0 - City.SEA_X, 0, -177.8 - Marina.Z), Vector3(1607.0 - City.SEA_X, 0, -198.75 - Marina.Z)]

var door_open := true
var gate_open := false
var fence_cut := false
var hole: Node3D                    # tünelin ağzı (hazır olunca)
var poster: Node3D
var uniform: Node3D                 # sepetteki üniformalar
var rope_coil: Node3D               # tezgâhtaki ip
var cutter: Node3D                  # dolabın kapağındaki tel makası
var rope: Node3D                    # sura asılan ip
var beams: Array[Dictionary] = []   # {head, light, disc, cone, at}: projektörler
var dark := 0.0                     # elektrik kesik (sn)
var night := false
var _door: Node3D
var _cell_shape: CollisionShape3D
var _gate: Node3D
var _gate_shape: CollisionShape3D
var _lever: Node3D
var _lamps: Array[OmniLight3D] = []
var _tubes: Array[MeshInstance3D] = []
static var _off: StandardMaterial3D
static var gate_box: CollisionShape3D       # ada kurulurken konan kapı: içerisi yokken de kapalı
static var fence_box: CollisionShape3D      # çitin kesilen parçası ve menteşesi
static var fence_flap: Node3D


static func corner() -> Vector3:
	return Vector3(CENTER.x - ROWS[0].length() * C * 0.5, TOP, CENTER.z - ROWS.size() * C * 0.5)


static func spot(c: Vector2i) -> Vector3:
	return corner() + Vector3((c.x + 0.5) * C, 0.0, (c.y + 0.5) * C)


## Adanın yüksekliği (açıkta -3): düz tepe, çevresi her yandan yürünebilen yamaç.
static func land_y(x: float, z: float) -> float:
	var d := Vector2(x - CENTER.x, z - CENTER.z)
	if absf(d.x) > HALF.x * 1.6 or absf(d.y) > HALF.y * 1.6:
		return -3.0
	var a := atan2(d.y, d.x)
	var u := pow(absf(d.x) / HALF.x, 4.0) + pow(absf(d.y) / HALF.y, 4.0)
	var r := pow(u, 0.25) / (1.0 + 0.03 * sin(a * 5.0 + 0.7) + 0.02 * sin(a * 9.0))
	if r <= 1.0:
		return TOP
	return maxf(TOP - 13.0 * (r - 1.0) + 0.35 * sin(x * 0.9) * cos(z * 0.8) * clampf((r - 1.0) * 6.0, 0.0, 1.0), -3.0)


## Verilen yönde (merkezden) kıyının uzaklığı: zeminin y'ye indiği yer.
static func shore(from: Vector3, dir: Vector3, y: float) -> Vector3:
	var p := from
	while land_y(p.x, p.z) > y:
		p += dir * 0.25
	return p


## Nokta surların içinde mi?
static func within(p: Vector3, margin := 0.0) -> bool:
	var q := p - corner()
	return q.x > C + margin and q.z > C + margin and q.x < (ROWS[0].length() - 1) * C - margin and q.z < (ROWS.size() - 1) * C - margin and q.y > -2.0 and q.y < 14.0


static func dock() -> Vector3:
	var z := spot(GATE).z + C * 0.5
	var s := shore(Vector3(CENTER.x - HALF.x * 0.8, 0, z), Vector3.LEFT, Marina.DECK_Y)
	return Vector3(s.x, Marina.DECK_Y, z)


## Tünelin çıktığı doğu koyu.
static func cove() -> Vector3:
	var z := spot(POSTER).z
	var s := shore(Vector3(CENTER.x + HALF.x * 0.8, 0, z), Vector3.RIGHT, 1.3)
	return Vector3(s.x, land_y(s.x, z), z)


# ---------------------------------------------------------------- sabit yapı (City.generate)

## Aynı harften hücreleri uzun dikdörtgenlerde toplar.
static func rects(chars: String) -> Array[Rect2i]:
	var todo := {}
	for y in ROWS.size():
		for x in (ROWS[y] as String).length():
			if chars.contains((ROWS[y] as String)[x]):
				todo[Vector2i(x, y)] = true
	var out: Array[Rect2i] = []
	for y in ROWS.size():
		for x in (ROWS[y] as String).length():
			var c := Vector2i(x, y)
			if not todo.has(c):
				continue
			var n := Vector2i(1, 1)
			while todo.has(c + Vector2i(n.x, 0)) and n.x < 9:
				n.x += 1
			if n.x == 1:
				while todo.has(c + Vector2i(0, n.y)) and n.y < 9:
					n.y += 1
			for j in n.y:
				for i in n.x:
					todo.erase(c + Vector2i(i, j))
			out.append(Rect2i(c, n))
	return out


static func _mid(r: Rect2i, y: float) -> Vector3:
	return corner() + Vector3((r.position.x + r.size.x * 0.5) * C, y, (r.position.y + r.size.y * 0.5) * C)


static func build_isle(c: City, body: StaticBody3D) -> void:
	_ground(c, body)
	var o := corner()
	# surlar: üstte parapet ve dikenli tel
	for r in rects("W"):
		var sz := Vector3(r.size.x * C, WALL_H + 1.5, r.size.y * C)
		var along := r.size.x > 1
		var th := Vector3(sz.x, sz.y, 0.9) if along else Vector3(0.9, sz.y, sz.z)
		c._box(_mid(r, sz.y * 0.5 - 1.5), th, WALL_COL, null, 0.0, 0.0)
		c._col_box(body, _mid(r, sz.y * 0.5 - 1.5), sz)
		c._box(_mid(r, WALL_H + 0.1), th + Vector3(0.3, 0.22 - th.y, 0.3), WALL_COL.darkened(0.2), null, 0.0, 700.0)
		c._box(_mid(r, 0.45), th + Vector3(0.08, 0.9 - th.y, 0.08), WALL_COL.darkened(0.28), null, 0.0, 400.0)
		for h: float in [0.45, 0.7]:
			c._box(_mid(r, WALL_H + h), Vector3(sz.x, 0.03, 0.03) if along else Vector3(0.03, 0.03, sz.z), Color(0.7, 0.72, 0.74), null, 0.0, 160.0)
		var n := 4
		for k in n:
			var u := (k + 0.5) / n - 0.5
			c._box(_mid(r, WALL_H + 0.45) + (Vector3(u * sz.x, 0, 0) if along else Vector3(0, 0, u * sz.z)), Vector3(0.05, 0.6, 0.05), Color(0.5, 0.52, 0.55), null, 0.0, 160.0)
	# binaların kabuğu: içeriden çizilen duvarların biraz gerisinde
	for r in rects("#"):
		var sz := Vector3(r.size.x * C, H, r.size.y * C)
		c._box(_mid(r, H * 0.5), sz - Vector3(0.06, 0, 0.06), BLOCK_COL, null, 0.0, 0.0)
		c._col_box(body, _mid(r, H * 0.5), sz)
	for r: Rect2i in ROOFS:
		c._box(_mid(r, H + 0.2), Vector3(r.size.x * C + 0.5, 0.4, r.size.y * C + 0.5), Color(0.44, 0.45, 0.45), body, 0.0, 0.0)
		c._box(_mid(r, H + 0.5), Vector3(r.size.x * C - 1.2, 0.24, r.size.y * C - 1.2), Color(0.36, 0.37, 0.38), null, 0.0, 500.0)
		var sz := Vector2(r.size) * C
		for s: float in [-1.0, 1.0]:  # dış cephede parmaklıklı küçük pencereler
			for k in int(sz.x / 3.0):
				var w := _mid(r, 2.55) + Vector3(-sz.x * 0.5 + 1.5 + k * 3.0, 0, s * (sz.y * 0.5 + 0.02))
				c._box(w, Vector3(1.0, 0.55, 0.06), Color(0.13, 0.16, 0.19), null, 0.0, 420.0)
				for b in 4:
					c._box(w + Vector3(-0.36 + b * 0.24, 0, s * 0.04), Vector3(0.04, 0.58, 0.04), Color(0.55, 0.57, 0.6), null, 0.0, 110.0)
	for k in 3:
		c._box(_mid(ROOFS[1], H + 1.0) + Vector3(-11.0 + k * 11.0, 0, 3.0), Vector3(2.2, 0.9, 1.6), Color(0.62, 0.63, 0.64), null, 0.0, 350.0)
	# bahçe: beton zemin ve saha çizgisi
	var g := Rect2i(1, 1, 34, 24)
	c._box(_mid(g, 0.015), Vector3(g.size.x * C, 0.03, g.size.y * C), Color(0.5, 0.49, 0.46), null, 0.0, 0.0)
	var y := Rect2i(6, 17, 19, 6)
	c._box(_mid(y, 0.03), Vector3(y.size.x * C, 0.02, y.size.y * C), Color(0.6, 0.55, 0.45), null, 0.0, 500.0)
	for e: Array in [[Vector3(0, 0, -y.size.y * C * 0.5), Vector3(y.size.x * C, 0.014, 0.16)], [Vector3(0, 0, y.size.y * C * 0.5), Vector3(y.size.x * C, 0.014, 0.16)],
			[Vector3(-y.size.x * C * 0.5, 0, 0), Vector3(0.16, 0.014, y.size.y * C)], [Vector3(y.size.x * C * 0.5, 0, 0), Vector3(0.16, 0.014, y.size.y * C)]]:
		c._box(_mid(y, 0.045) + e[0], e[1], Color(0.95, 0.72, 0.15), null, 0.0, 260.0)
	# kuleler
	for t: Vector2i in TOWERS:
		var p := tower(t)
		var n := HeistSite.spawn("kule", Color.WHITE, PDIR)
		n.position = p
		n.rotation.y = atan2(CENTER.x - p.x, CENTER.z - p.z)
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = 1100.0
		c.add_child(n)
		c._col_box(body, p + Vector3(0, 3.3, 0), Vector3(3.0, 9.6, 3.0), n.rotation.y)
		c._col_box(body, p + Vector3(0, 7.9, 0), Vector3(4.6, 2.6, 4.6), n.rotation.y)
	# ana kapı: iki direk, kiriş ve tabela
	var gz := spot(GATE).z + C * 0.5
	for s: float in [-1.0, 1.0]:
		c._box(Vector3(o.x + C * 0.5, TOP + 3.0, gz + s * 1.95), Vector3(1.7, 6.0, 0.9), WALL_COL.darkened(0.35), body, 0.0, 700.0)
	c._box(Vector3(o.x + C * 0.5, TOP + 5.3, gz), Vector3(1.8, 1.6, 4.8), WALL_COL.darkened(0.35), body, 0.0, 700.0)
	Marina._label(c, "KAYALIK CEZAEVİ", Vector3(o.x - 0.2, TOP + 5.3, gz), -PI * 0.5, 120, Color(1.0, 0.95, 0.82))
	var gs := CollisionShape3D.new()
	var gb := BoxShape3D.new()
	gb.size = Vector3(0.5, 4.5, C * 2.0)
	gs.shape = gb
	gs.position = Vector3(o.x + C * 0.5, TOP + 2.2, gz)
	body.add_child(gs)
	gate_box = gs
	_fence(c, body)
	# iskele, yol ve lambalar
	var d := dock()
	Marina._deck(c, body, Vector3(d.x - 6.5, 0, d.z), Vector2(15.0, 3.0))
	for u: float in [1.0, 6.0, 11.0, 13.6]:
		for s: float in [-1.0, 1.0]:
			Marina._pile(c, d.x - u, d.z + s * 1.42)
	Marina._lamp(c, Vector3(d.x - 13.0, Marina.DECK_Y, d.z - 1.2))
	var x := d.x
	while x < o.x - 0.5:
		var h := land_y(x + 1.0, d.z)
		c._box(Vector3(x + 1.0, h + 0.02, d.z), Vector3(2.1, 0.1, 2.6), Color(0.55, 0.53, 0.48), null, 0.0, 300.0)
		x += 2.0
	for e: Vector3 in [Vector3(-3.0, 0, 4.6), Vector3(-3.0, 0, -4.6)]:
		_post(c, Vector3(o.x, 0, d.z) + e)
	for q: Vector2i in [Vector2i(4, 14), Vector2i(12, 23), Vector2i(23, 23)]:
		_post(c, spot(q))
	# koy: eski tahta iskele
	var v := cove()
	var e := shore(v, Vector3.RIGHT, Marina.DECK_Y - 0.1)
	Marina._deck(c, body, Vector3(e.x + 5.0, 0, v.z), Vector2(11.4, 1.6))
	for u: float in [1.0, 5.4, 10.4]:
		Marina._pile(c, e.x + u, v.z - 0.8, 0.8)
	var hole_ := HeistSite.spawn("tunel", Color.WHITE, PDIR)
	hole_.transform = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -0.5), v + Vector3(-1.6, 0.25, 0))
	for mi: MeshInstance3D in hole_.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 160.0
	c.add_child(hole_)
	_rocks(c, body)
	# harita izi
	var flat := Vector2(CENTER.x, CENTER.z)
	c.sea_rects.append([Rect2(flat - HALF * 1.08, HALF * 2.16), Color(0.55, 0.53, 0.46)])
	c.sea_rects.append([Rect2(o.x, o.z, ROWS[0].length() * C, ROWS.size() * C), Color(0.4, 0.41, 0.42)])
	for r: Rect2i in ROOFS:
		c.sea_rects.append([Rect2(o.x + r.position.x * C, o.z + r.position.y * C, r.size.x * C, r.size.y * C), Color(0.68, 0.64, 0.55)])


## Doğu surunun yıkık yeri: tel örgü, direkler, üstünde dikenli tel. Ortadaki parça kesilince menteşeden açılır.
static func _fence(c: City, body: StaticBody3D) -> void:
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	img.fill(Color(0.62, 0.64, 0.65, 0.0))
	for i in 64:
		for w in 5:
			for q: int in [(i + w) % 64, posmod(-i + w, 64)]:
				img.set_pixel(i, q, Color(0.62, 0.64, 0.65, 1.0))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.uv1_scale = Vector3(7.0, 20.0, 1.0)
	m.metallic = 0.4
	m.roughness = 0.5
	var steel := Color(0.45, 0.47, 0.48)
	for k in 3:
		var p := spot(Vector2i(ROWS[0].length() - 1, FENCE.y - 1 + k))
		var hinge := Node3D.new()
		hinge.position = p + Vector3(0, FENCE_H * 0.5, -C * 0.5)
		c.add_child(hinge)
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(C, FENCE_H)
		qm.material = m
		mi.mesh = qm
		mi.position = Vector3(0, 0, C * 0.5)
		mi.rotation.y = PI * 0.5
		mi.visibility_range_end = 420.0
		hinge.add_child(mi)
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(C, WALL_H, C)  # sur kadar kalın: yaslanan dışarı çıkmış sayılmasın
		cs.shape = b
		cs.position = p + Vector3(0, WALL_H * 0.5, 0)
		body.add_child(cs)
		if k == 1:
			fence_box = cs
			fence_flap = hinge
	var mid := spot(Vector2i(ROWS[0].length() - 1, FENCE.y))
	for k in 4:
		c._box(mid + Vector3(0, FENCE_H * 0.5 + 0.15, (k - 1.5) * C), Vector3(0.1, FENCE_H + 0.3, 0.1), steel, null, 0.0, 300.0)
	c._box(mid + Vector3(0, FENCE_H, 0), Vector3(0.07, 0.07, C * 3.0), steel, null, 0.0, 300.0)
	for h: float in [0.15, 0.3]:
		c._box(mid + Vector3(0, FENCE_H + h, 0), Vector3(0.03, 0.03, C * 3.0), Color(0.7, 0.72, 0.74), null, 0.0, 160.0)


static func tower(t: Vector2i) -> Vector3:
	var p := spot(t)
	return p + Vector3(signf(p.x - CENTER.x), 0, signf(p.z - CENTER.z)) * 1.3


static func _post(c: City, p: Vector3) -> void:
	p.y = land_y(p.x, p.z)
	c._box(p + Vector3(0, 2.6, 0), Vector3(0.14, 5.2, 0.14), Color(0.3, 0.32, 0.34), null, 0.0, 420.0)
	c._box(p + Vector3(0, 5.25, 0), Vector3(0.7, 0.16, 0.4), Color(0.3, 0.32, 0.34), null, 0.0, 420.0)
	c.lamp_positions.append(p + Vector3(0, 5.0, 0))


static func _ground(c: City, body: StaticBody3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var ext := HALF * 1.5
	var n := Vector2i(44, 36)
	var pts: Array = []
	for a in n.x + 1:
		var row := PackedVector3Array()
		for b in n.y + 1:
			var x := CENTER.x - ext.x + ext.x * 2.0 * a / n.x
			var z := CENTER.z - ext.y + ext.y * 2.0 * b / n.y
			row.append(Vector3(x, land_y(x, z), z))
		pts.append(row)
	for a in n.x:
		for b in n.y:
			var q: Array[Vector3] = [pts[a][b], pts[a + 1][b], pts[a + 1][b + 1], pts[a][b + 1]]
			if maxf(maxf(q[0].y, q[1].y), maxf(q[2].y, q[3].y)) < -1.9:
				continue
			for t: Array in ([[0, 1, 2], [0, 2, 3]] if (a + b) % 2 == 0 else [[0, 1, 3], [1, 2, 3]]):
				var y := (q[t[0]].y + q[t[1]].y + q[t[2]].y) / 3.0
				var k := fposmod(sin(a * 12.9 + b * 78.2 + int(t[0]) * 3.1) * 43758.5, 1.0)
				var col := Color(0.42, 0.45, 0.3) if y > TOP - 0.2 else (Color(0.53, 0.51, 0.47) if y > 0.3 else Color(0.36, 0.35, 0.33))
				st.set_color(col.darkened(k * 0.14))
				st.set_normal((q[t[2]] - q[t[0]]).cross(q[t[1]] - q[t[0]]).normalized())
				for v: int in t:
					st.add_vertex(q[v])
	var mesh := st.commit()
	mesh.surface_set_material(0, Lands.ground_mat())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	c.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)


static func _rocks(c: City, body: StaticBody3D) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 1908
	var d := dock()
	var v := cove()
	for k in 90:
		var a := r.randf() * TAU
		var p := CENTER + Vector3(cos(a) * HALF.x, 0, sin(a) * HALF.y) * r.randf_range(1.12, 1.5)
		var y := land_y(p.x, p.z)
		if y < -1.6 or y > 2.2 or (absf(p.z - d.z) < 6.0 and p.x < CENTER.x) or (absf(p.z - v.z) < 4.5 and p.x > CENTER.x):
			continue
		var s := r.randf_range(0.7, 2.4)
		var size := Vector3(s, s * 0.8, s * 1.15)
		var yaw := r.randf() * 6.0
		c._inst(c._box_mesh, Transform3D(Basis.from_euler(Vector3(r.randf() * 0.7, yaw, r.randf() * 0.7)) * Basis.from_scale(size), Vector3(p.x, y, p.z)), Color(0.5, 0.48, 0.44).darkened(r.randf() * 0.25), 500.0)
		if s > 1.5:
			c._col_box(body, Vector3(p.x, y - 0.1, p.z), size * 0.8, yaw)


# ---------------------------------------------------------------- içerisi

func make(is_night: bool) -> void:
	data = {"duvar": BLOCK_COL.lightened(0.12), "bant": BAND, "zemin": [Color(0.58, 0.57, 0.53), Color(0.53, 0.52, 0.49)]}
	rows = ROWS
	size = Vector2i((rows[0] as String).length(), rows.size())
	base = corner()
	position = base
	walk_stop = "W#GPbxkF"
	sight_stop = "W#Gk"
	night = is_night
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_body = StaticBody3D.new()
	add_child(_body)
	_grid.region = Rect2i(Vector2i.ZERO, size)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for y in size.y:
		for x in size.x:
			if walk_stop.contains(at(Vector2i(x, y))):
				_grid.set_point_solid(Vector2i(x, y))
	_inner_walls()
	_inner_floors()
	_inner_props()
	_lights()
	_doors()


func _inner_walls() -> void:
	for r in rects("#"):
		var sz := Vector3(r.size.x * C, H, r.size.y * C)
		var mid := _mid(r, H * 0.5) - base
		_box(mid, sz, data.duvar)
		_box(Vector3(mid.x, 0.55, mid.z), Vector3(sz.x + 0.04, 1.1, sz.z + 0.04), data.bant)
	for y in size.y:
		for x in size.x:
			var c := Vector2i(x, y)
			match at(c):
				"D":
					var ax := "#D".contains(at(c + Vector2i(1, 0))) and "#D".contains(at(c + Vector2i(-1, 0)))
					var p := local_of(c)
					var lin := Vector3(C, H - 2.5, C)
					_box(p + Vector3(0, 2.5 + lin.y * 0.5, 0), lin, data.duvar)
					_shape(p + Vector3(0, 2.5 + lin.y * 0.5, 0), lin)
					for s: float in [-1.0, 1.0]:
						if at(c + (Vector2i(int(s), 0) if ax else Vector2i(0, int(s)))) == "#":
							_box(p + (Vector3(s * 0.7, 1.25, 0) if ax else Vector3(0, 1.25, s * 0.7)), Vector3(0.1, 2.5, C + 0.06) if ax else Vector3(C + 0.06, 2.5, 0.1), BAND.darkened(0.3))
				"P":
					_bars(c)
	# parmaklıkların üstü
	for q: Array in [[11, 3], [15, 3], [19, 3], [23, 4], [28, 5]]:
		var w: float = q[1] * C
		_box(Vector3(q[0] * C + w * 0.5, 2.66 + (H - 2.66) * 0.5, 6.5 * C), Vector3(w, H - 2.66, 0.3), data.duvar)


func _bars(c: Vector2i) -> Node3D:
	var n := HeistSite.spawn("parmaklik", Color.WHITE, PDIR)
	n.position = local_of(c)
	add_child(n)
	_shape(local_of(c) + Vector3(0, H * 0.5, 0), Vector3(C, H, 0.3))
	return n


## Zemin ve tavan karoları (6 x 6'lık parçalar), yalnızca çatı altında.
func _inner_floors() -> void:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.7
	for r: Rect2i in ROOFS:
		for by in range(r.position.y, r.end.y, 6):
			for bx in range(r.position.x, r.end.x, 6):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				for y in range(by, mini(by + 6, r.end.y)):
					for x in range(bx, mini(bx + 6, r.end.x)):
						if at(Vector2i(x, y)) == "#":
							continue
						_quad(st, x, y, 0.04, data.zemin[(x + y) % 2], true)
						_quad(st, x, y, H - 0.01, Color(0.84, 0.83, 0.79), false)
				var mi := MeshInstance3D.new()
				mi.mesh = st.commit()
				if mi.mesh.get_surface_count() == 0:
					mi.free()
					continue
				mi.material_override = m
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)


func _put(name: String, p: Vector3, yaw: float, box := Vector3.ZERO, dir := PDIR, wall := Color.WHITE) -> Node3D:
	var n := HeistSite.spawn(name, wall, dir)
	n.position = p + Vector3(0, 0.03, 0)
	n.rotation.y = yaw
	add_child(n)
	if box != Vector3.ZERO:
		var cs := _shape(p + Vector3(0, box.y * 0.5, 0), box)
		cs.rotation.y = yaw
	return n


func _inner_props() -> void:
	var u := func(x: float, y: float) -> Vector3: return Vector3(x * C, 0.0, y * C)
	var bed := Vector3(2.1, 1.85, 0.95)  # kamera iki yatağın arasına girmesin
	_put("ranza", u.call(28.85, 3.42), 0.0, bed)
	_put("klozet", u.call(32.5, 3.35), 0.0, Vector3(0.5, 0.9, 0.7))
	poster = _put("afis", u.call(33.0, 5.0) + Vector3(-0.03, 0, 0), -PI * 0.5)
	hole = _put("tunel", u.call(33.0, 5.0) + Vector3(-0.04, 0, 0), -PI * 0.5)
	hole.visible = false
	for x: float in [12.0, 16.0, 20.0, 24.2]:
		_put("ranza", u.call(x + 0.35, 3.42), 0.0)
		_put("klozet", u.call(x + (1.55 if x < 24.0 else 2.4), 3.35), 0.0)
	_put("servis", u.call(14.0, 11.4), 0.0, Vector3(3.0, 1.5, 1.1))
	for q: Vector2 in [Vector2(13, 13.5), Vector2(16, 13.5), Vector2(19, 13.5), Vector2(13, 15.5), Vector2(19, 15.5)]:
		_put("masa", u.call(q.x, q.y), 0.0, Vector3(2.9, 0.8, 1.4))
	for k in 5:
		_put("makine", u.call(28.5 + k, 11.5), 0.0, Vector3(C, 1.8, C))
	for y: float in [13.5, 15.5]:
		for x: float in [24.5, 25.5]:
			_put("raf", u.call(x, y), 0.0, Vector3(C, 2.7, C), HeistSite.DIR)
	var b := _put("sepet", u.call(31.5, 14.5), -0.3, Vector3(1.05, 0.85, 0.75))
	uniform = b.find_child("mal", true, false)
	var t := _put("tezgah", u.call(31.0, 22.55), PI, Vector3(3.0, 1.0, 0.95))
	rope_coil = t.find_child("mal", true, false)
	for x: float in [31.5, 32.5]:
		_put("raf", u.call(x, 19.5), 0.0, Vector3(C, 2.7, C), HeistSite.DIR)
	for x: float in [27.5, 28.5]:
		_put("raf", u.call(x, 22.5), 0.0, Vector3(C, 2.7, C), HeistSite.DIR)
	var pn := _put("pano", u.call(6.5, 4.0) + Vector3(0, 0, 0.32), 0.0, Vector3(1.0, 2.0, 0.6))
	_lever = pn.find_child("kol", true, false)
	_put("dolap", u.call(3.0, 7.5) + Vector3(0.36, 0, 0), PI * 0.5, Vector3(1.44, 2.0, 0.7))
	cutter = _put("makas", u.call(3.0, 7.5) + Vector3(0.78, 1.15, 0), 0.0)
	cutter.basis = Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5)
	_put("masa", u.call(3.7, 4.5), 0.0, Vector3(1.4, 1.2, 0.8), HeistSite.DIR)
	_put("pota", u.call(24.6, 18.6), -PI * 0.5, Vector3(0.6, 3.0, 0.6))
	_put("agirlik", u.call(8.5, 20.5), 0.2, Vector3(1.2, 1.0, 1.3))
	_put("agirlik", u.call(10.5, 20.5), -0.15, Vector3(1.2, 1.0, 1.3))
	# toprağın döküldüğü tarh
	var s := local_of(SOIL)
	_box(s + Vector3(0, 0.12, 0), Vector3(3.2, 0.24, 1.5), Color(0.55, 0.53, 0.48))
	_box(s + Vector3(0, 0.2, 0), Vector3(2.9, 0.2, 1.2), Color(0.32, 0.22, 0.14))
	for k in 7:
		var bush := _box(s + Vector3(-1.2 + k * 0.4, 0.42, 0.18 * (k % 3 - 1)), Vector3(0.22, 0.3, 0.22), Color(0.26, 0.46, 0.2))
		bush.rotation.y = k * 0.7
	# sura asılan ip
	rope = Node3D.new()
	rope.visible = false
	add_child(rope)
	for k in 8:
		var seg := _box(local_of(ROPE) + Vector3(0.03 * (k % 2), 0.3 + k * 0.72, C * 0.5 - 0.02), Vector3(0.07, 0.74, 0.07), Color(0.8, 0.66, 0.3))
		seg.reparent(rope, false)
	for e: Array in [["KOĞUŞ", Vector2(20.5, 9.98), PI], ["YEMEKHANE", Vector2(20.5, 9.97), PI], ["ÇAMAŞIRHANE", Vector2(25.5, 9.97), PI], ["ÇAMAŞIRHANE", Vector2(29.5, 17.03), 0.0],
			["ATÖLYE", Vector2(25.97, 20.5), -PI * 0.5], ["İDARE", Vector2(5.5, 10.03), 0.0], ["YEMEKHANE", Vector2(16.0, 17.03), 0.0]]:
		if e[0] == "KOĞUŞ":
			continue
		var l := Label3D.new()
		l.text = e[0]
		l.font_size = 72
		l.pixel_size = 0.0045
		l.outline_size = 14
		l.modulate = Color(1.0, 0.93, 0.75)
		l.position = u.call(e[1].x, e[1].y) + Vector3(0, 2.95, 0)
		l.rotation.y = e[2]
		l.visibility_range_end = 60.0
		add_child(l)


func _lights() -> void:
	if _off == null:
		_off = StandardMaterial3D.new()
		_off.albedo_color = Color(0.35, 0.36, 0.36)
	for c: Vector2i in LIT:
		var p := local_of(c)
		var tube := _box(p + Vector3(0, H - 0.05, 0), Vector3(1.3, 0.07, 0.35), Color.WHITE)
		tube.material_override = BuildingKit.light_material()
		tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tubes.append(tube)
		var l := OmniLight3D.new()
		l.position = p + Vector3(0, H - 0.7, 0)
		l.omni_range = 9.0
		l.omni_attenuation = 0.9
		l.light_energy = 1.05
		l.light_color = Color(0.95, 0.98, 0.9)
		l.distance_fade_enabled = true
		l.distance_fade_begin = 34.0
		l.distance_fade_length = 8.0
		add_child(l)
		_lamps.append(l)
	for k in 2:  # iki projektör: kuzeybatı ve güneydoğu kulesi
		var from := tower(TOWERS[k * 2]) + Vector3(0, 8.25, 0)
		var l := SpotLight3D.new()
		l.light_energy = 9.0
		l.light_color = Color(1.0, 0.97, 0.86)
		l.spot_range = 75.0
		l.spot_angle = 6.0
		l.spot_attenuation = 0.4
		l.position = from - base
		add_child(l)
		var disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = BEAM_R
		cm.bottom_radius = BEAM_R
		cm.height = 0.02
		cm.radial_segments = 28
		cm.material = HeistSite.cone_mat(Color(1.0, 0.95, 0.7, 0.28))
		disc.mesh = cm
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(disc)
		var cone := MeshInstance3D.new()
		var cc := CylinderMesh.new()
		cc.top_radius = 0.3
		cc.bottom_radius = BEAM_R
		cc.height = 1.0
		cc.radial_segments = 20
		cc.cap_top = false
		cc.cap_bottom = false
		cc.material = HeistSite.cone_mat(Color(1.0, 0.95, 0.75, 0.05))
		cone.mesh = cc
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cone)
		beams.append({"light": l, "disc": disc, "cone": cone, "from": from, "at": CENTER, "ok": false})


func _doors() -> void:
	_door = HeistSite.spawn("parmaklik", BAND, PDIR)
	add_child(_door)
	_cell_shape = _shape(local_of(Vector2i(30, 6)) + Vector3(0, H * 0.5, 0), Vector3(C, H, 0.3))
	_cell_shape.disabled = true
	_door.position = local_of(Vector2i(30, 6)) + Vector3(C, 0, 0.12)
	var gz := local_of(GATE).z + C * 0.5
	_gate = HeistSite.spawn("kapi", Color.WHITE, PDIR)
	_gate.position = Vector3(C * 0.5, 0.0, gz)
	add_child(_gate)
	if is_instance_valid(gate_box):
		gate_box.disabled = false


func set_cell_door(open: bool) -> void:
	if door_open == open:
		return
	door_open = open
	_cell_shape.set_deferred("disabled", open)
	_grid.set_point_solid(Vector2i(30, 6), not open)
	create_tween().tween_property(_door, "position:x", local_of(Vector2i(30, 6)).x + (C if open else 0.0), 0.5)
	Sfx.play("cezaevi_kapi", center(Vector2i(30, 6)) + Vector3.UP, -3.0, 1.0, 9.0)


func set_gate(open: bool) -> void:
	if gate_open == open:
		return
	gate_open = open
	gate_box.set_deferred("disabled", open)
	create_tween().tween_property(_gate, "position:z", local_of(GATE).z + C * 0.5 + (3.3 if open else 0.0), 1.3).set_trans(Tween.TRANS_SINE)
	Sfx.play("cezaevi_kapi", _gate.global_position + Vector3.UP * 2.0, 1.0, 0.75, 14.0)


## Çitin ortasındaki parça: kesilince dışarı doğru açılır.
func cut_fence(on: bool) -> void:
	if fence_cut == on:
		return
	fence_cut = on
	_grid.set_point_solid(Vector2i(size.x - 1, FENCE.y), not on)
	fence_box.set_deferred("disabled", on)
	if on:
		create_tween().tween_property(fence_flap, "rotation:y", 1.25, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		fence_flap.rotation.y = 0.0


func _exit_tree() -> void:
	if is_instance_valid(gate_box):
		gate_box.disabled = false
	if is_instance_valid(fence_box):
		fence_box.disabled = false
		fence_flap.rotation.y = 0.0


func cut_power(t: float) -> void:
	dark = t
	_lever.rotation.x = 2.2
	Sfx.play("cezaevi_salter", center(PANEL) + Vector3.UP, 0.0, 1.0, 10.0)
	_apply_power()


func _apply_power() -> void:
	var on := dark <= 0.0
	for l in _lamps:
		l.light_energy = 1.05 if on else 0.12
		l.light_color = Color(0.95, 0.98, 0.9) if on else Color(1.0, 0.35, 0.3)
	for t in _tubes:
		t.material_override = BuildingKit.light_material() if on else _off


func zone(p: Vector3) -> String:
	if not within(p):
		return "dis"
	match at(cell_of(p)):
		"c", "K", "P":
			return "hucre"
		"r", ";", "G", "W", "F":
			return "yasak"
		",":
			return "bahce"
	return "ic"


## Nokta çatı altında mı?
func roofed(p: Vector3) -> bool:
	var c := cell_of(p)
	for r: Rect2i in ROOFS:
		if r.has_point(c):
			return true
	return false


## Projektör p noktasını aydınlatıyor mu?
func lit(p: Vector3) -> bool:
	if not night or dark > 0.0 or roofed(p):
		return false
	for b in beams:
		if Vector2(p.x - b.at.x, p.z - b.at.z).length() < BEAM_R:
			return true
	return false


func _physics_process(delta: float) -> void:
	_t += delta
	if dark > 0.0:
		dark -= delta
		if dark <= 0.0:
			_lever.rotation.x = 0.0
			_apply_power()
			Sfx.play("cezaevi_salter", center(PANEL) + Vector3.UP, -4.0, 1.2, 10.0)
	var on := night and dark <= 0.0
	for k in beams.size():
		var b := beams[k]
		# bahçeyi ve sur diplerini tarayan iki ağır eğri
		var u := _t * 0.21 + k * 2.4
		b.at = CENTER + Vector3(sin(u * (1.0 if k == 0 else 1.13)) * 23.0, TOP + 0.08, 8.2 + sin(u * 1.9 + 0.8) * 9.4)
		(b.light as Node3D).visible = on
		(b.disc as Node3D).visible = on
		(b.cone as Node3D).visible = on
		if not on:
			continue
		var from: Vector3 = b.from
		var d: Vector3 = b.at - from
		(b.light as Node3D).global_transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), from)
		(b.disc as Node3D).position = b.at - base
		var y := -d.normalized()
		var x := y.cross(Vector3.FORWARD).normalized()
		(b.cone as Node3D).global_transform = Transform3D(Basis(x, y * d.length(), x.cross(y)), from + d * 0.5)
