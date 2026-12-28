class_name LifeData
extends RefCounted
## Yaşam simülasyonunun verileri: ihtiyaçlar, ev eşyaları, yapılabilecek işler, meslekler, komşular,
## istekler, evin odaları ve boyaları (Life, Home, HomeGrid, HomeShell ve HomeUI kullanır).

const NEEDS := ["aclik", "enerji", "hijyen", "tuvalet", "eglence", "sosyal"]
const NEED_NAMES := {"aclik": "Tokluk", "enerji": "Enerji", "hijyen": "Temizlik", "tuvalet": "Tuvalet", "eglence": "Eğlence", "sosyal": "Sosyallik"}
const NEED_LOW := {"aclik": "Karnın aç", "enerji": "Çok yorgunsun", "hijyen": "Duş almalısın", "tuvalet": "Tuvaletin geldi", "eglence": "Canın sıkılıyor", "sosyal": "Yalnız hissediyorsun"}
## Oyun saati başına azalma
const DECAY := {"aclik": 5.0, "enerji": 5.2, "hijyen": 3.6, "tuvalet": 8.0, "eglence": 4.5, "sosyal": 2.8}

const SKILLS := {"asci": "Aşçılık", "bilgi": "Bilgi", "muzik": "Müzik", "fitness": "Fitness", "karizma": "Karizma"}
const SKILL_XP := [60, 160, 320, 540, 840]  # 1..5. seviye için toplam alıştırma (oyun dakikası)

