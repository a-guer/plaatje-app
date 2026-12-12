import Foundation

/// `ogrenme.json`: `{"surum":1,"kayitlar":[OgrenmeKaydi]}` (K10). Tanınmayan kayıt girdisi
/// atlanır; `kayitlar` dizi değilse dosyanın biçimi yanlıştır.
struct OgrenmeDosyasi: Codable {
    static let surum = 1

    var surum: Int
    var kayitlar: [OgrenmeKaydi]
    /// Çözerken bir şey düştü: atlanan girdi ya da tekrar, tanınmayan alan. Dosya yeniden
    /// yazılınca bunlar kaybolur; yükleme önce kopyasını alır.
    var kayipli = false

    init(kayitlar: [OgrenmeKaydi]) {
        self.surum = Self.surum
        self.kayitlar = kayitlar
    }

    private enum CodingKeys: String, CodingKey, CaseIterable { case surum, kayitlar }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        surum = try c.decodeIfPresent(Int.self, forKey: .surum) ?? Self.surum
        var dizi = try c.nestedUnkeyedContainer(forKey: .kayitlar)
        let ust = try decoder.container(keyedBy: SerbestAnahtar.self)
        kayipli = !Self.taniniyor(ust, Set(CodingKeys.allCases.map(\.stringValue)))
        kayitlar = []
        while !dizi.isAtEnd {
            let girdi = try dizi.superDecoder()
            guard let kayit = try? OgrenmeKaydi(from: girdi) else {
                kayipli = true
                continue
            }
            kayitlar.append(kayit)
            if let ham = try? girdi.container(keyedBy: SerbestAnahtar.self) {
                let gecmis = try? ham.nestedUnkeyedContainer(forKey: SerbestAnahtar(stringValue: "gecmis"))
                if !Self.taniniyor(ham, OgrenmeKaydi.alanAdlari)
                    || (gecmis != nil && gecmis?.count != kayit.gecmis.count) {
                    kayipli = true
                }
            }
        }
    }

    private static func taniniyor(_ c: KeyedDecodingContainer<SerbestAnahtar>, _ adlar: Set<String>) -> Bool {
        Set(c.allKeys.map(\.stringValue)).isSubset(of: adlar)
    }
}

/// Yalnız sürüm alanı: biçimi bilinmeyen yeni bir dosya da önce sürümüyle tanınır.
private struct SurumBasligi: Decodable { var surum: Int? }

/// `aksam.json`: o günün lamba seçimi ve yakılanlar (K6).
struct AksamOzeti: Codable, Equatable, Sendable {
    var gun: String
    var secilenler: [KelimeAnahtari]
    var yakilanlar: [KelimeAnahtari]
}

public enum OgrenmeDefteriHatasi: Error, Equatable, Sendable {
    /// `yukle` bitmeden ya da başarısız olduktan sonra değiştirme denendi; hiçbir şey yazılmadı.
    case yuklenmedi
    /// `ogrenme.json` bu sürümün tanımadığı yeni bir biçimde (`surum`). Kopyası alınır, dosyaya
    /// dokunulmaz ve defter yüklenmez (salt okunur yükleme yerine: yarım anlaşılan veriyle
    /// ekran göstermektense öğrenme kapalı kalır).
    case yeniSurum(Int)
}

/// `OgrenmeDefteri.ac()`'ın sonucu.
public struct DefterAcilisi: Sendable {
    /// Arayüzün göstereceği kelimeler (`kelimeler.json` okunamadıysa boş).
    public let kelimeler: [KelimeAnahtari: KelimeKaydi]
    /// Defter yüklendi: sinyaller yazılır, tarama durumu güvenilir.
    public let acik: Bool
    /// Açılamadıysa günlüğe yazılacak kısa neden.
    public let hata: String?
}

/// Defterin bellekteki bütün verisi; `degistir` bunun kopyası üzerinde çalışır.
struct DefterVerisi: Equatable, Sendable {
    var kayitlar: [KelimeAnahtari: OgrenmeKaydi] = [:]
    var tarama: TaramaSonucu?
    var aksam: AksamOzeti?
}

