#if os(macOS)
import AppKit
import Foundation
import Network
import Observation
import PlaatjeCore

/// Kenar çubuğunun seçilebilir bölümleri.
enum Bolum: Hashable, Sendable {
    case oku(UUID)
    case kitaplik
    case koy
    /// Günün hikâyesi (Plan 4).
    case hikaye
    /// Akşam yürüyüşü (köyden açılır).
    case yuruyus

    var okuMu: Bool {
        if case .oku = self { return true }
        return false
    }
}

/// Açık çeviri baloncuğu (K6): sağ tıkla "Cümleyi çevir" denen cümle. Yalnız istenince açılır; kart açılınca,
/// sayfa çevrilince, Asıl/Kolay değişince, Esc'te, kâğıtta boş yere tıklanınca ve Oku'dan çıkılınca kapanır.
struct AcikCeviri: Equatable, Sendable {
    /// Tıklanan sözcüğün belirteç sırası (baloncuk onun satırına çapalanır).
    let parca: Int
    /// Cümlenin belirteç aralığı (`paragrafCumlesi`, R3-34): vurgu bu aralıktaki sözcük ve noktalamalarda.
    let aralik: ClosedRange<Int>
    let cumle: String
    /// Açıldığı metnin kimliği (`belirtecKimligi`): gösterilen sürüm değişince (Asıl ↔ Kolay, arkadan gelen
    /// kolay sayfa) aralık ve çapa başka sözcükleri gösterir; sayfa bu yüzden baloncuğu kapatır.
    let kaynak: UInt64
    var durum: Durum

    enum Durum: Equatable, Sendable {
        case yukleniyor
        case hazir(String)
        case not(SakinNot)
    }
}

/// Bir devamı yalnız ilk sonuçla sürdürür (yeniden açma: tamamlanma ya da süre sınırı, hangisi önce gelirse).
final class BirKezDevam: @unchecked Sendable {
    private let kilit = NSLock()
    private var devam: CheckedContinuation<Bool, Never>?

    init(_ devam: CheckedContinuation<Bool, Never>) { self.devam = devam }

    func bitir(_ sonuc: Bool) {
        let d: CheckedContinuation<Bool, Never>? = kilit.withLock {
            let d = devam
            devam = nil
            return d
        }
        d?.resume(returning: sonuc)
    }
}

/// Kuyruğun ve servisin çağrı anında okuduğu gönderici; ayarlar kaydedilince değişir.
final class GondericiKutusu: @unchecked Sendable {
    private let kilit = NSLock()
    private var gonderici: (any MesajGonderici)?

    func al() -> (any MesajGonderici)? { kilit.withLock { gonderici } }
    func koy(_ yeni: (any MesajGonderici)?) { kilit.withLock { gonderici = yeni } }
}

/// Uygulamanın tek durum nesnesi. Kuyruğun `guncellemeler` akışının tek tüketicisidir ve
/// onu `cizimDurumlari`na yansıtır.
@MainActor @Observable
final class UygulamaDurumu {
    let depo: Depo
    let kuyruk: CizimKuyrugu
    let servis: KelimeServisi
    /// Sayfa kolaylaştırma (K4, K5): önbellek, uçuştaki işler; yeni kolay sayfalar yüzde önbelleğine gider.
    let kolayServisi: KolayServisi
    /// Öğrenme verisinin tek sahibi; her değişiklik onun yöntemlerinden geçer (R2-28).
    let ogrenme: OgrenmeDefteri
    /// Cümle çevirileri (K6): önbellek ve uçuştaki isteklerin birleştirilmesi.
    let ceviriler: CeviriDefteri
    /// Günün hikâyesinin tek sahibi (Plan 4, K4): `hikaye.json` her değişiklikte onun yöntemlerinden geçer.
    let hikaye: HikayeDefteri
    /// Yüzdelerin sayfa sayımları (I3): çözüm dosyaları metin başına bir kez okunur, yeni sayfalar
    /// servisten gelir; sinyal sonrası yeniden hesap diske gitmez.
    @ObservationIgnored private let anlayisOnbellegi: AnlayisOnbellegi

    var metinler: [Metin] = []
    /// Kitaplık'ın getirme kartındaki satır içi not (yapıştırma, bırakma, e-kitap ve silme hataları; R4-18).
    /// Durumda durur: Kitaplık'tan çıkıp dönünce ve arkadan biten bir e-kitap açılışında da görünür; ekran
    /// görüntüsü onu `ekranKitaplikNotuGoster` ile zorlar.
    var kitaplikNotu: String? = nil
    /// Şu an okunan (bırakılmış) e-kitap sayısı: sıfırdan büyükken getirme kartı "E-kitap açılıyor…" der.
    var acilanKitap = 0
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
    /// Bağlantı geri geldiğinde artar (ağ yolu açıldı ya da bağlantı beklerken bir çizim başardı). Oku sayfası
    /// bağlantı yüzünden çözülemediyse bunu izleyip kendiliğinden yeniden dener.
    private(set) var baglantiSurumu = 0
    /// Bağlantı yüzünden yarım kalan bir iş var (kart, sayfa ya da çizim): kuyruktaki bir başarı da
    /// "bağlantı döndü" sayılır.
    @ObservationIgnored var baglantiBekleniyor = false

    // MARK: Öğrenme durumu

    /// Sıklık listesi; dosya yoksa ya da okunamazsa nil (tarama gösterilmez, yüzde yalnız kayıtlarla).
    private(set) var siklik: SiklikListesi? = nil
    /// Defterin son anlık görüntüsü; değişince `ogrenmeSurumu` artar.
    private(set) var anlik: OgrenmeAnligi = .bos {
        didSet { if anlik != oldValue { ogrenmeSurumu &+= 1 } }
    }
    /// Oku sayfası resim boyutlarını (durumlara göre) yalnız bu değişince yeniden kurar.
    private(set) var ogrenmeSurumu = 0
    /// Metin başına anlayış yüzdesi (yalnız önbellekteki sayfa çözümleriyle).
    private(set) var metinAnlayislari: [UUID: MetinAnlayisi] = [:]
    /// Ekran modu: bölümlü kitapların anlayışı kısmi gösterilir (`ekranKitapKismiGoster`).
    @ObservationIgnored private var ekranKitapKismi = false
    /// Metin başına kolay yüzde (R3-5): kolay sayfası olan sayfalarda kolay çözüm, öbürlerinde asıl çözüm.
    /// Hiç kolay sayfası olmayan metin burada yoktur (Kitaplık'ta seçim satırı görünmez).
    private(set) var kolayAnlayislari: [UUID: MetinAnlayisi] = [:]
    /// Köyde evi olan kelimeler (en yeni önce) ve köyün gece örtüsü (en çok 0,25).
    private(set) var koy: [KoyKelimesi] = []
    private(set) var koyKaranlik: Double = 0
    /// Uzak şehirdeki kelime sayısı (`sehirSayisi`): şehrin yanan pencereleri ve kenar çubuğu toplamı.
    private(set) var koySehir = 0
    /// Süren akşam yürüyüşü (`yuruyusuBaslat`); köye dönünce nil.
    var yuruyus: AksamYuruyusu? = nil
    /// Bu yürüyüşte "Hatırladım" ile yakılan lambalar: köye dönünce bu evler amber parıltıyla yanar.
    @ObservationIgnored private var yuruyusteYananlar: Set<KelimeAnahtari> = []
    /// İlk açılış taramasının durumu (R2-18); `baslat()`'ta kurulur.
    var taramaDurumu: TaramaDurumu = .bekliyor
    /// Öğrenme defteri açıldı mı. Kapalıyken (kelimeler ya da öğrenme verisi okunamadı) okuma sürer,
    /// sinyaller yazılmaz, tarama önerilmez ve tarama durumu ayara yazılmaz.
    private(set) var ogrenmeAcik = false
    /// İlk açılış gösterilmeli mi. Ekran modunda İlk açılış yalnız `ilk-*` bayrağıyla gelir (Görev 13).
    var taramaGerekli: Bool {
        yuklendi && !ekranModu
            && taramaGosterilir(durum: taramaDurumu, listeVar: siklik != nil, defterAcik: ogrenmeAcik)
    }
    /// İlk açılışın 40 kelimesi: kapı açılınca bir kez seçilir (`taramayiHazirla`).
    private(set) var taramaKelimeleri: [TaramaKelimesi] = []
    /// Taramada işaretlenen kelimeler (yalnız bellekte; "Bitti"de deftere gider).
    var taramaIsaretliler: Set<String> = []
    /// Biten taramanın sonucu: "Köyümü kur" ya da "Önce bir metin getireyim"e dek İlk açılış sonuçla
    /// açık kalır (tarama durumu artık `tamamlandi` olsa da).
    private(set) var taramaSonucu: TaramaSonucu? = nil
    /// Ekran görüntüsü: `ilk-tarama` / `ilk-sonuc` bayrağı İlk açılışı bellekte gösterir.
    private(set) var ekranIlk = false
    /// İlk açılış tam pencere gösteriliyor mu (kenar çubuğu yok).
    var ilkAcilisGorunur: Bool { taramaGerekli || taramaSonucu != nil || ekranIlk }
    /// Ayarlar'daki "Taramayı yeniden yap" açık mı. Örnek ve ekran modunda salt okunur.
    var taramaYenilenebilirMi: Bool {
        !ekranModu && !ornekModu
            && taramaYenilenebilir(durum: taramaDurumu, listeVar: siklik != nil, defterAcik: ogrenmeAcik)
    }
    /// Sinyaller sırayla yazılır: hızlı art arda gelen sinyaller deftere geliş sırasıyla ulaşır.
    @ObservationIgnored private var sinyalGorevi: Task<Void, Never>? = nil
    /// Açık metnin bütün sayfalarını çözen tek arka plan işi (K11).
    @ObservationIgnored private var cozdurmeGorevi: Task<Void, Never>? = nil
    /// Süren çözdürme işinin metni ve aralığı (`butunSayfalariCozdur`); iş yoksa ya da bittiyse nil.
    @ObservationIgnored private var cozdurmeAraligi: (UUID, Range<Int>)? = nil
    /// Durumlar değişince yüzdeleri biraz sonra bir kez yeniden hesaplayan iş.
    @ObservationIgnored private var anlayisGorevi: Task<Void, Never>? = nil
    /// Üst üste gelen yenilemelerden yalnız en sonuncusu sonucunu yazar.
    @ObservationIgnored private var anlikSirasi = 0
    /// Bir sonraki 04:00 gün sınırında anlık görüntüyü yenileyen iş (`gunSiniriniKur`).
    @ObservationIgnored private var gunSiniriGorevi: Task<Void, Never>? = nil
    /// "Akşam yürüyüşü" basıldı, anlık görüntü tazeleniyor: ikinci basış yok sayılır.
    @ObservationIgnored private var yuruyusHazirlaniyor = false
    @ObservationIgnored private var anlayisSirasi = 0
    /// Açık metnin çözdürmesinde yüzdeyi en son yenileten çözülmüş sayfa sayısı.
    @ObservationIgnored private var sonIlerleme = 0

    @ObservationIgnored private let gondericiKutusu: GondericiKutusu
    @ObservationIgnored private let agIzleyici = NWPathMonitor()
    @ObservationIgnored private var dinleyici: Task<Void, Never>? = nil
    /// Sınır değişiklikleri sırayla uygulanır: son tıklama en son uygulanır.
    @ObservationIgnored private var sinirGorevi: Task<Void, Never>? = nil
    @ObservationIgnored private var sayfaKaydi: Task<Void, Never>? = nil
    /// Bağlantı yüzünden boş kalan açık kartın geri çekilen kendiliğinden yeniden denemesi.
    @ObservationIgnored private var kartYoklamasi: Task<Void, Never>? = nil
    /// Ekran görüntüsü modunda Anahtar Zinciri'ne dokunulmaz.
    @ObservationIgnored let ekranModu: Bool
    /// `--ornek`: açılışta örnek kitaplık kurulur; Anahtar Zinciri okunmaz, istemci kurulmaz
    /// (ağa hiç çıkılmaz). Kenar çubuğu bağlantı notu yerine örnek notunu gösterir.
    enum OrnekKurulumu: Equatable, Sendable {
        /// Çizim klasörü bulunamadıysa nil: kitaplık boş açılır, kenar çubuğu bunu notla söyler.
        /// `kalabalik`: ekran görüntüsü için köye ek kelime sayısı (`--ornek-kalabalik`).
        case kur(svgKlasoru: URL?, kalabalik: Int? = nil)
    }
    @ObservationIgnored let ornek: OrnekKurulumu?
    var ornekModu: Bool { ornek != nil }

