import Testing
import Foundation
@testable import PlaatjeCore

private func kart(_ parcalar: [(String, String)] = []) -> String {
    let p = parcalar.map { #"{"anahtar":"\#($0.0)","metin":"\#($0.0)","anlam":"\#($0.1)"}"# }.joined(separator: ",")
    return #"{"anlam":"hastane","aha":"hastalar evi","artikel":"het","cogul":"ziekenhuizen","parcalar":[\#(p)],"aile":[],"ornek":null,"ayrilabilir":[]}"#
}

private let cozumYaniti = #"{"s":["0:hij|w","1:slapen|f"]}"#

private func kur(_ g: SahteGonderici?, kuyrukGonderici: SahteGonderici? = nil) throws -> (KelimeServisi, Depo, CizimKuyrugu) {
    let kok = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let depo = try Depo(kok: kok)
    let kuyruk = CizimKuyrugu(depo: depo, gonderici: { kuyrukGonderici })
    return (KelimeServisi(depo: depo, gonderici: { g }, kuyruk: kuyruk), depo, kuyruk)
}

private let ziek = KelimeAnahtari(lemma: "ziekenhuis", anlamNo: 1)

@Test func kartBirKezIstenir() async throws {
    let g = SahteGonderici([.success(kart())])
    let (s, _, _) = try kur(g)
    let a = try await s.ac(ziek, tur: .isim, cumle: "Hij is in het ziekenhuis.", cozumlu: true)
    let b = try await s.ac(ziek, tur: .isim, cumle: "Hij is in het ziekenhuis.", cozumlu: true)
    #expect(g.cagri == 1)
    #expect(a.kart?.anlam == "hastane")
    #expect(b.kart == a.kart)
}

@Test func parcaSimgeleriKuyrugaGirer() async throws {
    let g = SahteGonderici([.success(kart([("ziek", "hasta"), ("huis", "ev")]))])
    let (s, depo, kuyruk) = try kur(g)
    _ = try await s.ac(ziek, tur: .isim, cumle: "x", cozumlu: true)
    #expect(await kuyruk.durum(.kelime(ziek, anlam: "hastane")) == .sirada)
    #expect(await kuyruk.durum(.parca(anahtar: "ziek", anlam: "hasta")) == .sirada)
    #expect(await kuyruk.durum(.parca(anahtar: "huis", anlam: "ev")) == .sirada)
    #expect(await depo.kelime(ziek)?.kart != nil)
}

@Test func varOlanParcaSimgesiAtlanir() async throws {
    let g = SahteGonderici([.success(kart([("ziek", "hasta"), ("huis", "ev")]))])
    let (s, depo, kuyruk) = try kur(g)   // kuyruk göndericisi nil: kuyruktaki işler "sirada" kalır
    _ = try await depo.svgYaz("<svg xmlns=\"http://www.w3.org/2000/svg\"/>", ad: "huis", klasor: "parcalar")
    _ = try await s.ac(ziek, tur: .isim, cumle: "x", cozumlu: true)
    #expect(await kuyruk.durum(.kelime(ziek, anlam: "hastane")) == .sirada)
    #expect(await kuyruk.durum(.parca(anahtar: "ziek", anlam: "hasta")) == .sirada)
    // Kuyruğun kendi denetimi bu işi "hazir" yapardı; servis hiç istemezse durum "yok" kalır.
    #expect(await kuyruk.durum(.parca(anahtar: "huis", anlam: "ev")) == .yok)
}

@Test func ozelAdIcinCizimYok() async throws {
    let g = SahteGonderici([.success(kart([("ziek", "hasta")]))])
    let (s, _, kuyruk) = try kur(g)
    let ayse = KelimeAnahtari(lemma: "ayşe", anlamNo: 1)
    let k = try await s.ac(ayse, tur: .ozelAd, cumle: "Ayşe uyur.", cozumlu: true)
    #expect(k.kart != nil)
    #expect(await kuyruk.durum(.kelime(ayse, anlam: "hastane")) == .yok)
    #expect(await kuyruk.durum(.parca(anahtar: "ziek", anlam: "hasta")) == .yok)
}

@Test func kartsizVarOlanKayitTamamlanirVeCizimlerKorunur() async throws {
    let g = SahteGonderici([.success(kart())])
    let (s, depo, _) = try kur(g)
    let t = Date(timeIntervalSince1970: 5)
    let cz = CizimKaydi(dosya: "resimler/ziekenhuis-1.svg", teknik: "t", sahne: "s", tarih: t)
    try await depo.guncelle(ziek) { $0 = KelimeKaydi(id: ziek, tur: .diger, cizimler: [cz], eklenme: t) }
    let k = try await s.ac(ziek, tur: .isim, cumle: "x", cozumlu: true)
    #expect(k.kart != nil)
    #expect(k.cizimler == [cz])
    // Kuyruğun cizimEkle ile önce açtığı kaydın "diger" türü kartla düzelir.
    #expect(k.tur == .isim)
    #expect(await depo.kelime(ziek)?.tur == .isim)
}

@Test func gondericiYoksaAyarYok() async throws {
    let (s, _, _) = try kur(nil)
    await #expect(throws: YZHatasi.ayarYok) { try await s.ac(ziek, tur: .isim, cumle: "x", cozumlu: true) }
    let m = Metin(baslik: "b", kaynak: .yapistirma, sayfalar: ["Hij slaapt."])
    await #expect(throws: YZHatasi.ayarYok) { try await s.sayfaCozumu(metin: m, sayfa: 0) }
}

@Test func cozumOnbellektenGelir() async throws {
    let g = SahteGonderici([.success(cozumYaniti)])
    let (s, depo, kuyruk) = try kur(g)
    let m = Metin(baslik: "b", kaynak: .yapistirma, sayfalar: ["Hij slaapt."])
    let a = try await s.sayfaCozumu(metin: m, sayfa: 0)
    let b = try await s.sayfaCozumu(metin: m, sayfa: 0)
    #expect(g.cagri == 1)
    #expect(a == b)
    #expect(a.sozcukler.count == 2)
    // Önbellek göndericisiz de çalışır.
    let s2 = KelimeServisi(depo: depo, gonderici: { nil }, kuyruk: kuyruk)
    #expect(try await s2.sayfaCozumu(metin: m, sayfa: 0) == a)
}

private let gec = Duration.milliseconds(150)

@Test func eszamanliAcTekKartIster() async throws {
    let g = SahteGonderici([.success(kart([("ziek", "hasta")]))], gecikme: gec)
    let (s, depo, kuyruk) = try kur(g)
    async let a = s.ac(ziek, tur: .isim, cumle: "x", cozumlu: true)
    async let b = s.ac(ziek, tur: .isim, cumle: "x", cozumlu: true)
    let (ka, kb) = try await (a, b)
    #expect(g.cagri == 1)
    #expect(ka == kb)
    #expect(await depo.kelime(ziek)?.kart?.anlam == "hastane")
    #expect(await kuyruk.durum(.kelime(ziek, anlam: "hastane")) == .sirada)
}

@Test func eszamanliSayfaCozumuTekIstek() async throws {
    let g = SahteGonderici([.success(cozumYaniti)], gecikme: gec)
    let (s, _, _) = try kur(g)
    let m = Metin(baslik: "b", kaynak: .yapistirma, sayfalar: ["Hij slaapt."])
    async let a = s.sayfaCozumu(metin: m, sayfa: 0)
    async let b = s.sayfaCozumu(metin: m, sayfa: 0)
    let (ca, cb) = try await (a, b)
    #expect(g.cagri == 1)
    #expect(ca == cb)
}

@Test func basarisizAcOnbelleklenmez() async throws {
    let g = SahteGonderici([.failure(YZHatasi.baglantiYok), .success(kart())])
    let (s, _, _) = try kur(g)
    await #expect(throws: YZHatasi.baglantiYok) { try await s.ac(ziek, tur: .isim, cumle: "x", cozumlu: true) }
    let k = try await s.ac(ziek, tur: .isim, cumle: "x", cozumlu: true)
    #expect(k.kart != nil)
    #expect(g.cagri == 2)
}

@Test func basarisizSayfaCozumuOnbelleklenmez() async throws {
    let g = SahteGonderici([.failure(YZHatasi.baglantiYok), .success(cozumYaniti)])
    let (s, _, _) = try kur(g)
    let m = Metin(baslik: "b", kaynak: .yapistirma, sayfalar: ["Hij slaapt."])
    await #expect(throws: YZHatasi.baglantiYok) { try await s.sayfaCozumu(metin: m, sayfa: 0) }
    #expect(try await s.sayfaCozumu(metin: m, sayfa: 0).sozcukler.count == 2)
}

@Test func ilkCagiranIptalOlsaOrtakIsSurer() async throws {
    let g = SahteGonderici([.success(kart())], gecikme: gec)
    let (s, _, _) = try kur(g)
    let ilk = Task { try await s.ac(ziek, tur: .isim, cumle: "x", cozumlu: true) }
    try await Task.sleep(for: .milliseconds(30))
    async let ikinci = s.ac(ziek, tur: .isim, cumle: "x", cozumlu: true)
    ilk.cancel()
    #expect(try await ikinci.kart != nil)
    #expect(g.cagri == 1)
}

private func tamKayit(_ d: Depo, _ a: KelimeAnahtari) async -> KelimeKaydi? { await d.kelime(a) }

@Test func yuzeyBicimiKartiCizimIstemez() async throws {
    let g = SahteGonderici([.success(kart([("ziek", "hasta")]))])
    let (s, depo, kuyruk) = try kur(g)
    let de = KelimeAnahtari(lemma: "de", anlamNo: 1)
    let k = try await s.ac(de, tur: .diger, cumle: "De man.", cozumlu: false)
    #expect(k.kart != nil)
    let kayit = await depo.kelime(de)
    #expect(kayit?.turBiliniyor == false)
    #expect(await kuyruk.durum(.kelime(de, anlam: "hastane")) == .yok)
    #expect(await kuyruk.durum(.parca(anahtar: "ziek", anlam: "hasta")) == .yok)
}

@Test func cozumluDigerCizilir() async throws {
    let g = SahteGonderici([.success(kart())])
    let (s, depo, kuyruk) = try kur(g)
    let gm = KelimeAnahtari(lemma: "goedemorgen", anlamNo: 1)
    _ = try await s.ac(gm, tur: .diger, cumle: "Goedemorgen!", cozumlu: true)
    #expect(await depo.kelime(gm)?.turBelli == true)
    #expect(await kuyruk.durum(.kelime(gm, anlam: "hastane")) == .sirada)
}

@Test func turSonradanYazilir() async throws {
    let g = SahteGonderici([.success(kart())])
    let (s, depo, kuyruk) = try kur(g)
    let f = KelimeAnahtari(lemma: "fietst", anlamNo: 1)
    _ = try await s.ac(f, tur: .diger, cumle: "Hij fietst.", cozumlu: false)
    #expect(await kuyruk.durum(.kelime(f, anlam: "hastane")) == .yok)
    let k = try await s.ac(f, tur: .fiil, cumle: "Hij fietst.", cozumlu: true)
    #expect(k.tur == .fiil)
    let kayit = await depo.kelime(f)
    #expect(kayit?.tur == .fiil)
    #expect(kayit?.turBelli == true)
    #expect(await kuyruk.durum(.kelime(f, anlam: "hastane")) == .sirada)
    #expect(g.cagri == 1)
}

// MARK: Bütün sayfalar (R2-12: sayfalar 8 sözcükten kısa, bölme olmaz)

private actor Say {
    var liste: [(Int, Int)] = []
    func ekle(_ c: Int, _ t: Int) { liste.append((c, t)) }
}

private func sayfaliMetin() -> Metin {
    Metin(baslik: "b", kaynak: .yapistirma, sayfalar: ["Hij slaapt.", "Zij slaapt.", "Wij slapen.", "Jij slaapt."])
}

private func onbellegeKoy(_ depo: Depo, _ m: Metin, sayfa: Int) async throws {
    let c = SayfaCozumu(sozcukler: [
        SozcukCozumu(i: 0, lemma: "hij", tur: .islev, artikel: nil, anlamNo: 1, bagli: nil),
        SozcukCozumu(i: 1, lemma: "slapen", tur: .fiil, artikel: nil, anlamNo: 1, bagli: nil)])
    try await depo.cozumKaydet(try JSONEncoder().encode(c), metin: m.id, sayfa: sayfa)
}

@Test func butunSayfalarSirayla() async throws {
    let g = SahteGonderici([], varsayilan: .success(cozumYaniti), gecikme: .milliseconds(20))
    let (s, depo, _) = try kur(g)
    let m = sayfaliMetin()
    try await onbellegeKoy(depo, m, sayfa: 0)
    let say = Say()
    await s.butunSayfalariCoz(m) { c, t in await say.ekle(c, t) }
    #expect(g.cagri == 3)
    #expect(g.enCokEsZamanli == 1)
    let l = await say.liste
    #expect(l.count == 4)
    #expect(l.map(\.0) == [1, 2, 3, 4])
    #expect(l.last! == (4, 4))
}

@Test func baglantiYokDurur() async throws {
    let g = SahteGonderici([.failure(YZHatasi.baglantiYok)])
    let (s, depo, _) = try kur(g)
    let m = sayfaliMetin()
    try await onbellegeKoy(depo, m, sayfa: 0)
    // Sayfa 0 önbellekte, sayfa 1 .baglantiYok: gönderici 1 kez çağrılır, kalanlar çözülmez.
    let say = Say()
    await s.butunSayfalariCoz(m) { c, t in await say.ekle(c, t) }
    #expect(g.cagri == 1)
    #expect(await say.liste.map(\.0) == [1])
}

@Test func bicimHatasiSayfayiAtlar() async throws {
    let g = SahteGonderici([.success("bozuk"), .success("bozuk")], varsayilan: .success(cozumYaniti))
    let (s, depo, _) = try kur(g)
    let m = sayfaliMetin()
    try await onbellegeKoy(depo, m, sayfa: 0)
    let say = Say()
    await s.butunSayfalariCoz(m) { c, t in await say.ekle(c, t) }
    #expect(g.cagri == 4)
    #expect(await say.liste.last! == (3, 4))
}

// MARK: Bölüme göre çözüm (K9)

@Test func bolumSayfalariCozulur() async throws {
    let g = SahteGonderici([], varsayilan: .success(cozumYaniti))
    let (s, depo, _) = try kur(g)
    let m = Metin(baslik: "k", kaynak: .epub, sayfalar: Array(repeating: "Hij slaapt.", count: 9),
                  bolumler: [MetinBolumu(baslik: "Een", ilkSayfa: 0), MetinBolumu(baslik: "Twee", ilkSayfa: 3),
                             MetinBolumu(baslik: "Drie", ilkSayfa: 7)])
    let say = Say()
    await s.sayfalariCoz(m, aralik: cozulecekSayfalar(m, acikSayfa: 4)) { c, t in await say.ekle(c, t) }
    #expect(g.cagri == 4)
    #expect(await say.liste.map(\.0) == [1, 2, 3, 4])
    #expect(await say.liste.allSatisfy { $0.1 == 4 })
    for sayfa in 0..<9 {
        #expect((await depo.cozum(metin: m.id, sayfa: sayfa) != nil) == (3..<7).contains(sayfa))
    }
}
