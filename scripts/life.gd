class_name Life
extends Node
## Oyuncunun yaşamı: ihtiyaçlar, ruh hâli, beceriler, meslek, komşularla ilişkiler, faturalar, istekler
## ve evin içindekiler. Eve ilk girişle başlar; öncesinde hiçbir şey azalmaz. Şehirde ihtiyaçlar yarı
## hızla azalır ve yalnızca hafif etkiler: yorgunken yavaş koşulur, keyif yerindeyken can dolar.

signal changed                       # eşya, oda, boya, ilişki, meslek değişti
signal note(text: String)            # oyuncuya haber

const CITY_RATE := 0.5
const BILL_EVERY := 72.0             # oyun saati
const BILL_GRACE := 24.0
const SELL := 0.6
const MAX_MET := 6
const WAIT := 24.0                   # çağrılan kişi bu kadar oyun saati içinde gelir

var game: Game
var started := false
var needs := {}
var skills := {}                     # beceri -> alıştırma puanı
var clock := 0.0                     # eve ilk girişten beri geçen oyun saati
var start_hour := 0.0                # ilk girişteki günün saati
var buffs: Array = []                # [ad, değer, bitiş (clock)]
var job := ""
var job_level := 0
var perf := 50.0                     # iş performansı (100: terfiye hazır)
var rel := {}                        # komşu -> {dost, ask, durum: "", "sevgili", "es"}
var met := {}                        # sokakta tanışılıp eve çağrılan: ad (m...) -> look_seed
var expected: Array = []             # eve gelecekler: [ad, son saat (clock), oyuncuyla birlikte mi]
var bill := 0
var bill_due := 0.0                  # bu saatten sonra elektrik kesilir
var next_bill := BILL_EVERY
var wishes: Array = []
var wishes_done := 0
var items: Array = []                # [ad, x, z, yön]
var rooms: Array = [1, 2, 3]
var wall := 0
var floor_i := 0
var outfit := 0
var autonomy := true
var at_home := false
var asleep := false
var working := false
var _last_hours := -1.0
var _worked_day := -1                # bugünün mesaisine gidildi mi
var _missed_day := -1
var _warned := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	reset()


func reset() -> void:
	started = false
	clock = 0.0
	start_hour = 0.0
	buffs.clear()
	job = ""
	job_level = 0
	perf = 50.0
	bill = 0
	bill_due = 0.0
	next_bill = BILL_EVERY
	wishes.clear()
	wishes_done = 0
	rooms = [1, 2, 3]
	wall = 0
	floor_i = 0
	outfit = 0
	autonomy = true
	at_home = false
	asleep = false
	working = false
	_last_hours = -1.0
	_worked_day = -1
	_missed_day = -1
	_warned.clear()
	for n: String in LifeData.NEEDS:
		needs[n] = 75.0
	for s: String in LifeData.SKILLS:
		skills[s] = 0.0
	rel.clear()
	met.clear()
	expected.clear()
	for k: String in LifeData.NPCS:
		rel[k] = {"dost": 0.0, "ask": 0.0, "durum": ""}
	items.clear()
	for it: Array in LifeData.START_ITEMS:
		items.append(it.duplicate())


func start() -> void:
	if started:
		return
	started = true
	start_hour = game.daynight.hours
	_last_hours = start_hour
	fill_wishes()


# ---------------------------------------------------------------- zaman

func _process(delta: float) -> void:
	var h := game.daynight.hours
	if _last_hours < 0.0 or not (game.game_state in ["play", "home"]):
		_last_hours = h
		return
	var dh := fposmod(h - _last_hours, 24.0)
	_last_hours = h
	var w := game.walker
	if is_instance_valid(w) and not at_home:
		w.run_k = run_k() * game.poyraz.spa.run_k() * game.heist.run_k() * game.football.run_k()
		if not w.is_down and not w.is_destroyed:
			w.health = minf(w.health + (heal_rate() + game.poyraz.spa.heal_rate()) * delta, maxf(w.health, 100.0))
	if not started or dh <= 0.0 or dh > 6.0:  # kayıt yükleme gibi sıçramalar sayılmaz
		return
	pass_time(dh, h)