const CATS := ["Konfor", "Mutfak", "Banyo", "Eğlence", "Beceri", "Dekor"]
## w, d: 0,5 m'lik karelerle taban (d: önden arkaya). yer: oturma/yatma/durma noktaları (yerel, y: oturak).
## hali: üstünde yürünür. asili: duvara asılır, altında eşya durabilir. elektrik: kesintide çalışmaz.
## ters: kullanan eşyaya (arkaya) dönük durur.
const ITEMS := {
	"yatak_eski": {"ad": "Tek kişilik yatak", "kat": 0, "fiyat": 150, "w": 2, "d": 4, "dekor": 0, "isler": ["uyu", "kestir"], "yer": [Vector3(0, 0.5, 0)], "kalite": 1.0},
	"yatak_cift": {"ad": "Çift kişilik yatak", "kat": 0, "fiyat": 900, "w": 4, "d": 4, "dekor": 4, "isler": ["uyu", "kestir"], "yer": [Vector3(-0.43, 0.55, 0), Vector3(0.43, 0.55, 0)], "kalite": 1.4},
	"koltuk": {"ad": "Koltuk", "kat": 0, "fiyat": 350, "w": 4, "d": 2, "dekor": 1, "isler": ["otur", "kestir"], "yer": [Vector3(-0.38, 0.5, 0.1), Vector3(0.38, 0.5, 0.1)], "kalite": 1.0},
	"kanepe_luks": {"ad": "Lüks kanepe", "kat": 0, "fiyat": 1100, "w": 4, "d": 2, "dekor": 4, "isler": ["otur", "kestir"], "yer": [Vector3(-0.38, 0.5, 0.1), Vector3(0.38, 0.5, 0.1)], "kalite": 1.4},
	"sandalye": {"ad": "Sandalye", "kat": 0, "fiyat": 50, "w": 1, "d": 1, "dekor": 0, "isler": ["otur"], "yer": [Vector3(0, 0.5, 0.02)], "kalite": 0.8},
	"dolap": {"ad": "Gardırop", "kat": 0, "fiyat": 250, "w": 2, "d": 2, "dekor": 1, "isler": ["kiyafet"]},
	"buzdolabi": {"ad": "Buzdolabı", "kat": 1, "fiyat": 400, "w": 2, "d": 2, "dekor": 0, "isler": ["atistir"], "elektrik": true},
	"ocak": {"ad": "Ocak", "kat": 1, "fiyat": 350, "w": 2, "d": 2, "dekor": 0, "isler": ["pisir", "sofra"], "elektrik": true},
	"tezgah": {"ad": "Mutfak tezgâhı", "kat": 1, "fiyat": 220, "w": 2, "d": 2, "dekor": 1, "isler": ["kahve"]},
	"masa": {"ad": "Yemek masası", "kat": 1, "fiyat": 160, "w": 3, "d": 2, "dekor": 1, "isler": []},
	"dus": {"ad": "Duşakabin", "kat": 2, "fiyat": 300, "w": 2, "d": 2, "dekor": 0, "isler": ["dus"], "yer": [Vector3(0, 0.11, 0)]},
	"klozet": {"ad": "Klozet", "kat": 2, "fiyat": 200, "w": 1, "d": 2, "dekor": 0, "isler": ["tuvalet"], "yer": [Vector3(0, 0.45, 0.08)]},
	"lavabo": {"ad": "Lavabo ve ayna", "kat": 2, "fiyat": 180, "w": 2, "d": 1, "dekor": 1, "isler": ["elyika", "ayna"]},
	"tv": {"ad": "Televizyon", "kat": 3, "fiyat": 500, "w": 3, "d": 1, "dekor": 1, "isler": ["tv", "yemekprog"], "elektrik": true},
	"pikap": {"ad": "Pikap", "kat": 3, "fiyat": 450, "w": 2, "d": 1, "dekor": 2, "isler": ["dinle", "dans"], "elektrik": true},
	"akvaryum": {"ad": "Akvaryum", "kat": 3, "fiyat": 400, "w": 2, "d": 1, "dekor": 4, "isler": ["yemle"]},
	"telefon": {"ad": "Telefon", "kat": 3, "fiyat": 60, "w": 1, "d": 1, "dekor": 0, "isler": ["davet", "pizza", "isbul"]},
	"kitaplik": {"ad": "Kitaplık", "kat": 4, "fiyat": 250, "w": 2, "d": 1, "dekor": 2, "isler": ["kitap", "yemekkitabi"]},
	"bilgisayar": {"ad": "Bilgisayar masası", "kat": 4, "fiyat": 900, "w": 3, "d": 2, "dekor": 1, "isler": ["oyun", "serbest", "isbul"], "yer": [Vector3(0, 0.5, 0.3)], "ters": true, "elektrik": true},
	"baglama": {"ad": "Bağlama", "kat": 4, "fiyat": 300, "w": 1, "d": 1, "dekor": 2, "isler": ["cal", "kayit"]},
	"kosu_bandi": {"ad": "Koşu bandı", "kat": 4, "fiyat": 800, "w": 2, "d": 4, "dekor": 0, "isler": ["kos"], "yer": [Vector3(0, 0.18, 0.1)], "ters": true, "elektrik": true},
	"hali": {"ad": "Kilim", "kat": 5, "fiyat": 180, "w": 4, "d": 3, "dekor": 3, "isler": [], "hali": true},
	"lamba": {"ad": "Lambader", "kat": 5, "fiyat": 70, "w": 1, "d": 1, "dekor": 1, "isler": []},
	"bitki": {"ad": "Saksı bitkisi", "kat": 5, "fiyat": 60, "w": 1, "d": 1, "dekor": 2, "isler": ["sula"]},
	"tablo": {"ad": "Tablo", "kat": 5, "fiyat": 150, "w": 2, "d": 1, "dekor": 4, "isler": ["bak"], "asili": true},
}