    // MARK: Dinle

    /// Sesli okuma ve kartın sesi (ekran modunda sessiz motorla; örnek ve ekran modunda ses ve hız
    /// yalnız bellekte).
    let seslendirici: Seslendirici
    /// Açık ses rehberi katmanı (Hollandaca ses yokken Dinle ya da kartın ses düğmesi açar).
    var sesRehberiYeri: SesRehberiYeri? = nil
    /// `--ornek` kurulamadıysa (çizim klasörü yok ya da yazma hatası) kenar çubuğu bunu sakin bir notla söyler.
    private(set) var ornekKurulamadi = false

    // MARK: Yedek

    /// Veri kökü (`Depo`'nunki): geri yükleme kökün kardeşine hazırlanır.
    @ObservationIgnored let veriKoku: URL
    /// Bu açılışta bekleyen geri yüklemenin sonucu (`bekleyeniUygula`; R3-2: yalnız takas alındısıyla
    /// "yüklendi"). Kitaplık'ın üstündeki açılış şeridi bunu bir kez gösterir; kapatılınca nil.
    var geriYuklemeSonucu: GeriYukleme.Sonuc? = nil
    /// Veri klasörü yokken doğrulanmış güvenlik yedeğine dönüldü (R3-39): açılış şeridi önce bunu söyler.
    var kurtarilanGuvenlikYedegi: URL? = nil
    /// Geri yükleme onay katmanının özeti (`yedegiHazirla`'dan sonra); katman yalnız bu doluyken açıktır.
    var geriYuklemeOnayi: YedekOzeti? = nil
    /// Yedek hazırlandı ama yeni süreç açılamadı: yükleme bir sonraki açılışta yapılır (Veri sekmesi notu).
    var yenidenAcilamadi = false
    /// Dosya menüsünün isteği: Ayarlar Veri sekmesinde açılır; sekme akışı başlatıp isteği siler.
    var veriIstegi: VeriIstegi? = nil
    enum VeriIstegi: Equatable, Sendable { case disaAktar, geriYukle }
    /// Okunup doğrulanmış, onay bekleyen yedek.
    @ObservationIgnored private var secilenYedek: Yedek? = nil

    init(kok: URL, ekranModu: Bool = false, ornek: OrnekKurulumu? = nil) throws {
        let kutu = GondericiKutusu()
        let ayar = Ayarlar.oku()
        let d = try Depo(kok: kok)
        let k = CizimKuyrugu(depo: d, gonderici: { kutu.al() },
                             eszamanli: ayar.eszamanli, gunlukSinir: ayar.gunlukSinir)
        depo = d
        kuyruk = k
        let onbellek = AnlayisOnbellegi(depo: d)
        anlayisOnbellegi = onbellek
        let kelimeServisi = KelimeServisi(depo: d, gonderici: { kutu.al() }, kuyruk: k, anlayis: onbellek)
        servis = kelimeServisi
        kolayServisi = KolayServisi(depo: d, gonderici: { kutu.al() }, kelimeServisi: kelimeServisi,
                                    anlayis: onbellek)
        // Gün anahtarları saat dilimi değişince (yolculuk) de doğru kalsın.
        ogrenme = OgrenmeDefteri(depo: d, takvim: .autoupdatingCurrent)
        ceviriler = CeviriDefteri(depo: d, gonderici: { kutu.al() })
        hikaye = HikayeDefteri(depo: d)
        gondericiKutusu = kutu
        veriKoku = kok
        self.ekranModu = ekranModu
        self.ornek = ornek
        let motor: any KonusmaMotoru = ekranModu
            ? SahteKonusmaMotoru(ornek: Baslatma.simdiki.sesler ?? .premium) : AVKonusmaMotoru()
        seslendirici = Seslendirici(motor: motor, kalici: !ekranModu && ornek == nil)
        SVGRasterlestirici.ortak.baglan(depo: d, veriKoku: kok)
        dinle()
        agIzleyici.pathUpdateHandler = Self.agIsleyicisi(k) { [weak self] in self?.baglantiDondu() }
        agIzleyici.start(queue: DispatchQueue(label: "app.plaatje.ag"))
    }

    // MARK: Açılış ve ayarlar

    /// Açılışta bir kez: ayarları uygular (kuyruğu başlatır), metinleri ve kelimeleri yükler, sıklık
    /// listesini ve öğrenme defterini açar, tarama durumunu kurar; yüzdeler arka planda hesaplanır.
    func baslat() async {
        guard !yuklendi else { return }
        // Hikâye defteri kuyruktan önce açılır (R4-4): kuyruk geçerli hikâyeyi öğrenmeden hiçbir kare başlamaz;
        // defter kapalıysa `nil` bildirilir, eski kare işleri bırakılır. Ekran ve örnek modunda gerçek kuyruğa
        // hikâye bildirilmez (bildirim kare klasörünü yaratır; R4-16).
        _ = await hikaye.yukle()
        let gecerliHikaye = ekranModu || ornekModu ? nil : await hikaye.dosya().gecerli?.id
        await kuyruk.hikayeyiBildir(gecerliHikaye)
        await ayarlariUygula()
        // Liste örnekten önce: kalabalık örnek köy kelimelerini ondan alır.
        siklik = await Self.siklikYukle()
        if case .kur(let svgKlasoru, let kalabalik)? = ornek { await ornegiKur(svgKlasoru, kalabalik: kalabalik) }
        metinler = await depo.metinler()
        // Kelimeler fırlatan okumayla gelir: okunamazsa defter hiç yüklenmez, geçiş boş listeyle
        // yazılmaz (R2-31). Defter açılamazsa okuma öğrenmesiz sürer.
        let acilis = await ogrenme.ac()
        kelimeler = acilis.kelimeler
        ogrenmeAcik = acilis.acik
        if let hata = acilis.hata { Self.gunluk("\(hata); okuma öğrenmesiz sürüyor") }
        await anligiYenile()
        // Örnek ve ekran modunda gerçek ayara bakılmaz ve yazılmaz (kullanıcının taraması korunur).
        // Defter kapalıysa kayıtlı durum korunur ve hiçbir şey yazılmaz.
        let kendiAyari = !ekranModu && !ornekModu
        let tarama = taramaAcilisi(defterAcik: ogrenmeAcik,
                                   kayitli: kendiAyari ? Ayarlar.oku().taramaDurumu : nil,
                                   tarama: anlik.tarama)
        taramaDurumu = tarama.durum
        if kendiAyari && tarama.ayaraYazilir {
            var ayar = Ayarlar.oku()
            ayar.taramaDurumu = taramaDurumu
            ayar.yaz()
        }
        // Aynı ana aktör adımında (arada `await` yok): `yuklendi` görünür olduğunda İlk açılış kararı
        // ve kelimeleri hazırdır; ara kare çizilmez (R2-34).
        yuklendi = true
        taramayiHazirla()
        // Ekran görüntüsünde yüzde görüntüden önce hazır olsun; gerçek açılışta beklenmez.
        if ekranModu { await anlayislariHesapla() } else { Task { await anlayislariHesapla() } }
        // Açık kalan uygulamada akşam 04:00'te yenilenir (ekran görüntüsü kararlı kalsın diye orada yok).
        if !ekranModu { gunSiniriniKur() }
        // Hikâye (K1): diskteki hikâye ve kareleri belleğe gelir, yarım kareler sürer; sonra arka planda denetim.
        await hikayeyiSurdur()
        Task { await hikayeyiDenetle() }
    }

    /// Sıklık listesini ana iş parçacığı dışında okur. Yoksa, okunamazsa ya da tarama kuramayacak kadar
    /// bozuksa nil (günlüğe bir satır).
    private static func siklikYukle() async -> SiklikListesi? {
        guard let url = SiklikKlasoru.url() else {
            gunluk("sıklık listesi bulunamadı; tarama gösterilmez")
            return nil
        }
        do {
            let liste = try await Task.detached(priority: .userInitiated) { () throws -> SiklikListesi? in
                let l = try SiklikListesi.yukle(url)
                return Tarama.listeYeterli(l) ? l : nil
            }.value
            if liste == nil { gunluk("sıklık listesi boş ya da bozuk; tarama gösterilmez") }
            return liste
        } catch {
            gunluk("sıklık listesi okunamadı (\(error)); tarama gösterilmez")
            return nil
        }
    }

