class_name LunaparkHud
extends CanvasLayer
## Lunapark göstergeleri: cesaret puanı, mide ve kuvvet (tren, kule), sıralama (pist), nişangâh, süre ve mermi
## (poligon), uçuşan puanlar, inince fotoğraflı sonuç kartı, meydandayken bilet sayısı.

var park: Lunapark
var _over: Over
var _hid := false                # mini haritayı biz gizledik


func _ready() -> void:
	layer = 2
	_over = Over.new()
	_over.park = park
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_over)
	visible = false


func _process(_delta: float) -> void:
	var g := park.game
	var play := g.game_state == "play" and g.hud.visible
	var w := g.walker
	var here := is_instance_valid(w) and LunaparkSite.inside(w.global_position)
	var on := play and (park.active or park.card_t > 0.0 or here)
	if play and (park.active or _hid):
		g.hud._map.visible = not park.active
		g.hud.move_message(112.0 if park.active else 28.0)
		_hid = park.active
	visible = on
	if on:
		_over.queue_redraw()


class Over extends Control:
	var park: Lunapark

	func _draw() -> void:
		if park.active:
			match park.ride:
				"tren", "kule":
					_thrill()
				"pist":
					_rink()
				"poligon":
					_gallery()
			_pops()
			_keys()
		elif park.card_t <= 0.0 and not park.open:
			_tickets()
		if park.card_t > 0.0 and not park.card.is_empty() and not (park.active and not park._busy):
			_card()

	func _text(at: Vector2, s: String, size_: int, col: Color, align := 0.0, outline := 5) -> void:
		Ui.draw(self, Ui.DAR, at - Vector2(Ui.text_w(Ui.DAR, s, size_) * align, 0), s, size_, col, outline)

	func _tickets() -> void:
		var s := "%d BİLET" % park.tickets
		var w := Ui.text_w(Ui.DAR, s, 28) + 44.0
		var at := Vector2(24.0, size.y - 372.0)
		draw_colored_polygon(_stub(Rect2(at, Vector2(w, 42.0))), Ui.SARI)
		_text(at + Vector2(22.0, 31.0), s, 28, Ui.ASFALT, 0.0, 0)

	## Yanları çentikli bilet biçimi.
	func _stub(r: Rect2) -> PackedVector2Array:
		var p := PackedVector2Array()
		var m := r.get_center().y
		p.append_array([r.position, Vector2(r.end.x, r.position.y)])
		for k in 7:
			var a := -PI * 0.5 - PI * k / 6.0
			p.append(Vector2(r.end.x, m) + Vector2(cos(a), sin(a)) * 7.0)
		p.append_array([r.end, Vector2(r.position.x, r.end.y)])
		for k in 7:
			var a := PI * 0.5 - PI * k / 6.0
			p.append(Vector2(r.position.x, m) + Vector2(cos(a), sin(a)) * 7.0)
		return p

	func _big_score(v: int, name_: String) -> void:
		var c := size.x * 0.5
		_text(Vector2(c, 78.0), Economy.fmt(v).substr(1), 64, Ui.BOYA, 0.5, 8)
		_text(Vector2(c, 104.0), name_, 22, Ui.SARI, 0.5)

	func _thrill() -> void:
		var th: Thrill = park.cur.get("thrill")
		var c := size.x * 0.5
		var y := size.y - 74.0
		_big_score(roundi(th.score), "CESARET")
		# mide: dolunca taşar
		var w := 340.0
		var full := th.belly
		var col := Ui.YESIL.lerp(Ui.SARI, clampf(full * 2.0, 0.0, 1.0)).lerp(Ui.KIRMIZI, clampf(full * 2.0 - 1.0, 0.0, 1.0))
		if th.sick > 0.0:
			col = Ui.KIRMIZI if fmod(th.sick, 0.4) < 0.2 else Color(0.5, 0.7, 0.2)
		draw_rect(Rect2(c - w * 0.5 - 3.0, y - 3.0, w + 6.0, 20.0), Color(0.03, 0.035, 0.04, 0.75))
		draw_rect(Rect2(c - w * 0.5, y, w * clampf(full, 0.0, 1.0), 14.0), col)
		_text(Vector2(c - w * 0.5 - 14.0, y + 15.0), "MİDE", 24, Ui.BOYA, 1.0)
		var st := "ELLER HAVADA" if th.hands else ("BULANTI" if th.sick > 0.0 else "BOŞLUK: ELLERİNİ KALDIR")
		_text(Vector2(c, y - 16.0), st, 26, Ui.SARI if th.hands else Ui.BOYA, 0.5)
		# hız ve kuvvet
		var v: float = absf(park.cur.get("v"))
		var g: float = park.cur.get("gy") if park.ride == "kule" else (park.cur.get("g") as Vector2).y
		var x := size.x - 40.0
		var by := size.y - 136.0      # can çubuğunun üstünde
		_text(Vector2(x, by + 2.0), "%d" % roundi(v * 3.6), 60, Ui.BOYA, 1.0, 8)
		_text(Vector2(x, by + 28.0), "KM/SA", 20, Ui.BOYA, 1.0)
		_text(Vector2(x - 150.0, by + 2.0), ("%.1f" % g).replace("-0.0", "0.0"), 60, Ui.SARI if g < 0.4 else (Ui.KIRMIZI if g > 3.6 else Ui.BOYA), 1.0, 8)
		_text(Vector2(x - 150.0, by + 28.0), "G", 20, Ui.BOYA, 1.0)

	func _clock(t: float) -> void:
		var c := size.x * 0.5
		var s := "%d" % ceili(t)
		draw_rect(Rect2(c - 46.0, 20.0, 92.0, 58.0), Ui.KIRMIZI if t < 10.0 else Ui.ASFALT)
		_text(Vector2(c, 66.0), s, 50, Ui.BOYA, 0.5, 0)

	func _rink() -> void:
		var r := park.site().rink
		_clock(r.clock)
		if r.state == "say":
			_text(Vector2(size.x * 0.5, size.y * 0.45), str(3 - int(r._t)), 150, Ui.SARI, 0.5, 12)
		var x := 24.0
		var y := size.y - 24.0 - 7 * 32.0
		var k := 0
		for i: int in r.ranking():
			var me := i == 0
			draw_rect(Rect2(x, y + k * 32.0, 250.0, 29.0), Ui.SARI if me else Color(Ui.ASFALT, 0.82))
			draw_rect(Rect2(x, y + k * 32.0, 8.0, 29.0), BumperRink.COLS[i])
			var col := Ui.ASFALT if me else Ui.BOYA
			_text(Vector2(x + 20.0, y + k * 32.0 + 22.0), Haul._upper(BumperRink.NAMES[i]), 22, col, 0.0, 0)
			_text(Vector2(x + 236.0, y + k * 32.0 + 22.0), str(r.cars[i].points), 22, col, 1.0, 0)
			k += 1

	func _gallery() -> void:
		var r := park.site().gallery
		var c := size * 0.5
		_clock(r.clock)
		# nişangâh
		var hot := r.trace()
		var col := Ui.BOYA if hot == null else (Ui.KIRMIZI if hot.kind == "panda" else Ui.SARI)
		for a in 4:
			var d := Vector2.RIGHT.rotated(PI * 0.5 * a)
			draw_line(c + d * 9.0, c + d * 20.0, Color(0, 0, 0, 0.6), 5.0)
			draw_line(c + d * 9.0, c + d * 20.0, col, 2.5)
		draw_circle(c, 2.5, col)
		_text(Vector2(size.x - 40.0, size.y - 176.0), str(r.score), 64, Ui.BOYA, 1.0, 8)
		_text(Vector2(size.x - 40.0, size.y - 148.0), "PUAN" if r.mult() == 1 else "PUAN   x%d" % r.mult(), 24, Ui.SARI, 1.0)
		for k in ShootingGallery.CLIP:   # mantarlar
			var at := Vector2(size.x - 52.0 - k * 22.0, size.y - 128.0)
			draw_rect(Rect2(at, Vector2(12.0, 22.0)), Color(0.86, 0.62, 0.36) if k < r.ammo and r.reload <= 0.0 else Color(0, 0, 0, 0.45))

	func _pops() -> void:
		var y := size.y * 0.3
		for k in range(park.pops.size() - 1, -1, -1):
			var p: Array = park.pops[k]
			var a := clampf(float(p[2]) * 2.5, 0.0, 1.0)
			_text(Vector2(size.x * 0.5, y - (1.3 - float(p[2])) * 34.0), p[0], 38, Color(p[1] as Color, a), 0.5, 7)
			y += 42.0

	func _keys() -> void:
		if park._busy:
			return
		var s: String = {"tren": "Boşluk: eller havaya   ·   C: dışarıdan bak   ·   Backspace: in", "kule": "Boşluk: eller havaya   ·   C: dışarıdan bak   ·   Backspace: in",
			"pist": "W S: ileri, geri   ·   A D: direksiyon   ·   Backspace: in", "poligon": "Sol tık: ateş   ·   R: doldur   ·   Backspace: bırak", "at": "Boşluk: eller havaya   ·   C: uzaktan bak   ·   E: in"}[park.ride]
		var w := Ui.text_w(Ui.METIN, s, 18)
		Ui.draw(self, Ui.METIN, Vector2((size.x - w) * 0.5, size.y - 18.0), s, 18, Color(Ui.BOYA, 0.85), 5)

	func _card() -> void:
		var d := park.card
		var a := clampf(minf(park.card_t * 2.0, (9.0 - park.card_t) * 3.0), 0.0, 1.0)
		var photo: Texture2D = d.get("foto")
		var w := 460.0
		var h := 236.0 + (288.0 if photo else 0.0)
		var o := Vector2(size.x - w - 32.0, (size.y - h) * 0.42 + (1.0 - a) * 24.0)
		draw_rect(Rect2(o + Vector2(6, 8), Vector2(w, h)), Color(0, 0, 0, 0.35 * a))
		draw_rect(Rect2(o, Vector2(w, h)), Color(Ui.BOYA, a))
		var y := o.y
		var ink := Color(Ui.ASFALT, a)
		if photo:
			draw_texture_rect(photo, Rect2(o + Vector2(14, 14), Vector2(w - 28.0, 270.0)), false, Color(1, 1, 1, a))
			y += 288.0
		_text(Vector2(o.x + 24.0, y + 44.0), Haul._upper(d.ad), 34, ink, 0.0, 0)
		_text(Vector2(o.x + w - 24.0, y + 66.0), Economy.fmt(int(d.puan)).substr(1), 62, ink, 1.0, 0)
		if d.rekor:
			var s := "YENİ REKOR"
			var rw := Ui.text_w(Ui.DAR, s, 22) + 20.0
			draw_rect(Rect2(o.x + 24.0, y + 56.0, rw, 28.0), Color(Ui.KIRMIZI, a))
			_text(Vector2(o.x + 34.0, y + 78.0), s, 22, Color(Ui.BOYA, a), 0.0, 0)
		elif int(d.eski) > 0:
			_text(Vector2(o.x + 24.0, y + 78.0), "REKOR  %s" % Economy.fmt(int(d.eski)).substr(1), 22, Color(ink, 0.65 * a), 0.0, 0)
		var ly := y + 116.0
		for s: String in d.satir:
			Ui.draw(self, Ui.METIN, Vector2(o.x + 24.0, ly), s, 21, ink, 0)
			ly += 29.0
		draw_colored_polygon(_stub(Rect2(o.x + 24.0, o.y + h - 56.0, w - 48.0, 40.0)), Color(Ui.SARI, a))
		_text(Vector2(o.x + 46.0, o.y + h - 26.0), "+%d BİLET" % int(d.bilet), 28, ink, 0.0, 0)
		_text(Vector2(o.x + w - 46.0, o.y + h - 27.0), "TOPLAM %d" % park.tickets, 22, ink, 1.0, 0)
