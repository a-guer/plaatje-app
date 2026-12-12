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
                 bekle: @escaping @Sendable (Duration) async throws -> Void = { _ in },
                 uyu: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) })
    -> CizimKuyrugu {
    CizimKuyrugu(depo: depo, gonderici: { g }, saat: { saat.simdi }, takvim: utc,
                 eszamanli: eszamanli, gunlukSinir: sinir, bekle: bekle, yenidenDenemeAraligi: aralik, uyu: uyu)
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

    @Test func ayarYokKendiDurumunuAlir() async throws {
        // Adres/ayar hatası anahtar hatası değildir; kendi durumu var, kendiliğinden yenilenmez.
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.ayarYok)], varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .ayarHatali))
        await k.iste(kelimeIsi(2))
        #expect(await k.durum(kelimeIsi(2)) == .ayarHatali)
        await k.baglantiGeldi()
        try await Task.sleep(for: .milliseconds(50))
        #expect(await k.durum(kelimeIsi(1)) == .ayarHatali)
        #expect(g.cagri == 1)
        await k.baslat()
        #expect(await bekleHazir(k, kelimeIsi(1)))
        #expect(await bekleHazir(k, kelimeIsi(2)))
    }

    @Test func baslatBaglantiBekleyenleriDeSirayaAlir() async throws {
        // Ayarlar kaydedilince (baslat) bağlantı bekleyen işler takılı kalmaz.
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.baglantiYok)], varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .baglantiYok))
        await k.iste(kelimeIsi(2))
        #expect(await k.durum(kelimeIsi(2)) == .baglantiYok)
        await k.baslat()
        #expect(await bekleHazir(k, kelimeIsi(1)))
        #expect(await bekleHazir(k, kelimeIsi(2)))
    }

    @Test func ucArdisikSunucuHatasiCizilemedi() async throws {
        // Hep 5xx alan "zehirli" iş sonsuza dek bağlantı bekler gibi durmaz.
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .failure(YZHatasi.sunucu(502)))
        let k = kur(try Depo(kok: kok), g, eszamanli: 1)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .baglantiYok))
        await k.baglantiGeldi()
        #expect(await bekleKosul { g.cagri == 2 })
        #expect(await bekleDurum(k, kelimeIsi(1), .baglantiYok))
        await k.baglantiGeldi()
        #expect(await bekleDurum(k, kelimeIsi(1), .cizilemedi))
        #expect(g.cagri == 3)
        // Genel bayrak düşer: yeni iş denenir.
        g.yanitlariDegistir([], varsayilan: .success(gecerliYanit))
        await k.iste(kelimeIsi(2))
        #expect(await bekleHazir(k, kelimeIsi(2)))
    }

    @Test func sunucuHatasiSayaciBasariylaSifirlanir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.sunucu(502)), .failure(YZHatasi.sunucu(502))],
                               varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g, eszamanli: 1)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .baglantiYok))
        await k.baglantiGeldi()
        #expect(await bekleKosul { g.cagri == 2 })
        #expect(await bekleDurum(k, kelimeIsi(1), .baglantiYok))
        await k.baglantiGeldi()
        #expect(await bekleHazir(k, kelimeIsi(1)))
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
        #expect(await bekleDurum(k2, kelimeIsi(2), .yogun))
        #expect(g2.cagri == 2)
    }

    @Test func yogunGenelVeSureliDir() async throws {
        // İkinci 429: iş "yoğun" olur (bağlantı yok değil), bekleyenler çağrı yapmaz; süre dolunca yeniden denenir.
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.kotaDoldu), .failure(YZHatasi.kotaDoldu)],
                               varsayilan: .success(gecerliYanit))
        let saat = Saat(baslangic)
        let k = kur(try Depo(kok: kok), g, saat: saat, eszamanli: 1)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .yogun))
        await k.iste(kelimeIsi(2))
        #expect(await k.durum(kelimeIsi(2)) == .yogun)
        #expect(g.cagri == 2)
        saat.ilerlet(saniye: 61)
        await k.iste(kelimeIsi(3))
        for i in 1...3 { #expect(await bekleHazir(k, kelimeIsi(i))) }
        await k.kayitBekle()
        // Kalıcı dosyada da "yoğun" kalır, yeniden açılışta sıraya döner.
    }

    @Test func yogunAnahtarHatasiniEzmez() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = KapiliGonderici([.failure(YZHatasi.yetkisiz), .failure(YZHatasi.kotaDoldu), .failure(YZHatasi.kotaDoldu)],
                                varsayilan: .success(gecerliYanit), kapali: [1, 2])
        let k = kur(try Depo(kok: kok), g)
        let isler = (1...3).map(kelimeIsi)
        await k.iste(isler[0]); await k.iste(isler[1])
        #expect(await bekleKosul { g.cagri == 2 })
        await k.iste(isler[2])
        g.ac(1)
        #expect(await bekleDurum(k, isler[0], .anahtarHatali))
        g.ac(2)
        #expect(await bekleDurum(k, isler[1], .yogun))
        #expect(await k.durum(isler[2]) == .anahtarHatali)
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

