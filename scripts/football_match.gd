class_name FootballMatch
extends Node3D
## Halı saha maçının kendisi: iki takım, topun kimde olduğu, pas, şut, müdahale, kaleciler ve yapay zekâ.
## Akışı (devreler, skor yazıları, ödül) Football yürütür; bu sınıf yalnız `live` iken işler. Takım 0 oyuncunun
## takımıdır; `user` boşsa on oyuncu da yapay zekâdır (denge testleri).

signal scored(team: int, by: Man)

const FULL := [5.2, 7.0]        # beceriye göre koşu hızı
const REACH := 0.62
const AREA := 6.0               # kalecinin elle oynadığı alan
## Diziliş (hücum yönünde u, yanda v): savunma, iki kanat, forvet.
const HOMES := [Vector2(-9.5, 0.0), Vector2(-2.0, -6.5), Vector2(-2.0, 6.5), Vector2(7.0, 0.0)]


class Man extends RefCounted:
	var node: Humanoid
	var team := 0
	var slot := 0                 # HOMES sırası
	var keeper := false
	var user := false
	var name := ""
	var num := 1
	var goals := 0
	var lock := 0.0               # topa dokunamaz
	var stun := 0.0
	var cd := 0.0                 # müdahale, çalım
	var dash := 0.0               # çalım sürüyor
	var slide := 0.0
	var think := 0.0
	var hold := 0.0               # topu ne zamandır taşıyor
	var go := Vector3.ZERO
	var spot := Vector2.ZERO      # hücumda seçtiği boş yer
	var spot_t := 0.0
	var dive := 0.0               # kaleci uçuyor
	var dive_dir := Vector3.ZERO
	var dive_y := 0.5
	var late := 0.0               # bu şutta fazladan gecikme

	func pos() -> Vector3:
		return node.global_position

	func vel() -> Vector3:
		return Vector3(node.velocity.x, 0, node.velocity.z)

	func able() -> bool:
		return stun <= 0.0 and slide <= 0.0 and dive <= 0.0


var ball: FootballBall
var site: FootballSite
var men: Array[Man] = []
var user: Man
var side := 1.0                 # takım 0'ın hücum yönü (X)
var skill := [0.5, 0.5]
var score := [0, 0]
var owner_: Man
var last: Man
var helper: Man                 # asist adayı
var receiver: Man
var live := false
var call_t := 0.0               # oyuncu pas istedi
var tired := 0.0                # altın golde kaleciler yavaşlar
var stats := {"sut": [0, 0], "pas": [0, 0], "kurtaris": [0, 0], "kapma": [0, 0]}
var rng := RandomNumberGenerator.new()
var _press: Array[Man] = [null, null]
var _touch := 0.0
var _free_t := 0.0
var _shot_t := 9.0              # son vuruştan beri
var _contact := 0.0


func add_man(n: Humanoid, team: int, slot: int, nm: String, num: int, is_user := false) -> Man:
	var m := Man.new()
	m.node = n
	m.team = team
	m.slot = slot
	m.keeper = slot < 0
	m.user = is_user
	m.name = nm
	m.num = num
	men.append(m)
	if is_user:
		user = m
	return m


func mates(team: int, keepers := false) -> Array[Man]:
	var out: Array[Man] = []
	for m in men:
		if m.team == team and (keepers or not m.keeper):
			out.append(m)
	return out


func keeper(team: int) -> Man:
	for m in men:
		if m.team == team and m.keeper:
			return m
	return null


func dir(team: int) -> float:
	return side if team == 0 else -side


## Takımın hücum ettiği kalenin ortası.
func goal(team: int) -> Vector3:
	return FootballSite.CENTER + Vector3(dir(team) * FootballSite.HL, 0, 0)


## Hücum yönündeki konum: +20 rakip kale çizgisi.
func uv(team: int, p: Vector3) -> Vector2:
	return Vector2((p.x - FootballSite.X) * dir(team), p.z - FootballSite.CENTER.z)


func at(team: int, u: float, v: float) -> Vector3:
	return FootballSite.CENTER + Vector3(u * dir(team), 0, v)


static func flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func speed(m: Man) -> float:
	return lerpf(FULL[0], FULL[1], skill[m.team]) * (0.9 if owner_ == m else 1.0)


# ---------------------------------------------------------------- diziliş

