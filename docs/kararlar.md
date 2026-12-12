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
  - XMind'daki oklar (relationship) ilişki link'i olacak. Okun yazısı link
    yazısı olur ("Link yazısı").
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

## Üçüncü turun özellikleri: terminal paneli

Kullanıcı bunları 2026-12-09'daki iki sorgu session'ında istedi ve seçti.
"Önerildi" diye işaretlenenler kullanıcıya ayrıca sorulmadı. Claude önerdi,
kullanıcı aynı gün hepsini bir özetle birlikte onayladı. 2026-12-10'da link
yazısı, harita araçlarının `MindyCore`'daki modeli, MCP sunucusu, terminal
paneli ve Claude'u başlatmak yazıldı. Aynı gün Claude harita kurallarını da
almaya başladı (T26), terminal panelinin ve Claude'un UI testleri de geçti
(`docs/plan.md`, "Üçüncü tur").

### Claude ve harita

- Claude Code haritayı Mindy'nin MCP sunucusuyla değiştirir (ADR 0004). MCP,
  bir programın Claude Code'a araç sunduğu standart yol. Araçlar bugünkü
  düzenleme komutlarını çağırır.
- Sunucuya sadece Mindy'nin kendi terminal paneli ulaşır. Başka bir
  terminalde çalışan Claude ulaşamaz.
  - Sunucu sadece bu Mac'ten ulaşılabilen bir portta (127.0.0.1) açılır, ve
    bir anahtar ister.
  - Anahtar her terminal paneli için ayrı. Sunucu, anahtardan hangi haritanın
    konuşulduğunu bilir. Böylece bir pencerenin Claude'u başka bir pencerenin
    haritasına ulaşamaz (önerildi).
  - Tarayıcıdan gelen istek, yani `Origin` başlığı taşıyan istek reddedilir
    (önerildi).
- Her harita penceresinin kendi terminal paneli ve kendi Claude session'ı
  var. Claude sadece o haritayı görür. Sıfırdan harita: File > New, sonra o
  pencerenin terminal paneli.
- Claude ilk adımda içeriği ve yapıyı değiştirir:
  - node açma, silme, taşıma ve sıralama;
  - başlık, not, web adresi ve marker;
  - yapı link'i, ilişki link'i ve link yazısı;
  - katlama.
  Renk, tema, yerleşim ve resim sonraki adımda.
- "Taşıma", bir node'un yapı link'ini başka bir node'dan alması. Merkez node
  ve serbest node açmak da araçlarda var. Bu node'ların yerini Claude değil
  Mindy seçer: boş haritada ortaya, dolu haritada var olan ağaçların yanına
  (önerildi).
- Araçlar birçok değişikliği tek çağrıda alır. Bir çağrı ya bütünüyle
  uygulanır ya hiç uygulanmaz. Reddedilirse hata, hangi parçanın neden
  reddedildiğini söyler (`EditRejection`), ve Claude'a haritayı yeniden
  okumasını söyler. Id'ler o anki haritaya göre denetlenir (önerildi).
- Claude haritayı girintili bir liste olarak okur: her node id'si ve
  başlığıyla, notlar, web adresleri, marker'lar, katlı ve seçili node'lar
  işaretli. Birden çok yapı link'i alan node bir kez yazılır. İlişki link'leri
  ayrı bir listede. Bir node'un altı ayrı okunabilir (önerildi).
- T22'de kullanıcıya sorulmadan seçilenler (2026-12-10):
  - Bir parça, aynı listede önce açılan bir node'a etiketle değinir. Araç,
    etiketli node'ların id'lerini döner.
  - Komutun yerini istediği node bir katlamanın altında gizliyse parça
    reddedilir. Hata, açılması gereken katlı node'ları sayar. Mindy
    katlamayı kendisi açmaz.
  - Taşınan node, yeni kaynağının sırasının sonuna girer. Birden çok yapı
    link'i alan bir node taşınmaz, parça reddedilir. Claude o link'leri tek
    tek siler ya da çizer.
  - Claude dengesiz bir map'te bir ana node'un sırasını değiştirince öteki
    ana node'lar taraflarında kalır. Sırası değişen node, eklenen bir node
    gibi sırada kendinden önceki node'un tarafına geçer, ilk geliyorsa sağa.
  - Marker eklemek ve silmek ayrı parçalar. Node'da zaten olan marker'ı
    eklemek, olmayanı silmek bir şey değiştirmez.
  - Yeni merkez node ve serbest node, haritanın çizilen alanının sağına,
    üst kenarı hizasına gelir. Aradaki boşluk XMind sayfalarının
    arasındakiyle aynı.
  - Girintili listede yazılar JSON'daki gibi tırnaklıdır, böylece çok
    satırlı bir başlık tek satırda kalır. Her node'un yanında aldığı yapı
    link'inin id'si yazar. Böylece Claude o link'i silebilir. Birden çok
    yapı link'i alan node ilk yerinde tam yazılır, ötekilerde "shown above"
    diye anılır.
