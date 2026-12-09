# Mindy kararları

Bu dosyada 2026-11-29'daki sorgu session'ında verilen ama `GLOSSARY.md`'ye ya da
`docs/adr/` altına girmeyen kararlar duruyor. Terimler `GLOSSARY.md`'deki
anlamlarıyla kullanılıyor.

## Kapsam

- Uygulamayı tek bir kişi, tek bir Mac'te kullanacak. App Store dağıtımı,
  sandbox ve notarization yok.
- 2026-12-07'de ilk madde değişti: Mindy açık kaynak olacak, ve Homebrew ile
  kurulacak.
  - Lisans MIT.
  - Kurulum bir Homebrew cask'ıyla:
    `brew install --cask lemiorhan/mindy/mindy`. Cask, `lemiorhan/homebrew-mindy`
    adlı ayrı bir repo'da duruyor. Kullanıcının öteki tap'leri de proje başına
    ayrı repo. Her sürümün zip'lenmiş app'i bir GitHub Release'te.
  - Cask her sürümün numarasını ve zip'in checksum'ını taşıyor. Yeni sürümde
    tap repo'suna bir commit gidiyor, ve `brew upgrade` yeni sürümü görüyor.
  - App Store, sandbox ve notarization yine yok. App notarize edilmediği
    için cask, kurulumdan sonra macOS'un karantina işaretini kaldırıyor.
    Böylece Mindy'yi Homebrew ile kuran herkes, Apple'ın Developer ID'siyle
    imzalanmamış bir app'i uyarı görmeden açıyor. App'in imzası ad-hoc.
    Zip'i tarayıcıdan indiren ise işareti kendisi kaldırıyor; README bunun
    komutunu yazıyor.
    2026-12-08'de kullanıcı karar verdi: notarization ileride alınacak.
    O zamana kadar cask işareti kaldırmaya devam ediyor, ve README bunu
    açıkça yazıyor.
  - App'in kimliği `io.github.lemiorhan.mindy`, .mindy dosyalarının tür
    kimliği `io.github.lemiorhan.mindy.map` (2026-12-08). Önceki
    `local.mindy.` kimlikleri yayınlanmayan bir app içindi. Bu kimliklere
    kullanıcıların ayarları, dosya bağlantıları ve cask'ın temizlik adımları
    bağlanıyor, o yüzden ilk sürümden önce değişti. Bu Mac'te eski kimlikle
    kaydedilen ayarlar (araç çubuğu düzeni) yeni kimliğe taşınmadı.
  - Repo'nun kökündeki dosyalar (README, CONTRIBUTING ve ötekiler)
    İngilizce. `docs/`, `GLOSSARY.md` ve `CLAUDE.md` Türkçe kalıyor.
- Uygulama macOS 27 ve üstünde çalışacak.
- Uygulamanın adı Mindy.
- Uygulamanın arayüzü (menüler, paneller, mesajlar) İngilizce olacak.

## Teknoloji

- Native Swift. Paneller AppKit ile, tuval AppKit ve Core Animation ile
  yazılacak. İlk karar paneller için SwiftUI'dı. Özellik paneli T10'da AppKit
  ile yazıldı, ve 2026-12-03'te karar buna göre değişti.

## Görünüm

- Tuval XMind'ın bugünkü görünümüne yakın olacak: yuvarlatılmış node'lar,
  yumuşak eğri link'ler ve renkli dallar.
- Pencere macOS'un kendi kenar çubuğunu, araç çubuğunu ve özellik panelini
  kullanacak.

## Renk ve stil

- Şu öğelerin her birinin rengi elle seçilebilecek: node dolgusu, yazı,
  kenarlık, link'ler ve tuval arka planı. Renk, renk tekerinden ya da hex
  koduyla seçilecek.
- Paletler ve temalar kütüphanede saklanacak ve her haritada
  kullanılabilecek.
