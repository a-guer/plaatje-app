import Testing
@testable import PlaatjeCore

@Test func bosMetinSayfasiz() { #expect(sayfalaraBol("  \n\t ") == []) }

@Test func uzunMetinKelimeOrtasindanBolunmez() {
    let metin = Array(repeating: "Ayşe fietst naar school.", count: 12_500).joined(separator: " ") // 50.000 kelime
    let sayfalar = sayfalaraBol(metin)
    #expect(sayfalar.joined(separator: " ").split(separator: " ").count == 50_000)
    #expect(sayfalar.allSatisfy { $0.hasSuffix(".") })
    #expect(sayfalar.allSatisfy { $0.split(separator: " ").count <= 260 })
}

@Test func paragrafSinirinaYaslanir() {
    let p1 = Array(repeating: "Een zin.", count: 100).joined(separator: " ")
    let p2 = Array(repeating: "Twee zin.", count: 100).joined(separator: " ")
    #expect(sayfalaraBol(p1 + "\n\n" + p2, hedefKelime: 220) == [p1, p2])
    #expect(sayfalaraBol(p1 + "\n\n" + p2, hedefKelime: 500).count == 1)
}

@Test func cumleSonsuzDevCumleSozcukSinirindaBolunur() {
    let metin = Array(repeating: "woord", count: 1000).joined(separator: " ")
    let sayfalar = sayfalaraBol(metin, hedefKelime: 220)
    #expect(sayfalar.joined(separator: " ") == metin)
    #expect(sayfalar.allSatisfy { $0.split(separator: " ").count <= 264 })
}
