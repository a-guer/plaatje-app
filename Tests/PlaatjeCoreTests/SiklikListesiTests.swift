import Foundation
import Testing
@testable import PlaatjeCore

/// Depo kökü: bu dosya Tests/PlaatjeCoreTests/ altındadır.
private let depoKoku = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
private let listeURL = depoKoku.appendingPathComponent("veri/siklik/nl-siklik.txt")

private func gercekListe() throws -> SiklikListesi { try SiklikListesi.yukle(listeURL) }

@Test func listeBicimi() throws {
    let liste = try gercekListe()
    #expect(liste.sayi == 20_000)
    #expect(liste.kelime(sira: 1) == "ik")
    #expect((1...5).compactMap { liste.kelime(sira: $0) } == ["ik", "je", "het", "de", "dat"])
    #expect(liste.kelime(sira: 0) == nil)
    #expect(liste.kelime(sira: 20_001) == nil)
}

@Test func lemmalasmis() throws {
    let liste = try gercekListe()
    #expect(liste.sira("lopen") != nil)
    #expect(liste.sira("loopt") == nil)
    #expect(liste.sira("mooie") == nil)
    #expect(liste.sira("tafels") == nil)
    #expect(liste.sira("tafel") != nil)
    #expect(liste.sira("tucker") == nil)
    #expect(liste.sira("sir") == nil)
    // Plan 2 son düzeltmesi: çekimli biçimler lemmaya katlandı, sızan yabancı kelimeler ve gürültü çıktı.
    for bicim in ["werkten", "gebruikten", "stuurde", "vaders", "moeders", "geholpen", "gesloten", "mensen"] {
        #expect(liste.sira(bicim) == nil, "\(bicim) katlanmalıydı")
    }
    for lemma in ["werken", "gebruiken", "sturen", "vader", "moeder", "helpen", "sluiten", "mens"] {
        #expect(liste.sira(lemma) != nil, "\(lemma) listede olmalı")
    }
    for gurultu in ["alchemist", "deux", "femme", "deer", "cheerio", "señor", "cutter", "bv", "mp", "pk"] {
        #expect(liste.sira(gurultu) == nil, "\(gurultu) listeden çıkmalıydı")
    }
}

/// R2-36 (Plan 2 yeniden inceleme O1/O2): uzun ünlülü gövdeler, ön eksiz zayıf ortaçlar ve `-t`'li adların
/// çoğulları lemmaya katlanır; `captain` çıkar.
@Test func cekimliBicimlerYok() throws {
    let liste = try gercekListe()
    for bicim in ["maak", "maakt", "gebeurd", "betaal", "vertel", "probeer", "gehoord", "captain", "idioten"] {
        #expect(liste.sira(bicim) == nil, "\(bicim) katlanmalıydı")
    }
    for lemma in ["maken", "gebeuren", "betalen", "vertellen", "proberen", "horen"] {
        #expect(liste.sira(lemma) != nil, "\(lemma) listede olmalı")
    }
}

@Test func bantlarMakul() throws {
    let liste = try gercekListe()
    // Bu sıra öbür görevlerin eşik testleri için ölçüttür (R2-11).
    let vergadering = try #require(liste.sira("vergadering"))
    #expect((1001...2000).contains(vergadering))
    let huis = try #require(liste.sira("huis"))
    #expect(huis <= 500)
}

@Test func nfcVeKucukHarfleEslesir() {
    let liste = SiklikListesi(metin: "# baş\nE\u{301}e\u{301}n\nCoördinaat\n")
    #expect(liste.sira("één") == 1)
    #expect(liste.sira("coördinaat") == 2)
    #expect(liste.sira("COÖRDINAAT") == 2)
    #expect(liste.sira("e\u{301}e\u{301}n") == 1)
}

@Test func bozukSatirlarAtlanir() {
    let liste = SiklikListesi(metin: "a\n\n123\n  b  \na\n")
    #expect(liste.sayi == 2)
    #expect(liste.sira("b") == 2)
    #expect(liste.sira("a") == 1)
    #expect(liste.sira("123") == nil)
}

@Test func lisansDosyasiVar() throws {
    let metin = try String(contentsOf: depoKoku.appendingPathComponent("veri/siklik/LISANS.md"), encoding: .utf8)
    #expect(metin.contains("CC BY-SA 4.0"))
    #expect(metin.contains("FrequencyWords"))
}

@Test func yuklemeOlmayanDosyadaFirlatir() {
    #expect(throws: (any Error).self) {
        try SiklikListesi.yukle(depoKoku.appendingPathComponent("veri/siklik/yok.txt"))
    }
}
