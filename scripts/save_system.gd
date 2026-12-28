class_name SaveSystem
extends Node
## Kayıt yuvaları: "oto" (otomatik kayıt) + 3 elle kayıt yuvası. Her yuva ayrı bir dosya.
## Oyun durumunu Game.capture_state() verir, Game.apply_state() geri yükler.
## Otomatik kayıt: görev bitince, 2 dakikada bir, ana menüye dönerken ve çıkarken.
## Yazma önce geçici dosyaya yapılır, önceki kayıt .yedek olarak kalır: yazarken kapanan oyun kaydı bozmaz.
## Aranırken ya da görev sürerken kayıt yapılamaz (yüklenince kovalamaca/görev yarıda kalmasın).

const VERSION := 1
const SLOTS := ["oto", "1", "2", "3"]
const AUTOSAVE_EVERY := 120.0

var game: Game
var prefix := "user://kayit_"
var enabled := true
var _auto_t := 0.0


func path(slot: String) -> String:
	return "%s%s.cfg" % [prefix, slot]


static func slot_title(slot: String) -> String:
	return "Otomatik kayıt" if slot == "oto" else "Yuva %s" % slot


func backup_path(slot: String) -> String:
	return path(slot) + ".yedek"


func exists(slot: String) -> bool:
	return FileAccess.file_exists(path(slot)) or FileAccess.file_exists(backup_path(slot))


## Dosya var ama ne kendisi ne yedeği okunabiliyor.
func unreadable(slot: String) -> bool:
	return exists(slot) and _read(slot) == null


static func _read_file(p: String) -> ConfigFile:
	if not FileAccess.file_exists(p):
		return null
	var cf := ConfigFile.new()
	return cf if cf.load(p) == OK and cf.has_section("oyun") else null


## Yuvanın kaydı; bozuksa ya da yoksa yedeği. İkisi de okunamazsa null.
func _read(slot: String) -> ConfigFile:
	var cf := _read_file(path(slot))
	return cf if cf != null else _read_file(backup_path(slot))


## Yarım kalan yazma eski kaydı bozmasın: geçici dosyaya yaz, denetle, sonra yer değiştir.
func _write(slot: String, cf: ConfigFile) -> bool:
	var p := path(slot)
	var tmp := p + ".gecici"
	if cf.save(tmp) != OK or _read_file(tmp) == null:
		return false
	if _read_file(p) != null:  # bozuk dosya sağlam yedeğin üstüne geçmesin
		if FileAccess.file_exists(backup_path(slot)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path(slot)))
		if _rename(p, backup_path(slot)) != OK:
			return false
	elif FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	return _rename(tmp, p) == OK


static func _rename(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))


## Yuva özeti: {zaman, tarih, para, sure, gorev, aracta}. Boşsa {}.
func info(slot: String) -> Dictionary:
	var cf := _read(slot)
	if cf == null:
		return {}
	var stats: Dictionary = cf.get_value("oyun", "istatistik", {})
	return {
		"zaman": float(cf.get_value("oyun", "zaman", 0.0)),
		"tarih": String(cf.get_value("oyun", "tarih", "")),
		"para": int(cf.get_value("oyun", "para", 0)),
		"sure": float(cf.get_value("oyun", "oynama_suresi", 0.0)),
		"gorev": int(stats.get("gorev", 0)),
		"aracta": bool(cf.get_value("oyun", "aracta", true)),
	}


## En son kaydedilen yuva ("" yoksa).
func latest() -> String:
	var best := ""
	var bt := -1.0
	for s: String in SLOTS:
		var inf := info(s)
		if not inf.is_empty() and float(inf.zaman) > bt:
			bt = inf.zaman
			best = s
	return best


static func fmt_time(secs: float) -> String:
	var m := int(secs / 60.0)
	if m < 60:
		return "%d dk" % m
	return "%d sa %d dk" % [m / 60, m % 60]


## Yuva düğmesinde görünen tek satır.
func describe(slot: String) -> String:
	var inf := info(slot)
	if inf.is_empty():
		return "%s   —   %s" % [slot_title(slot), "okunamıyor" if exists(slot) else "boş"]
	var date := String(inf.tarih).replace("T", " ")
	if date.length() >= 16:
		date = "%s.%s %s" % [date.substr(8, 2), date.substr(5, 2), date.substr(11, 5)]
	return "%s   ·   %s   ·   %s   ·   %d görev   ·   %s" % [slot_title(slot), Economy.fmt(inf.para), fmt_time(inf.sure), inf.gorev, date]