## dh oyun saati geçer. h: geçişten sonraki saat.
func pass_time(dh: float, h: float) -> void:
	clock += dh
	var k := 1.0 if at_home else CITY_RATE
	for n: String in LifeData.NEEDS:
		var d := float(LifeData.DECAY[n]) * dh * k
		if asleep:
			d *= 0.0 if n in ["enerji", "eglence", "sosyal"] else 0.45
		elif working and n in ["sosyal", "tuvalet"]:
			d = 0.0
		give(n, -d)
	for b: Array in buffs.duplicate():
		if float(b[2]) <= clock:
			buffs.erase(b)
	for id: String in rel:
		if rel[id].durum == "":  # görüşülmeyen komşu yavaşça uzaklaşır: günde 1 puan
			rel[id].dost = maxf(friend(id) - dh / 24.0, 0.0)
	for e: Array in expected.duplicate():
		if clock > float(e[1]):
			expected.erase(e)
			add_rel(e[0], -4.0, 0.0)
			note.emit("%s evine uğradı ama seni bulamadı." % npc(e[0]).ad)
	if clock >= next_bill:
		next_bill += BILL_EVERY
		if bill <= 0:
			bill_due = clock + BILL_GRACE
		bill += bill_amount()
		note.emit("Fatura geldi: %s. Bir gün içinde ödemezsen elektrik kesilir." % Economy.fmt(bill))
		changed.emit()
	_check_shift(h)
	_warn()


func give(n: String, amount: float) -> void:
	needs[n] = clampf(float(needs[n]) + amount, 0.0, 100.0)
	if float(needs[n]) > 35.0:
		_warned.erase(n)


func _warn() -> void:
	if at_home:
		return
	for n: String in LifeData.NEEDS:
		if float(needs[n]) < 15.0 and not _warned.has(n):
			_warned[n] = true
			note.emit("%s. Evine uğrayabilirsin." % LifeData.NEED_LOW[n])
			return


# ---------------------------------------------------------------- ruh hâli

func decor() -> float:
	var t := 0.0
	for it: Array in items:
		t += float(LifeData.ITEMS[it[0]].dekor)
	return minf(t * 0.4, 12.0)


func mood() -> float:
	var sum := 0.0
	var low := 100.0
	for n: String in LifeData.NEEDS:
		sum += float(needs[n])
		low = minf(low, float(needs[n]))
	var m := sum / LifeData.NEEDS.size() * 0.72 + low * 0.28
	var extra := 0.0
	for b: Array in buffs:
		extra += float(b[1])
	m += clampf(extra, -25.0, 25.0)
	if at_home:
		m += decor()
	return clampf(m, 0.0, 100.0)


func mood_name() -> String:
	return String(LifeData.mood_row(mood())[1])


func add_buff(text: String, value: float, hours: float) -> void:
	for b: Array in buffs:
		if b[0] == text:
			b[2] = clock + hours
			return
	buffs.append([text, value, clock + hours])


## Şehirde koşu hızı çarpanı: fitness artırır, yorgunluk azaltır.
func run_k() -> float:
	if not started:
		return 1.0
	return (1.0 + 0.03 * level("fitness")) * (0.82 if float(needs.enerji) < 15.0 else 1.0)


## Şehirde can dolumu (saniyede): keyif yerinde ve tokken.
func heal_rate() -> float:
	return 0.7 if started and mood() >= 75.0 and float(needs.aclik) > 40.0 else 0.0


## Godot'nun to_lower'ı İ'yi i + birleşen nokta yapar.
static func lower(s: String) -> String:
	return s.replace("İ", "i").replace("I", "ı").to_lower()


## Şehir ekranındaki tek satır ("" : gösterme).
func city_text() -> String:
	if not started:
		return ""
	var worst := ""
	for n: String in LifeData.NEEDS:
		if float(needs[n]) < 25.0 and (worst == "" or float(needs[n]) < float(needs[worst])):
			worst = n
	return "Keyfin: %s%s" % [lower(mood_name()), ("  ·  " + lower(LifeData.NEED_LOW[worst])) if worst != "" else ""]


# ---------------------------------------------------------------- beceri

func level(s: String) -> int:
	var l := 0
	for x: int in LifeData.SKILL_XP:
		if float(skills[s]) >= x:
			l += 1
	return l


## Bir sonraki seviyeye ilerleme (0..1; en üst seviyede 1).
func level_progress(s: String) -> float:
	var l := level(s)
	if l >= LifeData.SKILL_XP.size():
		return 1.0
	var a := 0.0 if l == 0 else float(LifeData.SKILL_XP[l - 1])
	return (float(skills[s]) - a) / (float(LifeData.SKILL_XP[l]) - a)


