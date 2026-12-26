class_name PrisonHud
extends CanvasLayer
## Cezaevindeki göstergeler: mini haritanın yerinde kat planı, kuşku çubuğu, basılı tutma halkası.

var prison: Prison
var _plan: Plan
var _bars: Bars


func _ready() -> void:
	layer = 2
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_plan = Plan.new()
	_plan.prison = prison
	_plan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plan.clip_contents = true
	_plan.anchor_top = 1.0
	_plan.anchor_bottom = 1.0
	_plan.offset_left = 24.0
	_plan.offset_top = -274.0
	_plan.offset_right = 344.0
	_plan.offset_bottom = -24.0
	root.add_child(_plan)
	_bars = Bars.new()
	_bars.prison = prison
	_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_bars)
	visible = false


func _process(_delta: float) -> void:
	var on := prison.inside() and prison.site != null and prison.game.game_state == "play" and prison.game.hud.visible
	if on or visible:
		prison.game.hud._map.visible = not on
	visible = on
	if on:
		_plan.queue_redraw()
		_bars.queue_redraw()


class Bars extends Control:
	var prison: Prison

	func _draw() -> void:
		var s := prison.suspicion()
		var w := 380.0
		var o := Vector2(size.x * 0.5 - w * 0.5, 146.0)
		var col := Ui.KIRMIZI if prison.chase else (Ui.BOYA if s <= 0.05 else Ui.SARI.lerp(Ui.KIRMIZI, clampf(s * 1.3 - 0.3, 0.0, 1.0)))
		var on := not prison.chase or fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.4
		if prison.chase or s > 0.05:
			var t := "KOVALANIYORSUN" if prison.chase else "FARK EDİLİYORSUN"
			Ui.draw(self, Ui.DAR, Vector2(size.x * 0.5 - Ui.text_w(Ui.DAR, t, 30) * 0.5, o.y - 14.0), t, 30, col, 6)
			var n := 12
			var dw := w / n
			for i in n:
				var x := o.x + i * dw
				for part: Array in [[1.0, Color(0.03, 0.035, 0.04, 0.6)], [clampf(s * n - i, 0.0, 1.0), col if on else Color(col, 0.25)]]:
					var pw: float = (dw - 7.0) * float(part[0])
					if pw > 0.5:
						draw_colored_polygon(PackedVector2Array([Vector2(x + 9, o.y), Vector2(x + 9 + pw, o.y), Vector2(x + pw, o.y + 13), Vector2(x, o.y + 13)]), part[1])
		if prison.hold != "":
			var c := size * 0.5 + Vector2(0, 60)
			draw_arc(c, 26.0, 0, TAU, 32, Color(Ui.ASFALT, 0.75), 11.0, true)
			draw_arc(c, 26.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(prison.hold_t, 0.0, 1.0), 32, Ui.SARI, 7.0, true)


## Kat planı (kuzey yukarı): yasak yerler koyu, gardiyanlar görüş alanıyla, alınacaklar sarı noktayla.
class Plan extends Control:
	var prison: Prison

	func _draw() -> void:
		var site := prison.site
		if site == null:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(Ui.LEVHA.darkened(0.62), 0.95))
		var k := minf((size.x - 14.0) / site.size.x, (size.y - 14.0) / site.size.y)
		var o := (size - Vector2(site.size) * k) * 0.5
		var cell := Vector2(k + 0.3, k + 0.3)
		for y in site.size.y:
			for x in site.size.x:
				var col := Ui.LEVHA.darkened(0.12)
				match site.at(Vector2i(x, y)):
					"W": col = Color(0.62, 0.62, 0.6)
					"#": col = Ui.BOYA
					"P": col = Color(0.55, 0.6, 0.65)
					"K": col = Color(0.3, 1.0, 0.5) if site.door_open else Color(1.0, 0.45, 0.2)
					"G": col = Color(0.3, 1.0, 0.5) if site.gate_open else Color(1.0, 0.45, 0.2)
					"F": col = Color(0.3, 1.0, 0.5) if site.fence_cut and y == PrisonSite.FENCE.y else Color(0.4, 0.62, 0.72)
					"c": col = Color(0.75, 0.4, 0.12)
					"b", "x", "k": col = Color(0.36, 0.42, 0.46)
					"r", ";": col = Color(0.33, 0.14, 0.14) if not prison.items.uniforma else Ui.LEVHA.darkened(0.35)
				draw_rect(Rect2(o + Vector2(x, y) * k, cell), col)
		var to_map := func(p: Vector3) -> Vector2: return o + Vector2(p.x - site.base.x, p.z - site.base.z) / HeistSite.C * k
		if site.night and site.dark <= 0.0:
			for b in site.beams:
				draw_circle(to_map.call(b.at), PrisonSite.BEAM_R / HeistSite.C * k, Color(1.0, 0.95, 0.6, 0.45))
		var its := prison.items
		for e: Array in [[PrisonSite.SPOON, not its.kasik and prison.dig < 1.0], [PrisonSite.BASKET, not its.uniforma], [PrisonSite.BENCH, not its.ip], [PrisonSite.POSTER, its.kasik or prison.dig >= 1.0],
				[PrisonSite.SOIL, prison.soil > 0.0], [PrisonSite.GATE, its.kart], [PrisonSite.ROPE, its.ip], [PrisonSite.PANEL, its.ip and site.dark <= 0.0],
				[PrisonSite.LOCKER, not its.makas], [PrisonSite.FENCE, its.makas and not site.fence_cut]]:
			if e[1]:
				var q: Vector2 = to_map.call(site.center(e[0]))
				draw_circle(q, 5.5, Color(0, 0, 0, 0.7))
				draw_circle(q, 4.0, Ui.SARI)
		if not site.night:  # Dayı ve Fitil: adlarının baş harfi
			for i in prison.inmates:
				if is_instance_valid(i) and i.title != "":
					var q: Vector2 = to_map.call(i.global_position)
					draw_circle(q, 7.0, Prison.COLOR)
					Ui.draw(self, Ui.DAR, q + Vector2(-Ui.text_w(Ui.DAR, i.title[0], 14) * 0.5, 5.0), i.title[0], 14, Color.BLACK, 0)
		for g in prison.guards:
			if is_instance_valid(g):
				var q: Vector2 = to_map.call(g.global_position)
				var d := g.facing()
				var yaw := atan2(d.x, d.z)
				var pts := PackedVector2Array([q])
				for i in 5:
					var a := yaw - HeistGuard.HALF + HeistGuard.HALF * 2.0 * i / 4.0
					pts.append(q + Vector2(sin(a), cos(a)) * HeistGuard.SEE / HeistSite.C * k * 0.7)
				draw_colored_polygon(pts, Color(1.0, 0.35, 0.3, 0.4) if g.chasing else Color(0.5, 0.85, 1.0, 0.35))
				draw_circle(q, 4.0, Color(1.0, 0.3, 0.25))
		var w := prison.game.walker
		if is_instance_valid(w):
			var q: Vector2 = to_map.call(w.global_position)
			var fd := w.facing()
			var f := Vector2(fd.x, fd.z).normalized()
			var r := f.orthogonal()
			draw_colored_polygon(PackedVector2Array([q + f * 8.0, q - f * 5.0 + r * 5.0, q - f * 5.0 - r * 5.0]), Color.WHITE)
		draw_rect(Rect2(Vector2.ZERO, size), Ui.BOYA, false, 6.0)
