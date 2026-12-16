extends Node
## Ağ katmanı (autoload "Net"): adanmış sunucu ve istemci aynı dosyada. Tek taşıyıcı WebSocket'tir,
## böylece tarayıcı ve Windows oyuncuları aynı şehirde buluşur.
## Sunucu yalnızca aktarıcıdır: oyuncuların durum paketlerini denetleyip aynı şehirdekilere yayar, saati
## ve havayı herkes için aynı tutar, sohbeti iletir. Polis, görev, trafik ve para her oyuncunun kendindedir.
## Sunucu: godot --headless --path . -- --sunucu --port=7860

signal joined(info: Dictionary)        # {id, slot, city, code, hours, weather, members: [[id, ad, sıra]]}
signal failed(message: String)         # bağlanılamadı
signal lost(message: String)           # oyun sırasında koptu
signal member_joined(id: int, player_name: String, slot: int)
signal member_left(id: int)
signal states_received(batch: PackedByteArray)
signal chat_received(id: int, text: String)
signal synced(hours: float, weather: String)

const VERSION := 1
const DEFAULT_PORT := 7860
const CITY_SIZE := 8          # bir şehirdeki en çok oyuncu
const MAX_PEERS := 64
const MAX_NAME := 16
const MAX_CODE := 12
const MAX_CHAT := 120
const TICK_HZ := 15
const ENTRY := NetState.SIZE + 4
const HELLO_TIMEOUT := 10000  # msec
const CONNECT_TIMEOUT := 15.0
const SYNC_EVERY := 5.0
const SILENT_KICK := 300000   # msec: 5 dk hiç veri göndermeyen (kapanmış sekme) çıkarılır
const STATE_RATE := 30.0      # istemci başına en çok durum paketi / sn
const CHAT_RATE := 1.0        # sohbet: saniyede 1, birikmiş en çok 4

class Member:
	var id := 0
	var name := ""
	var slot := 0
	var city: CityRoom
	var state := PackedByteArray()
	var fresh := false
	var last := 0
	var state_tokens := STATE_RATE
	var chat_tokens := 4.0

class CityRoom:
	var code := ""
	var number := 1
	var members: Array[Member] = []

var is_server := false
var hello_version := VERSION   # test: eski sürüm gibi davranmak için
var my_id := 0

var _members := {}            # peer -> Member
var _cities: Array[CityRoom] = []
var _pending := {}            # peer -> bağlandığı an
var _kick := {}               # peer -> atılacağı an (ret mesajı ulaşsın diye bekletilir)
var _hours := 9.0
var _sky: Weather
var _sync_t := 0.0
var _cast_t := 0.0

var _hello_name := ""
var _hello_code := ""
var _connect_t := -1.0
var _in_city := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # duraklatma menüsü bağlantıyı koparmasın
	(multiplayer as SceneMultiplayer).server_relay = false  # istemciler birbirine doğrudan mesaj atamasın
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _fail("Sunucuya bağlanılamadı. Sunucu kapalı olabilir."))
	multiplayer.server_disconnected.connect(_on_server_gone)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


# ---------------------------------------------------------------- istemci

func connect_to(address: String, player_name: String, code: String) -> bool:
	leave()
	_hello_name = player_name
	_hello_code = code
	var ws := WebSocketMultiplayerPeer.new()
	ws.handshake_timeout = 10.0
	if ws.create_client(address) != OK:
		_fail("Sunucu adresi geçersiz.")
		return false
	multiplayer.multiplayer_peer = ws
	_connect_t = CONNECT_TIMEOUT
	return true


func leave() -> void:
	_connect_t = -1.0
	_in_city = false
	my_id = 0
	if is_server:
		return
	var p := multiplayer.multiplayer_peer
	if p != null and not p is OfflineMultiplayerPeer:
		p.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func in_city() -> bool:
	return _in_city


func busy() -> bool:
	return _connect_t >= 0.0


func send_state(b: PackedByteArray) -> void:
	if _in_city:
		_c_state.rpc_id(1, b)


func send_chat(text: String) -> void:
	if _in_city:
		_c_chat.rpc_id(1, text)


func _fail(message: String) -> void:
	var was := busy()
	leave()
	if was:
		failed.emit(message)


func _on_connected() -> void:
	_c_hello.rpc_id(1, hello_version, _hello_name, _hello_code)


func _on_server_gone() -> void:
	var was_in := _in_city
	_fail("Sunucu bağlantıyı kapattı.")
	leave()
	if was_in:
		lost.emit("Sunucuyla bağlantı koptu.")


