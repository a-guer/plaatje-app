#!/usr/bin/env python3
"""ZIP ve DEFLATE test örneklerini üretir (Tests/Ornekler).

Kullanım: python3 -I scripts/test-ornekleri.py Tests/Ornekler

Yalnız standart kütüphane; belirlenimci: date_time=(2026,12,11,0,0,0), random.Random(7).
Ürettiği her dosyanın sha256'sı <hedef>/OZET.txt'ye yazılır; iki koşu aynı OZET.txt'yi verir.

inflate/: zlib'in ham (wbits=-15) akışları ve beklenen açık çıktıları.
zip/:     ZipArsivi testlerinin arşivleri; bozuk olanlar zipfile çıktısından elle işlenir.
epub/:    EpubOkuyucu testlerinin kitapları (Görev 8); rastgelelik kullanmaz.
"""
import hashlib
import io
import os
import random
import struct
import sys
import zipfile
import zlib

TARIH = (2026, 12, 11, 0, 0, 0)
RNG = random.Random(7)
SOZCUKLER = ("de het een en van ik je dat niet is op te zijn met voor maar ook als dan "
             "fiets huis boek kat hond school brood water regen bord krijt tafel stoel "
             "vrolijk langzaam morgen gisteren altijd soms graag lopen fietsen lezen "
             "schrijven tekenen vergelijking oplossing winkel markt kaas appel trein").split()
URETILEN = {}


def yaz(kok, goreli, veri):
    yol = os.path.join(kok, goreli)
    os.makedirs(os.path.dirname(yol), exist_ok=True)
    with open(yol, "wb") as f:
        f.write(veri)
    URETILEN[goreli] = hashlib.sha256(veri).hexdigest()


def ham_akis(veri, seviye, strateji=zlib.Z_DEFAULT_STRATEGY):
    c = zlib.compressobj(seviye, zlib.DEFLATED, -15, 9, strateji)
    return c.compress(veri) + c.flush()


def ac(akis):
    d = zlib.decompressobj(-15)
    return d.decompress(akis) + d.flush()


def ilk_btype(akis):
    return (akis[0] >> 1) & 0b11


def sozcuk_dizisi(uzunluk):
    parcalar, n = [], 0
    while n < uzunluk:
        s = RNG.choice(SOZCUKLER)
        if RNG.random() < 0.08:
            s = s.capitalize() + "."
        parcalar.append(s)
        n += len(s) + 1
    return " ".join(parcalar).encode()[:uzunluk]


# ---- inflate/ ----

def inflate_ornekleri(kok):
    # Seviye 0: 70 KB metin, iki depolanmış blok (bir blok en çok 65.535 bayt).
    duz = sozcuk_dizisi(70_000)
    # Sabit Huffman: tekrarlı kısa metin, uzunluk/mesafe kodları da çıkar.
    kisa = (b"Het regent. Ayse pakt het krijt en schrijft op het bord. " * 40) + sozcuk_dizisi(2_000)
    # Dinamik, uzak mesafe: 32.000 baytlık parça yinelenir (zlib'in en uzak mesafesi 32.506);
    # toplam 120 KB.
    parca = sozcuk_dizisi(32_000)
    uzun = (parca * 4)[:120 * 1024]

    for ad, veri, akis, btype in (
        ("depolanmis", duz, ham_akis(duz, 0), 0b00),
        ("sabit", kisa, ham_akis(kisa, 9, zlib.Z_FIXED), 0b01),
        ("dinamik", uzun, ham_akis(uzun, 9), 0b10),
    ):
        assert ilk_btype(akis) == btype, f"{ad}: BTYPE {ilk_btype(akis):02b}, beklenen {btype:02b}"
        assert ac(akis) == veri, ad
        yaz(kok, f"inflate/{ad}.bin", akis)
        yaz(kok, f"inflate/{ad}.txt", veri)

    # Seviyeler 0, 1, 6, 9: boş, çok tekrarlı, rastgele (ham baytlar).
    kaynaklar = {
        "bos": b"",
        "tekrar": b"Plaatje " * 8_000 + b"a" * 30_000,
        "rastgele": RNG.randbytes(40_000),
        # Çarpık dağılımlı harfler: dinamik blokta 15 bite varan uzun kodlar.
        "harfler": bytes(RNG.choices(range(97, 123), weights=[2 ** -i for i in range(26)],
                                     k=40_000)),
    }
    for ad, veri in kaynaklar.items():
        yaz(kok, f"inflate/{ad}.ham", veri)
        for seviye in (0, 1, 6, 9):
            akis = ham_akis(veri, seviye)
            assert ac(akis) == veri, (ad, seviye)
            yaz(kok, f"inflate/{ad}-{seviye}.bin", akis)

    # Bomba: 20 MB sıfır, seviye 9.
    bomba = ham_akis(bytes(20 << 20), 9)
    assert len(bomba) < 64 << 10
    yaz(kok, "inflate/bomba.bin", bomba)