## dk: süre (oyun dakikası), ver: iş boyunca toplam değişen ihtiyaçlar, xp: [beceri, puan], poz: duruş,
## yer: on (önünde dur), ust (üstüne otur/yat/çık), otur (izlemek için koltuk ya da sandalye ara)
const ACTS := {
	"uyu": {"ad": "Uyu", "yer": "ust", "poz": "yat", "dk": 600, "ver": {}},
	"kestir": {"ad": "Kestir", "yer": "ust", "poz": "yat", "dk": 90, "ver": {"enerji": 22}},
	"otur": {"ad": "Otur, dinlen", "yer": "ust", "poz": "sit", "dk": 30, "ver": {"enerji": 4, "eglence": 4}},
	"kiyafet": {"ad": "Kıyafet değiştir", "yer": "on", "poz": "give", "dk": 8, "ver": {"eglence": 3}},
	"atistir": {"ad": "Atıştır", "yer": "on", "poz": "give", "dk": 5, "ver": {}, "para": 8},
	"pisir": {"ad": "Yemek pişir", "yer": "on", "poz": "give", "dk": 35, "ver": {}, "para": 15, "xp": ["asci", 35]},
	"sofra": {"ad": "Misafire sofra kur", "yer": "on", "poz": "give", "dk": 45, "ver": {}, "para": 35, "xp": ["asci", 50]},
	"kahve": {"ad": "Türk kahvesi yap", "yer": "on", "poz": "give", "dk": 12, "ver": {"enerji": 14, "tuvalet": -12, "eglence": 3}, "para": 4},
	"dus": {"ad": "Duş al", "yer": "ust", "poz": "stand", "dk": 20, "ver": {"hijyen": 90, "eglence": 4}},
	"tuvalet": {"ad": "Tuvaleti kullan", "yer": "ust", "poz": "sit", "dk": 8, "ver": {"tuvalet": 100, "hijyen": -4}},
	"elyika": {"ad": "Elini yüzünü yıka", "yer": "on", "poz": "give", "dk": 6, "ver": {"hijyen": 18}},
	"ayna": {"ad": "Aynada konuşma çalış", "yer": "on", "poz": "yes", "dk": 45, "ver": {"eglence": -4}, "xp": ["karizma", 45]},
	"tv": {"ad": "Televizyon izle", "yer": "otur", "poz": "sit", "dk": 60, "ver": {"eglence": 42, "enerji": 3}},
	"yemekprog": {"ad": "Yemek programı izle", "yer": "otur", "poz": "sit", "dk": 60, "ver": {"eglence": 20}, "xp": ["asci", 30]},
	"dinle": {"ad": "Plak dinle", "yer": "otur", "poz": "sit", "dk": 45, "ver": {"eglence": 28, "enerji": 4}, "xp": ["muzik", 10]},
	"dans": {"ad": "Dans et", "yer": "on", "poz": "dans", "dk": 40, "ver": {"eglence": 40, "enerji": -8, "hijyen": -8}, "xp": ["fitness", 15]},
	"yemle": {"ad": "Balıkları yemle", "yer": "on", "poz": "give", "dk": 8, "ver": {"eglence": 10}},
	"davet": {"ad": "Komşunu davet et", "yer": "on", "poz": "play", "dk": 6, "ver": {"sosyal": 4}},
	"pizza": {"ad": "Pizza söyle", "yer": "on", "poz": "play", "dk": 6, "ver": {}, "para": 25},
	"isbul": {"ad": "İş bul", "yer": "on", "poz": "play", "dk": 15, "ver": {}},
	"kitap": {"ad": "Kitap oku", "yer": "otur", "poz": "sit", "dk": 60, "ver": {"eglence": 22}, "xp": ["bilgi", 55]},
	"yemekkitabi": {"ad": "Yemek kitabı oku", "yer": "otur", "poz": "sit", "dk": 60, "ver": {"eglence": 8}, "xp": ["asci", 50]},
	"oyun": {"ad": "Bilgisayarda oyun oyna", "yer": "ust", "poz": "sit", "dk": 60, "ver": {"eglence": 50, "enerji": -4}},
	"serbest": {"ad": "Serbest iş yap", "yer": "ust", "poz": "sit", "dk": 120, "ver": {"eglence": -18, "enerji": -8}, "xp": ["bilgi", 60], "seviye": ["bilgi", 1]},
	"cal": {"ad": "Bağlama çal", "yer": "on", "poz": "play", "dk": 60, "ver": {"eglence": 28}, "xp": ["muzik", 55]},
	"kayit": {"ad": "Beste kaydet", "yer": "on", "poz": "play", "dk": 150, "ver": {"enerji": -10}, "xp": ["muzik", 60], "seviye": ["muzik", 3]},
	"kos": {"ad": "Koş", "yer": "ust", "poz": "kos", "dk": 45, "ver": {"enerji": -14, "hijyen": -26, "eglence": 6, "aclik": -6}, "xp": ["fitness", 50]},
	"sula": {"ad": "Sula", "yer": "on", "poz": "pick", "dk": 5, "ver": {"eglence": 6}},
	"bak": {"ad": "Tabloya bak", "yer": "on", "poz": "stand", "dk": 10, "ver": {"eglence": 8}},
}
## Kendi hâline bırakınca ihtiyaca göre denenecek işler (önce iyisi)
const AUTO := {"aclik": ["pisir", "atistir"], "enerji": ["uyu", "kestir"], "hijyen": ["dus", "elyika"], "tuvalet": ["tuvalet"],
	"eglence": ["oyun", "tv", "dans", "cal", "kitap", "dinle", "yemle", "bak", "otur"]}

