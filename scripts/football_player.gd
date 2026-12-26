class_name FootballPlayer
extends Humanoid
## Halı sahadaki yapay zekâlı oyuncu: gövde, forma, koşma. Nereye gideceğine FootballMatch karar verir.

var look := {}                  # PlayerLook sözlüğü
var kit: Array = [Color.RED, Color.WHITE, Color.WHITE]   # forma, şort, şerit
var number := 1
var want := Vector3.ZERO        # istenen hız
var face := Vector3.INF         # bakılacak nokta (INF: gidilen yön)
var glide := Vector3.ZERO       # kayma / uçuş hızı
var glide_t := 0.0


func _ready() -> void:
	super._ready()
	remove_from_group("humans")   # polis, yumruk, yaya sistemleri onlarla uğraşmasın
	collision_layer = 0
	add_number(_visual, number, kit[2])


func _customize_look(m: HumanModel) -> void:
	dress(m, look, kit)


## Futbol forması: tasarlanan yüz ve saç kalır, giysi takımın renklerini alır.
static func dress(m: HumanModel, l: Dictionary, k: Array) -> void:
	PlayerLook.apply(l.merged({"sapka": 0}, true), m)
	m.kenney_id = "kadin-forma" if int(l.cins) == 1 else "erkek-forma"
	m.shirt_color = k[0]
	m.pants_color = k[1]
	m.cap_color = k[2]
	m.shoe_color = Color(0.1, 0.1, 0.11)
	m.long_sleeves = false


## Sırt numarası.
static func add_number(m: HumanModel, n: int, col: Color) -> void:
	var j := m.joint(1)
	if j == null:
		return
	var l := Label3D.new()
	l.text = str(n)
	l.font = Ui.DAR
	l.font_size = 96
	l.pixel_size = 0.0026
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.visibility_range_end = 45.0
	l.position = Vector3(0, 0.19, 0.142)
	j.add_child(l)


func flat() -> Vector3:
	return Vector3(velocity.x, 0, velocity.z)


func start_glide(v: Vector3, t: float) -> void:
	glide = v
	glide_t = t


func _physics_process(delta: float) -> void:
	var hv := flat()
	if glide_t > 0.0:
		glide_t -= delta
		hv = glide
		glide = glide.move_toward(Vector3.ZERO, delta * 7.0)
	else:
		hv = hv.lerp(want, 1.0 - exp(-delta * 7.5))
	velocity.x = hv.x
	velocity.z = hv.z
	velocity.y = -0.5 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	if glide_t <= 0.0:
		if face != Vector3.INF:
			face_dir(face - global_position, delta, 10.0)
		elif hv.length() > 0.4:
			face_dir(hv, delta, 10.0)
	animate(delta, 0.0 if glide_t > 0.0 else hv.length())