# ---- zip/ yardımcıları ----

def bilgi(ad, yontem):
    z = zipfile.ZipInfo(ad, date_time=TARIH)
    z.compress_type = yontem
    z.create_system = 3
    z.external_attr = 0o644 << 16
    return z


A_TXT = None


def a_txt():
    global A_TXT
    if A_TXT is None:
        A_TXT = sozcuk_dizisi(1000)
        assert len(A_TXT) == 1000
    return A_TXT


def basit_zip():
    # Arşiv yorumu 1000 bayt. (Yorumdaki sahte EOCD durumu Swift testinde kurulur:
    # zipfile'ın kendisi yorumdaki imzaya aldanır.)
    yorum = b"Plaatje test arsivi. ".ljust(1000, b"-")
    b = io.BytesIO()
    with zipfile.ZipFile(b, "w") as z:
        z.writestr(bilgi("mimetype", zipfile.ZIP_STORED), b"application/epub+zip")
        z.writestr(bilgi("a.txt", zipfile.ZIP_DEFLATED), a_txt())
        z.comment = yorum
    return b.getvalue()


class AkisYazici(io.RawIOBase):
    """Arama yapılamayan akış: zipfile veri tanımlayıcısı yazar."""

    def __init__(self):
        super().__init__()
        self.b = bytearray()

    def writable(self):
        return True

    def seekable(self):
        return False

    def write(self, b):
        self.b += b
        return len(b)


def tanimlayici_zip():
    akis = AkisYazici()
    with zipfile.ZipFile(akis, "w") as z:
        z.writestr(bilgi("mimetype", zipfile.ZIP_STORED), b"application/epub+zip")
        z.writestr(bilgi("a.txt", zipfile.ZIP_DEFLATED), a_txt())
    return bytes(akis.b)


def coz(veri):
    """Basit (ZIP64'süz, tanımlayıcısız) arşivi kayıtlara ayırır."""
    e = veri.rindex(b"PK\x05\x06")
    (_, _, _, _, sayi, cd_boyut, cd_ofset, yorum_n) = struct.unpack_from("<IHHHHIIH", veri, e)
    return coz_merkez(veri, cd_ofset, sayi)[0], veri[e + 22:e + 22 + yorum_n]


def coz_merkez(veri, cd_ofset, sayi):
    kayitlar, p = [], cd_ofset
    for _ in range(sayi):
        m = list(struct.unpack_from("<IHHHHHHIIIHHHHHII", veri, p))
        n, x, k = m[10], m[11], m[12]
        ad = veri[p + 46:p + 46 + n]
        mek = veri[p + 46 + n:p + 46 + n + x]
        myorum = veri[p + 46 + n + x:p + 46 + n + x + k]
        p += 46 + n + x + k
        lo = m[16]
        y = list(struct.unpack_from("<IHHHHHIIIHH", veri, lo))
        yek = veri[lo + 30 + y[9]:lo + 30 + y[9] + y[10]]
        bas = lo + 30 + y[9] + y[10]
        kayitlar.append({"m": m, "ad": ad, "mek": mek, "myorum": myorum,
                         "y": y, "yek": yek, "veri": veri[bas:bas + y[7]]})
    return kayitlar, p


