# Mindy

Mac'te çalışan, açık kaynak ve serbest bir mind mapping uygulaması. XMind
haritalarını içe aktarır, ama kendi formatında saklar.

## Harita ve yapısı

**Harita**:
Tek bir dosyada saklanan ve sınırsız tek bir yüzeye yayılan node ve link'lerin
bütünü. Bir haritada birbirine bağlı olmayan birden çok node kümesi olabilir.
_Kullanma_: doküman, sayfa, sheet

**Tuval**:
Bir haritanın sınırsız çizim yüzeyi. Her haritanın tek bir tuvali vardır.
_Kullanma_: canvas, sayfa

**Node**:
Haritada metin taşıyan tek bir öğe. Bir node'un kaç link'e katılacağının
sınırı yoktur.
_Kullanma_: topic, konu, düğüm

**Link**:
Bir node'dan başka bir node'a giden yönlü çizgi. Haritada bundan başka çizgi
türü yoktur. Her link ya yapı link'i ya ilişki link'idir, ama bu bir tür değil,
link'in açılıp kapanabilen bir ayarıdır. Yön bir anlamdır, ok ucu gizli olsa da
vardır. Bir node'a eklenen web adresi link değildir.
_Kullanma_: bağlantı, ok, edge

**Yapı link'i**:
Yapıya katılan link. Renk akışı, seviye, yerleşim ve katlama sadece yapı
link'lerini izler. Yapı link'leri hiçbir zaman döngü kurmaz.
_Kullanma_: dal, branch, parent-child

**İlişki link'i**:
Yapıya katılmayan link. İki node'un ilişkili olduğunu gösterir ama renk
akışını, seviyeyi, yerleşimi ve katlamayı etkilemez.
_Kullanma_: relationship, serbest ok

**Link yazısı**:
İlişki link'inin taşıdığı kısa yazı, çoğu zaman bir fiil öbeği. Kaynak node,
yazı ve hedef node birlikte bir cümle kurar: "Loose Coupling, geliştirir,
Testability". Yapı link'inin yazısı yoktur.
_Kullanma_: etiket, label, link başlığı

**Kontrol noktası**:
İlişki link'inin eğrisinin, bir ucunun yakınında hangi yöne büküldüğünü
belirleyen nokta. Her ucun en çok bir kontrol noktası vardır. Olmayan uçta
eğri varsayılan bükümünü alır.
_Kullanma_: tutamak, handle

**Merkez node**:
Elle merkez diye işaretlenmiş node. Bir haritada birden çok merkez node
olabilir. Merkez node yapı link'i almaz: birine yapı link'i verilirse işareti
kalkar.
_Kullanma_: kök, root, central topic

**Merkez başlığı**:
Bir merkez node'un üstünde duran ve onunla birlikte taşınan kısa ad. XMind'dan
gelen haritada sayfanın adıdır.
_Kullanma_: sayfa adı, sheet title

**Serbest node**:
Hiç yapı link'i almayan ve merkez diye işaretlenmemiş node.
_Kullanma_: floating topic, detached topic

**Kardeş node**:
Bir node'la tam olarak aynı node'lardan yapı link'i alan node.
_Kullanma_: sibling

**Seviye**:
Bir node'un yapı link'leri boyunca merkez node'a olan uzaklığı. Merkez
node'dan bir adım uzaktakiler ana node'dur. Daha uzaktakiler ve serbest
node'ların altındakiler alt node'dur. Bir node'a iki farklı uzaklıktan
ulaşılıyorsa yakın olan sayılır.
_Kullanma_: derinlik, depth, level

## Yerleşim

**Yerleşim**:
Bir node'un yapı link'i verdiği node'ların o node'un çevresine dizilme kuralı:
map, logic sağ, logic sol ya da org-chart. Node'lar eklenip değiştikçe
kendiliğinden uygulanır.
_Kullanma_: layout, structure, düzen

**Dengeli map**:
Ana node'ların hangi tarafta duracağını yerleşimin seçtiği map. Ana node'lar
sırayla, o an kısa kalan tarafa gider. Bir ana node'un altı büyüyünce
öteki ana node'lar taraf değiştirebilir.
_Kullanma_: balanced map, saat yönünde map, clockwise

**Dengesiz map**:
Sırayla ilk kaç ana node'un sağda duracağını haritanın sakladığı map. Ana
node'lar sadece öteki tarafa sürüklenince taraf değiştirir.
_Kullanma_: unbalanced map

**Sabit node**:
Yeri yerleşimle değil elle belirlenen node. Elle bir yere sürüklenen node ve
birden çok yapı link'i alan node sabittir. Kardeşlerinin arasına sürüklenen
node sabit olmaz, sabitse sabitliği kalkar. Sabitlik bir komutla da
kaldırılabilir. Birden çok yapı link'i alan node her zaman sabit kalır. Sabit bir node'un altındakiler onunla birlikte
taşınır ve yerleşime göre dizilmeye devam eder.
_Kullanma_: pinned, kilitli node

