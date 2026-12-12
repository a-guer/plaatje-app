import Foundation

// Kelime kartının ve hikâye karelerinin ortak sakin notları (R4-15). Plan 2'de macOS hedefindeydi
// (`KartMantigi.swift`); hikâye kareleri de aynı metin, simge ve eylemi taşısın diye çekirdeğe taşındı.

/// Bir notun yanındaki tek eylem.
public enum KartEylemi: Equatable, Sendable {
    case ayarlariAc, yenidenDene

    public var metin: String {
        switch self {
        case .ayarlariAc: "Ayarlar'ı aç"
        case .yenidenDene: "Yeniden dene"
        }
    }
}

/// Resim çizilemediğinde resim alanındaki sakin not (tasarım belgesindeki tablo).
public enum KartNotu: Equatable, Sendable {
    case baglantiYok, anahtarHatali, ayarHatali, yogun, yarin, cizilemedi, turBekleniyor

    public var metin: String {
        switch self {
        case .baglantiYok: "Bağlantı yok, gelince çizerim"
        case .anahtarHatali: "Ayarlar'daki anahtarı kontrol et"
        case .ayarHatali: "Ayarlar'daki sunucu adresini kontrol et"
        case .yogun: "Sunucu şu an yoğun, biraz sonra çizerim"
        case .yarin: "Bugünlük çizim hakkı doldu, yarın çizerim"
        case .cizilemedi: "Bu sefer çizemedim"
        case .turBekleniyor: "Tür belli olunca çizerim"
        }
    }

    /// SF Symbol.
    public var simge: String {
        switch self {
        case .baglantiYok: "wifi.slash"
        case .anahtarHatali: "key"
        case .ayarHatali: "gearshape"
        case .yogun: "hourglass"
        case .yarin: "moon.zzz"
        case .cizilemedi: "scribble"
        case .turBekleniyor: "ellipsis.circle"
        }
    }

    public var eylem: KartEylemi? {
        switch self {
        case .anahtarHatali, .ayarHatali: .ayarlariAc
        case .cizilemedi: .yenidenDene
        case .baglantiYok, .yogun, .yarin, .turBekleniyor: nil
        }
    }
}
