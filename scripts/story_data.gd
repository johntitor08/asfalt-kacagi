class_name StoryData
extends RefCounted
## "Kayıp Defter": hikâye modunun kişileri, yerleri ve bölümleri (Story oynatır).
##
## Bölüm: ad, veren (kişi), yer (kişinin durduğu yer), giris (konuşma), asama (aşamalar), odul.
## Aşama türleri ("t"):
##   konus   kim, yer, metin [, yan: yanında duranlar, sure]     git yanına, E ile konuş
##   git     yer, r [, arac: araba/tekne/heli, yolcu, takipci: peşine düşen araç sayısı, sure, metin: yolda telsiz]
##   bindir  kim, yer                                           arabayla yanaş, yolcu binsin
##   al      yer ya da "@arac" (durdurulan araç), esya          yaya olarak E ile al
##   kov     tur, renk, hiz, sure                               kaçan aracı etkisiz bırak
##   izle    rota, renk, tur                                    fark edilmeden takip et
##   catis   bekci: [[a, b, yol, yan], ...] [, saldir]          silahlı adamları etkisiz bırak
##   topla   yerler, sure                                       denizden kasa topla (tekneyle)
##   yakala  kim                                                yaya kaçanı yere düşür
##   yildiz  n                                                  polis peşine düşer (konuşmak için atlatmak gerekir)
##   telsiz  metin                                              yolda dinlenen konuşma, oyunu durdurmaz
##   sahne   kisiler: [[kim, yer], ...], metin                  uzaktan izlenen konuşma
##   secim   metin, secenek                                     iki yoldan biri (sonu belirler)
## Aşamada "cp": yer varsa başarısız olunca bölüm oradan sürer. "silah": true tabanca ve mermi verir.

const COLOR := Color(0.45, 1.0, 0.85)

const PEOPLE := {
	"sen": {"ad": "SEN", "isim": "Sen", "renk": Color(0.92, 0.94, 1.0)},
	"nermin": {"ad": "NERMİN USTA", "isim": "Nermin Usta", "renk": Color(1.0, 0.72, 0.35), "model": "character-female-b", "gomlek": Color(0.16, 0.3, 0.5), "pantolon": Color(0.16, 0.3, 0.5),
		"ten": Color(0.85, 0.65, 0.5), "sac": Color(0.6, 0.6, 0.6), "bicim": HumanModel.HAIR_BUN, "boy": 0.96},
	"tamer": {"ad": "TAMER", "isim": "Tamer", "renk": Color(0.6, 0.9, 0.5), "model": "character-worker", "gomlek": Color(0.3, 0.6, 0.35), "pantolon": Color(0.25, 0.3, 0.45),
		"ten": Color(0.95, 0.78, 0.65), "sac": Color(0.22, 0.14, 0.08), "bicim": HumanModel.HAIR_CAP, "boy": 0.97},
	"hidir": {"ad": "KAPTAN HIDIR", "isim": "Kaptan Hıdır", "renk": Color(0.5, 0.82, 1.0), "model": "character-male-e", "gomlek": Color(0.12, 0.2, 0.36), "pantolon": Color(0.4, 0.35, 0.28),
		"ten": Color(0.72, 0.52, 0.38), "sac": Color(0.8, 0.8, 0.8), "bicim": HumanModel.HAIR_CAP, "boy": 1.02},
	"selin": {"ad": "SELİN", "isim": "Selin", "renk": Color(1.0, 0.6, 0.75), "model": "character-female-d", "gomlek": Color(0.75, 0.3, 0.15), "pantolon": Color(0.15, 0.15, 0.2),
		"ten": Color(0.85, 0.65, 0.5), "sac": Color(0.12, 0.08, 0.05), "bicim": HumanModel.HAIR_LONG, "boy": 1.0},
	"yusuf": {"ad": "YUSUF", "isim": "Yusuf", "renk": Color(0.95, 0.9, 0.55), "model": "character-male-a", "gomlek": Color(0.55, 0.35, 0.25), "pantolon": Color(0.15, 0.15, 0.2),
		"ten": Color(0.85, 0.65, 0.5), "sac": Color(0.08, 0.06, 0.05), "bicim": HumanModel.HAIR_SHORT, "boy": 1.02},
	"aras": {"ad": "KOMİSER ARAS", "isim": "Komiser Aras", "renk": Color(0.6, 0.7, 1.0), "model": "character-female-f", "gomlek": Color(0.2, 0.2, 0.24), "pantolon": Color(0.12, 0.12, 0.14),
		"ten": Color(0.95, 0.78, 0.65), "sac": Color(0.42, 0.28, 0.14), "bicim": HumanModel.HAIR_BUN, "boy": 1.0},
	"cevat": {"ad": "CEVAT DEMİR", "isim": "Cevat Demir", "renk": Color(1.0, 0.45, 0.4), "model": "character-male-f", "gomlek": Color(0.1, 0.1, 0.11), "pantolon": Color(0.08, 0.08, 0.1),
		"ten": Color(0.95, 0.78, 0.65), "sac": Color(0.3, 0.3, 0.3), "bicim": HumanModel.HAIR_BALD, "boy": 1.05},
}

