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
}

/// Eşzamanlı yardımcı: macOS'ta `NSEnumerator` yineleyicisi async bağlamda kullanılamaz.
private func tumDosyalar(_ kok: URL) -> [URL] {
    guard let e = FileManager.default.enumerator(at: kok, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
    else { return [] }
    var sonuc: [URL] = []
    for case let url as URL in e { sonuc.append(url) }
    return sonuc
}
