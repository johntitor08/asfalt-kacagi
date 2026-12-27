class_name Vehicle
extends RigidBody3D
## Işın (raycast) süspansiyonlu arcade araç. Oyuncu, trafik ve polis aynı sınıfı kullanır;
## farkı, çocuk düğüm olarak takılan kontrolcüdür (throttle/steer_input/handbrake'i o yazar).
## Araç ileri yönü -Z'dir.

signal crashed(other: Node, impact: float)
signal destroyed
signal rider_thrown(other: Node, impact: float)  # motosiklet: sürücü düştü (çarpışma ya da geriye devrilme)

const REST := 0.45
const SPRING_K := 28000.0   # 1200 kg için; kütleyle ölçeklenir
const DAMP := 2400.0
const GRIP_RATE := 9.0
const BRAKE_FORCE := 9000.0

## Araç türleri. mass: kg, engine: motor kuvveti (oyuncu), max: azami hız (m/sn), len/wid: gövde,
## wr: teker yarıçapı, wx/wz: teker konumu, steer: en büyük direksiyon açısı, grip: yol tutuş,
## dur: hasar çarpanı (küçük = sağlam), pitch: motor sesi perdesi, ai: trafikteki hız çarpanı.
const TYPES := {
	"sedan": {"name": "Sedan", "upper": "SEDAN", "mass": 1200.0, "engine": 7800.0, "max": 47.0, "len": 4.4, "wid": 2.0, "wr": 0.36, "wx": 0.85, "wz": 1.35, "steer": 0.55, "grip": 1.5, "dur": 1.0, "pitch": 1.0, "ai": 1.0, "col": Vector4(1.95, 1.1, 4.4, 0.35)},
	"hatch": {"name": "Kompakt", "upper": "KOMPAKT", "mass": 950.0, "engine": 6400.0, "max": 42.0, "len": 3.8, "wid": 1.85, "wr": 0.33, "wx": 0.78, "wz": 1.15, "steer": 0.62, "grip": 1.55, "dur": 1.1, "pitch": 1.18, "ai": 1.0, "col": Vector4(1.8, 1.15, 3.8, 0.37)},
	"sport": {"name": "Spor araba", "upper": "SPOR ARABA", "mass": 1150.0, "engine": 11500.0, "max": 60.0, "len": 4.5, "wid": 2.05, "wr": 0.37, "wx": 0.9, "wz": 1.45, "steer": 0.52, "grip": 1.9, "dur": 1.25, "pitch": 1.32, "ai": 1.1, "col": Vector4(2.0, 0.85, 4.5, 0.25)},
	"taxi": {"name": "Taksi", "upper": "TAKSİ", "mass": 1250.0, "engine": 7400.0, "max": 45.0, "len": 4.4, "wid": 2.0, "wr": 0.36, "wx": 0.85, "wz": 1.35, "steer": 0.55, "grip": 1.5, "dur": 0.95, "pitch": 0.95, "ai": 1.05, "col": Vector4(1.95, 1.1, 4.4, 0.35)},
	"pickup": {"name": "Pikap", "upper": "PİKAP", "mass": 1700.0, "engine": 9800.0, "max": 43.0, "len": 5.0, "wid": 2.05, "wr": 0.42, "wx": 0.88, "wz": 1.65, "steer": 0.5, "grip": 1.42, "dur": 0.8, "pitch": 0.82, "ai": 0.95, "col": Vector4(2.0, 1.4, 5.0, 0.5)},
	"van": {"name": "Minibüs", "upper": "MİNİBÜS", "mass": 2100.0, "engine": 10800.0, "max": 37.0, "len": 5.2, "wid": 2.1, "wr": 0.38, "wx": 0.9, "wz": 1.8, "steer": 0.48, "grip": 1.38, "dur": 0.75, "pitch": 0.78, "ai": 0.85, "col": Vector4(2.05, 2.0, 5.2, 0.75)},
	"truck": {"name": "Kamyon", "upper": "KAMYON", "mass": 5200.0, "engine": 27000.0, "max": 31.0, "len": 7.6, "wid": 2.45, "wr": 0.5, "wx": 1.02, "wz": 0.0, "steer": 0.44, "grip": 1.32, "dur": 0.4, "pitch": 0.58, "ai": 0.75, "col": Vector4(2.45, 2.9, 7.6, 1.15)},
	# itfaiye (FireDept): TYPE_ORDER'da yok, ağda kamyon gibi görünür
	"itfaiye": {"name": "İtfaiye aracı", "upper": "İTFAİYE ARACI", "mass": 5600.0, "engine": 29000.0, "max": 36.0, "len": 7.4, "wid": 2.45, "wr": 0.48, "wx": 1.0, "wz": 0.0, "steer": 0.46, "grip": 1.4, "dur": 0.45, "pitch": 0.62, "ai": 0.8, "col": Vector4(2.45, 2.9, 7.4, 1.15)},
	# tır çekicisi (Haul): dorsesiz ya da arkasında Dorse ile; TYPE_ORDER'da yok, ağda kamyon gibi görünür
	"tir": {"name": "Tır", "upper": "TIR", "mass": 6200.0, "engine": 18000.0, "max": 31.0, "len": 6.0, "wid": 2.5, "wr": 0.5, "wx": 1.03, "wz": 0.0, "steer": 0.56, "grip": 1.45, "dur": 0.35, "pitch": 0.5, "ai": 0.75, "col": Vector4(2.45, 2.75, 2.5, 0.95)},
	# ödül arabası (Lunapark): TYPE_ORDER'da yok, ağda kompakt araç gibi görünür; tamponu kalın, az hasar alır
	"carpisan": {"name": "Çarpışan araba", "upper": "ÇARPIŞAN ARABA", "mass": 380.0, "engine": 2700.0, "max": 25.0, "len": 2.2, "wid": 1.5, "wr": 0.2, "wx": 0.52, "wz": 0.68, "steer": 0.7, "grip": 1.6, "dur": 0.35, "pitch": 1.7, "ai": 0.8, "col": Vector4(1.42, 0.72, 2.1, 0.02)},
	"moto": {"name": "Motosiklet", "upper": "MOTOSİKLET", "mass": 240.0, "engine": 2700.0, "max": 58.0, "len": 2.05, "wid": 0.78, "wr": 0.31, "wx": 0.2, "wz": 0.7, "steer": 0.5, "grip": 1.65, "dur": 0.75, "pitch": 1.5, "ai": 1.0, "col": Vector4(0.6, 0.9, 2.0, 0.05)},
	# tekneler (BoatRig): steer = dönüş hızı (rad/sn), grip = yana kaymayı kesme hızı, draft = su çekimi
	"motorboat": {"name": "Sürat teknesi", "upper": "SÜRAT TEKNESİ", "mass": 1400.0, "engine": 8300.0, "max": 31.0, "len": 6.2, "wid": 2.35, "wr": 0.3, "wx": 0.9, "wz": 2.0, "steer": 1.25, "grip": 1.5, "dur": 0.8, "pitch": 0.92, "ai": 1.0, "col": Vector4(2.2, 1.1, 6.1, -0.25), "draft": 0.4},
	"fisher": {"name": "Balıkçı teknesi", "upper": "BALIKÇI TEKNESİ", "mass": 4200.0, "engine": 9800.0, "max": 13.5, "len": 8.2, "wid": 3.0, "wr": 0.3, "wx": 1.2, "wz": 2.8, "steer": 0.75, "grip": 2.2, "dur": 0.4, "pitch": 0.5, "ai": 1.0, "col": Vector4(2.9, 1.5, 8.0, -0.25), "draft": 0.55},
	# helikopter (HeliRig): steer = dönüş hızı (rad/sn), grip = yana kaymayı kesme hızı
	"heli": {"name": "Helikopter", "upper": "HELİKOPTER", "mass": 1100.0, "engine": 9000.0, "max": 44.0, "len": 4.4, "wid": 2.4, "wr": 0.3, "wx": 0.9, "wz": 1.5, "steer": 1.35, "grip": 1.4, "dur": 1.25, "pitch": 1.0, "ai": 1.0, "col": Vector4(2.1, 2.6, 4.3, -0.2)},
	# deniz uçağı (PlaneRig): steer = dönüş hızı (rad/sn), grip = yana kaymayı kesme hızı; len ve wid şamandıralarınki
	"ucak": {"name": "Deniz uçağı", "upper": "DENİZ UÇAĞI", "mass": 1300.0, "engine": 7800.0, "max": 62.0, "len": 7.0, "wid": 3.3, "wr": 0.3, "wx": 0.9, "wz": 1.5, "steer": 0.85, "grip": 2.2, "dur": 1.2, "pitch": 1.0, "ai": 1.0, "col": Vector4(3.3, 0.6, 6.0, -1.72)},
}
const BOAT_TYPES := ["motorboat", "fisher"]  # TYPE_ORDER'da yoklar: trafik, ihracat ve ağ sırası değişmesin
const AIR_TYPES := ["heli", "ucak"]          # bunlar da TYPE_ORDER'da yok
const BIG_TYPES := ["truck", "itfaiye", "tir"]      # uzun gövdeli, yüksek kabinli araçlar
const TYPE_ORDER := ["sedan", "hatch", "sport", "taxi", "pickup", "van", "truck", "moto"]
const TAXI_YELLOW := Color(0.98, 0.76, 0.08)
const FIRE_RED := Color(0.78, 0.1, 0.05)

