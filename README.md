# Asfalt Kaçağı

Godot 4.6 ile yapılmış, sürüş ve polis kovalamacası odaklı açık dünya prototipi.
Şehrin yerleşimi ve sesler kodla üretiliyor. Araç, silah, bina, sokak eşyası, ev eşyası ve tabela modelleri Blender'da betiklerle yapıldı (`tools/blender`); ağaçlar hazır bir low-poly paketten çevrildi; karakter modelleri Kenney'in ücretsiz (CC0) "Mini Characters" paketinden geliyor (`assets/kenney`). Ayarlardan kodla çizilen modellere de geçilebilir.

## Çalıştırma
Tarayıcıda oyna: https://johntitor08.github.io/asfalt-kacagi/ (dosyaları `gh-pages` dalında)

Tarayıcıda oyna ya da Windows sürümünü indir: https://johntitortheprog.itch.io/asfalt-kacagi

Kaynaktan çalıştırmak için Godot 4.6 ile `project.godot` dosyasını açıp F5'e bas.

### Web sürümü
Tarayıcıda klavye ve fare (ya da gamepad) ile oynanır; telefon desteklenmez. Esc fareyi serbest bırakır ve oyunu duraklatır, P de duraklatır. Kayıtlar tarayıcıda tutulur: site verilerini silersen kaybolurlar. Kare hızı düşükse görüntü kalitesi kendiliğinden düşer (aşağıda "Görüntü kalitesi").

Derlemek için "Web" dışa aktarma ayarını kullan (Godot 4.6.3 web şablonları, iş parçacıksız): `godot --headless --path . --export-release "Web" build/web/index.html`. Tarayıcıda ses üretimi oyunu dondurduğu için bütün sesler önceden üretilip `assets/ses_web/banka.res` dosyasına yazılır; ses kodunu değiştirince `godot --headless --path . -- --ses-bankasi` ile yenile. Masaüstü sürümü sesleri eskisi gibi açılışta üretir.

