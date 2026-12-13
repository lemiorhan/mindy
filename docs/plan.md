# Mindy ilk sürüm planı

Bu plan `GLOSSARY.md`, `docs/kararlar.md` ve `docs/adr/` altındaki kararları
uygular, onları değiştirmez. Plan bir karar dosyasıyla çelişirse karar dosyası
kazanır ve plan düzeltilir. Terimler `GLOSSARY.md`'deki anlamlarıyla
kullanılıyor.

## Kapanan noktalar

Planın açık noktaları 2026-11-29'da kapandı. Ürünle ilgili olanların
cevapları `docs/kararlar.md`'de: kardeş sırası, kütüphane, merkez node'da
Enter, arayüz dili, sürükleme, sabitliği kaldırma, sayfa adı ve sayfaların
dizilişi. Geliştirmeyle ilgili olanlar:

- XcodeGen kurulumu onaylandı. T1'de `brew install xcodegen` ile kurulur.
- ZIPFoundation onaylandı, 0.9.20 sürümüne pin'lenir.
- Fixture'lar gerçek haritalardan, içerikleri silinerek üretilir. Kuralları
  "Doğrulama yaklaşımı" bölümünde.

Bu kararlar varsayım denetiminden (assumption audit) sonra plana girdi. O
yüzden denetim, bu kararlardan gelen satırları kapsamıyor.

## Mimari

- **İki parça.** `MindyCore` bir Swift package: model, kurallar, dosya formatı,
  XMind okuyucuları ve yerleşim. AppKit'e bağımlı değil, metin ölçmek için
  CoreText kullanır. `Mindy` ise app target'ı: AppKit ve Core Animation ile
  tuval, AppKit ile paneller (`docs/kararlar.md`, "Teknoloji"), doküman yönetimi için
  `NSDocument`. Neden: kuralların ve içe aktarmanın tamamı `swift test` ile, UI
  açmadan test edilebilsin.
- **App projesi XcodeGen ile üretilir.** `.xcodeproj` repo'ya girmez. Neden:
  sadece SwiftPM ile kurulan bir app'te doküman türlerini tanımlayan
  Info.plist ve UI test target'ı olamıyor. 2026-11-29'da denendi:
  - SwiftPM Info.plist'i reddediyor:
    `resource 'Info.plist' in target 'App' is forbidden`
  - SwiftPM test bundle'ında `XCUIApplication` çalışmıyor:
    `Device is not configured for UI testing`
- **Info.plist elle yazılır.** XcodeGen'in `info:` alanı kullanılmaz, böylece
  plist'in tek bir kaynağı var.
- **Zip.** .xmind okumak ve .mindy yazmak için ZIPFoundation kullanılır,
  0.9.20 sürümüne tam (`exact`) pin'li. Seçildiği gün son sürüm 0.9.21 sekiz
  günlüktü. Neden dış bir paket: macOS SDK'sında zip okuyan bir API yok. Tek
  yazma yolu, `NSFileCoordinator`'ın bir klasörü zip'leyen `.forUploading`
  seçeneği. Bu, 2026-11-29'da SDK header'ları ve swiftinterface dosyaları
  taranarak doğrulandı.
- **Testler.** Birim ve kontrat testleri Swift Testing ile, uçtan uca testler
  XCUITest (`XCUIApplication`) ile yazılır.
- **Undo.** Harita bir değer tipidir. Her komut eski haritadan yeni bir harita
  üretir, undo da önceki değere dönmektir. Neden: doğru çalışan en basit undo
  bu. Kopyalamanın maliyeti T8'de en büyük arşiv haritasıyla ölçülür, yetmezse
  bu karar değişir.
- **Dosya uzantısı `.mindy`.** Uygulama .mindy'yi açıp kaydeder. .xmind'ı ise
  sadece açar, açınca adsız yeni bir doküman olur.

## Kod isimleri

Kod İngilizce yazılır. Her terimin kodda tek bir karşılığı var. Tablo T2'de
`CLAUDE.md`'ye, "Kod isimleri" bölümüne taşındı.

## Doğrulama yaklaşımı

- **Arşiv kontrat testi.** Her XMind dosyası için node, ilişki ve serbest node
  sayıları, Python ile yazılmış bağımsız bir sayıcının sonucuyla
  karşılaştırılır. Sayıcıyı T4 repo'ya `tools/xmind_count.py` olarak ekler.
  Conflicted copy'ler hariç tutulur. Arşiv repo'nun dışında olduğu için
  arşivin tamamı sadece `MINDY_XMIND_ARCHIVE` env var'ı verilince okunur.
  Aynı karşılaştırma repo'daki fixture'larda her koşuda çalışır. Bunun için
  sayıcının fixture'lar için ürettiği sayılar repo'da bir dosya olarak durur.
  Arşiv testinin bir de taban (floor) assertion'ı var: sayıcının listelediği
  her dosya okunmuş olmalı, ve liste boş olmamalı.
- **Invariant'lar.** Seed'li, rastgele komut dizileriyle (property-based)
  pinlenir. Bunun için dış bir paket kullanılmaz, üreteç elle yazılır.
- **Beklenen değerler elle yazılır.** Bir encoder'ı kendi decoder'ıyla
  doğrulayan test tek başına eval sayılmaz.
- **Fixture'lar gerçek haritalardan, içerikleri silinerek üretilir.** Bunu
  `tools/xmind_anonymize.py` yapar (T4). Kuralları:
  - İzin listesiyle (allowlist) çalışır. Yapıyı ve stili taşıdığı bilinen
    alanlar olduğu gibi kalır. Geri kalan her metin sahte bir metne çevrilir.
    Böylece script'in tanımadığı bir alan da silinmiş olur.
  - Sahte metin, orijinaliyle aynı uzunlukta. Boşluklar, satır kırılımları
    ve harflerin büyük ya da küçük olması yerinde kalır. Deterministik ve her
    node'da farklı, çünkü testler node'ları bu metinle buluyor.
  - Zip'te tanımadığı dosyaları atar. `Thumbnails/thumbnail.png`'yi, iki
    formatta da, aynı boyutta düz renkli bir resimle değiştirir. Başka bir
    thumbnail, örneğin `thumbnail.jpg`, atılır. Node'ların
    gösterdiği resimler de aynı boyutta düz renkli resimlerle değişir ve nötr
    bir ad alır. Başka resimler atılır. Fixture dosyalarının adı da
    nötr (`fixture-01.xmind` gibi), çünkü orijinal dosya adı da içerik.
  - Sızıntı kontrolü izin listesine güvenmez. Orijinaldeki metinleri toplar:
    JSON'daki her string, XML'deki her metin ve attribute değeri, ve zip'teki
    dosya adları. Sonra bunları çıktının çözülmüş (decode edilmiş)
    metinlerinde arar. Ham byte'larda aramaz, çünkü Türkçe bir karakter
    JSON'da `\u` kaçışıyla, XML'de entity olarak yazılabiliyor. Bir eşleşme
    bulursa script hata verir. Çok kısa metinler aranmaz, sınırı
    `MIN_LEAK_LENGTH` belirler. Kontrolün taban (floor) assertion'ı da var:
    orijinalde aranacak en az bir metin bulunmuş olmalı.
  - XMind'ın kendi sözlüğündeki değerler aranmaz, çünkü fixture'da kalmaları
    gerekiyor. Bunlar renk kodları, `org.xmind.*` adları, sayılar, id'ler,
    font adları ve XMind'ın stil kelimeleri (`bold`, `manual` gibi).
    Listesi script'te `is_vocabulary`. İzin listesinde kalan bir değer bu
    sözlükte değilse sızıntı sayılır. JSON'daki anahtarlar (key) ne
    sahteleniyor ne aranıyor.
  - Script'in kendi testleri elle yazılmış, sentetik bir orijinal dosyayla
    koşar, çünkü gerçek orijinaller repo'ya girmiyor.
  - Seçilen haritalar ve anonimleştirilmiş halleri, repo'ya ilk girmeden önce
    sana gösterilir. İzin listesi genişlediğinde (T11) fixture'lar yeniden
    üretilir ve yine gösterilir.
- **Yerleşim için sayısal bir oracle yok.** XMind konumların çoğunu dosyaya
  yazmıyor. Referans olarak, XMind'ın zip'e koyduğu ve kendisinin çizdiği
  küçük resim (thumbnail) kullanılıyor: yeni formatta
  `Thumbnails/thumbnail.png`, eski formatta `Thumbnails/thumbnail.jpg`.
  Baktığım iki dosyada da resim ilk sayfanın tam çizimiydi. Karşılaştırma elle
  yapılır.
- **Review.** Plan bitince bir kez koşar (`review-gate`).

## Doğrulanmamış ayrıntılar

Aşağıdakiler ya sadece hatırlanıyor, ya da tarama sırasında sayılıp içleri
okunmadı. Her birinin yanında onu doğrulayacak task yazılı. O task'ın ilk
adımı bunu doğrulamak. XMind alanları için bu, birkaç gerçek dosyadan döküp
formatı yazmak demek.

- `position` hangi noktaya göre ölçülüyor: üst node'a mı, merkeze mi (T11).
  T5, serbest node'ların `position`'ını merkez node'un ortasına göre ve
  serbest node'un ortasını gösteren bir nokta olarak okuyor. y'nin aşağı doğru
  büyüdüğünü varsayıyor. T6 bunu serbest node'lar için doğruladı. e'nin
  thumbnail'ında kutuların kenarları piksellerden ölçüldü. Merkez node'un
  ortasından serbest node'un ortasına olan fark, dosyadaki `position`'la iki
  eksende de aynı ölçeği verdi (1.067). Sol üst köşeden sol üst köşeye okuma
  iki eksende farklı ölçek veriyor (1.16 ve 0.84). d'de iki kutu neredeyse
  aynı boyda, o yüzden d bu iki okumayı ayıramıyor. Ama ortadan ortaya
  okumayla uyumlu (0.98). Ölçen script repo'da değil. Yapı link'i alan
  node'ların `position`'ı T11'de kapandı (T11, "Yapılan").
- `notes`, `image`, `markers`, `attributedTitle` alanlarının yapısı, ve XMind
  8'deki `styles.xml`'in yapısı T11'de kapandı. Okuyucunun beklediği yapı
  `XMindContentTests.swift` ve `XMind8Tests.swift`'te elle yazılı.
- Tema alanlarının (`theme`, `multi-line-colors`, `color-list`) renklere
  nasıl çevrildiği (T10)
- Thumbnail'ın her zaman ilk sayfayı mı, yoksa kaydedildiği anda açık olan
  sayfayı mı gösterdiği (T6). 2026-11-30'da bir dosyanın thumbnail'ı,
  dosyanın içeriğiyle uyuşmayan hazır bir resim çıktı. T6'da seçilen beş
  haritanın thumbnail'ı içeriğiyle uyuştu. Çok sayfalı tek dosyanın
  thumbnail'ı ilk sayfayı gösteriyordu. Ama dosya kaydedilirken açık olan
  sayfa da ilk sayfa olabilir. Bu ayrım hâlâ doğrulanmadı.

## Task'lar

Sıra şöyle kuruldu: önce bir XMind dosyasını açıp tuvalde gösteren dar bir
dikey dilim yapılıyor, ve hemen ardından XMind'la elle karşılaştırılıyor. Böylece
kompozisyon hataları erken görünür. Genişletme ondan sonra geliyor.

### T1. İskelet

