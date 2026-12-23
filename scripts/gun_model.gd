class_name GunModel
extends Node3D
## Eldeki silahın modeli. Kökü kabzadır (elin tuttuğu yer), namlu -Z yönündedir. Modeller
## Blender'da yapılır (tools/blender/silahlar.py -> assets/models/silahlar/*.glb); dosya yoksa
## aşağıdaki kutu ve silindirlerle kodla çizilir. İkisinin ölçüleri ve namlu ağzı aynıdır.
## Hazır paketin karakterleri iri elli olduğu için onlarda silahlar gerçeğinden büyük çizilir.
##   0 tabanca: kabza, sürgü, namlu ağzı, tetik korkuluğu
##   1 hafif makineli: gövde, namlu, uzun şarjör, kabza, tel dipçik
##   2 pompalı: gövde, uzun namlu ve altında şarjör borusu, ahşap pompa, ahşap dipçik

const METAL := Color(0.11, 0.11, 0.12)
const STEEL := Color(0.26, 0.27, 0.29)
const WOOD := Color(0.46, 0.27, 0.13)

var kind := 0
var muzzle: Marker3D
var two_handed := false
var _body: Node3D  # parçalar bunun altında; türe göre ölçeklenir (kök her kare yeniden hizalanır)
var from_file := false  # Blender modeli yüklendi mi

const MODEL_DIR := "res://assets/models/silahlar/"
const FILES := ["tabanca", "makineli", "pompali"]


static func make(k: int) -> GunModel:
	var g := GunModel.new()
	g.kind = k
	g.name = "Silah"
	g._build()
	return g


func _box(size: Vector3, pos: Vector3, col: Color, rot_x := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = HumanModel.mat(col)
	mi.position = pos
	mi.rotation.x = rot_x
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(mi)


## Z ekseni boyunca uzanan silindir (namlu, boru).
func _tube(radius: float, length: float, pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = length
	cm.radial_segments = 10
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = HumanModel.mat(col)
	mi.position = pos
	mi.rotation.x = PI * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(mi)


func _build() -> void:
	_body = Node3D.new()
	if ModelSet.own_people():  # eller doğal boyda: silah da gerçeğine yakın
		_body.scale = Vector3.ONE * [0.86, 0.86, 0.88][clampi(kind, 0, 2)]
		_body.position = Vector3(0.0, 0.0, -0.01)
	else:
		_body.scale = Vector3.ONE * [1.9, 1.45, 1.1][clampi(kind, 0, 2)]  # iri yumrukta kaybolmasın
		_body.position = Vector3(0.07, -0.03, 0.0)  # yumruğun dış yanından taşsın (+X karakterin sağı)
	add_child(_body)
	two_handed = kind != 0
	if _load_model():
		return
	var tip := Vector3.ZERO
	match kind:
		0:  # tabanca
			_box(Vector3(0.055, 0.15, 0.075), Vector3(0, -0.055, 0.02), METAL, 0.28)
			_box(Vector3(0.06, 0.07, 0.31), Vector3(0, 0.045, -0.085), STEEL)
			_box(Vector3(0.05, 0.02, 0.27), Vector3(0, 0.01, -0.07), METAL)
			_box(Vector3(0.02, 0.045, 0.07), Vector3(0, -0.025, -0.06), METAL)
			_tube(0.016, 0.03, Vector3(0, 0.05, -0.245), METAL)
			tip = Vector3(0, 0.05, -0.27)
		1:  # hafif makineli
			two_handed = true
			_box(Vector3(0.075, 0.11, 0.4), Vector3(0, 0.055, -0.09), METAL)
			_box(Vector3(0.05, 0.02, 0.22), Vector3(0, 0.12, -0.08), STEEL)
			_tube(0.02, 0.16, Vector3(0, 0.07, -0.36), STEEL)
			_box(Vector3(0.045, 0.22, 0.065), Vector3(0, -0.1, -0.13), METAL, -0.12)
			_box(Vector3(0.055, 0.13, 0.07), Vector3(0, -0.045, 0.06), METAL, 0.25)
			_box(Vector3(0.03, 0.03, 0.24), Vector3(0, 0.08, 0.2), STEEL)
			_box(Vector3(0.03, 0.03, 0.2), Vector3(0, 0.0, 0.2), STEEL)
			_box(Vector3(0.055, 0.13, 0.035), Vector3(0, 0.04, 0.32), METAL)
			tip = Vector3(0, 0.07, -0.44)
		_:  # pompalı
			two_handed = true
			_box(Vector3(0.075, 0.11, 0.26), Vector3(0, 0.05, -0.03), METAL)
			_tube(0.024, 0.66, Vector3(0, 0.085, -0.48), STEEL)
			_tube(0.02, 0.52, Vector3(0, 0.035, -0.42), METAL)
			_box(Vector3(0.075, 0.075, 0.2), Vector3(0, 0.035, -0.38), WOOD)
			_box(Vector3(0.055, 0.12, 0.07), Vector3(0, -0.045, 0.07), WOOD, 0.3)
			_box(Vector3(0.065, 0.1, 0.36), Vector3(0, 0.0, 0.26), WOOD, -0.12)
			_box(Vector3(0.07, 0.16, 0.05), Vector3(0, -0.04, 0.44), Color(0.15, 0.1, 0.07), -0.12)
			tip = Vector3(0, 0.085, -0.81)
	muzzle = Marker3D.new()
	muzzle.position = tip
	_body.add_child(muzzle)


## Blender modelini yükler: parçalar _body altına, namlu ağzı modeldeki "Muzzle" boşluğundan.
func _load_model() -> bool:
	var path: String = MODEL_DIR + FILES[clampi(kind, 0, 2)] + ".glb"
	if not ResourceLoader.exists(path):
		return false
	var sc: Node3D = (load(path) as PackedScene).instantiate()
	_body.add_child(sc)
	for mi in sc.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle = Marker3D.new()
	var m := sc.find_child("Muzzle", true, false) as Node3D
	muzzle.position = m.position if m else Vector3(0, 0.06, -0.3)
	_body.add_child(muzzle)
	from_file = true
	return true
