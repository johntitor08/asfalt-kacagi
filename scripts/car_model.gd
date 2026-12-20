class_name CarModel
extends RefCounted
## Araç gövdelerini kodla kurar. Gövde, yandan bakışta bir çokgen (profil) olarak tanımlanır ve
## yukarı doğru hafifçe daralarak enine çekilir: eğimli kaput, ön cam ve bagaj böyle oluşur.
## Üstüne camlar, direkler, tampon, ızgara, plaka, ayna, kapı çizgileri, iç döşeme ve
## açılabilen sürücü kapısı eklenir. Araç önü -Z, sürücü solda (-X).
##
## build() bir sözlük döndürür:
##  lights: {hx, hy, hz, by, bz}  far/stop lambası konumları
##  door: Node3D                  sürücü kapısının menteşesi (rotation.y < 0 açar)
##  seat, seat2: Vector3           sürücü ve yolcu kalça noktası (araç yerelinde)
##  wheel: Node3D                  direksiyon simidi
##  see_through: bool              camdan içerisi görünür mü (sürücü modeli gösterilsin mi)

const DETAIL_RANGE := 70.0
const DROP := -0.2  # bütün gövde fizik kutusuna göre bu kadar aşağıda (yerden yükseklik azalsın)

static var _mesh_cache := {}
static var _mats := {}
static var _root: Node3D  # kurulan aracın gövde düğümü (y = DROP)


static func _shared(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	match key:
		"glass":  # saydam koyu cam
			m.albedo_color = Color(0.08, 0.1, 0.13, 0.42)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
			m.metallic = 0.6
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"glass_solid":
			m.albedo_color = Color(0.06, 0.08, 0.11)
			m.roughness = 0.08
			m.metallic = 0.6
		"dark":
			m.albedo_color = Color(0.07, 0.07, 0.08)
			m.roughness = 0.75
		"trim":
			m.albedo_color = Color(0.16, 0.16, 0.17)
			m.roughness = 0.6
		"chrome":
			m.albedo_color = Color(0.78, 0.79, 0.82)
			m.roughness = 0.2
			m.metallic = 0.9
		"interior":
			m.albedo_color = Color(0.13, 0.12, 0.12)
			m.roughness = 0.9
		"plate":
			m.albedo_color = Color(0.92, 0.92, 0.9)
			m.roughness = 0.5
		"white":
			m.albedo_color = Color(0.93, 0.93, 0.95)
			m.roughness = 0.35
			m.metallic = 0.2
		"tire":
			m.albedo_color = Color(0.05, 0.05, 0.05)
			m.roughness = 0.9
		"rim":
			m.albedo_color = Color(0.7, 0.71, 0.74)
			m.roughness = 0.3
			m.metallic = 0.8
	_mats[key] = m
	return m


## Dışbükey yan profili (z, y) enine çeker. hw_bot: tabandaki yarı genişlik, hw_top: tepedeki.
static func extrude(key: String, profile: Array, hw_bot: float, hw_top: float) -> ArrayMesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var n := profile.size()
	var ymin := INF
	var ymax := -INF
	var cz := 0.0
	var cy := 0.0
	for p: Vector2 in profile:
		ymin = minf(ymin, p.y)
		ymax = maxf(ymax, p.y)
		cz += p.x
		cy += p.y
	var center := Vector3(0.0, cy / n, cz / n)
	var hw := func(y: float) -> float: return lerpf(hw_bot, hw_top, clampf((y - ymin) / maxf(ymax - ymin, 0.001), 0.0, 1.0))
	var vtx := func(sx: float, p: Vector2) -> Vector3: return Vector3(sx * hw.call(p.y), p.y, p.x)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-1.0, 1.0]:
		for i in range(1, n - 1):
			_tri(st, vtx.call(sx, profile[0]), vtx.call(sx, profile[i]), vtx.call(sx, profile[i + 1]), center)
	for i in n:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[(i + 1) % n]
		var pa: Vector3 = vtx.call(-1.0, a)
		var pb: Vector3 = vtx.call(1.0, a)
		var pc: Vector3 = vtx.call(1.0, b)
		var pd: Vector3 = vtx.call(-1.0, b)
		_tri(st, pa, pb, pc, center)
		_tri(st, pa, pc, pd, center)
	var mesh := st.commit()
	_mesh_cache[key] = mesh
	return mesh


