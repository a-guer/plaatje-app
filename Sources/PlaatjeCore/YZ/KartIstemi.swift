import Foundation

public enum KartIstemi {
    static let sistem = """
    Sen bir Hollandaca öğretmenisin; Türkçe konuşan bir öğrenci için tek bir sözcüğün kart içeriğini hazırlarsın. Kullanıcı lemmayı, sözcük türünü ve sözcüğün geçtiği cümleyi verir.

    Kurallar:
    - anlam: en çok 40 karakter, tek satır Türkçe anlam; bu cümledeki anlam.
    - aha: en çok 40 karakter; sözcüğün literal anlamı ya da köken hikâyesi (örn. ziekenhuis: "hastalar evi"). Yoksa boş dize.
    - artikel: yalnızca isimlerde "de" ya da "het"; diğer türlerde null. cogul: yalnızca isimlerde çoğul biçim; yoksa null.
    - parcalar: sözcük birleşik ya da ekli değilse boş dizi. Her parçada anahtar (biçimbirimin küçük harfli kök biçimi, örn. zieken için ziek), metin (sözcükteki hâli) ve anlam (Türkçe).
    - aile: en çok 4 yaygın Hollandaca kelime; her biri parçalardan birini taşır. Parça yoksa aynı kökten kelimeler.
    - ornek: kısa, B1 düzeyinde bir Hollandaca cümle (nl) ve Türkçe çevirisi (tr); gereksizse null.
    - ayrilabilir: yalnızca ayrılabilen fiillerde en çok 3 biçim (ik bel op, opgebeld, om op te bellen); diğerlerinde boş dizi.
    Yalnızca şemaya uyan JSON döndür.
    """

    static let sema: JSONDegeri = {
        func nesne(_ o: [String: JSONDegeri]) -> JSONDegeri { .nesne(o) }
        func yazi(_ s: String) -> JSONDegeri { .yazi(s) }
        let metin = nesne(["type": yazi("string")])
        func gerekli(_ a: [String]) -> JSONDegeri { .dizi(a.map(yazi)) }
        let parca = nesne([
            "type": yazi("object"),
            "properties": nesne(["anahtar": metin, "metin": metin, "anlam": metin]),
            "required": gerekli(["anahtar", "metin", "anlam"]),
            "additionalProperties": .mantik(false),
        ])
        let ornek = nesne([
            "type": .dizi([yazi("object"), yazi("null")]),
            "properties": nesne(["nl": metin, "tr": metin]),
            "required": gerekli(["nl", "tr"]),
            "additionalProperties": .mantik(false),
        ])
        return nesne([
            "type": yazi("object"),
            "properties": nesne([
                "anlam": metin,
                "aha": metin,
                "artikel": nesne([
                    "type": .dizi([yazi("string"), yazi("null")]),
                    "enum": .dizi([yazi("de"), yazi("het"), .bos]),
                ]),
                "cogul": nesne(["type": .dizi([yazi("string"), yazi("null")])]),
                "parcalar": nesne(["type": yazi("array"), "items": parca]),
                "aile": nesne(["type": yazi("array"), "items": metin]),
                "ornek": ornek,
                "ayrilabilir": nesne(["type": yazi("array"), "items": metin]),
            ]),
            "required": gerekli(["anlam", "aha", "artikel", "cogul", "parcalar", "aile", "ornek", "ayrilabilir"]),
            "additionalProperties": .mantik(false),
        ])
    }()

    public static func istek(anahtar: KelimeAnahtari, tur: SozcukTuru, cumle: String) -> MesajIstegi {
        MesajIstegi(
            model: "claude-haiku-5-5", maxTokens: 8000, system: sistem,
            kullanici: "Lemma: \(anahtar.lemma)\nTür: \(tur.rawValue)\nCümle: \(cumle)",
            dusunme: true, efor: "low", jsonSema: sema, zamanAsimi: Cozumleme.zamanAsimi)
    }

    private static func kirp(_ s: String, _ sinir: Int = 40) -> String {
        s.count <= sinir ? s : String(s.prefix(sinir - 1)) + "…"
    }

    public static func ayristir(_ metin: String) throws(YZHatasi) -> KartIcerigi {
        var kart: KartIcerigi
        do {
            kart = try JSONDecoder().decode(KartIcerigi.self, from: Data(metin.utf8))
        } catch {
            throw .bicim
        }
        kart.anlam = kirp(kart.anlam)
        kart.aha = kirp(kart.aha)
        kart.aile = Array(kart.aile.prefix(4))
        kart.ayrilabilir = Array(kart.ayrilabilir.prefix(3))
        kart.parcalar = kart.parcalar.map {
            Parca(anahtar: $0.anahtar.lowercased(), metin: $0.metin, anlam: $0.anlam)
        }
        return kart
    }

    public static func getir(anahtar: KelimeAnahtari, tur: SozcukTuru, cumle: String,
                             gonderici: MesajGonderici) async throws -> KartIcerigi {
        try await bicimdeBirKezDene(gonderici: gonderici, istek: istek(anahtar: anahtar, tur: tur, cumle: cumle),
                                    ayristir: ayristir)
    }
}
