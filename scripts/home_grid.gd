class_name HomeGrid
extends RefCounted
## Evin 0,5 m'lik kare ızgarası: odalar, duvar ve kapı kenarları, eşyaların kapladığı kareler ve
## duvarlardan geçmeyen yol bulma. Yerel koordinat: kare (x, z), metre olarak (x * C, z * C) köşesinden başlar.

const C := 0.5
const AREA := Rect2i(-16, -15, 47, 37)

## Bir eşya. id: LifeData.ITEMS anahtarı, r: yön (0: önü +Z, 1: +X, 2: -Z, 3: -X).
class Item extends RefCounted:
	var id := ""
	var x := 0
	var z := 0
	var r := 0
	var node: Node3D
	var users := {}                  # yer sırası -> HomeSim

	func data() -> Dictionary:
		return LifeData.ITEMS[id]

	func size() -> Vector2i:
		var d := data()
		return Vector2i(int(d.w), int(d.d)) if r % 2 == 0 else Vector2i(int(d.d), int(d.w))

	func rect() -> Rect2i:
		return Rect2i(Vector2i(x, z), size())

	func xf() -> Transform3D:
		var s := size()
		return Transform3D(Basis(Vector3.UP, r * PI * 0.5), Vector3((x + s.x * 0.5) * C, 0.0, (z + s.y * 0.5) * C))

	func walkable() -> bool:
		return data().has("hali") or data().has("asili")

	func to_array() -> Array:
		return [id, x, z, r]


var rooms: Array = []
var room_of := {}                    # kare -> oda
var walls := {}                      # Vector3i(x, z, dikey) -> "duvar", "pencere"
var doors := {}                      # aynı anahtar -> kapı sırası
var items: Array[Item] = []
var astar := AStar2D.new()
var _block := {}                     # kare -> Item


static func make_item(a: Array) -> Item:
	var it := Item.new()
	it.id = a[0]
	it.x = int(a[1])
	it.z = int(a[2])
	it.r = int(a[3])
	return it


func setup(room_ids: Array) -> void:
	rooms = room_ids
	room_of.clear()
	walls.clear()
	doors.clear()
	for id: int in rooms:
		var r: Rect2i = LifeData.ROOMS[id].r
		for x in range(r.position.x, r.end.x):
			for z in range(r.position.y, r.end.y):
				room_of[Vector2i(x, z)] = id
	var door_edges := {}
	for i in LifeData.DOORS.size():
		var d: Array = LifeData.DOORS[i]
		for k in 2:
			door_edges[_edge(d[0], d[1], int(d[2]) + k)] = i
	var win := {}
	for w: Array in LifeData.WINDOWS:
		for k in int(w[3]):
			win[_edge(w[0], w[1], int(w[2]) + k)] = true
	for x in range(AREA.position.x + 1, AREA.end.x):
		for z in range(AREA.position.y + 1, AREA.end.y):
			for v in 2:
				var e := Vector3i(x, z, v)
				var ab := sides(e)
				if ab.x == ab.y:
					continue
				if door_edges.has(e) and (int(door_edges[e]) == 0 or (ab.x > 0 and ab.y > 0)):
					doors[e] = door_edges[e]
				else:
					walls[e] = "pencere" if win.has(e) and (ab.x == 0 or ab.y == 0) else "duvar"
	rebuild()


static func _edge(vertical: bool, line: int, k: int) -> Vector3i:
	return Vector3i(line, k, 1) if vertical else Vector3i(k, line, 0)


## Kenarın iki yanındaki odalar (0: dışarı). Yatay kenar: (x, z-1) ile (x, z); dikey: (x-1, z) ile (x, z).
func sides(e: Vector3i) -> Vector2i:
	var b := Vector2i(e.x, e.y)
	var a := b - (Vector2i(1, 0) if e.z == 1 else Vector2i(0, 1))
	return Vector2i(int(room_of.get(a, 0)), int(room_of.get(b, 0)))


func cell_at(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / C), floori(p.z / C))


static func center(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * C, 0.0, (c.y + 0.5) * C)


func _id(c: Vector2i) -> int:
	return (c.x - AREA.position.x) + (c.y - AREA.position.y) * AREA.size.x


func blocked(c: Vector2i) -> bool:
	return not AREA.has_point(c) or _block.has(c)


## Engelleri ve yol ağını yeniden kurar (eşya ya da oda değişince).
func rebuild() -> void:
	_block.clear()
	for it in items:
		if not it.walkable():
			var r := it.rect()
			for x in range(r.position.x, r.end.x):
				for z in range(r.position.y, r.end.y):
					_block[Vector2i(x, z)] = it
	astar.clear()
	for z in range(AREA.position.y, AREA.end.y):
		for x in range(AREA.position.x, AREA.end.x):
			astar.add_point(_id(Vector2i(x, z)), Vector2(x + 0.5, z + 0.5))
	for z in range(AREA.position.y, AREA.end.y):
		for x in range(AREA.position.x, AREA.end.x):
			var c := Vector2i(x, z)
			if _block.has(c):
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				if not blocked(c + d) and open_between(c, c + d):
					astar.connect_points(_id(c), _id(c + d))
			for d: Vector2i in [Vector2i(1, 1), Vector2i(-1, 1)]:  # çapraz: köşeden sıyrılmadan
				var n := c + d
				var a := c + Vector2i(d.x, 0)
				var b := c + Vector2i(0, 1)
				if not blocked(n) and not blocked(a) and not blocked(b) and open_between(c, a) and open_between(c, b) \
						and open_between(a, n) and open_between(b, n):
					astar.connect_points(_id(c), _id(n))


