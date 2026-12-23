class_name Settings
extends Node
## Oyuncu ayarları (ses kanalları, fare ve direksiyon hassasiyeti, görüntü). Oyun kayıtlarından ayrı
## bir dosyada tutulur; değişiklik anında uygulanır ve kaydedilir.

const PATH := "user://ayarlar.cfg"
const DEFAULTS := {
	"master": 0.9, "music": 0.7, "sfx": 0.9, "ambient": 0.8,
	"mouse": 1.0, "steer": 1.0, "fullscreen": false, "shadows": true, "vsync": true,
	"quality": 4,  # Quality.AUTO: kare hızına göre
	"ready_models": true,  # hazır model paketi (Kenney); oyun açılırken okunur
	"karakter": {},  # son tasarlanan karakter (PlayerLook): tasarım ekranı ve kaydı olmayan online oyuncu bununla başlar
	"online_ad": "", "online_adres": "",  # online oyundaki ad; boş adres: resmî sunucu
}
const BUS_OFFSET := {"Master": 0.0, "Music": -2.0, "SFX": 0.0, "Ambient": -6.0}

static var inst: Settings
static var mouse_sens := 1.0  # ChaseCamera okur
static var steer_sens := 1.0  # PlayerController okur

var path := PATH
var persist := true
var values := DEFAULTS.duplicate()


func _ready() -> void:
	inst = self
	load_file()
	apply()


func _exit_tree() -> void:
	if inst == self:
		inst = null


func get_value(key: String) -> Variant:
	return values.get(key, DEFAULTS.get(key))


func set_value(key: String, v: Variant) -> void:
	values[key] = v
	apply()
	save_file()


func apply() -> void:
	_bus("Master", float(values.master))
	_bus("Music", float(values.music))
	_bus("SFX", float(values.sfx))
	_bus("Ambient", float(values.ambient))
	mouse_sens = float(values.mouse)
	steer_sens = float(values.steer)
	if Quality.inst:
		Quality.inst.refresh()
	if DisplayServer.get_name() == "headless":
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if values.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	var cur := DisplayServer.window_get_mode()
	var is_full := cur == DisplayServer.WINDOW_MODE_FULLSCREEN or cur == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if bool(values.fullscreen) != is_full:
		DisplayServer.window_set_mode(want)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)


func _bus(bus_name: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, v <= 0.001)
	var db := linear_to_db(maxf(v, 0.001)) + float(BUS_OFFSET[bus_name])
	if bus_name == "Master" and WebPort.on():
		db -= 5.0  # tarayıcıda ana kanaldaki sınırlayıcı işlemez: sesler üst üste binince cızırdamasın
	AudioServer.set_bus_volume_db(i, db)


func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return
	for k: String in DEFAULTS.keys():
		values[k] = cf.get_value("ayar", k, DEFAULTS[k])
	if WebPort.on():
		values["fullscreen"] = false  # tarayıcı tam ekrana yalnızca tıklamayla geçer


func save_file() -> void:
	if not persist:
		return
	var cf := ConfigFile.new()
	for k: String in values.keys():
		cf.set_value("ayar", k, values[k])
	cf.save(path)
