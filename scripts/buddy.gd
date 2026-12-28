class_name Buddy
extends Node
## Kafadar: sokaktan birini arabana al. Yayanın yanında yavaşlayıp E'ye basınca biner (tanımadığı arabaya binmeyen
## de çıkar). Kimi bir yere gitmek ister, kimi gaz ister; keyfi sürüşüne göre artıp azalır. Yolda konuşur, varınca
## (motosiklette arkana oturur; camı opak arabada içeride görünmez)
## yakıt parasını verir. Keyfi biterse ilk duruşta iner. Taksi işinden farkı: her araçla olur, süre ve seri yoktur.

const COLOR := Color(0.55, 0.9, 1.0)
const RANGE := 8.0
const DROP_R := 10.0
const TYPES := ["sakin", "gaz", "geveze"]
const REFUSE := 0.2
const HELLO := {
	"sakin": ["\"Sağ ol! %s bırakır mısın? Yavaş gidelim.\"", "\"Ayaklarıma kara sular indi. %s gidiyorum.\""],
	"geveze": ["\"Oo, güzel araba! %s kadar gidelim, yolda anlatırım.\"", "\"Tam zamanında! %s lütfen. Dün ne oldu biliyor musun?\""],
	"gaz": ["\"Bas gaza, şu arabanın kaç yaptığını görelim!\"", "\"Bir yere gitmiyorum. Beni eğlendir!\""],
}
const NO := ["\"Tanımadığım birinin arabasına binmem.\"", "\"Annem yabancı arabasına binme derdi.\"", "\"Yürümek sağlıktır, sen devam et.\""]
const CHAT := ["\"Şu köşedeki simitçi eskiden kuzenimindi.\"", "\"Kızıltepe'de ejderha var diyorlar. İnanır mısın?\"", "\"Geçen hafta biri bankayı soymuş, duydun mu?\"",
	"\"Radyoyu açsana, bu şehir müziksiz çekilmez.\"", "\"Karçam'da kar varmış, bir gün gidelim.\"", "\"Bu yolda hep trafik olur.\"", "\"Benim de arabam vardı, denize uçtu.\"",
	"\"Bir kedi gördüm, sabahtan beri onu düşünüyorum.\""]
const SAY := {
	"hiz_gaz": ["\"İşte bu! Daha hızlı!\"", "\"Uçuyoruz!\""],
	"hiz": ["\"Yavaş, yavaş! Acelem yok!\"", "\"Kemerim nerede benim?\""],
	"drift_gaz": ["\"Yana yana! Bir daha!\"", "\"Lastiklere yazık ama devam!\""],
	"drift": ["\"Midem kalktı...\"", "\"Araba yan gidiyor, farkında mısın?\""],
	"carp_gaz": ["\"Ha ha, bir şey olmaz!\"", "\"Kaportacı sevinsin!\""],
	"carp": ["\"Önüne baksana!\"", "\"Ehliyetin var mı senin?\""],
	"polis_gaz": ["\"Polis mi? Atlat şunları!\""],
	"polis": ["\"Polis bizi mi kovalıyor? İndir beni!\""],
	"ucus_gaz": ["\"Yer yok altımızda!\""],
	"ucus": ["\"Anneee!\""],
}

var game: Game
var prompt := ""
var state := ""               # "" / geliyor / icinde
var kind := ""
var joy := 50.0
var active := false           # HUD: iş satırı
var objective := ""
var time_left := -1.0
var has_target := false
var target_pos := Vector3.INF
var dest_name := ""
var done := false             # gaz isteyen doydu
var ped: Pedestrian           # arabaya yürüyen
var beacon: WorldMarker
var _car: Vehicle
var _look := 0
var _t := 0.0
var _cd := 0.0
var _scan := 0.0
var _near: Pedestrian
var _dist := 0.0
var _say_cd := 0.0
var _chat_t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	beacon = WorldMarker.new()
	beacon.color = COLOR
	beacon.height = 80.0
	beacon.radius = 1.5
	beacon.ring = true
	beacon.visible = false
	add_child(beacon)


func busy() -> bool:
	return state != ""


func offering() -> bool:
	return prompt != ""