## Godot'da ön yüz saat yönündedir; normal dışarı bakacak şekilde sıralar.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, center: Vector3) -> void:
	var nrm := (c - a).cross(b - a)
	if nrm.length_squared() < 1e-10:
		return
	if nrm.dot((a + b + c) / 3.0 - center) < 0.0:
		var t := b
		b = c
		c = t
		nrm = -nrm
	nrm = nrm.normalized()
	for v in [a, b, c]:
		st.set_normal(nrm)
		st.add_vertex(v)


static func _hw(hw_bot: float, hw_top: float, ymin: float, ymax: float, y: float) -> float:
	return lerpf(hw_bot, hw_top, clampf((y - ymin) / (ymax - ymin), 0.0, 1.0))


static func _box_mesh(size: Vector3) -> BoxMesh:
	var key := "box|%.3f|%.3f|%.3f" % [size.x, size.y, size.z]
	if not _mesh_cache.has(key):
		var bm := BoxMesh.new()
		bm.size = size
		_mesh_cache[key] = bm
	return _mesh_cache[key]


static func _mi(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, detail := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if detail:
		mi.visibility_range_end = DETAIL_RANGE
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, detail := false) -> MeshInstance3D:
	return _mi(parent, _box_mesh(size), pos, mat, detail)


## a'dan b'ye uzanan çubuk (direk, eğik cam, şerit). w: enine genişlik, t: kalınlık.
static func beam(parent: Node3D, a: Vector3, b: Vector3, w: float, t: float, mat: Material, detail := false) -> MeshInstance3D:
	var d := b - a
	var up := Vector3.RIGHT if absf(d.normalized().y) > 0.95 else Vector3.UP
	var mi := box(parent, Vector3(w, t, d.length()), (a + b) * 0.5, mat, detail)
	mi.basis = Basis.looking_at(d.normalized(), up)
	return mi


static func build(v: Vehicle, body: StandardMaterial3D) -> Dictionary:
	_root = Node3D.new()
	_root.name = "Govde"
	_root.position.y = DROP
	v.add_child(_root)
	var d := _build(v, body)
	d["seat"] = (d["seat"] as Vector3) + Vector3(0, DROP, 0)
	d["seat2"] = (d["seat2"] as Vector3) + Vector3(0, DROP, 0)
	d["roof"] = float(d["roof"]) + DROP
	var l: Dictionary = (d["lights"] as Dictionary).duplicate()
	l["hy"] = float(l["hy"]) + DROP
	l["by"] = float(l["by"]) + DROP
	d["lights"] = l
	return d