static var _fast: Array[Vehicle] = []
static var _fast_frame := -1

# Kurulum (add_child'dan önce ayarlanır)
var type := "sedan"
var spec: Dictionary = TYPES["sedan"]
var body_color := Color(0.8, 0.1, 0.1)
var is_police := false
var engine_force := 7500.0
var max_speed := 46.0
## Motor gücünün hızla azalma eğrisi: güç, azami hızın (1 - 1/power_curve) kadarına dek tamdır.
## Yapay zekâ 2.0 (yarı hızdan sonra azalır), oyuncu araçları 2.8 (azami hızın %64'üne dek tam).
var power_curve := 2.0
const PLAYER_ENGINE := 1.3  # oyuncu (ve yarış rakibi) araçlarında motor gücü çarpanı
const PLAYER_BRAKE := 1.6   # oyuncu (ve yarış rakibi) araçlarında fren gücü çarpanı
var brake_mult := 1.0
var damage_scale := 1.0
# Modifiye (Tuning): {"motor": 0-3, "fren": 0-3, "zirh": 0-3, "nitro": bool}; oyuncu ayarında uygulanır.
var mods := {}
const MOD_ENGINE := [1.0, 1.12, 1.25, 1.4]   # motor gücü
const MOD_TOP := [1.0, 1.04, 1.08, 1.12]     # azami hız
const MOD_BRAKE := [1.0, 1.15, 1.3, 1.45]    # fren gücü
const MOD_ARMOR := [1.0, 0.8, 0.65, 0.5]     # gelen hasar (çarpışma ve kurşun)
const NITRO_BURN := 3.0     # dolu tüp kaç saniye yeter
const NITRO_REFILL := 20.0  # boş tüp kaç saniyede dolar
const NITRO_PUSH := 1.9     # nitro açıkken motor gücü çarpanı
var armor := 1.0
## Patlak lastikler: bit i = i. teker (0-1 ön, çift indeks sol). Çivili şerit patlatır, Boya & tamir değiştirir.
## Patlak teker yere yakın durur, yolu az tutar ve sürtünür; azami hız düşer. "lastik" modu (patlamaz
## lastik) takılı araçta lastik patlamaz.
var flat_mask := 0
const FLAT_REST := 0.3      # patlak tekerin süspansiyon boyu (sağlam: REST)
const FLAT_GRIP := 0.5      # patlak tekerin yol tutuşu çarpanı
const FLAT_DRAG := 120.0    # patlak tekerin yuvarlanma direnci (N / (m/sn))
const FLAT_TOP := 0.13      # patlak teker başına azami hız kaybı
var _sparks: CPUParticles3D
var nitro := 1.0           # tüp (0..1)
var nitro_on := false      # oyuncu basılı tutuyor (PlayerController)
var nitro_active := false  # bu karede gerçekten yanıyor
var ai: Node = null
var trailer: Dorse = null    # tırın çektiği dorse (yoksa null)
var protected := false  # görev aracı: terk edilince temizlenmesin
## Online: başka bir oyuncunun aracı. Fiziği ve hasarı sahibinin bilgisayarındadır; burada kinematik
## durur, konumunu RemotePlayer yazar (add_child'dan önce ayarlanır).
var remote := false
var _lens := false          # far ve stop modelin camından yanar
var _lens_now := Vector2(-1, -1)
var _net_vel := Vector3.ZERO
var _net_brake := false
var _spins: Array[Node3D] = []  # tekerlerin yuvarlanan parçaları
var _roll := 0.0

# Motosiklet: dört ışın iki tekerin iki yanında durur; gövde _balance ile dik tutulur, yatma görüntüdedir.
const THROW_IMPACT := 7.0     # m/sn: yatay hız bundan çok değişirse sürücü düşer
const THROW_LANDING := 13.0   # m/sn: bu kadar sert düşüşte de
const WHEELIE_FLIP := 1.3     # rad: ön teker bundan çok kalkarsa geriye devrilir
const WHEELIE_POINT := 1.05   # rad: denge noktası; altında ön teker iner, üstünde devrilmeye gider
var moto: MotoRig
var boat: BoatRig            # tekne türlerinde; fiziği ve görüntüsü ondadır
var air: HeliRig             # helikopterde ve deniz uçağında (PlaneRig); uçuşu ve görüntüsü ondadır
var wheelie := 0.0            # ön tekerin kalkma açısı (rad)
var _wheelie_v := 0.0
var _drag_k := 1.0            # hafif araçta hava ve yuvarlanma direnci (kuvvetler kütleden bağımsız yazılı)

# Kontrol girdileri
var throttle := 0.0      # -1..1 (eksi: fren / geri vites)
var steer_input := 0.0   # -1 sol .. +1 sağ
var handbrake := false
var controls_enabled := true
## Oyuncunun direksiyon hassasiyeti (PlayerController yazar). 0: yapay zekânın kullandığı
## yumuşak tepki. 0'dan büyükse direksiyon daha çabuk döner ve merkeze döner, yüksek hızda
## daha çok açı kalır, lastikler daha iyi tutar ve sapma yardımı aracı dönüşe çabuk sokar.
var steer_sens := 0.0