func _physics_process(delta: float) -> void:
	_cd = maxf(_cd - delta, 0.0)
	_say_cd = maxf(_say_cd - delta, 0.0)
	prompt = ""
	match state:
		"":
			_look_around(delta)
		"geliyor":
			_boarding(delta)
		"icinde":
			_ride(delta)
	active = state != "" and game.game_state == "play"
	has_target = state == "icinde" and target_pos != Vector3.INF
	beacon.visible = has_target
	if has_target:
		beacon.global_position = target_pos


# ---------------------------------------------------------------- çağırma

## Bu araca biri alınabilir mi?
func fits(car: Vehicle) -> bool:
	return is_instance_valid(car) and not car.is_destroyed and car.boat == null and car.air == null and not car.is_police \
		and not car.type in ["itfaiye", "tir", "carpisan"] and not is_instance_valid(car.rider)


## Başka işin yolcusu ya da kuralı var: kimse alınmaz, içerideki iner.
func _other_job() -> bool:
	return game.story.active or game.heist.active or game.derby.active or game.fire.active or game.club.active or game.haul.active or game.prison.active or game.football.active or game.lunapark.active or game.poyraz.storm.active or game.taxi.carrying


func _look_around(delta: float) -> void:
	var car := game.player
	if game.game_state != "play" or _cd > 0.0 or not fits(car) or car.linear_velocity.length() > 3.0 or _other_job() \
			or (is_instance_valid(game.taxi.passenger) and game.taxi.passenger.global_position.distance_to(car.global_position) < 14.0) \
			or game.derby.prompt != "" or game.heist.prompt != "" or game.story.prompt != "" or game.fire.prompt != "" or game.haul.prompt != "" or game.prison.prompt != "":
		_near = null
		return
	_scan -= delta
	if _scan <= 0.0 or not is_instance_valid(_near):
		_scan = 0.2
		_near = _nearest(car)
	if _near == null:
		return
	prompt = "E: \"Atla, gidelim!\""
	if Input.is_action_just_pressed("talk"):
		invite(_near)


func _nearest(car: Vehicle) -> Pedestrian:
	var best: Pedestrian = null
	var bd := RANGE
	for p in game.peds.peds:
		if not is_instance_valid(p) or p.is_down or p.is_destroyed or p.posted or p.fighter != null or p.thief_run or p.hailing or p._flee_t > 0.0 or p.has_meta("binmez"):
			continue
		var d := p.global_position.distance_to(car.global_position)
		if d < bd:
			bd = d
			best = p
	return best


static func kind_of(look: int) -> String:
	return TYPES[absi(look / 17) % 3]


func refuses(p: Pedestrian) -> bool:
	var k := REFUSE - (0.03 * game.life.level("karizma") if game.life.started else 0.0)
	return p.has_meta("dovuldu") or p.has_meta("yumruk") or absi(p.look_seed / 13) % 100 < int(k * 100.0)


## Yayayı çağırır. false: binmek istemedi.
func invite(p: Pedestrian) -> bool:
	var car := game.player
	_cd = 1.0
	_near = null
	if game.wanted.stars > 0:
		game.hud.show_message("Peşinde polis varken kimse arabana binmez.")
		return false
	if refuses(p):
		p.set_meta("binmez", true)
		game.hud.show_message(NO[_rng.randi() % NO.size()])
		return false
	ped = p
	_car = car
	_look = p.look_seed
	kind = kind_of(_look)
	state = "geliyor"
	_t = 0.0
	joy = 50.0
	done = false
	target_pos = Vector3.INF
	game.peds.peds.erase(p)  # yürürken silinmesin
	p.pause_t = 0.0
	p.set_emote("")
	objective = "Biniyor..."
	Sfx.play("horn", car.global_position, -12.0, 1.1, 5.0)
	return true


func _boarding(delta: float) -> void:
	_t += delta
	var car := _car
	if not is_instance_valid(ped) or ped.is_down or ped.is_destroyed or car != game.player or not is_instance_valid(car) or not fits(car) or _t > 12.0 \
			or ped.global_position.distance_to(car.global_position) > RANGE + 8.0 or _other_job():
		_let_go()
		return
	if car.linear_velocity.length() > 3.0:
		ped.walk_to = ped.global_position
		return
	var here := car.global_transform.affine_inverse() * ped.global_position
	var side := game.taxi._door_point(car, 1.0 if here.x >= 0.0 else -1.0)
	ped.walk_to = Vector3(side.x, ped.global_position.y, side.z)
	if ped.arrived or (_t > 5.0 and ped.global_position.distance_to(car.global_position) < 4.5):
		_board()