/// Öğrenme verisinin tek sahibi.
/// - Yükleme kapısı: `yukle` başarıyla bitmeden hiçbir değişiklik yazılmaz (`yuklenmedi`).
/// - Değişiklikler sıralıdır: `yukle` ve her `degistir` bir FIFO kilidi altında, aktörün askıya
///   alınma noktalarına rağmen birbirine karışmadan çalışır (kayıp güncelleme yok).
/// - Dosya başına tek atomik yazma; önce `ogrenme.json` (geçmiş), sonra özet (`aksam.json` /
///   `tarama.json`) (R2-19). Yazma hatası fırlatılır; bellek her an diskte yazılmış olanı yansıtır.
public actor OgrenmeDefteri {
    let depo: Depo
    let saat: @Sendable () -> Date
    let takvim: Calendar

    private(set) var veri = DefterVerisi()
    private(set) var yuklendi = false

    private var mesgul = false
    private var bekleyenler: [CheckedContinuation<Void, Never>] = []

    public init(depo: Depo, saat: @escaping @Sendable () -> Date = Date.init, takvim: Calendar = .current) {
        self.depo = depo
        self.saat = saat
        self.takvim = takvim
    }

    // MARK: Sıra

    private func kilitAl() async {
        guard mesgul else {
            mesgul = true
            return
        }
        await withCheckedContinuation { bekleyenler.append($0) }
    }

    private func kilitBirak() {
        if bekleyenler.isEmpty { mesgul = false } else { bekleyenler.removeFirst().resume() }
    }

    /// Bütün değişikliklerin tek kapısı (Görev 5–7 yöntemleri bundan geçer). Kilit altında
    /// verinin kopyasını `govde` ile değiştirir, değişen dosyaları R2-19 sırasıyla yazar ve her
    /// dosyayı yazıldıktan sonra belleğe işler. `aksam`/`tarama`'nın `nil` yapılması yazılmaz.
    @discardableResult
    func degistir<T>(_ govde: (inout DefterVerisi) throws -> T) async throws -> T {
        await kilitAl()
        defer { kilitBirak() }
        guard yuklendi else { throw OgrenmeDefteriHatasi.yuklenmedi }
        var yeni = veri
        let sonuc = try govde(&yeni)
        if yeni.kayitlar != veri.kayitlar {
            try await ogrenmeYaz(yeni.kayitlar)
            veri.kayitlar = yeni.kayitlar
        }
        if yeni.aksam != veri.aksam, let aksam = yeni.aksam {
            try await yaz(aksam, .aksam)
            veri.aksam = aksam
        }
        if yeni.tarama != veri.tarama, let tarama = yeni.tarama {
            try await yaz(tarama, .tarama)
            veri.tarama = tarama
        }
        return sonuc
    }

    // MARK: Yükleme ve geçiş

    /// Üç dosyayı okur.
    /// - Geçersiz JSON ya da biçimi yanlış dosya `.bozuk-<zaman>` olarak kenara alınır (R2-25) ve
    ///   boş başlanır; `ogrenme.json` için boş başlamak `kelimeler` üzerinden Plan 1 geçişi (K10)
    ///   demektir ve sonuç hemen yazılır.
    /// - `ogrenme.json`'da bir şey atlandıysa önce kopyası alınır (sonraki yazma onları siler).
    /// - Daha yeni sürümlü `ogrenme.json`: kopyası alınır, `yeniSurum` fırlatılır, dosyaya dokunulmaz.
    /// - Var olup okunamayan dosya fırlatır: üstüne hiçbir şey yazılmaz.
    /// Başarısız yükleme defteri kapatır (`yuklenmedi`); `kelimeler.json`'a dokunulmaz.
    public func yukle(kelimeler: [KelimeAnahtari: KelimeKaydi]) async throws {
        await kilitAl()
        defer { kilitBirak() }
        yuklendi = false

        let okunan = try await ogrenmeOku()
        let tarama = try await oku(TaramaSonucu.self, .tarama)
        var aksam = try await oku(AksamOzeti.self, .aksam)

        let kayitlar: [KelimeAnahtari: OgrenmeKaydi]
        if let okunan {
            kayitlar = Dictionary(okunan.kayitlar.map { ($0.anahtar, $0) }, uniquingKeysWith: { _, son in son })
        } else {
            kayitlar = Self.gecis(kelimeler, takvim: takvim)
            try await ogrenmeYaz(kayitlar)
        }
        if let a = aksam { aksam = Self.onar(a, kayitlar: kayitlar, takvim: takvim) }

        veri = DefterVerisi(kayitlar: kayitlar, tarama: tarama, aksam: aksam)
        yuklendi = true
    }

    /// Uygulama açılışı: `kelimeler.json`'u fırlatan okumayla okur, sonra `yukle`. Kelimeler
    /// okunamazsa defter hiç yüklenmez (boş listeyle geçiş yazılmaz, R2-31) ve hiçbir dosya yazılmaz.
    /// Hata fırlatılmaz; sonuç defterin açık olup olmadığını söyler.
    public func ac() async -> DefterAcilisi {
        let kelimeler: [KelimeAnahtari: KelimeKaydi]
        do {
            kelimeler = try await depo.kelimelerAtar()
        } catch {
            return DefterAcilisi(kelimeler: [:], acik: false, hata: "kelimeler.json okunamadı (\(error))")
        }
        do {
            try await yukle(kelimeler: kelimeler)
            return DefterAcilisi(kelimeler: kelimeler, acik: true, hata: nil)
        } catch {
            return DefterAcilisi(kelimeler: kelimeler, acik: false, hata: "öğrenme verisi açılamadı (\(error))")
        }
    }

    public func anlik() -> OgrenmeAnligi {
        let bugun = Zamanlayici.gun(saat(), takvim: takvim)
        var sonukler: [KelimeAnahtari] = []
        if let aksam = veri.aksam, aksam.gun == bugun {
            let yanan = Set(aksam.yakilanlar)
            sonukler = aksam.secilenler.filter { !yanan.contains($0) }
        }
        return OgrenmeAnligi(kayitlar: veri.kayitlar, tarama: veri.tarama, bugun: bugun, sonukler: sonukler)
    }

    /// K10: kartı olan, türü belli her içerik kelimesi `eklenme` anında "ilk bakış" kaydı alır.
    /// Türü belli olmayan (K14), kartsız kayıtlar ve özel ad, sayı, işlev sözcükleri kayıt almaz.
    static func gecis(_ kelimeler: [KelimeAnahtari: KelimeKaydi],
                      takvim: Calendar) -> [KelimeAnahtari: OgrenmeKaydi] {
        var sonuc: [KelimeAnahtari: OgrenmeKaydi] = [:]
        for k in kelimeler.values where k.kart != nil && k.turBiliniyor && icerikTuru(k.tur) {
            var kayit = OgrenmeKaydi(anahtar: k.id,
                                     fsrs: Zamanlayici.ilk(.unuttu, simdi: k.eklenme, takvim: takvim))
            kayit.tekrarEkle(Tekrar(tarih: k.eklenme, not: .unuttu, kaynak: .ilkBakis))
            sonuc[k.id] = kayit
        }
        return sonuc
    }

    static func icerikTuru(_ tur: SozcukTuru) -> Bool {
        tur != .islev && tur != .ozelAd && tur != .sayi
    }

    /// R2-19: `aksam.json` yazılmadan çökülmüşse, o günün seçiminde olup o gün `iyi` almış
    /// kelimeler yakılanlara eklenir.
    static func onar(_ aksam: AksamOzeti, kayitlar: [KelimeAnahtari: OgrenmeKaydi],
                     takvim: Calendar) -> AksamOzeti {
        var a = aksam
        var yanan = Set(a.yakilanlar)
        for s in a.secilenler where !yanan.contains(s) {
            let iyiAldi = kayitlar[s]?.gecmis.contains {
                $0.not == .iyi && Zamanlayici.gun($0.tarih, takvim: takvim) == a.gun
            } ?? false
            if iyiAldi {
                a.yakilanlar.append(s)
                yanan.insert(s)
            }
        }
        return a
    }

    // MARK: Dosyalar

    private func ogrenmeOku() async throws -> OgrenmeDosyasi? {
        guard let ham = try await depo.dosyaOkuAtar(.ogrenme) else { return nil }
        if let surum = (try? Depo.cozucu().decode(SurumBasligi.self, from: ham))?.surum,
           surum > OgrenmeDosyasi.surum {
            try await depo.yedekle(.ogrenme)
            throw OgrenmeDefteriHatasi.yeniSurum(surum)
        }
        guard let dosya = try? Depo.cozucu().decode(OgrenmeDosyasi.self, from: ham) else {
            try await depo.kenaraAl(.ogrenme)
            return nil
        }
        if dosya.kayipli { try await depo.yedekle(.ogrenme) }
        return dosya
    }

    /// Yok ya da geçersiz JSON (Depo kenara alır) -> nil; biçimi yanlış -> kenara alınır, nil.
    private func oku<T: Decodable>(_ tur: T.Type, _ d: DepoDosyasi) async throws -> T? {
        guard let ham = try await depo.dosyaOkuAtar(d) else { return nil }
        guard let deger = try? Depo.cozucu().decode(T.self, from: ham) else {
            try await depo.kenaraAl(d)
            return nil
        }
        return deger
    }

    private func yaz<T: Encodable>(_ deger: T, _ d: DepoDosyasi) async throws {
        let veri: Data
        do { veri = try Depo.kodlayici().encode(deger) }
        catch { throw DepoHatasi.yazilamadi(d.rawValue) }
        try await depo.dosyaKaydet(veri, d)
    }

    /// Kayıtlar anahtarın `description`'ına göre sıralı yazılır.
    private func ogrenmeYaz(_ kayitlar: [KelimeAnahtari: OgrenmeKaydi]) async throws {
        let dizi = kayitlar.values.sorted { $0.anahtar.description < $1.anahtar.description }
        try await yaz(OgrenmeDosyasi(kayitlar: dizi), .ogrenme)
    }
}

