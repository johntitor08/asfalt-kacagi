class_name HomeSim
extends Node3D
## Evin içindeki kişi: oyuncu (who "") ya da bir komşu. İş sırasını (queue) adım adım yürütür:
## her adımda bir yere yürür, duruşa geçer ve süresi dolana dek kalır. Süreler oyun dakikasıdır
## (1 saniye = 1,5 dakika), zaman hızı Home'dan gelir.
##
## İş: {ad, id, adimlar: [...], bit: Callable (isteğe bağlı), oto: kendiliğinden mi}
## Adım: {yer: "on" | "ust" | "cevre" | "nokta" | "kisi" | "burada", esya: HomeGrid.Item, yuva: sıra,
##        nokta: Vector3, kisi: HomeSim, poz, dk, ver: {ihtiyaç: toplam}, xp: [beceri, puan],
##        bas: Callable, bit: Callable, dur: Callable -> bool (erken bitsin mi)}

const SPEED := 2.3
const BODY := 0.84                   # hazır karakterler iri kafalı: eşyalara sığsın diye evde biraz küçük
const SEATS := ["sandalye", "koltuk", "kanepe_luks"]
const MIN_PER_SEC := 1.5

var home: Home
var who := ""
var model: HumanModel
var queue: Array[Dictionary] = []
var idle := 0.0                       # boş geçen oyun dakikası
var pose := "stand"
var path := PackedVector3Array()
var left := 0.0                       # adımın kalan süresi (dk)
var total := 0.0
var busy_with: HomeSim                # sohbet ettiği kişi (kendi işini bekletir)
var leaving := false
var _step := -1
var _walking := false
var _seat: HomeGrid.Item
var _seat_i := -1
var _hold: HomeGrid.Item             # yürürken ayırttığı yer
var _hold_i := -1
var _blanket: MeshInstance3D
var _zzz := 0.0
var _phase := 0.0
var _t := 0.0
var _gap := 0.0                       # sarılırken karşısındakine uzaklığı


func setup(h: Home, id: String) -> void:
	home = h
	who = id
	model = HumanModel.new()
	if id == "":
		model.copy_look(h.game._player_look)
	elif h.life.met.has(id):
		var r := RandomNumberGenerator.new()
		r.seed = int(h.life.met[id])
		model.randomize_look(r)  # sokaktaki görünüşüyle gelir
	else:
		var d: Dictionary = LifeData.NPCS[id]
		model.kenney_id = d.model
		model.shirt_color = d.gomlek
		model.hair_style = HumanModel.HAIR_LONG if String(d.model).contains("female") else HumanModel.HAIR_SHORT
	model.build_model()
	add_child(model)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func relook() -> void:
	model.queue_free()
	setup(home, who)
	set_pose(pose)


func title() -> String:
	return "Sen" if who == "" else String(home.life.npc(who).ad)


func current() -> Dictionary:
	return queue[0] if queue.size() > 0 else {}


func progress() -> float:
	if queue.is_empty() or _walking or total <= 0.0:
		return 0.0
	return clampf(1.0 - left / total, 0.0, 1.0)


func walking() -> bool:
	return _walking


# ---------------------------------------------------------------- sıra

func add(task: Dictionary) -> void:
	queue.append(task)
	idle = 0.0


## i. işi bırakır. 0: şu anki iş yarıda kesilir.
func cancel(i: int) -> void:
	if i < 0 or i >= queue.size():
		return
	if i == 0:
		_drop()
	else:
		queue.remove_at(i)


func clear() -> void:
	queue = queue.slice(0, 1)
	if queue.size() > 0:
		_drop()


func _drop() -> void:
	var t := current()
	if t.has("kes"):
		(t.kes as Callable).call()
	_end_task()


func _end_task() -> void:
	if queue.size() > 0:
		queue.remove_at(0)
	_release()
	_step = -1
	_walking = false
	left = 0.0
	total = 0.0
	idle = 0.0
	# kalkmadan beklesin: sonraki iş yürüyüş isterse kendisi kalkar
	if not pose in ["sit", "yat"]:
		set_pose("stand")


# ---------------------------------------------------------------- akış

## dt: hızlandırılmış saniye.
func tick(dt: float) -> void:
	_t += dt
	_animate(dt)
	if busy_with != null:
		if not is_instance_valid(busy_with) or busy_with.queue.is_empty():
			busy_with = null
			set_pose("stand")
		else:
			return
	if queue.is_empty():
		idle += dt * MIN_PER_SEC
		return
	if _step < 0:
		_next_step()
		return
	if _walking:
		_walk(dt)
		return
	var st := _cur_step()
	var dm := minf(dt * MIN_PER_SEC, left)
	left -= dm
	if who == "" and total > 0.0:
		var ver: Dictionary = st.get("ver", {})
		for n: String in ver:
			home.life.give(n, float(ver[n]) * dm / total)
		if st.has("xp"):
			home.life.learn(String(st.xp[0]), float(st.xp[1]) * dm / total)
	if st.has("tik"):
		(st.tik as Callable).call(dm)
	if left <= 0.0 or (st.has("dur") and (st.dur as Callable).call()):
		if st.has("bit"):
			(st.bit as Callable).call()
		if queue.is_empty() or _step < 0:  # bit, işi değiştirmiş olabilir
			return
		_next_step()


