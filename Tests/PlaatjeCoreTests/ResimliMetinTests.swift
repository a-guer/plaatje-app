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
                         destek: { _ in .tanidik })
    #expect(p.first { $0.metin == "belt" }!.resimBoyutu == 30)
}

@Test func bilinenResimsiz() {
    let p = resimliMetin(belirtecler: metni, cozum: cozum, kelimeler: [opbellen: kayit(opbellen)],
                         destek: { _ in nil })
    #expect(p.first { $0.metin == "belt" }!.resim == nil)
}

@Test func durumaGoreBoyut() {
    let b = belirtecle("fiets krijt huis kat")
    let c = SayfaCozumu(sozcukler: [soz(0, "fiets", .isim), soz(1, "krijt", .isim),
                                    soz(2, "huis", .isim), soz(3, "kat", .isim)])
    let fiets = KelimeAnahtari(lemma: "fiets", anlamNo: 1)
    let krijt = KelimeAnahtari(lemma: "krijt", anlamNo: 1)
    let huis = KelimeAnahtari(lemma: "huis", anlamNo: 1)
    let kat = KelimeAnahtari(lemma: "kat", anlamNo: 1)
    let kelimeler = [fiets: kayit(fiets, tur: .isim), krijt: kayit(krijt, tur: .isim),
                     huis: kayit(huis, tur: .isim), kat: kayit(kat, tur: .isim)]
    let durumlar: [KelimeAnahtari: OgrenmeDurumu] = [fiets: .tanidik, krijt: .oturdu, huis: .bilinen]
    let p = resimliMetin(belirtecler: b, cozum: c, kelimeler: kelimeler,
                         destek: { ResimDestegi.durum(durumlar[$0.id]) })
    func ogeye(_ m: String) -> OkumaParcasi { p.first { $0.metin == m }! }
    #expect(ogeye("fiets").resimBoyutu == 30)
    #expect(ogeye("fiets").resimSaydamligi == 1)
    #expect(ogeye("krijt").resimBoyutu == 20)
    #expect(ogeye("krijt").resimSaydamligi == 0.55)
    #expect(ogeye("huis").resim == nil)
    #expect(ogeye("kat").resimBoyutu == 44)
    #expect(ogeye("kat").resimSaydamligi == 1)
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

@Test func paragrafBaglami() {
    // Çevirinin bağlamı: tıklanan sözcüğün paragrafı (iki satır sonu sınırdır; tek satır sonu değil).
    let b = belirtecle("Een natte maandag\n\nOp maandag fietst Ayşe.\nHet regent hard.\n\n„Wie durft?” vraagt hij.")
    func idx(_ m: String) -> Int { b.firstIndex { $0.metin == m }! }
    #expect(paragraf(iceren: idx("regent"), belirtecler: b) == "Op maandag fietst Ayşe.\nHet regent hard.")
    #expect(paragraf(iceren: idx("Op"), belirtecler: b) == "Op maandag fietst Ayşe.\nHet regent hard.")
    #expect(paragraf(iceren: idx("natte"), belirtecler: b) == "Een natte maandag")
    #expect(paragraf(iceren: idx("Wie"), belirtecler: b) == "„Wie durft?” vraagt hij.")
    #expect(paragraf(iceren: idx("hij"), belirtecler: b) == "„Wie durft?” vraagt hij.")
    // \r\n de satır sonudur.
    let r = belirtecle("Eerste zin.\r\n\r\nTweede zin.")
    #expect(paragraf(iceren: r.firstIndex { $0.metin == "Tweede" }!, belirtecler: r) == "Tweede zin.")
    #expect(paragraf(iceren: 99, belirtecler: b) == "")
}

@Test func paragrafCumlesiParagraftaKalir() throws {
    // R3-34: noktasız başlık ya da 0. sayfanın gizli başlığı sonraki cümleye katılmaz (K6: yalnız cümle).
    let sayfa = OrnekVeri.metinler[0].sayfalar[0]
    let b = belirtecle(sayfa)
    func idx(_ m: String) -> Int { b.firstIndex { $0.metin == m }! }
    #expect(cumle(iceren: idx("Op"), belirtecler: b).hasPrefix("Een natte maandag\n\n"))
    let op = try #require(paragrafCumlesi(iceren: idx("Op"), belirtecler: b))
    #expect(op.metin == "Op maandagochtend fietst Ayşe naar school.")
    #expect(op.aralik.lowerBound == idx("Op"))
    #expect(b[op.aralik.upperBound].metin.contains("."))
    let baslik = try #require(paragrafCumlesi(iceren: idx("natte"), belirtecler: b))
    #expect(baslik.metin == "Een natte maandag")
    #expect(baslik.aralik == 0...idx("maandag"))
    // Paragraf içindeki sıradan cümle değişmez (önbellek anahtarı örnek çeviriyle aynı).
    let regenjas = try #require(paragrafCumlesi(iceren: idx("regenjas"), belirtecler: b))
    #expect(regenjas.metin == cumle(iceren: idx("regenjas"), belirtecler: b))
    #expect(regenjas.aralik == cumleAraligi(iceren: idx("regenjas"), belirtecler: b))

    // Kolay örnek sayfası: "Hoofdstuk 3 · Lineaire formules" başlığı ilk gövde cümlesine girmez.
    let k = belirtecle(OrnekVeri.kolaySayfasi)
    let een = try #require(k.firstIndex { $0.metin == "Een" })
    #expect(paragrafCumlesi(iceren: een, belirtecler: k)?.metin == "Een vergelijking is net als een weegschaal.")
    let hoofdstuk = try #require(k.firstIndex { $0.metin == "Hoofdstuk" })
    #expect(paragrafCumlesi(iceren: hoofdstuk, belirtecler: k)?.metin == "Hoofdstuk 3 · Lineaire formules")

    // Sınır belirtecinde noktalama + paragraf + açılan tırnak; tek satır sonu cümleyi bölmez.
    let t = belirtecle("Kop zonder punt\n\n„Wie durft?” vraagt hij.\nEn\nzij lacht")
    #expect(paragrafCumlesi(iceren: t.firstIndex { $0.metin == "Wie" }!, belirtecler: t)?.metin == "„Wie durft?”")
    #expect(paragrafCumlesi(iceren: t.firstIndex { $0.metin == "zij" }!, belirtecler: t)?.metin == "En\nzij lacht")
    #expect(paragrafCumlesi(iceren: 999, belirtecler: t) == nil)
}

@Test func belirtecKimligiGosterilenMetni() {
    // Çeviri baloncuğu yalnız açıldığı metinde geçerlidir: asıl ve kolay sürüm ayrı kimlik taşır.
    let asil = OrnekVeri.metinler.first { $0.id == OrnekVeri.kolayMetinKimligi }!.sayfalar[0]
    let kolay = OrnekVeri.kolaySayfasi
    #expect(belirtecKimligi(belirtecle(asil)) == belirtecKimligi(belirtecle(asil)))
    #expect(belirtecKimligi(belirtecle(asil)) == kararliOzet(asil))
    #expect(belirtecKimligi(belirtecle(asil)) != belirtecKimligi(belirtecle(kolay)))
    #expect(belirtecKimligi([]) == kararliOzet(""))
}

@Test func cizimTuruKurali() {
    // Tek kural (I2): işlev sözcüğü, özel ad ve sayı çizilmez; geri kalan her tür çizilir.
    let cizilmez: [SozcukTuru] = [.islev, .ozelAd, .sayi]
    let cizilir: [SozcukTuru] = [.isim, .fiil, .sifat, .zarf, .diger]
    #expect(cizilmez.allSatisfy { !$0.cizilir })
    #expect(cizilir.allSatisfy { $0.cizilir })
}

@Test func sayiIcinResimYok() {
    // Eski bir çizimi olan sayı sözcüğü okumada resim taşımaz (KelimeServisi sayı çizmez).
    let drie = KelimeAnahtari(lemma: "drie", anlamNo: 1)
    let kat = KelimeAnahtari(lemma: "kat", anlamNo: 1)
    let b = belirtecle("Drie katten.")
    let c = SayfaCozumu(sozcukler: [soz(0, "drie", .sayi), soz(1, "kat", .isim, artikel: .de)])
    let p = resimliMetin(belirtecler: b, cozum: c,
                         kelimeler: [drie: kayit(drie, tur: .sayi), kat: kayit(kat, tur: .isim)])
    #expect(p.first { $0.metin == "Drie" }!.anahtar == drie)
    #expect(p.first { $0.metin == "Drie" }!.resim == nil)
    #expect(p.first { $0.metin == "katten" }!.resim != nil)
}
