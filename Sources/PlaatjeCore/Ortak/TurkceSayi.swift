import Foundation

/// Türkçe binlik ayırıcı nokta: `3200 → "3.200"`.
public func binlik(_ n: Int) -> String {
    let rakamlar = String(abs(n))
    var sonuc = ""
    for (i, r) in rakamlar.reversed().enumerated() {
        if i > 0 && i % 3 == 0 { sonuc.append(".") }
        sonuc.append(r)
    }
    return (n < 0 ? "-" : "") + String(sonuc.reversed())
}

/// Tahmin gösterimi: ≥ 1000 yüze, ≥ 100 ona yuvarlanır (K8).
public func tahminGosterimi(_ n: Int) -> Int {
    let birim = n >= 1000 ? 100 : n >= 100 ? 10 : 1
    return (n + birim / 2) / birim * birim
}

/// Sayının okunuşunun son sözcüğüne göre iyelik + belirtme eki (`93 → "'ünü"`). Yalnız
/// 0–100 için tasarlandı (tuvaldeki "Bunun %93'ünü anlıyorsun"); büyük sayıda son iki basamağa bakar.
public func yuzdeBelirtmeEki(_ n: Int) -> String {
    let birler = ["sıfır", "bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz"]
    let onlar = ["", "on", "yirmi", "otuz", "kırk", "elli", "altmış", "yetmiş", "seksen", "doksan"]
    let m = abs(n) % 100
    let sozcuk: String
    if n != 0 && m == 0 { sozcuk = "yüz" }
    else if m % 10 != 0 { sozcuk = birler[m % 10] }
    else if m >= 10 { sozcuk = onlar[m / 10] }
    else { sozcuk = birler[0] }

    let unluler = "aıeioöuü"
    guard let son = sozcuk.last(where: { unluler.contains($0) }) else { return "'ı" }
    let unlu: Character = switch son {
    case "a", "ı": "ı"
    case "e", "i": "i"
    case "o", "u": "u"
    default: "ü"
    }
    let unluyleBitiyor = unluler.contains(sozcuk.last!)
    return unluyleBitiyor ? "'s\(unlu)n\(unlu)" : "'\(unlu)n\(unlu)"
}
