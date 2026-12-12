#!/usr/bin/env python3
"""Hollandaca sıklık listesini üretir (veri/siklik/nl-siklik.txt).

Kullanım: python3 -I scripts/siklik-uret.py veri/siklik [--katlamalar] [--girdi=<klasör>]

1. Sabit işlem adreslerinden üç dosyayı yeni bir geçici klasöre indirir, sha256 doğrular.
   --girdi: daha önce indirilmiş üç dosya bu klasörden okunur (aynı sha256 denetimiyle; ağ yok).
2. Biçim süzgeci (OpenTaal'da tam küçük biçimle bulunur, haric.txt'de değildir).
3. Çekimli biçimleri lemmaya katlar (duzensiz.tsv, sonra düzenli kurallar).
4. İlk 20.000 kelimeyi sıklık sırasıyla yazar; bant örneklerini yazdırır.
Yalnız standart kütüphane. --katlamalar: katlanan çiftlerin ilk 400'ünü de yazdırır.
"""
import hashlib
import os
import random
import re
import sys
import tempfile
import unicodedata
import urllib.request
from datetime import datetime, timezone

FW = "525f9b560de45753a5ea01069454e72e9aa541c6"
OT = "b250510dda431785f962019167d1415198ff3905"
GIRDILER = [
    ("nl_50k.txt",
     f"https://raw.githubusercontent.com/hermitdave/FrequencyWords/{FW}/content/2018/nl/nl_50k.txt",
     "099bd0c27b514d54284360ad9ce2b4ef7b6903b22e848b67ab10f6aa2adb4baa"),
    ("wordlist.txt",
     f"https://raw.githubusercontent.com/OpenTaal/opentaal-wordlist/{OT}/wordlist.txt",
     "12e5fb5e3c73840b583b30016926d1f63a75e9bf1652a3a6634b2ba7c49ad7be"),
    ("basiswoorden-gekeurd.txt",
     f"https://raw.githubusercontent.com/OpenTaal/opentaal-wordlist/{OT}/elements/basiswoorden-gekeurd.txt",
     "28af5de8297e4ebcd94d6cf8fafa1fd02a4b88820147f24cc33227e40ab8a704"),
]
HEDEF = 20_000
BANTLAR = [(1, 500), (501, 1000), (1001, 2000), (2001, 3000), (3001, 4000),
           (4001, 6000), (6001, 8000), (8001, 11000), (11001, 15000), (15001, 20000)]
BICIM = re.compile(r"[a-zà-ÿ][a-zà-ÿ'-]*")
HARF = re.compile(r"[a-zà-ÿ]")
UNLU = "aeiou"
UNLUDEN_SONRA_CIFT = {"aa": "a", "ee": "e", "oo": "o", "uu": "u"}
IKILI_UNLU = {"aa", "ee", "oo", "uu", "ie", "oe", "eu", "ui", "ei", "ou", "au"}
# Katlama yalnız lemma yeterince sıkken kabul edilir: "het"->"heten" gibi yanlışları keser.
SIRA_CARPAN, SIRA_PAYI, ORAN = 3, 200, 8
# OpenTaal temel listesinde olmayan biçim (gewone, klopt, uitgenodigd) zaten çekimlidir: lemma yalnız temel listede ve
# kaynakta olmalı, sırası en çok GEVSEK_CARPAN * sıra + GEVSEK_PAY, en az sıra / GEVSEK_ORAN olabilir.
GEVSEK_CARPAN, GEVSEK_PAY, GEVSEK_ORAN = 30, 3000, 80
# Ayrılabilen fiil ön ekleri (opgeslagen, uitgenodigd) ve bitişik ön ekler (verklaard, betaald).
AYRILAN = ("aan af bij binnen buiten door in mee na om onder op over terug toe uit vast voor weg neer los samen "
           "tegen thuis rond achter open dicht kapot vrij mis klaar goed schoon dood kwijt teleur voorbij heen "
           "terecht omhoog omlaag plaats deel stil vooruit achteruit").split()
BITISIK = ("be", "ver", "ont", "her", "er")


def nfc(s):
    return unicodedata.normalize("NFC", s)


def dogrula(yol, ad, sha):
    with open(yol, "rb") as f:
        gercek = hashlib.sha256(f.read()).hexdigest()
    if gercek != sha:
        sys.exit(f"sha256 tutmuyor: {ad}\n  beklenen {sha}\n  gelen    {gercek}")
    print(f"tamam: {ad} {sha[:12]}")


