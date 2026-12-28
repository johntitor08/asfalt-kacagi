class_name HumanModel
extends Node3D
## İnsan görüntüsü (fiziksiz): kalça, gövde, boyun, yüzlü baş, saç, dizden bükülen bacaklar,
## dirsekten bükülen kollar, eller ve ayakkabılar. Ayak tabanı orijinde, yüz -Z yönüne bakar.
## Yayalar (Humanoid) bunu gövde olarak kullanır; araç sürücüleri ve yolcular doğrudan kullanır.
## Mesh ve materyaller renk/boyuta göre önbelleğe alınır, böylece yüzlerce parça az kaynakla çizilir.
## ModelSet.own_people() ise görüntü kendi Blender modelimizden (tools/blender/insanlar.py) kurulur: tek derili ağ,
## 15 kemik. Eklem düğümleri (leg_l, elbow_r...) kemiklerin ikizidir; hareketi _pose_rig hesaplar, düğümlere ve
## kemiklere birlikte yazar. Renkler kişiye göre yuvalara konur (shaders/insan.gdshader).
## Yalnızca hazır paket varsa (ModelSet.small_people) görüntü hazır karakter modelinden (kenney_id) kurulur ve pozlar yerine
## modelin kendi animasyonları (idle, walk, sprint, drive) oynatılır; silah doğrulturken sağ kol ileri uzanır.
## Elde silah varken (hold) silah (gun) sağ ele bağlıdır ve karakterin baktığı yöne hizalanır:
## taşırken kol doğal sallanır, namlu ileri-aşağı bakar (arkadan bakan kameradan görünsün diye
## yanda taşınır); nişanda sağ kol, iki elle tutulan silahta sol kol da ileri uzanır.

const HAIR_SHORT := 0
const HAIR_LONG := 1
const HAIR_BALD := 2
const HAIR_CAP := 3
const HAIR_BUN := 4

const SKINS := [Color(0.95, 0.78, 0.65), Color(0.85, 0.65, 0.5), Color(0.72, 0.52, 0.38), Color(0.55, 0.38, 0.26), Color(0.4, 0.27, 0.18)]
const HAIRS := [Color(0.08, 0.06, 0.05), Color(0.22, 0.14, 0.08), Color(0.42, 0.28, 0.14), Color(0.75, 0.6, 0.35), Color(0.55, 0.55, 0.55), Color(0.5, 0.2, 0.1)]
const SHIRTS := [Color(0.85, 0.2, 0.2), Color(0.2, 0.5, 0.85), Color(0.9, 0.8, 0.3), Color(0.3, 0.7, 0.4),
	Color(0.9, 0.9, 0.9), Color(0.6, 0.3, 0.7), Color(0.95, 0.55, 0.2), Color(0.2, 0.2, 0.22), Color(0.55, 0.35, 0.25)]
const PANTS := [Color(0.15, 0.15, 0.2), Color(0.25, 0.3, 0.45), Color(0.4, 0.35, 0.28), Color(0.12, 0.12, 0.12), Color(0.5, 0.48, 0.45)]
const SHOES := [Color(0.08, 0.08, 0.08), Color(0.35, 0.22, 0.12), Color(0.9, 0.9, 0.9), Color(0.6, 0.15, 0.12)]
## Hazır karakterin hareketleri; kodla çizilen modelde aynı adlar emote_pose ile canlandırılır.
const EMOTES := {"sit": "sit", "yes": "emote-yes", "no": "emote-no", "give": "interact-right", "play": "holding-both",
	"pick": "pick-up", "kick": "attack-kick-right", "spit": "emote-no", "pee": "idle", "kavga": "emote-no", "hug": "holding-both", "kiss": "holding-both"}
## Kendi modelimizin kemikleri (tools/blender/insanlar.py). Üst kemik kendinden önce gelir.
const BONES := ["kalca", "gogus", "bas", "bacak_sol", "baldir_sol", "ayak_sol", "bacak_sag", "baldir_sag", "ayak_sag",
	"kol_sol", "onkol_sol", "el_sol", "kol_sag", "onkol_sag", "el_sag"]
const EYES := [Color(0.16, 0.09, 0.05), Color(0.1, 0.06, 0.04), Color(0.24, 0.15, 0.07), Color(0.2, 0.28, 0.14), Color(0.16, 0.27, 0.4)]
const DETAIL_RANGE := 45.0  # yüz ve el gibi küçük parçalar bu uzaklıktan sonra çizilmez

var shirt_color := Color(0.2, 0.4, 0.8)
var pants_color := Color(0.15, 0.15, 0.2)
var skin_color := Color(0.85, 0.65, 0.5)
var hair_color := Color(0.1, 0.07, 0.05)
var shoe_color := Color(0.08, 0.08, 0.08)
var cap_color := Color(0.2, 0.3, 0.7)
var hair_style := HAIR_SHORT
var long_sleeves := false
var design := {}     # oyuncunun tasarladığı görünüm (PlayerLook): renkler aynen kullanılır, saç ve şapka parçadır
var build := 1.0     # omuz genişliği çarpanı
var height := 1.0    # boy çarpanı

var leg_l: Node3D
var leg_r: Node3D
var knee_l: Node3D
var knee_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var elbow_l: Node3D
var elbow_r: Node3D
var head: Node3D
var kenney_id := ""  # hazır karakter modeli (boşsa gömlek rengine göre seçilir)

var _kn: Node3D             # hazır model kökü
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _arm_bone := -1
var _arm_rest := Quaternion.IDENTITY
var _cur_anim := ""
var _anim_acc := 0.0
var _anim_gap := 0.0             # iki animasyon adımı arasındaki en kısa süre
static var _eye := Vector3.INF   # kameranın yeri (karede bir kez okunur)
static var _eye_frame := -1
var _want_speed := 0.0
var _want_aim := false
var aim_at := Vector3.INF     # nişan alınan dünya noktası: namlu, kollar ve gövde ona döner (INF: düz ileri)
var _was_aim := false
var _want_seat := 0.0
var hold := 0               # elde silah: 0 yok, 1 tek el (tabanca), 2 iki el (makineli, pompalı)
var gun: Node3D             # eldeki silah modeli (hand_r'ye bağlı; yönü burada ayarlanır)
var hand_r: Node3D          # sağ elin avuç noktası (elbow_r'ye bağlı)
var _arm_l_bone := -1
var _arm_l_rest := Quaternion.IDENTITY
var _left_set := false
var _seat_k := 0.0
var emote := ""              # dururken oynayan hareket (EMOTES): sokak hayatı insanları
var ride := false            # motosiklet sürücüsü: bacaklar iki yanda, kollar gidonda, gövde öne eğik
var _ride_lean := 0.0
var _rig: Node3D             # kendi modelimizin kökü
var _pv: Array[Node3D] = []  # eklem düğümleri (BONES sırasında)
var _bone: Array[int] = []   # aynı sırada kemik numaraları
var _want_phase := 0.0
var _steer := 0.0
var _sp := 0.0               # yumuşatılmış hız, nişan ve hareket oranları
var _aim_k := 0.0
var _aim_p := 0.0             # nişanın yukarı/aşağı açısı
var _em_k := 0.0
var _em := ""
var _posed := false
var _clock := 0.0
var _gun_q := Quaternion.IDENTITY
var _gun_q_set := false

static var _rig_shader: Shader
static var _mats := {}
static var _meshes := {}


## Rastgele bir görünüm seçer (renkler, saç, boy, kol boyu).
func randomize_look(rng: RandomNumberGenerator) -> void:
	shirt_color = SHIRTS[rng.randi() % SHIRTS.size()]
	pants_color = PANTS[rng.randi() % PANTS.size()]
	skin_color = SKINS[rng.randi() % SKINS.size()]
	hair_color = HAIRS[rng.randi() % HAIRS.size()]
	shoe_color = SHOES[rng.randi() % SHOES.size()]
	cap_color = SHIRTS[rng.randi() % SHIRTS.size()].darkened(0.2)
	hair_style = [HAIR_SHORT, HAIR_SHORT, HAIR_LONG, HAIR_LONG, HAIR_BALD, HAIR_CAP, HAIR_BUN][rng.randi() % 7]
	long_sleeves = rng.randf() < 0.45
	build = rng.randf_range(0.92, 1.1)
	height = rng.randf_range(0.93, 1.05)
	var pool := ModelSet.peds()
	kenney_id = pool[rng.randi() % pool.size()]


static func mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.85
		_mats[key] = m
	return _mats[key]


static func _mesh(kind: String, a: float, b: float, c := 0.0) -> Mesh:
	var key := "%s|%.3f|%.3f|%.3f" % [kind, a, b, c]
	if _meshes.has(key):
		return _meshes[key]
	var m: Mesh
	match kind:
		"box":
			var bm := BoxMesh.new()
			bm.size = Vector3(a, b, c)
			m = bm
		"cap":  # kapsül: a yarıçap, b boy
			var cm := CapsuleMesh.new()
			cm.radius = a
			cm.height = b
			cm.radial_segments = 10
			cm.rings = 3
			m = cm
		"sph":  # küre: a yarıçap, b boy, c > 0 yarım küre
			var sm := SphereMesh.new()
			sm.radius = a
			sm.height = b
			sm.radial_segments = 14
			sm.rings = 8
			sm.is_hemisphere = c > 0.0
			m = sm
		"cyl":
			var cy := CylinderMesh.new()
			cy.top_radius = a
			cy.bottom_radius = a
			cy.height = b
			cy.radial_segments = 10
			m = cy
	_meshes[key] = m
	return m


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, c: Color, detail := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat(c)
	mi.position = pos
	if detail:
		mi.visibility_range_end = DETAIL_RANGE
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var p := Node3D.new()
	p.position = pos
	parent.add_child(p)
	return p


