#if os(macOS)
import Foundation
import Security

/// CLIProxy anahtarı macOS Anahtar Zinciri'nde genel parola olarak durur.
/// Anahtar hiçbir günlüğe, hata iletisine ya da dosyaya yazılmaz; hata yalnız durum kodunu taşır.
enum AnahtarZinciri {
    static let servis = "Plaatje.CLIProxy"
    private static let hesap = "cliproxy"

    struct Hata: Error, Equatable {
        let durum: OSStatus
    }

    private static var temelSorgu: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: servis,
         kSecAttrAccount as String: hesap]
    }

    /// Okuma sonucu: anahtar yok ile erişimin reddedilmesi (ör. yeni derlemeden sonra "İzin verme")
    /// ayrı tutulur. `description` anahtarı asla içermez.
    enum Durum: Equatable, CustomStringConvertible {
        case mevcut(String)
        case yok
        case erisimYok(OSStatus)

        var anahtar: String? {
            if case .mevcut(let a) = self { return a }
            return nil
        }

        var description: String {
            switch self {
            case .mevcut: "mevcut(‹gizli›)"
            case .yok: "yok"
            case .erisimYok(let d): "erisimYok(\(d))"
            }
        }
    }

    static func oku() -> Durum {
        var sorgu = temelSorgu
        sorgu[kSecReturnData as String] = true
        sorgu[kSecMatchLimit as String] = kSecMatchLimitOne
        var sonuc: CFTypeRef?
        let durum = SecItemCopyMatching(sorgu as CFDictionary, &sonuc)
        switch durum {
        case errSecSuccess:
            guard let veri = sonuc as? Data, let anahtar = String(data: veri, encoding: .utf8),
                  !anahtar.isEmpty else { return .yok }
            return .mevcut(anahtar)
        case errSecItemNotFound:
            return .yok
        default:
            return .erisimYok(durum)
        }
    }

    /// Ayarlar'da gösterilen sakin not.
    static let erisimYokIletisi = "Anahtarı yeniden girip kaydet."

    static func yaz(_ anahtar: String) throws {
        let veri = Data(anahtar.utf8)
        let guncelleme = [kSecValueData as String: veri] as CFDictionary
        let durum = SecItemUpdate(temelSorgu as CFDictionary, guncelleme)
        switch durum {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            var ekle = temelSorgu
            ekle[kSecValueData as String] = veri
            ekle[kSecAttrLabel as String] = "Plaatje · CLIProxy anahtarı"
            let eklemeDurumu = SecItemAdd(ekle as CFDictionary, nil)
            guard eklemeDurumu == errSecSuccess else { throw Hata(durum: eklemeDurumu) }
        default:
            throw Hata(durum: durum)
        }
    }

    static func sil() {
        _ = SecItemDelete(temelSorgu as CFDictionary)
    }
}
#endif