func _process(delta: float) -> void:
	if _connect_t >= 0.0:
		_connect_t -= delta
		if _connect_t < 0.0:
			_connect_t = 0.0
			_fail("Sunucu yanıt vermedi. Biraz sonra yeniden dene.")


@rpc("authority", "call_remote", "reliable")
func _s_welcome(info: Dictionary) -> void:
	_connect_t = -1.0
	_in_city = true
	my_id = int(info.id)
	joined.emit(info)


@rpc("authority", "call_remote", "reliable")
func _s_rejected(message: String) -> void:
	_fail(message)


@rpc("authority", "call_remote", "reliable")
func _s_member(id: int, player_name: String, slot: int) -> void:
	member_joined.emit(id, player_name, slot)


@rpc("authority", "call_remote", "reliable")
func _s_left(id: int) -> void:
	member_left.emit(id)


@rpc("authority", "call_remote", "reliable")
func _s_chat(id: int, text: String) -> void:
	chat_received.emit(id, text)


@rpc("authority", "call_remote", "reliable")
func _s_sync(hours: float, weather: String) -> void:
	synced.emit(hours, weather)


@rpc("authority", "call_remote", "unreliable_ordered")
func _s_states(batch: PackedByteArray) -> void:
	if batch.size() % ENTRY == 0:
		states_received.emit(batch)


# ---------------------------------------------------------------- sunucu

func start_server(port: int) -> Error:
	var ws := WebSocketMultiplayerPeer.new()
	var err := ws.create_server(port)
	if err != OK:
		push_error("[sunucu] port %d acilamadi (hata %d)" % [port, err])
		return err
	multiplayer.multiplayer_peer = ws
	is_server = true
	_sky = Weather.new()  # yalnızca durum seçimi için; sahneye eklenmez
	_sky._rng.randomize()
	_sky.next_in = 6.0
	print("[sunucu] ws port %d dinleniyor, surum %d" % [port, VERSION])
	return OK


func _exit_tree() -> void:
	if _sky:
		_sky.free()


func _physics_process(delta: float) -> void:
	if not is_server:
		return
	var now := Time.get_ticks_msec()
	for id: int in _pending.keys():
		if now - int(_pending[id]) > HELLO_TIMEOUT:
			_drop(id)
	for id: int in _kick.keys():
		if now > int(_kick[id]):
			_kick.erase(id)
			_drop(id)
	for id: int in _members.keys():
		var m: Member = _members[id]
		m.state_tokens = minf(m.state_tokens + STATE_RATE * delta, STATE_RATE)
		m.chat_tokens = minf(m.chat_tokens + CHAT_RATE * delta, 4.0)
		if now - m.last > SILENT_KICK:
			_drop(id)
	var dh := delta * 24.0 / (DayNightCycle.DAY_MINUTES * 60.0)
	_hours = fposmod(_hours + dh, 24.0)
	_sky.next_in -= dh
	var changed := false
	if _sky.next_in <= 0.0:
		_sky.set_state(_sky.pick_next(_sky.state, _hours))
		changed = true
	_sync_t -= delta
	if _sync_t <= 0.0 or changed:
		_sync_t = SYNC_EVERY
		for id: int in _members.keys():
			_s_sync.rpc_id(id, _hours, _sky.state)
	_cast_t -= delta
	if _cast_t <= 0.001:
		_cast_t = maxf(_cast_t + 1.0 / TICK_HZ, 0.0)
		for c in _cities:
			_broadcast(c)


func _broadcast(c: CityRoom) -> void:
	for to in c.members:
		var batch := PackedByteArray()
		for m in c.members:
			if m != to and m.fresh:
				var head := PackedByteArray()
				head.resize(4)
				head.encode_u32(0, m.id)
				batch.append_array(head)
				batch.append_array(m.state)
		if not batch.is_empty():
			_s_states.rpc_id(to.id, batch)
	for m in c.members:
		m.fresh = false


func _drop(id: int) -> void:
	_pending.erase(id)
	if multiplayer.get_peers().has(id):
		multiplayer.multiplayer_peer.disconnect_peer(id)
	_remove_member(id)


func _on_peer_connected(id: int) -> void:
	if not is_server:
		return
	if multiplayer.get_peers().size() > MAX_PEERS:
		_reject(id, "Sunucu dolu. Biraz sonra yeniden dene.")
	else:
		_pending[id] = Time.get_ticks_msec()