## Görüntüyü kurar. Renk ve stil değişkenleri bundan önce ayarlanmalı.
func build_model() -> void:
	for ch in get_children():
		ch.queue_free()
	if ModelSet.own_people():
		_build_rig()
		return
	if ModelSet.kenney:
		_build_kenney()
		return
	var body := _pivot(self, Vector3.ZERO)
	body.scale = Vector3(build, height, build)
	var sleeve := shirt_color.darkened(0.08)
	# gövde
	_part(body, _mesh("box", 0.36, 0.2, 0.22), Vector3(0, 0.95, 0), pants_color)
	_part(body, _mesh("box", 0.08, 0.04, 0.23), Vector3(0, 1.04, 0), pants_color.darkened(0.4), true)  # kemer tokası hizası
	_part(body, _mesh("box", 0.37, 0.28, 0.22), Vector3(0, 1.16, 0), shirt_color)
	_part(body, _mesh("box", 0.46, 0.3, 0.26), Vector3(0, 1.38, 0), shirt_color)
	for sx in [-1.0, 1.0]:
		_part(body, _mesh("sph", 0.09, 0.18), Vector3(sx * 0.225, 1.46, 0), shirt_color)
	_part(body, _mesh("box", 0.2, 0.05, 0.02), Vector3(0, 1.5, -0.13), shirt_color.darkened(0.25), true)  # yaka
	_part(body, _mesh("cyl", 0.055, 0.12), Vector3(0, 1.57, 0), skin_color)
	# baş
	head = _pivot(body, Vector3(0, 1.6, 0))
	_part(head, _mesh("sph", 0.125, 0.28), Vector3(0, 0.12, 0), skin_color)
	_part(head, _mesh("box", 0.035, 0.03, 0.01), Vector3(-0.045, 0.14, -0.118), Color(0.06, 0.05, 0.05), true)
	_part(head, _mesh("box", 0.035, 0.03, 0.01), Vector3(0.045, 0.14, -0.118), Color(0.06, 0.05, 0.05), true)
	_part(head, _mesh("box", 0.05, 0.014, 0.01), Vector3(-0.045, 0.172, -0.116), hair_color, true)
	_part(head, _mesh("box", 0.05, 0.014, 0.01), Vector3(0.045, 0.172, -0.116), hair_color, true)
	_part(head, _mesh("box", 0.03, 0.055, 0.045), Vector3(0, 0.105, -0.13), skin_color.darkened(0.06), true)
	_part(head, _mesh("box", 0.06, 0.014, 0.01), Vector3(0, 0.05, -0.112), skin_color.darkened(0.3), true)
	for sx in [-1.0, 1.0]:
		_part(head, _mesh("box", 0.025, 0.06, 0.04), Vector3(sx * 0.125, 0.12, 0.0), skin_color.darkened(0.05), true)
	match hair_style:
		HAIR_SHORT:
			_part(head, _mesh("sph", 0.133, 0.15, 1.0), Vector3(0, 0.15, 0.012), hair_color)
			_part(head, _mesh("box", 0.23, 0.1, 0.06), Vector3(0, 0.12, 0.1), hair_color)
		HAIR_LONG:
			_part(head, _mesh("sph", 0.136, 0.16, 1.0), Vector3(0, 0.145, 0.01), hair_color)
			_part(head, _mesh("box", 0.27, 0.34, 0.08), Vector3(0, 0.0, 0.095), hair_color)
		HAIR_BALD:
			_part(head, _mesh("sph", 0.128, 0.1, 1.0), Vector3(0, 0.18, 0.03), hair_color.lerp(skin_color, 0.5))
		HAIR_CAP:
			_part(head, _mesh("sph", 0.137, 0.15, 1.0), Vector3(0, 0.16, 0.005), cap_color)
			_part(head, _mesh("box", 0.2, 0.025, 0.13), Vector3(0, 0.17, -0.15), cap_color.darkened(0.15))
		HAIR_BUN:
			_part(head, _mesh("sph", 0.134, 0.15, 1.0), Vector3(0, 0.15, 0.012), hair_color)
			_part(head, _mesh("sph", 0.07, 0.12), Vector3(0, 0.24, 0.09), hair_color)
	# bacaklar: kalça → diz → ayak
	var legs: Array[Node3D] = []
	var knees: Array[Node3D] = []
	for sx in [-1.0, 1.0]:
		var hip := _pivot(body, Vector3(sx * 0.1, 0.92, 0))
		_part(hip, _mesh("cap", 0.085, 0.5), Vector3(0, -0.22, 0), pants_color)
		var knee := _pivot(hip, Vector3(0, -0.44, 0))
		_part(knee, _mesh("cap", 0.07, 0.46), Vector3(0, -0.2, 0), pants_color)
		_part(knee, _mesh("box", 0.12, 0.09, 0.26), Vector3(0, -0.42, -0.045), shoe_color)
		legs.append(hip)
		knees.append(knee)
	leg_l = legs[0]
	leg_r = legs[1]
	knee_l = knees[0]
	knee_r = knees[1]
	# kollar: omuz → dirsek → el
	var arms: Array[Node3D] = []
	var elbows: Array[Node3D] = []
	for sx in [-1.0, 1.0]:
		var sh := _pivot(body, Vector3(sx * 0.255, 1.45, 0))
		_part(sh, _mesh("cap", 0.062, 0.34), Vector3(0, -0.14, 0), sleeve)
		var el := _pivot(sh, Vector3(0, -0.29, 0))
		_part(el, _mesh("cap", 0.052, 0.3), Vector3(0, -0.12, 0), sleeve if long_sleeves else skin_color)
		_part(el, _mesh("sph", 0.052, 0.13), Vector3(0, -0.28, -0.01), skin_color, true)
		arms.append(sh)
		elbows.append(el)
	arm_l = arms[0]
	arm_r = arms[1]
	elbow_l = elbows[0]
	elbow_r = elbows[1]
	hand_r = _pivot(elbow_r, Vector3(0, -0.28, -0.01))


## Kendi Blender modelimizi kurar. Eklem düğümleri kemiklerin dinlenme yerlerinden oluşur (her modelin omuz ve kalça
## genişliği kendinedir); eldeki silah, kask gibi eşyalar bu düğümlere bağlanır.
func _build_rig() -> void:
	if kenney_id == "":
		var pool := ModelSet.peds()
		kenney_id = pool[absi(hash(shirt_color.to_html())) % pool.size()]
	_rig = Node3D.new()
	_rig.name = "Iskelet"
	var w := lerpf(1.0, build, 0.7)
	_rig.scale = Vector3(w, height, w)
	add_child(_rig)
	var src: Node3D = ModelSet.scene(ModelSet.char_path(kenney_id)).instantiate()
	_rig.add_child(src)
	_skel = src.find_child("Skeleton3D", true, false)
	var m := _rig_material()
	for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = m
	if not design.is_empty():
		for part in PlayerLook.parts(design):
			_wear(part, m)
	_pv.clear()
	_bone.clear()
	var by_bone := {}
	for n: String in BONES:
		var b := _skel.find_bone(n)
		var p := Node3D.new()
		p.name = n
		p.position = _skel.get_bone_rest(b).origin
		var up := _skel.get_bone_parent(b)
		(by_bone[up] as Node3D if by_bone.has(up) else _rig).add_child(p)
		by_bone[b] = p
		_pv.append(p)
		_bone.append(b)
	head = _pv[2]
	leg_l = _pv[3]
	knee_l = _pv[4]
	leg_r = _pv[6]
	knee_r = _pv[7]
	arm_l = _pv[9]
	elbow_l = _pv[10]
	arm_r = _pv[12]
	elbow_r = _pv[13]
	hand_r = _pivot(elbow_r, _pv[14].position + Vector3(-0.012, 0.02, -0.012))
	_clock = randf() * 20.0
	_posed = false
	set_process(true)
	_pose_rig(0.0)


## Saç, şapka, gözlük gibi ayrı dosyadaki parçayı iskelete bağlar (kemik adları aynıdır).
func _wear(part: String, m: ShaderMaterial) -> void:
	var src: Node3D = ModelSet.scene(ModelSet.part_path(part)).instantiate()
	for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		mi.owner = null
		mi.get_parent().remove_child(mi)
		mi.material_override = m
		_skel.add_child(mi)
		mi.skeleton = NodePath("..")
		mi.set_meta("parca", part)
	src.free()


