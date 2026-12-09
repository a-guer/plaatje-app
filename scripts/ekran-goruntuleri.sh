#!/usr/bin/env bash
# Plaatje'nin ekran görüntülerini üretir (yalnız macOS). CI (mac.yml) ve yerel deneme aynı listeyi kullanır.
#
# Kullanım: scripts/ekran-goruntuleri.sh [uygulama.app] [çıktı klasörü]
#   Varsayılan: paket/Plaatje.app ve ekran/
#
# Her görüntü uygulamanın kendi ekran modudur: `--ekran <bölüm> --cikti <png>` pencereyi açar, resimler ve
# cam oturunca PNG yazar ve çıkar. Dolu ekranlar `--ornek` ile (ağsız örnek kitaplık: "Een natte maandag"
# ve tuvaldeki öbür metinler); boş Kitaplık ve Ayarlar boş bir geçici klasörle.
# Sonda `screencapture -x` ile tam ekran denenir (cam gerçek hâliyle); ekran kaydı izni yoksa atlanır.
# EKRAN_FINDER=1: tam ekranda uygulama Finder'da da gösterilir (CI: Dock ve Finder simgesi).
set -uo pipefail

KOK="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:-$KOK/paket/Plaatje.app}"
CIKTI="${2:-$KOK/ekran}"
IKILI="$APP/Contents/MacOS/Plaatje"
[ -x "$IKILI" ] || { echo "Uygulama yok: $APP (önce scripts/paketle.sh)" >&2; exit 1; }
mkdir -p "$CIKTI"
CIKTI="$(cd "$CIKTI" && pwd)"
BOS="$(mktemp -d)"
trap 'rm -rf "$BOS"' EXIT
eksik=0

# cek <ad> <bölüm> <veri: bos|ornek> [ek bayraklar]
cek() {
  local ad=$1 bolum=$2 veri=$3; shift 3
  local kaynak=(--veri "$BOS")
  [ "$veri" = ornek ] && kaynak=(--ornek)
  # İkili doğrudan çalışır (screencapture izni kabuk sürecinden gelir); ardından LaunchServices'e
  # "open" ile çalışan uygulama öne getirtilir: pencere etkin görünür.
  perl -e 'alarm 90; exec @ARGV' "$IKILI" -ApplePersistenceIgnoreState YES \
    "${kaynak[@]}" --ekran "$bolum" --cikti "$CIKTI/$ad.png" "$@" &
  local pid=$!
  sleep 1
  open "$APP" || true
  wait "$pid" || echo "::warning::$ad çıkış kodu $?"
  if [ -s "$CIKTI/$ad.png" ]; then echo "✓ $ad"; else echo "::warning::$ad ekran görüntüsü alınamadı"; eksik=$((eksik + 1)); fi
}

# Kitaplık ve Ayarlar (boş ve dolu, açık ve koyu)
cek kitaplik kitaplik bos
cek kitaplik-koyu kitaplik bos --koyu
cek kitaplik-dolu kitaplik ornek
cek kitaplik-dolu-koyu kitaplik ornek --koyu
cek ayarlar ayarlar bos
cek ayarlar-koyu ayarlar bos --koyu
cek kitaplik-anahtar-reddi kitaplik bos --anahtar-reddi
cek ayarlar-anahtar-reddi ayarlar bos --anahtar-reddi --koyu
# Oku: örnek kitaplığın en yeni metni (sayfa çözümü, resimler, ayrılabilen fiiller)
cek oku oku ornek
cek oku-koyu oku ornek --koyu
cek oku-baloncuk oku-baloncuk ornek
cek oku-baloncuk-koyu oku-baloncuk ornek --koyu
cek oku-cozumsuz oku-cozumsuz ornek
cek oku-hata oku-hata ornek
cek oku-ayarsiz oku-ayarsiz ornek --koyu
cek oku-19 oku ornek --yazi 19
cek oku-26 oku ornek --yazi 26
cek oku-sayfa2 oku ornek --sayfa 2
cek oku-sayfa2-koyu oku ornek --sayfa 2 --koyu
# Kelime kartı (okuyucunun üstünde): ziekenhuis = ziek + huis, fiets parçasız, opbellen parçalı fiil
cek kart kart ornek
cek kart-koyu kart ornek --koyu
cek kart-iskelet kart-iskelet ornek
cek kart-ciziliyor kart-ciziliyor ornek
cek kart-cizilemedi kart-cizilemedi ornek
cek kart-yarin-koyu kart-yarin ornek --koyu
cek kart-parcasiz kart-parcasiz ornek
cek kart-fazla kart-fazla ornek
cek kart-hata kart-hata ornek
cek kart-uzun kart-uzun ornek
cek kart-iskelet-yalin kart-iskelet-yalin ornek
cek kart-yalin kart-yalin ornek
cek kart-iskelet-fiil kart-iskelet-fiil ornek
cek kart-fiil kart-fiil ornek

# Tam ekran: uygulama örnek kitaplıkla normal açılır (gerçek cam, Dock'taki simge).
open -n "$APP" --args -ApplePersistenceIgnoreState YES --ornek || true
sleep 8
if [ "${EKRAN_FINDER:-0}" = 1 ]; then open -R "$APP" || true; sleep 4; fi
if screencapture -x "$CIKTI/tam-ekran.png" 2>/dev/null && [ -s "$CIKTI/tam-ekran.png" ]; then
  echo "✓ tam-ekran"
else
  rm -f "$CIKTI/tam-ekran.png"
  echo "tam ekran görüntüsü atlandı (ekran kaydı izni yok)"
fi
# Yalnız bu paketin süreci kapanır (kurulu başka bir Plaatje'ye dokunulmaz).
pkill -f "$IKILI" || true

echo "Bitti: $CIKTI ($eksik eksik)"
