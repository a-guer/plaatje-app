import Foundation

/// Hollandaca sıklık listesi: satır numarası sıradır (1 = en sık). `veri/siklik/nl-siklik.txt`
/// dosyasından gelir. Eşleştirme NFC'ye çevrilmiş küçük harfle yapılır.
public struct SiklikListesi: Sendable, Equatable {
    private let kelimeler: [String]
    private let siralar: [String: Int]

    /// `#` ile başlayan ve boş satırlar atlanır. Satır kırpılır, NFC'ye çevrilir, küçük harfe
    /// çevrilir; harf içermeyen satır atlanır; tekrar eden kelime ilk sırasını korur.
    public init(metin: String) {
        var kelimeler: [String] = []
        var siralar: [String: Int] = [:]
        for ham in metin.split(whereSeparator: \.isNewline) {
            let kirpik = ham.trimmingCharacters(in: .whitespaces)
            if kirpik.isEmpty || kirpik.hasPrefix("#") { continue }
            let kelime = Self.normallestir(kirpik)
            guard kelime.contains(where: \.isLetter), siralar[kelime] == nil else { continue }
            kelimeler.append(kelime)
            siralar[kelime] = kelimeler.count
        }
        self.kelimeler = kelimeler
        self.siralar = siralar
    }

    public static func yukle(_ url: URL) throws -> SiklikListesi {
        SiklikListesi(metin: try String(contentsOf: url, encoding: .utf8))
    }

    public var sayi: Int { kelimeler.count }

    /// 1 tabanlı sıra; listede yoksa nil.
    public func sira(_ lemma: String) -> Int? {
        siralar[Self.normallestir(lemma.trimmingCharacters(in: .whitespaces))]
    }

    public func kelime(sira: Int) -> String? {
        kelimeler.indices.contains(sira - 1) ? kelimeler[sira - 1] : nil
    }

    private static func normallestir(_ s: String) -> String {
        s.precomposedStringWithCanonicalMapping.lowercased().precomposedStringWithCanonicalMapping
    }
}