// MARK: Örtük sinyaller (Görev 5)

/// Her giriş noktası sözcük türünü kendisi süzer (R2-7): süzülen sinyal hiçbir şey yazmaz.
/// Hepsi tek `degistir` yazmasıyla biter; kapanışlar `await` etmez.
extension OgrenmeDefteri {
    /// Kart açıldı. Kayıt yoksa ya da hiç bakılmamışsa ilk bakış (`unuttu`, resim büyük);
    /// bakılmışsa ve bugün notlanmadıysa `zor` (`bakti`).
    public func kartAcildi(_ a: KelimeAnahtari, tur: SozcukTuru) async throws {
        guard SinyalSozcugu.sinyalAlir(tur) else { return }
        let simdi = saat()
        let takvim = takvim
        try await degistir { veri in
            var kayit = veri.kayitlar[a] ?? OgrenmeKaydi(anahtar: a)
            if kayit.fsrs == nil {
                kayit.fsrs = Zamanlayici.ilk(.unuttu, simdi: simdi, takvim: takvim)
                kayit.bilinen = nil
                kayit.gecisGunleri = []
                kayit.ardisikBasari = 0
                kayit.tekrarEkle(Tekrar(tarih: simdi, not: .unuttu, kaynak: .ilkBakis))
            } else if !kayit.bugunNotlandi(simdi: simdi, takvim: takvim) {
                Self.bakildiNotu(&kayit, simdi: simdi, takvim: takvim)
            } else {
                return
            }
            veri.kayitlar[a] = kayit
        }
    }

