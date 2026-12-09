import Testing
import Foundation
@testable import PlaatjeCore

private let svgKlasoru = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("docs/tasarim/ornek-svg")

private func geciciKok() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("ornek-\(UUID().uuidString)")
}

/// Görev 11–12 ekran görüntülerinin (eski scripts/ekran-verisi.sh) elle yazılmış çözüm biçimi:
/// "i:lemma:tur[:artikel[:bagli]]". Örnek verinin ilk metni bununla birebir aynı kalmalı.
private func elle(_ s: String) -> SayfaCozumu {
    SayfaCozumu(sozcukler: s.split(whereSeparator: \.isWhitespace).map { g in
        let p = g.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        return SozcukCozumu(i: Int(p[0])!, lemma: p[1], tur: SozcukTuru(rawValue: p[2])!,
                            artikel: p.count > 3 && !p[3].isEmpty ? Artikel(rawValue: p[3]) : nil,
                            anlamNo: 1, bagli: p.count > 4 ? Int(p[4]) : nil)
    })
}

private let natteMaandag0 = elle("""
    0:een:islev 1:nat:sifat 2:maandag:isim:de 3:op:islev 4:maandagochtend:isim:de 5:fietsen:fiil
    6:ayşe:ozelAd 7:naar:islev 8:school:isim:de 9:het:islev 10:regenen:fiil 11:hard:sifat 12:maar:islev
    13:haar:islev 14:geel:sifat 15:regenjas:isim:de 16:houden:fiil 17:haar:islev 18:droog:sifat 19:in:islev
    20:de:islev 21:klas:isim:de 22:staan:fiil 23:een:islev 24:vergelijking:isim:de 25:op:islev 26:het:islev
    27:bord:isim:het 28:de:islev 29:leraar:isim:de 30:houden:fiil 31:een:islev 32:stuk:isim:het
    33:krijt:isim:het 34:omhoog:zarf 35:wie:islev 36:durven:fiil 37:vragen:fiil 38:hij:islev 39:ayşe:ozelAd
    40:opstaan:fiil::41 41:opstaan:fiil 42:pakken:fiil 43:het:islev 44:krijt:isim:het 45:en:islev
    46:oplossen:fiil::52 47:de:islev 48:vergelijking:isim:de 49:in:islev 50:drie:sayi 51:stap:isim:de
    52:oplossen:fiil 53:de:islev 54:kat:isim:de 55:van:islev 56:de:islev 57:school:isim:de
    58:toekijken:fiil::60 59:verbaasd:sifat 60:toekijken:fiil 61:na:islev 62:de:islev 63:les:isim:de
    64:opbellen:fiil::68 65:ze:islev 66:haar:islev 67:moeder:isim:de 68:opbellen:fiil 69:ik:islev
    70:hebben:fiil 71:hem:islev 72:oplossen:fiil 73:roepen:fiil 74:ze:islev
    """)

private let natteMaandag1 = elle("""
    0:thuis:zarf 1:zetten:fiil 2:haar:islev 3:moeder:isim:de 4:brood:isim:het 5:en:islev
    6:thee:isim:de 7:op:islev 8:de:islev 9:tafel:isim:de 10:ayşe:ozelAd 11:pakken:fiil 12:een:islev
    13:potlood:isim:het 14:en:islev 15:een:islev 16:boek:isim:het 17:want:islev 18:morgen:zarf 19:zijn:islev
    20:er:islev 21:weer:zarf 22:een:islev 23:toets:isim:de 24:maar:islev 25:des:islev 26:avond:isim:de
    27:voelen:fiil 28:ze:islev 29:zich:islev 30:een:islev 31:beetje:zarf 32:ziek:sifat 33:ze:islev
    34:kijken:fiil 35:door:islev 36:het:islev 37:raam:isim:het 38:naar:islev 39:de:islev 40:regen:isim:de
    41:en:islev 42:denken:fiil 43:aan:islev 44:de:islev 45:kat:isim:de 46:van:islev 47:school:isim:de
    """)

@Suite struct OrnekVeriTests {
    // MARK: Çözüm kurma