/// Sahte uyku: istenen süreleri kaydeder, gerçekte kısa uyur.
private final class SahteUyku: @unchecked Sendable {
    private let kilit = NSLock()
    private var s: [Duration] = []
    var sureler: [Duration] { kilit.withLock { s } }
    func uyu(_ d: Duration) async throws {
        kilit.withLock { s.append(d) }
        try await Task.sleep(for: .milliseconds(5))
    }
}

@Suite struct KuyrukYoklamaTests {
    @Test func geriCekilmeAraliklari() {
        #expect((0..<6).map(GeriCekilme.aralik) == [.seconds(15), .seconds(60), .seconds(300), .seconds(300),
                                                    .seconds(300), .seconds(300)])
    }

    @Test func baglantiBekleyenIsVarkenGeriCekilerekYoklar() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .failure(YZHatasi.baglantiYok))
        let uyku = SahteUyku()
        let k = kur(try Depo(kok: kok), g, uyu: uyku.uyu)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .baglantiYok))
        // Kendiliğinden yeniden dener: 15 sn → 60 sn → 5 dk → 5 dk …
        #expect(await bekleKosul { uyku.sureler.count >= 5 })
        #expect(Array(uyku.sureler.prefix(5)) == [.seconds(15), .seconds(60), .seconds(300), .seconds(300), .seconds(300)])
        // Her uyanışta en çok bir deneme turu: çağrılar uyanış sayısını geçmez (döngü değil).
        #expect(g.cagri <= uyku.sureler.count + 1)
        // Bağlantı geldi: iş çizilir, yoklama durur.
        g.yanitlariDegistir([], varsayilan: .success(gecerliYanit))
        #expect(await bekleHazir(k, kelimeIsi(1)))
        try await Task.sleep(for: .milliseconds(40))
        let n = uyku.sureler.count
        try await Task.sleep(for: .milliseconds(60))
        #expect(uyku.sureler.count == n)
    }

    @Test func yogunIsDeYoklanir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.kotaDoldu), .failure(YZHatasi.kotaDoldu)],
                               varsayilan: .success(gecerliYanit))
        let uyku = SahteUyku()
        let k = kur(try Depo(kok: kok), g, uyu: uyku.uyu)
        await k.iste(kelimeIsi(1))
        #expect(await bekleHazir(k, kelimeIsi(1)))
        #expect(uyku.sureler.first == .seconds(15))
    }

    @Test func kaliciHatadaVeBosKuyruktaYoklamaYok() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.yetkisiz)], varsayilan: .success(gecerliYanit))
        let uyku = SahteUyku()
        let k = kur(try Depo(kok: kok), g, uyu: uyku.uyu)
        await k.iste(kelimeIsi(1))
        #expect(await bekleDurum(k, kelimeIsi(1), .anahtarHatali))
        try await Task.sleep(for: .milliseconds(50))
        #expect(uyku.sureler.isEmpty)
        #expect(g.cagri == 1)
    }
}

/// İptali yok sayan kapı: `bekle()` çağrıları `ac()` gelene dek dönmez.
private actor Kapi {
    private var acik = false
    private var bekleyenler: [CheckedContinuation<Void, Never>] = []
    func bekle() async {
        if acik { return }
        await withCheckedContinuation { bekleyenler.append($0) }
    }
    func ac() { acik = true; bekleyenler.forEach { $0.resume() }; bekleyenler = [] }
}

