# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Proje

Mindy, Mac'te çalışan, açık kaynak ve serbest bir mind mapping uygulaması.
Homebrew ile kuruluyor (`docs/kararlar.md`, "Kapsam"). Native Swift ile
yazılıyor. XMind haritalarını içe aktarıyor, ama kendi formatında saklıyor.

## Komutlar

`Mindy.xcodeproj` repo'da yok, `project.yml`'dan üretiliyor. XcodeGen
`brew install xcodegen` ile kurulur. Clone'dan sonra ve `project.yml` her
değiştiğinde önce bunu çalıştır:

```
xcodegen generate
```

App, terminali çizen SwiftTerm'e bağlı. SwiftTerm build sırasında kendi
programını çalıştıran bir plugin taşıyor. `xcodebuild` bu plugin'e
güvenilmeden düşüyor. Güven bir kez Xcode'da verilir: projeyi aç, ⌘B, çıkan
pencerede "Trust & Enable". Xcode güveni
`~/Library/org.swift.swiftpm/security/plugins.json`'a yazıyor, `xcodebuild`
de oradan okuyor (2026-12-10). `-skipPackagePluginValidation` kullanılmaz.

- Model testleri UI açmaz:
  `swift test --package-path MindyCore`
  Tek bir test için sona `--filter <TestAdı>` eklenir.
- `MCPNetworkTests` bir an bütün adreslerden dinleyen bir soket açar. Bu
  Mac'te firewall açık, ve `swiftpm-testing-helper`'ın gelen bağlantı izni
  var (2026-12-10). Test koşarken bir izin penceresi çıkarsa sebebi bu test.
- Arşivin tamamında koşan testler sadece `MINDY_XMIND_ARCHIVE` verilince
  koşar, verilmezse atlanır. Aşağıdaki `<arşiv>`, arşiv klasörünün yolu
  ("XMind arşivi"):
  - XMind okuyucusunun kontrat testi:
    `MINDY_XMIND_ARCHIVE=<arşiv> swift test --package-path MindyCore --filter XMindArchiveContractTests`
  - Yerleşimin 16 ms kabul testi. Süreyi `swift test`'in varsayılanı olan
    debug build'de ölçer:
    `MINDY_XMIND_ARCHIVE=<arşiv> swift test --package-path MindyCore --filter LayoutAcceptanceTests`
    Kabul için tek başına koş. Arşivle bütün suite koşunca öteki arşiv
    testleri de aynı anda koşuyor. 2026-12-03'te öyle koşulan 8 koşunun
    birinde bu test 16 ms'yi geçti.
  - Her haritanın .mindy olarak yazılıp aynen geri okunduğu test:
    `MINDY_XMIND_ARCHIVE=<arşiv> swift test --package-path MindyCore --filter MindyArchiveRoundTripTests`
  - Undo'nun maliyetini en büyük haritada ölçüp yazdıran test. Sonuçları
    `docs/plan.md`, T8'de:
    `MINDY_XMIND_ARCHIVE=<arşiv> swift test --package-path MindyCore --filter UndoCostTests`
  - Canlı sürüklemenin bir adımını en büyük haritada ölçüp yazdıran test.
    Sonuçları `docs/plan.md`, T16'da. Release build'deki süre için sona
    `-c release -Xswiftc -enable-testing` eklenir:
    `MINDY_XMIND_ARCHIVE=<arşiv> swift test --package-path MindyCore --filter DragPreviewCostTests`
  - Koyu modda kontrastını kaybeden yazıları ve link'leri sayıp yazdıran
    test. Sonuçları `docs/plan.md`, T18'de:
    `MINDY_XMIND_ARCHIVE=<arşiv> swift test --package-path MindyCore --filter DarkModeArchiveTests`
  - En büyük haritayı PNG ve PDF olarak dışa verip süresini yazdıran test.
    Sonuçları `docs/plan.md`, T13'te:
    `MINDY_XMIND_ARCHIVE=<arşiv> swift test --package-path MindyCore --filter ExportCostTests`
