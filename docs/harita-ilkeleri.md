# Harita kurmanın ilkeleri

Bu döküman, Claude'un Mindy'de bir harita kurarken ya da var olan bir haritayı
iyileştirirken uyacağı kuralların gerekçesi. Kuralların kendisi, Claude'a giden
İngilizce rehberde (`Mindy/MapGuide.md`) aynı kodlarla duruyor. Bir kural iki
dosyada aynı kodu taşıyor. Rehberdeki her kuralın gerekçesi burada.

Terminal paneli ve Claude'un harita araçları yazıldı. Ama Claude henüz
terminal panelinde başlamıyor ve bu kuralları almıyor (`docs/plan.md`,
"Üçüncü tur", T25 ve T26). Bu döküman onların kurallarını önceden yazıyor.

Terimler `GLOSSARY.md`'deki anlamlarıyla kullanılıyor. Dökümanın dayandığı iki
terim odak sorusu (R1) ve **kesim**: bir node'un altındakileri birbirinden ayırmak
için kullanılan tek ölçüt. Örnek: "Yazılım mühendisliği"nin altındakiler alanın boyutlarına
göre kesilebilir (tasarım, test, mimari), ya da zamana göre (dün, bugün, yarın).

## Kaynağı ve kapsamı

- Başlangıç noktası, kullanıcının verdiği "Online Mindmap Design: Prensipler
  ve Best Practices" adlı taslak. Taslak repo'da değil. Taslak, XMind arşivini web'de yayınlayan bir görüntüleyiciyi
  düşünerek yazılmış. Bu döküman taslaktan haritanın **içeriğine ve yapısına**
  dair olanı alıyor. Görüntüleyicinin özellikleri "Taslaktan alınmayanlar"
  bölümünde.
- Taslağın üstüne 2026-12-09'da üç araştırma yapıldı: haritaların öğrenmeye
  etkisi, yapılandırma yöntemleri, ve yapay zekanın kurduğu haritalar. Her
  araştırmanın birkaç iddiası kaynağın kendisi indirilerek doğrulandı.
- Kurallar Claude için yazıldı, ama bir insanın haritasına da uyuyor.
- Kullanıcı kendi kurallarını `~/Library/Application Support/Mindy/MapRules.md`
  dosyasına yazabilir. Mindy onları çekirdek kurallarla birlikte her session'da
  verir. Çakışırsa kullanıcının kuralı kazanır.

## Kanıtın gücü

Her kuralın yanında gerekçesinin ne kadar sağlam olduğu yazıyor:

- **A:** meta-analiz ya da birden çok deney.
- **B:** tek bir deney ya da küçük bir çalışma.
- **C:** yerleşik bir yöntem ya da uzman görüşü (Minto, Novak, Nielsen Norman
  Group, Shneiderman). Deneyle sınanmamış.
- **D:** satıcı rehberi (XMind, Miro) ya da bu dökümanın kendi çıkarımı.

Kanıtın genel durumu şöyle:

- Haritaların öğrenmeye faydası var, ama söylendiği kadar büyük değil.
  Haritayı **kurmak**, hazır bir haritayı **çalışmaktan** daha çok öğretiyor
  (A). Haritayı not almanın yerine koymanın faydası ise belirsiz (B).
- Yapay zekanın kurduğu haritalar üzerine tek bir küçük insan çalışması var.
  Bu çalışmada yapay zeka haritaları en çok **hiyerarşide** zayıf kaldı (B).
  Bu yüzden bu dökümanda en çok vurgulanan kurallar yapı kuralları (R4–R9).
- Sayı veren kuralların (kaç ana node, kaç kelime) hiçbirinin arkasında deney
  yok. Bunlar başlangıç ölçüsü, sınır değil.

## Amaç

### R1. Her harita bir soruyu cevaplar

Bir haritanın çıkış noktası bir ad değil, bir sorudur: "Yazılım mühendisliği" değil,
"İyi bir yazılım mühendisi neleri bilmeli?". Bu soruya **odak sorusu** denir.
Hangi node'un haritaya gireceğine, hangisinin dışarıda kalacağına bu soru karar
verir.

- Claude sıfırdan bir harita kurmadan önce her zaman sorar: odak sorusu (ya da
  amaç), okuyucu ve harita türü. Kullanıcı karar verdi, 2026-12-09.
- Amaç bir alanı öğrenmekse, Claude bir şey daha sorar: haritanın tamamını mı
  kursun, yoksa iskeletini mi (M4).
- İstek bu soruların cevabını zaten veriyorsa Claude onları yeniden sormaz.
- Claude odak sorusunu kurduğu ağacın merkez node'unun notuna yazar. Var olan
  bir notun üstüne yazmaz.
- Gerekçe: Novak ve Cañas, haritaya bir ad değil bir soru verilmesini, ve
  kurarken sorudan sapılmamasını söylüyor (C). Claude Code'un önerisi de amaç
  belirsizse önce soru sormak (C).

### R2. Bir ağaç, bir soru

