import Foundation

private func sinirMi(_ b: Belirtec) -> Bool { b.metin.contains { ".!?".contains($0) } }
private func bosluk(_ b: Belirtec) -> Bool {
    b.metin.allSatisfy { $0.isWhitespace || $0.isNewline }
}

/// `i` belirtecini içeren cümlenin ham sınırları (`cumle(iceren:belirtecler:)` ile aynı kural).
private func hamCumle(_ i: Int, _ b: [Belirtec]) -> (bas: Int, son: Int)? {
    guard b.indices.contains(i) else { return nil }
    var bas = 0
    var j = i - 1
    while j >= 0 {
        if sinirMi(b[j]) { bas = j + 1; break }
        j -= 1
    }
    var son = b.count - 1
    for j in i..<b.count where sinirMi(b[j]) { son = j; break }
    return bas <= son ? (bas, son) : nil
}

/// `i` belirtecini içeren cümlenin, baştaki ve sondaki boşluk belirteçleri dışarıda kalan aralığı.
/// `i` geçersizse ya da cümle yalnız boşluksa `nil`.
public func cumleAraligi(iceren i: Int, belirtecler: [Belirtec]) -> ClosedRange<Int>? {
    guard var (bas, son) = hamCumle(i, belirtecler) else { return nil }
    while bas <= son, bosluk(belirtecler[bas]) { bas += 1 }
    while son >= bas, bosluk(belirtecler[son]) { son -= 1 }
    return bas <= son ? bas...son : nil
}

/// Cümlenin ilk belirtecinin sırası; `i` geçersizse `0`.
public func cumleBaslangici(iceren i: Int, belirtecler: [Belirtec]) -> Int {
    if let r = cumleAraligi(iceren: i, belirtecler: belirtecler) { return r.lowerBound }
    return hamCumle(i, belirtecler)?.bas ?? 0
}

/// Sayfa gövdesinin ilk belirteci (R3-16). Başlık kuralının tek sahibi budur: Oku ekranının
/// `basligiAtla`'sı da kararı buradan alır, ikisi birbirinden ayrılamaz.
///
/// Kural, akış öğelerinin kuralıdır: boşluk koşuları ve noktalama ayrı öğelerdir; en az iki satır
/// sonu içeren boşluk koşusu paragraf sınırıdır; baştaki paragraf sınırları sayılmaz. İlk (baştaki
/// olmayan) sınırdan önceki metin kırpılınca `baslik`'in kırpılmışına eşitse, sınırı taşıyan
/// belirteçten sonraki ilk belirtecin sırası; değilse `0`. Başlık `.?!` ile bitebilir
/// (`belirtecle` noktalamayı ve satır sonlarını tek belirtece katar); `\r\n` bir satır sonudur.
/// Sınırdan sonra gövde yoksa `0`.
public func govdeBaslangici(belirtecler: [Belirtec], baslik: String?) -> Int {
    guard let hedef = baslik?.trimmingCharacters(in: .whitespacesAndNewlines), !hedef.isEmpty else { return 0 }
    // Akış öğeleri: (belirteç sırası, paragraf sınırı mı, metin).
    var ogeler: [(belirtec: Int, paragraf: Bool, metin: String)] = []
    for (t, b) in belirtecler.enumerated() {
        let sayiMi = !b.kelimeMi && b.metin.contains { $0.isLetter || $0.isNumber }
        if b.kelimeMi || sayiMi {
            ogeler.append((t, false, b.metin))
            continue
        }
        var kosu = ""
        var bosluk = false
        func kosuyuEkle() {
            guard !kosu.isEmpty else { return }
            ogeler.append((t, bosluk && kosu.filter(\.isNewline).count >= 2, kosu))
            kosu = ""
        }
        for ch in b.metin {
            if !kosu.isEmpty, ch.isWhitespace != bosluk { kosuyuEkle() }
            if kosu.isEmpty { bosluk = ch.isWhitespace }
            kosu.append(ch)
        }
        kosuyuEkle()
    }
    // Baştaki paragraf sınırları sayılmaz; ilk sınır başlığı bitirir.
    guard let ilk = ogeler.firstIndex(where: { !$0.paragraf }),
          let p = ogeler[ilk...].firstIndex(where: \.paragraf),
          ogeler[(p + 1)...].contains(where: { !$0.paragraf }) else { return 0 }
    let baslikMetni = ogeler[..<p].map(\.metin).joined().trimmingCharacters(in: .whitespacesAndNewlines)
    return baslikMetni == hedef ? ogeler[p].belirtec + 1 : 0
}

/// Konuşma motoruna verilen metin ile onun UTF-16 konumlarının belirteç sırasına eşlemesi.
public struct KonusmaHaritasi: Equatable, Sendable {
    /// `belirtecler[baslangic...]` art arda.
    public let metin: String
    private struct Sozcuk: Equatable, Sendable {
        let bas: Int
        let son: Int // dışarıda
        let sira: Int // özgün dizideki belirteç sırası
    }
    private let sozcukler: [Sozcuk]
    private let uzunluk: Int

    public init(belirtecler: [Belirtec], baslangic: Int = 0) {
        let ilk = min(max(baslangic, 0), belirtecler.count)
        var konum = 0
        var sozcukler: [Sozcuk] = []
        var metin = ""
        for sira in ilk..<belirtecler.count {
            let b = belirtecler[sira]
            let n = b.metin.utf16.count
            if b.kelimeMi { sozcukler.append(Sozcuk(bas: konum, son: konum + n, sira: sira)) }
            metin += b.metin
            konum += n
        }
        self.metin = metin
        self.sozcukler = sozcukler
        self.uzunluk = konum
    }

    /// Sözcük içeren harita mı (okunacak bir şey var mı).
    var sozcukVar: Bool { !sozcukler.isEmpty }

    /// `[konum, konum + max(uzunluk, 1))` ile kesişen ilk sözcüğün özgün sırası.
    public func belirtec(utf16Konum konum: Int, uzunluk u: Int) -> Int? {
        guard konum >= 0, konum < uzunluk else { return nil }
        let son = konum + max(u, 1)
        // İkili arama: sonu `konum`dan büyük ilk sözcük (sözcükler sıralı, çakışmaz).
        var lo = 0
        var hi = sozcukler.count
        while lo < hi {
            let orta = (lo + hi) / 2
            if sozcukler[orta].son > konum { hi = orta } else { lo = orta + 1 }
        }
        guard lo < sozcukler.count, sozcukler[lo].bas < son else { return nil }
        return sozcukler[lo].sira
    }
}