- Kütüphane dosyası kullanıcının dosyası (2026-12-07):
  - Dosya yoksa Mindy kendi varsayılan kütüphanesiyle başlar. Dosyayı
    kütüphane ilk değiştiğinde yazar.
  - Dosya var ama okunamıyorsa Mindy bir uyarı gösterir ve kendi temasını
    kullanır. O dosyanın üstüne hiç yazmaz. İçeriği bozuk bir dosya da,
    okuma izni olmayan bir dosya da böyle.
  - Dosya yazılamazsa Mindy bir kez uyarır. Yeniden açılana kadar
    kütüphaneyi yazmayı bırakır. Değişiklikler o zamana kadar sadece
    bellekte kalır.
- Bir harita, kullandığı tema ve paletlerin bir kopyasını içinde taşıyacak.
  Böylece kütüphanede silinen ya da değişen bir tema haritanın görünüşünü
  bozmaz.
- Kütüphanede bir tema ya da palet değişirse, onu kullanan bir harita
  açılınca uygulama kopyanın güncellenip güncellenmeyeceğini soracak.
- Renk akışına katılan renk, node'un rengi. Dolgudan ayrı bir renk
  (2026-12-03). Node'un dolgusu, yazısı ve kenarlığı temanın kuralıyla bu
  renkten türer, ama her biri elle de değiştirilebilir. Elle değiştirilen
  dolgu, yazı ve kenarlık akmaz. XMind da böyle yapıyor.
- Kurulu olmayan bir font istenince sistem fontu kullanılır. Yazı boyu,
  kalınlık ve italik korunur (2026-12-03).

## Düzenleme

- Tab, seçili node'dan yapı link'i alan yeni bir node açar. Yeni node, seçili
  node'un sırasının sonuna girer.
- Enter bir kardeş node açar. Yeni node, seçili node'un yapı link'i aldığı
  bütün node'lardan link alır.
- Merkez node'da ya da serbest node'da Enter, Tab gibi davranır. Bu iki node
  hiç yapı link'i almadığı için kardeş açılamıyor.
- Bir node'un yapı link'i verdiği node'ların bir sırası var. Yerleşim
  node'ları bu sırayla dizer, ana node'lar da paletten bu sırayla renk alır.
  Birden çok yapı link'i alan bir node'un her kaynak node'daki sırası ayrıdır.
- Enter'ın açtığı node, her kaynak node'un sırasında seçili node'un hemen
  arkasına girer.
- Sıra sürükleyerek değiştirilebilir. Sürüklenen node kardeşlerinin arasına
  gelince araya bir çizgi çıkar. Orada bırakılırsa sırası değişir ve node
  sabit olmaz, daha önce sabitse sabitliği kalkar. Başka bir yere bırakılırsa
  orada sabitlenir.
- Birden çok yapı link'i alan bir node'un sırası değiştirilince, sadece
  sürüklendiği kaynak node'daki sırası değişir.
- Seçili node'ların sabitliğini kaldıran bir menü komutu var. Komut merkez
  node'lara ve serbest node'lara dokunmaz.
- Birden çok yapı link'i alan node her zaman sabittir. Bu iki yol onun
  sabitliğini kaldırmaz.
- Birden çok yapı link'i alan bir node tek yapı link'ine inince (link silinince
  ya da yapı ayarı kapanınca) bulunduğu yerde sabit kalır.
- Tuvalde boş bir yere çift tıklamak serbest bir node açar.
- Var olan iki node arasına çizilen link, ilişki link'i olarak doğar.
- Bir node'dan kendisine link çizilemez. Aynı iki node arasında aynı yönde
  ikinci bir yapı link'i olamaz.
- Bir link'in yapı ayarını açmanın iki sınırı var:
  - Link döngü kuracaksa ayar açılmaz, ve uygulama nedenini söyler.
  - Link'in hedefi bir merkez node ise, o node'un merkez işareti kalkar.
- Yapı ayarı açılan link'in hedefi, link'i veren node'un sırasının sonuna
  girer. Hedef serbest node ya da merkez node idiyse yerleşime katılır, yani
  sabit kalmaz. Hedef zaten yapı link'i alıyorduysa artık birden çok yapı
  link'i alır, ve o an bulunduğu yerde sabitlenir.
- Bir node son yapı link'ini kaybedince (link silinince ya da yapı ayarı
  kapanınca) serbest node olur ve bulunduğu yerde durur.
