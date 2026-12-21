class_name HeistData
extends RefCounted
## Büyük Soygun'un hedefleri (adres, kroki, bekçi rotaları, kameralar, ganimet) ve ekip adayları.
## Kroki harfleri (bir hücre 1.5 m):
##   # duvar   . zemin   D kapı boşluğu   E ön kapı   B arka kapı   V kasa kapısı
##   m banko (üstünden görülür)   k raf ya da sütun (görüşü keser)   P güvenlik masası
##   o vitrin / değerli koli   $ para yığını   a altın

const TARGETS := [
	{
		"ad": "Altın Han Kuyumcusu", "etiket": "ALTIN HAN", "semt": "Eski Çarşı", "tabela": "tabela_kahve",
		"spot": [Vector2i(3, 1), Vector2i(4, 1)], "duvar": Color(0.78, 0.66, 0.5), "bant": Color(0.42, 0.14, 0.12),
		"zemin": [Color(0.62, 0.5, 0.38), Color(0.52, 0.4, 0.3)], "k": "raf", "o": "vitrin",
		"deger": {"o": 450, "$": 1500, "a": 2600}, "yuk": {"o": 4.0, "$": 10.0, "a": 22.0},
		"sure": 75.0, "pim": 3, "yildiz": 0,
		"kroki": [
			"##################",
			"#o.o.o.#....#$..a#",
			"#......#.P..#....#",
			"#......D....V..$.#",
			"#......#....#....#",
			"#..mm..#....######",
			"#..mm..####D######",
			"#................#",
			"#................B",
			"#o..mmmm...mmmm..#",
			"#................#",
			"#o....o..o....o..#",
			"#######E##########",
		],
		"bekci": [
			[Vector2i(2, 7), Vector2i(2, 10), Vector2i(15, 10), Vector2i(15, 7)],
			[Vector2i(9, 5), Vector2i(8, 1), Vector2i(9, 5), Vector2i(11, 8)],
		],
		"kamera": [[Vector2i(1, 8), Vector2(1.0, 0.1)], [Vector2i(8, 5), Vector2(0.5, -1.0)]],
	},
	{
		"ad": "Gümrük Antreposu", "etiket": "GÜMRÜK ANTREPOSU", "semt": "Liman", "tabela": "tabela_ihracat",
		"spot": [Vector2i(14, 3), Vector2i(15, 3)], "duvar": Color(0.55, 0.6, 0.64), "bant": Color(0.2, 0.32, 0.45),
		"zemin": [Color(0.5, 0.5, 0.5), Color(0.46, 0.46, 0.47)], "k": "raf", "o": "vitrin",
		"deger": {"o": 700, "$": 2500, "a": 4500}, "yuk": {"o": 4.0, "$": 10.0, "a": 28.0},
		"sure": 70.0, "pim": 3, "yildiz": 0,
		"kroki": [
			"########################",
			"#....kk....kk....#..$.a#",
			"#.o..kk..o.kk..o.#.....#",
			"#....kk....kk....V....$#",
			"#................#..a..#",
			"#................#######",
			"#.kkkk..kkkk..kk.#.....#",
			"#.kkkk..kkkk..kk.#..P..#",
			"#................D.....#",
			"#................#.....#",
			"#...kk...kk...kk.#######",
			"B...kk.o.kk.o.kk.......#",
			"#...kk...kk...kk.......#",
			"#......................#",
			"###########EE###########",
		],
		"bekci": [
			[Vector2i(1, 4), Vector2i(16, 4), Vector2i(16, 9), Vector2i(1, 9)],
			[Vector2i(22, 13), Vector2i(20, 11), Vector2i(17, 13), Vector2i(2, 13)],
			[Vector2i(18, 8), Vector2i(16, 8), Vector2i(16, 1), Vector2i(16, 8)],
		],
		"kamera": [[Vector2i(16, 1), Vector2(-0.35, 1.0)], [Vector2i(1, 1), Vector2(0.4, 1.0)], [Vector2i(22, 11), Vector2(-1.0, 0.35)]],
	},
	{
		"ad": "Kule Bank", "etiket": "KULE BANK", "semt": "Merkez", "tabela": "tabela_soguk",
		"spot": [Vector2i(8, 6), Vector2i(8, 5)], "duvar": Color(0.8, 0.79, 0.74), "bant": Color(0.16, 0.24, 0.36),
		"zemin": [Color(0.82, 0.8, 0.75), Color(0.6, 0.6, 0.6)], "k": "sutun", "o": "vitrin",
		"deger": {"o": 900, "$": 5000, "a": 9000}, "yuk": {"o": 4.0, "$": 10.0, "a": 28.0},
		"sure": 65.0, "pim": 4, "yildiz": 1,
		"kroki": [
			"##############################",
			"#......#.......#....#$..a..$.#",
			"#.mm...#..mm...#.P..#........#",
			"#.mm...#..mm...#....#a......a#",
			"#......#.......#....#........#",
			"###D######D######D###$......$#",
			"#...................V........#",
			"#...................##########",
			"######D#########D##..........#",
			"#o.......kk....kk.#..........#",
			"#.................D..mm..mm..#",
			"#o...mmmmmmmmmmm..#..mm..mm..#",
			"#.................#..........#",
			"#..kk.........kk..#......o..o#",
			"#.................######D#####",
			"#..kk.........kk.............B",
			"#............................#",
			"#o......o........o......o....#",
			"#............................#",
			"#############EE###############",
		],
		"bekci": [
			[Vector2i(2, 14), Vector2i(16, 14), Vector2i(16, 16), Vector2i(2, 16)],
			[Vector2i(1, 6), Vector2i(19, 6), Vector2i(19, 12), Vector2i(19, 6)],
			[Vector2i(16, 18), Vector2i(4, 17), Vector2i(16, 16), Vector2i(27, 16), Vector2i(24, 15), Vector2i(24, 12)],
			[Vector2i(19, 9), Vector2i(28, 9), Vector2i(28, 12), Vector2i(19, 12)],
			[Vector2i(2, 12), Vector2i(16, 12), Vector2i(14, 9), Vector2i(4, 9)],
		],
		"kamera": [[Vector2i(1, 13), Vector2(1.0, 0.35)], [Vector2i(1, 7), Vector2(1.0, -0.1)], [Vector2i(28, 8), Vector2(-1.0, 0.5)],
			[Vector2i(12, 18), Vector2(1.0, -0.35)]],
	},
]

## [ad, pay, açıklama]
const HACKERS := [
	["yok", 0.0, "kameralar açık"],
	["Çırak Efe", 0.06, "kameralar ilk 30 sn kapalı"],
	["Usta Nalan", 0.14, "kameralar kapalı, polis 20 sn geç gelir"],
]
const DRIVERS := [
	["yok", 0.0, "kendi aracınla kaçarsın"],
	["Acemi Sadık", 0.05, "kapıda sedan bekler"],
	["Rüzgâr Meltem", 0.12, "kapıda güçlü spor araba, 1 yıldız eksik"],
]
const KIND := {"o": "değerli parça", "$": "para", "a": "altın"}
const TAKE := {"o": 1.4, "$": 2.2, "a": 3.2}      # almak için E'yi basılı tutma süresi


## Hedefteki bütün ganimetin değeri.
static func total(i: int) -> int:
	var t: Dictionary = TARGETS[i]
	var sum := 0
	for r: String in t.kroki:
		for c in r:
			sum += int((t.deger as Dictionary).get(c, 0))
	return sum
