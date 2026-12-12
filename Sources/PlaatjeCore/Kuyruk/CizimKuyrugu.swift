import Foundation

public enum CizimIsi: Codable, Hashable, Sendable {
    case kelime(KelimeAnahtari, anlam: String)
    case parca(anahtar: String, anlam: String)
    /// Günün hikâyesinin bir karesi (Plan 4, K3).
    case kare(KareIsi)

    public var kareMi: Bool { if case .kare = self { return true }; return false }
}

/// Hikâye karesi işi. Kimliği sahneleri de içerir; bu yüzden her yer işi `kareIsi(_:no:)` ile kurar (R4-13).
public struct KareIsi: Codable, Hashable, Sendable {
    public let hikaye: UUID
    /// 1…`HikayeKurali.kareSayisi`.
    public let no: Int
    /// Hikâyenin dört sahnesi, sırayla (süreklilik için hepsi istemde).
    public let sahneler: [String]

    public init(hikaye: UUID, no: Int, sahneler: [String]) {
        self.hikaye = hikaye; self.no = no; self.sahneler = sahneler
    }
}

/// Bir hikâyenin `no`. karesinin işi; kare işlerinin tek kurucusu (R4-13).
public func kareIsi(_ h: Hikaye, no: Int) -> KareIsi {
    KareIsi(hikaye: h.id, no: no, sahneler: h.kareler.map(\.sahne))
}

public enum CizimDurumu: Equatable, Sendable {
    case yok, sirada, ciziliyor
    /// Göreli SVG yolu.
    case hazir(String)
    case yarin, baglantiYok, anahtarHatali, cizilemedi
    /// Adres ya da bağlantı ayarı geçersiz (anahtar değil); yalnız ayarlar kaydedilince yeniden denenir.
    case ayarHatali
    /// Sunucu meşgul (429): biraz sonra kendiliğinden yeniden denenir.
    case yogun

    /// Kendiliğinden geçebilen genel hata: süre dolunca, yoklamada ya da bağlantı gelince yeniden denenir.
    public var geciciMi: Bool { self == .baglantiYok || self == .yogun }
    /// Yalnız ayarlar kaydedilince (`baslat`) kalkan genel hata.
    public var kaliciMi: Bool { self == .anahtarHatali || self == .ayarHatali }
}

/// Bağlantı dönüşü (resmi gelen kartın yeniden okunması) yalnız bir çizim bitince olur (M3).
public func cizimBaglantiDonusuMu(onceki: CizimDurumu?, yeni: CizimDurumu) -> Bool {
    guard onceki == .ciziliyor, case .hazir = yeni else { return false }
    return true
}

/// Bağlantı yoklamasının geri çekilme adımları: 15 sn → 60 sn → 5 dk, sonra hep 5 dk.
public enum GeriCekilme {
    public static let araliklar: [Duration] = [.seconds(15), .seconds(60), .seconds(300)]
    public static func aralik(_ adim: Int) -> Duration { araliklar[min(max(adim, 0), araliklar.count - 1)] }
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

