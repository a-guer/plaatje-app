import Foundation

private let guvenliKarakterler: CharacterSet = {
    var s = CharacterSet()
    s.insert(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-")
    return s
}()

/// Yüzde kodlama; yalnız `[A-Za-z0-9-]` olduğu gibi kalır.
func guvenliDosyaAdi(_ s: String) -> String {
    s.addingPercentEncoding(withAllowedCharacters: guvenliKarakterler) ?? ""
}

/// Bir biçimbirimin (parça) simgesinin depo içindeki göreli yolu. Aynı parça her kelimede aynı simgeyi taşır.
public func parcaSimgesiYolu(_ anahtar: String) -> String {
    "parcalar/\(guvenliDosyaAdi(anahtar)).svg"
}