## Kayıt neden yapılamaz? ("" = yapılabilir)
func block_reason() -> String:
	if not (game.game_state in ["play", "home"]):
		return "Şu an kayıt yapılamaz."
	if game.life.working:
		return "Mesai sürerken kayıt yapılamaz."
	if game.wanted.stars > 0:
		return "Aranırken kayıt yapılamaz. Önce polisi atlat."
	if game.sea.race.active or game.sea.rescue.active:
		return "Deniz işi sürerken kayıt yapılamaz."
	if OnFoot.under(game.walker):
		return "Su altındayken kayıt yapılamaz."
	if game.air.job() != null:
		return "Hava işi sürerken kayıt yapılamaz."
	if game.story.active:
		return "Hikâye bölümü sürerken kayıt yapılamaz."
	if game.heist.active:
		return "Soygun sürerken kayıt yapılamaz."
	if game.derby.active:
		return "Arenada maç sürerken kayıt yapılamaz."
	if game.football.active:
		return "Maç sürerken kayıt yapılamaz."
	if game.lunapark.active:
		return "Oyuncaktayken kayıt yapılamaz."
	if game.prison.active:
		return "Cezaevindeyken ve firar ederken kayıt yapılamaz."
	if game.haul.active:
		return "Yük taşırken kayıt yapılamaz."
	if game.poyraz.storm.active:
		return "Fırtına avı sürerken kayıt yapılamaz."
	if game.fire.active:
		return "İtfaiye nöbeti sürerken kayıt yapılamaz."
	if game.metro.busy():
		return "Havaraydayken kayıt yapılamaz."
	if game.missions.active:
		return "Görev sürerken kayıt yapılamaz."
	return ""


func save(slot: String) -> bool:
	if not enabled or block_reason() != "":
		return false
	var cf := ConfigFile.new()
	var d := game.capture_state()
	for k: String in d.keys():
		cf.set_value("oyun", k, d[k])
	cf.set_value("oyun", "surum", VERSION)
	cf.set_value("oyun", "zaman", Time.get_unix_time_from_system())
	cf.set_value("oyun", "tarih", Time.get_datetime_string_from_system(false, false))
	var ok := _write(slot, cf)
	print("[kayit] %s -> %s" % [slot, "tamam" if ok else "HATA"])
	_auto_t = 0.0
	return ok


func load_slot(slot: String) -> bool:
	var cf := _read(slot)
	if cf == null:
		return false
	var d := {}
	for k in cf.get_section_keys("oyun"):
		d[k] = cf.get_value("oyun", k)
	game.apply_state(d)
	print("[kayit] yuklendi: %s" % slot)
	_auto_t = 0.0
	return true


func delete_slot(slot: String) -> void:
	for p: String in [path(slot), backup_path(slot)]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


## Önceki sürümün tek dosyalık kaydını (para, silahlar, müzik sesi) otomatik kayda taşır.
## Eski dosya kayit_tasindi.cfg adıyla saklanır.
func migrate_old(old_path := "user://kayit.cfg") -> void:
	if not FileAccess.file_exists(old_path):
		return
	var old := ConfigFile.new()
	if old.load(old_path) != OK:
		return
	if old.has_section_key("ayar", "muzik") and Settings.inst:
		Settings.inst.set_value("music", float(old.get_value("ayar", "muzik", 0.7)))
	if not exists("oto") and (old.has_section("oyun") or old.has_section("silah")):
		var d := game.capture_state()
		d["para"] = int(old.get_value("oyun", "para", d["para"]))
		if old.has_section("silah"):
			var own := []
			var mg := []
			var rs := []
			for i in Arsenal.W.size():
				own.append(bool(old.get_value("silah", "var_%d" % i, i == 0)))
				mg.append(int(old.get_value("silah", "sarjor_%d" % i, 0)))
				rs.append(int(old.get_value("silah", "yedek_%d" % i, 0)))
			d["silah_var"] = own
			d["silah_sarjor"] = mg
			d["silah_yedek"] = rs
			d["silah_secili"] = int(old.get_value("silah", "secili", 0))
		var cf := ConfigFile.new()
		for k: String in d.keys():
			cf.set_value("oyun", k, d[k])
		cf.set_value("oyun", "surum", VERSION)
		cf.set_value("oyun", "zaman", Time.get_unix_time_from_system())
		cf.set_value("oyun", "tarih", Time.get_datetime_string_from_system(false, false))
		if not _write("oto", cf):
			return  # eski dosya yerinde kalsın, sonraki açılışta yeniden denenir
		print("[kayit] eski kayit otomatik kayda tasindi")
	DirAccess.rename_absolute(ProjectSettings.globalize_path(old_path), ProjectSettings.globalize_path(old_path.replace(".cfg", "_tasindi.cfg")))


## Koşullar uygunsa sessizce otomatik kaydeder.
func autosave() -> bool:
	if save("oto"):
		game.hud.show_radio("Oyun otomatik kaydedildi")
		if game.home.inside:
			game.home.ui.saved()
		return true
	return false


func _process(delta: float) -> void:
	if game == null or not (game.game_state in ["play", "home"]) or get_tree().paused:
		return
	_auto_t += delta
	if _auto_t >= AUTOSAVE_EVERY:
		_auto_t = AUTOSAVE_EVERY - 15.0  # uygun değilse 15 sn sonra yeniden dene
		autosave()