## Kişinin renkleri (SLOT sırası: insanlar.py). Takım elbise, palto gibi giysiler parlak gömlek rengini almaz.
func _rig_material() -> ShaderMaterial:
	var h := absi(hash(shirt_color.to_html() + hair_color.to_html() + kenney_id))
	var top := shirt_color
	var low := pants_color
	var hr := hair_color
	var hat := cap_color
	var inner := Color(0.9, 0.9, 0.88)
	var accent := Color(0.55, 0.1, 0.12)
	var metal := Color(0.86, 0.72, 0.36)
	var female := ModelSet.is_female(kenney_id)
	var beard: float = {"character-male-e": 1.0, "character-male-b": 0.3, "character-worker": 0.3, "erkek-tulum": 0.3}.get(kenney_id, 0.0)
	var hide := 0
	var own := not design.is_empty()
	if own:
		beard = [0.0, 0.32, 0.0, 1.0][design.sakal]
		hide = 0b10110  # dosyadaki saç, şapka ve bıyık
		female = int(design.cins) == 1
		metal = Color(0.7, 0.71, 0.73)
		if kenney_id == "character-worker" or kenney_id == "kadin-isci":
			inner = top
		elif kenney_id == "character-female-c":
			accent = top.darkened(0.55)
		elif kenney_id.ends_with("-f"):
			low = top.darkened(0.12) if int(design.alt) == 0 else low  # takımın altı da aynı kumaş
	if kenney_id.ends_with("-forma"):  # konç formayla aynı, şerit ve yaka ikinci renk
		inner = top
		accent = hat
	match kenney_id if not own else "":
		"character-male-f", "character-female-f", "character-female-g", "erkek-palto":
			if top.s * top.v > 0.3 or top.v > 0.6:
				top = top.lerp([Color(0.13, 0.15, 0.22), Color(0.24, 0.23, 0.23), Color(0.3, 0.24, 0.18), Color(0.16, 0.2, 0.19)][h % 4], 0.8)
			if kenney_id.ends_with("-f"):
				low = top.darkened(0.12)
				accent = [Color(0.5, 0.08, 0.1), Color(0.1, 0.18, 0.4), Color(0.12, 0.3, 0.2), Color(0.45, 0.33, 0.12)][(h / 4) % 4]
		"character-male-g", "character-male-h", "character-female-d":
			top = top.lerp(Color(0.32, 0.27, 0.22), 0.45)
			inner = [Color(0.86, 0.86, 0.82), Color(0.62, 0.7, 0.8), Color(0.8, 0.74, 0.62)][h % 3]
			hat = Color(0.26, 0.24, 0.22).lerp(cap_color, 0.2)
			if not female and hr.v < 0.45:
				hr = Color(0.5, 0.49, 0.47)
		"character-worker", "kadin-isci":
			inner = top
			hat = Color(0.95, 0.72, 0.1)
		"character-male-c":
			hat = shirt_color.darkened(0.25)
			accent = Color(0.75, 0.12, 0.12)
		"character-male-d", "kadin-ceket":
			metal = Color(0.7, 0.71, 0.73)
		"character-female-b", "erkek-tulum":
			if low.is_equal_approx(top):
				top = top.lightened(0.55)
			metal = Color(0.7, 0.71, 0.73)
		"character-female-c":
			accent = top.darkened(0.55)
	var lip := skin_color.lerp(Color(0.62, 0.16, 0.17), 0.45 if female else 0.18).darkened(0.08)
	var c: Array[Color] = [skin_color, top, low, hr, shoe_color, hat, inner, accent, Color(0.93, 0.92, 0.89), PlayerLook.EYES[design.goz] if own else EYES[(h / 16) % EYES.size()], lip,
		Color(0.055, 0.055, 0.065), metal, Color(0.86, 0.86, 0.83), Color(0.95, 0.4, 0.06), Color(0.86, 0.9, 0.78)]
	if _rig_shader == null:
		_rig_shader = load("res://shaders/insan.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _rig_shader
	m.set_shader_parameter("pal", PackedColorArray(c))
	m.set_shader_parameter("sakal", beard)
	m.set_shader_parameter("gizle", hide)
	return m


var hail := false        # sağ kolunu kaldırıp el sallar
var _want_fight := false
var _want_guard := false
var _fight_k := 0.0
var _guard_k := 0.0
var _pu := 0             # vuruş: 0 sol, 1 sağ, 2 tekme
var _pu_t := -1.0
var _pu_wait := 0.0      # yapay zekâ vurmadan önce bu kadar gerilir
var _fl_t := 0.0
var _fl_side := 1.0


## Dövüş duruşu (Brawl, Fighter). Kendi modelimiz dışında etkisizdir.
func fight_pose(on: bool, guard: bool) -> void:
	_want_fight = on
	_want_guard = guard


func punch(kind: int, wait := 0.0) -> void:
	_pu = kind
	_pu_wait = wait
	_pu_t = 0.0


func flinch() -> void:
	_fl_t = 0.26
	_fl_side = -_fl_side


var _em_was := ""
var _em_at := 0.0        # hareketin başladığı an
var _want_cl := ""      # tutunma: "" / top / back (araç), dive, ski, board, rope (ip)
var _cl := ""
var _cl_k := 0.0
var _cl_acc := Vector2.ZERO
var _cl_speed := 0.0
var _cl_low := 0.0
var _kick := 0.0
const ROPE_STEP := 0.9   # ipte iki el değişiminde çıkılan yol (m)
var ski_low := 0.0       # kayak: yaylanma (inişte, zıplamadan önce)
var ski_grab := 0.0      # havada kayağı ya da tahtayı tutma
var ski_push := 0.0      # batonla itme
var _ski_g := 0.0
var _ski_p := 0.0


## Giden aracın üstündeki duruş (CarSurf). Kendi modelimiz dışındakilerde dik durur.
func cling_pose(kind: String, acc: Vector2, speed: float, low := 0.6) -> void:
	_cl_low = low
	_want_cl = kind
	_cl_acc = acc.limit_length(12.0)
	_cl_speed = speed


var cheer := 0.0         # oturan (lunapark): 1 = elleri havada
var _act := ""           # futbol hareketi (ACTS); süresi dolunca söner
var _act_t := 0.0
var _act_k := 0.0
var _act_on := false
const ACTS := {"sut": 0.45, "pas": 0.34, "kay": 0.75, "uc_sol": 0.95, "uc_sag": 0.95, "kafa": 0.4, "hazir": INF, "tut": INF, "sevin": INF, "uzul": INF}


## Futbol hareketi: şut, pas, kayma, kaleci uçuşu... Gövdeyi de eğer (_rig). "" bırakır.
func act(kind: String) -> void:
	if kind == "":
		_act_on = false
		return
	if kind == _act and _act_on and float(ACTS[kind]) == INF:
		return
	_act = kind
	_act_t = 0.0
	_act_on = true


func acting() -> String:
	return _act if _act_on else ""


## İple duvara tırmanış: climbed ayağın yerden yüksekliği, top ipin tepesi (ikisi de m), ahead ipin göğse uzaklığı.
func rope_pose(climbed: float, top: float, ahead: float) -> void:
	_cl_low = ahead
	_want_cl = "rope"
	_cl_acc = Vector2(0.0, top)
	_cl_speed = climbed


## İki parçalı uzvu (kol ya da bacak) hedefe uzatır: root eklemin yeri, a ve b parça boyları, pole kırılan eklemin
## baktığı yön, bend kırılma yönü (dirsek 1, diz -1). Üst parçanın dönüşü ve kırılma açısı döner.
static func _reach(root: Vector3, target: Vector3, a: float, b: float, pole: Vector3, bend: float) -> Array:
	var to := target - root
	var d := clampf(to.length(), absf(a - b) + 0.02, a + b - 0.004)
	var y := to.normalized()
	var ang := PI - acos(clampf((a * a + b * b - d * d) / (2.0 * a * b), -1.0, 1.0))
	var ly := Vector3(0.0, -a - b * cos(ang), -b * sin(ang) * bend).normalized()
	var local := Basis(Vector3.RIGHT, ly, Vector3.RIGHT.cross(ly))
	var z := (pole - y * pole.dot(y)).normalized() * -bend
	return [(Basis(y.cross(z), y, z) * local.transposed()).get_rotation_quaternion(), ang * bend]


## İp tırmanışında kol ve bacakların dönüşleri (eklem numarası -> dönüş). Tutan el ve basan ayak ipte ve duvarda
## yerinde kalır, gövde yükselir; öteki el ile ayak o sırada yukarı uzanır. Tepede eller duvarın kenarına basar.
func _rope_limbs(hips: Vector3, chest: Vector3) -> Dictionary:
	var out := {}
	var s := _rig.scale
	var pelvis := Transform3D(Basis.from_euler(hips), _skel.get_bone_rest(_bone[0]).origin)
	var ribs := pelvis * Transform3D(Basis.from_euler(chest), _pv[1].position)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var p := fposmod(_cl_speed / ROPE_STEP + i * 0.5, 1.0)
		var h := Vector2(1.73 - p * ROPE_STEP, 0.0)          # el: yükseklik, ipten açılma
		var f := Vector2(0.16 + (0.5 - p) * ROPE_STEP, 0.0)  # çapraz ayak
		if p > 0.5:
			var u := (p - 0.5) * 2.0
			h = Vector2(1.73 - 0.5 * ROPE_STEP * (1.0 - smoothstep(0.0, 1.0, u)), sin(u * PI) * 0.09)
			f = Vector2(0.16 + 0.5 * ROPE_STEP * smoothstep(0.0, 1.0, u), sin(u * PI) * 0.1)
		var arm := 9 + i * 3
		var leg := 6 - i * 3
		var hand := Vector3(side * (0.03 + h.y), minf(h.x, _cl_acc.y - _cl_speed), -_cl_low + h.y * 0.6) / s
		var foot := Vector3(-side * 0.13, f.x, -_cl_low + 0.1 + f.y) / s
		var r := _reach(_pv[arm].position, ribs.affine_inverse() * hand, _pv[arm + 1].position.length(), _pv[arm + 2].position.length(), Vector3(side * 0.7, -1.0, 0.3), 1.0)
		out[arm] = r[0]
		out[arm + 1] = Quaternion(Vector3.RIGHT, r[1])
		r = _reach(_pv[leg].position, pelvis.affine_inverse() * foot, _pv[leg + 1].position.length(), _pv[leg + 2].position.length(), Vector3(-side * 0.9, 0.5, -0.7), -1.0)
		out[leg] = r[0]
		out[leg + 1] = Quaternion(Vector3.RIGHT, r[1])
		# taban duvara bakar: parmak ucu yukarı
		var shin := pelvis.basis.get_rotation_quaternion() * (out[leg] as Quaternion) * (out[leg + 1] as Quaternion)
		out[leg + 2] = shin.inverse() * Quaternion(Vector3.RIGHT, 1.15)
	return out


## Yürüyen insanın bir metrede ilerleyen adım evresi (radyan): adım boyu hızla uzar, ayak yerde kaymaz.
static func stride(speed: float) -> float:
	return lerpf(4.1, 1.95, smoothstep(1.2, 6.5, speed))


## Bir bacağın evreye göre açıları: x kalça, y diz, z ayak bileği. p = PI/2 topuk basarken, 3PI/2 parmak ucu kalkarken.
static func _leg(p: float, amp: float, run: float) -> Vector3:
	var hip := (sin(p) * lerpf(0.42, 0.66, run) + lerpf(0.06, 0.2, run)) * amp
	var swing := pow(maxf(0.0, cos(p + 0.55)), 1.4)
	var load_k := pow(maxf(0.0, cos(p - PI + 0.6)), 3.0)
	var knee := (swing * lerpf(0.86, 1.75, run) + load_k * lerpf(0.16, 0.5, run) + 0.05) * amp
	var stance := smoothstep(0.25, -0.35, cos(p))
	var push := pow(maxf(0.0, cos(p - PI * 1.42)), 6.0)
	var foot := (knee - hip) * stance * (1.0 - push * 0.6) + (0.16 * (1.0 - stance) - 0.42 * push) * amp
	return Vector3(hip, -knee, foot)


## Kendi modelimizin duruşu: bekleme, yürüme ve koşma, nişan, taşıma, oturma, sürme ve sokak hareketleri üst üste
## karışır. Geçişler yumuşaktır; ilk çağrı ve dt = 0 hemen son duruşa geçer.
func _pose_rig(dt: float) -> void:
	_clock += dt
	var now := not _posed or dt <= 0.0
	_posed = true
	var armed := is_instance_valid(gun) and hold > 0
	var em := emote if _want_speed < 0.35 and EMOTES.has(emote) else ""
	if em != "" and em != _em:
		_em = em
		_em_k = 0.0
	if em != _em_was:
		_em_was = em
		if em != "":  # biterken sıfırlanmaz: sönen hareket baştan oynamasın
			_em_at = _clock
	var ek := 1.0 if now else 1.0 - exp(-dt * 9.0)
	_sp = lerpf(_sp, _want_speed, ek)
	_aim_k = lerpf(_aim_k, 1.0 if _want_aim else 0.0, 1.0 if now else 1.0 - exp(-dt * 16.0))
	_em_k = lerpf(_em_k, 1.0 if em != "" else 0.0, ek)
	_cl_k = lerpf(_cl_k, 1.0 if _want_cl != "" else 0.0, ek)
	if _want_cl != "":
		_cl = _want_cl
	var seat := 1.0 if ride else _want_seat
	var amp := smoothstep(0.1, 1.5, _sp)
	var run := smoothstep(3.2, 6.0, _sp)
	var ph := _want_phase
	var idle := 1.0 - amp
	var br := sin(_clock * 1.7)
	var sw := sin(ph) * amp

	# bacaklar ve kalçanın yüksekliği: basan ayak hep yerdedir
	var ll := _leg(ph, amp, run)
	var lr := _leg(ph + PI, amp, run)
	var a := _pv[4].position.y
	var b := _pv[5].position.y
	var reach := maxf(-a * cos(ll.x) - b * cos(ll.x + ll.y), -a * cos(lr.x) - b * cos(lr.x + lr.y))
	var hip_y := maxf(reach + a + b, lerpf(reach + a + b, -0.035 - 0.04 * cos(ph * 2.0), run * amp * 0.8))  # koşarken iki ayağın da yerden kesildiği an vardır
	var splay := 0.02 * idle
	var hips := Vector3(-0.05 * run * amp, -sw * 0.10, cos(ph) * amp * 0.035)
	var chest := Vector3(-0.03 * amp - 0.2 * run * amp + br * 0.008 * idle, sw * 0.2, -cos(ph) * amp * 0.03)
	var hd := Vector3(0.03 * amp + 0.17 * run * amp - br * 0.006 * idle, -sw * 0.1 + sin(_clock * 0.31) * 0.12 * idle, 0.0)
	var leg_lq := Vector3(ll.x, 0.0, -splay)
	var leg_rq := Vector3(lr.x, 0.0, splay)
	var kl := ll.y
	var kr := lr.y
	var fl := ll.z
	var fr := lr.z

	# kollar: bacakların tersine sallanır, koşarken dirsek kırılır
	var swing := lerpf(0.42, 0.75, run)
	var hang := 0.03 + br * 0.006
	var al := Vector3(-sw * swing + 0.04 * idle - 0.12 * run * amp, 0.0, -(0.075 + hang * idle))
	var ar := Vector3(sw * swing + 0.04 * idle - 0.12 * run * amp, 0.0, 0.075 + hang * idle)
	var el := 0.16 + amp * (0.12 + 0.12 * sin(ph + PI)) + 1.2 * run * amp
	var er := 0.16 + amp * (0.12 + 0.12 * sin(ph)) + 1.2 * run * amp
	var curl_l := 0.32 + 0.7 * run * amp
	var curl_r := curl_l

	if armed:
		curl_r = 1.45
		if hold == 2:  # uzun silah iki elle göğsün önünde taşınır
			ar = Vector3(0.12 + sw * 0.08, 0.0, 0.16)
			er = 1.0
			al = Vector3(0.62 - sw * 0.06, -0.42, 0.0)
			el = 0.72
			curl_l = 1.2
	if _aim_k > 0.01:
		var k := _aim_k
		if not armed:  # zombi: kollar düz ileri
			ar = ar.lerp(Vector3(1.5 + br * 0.05, 0.0, 0.0), k)
			al = al.lerp(Vector3(1.42 - br * 0.05, 0.0, 0.0), k if hold == 2 else 0.0)
			er = lerpf(er, 0.12, k)
			el = lerpf(el, 0.15, k if hold == 2 else 0.0)
			curl_l = lerpf(curl_l, 0.6, k)
			curl_r = lerpf(curl_r, 0.6, k)
		elif hold == 1:  # tabanca iki elle, göz hizasının hemen altında
			chest = chest.lerp(Vector3(chest.x - 0.04, 0.0, 0.0), k)
			ar = ar.lerp(Vector3(1.43 - chest.x, 0.33, 0.0), k)
			er = lerpf(er, 0.1, k)
			al = al.lerp(Vector3(1.36 - chest.x, -0.52, 0.0), k)
			el = lerpf(el, 0.18, k)
			curl_l = lerpf(curl_l, 1.3, k)
		else:  # dipçik omuzda
			chest = chest.lerp(Vector3(chest.x - 0.06, -0.3, 0.0), k)
			ar = ar.lerp(Vector3(0.72 - chest.x, 0.3, 0.12), k)
			er = lerpf(er, 1.0, k)
			al = al.lerp(Vector3(1.22 - chest.x, -0.12, 0.0), k)
			el = lerpf(el, 0.3, k)
			curl_l = lerpf(curl_l, 1.1, k)
		hd = hd.lerp(Vector3(-chest.x * 0.6, -chest.y, 0.0), k)
		if armed:  # hedef yukarıda ya da aşağıdaysa gövde ve kollar da eğilir
			_aim_p = lerpf(_aim_p, _aim_pitch(), 1.0 if now else 1.0 - exp(-dt * 20.0))
			var up := _aim_p * k
			chest.x += up * 0.45
			hd.x += up * 0.3
			ar.x += up * 0.55
			al.x += up * 0.55

	if _em_k > 0.01:
		var k := _em_k
		var t := _clock
		match _em:
			"sit":
				leg_lq = leg_lq.lerp(Vector3(1.5, 0.0, -0.07), k)
				leg_rq = leg_rq.lerp(Vector3(1.5, 0.0, 0.07), k)
				kl = lerpf(kl, -1.48, k)
				kr = lerpf(kr, -1.42, k)
				hip_y = lerpf(hip_y, 0.0, k)
				chest.x = lerpf(chest.x, 0.06 + br * 0.01, k)
				al = al.lerp(Vector3(0.5, 0.0, -0.06), k)
				ar = ar.lerp(Vector3(0.5, 0.0, 0.06), k)
				el = lerpf(el, 0.75, k)
				er = lerpf(er, 0.75, k)
			"yes":  # izler, ara sıra başını sallar
				hd.x += sin(t * 5.0) * 0.12 * k
				al = al.lerp(Vector3(0.55, -0.55, 0.0), k)
				ar = ar.lerp(Vector3(0.55, 0.55, 0.0), k)
				el = lerpf(el, 1.15 + sin(t * 10.0) * 0.1, k)
				er = lerpf(er, 1.15 - sin(t * 10.0) * 0.1, k)
			"no":
				hd.y += sin(t * 7.0) * 0.32 * k
				ar = ar.lerp(Vector3(0.35, -0.35, 0.1), k)
				er = lerpf(er, 1.3, k)
				al = al.lerp(Vector3(0.35, 0.35, -0.1), k)
				el = lerpf(el, 1.3, k)
			"give":
				ar = ar.lerp(Vector3(0.85 + sin(t * 3.0) * 0.12, 0.1, 0.0), k)
				er = lerpf(er, 0.55, k)
				chest.x -= 0.06 * k
			"play":  # sol el sapta, sağ el tellerde
				al = al.lerp(Vector3(0.55, 0.35, -0.3), k)
				el = lerpf(el, 1.55, k)
				ar = ar.lerp(Vector3(0.28, 0.5, 0.12), k)
				er = lerpf(er, 1.25 + sin(t * 9.0) * 0.12, k)
				curl_l = lerpf(curl_l, 1.1, k)
				curl_r = lerpf(curl_r, 0.7, k)
				hd.x -= 0.16 * k
				hd.z += sin(t * 2.2) * 0.06 * k
			"pick":
				var d := (0.75 + 0.25 * sin(t * 1.6)) * k
				hip_y -= 0.3 * d
				leg_lq.x += 1.15 * d
				leg_rq.x += 0.75 * d
				kl -= 1.55 * d
				kr -= 1.7 * d
				fl += 0.4 * d
				fr += 0.7 * d
				chest.x -= 0.75 * d
				hd.x += 0.3 * d
				ar = ar.lerp(Vector3(1.0 + sin(t * 5.0) * 0.12, 0.1, 0.0), d)
				al = al.lerp(Vector3(0.8, 0.0, -0.1), d)
			"kavga":  # bağırıp çağırır: iki kolunu sırayla savurur, öne atılır
				var u := sin(t * 7.0)
				al = al.lerp(Vector3(1.55 + u * 0.75, 0.1, -0.25), k)
				ar = ar.lerp(Vector3(1.55 - u * 0.75, -0.1, 0.25), k)
				el = lerpf(el, 0.6 - u * 0.35, k)
				er = lerpf(er, 0.6 + u * 0.35, k)
				chest.x -= (0.14 + 0.08 * sin(t * 3.5)) * k
				chest.y += u * 0.22 * k
				hd.y += sin(t * 2.6) * 0.35 * k
				curl_l = lerpf(curl_l, 1.4, k)
				curl_r = lerpf(curl_r, 1.4, k)
			"hug", "kiss":  # kollar yandan dolanır; öpüşürken eller belde, başlar yana eğik
				var ks := _em == "kiss"
				al = al.lerp(Vector3(0.0, -0.95, -0.85 if ks else -1.15), k)
				ar = ar.lerp(Vector3(0.0, 0.95, 0.85 if ks else 1.35), k)
				el = lerpf(el, 1.1 if ks else 1.55, k)
				er = lerpf(er, 1.1 if ks else 1.55, k)
				chest.x = lerpf(chest.x, (-0.17 if ks else -0.08) + br * 0.012, k)
				chest.z += sin(t * 1.3) * 0.02 * k
				hd.x = lerpf(hd.x, 0.1 if ks else -0.05, k)
				hd.y = lerpf(hd.y, 0.0 if ks else 0.35, k)
				hd.z = lerpf(hd.z, 0.3 if ks else 0.16, k)
			"kick":
				leg_rq.x = lerpf(leg_rq.x, 0.35 + 0.6 * sin(t * 4.5), k)
				kr = lerpf(kr, -0.35, k)
				chest.x += 0.08 * k
			"spit":  # başını geriye alır, sonra öne savurur (Taunt: 0,34. saniyede)
				var u := t - _em_at
				var back := smoothstep(0.0, 0.26, u) * (1.0 - smoothstep(0.27, 0.35, u))
				var out := smoothstep(0.27, 0.36, u) * (1.0 - smoothstep(0.5, 0.75, u))
				hd.x += 0.38 * back - 0.42 * out
				chest.x += 0.16 * back - 0.34 * out
				hd.y = lerpf(hd.y, 0.0, k)
			"pee":  # ayaklar açık, eller önde; ara sıra başını kaldırır
				leg_lq = leg_lq.lerp(Vector3(-0.04, 0.0, -0.17), k)
				leg_rq = leg_rq.lerp(Vector3(-0.04, 0.0, 0.17), k)
				hips.x = lerpf(hips.x, 0.1, k)
				chest.x = lerpf(chest.x, 0.05 + br * 0.01, k)
				al = al.lerp(Vector3(0.12, -0.55, 0.06), k)
				ar = ar.lerp(Vector3(0.12, 0.55, -0.06), k)
				el = lerpf(el, 0.5, k)
				er = lerpf(er, 0.5, k)
				hd.x = lerpf(hd.x, -0.3 + 0.45 * smoothstep(0.55, 0.9, sin(t * 0.9)), k)

	_fight_k = lerpf(_fight_k, 1.0 if _want_fight else 0.0, ek)
	_guard_k = lerpf(_guard_k, 1.0 if _want_guard else 0.0, 1.0 if now else 1.0 - exp(-dt * 18.0))
	if _fight_k > 0.01 and not armed:  # dövüş duruşu: yumruklar çenede, sol omuz önde; gardda dirsekler kapanır
		var k := _fight_k
		var g := _guard_k
		var bob := sin(_clock * 6.0) * 0.03 * idle
		hip_y = lerpf(hip_y, hip_y - 0.05, k * idle)
		leg_lq = leg_lq.lerp(leg_lq + Vector3(0.38, 0.0, -0.06), k * idle)
		leg_rq = leg_rq.lerp(leg_rq + Vector3(-0.12, 0.0, 0.10), k * idle)
		kl -= 0.42 * k * idle
		kr -= 0.36 * k * idle
		fl += 0.06 * k * idle
		fr += 0.46 * k * idle
		chest = chest.lerp(Vector3(-0.12 - 0.12 * g, -0.3 * (1.0 - g), 0.0), k)
		hd = hd.lerp(Vector3(0.02 - 0.12 * g, 0.26 * (1.0 - g), 0.0), k)
		al = al.lerp(Vector3(lerpf(0.72, 1.05, g) + bob, lerpf(-0.12, -0.42, g), 0.0), k)
		ar = ar.lerp(Vector3(lerpf(0.55, 1.05, g) - bob, lerpf(0.30, 0.42, g), 0.0), k)
		el = lerpf(el, lerpf(1.72, 2.05, g), k)
		er = lerpf(er, lerpf(1.95, 2.05, g), k)
		curl_l = lerpf(curl_l, 1.5, k)
		curl_r = lerpf(curl_r, 1.5, k)
	if _pu_t >= 0.0:
		_pu_t += dt
		var u := _pu_t - _pu_wait
		var back := smoothstep(-_pu_wait, -0.05, u) * (1.0 - smoothstep(-0.04, 0.05, u)) if _pu_wait > 0.0 else 0.0  # kolu gerer
		var out := smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.17, 0.36, u))
		match _pu:
			0:
				chest.y = lerpf(chest.y, -0.55, out) + 0.35 * back
				al = al.lerp(Vector3(1.52, 0.28, 0.0), out).lerp(Vector3(0.2, -0.1, -0.1), back)
				el = lerpf(lerpf(el, 0.03, out), 2.0, back)
			1:
				chest.y = lerpf(chest.y, 0.62, out) - 0.35 * back
				chest.x -= 0.14 * out
				ar = ar.lerp(Vector3(1.55, -0.32, 0.0), out).lerp(Vector3(0.2, 0.1, 0.1), back)
				er = lerpf(lerpf(er, 0.03, out), 2.0, back)
			2:
				leg_rq = leg_rq.lerp(Vector3(1.45, 0.0, 0.0), out).lerp(Vector3(0.9, 0.0, 0.05), back)
				kr = lerpf(lerpf(kr, -0.08, out), -1.5, back)
				fr = lerpf(fr, 0.25, out)
				chest.x += 0.3 * out
				hips.x += 0.1 * out
		if u > 0.4:
			_pu_t = -1.0
	if _fl_t > 0.0:
		_fl_t = maxf(_fl_t - dt, 0.0)
		var f := smoothstep(0.0, 0.2, _fl_t)
		chest.x += 0.24 * f * (1.0 - _guard_k * 0.7)
		hd.x += 0.34 * f * (1.0 - _guard_k * 0.7)
		hd.y += 0.2 * f * _fl_side
	if hail:  # taksi çağırır
		ar = Vector3(2.75, 0.0, 0.25 + sin(_clock * 9.0) * 0.28)
		er = 0.2

	var limbs := {}  # hesaplanan uzuv dönüşleri (ip)
	if _cl_k > 0.01:  # giden aracın üstünde: hız arttıkça çömelir, ivmeye karşı yatar
		var k := _cl_k
		var lean := _cl_acc
		if _cl == "back":  # bagaja tutunmuş: dizler kırık, iki el önde kenarda
			hip_y = lerpf(hip_y, -0.10, k)
			leg_lq = leg_lq.lerp(Vector3(0.62, 0.0, -0.12), k)
			leg_rq = leg_rq.lerp(Vector3(0.62, 0.0, 0.12), k)
			kl = lerpf(kl, -0.95, k)
			kr = lerpf(kr, -0.95, k)
			fl = lerpf(fl, 0.33, k)
			fr = lerpf(fr, 0.33, k)
			hips = hips.lerp(Vector3(-0.12, 0.0, lean.x * 0.02), k)
			chest = chest.lerp(Vector3(-0.32 - 0.22 * _cl_low, 0.0, lean.x * 0.025), k)
			hd = hd.lerp(Vector3(0.35 + 0.15 * _cl_low, sin(_clock * 0.9) * 0.25, 0.0), k)
			al = al.lerp(Vector3(1.38 - 0.28 * _cl_low, 0.0, -0.14), k)
			ar = ar.lerp(Vector3(1.38 - 0.28 * _cl_low, 0.0, 0.14), k)
			el = lerpf(el, 0.42, k)
			er = lerpf(er, 0.42, k)
			curl_l = lerpf(curl_l, 1.3, k)
			curl_r = lerpf(curl_r, 1.3, k)
		elif _cl == "dive":  # dalgıç: bacaklar makas vurur, kollar yanda; zıpkın varsa sağ kol ileride (_cl_low)
			var s := clampf(_cl_speed / 4.0, 0.0, 1.0)
			_kick += dt * lerpf(2.2, 7.5, s)
			var kick := sin(_kick) * lerpf(0.16, 0.42, s)
			hip_y = lerpf(hip_y, 0.0, k)
			hips = hips.lerp(Vector3(0.0, kick * 0.12, 0.0), k)
			chest = chest.lerp(Vector3(0.12 * s, -kick * 0.15, 0.0), k)
			hd = hd.lerp(Vector3(0.75 * s, 0.0, 0.0), k)
			leg_lq = leg_lq.lerp(Vector3(kick + 0.06, 0.0, -0.07), k)
			leg_rq = leg_rq.lerp(Vector3(-kick + 0.06, 0.0, 0.07), k)
			kl = lerpf(kl, -0.14 - maxf(-sin(_kick - 0.7), 0.0) * 0.5, k)
			kr = lerpf(kr, -0.14 - maxf(sin(_kick - 0.7), 0.0) * 0.5, k)
			fl = lerpf(fl, -1.05 + kick * 0.5, k)
			fr = lerpf(fr, -1.05 - kick * 0.5, k)
			al = al.lerp(Vector3(-0.18 + 0.1 * sin(_clock * 0.9), 0.0, -0.3 - 0.3 * (1.0 - s)), k)
			el = lerpf(el, 0.3, k)
			ar = ar.lerp(Vector3(2.35, 0.0, 0.12) if _cl_low > 0.5 else Vector3(-0.18 - 0.1 * sin(_clock * 0.9), 0.0, 0.3 + 0.3 * (1.0 - s)), k)
			er = lerpf(er, 0.25, k)
			curl_r = lerpf(curl_r, 1.3 * _cl_low, k)
		elif _cl == "rope":  # ipte: gövde duvardan geriye yaslı, baş yukarıda
			var pull := sin(_cl_speed / ROPE_STEP * TAU)
			hip_y = lerpf(hip_y, 0.0, k)
			hips = hips.lerp(Vector3(0.1, 0.0, pull * 0.05), k)
			chest = chest.lerp(Vector3(-0.08, pull * 0.12, -pull * 0.05), k)
			hd = hd.lerp(Vector3(0.38, -pull * 0.1, 0.0), k)
			curl_l = lerpf(curl_l, 2.1, k)
			curl_r = lerpf(curl_r, 2.1, k)
			limbs = _rope_limbs(hips, chest)
		elif _cl == "ski" or _cl == "board":  # lean.x: dönüşe yatma (sol +), lean.y: 1 fren, -1 çömelme
			var tuck := clampf(-lean.y, 0.0, 1.0)
			var stop := clampf(lean.y, 0.0, 1.0)
			_ski_g = lerpf(_ski_g, ski_grab, 1.0 - exp(-dt * 10.0))
			_ski_p = lerpf(_ski_p, ski_push, 1.0 - exp(-dt * 8.0))
			var low := clampf(0.3 + 0.55 * tuck + 0.55 * ski_low + 0.7 * _ski_g + sin(_clock * 3.1) * 0.03, 0.0, 1.0)
			var hp := lerpf(0.42, 1.45, low)
			var kn := lerpf(-0.72, -2.05, low)
			var bend := clampf(lean.x * 0.55, -0.4, 0.4)   # içteki bacak daha çok kırılır
			var hl := hp + maxf(bend, 0.0)
			var hr := hp + maxf(-bend, 0.0)
			var kll := kn - maxf(bend, 0.0) * 1.5
			var krr := kn - maxf(-bend, 0.0) * 1.5
			var stand := minf(-a * cos(hl) - b * cos(hl + kll), -a * cos(hr) - b * cos(hr + krr))
			hip_y = lerpf(hip_y, stand + a + b, k)
			kl = lerpf(kl, kll, k)
			kr = lerpf(kr, krr, k)
			fl = lerpf(fl, -(hl + kll), k)
			fr = lerpf(fr, -(hr + krr), k)
			if _cl == "ski":
				var pole := sin(_clock * 5.0) * 0.5 + 0.5
				leg_lq = leg_lq.lerp(Vector3(hl, 0.0, -0.03 - 0.12 * stop), k)
				leg_rq = leg_rq.lerp(Vector3(hr, 0.0, 0.03 + 0.12 * stop), k)
				hips = hips.lerp(Vector3(0.0, 0.0, 0.0), k)
				chest = chest.lerp(Vector3(-0.35 - 0.75 * tuck - 0.3 * ski_low - 0.35 * _ski_g - 0.35 * pole * _ski_p, 0.0, -lean.x * 0.45), k)
				hd = hd.lerp(Vector3(0.2 + 0.62 * tuck + 0.2 * _ski_g, lean.x * 0.35, 0.0), k)
				var ax := lerpf(lerpf(0.62, 1.25, tuck), lerpf(1.35, 0.1, pole), _ski_p)
				var az := lerpf(0.42, 0.08, tuck)
				al = al.lerp(Vector3(ax, 0.0, -az - maxf(-lean.x, 0.0) * 0.4), k)
				ar = ar.lerp(Vector3(ax, 0.0, az + maxf(lean.x, 0.0) * 0.4).lerp(Vector3(0.35, 0.0, 0.25), _ski_g), k)
				el = lerpf(el, lerpf(1.05, 1.5, tuck), k)
				er = lerpf(er, lerpf(lerpf(1.05, 1.5, tuck), 0.05, _ski_g), k)
			else:                                          # tahtada gövde yandır, baş gidilen yöne bakar
				leg_lq = leg_lq.lerp(Vector3(hl, 0.0, -0.3), k)
				leg_rq = leg_rq.lerp(Vector3(hr, 0.0, 0.3), k)
				hips = hips.lerp(Vector3(0.0, -1.42, 0.0), k)
				chest = chest.lerp(Vector3(-0.25 - 0.3 * tuck - 0.35 * ski_low - 0.4 * _ski_g, 0.38, sin(_clock * 1.9) * 0.04), k)
				hd = hd.lerp(Vector3(0.1 + 0.2 * tuck, 0.95, 0.0), k)
				al = al.lerp(Vector3(0.3, 0.0, -1.0 - lean.x * 0.3 + 0.5 * tuck).lerp(Vector3(0.2, 0.0, -1.9), _ski_g), k)
				ar = ar.lerp(Vector3(0.25, 0.0, 1.0 - lean.x * 0.3 - 0.5 * tuck).lerp(Vector3(0.75, 0.0, 0.2), _ski_g), k)
				el = lerpf(el, 0.45, k)
				er = lerpf(er, lerpf(0.45, 0.05, _ski_g), k)
			curl_l = lerpf(curl_l, 1.4, k)
			curl_r = lerpf(curl_r, 1.4, k)
		else:
			var c := smoothstep(2.0, 14.0, _cl_speed) * k * (1.0 - amp * 0.6)
			var sway := sin(_clock * 2.3) * 0.05
			hip_y = lerpf(hip_y, -0.17, c)
			leg_lq = leg_lq.lerp(Vector3(0.95, 0.35, -0.22), c)
			leg_rq = leg_rq.lerp(Vector3(0.42, -0.35, 0.22), c)
			kl = lerpf(kl, -1.12, c)
			kr = lerpf(kr, -1.12, c)
			fl = lerpf(fl, 0.17, c)
			fr = lerpf(fr, 0.70, c)
			chest += Vector3(clampf(lean.y * 0.03, -0.25, 0.25) - 0.22 * c, 0.0, clampf(lean.x * 0.04, -0.35, 0.35) + sway * c)
			hd.x += 0.2 * c
			if _aim_k < 0.5:
				var w := c * (1.0 - _aim_k * 2.0)
				al = al.lerp(Vector3(0.35, 0.0, -1.05 + lean.x * 0.06 + sway), w)
				if not armed:
					ar = ar.lerp(Vector3(0.35, 0.0, 1.05 + lean.x * 0.06 + sway), w)
					er = lerpf(er, 0.3, w)
				el = lerpf(el, 0.3, w)

	if _act_on:
		_act_t += dt
		if _act_t > float(ACTS[_act]):
			_act_on = false
	_act_k = lerpf(_act_k, 1.0 if _act_on else 0.0, 1.0 if now else 1.0 - exp(-dt * (24.0 if _act_on else 11.0)))
	if _act_k > 0.01:
		var k := _act_k
		var t := _act_t
		var tilt := Vector3.ZERO
		var lift := Vector3.ZERO
		match _act:
			"sut":  # top ayaktan çıkarken başlar: bacak savrulur, karşı kol açılır
				var out := smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.2, 0.42, t))
				leg_rq = leg_rq.lerp(Vector3(lerpf(0.35, 1.35, out), 0.0, 0.05), k)
				kr = lerpf(kr, lerpf(-0.5, -0.1, out), k)
				fr = lerpf(fr, -0.45, k)
				chest = chest.lerp(Vector3(-0.22 + 0.2 * out, 0.4 * out, 0.0), k)
				al = al.lerp(Vector3(0.75 * out, 0.0, -1.1), k)
				ar = ar.lerp(Vector3(-0.75, 0.0, 0.45), k)
				el = lerpf(el, 0.3, k)
				er = lerpf(er, 0.5, k)
			"pas":  # ayak içiyle: bacak dışa döner
				var out := smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.17, 0.32, t))
				leg_rq = leg_rq.lerp(Vector3(lerpf(0.0, 0.62, out), -0.75, 0.1), k * out)
				kr = lerpf(kr, -0.25, k * out)
				chest.x -= 0.1 * k * out
				al = al.lerp(Vector3(0.2, 0.0, -0.6), k * out)
			"kay":  # sağ ayak ileride, sol bacak altta kırık
				tilt = Vector3(1.15, 0.0, 0.12)
				lift = Vector3(0.0, -0.2, -0.45)
				leg_rq = leg_rq.lerp(Vector3(0.36, 0.0, 0.06), k)
				kr = lerpf(kr, -0.06, k)
				fr = lerpf(fr, -0.2, k)
				leg_lq = leg_lq.lerp(Vector3(0.75, 0.0, -0.35), k)
				kl = lerpf(kl, -1.75, k)
				hip_y = lerpf(hip_y, 0.0, k)
				chest = chest.lerp(Vector3(-0.45, 0.0, 0.0), k)
				hd = hd.lerp(Vector3(-0.45, 0.0, 0.0), k)
				al = al.lerp(Vector3(-0.5, 0.0, -0.9), k)
				ar = ar.lerp(Vector3(-0.6, 0.0, 0.8), k)
				el = lerpf(el, 0.35, k)
				er = lerpf(er, 0.35, k)
			"uc_sol", "uc_sag":  # kaleci uçar: gövde yana yatar, kollar topa uzanır
				var sd := 1.0 if _act == "uc_sol" else -1.0
				var u := smoothstep(0.0, 0.2, t)
				tilt = Vector3(0.0, 0.0, sd * 1.32 * u)
				lift = Vector3(0.0, 0.18 * u + 0.42 * sin(PI * clampf(t / 0.55, 0.0, 1.0)), 0.0)
				hip_y = lerpf(hip_y, 0.0, k)
				leg_lq = leg_lq.lerp(Vector3(0.15 if sd > 0.0 else 0.85, 0.0, -0.12), k)
				leg_rq = leg_rq.lerp(Vector3(0.85 if sd > 0.0 else 0.15, 0.0, 0.12), k)
				kl = lerpf(kl, -0.15 if sd > 0.0 else -1.2, k)
				kr = lerpf(kr, -1.2 if sd > 0.0 else -0.15, k)
				chest = chest.lerp(Vector3(0.05, 0.0, sd * 0.15), k)
				hd = hd.lerp(Vector3(0.1, 0.0, 0.0), k)
				al = al.lerp(Vector3(2.95, 0.0, -0.06), k)
				ar = ar.lerp(Vector3(2.95, 0.0, 0.06), k)
				el = lerpf(el, 0.1, k)
				er = lerpf(er, 0.1, k)
			"kafa":
				var out := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.16, 0.36, t))
				lift = Vector3(0.0, 0.42 * sin(PI * clampf(t / 0.38, 0.0, 1.0)), 0.0)
				chest.x = lerpf(chest.x, 0.22 - 0.6 * out, k)
				hd.x = lerpf(hd.x, 0.25 - 0.5 * out, k)
				al = al.lerp(Vector3(0.5, 0.0, -0.8), k)
				ar = ar.lerp(Vector3(0.5, 0.0, 0.8), k)
			"hazir":  # kaleci: dizler kırık, eller önde açık
				var c := k * (1.0 - amp * 0.5)
				var h1 := 0.62
				var k1 := -1.05
				hip_y = lerpf(hip_y, -a * cos(h1) - b * cos(h1 + k1) + a + b, c * idle)
				leg_lq = leg_lq.lerp(Vector3(h1, 0.0, -0.2), c * idle)
				leg_rq = leg_rq.lerp(Vector3(h1, 0.0, 0.2), c * idle)
				kl = lerpf(kl, k1, c * idle)
				kr = lerpf(kr, k1, c * idle)
				fl = lerpf(fl, 0.43, c * idle)
				fr = lerpf(fr, 0.43, c * idle)
				chest.x = lerpf(chest.x, -0.35 + br * 0.02, c)
				hd.x = lerpf(hd.x, 0.3, c)
				al = al.lerp(Vector3(0.75, 0.0, -0.45), c)
				ar = ar.lerp(Vector3(0.75, 0.0, 0.45), c)
				el = lerpf(el, 0.75, c)
				er = lerpf(er, 0.75, c)
			"tut":  # top göğsünde
				al = al.lerp(Vector3(0.72, -0.35, 0.0), k)
				ar = ar.lerp(Vector3(0.72, 0.35, 0.0), k)
				el = lerpf(el, 1.35, k)
				er = lerpf(er, 1.35, k)
			"sevin":  # kollar havada, zıplar
				var j := absf(sin(t * 6.0))
				lift = Vector3(0.0, 0.3 * j * idle, 0.0)
				al = al.lerp(Vector3(2.7 + 0.25 * sin(t * 12.0), 0.0, -0.4), k)
				ar = ar.lerp(Vector3(2.7 - 0.25 * sin(t * 12.0), 0.0, 0.4), k)
				el = lerpf(el, 0.25, k)
				er = lerpf(er, 0.25, k)
				hd.x = lerpf(hd.x, 0.25, k)
			"uzul":  # eller başta
				al = al.lerp(Vector3(2.2, -0.35, -0.5), k)
				ar = ar.lerp(Vector3(2.2, 0.35, 0.5), k)
				el = lerpf(el, 2.1, k)
				er = lerpf(er, 2.1, k)
				hd.x = lerpf(hd.x, -0.35, k)
		_rig.rotation = tilt * k
		_rig.position = lift * k
	elif _rig.position != Vector3.ZERO or _rig.rotation != Vector3.ZERO:
		_rig.rotation = Vector3.ZERO
		_rig.position = Vector3.ZERO

	if seat > 0.0:  # araçta: kalça koltukta, eller direksiyonda; motosiklette gövde öne yatık, bacaklar iki yanda
		var k := minf(seat, 1.0)
		var st := _steer
		hip_y = lerpf(hip_y, 0.0, k)
		hips = hips.lerp(Vector3.ZERO, k)
		if ride:
			chest = Vector3(-0.5, 0.0, 0.0)
			hd = Vector3(0.42, 0.0, _ride_lean * -0.45)
			leg_lq = Vector3(1.12, 0.0, -0.3)
			leg_rq = Vector3(1.12, 0.0, 0.3)
			kl = -1.62
			kr = -1.62
			fl = 0.3
			fr = 0.3
			al = Vector3(1.42, 0.0, -0.16)
			ar = Vector3(1.42, 0.0, 0.16)
			el = 0.32
			er = 0.32
		else:
			chest = chest.lerp(Vector3(0.1, 0.0, 0.0), k)
			hd = hd.lerp(Vector3(-0.08, st * -0.2, 0.0), k)
			leg_lq = leg_lq.lerp(Vector3(1.42, 0.0, -0.1), k)
			leg_rq = leg_rq.lerp(Vector3(1.42, 0.0, 0.1), k)
			kl = lerpf(kl, -1.15, k)
			kr = lerpf(kr, -1.15, k)
			fl = lerpf(fl, 0.0, k)
			fr = lerpf(fr, 0.0, k)
			al = al.lerp(Vector3(0.85 - st * 0.18, -0.12, 0.0), k)
			ar = ar.lerp(Vector3(0.85 + st * 0.18, 0.12, 0.0), k)
			el = lerpf(el, 0.55, k)
			er = lerpf(er, 0.55, k)
			if cheer > 0.0:   # lunapark: eller havada
				var u := cheer * k
				al = al.lerp(Vector3(2.75 + 0.1 * sin(_clock * 11.0), 0.0, -0.3), u)
				ar = ar.lerp(Vector3(2.75 - 0.1 * sin(_clock * 12.0), 0.0, 0.3), u)
				el = lerpf(el, 0.2, u)
				er = lerpf(er, 0.2, u)
				hd.x = lerpf(hd.x, 0.16, u)
		curl_l = lerpf(curl_l, 1.35 * (1.0 - 0.7 * cheer), k)
		curl_r = lerpf(curl_r, 1.35 * (1.0 - 0.7 * cheer), k)

	var e: Array[Vector3] = [hips, chest, hd, leg_lq, Vector3(kl, 0.0, 0.0), Vector3(fl, 0.0, splay), leg_rq, Vector3(kr, 0.0, 0.0), Vector3(fr, 0.0, -splay),
		al, Vector3(el, 0.0, 0.0), Vector3(0.0, 0.0, curl_l), ar, Vector3(er, 0.0, 0.0), Vector3(0.0, 0.0, -curl_r)]
	for i in e.size():
		var q := Quaternion.from_euler(e[i])
		if limbs.has(i):
			q = q.slerp(limbs[i], _cl_k)
		_pv[i].quaternion = q
		_skel.set_bone_pose_rotation(_bone[i], q)
	var at := _skel.get_bone_rest(_bone[0]).origin + Vector3(0.0, hip_y, 0.0)
	_pv[0].position = at
	_skel.set_bone_pose_position(_bone[0], at)
	_place_rig_gun(seat > 0.3)


