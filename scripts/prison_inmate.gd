class_name PrisonInmate
extends Pedestrian
## Mahkûm: gündüz bahçede ya da yemekhanede, gece koğuşta durur. Kaçmaz, dövüşmez.
## Adı olanlar: Dayı yolları anlatır, Fitil parayla kavga çıkarıp gardiyanları başına toplar.

const LOOKS := {
	"Dayı": {"ten": 1, "sac": 1, "sac_renk": 5, "sakal": 3, "yapi": 2},
	"Fitil": {"ten": 3, "sac": 3, "sac_renk": 3, "sakal": 1, "yapi": 0},
}

var title := ""
var day_at: Array = []          # [konum, bakış, poz, yükseltme]
var night_at: Array = []


func _customize_look(m: HumanModel) -> void:
	if title != "":
		PlayerLook.apply(PlayerLook.clean(PlayerLook.DEFAULT.merged(LOOKS[title], true).merged(OnFoot.UNIFORMS.mahkum, true)), m)
		m.pants_color = Color(0.86, 0.4, 0.08)
		return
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
	if title != "":
		var l := Label3D.new()
		l.text = title
		l.font_size = 64
		l.outline_size = 16
		l.pixel_size = 0.0055
		l.modulate = Color(1.0, 0.75, 0.4)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.position = Vector3(0, 2.15, 0)
		l.visibility_range_end = 40.0
		add_child(l)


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
