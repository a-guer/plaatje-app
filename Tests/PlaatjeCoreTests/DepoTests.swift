import Testing
import Foundation
@testable import PlaatjeCore

private func geciciKok() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
}

private func ornekKelime(_ lemma: String = "ziekenhuis") -> KelimeKaydi {
    KelimeKaydi(
        id: KelimeAnahtari(lemma: lemma, anlamNo: 1),
        tur: .isim,
        kart: KartIcerigi(
            anlam: "hastane", aha: "ziek + huis", artikel: .het, cogul: "ziekenhuizen",
            parcalar: [Parca(anahtar: "ziek", metin: "ziek", anlam: "hasta")],
            aile: ["huis"], ornek: Ornek(nl: "Ik ga naar het ziekenhuis.", tr: "Hastaneye gidiyorum."),
            ayrilabilir: []),
        cizimler: [CizimKaydi(dosya: "resimler/a.svg", teknik: "t", sahne: "s", kopru: nil,
                              tarih: Date(timeIntervalSince1970: 1_700_000_000))],
        eklenme: Date(timeIntervalSince1970: 1_700_000_000))
}

@Suite struct DepoTests {
    @Test func kelimeGidipGelir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let k = ornekKelime()
        try await Depo(kok: kok).kaydet(k)
        let okunan = await (try Depo(kok: kok)).kelime(k.id)
        #expect(okunan == k)
    }

    @Test func turBelliEskiDosyadaYok() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try FileManager.default.createDirectory(at: kok, withIntermediateDirectories: true)
        let eski = #"[{"id":{"lemma":"de","anlamNo":1},"tur":"diger","cizimler":[],"eklenme":"2026-12-01T10:00:00Z"},{"id":{"lemma":"huis","anlamNo":1},"tur":"isim","cizimler":[],"eklenme":"2026-12-01T10:00:00Z"}]"#
        try Data(eski.utf8).write(to: kok.appendingPathComponent("kelimeler.json"))
        let de = await depo.kelime(KelimeAnahtari(lemma: "de", anlamNo: 1))
        let huis = await depo.kelime(KelimeAnahtari(lemma: "huis", anlamNo: 1))
        #expect(de != nil && huis != nil)
        #expect(de?.turBelli == nil)
        #expect(de?.turBiliniyor == false)
        #expect(huis?.turBelli == nil)
        #expect(huis?.turBiliniyor == true)
    }

    @Test func metinlerYeniOnce() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let eski = Metin(id: UUID(), baslik: "eski", kaynak: .yapistirma, sayfalar: ["a"],
                         eklenme: Date(timeIntervalSince1970: 1000), sonSayfa: 0)
        let yeni = Metin(id: UUID(), baslik: "yeni", kaynak: .dosya, sayfalar: ["b"],
                         eklenme: Date(timeIntervalSince1970: 2000), sonSayfa: 0)
        try await depo.kaydet(eski); try await depo.kaydet(yeni)
        #expect(await depo.metinler().map(\.baslik) == ["yeni", "eski"])
        try await depo.sil(metin: yeni.id)
        #expect(await depo.metinler().map(\.baslik) == ["eski"])
    }

    @Test func kolaySilinir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let m = UUID(), baska = UUID()
        #expect(await depo.kolay(metin: m, sayfa: 0) == nil)
        try await depo.kolayKaydet(Data("{\"a\":1}".utf8), metin: m, sayfa: 0)
        try await depo.kolayKaydet(Data("{\"a\":2}".utf8), metin: m, sayfa: 12)
        try await depo.kolayKaydet(Data("{\"b\":1}".utf8), metin: baska, sayfa: 0)
        #expect(await depo.kolay(metin: m, sayfa: 12) == Data("{\"a\":2}".utf8))
        #expect(FileManager.default.fileExists(atPath: kok.appendingPathComponent("kolay/\(m.uuidString)-0.json").path))
        try await depo.sil(metin: m)
        let kalan = try FileManager.default.contentsOfDirectory(atPath: kok.appendingPathComponent("kolay").path)
        #expect(!kalan.contains { $0.hasPrefix(m.uuidString) })
        #expect(kalan == ["\(baska.uuidString)-0.json"])
        #expect(await depo.kolay(metin: baska, sayfa: 0) == Data("{\"b\":1}".utf8))
        // Geçersiz JSON kenara alınır.
        try Data("{bozuk".utf8).write(to: kok.appendingPathComponent("kolay/\(baska.uuidString)-1.json"))
        #expect(await depo.kolay(metin: baska, sayfa: 1) == nil)
        let sonra = try FileManager.default.contentsOfDirectory(atPath: kok.appendingPathComponent("kolay").path)
        #expect(sonra.contains { $0.hasPrefix("\(baska.uuidString)-1.json.bozuk-") })
    }

    @Test func eskiMetinKolaysiz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let id = UUID()
        let eski = #"{"id":"\#(id.uuidString)","baslik":"eski","kaynak":"yapistirma","sayfalar":["a"],"eklenme":"2026-12-01T10:00:00Z","sonSayfa":0}"#
        try Data(eski.utf8).write(to: kok.appendingPathComponent("metinler/\(id.uuidString).json"))
        let okunan = try #require(await depo.metinler().first)
        #expect(okunan.id == id)
        #expect(okunan.kolayGorunum == nil)
        #expect(Metin(baslik: "y", kaynak: .yapistirma, sayfalar: []).kolayGorunum == nil)
        // Yazılan alan geri okunur.
        var m = okunan
        m.kolayGorunum = true
        try await depo.kaydet(m)
        #expect(await depo.metinler().first?.kolayGorunum == true)
    }

    @Test func eskiMetinAdressiz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let id = UUID()
        let eski = #"{"id":"\#(id.uuidString)","baslik":"eski","kaynak":"yapistirma","sayfalar":["a"],"eklenme":"2026-12-01T10:00:00Z","sonSayfa":0,"kolayGorunum":true}"#
        try Data(eski.utf8).write(to: kok.appendingPathComponent("metinler/\(id.uuidString).json"))
        let okunan = try #require(await depo.metinler().first)
        #expect(okunan.adres == nil)
        #expect(okunan.kolayGorunum == true)
        #expect(Metin(baslik: "y", kaynak: .baglanti, sayfalar: []).adres == nil)
        var m = okunan
        m.adres = "https://nos.nl/artikel/1"
        try await depo.kaydet(m)
        #expect(await (try Depo(kok: kok)).metinler().first?.adres == "https://nos.nl/artikel/1")
    }

    @Test func bozukKelimeDosyasiKenaraAlinir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try Data("{bozuk".utf8).write(to: kok.appendingPathComponent("kelimeler.json"))
        #expect(await depo.kelimeler().isEmpty)
        let adlar = try FileManager.default.contentsOfDirectory(atPath: kok.path)
        #expect(adlar.contains { $0.hasPrefix("kelimeler.json.bozuk-") })
        #expect(!adlar.contains("kelimeler.json"))
    }

    @Test func bozukMetinDosyasiKenaraAlinir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let dosya = kok.appendingPathComponent("metinler/\(UUID().uuidString).json")
        try Data("{bozuk".utf8).write(to: dosya)
        #expect(await depo.metinler().isEmpty)
        let adlar = try FileManager.default.contentsOfDirectory(atPath: kok.appendingPathComponent("metinler").path)
        #expect(adlar.contains { $0.contains(".json.bozuk-") })
    }

    @Test func eksikSvgNilDoner() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        #expect(await (try Depo(kok: kok)).svgOku("resimler/yok.svg") == nil)
    }

    @Test func svgGidipGelir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let yol = try await depo.svgYaz("<svg/>", ad: "a")
        #expect(yol == "resimler/a.svg")
        #expect(await depo.svgOku(yol) == "<svg/>")
        #expect(try await depo.svgYaz("<svg/>", ad: "b", klasor: "parcalar") == "parcalar/b.svg")
    }

    @Test func klasorOlusturmadanSvgYazilmaz() async throws {
        // R4-27: kare yazımı klasör yaratmaz; klasör yoksa `klasorYok`, diske hiçbir şey yazılmaz.
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let d = try Depo(kok: kok)
        let klasor = "hikayeler/\(UUID().uuidString)"
        await #expect(throws: DepoHatasi.self) { try await d.svgYaz("<svg/>", ad: "kare-1", klasor: klasor, klasorOlustur: false) }
        #expect(!FileManager.default.fileExists(atPath: kok.appendingPathComponent(klasor).path))
        #expect(!FileManager.default.fileExists(atPath: kok.appendingPathComponent("hikayeler").path))
        try await d.klasorYarat(klasor)
        let yol = try await d.svgYaz("<svg/>", ad: "kare-1", klasor: klasor, klasorOlustur: false)
        #expect(yol == "\(klasor)/kare-1.svg")
        #expect(await d.svgOku(yol) == "<svg/>")
        // Varsayılan eskisi gibi klasörü yaratır.
        #expect(try await d.svgYaz("<svg/>", ad: "a", klasor: "yeni/alt") == "yeni/alt/a.svg")
    }

    @Test func klasorYaratYalnizHikayeler() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let d = try Depo(kok: kok)
        for yol in ["resimler", "hikayeler/../resimler", "hikayeler", "hikayeler/", "/hikayeler/x", "hikayeler/./"] {
            await #expect(throws: DepoHatasi.self, "\(yol)") { try await d.klasorYarat(yol) }
        }
        let id = UUID().uuidString
        try await d.klasorYarat("hikayeler/\(id)")
        try await d.klasorYarat("hikayeler/\(id)")
        #expect(FileManager.default.fileExists(atPath: kok.appendingPathComponent("hikayeler/\(id)").path))
    }

    @Test func cozumVeKuyruk() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let id = UUID()
        #expect(await depo.cozum(metin: id, sayfa: 0) == nil)
        try await depo.cozumKaydet(Data("{\"a\":1}".utf8), metin: id, sayfa: 0)
        #expect(await depo.cozum(metin: id, sayfa: 0) == Data("{\"a\":1}".utf8))
        #expect(await depo.kuyruk() == nil)
        try await depo.kuyrukKaydet(Data("[]".utf8))
        #expect(await depo.kuyruk() == Data("[]".utf8))
    }

    @Test func atomikYazimYarimDosyaBirakmaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try await depo.kaydet(ornekKelime())
        try await depo.kaydet(Metin(id: UUID(), baslik: "m", kaynak: .baglanti, sayfalar: [],
                                eklenme: Date(), sonSayfa: 0))
        for url in tumDosyalar(kok) {
            let v = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard v.isRegularFile == true else { continue }
            #expect(!url.lastPathComponent.hasSuffix(".tmp"))
            #expect((v.fileSize ?? 0) > 0)
        }
    }

    @Test func anahtarAciklamasi() {
        #expect(KelimeAnahtari(lemma: "Ziekenhuis", anlamNo: 1).description == "ziekenhuis#1")
    }

    @Test func guvenliAd() {
        #expect(guvenliDosyaAdi("één#2") == "%C3%A9%C3%A9n%232")
    }

    @Test func parcaSimgesiYoluGuvenliAdla() {
        #expect(parcaSimgesiYolu("huis") == "parcalar/huis.svg")
        #expect(parcaSimgesiYolu("ont/") == "parcalar/ont%2F.svg")
    }

    @Test func yazmaHatasiFirlatilir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let klasor = kok.appendingPathComponent("metinler")
        try FileManager.default.removeItem(at: klasor)
        try Data("x".utf8).write(to: klasor)
        let m = Metin(id: UUID(), baslik: "m", kaynak: .dosya, sayfalar: [], eklenme: Date(), sonSayfa: 0)
        await #expect(throws: DepoHatasi.self) { try await depo.kaydet(m) }
        let r = kok.appendingPathComponent("resimler")
        try FileManager.default.removeItem(at: r)
        try Data("x".utf8).write(to: r)
        await #expect(throws: DepoHatasi.self) { try await depo.svgYaz("<svg/>", ad: "a") }
    }

    @Test(.enabled(if: getuid() != 0, "root'ta chmod etkisiz"))
    func okunamayanKelimeDosyasiUstuneYazilmaz() async throws {
        let kok = geciciKok()
        let depo = try Depo(kok: kok)
        let dosya = kok.appendingPathComponent("kelimeler.json")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: dosya.path)
            try? FileManager.default.removeItem(at: kok)
        }
        try await depo.kaydet(ornekKelime("huis"))
        let once = try Data(contentsOf: dosya)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: dosya.path)
        await #expect(throws: DepoHatasi.self) { try await depo.kaydet(ornekKelime("auto")) }
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: dosya.path)
        #expect(try Data(contentsOf: dosya) == once)
    }

    @Test func guncelleAtomikOkurYazar() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let k = ornekKelime()
        // yok -> oluştur
        let a = try await depo.guncelle(k.id) { $0 = k }
        #expect(a == k)
        // değiştir
        let b = try await depo.guncelle(k.id) { $0?.tur = .fiil }
        #expect(b?.tur == .fiil)
        #expect(await depo.kelime(k.id)?.tur == .fiil)
        // değişmedi -> aynı kayıt
        let c = try await depo.guncelle(k.id) { _ in }
        #expect(c == b)
        // sil
        let d = try await depo.guncelle(k.id) { $0 = nil }
        #expect(d == nil)
        #expect(await depo.kelime(k.id) == nil)
    }

    @Test func guncelleOkunamayanDosyayaYazmaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try await depo.kaydet(ornekKelime())
        // Dosyayı okunamaz yap: aynı yola klasör koy.
        let yol = kok.appendingPathComponent("kelimeler.json")
        try FileManager.default.removeItem(at: yol)
        try FileManager.default.createDirectory(at: yol, withIntermediateDirectories: true)
        await #expect(throws: DepoHatasi.self) {
            _ = try await depo.guncelle(ornekKelime().id) { $0?.tur = .fiil }
        }
    }

    @Test func cizimEkleBosAdiSecerVeKaydeder() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let id = KelimeAnahtari(lemma: "huis", anlamNo: 1)
        let t = Date(timeIntervalSince1970: 1_700_000_000)
        var yollar: [String] = []
        for _ in 0..<3 {
            yollar.append(try await depo.cizimEkle(
                id, svg: "<svg/>",
                olustur: { CizimKaydi(dosya: $0, teknik: "t", sahne: "s", kopru: nil, tarih: t) },
                yeni: { KelimeKaydi(id: id, tur: .isim, eklenme: t) }))
        }
        #expect(Set(yollar).count == 3)
        #expect(yollar.allSatisfy { $0.hasPrefix("resimler/huis-1") && $0.hasSuffix(".svg") })
        let kayit = await depo.kelime(id)
        #expect(kayit?.cizimler.map(\.dosya) == yollar)
        for y in yollar { #expect(await depo.svgOku(y) == "<svg/>") }
        // Var olan dosya (kayıtta olmasa da) ezilmez.
        let eski = try await depo.svgYaz("ESKI", ad: "huis-1-4")
        let yeni = try await depo.cizimEkle(
            id, svg: "<svg/>",
            olustur: { CizimKaydi(dosya: $0, teknik: "t", sahne: "s", kopru: nil, tarih: t) },
            yeni: { KelimeKaydi(id: id, tur: .isim, eklenme: t) })
        #expect(yeni != eski)
        #expect(await depo.svgOku(eski) == "ESKI")
    }

    @Test func yanlisAnahtarliKayitReddedilir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let a = KelimeAnahtari(lemma: "a", anlamNo: 1), b = KelimeAnahtari(lemma: "b", anlamNo: 1)
        let t = Date(timeIntervalSince1970: 1_700_000_000)
        await #expect(throws: DepoHatasi.self) {
            _ = try await depo.guncelle(a) { $0 = KelimeKaydi(id: b, tur: .isim, eklenme: t) }
        }
        await #expect(throws: DepoHatasi.self) {
            _ = try await depo.cizimEkle(
                a, svg: "<svg/>",
                olustur: { CizimKaydi(dosya: $0, teknik: "t", sahne: "s", kopru: nil, tarih: t) },
                yeni: { KelimeKaydi(id: b, tur: .isim, eklenme: t) })
        }
        #expect(await depo.kelimeler().isEmpty)
        #expect(await depo.svgOku("resimler/a-1-1.svg") == nil)
    }

    // MARK: Konum kaydı (R4-19)

    private func kitap() -> Metin {
        Metin(baslik: "Ayşes week", kaynak: .epub, sayfalar: (0..<9).map { "Sayfa \($0)." },
              eklenme: Date(timeIntervalSince1970: 1_700_000_000),
              bolumler: [MetinBolumu(baslik: "Een", ilkSayfa: 0), MetinBolumu(baslik: "Twee", ilkSayfa: 4)])
    }

    @Test func konumKaydiMetneUygulanir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let m = kitap()
        try await depo.kaydet(m)
        let metinDosyasi = kok.appendingPathComponent("metinler/\(m.id.uuidString).json")
        let once = try Data(contentsOf: metinDosyasi)
        try await depo.konumKaydet(MetinKonumu(sonSayfa: 5, kolayGorunum: true), metin: m.id)
        #expect(try Data(contentsOf: metinDosyasi) == once)
        #expect(FileManager.default.fileExists(
            atPath: kok.appendingPathComponent("konumlar/\(m.id.uuidString).json").path))
        let okunan = try #require(await Depo(kok: kok).metinler().first)
        #expect(okunan.sonSayfa == 5)
        #expect(okunan.kolayGorunum == true)
        #expect(okunan.bolumler == m.bolumler)
        // Yeni konum öncekinin üstüne yazılır.
        try await depo.konumKaydet(MetinKonumu(sonSayfa: 2, kolayGorunum: nil), metin: m.id)
        let ikinci = try #require(await depo.metinler().first)
        #expect(ikinci.sonSayfa == 2)
        #expect(ikinci.kolayGorunum == nil)
    }

    @Test func konumSayfaAraligindaKirpilir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let m = kitap()
        try await depo.kaydet(m)
        try await depo.konumKaydet(MetinKonumu(sonSayfa: 999, kolayGorunum: false), metin: m.id)
        #expect(await depo.metinler().first?.sonSayfa == 8)
        try await depo.konumKaydet(MetinKonumu(sonSayfa: -3, kolayGorunum: false), metin: m.id)
        #expect(await depo.metinler().first?.sonSayfa == 0)
    }

    @Test func silmeKonumuDaSiler() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let m = kitap()
        try await depo.kaydet(m)
        try await depo.konumKaydet(MetinKonumu(sonSayfa: 3, kolayGorunum: nil), metin: m.id)
        try await depo.sil(metin: m.id)
        #expect(!FileManager.default.fileExists(
            atPath: kok.appendingPathComponent("konumlar/\(m.id.uuidString).json").path))
        // Aynı kimlikle yeniden kaydedilen metin eski konumu almaz.
        try await depo.kaydet(m)
        #expect(await depo.metinler().first?.sonSayfa == 0)
    }
}

/// Eşzamanlı yardımcı: macOS'ta `NSEnumerator` yineleyicisi async bağlamda kullanılamaz.
private func tumDosyalar(_ kok: URL) -> [URL] {
    guard let e = FileManager.default.enumerator(at: kok, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
    else { return [] }
    var sonuc: [URL] = []
    for case let url as URL in e { sonuc.append(url) }
    return sonuc
}
