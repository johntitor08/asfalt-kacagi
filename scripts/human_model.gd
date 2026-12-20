class_name HumanModel
extends Node3D
## İnsan görüntüsü (fiziksiz): kalça, gövde, boyun, yüzlü baş, saç, dizden bükülen bacaklar,
## dirsekten bükülen kollar, eller ve ayakkabılar. Ayak tabanı orijinde, yüz -Z yönüne bakar.
## Yayalar (Humanoid) bunu gövde olarak kullanır; araç sürücüleri ve yolcular doğrudan kullanır.
## Mesh ve materyaller renk/boyuta göre önbelleğe alınır, böylece yüzlerce parça az kaynakla çizilir.
## ModelSet.kenney açıksa görüntü hazır karakter modelinden (kenney_id) kurulur ve pozlar yerine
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
	"pick": "pick-up", "kick": "attack-kick-right"}
const DETAIL_RANGE := 45.0  # yüz ve el gibi küçük parçalar bu uzaklıktan sonra çizilmez

var shirt_color := Color(0.2, 0.4, 0.8)
var pants_color := Color(0.15, 0.15, 0.2)
var skin_color := Color(0.85, 0.65, 0.5)
var hair_color := Color(0.1, 0.07, 0.05)
var shoe_color := Color(0.08, 0.08, 0.08)
var cap_color := Color(0.2, 0.3, 0.7)
var hair_style := HAIR_SHORT
var long_sleeves := false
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
var _gun_q := Quaternion.IDENTITY
var _gun_q_set := false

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
	kenney_id = ModelSet.PEDS[rng.randi() % ModelSet.PEDS.size()]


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


## Hazır karakter modelini kurar. Bacak/kol düğümleri yalnızca uyumluluk için boş pivotlardır;
## elbow_r sağ kol kemiğine bağlıdır (eldeki silah onunla birlikte hareket eder).
func _build_kenney() -> void:
	if kenney_id == "":
		kenney_id = ModelSet.PEDS[absi(hash(shirt_color.to_html())) % ModelSet.PEDS.size()]
	_kn = ModelSet.scene(ModelSet.CHAR_DIR + kenney_id + ".glb").instantiate()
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


## Uzaktaki insanın animasyonu daha seyrek ilerletilir (geçen süre biriktirilir), gizli olanınki hiç.
func _process(delta: float) -> void:
	if not _kn:
		return
	_anim_acc += delta
	if _anim_acc < _anim_gap:
		return
	if not is_visible_in_tree():
		_anim_acc = 0.0
		return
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
	if not _kn and head:
		head.rotation.z = -l * 0.45


## Silahı sağ ele koyar ve karakterin baktığı yöne hizalar. Nişanda namlu düz ileri, taşırken
## ileri-aşağı eğik. Oturunca gizlenir.
func _place_gun(aim: bool, seated: bool) -> void:
	if not is_instance_valid(gun) or hand_r == null:
		return
	gun.visible = not seated and hold > 0
	if not gun.visible:
		return
	var q := Quaternion.IDENTITY
	if not aim:
		q = Quaternion(Vector3.RIGHT, -0.75 if hold == 2 else -0.6)  # yanda, namlu ileri-aşağı
	_gun_q = q if not _gun_q_set else _gun_q.slerp(q, 0.3)
	_gun_q_set = true
	# konum elden gelir; yön karakterin bakışına göre (ebeveynin ölçeği ve dönüşü geri alınır)
	gun.position = Vector3.ZERO
	gun.global_basis = global_transform.basis.orthonormalized() * Basis(_gun_q)


## Yürüme/koşma pozu. speed: m/sn; aiming: sağ kol ileri uzanır.
func walk_pose(phase: float, speed: float, aiming := false) -> void:
	if _kn:
		_want_speed = speed
		_want_aim = aiming
		_want_seat = 0.0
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
	if _kn or emote == "":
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
		"give", "pick":
			arm_r.rotation.x = 1.1 + sin(t * 6.0) * 0.3
		"play":
			arm_l.rotation = Vector3(0.9, 0.0, -0.5)
			elbow_l.rotation.x = 1.1
			arm_r.rotation = Vector3(0.45, 0.0, 0.0)
			elbow_r.rotation.x = 1.2 + sin(t * 9.0) * 0.2
		"kick":
			leg_r.rotation.x = 0.9


## Oturma pozuna k oranında (0..1) yaklaştırır. Mevcut pozun üstüne uygulanır.
## steer: direksiyonu tutan kolların dönüşü (-1..1).
func seat_pose(k: float, steer := 0.0) -> void:
	if _kn:
		_want_seat = maxf(k, 0.0)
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


func get_look() -> Dictionary:
	return {"shirt": shirt_color, "pants": pants_color, "skin": skin_color, "hair": hair_color,
		"shoe": shoe_color, "cap": cap_color, "style": hair_style, "long": long_sleeves, "build": build, "height": height,
		"model": kenney_id}