## Başlama vuruşu: top kick_team'in forvetinde; herkes kendi yarısında.
func line_up(kick_team: int) -> void:
	owner_ = null
	receiver = null
	last = null
	helper = null
	_free_t = 0.0
	call_t = 0.0
	ball.place(FootballBall.HOME)
	for m in men:
		m.lock = 0.0
		m.stun = 0.0
		m.cd = 0.0
		m.dash = 0.0
		m.slide = 0.0
		m.dive = 0.0
		m.hold = 0.0
		m.spot = Vector2.ZERO
		var h: Vector2 = Vector2(-19.0, 0.0) if m.keeper else HOMES[m.slot]
		var u := minf(h.x, -1.2)
		if not m.keeper and m.slot == 3:
			u = -0.65 if m.team == kick_team else -4.0
		put(m, at(m.team, u, h.y), ball.global_position)
		if m.team == kick_team and not m.keeper and m.slot == 3:
			owner_ = m
			last = m


func put(m: Man, p: Vector3, look_to: Vector3) -> void:
	var n := m.node
	n.global_position = Vector3(p.x, 0.03, p.z)
	n.velocity = Vector3.ZERO
	n.reset_physics_interpolation()
	var d := look_to - p
	if Vector2(d.x, d.z).length() > 0.05:
		n._visual.rotation.y = atan2(-d.x, -d.z)
	n._visual.act("")
	if n is FootballPlayer:
		var f := n as FootballPlayer
		f.want = Vector3.ZERO
		f.glide_t = 0.0
		f.face = Vector3.INF


func halt() -> void:
	live = false
	for m in men:
		if m.node is FootballPlayer:
			(m.node as FootballPlayer).want = Vector3.ZERO


# ---------------------------------------------------------------- akış

func _physics_process(delta: float) -> void:
	if live:
		tick(delta)


func tick(delta: float) -> void:
	_shot_t += delta
	call_t = maxf(call_t - delta, 0.0)
	for m in men:
		m.lock = maxf(m.lock - delta, 0.0)
		m.stun = maxf(m.stun - delta, 0.0)
		m.cd = maxf(m.cd - delta, 0.0)
		m.dash = maxf(m.dash - delta, 0.0)
		m.slide = maxf(m.slide - delta, 0.0)
		m.dive = maxf(m.dive - delta, 0.0)
	if _check_goal():
		return
	_carry(delta)
	_slides()
	if owner_ == null:
		_capture()
	if user:
		_user_contact(delta)
	for t in 2:
		_brain(t, delta)
		_keep(keeper(t), delta)
	_unstick(delta)


func _check_goal() -> bool:
	var p := ball.global_position - FootballSite.CENTER
	if absf(p.x) < FootballSite.HL + FootballBall.R or absf(p.z) > FootballSite.GOAL_HW or p.y > FootballSite.GOAL_H or ball.netted:
		return false
	if absf(p.x) > FootballSite.HL + FootballSite.GOAL_D + 0.1:
		return false
	var team := 0 if signf(p.x) == signf(side) else 1
	ball.netted = true
	ball.held = false
	score[team] += 1
	owner_ = null
	var by := last
	if by and by.team == team:
		by.goals += 1
	else:
		helper = null
	halt()
	scored.emit(team, by)
	return true


## Top kimsede değilken uzun süre durursa (kale arkası) orta noktadan başlar.
func _unstick(delta: float) -> void:
	_free_t = _free_t + delta if owner_ == null else 0.0
	if _free_t > 7.0 or absf(ball.global_position.y) > 12.0 or not FootballSite.on_pitch(ball.global_position, 1.0):
		ball.place(FootballBall.HOME + Vector3.UP * 1.5)
		receiver = null
		_free_t = 0.0


# ---------------------------------------------------------------- topa sahip olma

func take(m: Man) -> void:
	if last and last != m:
		if last.team == m.team:
			helper = last
			if receiver == m:
				stats.pas[m.team] += 1
		else:
			helper = null
			stats.kapma[m.team] += 1
	owner_ = m
	last = m
	receiver = null
	m.hold = 0.0
	m.think = 0.12
	ball.spin = 0.0
	if m.keeper and in_area(m):
		ball.held = true
		m.node._visual.act("tut")


func in_area(m: Man) -> bool:
	var q := uv(m.team, m.pos())
	return q.x < -FootballSite.HL + AREA and absf(q.y) < AREA + 1.0


func drop() -> void:
	if owner_:
		owner_.node._visual.act("")
	owner_ = null
	ball.held = false