static func _build(v: Vehicle, body: StandardMaterial3D) -> Dictionary:
	match v.type:
		"hatch":
			return _car(v, body, {
				"body": [Vector2(-1.9, -0.3), Vector2(-1.95, 0.18), Vector2(-1.8, 0.42), Vector2(-0.92, 0.52), Vector2(1.72, 0.56), Vector2(1.92, 0.42), Vector2(1.9, -0.3)],
				"bw": Vector2(0.925, 0.88),
				"glass": [Vector2(-0.92, 0.51), Vector2(-0.25, 1.06), Vector2(1.42, 1.06), Vector2(1.75, 0.55)],
				"gw": Vector2(0.84, 0.72),
				"b_pillar": 0.32,
				"seat": Vector3(-0.38, 0.0, 0.32), "seat2": Vector3(0.38, 0.0, 1.0), "wheel": Vector3(-0.38, 0.47, -0.3),
				"door": [-0.86, 0.3, -0.26, 0.5, 0.97],
				"lights": {"hx": 0.6, "hy": 0.3, "hz": -1.86, "by": 0.32, "bz": 1.9},
				"bump": [-1.95, 1.93], "mirror": Vector3(0.97, 0.62, -0.74), "seams": [-0.86, 0.32], "handles": [0.18],
			})
		"sport":
			var d := _car(v, body, {
				"body": [Vector2(-2.25, -0.26), Vector2(-2.3, 0.1), Vector2(-2.12, 0.3), Vector2(-0.7, 0.42), Vector2(1.5, 0.44), Vector2(2.2, 0.38), Vector2(2.28, 0.12), Vector2(2.2, -0.26)],
				"bw": Vector2(1.025, 0.95),
				"glass": [Vector2(-0.7, 0.41), Vector2(0.12, 0.77), Vector2(0.9, 0.77), Vector2(1.62, 0.43)],
				"gw": Vector2(0.9, 0.7),
				"b_pillar": 0.62,
				"seat": Vector3(-0.42, -0.22, 0.55), "seat2": Vector3(0.42, -0.22, 0.55), "wheel": Vector3(-0.42, 0.26, -0.08),
				"door": [-0.72, 0.6, -0.22, 0.42, 0.72],
				"lights": {"hx": 0.65, "hy": 0.18, "hz": -2.22, "by": 0.22, "bz": 2.23},
				"bump": [-2.3, 2.27], "mirror": Vector3(1.04, 0.5, -0.55), "seams": [-0.72, 0.62], "handles": [0.45],
			})
			var stripe := _shared("white")
			for sx in [-0.2, 0.2]:
				beam(_root, Vector3(sx, 0.305, -2.12), Vector3(sx, 0.425, -0.7), 0.18, 0.012, stripe)
				beam(_root, Vector3(sx, 0.812, 0.12), Vector3(sx, 0.812, 0.9), 0.18, 0.012, stripe)
				beam(_root, Vector3(sx, 0.445, 1.5), Vector3(sx, 0.385, 2.2), 0.18, 0.012, stripe)
			var dark := _shared("dark")
			box(_root, Vector3(0.07, 0.26, 0.1), Vector3(-0.62, 0.5, 2.02), dark)
			box(_root, Vector3(0.07, 0.26, 0.1), Vector3(0.62, 0.5, 2.02), dark)
			box(_root, Vector3(1.95, 0.05, 0.4), Vector3(0, 0.65, 2.05), body)
			for sx in [-1.0, 1.0]:
				box(_root, Vector3(0.02, 0.13, 0.5), Vector3(sx * 1.0, 0.18, 1.0), dark, true)  # yan hava girişi
			box(_root, Vector3(0.6, 0.06, 0.8), Vector3(0, 0.39, -1.3), dark, true)  # kaput girişi
			return d
		"pickup":
			var d := _car(v, body, {
				"body": [Vector2(-2.5, -0.32), Vector2(-2.53, 0.32), Vector2(-2.38, 0.62), Vector2(-1.45, 0.7), Vector2(2.5, 0.7), Vector2(2.52, -0.32)],
				"bw": Vector2(1.025, 1.0),
				"glass": [Vector2(-1.45, 0.69), Vector2(-0.95, 1.25), Vector2(0.15, 1.25), Vector2(0.22, 0.69)],
				"gw": Vector2(0.95, 0.86),
				"b_pillar": -0.25,
				"seat": Vector3(-0.42, 0.22, -0.3), "seat2": Vector3(0.42, 0.22, -0.3), "wheel": Vector3(-0.42, 0.7, -0.95),
				"door": [-1.42, -0.25, -0.28, 0.7, 1.2],
				"lights": {"hx": 0.68, "hy": 0.42, "hz": -2.5, "by": 0.45, "bz": 2.53},
				"bump": [-2.56, 2.56], "mirror": Vector3(1.08, 0.82, -1.3), "seams": [-1.42, -0.25, 0.22], "handles": [-0.45],
				"chrome_bump": true,
			})
			var dark := _shared("dark")
			box(_root, Vector3(1.85, 0.04, 2.2), Vector3(0, 0.71, 1.35), dark)
			for sx in [-1.0, 1.0]:
				box(_root, Vector3(0.1, 0.32, 2.25), Vector3(sx * 0.975, 0.86, 1.35), body)
				box(_root, Vector3(0.12, 0.03, 2.27), Vector3(sx * 0.975, 1.035, 1.35), _shared("trim"), true)
			box(_root, Vector3(2.05, 0.32, 0.1), Vector3(0, 0.86, 2.45), body)
			box(_root, Vector3(2.05, 0.32, 0.08), Vector3(0, 0.86, 0.28), body)
			box(_root, Vector3(1.3, 0.3, 0.04), Vector3(0, 0.36, -2.53), _shared("chrome"))
			for k in 3:
				box(_root, Vector3(1.2, 0.03, 0.05), Vector3(0, 0.27 + k * 0.08, -2.545), dark, true)
			return d
		"van":
			return _van(v, body)
		"truck", "itfaiye":
			return _truck(v, body)
		_:
			var d := _car(v, body, {
				"body": [Vector2(-2.2, -0.32), Vector2(-2.24, 0.18), Vector2(-2.08, 0.42), Vector2(-0.95, 0.53), Vector2(1.48, 0.54), Vector2(2.12, 0.47), Vector2(2.22, 0.22), Vector2(2.18, -0.32)],
				"bw": Vector2(1.0, 0.95),
				"glass": [Vector2(-0.95, 0.52), Vector2(-0.22, 1.0), Vector2(0.98, 1.0), Vector2(1.5, 0.53)],
				"gw": Vector2(0.9, 0.76),
				"b_pillar": 0.4,
				"seat": Vector3(-0.42, -0.02, 0.45), "seat2": Vector3(0.42, -0.02, 1.08), "wheel": Vector3(-0.42, 0.45, -0.22),
				"door": [-0.9, 0.38, -0.28, 0.5, 0.94],
				"lights": {"hx": 0.65, "hy": 0.28, "hz": -2.16, "by": 0.3, "bz": 2.17},
				"bump": [-2.27, 2.25], "mirror": Vector3(1.04, 0.6, -0.8), "seams": [-0.9, 0.4, 1.48], "handles": [0.22, 1.22],
				"door_mat": _shared("white") if v.is_police else null,
			})
			if v.is_police:
				var door: Node3D = d["door"]
				for sx in [-1.0, 1.0]:
					box(_root, Vector3(0.015, 0.5, 2.36), Vector3(sx * 0.982, 0.2, 0.29), _shared("white"))
					var lb := Label3D.new()
					lb.text = "POLİS"
					lb.font_size = 64
					lb.pixel_size = 0.005
					lb.modulate = Color(0.08, 0.15, 0.45)
					lb.outline_size = 0
					lb.rotation.y = PI * 0.5 * sx
					if sx < 0.0:  # sol yazı sürücü kapısının üstünde: kapıyla birlikte açılır
						lb.position = Vector3(-0.025, 0.22, 0.7)
						door.add_child(lb)
					else:
						lb.position = Vector3(0.995, 0.22, -0.2)
						_root.add_child(lb)
			return d


