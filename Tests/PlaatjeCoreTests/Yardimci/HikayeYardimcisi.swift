import Foundation
@testable import PlaatjeCore

/// Hikâye testlerinin ortak takvimi: `Europe/Amsterdam`, gregoryen.
let hikayeTakvimi: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
    return c
}()

/// Amsterdam saatiyle bir an.
func hikayeAni(_ y: Int, _ ay: Int, _ g: Int, _ sa: Int = 12, _ dk: Int = 0) -> Date {
    hikayeTakvimi.date(from: DateComponents(year: y, month: ay, day: g, hour: sa, minute: dk))!
}

/// Ortak `simdi`: 2026-12-11 12:00.
let hikayeSimdi = hikayeAni(2026, 12, 11)

/// Dört kareli bir test hikâyesi. Tarihler tam saniyedir: ISO 8601 gidiş-dönüşünde eşit kalır.
func testHikayesi(id: UUID = UUID(), gun: String = "2026-12-11", olusturma: Date = hikayeSimdi,
                  kareler: [String] = ["Het regent.", "Op het bord staat een vergelijking.",
                                       "Ayşe pakt het krijt.", "Opgelost!"],
                  kelimeler: [String] = ["regenen", "bord", "vergelijking", "krijt"],
                  okundu: Date? = nil, cozum: SayfaCozumu? = nil) -> Hikaye {
    Hikaye(id: id, gun: gun, olusturma: olusturma, baslik: "Krijt", baslikTr: "Tebeşir",
           kareler: kareler.map { HikayeKaresi(nl: $0, tr: "tr: \($0)", sahne: "sahne: \($0)") },
           kelimeler: kelimeler.map { KelimeAnahtari(lemma: $0, anlamNo: 1) },
           pencere: HikayeKurali.yakinGun, altyaziCozumu: cozum, okundu: okundu)
}

/// Dört kelimelik bir seçim (son 7 gün).
func testSecimi() -> HikayeSecimi {
    HikayeSecimi(kelimeler: ["fiets", "bord", "kat", "krijt"].enumerated().map { i, l in
        HikayeKelimesi(anahtar: KelimeAnahtari(lemma: l, anlamNo: 1), tur: .isim, artikel: .de,
                       anlam: "anlam-\(l)", ilkBakis: hikayeSimdi.addingTimeInterval(-Double(i + 1) * 86_400))
    }, pencere: HikayeKurali.yakinGun)
}
