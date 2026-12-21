class_name HeistHud
extends CanvasLayer
## Soygunun içerideki göstergeleri: mini haritanın yerinde kat planı, kuşku çubuğu, çanta ağırlığı,
## ganimet alma halkası ve kasa kadranı.

var heist: Heist
var dial: HeistDial
var _plan: Plan
var _bars: Bars


func _ready() -> void:
	layer = 2
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_plan = Plan.new()
	_plan.heist = heist
	_plan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plan.clip_contents = true
	_plan.anchor_top = 1.0
	_plan.anchor_bottom = 1.0
	_plan.offset_left = 24.0
	_plan.offset_top = -264.0
	_plan.offset_right = 264.0
	_plan.offset_bottom = -24.0
	root.add_child(_plan)
	_bars = Bars.new()
	_bars.heist = heist
	_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_bars)
	dial = HeistDial.new()
	root.add_child(dial)
	dial.offset_left += 330.0  # kasa ve oyuncu ortada görünsün
	dial.offset_right += 330.0
	visible = false


func _process(_delta: float) -> void:
	var on := heist.inside() and heist.site != null and heist.game.game_state == "play" and heist.game.hud.visible
	visible = on
	heist.game.hud._map.visible = not on
	if on:
		_plan.queue_redraw()
		_bars.queue_redraw()


class Bars extends Control:
	var heist: Heist

	func _draw() -> void:
		var f := ThemeDB.fallback_font
		var s := heist.suspicion()
		var w := 340.0
		var o := Vector2(size.x * 0.5 - w * 0.5, 256.0)
		draw_rect(Rect2(o - Vector2(4, 4), Vector2(w + 8, 22)), Color(0, 0, 0, 0.55))
		var col := Color(1.0, 0.25, 0.2) if heist.alarm else Color(0.4, 0.9, 1.0).lerp(Color(1.0, 0.45, 0.15), s)
		if not heist.alarm or fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.4:
			draw_rect(Rect2(o, Vector2(w * s, 14)), col)
		_text(f, o + Vector2(0, -10), "ALARM" if heist.alarm else ("FARK EDİLİYORSUN" if s > 0.05 else "GÖRÜNMÜYORSUN"), w, 18, col.lightened(0.3))
		# çanta
		var b := Vector2(284, size.y - 60)
		draw_rect(Rect2(b, Vector2(180, 14)), Color(0, 0, 0, 0.55))
		draw_rect(Rect2(b, Vector2(180 * minf(heist.bag_load / Heist.BAG_MAX, 1.0), 14)), Color(1.0, 0.8, 0.3))
		draw_string_outline(f, b + Vector2(0, -8), "ÇANTA %d/%d" % [roundi(heist.bag_load), roundi(Heist.BAG_MAX)], HORIZONTAL_ALIGNMENT_LEFT, 180, 18, 6, Color(0, 0, 0, 0.9))
		draw_string(f, b + Vector2(0, -8), "ÇANTA %d/%d" % [roundi(heist.bag_load), roundi(Heist.BAG_MAX)], HORIZONTAL_ALIGNMENT_LEFT, 180, 18)
		if heist.hold_k >= 0:
			var c := size * 0.5 + Vector2(0, 60)
			draw_arc(c, 26.0, 0, TAU, 32, Color(0, 0, 0, 0.6), 9.0, true)
			draw_arc(c, 26.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(heist.hold_t, 0.0, 1.0), 32, Color(1.0, 0.82, 0.3), 7.0, true)

	func _text(f: Font, p: Vector2, t: String, w: float, fs: int, col: Color) -> void:
		draw_string_outline(f, p, t, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 6, Color(0, 0, 0, 0.9))
		draw_string(f, p, t, HORIZONTAL_ALIGNMENT_CENTER, w, fs, col)


## Kat planı (kuzey yukarı). Bekçiler keşif yapıldıysa, masadan bakıldıysa ya da alarmda görünür.
class Plan extends Control:
	var heist: Heist

	func _draw() -> void:
		var site := heist.site
		if site == null:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.09, 0.16, 0.92))
		var k := minf((size.x - 16.0) / site.size.x, (size.y - 16.0) / site.size.y)
		var o := (size - Vector2(site.size) * k) * 0.5
		var cell := Vector2(k + 0.3, k + 0.3)
		for y in site.size.y:
			for x in site.size.x:
				var ch := site.at(Vector2i(x, y))
				var col := Color(0.16, 0.24, 0.36)
				match ch:
					"#": col = Color(0.62, 0.72, 0.86)
					"k", "m": col = Color(0.32, 0.42, 0.56)
					"P": col = Color(0.3, 0.7, 1.0)
					"E", "B": col = Color(0.3, 1.0, 0.5)
					"V": col = Color(0.35, 0.8, 0.45) if site.vault_open else Color(1.0, 0.45, 0.2)
				draw_rect(Rect2(o + Vector2(x, y) * k, cell), col)
		for l in site.loot:
			if not l.taken:
				var c: Vector2i = l.cell
				draw_rect(Rect2(o + (Vector2(c) + Vector2(0.2, 0.2)) * k, Vector2(k, k) * 0.6), {"o": Color(0.75, 0.9, 1.0), "$": Color(0.45, 0.95, 0.45), "a": Color(1.0, 0.82, 0.25)}[l.kind])
		var to_map := func(p: Vector3) -> Vector2: return o + Vector2(p.x - HeistSite.BASE.x, p.z - HeistSite.BASE.z) / HeistSite.C * k
		if site.cams_on():
			for c in site.cams:
				_cone(to_map.call(c.pos), float(c.yaw), HeistSite.CAM_HALF, HeistSite.CAM_SEE / HeistSite.C * k * 0.6, Color(1.0, 0.75, 0.2, 0.35))
		if heist.scouted[heist.target_i] or heist.hacked or heist.alarm:
			for g in heist.crew:
				if is_instance_valid(g):
					var q: Vector2 = to_map.call(g.global_position)
					if g.up() and not g.hostile:
						var d := g.facing()
						_cone(q, atan2(d.x, d.z), HeistGuard.HALF, HeistGuard.SEE / HeistSite.C * k * 0.6, Color(0.5, 0.85, 1.0, 0.35))
					draw_circle(q, 4.0, (Color(1.0, 0.3, 0.25) if g.up() else Color(0.5, 0.5, 0.5)))
		var w := heist.game.walker
		if is_instance_valid(w):
			var q: Vector2 = to_map.call(w.global_position)
			var fd := w.facing()
			var f := Vector2(fd.x, fd.z).normalized()
			var r := f.orthogonal()
			draw_colored_polygon(PackedVector2Array([q + f * 8.0, q - f * 5.0 + r * 5.0, q - f * 5.0 - r * 5.0]), Color.WHITE)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.8), false, 3.0)

	func _cone(p: Vector2, yaw: float, half: float, r: float, col: Color) -> void:
		var pts := PackedVector2Array([p])
		for i in 5:
			var a := yaw - half + half * 2.0 * i / 4.0
			pts.append(p + Vector2(sin(a), cos(a)) * r)
		draw_colored_polygon(pts, col)
