import Foundation

public enum CizimIsi: Codable, Hashable, Sendable {
    case kelime(KelimeAnahtari, anlam: String)
    case parca(anahtar: String, anlam: String)
}

public enum CizimDurumu: Equatable, Sendable {
    case yok, sirada, ciziliyor
    /// Göreli SVG yolu.
    case hazir(String)
    case yarin, baglantiYok, anahtarHatali, cizilemedi
}

/// Diskte saklanan kuyruk: günün sayacı ve bekleyen işler.
private struct KuyrukDosyasi: Codable {
    var gun: String
    var sayac: Int
    var isler: [Kayit]

    init(gun: String, sayac: Int, isler: [Kayit]) { self.gun = gun; self.sayac = sayac; self.isler = isler }

    /// Bozuk ya da tanınmayan girdiler atlanır; geri kalanı korunur.
    private struct Deneme: Decodable {
        let kayit: Kayit?
        init(from decoder: Decoder) throws { kayit = try? Kayit(from: decoder) }
    }
    private enum Anahtar: String, CodingKey { case gun, sayac, isler }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Anahtar.self)
        gun = try c.decode(String.self, forKey: .gun)
        sayac = try c.decode(Int.self, forKey: .sayac)
        isler = try c.decode([Deneme].self, forKey: .isler).compactMap(\.kayit)
    }

    struct Kayit: Codable {
        var isi: CizimIsi
        var durum: Kalici
    }

    enum Kalici: String, Codable { case sirada, yarin, baglantiYok, anahtarHatali }
}