## Silah sağ avuçtadır; yönü karakterin bakışına göre kurulur: nişanda düz ileri, taşırken aşağı eğik.
func _place_rig_gun(seated_now: bool) -> void:
	if not is_instance_valid(gun) or hand_r == null:
		return
	gun.visible = not seated_now and hold > 0
	if not gun.visible:
		return
	var low := Quaternion.from_euler(Vector3(-0.42, 0.5, 0.0) if hold == 2 else Vector3(-0.95, 0.0, 0.0))
	gun.position = Vector3.ZERO
	var base := global_transform.basis.orthonormalized()
	gun.global_basis = base * Basis(low.slerp((base.inverse() * _barrel_basis()).get_rotation_quaternion(), _aim_k))


## Nişan alınan noktanın omuzdan görünen yukarı/aşağı açısı.
func _aim_pitch() -> float:
	if aim_at == Vector3.INF:
		return 0.0
	var d := aim_at - (global_position + Vector3.UP * 1.4)
	return clampf(atan2(d.y, maxf(Vector2(d.x, d.z).length(), 0.8)), -0.8, 1.0)


## Namlusu aim_at noktasını gösteren silahın dünya yönü. Namlu kabzanın üstünde ve önünde olduğu için adım adım bulunur.
## Hedef yoksa, silahtan yakınsa ya da yandaysa düz ileri.
func _barrel_basis() -> Basis:
	var base := global_transform.basis.orthonormalized()
	var g := gun as GunModel
	if aim_at == Vector3.INF or g == null:
		return base
	var tip := g.global_transform.affine_inverse() * g.muzzle.global_position
	var out := base
	for i in 4:
		var d := aim_at - (g.global_position + out * tip)
		if d.length() < 0.25 or d.normalized().dot(-base.z) < 0.35:
			var up := _aim_pitch()  # burnunun dibinde: gövdenin yönü ve hedefin yüksekliği yeter
			return base * Basis(Vector3.RIGHT, up)
		out = Basis.looking_at(d, Vector3.UP)
	return out


