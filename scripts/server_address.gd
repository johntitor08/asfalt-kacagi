class_name ServerAddress
extends RefCounted
## Resmî sunucunun adresi. Sunucu bilgisayarı bir Cloudflare tüneliyle wss:// adresine açılır; adres tünel
## her başladığında değişir. deploy/web-tunel.sh güncel adresi gist dosyasına yazar, oyun oradan okur.

const GIST_ID := "381f11f78aba653c84a6ff5d2a8ae110"
const FILE_NAME := "asfalt.json"


## Elle yazılan adresi tamamlar: "192.168.1.20" -> "ws://192.168.1.20:7860".
static func normalize(text: String) -> String:
	var a := text.strip_edges()
	if a == "" or a.begins_with("ws://") or a.begins_with("wss://"):
		return a
	if not a.contains(":"):
		a += ":%d" % Net.DEFAULT_PORT
	return "ws://" + a


## Geliştirme: oyun bu bilgisayardan (localhost) açıldıysa ?sunucu=ws://... adresi kullanılır.
static func _local_override() -> String:
	if not WebPort.on():
		return ""
	var v: Variant = JavaScriptBridge.eval("['localhost','127.0.0.1'].includes(location.hostname) ? (new URLSearchParams(location.search).get('sunucu') || '') : ''", true)
	return str(v) if v != null else ""


## Sonuç done(adres) ile döner; sunucu yayında değilse adres boştur.
static func fetch(parent: Node, done: Callable) -> void:
	var local := _local_override()
	if local != "":
		done.call(local)
		return
	var req := HTTPRequest.new()
	req.timeout = 8.0
	parent.add_child(req)
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		req.queue_free()
		var address := ""
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
			if parsed is Dictionary:
				address = str((parsed as Dictionary).get("wss", ""))
		done.call(address if address.begins_with("wss://") else ""))
	var url := "https://gist.githubusercontent.com/johntitor08/%s/raw/%s?t=%d" % [GIST_ID, FILE_NAME, int(Time.get_unix_time_from_system())]
	if req.request(url) != OK:
		req.queue_free()
		done.call("")