    /// Örnek kitaplığı (boş geçici) depoya yazar. Ağ kullanılmaz; hata yalnız günlüğe gider.
    private func ornegiKur(_ svgKlasoru: URL?, kalabalik: Int?) async {
        guard let svgKlasoru else {
            FileHandle.standardError.write(Data("Plaatje: örnek çizimler bulunamadı; kitaplık boş açılıyor.\n".utf8))
            ornekKurulamadi = true
            return
        }
        do {
            try await OrnekVeri.kur(depo: depo, svgKlasoru: svgKlasoru)
            try await OrnekVeri.ogrenmeKur(depo: depo)
            try await OrnekVeri.okumaAraclariKur(depo: depo)
            // Tuvaldeki hikâye: defter açılışta boş kökü okudu, örnek hikâyeyle yeniden yüklenir.
            try await OrnekVeri.hikayeKur(depo: depo, svgKlasoru: svgKlasoru)
            _ = await hikaye.yukle()
            if let kalabalik {
                if let siklik {
                    try await OrnekVeri.kalabalikKur(depo: depo, siklik: siklik, sayi: kalabalik, simdi: Date())
                } else {
                    Self.gunluk("sıklık listesi yok; kalabalık örnek köy kurulmadı")
                }
            }
        } catch {
            FileHandle.standardError.write(Data("Plaatje: örnek kitaplık kurulamadı (\(error)).\n".utf8))
            ornekKurulamadi = true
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

    /// Boş metni yok sayar (nil döner). Kayıt hatası `DepoHatasi` olarak fırlatılır. `baslik` verilirse ilk
    /// satırın yerine o kullanılır (60 karakter kuralıyla); `adres` web bağlantısının adresidir.
    @discardableResult
    func metinEkle(_ ham: String, kaynak: MetinKaynagi, baslik: String? = nil,
                   adres: String? = nil) async throws -> Metin? {
        guard let metin = metinOlustur(ham, kaynak: kaynak, baslik: baslik, adres: adres) else { return nil }
        try await depo.kaydet(metin)
        metinler.insert(metin, at: 0)
        return metin
    }

    /// Okunmuş e-kitabı (`epubMetni`) kaydeder ve Kitaplık'ın başına koyar. Kayıt hatası `DepoHatasi` olarak
    /// fırlatılır. Bundan sonra konumu yalnız `konumlar/<UUID>.json`'a yazılır (`metniKaydet`, R4-19).
    func kitapEkle(_ metin: Metin) async throws {
        try await depo.kaydet(metin)
        metinler.insert(metin, at: 0)
    }

    /// Ekran görüntüsü: Kitaplık notunu bellekte kurar (`kitaplik-epub-hata`; R4-18). Yalnız ekran modunda.
    func ekranKitaplikNotuGoster(_ not: String) {
        guard ekranModu else { return }
        kitaplikNotu = not
    }

    /// Ekran görüntüsü (Görev 9 m8): bölümlü kitaplar son bölümü çözülmemiş gibi görünür, R4-19'un
    /// "çözülen bölümlere göre" notu `oku-kitap*` ve Kitaplık çekimlerine girer. Yalnız ekran modunda ve
    /// bellekte; zorlama her `anlayislariHesapla`'da yeniden uygulanır (Oku'nun bölüm çözümü sonrası da, R4-6).
    func ekranKitapKismiGoster() async {
        guard ekranModu else { return }
        ekranKitapKismi = true
        await anlayislariHesapla()
    }

    /// Metni, sayfa çözümlerini ve kolay sayfalarını siler; kelimeler ve resimler kalır (başka metinlerde
    /// de görünürler). Yüzdeleri (asıl ve kolay) de unutulur (R3-5).
    func metinSil(_ id: UUID) async throws {
        // İlk `await`'ten önce: bu arada sıraya giren metin yazımı ve kolay sayfa onu geri getirmesin; süren
        // yüzde hesabı silinen metni geri yazmasın.
        silinenler.insert(id)
        anlayisSirasi &+= 1
        await sayfaKaydi?.value
        do {
            try await depo.sil(metin: id)
        } catch {
            // Silinemedi: metin yerinde kalır, yazımları yeniden serbest.
            silinenler.remove(id)
            throw error
        }
        metinler.removeAll { $0.id == id }
        metinAnlayislari[id] = nil
        kolayAnlayislari[id] = nil
        kolayBellek = kolayBellek.filter { $0.key.metin != id }
        await anlayisOnbellegi.unut(id)
        // Silme yüzünden bırakılan süren hesabın öbür metinlere ait sonucu biraz sonra yeniden gelir.
        anlayislariYakinda()
        if bolum == .oku(id) { bolum = .kitaplik }
    }

    /// Okunan sayfayı `Metin.sonSayfa` olarak saklar (bellekte hemen, diskte arkadan). Kayıt
    /// hatası okumayı durdurmaz: yalnız bir sonraki açılış ilk sayfadan başlar.
    func sonSayfaKaydet(_ id: UUID, sayfa: Int) {
        guard let i = metinler.firstIndex(where: { $0.id == id }),
              metinler[i].sayfalar.indices.contains(sayfa), metinler[i].sonSayfa != sayfa else { return }
        metinler[i].sonSayfa = sayfa
        metniKaydet(id)
    }

    /// Asıl / Kolay seçimi (Oku'daki denetim, ⌘K ve Kitaplık kartı; K5, R3-10): bellekte hemen değişir,
    /// diske `sonSayfa` ile aynı yazma zincirinden gider.
    func kolayGorunumu(_ id: UUID, _ acik: Bool) {
        guard let i = metinler.firstIndex(where: { $0.id == id }), (metinler[i].kolayGorunum == true) != acik
        else { return }
        metinler[i].kolayGorunum = acik
        // Baloncuğun cümlesi öbür sürümde yok.
        ceviriyiKapat()
        metniKaydet(id)
    }

    /// Silinmekte ya da silinmiş metinler: yazma zinciri ve arkadan biten kolaylaştırma onlara dokunmaz.
    @ObservationIgnored private var silinenler: Set<UUID> = []

    /// Metnin tek yazma zinciri (R3-10): yazımlar sırayla gider ve her görev çalıştığı anda `metinler`'deki
    /// güncel kaydı yazar (yakalanmış eski bir kopyayı değil). Böylece art arda gelen `sonSayfa` ve
    /// `kolayGorunum` değişiklikleri birbirini ezmez; silinen metin yeniden yazılmaz.
    /// Bölümlü metinde (e-kitap) bütün kitap yerine yalnız küçük konum kaydı yazılır (R4-19); `Depo.metinler()`
    /// onu açılışta metnin üstüne uygular.
    private func metniKaydet(_ id: UUID) {
        let depo = self.depo
        let onceki = sayfaKaydi
        sayfaKaydi = Task { [weak self] in
            await onceki?.value
            guard let self, !self.silinenler.contains(id),
                  let metin = self.metinler.first(where: { $0.id == id }) else { return }
            if metin.bolumler != nil {
                try? await depo.konumKaydet(MetinKonumu(sonSayfa: metin.sonSayfa, kolayGorunum: metin.kolayGorunum),
                                            metin: metin.id)
            } else {
                try? await depo.kaydet(metin)
            }
        }
    }

    // MARK: Web bağlantısı

    /// Kitaplık'taki bağlantı alanının durumu.
    enum BaglantiDurumu: Equatable, Sendable {
        case bos
        /// Sayfa indiriliyor: alan salt okunur, yanında küçük ilerleme.
        case indiriliyor(URL)
        /// Satır içi hata satırındaki not (`iceAlmaNotu`).
        case hata(String)
        /// Bağlantı yok: alan dolu kalır; bağlantı gelince ya da 60 sn sonra kendiliğinden yeniden denenir.
        case bekliyor(URL)
    }

    private(set) var baglantiDurumu: BaglantiDurumu = .bos
    /// Bağlantı alanının metni. Durum nesnesinde durur: Kitaplık'tan çıkıp dönünce bekleyen adres yerinde kalır.
    private(set) var baglantiAlani = ""
    @ObservationIgnored private var baglantiGorevi: Task<Metin?, Never>? = nil
    /// `.bekliyor`un kendiliğinden yeniden denemesi (60 sn; bağlantı dönerse daha önce).
    @ObservationIgnored private var baglantiYoklamasi: Task<Void, Never>? = nil
    /// Her yeni indirmede artar: eski indirmenin geç gelen sonucu durumu değiştirmez.
    @ObservationIgnored private var baglantiSirasi = 0

    /// Kullanıcı alana yazdı: bekleyen yeniden deneme ve eski not bırakılır (not başka bir adres içindi).
    /// İndirilirken alan salt okunurdur.
    func baglantiAlaniniYaz(_ yeni: String) {
        guard yeni != baglantiAlani else { return }
        if case .indiriliyor = baglantiDurumu { return }
        baglantiAlani = yeni
        switch baglantiDurumu {
        case .hata, .bekliyor:
            baglantiIsleriniBirak()
            baglantiDurumu = .bos
        case .bos, .indiriliyor:
            break
        }
    }

    /// Başka bir ekleme (metin yapıştırma, dosya bırakma) başladı: eski bağlantı hatası satırdan kalkar.
    /// Bağlantı bekleyen adres kalır (kendiliğinden yeniden deneme sürer).
    func baglantiHatasiniKapat() {
        if case .hata = baglantiDurumu { baglantiDurumu = .bos }
    }

    /// Alandaki (ya da yapıştırılan, bırakılan) adresin sayfasını indirir, ana metnini Kitaplık'a ekler ve
    /// eklenen metni döndürür; alan temizlenir. Geçersiz adres ve indirme hataları satır içi not olur;
    /// bağlantı yoksa `.bekliyor` (hata penceresi hiçbir zaman yok). Ekran ve örnek modunda ağa çıkılmaz:
    /// hiçbir şey yapmaz (örnekte alan zaten kapalı).
    func baglantiEkle(_ girdi: String) async -> Metin? {
        guard !ekranModu, !ornekModu else { return nil }
        baglantiIsleriniBirak()
        guard let url = baglantiAdresi(girdi) else {
            baglantiDurumu = .hata(iceAlmaNotu(.gecersizAdres))
            return nil
        }
        // Yapıştırılan ya da bırakılan adres de alanda görünür (ilerleme onun yanında); yazılan adres tam
        // biçimine (`https://` ekli) gelir.
        baglantiAlani = url.absoluteString
        return await indirmeyiBaslat(url).value
    }

    /// Ekran görüntüsü: alanı ve durumu ağa çıkmadan bellekte kurar.
    func ekranBaglantiGoster(alan: String, durum: BaglantiDurumu) {
        guard ekranModu else { return }
        baglantiIsleriniBirak()
        baglantiAlani = alan
        baglantiDurumu = durum
    }

    private func baglantiIsleriniBirak() {
        baglantiGorevi?.cancel()
        baglantiGorevi = nil
        baglantiYoklamasi?.cancel()
        baglantiYoklamasi = nil
        baglantiSirasi &+= 1
    }

    /// Durumu `.indiriliyor` yapar ve indirmeyi iptal edilebilir bir görevde başlatır (eşzamanlı: arada
    /// alana yazılamaz, sıra kayamaz).
    private func indirmeyiBaslat(_ url: URL) -> Task<Metin?, Never> {
        let sira = baglantiSirasi
        baglantiDurumu = .indiriliyor(url)
        let gorev = Task { [weak self] () -> Metin? in
            await self?.sayfayiAl(url, sira: sira)
        }
        baglantiGorevi = gorev
        return gorev
    }

    private func sayfayiAl(_ url: URL, sira: Int) async -> Metin? {
        let sonuc: WebSonucu
        do throws(IceAlmaHatasi) {
            sonuc = try await WebIceAlma.al(url, tasiyici: URLSessionWebTasiyici(), gonderici: gondericiKutusu.al())
        } catch {
            // İptal edilen indirme `.baglantiYok` olarak döner: bırakılmış ya da yerini yenisine vermiş indirme
            // hiçbir not göstermez.
            guard !Task.isCancelled, sira == baglantiSirasi else { return nil }
            if error == .baglantiYok {
                baglantiDurumu = .bekliyor(url)
                baglantiBekleniyor = true
                baglantiYoklamasiKur(sira: sira)
            } else {
                baglantiDurumu = .hata(iceAlmaNotu(error))
            }
            return nil
        }
        guard !Task.isCancelled, sira == baglantiSirasi else { return nil }
        let baslik: String?, metni: String, adres: URL
        switch sonuc {
        case .metin(let b, let m, let a): (baslik, metni, adres) = (b, m, a)
        }
        do {
            guard let metin = try await metinEkle(metni, kaynak: .baglanti, baslik: baslik,
                                                  adres: adres.absoluteString) else {
                if sira == baglantiSirasi { baglantiDurumu = .hata(iceAlmaNotu(.metinYok)) }
                return nil
            }
            // Kayıt sürerken alan başka bir adrese geçtiyse (yapıştırma, bırakma) o alan ve durumu kalır.
            if sira == baglantiSirasi {
                baglantiDurumu = .bos
                baglantiAlani = ""
            }
            return metin
        } catch {
            if sira == baglantiSirasi { baglantiDurumu = .hata("Metin kaydedilemedi. Diskte yer olduğundan emin ol.") }
            return nil
        }
    }

    /// Genel kısıt: not açık kaldıkça `SakinNotlar.yenidenDenemeSuresi` sonra bir kez yeniden dener; bağlantı
    /// daha önce dönerse `baglantiDondu` dener ve bu bekleme bırakılır (hangisi önce gelirse, bir kez).
    private func baglantiYoklamasiKur(sira: Int) {
        baglantiYoklamasi?.cancel()
        baglantiYoklamasi = Task { [weak self] in
            try? await Task.sleep(for: SakinNotlar.yenidenDenemeSuresi)
            guard !Task.isCancelled, let self else { return }
            self.baglantiyiKendiligindenDene(sira: sira)
        }
    }

    /// Alan hâlâ aynı adresi bekliyorsa onu yeniden indirir. Başarıda metin Kitaplık'a eklenir (okuyucu
    /// kendiliğinden açılmaz: kullanıcı o sırada başka bir şey okuyor olabilir).
    private func baglantiyiKendiligindenDene(sira: Int) {
        guard sira == baglantiSirasi, case .bekliyor(let url) = baglantiDurumu else { return }
        baglantiIsleriniBirak()
        _ = indirmeyiBaslat(url)
    }

    // MARK: İlk açılış

    /// Kapı açıksa (`taramaGerekli`) ve kelimeler henüz seçilmediyse 40 kelimeyi bir kez seçer.
    private func taramayiHazirla() {
        guard taramaGerekli, taramaKelimeleri.isEmpty, let siklik else { return }
        var uretec = SystemRandomNumberGenerator()
        taramaKelimeleri = Tarama.kelimeler(liste: siklik, uretec: &uretec)
        taramaIsaretliler = []
    }

    /// "Bitti, tahmini göster": sonucu hesaplar, deftere yazar (`taramaKaydet`: önce `ogrenme.json`,
    /// sonra `tarama.json`) ve en son tarama durumunu ayara yazar (R2-19). Sonuç ekranda kalır.
    /// Yazma başarısızsa sonuç yine gösterilir, durum yalnız bu oturum için `tamamlandi` olur: ayar
    /// yazılmaz, bir sonraki açılış `tarama.json` olmadığından taramayı yeniden önerir. Ekran modunda ve
    /// defter kapalıyken hiçbir şey yazılmaz.
    @discardableResult
    func taramayiBitir(bilinenler: Set<String>) async -> TaramaSonucu {
        let sonuc = Tarama.sonuc(kelimeler: taramaKelimeleri, bilinenler: bilinenler, tarih: Date())
        guard !ekranModu, ogrenmeAcik, let siklik else {
            taramaSonucu = sonuc
            return sonuc
        }
        do {
            try await ogrenme.taramaKaydet(sonuc, siklik: siklik)
            taramaDurumunuYaz(.tamamlandi)
        } catch {
            Self.gunluk("tarama kaydedilemedi (\(error)); bir sonraki açılışta yeniden önerilir")
            taramaDurumu = .tamamlandi
        }
        taramaSonucu = sonuc
        await anligiYenile()
        return sonuc
    }

    /// "Taramayı atla" (R2-33, `taramaAtlamasi`): ilk taramada `Tarama.atlandi` kaydedilir (R2-19: önce
    /// `tarama.json`, en son ayar), durum `atlandi` (yazma başarısızsa yalnız bu oturum). Yeniden taramada
    /// önceki sonuç korunur: `tarama.json`'a dokunulmaz, önceki durum geri gelir ve ayara yazılır.
    func taramayiAtla() async {
        guard !ekranModu, ogrenmeAcik, let siklik else {
            ekranIlk = false
            return
        }
        // Önceki sonuç defterin kendisinden (anlık görüntü bir adım geride olabilir).
        switch taramaAtlamasi(onceki: await ogrenme.anlik().tarama, tarih: Date()) {
        case .kaydet(let sonuc):
            do {
                try await ogrenme.taramaKaydet(sonuc, siklik: siklik)
                taramaDurumunuYaz(.atlandi)
            } catch {
                Self.gunluk("tarama atlaması kaydedilemedi (\(error))")
                taramaDurumu = .atlandi
            }
        case .geriDon(let onceki):
            taramaDurumunuYaz(onceki)
        }
        taramaKelimeleri = []
        taramaIsaretliler = []
        await anligiYenile()
    }

    /// Sonuç ekranından ana düzene: "Köyümü kur" (`.koy`) ya da "Önce bir metin getireyim" (`.kitaplik`).
    func ilkAcilistanCik(_ hedef: Bolum) {
        bolum = hedef
        taramaSonucu = nil
        taramaKelimeleri = []
        taramaIsaretliler = []
        ekranIlk = false
    }

    /// Ayarlar'daki "Taramayı yeniden yap": durum `bekliyor` olur ve ayara yazılır (R2-18); İlk açılış
    /// hemen gelir. Kayıtlar silinmez (yeniden tarama yalnız tahmini ve eşiği değiştirir).
    func taramayiYenidenAc() {
        guard taramaYenilenebilirMi else { return }
        // Açık kart İlk açılışın arkasında kalmasın.
        kartKapat()
        taramaSonucu = nil
        taramaKelimeleri = []
        taramaDurumunuYaz(.bekliyor)
        taramayiHazirla()
    }

    /// Tarama durumunu belleğe ve ayara yazar (gerçek açılışta; örnek ve ekran modunda yalnız bellek).
    private func taramaDurumunuYaz(_ yeni: TaramaDurumu) {
        taramaDurumu = yeni
        guard !ekranModu, !ornekModu else { return }
        var ayar = Ayarlar.oku()
        ayar.taramaDurumu = yeni
        ayar.yaz()
    }

    /// Ekran görüntüsü: İlk açılışı bellekte kurar (sabit tohum, 40 kelimenin 23'ü işaretli; `sonuc`ta
    /// örnek tahmin 3200). Tarama durumuna ve diske dokunulmaz.
    func ekranIlkKur(sonuc: Bool) {
        guard ekranModu else { return }
        guard let siklik else {
            Self.gunluk("sıklık listesi yok; İlk açılış ekranı gösterilmez")
            return
        }
        var uretec = SabitUretec(tohum: 7)
        taramaKelimeleri = Tarama.kelimeler(liste: siklik, uretec: &uretec)
        taramaIsaretliler = Tarama.ornekIsaretliler(taramaKelimeleri, sayi: 23)
        taramaSonucu = sonuc
            ? TaramaSonucu(tarih: Date(), tahmin: 3200, esik: 2000,
                           bilinenler: taramaIsaretliler.sorted(), atlandi: false)
            : nil
        ekranIlk = true
    }

    // MARK: Akşam yürüyüşü

    /// Köyün "Akşam yürüyüşü" düğmesi önce bunu bekler: anlık görüntü defterden tazelenir. Gün sınırı
    /// (04:00) uygulama açıkken geçtiyse bugünün lambaları seçilir; yürüyüş dünün seçimiyle kurulmaz.
    /// Hazırlık sürerken ikinci basışta ya da bu arada köyden çıkıldıysa nil.
    func yuruyusIcinTazele() async -> OgrenmeAnligi? {
        guard !yuruyusHazirlaniyor else { return nil }
        yuruyusHazirlaniyor = true
        defer { yuruyusHazirlaniyor = false }
        let taze = await anligiYenile()
        return bolum == .koy ? taze : nil
    }

    /// Verilen (yoksa son) anlık görüntünün sönük lambalarıyla (seçim sırasıyla) yürüyüşü kurar.
    /// Kartı, çizimi ya da türü olmayan kelimeyi `yuruyusKartlari` atlar.
    func yuruyusuBaslat(_ kaynak: OgrenmeAnligi? = nil) {
        let anlik = kaynak ?? self.anlik
        let kartlar = yuruyusKartlari(anlik.sonukler, kelimeler: kelimeler, gun: anlik.bugun)
        yuruyus = AksamYuruyusu(kartlar: kartlar)
        yuruyusteYananlar = []
        bolum = .yuruyus
    }

    /// "Göster": artikel, kelime ve anlam görünür.
    func yuruyusGoster() {
        yuruyus?.goster()
    }

    /// "Hatırladım, lambayı yak" ya da "Az sonra tekrar". Kart gösterilmediyse (ya da kart kalmadıysa)
    /// cevap yok sayılır ve false döner (`AksamYuruyusu.cevapla`). Yoksa durum makinesi ilerler ve
    /// dönen her olay deftere iletilir (R2-4): her "Hatırladım" (yeniden gelen kartta da) lambayı
    /// yakar, "Az sonra" yalnız ilk cevapta olay verir. Ekran modunda ve defter kapalıyken deftere
    /// yazılmaz.
    @discardableResult
    func yuruyusCevapla(hatirladi: Bool) -> Bool {
        guard var y = yuruyus, y.cevaplanabilir else { return false }
        let olay = y.cevapla(hatirladi: hatirladi)
        yuruyus = y
        if let olay {
            if olay.hatirladi { yuruyusteYananlar.insert(olay.anahtar) }
            sinyal("yürüyüş") { try await $0.yuruyusCevabi(olay) }
        }
        return true
    }

    /// "Köye dön" (her an, Esc): kalanlar notlanmaz, yarına kalır.
    func yuruyustenDon() {
        yuruyus = nil
        bolum = .koy
    }

    /// Köy açılınca bir kez: bu yürüyüşte yakılan evler (0,8 sn amber parıltı için); sonra boşalır.
    func yuruyusteYananlariAl() -> Set<KelimeAnahtari> {
        defer { yuruyusteYananlar = [] }
        return yuruyusteYananlar
    }

    // MARK: Dinle

    /// Okuyucuda açık metin (Oku bölümü ve metin var).
    var okunanMetin: Metin? {
        guard case .oku(let id) = bolum else { return nil }
        return metinler.first { $0.id == id }
    }

    /// "Okuma" menüsündeki Dinle açık mı: okuyucu ya da Hikâye bölümünde bir hikâye açık (K10) ve üstünde kart yok.
    var dinlenebilir: Bool {
        (okunanMetin != nil || (bolum == .hikaye && hikayeDosyasi.gecerli != nil)) && acikKart == nil
            && !ilkAcilisGorunur
    }

    /// Dinle düğmesi, Boşluk ve "Okuma" menüsü: okumayı başlatır, duraklatır ya da sürdürür. Okuma
    /// gösterilen sayfanın gövdesinden başlar (`govdeBaslangici`, R3-16): 0. sayfanın ekranda gizli
    /// başlığı okunmaz. Hollandaca ses yoksa rehber katmanı açılır.
    func dinleDugmesineBasildi() {
        // Hikâye bölümünde menü ve Boşluk hikâyeyi okur (K10, R4-1).
        if bolum == .hikaye { hikayeDinle(); return }
        guard let metin = okunanMetin else { return }
        let sayfa = metin.sayfalar.indices.contains(metin.sonSayfa) ? metin.sonSayfa : 0
        guard metin.sayfalar.indices.contains(sayfa) else { return }
        // Gösterilen sürüm okunur: kolay metin açıksa vurgu kolay metnin sözcüklerinde gezer. Kolay
        // metin 0. sayfanın başlık paragrafını aynen taşır, gövde başı aynı kuralla bulunur.
        let gosterilen = gosterilenKolay.flatMap { $0.metin == metin.id && $0.sayfa == sayfa ? $0.kolay : nil }
        let belirtecler = belirtecle(gosterilen ?? metin.sayfalar[sayfa])
        let rehber: SesRehberi?
        switch seslendirici.dinleme.durum {
        case .okunuyor:
            seslendirici.duraklat()
            rehber = nil
        case .duraklatildi:
            rehber = seslendirici.devam(belirtecler)
        case .durgun:
            let bas = govdeBaslangici(belirtecler: belirtecler, baslik: sayfa == 0 ? metin.baslik : nil)
            rehber = seslendirici.sayfayiOku(belirtecler, baslangic: bas)
        }
        if rehber == .sesYok { sesRehberiYeri = .dinle }
    }

    /// Sözcüğün sağ tık menüsündeki "Buradan dinle": okuma tıklanan sözcüğün cümlesinin başından, aynı
    /// oturumlu motorla (R3-13) başlar; süren okuma yeni oturuma geçer. Cümle 0. sayfanın gizli başlığına
    /// düşerse gövdenin başından (R3-16). `belirtecler` gösterilen sürümün (asıl ya da kolay) belirteçleri.
    /// Hollandaca ses yoksa rehber katmanı açılır.
    func buradanDinle(parca: Int, belirtecler: [Belirtec]) {
        guard acikKart == nil, let metin = okunanMetin else { return }
        let sayfa = metin.sayfalar.indices.contains(metin.sonSayfa) ? metin.sonSayfa : 0
        let govde = govdeBaslangici(belirtecler: belirtecler, baslik: sayfa == 0 ? metin.baslik : nil)
        // Cümle paragrafına sığdırılır (R3-34): noktasız bir başlıktan sonraki cümle başlıktan başlamaz.
        let cumleBasi = paragrafCumlesi(iceren: parca, belirtecler: belirtecler)?.aralik.lowerBound
            ?? cumleBaslangici(iceren: parca, belirtecler: belirtecler)
        let bas = max(cumleBasi, govde)
        if seslendirici.sayfayiOku(belirtecler, baslangic: bas) == .sesYok { sesRehberiYeri = .dinle }
    }

    /// Hikâye'nin Dinle düğmesi, Boşluk ve "Okuma" menüsü (K10, R4-1): dört altyazı (`altyaziMetni`) baştan okunur,
    /// duraklatılır ya da sürdürülür. Vurgu altyazı parçalarının kimlikleriyle aynı belirteç sırasında gezer.
    /// Geçerli hikâye yoksa hiçbir şey yapmaz. Hollandaca ses yoksa rehber Hikâye'nin Dinle düğmesinin altında açılır.
    func hikayeDinle() {
        guard let h = hikayeDosyasi.gecerli else { return }
        let belirtecler = belirtecle(altyaziMetni(h))
        let rehber: SesRehberi?
        switch seslendirici.dinleme.durum {
        case .okunuyor:
            seslendirici.duraklat()
            rehber = nil
        case .duraklatildi:
            rehber = seslendirici.devam(belirtecler)
        case .durgun:
            rehber = seslendirici.sayfayiOku(belirtecler, baslangic: 0)
        }
        if rehber == .sesYok { sesRehberiYeri = .hikaye }
    }

    // MARK: Cümle çevirisi

    /// Açık çeviri baloncuğu; nil: baloncuk yok. Hiçbir akışta kendiliğinden açılmaz.
    private(set) var acikCeviri: AcikCeviri? = nil
    /// Açık cümlenin paragrafı (isteğin bağlamı; yeniden denemede aynısı gider).
    @ObservationIgnored private var ceviriBaglami = ""
    @ObservationIgnored private var ceviriGorevi: Task<Void, Never>? = nil
    /// Sakin notun kendiliğinden yeniden denemesi (R3-17: 60 sn; bağlantı dönerse daha önce).
    @ObservationIgnored private var ceviriYoklamasi: Task<Void, Never>? = nil
    /// Her yeni istekte ve kapanışta artar: eski isteğin geç gelen sonucu baloncuğa yazılmaz.
    @ObservationIgnored private var ceviriSirasi = 0

    /// Sağ tık → "Cümleyi çevir": `parca` belirtecinin cümlesi (paragrafına sığdırılmış, R3-34) çevrilir, bağlam
    /// onun paragrafıdır (K6). İstek, önbellek anahtarı ve vurgu aynı `paragrafCumlesi`'nden.
    /// Önbellekteki çeviri ağa gitmeden hazır gelir; yoksa baloncuk iskeletle açılır ve istek gider. Hata
    /// sakin bir nottur (`SakinNotlar.ceviri`); hiçbir zaman hata penceresi değil.
    func cumleyiCevir(parca: Int, belirtecler: [Belirtec]) {
        guard acikKart == nil, let c = paragrafCumlesi(iceren: parca, belirtecler: belirtecler) else { return }
        let metni = c.metin
        ceviriIsleriniBirak()
        let sira = ceviriSirasi
        ceviriBaglami = paragraf(iceren: parca, belirtecler: belirtecler)
        let yeni = AcikCeviri(parca: parca, aralik: c.aralik, cumle: metni, kaynak: belirtecKimligi(belirtecler),
                              durum: .yukleniyor)
        let ceviriler = self.ceviriler
        ceviriGorevi = Task { [weak self] in
            // Önbellek yolunda iskelet bir an bile görünmez: baloncuk çeviriyle açılır.
            let onbellekte = await ceviriler.onbellekte(metni)
            guard let self, sira == self.ceviriSirasi else { return }
            if let onbellekte {
                var hazir = yeni
                hazir.durum = .hazir(onbellekte)
                self.acikCeviri = hazir
                return
            }
            self.acikCeviri = yeni
            await self.ceviriIste(sira: sira)
        }
    }

    /// Notun "şimdi dene" / "tekrar dene"si ve kendiliğinden yeniden deneme: aynı cümle, aynı bağlam.
    /// Ekran görüntüsü modunda zorlanan durum değişmez.
    func ceviriyiYenidenDene() {
        guard !ekranModu, let acik = acikCeviri, case .not = acik.durum else { return }
        ceviriIsleriniBirak()
        let sira = ceviriSirasi
        acikCeviri?.durum = .yukleniyor
        ceviriGorevi = Task { [weak self] in await self?.ceviriIste(sira: sira) }
    }

    /// Baloncuğu kapatır; süren istek ve yeniden deneme bırakılır (istek önbelleğe yine yazılır).
    func ceviriyiKapat() {
        ceviriIsleriniBirak()
        if acikCeviri != nil { acikCeviri = nil }
    }

    /// Ekran görüntüsü: baloncuğu `parca`nın cümlesinde verilen durumla bellekte açar (ağa çıkılmaz).
    func ekranCeviriGoster(parca: Int, belirtecler: [Belirtec], durum: AcikCeviri.Durum) {
        guard ekranModu, let c = paragrafCumlesi(iceren: parca, belirtecler: belirtecler) else { return }
        ceviriIsleriniBirak()
        acikCeviri = AcikCeviri(parca: parca, aralik: c.aralik, cumle: c.metin, kaynak: belirtecKimligi(belirtecler),
                                durum: durum)
    }

    private func ceviriIsleriniBirak() {
        ceviriGorevi?.cancel()
        ceviriGorevi = nil
        ceviriYoklamasi?.cancel()
        ceviriYoklamasi = nil
        ceviriSirasi &+= 1
    }

    /// Açık cümlenin çevirisini ister; sonuç yalnız istek hâlâ güncelse yazılır.
    private func ceviriIste(sira: Int) async {
        guard sira == ceviriSirasi, let acik = acikCeviri else { return }
        let baglam = ceviriBaglami
        do {
            let ceviri = try await ceviriler.cevir(acik.cumle, baglam: baglam)
            guard sira == ceviriSirasi else { return }
            acikCeviri?.durum = .hazir(ceviri)
        } catch is CancellationError {
            return
        } catch {
            guard sira == ceviriSirasi else { return }
            let h = error as? YZHatasi ?? .bicim
            // Örnek kitaplıkta `ayarYok` "Örnek kitaplıkta kapalı" olur (çekirdekte seçilir).
            let not = SakinNotlar.ceviri(h, ayarlarTamam: ayarlarTamam, ornek: ornekModu)
            acikCeviri?.durum = .not(not)
            if h == .baglantiYok { baglantiBekleniyor = true }
            if not.kendiligindenYeniden { ceviriYoklamasiKur(sira: sira) }
        }
    }

    /// R3-17: not açık kaldıkça `SakinNotlar.yenidenDenemeSuresi` sonra bir kez yeniden dener; bağlantı daha
    /// önce dönerse `baglantiDondu` dener ve bu bekleme bırakılır (hangisi önce gelirse, bir kez).
    private func ceviriYoklamasiKur(sira: Int) {
        ceviriYoklamasi?.cancel()
        ceviriYoklamasi = Task { [weak self] in
            try? await Task.sleep(for: SakinNotlar.yenidenDenemeSuresi)
            guard !Task.isCancelled, let self else { return }
            self.ceviriyiKendiligindenDene(sira: sira)
        }
    }

    /// Baloncuk hâlâ aynı cümlede ve kendiliğinden yeniden denenen notta mı: öyleyse yeniden dener.
    private func ceviriyiKendiligindenDene(sira: Int) {
        guard sira == ceviriSirasi, case .not(let n)? = acikCeviri?.durum, n.kendiligindenYeniden else { return }
        ceviriyiYenidenDene()
    }

    /// Kenar çubuğundaki "Oku": açık metin yoksa en son eklenene, o da yoksa Kitaplık'a gider.
    func okuyaGit() {
        if bolum.okuMu { return }
        if let ilk = metinler.first { bolum = .oku(ilk.id) } else { bolum = .kitaplik }
    }

    // MARK: Kelime kartı

    /// `adim`: bağlantı hatasından sonraki kendiliğinden denemenin sırası (geri çekilme için).
    func kartAc(_ anahtar: KelimeAnahtari, tur: SozcukTuru, cumle: String, cozumlu: Bool, adim: Int = 0) async {
        kartYoklamasi?.cancel()
        kartYoklamasi = nil
        // Kart açılınca çeviri baloncuğu kapanır (K6).
        ceviriyiKapat()
        acikKart = anahtar
        kartHatasi = nil
        kartIstegi = KartIstegi(anahtar: anahtar, tur: tur, cumle: cumle, cozumlu: cozumlu)
        do {
            let kayit = try await servis.ac(anahtar, tur: tur, cumle: cumle, cozumlu: cozumlu)
            kelimeler[anahtar] = kayit
            // İlk bakış ya da "baktı"; tür süzgeci defterde (R2-7). Çözümsüz açılış sinyal üretmez (K14).
            if cozumlu {
                let tur = kayit.tur
                sinyal("kart") { try await $0.kartAcildi(anahtar, tur: tur) }
            }
            // "N yeni ev" yalnız açılabilen kartları sayar; her kelime bir kez.
            if !oturumKelimeleri.contains(anahtar) { oturumKelimeleri.append(anahtar) }
        } catch is CancellationError {
            return
        } catch let h as YZHatasi {
            if acikKart == anahtar {
                kartHatasi = KartHatasi(h)
                kartYoklamasiKur(adim: adim)
            }
        } catch {
            if acikKart == anahtar { kartHatasi = .genel }
        }
    }

    /// Kart hatasından sonra "Yeniden dene": aynı kelime, tür ve cümleyle.
    func kartYenidenDene(adim: Int = 0) async {
        guard let i = kartIstegi, acikKart == i.anahtar else { return }
        await kartAc(i.anahtar, tur: i.tur, cumle: i.cumle, cozumlu: i.cozumlu, adim: adim)
    }

    /// Bağlantı hatasında kart açık kaldıkça 15 sn → 60 sn → 5 dk aralıkla kendiliğinden yeniden dener.
    private func kartYoklamasiKur(adim: Int) {
        guard let h = kartHatasi, let bekleme = BaglantiDonusu.kartBeklemesi(h, adim: adim) else { return }
        baglantiBekleniyor = true
        kartYoklamasi = Task { [weak self] in
            try? await Task.sleep(for: bekleme)
            guard !Task.isCancelled, let self,
                  BaglantiDonusu.kartYenilenir(acikKart: self.acikKart, istek: self.kartIstegi, hata: self.kartHatasi)
            else { return }
            // Kendi görevini iptal etmesin: yeni deneme kendi yoklamasını kurar.
            self.kartYoklamasi = nil
            await self.kartYenidenDene(adim: adim + 1)
        }
    }

    /// Bağlantı geri geldi: bağlantı yüzünden boş kalan açık kart hemen yeniden denenir, Oku sayfası
    /// `baglantiSurumu` üzerinden haber alır. Ekran görüntüsü ve örnek modunda ağa çıkılmaz.
    func baglantiDondu() {
        guard !ekranModu, !ornekModu else { return }
        baglantiBekleniyor = false
        baglantiSurumu &+= 1
        if BaglantiDonusu.kartYenilenir(acikKart: acikKart, istek: kartIstegi, hata: kartHatasi) {
            Task { await kartYenidenDene() }
        }
        // Bağlantı yüzünden açık kalan çeviri notu hemen yeniden denenir (R3-17); 60 sn beklemesi bırakılır.
        ceviriyiKendiligindenDene(sira: ceviriSirasi)
        // Bağlantı bekleyen web sayfası da.
        baglantiyiKendiligindenDene(sira: baglantiSirasi)
        // Hikâye: yarım kareler ve altyazı çözümü sürer; gecikmiş hikâye 15 dakika beklemeden denenir (R4-14).
        if yuklendi {
            Task {
                await hikayeyiSurdur()
                await hikayeyiDenetle(araligiAtla: true)
            }
        }
    }

    /// Ekran görüntüsü: kartı servise gitmeden açar (içerik bellekteki kayıttan gelir).
    func kartGoster(_ anahtar: KelimeAnahtari, tur: SozcukTuru) {
        kartIstegi = KartIstegi(anahtar: anahtar, tur: tur, cumle: "", cozumlu: true)
        kartHatasi = nil
        ceviriyiKapat()
        acikKart = anahtar
    }

    func kartKapat() {
        kartYoklamasi?.cancel()
        kartYoklamasi = nil
        acikKart = nil
        kartHatasi = nil
        // Kartın ses rehberi kartla kapanır. Duraklatılan okuma kendiliğinden sürmez (R3-30).
        if sesRehberiYeri == .kart { sesRehberiYeri = nil }
    }

    /// Yeni bir çizim ister; önceki çizim kaybolmaz. Türü belli olmayan ya da çizilmeyen türdeki
    /// (işlev, özel ad, sayı: `SozcukTuru.cizilir`) kelime için hiçbir şey yapmaz.
    func yenidenCiz(_ anahtar: KelimeAnahtari) async {
        guard let kayit = kelimeler[anahtar], kayit.turBiliniyor, kayit.tur.cizilir,
              let anlam = kayit.kart?.anlam else { return }
        await kuyruk.iste(.kelime(anahtar, anlam: anlam), yenidenCiz: true)
    }

    func cizimDurumu(_ isi: CizimIsi) -> CizimDurumu { cizimDurumlari[isi] ?? .yok }

    // MARK: Öğrenme

    /// Köyü, bu akşamın lambalarını, anlık görüntüyü ve köy karanlığını yeniler. Akşam seçimi yalnız
    /// köy kelimeleri tam kurulduktan sonra istenir (boş bir liste günü dondururdu). Hata sessizdir.
    /// Defterin taze anlık görüntüsünü döndürür (üst üste gelen yenilemede yazılmamış olsa da).
    @discardableResult
    func anligiYenile() async -> OgrenmeAnligi {
        // Her yenilemenin sonunda (erken dönüşler dahil) hikâye arka planda denetlenir (K1); denetim ucuzdur
        // ve aynı anda tek denetim çalışır (R4-5).
        defer { if yuklendi { Task { await hikayeyiDenetle() } } }
        anlikSirasi &+= 1
        let sira = anlikSirasi
        let kelimeler = self.kelimeler
        let koydekiler = Set(koyKelimeleri(kelimeler, sonukler: []).map(\.anahtar))
        // Kapalı defter seçim yazamaz (her yenilemede aynı hatayı günlüğe dökmesin).
        if ogrenmeAcik {
            do {
                _ = try await ogrenme.aksamLambalari(koydekiler: koydekiler)
            } catch {
                Self.gunluk("akşam lambaları seçilemedi (\(error))")
            }
        }
        let yeni = await ogrenme.anlik()
        guard sira == anlikSirasi else { return yeni }
        let yeniKoy = koyKelimeleri(kelimeler, sonukler: Set(yeni.sonukler))
        let karanlik = koyKaranligi(sirasiGecmisOrani: sirasiGecmisOrani(anlik: yeni, koy: yeniKoy, simdi: Date(),
                                                                         takvim: .autoupdatingCurrent))
        let sehir = sehirSayisi(anlik: yeni, siklik: siklik, koy: yeniKoy)
        // Gözlemciler yalnız gerçek değişiklikte uyanır (her sinyal ve çizimde çağrılır).
        if yeniKoy != koy { koy = yeniKoy }
        if karanlik != koyKaranlik { koyKaranlik = karanlik }
        if sehir != koySehir { koySehir = sehir }
        guard yeni != anlik else { return yeni }
        anlik = yeni
        if yuklendi { anlayislariYakinda() }
        return yeni
    }

    /// Uygulama öne geldi ya da Köy açıldı: gün sınırı geçmişse bu akşamın lambaları, köy karanlığı ve
    /// yüzdeler bugüne göre yenilenir (aynı günde yalnız bir karşılaştırma). Yüklemeden önce ve ekran
    /// modunda yok.
    func gunuYenile() async {
        guard yuklendi, !ekranModu else { return }
        await anligiYenile()
    }

    /// Saat, saat dilimi ya da takvim günü değişti: gün sınırı zamanlayıcısı yeniden kurulur ve anlık
    /// görüntü yenilenir.
    func saatDegisti() {
        guard yuklendi, !ekranModu else { return }
        gunSiniriniKur()
        Task { await gunuYenile() }
    }

    /// Bir sonraki gün sınırında (`Zamanlayici.sonrakiGunBaslangici`, yerel 04:00; yaz saati günlerinde
    /// de) anlık görüntüyü yeniler ve bir sonrakini bekler. Uyku sürekli saatte sayılır: Mac uyurken sınır
    /// geçtiyse uyanınca hemen çalışır.
    private func gunSiniriniKur() {
        gunSiniriGorevi?.cancel()
        gunSiniriGorevi = Task { [weak self] in
            while !Task.isCancelled {
                let simdi = Date()
                let sinir = Zamanlayici.sonrakiGunBaslangici(simdi, takvim: .autoupdatingCurrent)
                // Bir saniye pay: uyanış sınırın önüne düşmesin.
                try? await Task.sleep(for: .seconds(max(1, sinir.timeIntervalSince(simdi) + 1)))
                guard !Task.isCancelled, let self else { return }
                await self.gunuYenile()
            }
        }
    }

    /// Bütün metinlerin yüzdesi, yalnız önbellekteki sayfa çözümleriyle (ağa gitmez). Çözüm dosyaları
    /// metin başına yalnız ilk kez okunur (`AnlayisOnbellegi`); sonraki her hesap bellektendir.
    /// Kolay yüzdeler de aynı sıra korumasıyla `kolayHesapla`'dan gelir (R3-5).
    func anlayislariHesapla() async {
        anlayisSirasi &+= 1
        let sira = anlayisSirasi
        let metinler = self.metinler, anlik = self.anlik, siklik = self.siklik
        var sonuc = await anlayisOnbellegi.hesapla(metinler, anlik: anlik, siklik: siklik)
        let kolay = await anlayisOnbellegi.kolayHesapla(metinler, anlik: anlik, siklik: siklik)
        guard sira == anlayisSirasi else { return }
        if ekranKitapKismi {
            for m in metinler where m.bolumler != nil {
                if let a = sonuc[m.id] { sonuc[m.id] = ekranKismiAnlayis(m, a) }
            }
        }
        // Gözlemciler yalnız gerçek değişiklikte uyanır.
        if sonuc != metinAnlayislari { metinAnlayislari = sonuc }
        if kolay != kolayAnlayislari { kolayAnlayislari = kolay }
    }

    /// Durumlar değişti (sinyal, yürüyüş, yeni kolay sayfa): yüzdeler 2 sn sonra bir kez yeniden hesaplanır.
    private func anlayislariYakinda() {
        anlayisGorevi?.cancel()
        anlayisGorevi = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            await self.anlayislariHesapla()
        }
    }

    // MARK: Kolaylaştır

    private struct KolayAnahtari: Hashable { let metin: UUID; let sayfa: Int }
    /// Bu oturumda açılan ya da hazırlanan kolay sayfalar: kolay modda çevrilen sayfa (arkadan hazırlanan
    /// sonraki sayfa dahil) ilk karesinde kolay metinle çizilir, asıl metin bir an bile görünmez.
    @ObservationIgnored private var kolayBellek: [KolayAnahtari: KolaySayfa] = [:]

    /// Bellekteki kolay sayfa (diske gitmez; görünüm gövdesinden okunabilir).
    func kolayBellekte(_ id: UUID, sayfa: Int) -> KolaySayfa? {
        kolayBellek[KolayAnahtari(metin: id, sayfa: sayfa)]
    }

    /// Önbellekteki geçerli kolay sayfa (ağa gitmez): Asıl ↔ Kolay geçişi bununla anında olur.
    func kolayOnbellekte(_ metin: Metin, sayfa: Int) async -> KolaySayfa? {
        if let k = kolayBellekte(metin.id, sayfa: sayfa) { return k }
        let k = await kolayServisi.onbellekte(metin: metin, sayfa: sayfa)
        if let k { kolayBellegeKoy(k, metin: metin.id, sayfa: sayfa) }
        return k
    }

    /// Sayfayı kolaylaştırır (önbellekte varsa oradan). Yeni kolay sayfa yüzde önbelleğine servisten girer;
    /// kolay yüzde biraz sonra yenilenir (R3-5). Hatalar `YZHatasi` ya da `CancellationError`.
    func kolaylastir(_ metin: Metin, sayfa: Int) async throws -> KolaySayfa {
        if let k = kolayBellekte(metin.id, sayfa: sayfa) { return k }
        let k = try await kolayServisi.kolaylastir(metin: metin, sayfa: sayfa, anlik: anlik, siklik: siklik)
        if silinenler.contains(metin.id) {
            // Metin iş sürerken silindi: servisin silmeden sonra yazdığı kolay dosya da gider (yedeğe sahipsiz
            // dosya girmesin). `sil` tekrar çağrılabilir.
            try? await depo.sil(metin: metin.id)
            throw CancellationError()
        }
        kolayBellegeKoy(k, metin: metin.id, sayfa: sayfa)
        anlayislariYakinda()
        return k
    }

    /// Bellekteki kolay sayfa sayısının üst sınırı: aşılınca başka metinlerin sayfaları bırakılır.
    private static let kolayBellekSiniri = 64

    /// Belleğe koyar (silinen metninkini koymaz). Sınır aşılınca yalnız bu metnin sayfaları kalır.
    private func kolayBellegeKoy(_ k: KolaySayfa, metin: UUID, sayfa: Int) {
        guard !silinenler.contains(metin), metinler.contains(where: { $0.id == metin }) else { return }
        if kolayBellek.count >= Self.kolayBellekSiniri {
            kolayBellek = kolayBellek.filter { $0.key.metin == metin }
            if kolayBellek.count >= Self.kolayBellekSiniri { kolayBellek.removeAll() }
        }
        kolayBellek[KolayAnahtari(metin: metin, sayfa: sayfa)] = k
    }

    /// Okuyucuda kolay metin gösteriliyor (Dinle onu okur); asıl metne dönülünce nil.
    @ObservationIgnored private var gosterilenKolay: (metin: UUID, sayfa: Int, kolay: String)? = nil

    /// Oku sayfası gösterdiği sürümü bildirir: `kolay` nil ise asıl metin.
    func gosterilenSurum(_ id: UUID, sayfa: Int, kolay: String?) {
        if let kolay {
            gosterilenKolay = (id, sayfa, kolay)
        } else if let g = gosterilenKolay, g.metin == id, g.sayfa == sayfa {
            gosterilenKolay = nil
        }
    }

    /// ⌘K ve "Okuma" menüsündeki "Kolay Metin" açık mı: okuyucu açık ve üstünde kart yok.
    var kolaylastirilabilir: Bool { okunanMetin != nil && acikKart == nil && !ilkAcilisGorunur }

    /// ⌘K: okunan metnin Asıl ↔ Kolay seçimini değiştirir.
    func kolayGorunumunuDegistir() {
        guard kolaylastirilabilir, let m = okunanMetin else { return }
        kolayGorunumu(m.id, m.kolayGorunum != true)
    }

    /// Resimli sözcükte baloncuk açıldı: "baktı" (yalnız çözümlü ve türü belli sözcük).
    func baloncukAcildi(_ p: OkumaParcasi) {
        guard let a = p.anahtar, let tur = p.tur else { return }
        sinyal("baloncuk") { try await $0.bakti(a, tur: tur) }
    }

    /// Sayfadan çıkıldı: görülmüş, bakılmamış sözcükler "geçti" alır (hızlı çevirmede hiçbiri).
    func sayfadanCikildi(_ ziyaret: SayfaZiyareti, parcalar: [OkumaParcasi]) {
        let gecilenler = ziyaret.gecilenler(parcalar, bitis: Date())
        guard !gecilenler.isEmpty else { return }
        let siklik = self.siklik
        sinyal("sayfa") { try await $0.sayfaGecildi(gecilenler, siklik: siklik) }
    }

    /// Metin açıldı ya da okur başka bir bölüme geçti: çözülecek sayfalar (`cozulecekSayfalar`, K9) sırayla, bir
    /// kez çözülür (K11, §5.3). Bölümsüz metinde bütün sayfalar, bölümlü metinde yalnız açık sayfanın bölümü.
    /// Aynı metnin aynı aralığı için iş sürüyorsa yeniden başlatılmaz; başka bir iş iptal edilir. Her 5 yeni
    /// çözülen sayfada bir (kısa beklemeyle) ve bitince yüzdeler yenilenir (R2-13). Ayarlar eksikse, ekran ya
    /// da örnek modunda ağa çıkılmaz.
    func butunSayfalariCozdur(_ metin: Metin, acikSayfa: Int = 0) {
        guard ayarlarTamam, !ekranModu, !ornekModu else { return }
        let aralik = cozulecekSayfalar(metin, acikSayfa: acikSayfa)
        if let suren = cozdurmeAraligi, suren.0 == metin.id, suren.1 == aralik { return }
        cozdurmeGorevi?.cancel()
        cozdurmeAraligi = (metin.id, aralik)
        sonIlerleme = 0
        let servis = self.servis
        cozdurmeGorevi = Task {
            await servis.sayfalariCoz(metin, aralik: aralik) { [weak self] cozulen, _ in
                guard cozulen > 0, cozulen % 5 == 0 else { return }
                await self?.cozumIlerledi(cozulen)
            }
            guard !Task.isCancelled else { return }
            // İş bitti (ya da bağlantı yüzünden durdu): aynı aralık sonra yeniden istenebilir.
            if let suren = cozdurmeAraligi, suren.0 == metin.id, suren.1 == aralik { cozdurmeAraligi = nil }
            await anlayislariHesapla()
        }
    }

    /// Çözdürme ilerledi. Atlanan (hatalı) sayfada sayı değişmez: aynı sayı ikinci kez yenileme istemez.
    private func cozumIlerledi(_ cozulen: Int) {
        guard cozulen != sonIlerleme else { return }
        sonIlerleme = cozulen
        anlayislariYakinda()
    }

    /// Bir sinyali deftere sırayla iletir, ardından anlık görüntüyü yeniler. Hata sessizdir (günlüğe
    /// bir satır): okuma hiç durmaz. Ekran modunda ve defter kapalıyken sinyal yazılmaz.
    private func sinyal(_ ad: String, _ is_: @escaping @Sendable (OgrenmeDefteri) async throws -> Void) {
        guard !ekranModu, ogrenmeAcik else { return }
        let onceki = sinyalGorevi
        let defter = ogrenme
        sinyalGorevi = Task { [weak self] in
            await onceki?.value
            do {
                try await is_(defter)
            } catch {
                Self.gunluk("öğrenme sinyali yazılamadı (\(ad): \(error))")
            }
            await self?.anligiYenile()
        }
    }

    nonisolated static func gunluk(_ ileti: String) {
        FileHandle.standardError.write(Data("Plaatje: \(ileti)\n".utf8))
    }

    // MARK: Yedek (K2)

    /// Uygulamanın sürümü (yedeğe yazılır).
    nonisolated static var uygulamaSurumu: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "geliştirme"
    }

