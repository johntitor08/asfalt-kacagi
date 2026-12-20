class_name Gunsmith
extends Node3D
## Karçam'ın silah ustası: elindeki silahı +5'e kadar güçlendirir (her seviye %10 hasar). Yüksek seviyelerde
## iş tutmayabilir; o zaman yalnızca para gider, silah olduğu gibi kalır.

const COLOR := Color(1.0, 0.6, 0.25)
const MAX := 5
const COST := [400, 800, 1500, 2600, 4500]
const CHANCE := [1.0, 0.85, 0.7, 0.55, 0.4]
const STEP := 0.1
const WORK := 1.4
const SPOT := Vector3(48.0 * City.BLOCK - 9.0, City.CURB_H, 5.5 * City.BLOCK)
const FIRE := Color(1.0, 0.4, 0.1)
const WOOD := Color(0.4, 0.27, 0.17)
const STEEL := Color(0.3, 0.32, 0.35)
## Tezgâh: [boyut, yer, renk] - örs, çekiç, ocak, karlı sundurma
const PARTS := [
	[Vector3(0.5, 0.6, 0.5), Vector3(-1.2, 0.3, 1.9), Color(0.36, 0.24, 0.15)], [Vector3(0.36, 0.28, 0.9), Vector3(-1.2, 0.74, 1.9), STEEL],
	[Vector3(0.24, 0.14, 0.4), Vector3(-1.2, 0.82, 2.5), STEEL], [Vector3(1.0, 0.9, 1.2), Vector3(-1.3, 0.45, -2.0), Color(0.4, 0.2, 0.16)],
	[Vector3(0.7, 0.1, 0.9), Vector3(-1.3, 0.92, -2.0), FIRE], [Vector3(0.1, 2.6, 0.1), Vector3(-0.2, 1.3, -3.0), WOOD],
	[Vector3(0.1, 2.6, 0.1), Vector3(-0.2, 1.3, 3.0), WOOD], [Vector3(2.4, 0.1, 6.6), Vector3(-1.0, 2.65, 0), Color(0.93, 0.95, 0.98)],
]

var game: Game
var poyraz: Poyraz
var marker: WorldMarker
var prompt := ""
var levels: Array[int] = [0, 0, 0]
var work_t := 0.0
var _weapon := 0
var _hit_t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	marker = WorldMarker.new()
	marker.color = COLOR
	marker.height = 6.0
	marker.radius = 0.7
	marker.label_size = 0.016
	marker.label = "SİLAH USTASI"
	marker.position = SPOT
	add_child(marker)
	for p: Array in PARTS:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = p[2]
		if p[2] == FIRE:
			m.emission_enabled = true
			m.emission = FIRE
			m.emission_energy_multiplier = 2.0
		bm.material = m
		mi.mesh = bm
		mi.position = SPOT + p[1]
		mi.visibility_range_end = 220.0
		add_child(mi)


func mult(weapon: int) -> float:
	return 1.0 + STEP * levels[weapon]


## HUD'da silah adının yanındaki ek: " +3".
func tag(weapon: int) -> String:
	return " +%d" % levels[weapon] if levels[weapon] > 0 else ""


func _physics_process(delta: float) -> void:
	prompt = ""
	if work_t > 0.0:
		_hit_t -= delta
		if _hit_t <= 0.0:
			_hit_t = 0.42
			Sfx.play("ball", SPOT, 2.0, 1.5, 8.0)
		work_t -= delta
		if work_t <= 0.0:
			finish(_rng.randf())
		return
	if poyraz.on_foot_near(marker.global_position, 2.6) == null:
		return
	if not game.arsenal.armed():
		prompt = "Silah ustası: güçlendirilecek silahı eline al"
		return
	var i := game.arsenal.current
	var nm := String(Arsenal.W[i].title)
	var l := levels[i]
	if l >= MAX:
		prompt = "%s en üst seviyede (+%d)" % [nm, MAX]
		return
	prompt = "E: %s +%d yap (%s, şans %%%d)" % [nm, l + 1, Economy.fmt(COST[l]), roundi(float(CHANCE[l]) * 100.0)]
	if not poyraz.pressed():
		return
	if game.wanted.stars > 0:
		game.hud.show_message("Usta, peşinde polis varken çalışmaz.")
	elif poyraz.pay(COST[l]):
		_weapon = i
		work_t = WORK
		_hit_t = 0.0


func finish(roll: float) -> void:
	work_t = 0.0
	var nm := String(Arsenal.W[_weapon].title)
	if roll < float(CHANCE[levels[_weapon]]):
		levels[_weapon] += 1
		game.stats["usta"] = int(game.stats.get("usta", 0)) + 1
		Sfx.play("mission_pass", Vector3.INF, -6.0, 1.2)
		game.hud.show_message("%s artık +%d: hasarı %%%d arttı." % [nm, levels[_weapon], roundi(STEP * 100.0) * levels[_weapon]])
	else:
		Sfx.play("mission_fail", Vector3.INF, -8.0)
		game.hud.show_message("Olmadı. Silahın sağlam, ama para gitti.")
	print("[usta] %s +%d" % [nm, levels[_weapon]])


func reset() -> void:
	levels.assign([0, 0, 0])
	work_t = 0.0
