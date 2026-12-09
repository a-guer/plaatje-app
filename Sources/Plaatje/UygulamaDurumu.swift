#if os(macOS)
import Foundation
import Network
import Observation
import PlaatjeCore

/// Kenar çubuğunun seçilebilir bölümleri. Köy ve Hikâye henüz yok ("yakında").
enum Bolum: Hashable, Sendable {
    case oku(UUID)
    case kitaplik

    var okuMu: Bool {
        if case .oku = self { return true }
        return false
    }
}

/// Kuyruğun ve servisin çağrı anında okuduğu gönderici; ayarlar kaydedilince değişir.
final class GondericiKutusu: @unchecked Sendable {
    private let kilit = NSLock()
    private var gonderici: (any MesajGonderici)?

    func al() -> (any MesajGonderici)? { kilit.withLock { gonderici } }
    func koy(_ yeni: (any MesajGonderici)?) { kilit.withLock { gonderici = yeni } }
}

/// Açık kelime kartının isteği.
struct KartIstegi: Equatable, Sendable {
    let anahtar: KelimeAnahtari
    let tur: SozcukTuru
    let cumle: String
}

/// Uygulamanın tek durum nesnesi. Kuyruğun `guncellemeler` akışının tek tüketicisidir ve
/// onu `cizimDurumlari`na yansıtır.
@MainActor @Observable
final class UygulamaDurumu {
    let depo: Depo
    let kuyruk: CizimKuyrugu
    let servis: KelimeServisi

    var metinler: [Metin] = []
    var kelimeler: [KelimeAnahtari: KelimeKaydi] = [:] {
        didSet { kelimelerSurumu &+= 1 }
    }
    /// `kelimeler` her değiştiğinde artar: Oku sayfası parçalarını yalnız o zaman yeniden kurar.
    private(set) var kelimelerSurumu = 0
    var cizimDurumlari: [CizimIsi: CizimDurumu] = [:]
    var bolum: Bolum = .kitaplik
    var acikKart: KelimeAnahtari? = nil
    var ayarlarTamam = false
    /// Açık kartın içerik hatası (sakin Türkçe dil, `KartHatasi`); kart yeniden açılınca silinir.
    var kartHatasi: KartHatasi? = nil
    /// Açık kartın isteği (tür ve cümle): "Yeniden dene" aynı isteği tekrarlar; içerik gelmeden
    /// önce kart türü buradan bilir.
    private(set) var kartIstegi: KartIstegi? = nil
    /// İlk yükleme bitti mi (yükleme durumu için).
    var yuklendi = false
    /// Anahtar Zinciri okuması reddedildi (anahtar yok sayılmaz; kenar çubuğu notu ve Ayarlar'da gösterilir).
    var anahtarErisimiYok = false
    /// Bu oturumda kartı açılan kelimeler, açılma sırasıyla (kenar çubuğundaki "N yeni ev" kutusu).
    var oturumKelimeleri: [KelimeAnahtari] = []

    @ObservationIgnored private let gondericiKutusu: GondericiKutusu
    @ObservationIgnored private let agIzleyici = NWPathMonitor()
    @ObservationIgnored private var dinleyici: Task<Void, Never>? = nil
    /// Sınır değişiklikleri sırayla uygulanır: son tıklama en son uygulanır.
    @ObservationIgnored private var sinirGorevi: Task<Void, Never>? = nil
    @ObservationIgnored private var sayfaKaydi: Task<Void, Never>? = nil
    /// Ekran görüntüsü modunda Anahtar Zinciri'ne dokunulmaz.
    @ObservationIgnored let ekranModu: Bool
    /// `--ornek`: açılışta örnek kitaplık kurulur; Anahtar Zinciri okunmaz, istemci kurulmaz
    /// (ağa hiç çıkılmaz). Kenar çubuğu bağlantı notu yerine örnek notunu gösterir.
    enum OrnekKurulumu: Equatable, Sendable {
        /// Çizim klasörü bulunamadıysa nil: kitaplık boş açılır, hata günlüğe yazılır.
        case kur(svgKlasoru: URL?)
    }
    @ObservationIgnored let ornek: OrnekKurulumu?
    var ornekModu: Bool { ornek != nil }

