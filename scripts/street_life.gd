class_name StreetLife
extends Node3D
## Sokak hayatı: seyyar satıcılar, sokak müzisyenleri ve dinleyicileri, sohbet edenler, bankta oturanlar,
## parkta top oynayanlar, bardak oyunu ve sokak hayvanları.
## Yerler sabit tohumla bir kez seçilir (her oyunda ve her oyuncuda aynıdır); sahneler oyuncu yaklaşınca
## kurulur, uzaklaşınca kalkar. İnsanlar yerinde duran yayalardır (Pedestrian.posted): tehlikede kaçar ve
## sıradan yayaya dönerler. Yayayken E: selam ver, satın al, bahşiş ver, hayvan sev, bardak oyunu oyna.

const SEED := 60317
const NEAR := 85.0
const FAR := 115.0
const MAX_PEOPLE := 30
const MAX_PEOPLE_WEB := 14
const COLOR := Color(0.55, 1.0, 0.75)
const VOICE := Color(1.0, 0.92, 0.7)
const ANGRY := Color(1.0, 0.55, 0.45)
const VENDORS := StreetData.VENDORS
const FRIENDS := StreetData.FRIENDS
const FRIEND_REWARD := 50
const FRIENDS_ALL := 2500
const TIP := 20
const SIMIT_MAX := 3
const BALL_FLY := 0.9
const BALL_HOLD := 0.75


class Site extends RefCounted:
	var kind := ""            # satici / muzik / bardak / sohbet / bank / top
	var sub := ""
	var pos := Vector3.ZERO
	var face := Vector3.FORWARD  # sahnenin önü (yerel +Z)
	var hours := Vector2(7, 24)
	var count := 1
	var root: Node3D          # null: kurulu değil
	var people: Array[Pedestrian] = []
	var lead: Pedestrian      # satıcı, müzisyen ya da bardakçı
	var cart: RigidBody3D
	var cup: CupGame
	var music: AudioStreamPlayer3D
	var ball: Node3D
	var tipped := false
	var talk := -1
	var line := 0
	var t := 0.0
	var from := 0
	var to := 1
	var closed_until := 0.0   # StreetLife saati (sn); o zamana kadar yeniden kurulmaz

	func xf() -> Transform3D:
		return Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), pos)

	## Sahnenin sahibi yerinde mi?
	func manned() -> bool:
		return root != null and is_instance_valid(lead) and lead.posted and not lead.is_down


var game: Game
var city: City
var enabled := true
var sites: Array[Site] = []
var homes: Array = []            # hayvanlar: {home, along, dog, friend, coat, node}
var friends: Array[int] = []     # sevilen adlı hayvanlar (FRIENDS sırası)
var simit := 0                   # cepteki simit: sokak hayvanına verilir
var flower := false              # eldeki çiçek: bir yayaya verilir
var prompt := ""
var act := ""                    # E'ye basınca yapılacak iş
var act_site: Site
var act_node: Node3D
var cup_site: Site               # oynanan bardak oyunu
var last_hint := ""              # testler için
var _clock := 0.0
var _t := 0.0
var _cd := 0.0
var _reach_t := 0.0
var _ask: Pedestrian        # az önce selam verilen: eve çağrılabilir
var _ask_t := 0.0
var _charm := 0             # çiçek verildiyse daha kolay gelir
var _hint_cd := 0.0
var _last_bet := 0
var _songs := {}
var _task := -1
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	add_to_group("gunfire_listeners")
	_place()
	if WebPort.bank() != null:
		for n: String in MusicGen.STREET:
			if WebPort.bank().music.has(n):
				_songs[n] = WebPort.bank().music[n]
	elif not WebPort.on():
		_task = WorkerThreadPool.add_task(_render, false, "sokak muzigi")


func _render() -> void:
	for n: String in MusicGen.STREET:
		_song_ready.call_deferred(n, Synth.to_wav(MusicGen.street(n), true))


func _song_ready(n: String, w: AudioStreamWAV) -> void:
	_songs[n] = w
	for s in sites:
		if s.kind == "muzik" and s.sub == n and s.manned():
			_play_song(s)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


# ---------------------------------------------------------------- yerleşim

## Bloğun side kenarındaki kaldırımda nokta: t kenar boyunca, curb bordürden içeri uzaklık.
## Döner: [konum, içeri (binaya) yön, kaldırım boyunca yön]
static func sidewalk(b: Vector2i, side: int, t: float, curb: float) -> Array:
	var n: Vector3 = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)][side]
	var a := Vector3(n.z, 0, n.x)
	return [block_mid(b) + n * ((City.BLOCK - City.ROAD_W) * 0.5 - curb) + a * t, -n, a]


static func block_mid(b: Vector2i) -> Vector3:
	return Vector3((b.x + 0.5) * City.BLOCK, City.CURB_H, (b.y + 0.5) * City.BLOCK)


static func _polar(a: float, r: float) -> Vector3:
	return Vector3(cos(a), 0, sin(a)) * r


## Kaldırımda işaret, kamera, kaset gibi başka bir şeyin durduğu yerler: [nokta, yarıçap]
func _busy() -> Array:
	var out: Array = []
	for m in game.stunts._marker_points():
		out.append([m, 9.0])
	out.append([game.bounty.marker.global_position, 9.0])
	for c: Transform3D in game.cameras.cams:
		out.append([c.origin, 5.0])
	for p in game.cassettes.spots:
		out.append([p, 3.5])
	if game.metro:
		for p in game.metro.stair_points():
			out.append([p, 3.0])
		out.append([game.metro.desk.global_position, 3.0])
	return out


