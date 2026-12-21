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
	var f := ThemeDB.fallback_font
	draw_circle(c, R + 18.0, Color(0.05, 0.05, 0.07, 0.86))
	draw_arc(c, R, 0, TAU, 64, Color(0.55, 0.58, 0.62), 12.0, true)
	for k in 60:
		var a := TAU * k / 60.0
		var v := Vector2(cos(a), sin(a))
		draw_line(c + v * (R - 14.0), c + v * (R - (26.0 if k % 5 == 0 else 19.0)), Color(0.85, 0.85, 0.85, 0.8), 2.0)
	draw_arc(c, R, zone - half, zone + half, 24, Color(0.3, 1.0, 0.5) if in_zone() else Color(1.0, 0.8, 0.25), 14.0, true)
	var n := Vector2(cos(angle), sin(angle))
	draw_line(c, c + n * (R - 4.0), Color(1.0, 0.3, 0.25), 5.0, true)
	draw_circle(c, 26.0, Color(0.75, 0.6, 0.28) if _flash <= 0.0 else (Color(1.0, 0.3, 0.2) if _bad else Color(0.3, 1.0, 0.5)))
	for k in need:
		var p := c + Vector2((k - (need - 1) * 0.5) * 30.0, 58.0)
		draw_circle(p, 10.0, Color(0.3, 1.0, 0.5) if k < done else Color(0.3, 0.3, 0.33))
		draw_arc(p, 10.0, 0, TAU, 20, Color(0, 0, 0, 0.8), 2.0)
	var t := "E: ibre dilimdeyken bas   ·   uzaklaş: bırak"
	draw_string_outline(f, Vector2(-60, 340), t, HORIZONTAL_ALIGNMENT_CENTER, 440, 20, 6, Color(0, 0, 0, 0.9))
	draw_string(f, Vector2(-60, 340), t, HORIZONTAL_ALIGNMENT_CENTER, 440, 20, Color(1.0, 0.92, 0.6))
