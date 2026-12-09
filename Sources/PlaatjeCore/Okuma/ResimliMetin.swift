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
    public let ayrikParcacik: Bool
    public let artikel: Artikel?
    public let tur: SozcukTuru?

    public init(id: Int, metin: String, kelimeMi: Bool, anahtar: KelimeAnahtari? = nil,
                resim: String? = nil, resimBoyutu: Double? = nil, ayrikParcacik: Bool = false,
                artikel: Artikel? = nil, tur: SozcukTuru? = nil) {
        self.id = id; self.metin = metin; self.kelimeMi = kelimeMi; self.anahtar = anahtar
        self.resim = resim; self.resimBoyutu = resimBoyutu; self.ayrikParcacik = ayrikParcacik
        self.artikel = artikel; self.tur = tur
    }
}

/// Belirteçleri, sayfa çözümünü ve kelime kayıtlarını okuma parçalarına çevirir.
/// Çözümdeki `i`, yalnız sözcük belirteçleri arasındaki sıradır.
public func resimliMetin(belirtecler: [Belirtec], cozum: SayfaCozumu?,
                         kelimeler: [KelimeAnahtari: KelimeKaydi],
                         boyut: (KelimeKaydi) -> Double? = { _ in 44 }) -> [OkumaParcasi] {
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
        var olcu: Double?
        if !ayrik, s.tur != .islev, s.tur != .ozelAd,
           let kayit = kelimeler[anahtar], let cizim = kayit.guncelCizim {
            resim = cizim.dosya
            olcu = boyut(kayit)
        }
        sonuc.append(OkumaParcasi(id: sira, metin: b.metin, kelimeMi: true, anahtar: anahtar,
                                  resim: resim, resimBoyutu: resim == nil ? nil : olcu,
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
