class_name FootballHud
extends CanvasLayer
## Maç göstergeleri: üstte skor ve dakika, mini haritanın yerinde saha, altta nefes ve şut gücü, topa bakan ok.

var football: Football
var _pitch: Pitch
var _over: Over


func _ready() -> void:
	layer = 2
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_pitch = Pitch.new()
	_pitch.football = football
	_pitch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pitch.anchor_top = 1.0
	_pitch.anchor_bottom = 1.0
	_pitch.offset_left = 24.0
	_pitch.offset_top = -236.0
	_pitch.offset_right = 364.0
	_pitch.offset_bottom = -24.0
	root.add_child(_pitch)
	_over = Over.new()
	_over.football = football
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_over)
	visible = false


func _process(_delta: float) -> void:
	var g := football.game
	var on := football.active and football.match_ != null and g.game_state == "play" and g.hud.visible
	if on or visible:
		g.hud._map.visible = not on
		g.hud.move_message(112.0 if on else 28.0)   # skor şeridinin altına
	visible = on
	if on:
		_pitch.queue_redraw()
		_over.queue_redraw()


static func team_color(t: int, f: Football) -> Color:
	var c: Color = Football.HOME_KIT[0] if t == 0 else Football.TEAMS[f.pick][2]
	return Football.TEAMS[f.pick][4] if c.v < 0.4 else c   # siyah forma koyu zeminde seçilmez


## Sahanın kuşbakışı görünüşü; hücum yönü hep sağdır.
class Pitch extends Control:
	var football: Football

	func _draw() -> void:
		var m := football.match_
		var k := (size.x - 16.0) / 45.0
		var c := size * 0.5
		var half := Vector2(FootballSite.HL, FootballSite.HW) * k
		draw_style_box(Ui.box(Color(0.07, 0.24, 0.1, 0.86), 0.0, 6), Rect2(Vector2.ZERO, size))
		var line := Color(Ui.BOYA, 0.55)
		draw_rect(Rect2(c - half, half * 2.0), line, false, 1.5)
		draw_line(c - Vector2(0, half.y), c + Vector2(0, half.y), line, 1.5)
		draw_arc(c, 3.0 * k, 0, TAU, 28, line, 1.5, true)
		for s: float in [-1.0, 1.0]:
			draw_rect(Rect2(c.x + s * half.x - (0.0 if s > 0.0 else 5.0), c.y - FootballSite.GOAL_HW * k, 5.0, FootballSite.GOAL_HW * 2.0 * k), Ui.BOYA)
			draw_arc(c + Vector2(s * half.x, 0), 6.0 * k, PI * 0.5 if s > 0.0 else -PI * 0.5, PI * 1.5 if s > 0.0 else PI * 0.5, 16, line, 1.5, true)
		var at := func(p: Vector3) -> Vector2:
			return c + Vector2(p.x - FootballSite.X, p.z - FootballSite.CENTER.z) * m.side * k
		for o in m.men:
			var p: Vector2 = at.call(o.pos())
			draw_circle(p, 6.0, Color(0.03, 0.04, 0.04, 0.7))
			draw_circle(p, 4.6, FootballHud.team_color(o.team, football))
			if o.user:
				draw_arc(p, 8.0, 0, TAU, 20, Ui.SARI, 2.5, true)
		var b: Vector2 = at.call(football.ball.global_position)
		draw_circle(b, 4.2, Color(0.03, 0.04, 0.04))
		draw_circle(b, 3.1, Color.WHITE)