    @Test func sozluktenCozumKurulur() throws {
        let c = try OrnekVeri.cozum("De kat en de Kat.", sozluk: OrnekVeri.sozluk("de:islev kat:isim:de en:islev"))
        #expect(c == SayfaCozumu(sozcukler: [
            SozcukCozumu(i: 0, lemma: "de", tur: .islev, artikel: nil, anlamNo: 1, bagli: nil),
            SozcukCozumu(i: 1, lemma: "kat", tur: .isim, artikel: .de, anlamNo: 1, bagli: nil),
            SozcukCozumu(i: 2, lemma: "en", tur: .islev, artikel: nil, anlamNo: 1, bagli: nil),
            SozcukCozumu(i: 3, lemma: "de", tur: .islev, artikel: nil, anlamNo: 1, bagli: nil),
            SozcukCozumu(i: 4, lemma: "kat", tur: .isim, artikel: .de, anlamNo: 1, bagli: nil),
        ]))
    }

    @Test func yuzeyBicimiLemmayaGider() throws {
        let c = try OrnekVeri.cozum("Hij fietst.", sozluk: OrnekVeri.sozluk("hij:islev fietst>fietsen:fiil"))
        #expect(c.sozcukler.map(\.lemma) == ["hij", "fietsen"])
    }

    @Test func sozlukteOlmayanSozcukHatadir() {
        #expect(throws: OrnekVeri.Hata.cozumsuz("hond")) {
            try OrnekVeri.cozum("De hond.", sozluk: OrnekVeri.sozluk("de:islev"))
        }
    }

    /// Ayrılabilen fiil: n'inci geçişteki fiil, ondan sonraki ilk parçacığa bağlanır; ikisi de fiilin lemmasını alır.
    @Test func ayrilabilenFiilBaglanir() throws {
        let s = OrnekVeri.sozluk("ik:islev sta>staan:fiil op:islev de:islev stoep:isim:de en:islev")
        let c = try OrnekVeri.cozum("Ik sta op de stoep en ik sta op.", sozluk: s,
                                    ayrik: [OrnekVeri.Ayrik(fiil: "sta", kacinci: 2, parcacik: "op", lemma: "opstaan")])
        #expect(c.sozcukler[1].lemma == "staan" && c.sozcukler[1].bagli == nil)
        #expect(c.sozcukler[2].lemma == "op" && c.sozcukler[2].tur == .islev)
        #expect(c.sozcukler[7].lemma == "opstaan" && c.sozcukler[7].bagli == 8 && c.sozcukler[7].tur == .fiil)
        #expect(c.sozcukler[8].lemma == "opstaan" && c.sozcukler[8].bagli == nil)
    }

    @Test func bulunamayanAyrikFiilHatadir() {
        #expect(throws: OrnekVeri.Hata.ayrikYok("lost")) {
            try OrnekVeri.cozum("Ik sta op.", sozluk: OrnekVeri.sozluk("ik:islev sta>staan:fiil op:islev"),
                                ayrik: [OrnekVeri.Ayrik(fiil: "lost", parcacik: "op", lemma: "oplossen")])
        }
    }

    // MARK: Tanımlar

    /// Her örnek sayfadaki her sözcük çözülür ve çözüm, gerçek çözümleyicinin denetiminden geçer.
    @Test func butunSayfalarCozulurVeGecerlidir() throws {
        for m in OrnekVeri.metinler {
            for (s, sayfa) in m.sayfalar.enumerated() {
                let c = try OrnekVeri.cozum(m, sayfa: s)
                let sayi = belirtecle(sayfa).filter(\.kelimeMi).count
                let json = String(decoding: try JSONEncoder().encode(c), as: UTF8.self)
                #expect(throws: Never.self, "\(m.baslik) s\(s)") {
                    _ = try Cozumleme.ayristir(json, kelimeSayisi: sayi)
                }
            }
        }
    }

    @Test func ilkMetinEkranVerisiyleAynidir() throws {
        let ilk = try #require(OrnekVeri.metinler.first)
        #expect(ilk.baslik == "Een natte maandag")
        #expect(ilk.sayfalar.count == 2)
        #expect(try OrnekVeri.cozum(ilk, sayfa: 0) == natteMaandag0)
        #expect(try OrnekVeri.cozum(ilk, sayfa: 1) == natteMaandag1)
    }

    @Test func tuvaldekiAltiMetinVeResimsizBirMetin() {
        let basliklar = OrnekVeri.metinler.map(\.baslik)
        #expect(Array(basliklar.prefix(6)) == [
            "Een natte maandag", "Hoofdstuk 3 · Lineaire formules", "Brief van school: ouderavond",
            "Nieuwe brug: veiliger naar school", "Gesprek bij de huisarts", "Recept: Hollandse pannenkoeken",
        ])
        #expect(basliklar.count == 7)
        // Her metnin ilk satırı başlığıdır (metinOlustur'un kurduğu gibi).
        for m in OrnekVeri.metinler { #expect(m.sayfalar[0].hasPrefix(m.baslik + "\n\n"), "\(m.baslik)") }
    }

    @Test func kartlarParcalariVeResimleriTutarli() {
        let svgler = Set(((try? FileManager.default.contentsOfDirectory(atPath: svgKlasoru.path)) ?? [])
            .map { String($0.dropLast(4)) })
        for k in OrnekVeri.kelimeler {
            #expect(svgler.contains(k.svg), "\(k.lemma) → \(k.svg)")
            #expect(k.kart.anlam.isEmpty == false && k.kart.aha.isEmpty == false, "\(k.lemma)")
            #expect((k.kart.artikel != nil) == (k.tur == .isim), "\(k.lemma)")
            for p in k.kart.parcalar {
                #expect(OrnekVeri.parcaSimgeleri[p.anahtar].map(svgler.contains) == true, "\(k.lemma)/\(p.anahtar)")
            }
        }
        #expect(OrnekVeri.kelimeler.count >= 22)
        #expect(Set(OrnekVeri.kelimeler.map(\.lemma)).count == OrnekVeri.kelimeler.count)
    }

    // MARK: Kurulum

    @Test func depoyaKurulur() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let simdi = Date(timeIntervalSince1970: 1_765_000_000)
        try await OrnekVeri.kur(depo: depo, svgKlasoru: svgKlasoru, simdi: simdi)

        let metinler = await depo.metinler()
        #expect(metinler.map(\.baslik) == OrnekVeri.metinler.map(\.baslik))
        #expect(metinler.allSatisfy { $0.eklenme <= simdi })
        for m in metinler {
            for s in m.sayfalar.indices {
                let veri = try #require(await depo.cozum(metin: m.id, sayfa: s), "\(m.baslik) s\(s)")
                #expect(try JSONDecoder().decode(SayfaCozumu.self, from: veri) == OrnekVeri.cozum(
                    try #require(OrnekVeri.metinler.first { $0.baslik == m.baslik }), sayfa: s))
            }
        }

        let kelimeler = await depo.kelimeler()
        #expect(kelimeler.count == OrnekVeri.kelimeler.count)
        for k in kelimeler.values {
            let cizim = try #require(k.guncelCizim, "\(k.id)")
            #expect(await depo.svgOku(cizim.dosya) != nil, "\(cizim.dosya)")
            for p in k.kart?.parcalar ?? [] {
                #expect(await depo.svgOku(parcaSimgesiYolu(p.anahtar)) != nil, "\(p.anahtar)")
            }
        }
        // Ekran görüntüsü hedeflerinin kelimeleri.
        let zh = try #require(kelimeler[KelimeAnahtari(lemma: "ziekenhuis", anlamNo: 1)]?.kart)
        #expect(zh.parcalar.map(\.anahtar) == ["ziek", "huis"] && zh.artikel == .het)
        #expect(kelimeler[KelimeAnahtari(lemma: "fiets", anlamNo: 1)]?.kart?.parcalar.isEmpty == true)
        #expect(kelimeler[KelimeAnahtari(lemma: "opbellen", anlamNo: 1)]?.kart?.parcalar.map(\.anahtar) == ["op", "bellen"])
        for l in ["fiets", "regenjas", "krijt"] {
            #expect(kelimeler[KelimeAnahtari(lemma: l, anlamNo: 1)]?.guncelCizim != nil)
        }
    }

    @Test func resimsizMetninKelimeleriCizimsiz() async throws {
        let son = try #require(OrnekVeri.metinler.last)
        let lemmalar = Set(OrnekVeri.kelimeler.map(\.lemma))
        let c = try OrnekVeri.cozum(son, sayfa: 0)
        #expect(c.sozcukler.allSatisfy { !lemmalar.contains($0.lemma) })
    }

    @Test func eksikSvgHatadir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let bos = geciciKok(); try FileManager.default.createDirectory(at: bos, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: bos) }
        await #expect(throws: OrnekVeri.Hata.self) {
            try await OrnekVeri.kur(depo: try Depo(kok: kok), svgKlasoru: bos)
        }
    }
}