    /// Sözcüğe bakıldı (üstüne gelindi ya da tıklandı): yalnız bakılmış kayıtta ve bugün
    /// notlanmadıysa `zor`.
    public func bakti(_ a: KelimeAnahtari, tur: SozcukTuru) async throws {
        guard SinyalSozcugu.sinyalAlir(tur) else { return }
        let simdi = saat()
        let takvim = takvim
        try await degistir { veri in
            guard var kayit = veri.kayitlar[a], kayit.fsrs != nil,
                  !kayit.bugunNotlandi(simdi: simdi, takvim: takvim) else { return }
            Self.bakildiNotu(&kayit, simdi: simdi, takvim: takvim)
            veri.kayitlar[a] = kayit
        }
    }

    /// Sayfa bakılmadan geçildi. Sözcükler çözümlü ve türlüdür; tekrarlar atılır.
    public func sayfaGecildi(_ sozcukler: [SinyalSozcugu], siklik: SiklikListesi?) async throws {
        var gorulen = Set<KelimeAnahtari>()
        let tekil = sozcukler.filter { SinyalSozcugu.sinyalAlir($0.tur) && gorulen.insert($0.anahtar).inserted }
        guard !tekil.isEmpty else { return }
        let simdi = saat()
        let takvim = takvim
        let bugun = Zamanlayici.gun(simdi, takvim: takvim)
        try await degistir { veri in
            var iyiler: [KelimeAnahtari] = []
            for s in tekil {
                let a = s.anahtar
                guard var kayit = veri.kayitlar[a] else {
                    if let t = veri.tarama, let sira = siklik?.sira(a.lemma), sira <= t.esik { continue }
                    var yeni = OgrenmeKaydi(anahtar: a)
                    Self.gecisGunuEkle(&yeni, bugun)
                    veri.kayitlar[a] = yeni
                    continue
                }
                if let fsrs = kayit.fsrs {
                    guard !kayit.bugunNotlandi(simdi: simdi, takvim: takvim),
                          Zamanlayici.siradaMi(fsrs, simdi: simdi, takvim: takvim)
                            || Zamanlayici.yaklastiMi(fsrs, simdi: simdi, takvim: takvim) else { continue }
                    kayit.fsrs = Zamanlayici.sonraki(fsrs, not: .iyi, simdi: simdi, takvim: takvim)
                    kayit.ardisikBasari += 1
                    kayit.tekrarEkle(Tekrar(tarih: simdi, not: .iyi, kaynak: .gecti))
                    iyiler.append(a)
                } else if kayit.bilinen == nil {
                    Self.gecisGunuEkle(&kayit, bugun)
                } else {
                    continue
                }
                veri.kayitlar[a] = kayit
            }
            for a in iyiler { Self.yak(&veri.aksam, a, bugun: bugun) }
        }
    }

