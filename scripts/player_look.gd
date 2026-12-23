class_name PlayerLook
extends RefCounted
## Oyuncunun tasarladığı görünüm: her özellik bir seçenek listesinin sırasıdır (DEFAULT ile aynı anahtarlar).
## Yeni oyunun başında ve duraklatma menüsünde LookEditor ile seçilir, kayıtta "karakter" altında durur.
## Kendi modellerimizde saç, şapka, gözlük ve bıyık ayrı dosyalardır (assets/models/insanlar/parca).

const DEFAULT := {"cins": 0, "boy": 1, "yapi": 1, "ten": 1, "goz": 0, "sac": 2, "sac_renk": 0, "sakal": 0,
	"kiyafet": 0, "ust": 0, "alt": 0, "ayakkabi": 0, "sapka": 0, "sapka_renk": 0, "gozluk": 0}

const SKINS := [Color(0.95, 0.78, 0.65), Color(0.8, 0.6, 0.45), Color(0.88, 0.69, 0.54), Color(0.72, 0.52, 0.38), Color(0.62, 0.43, 0.3), Color(0.5, 0.34, 0.23), Color(0.38, 0.25, 0.17), Color(0.27, 0.18, 0.13)]
const HAIR_COLORS := [Color(0.1, 0.07, 0.05), Color(0.22, 0.14, 0.08), Color(0.42, 0.27, 0.14), Color(0.75, 0.6, 0.35), Color(0.52, 0.2, 0.09), Color(0.6, 0.6, 0.6), Color(0.12, 0.3, 0.62), Color(0.75, 0.25, 0.48)]
const EYES := [Color(0.16, 0.09, 0.05), Color(0.3, 0.19, 0.08), Color(0.2, 0.32, 0.15), Color(0.15, 0.3, 0.5), Color(0.33, 0.37, 0.4)]
## İlk renk: kıyafetin kendi rengi (ust), kot mavisi (alt).
const TOPS := [Color.TRANSPARENT, Color(0.85, 0.15, 0.12), Color(0.95, 0.5, 0.12), Color(0.93, 0.76, 0.2), Color(0.25, 0.58, 0.32), Color(0.1, 0.5, 0.52), Color(0.2, 0.48, 0.85), Color(0.12, 0.17, 0.36), Color(0.5, 0.25, 0.6), Color(0.9, 0.5, 0.62), Color(0.42, 0.28, 0.18), Color(0.9, 0.9, 0.88), Color(0.5, 0.51, 0.53), Color(0.13, 0.13, 0.14)]
const BOTTOMS := [Color(0.16, 0.22, 0.38), Color(0.12, 0.12, 0.13), Color(0.36, 0.37, 0.4), Color(0.5, 0.42, 0.3), Color(0.27, 0.31, 0.2), Color(0.32, 0.2, 0.13), Color(0.72, 0.7, 0.65), Color(0.45, 0.12, 0.13)]
const SHOES := [Color(0.15, 0.1, 0.07), Color(0.08, 0.08, 0.08), Color(0.9, 0.9, 0.9), Color(0.45, 0.29, 0.16), Color(0.65, 0.14, 0.12), Color(0.15, 0.3, 0.6)]
const HATS := [Color(0.13, 0.13, 0.14), Color(0.75, 0.14, 0.12), Color(0.15, 0.3, 0.62), Color(0.2, 0.42, 0.25), Color(0.93, 0.72, 0.12), Color(0.9, 0.9, 0.88), Color(0.38, 0.31, 0.25), Color(0.5, 0.25, 0.55)]

const HAIR_NAMES := ["Kel", "Kısa", "Kalkık", "Yana taranmış", "Tepesi açık", "Uzun", "Dalgalı", "At kuyruğu", "Topuz", "Başörtüsü"]
const HAIR_FILES := ["", "kisa", "kalkik", "yana", "dazlak", "uzun", "dalgali", "at_kuyrugu", "topuz", "basortusu"]
const SCARF := 9
const HAT_NAMES := ["Yok", "Spor şapka", "Bere", "Kasket", "Baret"]
const HAT_FILES := ["", "sapka", "bere", "kasket", "baret"]
const HEIGHTS := [0.95, 1.0, 1.05]
const BUILDS := [0.92, 1.0, 1.1]

