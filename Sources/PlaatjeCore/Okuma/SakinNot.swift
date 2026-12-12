import Foundation

/// Bir okuma aracının (kolaylaştırma, çeviri) hata notu: okumayı durdurmayan, sakin bir
/// şerit. Hiçbir zaman hata penceresi değildir.
public struct SakinNot: Equatable, Sendable {
    public enum Eylem: Equatable, Sendable {
        /// Düğme yok.
        case yok
        /// Aynı isteği yeniden dener.
        case yenidenDene
        /// Ayarlar'ı açar (bağlantı kurulmamış ya da anahtar reddedildi).
        case ayarlar
    }

    /// SF Symbols adı.
    public let simge: String
    public let metin: String
    public let eylem: Eylem
    /// Not açık kaldıkça kendiliğinden yeniden denenir: `baglantiSurumu` değişince ya da
    /// `SakinNotlar.yenidenDenemeSuresi` sonra, hangisi önce gelirse.
    public let kendiligindenYeniden: Bool

    public init(simge: String, metin: String, eylem: Eylem, kendiligindenYeniden: Bool) {
        self.simge = simge; self.metin = metin; self.eylem = eylem
        self.kendiligindenYeniden = kendiligindenYeniden
    }

    /// Notun düğmesinin etiketi (R3-25); eylemsiz notta nil. Kendiliğinden yeniden denenen not "şimdi
    /// dene" der (zaten bekliyor), öbür yeniden deneme "tekrar dene".
    public var dugme: String? {
        switch eylem {
        case .yok: nil
        case .yenidenDene: kendiligindenYeniden ? "şimdi dene" : "tekrar dene"
        case .ayarlar: "Ayarlar'ı aç"
        }
    }
}

/// Okuma araçlarının sakin notları (R3-25: metin seçimi çekirdekte, testle sabit).
public enum SakinNotlar {
    /// `kendiligindenYeniden` notunun bağlantı dönmese de yeniden denediği süre.
    public static let yenidenDenemeSuresi: Duration = .seconds(60)

    /// Kolaylaştırma isteği bu hatayla bittiğinde şeritte görünen not. `ayarlarTamam`: adres ve anahtar
    /// girilmiş; `ayarYok` o zaman "kurulmadı" değil, adres sorunu demektir. `ornek`: örnek kitaplık (ağsız,
    /// Ayarlar salt okunur): `ayarYok` orada `ornekteKapali` olur.
    public static func kolaylastirma(_ h: YZHatasi, ayarlarTamam: Bool, ornek: Bool = false) -> SakinNot {
        if ornek, h == .ayarYok { return ornekteKapali }
        return switch h {
        case .baglantiYok, .sunucu:
            SakinNot(simge: "wifi.slash", metin: "Bağlantı yok, gelince kolaylaştırırım",
                     eylem: .yenidenDene, kendiligindenYeniden: true)
        case .kotaDoldu:
            SakinNot(simge: "hourglass", metin: "Şu an yoğun, biraz sonra yeniden denerim",
                     eylem: .yenidenDene, kendiligindenYeniden: true)
        case .ayarYok:
            SakinNot(simge: "gearshape",
                     metin: ayarlarTamam ? "Sunucu adresini kontrol et" : "Kolaylaştırmak için bağlantıyı kur",
                     eylem: .ayarlar, kendiligindenYeniden: false)
        case .yetkisiz:
            SakinNot(simge: "key", metin: "Bağlantı anahtarı kabul edilmedi",
                     eylem: .ayarlar, kendiligindenYeniden: false)
        case .kesildi, .bicim, .reddedildi:
            SakinNot(simge: "exclamationmark.circle", metin: "Bu sayfayı şu an kolaylaştıramadım",
                     eylem: .yenidenDene, kendiligindenYeniden: false)
        }
    }

    /// Cümle çevirisi isteği bu hatayla bittiğinde baloncukta görünen not; `kolaylastirma` ile aynı tablo ve
    /// aynı örnek kitaplık kuralı.
    public static func ceviri(_ h: YZHatasi, ayarlarTamam: Bool, ornek: Bool = false) -> SakinNot {
        if ornek, h == .ayarYok { return ornekteKapali }
        return switch h {
        case .baglantiYok, .sunucu:
            SakinNot(simge: "wifi.slash", metin: "Bağlantı yok, gelince çeviririm",
                     eylem: .yenidenDene, kendiligindenYeniden: true)
        case .kotaDoldu:
            SakinNot(simge: "hourglass", metin: "Şu an yoğun, biraz sonra yeniden denerim",
                     eylem: .yenidenDene, kendiligindenYeniden: true)
        case .ayarYok:
            SakinNot(simge: "gearshape",
                     metin: ayarlarTamam ? "Sunucu adresini kontrol et" : "Çeviri için bağlantıyı kur",
                     eylem: .ayarlar, kendiligindenYeniden: false)
        case .yetkisiz:
            SakinNot(simge: "key", metin: "Bağlantı anahtarı kabul edilmedi",
                     eylem: .ayarlar, kendiligindenYeniden: false)
        case .kesildi, .bicim, .reddedildi:
            SakinNot(simge: "exclamationmark.circle", metin: "Bu cümleyi şu an çeviremedim",
                     eylem: .yenidenDene, kendiligindenYeniden: false)
        }
    }

    /// Örnek kitaplıkta (ağsız) önbellekte kolay sürümü olmayan sayfa kolaylaştırılamaz; Ayarlar orada
    /// salt okunur olduğundan not bir yere götürmez.
    public static let ornekteKapali = SakinNot(simge: "lock", metin: ornekKitaplikNotu,
                                               eylem: .yok, kendiligindenYeniden: false)

    /// Asıl sayfa zaten okurun düzeyindeyse (`KolaySayfa.ayni`) şeritte birkaç saniye görünür.
    public static let zatenKolay = "Bu sayfa zaten kolay; asıl metni okuyorsun"
}
