import Foundation

/// `plaatje-ayarlar.json` dosyasının saf ayrıştırıcısı. Anahtar hiçbir hata iletisinde ya da
/// metin dökümünde görünmez.
public struct AyarDosyasi: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public static let enBuyukBoyut = 64 * 1024
    public static let eszamanliAraligi = 1...4
    public static let sinirAraligi = 10...200

    public let adres: String?
    public let anahtar: String?
    public let eszamanli: Int?
    public let gunlukSinir: Int?

    public enum Hata: Error, Equatable, Sendable, LocalizedError {
        case buyuk, bozuk, bos, adres

        /// Sakin, anahtarsız Türkçe ileti.
        public var errorDescription: String? {
            switch self {
            case .buyuk: "Dosya çok büyük; ayar dosyası 64 KB'yi geçmemeli."
            case .bozuk: "Dosya okunamadı; biçimi bozuk görünüyor."
            case .bos: "Dosyada adres ya da anahtar yok."
            case .adres: "Dosyadaki adres geçerli değil."
            }
        }
    }

    public var description: String { "AyarDosyasi(adres: \(adres == nil ? "yok" : "‹gizli›"), anahtar: \(anahtar == nil ? "yok" : "‹gizli›"))" }
    public var debugDescription: String { description }

    /// Yalnız `http`/`https` ve bir sunucu adı taşıyan adresler geçerlidir.
    public static func adresURL(_ metin: String) -> URL? {
        let temiz = metin.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: temiz),
              let sema = url.scheme?.lowercased(), sema == "http" || sema == "https",
              let sunucu = url.host, !sunucu.isEmpty else { return nil }
        return url
    }

    public static func coz(_ veri: Data) throws -> AyarDosyasi {
        guard veri.count <= enBuyukBoyut else { throw Hata.buyuk }
        guard !veri.isEmpty else { throw Hata.bos }
        guard let nesne = (try? JSONSerialization.jsonObject(with: veri)) as? [String: Any] else { throw Hata.bozuk }

        func metin(_ ad: String) throws -> String? {
            guard let ham = nesne[ad], !(ham is NSNull) else { return nil }
            guard let s = ham as? String else { throw Hata.bozuk }
            let temiz = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return temiz.isEmpty ? nil : temiz
        }
        func tam(_ ad: String, _ aralik: ClosedRange<Int>) throws -> Int? {
            guard let ham = nesne[ad], !(ham is NSNull) else { return nil }
            // Mantıksal değer ve kesirli sayı tam sayı sayılmaz.
            guard let sayi = ham as? NSNumber, !mantiksalMi(sayi) else { throw Hata.bozuk }
            let d = sayi.doubleValue
            guard d == d.rounded(), abs(d) < 1e12 else { throw Hata.bozuk }
            return min(max(Int(d), aralik.lowerBound), aralik.upperBound)
        }

        let adres = try metin("adres")
        let anahtar = try metin("anahtar")
        let eszamanli = try tam("eszamanli", eszamanliAraligi)
        let sinir = try tam("gunlukSinir", sinirAraligi)
        if let adres, adresURL(adres) == nil { throw Hata.adres }
        guard adres != nil || anahtar != nil else { throw Hata.bos }
        return AyarDosyasi(adres: adres, anahtar: anahtar, eszamanli: eszamanli, gunlukSinir: sinir)
    }
}

/// `NSNumber` mantıksal değer (`true`/`false`) mi? Linux ve macOS'ta aynı davranır.
private func mantiksalMi(_ n: NSNumber) -> Bool {
    let tur = String(cString: n.objCType)
    return tur == "c" || tur == "B"
}
