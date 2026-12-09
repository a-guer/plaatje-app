import Testing
import Foundation
@testable import PlaatjeCore

private let gecerliYanit = "TEKNIK: x\nSAHNE: y\nKOPRU: yok\n<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 10 10\"><rect width=\"10\" height=\"10\"/></svg>"
private let svgsiz = "TEKNIK: x\nSAHNE: y\nKOPRU: yok\nüzgünüm"

private func geciciKok() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
}

private func kelimeIsi(_ n: Int) -> CizimIsi {
    .kelime(KelimeAnahtari(lemma: "kelime\(n)", anlamNo: 1), anlam: "anlam \(n)")
}

private final class Saat: @unchecked Sendable {
    private let kilit = NSLock()
    private var t: Date
    init(_ t: Date) { self.t = t }
    var simdi: Date { kilit.withLock { t } }
    func ilerlet(gun: Int) { kilit.withLock { t = t.addingTimeInterval(Double(gun) * 86_400) } }
    func ilerlet(saniye: Double) { kilit.withLock { t = t.addingTimeInterval(saniye) } }
}

private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

private let baslangic = Date(timeIntervalSince1970: 1_800_000_000)

private func kur(_ depo: Depo, _ g: (any MesajGonderici)?, saat: Saat = Saat(baslangic),
                 eszamanli: Int = 2, sinir: Int = 60, aralik: Duration = .seconds(60),
                 bekle: @escaping @Sendable (Duration) async throws -> Void = { _ in }) -> CizimKuyrugu {
    CizimKuyrugu(depo: depo, gonderici: { g }, saat: { saat.simdi }, takvim: utc,
                 eszamanli: eszamanli, gunlukSinir: sinir, bekle: bekle, yenidenDenemeAraligi: aralik)
}

