import Foundation
import Testing
@testable import PlaatjeCore

private final class SaatKutusu: @unchecked Sendable {
    private let kilit = NSLock()
    private var t: Date
    init(_ t: Date) { self.t = t }
    var an: Date {
        get { kilit.lock(); defer { kilit.unlock() }; return t }
        set { kilit.lock(); t = newValue; kilit.unlock() }
    }
}

private struct Kurulum {
    let kok: URL
    let depo: Depo
    let saat: SaatKutusu
    var dosya: URL { kok.appendingPathComponent("hikaye.json") }

    func defter() -> HikayeDefteri {
        let s = saat
        return HikayeDefteri(depo: depo, saat: { s.an }, takvim: hikayeTakvimi)
    }

    func bozukKopyalar() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: kok.path)) ?? [])
            .filter { $0.hasPrefix("hikaye.json.bozuk-") }
    }

    func varMi(_ goreli: String) -> Bool {
        FileManager.default.fileExists(atPath: kok.appendingPathComponent(goreli).path)
    }

    func sil() { try? FileManager.default.removeItem(at: kok) }
}

private func kur() throws -> Kurulum {
    let kok = FileManager.default.temporaryDirectory.appendingPathComponent("hikaye-\(UUID().uuidString)")
    return Kurulum(kok: kok, depo: try Depo(kok: kok), saat: SaatKutusu(hikayeSimdi))
}

/// Okunmuş bir hikâyeyi yerleştirir (sonraki `yerlestir` engellenmesin).
private func okunmusYerlestir(_ d: HikayeDefteri, _ h: Hikaye) async throws {
    try await d.yerlestir(h)
    try await d.okunduIsaretle()
}

/// Açılana dek (en çok 5 sn; sonra `.baglantiYok`) bekleten gönderici: ilk çağrı ağda "asılı" kalırken
/// ikinci `olustur` denenir. Süre sınırı, bilet bozulduğunda sınamanın asılı kalmasını değil düşmesini sağlar.
private final class KapiliGonderici: MesajGonderici, @unchecked Sendable {
    private let kilit = NSLock()
    private var _cagri = 0
    private var acik = false
    private let yanit: String

    init(yanit: String) { self.yanit = yanit }

    var cagri: Int { kilit.withLock { _cagri } }
    func ac() { kilit.withLock { acik = true } }

    func gonder(_ istek: MesajIstegi) async throws -> MesajYaniti {
        kilit.withLock { _cagri += 1 }
        let son = ContinuousClock.now + .seconds(5)
        while !kilit.withLock({ acik }) {
            guard ContinuousClock.now < son else { throw YZHatasi.baglantiYok }
            try await Task.sleep(for: .milliseconds(2))
        }
        return MesajYaniti(metin: yanit, girdiToken: 1, ciktiToken: 1)
    }
}

/// Fırlatan çağrının sonucu, `async let` çiftlerinde ikisini de beklemek için.
private func sonuc<T: Sendable>(_ f: () async throws -> T) async -> Result<T, Error> {
    do { return .success(try await f()) } catch { return .failure(error) }
}

/// `kosul` doğru olana dek (en çok 5 sn) bekler.
private func bekle(_ kosul: () -> Bool) async throws {
    let son = ContinuousClock.now + .seconds(5)
    while !kosul() && ContinuousClock.now < son { try await Task.sleep(for: .milliseconds(2)) }
}

/// `testHikayesi()`'nin altyazısı için geçerli bir Haiku yanıtı (her sözcük kendi lemmasıyla).
private func altyaziYaniti(_ h: Hikaye) -> String {
    let sozcukler = belirtecle(altyaziMetni(h)).filter(\.kelimeMi).enumerated().map { i, b in
        SozcukCozumu(i: i, lemma: b.metin.lowercased(), tur: .diger, artikel: nil, anlamNo: 1, bagli: nil)
    }
    return Cozumleme.yanitMetni(sozcukler)
}

