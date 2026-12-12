import Foundation

/// Kolaylaştırma isteminin okura ait girdileri (K4).
public struct KolayHazirlik: Equatable, Sendable {
    /// Bu sayfada okurun bilmediği içerik lemmaları, sayfa sırasıyla.
    public var bilinmeyenler: [String]
    /// Okurun kayıtlarından bildiği lemmalardan bir örnek.
    public var bilinenler: [String]
    /// Geçerli tarama eşiği; yoksa `nil` ("0 kelime" asla yazılmaz, R3-12).
    public var esik: Int?

    public init(bilinmeyenler: [String], bilinenler: [String], esik: Int?) {
        self.bilinmeyenler = bilinmeyenler; self.bilinenler = bilinenler; self.esik = esik
    }
}

/// Gövde çözümünden istem girdileri. Bilinmeyenler: işlev sözcüğü, özel ad, sayı ve ayrık parçacık
/// dışındaki, durumu tanıdık/oturdu/bilinen olmayan lemmalar (yüzdenin ölçüsüyle aynı), tekrarsız.
/// Bilinenler: kayıtlarda durumu bu üçünden biri olan lemmalar, anahtar sırasıyla.
public func kolayHazirlik(govdeCozumu: SayfaCozumu, anlik: OgrenmeAnligi, siklik: SiklikListesi?,
                          enFazlaBilinmeyen: Int = 120, enFazlaBilinen: Int = 300) -> KolayHazirlik {
    func biliniyor(_ a: KelimeAnahtari) -> Bool {
        switch anlik.durum(a, siklik: siklik) {
        case .tanidik?, .oturdu?, .bilinen?: true
        default: false
        }
    }
    let parcaciklar = Set(govdeCozumu.sozcukler.compactMap(\.bagli))
    var gorulen = Set<String>()
    var bilinmeyenler: [String] = []
    for s in govdeCozumu.sozcukler.sorted(by: { $0.i < $1.i }) {
        guard s.tur != .islev, s.tur != .ozelAd, s.tur != .sayi, !parcaciklar.contains(s.i),
              !biliniyor(KelimeAnahtari(lemma: s.lemma, anlamNo: s.anlamNo)),
              gorulen.insert(s.lemma).inserted else { continue }
        bilinmeyenler.append(s.lemma)
        if bilinmeyenler.count == enFazlaBilinmeyen { break }
    }
    var bilinenGorulen = Set<String>()
    let bilinenler = anlik.kayitlar.keys
        .filter(biliniyor)
        .sorted { $0.description < $1.description }
        .map(\.lemma)
        .filter { bilinenGorulen.insert($0).inserted }
    var esik: Int?
    if siklik != nil, let t = anlik.tarama, !t.atlandi, t.esik > 0 { esik = t.esik }
    return KolayHazirlik(bilinmeyenler: bilinmeyenler, bilinenler: Array(bilinenler.prefix(enFazlaBilinen)),
                         esik: esik)
}

public enum KolayIstemi {
    /// Önbellekteki kolay sayfanın istem sürümü: istem değişince artar, eski kayıtlar yok sayılır.
    public static let surum = 1
    /// Hedef yüzde: sözcüklerin en az bu kadarı bilinen.
    public static let hedef = 95
    public static let zamanAsimi: Duration = .seconds(90)