## Blokta, dolu yerlere değmeyen bir kaldırım noktası (yoksa boş dizi); bulunan yer dolu sayılır.
func _spot(rng: RandomNumberGenerator, busy: Array, b: Vector2i, curb: float, r: float) -> Array:
	for k in 12:
		var sw := sidewalk(b, rng.randi() % 4, rng.randf_range(-20.0, 20.0), curb)
		var p: Vector3 = sw[0]
		var ok := true
		for e: Array in busy:
			var q: Vector3 = e[0]
			if Vector2(p.x - q.x, p.z - q.z).length() < float(e[1]) + r:
				ok = false
				break
		if ok:
			busy.append([p, r])
			return sw
	return []


func _add(kind: String, sub: String, pos: Vector3, face: Vector3, hours: Vector2, count: int) -> void:
	var s := Site.new()
	s.kind = kind
	s.sub = sub
	s.pos = pos
	s.face = face
	s.hours = hours
	s.count = count
	sites.append(s)


func _place() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var busy := _busy()
	for b: Vector2i in StreetData.CUP_BLOCKS:
		var sw := _spot(rng, busy, b, 0.95, 2.5)
		if not sw.is_empty():
			_add("bardak", "", sw[0], sw[1], Vector2(10, 21), 3)
	_open_places(rng)
	var by_d := {}
	for i in City.GRID:
		for j in City.GRID:
			var b := Vector2i(i, j)
			var d := City.district_of_block(b)
			if not by_d.has(d):
				by_d[d] = []
			by_d[d].append(b)
			var den: Array = StreetData.DENSITY[d]
			if rng.randf() < float(den[0]):
				var sw := _spot(rng, busy, b, 0.75, 2.6)
				if not sw.is_empty():
					var mix: Array = StreetData.VENDOR_MIX[d]
					var v: String = mix[rng.randi() % mix.size()]
					_add("satici", v, sw[0], sw[1], VENDORS[v].saat, 1)
			if rng.randf() < float(den[1]):
				var sw := _spot(rng, busy, b, 0.8, 1.5)
				if not sw.is_empty():
					_add("sohbet", "", sw[0], sw[1], Vector2(7, 24), 3 if rng.randf() < 0.35 else 2)
			if rng.randf() < float(den[2]):
				_add_home(_spot(rng, busy, b, 1.0, 1.0), rng.randf() < 0.35, -1, rng.randi() % 5)
	for i in FRIENDS.size():
		var f: Array = FRIENDS[i]
		var blocks: Array = by_d[f[2]]
		for k in 30:
			var b: Vector2i = blocks[rng.randi() % blocks.size()]
			if homes.any(func(h: Dictionary) -> bool: return int(h.friend) >= 0 and City.block_at(h.home) == b):
				continue
			var sw := _spot(rng, busy, b, 1.0, 1.0)
			if not sw.is_empty():
				_add_home(sw, f[1], i, f[3])
				break
	# Soygun işaretlerinin dibi boş kalır. Sonradan çıkarılır: rastgele sıra (adlı dostların yeri) değişmesin.
	if game.heist:
		var keep_off: Array = range(HeistData.TARGETS.size()).map(func(i: int) -> Vector3: return game.heist.door_pos(i))
		keep_off.append(game.heist.marker.global_position)
		var near := func(p: Vector3) -> bool: return keep_off.any(func(q: Vector3) -> bool: return Vector2(p.x - q.x, p.z - q.z).length() < 5.0)
		sites = sites.filter(func(s: Site) -> bool: return not near.call(s.pos))
		homes = homes.filter(func(h: Dictionary) -> bool: return int(h.friend) >= 0 or not near.call(h.home))
	print("[sokak] %d sahne, %d hayvan (%d adli)" % [sites.size(), homes.size(), FRIENDS.size()])


func _add_home(sw: Array, dog: bool, friend: int, coat: int) -> void:
	if not sw.is_empty():
		homes.append({"home": sw[0], "along": sw[2], "dog": dog, "friend": friend, "coat": coat, "node": null})


## Meydan, saat kulesi ve gölet: müzisyenler ve banklar; diğer parklar: top oynayanlar.
func _open_places(rng: RandomNumberGenerator) -> void:
	var plaza := block_mid(City.PLAZA_BLOCK)
	var clock := block_mid(City.CLOCK_BLOCK)
	var pond := block_mid(City.POND_BLOCK)
	var diag := Vector3(1, 0, 1).normalized()
	var west := Vector3(-1, 0, 1).normalized()
	_add("muzik", "sokak_gitar", plaza + diag * 27.0, -diag, Vector2(10, 23), 6)
	_add("muzik", "sokak_saz", clock + diag * 23.0, -diag, Vector2(10, 23), 6)
	_add("muzik", "sokak_gitar", pond + west * 26.0, west, Vector2(10, 20), 4)
	# banklar: City._bench çağrılarıyla aynı yerler
	for k in 8:
		_bench(rng, plaza, plaza + _polar(k * TAU / 8.0 + 0.39, 12.5))
	var tower := clock + Vector3(5.0, 0, 5.0)
	for k in 4:
		_bench(rng, tower, tower + _polar(k * TAU / 4.0 + 0.4, 7.5))
		_bench(rng, pond, pond + _polar(k * TAU / 4.0 + 0.4, 17.0))
	for b in city.park_blocks:
		if b != City.POND_BLOCK:
			_add("top", "", block_mid(b), Vector3.BACK, Vector2(9, 20), 3)


