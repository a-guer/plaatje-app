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

    /// Hikâyenin `no`. karesi (1…4). Süreklilik için dört sahnenin hepsi iletiye girer (K5).
    public static func kareIstegi(sahneler: [String], no: Int) -> MesajIstegi {
        let kare = sahneler.indices.contains(no - 1) ? sahneler[no - 1] : ""
        let liste = sahneler.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        return istek(sistem: CizimTarzi.kare, kullanici: "Kare: \(kare)\n\nHikâyenin dört karesi (yalnız süreklilik için; yalnız yukarıdaki kareyi çiz):\n\(liste)")
    }

    /// Kare çiziminin kabul edilen en/boy aralığı (512×384 = 1,33).
    static let kareOraniAraligi: ClosedRange<Double> = 1.2...1.45

    /// Kök `<svg` öğesinin `viewBox`'ından `en / boy`; öznitelik yoksa, dört sayı değilse ya da boy ≤ 0 ise `nil`.
    public static func viewBoxOrani(_ svg: String) -> Double? {
        guard let bas = svg.range(of: "<svg") else { return nil }
        let etiket = svg[bas.upperBound...].prefix { $0 != ">" }
        guard let oznitelik = etiket.range(of: #"\sviewBox\s*=\s*("[^"]*"|'[^']*')"#, options: .regularExpression)
        else { return nil }
        let deger = etiket[oznitelik].drop { $0 != "\"" && $0 != "'" }.dropFirst().dropLast()
        let parcalar = deger.split { $0 == "," || $0.isWhitespace }
        let sayilar = parcalar.compactMap { Double($0) }
        guard parcalar.count == 4, sayilar.count == 4, sayilar[3] > 0 else { return nil }
        return sayilar[2] / sayilar[3]
    }

    /// `ayristir`, ek olarak yatay kare oranı (`kareOraniAraligi`) şartı; dışındaysa `.bicim`.
    public static func kareAyristir(_ metin: String) throws(YZHatasi) -> Cizim {
        let cizim = try ayristir(metin)
        guard let oran = viewBoxOrani(cizim.svg), kareOraniAraligi.contains(oran) else { throw .bicim }
        return cizim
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
