#if os(macOS)
import Foundation
import PlaatjeCore

/// "Bağlantıyı dene" düğmesinin sonucu; metinler Türkçe, anahtar hiçbir yerde geçmez.
enum BaglantiSonucu: Equatable, Sendable {
    case basarili
    case anahtarHatali
    case anahtarEksik
    case adresHatali
    case ulasilamadi
    case yogun
    case sunucu(Int)
    case beklenmedik

    var metin: String {
        switch self {
        case .basarili: "Bağlandı"
        case .anahtarHatali: "Anahtar hatalı"
        case .anahtarEksik: "Anahtar girilmedi"
        case .adresHatali: "Adres hatalı"
        case .ulasilamadi: "Sunucuya ulaşılamadı"
        case .yogun: "Sunucu şu an yoğun"
        case .sunucu(let kod): "Sunucu hatası · \(kod)"
        case .beklenmedik: "Beklenmedik yanıt"
        }
    }

    /// SF Symbols adı.
    var simge: String {
        switch self {
        case .basarili: "checkmark.circle.fill"
        case .anahtarHatali, .anahtarEksik: "key.fill"
        case .adresHatali: "exclamationmark.triangle.fill"
        case .ulasilamadi: "network.slash"
        case .yogun: "hourglass"
        case .sunucu: "server.rack"
        case .beklenmedik: "questionmark.circle.fill"
        }
    }

    var basariliMi: Bool { self == .basarili }
}

enum BaglantiTesti {
    /// Küçük bir Haiku isteği: şema yok, düşünme yok.
    static var istek: MesajIstegi {
        MesajIstegi(model: "claude-haiku-5-5", maxTokens: 16,
                    system: "Bu bir bağlantı denemesidir. Yalnız tek sözcük yaz: tamam",
                    kullanici: "tamam", dusunme: false, efor: "low", jsonSema: nil)
    }

    static func dene(_ gonderici: any MesajGonderici) async -> BaglantiSonucu {
        do {
            _ = try await gonderici.gonder(istek)
            return .basarili
        } catch let h as YZHatasi {
            return sonuc(h)
        } catch {
            return .ulasilamadi
        }
    }

    static func sonuc(_ h: YZHatasi) -> BaglantiSonucu {
        switch h {
        case .yetkisiz: .anahtarHatali
        // Bağlantı denemesinde `ayarYok` geçersiz adres / ATS / TLS demektir.
        case .ayarYok: .adresHatali
        case .baglantiYok: .ulasilamadi
        case .kotaDoldu: .yogun
        case .sunucu(let kod): .sunucu(kod)
        // Model yanıt verdi: bağlantı ve anahtar çalışıyor.
        case .kesildi, .reddedildi: .basarili
        case .bicim: .beklenmedik
        }
    }
}

enum HataMetni {
    /// Uygulamanın geri kalanında (kart, sayfa çözümü) gösterilen kısa Türkçe ileti.
    static func genel(_ h: YZHatasi) -> String {
        switch h {
        case .ayarYok: "Adres ya da ayar hatalı"
        case .yetkisiz: "Anahtar hatalı"
        case .baglantiYok: "Sunucuya ulaşılamadı"
        case .kotaDoldu: "Sunucu şu an yoğun"
        case .sunucu: "Sunucu hatası"
        case .kesildi, .reddedildi, .bicim: "Yanıt okunamadı"
        }
    }
}
#endif