func _bench(rng: RandomNumberGenerator, center: Vector3, p: Vector3) -> void:
	var r := rng.randf()
	if r < 0.8:
		_add("bank", "", p, (center - p).normalized(), Vector2(8, 23), 2 if r < 0.35 else 1)


# ---------------------------------------------------------------- kurma ve kaldırma

static func in_hours(h: float, w: Vector2) -> bool:
	return (h >= w.x and h < w.y) if w.x <= w.y else (h >= w.x or h < w.y)


func _me() -> Node3D:
	if is_instance_valid(game.player):
		return game.player
	return game.walker


func people_count() -> int:
	var n := 0
	for s in sites:
		n += s.people.size()
	return n


func _open_now(s: Site) -> bool:
	if _clock < s.closed_until or not in_hours(game.daynight.hours, s.hours):
		return false
	return Weather.rain < 0.35 or s.kind == "satici"  # yağmurda yalnızca satıcılar kalır


func _refresh() -> void:
	var me := _me()
	if not is_instance_valid(me):
		return
	var p := me.global_position
	var want: Array = []
	for s in sites:
		var d := Vector2(s.pos.x - p.x, s.pos.z - p.z).length()
		if s.root:
			if d > FAR or (d > 35.0 and not _open_now(s)):
				close(s)
		elif enabled and d < NEAR and _open_now(s):
			want.append([d, s])
	want.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var cap := MAX_PEOPLE_WEB if WebPort.on() else MAX_PEOPLE
	var n := people_count()
	var built := 0
	for e: Array in want:
		var s: Site = e[1]
		if built >= 2 or n + s.count > cap:  # kare takılmasın: turda en çok iki sahne
			break
		open(s)
		n += s.people.size()
		built += 1
	for h: Dictionary in homes:
		var hp: Vector3 = h.home
		if is_instance_valid(h.node):
			var a: StreetAnimal = h.node
			if a.global_position.distance_to(p) > FAR * 0.8 and a.follow_t <= 0.0:
				a.queue_free()
				h.node = null
		elif enabled and hp.distance_to(p) < NEAR * 0.75:
			h.node = _make_animal(h)


func _make_animal(h: Dictionary) -> StreetAnimal:
	var a := StreetAnimal.new()
	a.dog = h.dog
	a.friend = h.friend
	a.coat = h.coat
	a.home = h.home
	a.along = h.along
	a.position = h.home
	add_child(a)
	a.reset_physics_interpolation()
	return a


func _person(s: Site, local: Vector3, look_local: Vector3, emote := "", lift := 0.0) -> Pedestrian:
	var xf := s.root.transform
	var p := game.peds.make_passenger(xf * local)
	var f := xf.basis * look_local
	f.y = 0.0
	p.post(f.normalized(), emote, lift)
	p.knocked.connect(game.peds._on_knocked.bind(p))
	s.people.append(p)
	return p


func open(s: Site) -> void:
	s.root = Node3D.new()
	s.root.transform = s.xf()
	add_child(s.root)
	s.tipped = false
	s.talk = -1
	s.t = _rng.randf_range(1.0, 4.0)
	match s.kind:
		"satici":
			_open_vendor(s)
		"muzik":
			_open_music(s)
		"bardak":
			s.cup = CupGame.new()
			s.root.add_child(s.cup)
			s.cup.round_over.connect(_on_round.bind(s))
			s.lead = _person(s, Vector3(0, 0, -0.62), Vector3(0, 0, 1))
			_person(s, Vector3(-1.2, 0, 0.35), Vector3(1, 0, -0.35))
			_person(s, Vector3(1.25, 0, 0.5), Vector3(-1, 0, -0.45))
		"sohbet":
			for k in s.count:
				var o := _polar(k * TAU / s.count + (0.0 if s.count == 2 else 0.5), 0.58)
				_person(s, o, -o)
		"bank":
			for k in s.count:
				_person(s, Vector3(0.45 * (1 - 2 * k) if s.count == 2 else 0.0, 0, 0.02), Vector3(0, 0, 1), "sit", seat_lift())
		"top":
			_open_ball(s)


## Bankta oturanın görüntüsü ne kadar yukarı kalkar (hazır karakter yere oturur, kodla çizilen sandalyeye).
static func seat_lift() -> float:
	return 0.27 if ModelSet.small_people() else -0.34


func _open_vendor(s: Site) -> void:
	var v: Dictionary = VENDORS[s.sub]
	var c := RigidBody3D.new()
	c.mass = 70.0
	c.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	c.freeze = true
	c.collision_layer = 2  # kamera kolu tezgâha takılmasın diye araç katmanında
	c.collision_mask = 1 | 2
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = v.boy
	cs.shape = sh
	cs.position.y = sh.size.y * 0.5 + 0.02
	c.add_child(cs)
	c.add_child(StreetKit.spawn(v.model, v.tente, v.tente))
	s.root.add_child(c)
	s.cart = c
	s.lead = _person(s, Vector3(sh.size.x * 0.5 + 0.5, 0, 0.0), Vector3(0, 0, 1))