## Kaldırım noktaları: [a kavşağı, b kavşağı, a'dan uzaklık, şeritten sağa]. Ötekiler at() içinde.
const SIDE := {
	"nermin": [Vector2i(10, 12), Vector2i(11, 12), 52.0],
	"tamer": [Vector2i(3, 3), Vector2i(4, 3), 35.0],
	"depo": [Vector2i(13, 5), Vector2i(14, 5), 35.0],
	"bulusma": [Vector2i(5, 13), Vector2i(4, 13), 35.0],
	"bulusma2": [Vector2i(5, 13), Vector2i(4, 13), 37.4],
	"siginak": [Vector2i(2, 13), Vector2i(1, 13), 33.0],
	"dag": [Vector2i(49, 4), Vector2i(48, 4), 26.0],
	"aras_rihtim": [Vector2i(16, 2), Vector2i(16, 3), 50.0],
	"aras": [Vector2i(8, 7), Vector2i(7, 7), 35.0],
	"mercan": [Vector2i(31, 6), Vector2i(30, 6), 45.0],
}

const CHAPTERS := [
	{"ad": "EVE DÖNÜŞ", "isim": "Eve Dönüş", "veren": "nermin", "yer": "nermin", "odul": 500,
		"giris": [
			["nermin", "Gözlerime inanamıyorum. Yusuf'un kardeşi! Üç yıl oldu, neredeydin?"],
			["sen", "Uzaklardaydım. Abimden haber var mı?"],
			["nermin", "Liman soygununu onun üstüne attılar, o gece ortadan kayboldu. Ama Yusuf hırsız değildi."],
			["nermin", "Bir defter tutuyordu. Limandan geçen her kaçak kasayı, arkasında kimin olduğunu yazıyordu."],
			["nermin", "Defterin sayfaları dağılmış. İlki çırağım Tamer'de. Eski Çarşı'da seni bekliyor."],
		],
		"asama": [
			{"t": "konus", "kim": "tamer", "yer": "tamer", "gorev": "Eski Çarşı'da Tamer'i bul", "metin": [
				["tamer", "Sen osun, değil mi? Yusuf abiye ne kadar benziyorsun."],
				["tamer", "Sayfa bu zarfta. Cevat Demir'in adamları da arıyor, oyalanma."],
				["sen", "Cevat Demir kim?"],
				["tamer", "Limanın sahibi gibi dolaşan adam. Gerisini Nermin Usta anlatsın, ben kimseyi görmedim."]]},
			{"t": "konus", "kim": "nermin", "yer": "nermin", "sure": 180.0, "gorev": "Zarfı Nermin Usta'ya yetiştir", "metin": [
				["nermin", "Bu Yusuf'un el yazısı. \"Depo 7, her salı gecesi\" yazmış."],
				["sen", "Demek abim haklıydı."],
				["nermin", "Haklı olmak yetmez evlat, kanıt lazım. Sen biraz soluklan, ben kulak kabartayım."]]},
		]},
	{"ad": "KARA MİNİBÜS", "isim": "Kara Minibüs", "veren": "nermin", "yer": "nermin", "odul": 800,
		"giris": [
			["nermin", "Cevat'ın kara minibüsü bugün şehirde. İçinde defterden koparılmış sayfalar var."],
			["sen", "Şoförle konuşsam?"],
			["nermin", "O şoför konuşmaz, durmaz da. Çarp, sıkıştır, ama o minibüsü durdur."],
		],
		"asama": [
			{"t": "kov", "tur": "van", "renk": Color(0.05, 0.05, 0.06), "hiz": 0.72, "sure": 210.0, "gorev": "Kara minibüsü durdur"},
			{"t": "al", "yer": "@arac", "esya": "zarf", "gorev": "Minibüsteki sayfaları al"},
			{"t": "yildiz", "n": 2, "neden": "Çevredekiler polisi aradı!"},
			{"t": "konus", "kim": "nermin", "yer": "nermin", "gorev": "Sayfaları Nermin Usta'ya götür", "metin": [
				["nermin", "Plakalar, tarihler, paralar... Yusuf hepsini yazmış."],
				["nermin", "Bak, burada Depo 7'nin yeri var. Liman'da, konteynerlerin arasında."],
				["sen", "O zaman sıradaki durak belli."]]},
		]},
	{"ad": "DEPO 7", "isim": "Depo 7", "veren": "nermin", "yer": "nermin", "odul": 1100,
		"giris": [
			["nermin", "Depo 7'nin önünde dört silahlı adam var. Kasa içeride duruyormuş."],
			["nermin", "Şu tabancayı al, mermisi dolu. Açıkta durma, arabayı siper yap."],
			["sen", "Kasada ne var?"],
			["nermin", "Cevat'ın korkusu. Yoksa başına dört kişi dikmezdi."],
		],
		"asama": [
			{"t": "catis", "silah": true, "yer": "depo", "gorev": "Depo 7'nin bekçilerini etkisiz bırak",
				"bekci": [[Vector2i(13, 5), Vector2i(14, 5), 24.0, 5.2], [Vector2i(13, 5), Vector2i(14, 5), 31.0, 6.4], [Vector2i(13, 5), Vector2i(14, 5), 39.0, 6.4], [Vector2i(13, 5), Vector2i(14, 5), 46.0, 5.2]]},
			{"t": "al", "yer": "depo", "esya": "kasa", "cp": "depo", "gorev": "Depodaki kasayı al"},
			{"t": "telsiz", "metin": [
				["nermin", "Silah sesleri buraya kadar geldi! İyi misin?"],
				["sen", "İyiyim. Kasadan bir deniz haritası çıktı, üstünde abimin yazısı var."],
				["nermin", "Harita mı? Kaptan Hıdır'a götür. Marina'dadır, teknelerin başında."]]},
			{"t": "konus", "kim": "hidir", "yer": "hidir", "gorev": "Haritayı Marina'da Kaptan Hıdır'a göster", "metin": [
				["hidir", "Martı Adası'nın haritası bu. Yusuf'la az balığa çıkmadık oralarda."],
				["hidir", "Bana demişti ki: \"Başım derde girerse adaya bak.\" Ben şaka sanmıştım."],
				["sen", "Adaya nasıl giderim?"],
				["hidir", "Hazır olunca gel, tekne benden."]]},
		]},
	{"ad": "MARTI ADASI", "isim": "Martı Adası", "veren": "hidir", "yer": "hidir", "odul": 1300,
		"giris": [
			["hidir", "Deniz sakin, tam zamanı. İskeledeki teknelerden birini al."],
			["hidir", "Adanın iskelesi batı kıyısında. Haritadaki çarpı, kulübenin önünü gösteriyor."],
			["sen", "Sen gelmiyor musun?"],
			["hidir", "Ben telsizin başındayım. Birinin de denizi dinlemesi lazım."],
		],
		"asama": [
			{"t": "git", "yer": "ada_iskele", "r": 24.0, "arac": "tekne", "gorev": "Tekneyle Martı Adası'na git"},
			{"t": "al", "yer": "ada", "esya": "kutu", "cp": "hidir", "gorev": "Kulübenin önündeki kutuyu al"},
			{"t": "yildiz", "n": 2, "neden": "Sahil polisi adayı gözetliyormuş!"},
			{"t": "telsiz", "metin": [
				["hidir", "Sahil polisi telsizde seni anons ediyor! Cevat'ın parası oraya da ulaşmış."],
				["hidir", "Adaların arkasından dolan, gözden kaybolunca bırakırlar."]]},
			{"t": "konus", "kim": "hidir", "yer": "hidir", "gorev": "Polisi atlat, kutuyu Kaptan Hıdır'a götür", "metin": [
				["hidir", "Sağ salim döndün ya. Aç bakalım, ne varmış kutuda?"],
				["sen", "Bir mektup. \"Karçam'dayım, iyiyim. Kimseye söyleme: aramızda biri Cevat'a çalışıyor.\""],
				["hidir", "Yaşıyor ha! Ama aramızda biri mi? Buna Nermin Usta'dan başka kim bakar..."]]},
		]},
	{"ad": "GÖLGE", "isim": "Gölge", "veren": "nermin", "yer": "nermin", "odul": 1200,
		"giris": [
			["nermin", "Yusuf yaşıyor... Şükür. Ama mektuptaki lafı bana da oturdu."],
			["nermin", "Tamer bu sabah telefonda fısıldaşıyordu. Umarım yanılıyorumdur."],
			["nermin", "Arabasına bindi, birazdan çıkar. Peşine takıl. Çok yaklaşma, gözden de kaçırma."],
		],
		"asama": [
			{"t": "izle", "tur": "hatch", "renk": Color(0.3, 0.6, 0.35), "gorev": "Tamer'i fark ettirmeden takip et",
				"rota": [Vector2i(10, 12), Vector2i(9, 12), Vector2i(8, 12), Vector2i(8, 11), Vector2i(7, 11), Vector2i(6, 11), Vector2i(6, 12), Vector2i(5, 12), Vector2i(5, 13), Vector2i(4, 13)]},
			{"t": "sahne", "kisiler": [["cevat", "bulusma"], ["tamer", "bulusma2"]], "metin": [
				["tamer", "Adadaki kutuyu da buldu. Yusuf'un Karçam'da olduğunu öğrenmesi an meselesi."],
				["cevat", "O zaman bu gece bitiriyoruz. Önce garaj, sonra dağ."],
				["tamer", "Nermin Usta'ya bir şey olmayacak demiştin!"],
				["cevat", "Ben çok şey derim."]]},
			{"t": "telsiz", "metin": [
				["sen", "Nermin Usta, hemen garajdan çık! Tamer bizi satmış, oraya geliyorlar!"],
				["nermin", "Çıkmam. Burayı kırk yılda kurdum. Sen gel, birlikte karşılarız."]]},
		]},
	{"ad": "TUZAK", "isim": "Tuzak", "veren": "nermin", "yer": "nermin", "odul": 1700,
		"giris": [
			["nermin", "Geldin demek. Tam vaktinde, sokağın başında duruyorlar."],
			["sen", "Arkamda kal Nermin Usta."],
			["nermin", "Ben kimsenin arkasında kalmadım evlat. Ama bu seferlik olur."],
		],
		"asama": [
			{"t": "catis", "silah": true, "saldir": true, "yer": "nermin", "gorev": "Garaja saldıranları püskürt",
				"bekci": [[Vector2i(10, 12), Vector2i(11, 12), 16.0, 5.2], [Vector2i(10, 12), Vector2i(11, 12), 12.0, 6.2], [Vector2i(11, 12), Vector2i(10, 12), 46.0, 5.4], [Vector2i(11, 12), Vector2i(10, 12), 52.0, 5.4], [Vector2i(10, 12), Vector2i(11, 12), 20.0, 6.4]]},
			{"t": "bindir", "kim": "nermin", "yer": "nermin", "cp": "nermin", "gorev": "Arabayla yanaş, Nermin Usta'yı al"},
			{"t": "git", "yer": "siginak", "r": 12.0, "dur": true, "arac": "araba", "yolcu": "nermin", "takipci": 2, "gorev": "Nermin Usta'yı Yeşiltepe'deki eve götür", "metin": [
				["nermin", "Arkamızdalar! İki araba, ışıkları kapalı."],
				["nermin", "Çocuğa iş öğrettim, ekmek verdim. İnsan en çok buna yanıyor."]]},
			{"t": "konus", "kim": "nermin", "yer": "siginak", "gorev": "Nermin Usta ile konuş", "metin": [
				["nermin", "Burası halamın evi, kimse bilmez. Sen beni bırak, Yusuf'a yetiş."],
				["sen", "Karçam boğazın öbür yanında. Feribotu gözlüyorlardır."],
				["nermin", "Gökyüzünü de gözleyemezler ya. Liman helipistinde Selin var, adımı ver."]]},
		]},
	{"ad": "GÖKYÜZÜ", "isim": "Gökyüzü", "veren": "selin", "yer": "selin", "odul": 1700,
		"giris": [
			["selin", "Nermin Usta aradı. Karçam'a gidiyormuşuz, acelemiz varmış."],
			["sen", "Uçmayı bilmiyorum."],
			["selin", "Boşluk tırmanır, Shift alçalır, gerisi araba gibi. Kumanda sende, ben yanındayım."],
			["selin", "Merak etme, ben kabindeyken kimse sana lisans sormaz."],
		],
		"asama": [
			{"t": "git", "yer": "pist_dag", "r": 13.0, "arac": "heli", "yolcu": "selin", "gorev": "Karçam helipistine uç ve in", "metin": [
				["selin", "Güzel kalkış! Doğuya dön, denizi geçeceğiz."],
				["selin", "Yusuf'u ben de tanırdım. Babamın borcunu sessizce kapatmıştı, kimseye söylemedi."],
				["sen", "Bana da hiç anlatmadı."],
				["selin", "Anlatmaz ki. Karlı dağları görünce alçalmaya başla, pist kasabanın kuzeyinde."]]},
			{"t": "konus", "kim": "yusuf", "yer": "dag", "gorev": "Yusuf'u bul", "metin": [
				["yusuf", "Gelme demiştim mektupta. Ama iyi ki dinlememişsin."],
				["sen", "Abi... Üç yıl. Üç yıl boyunca ne düşündüm biliyor musun?"],
				["yusuf", "Biliyorum. Yanınızda dursaydım Cevat size dokunurdu. Saklanmak tek yoldu."],
				["yusuf", "Defterin son cildi bende. Bununla Cevat'ı da, para yedirdiklerini de bitiririz."]]},
		]},
	{"ad": "KARLI YOL", "isim": "Karlı Yol", "veren": "yusuf", "yer": "dag", "odul": 2000,
		"giris": [
			["yusuf", "Kasabaya yabancılar girdi. Cevat'ın adamları, Tamer yerimi söylemiş olmalı."],
			["sen", "Kaç kişiler?"],
			["yusuf", "Saymaya vaktimiz yok. Kamyonetim yolun karşısında. Şunları durdur, sonra Mercan'a ineriz."],
		],
		"asama": [
			{"t": "catis", "silah": true, "saldir": true, "yer": "dag", "gorev": "Cevat'ın adamlarını durdur",
				"bekci": [[Vector2i(49, 4), Vector2i(48, 4), 58.0, 5.4], [Vector2i(48, 4), Vector2i(49, 4), 10.0, 5.4], [Vector2i(48, 4), Vector2i(49, 4), 16.0, 6.4], [Vector2i(49, 4), Vector2i(48, 4), 62.0, 6.4]]},
			{"t": "bindir", "kim": "yusuf", "yer": "dag", "cp": "dag", "kamyonet": true, "gorev": "Arabayla yanaş, Yusuf'u al"},
			{"t": "git", "yer": "mercan", "r": 14.0, "dur": true, "arac": "araba", "yolcu": "yusuf", "takipci": 3, "gorev": "Yusuf'u Mercan sahiline götür", "metin": [
				["yusuf", "Batıya sür, Poyraz Yolu'ndan ineceğiz. Yol kaygan, dikkat et."],
				["yusuf", "Arkada araba var. Onlar da bizimle geliyor, bastır!"],
				["yusuf", "Bu kadar iyi araba kullandığını bilmiyordum."]]},
			{"t": "konus", "kim": "yusuf", "yer": "mercan", "gorev": "Yusuf ile konuş", "metin": [
				["yusuf", "Buradan sonrası bende, kalabalığa karışıp feribotla geçerim."],
				["yusuf", "Cevat sıkıştı, elindeki son sevkiyatı bu hafta denizden kaçıracak."],
				["sen", "Kaptan Hıdır'a haber veririm."],
				["yusuf", "Bir de Komiser Aras var. Eskiden beni arıyordu. Artık doğru adamı arasın."]]},
		]},
	{"ad": "SON SEVKİYAT", "isim": "Son Sevkiyat", "veren": "hidir", "yer": "hidir", "odul": 2400,
		"giris": [
			["hidir", "Cevat paniğe kapılmış, malı denize döktürüyor. Marina'nın açığında dört kasa yüzüyor."],
			["hidir", "Her biri mahkemede tanık demek. Batmadan topla, vaktin az."],
		],
		"asama": [
			{"t": "topla", "sure": 210.0, "gorev": "Kasaları batmadan topla", "yerler": ["deniz1", "deniz2", "deniz3", "deniz4"]},
			{"t": "telsiz", "metin": [
				["hidir", "Dördü de tamam! Rıhtımda biri seni soruyor. Polis, ama üniformasız."],
				["hidir", "Yusuf'un bahsettiği komiser bu galiba. Konuş bir, ne istiyormuş."]]},
			{"t": "konus", "kim": "aras", "yer": "aras_rihtim", "gorev": "Rıhtımda Komiser Aras ile konuş", "metin": [
				["aras", "Komiser Aras. Sakin ol, kelepçe yok. Bu kasaları üç yıldır arıyorum."],
				["aras", "Yusuf'un dosyası bende. Elimde kanıt yoktu, yanlış adamın peşinden gittim."],
				["sen", "Şimdi kanıt var. Defter de, kasalar da."],
				["aras", "O hâlde iş Cevat'ı bulmaya kaldı. Yerini öğrenince Merkez'de, kulenin önünde buluşalım."]]},
		]},
	{"ad": "ASFALT KAÇAĞI", "isim": "Asfalt Kaçağı", "veren": "aras", "yer": "aras", "odul": 3000,
		"giris": [
			["aras", "Cevat pasaportunu almış, şehirden kaçıyor. Siyah bir spor arabada, yakınlarda."],
			["aras", "Teşkilatta adamı var; telsizden anons geçsem anında öğrenir. Sen resmî biri değilsin."],
			["sen", "Yani onu ben durduracağım."],
			["aras", "Ben hiçbir şey demedim. Ama bu saatte bütün devriyeler başka yere bakıyor."],
		],
		"asama": [
			{"t": "kov", "tur": "sport", "renk": Color(0.04, 0.04, 0.05), "hiz": 0.8, "sure": 260.0, "gorev": "Cevat'ın arabasını durdur"},
			{"t": "yakala", "kim": "cevat", "gorev": "Cevat yaya kaçıyor: yakala"},
			{"t": "secim", "metin": [
				["cevat", "Dur, dur! Dinle beni. Kasamda yirmi beş bin dolar var, hepsi senin."],
				["cevat", "Beni görmemiş ol, yeter. Abin de rahat eder, sen de."]],
				"secenek": ["Komiser Aras'a teslim et. Yusuf'un adı temizlensin.", "Parayı al, bırak gitsin."]},
			{"t": "konus", "kim": "nermin", "yer": "nermin", "yan": ["yusuf"], "gorev": "Garaja dön: Nermin Usta ve Yusuf bekliyor", "metin": [],
				"metin_teslim": [
					["nermin", "Haberleri duydun mu? Cevat'ı da, para yedirdiklerini de aldılar."],
					["yusuf", "Adımı temizlemişler. Üç yıl sonra ilk kez gündüz vakti sokakta yürüdüm."],
					["sen", "Artık bir yere gitmiyorsun, değil mi?"],
					["yusuf", "Gitmiyorum. Ama arabam sana kalsın. Bu şehir senin gibi bir sürücü görmedi."]],
				"metin_para": [
					["nermin", "Cevat sınırı geçmiş. Cebindeki paranın kokusu buraya kadar geliyor evlat."],
					["sen", "Abimin borcunu öder, hepimize yeter."],
					["yusuf", "Benim adım hâlâ arananlar listesinde. Ama yaşıyorum, yanındayım. Bu da bir şey."],
					["yusuf", "Defteri saklıyorum. Cevat dönerse, yarım kalan işi bitiririz."]]},
		]},
]

