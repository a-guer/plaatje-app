#if os(macOS)
import Foundation
import Testing
import PlaatjeCore
@testable import Plaatje

@Suite struct KapakSecimiTests {
    private let tarih = Date(timeIntervalSince1970: 1_800_000_000)

    private func kayit(_ lemma: String, tur: SozcukTuru = .isim, cizimler: [String]) -> KelimeKaydi {
        KelimeKaydi(id: KelimeAnahtari(lemma: lemma, anlamNo: 1), tur: tur,
                    cizimler: cizimler.map { CizimKaydi(dosya: $0, teknik: "t", sahne: "s", tarih: tarih) },
                    eklenme: tarih)
    }

    private func s(_ i: Int, _ lemma: String, _ tur: SozcukTuru = .isim) -> SozcukCozumu {
        SozcukCozumu(i: i, lemma: lemma, tur: tur, artikel: nil, anlamNo: 1, bagli: nil)
    }

    // Sözcük sırası: Het0 regent1 Tim2 pakt3 zijn4 fiets5 en6 zijn7 regenjas8 bij9 het10 raam11 en12 de13 fiets14 bel15
    private let sayfa = "Het regent. Tim pakt zijn fiets en zijn regenjas bij het raam en de fiets bel."

    @Test func ilkUcCizimliKelimeSiraylaGelir() {
        let cozum = SayfaCozumu(sozcukler: [
            s(0, "het", .islev), s(1, "regenen", .fiil), s(2, "tim", .ozelAd),
            s(5, "fiets"), s(8, "regenjas"), s(11, "raam"), s(14, "fiets"), s(15, "bel"),
        ])
        let kelimeler = [
            "het": kayit("het", tur: .islev, cizimler: ["resimler/het-1-1.svg"]),
            "regenen": kayit("regenen", tur: .fiil, cizimler: []),
            "tim": kayit("tim", tur: .ozelAd, cizimler: ["resimler/tim-1-1.svg"]),
            "fiets": kayit("fiets", cizimler: ["resimler/fiets-1-1.svg", "resimler/fiets-1-2.svg"]),
            "regenjas": kayit("regenjas", cizimler: ["resimler/regenjas-1-1.svg"]),
            "raam": kayit("raam", cizimler: ["resimler/raam-1-1.svg"]),
            "bel": kayit("bel", cizimler: ["resimler/bel-1-1.svg"]),
        ].reduce(into: [KelimeAnahtari: KelimeKaydi]()) { $0[$1.value.id] = $1.value }

        let kapak = kapakResimleri(belirtecler: belirtecle(sayfa), cozum: cozum, kelimeler: kelimeler)
        // İşlev sözcüğü ve özel ad atlanır, resimsiz fiil atlanır, en güncel çizim seçilir,
        // tekrar eden kelime bir kez sayılır, dördüncü resim alınmaz.
        #expect(kapak == ["resimler/fiets-1-2.svg", "resimler/regenjas-1-1.svg", "resimler/raam-1-1.svg"])
    }

    @Test func cozumYoksaKapakBos() {
        #expect(kapakResimleri(belirtecler: belirtecle(sayfa), cozum: nil, kelimeler: [:]).isEmpty)
    }

    @Test func azResimVarsaOlanlarGelir() {
        let cozum = SayfaCozumu(sozcukler: [s(5, "fiets")])
        let k = kayit("fiets", cizimler: ["resimler/fiets-1-1.svg"])
        #expect(kapakResimleri(belirtecler: belirtecle(sayfa), cozum: cozum, kelimeler: [k.id: k])
                == ["resimler/fiets-1-1.svg"])
    }

    @Test func ilkSayfaCozumuOkunur() throws {
        let cozum = SayfaCozumu(sozcukler: [s(5, "fiets")])
        let veri = try JSONEncoder().encode(cozum)
        #expect(sayfaCozumu(veri) == cozum)
        #expect(sayfaCozumu(nil) == nil)
        #expect(sayfaCozumu(Data("{".utf8)) == nil)
    }
}