func _on_peer_disconnected(id: int) -> void:
	if is_server:
		_pending.erase(id)
		_kick.erase(id)
		_remove_member(id)


func _remove_member(id: int) -> void:
	var m: Member = _members.get(id)
	if m == null:
		return
	_members.erase(id)
	var c := m.city
	c.members.erase(m)
	for o in c.members:
		_s_left.rpc_id(o.id, id)
	if c.members.is_empty():
		_cities.erase(c)
	print("[sunucu] ayrildi: sehir %d%s, kalan %d, toplam %d" % [c.number, " (ozel)" if c.code != "" else "", c.members.size(), _members.size()])


func _reject(id: int, message: String) -> void:
	_pending.erase(id)
	_s_rejected.rpc_id(id, message)
	_kick[id] = Time.get_ticks_msec() + 1500


## Denetim, yön değiştirme ve sıfır genişlikli karakterler atılır (adlar ve sohbet taklit edilemesin).
static func clean_text(text: String, limit: int) -> String:
	var out := ""
	for ch in text.left(limit * 4).strip_edges():
		var u := ch.unicode_at(0)
		if u < 32 or (u >= 0x7F and u < 0xA0) or (u >= 0x200B and u <= 0x200F) or (u >= 0x2028 and u <= 0x202E) or (u >= 0x2060 and u <= 0x206F) or u == 0xFEFF:
			continue
		out += ch
	return out.left(limit).strip_edges()


## Kodsuz oyuncular dolmamış ilk açık şehre, kodlular o kodun şehrine girer.
func _find_city(code: String) -> CityRoom:
	var used: Array[int] = []
	for c in _cities:
		if c.code != code:
			continue
		if c.members.size() < CITY_SIZE:
			return c
		if code != "":
			return null  # özel şehir dolu
		used.append(c.number)
	var n := CityRoom.new()
	n.code = code
	while used.has(n.number):
		n.number += 1
	_cities.append(n)
	return n


@rpc("any_peer", "call_remote", "reliable")
func _c_hello(version: int, player_name: String, code: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_server or not _pending.has(id):
		return
	if version != VERSION:
		_reject(id, "Oyun sürümün sunucuyla uyuşmuyor. Oyunu güncelle (tarayıcıda sayfayı yenile).")
		return
	var c := _find_city(clean_text(code, MAX_CODE).to_upper())
	if c == null:
		_reject(id, "Bu kodlu şehir dolu (%d oyuncu)." % CITY_SIZE)
		return
	_pending.erase(id)
	var m := Member.new()
	m.id = id
	m.city = c
	m.last = Time.get_ticks_msec()
	var base := clean_text(player_name, MAX_NAME)
	if base.length() < 2:
		base = "Oyuncu"
	m.name = base
	var taken: Array[String] = []
	var slots: Array[int] = []
	var list := []
	for o in c.members:
		taken.append(o.name)
		slots.append(o.slot)
		list.append([o.id, o.name, o.slot])
	var k := 2
	while taken.has(m.name):
		m.name = "%s %d" % [base.left(MAX_NAME - 2), k]
		k += 1
	while slots.has(m.slot):
		m.slot += 1
	for o in c.members:
		_s_member.rpc_id(o.id, id, m.name, m.slot)
	c.members.append(m)
	_members[id] = m
	_s_welcome.rpc_id(id, {"id": id, "name": m.name, "slot": m.slot, "city": c.number, "code": c.code, "hours": _hours, "weather": _sky.state, "members": list})
	print("[sunucu] katildi: sehir %d%s, oyuncu %d, toplam %d" % [c.number, " (ozel)" if c.code != "" else "", c.members.size(), _members.size()])


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _c_state(b: PackedByteArray) -> void:
	var m: Member = _members.get(multiplayer.get_remote_sender_id())
	if not is_server or m == null or m.state_tokens < 1.0 or not NetState.valid(b):
		return
	m.state_tokens -= 1.0
	m.last = Time.get_ticks_msec()
	m.state = b
	m.fresh = true


@rpc("any_peer", "call_remote", "reliable")
func _c_chat(text: String) -> void:
	var m: Member = _members.get(multiplayer.get_remote_sender_id())
	if not is_server or m == null or m.chat_tokens < 1.0:
		return
	var t := clean_text(text, MAX_CHAT)
	if t.is_empty():
		return
	m.chat_tokens -= 1.0
	for o in m.city.members:
		_s_chat.rpc_id(o.id, m.id, t)
