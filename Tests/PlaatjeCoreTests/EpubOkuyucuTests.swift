import Testing
import Foundation
@testable import PlaatjeCore

private func kitap(_ ad: String) throws -> EpubKitabi {
    try EpubOkuyucu.oku(ornekVeri("epub/\(ad).epub"))
}

private func hata(_ ad: String) throws -> EpubHatasi? {
    let veri = try ornekVeri("epub/\(ad).epub")
    do {
        _ = try EpubOkuyucu.oku(veri)
        return nil
    } catch {
        return error
    }
}

@Suite struct EpubOkuyucuTests {
    @Test func epub3NavBolumleri() throws {
        let k = try kitap("basit3")
        #expect(k.baslik == "Ayşes week")
        #expect(k.bolumler.map(\.baslik) == ["Maandag", "Thuis"])
        // Kapak (2 sözcük) sonraki bölümün başına eklendi.
        #expect(k.bolumler.first?.metin.hasPrefix("Ayşes week\n\n") == true)
        #expect(k.bolumler.first?.metin.contains("Op maandagochtend fietst Ayşe naar school.") == true)
        #expect(k.bolumler.last?.metin.contains("Thuis zet haar moeder brood") == true)
        for b in k.bolumler {
            #expect(!b.metin.contains("Inhoudsopgave"))
            #expect(!b.metin.contains("Omslag"))
        }
    }

    @Test func epub2NcxVeYuzdeKodlu() throws {
        let k = try kitap("epub2")
        #expect(k.baslik == "De nieuwe brug")
        #expect(k.bolumler.map(\.baslik) == ["Een", "Twee"])
        let hepsi = k.bolumler.map(\.metin).joined(separator: "\n")
        #expect(!hepsi.contains("Noten"))
        #expect(hepsi.contains("één brug"))
        #expect(hepsi.contains("Het is één afspraak."))
        #expect(!hepsi.contains("\u{00A0}"))
        #expect(!hepsi.contains("&"))
    }

    @Test func tuhafEpubAcilir() throws {
        let k = try kitap("tuhaf")
        #expect(k.baslik == "Tuhaf")
        #expect(k.bolumler.count == 2)
        #expect(k.bolumler.map(\.baslik) == ["Begin", "Bölüm 2"])
        let ilk = try #require(k.bolumler.first).metin
        #expect(ilk.contains("Het café op de hoek is open."))   // Windows-1252 0xE9
        #expect(ilk.contains("Meng de bloem"))                 // kapanmamış <p>'ler
        #expect(k.bolumler[1].metin.contains("Sinds de nieuwe brug"))
        // c.xhtml'in CRC'si bozuk: atlandı.
        #expect(!k.bolumler.map(\.metin).joined().contains("Goedemorgen"))
    }

    @Test func drmReddedilir() throws {
        #expect(try hata("drm") == .korumali)
    }

    @Test func rightsXmlReddedilir() throws {
        let z = try ZipArsivi(ornekVeri("epub/basit3.epub"))
        var kayitlar: [(String, Data)] = []
        for ad in z.adlar { kayitlar.append((ad, try z.veri(ad))) }
        kayitlar.append(("META-INF/rights.xml", Data("<rights/>".utf8)))
        #expect(throws: EpubHatasi.korumali) { try EpubOkuyucu.oku(depolanmisZip(kayitlar)) }
    }

    @Test func fontSifrelemesiEngelDegil() throws {
        let k = try kitap("font")
        #expect(k.bolumler.count == 2)
        #expect(k.bolumler.map(\.baslik) == ["Maandag", "Thuis"])
    }

    @Test func resimliMetinYok() throws {
        #expect(try hata("resimli") == .metinYok)
    }

    @Test func zipDegil() throws {
        #expect(try hata("zipdegil") == .zipDegil)
    }

    @Test func cokBuyukReddedilir() throws {
        let veri = try ornekVeri("epub/basit3.epub")
        #expect(throws: EpubHatasi.cokBuyuk) { try EpubOkuyucu.oku(veri, enCok: 100) }
        #expect(EpubOkuyucu.enBuyukDosya == 100 << 20)
        #expect(EpubOkuyucu.kisaBelgeSozcuk == 30)
    }

