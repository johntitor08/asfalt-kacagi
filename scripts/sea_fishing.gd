class_name SeaFishing
extends Node3D
## Balık tutma. Teknede: köpüren balık sürüsünün yanında dur, E ile oltayı at. Yayan: Marina'nın ya da
## adanın iskelesinin ucunda E. Balık vurunca E'ye bas, sonra E'yi basılı tutarak çek: gerginlik kırmızıya
## girerse misina kopar, gevşek bırakırsan balık kaçar. Tutulanlar Marina'daki balık halinde satılır.

const COLOR := Color(0.55, 0.85, 1.0)
## [ad, en az kg, en çok kg, kilo fiyatı, sıklık, güç (çekişi), büyük harfli ad]
const SPECIES := [
	["İstavrit", 0.2, 0.6, 110, 26.0, 0.25, "İSTAVRİT"],
	["Mezgit", 0.4, 1.4, 90, 20.0, 0.35, "MEZGİT"],
	["Çipura", 0.5, 2.2, 110, 16.0, 0.45, "ÇİPURA"],
	["Lüfer", 0.6, 3.2, 115, 13.0, 0.65, "LÜFER"],
	["Levrek", 0.8, 4.5, 95, 12.0, 0.6, "LEVREK"],
	["Palamut", 1.0, 5.5, 70, 12.0, 0.7, "PALAMUT"],
	["Kalkan", 2.0, 9.0, 80, 6.0, 0.75, "KALKAN"],
	["Kılıç balığı", 22.0, 95.0, 16, 2.6, 0.95, "KILIÇ BALIĞI"],
	["Orkinos", 28.0, 130.0, 14, 2.4, 1.0, "ORKİNOS"],
]
const BIG := 20.0             # bu ağırlığın üstündekiler yalnızca açıkta, tekneden tutulur
const JUNK := ["eski bir çizme", "yosun", "delik bir kova", "paslı bir teneke"]
const JUNK_CHANCE := 0.09
const BOTTLE_CHANCE := 0.16
const SPOTS := [Vector2(150, 45), Vector2(265, 215), Vector2(430, 20), Vector2(570, 250), Vector2(300, 420), Vector2(530, 560), Vector2(160, 880), Vector2(370, 900), Vector2(560, 800),
	Vector2(740, 420), Vector2(800, 650), Vector2(500, 960), Vector2(760, -120), Vector2(250, 1250)]
const ACTIVE_SPOTS := 4
const SPOT_R := 16.0
const SPOT_LIFE := 240.0
const PIERS := [Marina.HEAD + Vector3(3.2, 0.0, -2.0), Marina.ISLAND_DOCK + Vector3(-7.4, 0.0, 0.0), Lands.PIER + Vector3(-7.4, 0.0, 2.6)]
const PIER_R := 2.6
const CAP := 12
const CAP_FISHER := 30
const BITE := 1.3             # balık vurunca E'ye basmak için süre

var game: Game
var sea: Sea
var active := false
var objective := ""
var time_left := -1.0
var hold: Array = []          # {ad, kg, para}
var seen: Array = []          # tutulmuş türler
var spots: Array = []         # {i, node, t, left}
var phase := ""               # bekle / vurdu / cek
var tension := 0.0
var progress := 0.0
var last_catch := ""          # testler için: tür adı, "copluk", "sise", "kacti", "koptu"
var _fish: Array = []
var _kg := 0.0
var _timer := 0.0
var _pull := 0.0
var _slack := 0.0
var _from: Node3D             # tekne ya da yaya
var _at := Vector3.ZERO
var _bob: Node3D
var _line: MeshInstance3D
var _bob_pos := Vector3.ZERO
var _gauge: Gauge
var _layer: CanvasLayer
var _reel_cd := 0.0
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_bob = Node3D.new()
	for part: Array in [[0.16, Color(0.95, 0.12, 0.08), 0.06], [0.12, Color.WHITE, -0.06]]:
		var mi := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = part[0]
		s.height = float(part[0]) * 2.0
		s.radial_segments = 12
		s.rings = 6
		var m := StandardMaterial3D.new()
		m.albedo_color = part[1]
		s.material = m
		mi.mesh = s
		mi.position.y = part[2]
		_bob.add_child(mi)
	add_child(_bob)
	_line = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, 1.0)
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(0.92, 0.95, 1.0)
	bm.material = lm
	_line.mesh = bm
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	for n: Node3D in [_bob, _line]:
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_layer = CanvasLayer.new()
	_layer.layer = 3
	add_child(_layer)
	_gauge = Gauge.new()
	_gauge.f = self
	_gauge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_gauge)
	_show(false)


