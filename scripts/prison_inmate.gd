class_name PrisonInmate
extends Pedestrian
## Mahkûm: gündüz bahçede ya da yemekhanede, gece koğuşta durur. Kaçmaz, dövüşmez.

var day_at: Array = []          # [konum, bakış, poz, yükseltme]
var night_at: Array = []


func _customize_look(m: HumanModel) -> void:
	m.shirt_color = Color(0.93, 0.45, 0.1)
	m.pants_color = Color(0.86, 0.4, 0.08)
	m.kenney_id = "erkek-tulum" if look_seed % 3 else "character-male-b"
	m.long_sleeves = true
	if m.hair_style == HumanModel.HAIR_CAP:
		m.hair_style = HumanModel.HAIR_SHORT
	m.cap_color = Color(0.3, 0.3, 0.32)


func _ready() -> void:
	set_meta("yumruk", true)     # ona vurmak dışarıda suç sayılmaz
	super._ready()


func settle(night: bool) -> void:
	var s: Array = night_at if night else day_at
	global_position = s[0]
	velocity = Vector3.ZERO
	post(s[1], s[2], s[3])
	reset_physics_interpolation()


func flee(_from: Vector3, _t: float) -> void:
	pass


func punched(_by: Node3D) -> void:
	pass


func beaten(_from: Vector3) -> void:
	pass


func _on_shot(_from: Vector3) -> void:
	pass