## Atış anında: silah daha kalkmamış olsa da namlu hemen p noktasını gösterir.
func aim_now(p: Vector3) -> void:
	aim_at = p
	_want_aim = true
	if not is_instance_valid(gun):
		return
	if _rig:
		var raised := _aim_k > 0.97 and absf(_aim_p - _aim_pitch()) < 0.03
		_aim_k = 1.0
		if raised:
			_place_rig_gun(false)
		else:
			_aim_p = _aim_pitch()
			_pose_rig(0.0001)
	else:
		_gun_q_set = false
		_place_gun(true, false)


## Hazır karakter modelini kurar. Bacak/kol düğümleri yalnızca uyumluluk için boş pivotlardır;
## elbow_r sağ kol kemiğine bağlıdır (eldeki silah onunla birlikte hareket eder).
func _build_kenney() -> void:
	if kenney_id == "":
		kenney_id = ModelSet.PEDS[absi(hash(shirt_color.to_html())) % ModelSet.PEDS.size()]
	_kn = ModelSet.scene(ModelSet.char_path(kenney_id)).instantiate()
	var s := ModelSet.HUMAN_HEIGHT / 0.67 * height
	_kn.scale = Vector3(s * lerpf(1.0, build, 0.5), s, s)
	_kn.rotation.y = PI  # model +Z'ye bakar
	add_child(_kn)
	for k in ["leg_l", "leg_r", "knee_l", "knee_r", "arm_l", "arm_r", "elbow_l", "head"]:
		var n := Node3D.new()
		add_child(n)
		set(k, n)
	_anim = _kn.find_child("AnimationPlayer", true, false)
	_skel = _kn.find_child("Skeleton3D", true, false)
	_arm_bone = _skel.find_bone("arm-right")
	_arm_rest = _skel.get_bone_rest(_arm_bone).basis.get_rotation_quaternion()
	var att := BoneAttachment3D.new()
	att.bone_name = "arm-right"
	_skel.add_child(att)
	elbow_r = Node3D.new()
	# Kemiğin dinlenme pozu T-pozudur: sağ kol kemik uzayında -X yönünde uzanır. elbow_r'nin -Y ekseni
	# kol yönüne çevrilir ve ölçek geri alınır; silah kutusu (0, -0.31 - boy*0.35) böylece ele denk gelir.
	# Karakterin eli iri olduğu için silah 1.7 kat büyük çizilir ve yumruğun önüne taşar.
	elbow_r.transform = Transform3D(Basis(Vector3(0, 0, 1), -PI * 0.5).scaled(Vector3.ONE * 1.7 / s), Vector3(0.035, 0, 0))
	att.add_child(elbow_r)
	hand_r = Node3D.new()
	hand_r.position = Vector3(0, -0.31, -0.04)
	elbow_r.add_child(hand_r)
	_arm_l_bone = _skel.find_bone("arm-left")
	_arm_l_rest = _skel.get_bone_rest(_arm_l_bone).basis.get_rotation_quaternion()
	for nm in ["idle", "walk", "sprint", "drive", "sit", "emote-yes", "emote-no", "interact-right", "holding-both"]:
		var a := _anim.get_animation(nm)
		if a:
			a.loop_mode = Animation.LOOP_LINEAR
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_cur_anim = ""
	set_process(true)
	_update_anim(0.0)


