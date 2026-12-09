#!/bin/bash
# Kitaplık ve Oku ekran görüntüleri için küçük bir veri klasörü kurar: beş metin, sayfa çözümleri,
# kelime kayıtları ve docs/tasarim/ornek-svg/ altındaki çizimler. Ağ kullanılmaz.
# En yeni metin (A, "Een natte maandag") iki sayfalık okuma metnidir: iki sayfa da çözümlü; ayrılabilen
# fiiller (staat … op, lost … op, kijkt … toe, belt … op) ve resimli/resimsiz sözcükler içerir.
# ziekenhuis ve fiets kart içeriği taşır (kelime kartı görüntüleri); ziek ve huis parça simgeleri.
# Görev 13'teki --ornek bayrağı gelene kadar CI'daki dolu Kitaplık, Oku ve Kart görüntüleri için.
# Kullanım: scripts/ekran-verisi.sh <klasör>
set -euo pipefail
K="${1:?klasör ver}"
KOK="$(cd "$(dirname "$0")/.." && pwd)"
SVG="$KOK/docs/tasarim/ornek-svg"
rm -rf "$K"
mkdir -p "$K/metinler" "$K/cozumler" "$K/resimler" "$K/parcalar"

metin() { # id baslik kaynak tarih sayfa [sayfa …]
  local id=$1 baslik=$2 kaynak=$3 tarih=$4 sayfalar="" s
  shift 4
  for s in "$@"; do
    [ -z "$sayfalar" ] || sayfalar+=','
    sayfalar+="\"$s\""
  done
  printf '{"baslik":"%s","eklenme":"%s","id":"%s","kaynak":"%s","sayfalar":[%s],"sonSayfa":0}\n' \
    "$baslik" "$tarih" "$id" "$kaynak" "$sayfalar" > "$K/metinler/$id.json"
}
# cozum id "i:lemma:tur[:artikel[:bagli]] ..." [sayfa]
cozum() {
  local ilk=1 s='{"sozcukler":[' art bag
  for w in $2; do
    IFS=: read -r i l t a b <<< "$w"
    [ -n "$a" ] && art="\"$a\"" || art=null
    [ -n "$b" ] && bag="$b" || bag=null
    [ $ilk = 1 ] || s+=','
    s+="{\"anlamNo\":1,\"artikel\":$art,\"bagli\":$bag,\"i\":$i,\"lemma\":\"$l\",\"tur\":\"$t\"}"
    ilk=0
  done
  printf '%s]}\n' "$s" > "$K/cozumler/$1-${3:-0}.json"
}

A=7D3F1C2A-0001-4000-8000-000000000001
B=7D3F1C2A-0002-4000-8000-000000000002
C=7D3F1C2A-0003-4000-8000-000000000003
D=7D3F1C2A-0004-4000-8000-000000000004
E=7D3F1C2A-0005-4000-8000-000000000005

metin $A "Een natte maandag" yapistirma 2026-12-09T10:00:00Z \
  'Een natte maandag\n\nOp maandagochtend fietst Ayşe naar school. Het regent hard, maar haar gele regenjas houdt haar droog.\n\nIn de klas staat een vergelijking op het bord. De leraar houdt een stuk krijt omhoog. „Wie durft?” vraagt hij.\n\nAyşe staat op, pakt het krijt en lost de vergelijking in drie stappen op. De kat van de school kijkt verbaasd toe.\n\nNa de les belt ze haar moeder op. „Ik heb hem opgelost!” roept ze.' \
  'Thuis zet haar moeder brood en thee op de tafel. Ayşe pakt een potlood en een boek, want morgen is er weer een toets.\n\nMaar ’s avonds voelt ze zich een beetje ziek. Ze kijkt door het raam naar de regen en denkt aan de kat van school.'
cozum $A "0:een:islev 1:nat:sifat 2:maandag:isim:de 3:op:islev 4:maandagochtend:isim:de 5:fietsen:fiil
  6:ayşe:ozelAd 7:naar:islev 8:school:isim:de 9:het:islev 10:regenen:fiil 11:hard:sifat 12:maar:islev
  13:haar:islev 14:geel:sifat 15:regenjas:isim:de 16:houden:fiil 17:haar:islev 18:droog:sifat 19:in:islev
  20:de:islev 21:klas:isim:de 22:staan:fiil 23:een:islev 24:vergelijking:isim:de 25:op:islev 26:het:islev
  27:bord:isim:het 28:de:islev 29:leraar:isim:de 30:houden:fiil 31:een:islev 32:stuk:isim:het
  33:krijt:isim:het 34:omhoog:zarf 35:wie:islev 36:durven:fiil 37:vragen:fiil 38:hij:islev 39:ayşe:ozelAd
  40:opstaan:fiil::41 41:opstaan:fiil 42:pakken:fiil 43:het:islev 44:krijt:isim:het 45:en:islev
  46:oplossen:fiil::52 47:de:islev 48:vergelijking:isim:de 49:in:islev 50:drie:sayi 51:stap:isim:de
  52:oplossen:fiil 53:de:islev 54:kat:isim:de 55:van:islev 56:de:islev 57:school:isim:de
  58:toekijken:fiil::60 59:verbaasd:sifat 60:toekijken:fiil 61:na:islev 62:de:islev 63:les:isim:de
  64:opbellen:fiil::68 65:ze:islev 66:haar:islev 67:moeder:isim:de 68:opbellen:fiil 69:ik:islev
  70:hebben:fiil 71:hem:islev 72:oplossen:fiil 73:roepen:fiil 74:ze:islev"
