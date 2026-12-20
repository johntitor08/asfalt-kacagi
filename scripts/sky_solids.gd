class_name SkySolids
## Yüksekteki parçaların çarpışma kutuları: vinç kolları, gemi köşkü ve konteynerleri, kule tepeleri, çatı
## makineleri, kırma çatılar. Yerden yalnızca binaların gövdesine değilir; helikopterle buralara da gelinir.
## City._kit her modelde add() çağırır, flush() kutuları 4x4 blokluk gövdelerde toplar.

## Model adı -> [[kutunun merkezi, boyutu], ...] (modelin kendi ölçüsünde)
const BOXES := {
	"liman_vinc": [[Vector3(25.75, 39.2, 0), Vector3(109.5, 2.6, 3.8)], [Vector3(-21.8, 42.4, 0), Vector3(13.9, 4.0, 6.4)],
		[Vector3(0, 36.8, -9), Vector3(15.6, 1.6, 1.6)], [Vector3(0, 36.8, 9), Vector3(15.6, 1.6, 1.6)], [Vector3(-7, 36.8, 0), Vector3(1.6, 1.6, 19.6)],
		[Vector3(7, 36.8, 0), Vector3(1.6, 1.6, 19.6)], [Vector3(0, 11.5, -9), Vector3(14, 1, 1)], [Vector3(0, 11.5, 9), Vector3(14, 1, 1)],
		[Vector3(-2, 47.2, 0), Vector3(5, 14.4, 4.6)], [Vector3(38.3, 26.4, 0), Vector3(3.0, 1.8, 12.6)], [Vector3(36.2, 36.4, 0), Vector3(2.5, 3.0, 2.5)]],
	"liman_gemi": [[Vector3(0, 12.7, 60), Vector3(18, 14, 14)], [Vector3(0, 21.2, 57.5), Vector3(23.4, 3.2, 7.4)],
		[Vector3(0, 23.8, 65.5), Vector3(5.4, 8.5, 5.2)], [Vector3(0, 25.5, 57.3), Vector3(1.8, 5.5, 0.8)], [Vector3(0, 6.0, -72), Vector3(11, 4.8, 14)]],
	"liman_fener": [[Vector3(0, 27.4, 0), Vector3(5.2, 3.6, 5.2)], [Vector3(0, 30.6, 0), Vector3(2.4, 3.0, 2.4)]],
	"saat_kulesi": [[Vector3(0, 24.7, 0), Vector3(6.4, 1.5, 6.4)], [Vector3(0, 26.5, 0), Vector3(4.4, 3.0, 4.4)], [Vector3(0, 30.4, 0), Vector3(2.2, 5.0, 2.2)]],
	"kule_tepe": [[Vector3(0, 6.1, 0), Vector3(16.6, 12.2, 16.6)], [Vector3(0, 13.4, 0), Vector3(10.4, 2.4, 10.4)], [Vector3(0, 27.0, 0), Vector3(1.8, 25.0, 1.8)]],
}
const ROOFED := ["ev_", "cs_", "fab_1", "fab_2", "liman_ambar"]   # çatısı gövde kutusunun üstünde kalan modeller

static var _list := []   # [yer ve yön, boyut]


static func add(name: String, base: Transform3D, parts: Array) -> void:
	for b: Array in BOXES.get(name, []):
		box(base, b[0], b[1])
	if name.begins_with("of") and name.contains("_tepe_"):  # çatı ortasındaki makine dairesi
		var w := float(name.get_slice("_", 2)) * 0.4 + 0.4
		box(base, Vector3(0, 1.8, 0), Vector3(w, 3.6, w))
	for pre: String in ROOFED:
		if name.begins_with(pre):
			for pt: Dictionary in parts:
				if pt.roof:  # kırma çatı: mahyası boyunca uzanan dar kutu
					var a: AABB = (pt.xf as Transform3D) * (pt.mesh as Mesh).get_aabb()
					var k := Vector3(0.85, 0.92, 0.5) if a.size.x > a.size.z else Vector3(0.5, 0.92, 0.85)
					var s := a.size * k
					box(base, Vector3(a.get_center().x, a.position.y + s.y * 0.5, a.get_center().z), s)


static func box(base: Transform3D, at: Vector3, size: Vector3) -> void:
	_list.append([Transform3D(base.basis.orthonormalized(), base * at), size * base.basis.get_scale()])


static func flush(c: City) -> void:
	var bodies := {}
	for e: Array in _list:
		var t: Transform3D = e[0]
		var key := Vector2i(floori(t.origin.x / 280.0), floori(t.origin.z / 280.0))
		if not bodies.has(key):
			bodies[key] = StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = e[1]
		cs.shape = sh
		cs.transform = t
		(bodies[key] as StaticBody3D).add_child(cs)
	for b: StaticBody3D in bodies.values():  # kutular hazırken ağaca girer: bileşik şekil bir kez kurulur
		c.add_child(b)
	_list.clear()
