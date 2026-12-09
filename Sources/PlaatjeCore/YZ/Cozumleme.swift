import Foundation

public struct SozcukCozumu: Codable, Equatable, Sendable {
    public var i: Int
    public var lemma: String
    public var tur: SozcukTuru
    public var artikel: Artikel?
    public var anlamNo: Int
    public var bagli: Int?

    public init(i: Int, lemma: String, tur: SozcukTuru, artikel: Artikel?, anlamNo: Int, bagli: Int?) {
        self.i = i
        self.lemma = lemma
        self.tur = tur
        self.artikel = artikel
        self.anlamNo = anlamNo
        self.bagli = bagli
    }
}

public struct SayfaCozumu: Codable, Equatable, Sendable {
    public var sozcukler: [SozcukCozumu]

    public init(sozcukler: [SozcukCozumu]) { self.sozcukler = sozcukler }

    /// Sözcüğün anahtarı; ayrık parçacıkta, ona bağlanan fiilin anahtarı.
    public func anahtar(_ i: Int) -> KelimeAnahtari? {
        guard let s = sozcukler.first(where: { $0.i == i }) else { return nil }
        let kaynak = sozcukler.first(where: { $0.bagli == i }) ?? s
        return KelimeAnahtari(lemma: kaynak.lemma, anlamNo: kaynak.anlamNo)
    }
}

public enum Cozumleme {
    static let sistem = """
    Sen bir Hollandaca dil çözümleyicisisin. Kullanıcı, bir okuma sayfasındaki sözcükleri "numara:sözcük" biçiminde ve ardından özgün metni verir. Her numara için tam bir kayıt döndür; numara atlama, ekleme ya da yineleme.

    Kurallar:
    - lemma: sözcüğün sözlük biçimi, küçük harfle. Fiillerde mastar (regent → regenen), isimlerde tekil (huizen → huis), sıfatlarda yalın biçim (grote → groot). Çekimli ya da kısaltılmış biçimleri sözlük biçimine indir.
    - tur: isim, fiil, sifat, zarf, islev, ozelAd, sayi veya diger. İşlev sözcükleri (de, het, en, naar, ik, die …) islev; özel adlar (kişi, yer, kurum) ozelAd; sayılar ve rakamlar sayi.
    - artikel: yalnızca isimlerde "de" ya da "het"; diğer her tür için null.
    - anlamNo: normalde 1. Yalnızca birbiriyle ilgisiz anlamları olan sözcüklerde (örn. bank: 1 sıra, 2 banka) 2 ve üstü ver; bağlama uyan anlamın numarasını yaz. Aynı anlamın yakın kullanımları için hep 1.
    - bagli: ayrılabilen fiillerde fiil sözcüğünün kaydında, ayrık parçacığın numarası; yoksa null. Örnek: "belt … op" cümlesinde belt kaydında lemma "opbellen" ve bagli = op'un numarası; op kaydında da lemma "opbellen". Parçacığın kendi bagli değeri null.
    Yalnızca şemaya uyan JSON döndür.
    """

    static let sema: JSONDegeri = {
        func nesne(_ o: [String: JSONDegeri]) -> JSONDegeri { .nesne(o) }
        func yazi(_ s: String) -> JSONDegeri { .yazi(s) }
        let ogeler = nesne([
            "type": yazi("object"),
            "properties": nesne([
                "i": nesne(["type": yazi("integer")]),
                "lemma": nesne(["type": yazi("string")]),
                "tur": nesne([
                    "type": yazi("string"),
                    "enum": .dizi(["isim", "fiil", "sifat", "zarf", "islev", "ozelAd", "sayi", "diger"].map(yazi)),
                ]),
                "artikel": nesne([
                    "type": .dizi([yazi("string"), yazi("null")]),
                    "enum": .dizi([yazi("de"), yazi("het"), .bos]),
                ]),
                "anlamNo": nesne(["type": yazi("integer")]),
                "bagli": nesne(["type": .dizi([yazi("integer"), yazi("null")])]),
            ]),
            "required": .dizi(["i", "lemma", "tur", "artikel", "anlamNo", "bagli"].map(yazi)),
            "additionalProperties": .mantik(false),
        ])
        return nesne([
            "type": yazi("object"),
            "properties": nesne(["sozcukler": nesne(["type": yazi("array"), "items": ogeler])]),
            "required": .dizi([yazi("sozcukler")]),
            "additionalProperties": .mantik(false),
        ])
    }()

    public static func istek(belirtecler: [Belirtec]) -> MesajIstegi {
        let liste = belirtecler.filter(\.kelimeMi).enumerated()
            .map { "\($0.offset):\($0.element.metin)" }.joined(separator: " ")
        let metin = belirtecler.map(\.metin).joined()
        return MesajIstegi(
            model: "claude-haiku-5-5", maxTokens: 8000, system: sistem,
            kullanici: "Sözcükler:\n\(liste)\n\nMetin:\n\(metin)",
            dusunme: true, efor: "low", jsonSema: sema)
    }

    public static func ayristir(_ metin: String, kelimeSayisi: Int) throws(YZHatasi) -> SayfaCozumu {
        let cozum: SayfaCozumu
        do {
            cozum = try JSONDecoder().decode(SayfaCozumu.self, from: Data(metin.utf8))
        } catch {
            throw .bicim
        }
        guard cozum.sozcukler.count == kelimeSayisi,
              Set(cozum.sozcukler.map(\.i)) == Set(0..<kelimeSayisi),
              cozum.sozcukler.allSatisfy({ s in s.bagli.map { (0..<kelimeSayisi).contains($0) && $0 != s.i } ?? true })
        else { throw .bicim }
        return cozum
    }

    public static func coz(belirtecler: [Belirtec], gonderici: MesajGonderici) async throws -> SayfaCozumu {
        let istek = istek(belirtecler: belirtecler)
        let sayi = belirtecler.filter(\.kelimeMi).count
        return try await bicimdeBirKezDene(gonderici: gonderici, istek: istek) { (m: String) throws(YZHatasi) in
            try ayristir(m, kelimeSayisi: sayi)
        }
    }
}