func _show(on: bool) -> void:
	_bob.visible = on
	_line.visible = on
	_gauge.visible = on


func reset() -> void:
	for s: Dictionary in spots:
		(s.node as Node3D).queue_free()
	spots.clear()


static func spot_pos(i: int) -> Vector3:
	var o: Vector2 = SPOTS[i]
	return Vector3(City.SEA_X + o.x, 0.0, o.y)


# ---------------------------------------------------------------- balık sürüleri

func add_spot(i: int) -> void:
	var n := Node3D.new()
	n.position = spot_pos(i)
	var mk := WorldMarker.new()
	mk.color = COLOR
	mk.height = 5.0
	mk.radius = 1.3
	mk.label_size = 0.014
	mk.label = "BALIK SÜRÜSÜ"
	n.add_child(mk)
	# kaynayan su: yüzeyde zıplayan küçük balıklar
	var p := CPUParticles3D.new()
	p.amount = 22
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 28.0
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 3.4
	p.gravity = Vector3(0, -7.5, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 4.5
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	p.position.y = -0.4
	p.particle_flag_align_y = true
	var fm := PrismMesh.new()
	fm.size = Vector3(0.12, 0.42, 0.06)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.7, 0.8, 0.88)
	m.metallic = 0.5
	m.roughness = 0.3
	fm.material = m
	p.mesh = fm
	n.add_child(p)
	add_child(n)
	spots.append({"i": i, "node": n, "t": SPOT_LIFE * _rng.randf_range(0.7, 1.2), "left": _rng.randi_range(4, 7)})


func _update_spots(delta: float) -> void:
	for s: Dictionary in spots.duplicate():
		s.t = float(s.t) - delta
		if (float(s.t) <= 0.0 or int(s.left) <= 0) and not active:
			(s.node as Node3D).queue_free()
			spots.erase(s)
	if not sea.enabled or spots.size() >= ACTIVE_SPOTS:
		return
	var used: Array = spots.map(func(s: Dictionary) -> int: return s.i)
	var free_: Array = range(SPOTS.size()).filter(func(i: int) -> bool: return not used.has(i))
	while spots.size() < ACTIVE_SPOTS and not free_.is_empty():
		var k := _rng.randi() % free_.size()
		add_spot(free_[k])
		free_.remove_at(k)


func _near_spot(p: Vector3) -> Dictionary:
	for s: Dictionary in spots:
		var c: Vector3 = (s.node as Node3D).position
		if Vector2(p.x - c.x, p.z - c.z).length() < SPOT_R:
			return s
	return {}


# ---------------------------------------------------------------- olta

func capacity() -> int:
	var v := sea.boat()
	return CAP_FISHER if v and v.type == "fisher" else CAP


## Olta atılabilecek yerdeyse tekne ya da yaya, değilse null.
func _angler() -> Node3D:
	var v := sea.boat()
	if v:
		return v if v.boat.in_water and v.linear_velocity.length() < 3.0 and not _near_spot(v.global_position).is_empty() else null
	var w := game.walker
	if not is_instance_valid(w) or w.swimming or w.is_down or w.in_car_anim() or w.velocity.length() > 1.0:
		return null
	for p: Vector3 in PIERS:
		if w.global_position.distance_to(p) < PIER_R:
			return w
	return null