- **Amaç:** `MindyCore` package'ı, XcodeGen `project.yml`'ı (app target'ı ve UI
  test target'ı), `git init` ve `.gitignore`. XcodeGen `brew install xcodegen`
  ile kurulur, ZIPFoundation 0.9.20 `MindyCore`'a eklenir. Info.plist'te iki
  doküman türü tanımlanır: `.mindy` (uygulamanın kendi türü, `UTType` olarak
  dışa bildirilir) ve `.xmind` (sadece açılır). .xmind için yeni bir tür
  tanımlanmaz, XMind'ın kendi türü olan `org.xmind.openformat.xmind`
  kullanılır. Bu kimlik, kurulu XMind'ın Info.plist'indeki
  `UTExportedTypeDeclarations` alanından okundu. App'in bundle ID'si
  `io.github.lemiorhan.mindy`, UI test bundle'ınınki
  `io.github.lemiorhan.mindy.uitests`. .mindy'nin tür kimliği
  `io.github.lemiorhan.mindy.map`. İlk kimlikler `local.mindy.` önekini
  taşıyordu, ve ilk sürümden önce değişti (`docs/kararlar.md`, "Kapsam").
- **Kabul:** `swift test` ve `xcodebuild test` yeşil, boş app açılıyor, ve
  komutlar `CLAUDE.md`'ye yazılmış.
- `EVAL none=iskelet; dışarıdan gözlenen bir davranış yok`

### T2. Harita modeli ve komutlar

- **Arayüz:** Harita, node, link, merkez işareti ve merkez başlığı, node
  metni, renkler (node dolgusu, yazı, kenarlık ve link), kendi tema seçimi
  (sadece bir referans; tema T10'da), sabit konum, ve her node'un yapı link'i
  verdiği node'ların sırası. Diğer node içerikleri T11'de gelir. Komutlar:
  Tab, Enter, serbest node aç, ilişki link'i çiz, yapı ayarını aç/kapat,
  merkez işaretle/kaldır, katla/aç, sil, sürükle, sıra değiştir.
- **Yer kontratı:** Model yerleşimi bilmiyor. Bazı komutlar, kimsenin
  sürüklemediği bir node'u sabitlemek zorunda: bir node ikinci yapı link'ini
  alınca, son yapı link'ini kaybedince, merkez diye işaretlenince, ve birden
  çok yapı link'i alan bir node'da Enter'a basılınca. Bu komutlar node'ların
  o anki yerini çağırandan alır. Enter'da ise yeni node'un yerini çağıran
  seçer, çünkü node henüz ekranda yok. Yerleri T5'in yerleşim sonucu ve T8
  sağlar.
- **Kurallar:** `docs/kararlar.md`'de "Düzenleme" başlığının altındakilerin
  hepsi. Reddedilen bir komut nedenini döndürür.
- **Kabul:** "Düzenleme" başlığındaki her kural bir testle pinli.
- `EVAL test=property-based invariant testi: rastgele komut dizilerinden sonra
  yapı link'lerinde döngü yok, hiçbir merkez node yapı link'i almıyor, her
  link'in iki ucu da haritada var`

### T3. Türetilen kurallar

- **Arayüz:** Seviye, katlamada gizlenen küme, renk akışı (node rengi ve link
  rengi), tema çözümü, sabitlik ve kardeşler.
- **Kabul:** ADR 0002'deki Ödeme, Risk ve Fraud senaryosu ve `GLOSSARY.md`'de
  Seviye, Katlama, Renk akışı ve Tema tanımlarındaki her durum, elle
  yazılmış beklenen değerlerle test ediliyor.
- Katlama kümesi silme kümesinin kodunu kullanırsa, eşitlik testi tek başına
  bir şey kanıtlamaz. Katlama kümesi ayrıca elle yazılmış beklenen kümelerle
  test edilir.
- `EVAL test=invariant: başka hiçbir node katlı değilken, her node için silme
  kümesi, katlama kümesi ve node'un kendisinden oluşuyor; birden çok yapı
  link'i alan node renk akışından renk almıyor`

### T4. XMind okuyucusu, yeni format, temel kısım

- **Arayüz:** `content.json`'dan sayfalar (`rootTopic`, `title`), node'lar
  (`children.attached`, `children.detached`), oklar (`relationships`:
  `end1Id`, `end2Id`) ve yerleşim türü (`structureClass`) okunur. Bir dosyada
  hem `content.json` hem `content.xml` varsa `content.json` okunur.
- **Karşılıklar:** `docs/kararlar.md`'de "XMind'dan içe aktarma" başlığındaki
  gibi.
- **Ayrıca:** `tools/xmind_count.py` ve `tools/xmind_anonymize.py` repo'ya
  girer. İlk fixture'lar seçilip anonimleştirilir.
- **Kabul:** Arşivdeki yeni formatlı dosyaların hepsi açılıyor. Açılamayan
  dosya, nedenini söyleyen bir hata veriyor. Bir fixture'da alt node'ların
  sırası, testte elle yazılmış sırayla aynı. Sızıntı kontrolü, içinde bilerek
  bir orijinal metin bırakılmış bir çıktıda hata veriyor.
- `EVAL test=kontrat testi: node, ilişki ve serbest node sayıları bağımsız
  Python sayıcının sonucuna eşit. Repo'daki fixture'larda her koşuda,
  arşivin tamamında MINDY_XMIND_ARCHIVE verilince çalışır`

### T5. İlk iki yerleşim

- **Arayüz:** Map (saat yönünde) ve logic sağ. Metin CoreText ile ölçülür.
  Yerleşim canlıdır: her değişiklikten sonra baştan hesaplanır, ama sadece
  başlığı ya da seviyesi değişen node'lar yeniden ölçülür. Neden: CoreText
  1838 başlığı yaklaşık 30 ms'de ölçüyor (2026-11-30, scratchpad'de
  `swiftc` ile yazılmış bir ölçüm). Ölçüm cache'lenince yerleşimin tamamı
  debug build'de 12 ms sürüyor, cache'siz 76 ms (`LayoutAcceptanceTests`,
  eşik sıfıra çekilerek okunan medyan). 16 ms'ye pay az: süre artarsa
  sıradaki adım, sadece değişen ağacı yeniden hesaplamak. Sabit node'lar
  yerinde kalır, altındakiler dizilmeye devam eder. Çok sayfalı bir dosyadan
  gelen merkez node'lar, altlarındakilerle birlikte tuvale çakışmadan, kareye
  yakın bir ızgara halinde dizilir. Izgarayı XMind okuyucusu bir kez kurar,
  merkez node'lara ve serbest node'lara yer yazar.
- **Kabul:** En büyük arşiv haritasında, tek bir node eklemenin yol açtığı
  yeniden yerleşim bir frame'den (16 ms) kısa sürüyor.
- `EVAL test=invariant: rastgele haritalarda node kutuları çakışmıyor, farklı
  merkez node'ların altındakiler dahil; logic sağda her node, yapı link'i
  aldığı node'un sağında`

### T6. Tuval, sadece gösterim

- **Arayüz:** Node şekilleri, yazı, yapı link'i eğrileri, ilişki link'leri
  (kesik çizgi, ok ucu, `controlPoints`) ve merkez başlığı. Trackpad ile zoom
  ve kaydırma, seçim. Dosya > Aç ile bir .xmind açılıp gösterilir, henüz
  kaydedilmez. Tuvaldeki her node bir erişilebilirlik öğesi olarak açılır.
  Core Animation ile çizilen bir tuval bunu kendiliğinden yapmıyor. E2e
  testleri node'ları erişilebilirlik üzerinden buluyor.
- **Elle kontrol noktası:** Beş arşiv haritası XMind'ın thumbnail'ıyla yan yana
  karşılaştırılır. Seçilen beş harita şunları kapsar: map, logic sağ, çok
  sayfalı dosya, ilişki link'i ve serbest node. Bulunan farklar sonraki
  task'lardan önce bir listeye yazılır.
- `EVAL test=e2e smoke: app bir fixture .xmind'ı açıyor ve tuvalde beklenen
  sayıda node görünüyor (XCUITest, erişilebilirlik ağacından sayar)`

#### Tuvalin çizimi (2026-12-01)

- Her node ayrı bir Core Animation katmanı (`CanvasLayer`). Zoom sırasında
  yazılar yeniden çizilmiyor, var olan çizim ölçekleniyor. Zoom bitince sadece
  görünen yazılar yeni ölçekte yeniden çiziliyor.
- En büyük arşiv haritasında (1838 node) debug build'de ölçüldü. Zoom kodla,
  41 adımda 0.05'ten 1'e büyütüldü. İki koşuda bir adımın main thread'de en
  uzun sürdüğü süre 0.82 ve 1.01 ms oldu. Hiçbir yazı yeniden çizilmedi. Önceki `draw(_:)` tuvali aynı haritanın
  tamamını ekran dışı bir resme 105 ms'de çiziyordu. Harita açıkken bellek
  (`footprint`): önceki tuvalle 46 MB, katmanlarla 60 ve 62 MB. Ölçen kod
  repo'da değil.
- a–e katmanlı tuvalle yeniden çekildi. Önceki çekimlerden farkı sadece
  yazıların kenar yumuşatması, çünkü önceki çekimler 1× ekranda alınmıştı.
- Yazılar yeniden çizilirken animasyon yok, çünkü `updateTextScale`
  animasyonları kapatıyor. Kapatmayınca app'te katmanlara `contentsScale` ve
  `contents` animasyonu eklendi. Pencereye bağlı olmayan bir katman bu
  animasyonu almıyor. O yüzden unit testi bunu göremiyor, sadece app'te
  ölçüldü.
- Zoom'un başını ve sonunu `NSScrollView`'un live magnify bildirimleri
  söylüyor. Bu bildirimler kodla post edilince zoom sırasında hiçbir yazı
  çizilmedi, zoom bitince görünen yazılar çizildi. Bir node'a kaydırınca da
  yazıları çizildi.
- Trackpad'le zoom (pinch) elle denenmedi. AppKit'in bu bildirimleri pinch'te
  post ettiği doğrulanmadı. Denemesi: en büyük haritada pinch'le yaklaş,
  parmaklar kalkınca yazılar netleşmeli.

#### Karşılaştırmanın sonucu (2026-12-01)

Beş haritanın beşinde de thumbnail gerçek bir çizimdi. Haritalar burada a–e
diye geçiyor:

- a: saat yönünde map, 2 ana node, katlı node'ları var.
- b: logic sağ, 5 ana node.
- c: üç sayfalı dosya. İlk sayfası saat yönünde bir map, 8 ana node'lu.
- d: `org.xmind.ui.map`, 5 ana node, bir ilişki link'i ve bir serbest node.
- e: saat yönünde map, 17 ana node, bir serbest node.

Farklar, ve her birine bakacak task:

1. **Map'te sağ/sol bölünmesi (T9).** T5 ana node'ların yarısını sağa
   koyuyor, tek sayıdaysa fazlası sağa gidiyor. XMind a'da iki ana node'u da
   sağa koydu, d'de beşin ikisini. c'de (4 sağ) ve e'de (9 sağ) sayı tuttu.
   Kural bulunmadı. İki tarafı, ana node'ların altında görünen en alt
   node'ların sayısına göre dengeleyen bir kural a, c ve d'yi açıklıyor, ama
   e'de sağa bir eksik veriyor. a'daki sonuç katlamaya da bağlı olabilir,
   çünkü XMind katlı node'ların altını çizmiyor. `right-number` d'de `-1`,
   b'de `3`.
   XMind'ın kodunda `right-number`'ı yazan fonksiyon, sağa büyüyen node'ları
   `primaryGrowthDirection` alanından sayıyor. Kod, XMind.app'in
   `app.asar` dosyasında, `/renderer/1857.js` içinde. Bölme kuralı büyük
   ihtimalle bu alanı dolduran kodda. Bu doğrulanmadı.
2. **`org.xmind.ui.map`'te sol tarafın sırası (T9).** d'de XMind sol
   taraftakileri dosyadaki sırayla yukarıdan aşağı diziyor. T5 her map'te
   soldakileri saat yönünde, yani aşağıdan yukarı diziyor. Saat yönünde
   map'lerde (c ve e) sıra XMind'la aynı.
3. **Serbest node'un altındakiler merkezin altındakilerle çakışıyor (T9).**
   d'de merkezin sağ tarafı XMind'dakinden uzun çıkıyor ve serbest node'un
   altındakilerle üst üste biniyor. Sebep büyük ihtimalle bölünmenin farklı
   olması (1. madde). Mindy XMind'ın bölünmesiyle denenmedi. Yerleşimin çakışma testi tek bir ağacın içine bakıyor
   (`overlapsInsideATree`). Sayfaları okuyucunun ızgara testi ayırıyor.
   Serbest node'un ağacıyla başka bir ağaç arasında kontrol yok.
   2026-12-09'dan beri değen ağaç çizimde kayıyor, ve testler tuvalin
   çizdiği her şeyi karşılaştırıyor ("Çakışma (2026-12-09)"). Bölünme farkı
   duruyor.
4. **Katlama okunmuyor (T11).** a'da XMind katlı node'ların altını
   göstermiyor, Mindy hepsini gösteriyor. XMind ayrıca katlı node'un yanına, gizlediği node
   sayısını yazıyor.
5. **Link'lerin şekli (T10).** XMind b'de merkezden ana node'lara, a, c ve
   e'de ana node'lardan alt node'lara dirsekli çizgi çiziyor. Mindy her
   yerde eğri çiziyor. XMind'da merkezden çıkan eğriler kutunun üst ve alt
   kenarından da çıkıyor. Mindy'de hep yan kenarın ortasından çıkıyor.
6. **Yazının hizası (T10).** XMind birden çok satırlı yazıyı sola
   hizalıyor. Merkez node'da ortalıyor. Mindy her yazıyı ortalıyor.
7. **İlişki link'inin stili (T10).** d'deki ilişki link'inin stili dosyada
   yazılı: `arrow-begin-class`, `arrow-end-class`, `line-color`,
   `line-pattern`, `line-width`. XMind onu mor ve iki ucunda nokta olan bir
   çizgi olarak çiziyor. Mindy stili okumuyor. Turuncu kesik çizgi ve
   hedefte bir ok ucu çiziyor. Eğrinin yeri XMind'dakine yakın. Mindy,
   XMind'ın iki ayrıntısını almadı. Biri, kontrol noktası olmayan link için
   XMind'ın önce denediği kendi eğrisi. Öbürü, çok kısa bir offset'i
   uzatması.
8. **Tema (T10).** Arka plan, dolgular, her ana node'un ve altındakilerin
   kendi rengi, alt
   node'ların kutulu ya da altı çizili olması. XMind d'deki serbest node'u
   merkez node gibi büyük çiziyor.
9. **Aralık ve satır genişliği (T10).** XMind ana node'ların altındakiler
   arasında daha çok boşluk bırakıyor. Alt node'larda satırı biraz daha erken kırıyor. İkisi
   de temanın font ve padding'ine bağlı.
10. **Merkez başlığı (bilerek).** Mindy sayfa adını merkez node'un üstüne
    yazıyor, XMind yazmıyor. Bunu `docs/kararlar.md`, "XMind'dan içe
    aktarma" istiyor.
11. **Arşivden doğrudan açılan bir haritadan sonra app bir kez kapanamadı
    (T7).** 2026-12-01'de bir oturumda görüldü. Kapanırken macOS dosyayı son
    açılan dosyalar listesine ekliyor. Bu adım Dropbox'ın File Provider'ından
    cevap bekleyip kaldı. `sample` çıktısı:
    `_notePendingRecentDocumentURLsIfNecessary` → `LSSharedFileListInsertItemURL`
    → `fp_trashURLForItemAtURL`
    Aynı gün ikinci denemede, yine arşivden açılan bir haritayla, app hemen
    kapandı. Repo'daki bir fixture'la da hemen kapanıyor. Ne zaman olduğu ve
    başka bir app'te de olup olmadığı doğrulanmadı.

### T7. Mindy dosya formatı

- **T6'dan gelen:** T6'nın "Karşılaştırmanın sonucu" listesinde 11. madde.
- **Arayüz:** İçinde JSON ve resimlerin durduğu bir zip. JSON'da şema sürümü
  alanı var. Kaydet ve Aç.
- **Kabul:** Bir .xmind açılıp kaydedilince yeni bir .mindy dosyası oluşuyor,
  orijinal dosyanın içeriği değişmiyor (hash'i aynı).
- `EVAL test=kontrat: elle yazılmış bir .mindy fixture'ı okunuyor ve elle
  yazılmış beklenen değerlere eşit; yazılan JSON elle yazılmış beklenen JSON'a
  eşit. Round-trip testi bunlara ek olarak var, tek başına yetmiyor`

#### Dosya formatı (2026-12-01)

- .mindy bir zip. İçinde tek bir `map.json` var. Resim henüz modelde yok, o
  yüzden zip'te resim de yok.
- `map.json`'da `version: 1` var. Okuyucu önce sadece sürümü okuyor. Daha
  yeni bir sürümle yazılmış dosyayı açmıyor ve Mindy'yi güncellemeyi
  söylüyor.
- Node'lar id sırasıyla yazılıyor. Link'ler `MindMap.links` sırasıyla
  yazılıyor, çünkü yapı link'lerinin sırası bu dizide duruyor.
- Varsayılan değerler yazılmıyor: `false`, `null` ve boş stil yok.
  Anahtarlar alfabetik, JSON girintili. Aynı harita her seferinde aynı
  `map.json`'ı yazıyor.
- Okuyucu, modelin kurallarını bozan bir dosyayı açmıyor. Hangi kuralı
  bozduğunu mesajda söylüyor. Neden: türetilen kurallar sadece bu kurallar
  tutunca tanımlı. Kuralların listesi `MindyFormatRejectionTests`'te.
- Okunan bir haritada yeni id'ler dosyadaki en büyük id'den sonra geliyor.
- Kodda: `MindMap(mindy:)`, `mindyData()`, `MindyReadError`.
- Testler:
  - Kontrat: `MindyFormatContractTests`. Elle yazılmış `map.json`
    (`Fixtures/mindy-contract/`) macOS'un `zip`'iyle paketlenip okunuyor.
    Yazılan dosya da macOS'un `unzip`'iyle açılıp aynı JSON'la
    karşılaştırılıyor.
  - Round trip: `MindyFormatRoundTripTests` ve arşivde
    `MindyArchiveRoundTripTests`.
  - Kabul: `SaveTests` (XCUITest).

#### XMind dosyasını açmak ve kaydetmek (2026-12-01)

- Açılan bir XMind dosyası adsız bir Mindy haritasına dönüşüyor
  (`DocumentController`). Pencere başlığı XMind dosyasının adı, uzantısız.
- İlk Save, panel'i XMind dosyasının klasöründe açıyor. Kullanıcı bunu
  2026-12-01'de, Dropbox'a kaydetme yan etkisini bilerek onayladı. UI
  testinin dosyayı bilinen bir klasöre kaydedebilmesi de buna bağlı.
- 11. madde yarısı kadar çözüldü:
  - XMind dosyası artık son açılan dosyalar listesine girmiyor. Bunu bir
    deneme app'i gösterdi. Bunu pinleyen bir test yok.
  - Dropbox'a kaydedilen bir .mindy dosyası ise bu listeye yine giriyor.
    Takılan çağrı da aynı çağrı. Yani kapanamama .mindy ile de
    olabilir. Doğrulanmadı.
  - Save panel'i XMind dosyasının klasöründe açıldığı için, arşivden açılan
    bir harita varsayılan olarak Dropbox'a kaydediliyor.

### T8. Düzenleme

- **T6'dan gelen:** Tuval her node'u ayrı bir Core Animation katmanı olarak
  çiziyor. Katmanlar harita açılırken bir kez kuruluyor (`CanvasLayer`). Bir
  düzenleme, değişen node'ların ve link'lerin katmanlarını da güncellemeli.
- **T7'den gelen:** Save panel'inin klasörü testten seçilemedi.
  2026-12-01'de Cmd-Shift-G alanına `typeText` ile yazılan path'te bütün `i`
  harfleri düştü. `-NSNavLastRootDirectory` launch argümanı da panel'in
  klasörünü değiştirmedi. Path'i pano üzerinden yapıştırmak (Cmd-V)
  denenmedi.
  - EVAL'deki test bu yüzden panel'e hiç girmiyor. Runner'ın geçici
    klasörüne boş bir .mindy yazıyor, onu açıyor ve Cmd-S ile yerinde
    kaydediyor (`EditingTests`). Yani New ile açılan yeni bir haritanın
    kaydı için uçtan uca test yok.
  - `typeText` `i`'yi node metninde de düşürüyor. 2026-12-03'te EVAL'in
    ilk koşusunda kaydedilen başlıklarda hiç `i` yoktu. Testlerde yazılan
    metinlerde artık `i` yok.
- **Arayüz:** Tab, Enter, Delete, satır içi metin düzenleme (`NSTextView`),
  sürükleyip sabitleme, sürükleyerek sıra değiştirme (kuralı `docs/kararlar.md`,
  "Düzenleme"), sabitliği kaldıran menü komutu, ilişki link'i çizme, yapı
  ayarı (reddedilince mesaj gösterilir), merkez işaretleme, katlama, undo ve
  redo. Boş bir yere çift tıklamak serbest node açar.
- **Kabul:** Undo'nun maliyeti en büyük arşiv haritasında ölçülmüş ve not
  edilmiş.
- `EVAL test=e2e (XCUITest): boş bir yere çift tıkla, yaz, Tab, yaz, Enter,
  yaz, kaydet; yeniden açılan dosyada yazılan üç metin üç ayrı node'da duruyor,
  ve son ikisi ilkinden yapı link'i alıyor`

#### Düzenleme (2026-12-03)

- Komutlar:
  - Edit menüsünde Undo, Redo ve Delete var.
  - Yeni "Map" menüsünde Central Node, Fold, Unpin, Draw Link ve Structural
    Link var. Bunların kısayolu yok.
- Kodda:
  - Sürüklerken çıkan çizgi ve bırakınca girilen sıra:
    `Canvas.reorderSlot(for:at:)`. Yerleşimin bir kaynak node'un iki yanına
    dizdiği node'lardan bulunuyor. Sabit node'lar bu diziye girmiyor.
  - Tıklanan link: `Canvas.link(at:tolerance:)`. İlişki link'i yapı
    link'inin, sonraki link de öncekinin üstünde sayılıyor, çünkü öyle
    çiziliyor.
  - Her düzenlemeden sonra tuval baştan kuruluyor, katmanlar da
    `CanvasLayer.update(to:)` ile ona geliyor. Metni ve stili değişmeyen
    node'un katmanı yeniden çizilmiyor, sadece yeri değişiyor.
  - Bir editördeki ilk tuş kendi undo adımını açıyor, sonraki tuşlar o
    adımı değiştiriyor (`MindMapDocument.amend`). Kayıttan sonraki ilk tuş
    yeni bir adım açıyor. Böylece hepsi geri alınınca doküman kaydedilmiş
    hâline dönüyor.
- Testler: `CanvasEditingTests`, `CanvasLayerUpdateTests`, `UndoCostTests`
  ve uçtan uca `EditingTests`.
- Bu task'ta seçilen klavye ve fare varsayılanları 2026-12-03'te onaylandı.
  `docs/kararlar.md`'ye, "Düzenleme" altına taşındı.

#### Undo'nun maliyeti (2026-12-03)

- Ölçen test `UndoCostTests`. Arşivde `content.json`'lu, yani yeni formatlı
  haritaların en büyüğünde koşuyor: 1838 node, 1820 link. Sadece XMind 8
  formatında olan dosyalar bu seçime girmiyor. Komut `CLAUDE.md`'de, öteki
  arşiv testlerinin yanında.
  Release ölçümü için aynı komuta `-c release -Xswiftc -enable-testing`
  eklendi.
- Kopyalama ucuz. Tab hem node'ları hem link'leri kopyalıyor. 50 Tab'ın
  medyanı debug build'de 0,13–0,22 ms, release'te 0,15 ms.
- Bellek pahalı. Saklanan her adım belleği yaklaşık 1 MB büyütüyor. Yedi
  koşuda 888–1020 KiB çıktı. Bu, 50 adımdan önceki ve sonraki
  `phys_footprint` farkının 50'ye bölümü. Aynı anda koşan öteki testlerin
  bu farkı etkileyip etkilemediği doğrulanmadı.
- `UndoCostTests` ile yerleşimin kabul testi aynı anda koşunca kabul testi
  16 ms'yi geçti. İkisi artık sırayla koşuyor (`LargestArchiveMapCosts`).
  Arşivle bütün suite koşunca kabul testi yine de 8 koşunun birinde düştü.
  Tek başına koşulan 3 koşuda da geçti.
- Bir karenin süresini (16 ms) geçen şey, değişiklikten sonra ekranın
  güncellenmesi. Bir başlık değişince tuvalin baştan kurulup katmanların
  güncellenmesi, 11 turun medyanında:
  - debug build'de 19 ms. Bunun 16 ms'si `Canvas`'ın kurulması, onun da
    9 ms'si yerleşim.
  - release'te 5,4 ms.
  - Parçaları ayrı ölçen kod bir kez koşuldu, testte bırakılmadı.
- Undo da aynı yolu izliyor: önceki haritaya dönüp ekranı güncelliyor.
- `UndoManager` adım sayısına sınır koymuyor. `levelsOfUndo` varsayılanı 0,
  ve 500 adımın 500'ü de geri alındı. Bunu scratchpad'de bir deneme
  script'i gösterdi.
- 50 adımın ölçümünden tahmin: en büyük haritada 500 adım yaklaşık 500 MB
  tutar. 500 adım ölçülmedi.
- 2026-12-03'te karar verildi: undo en fazla 100 adım geri gider
  (`docs/kararlar.md`, "Düzenleme"). Sınırı `MindMapDocument` koyuyor.
  Uçtan uca testi `EditingTests`'te.
- Aynı tahminle en büyük haritada 100 adım yaklaşık 100 MB tutar. Sınırın
  dışında kalan adımların belleğinin gerçekten boşaldığı ölçülmedi.

### T9. Kalan yerleşimler

- **T6'dan gelen:** T6'nın "Karşılaştırmanın sonucu" listesinde 1., 2. ve
  3. madde. Bunlar T5'in kurduğu saat yönünde map'i ve `org.xmind.ui.map`'i
  düzeltiyor. Düzelene kadar d gibi haritalarda node'lar üst üste binebilir.
- **Arayüz:** Dengeli ve dengesiz map, logic sol ve org-chart. Dengesiz map'te
  sırayla ilk kaç ana node'un sağda durduğu, `org.xmind.ui.map.unbalanced`
  eklentisindeki `right-number` değerinden okunur. Tree sağ ve tablo
  yerleşimleri logic sağ olarak gelir.
- **Açık soru, kapandı:** Serbest node yapıya bağlanınca kendi yerleşimi
  silinir (`docs/kararlar.md`, "Düzenleme", 2026-12-03).
- `EVAL test=invariant: LayoutTests'te randomMapsAreLaidOutWithoutOverlapsAndEachBranchKeepsItsSideAndOrder.
  Her node'un yerleşimi, dengeli map'in bölmesi ve org-chart'ın sırası testte
  elle yazılı kurallardan çıkıyor. Bölme kuralı XMind'ın kodundan aynen
  kuruldu. Aynı kontrol XMindArchiveContractTests'te arşivin her haritasında
  koşuyor.`
- `EVAL test=invariant: MapInvariantTests'te randomEditsKeepEveryMainNodeOfAnUnbalancedMapOnItsSide.
  Dengesiz map'te sürüklenmeyen hiçbir ana node taraf değiştirmiyor. Taraf,
  yerleşimin verdiği yerden okunuyor.`
- `EVAL test=e2e: EditingTests'te testDraggingAcrossAMapMakesItUnbalancedAndBalancedMapUndoesThat`

#### XMind'ın kodu (2026-12-03)

- Kod Xmind.app'in `app.asar` dosyasında, `/renderer/1857.js` içinde. Bütün
  map sınıfları aynı yoldan geçiyor. Sağ taraf yukarıdan aşağı, sol taraf
  aşağıdan yukarı diziliyor. Bu yüzden T6'nın 2. maddesi kapandı. d'nin
  resmi büyük ihtimalle XMind'ın eski bir sürümünden. Bu doğrulanmadı.
- Dengeli map'in kuralı: ana node'lar sırayla dağıtılıyor. İlki sağa gidiyor,
  sonrakiler o an kısa kalan tarafa. Eşitlikte sağ kazanıyor. Sol taraf
  sıranın sonundan alıyor. İlk iki ana node'un ikisi de
  180 · (ln n + 1)'den kısaysa ikisi de sağa gidiyor. n ana node sayısı,
  180 XMind'da `pC`.
- Dengesiz map'te sırayla ilk `right-number` kadar ana node sağda duruyor.
  Değeri `countOfFirstHalfChildrenTopicsForUnbalancedMap` alanına `RC`
  fonksiyonu okuyor.
- Map sadece merkez node'da ve serbest node'da çalışıyor. XMind'da da öyle:
  `allowsRadialStructures` sadece bu iki node türünde true. Arşivde yapı
  link'i alan 274 node dengesiz, 86 node saat yönünde map seçmiş. Bu
  seçimlerin hepsi yok sayılıyor. Sayan script scratchpad'deydi.
- `right-number`'ın dosyadaki biçimi arşivden okundu:
  `[{"provider": "org.xmind.ui.map.unbalanced", "content": [{"name": "right-number", "content": "3"}]}]`.
  Değer metin olarak yazılıyor. XMind map'i yeniden dengeli yapınca bu değer
  dosyada kalıyor. Okuyucu onu sadece dengesiz map'te okuyor. Başka
  sağlayıcıların `content`'i nesne ya da liste olabiliyor. Okuyucu
  tanımadığı eklentiyi hata vermeden atlıyor. Sayan script scratchpad'deydi,
  repo'da değil.

#### T6'nın 1–3. maddeleri (2026-12-03)

a–e Mindy'nin yeni bölmesiyle yeniden sayıldı:

- c 4, d 2, e 9 ana node'u sağa koyuyor. Üçü de XMind'la aynı.
- a'da sonuç katlamaya bağlı. Mindy katlamayı henüz okumuyor (T11), o yüzden
  şimdilik 1 sağa koyuyor. Dosyadaki katlama uygulanınca 2 koyuyor, XMind'la
  aynı.
- d'de serbest node'un ağacındaki hiçbir kutu merkezin ağacına binmiyor. 3.
  madde kapandı.
- Sayan kod scratchpad'deki bir testti, repo'da değil.

#### Bu task'ta seçilen varsayılanlar

- 2026-12-03'te onaylandı. `docs/kararlar.md`'ye, "Düzenleme", "Yerleşim"
  ve "XMind'dan içe aktarma" altına taşındı.
- Negatif `right-number`'ın dengeli okunmasının kanıtı:
  - XMind'ın dengesiz bölme fonksiyonu negatif değerde, en az iki ana node
    varsa ilkini sağa koyuyor. Tek ana node varsa onu sola koyuyor.
    Fonksiyonun iki komşu ana node'u ayırmayan bir koşulu daha var, o
    okunmadı.
  - Arşivde 10 negatif `right-number` var, hepsi dengeli map'lerin merkez
    node'unda: 9'u `org.xmind.ui.map`'te, 1'i saat yönünde map'te. Dengesiz
    map'te negatif değer yok. Sayan script scratchpad'deydi.
- Org-chart'ta node ile altındaki sıra arası `LevelStyle.gapToTargets`,
  kardeşler arası `LevelStyle.gapBetweenTargets`. İkisi de node'un
  kullandığı temadan ve node'un seviyesinden gelir (T10).

#### Bilinen farklar

- XMind elle yerleştirilmiş ana node'ları da bölmeye katıyor. Mindy sabit
  node'ları ne yığına ne bölmeye katıyor.
- XMind bölmede alt ağacın `branch.bounds.height`'ini kullanıyor. Mindy alt
  ağaçtaki kutuların kapladığı yüksekliği kullanıyor. Kutuların ölçüsü
  XMind'dakinden farklı, o yüzden bazı haritalarda sayı farklı çıkabilir.

#### Hız (2026-12-03)

- Yerleşimin 16 ms kabul testi ilk halinde düştü. Üç koşuda medyan
  17,6–18,9 ms çıktı. Aynı makinede T9'dan önceki kod 12,1–12,7 ms.
- Sebebi `sample` ile alınan profilden bulundu:
  - Dengeli map'in bölmesi ana node'ların ölçüsünü sağa büyüyorlarmış gibi
    hesaplıyordu. Sola gidenlerin ölçüsü baştan hesaplanıyordu.
  - `hiddenNodes()` yapı link'lerinin komşuluğunu ikinci kez kuruyordu.
- Bir alt ağacın genişliği ve yüksekliği hangi tarafa büyüdüğünden
  bağımsız. Sol taraf artık sağdakinin aynadaki görüntüsünü alıyor.
  Testi `aBranchOnTheLeftOfAMapIsTheMirrorOfOneOnTheRight`.
- Düzeltmeden sonra medyan 13,1–13,3 ms. Üç koşu, eşik sıfıra çekilmiş bir
  scratchpad kopyasında okundu. Repo'da test tek başına koşulan üç koşuda da
  geçti.

#### Bulunup düzeltilen

- Map'in solunda tek ana node varken, bir node'u onun üstüne bırakmak node'u
  altına koyuyordu. T8'den beri vardı. Sıranın yönü yığındaki elemanlardan
  çıkarılıyordu, tek elemanda yön belirsiz kalıyordu. Artık kuraldan geliyor:
  map'in solu yukarı, geri kalan her yığın aşağı ya da sağa akıyor. Testi
  `aNodeDroppedAboveTheOnlyNodeOnAMapsLeftEndsUpAboveIt`.

### T10. Stil, tema ve palet

- **T6'dan gelen:** T6'nın "Karşılaştırmanın sonucu" listesinde 5'ten 9'a
  kadar olan maddeler.
- **Arayüz:** Node başına stil (`style.properties`: `svg:fill`, `fo:color`,
  `border-line-color`, `line-color`, `shape-class`, `line-class` ve font
  alanları). XMind teması Tema ve Palet'e çevrilir (`multi-line-colors`,
  `color-list`), sayfa teması merkez node'a ve serbest node'lara verilir.
  Renk akışı çizimde kullanılır. Özellik panelinde her öğe için renk tekeri
  (`NSColorPanel`) ve hex girişi var. Palet ve tema kütüphanesi, ve tema
  seçimi (harita, merkez node, serbest node) de bu task'ta. Harita, kullandığı
  tema ve paletlerin kopyasını .mindy dosyasında taşır. Kütüphanede değişen
  bir tema ya da palet, onu kullanan harita açılınca güncelleme sorusu
  çıkarır.
- **Kabul:** Kütüphaneden silinen bir temayı kullanan harita, açılınca yine
  aynı renklerle görünüyor.
- `EVAL test=kontrat: bir fixture'ın temasından hesaplanan renkler, testte elle
  yazılmış değerlere eşit`

#### Yapılan (2026-12-03)

- T6'nın "Karşılaştırmanın sonucu" listesinden 5., 6. ve 7. madde kapandı.
  8. maddenin renk ve şekil kısmı kapandı. Serbest node'un büyüklüğüne
  bakılmadı (aşağıda, "Bilinen farklar"). 9. maddenin aralık kısmı kapandı,
  satır kırma kısmı kapanmadı.
- Bir node'un ve link'in nasıl görüneceğini `looks()` hesaplar. Önce node'un
  kendi stili, sonra kullandığı tema, en son XMind'ın sabit değerleri.
- XMind teması `Theme(xmind:sheetStyle:)` ile okunuyor. Her sayfa kendi
  temasını merkez node'una ve serbest node'larına veriyor. Temanın id'si
  içeriğinin özetinden geliyor. Yani içeriği aynı temalar haritada tek kopya
  kalıyor.
- Özellik paneli (inspector) pencerenin sağında, macOS'un kendi inspector'ı.
  - Haritanın teması ve arka planı.
  - Seçili node'ların teması, node rengi, dolgusu, yazısı ve kenarı. Seçili
    link'lerin rengi.
  - Her renk için bir renk kutusu (`NSColorWell`) ve bir hex alanı. Hex,
    Return'e basınca uygulanıyor, `#` olmadan da yazılabiliyor.
  - Haritanın teması ve merkez node'un ya da serbest node'un teması
    kütüphaneden seçilebiliyor. Harita seçilen temanın kopyasını alıyor.
- Kütüphane `~/Library/Application Support/Mindy/Library.json`'da. UI
  testleri `-MindyLibrary <yol>` argümanıyla başka bir dosya veriyor.
  - Dosya yoksa kütüphanede sadece Mindy teması var. Kütüphane değişene kadar
    dosya yazılmıyor.
  - Paneldeki "Save to Library" haritanın temasını kütüphaneye kaydediyor,
    "Remove from Library" kütüphaneden siliyor.
  - Harita açılınca, kütüphanedeki kopyası haritanınkinden farklı olan
    temalar için soru çıkıyor. Kütüphanede olmayan bir tema soru
    çıkarmıyor.
- Yukarıdakiler `MindyUITests/InspectorTests.swift`'te uçtan uca test
  ediliyor. Panelin görünüşüne ve renk kutusunun renk panelini açtığına bir
  ekran görüntüsüyle bakıldı.
- Yazıldı ama hiçbir test ya da elle deneme bunları çalıştırmadı. Hepsi
  doğrulanmadı:
  - View menüsündeki "Show Inspector" ve başlığının panel açıkken
    değişmesi.
  - Renk panelinde sürükleyerek yapılan değişikliğin tek undo adımı olması.
  - Reset'in node'a elle verilen rengi silmesi.
  - Kütüphane sorusundaki güncellemenin tek undo adımı olması.
  - Okunamayan bir kütüphane dosyasının üstüne yazılmaması. Bunun testi
    sonradan eklendi ("Plan sonu review").
  - Her paletin renk panelinde bir renk listesi olarak görünmesi, ve listeyi
    orada değiştirmenin paleti ve onu kullanan temaları değiştirmesi.
  - Aynı adlı temaların ("XMind") seçim listesinde numaralanması.

#### XMind'ın tema kuralları

Kaynak, XMind.app 26.05'in `app.asar` dosyasındaki `renderer/1857.js`.

- Tema bir değeri yazmamışsa ya da "inherited" yazmışsa, değer çizim
  anında çözülüyor:
  - Çizginin rengi ve kalınlığı, node'un yapı link'i aldığı node'dan
    geliyor. Serbest node'unki sayfanın merkez node'undan.
  - Kenarın rengi ve kalınlığı node'un kendi çizgisinden geliyor.
  - Ana node'un dolgusu çizgisinin rengi. Alt node'un dolgusu, temada palet
    varsa bu rengin 0,2 opaklıkla arka planın üstündeki hali, yoksa
    çizgisinin rengi.
  - Yazının rengi kontrast kuralından geliyor.
- Yazılmamış dolgu ancak temada hem palet hem `colorThemeId` varsa böyle
  çözülüyor, yoksa sabit değer kullanılıyor. Yazılmamış yazı rengi için
  `colorThemeId` yetiyor.
- Kontrast kuralı:
  - Yazının arkasındaki renkle beyazın kontrastı 3'ten büyükse yazı beyaz.
  - Değilse öteki aday deneniyor: siyah, ya da node renginin HSL açıklığı
    0,2'ye çekilmiş hali. Kontrastı 3'ten büyükse yazı o renk.
  - İkisi de olmazsa `#101010`.
- Sabit değerler XMind'ın `V()` fonksiyonundan. Mindy'deki karşılığı
  `XMindDefault`.

#### Küçük resimle karşılaştırma

Üç haritada XMind'ın küçük resmindeki renkler Mindy'nin çizimiyle
karşılaştırıldı. d, T6'daki harita. f ve g arşivden iki harita daha:

- f: teması `colorThemeId` taşıyan, paletli bir harita.
- g: teması `colorThemeId` taşıyan, koyu arka planlı bir harita. Bir serbest
  node'u var.

Sonuç:

- d: dolgular `#EBBAB5` ve `#F3EDCD`, alt node çizgisi `#558ED5`, tuttu.
- f: ana node dolguları paletten geliyor, tuttu. Alt node dolgusu `#FED9D8`,
  tuttu. Kırmızının üstünde beyaz, yeşilin üstünde siyah yazı, tuttu. Alt
  node yazısı XMind'da `#620703`, Mindy'de `#630703`.
- g: serbest node'un çizgisi merkez node'unkini (`#000229`) alıyor, tuttu.
  Altındaki node'un dolgusu `#292931`, tuttu. Arka plan `#333333`, sayfanın
  kendi stilinden geliyor, tuttu.

Haritalar repo'ya girmedi. Renkleri okuyan script scratchpad'deydi.

#### Bilinen farklar

- Alt node'un font boyutu. Tema yazmamışsa Mindy XMind'ın sabit değeri olan
  14'ü kullanıyor. d'nin küçük resminde alt node yazıları Mindy'nin
  çizimindekinin yaklaşık 0,84'ü genişlikte. Ana node'larda bu oran 1,03.
  Yani XMind d'de alt node'ları yaklaşık 11–12 punto çizmiş. Sebebi
  doğrulanmadı. d'nin metadata'sı boş, onu hangi XMind sürümünün yazdığı
  bilinmiyor. Fontlar da farklı: XMind'da Open Sans, Mindy'de sistem fontu.
- Satır kırma. XMind alt node'larda satırı daha erken kırıyor (T6, 9. madde).
  Mindy'de değişmedi.
- Node'a elle verilen çizgi kalınlığı XMind'da altındaki node'lara da
  geçiyor. Mindy'de sadece o node'un verdiği link'lere uygulanıyor.
- XMind yazı rengi adaylarını temanın `color-list`'inden de alabiliyor. Mindy
  almıyor.
- XMind'ın `bight` çizgisi Mindy'de eğri, `fold` çizgisi dirsek olarak
  çiziliyor. Aynı değiller.
- XMind'ın 3.–9. seviye ayarları okunmuyor (`docs/kararlar.md`).
- d'deki serbest node: XMind onu merkez node kadar büyük çiziyor (T6, 8.
  madde). Buna bakılmadı.

#### Hız (2026-12-03)

- Yerleşimin 16 ms kabul testi T10'un ilk halinde, tek başına koşulan üç
  koşunun üçünde düştü. Bu koşuların çıktısından medyan okunmadı. Medyanı
  okunan sonraki iki koşuda 19,4 ve 19,2 ms çıktı. O iki koşunun arasında
  koşulan commit'teki (T9) kod geçti.
- Ölçümü ve yerleşimi ayrı ayrı ölçen bir scratchpad testiyle iki kod yan
  yana ölçüldü. Ölçüm 2,9 ms'den 6,4 ms'ye, yerleşim 9,8 ms'den 13,1 ms'ye
  çıkmıştı.
- Sebep `sample` ile alınan profilden ve parçaları ayrı ölçen bir
  scratchpad testinden bulundu. Tema çözümü (`resolvedThemes`) her node için
  bir dizi ve bir küme kuruyordu, 2,4 ms sürüyordu. Ölçüm de yerleşim de onu
  ayrı ayrı çalıştırıyordu.
- Profilde `Node`'un kopyalanması da görünüyor. `Node` 219 byte'tan 339
  byte'a büyüdü. Bunun ne kadar süre tuttuğu ölçülmedi, buna dokunulmadı.
- Düzeltmeler:
  - Varsayılan temayı kullanan node'lar tema çözümünün sonucuna
    yazılmıyor.
  - Varsayılan temayı seçmiş node'lardan sadece, başka bir tema seçmiş
    node'un ulaştığı node'ların üstünde olanlar izleniyor. Testi
    `aNodeReachedFromANodeThatChoseTheMapsThemeAndOneThatChoseAnotherUsesTheMapsTheme`.
  - Haritanın bütün temaları aynı aralıkları veriyorsa yerleşim, aynı yazı
    stillerini veriyorsa ölçüm tema çözümünü atlıyor.
- Düzeltmeden sonra aynı yükte (yük ortalaması ~48) yan yana: bugünkü kod
  14,0–15,4 ms, commit'teki kod 12,9–13,5 ms. Kabul testi tek başına koşulan
  üç koşunun üçünde geçti.
- Yük ortalaması ~139 iken kabul testi 17,1–17,7 ms ile düştü. O sırada
  başka süreçler makineyi kullanıyordu. Aynı yükte commit'teki kod 13,3–16,3
  ms ölçüldü. Kalan fark ~1 ms ve çoğu ölçümde. Sebebi doğrulanmadı. Ölçüm
  artık her node'un yazı stilini kullandığı temadan çıkarıyor.
- Yük ortalaması 18–45'e inince kabul testi tek başına koşulan üç koşunun
  üçünde geçti. Her koşunun yanında scratchpad testiyle: bugünkü kod
  14,4–14,6 ms, commit'teki kod 12,6–13,0 ms.

