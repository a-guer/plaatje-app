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
# Toplam süre bütçesi (sn): dolunca kalan çekimler atlanır ve eksik sayılır; adım zaman aşımına uğramadan
# biter, yapıtlar yine yüklenir (tas-3d'de adım 49 dk sürüp iş zaman aşımıyla düştü, günlük ve yapıt kayboldu).
BUTCE="${EKRAN_BUTCE:-2100}"

# dene <ad> <bölüm> <veri: bos|ornek> [ek bayraklar]: tek deneme; PNG yazıldıysa 0.
dene() {
  local ad=$1 bolum=$2 veri=$3; shift 3
  local kaynak=(--veri "$BOS")
  [ "$veri" = ornek ] && kaynak=(--ornek)
  # İkili doğrudan çalışır (screencapture izni kabuk sürecinden gelir); ardından LaunchServices'e
  # "open" ile çalışan uygulama öne getirtilir: pencere etkin görünür. "open" hiçbir zaman bayraksız
  # çağrılmaz: süreç o an çıkmış olsa bile yeni açılış gerçek kitaplığa ve Anahtar Zinciri'ne değil,
  # aynı ekran bayraklarıyla olur. Süreç yoksa hiç çağrılmaz.
  local bayraklar=(-ApplePersistenceIgnoreState YES "${kaynak[@]}" --ekran "$bolum" --cikti "$CIKTI/$ad.png" "$@")
  perl -e 'alarm 60; exec @ARGV' "$IKILI" "${bayraklar[@]}" &
  local pid=$!
  sleep 1
  if kill -0 "$pid" 2>/dev/null; then open "$APP" --args "${bayraklar[@]}" || true; fi
  wait "$pid" || echo "::warning::$ad çıkış kodu $?"
  # "open"un açtığı ikinci süreç (alarmsız) kalmışsa kapatılır: süreçler birikip sonraki çekimleri yavaşlatmasın.
  if pgrep -f "$IKILI" >/dev/null; then
    echo "::warning::$ad sonrası artık Plaatje süreci kapatıldı"; pkill -f "$IKILI" || true; sleep 1
  fi
  [ -s "$CIKTI/$ad.png" ]
}

# cek <ad> <bölüm> <veri: bos|ornek> [ek bayraklar]: çekim; alınamazsa bir kez yeniden denenir (CI'da
# açılış ara sıra LaunchServices'e kaydolmadan takılıyor: -600, hiç "ekran:" satırı yok; tas-3 oku-ayarsiz).
cek() {
  local ad=$1
  if (( SECONDS > BUTCE )); then echo "::warning::$ad atlandı (süre bütçesi ${BUTCE} sn doldu)"; eksik=$((eksik + 1)); return; fi
  local t0=$SECONDS
  if dene "$@"; then echo "✓ $ad ($((SECONDS - t0)) sn)"; return; fi
  echo "::warning::$ad alınamadı, bir kez yeniden deneniyor"
  if (( SECONDS <= BUTCE )) && dene "$@"; then echo "✓ $ad (ikinci denemede, $((SECONDS - t0)) sn)"; return; fi
  echo "::warning::$ad ekran görüntüsü alınamadı ($((SECONDS - t0)) sn)"; eksik=$((eksik + 1))
}

