class_name DailyChallenges
extends Node
## Günlük meydan okumalar: her oyun günü sabah 06:00'da havuzdan üç görev seçilir (Esc menüsünde listelenir).
## İlerleme istatistiklerden ölçülür: görev seçildiği andaki değer başlangıç sayılır, aradaki fark ilerlemedir.
## Her görev bitince ödülü hemen ödenir; üçü de aynı gün biterse ek ödül. Gün değişince bitmeyenler silinir.

const COUNT := 3
const NEW_DAY_HOUR := 6.0
const ALL_BONUS := 1500
## stat: istatistik anahtarı, n: gereken artış, ad: menüde görünen metin (%s yerine n), odul: ödül
const POOL := [
	{"id": "taksi", "stat": "taksi", "n": 2, "ad": "Taksiyle %s yolcu taşı", "odul": 600},
	{"id": "gorev", "stat": "gorev", "n": 1, "ad": "%s görev tamamla", "odul": 500},
	{"id": "yaris", "stat": "yaris_birinci", "n": 1, "ad": "Bir sokak yarışını birinci bitir", "odul": 800},
	{"id": "ihracat", "stat": "ihracat", "n": 1, "ad": "Liman'a bir araç ihraç et", "odul": 700},
	{"id": "calinan", "stat": "calinan", "n": 3, "ad": "%s araç çal", "odul": 400},
	{"id": "km", "stat": "km", "n": 12, "ad": "%s km araç sür", "odul": 400},
	{"id": "drift", "stat": "drift_puan", "n": 4000, "ad": "Driftle toplam %s puan topla", "odul": 600},
	{"id": "rampa", "stat": "rampa_atlayis", "n": 2, "ad": "Rampalardan %s atlayış yap", "odul": 600},
	{"id": "kamera", "stat": "kamera_gecis", "n": 2, "ad": "Hız kameralarından %s kez hedef hızın üstünde geç", "odul": 600},
	{"id": "kacis", "stat": "kacis", "n": 1, "ad": "En az 2 yıldızla aranırken polisi atlat", "odul": 700},
	{"id": "kapkac", "stat": "kapkac_iade", "n": 1, "ad": "Bir kapkaç çantasını sahibine götür", "odul": 500},
	{"id": "odul", "stat": "odul_avi", "n": 1, "ad": "Bir ödül avını tamamla", "odul": 900},
	{"id": "nakil", "stat": "nakil_soygun", "n": 1, "ad": "Bir para nakil aracını soy", "odul": 800},
	{"id": "kacak", "stat": "kacak", "n": 1, "ad": "Bir gece kaçakçılığını tamamla", "odul": 900},
	{"id": "barikat", "stat": "barikat_gecis", "n": 1, "ad": "Aranırken bir polis barikatını aş", "odul": 800},
	{"id": "heli", "stat": "heli_atlatma", "n": 1, "ad": "Polis helikopteri peşindeyken polisi atlat", "odul": 900},
	{"id": "foto", "stat": "foto_cekim", "n": 2, "ad": "Simge yerlerin %s fotoğrafını çek (K)", "odul": 500},
	{"id": "makas", "stat": "moto_makas", "n": 8, "ad": "Motosikletle %s makas at (hızla araçların dibinden geç)", "odul": 700},
	{"id": "balik", "stat": "balik", "n": 4, "ad": "Denizde %s balık tut (Marina'dan tekne al)", "odul": 600},
	{"id": "kurtarma", "stat": "deniz_kurtarma", "n": 1, "ad": "Denizde yardım çağıran birini kurtar", "odul": 800},
	{"id": "kaplica", "stat": "kaplica", "n": 1, "ad": "Karçam kaplıcasında dinlen (Liman'dan feribotla geç)", "odul": 700},
	{"id": "parasut", "stat": "parasut", "n": 1, "ad": "Helikopterden 45 m ya da daha yüksekten paraşütle atla", "odul": 700},
	{"id": "ambulans", "stat": "hava_ambulans", "n": 1, "ad": "Hava ambulansıyla bir hasta taşı", "odul": 900},
	{"id": "posta", "stat": "posta", "n": 3, "ad": "Deniz uçağıyla %s posta çuvalını adresine at", "odul": 900},
	{"id": "derbi", "stat": "derbi_hurda", "n": 3, "ad": "Hurda Arenası'nda %s rakibi hurdaya çevir", "odul": 800},
	{"id": "feribot", "stat": "feribot", "n": 2, "ad": "Feribotla %s kez boğazı geç", "odul": 600},
	{"id": "hayvan", "stat": "hayvan_sev", "n": 3, "ad": "%s sokak hayvanı sev (E)", "odul": 400},
]

var game: Game
var day := 0
var list: Array = []            # [{id, start, done}]
var _prev_hours := -1.0
var _check_t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