## Komşu iki kare arasında duvar yok mu?
func open_between(a: Vector2i, b: Vector2i) -> bool:
	var d := b - a
	if d.x < 0 or d.y < 0:
		return open_between(b, a)
	return not walls.has(Vector3i(b.x, b.y, 1 if d.x == 1 else 0))


## from'a en yakın yürünebilir kare (eşyanın üstünde otururken önüne iner).
func free_near(from: Vector3) -> Vector2i:
	var c := cell_at(from)
	if not blocked(c):
		return c
	var best := c
	var bd := INF
	var room: int = room_of.get(c, 0)
	for x in range(c.x - 4, c.x + 5):
		for z in range(c.y - 4, c.y + 5):
			var q := Vector2i(x, z)
			if blocked(q) or int(room_of.get(q, 0)) != room:
				continue
			var d := center(q).distance_squared_to(from)
			if d < bd:
				bd = d
				best = q
	return best


## Hedef karelerden en yakınına yol (yerel, metre). Yol yoksa boş döner; zaten oradaysa tek nokta.
func path(from: Vector3, goals: Array[Vector2i]) -> PackedVector3Array:
	var s := free_near(from)
	var best := PackedVector2Array()
	var bl := INF
	for g in goals:
		if blocked(g):
			continue
		var p := astar.get_point_path(_id(s), _id(g))
		if p.is_empty():
			continue
		var ln := 0.0
		for i in range(1, p.size()):
			ln += p[i].distance_to(p[i - 1])
		if ln < bl:
			bl = ln
			best = p
	var out := PackedVector3Array()
	for q in best:
		out.append(Vector3(q.x * C, 0.0, q.y * C))
	return out


## Eşyanın önündeki kareler, ortadan kenara doğru.
func front_cells(it: Item) -> Array[Vector2i]:
	var r := it.rect()
	var out: Array[Vector2i] = []
	match it.r:
		0:
			for x in range(r.position.x, r.end.x):
				out.append(Vector2i(x, r.end.y))
		1:
			for z in range(r.position.y, r.end.y):
				out.append(Vector2i(r.end.x, z))
		2:
			for x in range(r.position.x, r.end.x):
				out.append(Vector2i(x, r.position.y - 1))
		3:
			for z in range(r.position.y, r.end.y):
				out.append(Vector2i(r.position.x - 1, z))
	var mid := it.xf().origin
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return center(a).distance_squared_to(mid) < center(b).distance_squared_to(mid))
	return out.filter(func(c: Vector2i) -> bool: return not blocked(c) and int(room_of.get(c, 0)) == room_at(it))


## Eşyanın çevresindeki bütün yürünebilir kareler (yatağa yandan da yatılır).
func around(it: Item) -> Array[Vector2i]:
	var r := it.rect()
	var out: Array[Vector2i] = front_cells(it)
	if out.size() > 0 and not it.id.begins_with("yatak"):
		return out
	for x in range(r.position.x - 1, r.end.x + 1):
		for z in range(r.position.y - 1, r.end.y + 1):
			var c := Vector2i(x, z)
			if not r.has_point(c) and not blocked(c) and int(room_of.get(c, 0)) == room_at(it) and not out.has(c):
				out.append(c)
	return out


func room_at(it: Item) -> int:
	return int(room_of.get(Vector2i(it.x, it.z), 0))


## Eşya buraya konabilir mi? ("" : evet, yoksa nedeni)
func place_error(it: Item) -> String:
	var r := it.rect()
	var room := room_at(it)
	if room == 0:
		return "Evin içine koy"
	for x in range(r.position.x, r.end.x):
		for z in range(r.position.y, r.end.y):
			var c := Vector2i(x, z)
			if int(room_of.get(c, 0)) != room:
				return "Duvara sığmıyor"
			if not it.walkable():
				if _block.has(c):
					return "Burası dolu"
				for e: Vector3i in [Vector3i(x, z, 0), Vector3i(x, z + 1, 0), Vector3i(x, z, 1), Vector3i(x + 1, z, 1)]:
					if doors.has(e):
						return "Kapıyı kapatıyor"
	for o in items:
		if o.walkable() and it.walkable() and o.data().has("hali") == it.data().has("hali") and o.rect().intersects(r):
			return "Burası dolu"
	if it.data().has("asili"):
		for k in int(it.data().w):
			var e := Vector3i()
			match it.r:
				0:
					e = Vector3i(r.position.x + k, r.position.y, 0)
				1:
					e = Vector3i(r.position.x, r.position.y + k, 1)
				2:
					e = Vector3i(r.position.x + k, r.end.y, 0)
				3:
					e = Vector3i(r.end.x, r.position.y + k, 1)
			if walls.get(e, "") != "duvar":
				return "Duvara as"
	return ""
