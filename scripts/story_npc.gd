class_name StoryNpc
extends Pedestrian
## Hikâye kişisi: yerinde bekler ve oyuncuya döner; devrilse de ölmez. Cevat yakalanırken thief_run ile kaçar.

var kim := ""
var _tag: Label3D


static func make(city_: City, who: String, pos: Vector3) -> StoryNpc:
	var n := StoryNpc.new()
	n.kim = who
	var r := RandomNumberGenerator.new()
	r.seed = hash(who)
	n.setup(city_, Vector2i.ZERO, 0, 1, r)
	n.look_seed = 0
	n.health = 100000.0
	n.position = pos
	n.walk_to = pos
	var l := Label3D.new()
	l.text = StoryData.PEOPLE[who].ad
	l.font_size = 64
	l.outline_size = 16
	l.modulate = StoryData.PEOPLE[who].renk
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.0055
	l.position = Vector3(0, 2.15, 0)
	l.visibility_range_begin = 3.2  # kameranın dibindeki kişinin adı ekranı kaplamasın
	l.visibility_range_end = 45.0
	n.add_child(l)
	n._tag = l
	return n


func _customize_look(m: HumanModel) -> void:
	StoryData.dress(kim, m)


## Yeni yerinde, verilen yöne bakarak durur.
func stand(pos: Vector3, face: Vector3) -> void:
	thief_run = false
	walk_to = pos
	hail_face = face
	if Vector2(global_position.x - pos.x, global_position.z - pos.z).length() > 3.0:
		global_position = pos
		velocity = Vector3.ZERO
		reset_physics_interpolation()
		_visual.rotation.y = atan2(-face.x, -face.z)


func show_name(on: bool) -> void:
	_tag.visible = on


## Yüz hizası (konuşma kamerası için).
func face_point() -> Vector3:
	return global_position + Vector3.UP * 1.62