## Binek araç: gövde + cam kabin + tavan + direkler + ayrıntılar.
static func _car(v: Vehicle, body: StandardMaterial3D, g: Dictionary) -> Dictionary:
	var t := v.type if v.type != "taxi" and not v.is_police else "sedan"
	var dark := _shared("dark")
	var trim := _shared("trim")
	var bp: Array = g["body"]
	var bw: Vector2 = g["bw"]
	var gp: Array = g["glass"]
	var gw: Vector2 = g["gw"]
	_mi(_root, extrude(t + "_body", bp, bw.x, bw.y), Vector3.ZERO, body)
	_mi(_root, extrude(t + "_glass", gp, gw.x, gw.y), Vector3.ZERO, _shared("glass"))
	var gy0: float = (gp[0] as Vector2).y
	var gy1: float = (gp[1] as Vector2).y
	var rz0: float = (gp[1] as Vector2).x
	var rz1: float = (gp[2] as Vector2).x
	# tavan
	var roof := [Vector2(rz0 - 0.02, gy1 - 0.01), Vector2(rz1 + 0.02, gy1 - 0.01), Vector2(rz1 - 0.02, gy1 + 0.06), Vector2(rz0 + 0.04, gy1 + 0.06)]
	_mi(_root, extrude(t + "_roof", roof, gw.y + 0.02, gw.y), Vector3.ZERO, body)
	# A, B, C direkleri
	var ymin := gy0
	var ymax := gy1
	var hw0 := gw.x + 0.01
	var hw1 := gw.y + 0.01
	for sx in [-1.0, 1.0]:
		var a0: Vector2 = gp[0]
		var a1: Vector2 = gp[1]
		var c0: Vector2 = gp[3]
		var c1: Vector2 = gp[2]
		beam(_root, Vector3(sx * hw0, a0.y, a0.x), Vector3(sx * hw1, a1.y, a1.x), 0.06, 0.07, body)
		beam(_root, Vector3(sx * hw0, c0.y, c0.x), Vector3(sx * hw1, c1.y, c1.x), 0.06, 0.09, body)
		var bz: float = g["b_pillar"]
		beam(_root, Vector3(sx * hw0, ymin, bz), Vector3(sx * hw1, ymax, bz), 0.09, 0.05, body)
	# tamponlar, ızgara, plakalar
	var bump: Array = g["bump"]
	var bumper_mat := _shared("chrome") if g.get("chrome_bump", false) else trim
	var by := (bp[0] as Vector2).y + 0.12
	box(_root, Vector3(bw.x * 2.0 - 0.02, 0.22, 0.16), Vector3(0, by, bump[0]), bumper_mat)
	box(_root, Vector3(bw.x * 2.0 - 0.02, 0.22, 0.16), Vector3(0, by, bump[1]), bumper_mat)
	box(_root, Vector3(0.52, 0.12, 0.02), Vector3(0, by + 0.12, bump[0] - 0.09), _shared("plate"), true)
	box(_root, Vector3(0.52, 0.12, 0.02), Vector3(0, by + 0.12, bump[1] + 0.09), _shared("plate"), true)
	var lights: Dictionary = g["lights"]
	if t != "pickup":
		box(_root, Vector3(lights.hx * 1.3, 0.12, 0.04), Vector3(0, lights.hy - 0.08, lights.hz - 0.02), dark, true)
	# aynalar
	var mp: Vector3 = g["mirror"]
	for sx in [-1.0, 1.0]:
		box(_root, Vector3(0.18, 0.12, 0.08), Vector3(sx * mp.x, mp.y, mp.z), body, true)
		box(_root, Vector3(0.12, 0.03, 0.04), Vector3(sx * (mp.x - 0.08), mp.y - 0.04, mp.z), dark, true)
	# kapı çizgileri ve kolları
	var by0: float = (bp[0] as Vector2).y
	var by1: float = (bp[3] as Vector2).y
	var side_hw := _hw(bw.x, bw.y, by0, by1, 0.2) + 0.006
	for z: float in g["seams"]:
		box(_root, Vector3(0.012, 0.7, 0.014), Vector3(-side_hw, 0.13, z), dark, true)
		box(_root, Vector3(0.012, 0.7, 0.014), Vector3(side_hw, 0.13, z), dark, true)
	for z: float in g["handles"]:
		box(_root, Vector3(0.02, 0.035, 0.15), Vector3(side_hw + 0.005, 0.38, z), trim, true)
		box(_root, Vector3(0.02, 0.035, 0.15), Vector3(-side_hw - 0.005, 0.38, z), trim, true)
	# iç döşeme: torpido, koltuklar, direksiyon
	var interior := _shared("interior")
	var seat: Vector3 = g["seat"]
	var seat2: Vector3 = g["seat2"]
	box(_root, Vector3(gw.x * 1.85, 0.16, 0.38), Vector3(0, gy0 - 0.06, (gp[0] as Vector2).x + 0.3), interior, true)
	for s: Vector3 in [seat, Vector3(-seat.x, seat.y, seat.z)]:
		box(_root, Vector3(0.5, 0.12, 0.5), Vector3(s.x, s.y - 0.06, s.z - 0.05), interior, true)
		var back := box(_root, Vector3(0.5, 0.65, 0.12), Vector3(s.x, s.y + 0.32, s.z + 0.26), interior, true)
		back.rotation.x = -0.15
	if seat2.z > seat.z + 0.3:
		box(_root, Vector3(gw.x * 1.7, 0.55, 0.15), Vector3(0, seat2.y + 0.3, seat2.z + 0.3), interior, true)
	var wheel := _steering(v, g["wheel"])
	var door := _door(v, body if g.get("door_mat") == null else g["door_mat"], g["door"], _hw(bw.x, bw.y, by0, by1, 0.25), gw, gy0, gy1, true)
	return {"lights": lights, "door": door, "seat": seat, "seat2": seat2, "wheel": wheel, "see_through": true, "roof": gy1}


