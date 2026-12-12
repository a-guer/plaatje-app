import Foundation

/// Kullanıcının yazdığı ya da yapıştırdığı adresi web adresine çevirir. Kırpar; şema yoksa `https://` ekler.
/// Yalnız `http`/`https` ve noktalı bir sunucu adı kabul edilir; boşluk içeren girdi ve başka şemalar
/// (`javascript:`, `file:`, `data:`, `mailto:` …) `nil` olur.
public func baglantiAdresi(_ girdi: String) -> URL? {
    let t = girdi.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !t.isEmpty, !t.unicodeScalars.contains(where: \.properties.isWhitespace) else { return nil }
    let kucuk = t.lowercased()
    let tam: String
    if kucuk.hasPrefix("http://") || kucuk.hasPrefix("https://") {
        tam = t
    } else if semasiVar(kucuk) {
        return nil
    } else {
        tam = "https://" + t
    }
    guard let url = URL(string: tam), webAdresiMi(url), let sunucu = url.host?.lowercased() else { return nil }
    let etiketler = sunucu.split(separator: ".", omittingEmptySubsequences: false)
    guard etiketler.count >= 2, etiketler.allSatisfy({ !$0.isEmpty }) else { return nil }
    return url
}

/// `http`/`https` şemalı ve sunucusu olan adres.
func webAdresiMi(_ url: URL) -> Bool {
    guard let sema = url.scheme?.lowercased(), sema == "http" || sema == "https",
          let sunucu = url.host, !sunucu.isEmpty else { return false }
    return true
}

/// `ad:` ile başlıyor ve iki noktadan sonra bir rakam (kapı numarası, `localhost:8080`) gelmiyorsa şema vardır.
private func semasiVar(_ kucuk: String) -> Bool {
    guard let ikiNokta = kucuk.firstIndex(of: ":") else { return false }
    let ad = kucuk[..<ikiNokta]
    guard let ilk = ad.unicodeScalars.first, ("a"..."z").contains(ilk),
          ad.unicodeScalars.allSatisfy({ ("a"..."z").contains($0) || ("0"..."9").contains($0) || "+-.".unicodeScalars.contains($0) })
    else { return false }
    let sonraki = kucuk[kucuk.index(after: ikiNokta)...].first
    return !(sonraki?.isASCII == true && sonraki?.isNumber == true)
}

public enum YapistirmaTuru: Equatable, Sendable {
    case metin
    case baglanti(URL)
}

/// Kırpılmış metin boşluksuz tek bir parça ve `http://`/`https://` ile başlıyorsa bağlantıdır.
public func yapistirmaTuru(_ ham: String) -> YapistirmaTuru {
    let t = ham.trimmingCharacters(in: .whitespacesAndNewlines)
    let kucuk = t.lowercased()
    guard kucuk.hasPrefix("http://") || kucuk.hasPrefix("https://"), let url = baglantiAdresi(t) else { return .metin }
    return .baglanti(url)
}

/// İçe alma hataları. Yalnız `baglantiYok` geçicidir (ağ yok, koptu, zaman aşımı): bağlantı dönünce ya da
/// 60 sn sonra kendiliğinden yeniden denenir. Öbürleri yeniden denemeyle düzelmez (R3-43).
public enum IceAlmaHatasi: Error, Equatable, Sendable {
    case gecersizAdres, baglantiYok, sunucu(Int), desteklenmeyenTur, cokBuyuk, metinYok
    /// TLS, sertifika ya da ATS hatası; `http://` bağlantının https denemesi tutmadı ya da sayfa http'ye
    /// yönlendirdi. Düz http hiçbir zaman istenmez.
    case guvenliDegil
    /// Sunucu adı çözülemedi (çoğunlukla yazım hatası).
    case adresBulunamadi
    /// Geçici olmayan başka bir ağ ya da yanıt hatası.
    case acilamadi
}

/// İçe alma hatalarının sakin Türkçe notu.
public func iceAlmaNotu(_ h: IceAlmaHatasi) -> String {
    switch h {
    case .gecersizAdres: "Bu bir web adresine benzemiyor. https:// ile başlayan bir bağlantı yapıştır."
    case .baglantiYok: "Bağlantı yok; internet gelince sayfayı indiririm."
    case .sunucu(let k): "Sayfa açılamadı (sunucu yanıtı \(k)). Bağlantıyı kontrol et."
    case .desteklenmeyenTur: "Bu bağlantı bir web sayfası değil."
    case .cokBuyuk: "Sayfa çok büyük; metni kopyalayıp yapıştırmayı dene."
    case .metinYok: "Bu sayfadan okunacak metin çıkaramadım. Metni kopyalayıp yapıştırmayı dene."
    case .guvenliDegil: "Bu sayfa güvenli bağlantı sunmuyor."
    case .adresBulunamadi: "Bu adres bulunamadı; yazımını kontrol et."
    case .acilamadi: "Sayfa açılamadı. Bağlantıyı kontrol et."
    }
}

/// Örnek modunda kapalı özelliklerin notu (R3-27).
public let ornekKitaplikNotu = "Örnek kitaplıkta kapalı"
