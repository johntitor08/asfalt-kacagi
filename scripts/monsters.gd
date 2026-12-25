class_name Monsters
extends Node3D
## Boğazdaki adaların canavarları (şehirde ve Poyraz'da yoktur):
##  - Harabe Adası: eski mezarlıktan kalkan zombiler. Gece adada yaya kalana "Gece sürüsü" saldırır: gittikçe
##    kalabalıklaşan dalgalar. Her dalga para, mermi ve can verir; adadan ayrılınca, ölünce ya da şafakta biter.
##  - Fener Adası: yalnızca geceleri birkaç zombi.
##  - Kızıltepe: Korkanat adlı ejderha (Dragon). Yuvasındaki altınlar E ile alınır, ama uyanır.
##  - Üç adada birer hazine sandığı (Treasure).
## Canavar vurmak suç değildir. Hikâye, deniz ve hava işleri ile feribot sürerken canavarlar oyuncuya ilişmez.
## Online oyunda herkes kendi canavarlarını görür.

const ZOMBIE_COL := Color(0.55, 0.85, 0.2)
const DRAGON_COL := Color(1.0, 0.32, 0.12)
const VOLCANO := 0
const LIGHT := 1
const RUINS := 2
const NEAR := 170.0            # ada merkezine bu kadar yaklaşınca zombiler doğar
const FAR := 240.0
const DRAGON_NEAR := 620.0     # ejderhanın sesi ve görüntüsü uzaktan gelir
const DRAGON_FAR := 760.0
const DAY := {LIGHT: 0, RUINS: 5}
const NIGHT := {LIGHT: 5, RUINS: 8}
const REFILL := 14.0           # ölen zombinin yerine yenisi bu kadar saniyede gelir
const WAVE_MAX := 16
const WAVE_PAY := 150
const WAVE_REST := 6.0
const DRAGON_FIRST := 10000
const DRAGON_PAY := 3000
const DRAGON_BACK := 1200.0    # oynama süresi: ejderha ve altınlar bu kadar sonra yeniden
const GOLD := 1500
const NEST_ANGLE := -0.6
const NEST_R := 0.36
const NEST_YAW := 2.2

var game: Game
var enabled := true            # false (testler): kendiliğinden canavar doğmaz
var zombies: Array[Zombie] = []
var dragon: Dragon
var treasure: Treasure
var nest := Vector3.ZERO
var gold_spot := Vector3.ZERO
var graves: Array[Vector3] = []
var prompt := ""
## Gece sürüsü (HUD'un görev satırı bu üç alanı okur)
var active := false
var objective := ""
var time_left := -1.0
var wave := 0                  # sürmekte olan dalga
var cleared := 0               # bu sürüde temizlenen dalga
var queue: Array[int] = []     # sırada bekleyen zombi türleri
var gold_t := 0.0              # play_time: altınlar yeniden ne zaman
var dragon_t := 0.0            # play_time: ejderha ne zaman döner
var told: Array = []
var _rest := 0.0
var _spawn_t := 0.0
var _fill_t := 0.0
var _stay := 0.0
var _far_t := 5.0
var _prey: Node3D
var _hit_t := -100.0           # son canavar isabeti (saniye)
var _clock := 0.0
var _gold_node: Node3D
var _bar_layer: CanvasLayer
var _bar: ProgressBar


func _ready() -> void:
	_build_nest()
	_build_graves()
	_build_bar()


# ---------------------------------------------------------------- yerler

## Adada, merkezden r0..r1 (yarıçapın oranı) uzakta, yapıların dışında bir yer.
static func isle_point(isle: int, r0: float, r1: float) -> Vector3:
	var c: Vector3 = Isles.LIST[isle][0]
	var rad: float = Isles.LIST[isle][1]
	var p := c
	for k in 30:
		var a := randf() * TAU
		var r := randf_range(r0, r1) * rad
		p = Vector3(c.x + cos(a) * r, 0.0, c.z + sin(a) * r)
		p.y = Isles.isle_y(isle, p.x, p.z)
		if p.y > 0.4 and _free(isle, p):
			break
	return p


