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
    /// Haiku çağrılarının duvar saati sınırı: Tailscale gibi tünellerde soket açık kalıp yanıt hiç gelmeyebilir.
    public static let zamanAsimi: Duration = .seconds(45)
    /// Bu kadar sözcükten kısa sayfa ikiye bölünmez.
    static let enKisaBolunen = 8

    static let sistem = """
    Sen bir Hollandaca dil çözümleyicisisin. Kullanıcı, bir okuma sayfasındaki sözcükleri "numara:sözcük" biçiminde ve ardından özgün metni verir. Her numara için "s" dizisine, sırayla, tek bir kısa dize yaz; numara atlama, ekleme ya da yineleme.

    Dize biçimi: numara:lemma|kod  ve gerekirse ekler:  |#anlamNo  |>bağlı
    - lemma: sözcüğün sözlük biçimi, küçük harfle. Fiillerde mastar (regent → regenen), isimlerde tekil (huizen → huis), sıfatlarda yalın biçim (grote → groot). Çekimli ya da kısaltılmış biçimleri sözlük biçimine indir.
    - kod: isimlerde artikel: de ya da het (artikeli belirsiz isimde i). Diğerleri: f fiil, s sıfat, z zarf, w işlev sözcüğü (de, het, en, naar, ik, die …), o özel ad (kişi, yer, kurum), n sayı, x diğer.
    - |#anlamNo: yalnızca birbiriyle ilgisiz anlamları olan sözcüklerde ve bağlama uyan anlam 1 değilse (örn. bank: 1 sıra, 2 banka → |#2). Aynı anlamın yakın kullanımları için hiç yazma.
    - |>bağlı: ayrılabilen fiillerde yalnız fiil sözcüğünün dizesinde, ayrık parçacığın numarası. Parçacığın dizesinde lemma yine fiilin mastarıdır, eki yoktur.
    Örnek: "Ayşe belt haar moeder op." → "0:ayşe|o", "1:opbellen|f|>4", "2:haar|w", "3:moeder|de", "4:opbellen|f"
    Yalnızca şemaya uyan JSON döndür.
    """

    static let sema: JSONDegeri = .nesne([
        "type": .yazi("object"),
        "properties": .nesne(["s": .nesne(["type": .yazi("array"), "items": .nesne(["type": .yazi("string")])])]),
        "required": .dizi([.yazi("s")]),
        "additionalProperties": .mantik(false),
    ])

    public static func istek(belirtecler: [Belirtec]) -> MesajIstegi {
        let liste = belirtecler.filter(\.kelimeMi).enumerated()
            .map { "\($0.offset):\($0.element.metin)" }.joined(separator: " ")
        let metin = belirtecler.map(\.metin).joined()
        // Sıkı biçimde 264 sözcük ~3 200 token; 16 000, düşük eforlu düşünmeye de bol pay bırakır.
        return MesajIstegi(
            model: "claude-haiku-5-5", maxTokens: 16000, system: sistem,
            kullanici: "Sözcükler:\n\(liste)\n\nMetin:\n\(metin)",
            dusunme: true, efor: "low", jsonSema: sema, zamanAsimi: zamanAsimi)
    }

    // MARK: Sıkı biçim

    private static let kodlar: [String: (SozcukTuru, Artikel?)] = [
        "de": (.isim, .de), "het": (.isim, .het), "i": (.isim, nil), "f": (.fiil, nil), "s": (.sifat, nil),
        "z": (.zarf, nil), "w": (.islev, nil), "o": (.ozelAd, nil), "n": (.sayi, nil), "x": (.diger, nil),
    ]

    private static func kod(_ tur: SozcukTuru, _ artikel: Artikel?) -> String {
        switch tur {
        case .isim: artikel?.rawValue ?? "i"
        case .fiil: "f"
        case .sifat: "s"
        case .zarf: "z"
        case .islev: "w"
        case .ozelAd: "o"
        case .sayi: "n"
        case .diger: "x"
        }
    }

    /// Çözümün sıkı biçimdeki yanıt metni (sınamalar ve boy ölçümü için).
    static func yanitMetni(_ sozcukler: [SozcukCozumu]) -> String {
        let ogeler = sozcukler.map { s in
            var d = "\(s.i):\(s.lemma)|\(kod(s.tur, s.artikel))"
            if s.anlamNo != 1 { d += "|#\(s.anlamNo)" }
            if let b = s.bagli { d += "|>\(b)" }
            return d
        }
        let e = JSONEncoder()
        e.outputFormatting = [.withoutEscapingSlashes]
        return String(decoding: (try? e.encode(["s": ogeler])) ?? Data(), as: UTF8.self)
    }

    private struct Yanit: Decodable { let s: [String] }

    private static func oge(_ d: String) -> SozcukCozumu? {
        guard let iki = d.firstIndex(of: ":"),
              let i = Int(d[..<iki].trimmingCharacters(in: .whitespaces)) else { return nil }
        let alanlar = d[d.index(after: iki)...].split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard alanlar.count >= 2, !alanlar[0].isEmpty, let (tur, artikel) = kodlar[alanlar[1]] else { return nil }
        var anlamNo = 1
        var bagli: Int?
        for ek in alanlar.dropFirst(2) {
            if ek.hasPrefix("#") {
                guard let n = Int(ek.dropFirst()), n >= 1 else { return nil }
                anlamNo = n
            } else if ek.hasPrefix(">") {
                // Okunamayan bağ sayfayı düşürmez.
                bagli = Int(ek.dropFirst())
            }
        }
        return SozcukCozumu(i: i, lemma: alanlar[0].lowercased(), tur: tur, artikel: artikel,
                            anlamNo: anlamNo, bagli: bagli)
    }

    /// Sıkı biçimi çözer. Sayı, numara ya da tür tutmazsa `.bicim`; geçersiz bağ (aralık dışı ya da
    /// kendine) yalnız atılır.
    public static func ayristir(_ metin: String, kelimeSayisi: Int) throws(YZHatasi) -> SayfaCozumu {
        let yanit: Yanit
        do {
            yanit = try JSONDecoder().decode(Yanit.self, from: Data(metin.utf8))
        } catch {
            throw .bicim
        }
        var sozcukler: [SozcukCozumu] = []
        for d in yanit.s {
            guard let s = oge(d) else { throw .bicim }
            sozcukler.append(s)
        }
        guard sozcukler.count == kelimeSayisi, Set(sozcukler.map(\.i)) == Set(0..<kelimeSayisi) else { throw .bicim }
        sozcukler.sort { $0.i < $1.i }
        for k in sozcukler.indices {
            if let b = sozcukler[k].bagli, !(0..<kelimeSayisi).contains(b) || b == sozcukler[k].i {
                sozcukler[k].bagli = nil
            }
        }
        return SayfaCozumu(sozcukler: sozcukler)
    }

    // MARK: Çağrı

    /// Sayfayı çözer. `.bicim` ya da `.kesildi` bir kez yeniden denenir; yine olmazsa sayfa (yeterince
    /// uzunsa) cümle sınırında ikiye bölünüp yarılar ayrı çözülür. Yarılar arası ayrılabilen fiil bağı yitebilir.
    public static func coz(belirtecler: [Belirtec], gonderici: MesajGonderici) async throws -> SayfaCozumu {
        do {
            return try await tekParca(belirtecler, gonderici: gonderici)
        } catch let h as YZHatasi where h == .kesildi || h == .bicim {
            guard belirtecler.filter(\.kelimeMi).count >= enKisaBolunen else { throw h }
            let (a, b) = yariyaBol(belirtecler)
            let ilk = try await tekParca(a, gonderici: gonderici)
            let ikinci = try await tekParca(b, gonderici: gonderici)
            let kayma = a.filter(\.kelimeMi).count
            let kaydirilmis = ikinci.sozcukler.map { s in
                SozcukCozumu(i: s.i + kayma, lemma: s.lemma, tur: s.tur, artikel: s.artikel,
                             anlamNo: s.anlamNo, bagli: s.bagli.map { $0 + kayma })
            }
            return SayfaCozumu(sozcukler: ilk.sozcukler + kaydirilmis)
        }
    }

    private static func tekParca(_ belirtecler: [Belirtec], gonderici: MesajGonderici) async throws -> SayfaCozumu {
        let sayi = belirtecler.filter(\.kelimeMi).count
        return try await bicimdeBirKezDene(gonderici: gonderici, istek: istek(belirtecler: belirtecler), kesildiDe: true) {
            (m: String) throws(YZHatasi) in try ayristir(m, kelimeSayisi: sayi)
        }
    }

    /// Belirteçleri, sözcük sayısının yarısına en yakın cümle sonunda böler; cümle sonu yoksa tam ortada.
    /// İki yarı art arda eklenince özgün belirteçler çıkar.
    static func yariyaBol(_ belirtecler: [Belirtec]) -> ([Belirtec], [Belirtec]) {
        let toplam = belirtecler.filter(\.kelimeMi).count
        let hedef = toplam / 2
        var enIyi: (kesim: Int, uzaklik: Int)?
        var ortaKesim = belirtecler.count
        var sayac = 0
        for (t, b) in belirtecler.enumerated() {
            if b.kelimeMi {
                if sayac == hedef, ortaKesim == belirtecler.count { ortaKesim = t }
                sayac += 1
            } else if b.metin.contains(where: { ".!?…".contains($0) }), sayac > 0, sayac < toplam {
                let uzaklik = abs(sayac - hedef)
                if enIyi.map({ uzaklik < $0.uzaklik }) ?? true { enIyi = (t + 1, uzaklik) }
            }
        }
        // Cümle sonu, yarılardan biri dörtte birin altına düşmüyorsa yeğlenir.
        let kesim = enIyi.flatMap { $0.uzaklik <= toplam / 4 ? $0.kesim : nil } ?? ortaKesim
        return (Array(belirtecler[..<kesim]), Array(belirtecler[kesim...]))
    }
}
