import Foundation

// Kitap bölümlerinin kararları ve metinleri (K9, R4-19): görünüm yalnız bunları çizer.

/// `sayfa`nın (0 tabanlı) bölümü: `ilkSayfa ≤ sayfa` olan son bölüm; `no` 1 tabanlıdır.
/// Bölümsüz metinde ya da ilk bölümden önceki sayfada `nil`.
public func bolumBul(_ m: Metin, sayfa: Int) -> (no: Int, bolum: MetinBolumu)? {
    guard let bolumler = m.bolumler,
          let i = bolumler.lastIndex(where: { $0.ilkSayfa <= sayfa }) else { return nil }
    return (i + 1, bolumler[i])
}

/// Bölüm listesinin bir satırı. `sayfa` bölümün ilk sayfasıdır, 1 tabanlı (ekranda görünen).
public struct BolumSatiri: Equatable, Sendable, Identifiable {
    public let no: Int
    public let baslik: String
    public let sayfa: Int
    public let secili: Bool
    public var id: Int { no }

    public init(no: Int, baslik: String, sayfa: Int, secili: Bool) {
        self.no = no; self.baslik = baslik; self.sayfa = sayfa; self.secili = secili
    }
}

/// Bölüm listesi; yalnız açık sayfanın bölümü seçilidir. Bölümsüz metinde boş.
public func bolumListesi(_ m: Metin, acikSayfa: Int) -> [BolumSatiri] {
    let acik = bolumBul(m, sayfa: acikSayfa)?.no
    return (m.bolumler ?? []).enumerated().map { i, b in
        BolumSatiri(no: i + 1, baslik: b.baslik, sayfa: b.ilkSayfa + 1, secili: i + 1 == acik)
    }
}

/// `"Bölüm 2 / 3 · Thuis"`; tek bölümlü ya da bölümsüz metinde `nil`.
public func bolumKonumu(_ m: Metin, sayfa: Int) -> String? {
    guard let toplam = m.bolumler?.count, toplam > 1, let b = bolumBul(m, sayfa: sayfa) else { return nil }
    return "Bölüm \(b.no) / \(toplam) · \(b.bolum.baslik)"
}

/// Çözülecek sayfalar (K9): bölümsüz metinde bütün sayfalar; bölümlü metinde yalnız açık sayfanın
/// bölümü (ilk bölümden önceki sayfada ilk bölüm). Aralık metnin sayfalarına kırpılır.
public func cozulecekSayfalar(_ m: Metin, acikSayfa: Int) -> Range<Int> {
    let n = m.sayfalar.count
    guard let bolumler = m.bolumler, !bolumler.isEmpty else { return 0..<n }
    let i = (bolumBul(m, sayfa: acikSayfa)?.no ?? 1) - 1
    let bas = min(max(bolumler[i].ilkSayfa, 0), n)
    let son = i + 1 < bolumler.count ? bolumler[i + 1].ilkSayfa : n
    return bas..<min(max(son, bas), n)
}

/// Kitabın yüzdesinin yanındaki not (R4-19): bölümlü metnin bütün sayfaları çözülene dek
/// `"çözülen bölümlere göre"`; başka durumda `nil`.
public func kitapYuzdeNotu(_ m: Metin, _ a: MetinAnlayisi?) -> String? {
    guard m.bolumler != nil, let a, a.cozulenSayfa < a.toplamSayfa else { return nil }
    return "çözülen bölümlere göre"
}

/// Ekran görüntüsü için (yalnız bellekte): bölümlü kitabın son bölümü henüz çözülmemiş gibi gösterilir, böylece
/// R4-19 notu çekime girer (Görev 9 m8). Çözülen sayfa sayısı son bölümün ilk sayfasına indirilir; zaten
/// daha azı çözülmüşse, metin bölümsüzse ya da tek bölümlüyse anlayış değişmez. Yüzde aynı kalır.
public func ekranKismiAnlayis(_ m: Metin, _ a: MetinAnlayisi) -> MetinAnlayisi {
    guard let son = m.bolumler?.last?.ilkSayfa, (m.bolumler?.count ?? 0) > 1 else { return a }
    var k = a
    k.cozulenSayfa = min(a.cozulenSayfa, max(son, 0))
    return k
}

/// Kitaplık'taki kaynak satırı ve VoiceOver için e-kitabın adı.
public let kitapErisimMetni = "E-kitap"

/// Kitaplık'ın getirme kartındaki metinler (R3-25, R4-3): görünüm yalnız bunları gösterir.
public enum KitaplikMetni {
    /// Kabul edilmeyen bir şey bırakılınca satır içi not.
    public static let yalnizBunlar = "Yalnız .txt, .md ve .epub dosyaları ya da web bağlantıları eklenebilir."
    /// Getirme kartının VoiceOver ipucu.
    public static let erisimIpucu =
        "Metin yapıştırabilir, .txt, .md ya da .epub dosyası bırakabilir ya da bir web bağlantısı verebilirsin."
    /// E-kitap okunurken getirme kartının açıklama satırı.
    public static let epubAciliyor = "E-kitap açılıyor…"
}
