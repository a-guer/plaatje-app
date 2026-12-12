import Foundation

public struct KelimeAnahtari: Hashable, Codable, Sendable, CustomStringConvertible {
    public let lemma: String
    public let anlamNo: Int

    public init(lemma: String, anlamNo: Int) {
        self.lemma = lemma.lowercased()
        self.anlamNo = anlamNo
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(lemma: try c.decode(String.self, forKey: .lemma),
                  anlamNo: try c.decode(Int.self, forKey: .anlamNo))
    }

    public var description: String { "\(lemma)#\(anlamNo)" }
}

public enum Artikel: String, Codable, Sendable { case de, het }

public enum SozcukTuru: String, Codable, Sendable {
    case isim, fiil, sifat, zarf, islev, ozelAd, sayi, diger

    /// Bu tür resim alır mı: işlev sözcüğü, özel ad ve sayı çizilmez. Çizim isteyen (`KelimeServisi`),
    /// okumada resim gösteren (`resimliMetin`), kartın resim alanı ve "Resmi yeniden çiz" hep bu tek
    /// kuralı sorar; kopyalar birbirinden kaymasın.
    public var cizilir: Bool {
        switch self {
        case .islev, .ozelAd, .sayi: false
        case .isim, .fiil, .sifat, .zarf, .diger: true
        }
    }
}

public struct Parca: Codable, Equatable, Sendable {
    public var anahtar: String
    public var metin: String
    public var anlam: String

    public init(anahtar: String, metin: String, anlam: String) {
        self.anahtar = anahtar; self.metin = metin; self.anlam = anlam
    }
}

public struct Ornek: Codable, Equatable, Sendable {
    public var nl: String
    public var tr: String

    public init(nl: String, tr: String) { self.nl = nl; self.tr = tr }
}

public struct KartIcerigi: Codable, Equatable, Sendable {
    public var anlam: String
    public var aha: String
    public var artikel: Artikel?
    public var cogul: String?
    public var parcalar: [Parca]
    public var aile: [String]
    public var ornek: Ornek?
    public var ayrilabilir: [String]

    public init(anlam: String, aha: String, artikel: Artikel? = nil, cogul: String? = nil,
                parcalar: [Parca] = [], aile: [String] = [], ornek: Ornek? = nil,
                ayrilabilir: [String] = []) {
        self.anlam = anlam; self.aha = aha; self.artikel = artikel; self.cogul = cogul
        self.parcalar = parcalar; self.aile = aile; self.ornek = ornek
        self.ayrilabilir = ayrilabilir
    }
}

public struct CizimKaydi: Codable, Equatable, Sendable {
    public var dosya: String
    public var teknik: String
    public var sahne: String
    public var kopru: String?
    public var tarih: Date

    public init(dosya: String, teknik: String, sahne: String, kopru: String? = nil, tarih: Date) {
        self.dosya = dosya; self.teknik = teknik; self.sahne = sahne
        self.kopru = kopru; self.tarih = tarih
    }
}

public struct KelimeKaydi: Codable, Equatable, Identifiable, Sendable {
    public var id: KelimeAnahtari
    public var tur: SozcukTuru
    public var kart: KartIcerigi?
    public var cizimler: [CizimKaydi]
    public var eklenme: Date
    /// `true`: tür çözümlemeden geldi (gerçek `diger` dahil). `nil` (Plan 1 dosyası) ya da `false`:
    /// `diger` yüzey biçiminin yer tutucusu olabilir (K14).
    public var turBelli: Bool?

    public init(id: KelimeAnahtari, tur: SozcukTuru, kart: KartIcerigi? = nil,
                cizimler: [CizimKaydi] = [], eklenme: Date, turBelli: Bool? = nil) {
        self.id = id; self.tur = tur; self.kart = kart
        self.cizimler = cizimler; self.eklenme = eklenme; self.turBelli = turBelli
    }

    public var turBiliniyor: Bool { tur != .diger || turBelli == true }

    public var guncelCizim: CizimKaydi? { cizimler.last }
}
