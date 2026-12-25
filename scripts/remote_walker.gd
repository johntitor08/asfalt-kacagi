class_name RemoteWalker
extends Humanoid
## Başka bir oyuncunun yaya hâli: yalnızca görüntü. Konumunu RemotePlayer yazar; fiziği, hasarı ve
## çarpışması yoktur (her oyuncunun canını kendi bilgisayarı hesaplar).

var look: HumanModel
var chute: Parachute
var _was_deep := false
var planks: Array[Node3D] = []   # Karçam'da hızla kayıyorsa ayağındaki kayaklar


func _ready() -> void:
	super._ready()
	remove_from_group("humans")
	collision_layer = 0
	collision_mask = 0


func _customize_look(m: HumanModel) -> void:
	if look:
		m.copy_look(look)


func relook() -> void:
	if chute == null:
		super.relook()


func apply_net(s: Dictionary, delta: float) -> void:
	var flags := int(s.flags)
	var vel: Vector3 = s.vel
	aiming = flags & NetState.AIM != 0 and int(s.weapon) >= 0
	var guard := flags & NetState.AIM != 0 and int(s.weapon) < 0
	_visual.fight_pose(guard, guard)
	var down := flags & NetState.DOWN != 0
	if down != is_down:
		is_down = down
		_set_pose(down)
	var hung := flags & NetState.CHUTE != 0
	if hung and chute == null:
		chute = Parachute.new()
		_visual.add_child(chute)
	elif not hung and chute != null:
		chute.drop()
		chute = null
	if int(s.weapon) != _gun_kind:
		set_weapon(int(s.weapon))
	_visual.rotation.y = lerp_angle(_visual.rotation.y, (s.rot as Quaternion).get_euler().y, 1.0 - exp(-delta * 14.0))
	var cling := "top" if flags & NetState.TOP else ("back" if flags & NetState.BACK else "")
	var deep := global_position.y < OnFoot.SWIM_Y - 0.4 and BoatRig.is_water(global_position)  # dalıyor
	var ski := _slides(vel, down or deep or hung or cling != "")
	_visual.cling_pose("ski" if ski else ("dive" if deep else cling), Vector2.ZERO, vel.length(), 0.0 if deep else 0.6)
	if deep:
		_visual.rotation.x = lerp_angle(_visual.rotation.x, -1.4 if vel.length() > 0.6 else -0.45, 1.0 - exp(-delta * 4.0))
		_visual.position = OnFoot.HEART - _visual.basis * OnFoot.HEART
	elif _was_deep:
		_visual.rotation.x = 0.0
		_visual.position = Vector3.ZERO
	_was_deep = deep
	animate(delta, 0.0 if down or hung or cling != "" or deep or ski else Vector2(vel.x, vel.z).length())


func _on_step(speed: float) -> void:
	Sfx.play("step", global_position, -16.0 + speed * 1.2, randf_range(0.9, 1.15), 3.0)


func take_hit(_amount: float, _from: Vector3) -> void:
	pass


## Kayak durumu ağdan gelmez: karlı yamaçta koşudan hızlı giden kayıyordur, durunca biter.
func _slides(vel: Vector3, busy: bool) -> bool:
	var on := not busy and SkiSite.snowy(global_position) and vel.length() > (1.5 if not planks.is_empty() else 9.0)
	if on and planks.is_empty():
		for s: float in [-1.0, 1.0]:
			var n := SkiSite.spawn("kayak")
			n.position.x = s * 0.115
			_visual.add_child(n)
			planks.append(n)
	elif not on and not planks.is_empty():
		for n in planks:
			if is_instance_valid(n):
				n.queue_free()
		planks.clear()
	return on