## saat: mesai başlangıcı, sure: mesai uzunluğu
const CAREERS := {
	"asci": {"ad": "Restoran", "beceri": "asci", "saat": 10, "sure": 8, "unvan": ["Bulaşıkçı", "Komi", "Aşçı", "Şef", "Restoran sahibi"], "ucret": [150, 260, 420, 650, 1000]},
	"yazilim": {"ad": "Yazılım", "beceri": "bilgi", "saat": 9, "sure": 8, "unvan": ["Stajyer", "Yazılımcı", "Kıdemli yazılımcı", "Takım lideri", "Teknoloji direktörü"], "ucret": [160, 290, 460, 700, 1050]},
	"muzik": {"ad": "Müzik", "beceri": "muzik", "saat": 17, "sure": 6, "unvan": ["Sokak müzisyeni", "Bar müzisyeni", "Stüdyo müzisyeni", "Solist", "Yıldız"], "ucret": [110, 230, 410, 700, 1200]},
	"spor": {"ad": "Futbol", "beceri": "fitness", "saat": 11, "sure": 5, "unvan": ["Malzemeci", "Yedek oyuncu", "İlk on bir", "Kaptan", "Millî sporcu"], "ucret": [120, 240, 430, 720, 1200]},
}

## Komşular (hepsi yetişkin). sever: en çok hoşlandığı sosyal iş. yalniz_dost: gönül ilişkisi kurulamaz.
const NPCS := {
	"elif": {"ad": "Elif", "tanim": "müzisyen", "model": "character-female-b", "sever": "muzik", "gomlek": Color(0.6, 0.3, 0.7)},
	"murat": {"ad": "Murat", "tanim": "mahallenin şakacısı", "model": "character-male-b", "sever": "saka", "gomlek": Color(0.2, 0.5, 0.85)},
	"zeynep": {"ad": "Zeynep", "tanim": "kitap kurdu", "model": "character-female-d", "sever": "dertles", "gomlek": Color(0.3, 0.7, 0.4)},
	"deniz": {"ad": "Deniz", "tanim": "antrenör", "model": "character-male-e", "sever": "iltifat", "gomlek": Color(0.95, 0.55, 0.2)},
	"kemal": {"ad": "Kemal Amca", "tanim": "emekli kaptan", "model": "character-male-g", "sever": "cay", "gomlek": Color(0.55, 0.35, 0.25), "yalniz_dost": true},
}
## Sokakta tanışılıp eve çağrılan kişiler: adı, huyu ve görünüşü yayanın tohumundan (look_seed) çıkar.
const MET_F := ["Ayşe", "Selin", "Derya", "Esra", "Gamze", "Hande", "Melis", "Nazlı", "Pınar", "Sibel", "Tuğba", "Yasemin"]
const MET_M := ["Ali", "Burak", "Cem", "Emre", "Hakan", "İlker", "Kaan", "Mert", "Onur", "Serkan", "Tolga", "Yusuf"]
const MET_LIKES := ["saka", "iltifat", "dertles", "cay", "muzik"]
static var _met_cache := {}