func _carry(delta: float) -> void:
	var m := owner_
	if m == null:
		return
	m.hold += delta
	var f := m.node.facing()
	f.y = 0.0
	f = f.normalized()
	if m.keeper and ball.held:
		ball.global_position = m.pos() + f * 0.36 + Vector3.UP * 1.2
		ball.velocity = Vector3.ZERO
		return
	var v := m.vel()
	_touch += delta * (5.0 + v.length())
	var goal_at := m.pos() + f * (0.46 + 0.05 * v.length() + 0.09 * sin(_touch))
	if m.user:   # arkadan bakan kamera topu görsün
		goal_at += f.cross(Vector3.UP) * 0.24
	var to := goal_at - ball.global_position
	to.y = 0.0
	if to.length() > 1.6 or m.stun > 0.0:
		drop()
		m.lock = 0.3
		return
	var hv := v + (to * 13.0).limit_length(8.0)
	ball.velocity = Vector3(hv.x, minf(ball.velocity.y, 0.0), hv.z)


## Serbest topa ulaşan en yakın kişi onu alır; çok hızlı top gövdeden seker.
func _capture() -> void:
	var b := ball.global_position
	var best: Man = null
	var bd := INF
	for m in men:
		if m.lock > 0.0 or m.stun > 0.0:
			continue
		if m.keeper and _keeper_touch(m):
			return
		if not m.keeper and m.slide > 0.0:
			continue
		var d := flat_d(m.pos(), b)
		var r := REACH + (0.16 if m.user else 0.0)
		if d < r and d < bd and b.y < 2.15:
			bd = d
			best = m
	if best == null:
		return
	var rel := (ball.velocity - best.vel()).length()
	if b.y > 1.25:
		if best.user:
			return   # kafa vuruşunu oyuncu kendi yapar (Football)
		_header(best)
		return
	var cap := 18.0 if best.user or best == receiver else 14.0
	if rel > cap:  # gövdeden seker
		var n := (b - best.pos())
		n.y = 0.0
		n = n.normalized() if n.length() > 0.01 else -ball.velocity.normalized()
		ball.velocity = ball.velocity.bounce(n) * 0.4 + Vector3.UP * 1.5
		best.lock = 0.35
		last = best
		Sfx.play("ball", b, -4.0, 0.8, 8.0)
		return
	take(best)


func _header(m: Man) -> void:
	var q := uv(m.team, m.pos())
	m.node._visual.act("kafa")
	if q.x > 9.0:
		shoot(m, 0.75)
	else:
		var away := (goal(m.team) - ball.global_position).normalized().rotated(Vector3.UP, rng.randf_range(-0.6, 0.6))
		strike(m, away * 9.0 + Vector3.UP * 2.0, 0.0, "kafa")


# ---------------------------------------------------------------- vuruşlar

func strike(m: Man, v: Vector3, falso := 0.0, pose := "sut") -> void:
	if owner_ == m:
		ball.held = false
		owner_ = null
		if m.keeper:
			ball.global_position = m.pos() + m.node.facing() * 0.6 + Vector3.UP * 1.1
	last = m
	m.lock = 0.38
	receiver = null
	_shot_t = 0.0
	m.node._visual.act(pose)
	ball.kick(v, falso)
	for k in men:
		if k.keeper:
			k.late = rng.randf() * 0.3   # bazı şutları geç görür


## d metre ötedeki, h yüksekliğindeki noktaya verilen hızla giden topun ilk hızı.
func lofted(to: Vector3, sp: float) -> Vector3:
	var d := to - ball.global_position
	var h := d.y
	d.y = 0.0
	var l := maxf(d.length(), 0.3)
	var t := (exp(FootballBall.AIR * l) - 1.0) / (FootballBall.AIR * sp)
	return d / l * sp + Vector3.UP * (h / t + 0.5 * FootballBall.G * t)