## Alıştırma. Keyif yerindeyken daha hızlı öğrenilir.
func learn(s: String, xp: float) -> void:
	var before := level(s)
	skills[s] = float(skills[s]) + xp * lerpf(0.7, 1.3, mood() / 100.0)
	if level(s) > before:
		note.emit("%s seviyen %d oldu!" % [LifeData.SKILLS[s], level(s)])
		add_buff("Yeni bir şey öğrendim", 6.0, 8.0)
		Sfx.play("mission_pass", Vector3.INF, -8.0, 1.15)
		event("seviye")
		changed.emit()


# ---------------------------------------------------------------- meslek

func job_title() -> String:
	return "" if job == "" else String(LifeData.CAREERS[job].unvan[job_level])


func job_pay() -> int:
	return 0 if job == "" else int(LifeData.CAREERS[job].ucret[job_level])


func set_job(id: String) -> void:
	if job == id:
		return
	job = id
	job_level = 0
	perf = 50.0
	_worked_day = -1
	_missed_day = today()
	if id != "":
		var c: Dictionary = LifeData.CAREERS[id]
		note.emit("Yeni işin: %s (%s). Mesai %02d:00'da başlıyor." % [job_title(), c.ad, int(c.saat)])
	changed.emit()


## Kaçıncı gün (gece yarısında değişir).
func today() -> int:
	return roundi((clock + start_hour - game.daynight.hours) / 24.0)


## Şu an işe gidilebilir mi? ("" : evet, yoksa nedeni)
func work_block() -> String:
	if job == "":
		return "İşin yok. Telefondan ya da bilgisayardan iş bul."
	var h := game.daynight.hours
	var s := float(LifeData.CAREERS[job].saat)
	if _worked_day == today():
		return "Bugünkü mesain bitti."
	if h < s - 1.5 or h > s + 2.0:
		return "Mesai %02d:00'da başlıyor." % int(s)
	if float(needs.enerji) < 10.0:
		return "İşe gidemeyecek kadar yorgunsun."
	return ""


func _check_shift(h: float) -> void:
	if job == "" or working:
		return
	var d := today()
	var s := float(LifeData.CAREERS[job].saat)
	if h > s + 2.0 and h < s + 4.0 and _worked_day != d and _missed_day != d:
		_missed_day = d
		perf = maxf(perf - 12.0, 0.0)
		if at_home:
			note.emit("Bugün işe gitmedin, performansın düştü.")


func begin_work() -> void:
	working = true
	_worked_day = today()


## Mesai bitti: ücret, yorgunluk, performans, belki terfi. Eve dönünce çağrılır.
func finish_work() -> Dictionary:
	working = false
	var b: String = LifeData.CAREERS[job].beceri
	var pay_now := job_pay()
	give("enerji", -10.0)  # mesai boyunca ihtiyaçlar zaten azaldı; bunlar işin ek yorgunluğu
	give("sosyal", 14.0)
	skills[b] = float(skills[b]) + 12.0
	perf = minf(perf + lerpf(2.0, 26.0, mood() / 100.0) + 4.0 * level(b), 100.0)
	var up := false
	if perf >= 100.0 and job_level < 4 and level(b) > job_level:
		job_level += 1
		perf = 40.0
		up = true
		pay_now += job_pay()  # terfi primi
		add_buff("Terfi aldım", 12.0, 24.0)
	game.economy.add(pay_now)
	game.stats["maas"] = int(game.stats.get("maas", 0)) + pay_now
	event("ise")
	if up:
		event("terfi")
	changed.emit()
	return {"ucret": pay_now, "terfi": up}


## Terfi için eksik olan.
func promo_text() -> String:
	if job == "":
		return ""
	if job_level >= 4:
		return "Mesleğinin zirvesindesin."
	var b: String = LifeData.CAREERS[job].beceri
	return "Terfi: performans %%100 ve %s seviyesi %d (şimdi %d)" % [String(LifeData.SKILLS[b]), job_level + 1, level(b)]


# ---------------------------------------------------------------- ilişkiler