    /// Sıradaki metin ve öğrenme yazımları biter: yedek en son hâli taşır.
    private func yazimlariBekle() async {
        await sayfaKaydi?.value
        await sinyalGorevi?.value
    }

    /// Dışa aktarma: Depo'nun dosyalarından yedek (`YedekAlma.al`), `kodla`, hedefe atomik yazma. Ağır iş
    /// ana iş parçacığı dışında.
    func yedegiDisaAktar(_ hedef: URL) async throws(YedekHatasi) {
        await yazimlariBekle()
        let depo = self.depo
        let ayarlar = Ayarlar.yedekAyarlari()
        let surum = Self.uygulamaSurumu
        let sonuc: YedekHatasi? = await Task.detached(priority: .userInitiated) { () async -> YedekHatasi? in
            do {
                let yedek = try await YedekAlma.al(depo: depo, ayarlar: ayarlar, uygulamaSurumu: surum)
                let veri = try YedekBicimi.kodla(yedek)
                do { try veri.write(to: hedef, options: .atomic) } catch { return .yazilamadi }
                return nil
            } catch let h as YedekHatasi {
                return h
            } catch {
                return .okunamadi
            }
        }.value
        if let sonuc { throw sonuc }
    }

    /// Seçilen yedek dosyasını okur ve bütünüyle doğrular (`YedekBicimi.coz`); hiçbir şey hazırlamaz. Özet
    /// onay katmanını açar (`geriYuklemeOnayi`); yedek onaya ya da vazgeçmeye dek bellekte kalır.
    func yedegiHazirla(_ kaynak: URL) async throws(YedekHatasi) -> YedekOzeti {
        let sonuc: Result<Yedek, YedekHatasi> = await Task.detached(priority: .userInitiated) {
            () async -> Result<Yedek, YedekHatasi> in
            // 512 MB üstü dosya belleğe hiç okunmaz (R3-19).
            if let boyut = (try? FileManager.default.attributesOfItem(atPath: kaynak.path))?[.size] as? NSNumber,
               boyut.intValue > YedekBicimi.enBuyukBayt { return .failure(.cokBuyuk) }
            let veri: Data
            do { veri = try Data(contentsOf: kaynak, options: .mappedIfSafe) } catch { return .failure(.okunamadi) }
            do throws(YedekHatasi) { return .success(try YedekBicimi.coz(veri)) } catch { return .failure(error) }
        }.value
        switch sonuc {
        case .success(let y):
            secilenYedek = y
            let ozet = YedekOzeti(y)
            geriYuklemeOnayi = ozet
            return ozet
        case .failure(let h):
            throw h
        }
    }