@Suite struct DosyaMetniTests {
    @Test func utf8() {
        #expect(dosyaMetni(Data("Één café".utf8)) == "Één café")
    }

    @Test func utf8BOMAtilir() {
        #expect(dosyaMetni(Data([0xEF, 0xBB, 0xBF]) + Data("Hallo".utf8)) == "Hallo")
    }

    @Test func utf16BOM() {
        var veri = Data([0xFF, 0xFE])
        for b in "Hé".utf16 { veri.append(UInt8(b & 0xFF)); veri.append(UInt8(b >> 8)) }
        #expect(dosyaMetni(veri) == "Hé")
    }

    @Test func windows1252Yedegi() {
        // "café €" Windows-1252 ile: é = E9, € = 80 (UTF-8 olarak geçersiz).
        #expect(dosyaMetni(Data([0x63, 0x61, 0x66, 0xE9, 0x20, 0x80])) == "café €")
    }

    @Test func latin1SonYedek() {
        // 0x81 Windows-1252'de tanımsız; Latin-1 her baytı kabul eder.
        let m = dosyaMetni(Data([0x61, 0x81, 0xE9]))
        #expect(m?.hasPrefix("a") == true)
        #expect(m?.hasSuffix("é") == true)
    }

    @Test func ikiliDosyaReddedilir() {
        #expect(dosyaMetni(Data([0x89, 0x50, 0x4E, 0x47, 0x00, 0x00])) == nil)
        #expect(dosyaMetni(Data()) == nil)
    }

    @Test func uzantilar() {
        #expect(DosyaBirakma.kabulEdilir(URL(fileURLWithPath: "/a/Brief.TXT")))
        #expect(DosyaBirakma.kabulEdilir(URL(fileURLWithPath: "/a/notlar.md")))
        #expect(DosyaBirakma.kabulEdilir(URL(fileURLWithPath: "/a/notlar.markdown")))
        #expect(!DosyaBirakma.kabulEdilir(URL(fileURLWithPath: "/a/resim.png")))
        #expect(!DosyaBirakma.kabulEdilir(URL(string: "https://example.com/a.txt")!))
        #expect(DosyaBirakma.markdownMu(URL(fileURLWithPath: "/a/x.md")))
        #expect(!DosyaBirakma.markdownMu(URL(fileURLWithPath: "/a/x.txt")))
    }

    /// E-kitap kabul edilir ve düz metin yolundan ayrılır (R4-3); web adresi e-kitap sayılmaz.
    @Test func epubKabulEdilir() {
        let kitap = URL(fileURLWithPath: "/a/b.EPUB")
        #expect(DosyaBirakma.kabulEdilir(kitap))
        #expect(DosyaBirakma.epubMu(kitap))
        #expect(!DosyaBirakma.epubMu(URL(fileURLWithPath: "/a/b.txt")))
        #expect(!DosyaBirakma.markdownMu(kitap))
        #expect(!DosyaBirakma.epubMu(URL(string: "https://example.com/kitap.epub")!))
        #expect(!DosyaBirakma.kabulEdilir(URL(fileURLWithPath: "/a/b.pdf")))
    }