## Komşunun ya da sokakta tanışılan kişinin bilgileri.
func npc(id: String) -> Dictionary:
	return LifeData.NPCS[id] if LifeData.NPCS.has(id) else LifeData.met(int(met.get(id, 1)))


## Telefonla aranabilecek herkes.
func people() -> Array:
	return LifeData.NPCS.keys() + met.keys()


## Sokaktaki biriyle tanışır; rehber dolunca en az görüşülen unutulur.
func meet(look: int) -> String:
	var id := "m%d" % look
	if met.has(id):
		return id
	if met.size() >= MAX_MET:
		var least := ""
		for k: String in met:
			if not expected.any(func(e: Array) -> bool: return e[0] == k) and (least == "" or friend(k) < friend(least)):
				least = k
		if least != "":
			met.erase(least)
			rel.erase(least)
	met[id] = look
	rel[id] = {"dost": 12.0, "ask": 0.0, "durum": ""}
	changed.emit()
	return id


func expect(id: String, together := false) -> void:
	for e: Array in expected:
		if e[0] == id:
			e[2] = e[2] or together
			return
	expected.append([id, clock + WAIT, together])


func friend(id: String) -> float:
	return float(rel[id].dost)


func love(id: String) -> float:
	return float(rel[id].ask)


func status_name(id: String) -> String:
	match String(rel[id].durum):
		"es":
			return "eşin"
		"sevgili":
			return "sevgilin"
	var d := friend(id)
	return "yakın arkadaş" if d >= 75.0 else ("arkadaş" if d >= 45.0 else ("tanıdık" if d >= 10.0 or met.has(id) else "komşu"))


func spouse() -> String:
	for id: String in rel:
		if rel[id].durum == "es":
			return id
	return ""


func partner() -> String:
	for id: String in rel:
		if rel[id].durum != "":
			return id
	return ""


func add_rel(id: String, dost: float, ask: float) -> void:
	var before := friend(id)
	rel[id].dost = clampf(before + dost, 0.0, 100.0)
	if not npc(id).has("yalniz_dost"):
		rel[id].ask = clampf(love(id) + ask, 0.0, 100.0)
	if before < 45.0 and friend(id) >= 45.0:
		note.emit("%s ile arkadaş oldunuz!" % npc(id).ad)
		event("arkadas")
	changed.emit()


## Sosyal iş yapılabilir mi? ("" : evet, "gizli": menüde gösterme, yoksa nedeni)
func social_block(act: String, id: String) -> String:
	var a: Dictionary = LifeData.SOCIAL[act]
	var st: String = rel[id].durum
	if a.has("ozel"):
		var other := partner()
		if npc(id).has("yalniz_dost") or (other != "" and other != id):
			return "gizli"
	if (act == "op" and st == "") or (act == "teklif" and st != "") or (act == "evlen" and st != "sevgili") or (act == "ugurla" and st == "es"):
		return "gizli"
	if a.has("esya") and not has_item(String(a.esya)):
		return "gizli"
	if friend(id) < float(a.get("en", 0)):
		return "dostluk %d gerekli" % int(a.en)
	if love(id) < float(a.get("enask", 0)):
		return "aşk %d gerekli" % int(a.enask)
	if game.economy.money < int(a.get("para", 0)):
		return "%s gerekli" % Economy.fmt(int(a.para))
	return ""


## Sosyal işin sonucu. Döner: başarılı mı. roll: 0..1 (testler verir).
func social_result(act: String, id: String, roll := -1.0) -> bool:
	var a: Dictionary = LifeData.SOCIAL[act]
	var who := npc(id)
	if roll < 0.0:
		roll = _rng.randf()
	var p := float(a.sans) + 0.05 * level("karizma") + (mood() - 50.0) * 0.003 + friend(id) * 0.001
	if act == "muzik":
		p += 0.08 * level("muzik")
	if float(needs.hijyen) < 20.0:
		p -= 0.25
	give("sosyal", float(a.sosyal))
	if float(a.xp) > 0.0:
		learn("karizma", float(a.xp))
	if roll >= p and float(a.sans) < 1.0:
		add_rel(id, -float(a.dost) * 0.6, -float(a.ask) * 0.5)
		return false
	var k := 1.6 if who.sever == act else 1.0
	add_rel(id, float(a.dost) * k, float(a.ask))
	give("eglence", 6.0)
	if act == "saka":
		event("saka")
	elif act == "teklif":
		rel[id].durum = "sevgili"
		add_buff("Aşık oldum", 12.0, 48.0)
		note.emit("%s ile sevgili oldunuz!" % who.ad)
	elif act == "evlen":
		rel[id].durum = "es"
		add_buff("Yeni evliyim", 18.0, 96.0)
		note.emit("%s ile evlendiniz! Artık birlikte yaşıyorsunuz." % who.ad)
		Sfx.play("applause", Vector3.INF, -2.0)
	changed.emit()
	return true


