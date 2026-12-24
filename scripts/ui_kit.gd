class_name Ui
extends RefCounted
## Arayüzün ortak dili: karayolu. Yol çizgisi harfleri (tools/yazi_tipi.py), asfalt zemin, sarı ve beyaz yol
## boyası, mavi yön levhası, plaka. Menü ve göstergeler renkleri ve parçaları buradan alır.

const DAR := preload("res://assets/yazi/asfalt_dar.ttf")   # başlık, sayı, etiket
const METIN := preload("res://assets/yazi/asfalt.ttf")     # uzun yazı

const ASFALT := Color(0.086, 0.094, 0.106)
const BOYA := Color(0.96, 0.95, 0.91)
const SARI := Color(1.0, 0.76, 0.05)
const LEVHA := Color(0.035, 0.25, 0.55)
const KIRMIZI := Color(0.93, 0.24, 0.18)
const YESIL := Color(0.32, 0.83, 0.47)


static func box(col: Color, margin := 0.0, radius := 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


## Oyun görüntüsünün üstüne yazılan etiket: kalın kontur yerine yumuşak gölge.
static func label(parent: Node, size: int, align := HORIZONTAL_ALIGNMENT_LEFT, font: Font = METIN, col := BOYA) -> Label:
	var l := Label.new()
	l.horizontal_alignment = align
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", maxi(4, size / 9))
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.035, 0.04, 0.6))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


static func place(c: Control, anchor: Vector2, r: Rect2) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.end.x
	c.offset_bottom = r.end.y