## Tapınağın, fenerin ve kulübenin üstü boş sayılmaz.
static func _free(isle: int, p: Vector3) -> bool:
	var c: Vector3 = Isles.LIST[isle][0]
	var d := Vector2(p.x - c.x, p.z - c.z)
	if isle == RUINS:
		return absf(d.x) > 17.0 or absf(d.y) > 8.5
	if isle == LIGHT:
		return d.distance_to(Vector2(4.0, 0.0)) > 7.5 and d.distance_to(Vector2(-8.0, 10.0)) > 5.0
	return true


## Zombinin basabileceği yer: karanın kuru kısmı ya da iskele.
static func walkable(isle: int, p: Vector3) -> bool:
	if Isles.isle_y(isle, p.x, p.z) > 0.12:
		return true
	var d := Isles.dock(isle)
	return absf(p.z - d.z) < 0.9 and p.x > d.x - 6.5 and p.x < float((Isles.LIST[isle][0] as Vector3).x)


static func _on_isle(isle: int, p: Vector3) -> bool:
	var c: Vector3 = Isles.LIST[isle][0]
	return Vector2(p.x - c.x, p.z - c.z).length() < float(Isles.LIST[isle][1]) * 1.1 and p.y > -0.3


func _build_nest() -> void:
	var c: Vector3 = Isles.LIST[VOLCANO][0]
	var rad: float = Isles.LIST[VOLCANO][1]
	var x := c.x + cos(NEST_ANGLE) * rad * NEST_R
	var z := c.z + sin(NEST_ANGLE) * rad * NEST_R
	var rim := Isles.isle_y(VOLCANO, c.x + cos(NEST_ANGLE) * rad * 0.28, c.z + sin(NEST_ANGLE) * rad * 0.28)
	nest = Vector3(x, rim + 0.12, z)
	var root := Node3D.new()
	root.position = nest + Vector3.UP * 0.15  # modelin üst yüzü kökün 15 cm altında
	root.rotation.y = NEST_YAW
	add_child(root)
	root.add_child(ModelSet.scene("res://assets/models/canavar/yuva.glb").instantiate())
	gold_spot = root.transform * Vector3(3.0, 0.0, 2.3)
	_gold_node = root.find_child("altin", true, false)
	var body := StaticBody3D.new()
	body.position = nest
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 5.7
	cy.height = 9.0
	cs.shape = cy
	cs.position.y = -4.5
	body.add_child(cs)
	add_child(body)
	treasure = Treasure.new()
	treasure.game = game
	treasure.monsters = self
	add_child(treasure)
	treasure.build(root.transform)


## Harabe Adası'nın güney yamacındaki eski mezarlık.
func _build_graves() -> void:
	var c: Vector3 = Isles.LIST[RUINS][0]
	var r := RandomNumberGenerator.new()
	r.seed = 1313
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	for k in 11:
		var p := Vector3(c.x - 14.0 + (k % 4) * 8.5 + r.randf_range(-1.2, 1.2), 0.0, c.z + 13.5 + floorf(k / 4.0) * 6.2 + r.randf_range(-0.9, 0.9))
		p.y = Isles.isle_y(RUINS, p.x, p.z)
		var n: Node3D = ModelSet.scene("res://assets/models/canavar/mezar_%d.glb" % (k % 3 + 1)).instantiate()
		n.position = p - Vector3.UP * 0.08
		n.rotation = Vector3(r.randf_range(-0.09, 0.09), PI + r.randf_range(-0.35, 0.35), r.randf_range(-0.12, 0.12))
		add_child(n)
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(0.8, 1.2, 0.3)
		cs.shape = b
		cs.transform = Transform3D(Basis.from_euler(Vector3(0, n.rotation.y, 0)), p + Vector3.UP * 0.6)
		body.add_child(cs)
		graves.append(n.transform * Vector3(0, 0, -1.3))


