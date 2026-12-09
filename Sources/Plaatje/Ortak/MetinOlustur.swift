#if os(macOS)
import Foundation
import PlaatjeCore

/// Ham metinden yeni bir `Metin` kurar; boş ya da yalnız boşluk olan metinde nil.
func metinOlustur(_ ham: String, kaynak: MetinKaynagi, tarih: Date = Date()) -> Metin? {
    let temiz = ham.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !temiz.isEmpty else { return nil }
    let sayfalar = sayfalaraBol(temiz)
    guard !sayfalar.isEmpty else { return nil }
    return Metin(baslik: metinBasligi(temiz), kaynak: kaynak, sayfalar: sayfalar, eklenme: tarih)
}

/// İlk dolu satır; uzunsa sözcük sınırında kısaltılıp "…" eklenir.
func metinBasligi(_ ham: String, enFazla: Int = 60) -> String {
    let ilk = ham.split(whereSeparator: \.isNewline)
        .lazy
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .first { !$0.isEmpty } ?? ""
    guard ilk.count > enFazla else { return ilk }
    let kesik = ilk.prefix(enFazla)
    if let bosluk = kesik.lastIndex(of: " "), kesik.distance(from: kesik.startIndex, to: bosluk) >= enFazla / 2 {
        return String(kesik[..<bosluk]).trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) + "…"
    }
    return String(kesik) + "…"
}
#endif