# Durum
var health := 100.0
var min_health := 0.0     # can bunun altına inmez: Hurda Arenası'nda oyuncunun aracı patlamaz
var is_destroyed := false
var forward_speed := 0.0
var siren_on := false
var cannon: Node3D             # itfaiye aracının su topu (modelde "cannon"; yoksa null)
var grounded_wheels := 0

var engine_pitch := 1.0
var durability := 1.0   # hasar çarpanı (türden)
var wheel_pos: Array[Vector3] = []
var wheel_r := 0.36
var _spring_k := SPRING_K
var _damp := DAMP
var _brake := BRAKE_FORCE
var _rays: Array[RayCast3D] = []
var _wheels: Array[Node3D] = []
var _sensor: RayCast3D
var _steer := 0.0
var _prev_vel := Vector3.ZERO
var _flip_time := 0.0
var _siren_t := 0.0
var _light_red: StandardMaterial3D
var _light_blue: StandardMaterial3D
var _body_mat: StandardMaterial3D
var _brake_mat: StandardMaterial3D
var _head_mat: StandardMaterial3D
var _headlight: SpotLight3D
var _head_em := -1.0            # son yazılan far ve stop parlaklıkları
var _brake_em := -1.0
var _siren_light: OmniLight3D
var _smoke: CPUParticles3D

# Sürücü kapısı ve içerisi (CarModel kurar)
const DOOR_ANGLE := -1.15
var door: Node3D               # sürücü kapısının menteşesi
var seat_pos := Vector3.ZERO   # sürücü kalçası (yerel)
var seat2_pos := Vector3.ZERO  # yolcu kalçası (yerel)
var see_through := true        # camdan içerisi görünür mü
var roof_y := 1.0              # kabin tavanının iç yüksekliği (yerel)
var driver: HumanModel         # direksiyondaki insan (yoksa null)
var rider: HumanModel          # yolcu koltuğundaki insan (taksi yolcusu, polis)
var _steer_wheel: Node3D
var _door_open := 0.0
var _door_target := 0.0
var _door_hold := 0.0
var _pose_steer := 0.0
var _paint: Array = []         # hazır modelde boyanan parçalar (ModelSet)
var _model: Dictionary = {}


## Türü ve oyuncu/trafik sürüş değerlerini ayarlar (add_child'dan önce çağrılır).
func configure(t: String, for_ai := false) -> Vehicle:
	type = t if TYPES.has(t) else "sedan"
	spec = TYPES[type]
	tune(for_ai)
	if type == "taxi":
		body_color = TAXI_YELLOW
	elif type == "itfaiye":
		body_color = FIRE_RED
	return self


## Motor ve fren ayarı: trafik (yumuşak, düşük azami hız) ya da oyuncu (güçlü motor ve fren,
## tam azami hız). Çalınan
## trafik aracı ve polis aracı binilince oyuncu ayarına geçer (Game._take_control).
func tune(for_ai: bool) -> void:
	if is_police and not BOAT_TYPES.has(type):
		engine_force = 8800.0 * (1.0 if for_ai else PLAYER_ENGINE)
		max_speed = 50.0
	else:
		engine_force = float(spec.engine) * (0.68 if for_ai else PLAYER_ENGINE)
		max_speed = minf(float(spec.max) * 0.7, 32.0 * float(spec.ai)) if for_ai else float(spec.max)
	power_curve = 2.0 if for_ai else 2.8
	brake_mult = 1.0 if for_ai else PLAYER_BRAKE
	armor = 1.0
	if not for_ai:
		engine_force *= MOD_ENGINE[mod_level("motor")]
		max_speed *= MOD_TOP[mod_level("motor")]
		brake_mult *= MOD_BRAKE[mod_level("fren")]
		armor = MOD_ARMOR[mod_level("zirh")]


func mod_level(k: String) -> int:
	return clampi(int(mods.get(k, 0)), 0, 3)


func has_nitro() -> bool:
	return bool(mods.get("nitro", false))


func run_flat() -> bool:
	return bool(mods.get("lastik", false))


func flat_count() -> int:
	var n := 0
	for i in wheel_pos.size():
		if flat_mask & (1 << i):
			n += 1
	return n


## Verilen tekerleri patlatır (patlamaz lastikte hiçbirini). Yeni patlayan tekerlerin maskesini döndürür.
func puncture(mask: int) -> int:
	if run_flat() or is_destroyed:
		return 0
	mask &= (1 << wheel_pos.size()) - 1
	if type == "moto":  # iki ışın bir teker
		mask = (3 if mask & 3 else 0) | (12 if mask & 12 else 0)
	var fresh := mask & ~flat_mask
	if fresh == 0:
		return 0
	flat_mask |= fresh
	if _sparks == null:
		_sparks = CPUParticles3D.new()
		_sparks.amount = 24
		_sparks.lifetime = 0.35
		_sparks.local_coords = false
		_sparks.direction = Vector3(0, 0.6, 1)
		_sparks.spread = 35.0
		_sparks.initial_velocity_min = 2.5
		_sparks.initial_velocity_max = 6.0
		_sparks.gravity = Vector3(0, -9.8, 0)
		_sparks.scale_amount_min = 0.025
		_sparks.scale_amount_max = 0.05
		var m := SphereMesh.new()
		m.radius = 1.0
		m.height = 2.0
		m.radial_segments = 4
		m.rings = 2
		m.material = _glow(Color(1.0, 0.7, 0.25), 6.0)
		_sparks.mesh = m
		_sparks.emitting = false
		add_child(_sparks)
	return fresh


func repair_tires() -> void:
	flat_mask = 0
	if _sparks:
		_sparks.emitting = false


func type_name() -> String:
	return spec.name


func _ready() -> void:
	add_to_group("vehicles")
	# Katman 1 = dünya (yol, bina), katman 2 = araçlar
	collision_layer = 2
	collision_mask = 1 | 2
	spec = TYPES[type]
	mass = spec.mass
	var k := mass / 1200.0
	_spring_k = SPRING_K * k
	_damp = DAMP * k
	_brake = BRAKE_FORCE * k
	engine_pitch = spec.pitch
	durability = spec.dur
	_drag_k = 0.3 if type == "moto" else 1.0
	wheel_r = spec.wr
	var wx: float = spec.wx
	if BOAT_TYPES.has(type) or AIR_TYPES.has(type):
		pass
	elif type == "itfaiye":
		for z in [-2.4, 1.95]:
			wheel_pos.append(Vector3(-wx, -0.2, z))
			wheel_pos.append(Vector3(wx, -0.2, z))
	elif type == "tir":
		for z in [-1.85, 1.1, 2.25]:
			wheel_pos.append(Vector3(-wx, -0.2, z))
			wheel_pos.append(Vector3(wx, -0.2, z))
	elif type == "truck":
		for z in [-2.65, 1.55, 2.75]:
			wheel_pos.append(Vector3(-wx, -0.2, z))
			wheel_pos.append(Vector3(wx, -0.2, z))
	else:
		var wz: float = spec.wz
		for z in [-wz, wz]:
			wheel_pos.append(Vector3(-wx, -0.2, z))
			wheel_pos.append(Vector3(wx, -0.2, z))
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.25 if BIG_TYPES.has(type) else -0.4, 0.3 if type == "truck" else (-0.2 if type == "itfaiye" else (-0.1 if type == "tir" else 0.0)))
	angular_damp = 0.8
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 6
	var pm := PhysicsMaterial.new()
	pm.friction = 0.25
	pm.bounce = 0.05
	physics_material_override = pm
	body_entered.connect(_on_body_entered)
	_build()
	if not see_through:  # eklenmeden önce oturtulan sürücü kapalı kabinin tavanından çıkmasın
		set_driver(null)
		set_rider(null)
	if remote:
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true
		set_solid(false)


