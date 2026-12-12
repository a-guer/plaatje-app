import Foundation
import Testing
@testable import PlaatjeCore

/// Sınamalar için hikâye yanıtı: `kareler` her biri `(nl, kelimeler)`.
func hikayeYaniti(baslik: String = "Ayşe en de fiets", baslikTr: String = "Ayşe ve bisiklet",
                  kareler: [(String, [Int])] = [("Ayşe fietst naar de markt.", [1, 2]),
                                                ("Het regent hard.", [3]),
                                                ("Ze pakt haar regenjas en fietst verder.", [4, 2]),
                                                ("Nu is ze nat, maar blij!", [])],
                  sahne: String = "Ayşe sarı yağmurluğuyla bisiklete biniyor.") -> String {
    let nesne: [String: Any] = [
        "baslik": baslik,
        "baslikTr": baslikTr,
        "kareler": kareler.map { nl, k in ["nl": nl, "tr": "tr: \(nl)", "sahne": sahne, "kelimeler": k] as [String: Any] },
    ]
    let veri = try! JSONSerialization.data(withJSONObject: nesne, options: [.sortedKeys])
    return String(decoding: veri, as: UTF8.self)
}

@Suite struct HikayeIstemiTests {
    private func fnv1a(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return h
    }

    private func secim(_ kelimeler: [HikayeKelimesi]) -> HikayeSecimi {
        HikayeSecimi(kelimeler: kelimeler, pencere: HikayeKurali.yakinGun)
    }

    private func kelime(_ lemma: String, _ tur: SozcukTuru, _ artikel: Artikel?, _ anlam: String) -> HikayeKelimesi {
        HikayeKelimesi(anahtar: KelimeAnahtari(lemma: lemma, anlamNo: 1), tur: tur, artikel: artikel, anlam: anlam,
                       ilkBakis: hikayeSimdi)
    }

    @Test func sistemParmakIzi() {
        #expect(HikayeIstemi.sistem.utf8.count == 1180)
        #expect(fnv1a(HikayeIstemi.sistem) == 0xc979268685ecd306)
    }

    @Test func istekAlanlari() {
        let i = HikayeIstemi.istek(secim: testSecimi())
        #expect(i.model == "claude-sonnet-5-5")
        #expect(i.maxTokens == 8000)
        #expect(i.efor == "medium")
        #expect(i.dusunme == false)
        #expect(i.zamanAsimi == .seconds(120))
        #expect(i.system == HikayeIstemi.sistem)
        #expect(i.jsonSema != nil)
        #expect(i.jsonSema == HikayeIstemi.sema)
    }

    @Test func kullaniciIletisi() {
        let i = HikayeIstemi.istek(secim: secim([
            kelime("fietsen", .fiil, nil, "bisiklete binmek"),
            kelime("regenjas", .isim, .de, "yağmurluk"),
        ]))
        #expect(i.kullanici == "Kelimeler:\n1. fietsen (fiil): bisiklete binmek\n2. regenjas (isim, de): yağmurluk")
    }