def diz(kayitlar, yorum, merkez_sonrasi=b""):
    """Kayıtları yeniden yazar; ofsetleri ve uzunlukları yeniden hesaplar.
    Bir kaydın "ofset" anahtarı varsa merkezdeki yerel başlık ofseti o olur."""
    govde, merkez = bytearray(), bytearray()
    for k in kayitlar:
        ofset = len(govde)
        y = list(k["y"])
        y[9], y[10] = len(k["ad"]), len(k["yek"])
        govde += struct.pack("<IHHHHHIIIHH", *y) + k["ad"] + k["yek"] + k["veri"]
        m = list(k["m"])
        m[10], m[11], m[12] = len(k["ad"]), len(k["mek"]), len(k["myorum"])
        m[16] = k.get("ofset", ofset)
        merkez += struct.pack("<IHHHHHHIIIHHHHHII", *m) + k["ad"] + k["mek"] + k["myorum"]
    eocd = struct.pack("<IHHHHIIH", 0x06054B50, 0, 0, len(kayitlar), len(kayitlar),
                       len(merkez), len(govde), len(yorum))
    return bytes(govde + merkez + merkez_sonrasi + eocd + yorum)


def kayit(kayitlar, ad):
    return next(k for k in kayitlar if k["ad"] == ad.encode())


def zip_acilir(veri):
    with zipfile.ZipFile(io.BytesIO(veri)) as z:
        assert z.testzip() is None
        return {i.filename: z.read(i) for i in z.infolist()}


def zip64_zip(basit):
    """basit.zip'ten gerçek ZIP64: a.txt'nin merkez boyutları 0xFFFFFFFF + 0x0001 ek alanı;
    merkez dizinden sonra ZIP64 EOCD ve bulucusu; EOCD alanları 0xFFFF/0xFFFFFFFF."""
    kayitlar, yorum = coz(basit)
    a = kayit(kayitlar, "a.txt")
    m = a["m"]
    acik, sikisik = m[9], m[8]
    m[8] = m[9] = 0xFFFFFFFF
    m[2] = max(m[2], 45)                       # açmak için gereken sürüm 4.5
    a["mek"] = struct.pack("<HHQQ", 0x0001, 16, acik, sikisik) + a["mek"]
    taslak = diz(kayitlar, b"")                # merkez dizin ofseti ve boyutu için
    e = taslak.rindex(b"PK\x05\x06")
    _, _, _, _, sayi, cd_boyut, cd_ofset, _ = struct.unpack_from("<IHHHHIIH", taslak, e)
    zip64_ofset = cd_ofset + cd_boyut
    kayit64 = struct.pack("<IQHHIIQQQQ", 0x06064B50, 44, 45, 45, 0, 0,
                          sayi, sayi, cd_boyut, cd_ofset)
    bulucu = struct.pack("<IIQI", 0x07064B50, 0, zip64_ofset, 1)
    eocd = struct.pack("<IHHHHIIH", 0x06054B50, 0, 0, 0xFFFF, 0xFFFF,
                       0xFFFFFFFF, 0xFFFFFFFF, len(yorum))
    veri = taslak[:e] + kayit64 + bulucu + eocd + yorum

    # Geçerli ZIP64 mü? EOCD'nin hiçbir alanı kullanılamaz; zipfile ancak ZIP64 kaydını
    # ve merkezdeki 0x0001 ek alanını okuyarak açabilir.
    with zipfile.ZipFile(io.BytesIO(veri)) as z:
        assert z.testzip() is None
        ai = z.getinfo("a.txt")
        assert (ai.file_size, ai.compress_size) == (acik, sikisik)
        assert z.read("a.txt") == a_txt()
        assert z.read("mimetype") == b"application/epub+zip"
        assert z.comment == yorum
    # Ham alanlar: merkezde a.txt'nin boyutları 0xFFFFFFFF, EOCD'den hemen önce bulucu.
    k2, _ = coz_merkez(veri, cd_ofset, sayi)
    assert kayit(k2, "a.txt")["m"][8:10] == [0xFFFFFFFF, 0xFFFFFFFF]
    son = veri.rindex(b"PK\x05\x06")
    assert struct.unpack_from("<I", veri, son - 20)[0] == 0x07064B50
    assert struct.unpack_from("<HHIIH", veri, son + 8)[:4] == (0xFFFF, 0xFFFF, 0xFFFFFFFF, 0xFFFFFFFF)
    return veri


