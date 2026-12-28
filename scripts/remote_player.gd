class_name RemotePlayer
extends Node
## Şehirdeki başka bir oyuncu. Gelen durum paketlerini DELAY kadar geriden, iki paket arasını eğriyle
## doldurarak oynatır; aracı çarpışılabilen (kinematik) bir Vehicle, yayası RemoteWalker'dır.

const DELAY := 190.0          # msec: sunucu turu ve ağ dalgalanması kadar geriden oynat
const EXTRAPOLATE := 250.0    # msec: paket gecikirse bu kadar daha aynı hızla götür
const STALE := 3000           # msec: bu kadar süre paket gelmezse hayalet olur
const JUMP := 14.0            # m: iki paket arasında bundan çok yer değiştirme ışınlanmadır
const CLEAR_DIST := 9.0       # m: üst üste doğmuş araçlar bu kadar ayrılınca çarpışma açılır
const COLORS := [Color(1.0, 0.45, 0.4), Color(0.4, 0.75, 1.0), Color(0.55, 0.95, 0.45), Color(1.0, 0.85, 0.35),
	Color(0.85, 0.55, 1.0), Color(0.35, 0.95, 0.9), Color(1.0, 0.6, 0.85), Color(0.95, 0.95, 0.95)]

var game: Game
var id := 0
var player_name := ""
var slot := 0
var car: Vehicle
var walker: RemoteWalker
var under: Vehicle            # üstünde gittiği trafik aracı (yalnız onun şehrinde var; burada görüntüsü kurulur)
var position_now := Vector3.ZERO
var seen := false             # en az bir paket geldi mi
var paused := false
var at_home := false          # evinin içinde: kapıda yalnızca adı durur

var _buf: Array[Dictionary] = []
var _offset := INF            # yerel saat - gönderen saati (en küçük gecikmeye göre)
var _last_rx := 0
var _clock := -INF           # oynatılan an (gönderen saati); kare süresiyle ilerler, hedefe yavaşça kayar
var _shots := -1
var _clear := false
var _local_prev := Vector3.INF
var _look: HumanModel
var _look_code := PlayerLook.UNKNOWN  # son gelen görünüm (PlayerLook.encode)
var _label: Label3D
var _horn: AudioStreamPlayer3D


static func color_of(s: int) -> Color:
	return COLORS[posmod(s, COLORS.size())]


