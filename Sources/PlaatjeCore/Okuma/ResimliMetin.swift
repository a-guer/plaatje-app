import Foundation

/// Okuma görünümünün çizdiği tek parça: bir belirteç ve varsa üstündeki resim.
public struct OkumaParcasi: Identifiable, Equatable, Sendable {
    /// Belirteç sırası (sözcük sırası değil).
    public let id: Int
    public let metin: String
    public let kelimeMi: Bool
    public let anahtar: KelimeAnahtari?
    /// Göreli SVG yolu.
    public let resim: String?
    public let resimBoyutu: Double?
    public let resimSaydamligi: Double
    public let ayrikParcacik: Bool
    public let artikel: Artikel?
    public let tur: SozcukTuru?

    public init(id: Int, metin: String, kelimeMi: Bool, anahtar: KelimeAnahtari? = nil,
                resim: String? = nil, resimBoyutu: Double? = nil, resimSaydamligi: Double = 1,
                ayrikParcacik: Bool = false, artikel: Artikel? = nil, tur: SozcukTuru? = nil) {
        self.id = id; self.metin = metin; self.kelimeMi = kelimeMi; self.anahtar = anahtar
        self.resim = resim; self.resimBoyutu = resimBoyutu; self.resimSaydamligi = resimSaydamligi
        self.ayrikParcacik = ayrikParcacik
        self.artikel = artikel; self.tur = tur
    }
}

public extension OkumaParcasi {
    /// Kartı açan anahtar: çözümden gelir; sayfa henüz (ya da hiç) çözülmediyse sözcüğün küçük harfli
    /// yüzey biçimi (anlam 1). Sözcük olmayan parça kart açmaz.
    var kartAnahtari: KelimeAnahtari? {
        anahtar ?? (kelimeMi ? KelimeAnahtari(lemma: metin, anlamNo: 1) : nil)
    }
}

/// Belirteçleri, sayfa çözümünü ve kelime kayıtlarını okuma parçalarına çevirir.
/// Çözümdeki `i`, yalnız sözcük belirteçleri arasındaki sıradır.
public func resimliMetin(belirtecler: [Belirtec], cozum: SayfaCozumu?,
                         kelimeler: [KelimeAnahtari: KelimeKaydi],
                         destek: (KelimeKaydi) -> ResimDestegi? = { _ in .yeni }) -> [OkumaParcasi] {
    let parcaciklar = Set(cozum?.sozcukler.compactMap(\.bagli) ?? [])
    var k = 0
    var sonuc: [OkumaParcasi] = []
    sonuc.reserveCapacity(belirtecler.count)
    for (sira, b) in belirtecler.enumerated() {
        guard b.kelimeMi else {
            sonuc.append(OkumaParcasi(id: sira, metin: b.metin, kelimeMi: false))
            continue
        }
        defer { k += 1 }
        guard let cozum, let s = cozum.sozcukler.first(where: { $0.i == k }),
              let anahtar = cozum.anahtar(k) else {
            sonuc.append(OkumaParcasi(id: sira, metin: b.metin, kelimeMi: true))
            continue
        }
        let ayrik = parcaciklar.contains(k)
        var resim: String?
        var olcu: ResimDestegi?
        if !ayrik, s.tur.cizilir,
           let kayit = kelimeler[anahtar], let cizim = kayit.guncelCizim {
            // `destek` nil verirse (bilinen kelime) sözcük resim taşımaz.
            olcu = destek(kayit)
            resim = olcu == nil ? nil : cizim.dosya
        }
        sonuc.append(OkumaParcasi(id: sira, metin: b.metin, kelimeMi: true, anahtar: anahtar,
                                  resim: resim, resimBoyutu: olcu?.boyut,
                                  resimSaydamligi: olcu?.saydamlik ?? 1,
                                  ayrikParcacik: ayrik, artikel: s.artikel, tur: s.tur))
    }
    return sonuc
}

