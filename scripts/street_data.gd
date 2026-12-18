class_name StreetData
extends RefCounted
## Sokak hayatının verileri: satıcılar, adı olan hayvanlar, selamlar ve sohbetler (StreetLife kullanır).

## Mahalleye göre bir blokta bulunma olasılığı: [satıcı, sohbet, adsız hayvan]
const DENSITY := [[0.45, 0.6, 0.15], [0.8, 0.95, 0.4], [0.3, 0.3, 0.25], [0.15, 0.25, 0.25], [0.3, 0.45, 0.3]]
## can: yiyince dolan can, saat: açık olduğu saatler, boy: tezgâhın çarpışma kutusu
const VENDORS := {
	"simit": {"model": "simit_arabasi", "ad": "Simitçi", "mal": "Simit", "fiyat": 10, "can": 20, "saat": Vector2(6, 19), "tente": Color(0.85, 0.2, 0.15),
		"ses": ["Taze simit!", "Gevrek simit, sıcak sıcak!", "Susamı bol, simitçi geldi!"], "boy": Vector3(1.7, 0.95, 0.75)},
	"kestane": {"model": "kestane_arabasi", "ad": "Kestaneci", "mal": "Kestane", "fiyat": 15, "can": 25, "saat": Vector2(16, 1), "tente": Color(0.85, 0.45, 0.1),
		"ses": ["Közde kestane var!", "Sıcacık kestane!", "Kestaneler patladı, gel!"], "boy": Vector3(1.3, 0.95, 0.75)},
	"balik": {"model": "balik_tezgahi", "ad": "Balıkçı", "mal": "Balık ekmek", "fiyat": 40, "can": 60, "saat": Vector2(11, 23), "tente": Color(0.12, 0.35, 0.7),
		"ses": ["Balık ekmek, buyurun!", "Denizden yeni çıktı!", "Soğanı bol olsun mu?"], "boy": Vector3(2.0, 0.95, 0.8)},
	"cicek": {"model": "cicek_tezgahi", "ad": "Çiçekçi", "mal": "Çiçek", "fiyat": 25, "can": 0, "saat": Vector2(8, 20), "tente": Color(0.2, 0.55, 0.3),
		"ses": ["Çiçek var, taze çiçek!", "Sevdiklerinize bir demet?", "Karanfiller mis gibi!"], "boy": Vector3(1.85, 0.9, 0.85)},
}
const VENDOR_MIX := [["simit", "kestane", "cicek", "simit"], ["simit", "kestane", "balik", "cicek"], ["balik", "simit", "balik", "kestane"],
	["simit", "simit", "simit", "kestane"], ["cicek", "simit", "cicek", "kestane"]]
const CUP_BLOCKS := [Vector2i(1, 3), Vector2i(3, 1), Vector2i(3, 2), Vector2i(6, 5), Vector2i(8, 7)]
## Adı olan sokak hayvanları: [ad, köpek mi, mahalle, tüy]
const FRIENDS := [["Pamuk", false, City.CARSI, 3], ["Duman", false, City.CARSI, 1], ["Tekir", false, City.CARSI, 4], ["Zeytin", false, City.CARSI, 2],
	["Boncuk", false, City.MERKEZ, 0], ["Limon", false, City.MERKEZ, 0], ["Gece", false, City.MERKEZ, 2], ["Karamel", false, City.BAHCE, 0],
	["Minnoş", false, City.BAHCE, 3], ["Fındık", false, City.BAHCE, 4], ["Mırmır", false, City.LIMAN, 1], ["Hamsi", false, City.LIMAN, 3],
	["Karabaş", true, City.SANAYI, 1], ["Çomar", true, City.SANAYI, 0], ["Dümen", true, City.LIMAN, 2], ["Tarçın", true, City.BAHCE, 3],
	["Fıstık", true, City.BAHCE, 0], ["Kont", true, City.MERKEZ, 1]]

const GREET := ["Selam!", "Merhaba!", "İyi günler!", "Hayırlı işler!", "Nasılsın?", "Hoş geldin mahalleye.", "Ayaküstü görüştük, iyi oldu.", "Eyvallah."]
const GREET_NIGHT := ["İyi geceler!", "Geç oldu, dikkat et.", "Bu saatte sokaklar bir başka.", "Uyku tutmadı, hava alıyorum."]
const GREET_RAIN := ["Islanacaksın!", "Şemsiyemi evde unuttum...", "Ne yağdı be!", "Yollar kaygan, dikkat et."]
const GREET_WANTED := ["Polis seni arıyor!", "Ben bir şey görmedim!", "Uzak dur, başım belaya girmesin!"]
## Sohbetler: sırayla söylenen sözler. Bir kısmı oyundaki işlere ipucu verir.
const TALKS := [
	["Geceleri Liman'da bir şeyler dönüyor.", "Kaçakçılardır. Polis kontrol noktası kurmuş.", "Aman bulaşma."],
	["Dün rampadan uçan arabayı gördün mü?", "Gördüm, yere çakılacak sandım!", "Meğer rekor deniyormuş."],
	["Çay içelim mi?", "Olur, bu sefer ben ısmarlıyorum.", "Geçen sefer de öyle demiştin..."],
	["Yine kapkaç olmuş.", "Çantayı getirene ödül vermişler.", "İyi insanlar da var."],
	["Atölyede patlamaz lastik satıyorlar.", "Çivili şeride birebir diyorlar.", "Pahalı mı?"],
	["Maç kaç kaç bitti?", "Sorma, son dakikada yedik.", "Hakem hakem değil ki!"],
	["Bu kediler sokağın sahibi.", "Simit verirsen peşinden ayrılmıyor.", "Pamuk'u gördün mü hiç?"],
	["Saat kulesinin fotoğrafını çektin mi?", "Her simge yere para veriyorlarmış.", "Makineyi getireyim bari."],
	["Bardakçıya elli dolar kaptırdım.", "Gözünü bilyeden ayırmayacaksın.", "Eli çok hızlı!"],
	["Kiralar uçtu yine.", "Yeşiltepe'de ev bakıyoruz.", "Orası da kalmadı ki."],
	["Hız kamerası flaşı patladı, çok iyi çıkmışım.", "Onlar hızlı geçene para veriyormuş.", "Şaka yapıyorsun!"],
	["Trafik bugün fena.", "Taksiciler de müşteri seçiyor.", "Yürümek en iyisi."],
]
const BENCH_LINES := ["Biraz soluklanayım.", "Güvercinleri izliyorum.", "Oh, ayaklarım dinlendi.", "Bekliyorum, gelir birazdan."]