- Serbest kalan node, o ana kadar büyüdüğü yöne büyümeye devam eder. Kaynağının
  solundaysa kendi yerleşimi logic left, sağındaysa logic right olur.
  Org-chart'ta, yani kaynağının altına diziliyorduysa, org-chart olur
  (2026-12-03). Böylece altındaki node'lar da yerinde kalır. Daha önce
  seçilmiş bir yerleşimi varsa onun yerine geçer.
- Serbest node ya da merkez node bir yapı link'i alınca kendi yerleşimi
  silinir. Ondan sonra bağlandığı node'un yerleşimine uyar (2026-12-03).
- Map menüsündeki Layout alt menüsünde Map, Logic Right, Logic Left ve Org
  Chart var (2026-12-03):
  - "Kaynağına uy" seçeneği yok. Bir node'un seçtiği yerleşim silinemiyor,
    sadece başka biriyle değiştirilebiliyor.
  - Zaten map olan bir node'da Map'i seçmek map'in dengesini değiştirmez.
- Map menüsündeki Balanced Map, dengeli bir map'i o anki sağdaki ana node
  sayısıyla dengesiz yapar. Dengesiz bir map'i de dengeli yapar. Katlı ve
  dengeli bir map'te kapalı, çünkü gizli ana node'ların hangi tarafta
  kalacağı bilinmiyor (2026-12-03).
- Yapı link'i alan bir node merkez diye işaretlenince, ona gelen yapı
  link'leri ilişki link'ine döner. Node bulunduğu yerde durur.
- Bir merkez node'un işareti kalkınca (elle ya da yapı link'i aldığı için) kendi
  teması ve merkez başlığı silinir.
- Kendi temasını seçmiş bir serbest node bir yapı link'i alınca kendi teması
  silinir. Ondan sonra temayı, bağlandığı node'un temasından alır.
- Bir node silinince, sadece onun üzerinden ulaşılan node'lar da onunla
  birlikte silinir. Bu, katlamanın gizlediği kümenin aynısıdır. Başka bir
  yoldan da ulaşılan node kalır, sadece silinen node'dan gelen link'ini kaybeder.
- Undo en fazla 100 adım geri gider. Daha eski bir değişiklik geri alınamaz.
  Neden: her adım haritanın tam bir kopyasını saklıyor. En büyük arşiv
  haritasında bir adım yaklaşık 1 MB tutuyor (`docs/plan.md`, T8).
- Klavye ve fare (2026-12-03):
  - Editörde Return kardeş node açar, Shift-Return satır kırar, Esc
    düzenlemeyi bitirir.
  - Katlı bir node'da Tab önce katlamayı açar.
  - Seçili bir node'dayken yazmaya başlamak başlığı baştan yazar.
  - Link çizmek için tek bir node seçilir, Map > Draw Link'ten sonra hedef
    node'a tıklanır.
  - Esc, süren bir sürüklemeyi ve link çizmeyi iptal eder.
  - Map menüsünde Central Node, Fold, Unpin, Marker, Insert Image…, Remove
    Image, Open Web Address, Layout, Balanced Map, Draw Link ve Structural
    Link var. Bunların kısayolu yok.
  - Dizinin en üstünde ve en altında da birer sıra çizgisi var.
  - Birden çok yapı link'i alan node bir sıra çizgisine bırakılınca eski
    sabit yerinde kalır.
  - Sürüklerken harita, node o an bırakılsa nasıl olacaksa öyle görünür
    (2026-12-09). Ayrıntıları "İkinci turun özellikleri"nde. Önceki karar,
    sadece sürüklenen node'un hareket etmesiydi.
  - Sürükleme fare 3 ekran noktası gidince başlar. Bir link'in 4 ekran
    noktası yakınına tıklamak o link'i seçer.