    /// R4-9: kesilmiş ve rastgele bozulmuş kopyalar ya `EpubHatasi` fırlatır ya da kitap döner.
    @Test func bozukEpubCokmez() throws {
        let asil = [UInt8](try ornekVeri("epub/basit3.epub"))
        var acilan = 0, reddedilen = 0
        func dene(_ b: [UInt8]) {
            do {
                _ = try EpubOkuyucu.oku(Data(b))
                acilan += 1
            } catch {
                reddedilen += 1
            }
        }
        for son in stride(from: 0, to: asil.count, by: 53) { dene(Array(asil[0..<son])) }
        var u = SabitUretec(tohum: 9)
        for _ in 0..<200 {
            var b = asil
            for _ in 0..<Int.random(in: 1...8, using: &u) {
                b[Int.random(in: 0..<b.count, using: &u)] = UInt8.random(in: 0...255, using: &u)
            }
            dene(b)
        }
        #expect(acilan + reddedilen == (asil.count + 52) / 53 + 200)
        #expect(reddedilen > 0)
    }

    @Test func epubMetniSayfalari() throws {
        let uzun = (0..<50).map { "Ayşe fietst vandaag \($0) keer naar de grote school toe." }.joined(separator: " ")
        let kisa = "Thuis zet haar moeder brood en thee op de tafel. "
            + (0..<4).map { _ in "Ze kijkt door het raam naar de regen buiten." }.joined(separator: " ")
        #expect(uzun.split(separator: " ").count == 500)
        #expect(kisa.split(separator: " ").count == 46)
        let k = EpubKitabi(baslik: "Boek", bolumler: [EpubBolumu(baslik: "Een", metin: uzun),
                                                       EpubBolumu(baslik: "Twee", metin: kisa)])
        let tarih = Date(timeIntervalSince1970: 1_800_000_000)
        let m = try #require(epubMetni(k, baslik: "Ayşes week", tarih: tarih))
        let ilkSayfalar = sayfalaraBol(uzun)
        #expect(m.kaynak == .epub)
        #expect(m.baslik == "Ayşes week")
        #expect(m.eklenme == tarih)
        #expect(m.bolumler?.count == 2)
        #expect(m.bolumler?[0] == MetinBolumu(baslik: "Een", ilkSayfa: 0))
        #expect(m.bolumler?[1].ilkSayfa == ilkSayfalar.count)
        #expect(m.bolumler?[1].baslik == "Twee")
        #expect(m.sayfalar.count == ilkSayfalar.count + 1)
        #expect(m.sayfalar[ilkSayfalar.count].hasPrefix("Thuis zet haar moeder brood"))
    }

    @Test func epubMetniSayfasizBolumuAtlar() throws {
        let k = EpubKitabi(baslik: nil, bolumler: [EpubBolumu(baslik: "Leeg", metin: "  \n "),
                                                    EpubBolumu(baslik: "Een", metin: "Hij slaapt.")])
        let m = try #require(epubMetni(k, baslik: "b", tarih: Date()))
        #expect(m.bolumler == [MetinBolumu(baslik: "Een", ilkSayfa: 0)])
        #expect(epubMetni(EpubKitabi(baslik: nil, bolumler: []), baslik: "b", tarih: Date()) == nil)
    }

    @Test func hataMetinleriBirebir() {
        let bozuk = "Bu e-kitap açılamadı; dosya bozuk görünüyor."
        let drm = "Bu e-kitap korumalı (DRM); Plaatje korumalı kitapları açamıyor."
        #expect(epubHataMetni(.zipDegil) == bozuk)
        #expect(epubHataMetni(.bozuk) == bozuk)
        #expect(epubHataMetni(.sifreli) == drm)
        #expect(epubHataMetni(.korumali) == drm)
        #expect(epubHataMetni(.desteklenmeyen) == "Bu e-kitabın sıkıştırma biçimi desteklenmiyor.")
        #expect(epubHataMetni(.cokBuyuk) == "Bu e-kitap çok büyük; 100 MB'tan küçük bir kitap dene.")
        #expect(epubHataMetni(.metinYok) == "Bu e-kitapta okunacak metin bulunamadı.")
    }

    // MARK: Elle kurulan kitaplar