Bir merkez node'un altındaki her şey aynı odak sorusuna hizmet eder. Bir ana
node kendi sorusu olacak kadar büyürse, Claude onu ayrı bir merkez node'a ya da
ayrı bir haritaya taşımayı önerir. Bir Mindy haritasında birden çok ağaç
olabiliyor. Her ağacın kendi odak sorusu var.

- Gerekçe: taslağın "Single Purpose" ilkesi (C). XMind'ın yapay zeka sayfası da
  istekte haritanın amacını ve kapsayacağı ayrıntıları söylemeyi öneriyor (D).

### R3. Okuyucu kim?

Kendisi için düşünen birinin haritası kısa ve kişisel olabilir. Başkasına
anlatan bir harita ise kendi başına okunur olmalı: başlıklar bağlamı bilmeyen
birine de bir şey söylemeli (R12).

- Gerekçe: taslağın giriş paragrafı (C).

## Yapı

Yapay zekanın en zayıf olduğu yer burası (He vd. 2025, B). Claude bu kuralları
her haritada, her seviyede uygular.

### R4. Her seviyede tek bir kesim

Bir node'un altındakiler tek bir ölçütle ayrılır. Kardeş node'lar aynı tür
fikirdir ve aynı soyutlama düzeyindedir. Ana node'lar içerik değil, alanın
açılarıdır.

Taslaktaki örnek: "Java", "Clean Code", "Git", "Microservices", "Unit Testing"
ve "SOLID" aynı seviyedeyse, okuyucu bunların nasıl ayrıldığını göremez. Dil,
ilke, araç ve mimari karışmış. "Diller", "Tasarım", "Mimari", "Test" ve
"Araçlar" diye kesilince her ana node alanın bir açısı olur.

- Kesimin tek doğrusu yok. Kural, seçilen kesimin içinde tutarlı kalmak.
- Gerekçe: Minto'nun ikinci kuralı, "bir araya gelen fikirler her zaman aynı tür
  fikirdir" (C, kitabın kendisi okunmadı, alıntı ikincil kaynaktan). Taslağın
  "Consistent Taxonomy" ilkesi.

### R5. Üst node altındakilerin ortak adıdır

Bir node'un başlığı, altındakilerin ortak adı ya da onlardan çıkan sonuçtur.
Test sorusu: "Bu node'ları neden bir araya getirdim, başkalarını değil?" Cevap
ya ortak bir özellik ya da birlikte bir sonuç doğuran adımlar olmalı. Cevap
yoksa bu node'lar aynı yere ait değil.

- Gerekçe: Minto'nun birinci kuralı, "her seviyedeki fikir altındakilerin
  özetidir", ve StrategyU'nun bir araya getirme testi (C, ikincil).

### R6. Kardeşler çakışmaz ve birlikte eksiksizdir

Kardeş node'lar birbiriyle çakışmaz, ve birlikte üst node'u kapsar. Buna MECE
deniyor (mutually exclusive, collectively exhaustive).

- Test: kardeşleri ikişer ikişer karşılaştır, aynı şeyi iki kez sayan var mı?
  Sonra sor: "Ne eksik?"
- "Diğer", "Çeşitli", "Genel" gibi bir başlık, kesimin temiz olmadığının
  işaretidir. Claude böyle bir kova açmaz. Bir şey hiçbir yere sığmıyorsa
  kesimi yeniden düşünür.
- Kavramsal alanlarda MECE çoğu zaman mümkün değil, ve zorlamak yanlış bir yapı
  üretir. O zaman bir kavram tek bir yerde durur, öteki yerlerle bağı bir
  ilişki link'iyle gösterilir (R18).
- Gerekçe: MECE'nin tanımı ve testleri vaka hazırlık sitelerinden ve
  Wikipedia'dan (C, ikincil). "Diğer" kovasına karşı kuralın herkese açık bir
  kaynağı bulunamadı, bu dökümanın kuralı (D).
  MECE'yi zorlamanın sınırını Wikipedia ve Umbrex söylüyor (C, ikincil).

### R7. Kardeşlerin sırası bir mantığı izler

Kardeşler tek bir mantıkla sıralanır:

- **Zaman ya da adım:** sıra bir sürecin sırasıysa.
- **Yapı:** bir bütünün parçalarıysa, parçaların duruş sırası.
- **Önem:** en önemli ilk.
- **Alfabe:** sadece okuyucu aradığı şeyin adını biliyorsa. Alanın kendi
  mantığı varsa alfabe o mantığı gizler.

Mindy'de sıra, yapı link'lerinin sırasıdır.

- Gerekçe: Minto'nun dört sırası (C, ikincil; kaynaklar adlarında ayrışıyor).
  Nielsen Norman Group, alanın kendi mantığı varken alfabenin "doğrudan
  zararlı" olduğunu söylüyor (C).
- Seçilen sıranın okuyucuya nasıl gösterileceğine dair kaynak bulunamadı.

### R8. Tek çocuklu node olmaz

Tek bir çocuğu olan node ya o çocukla birleşir, ya da kardeşi olması gereken
şeyler eksiktir. İstisna: gerçekten tek olan bir şey, örneğin tek bir örnek.