# Kitaplık ve Ayarlar (boş ve dolu, açık ve koyu)
cek kitaplik kitaplik bos
cek kitaplik-koyu kitaplik bos --koyu
# Dolu Kitaplık: ders kitabı sayfasının kartında "Asıl · % / Kolay · %" seçimi (Kolay seçili). Yalnız onun
# ızgara satırındaki kartlar seçim satırının yerini gizli tutar (eşit boy); öbür satırlar Plan 2 boyunda
# (R3-32). Günlükte "ekran: kitaplık ızgara <pt> sütun <n>": sütun sayısı görüntüdekiyle aynı olmalı.
cek kitaplik-dolu kitaplik ornek
cek kitaplik-dolu-koyu kitaplik ornek --koyu
cek ayarlar ayarlar bos --ayar-bolumu baglanti
cek ayarlar-koyu ayarlar bos --koyu --ayar-bolumu baglanti
cek kitaplik-anahtar-reddi kitaplik bos --anahtar-reddi
# Tam ekran (kullanıcı hatası 2026-12-11: boş araç çubuğu şeridi başlığı örtüyordu)
cek kitaplik-tamekran-koyu kitaplik bos --koyu --tamekran
cek oku-tamekran oku ornek --tamekran
cek ayarlar-anahtar-reddi ayarlar bos --anahtar-reddi --koyu --ayar-bolumu baglanti
# Örnek kitaplıkta Ayarlar her sekmede salt okunur not gösterir (gerçek ayarlara dokunulmaz).
cek ayarlar-ornek ayarlar ornek --ayar-bolumu baglanti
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
# Öğrenme durumları (Plan 2), araç çubuğunda yüzde, kenar çubuğunda Köy rozeti. Açıkta 2. sayfa: bilinen
# "boek" resimsiz; koyuda 1. sayfa: 44/30/20 (oturan "krijt" 20 pt, saydam).
cek oku-durumlar oku ornek --sayfa 2
cek oku-durumlar-koyu oku ornek --koyu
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
# M1: bağlantı hiç kurulmamışken kart hatası kurulumu ister
cek kart-hata-ayarsiz kart-hata-ayarsiz ornek
# R2-6: türü belli olmayan kart ("Tür belli olunca çizerim", yeniden çizim kapalı)
cek kart-tur-bekliyor kart-tur-bekliyor ornek
cek kart-uzun kart-uzun ornek
cek kart-iskelet-yalin kart-iskelet-yalin ornek
cek kart-yalin kart-yalin ornek
cek kart-iskelet-fiil kart-iskelet-fiil ornek
cek kart-fiil kart-fiil ornek
# Köy (Plan 2): her zaman gece (sistem koyu da olsa aynı). Boş köy: ev yok, İlk açılış ekran modunda gelmez.
cek koy koy ornek
cek koy-koyu koy ornek --koyu
cek koy-bos koy bos
cek koy-yurume koy ornek --yuruyus 3
# het yakasında d = 5: etiketi normalde gizli, fareyle üstünde görünür.
cek koy-etiket koy ornek --koy-fare ontbijt
# Kalabalık köy: listenin 3001. sırasından 320 kelime daha; günlükte "ekran: köy öğe <n> kurulum <ms> ms".
cek koy-kalabalik koy ornek --ornek-kalabalik 320 --yuruyus 40
# Akşam yürüyüşü (Plan 2): her zaman gece. Örneğin bu akşamki altı lambası; kartlar resimden (varsayılan)
# ya da kelimeden. Cevapta iki lamba yanık, üçüncü kartın cevabı açık; bitti: hepsi yanık.
# Durum makinesi bellekte ilerler, deftere yazılmaz.
cek yuruyus yuruyus ornek
cek yuruyus-cevap yuruyus ornek --yuruyus-cevap
cek yuruyus-kelimeden yuruyus ornek --yuruyus-yon kelimeden
cek yuruyus-bitti yuruyus ornek --yuruyus-bitti
cek yuruyus-koyu yuruyus ornek --koyu
# İlk açılış (Plan 2): bayrakla bellekte gösterilir, tarama durumuna ve diske dokunulmaz. Sabit tohumla
# 40 kelime, 23'ü işaretli; sonuçta örnek tahmin 3.200 ve örnek kitaplığın ilk dört resmi.
cek ilk-tarama ilk-tarama bos
cek ilk-tarama-koyu ilk-tarama bos --koyu
cek ilk-sonuc ilk-sonuc ornek
cek ilk-sonuc-koyu ilk-sonuc ornek --koyu
# Ayarlar'ın Öğrenme sekmesi (tarama özeti, "Taramayı yeniden yap"); örnek kitaplıkta salt okunur.
cek ayarlar-ogrenme ayarlar ornek --ayar-bolumu ogrenme
# Dinle (Plan 3): sessiz motor (`--sesler`), okuma durumu bellekte. İlk sayfanın ikinci paragrafında
# "regenjas" okunuyor, düğme "Duraklat"; ses yokken Dinle'nin altında pencere içi ses rehberi.
cek oku-dinle oku-dinle ornek --sesler premium
cek oku-dinle-koyu oku-dinle ornek --sesler premium --koyu
cek oku-ses-yok oku-ses-yok ornek --sesler yok
# Ayarlar'ın Ses sekmesi: yalnız basit ses (rehber "daha doğal bir ses var") ve hiç ses yok.
cek ayarlar-ses ayarlar ornek --sesler basit --ayar-bolumu ses
cek ayarlar-ses-yok ayarlar bos --sesler yok --ayar-bolumu ses --koyu
# Kolaylaştır (Plan 3): örnek ders kitabı sayfası kolay sürümde (önbellekteki elle yazılmış kolay metin):
# araç çubuğunda "Asıl | Kolay", kâğıtta "Kolay metin" çipi. Hazırlanırken ve bağlantısızken durum
# bellekte zorlanır: asıl metin ve şerit ("Sayfa kolaylaştırılıyor" / sakin not).
cek oku-kolay oku-kolay ornek
cek oku-kolay-koyu oku-kolay ornek --koyu
cek oku-kolaylastiriliyor oku-kolaylastiriliyor ornek
cek oku-kolay-baglantisiz oku-kolay-baglantisiz ornek
# Cümleyi çevir (Plan 3): "regenjas" sözcüğüne sağ tıkla açılan çeviri baloncuğu ve cümle vurgusu. Hazır
# çeviri örnek önbellekten; yükleniyor ve bağlantısız durumları bellekte zorlanır (ağa çıkılmaz).
cek oku-ceviri oku-ceviri ornek
cek oku-ceviri-koyu oku-ceviri ornek --koyu
cek oku-ceviri-yukleniyor oku-ceviri-yukleniyor ornek
cek oku-ceviri-baglantisiz oku-ceviri-baglantisiz ornek
# Web bağlantısı (Plan 3): Kitaplık'ın bağlantı alanı bir NOS haberiyle dolu, sayfa indiriliyor (alanın sağında
# ilerleme, açıklama "Sayfa indiriliyor…") ve sayfadan metin çıkmamış (satır içi not). Durum bellekte zorlanır,
# ağa çıkılmaz; ekran modunda alan örnek verisiyle de etkin görünür. `kitaplik` ve `kitaplik-dolu` alanı boş gösterir.
cek kitaplik-baglanti kitaplik-baglanti ornek
cek kitaplik-baglanti-koyu kitaplik-baglanti ornek --koyu
cek kitaplik-baglanti-hata kitaplik-baglanti-hata bos
# Yedek (Plan 3): Ayarlar'ın Veri sekmesi (boş, koyu ve örnek kitaplıkta kapalı, notlu); geri yükleme onayı
# pencere içi cam katman (özet örnek verinin yedeğinden, bellekte; kendi sekmesini seçer); Kitaplık'ın açılış
# notu "Yedek yüklendi" (bellekte; takas yapılmaz).
cek ayarlar-veri ayarlar bos --ayar-bolumu veri
cek ayarlar-veri-koyu ayarlar bos --ayar-bolumu veri --koyu
cek ayarlar-veri-ornek ayarlar ornek --ayar-bolumu veri
cek ayarlar-geri-yukle-onay ayarlar-geri-yukle-onay ornek
cek kitaplik-yedek-yuklendi kitaplik-yedek-yuklendi ornek
# Hikâye (Plan 4)
# Örnek hikâye (dört kare, resimli altyazılar). Çizim, hazırlık, boş ve ses yok durumları bellekte zorlanır ve
# görünümün kendi yenilemesinden sonra yeniden uygulanır (R4-6); günlükte "ekran: hikâye <durum> kareler <n>".
# Örnek hikâye okunmamış: bütün `ornek` çekimlerinde kenar çubuğundaki Hikâye noktası görünür (beklenen).
# `hikaye-ses-yok`'un koyu eşi yok: rehber katmanı koyuda `ayarlar-ses-yok` ile zaten görülüyor.
cek hikaye hikaye ornek
cek hikaye-koyu hikaye ornek --koyu
cek hikaye-turkce hikaye-turkce ornek
cek hikaye-turkce-koyu hikaye-turkce ornek --koyu
cek hikaye-ciziliyor hikaye-ciziliyor ornek
cek hikaye-ciziliyor-koyu hikaye-ciziliyor ornek --koyu
cek hikaye-hazirlaniyor hikaye-hazirlaniyor ornek
cek hikaye-hazirlaniyor-koyu hikaye-hazirlaniyor ornek --koyu
cek hikaye-bos hikaye-bos ornek
cek hikaye-bos-koyu hikaye-bos ornek --koyu
cek hikaye-ayarsiz hikaye-ayarsiz bos
cek hikaye-ayarsiz-koyu hikaye-ayarsiz bos --koyu
cek hikaye-ses-yok hikaye-ses-yok ornek --sesler yok
# EPUB (Plan 4)
# Örnek e-kitap "Ayşes week" (üç bölüm) 2. bölümün ilk sayfasında: başlığın altında "Bölüm 2 / 3 · Thuis" satırı;
# `-bolumler`'de satırın altında pencere içi cam bölüm listesi açık (R4-17). Sayfa yalnız bellekte; günlükte
# "ekran: kitap bölüm 2/3 liste <açık|kapalı>". `kitaplik-epub-hata`: korumalı kitabın sakin notu bellekte (R4-18).
cek oku-kitap oku-kitap ornek
cek oku-kitap-koyu oku-kitap ornek --koyu
cek oku-kitap-bolumler oku-kitap-bolumler ornek
cek oku-kitap-bolumler-koyu oku-kitap-bolumler ornek --koyu
cek kitaplik-epub-hata kitaplik-epub-hata bos
cek kitaplik-epub-hata-koyu kitaplik-epub-hata bos --koyu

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