## Yapay zekânın şutu: kalecinin uzağındaki köşeye, beceri kadar isabetli. k: güç çarpanı (kafa).
func shoot(m: Man, k := 1.0) -> void:
	var sk: float = skill[m.team]
	var g := goal(m.team)
	var gk := keeper(1 - m.team)
	var s := -signf(gk.pos().z - g.z) if gk and rng.randf() < 0.55 + 0.4 * sk else signf(rng.randf() - 0.5)
	if s == 0.0:
		s = 1.0
	var press := 1.0 if _near_foe(m) < 1.6 else 0.0
	var err: float = rng.randfn() * (0.95 - 0.55 * sk + 0.3 * press) * clampf(flat_d(m.pos(), g) / 11.0, 0.5, 1.6)
	var aim := g + Vector3(0, maxf(0.15, rng.randf_range(0.2, 1.5) + rng.randfn() * 0.4 * (1.0 - sk)), s * (FootballSite.GOAL_HW - 0.55) + err)
	stats.sut[m.team] += 1
	strike(m, lofted(aim, (14.5 + 7.0 * sk + rng.randf() * 2.0) * k), 0.0, "sut" if k == 1.0 else "kafa")


func pass_speed(d: float) -> float:
	return clampf(5.8 + d * 0.62, 7.0, 19.0)


## r'ye pas: koşu yoluna, yerden; yol kapalıysa havadan.
func give(m: Man, r: Man, sure := false) -> void:
	var d := flat_d(m.pos(), r.pos())
	var sp := pass_speed(d)
	var to := r.pos() + r.vel() * clampf(d / sp, 0.0, 1.1) * 0.85
	var q := uv(0, to)
	to = at(0, clampf(q.x, -19.0, 19.0), clampf(q.y, -11.6, 11.6))
	var err: float = 0.0 if sure else rng.randfn() * 0.13 * (1.0 - skill[m.team]) * (0.4 if r.user else 1.0)
	var pose := "tut" if m.keeper else "pas"
	var up := lane(m.pos(), to, m.team) < 0.75 and d > 9.0
	var v := lofted(to + Vector3.UP * 0.3, 11.0) if up else (to - ball.global_position).slide(Vector3.UP).normalized() * sp + Vector3.UP * 0.4
	strike(m, v.rotated(Vector3.UP, err), 0.0, pose)
	if m.keeper:
		m.node._visual.act("")
	receiver = r


## a'dan b'ye giden topun yolundaki en yakın rakibin uzaklığı.
func lane(a: Vector3, b: Vector3, team: int) -> float:
	var out := 9.0
	var p := Vector2(a.x, a.z)
	var q := Vector2(b.x, b.z)
	for m in men:
		if m.team == team or m.keeper:
			continue
		var c := Vector2(m.pos().x, m.pos().z)
		out = minf(out, c.distance_to(Geometry2D.get_closest_point_to_segment(c, p, q)))
	return out


func _near_foe(m: Man) -> float:
	var out := 99.0
	for o in men:
		if o.team != m.team and not o.keeper:
			out = minf(out, flat_d(o.pos(), m.pos()))
	return out


## En iyi pas seçeneği: [oyuncu, puan].
func best_pass(m: Man) -> Array:
	var best: Man = null
	var bs := -INF
	for r in mates(m.team):
		if r == m or r.stun > 0.0:
			continue
		var d := flat_d(m.pos(), r.pos())
		if d < 3.0 or d > 26.0:
			continue
		var gap := minf(lane(m.pos(), r.pos(), m.team), 3.0)
		var open := minf(_near_foe(r), 5.0)
		var s := gap * 0.9 + open * 0.55 + (uv(m.team, r.pos()).x - uv(m.team, m.pos()).x) * 0.09 - absf(d - 9.0) * 0.05
		if r.user:
			s += 1.0 + (3.0 if call_t > 0.0 else 0.0)
		if s > bs:
			bs = s
			best = r
	return [best, bs]


## Oyuncunun baktığı yöndeki takım arkadaşı (pas hedefi).
func pass_target(look: Vector3) -> Man:
	var best: Man = null
	var bs := -INF
	for r in mates(0):
		if r.user:
			continue
		var to := r.pos() - user.pos()
		to.y = 0.0
		var d := to.length()
		if d < 1.5:
			continue
		var s := (to / d).dot(look) * 4.0 - d * 0.06 + minf(lane(user.pos(), r.pos(), 0), 2.0) * 0.35
		if s > bs:
			bs = s
			best = r
	return best


# ---------------------------------------------------------------- müdahale

## Ayakta müdahale (yapay zekâ).
func tackle(m: Man) -> void:
	var o := owner_
	m.cd = 0.8
	m.node._visual.act("pas")
	if o.dash > 0.0:
		m.stun = 0.5
		return
	var sk: float = skill[m.team]
	var p: float = 0.26 + 0.38 * sk - (0.1 if o.user else 0.12 * skill[o.team])
	if rng.randf() > p:
		m.stun = 0.22
		return
	Sfx.play("ball", ball.global_position, -6.0, 0.9, 8.0)
	drop()
	o.lock = 0.5
	if rng.randf() < 0.55:
		take(m)
	else:
		last = m
		ball.velocity = Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(3.0, 6.0)