    /// Bugünün seçimindeki kelimenin lambasını yakar (seçimde değilse ya da zaten yanıksa etkisiz).
    static func yak(_ aksam: inout AksamOzeti?, _ a: KelimeAnahtari, bugun: String) {
        guard var ozet = aksam, ozet.gun == bugun, ozet.secilenler.contains(a),
              !ozet.yakilanlar.contains(a) else { return }
        ozet.yakilanlar.append(a)
        aksam = ozet
    }

    private static func bakildiNotu(_ kayit: inout OgrenmeKaydi, simdi: Date, takvim: Calendar) {
        guard let fsrs = kayit.fsrs else { return }
        kayit.fsrs = Zamanlayici.sonraki(fsrs, not: .zor, simdi: simdi, takvim: takvim)
        kayit.ardisikBasari = min(kayit.ardisikBasari, 1)
        kayit.tekrarEkle(Tekrar(tarih: simdi, not: .zor, kaynak: .bakti))
    }

    /// Bugünü (tekrarsız) ekler; üçüncü farklı günde `bilinen = .okuma`.
    private static func gecisGunuEkle(_ kayit: inout OgrenmeKaydi, _ bugun: String) {
        if !kayit.gecisGunleri.contains(bugun) { kayit.gecisGunleri.append(bugun) }
        if kayit.gecisGunleri.count >= OgrenmeEsikleri.bakilmadanGun { kayit.bilinen = .okuma }
    }
}