/// Koşul gerçekleşene dek (en çok `sure`) kısa aralıklarla bakar.
private func bekleKosul(_ sure: Duration = .seconds(5), _ kosul: () async -> Bool) async -> Bool {
    let son = ContinuousClock.now + sure
    while ContinuousClock.now < son {
        if await kosul() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return await kosul()
}

private func hazirMi(_ d: CizimDurumu) -> Bool { if case .hazir = d { return true }; return false }

private func bekleDurum(_ k: CizimKuyrugu, _ isi: CizimIsi, _ beklenen: CizimDurumu) async -> Bool {
    await bekleKosul { let d = await k.durum(isi); return d == beklenen }
}

private func bekleHazir(_ k: CizimKuyrugu, _ isi: CizimIsi) async -> Bool {
    await bekleKosul { let d = await k.durum(isi); return hazirMi(d) }
}

/// `isler` içinde durumu `d` olanlar.
private func durumdakiler(_ k: CizimKuyrugu, _ isler: [CizimIsi], _ d: CizimDurumu) async -> [CizimIsi] {
    var sonuc: [CizimIsi] = []
    for i in isler { if await k.durum(i) == d { sonuc.append(i) } }
    return sonuc
}

@Suite struct CizimKuyruguTests {
    @Test func enCokIkiEsZamanli() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit), gecikme: .milliseconds(40))
        let k = kur(try Depo(kok: kok), g)
        let isler = (1...5).map(kelimeIsi)
        for i in isler { await k.iste(i) }
        for i in isler { #expect(await bekleHazir(k, i)) }
        #expect(g.cagri == 5)
        #expect(g.enCokEsZamanli <= 2)
        #expect(g.enCokEsZamanli >= 1)
    }

    @Test func gunlukSinir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit), gecikme: .milliseconds(10))
        let saat = Saat(baslangic)
        let k = kur(try Depo(kok: kok), g, saat: saat, sinir: 3)
        let isler = (1...5).map(kelimeIsi)
        for i in isler { await k.iste(i) }
        let tamam = await bekleKosul {
            var h = 0, y = 0
            for i in isler { let d = await k.durum(i); if hazirMi(d) { h += 1 }; if d == .yarin { y += 1 } }
            return h == 3 && y == 2
        }
        #expect(tamam)
        #expect(g.cagri == 3)
        saat.ilerlet(gun: 1)
        await k.baslat()
        for i in isler { #expect(await bekleHazir(k, i)) }
        #expect(g.cagri == 5)
    }

    @Test func sayacYenidenBaslamadaSifirlanmaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k1 = kur(depo, g, sinir: 2)
        for i in 1...2 { await k1.iste(kelimeIsi(i)); #expect(await bekleHazir(k1, kelimeIsi(i))) }
        await k1.kayitBekle()
        let k2 = kur(depo, g, sinir: 2)
        await k2.baslat()
        await k2.iste(kelimeIsi(3))
        #expect(await bekleDurum(k2, kelimeIsi(3), .yarin))
        #expect(g.cagri == 2)
    }

    @Test func baglantiYokSiradaKalir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.baglantiYok)], varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .baglantiYok))
        await k.baglantiGeldi()
        #expect(await bekleHazir(k, kelimeIsi(1)))
    }

    @Test func sunucuHatalari() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.sunucu(503)), .failure(YZHatasi.sunucu(400))])
        let k = kur(try Depo(kok: kok), g, eszamanli: 1)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .baglantiYok))
        await k.baglantiGeldi()
        #expect(await bekleDurum(k, kelimeIsi(1), .cizilemedi))
    }

    @Test func anahtarHatasiTekrarlanmaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.yetkisiz)], varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .anahtarHatali))
        await k.baglantiGeldi()
        try await Task.sleep(for: .milliseconds(100))
        #expect(await k.durum(kelimeIsi(1)) == .anahtarHatali)
        #expect(g.cagri == 1)
        // Ayarlar kaydedilince uygulama baslat() çağırır.
        await k.baslat()
        #expect(await bekleHazir(k, kelimeIsi(1)))
        #expect(g.cagri == 2)
    }

    @Test func ayarYokAnahtarHatali() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.ayarYok)])
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .anahtarHatali))
    }

    @Test func bozukCiktiBirKezYenidenDenenir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.success(svgsiz), .success(svgsiz)], varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .cizilemedi))
        #expect(g.cagri == 2)
        await k.iste(kelimeIsi(1), yenidenCiz: true)
        #expect(await bekleHazir(k, kelimeIsi(1)))
        #expect(g.cagri == 3)
    }

    @Test func kesildiVeBicimBirKezDenenirSonraBasarir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.kesildi)], varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleHazir(k, kelimeIsi(1)))
        #expect(g.cagri == 2)
    }

    @Test func reddedildiYenidenDenenmez() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.reddedildi)], varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .cizilemedi))
        #expect(g.cagri == 1)
    }

    @Test func kotaDoldu60SnBeklerBirKezDener() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let bekledi = Sayac()
        let g = SahteGonderici([.failure(YZHatasi.kotaDoldu)], varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g) { s in bekledi.artir(s) }
        await k.iste(kelimeIsi(1))
        #expect(await bekleHazir(k, kelimeIsi(1)))
        #expect(bekledi.sureler == [.seconds(60)])
        await k.kayitBekle()

        let g2 = SahteGonderici(varsayilan: .failure(YZHatasi.kotaDoldu))
        let k2 = kur(try Depo(kok: kok), g2)
        await k2.iste(kelimeIsi(2))
        #expect(await bekleDurum(k2, kelimeIsi(2), .baglantiYok))
        #expect(g2.cagri == 2)
    }

    @Test func iptalSiradaBirakir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(CancellationError())])
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        let cagrildi = await bekleKosul { g.cagri == 1 }
        #expect(cagrildi)
        try await Task.sleep(for: .milliseconds(50))
        #expect(g.cagri == 1)
        #expect(await k.durum(kelimeIsi(1)) == .sirada)
    }

    @Test func kapanipAcilincaSurer() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        do {
            let k = kur(depo, nil)
            await k.iste(kelimeIsi(1))
            await k.iste(kelimeIsi(2))
            #expect(await k.durum(kelimeIsi(1)) == .sirada)
        }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k2 = kur(depo, g)
        await k2.baslat()
        #expect(await bekleHazir(k2, kelimeIsi(1)))
        #expect(await bekleHazir(k2, kelimeIsi(2)))
    }

    @Test func yenidenCizimEskisiniKorur() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k = kur(depo, g)
        let isi = kelimeIsi(1)
        await k.iste(isi)
        #expect(await bekleHazir(k, isi))
        await k.iste(isi, yenidenCiz: true)
        let iki = await bekleKosul { let d = await k.durum(isi); return g.cagri == 2 && hazirMi(d) }
        #expect(iki)
        let anahtar = KelimeAnahtari(lemma: "kelime1", anlamNo: 1)
        let kayit = await depo.kelime(anahtar)
        #expect(kayit?.cizimler.count == 2)
        #expect(Set(kayit?.cizimler.map(\.dosya) ?? []).count == 2)
        #expect(await depo.svgOku(kayit?.cizimler.first?.dosya ?? "x") != nil)
    }

    @Test func varOlanResimdeBirseyYapmaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k = kur(depo, g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleHazir(k, kelimeIsi(1)))
        await k.kayitBekle()
        let k2 = kur(depo, g)
        await k2.iste(kelimeIsi(1))
        let d2 = await k2.durum(kelimeIsi(1))
        #expect(hazirMi(d2))
        try await Task.sleep(for: .milliseconds(30))
        #expect(g.cagri == 1)
    }

    @Test func ayniIsIkiKezEklenmez() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit), gecikme: .milliseconds(30))
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        await k.iste(kelimeIsi(1))
        #expect(await bekleHazir(k, kelimeIsi(1)))
        try await Task.sleep(for: .milliseconds(30))
        #expect(g.cagri == 1)
    }

    @Test func parcaSimgesiParcalarKlasorune() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k = kur(depo, g)
        let isi = CizimIsi.parca(anahtar: "ziek/x", anlam: "hasta")
        await k.iste(isi)
        #expect(await bekleDurum(k, isi, .hazir("parcalar/ziek%2Fx.svg")))
        #expect(await depo.svgOku("parcalar/ziek%2Fx.svg") != nil)
    }

    @Test func depoHatasiCizilemedi() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        // resimler klasörünün yerine dosya koy: svgYaz başarısız olur.
        try FileManager.default.removeItem(at: kok.appendingPathComponent("resimler"))
        try Data().write(to: kok.appendingPathComponent("resimler"))
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k = kur(depo, g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .cizilemedi))
    }

    @Test func göndericiNilIseDenenmez() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let k = kur(try Depo(kok: kok), nil)
        await k.iste(kelimeIsi(1))
        await k.baslat()
        await k.baglantiGeldi()
        #expect(await k.durum(kelimeIsi(1)) == .sirada)
    }

    @Test func guncellemelerAkisi() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g)
        let akis = k.guncellemeler
        let kayit = Gunluk()
        let okuyucu = Task {
            for await (_, d) in akis {
                switch d {
                case .sirada: kayit.ekle("sirada")
                case .ciziliyor: kayit.ekle("ciziliyor")
                case .hazir: kayit.ekle("hazir")
                default: kayit.ekle("?")
                }
                if hazirMi(d) { break }
            }
        }
        await k.iste(kelimeIsi(1))
        _ = await bekleKosul { kayit.liste.last == "hazir" }
        okuyucu.cancel()
        let gorulen = kayit.liste
        #expect(gorulen == ["sirada", "ciziliyor", "hazir"])
    }

    @Test func yarinIsiIsteIleDeIslenir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let saat = Saat(baslangic)
        let k = kur(try Depo(kok: kok), g, saat: saat, sinir: 1)
        await k.iste(kelimeIsi(1))
        #expect(await bekleHazir(k, kelimeIsi(1)))
        await k.iste(kelimeIsi(2))
        #expect(await bekleDurum(k, kelimeIsi(2), .yarin))
        saat.ilerlet(gun: 1)
        await k.iste(kelimeIsi(2))
        #expect(await bekleHazir(k, kelimeIsi(2)))
    }

    @Test func baglantiGeldiBaslatOncesiKuyruguSilmez() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        do { let k = kur(depo, nil); await k.iste(kelimeIsi(1)); await k.iste(kelimeIsi(2)) }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k2 = kur(depo, g)
        await k2.baglantiGeldi()
        await k2.baslat()
        #expect(await bekleHazir(k2, kelimeIsi(1)))
        #expect(await bekleHazir(k2, kelimeIsi(2)))
    }

    @Test func isteBaslatOncesiEskiIsleriKorur() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        do { let k = kur(depo, nil); await k.iste(kelimeIsi(1)); await k.iste(kelimeIsi(2)) }
        do { let k = kur(depo, nil); await k.iste(kelimeIsi(3)) }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k3 = kur(depo, g)
        await k3.baslat()
        for i in 1...3 { #expect(await bekleHazir(k3, kelimeIsi(i))) }
    }

    @Test func gunSayaciBaglantiGeldiOncesiKorunur() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k1 = kur(depo, g, sinir: 1)
        await k1.iste(kelimeIsi(1))
        #expect(await bekleHazir(k1, kelimeIsi(1)))
        await k1.kayitBekle()
        let k2 = kur(depo, g, sinir: 1)
        await k2.baglantiGeldi()
        await k2.iste(kelimeIsi(2))
        #expect(await bekleDurum(k2, kelimeIsi(2), .yarin))
        #expect(g.cagri == 1)
    }

    @Test func ayniLemmaFarkliAnlamEzilmez() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        // Mandal: ikinci çağrı başlayana dek ilki dönmez; çizimler kesin çakışır.
        let g = SahteGonderici(varsayilan: .success(gecerliYanit), kapiEsigi: 2)
        let k = kur(depo, g)
        let a = KelimeAnahtari(lemma: "z", anlamNo: 1)
        let x = CizimIsi.kelime(a, anlam: "x"), y = CizimIsi.kelime(a, anlam: "y")
        await k.iste(x); await k.iste(y, yenidenCiz: true)
        #expect(await bekleHazir(k, x)); #expect(await bekleHazir(k, y))
        let dosyalar = await depo.kelime(a)?.cizimler.map(\.dosya) ?? []
        #expect(g.cagri == 2)
        #expect(dosyalar.count == 2)
        #expect(Set(dosyalar).count == 2)
        for d in dosyalar { #expect(await depo.svgOku(d) != nil) }
    }

    @Test func genelHataBekleyenleriDeIsaretler() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .failure(YZHatasi.yetkisiz), gecikme: .milliseconds(20))
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .anahtarHatali))
        for i in 2...5 { await k.iste(kelimeIsi(i)) }
        for i in 1...5 { #expect(await bekleDurum(k, kelimeIsi(i), .anahtarHatali)) }
        #expect(g.cagri == 1)
    }

    @Test func eszamanliGenelHataTumuIsaretlenir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .failure(YZHatasi.yetkisiz), gecikme: .milliseconds(20))
        let k = kur(try Depo(kok: kok), g)
        for i in 1...5 { await k.iste(kelimeIsi(i)) }
        for i in 1...5 { #expect(await bekleDurum(k, kelimeIsi(i), .anahtarHatali)) }
        #expect(g.cagri <= 2)
    }

    @Test func genelHataSonrasiYeniIsCagriYapmaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.yetkisiz)], varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .anahtarHatali))
        await k.iste(kelimeIsi(2))
        #expect(await k.durum(kelimeIsi(2)) == .anahtarHatali)
        try await Task.sleep(for: .milliseconds(30))
        #expect(g.cagri == 1)
        await k.baslat()
        #expect(await bekleHazir(k, kelimeIsi(1)))
        #expect(await bekleHazir(k, kelimeIsi(2)))
        #expect(g.cagri == 3)
    }

    @Test func baglantiGeldiAnahtarHatasiniTemizlemez() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.yetkisiz)], varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .anahtarHatali))
        await k.baglantiGeldi()
        await k.iste(kelimeIsi(2))
        try await Task.sleep(for: .milliseconds(30))
        #expect(await k.durum(kelimeIsi(2)) == .anahtarHatali)
        #expect(g.cagri == 1)
    }

    @Test func baglantiGeldiBaglantiHatasiniTemizler() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.baglantiYok)], varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .baglantiYok))
        await k.iste(kelimeIsi(2))
        #expect(await k.durum(kelimeIsi(2)) == .baglantiYok)
        #expect(g.cagri == 1)
        await k.baglantiGeldi()
        #expect(await bekleHazir(k, kelimeIsi(1)))
        #expect(await bekleHazir(k, kelimeIsi(2)))
    }

    @Test func bozukGirdiTumKuyruguDusurmez() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let gun = Saat(baslangic)
        let bugun = utc.dateComponents([.year, .month, .day], from: gun.simdi)
        let gunAdi = String(format: "%04d-%02d-%02d", bugun.year!, bugun.month!, bugun.day!)
        try await depo.kuyrukKaydet(Data(
            #"{"gun":"\#(gunAdi)","sayac":1,"isler":[{"isi":{"yeni":{}},"durum":"sirada"},{"isi":{"parca":{"anahtar":"a","anlam":"b"}},"durum":"sirada"}]}"#.utf8))
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k = kur(depo, g, saat: gun, sinir: 2)
        await k.baslat()
        #expect(await bekleHazir(k, .parca(anahtar: "a", anlam: "b")))
        // Sayaç korundu: 1 + 1 = 2 -> sınır doldu.
        await k.iste(kelimeIsi(9))
        #expect(await bekleDurum(k, kelimeIsi(9), .yarin))
    }

    @Test func isteIlkCagridaDiskIsiniIsler() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        do { let k = kur(depo, nil); await k.iste(kelimeIsi(1)) }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k2 = kur(depo, g)
        await k2.iste(kelimeIsi(1))
        #expect(await bekleHazir(k2, kelimeIsi(1)))
        #expect(g.cagri == 1)
    }

    // MARK: Geçici bağlantı hatası (R23)

    @Test func geciciKesintiSureDolunca() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.sunucu(503))], varsayilan: .success(gecerliYanit))
        let saat = Saat(baslangic)
        let k = kur(try Depo(kok: kok), g, saat: saat)
        let isler = (1...5).map(kelimeIsi)
        await k.iste(isler[0])
        #expect(await bekleDurum(k, isler[0], .baglantiYok))
        for i in isler[1...3] { await k.iste(i) }
        for i in isler[0...3] { #expect(await k.durum(i) == .baglantiYok) }
        #expect(g.cagri == 1)
        // Vekil geri geldi, baglantiGeldi() hiç çağrılmadı; süre doldu.
        saat.ilerlet(saniye: 61)
        await k.iste(isler[4])
        for i in isler { #expect(await bekleHazir(k, i)) }
        #expect(g.cagri == 6)   // 503 + 5 başarı
    }

    @Test func sureDolmadanCagriYok() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.sunucu(503))], varsayilan: .success(gecerliYanit))
        let saat = Saat(baslangic)
        let k = kur(try Depo(kok: kok), g, saat: saat)
        let isler = (1...5).map(kelimeIsi)
        await k.iste(isler[0])
        #expect(await bekleDurum(k, isler[0], .baglantiYok))
        for i in isler[1...3] { await k.iste(i) }
        #expect(g.cagri == 1)
        saat.ilerlet(saniye: 30)
        await k.iste(isler[4])
        #expect(await k.durum(isler[4]) == .baglantiYok)
        try await Task.sleep(for: .milliseconds(30))
        for i in isler { #expect(await k.durum(i) == .baglantiYok) }
        #expect(g.cagri == 1)
    }

    @Test func basariBaglantiYokIsleriniGeriAlir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        // 1. çağrı bağlantı hatası, 2. çağrı başarı; ikisi de kapı açılana dek dönmez.
        let g = KapiliGonderici([.failure(YZHatasi.baglantiYok)], varsayilan: .success(gecerliYanit), kapali: [1, 2])
        let k = kur(try Depo(kok: kok), g)
        let isler = (1...4).map(kelimeIsi)
        await k.iste(isler[0]); await k.iste(isler[1])
        #expect(await bekleKosul { g.cagri == 2 })
        await k.iste(isler[2]); await k.iste(isler[3])
        g.ac(1)
        // Biri başarısız, bekleyen ikisi işaretli; diğeri hâlâ uçuşta.
        #expect(await bekleKosul { await durumdakiler(k, isler, .baglantiYok).count == 3 })
        g.ac(2)
        for i in isler { #expect(await bekleHazir(k, i)) }
        #expect(g.cagri == 5)
    }

    @Test func anahtarHatasiBaglantiYokIleEzilmez() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = KapiliGonderici([.failure(YZHatasi.yetkisiz), .failure(YZHatasi.baglantiYok)],
                                varsayilan: .success(gecerliYanit), kapali: [1, 2])
        let saat = Saat(baslangic)
        let k = kur(try Depo(kok: kok), g, saat: saat)
        let isler = (1...2).map(kelimeIsi)
        await k.iste(isler[0]); await k.iste(isler[1])
        #expect(await bekleKosul { g.cagri == 2 })
        g.ac(1)
        #expect(await bekleKosul { await durumdakiler(k, isler, .anahtarHatali).count == 1 })
        g.ac(2)
        #expect(await bekleKosul { await durumdakiler(k, isler, .baglantiYok).count == 1 })
        // Ne süre dolması ne baglantiGeldi() anahtar hatasını kaldırır.
        saat.ilerlet(saniye: 61)
        await k.iste(kelimeIsi(3))
        #expect(await k.durum(kelimeIsi(3)) == .anahtarHatali)
        await k.baglantiGeldi()
        await k.iste(kelimeIsi(4))
        #expect(await k.durum(kelimeIsi(4)) == .anahtarHatali)
        try await Task.sleep(for: .milliseconds(30))
        #expect(g.cagri == 2)
    }

    @Test func baglantiGeldiAnahtarHatasindaBaglantiYokIsiniBirakir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = KapiliGonderici([.failure(YZHatasi.baglantiYok), .failure(YZHatasi.yetkisiz)],
                                varsayilan: .success(gecerliYanit), kapali: [1, 2])
        let k = kur(try Depo(kok: kok), g)
        let isler = (1...2).map(kelimeIsi)
        await k.iste(isler[0]); await k.iste(isler[1])
        #expect(await bekleKosul { g.cagri == 2 })
        g.ac(1)
        #expect(await bekleKosul { await durumdakiler(k, isler, .baglantiYok).count == 1 })
        g.ac(2)
        #expect(await bekleKosul { await durumdakiler(k, isler, .anahtarHatali).count == 1 })
        let bekleyen = try #require(await durumdakiler(k, isler, .baglantiYok).first)
        await k.baglantiGeldi()
        try await Task.sleep(for: .milliseconds(30))
        // Hiçbir şey çalıştırmayacakken "sirada" görünmez.
        #expect(await k.durum(bekleyen) == .baglantiYok)
        #expect(g.cagri == 2)
    }

    @Test func gunDegisinceGenelHataDurumunuAlir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let saat = Saat(baslangic)
        do {
            let k0 = kur(depo, SahteGonderici(varsayilan: .success(gecerliYanit)), saat: saat, sinir: 1)
            await k0.iste(kelimeIsi(1))
            #expect(await bekleHazir(k0, kelimeIsi(1)))
            await k0.iste(kelimeIsi(2))
            #expect(await bekleDurum(k0, kelimeIsi(2), .yarin))
            await k0.kayitBekle()
        }
        // Daha büyük sınırla yeniden açılış: "yarın" işi diskten gelir, yeni iş çağrı yapabilir.
        let g = SahteGonderici([.failure(YZHatasi.baglantiYok)], varsayilan: .success(gecerliYanit))
        let k = kur(depo, g, saat: saat, sinir: 60, aralik: .seconds(1_000_000))
        await k.iste(kelimeIsi(3))
        #expect(await bekleDurum(k, kelimeIsi(3), .baglantiYok))
        #expect(await k.durum(kelimeIsi(2)) == .yarin)
        saat.ilerlet(gun: 1)
        await k.iste(kelimeIsi(4))
        #expect(await k.durum(kelimeIsi(4)) == .baglantiYok)
        #expect(await k.durum(kelimeIsi(2)) == .baglantiYok)
        #expect(g.cagri == 1)
    }

    @Test func dortYuzlukGenelHataKoymaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.sunucu(400))], varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .cizilemedi))
        await k.iste(kelimeIsi(2))
        #expect(await bekleHazir(k, kelimeIsi(2)))
        #expect(g.cagri == 2)
    }
}