func break_up(id: String) -> void:
	if rel[id].durum == "":
		return
	rel[id].durum = ""
	rel[id].ask = 0.0
	rel[id].dost = minf(friend(id), 25.0)
	buffs = buffs.filter(func(b: Array) -> bool: return not (b[0] in ["Aşık oldum", "Yeni evliyim"]))
	add_buff("Ayrılık acısı", -12.0, 48.0)
	note.emit("%s ile yollarınız ayrıldı." % LifeData.NPCS[id].ad)
	changed.emit()


# ---------------------------------------------------------------- ev, fatura

func has_item(id: String) -> bool:
	for it: Array in items:
		if it[0] == id:
			return true
	return false


func home_value() -> int:
	var t := 0
	for it: Array in items:
		t += int(LifeData.ITEMS[it[0]].fiyat)
	return t


func bill_amount() -> int:
	return 30 + roundi(home_value() * 0.03) + 40 * (rooms.size() - 3)


func power_on() -> bool:
	return bill <= 0 or clock < bill_due


func pay_bill() -> bool:
	if bill <= 0 or not pay(bill):
		return false
	var was := power_on()
	note.emit("Fatura ödendi: %s" % Economy.fmt(bill) + ("" if was else ". Elektrik geri geldi!"))
	bill = 0
	changed.emit()
	return true


func pay(cost: int) -> bool:
	if game.economy.money < cost:
		note.emit("Yeterli paran yok: %s gerekli." % Economy.fmt(cost))
		return false
	if cost > 0:
		game.economy.add(-cost)
	return true


func buy_room(id: int) -> bool:
	if rooms.has(id) or not pay(int(LifeData.ROOMS[id].fiyat)):
		return false
	rooms.append(id)
	rooms.sort()
	note.emit("%s eve eklendi!" % LifeData.ROOMS[id].ad)
	Sfx.play("mission_pass", Vector3.INF, -6.0)
	event("tadilat")
	changed.emit()
	return true


func set_wall(i: int) -> bool:
	if i == wall or not pay(LifeData.PAINT_COST):
		return false
	wall = i
	event("tadilat")
	changed.emit()
	return true


func set_floor(i: int) -> bool:
	if i == floor_i or not pay(LifeData.FLOOR_COST):
		return false
	floor_i = i
	event("tadilat")
	changed.emit()
	return true


# ---------------------------------------------------------------- istekler

func fill_wishes() -> void:
	var pool: Array = []
	for k: String in LifeData.WISHES:
		if wishes.has(k) or (LifeData.WISH_ITEM.has(k) and not has_item(LifeData.WISH_ITEM[k])):
			continue
		if (k == "ise" and job == "") or (k == "terfi" and (job == "" or perf < 60.0 or job_level >= 4)):
			continue
		pool.append(k)
	while wishes.size() < 2 and pool.size() > 0:
		var i := _rng.randi() % pool.size()
		wishes.append(pool[i])
		pool.remove_at(i)


## Oyunda bir şey oldu: isteklerden biri buysa yerine gelir.
func event(e: String) -> void:
	if not started or not wishes.has(e):
		return
	var w: Array = LifeData.WISHES[e]
	fill_wishes.call_deferred()
	wishes.erase(e)
	wishes_done += 1
	game.economy.add(int(w[1]))
	add_buff("İsteğim oldu", 10.0, 10.0)
	note.emit("İstek gerçekleşti: %s  +%s" % [w[0], Economy.fmt(int(w[1]))])
	print("[yasam] istek: %s" % e)


# ---------------------------------------------------------------- şehirden gelenler

func ate(amount: float) -> void:
	if started:
		give("aclik", amount)
		event("sokak")


func hungry(limit := 80.0) -> bool:
	return started and float(needs.aclik) < limit


func fun(amount: float, social := 0.0) -> void:
	if started:
		give("eglence", amount)
		give("sosyal", social)