# ---------------------------------------------------------------- görsel

func _mat(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(c)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


func _add_box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	(boat.tilt if boat else (air.tilt if air else self)).add_child(mi)  # teknenin parçaları dalgada onunla sallanır
	return mi


## Lunapark'ın çarpışan arabası: açık, tek koltuklu; tavandan akım alan direği yolda takılı değildir.
func _build_bumper() -> Dictionary:
	var ground := -0.2 - (REST - ModelSet.REST_SINK) - wheel_r
	var n := LunaparkSite.spawn("carpisan")
	n.position.y = ground
	n.rotation.y = PI
	add_child(n)
	(n.find_child("anten", true, false) as Node3D).visible = false
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for k in mi.mesh.get_surface_count():
			if String(mi.mesh.surface_get_material(k).resource_name).begins_with("duvar"):
				mi.set_surface_override_material(k, _body_mat)
	var seat := Vector3(0.0, ground - 0.06 + 0.92, 0.46)
	return {"lights": {"hx": 0.34, "hy": ground + 0.52, "hz": -0.98, "by": ground + 0.5, "bz": 1.0}, "door": null, "seat": seat, "seat2": seat,
		"wheel": null, "see_through": true, "roof": ground + 1.0}


func _build() -> void:
	var cs: Vector4 = spec.col
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(cs.x, cs.y, cs.z)
	col.shape = shape
	col.position = Vector3(0, cs.w, 0)
	add_child(col)
	if type == "tir":  # kabin önde; arkada, dorsenin altına giren alçak şasi
		col.position.z = -1.7
		var low := CollisionShape3D.new()
		var ls := BoxShape3D.new()
		ls.size = Vector3(2.3, 0.6, 3.5)
		low.shape = ls
		low.position = Vector3(0, -0.28, 1.2)
		add_child(low)

	_body_mat = _mat(body_color, 0.35, 0.3)
	var model: Dictionary
	if type == "moto":
		moto = MotoRig.new()
		add_child(moto)
		model = moto.build(self)
	elif BOAT_TYPES.has(type):
		boat = BoatRig.new()
		add_child(boat)
		model = boat.build(self)
	elif AIR_TYPES.has(type):
		air = PlaneRig.new() if type == "ucak" else HeliRig.new()
		add_child(air)
		model = air.build(self)
	elif type == "carpisan":
		model = _build_bumper()
	else:
		model = ModelSet.build_car(self) if ModelSet.kenney or type == "tir" else CarModel.build(self, _body_mat)
	_model = model
	_paint = model.get("paint", [])
	var lights: Dictionary = model["lights"]
	door = model["door"]
	seat_pos = model["seat"]
	seat2_pos = model["seat2"]
	_steer_wheel = model["wheel"]
	see_through = model["see_through"]
	roof_y = model["roof"]
	if type == "taxi" and door != null:  # hazır taksi modelinin levhası ve damalı şeridi kendinde var
		_add_box(Vector3(0.95, 0.26, 0.34), Vector3(0, 1.19 + CarModel.DROP, 0.38), _glow(Color(1.0, 0.9, 0.55), 1.2))
		for side in [-1.0, 1.0]:
			var lb := Label3D.new()
			lb.text = "TAKSİ"
			lb.font_size = 28
			lb.pixel_size = 0.006
			lb.modulate = Color(0.1, 0.1, 0.1)
			lb.outline_size = 0
			lb.position = Vector3(0, 1.19 + CarModel.DROP, 0.38 + side * 0.175)
			lb.rotation.y = 0.0 if side > 0 else PI
			add_child(lb)
			for k in 10:
				var sq := CarModel._shared("dark") if k % 2 == 0 else CarModel._shared("white")
				var piece := CarModel.box(self, Vector3(0.02, 0.12, 0.32), Vector3(side * 0.985, 0.3 + CarModel.DROP, -1.6 + k * 0.34), sq, true)
				if side < 0.0 and piece.position.z > door.position.z + 0.05 and piece.position.z < door.position.z + 1.25:
					piece.reparent(door)  # kapının üstündeki kareler kapıyla birlikte açılsın

	_head_mat = _glow(Color(1.0, 0.97, 0.85), 2.0)
	var lamp := Vector3(0.45, 0.15, 0.05)
	var lamps: Dictionary = model.get("lamps", {})
	if moto or boat or air or type == "carpisan":
		pass  # lambaları MotoRig / BoatRig / HeliRig koyar; çarpışan arabanınki modelinde
	elif lamps.get("head", []).size() == 2:  # modelin kendi far ve stop camları parlar (kenney_car.gdshader)
		_lens = true
	else:
		_add_box(lamp, Vector3(-lights.hx, lights.hy, lights.hz), _head_mat)
		_add_box(lamp, Vector3(lights.hx, lights.hy, lights.hz), _head_mat)
	# Gece farı: iki far yerine tek bir geniş spot ışık (performans için)
	_headlight = SpotLight3D.new()
	_headlight.position = Vector3(0, lights.hy + 0.05, lights.hz - 0.1)
	_headlight.rotation.x = -0.1
	_headlight.spot_range = 38.0
	_headlight.spot_angle = 32.0
	_headlight.light_color = Color(1.0, 0.95, 0.85)
	_headlight.shadow_enabled = false
	_headlight.visible = false
	add_child(_headlight)
	_brake_mat = _glow(Color(0.9, 0.05, 0.05), 0.6)
	var bz: float = lights.bz
	if moto:
		moto.add_lamps(_head_mat, _brake_mat, _headlight)
	elif boat:
		boat.add_lamps(_head_mat, _brake_mat, _headlight)
	elif air:
		air.add_lamps(_head_mat, _brake_mat, _headlight)
	elif lamps.get("tail", []).size() == 2:
		_lens = true
	elif type != "carpisan":
		_add_box(lamp, Vector3(-lights.hx, lights.by, bz), _brake_mat)
		_add_box(lamp, Vector3(lights.hx, lights.by, bz), _brake_mat)

	cannon = find_child("cannon", true, false) as Node3D
	if is_police or type == "itfaiye":
		_light_red = _glow(Color(1.0, 0.1, 0.1), 0.2)
		_light_blue = _glow(Color(0.1, 0.3, 1.0) if is_police else Color(1.0, 0.25, 0.08), 0.2)
		if model.has("bar"):  # hazır modelin tepe lambasının üstüne yanıp sönen lambalar
			var bar: Vector3 = model["bar"]
			var bs: Vector3 = model["bar_size"]
			var half_w := bs.x * 0.5 + 0.01
			# kırmızı solda, mavi sağda; kutular modelin lambasını tam örter
			_add_box(Vector3(half_w, bs.y + 0.02, bs.z + 0.02), bar + Vector3(-half_w * 0.5, bs.y * 0.5, 0), _light_red)
			_add_box(Vector3(half_w, bs.y + 0.02, bs.z + 0.02), bar + Vector3(half_w * 0.5, bs.y * 0.5, 0), _light_blue)
		else:
			_add_box(Vector3(1.2, 0.08, 0.35), Vector3(0, 1.1 + CarModel.DROP, 0.38), _mat(Color(0.05, 0.05, 0.05)))
			_add_box(Vector3(0.5, 0.14, 0.3), Vector3(-0.3, 1.2 + CarModel.DROP, 0.38), _light_red)
			_add_box(Vector3(0.5, 0.14, 0.3), Vector3(0.3, 1.2 + CarModel.DROP, 0.38), _light_blue)
		_siren_light = OmniLight3D.new()
		_siren_light.position = Vector3(0, 1.6, 0.38)
		_siren_light.omni_range = 12.0
		_siren_light.shadow_enabled = false
		_siren_light.visible = false
		add_child(_siren_light)

	var tire := CylinderMesh.new()
	tire.top_radius = wheel_r
	tire.bottom_radius = wheel_r
	tire.height = 0.4 if type == "truck" else 0.3
	tire.material = CarModel._shared("tire")
	var rim := CylinderMesh.new()
	rim.top_radius = wheel_r * 0.62
	rim.bottom_radius = wheel_r * 0.62
	rim.height = tire.height + 0.02
	rim.radial_segments = 12
	rim.material = CarModel._shared("trim") if type == "truck" else CarModel._shared("rim")
	var hub := CylinderMesh.new()
	hub.top_radius = wheel_r * 0.2
	hub.bottom_radius = wheel_r * 0.2
	hub.height = tire.height + 0.05
	hub.radial_segments = 8
	hub.material = CarModel._shared("dark")
	for i in wheel_pos.size():
		var mount: Vector3 = wheel_pos[i]
		var ray := RayCast3D.new()
		ray.enabled = false  # yalnızca force_raycast_update ile atılır; açık kalsa motor her adımda bir kez daha atar
		ray.position = mount
		ray.target_position = Vector3(0, -(REST + wheel_r), 0)
		ray.add_exception(self)
		add_child(ray)
		_rays.append(ray)
		if moto:
			continue
		var pivot := Node3D.new()
		pivot.position = Vector3(mount.x * (1.1 if type != "truck" else 1.15), mount.y - REST, mount.z)
		add_child(pivot)
		_wheels.append(pivot)
		var spin := Node3D.new()  # yuvarlanma: yalnızca görüntü
		pivot.add_child(spin)
		_spins.append(spin)
		var kw: Dictionary = (model["wheels"] as Array)[i] if model.has("wheels") else {}
		if not kw.is_empty():  # hazır modelin tekerleği, modelin çamurluk boşluğunun altında
			pivot.position.x = kw.x
			pivot.position.z = kw.z
			var km := MeshInstance3D.new()
			km.mesh = kw.mesh
			km.transform = kw.xf
			spin.add_child(km)
			continue
		var wm := MeshInstance3D.new()
		wm.mesh = tire
		wm.rotation.z = PI * 0.5
		spin.add_child(wm)
		for m: Mesh in [rim, hub]:
			var rm := MeshInstance3D.new()
			rm.mesh = m
			rm.rotation.z = PI * 0.5
			rm.visibility_range_end = 80.0
			rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			spin.add_child(rm)

	if type == "carpisan":  # küçük tekerleri eteğin altında
		for w in _wheels:
			w.visible = false

	# Önündeki engeli algılayan sensör (yapay zekâ kullanır)
	_sensor = RayCast3D.new()
	_sensor.enabled = false
	_sensor.position = Vector3(0, 0.3, -len_half() - 0.1)
	_sensor.target_position = Vector3(0, 0, -12.0)
	_sensor.collision_mask = 1 | 2
	_sensor.add_exception(self)
	add_child(_sensor)

	_smoke = CPUParticles3D.new()
	_smoke.emitting = false
	_smoke.amount = 24
	_smoke.lifetime = 1.6
	_smoke.position = Vector3(0, 2.2 if BIG_TYPES.has(type) else 0.7, -len_half() + 0.7)
	if boat:  # motor kıçta
		_smoke.position = Vector3(0, 0.6, len_half() - 0.5)
	elif air:
		_smoke.position = Vector3(0, 1.4, 1.6)
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.7
	var smat := _mat(Color(0.25, 0.25, 0.25, 0.55), 1.0)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = smat
	_smoke.mesh = sm
	_smoke.direction = Vector3.UP
	_smoke.spread = 25.0
	_smoke.initial_velocity_min = 1.5
	_smoke.initial_velocity_max = 3.0
	_smoke.gravity = Vector3(0, 1.0, 0)
	_smoke.scale_amount_min = 0.6
	_smoke.scale_amount_max = 1.8
	add_child(_smoke)


func len_half() -> float:
	return float(spec.len) * 0.5


# ---------------------------------------------------------------- fizik

func _physics_process(delta: float) -> void:
	if remote:
		return
	if boat:
		boat.physics(delta)
		_smoke.emitting = health < 35.0 and boat.sunk < 0.4
		_prev_vel = linear_velocity
		return
	if air:
		air.physics(delta)
		_smoke.emitting = health < 35.0
		_prev_vel = linear_velocity
		return
	var b := global_transform.basis
	var up := b.y
	var fwd := -b.z
	var right := b.x
	forward_speed = linear_velocity.dot(fwd)
	var spd := linear_velocity.length()

	var active := controls_enabled and not is_destroyed
	var thr := throttle if active else 0.0
	var st := steer_input if active else 0.0
	if wheelie > 0.1:
		st *= 0.4  # ön teker havada: yalnızca ağırlık aktararak döner
	var hb := handbrake and active

	var sens := steer_sens
	if sens > 0.0:
		# Oyuncu: hızlı tepki; geri dönüşte (merkeze ya da ters yöne) daha da hızlı.
		var max_steer := lerpf(float(spec.steer), 0.16 + 0.04 * sens, clampf(absf(forward_speed) / 42.0, 0.0, 1.0))
		var target := -st * max_steer
		var back := absf(target) < absf(_steer) or target * _steer < 0.0
		_steer = move_toward(_steer, target, delta * (8.0 if back else 5.0) * sens)
	else:
		var max_steer := lerpf(float(spec.steer), 0.16, clampf(absf(forward_speed) / 38.0, 0.0, 1.0))
		_steer = move_toward(_steer, -st * max_steer, delta * 2.5)

	var drive := 0.0
	var brake_amt := 0.0
	if thr > 0.05:
		if forward_speed < -1.0:
			brake_amt = thr
		else:
			drive = thr
	elif thr < -0.05:
		if forward_speed > 1.0:
			brake_amt = -thr
		else:
			drive = thr * 0.45
	if not controls_enabled:
		brake_amt = 1.0
	nitro_active = nitro_on and active and has_nitro() and nitro > 0.0 and thr > 0.05
	if nitro_active:
		nitro = maxf(nitro - delta / NITRO_BURN, 0.0)
	elif has_nitro():
		nitro = minf(nitro + delta / NITRO_REFILL, 1.0)
	var top := max_speed * (1.25 if nitro_active else 1.0)
	if flat_mask != 0:
		top *= maxf(1.0 - FLAT_TOP * flat_count(), 0.4)
	var power := clampf((1.0 - absf(forward_speed) / top) * power_curve, 0.0, 1.0)
	if nitro_active:
		drive *= NITRO_PUSH
	if moto:
		_update_wheelie(delta, thr, active)
		_balance(up, fwd)
	var nw := wheel_pos.size()
	var mpw := mass / nw
	var spring_k := _spring_k * 4.0 / nw
	var damp := _damp * 4.0 / nw
	var grip: float = spec.grip * Weather.grip_mult()
	if sens > 0.0:
		grip *= 1.0 + 0.25 * minf(sens, 1.6)  # oyuncu: daha keskin viraj (tutuş sınırlı dönüş)

	grounded_wheels = 0
	for i in nw:
		var mount: Vector3 = wheel_pos[i]
		var ray := _rays[i]
		ray.force_raycast_update()
		var origin := ray.global_position
		var offset := origin - global_position
		var flat := flat_mask & (1 << i) != 0
		var rest := FLAT_REST if flat else REST
		var dist := rest
		var front := i < 2
		if ray.is_colliding():
			grounded_wheels += 1
			dist = maxf(origin.distance_to(ray.get_collision_point()) - wheel_r, 0.0)
			var vel := linear_velocity + angular_velocity.cross(offset)
			var spring := maxf((rest - dist) * spring_k - up.dot(vel) * damp, 0.0)
			apply_force(up * spring, offset)

			var wf := fwd
			var wr := right
			if front:
				wf = fwd.rotated(up, _steer)
				wr = right.rotated(up, _steer)
			var lat_v := vel.dot(wr)
			var lon_v := vel.dot(wf)
			var mu := grip
			var rear_lock := hb and not front
			if rear_lock:
				mu = 0.45 * Weather.grip_mult()
			if flat:
				mu *= FLAT_GRIP
			var limit := minf(spring, mpw * 9.8 * 2.5) * mu
			var f_lat := clampf(-lat_v * mpw * GRIP_RATE, -limit, limit)
			var f_lon := drive * engine_force / nw * power * (1.0 + 0.65 * trailer.mass / mass if trailer else 1.0)
			var brk := maxf(brake_amt, 1.0 if rear_lock else 0.0)
			if brk > 0.0:
				var bf := _brake * brake_mult / nw * brk * (1.0 - 0.3 * Weather.wet)
				f_lon -= clampf(lon_v * mpw * 10.0, -bf, bf)
			f_lon -= lon_v * (8.0 + (FLAT_DRAG if flat else 0.0)) * _drag_k
			# Kuvveti ağırlık merkezi yüksekliğinde uygula: virajda takla atmasın.
			apply_force(wr * f_lat + wf * f_lon, offset - up * 0.2)
		if moto:
			moto.susp[0 if front else 1] = dist + (0.06 if flat else 0.0)
			continue
		var w := _wheels[i]
		var wy := mount.y - dist - (0.08 if flat else 0.0)  # patlak lastik yere gömük görünür
		if absf(w.position.y - wy) > 0.002:
			w.position.y = wy
		if front and absf(w.rotation.y - _steer) > 0.002:
			w.rotation.y = _steer

	if sens > 0.0:
		_yaw_assist(sens, up, right, grip)

	apply_central_force(-linear_velocity * spd * 0.35 * _drag_k)
	if grounded_wheels > 0:
		apply_central_force(-up * spd * spd * 1.2 * _drag_k)

	if BIG_TYPES.has(type) or type == "van":
		apply_central_force(-linear_velocity * spd * 0.25)  # büyük gövde: daha çok hava direnci
	if up.y < 0.3:
		_flip_time += delta
	else:
		_flip_time = 0.0
	if _flip_time > 3.0 and spd < 3.0 and not is_destroyed:
		reset_upright()

	_smoke.emitting = health < 35.0
	if _sparks:
		var fw := -1
		for i in nw:
			if flat_mask & (1 << i):
				fw = i
				break
		_sparks.emitting = fw >= 0 and spd > 6.0 and grounded_wheels > 0 and not is_destroyed
		if fw >= 0:
			_sparks.position = wheel_pos[fw] + Vector3(0, -FLAT_REST - wheel_r + 0.25, 0)
	_prev_vel = linear_velocity


## Motosikleti dik tutar: gövdenin yana yatışını, bastığı zeminin eğimine (havada düşeye) çeker.
func _balance(up: Vector3, fwd: Vector3) -> void:
	var want := Vector3.ZERO
	for ray in _rays:
		if ray.is_colliding():
			want += ray.get_collision_normal()
	want = want.normalized() if want.length() > 0.5 else Vector3.UP
	var err := atan2(up.cross(want).dot(fwd), up.dot(want))
	var inv: Vector3 = get_inverse_inertia_tensor() * fwd
	apply_torque(fwd * (err * 90.0 - angular_velocity.dot(fwd) * 16.0) / maxf(inv.dot(fwd), 0.000001))


## Ön tekeri kaldırma (Shift + gaz): basılı tutunca kalkar, bırakınca iner. Denge noktasını geçip
## basılı tutmaya devam edersen geriye devrilir.
func _update_wheelie(delta: float, thr: float, active: bool) -> void:
	var rear_down := _rays[2].is_colliding() or _rays[3].is_colliding()
	var pull := active and nitro_on and thr > 0.3 and forward_speed > 4.0 and rear_down and is_instance_valid(driver) and not driver.is_queued_for_deletion()
	var acc := -5.0 * (1.0 - wheelie / WHEELIE_POINT)
	if pull:
		acc += 7.0
	if thr < -0.05 or not active or forward_speed < 2.5:
		acc -= 9.0
	_wheelie_v += (acc - _wheelie_v * 2.6) * delta
	wheelie += _wheelie_v * delta
	if wheelie <= 0.0:
		if _wheelie_v < -0.9 and forward_speed > 3.0:
			Sfx.play("crash_light", global_position, -14.0, 1.3, 6.0)
		wheelie = 0.0
		_wheelie_v = maxf(_wheelie_v, 0.0)
	elif wheelie > WHEELIE_FLIP:
		wheelie = 0.0
		_wheelie_v = 0.0
		rider_thrown.emit.call_deferred(null, maxf(forward_speed * 0.6, 6.0))


## Anlık hız. Kinematik (online) araçta fizik motorunun hızı yerine ağdan gelen hız kullanılır.
## Bu fizik adımında 2,5 m/sn'den hızlı giden araçlar. İnsanlar ve hayvanlar "bana çarpar mı?" diye bütün
## araçları tek tek taramasın diye liste adımda bir kez çıkarılır.
static func fast_ones(tree: SceneTree) -> Array[Vehicle]:
	var f := Engine.get_physics_frames()
	if f != _fast_frame:
		_fast_frame = f
		_fast.clear()
		for n in tree.get_nodes_in_group("vehicles"):
			var v := n as Vehicle
			if v and v.velocity_now().length_squared() >= 6.25:
				_fast.append(v)
	return _fast


func velocity_now() -> Vector3:
	return _net_vel if remote else linear_velocity


func steer_amount() -> float:
	return _steer / maxf(float(spec.steer), 0.1)


func braking() -> bool:
	if air:
		return false  # Boşluk tırmanıştır
	return _net_brake if remote else (throttle < -0.1 and forward_speed > 0.5) or handbrake


func set_solid(on: bool) -> void:
	var l := 2 if on else 0
	if collision_layer != l:
		collision_layer = l
		collision_mask = (1 | 2) if on else 0


## Online aracın görünen durumu: direksiyon, tekerler, stop, siren, duman, patlama (NetState sözlüğü).
func apply_net(s: Dictionary) -> void:
	var flags := int(s.flags)
	_net_vel = s.vel
	forward_speed = _net_vel.dot(-global_basis.z)
	_net_brake = flags & NetState.BRAKE != 0
	siren_on = flags & NetState.SIREN != 0
	health = float(s.health)
	_steer = float(s.steer) * float(spec.steer)
	if moto:
		wheelie = move_toward(wheelie, 0.75 if flags & NetState.WHEELIE != 0 else 0.0, 0.04)
		for i in _rays.size():
			_rays[i].force_raycast_update()
			if _rays[i].is_colliding():
				moto.susp[0 if i < 2 else 1] = maxf(_rays[i].global_position.distance_to(_rays[i].get_collision_point()) - wheel_r, 0.0)
	for i in _wheels.size():
		var ray := _rays[i]
		ray.force_raycast_update()
		var dist := REST
		if ray.is_colliding():
			dist = maxf(ray.global_position.distance_to(ray.get_collision_point()) - wheel_r, 0.0)
		_wheels[i].position.y = wheel_pos[i].y - dist
		if i < 2:
			_wheels[i].rotation.y = _steer
	_smoke.emitting = health < 35.0
	if flags & NetState.WRECK != 0 and not is_destroyed:
		_explode()


## Sapma yardımı (yalnızca oyuncu): gövdenin dönüş hızını, direksiyon açısının bisiklet
## modeline göre istediği değere doğru çeker; araç dönüşe gecikmeden girer, bırakınca
## sallanmadan düzelir. Tutuşun izin verdiğinden hızlı döndürmez, yan kayma büyüdükçe dönüşü
## artırmayı bırakır (savrulmasın), el freni basılıyken kapalıdır (drift serbest). Kazanç 3'te
## sınırlı: daha yükseği spor arabayı salındırıyor (--steer-test). Direksiyon bırakılınca dönüşü
## söndüren kazanç iki katına çıkar: araç o anda yana kaydığı için dört lastik de tutuş sınırında,
## ön ve arka birbirini götürüyor ve dönüşü yalnızca bu yardım kesiyor.
func _yaw_assist(sens: float, up: Vector3, right: Vector3, grip: float) -> void:
	if grounded_wheels < wheel_pos.size() - 1 or handbrake or absf(forward_speed) < 2.0:
		return
	var v := absf(forward_speed)
	var wb := absf(wheel_pos[wheel_pos.size() - 1].z - wheel_pos[0].z)
	var want := forward_speed * tan(_steer) / maxf(wb, 1.0)
	var cap := 9.8 * grip * 1.6 / v
	want = clampf(want, -cap, cap)
	var cur := angular_velocity.dot(up)
	var err := clampf(want - cur, -1.5, 1.5)
	var k := 3.0 * minf(sens, 1.0)
	if err * cur > 0.0 or absf(cur) < 0.05:
		var lat := absf(linear_velocity.dot(right))
		k *= clampf(1.0 - (lat - 2.5) / 4.0, 0.0, 1.0)
	else:
		k *= 2.0 - minf(absf(steer_input), 1.0)
	if k <= 0.0:
		return
	var inv: Vector3 = get_inverse_inertia_tensor() * up
	apply_torque(up * err * k / maxf(inv.dot(up), 0.000001))


func _process(delta: float) -> void:
	_update_cabin(delta)
	if absf(forward_speed) > 0.2:
		_roll = fposmod(_roll - forward_speed * delta / wheel_r, TAU)
		for i in _spins.size():
			if not (handbrake and i >= 2):  # el freni arka tekerleri kilitler
				_spins[i].rotation.x = _roll
	var n := DayNightCycle.night
	if _light_red:
		if siren_on:
			_siren_t += delta
			var ph := fmod(_siren_t * 4.0, 2.0) < 1.0
			_light_red.emission_energy_multiplier = 8.0 if ph else 0.2
			_light_blue.emission_energy_multiplier = 0.2 if ph else 8.0
			_siren_light.visible = n > 0.1
			_siren_light.light_color = Color(1.0, 0.15, 0.1) if ph else (Color(0.15, 0.35, 1.0) if is_police else Color(1.0, 0.8, 0.6))
			_siren_light.light_energy = 3.0 * n
		else:
			_light_red.emission_energy_multiplier = 0.2
			_light_blue.emission_energy_multiplier = 0.2
			_siren_light.visible = false
	var lights_on := n > 0.05 and not is_destroyed
	# Işıklar yalnızca değişince yazılır: her yazış malzemeyi ekran kartına yeniden gönderir.
	var head_em := 0.0 if is_destroyed else 2.0 + 6.0 * n
	var brake_em := 4.0 if braking() else lerpf(0.6, 1.6, n)
	if _headlight.visible != lights_on:
		_headlight.visible = lights_on
	if absf(head_em - _head_em) > 0.02:
		_head_em = head_em
		_head_mat.emission_energy_multiplier = head_em
		_headlight.light_energy = 4.0 * n
	if absf(brake_em - _brake_em) > 0.01:
		_brake_em = brake_em
		_brake_mat.emission_energy_multiplier = brake_em
	if _lens:
		var lens := Vector2(maxf(_head_em - 1.6, 0.0) * 0.5, _brake_em * (0.0 if is_destroyed else 1.0))
		if lens != _lens_now:
			_lens_now = lens
			for mi: MeshInstance3D in _paint:
				var sm := mi.material_override as ShaderMaterial
				if sm:
					sm.set_shader_parameter("head_em", lens.x)
					sm.set_shader_parameter("tail_em", lens.y)


# ---------------------------------------------------------------- kapı, sürücü, yolcu

## Sürücü kapısını açar; hold saniye sonra kendiliğinden kapanır (0: açık kalır).
func open_door(hold := 0.8) -> void:
	if door == null:
		return
	if _door_open < 0.05:
		Sfx.play("door", global_position, -12.0, 1.25, 4.0)
	_door_target = 1.0
	_door_hold = hold


func close_door() -> void:
	_door_target = 0.0
	_door_hold = 0.0


func door_amount() -> float:
	return _door_open


## Koltuktaki insanın ayak tabanı orijininin yerel konumu (oturma pozunda kalça koltuğa gelir).
func seat_local(passenger := false) -> Vector3:
	if boat:
		return boat.feet(passenger)
	if air:
		return air.feet(passenger)
	if moto and ModelSet.small_people():  # hazır karakterin bacakları kısa: kalçası yerden 0.45 m'de
		return (seat2_pos if passenger else seat_pos) - Vector3(0, 0.45, 0)
	return (seat2_pos if passenger else seat_pos) - Vector3(0, 0.92, 0)


func seat_global(passenger := false) -> Vector3:
	return global_transform * seat_local(passenger)


## Sürücü kapısının dışında, kapının yanında duran birinin yerel konumu (zemin hizası hesaplanmaz).
func door_outside_local() -> Vector3:
	if door == null:  # hazır modelde kapı açılmaz; karakter gövdenin yanından çıkar
		return Vector3(-float(spec.wid) * 0.5 - 0.6, 0.0, seat_pos.z - 0.15)
	return Vector3(door.position.x - 0.75, 0.0, seat_pos.z - 0.15)


## Direksiyona görünümü verilen insanı oturtur (null: sürücü yok).
func set_driver(look: HumanModel, rng: RandomNumberGenerator = null) -> void:
	if is_instance_valid(driver):
		driver.queue_free()
	driver = null
	if (look == null and rng == null) or not see_through or is_destroyed:
		return
	driver = _seat_model(look, rng, false)


func set_rider(look: HumanModel, rng: RandomNumberGenerator = null) -> void:
	if is_instance_valid(rider):
		rider.queue_free()
	rider = null
	if (look == null and rng == null) or not see_through or is_destroyed:
		return
	rider = _seat_model(look, rng, true)


## Polis aracındaki memurlar (n: 0, 1 ya da 2).
func seat_officers(n: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = get_instance_id() + n
	var lk := HumanModel.officer(r)
	set_driver(lk if n >= 1 else null)
	lk.skin_color = HumanModel.SKINS[r.randi() % HumanModel.SKINS.size()]
	set_rider(lk if n >= 2 else null)
	lk.free()


func _seat_model(look: HumanModel, rng: RandomNumberGenerator, passenger: bool) -> HumanModel:
	if boat:
		return boat.make_crew(look, rng, passenger)
	if air:
		return air.make_crew(look, rng, passenger)
	if moto:
		var r := HumanModel.rider(look, rng)
		r.position = seat_local(passenger) - Vector3(0, moto.position.y, 0)
		moto.add_child(r)
		return r
	var m := HumanModel.seated(look, rng)
	m.leg_l.visible = false  # bacaklar gövdenin içinde kalır
	m.leg_r.visible = false
	m.limit_range(55.0)
	m.position = seat_local(passenger)
	add_child(m)
	return m


func _update_cabin(delta: float) -> void:
	if door:
		if _door_hold > 0.0:
			_door_hold -= delta
			if _door_hold <= 0.0:
				_door_target = 0.0
		var prev := _door_open
		_door_open = move_toward(_door_open, _door_target, delta * (4.0 if _door_target > 0.5 else 3.2))
		if _door_open != prev:
			door.rotation.y = DOOR_ANGLE * ease(_door_open, 0.6)
			if _door_open <= 0.0 and prev > 0.0:
				Sfx.play("door", global_position, -4.0, randf_range(0.95, 1.05), 4.0)
	var st := _steer / maxf(float(spec.steer), 0.1)
	if _steer_wheel:
		_steer_wheel.rotation.y = -st * 2.2
	if moto == null and boat == null and air == null and is_instance_valid(driver) and absf(st - _pose_steer) > 0.04:
		_pose_steer = st
		driver.walk_pose(0.0, 0.0)
		driver.seat_pose(1.0, st)


## Öndeki engele uzaklık (yoksa INF).
func obstacle_distance() -> float:
	_sensor.force_raycast_update()
	if _sensor.is_colliding():
		return _sensor.global_position.distance_to(_sensor.get_collision_point())
	return INF


## Önündeki (12 m içindeki) araç; duvar ya da boşluksa null.
func obstacle_car() -> Vehicle:
	_sensor.force_raycast_update()
	if _sensor.is_colliding():
		return _sensor.get_collider() as Vehicle
	return null


func reset_upright() -> void:
	if air and not air.landed:
		return
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.1:
		fwd = Vector3.FORWARD
	place(Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), global_position + Vector3.UP * 1.5))


