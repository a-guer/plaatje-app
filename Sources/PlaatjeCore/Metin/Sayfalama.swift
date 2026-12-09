import Foundation

/// Metni yaklaşık `hedefKelime` kelimelik sayfalara böler.
/// Sayfa, en az 0,6×hedef kelimeden sonraki ilk paragraf sonunda kapanır; paragraf
/// sonu yoksa hedefe ulaşınca ilk cümle sonunda. Sayfa 1,2×hedefi, tek bir cümle
/// bunu gerektirmedikçe, aşmaz. Sözcük ortasından bölünmez.
public func sayfalaraBol(_ metin: String, hedefKelime: Int = 220) -> [String] {
    let hedef = max(hedefKelime, 1)
    let alt = Int((Double(hedef) * 0.6).rounded(.up))
    let ust = Int((Double(hedef) * 1.2).rounded(.down))

    var sayfalar: [String] = []
    var parcalar: [String] = []   // geçerli sayfadaki paragraf ya da cümle grupları
    var sayac = 0
    var parcaAyiraci = "\n\n"

    func kapat() {
        if !parcalar.isEmpty { sayfalar.append(parcalar.joined(separator: parcaAyiraci)) }
        parcalar = []
        sayac = 0
    }

    for paragraf in paragraflar(metin) {
        let kelimeler = paragraf.split(whereSeparator: \.isWhitespace).map(String.init)
        if sayac + kelimeler.count <= ust {
            parcaAyiraci = "\n\n"
            parcalar.append(paragraf)
            sayac += kelimeler.count
            if sayac >= alt { kapat() }
            continue
        }
        // Paragraf sığmıyor: cümle cümle ilerle.
        if sayac > 0 { kapat() }
        var cumlelerDizisi: [[String]] = []
        for c in cumleler(kelimeler) {
            if c.count > ust { cumlelerDizisi.append(contentsOf: parcala(c, boy: hedef)) }
            else { cumlelerDizisi.append(c) }
        }
        var gecerli: [String] = []
        var gecerliSayi = 0
        func cumleSayfasiKapat() {
            if !gecerli.isEmpty { sayfalar.append(gecerli.joined(separator: " ")) }
            gecerli = []
            gecerliSayi = 0
        }
        for c in cumlelerDizisi {
            if gecerliSayi > 0, gecerliSayi + c.count > ust { cumleSayfasiKapat() }
            gecerli.append(c.joined(separator: " "))
            gecerliSayi += c.count
            if gecerliSayi >= hedef { cumleSayfasiKapat() }
        }
        // Kalan kuyruk bir sonraki paragrafla birleşebilir.
        if !gecerli.isEmpty {
            parcaAyiraci = " "
            parcalar = [gecerli.joined(separator: " ")]
            sayac = gecerliSayi
            if sayac >= alt { kapat() }
        }
    }
    kapat()
    return sayfalar
}

private func paragraflar(_ metin: String) -> [String] {
    var sonuc: [String] = []
    var gecerli: [Substring] = []
    for satir in metin.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
        if satir.allSatisfy(\.isWhitespace) {
            if !gecerli.isEmpty { sonuc.append(gecerli.joined(separator: "\n")); gecerli = [] }
        } else {
            gecerli.append(Substring(satir.trimmingCharacters(in: .whitespaces)))
        }
    }
    if !gecerli.isEmpty { sonuc.append(gecerli.joined(separator: "\n")) }
    return sonuc
}

private func cumleSonuMu(_ kelime: String) -> Bool {
    let govde = kelime.reversed().drop { "\"'”’»)]".contains($0) }
    guard let son = govde.first else { return false }
    return ".!?…".contains(son)
}

private func cumleler(_ kelimeler: [String]) -> [[String]] {
    var sonuc: [[String]] = []
    var gecerli: [String] = []
    for k in kelimeler {
        gecerli.append(k)
        if cumleSonuMu(k) { sonuc.append(gecerli); gecerli = [] }
    }
    if !gecerli.isEmpty { sonuc.append(gecerli) }
    return sonuc
}

private func parcala(_ kelimeler: [String], boy: Int) -> [[String]] {
    stride(from: 0, to: kelimeler.count, by: boy).map {
        Array(kelimeler[$0..<min($0 + boy, kelimeler.count)])
    }
}