## Kayarak müdahale başlatır.
func start_slide(m: Man, d: Vector3) -> void:
	m.slide = 0.55
	m.cd = 1.7
	m.node._visual.act("kay")
	Sfx.play("ski_slide", m.pos(), -8.0, 1.5, 6.0)
	if m.node is FootballPlayer:
		(m.node as FootballPlayer).start_glide(d * 8.0, 0.75)
	elif m.node is OnFoot:
		(m.node as OnFoot).lunge(d * 8.6, 0.55)


func _slides() -> void:
	for m in men:
		if m.slide <= 0.0 or owner_ == m or m.lock > 0.0:
			continue
		if flat_d(m.pos() + m.node.facing() * 0.5, ball.global_position) > 1.05 or ball.global_position.y > 0.7:
			continue
		var o := owner_
		if o and (o.team == m.team or o.keeper):
			continue
		if o:
			if o.dash > 0.0:
				continue
			drop()
			o.stun = 0.65
			o.lock = 0.8
			stats.kapma[m.team] += 1
		last = m
		receiver = null
		m.lock = 0.15
		ball.kick(m.node.facing().slide(Vector3.UP).normalized() * 6.5 + Vector3.UP * 0.5)


## Oyuncu topu taşıyan rakibe sokulup omuz omuza kalırsa topu kapar.
func _user_contact(delta: float) -> void:
	var o := owner_
	if o == null or o.team == user.team or o.keeper or not user.able() or user.lock > 0.0 or flat_d(user.pos(), ball.global_position) > 0.95:
		_contact = maxf(_contact - delta * 2.0, 0.0)
		return
	_contact += delta
	if _contact > 0.28 + 0.3 * skill[o.team]:
		_contact = 0.0
		drop()
		o.stun = 0.35
		o.lock = 0.6
		take(user)
		Sfx.play("ball", ball.global_position, -4.0, 0.9, 8.0)


## Çalım: kısa hızlanma; yakındaki rakipler kalakalır.
func feint(m: Man) -> int:
	m.dash = 0.42
	m.cd = 2.4
	var n := 0
	for o in men:
		if o.team != m.team and not o.keeper and flat_d(o.pos(), m.pos()) < 2.6 and rng.randf() < 0.95 - 0.4 * skill[o.team]:
			o.stun = 0.6
			n += 1
	return n


# ---------------------------------------------------------------- yapay zekâ

## m, topa kaç saniyede yetişir? Yetişeceği nokta: ball.ahead(t).
func meet(m: Man) -> float:
	var sp := OnFoot.RUN if m.user else speed(m)
	var t := 0.0
	while t < 3.0:
		if flat_d(m.pos(), ball.ahead(t)) - REACH <= sp * t:
			return t
		t += 0.12
	return 3.0 + flat_d(m.pos(), ball.ahead(3.0)) / sp


func _brain(team: int, delta: float) -> void:
	var ais: Array[Man] = []
	for m in mates(team):
		if not m.user:
			ais.append(m)
	var att := owner_ != null and owner_.team == team or (owner_ == null and receiver != null and receiver.team == team)
	var chase: Man = null
	if owner_ == null:
		var bt := INF
		for m in ais:
			var t := meet(m) - (0.5 if m == receiver else 0.0) - (0.15 if m == _press[team] else 0.0)
			if t < bt and m.stun <= 0.0:
				bt = t
				chase = m
		if team == 0 and user and (receiver == user or meet(user) < bt - 0.35):
			chase = null
		_press[team] = chase
	elif not att:
		_defend(team, ais)
	for m in ais:
		var f := m.node as FootballPlayer
		f.face = Vector3.INF
		if not m.able() or f.glide_t > 0.0:
			f.want = Vector3.ZERO
			continue
		if owner_ == m:
			_dribble(m, delta)
			continue
		var sp := speed(m)
		if m == chase:
			m.go = ball.ahead(clampf(meet(m), 0.0, 3.0))
		elif att or owner_ == null:
			m.go = _support(m, delta)
			f.face = ball.global_position if flat_d(m.pos(), m.go) < 1.5 else Vector3.INF
		_run(m, f, sp)