func _open_music(s: Site) -> void:
	s.lead = _person(s, Vector3.ZERO, Vector3(0, 0, 1), "play")
	var ins := StreetKit.spawn("saz" if s.sub == "sokak_saz" else "gitar", Color.WHITE, Color.WHITE, 90.0)
	ins.set_meta("esya", true)
	ins.position = Vector3(0.1, 0.72, -0.36) if ModelSet.small_people() else Vector3(0.1, 1.02, -0.25)
	ins.rotation = Vector3(0, PI, 0.22)
	s.lead._visual.add_child(ins)
	var box := StreetKit.spawn("gitar_kilifi")
	box.position = Vector3(0, 0, 1.05)
	s.root.add_child(box)
	for k in s.count - 1:
		var a := lerpf(-0.95, 0.95, float(k) / maxf(s.count - 2, 1))
		var o := Vector3(sin(a) * 2.9, 0, cos(a) * 2.9 + 0.2)
		_person(s, o, -o, "yes" if k % 3 == 1 else "")
	s.music = AudioStreamPlayer3D.new()
	s.music.bus = "SFX"
	s.music.unit_size = 5.0
	s.music.max_distance = 70.0
	s.music.volume_db = -3.0
	s.music.position.y = 1.2
	s.root.add_child(s.music)
	_play_song(s)


func _play_song(s: Site) -> void:
	if _songs.has(s.sub) and not s.music.playing:
		s.music.stream = _songs[s.sub]
		s.music.play()


## Parkta ağaçların arasında açık bir yer arar; bulamazsa sahne kurulmaz.
func _open_ball(s: Site) -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var cyl := CylinderShape3D.new()
	cyl.height = 1.0
	q.shape = cyl
	q.collision_mask = 1
	var at := Vector3.INF
	for r: float in [4.4, 3.6]:
		cyl.radius = r
		for k in 40:
			var c := s.pos + _polar(k * 2.4, 2.6 * sqrt(k))
			q.transform = Transform3D(Basis.IDENTITY, c + Vector3.UP * 1.2)
			if at == Vector3.INF and space.intersect_shape(q, 1).is_empty():
				at = c
	if at == Vector3.INF:
		s.closed_until = INF
		return
	s.root.position = at
	for k in 3:
		var o := _polar(k * TAU / 3.0, 3.1)
		_person(s, o, -o)
	s.ball = StreetKit.spawn("futbol_topu", Color.WHITE, Color.WHITE, 70.0)
	s.root.add_child(s.ball)
	s.from = 0
	s.to = 1
	s.t = 0.0


func close(s: Site) -> void:
	if s == cup_site:
		_leave_cup()
	for p in s.people:
		if not is_instance_valid(p):
			continue
		if p.posted:
			p.queue_free()
		else:
			game.peds.adopt(p)
	s.people.clear()
	if is_instance_valid(s.root):
		s.root.queue_free()
	s.root = null
	s.lead = null
	s.cart = null
	s.cup = null
	s.music = null
	s.ball = null


func reset() -> void:
	_leave_cup()
	for s in sites:
		if s.root:
			close(s)
		if s.closed_until != INF:
			s.closed_until = 0.0
	for h: Dictionary in homes:
		if is_instance_valid(h.node):
			h.node.queue_free()
		h.node = null
	act = ""
	prompt = ""


# ---------------------------------------------------------------- her kare

func _physics_process(delta: float) -> void:
	_clock += delta
	_cd = maxf(_cd - delta, 0.0)
	_hint_cd = maxf(_hint_cd - delta, 0.0)
	_ask_t = maxf(_ask_t - delta, 0.0)
	_t -= delta
	if _t <= 0.0:
		_t = 0.4
		_refresh()
	var me := _me()
	if not is_instance_valid(me):
		return
	for h: Dictionary in homes:
		if is_instance_valid(h.node):
			(h.node as StreetAnimal).target = me
	for s in sites:
		if s.root:
			_update_site(s, me)
			s.t -= delta
	if _reach_t > 0.0:
		_reach_t -= delta
		if _reach_t <= 0.0 and is_instance_valid(game.walker):
			game.walker.set_emote("")
	_pick_act()
	if game.game_state != "play":
		_leave_cup()
	elif cup_site:
		_update_cup()
	elif act != "" and _cd <= 0.0 and not game.taunt.ready_now() and Input.is_action_just_pressed("talk"):
		use()


func _update_site(s: Site, me: Node3D) -> void:
	# yerinden kaçanlar (ve ölenler) sıradan yayaya döner
	for p: Pedestrian in s.people.duplicate():
		if not is_instance_valid(p):
			s.people.erase(p)
		elif p.is_destroyed or (not p.posted and not p.is_down):
			s.people.erase(p)
			game.peds.adopt(p)
	var d := me.global_position.distance_to(s.pos)
	match s.kind:
		"satici":
			_watch_cart(s)
			if s.t <= 0.0 and s.manned():
				s.t = _rng.randf_range(7.0, 14.0)
				if d < 20.0 and game.wanted.stars == 0:
					StreetKit.say(s.lead, _any(VENDORS[s.sub].ses), 2.6, VOICE)
					_gesture(s.lead, "give", 0.7)
		"muzik":
			if not s.manned() and s.music.playing:
				s.music.stop()
		"sohbet":
			_chat(s, d)
		"bank":
			if s.t <= 0.0 and not s.people.is_empty():
				s.t = _rng.randf_range(15.0, 30.0)
				if d < 9.0:
					StreetKit.say(s.people[0], _any(StreetData.BENCH_LINES), 2.6, Color.WHITE, 1.75)
		"top":
			_kick_about(s, me)