- Gerekçe: R5'ten çıkıyor: bir ortak ad en az iki şeyin ortak adıdır. Kuralın
  herkese açık ayrı bir kaynağı bulunamadı (D).

### R9. Seviye sayısını içerik belirler

Ana node'ların hepsi aynı sayıda seviyeye inmek zorunda değil. Claude bir
kısmı öteki kısımlar kadar uzun olsun diye node uydurmaz. Az bilinen bir kısım kısa
kalır.

- Gerekçe: bu dökümanın kuralı (D). Yapay zekanın her kısmı aynı sayıda
  seviyeyle kurduğuna dair bir ölçüm bulunamadı.

### R10. Sayılar başlangıç ölçüsüdür

Ana node sayısı için deneyle bulunmuş bir sınır yok. Başlangıç ölçüsü 3 ile 7
arası.

- 7'den fazla ana node varsa, aralarında ortak bir ad arayıp bir üst node altında topla (R4, R5).
- 3'ten azsa, kesim alanı yeterince açıyor mu diye sor.
- Bir node'un altındakiler için de aynısı.
- Gerekçe:
  - Miller "yedi"nin bir sınır olduğuna kendisi karar vermiyor ve ona bir
    tesadüf diyor (C).
  - Cowan'ın "yaklaşık dört"ü, göz önünde duran bir şeye değil, akılda tutulup
    hatırlanan şeylere ait. Cowan göz önünde duran şekillerle yapılan
    deneyleri kapsamın dışında bırakıyor (A, ama haritaya uygulanması bir
    zorlama).
  - Bir deneyde node sayısının az ya da çok olması öğrenmeyi değiştirmedi. Yapının
    belirgin olup olmaması değiştirdi (Krieglstein vd. 2022, B). Yani sayıdan
    çok yapının netliği önemli.

## Node'un başlığı

### R11. Bir node, bir fikir

İki fikri taşıyan başlık iki node olur. "Test ve deploy" iki node'dur.

- Gerekçe: taslağın "Atomic Nodes" ilkesi. Novak ve Cañas kutuya cümle
  yazılmasına karşı: bir cümleden haritanın koca bir kısmı çıkarılabilir (C).

### R12. Başlık kısa, belirgin ve kendi başına anlaşılır

- En anlamlı kelime başta durur. İnsanlar bir web sayfasındaki tıklanabilir yazının
  çoğunlukla ilk iki kelimesine bakıyor (Nielsen Norman Group'un göz izleme
  bulgusu, C; web sayfaları için ölçülmüş, başlığa uygulanması çıkarım).
- Başlık bağlamı bilmeyen birine de bir şey söyler. "Detaylar", "Notlar",
  "Genel", "Diğer", "Daha fazla" gibi başlıklar bir şey söylemez.
- Uzunluk: anlam kaybolmuyorsa kısa. Başlangıç ölçüsü 1 ile 5 kelime. Kesin
  sınır yok.
- Buzan'ın "her çizgide tek kelime" kuralının arkasında deney yok (C, Buzan
  kendi kitabında gerekçe olarak sadece "beyin"i gösteriyor).
- Karar haritasında bir iddia node'u tam bir cümle olabilir. Argüman haritası
  kuralları bunu istiyor (C).
- Gerekçe: taslağın "Self-contained Labels" ilkesi, Nielsen Norman Group'un
  information scent ve link yazma sayfaları (C).

### R13. Kardeş başlıklar aynı biçimdedir

Kardeşlerin başlıkları aynı dilbilgisi biçimindedir: hepsi isim, ya da hepsi
fiille başlayan bir eylem. "Test yaz", "Deploy" ve "Kod incelemesi nasıl
yapılır?" yan yana durmaz.

- Gerekçe: Rosenfeld ve Morville'in adlandırma önerisi (C, ikincil özetten).

### R14. Kullanıcının dili ve kelimeleri

Harita hangi dildeyse Claude o dilde yazar. Kullanıcının seçtiği terimleri,
istenmedikçe değiştirmez. Okuyucunun bilmediği jargon kullanmaz.

- Gerekçe: Nielsen Norman Group, jargonun ve fazla süslü kelimelerin göz ardı
  edildiğini söylüyor (C). Anthropic'in önerisi, istenmeyen değişikliği
  yapmamak (C).

### R15. Ayrıntı nota gider

Tanım, örnek, uzun anlatım, alıntı ve kaynak nota gider. Web sayfası web adresine
gider. Harita notlar okunmadan da anlaşılır olmalı.

- Gerekçe: Shneiderman'ın "önce genel görünüm, sonra yakınlaşma, istenince
  ayrıntı" ilkesi (C). Taslağın "Details on Demand" bölümü.

## Olgular

### R16. Olgu uydurulmaz

Claude sayı, tarih, isim ya da alıntı uydurmaz. Emin olmadığı bir olguyu ya hiç
yazmaz, ya da notunda "doğrulanmadı" diye işaretler.