## Hedefe koşar: yakında yavaşlar, ötekilere girmez, kalenin arkasına dolanır.
func _run(m: Man, f: FootballPlayer, sp: float) -> void:
	var p := m.pos()
	var g := m.go
	var q := g - FootballSite.CENTER
	var r := p - FootballSite.CENTER
	if absf(q.x) > FootballSite.HL and absf(q.z) < FootballSite.GOAL_HW + 0.5 and absf(r.z) < FootballSite.GOAL_HW + 0.6 and absf(r.x) < FootballSite.HL + 0.8:
		g = FootballSite.CENTER + Vector3(signf(q.x) * (FootballSite.HL + 1.7), 0, (1.0 if r.z >= 0.0 else -1.0) * (FootballSite.GOAL_HW + 1.0))
	var to := g - p
	to.y = 0.0
	var d := to.length()
	var v := to / maxf(d, 0.01) * minf(sp if d > 2.5 or m == _press[m.team] else sp * 0.7, d * 3.5)
	f.want = v + _apart(m)


func _apart(m: Man) -> Vector3:
	var out := Vector3.ZERO
	for o in men:
		if o == m:
			continue
		var d := m.pos() - o.pos()
		d.y = 0.0
		var l := d.length()
		if l < 0.85 and l > 0.01:
			out += d / l * (0.85 - l) * 6.0
	return out


## Hücumda topsuz oyun: dizilişteki yerinin çevresinde pas alabileceği en boş noktayı arar.
func _support(m: Man, delta: float) -> Vector3:
	var b := uv(m.team, ball.global_position)
	var home: Vector2 = HOMES[m.slot]
	var shift := clampf(b.x * 0.75 + 2.5, -8.0, 11.0) if owner_ else clampf(b.x * 0.6, -7.0, 7.0)
	home.x = clampf(home.x + shift, -15.0, 16.0)
	m.spot_t -= delta
	if m.spot_t <= 0.0:
		m.spot_t = rng.randf_range(0.45, 0.8)
		var bs := -INF
		var pick := m.spot
		for k in 7:
			var o := Vector2.ZERO if k == 0 else (m.spot if k == 1 else Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-3.5, 3.5)))
			var c := Vector2(clampf(home.x + o.x, -17.0, 17.5), clampf(home.y + o.y, -10.8, 10.8))
			var w := at(m.team, c.x, c.y)
			var s := minf(lane(ball.global_position, w, m.team), 3.0) - o.length() * 0.12
			for x in mates(m.team):
				if x != m:
					s -= maxf(4.0 - flat_d(x.pos(), w), 0.0) * 0.6
			s -= maxf(3.5 - flat_d(ball.global_position, w), 0.0) * 0.7
			if s > bs:
				bs = s
				pick = o
		m.spot = pick
	return at(m.team, clampf(home.x + m.spot.x, -17.0, 17.5), clampf(home.y + m.spot.y, -10.8, 10.8))


## Savunma: biri topa basar, biri arkasını kapatır, kalanlar adam tutar.
func _defend(team: int, ais: Array[Man]) -> void:
	var b := ball.global_position
	var own := goal(1 - team)
	var best: Man = null
	var bd := INF
	for m in ais:
		var d := flat_d(m.pos(), b) - (1.2 if m == _press[team] else 0.0) + (3.0 if m.stun > 0.0 else 0.0)
		if d < bd:
			bd = d
			best = m
	_press[team] = best
	var rest: Array[Man] = []
	for m in ais:
		if m != best:
			rest.append(m)
	if best and ball.held:  # top kalecinin elinde: geri çekilir
		best.go = b + (own - b).normalized() * 7.0
	elif best:
		var gap := flat_d(best.pos(), b)
		best.go = b + (own - b).normalized() * (0.35 if gap < 2.5 else 0.9) + owner_.vel() * 0.18
		if gap < 1.15 and best.cd <= 0.0 and best.able() and not owner_.keeper:
			tackle(best)
		elif gap > 1.6 and gap < 2.6 and best.cd <= 0.0 and best.able() and rng.randf() < 0.004 + 0.008 * skill[team] and not owner_.keeper:
			start_slide(best, (b + owner_.vel() * 0.3 - best.pos()).slide(Vector3.UP).normalized())
	rest.sort_custom(func(a: Man, c: Man) -> bool: return flat_d(a.pos(), own) < flat_d(c.pos(), own))
	var foes: Array[Man] = []
	for o in mates(1 - team):
		if o != owner_:
			foes.append(o)
	foes.sort_custom(func(a: Man, c: Man) -> bool: return flat_d(a.pos(), own) < flat_d(c.pos(), own))
	for k in rest.size():
		var m := rest[k]
		if k == 0:  # top ile kalenin arası
			m.go = b.lerp(own, 0.45)
		else:
			var o: Man = null
			var od := INF
			for x in foes:
				var d := flat_d(x.pos(), m.pos()) + flat_d(x.pos(), own) * 0.3
				if d < od:
					od = d
					o = x
			if o:
				foes.erase(o)
				m.go = o.pos() + (own - o.pos()).normalized() * 1.3 + (b - o.pos()).normalized() * 0.5