/// Çizim en az bir kez yapılır: çizim kaydedildikten sonra, kuyruk dosyası yazılmadan önce
/// çökülürse aynı çizim yeniden yapılıp çoğalabilir.
///
/// Kalıcı, hız sınırlı çizim kuyruğu. Her `await` sonrası durum yeniden denetlenir;
/// durum yalnız aktör içinde değişir, çizim çağrıları aktörün sahip olduğu alt `Task`'lardır.
public actor CizimKuyrugu {
    private let depo: Depo
    private let gonderici: @Sendable () -> MesajGonderici?
    private let saat: @Sendable () -> Date
    private let takvim: Calendar
    private var eszamanli: Int
    private var gunlukSinir: Int
    private let bekle: @Sendable (Duration) async throws -> Void
    private let yenidenDenemeAraligi: Duration

    /// Tek tüketicilidir; birden çok dinleyici gerekiyorsa uygulama katmanı dağıtır.
    public nonisolated let guncellemeler: AsyncStream<(CizimIsi, CizimDurumu)>
    private nonisolated let devam: AsyncStream<(CizimIsi, CizimDurumu)>.Continuation

    private var durumlar: [CizimIsi: CizimDurumu] = [:]
    /// Henüz sonuçlanmamış işler, ekleme sırasıyla.
    private var siralama: [CizimIsi] = []
    private var gorevler: [CizimIsi: Task<Void, Never>] = [:]
    private var gun: String
    private var sayac = 0
    private var yazan: Task<Void, Never>?
    private var kirli = false
    private var yukleme: Task<Void, Never>?
    /// Genel hata (anahtarHatali / baglantiYok): açıkken yeni işler çağrı yapmadan bu durumu alır.
    /// Kalıcı değildir; yeniden açılışta `baslat()` çalışır. `baglantiYok`, `yenidenDenemeAraligi`
    /// dolunca bir sonraki `iste`/`baslat` çağrısında düşer; `anahtarHatali` yalnız `baslat()` ile.
    private var genelHata: CizimDurumu?
    /// `genelHata` en son ne zaman `baglantiYok` yapıldı (enjekte edilen `saat` ile).
    private var genelHataZamani: Date?

    public init(depo: Depo,
                gonderici: @escaping @Sendable () -> MesajGonderici?,
                saat: @escaping @Sendable () -> Date = Date.init,
                takvim: Calendar = .current,
                eszamanli: Int = 2,
                gunlukSinir: Int = 60,
                bekle: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
                yenidenDenemeAraligi: Duration = .seconds(60)) {
        self.depo = depo
        self.gonderici = gonderici
        self.saat = saat
        self.takvim = takvim
        self.eszamanli = max(1, eszamanli)
        self.gunlukSinir = gunlukSinir
        self.bekle = bekle
        self.yenidenDenemeAraligi = yenidenDenemeAraligi
        self.gun = Self.gunAdi(saat(), takvim)
        (guncellemeler, devam) = AsyncStream.makeStream()
    }

    deinit { devam.finish() }

    // MARK: Genel arayüz

    public func durum(_ `is`: CizimIsi) -> CizimDurumu { durumlar[`is`] ?? .yok }

    public func iste(_ `is`: CizimIsi, yenidenCiz: Bool = false) async {
        await yukle()
        baglantiSuresiniDenetle()
        isle()
        switch durumlar[`is`] ?? .yok {
        case .sirada, .ciziliyor, .yarin, .baglantiYok, .anahtarHatali:
            return
        case .hazir, .cizilemedi:
            guard yenidenCiz else { return }
        case .yok:
            if !yenidenCiz {
                let mevcut = await mevcutResim(`is`)
                // await sonrası yeniden denetle: başka bir çağrı işi eklemiş olabilir.
                guard (durumlar[`is`] ?? .yok) == .yok else { return }
                if let yol = mevcut { ayarla(`is`, .hazir(yol)); return }
            }
        }
        if let genelHata {
            ekle(`is`, genelHata)
        } else {
            ekle(`is`, .sirada)
            isle()
        }
        await kaydet()
    }

    /// Diskteki kuyruğu yükler (bir kez), anahtar hatasındakileri sıraya alır ve işler.
    public func baslat() async {
        await yukle()
        baglantiSuresiniDenetle()
        genelHata = nil
        if gunKontrol() { isle() }
        for isi in siralama where durumlar[isi] == .anahtarHatali { ayarla(isi, .sirada) }
        isle()
        await kaydet()
    }

    public func baglantiGeldi() async {
        await yukle()
        // Anahtar hatası sürerken bağlantı işleri "sirada" görünüp beklemesin; olduğu gibi kalır.
        if genelHata != .anahtarHatali { baglantiHatasiniKaldir() }
        if gunKontrol() { isle() }
        isle()
        await kaydet()
    }

    /// Ayarlar değişince eşzamanlılık ve günlük sınır yeni değeri alır. Sınır bugünkü sayacın üstüne
    /// çıktıysa "yarın" işleri (genel hata yoksa) sıraya döner; düştüyse bekleyenler yarına kalır.
    /// Uçuştaki çizimler kesilmez.
    public func sinirlariAyarla(eszamanli: Int, gunlukSinir: Int) async {
        await yukle()
        self.eszamanli = max(1, eszamanli)
        self.gunlukSinir = gunlukSinir
        gunKontrol()
        if sayac < gunlukSinir {
            for isi in siralama where durumlar[isi] == .yarin { ayarla(isi, genelHata ?? .sirada) }
        }
        isle()
        await kaydet()
    }

    /// Uçuştaki işler bitip bekleyen kuyruk yazımı diske inene dek bekler (kapanış ve testler için).
    public func kayitBekle() async {
        while true {
            if let y = yazan { await y.value }
            else if gorevler.isEmpty { return }
            else { try? await Task.sleep(for: .milliseconds(2)) }
        }
    }

    /// Diskteki kuyruk tembel ve yalnız bir kez yüklenir; hiçbir kayıt yükleme bitmeden yazılmaz.
    private func yukle() async {
        if yukleme == nil { yukleme = Task { await self.diskYukle() } }
        await yukleme?.value
    }

    private func diskYukle() async {
        let dosya = await diskKuyrugu()
        gunKontrol()
        guard let dosya else { return }
        let ayniGun = dosya.gun == gun
        if ayniGun { sayac = max(sayac, dosya.sayac) }
        for kayit in dosya.isler where durumlar[kayit.isi] == nil {
            let d: CizimDurumu
            switch kayit.durum {
            case .yarin: d = ayniGun ? .yarin : .sirada
            case .anahtarHatali: d = .anahtarHatali
            // Yeniden açılışta bağlantı yeniden denenir.
            case .sirada, .baglantiYok: d = .sirada
            }
            ekle(kayit.isi, d)
        }
    }

    // MARK: Durum

    private func ayarla(_ isi: CizimIsi, _ d: CizimDurumu) {
        durumlar[isi] = d
        devam.yield((isi, d))
    }

    private func ekle(_ isi: CizimIsi, _ d: CizimDurumu) {
        if !siralama.contains(isi) { siralama.append(isi) }
        ayarla(isi, d)
    }

    private func bitir(_ isi: CizimIsi, _ d: CizimDurumu) {
        siralama.removeAll { $0 == isi }
        ayarla(isi, d)
    }

    private static func gunAdi(_ t: Date, _ takvim: Calendar) -> String {
        let b = takvim.dateComponents([.year, .month, .day], from: t)
        return String(format: "%04d-%02d-%02d", b.year ?? 0, b.month ?? 0, b.day ?? 0)
    }

    /// Gün değiştiyse sayacı sıfırlar, "yarın" işlerini sıraya alır.
    @discardableResult
    private func gunKontrol() -> Bool {
        let bugun = Self.gunAdi(saat(), takvim)
        guard bugun != gun else { return false }
        gun = bugun
        sayac = 0
        // Genel hata açıkken hiçbir şey çalışmaz: işler "sirada" yerine o durumu alır.
        for isi in siralama where durumlar[isi] == .yarin { ayarla(isi, genelHata ?? .sirada) }
        kaydetTetikle()
        return true
    }

    /// `baglantiYok` genel hatası `yenidenDenemeAraligi` dolduysa kaldırır. Yalnız `iste`/`baslat`
    /// denetler: aralık başına en çok bir deneme turu, kendiliğinden döngü yok.
    private func baglantiSuresiniDenetle() {
        guard genelHata == .baglantiYok, let t = genelHataZamani else { return }
        let gecen = saat().timeIntervalSince(t)
        // Saat geri gittiyse damgaya güvenilmez: süre dolmuş sayılır.
        guard gecen < 0 || .seconds(gecen) >= yenidenDenemeAraligi else { return }
        baglantiHatasiniKaldir()
        isle()
    }

    /// `baglantiYok` genel hatasını kaldırır (anahtar hatasına dokunmaz), bağlantı bekleyen işleri sıraya alır.
    private func baglantiHatasiniKaldir() {
        if genelHata == .baglantiYok { genelHata = nil; genelHataZamani = nil }
        guard genelHata == nil else { return }
        for isi in siralama where durumlar[isi] == .baglantiYok { ayarla(isi, .sirada) }
        kaydetTetikle()
    }

    // MARK: Zamanlayıcı

    /// Eşzamanlılık ve günlük sınır içinde sıradaki işleri başlatır. Eşzamanlı değildir (await yok).
    private func isle() {
        gunKontrol()
        guard genelHata == nil else { return }
        while gorevler.count < eszamanli {
            guard let isi = siralama.first(where: { durumlar[$0] == .sirada && gorevler[$0] == nil }) else { break }
            if sayac >= gunlukSinir {
                for j in siralama where durumlar[j] == .sirada && gorevler[j] == nil { ayarla(j, .yarin) }
                kaydetTetikle()
                break
            }
            // Uçuştakiler başarırsa sınır dolacak: onları bekle.
            if sayac + gorevler.count >= gunlukSinir { break }
            guard let g = gonderici() else { break }
            ayarla(isi, .ciziliyor)
            gorevler[isi] = Task { await self.calistir(isi, g) }
        }
    }

    private enum Sonuc {
        case cizim(Cizim)
        case hata(YZHatasi)
        case iptal
    }

    private func istek(_ isi: CizimIsi) -> MesajIstegi {
        switch isi {
        case .kelime(let a, let anlam): CizimIstemi.kelimeIstegi(anahtar: a, anlam: anlam)
        case .parca(let a, let anlam): CizimIstemi.parcaIstegi(anahtar: a, anlam: anlam)
        }
    }

    private func calistir(_ isi: CizimIsi, _ g: MesajGonderici) async {
        let sonuc = await al(isi, g)
        // Buradan sonrası her await'ten sonra yeniden okunan aktör durumuyla çalışır.
        let yeni: CizimDurumu
        switch sonuc {
        case .cizim(let c):
            if let yol = await sakla(isi, c) {
                sayac += 1
                yeni = .hazir(yol)
            } else {
                yeni = .cizilemedi
            }
        case .iptal:
            yeni = .sirada
        case .hata(let h):
            switch h {
            case .ayarYok, .yetkisiz: yeni = .anahtarHatali
            case .baglantiYok, .kotaDoldu: yeni = .baglantiYok
            case .sunucu(let kod): yeni = kod >= 500 ? .baglantiYok : .cizilemedi
            case .kesildi, .reddedildi, .bicim: yeni = .cizilemedi
            }
        }
        gorevler[isi] = nil
        // Genel hata: başlamamış bekleyenler de aynı durumu alır (5 iş 1 çağrıya mal olur).
        // Anahtar hatası bağlantı hatasıyla ezilmez.
        if case .hata(let h) = sonuc, yeni == .anahtarHatali || yeni == .baglantiYok, h != .kotaDoldu,
           !(yeni == .baglantiYok && genelHata == .anahtarHatali) {
            genelHata = yeni
            genelHataZamani = saat()
            for j in siralama where durumlar[j] == .sirada && gorevler[j] == nil { ayarla(j, yeni) }
        }
        // Başarı hem anahtarın hem bağlantının çalıştığını gösterir: bağlantı bekleyenler sıraya döner.
        if case .cizim = sonuc, case .hazir = yeni {
            genelHata = nil
            baglantiHatasiniKaldir()
        }
        switch yeni {
        case .hazir, .cizilemedi: bitir(isi, yeni)
        default: ayarla(isi, yeni)
        }
        if yeni == .sirada { return }   // iptal: bir sonraki baslat()/iste() ele alır
        isle()
        await kaydet()
    }

    private func al(_ isi: CizimIsi, _ g: MesajGonderici) async -> Sonuc {
        var bicimDenendi = false, kotaDenendi = false
        while true {
            if Task.isCancelled { return .iptal }
            do {
                let yanit = try await g.gonder(istek(isi))
                return .cizim(try CizimIstemi.ayristir(yanit.metin))
            } catch is CancellationError {
                return .iptal
            } catch let h as YZHatasi {
                switch h {
                case .bicim, .kesildi:
                    if bicimDenendi { return .hata(h) }
                    bicimDenendi = true
                case .kotaDoldu:
                    if kotaDenendi { return .hata(h) }
                    kotaDenendi = true
                    do { try await bekle(.seconds(60)) } catch { return .iptal }
                default:
                    return .hata(h)
                }
            } catch {
                return .hata(.baglantiYok)
            }
        }
    }

    // MARK: Depo

    private func mevcutResim(_ isi: CizimIsi) async -> String? {
        switch isi {
        case .kelime(let a, _):
            return await depo.kelime(a)?.cizimler.last?.dosya
        case .parca(let a, _):
            let yol = parcaSimgesiYolu(a)
            return await depo.svgOku(yol) != nil ? yol : nil
        }
    }

    /// Çizimi diske yazar; başarısızsa nil.
    private func sakla(_ isi: CizimIsi, _ c: Cizim) async -> String? {
        do {
            switch isi {
            case .kelime(let a, _):
                let t = saat()
                return try await depo.cizimEkle(
                    a, svg: c.svg,
                    olustur: { CizimKaydi(dosya: $0, teknik: c.teknik, sahne: c.sahne, kopru: c.kopru, tarih: t) },
                    yeni: { KelimeKaydi(id: a, tur: .diger, eklenme: t) })
            case .parca(let a, _):
                return try await depo.svgYaz(c.svg, ad: guvenliDosyaAdi(a), klasor: "parcalar")
            }
        } catch {
            return nil
        }
    }

    private func diskKuyrugu() async -> KuyrukDosyasi? {
        guard let veri = await depo.kuyruk() else { return nil }
        return try? JSONDecoder().decode(KuyrukDosyasi.self, from: veri)
    }

    // MARK: Kalıcılık

    private func anlik() -> Data? {
        let isler: [KuyrukDosyasi.Kayit] = siralama.compactMap { isi in
            let d: KuyrukDosyasi.Kalici
            switch durumlar[isi] {
            case .yarin: d = .yarin
            case .baglantiYok: d = .baglantiYok
            case .anahtarHatali: d = .anahtarHatali
            case .sirada, .ciziliyor: d = .sirada
            default: return nil
            }
            return .init(isi: isi, durum: d)
        }
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return try? e.encode(KuyrukDosyasi(gun: gun, sayac: sayac, isler: isler))
    }

    /// Tek yazıcı: eşzamanlı çağrılar birleşir, eski görüntü yenisinin üstüne yazılmaz.
    private func kaydetTetikle() {
        kirli = true
        if yazan == nil { yazan = Task { await self.yazDongusu() } }
    }

    private func yazDongusu() async {
        while kirli {
            kirli = false
            guard let veri = anlik() else { continue }
            // Yazma hatası (disk dolu vb.) bellekteki çalışmayı durdurmaz.
            try? await depo.kuyrukKaydet(veri)
        }
        yazan = nil
    }

    private func kaydet() async {
        kaydetTetikle()
        await yazan?.value
    }
}
