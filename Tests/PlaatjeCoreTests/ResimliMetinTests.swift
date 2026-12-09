import Testing
import Foundation
@testable import PlaatjeCore

private let opbellen = KelimeAnahtari(lemma: "opbellen", anlamNo: 1)
private let metni = belirtecle("Na school belt Ayşe haar moeder op.")

private func soz(_ i: Int, _ lemma: String, _ tur: SozcukTuru, bagli: Int? = nil,
                 artikel: Artikel? = nil) -> SozcukCozumu {
    SozcukCozumu(i: i, lemma: lemma, tur: tur, artikel: artikel, anlamNo: 1, bagli: bagli)
}

private let cozum = SayfaCozumu(sozcukler: [
    soz(0, "na", .islev), soz(1, "school", .isim, artikel: .de), soz(2, "opbellen", .fiil, bagli: 6),
    soz(3, "ayşe", .ozelAd), soz(4, "haar", .islev), soz(5, "moeder", .isim, artikel: .de),
    soz(6, "opbellen", .fiil),
])

private func kayit(_ a: KelimeAnahtari, tur: SozcukTuru = .fiil) -> KelimeKaydi {
    KelimeKaydi(id: a, tur: tur,
                cizimler: [CizimKaydi(dosya: "resimler/\(a.lemma)-1.svg", teknik: "t", sahne: "s", tarih: Date(timeIntervalSince1970: 0))],
                eklenme: Date(timeIntervalSince1970: 0))
}

@Test func resimYalnizFiilde() {
    let p = resimliMetin(belirtecler: metni, cozum: cozum, kelimeler: [opbellen: kayit(opbellen)])
    let belt = p.first { $0.metin == "belt" }!
    #expect(belt.resim != nil)
    #expect(belt.resimBoyutu == 44)
    #expect(belt.anahtar == opbellen)
    let op = p.first { $0.metin == "op" }!
    #expect(op.ayrikParcacik)
    #expect(op.resim == nil)
    #expect(op.resimBoyutu == nil)
    #expect(op.anahtar == opbellen)
    #expect(p.filter { $0.resim != nil }.count == 1)
    // Belirteç sırası id'dir; sözcük olmayanlar düz kalır.
    #expect(p.map(\.id) == Array(0..<metni.count))
    #expect(p.filter { !$0.kelimeMi }.allSatisfy { $0.anahtar == nil && !$0.ayrikParcacik })
    #expect(p.first { $0.metin == "moeder" }!.artikel == .de)
    #expect(p.first { $0.metin == "school" }!.tur == .isim)
}

@Test func cozumYoksaDuz() {
    let p = resimliMetin(belirtecler: metni, cozum: nil, kelimeler: [opbellen: kayit(opbellen)])
    #expect(p.count == metni.count)
    #expect(p.allSatisfy { $0.anahtar == nil && $0.resim == nil && !$0.ayrikParcacik })
    #expect(p.map(\.metin).joined() == "Na school belt Ayşe haar moeder op.")
}

@Test func islevSozcugeResimYok() {
    let na = KelimeAnahtari(lemma: "na", anlamNo: 1)
    let p = resimliMetin(belirtecler: metni, cozum: cozum, kelimeler: [na: kayit(na, tur: .islev)])
    let ilk = p.first { $0.metin == "Na" }!
    #expect(ilk.anahtar == na)
    #expect(ilk.resim == nil)
}

@Test func ozelAdIcinResimYok() {
    let a = KelimeAnahtari(lemma: "ayşe", anlamNo: 1)
    let p = resimliMetin(belirtecler: metni, cozum: cozum, kelimeler: [a: kayit(a, tur: .ozelAd)])
    #expect(p.first { $0.metin == "Ayşe" }!.resim == nil)
}

@Test func cizimsizKayitResimsiz() {
    var k = kayit(opbellen); k.cizimler = []
    let p = resimliMetin(belirtecler: metni, cozum: cozum, kelimeler: [opbellen: k])
    #expect(p.allSatisfy { $0.resim == nil })
}

@Test func boyutKapanisiKullanilir() {
    let p = resimliMetin(belirtecler: metni, cozum: cozum, kelimeler: [opbellen: kayit(opbellen)],
                         boyut: { _ in 30 })
    #expect(p.first { $0.metin == "belt" }!.resimBoyutu == 30)
}

@Test func cumleSinirlari() {
    let b = belirtecle("Hij slaapt. Waar is hij? Hier! Tot ziens")
    func idx(_ m: String) -> Int { b.firstIndex { $0.metin == m }! }
    #expect(cumle(iceren: idx("slaapt"), belirtecler: b) == "Hij slaapt.")
    #expect(cumle(iceren: idx("is"), belirtecler: b) == "Waar is hij?")
    #expect(cumle(iceren: idx("Hier"), belirtecler: b) == "Hier!")
    #expect(cumle(iceren: idx("ziens"), belirtecler: b) == "Tot ziens")
    #expect(cumle(iceren: 0, belirtecler: b) == "Hij slaapt.")
    #expect(cumle(iceren: 99, belirtecler: b) == "")
}