func _physics_process(delta: float) -> void:
	_t += delta
	_update_spots(delta)
	if game.game_state != "play":
		return
	if active:
		_fight(delta)
		return
	var a := _angler()
	if a == null or sea.busy() != "":
		return
	if hold.size() >= capacity():
		sea.prompt = "Balık kasası dolu: Marina'daki balık haline götür"
		return
	sea.prompt = "E: Oltayı at (%d/%d balık)" % [hold.size(), capacity()]
	if Input.is_action_just_pressed("talk"):
		cast(a)


func cast(a: Node3D) -> void:
	active = true
	_from = a
	_at = a.global_position
	var out := Vector3(1.0 if a.global_position.x < Marina.ISLAND.x - 150.0 else -1.0, 0, 0)
	if a is Vehicle:
		out = (a.global_basis.x - a.global_basis.z * 0.25) * Vector3(1, 0, 1)
	_bob_pos = Vector3(a.global_position.x, 0.0, a.global_position.z) + out.normalized() * 7.0
	if a is OnFoot:
		(a as OnFoot).face_dir(out, 1.0, 20.0)
	_set_phase("bekle")
	_show(true)
	Sfx.play("reel", a.global_position, -8.0, 1.4, 6.0)
	BoatRig.splash(game, _bob_pos + Vector3.UP * 0.05, 0.25)


func _set_phase(p: String) -> void:
	phase = p
	match p:
		"bekle":
			_timer = _rng.randf_range(2.0, 6.0) * (0.75 if _on_fisher() else 1.0)
			tension = 0.0
			progress = 0.0
			objective = "BALIK  ·  Bekle: şamandıra batınca E'ye bas"
		"vurdu":
			_timer = BITE
			objective = "BALIK  ·  VURDU! E'ye bas"
			Sfx.play("bite", Vector3.INF, -3.0)
		"cek":
			_choose()
			tension = 0.35
			progress = 0.12
			_slack = 0.0
			_pull = 0.0
			_timer = 0.6
			objective = "BALIK  ·  E'yi basılı tut: çek   ·   kırmızıya yaklaşınca bırak"


func _on_fisher() -> bool:
	return _from is Vehicle and (_from as Vehicle).type == "fisher"


func _choose() -> void:
	var fisher := _on_fisher()
	var pier := not (_from is Vehicle)
	var total := 0.0
	var w: Array[float] = []
	for s: Array in SPECIES:
		var k := float(s[4])
		if float(s[2]) > BIG:
			k *= 0.0 if pier else (2.0 if fisher else 1.0)
		w.append(k)
		total += k
	var r := _rng.randf() * total
	_fish = SPECIES[0]
	for i in SPECIES.size():
		r -= w[i]
		if r <= 0.0:
			_fish = SPECIES[i]
			break
	var u := pow(_rng.randf(), 1.25 if fisher else 1.7)
	_kg = lerpf(_fish[1], _fish[2], u * (0.6 if pier else 1.0))


func _fight(delta: float) -> void:
	if not is_instance_valid(_from) or _from != game.current_target() or TargetUtil.is_dead(_from):
		cancel("")
		return
	if game.wanted.stars > 0:
		cancel("Polis peşinde: oltayı bıraktın.")
		return
	if _from.global_position.distance_to(_at) > (9.0 if _from is Vehicle else 1.6):
		cancel("Uzaklaştın: misina boşaldı.")
		return
	var press := Input.is_action_just_pressed("talk")
	match phase:
		"bekle":
			_timer -= delta
			if press:
				cancel("Oltayı topladın.")
			elif _timer <= 0.0:
				_set_phase("vurdu")
		"vurdu":
			_timer -= delta
			if press:
				_set_phase("cek")
			elif _timer <= 0.0:
				last_catch = "kacti"
				game.hud.show_message("Geç kaldın, yemi yedi.")
				_set_phase("bekle")
		"cek":
			_reel(delta, Input.is_action_pressed("talk"))


