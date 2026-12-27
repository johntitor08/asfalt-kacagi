class_name Achievements
extends Node
## Başarımlar ve unvanlar: istatistiklerden izlenir. Açılan her başarım para verir, sayısı arttıkça unvan değişir
## (Esc menüsünde "Başarımlar").

const PAY := 500
## [kimlik, ad, açıklama, istatistik (ya da "@" ile başlayan özel ölçü), gereken]
const LIST := [
	["ilk_gorev", "İlk iş", "Bir görev tamamla", "gorev", 1],
	["gorev25", "Profesyonel", "25 görev tamamla", "gorev", 25],
	["taksi10", "Şehrin şoförü", "Taksiyle 10 yolcu taşı", "taksi", 10],
	["yaris5", "Asfalt ustası", "5 sokak yarışını birinci bitir", "yaris_birinci", 5],
	["km100", "Yolların sahibi", "100 km yol yap", "km", 100],
	["kacis5", "Kaypak", "Polisi 5 kez atlat", "kacis", 5],
	["amfora", "Derinlerin sesi", "Derin Mavi'deki 8 amforayı çıkar", "amfora", 8],
	["inci", "İnci avcısı", "15 inci topla", "inci", 15],
	["slalom", "Altın iniş", "Kayakta altın madalya kazan", "kayak_altin", 1],
	["cig", "Çığdan hızlı", "Zirveden kopan çığdan kurtul", "cig", 1],
	["heli", "Gökyüzünden kaçış", "Polis helikopterini atlat", "heli_atlatma", 1],
	["barikat", "Barikat tanımaz", "3 polis barikatını aş", "barikat_gecis", 3],
	["zengin", "Para para para", "Cebinde $50.000 olsun", "@para", 50000],
	["isletme", "Patron", "3 işletmenin sahibi ol", "@isletme", 3],
	["makas", "Makasçı", "Motosikletle 30 makas at", "moto_makas", 30],
	["rampa", "Uçan araba", "Rampalardan 10 atlayış yap", "rampa_atlayis", 10],
	["balik", "Rastgele!", "20 balık tut", "balik", 20],
	["deniz", "Can simidi", "Denizde 3 kişiyi kurtar", "deniz_kurtarma", 3],
	["hayvan", "Sokakların dostu", "10 kez sokak hayvanı sev", "hayvan_sev", 10],
	["feribot", "Karşı kıyı", "Feribotla boğazı geç", "feribot", 1],
	["kaplica", "Suyun şifası", "Karçam kaplıcasına gir", "kaplica", 1],
	["pilot", "Melek pilot", "Hava ambulansıyla 3 hasta taşı", "hava_ambulans", 3],
	["parasut", "Boşluğa adım", "Helikopterden paraşütle atla", "parasut", 1],
	["posta", "Uçan postacı", "Deniz uçağıyla 10 posta çuvalını adresine ulaştır", "posta", 10],
	["dolap", "Yukarıdan bakmak", "Dönme dolaba bin", "dolap", 1],
	["usta5", "Ustanın eseri", "Bir silahı +5 yap", "@usta", 5],
	["kesif", "Gezgin", "12 yer keşfet", "@yer", 12],
	["hikaye5", "Sayfa sayfa", "Hikâyenin ilk 5 bölümünü bitir", "@hikaye", 5],
	["hikaye", "Kayıp Defter", "Hikâyeyi bitir", "@hikaye", 10],
	["itfaiye", "Ateşle dans", "10 yangın söndür", "itfaiye_sondurulen", 10],
	["vurgun", "Vurgun", "Bir büyük soygunun ganimetini Zula'ya getir", "buyuk_soygun", 1],
	["temiz_is", "Temiz iş", "Alarm çaldırmadan bir büyük soygun yap", "temiz_soygun", 1],
	["kule_bank", "Kasa ustası", "Kule Bank'ı soy", "kule_soygun", 1],
	["havaray", "Raydaki usta", "Havarayla bir tam tur sür", "havaray_tur", 1],
	["zombi50", "Mezarcı", "Adalarda 50 zombi devir", "zombi", 50],
	["suru5", "Şafağa kadar", "Gece sürüsünün 5 dalgasını temizle", "suru_rekor", 5],
	["ejderha", "Ejderha avcısı", "Kızıltepe'nin ejderhasını düşür", "ejderha", 1],
	["hazine", "Define avcısı", "Canavar adalarının 3 hazinesini de aç", "hazine", 3],
	["eser", "Koleksiyoncu", "8 kadim eserin hepsini bul", "@eser", 8],
	["yumruk", "Demir yumruk", "Yumrukla 10 kişiyi nakavt et", "nakavt", 10],
	["kulup", "Ringin kralı", "Dövüş kulübünün beş rakibini de yen", "@kulup", 5],
	["hurda_krali", "Hurda kralı", "Hurda Arenası'nın dört ligini de kazan", "@derbi", 4],
	["magara", "Mağaracı", "Üç mağaranın da dibindeki sandığı aç", "magara_sandik", 3],
	["firtina", "Fırtına avcısı", "Bir hortum avında altın madalya al", "firtina_altin", 1],
	["hortum", "Göğün ortasında", "Hortumla havalan ve sağ in", "hortum_ucus", 1],
	["firar", "Kuş uçtu", "Kayalık Cezaevi'nden kaç", "firar", 1],
	["firar_yol", "Her yol çıkar", "Tünelden, kapıdan, surdan ve tel çitten kaç", "@firar", 4],
	["tir", "Uzun yol", "Tırla 10 yük teslim et", "tir_teslim", 10],
	["tir_usta", "Usta tırcı", "Beş yük türünün hepsini üç yıldızla teslim et", "tir_yildiz", 15],
	["gol", "Filelere bak", "Halı sahada 10 gol at", "gol", 10],
	["hat_trick", "Üçledi", "Bir maçta 3 gol at", "gol_mac", 3],
	["kupa", "Mahallenin gururu", "Mahalle Kupası'nı kazan", "@kupa", 6],
	["yildirim", "Eller havada", "Yıldırım'da 1000 puan topla", "yildirim_rekor", 1000],
	["nisanci", "Panayır nişancısı", "Atış poligonunda 2000 puan yap", "poligon_rekor", 2000],
	["tampon", "Tampon tampona", "Çarpışan arabalarda 3 kez birinci ol", "carpisan_birinci", 3],
	["buyuk_odul", "Büyük ödül", "Ödül gişesinden çarpışan arabayı al", "lunapark_araba", 1],
	["kafadar", "Yol arkadaşı", "Arabana aldığın 5 kişiyi memnun et", "kafadar", 5],
	["sorf", "Araba sörfçüsü", "Giden bir arabanın üstünde tek seferde 500 m git", "araba_sorf_rekor", 500],
]
const TITLES := [[0, "Acemi"], [3, "Sokak Çocuğu"], [7, "Tanınan Yüz"], [12, "Şehrin Kurdu"], [17, "Efsane"], [21, "Asfalt Kralı"]]

