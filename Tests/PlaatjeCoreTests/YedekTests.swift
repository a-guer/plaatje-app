import Testing
import Foundation
@testable import PlaatjeCore

private func yedekKelimesi(_ lemma: String) -> KelimeKaydi {
    KelimeKaydi(
        id: KelimeAnahtari(lemma: lemma, anlamNo: 1), tur: .isim,
        kart: KartIcerigi(
            anlam: "hastane", aha: "ziek + huis", artikel: .het, cogul: "ziekenhuizen",
            parcalar: [Parca(anahtar: "ziek", metin: "ziek", anlam: "hasta")],
            aile: ["huis"], ornek: Ornek(nl: "Ik ga naar het ziekenhuis.", tr: "Hastaneye gidiyorum."),
            ayrilabilir: []),
        cizimler: [CizimKaydi(dosya: "resimler/%C3%A9%C3%A9n-1-1.svg", teknik: "t", sahne: "s", kopru: nil,
                              tarih: Date(timeIntervalSince1970: 1_700_000_000))],
        eklenme: Date(timeIntervalSince1970: 1_700_000_000))
}

/// Gerçek bir kitaplığa benzeyen kök: Depo'nun yazdığı her tür dosya, ikili veri,
/// bir `.bozuk-*` kurtarma dosyası ve yedeğe girmeyecek bir `.DS_Store`.
private func doluKok(_ kok: URL) async throws {
    let depo = try Depo(kok: kok)
    let metin = Metin(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!, baslik: "Één dag",
                      kaynak: .yapistirma, sayfalar: ["Één dag in het ziekenhuis.", "Tweede pagina."],
                      eklenme: Date(timeIntervalSince1970: 1_790_000_000))
    try await depo.kaydet(metin)
    try await depo.kaydet(yedekKelimesi("ziekenhuis"))
    _ = try await depo.svgYaz("<svg xmlns=\"http://www.w3.org/2000/svg\"><circle r=\"3\"/></svg>",
                              ad: "%C3%A9%C3%A9n-1-1")
    try await depo.cozumKaydet(Data(#"{"tokens":[]}"#.utf8), metin: metin.id, sayfa: 0)
    try await depo.kolayKaydet(Data(#"{"metin":"Een dag."}"#.utf8), metin: metin.id, sayfa: 0)
    try await depo.dosyaKaydet(Data(#"{"kayitlar":{}}"#.utf8), .ogrenme)
    try await depo.kuyrukKaydet(Data(#"[{"lemma":"huis"}]"#.utf8))
    try await depo.dosyaKaydet(Data(#"{"abc":"Merhaba"}"#.utf8), .ceviriler)
    try Data((0...255).map { UInt8($0) }).write(to: kok.appendingPathComponent("resimler/ikili.bin"))
    try Data("[{\"bozuk\"".utf8).write(to: kok.appendingPathComponent("kelimeler.json.bozuk-1"))
    try Data([0, 1, 2]).write(to: kok.appendingPathComponent(".DS_Store"))
}

@Suite struct YedekTests {
    @Test func kayipsizGidipGelir() async throws {
        let ust = yedekTestUstu(); defer { try? FileManager.default.removeItem(at: ust) }
        let ilk = ust.appendingPathComponent("Plaatje")
        try await doluKok(ilk)
        let depo = try Depo(kok: ilk)

        let y = try await YedekAlma.al(depo: depo, ayarlar: yedekTestAyarlari, uygulamaSurumu: "0.3.0",
                                       simdi: Date(timeIntervalSince1970: 1_796_000_000.75))
        #expect(y.bicim == "plaatje-yedek" && y.surum == 1 && y.uygulamaSurumu == "0.3.0")
        #expect(y.dosyalar.map(\.yol).contains("kelimeler.json.bozuk-1"))
        #expect(!y.dosyalar.map(\.yol).contains(".DS_Store"))
        #expect(y.dosyalar.map(\.yol) == y.dosyalar.map(\.yol).sorted())

        let kodlanan = try YedekBicimi.kodla(y)
        let cozulen = try YedekBicimi.coz(kodlanan)
        #expect(cozulen == y)

        let yeni = ust.appendingPathComponent("Baska")
        try GeriYukleme.hazirla(cozulen, kok: yeni)
        let sonuc = GeriYukleme.bekleyeniUygula(kok: yeni, uygulamaSurumu: "0.3.0")
        #expect(sonuc == .yuklendi(guvenlikYedegi: nil, ayarlar: yedekTestAyarlari))

        var beklenen = yedekTestAgaci(ilk)
        beklenen[".DS_Store"] = nil
        #expect(beklenen["kelimeler.json.bozuk-1"] != nil)
        #expect(beklenen["resimler/ikili.bin"] == Data((0...255).map { UInt8($0) }))
        #expect(yedekTestAgaci(yeni) == beklenen)
    }

    /// R4-23: yedek bütün kökü gezer; hikâye dosyası ve kareleri kod değişmeden yedeğe girer ve gidiş-dönüşte
    /// baytları aynı kalır (güvence testi).
    @Test func hikayeYedegeGirer() async throws {
        let ust = yedekTestUstu(); defer { try? FileManager.default.removeItem(at: ust) }
        let kok = ust.appendingPathComponent("Plaatje")
        let depo = try Depo(kok: kok)
        let svgKlasoru = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/tasarim/ornek-svg")
        try await OrnekVeri.hikayeKur(depo: depo, svgKlasoru: svgKlasoru,
                                      simdi: Date(timeIntervalSince1970: 1_765_000_000))

        let y = try await YedekAlma.al(depo: depo, ayarlar: yedekTestAyarlari, uygulamaSurumu: "0.3.0",
                                       simdi: Date(timeIntervalSince1970: 1_796_000_000))
        let id = OrnekVeri.ornekHikaye.id
        let beklenen = ["hikaye.json"] + (1...HikayeKurali.kareSayisi).map { hikayeKaresiYolu(hikaye: id, no: $0) }
        #expect(beklenen.contains("hikayeler/\(id.uuidString)/kare-4.svg"))
        let yollar = y.dosyalar.map(\.yol)
        for yol in beklenen { #expect(yollar.contains(yol), "\(yol)") }

        let cozulen = try YedekBicimi.coz(try YedekBicimi.kodla(y))
        let agac = yedekTestAgaci(kok)
        for yol in beklenen {
            let veri = try #require(cozulen.dosyalar.first { $0.yol == yol }?.veri, "\(yol)")
            #expect(veri == agac[yol], "\(yol)")
            #expect(!veri.isEmpty)
        }
    }

    @Test func anahtarYedegeGirmez() throws {
        let y = yedekTestYedegi(["a.json": Data("{}".utf8)], ayarlar: yedekTestAyarlari)
        let veri = try YedekBicimi.kodla(y)
        let json = try #require(try JSONSerialization.jsonObject(with: veri) as? [String: Any])
        let ayarlar = try #require(json["ayarlar"] as? [String: Any])
        let izinli: Set<String> = ["adres", "eszamanli", "gunlukSinir", "taramaDurumu", "okumaYaziBoyutu",
                                   "sesKimligi", "konusmaHizi"]
        #expect(Set(ayarlar.keys).isSubset(of: izinli))
        #expect(Set(ayarlar.keys) == izinli)
        #expect(ayarlar["taramaDurumu"] as? String == "atlandi")
        #expect(ayarlar["konusmaHizi"] as? String == "yavas")
        let metin = String(decoding: veri, as: UTF8.self)
        #expect(!metin.contains("\"anahtar\""))
        #expect(!metin.lowercased().contains("anahtar"))

        // Boş ayar alanları yazılmaz (geri yüklemede silinecek alanlar).
        let bos = try YedekBicimi.kodla(yedekTestYedegi([:]))
        let bosJSON = try #require(try JSONSerialization.jsonObject(with: bos) as? [String: Any])
        #expect((bosJSON["ayarlar"] as? [String: Any])?.isEmpty == true)
        #expect(try YedekBicimi.coz(bos).ayarlar == YedekAyarlari())
    }

    @Test func guvensizYolReddedilir() throws {
        let ust = yedekTestUstu(); defer { try? FileManager.default.removeItem(at: ust) }
        let kok = ust.appendingPathComponent("Plaatje")
        let eski = ["kelimeler.json": Data("[]".utf8), "metinler/a.json": Data("{}".utf8)]
        try yedekTestAgaciYaz(eski, kok)

        for kotu in ["../x", "/etc/x", "a//b", "a/./b", ".gizli", "a\\b", "a/../b", "a/", "", "a/.b",
                     "a\u{0}b", ".", ".."] {
            var y = yedekTestYedegi(["a.json": Data("{}".utf8)])
            y.dosyalar.append(YedekDosyasi(yol: kotu, veri: Data("x".utf8)))
            let veri = try YedekBicimi.kodla(y)
            #expect(throws: YedekHatasi.guvensizYol(kotu)) { try YedekBicimi.coz(veri) }
            #expect(throws: YedekHatasi.guvensizYol(kotu)) { try GeriYukleme.hazirla(y, kok: kok) }
            #expect(!yedekTestVarMi(GeriYukleme.hazirlik(kok: kok)))
            #expect(!yedekTestVarMi(GeriYukleme.isaret(kok: kok)))
            #expect(yedekTestAgaci(kok) == eski)
        }
        #expect(!yedekTestVarMi(ust.appendingPathComponent("x")))
        for iyi in ["a.json", "metinler/x.json", "resimler/%C3%A9%C3%A9n-1-1.svg", "kelimeler.json.bozuk-1",
                    "a/b/c"] {
            #expect(YedekBicimi.guvenliYol(iyi))
        }
    }

    @Test func ozetTutmuyorReddedilir() throws {
        let y = yedekTestYedegi(["a.json": Data("{\"x\":1}".utf8), "b.json": Data("[]".utf8)])
        var kurcalanmis = y
        kurcalanmis.dosyalar[0].veri = Data("{\"x\":2}".utf8)   // aynı boyut, başka özet
        #expect(throws: YedekHatasi.ozetTutmuyor("a.json")) { try YedekBicimi.coz(try YedekBicimi.kodla(kurcalanmis)) }

        var boyutu = y
        boyutu.dosyalar[1].boyut = 3
        #expect(throws: YedekHatasi.ozetTutmuyor("b.json")) { try YedekBicimi.coz(try YedekBicimi.kodla(boyutu)) }

        // JSON metninde base64 verisi değiştirilmiş dosya.
        let metin = String(decoding: try YedekBicimi.kodla(y), as: UTF8.self)
        let eskiB64 = Data("[]".utf8).base64EncodedString()
        let yeniB64 = Data("{}".utf8).base64EncodedString()
        #expect(metin.contains(eskiB64))
        let degismis = Data(metin.replacingOccurrences(of: "\"\(eskiB64)\"", with: "\"\(yeniB64)\"").utf8)
        #expect(throws: YedekHatasi.ozetTutmuyor("b.json")) { try YedekBicimi.coz(degismis) }
    }

    @Test func yeniSurumReddedilir() throws {
        let yeni = Data(#"{"bicim":"plaatje-yedek","surum":2,"tamamenBaskaBirYapi":[1,2]}"#.utf8)
        #expect(throws: YedekHatasi.yeniSurum(2)) { try YedekBicimi.coz(yeni) }

        let tam = try YedekBicimi.kodla(yedekTestYedegi(["a.json": Data(repeating: 65, count: 400)]))
        #expect(throws: YedekHatasi.bozuk) { try YedekBicimi.coz(tam.dropLast(100)) }
        let baska = Data(#"{"bicim":"baska","surum":1}"#.utf8)
        #expect(throws: YedekHatasi.bozuk) { try YedekBicimi.coz(baska) }

        #expect(yedekNotu(.yeniSurum(2))
                == "Bu yedek Plaatje'nin daha yeni bir sürümüyle alınmış. Önce Plaatje'yi güncelle.")
    }

    @Test func bozukDosyalarReddedilir() throws {
        let ornekler: [Data] = [
            Data(), Data("plaatje".utf8), Data("[]".utf8), Data("{}".utf8),
            Data(#"{"bicim":"plaatje-yedek"}"#.utf8),
            Data(#"{"bicim":"plaatje-yedek","surum":"1"}"#.utf8),
            Data(#"{"bicim":"plaatje-yedek","surum":1}"#.utf8),
            Data(#"{"bicim":"plaatje-yedek","surum":0,"uygulamaSurumu":"x","tarih":"2026-12-09T10:00:00Z","ayarlar":{},"dosyalar":[]}"#.utf8),
            Data((0...255).map { UInt8($0) }),
        ]
        for veri in ornekler {
            #expect(throws: YedekHatasi.bozuk) { try YedekBicimi.coz(veri) }
        }
        // Biçimi doğru, alan türü yanlış.
        let tarihsiz = Data(#"{"bicim":"plaatje-yedek","surum":1,"uygulamaSurumu":"x","tarih":"dün","ayarlar":{},"dosyalar":[]}"#.utf8)
        #expect(throws: YedekHatasi.bozuk) { try YedekBicimi.coz(tarihsiz) }
        let bilinmeyenTarama = Data(#"{"bicim":"plaatje-yedek","surum":1,"uygulamaSurumu":"x","tarih":"2026-12-09T10:00:00Z","ayarlar":{"taramaDurumu":"belki"},"dosyalar":[]}"#.utf8)
        #expect(throws: YedekHatasi.bozuk) { try YedekBicimi.coz(bilinmeyenTarama) }

        // Yinelenen yollar: birebir, büyük/küçük harf (macOS'ta aynı dosya) ve dosya/klasör çakışması.
        for cift in [["a.json", "a.json"], ["A.json", "a.json"], ["a", "a/b"], ["x/Y", "x/y/z"]] {
            var y = yedekTestYedegi([:])
            y.dosyalar = cift.map { YedekDosyasi(yol: $0, veri: Data("1".utf8)) }
            #expect(throws: YedekHatasi.bozuk) { try YedekBicimi.coz(try YedekBicimi.kodla(y)) }
        }
        // En küçük geçerli yedek.
        let bos = Data(#"{"bicim":"plaatje-yedek","surum":1,"uygulamaSurumu":"x","tarih":"2026-12-09T10:00:00Z","ayarlar":{},"dosyalar":[]}"#.utf8)
        #expect(try YedekBicimi.coz(bos).dosyalar.isEmpty)
    }

    @Test func boyutSiniri() throws {
        #expect(YedekBicimi.enBuyukBayt == 512 * 1024 * 1024)
        let y = yedekTestYedegi(["a.bin": Data(repeating: 7, count: 2000)])
        let veri = try YedekBicimi.kodla(y)
        // Sınır başlıktan önce uygulanır: sürüm bile okunmaz.
        #expect(throws: YedekHatasi.cokBuyuk) { try YedekBicimi.coz(veri, sinir: veri.count - 1) }
        #expect(try YedekBicimi.coz(veri, sinir: veri.count) == y)
        #expect(throws: YedekHatasi.cokBuyuk) { try YedekBicimi.kodla(y, sinir: 1000) }
        #expect(yedekNotu(.cokBuyuk) == "Yedek 512 MB'tan büyük; bu kadar büyük yedek desteklenmiyor.")
    }

    @Test func klasorDosyalariKurali() throws {
        let ust = yedekTestUstu(); defer { try? FileManager.default.removeItem(at: ust) }
        let kok = ust.appendingPathComponent("Plaatje")
        try yedekTestAgaciYaz([
            "b.json": Data("b".utf8), "a/z.svg": Data("z".utf8), "a/c/d.bin": Data([0, 255]),
            "ogrenme.json.bozuk-17": Data("bozuk".utf8),
            ".DS_Store": Data("x".utf8), "a/.gizli": Data("x".utf8), ".git/config": Data("x".utf8),
        ], kok)
        try FileManager.default.createDirectory(at: kok.appendingPathComponent("bos"),
                                                withIntermediateDirectories: true)
        let disari = ust.appendingPathComponent("disarida.txt")
        try Data("dışarı".utf8).write(to: disari)
        let disKlasor = ust.appendingPathComponent("disKlasor")
        try yedekTestAgaciYaz(["ic.txt": Data("iç".utf8)], disKlasor)
        try FileManager.default.createSymbolicLink(at: kok.appendingPathComponent("bag.txt"),
                                                   withDestinationURL: disari)
        try FileManager.default.createSymbolicLink(at: kok.appendingPathComponent("bagKlasor"),
                                                   withDestinationURL: disKlasor)

        let dosyalar = try klasorDosyalari(kok)
        #expect(dosyalar.map(\.yol) == ["a/c/d.bin", "a/z.svg", "b.json", "ogrenme.json.bozuk-17"])
        let d = try #require(dosyalar.first)
        #expect(d.veri == Data([0, 255]) && d.boyut == 2 && d.ozet == ozetMetni(kararliOzet(Data([0, 255]))))
        #expect(d.ozet.count == 16)
        #expect(YedekDosyasi(yol: "x", veri: Data()).ozet == "cbf29ce484222325")
    }

    @Test func ozetSatiri() throws {
        var agac: [String: Data] = [:]
        for i in 0..<7 { agac["metinler/\(i).json"] = Data("{}".utf8) }
        for i in 0..<389 { agac["resimler/r\(i)-1-1.svg"] = Data("<svg/>".utf8) }
        agac["resimler/ikili.bin"] = Data([1])
        agac["parcalar/p.svg"] = Data("<svg/>".utf8)
        agac["cozumler/x-0.json"] = Data("{}".utf8)
        let kelimeler = (0..<412).map { "{\"i\":\($0)}" }.joined(separator: ",")
        agac["kelimeler.json"] = Data("[\(kelimeler)]".utf8)
        let takvim = yedekTestUTC()
        let tarih = try #require(takvim.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 22)))
        let y = yedekTestYedegi(agac, tarih: tarih)

        var o = YedekOzeti(y)
        #expect(o.metin == 7 && o.resim == 389 && o.kelime == 412)
        #expect(o.bayt == agac.values.reduce(0) { $0 + $1.count })
        #expect(o.tarih == tarih)
        #expect(yedekOzetiMetni(o, takvim: takvim) == "9 Ara 2026 tarihli yedek · 7 metin · 412 kelime · 389 resim")
        o.kelime = 1234
        #expect(yedekOzetiMetni(o, takvim: takvim) == "9 Ara 2026 tarihli yedek · 7 metin · 1.234 kelime · 389 resim")

        let ocak = try #require(takvim.date(from: DateComponents(year: 2027, month: 1, day: 23)))
        #expect(yedekOzetiMetni(YedekOzeti(yedekTestYedegi([:], tarih: ocak)), takvim: takvim)
                == "23 Oca 2027 tarihli yedek · 0 metin · 0 kelime · 0 resim")
        // Okunamayan kelime dosyası 0 sayılır.
        #expect(YedekOzeti(yedekTestYedegi(["kelimeler.json": Data("bozuk".utf8)])).kelime == 0)
    }

    @Test func dosyaAdi() throws {
        let takvim = yedekTestUTC()
        let t = try #require(takvim.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 23, minute: 59)))
        #expect(YedekAlma.dosyaAdi(t, takvim: takvim) == "Plaatje-yedek-2026-12-11.plaatje")
        let t2 = try #require(takvim.date(from: DateComponents(year: 2027, month: 3, day: 4)))
        #expect(YedekAlma.dosyaAdi(t2, takvim: takvim) == "Plaatje-yedek-2027-03-04.plaatje")
        #expect(YedekBicimi.uzanti == "plaatje")
    }

    @Test func alKoktenTarihiSaniyeyeIndirir() throws {
        let ust = yedekTestUstu(); defer { try? FileManager.default.removeItem(at: ust) }
        let kok = ust.appendingPathComponent("Plaatje")
        try yedekTestAgaciYaz(["a.json": Data("{}".utf8)], kok)
        let y = try YedekAlma.al(kok: kok, ayarlar: YedekAyarlari(), uygulamaSurumu: "1",
                                 simdi: Date(timeIntervalSince1970: 100.9))
        #expect(y.tarih == Date(timeIntervalSince1970: 100))
        #expect(try YedekBicimi.coz(try YedekBicimi.kodla(y)) == y)
    }

    @Test func notMetinleri() {
        #expect(yedekNotu(.bozuk) == "Bu dosya bir Plaatje yedeği değil ya da bozulmuş.")
        #expect(yedekNotu(.yeniSurum(7))
                == "Bu yedek Plaatje'nin daha yeni bir sürümüyle alınmış. Önce Plaatje'yi güncelle.")
        #expect(yedekNotu(.guvensizYol("../x")) == "Yedek dosyası bozulmuş; içindeki bir dosya tutmuyor.")
        #expect(yedekNotu(.ozetTutmuyor("a")) == "Yedek dosyası bozulmuş; içindeki bir dosya tutmuyor.")
        #expect(yedekNotu(.cokBuyuk) == "Yedek 512 MB'tan büyük; bu kadar büyük yedek desteklenmiyor.")
        #expect(yedekNotu(.yazilamadi) == "Yedek yazılamadı. Diskte yer olduğundan emin ol.")
        #expect(yedekNotu(.okunamadi) == "Dosya okunamadı.")
        #expect(yedekNotu(.klasorAdiDolu("Plaatje-eski"))
                == "Veri klasörünün yanında \"Plaatje-eski\" adlı bir klasör var. Plaatje onu silmez; adını değiştirip yeniden dene.")
        #expect(geriYuklemeNotu(.vazgecildi(.klasorAdiDolu("Plaatje-eski"))).metin
                == "Yedek yüklenemedi; verine dokunulmadı. Veri klasörünün yanında \"Plaatje-eski\" adlı bir klasör var. "
                + "Plaatje onu silmez; adını değiştirip yeniden dene.")

        let url = URL(fileURLWithPath: "/tmp/Plaatje-once.plaatje")
        let a = geriYuklemeNotu(.yuklendi(guvenlikYedegi: url, ayarlar: YedekAyarlari()))
        #expect(a.metin == "Yedek yüklendi. Önceki verin güvenlik yedeği olarak saklandı.")
        #expect(a.finderdaGoster == true)
        let b = geriYuklemeNotu(.yuklendi(guvenlikYedegi: nil, ayarlar: YedekAyarlari()))
        #expect(b.metin == "Yedek yüklendi. Önceki verin güvenlik yedeği olarak saklandı.")
        #expect(b.finderdaGoster == false)
        let c = geriYuklemeNotu(.vazgecildi(.yazilamadi))
        #expect(c.metin == "Yedek yüklenemedi; verine dokunulmadı. Yedek yazılamadı. Diskte yer olduğundan emin ol.")
        #expect(c.finderdaGoster == false)
        let d = geriYuklemeNotu(.vazgecildi(.bozuk))
        #expect(d.metin == "Yedek yüklenemedi; verine dokunulmadı. Bu dosya bir Plaatje yedeği değil ya da bozulmuş.")
        // Hazırlık klasörü tutmuyor (N5): disk suçlanmaz.
        #expect(yedekNotu(.hazirlikTutmuyor)
                == "Hazırlanan kopya eksik ya da değişmiş. Yedeği yeniden seçip yükleyebilirsin.")
        #expect(geriYuklemeNotu(.vazgecildi(.hazirlikTutmuyor)).metin
                == "Yedek yüklenemedi; verine dokunulmadı. Hazırlanan kopya eksik ya da değişmiş. "
                + "Yedeği yeniden seçip yükleyebilirsin.")
    }

    @Test func hazirlikNotuHicbirSeyVaatEtmez() {
        // N6: yeni hazırlık düşünce önceki bekleyen yükleme sürebilir; not "hiçbir şey değişmedi" demez.
        #expect(geriYuklemeHazirlikNotu(.yazilamadi, oncekiBekliyor: false)
                == "Yedek yüklemeye hazırlanamadı. Diskte yer olduğundan emin olup yeniden dene.")
        #expect(geriYuklemeHazirlikNotu(.yazilamadi, oncekiBekliyor: true)
                == "Yedek yüklemeye hazırlanamadı. Diskte yer olduğundan emin olup yeniden dene. "
                + "Daha önce onayladığın yükleme hâlâ bekliyor; Plaatje bir sonraki açılışta onu yükler.")
        #expect(geriYuklemeHazirlikNotu(.guvensizYol("../x"), oncekiBekliyor: false)
                == "Yedek dosyası bozulmuş; içindeki bir dosya tutmuyor.")
        for h: YedekHatasi in [.bozuk, .yeniSurum(2), .guvensizYol("x"), .ozetTutmuyor("x"), .cokBuyuk, .yazilamadi,
                               .okunamadi, .hazirlikTutmuyor, .klasorAdiDolu("Plaatje-eski")] {
            for onceki in [false, true] {
                let not = geriYuklemeHazirlikNotu(h, oncekiBekliyor: onceki)
                #expect(!not.contains("dokunulmadı") && !not.contains("değişmedi"), "\(h)")
            }
        }
        #expect(geriYuklemeYenidenAcNotu
                == "Yedek yüklemeye hazır, ama Plaatje kendini yeniden açamadı. Plaatje'yi kapatıp açınca yedek yüklenir.")
    }

    @Test func kurtarmaNotlari() {
        let g = URL(fileURLWithPath: "/tmp/Plaatje-once.plaatje")
        let donuldu = kurtarmaNotu(.donuldu(guvenlikYedegi: g))
        #expect(donuldu.baslik == "Verin geri kondu")
        #expect(donuldu.metin
                == "Yedek yüklemesi yarıda kalmıştı; seçtiğin yedek yüklenmedi. Yüklemeden önceki verin "
                + "güvenlik yedeğinden geri kondu.")
        let baslik = "Kitaplık şimdilik açılamadı"
        #expect(kurtarmaNotu(.donulemedi(.yedekYok)).baslik == baslik)
        #expect(kurtarmaNotu(.donulemedi(.yedekYok)).metin
                == "Bir yedek yüklemesi yarıda kalmış ve veri klasörün yerinde değil. Plaatje boş bir kitaplık "
                + "açmadı ve hiçbir şeyi silmedi; verin, veri klasörünün yanındaki klasörlerde duruyor.")
        #expect(kurtarmaNotu(.donulemedi(.dogrulanamadi)).baslik == baslik)
        #expect(kurtarmaNotu(.donulemedi(.dogrulanamadi)).metin
                == "Veri klasörün yerinde değil ve güvenlik yedeği doğrulanamadı; Plaatje ona güvenmedi. "
                + "Hiçbir şey silinmedi: yedeklerin ve eski verin veri klasörünün yanında duruyor.")
        #expect(kurtarmaNotu(.donulemedi(.yazilamadi)).baslik == baslik)
        #expect(kurtarmaNotu(.donulemedi(.yazilamadi)).metin
                == "Veri klasörün yerinde değil ve güvenlik yedeği geri konamadı. Diskte yer olduğundan emin "
                + "olup yeniden dene. Hiçbir şey silinmedi.")
    }

    @Test func acilisSeridi() {
        let g = URL(fileURLWithPath: "/tmp/Plaatje-once.plaatje")
        let k = URL(fileURLWithPath: "/tmp/Plaatje-once-2.plaatje")
        #expect(acilisNotu(nil, kurtarilan: nil) == nil)
        let y = acilisNotu(.yuklendi(guvenlikYedegi: g, ayarlar: YedekAyarlari()), kurtarilan: nil)
        #expect(y?.metin == "Yedek yüklendi. Önceki verin güvenlik yedeği olarak saklandı.")
        #expect(y?.simge == "checkmark.circle")
        #expect(y?.finderdaGoster == g)
        #expect(acilisNotu(.yuklendi(guvenlikYedegi: nil, ayarlar: YedekAyarlari()), kurtarilan: nil)?.finderdaGoster
                == nil)
        let v = acilisNotu(.vazgecildi(.hazirlikTutmuyor), kurtarilan: nil)
        #expect(v?.metin == geriYuklemeNotu(.vazgecildi(.hazirlikTutmuyor)).metin)
        #expect(v?.simge == "exclamationmark.circle")
        #expect(v?.finderdaGoster == nil)
        // Güvenlik yedeğine dönüldüyse o söylenir ("verine dokunulmadı" denmez: veri klasörü yerinde değildi).
        for s: GeriYukleme.Sonuc? in [nil, .vazgecildi(.yazilamadi)] {
            let r = acilisNotu(s, kurtarilan: k)
            #expect(r?.metin == kurtarmaNotu(.donuldu(guvenlikYedegi: k)).metin)
            #expect(r?.simge == "arrow.uturn.backward.circle")
            #expect(r?.finderdaGoster == k)
        }
    }

    @Test func eskiSurecBeklemeNotu() {
        #expect(eskiSurecBekleniyorNotu.baslik == "Önceki Plaatje kapanıyor…")
        #expect(eskiSurecBekleniyorNotu.metin
                == "Seçtiğin yedek, önceki Plaatje tamamen kapanınca yüklenecek. Biraz sonra yeniden dene. "
                + "Yüklemeden vazgeçersen şimdiki kitaplığın olduğu gibi açılır.")
        #expect(yuklemedenVazgecilemediNotu
                == "Bekleyen yükleme kaldırılamadı. Plaatje'yi kapatıp yeniden açmayı dene.")
    }

    @Test func dugmeEtiketleri() {
        #expect(yedekDugmesi(.disaAktar, calisiyor: false) == ("Yedeği dışa aktar…", "square.and.arrow.up"))
        #expect(yedekDugmesi(.disaAktar, calisiyor: true) == ("Yedek hazırlanıyor…", nil))
        #expect(yedekDugmesi(.geriYukle, calisiyor: false) == ("Yedekten geri yükle…", "clock.arrow.circlepath"))
        #expect(yedekDugmesi(.geriYukle, calisiyor: true) == ("Yedek okunuyor…", nil))
        #expect(yedekDugmesi(.onayla, calisiyor: false) == ("Yükle ve yeniden aç", nil))
        #expect(yedekDugmesi(.onayla, calisiyor: true) == ("Hazırlanıyor…", nil))
    }
}