## Menü sırası: bölüm -> [anahtar, ad]. Renk seçenekleri kutucuk olarak gösterilir.
const PAGES := [
	["Gövde", [["cins", "Vücut"], ["boy", "Boy"], ["yapi", "Yapı"], ["ten", "Ten"]]],
	["Yüz ve saç", [["sac", "Saç"], ["sac_renk", "Saç rengi"], ["sakal", "Sakal"], ["goz", "Göz"], ["gozluk", "Gözlük"]]],
	["Kıyafet", [["kiyafet", "Kıyafet"], ["ust", "Üst renk"], ["alt", "Alt renk"], ["ayakkabi", "Ayakkabı"], ["sapka", "Şapka"], ["sapka_renk", "Şapka rengi"]]],
]
const PRESETS := [
	["Deniz", {}],
	["Ada", {"cins": 1, "ten": 2, "sac": 7, "sac_renk": 2, "goz": 2, "kiyafet": 7, "ust": 5, "ayakkabi": 2}],
	["Kaya", {"ten": 3, "yapi": 2, "boy": 2, "sac": 1, "sakal": 3, "kiyafet": 9, "ust": 4, "alt": 1, "ayakkabi": 3, "sapka": 2}],
	["Defne", {"cins": 1, "ten": 0, "sac": 6, "sac_renk": 4, "goz": 3, "kiyafet": 0, "ust": 13, "alt": 1, "ayakkabi": 1, "gozluk": 2}],
	["Rüzgâr", {"ten": 5, "sac": 0, "sakal": 1, "goz": 1, "kiyafet": 5, "ust": 6, "alt": 1, "ayakkabi": 2, "sapka": 1, "sapka_renk": 1}],
	["Nehir", {"cins": 1, "ten": 6, "sac": 8, "kiyafet": 2, "ust": 7, "ayakkabi": 1, "gozluk": 1}],
	["Toprak", {"ten": 2, "sac": 4, "sac_renk": 5, "sakal": 2, "kiyafet": 8, "ust": 10, "alt": 3, "ayakkabi": 3, "sapka": 3, "sapka_renk": 6}],
	["Işık", {"cins": 1, "ten": 1, "sac": 9, "goz": 1, "kiyafet": 6, "ust": 7, "alt": 1, "ayakkabi": 1, "sapka_renk": 1}],
]


static func count(key: String) -> int:
	match key:
		"cins": return 2
		"boy", "yapi", "gozluk": return 3
		"sakal": return 4
		"sac": return HAIR_NAMES.size()
		"sapka": return HAT_NAMES.size()
		"kiyafet": return LifeData.OUTFITS.size()
	return colors(key).size()


## Renk seçeneklerinin listesi; renk olmayan özellikte boş.
static func colors(key: String, look := {}) -> Array:
	match key:
		"ten": return SKINS
		"sac_renk": return HAIR_COLORS
		"goz": return EYES
		"ust":
			var out := TOPS.duplicate()
			out[0] = LifeData.OUTFITS[int(look.get("kiyafet", 0))][2]
			return out
		"alt": return BOTTOMS
		"ayakkabi": return SHOES
		"sapka_renk": return HATS
	return []


static func text(key: String, i: int) -> String:
	match key:
		"cins": return ["Erkek", "Kadın"][i]
		"boy": return ["Kısa", "Orta", "Uzun"][i]
		"yapi": return ["İnce", "Orta", "İri"][i]
		"sakal": return ["Yok", "Kirli", "Bıyık", "Sakal"][i]
		"gozluk": return ["Yok", "Gözlük", "Güneş gözlüğü"][i]
		"sac": return HAIR_NAMES[i]
		"sapka": return HAT_NAMES[i]
		"kiyafet": return LifeData.OUTFITS[i][0]
	return ""