## Oyuna ilk başlayanı hikâyeye çağıran telefon.
const CALL := [["nermin", "Alo? Şehre döndüğünü duydum. Ben Nermin, abinin ustası."], ["nermin", "Sanayi'deki garajımdayım, haritada HİKÂYE yazan yer. Uğra, konuşmamız lazım."]]

const CHOICES := ["teslim", "para"]
const BRIBE := 25000


## Yerin dünya konumu (ayak basılan yükseklikte).
static func at(city: City, key: String) -> Vector3:
	if SIDE.has(key):
		var s: Array = SIDE[key]
		return side(city, s[0], s[1], s[2], 5.4)
	match key:
		"hidir":
			return Vector3(City.SEA_X + 6.5, Marina.DECK_Y, Marina.Z + 1.2)
		"selin":
			return (Helipads.PADS[0][0] as Vector3) + Vector3(-7.4, 0.0, -2.0)
		"pist_dag":
			return Helipads.PADS[2][0]
		"ada_iskele":
			return Marina.ISLAND_DOCK
		"ada":
			var p := Marina.ISLAND + Vector3(-9.5, 0.0, 5.0)
			return Vector3(p.x, Marina.island_y(p.x, p.z), p.z)
		"deniz1":
			return Vector3(City.SEA_X + 190.0, 0.0, 90.0)
		"deniz2":
			return Vector3(City.SEA_X + 320.0, 0.0, 200.0)
		"deniz3":
			return Vector3(City.SEA_X + 250.0, 0.0, 370.0)
		"deniz4":
			return Vector3(City.SEA_X + 120.0, 0.0, 300.0)
	push_error("Hikâye yeri yok: %s" % key)
	return Vector3.ZERO


## a -> b yolunda, sağ şeritten `off` metre sağdaki kaldırım noktası.
static func side(city: City, a: Vector2i, b: Vector2i, along: float, off: float) -> Vector3:
	var dir := (city.node_pos(b) - city.node_pos(a)).normalized()
	var p := city.lane_point(a, b, along) + dir.cross(Vector3.UP) * off
	p.y = City.CURB_H
	return p


## Kişinin görünüşü: modelin alanlarını doldurur.
static func dress(kim: String, m: HumanModel) -> void:
	var d: Dictionary = PEOPLE[kim]
	m.shirt_color = d.gomlek
	m.pants_color = d.pantolon
	m.skin_color = d.ten
	m.hair_color = d.sac
	m.hair_style = d.bicim
	m.height = d.boy
	m.long_sleeves = true
	m.cap_color = (d.gomlek as Color).darkened(0.35)
	m.kenney_id = d.model