- Bir kaynaktan (döküman, web sayfası, toplantı notu) kurulan haritada her
  olgunun kaynağı notta ya da web adresinde durur.
- Gerekçe: STORM, metni kaynaklardan soru sorarak kurmanın metni daha derli toplu ve
  kapsamlı yaptığını gösteriyor (B, editör değerlendirmesi).

### R17. Kaynaktan kurarken soruya göre kes

Bir dökümandan harita kurarken Claude önce kaynağı okur, sonra odak sorusuna
göre keser. Kaynağın bölüm sırası, ancak odak sorusu "bu döküman ne
anlatıyor?" ise kesim olur.

- Gerekçe: STORM'un önce sorulardan bir iskelet kurması (B). Bu dökümanın
  çıkarımı (D).

## İlişkiler

### R18. İlişki link'i seçici çizilir

Yapı link'i hiyerarşiyi kurar. İlişki link'i farklı kısımlardaki iki kavram
arasındaki anlamlı bir bağı gösterir. Claude ilişki link'ini sadece okuyucuya
yeni bir şey söylüyorsa çizer. Her şeyi her şeye bağlayan harita okunmaz olur.

- İlişki link'leri ilk taslaktan sonra aranır, önce değil.
- Gerekçe: Novak ve Cañas'a göre farklı kısımlar arasındaki bağlar çoğu zaman
  yaratıcı sıçramaları gösteriyor. Bu bağları seçerek bulmayı ve sonradan
  aramayı öneriyorlar (C). Kavram haritası puanlamasında bir çapraz bağ ancak
  "hem geçerli hem önemli" ise puan alıyor (C, ikincil).

### R19. Her ilişki link'inin bir yazısı var

İlişki link'inin yazısı kısa bir fiil öbeğidir. Kaynak node, yazı ve hedef node
birlikte okununca bir cümle kurar: "Loose Coupling, geliştirir, Testability".

Taslaktaki ilişki türleri iyi bir başlangıç:

| Yazı | Anlamı |
|---|---|
| bağlıdır | Biri ötekine bağımlı. |
| mümkün kılar | Biri ötekini mümkün kılıyor. |
| geliştirir | Biri ötekini iyileştiriyor. |
| çelişir | İki fikir birbiriyle çelişiyor. |
| alternatifidir | Biri ötekinin yerine geçebilir. |
| örneğidir | Biri ötekinin örneği. |
| önkoşuludur | Biri ötekini öğrenmek ya da yapmak için gerekli. |

- Link yazısı bu adımda Mindy'ye giriyor. Kullanıcı karar verdi, 2026-12-09.
  Yazı sadece ilişki link'inde var.
- Gerekçe: Novak ve Cañas'ta iki kavram ve aralarındaki bağlayıcı kelimeler bir
  önerme kuruyor, ve bağlayıcı kelimeler olabildiğince kesin seçilmeli (C).
  "Fiil öbeği" kuralı için birincil bir kaynak bulunamadı (D).

### R20. İki üst node, ancak gerçekten ikisine aitse

Bir Mindy haritasında bir node birden çok node'dan yapı link'i alabiliyor (ADR
0002). Claude bunu sadece node iki yerde de aynı anlamla duruyorsa yapar.
Öteki durumda node tek bir yerde durur, öteki yerle bağı bir ilişki link'idir.

- Birden çok yapı link'i alan node her zaman sabit oluyor (`docs/kararlar.md`,
  "Düzenleme"). Yani yerleşim onu artık taşımıyor. Bu da az kullanmak için
  ikinci bir neden.
- Gerekçe: Mindy'nin modeli.

## Vurgu ve görünüş

Claude ilk adımda renk, tema ve yerleşim değiştirmiyor. R23, renk araçları
gelince geçerli olacak.

### R21. Marker bir anlam taşır

Bir marker ailesi haritada tek bir anlamda kullanılır: öncelik marker'ı
önceliği, görev marker'ı ilerlemeyi gösterir. Süs için marker konmaz.

- Gerekçe: dikkat çeken işaretlerin (signaling) anlamayı artırdığını gösteren
  bir meta-analiz var, 27 çalışma (Richter vd. 2016, A). Etki küçük, ve en çok
  alanı az bilenlere yarıyor. Taslağın işaretlere dair satırı.

### R22. Vurgu az kullanılır

Her şeyi vurgulamak hiçbir şeyi vurgulamamaktır. Claude vurguyu (marker, ve
ileride renk ve kalın yazı) seçerek kullanır. Başlangıç ölçüsü, node'ların
yaklaşık yüzde 15'inden fazlası değil.

- Gerekçe: yüzde 15'in herkese açık bir kaynağı bulunamadı, bu dökümanın
  başlangıç ölçüsü (D). Signaling bulguları vurgunun faydasını gösteriyor, ama
  ne kadarının fazla olduğunu söylemiyor.

### R23. Renk tek başına anlam taşımaz

Bir anlamı sadece renk taşımaz. Aynı anlam bir marker ya da kelimeyle de
gösterilir.

