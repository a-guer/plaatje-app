#!/usr/bin/env bash
# Simge PNG'lerini SVG kaynaklarından üretir ve paket-simge/ altına yazar (depoya girer).
# Mac CI'da Homebrew'a (librsvg) gerek kalmasın diye: Intel macOS 26'da librsvg şişesi
# bazen yok, kaynaktan derleme süre sınırını aşıyor. SVG'ler yalnız yol içerir (yazı tipi
# yok), bu yüzden Linux'ta ve Mac'te aynı görünür.
# Kullanım: scripts/simge-uret.sh   (rsvg-convert gerekir; SVG değişince yeniden çalıştır)
set -euo pipefail
KOK="$(cd "$(dirname "$0")/.." && pwd)"
cd "$KOK"
command -v rsvg-convert >/dev/null || { echo "rsvg-convert yok (Linux: librsvg2-bin, Mac: brew install librsvg)" >&2; exit 1; }

HEDEF="paket-simge"
SVG="Sources/Plaatje/Resources/AppIcon.svg"
KATMAN="Sources/Plaatje/Resources/SimgeKatmanlari"
rm -rf "$HEDEF"
mkdir -p "$HEDEF/iconset" "$HEDEF/katman"

for b in 16 32 128 256 512; do
  rsvg-convert -w "$b" -h "$b" "$SVG" -o "$HEDEF/iconset/icon_${b}x${b}.png"
  rsvg-convert -w "$((b * 2))" -h "$((b * 2))" "$SVG" -o "$HEDEF/iconset/icon_${b}x${b}@2x.png"
done
for k in kagit resim harf; do
  rsvg-convert -w 1024 -h 1024 "$KATMAN/$k.svg" -o "$HEDEF/katman/$k.png"
done

# Bayatlık denetimi: paketle.sh bu özetleri doğrular; SVG değişip PNG'ler yenilenmezse durur.
shasum -a 256 "$SVG" "$KATMAN/kagit.svg" "$KATMAN/resim.svg" "$KATMAN/harf.svg" > "$HEDEF/kaynak.sha256"
echo "Simge PNG'leri: $(find "$HEDEF" -name '*.png' | wc -l | tr -d ' ') dosya → $HEDEF/"