class Over extends Control:
	var football: Football

	func _draw() -> void:
		var f := football
		if f.state in ["tanitim", "son", "gecis"] and f.last_end == "" and f.clock == 0.0 and f.half == 1:
			_vs()
		else:
			_score()
		if f.state in ["oyun", "basla"]:
			_bars()
			_arrow()

	## TV skor şeridi.
	func _score() -> void:
		var f := football
		var t: Array = Football.TEAMS[f.pick]
		var c := size.x * 0.5
		var y := 20.0
		var h := 46.0
		var side := 190.0
		var mid := 58.0
		draw_rect(Rect2(c - mid - side, y, side, h), Color(Ui.ASFALT, 0.88))
		draw_rect(Rect2(c + mid, y, side, h), Color(Ui.ASFALT, 0.88))
		draw_rect(Rect2(c - mid, y, mid * 2.0, h), Ui.BOYA)
		draw_rect(Rect2(c - mid - side, y, 9.0, h), FootballHud.team_color(0, f))
		draw_rect(Rect2(c + mid + side - 9.0, y, 9.0, h), FootballHud.team_color(1, f))
		var s := "%d - %d" % [f.match_.score[0], f.match_.score[1]]
		Ui.draw(self, Ui.DAR, Vector2(c - Ui.text_w(Ui.DAR, s, 40) * 0.5, y + 37.0), s, 40, Ui.ASFALT, 0)
		Ui.draw(self, Ui.DAR, Vector2(c - mid - side + 24.0, y + 33.0), "YEŞİLTEPE", 28, Ui.BOYA, 0)
		var n: String = t[1]
		Ui.draw(self, Ui.DAR, Vector2(c + mid + side - 24.0 - Ui.text_w(Ui.DAR, n, 28), y + 33.0), n, 28, Ui.BOYA, 0)
		var m := "ALTIN GOL" if f.golden else "%d'" % f.minute()
		var w := Ui.text_w(Ui.DAR, m, 24) + 28.0
		draw_rect(Rect2(c - w * 0.5, y + h, w, 28.0), Ui.SARI if f.golden else Ui.LEVHA)
		Ui.draw(self, Ui.DAR, Vector2(c - w * 0.5 + 14.0, y + h + 22.0), m, 24, Ui.ASFALT if f.golden else Ui.BOYA, 0)

	func _vs() -> void:
		var f := football
		var t: Array = Football.TEAMS[f.pick]
		var y := size.y * 0.78
		var c := size.x * 0.5
		draw_rect(Rect2(c - 420.0, y, 412.0, 62.0), Color(FootballHud.team_color(0, f).darkened(0.25), 0.93))
		draw_rect(Rect2(c + 8.0, y, 412.0, 62.0), Color(FootballHud.team_color(1, f).darkened(0.35), 0.93))
		Ui.draw(self, Ui.DAR, Vector2(c - 34.0 - Ui.text_w(Ui.DAR, "YEŞİLTEPE", 44), y + 47.0), "YEŞİLTEPE", 44, Ui.BOYA, 0)
		Ui.draw(self, Ui.DAR, Vector2(c + 34.0, y + 47.0), Haul._upper(t[0]), 44, Ui.BOYA, 0)

	func _bars() -> void:
		var f := football
		var c := size.x * 0.5
		var y := size.y - 118.0
		# nefes
		var w := 220.0
		draw_rect(Rect2(c - w * 0.5, y + 34.0, w, 7.0), Color(0.03, 0.035, 0.04, 0.6))
		draw_rect(Rect2(c - w * 0.5, y + 34.0, w * f.stamina, 7.0), Ui.KIRMIZI if f.winded else Ui.YESIL)
		if f.charge > 0.0:
			var pw := 300.0
			var k := f.charge
			draw_rect(Rect2(c - pw * 0.5 - 3.0, y - 3.0, pw + 6.0, 22.0), Color(0.03, 0.035, 0.04, 0.75))
			draw_rect(Rect2(c - pw * 0.5, y, pw * k, 16.0), Ui.KIRMIZI if Football.shot_height(k) > FootballSite.GOAL_H - 0.1 else Ui.SARI)
			var top := c - pw * 0.5 + pw * pow((FootballSite.GOAL_H - 0.3) / 2.55, 1.0 / 1.7)
			draw_line(Vector2(top, y - 6.0), Vector2(top, y + 22.0), Ui.BOYA, 2.0)

	## Top ekranda değilse kenarda onu gösteren ok.
	func _arrow() -> void:
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return
		var b := football.ball.global_position
		var back := cam.is_position_behind(b)
		var p := cam.unproject_position(b)
		var area := Rect2(Vector2.ZERO, size).grow(-30.0)
		if not back and area.has_point(p):
			return
		var l := cam.global_basis.inverse() * (b - cam.global_position)
		var d := Vector2(l.x, -l.y)
		if back:
			d = Vector2(l.x, absf(l.z) * 0.6 + 0.1)
		d = d.normalized()
		var c := size * 0.5
		var r := minf(absf((size.x * 0.5 - 70.0) / maxf(absf(d.x), 0.001)), absf((size.y * 0.5 - 130.0) / maxf(absf(d.y), 0.001)))
		var q := c + d * r
		if q.x < 420.0 and q.y > size.y - 300.0:   # saha haritasının üstüne binmesin
			q = Vector2(430.0, q.y) if absf(d.y) > absf(d.x) else Vector2(q.x, size.y - 310.0)
		var n := d.orthogonal()
		draw_colored_polygon(PackedVector2Array([q + d * 24.0, q + n * 14.0 - d * 4.0, q - n * 14.0 - d * 4.0]), Ui.SARI)
		draw_circle(q - d * 18.0, 9.0, Color.WHITE)
		draw_arc(q - d * 18.0, 9.0, 0, TAU, 18, Ui.ASFALT, 2.0, true)
