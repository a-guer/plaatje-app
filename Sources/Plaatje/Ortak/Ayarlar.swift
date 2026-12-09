#if os(macOS)
import Foundation

/// Ayarlar penceresindeki kalıcı değerler (anahtar hariç; o Anahtar Zinciri'ndedir).
struct Ayarlar: Equatable, Sendable {
    static let adresAnahtari = "cliproxyAdres"
    static let eszamanliAnahtari = "eszamanliCizim"
    static let sinirAnahtari = "gunlukCizimSiniri"

    static let eszamanliAraligi = 1...4
    static let sinirAraligi = 10...200
    static let sinirAdimi = 10
    static let varsayilanEszamanli = 2
    static let varsayilanSinir = 60

    var adres: String
    var eszamanli: Int
    var gunlukSinir: Int

    static func oku(_ d: UserDefaults = .standard) -> Ayarlar {
        func tam(_ anahtar: String, _ varsayilan: Int, _ aralik: ClosedRange<Int>) -> Int {
            guard d.object(forKey: anahtar) != nil else { return varsayilan }
            return min(max(d.integer(forKey: anahtar), aralik.lowerBound), aralik.upperBound)
        }
        return Ayarlar(adres: d.string(forKey: adresAnahtari) ?? "",
                       eszamanli: tam(eszamanliAnahtari, varsayilanEszamanli, eszamanliAraligi),
                       gunlukSinir: tam(sinirAnahtari, varsayilanSinir, sinirAraligi))
    }

    func yaz(_ d: UserDefaults = .standard) {
        d.set(adres.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Self.adresAnahtari)
        d.set(eszamanli, forKey: Self.eszamanliAnahtari)
        d.set(gunlukSinir, forKey: Self.sinirAnahtari)
    }

    /// Yalnız `http`/`https` ve bir sunucu adı taşıyan adresler geçerlidir.
    static func adresURL(_ metin: String) -> URL? {
        let temiz = metin.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: temiz),
              let sema = url.scheme?.lowercased(), sema == "http" || sema == "https",
              let sunucu = url.host, !sunucu.isEmpty else { return nil }
        return url
    }
}
#endif