func _cur_step() -> Dictionary:
	return current().adimlar[_step]


func _next_step() -> void:
	_step += 1
	var t := current()
	var steps: Array = t.adimlar
	if _step >= steps.size():
		if t.has("bit"):
			(t.bit as Callable).call()
		_end_task()
		return
	var st: Dictionary = steps[_step]
	var goals: Array[Vector2i] = []
	match String(st.get("yer", "burada")):
		"burada":
			_arrive()
			return
		"on":
			goals = home.grid.front_cells(st.esya)
			if goals.is_empty():
				goals = home.grid.around(st.esya)
		"ust":
			if not _reserve(st):
				fail("Burası dolu.")
				return
			if String(st.yer) == "burada":
				_arrive()
				return
			goals = home.grid.around(st.esya)
		"nokta":
			goals.append(home.grid.free_near(st.nokta))
		"kisi":
			var o: HomeSim = st.kisi
			if not is_instance_valid(o):
				fail("")
				return
			o.hold_for(self)
			if bool(st.get("kalk", false)) and o.pose == "sit":
				o.stand_up()
			var c := home.grid.free_near(o.position)
			for d: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if not home.grid.blocked(c + d) and int(home.grid.room_of.get(c + d, 0)) == int(home.grid.room_of.get(c, 0)):
					goals.append(c + d)
	if st.has("esya") and not home.grid.items.has(st.esya):
		fail("")
		return
	# zaten aynı yerde oturuyorsa kalkma
	if String(st.yer) == "ust" and _seat == st.esya and _seat_i == int(st.get("yuva", 0)):
		_arrive()
		return
	path = home.grid.path(position, goals)
	if path.is_empty():
		fail("Oraya gidemiyorum, önü kapalı.")
		return
	stand_up()
	_walking = true
	if path.size() > 1:
		path.remove_at(0)


## Adımın oturma / yatma yerini ayırtır; doluysa eşyanın öbür yerine geçer. Koltuk büsbütün doluysa ayakta kalır.
func _reserve(st: Dictionary) -> bool:
	_release()
	var it: HomeGrid.Item = st.esya
	var i := int(st.get("yuva", 0))
	if it.users.has(i) and is_instance_valid(it.users[i]) and it.users[i] != self:
		i = home.free_place(it, self)
	if i < 0:
		if not it.id in SEATS or String(st.poz) != "sit":
			return false
		st.yer = "burada"
		st.poz = "stand"
		return true
	st["yuva"] = i
	it.users[i] = self
	if it != _seat or i != _seat_i:
		_hold = it
		_hold_i = i
	return true


func _release() -> void:
	if _hold and _hold.users.get(_hold_i) == self:
		_hold.users.erase(_hold_i)
	_hold = null
	_hold_i = -1


## İş yapılamadı: söyler ve bırakır.
func fail(text: String) -> void:
	if text != "" and who == "":
		StreetKit.say(self, text, 2.4, Color(1.0, 0.7, 0.6), 2.0)
	_drop()


func _walk(dt: float) -> void:
	set_pose("yuru")
	var step := SPEED * dt
	while step > 0.0 and path.size() > 0:
		var to := path[0] - position
		to.y = 0.0
		var d := to.length()
		if d > 0.01:
			_face(to, dt)
		if d <= step:
			position = path[0]
			path.remove_at(0)
			step -= d
		else:
			position += to / d * step
			step = 0.0
	if path.is_empty():
		_walking = false
		_arrive()


func _face(dir: Vector3, dt: float) -> void:
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-dt * 12.0))


func look_to(p: Vector3) -> void:
	var d := p - position
	if Vector2(d.x, d.z).length() > 0.02:
		rotation.y = atan2(-d.x, -d.z)


func _arrive() -> void:
	var st := _cur_step()
	var yer := String(st.get("yer", "burada"))
	if st.has("bas"):
		var r: Variant = (st.bas as Callable).call()
		if r is bool and not r:  # başlayamadı (para yok, yer dolu...)
			_drop()
			return
	if queue.is_empty() or _step < 0:
		return
	if yer == "ust":
		_sit(st.esya, int(st.yuva), String(st.poz))
	else:
		if yer == "on":
			look_to((st.esya as HomeGrid.Item).xf().origin)
		elif yer == "kisi":
			look_to((st.kisi as HomeSim).position)
			(st.kisi as HomeSim).look_to(position)
			_gap = position.distance_to((st.kisi as HomeSim).position)
			(st.kisi as HomeSim)._gap = _gap
		if not (yer == "burada" and pose in ["sit", "yat"]):
			set_pose(String(st.get("poz", "stand")))
	total = float(st.get("dk", 0.0))
	left = total