private final class SiradaSayaci: @unchecked Sendable {
    private let kilit = NSLock()
    private var n = 0
    var sayi: Int { kilit.withLock { n } }
    func artir() { kilit.withLock { n += 1 } }
}

@Suite struct KuyrukArtikTests {
    @Test func baglantiDonusuYalnizCizimdenSonra() {
        #expect(!cizimBaglantiDonusuMu(onceki: nil, yeni: .hazir("resimler/a.svg")))
        #expect(!cizimBaglantiDonusuMu(onceki: .yok, yeni: .hazir("resimler/a.svg")))
        #expect(cizimBaglantiDonusuMu(onceki: .ciziliyor, yeni: .hazir("resimler/a.svg")))
        #expect(!cizimBaglantiDonusuMu(onceki: .ciziliyor, yeni: .baglantiYok))
    }

    /// M5 (gerileme): iptali yok sayan uyku. Yoklama başarıyla durduktan sonra eski döngü uyansa da
    /// kuyruğa hiçbir iş yeniden sıralanmaz, gönderici yeniden çağrılmaz.
    @Test func yoklamaDurduktanSonraYenidenSiralamaYok() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici([.failure(YZHatasi.baglantiYok)], varsayilan: .success(gecerliYanit))
        let kapi = Kapi()
        let k = kur(try Depo(kok: kok), g, uyu: { _ in await kapi.bekle() })
        let a = kelimeIsi(1)
        let sirada = SiradaSayaci()
        let dinleyici = Task { for await (_, d) in k.guncellemeler where d == .sirada { sirada.artir() } }
        defer { dinleyici.cancel() }
        await k.iste(a)
        #expect(await bekleDurum(k, a, .baglantiYok))    // yoklama başladı, uyku kapıda
        await k.baglantiGeldi()                          // iş yeniden denenir ve başarır: yoklama durur
        #expect(await bekleHazir(k, a))
        try await Task.sleep(for: .milliseconds(30))
        let cagri = g.cagri, siradaSayisi = sirada.sayi
        await kapi.ac()                                  // eski döngü uyanır
        try await Task.sleep(for: .milliseconds(80))
        #expect(g.cagri == cagri)
        #expect(sirada.sayi == siradaSayisi)
    }

    /// M6 (gerileme): ayarHatali ve yogun diskte kendi durumlarıyla kalır; yeni kuyruk baslat() ile ikisini de çizer.
    @Test func ayarHataliVeYogunDosyadaKalir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let a = kelimeIsi(1), b = kelimeIsi(2)
        do {
            let k = kur(depo, SahteGonderici([.failure(YZHatasi.ayarYok)], varsayilan: .success(gecerliYanit)))
            await k.iste(a)
            #expect(await bekleDurum(k, a, .ayarHatali))
            await k.kayitBekle()
        }
        do {
            // Yeni kuyruk a'yı diskten ayarHatali olarak yükler; b iki kez 429 alıp yogun olur.
            let g = SahteGonderici(varsayilan: .failure(YZHatasi.kotaDoldu))
            let k = kur(depo, g, uyu: { _ in try await Task.sleep(for: .seconds(3600)) })
            await k.iste(b)
            #expect(await bekleDurum(k, b, .yogun))
            #expect(await k.durum(a) == .ayarHatali)
            await k.kayitBekle()
        }
        let ham = try #require(await depo.kuyruk())
        let nesne = try #require(try JSONSerialization.jsonObject(with: ham) as? [String: Any])
        let isler = try #require(nesne["isler"] as? [[String: Any]])
        #expect(isler.count == 2)
        #expect(isler.compactMap { $0["durum"] as? String }.sorted() == ["ayarHatali", "yogun"])
        // Yeni kuyruk, çalışan gönderici, baslat(): ikisi de çizilir.
        let k = kur(depo, SahteGonderici(varsayilan: .success(gecerliYanit)))
        await k.baslat()
        #expect(await bekleHazir(k, a))
        #expect(await bekleHazir(k, b))
    }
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