- Resim, web adresi, not, marker ve kısmi biçim (bir kelimeyi kalın ya da
  renkli yapmak gibi) düzenlenebilecek. Ayrıntıları (2026-12-03):
  - Not ve web adresi özellik panelinde yazılır.
  - Eklenen resmin uzun kenarı 320 noktadan büyükse resim küçültülür.
  - Başlık düzenlenirken Format menüsü kullanılır. Menüde sadece bir run'ın
    tutabildiği öğeler var: Show Fonts, Bold, Italic, Underline,
    Strikethrough, Larger, Smaller ve Show Colors. Larger ve Smaller'ın
    kısayolu yok, çünkü ⌘+ ve ⌘− zoom'un (2026-12-08).
  - Katlama rozetine tıklamak node'u açar.

## Yerleşim

- Yerleşimler: map, logic sağ, logic sol ve org-chart.
- Map'in iki ayarı var: dengeli ve dengesiz (2026-12-03). XMind'ın şimdiki
  sürümü de map'i sadece böyle ayırıyor. XMind'daki saat yönünün tersine ve
  serbest map, dengeli map olarak gelir.
- Map'te sağ taraf yukarıdan aşağı, sol taraf aşağıdan yukarı dizilir.
- Dengeli map'te ana node'lar sırayla, o an kısa kalan tarafa gider. Bir
  tarafın uzunluğu, oradaki ana node'ların altlarındaki görünen node'larla
  birlikte kapladığı yükseklik. İlk ana node sağa gider. İlk iki ana node
  kısaysa ikisi de sağa gider. Kural XMind'ınki. Bu yüzden bir ana node'un
  altı büyüdükçe öteki ana node'lar taraf değiştirebilir.
- Dengesiz map'te hangi ana node'un hangi tarafta olduğu kendiliğinden
  değişmez. XMind'daki `right-number`, yani sağdaki ana node sayısı, bu
  ayarın dosyadaki hali.
- Dengeli bir map'te bir ana node öbür taraftaki sıra çizgisine bırakılınca
  harita dengesiz olur, ve node bırakıldığı tarafta kalır. Map menüsündeki
  Balanced Map komutu haritayı yeniden dengeli yapar.
- Dengesiz map'e eklenen ana node, sırada kendinden önceki node'un tarafına
  geçer. Sırada ilk geliyorsa sağa geçer (2026-12-03).
- Map'i sadece merkez node ve serbest node seçebilir. Yapı link'i alan bir
  node için komut reddedilir. Dosyadan ya da XMind'dan böyle gelirse map yok
  sayılır, node kaynağına göre dizilir. XMind da böyle yapıyor (2026-12-03).
- Org-chart'ın aralıkları yan yerleşimin aralıklarıyla aynı, sadece 90°
  çevrilmiş (2026-12-03).
- Yerleşim canlı olacak: node'lar eklenip değiştikçe kendiliğinden uygulanacak.
  Elle bir yere sürüklenen node'un sadece kendi yeri sabitlenecek.
  Kardeşlerinin arasına bırakılan node sabitlenmez ("Düzenleme").
- Hiçbir node, yazı ya da katlama rozeti başka birinin üstüne çizilmez
  (2026-12-09). Yazı burada node'un başlığı ve merkez başlığı.
  - Ağaçlar sırayla çizilir. Önce merkez node'lar, sonra serbest node'lar,
    sonra sabit node'lar. Sabit node, kaynaklarının ağaçlarından sonra gelir.
    Aynı sıradakiler id sırasıyla çizilir.
  - Bir ağacın çevresindeki dikdörtgen, daha önce çizilen bir kutuya, merkez
    başlığına ya da katlama rozetine değerse, ağaç bütün olarak yukarı ya da
    aşağı kayar. Değdiği şeylerin 5 pt ötesine geçer. Yeni yerinde başka bir
    şeye değerse onun da 5 pt ötesine geçer. Hiçbir şeye değmeyince durur.
    Değmediği bir şeye 5 pt'den yakın durabilir.
  - Ağacın `position`'ı, değdiği ilk ağacınkinden yukarıdaysa ağaç yukarı,
    değilse aşağı kayar.
  - Kural XMind'ınki. XMind bunu sayfada "topic overlapping" kapalıyken
    yapıyor, ve sadece serbest node'ları kaydırıyor. Mindy bu ayarı okumaz,
    her haritada çakışmayı engeller. Mindy'de merkez node'ların ve sabit
    node'ların ağaçları da kayar. Sadece ilk çizilen ağaç hiç kaymaz.
  - Kayma sadece çizimde olur. Dosyadaki yer değişmez. Engel kalkınca ağaç
    eski yerine döner. Kullanıcı karar verdi, 2026-12-09.
  - Kaymış bir node sürüklenince yeni yeri, çizildiği yerden hesaplanır.
    Başka bir ağacın üstüne bırakılan node, fareyi bıraktığın yerde değil,
    kaydığı yerde durur.
  - Katlı bir node'un rozeti, yerleşimde node'un çocuklarının duracağı yerde
    yer kaplar. Kardeşleri onun ötesine dizilir. Bu varsayılan kullanıcıya
    sorulmadan seçildi (2026-12-09).
  - Merkez başlığı merkez node'dan genişse, merkezin yanındaki node'lar
    başlığın kenarından başlar. Böylece başlık kendi ağacındaki node'lara
    değmez. Bu varsayılan kullanıcıya sorulmadan seçildi (2026-12-09).

