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
                let json = Cozumleme.yanitMetni(c.sozcukler)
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

    @Test func tuvaldekiAltiMetinVeResimsizBirMetinVeBirKitap() {
        let basliklar = OrnekVeri.metinler.map(\.baslik)
        #expect(Array(basliklar.prefix(6)) == [
            "Een natte maandag", "Hoofdstuk 3 · Lineaire formules", "Brief van school: ouderavond",
            "Nieuwe brug: veiliger naar school", "Gesprek bij de huisarts", "Recept: Hollandse pannenkoeken",
        ])
        #expect(basliklar.count == 8)
        // Kitap Kitaplık'ta en sonda (en eski); `oku` çekimlerinin açtığı ilk metin değişmez.
        #expect(basliklar.last == "Ayşes week")
        #expect(OrnekVeri.metinler.map(\.once) == OrnekVeri.metinler.map(\.once).sorted())
        // Her metnin ilk satırı başlığıdır (metinOlustur'un kurduğu gibi); kitabın başlığı OPF'den gelir.
        for m in OrnekVeri.metinler where m.kaynak != .epub {
            #expect(m.sayfalar[0].hasPrefix(m.baslik + "\n\n"), "\(m.baslik)")
        }
    }

    /// Örnek kitap (Plan 4): üç bölümlü e-kitap; her sayfası sözlükle çözülür, bölümleri `Metin`'e yazılır.
    @Test func ornekKitapBolumlu() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try await OrnekVeri.kur(depo: depo, svgKlasoru: svgKlasoru, simdi: Date(timeIntervalSince1970: 1_765_000_000))
        let kitaplar = await depo.metinler().filter { $0.kaynak == .epub }
        #expect(kitaplar.count == 1)
        let kitap = try #require(kitaplar.first)
        #expect(kitap.id == OrnekVeri.kitapKimligi)
        #expect(kitap.baslik == "Ayşes week")
        #expect(kitap.bolumler?.map(\.baslik) == ["Maandag", "Thuis", "Het weekend"])
        #expect(kitap.bolumler?.map(\.ilkSayfa) == [0, 1, 2])
        #expect(kitap.sayfalar.count == 3)
        let natte = try #require(OrnekVeri.metinler.first { $0.baslik == "Een natte maandag" })
        let weer = try #require(OrnekVeri.metinler.first { $0.baslik == "Weerbericht voor het weekend" })
        #expect(kitap.sayfalar == natte.sayfalar + weer.sayfalar)
        for s in kitap.sayfalar.indices {
            #expect(await depo.cozum(metin: kitap.id, sayfa: s) != nil, "s\(s)")
        }
        // Bölüm satırı ve çözülecek aralık örnek kitapla da çalışır.
        #expect(bolumKonumu(kitap, sayfa: 1) == "Bölüm 2 / 3 · Thuis")
        #expect(cozulecekSayfalar(kitap, acikSayfa: 2) == 2..<3)
        // Bölümsüz örnek metinler bölümsüz kalır.
        #expect(await depo.metinler().filter { $0.kaynak != .epub }.allSatisfy { $0.bolumler == nil })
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

    // MARK: Öğrenme örneği (Görev 10)

    @Test func ogrenmeOrnegi() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let simdi = Date(timeIntervalSince1970: 1_765_000_000)
        let takvim = Calendar.current
        try await OrnekVeri.kur(depo: depo, svgKlasoru: svgKlasoru, simdi: simdi)
        try await OrnekVeri.ogrenmeKur(depo: depo, simdi: simdi, takvim: takvim)

        let kelimeler = await depo.kelimeler()
        // Örnek kelimeler çözümlü sayfalardan gelir: türleri belli (K14).
        #expect(kelimeler.values.allSatisfy { $0.turBelli == true })

        let defter = OgrenmeDefteri(depo: depo, saat: { simdi }, takvim: takvim)
        try await defter.yukle(kelimeler: kelimeler)
        let anlik = await defter.anlik()
        func a(_ l: String) -> KelimeAnahtari { KelimeAnahtari(lemma: l, anlamNo: 1) }
        let beklenen: [String: OgrenmeDurumu] = [
            "fiets": .tanidik, "regenjas": .tanidik, "leraar": .tanidik,
            "krijt": .oturdu, "brug": .oturdu,
            "huis": .bilinen, "boek": .bilinen,
            "raam": .yeni, "tafel": .yeni, "potlood": .yeni, "kat": .yeni, "brood": .yeni, "bord": .yeni,
            "ontbijt": .yeni, "ziekenhuis": .yeni, "opbellen": .yeni,
        ]
        // Kurulumun listeleri brief'teki kümelerle aynı.
        #expect(OrnekVeri.tanidiklar.allSatisfy { beklenen[$0] == .tanidik })
        #expect(OrnekVeri.oturanlar.allSatisfy { beklenen[$0] == .oturdu })
        #expect(OrnekVeri.bilinenler.allSatisfy { beklenen[$0] == .bilinen })
        for (l, d) in beklenen { #expect(anlik.kayitlar[a(l)]?.durum == d, "\(l)") }
        // Her örnek kelimenin kaydı var.
        for k in OrnekVeri.kelimeler { #expect(anlik.kayitlar[a(k.lemma)]?.fsrs != nil, "\(k.lemma)") }

        let sonuk: Set<KelimeAnahtari> = Set(["raam", "tafel", "potlood", "kat", "brood", "bord"].map(a))
        #expect(Set(OrnekVeri.sonukler.map(a)) == sonuk)
        let koy = koyKelimeleri(kelimeler, sonukler: [])
        let lambalar = try await defter.aksamLambalari(koydekiler: Set(koy.map(\.anahtar)))
        #expect(Set(lambalar) == sonuk)
        #expect(Set(anlik.sonukler) == sonuk)
        // Köyde sırası gelmiş evler tam olarak bu akşamın sönükleri (seçim yeniden kurulsa da aynı).
        let siradakiler = Set(anlik.kayitlar.values.filter { k in
            k.fsrs.map { Zamanlayici.siradaMi($0, simdi: simdi, takvim: takvim) } ?? false
        }.map(\.anahtar))
        #expect(siradakiler == sonuk)

        #expect(anlik.tarama?.tahmin == 3200)
        #expect(anlik.tarama?.esik == 2000)
        #expect(anlik.tarama?.atlandi == false)
    }

    // MARK: Okuma araçları örneği (Plan 3)

    /// Örnek ders kitabı sayfasının elle yazılmış kolay sürümü: önbellekte geçerli (asıl özeti ve istem
    /// sürümü tutar), başlık paragrafı aynen, çözümü metnin sözcükleriyle birebir; kolay yüzdesi var ve
    /// asıldan yüksek; metin kolay sürümde açılır.
    @Test func kolayOrnegi() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let simdi = Date(timeIntervalSince1970: 1_765_000_000)
        let takvim = Calendar.current
        try await OrnekVeri.kur(depo: depo, svgKlasoru: svgKlasoru, simdi: simdi)
        try await OrnekVeri.ogrenmeKur(depo: depo, simdi: simdi, takvim: takvim)
        try await OrnekVeri.okumaAraclariKur(depo: depo)

        let metin = try #require(await depo.metinler().first { $0.id == OrnekVeri.kolayMetinKimligi })
        #expect(metin.baslik == "Hoofdstuk 3 · Lineaire formules")
        #expect(metin.kolayGorunum == true)
        // Öbür metinler asıl sürümde kalır.
        #expect(await depo.metinler().filter { $0.kolayGorunum == true }.map(\.id) == [OrnekVeri.kolayMetinKimligi])

        let servis = KolayServisi(depo: depo, gonderici: { nil },
                                  kelimeServisi: KelimeServisi(depo: depo, gonderici: { nil },
                                                               kuyruk: CizimKuyrugu(depo: depo, gonderici: { nil })))
        let kolay = try #require(await servis.onbellekte(metin: metin, sayfa: 0))
        #expect(kolay.metin.hasPrefix("Hoofdstuk 3 · Lineaire formules\n\n"))
        #expect(kolay.metin != metin.sayfalar[0])
        #expect(kolay.ayni == false)
        #expect(kolay.cozum.sozcukler.count == belirtecle(kolay.metin).filter(\.kelimeMi).count)
        // Paragraf düzeni asılınki gibi (K4).
        #expect(kolay.metin.components(separatedBy: "\n\n").count == metin.sayfalar[0].components(separatedBy: "\n\n").count)
        // Çözüm gerçek çözümleyicinin denetiminden de geçer.
        #expect(throws: Never.self) {
            _ = try Cozumleme.ayristir(Cozumleme.yanitMetni(kolay.cozum.sozcukler),
                                       kelimeSayisi: belirtecle(kolay.metin).filter(\.kelimeMi).count)
        }

        let siklik = try SiklikListesi.yukle(svgKlasoru.deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("veri/siklik/nl-siklik.txt"))
        let defter = OgrenmeDefteri(depo: depo, saat: { simdi }, takvim: takvim)
        try await defter.yukle(kelimeler: await depo.kelimeler())
        let anlik = await defter.anlik()
        let onbellek = AnlayisOnbellegi(depo: depo)
        let metinler = await depo.metinler()
        let kolaylar = await onbellek.kolayHesapla(metinler, anlik: anlik, siklik: siklik)
        let asillar = await onbellek.hesapla(metinler, anlik: anlik, siklik: siklik)
        #expect(Array(kolaylar.keys) == [OrnekVeri.kolayMetinKimligi])
        let kolayYuzde = try #require(kolaylar[OrnekVeri.kolayMetinKimligi]?.anlayis.yuzde)
        let asilYuzde = try #require(asillar[OrnekVeri.kolayMetinKimligi]?.anlayis.yuzde)
        #expect(kolayYuzde > asilYuzde)
    }

    /// Örnek kitaplıkta "Cümleyi çevir" ağsız çalışsın: ilk metnin "regenjas" cümlesinin çevirisi önbellekte.
    @Test func ceviriOrnegi() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let simdi = Date(timeIntervalSince1970: 1_765_000_000)
        try await OrnekVeri.kur(depo: depo, svgKlasoru: svgKlasoru, simdi: simdi)
        try await OrnekVeri.ogrenmeKur(depo: depo, simdi: simdi, takvim: Calendar.current)
        try await OrnekVeri.okumaAraclariKur(depo: depo)

        let defter = CeviriDefteri(depo: depo, gonderici: { nil })
        #expect(await defter.onbellekte("Het regent hard, maar haar gele regenjas houdt haar droog.")
                == "Yağmur şiddetli yağıyor ama sarı yağmurluğu onu kuru tutuyor.")
        // Cümle örnek metnin kendisinden: sağ tıkla seçilen cümle bu anahtara düşer.
        let b = belirtecle(OrnekVeri.metinler[0].sayfalar[0])
        let regenjas = try #require(b.firstIndex { $0.metin == "regenjas" })
        #expect(cumle(iceren: regenjas, belirtecler: b) == OrnekVeri.ceviriOrnegiCumle)
        #expect(paragrafCumlesi(iceren: regenjas, belirtecler: b)?.metin == OrnekVeri.ceviriOrnegiCumle)
        #expect(await defter.onbellekte(OrnekVeri.ceviriOrnegiCumle) == OrnekVeri.ceviriOrnegi)
    }

    // MARK: Kalabalık köy (Görev 11, yalnız ekran görüntüsü)

    /// Örnek köyün üstüne listenin 3001. sırasından 320 kelime: de / het / fiil / sıfat sırayla,
    /// çizimler örnek çizimlerden. İki kurulum aynı lemmaları verir.
    @Test func kalabalikKoy() async throws {
        let siklik = try SiklikListesi.yukle(svgKlasoru.deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("veri/siklik/nl-siklik.txt"))
        let simdi = Date(timeIntervalSince1970: 1_765_000_000)

        func kur() async throws -> (ornek: [KoyKelimesi], koy: [KoyKelimesi], depo: Depo, kok: URL) {
            let kok = geciciKok()
            let depo = try Depo(kok: kok)
            try await OrnekVeri.kur(depo: depo, svgKlasoru: svgKlasoru, simdi: simdi)
            let ornek = koyKelimeleri(await depo.kelimeler(), sonukler: [])
            try await OrnekVeri.kalabalikKur(depo: depo, siklik: siklik, sayi: 320, simdi: simdi)
            return (ornek, koyKelimeleri(await depo.kelimeler(), sonukler: []), depo, kok)
        }
        let bir = try await kur(); defer { try? FileManager.default.removeItem(at: bir.kok) }
        let iki = try await kur(); defer { try? FileManager.default.removeItem(at: iki.kok) }

        #expect(bir.koy.count == bir.ornek.count + 320)
        for yer in [KoyYeri.deYakasi, .hetYakasi, .kanal, .pazar] {
            #expect(bir.koy.count(where: { $0.yer == yer }) >= 80, "\(yer)")
        }
        #expect(Set(bir.koy.map(\.lemma)) == Set(iki.koy.map(\.lemma)))

        // Kalabalık kelimeler: listenin 3001. sırasından sonra, kartlı ("örnek"), türü belli, çizimi diskte.
        let ornekler = Set(bir.ornek.map(\.anahtar))
        let kelimeler = await bir.depo.kelimeler()
        let yeniler = kelimeler.values.filter { !ornekler.contains($0.id) }
        #expect(yeniler.count == 320)
        for k in yeniler {
            #expect((siklik.sira(k.id.lemma) ?? 0) >= 3001, "\(k.id)")
            #expect(k.kart?.anlam == "örnek" && k.turBelli == true, "\(k.id)")
            let cizim = try #require(k.guncelCizim, "\(k.id)")
            #expect(await bir.depo.svgOku(cizim.dosya) != nil, "\(cizim.dosya)")
        }
        // Dakika arayla, hepsi örnek kelimelerden eski: örnek köy önde kalır.
        let tarihler = Set(yeniler.map(\.eklenme))
        #expect(tarihler.count == 320)
        #expect(yeniler.allSatisfy { $0.eklenme < simdi })
    }

    // MARK: Örnek hikâye (Plan 4)

    /// `kur` + `ogrenmeKur` + `hikayeKur` yapılmış bir depo.
    private func hikayeliDepo(_ kok: URL, simdi: Date, takvim: Calendar) async throws -> Depo {
        let depo = try Depo(kok: kok)
        try await OrnekVeri.kur(depo: depo, svgKlasoru: svgKlasoru, simdi: simdi)
        try await OrnekVeri.ogrenmeKur(depo: depo, simdi: simdi, takvim: takvim)
        try await OrnekVeri.hikayeKur(depo: depo, svgKlasoru: svgKlasoru, simdi: simdi, takvim: takvim)
        return depo
    }

    @Test func ornekHikayeKurulur() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let simdi = Date(timeIntervalSince1970: 1_765_000_000)
        let takvim = Calendar.current
        let depo = try await hikayeliDepo(kok, simdi: simdi, takvim: takvim)

        let defter = HikayeDefteri(depo: depo, saat: { simdi }, takvim: takvim)
        #expect(await defter.yukle() == true)
        let h = try #require(await defter.dosya().gecerli)
        #expect(h.kareler.count == 4)
        #expect(await defter.hazirKareler().count == 4)
        #expect(h.altyaziCozumu != nil)
        // Tuvaldeki hikâye; gün ve oluşturma kurulumdan.
        #expect(h.id == OrnekVeri.ornekHikaye.id && h.baslik == "Ayşe en de vergelijking")
        #expect(h.kareler == OrnekVeri.ornekHikaye.kareler && h.okundu == nil && h.pencere == 7)
        #expect(h.gun == Zamanlayici.gun(simdi, takvim: takvim) && h.olusturma == simdi)
        // Hikâyenin kelimelerinin hepsi örnek kelimelerden (çizimli, kartlı).
        let lemmalar = Set(OrnekVeri.kelimeler.map(\.lemma))
        #expect(h.kelimeler.allSatisfy { lemmalar.contains($0.lemma) && $0.anlamNo == 1 })
    }

    @Test func ornekAltyaziResimleri() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let simdi = Date(timeIntervalSince1970: 1_765_000_000)
        let takvim = Calendar.current
        let depo = try await hikayeliDepo(kok, simdi: simdi, takvim: takvim)
        let kelimeler = await depo.kelimeler()
        let ogrenme = OgrenmeDefteri(depo: depo, saat: { simdi }, takvim: takvim)
        try await ogrenme.yukle(kelimeler: kelimeler)
        let anlik = await ogrenme.anlik()
        let defter = HikayeDefteri(depo: depo, saat: { simdi }, takvim: takvim)
        _ = await defter.yukle()
        let h = try #require(await defter.dosya().gecerli)

        let gruplar = altyaziParcalari(h, kelimeler: kelimeler,
                                       destek: { hikayeDestegi(anlik.durum($0.id, siklik: nil)) })
        let resimliler = gruplar.joined().filter { $0.resim != nil }
        #expect(Set(resimliler.compactMap { $0.anahtar?.lemma }) == [
            "fietsen", "regenjas", "bord", "vergelijking", "durven", "leraar", "krijt", "kat", "oplossen", "opbellen",
        ])
        #expect(resimliler.allSatisfy { $0.resimBoyutu == ResimDestegi.hikaye.boyut })
        // "belt … op": parçacık 4. karede, ayrık ve resimsiz.
        let op = try #require(gruplar[3].last { $0.kelimeMi && $0.metin == "op" })
        #expect(op.ayrikParcacik == true && op.resim == nil && op.anahtar?.lemma == "opbellen")
    }

    @Test func ornekHikayeBekliyor() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let simdi = Date(timeIntervalSince1970: 1_765_000_000)
        let depo = try await hikayeliDepo(kok, simdi: simdi, takvim: .current)
        let defter = HikayeDefteri(depo: depo, saat: { simdi })
        _ = await defter.yukle()
        #expect(hikayeBekliyor(dosya: await defter.dosya(), hazirKareler: [1, 2, 3, 4]) == true)
        #expect(Set(await defter.hazirKareler().keys) == [1, 2, 3, 4])
    }

    /// Paketle gelen dört örnek kare kuyruğun kare yolundan geçer (temizleyici + yatay oran) ve yalnız
    /// sabit tarzın paletini kullanır.
    @Test func ornekKareleriTarzda() throws {
        let palet: Set<String> = ["#F4EFE6", "#FFD166", "#EF8354", "#4F9D69", "#5DA9E9", "#C7B8EA", "#FFFFFF", "#23302A"]
        for no in 1...HikayeKurali.kareSayisi {
            let svg = try String(contentsOf: svgKlasoru.appendingPathComponent("panel\(no).svg"), encoding: .utf8)
            let c = try CizimIstemi.kareAyristir(svg)
            #expect(CizimIstemi.viewBoxOrani(c.svg) == 512.0 / 384.0, "panel\(no)")
            // Her fill/stroke değeri paletten ya da "none" (3 haneli onaltılık ve adlı renk de yakalanır).
            let renkler = svg.matches(of: /(?:fill|stroke)="([^"]*)"/).map { String($0.output.1).uppercased() }
            #expect(!renkler.isEmpty && Set(renkler).isSubset(of: palet.union(["NONE"])), "panel\(no)")
            #expect(!svg.contains("<text") && !svg.contains("Gradient"), "panel\(no)")
        }
    }

    @Test func eksikKareHatadir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let bos = geciciKok(); try FileManager.default.createDirectory(at: bos, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: bos) }
        let depo = try Depo(kok: kok)
        await #expect(throws: OrnekVeri.Hata.svgYok("panel1")) {
            try await OrnekVeri.hikayeKur(depo: depo, svgKlasoru: bos)
        }
        #expect(try await depo.dosyaOkuAtar(.hikaye) == nil)
    }

    @Test func resimsizMetninKelimeleriCizimsiz() async throws {
        let son = try #require(OrnekVeri.metinler.last { $0.kaynak != .epub })
        #expect(son.baslik == "Weerbericht voor het weekend")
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