def zip_ornekleri(kok):
    basit = basit_zip()
    assert zip_acilir(basit) == {"mimetype": b"application/epub+zip", "a.txt": a_txt()}
    assert len(zipfile.ZipFile(io.BytesIO(basit)).comment) == 1000
    yaz(kok, "zip/basit.zip", basit)
    yaz(kok, "zip/a.txt", a_txt())

    tanim = tanimlayici_zip()
    with zipfile.ZipFile(io.BytesIO(tanim)) as z:
        assert all(i.flag_bits & 0x08 for i in z.infolist()), "veri tanımlayıcı bayrağı yok"
    assert zip_acilir(tanim) == {"mimetype": b"application/epub+zip", "a.txt": a_txt()}
    yaz(kok, "zip/tanimlayici.zip", tanim)

    # Yerel ek alan merkezdekinden 8 bayt uzun (kimlik 0xCAFE, 4 bayt veri).
    kayitlar, yorum = coz(basit)
    kayit(kayitlar, "a.txt")["yek"] += struct.pack("<HH", 0xCAFE, 4) + b"\x01\x02\x03\x04"
    ekalan = diz(kayitlar, b"")
    assert zip_acilir(ekalan)["a.txt"] == a_txt()
    yaz(kok, "zip/ekalan.zip", ekalan)

    # Şifre bayrağı (bit 0) a.txt'nin yerel ve merkez başlığında açık.
    kayitlar, _ = coz(basit)
    a = kayit(kayitlar, "a.txt")
    a["m"][3] |= 1
    a["y"][2] |= 1
    yaz(kok, "zip/sifreli.zip", diz(kayitlar, b""))

    # Yöntem 12 (bzip2) a.txt'de, yerel ve merkezde.
    kayitlar, _ = coz(basit)
    a = kayit(kayitlar, "a.txt")
    a["m"][4] = 12
    a["y"][3] = 12
    yaz(kok, "zip/yontem12.zip", diz(kayitlar, b""))

    # a.txt'nin merkez CRC'si bozuk.
    kayitlar, _ = coz(basit)
    kayit(kayitlar, "a.txt")["m"][7] ^= 0xFFFFFFFF
    yaz(kok, "zip/crc.zip", diz(kayitlar, b""))

    yaz(kok, "zip/zip64.zip", zip64_zip(basit))

    # a.txt'nin yerel başlık ofseti dosyanın ötesinde.
    kayitlar, _ = coz(basit)
    kayit(kayitlar, "a.txt")["ofset"] = 1_000_000
    tasar = diz(kayitlar, b"")
    assert len(tasar) < 1_000_000
    yaz(kok, "zip/ofset-tasar.zip", tasar)

    # a.txt'nin merkezdeki sıkışık boyutu dosyanın sonunu aşıyor.
    kayitlar, _ = coz(basit)
    a = kayit(kayitlar, "a.txt")
    gercek = diz(kayitlar, b"")
    a["m"][8] = len(gercek)
    yaz(kok, "zip/boyut-tasar.zip", diz(kayitlar, b""))

    yaz(kok, "zip/metin.zip", "Dit is gewoon tekst, geen ZIP-archief.\n".encode())


# ---- epub/ ----

# Örnek metinlerden (OrnekVeri) cümleler; her bölüm ≥ 60 sözcük.
MAANDAG = [
    "Op maandagochtend fietst Ayşe naar school. Het regent hard, maar haar gele regenjas houdt haar droog.",
    "In de klas staat een vergelijking op het bord. De leraar houdt een stuk krijt omhoog. „Wie durft?” vraagt hij.",
    "Ayşe staat op, pakt het krijt en lost de vergelijking in drie stappen op. De kat van de school kijkt verbaasd toe.",
    "Na de les belt ze haar moeder op. „Ik heb hem opgelost!” roept ze.",
]
THUIS = [
    "Thuis zet haar moeder brood en thee op de tafel. Ayşe pakt een potlood en een boek, want morgen is er weer een toets.",
    "Maar ’s avonds voelt ze zich een beetje ziek. Ze kijkt door het raam naar de regen en denkt aan de kat van school.",
    "Zaterdag blijft het grijs en koud, met af en toe een bui. Zondag schijnt de zon en wordt het iets warmer.",
]
BRUG = [
    "Sinds de nieuwe brug over het kanaal open is, gaan steeds meer kinderen met de fiets naar school.",
    "De route is nu veel veiliger. „Vroeger bracht ik mijn zoon met de auto,” vertelt een moeder.",
    "„Nu pakt hij elke ochtend zelf zijn fiets. Van ons huis naar school is het maar tien minuten.”",
    "Pak een potlood en schrijf de vergelijking op het bord. Zo ontdek je stap voor stap de oplossing.",
]
ARTS = [
    "„Goedemorgen. Wat kan ik voor u doen?” „Ik ben al drie dagen ziek. Ik heb koorts en mijn hoofd doet pijn.”",
    "„Gaat u maar even op de tafel liggen, dan luister ik naar uw longen.” „Moet ik naar het ziekenhuis?”",
    "„Nee, dat is niet nodig. Drink veel water en blijf een paar dagen thuis. Wordt het niet beter, bel me dan op.”",
]
PANNEN = [
    "Pannenkoeken zijn een feestelijk ontbijt, maar ook lekker als avondeten. Leg eerst alles op de tafel.",
    "Meng de bloem met de melk en twee eieren tot een glad beslag. Laat het beslag tien minuten rusten.",
    "Bak de pannenkoeken in een hete pan met een beetje boter. Eet ze met stroop, suiker of een snee brood erbij.",
    "Volgende week donderdag is er een ouderavond. De leraar vertelt dan hoe het gaat met uw kind in de klas.",
]