func is_kenney() -> bool:
	return _kn != null


## i numaralı eklem (BONES sırasıyla; iskeletli model değilse null). Takılan eşyalar buna asılır.
func joint(i: int) -> Node3D:
	return _pv[i] if i < _pv.size() else null


## Kendi iskeletli modelimiz mi?
func is_rigged() -> bool:
	return _rig != null


## Kasketi, rozeti gibi ayrıntıları kendinde olan bir model dosyası mı?
func is_ready_made() -> bool:
	return _kn != null or _rig != null


## Uzaktaki insanın animasyonu daha seyrek ilerletilir (geçen süre biriktirilir), gizli olanınki hiç.
func _process(delta: float) -> void:
	if not _kn and not _rig:
		return
	_anim_acc += delta
	if _anim_acc < _anim_gap:
		return
	if not is_visible_in_tree():
		_anim_acc = 0.0
		return
	if _rig:
		_pose_rig(_anim_acc)
	else:
		_update_anim(_anim_acc)
	_anim_acc = 0.0
	var f := Engine.get_process_frames()
	if f != _eye_frame:
		_eye_frame = f
		var cam := get_viewport().get_camera_3d()
		_eye = cam.global_position if cam else Vector3.INF
	var d := _eye.distance_squared_to(global_position) if _eye != Vector3.INF else 0.0
	_anim_gap = 0.0 if d < 900.0 else (0.03 if d < 3600.0 else 0.065)