func _build_bar() -> void:
	_bar_layer = CanvasLayer.new()
	_bar_layer.visible = false
	add_child(_bar_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_layer.add_child(root)
	var l := Label.new()
	l.text = "KORKANAT"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color(1.0, 0.72, 0.5))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 7)
	root.add_child(l)
	_bar = ProgressBar.new()
	_bar.max_value = Dragon.HP
	_bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	bg.border_color = Color(0, 0, 0, 0.8)
	bg.set_border_width_all(2)
	_bar.add_theme_stylebox_override("background", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.86, 0.2, 0.1)
	_bar.add_theme_stylebox_override("fill", fill)
	root.add_child(_bar)
	for e: Array in [[l, Rect2(-260, 178, 520, 30)], [_bar, Rect2(-260, 210, 520, 14)]]:
		var ct: Control = e[0]
		var rc: Rect2 = e[1]
		ct.anchor_left = 0.5
		ct.anchor_right = 0.5
		ct.offset_left = rc.position.x
		ct.offset_right = rc.end.x
		ct.offset_top = rc.position.y
		ct.offset_bottom = rc.end.y


# ---------------------------------------------------------------- oyuncu

## Canavarların avı: boğazda, hayatta ve başka bir işle bağlı olmayan oyuncu (yoksa null).
func prey() -> Node3D:
	return _prey if is_instance_valid(_prey) and not TargetUtil.is_dead(_prey) and not _prey.is_queued_for_deletion() else null


func _find_prey() -> Node3D:
	var t := game.current_target()
	if game.game_state != "play" or not is_instance_valid(t) or TargetUtil.is_dead(t) or quiet() or OnFoot.under(t):
		return null
	var x := t.global_position.x
	if x < City.SEA_X + 40.0 or x > City.COAST_X - 25.0:
		return null
	return t


## Canavarların karışmadığı anlar. Kendiliğinden gelen ambulans çağrısı iş sayılmaz: yaralı binince başlar.
func quiet() -> bool:
	return game.story.active or game.race.active or game.sea.job() != null or game.air.job() != null or game.poyraz.busy()


## Zombinin oyuncuyu fark ettiği uzaklık.
func notice() -> float:
	var r := lerpf(16.0, 27.0, DayNightCycle.night)
	if _prey is OnFoot and TargetUtil.velocity(_prey).length() > 5.0:
		r += 9.0
	return r


## Zombiler iç içe girmesin.
func crowd_push(z: Zombie) -> Vector3:
	var v := Vector3.ZERO
	for o in zombies:
		if o == z or not is_instance_valid(o) or o.is_destroyed:
			continue
		var d := z.global_position - o.global_position
		d.y = 0.0
		var l := d.length()
		if l < 1.2:
			v += (d / l if l > 0.05 else Vector3(randf() - 0.5, 0, randf() - 0.5)) * (1.2 - l) * 2.5
	return v


## HUD'un görev satırı: gece sürüsü ya da hazinenin bekçileri (yoksa null).
func job() -> Node:
	if active:
		return self
	return treasure if treasure.active else null


## Yakında savaş var mı? (Polis "önümde ateş açtın" demesin.)
func fighting() -> bool:
	return job() != null or _clock - _hit_t < 6.0 or (is_instance_valid(dragon) and dragon.hunting())


## Silah sesi: zombiler gelir, ejderha uyanır.
func gunfire(pos: Vector3) -> void:
	for z in zombies:
		if is_instance_valid(z) and z.alive() and z.global_position.distance_to(pos) < 60.0:
			z.alerted = true
	if is_instance_valid(dragon):
		dragon.heard(pos)