def indir(klasor):
    for ad, url, sha in GIRDILER:
        yol = os.path.join(klasor, ad)
        with urllib.request.urlopen(url, timeout=120) as r, open(yol, "wb") as f:
            f.write(r.read())
        dogrula(yol, ad, sha)


def yerel(klasor):
    for ad, _, sha in GIRDILER:
        dogrula(os.path.join(klasor, ad), ad, sha)


def satirlar(yol):
    with open(yol, encoding="utf-8") as f:
        return [nfc(s.rstrip("\n")) for s in f]


def oku_kume(yol):
    return {s for s in satirlar(yol) if s}


def oku_haric(yol):
    return {s.strip().lower() for s in satirlar(yol) if s.strip() and not s.startswith("#")}


def oku_duzensiz(yol):
    tablo = {}
    for s in satirlar(yol):
        if not s.strip() or s.startswith("#"):
            continue
        biçim, lemma = s.split("\t")
        tablo[biçim] = lemma
    return tablo


def unlu_mu(c):
    return c in UNLU


def kok_biçimleri(k):
    """Bir gövdeden (sonu atılmış kelime) olası kök yazımları: ünlü/ünsüz teklenmesi, v->f, z->s."""
    adaylar = {k}
    for a in list(adaylar):
        if len(a) >= 3 and a[-1] == a[-2] and not unlu_mu(a[-1]):
            adaylar.add(a[:-1])  # katten -> kat
    # Teklenen ünsüzün önündeki ünlü kısadır (grotten -> grot, slappe -> slap; groot, slaap değil): uzatma yalnız
    # gövdenin kendisine uygulanır.
    for a in [k]:
        # açık hece: ramen -> raam
        if len(a) >= 2 and unlu_mu(a[-2]) and not unlu_mu(a[-1]) and (len(a) == 2 or not unlu_mu(a[-3])):
            adaylar.add(a[:-2] + a[-2] * 2 + a[-1])
        # önünde ünlü varken (io, ia ikili ünlü değil): idioten -> idioot, speciale -> speciaal
        if (len(a) >= 4 and unlu_mu(a[-2]) and not unlu_mu(a[-1]) and unlu_mu(a[-3])
                and a[-3:-1] not in IKILI_UNLU and a[-2:-1] in "ao"):
            adaylar.add(a[:-2] + a[-2] * 2 + a[-1])
        # -ië- uzun e'dir: officiële -> officieel, potentiële -> potentieel
        if len(a) >= 4 and a[-2] == "ë" and not unlu_mu(a[-1]):
            adaylar.add(a[:-2] + "ee" + a[-1])
    for a in list(adaylar):
        if a.endswith("v"):
            adaylar.add(a[:-1] + "f")
        if a.endswith("z"):
            adaylar.add(a[:-1] + "s")
    return adaylar


def mastar_gövdeleri(g, kisalt=True):
    """Fiil gövdesi -> mastar adayları: werk->werken, loop->lopen, bel->bellen, leef->leven, lees->lezen.
    kisalt: uzun ünlü teklenir (maak->maken, hoor->horen); teklenen gövdenin ünsüzü çiftlenmez (maan->manen,
    mannen değil)."""
    sonuc = {g + "en"}
    gövdeler = {g}
    if kisalt and len(g) >= 3 and g[-3:-1] in UNLUDEN_SONRA_CIFT and not unlu_mu(g[-1]):
        a = g[:-3] + g[-2] + g[-1]  # tek ünlü
        sonuc.add(a + "en")
        gövdeler.add(a)
    for x in gövdeler:
        if x.endswith("f"):
            sonuc.add(x[:-1] + "ven")
        if x.endswith("s"):
            sonuc.add(x[:-1] + "zen")
    x = g
    if len(x) >= 2 and unlu_mu(x[-2]) and not unlu_mu(x[-1]) and (len(x) == 2 or not unlu_mu(x[-3])):
        sonuc.add(x + x[-1] + "en")  # bel -> bellen
    return sonuc