func place(t: Transform3D) -> void:
	if trailer:
		trailer.carry_to(t)
	global_transform = t
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_vel = Vector3.ZERO
	_flip_time = 0.0
	if is_inside_tree():
		reset_physics_interpolation()


# ---------------------------------------------------------------- hasar

func _on_body_entered(other: Node) -> void:
	if remote:
		return
	var diff := _prev_vel - linear_velocity
	var dv := diff.length()
	if dv < 2.0:
		return
	if moto and is_instance_valid(driver) and (Vector2(diff.x, diff.z).length() > THROW_IMPACT or absf(diff.y) > THROW_LANDING):
		rider_thrown.emit.call_deferred(other, dv)
	take_damage(maxf(dv - 4.0, 0.0) * 2.2 * damage_scale * durability)
	crashed.emit(other, dv)


func repair_and_paint(c: Color) -> void:
	if is_destroyed:
		return
	health = 100.0
	repair_tires()
	body_color = c
	_body_mat.albedo_color = c
	if air:
		air.paint(c)
	ModelSet.set_paint(_paint, c)


func take_damage(amount: float) -> void:
	if is_destroyed or amount <= 0.0 or remote:
		return
	health = maxf(health - amount * armor, min_health)
	if health <= 0.0:
		health = 0.0
		_explode()