    /// Onay katmanındaki "Vazgeç": katman kapanır, okunan yedek bırakılır.
    func geriYuklemeOnayindanVazgec() {
        geriYuklemeOnayi = nil
        secilenYedek = nil
    }

    /// "Yükle ve yeniden aç": yedek kökün kardeşine hazırlanır (`GeriYukleme.hazirla`; kök değişmez), yeni
    /// süreç aynı `--veri` ve `--geri-yukle-bekle <bu pid>` ile açılır ve bu süreç kapanır. Yeni süreç, bu süreç
    /// çıkana dek takasa dokunmaz (R3-1). Hazırlık düşerse katman kapanır ve hata fırlatılır; yeni süreç
    /// açılamazsa uygulama açık kalır, `yenidenAcilamadi` olur, yükleme bir sonraki açılışta yapılır.
    func geriYuklemeyiOnayla() async throws(YedekHatasi) {
        guard let y = secilenYedek else { return }
        await yazimlariBekle()
        let kok = veriKoku
        let hata: YedekHatasi? = await Task.detached(priority: .userInitiated) { () async -> YedekHatasi? in
            do throws(YedekHatasi) { try GeriYukleme.hazirla(y, kok: kok) } catch { return error }
            return nil
        }.value
        if let hata {
            geriYuklemeOnayindanVazgec()
            throw hata
        }
        // Katman "Hazırlanıyor…" ile açık kalır; süreç kapanana dek sekme boşta görünmez.
        if await Self.yenidenAc(veriKoku: Baslatma.simdiki.veriKoku) {
            NSApp.terminate(nil)
        } else {
            geriYuklemeOnayindanVazgec()
            yenidenAcilamadi = true
        }
    }

