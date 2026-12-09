#if os(macOS)
import Foundation

/// Komut satırı bayrakları: `--veri <klasör>`, `--ornek` (ağsız örnek kitaplık, geçici klasörde),
/// `--ekran <bolum> --cikti <png>`,
/// `--koyu` (ekran görüntüsü modunda koyu görünüm), `--anahtar-reddi` (ekran görüntüsü modunda
/// Anahtar Zinciri erişimi reddedilmiş gibi gösterir; Anahtar Zinciri'ne yine dokunulmaz),
/// `--svg-olcum <klasör> --cikti <klasör>` (yerel SVG çözme ile WebKit'i karşılaştırır; CI),
/// `--yazi <pt>` ve `--sayfa <n>` (ekran görüntüsünde okuma yazısı boyutu ve açılan sayfa).
/// Tanınmayan argümanlar (ör. sistemin `-NSDocumentRevisionsDebugMode`) yok sayılır.
struct Baslatma: Equatable, Sendable {
    enum EkranBolumu: String, Sendable {
        case kitaplik, ayarlar
        /// Oku: örnek verinin ilk metni, sayfa çözümü ve resimlerle.
        case oku
        /// Oku, çözümleme sürüyormuş gibi: düz metin ve "kelimeler tanınıyor" şeridi.
        case okuCozumsuz = "oku-cozumsuz"
        /// Oku, çözümleme başarısız: hata şeridi ve "tekrar dene".
        case okuHata = "oku-hata"
        /// Oku, bağlantı ayarlanmamış: Ayarlar'a götüren şerit.
        case okuAyarsiz = "oku-ayarsiz"
        /// Oku, bir resimli sözcüğün üstünde cam baloncuk açık.
        case okuBaloncuk = "oku-baloncuk"
        /// Kelime kartı okuyucunun üstünde: tam içerik, resim hazır, parçalar ve aile.
        case kart
        /// Kart içeriği yükleniyor: iskelet çizgiler.
        case kartIskelet = "kart-iskelet"
        /// Kartın resmi çiziliyor: kalem animasyonu.
        case kartCiziliyor = "kart-ciziliyor"
        /// Resim çizilemedi: sakin not ve "Yeniden dene".
        case kartCizilemedi = "kart-cizilemedi"
        /// Günlük çizim hakkı doldu: "yarın çizerim".
        case kartYarin = "kart-yarin"
        /// Parçasız kelime: "Nasıl kurulmuş?" paneli görünmez.
        case kartParcasiz = "kart-parcasiz"
        /// "Daha fazla" bölümü açık.
        case kartFazla = "kart-fazla"
        /// Kart içeriği alınamadı (bağlantı yok): sakin not ve "Yeniden dene".
        case kartHata = "kart-hata"
        /// Üstten sabitlenme çiftleri: parçasız isim (fiets) ve parçalı fiil (opbellen); iskelet ve
        /// içeriğin gecikmeli geldiği hâl. Kelime iki görüntüde aynı yerde durmalı.
        case kartIskeletYalin = "kart-iskelet-yalin"
        case kartYalin = "kart-yalin"
        case kartIskeletFiil = "kart-iskelet-fiil"
        case kartFiil = "kart-fiil"
        /// Kart, 900 pt yüksek ayrı bir pencerede: tuvaldeki tam ölçüler görünsün (CI ekranı kısa).
        case kartUzun = "kart-uzun"

        var okuMu: Bool { self != .kitaplik && self != .ayarlar }

        var kartMi: Bool {
            switch self {
            case .kart, .kartIskelet, .kartCiziliyor, .kartCizilemedi, .kartYarin, .kartParcasiz, .kartFazla, .kartHata,
                 .kartUzun, .kartIskeletYalin, .kartYalin, .kartIskeletFiil, .kartFiil: true
            default: false
            }
        }

        /// Ekran görüntüsünde kartı açılan kelime (örnek verideki lemma).
        var kartKelimesi: String? {
            guard kartMi else { return nil }
            switch self {
            case .kartParcasiz, .kartIskeletYalin, .kartYalin: return "fiets"
            case .kartIskeletFiil, .kartFiil: return "opbellen"
            default: return "ziekenhuis"
            }
        }

        var kartFazlaAcik: Bool { self == .kartFazla }

        var uzunPencere: Bool { self == .kartUzun }

        /// Ekran görüntüsünün pencere içeriği: varsayılan 1280×800; uzun kart 900; "Daha fazla"
        /// kartı sıkışık ölçüyle de sığmasın (kaydırmalı düzen ve üst solma görünsün) diye 640.
        var pencereBoyutu: CGSize {
            switch self {
            case .kartUzun: CGSize(width: 1280, height: 900)
            case .kartFazla: CGSize(width: 1280, height: 640)
            default: CGSize(width: 1280, height: 800)
            }
        }
    }