    /// Safari'den sürüklenen bağlantı dosya değildir: bağlantı olarak eklenir; dosya adresi bağlantı sayılmaz.
    @Test func httpBirakmaBaglantidir() {
        let web = URL(string: "https://nos.nl/a")!
        #expect(DosyaBirakma.kabulEdilir(web) == false)
        #expect(DosyaBirakma.webBaglantisi(web) == web)
        #expect(DosyaBirakma.webBaglantisi(URL(string: "http://nos.nl/artikel/2563412")!)
                == URL(string: "http://nos.nl/artikel/2563412")!)
        // .txt ile biten web adresi de dosya değil, bağlantıdır.
        #expect(DosyaBirakma.webBaglantisi(URL(string: "https://example.com/a.txt")!)
                == URL(string: "https://example.com/a.txt")!)
        #expect(DosyaBirakma.webBaglantisi(URL(fileURLWithPath: "/a/Brief.txt")) == nil)
        #expect(DosyaBirakma.webBaglantisi(URL(string: "file:///a/b.html")!) == nil)
        #expect(DosyaBirakma.webBaglantisi(URL(string: "javascript:alert(1)")!) == nil)
        #expect(DosyaBirakma.webBaglantisi(URL(string: "ftp://nos.nl/a")!) == nil)
    }

    /// Bırakılan e-kitap bellekte okunur: başlık OPF'den, bölümler `Metin`'e (R4-3); DRM ve ZIP olmayan dosya sakin
    /// bir hatadır, var olmayan dosya `.bozuk`.
    @Test func epubDosyasiOkunur() throws {
        let klasor = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Ornekler/epub")
        let tarih = Date(timeIntervalSince1970: 1_800_000_000)
        let metin = try epubDosyasiniOku(klasor.appendingPathComponent("basit3.epub"), tarih: tarih).get()
        #expect(metin.baslik == "Ayşes week")
        #expect(metin.kaynak == .epub)
        #expect(metin.eklenme == tarih)
        #expect(metin.bolumler?.map(\.baslik) == ["Maandag", "Thuis"])
        #expect(throws: EpubHatasi.korumali) { try epubDosyasiniOku(klasor.appendingPathComponent("drm.epub")).get() }
        #expect(throws: EpubHatasi.zipDegil) {
            try epubDosyasiniOku(klasor.appendingPathComponent("zipdegil.epub")).get()
        }
        #expect(throws: EpubHatasi.bozuk) { try epubDosyasiniOku(klasor.appendingPathComponent("yok.epub")).get() }
    }

    @Test func markdownSadelesir() {
        let md = "# Brief van school\n\nBeste **ouders**,\n## Datum\nDe __avond__ is om 19:00 uur."
        #expect(markdownSadelestir(md) == "Brief van school\n\nBeste ouders,\nDatum\nDe avond is om 19:00 uur.")
        // Başlık işareti olmayan # dokunulmaz.
        #expect(markdownSadelestir("#hashtag en 3 # 4") == "#hashtag en 3 # 4")
    }
}

@Suite struct KaynakSatiriTests {
    private var takvim: Calendar {
        var t = Calendar(identifier: .gregorian)
        t.timeZone = TimeZone(identifier: "UTC")!
        return t
    }

    private func tarih(_ y: Int, _ a: Int, _ g: Int) -> Date {
        takvim.date(from: DateComponents(year: y, month: a, day: g, hour: 12))!
    }

    @Test func buYilTarihYilsiz() {
        let m = Metin(baslik: "x", kaynak: .dosya, sayfalar: ["a"], eklenme: tarih(2026, 12, 9))
        #expect(kaynakSatiri(m, simdi: tarih(2026, 12, 10), takvim: takvim) == "Dosya · 9 Ara · 1 sayfa")
    }

    @Test func gecenYilTarihYilli() {
        let m = Metin(baslik: "x", kaynak: .yapistirma, sayfalar: ["a", "b", "c"], eklenme: tarih(2025, 3, 2))
        #expect(kaynakSatiri(m, simdi: tarih(2026, 12, 10), takvim: takvim)
                == "Yapıştırılan metin · 2 Mar 2025 · 3 sayfa")
    }

    /// "Kaynağı aç" yalnız web adresini açar; adressiz ya da başka şemalı kayıtta menü öğesi yok.
    @Test func kaynakAdresiYalnizWeb() {
        var m = Metin(baslik: "x", kaynak: .baglanti, sayfalar: ["a"], adres: "https://nos.nl/artikel/2563412")
        #expect(kaynakAdresi(m) == URL(string: "https://nos.nl/artikel/2563412")!)
        #expect(kaynakAdresi(m)?.host() == "nos.nl")
        m.adres = nil
        #expect(kaynakAdresi(m) == nil)
        for kotu in ["javascript:alert(1)", "file:///etc/hosts", "", "nos.nl/a"] {
            m.adres = kotu
            #expect(kaynakAdresi(m) == nil)
        }
    }

    @Test func kaynakSatiriEkitap() {
        let bolumler = [MetinBolumu(baslik: "Maandag", ilkSayfa: 0), MetinBolumu(baslik: "Thuis", ilkSayfa: 5),
                        MetinBolumu(baslik: "Het weekend", ilkSayfa: 9)]
        var m = Metin(baslik: "Ayşes week", kaynak: .epub, sayfalar: Array(repeating: "a", count: 12),
                      eklenme: tarih(2026, 12, 9), bolumler: bolumler)
        #expect(kaynakSatiri(m, simdi: tarih(2026, 12, 10), takvim: takvim) == "E-kitap · 9 Ara · 3 bölüm · 12 sayfa")
        m.bolumler = nil
        #expect(kaynakSatiri(m, simdi: tarih(2026, 12, 10), takvim: takvim) == "E-kitap · 9 Ara · 12 sayfa")
    }

    @Test func baglanti() {
        let m = Metin(baslik: "x", kaynak: .baglanti, sayfalar: ["a", "b"], eklenme: tarih(2026, 6, 1))
        #expect(kaynakSatiri(m, simdi: tarih(2026, 12, 10), takvim: takvim) == "Web bağlantısı · 1 Haz · 2 sayfa")
    }
}