    /// Önceki bir hazırlık hâlâ bekliyor mu (yeni hazırlık düşünce notu, N6).
    var bekleyenGeriYuklemeVar: Bool { GeriYukleme.bekleyenVar(kok: veriKoku) }

    /// Plaatje'nin yeni bir sürecini aynı veri köküyle ve `--geri-yukle-bekle <bu pid>` ile açar. Kurtarma
    /// ekranının "Yeniden dene"si de bunu kullanır.
    ///
    /// R3-41: yeni süreç açılışında bu sürecin çıkmasını bekler. Bu süreç de yeni sürecin açılışının bitmesini
    /// beklerse (LaunchServices tamamlanmayı yeni süreç hazır olunca bildirebilir) ikisi birbirini bekler. Bu
    /// yüzden en çok `enFazla` beklenir: açma isteği o sürede hata vermediyse `true` (çağıran hemen kapanır);
    /// yalnız açık bir hata (`false`) uygulamayı açık tutar.
    static func yenidenAc(veriKoku: URL?, enFazla: Duration = .milliseconds(800)) async -> Bool {
        let yapilandirma = NSWorkspace.OpenConfiguration()
        yapilandirma.createsNewApplicationInstance = true
        var arguman: [String] = []
        if let veriKoku { arguman += ["--veri", veriKoku.path] }
        arguman += ["--geri-yukle-bekle", String(ProcessInfo.processInfo.processIdentifier)]
        yapilandirma.arguments = arguman
        let c = enFazla.components
        let saniye = Double(c.seconds) + Double(c.attoseconds) / 1e18
        return await withCheckedContinuation { (devam: CheckedContinuation<Bool, Never>) in
            let bir = BirKezDevam(devam)
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: yapilandirma) { uygulama, hata in
                bir.bitir(uygulama != nil && hata == nil)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + saniye) { bir.bitir(true) }
        }
    }

    /// Açılış şeridini kapatır (bir kez gösterilir).
    func acilisNotunuKapat() {
        geriYuklemeSonucu = nil
        kurtarilanGuvenlikYedegi = nil
    }

    /// Ekran görüntüsü: onay katmanı örnek verinin yedeğinin özetiyle açık (dosya okunmaz, hazırlanmaz).
    func ekranGeriYuklemeOnayiGoster() async {
        guard ekranModu else { return }
        do {
            let y = try await YedekAlma.al(depo: depo, ayarlar: YedekAyarlari(), uygulamaSurumu: Self.uygulamaSurumu)
            geriYuklemeOnayi = YedekOzeti(y)
        } catch {
            Self.gunluk("ekran: örnek yedek alınamadı (\(error))")
        }
    }

    // MARK: Hikâye (Plan 4)

    /// Defterin son hâli (`hikayeyiSurdur`, değişikliklerden sonra yenilenir). Örnek modunda "okundu" yalnız
    /// burada, bellekte işaretlenir (R4-16).
    private(set) var hikayeDosyasi = HikayeDosyasi()
    /// Geçerli hikâyenin diskteki kareleri: numara → göreli SVG yolu. Yalnız geçerli hikâyenin yolları durur.
    private(set) var hikayeKareleri: [Int: String] = [:]
    /// Sonnet hikâyeyi yazıyor (`olustur` sürüyor).
    private(set) var hikayeHazirlaniyor = false
    /// Son denetimin kararı (K1); ilk denetime dek "yüklenmedi". Bu ad çekirdeğin `hikayeKarari(dosya:…)`
    /// işlevini sınıf içinde gölgeler: gerekirse `PlaatjeCore.hikayeKarari(…)` diye çağrılır.
    private(set) var hikayeKarari: HikayeKarari = .bekle(.yuklenmedi)
    /// Denetimin sırası (R4-5, R4-14; çekirdekte sınanır): aynı anda tek tur, ilk `await`'ten önce eşzamanlı
    /// kurulur. Tur sürerken gelen tetik kaybolmaz: tur bitince bir tur daha çalışır ve bağlantı dönüşünün
    /// "aralığı atla"sı korunur.
    @ObservationIgnored private var hikayeSirasi = HikayeDenetimSirasi()
    /// Süren denetim. Uygulama durumunda tutulur (R4-26): Hikâye görünümünün `.task`'ı iptal edilse de (bölümden
    /// çıkılınca) Sonnet çağrısı kesilmez; iptal edilen `olustur` deneme sayılmazdı, hikâye boşuna gecikirdi.
    /// Denetim sürerken gelen çağıranlar bunu bekler (ek tur dahil).
    @ObservationIgnored private var hikayeGorevi: Task<Void, Never>? = nil
    /// Örnek modunda bellekte işaretlenen "okundu" (R4-16): defter diskten yeniden okunsa da korunur.
    @ObservationIgnored private var ornekOkunan: (id: UUID, tarih: Date)? = nil

    /// Hikâye bölümünde ne görünür (çekirdekteki `hikayeEkrani`).
    var hikayeEkranDurumu: HikayeEkrani {
        hikayeEkrani(dosya: hikayeDosyasi, hazirlaniyor: hikayeHazirlaniyor, karar: hikayeKarari)
    }

    /// Kenar çubuğundaki amber nokta: hikâye hazır (her kare diskte ya da çizilemedi) ve okunmamış (K7, R4-33).
    var hikayeBekliyorMu: Bool {
        hikayeBekliyor(dosya: hikayeDosyasi, hazirKareler: Set(hikayeKareleri.keys))
    }

    /// Geçerli hikâyenin `no`. karesinin çizim durumu. Çizilemeyen kare kalıcıdır (R4-13); diskteki kare
    /// hazırdır; değilse kuyruğun bildirdiği durum.
    func kareDurumu(_ no: Int) -> CizimDurumu {
        guard let h = hikayeDosyasi.gecerli else { return .yok }
        if h.cizilemeyenler.contains(no) { return .cizilemedi }
        if let yol = hikayeKareleri[no] { return .hazir(yol) }
        return cizimDurumu(.kare(kareIsi(h, no: no)))
    }

    /// K1: hikâyenin doğup doğmayacağına bakar; kural tutarsa Sonnet'e yazdırır. Tetikleyiciler: açılışın
    /// sonu, her `anligiYenile()`, bağlantı dönüşü (`araligiAtla: true`) ve Hikâye bölümünün açılışı.
    /// Ekran ve örnek modunda ya da gönderici yokken yalnız karar hesaplanır, ağa çıkılmaz.
    /// Her çağıran, isteğini de kapsayan tur bitene dek bekler: denetim sürüyorsa isteği ek tura katılır ve
    /// süren görev (ek tur dahil) beklenir. Böylece görünüm "bekle, sonra göster" diyebilir.
    func hikayeyiDenetle(araligiAtla: Bool = false) async {
        guard yuklendi else { return }
        guard hikayeSirasi.tetik(araligiAtla: araligiAtla) else {
            await hikayeGorevi?.value
            return
        }
        // Çağıranın görevinden bağımsız (R4-26): bekleyen çağıran iptal edilse de iş sürer. Tür açık yazılır:
        // `self?.` ile biten kapanış `Task<()?, Never>` çıkarırdı.
        let gorev: Task<Void, Never> = Task { [weak self] in
            var atla: Bool? = araligiAtla
            while let a = atla, let durum = self {
                await durum.hikayeDenetimi(araligiAtla: a)
                atla = durum.hikayeSirasi.turBitti()
            }
        }
        hikayeGorevi = gorev
        await gorev.value
    }

    private func hikayeDenetimi(araligiAtla: Bool) async {
        let karar = await hikayeKarariniHesapla(araligiAtla: araligiAtla)
        hikayeKarari = karar
        // Ekran modunda zorlanan durum kararın üstüne yeniden yazılır (R4-6); başka modda hiçbir şey yapmaz.
        hikayeZorlamasiniYinele()
        guard case .baslat(let secim) = karar, !ekranModu, !ornekModu, let gonderici = gondericiKutusu.al()
        else { return }
        hikayeHazirlaniyor = true
        do {
            let yeni = try await hikaye.olustur(secim, gonderici: gonderici)
            // `olustur` içindeki `yerlestir`'den hemen sonra, arada başka bir `await` olmadan (R4-27): kuyruk
            // yeni hikâyeyi öğrenir, onun klasörünü yaratır ve eskinin işlerini bırakır.
            await kuyruk.hikayeyiBildir(yeni.id)
            await hikayeyiSurdur()
        } catch is HikayeDefteriHatasi {
            // Kapalı defter, bekleyen hikâye ya da süren başka bir yazım: sessiz.
        } catch {
            Self.gunluk("hikâye yazılamadı (\(error))")
        }
        // Yalnız karar (başlatma yok): başarıda "bekleyen var", hatada "yakında yeniden denenir".
        let sonraki = await hikayeKarariniHesapla(araligiAtla: false)
        hikayeHazirlaniyor = false
        hikayeKarari = sonraki
    }

    /// Kuyruğun kalan kare hakkı, K2 seçimi ve defterin kararı (hiçbir şey yazmaz).
    private func hikayeKarariniHesapla(araligiAtla: Bool) async -> HikayeKarari {
        let kareHakki = await kuyruk.kareHakki()
        let secim = hikayeKelimeleri(koy: koy, kelimeler: kelimeler, anlik: anlik,
                                     oncekiler: hikayeDosyasi.oncekiKelimeler, simdi: Date(), takvim: .current)
        return await hikaye.karar(secim: secim, ayarlarTamam: ayarlarTamam, kareHakki: kareHakki,
                                  araligiAtla: araligiAtla)
    }

    /// Defterdeki hikâyeyi ve diskteki karelerini belleğe alır; gerçek kullanımda çizilmemiş kareleri kuyruğa
    /// ister (çizilemeyenler hariç, R4-13) ve eksik altyazı çözümünü sessizce yeniden dener (K6). Ekran ve
    /// örnek modunda yalnız okur.
    func hikayeyiSurdur() async {
        await hikayeyiYenile()
        // Ekran modunda zorlanan durum, diskten okunan hâlin üstüne yeniden uygulanır (R4-6).
        hikayeZorlamasiniYinele()
        guard !ekranModu, !ornekModu else { return }
        for isi in await hikaye.kareIsleri() { await kuyruk.iste(isi) }
        if let h = hikayeDosyasi.gecerli, h.altyaziCozumu == nil, let gonderici = gondericiKutusu.al() {
            try? await hikaye.altyazilariCoz(gonderici: gonderici)
            await hikayeyiYenile()
        }
    }

    /// `hikayeDosyasi` ve `hikayeKareleri` defterden, aynı ana aktör adımında yazılır. Kareler yalnız geçerli
    /// hikâyenin yollarıyla süzülür (iki okuma arasında hikâye değişmiş olabilir); kuyruğun hazır dediği ama
    /// okumada henüz görülmemiş kare korunur.
    private func hikayeyiYenile() async {
        var dosya = await hikaye.dosya()
        let diskte = await hikaye.hazirKareler()
        if let o = ornekOkunan, dosya.gecerli?.id == o.id, dosya.gecerli?.okundu == nil {
            dosya.gecerli?.okundu = o.tarih
        }
        var kareler: [Int: String] = [:]
        if let h = dosya.gecerli {
            for no in 1...HikayeKurali.kareSayisi {
                let yol = hikayeKaresiYolu(hikaye: h.id, no: no)
                if diskte[no] == yol {
                    kareler[no] = yol
                } else if case .hazir(let y) = cizimDurumu(.kare(kareIsi(h, no: no))), y == yol {
                    kareler[no] = yol
                }
            }
        }
        hikayeDosyasi = dosya
        hikayeKareleri = kareler
    }

    /// Hikâye ekranda göründü: dört karenin her biri çizilmiş ya da çizilemediyse "okundu" (K7). Ekran modunda
    /// hiçbir şey yapmaz; örnek modunda yalnız bellekte işaretler (R4-16), gerçek kullanımda deftere yazar.
    /// Hata sessizdir.
    func hikayeOkundu() {
        guard !ekranModu, let h = hikayeDosyasi.gecerli, h.okundu == nil,
              kareOkunabilir((1...HikayeKurali.kareSayisi).map { kareDurumu($0) }) else { return }
        if ornekModu {
            let simdi = Date()
            ornekOkunan = (h.id, simdi)
            hikayeDosyasi.gecerli?.okundu = simdi
            return
        }
        Task { [weak self] in
            guard let self else { return }
            try? await self.hikaye.okunduIsaretle()
            await self.hikayeyiYenile()
        }
    }

    // MARK: Ekran görüntüsü zorlaması (R4-6)

    /// Ekran görüntüsü için Hikâye'nin durumunu bellekte sabitler; yalnız ekran modunda, diske hiçbir şey yazmaz.
    /// `hikayeyiSurdur()` ve `hikayeyiDenetle()` her yenilemeden sonra bunu yeniden çağırır: görünümün `.task`
    /// yenilemesi zorlamayı silmez. Her uygulamada günlüğe `ekran: hikâye <durum> kareler <n>` yazılır.
    func hikayeZorla(_ z: Baslatma.HikayeZorlamasi) {
        guard ekranModu else { return }
        switch z {
        case .turkce:
            // Görünüm Türkçe açık başlar (`HikayeGorunumu(turkceBaslangic:)`); durum değişmez.
            break
        case .ciziliyor:
            // 3. kare çiziliyor, 4. kare yarına kaldı; ilk ikisi hazır.
            if let h = hikayeDosyasi.gecerli {
                hikayeKareleri[3] = nil
                hikayeKareleri[4] = nil
                cizimDurumlari[.kare(kareIsi(h, no: 3))] = .ciziliyor
                cizimDurumlari[.kare(kareIsi(h, no: 4))] = .yarin
            }
        case .hazirlaniyor:
            hikayeDosyasi.gecerli = nil
            hikayeKareleri = [:]
            hikayeHazirlaniyor = true
        case .bos:
            hikayeDosyasi.gecerli = nil
            hikayeKareleri = [:]
            hikayeKarari = .bekle(.azKelime)
        case .sesYok:
            // `oku-ses-yok` gibi (`--sesler yok`): Dinle'ye basılmış gibi rehber açık.
            sesRehberiYeri = .hikaye
        }
        hikayeEkranGunlugu()
    }

    /// `ekran: hikâye <durum> kareler <n>`: gösterilen durum ve hazır kare sayısı (Görev 10'un günlük denetimi).
    func hikayeEkranGunlugu() {
        guard ekranModu else { return }
        FileHandle.standardError.write(Data(
            "ekran: hikâye \(hikayeEkranAdi(hikayeEkranDurumu)) kareler \(hikayeKareleri.count)\n".utf8))
    }

    /// Ekran modunda bayrağın zorlamasını yeniden uygular; başka modda ya da zorlama yoksa hiçbir şey yapmaz.
    private func hikayeZorlamasiniYinele() {
        guard ekranModu, let z = Baslatma.simdiki.hikayeZorlamasi else { return }
        hikayeZorla(z)
    }

    /// Kare notundaki "Yeniden dene": çizilemedi işareti kalkar (R4-13) ve kare yeniden istenir. Ekran ve örnek
    /// modunda yok (diske yazılmaz, ağa çıkılmaz).
    func kareyiYenidenCiz(_ no: Int) async {
        guard !ekranModu, !ornekModu, let h = hikayeDosyasi.gecerli else { return }
        try? await hikaye.kareyiYenidenAc(no, hikaye: h.id)
        await hikayeyiYenile()
        await kuyruk.iste(.kare(kareIsi(h, no: no)), yenidenCiz: true)
    }

    /// Kuyruktan bir kare durumu geldi (`durumGeldi` eşzamanlıdır). Yalnız geçerli hikâyenin kareleri işlenir:
    /// hazır kare belleğe girer; çizilemeyen kare kalıcı olarak işaretlenir (R4-13; ekran ve örnek modunda yok).
    private func kareDurumuGeldi(_ k: KareIsi, _ durum: CizimDurumu) {
        guard k.hikaye == hikayeDosyasi.gecerli?.id else { return }
        switch durum {
        case .hazir(let yol):
            hikayeKareleri[k.no] = yol
        case .cizilemedi:
            guard !ekranModu, !ornekModu else { return }
            Task { [weak self] in
                guard let self else { return }
                try? await self.hikaye.kareCizilemedi(k.no, hikaye: k.hikaye)
                await self.hikayeyiYenile()
            }
        case .yok, .sirada, .ciziliyor, .yarin, .baglantiYok, .anahtarHatali, .ayarHatali, .yogun:
            break
        }
    }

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
        // Eski değer üzerine yazılmadan okunur: yalnız çizilirken biten iş bağlantı dönüşüdür (M3).
        let donus = cizimBaglantiDonusuMu(onceki: cizimDurumlari[isi], yeni: durum)
        cizimDurumlari[isi] = durum
        if durum.geciciMi { baglantiBekleniyor = true }
        // Bağlantı beklerken bir çizim başardı (kuyruğun yoklaması): bağlantı dönmüş demektir.
        if donus, baglantiBekleniyor { baglantiDondu() }
        if case .hazir = durum, case .kelime(let anahtar, _) = isi {
            Task { [weak self] in
                guard let self else { return }
                self.kelimeler[anahtar] = await self.depo.kelime(anahtar)
                // Resmi gelen kelime köye yerleşir.
                await self.anligiYenile()
            }
        }
        if case .kare(let k) = isi { kareDurumuGeldi(k, durum) }
    }

    /// Ağ yeniden ulaşılabilir olunca bağlantı bekleyen çizimler sıraya döner; bağlantı yüzünden boş kalan
    /// kart ve sayfa çözümü de yeniden denenir. İzole olmayan bağlamda kurulur: işleyici arka kuyrukta çağrılır.
    nonisolated private static func agIsleyicisi(
        _ kuyruk: CizimKuyrugu, _ dondu: @escaping @MainActor @Sendable () -> Void
    ) -> @Sendable (NWPath) -> Void {
        { yol in
            guard yol.status == .satisfied else { return }
            Task { await kuyruk.baglantiGeldi() }
            Task { @MainActor in dondu() }
        }
    }
}
#endif