fiuby.com paketi (https://fiuby.com/games/asfalt-kacagi) için web derlemesinden sonra `python tools/fiuby_paketi.py build/web cikti.zip` çalıştırıp zip'i sayfanın Web satırına yükle. Ham derleme orada siyah ekranda kalır; nedeni betiğin başında yazıyor.

### Görüntü kalitesi
Ayarlar'da **Görüntü kalitesi**: Yüksek, Orta, Düşük, En düşük ya da Otomatik (varsayılan). Otomatik, kare hızı üç saniye boyunca düşük kalırsa bir kademe iner; her açılışta yeniden ölçer, kendiliğinden yükseltmez.

| Kademe | Kenar yumuşatma | Gölge | Çözünürlük | Görüş |
|---|---|---|---|---|
| Yüksek | 4x | 180 m, ortam gölgesi | tam | tam |
| Orta | 2x | 120 m | tam | %90 |
| Düşük | yok | 70 m | %80 | %70 |
| En düşük | yok | yok (parıltı da yok) | %65 | %55 |

Tarayıcıda kademeler biraz farklıdır: Yüksek'te kenar yumuşatma 2x'tir, çözünürlük hiç düşürülmez (orada yavaşlatıyor) ve gölge kapanmaz, 30 m'ye iner. Gölge türünü oyun sırasında değiştirmek tarayıcıda bütün gölgelendiricileri yeniden derletip oyunu bir saniyeden uzun dondurur; `quality.gd` bunu bilerek yapmaz.

## Online oyun
Ana menüde **Online oyna**: adını yaz, **Bağlan**'a bas. Windows ve tarayıcı oyuncuları aynı şehirde buluşur; bir şehirde en çok 8 kişi olur, dolunca yeni şehir açılır. Arkadaşlarınla buluşmak için hepiniz aynı **şehir kodunu** yazın (kodu kendiniz uydurursunuz).

- **Ortak olanlar:** öteki oyuncular (yaya ya da araçta, adları üstlerinde, haritada renkli kareler), araçlarla çarpışma, korna, siren, silah sesi, saat, hava ve sohbet.
- **Kişisel olanlar:** polis ve aranma, görevler, trafik, yayalar, para ve kayıt. Oyuncular birbirine hasar veremez. İlerlemen son kaydından sürer, online kazandıkların da kaydına işlenir.
- **Tuşlar:** Enter sohbet (Esc vazgeçer), Tab basılıyken oyuncu listesi. T ile zaman hızlandırma online'da kapalıdır.
- Duraklatınca adının yanında "(duraklattı)" yazar ve aracına çarpılmaz. Bağlantı koparsa oyun tek kişilik sürer.

**Sunucu:** aynı proje `-- --sunucu --port=7860` ile açılınca oyunu çizmez, aktarıcı sunucu olur (`scripts/net.gd`; WebSocket). Aynı ağda denemek için `sunucu.ps1` (Windows) ya da `sunucu.sh` (Linux) yeter; oyunda "Sunucu" kutusuna bilgisayarın adresi yazılır. İnternete açmak için Linux'ta `./deploy/kur.sh`: sunucuyu ve Cloudflare tünelini servis olarak kurar, tünelin güncel adresini oyunun okuduğu gist dosyasına yazar. Ağ düzenini değiştirince `net.gd` içindeki `VERSION` artırılır; eski sürümler "oyunu güncelle" uyarısı alır. Şehir her bilgisayarda aynı tohumla kurulur: açılıştaki `[sehir] ... iz` değeri bütün sürümlerde aynı olmalıdır.

## Kontroller
| Tuş | İşlev |
|---|---|
| W / ↑ | Gaz |
| S / ↓ | Fren, durunca geri vites |
| A D / ← → | Direksiyon |
| Boşluk | El freni (drift) / yayayken zıpla / helikopterde tırman, atlayınca paraşütü aç |
| F | Araçtan in / yakındaki araca bin (doluysa çal) / uçan helikopterden atla |
| E (yayayken) | Selam ver, satıcıdan al, müzisyene bahşiş ver, sokak hayvanını sev, bardak oyunu oyna, "EVİN" işaretinde evine gir |
| Shift | Koş (yayayken) / nitro (araçta, takılıysa) / ön tekeri kaldır (motosiklette, gazla birlikte) / helikopterde alçal |
| G | Kanunsuz görevini başlat / bırak (polis aracındayken); itfaiye nöbetini başlat / bırak (itfaiye aracındayken); kapkaçta aldığın çantayı kendine sakla |
| Fare | Kamerayı çevir |
| C | Arkaya bak |
| T (basılı tut) | Zamanı 40 kat hızlandır |
| Backspace | Aktif görevi iptal et |
| Sağ tık (basılı) | Nişan al (yayayken omuz üstü kamera) |
| Sol tık | Ateş et (araçtayken kameranın baktığı yere); itfaiye aracında su topu |
| 1 / 2 / 3, Q | Silah seç (aynı tuşa tekrar basınca silahı indirirsin) / sıradaki silah |
| 1 / 2 (garaj işaretinde, yayayken) | Garajdaki aracı çıkar |
| 1-5 (modifiye atölyesinde, araçta) | Motor, fren, zırh yükselt / nitro, patlamaz lastik tak |
| K (yayayken) | Fotoğraf çek (simge yerler için) |
| R (yayayken) | Şarjör değiştir |
| N / fare tekerleği | Radyo istasyonu değiştir (araçtayken) |
| H | Korna |
| - / + | Müzik sesini azalt / artır |
| R | Aracı düzelt |
| Esc / P / gamepad Start | Duraklatma menüsü (Harita, Kaydet, Yükle, Ayarlar, Ana menü, Çık) |
| M / gamepad Back | Büyük harita (oyunu durdurur) |
| Enter / Tab (online) | Sohbet / oyuncu listesi |

Evdeyken:

| Tuş | İşlev |
|---|---|
| Sol tık | Eşyaya, kişiye ya da kendine: iş menüsü / boş yere: oraya yürü |
| Sağ tuşla sürükle, Q / E | Kamerayı döndür |
| WASD, tekerlek | Kamerayı kaydır, yakınlaştır |
| Boşluk, 1 / 2 / 3 | Zamanı durdur, hızı seç (1x, 3x, 8x) |
| B | Eşya al (R döndürür, sol tık koyar, sağ tık vazgeçer, Delete satar) |
| Esc | Açık paneli kapat / menü |

Evde klavye ve fare gerekir.

Gamepad: RT gaz, LT fren, sol çubuk direksiyon/yürüme, sağ çubuk kamera, A el freni/zıpla, X bin/in, LB koş ya da nitro, sol yön tuşu kanunsuz (yayayken E'nin işi), Y düzelt, B arkaya bak, sağ çubuğa basmak fotoğraf.

## Hikâye modu: Kayıp Defter
Üç yıl sonra şehre dönüyorsun. Abin Yusuf bir soygunla suçlanıp kaybolmuş, geride dağılmış bir defter bırakmış. On bölümde defterin sayfalarını topluyor, Yusuf'u buluyor ve limanı yöneten Cevat Demir'in peşine düşüyorsun.

- Haritada ve sokakta **HİKÂYE** işaretine git, E ile konuş. Bölümler sırayla açılır; arada istediğin kadar serbest dolaşabilirsin.
- Konuşmada E sonraki söze geçer, Backspace hepsini atlar. Yolda gelen telefonlar oyunu durdurmaz.
- Bölümlerde araba kovalama, fark edilmeden takip, çatışma, tekneyle kasa toplama ve helikopterle boğazı geçme var. Yanında Selin otururken helikopter lisansı gerekmez.
- Uzun bölümlerde kontrol noktaları var: başarısız olursan ya da Backspace ile bırakırsan oradan sürdürürsün. Aranırken kimse seninle konuşmaz, önce polisi atlat.
- Son bölümde bir seçim yaparsın; hikâyenin iki sonu var. Toplam ödül $15.700, iyi sonda Yusuf'un arabası da garajına gelir.
- Bölüm sürerken kayıt yapılamaz ve öteki işler başlamaz; bölüm bitince oyun kendiliğinden kaydedilir. Online oyunda hikâye kapalıdır.

## Kurallar
- Şehirde 4 polis devriye geziyor (mini haritada mavi noktalar).
- **Aranma:** bir polis aracına çarparsan ya da polisin önünden 108 km/sa üstünde geçersen 1 yıldız alırsın. Sivillere çarpmak da yavaş yavaş yıldız getirir. Polis seni gördükçe kovalamaca kızışır ve yıldız artar (en fazla 5).
- **Kaçış:** hiçbir polis seni belli bir süre göremezse (6 sn + yıldız başına 2.5 sn) aranman biter. Bu sırada yıldızlar yanıp söner.
- **Yakalanma:** polis yanındayken çok yavaşlarsan yakalanma çubuğu dolar.
- **Yaya modu:** F ile araçtan inersin: karakter koltuktan kalkıp sürücü tarafından dışarı adım atar. Binerken karakter aracın yanına yürür, içeri girip oturur. Kodla çizilen modellerde sürücü kapısı da açılıp arkasından kapanır. Hızlı giderken (yaklaşık 15 km/sa üstü) ya da kapı tarafı duvara dayalıyken animasyonsuz, anında inersin. Bıraktığın araç park hâlinde kalır. Sivil aracı çalınca şoför kaçar; bunu polis görürse yıldız alırsın. Polis aracını çalmak her zaman yıldız getirir.
- **Hazır modeller (varsayılan):** araçlar Blender'da yapılan modellerle, insanlar Kenney model paketiyle çizilir. Blender araç dosyaları yoksa araçlar Kenney "Car Kit" modellerine döner.
  - **Araçlar:** her türün Blender'da yapılmış kendi modeli var: sedan (üç hacimli, kaput çizgili), kompakt (dik arka camlı, tavan spoylerli hatchback), spor (alçak, uzun kaputlu, kaput menfezli, yan hava girişli, arka kanatlı, çift egzozlu), taksi (sarı, damalı şeritli, tavan levhalı), polis (siyah-beyaz, tepe lambalı, ön koruma demirli), pikap (krom ızgaralı ve tamponlu, açık kasalı), minibüs (yan camlı, sürgülü kapılı, tavan raylı) ve kamyon (kabin spoylerli, beyaz kasalı, boya şeritli, çift arka dingilli). İtfaiye aracının da kendi modeli var: kırmızı, kepenkli dolaplı, tavanında merdiven, tepe lambası ve ayrı bir düğüm olarak dönen su topu. Hepsinde teker kemerleri, kapı çizgileri ve kolları, aynalar, plakalar, sinyaller ve beş kollu jantlar var. Gövde aracın fizik kutusuna oturacak biçimde ölçeklenir, tekerlekler modelin kendi tekerlekleridir. Gövde rengi korunur: paletteki boya tonu araca özel renkle değiştirilir, böylece trafikteki renk çeşitliliği ve boyahane çalışır (taksi ve polis kendi renginde kalır). Farlar, stop lambaları ve polis tepe lambası modelin kendi lambalarının yerinde yanar; patlayan araç kararır. Hazır modellerde kapı açılmaz ve içerisi görünmez, bu yüzden sürücüler gösterilmez.
  - **İnsanlar:** 11 farklı yaya modeli, takım elbiseli oyuncu ve kasketli, rozetli polis. Modelin kendi animasyonları oynar: dururken bekleme, yürürken yürüme, koşarken koşma, araçta sürme. Seçili silah her zaman sağ elde görünür (aşağıda "Eldeki silah").
  - **Ayar:** Ayarlar'daki "Hazır modeller (yeniden başlatınca)" kapatılırsa aşağıdaki kodla çizilen modeller kullanılır. Değişiklik oyunu yeniden açınca geçerli olur.
- **Karakterler (kodla çizilen modeller):** insanlar dizden ve dirsekten bükülen uzuvlarla, yüz (göz, kaş, burun, ağız, kulak), saç ya da şapka ve ayakkabıyla çizilir. Yayaların gömlek, pantolon, ten ve saç rengi, saç biçimi (kısa, uzun, topuz, kel, kasket), kol boyu ve boyu rastgeledir. Oyuncu kırmızı ceketli, polis lacivert üniformalı ve kasketlidir.
- **Araçta oturanlar (kodla çizilen modeller):** trafikteki araçların direksiyonunda bir sürücü, polis araçlarında iki memur oturur; camdan görünürler (minibüs ve kamyonun kabini kapalıdır). Sürücünün kolları direksiyonla döner. Sürücülü bir aracı çalınca sürücü kapıdan fırlayıp kaçar. Memurlar inince koltuklar boşalır, geri binince dolar. Taksi yolcusu ön koltukta oturur ve kaldırım tarafından iner.
- **Yayalar:** kaldırımlarda yürürler, hızla yaklaşan araçtan kaçarlar, çarpılınca düşüp kalkarlar. Yayaya çarpmak aranma getirir.
- **Yayayken polis:** polis aracı yanına yanaşır, memurlar inip sana koşar. 1 yıldızda yakına gelirlerse yakalanırsın; koşarak uzaklaşabilirsin. Araçlar sana da çarpabilir.
- **Eldeki silah:** seçtiğin silah karakterin sağ elinde durur, silahsızken (aynı tuşa tekrar basınca) eli boştur. Her silahın Blender'da yapılmış kendi modeli var: tabancada sürgü kanalları, gez-arpacık ve kabza kaplaması; hafif makinelide ray, soğutma delikli namlu kılıfı, uzun şarjör ve tel dipçik; pompalıda uzun namlu ve şarjör borusu, oluklu ahşap pompa ve lastik pedli ahşap dipçik. Modeller `tools/blender/silahlar.py` betiğiyle üretilir (aşağıda "Blender modelleri"); dosyalar yoksa oyun aynı ölçülerde kodla çizilen basit modellere döner. Yürürken ve koşarken silahı yanında, namlusu ileri-aşağı bakacak şekilde taşır; arkadan bakan kameradan da görünür. Nişan alınca silahı doğrultur, hafif makineliyi ve pompalıyı iki elle tutar. Mermiler namlunun ucundan çıkar. Araçtayken silah görünmez, inince yine eldedir. Polis memurları da tabancalarını elde taşır.
- **Silahlar:** tabancayla başlarsın. Tabanca ve hafif makineli araçtan da kullanılır, pompalı yalnızca yayayken. Silah sesi yayaları kaçırır. Bir sivili vurmak, polise ya da polis aracına ateş etmek, polisin gözü önünde ateş açmak yıldız getirir.
- **Polisle çatışma:** 2 yıldızdan itibaren memurlar araçtan inip ateş eder (hareket edersen daha zor vururlar). 3 yıldızdan itibaren polis araçlarından da ateş edilir. Memurlar uzaklaşınca araçlarına dönüp kovalamacaya devam eder. 2+ yıldızda yayayken ancak durursan ve bir memur dibine gelirse yakalanırsın.
- **Silahçı** (turuncu işaret, 2 dükkân): yayayken içine gir, 1-4 ile silah, mermi ya da ilk yardım satın al. Aranırken satış yapılmaz. Yakalanınca hafif makineli ve pompalına el konur, tabanca kalır. Silahların ve mermin de kayda yazılır.
- **Görevler:** şehirde her görev türünün renkli bir ışık işareti var; mini haritada da renkli kareyle görünür, harita dışındaysa kenarda yön gösterir. İçine girince görev başlar. Aranırken görev alınamaz. Hedef her zaman uzaktan görünen bir ışık sütunuyla işaretlenir.
  - **Kurye** (sarı): paketi al, süre dolmadan teslim et. Ödül mesafeye ve artan süreye göre.
  - **Araç hırsızlığı** (mor): işaretli spor aracı çal. Alarm çalar ve 1 yıldız alırsın. Polisi atlatıp aracı garaja getir. Ödül, aracın hasarına göre en fazla $1.200.
  - **Soygun** (kırmızı): bankaya git, 5 saniye bölgede kal. 3 yıldız gelir; polisi atlatıp saklanma yerine ulaş. Ödül $2.500.
  - **Zamana karşı** (camgöbeği, araç gerekir): 8 kontrol noktasından süre dolmadan geç.
- **Sokak yarışı:** şehirde iki deniz yeşili "SOKAK YARIŞI" buluşma noktası var (mini haritada ve büyük haritada deniz yeşili kare). Araçla işaretin içinde durunca 150 ₺ katılım ücreti ödenir ve yarış başlar:
  - Sen ve üç rakip (Şimşek ve Gölge spor arabada, Kurt kompakt araçta) yola 2×2 ızgara hâlinde dizilirsiniz; sen arka sıradan başlarsın. 3-2-1 geri sayımı boyunca araçlar kıpırdamaz.
  - Parkur, aynı kavşağa iki kez uğramayan 11 kavşaktan geçen yaklaşık 750 m'lik bir sprint. Sıradaki kontrol noktası yolun üstünde dönen bir çember, bitiş beyaz "BİTİŞ" işaretiyle gösterilir; GPS rotası sıradaki noktaya çizilir. Trafik açıktır.
  - Ekranda anlık sıran ve geçen süre, mini haritada rakiplerin renkli noktaları görünür.
  - Rakipler önlerindeki iki üç virajı hesaba katıp önceden fren yapar, düzlükte 140 km/s'ye çıkar, öndeki araçları uzaktan görüp şerit değiştirerek geçer. Fazla öne geçen rakip biraz yavaşlar, geride kalan biraz hızlanır. Devrilen rakip doğrulur; uzun süre takılan rakip, sen uzaktaysan yola geri konur.
  - Birinciye mesafeye göre yaklaşık 900 ₺, ikinciye 300 ₺ ödül verilir. Bitişte sıralama ve süre gösterilir.
  - Araçtan inersen, aracın hurdaya dönerse, yakalanırsan ya da Backspace'e basarsan yarışı kaybedersin; ücret geri verilmez. Aranırken, görev sürerken ya da taksinde yolcu varken yarışa katılamazsın; yarış sürerken görev noktaları gizlenir ve taksi yolcusu çıkmaz.
- **Taksi işi:** bir taksiye bin (trafikteki sarı taksileri çalabilirsin). Yakınlarda kaldırımda el sallayan bir yolcu belirir: üstünde açık sarı "YOLCU" işareti, mini haritada ve büyük haritada açık sarı kare olur. Yanına yavaşça yanaş; yolcu yürüyüp biner ve nereye gitmek istediğini söyler (bir mahalle ya da Kule, Meydan, Deniz Feneri, Saat Kulesi, Gölet gibi bilinen bir yer). GPS rotası çizilir, ekranda taksimetre işler. Hedefte yavaşlayınca yolcu iner ve ödeme yapar:
  - **Ücret** mesafeye göredir (yaklaşık $60 + metre başına $0,8).
  - **Bahşiş** erken varırsan artar, yolda araca gelen her hasarla azalır.
  - **Seri:** art arda her başarılı sefer toplamı %10 artırır (en fazla %50).
  - Süre dolarsa, aranmaya başlarsan ya da araçtan inersen yolcu ücret ödemeden iner ve seri sıfırlanır. Yolcu araçtayken görev alınamaz, araç garaja konamaz. Görev sürerken yeni yolcu çıkmaz.
- **Garaj:** Merkez, Liman ve Yeşiltepe'de birer garajın var (açık mavi "GARAJ" işareti), her birinde 2 yuva. Araçla işaretin içine yavaşça girersen araç garaja konur, sen yanında inersin. Yayayken işaretin içinde durunca garaj listesi açılır; 1 ya da 2 ile aracı çıkarıp binersin. Araç türü, rengi, hasarı ve radyo istasyonu korunur; garajlar kayda yazılır. Aranırken garaj kapalıdır; görev aracı garaja konmaz.
- **İşletmeler** (açık yeşil işaret, her mahallede bir tane): satılık işletmenin işaretinde yayayken durunca panel açılır, 1 ile satın alırsın. Sahip olduğun işletme her oyun saati kasasına gelir koyar; kasada en fazla 12 saatlik gelir birikir, gerisi boşa gider. Kasayı toplamak için işarete yayayken ya da araçla yavaşça uğra. Aranırken satın alınmaz, kasa toplanmaz. Satın alınca işaretin yazısı işletmenin adına döner. Her işletmenin işaretinin yanında, kaldırım kenarında adının yazdığı asma bir tabela durur; simgesi işine göredir (fincan, su damlası ve köpük, dişli ve lastikler, kar tanesi, neon çerçeveli yıldız).

  | İşletme | Mahalle | Fiyat | Saatlik gelir | Ayrıcalık |
  |---|---|---|---|---|
  | Köşe Kahvesi | Eski Çarşı | $2.500 | $50 | yayayken uğrayınca canın dolar |
  | Oto Yıkama | Yeşiltepe | $4.000 | $80 | boya & tamir yarı fiyatına |
  | Hurdalık | Sanayi | $6.000 | $120 | aracın hurdaya dönünce $250 hurda parası |
  | Soğuk Hava Deposu | Liman | $7.500 | $150 | Liman ihracatı %20 fazla öder |
  | Gece Kulübü | Merkez | $15.000 | $300 | gece (22:00-06:00) iki kat gelir |

- **Liman ihracatı** (bronz "İHRACAT" işareti, rıhtım yolunda geminin bordasında; yanında konteyner simgeli "LİMAN İHRACAT" tabelası): her gün üç farklı araç türü istenir. İstenen türde bir aracı işaretin içine yavaşça getirince araç gemiye yüklenir, parası ödenir ve sen yanında inersin. Taban fiyatlar: kompakt $500, taksi $650, sedan $700, pikap $900, minibüs $1.000, spor araba $1.500, kamyon $1.800. Hasarsız araç tam fiyatı alır, tamamen hurda olmaya yakın araç %40'ını. Üçü de teslim edilince $1.500 prim gelir. Liste her sabah 06:00'da yenilenir. Listedeki türde bir araca binince ekranda haber çıkar. Yayayken işaretin içinde durunca liste görünür; duraklatma menüsündeki istatistiklerde de yazar. Polis aracı ve görev aracı alınmaz, aranırken ya da taksinde yolcu varken teslim yapılmaz.
- **Kayıp kasetler:** şehre 24 parlayan turuncu kaset saklandı (Merkez'de 6, Eski Çarşı'da 5, Liman'da 4, Sanayi'de 4, Yeşiltepe'de 5). Kaldırımlarda ve parkların çimenlerinde dönerler, gece de parlarlar. Büyük haritada görünmezler; mini haritada yalnızca 60 m yakınındayken belirirler. Yayayken ya da araçla üstünden geçince toplanır. Her kaset $100 getirir; her altıncıda $500 ek ödül, hepsi toplanınca $5.000 büyük ödül var. Yerleri her oyunda aynıdır.
- **Modifiye atölyesi** (çelik mavisi "MODİFİYE" işareti, Sanayi'de, çapraz anahtarlı tabelasıyla): araçla işaretin içinde yavaşça dur, panel açılır; 1-5 ile o an sürdüğün araca parça taktırırsın. Yükseltmeler araçla birlikte kalır: garaja ve kayda yazılır, garaj listesinde "M2 F3 Z1 N L" gibi görünür. Aranırken atölye çalışmaz.

  | Tuş | Parça | Seviyeler ve fiyat | Etki |
  |---|---|---|---|
  | 1 | Motor | $800 / $1.600 / $3.000 | güç +%12 / +%25 / +%40, azami hız +%4 / +%8 / +%12 |
  | 2 | Fren | $500 / $1.000 / $1.800 | fren gücü +%15 / +%30 / +%45 |
  | 3 | Zırh | $900 / $1.800 / $3.200 | çarpışma ve kurşun hasarı -%20 / -%35 / -%50 |
  | 4 | Nitro | $2.500 | gaza basarken Shift: 3 saniye boyunca neredeyse iki kat itiş ve %25 daha yüksek azami hız; boşalan tüp 20 saniyede dolar |
  | 5 | Lastik | $2.000 | patlamaz lastik: çivili şeritten etkilenmez; takılınca patlak lastikler de değişir |

- **Para nakil aracı:** gündüz (09:00-18:00) yaklaşık dört oyun saatinde bir, yanlarında "PARA NAKİL" yazan koyu yeşil zırhlı bir minibüs şehrin bir yerinden en az 8 blok öteye para taşır. Yola çıkınca haber gelir; mini haritada ve büyük haritada altın kareyle görünür. Ona saldırınca alarm verir, hızlanır ve 1 yıldız alırsın. Zırhlıdır (sıradan minibüsün yarısı kadar hasar alır); canı %40'a inince durur, arka kapısından toplam $2.400-3.600'lık üç para çantası saçılır ve aranman 2 yıldıza çıkar. Çantaları yayayken ya da araçla üstünden geçerek topla; 90 saniye içinde alınmayanlar kaybolur. Araç varış noktasına ulaşırsa fırsat kaçar. Aranırken, görev, yarış ya da kanunsuz görevi sürerken ve taksinde yolcu varken sefer başlamaz.
- **Kanunsuz görevleri:** bir polis aracındayken (çalınmış olabilir) G'ye bas. Siren açılır, 120-220 m ötede bir şüpheli kaçmaya başlar; mini haritada ve büyük haritada kırmızı kareyle görünür. Ona çarparak ya da ateş ederek canını %30'a indir: şüpheli etkisiz kalır, seviye × $250 ödül alırsın ve birkaç saniye sonra sıradaki, daha hızlı şüpheli çıkar. Her şüpheli için 2,5 dakikan var. Bu sırada şüpheliye çarpmak ve ateş etmek aranma getirmez (sivillere ve polise yine getirir). Süre dolarsa, polis aracından inersen, aranırsan ya da G'ye (veya Backspace'e) basarsan görev biter. Aranırken başlatılamaz.
- **İtfaiye:** Yeşiltepe'deki itfaiye istasyonunun (kırmızı-turuncu "İTFAİYE" işareti ve tabelası) önündeki kaldırımda kırmızı bir itfaiye aracı bekler; binmek suç değildir, araç alındıktan bir buçuk dakika sonra yenisi gelir. Aracın tavanında merdiven, tepe lambası ve dönen bir su topu var. Su topu araçtayken sol tıkla (basılı) çalışır, nişanı kamera verir (fareyle çevrilir); kamera bir alevin yakınına bakınca top kendiliğinden o aleve yönelir. Erimi 38 m'dir, suyun değdiği araçları iter. Bu araçtan silah kullanılmaz. İtfaiye aracındayken G'ye basınca nöbet başlar: 220-650 m ötede bir binanın önünde yangın çıkar. Kara dumanı uzaktan görünür, haritada yanıp sönen işaret ve GPS rotası onu gösterir; yolda siren açıktır. Varış süresi (uzaklığa göre) geçerse yangın büyür. Yangın yerinde 1:50 içinde bütün alevleri söndür: sulanmayan alevler büyür, güçlü alevler cephe boyunca yanına sıçrar; alev sayısı 14'e varırsa yangın kontrolden çıkar ve nöbet biter. Her yangın $150 × seviye + $300 ve artan her saniye için $3 kazandırır, sonra birkaç saniyede bir sonraki (bir alev daha büyük, daha hızlı yayılan) ihbar gelir. Yayayken alevin içine girmek can götürür. Araçtan inip 10 saniye içinde dönmezsen, aranırsan ya da yeniden G'ye (veya Backspace'e) basarsan nöbet biter. Nöbet sürerken kayıt yapılamaz, başka iş alınamaz. 10 yangın söndürmek "Ateşle dans" başarımını açar.
- **Drift puanı:** araç hızla (32 km/sa üstü) yana kayarken, yani burnuyla gidiş yönü arasında 15-100 derece varken puan toplar; puan hıza ve kayma açısına göre artar. Kesintisiz kaydıkça çarpan her 2 saniyede bir artar (en fazla ×5). Puan ve çarpan ekranın altında turuncu yazıyla görünür. Kayma bittikten sonra 1,3 saniye içinde yeniden kaymazsan puan paraya çevrilir (25 puan = $1, en az 200 puan gerekir); bu sırada bir yere çarparsan puanın tamamı gider. En iyi drift ve driftten kazanç istatistiklere yazılır. El freniyle (Boşluk) dönmek en kolay yoludur.
- **Atlama rampaları:** şehrin düz yollarında, her mahallede ikişer tane olmak üzere 10 rampa var (sarı şeritli koyu çelik, arkası ikaz şeritli). Rampalar yolun ortasında, iki şeridin arasında durur: trafik yanlarından geçer, sokak yarışı rotaları rampalı yollardan geçmez. Mini haritada ve büyük haritada turuncu karelerle görünürler (atlanınca kaybolurlar). Rampaya en az 47 km/sa ile gir; araç havadayken zaman yavaşlar. En az 25 m uçup tekerleklerin üstüne düşersen atlayış sayılır: her rampanın ilk atlayışı $500, onuncusu ayrıca $5.000 büyük ödül verir. Sonraki atlayışlarda mesafe, havada kalma süresi ve rekor gösterilir. Tamamlanan rampalar ve en uzun atlayış kayda yazılır.
- **Kapkaç:** gündüz ve akşam (07:00-23:00) birkaç dakikada bir, yakınlardaki bir yayanın çantası çalınır. Kurban yerinde el sallayıp "Hırsız! Çantam!" diye bağırır, hırsız elinde çantayla kaldırımlarda köşeden köşeye, senden uzaklaşacak yönde koşar (koşan oyuncudan biraz yavaştır). Mini haritada pembe kareyle görünür; yakalamak için 60 saniyen var, 150 m'den fazla açılırsa kaçar. Yaya yetişirsen onu yere yatırırsın; araçla çarpmak ya da ateş etmek de durdurur ve aranma getirmez (öldürmek getirir). Düşen çantayı al:
  - Sahibine götürürsen (açık mavi kare) $300 ödül alırsın.
  - G'ye basıp kendine saklarsan içindeki $300-600 senin olur ama polis haber alır, 1 yıldız aranırsın.
  - Aranırken, görev, yarış ya da kanunsuz görevi sürerken ve taksinde yolcu varken kapkaç olmaz.
- **Hız kameraları:** şehrin düz yollarında 8 radar direği var (bir mahallede en çok iki tane). Direğin üstünde hedef hız yazar (110-150 km/sa). Önünden hedefin üstünde geçersen flaş patlar: her kameranın ilk geçişi $400, sekizincisi ayrıca $4.000 büyük ödül verir. Kamera iki yönü de ölçer; yavaş geçişte yalnızca ölçülen hız gösterilir. Geçilen kameranın direğinde artık rekorun yazar ve kamera haritadan kalkar (beyaz kare). Geçilen kameralar ve rekorlar kayda yazılır.
- **Günlük görevler:** her oyun günü sabah 06:00'da üç yeni görev seçilir (taksi seferi, görev, yarış birinciliği, ihracat, araç çalma, yol, drift puanı, rampa atlayışı, hız kamerası, polisi atlatma, kapkaç, ödül avı, para nakil soygunu, kaçakçılık, barikat aşma, helikopterden kaçma, fotoğraf). Dünkü görevler ertesi gün mümkünse tekrar gelmez. Liste ve ilerleme Esc menüsünde görünür. Her görev bitince ödülü ($400-900) hemen ödenir; üçü de aynı gün biterse $1.500 ek ödül var. Bir oyun günü 16 dakika sürer.
- **Ödül avı:** Merkez'deki "ÖDÜL AVCILARI" bürosunun önündeki pembe işarete gir. Büro sana uzak bir mahallede, bir köşede korumalarıyla bekleyen bir kaçağı gösterir (haritada pembe kare, başında "ARANAN" yazısı). 5 dakikan var:
  - Korumalar seni 28 m'den görür ya da silah sesi duyarsa ateş açar; kaçak koşarak kaçar, 170 m'den fazla açılırsa kaybedersin.
  - Kaçağı vurarak, araçla çarparak ya da yaya yetişerek yere düşür, sonra yanına git (araçla yavaşça yanına dur) ve kelepçele: canlı teslim tam ödül, ölü yarı ödül verir.
  - Korumaları ve kaçağı vurmak aranma getirmez. Her avla zorluk artar: ödül $1.500'den $4.500'e çıkar, koruma sayısı 2'den 5'e, isabetleri de artar.
  - Aranırken, görev, yarış, kanunsuz görevi ya da kapkaç sürerken ve taksinde yolcu varken ilan alınmaz. Yakalanırsan ya da ağır yaralanırsan av biter. Yeni ilan için 45 saniye beklenir. Ulaşılan zorluk kayda yazılır.
- **Polis barikatları:** 3 yıldız ve üstünde, araçla hızlı giderken polis önündeki yola (en az 95 m ileride) barikat kurar: iki polis aracı yolu çapraz keser, önlerinde dubalar ve yola serilmiş sarı saplı çivili şerit durur. Barikatlar 3 yıldızda 26, 4 yıldızda 20, 5 yıldızda 15 saniyede bir kurulur; mini haritada ve büyük haritada mavi kareyle görünür. Önünde durursan memurlar araçtan inip ateş eder; geçip gidersen ya da çarparsan barikat araçları kovalamacaya katılır. Barikatı aşmak istatistiğe yazılır. Polisi atlatınca barikatlar kalkar.
- **Polis helikopteri:** 4 yıldıza çıkınca birkaç saniye sonra polis helikopteri gelir; haritada açık mavi kareyle görünür, yıldızların yanında seni görüp görmediği yazar. Seni gördüğü sürece kaçış süresi işlemez.
  - Binalar görüşünü keser: hızlı gidip köşe dönersen izini kaybeder ve seni son gördüğü yerin çevresinde arar. Yerdeki polis seni görürse yerini ona da bildirir.
  - Gece yalnızca ışıldağının aydınlattığı yeri (ve 30 m yakınını) görür; ışıldak yerde en çok 34 m/sn hızla kayar, yani hızlı bir araç ışıktan çıkabilir.
  - 5 yıldızda içindeki nişancı ateş eder; hareket edersen daha zor vurur.
  - Sağanakta ve yoğun siste uçamaz. 100 saniye sonra yakıt ikmaline gider, en erken 50 saniye sonra döner.
  - Vurup düşürebilirsin (tabancayla yaklaşık 10 isabet): duman çıkarır, dönerek düşer ve patlar; yakınına düşerse zarar verir. Düşürmek ağır suçtur, yenisi en az 2 dakika gelmez. Kamera nişan için 60° yukarı bakabilir.
- **Patlak lastik:** çivili şeridin üstünden geçen tekerin lastiği patlar. Her patlak lastik azami hızı düşürür (dördü de patlaksa yarıdan fazla), tutuşu azaltır ve aracı yavaşlatır; jant yere sürtünüp kıvılcım saçar. Hız göstergesinin altında "LASTİK PATLAK" yazar. Boya & tamir lastikleri de değiştirir. Patlak lastikler garaja ve kayda yazılır. Modifiye atölyesindeki patlamaz lastik (5) takılı araçlar şeritten etkilenmez.
- **Gece kaçakçılığı:** 21:00-05:00 arasında Liman'daki turuncu "KAÇAK MAL" işaretine araçla gir ve yavaşça dur. Aracın tavanına kasalar yüklenir ve üç alıcıdan biri (Eski Çarşı, Yeşiltepe, Sanayi) seçilir (haritada açık turuncu kare). 4 dakikan var:
  - Yolda, en kısa rotanın üstünde ve yanındaki paralel yollarda "POLİS KONTROL" noktaları bekler (mavi kare). Polis seni oradan görürse ya da yanından geçersen fark edilirsin: 2 yıldız aranırsın ve kontrol noktasındakiler peşine düşer.
  - Çarpmalar malı kırar (aracın aldığı hasarın 1,3 katı). Mal %25'in altına düşerse iş biter.
  - Alıcı polis peşindeyken malı almaz: önce polisi atlat, sonra alıcının yanında yavaşça dur.
  - Ödeme alıcının uzaklığına göre $3.000-4.300 arasındadır (Liman içinden bakılınca en yakın alıcı Sanayi, en uzak Eski Çarşı) ve malın sağlam kalan kısmıyla orantılıdır. Hiç fark edilmeden teslim edersen $1.000 temiz iş primi alırsın.
  - Araçtan inip 80 m'den uzaklaşırsan, araç hurdaya dönerse ya da süre dolarsa iş biter. Polis aracına mal yüklenmez. Aranırken, başka bir iş sürerken ya da taksinde yolcu varken iş alınmaz; teslimden sonra yeni iş için bir dakika beklenir.
- **Fotoğraf avı:** yayayken şehrin 8 simge yerini (Saat Kulesi, Gölet, Meydan havuzu, Kule, Fabrika bacası, Liman vinci, Konteyner gemisi, Deniz Feneri) fotoğrafla. Simge yer kadrajın ortasına yakın, uygun uzaklıkta ve önü açıksa ekranın altında "[K] Fotoğraf çek" yazar. K'ye basınca deklanşör sesi ve flaşla kare çekilir, sağ üstte polaroid olarak görünür. Her yerin ilk fotoğrafı $300, sekizincisi ayrıca $3.000 albüm ödülü verir. Çekilmemiş yerler haritada mor kareyle görünür; albüm kayda yazılır ve istatistiklerde görünür.
- **Sokak hayatı:** kaldırımlar, meydanlar ve parklar artık kalabalık. İnsanlar saate göre ortaya çıkar, sağanakta satıcılardan başkası kalmaz; silah sesinde ve üstlerine gelen araçtan herkes kaçar. Sahneler yalnızca yakınındayken kurulur. Yayayken E:
  - **Seyyar satıcılar:** simitçi (06:00-19:00, $10, +20 can), kestaneci (16:00-01:00, $15, +25 can), balık ekmekçi (11:00-23:00, $40, +60 can), çiçekçi (08:00-20:00, $25). Canın doluyken aldığın simit cebine girer (en çok 3). Aranırken satış yapmazlar. Araçla tezgâhı devirmek suçtur.
  - **Yayalar:** selamına karşılık verir, arada bir en yakın kayıp kasetin hangi mahallede olduğunu söyleyip haritana işaretler. Çiçek verirsen bunu kesin yapar. Başka bir hedef noktan varsa ona dokunulmaz.
  - **Müzisyenler:** Meydan'da ve Gölet'te gitar, Saat Kulesi'nde saz çalınır. $20 bahşişe dinleyiciler alkışlar.
  - **Bardak oyunu:** Merkez'de ve Eski Çarşı'da 5 yerde (10:00-21:00). Bilye hilesiz karışır: gözünü ayırmazsan bulursun. Bahis $50'den başlar, bildikçe $100, $200 ve $400 olur, karıştırma hızlanır; bilirsen bahsin iki katını alırsın, bilemezsen bahis $50'ye döner. Dört eli de bilirsen bardakçı kaçar. 1-3 bardak seçer, F kalkar.
  - **Sokak hayvanları:** kediler ve köpekler dolaşır, oturur, araçtan kaçar (ezilmezler). 18'inin adı vardır; ilk sevişinde $50, hepsini bulunca $2.500 alırsın. Tanışmadıkların yaklaşınca mini haritada açık yeşil görünür. Simit verdiğin hayvan bir süre peşinden gelir.
  - **Diğerleri:** köşede sohbet edenler (sözlerinde oyundaki işlere ipuçları var), bankta oturanlar, parkta top oynayanlar (araya girip pası kesebilirsin).
- **Para:** sağ üstte görünür ve kayda yazılır. Başlangıçta $500 var. Yakalanınca kefalet (paranın %10'u, en az $100), ağır yaralanınca $200 hastane masrafı ödersin.
- **Boya & tamir** (yeşil işaret, 4 atölye): araçla içine yavaşça gir. $150 + yıldız başına $200 karşılığında aracın tamir edilir (patlak lastikler de değişir), rengi değişir ve aranman sıfırlanır.
- **Radyo:** her araçta 4 istasyon var. Asfalt FM 98.4 synthwave, Gece Dalgası 91.2 lo-fi, Turbo 126 tekno, Bozkır Radyo 103.5 ise Hicaz makamında, aksak 9/8 ritimli Anadolu ezgileri çalar. Her araç kendi istasyonunu hatırlar; çaldığın araç rastgele bir istasyonla açılır, polis aracında radyo kapalıdır. İstasyonlar yayında kalır, döndüğünde parça o anki yerinden çalar. Araçtan inince radyo susar.
- **Kovalamaca müziği:** aranırken yayaysan ya da radyo kapalıysa gergin bir kovalamaca müziği girer, kurtulunca yavaşça söner.
- **Sesler:** silah, patlama, çarpışma, ayak sesi, araç kapısı ve korna sesleri konumludur: uzaklığa ve yöne göre duyulur. Korna önündeki yayaları kenara kaçırır. Para, görev, yıldız, kurtulma, yakalanma ve ağır yaralanma için ayrı sesler var. Şehirde gündüz uzak trafik uğultusu ve kuşlar, gece cırcır böcekleri, yağmurda yağmur sesi ve gök gürültüsü duyulur. Araç kapısı açılırken ve kapanırken ayrı ses çıkarır.
- **Ev hayatı:** Yeşiltepe'de bir evin var (haritada pembe "Evin" işareti). Yayayken E ile girilir; aranırken, görev sürerken ve online oynarken giremezsin. İlk girişte yaşam simülasyonu başlar:
  - **İhtiyaçlar:** tokluk, enerji, temizlik, tuvalet, eğlence ve sosyallik zamanla azalır, ortalamaları ve yaşadıkların keyfini belirler. Şehirde yarı hızla azalırlar ve etkileri hafiftir: çok yorgunken yavaş koşarsın, keyfin yerindeyken canın yavaşça dolar. Sokakta yemek yemek, hayvan sevmek, drift ve motosiklet hareketleri de ihtiyaçlara yarar.
  - **Eşyalar:** 25 eşya var; her biriyle yapılacak işler farklı (yemek pişir, duş al, bağlama çal, koşu bandında koş, plak dinle...). İşler sıraya girer. "Kendi hâline bırak" açıksa karakter boş kalınca ihtiyacını kendisi giderir. Eşyalar satın alınır, taşınır, fiyatının %60'ına satılır.
  - **Tadilat:** çalışma odası ($3.500) ve kış bahçesi ($6.000) eklenir, duvar ($120) ve döşeme ($160) değişir. Kamera tarafındaki duvarlar alçalır.
  - **Beceri ve meslek:** aşçılık, bilgi, müzik, fitness ve karizma 5 seviyedir. Telefondan ya da bilgisayardan restoran, yazılım, müzik ya da futbol mesleği seçilir; her birinde beş basamak var. Keyifle işe gitmek performansı, performans ve beceri terfiyi getirir.
  - **Komşular:** Elif, Murat, Zeynep, Deniz ve Kemal Amca telefonla davet edilir. Sohbet, şaka, çay ve hediye dostluğu büyütür; Kemal Amca dışındakilerle sevgili olunabilir ve evlenilebilir, eşin eve taşınır.
  - **Faturalar ve istekler:** üç günde bir fatura gelir, bir gün içinde ödenmezse elektrik kesilir. Küçük istekleri yerine getirmek para kazandırır.
  - Evin, eşyaların, ilişkilerin ve mesleğin oyun kaydına girer. Evdeyken şehir durur, saat ve işletme gelirleri işler.
- **Ana menü:** oyun ana menüyle açılır; arkada şehir yaşamaya devam eder, kamera aracının etrafında döner ve Asfalt FM çalar. Kayıt varsa "Devam et" en son kaydı yükler.
- **Kayıt:** 3 elle kayıt yuvası ve bir otomatik kayıt var. Otomatik kayıt her görev bitince, 2 dakikada bir, ana menüye dönerken ve oyundan çıkarken (pencereyi kapatınca da) yapılır. Aranırken ya da görev sürerken kayıt yapılamaz. Kaydedilenler: konum, araç (tür, renk, hasar, patlak lastikler, polis aracı mı, radyo istasyonu, modifiye) ya da yayaysan canın, garajdaki araçlar (modifiyeleri ve lastikleriyle), işletmeler ve kasaları, günün ihracat listesi, toplanan kasetler, tamamlanan atlama rampaları ve en uzun atlayış, geçilen hız kameraları ve rekorları, ödül avı zorluğu, fotoğraf albümü, günün görevleri ve ilerlemesi, saat, hava, para, silahlar ve mermiler, oynama süresi ve istatistikler. Dolu bir yuvanın üzerine yazmak ya da ana menüye dönmek için düğmeye iki kez basılır. Önceki sürümün kaydı (para, silahlar) ilk açılışta otomatik kayda taşınır.
- **İstatistikler:** duraklatma menüsünde görünür: oynama süresi, türlerine göre tamamlanan görevler, görevlerden kazanç, çalınan araç, taksi seferi ve taksiden kazanç, sokak yarışı sayısı, birincilikler ve yarıştan kazanç, sahip olunan işletmeler, saatlik gelir ve işletmelerden kazanç, ihraç edilen araç ve ihracat kazancı, günün ihracat listesi, bulunan kaset sayısı, modifiyeye harcanan para, para nakil soygunu sayısı ve kazancı, kanunsuz görevlerinde ulaşılan en yüksek seviye ve kazanç, drift rekoru ve driftten kazanç, tamamlanan rampalar ve en uzun atlayış, kapkaçta sahibine verilen ve saklanan çantalar ile kazanç, geçilen hız kameraları ve en yüksek ölçüm, yakalanan kaçaklar, ödül avı kazancı ve biten günlük görevler, sürülen araç türleri, kat edilen yol, yakalanma, hastanelik ve hurdaya dönen araç sayısı.
- **Direksiyon hassasiyeti:** oyuncunun aracı yapay zekâ araçlarından daha keskin döner: direksiyon iki kat çabuk döner, merkeze daha da çabuk geri gelir, yüksek hızda daha çok açı kalır, lastikler biraz daha iyi tutar ve bir sapma yardımı aracı dönüşe gecikmeden sokup bırakınca sallanmadan düzeltir. 70 km/sa'te yarım saniyede sedan yaklaşık %50, kamyon %75 daha çok döner. Yardım, kayma büyüyünce dönüşü artırmayı bırakır ve el freni basılıyken kapanır; drift yapılabilir. Ayarlardaki "Direksiyon hassasiyeti" kaydırıcısıyla 0,5–2,0 arasında ayarlanır (varsayılan 1,0).
- **Ayarlar:** ana ses, müzik, efektler, şehir ortamı, fare ve direksiyon hassasiyeti, tam ekran, gölgeler, VSync ve hazır modeller. Anında uygulanır ve kayıtlardan ayrı bir dosyada tutulur.
- **Ses dosyası yok:** bütün müzik ve sesler açılışta kodla üretilir. Müzik arka planda yaklaşık 2-3 saniyede hazırlanır; o sırada radyoda "ayarlanıyor..." yazar.
- **Deniz:** şehrin doğusunda yüzülür ve tekneyle gezilir. Marina'dan sürat teknesi ya da balıkçı teknesi al (F).
  - **Balık:** balık sürüsünün üstünde ya da iskele ucunda E ile olta at, balık vurunca yine E'ye bas. Tuttuklarını Marina'daki balık halinde sat; 20 kg'ın üstündeki balıklar yalnızca açıkta, tekneden tutulur.
  - **Deniz turu:** şamandıra kapılarından süreye karşı geçilir: altın 80 sn ($1.500), gümüş 95 sn ($800), bronz 120 sn ($400).
  - **Yardım çağrısı:** denizde kalan birini bulup kıyıya getirirsen en az $700 alırsın, hızlı olursan $400 daha.
  - Suda yüzen kasalar, Martı Adası'nda $6.000'lık bir gömü var. Aranırken denizdeysen sahil polisi tekneyle gelir.
- **Adalar:** Martı Adası, Kızıltepe (tepesinde lavlı krateri olan yanardağ; lav yakar), Fener Adası ve Harabe Adası. Hepsinin iskelesi var.
- **Ada canavarları:** şehirde ve Poyraz'da canavar yoktur, boğazdaki üç adada vardır. Haritada yeşil kafatası zombileri, kırmızı simge ejderhayı gösterir. Canavar vurmak suç değildir. Hikâye, deniz ve hava işleri ile feribot sürerken sana ilişmezler. Online oyunda herkes kendi canavarlarını görür.
  - **Zombiler:** Harabe Adası'nın mezarlığından kalkarlar; gündüz 5, gece 8 tane olur. Fener Adası'na yalnızca gece çıkarlar. Yürüyen ($25), koşan ($40) ve dev ($250) olmak üzere üç tür vardır. Kafadan isabet 2,5 kat hasar verir. Denize girmezler.
  - **Gece sürüsü:** gece Harabe Adası'nda yaya kalırsan dalga dalga gelirler. 2. dalgada koşanlar, her 3. dalgada bir dev katılır. Temizlenen n. dalga $150 × n, iki şarjör mermi ve 15 can verir. Adadan ayrılınca, yere düşünce ya da şafakta biter; en uzun sürü rekor olarak yazılır.
  - **Korkanat:** Kızıltepe'nin kraterinin kenarındaki yuvada yaşayan ejderha. Gündüz uyur; koşarsan, yakınında ateş edersen ya da araçla yaklaşırsan uyanır. Gece adanın çevresinde uçar, yaklaşanı görür. Üstünden geçerken ya da karşında asılı durup ateş püskürtür: koşan alevden kurtulur, kayanın arkası korur. Kafası, hele ağzı açıkken, daha çok hasar alır. Silahla ya da helikopterle çarparak düşürülür. İlk seferinde $10.000, sonrakilerde $3.000 verir ve 20 dakika oyun süresi sonra geri döner. Yuvadan uzaklaşınca peşini bırakır.
  - **Ejderhanın altınları:** yuvada E ile alınır ($1.500), ama ejderha uyanır.
  - **Hazineler:** üç adada birer sandık var, her biri bir kez açılır. Yerleri öğrenince haritada altın çarpıyla görünür. Üçünü de açınca "Define avcısı" başarımı gelir.
    - **Harabe sandığı** ($2.500): tapınağın ardında, mühürlü. E ile mührü kırınca biri dev dört bekçi zombi kalkar; hepsi düşünce açılır. İçinden Fener Adası'nın gömü haritası çıkar.
    - **Fener gömüsü** ($4.000): haritadaki çarpının altını E ile kaz, beş bekçiyi yen. Harita olmadan bulunmaz.
    - **Korkanat'ın hazinesi** ($8.000): yuvadaki sandık. Anahtarı ejderhanın boynundadır: Korkanat'ı bir kez yenen açar.
    - Bekçiler sürerken adadan ayrılır ya da düşersen toprağa dönerler, sandık yine mühürlenir.
- **Helikopter:** üç helipist var: Liman'da denizin üstünde, Mercan'ın ve Karçam'ın kuzeyinde (haritada soluk mavi). Her pistte bir helikopter bekler.
  - **Lisans:** pistteki kulübede E ile $5.000. Lisanssız binersen helikopteri kaçırmış olursun: 2 yıldız.
  - **Uçuş:** Boşluk tırmanır, Shift alçalır, W/S ileri ve geri, A/D döner; tuşları bırakınca havada asılı kalır. En yüksek hızı 158 km/sa, tavanı 170 m. Düz çatılara da inebilirsin. Suya değerse batar, pilotsuz kalırsa düşer. Hasarlıysa pistte E ile onarılır.
  - **Paraşüt:** uçarken F ile atla, Boşluk ile paraşütü aç. Açmazsan yere yaklaşınca kendiliğinden açılır. 45 m ya da daha yüksekten atlayıp bir pistin ortasına inersen ödül alırsın: 2,5 m içinde $600, 7 m içinde $300, 16 m içinde $120.
  - **Hava turu:** Liman pistinde, helikopterdeyken E. 13 halkadan sırayla geç: altın 80 sn ($2.000), gümüş 100 sn ($1.100), bronz 130 sn ($600).
  - **Hava ambulansı:** uçarken telsizden çağrı gelir. Turuncu dumanın yanına in, yaralı bindirilince söylenen piste götür. Ücret uzaklığa göredir; hızlı gidersen artar, yolda aldığın hasarla azalır.
  - **Polis:** uçarken polis helikopteri 4 değil 3 yıldızda gelir ve senin yüksekliğine çıkar.
- **Poyraz kıtası:** denizin karşı kıyısı. Tekneyle, feribotla ya da helikopterle gidilir.
  - **Mercan:** plajı, kordonu, iskelesi, meydanı ve dönme dolabı ($20) olan sahil şehri.
  - **Poyraz Yolu:** Mercan'ı dağlara bağlayan otoyol.
  - **Karçam:** karlı dağ kasabası. **Kaplıca** ($60): havuzda dinlenmek canını doldurur ve 8 oyun saati "Dinç" yapar (daha hızlı koşarsın). **Silah ustası:** silahını $400-$4.500 karşılığında +5'e kadar güçlendirir, her kademe %10 hasar ekler; yüksek kademede iş tutmayabilir.
  - **Feribot:** Liman ile Mercan arasında; yaya $80, araçla $150, yol 40 oyun dakikası sürer.
- **Keşif:** 16 yer haritada "?" ile görünür; ilk varışta $250 verir. 8 kadim eserin her biri $750, hepsi tamamlanınca $10.000.
- **Başarımlar ve unvanlar:** duraklatma menüsündeki "Başarımlar" sayfasında 30 başarım var, her biri $500. Sayı arttıkça unvanın Acemi'den Asfalt Kralı'na yükselir.
- **Şehir ve mahalleler:** şehir 16×16 bloktur (yaklaşık 1,1 × 1,1 km), doğusu denizdir. Beş mahalle var:
  - **Merkez** (ortada): kat kat kurulan ofisler ve gökdelenler, şehrin en yüksek binası Kule (cam taçlı, tepesinde kırmızı ışıklı anten) ve iki kademeli süs havuzlu Meydan. Ofislerin üç cephe stili var: cam giydirme, şerit pencere, taş ızgara. Her ofisin camlı bir lobisi (sokağa bakan döner kapı, saçak, tabela, saksılar), 3.6 m'lik katları ve korkuluklu, makine daireli, klimalı bir tepesi var. 55 m'yi aşan ofislerin üst kısmı geri çekilir. Pencereler gece içeriden yanar.
  - **Eski Çarşı** (kuzeybatı): kiremit çatılı, 2-4 katlı bitişik nizam binalar, tenteli tezgâhlar ve Saat Kulesi. Binaların sekiz çeşidi var: camlı dükkânlı ve panjurlu iki katlı, cumbalı üç katlı, kepenkli dükkânlı ve demir korkuluklu balkonlu üç katlı, taş zemin katlı ve kat silmeli dört katlı, ahşap çatkılı çıkma katlı geleneksel ev, taş kemerli revaklı han, rustik taş zemin katlı ve kemer pencereli üç katlı, çizgili tenteli ve Fransız balkonlu kafe. Hepsinde tabela, saçak silmesi ve bacalar var. Tezgâhlarda kasalar dolusu meyve-sebze ve çizgili tenteler var (kafelerin önüne tezgâh kurulmaz). Saat Kulesi'nin basamaklı taş kaidesi, dört yüzünde saati, korkuluklu şerefesi, kemerli köşkü ve kurşun külahı var. En kalabalık mahalle.
  - **Liman** (doğu, deniz kıyısı): oluklu sac cepheli, kemer çatılı ve ışıklıklı ambarlar (uzun yüzlerinde üçer kepenk), nervürlü ve kapı kilitli konteynerlerle dolu sahalar, kafes bomlu rıhtım vinçleri (makine dairesi, operatör kabini, kanca), rıhtıma yanaşmış konteyner gemisi (lacivert gövde, ambar kapakları ve sarı bağlama köprüleri, beş katlı yaşam mahalli, köprü üstü, turuncu baca, filikalar) ve kaya tahkimatlı, siper duvarlı dalgakıranın ucunda galerili Deniz Feneri. Rıhtım boyunca sarı şeritli kenar taşları, lastik usturmaçalar, babalar ve zincirli dikmeler uzanır. Martı ve gemi düdüğü sesleri duyulur.
  - **Sanayi** (güneydoğu): prefabrik beton panelli, dikenli telli duvarlarla çevrili fabrika sahaları. Her sahada testere dişi çatılı ya da idari binalı bir fabrika hali (yükleme kapıları, gece yanan şerit pencereler), kırmızı-beyaz bantlı dumanı tüten baca, merdivenli depolama tankları, bariyerli ve bekçi kulübeli giriş, avluda palet ve variller vardır. Tenhadır.
  - **Yeşiltepe** (güney ve batı): çitli bahçelerde müstakil evler, parklar ve Gölet. Evlerin sekiz çeşidi var: panjurlu ve kapı sundurmalı iki katlı, verandalı tek katlı, garajlı ve kalkanı sokağa bakan iki katlı, düz çatılı, balkonlu ve geniş camlı modern ev, cumba pencereli ve sütunlu sundurmalı kırma çatılı bungalov, öne çıkık kanatlı ve balkonlu L planlı ev, kalkanı camlı ve ahşap balkonlu şale, köşe taşlı ve çatı pencereli taş ev. Evlerin önü sokağa bakar. Her bahçenin sınırı budanmış çalı, sivri uçlu ahşap çit ya da üstü çalılı alçak taş duvardır; sokak tarafında fenerli taş direkli, posta kutulu bir giriş vardır. Gölet'in taş kenarı, ahşap iskelesi, sazlıkları ve nilüferleri, kıyısında da sekizgen bir kameriye var. Bütün şehirdeki banklar dökme demir ayaklı, ahşap çıtalıdır.
  Ev ve çarşı binalarının duvar ve çatı renkleri rastgele seçilir, pencereleri gece içeriden yanar. Binalar Blender modelidir (aşağıda "Blender modelleri"). Her blok köşesinde bir sokak lambası durur: Merkez, Liman ve Sanayi'de kavşağa uzanan kollu modern lamba, Eski Çarşı ve Yeşiltepe'de altın bilezikli, fenerli klasik lamba. Lambalar gece yanar.
  Şehirdeki bütün ağaçlar (parklar, bahçeler, meydanlar) beş farklı low-poly ağaçtan biridir; her biri rastgele yöne döner ve boyu değişir.
  Yeni bir mahalleye girince adı ekranın sağında belirir; mini haritanın altında da yazar. Yaya yoğunluğu mahalleye göre değişir.
- **Büyük harita (M):** şehrin tamamı mahalle renkleri, binalar, simge noktalar, görevler, dükkânlar, işletmeler, ihracat işareti, modifiye atölyesi, para nakil aracı (ya da çantaları), kanunsuz şüphelisi, kapkaççı (ya da çanta ve sahibi), atlanmamış rampalar, geçilmemiş hız kameraları, ödül avı bürosu (av sürerken kaçak ve korumalar) ve polislerle görünür. Fare tekerleği ya da + / - ile yakınlaş, sürükleyerek ya da WASD ile kaydır. Sol tık hedef noktası koyar (pembe ışık sütunu), sağ tık kaldırır. Hedef noktasına varınca kendiliğinden kalkar.
- **GPS rotası:** görev hedefine, görev yoksa hedef noktasına giden yol hem mini haritada hem büyük haritada çizilir.
- **Yeni dükkânlar:** Sanayi'de üçüncü silahçı, Liman'da ve Yeşiltepe'de birer boya & tamir atölyesi var.
- **Eski kayıtlar:** önceki sürümde kaydedilen konum artık bir binanın içine denk geliyorsa, yüklerken en yakın yola ya da kaldırıma taşınırsın.
- **Gece-gündüz:** oyun 17:00'de başlar; 24 saat 16 gerçek dakika sürer, yani bir oyun saati 40 saniye. Gün batımında gökyüzü turuncuya döner. Gece pencereler yanar, sokak lambaları ve araç farları yolu aydınlatır, polis sireni etrafa mavi-kırmızı ışık saçar. Saat sağ üstte görünür.
- **Hasar:** çarpışmalar aracı yıpratır. Can azalınca duman çıkar, sıfırlanınca araç patlar.
- **Araç modelleri (kodla çizilen):** gövdeler eğimli kaput ve bagajla, saydam camlar, direkler, tavan, tampon, ızgara, plaka, ayna, kapı çizgileri ve kollarıyla çizilir. İçeride torpido, koltuklar ve dönen direksiyon simidi var; tekerleklerde jant ve göbek var. Sürücü kapısı açılıp kapanır. Polis araçlarının kapıları beyaz ve "POLİS" yazılı, kamyonun kasa dikmeleri, yakıt deposu, egzoz borusu ve tavan lambaları var.
- **Hava durumu:** açık, bulutlu, yağmurlu, sağanak ve sisli. Hava birkaç oyun saatinde bir değişir ve yeni havaya yavaşça geçilir; sabah erken saatlerde sis daha olasıdır. Hava saatin solunda yazar.
  - **Yağmur:** damlalar yağar, yağmur sesi duyulur, gökyüzü griye döner, görüş kısalır. Sağanakta lambalar ve farlar gündüz de yanar, şimşek çakar ve ardından uzaklığa göre gecikmeli gök gürler.
  - **Islak yol:** yol koyulaşır ve parlar, su birikintilerinde damla halkaları oluşur. Islakta tutuş %25 düşer, fren mesafesi uzar (80 km/sa'den kuru 26 m, ıslak 34 m). Trafik ve devriye daha yavaş gider. Yağmur dinince yol birkaç oyun saatinde kurur; kuruyana kadar ekranda "ıslak yol" yazar.
  - **Sis:** görüş çok kısalır, gökyüzü kaybolur.
  - Hava kayda yazılır. Oyunu belli bir havayla başlatmak için: `godot --path . -- --weather=yagmur` (acik, bulutlu, yagmur, saganak, sis).
- **Araç türleri:** sekiz sivil tür var. Her birinin kendi gövdesi, ağırlığı, hızı, yol tutuşu, dayanıklılığı ve motor sesi var:

  | Tür | Karakter |
  |---|---|
  | Sedan | dengeli; oyun bununla başlar |
  | Kompakt | küçük, hafif, çevik; çabuk hasar alır |
  | Spor araba | en hızlı (8 saniyede yaklaşık 170 km/sa), 0-100 yaklaşık 2,5 sn, en iyi yol tutuş; çarpışmaya dayanıksız, motoru tiz |
  | Taksi | sarı sedan, tavanında ışıklı TAKSİ levhası |
  | Pikap | yüksek, ağır, açık kasalı; sağlam |
  | Minibüs | uzun ve yüksek, yavaş; çok sağlam |
  | Kamyon | 5 ton, 6 tekerlek, kasası rastgele renkli; çok yavaş ama çarptığını savurur, neredeyse hasar almaz, motoru boğuk |
  | Motosiklet | hafif ve çevik, virajda yatar; mahallelerde yol kenarında park hâlinde bulunur, sert çarpınca sürücüsü düşer |

  Motosiklette Shift + gaz ön tekeri kaldırır (fazla kaldırırsan geriye devrilirsin); 54 km/sa'ten hızlı giderken araçların dibinden geçmek makas sayılır. Art arda hareketler çarpanı ×8'e kadar büyütür, hareket bitince puan paraya döner, düşersen gider.

  Oyuncunun sürdüğü araçlarda 0-100: sedan ~4,3 sn, kompakt ~4,2, taksi ~4,9, pikap ~5,0, minibüs ~6,4 sn; kamyon 8 saniyede ~95 km/sa. Frenleri de daha güçlüdür: 80 km/sa'ten yaklaşık 17 m'de dururlar (trafik araçları ~26 m); ıslak yolda mesafe uzar. Trafikteki araçlar daha yumuşak bir motor ve fren ayarıyla ve daha düşük azami hızla gider; bir aracı çalınca (polis aracı dahil) tam motor gücüne, güçlü frene ve türünün azami hızına geçer. Yarış rakipleri de oyuncu ayarıyla sürer.

  Trafik mahalleye göre değişir: Liman ve Sanayi'de kamyon, minibüs ve pikap; Merkez'de taksi ve spor araba; Yeşiltepe'de kompakt ve sedan çoğunluktadır (Yeşiltepe ve Eski Çarşı'da kamyon yoktur). Büyük araçlar trafikte daha yavaş gider. Bindiğin aracın türü sağlık çubuğunun yanında yazar; büyük araçlarda kamera daha uzaktan bakar. İlk kez bindiğin her tür için ekranda haber çıkar, duraklatma menüsünde kaç türü sürdüğün görünür (x/7). Araç türü kayda yazılır.

## Kod yapısı
- `scripts/main.gd`: kurulum, araç üretimi, oyun akışı (yakalanma, patlama, yeniden doğma)
- `scripts/city.gd`: mahalleli ızgara şehir üretimi (süsler 4×4 blokluk parçalarda MultiMesh ile çizilir), deniz, simge noktalar, yol ağı ve GPS rotası sorguları
- `scripts/building_kit.gd`: Blender bina modellerini yükler (duvar ve çatıyı boyanır, camı gece yanar yapar, lamba ve neon yüzeylerine ortak ışık malzemesini verir, tabela ve kaseti tek düğüm olarak kurar); `shaders/kit_glass.gdshader` pencere camı
- `tools/blender/agaclar.py`: hazır low-poly ağaç paketini (Tree1..5.fbx) `assets/models/agaclar/agac_1..5.glb` dosyalarına çevirir (dibi zeminde, 8 m boyunda)
- `tools/blender/binalar.py`: bina modellerini üreten Blender betiği (çıktı: `assets/models/binalar/*.glb` ve ölçüleri `binalar.json`)
- `scripts/map_screen.gd`: büyük harita ekranı ve hedef noktası
- `scripts/vehicle.gd`: araç türleri tablosu (`TYPES`), raycast süspansiyonlu araç fiziği, oyuncuya özel direksiyon tepkisi ve sapma yardımı, hasar, siren ışıkları, kapı, sürücü ve yolcu koltuğu
- `scripts/model_set.gd`: hazır model paketi (araç gövdesini ölçekleme, tekerlekler, boya tonunu ve lambaların yerini dokudan bulma, karakter modelleri); `shaders/kenney_car.gdshader` boyayı değiştirir
- `assets/kenney/`: Kenney "Car Kit" ve "Mini Characters" modelleri (CC0, lisans dosyaları klasörlerinde)
- `tools/blender/araclar.py`: araç modellerini üreten Blender betiği (çıktı: `assets/models/araclar/*.glb`); `ModelSet.car_path` bu dosyaları Kenney araçlarına tercih eder
- `scripts/car_model.gd`: kodla çizilen araç gövdeleri (yan profilden çekilen gövde, cam kabin, direkler, ayrıntılar, iç döşeme, açılan kapı)
- `scripts/human_model.gd`: eklemli insan modeli, rastgele görünüm, yürüme ve oturma pozları; hazır karakter modelini ve animasyonlarını da o kurar
- `scripts/weather.gd`: hava durumu (bulut, yağmur, sis, ıslaklık, şimşek, yağmur damlaları); yol shader'ı `city_wet` ve `city_rain` global parametrelerini okur
- `scripts/traffic_ai.gd`, `traffic_manager.gd`: sivil trafik
- `scripts/police_ai.gd`, `wanted_system.gd`: polis yapay zekâsı ve aranma sistemi
- `scripts/humanoid.gd`, `on_foot.gd`, `pedestrian.gd`, `pedestrian_manager.gd`: insan (fizik ve hareket), oyuncu yayası ve araca binip inme animasyonu, kaldırım yayaları
- `scripts/missions.gd`, `economy.gd`, `world_marker.gd`: görevler, para ve atölye, ışık sütunu işaretleri (kamera içine girince soluklaşır)
- `scripts/sea.gd`, `sea_fishing.gd`, `sea_race.gd`, `sea_rescue.gd`, `sea_patrol.gd`, `marina.gd`, `boat_rig.gd`: deniz (tekneler, balık, tur, kurtarma, sahil polisi), Marina ve Martı Adası, tekne fiziği
- `scripts/heli_rig.gd`, `air.gd`, `air_tour.gd`, `air_rescue.gd`, `helipads.gd`, `parachute.gd`: helikopterin uçuşu ve görüntüsü, lisans ve pistler, hava turu, hava ambulansı, pistlerin yapısı, paraşüt (düşüş ve süzülme `on_foot.gd` içinde); modeli `tools/blender/sivil_helikopter.py` üretir
- `scripts/monsters.gd`, `zombie.gd`, `dragon.gd`, `treasure.gd`: ada canavarları (yerleri, sayıları, gece sürüsü, ödüller, harita işaretleri, kayıt), zombi, ejderha, hazine sandıkları; modellerini (ejderha, yuva, mezar taşları, sandık) `tools/blender/canavarlar.py` üretir
- `scripts/sky_solids.gd`: yüksekteki parçaların çarpışma kutuları (vinç kolları, gemi köşkü, çatılar)
- `scripts/isles.gd`, `lands.gd`: yeni adalar ve Poyraz kıtasının arazisi, şehirleri; `poyraz.gd` oradaki işlerin yöneticisi (`ferry.gd`, `wheel.gd`, `spa.gd`, `gunsmith.gd`, `explore.gd`)
- `scripts/story.gd`, `story_data.gd`, `story_talk.gd`, `story_npc.gd`, `pursuer_ai.gd`: hikâye modu (bölümleri ve aşamaları oynatan motor; kişiler, yerler ve bölüm metinleri; konuşma ve telefon kutuları; hikâye kişisi; peşine düşen araç). Yeni bölüm eklemek için yalnızca `story_data.gd` değişir
- `scripts/achievements.gd`: başarımlar ve unvanlar
- `scripts/perf_test.gd`: hız ölçümü (aşağıda "Hız ölçümü")
- `scripts/street_race.gd`: sokak yarışı (buluşma noktaları, rota, ızgara, geri sayım, sıralama, ödül); `racer_ai.gd` rakip sürücü
- `scripts/taxi_job.gd`, `garage.gd`: taksi yan işi (el sallayan yolcu `pedestrian.gd` içinde), garajlar
- `scripts/business.gd`, `export_job.gd`, `cassettes.gd`: işletmeler, Liman ihracatı, kayıp kasetler
- `scripts/fire_dept.gd`, `fire_flame.gd`: itfaiye (istasyondaki araç, su topu, yangın ihbarları, yayılma ve söndürme; tek alev öbeği). Aracın kendisi `vehicle.gd`'de `itfaiye` türüdür (trafikte yoktur, ağda kamyon gibi görünür), su topu modelin "cannon" düğümüdür
- `scripts/tuning.gd`, `cash_van.gd`, `vigilante.gd`: modifiye atölyesi (yükseltmelerin etkisi `vehicle.gd` içinde: `mods`, zırh, nitro), para nakil aracı, kanunsuz görevleri (nakil aracı ve şüpheli `racer_ai.gd` ile rota sürer)
- `scripts/stunt_jumps.gd`, `drift.gd`, `snatch.gd`: atlama rampaları (yerleşim, atlayış ölçümü, ağır çekim), drift puanı, kapkaç olayı (hırsızın kaçışı `pedestrian.gd` içinde: `thief_run`)
- `scripts/speed_cameras.gd`, `daily_challenges.gd`, `bounty.gd`, `gangster.gd`: hız kameraları (yerleşim, geçiş ölçümü, flaş), günlük görevler (istatistiklerden ilerleme, 06:00'da yenilenme), ödül avı (büro, kaçak, alarm, kelepçe) ve silahlı korumalar
- `scripts/roadblocks.gd`, `smuggling.gd`, `photo_hunt.gd`: polis barikatları ve kontrol noktaları (yerleşim, çivili şerit, bekleyen polis; patlak lastik `vehicle.gd` içinde: `flat_mask`), gece kaçakçılığı (alıcılar, rota üstündeki kontrol noktaları, kasalar, fark edilme), fotoğraf avı (kadraj ve görüş denetimi, polaroid, albüm; simge yerler `city.gd` içinde: `photo_spots`)
- `scripts/police_heli.gd`, `shaders/isildak.gdshader`: polis helikopteri (uçuş, görüş, ışıldak, düşürme); modeli `tools/blender/helikopter.py` üretir
- `scripts/street_life.gd`, `street_data.gd`, `street_kit.gd`, `street_animal.gd`, `cup_game.gd`: sokak hayatı (sabit tohumlu yerleşim, yaklaşınca kurulan sahneler, E tuşu), satıcı, hayvan ve söz listeleri, model yükleme ve konuşma yazıları, kedi ve köpekler, bardak oyunu; yerinde duran insanlar `pedestrian.gd` içindeki `post` ile yapılır
- `tools/blender/sokak.py`: sokak hayatının modellerini üreten Blender betiği (çıktı: `assets/models/sokak/*.glb`)
- `scripts/moto_rig.gd`, `moto_tricks.gd`, `moto_park.gd`: motosikletin görüntüsü ve sürücüsü (yatma, devrilme), tek teker ve makas puanı, park yerleri; modeli `tools/blender/motosiklet.py` üretir
- `scripts/life.gd`, `life_data.gd`: yaşam simülasyonu (ihtiyaç, keyif, beceri, meslek, ilişki, fatura, istek, kayıt) ve listeleri (eşya, iş, meslek, komşu, oda, boya)
- `scripts/home.gd`, `home_grid.gd`, `home_shell.gd`, `home_sim.gd`, `home_ui.gd`: ev (giriş çıkış, kamera, girdi, misafir ve eş, satın alma), yarım metrelik ızgara ve yol bulma, duvar, döşeme ve bahçe, iş sırası olan kişi, arayüz; eşya modellerini `tools/blender/esyalar.py` üretir
- `scripts/net.gd` (autoload `Net`), `net_state.gd`, `online.gd`, `remote_player.gd`, `remote_walker.gd`, `server_address.gd`: online oyun (sunucu ve istemci, durum paketi, sohbet ve liste, öteki oyuncuların yumuşatılmış araç / yaya hâli, sunucu adresi); `deploy/` sunucu kurulumu
- `scripts/menu.gd`, `save_system.gd`, `settings.gd`: ana menü ve duraklatma menüsü, kayıt yuvaları ve otomatik kayıt, ayarlar (oyun durumunu `main.gd` içindeki `capture_state` / `apply_state` toplar ve uygular)
- `scripts/synth.gd`, `music_gen.gd`: ses sentezi (davul, saz, elektrikli piyano, synth, ney...) ve istasyon besteleri
- `scripts/radio.gd`, `sfx.gd`, `ambience.gd`, `car_audio.gd`: radyo ve kovalamaca müziği, konumlu efektler ve ses kanalları, şehir ortamı, motor ve siren
- `scripts/gun_model.gd`: eldeki silahların modelleri (Blender glb dosyalarını yükler, yoksa kodla çizer) ve namlu ağzı
- `tools/blender/silahlar.py`: silah modellerini üreten Blender betiği (çıktı: `assets/models/silahlar/*.glb`)
- `scripts/trailer.gd`: fragmanın 13 sahnesi (`--fragman=N`; `--kare` video yerine deneme kareleri, `--fragman=0` müzikleri `build/fragman` klasörüne yazar)
- `tools/blender/fragman.py`: çekilen sahneleri müziğe göre kurgulayıp tek MP4 yazar (çekim adımları `trailer.gd` başında)
- `scripts/arsenal.gd`, `combat.gd`, `police_officer.gd`: oyuncunun silahları ve silahçı, atış/isabet/efektler, araçtan inip ateş eden polis memuru
- `scripts/web_port.gd`, `sound_bank.gd`: web sürümü (arayüz ölçeği, ses bankasının üretimi ve okunması)
- `scripts/quality.gd`: görüntü kalitesi kademeleri (Yüksek, Orta, Düşük, En düşük) ve kare hızına göre otomatik düşürme
- `scripts/day_night.gd`: oyun saati, güneş/ay, gökyüzü, gece ışıkları (`city_night` global shader parametresi)
- `scripts/target_util.gd`: polisin hedefi araç da olabilir yaya da; ortak yardımcılar
- `scripts/hud.gd`, `chase_camera.gd`, `car_audio.gd`: arayüz, kamera, kodla üretilen ses

Test bayrakları: `godot --path . -- --chase-test` (2 yıldızla başlar), `--autodrive`, `--foot-test`, `--stay-foot`, `--autoshot`, `--time=22` (saati ayarlar), `--heli-test` (polis helikopteri; `--heli-shot` görüntülerini de alır), `--online-test` (yerel sunucu ve sanal oyuncularla online oyun), `--mission=0..3` (doğrudan görevle başlar: kurye, hırsızlık, soygun, yarış), `--mission-test` (dört görevi otomatik oynar, kayda dokunmaz), `--combat-test` (sivil/polis vurma, memur ateşi, silahçı, el koyma, araçtan ateş), `--combat-shot` (çatışma sırasında combat_shot.png kaydeder), `--audio-test` (müzik üretimi, efektler, radyo ve kovalamaca müziği), `--menu-test` (menüler, kaydet/yükle, kayıt engelleri, otomatik kayıt, ayarlar, eski kaydın taşınması; kendi test dosyalarını kullanır ve siler), `--menu-shot` (aynı test, menü ekran görüntüleriyle; pencereli çalıştırın), `--map-test` (mahalleler, Blender ofis, bina, fabrika, liman, sokak eşyası ve tabela modellerinin ve ağaç modellerinin yüklenmesi, lamba ışıklarının gece malzemesi, simge noktalar, 300 rastgele GPS rotası, güvenli nokta, hedef noktası, büyük harita, mahalle adı), `--map-shot` (aynı test, her mahalleden, iki sanayi bloğuna, vinçli rıhtıma, gemiye, fenere, saat kulesine, bahçeli evlere, gölete, meydana kule tepesine, gece Eski Çarşı sokağına ve rıhtım kenarına yakından ve haritadan ekran görüntüsü ve FPS ölçümüyle; pencereli çalıştırın), `--vehicle-test` (her türün 0-100'ü, 8 saniyedeki hızı, fren mesafesi, 80'den 0'a fren mesafesi ve sert frende takla atmaması, zikzakta devrilmemesi; çalınan trafik aracının tam motor gücüne ve güçlü frene geçmesi; mahalleye göre trafik dağılımı; türün kaydedilip yüklenmesi), `--vehicle-shot` (aynı test, araç dizisi, kamyon ve gece taksi ekran görüntüleriyle; pencereli çalıştırın), `--steer-test` (direksiyon hassasiyeti: sedan, spor ve kamyonda eski ve yeni tepkinin karşılaştırması, düzelme, şerit değiştirme, tam kırmada devrilme ve savrulma, ayar kaydırıcısı, en yüksek hassasiyette kararlılık), `--biz-test` (işletme ve ihracat tabelalarının yeri, yazısı ve çarpışması; işletme satın alma, gelir ve kasa sınırı, kasa toplama, ayrıcalıklar; ihracat teslimi, yanlış tür, polis ve aranma engeli, prim, gün dönümü; kasetlerin yerleşimi ve toplanması, ara ödüller; hepsinin kaydı), `--biz-shot` (ayrıca işletme ve ihracat panelleri, kaset ve tabela görüntüleri), `--side-test` (modifiye atölyesi: panel, seviyeler, para ve aranma engeli, motor/fren/zırh etkisi, nitro itişi ve tüpü, kayıt ve garaj; para nakil aracı: gündüz seferi, rota, alarm, durma, çantalar, varış, kayıtta sıfırlanma; kanunsuz: polis aracı şartı, şüpheli, rota uzatma, çarpışmanın aranma getirmemesi, yakalama ve sıradaki seviye, süre, araçtan inme), `--side-shot` (aynı test, atölye paneli, nakil aracı, para çantaları ve kovalamaca görüntüleriyle; pencereli çalıştırın), `--stunt-test` (atlama rampaları: yerleşim, şeritlerin ve yarış rotalarının açık kalması, atlayış, ödül, tekrar, yavaş giriş, büyük ödül, ağır çekim, kayıt; drift: puan, çarpan, paraya çevirme, çarpınca kaybetme, düz ve yavaş gidişin sayılmaması, el freniyle gerçek drift; kapkaç: başlama, kaçış, yaya yakalama, çanta, iade, ateşle durdurma, saklama ve yıldız, kaçma, gece ve aranırken engel, kayıtta sıfırlanma), `--stunt-shot` (aynı test, havadaki araç, drift yazısı ve kapkaççı görüntüleriyle; pencereli çalıştırın), `--hunt-test` (hız kameraları: yerleşim, mahalle dağılımı, işaret ve rampalardan uzaklık, hızlı, yavaş ve ters yönde geçiş, ödül, rekor, büyük ödül, kayıt; günlük görevler: seçim, ilerleme, ödül, üçlü ek ödül, 06:00'da yenilenme, dünkülerin gelmemesi, kayıt, polisi atlatma sayacı; ödül avı: büro, aranırken engel, ilan, uzak kaçak, korumaların beklemesi, alarm ve ateş, aranma olmaması, canlı ve ölü yakalama, araçla kelepçe, zorluk, kaçma, kayıt), `--hunt-shot` (aynı test, radar flaşı, korumalar ve günlük görevli menü görüntüleriyle; pencereli çalıştırın), `--road-test` (patlak lastik: hız ve tutuş kaybı, tamir, kayıt, garaj, atölyede patlamaz lastik; barikat: 3 yıldızda önde kurulması, bekleyen polis, çivili şerit, patlamaz lastikle geçiş, aşma sayacı, kovalamacaya katılma, memurların inmesi, kaldırılma, 2 yıldızda kurulmaması; kaçakçılık: yerleşim, gündüz kapalı, yükleme, rota üstündeki kontrol noktaları, mal hasarı, fark edilme, alıcının aranırken reddi, ödeme, temiz iş primi, kırılma, süre, terk, polis aracı; fotoğraf: her yerin çekilebilmesi, ipucu ve K tuşu, ödül, albüm bonusu, tekrar, boş kare, kayıt, araçta çekilmemesi), `--road-shot` (aynı test, barikat, patlak lastik, kontrol noktası, kasalı araç, fotoğraf ve harita görüntüleriyle; pencereli çalıştırın), `--street-test` (sokak hayatı: yerleşim, saatler, yağmur, satıcılar, müzisyen ve bahşiş, sohbet, bank, park topu, hayvanlar ve ödülleri, selam ve ipucu, bardak oyunu, silah sesi, devrilen tezgâh, kayıt), `--street-shot` (aynı test, her sahnenin görüntüsü ve meydanda FPS ölçümüyle; pencereli çalıştırın), `--moto-test` (motosiklet: sürüş, yatma, tek teker, makas, düşme, park yerleri, kayıt), `--moto-shot` (aynı test, görüntüleriyle; pencereli çalıştırın), `--life-test` (ev hayatı: giriş çıkış, gerçek fare tıklamaları, işler, eşya koyma ve satma, tadilat, meslek, komşular, evlilik, fatura, istekler, kendi hâline bırakma, kayıt), `--life-shot` (aynı test, evin ve panellerin görüntüleriyle; pencereli çalıştırın), `--job-test` (taksi: yolcu çıkması, kenar yollarda yolcunun şehrin içinde doğması, binme, teslim ve ücret, seri, aranınca inme, görev engeli, yer adı ekleri; garaj: araç koyma, dolu ve aranırken kapalı garaj, çıkarma, kayıt/yükleme), `--job-shot` (aynı test, el sallayan yolcu, garaj paneli ve harita görüntüleriyle; pencereli çalıştırın), `--race-test` (sokak yarışı: buluşma noktası engelleri, ücret, rota, ızgara, geri sayım, oyuncu aracını otopilotun sürdüğü tam bir yarış, sıralama, ödül, istatistik, devrilen rakibin doğrulması, araçtan inince kaybetme), `--race-shot` (aynı test, ızgara, yarış ortası, harita ve sonuç görüntüleriyle; pencereli çalıştırın), `--door-test` (insan modeli ve pozları, yayaların çeşitliliği, her araç türünde kapı/koltuk/sürücü, inme ve binme animasyonu, hızlıyken animasyonsuz iniş, sürücülü aracı çalma, polis memurları, yarıda kesilen binme, kamyondan iniş), `--door-shot` (aynı test, araç dizisi, polis ve taksi, yayalar ve inip binme yakın çekimleriyle; pencereli çalıştırın), `--weather-test` (hava durumları, yavaş geçiş, ıslanma ve kuruma, tutuş ve fren mesafesi, şimşek, sis, yağmur sesi, sıradaki havanın seçimi, kayıt/yükleme), `--weather-shot` (aynı test, yağmur, sağanak gecesi, sabah sisi ve şimşek görüntüleriyle; pencereli çalıştırın), `--model-test` (hazır modeller: araçların Blender modelinden yüklenmesi, her türün gövdesi, tekerlekleri, yere oturması, boya tonu, boyahane, polis lambaları, yanma; yaya modellerinin çeşitliliği, oyuncu ve polis modeli, animasyonlar, nişan ve silah, inme ve binme), `--model-shot` (aynı test, araç dizisi, önden, arkadan, polis ve taksi, gece, nişan alan oyuncu ve yaya görüntüleriyle; pencereli çalıştırın), `--weapon-test` (eldeki silah: Blender modellerinin yüklenmesi, silahsızken boş el, her silahın sağ elde durması ve boyutu, yürürken/koşarken elde kalması, nişanda öne doğrultulması, araca binip inince geri gelmesi), `--weapon-shot` (aynı test, yandan, arkadan, yürürken ve nişan alırken yakın çekimlerle; pencereli çalıştırın), `--classic-models` (testi kodla çizilen modellerle çalıştırır). Menü testleri dışındaki test bayraklarıyla oyun menüsüz başlar, hiçbir şey kaydedilmez, hava kendiliğinden değişmez araca binip inmek anında olur (`--door-test` bunu açar) ve kullanıcının ayarından bağımsız olarak hazır modeller kullanılır (`--door-test` kapı ve sürücü denetlediği için kodla çizilen modellerle çalışır). `--time=` ve `--weather=` test bayrağı sayılmaz.

`--sea-test`, `--land-test`, `--fly-test`, `--story-test`, `--fire-test`, `--monster-test` denizi, Poyraz'ı, helikopteri, hikâyeyi, itfaiyeyi ve ada canavarlarını sınar (`-shot` ile biten eşleri görüntü alır).

### Hız ölçümü
- `godot --path . -- --perf-test`: sekiz sahnede (ikisi helikopterden) kare süresi, çizim çağrısı ve üçgen sayısı.
- `godot --path . -- --perf-test --perf-gorsel`: görüntü özelliklerini tek tek kapatarak ekran kartı süresi, en ağır modeller ve dört kalite kademesi.
- `godot --headless --fixed-fps 60 --path . -- --perf-test`: yalnızca işlemci süresi; iki sürümü kıyaslamak için en kararlı ölçü budur.
- `godot -d --headless --fixed-fps 60 --path . -- --perf-test --perf-ayrinti`: en çok süre alan işlevler.

Geliştirme sürümünde `print` çağrısı bir kareyi 15 ms uzatabilir; ölçüm döngüsünün içinde yazdırma.

## Blender modelleri

Silah, araç ve bina modelleri Blender 5 ile Python betiklerinden üretilir; elle düzenlenmiş .blend dosyası yoktur. Modeli değiştirmek için betikteki ölçüleri düzenleyip proje klasöründen çalıştırın:

```
blender -b --factory-startup --python tools/blender/silahlar.py
blender -b --factory-startup --python tools/blender/araclar.py
blender -b --factory-startup --python tools/blender/binalar.py
blender -b --factory-startup --python tools/blender/sokak.py
blender -b --factory-startup --python tools/blender/motosiklet.py
blender -b --factory-startup --python tools/blender/esyalar.py
blender -b --factory-startup --python tools/blender/helikopter.py
blender -b --factory-startup --python tools/blender/sivil_helikopter.py
blender -b --factory-startup --python tools/blender/canavarlar.py
blender -b --factory-startup --python tools/blender/agaclar.py -- --kaynak AGAC_PAKETI_KLASORU
```

`-- --onizleme KLASOR` eklenirse her modelin görüntüleri o klasöre yazılır (silahlar yandan, üstten ve 3/4 açıdan; araçlar ve binalar önden ve arkadan). Araç ve bina betiklerine `-- --sadece sedan,taxi` gibi bir liste verilirse yalnız o dosyalar üretilir. Godot yeni dosyaları açılışta kendisi içe aktarır.

- **Silahlar:** ölçüler Godot eksenlerinde (metre, namlu -Z, kök kabza) yazılır; namlu ağzı "Muzzle" boşluğudur.
- **Araçlar:** dosya adları ve düğüm yapısı Kenney paketininkiyle aynıdır ("body" gövdesi ve "wheel-front-left" gibi dört tekerlek, model +Z'ye bakar), böylece oyun aynı kurallarla yükler. Ölçüler türün fizik ölçüleridir (boy, en, teker yarıçapı ve dingil konumları). Renkler tek bir palet dokusundan gelir: oyun mavi "Boya" hücresini aracın rengine çevirir, farları öne bakan sarı, stopları arkaya bakan kırmızı, polis lambasını tepedeki kırmızı-mavi yüzlerden, itfaiye lambasını tepedeki parlak kırmızı yüzlerden bulur (itfaiyenin gövde kırmızısı stop sanılmasın diye biraz turuncuya çalar). Modelde "body" ve tekerlekler dışında bir nesne varsa (itfaiyenin "cannon"ı) gövdeyle birlikte yüklenir ve oyun onu adıyla bulur. Bu yüzden boya dışındaki renkler (cam, krom, lastik) soluk tutulur, taksi sarısı da far sarısından koyudur.
- **Binalar:** model +Z'ye (sokağa) bakar, kökü taban izinin ortasında, zemindedir; anma ölçüleri (cephe eni, duvar yüksekliği, derinlik) `binalar.json`'a yazılır ve şehir modeli arsaya bu ölçülere göre oturtur (çarşıda cephe eni ve derinlik, evlerde arsaya göre küçük ölçekleme). "govde" düğümünün "duvar" yüzeyleri binanın duvar rengini, "cati" düğümünün "cati" yüzeyleri çatı rengini alır; "cam" yüzeyleri gece yanan pencerelerdir, geri kalanı palet dokusundan sabit renktir. Çarpışma kutuları ve harita izleri eskisi gibi şehir kodunda kalır. Dosyalar yoksa şehir eski kutu binalarla kurulur.
- **Fabrikalar:** `fab_1` (testere dişi çatı) ve `fab_2` (beşik çatı, idari bina, yükleme rampası) 30 x 23 m, 10 m duvarlıdır ve sahadaki hal ölçüsüne esnetilir; ön yüzleri avluya bakar. `fab_baca` (40 m, boyu esnetilir), `fab_tank` (yarıçap 5, boy 10), `fab_kapi` (10 m boşluklu giriş: direkler, bariyer, kulübe; duvar çizgisi z=0, dışarısı +Z), `fab_palet` ve `fab_varil` aynı betikten çıkar.
- **Liman:** `liman_ambar` 40 x 20 m, 10 m duvarlıdır; uzun ekseni x'tir ve ambarın boyuna, eninine ve yüksekliğine esnetilir (kepenkler x = -12, 0, 12'de, ambar boyunun %30'u). `konteyner` 12.2 x 2.55 x 2.45 m'dir, bütün gövdesi duvar malzemesidir ve oyun konteynerin rengini verir. `liman_vinc` bacakların ortasından kurulur; bomu karada -29 m'den denizde +80.5 m'ye uzanır ve şehir yerleşimine göre ölçülmüştür. `liman_fener` 32 m'dir; fener ışığı oyunda ayrıca çizilir. `liman_gemi` 157 m boyunda, 22 m enindedir; kökü su hizasında, gövdenin ortasındadır, başı -Z'ye bakar. Güverte y = 5.7'dedir, ambar kapakları konteynerlerin altını y = 7.0'a kadar doldurur. Gövdenin su üstü duvar rengini, baca çatı rengini alır; konteynerler oyun tarafından dizilir.
- **Merkez ofisleri:** üst üste dizilen parçalardan kurulur: `ofX_lobi_W` (5 m, girişi +Z'de), `ofX_kat_W` (3.6 m) ve `ofX_tepe_W` (korkuluk, makine dairesi). X stildir (A cam giydirme, B şerit pencere, C taş ızgara), W taban genişliğidir (20 ya da 40 m). Şehir ofisin boyunu kat sayısına yuvarlar, tabanı ofisin ölçüsüne esnetir ve 55 m'yi aşanlarda üst kısmı %72 tabana çeker. Bütün ofis parçaları tek çizim grubunda toplanır. `kule_tepe` Kule'nin cam tacı ve antenidir, `meydan_havuz` Meydan'ın havzası ve çanaklarıdır (su yüzeyi ve fıskiye ayrıca çizilir). Eski `ofis_giris` parçası artık kullanılmıyor, dosyalar yoksa eski yol için durur.
- **Yeşiltepe:** evler `ev_1`..`ev_8` (önü +Z'de, şehir arsaya göre esnetir). Çitler `cit_cali`, `cit_ahsap`, `cit_tas` 4 m'lik parçalardır (x boyunca); şehir kenarları 4 m'ye en yakın eşit parçalara böler, ahşap çit oyunun boyasını alır. `bahce_giris` 5 m'lik kapı boşluğunun iki direğidir. `golet` yalnızca kenar, iskele ve bitkilerdir (su yüzeyi ayrıca çizilir), `kameriye`'nin külahı çatı rengini alır, `bank` bütün banklarda kullanılır.
- **Eski Çarşı:** bitişik binalar `cs_1`..`cs_8` (8 x 10.5 m anma ölçüsü, arsanın cephe enine ve derinliğine esnetilir; `cs_5` çıkması ve `cs_8` tentesi kaldırıma taşar). `carsi_tezgah` 5 m endedir, cephe düzlemi z=0'dadır ve tezgâh enine esnetilir; tentesi "cati" düğümündedir ve oyun rengini verir. `saat_kulesi` 34 m'dir (gövde taş rengi, külah çatı rengi). `depo_kepenk` artık kullanılmıyor (ambar modelinin kendi kepenkleri var), dosyalar yoksa eski yol için durur.
- **Sokak eşyası ve kıyı:** `lamba_modern` (7.5 m, kol +Z'ye, kavşağa uzanır) ve `lamba_klasik` (5.3 m) blok köşelerinde durur. Lambaların "isik" yüzeyleri (ışık ve neon) tek bir paylaşılan malzemeyi kullanır (`BuildingKit.light_material()`); şehir onu gece parlatır. `san_duvar` 4 m'lik Sanayi duvarı panelidir: şehir duvarı eşit parçalara böler, telli yüzü dışarı bakar, panel duvar rengini alır. `rihtim` 18 m'lik rıhtım kenarıdır (deniz +Z, kök su çizgisinde); şehir kıyı boyunca eşit parçalara böler. Doğu sınırının görünmez duvarının görüntüsü bu parçalardaki dikmelerdir. `dalgakiran` 90 m'dir (yürüyüş yolu y = 1.4'te). `kaset` kayıp kasetin modelidir; "isik" yüzeyli etiketini oyun turuncu parlatır. `para_cantasi` nakil aracından saçılan çantadır (kök dipte); kapkaççının elindeki ve yere düşen çanta da bu modelin küçültülmüşüdür. `rampa` atlama rampasıdır (2.8 m en, 7 m boy, 1.8 m yükseklik; kök alçak ucun ortasında, araç -Z yönüne tırmanır); oyun çarpışma için aynı ölçülerde bir kama kullanır. `hiz_kamerasi` 4.1 m'lik radar direğidir (beton kaide, direk, güneşlikli kamera kutusu; mercekler ve "isik" yüzeyli flaş paneli +Z'ye, gelen trafiğe bakar); oyun flaşı (0.13, 3.8, 0.46) noktasındaki ışıkla yakar.
- **Sokak hayatı:** dört tezgâh (`simit_arabasi`, `kestane_arabasi`, `balik_tezgahi`, `cicek_tezgahi`; önü +Z'de), `bardak_masasi`, `bardak`, `gitar`, `saz` (kök gövdenin ortasında, sap +X'e), `gitar_kilifi`, `futbol_topu`, `kedi` ve `kopek` (önü +Z'de; `govde`, `kafa`, `kuyruk`, `bacak_0..3` düğümlerini oyun hareket ettirir).
- **Motosiklet:** `motosiklet` üç parçadır: `body`, direksiyon boynundan dönen `fork` ve iki teker (`wheel-front`, `wheel-back`).
- **Ev eşyaları:** `assets/models/ev` içindeki 25 model tek ağdır, önü +Z'ye bakar, orijini tabanının ortasındadır ve `life_data.gd` içindeki kare ölçülerine sığar.
- **Tabelalar:** `tabela_kahve`, `tabela_yikama`, `tabela_hurda`, `tabela_soguk`, `tabela_kulup`, `tabela_ihracat` ve `tabela_atolye` aynı iskeletle kurulur. Direk kaldırım kenarındadır, +Z yola bakar. Tabla direğin arkasında asılıdır ve iki yüzü yolun iki yönüne bakar; merkezi (0, 3.25, -1.6)'dadır, yazı alanı 2.3 x 1.1 m'dir. İşletmenin adını oyun tablanın iki yüzüne yazar. Tablanın altından yaya geçer, yalnız direk çarpışır. Bu modeller sahneye tek tek konur (`BuildingKit.spawn`).
- **Ağaçlar:** kendi modelimiz değil, hazır "LowPolyTrees" paketinden çevrilir (paket projede yok; `--kaynak` ile paketin açıldığı klasör verilir). Betik yalnız FBX ağlarını ve dokularını okur, paketteki .blend dosyasını açmaz. Dosyalar yoksa şehir eski küre ağaçları çizer.

## Teşekkür
Karakter modelleri ve yedek araç modelleri: Kenney (www.kenney.nl), "Mini Characters" ve "Car Kit", Creative Commons Zero (CC0).

Ağaç modelleri: "LowPolyTrees" paketi (yapımcısı: GGF meshes). Pakette lisans dosyası olmadığı için bu modeller depoda ve yayımlanan oyunda yok; oyun onların yerine kodla çizilen ağaçları kullanır. Paketi kendisi edinen biri `tools/blender/agaclar.py` ile `assets/models/agaclar/` klasörüne çevirebilir.