def sozcuk(paragraflar):
    return sum(len(p.split()) for p in paragraflar)


for _p in (MAANDAG, THUIS, BRUG, ARTS, PANNEN):
    assert sozcuk(_p) >= 60, _p


def xhtml(govde, baslik="", bildirim='<?xml version="1.0" encoding="utf-8"?>\n'):
    return (bildirim + '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">\n'
            f"<head><title>{baslik}</title></head>\n<body>\n{govde}\n</body>\n</html>\n")


def paragraf(ps):
    return "\n".join(f"<p>{p}</p>" for p in ps)


CONTAINER = ('<?xml version="1.0" encoding="UTF-8"?>\n'
             '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">\n'
             '  <rootfiles>\n'
             '    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>\n'
             '  </rootfiles>\n</container>\n')


def epub_zip(kayitlar, yontem=zipfile.ZIP_DEFLATED, yazici=None):
    """`kayitlar`: (ad, içerik) sırası; mimetype her zaman ilk ve depolanmış."""
    hedef = yazici if yazici is not None else io.BytesIO()
    with zipfile.ZipFile(hedef, "w") as z:
        z.writestr(bilgi("mimetype", zipfile.ZIP_STORED), b"application/epub+zip")
        for ad, icerik in kayitlar:
            veri = icerik.encode("utf-8") if isinstance(icerik, str) else icerik
            z.writestr(bilgi(ad, yontem), veri)
    return bytes(hedef.b) if yazici is not None else hedef.getvalue()


def basit3_kayitlari():
    opf = """<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="kimlik">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="kimlik">urn:uuid:7d3f1c2a-0008-4000-8000-000000000008</dc:identifier>
    <dc:title>Ayşes week</dc:title>
    <dc:language>nl</dc:language>
  </metadata>
  <manifest>
    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
    <item id="kapak" href="Text/kapak.xhtml" media-type="application/xhtml+xml"/>
    <item id="h1" href="Text/h1.xhtml" media-type="application/xhtml+xml"/>
    <item id="h2" href="Text/h2.xhtml" media-type="application/xhtml+xml"/>
    <item id="stijl" href="Styles/stijl.css" media-type="text/css"/>
  </manifest>
  <spine>
    <itemref idref="kapak"/>
    <itemref idref="h1"/>
    <itemref idref="h2"/>
  </spine>
</package>
"""
    nav = xhtml("""<nav epub:type="toc" id="toc">
  <h1>Inhoudsopgave</h1>
  <ol>
    <li><a href="Text/h1.xhtml">Maandag</a></li>
    <li><a href="Text/h2.xhtml#start">Thuis</a></li>
  </ol>
</nav>
<nav epub:type="landmarks">
  <ol><li><a epub:type="cover" href="Text/kapak.xhtml">Omslag</a></li></ol>
</nav>""", "Inhoudsopgave")
    return [
        ("META-INF/container.xml", CONTAINER),
        ("OEBPS/content.opf", opf),
        ("OEBPS/nav.xhtml", nav),
        ("OEBPS/Text/kapak.xhtml", xhtml("<h1>Ayşes week</h1>", "Omslag")),
        ("OEBPS/Text/h1.xhtml", xhtml("<h1>Hoofdstuk 1</h1>\n" + paragraf(MAANDAG), "Maandag")),
        ("OEBPS/Text/h2.xhtml", xhtml('<h2 id="start">Hoofdstuk 2</h2>\n' + paragraf(THUIS), "Thuis")),
        ("OEBPS/Styles/stijl.css", "p { margin: 0; }\n"),
    ]