    init(kok: URL, ekranModu: Bool = false, ornek: OrnekKurulumu? = nil) throws {
        let kutu = GondericiKutusu()
        let ayar = Ayarlar.oku()
        let d = try Depo(kok: kok)
        let k = CizimKuyrugu(depo: d, gonderici: { kutu.al() },
                             eszamanli: ayar.eszamanli, gunlukSinir: ayar.gunlukSinir)
        depo = d
        kuyruk = k
        servis = KelimeServisi(depo: d, gonderici: { kutu.al() }, kuyruk: k)
        gondericiKutusu = kutu
        self.ekranModu = ekranModu
        self.ornek = ornek
        SVGRasterlestirici.ortak.baglan(depo: d, veriKoku: kok)
        dinle()
        agIzleyici.pathUpdateHandler = Self.agIsleyicisi(k)
        agIzleyici.start(queue: DispatchQueue(label: "app.plaatje.ag"))
    }

    // MARK: Açılış ve ayarlar

    /// Açılışta bir kez: ayarları uygular (kuyruğu başlatır), metinleri ve kelimeleri yükler.
    func baslat() async {
        guard !yuklendi else { return }
        await ayarlariUygula()
        if case .kur(let svgKlasoru)? = ornek { await ornegiKur(svgKlasoru) }
        metinler = await depo.metinler()
        kelimeler = await depo.kelimeler()
        yuklendi = true
    }

    /// Örnek kitaplığı (boş geçici) depoya yazar. Ağ kullanılmaz; hata yalnız günlüğe gider.
    private func ornegiKur(_ svgKlasoru: URL?) async {
        guard let svgKlasoru else {
            FileHandle.standardError.write(Data("Plaatje: örnek çizimler bulunamadı; kitaplık boş açılıyor.\n".utf8))
            return
        }
        do {
            try await OrnekVeri.kur(depo: depo, svgKlasoru: svgKlasoru)
        } catch {
            FileHandle.standardError.write(Data("Plaatje: örnek kitaplık kurulamadı (\(error)).\n".utf8))
        }
    }

    /// Ayarları okur, istemciyi yeniden kurar, kuyruk sınırlarını günceller ve `baslat()` çağırır.
    /// Ekran görüntüsü ve örnek modunda Anahtar Zinciri okunmaz: istemci kurulmaz, ağa çıkılmaz.
    func ayarlariUygula() async {
        let ayar = Ayarlar.oku()
        let okunan: AnahtarZinciri.Durum = ekranModu || ornekModu ? .yok : AnahtarZinciri.oku()
        if case .erisimYok = okunan { anahtarErisimiYok = true } else { anahtarErisimiYok = false }
        if let url = Ayarlar.adresURL(ayar.adres), let anahtar = okunan.anahtar {
            gondericiKutusu.koy(CLIProxyIstemcisi(adres: url, anahtar: anahtar))
            ayarlarTamam = true
        } else {
            gondericiKutusu.koy(nil)
            ayarlarTamam = false
        }
        await kuyruk.sinirlariAyarla(eszamanli: ayar.eszamanli, gunlukSinir: ayar.gunlukSinir)
        await kuyruk.baslat()
    }

    /// Yalnız eşzamanlılık ve günlük sınırı değiştirir (Ayarlar'daki sayaçlar). İstemciye ve
    /// genel hata durumuna dokunmaz; değerler diske yazılır, kuyruğa tıklama sırasıyla uygulanır.
    func sinirlariUygula(eszamanli: Int, gunlukSinir: Int) {
        var ayar = Ayarlar.oku()
        ayar.eszamanli = min(max(eszamanli, Ayarlar.eszamanliAraligi.lowerBound), Ayarlar.eszamanliAraligi.upperBound)
        ayar.gunlukSinir = min(max(gunlukSinir, Ayarlar.sinirAraligi.lowerBound), Ayarlar.sinirAraligi.upperBound)
        ayar.yaz()
        let onceki = sinirGorevi
        let kuyruk = self.kuyruk
        sinirGorevi = Task {
            await onceki?.value
            await kuyruk.sinirlariAyarla(eszamanli: ayar.eszamanli, gunlukSinir: ayar.gunlukSinir)
        }
    }

    // MARK: Metinler

    /// Boş metni yok sayar (nil döner). Kayıt hatası `DepoHatasi` olarak fırlatılır.
    @discardableResult
    func metinEkle(_ ham: String, kaynak: MetinKaynagi) async throws -> Metin? {
        guard let metin = metinOlustur(ham, kaynak: kaynak) else { return nil }
        try await depo.kaydet(metin)
        metinler.insert(metin, at: 0)
        return metin
    }

    /// Metni ve sayfa çözümlerini siler; kelimeler ve resimler kalır (başka metinlerde de görünürler).
    func metinSil(_ id: UUID) async throws {
        try await depo.sil(metin: id)
        metinler.removeAll { $0.id == id }
        if bolum == .oku(id) { bolum = .kitaplik }
    }