- Büyük bir haritada okuma aracı yine haritanın tamamını verir. Claude Code
  50.000 karakteri geçen cevabı bir dosyaya yazar, Claude da dosyayı
  parça parça okur. Mindy bir sınır koymaz, listeyi kesmez. Kullanıcı
  2026-12-10'da seçti. O gün arşivin 172 haritasının 19'unda liste
  50.000 karakteri geçiyordu (`docs/plan.md`, "T22'nin sonucu").
- Undo: bir istekte Claude ne yaptıysa tek bir undo adımıdır, Edit menüsünde
  "Undo Claude".
  - İsteğin başını ve sonunu Claude Code'un hook'ları Mindy'ye haber verir.
  - Claude çalışırken kullanıcı haritayı değiştirirse Claude'un adımı orada
    kapanır. Kullanıcının değişikliği ayrı bir adım olur, Claude'un sonraki
    değişiklikleri yeni bir adım açar.
  - İsteğin bittiğini haber veren hook gelmezse adım, kullanıcının bir
    sonraki isteğinde ya da ilk düzenlemesinde kapanır.
- Kullanıcı bir başlık yazarken ya da bir node'u sürüklerken Claude'un
  değişikliği bekler. Bekleme sınırı bir knob. Sınır aşılınca Claude'a
  "kullanıcı düzenliyor" cevabı döner (önerildi).
- Claude tuvaldeki seçimi görür.
- Claude'un eklediği ya da değiştirdiği node'lar tuvalde birkaç saniye
  vurgulanır. Ekran, sadece ilk değişiklik görünmüyorsa oraya kayar
  (önerildi).
- Mindy'nin araçları önceden izinlidir. Mindy, Claude'u `mcp__mindy__*`
  izniyle başlatır. Dosya, shell ve web izinleri kullanıcının Claude Code
  ayarlarında kalır.
- T23'te kullanıcıya sorulmadan seçilenler (2026-12-10):
  - Haritayı okuyan `read_map` ve değişiklik listesini uygulayan
    `change_map`. T26 üçüncü bir araç ekledi: rehberin ayrıntısını okuyan
    `read_guide`.
  - Bir değişikliğin türü, `MapChange`'in o türdeki case'inin adıyla yazılır,
    örneğin `addNode`. Alanların adları `MapChange.schemas`'ta.
  - Sadece rakamlardan oluşan bir yazı node id'si sayılır, çünkü Claude
    id'leri sık sık tırnak içinde yazıyor. Bu yüzden bir etiket sadece
    rakam olamaz.
  - Bir değişiklikte ya da bir aracın argümanlarında tanınmayan bir alan
    varsa liste reddedilir. Böylece yanlış yazılmış bir alan sessizce
    atlanmaz.
  - Kullanıcı düzenlerken değişiklik en çok `MCPServer.editWaitLimit` kadar
    bekler. Okuma beklemez.
  - Anahtarsız ya da yanlış anahtarlı istek 401, `Origin` taşıyan istek 403
    alır. İkisinde de isteğin gövdesi beklenmez, bağlantı kapanır.

### Terminal paneli

- Terminal paneli kullanıcının shell'ini açar, ve içinde Claude'u Mindy'nin
  ayarlarıyla başlatır. Claude'dan çıkınca shell kalır.
- Claude'u başlatan komut Settings'ten değiştirilebilir. Varsayılanı
  `claude`. Mindy kendi ayarlarını komutun sonuna ekler, yani komut aldığı
  argümanları `claude`'a geçirmeli.