    static let sistem = """
    Sen Hollandaca öğrenen bir okur için metinleri sadeleştiren bir editörsün. Kullanıcı bir okuma sayfasını, okurun bu sayfada bilmediği kelimeleri, bildiği kelimelerden bir örneği ve varsa okurun bildiği en sık kelime sayısını verir.

    Kurallar:
    - Sayfayı, sözcüklerin en az %95'i okurun bildiği kelimeler olacak biçimde yeniden yaz.
    - Bilinmeyen kelimelerin yerine okurun bildiği ya da çok yaygın, basit kelimeleri kullan; uzun cümleleri bölebilirsin.
    - Anlamı koru; yeni bilgi ekleme, bilgi atlama.
    - Özel adları, sayıları ve paragraf düzenini olduğu gibi bırak.
    - Bilinmeyen bir kelimenin basit karşılığı yoksa ve anlam için şartsa kelimeyi bırak.
    - Önceki deneme verilmişse onu düzelt: içinde hâlâ bilinmeyen kelimeleri de değiştir.
    - Paragrafları boş bir satırla ayır.
    - Yalnızca Hollandaca yaz; çeviri, açıklama ya da not ekleme.
    Yalnızca şemaya uyan JSON döndür.
    """

    static let sema: JSONDegeri = .nesne([
        "type": .yazi("object"),
        "properties": .nesne(["metin": .nesne(["type": .yazi("string")])]),
        "required": .dizi([.yazi("metin")]),
        "additionalProperties": .mantik(false),
    ])

    /// `govde`: başlık paragrafı olmadan sayfa gövdesi. `onceki`: ikinci turda ilk turun gövdesi.
    public static func istek(govde: String, hazirlik: KolayHazirlik, onceki: String? = nil) -> MesajIstegi {
        var satirlar: [String] = []
        if !hazirlik.bilinmeyenler.isEmpty {
            satirlar.append("Okurun bilmediği kelimeler: " + hazirlik.bilinmeyenler.joined(separator: ", "))
        }
        if !hazirlik.bilinenler.isEmpty {
            satirlar.append("Okurun bildiği kelimelerden bazıları: " + hazirlik.bilinenler.joined(separator: ", "))
        }
        if let esik = hazirlik.esik, esik > 0 {
            satirlar.append("Okur Hollandacanın en sık yaklaşık \(esik) kelimesini biliyor.")
        }
        if let onceki {
            satirlar.append("Önceki deneme (içindeki bilinmeyen kelimeleri de değiştir):\n\(onceki)")
        }
        let sayfa = "Sayfa:\n\(govde)"
        let kullanici = satirlar.isEmpty ? sayfa : satirlar.joined(separator: "\n") + "\n\n" + sayfa
        return MesajIstegi(
            model: "claude-sonnet-5-5", maxTokens: 16000, system: sistem, kullanici: kullanici,
            dusunme: true, efor: "medium", jsonSema: sema, zamanAsimi: zamanAsimi)
    }

    /// `\r\n` → `\n`, üç ve daha çok satır sonu → iki; baştaki ve sondaki boşluk atılır.
    static func duzelt(_ s: String) -> String {
        s.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func sozcukSayisi(_ s: String) -> Int { belirtecle(s).filter(\.kelimeMi).count }

    static func paragrafSayisi(_ s: String) -> Int {
        duzelt(s).components(separatedBy: "\n\n")
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }

    /// `asil`: Sonnet'e giden gövde. JSON değilse, metin boşsa, uzunluk asılın 0,5–1,6 katı dışındaysa
    /// (asıl 10 sözcükten kısaysa sınır yok) ya da paragraf sayısı 1'den fazla farklıysa `.bicim` (R3-22).
    public static func ayristir(_ m: String, asil: String) throws(YZHatasi) -> String {
        struct Yanit: Decodable { let metin: String }
        let yanit: Yanit
        do {
            yanit = try JSONDecoder().decode(Yanit.self, from: Data(m.utf8))
        } catch {
            throw .bicim
        }
        let metin = duzelt(yanit.metin)
        guard !metin.isEmpty else { throw .bicim }
        let asilSozcuk = sozcukSayisi(asil)
        if asilSozcuk >= 10 {
            let n = Double(sozcukSayisi(metin)), a = Double(asilSozcuk)
            guard n >= 0.5 * a, n <= 1.6 * a else { throw .bicim }
        }
        guard abs(paragrafSayisi(metin) - paragrafSayisi(asil)) <= 1 else { throw .bicim }
        return metin
    }
}
