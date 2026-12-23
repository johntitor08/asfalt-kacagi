class_name HeistDial
extends Control
## Kasa kadranı: ibre döner, renkli dilimin üstündeyken E'ye basınca bir pim oturur ve ibre yön değiştirip
## hızlanır. Dilimin dışında basmak ses çıkarır ve son pimi düşürür.

signal pressed(ok: bool)
signal opened

const R := 130.0

var need := 3
var done := 0
var angle := 0.0
var zone := 1.0
var half := 0.3
var speed := 2.0
var active := false
var _dir := 1.0
var _flash := 0.0
var _bad := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -160.0
	offset_top = -200.0
	offset_right = 160.0
	offset_bottom = 160.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func begin(pins: int, easy: bool) -> void:
	need = pins
	done = 0
	half = 0.42 if easy else 0.27
	speed = 2.0
	angle = 0.0
	_dir = 1.0
	active = true
	visible = true
	_new_zone()


func stop() -> void:
	active = false
	visible = false


func _new_zone() -> void:
	zone = wrapf(angle + _dir * _rng.randf_range(1.8, 4.2), -PI, PI)


func in_zone() -> bool:
	return absf(wrapf(angle - zone, -PI, PI)) <= half


func press() -> bool:
	var ok := in_zone()
	_flash = 0.25
	_bad = not ok
	if ok:
		done += 1
		_dir = -_dir
		speed += 0.35
		Sfx.play("dial", Vector3.INF, -2.0, 1.0 + done * 0.08)
	else:
		done = maxi(done - 1, 0)
		Sfx.play("dry", Vector3.INF, 0.0, 0.8)
	pressed.emit(ok)
	if done >= need:
		stop()
		opened.emit()
	elif active:
		_new_zone()
	return ok


func step(delta: float) -> void:
	angle = wrapf(angle + _dir * speed * delta, -PI, PI)
	_flash = maxf(_flash - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	var c := Vector2(160, 160)
	draw_circle(c, R + 20.0, Color(Ui.ASFALT, 0.93))
	draw_arc(c, R + 17.0, 0, TAU, 96, Ui.BOYA, 4.0, true)
	draw_arc(c, R, 0, TAU, 96, Color(0.24, 0.25, 0.27), 15.0, true)
	for k in 60:
		var a := TAU * k / 60.0
		var v := Vector2(cos(a), sin(a))
		draw_line(c + v * (R - 14.0), c + v * (R - (28.0 if k % 5 == 0 else 20.0)), Color(Ui.BOYA, 0.95 if k % 5 == 0 else 0.5), 2.5, true)
	draw_arc(c, R, zone - half, zone + half, 24, Ui.YESIL if in_zone() else Ui.SARI, 15.0, true)
	var n := Vector2(cos(angle), sin(angle))
	draw_line(c, c + n * (R + 4.0), Ui.KIRMIZI, 6.0, true)
	draw_circle(c, 28.0, Ui.BOYA if _flash <= 0.0 else (Ui.KIRMIZI if _bad else Ui.YESIL), true, -1.0, true)
	draw_circle(c, 20.0, Ui.ASFALT, true, -1.0, true)
	for k in need:
		var p := c + Vector2((k - (need - 1) * 0.5) * 30.0, 62.0)
		draw_circle(p, 10.0, Ui.YESIL if k < done else Color(0.3, 0.31, 0.33), true, -1.0, true)
