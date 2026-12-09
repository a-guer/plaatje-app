import Foundation

public struct Belirtec: Equatable, Codable, Sendable {
    public let metin: String
    public let kelimeMi: Bool

    public init(metin: String, kelimeMi: Bool) {
        self.metin = metin
        self.kelimeMi = kelimeMi
    }
}

/// Metni belirteçlere böler; belirteçler art arda eklenince özgün metni verir.
public func belirtecle(_ sayfa: String) -> [Belirtec] {
    func harfVeyaRakam(_ c: Character) -> Bool { c.isLetter || c.isNumber }
    func sozcukIci(_ c: Character) -> Bool { harfVeyaRakam(c) || c == "'" || c == "’" || c == "-" }

    let karakterler = Array(sayfa)
    var sonuc: [Belirtec] = []
    var digerler = ""
    var i = 0
    while i < karakterler.count {
        guard harfVeyaRakam(karakterler[i]) else {
            digerler.append(karakterler[i])
            i += 1
            continue
        }
        var son = i
        while son < karakterler.count, sozcukIci(karakterler[son]) { son += 1 }
        // Sondaki ' ve - sözcüğe dahil değil.
        var bitis = son
        while bitis > i + 1, !harfVeyaRakam(karakterler[bitis - 1]) { bitis -= 1 }
        if !digerler.isEmpty {
            sonuc.append(Belirtec(metin: digerler, kelimeMi: false))
            digerler = ""
        }
        let parca = karakterler[i..<bitis]
        sonuc.append(Belirtec(metin: String(parca), kelimeMi: parca.contains { $0.isLetter }))
        digerler = String(karakterler[bitis..<son])
        i = son
    }
    if !digerler.isEmpty { sonuc.append(Belirtec(metin: digerler, kelimeMi: false)) }
    return sonuc
}