- Başlatma (önerildi):
  - Shell, kullanıcının login shell'i, etkileşimli açılır. Böylece
    `.zshrc`'de tanımlı bir komut da bulunur.
  - Mindy her terminal paneli için dört dosya yazar: MCP ayarı
    (`--mcp-config`), hook'larla izin kuralını taşıyan ayar (`--settings`),
    Claude'a giden rehber (`--append-system-prompt-file`, T26) ve hook'un
    gönderdiği header'lar. Dosyaların yolu shell'e environment değişkeni
    olarak verilir. Anahtar dosyaların içindedir (T25'te değişti, aşağıda).
  - Komut shell'in ilk işi olarak çalışır, terminale elle yazılmış gibi
    görünmez.
  - "Start Claude" düğmesi komutu shell'e yazar. Shell'de o an başka bir şey
    çalışıyorsa düğme kapalıdır.
- Terminal paneli haritanın klasöründe açılır. Kaydedilmemiş harita için
  Mindy'nin kendi klasöründe: `~/Library/Application Support/Mindy/Untitled
  Maps`. XMind'dan açılan harita da Mindy dosyası olarak kaydedilene kadar
  bu klasörü kullanır. Claude Code başladığı klasöre güvenilip
  güvenilmediğini soruyor. Mindy bu klasöre başka bir şey koymuyor. Önce ev
  klasöründe açılıyordu. Hayır diyen kullanıcı harita kaydedilene kadar
  Claude'u kullanamıyordu (kullanıcı seçti, 2026-12-12).
- Komut bulunamazsa terminal paneli Claude Code'un kurulum sayfasını ve
  Settings'teki komut alanını gösterir. Terminal yine çalışır. Mindy Claude
  Code'u kurmaz.
- Terminal paneli sağda, altta ya da ayrı bir pencerede durur. Yer View
  menüsünden seçilir ve hatırlanır. Varsayılan yer sağ: tuval ile özellik
  paneli arasında.
- Harita açılınca terminal paneli kapalı gelir. View menüsünden ya da araç
  çubuğundaki butondan açılır. Menü komutunun kısayolu yok, Settings'ten
  verilebilir. Buton varsayılan olarak araç çubuğunda durur (önerildi).
- Terminal paneli gizlenince ya da ayrı penceresi kapanınca Claude çalışmaya
  devam eder. Araç çubuğundaki buton, Claude çalışırken bunu gösterir.
- Harita penceresi kapanınca Claude da kapanır. Claude o an çalışıyorsa önce
  sorulur. Mindy, Claude'un çalıştığını hook'lardan öğrenir.
- Harita yeniden açılınca Claude aynı konuşmaya döner:
  - Mindy Claude'u ilk kez başlatırken bir session id üretir
    (`--session-id`), yeniden açılınca `--resume` kullanır.
  - Dosya yolu ile session'ın eşlemesi bu Mac'te, kütüphane dosyasının
    yanında bir dosyada durur. Haritanın dosyasına yazılmaz.
  - Devam edemezse yeni bir session başlar. Örnek: Claude Code eski
    konuşmaları siliyor (`cleanupPeriodDays`), ya da komut başka bir config
    klasörü kullanan bir komutla değişmiş (önerildi).
  - Kaydedilmemiş bir harita ilk kayda kadar hatırlanmaz (önerildi).
- Terminal paneli seçiliyken düz tuşlar ve ⌃ ile basılan tuşlar terminale
  gider. ⌘ ile basılanlar menüye gider: ⌘Z haritayı geri alır, ⌘C ve ⌘V
  terminalde kopyalar ve yapıştırır. ⌃ ile verilmiş bir menü kısayolu
  terminal paneli seçiliyken çalışmaz (önerildi).
- Terminali SwiftTerm çizer. Önce bir denemeyle doğrulanır, sonra tam bir
  sürüme pin'lenir.
- T24'te kullanıcıya sorulmadan seçilenler (2026-12-10):
  - "Alt", tuvalin altı. Terminal paneli kenar çubuğu ile özellik paneli
    arasında, tuvalle aynı genişlikte durur.
  - Terminal paneli açılınca klavye terminale geçer. Terminal seçiliyken
    panel gizlenirse klavye tuvale döner.
  - ⌘ olmayan her tuş, ⌃'li ya da ⌃'siz, terminal seçiliyken menüden önce
    terminale gider. Yani menü komutuna verilmiş bir F tuşu da o sırada
    çalışmaz.
  - ⌘ ile ⌃ birlikte basılınca tuş ⌘'li sayılır ve menüye gider. Örnek: Show
    Sidebar, ⌃⌘S.
  - Menüde karşılığı olmayan bir ⌘ tuşunu Mindy yakalamaz, SwiftTerm'e
    bırakır.
  - Shell, Terminal'deki gibi kullanıcının login shell'i olarak açılır.
    bash kullanan biri için bu, `.bashrc`'yi değil `.bash_profile`'ı okumak
    demek.
  - Shell'in ortamı app'in ortamıdır. Mindy bir Claude Code session'ından
    açılmışsa o session'ın değişkenleri çıkarılır. `LANG` yoksa
    `en_US.UTF-8` verilir.
  - Shell çıkınca terminalde "[Process completed]" yazar. Terminal paneli
    bir sonraki açılışında yeni bir shell başlatır.
  - Harita penceresi kapanınca Mindy shell'e SIGHUP gönderir, Terminal
    gibi. Etkileşimli zsh SIGTERM'ü yok sayıyor. Shell bitince, shell'in o an
    önünde çalışan işi, örneğin Claude'u, macOS kapatıyor. Mindy o işe
    ayrıca SIGHUP göndermez: gönderdiği bir dönem oldu, ama gerekmediği
    ölçüldü (`docs/plan.md`, "Üçüncü turun review'ü"). SIGHUP'ı yok sayıp
    açık kalan bir shell'in önündeki işe ne olduğu denenmedi.
  - Terminal panelinin ayrı penceresi kapanınca panel gizlenir. Harita
    penceresi kapanınca o pencere de kapanır.
  - Terminalin renkleri macOS'un yazı renkleridir, koyu modu izler. Koyu
    modu izlediği doğrulanmadı.
  - Panelin ilk genişliği sağda 420, ilk yüksekliği altta 220 punto.
    Kullanıcının sürükleyerek verdiği boyut hatırlanmaz.
  - Bölme çizgisi sürüklenince panel sağda 240 puntodan dar, altta 120
    puntodan alçak olmaz. Ayrı penceresinin en küçük boyu da bu.
  - Pencere büyüyüp küçülünce panel boyunu korur, aradaki farkı tuval alır
    (kullanıcı seçti, 2026-12-12).
  - Panel açılınca pencere büyümez, panelin yerini tuval verir. Önce sağdaki
    panel pencereyi yaklaşık 245 punto büyütüyor ve 420 yerine o kadar
    açılıyordu. Önce sorulmadan seçildi, kullanıcı onayladı (2026-12-12).
  - Şeritte mesaj ve "Start Claude" bir satırda, "Install Claude Code…" ve
    "Settings…" altındaki satırda durur. Tek satırda panelin ilk genişliği
    mesaja yer bırakmıyordu (2026-12-12).
- T25'te kullanıcıya sorulmadan seçilenler (2026-12-10):
  - Anahtar environment değişkeniyle değil, iki dosyanın içinde verilir:
    MCP ayarında ve hook'un header'larında. Claude Code'un dökümanı
    `--mcp-config` dosyasında değişken açılımı olup olmadığını yazmıyor.
    Dosyalar kullanıcının geçici klasöründe duruyor, onu sadece kullanıcı
    okuyabiliyor. Harita penceresi kapanınca silinir.
  - Hook komutu anahtarı argümanlarında taşımaz, header'ları dosyadan
    okur. Mac'in başka bir kullanıcısı çalışan bir komutun argümanlarını
    `ps` ile okuyabiliyor. Bu Mac'te doğrulandı (2026-12-10).
  - Hook'lar Mindy'ye `curl` ile, MCP sunucusunun `/hooks` yoluna,
    haritanın anahtarıyla gelir. Hook komutu hiçbir şey yazmaz, ve her
    zaman başarıyla biter. Yazdığı şey Claude'a giderdi, exit 2 de
    kullanıcının isteğini engellerdi.
  - Esc ile kesilen istek Claude Code'un `Interrupt` hook'uyla biter. Bu
    hook Claude Code 2.1.335'te geldi. Stop hook'u o durumda çalışmıyor.
  - Claude ancak o haritanın session'ını başlattığı biliniyorsa ve
    session'ın transcript dosyası duruyorsa `--resume` ile devam eder.
    Yoksa yeni session başlar. Hiç mesaj yazılmamış bir session'ın
    transcript'i yok, ona devam edilmez.
  - `--resume` Claude'u başlatamazsa terminal panelinin üstündeki şerit
    "Claude Code did not start." der. "Start Claude" o zaman yeni bir
    session başlatır. Örnek: komut başka bir config klasörü kullanan bir
    komutla değişmiş.
  - Şerit, shell terminali iki saniye boyunca kendine aldığında çıkar.
    Claude hiç başlamadıysa kurulum sayfasını ve Settings'i gösterir.
    Claude çıktıysa sadece "Start Claude"ı.
  - "Start Claude" komut satırını terminale yazar, kullanıcı onu görür.
    Komut Settings'in o anki komutudur.
  - Shell terminali kendine aldığında Claude çalışmıyor sayılır, hook'lar
    ne demiş olursa olsun.
  - Kullanıcı özellik panelinde bir nota, web adresine ya da link yazısına
    yazarken de Claude'un değişikliği bekler.
  - Terminal ayrı penceredeyse, terminalin penceresi öne gelince harita
    penceresindeki başlık editörü ve özellik panelindeki yazı yazıldığı
    gibi uygulanır. Yoksa Claude'un değişikliği, kullanıcı harita penceresine
    dönüp yazmayı bitirene kadar beklerdi (review'den sonra, 2026-12-10).
    Açık bir düzenleme yoksa harita penceresi klavyeyi bırakmaz, örneğin
    arama kutusu (kullanıcı seçti, 2026-12-11).
- Review'ün önerilerinden kullanıcının 2026-12-11'de seçtikleri:
  - "Start Claude" komutu yazmadan önce prompt'ta yarım yazılmış satırı
    siler (⌃E ⌃U). Yoksa o satır komutun önünde çalışırdı.
  - Yerel sunucu açılırken hata verirse bir sonraki terminal paneli
    yeniden dener. Testi yok (kullanıcının kararı, 2026-12-11). Dinleyici
    hata vermeden arada kalırsa denenmez (`docs/plan.md`, "Üçüncü ve son
    tur").
  - Sunucunun portu beklenirken harita penceresi kapanırsa shell hiç
    başlatılmaz. Testi yok (kullanıcının kararı, 2026-12-11).
  - Araç çubuğundaki Terminal butonu Claude çalışırken dolu ikonla çizilir.
  - Değişiklik vurgusu: Claude'un eklediği, değiştirdiği ve başka bir
    node'un altına bağladığı node'lar 3 saniye turuncu bir halkayla
    işaretlenir. Sadece sırası değişen kardeş node'lar işaretlenmez. Bir
    katlamanın gizlediği node işaretlenmez. Ekran, işaretlenen node'ların id
    sırasıyla ilki görünmüyorsa oraya kayar.
  - Claude çalışırken harita kaydedilirse istek iki undo adımına bölünür.
    Yoksa kaydedilmiş harita değişmiş ama "edited" değil görünürdü.
  - Session eşlemesi SessionStart'ta ve her kayıtta yazılır. Finder'da
    taşınan harita eşlemesini kaybeder, yeni bir konuşma başlar.
  - Settings'teki Claude komutu boşsa komut `claude`.

### Harita kuralları

- Claude'un harita kurallarının gerekçesi `docs/harita-ilkeleri.md`'de,
  kuralların kendisi İngilizce olarak `Mindy/MapGuide.md`'de. Bir kural iki
  dosyada aynı kodu taşır. Bir test kodların eşleştiğini kontrol eder
  (önerildi).
- Kuralların kısa çekirdeği her session'da Claude'a verilir. Ayrıntılı
  rehberi Claude bir harita aracıyla okur. Rehber harita türüne göre
  bölümlere ayrılır.
- Kullanıcı kendi harita kurallarını `~/Library/Application
  Support/Mindy/MapRules.md`'ye yazabilir (dosya adı önerildi). Mindy
  onları çekirdekle birlikte her session'da verir. Çakışırsa kullanıcının
  kuralı kazanır.
- Claude sıfırdan bir harita kurmadan önce her zaman sorar: odak sorusu,
  okuyucu ve harita türü. İstek bunların cevabını zaten veriyorsa yeniden
  sormaz. Amaç öğrenmekse haritanın tamamını mı, iskeletini mi kuracağını da
  sorar.
- Claude var olan bir haritayı sormadan iyileştirir, sonunda neyi
  değiştirdiğini özetler. İsteğin dışındaki sorunları değiştirmez, özette
  önerir.
- Claude kurduğu haritayı kurallara göre kendisi kontrol eder. Mindy'de
  kontrol aracı yok.
- Analizde Mindy'nin kendisi için ürün fikirleri de var ("Taslaktan
  alınmayanlar"). Bunlar karar değil.
- T26'da kullanıcıya sorulmadan seçilenler (2026-12-10):
  - Çekirdek, `MapGuide.md`'de "## Process"ten önceki her şeydir: giriş,
    terimler ve Core. Gerisini `read_guide` harita aracı verir. Harita
    türü verilirse sadece o türün bölümünü, verilmezse bütün türleri.
    Süreç, kurallar ve kontrol listesi her zaman gelir.
  - Kullanıcının kuralları çekirdeğin arkasına "The user's rules
    (MapRules.md)" başlığıyla eklenir. Dosya boşsa ya da yoksa başlık da
    eklenmez.
  - `MapRules.md` Claude her başlatıldığında yeniden okunur. Devam eden bir
    konuşma başladığı kuralları tutar: Claude Code sistem prompt'unu ilk
    istekte kaydedip `--resume`'da aynen kullanıyor (`claude --help`,
    `--system-prompt-snapshot`). Değişen kurallar haritanın bir sonraki
    yeni konuşmasında, ya da konuşma compact edilince geçerli olur.
  - Gerçek Claude testi `MindyCore`'da, `claude -p` ile koşar. Harcamanın
    üst sınırı 10 dolar (`--max-budget-usd`). Test her model çağrısının
    harcamasını bir dosyaya yazar (kullanıcı istedi, 2026-12-11). Sınır
    sadece testte var: `--max-budget-usd` sadece `-p` ile çalışıyor
    (`claude --help`), terminal panelindeki Claude'a konamıyor.

### Link yazısı

- İlişki link'i kısa bir yazı taşıyabilir. Yapı link'inin yazısı yok.
- Yazı dosyaya kaydedilir, ve tuvalde link'in ortasında çizilir. Özellik
  panelinde düzenlenir (önerildi).
- XMind'daki okların yazısı içe aktarılır. Yazının kendi biçimi (kalın,
  renk gibi) aktarılmaz, raporlanır.
- Kullanıcı 2026-12-10'da şunları seçti:
  - Yazılı bir ilişki link'i yapı link'ine çevrilince yazı silinir. Tek bir
    undo adımı ikisini birlikte geri getirir.
  - .mindy formatının sürümü 1 kalır. Eski bir Mindy build'i yazılı bir
    haritayı açar ama yazıları görmez. Haritayı kaydederse yazılar silinir.
    O gün GitHub'daki repo'da ne tag ne de release vardı, Homebrew tap'i de
    yoktu. Yani Mindy'nin dağıtılmış bir build'i yoktu.
  - Yazı "üstüne çizilmez" kuralına ("Yerleşim") girmez. Link gibi node'ların
    üstüne gelebilir. Okunsun diye arkası tuvalin rengiyle boyanır.
  - Arama link yazısında aramaz.
- Dışa verme yazıyı tuvaldeki gibi çizer. Yazının rengi arkasındaki renge
  göre seçilir: beyaz okunuyorsa beyaz, okunmuyorsa koyu gri. Koyu modda
  arkası tuvalle birlikte döndüğü için yazı da döner. Bu varsayılanlar
  kullanıcıya sorulmadan seçildi (2026-12-10).

### Testler

- Harita araçları, Claude'un göndereceği isteklerin aynısı gönderilerek
  test edilir.
- Terminal paneli bir UI testiyle açılır. UI testi gerçek Claude'u değil,
  sahte bir komutu başlatır (önerildi).
- Gerçek Claude'la bir test de var. Arşiv testleri gibi sadece istenince
  koşar. Boş bir haritaya sabit bir istek verir. İstek odak sorusunu,
  okuyucuyu ve harita türünü de söyler, böylece Claude soru sormadan kurar
  (önerildi).