# ---------------------------------------------------------------- kayıt

func get_state() -> Dictionary:
	return {"basladi": started, "saat": clock, "ilk_saat": start_hour, "ihtiyac": needs.duplicate(), "beceri": skills.duplicate(), "etki": buffs.duplicate(true),
		"is": job, "is_seviye": job_level, "performans": perf, "is_gun": _worked_day, "kacan_gun": _missed_day, "iliski": rel.duplicate(true), "tanidik": met.duplicate(), "beklenen": expected.duplicate(true),
		"fatura": bill, "fatura_son": bill_due, "fatura_sonraki": next_bill, "istek": wishes.duplicate(), "istek_sayi": wishes_done,
		"esya": items.duplicate(true), "oda": rooms.duplicate(), "duvar": wall, "zemin": floor_i, "kiyafet": outfit, "serbest": autonomy}


## Bozuk ya da eski kayıtta bilinmeyen eşya, oda ve kişiler atlanır.
func set_state(v: Variant) -> void:
	reset()
	if not v is Dictionary:
		return
	var d := v as Dictionary
	started = bool(d.get("basladi", false))
	clock = maxf(float(d.get("saat", 0.0)), 0.0)
	start_hour = float(d.get("ilk_saat", 0.0))
	var dn: Dictionary = d.get("ihtiyac", {})
	for n: String in LifeData.NEEDS:
		needs[n] = clampf(float(dn.get(n, 75.0)), 0.0, 100.0)
	var ds: Dictionary = d.get("beceri", {})
	for s: String in LifeData.SKILLS:
		skills[s] = maxf(float(ds.get(s, 0.0)), 0.0)
	for b: Variant in d.get("etki", []):
		if b is Array and (b as Array).size() == 3:
			buffs.append((b as Array).duplicate())
	job = String(d.get("is", ""))
	if not LifeData.CAREERS.has(job):
		job = ""
	job_level = clampi(int(d.get("is_seviye", 0)), 0, 4)
	perf = clampf(float(d.get("performans", 50.0)), 0.0, 100.0)
	_worked_day = int(d.get("is_gun", -1))
	_missed_day = int(d.get("kacan_gun", -1))
	var dm: Dictionary = d.get("tanidik", {})
	for id: Variant in dm:
		if met.size() < MAX_MET and String(id).begins_with("m"):
			met[String(id)] = int(dm[id])
			rel[String(id)] = {"dost": 0.0, "ask": 0.0, "durum": ""}
	for e: Variant in d.get("beklenen", []):
		if e is Array and (e as Array).size() == 3 and rel.has(e[0]):
			expected.append([String(e[0]), float(e[1]), false])
	var dr: Dictionary = d.get("iliski", {})
	for id: String in rel:
		if dr.has(id):
			var r: Dictionary = dr[id]
			rel[id] = {"dost": clampf(float(r.get("dost", 0.0)), 0.0, 100.0), "ask": clampf(float(r.get("ask", 0.0)), 0.0, 100.0), "durum": String(r.get("durum", ""))}
	bill = maxi(int(d.get("fatura", 0)), 0)
	bill_due = float(d.get("fatura_son", 0.0))
	next_bill = float(d.get("fatura_sonraki", clock + BILL_EVERY))
	for w: Variant in d.get("istek", []):
		if LifeData.WISHES.has(w) and not wishes.has(w):
			wishes.append(w)
	wishes_done = int(d.get("istek_sayi", 0))
	for r: Variant in d.get("oda", []):
		if LifeData.ROOMS.has(int(r)) and not rooms.has(int(r)):
			rooms.append(int(r))
	rooms.sort()
	if d.has("esya"):
		items.clear()
		for it: Variant in d["esya"]:
			if it is Array and (it as Array).size() == 4 and LifeData.ITEMS.has(it[0]):
				items.append([String(it[0]), int(it[1]), int(it[2]), posmod(int(it[3]), 4)])
	wall = clampi(int(d.get("duvar", 0)), 0, LifeData.WALLS.size() - 1)
	floor_i = clampi(int(d.get("zemin", 0)), 0, LifeData.FLOORS.size() - 1)
	outfit = clampi(int(d.get("kiyafet", 0)), 0, LifeData.OUTFITS.size() - 1)
	autonomy = bool(d.get("serbest", true))
	if started:
		fill_wishes()