## Oyuncunun üstünde duran ad: uzaklıktan bağımsız boyda, sırasının renginde.
static func make_label(text: String, s: int, height := 2.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 48
	l.pixel_size = 0.0009
	l.fixed_size = true
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = color_of(s)
	l.outline_size = 12
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.position.y = height
	return l


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_look = HumanModel.new()
	var r := RandomNumberGenerator.new()
	r.seed = hash(player_name)
	_look.randomize_look(r)
	_label = make_label(player_name, slot)

func _exit_tree() -> void:
	_clear_body()
	if is_instance_valid(_look):
		_look.free()
	if is_instance_valid(_label):
		_label.queue_free()


func body() -> Node3D:
	if is_instance_valid(car):
		return car
	return walker if is_instance_valid(walker) else null


func push(s: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	_last_rx = now
	var o := float(now - int(s.t))
	if _offset == INF or absf(o - _offset) > 1500.0:
		_offset = o          # ilk paket ya da uzun kesinti
		_buf.clear()
	elif o < _offset:
		_offset = o
	else:
		_offset += minf((o - _offset) * 0.02, 1.0)
	if not _buf.is_empty() and int(s.t) <= int(_buf[-1].t):
		return
	_buf.append(s)
	if _buf.size() > 40:
		_buf.pop_front()
	seen = true


func stale() -> bool:
	return Time.get_ticks_msec() - _last_rx > STALE


## Verilen andaki (gönderen saati, msec) durum: konum ve yön iki paket arasında yumuşatılır.
func _sample(t: float) -> Dictionary:
	while _buf.size() > 2 and float(_buf[1].t) <= t:
		_buf.pop_front()
	var a := _buf[0]
	if _buf.size() == 1 or t <= float(a.t):
		return _ahead(a, t)
	var b := _buf[1]
	if t >= float(b.t):
		return _ahead(b, t)
	var dt := (float(b.t) - float(a.t)) / 1000.0
	var u := (t - float(a.t)) / (float(b.t) - float(a.t))
	var pa: Vector3 = a.pos
	var pb: Vector3 = b.pos
	var va: Vector3 = a.vel
	var vb: Vector3 = b.vel
	if a.car != b.car or dt > 1.0 or pa.distance_to(pb) > JUMP + vb.length() * dt:
		return a  # ışınlanma, araca binme / inme: arada kaydırma
	var out := b.duplicate()
	# Hermite: uçlardaki hızlar korunur, dönüşlerde köşe olmaz
	var u2 := u * u
	var u3 := u2 * u
	out.pos = pa * (2.0 * u3 - 3.0 * u2 + 1.0) + va * dt * (u3 - 2.0 * u2 + u) + pb * (3.0 * u2 - 2.0 * u3) + vb * dt * (u3 - u2)
	out.rot = (a.rot as Quaternion).slerp(b.rot, u)
	out.vel = va.lerp(vb, u)
	out.steer = lerpf(a.steer, b.steer, u)
	return out


func _ahead(s: Dictionary, t: float) -> Dictionary:
	var out := s.duplicate()
	if int(s.flags) & NetState.PAUSED == 0:
		out.pos = (s.pos as Vector3) + (s.vel as Vector3) * clampf(t - float(s.t), 0.0, EXTRAPOLATE) / 1000.0
	return out


func _physics_process(delta: float) -> void:
	if _buf.is_empty():
		return
	var target := float(Time.get_ticks_msec()) - _offset - DELAY
	_clock += delta * 1000.0
	if absf(target - _clock) > 250.0:
		_clock = target
	else:
		_clock += (target - _clock) * (1.0 - exp(-delta * 3.0))
	var s := _sample(_clock)
	paused = int(s.flags) & NetState.PAUSED != 0 or stale()
	at_home = not s.car and int(s.flags) & NetState.HOME != 0 and not stale()
	var fresh := _ensure_body(s)
	var b := body()
	var pos: Vector3 = s.pos
	var jumped := fresh or b.global_position.distance_to(pos) > JUMP
	if jumped:
		_clear = false
	if is_instance_valid(car):
		car.global_transform = Transform3D(Basis(s.rot as Quaternion), pos)
		car.apply_net(s)
	else:
		walker.global_position = pos
		walker.apply_net(s, delta)
		walker._visual.visible = not at_home
		_update_under(s)
	if jumped:
		b.reset_physics_interpolation()
	position_now = pos
	_update_solid(pos)
	_update_extras(s, b)


## Durumdaki araç / yaya kurulu değilse kurar. true: yeni kuruldu.
func _ensure_body(s: Dictionary) -> bool:
	var police := int(s.flags) & NetState.POLICE != 0
	var wreck := int(s.flags) & NetState.WRECK != 0
	if s.car:
		if is_instance_valid(car) and car.type == s.type and car.is_police == police and (wreck or not car.is_destroyed):
			if not car.is_destroyed and not car.body_color.is_equal_approx(s.color):
				car.repair_and_paint(s.color)
			return false
		_clear_body()
		car = Vehicle.new()
		car.remote = true
		car.is_police = police
		car.configure(s.type)
		car.body_color = s.color
		car.position = s.pos
		game.add_child(car)
		car.set_driver(_look)
		return true
	var changed := int(s.look) != _look_code
	if changed:
		_look_code = int(s.look)
		var d := PlayerLook.decode(_look_code)
		changed = not d.is_empty()
		if changed:
			PlayerLook.apply(d, _look)
	if is_instance_valid(walker):
		if changed:
			walker.relook()
		return false
	_clear_body()
	walker = RemoteWalker.new()
	walker.look = _look
	walker.position = s.pos
	game.add_child(walker)
	return true


## Oyuncu bir trafik aracının üstündeyse altına aynı türden bir araç koyar. Araç bir oyuncununkiyse zaten görünür.
func _update_under(s: Dictionary) -> void:
	var on := int(s.flags) & (NetState.TOP | NetState.BACK)
	if on == 0 or float(s.steer) < 0.0 or String(s.type) == "moto":
		_clear_under()
		return
	if not is_instance_valid(under) or under.type != String(s.type):
		_clear_under()
		under = Vehicle.new()
		under.remote = true
		under.configure(s.type)
		under.body_color = Color.from_hsv(fposmod(hash(player_name) * 0.137, 1.0), 0.45, 0.6)
		under.position = s.pos
		game.add_child(under)
	var at := CarSurf.back_spot(under)
	if on & NetState.TOP:
		var z := (float(s.steer) - 0.5) * 16.0
		at = Vector3(0.0, CarSurf.top_at(under, 0.0, z), z)
	var rot := Basis(s.rot as Quaternion)
	var fresh := under.global_position.distance_to(s.pos) > JUMP or not under.visible
	under.global_transform = Transform3D(rot, (s.pos as Vector3) - rot * at)
	var car_state := s.duplicate()
	car_state["steer"] = 0.0
	car_state["flags"] = 0
	car_state["health"] = 100
	under.apply_net(car_state)
	if fresh:
		under.reset_physics_interpolation()


func _clear_under() -> void:
	if is_instance_valid(under):
		under.queue_free()
	under = null


func _clear_body() -> void:
	_horn = null
	_clear_under()
	if is_instance_valid(_label) and _label.get_parent() != null:
		_label.get_parent().remove_child(_label)  # etiket yeni gövdeye taşınır
	if is_instance_valid(car):
		car.queue_free()
	if is_instance_valid(walker):
		walker.queue_free()
	car = null
	walker = null


## Aynı yerde doğan araçlar birbirini fırlatmasın: ayrılana dek, duraklatınca ve bağlantı kesilince hayalet.
func _update_solid(pos: Vector3) -> void:
	var me := game.current_target()
	if is_instance_valid(me):
		var mp := me.global_position
		if _local_prev != Vector3.INF and _local_prev.distance_to(mp) > JUMP:
			_clear = false  # biz ışınlandık (yeniden doğma, kayıt yükleme)
		_local_prev = mp
		if not _clear and mp.distance_to(pos) > CLEAR_DIST:
			_clear = true
	if is_instance_valid(car):
		car.set_solid(_clear and not paused)


func _update_extras(s: Dictionary, b: Node3D) -> void:
	var in_car := is_instance_valid(car)
	if _label.get_parent() != b:
		if _label.get_parent() != null:
			_label.get_parent().remove_child(_label)
		b.add_child(_label)
	var col: Vector4 = car.spec.col if in_car else Vector4.ZERO
	_label.position = Vector3(0, col.w + col.y * 0.5 + 0.9 if in_car else 2.2, 0)
	var cam := get_viewport().get_camera_3d()
	_label.visible = cam != null and cam.global_position.distance_to(b.global_position) < 160.0
	_label.text = player_name + (" (evde)" if at_home else " (duraklattı)" if paused else "")
	# ateş: sayaç değiştiyse ses ve namlu alevi
	var sh := int(s.shots)
	if _shots >= 0 and sh != _shots and not in_car and int(s.weapon) < 0:  # silahsız: yumruk
		walker._visual.punch(sh % 3)
		Sfx.play("whoosh", walker.global_position + Vector3.UP * 1.4, -9.0, 1.0, 4.0)
	elif _shots >= 0 and sh != _shots and not in_car and int(s.weapon) >= 0:
		var mz := walker.muzzle_pos()
		Combat.muzzle_flash(game, mz)
		Sfx.play(["gun_pistol", "gun_smg", "gun_shotgun"][int(s.weapon)], mz, 2.0, randf_range(0.95, 1.05), 14.0)
	_shots = sh
	var honk := in_car and int(s.flags) & NetState.HORN != 0 and not paused
	if honk and _horn == null:
		_horn = AudioStreamPlayer3D.new()
		_horn.bus = "SFX"
		_horn.stream = game.sfx.horn_player.stream
		_horn.unit_size = 14.0
		car.add_child(_horn)
	if _horn:
		if honk and not _horn.playing:
			_horn.play()
		elif not honk and _horn.playing:
			_horn.stop()
