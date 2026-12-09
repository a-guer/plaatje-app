import Foundation

public struct Cizim: Equatable, Sendable {
    public var teknik: String
    public var sahne: String
    public var kopru: String?
    public var svg: String

    public init(teknik: String, sahne: String, kopru: String?, svg: String) {
        self.teknik = teknik
        self.sahne = sahne
        self.kopru = kopru
        self.svg = svg
    }
}

public enum CizimIstemi {
    private static let model = "claude-opus-5-5"

    private static func istek(sistem: String, kullanici: String) -> MesajIstegi {
        MesajIstegi(model: model, maxTokens: 16000, system: sistem, kullanici: kullanici,
                    dusunme: false, efor: "medium", jsonSema: nil)
    }

    public static func kelimeIstegi(anahtar: KelimeAnahtari, anlam: String) -> MesajIstegi {
        istek(sistem: CizimTarzi.kelime, kullanici: "Kelime: \"\(anahtar.lemma)\" (anlamı: \(anlam))")
    }

    public static func parcaIstegi(anahtar: String, anlam: String) -> MesajIstegi {
        istek(sistem: CizimTarzi.parca, kullanici: "Parça: \"\(anahtar)\" (anlamı: \(anlam))")
    }

    public static func ayristir(_ metin: String) throws(YZHatasi) -> Cizim {
        guard let bas = metin.range(of: "<svg"),
              let son = metin.range(of: "</svg>", options: .backwards),
              bas.lowerBound < son.lowerBound else { throw .bicim }
        let ham = String(metin[bas.lowerBound..<son.upperBound])
        let svg = try svgTemizle(ham)

        var teknik = "", sahne = ""
        var kopru: String?
        for satir in metin[..<bas.lowerBound].split(whereSeparator: \.isNewline) {
            let s = satir.trimmingCharacters(in: .whitespaces)
            if let v = deger(s, "TEKNIK:") { teknik = v }
            else if let v = deger(s, "SAHNE:") { sahne = v }
            else if let v = deger(s, "KOPRU:") {
                kopru = (v.isEmpty || v.lowercased() == "yok") ? nil : v
            }
        }
        return Cizim(teknik: teknik, sahne: sahne, kopru: kopru, svg: svg)
    }

    private static func deger(_ satir: String, _ onek: String) -> String? {
        guard satir.hasPrefix(onek) else { return nil }
        return satir.dropFirst(onek.count).trimmingCharacters(in: .whitespaces)
    }
}
