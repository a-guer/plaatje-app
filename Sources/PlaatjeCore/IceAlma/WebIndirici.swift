import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum IndirilenIcerik: Equatable, Sendable {
    case html(String)
    case duz(String)
}

/// Web sayfasını indirir ve türünü denetler. CLIProxy dışındaki tek ağ çağrısı: doğrudan siteye, çerezsiz,
/// 20 sn, en çok 5 MB (akış sırasında). Kullanıcıya ait hiçbir bilgi gitmez. Yalnız https istenir (R3-43):
/// `http://` girdi önce `https://` olarak denenir, düz http'ye hiç düşülmez; ATS gevşetilmez.
public enum WebIndirici {
    public static let enBuyukBayt = 5_000_000
    public static let zamanAsimi: TimeInterval = 20
    static let kullaniciAraci =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
    static let dilTercihi = "nl,en;q=0.5"

    public static func istek(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: zamanAsimi)
        r.httpMethod = "GET"
        r.httpShouldHandleCookies = false
        r.setValue(kullaniciAraci, forHTTPHeaderField: "User-Agent")
        r.setValue(dilTercihi, forHTTPHeaderField: "Accept-Language")
        return r
    }

    public static func indir(_ url: URL, tasiyici: WebTasiyici) async throws(IceAlmaHatasi)
        -> (icerik: IndirilenIcerik, sonAdres: URL) {
        guard webAdresiMi(url) else { throw .gecersizAdres }
        let (hedef, yukseltildi) = try httpsAdresi(url)
        let veri: Data
        let yanit: HTTPURLResponse
        do {
            (veri, yanit) = try await tasiyici.indir(istek(hedef), enFazla: enBuyukBayt)
        } catch let h as WebTasiyiciHatasi {
            switch h {
            case .cokBuyuk: throw .cokBuyuk
            case .guvensizYonlendirme: throw .guvenliDegil
            }
        } catch let h as URLError {
            throw hataSinifi(h.code, yukseltildi: yukseltildi)
        } catch {
            // `CancellationError`: bırakılmış indirme; çağıran sıraya bakıp not göstermez.
            throw .baglantiYok
        }
        let son = yanit.url ?? hedef
        guard webAdresiMi(son) else { throw .gecersizAdres }
        // https sayfa http'ye yönlendirdi (macOS'ta ATS bunu zaten keser; burada her platformda).
        if son.scheme?.lowercased() == "http" { throw .guvenliDegil }
        // İzlenmeyen (reddedilen ya da hedefsiz) yönlendirme okunacak bir sayfa değildir.
        if (300..<400).contains(yanit.statusCode) { throw .gecersizAdres }
        guard (200..<300).contains(yanit.statusCode) else { throw .sunucu(yanit.statusCode) }
        guard veri.count <= enBuyukBayt else { throw .cokBuyuk }

        let (tur, karakterKumesi) = icerikTuru(yanit.value(forHTTPHeaderField: "Content-Type"))
        let html: Bool
        switch tur {
        case "text/html", "application/xhtml+xml": html = true
        case "text/plain": html = false
        case nil:
            guard let koklanan = kokla(veri) else { throw .desteklenmeyenTur }
            html = koklanan
        default:
            throw .desteklenmeyenTur
        }
        guard let metin = metniCoz(veri, karakterKumesi: karakterKumesi) else { throw .metinYok }
        return (html ? .html(metin) : .duz(metin), son)
    }

    /// `http://` adresin `https://` biçimi (açık 80 kapısı düşer); https adres olduğu gibi kalır.
    /// `yukseltildi`: adres http'ydi. https biçimi kurulamazsa `.gecersizAdres`: düz http'ye hiç düşülmez (N1).
    /// `kur` yalnız testler içindir (`URLComponents.url`'in `nil` döndüğü yol).
    static func httpsAdresi(_ url: URL, kur: (URLComponents) -> URL? = { $0.url })
        throws(IceAlmaHatasi) -> (adres: URL, yukseltildi: Bool) {
        guard url.scheme?.lowercased() == "http" else { return (url, false) }
        guard var b = URLComponents(url: url, resolvingAgainstBaseURL: false) else { throw .gecersizAdres }
        b.scheme = "https"
        if b.port == 80 { b.port = nil }
        guard let https = kur(b), https.scheme?.lowercased() == "https" else { throw .gecersizAdres }
        return (https, true)
    }

    /// URLError → içe alma hatası (R3-43). Yalnız geçici ağ hataları `.baglantiYok` (kendiliğinden yeniden
    /// denenir). TLS, sertifika ve ATS `.guvenliDegil`; http'den yükseltilmiş denemede 443'e bağlanılamaması
    /// da öyledir (site https sunmuyor). Bilinmeyen sunucu `.adresBulunamadi`; geri kalanlar `.acilamadi`.
    /// İptal `.baglantiYok` olur: bırakılmış indirmenin sonucuna çağıran bakmaz.
    static func hataSinifi(_ kod: URLError.Code, yukseltildi: Bool) -> IceAlmaHatasi {
        switch kod {
        case .badURL, .unsupportedURL, .httpTooManyRedirects, .redirectToNonExistentLocation:
            return .gecersizAdres
        case .cannotConnectToHost:
            return yukseltildi ? .guvenliDegil : .baglantiYok
        case .notConnectedToInternet, .networkConnectionLost, .timedOut, .dataNotAllowed, .internationalRoamingOff,
             .callIsActive, .cancelled:
            return .baglantiYok
        case .secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
             .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid, .clientCertificateRejected,
             .clientCertificateRequired, .appTransportSecurityRequiresSecureConnection:
            return .guvenliDegil
        case .cannotFindHost, .dnsLookupFailed:
            return .adresBulunamadi
        default:
            return .acilamadi
        }
    }

    /// `Content-Type` → (küçük harfli tür, karakter kümesi). Tür boşsa `nil`.
    static func icerikTuru(_ baslik: String?) -> (tur: String?, karakterKumesi: String?) {
        guard let baslik else { return (nil, nil) }
        let parcalar = baslik.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        let tur = parcalar.first?.lowercased()
        var kume: String?
        for p in parcalar.dropFirst() {
            let ad = p.prefix { $0 != "=" }.trimmingCharacters(in: .whitespaces).lowercased()
            guard ad == "charset", let esit = p.firstIndex(of: "=") else { continue }
            kume = p[p.index(after: esit)...].trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
        }
        return (tur?.isEmpty == false ? tur : nil, kume)
    }

    /// Türsüz gövde: `true` HTML, `false` düz metin, `nil` desteklenmeyen (PDF ya da ikili).
    static func kokla(_ veri: Data) -> Bool? {
        var bas = veri.prefix(1024)
        if bas.starts(with: [0xEF, 0xBB, 0xBF]) { bas = bas.dropFirst(3) }
        if bas.contains(0) { return nil }
        let icerik = bas.drop { [0x20, 0x09, 0x0A, 0x0D, 0x0C].contains($0) }
        if icerik.starts(with: Array("%PDF-".utf8)) { return nil }
        return icerik.first == UInt8(ascii: "<")
    }
}