**Ağaç**:
Yeri elle verilen bir node, yani bir merkez node, serbest node ya da sabit
node, ve yerleşimin onun yanına ya da altına dizdiği node'lar. Başka bir
ağaca değen ağaç, çizimde bütün olarak yukarı ya da aşağı kayar
("Yerleşim", `docs/kararlar.md`). Harita bir ağaç değildir. Bir haritada
birçok ağaç olabilir.
_Kullanma_: grup, küme

**Katlama**:
Bir node'un yapı link'leriyle ulaşılan ve başka hiçbir açık yoldan
ulaşılamayan node'ları gizlemek. Başka bir yoldan da ulaşılan node görünür
kalır.
_Kullanma_: collapse, daraltma

**Katlama rozeti**:
Katlı bir node'un yanında, katlamanın onun altında gizlediği node'ların
sayısı. Node'un yapı link'i verdiği node'ların gideceği taraftadır. Tıklanınca
node açılır. Hiçbir node gizlemeyen katlı node'un rozeti yoktur.
_Kullanma_: badge, sayaç

## Node'un içeriği

**Resim**:
Bir node'un başlığının üstünde duran tek resim.
_Kullanma_: image, görsel

**Web adresi**:
Bir node'a eklenen tek bir adres. Başlığın sağında bir küre ikonuyla görünür.
Link değildir.
_Kullanma_: href, hyperlink, bağlantı

**Not**:
Bir node'a eklenen düz metin. Başlığın sağında bir sayfa ikonuyla görünür.
Özellik panelinde yazılır.
_Kullanma_: notes, açıklama, yorum

**Marker**:
Başlığın solunda duran küçük işaret. Dört ailesi var: öncelik, görev, bayrak
ve yıldız. Bir node'da her aileden en çok bir marker olur.
_Kullanma_: ikon, etiket, label

**Kısmi biçim**:
Başlığın bir kısmının node'un yazısından farklı biçimi: yazı tipi, boyut,
kalınlık, italik, renk, altı çizili ya da üstü çizili. Biçimi aynı olan her
parçaya run denir. Başlığın tamamı node'un yazısındaysa kısmi biçim yoktur.
_Kullanma_: rich text, zengin metin, attributed title

**İçe aktarma raporu**:
XMind dosyası açılınca bir kez çıkan liste. Dosyada olup Mindy'nin okumadığı
her şeyi, dosyada kaç yerde geçtiğiyle yazar.
_Kullanma_: uyarı, log

## Gezinme

**Arama**:
Başlığında ya da notunda yazılan metin geçen node'ları bulmak. Büyük-küçük
harf, şapka ve i'nin noktası sayılmaz: "isik" "Işık"ı bulur. Katlamanın
gizlediği node'lar da bulunur.
_Kullanma_: find, filtre

**Merkez listesi**:
Kenar çubuğunda haritanın merkez node'larının listesi. Her merkez node,
merkez başlığı varsa onunla, yoksa kendi başlığıyla görünür.
_Kullanma_: sayfa listesi, sheet listesi

**Mini harita**:
Kenar çubuğunun altında tuvalin tamamının küçük çizimi. Node'lar yazısız,
renkli kutulardır. Ekranda görünen kısım bir çerçeveyle gösterilir.
_Kullanma_: minimap, navigator, overview

## Dışa verme

**Dışa verme**:
Haritanın tamamını ya da seçili kısmını PNG ya da PDF dosyası olarak yazmak.
Dosya tuvalde görüneni çizer, seçimi çizmez. PDF'te yazı metin olarak kalır.
_Kullanma_: export, çıktı alma

**Seçim**:
Tuvalde seçilen node'lar ve link'ler. Onlardan ulaşılan node'ları içermez.
_Kullanma_: selection

**Seçim dikdörtgeni**:
Boş tuvalde fareyle sürüklenince çizilen dikdörtgen. Değdiği node'ları seçer.
_Kullanma_: marquee, rubber band, lasso

**Seçili kısım**:
Seçili node'lar, onların yapı link'leriyle ulaşılan ve ekranda görünen
node'lar, ve iki ucu da bunların içinde olan link'ler. Katlamanın gizlediği
bir node'un ötesine geçilmez.
_Kullanma_: alt ağaç

## Renk ve stil

**Renk akışı**:
Kendi rengi olmayan bir node'un, yapı link'i aldığı node'un rengini alması.
Akan renk node rengidir. Merkez node'dan yapı link'i alan node rengini, ana
node'ların palet rengi açıksa paletten sırasına göre alır. Tema bir seviyede akışı kapatabilir,
o seviyedeki node temanın rengini kullanır. Birden çok yapı link'i alan node
renk almaz, temanın rengini kullanır. Kendi rengi olmayan bir yapı link'i
ucundaki node'un rengini alır, ilişki link'i ise temanın rengini.
_Kullanma_: miras, inheritance

**Node rengi**:
Bir node'un ve aldığı yapı link'inin rengi. Dolgusundan, yazı renginden ve
kenar renginden ayrıdır. Renk akışıyla akan budur. Tema dolguyu, yazıyı ya da
kenarı node renginden türetebilir. Node'a elle verilen dolgu, yazı ya da kenar
rengi akmaz.
_Kullanma_: dal rengi, branch color

