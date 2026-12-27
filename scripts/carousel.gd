class_name Carousel
extends ParkRide
## Atlıkarınca: on üç at inip kalkarak döner, müziği bütün lunaparkta duyulur. Oyuncu dıştaki bir ata biner;
## istediği an E ile iner, yoksa üç tur sonra durur.

const SPEED := TAU / 15.0
const TURNS := 3.0
const COLS := [Color(0.85, 0.15, 0.2), Color(0.1, 0.45, 0.75), Color(0.95, 0.7, 0.15), Color(0.2, 0.6, 0.35), Color(0.6, 0.3, 0.7)]

var deck: Node3D
var horses: Array[Node3D] = []
var me: HumanModel
var turned := 0.0
var _a := 0.0
var _w := SPEED
var _music: AudioStreamPlayer3D


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(LunaparkSite.spawn("atli_taban"))
	deck = LunaparkSite.spawn("atli_doner")
	add_child(deck)
	for k in 13:
		var outer := k < 8
		var a := TAU * k / 8.0 if outer else TAU * (k - 8 + 0.5) / 5.0
		var h := LunaparkSite.spawn("at", COLS[k % COLS.size()])
		var r := 5.05 if outer else 3.2
		h.position = Vector3(sin(a) * r, 0.0, cos(a) * r)
		h.rotation.y = a + PI * 0.5       # teğet: dönüş yönüne koşar
		deck.add_child(h)
		horses.append(h)
	_music = AudioStreamPlayer3D.new()
	_music.bus = "SFX"
	_music.unit_size = 9.0
	_music.max_distance = 95.0
	_music.position.y = 4.0
	add_child(_music)


func people() -> void:
	for k in [2, 5, 9]:
		_ride(horses[k], null, 800 + k)
		await get_tree().process_frame


func _ride(h: Node3D, from: HumanModel, seed_: int) -> HumanModel:
	return sit(h, Vector3(0, 0.66, -0.1), from, seed_)


func _run(delta: float, k := 1.0) -> void:
	_w = move_toward(_w, SPEED * k, delta * 0.25)
	_a = fposmod(_a + _w * delta, TAU)
	deck.rotation.y = _a
	for i in horses.size():
		horses[i].position.y = 0.5 + 0.2 * sin(_a * 5.0 + i * 1.9)
	var cam := get_viewport().get_camera_3d()
	var on := cam != null and cam.global_position.distance_to(global_position) < 100.0
	if on and not _music.playing and Sfx.inst and Sfx.inst.lib.has("lunapark"):
		_music.stream = Sfx.inst.lib["lunapark"][0]
		_music.play()
	elif not on and _music.playing:
		_music.stop()
	# treni sürerken ve pistte geride kalsın
	_music.volume_db = -7.0


func idle(delta: float) -> void:
	_run(delta)


func board(p: Lunapark) -> void:
	super(p)
	turned = 0.0
	_w = 0.0
	me = _ride(horses[0], p.look(), 0)


func leave() -> void:
	if is_instance_valid(me):
		me.queue_free()
	me = null
	super()


func tick(delta: float) -> void:
	_run(delta, 1.0 if turned < TAU * (TURNS - 0.35) else 0.25)
	turned += _w * delta
	me.cheer = move_toward(me.cheer, 1.0 if park.hands_up() else 0.0, delta * 4.0)
	done = turned >= TAU * TURNS or park.off()


func view() -> Transform3D:
	var h := horses[0].global_transform
	var out := Vector3(h.origin.x - global_position.x, 0, h.origin.z - global_position.z).normalized()
	var at_ := Vector3(h.origin.x, global_position.y + 1.9, h.origin.z)
	var from := at_ + out * 3.6 + h.basis.z * 1.6 + Vector3(0, 0.5, 0)
	if wide:
		from = global_position + Vector3(0, 7.0, 0) + out * 15.0
	return turn_head(Transform3D(Basis.IDENTITY, from).looking_at(at_, Vector3.UP), get_process_delta_time())


func result() -> Dictionary:
	return {}