static func met(look: int) -> Dictionary:
	if not _met_cache.has(look):
		var r := RandomNumberGenerator.new()
		r.seed = look
		var m := HumanModel.new()
		m.randomize_look(r)
		var names: Array = MET_F if ModelSet.is_female(m.kenney_id) else MET_M
		m.free()
		_met_cache[look] = {"ad": names[absi(look / 23) % names.size()], "tanim": "sokaktan tanıdık", "sever": MET_LIKES[absi(look / 29) % MET_LIKES.size()], "yalniz_dost": true, "look": look}
	return _met_cache[look]


## dost / ask: başarılı olunca artan puan, sans: temel başarı olasılığı, en: gereken en az dostluk, enask: gereken en az aşk
const SOCIAL := {
	"sohbet": {"ad": "Sohbet et", "dk": 25, "dost": 6, "ask": 0, "sans": 0.95, "sosyal": 16, "xp": 12},
	"saka": {"ad": "Şaka yap", "dk": 12, "dost": 8, "ask": 0, "sans": 0.65, "sosyal": 12, "xp": 10},
	"iltifat": {"ad": "İltifat et", "dk": 8, "dost": 5, "ask": 1, "sans": 0.8, "sosyal": 8, "xp": 10},
	"dertles": {"ad": "Dertleş", "dk": 45, "dost": 11, "ask": 1, "sans": 0.85, "sosyal": 26, "xp": 20, "en": 25},
	"cay": {"ad": "Çay ikram et", "dk": 25, "dost": 8, "ask": 0, "sans": 1.0, "sosyal": 16, "xp": 6, "para": 5},
	"muzik": {"ad": "Bağlama çal", "dk": 30, "dost": 9, "ask": 1, "sans": 0.6, "sosyal": 16, "xp": 5, "esya": "baglama"},
	"hediye": {"ad": "Hediye ver", "dk": 8, "dost": 14, "ask": 3, "sans": 1.0, "sosyal": 10, "xp": 5, "para": 60},
	"flort": {"ad": "Flört et", "dk": 15, "dost": 2, "ask": 11, "sans": 0.6, "sosyal": 14, "xp": 12, "en": 30, "ozel": true},
	"saril": {"ad": "Sarıl", "dk": 7, "dost": 6, "ask": 3, "sans": 0.95, "sosyal": 18, "xp": 4, "en": 40},
	"op": {"ad": "Öp", "dk": 7, "dost": 3, "ask": 8, "sans": 0.95, "sosyal": 18, "xp": 4, "ozel": true},
	"teklif": {"ad": "Sevgili olmayı teklif et", "dk": 10, "dost": 5, "ask": 10, "sans": 1.0, "sosyal": 20, "xp": 10, "en": 55, "enask": 50, "ozel": true},
	"evlen": {"ad": "Evlenme teklif et", "dk": 15, "dost": 10, "ask": 10, "sans": 1.0, "sosyal": 40, "xp": 10, "en": 75, "enask": 85, "para": 1500, "ozel": true},
	"ugurla": {"ad": "Uğurla", "dk": 4, "dost": 1, "ask": 0, "sans": 1.0, "sosyal": 4, "xp": 0},
}
const LINES := {
	"sohbet": ["Ee, neler yapıyorsun?", "Mahalle bugünlerde çok sakin.", "Geçen gün sahilde yürüdüm.", "Yeni dizi başlamış, izledin mi?"],
	"saka": ["Ha ha! Bunu yazmam lazım!", "Yine güldürdün beni!", "Dur, karnım ağrıdı!"],
	"iltifat": ["Ay, teşekkür ederim!", "Utandırdın beni.", "Sen de harikasın!"],
	"dertles": ["İyi ki varsın.", "Seni anlıyorum.", "Konuşmak iyi geldi."],
	"cay": ["Eline sağlık!", "Tavşan kanı olmuş!", "Bir bardak daha alırım."],
	"muzik": ["Çok güzel çaldın!", "Bu türküyü severim!", "Bir daha, bir daha!"],
	"hediye": ["Bana mı? Çok naziksin!", "Buna bayıldım!"],
	"flort": ["Gözlerin ne güzel bugün.", "Sen... çok tatlısın."],
	"saril": ["Buna ihtiyacım vardı.", "Canım benim."],
	"op": ["Seni seviyorum.", "Bir tane daha?", "Kalbim küt küt atıyor."],
	"teklif": ["Evet! Ben de bunu bekliyordum!"],
	"evlen": ["EVET! Bin kere evet!"],
	"ugurla": ["Görüşürüz!", "Her şey için teşekkürler!"],
	"kotu": ["Hmm... pek komik değildi.", "Bugün keyfim yok.", "Neyse...", "Ne demek istedin?"],
	"gelis": ["Merhaba! Evin çok hoşmuş.", "Davet için sağ ol!", "Kolay gelsin, ben geldim!"],
	"gidis": ["Geç oldu, ben kalkayım.", "Çok güzeldi, görüşürüz!"],
}