#### Mindy temasının görünüşü değişti

- Ana node'lar dolgularını paletten alıyor.
- Merkez node'dan çıkan link'ler merkez node'un ortasından çıkıyor.
- Yazı rengi XMind'ın kontrast kuralından geliyor. Bu yüzden koyu palet
  renklerinin üstünde yazı beyaz.

#### Testler

- `EVAL test=MindyCore/Tests/MindyCoreTests/XMindReaderTests.swift`, "XMind
  themes" suite'i. Beklenen renkler testte elle yazılı. Fixture'ın temasından
  ve yukarıdaki kurallardan elle türetildi.
- Kabul testi `MindyUITests/InspectorTests.swift`,
  `testAMapWhoseThemeIsNotInTheLibraryOpensInItsOwnCopysColors`.

### T11. İçe aktarmanın geri kalanı

- **T6'dan gelen:** T6'nın "Karşılaştırmanın sonucu" listesinde 4. madde.
- **Model:** Resim, web adresi, not, marker ve kısmi biçim modele bu task'ta
  eklenir. XMind'daki halleri görüldükten sonra tasarlanırlar. .mindy formatına
  da bu alanlar eklenir.
- **Arayüz:** Yapı link'i alan node'ların konumları (`position`, sabit node
  olarak gelir). Serbest node'ların konumları T5'te geldi. Resimler (`image`
  ve zip'teki `resources/`), katlanmış dallar (`branch: folded`), kısmi biçim
  (`attributedTitle`), web adresi (`href`), not (`notes`), marker (`markers`).
  XMind 8 okuyucusu (`content.xml`, `styles.xml`), ve anonimleştirme
  script'inin XMind 8 desteği. Anonimleştirmenin izin listesi resim, marker
  ve buradaki diğer alanlar için genişler. Fixture'lar yeniden üretilip sana
  yeniden gösterilir. Atlananların raporu. Bu özelliklerin düzenleme
  arayüzleri de bu task'ta: resim ekleme, web adresi, not paneli, marker
  seçici ve metin içi biçim.
- `EVAL test=arşiv kontrat testi artık eski formatı da kapsıyor; ayrıca atlanan
  bir özellik taşıyan fixture rapora düşüyor`

#### Yapılan (2026-12-03)

- T6'nın "Karşılaştırmanın sonucu" listesinden 4. madde kapandı. Katlı
  node'lar `branch: folded`'dan okunuyor. Katlı node'un yanında, gizlediği
  node sayısını gösteren katlama rozeti var. Rozete tıklamak node'u açıyor.
- Modele resim, web adresi, not, marker ve kısmi biçim eklendi. .mindy
  formatı bunları taşıyor. Resmin byte'ları zip'te `images/<sha256>` adıyla
  duruyor.
- XMind 8 dosyaları okunuyor. `XMind8.swift`, `content.xml`'i ve
  `styles.xml`'i bugünkü XMind'ın `content.json` şekline çeviriyor. Çeviri
  XMind'ın kendi çeviricisini izliyor (Xmind.app, `app.asar`,
  `renderer/3310.js`). İki format da sonra aynı okuyucudan geçiyor.
- XML 1.0'ın yasakladığı kontrol karakteri referansları okunmadan siliniyor.
  Arşivde bir XMind 8 dosyası `&#0;` yüzünden XML olarak okunamıyordu.
- Güvenlik: `XMLDocument` varsayılan ayarıyla dış entity'leri yüklüyor. Yani
  bir .xmind dosyası Mindy'ye diskten ya da ağdan başka bir şey okutabilirdi.
  Okuyucu XML'i `.nodeLoadExternalEntitiesNever` ile açıyor.
  `XMind8Tests.swift`, `anExternalEntityIsNotLoaded` bunu pinliyor.
- Güvenlik: web adresi haritayı yazan kişiden geliyor. `file:` ya da bir
  app'in kendi adresi tek tıkla bir app başlatabilir. Map > Open Web Address
  sadece http, https ve mailto adreslerini doğrudan açıyor. Ötekiler için
  adresin tamamını gösterip soruyor. Kuralı `Node.webAddressOpensWithoutAsking`
  tutuyor, ve `XMindContentTests.swift`'te
  `onlyAWebPageOrAMailAddressReadFromAFileOpensWithoutAsking` pinliyor.
- İçe aktarma raporu dışlayarak sayıyor. Okuyucunun okuduğu ve etkisiz
  olduğu bilinen alanların dışındaki her alan, ve tanınmayan her eklenti
  rapora giriyor. Rapor boş değilse app dosyayı açınca bir sheet gösteriyor.
- Yapı link'i alan node'un `position`'ını XMind tek bir durumda kullanıyor:
  sayfanın `topicPositioning`'i `free` ise ve node ana node ise. Konum merkez
  node'un ortasına göre ofset. Kaynak `renderer/1857.js`,
  `allowsMainTopicFreePositioning` ve `isFreePositioningEnabled`. Okuyucu da
  sadece bunu okuyor, node sabit geliyor. Öteki konumlar okunmuyor ve rapora
  girmiyor, çünkü XMind de onları çizmiyor. 2026-12-03'teki arşiv
  taramasında bu durumu tutan node yoktu. Tarayan script repo'da değil.
- Kısmi biçim, run'ların metni birleşince başlığı veriyorsa okunuyor.
  Vermiyorsa XMind de düz başlığı çiziyor, okuyucu da run'ları atıyor.
- Boş başlıklı bir ilişki link'i rapora girmiyor. Başlığı dolu olan giriyor,
  çünkü Mindy ilişki link'inin başlığını okumuyor.
- Not düz metin olarak okunuyor. Biçimi olan notun biçimi rapora giriyor.
- Düzenleme:
  - Resim Map > Insert Image… ile ekleniyor. Uzun kenarı 320 noktadan
    büyükse küçültülüyor. Map > Remove Image kaldırıyor.
  - Marker Map > Marker alt menüsünden seçiliyor. Node'ların hepsinde varsa
    aynı seçim kaldırıyor.
  - Web adresi ve not özellik panelinde yazılıyor. Map > Open Web Address
    adresi tarayıcıda açıyor.
  - Başlık düzenlenirken Format menüsü seçili metnin biçimini değiştiriyor.
    Menü AppKit'in font menüsünden sadece bir run'ın tutabildiği öğeleri
    alıyor, bir de Strikethrough ekliyor. Kerning, ligature ve baseline gibi
    öğeler alınmadı.
  - Editör her run'ı çizildiği biçimle açıyor. Kurulu olmayan bir yazı tipi
    sistem fontuyla görünüyor, ama run sadece kalın yapılınca yazı tipi
    kaybolmuyor (`TitleEditingTests.swift`).

#### Bilinen farklar

- Fixture'lar T11'in anonimleştirme script'iyle yeniden üretildi. 01–03
  yenilendi, 04–07 yeni. Hepsi 2026-12-03'te onaylanıp repo'ya girdi.
- fixture-03'te dört node çifti üst üste biniyor. T10'un kodu aynı
  fixture'da aynı çiftleri veriyor. Yani çakışma T11'den önce de vardı.
  Sebebi bulunmadı. Fixture'ların çakışma testi aynı ağacın içine ve iki
  merkez node'un ağaçlarının arasına bakıyor, ve fixture-03'te geçiyor. Yani
  çiftler büyük ihtimalle bir serbest node'un ağacıyla başka bir ağacın
  arasında. Bu bir çıkarım, çiftler tek tek kontrol edilmedi.
- fixture-06 bir XMind 8 haritası. Mindy bazı yazıları XMind 8'in
  thumbnail'ındakinden büyük çiziyor, ve bu yüzden bazı node'lar üst üste
  biniyor. Sebep doğrulanmadı.
- 2026-12-09'dan beri bu iki fixture'da da hiçbir şey üst üste çizilmiyor,
  çünkü değen ağaç kayıyor ("Çakışma (2026-12-09)"). Yazıların büyük
  çizilmesinin sebebi hâlâ bulunmadı.
- Özellik paneli T10'dan beri AppKit ile yazılı. Karar dosyası paneller için
  SwiftUI diyordu. 2026-12-03'te karar AppKit oldu.
- Anonimleştirme script'i sayfanın `compactLayoutModeLevel` ayarını içerik
  sanıp sahte bir metinle değiştiriyor. Bu yüzden orijinalinde "Compact
  layout" raporlanan bir harita, fixture'ında raporlanmayabilir. Script'in
  izin listesine bu alan eklenmedi.
- Okuyucu sayfa eklentilerinden `org.xmind.ui.skeleton.structure.style` ve
  `org.xmind.ui.extended-style`'ı rapora koymuyor. İlki her seviyenin hangi
  yerleşimle başladığını, ikincisi seviye başına stilleri tutuyor.
  fixture-05'te ikincisinin bütün seviyeleri boş. XMind'ın ilkini Mindy'nin
  yerleşiminden farklı çizip çizmediği doğrulanmadı.

#### Ölçümler (2026-12-03)

- Kabul testi (`LayoutAcceptanceTests`) tek başına koşunca geçti.
- `UndoCostTests` iki koşuda saklanan her adım için 1585 ve 1569 KiB verdi.
  T8'de bu 888–1020 KiB idi. Tab'ın kopyalaması 0,47 ms, T8'de 0,13–0,22
  ms idi. İkisi de debug build.
- Artış T11'den gelmiyor. T10'un commit'inde (45ca6b4) aynı test iki koşuda
  1586 ve 1572 KiB, Tab için 0,43 ve 0,44 ms verdi. Artışın T9'dan mı
  T10'dan mı geldiği ölçülmedi.

#### Testler

- `EVAL test=MindyCore/Tests/MindyCoreTests/XMindReaderTests.swift`. Arşiv
  kontrat testi iki formatı da okuyor, ve listesinde en az bir XMind 8
  dosyası olması şart. `aFixturesImportReportNamesWhatWasLeftOutAndHowOften`
  fixture-05'in ve fixture-06'nın raporunu, fixture'ların içinden elle
  okunmuş değerlerle karşılaştırıyor.
- `XMind8Tests.swift`: çevirici, dış entity'ler ve okunamayan XML.
- `TitleEditingTests.swift`: editörün gösterdiği biçimin run'a geri
  okunması.
- UI: `MindyUITests/ContentTests.swift`, ve `EditingTests.swift`'te
  `testClickingAFoldBadgeUnfoldsItsNode`.

### T12. Gezinme

- **Arayüz:** Kenar çubuğunda merkez listesi, mini harita ve arama.
- `EVAL test=e2e: aramayla bulunan node seçiliyor ve görünen alana geliyor`

#### Yapılan (2026-12-04)

- Kararlar `docs/kararlar.md`'de, "İlk sürümdeki ek özellikler" altında.
- Model: `search(_:)`, `reveal(_:)` ve `centerList()`
  `MindMap+Navigation.swift`'te. Mini haritanın geometrisi ve renkleri
  `Minimap`'te. İkisi de AppKit'e bağlı değil.
- Arama kuralı: önce "ı" "i" olur, sonra metin Türkçe olmayan bir locale'de
  (`en_US_POSIX`) katlanır. Foundation'ın kendi seçenekleri "isik" ile
  "Işık"ı hiçbir locale'de eşleştirmedi. Türkçe locale "I"yı "ı" yapıyor,
  öteki locale'ler "ı"yı "i"den ayrı tutuyor. Deneme scratchpad'de yapıldı,
  repo'da değil. Kuralı `NavigationTests` pinliyor.
- `reveal`, node'a yapı link'leriyle ulaşan bütün node'ların katlamasını
  açar. Node'un kendi katlaması kalır. Node iki yoldan gizleniyorsa iki yol
  da açılır. Node zaten görünüyorsa harita değişmez.
- App: `SidebarViewController` pencerenin kenar çubuğu. Pencere, kenar
  çubuğunun genişliği kadar büyüdü. Tuvalin genişliği T11'deki gibi kaldı.