class Katlayici:
    def __init__(self, siralama, temel, duzensiz):
        self.sira = siralama      # kelime -> 1 tabanlı sıra (süzülmüş liste)
        self.temel = temel
        self.duzensiz = duzensiz
        self.korumali = {l for l in duzensiz.values()} | {f for f, l in duzensiz.items() if f == l}

    def isim_adaylari(self, w):
        """İsim ve sıfat kuralları: 's/-s, -en çoğulu, -e, -er(e), -st(e)."""
        c = set()
        if len(w) < 4:
            return c
        # -heden çoğulu: mogelijkheden -> mogelijkheid
        if w.endswith("heden") and len(w) >= 7:
            c.add(w[:-5] + "heid")
        # küçültme çoğulu: meisjes -> meisje (küçültme kendi lemmasıdır)
        if w.endswith("jes"):
            return {w[:-1]}
        # çoğul 's / -s
        if w.endswith("'s"):
            c.add(w[:-2])
        elif w.endswith("s") and len(w) >= 5:
            c.add(w[:-1])
        # -dde(n)/-tte(n), önünde kısa tek ünlü yoksa geçmiş zamandır (landde, wachtte, kostten): ad ya da sıfat
        # çekimi sayılmaz (nette, latte sıfattır; katten çoğuldur).
        kok = w[:-1] if w.endswith("n") else w
        gecmis = kok[-3:] in ("dde", "tte") and len(kok) >= 5 and not (unlu_mu(kok[-4]) and not unlu_mu(kok[-5]))
        # çoğul -en (ve isim olarak -en); -e ile biten adın -n çoğulu katla()'dadır
        if w.endswith("en") and len(w) >= 5 and not gecmis:
            c |= kok_biçimleri(w[:-2])
        if w.endswith("e") and len(w) >= 4 and not gecmis:
            c |= kok_biçimleri(w[:-1])
        if w.endswith("er") and len(w) >= 5:
            c |= kok_biçimleri(w[:-2])
        if w.endswith("ere") and len(w) >= 6:
            c |= kok_biçimleri(w[:-3])
        # -r ile biten sıfatın üstünlüğü -der: zwaarder(e) -> zwaar, duurder -> duur
        for ek in ("rder", "rdere"):
            if w.endswith(ek):
                c.add(w[:-len(ek) + 1])
        if w.endswith("ste") and len(w) >= 6:
            c |= kok_biçimleri(w[:-3])
        if w.endswith("st") and len(w) >= 5:
            c |= kok_biçimleri(w[:-2])
        c.discard(w)
        # Düzensiz bir çekim (lag, staat, namen) ad ya da sıfat lemması olamaz: lage -> laag (lag değil).
        return {x for x in c if len(x) >= 3 and self.duzensiz.get(x, x) == x}

    def fiil_adaylari(self, w):
        """Fiil kuralları: -t, -de/-te/-den/-ten, ge...d/t -> mastar."""
        c = set()
        if len(w) < 4:
            return c
        govdeler = set()
        if w.endswith("t"):
            govdeler.add(w[:-1])
        for ek in ("de", "te"):
            if w.endswith(ek):
                govdeler.add(w[:-2])
        for ek in ("den", "ten"):
            if w.endswith(ek):
                govdeler.add(w[:-3])
        # -i ile biten ikili ünlü gövdesi: gegooid -> gooien, gedraaid -> draaien
        if w.startswith("ge") and len(w) >= 6 and w[-1] in "dt" and (not unlu_mu(w[-2]) or w[-3:-1] in ("oi", "ai", "ei", "ui")):
            govdeler.add(w[2:-1])
            govdeler.add(w[2:])  # -d/-t gövdeli: gehecht -> hechten, gestart -> starten
        # Ünlüden sonra -d/-t gövdeli ortaç (gered -> redden, gedood -> doden). Temel kelimeler (gebied, geluid) değil.
        # Kısa ünlülü gövde ünsüzünü çiftler (redden; reden değil).
        if w.startswith("ge") and len(w) >= 5 and w[-1] in "dt" and unlu_mu(w[-2]) and w not in self.temel:
            g = w[2:]
            if not unlu_mu(g[-3]) if len(g) >= 3 else True:
                c.add(g + g[-1] + "en")
            else:
                govdeler.add(g)
        # Ayrılabilen fiilin zayıf ortacı: uitgenodigd -> uit + nodig -> uitnodigen, afgelegd -> afleggen.
        onekli = []
        # Bitişik ön ekli kelime ünlü + d/t ile bitiyorsa çoğunlukla addır (verraad, verbod, behoud, bezet); yalnız
        # -i ikili ünlüsü fiil gövdesidir (verdraaid, verspreid, bemoeid).
        bitisik_uygun = not unlu_mu(w[-2]) or w[-3:-1] in ("oi", "ai", "ei", "ui")
        if w[-1:] in ("d", "t"):
            for on in AYRILAN:
                if w.startswith(on + "ge") and len(w) >= len(on) + 5:
                    onekli += [(on, w[len(on) + 2:-1]), (on, w[len(on) + 2:])]
                # ayrılabilen + bitişik ön ek: voorbereid -> voorbereiden, aanbetaald -> aanbetalen
                for b in BITISIK:
                    if (w.startswith(on + b) and len(w) >= len(on) + len(b) + 3 and "ge" not in w[len(on):]
                            and bitisik_uygun):
                        onekli += [("", w[:-1]), ("", w)]
            # Bitişik ön ekli zayıf ortaç temel listede de olabilir (verklaard, betaald, vernietigd); lemma eşiği
            # sıfatları (bekend -> bekennen, beroemd -> beroemen) dışarıda bırakır, kalanlar duzensiz.tsv'de korunur.
            if any(w.startswith(b) for b in BITISIK) and "ge" not in w[2:] and bitisik_uygun:
                onekli += [("", w[:-1]), ("", w)]
        if w not in self.temel:
            # Ön eksiz zayıf ortaç: gebeurd -> gebeur, verteld -> vertel, betaald -> betaal. Temel kelimeler
            # (gebied, verband) ortaç değildir; ayrılabilen fiilin ortacı (afgelegd) bu kurala girmez.
            if w.endswith("d") and len(w) >= 5 and not unlu_mu(w[-2]) and "ge" not in w[2:]:
                govdeler.add(w[:-1])
            # Yalın gövde ya da emir (maak, vertel, probeer): üçüncü tekili de listedeyse fiil gövdesidir.
            # Temel kelimeler (werk, boek) kendi lemmalarıdır.
            if not w.endswith("t") and w + "t" in self.sira:
                govdeler.add(w)
            # -t ile biten gövdenin üçüncü tekili gövdenin kendisidir: schiet -> schieten, vergeet -> vergeten
            if w.endswith("t") and len(w) >= 5:
                govdeler.add(w)
        # Temel bir kelime ortaç biçiminde değilse (waarde, staart, vaart, leegte) ünlüsü teklenmez: bunlar
        # çoğunlukla addır. Ortaçlar (gevraagd, geleerd) teklenir.
        ortac = w.startswith("ge") and w[-1] in "dt"
        kisalt = w not in self.temel or ortac
        for g in govdeler:
            # Fiil gövdesi a/e/o/u ile bitmez (naai, bemoei -i ile biter; doe, ga, zie düzensizdir): groten -> gro değil.
            if len(g) >= 3 and g[-1] not in "aeou":
                c |= mastar_gövdeleri(g, kisalt)
        for on, g in onekli:
            if len(g) >= 2 and g[-1] not in "aeou":
                c |= {on + m for m in mastar_gövdeleri(g)}
        c.discard(w)
        # Düzensiz bir çekim (waren, namen) lemma adayı olamaz.
        return {x for x in c if len(x) >= 3 and self.duzensiz.get(x, x) == x}

    def fiil_mastari_mi(self, w):
        """-en ile biten kelime mastar gibi mi (üçüncü tekil biçimi listede var)? Öyleyse isme katlanmaz."""
        if not w.endswith("en") or len(w) < 5:
            return False
        for k in kok_biçimleri(w[:-2]):
            if k.endswith("t"):
                # -t gövdeli fiilin üçüncü tekili gövdenin kendisidir; aynı biçim -t'li adın tekilidir
                # (soldaat, minuut). Mastar temel listededir, adın çoğulu değildir (soldaten, idioten).
                if k in self.sira and w in self.temel:
                    return True
            elif k + "t" in self.sira:
                return True
        return False

    def sifat_mi(self, c):
        """c'nin sıfat çekimi (-e, -st, -ste) kaynakta var mı: rustig -> rustige, kalm -> kalme, vies -> vieze."""
        e = {c + "e", c + "st", c + "ste", c + c[-1] + "e"}
        if len(c) >= 3 and c[-3:-1] in UNLUDEN_SONRA_CIFT:
            e.add(c[:-2] + c[-1] + "e")
            if c[-1] in "fs":
                e.add(c[:-2] + {"f": "v", "s": "z"}[c[-1]] + "e")
        if c[-1] in "fs":
            e.add(c[:-1] + {"f": "v", "s": "z"}[c[-1]] + "e")
        return any(x in self.sira for x in e)

    def katla(self, w):
        if w in self.duzensiz:
            return self.duzensiz[w]
        if w in self.korumali or (w.endswith("je") and not w.endswith("ije")):
            return w  # küçültme kendi lemmasıdır (çoğulu -jes ona katlanır; blije küçültme değil); zijn ve korumalılar duzensiz.tsv'de
        r = self.sira[w]
        uygun = []
        yedek = []
        if self.fiil_mastari_mi(w):
            return w  # mastar gibi görünen kelime lemmadır
        temel_disi = w not in self.temel
        ust = GEVSEK_CARPAN * r + GEVSEK_PAY if temel_disi else SIRA_CARPAN * r + SIRA_PAYI
        alt = r / (GEVSEK_ORAN if temel_disi else ORAN)
        for c in self.isim_adaylari(w):
            if c.endswith("heid") and w.endswith("heden") and c in self.temel:
                return c  # -heden yalnız -heid çoğuludur; lemma kaynakta seyrek olabilir
            a, u = alt, ust
            # -er kişi adı da olabilir (herder, bestuurder): gevşek eşik yalnız sıfat çekimi de varsa (rustige, leukste)
            if w.endswith(("rder", "rdere")) and c + "st" not in self.sira and c + "ste" not in self.sira:
                continue  # -rder yalnız üstünlüğü de olan sıfatta (zwaarste): bestuurder, herder, huurder kişi adıdır
            if temel_disi and w.endswith(("er", "ere")) and not self.sifat_mi(c):
                a, u = r / ORAN, SIRA_CARPAN * r + SIRA_PAYI
            # lemma çok daha sıkıysa ("water"->"wat") ya da çok seyrekse kabul edilmez
            if c in self.temel and c in self.sira and a <= self.sira[c] <= u:
                uygun.append(c)
            # Temel listede olmayan çoğulun (satellietbeelden, sprinklers) tekili kaynakta hiç geçmeyebilir: tekil
            # temel listedeyse yine katlanır (yedek aday; kaynakta geçen aday her zaman önce gelir). Adlaşmış sıfatın
            # çoğulu (ongelovigen: ongelovige) sıfata katlanmaz.
            elif (temel_disi and c in self.temel and c not in self.sira and len(c) >= 6
                  and not (w.endswith("en") and w[:-1] in self.temel)
                  and (w.endswith("s") and c == w[:-1] or w.endswith("en") and c in kok_biçimleri(w[:-2]))):
                yedek.append(c)
        # -e ile biten adın -n çoğulu: groenten -> groente, seconden -> seconde. Ad kendi lemmasıdır (andere, arme
        # değil) ve kelime fiil gibi görünmez (gamen, racen, dopen mastardır: üçüncü tekili ya da ortacı yok).
        e = w[:-1]
        if (w.endswith("en") and len(w) >= 6 and not unlu_mu(e[-2]) and e[-2] not in "gkc"
                and e in self.temel and e in self.sira and alt <= self.sira[e] <= ust
                and not any(x in self.sira for x in (w[:-2] + "t", "ge" + w[:-2] + "d", "ge" + w[:-2] + "t"))
                and self.katla(e) == e):
            uygun.append(e)
        fiil = [c for c in self.fiil_adaylari(w) if c in self.temel and c in self.sira and self.sira[c] <= ust]
        # -st/-ste fiil çekimidir, fiil adayı varsa üstünlük sayılmaz: danst -> dansen (dan değil), botste -> botsen
        if fiil and (w.endswith("st") or w.endswith("ste")):
            uygun = []
        uygun += fiil
        if not uygun:
            return min(yedek, key=len) if len(yedek) == 1 else w
        return min(uygun, key=lambda x: self.sira[x])