## Bozuk ya da eksik sözlük geçerli bir görünüme çevrilir.
static func clean(v: Variant) -> Dictionary:
	var out := DEFAULT.duplicate()
	if v is Dictionary:
		for k: String in out:
			var x: Variant = (v as Dictionary).get(k)
			if x is int or x is float:
				out[k] = clampi(int(x), 0, count(k) - 1)
	return out


static func preset(i: int) -> Dictionary:
	return clean(DEFAULT.merged(PRESETS[i][1], true))


static func random(rng: RandomNumberGenerator) -> Dictionary:
	var out := DEFAULT.duplicate()
	for k: String in out:
		out[k] = rng.randi() % count(k)
	if out.cins == 1:
		out.sakal = 0
	elif int(out.sac) >= 5:
		out.sac = rng.randi() % 5
	if rng.randf() < 0.6:
		out.sapka = 0
	if rng.randf() < 0.6:
		out.gozluk = 0
	return out


static func model_id(look: Dictionary) -> String:
	return LifeData.OUTFITS[int(look.kiyafet)][3 if int(look.cins) == 1 else 1]


## Görünümü modele yazar (build_model'den önce).
static func apply(look: Dictionary, m: HumanModel) -> void:
	m.design = look
	m.kenney_id = model_id(look)
	m.skin_color = SKINS[look.ten]
	m.hair_color = HAIR_COLORS[look.sac_renk]
	m.shirt_color = colors("ust", look)[look.ust]
	m.pants_color = BOTTOMS[look.alt]
	m.shoe_color = SHOES[look.ayakkabi]
	m.cap_color = HATS[look.sapka_renk]
	m.height = HEIGHTS[look.boy]
	m.build = BUILDS[look.yapi]
	m.long_sleeves = int(look.kiyafet) != 1
	# kodla çizilen insanın saç biçimleri
	m.hair_style = HumanModel.HAIR_CAP if int(look.sapka) > 0 else [HumanModel.HAIR_BALD, HumanModel.HAIR_SHORT, HumanModel.HAIR_SHORT, HumanModel.HAIR_SHORT, HumanModel.HAIR_BALD,
		HumanModel.HAIR_LONG, HumanModel.HAIR_LONG, HumanModel.HAIR_BUN, HumanModel.HAIR_BUN, HumanModel.HAIR_LONG][look.sac]


## Yüze ve başa takılan parçaların dosya adları.
static func parts(look: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var hat := int(look.sapka) if int(look.sac) != SCARF else 0
	if int(look.sac) > 0:
		out.append("sac_" + HAIR_FILES[look.sac] + ("_s" if hat > 0 else ""))
	if hat > 0:
		out.append("sapka_" + HAT_FILES[hat])
	if int(look.sakal) >= 2:
		out.append("biyik")
	if int(look.gozluk) > 0:
		out.append(["gozluk", "gunes"][int(look.gozluk) - 1])
	return out


# ---------------------------------------------------------------- ağ

## Öteki oyunculara giden görünüm 32 bittir: yaya paketinin kullanılmayan renk alanında taşınır, böylece eski sunucu
## ve oyunlarla uyum bozulmaz. Göz, ayakkabı, boy ve yapı gönderilmez.
const BITS := [["cins", 1], ["ten", 3], ["sac", 4], ["sac_renk", 3], ["sakal", 2], ["sapka", 3], ["sapka_renk", 3], ["gozluk", 2], ["kiyafet", 4], ["ust", 4], ["alt", 3]]
const UNKNOWN := 0xFFFFFFFF


static func encode(look: Dictionary) -> int:
	var n := 0
	for b: Array in BITS:
		n = (n << int(b[1])) | (int(look[b[0]]) & ((1 << int(b[1])) - 1))
	return n


## Eski sürümün gönderdiği beyaz renk ve bozuk değerler boş sözlük verir.
static func decode(n: int) -> Dictionary:
	if n == UNKNOWN:
		return {}
	var out := DEFAULT.duplicate()
	for i in range(BITS.size() - 1, -1, -1):
		var v := n & ((1 << int(BITS[i][1])) - 1)
		n >>= int(BITS[i][1])
		if v >= count(BITS[i][0]):
			return {}
		out[BITS[i][0]] = v
	return out
