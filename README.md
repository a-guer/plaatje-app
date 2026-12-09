# Plaatje

Hollandaca okurken kelimelerin üstünde küçük resimler gösteren bir macOS 26
uygulaması (SwiftUI, Liquid Glass). Resimleri Claude SVG olarak çizer; okurken
çeviri gösterilmez, kelime resmiyle hatırlanır.

## Derleme

- `PlaatjeCore` yalnız Foundation kullanır; Linux'ta da sınanır: `swift test`.
- Uygulama macOS 26 ister. `scripts/paketle.sh <sürüm>` dmg üretir.
- CI: `.github/workflows/linux.yml` ve `mac.yml` (macos-26). Mac işi ekran
  görüntüleri ve dmg'yi yapıt olarak bırakır.

## Ayarlar

Depoda hiçbir sunucu adresi ya da anahtar yoktur. Claude'a erişim, Anthropic
Messages biçimini konuşan bir uç nokta (ör. kendi CLIProxy'n) üzerinden olur;
adres ve anahtar uygulamanın Ayarlar penceresinden girilir ya da bir ayar
dosyasından içe aktarılır. Anahtar macOS Anahtar Zinciri'nde saklanır.