## Dosya

- Her harita tek bir zip dosyası olacak, içinde JSON ve resimler duracak.

## XMind'dan içe aktarma

- İçe aktarma dosya dosya, Dosya > Aç ile yapılacak. Orijinal dosyaya
  dokunulmayacak, kaydedince yeni bir Mindy dosyası oluşacak.
- Hem yeni XMind formatı (`content.json`) hem de XMind 8 formatı (`content.xml`)
  okunacak.
- Şunlar içe aktarılacak: node metni, node başına stil ve renkler, temalar,
  serbest node'lar, oklar, XMind'ın kullandığı konumlar, resimler, katlanmış
  dallar, başlıktaki kısmi biçim, web adresleri, notlar ve marker'lar.
- XMind dosyada yazılı konumların çoğunu kullanmıyor, açarken yeniden
  hesaplıyor. Kullandıkları merkez node'un, serbest node'ların, ve sayfasında
  serbest konum açık olan ana node'ların konumları. Mindy de sadece bunları
  okur. Ötekiler okunmaz ve rapora da girmez (2026-12-03).
- XMind'daki kavramlar şöyle karşılanacak:
  - Üst-alt ilişkisi yapı link'i olacak. Alt node'ların XMind'daki sırası
    korunacak.
  - XMind'daki oklar (relationship) ilişki link'i olacak.
  - XMind'ın merkez node'u merkez node, floating topic'ler serbest node olacak.
  - Sayfalar tuvale XMind'daki sırayla, satır satır, kareye yakın bir ızgara
    halinde dizilecek.
  - Sayfanın adı merkez başlığı olacak. Ad "Sheet 1" gibi varsayılan bir ad
    ya da merkez node'un metniyle aynı olsa da başlık oluşacak.
    Sayfanın teması o sayfanın merkez node'una ve serbest node'larına verilecek.
- XMind'ın dosyaya yazmadığı konumlar, XMind'ın yerleşimleri taklit edilerek
  hesaplanacak. Tree sağ yerleşimi de, tablo yerleşimi de logic sağ olarak
  gelecek.
- Negatif bir `right-number` dengeli map olarak okunur (2026-12-03).
- XMind temasının 3. seviyeden 9. seviyeye kadar verdiği stiller okunmaz.
  Bu seviyelerdeki node'lar alt node stilini alır (2026-12-03).
- Yukarıdaki listede olmayan her şey atlanacak. Örnekleri: numaralandırma,
  tablo yerleşimi, lejant ve içi boş XMind eklentileri. İçe aktarma bitince
  neyin aktarılmadığı raporlanacak.
- Bir ucu node olarak aktarılmayan ok da atlanır ve raporlanır. O uç bir
  summary ya da callout olabilir, ya da dosyada hiç olmayabilir. Bir node'dan
  kendisine giden ok da atlanır ve raporlanır, çünkü Mindy'de böyle bir link
  yok. İki durumda da dosya yine açılır. Bu, ADR 0001'in "İçe aktarmanın
  taşımadığı her şey atlanır" kuralının sonucu. Önceden böyle bir dosya hiç
  açılmıyordu (2026-12-07).

