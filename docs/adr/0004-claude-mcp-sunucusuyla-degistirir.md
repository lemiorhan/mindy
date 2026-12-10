# Claude haritayı Mindy'nin MCP sunucusuyla değiştirir

Terminal panelinde çalışan Claude Code açık haritayı, Mindy'nin sunduğu
araçlarla okur ve değiştirir. Araçlar Mindy'nin içindeki bir MCP sunucusunda
durur. MCP, bir programın Claude Code'a araç sunduğu standart yol. Araçlar
bugünkü düzenleme komutlarını çağırır. Gerekçesi şu: değişiklik bellekteki
haritaya gider, diske değil. Böylece kaydedilmemiş bir harita da
değiştirilebilir, değişiklik anında ekranda görünür, undo ile geri alınır, ve
haritanın kuralını bozan bir istek o anda `EditRejection` ile reddedilir.
Claude da nedenini görür. Sunucu sadece bu Mac'ten ulaşılabilen bir portta
açılır. Ona sadece Mindy'nin kendi terminal paneli ulaşır, her terminal
paneli kendi anahtarıyla. Bunun bedeli, açık kaynak bir app'in içinde yerel
bir sunucu çalışması, ve her aracın ayrı yazılıp test edilmesi.

## Değerlendirilen seçenekler

- **Claude .mindy dosyasını düzenler**: en az kod. Ama harita önce
  kaydedilmiş olmalı, ve ekrandaki kaydedilmemiş değişikliklerle çakışır.
  Mindy dosyayı yeniden okuyunca undo geçmişi gider. Claude kuralı bozan bir
  dosya yazarsa Mindy onu açmaz, kullanıcı hatayı iş bittikten sonra görür.
- **Mindy shell'e bir `mindy` komutu koyar**: yetenek aynı, ve Claude Code'a
  bağlı değil. Ama komutların yazısı ve hata mesajları ayrıca tasarlanmalı,
  Claude'a da nasıl kullanılacağı ayrıca anlatılmalı.
- **Herhangi bir terminaldeki Claude da ulaşır**: Mindy kendini bilinen bir
  yere yazmalı ve kimin bağlandığını denetlemeli. Güvenlik yüzeyi büyür, iki
  Claude aynı haritayı aynı anda değiştirebilir.
- **Port yerine app'in içinde küçük bir program**: hiç port açılmaz, program
  Mindy'yle bir Unix socket üzerinden konuşur. Ama projeye ikinci bir program
  target'ı girer, imza ve test işi artar.