// MARK: Hikâye kareleri (Plan 4, K3, R4-13)

private let kareYaniti = "SAHNE: s\n<svg viewBox=\"0 0 512 384\"><rect width=\"1\" height=\"1\"/></svg>"

private func kare(_ h: Hikaye, _ no: Int) -> CizimIsi { .kare(kareIsi(h, no: no)) }

private func kareler(_ h: Hikaye, _ nolar: ClosedRange<Int> = 1...4) -> [CizimIsi] { nolar.map { kare(h, $0) } }

private func hazirSayisi(_ k: CizimKuyrugu, _ isler: [CizimIsi]) async -> Int {
    var n = 0
    for i in isler where hazirMi(await k.durum(i)) { n += 1 }
    return n
}

/// Kuyruk dosyasındaki işler (JSON nesneleri).
private func dosyadakiIsler(_ depo: Depo) async throws -> [[String: Any]] {
    let ham = try #require(await depo.kuyruk())
    let nesne = try #require(try JSONSerialization.jsonObject(with: ham) as? [String: Any])
    return try #require(nesne["isler"] as? [[String: Any]])
}

/// Açılana dek (en çok 5 sn) her çağrıyı bekleten gönderici: uçuştaki işin ne zaman biteceğini sınama seçer.
private final class KapiliKareGonderici: MesajGonderici, @unchecked Sendable {
    private let kilit = NSLock()
    private var _cagri = 0
    private var acik = false
    private let sonuc: Result<String, Error>

    init(_ sonuc: Result<String, Error> = .success(kareYaniti)) { self.sonuc = sonuc }

    var cagri: Int { kilit.withLock { _cagri } }
    func ac() { kilit.withLock { acik = true } }

    func gonder(_ istek: MesajIstegi) async throws -> MesajYaniti {
        kilit.withLock { _cagri += 1 }
        let son = ContinuousClock.now + .seconds(5)
        while !kilit.withLock({ acik }) && ContinuousClock.now < son { try await Task.sleep(for: .milliseconds(2)) }
        return MesajYaniti(metin: try sonuc.get(), girdiToken: 1, ciktiToken: 1)
    }
}

private func durumAdi(_ d: CizimDurumu) -> String {
    switch d {
    case .sirada: "sirada"
    case .ciziliyor: "ciziliyor"
    case .hazir: "hazir"
    case .yarin: "yarin"
    case .yok: "yok"
    default: "?"
    }
}

