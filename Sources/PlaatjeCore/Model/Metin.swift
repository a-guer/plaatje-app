import Foundation

public enum MetinKaynagi: String, Codable, Sendable { case yapistirma, dosya, baglanti, epub }

/// Bir kitabın bölümü (K9): başlığı ve ilk sayfasının (0 tabanlı) indisi.
public struct MetinBolumu: Codable, Equatable, Sendable {
    public var baslik: String
    public var ilkSayfa: Int

    public init(baslik: String, ilkSayfa: Int) {
        self.baslik = baslik; self.ilkSayfa = ilkSayfa
    }
}

/// Metnin okuma konumu (R4-19): sayfa çevirmek yalnız bu küçük kaydı yazar (`konumlar/<UUID>.json`),
/// metnin kendi dosyasını değil.
public struct MetinKonumu: Codable, Equatable, Sendable {
    public var sonSayfa: Int
    public var kolayGorunum: Bool?

    public init(sonSayfa: Int, kolayGorunum: Bool?) {
        self.sonSayfa = sonSayfa; self.kolayGorunum = kolayGorunum
    }
}

public struct Metin: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var baslik: String
    public var kaynak: MetinKaynagi
    public var sayfalar: [String]
    public var eklenme: Date
    public var sonSayfa: Int
    /// Okunan sürüm: `true` kolay metin; `nil` (Plan 1 dosyaları) ya da `false` asıl metin (K5).
    public var kolayGorunum: Bool?
    /// Web bağlantısından alınan metnin (son) adresi; `nil` başka kaynaklar ve eski dosyalar.
    public var adres: String?
    /// E-kitabın bölümleri, `ilkSayfa`'ya göre artan sırada; `nil` bölümsüz metinler ve eski dosyalar.
    public var bolumler: [MetinBolumu]?

    public init(id: UUID = UUID(), baslik: String, kaynak: MetinKaynagi, sayfalar: [String],
                eklenme: Date = Date(), sonSayfa: Int = 0, kolayGorunum: Bool? = nil,
                adres: String? = nil, bolumler: [MetinBolumu]? = nil) {
        self.id = id; self.baslik = baslik; self.kaynak = kaynak
        self.sayfalar = sayfalar; self.eklenme = eklenme; self.sonSayfa = sonSayfa
        self.kolayGorunum = kolayGorunum
        self.adres = adres
        self.bolumler = bolumler
    }
}