var game: Game
var enabled := true            # false (testler): kendiliğinden ödül verilmez
var done: Array = []
var _t := 1.0


func value(key: String) -> float:
	match key:
		"@para":
			return float(game.economy.money)
		"@isletme":
			return float(game.business.owned_count())
		"@usta":
			return float(game.poyraz.smith.levels.max())
		"@yer":
			return float(game.poyraz.explore.found.size())
		"@hikaye":
			return float(game.story.chapter)
		"@kulup":
			return float(game.club.level)
		"@derbi":
			return float(game.derby.level)
		"@kupa":
			return float(game.football.level)
		"@firar":
			return float(game.prison.routes_done())
		"@eser":
			return float(game.poyraz.explore.relics.size())
	return float(game.stats.get(key, 0))


func title() -> String:
	var t := ""
	for r: Array in TITLES:
		if done.size() >= int(r[0]):
			t = r[1]
	return t


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or not enabled or game.game_state != "play":
		return
	_t = 4.0 if check() else 1.0


## Hak edilen ilk başarımı verir; haberler üst üste binmesin diye her çağrıda en çok bir tane.
func check() -> bool:
	for a: Array in LIST:
		if done.has(a[0]) or value(a[3]) < float(a[4]):
			continue
		var before := title()
		done.append(a[0])
		game.economy.add(PAY)
		Sfx.play("star_up", Vector3.INF, -6.0, 1.3)
		var extra := "   Yeni unvan: %s" % title() if title() != before else ""
		game.hud.show_message("Başarım: %s   +%s%s" % [a[1], Economy.fmt(PAY), extra])
		print("[basarim] %s (%s)" % [a[0], title()])
		return true
	return false


func menu_text() -> String:
	var out := "UNVANIN: %s   ·   %d/%d\n" % [title(), done.size(), LIST.size()]
	for a: Array in LIST:
		if done.has(a[0]):
			out += "\n✓  %s" % a[1]
		else:
			var v := minf(value(a[3]), float(a[4]))
			out += "\n·   %s: %s%s" % [a[1], a[2], "  (%d/%d)" % [int(v), int(a[4])] if int(a[4]) > 1 else ""]
	return out


## Kayıtta başarım yoksa (eski kayıt) önceden hak edilenler sessizce ve parasız açılır.
func set_state(v: Variant) -> void:
	done.clear()
	for a: Array in LIST:
		if (v is Array and (v as Array).has(a[0])) or (not v is Array and value(a[3]) >= float(a[4])):
			done.append(a[0])