## İstekler: olay adı -> [metin, ödül]
const WISHES := {
	"pisir": ["Güzel bir yemek pişir", 60], "kitap": ["Bir kitap oku", 50], "kos": ["Koşu bandında ter at", 70], "davet": ["Bir komşunu evine davet et", 60],
	"saka": ["Birini güldür", 50], "esya": ["Eve yeni bir eşya al", 80], "tadilat": ["Evi boya ya da döşemeyi yenile", 80], "ise": ["İşe git", 90], "terfi": ["Terfi al", 300],
	"seviye": ["Bir beceride seviye atla", 150], "arkadas": ["Biriyle arkadaş ol", 200], "cal": ["Bağlama çal", 50], "dans": ["Evde dans et", 50], "hayvan": ["Sokakta bir hayvan sev", 40],
	"sokak": ["Sokak satıcısından bir şey ye", 40], "dus": ["Uzun bir duş al", 30], "sofra": ["Misafirine sofra kur", 120],
}
## İsteğin yerine gelebilmesi için gereken eşya
const WISH_ITEM := {"pisir": "ocak", "kitap": "kitaplik", "kos": "kosu_bandi", "davet": "telefon", "cal": "baglama", "dans": "pikap", "dus": "dus", "sofra": "ocak"}

## Evin odaları (0,5 m'lik kareler). fiyat > 0: sonradan eklenir.
const ROOMS := {
	1: {"ad": "Salon ve mutfak", "r": Rect2i(0, 0, 16, 12), "fiyat": 0},
	2: {"ad": "Yatak odası", "r": Rect2i(16, 0, 9, 7), "fiyat": 0},
	3: {"ad": "Banyo", "r": Rect2i(16, 7, 9, 5), "fiyat": 0},
	4: {"ad": "Çalışma odası", "r": Rect2i(-10, 0, 10, 12), "fiyat": 3500},
	5: {"ad": "Kış bahçesi", "r": Rect2i(0, -9, 16, 9), "fiyat": 6000},
}
const BATH := 3
## Kapılar: [dikey mi, çizgi, başlangıç] (2 kare). İlki sokak kapısı.
const DOORS := [[false, 12, 7], [true, 16, 3], [true, 16, 8], [true, 0, 5], [false, 0, 7]]
## Pencereler: [dikey mi, çizgi, başlangıç, uzunluk]; duvar dış duvarsa açılır.
const WINDOWS := [[false, 0, 2, 3], [false, 0, 11, 3], [false, 0, 19, 4], [true, 25, 2, 3], [true, 25, 9, 1], [false, 12, 2, 3], [false, 12, 11, 3],
	[true, 0, 2, 2], [false, 0, -7, 4], [true, -10, 4, 4], [false, 12, -7, 4], [false, -9, 2, 5], [false, -9, 9, 5], [true, 0, -6, 4], [true, 16, -6, 4]]