## Suya batan araba: ateş almadan hurdaya döner.
func sink() -> void:
	if is_destroyed or remote:
		return
	health = 0.0
	is_destroyed = true
	set_driver(null)
	set_rider(null)
	siren_on = false
	linear_damp = 2.5
	angular_damp = 4.0
	destroyed.emit()


func _explode() -> void:
	is_destroyed = true
	set_driver(null)
	set_rider(null)
	Sfx.play("explosion", global_position, 6.0, randf_range(0.9, 1.05), 25.0)
	siren_on = false
	_body_mat.albedo_color = Color(0.07, 0.07, 0.07)
	_body_mat.metallic = 0.0
	ModelSet.set_burnt(_paint)
	if air:
		air.burn()
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 10.0
	light.omni_range = 18.0
	light.position = Vector3(0, 1.5, 0)
	add_child(light)
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	var fm := _glow(Color(1.0, 0.5, 0.1), 6.0)
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.material = fm
	ball.mesh = sm
	ball.position = Vector3(0, 1.0, 0)
	add_child(ball)
	if is_inside_tree():
		Combat.fireball(get_parent(), global_position + Vector3.UP * 0.8)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(light, "light_energy", 0.0, 1.2)
	tw.tween_property(ball, "scale", Vector3.ONE * 2.6, 0.16)
	tw.tween_property(fm, "albedo_color:a", 0.0, 0.3)
	tw.chain().tween_callback(ball.queue_free)
	if remote:
		return
	apply_central_impulse(Vector3.UP * mass * 5.0)
	apply_torque_impulse(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * mass * 2.0)
	destroyed.emit()