func _dribble(m: Man, delta: float) -> void:
	var f := m.node as FootballPlayer
	var p := m.pos()
	var q := uv(m.team, p)
	var g := goal(m.team)
	var sk: float = skill[m.team]
	var foe := _near_foe(m)
	m.think -= delta
	if m.think <= 0.0:
		m.think = rng.randf_range(0.14, 0.3)
		var d := flat_d(p, g)
		var wide := absf(q.y) / maxf(FootballSite.HL - q.x, 0.4)   # kaleye bakış açısı
		if d < 13.5 and wide < 1.9 and q.x < FootballSite.HL - 0.8:
			var clear := lane(p, g, m.team)
			var want: float = (0.12 + 0.3 * sk) * clampf((14.0 - d) / 6.0, 0.15, 1.6) * (1.0 if clear > 0.7 else 0.35) * (1.5 if foe < 1.6 else 1.0)
			if d < 6.0 or rng.randf() < want:
				shoot(m)
				return
		var b := best_pass(m)
		if b[0]:
			var ask: bool = (b[0] as Man).user and call_t > 0.0 and float(b[1]) > 5.0
			var need := 4.6 - (1.4 if foe < 2.4 else 0.0) - minf(m.hold * 0.45, 1.6)
			if ask or (m.hold > 0.35 and float(b[1]) > need and rng.randf() < 0.45 + 0.4 * sk) or q.x > FootballSite.HL - 0.8:
				give(m, b[0])
				return
	# boş yöne, kaleye doğru sürer
	var goal_to := (g - p)
	if q.x > 15.0 and absf(q.y) > 3.0:
		goal_to = at(m.team, 13.0, q.y * 0.4) - p
	goal_to.y = 0.0
	goal_to = goal_to.normalized()
	var best := goal_to
	var bs := -INF
	for k in 9:
		var c := goal_to.rotated(Vector3.UP, (k - 4) * 0.42)
		var s := c.dot(goal_to) * 1.3 + c.dot(f.facing()) * 0.35
		var w := p + c * 2.6
		for o in men:
			if o.team != m.team and not o.keeper:
				s -= maxf(2.6 - flat_d(o.pos(), w), 0.0) * (0.75 + 0.25 * sk)
		var e := uv(m.team, w)
		s -= maxf(absf(e.y) - 11.2, 0.0) * 1.5
		if s > bs:
			bs = s
			best = c
	f.want = best * speed(m) + _apart(m) * 0.4


# ---------------------------------------------------------------- kaleci