## Çekme: basılı tutunca gerginlik ve ilerleme artar; balığın çekişi dalgalanır.
func _reel(delta: float, held: bool) -> void:
	var power := float(_fish[5])
	_timer -= delta
	if _timer <= 0.0:
		_timer = _rng.randf_range(0.5, 1.3)
		_pull = _rng.randf() * power
	if held:
		tension += delta * (0.34 + _pull * 0.85)
		progress += delta * (0.30 - power * 0.13)
		_slack = 0.0
		_reel_cd -= delta
		if _reel_cd <= 0.0:
			_reel_cd = 0.34
			Sfx.play("reel", _from.global_position, -13.0, 0.9 + tension * 0.5, 5.0)
	else:
		tension -= delta * (0.95 - _pull * 0.4)
		progress -= delta * (0.02 + _pull * 0.07)
		if tension <= 0.02:
			_slack += delta
	tension = maxf(tension, 0.0)
	progress = maxf(progress, 0.0)
	if tension >= 1.0:
		last_catch = "koptu"
		Sfx.play("stroke", _from.global_position, -4.0, 1.5, 6.0)
		cancel("Misina koptu! Kırmızıya yaklaşınca E'yi bırak.")
	elif _slack > 1.6:
		last_catch = "kacti"
		cancel("Misina gevşek kaldı, balık kurtuldu.")
	elif progress >= 1.0:
		_land()


func _land() -> void:
	BoatRig.splash(game, _bob_pos + Vector3.UP * 0.05, 0.5)
	var spot := _near_spot(_from.global_position)
	if not spot.is_empty():
		spot.left = int(spot.left) - 1
	_end()
	var r := _rng.randf()
	if sea.chest_state == 0 and int(game.stats.get("balik", 0)) >= 2 and r < BOTTLE_CHANCE:
		last_catch = "sise"
		sea.find_map()
		game.hud.flash_big("ŞİŞEDE BİR HARİTA", Sea.CRATE_COLOR, 1.8)
		game.hud.show_message("Haritada Martı Adası işaretli: gömü orada. Adaya çık ve ara.")
		Sfx.play("mission_start", Vector3.INF, -4.0)
		return
	if r > 1.0 - JUNK_CHANCE:
		last_catch = "copluk"
		game.hud.show_message("Oltaya takılan: %s." % JUNK[_rng.randi() % JUNK.size()])
		return
	add_fish(_fish, _kg)


func add_fish(s: Array, kg: float) -> void:
	var title: String = s[0]
	var val := maxi(roundi(kg * float(s[3])), 10)
	hold.append({"ad": title, "kg": kg, "para": val})
	last_catch = title
	var extra := ""
	var rec := kg > float(game.stats.get("balik_rekor", 0.0))
	if not seen.has(title):
		seen.append(title)
		extra = "  ·  yeni tür %d/%d" % [seen.size(), SPECIES.size()]
	elif rec:
		extra = "  ·  en büyüğü!"
	game.stats["balik"] = int(game.stats.get("balik", 0)) + 1
	if rec:
		game.stats["balik_rekor"] = snappedf(kg, 0.1)
	if kg > BIG:
		game.hud.flash_big("%s: %.0f KG" % [s[6], kg], COLOR, 1.6)
	Sfx.play("checkpoint", Vector3.INF, -7.0, 1.2)
	game.hud.show_message("%s, %.1f kg (%s)%s" % [title, kg, Economy.fmt(val), extra])
	game.life.fun(4.0)
	print("[deniz] balik: %s %.1f kg %d" % [title, kg, val])


