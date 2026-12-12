import Foundation

/// `GridItem(.adaptive(minimum: enAz), spacing: aralik)` ızgarasının `genislik`'e sığan sütun sayısı:
/// n sütun n·enAz + (n−1)·aralik genişlikten itibaren sığar. Ölçülmemiş ya da geçersiz genişlikte 1.
public func izgaraSutunSayisi(genislik: Double, enAz: Double, aralik: Double) -> Int {
    guard genislik.isFinite, genislik > 0, enAz > 0, aralik >= 0 else { return 1 }
    return max(1, Int(((genislik + aralik) / (enAz + aralik)).rounded(.down)))
}

/// Kitaplık kartlarının "Asıl / Kolay" seçim satırının yeri (R3-32): bir ızgara satırında seçimi olan en
/// az bir kart varsa o satırın bütün kartları satırı ayırır (eşit boy, R2-32); seçimsiz satırlarda hiçbir
/// kart yer ayırmaz (tuvaldeki CSS ızgarasının satır başına esnemesi). `secimVar` kart sırasıyla.
public func secimYeriAyrilir(_ secimVar: [Bool], sutun: Int) -> [Bool] {
    let s = max(1, sutun)
    return secimVar.indices.map { i in
        let bas = i / s * s
        return secimVar[bas..<min(bas + s, secimVar.count)].contains(true)
    }
}
