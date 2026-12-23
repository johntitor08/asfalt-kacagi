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
	_plan.offset_top = -284.0
	_plan.offset_right = 284.0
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
		var s := heist.suspicion()
		var w := 380.0
		var o := Vector2(size.x * 0.5 - w * 0.5, 146.0)
		var col := Ui.KIRMIZI if heist.alarm else (Ui.BOYA if s <= 0.05 else Ui.SARI.lerp(Ui.KIRMIZI, clampf(s * 1.3 - 0.3, 0.0, 1.0)))
		var on := not heist.alarm or fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.4
		var t := "ALARM" if heist.alarm else ("FARK EDİLİYORSUN" if s > 0.05 else "GÖRÜNMÜYORSUN")
		Ui.draw(self, Ui.DAR, Vector2(size.x * 0.5 - Ui.text_w(Ui.DAR, t, 30) * 0.5, o.y - 14.0), t, 30, col, 6)
		_lane(o, w, 13.0, 12, 1.0 if heist.alarm else s, col if on else Color(col, 0.25))
		# çanta: kat planının üstünde
		var b := Vector2(26, size.y - 312.0)
		Ui.draw(self, Ui.METIN, b + Vector2(0, -14), "Çanta", 20, Color(Ui.BOYA, 0.85))
		Ui.draw(self, Ui.DAR, b + Vector2(58, -14), "%d/%d" % [roundi(heist.bag_load), roundi(Heist.BAG_MAX)], 28, Ui.BOYA)
		_lane(b, 190.0, 12.0, 8, minf(heist.bag_load / Heist.BAG_MAX, 1.0), Ui.SARI)
		if heist.hold_k >= 0:
			var c := size * 0.5 + Vector2(0, 60)
			draw_arc(c, 26.0, 0, TAU, 32, Color(Ui.ASFALT, 0.75), 11.0, true)
			draw_arc(c, 26.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(heist.hold_t, 0.0, 1.0), 32, Ui.SARI, 7.0, true)

	## Ui.LaneBar ile aynı görünüm.
	func _lane(at: Vector2, w: float, h: float, n: int, k: float, col: Color) -> void:
		var skew := h * 0.7
		var gap := h * 0.55
		var dw := (w - skew - gap * (n - 1)) / n
		for i in n:
			var x := at.x + i * (dw + gap)
			for part: Array in [[1.0, Color(0.03, 0.035, 0.04, 0.6)], [clampf(k * n - i, 0.0, 1.0), col]]:
				var pw: float = dw * float(part[0])
				if pw > 0.5:
					draw_colored_polygon(PackedVector2Array([Vector2(x + skew, at.y), Vector2(x + skew + pw, at.y), Vector2(x + pw, at.y + h), Vector2(x, at.y + h)]), part[1])


## Kat planı (kuzey yukarı). Bekçiler keşif yapıldıysa, masadan bakıldıysa ya da alarmda görünür.
class Plan extends Control:
	var heist: Heist

	func _draw() -> void:
		var site := heist.site
		if site == null:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(Ui.LEVHA.darkened(0.62), 0.95))
		var k := minf((size.x - 16.0) / site.size.x, (size.y - 16.0) / site.size.y)
		var o := (size - Vector2(site.size) * k) * 0.5
		var cell := Vector2(k + 0.3, k + 0.3)
		for y in site.size.y:
			for x in site.size.x:
				var ch := site.at(Vector2i(x, y))
				var col := Ui.LEVHA.darkened(0.3)
				match ch:
					"#": col = Ui.BOYA
					"k", "m": col = Color(0.4, 0.55, 0.75)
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
			draw_colored_polygon(PackedVector2Array([q + f * 8.0, q - f * 5.0 + r * 5.0, q - f * 5.0 - r * 5.0]), Ui.SARI)
		draw_rect(Rect2(Vector2.ZERO, size), Ui.BOYA, false, 6.0)

	func _cone(p: Vector2, yaw: float, half: float, r: float, col: Color) -> void:
		var pts := PackedVector2Array([p])
		for i in 5:
			var a := yaw - half + half * 2.0 * i / 4.0
			pts.append(p + Vector2(sin(a), cos(a)) * r)
		draw_colored_polygon(pts, col)