static func _steering(v: Vehicle, pos: Vector3) -> Node3D:
	var key := "steer_torus"
	if not _mesh_cache.has(key):
		var tm := TorusMesh.new()
		tm.inner_radius = 0.13
		tm.outer_radius = 0.17
		tm.rings = 14
		tm.ring_segments = 6
		_mesh_cache[key] = tm
	var pivot := Node3D.new()
	pivot.position = pos
	pivot.rotation.x = 1.15  # sürücüye doğru eğik
	_root.add_child(pivot)
	var spin := Node3D.new()  # simit kendi ekseninde (yerel Y) döner
	pivot.add_child(spin)
	_mi(spin, _mesh_cache[key], Vector3.ZERO, _shared("dark"), true)
	box(spin, Vector3(0.3, 0.025, 0.04), Vector3.ZERO, _shared("dark"), true)
	return spin


## Sürücü kapısı: menteşe önde, kapı arkaya uzanır. d = [menteşe z, arka z, alt y, bel y, cam üst y].
static func _door(v: Vehicle, mat: Material, d: Array, side_hw: float, gw: Vector2, gy0: float, gy1: float, glass_door: bool) -> Node3D:
	var z0: float = d[0]
	var z1: float = d[1]
	var y0: float = d[2]
	var y1: float = d[3]
	var gtop: float = d[4]
	var hinge := Node3D.new()
	hinge.position = Vector3(-side_hw - 0.022, 0.0, z0)
	_root.add_child(hinge)
	var len := z1 - z0
	box(hinge, Vector3(0.04, y1 - y0, len), Vector3(0, (y0 + y1) * 0.5, len * 0.5), mat)
	box(hinge, Vector3(0.02, 0.035, 0.15), Vector3(-0.03, y1 - 0.14, len - 0.25), _shared("trim"), true)
	box(hinge, Vector3(0.05, 0.3, len - 0.1), Vector3(0.04, y0 + 0.2, len * 0.5), _shared("interior"), true)
	if glass_door:
		# camın üst kenarı ön cam eğimini izlesin diye camı kısa tut
		var gl := (len * 0.72)
		var g := box(hinge, Vector3(0.02, gtop - y1 - 0.03, gl), Vector3(0.03, (y1 + gtop) * 0.5, len - gl * 0.5 - 0.02), _shared("glass"))
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return hinge