- Gerekçe: taslak ve W3C'nin erişilebilirlik kuralları (C).

### R24. Büyük haritada ilk görünüş sade

Claude büyük bir harita kurduğunda okuyucu önce iki seviyeyi görür. Daha
derindekileri katlar.

- Başlangıç ölçüsü: bir ana node'un altında 15'ten fazla görünür node varsa, o
  ana node'un çocukları katlanır.
- Gerekçe: Nielsen Norman Group'a göre ikiden fazla gizleme seviyesi olan
  tasarımların kullanılabilirliği düşük (C; arayüz için yazılmış, haritaya
  uygulanması çıkarım). Shneiderman'ın ilkesi (C). Miro da yapay zekanın
  kurduğu büyük haritaların katlanmasını öneriyor (D).

## Yöntem

### M1. Sıfırdan kurmak

1. Kullanıcıya sor: odak sorusu, okuyucu ve harita türü (R1). Amaç öğrenmekse,
   tam mı iskelet mi (M4).
2. Rehberin o harita türüne ait bölümünü oku.
3. Kavramları topla. Novak ve Cañas buna "park alanı" diyor: 15–25 kavramla
   başlayan, genelden özele sıralanmış bir liste. Bu liste terminalde ya da
   Claude'un kendi düşüncesinde durur, haritada değil.
4. Kesimi seç. İki yol var:
   - Soru ve alan belliyse yukarıdan aşağı: önce ana node'lar, sonra her
     birinin altı.
   - Elde ham malzeme varsa (fikirler, notlar) aşağıdan yukarı: benzerleri
     bir araya topla ve her birine ortak bir ad ver.
   - Hangisinin ne zaman seçileceğine dair bir kaynak bulunamadı. Bu ayrım bu
     dökümanın çıkarımı (D).
5. İskeleti kur: merkez node ve ana node'lar. Kesimi R4–R6'ya göre denetle.
6. Her ana node'u aynı kurallarla genişlet.
7. İlişki link'lerini en son ara (R18).
8. Kontrol listesini uygula, bulunanları düzelt.
9. Terminale kısa bir özet yaz: odak sorusu, seçilen kesim, varsayımlar,
   doğrulanmamış olgular.

- Kontrolü Claude kendisi yapar. Mindy'de ayrı bir kontrol aracı yok.
  Kullanıcı karar verdi, 2026-12-09. Bu kararın bir riski var: dil
  modellerinin dış bir geri bildirim olmadan kendini düzeltmesi güvenilir
  değil (Huang vd. 2024, B, akıl yürütme görevlerinde ölçülmüş). Kontrol
  listesinin maddeleri bu yüzden somut ve sayılabilir yazıldı.
- Gerekçe: Novak ve Cañas'ın kurma adımları (C). Önce iskelet sonra genişletme
  (Skeleton-of-Thought, STORM; B). Bir haritanın "hiç bitmediği", iyi
  haritaların birkaç turda çıktığı (Novak ve Cañas, C).

### M2. Var olan bir haritayı iyileştirmek

1. Haritayı oku. Kontrol listesine göre neyin eksik olduğunu bul.
2. İstenen iyileştirmeyi doğrudan yap. Kullanıcı karar verdi, 2026-12-09:
   Claude sormadan değiştirir, undo bir istekteki her şeyi geri alır.
3. Değişiklik isteğin kapsamında kalır:
   - İstenmeyen bir şeyi değiştirmez. Açıkça gerekli olanı yapar.
   - Kullanıcının kelimelerini, istek kelimelerle ilgili değilse yeniden
     yazmaz (R14).
   - Gördüğü ama istenmeyen sorunları değiştirmez, özette önerir.
4. Terminale bir özet yazar: neyi ekledi, sildi, taşıdı ve yeniden adlandırdı.
   Sonra neyi önerip yapmadı.

- Gerekçe: Anthropic'in "Sadece doğrudan istenen ya da açıkça gerekli
  değişiklikleri yap" önerisi (C). Kullanıcının kelimelerini korumayı ya da
  değişikliği anlatmayı sınayan bir çalışma bulunamadı.

### M3. Beyin fırtınası

1. Önce ıraksak: yargılamadan çok sayıda fikir üret. Fikirler önce terminalde
   ya da Claude'un düşüncesinde durur.
2. Sonra yakınsak: benzer fikirleri bir araya topla ve her birine ortak bir
   ad ver (aşağıdan yukarı). Çok büyüyenleri böl.
3. Haritaya toplanmış hali girer. Hiçbir ortak ada girmeyen fikirler "Diğer"
   diye bir node'a değil, terminaldeki özete yazılır (R6).