func _any(a: Array) -> String:
	return a[_rng.randi() % a.size()]


## Kişi kısa süre bir hareket yapar, sonra eski hâline döner.
func _gesture(p: Pedestrian, e: String, secs: float) -> void:
	var now: String = p._visual.emote
	if now == "sit" or now == "play":
		return
	p.set_emote(e)
	var tw := p.create_tween()
	tw.tween_interval(secs)
	tw.tween_callback(func() -> void:
		if p._visual.emote == e:
			p.set_emote(""))


func _chat(s: Site, d: float) -> void:
	if s.t > 0.0 or s.people.size() < 2:
		return
	if d > 16.0:
		s.t = 1.0
		return
	if s.talk < 0:
		s.talk = _rng.randi() % StreetData.TALKS.size()
		s.line = 0
	var lines: Array = StreetData.TALKS[s.talk]
	if s.line >= lines.size():
		s.talk = -1
		s.t = _rng.randf_range(4.0, 9.0)
		return
	var who := s.people[s.line % s.people.size()]
	StreetKit.say(who, lines[s.line], 3.0)
	_gesture(who, _any(["yes", "give", "no"]), 1.3)
	s.line += 1
	s.t = 3.3


## Tezgâha hızla gelen araç onu devirir: gövde fiziğe açılır, satıcı kaçar.
func _watch_cart(s: Site) -> void:
	if s.tipped or not is_instance_valid(s.cart):
		return
	for v in Vehicle.fast_ones(get_tree()):
		if not is_instance_valid(v):
			continue
		var vel := v.velocity_now()
		var to := s.cart.global_position - v.global_position
		to.y = 0.0
		var sp := vel.length()
		if sp < 4.0 or to.length() > 3.6 + sp * 0.06:
			continue
		var f := vel.normalized()
		if to.dot(f) > 0.0 and (to - f * to.dot(f)).length() < 2.0:
			tip_over(s, v)
			return


func tip_over(s: Site, v: Vehicle) -> void:
	s.tipped = true
	s.cart.freeze = false
	s.closed_until = _clock + 120.0
	if s.manned():
		StreetKit.say(s.lead, "Tezgâhım!", 3.0, ANGRY)
		s.lead.flee(v.global_position, 4.0)
	if v == game.player:
		game.hud.show_message("%s tezgâhını devirdin!" % String(VENDORS[s.sub].ad))
		game.wanted.add_heat(0.35, "Seyyar satıcının tezgâhını devirdin!")


## Üç kişi topu birbirine atar (s.t vuruştan beri geçen sürenin eksisi). Araya giren oyuncu pası keser.
func _kick_about(s: Site, me: Node3D) -> void:
	if s.ball == null or s.people.size() < 3:
		return
	var a := s.people[s.from].global_position
	var b := s.people[s.to].global_position
	var dir := (b - a).normalized()
	var el := -s.t
	var u := clampf(el / BALL_FLY, 0.0, 1.0)
	var p := (a + dir * 0.55).lerp(b - dir * 0.55, 1.0 - pow(1.0 - u, 1.6))
	p.y = a.y + 0.13 + sin(u * PI) * 0.5
	s.ball.global_position = p
	if u < 1.0:
		s.ball.rotate_object_local(Vector3.RIGHT, 0.25)
	s.people[s.to].post_face = -dir
	var w := game.walker
	var cut := is_instance_valid(w) and me == w and u > 0.15 and u < 0.95 \
		and Vector2(w.global_position.x - p.x, w.global_position.z - p.z).length() < 0.9
	if el < BALL_FLY + BALL_HOLD and not cut:
		return
	s.from = s.to
	s.to = (s.from + 1 + _rng.randi() % 2) % 3
	s.t = 0.0
	var k := s.people[s.from]
	if cut:
		StreetKit.say(k, _any(["Güzel kestin!", "Araya girdi!", "Gel sen de oyna!"]), 2.0)
	k.post_face = (s.people[s.to].global_position - k.global_position).normalized()
	_gesture(k, "kick", 0.45)
	Sfx.play("ball", k.global_position, -6.0, _rng.randf_range(0.9, 1.1), 5.0)


# ---------------------------------------------------------------- silah sesi

func on_gunfire(pos: Vector3, _loud: float) -> void:
	scare(pos, 30.0)


func scare(pos: Vector3, r: float) -> void:
	for s in sites:
		for p in s.people:
			if is_instance_valid(p) and p.global_position.distance_to(pos) < r:
				p.flee(pos, 6.0)
	for h: Dictionary in homes:
		if is_instance_valid(h.node) and h.node.global_position.distance_to(pos) < r:
			(h.node as StreetAnimal).flee(pos, 4.0)


# ---------------------------------------------------------------- E tuşu

