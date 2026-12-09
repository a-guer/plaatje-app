import Testing
@testable import PlaatjeCore

@Test func ozgunMetniKorur() {
    let s = "Het regent. Ayşe fietst naar school, zo'n 3 km!"
    #expect(belirtecle(s).map(\.metin).joined() == s)
}

@Test func kelimeleriAyirir() {
    #expect(belirtecle("auto's e-mail één coördinaat 2026").filter(\.kelimeMi).map(\.metin)
            == ["auto's", "e-mail", "één", "coördinaat"])
}

@Test func sondakiKesmeVeTireSozcugeDahilDegil() {
    let t = belirtecle("huis- en 'kat' ")
    #expect(t.filter(\.kelimeMi).map(\.metin) == ["huis", "en", "kat"])
    #expect(t.map(\.metin).joined() == "huis- en 'kat' ")
}

@Test func kivrikKesmeIsaretiSozcugunParcasi() {
    #expect(belirtecle("auto’s zo’n").filter(\.kelimeMi).map(\.metin) == ["auto’s", "zo’n"])
    let t = belirtecle("‘kat’ huis’ ")
    #expect(t.filter(\.kelimeMi).map(\.metin) == ["kat", "huis"])
    #expect(t.map(\.metin).joined() == "‘kat’ huis’ ")
}