    /// Ekran görüntüsü için kartın durumunu sabitler (yalnız ekran modunda; bellekte, diske yazılmaz).
    /// `gecikmeli`: kart iskeletle açılır, içerik biraz sonra gelir (gerçek akıştaki gibi).
    enum KartZorlamasi: Sendable { case iskelet, ciziliyor, cizilemedi, yarin, hata, gecikmeli }

    /// Ekran görüntüsü için Oku'nun çözüm durumunu sabitler (yalnız ekran modunda).
    enum OkuZorlamasi: Sendable { case cozuluyor, hata, ayarYok }

    var veriKoku: URL?
    var ornek = false
    /// `--ayar-ice-aktar <yol>`: açılışta ayar dosyasını içe aktarır (dosya silinmez).
    var ayarDosyasi: URL?
    var koyu = false
    var anahtarReddi = false
    var ekran: EkranBolumu?
    var cikti: URL?
    var svgOlcum: URL?
    /// `--yazi <pt>`: ekran görüntüsünde okuma yazısı boyutu (19/21/23/26).
    var yazi: CGFloat?
    /// `--sayfa <n>`: ekran görüntüsünde Oku'nun açılacağı sayfa (1'den başlar; burada 0 tabanlı).
    var sayfa: Int?

    /// Ekran görüntüsü modu yalnız bölüm ve çıktı birlikte verilince açılır.
    var ekranModu: Bool { ekran != nil && cikti != nil }
    /// Ekran görüntüsü ya da ölçüm: kendiliğinden çalışıp çıkar, Anahtar Zinciri'ne dokunulmaz.
    var otomatik: Bool { ekranModu || (svgOlcum != nil && cikti != nil) }

    /// Ekran modunda Oku'nun sabitlenen çözüm durumu.
    var okuZorlamasi: OkuZorlamasi? {
        guard ekranModu else { return nil }
        switch ekran {
        case .okuCozumsuz: return .cozuluyor
        case .okuHata: return .hata
        case .okuAyarsiz: return .ayarYok
        default: return nil
        }
    }

    /// Ekran modunda kartın sabitlenen durumu.
    var kartZorlamasi: KartZorlamasi? {
        guard ekranModu else { return nil }
        switch ekran {
        case .kartIskelet, .kartIskeletYalin, .kartIskeletFiil: return .iskelet
        case .kartYalin, .kartFiil: return .gecikmeli
        case .kartCiziliyor: return .ciziliyor
        case .kartCizilemedi: return .cizilemedi
        case .kartYarin: return .yarin
        case .kartHata: return .hata
        default: return nil
        }
    }

    static let simdiki = Baslatma(argumanlar: CommandLine.arguments)

    init(argumanlar: [String]) {
        var i = 1
        while i < argumanlar.count {
            let deger: String? = i + 1 < argumanlar.count ? argumanlar[i + 1] : nil
            switch argumanlar[i] {
            case "--veri":
                if let deger { veriKoku = Self.yol(deger, klasor: true); i += 1 }
            case "--cikti":
                if let deger { cikti = Self.yol(deger, klasor: false); i += 1 }
            case "--svg-olcum":
                if let deger { svgOlcum = Self.yol(deger, klasor: true); i += 1 }
            case "--yazi":
                if let deger, let d = Double(deger), OkumaOlculeri.boyutlar.contains(CGFloat(d)) {
                    yazi = CGFloat(d)
                }
                if deger != nil { i += 1 }
            case "--sayfa":
                if let deger, let n = Int(deger), n >= 1 { sayfa = n - 1 }
                if deger != nil { i += 1 }
            case "--ekran":
                if let deger { ekran = EkranBolumu(rawValue: deger); i += 1 }
            case "--ayar-ice-aktar":
                if let deger { ayarDosyasi = Self.yol(deger, klasor: false); i += 1 }
            case "--ornek":
                ornek = true
            case "--koyu":
                koyu = true
            case "--anahtar-reddi":
                anahtarReddi = true
            default:
                break
            }
            i += 1
        }
    }

    private static func yol(_ metin: String, klasor: Bool) -> URL {
        URL(fileURLWithPath: (metin as NSString).expandingTildeInPath, isDirectory: klasor).standardizedFileURL
    }

    /// Açılışta kullanılacak veri klasörü. `--ornek` her zaman kendi geçici klasörünü alır
    /// (`<gecici>/Plaatje-ornek`; açılışta silinip yeniden kurulur), `--veri` yok sayılır: kullanıcının
    /// verdiği bir klasör asla silinmez. Yoksa `--veri`, o da yoksa varsayılan klasör.
    func etkinVeriKoku(gecici: URL = FileManager.default.temporaryDirectory) -> URL {
        if ornek { return gecici.appendingPathComponent("Plaatje-ornek", isDirectory: true) }
        return veriKoku ?? Self.varsayilanVeriKoku()
    }

    /// `~/Library/Application Support/Plaatje/`
    static func varsayilanVeriKoku() -> URL {
        let destek = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return destek.appendingPathComponent("Plaatje", isDirectory: true)
    }
}
#endif
