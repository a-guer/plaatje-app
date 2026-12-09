import Foundation

public enum MetinKaynagi: String, Codable, Sendable { case yapistirma, dosya, baglanti }

public struct Metin: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var baslik: String
    public var kaynak: MetinKaynagi
    public var sayfalar: [String]
    public var eklenme: Date
    public var sonSayfa: Int

    public init(id: UUID = UUID(), baslik: String, kaynak: MetinKaynagi, sayfalar: [String],
                eklenme: Date = Date(), sonSayfa: Int = 0) {
        self.id = id; self.baslik = baslik; self.kaynak = kaynak
        self.sayfalar = sayfalar; self.eklenme = eklenme; self.sonSayfa = sonSayfa
    }
}