func current_anim() -> String:
	if _rig:
		if _want_seat > 0.5:
			return "drive"
		return "sprint" if _want_speed > 4.6 else ("walk" if _want_speed > 0.35 else String(EMOTES.get(emote, "idle")))
	return _cur_anim


func _update_anim(delta: float) -> void:
	var nm := "idle"
	var spd := 1.0
	if _want_seat > 0.5:
		nm = "drive"
	elif _want_speed > 4.6:
		nm = "sprint"
		spd = clampf(_want_speed / 6.5, 0.7, 1.4)
	elif _want_speed > 0.35:
		nm = "walk"
		spd = clampf(_want_speed / 2.2, 0.5, 1.7)
	elif EMOTES.has(emote):
		nm = EMOTES[emote]
	if nm != _cur_anim:
		_anim.play(nm, 0.0 if _cur_anim == "" else 0.15)
		_cur_anim = nm
	_anim.speed_scale = spd
	_anim.advance(delta)
	var seated := nm == "drive"
	if ride:
		_ride_bones()
		return
	var aim := _want_aim and not seated
	if aim:  # sağ kol yandan (-X) öne (+Z) döner; paketin "holding-right" pozu da Y ekseninde döndürür
		_skel.set_bone_pose_rotation(_arm_bone, Quaternion(Vector3.UP, 1.45) * _arm_rest)
	elif _was_aim:
		_skel.set_bone_pose_rotation(_arm_bone, _arm_rest)
	_was_aim = aim
	# iki elle tutulan silahla nişan: sol kol da silaha uzanır
	var left := hold == 2 and aim
	if left:
		_skel.set_bone_pose_rotation(_arm_l_bone, Quaternion(Vector3.UP, -1.75) * _arm_l_rest)
	elif _left_set:
		_skel.set_bone_pose_rotation(_arm_l_bone, _arm_l_rest)
	_left_set = left
	_place_gun(aim, seated)


## Hazır karakterin motosiklet pozu ("drive" animasyonunun üstüne yazılır). Kemik uzayı: +Z ön, +X sol.
func _ride_bones() -> void:
	var rest := func(b: String) -> Quaternion: return _skel.get_bone_rest(_skel.find_bone(b)).basis.get_rotation_quaternion()
	var put := func(b: String, e: Vector3) -> void:
		_skel.set_bone_pose_rotation(_skel.find_bone(b), Quaternion.from_euler(e) * (rest.call(b) as Quaternion))
	var root := _skel.find_bone("root")
	_skel.set_bone_pose_position(root, _skel.get_bone_rest(root).origin)
	put.call("torso", Vector3(0.3, 0.0, 0.0))
	put.call("head", Vector3(-0.25, 0.0, _ride_lean * 0.45))
	put.call("leg-left", Vector3(-0.75, 0.0, 0.5))
	put.call("leg-right", Vector3(-0.75, 0.0, -0.5))
	put.call("arm-left", Vector3(0.0, -1.2, -0.1))
	put.call("arm-right", Vector3(0.0, 1.2, 0.1))


## Motosikletin yatışı: sürücü başını ufka doğru düz tutar.
func ride_lean(l: float) -> void:
	_ride_lean = l
	if not is_ready_made() and head:
		head.rotation.z = -l * 0.45