static func entry(id: String) -> Dictionary:
	for e: Dictionary in POOL:
		if e.id == id:
			return e
	return {}


func _stat(key: String) -> float:
	return float(game.stats.get(key, 0))


## Yeni günün üç görevi (dünkülerden farklı olmaya çalışır).
func new_day(quiet := false) -> void:
	day += 1
	var old: Array = list.map(func(c: Dictionary) -> String: return String(c.id))
	var ids: Array = POOL.map(func(e: Dictionary) -> String: return String(e.id))
	var fresh := ids.filter(func(i: String) -> bool: return not old.has(i))
	if fresh.size() < COUNT:
		fresh = ids
	var picks: Array = []
	while picks.size() < COUNT:
		var id: String = fresh[_rng.randi() % fresh.size()]
		if not picks.has(id):
			picks.append(id)
	list.clear()
	for id: String in picks:
		list.append({"id": id, "start": _stat(String(entry(id).stat)), "done": false})
	if not quiet:
		game.hud.show_message("Yeni gün: günlük görevler yenilendi (Esc menüsünde).")
	print("[gunluk] gun %d: %s" % [day, ", ".join(picks)])


func progress(c: Dictionary) -> float:
	return _stat(String(entry(String(c.id)).stat)) - float(c.start)


func text(c: Dictionary) -> String:
	var e := entry(String(c.id))
	var n := int(e.n)
	var shown := Economy.fmt(n).substr(1) if n >= 1000 else str(n)
	var t := String(e.ad) % shown if String(e.ad).contains("%s") else String(e.ad)
	if bool(c.done):
		return "[TAMAM] " + t
	var p := clampf(progress(c), 0.0, float(n))
	var ps := ("%.1f" % p) if String(e.stat) == "km" else (Economy.fmt(int(p)).substr(1) if n >= 1000 else str(int(p)))
	return "%s  ·  %s/%s  ·  %s" % [t, ps, shown, Economy.fmt(int(e.odul))]


func menu_text() -> String:
	var lines := ["GÜNLÜK GÖREVLER  (gün %d, yenilenme 06:00)" % day]
	for c: Dictionary in list:
		lines.append("·  " + text(c))
	if all_done():
		lines.append("Hepsi tamam! Yarın yenileri gelir.")
	else:
		lines.append("Üçü de bugün biterse ek ödül: %s" % Economy.fmt(ALL_BONUS))
	return "\n".join(lines)


func all_done() -> bool:
	if list.is_empty():
		return false
	for c: Dictionary in list:
		if not bool(c.done):
			return false
	return true


func _physics_process(delta: float) -> void:
	if game.game_state != "play":
		return
	var h := game.daynight.hours
	if _prev_hours >= 0.0:
		var crossed := (_prev_hours < NEW_DAY_HOUR and h >= NEW_DAY_HOUR) or (h < _prev_hours and h >= NEW_DAY_HOUR)
		if crossed:
			new_day()
	_prev_hours = h
	_check_t -= delta
	if _check_t > 0.0:
		return
	_check_t = 0.5
	check()


func check() -> void:
	for c: Dictionary in list:
		if bool(c.done):
			continue
		var e := entry(String(c.id))
		if progress(c) >= float(e.n) - 0.0001:
			c.done = true
			var r := int(e.odul)
			game.economy.add(r)
			game.stats["gunluk"] = int(game.stats.get("gunluk", 0)) + 1
			var msg := "Günlük görev tamam: %s  ·  +%s" % [text(c).trim_prefix("[TAMAM] "), Economy.fmt(r)]
			if all_done():
				game.economy.add(ALL_BONUS)
				msg += "   ·   Üçü de tamam, ek ödül +%s" % Economy.fmt(ALL_BONUS)
			game.hud.show_message(msg)
			game.hud.flash_big("GÜNLÜK GÖREV", Color(0.55, 0.9, 1.0), 1.1)
			Sfx.play("mission_pass", Vector3.INF, -6.0)
			print("[gunluk] tamam: %s" % c.id)


func get_state() -> Dictionary:
	return {"gun": day, "liste": list.duplicate(true)}


func set_state(d: Variant) -> void:
	list.clear()
	day = 0
	_prev_hours = -1.0
	if d is Dictionary and (d as Dictionary).has("liste"):
		day = int((d as Dictionary).get("gun", 1))
		for c: Variant in (d as Dictionary).get("liste", []):
			if not c is Dictionary:
				continue
			var cd := c as Dictionary
			var id := String(cd.get("id", ""))
			if not entry(id).is_empty():
				list.append({"id": id, "start": float(cd.get("start", 0.0)), "done": bool(cd.get("done", false))})
	if list.is_empty():
		new_day(true)