/// Sıralı yanıtlı, kapılı sahte gönderici: `kapali` içindeki çağrı numaraları (1'den, geliş sırasıyla)
/// `ac` çağrılana dek dönmez (en çok 5 sn). Uçuştaki işlerin bitiş sırasını test belirler.
private final class KapiliGonderici: MesajGonderici, @unchecked Sendable {
    private let kilit = NSLock()
    private var yanitlar: [Result<String, Error>]
    private let varsayilan: Result<String, Error>
    private let kapali: Set<Int>
    private var acik: Set<Int> = []
    private var _cagri = 0

    init(_ yanitlar: [Result<String, Error>], varsayilan: Result<String, Error>, kapali: Set<Int>) {
        self.yanitlar = yanitlar
        self.varsayilan = varsayilan
        self.kapali = kapali
    }

    var cagri: Int { kilit.withLock { _cagri } }
    func ac(_ n: Int) { kilit.withLock { _ = acik.insert(n) } }

    func gonder(_ istek: MesajIstegi) async throws -> MesajYaniti {
        let (n, r): (Int, Result<String, Error>) = kilit.withLock {
            _cagri += 1
            return (_cagri, yanitlar.isEmpty ? varsayilan : yanitlar.removeFirst())
        }
        if kapali.contains(n) {
            let son = ContinuousClock.now + .seconds(5)
            while !kilit.withLock({ acik.contains(n) }) && ContinuousClock.now < son {
                try await Task.sleep(for: .milliseconds(1))
            }
        }
        return MesajYaniti(metin: try r.get(), girdiToken: 1, ciktiToken: 1)
    }
}