cozum $A "0:thuis:zarf 1:zetten:fiil 2:haar:islev 3:moeder:isim:de 4:brood:isim:het 5:en:islev
  6:thee:isim:de 7:op:islev 8:de:islev 9:tafel:isim:de 10:ayşe:ozelAd 11:pakken:fiil 12:een:islev
  13:potlood:isim:het 14:en:islev 15:een:islev 16:boek:isim:het 17:want:islev 18:morgen:zarf 19:zijn:islev
  20:er:islev 21:weer:zarf 22:een:islev 23:toets:isim:de 24:maar:islev 25:des:islev 26:avond:isim:de
  27:voelen:fiil 28:ze:islev 29:zich:islev 30:een:islev 31:beetje:zarf 32:ziek:sifat 33:ze:islev
  34:kijken:fiil 35:door:islev 36:het:islev 37:raam:isim:het 38:naar:islev 39:de:islev 40:regen:isim:de
  41:en:islev 42:denken:fiil 43:aan:islev 44:de:islev 45:kat:isim:de 46:van:islev 47:school:isim:de" 1

metin $B "Brief van school: ouderavond" dosya 2026-12-08T09:00:00Z \
  'Brief van school: ouderavond\n\nBeste ouders, de leraar schrijft op het bord met krijt en een potlood.'
cozum $B "7:leraar:isim 11:bord:isim 13:krijt:isim 16:potlood:isim"

metin $C "Gesprek bij de huisarts" dosya 2026-12-05T09:00:00Z \
  'Gesprek bij de huisarts\n\nIk ben ziek. Ik moet de huisarts opbellen of naar het ziekenhuis.'
cozum $C "6:ziek:sifat 11:opbellen:fiil 15:ziekenhuis:isim"

metin $D "Een brood voor het ontbijt" yapistirma 2026-11-30T09:00:00Z \
  'Een brood voor het ontbijt\n\nMama koopt een brood bij de bakker.'
cozum $D "1:brood:isim 8:brood:isim"

metin $E "Recept: Hollandse pannenkoeken" yapistirma 2025-10-12T09:00:00Z \
  'Recept: Hollandse pannenkoeken\n\nMeng de bloem met de melk en twee eieren.'

# Kelime kartları (Görev 12): ziekenhuis = ziek + huis (iki parça simgesiyle), fiets parçasız.
cp "$SVG/ziek.svg" "$K/parcalar/ziek.svg"
cp "$SVG/huis.svg" "$K/parcalar/huis.svg"
# opbellen = op + bellen: isim olmayan parçalı kelime (kartın üstten sabitlenmesi).
cp "$SVG/op.svg" "$K/parcalar/op.svg"
cp "$SVG/bellen.svg" "$K/parcalar/bellen.svg"
kart() { # lemma → "kart":{…} JSON parçası (yoksa boş)
  case $1 in
    ziekenhuis) printf '%s' ',"kart":{"anlam":"hastane","aha":"Hollandaca hastaneye düz Türkçeyle \"hastalar evi\" der. Resimdeki evi hatırla, kelime kendiliğinden gelir.","artikel":"het","cogul":"ziekenhuizen","parcalar":[{"anahtar":"ziek","metin":"zieken","anlam":"hastalar"},{"anahtar":"huis","metin":"huis","anlam":"ev"}],"aile":["huiswerk","warenhuis","ziekenwagen"],"ornek":{"nl":"Haar oma ligt al een week in het ziekenhuis.","tr":"Büyükannesi bir haftadır hastanede yatıyor."},"ayrilabilir":[]}' ;;
    opbellen) printf '%s' ',"kart":{"anlam":"telefon etmek","aha":"Zili (bellen) yukarı (op) kaldır: Hollandaca telefon açmak böyle kurulur.","parcalar":[{"anahtar":"op","metin":"op","anlam":"yukarı"},{"anahtar":"bellen","metin":"bellen","anlam":"zil çalmak"}],"aile":["opstaan","aanbellen"],"ornek":{"nl":"Ik bel je morgen op.","tr":"Seni yarın ararım."},"ayrilabilir":["ik bel op","ik belde op"]}' ;;
    fiets) printf '%s' ',"kart":{"anlam":"bisiklet","aha":"Hollanda'"'"'da herkesin bir \"fiets\"i var; resimdeki iki tekerleği hatırla.","artikel":"de","cogul":"fietsen","parcalar":[],"aile":[],"ornek":{"nl":"Mijn fiets staat voor de deur.","tr":"Bisikletim kapının önünde duruyor."},"ayrilabilir":[]}' ;;
  esac
}

kelimeler=""
# lemma[:svg] — svg verilmezse lemma ile aynı ad
for g in fiets regenjas raam kat leraar bord krijt potlood ziek opbellen ziekenhuis brood \
         fietsen:fiets vergelijking durven oplossen tafel boek; do
  IFS=: read -r l svg <<< "$g"
  svg=${svg:-$l}
  cp "$SVG/$svg.svg" "$K/resimler/$l-1-1.svg"
  case $l in ziek) t=sifat;; opbellen|fietsen|durven|oplossen) t=fiil;; *) t=isim;; esac
  [ -z "$kelimeler" ] || kelimeler+=','
  kelimeler+="{\"cizimler\":[{\"dosya\":\"resimler/$l-1-1.svg\",\"sahne\":\"ornek\",\"tarih\":\"2026-12-09T09:00:00Z\",\"teknik\":\"ornek\"}],\"eklenme\":\"2026-12-09T09:00:00Z\",\"id\":{\"anlamNo\":1,\"lemma\":\"$l\"},\"tur\":\"$t\"$(kart "$l")}"
done
printf '[%s]\n' "$kelimeler" > "$K/kelimeler.json"
echo "ekran verisi: $K"