func _let_go() -> void:
	if is_instance_valid(ped):
		game.peds.adopt(ped)
	ped = null
	_end()


func _board() -> void:
	_car.set_rider(ped._visual)
	ped.queue_free()
	ped = null
	state = "icinde"
	_t = 0.0
	_chat_t = 14.0
	if _car.moto == null:
		Sfx.play("door", _car.global_position, -4.0, randf_range(0.95, 1.05), 4.0)
	Sfx.play("checkpoint", Vector3.INF, -5.0, 1.2)
	if not _car.crashed.is_connected(_on_crash):
		_car.crashed.connect(_on_crash)
	var line: String = HELLO[kind][_rng.randi() % HELLO[kind].size()]
	if kind != "gaz":
		_pick_place()
		line = line % TaxiJob.dative(dest_name)
	game.hud.show_message(line)
	_say_cd = 5.0
	print("[kafadar] bindi: %s %s" % [kind, dest_name if kind != "gaz" else ""])


func _pick_place() -> void:
	var from := _car.global_position
	var lm := []
	for l: Array in game.city.landmarks:
		var d: float = (l[0] as Vector3).distance_to(from)
		if d > 200.0 and d < 700.0:
			lm.append(l)
	if not lm.is_empty() and _rng.randf() < 0.5:
		var l: Array = lm[_rng.randi() % lm.size()]
		target_pos = game.taxi._sidewalk_near(l[0], 0.0, 70.0)
		dest_name = l[1]
	else:
		target_pos = game.taxi._sidewalk_near(from, 200.0, 600.0)
		dest_name = game.city.district_name(game.city.district_at(target_pos))
	_dist = from.distance_to(target_pos)


# ---------------------------------------------------------------- yolculuk

func _ride(delta: float) -> void:
	var car := _car
	if not is_instance_valid(car):  # garaja kondu ya da silindi: yanında iner
		var me := game.current_target()
		if is_instance_valid(me) and game.game_state == "play":
			game.peds.spawn_walking(me.global_position + Vector3(1.4, 0.1, 0.8), _look)
		_end()
		return
	if car.is_destroyed:
		game.peds.spawn_fleeing(game.taxi._door_point(car, 1.0) + car.global_basis.x * 1.5, car.global_position)
		_end()
		return
	if car.see_through and not is_instance_valid(car.rider):  # yerine başkası oturdu (camı opak araçta içerisi görünmez)
		_end()
		return
	if game.game_state != "play":
		return
	if car != game.player:
		objective = "Yolcun arabada bekliyor"
		var me := game.current_target()
		if is_instance_valid(me) and me.global_position.distance_to(car.global_position) > 28.0:
			_get_out("Yolcun beklemekten sıkılıp indi.")
		return
	_t += delta
	var speed := car.linear_velocity.length()
	if _other_job():
		if speed < 6.0:
			_get_out("\"Senin işin çıktı, ben ineyim.\"")
		return
	_feel(car, speed, delta)
	var mood := "keyfi %d" % roundi(joy)
	if joy <= 0.0:
		objective = "Yolcun inmek istiyor: dur"
		if speed < 3.0:
			_get_out("\"Bir daha asla!\"  Yolcu kapıyı çarpıp gitti.")
		return
	if kind == "gaz":
		if done:
			objective = "Yolcun mutlu: durunca iner"
			if speed < 2.0 and _t > 3.0:
				_get_out("\"Harikasın! Yine karşılaşalım.\"")
			return
		objective = "Yolcunu eğlendir: hız, drift, uçuş  ·  %s" % mood
		if joy >= 99.5:
			done = true
			_t = 0.0
			_pay(180 + _rng.randi_range(0, 60))
			return
	else:
		objective = "Yolcun: %s  ·  %s" % [dest_name, mood]
		if Vector2(car.global_position.x - target_pos.x, car.global_position.z - target_pos.z).length() < DROP_R and speed < 3.0:
			_pay(30 + int(_dist * 0.2) + int(joy))
			_get_out("")
			return
	_chat_t -= delta
	if _chat_t <= 0.0:
		_chat_t = _rng.randf_range(16.0, 26.0) * (0.6 if kind == "geveze" else 1.0)
		if kind != "sakin":
			_say_line(CHAT[_rng.randi() % CHAT.size()])
	if speed < 2.0:
		if joy >= 35.0 and game.home.near_door(car.global_position) and game.home.invite_block() == "":
			prompt = "E: yolcunu eve çağır"
			if _t > 1.0 and Input.is_action_just_pressed("talk"):
				_take_home()
			return
		prompt = "E: yolcuyu indir"
		if _t > 1.0 and Input.is_action_just_pressed("talk"):
			_get_out("Yolcu indi.")


