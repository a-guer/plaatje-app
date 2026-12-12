#if os(macOS)
import Foundation
import PlaatjeCore
import Testing
@testable import Plaatje

/// Çeviri baloncuğu açıkken cümle vurgusunu taşıyan akış öğeleri: cümlenin sözcükleri ve noktalaması;
/// cümleyi bitiren belirteçte boşluktan sonraki açılan tırnak sonraki cümleye aittir.
@Suite struct CumleVurgusuTests {
    private func vurgulu(_ metin: String, iceren kelime: String) -> [String] {
        let b = belirtecle(metin)
        let parcalar = resimliMetin(belirtecler: b, cozum: nil, kelimeler: [:])
        let ogeler = akisOgeleri(parcalar)
        guard let i = b.firstIndex(where: { $0.metin == kelime }),
              let aralik = cumleAraligi(iceren: i, belirtecler: b) else { return [] }
        let secilen = cumleVurgusu(ogeler, parcalar: parcalar, aralik: aralik)
        return ogeler.indices.filter { secilen.contains($0) }.map { ogeler[$0].metin }
    }

    @Test func acilanTirnakSonrakiCumleye() {
        let metin = "Het regent. „Wie durft?” vraagt hij."
        #expect(vurgulu(metin, iceren: "regent") == ["Het", "regent", "."])
        #expect(vurgulu(metin, iceren: "durft") == ["„", "Wie", "durft", "?”"])
        #expect(vurgulu(metin, iceren: "hij") == ["vraagt", "hij", "."])
    }

    @Test func cumleIcindekiNoktalama() {
        #expect(vurgulu("hij — en zij, samen.", iceren: "en") == ["hij", "—", "en", "zij", ",", "samen", "."])
    }

    @Test func paragrafSonundakiNokta() {
        #expect(vurgulu("Het regent hard.\n\nIn de klas.", iceren: "hard") == ["Het", "regent", "hard", "."])
        #expect(vurgulu("Het regent hard.\n\nIn de klas.", iceren: "klas") == ["In", "de", "klas", "."])
    }
}
#endif