**Tema**:
Seviyeye göre varsayılan stillerin tamamı: renk, yazı tipi, şekil ve link
stili. Bir palete bağlıdır. Node'a elle verilen stil temanınkinden üstündür.
Haritanın bir varsayılan teması vardır. Her merkez node ve her serbest node
kendi temasını seçebilir. Bir node, yapı link'leriyle ulaşıldığı ve temasını
seçmiş node'un temasını kullanır. Böyle bir node yoksa, ya da birden çok varsa
ve farklı temalar seçmişlerse, haritanın varsayılan temasını kullanır.
_Kullanma_: skin, stil şablonu

**Ana node'ların palet rengi**:
Haritanın, ana node'ların rengini paletten sırayla alıp almadığını söyleyen
ayarı. Ayarı olmayan haritada, temanın paleti varsa açık sayılır.
_Kullanma_: renkli dallar, multi-color branches

**Koyu mod**:
macOS koyu görünümdeyken tuvalin çizildiği renkler. Haritanın renkleri
değişmez, sadece çizim değişir. Açık tuvalli haritada gri tonlar döner,
canlı renkler kalır.
_Kullanma_: dark mode, gece modu

**Palet**:
Adı olan bir renk listesi. Renk seçerken kısayol olarak önüne gelir. Temalar
ana node renklerini bağlı oldukları paletten alır.
_Kullanma_: renk teması, color theme

**Kütüphane**:
Uygulamada kayıtlı paletlerin ve temaların bütünü. Haritalardan ayrı durur.
Bir harita, kullandığı tema ve paletlerin kopyasını kendi içinde taşır.
_Kullanma_: library, şablon deposu

**Kısayol**:
Bir komutu çalıştıran tuş, modifier'larıyla birlikte. Komutlar menü
komutları ve tuval komutları. Kullanıcı Settings penceresinde değiştirir.
_Kullanma_: key binding, hotkey, tuş ataması

**Tuval komutu**:
Menüde olmayan, tuvalin kendisinin çalıştırdığı komut: Add Node, Add Sibling
Node, Delete Node.
_Kullanma_: canvas key

## Claude ile çalışmak

Harita aracı, anahtar, terminal paneli, istek, undo adımı, değişiklik
vurgusu ve rehber yazıldı.

**Terminal paneli**:
Bir harita penceresinde, o haritanın shell'ini ve Claude session'ını
gösteren panel. Sağda, altta ya da ayrı bir pencerede durur. Her harita
penceresinin kendi terminal paneli vardır.
_Kullanma_: konsol, Claude paneli, chat paneli

**Claude komutu**:
Terminal panelinin Claude Code'u başlatmak için çalıştırdığı komut.
Kullanıcı Settings penceresinde değiştirir, varsayılanı `claude`.
_Kullanma_: Claude yolu, CLI ayarı

**İstek**:
Kullanıcının terminal panelinde Claude'a yazdığı bir mesaj, ve Claude'un
onun üzerine yaptıkları. Claude Code'un UserPromptSubmit hook'uyla başlar.
Stop hook'uyla biter. Claude çıkarsa, shell terminali geri alınca biter.
Esc ile kesilen isteğin Interrupt hook'uyla bittiği ise gerçek Claude Code'la
denenmedi. Bir istekte Claude'un haritada yaptıkları tek bir undo adımıdır.
_Kullanma_: prompt, görev

**Harita aracı**:
Mindy'nin MCP sunucusunun Claude'a sunduğu araçlardan biri. Claude haritayı
sadece bunlarla okur ve değiştirir. Bir çağrı birçok değişikliği birden
taşıyabilir, ve ya bütünüyle uygulanır ya hiç uygulanmaz.
_Kullanma_: tool, MCP fonksiyonu

**Anahtar**:
Mindy'nin MCP sunucusunun bir haritaya verdiği gizli yazı. Sunucuya gelen
istek anahtarı taşır, sunucu da anahtardan hangi haritanın konuşulduğunu
bilir. Bir anahtar başka bir haritaya ulaşmaz.
_Kullanma_: token, şifre, API key

**Rehber**:
Claude'a giden harita kuralları: her session'da verilen kısa çekirdek, ve
Claude'un bir harita aracıyla okuduğu, harita türüne göre bölümlenmiş
ayrıntı. `Mindy/MapGuide.md`'de durur. Gerekçeleri
`docs/harita-ilkeleri.md`'de.
_Kullanma_: talimat dosyası, kılavuz

**Odak sorusu**:
Bir ağacın cevapladığı soru. Bir ad değil, bir soru: "İyi bir yazılım
mühendisi neleri bilmeli?". Claude onu merkez node'un notuna yazar.
_Kullanma_: ana soru, merkez sorusu

**Kesim**:
Bir node'un altındakileri birbirinden ayıran tek ölçüt. Örnek: zamana göre,
parçalara göre, öneme göre.
_Kullanma_: sınıflandırma, kategori

**Değişiklik vurgusu**:
Claude'un eklediği ya da değiştirdiği node'ların tuvalde birkaç saniye
işaretlenmesi. Seçim değildir.
_Kullanma_: highlight, Claude seçimi