- Pencere açılınca klavye tuvale gider (`initialFirstResponder`). Bu satır
  olmadan klavye arama alanına gidiyordu (2026-12-04'te denendi).
  `testTypingAsTheWindowOpensDoesNotGoToTheSearchField` bunu pinliyor.
- Kenar çubuğu, 4 sayfalı fixture-03 açılıp pencerenin ekran görüntüsüne
  bakılarak kontrol edildi (2026-12-05). Merkez listesi, arama sonuçları ve
  mini harita görünüyor.

#### Bilinen eksikler

- Listede ok tuşlarıyla gezmek node'u göstermiyor. Node'u sadece tıklama ve
  arama alanındaki Return gösteriyor.
- Bir node gösterildikten sonra klavye kenar çubuğunda kalıyor. Node'u
  düzenlemek için önce tuvale tıklamak gerekiyor.
- Liste tuvalde seçili node'u izlemiyor.
- Arama yazılanı tek parça arar. "plan bütçe" sadece bu iki kelime bu
  sırayla yan yana geçerse bulunur.
- Mini harita her kaydırmada bütün kutuları yeniden çiziyor. Bunun en büyük
  arşiv haritasında ne kadar sürdüğü ölçülmedi.

#### Testler

- `EVAL test=MindyUITests/NavigationTests.swift`.
  `testANodeFoundBySearchIsSelectedAndScrolledIntoView`'da Edit > Find… ile
  aranan node seçiliyor. Node'un çerçevesi tuvalin ekranda görünen alanına
  giriyor. Aramadan önce bu alanın dışında olduğu da assert ediliyor.
- Aynı dosyadaki öteki testler:
  - katlı node'un bulunması, açılması ve undo ile yeniden katlanması;
  - merkez listesinin sırası ve satıra tıklamak;
  - mini haritaya tıklamak ve üstünde sürüklemek;
  - pencere açılınca klavyenin tuvale gitmesi;
  - Find'ın gizli kenar çubuğunu açması ve yazılan başlığın editörünü
    kapatması.
- `MindyCore/Tests/MindyCoreTests/NavigationTests.swift`:
  - arama kuralı;
  - `reveal`;
  - merkez listesi ve XMind'daki sayfa sırası;
  - `Minimap`'in geometrisi ve renkleri.

### T13. Dışa verme

- **Arayüz:** PNG ve PDF, haritanın tamamı ya da seçili bir kısmı.
- `EVAL test=e2e: dışa verilen PDF'ten çıkarılan metin, dışa verilen node'ların
  metinlerini içeriyor`

#### Yapılan (2026-12-06)

- Kararlar `docs/kararlar.md`'de, "İlk sürümdeki ek özellikler" altında.
- Seçili kısım `Canvas.part(from:)`. Erişim tuvalde çizilen yapı link'leri
  üstünden hesaplanır, haritadaki bütün yapı link'leri üstünden değil. Yoksa
  gizli bir node'un ötesindeki, başka bir yoldan görünen bir node, kısma
  link'siz bir ada olarak girerdi.
- `CanvasExport` PDF'i ve PNG'yi üretir. Tuvalin katman ağacını
  (`CanvasLayer`) gezer ve her katmanı Core Graphics'e kendisi çizer.
  Neyin hangi sırayla çizileceği böylece tek yerde kalıyor:
  `CanvasLayer.update(to:)`. Bilmediği türde bir katman görürse durur.
- `CALayer.render(in:)` kullanılmadı. 2026-12-06'da denendi, PDF'ten metin
  çıkmadı.
- Ölçüm, en büyük arşiv haritası, 1838 node, `swift test`'in debug
  build'i (`ExportCostTests`, 2026-12-06):
  - PNG 16384 × 15259 piksel, 21053 KiB. Üretmek iki koşuda 4,2 ve 3,5
    saniye sürdü.
  - PDF 14400 × 13411 nokta, 672 KiB. Üretmek 0,5 ve 0,4 saniye sürdü.
  - `/usr/bin/time -l` en büyük bellek tepesini 2,0 GB yazdı. Bu,
    `swift test`'in altındaki en büyük process'in tepesi. Hangi process
    olduğu ve dışa vermenin kendi payı ayrıca ölçülmedi. Test PNG'yi bir
    kez de kendisi açıyor. Bitmap'in kendisi 16384 × 15259 × 4 byte,
    1.000.013.824 byte.
- Resimli bir node, marker'lar, merkez başlığı ve kesikli bir ilişki link'i
  olan bir harita ile fixture-03 PNG olarak dışa verilip resme bakıldı
  (2026-12-06). Resim doğru yönde, hepsi yerinde.

#### Bilinen eksikler

- Dışa verme ana thread'de koşuyor. En büyük haritada pencere PNG için
  birkaç saniye cevap vermiyor.
- Seçilen format bir sonraki dışa vermede hatırlanmıyor.
- Bellek yetmeyince gösterilen hata (`CanvasExport.NotEnoughMemory`) hiç
  denenmedi. Bitmap'i açamamayı ya da PNG'yi yazamamayı tetikleyen bir test
  yok. Hatanın pencereye sheet olarak gelişi de denenmedi.

#### Testler

- `EVAL test=MindyUITests/ExportTests.swift`.
  `testExportingTheMapAsAPDFWritesEveryNodesTitleAsText`'te File > Export…
  ile PDF yazılıyor. PDFKit'in dosyadan çıkardığı metin bütün node
  başlıklarını içeriyor.
- Aynı dosyadaki öteki testler:
  - sadece seçili kısmın dışa verilmesi;
  - XMind'dan açılmış, henüz kaydedilmemiş haritanın XMind dosyasının
    yanına dışa verilmesi;
  - PNG'nin PDF sayfasının her noktası için 2 piksel olması;
  - seçim yokken kutunun, node yokken Export…'un kapalı olması.
- `MindyCore/Tests/MindyCoreTests/ExportTests.swift`:
  - PDF'teki metin ve katlamanın gizlediği node'un olmaması;
  - seçili kısım;
  - PNG ve PDF boyutları ve sınırları;
  - PNG'deki renklerin yeri: arka plan, node'lar, link'ler, rozetten sonra
    çizilen ok ucu. PDF'te de arka planın ve node'ların yeri. PDF'ten
    çıkarılan metin, sayfa ters çizilse de aynı çıkıyor;
  - seçimin çizilmemesi, bilinmeyen katmanda durmak;
  - link'lerin Core Animation'ın çizdiği gibi çizilmesi: kalın bir yapı
    link'i, kesikli ve noktalı birer ilişki link'i. Beklenen resmi Core
    Animation'ın kendisi (`render(in:)`) çiziyor, dışa verme kodu değil.
- `NodeFaceTests`'te kutu şekillerinin, kenarlığın, katlama rozetinin ve web
  adresi ikonunun pikselleri.

### T14. Araç çubuğu ve zoom

- **Arayüz:** Pencerenin araç çubuğu, ve View menüsünde zoom komutları.
- `EVAL test=e2e: araç çubuğundan eklenen node'lar ve link kaydedilen dosyada,
  ve zoom komutları tuvaldeki bir node'un ekrandaki boyunu elle yazılmış
  oranla değiştiriyor`

#### Plan (2026-12-07)

- Kararlar `docs/kararlar.md`'de, "İlk sürümdeki ek özellikler" altında.
- İlk adım bir deneme: sadece iki panel butonu olan bir araç çubuğu. Bütün
  UI suite onunla koşar, ve Mindy penceresinin ekran görüntüsüne bakılır.
  Her UI testi bu pencereyi açıyor, ve aşağıdaki "doğrulanmadı" maddelerinin
  çoğu ancak çalıştırınca görülüyor.
- Araç çubuğunun delegate'i `Mindy/WindowToolbar.swift`'te. `NSToolbar`
  butonları kimliklerine göre bir delegate'ten ister. Buton listesi
  `MindMapDocument`'ı büyütmesin diye ayrı dosyada.
- `CanvasView`'a Tab'ın ve Enter'ın yaptığını yapan iki action eklenir.
  Başlık yazılırken de çalışırlar. `insertTab:` ve `insertNewline:`
  kullanılmaz: odak özellik panelindeyken bunlar panelin yazı alanlarına
  gider.
- Node'la ilgili butonların target'ı tuvalin kendisi. Böylece odak özellik
  panelindeyken de çalışırlar. Menü ve araç çubuğu aynı geçerlilik
  kurallarını kullanır.
- Marker butonu, Map > Marker'ı kuran kodun ürettiği ayrı bir menüyü
  gösterir.
- Zoom komutları `MindMapDocument`'ta. Böylece odak nerede olursa olsun
  çalışırlar. Zoom to Fit, açılıştaki yerleştirmenin fonksiyonunu çağırır.
- Map menüsüne node ekleme komutu eklenmez. Bu istenmedi, ve Tab ile Enter
  zaten var.
- Kaydedilen araç çubuğu düzeni UI testlerini etkilemesin. Testler bunu bir
  launch argümanıyla kapatır. Hangi yolla kapatılacağı denemeden sonra
  seçilir.

#### Denemenin sonucu (2026-12-07)

- Panel butonları ancak pencerede `.fullSizeContentView` varken panellerin
  üstünde duruyor. Yoksa başlık bir satırda, butonlar altında ikinci bir
  satırda duruyor, ve kenar çubuğu butonu tuvalin üstüne düşüyor. Mindy
  penceresinin ekran görüntüsüyle bakıldı.
- `.fullSizeContentView` ile tuval araç çubuğunun altına da uzanıyordu.
  Açılıştaki yerleştirme, mini harita ve bir node'u ortaya getirmek, clip
  view'ın sınırlarını görünen alan sayıyor. Tuvalin scroll view'ı artık düz
  bir view'ın içinde, ve o view'ın safe area'sına bağlı. Böylece araç
  çubuğunun altında başlıyor. Bu düzeltme o kodun hiçbirini değiştirmedi.
  Açılıştaki yerleştirmenin kodu daha sonra, aynı task'ta değişti
  (`centerMap()`).
- Denemede harita görünen alanın ortasında değil, aşağıda açılıyordu, ve bu
  araç çubuğuna bağlanmıştı. Safe area bağı bunu düzeltmedi
  ("Çalıştırınca görülenler", küçük harita maddesi).

#### Çalıştırınca görülenler (2026-12-07)

- Bütün UI testleri app'i `MindyUITests/Launch.swift`'teki tek bir
  yardımcıyla açar. Araç çubuğu orada `-MindyToolbar MindyUITests` adını
  alır. Kaydetmeyi de `-MindyToolbarDoesNotSave YES` ile kapatır. Display
  mode testi kaydetmeyi kapatmaz. Böylece kullanıcının açılışıyla aynı kod
  yolundan geçer, sadece araç çubuğunun adı farklı: "MindyUITestsSaved".
  Bu adla bir kaydı app'in ayarlarında bırakır. Kullanıcının araç çubuğu
  "Mindy" adıyla kaydediliyor. `tools/test_ui_launch.py`, app'i bu
  yardımcının dışından `launch()`, `open(_:)`, `activate()` ya da kendi
  launch argümanlarıyla açan bir UI testi olunca kırmızı olur.
- Kaydetme önce tersine kuruluydu: sadece adı verilmeyen araç çubuğu ve
  `-MindyToolbarSaves YES` alan test kaydediyordu. Kullanıcının geçtiği
  "ad verilmedi" yolu hiçbir testte çalışmıyordu (ikinci review).
- İlk review'a kadar sadece `ToolbarTests` bu adı veriyordu. 2026-12-07
  20:09'daki bütün UI suite koşusunda öteki sekiz test dosyası app'i "Mindy"
  adıyla ve kaydetme açıkken açtı. App'in ayarlarında bir "NSToolbar
  Configuration Mindy" kaydı vardı. İçinde sadece görünüm ayarları vardı
  (Icon Only), buton listesi yoktu. Kullanıcının kararıyla 2026-12-08'de
  silindi. Ama bu kayıt bir test kalıntısı değil: Homebrew'la kurulan Mindy
  adsız açılınca aynı içerikle yeniden yazdı. Yani Mindy her normal
  açılışta bu kaydı yazıyor.
- İlk koşuda iki test Export butonunu bulamadı. Sebebi şu: o koşuda display
  mode verilmemişti, ve butonlar etiketleriyle çiziliyordu. Pencerenin
  açılış eninde Export sığmıyor ve taşma menüsüne (») düşüyor. Bunu iki
  şey gösterdi. İlk denemenin yazdırdığı araç çubuğunda Export yoktu, onun
  yerine "more toolbar items" vardı. "Icon and Text" seçilen bir koşuda da
  Export görünmüyordu. Icon Only'de Export sığıyor. Kullanıcı "Icon and
  Text"i seçerse, açılış eninde Export'a taşma menüsünden ulaşılır.
- XCUITest butonları etiketleriyle buluyor: "Add Node", "Add Sibling",
  "Draw Link", "Insert Image", "Export". Panel butonlarının adı "Sidebar"
  ve "Inspector". Marker bir menü butonu. Zoom grubunun iki butonu "Zoom
  Out" ve "Zoom In".
- Tuval `NSToolbarItemValidation`'ı açıkça üstlenmeden
  `validateToolbarItem` hiç çağrılmadı, ve butonlar seçim yokken de açıktı.
- "Flag" menüsü hem menü çubuğunda hem araç çubuğunun Marker menüsünde
  var. Test, Marker menüsünü araç çubuğundaki butonun altında arar.
- Başlık yazılırken basılan bir buton için ayrıca bir şey gerekmiyor. Yeni
  node'un başlığını yazmaya başlamak, önceki yazmayı zaten bitiriyor.
- Not yazılırken araç çubuğundaki Draw Link'e basılınca link çizilmiyordu.
  Notu node'a yazmak haritayı yeniden gösteriyor, ve `CanvasView.show(_:)`
  süren link çizmeyi bitiriyor. Draw Link butonu artık önce notu yazıyor,
  sonra çizmeye başlıyor. Hatayı
  `testWhileANoteIsBeingTypedTheNodeButtonsActOnTheCanvas` buldu.
- Scroll view safe area'ya değil de kabın üst kenarına bağlanınca, kap hiç
  yokmuş gibi davrandı. Zoom to Fit tuvalden çok uzun bir haritanın en üst
  node'unu araç çubuğunun arkasına koydu. Ölçümde araç çubuğu y=436'da
  bitiyordu. Node 391'deydi, safe area bağıyla 442'de.
- Küçük bir harita görünen alanın ortasında açılmıyordu. 2026-12-07'de iki
  node'lu bir harita ortadan 139 nokta aşağıda ve 61 nokta sağda açıldı.
  2026-12-08'de app'in içinden ölçüldü:
  - Açılıştaki Fit çalışırken clip zaten son boyundaydı: 684×668. Yani
    sorun pencerenin düzeninin zamanlaması değildi.
  - Belge (`CanvasView`) 912×668'di. Fit clip'i belgede (289, 139)'a
    götürmek istedi. Belge buna yer bırakmadığı için clip (228, 0)'da kaldı.
  - Zoom to Fit de aynı sebeple ortalayamadı. O anda belge clip kadardı.
  - Belge sadece haritayı ve son büyüdüğü anda ekranda olanı kapsıyor
    (`CanvasView.fitFrame()`). Fit artık haritayı `CanvasView.centerMap()`
    ile ortalıyor. Bu metot önce belgeyi ortalayacağı alanı kapsayacak
    kadar büyütüyor, kaydırıyor, sonra belgeyi ekranda olana göre yeniden
    kırpıyor.
  - Kırpma adımı ilk sürümde yoktu. Boş ya da küçük bir haritada belge
    görünen alandan büyük kalıyordu, ve harita boş alana doğru
    kaydırılabiliyordu.
  - O sürümle 2026-12-08'de koşulan bütün suite'te EditingTests'in altı
    testi düştü. Altısı da boş bir haritada tuvalin (0.3, 0.5) noktasına
    çift tıklıyor, ve sonra hiç node bulamıyor. Aynı koşuda geçen editing
    testleri (0.5, 0.5)'e tıklıyor. Tıklamanın nereye düştüğü ölçülmedi.
  - T14'ten önce kaymanın ne kadar olduğu ölçülmedi.
- Açılıştaki yerleştirme ile Zoom to Fit aynı uzun haritada birkaç nokta
  farklıydı. Açılışta node'lar yaklaşık %3 büyük çizildi, ve en üst node
  araç çubuğunun 1,7 nokta arkasındaydı. Sebebi kaydırma çubuklarının
  stiliydi. Açılışta stil overlay'di ve içerik 684×668'di. Zoom to Fit'te
  stil legacy'ydi, ve içerik 667×651'e inmişti. Bu Mac'in ayarı "fareye ya
  da trackpad'e göre". Mac boştayken okunan stil overlay. Stilin test
  sırasında neden değiştiği doğrulanmadı. XCUITest'in fare olayları
  olabilir. UI testleri artık app'i `-AppleShowScrollBars Always` ile
  açıyor, böylece stil test ortasında değişmiyor.
- Zoom grubunun aksiyonu gruptayken AppKit grubu tek parça olarak
  doğruluyordu (validation): "Zoom". Bir butonu kapatmanın yolu yoktu.
  Aksiyonlar artık iki butonda: Zoom Out `zoomOut(_:)`, Zoom In
  `zoomIn(_:)`. AppKit o zaman ikisini ayrı ayrı doğruluyor, menüdeki
  komutlarla aynı kodla. 2026-12-08'de ekran dışı bir pencerede denendi:
  doğrulamanın reddettiği butonun segmenti kapandı, ve segmentler kendi
  butonlarının aksiyonunu gönderdi.
- Bu yoldan önce iki yol denendi, ikisi de olmadı:
  - Grubun bir alt sınıfı. Grubu kuran fabrika metodu
    (`images:selectionMode:labels:`) alt sınıfta çağrılınca da düz
    `NSToolbarItemGroup` döndürüyor. Alt sınıfın alanına yazmak app'i her
    açılışta çökertti. Alt sınıfı kendi init'iyle kurunca ekran dışı
    pencerede bir `NSSegmentedControl` bulunamadı.
  - Grup doğrulanırken iki butonu açıp kapatmak. Doğrulama grup için
    `true` döndürünce AppKit iki segmenti de yeniden açtı.
- XCUITest'te bir araç çubuğu butonunu Cmd ile sürüklemek onu araç
  çubuğundan çıkarmadı (2026-12-08). Buton düzeninin kaydedildiğini
  kullanıcı elle deniyor.
- ⌘+ ve ⌘− zoom'a hiç ulaşmıyordu. AppKit'in font menüsünden alınan Larger
  ve Smaller bu iki kısayolla geliyor. Menü çubuğunda Format View'dan önce
  olduğu için tuşu Format alıyordu, öğe kapalıyken bile. Bunu son review'ün
  reviewer'ı ekran dışı bir menüyle gösterdi. Larger ve Smaller'ın kısayolu
  artık yok (`docs/kararlar.md`). Aynı ekran dışı menüde ⌘+ Zoom In'e, ⌘−
  Zoom Out'a ulaştı. ABD düzenindeki gibi Shift'siz ⌘= ise hiçbir öğeye
  ulaşmadı. Bu deneme ⌘+'yı ABD düzenindeki tuşla (keyCode 24) gönderdi.
  Bu Mac'in Turkish Q düzeninde o tuş "−" yazıyor, yani deneme bu
  klavyede basılan tuşu modellemiyor.
- Bu düzeltmeden sonra bu Mac'te `typeKey` ile ⌘− zoom'u küçülttü, ⌘+ ise
  büyütmedi (2026-12-08). Klavye düzeni Turkish Q, ve bu düzende "+"
  Shift+4 ile ya da sayı tuş takımıyla yazılıyor. Ekran görüntüsü
  kısayolları bu Mac'te kapalı. `typeKey`'in ⌘+ için hangi olayı gönderdiği
  incelenmedi. Test ⌘− ve ⌘0'ı deniyor.
- Başlık yazılırken yapılan zoom, editörü node'unun üstünden kaydırıyordu.
  Ölçülen bir durumda Actual Size'dan sonra aradaki fark yaklaşık 300
  noktaydı. Tuvalin görünen alanı değişince `fitFrame` view'ın origin'ini
  kaydırıyor, ama editör eski origin'e göre yerleşmiş kalıyordu. Bu T14'ten
  önce de trackpad'le zoom'da vardı; T14 menüyü, araç çubuğunu ve
  kısayolları ekledi. Son review'ün reviewer'ı bunu okuyarak buldu.
  `fitFrame` artık editörü yeniden yerleştiriyor.

- UI testleri iki kez başka app'lerin pencerelerine takıldı. Birinde ekranı
  kaplayan bir pencere vardı, ötekinde test penceresinin üstünde duran bir
  yüzen pencere. XCUITest bunları log'da "interrupting element" diye
  yazıyor. O koşularda düşen testler, bu pencerelerin altında kalan bir
  node'a tıklayan testlerdi.

#### Elle denenenler (2026-12-09)

Kullanıcı bunları elle denedi:

- ⌘+ zoom'u büyüttü. XCUITest'te `typeKey` ile üç yol denenmişti: ⌘+,
  Shift'li ⌘+ ve ⌘⇧4. Üçü de zoom'u değiştirmemişti (2026-12-08). Yani ⌘+'yı
  koruyan bir test yok; elle denemeden sonra bir şey değişirse bunu hiçbir
  test söylemez.
- Customize Toolbar ile değiştirilen buton düzeni, app kapanıp açılınca
  kaldı.
- `Credits.html` About penceresinde göründü. O sırada dosyada sadece
  ZIPFoundation'ın lisansı vardı.

#### Doğrulanmadı

- About Mindy penceresinde `Info.plist`'teki telif satırının ve Mindy'nin
  kendi bilgisinin göründüğü, açık ve koyu modda. İkisi elle denemeden sonra
  eklendi.

#### Bu task'ta seçilen varsayılanlar

Kullanıcı bunları seçmedi:

- Butonların adları "Add Node" ve "Add Sibling". GLOSSARY "parent-child"
  kelimesini yasaklıyor.
- Zoom In ve Zoom Out her adımda 1,25 kat büyütür ya da küçültür. Sınırlar
  tuvalin bugünkü sınırları.
- Zoom to Fit haritayı gerçek boyundan büyük göstermez, açılıştaki gibi.

#### Kabul kriterleri

- Araç çubuğundaki her buton, menüdeki ya da klavyedeki karşılığının
  yaptığını yapar. Karşılığının kapalı olduğu yerde o da kapalı.
- Odak özellik panelindeyken araç çubuğundan node eklemek, yazılmakta olan
  notu kendi node'unda bırakır.
- Zoom komutları, tuvaldeki bir node'un ekrandaki boyunu elle yazılmış bir
  oranla değiştirir. Actual Size'da node gerçek boyunda.
- Panel butonları kenar çubuğunu ve özellik panelini açıp kapar.
- Araç çubuğunun sağ tık menüsünde "Customize Toolbar…" var. Buton
  düzenini değiştirmeyi deneyen bir test yok, çünkü XCUITest'te Cmd ile
  sürüklemek butonu çıkarmadı.
- Harita açılışta görünen alana sığdırılmış ve ortalanmış gelir. Zoom to
  Fit açılıştaki yerleştirmeyi değiştirmez.
- Zoom In ve Zoom Out zoom'un sınırına gelince kapanır, menüde de araç
  çubuğunda da.

#### Testler

- `EVAL test=MindyUITests/ToolbarTests.swift`.
  `testToolbarButtonsAddNodesAndALinkAsTheKeysDo`'da araç çubuğuyla bir
  node, bir kardeş node ve bir ilişki link'i ekleniyor. Kardeş node'un
  butonuna, ilk node'un başlığı yazılırken basılıyor. Kaydedilen dosyada iki
  yapı link'i ve bir ilişki link'i var.
- `testZoomCommandsScaleTheCanvas`: View menüsündeki dört komut ve araç
  çubuğunun iki zoom butonu. Node'un ekrandaki eni her adımda elle yazılmış
  oranla karşılaştırılıyor.
- `testOnALargeMapZoomKeepsTheMiddleWhereItIs`: tuvalden altı kat geniş ve
  yüksek bir harita. Zoom to Fit, Actual Size'ın yarısından küçük
  gösteriyor. Zoom In'de yerinde kalan nokta iki ölçümden hesaplanıyor, ve
  hem yatayda hem dikeyde tuvalin ortasına düşüyor.
- `testTheChosenDisplayModeIsKeptAcrossLaunches`: sağ tık menüsünden seçilen
  "Icon and Text" ve "Icon Only", app kapanıp açılınca da kalıyor. Bu test
  kaydetmeyi kullanıcının açılışındaki kodla çalıştırıyor.
- `testASmallMapOpensInTheMiddleOfTheCanvas` ve
  `testATallMapOpensFittedBelowTheToolbar`: açılıştaki yerleştirme. İkisinde
  de Zoom to Fit node'ları yerinden oynatmıyor.
- `testZoomStopsAtEachEndOfItsRange`: zoom'un iki sınırında da o yöndeki
  komut menüde ve araç çubuğunda kapalı, öteki açık.
- `testZoomShortcuts`: ⌘− ve ⌘0, node'un ekrandaki eniyle.
- `testTheTitleEditorStaysOnItsNodeWhileZooming`: başlık yazılırken ⌘−, ⌘0
  ve araç çubuğundaki Zoom Out. Her adımda node'un eni gerçekten değişiyor,
  ve editörün ortası node'un içinde.
- Aynı dosyadaki öteki testler:
  - odak not alanındayken Add Node, Add Sibling ve Draw Link'in tuvalde
    çalışması, ve her notun kendi node'unda kalması;
  - Marker menüsünden seçilen marker'ın, odak özellik panelindeyken de
    kaydedilmesi;
  - node butonlarının sadece tam bir node seçiliyken açık olması, node
    yokken Export'un kapalı olması;
  - Export'un ve odak not alanındayken Insert Image'ın panellerini açması;
  - panel butonlarının kenar çubuğunu ve özellik panelini açıp kapaması;
  - sağ tık menüsünde "Customize Toolbar…" olması.

## İkinci tur (2026-12-09)

Kararlar `docs/kararlar.md`'de, "İkinci turun özellikleri" altında. Sıra:
önce fareyle ilgili iki task (aynı mouse handler'larına dokunuyorlar), sonra
renkle ilgili iki task (aynı renkleri çiziyorlar), en son kısayollar.

Varsayım denetimi 2026-12-09'da koştu: 21 iddia koda karşı kontrol edildi,
biri yanlıştı ve düzeltildi (özellik paneli `looks()`'u değil `canvas.looks`'u
okuyor). Esc'in sürükleme sırasında tuvale ulaştığı, ve görünüşün bir launch
argümanıyla sabitlenebildiği burada doğrulanamadı; çalıştırınca görülecek.

Her task'ın mantığı `MindyCore`'da durur, böylece mutant'ları `swift test`
ile koşar. Her task'ta tek bir ince UI eval olur, çünkü her UI mutant'ı Mac'in
boşta olmasını bekliyor. Review bir kez, T19'dan sonra koşar.

### T15. Seçim dikdörtgeni

- **Arayüz:** `Canvas.nodes(in:)`: bir dikdörtgenin değdiği, ekranda görünen
  node'lar. `CanvasLayer.selectionRectangle`: çizilen dikdörtgen, yoksa nil.
- `EVAL test=e2e: boş tuvalde iki node'un üstünden sürüklenen dikdörtgen
  ikisini de seçiyor, Shift'le sürüklenen dikdörtgen seçime ekliyor`
- `mouseDown` boş tuvalde bugün seçimi temizliyor ve `drag` nil kalıyor.
  Sürükleme eşiği (`dragThreshold`) geçilmeden bırakılırsa bu davranış
  aynen kalır. Boş tuvale çift tıklayıp serbest node açmak da kalır; editing
  testleri onunla başlıyor.
- Dikdörtgen sürüklenirken seçim canlı değişir. Shift'le başlayan
  dikdörtgenin seçimi, başladığı andaki seçim artı dikdörtgenin değdikleri.
- Esc dikdörtgeni iptal eder, seçim başladığı andaki haline döner.
- Dikdörtgen tuvalin kenarına gelince tuval kayar (`autoscroll(with:)`).

- İlk adım bir deneme: Shift basılıyken `click(forDuration:thenDragTo:)`
  bu Mac'te app'e Shift'li bir sürükleme gönderiyor mu? Göndermiyorsa
  EVAL'in Shift kısmı elle denenir.

Kabul kriterleri:

- `nodes(in:)` katlamanın gizlediği node'ları döndürmez, ve kutusuna kısmen
  değen node'u döndürür.
- Hareketsiz tıklama bugünkü testlerin hepsinde aynen davranır (bütün UI
  suite).

### T16. Canlı sürükleme ve birden çok node'u sürüklemek

- **Arayüz:** `Canvas.drop(_:offset:at:)`: sürüklenen node'lar, sürüklemenin
  başladığı yerden uzaklık ve farenin yeri verilince, bırakılsa haritanın ne
  olacağını ve komutun adını ("Reorder" ya da "Move") döndürür. Önizleme de
  bırakma da bu fonksiyonu, sürüklemenin başladığı andaki tuvalde çağırır.
- `edit(_:)` haritayı `canvas.map`'ten alıyor ve değişmeyen haritayı
  kaydetmiyor. Sürüklerken `canvas` önizleme olduğu için, bırakınca önce
  başlangıçtaki tuvale dönülür, sonra `edit(_:)` çağrılır.
- `EVAL test=model: drop(_:offset:at:)'in döndürdüğü harita, bugünkü
  mouseUp'ın yaptığı reorder ve pin'le aynı; birden çok node'da her
  taşınan node aynı miktar gidiyor`
- `EVAL test=e2e: seçili iki node'dan birini sürüklemek ikisini de taşıyor,
  tek geri alma ikisini de geri getiriyor`
- Sıra çizgisi ve bırakılan yer, sürükleme başladığı andaki tuvalden
  hesaplanır, gösterilen önizlemeden değil. Önizleme kardeşleri kaydırdığı
  için, gösterilenden hesaplamak çizgiyi her harekette yer değiştirtir.
- Önizleme `show(_:)`'tan geçmez, çünkü o sürüklemeyi bitiriyor. Geri alma
  adımı da eklemez. Bırakınca `edit(_:)` tek adım ekler. Esc tuvali
  sürüklemenin başladığı andaki haritaya döndürür.
- Hangi node'lar taşınır:
  - Tek node sürüklenince bugünkü gibi: sıra çizgisi varsa reorder, yoksa pin.
  - Seçili bir node sürüklenince seçimin hepsi gelir. Yeri yerleşimden gelen
    ve yapı link'leriyle yukarı çıkınca, araya sabit bir node girmeden seçili
    başka bir node'a varılan node kendi başına taşınmaz; altında durduğu
    node'la gelir. Öteki her seçili node bırakıldığı yere sabitlenir
    (`pin(_:at:)`). Sabit bir node'un yeri mutlak olduğu için, seçili sabit
    bir alt node da kendi başına taşınır.
  - Birden çok node taşınırken sıra çizgisi çıkmaz.
- Seçili bir node'a düz tıklamak bugün seçimi o node'a indiriyor. Bu,
  mouseDown'dan mouseUp'a kayar: sürüklemeden bırakılırsa seçim o node'a
  iner, sürüklenirse seçim kalır. Finder böyle davranıyor.
- `content.dragged` (sadece sürüklenen node'un kaydırılması) kaldırılır;
  önizleme bütün tuvali yeniden kurar.
- Maliyet, `DragPreviewCostTests` (2026-12-09). En büyük haritada (1838
  node) en çok node'u olan merkezin en çok node'u olan ana node'u
  sürükleniyor. Her koşu 21 adımı ölçüyor, ikişer koşu:
  - debug build'de pin önizlemesinin ortancası 38 ve 39 ms, reorder'ınki 41
    ve 39 ms.
  - release build'de (`swift test -c release -Xswiftc -enable-testing`)
    pin'in ortancası 10 ve 9 ms, reorder'ınki 10 ve 10 ms. En yavaş adım
    12 ms.
  - İlk ölçümde test merkezi `nodes`'un sırasına göre seçiyordu, ve bu sıra
    her koşuda değişiyor. O koşular release'te 12–19 ms ortanca, 33–44 ms en
    yavaş vermişti. Kullanıcıya bu rakamlar söylendi ve kullanıcı canlı
    önizlemeyle devam etmeyi seçti.
  - Önizleme her mouseDragged'da kurulur. macOS aradaki hareketleri
    birleştirdiği için gecikme birikmez.
- Önizlemede sıra çizgisi çizilmez. Kardeşlerin açtığı boşluk, node'un
  nereye gireceğini zaten gösteriyor, ve çizgi başlangıçtaki tuvalden
  hesaplandığı için kaymış kardeşlerin arasında yanlış yerde dururdu.
  Boşluğa nişan almanın rahat olup olmadığı elle denenir.
- Önizleme tuvali büyütebilir; bırakmadan önce bu hiç olmuyordu.
  `fitFrame` büyürken scroll'u kaydırarak görüneni yerinde tutuyor, yani
  farenin altındaki tuval noktası değişmemeli. Sola ve yukarı büyürken elle
  denenir.
- Birden çok node'da her node için bir `pin(_:at:)` çağrılıyor, ve her biri
  `unbalancedMaps()` ile `keepSides` koşuyor. `DragPreviewCostTests`'te 20
  ana node'luk önizleme release build'de iki koşuda 9,8 ms ortanca, en
  yavaşı 10,6 ms ölçüldü (2026-12-09); tek node'unkiyle aynı.
- Ölçülen 9–10 ms pencere olmadan, sadece komut, tuval ve katman
  güncellemesi. Elle deneme release build'le yapılır, çünkü debug'da adım
  38 ms.
- macOS'un aradaki fare hareketlerini birleştirdiği doğrulanmadı.
- Canlı kısım UI testinde görülemiyor: bu Mac'te çalışan tek sürükleme
  çağrısı (`click(forDuration:thenDragTo:)`) basıp, sürükleyip, bırakıyor,
  ve test arada bir şey okuyamıyor. Canlı kısım elle denenir. Bunu
  değiştirecek bir yol bulunursa (ör. basılıyken frame okumak) önce denenir.

Kabul kriterleri:

- Önizlemenin son hali ile bırakınca kaydedilen harita aynı (model testi).
- Bir node'u kardeşlerinin arasına sürükleyip bırakmak bugünkü gibi reorder
  yapıyor (mevcut UI testleri).
- Elle: sürüklerken node'un altındakiler ve link'ler canlı geliyor, sıra
  çizgisindeyken kardeşler yer açıyor, Esc her şeyi geri koyuyor.

### T17. Ana node'ların palet rengi

- **Arayüz:** `MindMap.mainNodesUsePalette: Bool?`. nil bugünkü davranış:
  temanın paleti varsa renk paletten gelir. true: temanın paleti, yoksa
  `Theme.mindy`'nin paleti. false: temanın ana node rengi.
- Ayar haritanın kendi alanı, tema kopyasında değil. `StyleLibrary`'nin
  `changes(for:)` fonksiyonu temaları bütün olarak karşılaştırıyor; ayar
  temada dursaydı, kütüphanedeki tema her açılışta "değişmiş" görünürdü.
- `colorFlow` sadece `.palette(index)` üretiyor, ve onu
  `MindMap+Looks.swift`'te `color(_:in:)` node'un temasına göre çözüyor
  (2026-12-09'da `grep -rn "\.palette("` iki yer buldu). Mindy'nin paletine
  düşmek o çözümde olur.
- Özellik panelinde, Map bölümünde bir checkbox: "Color Main Nodes from
  Palette". Değiştirmek bir geri alma adımı. Ayar nil iken checkbox,
  haritanın varsayılan temasının paleti varsa işaretli görünür. Merkez
  node'lar farklı temalar seçmişse de buna bakılır.
- .mindy formatına isteğe bağlı bir alan eklenir. Alanı olmayan dosya nil
  okunur. XMind içe aktarma nil bırakır.
- `EVAL test=model: aynı harita üç değerde üç farklı renk akışı veriyor;
  alanı olmayan .mindy dosyası ve XMind fixture'ları bugünkü renkleri
  veriyor`
- `EVAL test=e2e: checkbox'ı açıp kaydetmek, yeniden açılan dosyada ana
  node'ları paletin renklerinde gösteriyor`

### T18. Koyu mod

- **Arayüz:** `RGBAColor.inDarkMode(over:)` ya da benzeri tek bir dönüşüm, ve
  `CanvasLayer`'ın görünüş parametresi. Adı yazıldığı turda "Kod isimleri"
  tablosuna girer.
- Dönüşüm `canvas.looks`'ta değil, çizimde olur. `CanvasExport` aynı tuvalden
  kuruluyor ve dışa verme açık kalıyor. Özellik paneli de `canvas.looks`'tan
  okuyor ve dosyadaki rengi gösteriyor.
- Kural:
  - Gri tonlar döner, canlı renkler kalır. Eşik bir knob.
  - Yazının rengi, üstünde durduğu renk dönüyorsa döner. Canlı bir dolgunun
    üstündeki beyaz yazı beyaz kalır.
  - Başlık editörü koyu modda dönüşmüş renkleri gösterir. `editedRuns` bir
    run'ın rengini editörün rengiyle karşılaştırıp, eşitse "kendi rengi yok"
    sayıyor. Koyu modda karşılaştırma ekranda gösterilen renklerle yapılır,
    ve kendi rengi olan run'ın rengi, editör doldurulurken tutulan bir
    tabloyla dosyadaki rengine çevrilir. NSColor'dan geçen float renk aynen
    geri gelmeyebilir, o yüzden ters dönüşüm hesaplanmaz.
  - Bir gri, açıklığı L ise 0,12 + 0,8 × (1 − L) açıklığa döner. Beyaz 0,12
    griye (tam siyaha değil), siyah 0,92 griye döner. Knob'lar
    `DarkMode.darkest` ve `DarkMode.lightest`; gri eşiği
    `DarkMode.grayChroma`.
  - Sadece tuvali açık gri ya da beyaz olan harita döner
    (`DarkMode.turns(canvas:)`). Bu kural ölçümden sonra eklendi, aşağıda.
- Dönüşmesi gereken yerler, 2026-12-09'daki grep'le
  (`grep -n "NSColor(\|CGColor(\|\.white\|\.black"`):
  - `CanvasLayer`: node, link, katlama rozeti, merkez başlığı.
  - `CanvasView`: `updateLayer`, `showBackground`, ve editörün yazı ve
    imleç renkleri.
  - `MinimapView` (`SidebarViewController.swift`): arka plan ve kutular.
  - `NodeMeasurer`'ın varsayılan siyah çizgisi.
  - Başlığın run'larının renkleri (`TextFormat`). Grep sadece sabit renkleri
    buldu; bunlar haritadan geliyor.
  - Seçim rengi ve marker'ların mürekkebi dönmez.
- macOS'un görünüşü değişince (`viewDidChangeEffectiveAppearance`) tuval ve
  mini harita yeniden çizilir. Önbellekteki yazı resimleri de yeniden
  çizilir; bu elle ve testle doğrulanır.
- UI testleri görünüşü `Launch.swift`'te sabitler. Bir sistem varsayılanına
  güvenilmez: app'in kendi argümanı (`-MindyAppearance`) `NSApp.appearance`'ı
  ayarlar, `-MindyLibrary` gibi. Çalıştığı koşarak doğrulanır.
- UI testinde tuvalin rengini okumanın bir örneği yok. Tuval elementinin
  `screenshot()`'ından bir piksel okunur; önce denenir.
- Eşiğin değeri `kararlar.md`'ye yazılmadan önce ölçülür: arşivdeki
  temalarda, dönüşümden sonra yazısıyla arka planı arasındaki kontrastı
  düşen çiftler sayılır. Aranan durum, dönen bir arka planın üstündeki koyu
  ve canlı yazı.
- Ölçüm (2026-12-09, `DarkModeArchiveTests`, yeni formatlı 104 harita). Yazı
  3, link 1,5 kontrastı ışıkta geçip koyuda geçemiyorsa sayıldı:
  - İlk kuralla, her harita dönerken: 29.589 yazının 4'ü, 29.175 link'in
    8.682'si. En sık 12 renk çifti 8.648 link'i kapsıyor, ve hepsinin tuvali
    koyu gri (en çok #333333): koyu gri tuval açık griye dönüyordu. Kalan 34
    link'in tuvaline bakılmadı.
  - `turns(canvas:)` eklendikten sonra: 104 haritanın 60'ı dönüyor, onlarda
    12.089 yazının ve 11.901 link'in hiçbiri kaybolmuyor. Dönen haritalarda
    dönüşüm iki koşuda aynı, yani ilk koşuda kaybolanların hepsi dönmeyen 44
    haritadaydı. Bu 44 harita koyu modda olduğu gibi çiziliyor.
  - Kapı tek yerde: `CanvasLayer.drawsDark`. Tuvalin arka planı, başlık
    editörü ve mini harita onu okuyor.
- `EVAL test=model: dönüşüm gri tonları döndürüyor, canlıları bırakıyor;
  yazı, üstünde durduğu renk dönünce dönüyor; koyu tuvalli harita olduğu
  gibi kalıyor; editör dosyadaki rengi geri okuyor (DarkModeTests)`
- `EVAL test=e2e: görünüşü koyu sabitlenmiş app'te tuvalin arka planı koyu,
  açıkta açık`

### T19. Değiştirilebilir kısayollar

- **Arayüz:** `MindyCore`'da kısayol tablosu: her komutun kimliği, varsayılan
  kısayolu ve kullanıcının verdiği kısayol. Çakışma kuralları da orada.
  Adları yazıldığı turda "Kod isimleri" tablosuna girer.
- Komutların listesi çalışan app'in menüsünden çıkarılır, elle yazılmaz:
  menüde action'ı olan her item (AppKit'in Format menüsündeki font
  item'ları dahil), ve tuval tuşları. Open Recent ve pencere listesi gibi
  kendiliğinden değişen item'lar hariç. `Mindy/`'nin unit test target'ı yok,
  ve kaynak taramak AppKit'in çalışırken eklediği item'ları görmez. O yüzden
  Settings tablosunu menü çubuğuyla karşılaştıran bir UI testi kümeyi
  pinler, bir taban testiyle (floor).
- Tuval tuşları `CanvasView.keyDown`'da `interpretKeyEvents`'e gidiyor, ve
  hem `CanvasView`'ın override'larında hem de başlık editörünün
  `doCommandBy` switch'inde ele alınıyor. Kullanıcının verdiği kısayol
  `keyDown`'da, `interpretKeyEvents`'ten önce eşlenir.
- Bir komutun kimliği action selector'ı. Aynı selector'ı paylaşan item'larda
  tag ya da represented object eklenir. Kimliklerin tekliğini tarama testi
  pinler.
- Esc değiştirilemez. Bunu kullanıcı seçmedi.
- Çakışma kuralları, bu session'da ölçülenleri taşır:
  - Aynı tuş iki komuta verilemez. Menüde önce gelen menü, kapalı olsa bile
    tuşu alıyor (T14).
  - ⌘ ya da ⌃ olmadan basılan yazı tuşu verilemez. Tuvalde yazı tuşu
    başlık yazmaya başlıyor. ⌥ ile basılan yazı tuşu da verilemez: Turkish
    Q'da ⌥ ile bazı tuşlar karakter yazıyor (⌥Q "@" yazıyor olabilir;
    denenir), ve o tuş menüye verilirse yazı alanlarında yazılamaz.
  - Tab, Return ve Delete tek başına sadece tuval komutlarına verilebilir.
    Bir menü item'ına verilirse her yazı alanından o tuşu alır.
  - Çakışma kontrolü çalışan menüyü okur, macOS'un eklediği item'lar dahil.
- Kayıt biçimi bir denemeyle seçilir: Turkish Q'da ⌘⇧4 ("+") ve ⌘= kaydedicide
  hangi karakteri ve modifier'ı veriyor. ⌘+ elle çalıştı (2026-12-09), yani
  NSMenuItem'ın karakter tabanlı eşleşmesi burada doğru çalışıyor.
- Deneme (2026-12-09). Her tuş için bir `CGEvent`'ten `NSEvent` yapıldı, ekrana
  gönderilmedi, `charactersIgnoringModifiers` okundu:
  - ⌘⇧4 "+", ⌘⇧0 "=" veriyor. Shift karakterin içinde. `Shortcut.key` bu
    karakter, ve Shift'i modifier'lardan düşürür.
  - ⌥ ve ⌃ karakteri değiştirmiyor: ⌥Q "q" veriyor, yazdığı karakter "@".
  - Delete U+007F, ⌦ U+F728, ⇧Tab U+0019, keypad Enter U+0003 veriyor.
    NSMenuItem ise Delete için 0x08, ⌦ için 0x7F istiyor (Apple'ın
    `keyEquivalent` dökümanı). Çeviri `Shortcut.menuKey`'de.
- Bir menü item'ının kimliği `identifier`'ına da yazılır. UI testi menü
  çubuğunu accessibility ile okur ve kimlikleri karşılaştırır, başlıkları
  değil: AppKit bazı başlıkları çalışırken değiştiriyor (Undo ‹işlem›, Hide
  Sidebar). Marker item'larının kimliği marker'ın id'sini taşır,
  `Marker.all`'daki sırasını değil.
- Accessibility, kimliği olmayan bir item'ı action'ının adıyla veriyor. Yani
  kimlik, item'ı Mindy'nin yaptığını göstermiyor. macOS açılışta 12 item
  ekliyor (2026-12-09): Open Recent, Close All, Quit and Keep Windows,
  AutoFill'in üç item'ı, Dictation, Emoji & Symbols, iki tab item'ı ve Enter
  Full Screen. Bunlar komut değil. Kısayolları sadece bir komuta verilmekten
  korunur. UI testi bunları `addedByMacOS` listesinde adıyla tutar.
- Varsayılanların birbirinden farklı olduğunu app açılırken bir kontrol
  yapar. İlk koşuda Copy ile Show Colors'ı yakaladı: AppKit'in Show Colors
  item'ı ⇧'i büyük harfle değil maskeyle veriyor ("c" ve ⌘⇧, 2026-12-09'da
  okundu). `Shortcut(menuKey:modifiers:)` bunu büyük harfe çevirir.
  Kontrol debug build'de `assert`'tür. Release build'de durmaz:
  `Shortcuts.firstKeepsEachDefault(_:)` sonraki komutun varsayılanını boşaltır
  (`docs/kararlar.md`, kullanıcı seçti).
- Açık kalan (NOTE): ⌘ ya da ⌥ ile ok tuşları ve Delete bir menü komutuna
  verilebiliyor. Verilirse yazı alanları satır ve kelime atlamayı kaybeder.
  Kullanıcıya sorulacak.
- Kısayollar `~/Library/Application Support/Mindy/Shortcuts.json`'da durur.
  UI testleri `Launch.swift`'te kendi dosyalarını verir, kütüphanede olduğu
  gibi. Böylece bir test kullanıcının kısayollarını değiştirmez, kullanıcının
  kısayolları da testi bozmaz.
- Settings penceresi (⌘,) app menüsünde. Bir tablo: komut ve kısayol.
  Kısayola tıklayınca kaydedici açılır. "Restore Default" ve "Restore All
  Defaults".
- Testlerde sadece `typeKey`'in bu Mac'te gönderebildiği tuşlar kullanılır:
  ⌘− ve ⌘0 evet, ⌘+ hayır, `i` hiç.
- `EVAL test=model: tablo çakışan ve yazı tuşu olan kısayolu reddediyor;
  kaydedilen dosya aynen geri okunuyor`
- `EVAL test=e2e: Zoom Out'a verilen yeni kısayol tuvali küçültüyor, eski
  ⌘− artık küçültmüyor, ve app yeniden açılınca yeni kısayol duruyor`
- `EVAL test=e2e: Add Node'a verilen yeni kısayol tuvalde ve başlık
  yazılırken node ekliyor, Tab artık eklemiyor (ShortcutTests)`

### İkinci turun review'u (2026-12-09)

- Review'ün istediği UI testleri yazıldı. Kullanıcı 2026-12-09'da bunları
  mutant'la kanıtlamamayı seçti, çünkü her UI mutant'ı bir build ve boş bir
  Mac istiyor.
- Şunların testi yok. Kullanıcı 2026-12-09'da bunlara elle bakılmasını
  seçti:
  - Sürüklerken canlı önizleme, ve sürükleme ya da seçim dikdörtgeni
    sırasında Esc. XCUITest sürüklemeyi tek bir çağrıda yapıyor, ortasında
    tuşa basamıyor.
  - App açıkken macOS'un görünümü koyu ya da açık moda geçince tuvalin
    değişmesi. Test bunu ancak Mac'in ayarını değiştirerek yapabilir.
  - Release build'de varsayılan kısayolu çakışan menü item'ının kısayolunun
    boşalması. Kuralı `aDefaultAnEarlierCommandAlsoHasIsLeftEmpty`
    pinliyor. App'teki bağlantısını hiçbir test görmüyor, çünkü debug
    build'de çakışma yok. Çakışan iki tuval komutuyla yapılan bir Release
    build açıldı ve kapanmadı. Bu, menü item'ının kısayolunun boşaldığını
    göstermiyor.

### Çakışma (2026-12-09)

- **İstek:** Hiçbir yazı ya da node üst üste binmemeli. Kullanıcı bunu içe
  aktarılan bir haritada gördü. Karar `docs/kararlar.md`'de, "Yerleşim".
- **Önce ölçülen:**
  - Arşivin conflicted copy olmayan 172 haritası ve 7 fixture tarandı.
    Tuvalin çizdiği kutular, merkez başlıkları ve katlama rozetleri ikişer
    ikişer karşılaştırıldı. 13 haritada merkezin ağacı ile bir serbest
    node'un ağacı, 5 haritada iki serbest node'un ağacı üst üste biniyordu.
    Başlık ve rozet çakışması yoktu. Bir ağacın kendi içinde çakışma yoktu.
  - `LayoutTests`'teki rastgele düzenlemelerle kurulan haritaların 3000
    anında bunlara ek olarak şunlar da üst üste biniyordu: iki merkezin
    ağaçları, sabit node'un ağacı ile kendi merkezinin ağacı, merkez başlığı
    ile başka ağacın node'u, rozet ile başka ağacın node'u. Bu tarama sadece
    ağaçların arasına baktı.
  - Tarayan testler scratchpad'deydi, repo'da değil.
- **Yapılan:**
  - Yerleşimin son adımı ağaçları ayırıyor (`separate`). Merkez başlıklarını
    ve katlama rozetlerini artık yerleşim koyuyor. `Canvas` onları
    `Arrangement`'tan alıyor.
  - XMind okuyucusu her sayfayı kendi başına yerleştirip ızgarayı kuruyor.
    Okuyucuda bütün sayfalar aynı yerden başlıyor. Birlikte yerleştirilince
    ağaçlar ızgaradan önce birbirinden kayardı.
  - Merkez başlığı merkezden genişse yanındaki node'lar başlığın kenarından
    başlıyor. Rastgele test, uzun bir başlığın kendi ağacındaki bir ana
    node'a değdiğini buldu.
- **Testler:**
  - Eval, yani değişmez (invariant): `LayoutTests`'te
    `randomMapsAreLaidOutWithoutOverlapsAndEachBranchKeepsItsSideAndOrder`.
    Tuvalin çizdiği hiçbir iki kutu, başlık ya da rozet üst üste binmiyor.
    Kayan her ağaç, kendi `position`'ında başka bir ağaca değiyordu. Aynı
    kontrol fixture'larda ve arşivin her haritasında da koşuyor.
  - Okuyucunun ızgarası için eval:
    `importedSheetsStandInARowByRowGridAboutAsWideAsItIsTallWithoutOverlapping`.
    Sayfa artık tuvalin onun için çizdiği her şey: kutular, merkez başlığı
    ve rozetler. Sayfalar arasında en az `sheetGap` kalıyor.
  - Elle hesaplanmış örnekler `LayoutTests`'te ve `CanvasEditingTests`'te.
  - `aLaterNodeIsLayeredOverAnEarlierOneAsTheHitTestAssumes` silindi.
    `theNodeAtAPointIsTheOneDrawnLast` yeniden yazıldı. İkisi de üst üste
    çizilen iki node'a dayanıyordu, artık böyle iki node yok.
    `aRelationshipBetweenTwoNodesAtTheSamePlace…` aynı yerdeki iki node'a
    dayanıyordu. Kuralı artık node'un ortasındaki kontrol noktası ve
    uzunluğu olmayan bir eğri test ediyor.
  - Toplu mutation run'larında ürün koduna 22 mutant uygulandı, 22'si de
    öldü. İkisi test oracle'ının x kontrolünü ve kayma sınırını denemek
    içindi. Script'ler scratchpad'deydi.
- **Review (2026-12-09):** Reviewer 3 BLOCKER buldu, üçü de düzeltildi.
  - Katlı bir node'un rozeti kendi ağacındaki bir kardeşin kutusuna
    binebiliyordu. Örnek: alt alta dizilmiş node'lardan biri org-chart ve
    katlı. Rozeti altına çiziliyor, alttaki kardeşin üstüne düşüyordu.
    Yerleşim rozete yer ayırmıyordu. Artık ayırıyor. Testleri
    `aFoldBadgeBelowANodeInAStackPushesTheNextSiblingDown` ve
    `aFoldBadgeBesideANodeInARowPushesTheNextColumnRight`. Rastgele test bu
    şekli neredeyse hiç üretmiyordu. Artık node'ları rastgele katlıyor, ve
    şeklin en az bir kez çıktığını sayıyor
    (`foldBadgesAcrossTheirSiblings`).
  - Karar dosyası, ağacın her şeyden 5 pt uzak durduğunu yazıyordu. Kod
    sadece değdiği şeyden 5 pt uzaklaşıyor. Karar dosyası ve kodun
    açıklaması koda göre düzeltildi.
  - Okuyucunun ızgarasında başlıkların ve rozetlerin sayılmasını hiçbir test
    korumuyordu. Izgara testi bunlara bakacak şekilde değişti.
  - İkinci tur 1 BLOCKER buldu: rozete solda ayrılan yeri hiçbir test
    korumuyordu. `aFoldBadgeLeftOfANodeInARowWidensItsColumn` eklendi. Yeri
    sağa çeviren mutant'ı bu test öldürdü.
  - Rastgele testin node'ları katlayan satırını silen mutant yaşadı:
    `foldBadgesAcrossTheirSiblings` sayacı o satır olmadan da sıfırın
    üstünde. Rozete hiç yer ayırmayan mutant da o satır olmadan rastgele
    testte yakalandı (seed 63, adım 134). Yani satır şekli sadece daha sık
    üretiyor. Gerekli olduğu kanıtlanmadı.
  - Review'ların NOTE'larından kullanıcının onayladıkları uygulandı
    (2026-12-09):
    - Bir node'un altındakileri dizen kodun adı `Tree` iken
      `SubtreeLayout` oldu. Ağaç terimi `CLAUDE.md`'deki tabloya girdi.
    - Rozetin hangi yanda duracağını artık yerleşim kaydediyor
      (`Arrangement.badgeGrowths`), tuval onu okuyor. Önceden tuval bunu
      `layout(of:places:)` ile ayrıca hesaplıyordu.
    - Rastgele testteki iki sayaç artık, kayan ağaç kendi `position`'ında
      başka bir ağacın başlığına ya da rozetine değiyorsa artıyor. O ağaç
      kendisinden sonra çizilen bir ağaç da olabilir. O zaman kaymanın
      sebebi o değildir. Reviewer'ın ölçümünde rozet sayacının 1299
      artışından 40'ı böyleydi. Başlık sayacında böyle bir artış yoktu.
      İki sayacın taban kontrolü (`> 0`) bundan etkilenmiyor: sadece
      önce çizilen ağaçlar sayılınca da başlıkta 115, rozette 1259 artış
      kalıyor.
    - Izgara testi sayfalar arasındaki 120'yi elle yazıyor, ürün kodunun
      sabitinden okumuyor.
    - `places(sizes:)`'ın varsayılanı ve rastgele testin katlama satırı
      olduğu gibi kaldı.
- **Hız:**
  - Yerleşimin 16 ms kabul testi bu makinede değişiklikten önce de sınırda.
    Eski ve yeni kod sırayla beşer kez, aynı ölçümle koşuldu. Medyanlar:
    eski kod 15,3–17,3 ms, yeni kod 14,5–16,4 ms. Review düzeltmelerinden
    sonra repo'daki test tek başına üç kez koşuldu, üçünde de geçti.
  - Tuvalin tamamı en büyük haritada (1838 node, 18 ağaç), iki kod art
    arda ikişer kez ölçülünce: eski 29,9–30,8 ms, yeni 29,7–30,7 ms. Yeni
    kodunki yerleşimin son iki hızlandırmasından önce ölçüldü.
  - Canlı sürükleme (`DragPreviewCostTests`, debug), iki kod sırayla ikişer
    kez koşuldu. Eski kodun ilk koşusu bozuk çıktı, reorder ortancası
    595 ms. İkinci koşularda eskiye karşı yeni: pin önizlemesi 36,8'e
    karşı 36,9 ms, reorder 37,3'e karşı 38,0 ms, 20 node'luk önizleme
    ikisinde de 43,9 ms.
  - Ölçen testler scratchpad'deydi.
  - Tuvalin ve canlı sürüklemenin süreleri, rozete yer ayıran düzeltmeden
    önce ölçüldü. Kabul testinin üç koşusu o düzeltmeden sonra.
- **Gözle bakılan:** Taramanın çakışma bulduğu üç arşiv haritası
  scratchpad'e kopyalanıp `CanvasExport` ile PNG'ye çizildi. Birinin sadece
  bir bölgesine bakıldı. Bakılan yerlerde hiçbir yazı ya da kutu üst üste
  değildi.
- **Doğrulanmadı:**
  - App'te elle bakılmadı. UI testleri NOTE düzeltmelerinden sonra, Mac
    boştayken koşuldu: 74 testin 74'ü geçti (2026-12-09).
  - Bir yazının kendi kutusundan taşması ölçülmedi. Kontroller kutulara
    bakıyor.

## Üçüncü tur: terminal paneli (2026-12-09)

Kararlar `docs/kararlar.md`'de, "Üçüncü turun özellikleri: terminal paneli"
altında. Claude'un haritayı neden bir MCP sunucusuyla değiştirdiği ADR
0004'te. Claude'un harita kuralları `docs/harita-ilkeleri.md`'de ve
`Mindy/MapGuide.md`'de.

Sıra: önce bir deneme. Sonra Claude'a bağlı olmayan link yazısı. Sonra içten
dışa: `MindyCore`'daki harita araçları, MCP sunucusu, terminal paneli,
Claude'u başlatmak, en son rehber.

Bu bölümün andığı bugünkü semboller 2026-12-09'da grep'lendi. Henüz
yazılmamış olanların adı task'ta konur. Varsayım denetimi 2026-12-10'da, T21'den
önce koştu. Yanlış çıkan iddialar metinde düzeltildi.

Her task'ın mantığı olabildiğince `MindyCore`'da durur, böylece mutant'ları
`swift test` ile koşar. Review bir kez, T26'dan sonra koşar.

### T20. SwiftTerm denemesi

- Deneme ürüne girmez. Kodu scratchpad'de ya da atılacak bir git
  branch'inde durur. Cevaplar bu task'a yazılır.
- SwiftTerm app'in dış bağımlılığı olur. Lisansı denemede kontrol edilir.
  Deneme geçerse, ZIPFoundation gibi (`MindyCore/Package.swift`) tam bir
  sürüme pin'lenir.
- Cevaplanacak sorular:
  - SwiftTerm Claude Code'un ekranını doğru çiziyor mu, pencere boyutu
    değişince de?
  - Turkish-QWERTY-PC'de ⌥ ile yazılan `@ | \ {` terminale karakter olarak
    gidiyor mu?
  - ⌘ ile basılan tuşlar menüye, düz ve ⌃ ile basılan tuşlar terminale
    gidiyor mu?
  - Shell etkileşimli açılıp komutu ilk iş olarak çalıştırınca `.zshrc`'de
    tanımlı bir fonksiyon bulunuyor mu? Shell'i bash olan bir kullanıcıda da?
  - `--settings` ile verilen hook'lar kullanıcının hook'larına ekleniyor mu,
    yoksa onların yerine mi geçiyor? Dökümanda yazmıyor.
  - Kullanıcı Esc ile Claude'u durdurunca Stop hook'u çalışıyor mu?
    Dökümanda yazmıyor.
  - `mcp__mindy__*` izniyle Claude Code Mindy'nin araçlarını sormadan
    çağırıyor mu?
  - `--session-id` ile başlayan session `--resume` ile devam ediyor mu?
    Kullanılmış bir id reddediliyor mu?
  - UI testlerini koşan runner sandbox'ta. `127.0.0.1`'deki bir porta
    ulaşabiliyor mu?
- Claude Code'un HTTP üzerinden bir MCP sunucusuna gönderdiği istekler
  kaydedilir: bağlanma, araç listesi ve bir araç çağrısı. T23'ün kontrat
  testi bu kayıtları kullanır.
- `EVAL none=deneme; ürüne kod girmiyor`

Kabul kriterleri:

- Her sorunun cevabı, nasıl ölçüldüğüyle birlikte bu task'ta yazılı.
- Bir cevap kararlardan birini bozuyorsa o karar, T21 başlamadan kullanıcıyla
  yeniden açılır.

#### T20'nin cevapları (2026-12-09)

Claude Code 2.1.340 `claudl`'ın config klasörüyle koştu. Deneme script'leri
ve app scratchpad'deydi.

- **Ekran:** SwiftTerm 1.99.6 Claude Code'un açılış ekranını doğru çiziyor:
  çerçeveler, renkler, emoji ve durum satırı. Pencere 1000×640'tan 640×420'ye
  ve 1200×760'a değişince Claude ekranı yeni genişliğe göre yeniden çiziyor.
  `claudl`'ın iTerm renk dizileri ekranda iz bırakmadı.
  - Ölçüm: app kendi görünüşünü `cacheDisplay` ile PNG'ye çizdi, ve
    buffer'ı `selectAll()` ile `getSelection()` üstünden metne yazdı.
  - Boyut değişince son satırın altında kalan şerit siyah çiziliyor.
  - Pencere daralınca buffer eski genişlikteki satır sonlarını tutuyor, ama
    çizmiyor.
- **SwiftTerm paketi:** lisansı MIT. SwiftPM onunla birlikte h,
  swift-argument-parser ve swift-png'yi de çözdü. SwiftTerm, Claude Code'un
  terminale sorduklarına cevap veriyor, kitty klavye protokolü (`CSI ? 5 u`)
  ve kitty grafik protokolü dahil.
- **⌥ ve Turkish-QWERTY-PC:** SwiftTerm'de `optionAsMetaKey`'in varsayılanı true
  (`MacTerminalView.swift`). True iken ⌥ ile yazılan karakter terminale
  gitmiyor: ⌥Q `@` yerine `ESC[113;3u` gönderdi. False iken `@ | \ { }` beşi
  de karakter olarak gitti. Mindy onu false verir. `optionAsMetaSide` sadece
  bir ⌥ tuşunu Meta yapabiliyor.
- **⌘ ve ⌃:** Menüde karşılığı olan ⌘ tuşunu (⌘Z) menü aldı. Karşılığı
  olmayan ⌘ tuşu (⌘U) terminale `ESC[117;9u` olarak gitti. Menüde karşılığı
  olmayan ⌃ tuşu (⌃C) terminale gitti. Menüde karşılığı olan ⌃ tuşunu (⌃U)
  ise menü aldı, terminale bir şey gitmedi. Kararlara göre terminal paneli
  seçiliyken ⌃ terminale gider. Yani T24 ⌃'yi menüden önce terminale vermeli.
- Tuşlar nasıl ölçüldü:
  - Kullanıcı tuşlara deneme app'inde bastı. App, macOS'un verdiği olayları
    yazdı: ⌥Q için `chars="@"`, vb. Klavye düzeni Turkish-QWERTY-PC.
  - `LocalProcessTerminalView` klavyeyi `send(source:data:)`'dan geçirmeden
    sürece yazıyor (SwiftTerm, `MacLocalTerminalView.swift`,
    `inputSender.replaceDelivery`). Bu yüzden terminale giden byte'lar o
    denemede görülmedi. Mindy bir tuşu terminalden önce yakalayacaksa bunu
    view'ın tuş olaylarında yapar, `send`'de değil.
  - Aynı alanlarla kurulan olaylar app'in içinden `NSApp.sendEvent` ile
    verildi. Terminalde Claude Code'un açtığı iki klavye modunu
    (`ESC[>5u`, `ESC[>4;2m`) açan bir kaydedici çalıştı, ve gelen byte'ları
    yazdı.
- **Shell:** `zsh -l -i -c '<komut>; exec zsh -l -i'` `.zshrc`'deki
  `claudl` fonksiyonunu buluyor, ve Claude'dan çıkınca shell kalıyor. Bash
  (`/bin/bash` 3.2.57) login ve etkileşimli açılınca `.bashrc`'yi okumuyor.
  `.bashrc`'deki bir fonksiyon sadece `.bash_profile` onu yüklüyorsa
  bulunuyor. Bash için yol T24'te seçilir.
- **Hook'lar:** `--settings`'teki hook'lar kullanıcının ve projenin
  hook'larına ekleniyor, onların yerine geçmiyor. Debug log'unda kullanıcının
  SessionStart hook'ları da çalıştı. Hook'lar üst shell'in environment
  değişkenlerini görüyor, yani bir hook hangi terminal paneline ait olduğunu
  bir değişkenden bilebilir. Her hook `session_id` ve `prompt_id` taşıyor.
- **Esc:** Esc isteği kesiyor, transcript'te "[Request interrupted by user]"
  var. Stop hook'u çalışmıyor. `/exit`'te SessionEnd çalışıyor
  (`reason: prompt_input_exit`). Kararlardaki yedek yol bu yüzden gerekli.
- **İzin:** `--permission-mode default` ile, `--settings`'teki
  `permissions.allow: ["mcp__mindy__*"]` aracı sorulmadan çağırttı. Bu hem
  `-p`'de hem etkileşimli koşuda görüldü. Kural olmadan `-p` aracı reddetti.
- **Araçlar sonradan yükleniyor:** Claude Mindy'nin aracını çağırmadan önce
  onu `ToolSearch` ile yükledi. Bu her session'da bir adım daha demek.
  Kapatılıp kapatılamayacağına T23'te bakılır.
- **Güven sorusu:** Claude Code'un açılmadığı bir klasörde önce güven sorusu
  çıkıyor, varsayılan seçim "No, exit". Hayır denince Claude açılmıyor,
  shell kalıyor. Terminal paneli haritanın klasöründe açılacağı için
  kullanıcı her yeni klasörde bu soruyu bir kez görür.
- **Session** (`-p` ile ölçüldü, etkileşimli modda ölçülmedi):
  - `--session-id <id>` ile başlayan session `--resume <id>` ile devam
    ediyor. Başka bir klasörden de.
  - Kullanılmış bir id'yle `--session-id`: exit 1, "Session ID … is already
    in use."
  - Bilinmeyen bir id'yle `--resume`: exit 1, "No conversation found with
    session ID: …". Boş bir config klasörüyle de aynı cevap.
  - Bu Mac'te `claude` ve `claudl`'ın config klasörlerindeki `projects`
    aynı klasöre bağlı. İkisi birbirinin session'ına devam edebiliyor.
- **MCP istekleri:** kayıt
  `MindyCore/Tests/MindyCoreTests/Fixtures/claude-code-mcp/claude-code-2.1.340.jsonl`'de.
  - Sıra: `server/discover` (protokol 2026-07-28), `initialize` (2025-11-25),
    `notifications/initialized`, bir GET (sunucunun bildirim akışı için),
    `tools/list`, `tools/call`.
  - Kaydedici `server/discover`'a boş bir sonuç döndü. GET'e 405 döndü.
    Claude ikisinden sonra da devam etti. Doğru cevaplar T23'te seçilir.
  - `Authorization` başlığı ilk istek dahil her istekte var.
  - Hiçbir istekte `Origin` başlığı yok. Yani `Origin` taşıyan isteği
    reddetmek Claude'u dışarıda bırakmıyor.
- **Sandbox'taki runner:** denenmedi, gerekmiyor. T24 ve T25'in UI
  testlerinde sunucuyla sahte komut konuşuyor, runner değil.

### T21. Link yazısı

- **Arayüz:** `Link.text`, `setText(_:ofLink:)` ve `Canvas.linkTexts`.
  Üçü de "Kod isimleri" tablosunda.
- Ürün kararları `docs/kararlar.md`, "Link yazısı"da (2026-12-10): yapı
  link'ine çevirme, .mindy sürümü, üst üste çizim, arama, dışa verme ve koyu
  mod.
- Yapı link'i yazı taşımaz. Bu kural okuyucunun `problem(nodes:links:)`'ine
  ve testlerin `brokenInvariants(_:)`'ine girer.
- Yazı tuvalde link'in ortasında çizilir, özellik panelinde düzenlenir.
  Değiştirmek bir geri alma adımı. Özellik paneli seçili link'leri T21'den
  önce de alıyordu (`InspectorViewController`, link rengi).
- XMind okuyucusu okların yazısını okur. T21'den önce okuyucu bu yazıları
  içe aktarma raporuna atlanan olarak yazıyordu. Boş yazı link yazısı olmaz:
  - XMind'ın kendi çeviricisinin XMind 8'den çevirdiği content.json
    dosyalarında oklar boş bir yazı (`title: ""`) ya da `titleUnedited`
    taşıyabiliyor. Arşivde ikisi de var.
  - Mindy'nin kendi XMind 8 çeviricisi (`XMind8.swift`) boş yazıyı hiç
    yazmıyor.
  - Boş yazının raporlanmadığını ve link yazısı olmadığını
    `XMindContentTests`, `aFileWithNothingLeftOutHasAnEmptyReport` pinliyor.
- Eski bir Mindy build'i link yazısını görmeden açar, kaydederse yazı
  silinir. Bu kabul edildi. 2026-12-10'da, T21'den önce denendi:
  `MindMap(mindy:)`, link'inde tanımadığı bir alan olan dosyayı açtı, ve
  `mindyData()` o alanı yazmadı.
- `tools/xmind_count.py` okların yazılarını da sayıyor
  (`relationshipTexts`). Yazısı olan oklar fixture'lardan sadece
  `fixture-03.xmind`'da var (`Fixtures/counts.json`). Fixture'ların ve
  arşivin kontrat testlerinin taban testi (floor), yazılı ok sayısının
  sıfırdan büyük olması.
- `EVAL test=kontrat testi: yazısı olan ilişki link'i .mindy'ye yazılıp aynen
  geri okunuyor; içe aktarılan ok yazılarının sayısı, xmind_count.py'nin
  bağımsız olarak saydığıyla aynı`
- `EVAL test=e2e: özellik panelinde yazılan link yazısı tuvalde görünüyor,
  kaydedilip yeniden açılan dosyada duruyor`

Kabul kriterleri:

- Arşivin hiçbir haritasında, içe aktarılan bir link'in yazısı boş değil.

#### T21'in sonucu (2026-12-10)

- Yazıldı. Model ve okuyucu MindyCore'da, alan özellik panelinde ("Link
  Text"). Yazı tuvalde bir erişilebilirlik öğesi (accessibility) olarak da
  duruyor, VoiceOver okusun ve UI testi tıklayabilsin diye. Bu yol UI testi
  koşunca doğrulanacak, henüz koşmadı.
- Dışa verilen PDF'te yazı metin olarak duruyor (`ExportTests`). Zoom'da
  yazı node başlıkları gibi yeniden çiziliyor (`CanvasLayerUpdateTests`).
- Kabul kriteri tutuyor: arşivin kontrat testi her link yazısının dolu
  olduğunu kontrol ediyor, ve arşivle geçti.
- Biçimli bir ok yazısı düz yazı olarak gelir, biçimi raporda "Relationship
  text formatting" olarak görünür. Arşivde biçimli ok yazısı yok: 104
  content.json dosyasında `attributedTitle` taşıyan tek ok var, onun
  run'larında da alan yok. XMind 8 çeviricisi `attributedTitle` yazmıyor.
  Sayan komut Python'un `zipfile` modülüydü (2026-12-10).
- XMind'ın ok stilindeki yazı fontu ve rengi (`fo:` alanları) okunmuyor ve
  raporlanmıyor. `XMindStyle` okumadığı stil alanlarını hiçbir öğe için
  raporlamıyor.
- Yazının rengi arkasındaki renge göre seçiliyor, arkası da tuvalin rengiyle
  boyanıyor. Koyu modda ikisi birlikte dönüyor. Bunu `CanvasTests`,
  `aLinksTextIsLightOnADarkCanvasAndDarkOnALightOne` pinliyor. O yüzden
  koyu modun arşiv ölçümü (`DarkModeArchiveTests`) link yazısını saymıyor.
- e2e UI testleri `EditingTests`'te:
  `testALinkTextTypedInTheInspectorIsDrawnSavedAndShownAgainAfterReopening`
  ve `testALinkTextStillBeingTypedIsSaved`. Build oluyor. Henüz koşmadılar,
  Mac boşken bütün UI suite'iyle birlikte koşacaklar.

### T22. Harita araçlarının modeli

- **Arayüz:** `MindyCore`'da iki fonksiyon.
  - `apply(_:measurer:)`, bir `MapChange` listesini haritaya uygular. Ya hepsi
    uygulanır ya hiçbiri. Reddedilirse `MapChangeRejection` hangi parçanın
    neden reddedildiğini söyler. `EditRejection`'ı sarar, ve onun
    anlatamadıklarını ekler: bilinmeyen id, aralık dışı sıra, parçanın
    listedeki yeri.
  - `outline(under:selection:linkSelection:)`, haritayı Claude'a girintili
    bir liste olarak verir. Bir node'un altını da verebilir.
- Değişiklikler kararlardaki listenin aynısı (`docs/kararlar.md`, "Claude ve
  harita"). Her biri `MindMap+Editing.swift`'teki bugünkü bir komutu
  çağırır: `addFreeNode(at:)`, `tab`, `drawLink`, `setStructural`,
  `markCenter`, `setFolded`, `deleteNodes`, `deleteLinks`, `reorder`,
  `setTitle`, `setNote`, `setWebAddress`, `toggleMarker` ve
  `setText(_:ofLink:)`. `setText` yapı link'ine yazı vermeyi
  `textNeedsRelationshipLink` ile reddeder.
  - Boş bir haritanın ilk node'unu sadece `addFreeNode(at:)` açabiliyor.
    `tab` var olan bir node ister. T26'nın boş harita testi buna bağlı.
  - Merkez node, `addFreeNode(at:)` ve ardından `markCenter`.
- Taşımanın T22'den önce tek bir komutu yoktu. `reorder` sadece aynı node'un
  altında sıra değiştiriyor. `drawLink` ve `setStructural` eski yapı link'ine
  dokunmuyor: node iki kaynaktan yapı link'i alır ve `joinStructure` onu
  durduğu yerde sabitler. O yüzden `move` önce eski link'i `deleteLinks` ile
  siler, sonra yenisini çizip yapıya katar.
- Bugünkü komutlar geçersiz bir girdide app'i durduruyor:
  - bilinmeyen node id'sinde `nodes[id]!` ya da `precondition` (`tab`,
    `drawLink`, `setTitle`, ...);
  - bilinmeyen link id'sinde link araması (`setStructural`, `setText`);
  - `reorder`'da aralık dışı sıra, ya da o kaynaktan yapı link'i almayan
    node;
  - yeri `places`'te olmayan node (`setStructural`, `markCenter`,
    `deleteLinks`).

  Fonksiyon bunların hepsini komuta gitmeden o anki haritaya göre denetler.
  `deleteNodes` bilinmeyen id'de durmuyor, sessizce hiçbir şey yapmıyor.
  Kararlara göre o da reddedilir.
- `places` bir listede bayatlıyor. Bugün sadece görünen node'ları taşıyor
  (`places(sizes:)`). Listede önce açılan bir node'un yeri yok. Katlamanın
  gizlediği bir node'un da yeri yok. Bu yüzden fonksiyon yerleri `places`
  isteyen her parçadan önce o anki haritadan yeniden hesaplar. `NodeMeasurer`
  da `places(sizes:)` de MindyCore'da, ve `Canvas` bunu yapıyor. Gizli bir
  node'un yerini isteyen parça reddedilir, ve hata onu gizleyen katlamaları
  sayar. Listede önce katlamayı açan bir parça varsa geçer.
- Aynı listede açılan bir node'a sonraki parçalar bir etiketle değinir
  (`NodeRef.label`).
- Yeni merkez node'un ve serbest node'un yerini Mindy seçer: boş haritada
  ortaya, dolu haritada var olan ağaçların yanına.
- `EVAL test=property-based invariant testi: rastgele değişiklik listelerinden
  sonra harita ya brokenInvariants(_:)'ten temiz çıkıyor ya da hiç
  değişmemiş; listeler geçersiz girdiler ve listede önce açılan node'lara
  değinen parçalar da içeriyor`
- `EVAL test=kontrat testi: elle kurulmuş küçük bir haritanın listesi elle
  yazılmış beklenen metinle aynı; birden çok yapı link'i alan node bir kez
  yazılıyor`

Kabul kriterleri:

- Bilinmeyen bir id, aralık dışı bir sıra ya da gizli bir node taşıyan
  liste reddediliyor, app çökmüyor, harita değişmiyor.
- Boş bir haritada açılan merkez node'a aynı listede node eklenebiliyor.

#### T22'nin sonucu (2026-12-10)

- Yazıldı: `MapChange.swift` ve `MindMap+Outline.swift`. Sorulmadan seçilenler
  `docs/kararlar.md`, "Claude ve harita"da.
- `reorder`'a `rightCount` verilmezse artık dengesiz map'in taraflarını
  koruyor. Sürükleme dengesiz map'te `rightCount`'u hep veriyor
  (`Canvas+Editing.swift`, `ReorderSlot`), o yüzden app'in davranışı
  değişmedi. Testi `reorderingInAnUnbalancedMapMovesNoOtherNodeAcrossTheCenter`.
- Kabul kriterleri tutuyor. Testler `MapChangeTests`'te. Property-based
  invariant testi `afterAnyListTheMapKeepsItsRulesOrIsUnchanged`. Her
  değişiklik türünün kabul edildiğini ve her red nedenine ulaşıldığını
  ayrıca kontrol ediyor. Kontrat testi `OutlineTests`'te.
- `outline()`'ın uzunluğu 2026-12-10'da arşivin 172 haritasında ölçüldü:
  - 19 haritada 50.000 karakteri geçiyor. En büyüğü 164.769 karakter, 1838
    node.
  - Bir merkezin altı sadece 3 haritada 50.000'i geçiyor. En büyüğü 61.150
    karakter.
  - Ölçen, her haritanın `outline()` ve `outline(under:)` çıktısının
    `count`'unu yazan geçici bir testti.
- Claude Code, 50.000 karakteri geçen başarılı bir MCP cevabını konuşmaya
  koymuyor. Cevabı bir dosyaya yazıp konuşmaya dosyanın yolunu koyuyor. Bu
  eşiği aracın kendi bildirdiği `anthropic/maxResultSizeChars` değiştirir.
  10.000 token'ı geçen cevapta uyarı çıkıyor. Kaynak: Claude Code'un MCP
  dokümanı, "MCP output limits and warnings" (2026-12-10'da okundu).
- Kullanıcı 2026-12-10'da seçti: büyük haritada da tamamı verilir, dosyaya
  yazmayı Claude Code yapar (`docs/kararlar.md`, "Claude ve harita").

### T23. MCP sunucusu

- **Arayüz:** Bir anahtarı bir haritaya bağlayan sunucu. Adları task'ta
  konur. MCP'yi konuşan kısım `MindyCore`'da durur.
- Sunucu sadece `127.0.0.1`'de açılır. Anahtarsız, yanlış anahtarlı ve
  `Origin` başlığı taşıyan istekler reddedilir.
- Araçlar: haritayı ya da bir node'un altını okumak, ve değişiklik listesini
  uygulamak (T22). Rehberin bir bölümünü okuyan araç T26'da yazılır, çünkü
  bölümlerin ne vereceği T26'nın işi.
- Okuma aracı büyük haritada da listenin tamamını verir (`docs/kararlar.md`,
  "Claude ve harita"). Claude'un Claude Code'un dosyaya yazdığı cevabı izin
  sormadan okuduğu `-p` modunda görüldü (aşağıda, "T23'ün sonucu").
  Etkileşimli modda denenmedi.
- Kullanıcı bir başlık yazarken ya da bir node'u sürüklerken uygulama
  bekler. Bekleme sınırı bir knob. Sınır aşılınca Claude'a "kullanıcı
  düzenliyor" cevabı döner.
- Kayıttaki iki alan kaydedicinin cevabından geliyor, yani aynen
  gönderilemez: `mcp-session-id` başlığı (`spike-session`) ve `tools/call`'daki
  araç (`ping` ve argümanı). Sunucu session id vermez, o yüzden test bu
  başlığı göndermez. Aracın yerine Mindy'nin bir aracını koyar. Gerisi aynen
  gider.
- `EVAL test=kontrat testi: T20'de Claude Code'dan kaydedilen istekler, iki
  alanı değiştirilerek sırayla sunucuya gönderiliyor, cevaplar MCP spec'ine
  uyuyor`
- `EVAL test=invariant: anahtarsız, yanlış anahtarlı ve Origin başlıklı
  istekler hiçbir haritayı okumuyor ve değiştirmiyor`

#### T23'ün sonucu (2026-12-10)

- Yazıldı, hepsi `MindyCore`'da: `MCPServer.swift`, `MCPServer+Network.swift`,
  `HTTPMessage.swift`, `MapChange+JSON.swift` ve `JSON.swift`. Kod isimleri
  `CLAUDE.md`'de, sorulmadan seçilenler `docs/kararlar.md`, "Claude ve
  harita"da.
- Sunucu app'e henüz bağlanmadı, app'te açılmıyor. Bağlantı T25'te:
  - Harita penceresi `MapHost` olur.
  - `isUserEditing`'i app verir: başlık yazılıyor ya da node sürükleniyor.
  - `apply` Claude'un undo adımını açar ya da sürdürür.
- MCP spec'inden seçilenler. Kaynak modelcontextprotocol.io, 2025-11-25 ve
  2026-07-28 sürümleri, 2026-12-10'da okundu:
  - Sunucu 2025-11-25 sürümünü konuşur. `initialize` hangi sürümü isterse
    istesin cevap bu sürümdür.
  - `MCP-Protocol-Version` başlığı başka bir sürüm söylerse cevap gövdesiz
    400. Claude Code ilk isteğini (`server/discover`) 2026-07-28 başlığıyla
    gönderiyor. 2026-07-28 spec'ine göre gövdesiz 400 alan istemci
    `initialize`'a döner. Gerçek Claude Code ile denendi, aşağıda.
  - Sunucu session id vermez. Claude Code sonraki isteklerde session başlığı
    göndermedi.
  - GET ve DELETE 405. Bildirim (notification) ve istemcinin cevabı 202,
    gövdesiz.
  - Bilinmeyen araç JSON-RPC hatası -32602, bilinmeyen method -32601,
    okunamayan JSON 400 ve -32700. Aracın kendi hatası `isError: true` olan
    bir sonuç: reddedilen ya da okunamayan liste, bilinmeyen node, kullanıcının
    düzenlemesi.
- Gerçek Claude Code 2.1.341 ile denendi: `claude -p`, Haiku 5.5. Fixture
  2.1.340'tan kaydedilmişti. Karşısında scratchpad'de bir program vardı.
  Program MindyCore'un sunucusunu uydurma içerikli iki haritayla açıyordu.
  Koşuların ikisinde araya istekleri kaydeden bir proxy kondu, biri
  doğrudan sunucuya bağlandı.
  - İstekler sırasıyla: `server/discover` 400, `initialize` 200,
    `notifications/initialized` 202, GET 405, `tools/list` 200, sonra araç
    çağrıları. Proxy kaydında görüldü.
  - Küçük haritada Claude haritayı okudu. Etiketli tek bir listeyle iki node
    ekledi, sonra yeniden okudu. Proxy'li ve doğrudan, ikisi de birer $0.008.
    Proxy her isteği ayrı bir bağlantıyla iletiyordu. Claude Code'un
    bağlantıyı yeniden kullanması sadece doğrudan koşuda sunucuya ulaştı.
  - Büyük harita 1885 node'du, listesi 125.552 karakterdi. Claude Code cevabı
    bir dosyaya yazdı. Claude dosyayı Read ile altı parçada, izin sormadan
    okudu ve soruları doğru cevapladı. $0.068. Bu `-p` modunda, kullanıcının
    Claude Code ayarlarıyla görüldü. Etkileşimli modda denenmedi.
  - Claude aracı önce `ToolSearch` ile yükledi, T20'deki gibi.
  - `tools/list` cevabı proxy kaydında 8.545 karakter. Çoğu `change_map`'in
    şeması.
- Sunucunun dinlediği yer `lsof` ile görüldü: sadece `127.0.0.1`. Testi
  `theServerCannotBeReachedOnAnyOtherAddressOfThisMac`. Test önce bütün
  adreslerden dinleyen bir kontrol soketiyle adrese ulaşılabildiğini
  gösteriyor, sonra sunucunun o adreste ulaşılamadığını.
- Testler `MCPServerTests`, `MCPNetworkTests` ve `MapChangeJSONTests`'te.
  Kontrat testi `claudeCodesRecordedRequestsGetTheAnswersTheSpecAsksFor`,
  invariant testi `noRequestWithoutTheRightKeyOrWithAnOriginReadsOrChangesTheMap`.
  Kayıttaki başlıklar kaydedildiği gibi gönderiliyor, büyük harfleriyle.
- Toplu mutation run'ında 34 mutant'ın hepsi öldü. Biri ilk koşuda
  yaşamıştı: kaydı silinen pencere testte bellekten de gidiyordu. Test
  pencereyi canlı tutacak şekilde düzeltildi.
- Bekleme sınırının tutulduğunu testin üst süre sınırı gösteriyor. Sınırı 10
  kat büyüten mutant ilk koşuda öldü. Ama bütün suite koşarken 150 ms'lik
  bekleme bir kez 1,65 saniye sürdü, test düştü. Sebebin öteki testlerin
  main actor'ı tutması olduğu doğrulanmadı. Üst sınır bu yüzden 5 saniye. Artık sınırı 100 kat büyüten mutant ölüyor, 10
  kat büyüten yakalanmıyor.

### T24. Terminal paneli

- **Arayüz:** Pencerede terminal paneli. View menüsünde açıp kapatan bir
  komut ve yer seçimi: sağ, alt, ayrı pencere. Araç çubuğunda bir buton
  (`WindowToolbar`). Settings'te Claude komutunun alanı
  (`SettingsWindowController`).
- Terminal paneli kapalı gelir. Varsayılan yer sağ, tuval ile özellik paneli
  arasında. Yer hatırlanır.
- Shell kullanıcının login shell'i, etkileşimli. Haritanın klasöründe açılır,
  kaydedilmemiş harita için ev klasöründe. 2026-12-12'de değişti: "Yayın
  hazırlığı", "Kaydedilmemiş haritanın klasörü".
- Düz ve ⌃ ile basılan tuşlar terminale, ⌘ ile basılanlar menüye gider.
  SwiftTerm bunu kendiliğinden yapmıyor (T20'nin cevapları):
  - ⌥ ile yazılan karakter için `optionAsMetaKey` false verilir.
  - Menüde karşılığı olan bir ⌃ tuşunu menü alıyor. Terminal paneli seçiliyken
    o tuş view'ın tuş olaylarında terminale verilir.
  - ⌘ ile ⌃ birlikte basılınca tuş ⌘'li sayılır ve menüye gider. Örnek: Show
    Sidebar, ⌃⌘S. Kararlar bu durumu açıkça söylemiyor, bu okuma
    kullanıcıya sorulmadan seçildi (2026-12-10).
  - Menüde karşılığı olmayan bir ⌘ tuşu bugün terminale gidiyor (⌘U,
    `ESC[117;9u`). Yutulup yutulmayacağı task'ta seçilir.
- Terminal paneli gizlenince içinde çalışan süreç durmaz.
- Yeni menü komutu kısayol tablosuna kendiliğinden girer.
  `ShortcutSettings`, `MainMenu`'nün kurduğu ve action'ı olan her menü
  item'ını alıyor. T19'un tarama testi bunu kapsar.
- UI testi gerçek Claude'u değil, sahte bir komutu başlatır. Komut bir
  launch argümanıyla verilir, `-MindyLibrary` gibi
  (`MindyUITests/Launch.swift`). Terminale `typeText` yerine yapıştırarak
  yazılır, çünkü bu Mac'te `typeText` `i` harfini düşürüyor. İki şey
  denenmedi: testin terminalin çıktısını nasıl okuyacağı, ve sandbox'taki
  runner'ın terminale yapıştırıp yapıştıramayacağı.
- `EVAL test=e2e: View menüsünden açılan terminal panelinde sahte komut
  çalışıyor ve çıktısı görünüyor; terminal paneli alta alınıp app yeniden
  açılınca altta duruyor`

#### T24'ün sonucu (2026-12-10)

- Settings'teki Claude komutu alanı T25'e kaldı. T24'te onu okuyan bir şey
  yok, ilk kullanan T25.
- Build: SwiftTerm, build sırasında kendi programını çalıştıran bir plugin
  taşıyor. `xcodebuild` plugin'e güvenilmeden düşüyor. Kullanıcı Xcode'da bir
  kez "Trust & Enable" dedi. Güven
  `~/Library/org.swift.swiftpm/security/plugins.json`'a yazıldı, ondan sonra
  `xcodebuild` de geçti. SwiftTerm'ün sürümü değişince güvenin yeniden
  sorulup sorulmadığı doğrulanmadı.
- `xcodebuild`, SwiftTerm'ün pin'lerini `MindyCore/Package.resolved`'a
  yazıyor. Dosyanın değişme zamanı o build'in zamanıyla aynıydı. h,
  swift-argument-parser ve swift-png de pin'li. SwiftTerm'ün
  `Package.swift`'inde swift-png sadece Linux, Windows, WASI ve Android
  için, swift-argument-parser sadece `termcast` aracı için. Debug build'in
  `Mindy.debug.dylib`'inde `ArgumentParser`, `PNG`, `LZ77` ve `h`
  modüllerinin sembolü yok (`nm`, her biri 0 satır).
  `tools/release.sh` bu üçünü Credits kontrolünde atlıyor, SwiftTerm
  `Mindy/Credits.html`'e girdi. Release build'de `nm` ile bakılmadı.
- SwiftTerm'ün `performKeyEquivalent(with:)`'ı `public`, `open` değil. Yani
  override edilemiyor. ⌘'siz tuşları terminali saran view yakalıyor.
  SwiftTerm'ün kendi kodundaki not da AppKit'in tuşu penceredeki her view'a
  sunduğunu söylüyor. T20'nin deneme app'iyle ölçüm koşulmadı, Mac boşta
  değildi. Tuşun menüden önce terminale gittiğini UI testi gösterecek
  (`TerminalTests`).
- Terminalin yazısı accessibility'de okunuyor: Mindy terminal view'ının
  değerini SwiftTerm'ün public `getBufferAsData()`'sından veriyor.
- Shell `-zsh` adıyla başlayınca hem login hem etkileşimli. `-l`
  gerekmiyor. Bir pty'de `[[ -o login ]]` ve `[[ -o interactive ]]` ile
  görüldü.
- Etkileşimli login zsh SIGHUP'la 3 saniye içinde kapandı, SIGTERM'le
  kapanmadı. SwiftTerm'ün `terminate()`'i SIGTERM gönderiyor. Mindy bu
  yüzden SIGHUP gönderiyor.
- `MindyCore`'da `TerminalShell`: shell'in ortamı ve login adı. Testi
  `TerminalShellTests`. Toplu mutation run'ında 7 mutant'ın 7'si öldü. Biri
  toplu run'da build olmamıştı. Tek başına koşunca
  `aShellIsStartedUnderItsNameWithADash` kırmızı oldu.
- UI testleri yazıldı, build oluyor, koşulmadı: `TerminalTests`. Script
  `/bin/sh` ile koşuyor ve tuşların byte'larını `cat -v` ile gösteriyor.
  Shell'in kapandığını, script'in SIGHUP'ta yazdığı dosya gösteriyor.
  Script, açıldığı klasörün adının sonunu yazıyor. Böylece shell'in
  haritanın klasöründe açıldığını da gösteriyor.
- Devir notu, tuval komutlarının testinin `CanvasCommand.allCases`'i
  tarayacağını söylüyordu. Taramıyor: `CanvasCommand` app'te, UI testi onu
  okuyamıyor. Test bugünkü üç tuşa (Tab, Return, Delete) adıyla basıyor.
  Dördüncü bir tuval komutu bu testin dışında kalır.
- Tuval artık her zaman bir `NSSplitView`'ın içinde. Alt yerleşim için. Fit,
  mini harita ve ortalama UI testleri bundan sonra koşulmadı.

### T25. Claude'u başlatmak, hook'lar ve undo

- **Arayüz:** Claude komutu Settings'ten gelir, varsayılanı `claude`. Mindy
  sonuna şunları ekler: `--mcp-config`, `--settings` (hook'lar ve
  `mcp__mindy__*` izni), `--append-system-prompt` (T26) ve `--session-id`
  ya da `--resume`.
- Komut bulunamazsa terminal paneli kurulum sayfasını ve Settings'teki alanı
  gösterir. "Start Claude" düğmesi shell meşgulken kapalıdır.
- UserPromptSubmit hook'u "Claude çalışıyor", Stop hook'u "bitti" der. Araç
  çubuğundaki buton bunu gösterir. Pencere kapanırken Claude çalışıyorsa
  önce sorulur.
- Undo: bir istekte Claude'un yaptıkları tek adım, "Undo Claude".
  `MindMapDocument`'ta adımı açan `change(to:named:)` ve son adımın içinde
  değiştiren `amend(to:named:)` var. `amend` bir kayıttan sonra yeni bir
  adım açıyor. Claude çalışırken kullanıcı kaydederse isteğin iki adıma
  bölünmesinin kabul edilip edilmeyeceği task'ta kararlaştırılır.
  - `amend` son adımın kimin olduğuna bakmıyor. Araya kullanıcının bir adımı
    girdiyse Claude'un değişikliği onun içine girer. Adımın sahibini bu
    yüzden aşağıdaki MindyCore mantığı tutar.
  - Mindy `autosavesInPlace`'i ezmiyor (`Mindy/`'de grep, 0 sonuç). Otomatik
    kaydın `isDocumentEdited`'ı sıfırlayıp `amend`'i yeni bir adıma zorlayıp
    zorlamadığı denenmedi.
- Adımın ne zaman açılıp kapandığı `MindyCore`'da durur. Kullanıcının bir
  değişikliği adımı kapatır. Stop gelmezse adım, sonraki istekte ya da
  kullanıcının ilk düzenlemesinde kapanır.
- Değişiklik vurgusu: Claude'un eklediği ve değiştirdiği node'lar birkaç
  saniye işaretlenir. Ekran sadece ilk değişiklik görünmüyorsa oraya kayar.
  Seçim değişmez.
- MCP ayarındaki adres `localhost` değil `127.0.0.1` olur, çünkü sunucu
  sadece IPv4'te dinliyor (T23).
- Session: dosya yolu ile session'ın eşlemesi `Library.json`'un yanında bir
  dosyada durur. Devam edemezse yeni bir session başlar. Kaydedilmemiş
  harita ilk kayda kadar hatırlanmaz.
- `EVAL test=model: istek açıkken gelen değişiklikler tek adım; kullanıcının
  değişikliği adımı kapatıyor; Stop gelmeyince sonraki istek adımı kapatıyor`
- 2026-12-10'da, T24'ün UI testleri koşulmadan önce, sadece model yazıldı:
  `ClaudeRequests`, testi `ClaudeRequestsTests`. Toplu mutation run'ında 6
  mutant'ın 5'i ilk koşuda öldü. Stop'un adımı kapatmasını silen mutant
  yaşadı. Testlerde Stop'tan sonra hep yeni bir istek geliyordu, o da adımı
  kapatıyordu. Stop'tan sonra istek olmadan gelen değişikliğin yeni adım
  açtığı eklendi, mutant öldü. Undo ve redo da kullanıcının değişikliği
  sayılır: Claude'un sonraki değişikliği geri alınmış bir adıma girmemeli.

#### T25'in planı (2026-12-10)

Sembolleri 2026-12-10'da grep'lendi. Planın kodlanırken değişen yerleri
aşağıda, "T25'in sonucu"nda.

- **Hook'lar sunucuya:** `MCPServer` `POST /hooks`'u da alır, aynı anahtarla.
  Olaylar SessionStart, UserPromptSubmit, Stop ve Interrupt. Sunucu olayı
  `MapHost.claudeHook(_:)`'a verir (`ClaudeHook`), sonra gövdesiz 204 döner.
- **Dosyalar ve komut:** `MindyCore`'da `ClaudeLaunch`. MCP ayarı
  (`127.0.0.1`, anahtar), `--settings` (dört hook ve `mcp__mindy__*` izni)
  ve komut satırı. Shell'e verilen: `-i -c '<komut satırı>; exec <shell> -l
  -i'`, T20'deki gibi. Shell'in pid'i `exec`'te değişmez.
- **Session'lar:** `MindyCore`'da `ClaudeSessions`: dosya yolu → SessionStart
  hook'unun bildirdiği session id ve transcript yolu. `Library.json`'un
  yanında `Sessions.json`.
- **Claude başladı mı:** shell'in boşta olduğu, pty'nin ön plandaki süreç
  grubunun shell olmasından okunur (`tcgetpgrp`).
- **Undo:** `MindMapDocument` `MapHost` olur. Claude'un değişikliği
  `ClaudeRequests.claudeChanges()`'e göre yeni adım ("Claude") açar ya da
  son adıma girer. Kullanıcının her değişikliği, undo ve redo dahil,
  `userChanged()`'i çağırır: `change(to:named:)` ve `amend(to:named:)`.
  Claude'un yolu bunu çağırmaz.
- **Değişiklik vurgusu:** `MindyCore`'da `changedNodes(since:)`, tuvalde
  `CanvasLayer.highlighted`.
- **Settings:** Claude komutu alanı, defaults'ta `ClaudeCommand`. UI testi
  sahte komutu `-ClaudeCommand <komut>` ile verir.
- **E2E:** sahte komut bir `sh` script'i. Mindy'nin verdiği dosyaları
  `plutil` ile okur, hook komutlarını `sh -c` ile çalıştırır, `curl` ile
  iki `change_map` gönderir. Harita değişir, tek ⌘Z hepsini geri alır.
- `EVAL test=e2e: sahte komut, Mindy'nin verdiği MCP ayarıyla sunucuya bir
  değişiklik listesi gönderiyor ve iki hook'u çağırıyor; harita değişiyor,
  tek bir ⌘Z hepsini geri alıyor`

#### T25'in sonucu (2026-12-10)

- Kararlar `docs/kararlar.md`, "T25'te kullanıcıya sorulmadan seçilenler"de.
  Anahtar, kararın dediği gibi environment değişkeninde değil, dosyaların
  içinde. Gerekçesi orada.
- **Planda değişenler:**
  - Esc'te Stop gelmiyor (T20). Claude Code'un dökümanına göre 2.1.335'ten
    beri Esc'te `Interrupt` hook'u çalışıyor. Bu Mac'teki sürüm 2.1.341.
    Hook'lara Interrupt eklendi, isteği o bitiriyor. Gerçek Claude'la
    denenmedi, çünkü bir istek göndermek gerekiyor.
  - `--resume <id> || <komut> --session-id <id>` zinciri kullanılmadı. Normal
    bir çıkış sıfırdan farklı kodla biterse zincir ikinci bir Claude
    açardı. Onun yerine `--resume` sadece SessionStart'ın bildirdiği
    transcript dosyası durunca veriliyor.
  - Hook'lar shell'in değişkeninden değil, dosyadaki anahtarla gidiyor.
- **Ölçülenler (2026-12-10, pty'de, istek gönderilmeden, maliyetsiz):**
  - `-zsh -i -c` ve `-bash -i -c` (bash 3.2) komutu kendi süreç grubunda
    ön plana koyuyor. Komut bitip `exec` olunca ön plandaki grup shell'in
    kendisi. Elle yazılan bir komut da kendi grubunda.
  - Etkileşimli `claude --resume <bilinmeyen id>` "No conversation found
    with session ID: …" yazıp exit 1 ile çıkıyor.
  - Güven sorusu her şeyden önce geliyor. Bu Mac'teki `claude` bir zsh
    fonksiyonu ve başka bir config klasörü kullanıyor. O klasör repo'ya
    güvenmediği için soru çıktı. Soru cevaplanmadı.
  - Claude'un grubuna giden SIGHUP onu kapatıyor (exit 129). Burada bir de
    "shell'e giden SIGHUP Claude'u kapatmıyor" yazıyordu. Review'den sonraki
    ölçüm bunu tekrarlamadı ("Üçüncü turun review'ü").
  - Claude Code 2.1.341, `ClaudeLaunch`'ın dosyalarının elle yazılmış
    kopyasını kabul etti. MCP ayarındaki adrese anahtarla iki istek geldi.
    SessionStart hook'u doğru anahtarla geldi, `source: startup`. Bildirdiği
    session id verilen id'ydi. Transcript dosyası o anda yoktu.
- **Testler:**
  - `ClaudeHookTests`, `ClaudeLaunchTests`, `ClaudeSessionsTests`,
    `MapChangesTests`, ve `CanvasTests`'te vurgunun testi. Beklenen JSON ve
    argümanlar elle yazıldı. `ClaudeLaunchTests` üretilen hook komutunu
    `/bin/sh` ile gerçek sunucuya karşı çalıştırıyor.
  - Toplu mutation run'ı: hook yolu 8, `ClaudeLaunch` 10, `ClaudeSessions`
    3, `changedNodes` 3, vurgu 4 mutant. Hepsi öldü. İlk koşuda iki şey
    çıktı. `changedNodes`'un ilişki link'lerini saymasını silen mutant
    yaşadı: testteki ilişki link'i zaten yapı link'i alan bir node'a
    gidiyordu, test düzeltildi. Üç mutant'ın işareti bir string'in içine
    düşmüştü, işaret satır sonuna alınıp yeniden koşuldu.
  - `-o /dev/null`'ın silinmesini sadece komutun yazısının eşitliği
    yakalıyor. Mindy'nin sunucusu gövde göndermediği için curl zaten bir
    şey yazmıyor.
  - `ClaudeTests`'teki iki UI testi 2026-12-10'da, T26'dan sonra geçti.
    Undo adımı ve kapatırken soru çalıştırıldı. İlk koşuda düşmelerinin
    sebebi "T26'nın sonucu"nda.
  - App'teki parçaların (undo adımı, kapatırken soru) testi sadece bu UI
    testleri. Şeridin ve "Start Claude"ın testi review'den sonra geldi
    ("Üçüncü turun review'ü").
- **Doğrulanmadı:**
  - Vurgu ve Settings alanı app'te hiç çalıştırılmadı (`HANDOFF.md`'deki
    elle kontroller).
  - Çıkarken (⌘Q) Claude çalışıyorsa sorulması. Denenmedi.
  - Kaydın completion'ının main thread'de çağrıldığı. Mindy dosyayı
    main thread'de yazıyor.
  - Shell startup dosyalarını 2 saniyeden uzun okursa şerit Claude
    başlamadan bir an görünür. Bu Mac'te etkileşimli zsh 0,75 saniyede,
    soğuk açılışta 1,55 saniyede açıldı (`/usr/bin/time`, üç koşu). O
    durumda session'ın unutulmasını SessionStart geri alıyor.

### T26. Rehber, kurallar ve gerçek Claude testi

- `Mindy/MapGuide.md` app'in bundle'ında durur. XcodeGen onu bugün de
  Resources'a koyuyor. 2026-12-09'da `xcodegen generate`'ten sonra
  `project.pbxproj`'de "MapGuide.md in Resources" satırı vardı.
- Rehberin çekirdeği her session'da `--append-system-prompt` ile gider.
  Hemen ardından kullanıcının
  `~/Library/Application Support/Mindy/MapRules.md`'si gelir, çakışırsa
  kullanıcının kuralı kazanır. Ayrıntı, `read_guide` harita aracıyla harita
  türüne göre bölüm bölüm okunur.
- Bir test, `docs/harita-ilkeleri.md` ile `Mindy/MapGuide.md`'nin aynı
  kural kodlarını tanımladığını, ve her referansın tanımlı bir koda
  gittiğini kontrol eder. Taban testi (floor): iki dosyada da en az bir kod
  bulunuyor.
- Gerçek Claude testi `MINDY_CLAUDE_COMMAND=<komut>` verilince koşar,
  verilmezse atlanır. Boş bir haritaya sabit bir istek verir. İstek odak
  sorusunu, okuyucuyu ve harita türünü de söyler. Kontrol: bir merkez node,
  en az bir yapı link'i ve tek bir undo adımı. Testin nerede koşacağı
  task'ta seçilir.
- Bu task bitince:
  - `CLAUDE.md`'ye gerçek Claude testinin komutu ve turun kod isimleri;
  - `README.md`'ye terminal paneli, ve Claude Code'un isteğe bağlı olduğu;
  - `SECURITY.md`'ye yerel sunucu, ve haritanın yazılarının Claude'a
    gittiği.
- `EVAL test=kontrat testi: iki dosya aynı kural kodlarını tanımlıyor; bir
  kod bir dosyadan silinince test kırmızı`
- `EVAL test=uçtan uca: gerçek Claude, sabit istekle boş haritada bir merkez
  node ve yapı link'leri kuruyor, hepsi tek undo adımı`

#### T26'nın sonucu (2026-12-10)

- **Planda değişenler:**
  - Kurallar komut satırına yazılmıyor, dosyayla gidiyor:
    `--append-system-prompt-file "$MINDY_PROMPT"`. Flag `claude --help`'te
    kendi satırında yok, sadece başka flag'lerin açıklamasında geçiyor. Bu
    yüzden denendi: olmayan bir dosya verilince hem `-p` hem etkileşimli
    Claude Code 2.1.341 "Append system prompt file not found" yazıp exit 1
    ile çıktı. İstek gönderilmedi.
  - Rehberin çekirdeği `MapGuide.md`'de "## Process"ten önceki her şey:
    giriş, terimler ve Core. Gerisini Claude `read_guide` aracıyla okur.
    Harita türü verirse sadece o türün bölümü gelir. Süreç, kurallar ve
    kontrol listesi her zaman gelir (`MapGuide`).
  - Gerçek Claude testi app'te değil, `MindyCore`'da koşuyor:
    `RealClaudeTests`. Claude Code `-p` ile, gerçek sunucuya, gerçek hook'lara
    ve `ClaudeRequests`'e karşı koşuyor. Ekranı istemiyor. App'teki undo
    yığınını `ClaudeTests` kontrol ediyor, sahte bir Claude'la. Bu test
    değişikliklerin tek isteğe düştüğünü kontrol ediyor.
  - Test boş bir klasörde koşar, repo'nun `CLAUDE.md`'si isteğe karışmasın
    diye. `--strict-mcp-config` kullanıcının öteki MCP sunucularını dışarıda
    tutar. `--max-budget-usd` harcamaya üst sınır koyar: önce 1, 2026-12-11'den
    beri 10 dolar.
  - Test ayrıca Claude'un `read_guide`'ı çağırdığını kontrol ediyor. Çekirdeğin
    Claude'a ulaştığının tek kanıtı bu: Core 2 Claude'a rehberi okumasını
    söylüyor.
- **Testler:**
  - `MapGuideTests`: bölme ve kullanıcının kuralları, elle yazılmış küçük
    bir rehberle. App'in rehberinin çekirdeği ve harita türleri. İki
    dosyanın aynı kodları tanımladığı kontrat testi.
  - `MCPServerTests`: araç listesinde `read_guide` ve türlerin listesi,
    bir tür ya da hepsi, tanınmayan tür ve argüman.
  - `MCPNetworkTests`: `read_guide` da anahtarsız ve `Origin`'li isteklere
    kapalı.
  - `ClaudeTests`: sahte Claude kendisine verilen kural dosyasını ve
    `read_guide`'ın cevabını saklıyor. Test, dosyanın çekirdekle başlayıp
    kullanıcının kuralıyla bittiğini, cevabın Plan bölümünü verip Decision
    bölümünü vermediğini kontrol ediyor. Rehberin app'in bundle'ından
    okunduğunu da bu test kontrol ediyor; `MapGuideTests` dosyayı repo'dan
    okuyor.
  - Toplu mutation run'ında 16 mutant'ın 16'sı öldü: bölme 6, iki dosyanın
    kodları 4, `read_guide` 4, komut satırı 2.
  - `RealClaudeTests` sahte bir Claude'la altı davranışla koşuldu, para
    harcanmadan. İyi davranış geçti. Yapı link'i olmayan, iki isteğe
    bölünen, hiç değişiklik yapmayan, rehberi okumayan ve hata veren
    davranışların her biri testi kırmızı yaptı.
- **Bulunanlar:**
  - `ClaudeTests` ilk koşuda düştü. Panel kullanıcının shell'ini açıyor,
    shell de `.zshrc`'yi okuyor. Bu Mac'te `.zshrc` PATH'e Dropbox'taki bir
    klasörü koyuyor. Shell onu açarken macOS Mindy adına izin sordu. TCC
    log'unda "Prompting for access to indirect object Dropbox by Mindy"
    satırı vardı. UI testleri artık panele `/bin/sh` veriyor
    (`-MindyTerminalShell`).
  - Kullanıcı da aynı soruyu görecek: shell'i korunan bir klasöre
    dokunursa macOS ilk seferde Mindy için izin sorar. Her terminal app'i
    için de böyle.
  - Takılan shell'de app'in açık dosyaları da vardı (Metal kütüphaneleri,
    `lsof`). SwiftTerm'in açtığı shell app'in dosya tanıtıcılarını
    devralıyor. Bir zararı görülmedi, düzeltilmedi.
  - `ClaudeTests`'te Edit menüsü Escape'le kapatılınca hemen ardından gelen
    ⌘Z haritayı geri almadı. Menüdeki "Undo Claude"a tıklamak aldı. Test
    artık menüye tıklıyor, redo'yu klavyeyle yapıyor. ⌘Z'nin neden
    gitmediği doğrulanmadı. `TerminalTests`'te terminaldeki ⌘Z haritayı
    geri alıyor.
- **Bütün UI suite'i** (2026-12-10, T26'dan sonra): 82 testin 81'i geçti.
  Düşen test suite'in ilki, `CanvasTests`'te tıklama testiydi. Node'un
  üstünde `com.apple.UserNotificationCenter`'dan bir pencere vardı. Bu,
  önceki `ClaudeTests` koşusundan kalan Dropbox izni sorusuydu. Test tek
  başına koşunca geçti. T21'in o güne kadar koşulmamış iki link yazısı testi
  bu koşuda geçti.
- Gerçek Claude testinin ilk koşusu "Üçüncü turun review'ü"nde.

## Üçüncü turun review'ü (2026-12-10)

İlk turda reviewer T24–T26'ya birlikte baktı: 7 BLOCKER, 7 NOTE.

- **Düzeltilenler:**
  1. Hook'un bildirdiği session id, `--resume`'la shell'in komut satırına
     tırnaksız giriyordu. Artık sadece UUID olan bir id kabul ediliyor: hook'ta
     ve `ClaudeLaunch.session(continuing:)`'te.
  2. Anahtar hook komutunun argümanındaydı. Mac'in başka bir kullanıcısı onu
     `ps` ile okuyabiliyordu. Hook artık header'ları bir dosyadan okuyor
     (`MINDY_HOOK_HEADERS`). Claude Code 2.1.341 ile istek göndermeden
     denendi: SessionStart hook'u dosyadaki anahtarla geldi.
  3. Terminal ayrı penceredeyken harita penceresinde açık kalan bir başlık
     editörü ya da özellik panelinde yarım kalan bir yazı, Claude'un
     değişikliklerini süresiz bekletiyordu. Terminalin penceresi öne gelince
     ikisi de yazıldığı gibi uygulanıyor. İki UI testi var: başlık ve web
     adresi.
  4. Undo adımının app'teki bağlantısını test eden bir UI testi yoktu. Yeni
     test gerçek bir hata buldu. AppKit, bir olayın dışında açılan undo
     grubunu ancak bir sonraki olayda kapatıyor. Bu yüzden Claude'un bir
     istekteki değişikliği, sonraki isteğin değişikliğiyle aynı adıma
     giriyordu. Claude'un adımı artık açıldığı anda kapanıyor
     (`MindMapDocument`, `stepNow`).
  5. Stop'ta isteğin bitmesi, Claude'un çıkması, şerit ve "Start Claude"
     için UI testleri yazıldı. `canClose`'un comment'i artık çıkışı anmıyor,
     çünkü çıkışta denenmedi.
  6. Şeridi ve shell'i izleyen timer'ı yeni UI testi çalıştırıyor. Vurgu ve
     Settings alanı app'te doğrulanmadı. Settings alanının UI testi
     yazılmadı. Test komutu launch argümanıyla veriyor, ve argüman
     kullanıcının ayarından önce okunuyor. Alan da kullanıcının gerçek
     ayarına yazıyor. Terminal panelinin yerindeki gibi, key'in adını
     testin vermesi bunu çözerdi.
  7. `docs/kararlar.md`'deki bayat satırlar ve `CLAUDE.md`'deki "iki dosya".
- **Mutation:**
  - `MindyCore`: 8 mutant'ın 8'i öldü. UUID kontrolleri 2, Claude'a giden
    dosyalar ve hook komutu 6.
  - UI: 11 mutant'ın 10'u öldü. Harita penceresinin klavyeyi bırakmasını
    silen mutant'ı web adresi testi yakaladı. Başlık testi yakalamadı,
    çünkü başlık editörünü tuval kendisi kapatıyor.
  - Yaşayan mutant, terminal kapanırken ön
    plandaki işe giden ayrı SIGHUP'ı siliyordu. Testteki sahte Claude bu
    SIGHUP olmadan da kapandı, hem `/bin/sh`'la hem zsh'le. T25 gerçek
    Claude'un shell kapanınca açık kaldığını yazıyordu. Pty'de, istek
    göndermeden yeniden ölçüldü (2026-12-10): shell'e giden SIGHUP gerçek
    Claude'u da kapattı. Bu, güvenilen klasörde de, güven sorusunda bekleyen
    Claude'da da böyleydi. zsh'te `setopt NO_HUP` açıkken sahte Claude yine
    kapandı. Buradan, shell bitince ön plandaki işe SIGHUP'ı macOS'un
    gönderdiği anlaşılıyor.
    Ayrı SIGHUP silindi.
- **Doğrulanmadı:** ilk turdan sonra bu liste toolbar ikonunu, node
  sürüklerken beklemeyi, adsız haritanın session'ını ve anahtarın
  silinmesini sayıyordu. Güncel hali aşağıda, "Kullanıcının kararları".
- `stepNow`'da bir undo grubu zaten açıksa adımı eskisi gibi açan bir dal
  vardı. İkinci tur ona ulaşan bir yol bulamadı, dal silindi. Bir grup açıkken
  Claude'un değişikliği gelirse değişiklik o grubun içine girer. Bunun olduğu
  bir yol bilinmiyor.

- **İkinci tur** (sadece düzeltmeler ve ilk turun kapanışı): 6 BLOCKER, 3
  NOTE. İlk turun 1, 2 ve 3. bulgusu kapandı, 4'ü ana yolda kapandı, 5 ve
  6'sı kısmen kapandı. Yeni bulunanlar:
  - `docs/kararlar.md` silinen SIGHUP'ı hâlâ anlatıyordu. Düzeltildi.
  - Session id'nin UUID kontrolünü ve anahtarın komutlarda olmadığını
    sadece birim testleri koruyordu. `ClaudeTests`'e dışarıdan bakan iki
    kontrol eklendi. Mindy'nin Claude'a verdiği ayar dosyası anahtarı
    içermiyor. Hook'tan ya da `Sessions.json`'dan gelen bozuk bir id komut
    satırına ulaşmıyor. `ClaudeLaunch.session(continuing:)`'daki kontrolü
    silen mutant'la bozuk id'deki `touch` komutu gerçekten çalıştı.
  - `stepNow`'un testsiz dalı silindi (yukarıda).
  - Mutation: anahtarı hook komutuna geri koyan, hook'taki ve
    `ClaudeLaunch.session(continuing:)`'daki UUID kontrolünü silen 3
    mutant'ın 3'ü öldü.
- **Bilinen sınır:** Şerit ve "Claude çıktı" bilgisi, saniyede bir bakan
  timer'dan geliyor. Bir saniyeden kısa sürede başlayıp istek açıp çıkan bir
  Claude'u timer görmüyor, istek açık kalıyor. Şerit testi bunu ilk
  koşularında yakaladı. Test artık ikinci Claude'a istek açtırmıyor. Gerçek
  Claude'un bu kadar kısa yaşaması beklenmiyor.
- **Kullanıcının kararları (2026-12-11):** İkinci turun "testi yok"
  bulguları ilk turdakiyle aynı türdü. Yeni tur açılmadı, kullanıcı seçti:
  - İki davranışa UI testi yazıldı. Kullanıcı başlık yazarken Claude'un
    değişikliği bekliyor, yazma bitince geliyor. Kapanan pencerenin
    anahtarı 401 alıyor. Bekleme kapatılınca ilk test kırmızı oldu. Anahtar
    için iki mekanizma var: sunucu pencereyi zayıf referansla tutuyor, ve
    pencere kapanınca kayıt siliniyor. Birini silen mutant'ta test yeşil
    kaldı, ikisini birden silince 200 aldı ve kırmızı oldu.
  - Review'ün dört kod önerisi uygulandı. "Start Claude" yarım satırı
    siliyor: şerit testi önce "echo half" yazıyor, silme kaldırılınca test
    kırmızı oluyor. Terminal penceresi klavyeyi sadece açık bir
    düzenlemeden alıyor: yeni testte arama kutusu klavyeyi tutuyor, mutant
    kırmızı. Sunucu açılamazsa yeniden deneniyor, ve port beklenirken
    kapanan pencere shell başlatmıyor. Bu ikisinin testi yok: testte
    sunucunun açılamamasını ya da portun gecikmesini sağlamanın yolu yok.
  - Dört döküman düzeltmesi: GLOSSARY'de "İstek", `CLAUDE.md`'de
    `-MindyMapRules`, `SECURITY.md`'deki liste, `RealClaudeTests`'in
    comment'i.
  - Hâlâ doğrulanmadı: toolbar ikonu, node sürüklerken bekleme, adsız
    haritanın kaydedilince session'ı yazması, vurgu, Settings alanı,
    Claude çalışırken ⌘Q'da sorulması.
  - Bütün UI suite'i: 91 testin 88'i geçti. Düşen üç test (yeni arama
    testi ve iki `ContentTests` testi) arka arkaya koştu. Birincisinin
    sırasında başka bir app'in ekranı kaplayan penceresi öne geldi, XCUITest
    onu "interrupting element" diye yazdı. Üçü de tek başına koşunca geçti.
- **Gerçek Claude testi** (2026-12-11, kullanıcının hesabıyla): düştü,
  1,03 dolar harcadı. Claude rehberi `read_guide` ile harita türünü vererek
  okudu, haritayı okudu ve rehbere uygun bir ilk `change_map` hazırladı:
  merkez node, notta odak sorusu ve okuyucu, altında node'lar. Ama
  kullanıcının Claude Code ayarlarında advisor açık. Claude değişikliği
  göndermeden önce advisor'a danıştı, bütçe o turda 1 doları geçti ve
  Claude Code `change_map`'i çalıştırmadan durdu. Haritada hiçbir şey
  yok. Sebep transcript'ten okundu. Test artık `--no-session-persistence`
  veriyor, kullanıcının Claude Code klasörüne transcript bırakmasın diye.
  Transcript'teki çağrılar fiyatlanınca: Claude'un dört çağrısı 0,512499,
  advisor'ın tek çağrısı 0,516416 dolar tuttu. İkisi de Claude Code'un
  model başına verdiği tutarla aynı.
- **Kullanıcının kararı (2026-12-11):** Testin üst sınırı 10 dolar. Test her
  model çağrısının token'larını ve dolarını `.build/real-claude/<zaman>/costs.tsv`'ye
  yazıyor. Dolar, `claude-api` skill'inin fiyat tablosundan hesaplanıyor.
  Tablo dosyanın sonunda Claude Code'un kendi tutarıyla yan yana duruyor.
  `ClaudeCostLogTests` ilk koşunun token'larıyla bu toplamın Claude Code'un
  tutarına eşit olduğunu kontrol ediyor. Toplu mutation run'ında 7 mutant'ın
  7'si öldü. Test 10 dolarla henüz koşulmadı. Kullanıcı şimdilik
  koşmamayı seçti.
  - 2026-12-12'de test 10 dolarla koştu ve tam bu log yüzünden kırmızı
    oldu: `stream-json` çağrı başına doğru token vermiyor. Log artık model
    başına satır yazıyor. Ayrıntı aşağıda, "Yayın hazırlığı (2026-12-12)".
  - Log kodu ve testleri son review turunun dışında kaldı, review'den
    geçmedi.
- **Üçüncü ve son tur** (2026-12-11, ikinci turun kapanışı ve yeni kod): 3
  BLOCKER, 5 NOTE. İkinci turun 1, 2, 3 ve 6. bulgusu kapandı. 4'te
  kullanıcının seçtiği iki test de kapandı. Üç BLOCKER'ın üçü de aynı
  türden: app'te testi olmayan davranış. Bu tür üç turdur geldiği için yeni
  tur açılmadı, kullanıcı karar verdi:
  - Sunucu açılamazsa sonraki panelin yeniden denemesi (`Claude.port()`), ve
    port beklenirken pencere kapanırsa shell'in başlamaması
    (`TerminalPanel.hasEnded`): doğrulanmadı. Reviewer'ın önerisi:
    yeniden deneme `MindyCore`'a taşınırsa birim testi yazılabilir.
  - Yukarıdaki "Hâlâ doğrulanmadı" listesinin altısı da kullanıcının
    kararıyla doğrulanmadı: toolbar ikonu, node sürüklerken bekleme, adsız
    haritanın session'ı, vurgu, Settings alanı ve ⌘Q'da sorulması.
    2026-12-12'de altısı da elle denendi: aşağıda, "Yayın hazırlığı".
  - NOTE'lardan üç döküman düzeltmesi yapıldı: ölçülmeyen SIGHUP cümlesi
    (`docs/kararlar.md`), Interrupt hook'u (GLOSSARY) ve kontrolün adı
    (yukarıda).
  - Kullanıcının yapılmamasını seçtiği NOTE: Yerel sunucunun dinleyicisi ne
    açılıp ne de hata verip arada kalırsa `Claude.port()` hiç dönmüyor.
    Terminal paneli o zaman ne Claude'u ne de düz shell'i başlatır.
    Dinleyicinin loopback'te böyle kalabildiği doğrulanmadı. Hata veren
    dinleyici `cancel()` edilmeden yenisiyle değiştiriliyor.

## Plan sonu review (2026-12-06)

T1–T13'ün tamamına üç reviewer baktı. Biri modele, formatlara ve içe
aktarmaya, biri yerleşime, tuvale ve dışa vermeye, biri app'e ve UI
testlerine baktı.

### Bulunup düzeltilen

- Kendi yerleşimi logic sol olan bir node'un katlama rozeti sağa
  çiziliyordu. Taraf artık node'un kullandığı yerleşimden geliyor
  (`layout(of:places:)`). Testi
  `aFoldedNodeShowsHowManyNodesItHidesOnTheSideItsTargetsGo`.
- Insert Image ile eklenen çok ince bir resim, örneğin 1 × 700 piksel,
  kaydediliyor ama dosya bir daha açılmıyordu. Resim 320 noktaya küçülünce
  kısa kenarı 0'a yuvarlanıyordu. Artık her kenar en az 1 nokta. Testi
  `anImageShrunkBelowAPointKeepsOnePointAndTheMapOpensAgain`.
- XMind'da, node olarak alınmayan bir şeye ya da başladığı node'a giden bir
  ok dosyanın hiç açılmamasına yol açıyordu. Artık o ok atlanıyor ve
  raporlanıyor (`docs/kararlar.md`). Testleri
  `aRelationshipToATopicThatIsNotImportedIsSkippedAndReported` ve
  `aRelationshipFromATopicToItselfIsSkippedAndReported`.
- Inspector'da yazılmakta olan not ya da web adresi Cmd-S'te dosyaya
  yazılmıyordu. Alan klavyeyi bırakana kadar bekleniyordu. Artık kaydetmeden
  önce uygulanıyor. Testi `testAWebAddressOrANoteStillBeingTypedIsSaved`.
  Not yazılırken pencere kapatılınca kaydetmek soruluyor, ve Save notu
  dosyaya yazıyor. Bunu `testClosingTheWindowWhileANoteIsBeingTypedAsksToSaveIt`
  pinliyor. Kaydetmenin neden sorulduğu doğrulanmadı.
- Draw Link iki kez seçilince artı imleci iki kez açılıyordu, link çizimi
  bitince de imleç artı kalıyordu. Testi yok, çünkü imleç UI testinden
  görünmüyor. Kullanıcı 2026-12-07'de bunu testsiz bırakmayı seçti.
- Kütüphane dosyası yazılamazsa hata sessizce yutuluyordu. Değişiklik
  bellekte kalıyor, dosyaya girmiyordu. Artık bir kez uyarı çıkıyor, ve
  Mindy yeniden açılana kadar kütüphane yazılmıyor. Testi
  `testALibraryThatCannotBeWrittenSaysSoOnce`.
- Var olan ama okunamayan bir kütüphane dosyası, örneğin okuma izni
  olmayan bir dosya, "dosya yok" sayılıyordu. İlk değişiklikte dosyanın
  yerine varsayılan kütüphane, değişiklikle birlikte, yazılıyordu. Test bunu
  2026-12-07'de düzeltmeden önceki kodla kırmızı olarak gösterdi. Artık bu
  dosya da içeriği okunamayan dosya gibi korunuyor. Testi
  `testALibraryMindyMayNotReadIsNotOverwritten`.

### Testi eklenen davranışlar

- Dışa verilen link'lerin kalınlığı, kesik deseni ve ucu (T13, "Testler").
- Kutu şekilleri, kenarlık, katlama rozeti ve web adresi ikonu.
- Bir marker'ın kendi ailesindeki marker'ın yerine geçmesi, boş not ya da
  web adresinin silinmesi, aynı biçimdeki run'ların birleşmesi ve boş
  run'ların atılması (`EditingRulesTests`).
- XMind'dan açılmış bir haritanın XMind dosyasının yanına dışa verilmesi.
- Okunamayan kütüphane dosyasının üstüne yazılmaması
  (`testALibraryMindyCannotReadIsNotOverwritten`).
- Map yerleşimli bir node'un katlama rozetinin sağda durması, ve rozetin
  köşe yarıçapı.
- PNG'nin DPI değeri.

### Testi olmayan davranışlar

Bunlar çalışıyor, ama bozulsalar hiçbir test kırmızı olmaz. 2026-12-07'de
kullanıcı, sadece veri kaybettirebilen davranışa test yazılmasını, geri
kalanların burada kayda geçmesini seçti.

- Tuvalde:
  - Tab'ın katlı bir node'u açması;
  - Shift-Return'ün başlıkta yeni satır açması;
  - seçili node'a yazınca başlığın yerine geçmesi;
  - Esc'in sürüklemeyi ve link çizmeyi iptal etmesi;
  - link'e yakın bir tıklamanın, yakınlaştırılmış tuvalde de link'i seçmesi;
  - katlama rozetine çift tıklamanın node eklememesi;
  - Layout menüsü, ve Map seçilince dengenin korunması;
  - Insert Image…;
  - merkez işaretinin kaldırılması;
  - Draw Link iki kez seçilince imlecin bir kez artı olması.
- Inspector'da ve kütüphanede:
  - Reset;
  - link ve arka plan satırları;
  - renk panelinde bir sürüklemenin tek bir geri alma adımı olması;
  - kütüphaneden tema almanın tek bir geri alma adımı olması, ve "Keep
    Map's Copy";
  - paletler;
  - tema adlarının numaralanması;
  - View > Show Inspector;
  - not alanı hâlâ klavyedeyken, Cmd-S'ten sonra Cmd-Z'nin ne geri aldığı.
    Kaydetmek notu bir geri alma adımı olarak uyguluyor. Not alanının kendi
    yazma adımları da aynı geri alma yığınına giriyor (`note.allowsUndo`).
- Dışa vermede bellek yetmeyince gösterilen hata (T13, "Bilinen eksikler").
- Dışa verilen dosyanın atomik yazılması: yazma yarıda kalırsa eski dosya
  bozulmaz. Kullanıcı 2026-12-07'de bunu veri kaybı saymadı. Dışa verilen
  dosya haritanın bir kopyası, ve eski dosyanın değişmesine kullanıcı zaten
  onay vermiş oluyor.

## Yayın hazırlığı (2026-12-12)

Kullanıcının kararları (2026-12-12):

- Yayın, UI suite'inin full run'ı yeşil olduktan sonra ve kullanıcının
  onayıyla yapılır. Ondan önce her şey yerelde hazırlanır.
- Commit'lerdeki e-posta adresi değişmez.
- Gerçek Claude testi ve canlı Claude isteyen elle kontroller yapılır.
- Elle kontrolleri Claude computer use ile yapar.
- Kontrollerin bulduğu iki hata 0.1.0'dan önce düzeltilir.
- Esc için UI testi yazılır.
- Gerçek Claude testi log düzeltmesinden sonra yeniden koşulmaz.

### Gerçek Claude testi

- Kullanıcının hesabıyla, 10 dolar sınırla koştu. Tek bir sorunla düştü:
  maliyet log'u.
- Claude'un davranışı geçti:
  - Araçlar sırayla: `ToolSearch`, `read_guide`, `read_map`, `change_map`,
    `read_map`, `change_map`.
  - SessionStart hook'u ve isteğin hook'ları geldi.
  - Haritada tek merkez node ve yapı link'leri var.
  - İsteğin değişiklikleri tek undo adımı.
- Harcama 1,813396 dolar: Opus 0,717068, advisor (Fable) 1,096328. Kaynak,
  Claude Code'un sonuçtaki `total_cost_usd`'si.
- Log'un düşme sebebi: `stream-json`'daki assistant olayları çağrının
  başındaki usage'ı taşıyor. Output token'ları eksik. Çağrı başına doğru
  token yok.
- Sonuçtaki `modelUsage` model başına doğru. Oradan hesaplanan dolar Claude
  Code'un `costUSD`'siyle kuruşu kuruşuna aynı.
- Log artık `modelUsage`'tan model başına bir satır yazıyor.
- `cacheCreationEphemeral5mInputTokens`, 5 dakikalık 8.219 yazma için 0
  diyordu. Log 5 dakikalık yazmayı, bütün yazmalardan 1 saatlik yazmayı
  çıkararak buluyor.
- `ClaudeCostLogTests` bu koşunun gerçek `modelUsage`'ını kullanıyor.
- Mutation: 3 mutant'ın 3'ü öldü. Mutant'lar 5 dakikalık alanı okuyor,
  fiyatı olmayan modele 0 veriyor ve Claude Code'un tutarını düşürüyordu.
- Doğrulanmadı: yeni log gerçek bir koşuda görülmedi.

### Elle kontroller

Mindy `start.sh`'ın build'iyle açıldı. Kütüphane, kısayollar, session'lar
ve harita kuralları geçici dosyalardan verildi.

1. Panel alttayken pencereyi küçültmek: hata. Panel pencereyle orantılı
   küçüldü. 720 puntoluk pencerede 191 olan panel tam ekranda yaklaşık 630,
   423 puntoluk pencerede yaklaşık 101 oldu. Düzeltildi, aşağıda.
2. Settings'te yanlış komut: geçti, ama bir hata buldu.
   - Alan `ClaudeCommand`'a yazıyor.
   - Yeni haritanın terminali komutu bulamadı. Şerit kurulum, Settings ve
     "Start Claude" düğmeleriyle çıktı.
   - Komut düzeltilince "Start Claude" Claude'u başlattı.
   - Hata: panel sağda, ilk genişliğindeyken mesaj 2 punto genişlikteydi ve
     görünmüyordu. UI testleri mesajın değerini okuduğu için bunu
     görmüyordu. Düzeltildi.
3. Claude çalışırken değişmiş haritayı kapatmak: geçti. Önce "Claude is
   still working" uyarısı geldi, "Close"dan sonra kaydetme sorusu. "Don't
   Save" ile harita da Claude da kapandı.
4. Shell'den `exit`, sonra terminali gizleyip açmak: geçti. Yeni shell
   Claude'u aynı session'la (`--resume`) başlattı. Pencerenin geçici
   klasörü tekti.
5. Claude'a kurallarını sormak: geçti. Claude çekirdeğin kurallarını saydı.
   `MapRules.md`'deki kuralların sonra geldiğini ve kazandığını söyledi.
6. Vurgu: geçti. Claude'un eklediği dört node'da turuncu halka çıktı.

Testi olmayan davranışlardan elle görülenler:

- Adsız harita kaydedilince session'ı yazıldı. `Sessions.json`'da
  dosyanın yolu, session id'si ve transcript'in yolu vardı.
- Node sürüklenirken Claude'un değişikliği bekledi. `change_map`
  16:12:28'de geldi, sonucu fare bırakılınca 16:12:37'de döndü.
- Başlık editörü açık kalınca bekleme süresi doldu. Araç "The user is
  editing the map" döndü, tasarlandığı gibi.
- Toolbar ikonu: Claude boştayken içi boş, çalışırken dolu çizildi.
- Çıkarken sorulması: "Quit Mindy" menüsüyle denendi, ⌘Q tuşuyla değil.
  Computer use aracı ⌘Q'yu göndermiyor. Önce uyarı, sonra kaydetme sorusu
  geldi.
- Hâlâ doğrulanmadı: sunucu açılamazsa yeniden deneme (`Claude.port()`) ve
  port beklenirken kapanan pencere (`TerminalPanel.hasEnded`).

### Esc

- Computer use aracı Esc'i göndermiyor. Arama kutusu temizlenmedi,
  terminaldeki `cat -v` hiçbir şey yazmadı. Esc elle doğrulanamadı.
- `TerminalTests`'in tuş testine eklendi: Esc'ten sonra terminal `^[`
  gösteriyor. XCUITest gerçek bir tuş olayı gönderiyor.
- Esc'i bütün app'te yutan bir event monitor'la test kırmızı oldu.
- Esc `performKeyEquivalent(with:)`'e uğramıyor. Orada Esc'i yutan ilk
  mutant yaşadı, Esc terminale yine ulaştı.

### Bulunup düzeltilenler

- Sağdaki panelde de hata vardı. Panel bir split view item'ı olarak
  ekleniyordu. Pencere panelin en küçük genişliği kadar büyüyor, panel 420
  yerine yaklaşık 245 punto açılıyordu. Pencere daralınca panel de
  küçülüyordu: 659'dan 603'e.
- Panel artık iki yerde de tuvalin split view'ında. Pencerenin boyu
  değişince split view sadece tuvali boyutlandırıyor
  (`splitView(_:shouldAdjustSizeOfSubview:)`).
- Alttaki panelin `setHoldingPriority` satırı silindi. Hata o satır
  dururken de vardı.
- Şerit iki satır oldu (`docs/kararlar.md`, "Terminal paneli").
- Yeni testler:
  - `TerminalTests.testTheTerminalKeepsItsSizeWhenTheWindowIsMadeSmaller`:
    pencere 80 punto küçülünce panel altta boyunu, sağda genişliğini
    koruyor. Pencerenin gerçekten küçüldüğünü de kontrol ediyor.
  - `ClaudeTests.testTheBarOfAClaudeThatDidNotStartShowsItsMessageAndButtonsWhole`:
    panel 420 punto açılıyor. Mesaj ve üç düğme yazıları kadar geniş ve
    panelin içinde. Genişlikleri test sistem fontuyla kendisi ölçüyor.
- Mutation, her mutant ayrı geri alındı:

  | Mutant | Kırmızı olan test |
  |---|---|
  | `shouldAdjustSizeOfSubview` hep true | boyut testi: altta 219'dan 195'e, sağda 419'dan 370'e |
  | Şerit tek satır | şerit testi: iki düğme 2 punto |
  | Sağda `setPosition` yok | şerit testi: terminal hiç görünmedi |
  | Sağda ilk genişlik 300 | şerit testi: 299, 420 değil |
  | Esc'i yutan event monitor | tuş testi: `^[^E` gelmedi |

- Yaşayan iki mutant yanlış yere konmuştu, yerlerine tablodakiler koşuldu:
  - `stack.orientation = .vertical` satırını silmek: şerit yine iki satır
    kaldı.
  - Esc'i `performKeyEquivalent(with:)`'te yutmak: yukarıda, "Esc".
- `TerminalTests` ve `ClaudeTests` koşuldu, 17 testin 17'si geçti. Bütün UI
  suite'i koşulmadı, kullanıcı en sona bıraktı.

### Review

- **İlk tur:** 3 BLOCKER, 9 NOTE. İki BLOCKER "testi yok" türündendi.
- BLOCKER 1: panel açılırken AppKit constraint'lerin bir kısmını
  düşürüyordu. `TerminalTests` ile `ClaudeTests`'in 17 testlik koşusunun
  sonuç dosyasında 84 "Conflicting constraints detected" uyarısı vardı.
  Panelin kutusu split view'a sıfır boyutla ekleniyordu. Artık boyutuyla
  ekleniyor. Aynı iki sınıfın, yeni testle 18 testlik koşusunda uyarı sayısı
  0.
  - Boyut satırı silinince `TerminalTests` ve şerit testinden oluşan 7
    testlik koşuda 39 uyarı geri geldi, testler yine geçti. Sayan komut:
    `xcrun xcresulttool get test-results summary --path <xcresult>`,
    `runtimeWarnings` alanı.
  - Kapanış turu bunu yeniden BLOCKER saydı: satırı bir test korumuyor.
    Kullanıcının kararı (2026-12-12): kod ve test değişmez. UI suite'inin
    full run'ının sonuç dosyasında uyarı sayısına bir kez bakılır, 0
    olmalı.
  - Reviewer'ın sorduğu davranışa assertion eklendi: sağda terminal
    pencerenin altına kadar iniyor, "Start Claude" sağ kenarda.
- BLOCKER 2: panel açılınca pencerenin büyümediğini hiçbir test
  kontrol etmiyordu. Boyut testi artık panel açılırken ve yer değiştirirken
  pencerenin çerçevesini karşılaştırıyor.
- BLOCKER 3: bölme çizgisinin paneli en küçük boyutunda bıraktığını
  hiçbir test kontrol etmiyordu. Yeni test:
  `TerminalTests.testTheDividerLeavesThePanelItsSmallestSize`.
- Kullanıcının seçtiği NOTE'lar (2026-12-12):
  - Panel 420 ve 220 yerine 419 ve 219 açılıyordu, aradaki bölme çizgisinin
    kalınlığı. Düzeltildi. Testler artık yarım punto hassasiyetle bakıyor,
    altta 220'yi de kontrol ediyor.
  - Claude çıkınca şeritte "Install Claude Code…" ve "Settings…"
    görünmüyor. Şerit testine eklendi.
  - Gerçek Claude testinin comment'i ve `CLAUDE.md` "çağrı başına doğru
    token vermiyor" diyor. Toplam tutarın değişkeni `result` oldu, `charged`
    sadece bir modelin tutarı.
- Kullanıcının seçmediği NOTE: Panel artık pencerenin Auto Layout düzenine
  katılmıyor, o yüzden harita penceresinin en küçük genişliği yok.
  Pencere tuval ile panelin toplamından daralırsa tuval sıfıra iner. Bu
  app'te denenmedi.
- Değişiklik gerektirmeyen NOTE'lar:
  - `stack.orientation = .vertical` satırı tek başına bir şey değiştirmiyor
    (yukarıda, yaşayan mutant). Satır niyeti yazdığı için kaldı.
  - Sağdaki panelin tuvalin sağında kaldığını boyut testi artık kontrol
    ediyor. Bu, BLOCKER 1'in assertion'larıyla birlikte eklendi.
  - `CHANGELOG.md`'deki tarih yayın günü yazılır.
- Mutation:

  | Mutant | Kırmızı olan test |
  |---|---|
  | Sağda panel açılınca pencere büyüyor | boyut testi: 1264 yerine 1684 |
  | En küçük boyutta genişlik ile yükseklik yer değiştirmiş | bölme çizgisi testi: sağda 120, altta 240 |
  | "Start Claude" mesajın hemen yanında | şerit testi |
  | Terminal alta bağlı değil | şerit ve boyut testi |
  | Bölme çizgisinin kalınlığı çıkarılmamış | şerit testi 419, boyut testi 219 |
  | Claude çıkınca yardım düğmeleri görünüyor | Claude'un çıktığı test |

  - İki mutant yanlış yere konmuştu ve başka assertion'larda düştü: sağda
    pencereyi büyüten mutant şerit testinde mesajı hiç göstermedi, ve
    `setViews([start], in: .leading)` mesajı şeritten çıkardı. Yerlerine
    tablodakiler koşuldu.
- **Kapanış turu:** 1 BLOCKER, 2 NOTE. İlk turun üç BLOCKER'ı kapandı.
  BLOCKER, yukarıda BLOCKER 1'in altında. İki NOTE'u da kullanıcı seçti:
  bu bölümdeki uyarı sayılarının hangi testlerden geldiği yazıldı, panelin
  en küçük boyu `docs/kararlar.md`'ye girdi.
- `TerminalTests` ve `ClaudeTests`: 18 testin 18'i geçti, runtime uyarısı 0.
  `MindyCore`: dört koşunun birinde 416 testin biri düştü. Hangisi olduğu
  bilinmiyor, o koşunun çıktısı saklanmadı. Sonraki üç koşu yeşil.
- Reviewer'ın build'i `MindyCore/Package.resolved`'ı HEAD'deki haline
  döndürdü. Dosya oturum başında da kirliydi. `swift package resolve
  --package-path MindyCore` aynı farkı yeniden üretti: 1 ekleme, 37 silme.
  SwiftTerm'ün ve onun pin'lediği paketlerin satırları gidiyor. Kaybolan
  içerik SwiftPM'in çıktısıydı. Dosya `swift test` ile Xcode'un build'i
  arasında gidip geliyor.

### Harcama

- Gerçek Claude testi: 1,813396 dolar.
- Elle kontrollerdeki Claude session'ları: 0,9916 dolar. Transcript'lerdeki
  her assistant mesajının `usage`'ı, mesaj id'si başına bir kez, testteki
  `prices` tablosuyla fiyatlandı. Kullanıcıya önce "birkaç sent" denmişti,
  yanlıştı.

### Güven sorusu

- Adsız haritanın shell'i ev klasöründe açıldı. "Start Claude", Claude
  Code'un o klasör için güven sorusunu getirdi.
- Soruyu reddetmek için terminale bir tıklama ve Esc gönderildi. Esc
  ulaşmadı, Claude o session için ev klasöründe açıldı.
- İstek gönderilmedi. Claude `/exit` ile kapatıldı.
- Güven kalıcı yazılmadı. Claude Code'un ayarında ev klasörü için
  `hasTrustDialogAccepted` false.

### Kaydedilmemiş haritanın klasörü

- Kullanıcı 2026-12-12'de `start.sh` ile açtığı Mindy'de adsız bir haritada
  terminali açtı. Mindy Claude'u ev klasöründe başlattı. Claude Code ev
  klasörüne güvenilip güvenilmediğini sordu. Güven verilmedi, Claude
  kapandı.
  - Ev klasörü için `hasTrustDialogAccepted` hâlâ false.
  - Panelin shell'i `/bin/zsh -l -i` olarak çalışıyordu. Bu, Mindy'nin
    başlattığı Claude bittikten sonra shell'in geçtiği hal.
- Kullanıcı shell'de bir klasör açıp Claude Code'u elle başlattı. Bu Claude
  Mindy'nin `--mcp-config`, `--settings` ve `--append-system-prompt-file`
  argümanlarını almadı. Haritayı Mindy'de değil, claude.ai'ın XMind
  connector'ıyla XMind'da kurdu.
  - Konuşma kaydında `mcp__mindy__` hiç geçmiyor. `mcp__claude_ai_XMind__`
    araçları var.
- Kullanıcının kararı: kaydedilmemiş haritanın terminali Mindy'nin kendi
  klasöründe, `Untitled Maps`'te açılır (`docs/kararlar.md`, "Terminal
  paneli"). App klasörü yoksa oluşturur.
- Test: `TerminalTests.testTheTerminalOfAnUnsavedMapStartsInTheFolderForUnsavedMaps`.
  App'e `CFFIXED_USER_HOME` ile testin kendi ev klasörü veriliyor. App
  varsayılan yolu onun altında kuruyor, test shell'in `pwd -P`'sini elle
  yazılmış yolla karşılaştırıyor. Kullanıcının Application Support'una
  dokunulmuyor.
  - İlk hali klasörü `-MindyUntitledMapsFolder` ile veriyordu. Review bunu
    BLOCKER saydı: varsayılan yol hiçbir testte çalışmıyordu.
  - Mutation:

    | Mutant | Sonuç |
    |---|---|
    | Klasörün adı `Untitled` | kırmızı |
    | Shell ev klasöründe açılıyor | kırmızı |
    | Klasör oluşturulmuyor | kırmızı: shell `/`'da açıldı |

- Klasör oluşturulamazsa hata yutuluyor ve shell `/`'da açılıyor. Üçüncü
  mutant bunu gösterdi. Application Support'ta klasör açılamaması
  beklenmiyor.
- Review'ün NOTE'larından kullanıcı dökümanlardaki üç düzeltmeyi seçti
  (2026-12-12). Klasörün boş kaldığını söyleyen cümleler artık "Mindy oraya
  başka bir şey koymuyor" diyor: Claude oraya dosya yazabilir. XMind'dan
  açılan haritanın da bu klasörü kullandığı yazıldı. Seçilmeyenler 0.1.0'dan
  sonraya kaldı:
  - Klasör açılamazsa kullanıcıyı uyarmak.
  - Claude'un da bu klasörde başladığını gösteren bir test. Kaydedilmiş
    haritalarda da yok, kodda ikisi aynı değişkeni kullanıyor.
  - Application Support'taki yolları tek bir yardımcıda toplamak. Kütüphane,
    kısayollar, session'lar ve kurallar da aynı kalıpla yazılı, varsayılan
    yollarını bir test korumuyor.
- `TerminalTests`, `ClaudeTests` ve `LaunchTests`: test `-MindyUntitledMapsFolder`
  ile yazılmışken 20 testin 20'si geçti, runtime uyarısı 0. Test yeniden
  yazıldıktan sonraki koşuda 19'u geçti. Düşen
  `testTheTerminalKeepsItsSizeWhenTheWindowIsMadeSmaller` oldu: pencere her
  zamankinden çok daha genişti, panel pencereyle küçüldü. Değişiklik bu
  testin yoluna dokunmuyor, test dosya açıyor. Tek başına koşunca geçti.
  Mac o sırada kullanılıyor olabilirdi.
- Doğrulama turu BLOCKER'ı kapattı, testte iki NOTE buldu. İkisi de yanlış
  bir kırmızıya yol açabilirdi, kullanıcı düzeltilmesini seçti: iki yol da
  aynı biçimde çözülüyor, ve test dosyanın satırı bitene kadar bekliyor.
  Klasörün adını değiştiren mutant düzeltilmiş testi de kırdı.
- Düzeltmeden sonraki üç sınıflık koşuda yine 19 test geçti. Bu sefer
  `ClaudeTests.testClaudesChangeWaitsWhileTheUserTypesATitle` düştü:
  `REQUEST DONE`'dan hemen sonra "Rent" node'una beklemeden bakıyor. Tek
  başına koşunca geçti. Bu test de dosya açıyor. Değişiklikten sonra tek bir
  koşuda üç sınıfın 20 testinin hepsi geçmedi. Bunu Mac boştayken yapılacak
  full run gösterecek.
- Doğrulanmadı: adsız haritada başlayan session, harita kaydedilip yeniden
  açılınca devam ediyor mu. Yeniden açılan harita kendi klasöründe başlıyor,
  session ise `Untitled Maps`'te başlamıştı. Ev klasöründe başlayan
  session'da da aynı soru vardı.

### Yük altında oynak model testleri

- `MindyCore`'un 416 testi makine çok meşgulken ara sıra düşüyordu. Yükü
  taklit etmek için çekirdek sayısının dört katı `yes > /dev/null`
  çalıştırıldı.
- `aChangeIsRefusedWhenTheUserIsStillEditingAtTheLimit` 150 ms'lik
  beklemenin 5 saniyeden kısa sürmesini istiyordu. Yük altındaki dört
  koşunun birinde süre 5 saniyeyi geçti. Kardeşi `aChangeWaitsWhileTheUserEdits`
  da gerçek saatle ölçüyordu.
- Yarısı kadar yükte üç koşunun birinde test süreci SIGPIPE ile öldü.
  `ClaudeLaunchTests`'in `run` yardımcısı süreci başlattıktan sonra stdin'ine
  yazıyor. Süreç yazmadan önce biterse SIGPIPE geliyor. Küçük bir programla
  gösterildi: komut bittikten sonra yazan program 141 ile çıktı.
- Düzeltme (kullanıcının kararı, 2026-12-13):
  - Sunucu kullanıcıyı beklerken saati `MCPServer.clock`'tan okuyor.
    Varsayılanı `ContinuousClock`. Testler `SteppingClock` veriyor: her uyku
    gerçekten o kadar sürüyor, ama saat tam istenen kadar ilerliyor. Son
    tarihi makinenin yükü değil bu saat belirliyor.
  - `run` girdisini yazamazsa ölmüyor, devam ediyor. İlk halinde SIGPIPE'ı
    bütün test süreci için kapatıyordu. Review'den sonra sadece kendi
    pipe'ında kapatıyor (aşağıda). Testlerin soket istemcisi
    `SO_NOSIGPIPE` kullanıyor.
- Mutation:

  | Mutant | Kırmızı olan test |
  |---|---|
  | Sunucu verilen saati değil gerçek saati kullanıyor | iki bekleme testi, sıra testi |
  | Son tarih `editWaitLimit` yerine sabit 10 s | sınırdaki ret testi |
  | Sunucu hiç beklemiyor | iki bekleme testi |
  | Bağlantı istekleri yan yana cevaplıyor | sıra testi |

  - Saat ilk yazıldığında uykuda gerçek zaman geçmiyordu. O zaman sıra
    testinin, yan yana cevaplamayı yakalayacak bir beklemesi kalmıyordu. Saat
    gerçekten uyuyacak şekilde değişti. Yan yana cevaplama mutantı o halde
    koşuldu.
- Sonuç: aynı ağır yük altında altı koşunun altısı yeşil, normal yükte
  416/416. `ClaudeTests` 12/12. SIGPIPE'ın sokette de olabildiği
  gösterilmedi, `SO_NOSIGPIPE` önlem olarak eklendi.
- Review: BLOCKER yok, 8 NOTE. Kullanıcı üç madde seçti, beş NOTE'u
  kapsıyorlar (2026-12-13):
  - İki NOTE: SIGPIPE süreç genelinde kapatılıyordu, ve bu düzeltmeyi bir
    test korumuyordu. `run` SIGPIPE'ı artık sadece kendi pipe'ında
    kapatıyor (`F_SETNOSIGPIPE`). Süreç genelinde kapatmak, ileride app
    kodunda çıkacak bir SIGPIPE'ı testlerden saklardı. Yeni test
    `runSurvivesACommandThatEndsWithoutReadingItsInput`: okumadan biten bir
    komuta pipe'ın alabileceğinden çok girdi veriyor. `fcntl` satırı
    olmadan üç koşunun üçünde test süreci sinyal 13 ile öldü. Yazma hatası
    yutulmayınca test kırmızı.
  - `theHookPrintsNothingAndSucceedsWhenNothingListens` hook başlıklarının
    dosyasını vermiyordu. curl bağlanmayı denemeden düşüyordu. Artık dosya
    veriliyor. Hook komutundan `|| true` çıkarılınca test kırmızı.
    SIGPIPE'ı bu test tetiklemiş olabilir, gösterilmedi.
  - İki NOTE, iki comment: varsayılan beklemenin rakamı yerine
    `editWaitLimit` yazıyor, soketteki koruma önlem olarak anlatılıyor.
- Seçilmeyen ve 0.1.0'dan sonraya kalan üç NOTE:
  - `SteppingClock`'un gerçekten uyuduğunu bir comment koruyor, test yok.
    Uyumazsa sıra testi sessizce bir şey test etmez olur.
  - Gerçek saatle sınırda ret testi yok. Gerçek saatle bekleyip uygulamayı
    `ClaudeTests.testClaudesChangeWaitsWhileTheUserTypesATitle` deniyor.
  - Yük altında hiç düşmediği görülen başka zaman limitleri: hook
    komutunda curl'ün `--max-time 2`'si, soket istemcisinin 300 ms bağlanma
    beklemesi ve 5 s okuma ve yazma süresi.
- Son hali: normal yükte 417/417, ağır yük altında üç koşunun üçü yeşil.
- Doğrulama review'ü `2c5136d` commit'lendikten sonra bitti: BLOCKER yok,
  3 NOTE. Kullanıcı sadece bu bölümdeki iki yanlışın düzeltilmesini seçti.
  0.1.0'dan sonraya kalan iki NOTE:
  - İki testin dayanağını bir test sabitlemiyor, ikisi de bir kez elle
    denendi. Hook testi, curl'ün gerçekten bağlanmayı denediğini görmüyor.
    Başlık dosyası olmadan curl 26, dosyayla 7 ile çıktı, ama `|| true` bu
    farkı gizliyor. SIGPIPE testi, yazmanın gerçekten başarısız olduğunu
    görmüyor. Pipe bir gün 1 MiB tutarsa test bir şey test etmeden geçer.
  - İki hook testi başlık dosyasını aynı satırlarla kuruyor. Küçük bir
    yardımcıda toplanabilir.

### UI suite'inin full run'ı (2026-12-13)

- `a792c38` üzerinde, Mac boştayken. 95 testin 95'i geçti
  (`Test-Mindy-2026.12.13_15-07-38`).
- Runtime uyarısı 1. Yerleşim kurallarının uyarısı değil, o tür 0. Tek
  uyarı bir priority inversion: "[Internal] Thread running at
  User-interactive quality-of-service class waiting on a lower QoS thread
  running at Default quality-of-service class".
  - `InspectorTests.testAFillTypedAsHexIsTheSelectedNodesOwnFillInTheSavedFile`'da,
    hex alanında Return'e basıldıktan hemen sonra geliyor. Sınıf tek başına
    iki kez koşuldu, ikisinde de aynı testte 1 uyarı.
  - Sonuç dosyasında backtrace ve kaynak konumu yok.
  - Mindy'nin Return'de yaptığı iki şey geçici olarak kapatıldı: önce
    klavyenin tuvale geçmesi, sonra ikisi birden (renk uygulanmıyor,
    `hexEntered` hiçbir şey yapmıyor). İkisinde de uyarı aynı yerde geldi.
    Kaynak Mindy'nin bu yolu değil: AppKit'in metin alanı ya da XCTest'in
    tuş gönderen kısmı. Hangisi olduğu gösterilmedi.
  - Bu test ve `InspectorViewController.swift` bu oturumda değişmedi.
    Uyarının önceki full run'larda da olup olmadığı bilinmiyor, o sonuç
    dosyaları silinmişti.

### Temizlik

- Mindy'nin ayarları kontrollerden önceki kopyasından geri yüklendi.
- Kontrol haritasının klasörü silindi.
- Claude Code'un iki konuşma kaydı kullanıcının Claude Code klasöründe
  duruyor. Harcamanın kanıtı oldukları için silinmedi.
