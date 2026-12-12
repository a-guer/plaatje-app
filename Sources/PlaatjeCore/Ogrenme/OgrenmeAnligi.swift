import Foundation

/// İlk taramanın sonucu (`tarama.json`). Görev 7 hesaplar.
public struct TaramaSonucu: Codable, Equatable, Sendable {
    public var tarih: Date
    public var tahmin: Int
    public var esik: Int
    public var bilinenler: [String]
    public var atlandi: Bool

    public init(tarih: Date, tahmin: Int, esik: Int, bilinenler: [String], atlandi: Bool) {
        self.tarih = tarih; self.tahmin = tahmin; self.esik = esik
        self.bilinenler = bilinenler; self.atlandi = atlandi
    }
}

/// Arayüz için öğrenme defterinin değişmez anlık görüntüsü.
public struct OgrenmeAnligi: Sendable, Equatable {
    public var kayitlar: [KelimeAnahtari: OgrenmeKaydi]
    public var tarama: TaramaSonucu?
    /// Gün anahtarı (`Zamanlayici.gun`, 04:00 sınırı).
    public var bugun: String
    /// Bu akşamın sönük lambaları, seçim sırasıyla.
    public var sonukler: [KelimeAnahtari]

    public init(kayitlar: [KelimeAnahtari: OgrenmeKaydi], tarama: TaramaSonucu?, bugun: String,
                sonukler: [KelimeAnahtari]) {
        self.kayitlar = kayitlar; self.tarama = tarama; self.bugun = bugun; self.sonukler = sonukler
    }

    public static let bos = OgrenmeAnligi(kayitlar: [:], tarama: nil, bugun: "", sonukler: [])

    /// Kaydın durumu; kayıt yoksa (ya da kayıt durum vermiyorsa) sıklık sırası tarama eşiğinin
    /// altındaki lemma `bilinen` sayılır. Liste ya da tarama yoksa `nil`.
    public func durum(_ a: KelimeAnahtari, siklik: SiklikListesi?) -> OgrenmeDurumu? {
        if let d = kayitlar[a]?.durum { return d }
        guard let tarama, let siklik, let sira = siklik.sira(a.lemma), sira <= tarama.esik else { return nil }
        return .bilinen
    }
}