func sell() -> void:
	if hold.is_empty():
		return
	var sum := 0
	var kg := 0.0
	for h: Dictionary in hold:
		sum += int(h.para)
		kg += float(h.kg)
	var n := hold.size()
	hold.clear()
	game.economy.add(sum)
	game.stats["balik_kazanc"] = int(game.stats.get("balik_kazanc", 0)) + sum
	game.hud.flash_big("BALIK SATIŞI: +%s" % Economy.fmt(sum), COLOR, 1.4)
	game.hud.show_message("Balık hali: %d balık, %.1f kg satıldı." % [n, kg])
	Sfx.play("money", Vector3.INF, -3.0)
	game.saves.autosave()
	print("[deniz] satis: %d balik %d" % [n, sum])


func cancel(why: String) -> void:
	if not active:
		return
	_end()
	if why != "":
		game.hud.show_message(why)


func _end() -> void:
	active = false
	phase = ""
	objective = ""
	_from = null
	_show(false)


func _process(_delta: float) -> void:
	if not active or not is_instance_valid(_from):
		return
	var here := _from.get_global_transform_interpolated().origin
	var p := _bob_pos
	if phase == "cek":
		p = _bob_pos.lerp(Vector3(here.x, 0.0, here.z), progress * 0.6)
		p += Vector3(sin(_t * 5.0), 0, cos(_t * 3.7)) * 0.5 * (0.4 + _pull)
		p.y = -0.05
	else:
		p.y = 0.04 + sin(_t * 2.0) * 0.03 if phase == "bekle" else -0.12 + sin(_t * 22.0) * 0.08
	_bob.global_position = p
	var base := here + Vector3.UP * (1.3 if _from is Vehicle else 1.35)
	var d := p - base
	if d.length() > 0.1:
		_line.global_transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP) * Basis.from_scale(Vector3(1, 1, d.length())), base + d * 0.5)
	_layer.visible = game.hud.visible and game.game_state == "play"
	_gauge.queue_redraw()


func blips() -> Array:
	var out := []
	for s: Dictionary in spots:
		out.append([(s.node as Node3D).position, COLOR, 6.0, false])
	return out


## Gerginlik ve ilerleme çubukları.
class Gauge extends Control:
	var f: SeaFishing

	func _draw() -> void:
		if f == null or not f.active:
			return
		var font := get_theme_default_font()
		var w := 420.0
		var o := Vector2((size.x - w) * 0.5, size.y * 0.72)
		if f.phase != "cek":
			var hit := f.phase == "vurdu"
			var txt := "VURDU!  E" if hit else "Bekle..."
			var fs := 44 if hit else 24
			draw_string_outline(font, o + Vector2(0, 20), txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 8, Color(0, 0, 0, 0.7))
			draw_string(font, o + Vector2(0, 20), txt, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(1.0, 0.85, 0.25) if hit else Color(0.9, 0.95, 1.0))
			return
		draw_rect(Rect2(o - Vector2(16, 34), Vector2(w + 32, 104)), Color(0.03, 0.06, 0.1, 0.72))
		draw_string(font, o + Vector2(0, -10), "Gerginlik", HORIZONTAL_ALIGNMENT_LEFT, w, 18, Color(0.85, 0.92, 1.0))
		draw_rect(Rect2(o, Vector2(w, 18)), Color(0.15, 0.2, 0.26))
		draw_rect(Rect2(o + Vector2(w * 0.8, 0), Vector2(w * 0.2, 18)), Color(0.5, 0.1, 0.08))
		var tc := Color(0.3, 0.85, 0.45).lerp(Color(1.0, 0.25, 0.15), clampf((f.tension - 0.45) / 0.4, 0.0, 1.0))
		draw_rect(Rect2(o + Vector2(0, 2), Vector2(w * minf(f.tension, 1.0), 14)), tc)
		draw_string(font, o + Vector2(0, 40), "Balık", HORIZONTAL_ALIGNMENT_LEFT, w, 18, Color(0.85, 0.92, 1.0))
		draw_rect(Rect2(o + Vector2(0, 46), Vector2(w, 14)), Color(0.15, 0.2, 0.26))
		draw_rect(Rect2(o + Vector2(0, 48), Vector2(w * clampf(f.progress, 0.0, 1.0), 10)), SeaFishing.COLOR)