const WALLS := [["Krem", Color(0.93, 0.88, 0.78)], ["Beyaz", Color(0.94, 0.94, 0.92)], ["Su yeşili", Color(0.64, 0.82, 0.76)], ["Gök mavisi", Color(0.64, 0.77, 0.9)],
	["Şeftali", Color(0.95, 0.75, 0.62)], ["Lavanta", Color(0.77, 0.71, 0.88)], ["Hardal", Color(0.88, 0.72, 0.36)], ["Antrasit", Color(0.36, 0.38, 0.43)]]
const FLOORS := [["Meşe parke", "parke", Color(0.66, 0.46, 0.29)], ["Açık parke", "parke", Color(0.83, 0.69, 0.5)], ["Koyu parke", "parke", Color(0.4, 0.26, 0.17)],
	["Beyaz karo", "karo", Color(0.72, 0.74, 0.77)], ["Damalı karo", "dama", Color(0.7, 0.7, 0.69)], ["Yeşil halı", "duz", Color(0.36, 0.52, 0.42)], ["Bordo halı", "duz", Color(0.5, 0.2, 0.22)]]
const PAINT_COST := 120
const FLOOR_COST := 160

## Yeni evin eşyaları: [ad, x, z, yön] (yön: önü 0 güney, 1 doğu, 2 kuzey, 3 batı)
const START_ITEMS := [["buzdolabi", 0, 0, 0], ["ocak", 5, 0, 0], ["tezgah", 8, 0, 0], ["masa", 3, 5, 0], ["sandalye", 3, 4, 0], ["sandalye", 5, 7, 2],
	["koltuk", 10, 10, 2], ["telefon", 15, 11, 3], ["lamba", 9, 11, 2], ["yatak_eski", 18, 0, 0], ["bitki", 24, 0, 0], ["dus", 23, 7, 3], ["klozet", 21, 7, 0], ["lavabo", 18, 7, 0]]

const MOODS := [[80.0, "Harika", Color(0.45, 0.95, 0.5)], [60.0, "İyi", Color(0.7, 0.95, 0.45)], [40.0, "İdare eder", Color(1.0, 0.88, 0.4)], [20.0, "Keyifsiz", Color(1.0, 0.65, 0.35)], [-1.0, "Berbat", Color(1.0, 0.4, 0.35)]]
## Gardıroptaki kıyafetler: [ad, hazır karakter, gömlek (kodla çizilen model)]
## [ad, erkek modeli, kendi rengi, kadın modeli]. Sırası kayıtlarda durur: yenileri sona ekle.
const OUTFITS := [["Ceket", "character-male-d", Color(0.85, 0.15, 0.12), "kadin-ceket"], ["Tişört", "character-male-a", Color(0.2, 0.5, 0.85), "kadin-tisort"],
	["Takım", "character-male-f", Color(0.2, 0.2, 0.22), "character-female-f"], ["İş kıyafeti", "character-worker", Color(0.95, 0.55, 0.2), "kadin-isci"],
	["Gömlek / elbise", "character-male-h", Color(0.9, 0.8, 0.3), "character-female-c"], ["Eşofman", "erkek-esofman", Color(0.3, 0.7, 0.4), "character-female-e"],
	["Palto", "erkek-palto", Color(0.24, 0.22, 0.2), "character-female-g"], ["Kapüşonlu", "character-male-b", Color(0.36, 0.38, 0.42), "kadin-kapuson"],
	["Hırka", "character-male-g", Color(0.42, 0.28, 0.18), "character-female-d"], ["Kazak", "character-male-e", Color(0.25, 0.42, 0.34), "kadin-kazak"],
	["Tulum", "erkek-tulum", Color(0.9, 0.88, 0.8), "character-female-b"]]


static func mood_row(m: float) -> Array:
	for r: Array in MOODS:
		if m >= float(r[0]):
			return r
	return MOODS[-1]
