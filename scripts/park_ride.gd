class_name ParkRide
extends Node3D
## Lunapark'taki oyuncakların ortağı. Oyuncu yokken kendi kendine çalışır (idle), binince Lunapark sürer (tick).
## Hareketler _process'te ilerler, bu yüzden fizik ara değerlemesi kapalıdır.

var park: Lunapark              # oyuncu bindiyse
var done := false
var wide := false               # C: dışarıdan bakan kamera
var rng := RandomNumberGenerator.new()
var _look := Vector2.ZERO       # fareyle etrafa bakış (yaw, pitch)
var _look_t := 0.0


## Koltuğa oturan insan; model -Z'ye baktığı için +Z'ye giden taşıtta döndürülür.
func sit(parent: Node3D, at_: Vector3, from: HumanModel, seed_ := 0) -> HumanModel:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var m := HumanModel.seated(from, null if from else r)
	m.position = at_
	m.rotation.y = PI
	parent.add_child(m)
	m.limit_range(110.0)
	return m


## Çalışanlar ve müşteriler: oyuncu ilk yaklaştığında bir kez kurulur (açılışı uzatmasın).
func people() -> void:
	pass


func board(p: Lunapark) -> void:
	park = p
	done = false
	wide = false
	_look = Vector2.ZERO
	var cam := p.game.camera
	cam.yaw = 0.0
	cam._pitch = 0.0


func leave() -> void:
	park = null


func idle(_delta: float) -> void:
	pass


func tick(_delta: float) -> void:
	pass


func view() -> Transform3D:
	return global_transform


## {puan, bilet, satir: Array[String], foto: Texture2D}
func result() -> Dictionary:
	return {}


## Koltuktan bakış: fareyle dönen baş; fare durunca 1,2 sn sonra öne döner.
func turn_head(seat: Transform3D, delta: float, lim := Vector2(2.4, 1.0)) -> Transform3D:
	var cam := park.game.camera
	if cam.yaw != 0.0 or cam._pitch != 0.0:
		_look = Vector2(clampf(_look.x + cam.yaw, -lim.x, lim.x), clampf(_look.y + cam._pitch, -lim.y, lim.y))
		cam.yaw = 0.0
		cam._pitch = 0.0
		_look_t = 1.2
	_look_t -= delta
	if _look_t < 0.0:
		_look *= exp(-delta * 3.0)
	return seat * Transform3D(Basis(Vector3.UP, _look.x) * Basis(Vector3.RIGHT, _look.y), Vector3.ZERO)