@Suite struct KapakRengiTests {
    private func metin(_ ad: String, _ saniye: TimeInterval) -> Metin {
        Metin(baslik: ad, kaynak: .yapistirma, sayfalar: ["x"],
              eklenme: Date(timeIntervalSince1970: 1_800_000_000 + saniye))
    }

    @Test func eklemeEskileriBoyamaz() {
        // Kitaplık en yeniden eskiye sıralı; yeni metin başa eklenir (`metinEkle`).
        let a = metin("a", 0), b = metin("b", 10), c = metin("c", 20)
        var liste = [c, b, a]
        let once = kapakRenkSiralari(liste)
        liste.insert(metin("d", 30), at: 0)
        let sonra = kapakRenkSiralari(liste)
        for m in [a, b, c] { #expect(sonra[m.id] == once[m.id]) }
        #expect(once[a.id] == 0 && once[b.id] == 1 && once[c.id] == 2)
    }

    @Test func komsularFarkliRenk() {
        let liste = (0..<9).reversed().map { metin("m\($0)", TimeInterval($0)) }
        let siralar = kapakRenkSiralari(liste)
        for (ust, alt) in zip(liste, liste.dropFirst()) {
            // Komşu sıralar 1 farklı: döngüsel paletin (6 pastel) ardışık iki rengi hep ayrı.
            #expect(siralar[ust.id]! - siralar[alt.id]! == 1)
        }
    }

    @Test func ayniAnEklenenlerKararli() {
        let x = metin("x", 5), y = metin("y", 5)
        #expect(kapakRenkSiralari([x, y]) == kapakRenkSiralari([y, x]))
    }
}

@Suite struct SVGOnbellekTests {
    @Test func sigdirEnBoyOraniniKorur() {
        // 512×384 hikâye paneli 128'lik kareye: 128×96, gerilmez (WebKit'in meet davranışı).
        #expect(SVGOnbellek.sigdir(512, 384, piksel: 128) == (128, 96))
        #expect(SVGOnbellek.sigdir(384, 512, piksel: 128) == (96, 128))
        #expect(SVGOnbellek.sigdir(240, 240, piksel: 88) == (88, 88))
        // Boyutsuz ya da bozuk doğal boyut: kareye düşer.
        #expect(SVGOnbellek.sigdir(0, 384, piksel: 40) == (40, 40))
        #expect(SVGOnbellek.sigdir(.infinity, 1, piksel: 40) == (40, 40))
        // Çok yassı resim bile en az 1 piksel yüksekliğinde.
        #expect(SVGOnbellek.sigdir(10_000, 1, piksel: 20) == (20, 1))
    }