- Gerekçe: Osborn'un "yargıyı ertele, sayıya git" kuralları ve KJ (affinity)
  yöntemi (C, ikincil: Osborn'un kendi metni okunmadı).

### M4. Öğrenme haritası: tam ya da iskelet

Amaç bir alanı öğrenmekse Claude, kurmadan önce sorar: haritanın tamamını mı
kursun, yoksa iskeletini mi?

- **İskelet:** merkez node, ana node'lar ve her birinin altında bir örnek.
  Gerisini kullanıcı tamamlar.
- Kullanıcı tamamlayınca Claude haritayı kontrol eder. Eksikleri cevap olarak
  değil, soru olarak gösterir: "Testing'in altında entegrasyon testine benzer
  başka ne var?"
- Gerekçe:
  - Haritayı kurmak, hazır bir haritayı çalışmaktan daha çok öğretiyor:
    kurmada etki büyüklüğü 0.82, çalışmada 0.37 (Nesbit ve Adesope 2006, A,
    55 çalışma). 2018'deki meta-analizde 0.72'ye 0.43 (Schroeder vd., A,
    ikincil özetten).
  - 2025'teki bir meta-analiz, öğrencinin kurduğu şemayla öğretmenin verdiğini
    yakın buluyor (A, ikincil). Yani tablo karışık.
  - 226 öğrenciyle yapılan bir deneyde en iyi sonuç haritayı tek başına kurup
    sonra tartışmaktan çıktı. Yarım haritayı tamamlamak, hazır haritayı
    çalışmakla sıfırdan kurmak arasında kaldı. Sıfırdan kurmak alanı az
    bilenleri zorlayabilir (Amante vd. 2025, B, yapay zeka yok).
  - Novak ve Cañas, uzmanın kurduğu bir iskeletin öğrenciye verilmesini
    öneriyor (C).
  - Eksikleri soru olarak göstermek: hatırlamaya çalışmak, kavram haritası
    kurmaktan daha çok öğretti (Karpicke ve Blunt 2011, B, Science).

## Harita türleri

Rehberde her tür için ayrı bir bölüm var. Claude haritayı kurmadan önce o
bölümü okur. Türlerin listesi kullanıcıya sorulmadan seçildi.

| Tür | Odak sorusu örneği | Ana node'ların kesimi | Ek kurallar |
|---|---|---|---|
| Genel | "X neyi kapsar?" | Alanın açıları (R4) | Genel kurallar |
| Öğrenme | "X nasıl çalışır?" | Genelden özele, kavramlar | M4. İlişki link'leri ve yazıları önemli. |
| Beyin fırtınası | "Y için ne yapabiliriz?" | Aşağıdan yukarı toplanan ortak adlar | M3 |
| Kaynaktan özet | "Bu döküman ne söylüyor?" | Kaynağın ana iddiaları | R16, R17. Toplantıda: kararlar, yapılacaklar, açık sorular. Yapılacaklarda görev marker'ı. |
| Karar | "Hangisini seçmeliyiz?" | Seçenekler ya da ölçütler | Bir node, bir iddia. Artılar ve itirazlar ayrı node'lar. İddia tam cümle olabilir (R12). |
| Problem analizi | "Z neden oluyor?" | MECE alt sorular | Her seviyede MECE (R6). Yapraklar sınanabilir birer hipotez. |
| Plan | "X'i nasıl teslim ederiz?" | İş paketleri | Çocuklar üst node'un işinin tamamını kapsar. Öncelik ve görev marker'ları. |
| Süreç | "X nasıl yapılır?" | Adımlar | Sıra zaman sırası (R7). Adımlar fiille başlar (R13). |

- Karar türünün kuralları argüman haritası yönteminden geliyor: bir kutuda tek
  bir iddia, itirazlar ayrı (C, Rationale'in kural sayfası). Bu kural Novak'ın
  "kutuya cümle yazma" önerisiyle çelişiyor, bu yüzden sadece karar haritasına
  uygulanıyor.
- Problem analizi türü issue tree yönteminden geliyor (C, ikincil).
- Plan türündeki "çocuklar üst node'un işinin tamamını kapsar" kuralı, iş
  kırılım yapısının (work breakdown structure) yüzde 100 kuralı. Bu
  araştırmada kaynağı okunmadı.

## Kontrol listesi

Claude bir haritayı kurduktan ya da iyileştirdikten sonra bu soruları sırayla
sorar. Her sorunun arkasında bir kural var.

- Kurduğu kısımlarda bulduğunu düzeltir.
- İyileştirdiği bir haritada sadece istenen ya da değiştirdiği kısımları
  düzeltir. Ötekileri özette önerir (M2).
- Var olan bir notun üstüne yazmaz.

1. Claude'un kurduğu her ağacın merkez node'unun notunda odak sorusu yazıyor
   mu? (R1)
2. Her kardeş grubu aynı tür fikir mi, aynı soyutlama düzeyinde mi? (R4)
3. Her node'un başlığı altındakilerin ortak adı mı? (R5)
4. "Diğer", "Çeşitli", "Genel" gibi bir başlık var mı? (R6)
5. Kardeşler arasında aynı şeyi iki kez sayan var mı? Ne eksik? (R6)
6. Her kardeş grubunun sırası tek bir mantığı izliyor mu? (R7)
7. Tek çocuklu bir node var mı? (R8)
8. Bir kısmı doldurmak için uydurulmuş bir node var mı? (R9)
9. Bir node'un altında 7'den fazla çocuk var mı? Varsa ortak adlar altında toplanabiliyor mu? (R10)
10. İki fikir taşıyan bir başlık var mı? (R11)
11. Başlıklar kısa mı, en anlamlı kelime başta mı? Bir şey söylemeyen başlık
    var mı? (R12)
12. Kardeş başlıklar aynı biçimde mi? (R13)
13. Haritanın dili tek mi, kullanıcının dili mi? (R14)
14. Başlıkta durması gereken bir ayrıntı notta, notta durması gereken bir
    ayrıntı başlıkta mı? (R15)
15. Kaynağı olmayan bir sayı, tarih, isim ya da alıntı var mı? (R16)
16. Her ilişki link'inin bir yazısı var mı, ve okuyucuya yeni bir şey
    söylüyor mu? (R18, R19)
17. Birden çok yapı link'i alan bir node gerçekten iki yere de ait mi? (R20)
18. Her marker ailesi tek bir anlamda mı kullanılmış? (R21)
19. Claude'un kurduğu büyük bir kısım katlanmadan mı bırakılmış? (R24)

## Kanıtın desteklemediği yaygın iddialar

- **"Haritalar not almaktan daha iyidir."** Farrand vd.'nin deneyinde
  haritayla çalışan grubun bir hafta sonraki hatırlaması yüzde 10 daha
  yüksekti, ama güven aralığı sıfırı içeriyor (B; bu sayı bu araştırmada
  kaynağından doğrulanamadı). D'Antoni vd. hatırlamada da eleştirel düşünmede
  de fark bulmadı (B). Büyük kazanç bildiren özetler genellikle kavram
  haritalarıyla mind map'leri karıştırıyor.
- **"Yedi artı eksi iki ana node."** Miller "yedi"ye kendisi bir tesadüf diyor.
  Cowan'ın dördü göz önünde duran bir şekle uygulanmıyor.
- **"Az node daha iyi öğretir."** Bir deneyde fark çıkmadı. Yapının netliği fark
  yarattı (Krieglstein vd. 2022, B).
- **"Eğri çizgiler, her çizgide tek kelime ve resimler haritayı işe yarar
  kılar."** Bunları tek tek sınayan bir deney bulunamadı. Eğri çizgi için tek
  bulgu, insanların eğri şekilleri daha hoş bulması (Bar ve Neta 2006, B).
  Bu bir beğeni ölçümü, öğrenme ölçümü değil.
- **"Kavram haritası kurmak en iyi öğrenme yoludur."** Hatırlamaya çalışmak,
  kavram haritası kurmaktan daha çok öğretti (Karpicke ve Blunt 2011, B).

## Taslaktan alınmayanlar

Taslağın bir kısmı haritanın içeriğine değil, haritayı gösteren programa
dair. Bunlar Claude'un kuralı olamaz. Mindy'nin ürün kararlarına aday olarak
burada duruyor:

- Mindy'de zaten olanlar: katlama ve açma, zoom, arama, mini harita, PNG ve PDF
  olarak dışa verme, koyu mod.
- Mindy'de olmayanlar: haritayı girintili liste olarak okuma (outline view),
  bir kısma odaklanma (focus mode), konumu gösteren yol (breadcrumb), bir
  node'a link verme (deep linking), zoom'a göre değişen ayrıntı (semantic
  zoom), yer imleri, haritalar arası link, rehberli tur, sınav modu, sürüm
  geçmişi.
- Görünüşe dair kurallar (boşluk, hizalama, çizgilerin kesişmemesi, yazı
  boyutunun seviyeyle küçülmesi) yerleşimin ve temanın işi. Claude bunları
  değiştirmiyor.
- Taslaktaki ortak sınır (boundary) ve özet (summary) Mindy'de yok.
- Taslağın 6. ve 8. bölümleri (zengin bilgi kartları, XMind arşivini web'de
  yayınlama modeli) bu dökümanın kapsamında değil.

## Kaynaklar

Doğrulama durumu: "doğrulandı", kaynağın kendisinin okunduğu anlamına geliyor.
"İkincil", sadece bir özetinin ya da alıntısının okunduğu anlamına geliyor.

### Öğrenme ve bilişsel bilim

- Nesbit, J. C. ve Adesope, O. O. (2006). Learning with concept and knowledge
  maps: A meta-analysis. *Review of Educational Research*, 76(3), 413–448.
  https://doi.org/10.3102/00346543076003413. Yazar el yazması:
  https://zenodo.org/record/894664. Araştırma ajanı tabloları okudu.
- Schroeder, N. L., Nesbit, J. C., Anguiano, C. J. ve Adesope, O. O. (2018).
  Studying and constructing concept maps: A meta-analysis. *Educational
  Psychology Review*, 30, 431–455. https://doi.org/10.1007/s10648-017-9403-9.
  İkincil.
- Farrand, P., Hussain, F. ve Hennessy, E. (2002). The efficacy of the "mind
  map" study technique. *Medical Education*, 36(5), 426–431.
  https://pubmed.ncbi.nlm.nih.gov/12028392/
- D'Antoni, A. V., Zipp, G. P., Olson, V. G. ve Cahill, T. F. (2010). Does the
  mind map learning strategy facilitate information retrieval and
  critical thinking skills in first year medical students? *BMC Medical
  Education*, 10, 61. https://pmc.ncbi.nlm.nih.gov/articles/PMC2949690/
- Karpicke, J. D. ve Blunt, J. R. (2011). Retrieval practice produces more
  learning than elaborative studying with concept mapping. *Science*, 331,
  772–775. https://pubmed.ncbi.nlm.nih.gov/21252317/
- Amante, Lucero ve Montanero (2025). *Instructional Science*, 54.
  https://doi.org/10.1007/s11251-025-09764-1. İkincil.
- Ponce, Mayer ve Méndez (2025). *Educational Psychology Review*.
  https://doi.org/10.1007/s10648-025-10084-6. İkincil.
- Miller, G. A. (1956). The magical number seven, plus or minus two.
  *Psychological Review*, 63, 81–97. https://psychclassics.yorku.ca/Miller/.
  Doğrulandı.
- Cowan, N. (2001). The magical number 4 in short-term memory. *Behavioral and
  Brain Sciences*, 24, 87–114. https://doi.org/10.1017/S0140525X01003922.
  Doğrulandı.
- Krieglstein, F., Schneider, S., Beege, M. ve Rey, G. D. (2022).
  *Educational Technology Research and Development*, 70, 99–118.
  https://doi.org/10.1007/s11423-022-10083-2
- Richter, J., Scheiter, K. ve Eitel, A. (2016). Signaling text-picture
  relations in multimedia learning: A comprehensive meta-analysis.
  *Educational Research Review*, 17, 19–36.
  https://doi.org/10.1016/j.edurev.2015.12.003
- Bar, M. ve Neta, M. (2006). Humans prefer curved visual objects.
  *Psychological Science*, 17, 645–648.
  https://pubmed.ncbi.nlm.nih.gov/16913943/
- Buzan, T. (2006). *The Ultimate Book of Mind Maps*. "7 Steps" bölümü.

### Yapılandırma yöntemleri

- Novak, J. D. ve Cañas, A. J. (2008). The Theory Underlying Concept Maps and
  How to Construct and Use Them. IHMC Technical Report 2006-01 Rev 2008.
  https://cmap.ihmc.us/Publications/ResearchPapers/TheoryUnderlyingConceptMaps.pdf.
  Doğrulandı.
- Minto, B. *The Pyramid Principle*. Pearson. Kitabın kendisi okunmadı.
  Kurallar şuradan alıntılandı: https://lethain.com/pyramid-principle/ ve
  https://strategyu.co/pyramid-principle-2/. İkincil.
- MECE ve issue tree: https://caseinterview.com/issue-tree,
  https://en.wikipedia.org/wiki/MECE_principle. İkincil.
- Nielsen Norman Group: https://www.nngroup.com/articles/information-scent/,
  https://www.nngroup.com/articles/writing-links/,
  https://www.nngroup.com/articles/alphabetical-sorting-must-mostly-die/,
  https://www.nngroup.com/articles/progressive-disclosure/. Doğrulandı.
- Rosenfeld, L. ve Morville, P. *Information Architecture for the World Wide
  Web*, 5. bölüm. İkincil.
- Argüman haritası kuralları:
  https://www.reasoninglab.com/wp-content/uploads/2013/10/Argument-Maps-the-Rules.pdf
- Osborn, A. F. (1953). *Applied Imagination*. Kuralları ve KJ yöntemi
  Wikipedia'dan. İkincil.
- Shneiderman, B. (1996). The Eyes Have It. IEEE Symposium on Visual
  Languages, 336–343. https://doi.org/10.1109/VL.1996.545307

### Yapay zeka

- He vd. (2025). A Great Start, But… arXiv 2501.09457.
  https://arxiv.org/html/2501.09457v1. Hiyerarşi puanı yapay zeka
  haritalarında 50.79, insan haritalarında 62.14 (p = 0.021); düzenleme süresi
  7.39'a karşı 5.47 dakika. Doğrulandı. Küçük bir çalışma.
- Shao vd. (2024). STORM. NAACL. https://arxiv.org/abs/2402.14207. Doğrulandı.
- Ning vd. (2024). Skeleton-of-Thought. ICLR. https://arxiv.org/abs/2307.15337
- Huang vd. (2024). Large Language Models Cannot Self-Correct Reasoning Yet.
  ICLR. https://arxiv.org/abs/2310.01798. Doğrulandı.
- Anthropic, Claude prompting best practices.
  https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices.
  Doğrulandı.
- XMind, Create with AI: https://xmind.com/user-guide/create-with-ai. Satıcı
  sayfası. 2026-12-09'da okundu: "Include the purpose of the map and any
  details you want it to cover."
- Miro, AI mind map: https://miro.com/ai/mind-map-ai/. Satıcı sayfası.
