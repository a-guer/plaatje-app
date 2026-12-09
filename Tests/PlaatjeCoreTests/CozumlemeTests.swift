import Testing
import Foundation
@testable import PlaatjeCore

private let gecerli = #"{"sozcukler":[{"i":0,"lemma":"ayşe","tur":"ozelAd","artikel":null,"anlamNo":1,"bagli":null},{"i":1,"lemma":"opbellen","tur":"fiil","artikel":null,"anlamNo":1,"bagli":3},{"i":2,"lemma":"moeder","tur":"isim","artikel":"de","anlamNo":1,"bagli":null},{"i":3,"lemma":"opbellen","tur":"fiil","artikel":null,"anlamNo":1,"bagli":null}]}"#

private let belirtecler = belirtecle("Ayşe belt moeder op")

@Test func ayrilabilirFiilBaglanir() throws {
    let c = try Cozumleme.ayristir(gecerli, kelimeSayisi: 4)
    #expect(c.anahtar(3) == KelimeAnahtari(lemma: "opbellen", anlamNo: 1))
    #expect(c.anahtar(2) == KelimeAnahtari(lemma: "moeder", anlamNo: 1))
    #expect(c.anahtar(9) == nil)
}

@Test func parcacikFiilinAnahtarinaBaglanir() throws {
    let j = #"{"sozcukler":[{"i":0,"lemma":"bellen","tur":"fiil","artikel":null,"anlamNo":2,"bagli":1},{"i":1,"lemma":"op","tur":"zarf","artikel":null,"anlamNo":1,"bagli":null}]}"#
    let c = try Cozumleme.ayristir(j, kelimeSayisi: 2)
    #expect(c.anahtar(1) == KelimeAnahtari(lemma: "bellen", anlamNo: 2))
}

@Test func sayiTutmazsaBicimHatasi() {
    #expect(throws: YZHatasi.bicim) { try Cozumleme.ayristir(gecerli, kelimeSayisi: 5) }
    #expect(throws: YZHatasi.bicim) { try Cozumleme.ayristir(gecerli, kelimeSayisi: 3) }
}

@Test func yinelenenVeBozukBicimHatasi() {
    let yinelen = #"{"sozcukler":[{"i":0,"lemma":"a","tur":"zarf","artikel":null,"anlamNo":1,"bagli":null},{"i":0,"lemma":"b","tur":"zarf","artikel":null,"anlamNo":1,"bagli":null}]}"#
    #expect(throws: YZHatasi.bicim) { try Cozumleme.ayristir(yinelen, kelimeSayisi: 2) }
    #expect(throws: YZHatasi.bicim) { try Cozumleme.ayristir("not json", kelimeSayisi: 1) }
    let kotuTur = #"{"sozcukler":[{"i":0,"lemma":"a","tur":"x","artikel":null,"anlamNo":1,"bagli":null}]}"#
    #expect(throws: YZHatasi.bicim) { try Cozumleme.ayristir(kotuTur, kelimeSayisi: 1) }
    let kotuBagli = #"{"sozcukler":[{"i":0,"lemma":"a","tur":"fiil","artikel":null,"anlamNo":1,"bagli":7}]}"#
    #expect(throws: YZHatasi.bicim) { try Cozumleme.ayristir(kotuBagli, kelimeSayisi: 1) }
}

@Test func istekBicimi() throws {
    let i = Cozumleme.istek(belirtecler: belirtecle("Het regent."))
    #expect(i.model == "claude-haiku-5-5")
    #expect(i.dusunme == true)
    #expect(i.efor == "low")
    #expect(i.maxTokens == 8000)
    #expect(i.kullanici.contains("0:Het 1:regent"))
    #expect(i.kullanici.contains("Het regent."))
    let json = String(decoding: try JSONEncoder().encode(i), as: UTF8.self)
    #expect(json.contains("json_schema"))
    #expect(json.contains("additionalProperties"))
}

@Test func bicimHatasindaBirKezYenidenDener() async throws {
    let g = SahteGonderici([.success("bozuk"), .success(gecerli)])
    let c = try await Cozumleme.coz(belirtecler: belirtecler, gonderici: g)
    #expect(c.sozcukler.count == 4)
    #expect(g.cagri == 2)

    let g2 = SahteGonderici([.success("bozuk"), .success("bozuk"), .success(gecerli)])
    await #expect(throws: YZHatasi.bicim) {
        try await Cozumleme.coz(belirtecler: belirtecler, gonderici: g2)
    }
    #expect(g2.cagri == 2)
}

@Test func istemciBicimHatasiDaYenilenir() async throws {
    let g = SahteGonderici([.failure(YZHatasi.bicim), .success(gecerli)])
    _ = try await Cozumleme.coz(belirtecler: belirtecler, gonderici: g)
    #expect(g.cagri == 2)
}

@Test func digerHatalarHemenYayilir() async {
    let g = SahteGonderici([.failure(YZHatasi.kotaDoldu), .success(gecerli)])
    await #expect(throws: YZHatasi.kotaDoldu) {
        try await Cozumleme.coz(belirtecler: belirtecler, gonderici: g)
    }
    #expect(g.cagri == 1)
    let g2 = SahteGonderici([.failure(CancellationError()), .success(gecerli)])
    await #expect(throws: CancellationError.self) {
        try await Cozumleme.coz(belirtecler: belirtecler, gonderici: g2)
    }
    #expect(g2.cagri == 1)
    struct Baska: Error {}
    let g3 = SahteGonderici([.failure(Baska())])
    await #expect(throws: YZHatasi.bicim) {
        try await Cozumleme.coz(belirtecler: belirtecler, gonderici: g3)
    }
}