## İlk sürümdeki ek özellikler

- Arama. Ayrıntıları (2026-12-04):
  - Node'un başlığında ve notunda aranır. Büyük-küçük harf, şapka ve i'nin
    noktası sayılmaz: "isik" yazmak "Işık"ı bulur.
  - Katlamanın gizlediği node'lar da bulunur. Böyle bir node seçilince onu
    gizleyen katlamalar açılır. Açmak bir undo adımı.
  - Arama alanı kenar çubuğunun en üstünde. Edit > Find… (⌘F) oraya gider.
    Kenar çubuğu gizliyse onu açar. Bir başlık yazılırken basılırsa
    düzenlemeyi bitirir, yazılan başlıkta kalır.
  - Arama alanı boşken altındaki liste merkez listesidir. Doluyken bulunan
    node'ları, oluşturulma sırasıyla gösterir.
  - Listede bir satıra tıklamak node'u seçer ve zoom'u değiştirmeden
    ekranın ortasına getirir. Arama alanında Return ilk satır için aynısını
    yapar.
- PNG/PDF dışa verme: haritanın tamamı ya da seçili kısmı. Ayrıntıları
  (2026-12-06):
  - File > Export… bir kayıt penceresi açar. Pencerede format seçimi (PNG ya
    da PDF) ve "Only the selection" kutusu var. Format PNG ile, kutu
    işaretsiz gelir. Seçim yoksa kutu kapalı. Haritada hiç node yoksa
    Export… kapalı.
  - Seçili kısım: seçili node'lar ve onların yapı link'leriyle ulaşılan,
    ekranda görünen node'lar. Katlamanın gizlediği bir node'un ötesine
    geçilmez. İki ucu da bu kısımda olan link'ler çizilir.
  - Dışa verilen resim tuvalde görüneni çizer. Seçim çizilmez. Arka plan
    haritanın arka planı.
  - PNG bir noktayı 2 pikselle çizer. Uzun kenarı 16384 pikseli geçecekse
    resim o kenar 16384 olacak kadar küçültülür. PNG'nin DPI değeri 72 ×
    bu ölçek, yani 2 pikselde 144. DPI'ı okuyan bir program resmi tuvaldeki
    boyutunda gösterir. PDF küçültülmediyse bu, PDF'in boyutu (2026-12-07).
  - PDF'te yazı metin olarak kalır, aranabilir ve kopyalanabilir. Uzun
    kenarı 14400 noktayı geçen sayfa o kenar 14400 olacak kadar küçültülür.
    Acrobat'ın sayfa sınırı bu: 200 inç. Daha uzun bir sayfayı Acrobat'ın
    nasıl gösterdiği denenmedi. PDF vektör olduğu için küçültmek bir şey
    kaybettirmiyor. Bu sınırı kullanıcı seçmedi, teknik bir sınır.
- Kenar çubuğunda, başlıklarıyla birlikte merkez node listesi. Her merkez
  node merkez başlığıyla, yoksa kendi başlığıyla görünür. Sıra, node'ların
  oluşturulma sırası. XMind'dan gelen haritada bu, sayfaların sırası
  (2026-12-04).
- Mini harita, kenar çubuğunun altında (2026-12-04). Node'lar yazısız
  kutular. Kutunun rengi node'un dolgusu, dolgusu yoksa renk akışındaki
  rengi. Mini haritaya tıklamak ya da üstünde sürüklemek tuvalin o yerini
  ekranın ortasına getirir.