    /// Okunan sayfayı `Metin.sonSayfa` olarak saklar (bellekte hemen, diskte arkadan). Kayıt
    /// hatası okumayı durdurmaz: yalnız bir sonraki açılış ilk sayfadan başlar.
    func sonSayfaKaydet(_ id: UUID, sayfa: Int) {
        guard let i = metinler.firstIndex(where: { $0.id == id }),
              metinler[i].sayfalar.indices.contains(sayfa), metinler[i].sonSayfa != sayfa else { return }
        metinler[i].sonSayfa = sayfa
        let metin = metinler[i]
        let depo = self.depo
        // Hızlı sayfa çevirmede yazımlar sırayla: diskte son sayfa kalır.
        let onceki = sayfaKaydi
        sayfaKaydi = Task {
            await onceki?.value
            try? await depo.kaydet(metin)
        }
    }

    /// Kenar çubuğundaki "Oku": açık metin yoksa en son eklenene, o da yoksa Kitaplık'a gider.
    func okuyaGit() {
        if bolum.okuMu { return }
        if let ilk = metinler.first { bolum = .oku(ilk.id) } else { bolum = .kitaplik }
    }

    // MARK: Kelime kartı

    func kartAc(_ anahtar: KelimeAnahtari, tur: SozcukTuru, cumle: String) async {
        acikKart = anahtar
        kartHatasi = nil
        kartIstegi = KartIstegi(anahtar: anahtar, tur: tur, cumle: cumle)
        do {
            let kayit = try await servis.ac(anahtar, tur: tur, cumle: cumle)
            kelimeler[anahtar] = kayit
            // "N yeni ev" yalnız açılabilen kartları sayar; her kelime bir kez.
            if !oturumKelimeleri.contains(anahtar) { oturumKelimeleri.append(anahtar) }
        } catch is CancellationError {
            return
        } catch let h as YZHatasi {
            if acikKart == anahtar { kartHatasi = KartHatasi(h) }
        } catch {
            if acikKart == anahtar { kartHatasi = .genel }
        }
    }

    /// Kart hatasından sonra "Yeniden dene": aynı kelime, tür ve cümleyle.
    func kartYenidenDene() async {
        guard let i = kartIstegi, acikKart == i.anahtar else { return }
        await kartAc(i.anahtar, tur: i.tur, cumle: i.cumle)
    }

    /// Ekran görüntüsü: kartı servise gitmeden açar (içerik bellekteki kayıttan gelir).
    func kartGoster(_ anahtar: KelimeAnahtari, tur: SozcukTuru) {
        kartIstegi = KartIstegi(anahtar: anahtar, tur: tur, cumle: "")
        kartHatasi = nil
        acikKart = anahtar
    }

    func kartKapat() {
        acikKart = nil
        kartHatasi = nil
    }

    /// Yeni bir çizim ister; önceki çizim kaybolmaz.
    func yenidenCiz(_ anahtar: KelimeAnahtari) async {
        guard let anlam = kelimeler[anahtar]?.kart?.anlam else { return }
        await kuyruk.iste(.kelime(anahtar, anlam: anlam), yenidenCiz: true)
    }

    func cizimDurumu(_ isi: CizimIsi) -> CizimDurumu { cizimDurumlari[isi] ?? .yok }

    // MARK: Kuyruk akışı ve ağ

    private func dinle() {
        let akis = kuyruk.guncellemeler
        dinleyici = Task { [weak self] in
            for await (isi, durum) in akis {
                guard let self else { return }
                self.durumGeldi(isi, durum)
            }
        }
    }

    private func durumGeldi(_ isi: CizimIsi, _ durum: CizimDurumu) {
        cizimDurumlari[isi] = durum
        if case .hazir = durum, case .kelime(let anahtar, _) = isi {
            Task { [weak self] in
                guard let self else { return }
                self.kelimeler[anahtar] = await self.depo.kelime(anahtar)
            }
        }
    }

    /// Ağ yeniden ulaşılabilir olunca bağlantı bekleyen çizimler sıraya döner.
    /// İzole olmayan bağlamda kurulur: işleyici arka kuyrukta çağrılır.
    nonisolated private static func agIsleyicisi(_ kuyruk: CizimKuyrugu) -> @Sendable (NWPath) -> Void {
        { yol in
            guard yol.status == .satisfied else { return }
            Task { await kuyruk.baglantiGeldi() }
        }
    }
}
#endif