## Oyuncunun yanındaki en uygun iş: önce sahneler, sonra hayvanlar, sonra yayalar.
func _pick_act() -> void:
	act = ""
	prompt = ""
	act_site = null
	act_node = null
	var w := game.walker
	if game.game_state != "play" or game.story.prompt != "" or cup_site or not is_instance_valid(w) or w.in_car_anim() or w.is_down or w.aiming \
			or game.snatch.state == "carry" or game.arsenal.shop_open >= 0:
		return
	var p := w.global_position
	for s in sites:
		if not s.manned():
			continue
		var d := Vector2(s.pos.x - p.x, s.pos.z - p.z).length()
		if s.kind == "satici" and not s.tipped and d < 2.2:
			var v: Dictionary = VENDORS[s.sub]
			_offer("al", s, null, "%s al  %s" % [v.mal, Economy.fmt(int(v.fiyat))])
		elif s.kind == "muzik" and d < 3.2:
			_offer("bahsis", s, null, "Bahşiş ver  %s" % Economy.fmt(TIP))
		elif s.kind == "bardak" and d < 2.1:
			_offer("bardak", s, null, "Bardak oyunu oyna")
		if act != "":
			return
	if _ask_t > 0.0 and not flower and is_instance_valid(_ask) and not _ask.is_down and not _ask.is_destroyed and _ask._flee_t <= 0.0 \
			and not _ask.has_meta("eve_soruldu") and _ask.global_position.distance_to(p) < 3.5 and game.home.invite_block() == "":
		_offer("cagir", null, _ask, "Eve çağır")
		return
	var bd := 1.9
	var a: StreetAnimal = null
	for h: Dictionary in homes:
		if not is_instance_valid(h.node):
			continue
		var c: StreetAnimal = h.node
		var d := c.global_position.distance_to(p)
		if d < bd and not c.fleeing() and c.state != "sevil":
			bd = d
			a = c
	if a:
		if simit > 0 and a.follow_t <= 0.0:
			_offer("besle", null, a, "%s: simit ver" % animal_name(a))
		else:
			_offer("sev", null, a, "%s: sev" % animal_name(a))
		return
	bd = 2.0
	var best: Pedestrian = null
	for q in _listeners():
		var d := q.global_position.distance_to(p)
		if d < bd and not q.is_down and not q.is_destroyed and q._flee_t <= 0.0 and q.pause_t <= 0.0:
			bd = d
			best = q
	if best:
		_offer("selam", null, best, "Çiçeği ver" if flower else "Selam ver")


static func animal_name(a: StreetAnimal) -> String:
	if a.friend >= 0:
		return String(FRIENDS[a.friend][0])
	return "Köpek" if a.dog else "Kedi"


## Selam verilebilecek herkes: sıradan yayalar ve sahnelerdeki insanlar.
func _listeners() -> Array[Pedestrian]:
	var out: Array[Pedestrian] = []
	for q in game.peds.peds:
		if is_instance_valid(q) and not q.hailing and not q.thief_run and q.walk_to == Vector3.INF and not q.has_meta("bounty"):
			out.append(q)
	for s in sites:
		for q in s.people:
			if is_instance_valid(q):
				out.append(q)
	return out


func _offer(a: String, s: Site, n: Node3D, text: String) -> void:
	act = a
	act_site = s
	act_node = n
	prompt = "E: " + text


## E'ye basıldı (testler doğrudan çağırır).
func use() -> void:
	_cd = 0.4
	match act:
		"al":
			_buy(act_site)
		"bahsis":
			_tip(act_site)
		"bardak":
			_sit_cup(act_site)
		"sev":
			_pet(act_node as StreetAnimal, false)
		"besle":
			_pet(act_node as StreetAnimal, true)
		"selam":
			_greet(act_node as Pedestrian)
		"cagir":
			_invite(act_node as Pedestrian)


func _pay(cost: int) -> bool:
	if game.economy.money < cost:
		game.hud.show_message("Yeterli paran yok: %s gerekli." % Economy.fmt(cost))
		return false
	game.economy.add(-cost)
	return true


func _buy(s: Site) -> void:
	var v: Dictionary = VENDORS[s.sub]
	var w := game.walker
	if game.wanted.stars > 0:
		StreetKit.say(s.lead, _any(StreetData.GREET_WANTED), 2.4, ANGRY)
		game.hud.show_message("%s aranırken sana satış yapmaz!" % String(v.ad))
		return
	# karnı aç olan, canı dolu olsa da yer (simidi ise ancak iyice acıkınca; yoksa cebine koyar)
	var full := w.health >= 100.0 and not game.life.hungry(40.0 if s.sub == "simit" else 80.0)
	if s.sub == "cicek" and flower:
		game.hud.show_message("Elinde zaten çiçek var. Bir yayaya ver (E).")
		return
	if s.sub == "simit" and full and simit >= SIMIT_MAX:
		game.hud.show_message("Cebinde yeterince simit var. Sokak hayvanlarına verebilirsin (E).")
		return
	if int(v.can) > 0 and full and s.sub != "simit":
		game.hud.show_message("Canın zaten dolu.")
		return
	if not _pay(int(v.fiyat)):
		return
	game.stats["sokak_alis"] = int(game.stats.get("sokak_alis", 0)) + 1
	_gesture(s.lead, "give", 0.9)
	_reach("give", 0.8)
	StreetKit.say(s.lead, _any(["Yine bekleriz!", "Bereket versin!", "Güle güle!"]), 2.4, VOICE)
	if s.sub == "cicek":
		flower = true
		game.hud.show_message("Bir demet çiçek aldın. Bir yayaya verirsen sana bildiği bir yeri söyler (E).")
	elif full:
		simit += 1
		game.hud.show_message("Simit cebinde (%d/%d). Bir sokak hayvanına verirsen peşine takılır (E)." % [simit, SIMIT_MAX])
	else:
		w.health = minf(w.health + float(v.can), 100.0)
		game.life.ate(float(v.can))
		game.hud.show_message("%s yedin, can: %d" % [v.mal, roundi(w.health)])