- Gerçek Claude testi sadece `MINDY_CLAUDE_COMMAND` verilince koşar. Değeri
  Claude Code'u başlatan komut, örneğin `claude`. Test Claude Code'a `-p`
  ile tek bir istek verir ve para harcar, üst sınırı 10 dolar. Koşmadan önce
  kullanıcıya sor:
  `MINDY_CLAUDE_COMMAND=<komut> swift test --package-path MindyCore --filter RealClaudeTests`
  Test her koşuyu `.build/real-claude/<zaman>/` altına yazar.
  `costs.tsv`'de her model bir satır: token'ları, testteki `prices`
  tablosundan hesaplanan dolar ve Claude Code'un kendi hesapladığı tutar.
  İkisi tutmazsa `prices` tablosu eskimiştir. Model çağrısı başına satır
  yok, çünkü `stream-json` çağrı başına doğru token vermiyor (2026-12-12).
  Claude Code'un ham çıktısı `stream.jsonl`'da.
- `tools/` altındaki Python script'lerinin testleri:
  `python3 -I -m unittest discover -s tools`
- Bir fixture'ı yeniden üretmek iki adım. Önce orijinal anonimleştirilir:
  `python3 -I tools/xmind_anonymize.py <orijinal.xmind> MindyCore/Tests/MindyCoreTests/Fixtures/fixture-NN.xmind`
  Sonra sayılar yeniden yazılır:
  `python3 -I tools/xmind_count.py MindyCore/Tests/MindyCoreTests/Fixtures > MindyCore/Tests/MindyCoreTests/Fixtures/counts.json`
- Hangi orijinalden hangi fixture'ın üretildiği repo'da yazılmaz, çünkü dosya
  adı da içerik. Fixture, orijinalinin `sheet.id`'lerini aynen taşır. Aynı
  id'leri taşıyan birden çok kopya varsa node sayısı onları ayırır.
- App'i build etmek:
  `xcodebuild -project Mindy.xcodeproj -scheme Mindy -destination 'platform=macOS' -derivedDataPath .build/xcode build`
- UI testleri: aynı komut, `build` yerine `test`. Tek bir test için
  `-only-testing:MindyUITests/<Sınıf>/<test>` eklenir.
- UI testlerini koşan runner sandbox'ta. Sadece kendi container'ına
  yazabiliyor, o yüzden test dosyalarını
  `FileManager.default.temporaryDirectory` altına kopyalar. App sandbox'ta
  değil. Runner `/usr/bin/zip` ve `/usr/bin/unzip`'i çalıştırabiliyor.
  `EditingTests` .mindy dosyasını bunlarla yazıp okuyor.
- App, stil kütüphanesini `~/Library/Application Support/Mindy/Library.json`'dan
  okur. UI testleri app'i `-MindyLibrary <yol>` ile açar, böylece
  kullanıcının kütüphanesi testi etkilemez. Kütüphaneyi değiştirmeyen testler
  var olmayan bir dosya verir.
- Kısayollar da aynı klasörde, `Shortcuts.json`'da durur. UI testleri onu
  `-MindyShortcuts <yol>` ile verir. `Launch.swift` yol verilmezse her
  açılışa ayrı, henüz olmayan bir dosya verir.
