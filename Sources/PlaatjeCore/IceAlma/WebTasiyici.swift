import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Akışlı indirmenin boyut sınırı (R3-8): önce bildirilen uzunluk, sonra gelen baytların toplamı.
public struct BoyutSayaci: Sendable {
    public let enFazla: Int
    public private(set) var toplam = 0

    public init(enFazla: Int) { self.enFazla = enFazla }

    /// Bildirilen uzunluk yoksa (`nil` ya da URLSession'ın bilinmeyen değeri -1) ya da sınırdaysa kabul.
    public func basliktaKabul(_ beklenen: Int64?) -> Bool {
        guard let beklenen, beklenen >= 0 else { return true }
        return beklenen <= Int64(enFazla)
    }

    /// Parçayı sayar; toplam sınırı aşınca `false`.
    public mutating func ekle(_ n: Int) -> Bool {
        toplam += n
        return toplam <= enFazla
    }
}

public enum WebTasiyiciHatasi: Error {
    case cokBuyuk
    /// Yönlendirme http'ye gidiyordu (N1): izlenmedi, istek hiç gönderilmedi (→ `.guvenliDegil`).
    case guvensizYonlendirme
}

/// Web sayfası indiren taşıyıcı. Sınır aşılınca `WebTasiyiciHatasi.cokBuyuk`, ağ hatalarında `URLError` atar.
public protocol WebTasiyici: Sendable {
    func indir(_ istek: URLRequest, enFazla: Int) async throws -> (Data, HTTPURLResponse)
}

/// URLSession üstünde akışlı indirme. Her indirme kendi ephemeral oturumunda (çerez ve önbellek yok,
/// 20 sn) kendi görevidir. `Content-Length` sınırı aşıyorsa gövde hiç okunmaz; gelen baytlar sınırı aşınca
/// görev iptal edilir ve biriken veri bırakılır: bellekte sınırdan fazlası hiç tutulmaz.
public final class URLSessionWebTasiyici: NSObject, WebTasiyici, URLSessionDataDelegate, @unchecked Sendable {
    public static let zamanAsimi: TimeInterval = 20
    /// En çok bu kadar yönlendirme izlenir.
    public static let enFazlaYonlendirme = 5

    public enum YonlendirmeKarari: Equatable, Sendable {
        case izin
        /// Web adresi değil ya da sınır doldu: `URLError(.unsupportedURL)` (→ `.gecersizAdres`).
        case reddet
        /// Hedef `http` (N1): istek hiç gönderilmez; `WebTasiyiciHatasi.guvensizYonlendirme` (→ `.guvenliDegil`).
        /// macOS'ta ATS istisnası olan yerel adresler (`NSAllowsLocalNetworking`) de böylece düz http'ye gitmez.
        case guvensiz
    }

    /// Yönlendirme kararı: hedef `https` olmalı ve daha önce izlenen yönlendirme sınırın altında kalmalı.
    static func yonlendirmeKarari(hedef: URL?, izlenen: Int) -> YonlendirmeKarari {
        guard let hedef, webAdresiMi(hedef) else { return .reddet }
        guard hedef.scheme?.lowercased() == "https" else { return .guvensiz }
        return izlenen < enFazlaYonlendirme ? .izin : .reddet
    }

    static func yonlendirmeyeIzin(hedef: URL?, izlenen: Int) -> Bool {
        yonlendirmeKarari(hedef: hedef, izlenen: izlenen) == .izin
    }

    /// Yönlendirme temsilcisine uğramadan gelen 3xx yanıtın `Location` hedefi; 3xx değilse ya da hedef yoksa `.izin`.
    static func yonlendirmeYanitiKarari(_ yanit: URLResponse) -> YonlendirmeKarari {
        guard let http = yanit as? HTTPURLResponse, (300..<400).contains(http.statusCode),
              let yer = http.value(forHTTPHeaderField: "Location") else { return .izin }
        return yonlendirmeKarari(hedef: URL(string: yer, relativeTo: http.url)?.absoluteURL, izlenen: 0)
    }

    static func yonlendirmeYanitiReddedilir(_ yanit: URLResponse) -> Bool {
        yonlendirmeYanitiKarari(yanit) != .izin
    }

    private final class Indirme {
        let devam: CheckedContinuation<(Data, HTTPURLResponse), Error>
        let gorev: URLSessionDataTask
        var sayac: BoyutSayaci
        var veri = Data()
        var baslikDenetlendi = false
        var asildi = false
        var yonlendirme = 0
        var yonlendirmeReddedildi = false
        /// Reddedilen yönlendirme http'ye gidiyordu (N1).
        var guvensizYonlendirme = false

        init(devam: CheckedContinuation<(Data, HTTPURLResponse), Error>, gorev: URLSessionDataTask, enFazla: Int) {
            self.devam = devam; self.gorev = gorev; self.sayac = BoyutSayaci(enFazla: enFazla)
        }
    }