    @Test func bosOmurgaArsivBelgeleriniOkur() throws {
        let opf = #"<package><metadata><title>X</title></metadata><manifest>"#
            + #"<item id="a" href="b.xhtml" media-type="application/xhtml+xml"/></manifest><spine/></package>"#
        let k = try EpubOkuyucu.oku(depolanmisZip([
            ("META-INF/container.xml", Data(#"<container><rootfiles><rootfile full-path="o/p.opf"/></rootfiles></container>"#.utf8)),
            ("o/p.opf", Data(opf.utf8)),
            ("o/z.xhtml", Data("<body><h1>Zet</h1><p>\(uzunParagraf("z"))</p></body>".utf8)),
            ("o/a.xhtml", Data("<body><p>\(uzunParagraf("a"))</p></body>".utf8)),
        ]))
        #expect(k.baslik == "X")
        #expect(k.bolumler.map(\.baslik) == ["Bölüm 1", "Zet"])
        #expect(k.bolumler[0].metin.hasPrefix("a0"))
    }

    @Test func gorelHrefUstKlasorVeKisaSonBelge() throws {
        // OPF alt klasörde; href `../` ile köke çıkar. Son belge kısa: öncekinin sonuna eklenir.
        let opf = #"<package><manifest>"#
            + #"<item id="a" href="../Metin/bir.xhtml" media-type="application/xhtml+xml"/>"#
            + #"<item id="b" href="../Metin/son.xhtml" media-type="application/xhtml+xml"/>"#
            + #"</manifest><spine><itemref idref="a"/><itemref idref="b"/></spine></package>"#
        let k = try EpubOkuyucu.oku(depolanmisZip([
            ("META-INF/container.xml", Data(#"<container><rootfile full-path="Paket/boek.opf"/></container>"#.utf8)),
            ("Paket/boek.opf", Data(opf.utf8)),
            ("Metin/bir.xhtml", Data("<body><h2>Bir</h2><p>\(uzunParagraf("b"))</p></body>".utf8)),
            ("Metin/son.xhtml", Data("<body><p>Einde van het boek.</p></body>".utf8)),
        ]))
        #expect(k.baslik == nil)
        #expect(k.bolumler.count == 1)
        #expect(k.bolumler[0].baslik == "Bir")
        #expect(k.bolumler[0].metin.hasSuffix("\n\nEinde van het boek."))
    }

    @Test func butunBelgelerSifreliyseSifreli() throws {
        // Yerel ve merkez başlıklarda şifre bayrağı açık tek belge.
        var b = [UInt8](depolanmisZip([("a.xhtml", Data("<p>\(uzunParagraf("a"))</p>".utf8))]))
        b[6] |= 1
        let merkez = b.count - 22 - (46 + "a.xhtml".utf8.count)
        b[merkez + 8] |= 1
        #expect(throws: EpubHatasi.sifreli) { try EpubOkuyucu.oku(Data(b)) }
    }
}

/// `n` harfiyle başlayan 40 sözcüklük paragraf.
private func uzunParagraf(_ n: String) -> String {
    (0..<40).map { "\(n)\($0)" }.joined(separator: " ")
}

/// Depolanmış (yöntem 0) basit bir ZIP arşivi.
func depolanmisZip(_ kayitlar: [(String, Data)]) -> Data {
    var govde: [UInt8] = []
    var merkez: [UInt8] = []
    func u16(_ v: Int, _ d: inout [UInt8]) { d += [UInt8(v & 0xFF), UInt8(v >> 8 & 0xFF)] }
    func u32(_ v: UInt32, _ d: inout [UInt8]) { for k in 0..<4 { d.append(UInt8(v >> (8 * UInt32(k)) & 0xFF)) } }
    for (ad, veri) in kayitlar {
        let a = Array(ad.utf8), v = Array(veri)
        let crc = crc32(v)
        let ofset = govde.count
        u32(0x0403_4b50, &govde); u16(20, &govde); u16(0x800, &govde); u16(0, &govde)
        u16(0, &govde); u16(0, &govde)
        u32(crc, &govde); u32(UInt32(v.count), &govde); u32(UInt32(v.count), &govde)
        u16(a.count, &govde); u16(0, &govde)
        govde += a + v
        u32(0x0201_4b50, &merkez); u16(20, &merkez); u16(20, &merkez); u16(0x800, &merkez); u16(0, &merkez)
        u16(0, &merkez); u16(0, &merkez)
        u32(crc, &merkez); u32(UInt32(v.count), &merkez); u32(UInt32(v.count), &merkez)
        u16(a.count, &merkez); u16(0, &merkez); u16(0, &merkez); u16(0, &merkez); u16(0, &merkez)
        u32(0, &merkez); u32(UInt32(ofset), &merkez)
        merkez += a
    }
    var son = govde + merkez
    u32(0x0605_4b50, &son); u16(0, &son); u16(0, &son)
    u16(kayitlar.count, &son); u16(kayitlar.count, &son)
    u32(UInt32(merkez.count), &son); u32(UInt32(govde.count), &son); u16(0, &son)
    return Data(son)
}