static func _van(v: Vehicle, body: StandardMaterial3D) -> Dictionary:
	var bp := [Vector2(-2.6, -0.3), Vector2(-2.62, 0.48), Vector2(-2.45, 0.78), Vector2(-1.95, 1.6), Vector2(-1.65, 1.75), Vector2(2.55, 1.75), Vector2(2.6, 1.55), Vector2(2.6, -0.3)]
	_mi(_root, extrude("van_body", bp, 1.05, 0.98), Vector3.ZERO, body)
	var glass := _shared("glass_solid")
	var dark := _shared("dark")
	var trim := _shared("trim")
	# ön cam: eğik yüzeyin biraz dışında
	beam(_root, Vector3(0, 0.84, -2.455), Vector3(0, 1.56, -1.975), 1.75, 0.03, glass)
	for sx in [-1.0, 1.0]:
		var hw := _hw(1.05, 0.98, -0.15, 1.75, 1.3) + 0.012
		box(_root, Vector3(0.02, 0.52, 3.3), Vector3(sx * hw, 1.32, 0.55), glass)
		box(_root, Vector3(0.02, 0.6, 0.02), Vector3(sx * hw, 1.32, -1.1), dark, true)
		box(_root, Vector3(0.012, 1.3, 0.014), Vector3(sx * (hw - 0.005), 0.55, -1.12), dark, true)
		box(_root, Vector3(0.012, 1.3, 0.014), Vector3(sx * (hw - 0.005), 0.55, 0.9), dark, true)
		box(_root, Vector3(0.02, 0.035, 0.15), Vector3(sx * (hw + 0.004), 0.75, 0.7), trim, true)
		box(_root, Vector3(0.18, 0.2, 0.08), Vector3(sx * 1.12, 1.15, -1.95), dark, true)
	box(_root, Vector3(1.3, 0.5, 0.03), Vector3(0, 1.32, 2.61), glass)
	box(_root, Vector3(2.14, 0.22, 0.16), Vector3(0, -0.2, -2.64), trim)
	box(_root, Vector3(2.14, 0.22, 0.16), Vector3(0, -0.2, 2.62), trim)
	box(_root, Vector3(0.52, 0.12, 0.02), Vector3(0, -0.06, -2.73), _shared("plate"), true)
	box(_root, Vector3(0.52, 0.12, 0.02), Vector3(0, -0.06, 2.71), _shared("plate"), true)
	box(_root, Vector3(1.2, 0.18, 0.04), Vector3(0, 0.3, -2.635), dark, true)
	box(_root, Vector3(2.13, 0.06, 4.9), Vector3(0, 0.6, 0.1), _shared("white"))
	var hw_door := _hw(1.05, 0.98, -0.15, 1.75, 0.5)
	var door := _door(v, body, [-1.97, -1.15, -0.26, 1.02, 1.5], hw_door, Vector2(0.95, 0.95), 0.0, 1.5, true)
	var wheel := _steering(v, Vector3(-0.45, 1.0, -1.95))
	return {"lights": {"hx": 0.7, "hy": 0.3, "hz": -2.62, "by": 0.35, "bz": 2.61}, "door": door,
		"seat": Vector3(-0.45, 0.5, -1.45), "seat2": Vector3(0.45, 0.5, -1.45), "wheel": wheel, "see_through": false, "roof": 1.75}