## Başkası benimle konuşmaya geliyor: yaptığım işi bırakıp beklerim.
func hold_for(other: HomeSim) -> void:
	if busy_with == other:
		return
	clear()
	if pose == "yat":
		stand_up()
	busy_with = other


# ---------------------------------------------------------------- oturma, yatma, duruş

## Eşyanın i. yerine oturur / yatar / çıkar.
func _sit(it: HomeGrid.Item, i: int, p: String) -> void:
	if _seat:
		_seat.users.erase(_seat_i)
	_hold = null
	_seat = it
	_seat_i = i
	it.users[i] = self
	var xf := it.xf()
	var local: Vector3 = it.data().yer[i]
	var w := xf * Vector3(local.x, 0.0, local.z)
	position = w
	rotation.y = xf.basis.get_euler().y + (0.0 if it.data().has("ters") else PI)  # model -Z'ye bakar
	set_pose(p, local.y)


func stand_up() -> void:
	if _seat:
		_seat.users.erase(_seat_i)
		_seat = null
		_seat_i = -1
		var c := home.grid.free_near(position)
		if path.size() > 0:
			c = home.grid.cell_at(path[0])
		position = HomeGrid.center(c)
	set_pose("stand")


func seat_item() -> HomeGrid.Item:
	return _seat


func set_pose(p: String, h := -1.0) -> void:
	pose = p
	if h < 0.0 and _seat:
		h = float(_seat.data().yer[_seat_i].y)
	h = maxf(h, 0.0)
	model.emote = ""
	var k := BODY if model.is_kenney() else 1.0
	var size := Basis.from_scale(Vector3.ONE * k)
	model.transform = Transform3D(size, Vector3.ZERO)
	if _blanket:
		_blanket.queue_free()
		_blanket = null
	match p:
		"sit":
			model.emote = "sit"
			model.position.y = h - (SIT_DROP * k if model.is_kenney() else (0.8 if model.is_rigged() else 0.42))
		"yat":  # sırtüstü, başı yastıkta (eşyanın arkası)
			model.transform = Transform3D(Basis(Vector3(1, 0, 0), PI * 0.5) * size, Vector3(0, h + 0.17 * k, 0.86 - 1.72 * k))
			if home and _seat and not _seat.id.begins_with("yatak"):  # koltukta yan yatar
				model.transform = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3(1, 0, 0), PI * 0.5) * size, Vector3(-0.86 * k + (0.38 if _seat_i == 1 else -0.38), h + 0.17 * k, 0.0))
			elif _seat:  # yorgan
				_blanket = HomeShell._box(self, Vector3(0, h + 0.17, -0.42), Vector3(0.8, 0.44, 1.1), HumanModel.mat(Color(0.16, 0.6, 0.62) if _seat.id == "yatak_cift" else Color(0.2, 0.42, 0.75)))
		"stand", "kos":
			model.position.y = h
			if _seat and _seat.id == "dus":  # buğulu cam
				_blanket = HomeShell._box(self, Vector3(0, h + 0.5, 0), Vector3(0.97, 1.0, 0.97), HomeShell.steam())
		"give", "yes", "no", "play", "pick", "hug", "kiss":
			model.emote = p
			model.position.y = h


const HUG := 0.36       # sarılanların arası (m)
const KISS := 0.33
const SIT_DROP := 0.3  # hazır karakterin "sit" animasyonunda kalça yüksekliği


func _animate(dt: float) -> void:
	var sp := 0.0
	match pose:
		"yat":
			_zzz -= dt
			if _zzz <= 0.0:
				_zzz = 9.0
				say("z z Z", 2.2, Color(0.75, 0.85, 1.0))
		"yuru":
			sp = 2.2
		"kos":
			sp = 5.5
		"hug", "kiss":  # ikisi de bir adım yaklaşır
			var near := maxf(_gap - (HUG if pose == "hug" else KISS), 0.0) * 0.5
			model.position.z = lerpf(model.position.z, -near, 1.0 - exp(-dt * 7.0))
		"dans":
			model.position.y = absf(sin(_t * 7.0)) * 0.1
			model.rotation.y = sin(_t * 2.6) * 0.9
			model.rotation.z = sin(_t * 7.0) * 0.08
			model.emote = "play" if fmod(_t, 4.0) < 2.0 else "yes"
	_phase += dt * sp * HumanModel.stride(sp)
	model.walk_pose(_phase, sp)
	model.emote_pose(_t)


func say(text: String, secs := 2.6, col := Color.WHITE) -> void:
	StreetKit.say(self, text, secs, col, 1.6 if pose == "sit" else (1.1 if pose == "yat" else 1.8))


func leave_seat() -> void:
	_release()
	if _seat:
		_seat.users.erase(_seat_i)
		_seat = null
		_seat_i = -1
