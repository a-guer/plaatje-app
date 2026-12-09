import Testing
import Foundation
@testable import PlaatjeCore

private func kart(_ parcalar: [(String, String)] = []) -> String {
    let p = parcalar.map { #"{"anahtar":"\#($0.0)","metin":"\#($0.0)","anlam":"\#($0.1)"}"# }.joined(separator: ",")
    return #"{"anlam":"hastane","aha":"hastalar evi","artikel":"het","cogul":"ziekenhuizen","parcalar":[\#(p)],"aile":[],"ornek":null,"ayrilabilir":[]}"#
}

private let cozumYaniti = #"{"sozcukler":[{"i":0,"lemma":"hij","tur":"islev","artikel":null,"anlamNo":1,"bagli":null},{"i":1,"lemma":"slapen","tur":"fiil","artikel":null,"anlamNo":1,"bagli":null}]}"#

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
    let a = try await s.ac(ziek, tur: .isim, cumle: "Hij is in het ziekenhuis.")
    let b = try await s.ac(ziek, tur: .isim, cumle: "Hij is in het ziekenhuis.")
    #expect(g.cagri == 1)
    #expect(a.kart?.anlam == "hastane")
    #expect(b.kart == a.kart)
}

@Test func parcaSimgeleriKuyrugaGirer() async throws {
    let g = SahteGonderici([.success(kart([("ziek", "hasta"), ("huis", "ev")]))])
    let (s, depo, kuyruk) = try kur(g)
    _ = try await s.ac(ziek, tur: .isim, cumle: "x")
    #expect(await kuyruk.durum(.kelime(ziek, anlam: "hastane")) == .sirada)
    #expect(await kuyruk.durum(.parca(anahtar: "ziek", anlam: "hasta")) == .sirada)
    #expect(await kuyruk.durum(.parca(anahtar: "huis", anlam: "ev")) == .sirada)
    #expect(await depo.kelime(ziek)?.kart != nil)
}

@Test func varOlanParcaSimgesiAtlanir() async throws {
    let g = SahteGonderici([.success(kart([("ziek", "hasta"), ("huis", "ev")]))])
    let (s, depo, kuyruk) = try kur(g)   // kuyruk göndericisi nil: kuyruktaki işler "sirada" kalır
    _ = try await depo.svgYaz("<svg xmlns=\"http://www.w3.org/2000/svg\"/>", ad: "huis", klasor: "parcalar")
    _ = try await s.ac(ziek, tur: .isim, cumle: "x")
    #expect(await kuyruk.durum(.kelime(ziek, anlam: "hastane")) == .sirada)
    #expect(await kuyruk.durum(.parca(anahtar: "ziek", anlam: "hasta")) == .sirada)
    // Kuyruğun kendi denetimi bu işi "hazir" yapardı; servis hiç istemezse durum "yok" kalır.
    #expect(await kuyruk.durum(.parca(anahtar: "huis", anlam: "ev")) == .yok)
}

@Test func ozelAdIcinCizimYok() async throws {
    let g = SahteGonderici([.success(kart([("ziek", "hasta")]))])
    let (s, _, kuyruk) = try kur(g)
    let ayse = KelimeAnahtari(lemma: "ayşe", anlamNo: 1)
    let k = try await s.ac(ayse, tur: .ozelAd, cumle: "Ayşe uyur.")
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
    let k = try await s.ac(ziek, tur: .isim, cumle: "x")
    #expect(k.kart != nil)
    #expect(k.cizimler == [cz])
    #expect(k.tur == .diger)
}

@Test func gondericiYoksaAyarYok() async throws {
    let (s, _, _) = try kur(nil)
    await #expect(throws: YZHatasi.ayarYok) { try await s.ac(ziek, tur: .isim, cumle: "x") }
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
    async let a = s.ac(ziek, tur: .isim, cumle: "x")
    async let b = s.ac(ziek, tur: .isim, cumle: "x")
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
    await #expect(throws: YZHatasi.baglantiYok) { try await s.ac(ziek, tur: .isim, cumle: "x") }
    let k = try await s.ac(ziek, tur: .isim, cumle: "x")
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
    let ilk = Task { try await s.ac(ziek, tur: .isim, cumle: "x") }
    try await Task.sleep(for: .milliseconds(30))
    async let ikinci = s.ac(ziek, tur: .isim, cumle: "x")
    ilk.cancel()
    #expect(try await ikinci.kart != nil)
    #expect(g.cagri == 1)
}
