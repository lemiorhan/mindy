# Ağaç yerine graph, link'te "yapıya katılır" ayarı

Bir Mindy haritası ağaç değil, yönlü bir graph: bir node birden çok node'dan
link alabilir. Haritada tek tür çizgi var, o da link. Her link'in bir "yapıya
katılır" ayarı var: açıksa link yapı link'idir, kapalıysa ilişki link'i. Renk
akışı, seviye, yerleşim, katlama ve tema sadece yapı link'lerini izler.
Gerekçesi şu: bir node gerçekten iki node'un altında olabilmeli, ama sadece
"bunlar ilişkili" demek için çizilen bir link yapıyı bozmamalı. Yapı link'leri
döngü kuramaz: döngü kuracak bir link'te ayar açılmaz. Bu sayede yapıyı izleyen
her kural her zaman tanımlı kalır. Tab ile açılan
node'a giden link yapı link'i olarak doğar. Var olan iki node arasına çizilen
link'le XMind'dan gelen oklar ise ilişki link'i olarak doğar.

## Değerlendirilen seçenekler

- **Ağaç + ilişki okları (XMind modeli)**: bir node'un iki üst node'u
  olamıyor.
- **Ayarsız tek tür link**: her ilişki çizimi yapıyı değiştiriyor. Örnek: bir
  "Risk" node'undan kırmızı daldaki "Fraud" node'una çizilen link, "Fraud"un
  rengini kaybettiriyor, onu sabitliyor ve "Ödeme" katlanınca gizlenmesini
  engelliyor.
- **İki ayrı çizgi türü**: link tek kavram kalsın istendi. Ayar aynı ayrımı
  link'in bir özelliği olarak taşıyor.
- **İlk gelen link asıl sayılır**: görünmeyen bir kural olurdu.