func _tip(s: Site) -> void:
	if not _pay(TIP):
		return
	StreetKit.say(s.lead, _any(["Çok sağ ol!", "Var ol!", "Bu parça sana gelsin!"]), 2.6, VOICE)
	Sfx.play("applause", s.pos + Vector3.UP, -4.0, _rng.randf_range(0.95, 1.05), 7.0)
	for p in s.people:
		_gesture(p, "yes", 2.2)
	_reach("give", 0.8)


## Oyuncunun kısa el hareketi.
func _reach(e: String, secs: float) -> void:
	game.walker.set_emote(e)
	_reach_t = secs


func _pet(a: StreetAnimal, food: bool) -> void:
	if not is_instance_valid(a):
		return
	var w := game.walker
	w.face_dir(a.global_position - w.global_position, 1.0, 1000.0)
	_reach("pick", 1.2)
	a.pet()
	game.stats["hayvan_sev"] = int(game.stats.get("hayvan_sev", 0)) + 1
	game.life.fun(8.0, 4.0)
	game.life.event("hayvan")
	var nm := animal_name(a)
	if food and simit > 0:
		simit -= 1
		a.feed()
		game.hud.show_message("%s simidi yedi ve peşine takıldı." % nm)
	if a.friend < 0:
		StreetKit.say(a, "Hav!" if a.dog else "Mırrr", 1.8, Color.WHITE, 0.95)
		return
	StreetKit.say(a, nm, 2.4, COLOR, 0.95)
	if friends.has(a.friend):
		return
	friends.append(a.friend)
	var pay := FRIEND_REWARD
	var msg := "Yeni sokak dostu: %s  (%d/%d)  +%s" % [nm, friends.size(), FRIENDS.size(), Economy.fmt(FRIEND_REWARD)]
	if friends.size() == FRIENDS.size():
		pay += FRIENDS_ALL
		msg += "  ·  Hepsini buldun, ödül %s!" % Economy.fmt(FRIENDS_ALL)
		game.hud.flash_big("SOKAĞIN DOSTU", COLOR, 2.0)
		Sfx.play("mission_pass", Vector3.INF, -4.0)
	else:
		Sfx.play("checkpoint", Vector3.INF, -6.0, 1.2)
	game.economy.add(pay)
	game.hud.show_message(msg)
	print("[sokak] dost: %s (%d/%d)" % [nm, friends.size(), FRIENDS.size()])


func _greet(p: Pedestrian) -> void:
	if not is_instance_valid(p):
		return
	_ask = p if game.wanted.stars == 0 and not p.has_meta("eve_soruldu") else null
	_ask_t = 5.0
	_charm = 25 if flower else 0
	var w := game.walker
	var to := w.global_position - p.global_position
	to.y = 0.0
	w.face_dir(-to, 1.0, 1000.0)
	var h := 1.75 if p.post_lift != 0.0 else 2.15
	if game.wanted.stars > 0:
		StreetKit.say(p, _any(StreetData.GREET_WANTED), 2.4, ANGRY, h)
		p.flee(w.global_position, 3.0)
		return
	_reach("yes", 0.7)
	game.life.fun(2.0, 7.0)
	if p.posted:
		_gesture(p, "yes", 1.2)
	else:
		p.post_face = to.normalized()
		p.pause_t = 2.8
		p.set_emote("yes")
	if flower:
		flower = false
		game.hud.show_message("Çiçeği verdin. %s" % hint(p, h, "Ne kadar incesin! "))
		return
	if _hint_cd <= 0.0 and _rng.randf() < 0.25:
		_hint_cd = 120.0
		game.hud.show_message(hint(p, h, ""))
		return
	var pool := StreetData.GREET
	if Weather.rain > 0.3:
		pool = StreetData.GREET_RAIN
	elif DayNightCycle.night > 0.6:
		pool = StreetData.GREET_NIGHT
	StreetKit.say(p, _any(pool), 2.4, Color.WHITE, h)


## Selamdan sonra: evine misafir çağırır (Home.invite).
func _invite(p: Pedestrian) -> void:
	_ask = null
	if not is_instance_valid(p):
		return
	if not p.posted:
		p.pause_t = maxf(p.pause_t, 2.6)
	_reach("give", 0.8)
	_gesture(p, "yes" if game.home.invite(p, _charm) else "no", 1.4)


## Yaya en yakın bulunmamış kaseti söyler; başka hedef noktası yoksa haritaya işaretler.
func hint(p: Pedestrian, h: float, pre: String) -> String:
	var me := game.walker.global_position
	var best := Vector3.INF
	for i in game.cassettes.spots.size():
		var q := game.cassettes.spots[i]
		if not game.cassettes.taken[i] and (best == Vector3.INF or q.distance_to(me) < best.distance_to(me)):
			best = q
	if best == Vector3.INF:
		last_hint = ""
		StreetKit.say(p, pre + "Bu şehri benden iyi biliyorsun!", 3.4, Color.WHITE, h)
		return "Sana gösterecek yer kalmamış."
	last_hint = city.district_name(city.district_at(best))
	StreetKit.say(p, pre + "%s tarafında parlayan bir kaset gördüm." % last_hint, 3.6, COLOR, h)
	if game.has_waypoint:
		return "%s tarafında bir kayıp kaset varmış." % last_hint
	game.set_waypoint(Vector2(best.x, best.z))
	return "%s tarafında bir kayıp kaset varmış: haritana işaretlendi." % last_hint