/// `i` belirteç sırasıdır. Cümle, önceki `.`/`!`/`?` içeren belirteçten sonra başlar ve
/// bir sonraki böyle belirteci (dahil) ya da metnin sonunu kapsar.
public func cumle(iceren i: Int, belirtecler: [Belirtec]) -> String {
    guard belirtecler.indices.contains(i) else { return "" }
    func sinir(_ b: Belirtec) -> Bool { b.metin.contains { ".!?".contains($0) } }
    var bas = 0
    var j = i - 1
    while j >= 0 {
        if sinir(belirtecler[j]) { bas = j + 1; break }
        j -= 1
    }
    var son = belirtecler.count - 1
    for j in i..<belirtecler.count where sinir(belirtecler[j]) { son = j; break }
    guard bas <= son else { return "" }
    return belirtecler[bas...son].map(\.metin).joined()
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

/// `i` belirtecini içeren paragraf (cümle çevirisinin bağlamı, K6): en az iki satır sonu taşıyan
/// boşluk koşuları arasındaki metin, baştaki ve sondaki boşluk kırpılmış. Tek satır sonu paragrafı
/// bölmez; `\r\n` bir satır sonudur. `i` geçersizse boş.
public func paragraf(iceren i: Int, belirtecler: [Belirtec]) -> String {
    guard belirtecler.indices.contains(i) else { return "" }
    let once = paragrafParcalari(belirtecler[..<i].map(\.metin).joined()).last ?? ""
    let sonra = paragrafParcalari(belirtecler[i...].map(\.metin).joined()).first ?? ""
    return (once + sonra).trimmingCharacters(in: .whitespacesAndNewlines)
}

/// Gösterilen metnin kimliği: belirteçlerin birleşiminin (sayfanın kendisi) `kararliOzet`'i. Belirteç sırasına
/// bağlı bir şey (çeviri baloncuğu, cümle vurgusu) yalnız aynı kimlikli metinde geçerlidir; Asıl ↔ Kolay ya da
/// arkadan gelen kolay sürüm kimliği değiştirir.
public func belirtecKimligi(_ belirtecler: [Belirtec]) -> UInt64 {
    kararliOzet(belirtecler.map(\.metin).joined())
}

/// Paragrafına sığdırılmış cümle (R3-34): çevirinin ve vurgunun cümlesi.
public struct ParagrafCumlesi: Equatable, Sendable {
    /// Belirteç aralığı; baştaki ve sondaki boşluk belirteçleri dışarıda.
    public let aralik: ClosedRange<Int>
    /// Cümlenin metni, kırpılmış; paragraf sınırını hiç taşımaz.
    public let metin: String
}

/// `i` belirtecini içeren cümle, `i`'nin paragrafına sığdırılmış (K6, R3-34): `cumleAraligi` yalnız `.!?`'de
/// biter, paragraf sınırında değil. Noktasız bir başlık (0. sayfanın gizli başlığı, web'in `h1–h4`'ü) böylece
/// sonraki cümleye katılmaz. Paragraf sınırı `paragraf(iceren:)`'inkiyle aynıdır (en az iki satır sonlu
/// boşluk koşusu). Sınır belirtecinin sınırdan sonraki kısmı (ör. `"\n\n„"`daki açılan tırnak) metne girer,
/// aralığa girmez (vurgu onu ayrıca bulur). `i` geçersizse ya da cümle boşsa nil.
public func paragrafCumlesi(iceren i: Int, belirtecler: [Belirtec]) -> ParagrafCumlesi? {
    guard let cumle = cumleAraligi(iceren: i, belirtecler: belirtecler) else { return nil }
    let sinirli: (Belirtec) -> Bool = { paragrafParcalari($0.metin).count > 1 }
    let ust = belirtecler[..<i].lastIndex(where: sinirli)
    let alt = belirtecler[i...].firstIndex(where: sinirli)
    var bas = cumle.lowerBound
    if let ust, ust + 1 > bas { bas = ust + 1 }
    var son = cumle.upperBound
    if let alt, alt < son { son = alt }
    let bosMu: (Belirtec) -> Bool = { $0.metin.allSatisfy { $0.isWhitespace || $0.isNewline } }
    while bas <= son, bosMu(belirtecler[bas]) { bas += 1 }
    while son >= bas, bosMu(belirtecler[son]) { son -= 1 }
    guard bas <= son else { return nil }
    // Metin: sınır belirteci cümleye bitişikse (önceki cümleyi bitiren nokta da onda olabilir) onun sınırdan
    // sonraki kısmı da alınır; `i`'den önceki kısmın son paragrafı + `i`'den sonrakinin ilk paragrafı.
    let metinBasi = ust.map { $0 >= cumle.lowerBound - 1 ? $0 : bas } ?? bas
    let ic = min(max(i, metinBasi), son)
    let once = paragrafParcalari(belirtecler[metinBasi..<ic].map(\.metin).joined()).last ?? ""
    let sonra = paragrafParcalari(belirtecler[ic...son].map(\.metin).joined()).first ?? ""
    let metin = (once + sonra).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !metin.isEmpty else { return nil }
    return ParagrafCumlesi(aralik: bas...son, metin: metin)
}

/// Metni paragraf sınırlarından (en az iki satır sonlu boşluk koşusu) böler; sınırlar atılır.
private func paragrafParcalari(_ metin: String) -> [String] {
    var parcalar: [String] = []
    var parca = ""
    var bosluk = ""
    func boslukBitti() {
        if bosluk.filter(\.isNewline).count >= 2 {
            parcalar.append(parca)
            parca = ""
        } else {
            parca += bosluk
        }
        bosluk = ""
    }
    for ch in metin {
        if ch.isWhitespace {
            bosluk.append(ch)
        } else {
            if !bosluk.isEmpty { boslukBitti() }
            parca.append(ch)
        }
    }
    if !bosluk.isEmpty { boslukBitti() }
    parcalar.append(parca)
    return parcalar
}