private final class Gunluk: @unchecked Sendable {
    private let kilit = NSLock()
    private var l: [String] = []
    var liste: [String] { kilit.withLock { l } }
    func ekle(_ s: String) { kilit.withLock { l.append(s) } }
}

private final class Sayac: @unchecked Sendable {
    private let kilit = NSLock()
    private var s: [Duration] = []
    var sureler: [Duration] { kilit.withLock { s } }
    func artir(_ d: Duration) { kilit.withLock { s.append(d) } }

}

@Suite struct KuyrukSinirAyariTests {
    @Test func sinirYukselinceYarinIsleriCizilir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g, sinir: 1)
        await k.iste(kelimeIsi(1))
        #expect(await bekleHazir(k, kelimeIsi(1)))
        await k.iste(kelimeIsi(2))
        #expect(await bekleDurum(k, kelimeIsi(2), .yarin))
        await k.sinirlariAyarla(eszamanli: 2, gunlukSinir: 2)
        #expect(await bekleHazir(k, kelimeIsi(2)))
        #expect(g.cagri == 2)
    }

    @Test func eszamanlilikDegisir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit), gecikme: .milliseconds(40))
        let k = kur(try Depo(kok: kok), g, eszamanli: 2)
        await k.sinirlariAyarla(eszamanli: 1, gunlukSinir: 60)
        let isler = (1...4).map(kelimeIsi)
        for i in isler { await k.iste(i) }
        for i in isler { #expect(await bekleHazir(k, i)) }
        #expect(g.enCokEsZamanli == 1)
    }

    @Test func sinirDusunceBekleyenlerYarina() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g, sinir: 10)
        await k.iste(kelimeIsi(1))
        #expect(await bekleHazir(k, kelimeIsi(1)))
        await k.sinirlariAyarla(eszamanli: 2, gunlukSinir: 1)
        await k.iste(kelimeIsi(2))
        #expect(await bekleDurum(k, kelimeIsi(2), .yarin))
        #expect(g.cagri == 1)
    }
}