- View > Show Sidebar (⌃⌘S) kenar çubuğunu açıp kapar (2026-12-04).
- Araç çubuğu (2026-12-07):
  - Butonları: seçili node'dan yeni node (Tab'ın yaptığı), kardeş node
    (Enter'ın yaptığı), Draw Link, Marker menüsü, Insert Image, zoom ve
    Export.
  - Solda kenar çubuğunu, sağda özellik panelini açıp kapayan iki macOS
    butonu var. Panellerle birlikte hareket ederler.
  - Araç çubuğu özelleştirilebilir. Sağ tıkla "Customize Toolbar…" açılır.
    Butonlar eklenip çıkarılabilir, sıraları değişebilir, ve bu kaydedilir.
  - Layout ve Balanced Map araç çubuğunda yok, Map menüsünde kalıyor.
- Zoom (2026-12-07): View menüsünde Zoom In (⌘+), Zoom Out (⌘−), Actual
  Size (⌘0) ve Zoom to Fit var. Araç çubuğunda bir zoom butonu var.
  Trackpad'le zoom da sürüyor. Zoom sınırına gelince o yöndeki komut
  kapanır, menüde de araç çubuğunda da (2026-12-08).

## İkinci turun özellikleri

Kullanıcı bunları 2026-12-09'da istedi ve seçti.

- Seçim dikdörtgeni:
  - Boş tuvalde fareyle sürüklemek bir dikdörtgen çizer. Dikdörtgenin
    değdiği her node seçilir, Finder'daki gibi.
  - Shift basılıyken dikdörtgenin değdiği node'lar seçime eklenir.
  - Esc dikdörtgeni iptal eder, seçim dikdörtgenden önceki haline döner.
  - Sadece node'lar seçilir, link'ler seçilmez.
  - Fare hareket etmeden bırakılırsa bugünkü gibi seçim temizlenir. Boş
    tuvale çift tıklamak yine serbest node açar.
  - Bu ayrıntıları kullanıcı seçmedi. Varsayılan olarak seçildi, kullanıcıya
    sorulmadı.
- Sürüklerken harita canlı görünür:
  - Fare her hareket ettiğinde harita, node o an bırakılsa nasıl olacaksa
    öyle çizilir. Node'un yapı link'i verdiği node'lar onunla gelir,
    link'ler canlı uzar.
  - Bir sıra çizgisinin üstündeyken kardeşler yer açar. Node yerinden
    ayrılınca eski kardeşleri boşluğu kapatır.
  - Esc sürüklemeyi iptal eder, harita sürüklemeden önceki haline döner.
  - Sürükleme bırakılınca tek bir geri alma adımıdır.
  - Her adımda bütün harita yeniden yerleşir. Kullanıcı bunu, en büyük
    haritada sürüklemenin yer yer takılabileceği söylenerek seçti. Sonraki
    ölçümde her adım bir ekran karesinden kısa çıktı (`docs/plan.md`, T16).
    Elle denendiğinde yetmezse hızlandırılacak.
- Birden çok node birlikte sürüklenir:
  - Seçili node'lardan biri sürüklenince seçili node'ların hepsi gelir.
  - Sıra çizgisi sadece tek bir node sürüklenince çıkar. Birden çok node
    bırakılınca hepsi aynı miktar gider ve bırakıldıkları yere sabitlenir.
    Yeri yerleşimden gelen bir node, seçili başka bir node'un altındaysa
    sabitlenmez; onunla birlikte gelir. Bunu kullanıcı seçmedi.
  - Seçili bir node'a tıklayıp sürüklemeden bırakmak seçimi o node'a
    indirir. Sürüklerse seçim kalır.
- Ana node'ların palet rengi haritanın bir ayarı:
  - Açıkken merkez node'dan yapı link'i alan node'lar renklerini paletten
    sırayla alır. Temanın paleti yoksa Mindy'nin paleti kullanılır.
  - Kapalıyken bu node'lar temanın ana node rengini kullanır.
  - Ayar haritayla kaydedilir, ve değiştirmek bir geri alma adımıdır.
  - Ayarı olmayan bir harita bugünkü gibi çizilir: temanın paleti varsa
    renkler paletten gelir, yoksa gelmez. XMind'dan gelen harita da öyle.
  - Ayar özellik panelinde, haritanın temasının yanında.
- Koyu mod:
  - macOS koyu moddayken tuval koyu çizilir. Dosyaya hiçbir şey yazılmaz.
  - Gri tonlar (arka plan, yazı, kenarlık, gri dolgular) koyu moda döner.
    Canlı renkler (paletin renkleri gibi) aynı kalır. Bu kural elle
    verilen renklere de uygulanır.
  - Bir yazı, üstünde durduğu renk dönmüyorsa dönmez. Böylece canlı bir
    dolgunun üstündeki beyaz yazı beyaz kalır. Bunu kullanıcı seçmedi.
  - Gri ile canlıyı ayıran eşik bir knob; değeri `docs/plan.md`, T18'de.
  - Tuvali zaten koyu ya da canlı renkli olan harita olduğu gibi çizilir.
    Sadece açık gri ya da beyaz tuvalli harita döner. Arşivdeki koyu temalı
    haritalar başka türlü koyu modda açık griye dönüyordu. Bunu kullanıcı
    seçmedi.
  - Özellik panelindeki renk alanları dosyadaki rengi gösterir, ekranda
    çizileni değil.
  - Dışa verilen PNG ve PDF her zaman açık renklerle çıkar. Bunu kullanıcı
    seçmedi.
- Klavye kısayolları değiştirilebilir:
  - Settings penceresinde (⌘,) bütün menü komutları ve tuval tuşları
    (Tab, Enter, Delete gibi) listelenir. Birine tıklayıp yeni tuşa
    basınca kısayolu değişir.
  - Çakışan bir tuş uyarı verir. Her kısayol tek tek, ya da hepsi birden
    varsayılana döndürülebilir. Varsayılan tuşu şimdi başka bir komut
    tutuyorsa tek tek döndürme de uyarı verir.
  - Esc değiştirilemez, macOS'ta iptal her yerde Esc.
  - ⌘ ya da ⌃ olmadan basılan bir yazı tuşu kısayol olamaz. Tuvalde yazı
    tuşu başlık yazmaya başlıyor, ve ⌥ ile yazı tuşları karakter yazıyor
    (Turkish Q'da ⌥Q "@" yazıyor, 2026-12-09).
  - Tab, Return, Enter, Delete ve ok tuşları tek başına sadece tuval
    komutlarına verilebilir. Bir menü komutuna verilirse yazı alanlarında o
    tuş çalışmaz.
  - Bu üç kuralı kullanıcı seçmedi.
  - Kısayollar bu Mac'te, kütüphane dosyasının yanında bir dosyada
    saklanır.
  - Aşağıdakileri kullanıcı seçmedi:
    - Pencerede komut arama alanı ve "Remove Shortcut" düğmesi var.
    - Tuval komutları üç tane: Add Node (⇥), Add Sibling Node (↩), Delete
      Node (⌫).
    - Bir tuval komutuna yeni tuş verilince eski tuşu tuvalde hiçbir şey
      yapmaz.
    - Add Node'un ve Add Sibling Node'un tuşu başlık yazılırken de çalışır:
      yazmayı bitirip komutu çalıştırır. Delete Node'un tuşu başlık
      yazılırken harf siler.
    - ⌦ ve ⌃D tuvalde node silmeye devam eder. Bunlar macOS'un tuşları,
      tabloda yoklar. Delete Node başka tuşa geçse de silerler.
    - macOS'un Return gibi gönderdiği tuşlar, keypad Enter ve ⇧↩ gibi, o an
      ↩'yi tutan tuval komutunu çalıştırır. ⌃H de o an ⌫'yi tutanı. ↩'yi ya
      da ⌫'yi hiçbir tuval komutu tutmuyorsa bu tuşlar bir şey yapmaz.
      Başlık yazılırken keypad Enter da ↩ gibidir, ⇧↩ ise satır ekler.
  - Mindy'nin bilmediği bir sebeple iki menü komutunun varsayılan kısayolu
    aynı olursa, kullanıcıya giden sürüm çökmez: kısayolu boş bırakır.
    Kullanıcı seçti (2026-12-09). Sebep: Format menüsündeki bazı
    kısayolları macOS veriyor. Aşağıdakileri kullanıcı seçmedi:
    - Menüde önce gelen komut kısayolu tutar, sonrakinin kısayolu boş kalır.
    - Debug build açılırken bu çakışmada durur, böylece testler onu yakalar.