# ---------------------------------------------------------------- bardak oyunu

func playing() -> bool:
	return cup_site != null


func panel_text() -> String:
	if cup_site == null:
		return ""
	var c := cup_site.cup
	var t := "BARDAK OYUNU   (paran: %s)\n" % Economy.fmt(game.economy.money)
	match c.state:
		"bos":
			t += "\nBahis: %s\nBilirsen iki katını alırsın.\n\nE   Oyna\nF   Kalk" % Economy.fmt(c.bet())
		"goster":
			t += "\nBilyeye iyi bak..."
		"karistir":
			t += "\nGözünü ayırma!"
		"sec":
			t += "\nBilye hangi bardakta?\n\n1   Soldaki\n2   Ortadaki\n3   Sağdaki"
		"sonuc":
			t += ("\nBildin!  +%s" if c.won else "\nBilemedin.  -%s") % Economy.fmt(_last_bet)
	return t


func _sit_cup(s: Site) -> void:
	if game.wanted.stars > 0:
		StreetKit.say(s.lead, "Polis peşinde, git başımdan!", 2.4, ANGRY)
		return
	cup_site = s
	s.cup.level = 0
	var w := game.walker
	w.controls_enabled = false
	w.velocity = Vector3.ZERO
	w.visible = false  # kamera oyuncunun başının olduğu yerden bakar
	game.camera.focus_xf = s.cup.view_xf()
	game.camera.focus_on = true
	StreetKit.say(s.lead, "Bilyeyi bul, parayı al!", 2.6, VOICE)


func start_round() -> bool:
	var c := cup_site.cup
	if c.playing() or not _pay(c.bet()):
		return false
	_last_bet = c.bet()
	c.begin()
	return true


func _update_cup() -> void:
	var s := cup_site
	var w := game.walker
	if not is_instance_valid(w) or w.is_down or not s.manned() or game.wanted.stars > 0:
		_leave_cup()
		return
	var c := s.cup
	if c.state == "sec":
		for k in 3:
			if Input.is_action_just_pressed("weapon_%d" % (k + 1)):
				c.pick(k)
				break
	elif c.state == "bos" and _cd <= 0.0:
		if c.level >= CupGame.BETS.size():
			_bust_cup(s)
		elif Input.is_action_just_pressed("talk"):
			_cd = 0.3
			start_round()
		elif Input.is_action_just_pressed("interact"):
			_leave_cup()


func _on_round(won: bool, amount: int, _level: int, s: Site) -> void:
	if s != cup_site:
		return
	if won:
		game.economy.add(amount * 2)
		StreetKit.say(s.lead, _any(["Gözün keskinmiş!", "Şans işte...", "Bir el daha?"]), 2.4, VOICE)
	else:
		StreetKit.say(s.lead, _any(["Yanlış bardak!", "El çabuk, göz aldanır!", "Bir daha dene?"]), 2.4, VOICE)
		Sfx.play("mission_fail", Vector3.INF, -12.0, 1.3)
	game.stats["bardak_kazanc"] = int(game.stats.get("bardak_kazanc", 0)) + (amount if won else -amount)


## Dört el üst üste bilindi: bardakçı polis geliyor diye tezgâhı bırakıp kaçar.
func _bust_cup(s: Site) -> void:
	_leave_cup()
	s.closed_until = _clock + 600.0
	StreetKit.say(s.lead, "Polis geliyor, topla!", 3.0, ANGRY)
	s.lead.flee(game.walker.global_position, 5.0)
	game.hud.show_message("Dört eli de bildin! Bardakçı tezgâhı bırakıp kaçtı.")
	Sfx.play("mission_pass", Vector3.INF, -6.0)


func _leave_cup() -> void:
	if cup_site == null:
		return
	var s := cup_site
	cup_site = null
	_cd = 0.5
	if is_instance_valid(s.cup):
		if s.cup.state in ["goster", "karistir", "sec"]:  # el yarım kaldı: bahis geri
			game.economy.add(_last_bet)
		s.cup.stop()
	game.camera.focus_on = false
	if is_instance_valid(game.walker):
		game.walker.visible = true
		game.walker.controls_enabled = game.game_state == "play"


# ---------------------------------------------------------------- harita ve kayıt

## Mini harita: yakındaki, henüz tanışılmamış adlı hayvanlar.
func near_blips(p: Vector3) -> Array:
	var out := []
	for h: Dictionary in homes:
		if int(h.friend) >= 0 and not friends.has(int(h.friend)) and is_instance_valid(h.node):
			var q: Vector3 = h.node.global_position
			if q.distance_to(p) < 50.0:
				out.append([q, COLOR, 5.0, false])
	return out


func get_state() -> Dictionary:
	return {"dost": friends.duplicate(), "simit": simit, "cicek": flower}


func set_state(d: Variant) -> void:
	friends.clear()
	simit = 0
	flower = false
	if not d is Dictionary:
		return
	var dd := d as Dictionary
	for x: Variant in dd.get("dost", []):
		var i := int(x)
		if i >= 0 and i < FRIENDS.size() and not friends.has(i):
			friends.append(i)
	simit = clampi(int(dd.get("simit", 0)), 0, SIMIT_MAX)
	flower = bool(dd.get("cicek", false))
