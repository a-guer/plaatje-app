import Testing
import Foundation
@testable import PlaatjeCore

private func yanit(_ s: String) -> String { #"{"ceviri":"\#(s)"}"# }

private func kur(_ g: SahteGonderici?) throws -> (CeviriDefteri, Depo, URL) {
    let kok = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let depo = try Depo(kok: kok)
    return (CeviriDefteri(depo: depo, gonderici: { g }), depo, kok)
}

private struct DosyaGorunumu: Decodable {
    struct Kayit: Decodable { let cumle: String; let ceviri: String; let tarih: Date }
    let surum: Int
    let kayitlar: [String: Kayit]
}

private func oku(_ kok: URL) throws -> DosyaGorunumu {
    let d = JSONDecoder()
    d.dateDecodingStrategy = .iso8601
    return try d.decode(DosyaGorunumu.self, from: Data(contentsOf: kok.appendingPathComponent("ceviriler.json")))
}

@Suite struct CeviriTests {
    @Test func istekBicimi() throws {
        let i = CeviriIstemi.istek(cumle: "Het regent.", baglam: "Vandaag is het koud. Het regent.")
        #expect(i.model == "claude-haiku-5-5")
        #expect(i.efor == "low")
        #expect(i.dusunme == true)
        #expect(i.maxTokens == 2000)
        #expect(i.zamanAsimi == .seconds(30))
        #expect(CeviriIstemi.zamanAsimi == .seconds(30))
        guard case .nesne(let s)? = i.jsonSema, case .dizi(let gerekli)? = s["required"] else {
            Issue.record("şema nesne değil"); return
        }
        #expect(gerekli == [.yazi("ceviri")])
        for cumle in [
            "Sen Hollandacadan Türkçeye çeviri yapan bir çevirmensin.",
            "Yalnızca verilen cümleyi doğal ve sade Türkçeye çevir; paragrafı yalnız anlamı netleştirmek için kullan.",
            "Açıklama, not ya da tırnak ekleme.",
            "Yalnızca şemaya uyan JSON döndür.",
        ] { #expect(i.system.contains(cumle), "\(cumle)") }
        #expect(i.kullanici == "Cümle:\nHet regent.\n\nParagraf:\nVandaag is het koud. Het regent.")
    }

    @Test func ayristirma() throws {
        #expect(try CeviriIstemi.ayristir(#"{"ceviri":"“Yağmur yağıyor.”"}"#) == "Yağmur yağıyor.")
        #expect(try CeviriIstemi.ayristir(#"{"ceviri":"  „Yağmur” "}"#) == "Yağmur")
        #expect(throws: YZHatasi.bicim) { try CeviriIstemi.ayristir(#"{"ceviri":"  "}"#) }
        #expect(throws: YZHatasi.bicim) { try CeviriIstemi.ayristir(#"{"ceviri":"“”"}"#) }
        #expect(throws: YZHatasi.bicim) { try CeviriIstemi.ayristir("düz yazı") }
        let uzun = Array(repeating: "kelime", count: 100).joined(separator: " ")  // 699 karakter
        let k = try CeviriIstemi.ayristir(yanit(uzun))
        #expect(k.count <= 601)
        #expect(k.hasSuffix("…"))
        #expect(k.dropLast().hasSuffix("kelime"))
        let bosluksuz = try CeviriIstemi.ayristir(yanit(String(repeating: "a", count: 700)))
        #expect(bosluksuz.count == 601 && bosluksuz.hasSuffix("…"))
    }

    @Test func yalnizSarmalayanTirnakAtilir() throws {
        func ceviri(_ metin: String) throws -> String {
            let json = String(decoding: try JSONEncoder().encode(["ceviri": metin]), as: UTF8.self)
            return try CeviriIstemi.ayristir(json)
        }
        // Bütün metni saran eş bir çift atılır.
        for (girdi, beklenen) in [("\"Yağmur yağıyor.\"", "Yağmur yağıyor."), ("“Gel.”", "Gel."),
                                  ("„Gel.”", "Gel."), ("„Gel.“", "Gel."), ("«Gel.»", "Gel."), ("»Gel.«", "Gel."),
                                  (" \n“ Gel. ” ", "Gel.")] {
            #expect(try ceviri(girdi) == beklenen, "\(girdi)")
        }
        // Diyalog: tırnaklar metnin bir parçası, olduğu gibi kalır.
        for girdi in ["\"Gel,\" dedi.", "“Gel,” dedi.", "„Gel,” dedi ze.", "\"Gel,\" dedi. \"Git.\"",
                      "Annem \"gel\" dedi", "“Gel” ve “git”", "'s-Hertogenbosch'a gittik.", "'Gel' dedi.",
                      "«Gel» dedi, «git» dedi."] {
            #expect(try ceviri(girdi) == girdi, "\(girdi)")
        }
        // Eşleşmeyen tırnaklar atılmaz.
        #expect(try ceviri("“Gel.«") == "“Gel.«")
        #expect(throws: YZHatasi.bicim) { try ceviri("\"\"") }
    }

    @Test func anahtarNormallesir() {
        #expect(cumleAnahtari("Het  regent.\n") == cumleAnahtari("Het regent."))
        #expect(cumleAnahtari("e\u{301}e\u{301}n") == cumleAnahtari("één"))
        #expect(cumleAnahtari("Het regent.") != cumleAnahtari("Het sneeuwt."))
        #expect(cumleAnahtari("x").count == 16)
    }

    @Test func onbellektenAgaGitmez() async throws {
        let g = SahteGonderici([.success(yanit("Yağmur yağıyor."))])
        let (d, depo, _) = try kur(g)
        #expect(await d.onbellekte("Het regent.") == nil)
        let a = try await d.cevir("Het regent.", baglam: "Het regent.")
        #expect(a == "Yağmur yağıyor.")
        let yeni = CeviriDefteri(depo: depo, gonderici: { g })
        #expect(await yeni.onbellekte("Het  regent. ") == "Yağmur yağıyor.")
        let b = try await yeni.cevir("Het regent.", baglam: "başka paragraf")
        #expect(b == a)
        #expect(g.cagri == 1)
    }

    @Test func ayniCumleTekCagri() async throws {
        let g = SahteGonderici([.success(yanit("Yağmur yağıyor."))], gecikme: .milliseconds(150))
        let (d, _, _) = try kur(g)
        async let a = d.cevir("Het regent.", baglam: "x")
        async let b = d.cevir("Het regent.", baglam: "x")
        let (x, y) = try await (a, b)
        #expect(x == "Yağmur yağıyor." && y == x)
        #expect(g.cagri == 1)
    }

    @Test func gondericiYoksaAyarYok() async throws {
        let (d, _, kok) = try kur(nil)
        await #expect(throws: YZHatasi.ayarYok) { try await d.cevir("Het regent.", baglam: "x") }
        #expect(!FileManager.default.fileExists(atPath: kok.appendingPathComponent("ceviriler.json").path))
    }

    @Test func hataYazilmazVeBicimDosyasi() async throws {
        let g = SahteGonderici([.failure(YZHatasi.baglantiYok), .success(yanit("Yağmur yağıyor."))])
        let (d, _, kok) = try kur(g)
        await #expect(throws: YZHatasi.baglantiYok) { try await d.cevir("Het regent.", baglam: "x") }
        #expect(await d.onbellekte("Het regent.") == nil)
        _ = try await d.cevir("Het regent.", baglam: "x")
        let f = try oku(kok)
        #expect(f.surum == 1)
        #expect(f.kayitlar[cumleAnahtari("Het regent.")]?.cumle == "Het regent.")
        #expect(f.kayitlar[cumleAnahtari("Het regent.")]?.ceviri == "Yağmur yağıyor.")
    }

    @Test func sinirdaEskilerAtilir() async throws {
        let g = SahteGonderici([.success(yanit("Yeni."))])
        let (d, depo, kok) = try kur(g)
        let temel = Date(timeIntervalSince1970: 1_600_000_000)
        struct K: Encodable { let cumle: String; let ceviri: String; let tarih: Date }
        struct D: Encodable { let surum: Int; let kayitlar: [String: K] }
        var tum: [String: K] = [:]
        for i in 0...CeviriDefteri.enFazlaKayit {  // 5.001 kayıt
            tum["k\(i)"] = K(cumle: "c\(i)", ceviri: "t\(i)", tarih: temel.addingTimeInterval(Double(i)))
        }
        try await depo.dosyaKaydet(Depo.kodlayici().encode(D(surum: 1, kayitlar: tum)), .ceviriler)
        _ = try await d.cevir("Het regent.", baglam: "x")
        let f = try oku(kok)
        #expect(f.kayitlar.count == CeviriDefteri.enFazlaKayit)
        #expect(f.kayitlar["k0"] == nil)
        #expect(f.kayitlar["k1"] == nil)  // 5.002 kayıttan en eski ikisi atılır
        #expect(f.kayitlar["k2"] != nil)
        #expect(f.kayitlar[cumleAnahtari("Het regent.")]?.ceviri == "Yeni.")
    }

    @Test func bozukDosyaKenaraAlinir() async throws {
        let g = SahteGonderici([.success(yanit("Yağmur yağıyor."))])
        let (d, depo, kok) = try kur(g)
        try await depo.dosyaKaydet(Data(#"{"surum":1,"kayitlar":3}"#.utf8), .ceviriler)
        #expect(await d.onbellekte("Het regent.") == nil)
        let c = try await d.cevir("Het regent.", baglam: "x")
        #expect(c == "Yağmur yağıyor.")
        let adlar = try FileManager.default.contentsOfDirectory(atPath: kok.path)
        #expect(adlar.contains { $0.hasPrefix("ceviriler.json.bozuk-") })
        #expect(try oku(kok).kayitlar.count == 1)
    }

    /// R3-0: var olup okunamayan dosyanın üstüne yazılmaz. Dosya 0o000 yapılır; okuma hatası yutulup
    /// boş dosyayla devam edilseydi atomik yazma (yeniden adlandırma) dosyayı değiştirirdi.
    @Test(.enabled(if: getuid() != 0, "root'ta chmod etkisiz"))
    func okunamayanDosyaUstuneYazilmaz() async throws {
        let g = SahteGonderici([.success(yanit("Yağmur yağıyor."))])
        let (d, depo, kok) = try kur(g)
        let yol = kok.appendingPathComponent("ceviriler.json")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: yol.path)
            try? FileManager.default.removeItem(at: kok)
        }
        try await depo.dosyaKaydet(Data(#"{"surum":1,"kayitlar":{}}"#.utf8), .ceviriler)
        let once = try Data(contentsOf: yol)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: yol.path)
        let c = try await d.cevir("Het regent.", baglam: "x")
        #expect(c == "Yağmur yağıyor.")
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: yol.path)
        #expect(try Data(contentsOf: yol) == once)
        let adlar = try FileManager.default.contentsOfDirectory(atPath: kok.path)
        #expect(!adlar.contains { $0.hasPrefix("ceviriler.json.bozuk-") })
    }

    /// Daha yeni sürümlü dosya sürüm 1 olarak yeniden yazılmaz (okunamıyor sayılır); çeviri yine döner.
    @Test func yeniSurumluDosyaKorunur() async throws {
        let g = SahteGonderici([.success(yanit("Yağmur yağıyor."))])
        let (d, depo, kok) = try kur(g)
        let yeni = Data(#"{"surum":2,"kayitlar":{}}"#.utf8)
        try await depo.dosyaKaydet(yeni, .ceviriler)
        let c = try await d.cevir("Het regent.", baglam: "x")
        #expect(c == "Yağmur yağıyor.")
        #expect(try Data(contentsOf: kok.appendingPathComponent("ceviriler.json")) == yeni)
    }
}