    enum Kalici: String, Codable { case sirada, yarin, baglantiYok, anahtarHatali, ayarHatali, yogun }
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
    /// Yoklamanın uykusu (sınamada sahte).
    private let uyu: @Sendable (Duration) async throws -> Void
    /// Art arda kaç kez 5xx aldığı (iş başına, bellekte). Üçüncüsünde iş `cizilemedi` olur.
    private var sunucuHatalari: [CizimIsi: Int] = [:]
    static let sunucuHataSiniri = 3
    /// Geçici genel hata sürerken geri çekilerek yoklayan görev ve kimliği.
    private var yoklayici: Task<Void, Never>?
    private var yoklamaNo = 0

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
    /// Genel hata (anahtarHatali / ayarHatali / baglantiYok / yogun): açıkken yeni işler çağrı yapmadan bu
    /// durumu alır. Bellektedir; yeniden açılışta `baslat()` çalışır. Geçici olanlar (`baglantiYok`, `yogun`)
    /// `yenidenDenemeAraligi` dolunca bir sonraki `iste`/`baslat` çağrısında, geri çekilen yoklamada ya da
    /// bağlantı gelince düşer; kalıcılar (`anahtarHatali`, `ayarHatali`) yalnız `baslat()` ile.
    private var genelHata: CizimDurumu?
    /// `genelHata` en son ne zaman geçici bir hata yapıldı (enjekte edilen `saat` ile).
    private var genelHataZamani: Date?
    /// `hikayeyiBildir` çağrıldı mı (R4-13): çağrılana dek hiçbir kare başlamaz. Bellektedir.
    private var hikayeBildirildi = false
    /// Geçerli hikâye; yalnız onun kareleri başlar ve diske yazılır.
    private var bildirilenHikaye: UUID?
    /// Klasörünü `hikayeyiBildir`'in yarattığı hikâye (R4-27). Kare yazımı klasör yaratmaz; bu yüzden kare
    /// yalnız `kareKlasoru == bildirilenHikaye` iken başlar (yaratılamamış klasöre boşuna çizilmez).
    private var kareKlasoru: UUID?

    public init(depo: Depo,
                gonderici: @escaping @Sendable () -> MesajGonderici?,
                saat: @escaping @Sendable () -> Date = Date.init,
                takvim: Calendar = .current,
                eszamanli: Int = 2,
                gunlukSinir: Int = 60,
                bekle: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
                yenidenDenemeAraligi: Duration = .seconds(60),
                uyu: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.depo = depo
        self.gonderici = gonderici
        self.saat = saat
        self.takvim = takvim
        self.eszamanli = max(1, eszamanli)
        self.gunlukSinir = gunlukSinir
        self.bekle = bekle
        self.yenidenDenemeAraligi = yenidenDenemeAraligi
        self.uyu = uyu
        self.gun = Self.gunAdi(saat(), takvim)
        (guncellemeler, devam) = AsyncStream.makeStream()
    }

    deinit {
        devam.finish()
        yoklayici?.cancel()
    }

    // MARK: Genel arayüz

    public func durum(_ `is`: CizimIsi) -> CizimDurumu { durumlar[`is`] ?? .yok }