- Terminal panelinin yeri bir defaults key'inde durur. UI testleri key'in
  adını `-MindyTerminalPlacementKey` ile verir. `-MindyTerminalScript <yol>`
  verilirse terminal paneli kullanıcının shell'i yerine o script'i
  `/bin/sh` ile çalıştırır, ve Claude'u başlatmaz. `-MindyTerminalShell
  <yol>` verilirse kullanıcının shell'i yerine o shell çalışır.
  `ClaudeTests` `/bin/sh` verir. Kullanıcının shell'i startup dosyalarını
  okur. Bu Mac'te `.zshrc` PATH'e Dropbox'taki bir klasörü koyuyor. Shell
  onu açarken macOS Mindy için izin sordu ve test beklerken düştü
  (2026-12-10).
- Kaydedilmemiş haritanın terminali `Library.json`'un yanındaki `Untitled
  Maps` klasöründe açılır. App klasörü yoksa oluşturur. `Launch.swift` her
  açılışa ayrı, henüz olmayan bir klasörü `-MindyUntitledMapsFolder <yol>`
  ile verir. `home` verilen açılışta bu argüman gitmez. App o klasörü
  `CFFIXED_USER_HOME` ile ev klasörü sanar, `Untitled Maps`'i onun altında
  kurar. Varsayılan yol böylece kullanıcının klasörüne dokunmadan test
  ediliyor.
- Claude'u başlatan komut Settings'te, defaults'ta `ClaudeCommand`'dadır. UI
  testleri onu `-ClaudeCommand <komut>` ile verir: `ClaudeTests`'te Claude
  yerine geçen bir `sh` script'i. Haritaların session'ları `Library.json`'un
  yanında `Sessions.json`'da durur. UI testleri her açılışa ayrı, henüz
  olmayan bir dosyayı `-MindySessions <yol>` ile verir. Kullanıcının harita
  kuralları da orada, `MapRules.md`'de durur. UI testleri kendi dosyalarını
  `-MindyMapRules <yol>` ile verir. Vermezlerse `Launch.swift` olmayan bir
  dosya verir.
- UI testlerinde yazı ve fare:
  - Bu Mac'te `typeText` her `i` harfini düşürüyor. Klavye düzeni
    Turkish-QWERTY-PC. Sebebin bu olduğu doğrulanmadı. Testte yazılan
    metinlerde `i` yok.
  - Fareyle sürüklemek için `click(forDuration:thenDragTo:)` kullan.
    `press(forDuration:thenDragTo:)` app'e hiç mouseDown göndermedi
    (2026-12-03).
  - App'in `NSLog` çıktısı `log show`'da görünmedi (2026-12-03). Teşhis için
    app'ten scratchpad'deki bir dosyaya yazmak işe yaradı.
- UI testleri ekranı ele alıyor. Test düşünce de ekranı kaydediyor. Kayıt
  `.build/xcode/Logs/Test/` altına düşüyor ve o anki ekranın tamamını
  içeriyor.
- UI testlerini Mac boştayken koş. 2026-11-29'da Mac kullanılırken koşulan
  bir koşuda test app'in penceresini bulamadı ve düştü. Aynı kod Mac
  boştayken iki kez geçti. Sebebin bu olduğu doğrulanmadı. App öne
  getirilmeden açıldığında da (`open -g`) pencere açıyor. Yani sebep app'in
  öne gelmemesi değil.
- UI testleri automation mode ister. Bu Mac'te onu açmak önceden kullanıcı
  onayı istiyordu, ve Mac boştayken koşulan iki koşu test başlamadan
  "Timed out while enabling automation mode" ile düştü. 2026-12-03'te
  kullanıcı onayı kapattı
  (`sudo automationmodetool enable-automationmode-without-authentication`).
  Durumu `automationmodetool` yazar. Bir koşu yine bu hatayla düşerse önce
  ona bak.

## Kod nerede

- `MindyCore/`: Model, kurallar, dosya formatı, XMind okuyucuları, yerleşim,
  tuvalin Core Animation katmanları ve Claude'un MCP sunucusu. AppKit'e bağlı
  değil.
- `Mindy/`: App. Doküman türleri `Mindy/Info.plist`'te elle yazılı.
  XcodeGen bu dosyaya dokunmuyor.
- `MindyUITests/`: XCUITest ile uçtan uca testler.

İlk sürümün planı `docs/plan.md`'de.

## Nerede ne var

- `GLOSSARY.md`: Terimler. Her kavramın tek bir adı var, ve bu ad chat'te,
  dökümanlarda ve prompt'larda aynen kullanılır. `_Kullanma_` satırlarındaki
  kelimeler kullanılmaz. Örneğin "topic", "dal" ya da "relationship"
  denmez; node, yapı link'i ve ilişki link'i denir.
- `docs/kararlar.md`: Ürün kararları.
- `docs/adr/`: Geri dönmesi pahalı ve ilk bakışta şaşırtıcı kararlar.
- `docs/plan.md`: İlk sürümün planı.
- `docs/harita-ilkeleri.md`: Bir haritanın nasıl kurulacağının kuralları ve
  gerekçeleri. Kuralların Claude'a giden İngilizce hali `Mindy/MapGuide.md`,
  aynı kodlarla. Bu repo'da harita içeriği üreten her yapay zeka işi, örneğin
  örnek bir harita, bu kurallara uyar. Gerçek haritalardan üretilen
  fixture'lar uymaz, onların içeriği orijinalinden gelir.

Bir plan, bir karar dosyasıyla ya da bir ADR'la çelişirse karar dosyası ya da
ADR kazanır.

## Kod isimleri

Her terimin kodda tek bir İngilizce karşılığı var. Henüz yazılmamış olanlar,
yazıldıkları task'ta bu adı alır.

| Terim | Kodda |
|---|---|
| Harita | `MindMap` |
| Tuval | `Canvas` |
| Node | `Node` |
| Link | `Link` (`source`, `target`) |
| Yapı link'i / ilişki link'i | `Link.isStructural` true / false |
| Kontrol noktası | `ControlPoint`, `Link.sourceControlPoint`, `Link.targetControlPoint` |
| Link yazısı, ve tuvalde durduğu yer | `Link.text`, `setText(_:ofLink:)`, `Canvas.linkTexts` |
| Bir node'un yapı link'i verdiği node'lar, sırasıyla | `structuralTargets(of:)` |
| Bir node'un yapı link'i aldığı node'lar | `structuralSources(of:)` |
| Merkez node | `Node.isCenter` |
| Merkez başlığı | `Node.centerTitle` |
| Serbest node | `isFree(_:)` |
| Kardeş node'lar | `siblings(of:)` |
| Seviye | `Level`, `levels()` |
| Yerleşim | `Layout` |
| Node'un yerleşimin vermediği yeri | `Node.position` |
| Sabit node | `isPinned(_:)` |
| Ağaç, ve ağaçların birbirinden kayması | `LaidOutTree`, `DrawnTree`, `separate` |
| Bir node'un altındakileri dizen yerleşim | `SubtreeLayout` |
| Katlama | `Node.isFolded` |
| Katlamanın gizlediği node'lar | `hiddenNodes()` |
| Katlama rozeti | `FoldBadge`, `Canvas.foldBadges` |
| Resim | `Node.image` (`NodeImage`) |
| Web adresi | `Node.webAddress` |
| Not | `Node.note` |
| Marker | `Node.markers` (`Marker`) |
| Kısmi biçim: run'lar ve her birinin biçimi | `Node.titleRuns` (`TitleRun`, `TextFormat`) |
| Bir node'un kutusunda çizilenler: resim, marker'lar, başlık, ikonlar | `NodeFace` |
| İçe aktarma raporu | `XMindImport.skipped` |
| Arama | `search(_:)` |
| Bir node'u gizleyen katlamaları açmak | `reveal(_:)` |
| Merkez listesi | `centerList()` |
| Mini harita | `Minimap` |
| Dışa verme | `CanvasExport` |
| Seçim | `CanvasLayer.selection`, `CanvasLayer.linkSelection` |
| Seçim dikdörtgeni ve değdiği node'lar | `CanvasLayer.selectionRectangle`, `Canvas.nodes(in:)` |
| Seçili kısım | `Canvas.part(from:)` |
| Renk akışı | `ColorFlow`, `colorFlow()` |
| Renk akışında bir node'un ya da link'in rengi | `FlowColor` |
| Node rengi | `Node.color` |
| Node'ların ve link'lerin çizilecek görünüşü | `looks()`, `Looks`, `NodeLook`, `LinkLook` |
| Tema | `Theme` |
| Koyu mod: renklerin dönüşümü, ve tuvalin koyu çizilmesi | `DarkMode`, `CanvasLayer.isDark` |
| Bir node'un kullandığı tema | `resolvedThemes()` |
| Bir node'un kendi seçtiği tema | `Node.ownTheme` (`ThemeID`) |
| Bir node'un kendi seçtiği yerleşim | `Node.ownLayout` |
| Bir node'un kullandığı yerleşim | `layout(of:places:)` |
| Dengeli map / dengesiz map | `MapBalance.balanced` / `MapBalance.unbalanced(rightCount:)` |
| Palet | `Palette` |
| Ana node'ların palet rengi | `MindMap.mainNodesUsePalette` |
| Kütüphane | `StyleLibrary` |
| Reddedilen komutun nedeni | `EditRejection` |
| Kısayol | `Shortcut` |
| Komutların kısayolları: varsayılanlar ve kullanıcının verdikleri | `Shortcuts`, app'te `ShortcutSettings` |
| Tuval komutu | `CanvasCommand` |
| Reddedilen kısayolun nedeni | `ShortcutRejection` |
| Node'ların o anki yerleri: yerleşimin verdiği, komutlara verilen | `places`, `places(sizes:)` |
| Harita aracının değişiklik listesi, ve listede önce açılan node'a etiket | `MapChange`, `NodeRef`, `apply(_:measurer:)` |
| Reddedilen değişiklik listesinin nedeni | `MapChangeRejection` |
| Haritanın Claude'a verilen girintili listesi | `outline(under:selection:linkSelection:)` |
| MCP sunucusu, ve sunucunun okuyup değiştirdiği harita penceresi | `MCPServer`, `MapHost` |
| Anahtar | `MCPServer.register(_:)`'ın döndüğü yazı |
| Harita araçları | `read_map`, `change_map`, `read_guide` (`MCPServer.tools`) |
| Okunamayan değişiklik listesinin nedeni | `MapChangeReadError` |
| Terminal paneli, ve yeri | `TerminalPanel`, `TerminalPlacement` |
| Terminal panelinin shell'i: ortamı ve login adı | `TerminalShell` |
| İstek, ve Claude'un değişikliğinin hangi undo adımına girdiği | `ClaudeRequests` |
| Claude Code'un hook'larının haritaya söyledikleri, ve bir session | `ClaudeHook`, `ClaudeSession` |
| Claude'u başlatmak: dosyalar ve komut satırı | `ClaudeLaunch`, `files(prompt:)`, `commandLine` |
| Bir harita dosyasının devam ettiği session | `ClaudeSessions`, app'te `Claude` |
| Değişiklik vurgusu, ve vurgulanan node'lar | `changedNodes(since:)`, `CanvasLayer.highlighted` |
| Rehber: çekirdeği, ve harita türüne göre ayrıntısı | `MapGuide`, `core`, `detail(mapType:)` |
| Kullanıcının harita kuralları | `MapRules.md`, `MapGuide.prompt(userRules:)` |

- Bir node'un yapı link'i verdiği node'ların sırası ayrı tutulmuyor. Sıra,
  yapı link'lerinin `MindMap.links` dizisindeki sırası.
- `Node.position` ve `places`, node'un kutusunun ortasını gösterir. y aşağı
  doğru büyür.
- Sabitlik `Node.position`'dan türetilir. Yapı link'i alan bir node'da
  `position` doluysa node sabit. Merkez node'un ve serbest node'un
  `position`'ı dolu olsa da bu node'lar sabit sayılmaz.

## Modelin büyük resmi

- Harita bir ağaç değil, yönlü bir graph. Tek çizgi türü var, o da link. Her
  link'in bir "yapıya katılır" ayarı var (ADR 0002).
- Renk akışı, seviye, yerleşim, katlama ve tema sadece yapı link'lerini izler.
  İlişki link'leri bunların hiçbirini etkilemez.
- Haritanın uyması gereken kurallar, yani invariant'lar, şuralarda listeli:
  okuyucunun reddettiği dosyalar için `MindMap+Mindy.swift`'te
  `problem(nodes:links:)`, düzenleme komutlarının bozmadığı kurallar için
  `MapInvariantTests.swift`'te `brokenInvariants(_:)`. Türetilen bütün
  kurallar ancak bunlar tutunca tanımlı oluyor. Aralarında şunlar var:
  - Yapı link'leri döngü kurmaz.
  - Merkez node yapı link'i almaz.
- Yapı link'i almayan her node'un, yani merkez node'un ve serbest node'un,
  `position`'ı dolu. Yerleşim bu node'ları yerleştiremez. Yerlerini düzenleme
  komutları ya da XMind okuyucusu yazar. Okuyucu her sayfayı kendi başına
  yerleştirip sayfaları bir ızgaraya dizer.
- Bir ağacın (GLOSSARY) başka bir ağaca değen çizimi yukarı ya da aşağı kayar
  (`docs/kararlar.md`, "Yerleşim"). `places` kaymış yeri verir, `position`
  değişmez. Kaymayı yerleşimin son adımı yapar: `MindMap+Layout.swift`'te
  `separate`.
- Bir node silinince, node'un kendisiyle birlikte, sadece o node katlanınca
  gizlenecek node'lar silinir. Bu eşitlik başka hiçbir node katlı değilken
  geçerli. Başka bir katlı node varsa katlama daha çok node gizleyebilir.

## XMind arşivi

- Arşiv repo'nun dışında, Dropbox'ta duruyor. Yolu repo'ya yazılmaz:
  Claude'un bu proje için tuttuğu hafızada, `xmind-archive-path` notunda.
- Dosyalar online-only olabilir. Bu yüzden ilk okuma, her dosyayı indirdiği
  için dakikalar sürebilir. Arşivi okuyan ilk tarama 10 dakikayı geçmişti.
  Dosyalar indikten sonra bütün arşivi okuyan taramalar birkaç saniyede
  bitti.
- 2026-12-01'de arşivden doğrudan açılan bir haritadan sonra Mindy bir kez
  kapanamadı (`docs/plan.md`, T6, 11. madde). Bir haritayı app'te elle
  açacaksan önce scratchpad'e kopyala, oradan aç. Kopyadan açılan
  haritalarda bu görülmedi.
- Adında "conflicted copy" geçen dosyaları hariç tut. 2026-11-29'da 336
  dosyanın 164'ü böyleydi, çoğu da yedek klasörlerinde duruyordu.
- 2026-11-30'da conflicted copy olmayan 172 dosyanın hepsi zip olarak
  açıldı. 104'ünde `content.json` var, 68'i sadece XMind 8 formatında.
  Sayan komut Python'un `zipfile` modülüydü.
- Haritalarda iş içeriği var. Gerçek bir harita repo'ya sadece içeriği
  silinmiş olarak girer (`docs/plan.md`, "Doğrulama yaklaşımı"). Yeni bir
  haritayı bu yolla bile olsa repo'ya almadan önce sor.
- Format:
  - Yeni format `content.json`, XMind 8 formatı ise `content.xml` kullanıyor.
  - Yeni formatlı dosyaların çoğunda küçük bir `content.xml` daha var. İkisi
    birden varsa `content.json` okunur.
  - XMind node konumlarının çoğunu dosyaya yazmıyor, açarken kendisi
    hesaplıyor.
  - XMind zip'in içine kendi çizdiği küçük bir resim koyuyor: yeni formatta
    `Thumbnails/thumbnail.png`, eski formatta `Thumbnails/thumbnail.jpg`.
    Baktığım iki dosyada da bu resim ilk sayfanın tam çizimiydi. Yerleşimi
    karşılaştırırken referans olarak kullanılıyor. Ama her dosyada değil:
    2026-11-30'da bakılan bir dosyanın resmi, dosyanın içeriğiyle uyuşmayan
    hazır bir resimdi.
  - XMind'ın dosya türü kimliği `org.xmind.openformat.xmind`.

## Dil

Bu repo'nun dökümanları Türkçe yazılıyor, kod ise İngilizce. Uygulamanın
arayüzü de İngilizce.