// MARK: Karakter kümesi

/// Baytları metne çevirir. Sıra: başlıktaki `charset`; ilk 2 KB'taki `<meta charset>` ya da `http-equiv`
/// içeriği; UTF-8; Windows-1252. `iso-8859-1` ve `latin1` Windows-1252 olarak çözülür (tarayıcılar gibi).
public func metniCoz(_ veri: Data, karakterKumesi: String?) -> String? {
    if let k = karakterKumesi, let s = kumeyleCoz(veri, k) { return s }
    if let k = metaKarakterKumesi(veri.prefix(2048)), let s = kumeyleCoz(veri, k) { return s }
    if let s = utf8Coz(veri) { return s }
    return windows1252Coz(veri)
}

private func kumeyleCoz(_ veri: Data, _ ad: String) -> String? {
    switch ad.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "\"' ")) {
    case "utf-8", "utf8", "unicode-1-1-utf-8":
        return utf8Coz(veri)
    case "windows-1252", "cp1252", "x-cp1252", "iso-8859-1", "iso8859-1", "iso_8859-1", "latin1", "latin-1", "l1",
         "us-ascii", "ascii":
        return windows1252Coz(veri)
    case "utf-16le": return String(data: veri, encoding: .utf16LittleEndian)
    case "utf-16be": return String(data: veri, encoding: .utf16BigEndian)
    case "utf-16": return String(data: veri, encoding: .utf16)
    default: return nil
    }
}

private func utf8Coz(_ veri: Data) -> String? {
    let govde = veri.starts(with: [0xEF, 0xBB, 0xBF]) ? veri.dropFirst(3) : veri[...]
    return String(data: Data(govde), encoding: .utf8)
}

/// `<meta charset=x>` ya da `<meta http-equiv=… content="…; charset=x">` içindeki ilk küme adı.
func metaKarakterKumesi(_ bas: Data) -> String? {
    // Baytlar bire bir (Latin-1) okunur; yalnız ASCII aranır.
    let metin = String(bas.map { Character(Unicode.Scalar($0)) }).lowercased()
    var arama = metin.startIndex
    while let meta = metin.range(of: "<meta", range: arama..<metin.endIndex) {
        let son = metin[meta.upperBound...].firstIndex(of: ">") ?? metin.endIndex
        let etiket = metin[meta.upperBound..<son]
        if let c = etiket.range(of: "charset") {
            var i = c.upperBound
            func atla(_ k: (Character) -> Bool) { while i < etiket.endIndex, k(etiket[i]) { i = etiket.index(after: i) } }
            atla(\.isWhitespace)
            if i < etiket.endIndex, etiket[i] == "=" {
                i = etiket.index(after: i)
                atla { $0.isWhitespace || $0 == "\"" || $0 == "'" }
                let adBasi = i
                atla { $0.isASCII && ($0.isLetter || $0.isNumber || "-_.:".contains($0)) }
                if adBasi < i { return String(etiket[adBasi..<i]) }
            }
        }
        arama = son
    }
    return nil
}

/// Windows-1252: 0x80–0x9F dışında Latin-1 ile aynı. Her bayt bir karaktere çözülür.
func windows1252Coz(_ veri: Data) -> String {
    var s = String.UnicodeScalarView()
    s.reserveCapacity(veri.count)
    for b in veri { s.append(windows1252Karakteri(b)) }
    return String(s)
}

func windows1252Karakteri(_ b: UInt8) -> Unicode.Scalar {
    guard (0x80...0x9F).contains(b) else { return Unicode.Scalar(b) }
    return Unicode.Scalar(windows1252Tablosu[Int(b) - 0x80]) ?? Unicode.Scalar(b)
}

private let windows1252Tablosu: [UInt32] = [
    0x20AC, 0x0081, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x008D,
    0x017D, 0x008F, 0x0090, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A,
    0x0153, 0x009D, 0x017E, 0x0178,
]
