# Plaatje

Hollandaca okurken kelimelerin üstünde küçük resimler gösteren bir macOS 26
uygulaması (SwiftUI, Liquid Glass). Resimleri Claude SVG olarak çizer; okurken
çeviri gösterilmez, kelime resmiyle hatırlanır.

## Derleme

- `PlaatjeCore` yalnız Foundation kullanır; Linux'ta da sınanır: `swift test`.
- Uygulama macOS 26 ister. `scripts/paketle.sh` dmg üretir; sürüm `VERSION`
  dosyasından gelir.
- `scripts/ekran-goruntuleri.sh` bütün ekran görüntülerini üretir.
- Sayfa çözümlemenin canlı ölçümü (ağa çıkmaz, isteğe bağlı):
  `PLAATJE_CANLI_YAZ=1 swift test --filter CanliOlcum` en büyük sayfanın tam istek
  gövdesini `canli/cozumleme-istek.json`'a yazar; vekilden alınan ham yanıt
  `canli/cozumleme-yanit.json`'a konunca `PLAATJE_CANLI_OKU=1 swift test --filter CanliOlcum`
  onu gerçek ayrıştırıcıdan geçirip `stop_reason`, token ve kapsamı yazar. `canli/` depoya girmez.
- CI: `.github/workflows/linux.yml` ve `mac.yml` (macos-26). Mac işi ekran
  görüntüleri ve dmg'yi yapıt olarak bırakır.

## Sunucusuz deneme

`open -a Plaatje --args --ornek` uygulamayı ağsız bir örnek kitaplıkla açar
("Een natte maandag" ve beş metin daha, resimler ve kelime kartlarıyla). Örnek
geçici bir klasöre kurulur; gerçek kitaplığa dokunulmaz. Bu modda Ayarlar
kapalıdır (yalnız bir not gösterir): gerçek ayarlar ve Anahtar Zinciri okunmaz,
yazılmaz; ağa çıkılmaz.

## Ayarlar

Depoda hiçbir sunucu adresi ya da anahtar yoktur. Claude'a erişim, Anthropic
Messages biçimini konuşan bir uç nokta (ör. kendi CLIProxy'n) üzerinden olur;
adres ve anahtar uygulamanın Ayarlar penceresinden girilir ya da bir ayar
dosyasından içe aktarılır. Anahtar macOS Anahtar Zinciri'nde saklanır; içe
aktarmadan sonra çıkan "Dosyayı sil" düğmesi, anahtarı düz metin taşıyan o
dosyayı (yalnız onu, yalnız tıklanınca) siler.