## Uzaktan da duyulan ses: kaynak çok uzaktaysa aynı yönde daha yakından çalınır.
func far_sound(sound: String, pos: Vector3, db: float, pitch: float, unit: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var d := pos - cam.global_position
		var l := d.length()
		if l > 200.0:
			pos = cam.global_position + d / l * 200.0
			db -= (l - 200.0) * 0.025
	Sfx.play(sound, pos, db, pitch, unit)


# ---------------------------------------------------------------- isabet ve ödül

## Combat.apply bir canavara denk gelince: "monster" ya da "monster_kill".
static func hit(h: Dictionary, dmg: float, from: Vector3) -> String:
	var part: Node = h["collider"]
	var m: Variant = part.get_meta("canavar")
	if m is Zombie:
		var z: Zombie = m
		z.monsters._hit_t = z.monsters._clock
		return "monster_kill" if z.shot(dmg, h["position"], from, part) else "monster"
	var d: Dragon = m
	d.monsters._hit_t = d.monsters._clock
	if d.shot(dmg, h["position"], from, part):
		d.monsters.on_dragon_killed()
		return "monster_kill"
	return "monster"


func _count(key: String, n := 1) -> void:
	game.stats[key] = int(game.stats.get(key, 0)) + n


func _earn(amount: int) -> void:
	_count("canavar_kazanc", amount)
	game.economy.add(amount)


func _on_zombie_died(z: Zombie) -> void:
	_count("zombi")
	_earn(int(z.spec().pay))
	Sfx.play("zombie", z.global_position + Vector3.UP, 0.0, float(z.spec().pitch) * 0.7, 10.0)


func on_dragon_wake() -> void:
	_tell("ejder_uyandi", "Korkanat uyandı! Koş, siper al: ateşi kayaları aşamaz. Ağzı açıkken kafasına ateş et.", "Korkanat seni gördü!")


func on_dragon_lost() -> void:
	if game.game_state == "play":
		game.hud.show_message("Korkanat peşini bıraktı.")


func on_dragon_killed() -> void:
	var first := int(game.stats.get("ejderha", 0)) == 0
	var pay := DRAGON_FIRST if first else DRAGON_PAY
	_count("ejderha")
	_earn(pay)
	dragon_t = game.play_time + DRAGON_BACK
	game.hud.flash_big("EJDERHA DÜŞTÜ", Color(1.0, 0.72, 0.25), 3.5)
	var key := "" if treasure.opened.has(Treasure.NEST_BOX) else "  Boynundaki anahtar, yuvasındaki sandığı açar."
	game.hud.show_message("Korkanat'ı yendin: +%s%s" % [Economy.fmt(pay), key])
	Sfx.play("mission_pass")
	print("[canavar] ejderha dustu: +%d" % pay)


## İlk seferde uzun açıklama, sonra kısası.
func _tell(key: String, text: String, again := "") -> void:
	if told.has(key):
		if again != "":
			game.hud.show_message(again)
		return
	told.append(key)
	game.hud.show_message(text)


# ---------------------------------------------------------------- döngü

func _physics_process(delta: float) -> void:
	_clock += delta
	_prey = _find_prey()
	prompt = ""
	_sweep()
	_nest(delta)
	treasure.update(delta)
	if prompt == "":
		prompt = treasure.prompt
	if is_instance_valid(dragon) and dragon.state == Dragon.OLU and dragon.landed_t > 17.0:
		dragon.queue_free()
		dragon = null
	_bar_layer.visible = is_instance_valid(dragon) and (dragon.hunting() or dragon.state == Dragon.DUSUS) and game.hud.visible and game.game_state == "play"
	if _bar_layer.visible:
		_bar.value = dragon.health
	if active:
		_run_waves(delta)
	if not enabled or game.game_state == "menu":
		return
	var t := game.current_target()
	if not is_instance_valid(t):
		return
	_populate(delta, t.global_position)
	_dragon_near(t.global_position)
	_hints(delta, t.global_position)
	if job() == null:
		_try_waves(delta)


func _sweep() -> void:
	for k in range(zombies.size() - 1, -1, -1):
		var z := zombies[k]
		if not is_instance_valid(z):
			zombies.remove_at(k)
		elif z.wants_despawn:
			zombies.remove_at(k)
			z.queue_free()


func living(isle := -1) -> int:
	var n := 0
	for z in zombies:
		if is_instance_valid(z) and z.alive() and not z.wants_despawn and (isle < 0 or z.isle == isle):
			n += 1
	return n


func spawn_zombie(isle: int, pos: Vector3, kind := Zombie.WALKER, rises := true) -> Zombie:
	var z := Zombie.new()
	z.game = game
	z.monsters = self
	z.isle = isle
	z.kind = kind
	z.position = pos + Vector3.UP * 0.15
	add_child(z)
	z.reset_physics_interpolation()
	z._visual.rotation.y = randf() * TAU
	z.died.connect(_on_zombie_died.bind(z))
	zombies.append(z)
	if rises:
		z.rise()
	return z


## Yakındaki adada gece ve gündüz sayısı kadar zombi tutar; uzaklaşınca kaldırır.
func _populate(delta: float, me: Vector3) -> void:
	_fill_t -= delta
	for isle: int in [LIGHT, RUINS]:
		var c: Vector3 = Isles.LIST[isle][0]
		var d := Vector2(me.x - c.x, me.z - c.z).length()
		if d > FAR:
			for z in zombies:
				if is_instance_valid(z) and z.isle == isle:
					z.wants_despawn = true
			continue
		if active and isle == RUINS:
			continue
		var want: int = NIGHT[isle] if DayNightCycle.night > 0.5 else DAY[isle]
		var n := living(isle)
		if n > want:  # gün ağardı: boşta gezenler toprağa döner
			for z in zombies:
				if n > want and is_instance_valid(z) and z.isle == isle and z.alive() and not z.alerted and not z.in_wave and z.global_position.distance_to(me) > 25.0:
					z.wants_despawn = true
					n -= 1
		elif n < want and d < NEAR and (_fill_t <= 0.0 or d > float(Isles.LIST[isle][1]) + 45.0) and not quiet():
			_fill_t = REFILL
			var p := _spawn_point(isle, me, 16.0)
			if p != Vector3.INF:
				spawn_zombie(isle, p, Zombie.RUNNER if DayNightCycle.night > 0.5 and randf() < 0.25 else Zombie.WALKER, d < 90.0)


## Oyuncudan en az gap uzakta bir yer; Harabe'de önce mezarlar.
func _spawn_point(isle: int, me: Vector3, gap: float) -> Vector3:
	if isle == RUINS and randf() < 0.7:
		for k in 6:
			var g := graves[randi() % graves.size()]
			if g.distance_to(me) > gap * 0.6 and _empty(g):
				return g
	for k in 12:
		var p := isle_point(isle, 0.3, 0.75)
		if p.distance_to(me) > gap and _empty(p):
			return p
	return Vector3.INF


func _empty(p: Vector3) -> bool:
	return zombies.all(func(z: Zombie) -> bool: return not is_instance_valid(z) or z.global_position.distance_to(p) > 1.6)


# ---------------------------------------------------------------- gece sürüsü

func _in_ruins() -> OnFoot:
	var w := prey() as OnFoot
	return w if w != null and not w.swimming and _on_isle(RUINS, w.global_position) else null


func _try_waves(delta: float) -> void:
	if DayNightCycle.night < 0.55 or _in_ruins() == null:
		_stay = maxf(_stay - delta, 0.0)
		return
	_stay += delta
	if _stay > 7.0:
		start_waves()


func start_waves() -> void:
	treasure.give_up(false)
	active = true
	wave = 0
	cleared = 0
	_rest = 2.5
	queue.clear()
	_stay = 0.0
	objective = "Gece sürüsü geliyor!"
	far_sound("zombie", graves[0], 6.0, 0.55, 30.0)
	_tell("suru", "Gece sürüsü uyanıyor! Dalgaları temizle, para ve mermi kazan. İskeleden kaçabilirsin.", "Gece sürüsü uyanıyor!")
	print("[canavar] gece surusu basladi")


static func wave_kinds(n: int) -> Array[int]:
	var out: Array[int] = []
	for k in mini(4 + 2 * n, WAVE_MAX):
		out.append(Zombie.RUNNER if n >= 2 and k % 3 == 2 else Zombie.WALKER)
	if n % 3 == 0:
		out[out.size() / 2] = Zombie.BRUTE
	return out


static func max_alive() -> int:
	return 10 if WebPort.on() else 12


func _run_waves(delta: float) -> void:
	var w := _in_ruins()
	if w == null:
		_stay += delta
		if _stay > 4.0 or prey() == null or DayNightCycle.night < 0.4:
			stop_waves()
			return
	else:
		_stay = 0.0
	if DayNightCycle.night < 0.4:
		_tell("safak", "Şafak söktü: sürü toprağa döndü.", "Şafak söktü: sürü toprağa döndü.")
		stop_waves(false)
		return
	if _rest > 0.0:
		_rest -= delta
		if _rest <= 0.0:
			wave += 1
			queue = wave_kinds(wave)
			_spawn_t = 0.0
			Sfx.play("checkpoint", Vector3.INF, -4.0, 0.6)
		return
	_spawn_t -= delta
	var n := living(RUINS)
	if not queue.is_empty() and _spawn_t <= 0.0 and n < max_alive():
		_spawn_t = 0.5
		var me := (w as Node3D if w != null else prey()).global_position
		var p := _spawn_point(RUINS, me, 12.0)
		if p != Vector3.INF:
			var z := spawn_zombie(RUINS, p, queue.pop_back())
			z.in_wave = true
			n += 1
	for z in zombies:
		if is_instance_valid(z):
			z.in_wave = true
	objective = "Gece sürüsü  ·  %d. dalga  ·  kalan zombi: %d" % [wave, n + queue.size()]
	if n + queue.size() == 0:
		_wave_done()


func _wave_done() -> void:
	cleared = wave
	game.stats["suru_rekor"] = maxi(int(game.stats.get("suru_rekor", 0)), cleared)
	var pay := WAVE_PAY * wave
	_earn(pay)
	for i in Arsenal.W.size():
		if game.arsenal.owned[i]:
			game.arsenal.reserve[i] += int(Arsenal.W[i].mag) * 2
	if is_instance_valid(game.walker):
		game.walker.health = minf(game.walker.health + 15.0, 100.0)
	Sfx.play("star_up", Vector3.INF, -4.0, 1.15)
	game.hud.show_message("%d. dalga temizlendi: +%s, mermi ve biraz can." % [wave, Economy.fmt(pay)])
	objective = "Gece sürüsü  ·  %d. dalga yaklaşıyor" % (wave + 1)
	print("[canavar] dalga %d temizlendi" % wave)
	_rest = WAVE_REST


func stop_waves(say := true) -> void:
	if not active:
		return
	active = false
	queue.clear()
	_stay = 0.0
	for z in zombies:
		if is_instance_valid(z):
			z.in_wave = false
			if not z.is_destroyed and living(RUINS) > int(NIGHT[RUINS]):
				z.wants_despawn = true
	if say and game.game_state == "play":
		game.hud.show_message("Sürüden kurtuldun. Temizlenen dalga: %d  ·  rekorun: %d" % [cleared, int(game.stats.get("suru_rekor", 0))])


# ---------------------------------------------------------------- ejderha

func spawn_dragon() -> Dragon:
	dragon = Dragon.new()
	dragon.game = game
	dragon.monsters = self
	dragon.nest = nest
	add_child(dragon)
	return dragon


func _dragon_near(me: Vector3) -> void:
	var d := me.distance_to(nest)
	if is_instance_valid(dragon):
		if d > DRAGON_FAR and dragon.alive():
			dragon.queue_free()
			dragon = null
	elif d < DRAGON_NEAR and game.play_time >= dragon_t:
		spawn_dragon()


func gold_ready() -> bool:
	return game.play_time >= gold_t


## Yuvadaki altınlar.
func _nest(_delta: float) -> void:
	if _gold_node:
		_gold_node.visible = gold_ready()
	if not gold_ready() or prey() == null or game.poyraz.on_foot_near(gold_spot, 2.6) == null:
		return
	prompt = "E: Ejderhanın altınlarını al"
	if game.poyraz.pressed():
		take_gold()


func take_gold() -> void:
	gold_t = game.play_time + DRAGON_BACK
	_earn(GOLD)
	game.hud.show_message("Ejderhanın altınlarını aldın: +%s" % Economy.fmt(GOLD))
	if is_instance_valid(dragon) and dragon.state == Dragon.UYKU:
		dragon.wake()


# ---------------------------------------------------------------- uyarı, ses, harita

func _hints(delta: float, me: Vector3) -> void:
	_far_t -= delta
	var c: Vector3 = Isles.LIST[RUINS][0]
	var near := _prey != null and job() == null
	if near and me.distance_to(c) < 95.0:
		if not told.has("harabe"):
			_tell("harabe", "Harabe Adası: mezarlıktan ölüler kalkıyor, tapınağın ardında mühürlü bir sandık var. Gece kalırsan sürü gelir!")
	elif near and me.distance_to(nest) < 130.0 and is_instance_valid(dragon):
		if not told.has("kizil"):
			_tell("kizil", "Kızıltepe, Korkanat'ın yuvası. Gündüz uyur: yavaş yürürsen uyanmaz. Hazine sandığının anahtarı boynunda.")
	if _far_t > 0.0:
		return
	_far_t = randf_range(9.0, 18.0)
	for isle: int in [LIGHT, RUINS]:
		var o: Vector3 = Isles.LIST[isle][0]
		var d := me.distance_to(o)
		if DayNightCycle.night > 0.5 and d < 330.0 and d > 60.0:  # geceleri inlemeler suyun üstünden gelir
			far_sound("zombie", o + Vector3.UP * 3.0, 2.0, randf_range(0.6, 0.8), 32.0)
			return


func blips() -> Array:
	var out := []
	if not enabled:
		return out
	var t := game.current_target()
	var me := t.global_position if is_instance_valid(t) else Vector3.ZERO
	if is_instance_valid(dragon) and dragon.alive():
		out.append([dragon.global_position, DRAGON_COL, 9.0 if dragon.hunting() else 8.0, dragon.hunting()])
	elif game.play_time >= dragon_t:
		out.append([nest, DRAGON_COL, 7.0, false])
	if living(RUINS) == 0:
		out.append([Isles.LIST[RUINS][0], ZOMBIE_COL, 7.0, false])
	if living(LIGHT) == 0 and DayNightCycle.night > 0.5:
		out.append([Isles.LIST[LIGHT][0], ZOMBIE_COL, 7.0, false])
	for z in zombies:
		if is_instance_valid(z) and z.alive() and z.global_position.distance_to(me) < 220.0:
			out.append([z.global_position, ZOMBIE_COL, 6.0 if z.kind == Zombie.BRUTE else 4.0, false])
	out.append_array(treasure.blips())
	return out


## Büyük harita: canavar adalarının yanında kafatası ve pençe izi.
func draw_map(v: Control, to_screen: Callable) -> void:
	for isle: int in [RUINS, LIGHT]:
		var c: Vector3 = Isles.LIST[isle][0]
		var p: Vector2 = to_screen.call(Vector2(c.x, c.z)) + Vector2(-20, 0)
		var col := ZOMBIE_COL if isle == RUINS or DayNightCycle.night > 0.5 else ZOMBIE_COL.darkened(0.45)
		v.draw_circle(p, 8.5, Color(0, 0, 0, 0.85))
		v.draw_circle(p - Vector2(0, 1), 6.5, col)
		v.draw_rect(Rect2(p + Vector2(-3.5, 3), Vector2(7, 4)), col)
		for s: float in [-1.0, 1.0]:
			v.draw_circle(p + Vector2(s * 2.6, -1), 1.9, Color(0, 0, 0, 0.95))
		v.draw_line(p + Vector2(0, 4), p + Vector2(0, 7), Color(0, 0, 0, 0.9), 1.2)
	var n: Vector2 = to_screen.call(Vector2(nest.x, nest.z)) + Vector2(-26, 0)
	v.draw_circle(n, 9.5, Color(0, 0, 0, 0.85))
	var dc := DRAGON_COL if game.play_time >= dragon_t else DRAGON_COL.darkened(0.5)
	for s: float in [-1.0, 1.0]:  # iki kanat
		v.draw_colored_polygon(PackedVector2Array([n + Vector2(0, -2), n + Vector2(s * 8, -5), n + Vector2(s * 6, 2), n + Vector2(s * 3, 1)]), dc)
	v.draw_colored_polygon(PackedVector2Array([n + Vector2(-1.8, -5), n + Vector2(1.8, -5), n + Vector2(0, 7)]), dc)
	treasure.draw_map(v, to_screen)


# ---------------------------------------------------------------- kayıt

func get_state() -> Dictionary:
	return {"altin": gold_t, "ejderha": dragon_t, "soylendi": told.duplicate(), "hazine": treasure.get_state()}


func set_state(d: Dictionary) -> void:
	gold_t = float(d.get("altin", 0.0))
	dragon_t = float(d.get("ejderha", 0.0))
	told = (d.get("soylendi", []) as Array).duplicate()
	treasure.set_state(d.get("hazine", {}))


func reset() -> void:
	active = false
	wave = 0
	cleared = 0
	queue.clear()
	_stay = 0.0
	_rest = 0.0
	_fill_t = 0.0
	_prey = null
	_hit_t = -100.0
	for z in zombies:
		if is_instance_valid(z):
			z.queue_free()
	zombies.clear()
	treasure.reset()
	if is_instance_valid(dragon):
		dragon.queue_free()
	dragon = null
	prompt = ""