static func _truck(v: Vehicle, body: StandardMaterial3D) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = v.get_instance_id()
	var cargo := [Color(0.92, 0.92, 0.9), Color(0.7, 0.72, 0.75), Color(0.15, 0.35, 0.6), Color(0.7, 0.2, 0.12), Color(0.2, 0.45, 0.3)][rng.randi() % 5] as Color
	var cargo_mat := StandardMaterial3D.new()
	cargo_mat.albedo_color = cargo
	cargo_mat.roughness = 0.6
	var dark := _shared("dark")
	var trim := _shared("trim")
	var chrome := _shared("chrome")
	var glass := _shared("glass_solid")
	var cab := [Vector2(-3.75, -0.3), Vector2(-3.8, 1.0), Vector2(-3.68, 1.95), Vector2(-3.42, 2.08), Vector2(-1.55, 2.08), Vector2(-1.55, -0.3)]
	_mi(_root, extrude("truck_cab", cab, 1.2, 1.12), Vector3.ZERO, body)
	box(_root, Vector3(2.2, 0.35, 7.4), Vector3(0, -0.12, 0.1), dark)
	beam(_root, Vector3(0, 1.08, -3.81), Vector3(0, 1.88, -3.705), 2.05, 0.03, glass)
	box(_root, Vector3(1.7, 0.6, 0.05), Vector3(0, 0.4, -3.79), dark)
	for k in 4:
		box(_root, Vector3(1.6, 0.04, 0.03), Vector3(0, 0.18 + k * 0.15, -3.82), chrome, true)
	box(_root, Vector3(2.46, 0.25, 0.2), Vector3(0, -0.15, -3.78), trim)
	box(_root, Vector3(0.52, 0.12, 0.02), Vector3(0, -0.15, -3.89), _shared("plate"), true)
	box(_root, Vector3(1.4, 0.12, 0.05), Vector3(0, 2.13, -3.0), _glow_amber(), true)  # tavan lambaları
	for sx in [-1.0, 1.0]:
		box(_root, Vector3(0.05, 0.55, 0.05), Vector3(sx * 1.3, 1.45, -3.45), dark, true)
		box(_root, Vector3(0.06, 0.38, 0.16), Vector3(sx * 1.36, 1.55, -3.48), dark, true)
		box(_root, Vector3(0.02, 0.62, 1.0), Vector3(sx * 1.172, 1.5, -2.55), glass)
	# yakıt deposu ve egzoz
	var tank := CylinderMesh.new()
	tank.top_radius = 0.28
	tank.bottom_radius = 0.28
	tank.height = 0.9
	var tk := _mi(_root, tank, Vector3(-1.05, -0.02, -0.9), chrome, true)
	tk.rotation.x = PI * 0.5
	var ex := CylinderMesh.new()
	ex.top_radius = 0.07
	ex.bottom_radius = 0.07
	ex.height = 1.7
	_mi(_root, ex, Vector3(1.12, 1.35, -1.45), dark, true)
	# kasa ve dikmeleri
	box(_root, Vector3(2.5, 2.8, 5.1), Vector3(0, 1.35, 1.2), cargo_mat)
	box(_root, Vector3(2.52, 0.12, 5.12), Vector3(0, 0.02, 1.2), dark)
	box(_root, Vector3(2.54, 0.08, 5.14), Vector3(0, 2.76, 1.2), trim)
	var rib := cargo_mat.duplicate() as StandardMaterial3D
	rib.albedo_color = cargo.darkened(0.18)
	for k in 7:
		var z := -1.3 + k * 0.835
		for sx in [-1.0, 1.0]:
			box(_root, Vector3(0.04, 2.7, 0.07), Vector3(sx * 1.262, 1.38, z), rib, true)
	box(_root, Vector3(0.03, 2.6, 0.04), Vector3(0, 1.38, 3.76), dark, true)  # arka kapı ayrımı
	var door := _door(v, body, [-3.55, -2.35, -0.2, 1.15, 1.8], 1.16, Vector2(1.1, 1.1), 0.0, 1.8, true)
	var wheel := _steering(v, Vector3(-0.55, 1.25, -3.35))
	return {"lights": {"hx": 0.85, "hy": 0.35, "hz": -3.8, "by": 0.25, "bz": 3.77}, "door": door,
		"seat": Vector3(-0.55, 0.78, -2.95), "seat2": Vector3(0.55, 0.78, -2.95), "wheel": wheel, "see_through": false, "roof": 2.08}


static func _glow_amber() -> StandardMaterial3D:
	if not _mats.has("amber"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.6, 0.1)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.55, 0.1)
		m.emission_energy_multiplier = 1.5
		_mats["amber"] = m
	return _mats["amber"]
