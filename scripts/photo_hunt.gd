class_name PhotoHunt
extends CanvasLayer
## Fotoğraf avı: yayayken K ile fotoğraf çekersin (sağ tıkla nişan alırken yakınlaşır). Şehrin simge
## yerleri (fener, gemi, vinç, baca, kule, meydan, saat kulesi, gölet) kadrajın ortasında, yeterince
## yakın ve önü açıkken çekilirse albüme girer: her yerin ilk fotoğrafı $300, albüm tamamlanınca
## $3.000. Kadrajda albüme girmemiş bir yer varken ekranın altında ipucu çıkar. Çekilen kare köşede
## kısa süre görünür. Albüm kayda yazılır.

const COLOR := Color(0.8, 0.6, 1.0)
const REWARD := 300
const ALL_BONUS := 3000
const MIN_DIST := 8.0
const FRAME := Vector2(0.3, 0.36)  # kadraj ortasından en fazla (ekranın yarısına oranla)
const SHOW := 3.5

var game: Game
var city: City
var spots: Array = []          # City.photo_spots
var done: Array[int] = []
var in_view := -1              # kadrajda, çekilmeye uygun ilk yer (albümde olsa da)
var last_spot := -1            # testler: son çekilen yer (-1: hiçbiri)
var last_result := ""          # "yeni" / "tekrar" / "bos"
var _hint: Label
var _flash: ColorRect
var _thumb: TextureRect
var _frame: Panel
var _caption: Label
var _show_t := 0.0
var _check_t := 0.0
var _busy := false
var _k_was := false   # K basılı mıydı (basış anını kendimiz yakalarız)


func _ready() -> void:
	layer = 6
	spots = city.photo_spots
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 22)
	_hint.add_theme_color_override("font_color", COLOR)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_left = -400.0
	_hint.offset_right = 400.0
	_hint.offset_top = -210.0
	_hint.offset_bottom = -180.0
	_hint.visible = false
	add_child(_hint)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)
	_frame = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.95, 0.92)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 8
	_frame.add_theme_stylebox_override("panel", sb)
	_frame.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_frame.offset_left = -372.0
	_frame.offset_right = -32.0
	_frame.offset_top = 178.0
	_frame.offset_bottom = 418.0
	_frame.rotation_degrees = -2.5
	_frame.visible = false
	add_child(_frame)
	_thumb = TextureRect.new()
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_thumb.position = Vector2(10, 10)
	_thumb.size = Vector2(320, 180)
	_frame.add_child(_thumb)
	_caption = Label.new()
	_caption.add_theme_font_size_override("font_size", 18)
	_caption.clip_text = true
	_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_caption.add_theme_color_override("font_color", Color(0.15, 0.15, 0.18))
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.position = Vector2(10, 196)
	_caption.size = Vector2(320, 30)
	_frame.add_child(_caption)


func count() -> int:
	return done.size()


func total() -> int:
	return spots.size()


func _process(delta: float) -> void:
	if _flash.color.a > 0.0:
		_flash.color.a = maxf(_flash.color.a - delta * 3.0, 0.0)
	if _show_t > 0.0:
		_show_t -= delta
		_frame.visible = _show_t > 0.0
		_frame.modulate.a = clampf(_show_t / 0.4, 0.0, 1.0)
	var storm := game.poyraz.storm if game.poyraz else null
	var playing := game.game_state == "play" and (is_instance_valid(game.walker) or (storm != null and storm.in_sight())) and not get_tree().paused
	if not playing:
		_hint.visible = false
		in_view = -1
		_k_was = Input.is_action_pressed("photo")
		return
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 0.2
		in_view = find_in_view()
	_hint.visible = in_view >= 0 and not done.has(in_view) and game.hud.visible
	if _hint.visible:
		_hint.text = "[K] Fotoğraf çek: %s" % spots[in_view][1]
	var k := Input.is_action_pressed("photo")
	if k and not _k_was and not _busy:
		shoot()
	_k_was = k


## Kadrajın ortasında, uzaklığı uygun ve önü açık ilk yer (yoksa -1). Albüme girmemişler önce gelir.
func find_in_view() -> int:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return -1
	var best := -1
	for i in spots.size():
		if ok_spot(cam, i):
			if not done.has(i):
				return i
			if best < 0:
				best = i
	return best


