import Foundation

/// Tek cümlenin Türkçe çevirisi (istek üzerine, Haiku). Hiçbir yerde kendiliğinden istenmez.
public enum CeviriIstemi {
    public static let zamanAsimi: Duration = .seconds(30)
    /// Çevirinin en çok karakter sayısı; aşılırsa sözcük sınırında kırpılıp `…` eklenir.
    static let enFazlaKarakter = 600

    static let sistem = """
    Sen Hollandacadan Türkçeye çeviri yapan bir çevirmensin. Kullanıcı bir cümleyi ve cümlenin geçtiği paragrafı verir.
    Yalnızca verilen cümleyi doğal ve sade Türkçeye çevir; paragrafı yalnız anlamı netleştirmek için kullan.
    Açıklama, not ya da tırnak ekleme.
    Yalnızca şemaya uyan JSON döndür.
    """

    static let sema: JSONDegeri = .nesne([
        "type": .yazi("object"),
        "properties": .nesne(["ceviri": .nesne(["type": .yazi("string")])]),
        "required": .dizi([.yazi("ceviri")]),
        "additionalProperties": .mantik(false),
    ])

    public static func istek(cumle: String, baglam: String) -> MesajIstegi {
        MesajIstegi(
            model: "claude-haiku-5-5", maxTokens: 2000, system: sistem,
            kullanici: "Cümle:\n\(cumle)\n\nParagraf:\n\(baglam)",
            dusunme: true, efor: "low", jsonSema: sema, zamanAsimi: zamanAsimi)
    }

    /// Bütün çeviriyi sarabilecek tırnak çiftleri (açılış, kapanış). Tek tırnak (`'`) yok: Türkçede kesme
    /// işaretidir (`'s-Hertogenbosch'a`).
    private static let tirnakCiftleri: [(Character, Character)] = [
        ("\"", "\""), ("“", "”"), ("„", "”"), ("„", "“"), ("”", "”"), ("«", "»"), ("»", "«"),
    ]

    /// Boşluk kırpılır; bütün metni saran eş bir tırnak çifti (iç metinde o çiftin tırnağı yoksa) atılır.
    /// Diyalogdaki tırnaklar (`"Gel," dedi.`) olduğu gibi kalır.
    static func sarmalayanTirnakAt(_ metin: String) -> String {
        var t = metin.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.count >= 2, let ilk = t.first, let son = t.last,
              let cift = tirnakCiftleri.first(where: { $0.0 == ilk && $0.1 == son }) {
            let ic = t.dropFirst().dropLast()
            guard !ic.contains(cift.0), !ic.contains(cift.1) else { break }
            t = ic.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return t
    }

    /// JSON değilse ya da çeviri (boşluk ve saran tırnak çifti atılınca) boşsa `.bicim`.
    public static func ayristir(_ m: String) throws(YZHatasi) -> String {
        struct Yanit: Decodable { let ceviri: String }
        let yanit: Yanit
        do { yanit = try JSONDecoder().decode(Yanit.self, from: Data(m.utf8)) } catch { throw .bicim }
        let ceviri = sarmalayanTirnakAt(yanit.ceviri)
        guard !ceviri.isEmpty else { throw .bicim }
        guard ceviri.count > enFazlaKarakter else { return ceviri }
        let kirpik = String(ceviri.prefix(enFazlaKarakter))
        var kes = kirpik
        // Sözcüğün ortasından kesildiyse son boşluğa kadar geri gel (hiç boşluk yoksa olduğu gibi).
        let sonraki = ceviri[ceviri.index(ceviri.startIndex, offsetBy: enFazlaKarakter)]
        if !sonraki.isWhitespace, let b = kirpik.lastIndex(where: \.isWhitespace) { kes = String(kirpik[..<b]) }
        return kes.trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }
}

/// Önbellek anahtarı: NFC, art arda boşluklar tek boşluk, kırpılmış, kararlı özet.
public func cumleAnahtari(_ cumle: String) -> String {
    let duz = cumle.precomposedStringWithCanonicalMapping
        .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
    return ozetMetni(kararliOzet(duz))
}