    @Test func turAdlari() {
        #expect(HikayeIstemi.turAdi(.isim) == "isim")
        #expect(HikayeIstemi.turAdi(.fiil) == "fiil")
        #expect(HikayeIstemi.turAdi(.sifat) == "sıfat")
        #expect(HikayeIstemi.turAdi(.zarf) == "zarf")
        for t: SozcukTuru in [.islev, .ozelAd, .sayi, .diger] { #expect(HikayeIstemi.turAdi(t) == "diğer") }
    }

    @Test func semaKareSinirsiz() throws {
        let json = String(decoding: try JSONEncoder().encode(HikayeIstemi.sema), as: UTF8.self)
        #expect(!json.contains("minItems"))
        #expect(!json.contains("maxItems"))
        guard case .nesne(let kok) = HikayeIstemi.sema,
              case .nesne(let ozellikler)? = kok["properties"],
              case .nesne(let kareler)? = ozellikler["kareler"],
              case .nesne(let oge)? = kareler["items"],
              case .nesne(let kareOzellik)? = oge["properties"],
              case .nesne(let numaralar)? = kareOzellik["kelimeler"] else {
            Issue.record("şema yapısı beklenmedik"); return
        }
        #expect(kok["required"] == .dizi(["baslik", "baslikTr", "kareler"].map(JSONDegeri.yazi)))
        #expect(kok["additionalProperties"] == .mantik(false))
        #expect(kareler["type"] == .yazi("array"))
        #expect(oge["required"] == .dizi(["nl", "tr", "sahne", "kelimeler"].map(JSONDegeri.yazi)))
        #expect(oge["additionalProperties"] == .mantik(false))
        #expect(numaralar["items"] == .nesne(["type": .yazi("integer")]))
    }

    @Test func ayristirmaGecerli() throws {
        let t = try HikayeIstemi.ayristir(hikayeYaniti(), kelimeSayisi: 5)
        #expect(t.baslik == "Ayşe en de fiets")
        #expect(t.baslikTr == "Ayşe ve bisiklet")
        #expect(t.kareler.count == 4)
        #expect(t.kareler[0] == HikayeKaresi(nl: "Ayşe fietst naar de markt.", tr: "tr: Ayşe fietst naar de markt.",
                                             sahne: "Ayşe sarı yağmurluğuyla bisiklete biniyor."))
        #expect(t.kullanilan == [1, 2, 3, 4])
    }

    @Test func ayristirmaKurallari() throws {
        func bicim(_ m: String, _ n: Int = 5, _ ad: Comment) {
            #expect(throws: YZHatasi.bicim, ad) { try HikayeIstemi.ayristir(m, kelimeSayisi: n) }
        }
        let dort: [(String, [Int])] = [("Een.", [1, 2]), ("Twee.", [3]), ("Drie.", [4]), ("Vier.", [])]
        bicim("bozuk", 5, "JSON değil")
        bicim(hikayeYaniti(kareler: Array(dort.prefix(3))), 5, "3 kare")
        bicim(hikayeYaniti(kareler: dort + [("Vijf.", [5])]), 5, "5 kare")
        bicim(hikayeYaniti(kareler: [("  \n ", [1, 2])] + dort.dropFirst()), 5, "boş nl")
        bicim(hikayeYaniti(kareler: dort, sahne: " "), 5, "boş sahne")
        bicim(hikayeYaniti(kareler: [(String(repeating: "a", count: 241), [1, 2])] + dort.dropFirst()), 5, "241 karakter")
        bicim(hikayeYaniti(kareler: [("Een.", [1, 2]), ("Twee.", [3]), ("Drie.", [3, 1]), ("Vier.", [])]), 5,
              "5 kelimede 3 numara")
        bicim(hikayeYaniti(baslik: "  "), 5, "boş başlık")

        // 240 karakter sınırdadır.
        let sinir = try HikayeIstemi.ayristir(
            hikayeYaniti(kareler: [(String(repeating: "a", count: 240), [1, 2])] + dort.dropFirst()), kelimeSayisi: 5)
        #expect(sinir.kareler[0].nl.count == 240)

        // Kelime sayısı 3 iken üç farklı numara yeter (min(4, n)).
        let uc = try HikayeIstemi.ayristir(
            hikayeYaniti(kareler: [("Een.", [1]), ("Twee.", [2]), ("Drie.", [3]), ("Vier.", [])]), kelimeSayisi: 3)
        #expect(uc.kullanilan == [1, 2, 3])

        // Satır sonları boşluğa çevrilir; baş ve son kırpılır.
        let satir = try HikayeIstemi.ayristir(
            hikayeYaniti(kareler: [(" Het regent.\nAyşe lacht. ", [1, 2])] + dort.dropFirst()), kelimeSayisi: 5)
        #expect(satir.kareler[0].nl == "Het regent. Ayşe lacht.")

        // Aralık dışı numaralar atılır; tekrarlar bir kez sayılır, ilk geçiş sırasıyla.
        let disari = try HikayeIstemi.ayristir(
            hikayeYaniti(kareler: [("Een.", [7, 2]), ("Twee.", [0, 4, 2]), ("Drie.", [1, -1]), ("Vier.", [3, 5])]),
            kelimeSayisi: 5)
        #expect(disari.kullanilan == [2, 4, 1, 3, 5])
        // Atılan 7 sayılmaz: geriye yalnız 3 farklı geçerli numara kalırsa biçim hatası.
        bicim(hikayeYaniti(kareler: [("Een.", [7, 2]), ("Twee.", [7]), ("Drie.", [1]), ("Vier.", [3])]), 5,
              "7 atılınca 3 numara")

        // Başlık kırpılır ve en çok 60 karakter tutulur.
        let uzun = try HikayeIstemi.ayristir(hikayeYaniti(baslik: "  " + String(repeating: "b", count: 70) + " "),
                                             kelimeSayisi: 5)
        #expect(uzun.baslik == String(repeating: "b", count: 60))
    }

    @Test func getirBicimdeBirKezDener() async throws {
        let g = SahteGonderici([.success("bozuk"), .success(hikayeYaniti())])
        let t = try await HikayeIstemi.getir(secim: testSecimi(), gonderici: g)
        #expect(t.kareler.count == 4)
        #expect(g.cagri == 2)
        #expect(g.istekler.allSatisfy { $0.model == "claude-sonnet-5-5" })
    }
}