    @Test func dosyaAdi() {
        #expect(SVGOnbellek.dosyaAdi(goreliYol: "resimler/fiets-1-2.svg", nokta: 44, olcek: 2)
                == "resimler_fiets-1-2-44@2.png")
        #expect(SVGOnbellek.dosyaAdi(goreliYol: "resimler/fiets-1-2.svg", nokta: 64, olcek: 1)
                == "resimler_fiets-1-2-64@1.png")
        #expect(SVGOnbellek.dosyaAdi(goreliYol: "resimler/fiets-1-2.svg", nokta: 44.5, olcek: 2)
                == "resimler_fiets-1-2-44.5@2.png")
    }

    @Test func guvenliKarakterler() {
        // Depo lemmaları yüzde kodlar; % korunur, yol ayırıcı ve tuhaf karakterler düzleşir.
        #expect(SVGOnbellek.dosyaAdi(goreliYol: "resimler/%C3%A9t-1-1.svg", nokta: 30, olcek: 2)
                == "resimler_%C3%A9t-1-1-30@2.png")
        let ad = SVGOnbellek.dosyaAdi(goreliYol: "a b/../x:y.svg", nokta: 20, olcek: 2)
        #expect(!ad.contains("/"))
        #expect(!ad.contains(".."))
        #expect(!ad.contains(" "))
        #expect(ad.hasSuffix("-20@2.png"))
    }

    @Test func yenidenCizimYeniAd() {
        // Yeniden çizim yeni bir dosya adı üretir; eski PNG hiç bayatlamaz.
        #expect(SVGOnbellek.dosyaAdi(goreliYol: "resimler/fiets-1-1.svg", nokta: 44, olcek: 2)
                != SVGOnbellek.dosyaAdi(goreliYol: "resimler/fiets-1-2.svg", nokta: 44, olcek: 2))
    }

    @Test func klasorVeriKokuneGore() {
        let temel = URL(fileURLWithPath: "/Users/x/Library/Caches/Plaatje", isDirectory: true)
        let varsayilan = URL(fileURLWithPath: "/Users/x/Library/Application Support/Plaatje", isDirectory: true)
        #expect(SVGOnbellek.klasor(temel: temel, veriKoku: varsayilan, varsayilanKok: varsayilan) == temel)
        let diger = URL(fileURLWithPath: "/tmp/veri", isDirectory: true)
        let a = SVGOnbellek.klasor(temel: temel, veriKoku: diger, varsayilanKok: varsayilan)
        #expect(a != temel)
        #expect(a.deletingLastPathComponent().standardizedFileURL == temel.standardizedFileURL)
        #expect(a.lastPathComponent.hasPrefix("veri-"))
        // Kararlı: aynı kök her açılışta aynı klasör.
        #expect(a == SVGOnbellek.klasor(temel: temel, veriKoku: diger, varsayilanKok: varsayilan))
        #expect(a != SVGOnbellek.klasor(temel: temel, veriKoku: URL(fileURLWithPath: "/tmp/veri2"),
                                        varsayilanKok: varsayilan))
    }
}

@Suite struct KoyuBayragiTests {
    @Test func koyuOkunur() {
        #expect(Baslatma(argumanlar: ["Plaatje", "--ekran", "kitaplik", "--koyu"]).koyu)
        #expect(!Baslatma(argumanlar: ["Plaatje"]).koyu)
    }

    @Test func svgOlcumOkunur() {
        let b = Baslatma(argumanlar: ["Plaatje", "--svg-olcum", "/tmp/svg", "--cikti", "/tmp/olcum"])
        #expect(b.svgOlcum?.path == "/tmp/svg")
        #expect(b.cikti?.path == "/tmp/olcum")
        #expect(!b.ekranModu)
        #expect(b.otomatik)
        #expect(!Baslatma(argumanlar: ["Plaatje"]).otomatik)
        #expect(Baslatma(argumanlar: ["Plaatje", "--ekran", "kitaplik", "--cikti", "/tmp/a.png"]).otomatik)
    }

    @Test func anahtarReddiOkunur() {
        #expect(Baslatma(argumanlar: ["Plaatje", "--anahtar-reddi"]).anahtarReddi)
        #expect(!Baslatma(argumanlar: ["Plaatje", "--koyu"]).anahtarReddi)
    }
}
#endif