    private let kilit = NSLock()
    /// Uçuştaki indirmeler, görevin kimliğiyle.
    private var indirmeler: [ObjectIdentifier: Indirme] = [:]
    /// Görev kaydedilmeden önce gelen iptaller.
    private var erkenIptaller: Set<ObjectIdentifier> = []

    public override init() { super.init() }

    public func indir(_ istek: URLRequest, enFazla: Int) async throws -> (Data, HTTPURLResponse) {
        let ayar = URLSessionConfiguration.ephemeral
        ayar.timeoutIntervalForRequest = Self.zamanAsimi
        ayar.timeoutIntervalForResource = Self.zamanAsimi
        ayar.httpShouldSetCookies = false
        ayar.httpCookieAcceptPolicy = .never
        ayar.urlCache = nil
        ayar.requestCachePolicy = .reloadIgnoringLocalCacheData
        // Oturum temsilciyi güçlü tutar; görev bitince geçersiz kılınıp bırakılır.
        let oturum = URLSession(configuration: ayar, delegate: self, delegateQueue: nil)
        defer { oturum.finishTasksAndInvalidate() }
        let gorev = oturum.dataTask(with: istek)
        let anahtar = ObjectIdentifier(gorev)
        defer { kilit.withLock { _ = erkenIptaller.remove(anahtar) } }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { devam in
                let iptal: Bool = kilit.withLock {
                    if erkenIptaller.contains(anahtar) { return true }
                    indirmeler[anahtar] = Indirme(devam: devam, gorev: gorev, enFazla: enFazla)
                    return false
                }
                if iptal {
                    gorev.cancel()  // hiç başlamayan görev de biter; oturum geçersiz kılınabilir
                    devam.resume(throwing: CancellationError())
                } else {
                    gorev.resume()
                }
            }
        } onCancel: {
            self.iptalEt(anahtar)
        }
    }

    private func iptalEt(_ anahtar: ObjectIdentifier) {
        let gorev: URLSessionDataTask? = kilit.withLock {
            guard let i = indirmeler[anahtar] else { erkenIptaller.insert(anahtar); return nil }
            return i.gorev
        }
        gorev?.cancel()
    }

    /// Bildirilen uzunluğu bir kez denetler; sınırı aşıyorsa indirme işaretlenir ve `false` döner.
    /// Kilit altında çağrılır.
    private func baslikUygun(_ i: Indirme, _ yanit: URLResponse) -> Bool {
        guard !i.baslikDenetlendi else { return !i.asildi }
        i.baslikDenetlendi = true
        let beklenen = yanit.expectedContentLength
        if !i.sayac.basliktaKabul(beklenen >= 0 ? beklenen : nil) { i.asildi = true }
        return !i.asildi
    }

    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                           completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
        let devam: Bool = kilit.withLock {
            guard let i = indirmeler[ObjectIdentifier(dataTask)] else { return false }
            let karar = Self.yonlendirmeYanitiKarari(response)
            if karar != .izin {
                i.yonlendirmeReddedildi = true
                i.guvensizYonlendirme = karar == .guvensiz
                return false
            }
            return baslikUygun(i, response)
        }
        completionHandler(devam ? .allow : .cancel)
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                           newRequest request: URLRequest,
                           completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        let izin: Bool = kilit.withLock {
            guard let i = indirmeler[ObjectIdentifier(task)] else { return false }
            let karar = Self.yonlendirmeKarari(hedef: request.url, izlenen: i.yonlendirme)
            guard karar == .izin else {
                i.yonlendirmeReddedildi = true
                i.guvensizYonlendirme = karar == .guvensiz
                return false
            }
            i.yonlendirme += 1
            return true
        }
        if izin {
            completionHandler(request)
        } else {
            // Yönlendirme izlenmez; yanıtın gövdesi de beklenmez.
            completionHandler(nil)
            task.cancel()
        }
    }

    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let devam: Bool = kilit.withLock {
            guard let i = indirmeler[ObjectIdentifier(dataTask)], !i.asildi else { return false }
            // Yanıt temsilcisi çağrılmamış olsa da bildirilen uzunluk gövdeden önce denetlenir.
            if let yanit = dataTask.response, !baslikUygun(i, yanit) { return false }
            guard i.sayac.ekle(data.count) else {
                i.asildi = true
                i.veri = Data()
                return false
            }
            i.veri.append(data)
            return true
        }
        if !devam { dataTask.cancel() }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        guard let i = kilit.withLock({ indirmeler.removeValue(forKey: ObjectIdentifier(task)) }) else { return }
        if i.guvensizYonlendirme {
            i.devam.resume(throwing: WebTasiyiciHatasi.guvensizYonlendirme)
        } else if i.yonlendirmeReddedildi {
            i.devam.resume(throwing: URLError(.unsupportedURL))
        } else if i.asildi {
            i.devam.resume(throwing: WebTasiyiciHatasi.cokBuyuk)
        } else if let error {
            i.devam.resume(throwing: error)
        } else if let http = task.response as? HTTPURLResponse {
            i.devam.resume(returning: (i.veri, http))
        } else {
            i.devam.resume(throwing: URLError(.badServerResponse))
        }
    }
}