def encryption(uri):
    return ('<?xml version="1.0" encoding="UTF-8"?>\n'
            '<encryption xmlns="urn:oasis:names:tc:opendocument:xmlns:container"\n'
            '            xmlns:enc="http://www.w3.org/2001/04/xmlenc#">\n'
            '  <enc:EncryptedData>\n'
            '    <enc:EncryptionMethod Algorithm="http://www.idpf.org/2008/embedding"/>\n'
            f'    <enc:CipherData><enc:CipherReference URI="{uri}"/></enc:CipherData>\n'
            '  </enc:EncryptedData>\n</encryption>\n')


def epub2_kayitlari():
    opf = """<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0" unique-identifier="kimlik">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:opf="http://www.idpf.org/2007/opf">
    <dc:title>De nieuwe brug</dc:title>
    <dc:identifier id="kimlik">plaatje-epub2</dc:identifier>
  </metadata>
  <manifest>
    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
    <item id="een" href="Text/hoofdstuk%201.xhtml" media-type="application/xhtml+xml"/>
    <item id="twee" href="Text/hoofdstuk%202.xhtml" media-type="application/xhtml+xml"/>
    <item id="noten" href="Text/noten.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
  <spine toc="ncx">
    <itemref idref="een"/>
    <itemref idref="twee"/>
    <itemref idref="noten" linear="no"/>
  </spine>
</package>
"""
    ncx = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE ncx PUBLIC "-//NISO//DTD ncx 2005-1//EN" "http://www.daisy.org/z3986/2005/ncx-2005-1.dtd">
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <head><meta name="dtb:uid" content="plaatje-epub2"/></head>
  <docTitle><text>De nieuwe brug</text></docTitle>
  <navMap>
    <navPoint id="np1" playOrder="1">
      <navLabel><text>Een</text></navLabel>
      <content src="Text/hoofdstuk%201.xhtml"/>
    </navPoint>
    <navPoint id="np2" playOrder="2">
      <navLabel><text>Twee</text></navLabel>
      <content src="Text/hoofdstuk%202.xhtml#begin"/>
    </navPoint>
  </navMap>
</ncx>
"""
    dt = ('<?xml version="1.0" encoding="utf-8"?>\n<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.1//EN" '
          '"http://www.w3.org/TR/xhtml11/DTD/xhtml11.dtd">\n')
    een = ["&eacute;&eacute;n&nbsp;brug, " + BRUG[0]] + BRUG[1:]
    twee = [ARTS[0], "Het&nbsp;is &eacute;&eacute;n afspraak. " + ARTS[1], ARTS[2]]
    return [
        ("META-INF/container.xml", CONTAINER),
        ("OEBPS/content.opf", opf),
        ("OEBPS/toc.ncx", ncx),
        ("OEBPS/Text/hoofdstuk 1.xhtml", xhtml("<h1>Hoofdstuk 1</h1>\n" + paragraf(een), "1", dt)),
        ("OEBPS/Text/hoofdstuk 2.xhtml", xhtml('<h1 id="begin">Hoofdstuk 2</h1>\n' + paragraf(twee), "2", dt)),
        ("OEBPS/Text/noten.xhtml", xhtml("<h1>Noten</h1>\n<p>Noten bij de tekst.</p>", "Noten", dt)),
    ]


def tuhaf_epub():
    opf = """<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Tuhaf</dc:title></metadata>
  <manifest>
    <item id="a" href="a.html" media-type="text/html"/>
    <item id="b" href="B.XHTML" media-type="application/xhtml+xml"/>
    <item id="c" href="c.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