@Suite struct KuyrukKareTests {
    @Test func kareKelimeyiBekletmez() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .success(kareYaniti), gecikme: .milliseconds(400))
        let k = kur(try Depo(kok: kok), g, eszamanli: 2)
        let h = testHikayesi()
        await k.hikayeyiBildir(h.id)
        let kareIsleri = kareler(h)
        for i in kareIsleri { await k.iste(i) }
        let kelime = kelimeIsi(1)
        await k.iste(kelime)
        // İlk tur: bir kare ve kelime uçuşta; kelime kareler bitene dek beklemez.
        #expect(await k.durum(kelime) == .ciziliyor)
        #expect(await durumdakiler(k, kareIsleri, .ciziliyor).count == 1)
        #expect(await bekleHazir(k, kelime))
        #expect(await hazirSayisi(k, kareIsleri) <= 1)
        for i in kareIsleri { #expect(await bekleHazir(k, i)) }
        #expect(g.enCokEsZamanli == 2)
    }

    @Test func ucustaEnCokBirKare() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let g = SahteGonderici(varsayilan: .success(kareYaniti), gecikme: .milliseconds(20))
        let k = kur(depo, g, eszamanli: 3)
        let h = testHikayesi()
        await k.hikayeyiBildir(h.id)
        let isler = kareler(h)
        for i in isler { await k.iste(i) }
        for (n, i) in isler.enumerated() {
            #expect(await bekleDurum(k, i, .hazir(hikayeKaresiYolu(hikaye: h.id, no: n + 1))))
            #expect(await depo.svgOku("hikayeler/\(h.id.uuidString)/kare-\(n + 1).svg") != nil)
        }
        #expect(g.enCokEsZamanli == 1)
        #expect(g.cagri == 4)
    }

    @Test func eszamanliBirdeKelimeOnce() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        // Gecikme, dört `iste` ve ilk denetim sürerken 1. karenin uçuşta kalması için: paylaşılan CI'da 150 ms yetmedi
        // (`tas-3b`, kare 1 denetimden önce bitti).
        let g = SahteGonderici(varsayilan: .success(kareYaniti), gecikme: .seconds(1))
        let k = kur(try Depo(kok: kok), g, eszamanli: 1)
        let h = testHikayesi()
        await k.hikayeyiBildir(h.id)
        let isler = [kare(h, 1), kare(h, 2), kelimeIsi(1), kelimeIsi(2)]
        for i in isler { await k.iste(i) }
        #expect(await k.durum(kare(h, 1)) == .ciziliyor)
        for i in isler { #expect(await bekleHazir(k, i)) }
        let istekler = g.istekler
        #expect(istekler.map { $0.system == CizimTarzi.kare ? "kare" : "kelime" } == ["kare", "kelime", "kelime", "kare"])
        let sahneler = h.kareler.map(\.sahne)
        #expect(istekler.first?.kullanici == CizimIstemi.kareIstegi(sahneler: sahneler, no: 1).kullanici)
        #expect(istekler.last?.kullanici == CizimIstemi.kareIstegi(sahneler: sahneler, no: 2).kullanici)
    }

    @Test func kareRezerveDokunmaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let saat = Saat(baslangic)
        let g = SahteGonderici(varsayilan: .success(kareYaniti))
        let k = kur(try Depo(kok: kok), g, saat: saat, sinir: 12)
        let h = testHikayesi()
        await k.hikayeyiBildir(h.id)
        let ilk = (1...10).map(kelimeIsi)
        for i in ilk { await k.iste(i) }
        for i in ilk { #expect(await bekleHazir(k, i)) }
        #expect(g.cagri == 10)

        let isi = kare(h, 1)
        let akis = k.guncellemeler
        let kayit = Gunluk()
        let okuyucu = Task {
            for await (j, d) in akis where j == isi { kayit.ekle(durumAdi(d)) }
        }
        defer { okuyucu.cancel() }
        // 10 + 0 + 2 < 12 tutmaz: kare yarına kalır, kelime payı (2) kelimelerindir.
        await k.iste(isi)
        #expect(await k.durum(isi) == .yarin)
        await k.iste(kelimeIsi(11))
        #expect(await bekleHazir(k, kelimeIsi(11)))
        #expect(await k.durum(isi) == .yarin)
        #expect(g.cagri == 11)

        saat.ilerlet(gun: 1)
        await k.baslat()
        #expect(await bekleHazir(k, isi))
        #expect(g.cagri == 12)
        #expect(await bekleKosul { kayit.liste.last == "hazir" })
        #expect(kayit.liste == ["sirada", "yarin", "sirada", "ciziliyor", "hazir"])
    }

    @Test func kareHakkiHesabi() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit))
        let k = kur(try Depo(kok: kok), g, sinir: 60)
        #expect(await k.kareHakki() == 50)
        let ilk = (1...46).map(kelimeIsi)
        for i in ilk { await k.iste(i) }
        for i in ilk { #expect(await bekleHazir(k, i)) }
        #expect(await k.kareHakki() == 4)
        let son = (47...50).map(kelimeIsi)
        for i in son { await k.iste(i) }
        for i in son { #expect(await bekleHazir(k, i)) }
        #expect(await k.kareHakki() == 0)

        let kok10 = geciciKok(); defer { try? FileManager.default.removeItem(at: kok10) }
        let k10 = kur(try Depo(kok: kok10), g, sinir: 10)
        #expect(await k10.kareHakki() == 8)
    }

    @Test func kareHakkiUcustakiniSayar() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .success(gecerliYanit), gecikme: .milliseconds(150))
        let k = kur(try Depo(kok: kok), g, sinir: 60)
        await k.iste(kelimeIsi(1))
        #expect(await k.durum(kelimeIsi(1)) == .ciziliyor)
        #expect(await k.kareHakki() == 49)
        #expect(await bekleHazir(k, kelimeIsi(1)))
        #expect(await k.kareHakki() == 49)
    }

    @Test func kareIsiYenidenAcilistaSurer() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let saat = Saat(baslangic)
        let h = testHikayesi()
        let isler = kareler(h, 1...2)
        do {
            // Sınır 2 = kelime payı 2: bugün kare çizilmez.
            let k = kur(depo, SahteGonderici(varsayilan: .success(kareYaniti)), saat: saat, sinir: 2)
            await k.hikayeyiBildir(h.id)
            for i in isler { await k.iste(i) }
            for i in isler { #expect(await k.durum(i) == .yarin) }
            await k.kayitBekle()
        }
        let dosya = try await dosyadakiIsler(depo)
        #expect(dosya.count == 2)
        #expect(dosya.allSatisfy { ($0["isi"] as? [String: Any])?["kare"] != nil })
        #expect(dosya.compactMap { $0["durum"] as? String } == ["yarin", "yarin"])

        saat.ilerlet(gun: 1)
        let g = SahteGonderici(varsayilan: .success(kareYaniti))
        let k2 = kur(depo, g, saat: saat)
        await k2.hikayeyiBildir(h.id)
        await k2.baslat()
        for i in isler { #expect(await bekleHazir(k2, i)) }
        #expect(g.cagri == 2)
    }

    @Test func bildirilmedenKareBaslamaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let g = SahteGonderici(varsayilan: .success(kareYaniti))
        let k = kur(try Depo(kok: kok), g)
        let h = testHikayesi()
        let isi = kare(h, 1)
        await k.iste(isi)
        await k.baslat()
        try await Task.sleep(for: .milliseconds(50))
        #expect(await k.durum(isi) == .sirada)
        #expect(g.cagri == 0)
        await k.hikayeyiBildir(h.id)
        #expect(await bekleHazir(k, isi))
        #expect(g.cagri == 1)
    }

    @Test func eskiHikayeKareleriBirakilir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let g = SahteGonderici(varsayilan: .success(kareYaniti))
        let k = kur(depo, g)
        let a = testHikayesi(), b = testHikayesi()
        let isler = kareler(a, 1...2)
        for i in isler { await k.iste(i) }
        for i in isler { #expect(await k.durum(i) == .sirada) }
        await k.hikayeyiBildir(b.id)
        for i in isler { #expect(await k.durum(i) == .yok) }
        await k.kayitBekle()
        #expect(try await dosyadakiIsler(depo).isEmpty)
        try await Task.sleep(for: .milliseconds(30))
        #expect(g.cagri == 0)
    }

    @Test func eskiHikayeBirakilirkenDigerleriKalir() async throws {
        // Gönderici yok: hiçbir iş başlamaz, kimin kaldığı görülür.
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let k = kur(depo, nil)
        let a = testHikayesi(), b = testHikayesi()
        let eski = kareler(a, 1...2), yeni = kare(b, 1), kelime = kelimeIsi(1)
        for i in eski + [yeni, kelime] { await k.iste(i) }
        await k.hikayeyiBildir(b.id)
        for i in eski { #expect(await k.durum(i) == .yok) }
        #expect(await k.durum(yeni) == .sirada)
        #expect(await k.durum(kelime) == .sirada)
        await k.kayitBekle()
        #expect(try await dosyadakiIsler(depo).count == 2)
        // Hikâye kalmadı (nil): onun kareleri de bırakılır.
        await k.hikayeyiBildir(nil)
        #expect(await k.durum(yeni) == .yok)
        #expect(await k.durum(kelime) == .sirada)
    }

    @Test func ucustakiEskiKareKlasorYaratmaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let g = SahteGonderici(varsayilan: .success(kareYaniti), gecikme: .milliseconds(150))
        let k = kur(depo, g)
        let a = testHikayesi(), b = testHikayesi()
        let isi = kare(a, 1)
        await k.hikayeyiBildir(a.id)
        await k.iste(isi)
        #expect(await k.durum(isi) == .ciziliyor)
        await k.hikayeyiBildir(b.id)
        // Uçuştaki iş bildirimde bırakılmaz; bitince sessizce bırakılır.
        #expect(await k.durum(isi) == .ciziliyor)
        #expect(await bekleKosul { await k.durum(isi) == .yok })
        await k.kayitBekle()
        #expect(g.cagri == 1)
        // A'nın klasörünü bildirim yarattı (boş); silmek `yerlestir`'in işidir (bkz.
        // yerlestirSonrasiBitenEskiKareKlasorYaratmaz). Eski kare oraya yazılmadı.
        let aKlasoru = kok.appendingPathComponent(hikayeKlasoru(a.id)).path
        #expect(((try? FileManager.default.contentsOfDirectory(atPath: aKlasoru)) ?? []).isEmpty)
        #expect(await k.kareHakki() == 50)
        #expect(try await dosyadakiIsler(depo).isEmpty)
    }

    @Test func kareBicimYanlissaBirKezYenidenIster() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let kareDegil = "SAHNE: s\n<svg viewBox=\"0 0 512 512\"><rect width=\"1\" height=\"1\"/></svg>"
        let g = SahteGonderici([.success(kareDegil)], varsayilan: .success(kareYaniti))
        let k = kur(depo, g)
        let h = testHikayesi()
        await k.hikayeyiBildir(h.id)
        await k.iste(kare(h, 1))
        #expect(await bekleHazir(k, kare(h, 1)))
        #expect(g.cagri == 2)
        let svg = try #require(await depo.svgOku(hikayeKaresiYolu(hikaye: h.id, no: 1)))
        #expect(svg.contains("0 0 512 384"))
    }

    @Test func mevcutKareYenidenCizilmez() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let h = testHikayesi()
        _ = try await depo.svgYaz("<svg viewBox=\"0 0 512 384\"/>", ad: "kare-2", klasor: hikayeKlasoru(h.id))
        let g = SahteGonderici(varsayilan: .success(kareYaniti))
        let k = kur(depo, g)
        await k.hikayeyiBildir(h.id)
        await k.iste(kare(h, 2))
        #expect(await k.durum(kare(h, 2)) == .hazir(hikayeKaresiYolu(hikaye: h.id, no: 2)))
        try await Task.sleep(for: .milliseconds(30))
        #expect(g.cagri == 0)
    }

    // MARK: R4-27: kare yazımı klasör yaratmaz

    @Test func yerlestirSonrasiBitenEskiKareKlasorYaratmaz() async throws {
        // Sıra elle kurulur: A'nın karesi uçuşta → yerlestir(B) A'nın klasörünü siler → kare biter →
        // ancak sonra hikayeyiBildir(B). Eski kare A'nın klasörünü yeniden yaratmaz, kuyrukta A işi kalmaz.
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let defter = HikayeDefteri(depo: depo, saat: { hikayeSimdi }, takvim: hikayeTakvimi)
        #expect(await defter.yukle())
        let a = testHikayesi(), b = testHikayesi()
        try await defter.yerlestir(a)
        try await defter.okunduIsaretle()

        let g = KapiliKareGonderici()
        let k = kur(depo, g)
        await k.hikayeyiBildir(a.id)
        let isi = kare(a, 1)
        await k.iste(isi)
        #expect(await bekleKosul { g.cagri == 1 })
        #expect(await k.durum(isi) == .ciziliyor)

        try await defter.yerlestir(b)
        let aKlasoru = kok.appendingPathComponent(hikayeKlasoru(a.id)).path
        #expect(!FileManager.default.fileExists(atPath: aKlasoru))
        g.ac()
        await k.kayitBekle()

        #expect(!FileManager.default.fileExists(atPath: aKlasoru))
        #expect(await k.durum(isi) == .yok)
        #expect(try await dosyadakiIsler(depo).isEmpty)
        #expect(await k.kareHakki() == 50)

        // Yeni hikâye bildirilince onun kareleri kendi klasörüne çizilir.
        await k.hikayeyiBildir(b.id)
        await k.iste(kare(b, 1))
        #expect(await bekleHazir(k, kare(b, 1)))
        #expect(await depo.svgOku(hikayeKaresiYolu(hikaye: b.id, no: 1)) != nil)
    }

    @Test func bildirimKlasoruYaratir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let k = kur(try Depo(kok: kok), nil)
        let h = testHikayesi()
        await k.hikayeyiBildir(h.id)
        var dizin: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: kok.appendingPathComponent(hikayeKlasoru(h.id)).path,
                                               isDirectory: &dizin))
        #expect(dizin.boolValue)
    }

    @Test func klasorYaratilamazsaKareBaslamaz() async throws {
        // `hikayeler` bir dosya: klasör yaratılamaz; boşuna Opus çağrısı yapılmaz, kare sırada bekler.
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try Data().write(to: kok.appendingPathComponent("hikayeler"))
        let g = SahteGonderici(varsayilan: .success(kareYaniti))
        let k = kur(depo, g)
        let h = testHikayesi()
        await k.hikayeyiBildir(h.id)
        await k.iste(kare(h, 1))
        try await Task.sleep(for: .milliseconds(50))
        #expect(await k.durum(kare(h, 1)) == .sirada)
        #expect(g.cagri == 0)
        // Engel kalkınca bir sonraki bildirim klasörü yaratır ve kare çizilir.
        try FileManager.default.removeItem(at: kok.appendingPathComponent("hikayeler"))
        await k.hikayeyiBildir(h.id)
        #expect(await bekleHazir(k, kare(h, 1)))
    }

    @Test func klasoruSilinenKareSessizceBirakilir() async throws {
        // Geçerli hikâyenin klasörü uçuş sırasında silinirse: hata durumu yok, yeniden deneme yok, sayaç artmaz;
        // yeni bildirim gelene dek başka kare başlamaz.
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let g = KapiliKareGonderici()
        let k = kur(depo, g)
        let h = testHikayesi()
        await k.hikayeyiBildir(h.id)
        await k.iste(kare(h, 1))
        await k.iste(kare(h, 2))
        #expect(await bekleKosul { g.cagri == 1 })
        try await depo.klasorSil(hikayeKlasoru(h.id))
        g.ac()
        #expect(await bekleDurum(k, kare(h, 1), .yok))
        await k.kayitBekle()
        #expect(!FileManager.default.fileExists(atPath: kok.appendingPathComponent(hikayeKlasoru(h.id)).path))
        #expect(await k.durum(kare(h, 2)) == .sirada)
        #expect(g.cagri == 1)
        #expect(await k.kareHakki() == 50)
        await k.hikayeyiBildir(h.id)
        #expect(await bekleHazir(k, kare(h, 2)))
    }

    @Test func ucustakiEskiKareHatasiGenelHataKoymaz() async throws {
        // Uçuştayken hikâyesi değişen kare başarısız olsa da sessizce bırakılır: genel hata, yoklama yok.
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let g = KapiliKareGonderici(.failure(YZHatasi.yetkisiz))
        let k = kur(depo, g)
        let a = testHikayesi(), b = testHikayesi()
        await k.hikayeyiBildir(a.id)
        await k.iste(kare(a, 1))
        #expect(await bekleKosul { g.cagri == 1 })
        await k.hikayeyiBildir(b.id)
        g.ac()
        #expect(await bekleDurum(k, kare(a, 1), .yok))
        await k.kayitBekle()
        // Genel hata konmadı: yeni iş çağrı yapar (anahtar hatası olsaydı çağrısız .anahtarHatali alırdı).
        await k.iste(kelimeIsi(1))
        #expect(await bekleKosul { g.cagri == 2 })
    }

    @Test func kelimeVeParcaKlasorleriniYaratir() async throws {
        // Kelime ve parça yazımları eskisi gibi klasörü kendileri yaratır.
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        for ad in ["resimler", "parcalar"] {
            try? FileManager.default.removeItem(at: kok.appendingPathComponent(ad))
        }
        let k = kur(depo, SahteGonderici(varsayilan: .success(gecerliYanit)))
        let parca = CizimIsi.parca(anahtar: "ziek", anlam: "hasta")
        await k.iste(kelimeIsi(1))
        await k.iste(parca)
        #expect(await bekleHazir(k, kelimeIsi(1)))
        #expect(await bekleDurum(k, parca, .hazir("parcalar/ziek.svg")))
        let kayit = await depo.kelime(KelimeAnahtari(lemma: "kelime1", anlamNo: 1))
        #expect(await depo.svgOku(kayit?.cizimler.last?.dosya ?? "x") != nil)
    }
}
