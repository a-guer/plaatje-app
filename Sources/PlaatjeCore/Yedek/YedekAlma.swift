import Foundation

/// Kökün altındaki bütün düzenli dosyalar, `.bozuk-*` kurtarma dosyaları dahil (R3-3); `/` ayraçlı
/// göreli yolla, yola göre sıralı. Sembolik bağlar izlenmez ve alınmaz; `.` ile başlayan bileşeni
/// olan yollar (`.DS_Store`, atomik yazmanın geçici dosyaları) alınmaz.
///
/// Okunamayan dosyada ya da yedeğe yazılamayacak (geri yüklenemeyecek) bir adda `.okunamadi`
/// fırlatır: hiçbir dosya sessizce dışarıda kalmaz, çünkü geri yükleme eski klasörü bu listenin
/// doğrulanmış yedeğine güvenerek siler.
public func klasorDosyalari(_ kok: URL) throws -> [YedekDosyasi] {
    let fm = FileManager.default
    var sonuc: [YedekDosyasi] = []
    func gez(_ klasor: URL, _ onek: String) throws {
        let adlar: [String]
        do { adlar = try fm.contentsOfDirectory(atPath: klasor.path) }
        catch { throw YedekHatasi.okunamadi }
        for ad in adlar where !ad.hasPrefix(".") {
            let url = klasor.appendingPathComponent(ad)
            let yol = onek + ad
            // `attributesOfItem` sembolik bağı izlemez: bağın kendi türü döner.
            let tur = (try? fm.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType
            switch tur {
            case .typeDirectory?:
                try gez(url, yol + "/")
            case .typeRegular?:
                guard YedekBicimi.guvenliYol(yol) else { throw YedekHatasi.okunamadi }
                let veri: Data
                do { veri = try Data(contentsOf: url) } catch { throw YedekHatasi.okunamadi }
                sonuc.append(YedekDosyasi(yol: yol, veri: veri))
            case nil:
                throw YedekHatasi.okunamadi
            default:
                continue   // sembolik bağ, soket vb.
            }
        }
    }
    try gez(kok, "")
    return sonuc.sorted { $0.yol < $1.yol }
}

public enum YedekAlma {
    /// Dışa aktarma: Depo'nun dosyalarından yedek.
    public static func al(depo: Depo, ayarlar: YedekAyarlari, uygulamaSurumu: String,
                          simdi: Date = Date()) async throws -> Yedek {
        yedek(try await depo.yedekDosyalari(), ayarlar, uygulamaSurumu, simdi)
    }

    /// Açılış takasının güvenlik yedeği: Depo açılmadan önce, doğrudan klasörden.
    public static func al(kok: URL, ayarlar: YedekAyarlari, uygulamaSurumu: String,
                          simdi: Date = Date()) throws -> Yedek {
        yedek(try klasorDosyalari(kok), ayarlar, uygulamaSurumu, simdi)
    }

    /// Tarih tam saniyeye indirilir: ISO 8601 kesir taşımaz ve `coz(kodla(y)) == y` her zaman tutar.
    private static func yedek(_ dosyalar: [YedekDosyasi], _ ayarlar: YedekAyarlari,
                              _ uygulamaSurumu: String, _ simdi: Date) -> Yedek {
        Yedek(bicim: YedekBicimi.bicimAdi, surum: YedekBicimi.surum, uygulamaSurumu: uygulamaSurumu,
              tarih: Date(timeIntervalSince1970: simdi.timeIntervalSince1970.rounded(.down)),
              ayarlar: ayarlar, dosyalar: dosyalar)
    }

    /// `"Plaatje-yedek-2026-12-11.plaatje"`
    public static func dosyaAdi(_ t: Date, takvim: Calendar) -> String {
        "Plaatje-yedek-\(tarihParcasi(t, takvim: takvim)).\(YedekBicimi.uzanti)"
    }
}

/// `yyyy-MM-dd` (saatle: `yyyy-MM-dd-HHmmss`), takvimin saat dilimiyle.
func tarihParcasi(_ t: Date, takvim: Calendar, saatli: Bool = false) -> String {
    let g = takvim.dateComponents([.year, .month, .day, .hour, .minute, .second], from: t)
    func iki(_ n: Int?) -> String { let s = String(n ?? 0); return s.count < 2 ? "0" + s : s }
    let gun = "\(g.year ?? 0)-\(iki(g.month))-\(iki(g.day))"
    return saatli ? "\(gun)-\(iki(g.hour))\(iki(g.minute))\(iki(g.second))" : gun
}

/// Veri sekmesinin düğmeleri.
public enum YedekDugmesi: Sendable {
    case disaAktar, geriYukle
    /// Onay katmanındaki "Yükle ve yeniden aç".
    case onayla
}

/// Düğmenin adı ve simgesi (R3-25). İş sürerken simge yoktur: görünüm yerine küçük bir ilerleme çizer.
public func yedekDugmesi(_ d: YedekDugmesi, calisiyor: Bool) -> (ad: String, simge: String?) {
    switch (d, calisiyor) {
    case (.disaAktar, false): ("Yedeği dışa aktar…", "square.and.arrow.up")
    case (.disaAktar, true): ("Yedek hazırlanıyor…", nil)
    case (.geriYukle, false): ("Yedekten geri yükle…", "clock.arrow.circlepath")
    case (.geriYukle, true): ("Yedek okunuyor…", nil)
    case (.onayla, false): ("Yükle ve yeniden aç", nil)
    case (.onayla, true): ("Hazırlanıyor…", nil)
    }
}
