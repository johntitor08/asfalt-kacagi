class_name RemoteWalker
extends Humanoid
## Başka bir oyuncunun yaya hâli: yalnızca görüntü. Konumunu RemotePlayer yazar; fiziği, hasarı ve
## çarpışması yoktur (her oyuncunun canını kendi bilgisayarı hesaplar).

var look: HumanModel
var chute: Parachute


func _ready() -> void:
	super._ready()
	remove_from_group("humans")
	collision_layer = 0
	collision_mask = 0


func _customize_look(m: HumanModel) -> void:
	if look:
		m.copy_look(look)


func apply_net(s: Dictionary, delta: float) -> void:
	var flags := int(s.flags)
	var vel: Vector3 = s.vel
	aiming = flags & NetState.AIM != 0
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
	animate(delta, 0.0 if down or hung else Vector2(vel.x, vel.z).length())


func _on_step(speed: float) -> void:
	Sfx.play("step", global_position, -16.0 + speed * 1.2, randf_range(0.9, 1.15), 3.0)


func take_hit(_amount: float, _from: Vector3) -> void:
	pass