func ok_spot(cam: Camera3D, i: int) -> bool:
	var s: Array = spots[i]
	var p: Vector3 = s[0]
	var origin := cam.global_position
	var d := origin.distance_to(p)
	if d < MIN_DIST or d > float(s[3]) or cam.is_position_behind(p):
		return false
	# kadraj: kameraya göre açı, görüş açısının yarısına oranla (ekran izdüşümünden bağımsız)
	var loc := cam.global_transform.affine_inverse() * p
	var vp := get_viewport().get_visible_rect().size
	var half_v := deg_to_rad(cam.fov) * 0.5
	var half_h := atan(tan(half_v) * vp.x / maxf(vp.y, 1.0))
	var ax := atan2(loc.x, -loc.z) / half_h
	var ay := atan2(loc.y, -loc.z) / half_v
	if absf(ax) > FRAME.x or absf(ay) > FRAME.y:
		return false
	var q := PhysicsRayQueryParameters3D.create(origin, p)
	q.collision_mask = 1 | 2
	if is_instance_valid(game.walker):
		q.exclude = [game.walker.get_rid()]
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or (hit.position as Vector3).distance_to(p) < float(s[2])


## Deklanşör: flaş, ses, kadrajdaki yeri değerlendirir, kareyi köşede gösterir.
func shoot() -> void:
	_busy = true
	var cam := get_viewport().get_camera_3d()
	var i := find_in_view() if cam else -1
	Sfx.play("shutter", Vector3.INF, -2.0)
	_hint.visible = false
	if DisplayServer.get_name() != "headless":
		# önceki karenin flaşı ve polaroidi yeni fotoğrafa girmesin
		_flash.color.a = 0.0
		_show_t = 0.0
		_frame.visible = false
		var hud_was: bool = game.hud.visible
		game.hud.visible = false  # fotoğrafa arayüz girmesin
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		game.hud.visible = hud_was
		if img and not img.is_empty():
			img.resize(320, 180, Image.INTERPOLATE_BILINEAR)
			_thumb.texture = ImageTexture.create_from_image(img)
	_flash.color.a = 0.85
	_show_t = SHOW
	_frame.visible = true
	_frame.modulate.a = 1.0
	last_spot = i
	game.stats["foto_cekim"] = int(game.stats.get("foto_cekim", 0)) + (1 if i >= 0 else 0)
	var funnel := game.poyraz.storm.snap(cam) if i < 0 and game.poyraz else ""
	if i < 0:
		last_result = "bos" if funnel == "" else "hortum"
		_caption.text = "Şehirden bir kare" if funnel == "" else funnel
	elif done.has(i):
		last_result = "tekrar"
		_caption.text = "%s  ·  albümde var" % spots[i][1]
	else:
		last_result = "yeni"
		done.append(i)
		game.stats["foto"] = done.size()
		game.economy.add(REWARD)
		_caption.text = "%s  ·  %d/%d" % [spots[i][1], done.size(), spots.size()]
		var msg := "Fotoğraf albüme girdi: %s (%d/%d)  +%s" % [spots[i][1], done.size(), spots.size(), Economy.fmt(REWARD)]
		if done.size() == spots.size():
			game.economy.add(ALL_BONUS)
			msg = "ŞEHİR ALBÜMÜ TAMAM! Bütün simge yerleri çektin: +%s" % Economy.fmt(REWARD + ALL_BONUS)
			game.hud.flash_big("ALBÜM TAMAM", COLOR, 1.5)
			Sfx.play("mission_pass", Vector3.INF, -3.0)
		game.hud.show_message(msg)
		game.saves.autosave()
	print("[foto] %s %s" % [last_result, spots[i][1] if i >= 0 else "-"])
	_busy = false


## Duraklatma menüsü için albüm listesi.
func album_text() -> String:
	var t := "FOTOĞRAF ALBÜMÜ  %d/%d" % [done.size(), spots.size()]
	for i in spots.size():
		t += "\n%s %s" % ["■" if done.has(i) else "□", spots[i][1] if done.has(i) else "?"]
	return t


func get_state() -> Array:
	return done.duplicate()


func set_state(d: Variant) -> void:
	done.clear()
	if d is Array:
		for v in d:
			var k := int(v)
			if k >= 0 and k < spots.size() and not done.has(k):
				done.append(k)
	_show_t = 0.0
	_frame.visible = false


## Büyük harita: albüme girmemiş yerler.
func blips() -> Array:
	var out := []
	for i in spots.size():
		if not done.has(i):
			var p: Vector3 = spots[i][0]
			out.append([Vector3(p.x, 0.0, p.z), COLOR, 5.0, false])
	return out
