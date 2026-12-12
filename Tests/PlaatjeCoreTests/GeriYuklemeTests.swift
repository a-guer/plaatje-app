import Testing
import Foundation
@testable import PlaatjeCore

/// Şimdiki kitaplık (A): `.bozuk-*` kurtarma dosyaları dahil.
private let eskiAgac: [String: Data] = [
    "kelimeler.json": Data(#"[{"id":"huis"}]"#.utf8),
    "ogrenme.json": Data(#"{"kayitlar":{"huis":1}}"#.utf8),
    "ogrenme.json.bozuk-1": Data("{bozuk".utf8),
    "aksam.json": Data("{}".utf8),
    "metinler/A.json": Data(#"{"baslik":"eski"}"#.utf8),
    "resimler/huis-1-1.svg": Data("<svg>huis</svg>".utf8),
    "resimler/ikili.bin": Data((0...255).map { UInt8($0) }),
]

/// Yüklenecek yedek (B).
private let yeniAgac: [String: Data] = [
    "kelimeler.json": Data(#"[{"id":"boom"},{"id":"kat"}]"#.utf8),
    "tarama.json": Data(#"{"esik":0,"atlandi":true}"#.utf8),
    "metinler/B.json": Data(#"{"baslik":"yeni"}"#.utf8),
    "resimler/boom-1-1.svg": Data("<svg>boom</svg>".utf8),
]

private struct Kurulum {
    let ust: URL
    var kok: URL { ust.appendingPathComponent("Plaatje") }
    init() { ust = yedekTestUstu() }
    func sil() { try? FileManager.default.removeItem(at: ust) }
}

/// Dolu kök A ve hazırlanmış (bekleyen) yedek B.
private func hazirKurulum() throws -> Kurulum {
    let k = Kurulum()
    try yedekTestAgaciYaz(eskiAgac, k.kok)
    try GeriYukleme.hazirla(yedekTestYedegi(yeniAgac, ayarlar: yedekTestAyarlari), kok: k.kok)
    return k
}

/// Hiçbir yarım iş kalmadı: işaret, hazırlık, eski klasör, yarım silinmiş çöp klasörü (N3) ve kökte damga yok.
private func temiz(_ kok: URL) -> Bool {
    !yedekTestVarMi(GeriYukleme.isaret(kok: kok)) && !yedekTestVarMi(GeriYukleme.hazirlik(kok: kok))
        && !yedekTestVarMi(GeriYukleme.eski(kok: kok)) && copler(kok).isEmpty
        && !yedekTestVarMi(kok.appendingPathComponent(GeriYukleme.hazirlikDamgasi))
        && !yedekTestVarMi(kok.appendingPathComponent(GeriYukleme.eskiDamgasi))
}

/// Klasörün içeriği, Plaatje'nin damgası (`.plaatje-hazirlik`, `.plaatje-eski`) hariç. Bir hata ya da çökme kökte
/// damga bırakabilir (zararsız; yedeğe girmez); sonraki açılış onu siler: `temiz` bunu da denetler.
private func klasorIcerigi(_ url: URL) -> [String: Data] {
    yedekTestAgaci(url).filter { $0.key != GeriYukleme.hazirlikDamgasi && $0.key != GeriYukleme.eskiDamgasi }
}

/// Kökün yanındaki çöp klasörleri (`.<ad>.silinecek-<UUID>`).
private func copler(_ kok: URL) -> [String] {
    let ust = kok.deletingLastPathComponent()
    return ((try? FileManager.default.contentsOfDirectory(atPath: ust.path)) ?? [])
        .filter { GeriYukleme.copMu($0, kok: kok) }
}

/// Takasın K → E adımından sonra E'ye yazılan damga (N2): elle kurulan "Plaatje'nin E'si" de taşır.
private func eskiyiDamgala(_ kok: URL) throws {
    try Data().write(to: GeriYukleme.eski(kok: kok).appendingPathComponent(GeriYukleme.eskiDamgasi))
}

/// Bir klasörün o anki kopyası (çökme benzetimi: süreç tam bu adımdan önce öldü).
private func anlikKopya(_ ust: URL) -> URL {
    let hedef = yedekTestUstu()
    try? FileManager.default.removeItem(at: hedef)
    try? FileManager.default.copyItem(at: ust, to: hedef)
    return hedef
}

private let guvenlikAdi1 = "Plaatje-once-2026-11-01-120000.plaatje"
private let guvenlikAdi2 = "Plaatje-once-2026-12-01-120000.plaatje"

/// Güvenlik klasörüne doğru biçimli bir güvenlik yedeği koyar.
@discardableResult
private func guvenlikYedegiKoy(_ agac: [String: Data], kok: URL, ad: String) throws -> URL {
    let klasor = GeriYukleme.guvenlikKlasoru(kok: kok)
    try FileManager.default.createDirectory(at: klasor, withIntermediateDirectories: true)
    let url = klasor.appendingPathComponent(ad)
    try YedekBicimi.kodla(yedekTestYedegi(agac)).write(to: url)
    return url
}

/// `GeriYukleme.acilis`'ı kaydedici kapanışlarla çalıştırır: uygulanan ayarlar ve önbellek silme sayısı.
private func acilisDene(_ kok: URL, pid: Int32? = nil, yasiyor: Bool = false,
                        adimlar: DosyaAdimlari = DosyaAdimlari())
    -> (sonuc: GeriYukleme.Acilis, ayarlar: [YedekAyarlari], temizlik: Int) {
    var ayarlar: [YedekAyarlari] = [], temizlik = 0
    let s = GeriYukleme.acilis(kok: kok, eskiSurec: pid, yasiyor: { _ in yasiyor }, uyu: { _ in },
                               uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                               ayarlariUygula: { ayarlar.append($0) }, onbellegiSil: { temizlik += 1 },
                               adimlar: adimlar)
    return (s, ayarlar, temizlik)
}

/// Sonraki açılışlar: iş bitene (`nil`) dek en çok 3 kez. Her `.yuklendi`'de kök yeni ağaçtır.
private func onarimAcilislari(_ kok: URL, _ yeni: [String: Data]) -> Int {
    var yuklendi = 0
    for _ in 0..<3 {
        guard let s = GeriYukleme.bekleyeniUygula(kok: kok, uygulamaSurumu: "t") else { break }
        if case .yuklendi = s {
            yuklendi += 1
            #expect(klasorIcerigi(kok) == yeni)
        }
    }
    return yuklendi
}

@Suite struct GeriYuklemeTests {
    @Test func yollar() {
        let kok = URL(fileURLWithPath: "/u/Library/Application Support/Plaatje", isDirectory: true)
        #expect(GeriYukleme.hazirlik(kok: kok).path == "/u/Library/Application Support/Plaatje-geri-yukleme")
        #expect(GeriYukleme.isaret(kok: kok).path == "/u/Library/Application Support/Plaatje-geri-yukleme.json")
        #expect(GeriYukleme.eski(kok: kok).path == "/u/Library/Application Support/Plaatje-eski")
        #expect(GeriYukleme.guvenlikKlasoru(kok: kok).path
                == "/u/Library/Application Support/Plaatje-guvenlik-yedekleri")
    }

    @Test func geriYuklemeGuvenlikYedegiAlir() throws {
        let k = try hazirKurulum(); defer { k.sil() }
        // Hazırlık köke dokunmaz; işaret `hazir`.
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(yedekTestIsareti(kok: k.kok)?.asama == .hazir)
        #expect(klasorIcerigi(GeriYukleme.hazirlik(kok: k.kok)) == yeniAgac)

        let sonuc = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "0.3.0",
                                                simdi: Date(timeIntervalSince1970: 1_796_000_000),
                                                takvim: yedekTestUTC())
        guard case let .yuklendi(url?, ayarlar) = sonuc else {
            Issue.record("beklenen .yuklendi(url, _), gelen \(String(describing: sonuc))"); return
        }
        #expect(ayarlar == yedekTestAyarlari)
        #expect(klasorIcerigi(k.kok) == yeniAgac)
        #expect(url.deletingLastPathComponent().standardizedFileURL.path
                == GeriYukleme.guvenlikKlasoru(kok: k.kok).standardizedFileURL.path)
        #expect(url.lastPathComponent == "Plaatje-once-2026-11-30-005320.plaatje")
        let guvenlik = try YedekBicimi.coz(try Data(contentsOf: url))
        #expect(Dictionary(uniqueKeysWithValues: guvenlik.dosyalar.map { ($0.yol, $0.veri) }) == eskiAgac)
        #expect(guvenlik.uygulamaSurumu == "0.3.0")
        #expect(temiz(k.kok))
        // İkinci açılışta bekleyen yok; güvenlik yedeği yerinde.
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "0.3.0") == nil)
        #expect(yedekTestVarMi(url))
    }

    @Test func guvenlikYedegiAyniSaniyedeUstuneYazilmaz() throws {
        let simdi = Date(timeIntervalSince1970: 1_796_000_000)
        let k = try hazirKurulum(); defer { k.sil() }
        _ = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdi: simdi, takvim: yedekTestUTC())
        try GeriYukleme.hazirla(yedekTestYedegi(eskiAgac), kok: k.kok)
        let ikinci = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdi: simdi,
                                                 takvim: yedekTestUTC())
        guard case let .yuklendi(url?, _) = ikinci else { Issue.record("yüklenmedi"); return }
        #expect(url.lastPathComponent == "Plaatje-once-2026-11-30-005320-2.plaatje")
        let guvenlikler = yedekTestGuvenlikAgaclari(kok: k.kok)
        #expect(guvenlikler.count == 2 && guvenlikler.contains(eskiAgac) && guvenlikler.contains(yeniAgac))
        #expect(klasorIcerigi(k.kok) == eskiAgac)
    }

    @Test func simdikiAyarlarGuvenlikYedegineGirer() throws {
        let k = try hazirKurulum(); defer { k.sil() }
        let simdiki = YedekAyarlari(adres: "http://eski:1", taramaDurumu: .tamamlandi)
        guard case let .yuklendi(url?, ayarlar) = GeriYukleme.bekleyeniUygula(
            kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: simdiki) else { Issue.record("yüklenmedi"); return }
        #expect(ayarlar == yedekTestAyarlari)
        #expect(try YedekBicimi.coz(try Data(contentsOf: url)).ayarlar == simdiki)
    }

    @Test func yarimKalanTakasOnarilir() throws {
        let fm = FileManager.default
        // 1. E var, K yok, M `guvenlikAlindi`, H var (K → E bitmiş, H → K olmamış).
        do {
            let k = try hazirKurulum(); defer { k.sil() }
            try fm.moveItem(at: k.kok, to: GeriYukleme.eski(kok: k.kok))
            try yedekTestIsaretiYaz(.guvenlikAlindi, kok: k.kok, guvenlikYedegi: "/yok/once.plaatje")
            let s = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t")
            guard case let .yuklendi(url?, ayarlar) = s else { Issue.record("1: \(String(describing: s))"); return }
            #expect(ayarlar == yedekTestAyarlari)
            #expect(klasorIcerigi(k.kok) == yeniAgac)
            #expect(yedekTestGuvenlikAgaclari(kok: k.kok) == [eskiAgac])
            #expect(yedekTestVarMi(url))
            #expect(temiz(k.kok))
        }
        // 2. E var, K yok, M yok.
        do {
            let k = Kurulum(); defer { k.sil() }
            try yedekTestAgaciYaz(eskiAgac, GeriYukleme.eski(kok: k.kok))
            #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == nil)
            #expect(klasorIcerigi(k.kok) == eskiAgac)
            #expect(temiz(k.kok))
        }
        // 3. M `takasBitti`, H yok, E ve K var.
        do {
            let k = Kurulum(); defer { k.sil() }
            try yedekTestAgaciYaz(yeniAgac, k.kok)
            try yedekTestAgaciYaz(eskiAgac, GeriYukleme.eski(kok: k.kok))
            try eskiyiDamgala(k.kok)
            try yedekTestIsaretiYaz(.takasBitti, kok: k.kok, guvenlikYedegi: "/g/Plaatje-once-1.plaatje")
            let s = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t")
            #expect(s == .yuklendi(guvenlikYedegi: URL(fileURLWithPath: "/g/Plaatje-once-1.plaatje"),
                                   ayarlar: yedekTestAyarlari))
            #expect(klasorIcerigi(k.kok) == yeniAgac)
            #expect(temiz(k.kok))
        }
        // 4. M `guvenlikAlindi`, H yok, E ve K var (H → K bitmiş, alındı yazılamamış).
        do {
            let k = Kurulum(); defer { k.sil() }
            try yedekTestAgaciYaz(yeniAgac, k.kok)
            try yedekTestAgaciYaz(eskiAgac, GeriYukleme.eski(kok: k.kok))
            try eskiyiDamgala(k.kok)
            try yedekTestIsaretiYaz(.guvenlikAlindi, kok: k.kok, guvenlikYedegi: "/g/o.plaatje")
            let s = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t")
            #expect(s == .yuklendi(guvenlikYedegi: URL(fileURLWithPath: "/g/o.plaatje"), ayarlar: yedekTestAyarlari))
            #expect(klasorIcerigi(k.kok) == yeniAgac)
            #expect(temiz(k.kok))
        }
        // 5. M yok, H var: onu gösteren işaret yok, silinmez (I2).
        do {
            let k = Kurulum(); defer { k.sil() }
            try yedekTestAgaciYaz(eskiAgac, k.kok)
            try yedekTestAgaciYaz(["metinler/B.json": Data("{".utf8)], GeriYukleme.hazirlik(kok: k.kok))
            #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == nil)
            #expect(klasorIcerigi(k.kok) == eskiAgac)
            #expect(klasorIcerigi(GeriYukleme.hazirlik(kok: k.kok)) == ["metinler/B.json": Data("{".utf8)])
        }
        // 6. M yok, E ve K var: E'yi gösteren işaret yok, silinmez (I2); K dokunulmaz.
        do {
            let k = Kurulum(); defer { k.sil() }
            try yedekTestAgaciYaz(yeniAgac, k.kok)
            try yedekTestAgaciYaz(eskiAgac, GeriYukleme.eski(kok: k.kok))
            #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == nil)
            #expect(klasorIcerigi(k.kok) == yeniAgac)
            #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == eskiAgac)
        }
    }

    // MARK: Damgalar ve güvenli silme (R3-44, N2, N3)

    @Test func hazirlikVeEskiDamgaTasir() throws {
        let k = try hazirKurulum(); defer { k.sil() }
        let h = GeriYukleme.hazirlik(kok: k.kok), e = GeriYukleme.eski(kok: k.kok)
        #expect(yedekTestVarMi(h.appendingPathComponent(GeriYukleme.hazirlikDamgasi)))
        // Damga yedeğe ve hazırlık özetine girmez (nokta dosyası): takas yine yapılır.
        let eSilinmez = DosyaAdimlari { if $0 == .sil(e) { throw YedekTestDiskDolu() } }
        guard case .yuklendi = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t",
                                                           simdikiAyarlar: YedekAyarlari(), simdi: Date(),
                                                           takvim: .current, adimlar: eSilinmez) else {
            Issue.record("yüklenmedi"); return
        }
        #expect(yedekTestVarMi(e.appendingPathComponent(GeriYukleme.eskiDamgasi)))
        // Yeni kökte hazırlık damgası kalmaz.
        #expect(!yedekTestVarMi(k.kok.appendingPathComponent(GeriYukleme.hazirlikDamgasi)))
        #expect(klasorIcerigi(k.kok) == yeniAgac)
    }

    @Test func yetimDamgaliHazirlikSilinir() throws {
        // R3-44: işaret silindi, hazırlık silinemeden süreç öldü. Damgalı, işaretsiz H sonraki açılışta silinir;
        // yeni bir yükleme engellenmez.
        let k = try hazirKurulum(); defer { k.sil() }
        try FileManager.default.removeItem(at: GeriYukleme.isaret(kok: k.kok))
        #expect(acilisDene(k.kok).sonuc == .ac(geriYukleme: nil, kurtarilan: nil))
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(temiz(k.kok))
        // Açılışa uğramadan hazırla da damgalı yetimi siler.
        let b = try hazirKurulum(); defer { b.sil() }
        try FileManager.default.removeItem(at: GeriYukleme.isaret(kok: b.kok))
        try GeriYukleme.hazirla(yedekTestYedegi(["metinler/C.json": Data("{}".utf8)]), kok: b.kok)
        #expect(klasorIcerigi(GeriYukleme.hazirlik(kok: b.kok)) == ["metinler/C.json": Data("{}".utf8)])
    }

    @Test func yetimDamgaliEskiSilinir() throws {
        // Takas bitti, işaret silindi ama E kaldı (damgalı): içeriği doğrulanmış güvenlik yedeğinde, silinir.
        let k = Kurulum(); defer { k.sil() }
        try yedekTestAgaciYaz(yeniAgac, k.kok)
        try yedekTestAgaciYaz(eskiAgac, GeriYukleme.eski(kok: k.kok))
        try eskiyiDamgala(k.kok)
        #expect(acilisDene(k.kok).sonuc == .ac(geriYukleme: nil, kurtarilan: nil))
        #expect(klasorIcerigi(k.kok) == yeniAgac)
        #expect(temiz(k.kok))
    }

    @Test func bitmisTakasinIsaretiKullaniciKlasorunuSilmez() throws {
        // N2: E silindi, işaret silinemedi (`takasBitti` / `eskiSilinecek`); kullanıcı sonra `Plaatje-eski`
        // adlı kendi klasörünü kurdu. Damgasız E Plaatje'nin değildir: silinmez, yalnız bayat işaret gider.
        let kopya: [String: Data] = ["notlarim.txt": Data("benim".utf8)]
        for asama in [GeriYukleme.Isaret.Asama.takasBitti, .eskiSilinecek] {
            let k = Kurulum(); defer { k.sil() }
            try yedekTestAgaciYaz(yeniAgac, k.kok)
            try yedekTestAgaciYaz(kopya, GeriYukleme.eski(kok: k.kok))
            try yedekTestIsaretiYaz(asama, kok: k.kok, guvenlikYedegi: "/g/o.plaatje")
            _ = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t")
            #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == kopya, "\(asama)")
            #expect(!yedekTestVarMi(GeriYukleme.isaret(kok: k.kok)), "\(asama)")
            #expect(klasorIcerigi(k.kok) == yeniAgac, "\(asama)")
            // hazirla da damgasız E'yi silmez.
            try yedekTestIsaretiYaz(asama, kok: k.kok)
            #expect(throws: YedekHatasi.klasorAdiDolu("Plaatje-eski")) {
                try GeriYukleme.hazirla(yedekTestYedegi(yeniAgac), kok: k.kok)
            }
            #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == kopya, "\(asama)")
        }
    }

    @Test func yarimSilmeKalintiBirakmaz() throws {
        // N3: klasör önce atomik olarak çöp adına taşınır, sonra silinir. Silme yarıda düşerse (ya da süreç
        // ölürse) H/E adı çoktan boşalmıştır; kalan çöp sonraki açılışta süpürülür.
        let k = try hazirKurulum(); defer { k.sil() }
        let copSilinmez = DosyaAdimlari { adim in
            if case .sil(let u) = adim, GeriYukleme.copMu(u.lastPathComponent, kok: k.kok) {
                throw YedekTestDiskDolu()
            }
        }
        guard case .yuklendi = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t",
                                                           simdikiAyarlar: YedekAyarlari(), simdi: Date(),
                                                           takvim: .current, adimlar: copSilinmez) else {
            Issue.record("yüklenmedi"); return
        }
        #expect(!yedekTestVarMi(GeriYukleme.eski(kok: k.kok)))
        #expect(!copler(k.kok).isEmpty)
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == nil)
        #expect(klasorIcerigi(k.kok) == yeniAgac)
        #expect(temiz(k.kok))
    }

    @Test func eskiDamgasiYazilamazsaKokGeriGelir() throws {
        // K → E'den sonra damga yazılamazsa takas yapılmaz: E köke geri taşınır, veri yerinde.
        let k = try hazirKurulum(); defer { k.sil() }
        let damga = GeriYukleme.eski(kok: k.kok).appendingPathComponent(GeriYukleme.eskiDamgasi)
        let s = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                            simdi: Date(), takvim: .current,
                                            adimlar: DosyaAdimlari { if $0 == .yaz(damga) { throw YedekTestDiskDolu() } })
        #expect(s == .vazgecildi(.yazilamadi))
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(!yedekTestVarMi(k.kok.appendingPathComponent(GeriYukleme.eskiDamgasi)))
        #expect(temiz(k.kok))
    }

    // MARK: İşaretsiz klasörler (I2)

    @Test func kullanicininEskiKlasoruAcilistaKalir() throws {
        // Kullanıcı Finder'da kitaplığının kopyasını `Plaatje-eski` adıyla almış; bekleyen yükleme yok.
        let kopya: [String: Data] = ["kelimeler.json": Data("elle".utf8), "notlarim.txt": Data("benim".utf8)]
        let k = Kurulum(); defer { k.sil() }
        try yedekTestAgaciYaz(eskiAgac, k.kok)
        try yedekTestAgaciYaz(kopya, GeriYukleme.eski(kok: k.kok))
        for _ in 0..<2 {
            let a = acilisDene(k.kok)
            #expect(a.sonuc == .ac(geriYukleme: nil, kurtarilan: nil))
            #expect(a.ayarlar.isEmpty && a.temizlik == 0)
            #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == kopya)
            #expect(klasorIcerigi(k.kok) == eskiAgac)
        }
        // Bayat (alındısız, hazırlıksız) ya da okunamayan bir işaret de E'yi göstermez: yalnız işaret gider.
        try yedekTestIsaretiYaz(.hazir, kok: k.kok)
        #expect(acilisDene(k.kok).sonuc == .ac(geriYukleme: nil, kurtarilan: nil))
        #expect(!yedekTestVarMi(GeriYukleme.isaret(kok: k.kok)))
        #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == kopya)
        try Data("{yarım".utf8).write(to: GeriYukleme.isaret(kok: k.kok))
        #expect(acilisDene(k.kok).sonuc == .ac(geriYukleme: nil, kurtarilan: nil))
        #expect(!yedekTestVarMi(GeriYukleme.isaret(kok: k.kok)))
        #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == kopya)
        #expect(klasorIcerigi(k.kok) == eskiAgac)
    }

    @Test func yabanciKlasorVarkenHazirlanmaz() throws {
        let fm = FileManager.default
        let kopya: [String: Data] = ["notlarim.txt": Data("benim".utf8)]
        // İşaretsiz E: hazırlık hiç başlamaz; E, kök ve iz yok.
        do {
            let k = Kurulum(); defer { k.sil() }
            try yedekTestAgaciYaz(eskiAgac, k.kok)
            try yedekTestAgaciYaz(kopya, GeriYukleme.eski(kok: k.kok))
            #expect(throws: YedekHatasi.klasorAdiDolu("Plaatje-eski")) {
                try GeriYukleme.hazirla(yedekTestYedegi(yeniAgac), kok: k.kok)
            }
            #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == kopya)
            #expect(!yedekTestVarMi(GeriYukleme.isaret(kok: k.kok)))
            #expect(!yedekTestVarMi(GeriYukleme.hazirlik(kok: k.kok)))
            #expect(klasorIcerigi(k.kok) == eskiAgac)
        }
        // İşaretsiz H.
        do {
            let k = Kurulum(); defer { k.sil() }
            try yedekTestAgaciYaz(eskiAgac, k.kok)
            try yedekTestAgaciYaz(kopya, GeriYukleme.hazirlik(kok: k.kok))
            #expect(throws: YedekHatasi.klasorAdiDolu("Plaatje-geri-yukleme")) {
                try GeriYukleme.hazirla(yedekTestYedegi(yeniAgac), kok: k.kok)
            }
            #expect(klasorIcerigi(GeriYukleme.hazirlik(kok: k.kok)) == kopya)
            #expect(!yedekTestVarMi(GeriYukleme.isaret(kok: k.kok)))
        }
        // Hazırlıktan sonra doğan işaretsiz E: takas başlamaz (güvenlik yedeği bile alınmaz), E kalır.
        do {
            let k = try hazirKurulum(); defer { k.sil() }
            try yedekTestAgaciYaz(kopya, GeriYukleme.eski(kok: k.kok))
            #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t")
                    == .vazgecildi(.klasorAdiDolu("Plaatje-eski")))
            #expect(klasorIcerigi(k.kok) == eskiAgac)
            #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == kopya)
            #expect(!yedekTestVarMi(GeriYukleme.isaret(kok: k.kok)))
            #expect(!yedekTestVarMi(GeriYukleme.hazirlik(kok: k.kok)))
            #expect(!yedekTestVarMi(GeriYukleme.guvenlikKlasoru(kok: k.kok)))
            // Kullanıcı adını değiştirince yükleme yapılabilir.
            try fm.moveItem(at: GeriYukleme.eski(kok: k.kok), to: k.ust.appendingPathComponent("Benim kopyam"))
            try GeriYukleme.hazirla(yedekTestYedegi(yeniAgac), kok: k.kok)
            guard case .yuklendi = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") else {
                Issue.record("yüklenmedi"); return
            }
            #expect(klasorIcerigi(k.kok) == yeniAgac)
            #expect(klasorIcerigi(k.ust.appendingPathComponent("Benim kopyam")) == kopya)
            #expect(temiz(k.kok))
        }
    }

    @Test func eskiSilinemezseIsaretKalir() throws {
        // Takasın e adımında E silinemez: işaret E'yi göstermeyi sürdürür (`eskiSilinecek`), "yüklendi" bir
        // kez söylenir; sonraki açılış E'yi siler, ayar uygulamaz, not göstermez.
        let k = try hazirKurulum(); defer { k.sil() }
        let e = GeriYukleme.eski(kok: k.kok)
        let eSilinmez = DosyaAdimlari { if $0 == .sil(e) { throw YedekTestDiskDolu() } }
        let s = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                            simdi: Date(), takvim: .current, adimlar: eSilinmez)
        guard case .yuklendi = s else { Issue.record("\(String(describing: s))"); return }
        #expect(klasorIcerigi(k.kok) == yeniAgac)
        #expect(klasorIcerigi(e) == eskiAgac)
        #expect(yedekTestIsareti(kok: k.kok)?.asama == .eskiSilinecek)
        #expect(!GeriYukleme.bekleyenVar(kok: k.kok))
        // E yine silinemez: işaret kalır, not yok.
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                            simdi: Date(), takvim: .current, adimlar: eSilinmez) == nil)
        #expect(yedekTestIsareti(kok: k.kok)?.asama == .eskiSilinecek)
        let a = acilisDene(k.kok)
        #expect(a.sonuc == .ac(geriYukleme: nil, kurtarilan: nil))
        #expect(a.ayarlar.isEmpty && a.temizlik == 0)
        #expect(klasorIcerigi(k.kok) == yeniAgac)
        #expect(temiz(k.kok))

        // Durum 3 (alındı var, E duruyor) da E silinemezse işareti `eskiSilinecek` yapar.
        let b = Kurulum(); defer { b.sil() }
        try yedekTestAgaciYaz(yeniAgac, b.kok)
        try yedekTestAgaciYaz(eskiAgac, GeriYukleme.eski(kok: b.kok))
        try eskiyiDamgala(b.kok)
        try yedekTestIsaretiYaz(.takasBitti, kok: b.kok, guvenlikYedegi: "/g/o.plaatje")
        let eb = GeriYukleme.eski(kok: b.kok)
        #expect(GeriYukleme.bekleyeniUygula(kok: b.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                            simdi: Date(), takvim: .current,
                                            adimlar: DosyaAdimlari { if $0 == .sil(eb) { throw YedekTestDiskDolu() } })
                == .yuklendi(guvenlikYedegi: URL(fileURLWithPath: "/g/o.plaatje"), ayarlar: yedekTestAyarlari))
        #expect(yedekTestIsareti(kok: b.kok)?.asama == .eskiSilinecek)
        #expect(GeriYukleme.bekleyeniUygula(kok: b.kok, uygulamaSurumu: "t") == nil)
        #expect(temiz(b.kok))
    }

    @Test func geriTasimaDuserseIsaretEskiyiGosterir() throws {
        // H → K de E → K de düşer: kök yok, veri E'de. İşaret silinmez (E'yi gösterir); güvenlik yedeğine
        // dönülünce işaret `eskiSilinecek` olur, sonraki açılış E'yi siler.
        let k = try hazirKurulum(); defer { k.sil() }
        let h = GeriYukleme.hazirlik(kok: k.kok), e = GeriYukleme.eski(kok: k.kok)
        let tasimaDuser = DosyaAdimlari { adim in
            if case .tasi(let kaynak, _) = adim, kaynak == h || kaynak == e { throw YedekTestDiskDolu() }
        }
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                            simdi: Date(), takvim: .current, adimlar: tasimaDuser)
                == .vazgecildi(.yazilamadi))
        #expect(!yedekTestVarMi(k.kok))
        #expect(klasorIcerigi(e) == eskiAgac)
        #expect(yedekTestIsareti(kok: k.kok)?.asama == .guvenlikAlindi)
        #expect(GeriYukleme.kurtarmaGerekli(kok: k.kok))
        guard case .donuldu = GeriYukleme.guvenlikYedegineDon(kok: k.kok) else { Issue.record("dönülmedi"); return }
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(klasorIcerigi(e) == eskiAgac)
        #expect(yedekTestIsareti(kok: k.kok)?.asama == .eskiSilinecek)
        #expect(!yedekTestVarMi(h))
        #expect(acilisDene(k.kok).sonuc == .ac(geriYukleme: nil, kurtarilan: nil))
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(temiz(k.kok))
    }

    @Test func hazirlaOncekiTakasinEskisiniSiler() throws {
        // Önceki takasın silinemeyen E'si (`eskiSilinecek`) yeni hazırlığı engellemez: işaret onu gösterir.
        let k = try hazirKurulum(); defer { k.sil() }
        let e = GeriYukleme.eski(kok: k.kok)
        _ = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                        simdi: Date(), takvim: .current,
                                        adimlar: DosyaAdimlari { if $0 == .sil(e) { throw YedekTestDiskDolu() } })
        #expect(yedekTestVarMi(e))
        let ikinci = ["metinler/C.json": Data("{}".utf8)]
        try GeriYukleme.hazirla(yedekTestYedegi(ikinci), kok: k.kok)
        #expect(!yedekTestVarMi(e))
        #expect(yedekTestIsareti(kok: k.kok)?.asama == .hazir)
        #expect(klasorIcerigi(GeriYukleme.hazirlik(kok: k.kok)) == ikinci)
    }

    @Test func alindisizIsaretSessizceSilinir() throws {
        let k = Kurulum(); defer { k.sil() }
        try yedekTestAgaciYaz(eskiAgac, k.kok)
        try yedekTestIsaretiYaz(.hazir, kok: k.kok)
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == nil)
        #expect(!yedekTestVarMi(GeriYukleme.isaret(kok: k.kok)))
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(!yedekTestVarMi(GeriYukleme.guvenlikKlasoru(kok: k.kok)))

        // `guvenlikAlindi` da alındı değildir: H ve E yoksa takas olmamıştır.
        try yedekTestIsaretiYaz(.guvenlikAlindi, kok: k.kok, guvenlikYedegi: "/g/x.plaatje")
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == nil)
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(temiz(k.kok))

        // Okunamayan işaret de alındı değildir.
        try Data("{yarım".utf8).write(to: GeriYukleme.isaret(kok: k.kok))
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == nil)
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(temiz(k.kok))
    }

    /// Root'ta (Linux CI kabı) chmod etkisizdir; kök kullanıcıda aynı güvenceyi enjekte edilen hatalarla
    /// `hazirlaDiskDoluHerAdimda` verir.
    @Test(.enabled(if: getuid() != 0, "root'ta chmod etkisiz"))
    func hazirlaHatasiTemizler() throws {
        let k = Kurulum(); defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: k.ust.path)
            k.sil()
        }
        try yedekTestAgaciYaz(eskiAgac, k.kok)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: k.ust.path)
        #expect(throws: YedekHatasi.yazilamadi) {
            try GeriYukleme.hazirla(yedekTestYedegi(yeniAgac), kok: k.kok)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: k.ust.path)
        #expect(!yedekTestVarMi(GeriYukleme.isaret(kok: k.kok)))
        #expect(!yedekTestVarMi(GeriYukleme.hazirlik(kok: k.kok)))
        #expect(klasorIcerigi(k.kok) == eskiAgac)
    }

    @Test func hazirlaOncekiniSiler() throws {
        let k = try hazirKurulum(); defer { k.sil() }
        let ikinci = ["metinler/C.json": Data("{}".utf8)]
        try GeriYukleme.hazirla(yedekTestYedegi(ikinci), kok: k.kok)
        #expect(klasorIcerigi(GeriYukleme.hazirlik(kok: k.kok)) == ikinci)
        #expect(yedekTestIsareti(kok: k.kok)?.ayarlar == YedekAyarlari())
        #expect(klasorIcerigi(k.kok) == eskiAgac)
    }

    @Test func hazirlaDiskDoluHerAdimda() throws {
        // Önce temiz bir hazırlığın yazma adımlarını say.
        var toplam = 0
        do {
            let k = Kurulum(); defer { k.sil() }
            try yedekTestAgaciYaz(eskiAgac, k.kok)
            try GeriYukleme.hazirla(yedekTestYedegi(yeniAgac), kok: k.kok, simdi: Date(),
                                    adimlar: DosyaAdimlari { if $0.yazmaMi { toplam += 1 } })
        }
        #expect(toplam >= yeniAgac.count + 1)
        for n in 0..<toplam {
            let k = Kurulum(); defer { k.sil() }
            try yedekTestAgaciYaz(eskiAgac, k.kok)
            var sayac = 0
            let adimlar = DosyaAdimlari { adim in
                guard adim.yazmaMi else { return }
                defer { sayac += 1 }
                if sayac >= n { throw YedekTestDiskDolu() }
            }
            #expect(throws: YedekHatasi.yazilamadi) {
                try GeriYukleme.hazirla(yedekTestYedegi(yeniAgac), kok: k.kok, simdi: Date(), adimlar: adimlar)
            }
            #expect(!yedekTestVarMi(GeriYukleme.isaret(kok: k.kok)), "adım \(n)")
            #expect(!yedekTestVarMi(GeriYukleme.hazirlik(kok: k.kok)), "adım \(n)")
            #expect(klasorIcerigi(k.kok) == eskiAgac)
            #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == nil)
            #expect(klasorIcerigi(k.kok) == eskiAgac)
        }
    }

    @Test func hazirlaCokerseVeriYerinde() throws {
        var anlar: [URL] = []
        let k = Kurulum(); defer { k.sil(); anlar.forEach { try? FileManager.default.removeItem(at: $0) } }
        try yedekTestAgaciYaz(eskiAgac, k.kok)
        try GeriYukleme.hazirla(yedekTestYedegi(yeniAgac), kok: k.kok, simdi: Date(),
                                adimlar: DosyaAdimlari { _ in anlar.append(anlikKopya(k.ust)) })
        #expect(anlar.count > yeniAgac.count)
        // Son anlık kopya işaret yazılmadan önceki andır: hiçbirinde yükleme başlamaz.
        for an in anlar {
            let kok = an.appendingPathComponent("Plaatje")
            #expect(GeriYukleme.bekleyeniUygula(kok: kok, uygulamaSurumu: "t") == nil)
            #expect(klasorIcerigi(kok) == eskiAgac)
            #expect(temiz(kok))
        }
    }

    @Test func guvenlikYedegiYazilamazsaDokunulmaz() throws {
        let k = try hazirKurulum(); defer { k.sil() }
        try Data("klasör değil".utf8).write(to: GeriYukleme.guvenlikKlasoru(kok: k.kok))
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == .vazgecildi(.yazilamadi))
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(temiz(k.kok))
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == nil)
        #expect(klasorIcerigi(k.kok) == eskiAgac)
    }

    @Test func guvenlikYedegiDogrulanamazsaDokunulmaz() throws {
        // Geri okunan dosya yazılandan farklı (bozuk disk): takas yapılmaz.
        let k = try hazirKurulum(); defer { k.sil() }
        let adimlar = DosyaAdimlari { adim in
            if case let .oku(url) = adim, url.lastPathComponent.hasPrefix("Plaatje-once-") {
                var veri = try Data(contentsOf: url)
                veri[veri.count / 2] ^= 0x01
                try veri.write(to: url)
            }
        }
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                            simdi: Date(), takvim: .current, adimlar: adimlar)
                == .vazgecildi(.yazilamadi))
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(temiz(k.kok))
    }

    @Test func diskDoluHerAdimdaVeriKorunur() throws {
        // Disk dolu: bir yazma adımından sonra bütün yazmalar düşer; taşıma ve silme sürer.
        var toplam = 0
        do {
            let k = try hazirKurulum(); defer { k.sil() }
            _ = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                            simdi: Date(), takvim: .current,
                                            adimlar: DosyaAdimlari { if $0.yazmaMi { toplam += 1 } })
        }
        #expect(toplam >= 4)
        for n in 0...toplam {
            let k = try hazirKurulum(); defer { k.sil() }
            var sayac = 0
            let adimlar = DosyaAdimlari { adim in
                guard adim.yazmaMi else { return }
                defer { sayac += 1 }
                if sayac >= n { throw YedekTestDiskDolu() }
            }
            let s = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                                simdi: Date(), takvim: .current, adimlar: adimlar)
            switch s {
            case .vazgecildi(let h)?:
                #expect(h == .yazilamadi)
                #expect(klasorIcerigi(k.kok) == eskiAgac, "adım \(n)")
            case .yuklendi?:
                #expect(klasorIcerigi(k.kok) == yeniAgac, "adım \(n)")
                #expect(yedekTestGuvenlikAgaclari(kok: k.kok).contains(eskiAgac), "adım \(n)")
            case nil:
                Issue.record("adım \(n): sonuç nil")
            }
            #expect(temiz(k.kok), "adım \(n)")
            #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == nil)
        }
    }

    @Test func tekAdimDuserseVeriKorunur() throws {
        // Her dosya işlemi (yazma, okuma, taşıma, silme) tek başına bir kez düşer.
        var toplam = 0
        do {
            let k = try hazirKurulum(); defer { k.sil() }
            _ = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                            simdi: Date(), takvim: .current,
                                            adimlar: DosyaAdimlari { _ in toplam += 1 })
        }
        #expect(toplam >= 8)
        for n in 0..<toplam {
            let k = try hazirKurulum(); defer { k.sil() }
            var sayac = 0
            let adimlar = DosyaAdimlari { _ in
                defer { sayac += 1 }
                if sayac == n { throw YedekTestDiskDolu() }
            }
            let s = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                                simdi: Date(), takvim: .current, adimlar: adimlar)
            switch s {
            case .vazgecildi?: #expect(klasorIcerigi(k.kok) == eskiAgac, "adım \(n)")
            case .yuklendi?: #expect(klasorIcerigi(k.kok) == yeniAgac, "adım \(n)")
            case nil: Issue.record("adım \(n): sonuç nil")
            }
            // Sonraki açılışlar işi tutarlı bitirir.
            _ = onarimAcilislari(k.kok, yeniAgac)
            let son = klasorIcerigi(k.kok)
            #expect(son == eskiAgac || son == yeniAgac, "adım \(n)")
            if son == yeniAgac { #expect(yedekTestGuvenlikAgaclari(kok: k.kok).contains(eskiAgac), "adım \(n)") }
            #expect(temiz(k.kok), "adım \(n)")
        }
    }

    @Test func herAdimdaCokmeOnarilir() throws {
        // Süreç her dosya işleminden hemen önce ölür; sonraki açılış (o da her adımda ölebilir) onarır.
        var temizlenecek: [URL] = []
        defer { temizlenecek.forEach { try? FileManager.default.removeItem(at: $0) } }
        let k = try hazirKurulum(); temizlenecek.append(k.ust)
        var anlar: [URL] = []
        let ilk = GeriYukleme.bekleyeniUygula(
            kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(), simdi: Date(), takvim: .current,
            adimlar: DosyaAdimlari { _ in anlar.append(anlikKopya(k.ust)) })
        if case .yuklendi = ilk {} else { Issue.record("çökmesiz koşu yüklemedi") }
        anlar.append(anlikKopya(k.ust))
        temizlenecek += anlar
        #expect(anlar.count >= 9)

        for (i, an) in anlar.enumerated() {
            // İkinci düzey: onarım açılışı da her adımda çökebilir.
            var ikinciler: [URL] = []
            let ara = anlikKopya(an); temizlenecek.append(ara)
            _ = GeriYukleme.bekleyeniUygula(
                kok: ara.appendingPathComponent("Plaatje"), uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                simdi: Date(), takvim: .current,
                adimlar: DosyaAdimlari { _ in ikinciler.append(anlikKopya(ara)) })
            temizlenecek += ikinciler
            for (j, ust) in ([an] + ikinciler).enumerated() {
                let kk = ust.appendingPathComponent("Plaatje")
                // Çöken açılış not gösteremedi: "Yedek yüklendi" tam bir kez, onarımda gösterilir.
                // (Son anlık kopya çökmesiz koşunun sonudur: not o koşuda gösterildi.)
                let notSayisi = onarimAcilislari(kk, yeniAgac)
                #expect(notSayisi == (i == anlar.count - 1 ? 0 : 1), "an \(i).\(j)")
                // Yükleme işaretle başladığından her çökmeden sonra tamamlanır.
                #expect(klasorIcerigi(kk) == yeniAgac, "an \(i).\(j)")
                #expect(yedekTestGuvenlikAgaclari(kok: kk).contains(eskiAgac), "an \(i).\(j)")
                #expect(temiz(kk), "an \(i).\(j)")
            }
        }
    }

    @Test func isaretSilinemezseHazirlikKalir() throws {
        // Güvenlik yedeği yazılamaz (vazgeç) ve işaret de silinemez: hazırlık eksiksiz yerinde kalır.
        let k = try hazirKurulum(); defer { k.sil() }
        let m = GeriYukleme.isaret(kok: k.kok), h = GeriYukleme.hazirlik(kok: k.kok)
        let engel = GeriYukleme.guvenlikKlasoru(kok: k.kok)
        try Data("klasör değil".utf8).write(to: engel)
        let isaretSilinmez = DosyaAdimlari { adim in if adim == .sil(m) { throw YedekTestDiskDolu() } }
        let s = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                            simdi: Date(), takvim: .current, adimlar: isaretSilinmez)
        #expect(s == .vazgecildi(.yazilamadi))
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(yedekTestIsareti(kok: k.kok)?.asama == .hazir)
        #expect(klasorIcerigi(h) == yeniAgac)

        // Okunamayan işaret silinemezse de hazırlık kalır.
        let gercek = try Data(contentsOf: m)
        try Data("{yarım".utf8).write(to: m)
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                            simdi: Date(), takvim: .current, adimlar: isaretSilinmez) == nil)
        #expect(klasorIcerigi(h) == yeniAgac)
        try gercek.write(to: m)

        // Engel kalkınca bir sonraki açılış eksiksiz yükler.
        try FileManager.default.removeItem(at: engel)
        guard case .yuklendi = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") else {
            Issue.record("yüklenmedi"); return
        }
        #expect(klasorIcerigi(k.kok) == yeniAgac)
        #expect(temiz(k.kok))
    }

    @Test func isaretSilinemezseHerAdimdaHazirlikTam() throws {
        // İşaret hiç silinemez, ayrıca her işlem tek tek bir kez düşer. Yaşayan işaret ya eksiksiz bir
        // hazırlığı ya da bitmiş bir takası gösterir; yarım veri asla köke taşınmaz.
        var toplam = 0
        do {
            let k = try hazirKurulum(); defer { k.sil() }
            _ = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                            simdi: Date(), takvim: .current,
                                            adimlar: DosyaAdimlari { _ in toplam += 1 })
        }
        for n in 0...toplam {
            let k = try hazirKurulum(); defer { k.sil() }
            let m = GeriYukleme.isaret(kok: k.kok), h = GeriYukleme.hazirlik(kok: k.kok)
            var sayac = 0
            let adimlar = DosyaAdimlari { adim in
                defer { sayac += 1 }
                if adim == .sil(m) || sayac == n { throw YedekTestDiskDolu() }
            }
            let s = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t", simdikiAyarlar: YedekAyarlari(),
                                                simdi: Date(), takvim: .current, adimlar: adimlar)
            let kokAgaci = klasorIcerigi(k.kok)
            #expect(kokAgaci == eskiAgac || kokAgaci == yeniAgac, "adım \(n)")
            if case .yuklendi? = s { #expect(kokAgaci == yeniAgac, "adım \(n)") }
            if yedekTestVarMi(m) {
                if yedekTestVarMi(h) { #expect(klasorIcerigi(h) == yeniAgac, "adım \(n)") }
                else { #expect(kokAgaci == yeniAgac, "adım \(n)") }
            }
            // Hata geçince sonraki açılışlar işi tutarlı bitirir.
            _ = onarimAcilislari(k.kok, yeniAgac)
            let son = klasorIcerigi(k.kok)
            #expect(son == eskiAgac || son == yeniAgac, "adım \(n)")
            if son == yeniAgac { #expect(yedekTestGuvenlikAgaclari(kok: k.kok).contains(eskiAgac), "adım \(n)") }
            #expect(temiz(k.kok), "adım \(n)")
        }
    }

    @Test func hazirlaIsaretSilinemezseOncekiKalir() throws {
        // Önceki hazırlık beklerken yeni `hazirla` eski işareti silemez: eski işaret de klasörü de bozulmaz.
        let k = try hazirKurulum(); defer { k.sil() }
        let m = GeriYukleme.isaret(kok: k.kok)
        #expect(throws: YedekHatasi.yazilamadi) {
            try GeriYukleme.hazirla(yedekTestYedegi(["metinler/C.json": Data("{}".utf8)]), kok: k.kok,
                                    simdi: Date(), adimlar: DosyaAdimlari { if $0 == .yaz(m) { throw YedekTestDiskDolu() } })
        }
        #expect(yedekTestIsareti(kok: k.kok)?.asama == .hazir)
        #expect(klasorIcerigi(GeriYukleme.hazirlik(kok: k.kok)) == yeniAgac)
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t")
                == .yuklendi(guvenlikYedegi: GeriYukleme.sonGuvenlikYedegi(kok: k.kok), ayarlar: yedekTestAyarlari))
        #expect(klasorIcerigi(k.kok) == yeniAgac)
    }

    @Test func eksikHazirlikTakasEdilmez() throws {
        let fm = FileManager.default
        let bozmalar: [(String, (URL) throws -> Void)] = [
            ("eksik dosya", { try fm.removeItem(at: $0.appendingPathComponent("metinler/B.json")) }),
            ("boş klasör", { h in
                for ad in try fm.contentsOfDirectory(atPath: h.path) { try fm.removeItem(at: h.appendingPathComponent(ad)) }
            }),
            ("değişmiş içerik", { try Data(#"[{"id":"BOOM"},{"id":"kat"}]"#.utf8).write(to: $0.appendingPathComponent("kelimeler.json")) }),
            ("fazla dosya", { try Data("x".utf8).write(to: $0.appendingPathComponent("fazla.json")) }),
        ]
        for (ad, boz) in bozmalar {
            for asama in [GeriYukleme.Isaret.Asama.hazir, .guvenlikAlindi] {
                let k = try hazirKurulum(); defer { k.sil() }
                if asama == .guvenlikAlindi { try yedekTestIsaretiYaz(.guvenlikAlindi, kok: k.kok, guvenlikYedegi: "/g/x") }
                try boz(GeriYukleme.hazirlik(kok: k.kok))
                // Neden disk değil, hazırlık (N5): not "Diskte yer…" demez.
                #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == .vazgecildi(.hazirlikTutmuyor),
                        "\(ad)")
                #expect(klasorIcerigi(k.kok) == eskiAgac, "\(ad)")
                #expect(temiz(k.kok), "\(ad)")
                #expect(!yedekTestVarMi(GeriYukleme.guvenlikKlasoru(kok: k.kok)), "\(ad): güvenlik yedeği gereksiz")
            }
        }
        // Özetsiz işaret (doğrulanamaz hazırlık) da takas edilmez.
        let k = try hazirKurulum(); defer { k.sil() }
        let ozetsiz = GeriYukleme.Isaret(asama: .hazir, tarih: Date(), ayarlar: YedekAyarlari())
        try YedekBicimi.kodlayici().encode(ozetsiz).write(to: GeriYukleme.isaret(kok: k.kok))
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == .vazgecildi(.hazirlikTutmuyor))
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(temiz(k.kok))
    }

    @Test func kurtarmaGerekli() throws {
        // İlk açılış: kök de iz de yok.
        let bos = Kurulum(); defer { bos.sil() }
        #expect(!GeriYukleme.kurtarmaGerekli(kok: bos.kok))
        #expect(GeriYukleme.sonGuvenlikYedegi(kok: bos.kok) == nil)

        // Kök varsa hiçbir iz kurtarma istemez.
        let k = try hazirKurulum(); defer { k.sil() }
        #expect(!GeriYukleme.kurtarmaGerekli(kok: k.kok))

        // Kök yok + işaret/hazırlık (eski süreç beklenemedi, takas atlandı).
        let fm = FileManager.default
        try fm.moveItem(at: k.kok, to: k.ust.appendingPathComponent("baska-yer"))
        #expect(GeriYukleme.kurtarmaGerekli(kok: k.kok))
        try fm.removeItem(at: GeriYukleme.isaret(kok: k.kok))
        #expect(GeriYukleme.kurtarmaGerekli(kok: k.kok))
        try fm.removeItem(at: GeriYukleme.hazirlik(kok: k.kok))
        #expect(!GeriYukleme.kurtarmaGerekli(kok: k.kok))
        // Kök yok + eski klasör.
        try yedekTestAgaciYaz(eskiAgac, GeriYukleme.eski(kok: k.kok))
        #expect(GeriYukleme.kurtarmaGerekli(kok: k.kok))
        try fm.removeItem(at: GeriYukleme.eski(kok: k.kok))
        // Kök yok + yalnız güvenlik yedeği; en yenisi ad sırasıyla, aynı saniyede `-n` büyük olan.
        let g = GeriYukleme.guvenlikKlasoru(kok: k.kok)
        try fm.createDirectory(at: g, withIntermediateDirectories: true)
        for ad in ["Plaatje-once-2026-11-30-005320.plaatje", "Plaatje-once-2026-11-30-005320-2.plaatje",
                   "Plaatje-once-2026-11-30-005320-10.plaatje", "Plaatje-once-2026-01-02-000000.plaatje",
                   "Plaatje-yedek-2027-01-01.plaatje", "notlar.txt"] {
            try Data().write(to: g.appendingPathComponent(ad))
        }
        // R3-42: yalnız güvenlik yedekleri bir yükleme sürdüğünü göstermez (kullanıcı kitaplığı silmiş olabilir).
        #expect(!GeriYukleme.kurtarmaGerekli(kok: k.kok))
        #expect(GeriYukleme.sonGuvenlikYedegi(kok: k.kok)?.lastPathComponent
                == "Plaatje-once-2026-11-30-005320-10.plaatje")
    }

    @Test func eskiSurecYasarkenBeklenir() {
        var kalan = 3, uyuma = 0
        var araliklar: [Duration] = []
        let cikti = GeriYukleme.eskiSureciBekle(
            pid: 4242, yasiyor: { pid in #expect(pid == 4242); defer { kalan -= 1 }; return kalan > 0 },
            uyu: { araliklar.append($0); uyuma += 1 })
        #expect(cikti == true)
        #expect(uyuma == 3)
        #expect(araliklar.allSatisfy { $0 == .milliseconds(100) })

        var soru = 0
        uyuma = 0
        let yasiyor = GeriYukleme.eskiSureciBekle(
            pid: 1, yasiyor: { _ in soru += 1; return true }, uyu: { _ in uyuma += 1 }, enFazla: .milliseconds(300))
        #expect(yasiyor == false)
        #expect(uyuma == 3)
        #expect(soru == 4)

        // Hiç yaşamıyorsa hiç beklenmez.
        uyuma = 0
        #expect(GeriYukleme.eskiSureciBekle(pid: 1, yasiyor: { _ in false }, uyu: { _ in uyuma += 1 }))
        #expect(uyuma == 0)
    }

    @Test func bekleyenYoksaNil() throws {
        let k = Kurulum(); defer { k.sil() }
        try yedekTestAgaciYaz(eskiAgac, k.kok)
        let ustOnce = try FileManager.default.contentsOfDirectory(atPath: k.ust.path).sorted()
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == nil)
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(try FileManager.default.contentsOfDirectory(atPath: k.ust.path).sorted() == ustOnce)
        // Kök hiç yoksa da.
        let bos = Kurulum(); defer { bos.sil() }
        #expect(GeriYukleme.bekleyeniUygula(kok: bos.kok, uygulamaSurumu: "t") == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: bos.ust.path).isEmpty)
    }

    // MARK: Güvenlik yedeğine dönüş (R3-39)

    @Test func bekleyenVar() throws {
        let k = try hazirKurulum(); defer { k.sil() }
        #expect(GeriYukleme.bekleyenVar(kok: k.kok))
        try yedekTestIsaretiYaz(.guvenlikAlindi, kok: k.kok, guvenlikYedegi: "/g/x")
        #expect(GeriYukleme.bekleyenVar(kok: k.kok))
        // Takası bitmiş ya da yalnız temizlik bekleyen işaret bekleyen yükleme değildir.
        for asama in [GeriYukleme.Isaret.Asama.takasBitti, .eskiSilinecek] {
            try yedekTestIsaretiYaz(asama, kok: k.kok, guvenlikYedegi: "/g/x")
            #expect(!GeriYukleme.bekleyenVar(kok: k.kok), "\(asama)")
        }
        try yedekTestIsaretiYaz(.hazir, kok: k.kok)
        _ = GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t")
        #expect(!GeriYukleme.bekleyenVar(kok: k.kok))
    }

    @Test func kurtarmaGerekmezseNil() throws {
        // İlk açılış (iz yok) ve kök yerindeyken hiçbir şeye dokunulmaz.
        let bos = Kurulum(); defer { bos.sil() }
        #expect(GeriYukleme.guvenlikYedegineDon(kok: bos.kok) == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: bos.ust.path).isEmpty)
        let k = try hazirKurulum(); defer { k.sil() }
        try guvenlikYedegiKoy(yeniAgac, kok: k.kok, ad: guvenlikAdi1)
        #expect(GeriYukleme.guvenlikYedegineDon(kok: k.kok) == nil)
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(yedekTestIsareti(kok: k.kok)?.asama == .hazir)
    }

    @Test func isaretinGuvenlikYedegineDonulur() throws {
        // Çifte hata: K → E oldu, H → K ve E → K düştü; işaret `guvenlikAlindi` ve kendi yedeğini gösteriyor.
        // Daha yeni bir güvenlik yedeği olsa da işaretinki seçilir (N2, N3). E'ye dokunulmaz.
        let k = try hazirKurulum(); defer { k.sil() }
        let g1 = try guvenlikYedegiKoy(eskiAgac, kok: k.kok, ad: guvenlikAdi1)
        try guvenlikYedegiKoy(yeniAgac, kok: k.kok, ad: guvenlikAdi2)
        try yedekTestIsaretiYaz(.guvenlikAlindi, kok: k.kok, guvenlikYedegi: g1.path)
        try FileManager.default.moveItem(at: k.kok, to: GeriYukleme.eski(kok: k.kok))
        try eskiyiDamgala(k.kok)
        #expect(GeriYukleme.kurtarmaGerekli(kok: k.kok))

        #expect(GeriYukleme.guvenlikYedegineDon(kok: k.kok) == .donuldu(guvenlikYedegi: g1))
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        // Bekleyen yükleme kalmaz (yanlış "yüklendi" yok); eski klasör yerinde ve işaret onu göstermeyi
        // sürdürür (I2: işaret E'den önce silinmez).
        #expect(yedekTestIsareti(kok: k.kok)?.asama == .eskiSilinecek)
        #expect(!GeriYukleme.bekleyenVar(kok: k.kok))
        #expect(!yedekTestVarMi(GeriYukleme.hazirlik(kok: k.kok)))
        #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == eskiAgac)
        #expect(!yedekTestVarMi(GeriYukleme.kurtarmaKlasoru(kok: k.kok)))
        #expect(yedekTestGuvenlikAgaclari(kok: k.kok).count == 2)
        #expect(!GeriYukleme.kurtarmaGerekli(kok: k.kok))
        // Sonraki açılış hiçbir şey yüklemez; kök güvenlik yedeğindeki gibi kalır, E (güvenlik yedeğinde) gider.
        #expect(GeriYukleme.bekleyeniUygula(kok: k.kok, uygulamaSurumu: "t") == nil)
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(temiz(k.kok))
    }

    @Test func isaretYoksaEnYeniGuvenlikYedegineDonulur() throws {
        let k = Kurulum(); defer { k.sil() }
        try guvenlikYedegiKoy(yeniAgac, kok: k.kok, ad: guvenlikAdi1)
        let g2 = try guvenlikYedegiKoy(eskiAgac, kok: k.kok, ad: guvenlikAdi2)
        try yedekTestAgaciYaz(eskiAgac, GeriYukleme.eski(kok: k.kok))
        #expect(GeriYukleme.guvenlikYedegineDon(kok: k.kok) == .donuldu(guvenlikYedegi: g2))
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == eskiAgac)

        // Okunamayan işaret (alındı değil) de en yeniye düşer ve silinir.
        let b = Kurulum(); defer { b.sil() }
        let son = try guvenlikYedegiKoy(yeniAgac, kok: b.kok, ad: guvenlikAdi2)
        try Data("{bozuk".utf8).write(to: GeriYukleme.isaret(kok: b.kok))
        #expect(GeriYukleme.guvenlikYedegineDon(kok: b.kok) == .donuldu(guvenlikYedegi: son))
        #expect(klasorIcerigi(b.kok) == yeniAgac)
        #expect(!yedekTestVarMi(GeriYukleme.isaret(kok: b.kok)))
    }

    @Test func dogrulanamayanYedegeDonulmez() throws {
        // Her durumda: kök kurulmaz, iz silinmez, daha eski (doğru) yedeğe sessizce düşülmez.
        func izler(_ kok: URL) -> [String: [String: Data]] {
            ["H": klasorIcerigi(GeriYukleme.hazirlik(kok: kok)), "E": klasorIcerigi(GeriYukleme.eski(kok: kok)),
             "G": klasorIcerigi(GeriYukleme.guvenlikKlasoru(kok: kok))]
        }
        func dene(_ ad: String, _ kur: (Kurulum) throws -> Void, _ beklenen: GeriYukleme.KurtarmaHatasi) throws {
            let k = try hazirKurulum(); defer { k.sil() }
            try FileManager.default.moveItem(at: k.kok, to: GeriYukleme.eski(kok: k.kok))
            try kur(k)
            let once = izler(k.kok)
            let isaretOnce = try? Data(contentsOf: GeriYukleme.isaret(kok: k.kok))
            #expect(GeriYukleme.guvenlikYedegineDon(kok: k.kok) == .donulemedi(beklenen), "\(ad)")
            #expect(!yedekTestVarMi(k.kok), "\(ad): kök kurulmamalı")
            #expect(izler(k.kok) == once, "\(ad)")
            #expect((try? Data(contentsOf: GeriYukleme.isaret(kok: k.kok))) == isaretOnce, "\(ad)")
            #expect(!yedekTestVarMi(GeriYukleme.kurtarmaKlasoru(kok: k.kok)), "\(ad)")
            #expect(GeriYukleme.kurtarmaGerekli(kok: k.kok), "\(ad)")
        }
        // İşaretin yedeği kırpılmış; daha eski doğru bir yedek var.
        try dene("işaretinki kırpık", { k in
            try guvenlikYedegiKoy(eskiAgac, kok: k.kok, ad: guvenlikAdi1)
            let g = try guvenlikYedegiKoy(eskiAgac, kok: k.kok, ad: guvenlikAdi2)
            let veri = try Data(contentsOf: g)
            try veri.prefix(veri.count / 2).write(to: g)
            try yedekTestIsaretiYaz(.guvenlikAlindi, kok: k.kok, guvenlikYedegi: g.path)
        }, .dogrulanamadi)
        // İşaretin gösterdiği dosya yok.
        try dene("işaretinki yok", { k in
            try guvenlikYedegiKoy(eskiAgac, kok: k.kok, ad: guvenlikAdi1)
            let yok = GeriYukleme.guvenlikKlasoru(kok: k.kok).appendingPathComponent(guvenlikAdi2).path
            try yedekTestIsaretiYaz(.guvenlikAlindi, kok: k.kok, guvenlikYedegi: yok)
        }, .dogrulanamadi)
        // İşaretsiz: en yenisinin içindeki bir dosya değişmiş; eskisi doğru.
        try dene("en yenisi kurcalanmış", { k in
            try FileManager.default.removeItem(at: GeriYukleme.isaret(kok: k.kok))
            try guvenlikYedegiKoy(eskiAgac, kok: k.kok, ad: guvenlikAdi1)
            var y = yedekTestYedegi(eskiAgac)
            y.dosyalar[0].veri = Data("başka".utf8)
            let g = GeriYukleme.guvenlikKlasoru(kok: k.kok).appendingPathComponent(guvenlikAdi2)
            try YedekBicimi.kodla(y).write(to: g)
        }, .dogrulanamadi)
        // Hiç güvenlik yedeği yok (yalnız E, H ve `hazir` işaret).
        try dene("yedek yok", { _ in }, .yedekYok)
    }

    @Test func donusYazilamazsaIzlereDokunulmaz() throws {
        // Her yazma, okuma ve taşıma adımı sırayla bir kez düşer; geri okunan bayt da bir kez kurcalanır.
        func kur() throws -> (Kurulum, URL) {
            let k = try hazirKurulum()
            let g = try guvenlikYedegiKoy(eskiAgac, kok: k.kok, ad: guvenlikAdi1)
            try yedekTestIsaretiYaz(.guvenlikAlindi, kok: k.kok, guvenlikYedegi: g.path)
            try FileManager.default.moveItem(at: k.kok, to: GeriYukleme.eski(kok: k.kok))
            try eskiyiDamgala(k.kok)
            return (k, g)
        }
        var adimlar: [DosyaAdimlari.Adim] = []
        do {
            let (k, g) = try kur(); defer { k.sil() }
            #expect(GeriYukleme.guvenlikYedegineDon(kok: k.kok, adimlar: DosyaAdimlari { adimlar.append($0) })
                    == .donuldu(guvenlikYedegi: g))
        }
        // Kök kurulana dek olan adımlar (son ikisi işaret ve hazırlık silme).
        guard let tasima = adimlar.firstIndex(where: { if case .tasi = $0 { true } else { false } }) else {
            Issue.record("taşıma adımı yok"); return
        }
        #expect(tasima > 4)
        for n in 0...tasima {
            // (Kaydedilen adımlar başka bir geçici klasörde: güvenlik yedeğinin okuması adıyla tanınır.)
            let yedekOkumasi: Bool = {
                if case let .oku(url) = adimlar[n] { return url.lastPathComponent == guvenlikAdi1 }
                return false
            }()
            let okumaMi: Bool = { if case .oku = adimlar[n] { true } else { false } }()
            // Kurcalama yalnız köke yazılan dosyaların geri okumasında.
            for kurcala in [false, true] where !kurcala || (okumaMi && !yedekOkumasi) {
                let (k, g) = try kur(); defer { k.sil() }
                let isaretOnce = try Data(contentsOf: GeriYukleme.isaret(kok: k.kok))
                var sayac = 0
                let a = DosyaAdimlari { adim in
                    defer { sayac += 1 }
                    guard sayac == n else { return }
                    if kurcala, case let .oku(url) = adim {
                        var veri = try Data(contentsOf: url)
                        veri.append(0x20)
                        try veri.write(to: url)
                    } else {
                        throw YedekTestDiskDolu()
                    }
                }
                let s = GeriYukleme.guvenlikYedegineDon(kok: k.kok, adimlar: a)
                let ad = "adım \(n) \(adimlar[n]) kurcala \(kurcala)"
                // Güvenlik yedeğinin kendi okuması düşerse doğrulanamadı; öbürlerinde yazılamadı.
                #expect(s == .donulemedi(yedekOkumasi ? .dogrulanamadi : .yazilamadi), "\(ad)")
                #expect(!yedekTestVarMi(k.kok), "\(ad)")
                #expect(!yedekTestVarMi(GeriYukleme.kurtarmaKlasoru(kok: k.kok)), "\(ad)")
                #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == eskiAgac, "\(ad)")
                #expect(klasorIcerigi(GeriYukleme.hazirlik(kok: k.kok)) == yeniAgac, "\(ad)")
                #expect(try Data(contentsOf: GeriYukleme.isaret(kok: k.kok)) == isaretOnce, "\(ad)")
                // Engel kalkınca bir sonraki deneme döner.
                #expect(GeriYukleme.guvenlikYedegineDon(kok: k.kok) == .donuldu(guvenlikYedegi: g), "\(ad)")
                #expect(klasorIcerigi(k.kok) == eskiAgac, "\(ad)")
            }
        }
        // İşaret ya da hazırlık silinemezse de kök kurulmuş sayılır (iz bir sonraki açılışta çözülür).
        for n in (tasima + 1)..<adimlar.count {
            let (k, g) = try kur(); defer { k.sil() }
            var sayac = 0
            let a = DosyaAdimlari { _ in defer { sayac += 1 }; if sayac == n { throw YedekTestDiskDolu() } }
            #expect(GeriYukleme.guvenlikYedegineDon(kok: k.kok, adimlar: a) == .donuldu(guvenlikYedegi: g))
            #expect(klasorIcerigi(k.kok) == eskiAgac)
            #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == eskiAgac)
        }
    }

    @Test func yalnizGuvenlikYedegiKitapligiGeriGetirmez() throws {
        // R3-42: kitaplığını silen kullanıcıya eski bir güvenlik yedeği kendiliğinden geri konmaz.
        let k = Kurulum(); defer { k.sil() }
        try guvenlikYedegiKoy(eskiAgac, kok: k.kok, ad: guvenlikAdi2)
        #expect(GeriYukleme.guvenlikYedegineDon(kok: k.kok) == nil)
        #expect(!yedekTestVarMi(k.kok))
        #expect(acilisDene(k.kok).sonuc == .ac(geriYukleme: nil, kurtarilan: nil))
        #expect(!yedekTestVarMi(k.kok))
    }

    // MARK: Açılış kararı (R3-41)

    @Test func eskiSurecYasarkenBekleyenYuklemeAcilmaz() throws {
        let k = try hazirKurulum(); defer { k.sil() }
        let isaretOnce = try Data(contentsOf: GeriYukleme.isaret(kok: k.kok))
        let a = acilisDene(k.kok, pid: 4242, yasiyor: true)
        #expect(a.sonuc == .eskiSurecBekleniyor)
        #expect(a.ayarlar.isEmpty && a.temizlik == 0)
        // Hiçbir şeye dokunulmaz: kök, işaret ve hazırlık yerinde; güvenlik yedeği alınmaz.
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        #expect(try Data(contentsOf: GeriYukleme.isaret(kok: k.kok)) == isaretOnce)
        #expect(klasorIcerigi(GeriYukleme.hazirlik(kok: k.kok)) == yeniAgac)
        #expect(!yedekTestVarMi(GeriYukleme.guvenlikKlasoru(kok: k.kok)))

        // Yeniden dene: süreç bu kez çıktı → takas, ayarlar ve önbellek.
        let b = acilisDene(k.kok, pid: 4242, yasiyor: false)
        #expect(b.sonuc == .ac(geriYukleme: .yuklendi(guvenlikYedegi: GeriYukleme.sonGuvenlikYedegi(kok: k.kok),
                                                      ayarlar: yedekTestAyarlari), kurtarilan: nil))
        #expect(b.ayarlar == [yedekTestAyarlari])
        #expect(b.temizlik == 1)
        #expect(klasorIcerigi(k.kok) == yeniAgac)
    }

    @Test func eskiSurecYasarkenBekleyenYoksaKitaplikAcilir() throws {
        let k = Kurulum(); defer { k.sil() }
        try yedekTestAgaciYaz(eskiAgac, k.kok)
        let a = acilisDene(k.kok, pid: 4242, yasiyor: true)
        #expect(a.sonuc == .ac(geriYukleme: nil, kurtarilan: nil))
        #expect(a.ayarlar.isEmpty && a.temizlik == 0)
        #expect(klasorIcerigi(k.kok) == eskiAgac)
    }

    @Test func yuklemedenVazgecilir() throws {
        let k = try hazirKurulum(); defer { k.sil() }
        #expect(GeriYukleme.bekleyeniBirak(kok: k.kok))
        #expect(temiz(k.kok))
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        let a = acilisDene(k.kok)
        #expect(a.sonuc == .ac(geriYukleme: nil, kurtarilan: nil))
        #expect(a.ayarlar.isEmpty && a.temizlik == 0)
        #expect(klasorIcerigi(k.kok) == eskiAgac)
        // Bekleyen yoksa da `true` (yapılacak bir şey yok).
        #expect(GeriYukleme.bekleyeniBirak(kok: k.kok))
    }

    @Test func yuklemedenVazgecIsaretSilinemezseHazirlikKalir() throws {
        let k = try hazirKurulum(); defer { k.sil() }
        let m = GeriYukleme.isaret(kok: k.kok)
        let a = DosyaAdimlari { if case .sil(let url) = $0, url == m { throw YedekTestDiskDolu() } }
        #expect(!GeriYukleme.bekleyeniBirak(kok: k.kok, adimlar: a))
        #expect(yedekTestIsareti(kok: k.kok)?.asama == .hazir)
        #expect(klasorIcerigi(GeriYukleme.hazirlik(kok: k.kok)) == yeniAgac)
        #expect(klasorIcerigi(k.kok) == eskiAgac)
    }

    @Test func acilistaGuvenlikYedegineDonulur() throws {
        // Çifte hata: K → E olmuş, E → K geri taşıması düşüyor; işaret güvenlik yedeğini gösteriyor.
        func kur() throws -> (Kurulum, URL) {
            let k = try hazirKurulum()
            let g = try guvenlikYedegiKoy(eskiAgac, kok: k.kok, ad: guvenlikAdi1)
            try yedekTestIsaretiYaz(.guvenlikAlindi, kok: k.kok, guvenlikYedegi: g.path)
            try FileManager.default.moveItem(at: k.kok, to: GeriYukleme.eski(kok: k.kok))
            try eskiyiDamgala(k.kok)
            return (k, g)
        }
        func eskidenTasimaDuser(_ k: Kurulum) -> DosyaAdimlari {
            let e = GeriYukleme.eski(kok: k.kok)
            return DosyaAdimlari { if case .tasi(let kaynak, _) = $0, kaynak == e { throw YedekTestDiskDolu() } }
        }
        do {
            let (k, g) = try kur(); defer { k.sil() }
            let a = acilisDene(k.kok, adimlar: eskidenTasimaDuser(k))
            #expect(a.sonuc == .ac(geriYukleme: .vazgecildi(.yazilamadi), kurtarilan: g))
            #expect(a.ayarlar.isEmpty)
            #expect(a.temizlik == 1)
            #expect(klasorIcerigi(k.kok) == eskiAgac)
            #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == eskiAgac)
        }
        do {
            // Güvenlik yedeği doğrulanamıyor: Depo açılmaz (kök kurulmaz).
            let (k, g) = try kur(); defer { k.sil() }
            try Data("bozuk".utf8).write(to: g)
            let a = acilisDene(k.kok, adimlar: eskidenTasimaDuser(k))
            #expect(a.sonuc == .kurtarilamadi(.dogrulanamadi))
            #expect(a.ayarlar.isEmpty && a.temizlik == 0)
            #expect(!yedekTestVarMi(k.kok))
            #expect(klasorIcerigi(GeriYukleme.eski(kok: k.kok)) == eskiAgac)
        }
    }
}
