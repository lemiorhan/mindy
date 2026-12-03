# XMind dosyaları sadece içe aktarılır

Mindy .xmind dosyalarını açar ve kendi formatına çevirir, ama .xmind olarak
kaydetmez. Haritalar kendi formatında saklanır: içinde JSON ve resimlerin
durduğu, zip'lenmiş tek bir dosya. Gerekçesi şu: Mindy'nin modeli bir graph ve
bir node birden çok yapı link'i alabiliyor. .xmind ise ağaç taşıyor, yani bir
Mindy haritası .xmind'a kayıpsız yazılamaz. İçe aktarma, yeni XMind formatını
(`content.json`) ve XMind 8 formatını (`content.xml`) okur. İçe aktarılan
özellikler, XMind arşivinde gerçekten kullanılanlarla sınırlı. Arşivde hiç
geçmeyenler (boundary, summary, callout) kapsam dışında. İçe aktarmanın
taşımadığı her şey atlanır, ve içe aktarma bitince neyin atlandığı raporlanır.
Taşınan özelliklerin listesi `docs/kararlar.md`'de.

## Değerlendirilen seçenekler

- **Ana format .xmind**: dosyayı açıp yine .xmind olarak kaydetmek. Graph
  modeliyle çelişiyor.
- **Kendi format + .xmind export**: her özellik için iki yönde çeviri gerekir,
  export'ta kaybolan bir şeyi fark etmek de zor.