    public func iste(_ `is`: CizimIsi, yenidenCiz: Bool = false) async {
        await yukle()
        baglantiSuresiniDenetle()
        isle()
        switch durumlar[`is`] ?? .yok {
        case .sirada, .ciziliyor, .yarin, .baglantiYok, .anahtarHatali, .ayarHatali, .yogun:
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

    /// Diskteki kuyruğu yükler (bir kez), genel hatayı kaldırır, hata bekleyen bütün işleri (anahtar, ayar,
    /// bağlantı, yoğun) sıraya alır ve işler. Uygulama açılışta ve ayarlar kaydedilince çağırır.
    public func baslat() async {
        await yukle()
        genelHata = nil
        genelHataZamani = nil
        gunKontrol()
        for isi in siralama {
            switch durumlar[isi] {
            case .anahtarHatali?, .ayarHatali?, .baglantiYok?, .yogun?: ayarla(isi, .sirada)
            default: break
            }
        }
        kaydetTetikle()
        isle()
        await kaydet()
    }

    public func baglantiGeldi() async {
        await yukle()
        // Kalıcı hata sürerken bağlantı işleri "sirada" görünüp beklemesin; olduğu gibi kalır.
        if !(genelHata?.kaliciMi ?? false) { geciciHatayiKaldir() }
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

    /// Geçerli hikâyeyi bildirir (R4-13; `nil`: hikâye yok). Başka hikâyenin uçuşta olmayan bütün kare işleri
    /// bırakılır (durum `.yok`, kuyruk dosyasından çıkar). Uçuştakiler bitince sessizce bırakılır (`calistir`).
    /// Hikâyenin kare klasörünü yaratır (R4-27): kare yazımı klasör yaratmadığı için, `yerlestir`'in sildiği
    /// eski klasöre geç biten bir kare yazılamaz. Klasör yaratılamazsa kareler başlamaz, sırada bekler.
    public func hikayeyiBildir(_ id: UUID?) async {
        await yukle()
        hikayeBildirildi = true
        bildirilenHikaye = id
        for isi in siralama where gorevler[isi] == nil {
            guard case .kare(let k) = isi, k.hikaye != id else { continue }
            sunucuHatalari[isi] = nil
            bitir(isi, .yok)
        }
        if let id {
            let yaratildi = (try? await depo.klasorYarat(hikayeKlasoru(id))) != nil
            // await sonrası: arada başka bir hikâye bildirildiyse onun klasörü sayılmaz.
            if yaratildi, bildirilenHikaye == id { kareKlasoru = id }
        }
        isle()
        await kaydet()
    }

    /// Bugün kareler için kalan çizim hakkı (K3): `gunlukSinir − kelimeRezervi − sayac − uçuştaki iş`, en az 0.
    public func kareHakki() async -> Int {
        await yukle()
        gunKontrol()
        let rezerv = HikayeKurali.kelimeRezervi(gunlukSinir: gunlukSinir)
        return max(0, gunlukSinir - rezerv - sayac - gorevler.count)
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
            case .ayarHatali: d = .ayarHatali
            // Yeniden açılışta bağlantı yeniden denenir.
            case .sirada, .baglantiYok, .yogun: d = .sirada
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

    /// Geçici genel hata `yenidenDenemeAraligi` dolduysa kaldırır. Yalnız `iste` denetler: aralık başına
    /// en çok bir deneme turu, kendiliğinden döngü yok (döngüyü sınırlı geri çekilen yoklama yapar).
    private func baglantiSuresiniDenetle() {
        guard genelHata?.geciciMi == true, let t = genelHataZamani else { return }
        let gecen = saat().timeIntervalSince(t)
        // Saat geri gittiyse damgaya güvenilmez: süre dolmuş sayılır.
        guard gecen < 0 || .seconds(gecen) >= yenidenDenemeAraligi else { return }
        geciciHatayiKaldir()
        isle()
    }

    /// Geçici genel hatayı kaldırır (kalıcıya dokunmaz), bağlantı/yoğunluk bekleyen işleri sıraya alır.
    private func geciciHatayiKaldir() {
        if genelHata?.geciciMi == true { genelHata = nil; genelHataZamani = nil }
        guard genelHata == nil else { return }
        for isi in siralama where durumlar[isi]?.geciciMi == true { ayarla(isi, .sirada) }
        kaydetTetikle()
    }

    private var geciciIsVar: Bool {
        genelHata?.geciciMi == true || siralama.contains { durumlar[$0]?.geciciMi == true }
    }

    /// Geçici hata bekleyen iş varken geri çekilerek yoklar (15 sn → 60 sn → 5 dk, sonra 5 dk'da bir);
    /// her uyanışta bekleyenleri bir kez sıraya alır. İş kalmayınca ya da kalıcı hata çıkınca durur.
    private func yoklamayiBaslat() {
        guard yoklayici == nil else { return }
        yoklamaNo += 1
        let no = yoklamaNo
        yoklayici = Task { await self.yoklamaDongusu(no) }
    }

    /// Başarı yoklamayı sıfırlar: bir sonraki kesinti yine 15 sn'den başlar.
    private func yoklamayiDurdur() {
        yoklayici?.cancel()
        yoklayici = nil
        // Eski döngü iptali yok sayan bir uykudan uyansa da numarası geçersiz kalır.
        yoklamaNo += 1
    }

    private func yoklamaDongusu(_ no: Int) async {
        var adim = 0
        while yoklamaNo == no {
            do { try await uyu(GeriCekilme.aralik(adim)) } catch { break }
            guard yoklamaNo == no, geciciIsVar, !(genelHata?.kaliciMi ?? false) else { break }
            adim += 1
            geciciHatayiKaldir()
            isle()
            await kaydet()
        }
        if yoklamaNo == no { yoklayici = nil }
    }

    // MARK: Zamanlayıcı

    /// Sırada ve uçuşta değil. Yerel kapanış değil yöntem: Swift 6.2 bölge denetimi aktör yalıtımlı bir kapanışın
    /// başka kapanışlara verilmesini "veri yarışı riski" sayıyor (Linux CI, `tas-3`).
    private func bekliyor(_ j: CizimIsi) -> Bool { durumlar[j] == .sirada && gorevler[j] == nil }

    /// Eşzamanlılık ve günlük sınır içinde sıradaki işleri başlatır. Eşzamanlı değildir (await yok).
    /// Kareler (K3): kelime ya da parça işi bekliyorsa önce o başlar; uçuşta en çok bir kare olur; kare yalnız
    /// bildirilen hikâyenindir ve kelime payına (`kelimeRezervi`) dokunmaz, dokunacaksa bekleyen kareler yarına kalır.
    private func isle() {
        gunKontrol()
        guard genelHata == nil else { return }
        while gorevler.count < eszamanli {
            guard siralama.contains(where: { bekliyor($0) }) else { break }
            if sayac >= gunlukSinir {
                for j in siralama where bekliyor(j) { ayarla(j, .yarin) }
                kaydetTetikle()
                break
            }
            // Uçuştakiler başarırsa sınır dolacak: onları bekle.
            if sayac + gorevler.count >= gunlukSinir { break }
            let isi: CizimIsi
            if let kelime = siralama.first(where: { bekliyor($0) && !$0.kareMi }) {
                isi = kelime
            } else {
                guard hikayeBildirildi, kareKlasoru == bildirilenHikaye, !gorevler.keys.contains(where: \.kareMi),
                      let kare = siralama.first(where: { j in
                          guard bekliyor(j), case .kare(let k) = j else { return false }
                          return k.hikaye == bildirilenHikaye
                      })
                else { break }
                let rezerv = HikayeKurali.kelimeRezervi(gunlukSinir: gunlukSinir)
                guard sayac + gorevler.count + rezerv < gunlukSinir else {
                    for j in siralama where bekliyor(j) && j.kareMi { ayarla(j, .yarin) }
                    kaydetTetikle()
                    break
                }
                isi = kare
            }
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
        case .kare(let k): CizimIstemi.kareIstegi(sahneler: k.sahneler, no: k.no)
        }
    }

    private func calistir(_ isi: CizimIsi, _ g: MesajGonderici) async {
        let sonuc = await al(isi, g)
        // Buradan sonrası her await'ten sonra yeniden okunan aktör durumuyla çalışır.
        // Uçuştayken hikâyesi değişen kare (R4-13): sonucu ne olursa olsun hiçbir şey yazılmaz, sayaç ve genel
        // hata değişmez, iş sessizce bırakılır; silinmiş bir hikâye klasörü yeniden doğmaz.
        if case .kare(let k) = isi, k.hikaye != bildirilenHikaye {
            await sessizceBirak(isi)
            return
        }
        let yeni: CizimDurumu
        switch sonuc {
        case .cizim(let c):
            switch await sakla(isi, c) {
            case .yazildi(let yol):
                sayac += 1
                yeni = .hazir(yol)
            case .klasorYok:
                // Kare klasörü silinmiş (hikâye değişti, R4-27): hata değil. Yeni bildirim klasörü yaratana
                // dek başka kare başlamaz.
                if case .kare(let k) = isi, kareKlasoru == k.hikaye { kareKlasoru = nil }
                await sessizceBirak(isi)
                return
            case .yazilamadi:
                yeni = .cizilemedi
            }
        case .iptal:
            yeni = .sirada
        case .hata(let h):
            switch h {
            case .ayarYok: yeni = .ayarHatali
            case .yetkisiz: yeni = .anahtarHatali
            case .baglantiYok: yeni = .baglantiYok
            // 60 sn bekleyip yeniden denendi, yine 429: sunucu meşgul.
            case .kotaDoldu: yeni = .yogun
            case .sunucu(let kod) where kod >= 500:
                let n = sunucuHatalari[isi, default: 0] + 1
                sunucuHatalari[isi] = n
                yeni = n >= Self.sunucuHataSiniri ? .cizilemedi : .baglantiYok
            case .sunucu, .kesildi, .reddedildi, .bicim: yeni = .cizilemedi
            }
        }
        // Sayaç yalnız art arda 5xx'leri sayar.
        let besYuz: Bool = { if case .hata(.sunucu(let k)) = sonuc { return k >= 500 }; return false }()
        if !besYuz || yeni == .cizilemedi { sunucuHatalari[isi] = nil }
        gorevler[isi] = nil
        // Genel hata: başlamamış bekleyenler de aynı durumu alır (5 iş 1 çağrıya mal olur).
        // Kalıcı hata (anahtar, ayar) geçici hatayla ezilmez.
        if case .hata = sonuc, yeni.kaliciMi || yeni.geciciMi,
           !(yeni.geciciMi && genelHata?.kaliciMi == true) {
            genelHata = yeni
            genelHataZamani = saat()
            for j in siralama where durumlar[j] == .sirada && gorevler[j] == nil { ayarla(j, yeni) }
        }
        // Başarı hem anahtarın hem bağlantının çalıştığını gösterir: bekleyenler sıraya döner.
        if case .cizim = sonuc, case .hazir = yeni {
            genelHata = nil
            geciciHatayiKaldir()
            yoklamayiDurdur()
        }
        switch yeni {
        case .hazir, .cizilemedi: bitir(isi, yeni)
        default: ayarla(isi, yeni)
        }
        if yeni == .sirada { return }   // iptal: bir sonraki baslat()/iste() ele alır
        if yeni.geciciMi, !(genelHata?.kaliciMi ?? false) { yoklamayiBaslat() }
        isle()
        await kaydet()
    }

    /// Uçuştaki işi iz bırakmadan bitirir: durum `.yok`, sayaç, genel hata ve 5xx sayacı değişmez.
    private func sessizceBirak(_ isi: CizimIsi) async {
        sunucuHatalari[isi] = nil
        gorevler[isi] = nil
        bitir(isi, .yok)
        isle()
        await kaydet()
    }

    private func al(_ isi: CizimIsi, _ g: MesajGonderici) async -> Sonuc {
        var bicimDenendi = false, kotaDenendi = false
        while true {
            if Task.isCancelled { return .iptal }
            do {
                let yanit = try await g.gonder(istek(isi))
                return .cizim(try isi.kareMi ? CizimIstemi.kareAyristir(yanit.metin) : CizimIstemi.ayristir(yanit.metin))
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
        case .kare(let k):
            let yol = hikayeKaresiYolu(hikaye: k.hikaye, no: k.no)
            return await depo.svgOku(yol) != nil ? yol : nil
        }
    }

    private enum Saklama {
        case yazildi(String)
        /// Kare klasörü yok (R4-27): yazılmadı, klasör de yaratılmadı.
        case klasorYok
        case yazilamadi
    }

    /// Çizimi diske yazar. Kare yazımı klasör yaratmaz (R4-27).
    private func sakla(_ isi: CizimIsi, _ c: Cizim) async -> Saklama {
        do {
            return .yazildi(try await saklaYaz(isi, c))
        } catch DepoHatasi.klasorYok {
            return .klasorYok
        } catch {
            return .yazilamadi
        }
    }

    private func saklaYaz(_ isi: CizimIsi, _ c: Cizim) async throws -> String {
        switch isi {
        case .kelime(let a, _):
            let t = saat()
            return try await depo.cizimEkle(
                a, svg: c.svg,
                olustur: { CizimKaydi(dosya: $0, teknik: c.teknik, sahne: c.sahne, kopru: c.kopru, tarih: t) },
                yeni: { KelimeKaydi(id: a, tur: .diger, eklenme: t) })
        case .parca(let a, _):
            return try await depo.svgYaz(c.svg, ad: guvenliDosyaAdi(a), klasor: "parcalar")
        case .kare(let k):
            return try await depo.svgYaz(c.svg, ad: "kare-\(k.no)", klasor: hikayeKlasoru(k.hikaye),
                                         klasorOlustur: false)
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
            case .ayarHatali: d = .ayarHatali
            case .yogun: d = .yogun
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