## Silahı sağ ele koyar ve karakterin baktığı yöne hizalar. Nişanda namlu düz ileri, taşırken
## ileri-aşağı eğik. Oturunca gizlenir.
func _place_gun(aim: bool, seated: bool) -> void:
	if not is_instance_valid(gun) or hand_r == null:
		return
	gun.visible = not seated and hold > 0
	if not gun.visible:
		return
	var base := global_transform.basis.orthonormalized()
	var q := (base.inverse() * _barrel_basis()).get_rotation_quaternion() if aim else Quaternion.IDENTITY
	if not aim:
		q = Quaternion(Vector3.RIGHT, -0.75 if hold == 2 else -0.6)  # yanda, namlu ileri-aşağı
	_gun_q = q if not _gun_q_set else _gun_q.slerp(q, 0.3)
	_gun_q_set = true
	# konum elden gelir; yön karakterin bakışına göre (ebeveynin ölçeği ve dönüşü geri alınır)
	gun.position = Vector3.ZERO
	gun.global_basis = base * Basis(_gun_q)


## Yürüme/koşma pozu. speed: m/sn; aiming: sağ kol ileri uzanır.
func walk_pose(phase: float, speed: float, aiming := false) -> void:
	if is_ready_made():
		_want_speed = speed
		_want_aim = aiming
		_want_seat = 0.0
		_want_phase = phase
		return
	var amp := clampf(speed / 4.0, 0.0, 1.0)
	var run := clampf((speed - 4.0) / 3.5, 0.0, 1.0)
	var s := sin(phase)
	var sw := s * amp * (0.7 + 0.2 * run)
	leg_l.rotation.x = sw
	leg_r.rotation.x = -sw
	var lift := 0.7 + 0.6 * run
	knee_l.rotation.x = -amp * (0.08 + lift * maxf(0.0, -sin(phase + 0.7)))
	knee_r.rotation.x = -amp * (0.08 + lift * maxf(0.0, sin(phase + 0.7)))
	arm_l.rotation = Vector3(-sw * 0.85, 0.0, -0.06)
	elbow_l.rotation.x = 0.12 + 0.3 * amp + 0.9 * run
	if aiming:
		arm_r.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		elbow_r.rotation.x = 0.0
		if hold == 2:
			arm_l.rotation = Vector3(PI * 0.5, 0.45, 0.0)
			elbow_l.rotation.x = 0.3
	else:
		arm_r.rotation = Vector3(sw * 0.85, 0.0, 0.06)
		elbow_r.rotation.x = 0.12 + 0.3 * amp + 0.9 * run
	if head:
		head.rotation.x = 0.0
	_place_gun(aiming, _seat_k > 0.3)


## Kodla çizilen modelin sokak hareketleri (walk_pose'dan sonra uygulanır). t: süren saniye.
func emote_pose(t: float) -> void:
	if is_ready_made() or emote == "":
		return
	match emote:
		"sit":
			for lg: Node3D in [leg_l, leg_r]:
				lg.rotation.x = 1.5
			for kn: Node3D in [knee_l, knee_r]:
				kn.rotation.x = -1.45
			arm_l.rotation.x = 0.5
			arm_r.rotation.x = 0.5
		"yes":
			head.rotation.x = sin(t * 8.0) * 0.18
		"no":
			head.rotation.y = sin(t * 8.0) * 0.35
		"kavga":  # bağırıp kollarını savurur
			head.rotation.y = sin(t * 5.0) * 0.3
			arm_l.rotation.x = 1.5 + sin(t * 9.0) * 0.6
			arm_r.rotation.x = 1.5 + sin(t * 9.0 + 2.2) * 0.6
			elbow_l.rotation.x = 0.7
			elbow_r.rotation.x = 0.7
		"give", "pick":
			arm_r.rotation.x = 1.1 + sin(t * 6.0) * 0.3
		"play":
			arm_l.rotation = Vector3(0.9, 0.0, -0.5)
			elbow_l.rotation.x = 1.1
			arm_r.rotation = Vector3(0.45, 0.0, 0.0)
			elbow_r.rotation.x = 1.2 + sin(t * 9.0) * 0.2
		"hug", "kiss":
			arm_l.rotation = Vector3(1.3, 0.0, 0.2)
			arm_r.rotation = Vector3(1.3, 0.0, -0.2)
			head.rotation.z = 0.25
		"kick":
			leg_r.rotation.x = 0.9
		"spit":
			head.rotation.x = 0.3 * sin(minf(t, 0.75) / 0.75 * TAU)
		"pee":
			arm_l.rotation = Vector3(0.5, 0.0, 0.35)
			arm_r.rotation = Vector3(0.5, 0.0, -0.35)


## Oturma pozuna k oranında (0..1) yaklaştırır. Mevcut pozun üstüne uygulanır.
## steer: direksiyonu tutan kolların dönüşü (-1..1).
func seat_pose(k: float, steer := 0.0) -> void:
	if is_ready_made():
		_want_seat = maxf(k, 0.0)
		_steer = steer
		return
	_seat_k = k
	if k <= 0.0:
		return
	if is_instance_valid(gun) and k > 0.3:
		gun.visible = false
	leg_l.rotation.x = lerpf(leg_l.rotation.x, 1.45, k)
	leg_r.rotation.x = lerpf(leg_r.rotation.x, 1.45, k)
	leg_l.rotation.z = lerpf(0.0, 0.08, k)
	leg_r.rotation.z = lerpf(0.0, -0.08, k)
	knee_l.rotation.x = lerpf(knee_l.rotation.x, -1.35, k)
	knee_r.rotation.x = lerpf(knee_r.rotation.x, -1.35, k)
	arm_l.rotation = arm_l.rotation.lerp(Vector3(0.95 - steer * 0.15, 0.0, 0.1 + steer * 0.12), k)
	arm_r.rotation = arm_r.rotation.lerp(Vector3(0.95 + steer * 0.15, 0.0, -0.1 + steer * 0.12), k)
	elbow_l.rotation.x = lerpf(elbow_l.rotation.x, 0.55, k)
	elbow_r.rotation.x = lerpf(elbow_r.rotation.x, 0.55, k)


## Araçta oturan sürücü ya da yolcu: oturma pozunda sabit bir model kurar.
static func seated(look_from: HumanModel = null, rng: RandomNumberGenerator = null) -> HumanModel:
	var m := HumanModel.new()
	if look_from:
		m.copy_look(look_from)
	elif rng:
		m.randomize_look(rng)
	m.build_model()
	m.walk_pose(0.0, 0.0)
	m.seat_pose(1.0)
	return m


## Motosiklet sürücüsü: kasklı, gidona uzanmış.
static func rider(look_from: HumanModel = null, rng: RandomNumberGenerator = null) -> HumanModel:
	var m := seated(look_from, rng)
	m.ride = true
	var c := m.shirt_color.lerp(Color(0.1, 0.1, 0.12), 0.35)
	if m._kn:
		var att := BoneAttachment3D.new()
		att.bone_name = "head"
		m._skel.add_child(att)
		var hm := m._kn.find_child("head-mesh", true, false) as MeshInstance3D
		if hm:
			hm.visible = false  # iri kafa ve saç kaska sığmaz: yerine kask görünür
		m._helmet(att, Vector3(0.0, 0.165, 0.0), 0.2, 1.0, c)
		m._ride_bones()
	elif m._rig:
		for mi: MeshInstance3D in m._skel.find_children("*", "MeshInstance3D", true, false):  # saç ve şapka kaskın altında
			var part := String(mi.get_meta("parca", ""))
			if part.begins_with("sac_") or part.begins_with("sapka_"):
				mi.visible = false
			elif part == "" and mi.material_override is ShaderMaterial:
				var sm := mi.material_override as ShaderMaterial
				sm.set_shader_parameter("gizle", int(sm.get_shader_parameter("gizle")) | 0b110)
		m._helmet(m.head, Vector3(0.0, 0.145, -0.005), 0.158, -1.0, c)
		m._pose_rig(0.0)
	else:
		m.head.rotation.x = 0.1
		m._helmet(m.head, Vector3(0.0, 0.14, 0.0), 0.165, -1.0, c)
		for lg: Array in [[m.leg_l, m.knee_l, -1.0], [m.leg_r, m.knee_r, 1.0]]:
			(lg[0] as Node3D).rotation = Vector3(1.05, 0.0, float(lg[2]) * 0.3)
			(lg[1] as Node3D).rotation.x = -1.35
		for ar: Array in [[m.arm_l, m.elbow_l, -1.0], [m.arm_r, m.elbow_r, 1.0]]:
			(ar[0] as Node3D).rotation = Vector3(1.0, 0.0, float(ar[2]) * 0.18)
			(ar[1] as Node3D).rotation.x = 0.35
	return m


## Kask: küre ve koyu vizör. fwd: yüzün baktığı Z yönü.
func _helmet(parent: Node3D, pos: Vector3, r: float, fwd: float, c: Color) -> void:
	_part(parent, _mesh("sph", r, r * 2.05), pos, c)
	_part(parent, _mesh("sph", r * 0.93, r * 1.0), pos + Vector3(0.0, r * 0.12, fwd * r * 0.16), Color(0.05, 0.06, 0.08))
	_part(parent, _mesh("box", r * 1.1, r * 0.3, r * 0.5), pos + Vector3(0.0, -r * 0.68, fwd * r * 0.55), c.darkened(0.35))  # çenelik


## Bütün parçaları verilen uzaklıktan sonra çizmez ve gölge düşürmez (araç içindeki modeller).
func limit_range(r: float) -> void:
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mi.visibility_range_end == 0.0 or mi.visibility_range_end > r:
			mi.visibility_range_end = r
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Polis üniforması (araç içindeki memurlar için).
static func officer(rng: RandomNumberGenerator) -> HumanModel:
	var m := HumanModel.new()
	m.shirt_color = Color(0.12, 0.17, 0.38)
	m.pants_color = Color(0.07, 0.08, 0.13)
	m.skin_color = SKINS[rng.randi() % SKINS.size()]
	m.hair_style = HAIR_CAP
	m.cap_color = Color(0.06, 0.07, 0.12)
	m.long_sleeves = true
	m.kenney_id = ModelSet.OFFICER
	return m


func copy_look(o: HumanModel) -> void:
	shirt_color = o.shirt_color
	pants_color = o.pants_color
	skin_color = o.skin_color
	hair_color = o.hair_color
	shoe_color = o.shoe_color
	cap_color = o.cap_color
	hair_style = o.hair_style
	long_sleeves = o.long_sleeves
	build = o.build
	height = o.height
	kenney_id = o.kenney_id
	design = o.design


func get_look() -> Dictionary:
	return {"shirt": shirt_color, "pants": pants_color, "skin": skin_color, "hair": hair_color,
		"shoe": shoe_color, "cap": cap_color, "style": hair_style, "long": long_sleeves, "build": build, "height": height,
		"model": kenney_id, "design": design}