</package>
"""
    # Windows-1252: é (0xE9), ’ (0x92), „ (0x84) ve ” (0x94). Son <p> kapanmıyor.
    a_govde = ("<h2>Begin</h2>\n<p>Het café op de hoek is open. " + PANNEN[0] + "\n<p>" + PANNEN[1]
               + "\n<p>" + PANNEN[2])
    a = xhtml(a_govde, "a", '<?xml version="1.0" encoding="windows-1252"?>\n').encode("cp1252")
    assert b"\xe9" in a
    b = xhtml(paragraf(BRUG), "b")
    c = xhtml(paragraf(ARTS), "c")
    veri = epub_zip([("boek.opf", opf), ("a.html", a), ("B.XHTML", b), ("c.xhtml", c)],
                    yazici=AkisYazici())
    with zipfile.ZipFile(io.BytesIO(veri)) as z:
        assert all(i.flag_bits & 0x08 for i in z.infolist()), "veri tanımlayıcı bayrağı yok"
    return merkez_crc_boz(veri, b"c.xhtml")


def merkez_crc_boz(veri, ad):
    """Merkez dizinde `ad` kaydının CRC'sini ters çevirir (yerinde; uzunluklar değişmez)."""
    e = veri.rindex(b"PK\x05\x06")
    _, _, _, _, sayi, _, cd_ofset, _ = struct.unpack_from("<IHHHHIIH", veri, e)
    b = bytearray(veri)
    p = cd_ofset
    for _ in range(sayi):
        n, x, k = struct.unpack_from("<HHH", b, p + 28)
        if bytes(b[p + 46:p + 46 + n]) == ad:
            crc = struct.unpack_from("<I", b, p + 16)[0]
            struct.pack_into("<I", b, p + 16, crc ^ 0xFFFFFFFF)
            return bytes(b)
        p += 46 + n + x + k
    raise AssertionError(ad)


def resimli_kayitlari():
    opf = """<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Plaatjes</dc:title></metadata>
  <manifest>
    <item id="p" href="plaat.xhtml" media-type="application/xhtml+xml"/>
    <item id="i" href="plaat.png" media-type="image/png"/>
  </manifest>
  <spine><itemref idref="p"/></spine>
</package>
"""
    return [
        ("META-INF/container.xml", CONTAINER),
        ("OEBPS/content.opf", opf),
        ("OEBPS/plaat.xhtml", xhtml('<div><img src="plaat.png" alt=""/></div>', "Plaat")),
        ("OEBPS/plaat.png", b"\x89PNG\r\n\x1a\n"),
    ]


def epub_ornekleri(kok):
    basit3 = epub_zip(basit3_kayitlari())
    with zipfile.ZipFile(io.BytesIO(basit3)) as z:
        assert z.testzip() is None
        ilk = z.infolist()[0]
        assert ilk.filename == "mimetype" and ilk.compress_type == zipfile.ZIP_STORED
        assert z.getinfo("OEBPS/Text/h1.xhtml").compress_type == zipfile.ZIP_DEFLATED
    yaz(kok, "epub/basit3.epub", basit3)

    epub2 = epub_zip(epub2_kayitlari(), yontem=zipfile.ZIP_STORED)
    with zipfile.ZipFile(io.BytesIO(epub2)) as z:
        assert all(i.compress_type == zipfile.ZIP_STORED for i in z.infolist())
        assert "OEBPS/Text/hoofdstuk 1.xhtml" in z.namelist()
    yaz(kok, "epub/epub2.epub", epub2)

    tuhaf = tuhaf_epub()
    with zipfile.ZipFile(io.BytesIO(tuhaf)) as z:
        assert "META-INF/container.xml" not in z.namelist()
        assert z.testzip() == "c.xhtml"
    yaz(kok, "epub/tuhaf.epub", tuhaf)

    yaz(kok, "epub/drm.epub", epub_zip(basit3_kayitlari()
                                       + [("META-INF/encryption.xml", encryption("OEBPS/Text/h1.xhtml"))]))
    yaz(kok, "epub/font.epub", epub_zip(basit3_kayitlari()
                                        + [("OEBPS/Fonts/x.otf", b"OTTO" + bytes(60)),
                                           ("META-INF/encryption.xml", encryption("OEBPS/Fonts/x.otf"))]))
    yaz(kok, "epub/resimli.epub", epub_zip(resimli_kayitlari()))
    yaz(kok, "epub/zipdegil.epub", "Dit is geen e-boek, alleen platte tekst.\n".encode())


def main():
    if len(sys.argv) != 2:
        sys.exit("Kullanım: python3 -I scripts/test-ornekleri.py Tests/Ornekler")
    kok = sys.argv[1]
    inflate_ornekleri(kok)
    zip_ornekleri(kok)
    epub_ornekleri(kok)
    satirlar = [f"{URETILEN[g]}  {g}\n" for g in sorted(URETILEN)]
    with open(os.path.join(kok, "OZET.txt"), "w", encoding="utf-8") as f:
        f.writelines(satirlar)
    print(f"{len(URETILEN)} dosya yazıldı -> {kok}")


if __name__ == "__main__":
    main()