## Sürüş keyfi değiştirir: gaz isteyen hızdan, driftten, uçuştan ve kovalamacadan hoşlanır; ötekiler tersine.
func _feel(car: Vehicle, speed: float, delta: float) -> void:
	var wild := kind == "gaz"
	var d := 0.0
	var ev := ""
	if game.wanted.stars > 0:
		d += 3.0 if wild else -5.0
		ev = "polis"
	if car.grounded_wheels == 0 and speed > 11.0:
		d += 22.0 if wild else -6.0
		ev = "ucus"
	elif game.drift.drifting:
		d += 11.0 if wild else -5.0
		ev = "drift"
	elif speed > 27.0:
		d += (speed - 21.0) * 0.55 if wild else -(speed - 25.0) * 0.5
		ev = "hiz"
	elif speed > 6.0 and not wild and ev == "":
		d += 0.7
	elif wild and speed < 12.0:
		d -= 0.8
	joy = clampf(joy + d * delta, 0.0, 100.0)
	if ev != "" and _say_cd <= 0.0:
		_say(ev)


func _say(ev: String) -> void:
	var l: Array = SAY[ev + ("_gaz" if kind == "gaz" else "")]
	_say_line(l[_rng.randi() % l.size()])


func _say_line(s: String) -> void:
	_say_cd = 9.0
	game.hud.show_message(s)


func _on_crash(_other: Node, impact: float) -> void:
	if state != "icinde" or impact < 4.0 or _car != game.player:
		return
	joy = clampf(joy + (2.0 if kind == "gaz" else -minf(impact * 1.8, 25.0)), 0.0, 100.0)
	if _say_cd <= 6.0:
		_say("carp")


func _pay(n: int) -> void:
	game.economy.add(n)
	game.stats["kafadar"] = int(game.stats.get("kafadar", 0)) + 1
	game.stats["kafadar_kazanc"] = int(game.stats.get("kafadar_kazanc", 0)) + n
	if game.life.started:
		game.life.give("sosyal", 22.0)
		game.life.learn("karizma", 6.0)
	game.hud.flash_big("KAFADAR  +%s" % Economy.fmt(n), COLOR, 2.0)
	game.hud.show_message("\"Harikaydı! Al, yakıt parası.\"" if joy > 60.0 else "\"Sağ ol, eline sağlık. Bu da yakıt parası.\"")
	Sfx.play("mission_pass", Vector3.INF, -5.0, 1.15)
	print("[kafadar] %s +%d" % [kind, n])


func _get_out(text: String) -> void:
	if is_instance_valid(_car):
		_car.set_rider(null)
		game.taxi.let_out(_car, _look).set_meta("binmez", true)
	if text != "":
		game.hud.show_message(text)
	_cd = 2.5
	_end()


## Yolcu evin önünde iner, kapıya yürür ve içeride misafir olur.
func _take_home() -> void:
	var car := _car
	car.set_rider(null)
	game.home.bring(car, _look)
	_cd = 2.5
	_end()


func _end() -> void:
	if is_instance_valid(_car) and _car.crashed.is_connected(_on_crash):
		_car.crashed.disconnect(_on_crash)
	state = ""
	_car = null
	ped = null
	target_pos = Vector3.INF
	objective = ""
	active = false


func reset() -> void:
	if is_instance_valid(ped):
		ped.queue_free()
	if is_instance_valid(_car) and state == "icinde":
		_car.set_rider(null)
	_end()