func _keep(m: Man, _delta: float) -> void:
	if m == null:
		return
	var f := m.node as FootballPlayer
	var g := goal(1 - m.team)             # kendi kalesi
	var out := dir(m.team)                # kaleden sahaya
	var sk: float = clampf(skill[m.team] - tired, 0.0, 1.0)
	var b := ball.global_position
	f.face = b
	if m.dive > 0.0 or f.glide_t > 0.0 or m.stun > 0.0:
		f.want = Vector3.ZERO
		return
	if owner_ == m:
		f.face = m.pos() + Vector3(out, 0, 0) * 5.0
		f.want = Vector3.ZERO
		if m.hold > 0.9 + 0.6 * rng.randf():
			var r := best_pass(m)
			if r[0]:
				give(m, r[0])
			else:
				strike(m, Vector3(out * 12.0, 5.0, rng.randf_range(-3.0, 3.0)), 0.0, "pas")
		return
	f._visual.act("hazir")
	var v := ball.velocity
	if owner_ == null and v.x * out < -4.0 and _shot_t > 0.27 - 0.2 * sk + m.late:
		var tt := (b.x - m.pos().x) / -v.x
		if tt > 0.0 and tt < 1.3:
			var tg := (b.x - g.x) / -v.x
			var zg := b.z + v.z * tg - g.z
			var yg := b.y + v.y * tg - 0.5 * FootballBall.G * tg * tg
			if absf(zg) < FootballSite.GOAL_HW + 0.7 and yg < FootballSite.GOAL_H + 0.5:
				var need := b.z + v.z * tt - m.pos().z
				var hop := 1.3 + 0.9 * sk
				if absf(need) < 0.5:
					f.want = Vector3(0, 0, need * 6.0)
				elif tt < 0.28 + (absf(need) - 1.1) / hop or tt < 0.3:
					m.dive = 0.95
					m.dive_dir = Vector3(0, 0, signf(need))
					m.dive_y = clampf(b.y + v.y * tt - 0.5 * FootballBall.G * tt * tt, 0.2, 1.95)
					var right := Vector3(out, 0, 0).cross(Vector3.UP)
					f._visual.rotation.y = atan2(-out, 0.0)
					f._visual.act("uc_sag" if m.dive_dir.dot(right) > 0.0 else "uc_sol")
					f.start_glide(m.dive_dir * clampf((absf(need) - 0.8) / maxf(tt, 0.12), 0.6, hop), 0.95)
				else:
					f.want = Vector3(0, 0, signf(need) * minf(absf(need) / tt * 1.2, 1.2 + 0.8 * sk))
				return
	# boştaki topa çıkar
	if owner_ == null and flat_d(b, g) < 7.5 and v.length() < 8.0:
		var mine := meet(m)
		var other := INF
		for o in men:
			if o.team != m.team and not o.keeper:
				other = minf(other, meet(o))
		if mine < other + 0.1:
			m.go = ball.ahead(mine)
			_run(m, f, speed(m))
			return
	# kaleye giren rakibin ayağına kapanır
	if owner_ and owner_.team != m.team and flat_d(b, g) < 5.5 + 1.5 * sk and absf(b.z - g.z) < 4.5:
		m.go = b
		_run(m, f, speed(m) * 0.85)
		if flat_d(m.pos(), b) < 0.95 and m.cd <= 0.0:
			m.cd = 0.5
			if owner_.dash <= 0.0 and rng.randf() < 0.35 + 0.4 * sk:
				var o := owner_
				drop()
				o.lock = 0.6
				take(m)
				stats.kurtaris[m.team] += 1
		return
	var line := b - g
	line.y = 0.0
	var l := line.length()
	m.go = g + line / maxf(l, 0.1) * clampf(l * 0.1, 0.6, 1.6)
	m.go.z = clampf(m.go.z, g.z - 1.9, g.z + 1.9)
	f.want = ((m.go - m.pos()).slide(Vector3.UP) * 4.0).limit_length(speed(m) * 0.8)


## Kaleci topa dokundu mu? Tutar ya da yumruklar.
func _keeper_touch(m: Man) -> bool:
	if not in_area(m):
		return false
	var b := ball.global_position
	var p := m.pos()
	var hit := false
	var sk: float = skill[m.team]
	if m.dive > 0.0:
		var ext := smoothstep(0.0, 0.2, 0.95 - m.dive)
		var a := p + Vector3.UP * lerpf(0.7, m.dive_y, 0.6)
		var c := p + m.dive_dir * (0.25 + (0.65 + 0.25 * sk) * ext) + Vector3.UP * lerpf(0.9, m.dive_y, ext)
		hit = b.distance_to(Geometry3D.get_closest_point_to_segment(b, a, c)) < 0.3
	else:
		hit = b.distance_to(Geometry3D.get_closest_point_to_segment(b, p + Vector3.UP * 0.2, p + Vector3.UP * 1.95)) < 0.5
	if not hit:
		return false
	var sp := ball.velocity.length()
	var own_kick := last != null and last.team == m.team
	if sp > 7.0 and not own_kick:
		stats.kurtaris[m.team] += 1
	if own_kick or sp < 7.0 or (rng.randf() < 0.45 + 0.4 * sk and sp < 15.0 + 5.0 * sk):
		take(m)
		return true
	var s := m.dive_dir.z if m.dive > 0.0 else signf(rng.randf() - 0.5)
	ball.kick(Vector3(dir(m.team) * rng.randf_range(2.0, 6.0), rng.randf_range(1.5, 3.5), s * rng.randf_range(3.5, 7.0)))
	last = m
	m.lock = 0.5
	site.cheer(0.4)
	return true