def uret(cikti, katlamalari_goster, girdi=None):
    betik_klasoru = os.path.dirname(os.path.abspath(__file__))
    yardim = os.path.join(betik_klasoru, "siklik")
    haric = oku_haric(os.path.join(yardim, "haric.txt"))
    duzensiz = oku_duzensiz(os.path.join(yardim, "duzensiz.tsv"))

    with tempfile.TemporaryDirectory(prefix="siklik-") as gecici:
        if girdi:
            yerel(girdi)
            gecici = girdi
        else:
            indir(gecici)
        ham = []
        for s in satirlar(os.path.join(gecici, "nl_50k.txt")):
            parca = s.split(" ")
            if len(parca) == 2:
                ham.append(parca[0])
        wordlist = oku_kume(os.path.join(gecici, "wordlist.txt"))
        temel = oku_kume(os.path.join(gecici, "basiswoorden-gekeurd.txt"))

    suzulmus = []
    goruldu = set()
    for w in ham:
        if w in goruldu:
            continue
        goruldu.add(w)
        if not BICIM.fullmatch(w) or len(HARF.findall(w)) < 2:
            continue
        if w not in wordlist or w in haric:
            continue
        suzulmus.append(w)
    sira = {w: i + 1 for i, w in enumerate(suzulmus)}

    kat = Katlayici(sira, temel, duzensiz)
    en_iyi = {}
    cift = []
    for w in suzulmus:
        l = kat.katla(w)
        # Ortacın sıfat çekimi bir adım daha katlanır: gemaakte -> gemaakt -> maken, vermoorde -> vermoord ->
        # vermoorden. Yalnız -d/-t ile biten ortaçtan mastara; speler -> spel gibi zincirler kurulmaz.
        if l != w and w.endswith(("e", "en")) and l in sira and l[-1] in "dt" and l not in duzensiz:
            m = kat.katla(l)
            if m.endswith("en") and (m in sira or m in kat.korumali) and m != l:
                l = m
        if l in haric:
            continue  # dışlanan lemmanın çekimi de dışarıda kalır (captains -> captain)
        if l != w:
            cift.append((sira[w], w, l))
        en_iyi[l] = min(en_iyi.get(l, sira[w]), sira[w])
    # lemma listede yoksa kendi sırası yok: en küçük biçim sırası kullanılır (yukarıda).
    liste = [k for k, _ in sorted(en_iyi.items(), key=lambda kv: (kv[1], kv[0]))]
    print(f"süzülmüş: {len(suzulmus)}  katlanan çift: {len(cift)}  katlama sonrası: {len(liste)}")
    if len(liste) < HEDEF:
        sys.exit(f"yetersiz: {len(liste)} < {HEDEF}")
    liste = liste[:HEDEF]

    if katlamalari_goster:
        for r, w, l in cift[:400]:
            print(f"  {r:6d} {w} -> {l}")

    girdi_sha = {ad: sha for ad, _, sha in GIRDILER}
    baslik = [
        "# Hollandaca sıklık listesi: en sık 20.000 kelime, sıklık sırasıyla (satır numarası = sıra).",
        f"# kaynak: hermitdave/FrequencyWords content/2018/nl/nl_50k.txt, işlem {FW}, sha256 {girdi_sha['nl_50k.txt']}",
        f"# süzgeç: OpenTaal opentaal-wordlist işlem {OT}; wordlist.txt sha256 {girdi_sha['wordlist.txt']}; "
        f"basiswoorden-gekeurd.txt sha256 {girdi_sha['basiswoorden-gekeurd.txt']}",
        "# işlem: OpenTaal ile süzüldü, çekimli biçimler lemmaya katlandı (scripts/siklik-uret.py), sayılar çıkarıldı, ilk 20.000 alındı",
        f"# üretim tarihi: {datetime.now(timezone.utc).date().isoformat()}",
        "# lisans: CC BY-SA 4.0 (bkz. LISANS.md)",
    ]
    os.makedirs(cikti, exist_ok=True)
    with open(os.path.join(cikti, "nl-siklik.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(baslik + liste) + "\n")

    rng = random.Random(2026)
    for a, b in BANTLAR:
        dilim = liste[a - 1:b]
        ornek = sorted(rng.sample(dilim, 50), key=dilim.index)
        print(f"\n[{a}-{b}] " + " ".join(ornek))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    girdiler = [a.split("=", 1)[1] for a in sys.argv[1:] if a.startswith("--girdi=")]
    if len(args) != 1 or len(girdiler) > 1:
        sys.exit("kullanım: python3 -I scripts/siklik-uret.py <çıktı klasörü> [--katlamalar] [--girdi=<klasör>]")
    uret(args[0], "--katlamalar" in sys.argv, girdiler[0] if girdiler else None)