@Suite struct HikayeDefteriTests {
    @Test func bosBaslar() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.acikMi() == false)
        #expect(await d.yukle())
        #expect(await d.acikMi())
        #expect(await d.dosya() == HikayeDosyasi())
        #expect(!k.varMi("hikaye.json"))
    }

    @Test func yanlisBicimKenaraAlinir() async throws {
        let k = try kur(); defer { k.sil() }
        try Data(#"{"surum":1,"gecerli":5}"#.utf8).write(to: k.dosya)
        let d = k.defter()
        #expect(await d.yukle())
        #expect(await d.dosya() == HikayeDosyasi())
        #expect(k.bozukKopyalar().count == 1)
        #expect(!k.varMi("hikaye.json"))
    }

    @Test func gecersizJSONKenaraAlinir() async throws {
        let k = try kur(); defer { k.sil() }
        try Data("{bozuk".utf8).write(to: k.dosya)
        let d = k.defter()
        #expect(await d.yukle())
        #expect(await d.dosya() == HikayeDosyasi())
        #expect(k.bozukKopyalar().count == 1)
    }

    @Test func eskiDosyaCizilemeyensizOkunur() async throws {
        let k = try kur(); defer { k.sil() }
        let h = testHikayesi()
        let json = try Depo.kodlayici().encode(HikayeDosyasi(gecerli: h))
        var kok = try #require(try JSONSerialization.jsonObject(with: json) as? [String: Any])
        var gecerli = try #require(kok["gecerli"] as? [String: Any])
        #expect(gecerli["cizilemeyenler"] != nil)
        gecerli["cizilemeyenler"] = nil
        kok["gecerli"] = gecerli
        try JSONSerialization.data(withJSONObject: kok).write(to: k.dosya)

        let d = k.defter()
        #expect(await d.yukle())
        let okunan = await d.dosya().gecerli
        #expect(okunan?.cizilemeyenler == [])
        #expect(okunan == h)
        #expect(k.bozukKopyalar().isEmpty)
    }

    @Test func yuklenmedenYazmaz() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        await #expect(throws: HikayeDefteriHatasi.yuklenmedi) { try await d.okunduIsaretle() }
        await #expect(throws: HikayeDefteriHatasi.yuklenmedi) { try await d.yerlestir(testHikayesi()) }
        await #expect(throws: HikayeDefteriHatasi.yuklenmedi) {
            try await d.kareCizilemedi(1, hikaye: UUID())
        }
        #expect(await d.karar(secim: nil, ayarlarTamam: true, kareHakki: 40, araligiAtla: false)
                == .bekle(.yuklenmedi))
        #expect(!k.varMi("hikaye.json"))
    }

    @Test(.enabled(if: getuid() != 0, "root'ta chmod etkisiz"))
    func okunamayanDosyayaYazmaz() async throws {
        let k = try kur()
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: k.dosya.path)
            k.sil()
        }
        let ilk = k.defter()
        #expect(await ilk.yukle())
        try await ilk.yerlestir(testHikayesi())
        let once = try Data(contentsOf: k.dosya)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: k.dosya.path)

        let d = k.defter()
        #expect(await d.yukle() == false)
        #expect(await d.acikMi() == false)
        await #expect(throws: HikayeDefteriHatasi.yuklenmedi) { try await d.yerlestir(testHikayesi()) }
        #expect(await d.karar(secim: nil, ayarlarTamam: true, kareHakki: 40, araligiAtla: false)
                == .bekle(.yuklenmedi))
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: k.dosya.path)
        #expect(try Data(contentsOf: k.dosya) == once)
        #expect(k.bozukKopyalar().isEmpty)
    }

    @Test func yeniSurumDokunulmaz() async throws {
        let k = try kur(); defer { k.sil() }
        let ham = Data(#"{"surum":2,"gecerli":null,"gecmis":[],"yeniAlan":{"x":1}}"#.utf8)
        try ham.write(to: k.dosya)
        let d = k.defter()
        #expect(await d.yukle() == false)
        #expect(k.bozukKopyalar().count == 1)
        #expect(try Data(contentsOf: k.dosya) == ham)
        await #expect(throws: HikayeDefteriHatasi.yuklenmedi) { try await d.yerlestir(testHikayesi()) }
        #expect(try Data(contentsOf: k.dosya) == ham)
        // Yeniden açılışta aynı içerik için ikinci kopya alınmaz.
        #expect(await k.defter().yukle() == false)
        #expect(k.bozukKopyalar().count == 1)
    }

    @Test func yeniHikayeEskisiniGecmiseAtar() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let eski = testHikayesi(gun: "2026-12-10", olusturma: hikayeAni(2026, 12, 10), kelimeler: ["fiets", "kat"])
        try await okunmusYerlestir(d, eski)
        _ = try await k.depo.svgYaz("<svg/>", ad: "kare-1", klasor: hikayeKlasoru(eski.id))
        #expect(k.varMi(hikayeKaresiYolu(hikaye: eski.id, no: 1)))

        let yeni = testHikayesi()
        try await d.yerlestir(yeni)
        let dosya = await d.dosya()
        #expect(dosya.gecerli == yeni)
        #expect(dosya.gecmis.last == HikayeIzi(gun: "2026-12-10", kelimeler: eski.kelimeler))
        #expect(!k.varMi(hikayeKlasoru(eski.id)))
        #expect(k.varMi("hikayeler"))

        let yeniden = k.defter()
        #expect(await yeniden.yukle())
        #expect(await yeniden.dosya() == dosya)
        #expect(dosya.oncekiKelimeler == Set(yeni.kelimeler + eski.kelimeler))
    }

    @Test func okunmamisinUstuneYazilmaz() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let eski = testHikayesi()
        try await d.yerlestir(eski)
        let yol = try await k.depo.svgYaz("<svg/>", ad: "kare-1", klasor: hikayeKlasoru(eski.id))
        let once = try Data(contentsOf: k.dosya)

        await #expect(throws: HikayeDefteriHatasi.bekleyenVar) { try await d.yerlestir(testHikayesi()) }
        #expect(try Data(contentsOf: k.dosya) == once)
        #expect(k.varMi(yol))
        #expect(await d.dosya().gecerli == eski)
    }

    @Test func gecmisOnDortleSinirli() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        var kimlikler: [UUID] = []
        for i in 0..<16 {
            let h = testHikayesi(gun: "2026-11-\(10 + i)", kelimeler: ["k\(i)"])
            kimlikler.append(h.id)
            try await okunmusYerlestir(d, h)
        }
        let gecmis = await d.dosya().gecmis
        #expect(gecmis.count == HikayeKurali.enCokIz)
        // En eski iz atıldı; sıra eskiden yeniye.
        #expect(gecmis.first?.gun == "2026-11-11" && gecmis.last?.gun == "2026-11-24")
        #expect(await d.dosya().gecerli?.id == kimlikler.last)
    }

    @Test func okunduBirKezYazilir() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        try await d.yerlestir(testHikayesi())
        try await d.okunduIsaretle()
        k.saat.an = hikayeSimdi.addingTimeInterval(3_600)
        try await d.okunduIsaretle()
        #expect(await d.dosya().gecerli?.okundu == hikayeSimdi)
        let yeniden = k.defter()
        #expect(await yeniden.yukle())
        #expect(await yeniden.dosya().gecerli?.okundu == hikayeSimdi)
    }

    @Test func esZamanliDegisiklikKaybolmaz() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let h = testHikayesi()
        try await d.yerlestir(h)
        async let okundu: Void = d.okunduIsaretle()
        async let cizilemedi: Void = d.kareCizilemedi(3, hikaye: h.id)
        _ = try await (okundu, cizilemedi)
        let yeniden = k.defter()
        #expect(await yeniden.yukle())
        let g = await yeniden.dosya().gecerli
        #expect(g?.okundu == hikayeSimdi)
        #expect(g?.cizilemeyenler == [3])
    }

    @Test func cizilemeyenYazilirVeSilinir() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let h = testHikayesi()
        try await d.yerlestir(h)
        try await d.kareCizilemedi(2, hikaye: h.id)
        #expect(await d.dosya().gecerli?.cizilemeyenler == [2])
        try await d.kareCizilemedi(3, hikaye: UUID())
        #expect(await d.dosya().gecerli?.cizilemeyenler == [2])
        try await d.kareyiYenidenAc(2, hikaye: h.id)
        #expect(await d.dosya().gecerli?.cizilemeyenler == [])
        let yeniden = k.defter()
        #expect(await yeniden.yukle())
        #expect(await yeniden.dosya().gecerli?.cizilemeyenler == [])
    }

    @Test func kareIsleriSirali() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        #expect(await d.kareIsleri().isEmpty)
        let h = testHikayesi()
        try await d.yerlestir(h)
        let isler = await d.kareIsleri()
        #expect(isler.allSatisfy { $0.kareMi })
        let ic = isler.compactMap { isi -> KareIsi? in if case .kare(let x) = isi { return x }; return nil }
        #expect(ic.map(\.no) == [1, 2, 3, 4])
        #expect(ic.allSatisfy { $0.hikaye == h.id && $0.sahneler == h.kareler.map(\.sahne) })
        #expect(ic[1] == kareIsi(h, no: 2))
    }

    @Test func cizilemeyenKareIstenmez() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let h = testHikayesi()
        try await d.yerlestir(h)
        try await d.kareCizilemedi(3, hikaye: h.id)
        let nolar = await d.kareIsleri().compactMap { isi -> Int? in if case .kare(let x) = isi { return x.no }; return nil }
        #expect(nolar == [1, 2, 4])
        try await d.kareyiYenidenAc(3, hikaye: h.id)
        #expect(await d.kareIsleri().count == 4)
    }

    @Test func klasorSilYalnizHikayeler() async throws {
        let k = try kur(); defer { k.sil() }
        _ = try await k.depo.svgYaz("<svg/>", ad: "kat-1-1")
        for yol in ["resimler", "hikayeler/../resimler", "hikayeler", "hikayeler/", "/hikayeler/x", "hikayeler/./"] {
            await #expect(throws: DepoHatasi.self, "\(yol)") { try await k.depo.klasorSil(yol) }
        }
        #expect(k.varMi("resimler/kat-1-1.svg"))
        // Olmayan klasör sessizce geçilir; var olan silinir.
        try await k.depo.klasorSil("hikayeler/\(UUID().uuidString)")
        let id = UUID()
        _ = try await k.depo.svgYaz("<svg/>", ad: "kare-1", klasor: hikayeKlasoru(id))
        try await k.depo.klasorSil(hikayeKlasoru(id))
        #expect(!k.varMi(hikayeKlasoru(id)))
    }

    @Test func hazirKarelerDiskten() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        #expect(await d.hazirKareler() == [:])
        let h = testHikayesi()
        try await d.yerlestir(h)
        let y1 = try await k.depo.svgYaz("<svg/>", ad: "kare-1", klasor: hikayeKlasoru(h.id))
        let y3 = try await k.depo.svgYaz("<svg/>", ad: "kare-3", klasor: hikayeKlasoru(h.id))
        #expect(y1 == "hikayeler/\(h.id.uuidString)/kare-1.svg")
        #expect(await d.hazirKareler() == [1: y1, 3: y3])
    }

    @Test func kararDefterinVerisiyle() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let secim = testSecimi()
        #expect(await d.karar(secim: secim, ayarlarTamam: true, kareHakki: 40, araligiAtla: false) == .baslat(secim))
        await d.basarisizlikEkle()
        #expect(await d.basarisizlar() == [hikayeSimdi])
        #expect(await d.karar(secim: secim, ayarlarTamam: true, kareHakki: 40, araligiAtla: false)
                == .bekle(.yakinZamandaDenendi))
        #expect(await d.karar(secim: secim, ayarlarTamam: true, kareHakki: 40, araligiAtla: true) == .baslat(secim))
        try await d.yerlestir(testHikayesi())
        #expect(await d.karar(secim: secim, ayarlarTamam: true, kareHakki: 40, araligiAtla: true)
                == .bekle(.bekleyenVar))
        #expect(k.bozukKopyalar().isEmpty)
    }

    // MARK: Oluşturma (Görev 2)

    @Test func olusturYazar() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let g = SahteGonderici([.success(hikayeYaniti())])
        let secim = HikayeSecimi(kelimeler: testSecimi().kelimeler, pencere: HikayeKurali.genisGun)
        let h = try await d.olustur(secim, gonderici: g)
        #expect(g.cagri == 1)
        #expect(g.istekler.first?.kullanici == HikayeIstemi.istek(secim: secim).kullanici)

        let gecerli = try #require(await d.dosya().gecerli)
        #expect(gecerli == h)
        #expect(gecerli.kareler.count == 4)
        #expect(gecerli.kareler[1].nl == "Het regent hard.")
        #expect(gecerli.baslik == "Ayşe en de fiets" && gecerli.baslikTr == "Ayşe ve bisiklet")
        // Yanıttaki 1, 2, 3, 4 numaraları: seçim listesinin kelimeleri, ilk geçiş sırasıyla.
        #expect(gecerli.kelimeler == ["fiets", "bord", "kat", "krijt"].map { KelimeAnahtari(lemma: $0, anlamNo: 1) })
        #expect(gecerli.pencere == HikayeKurali.genisGun)
        #expect(gecerli.gun == "2026-12-11")
        #expect(gecerli.olusturma == hikayeSimdi)
        #expect(gecerli.okundu == nil && gecerli.altyaziCozumu == nil && gecerli.cizilemeyenler.isEmpty)
        #expect(await d.basarisizlar().isEmpty)

        #expect(k.varMi("hikaye.json"))
        let yeniden = k.defter()
        #expect(await yeniden.yukle())
        #expect(await yeniden.dosya().gecerli == h)
    }

    @Test func olusturKullanilanSirasiyla() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let yanit = hikayeYaniti(kareler: [("Een.", [3]), ("Twee.", [1, 9]), ("Drie.", [4, 3]), ("Vier.", [2])])
        let h = try await d.olustur(testSecimi(), gonderici: SahteGonderici([.success(yanit)]))
        #expect(h.kelimeler == ["kat", "fiets", "krijt", "bord"].map { KelimeAnahtari(lemma: $0, anlamNo: 1) })
    }

    @Test func baglantisizKayitYazilmaz() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let g = SahteGonderici([.failure(YZHatasi.baglantiYok)])
        await #expect(throws: YZHatasi.baglantiYok) { try await d.olustur(testSecimi(), gonderici: g) }
        #expect(!k.varMi("hikaye.json"))
        #expect(await d.dosya().gecerli == nil)
        #expect(await d.basarisizlar() == [hikayeSimdi])
    }

    @Test func ikiBicimHatasindaVazgecer() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let g = SahteGonderici([.success("bozuk"), .success(hikayeYaniti(kareler: [("Een.", [1, 2, 3, 4])]))])
        await #expect(throws: YZHatasi.bicim) { try await d.olustur(testSecimi(), gonderici: g) }
        #expect(g.cagri == 2)
        #expect(!k.varMi("hikaye.json"))
        #expect(await d.basarisizlar().count == 1)
    }

    @Test func bekleyenVarkenSonnetCagrilmaz() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let eski = testHikayesi()
        try await d.yerlestir(eski)
        let g = SahteGonderici([.success(hikayeYaniti())])
        await #expect(throws: HikayeDefteriHatasi.bekleyenVar) { try await d.olustur(testSecimi(), gonderici: g) }
        #expect(g.istekler.isEmpty)
        #expect(await d.basarisizlar().isEmpty)
        #expect(await d.dosya().gecerli == eski)
    }

    @Test func yuklenmedenOlusturulmaz() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        let g = SahteGonderici([.success(hikayeYaniti())])
        await #expect(throws: HikayeDefteriHatasi.yuklenmedi) { try await d.olustur(testSecimi(), gonderici: g) }
        #expect(g.cagri == 0)
        #expect(await d.basarisizlar().isEmpty)
        #expect(!k.varMi("hikaye.json"))
    }

    @Test func okunmusHikayeninYerineYenisi() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let eski = testHikayesi(gun: "2026-12-10")
        try await okunmusYerlestir(d, eski)
        let h = try await d.olustur(testSecimi(), gonderici: SahteGonderici([.success(hikayeYaniti())]))
        let dosya = await d.dosya()
        #expect(dosya.gecerli == h)
        #expect(dosya.gecmis.last == HikayeIzi(gun: "2026-12-10", kelimeler: eski.kelimeler))
    }

    /// R4-5: ilk `olustur` Sonnet'te beklerken ikincisi ağa çıkmaz; bilet ilk bitince kalkar.
    @Test func olusturulurkenIkinciSonnetCagrilmaz() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let g = KapiliGonderici(yanit: hikayeYaniti())
        let ilk = Task { try await d.olustur(testSecimi(), gonderici: g) }
        try await bekle { g.cagri == 1 }
        #expect(g.cagri == 1)

        await #expect(throws: HikayeDefteriHatasi.olusturuluyor) { try await d.olustur(testSecimi(), gonderici: g) }
        #expect(g.cagri == 1)
        #expect(await d.basarisizlar().isEmpty)

        g.ac()
        let h = try await ilk.value
        #expect(await d.dosya().gecerli == h)
        // Bilet kalktı: şimdi engel bekleyen hikâyedir.
        await #expect(throws: HikayeDefteriHatasi.bekleyenVar) { try await d.olustur(testSecimi(), gonderici: g) }
        #expect(g.cagri == 1)
    }

    /// R4-5: aynı anda gelen iki `olustur`'dan yalnız biri Sonnet'e ulaşır, yalnız bir hikâye doğar.
    @Test func esZamanliIkiOlusturTekSonnet() async throws {
        for _ in 0..<20 {
            let k = try kur(); defer { k.sil() }
            let d = k.defter()
            #expect(await d.yukle())
            let g = SahteGonderici(varsayilan: .success(hikayeYaniti()), gecikme: .milliseconds(5))
            async let a = sonuc { try await d.olustur(testSecimi(), gonderici: g) }
            async let b = sonuc { try await d.olustur(testSecimi(), gonderici: g) }
            let (ra, rb) = await (a, b)
            #expect(g.cagri == 1)
            let basarilar = [ra, rb].compactMap { try? $0.get() }
            #expect(basarilar.count == 1)
            for r in [ra, rb] {
                if case .failure(let e) = r {
                    let h = e as? HikayeDefteriHatasi
                    #expect(h == .olusturuluyor || h == .bekleyenVar, "\(e)")
                }
            }
            #expect(await d.dosya().gecerli == basarilar.first)
            #expect(await d.basarisizlar().isEmpty)
        }
    }

    @Test func biletBasarisizliktaKalkar() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let g = SahteGonderici([.failure(YZHatasi.sunucu(503)), .success(hikayeYaniti())])
        await #expect(throws: YZHatasi.sunucu(503)) { try await d.olustur(testSecimi(), gonderici: g) }
        let h = try await d.olustur(testSecimi(), gonderici: g)
        #expect(g.cagri == 2)
        #expect(await d.dosya().gecerli == h)
    }

    @Test func biletIptaldeKalkar() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let g = SahteGonderici(varsayilan: .success(hikayeYaniti()), gecikme: .seconds(30))
        let ilk = Task { try await d.olustur(testSecimi(), gonderici: g) }
        try await bekle { g.cagri == 1 }
        ilk.cancel()
        await #expect(throws: CancellationError.self) { try await ilk.value }
        #expect(!k.varMi("hikaye.json"))
        // İptal bir başarısızlık sayılmaz: 15 dakikalık bekleme başlamaz.
        #expect(await d.basarisizlar().isEmpty)

        let h = try await d.olustur(testSecimi(), gonderici: SahteGonderici([.success(hikayeYaniti())]))
        #expect(await d.dosya().gecerli == h)
    }

    @Test(.enabled(if: getuid() != 0, "root'ta chmod etkisiz"))
    func diskHatasiBasarisizlikSayilir() async throws {
        let k = try kur()
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: k.kok.path)
            k.sil()
        }
        let d = k.defter()
        #expect(await d.yukle())
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: k.kok.path)
        await #expect(throws: (any Error).self) {
            try await d.olustur(testSecimi(), gonderici: SahteGonderici([.success(hikayeYaniti())]))
        }
        #expect(await d.basarisizlar().count == 1)
        #expect(await d.dosya().gecerli == nil)
    }

    // MARK: Altyazı çözümü (Görev 2)

    @Test func altyaziCozulur() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let h = testHikayesi()
        try await d.yerlestir(h)
        let g = SahteGonderici([.success(altyaziYaniti(h))])
        try await d.altyazilariCoz(gonderici: g)
        #expect(g.cagri == 1)
        #expect(g.istekler.first?.model == "claude-haiku-5-5")
        let cozum = try #require(await d.dosya().gecerli?.altyaziCozumu)
        #expect(cozum.sozcukler.first?.lemma == "het")
        #expect(cozum.sozcukler.count == belirtecle(altyaziMetni(h)).filter(\.kelimeMi).count)

        try await d.altyazilariCoz(gonderici: g)
        #expect(g.cagri == 1)
        let yeniden = k.defter()
        #expect(await yeniden.yukle())
        #expect(await yeniden.dosya().gecerli?.altyaziCozumu == cozum)
    }

    @Test func hikayeYoksaAltyaziCagrisiYok() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let g = SahteGonderici()
        try await d.altyazilariCoz(gonderici: g)
        #expect(g.cagri == 0)
        #expect(!k.varMi("hikaye.json"))
    }

    @Test func altyaziHatasiHikayeyiBozmaz() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let h = testHikayesi()
        try await d.yerlestir(h)
        let once = try Data(contentsOf: k.dosya)
        let g = SahteGonderici([.failure(YZHatasi.baglantiYok)])
        await #expect(throws: YZHatasi.baglantiYok) { try await d.altyazilariCoz(gonderici: g) }
        #expect(await d.dosya().gecerli == h)
        #expect(await d.dosya().gecerli?.altyaziCozumu == nil)
        #expect(try Data(contentsOf: k.dosya) == once)
    }

    @Test func altyaziCozumuBaskaHikayeyeYazilmaz() async throws {
        let k = try kur(); defer { k.sil() }
        let d = k.defter()
        #expect(await d.yukle())
        let eski = testHikayesi()
        try await okunmusYerlestir(d, eski)
        let g = KapiliGonderici(yanit: altyaziYaniti(eski))
        let cozum = Task { try await d.altyazilariCoz(gonderici: g) }
        try await bekle { g.cagri == 1 }
        let yeni = testHikayesi(kareler: ["Een.", "Twee.", "Drie.", "Vier."])
        try await d.yerlestir(yeni)
        g.ac()
        try await cozum.value
        #expect(await d.dosya().gecerli == yeni)
        #expect(await d.dosya().gecerli?.altyaziCozumu == nil)
    }
}