## Bir köşeden içeri doğru sönen koyuluk: göstergeler aydınlık sahnede de okunur.
static func corner_shade(parent: Node, corner: Vector2, size: Vector2, alpha: float) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0.03, 0.035, 0.045, alpha))
	g.set_color(1, Color(0.03, 0.035, 0.045, 0.0))
	g.add_point(0.45, Color(0.03, 0.035, 0.045, alpha * 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 128
	t.height = 128
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = corner
	t.fill_to = Vector2(1.0 - corner.x, corner.y)
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(r, corner, Rect2(-corner * size, size))
	parent.add_child(r)
	return r


static func text_w(font: Font, text: String, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Yazıyı gölgeli çizer; at sol taban çizgisidir.
static func draw(c: Control, font: Font, at: Vector2, text: String, size: int, col: Color, outline := 5) -> void:
	if outline > 0:
		c.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(0.03, 0.035, 0.04, 0.6 * col.a))
	c.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## Uzaklık, levhalardaki gibi: 850 m, 1,2 km, 14 km.
static func distance(m: float) -> String:
	if m < 1000.0:
		return "%d m" % (roundi(m / 10.0) * 10)
	return ("%.1f km" % (m / 1000.0)).replace(".", ",") if m < 9950.0 else "%d km" % roundi(m / 1000.0)


# ---------------------------------------------------------------- parçalar

## "E: Evine gir   ·   F: Araca bin" gibi yazıları tuş kapaklarıyla çizen satır. Sığmazsa alt satıra geçer.
class KeyRow extends Control:
	const NAMED := ["WASD", "Boşluk", "Shift", "Enter", "Esc", "Backspace", "Fare", "Sağ tık", "Sol tık", "Tekerlek", "1-3", "- +", "Oklar", "W S", "A D"]
	var text := "":
		set(v):
			if v != text:
				text = v
				_parse()
	var font_size := 22
	var max_w := 900.0
	var back := true          # koyu zemin
	var align := 0.5          # 0 sol, 0.5 orta, 1 sağ
	var _rows: Array = []     # satır: [genişlik, [[tuş, yazı], ...]]

	func _init(fs := 22, with_back := true, al := 0.5, width := 900.0) -> void:
		font_size = fs
		back = with_back
		align = al
		max_w = width
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	static func split_key(part: String) -> Array:
		var i := part.find(": ")
		if i < 1 or i > 26:
			return ["", part]
		var key := part.substr(0, i)
		var rest := part.substr(i + 2)
		if key.ends_with("(basılı tut)"):
			key = key.trim_suffix("(basılı tut)").strip_edges()
			rest = "(basılı tut) " + rest
		if NAMED.has(key) or (key.length() == 1 and key == key.to_upper()):
			return [key, rest]
		return ["", part]

	func _key_w(k: String) -> float:
		return maxf(Ui.text_w(Ui.DAR, k, font_size) + font_size * 0.7, font_size * 1.35) if k != "" else 0.0

	func _parse() -> void:
		_rows = []
		var gap := font_size * 1.1
		var row: Array = []
		var w := 0.0
		for raw in text.split("   ·   ", false):
			var seg := split_key(raw.strip_edges())
			var sw := _key_w(seg[0]) + (font_size * 0.4 if seg[0] != "" else 0.0) + Ui.text_w(Ui.METIN, seg[1], font_size)
			if not row.is_empty() and w + gap + sw > max_w:
				_rows.append([w, row])
				row = []
				w = 0.0
			w += (gap if not row.is_empty() else 0.0) + sw
			row.append(seg)
		if not row.is_empty():
			_rows.append([w, row])
		var widest := 0.0
		for r: Array in _rows:
			widest = maxf(widest, r[0])
		var pad := font_size * 0.6 if back else 0.0
		custom_minimum_size = Vector2(widest + pad * 2.0, _rows.size() * font_size * 1.75 + (font_size * 0.3 if back else 0.0)) if not _rows.is_empty() else Vector2.ZERO
		visible = not _rows.is_empty()
		update_minimum_size()
		queue_redraw()

	func _draw() -> void:
		var fs := font_size
		var lh := fs * 1.75
		var pad := fs * 0.6 if back else 0.0
		if back:
			var bw := custom_minimum_size.x
			draw_style_box(Ui.box(Color(Ui.ASFALT, 0.78), 0.0, 6), Rect2((size.x - bw) * align, 0, bw, custom_minimum_size.y))
		var y := fs * 0.15 if back else 0.0
		for r: Array in _rows:
			var x: float = pad + (size.x - pad * 2.0 - float(r[0])) * align
			for seg: Array in r[1]:
				if seg[0] != "":
					var kw := _key_w(seg[0])
					var kr := Rect2(x, y + lh * 0.5 - fs * 0.66, kw, fs * 1.32)
					draw_style_box(Ui.box(Color(0.55, 0.54, 0.5), 0.0, 4), Rect2(kr.position + Vector2(0, 3), kr.size))
					draw_style_box(Ui.box(Ui.BOYA, 0.0, 4), kr)
					draw_string(Ui.DAR, Vector2(x + (kw - Ui.text_w(Ui.DAR, seg[0], fs)) * 0.5, y + lh * 0.5 + fs * 0.35), seg[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Ui.ASFALT)
					x += kw + fs * 0.4
				Ui.draw(self, Ui.METIN, Vector2(x, y + lh * 0.5 + fs * 0.35), seg[1], fs, Ui.BOYA, 0 if back else 4)
				x += Ui.text_w(Ui.METIN, seg[1], fs) + fs * 1.1
			y += lh


## Kesik yol çizgisi biçiminde doluluk çubuğu: her çizgi bir dilim.
class LaneBar extends Control:
	var value := 100.0:
		set(v):
			if absf(v - value) > 0.05:
				value = v
				queue_redraw()
	var max_value := 100.0
	var color := Ui.BOYA:
		set(c):
			if c != color:
				color = c
				queue_redraw()
	var dashes := 10

	func _init(n := 10) -> void:
		dashes = n
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var skew := size.y * 0.7
		var gap := size.y * 0.55
		var w := (size.x - skew - gap * (dashes - 1)) / dashes
		var full := clampf(value / max_value, 0.0, 1.0) * dashes
		for i in dashes:
			var x := i * (w + gap)
			_dash(x, w, skew, Color(0.03, 0.035, 0.04, 0.6))
			var k := clampf(full - i, 0.0, 1.0)
			if k > 0.04:
				_dash(x, w * k, skew, color)

	func _dash(x: float, w: float, skew: float, col: Color) -> void:
		draw_colored_polygon(PackedVector2Array([Vector2(x + skew, 0), Vector2(x + skew + w, 0), Vector2(x + w, size.y), Vector2(x, size.y)]), col)


## Araç adı bir plakada; yayayken düz yazı.
class Plate extends Control:
	var text := "":
		set(v):
			if v != text:
				text = v
				queue_redraw()
	var plain := false:
		set(v):
			if v != plain:
				plain = v
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:  # sağa yaslı
		if text == "":
			return
		var h := size.y
		var fs := roundi(h * 0.78)
		var w := Ui.text_w(Ui.DAR, text, fs)
		if plain:
			Ui.draw(self, Ui.DAR, Vector2(size.x - w, h * 0.78), text, fs, Ui.BOYA)
			return
		var band := h * 0.62
		var full := w + band + h * 0.7
		var r := Rect2(size.x - full, 0, full, h)
		draw_style_box(Ui.box(Color(0.05, 0.055, 0.06), 0.0, 5), r.grow(2.0))
		draw_style_box(Ui.box(Ui.BOYA, 0.0, 4), r)
		var b := Ui.box(Ui.LEVHA, 0.0, 0)
		b.corner_radius_top_left = 4
		b.corner_radius_bottom_left = 4
		draw_style_box(b, Rect2(r.position, Vector2(band, h)))
		var ts := roundi(h * 0.42)
		draw_string(Ui.DAR, r.position + Vector2((band - Ui.text_w(Ui.DAR, "TR", ts)) * 0.5, h * 0.86), "TR", HORIZONTAL_ALIGNMENT_LEFT, -1, ts, Ui.BOYA)
		draw_string(Ui.DAR, r.position + Vector2(band + h * 0.34, h * 0.78), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Ui.ASFALT)


## Büyük rakam, küçük birim: "126 km/sa". Havada "80 m  ·  126 km/sa".
class Speed extends Control:
	const UNIT := " km/sa"
	var text := "":
		set(v):
			if v != text:
				text = v
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var num := text.trim_suffix(UNIT)
		var fs := 96 if not num.contains(" ") else 54
		var base := size.y - 8.0
		var uw := Ui.text_w(Ui.METIN, UNIT, 24)
		Ui.draw(self, Ui.METIN, Vector2(size.x - uw, base), UNIT, 24, Ui.BOYA)
		Ui.draw(self, Ui.DAR, Vector2(size.x - uw - 2.0 - Ui.text_w(Ui.DAR, num, fs), base), num, fs, Ui.BOYA, 8)


## "TABANCA   12 | 24": ad küçük, şarjör büyük, yedek soluk.
class Ammo extends Control:
	var text := "":
		set(v):
			if v != text:
				text = v
				queue_redraw()
	var tint := Ui.BOYA:
		set(v):
			if v != tint:
				tint = v
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var base := size.y - 8.0
		var x := size.x
		var i := text.rfind("   ")
		var tail := text.substr(i + 3) if i >= 0 else ""
		var cut := tail.find(" | ")
		if cut < 0:
			Ui.draw(self, Ui.METIN, Vector2(x - Ui.text_w(Ui.METIN, text, 22), base), text, 22, tint)
			return
		var mag := tail.substr(0, cut)
		var rest := tail.substr(cut + 3)
		x -= Ui.text_w(Ui.DAR, rest, 26)
		Ui.draw(self, Ui.DAR, Vector2(x, base), rest, 26, Color(tint, 0.7))
		x -= Ui.text_w(Ui.DAR, mag, 46) + 10.0
		Ui.draw(self, Ui.DAR, Vector2(x, base), mag, 46, tint, 7)
		var nm := text.substr(0, i)
		x -= Ui.text_w(Ui.METIN, nm, 20) + 14.0
		Ui.draw(self, Ui.METIN, Vector2(x, base), nm, 20, Color(Ui.BOYA, 0.85))


## Görev, mavi yön levhasında: üstte işin adı, altında yapılacak iş; solda yön oku ve uzaklık, sağda süre.
class RoadSign extends Control:
	const WRAP := 430.0
	var text := "":
		set(v):
			if v != text:
				text = v
				_split()
	var timer: SignTimer
	var _head := ""
	var _body := PackedStringArray()
	var _dist := ""
	var _angle := 0.0
	var _col := Color.WHITE
	var _w := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		timer = SignTimer.new()
		add_child(timer)
		timer.changed.connect(_layout)

	func _split() -> void:
		var i := text.find(" · ")
		_head = "GÖREV"
		var rest := text
		if i > 0 and (text.substr(0, i) == text.substr(0, i).to_upper() or text.begins_with("Gece sürüsü")):
			_head = text.substr(0, i).to_upper() if not text.begins_with("Gece") else "GECE SÜRÜSÜ"
			rest = text.substr(i + 3)
		_body = PackedStringArray()
		var line := ""
		for word in rest.split(" ", false):  # sözcük sözcük kaydır
			var t := word if line == "" else line + " " + word
			if line != "" and Ui.text_w(Ui.METIN, t, 24) > WRAP:
				_body.append(line)
				line = word
			else:
				line = t
		if line != "":
			_body.append(line)
		_layout()

	## Hedefe yol uzaklığı (m, yoksa < 0), ekrana göre yön (0: ileri, saat yönü) ve görevin rengi.
	func set_target(m: float, angle: float, col: Color) -> void:
		var d := Ui.distance(m) if m >= 0.0 else ""
		if d != _dist or col != _col or absf(wrapf(angle - _angle, -PI, PI)) > 0.02:
			var re := (d == "") != (_dist == "")
			_dist = d
			_angle = angle
			_col = col
			if re:
				_layout()
			queue_redraw()

	func _arrow_w() -> float:
		return 92.0 if _dist != "" else 0.0

	func _layout() -> void:
		var w := Ui.text_w(Ui.DAR, _head, 24)
		for l in _body:
			w = maxf(w, Ui.text_w(Ui.METIN, l, 24))
		_w = w
		var tw := timer.width() + 26.0 if timer.visible else 0.0
		size = Vector2(_arrow_w() + 22.0 + w + 22.0 + tw, maxf(50.0 + _body.size() * 30.0, 92.0 if _dist != "" else 0.0) + 4.0)
		timer.position = Vector2(size.x - timer.width() - 20.0, 0.0)
		timer.size = Vector2(timer.width(), size.y)
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(Ui.box(Ui.LEVHA, 0.0, 12), r)
		var edge := StyleBoxFlat.new()
		edge.draw_center = false
		edge.border_color = Ui.BOYA
		edge.set_border_width_all(3)
		edge.set_corner_radius_all(9)
		draw_style_box(edge, r.grow(-4.0))
		var x := 22.0
		if _dist != "":
			var cell := Rect2(7, 7, 80, size.y - 14.0)
			var cb := Ui.box(_col.lerp(Color.WHITE, 0.12), 0.0, 0)
			cb.corner_radius_top_left = 6
			cb.corner_radius_bottom_left = 6
			draw_style_box(cb, cell)
			var c := Vector2(cell.get_center().x, cell.position.y + cell.size.y * 0.5 - 12.0)
			for part: Array in [[Vector2(0, -23), Vector2(19, -2), Vector2(-19, -2)], [Vector2(7.5, -3), Vector2(7.5, 21), Vector2(-7.5, 21), Vector2(-7.5, -3)]]:
				var pts := PackedVector2Array()  # uç ve sap ayrı: tek parça çokgen bazı açılarda üçgenlere bölünemiyor
				for p: Vector2 in part:
					pts.append(c + p.rotated(_angle))
				draw_colored_polygon(pts, Ui.ASFALT)
			var dw := Ui.text_w(Ui.DAR, _dist, 22)
			draw_string(Ui.DAR, Vector2(cell.get_center().x - dw * 0.5, cell.end.y - 7.0), _dist, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Ui.ASFALT)
			x += _arrow_w()
		var h := 30.0 + _body.size() * 30.0
		var y := (size.y - h) * 0.5 + 20.0
		draw_string(Ui.DAR, Vector2(x, y), _head, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1.0, 0.86, 0.35))
		for l in _body:
			y += 30.0
			draw_string(Ui.METIN, Vector2(x, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Ui.BOYA)
		if timer.visible:
			var lx := timer.position.x - 14.0
			draw_line(Vector2(lx, 16), Vector2(lx, size.y - 16.0), Color(Ui.BOYA, 0.45), 2.0)


class SignTimer extends Control:
	signal changed
	var color := Color.WHITE:
		set(v):
			if v != color:
				color = v
				queue_redraw()
	var text := "":
		set(v):
			if v != text:
				var n := v.length() != text.length()
				text = v
				if n:
					changed.emit()
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visibility_changed.connect(func() -> void: changed.emit())

	func width() -> float:
		return Ui.text_w(Ui.DAR, "0".repeat(text.length()), 46)

	func _draw() -> void:
		draw_string(Ui.DAR, Vector2(size.x - Ui.text_w(Ui.DAR, text, 46), size.y * 0.5 + 17.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 46, color)


## Dükkân, garaj, atölye, soygun panosu: ilk satır başlık, "3   Pompalı" satırları tuş kapaklı.
class Board extends Control:
	const PAD := 24.0
	var text := "":
		set(v):
			if v != text:
				text = v
				_parse()
	var compact := false:
		set(v):
			if v != compact:
				compact = v
				_parse()
	var _title := ""
	var _note := ""
	var _lines: Array = []  # [tuş, yazı]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _fs() -> int:
		return 19 if compact else 22

	func _parse() -> void:
		var rows := text.split("\n")
		_title = rows[0].strip_edges()
		_note = ""
		for sep: String in ["   (", "  ·  "]:
			var i := _title.find(sep)
			if i > 0:
				_note = _title.substr(i).lstrip(" ·(").trim_suffix(")")
				_title = _title.substr(0, i)
				break
		_lines = []
		var fs := _fs()
		var w := Ui.text_w(Ui.DAR, _title, 38) + (Ui.text_w(Ui.METIN, _note, 20) + 30.0 if _note != "" else 0.0)
		for k in range(1, rows.size()):
			var r := rows[k]
			var key := ""
			if r.length() > 4 and r.substr(1, 3) == "   " and r[0] == r[0].to_upper() and r[0] != " " and r[0] != "•" and r[0] != "✓":
				key = r[0]
				r = r.substr(4)
			elif r.begins_with("E: "):
				key = "E"
				r = r.substr(3)
			if k == 1 and r.strip_edges() == "":
				continue
			_lines.append([key, r])
			w = maxf(w, Ui.text_w(Ui.METIN, r, fs) + (fs * 1.9 if key != "" else 0.0))
		size = Vector2(maxf(w, 380.0) + PAD * 2.0, _height())
		queue_redraw()

	func _height() -> float:
		var h := 86.0
		for l: Array in _lines:
			h += _line_h(l)
		return h + 14.0

	func _line_h(l: Array) -> float:
		var fs := _fs()
		if l[0] != "":
			return fs * 1.75
		return fs * 0.55 if String(l[1]).strip_edges() == "" else fs * 1.4

	func _draw() -> void:
		var fs := _fs()
		draw_style_box(Ui.box(Color(Ui.ASFALT, 0.93), 0.0, 6), Rect2(Vector2.ZERO, size))
		Ui.draw(self, Ui.DAR, Vector2(PAD, 50), _title, 38, Ui.BOYA, 0)
		if _note != "":
			Ui.draw(self, Ui.METIN, Vector2(size.x - PAD - Ui.text_w(Ui.METIN, _note, 20), 49), _note, 20, Ui.SARI, 0)
		var x := PAD
		while x < size.x - PAD:  # başlığın altında kesik şerit
			draw_rect(Rect2(x, 64, minf(26.0, size.x - PAD - x), 4), Ui.SARI)
			x += 40.0
		var y := 86.0
		for l: Array in _lines:
			var h := _line_h(l)
			var tx := PAD
			var base := y + h * 0.5 + fs * 0.35
			if l[0] != "":
				var kr := Rect2(PAD, y + h * 0.5 - fs * 0.66, fs * 1.35, fs * 1.32)
				draw_style_box(Ui.box(Color(0.55, 0.54, 0.5), 0.0, 4), Rect2(kr.position + Vector2(0, 3), kr.size))
				draw_style_box(Ui.box(Ui.BOYA, 0.0, 4), kr)
				draw_string(Ui.DAR, Vector2(kr.get_center().x - Ui.text_w(Ui.DAR, l[0], fs) * 0.5, base), l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Ui.ASFALT)
				tx += fs * 1.9
			draw_string(Ui.METIN, Vector2(tx, base), String(l[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Ui.BOYA if l[0] != "" else Color(Ui.BOYA, 0.78))
			y += h


## Orta ekranda büyük yazının arkasındaki asfalt şerit: üstte ve altta düz çizgi.
class Band extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(Ui.ASFALT, 0.72))
		draw_rect(Rect2(0, 10, size.x, 5), Ui.BOYA)
		draw_rect(Rect2(0, size.y - 15.0, size.x, 5), Ui.BOYA)
