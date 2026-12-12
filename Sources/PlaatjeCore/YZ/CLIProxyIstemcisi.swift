import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public protocol HTTPTasiyici: Sendable {
    func gonder(_ istek: URLRequest) async throws -> (Data, HTTPURLResponse)
}

/// URLSession üstünde; Linux'ta da çalışsın diye `dataTask` + continuation.
public struct URLSessionTasiyici: HTTPTasiyici {
    private let oturum: URLSession

    public init(zamanAsimi: TimeInterval = 300) {
        let ayar = URLSessionConfiguration.ephemeral
        ayar.timeoutIntervalForRequest = zamanAsimi
        ayar.timeoutIntervalForResource = zamanAsimi
        oturum = URLSession(configuration: ayar)
    }

    public func gonder(_ istek: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let kutu = GorevKutusu()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { devam in
                let gorev = oturum.dataTask(with: istek) { veri, yanit, hata in
                    if let hata { devam.resume(throwing: hata) }
                    else if let veri, let http = yanit as? HTTPURLResponse { devam.resume(returning: (veri, http)) }
                    else { devam.resume(throwing: URLError(.badServerResponse)) }
                }
                kutu.koy(gorev)
                gorev.resume()
            }
        } onCancel: {
            // İptal (ya da istemcinin süre sınırı) uçuştaki isteği gerçekten durdurur.
            kutu.iptal()
        }
    }
}

/// `dataTask`ı iptal işleyicisine taşır; iptal görevden önce gelirse görev gelince iptal edilir.
private final class GorevKutusu: @unchecked Sendable {
    private let kilit = NSLock()
    private var gorev: URLSessionDataTask?
    private var iptalEdildi = false

    func koy(_ g: URLSessionDataTask) {
        let hemen = kilit.withLock { gorev = g; return iptalEdildi }
        if hemen { g.cancel() }
    }

    func iptal() {
        let g = kilit.withLock { iptalEdildi = true; return gorev }
        g?.cancel()
    }
}

public struct CLIProxyIstemcisi: MesajGonderici, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    private let adres: URL
    private let anahtar: String
    private let tasiyici: any HTTPTasiyici

    public init(adres: URL, anahtar: String, tasiyici: any HTTPTasiyici = URLSessionTasiyici()) {
        self.adres = adres
        self.anahtar = anahtar
        self.tasiyici = tasiyici
    }

    public var description: String { "CLIProxyIstemcisi(adres: \(adres.absoluteString), anahtar: ‹gizli›)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["adres": adres.absoluteString]) }

    private struct Yanit: Decodable {
        struct Blok: Decodable { let type: String; let text: String? }
        struct Kullanim: Decodable { let input_tokens: Int?; let output_tokens: Int? }
        let content: [Blok]
        let stop_reason: String?
        let usage: Kullanim?
    }

    /// URLError → YZHatasi. Yalnız yeniden denemeyle düzelmeyen ayar hataları (geçersiz adres, desteklenmeyen
    /// şema, ATS, sertifika) `.ayarYok`; geri kalan her şey geçici `.baglantiYok`. İptal `CancellationError` olur.
    static func esle(_ kod: URLError.Code) -> Error {
        switch kod {
        case .cancelled:
            return CancellationError()
        case .badURL, .unsupportedURL, .appTransportSecurityRequiresSecureConnection,
             .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot,
             .serverCertificateNotYetValid, .clientCertificateRejected, .clientCertificateRequired:
            return YZHatasi.ayarYok
        default:
            return YZHatasi.baglantiYok
        }
    }

    /// Taşıyıcıyı çağırır; `sinir` verildiyse duvar saati dolunca isteği iptal edip `.timedOut` fırlatır.
    private func tasi(_ r: URLRequest, sinir: Duration?) async throws -> (Data, HTTPURLResponse) {
        let tasiyici = self.tasiyici
        guard let sinir else { return try await tasiyici.gonder(r) }
        return try await withThrowingTaskGroup(of: (Data, HTTPURLResponse)?.self) { grup in
            grup.addTask { try await tasiyici.gonder(r) }
            grup.addTask { try await Task.sleep(for: sinir); return nil }
            defer { grup.cancelAll() }
            guard let ilk = try await grup.next(), let sonuc = ilk else { throw URLError(.timedOut) }
            return sonuc
        }
    }

    public func gonder(_ istek: MesajIstegi) async throws -> MesajYaniti {
        var r = URLRequest(url: adres.appendingPathComponent("v1/messages"))
        r.httpMethod = "POST"
        r.setValue(anahtar, forHTTPHeaderField: "x-api-key")
        r.setValue("Bearer \(anahtar)", forHTTPHeaderField: "Authorization")
        r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        r.setValue("application/json", forHTTPHeaderField: "content-type")
        do { r.httpBody = try JSONEncoder().encode(istek) } catch { throw YZHatasi.bicim }

        if let sinir = istek.zamanAsimi {
            r.timeoutInterval = Double(sinir.components.seconds) + Double(sinir.components.attoseconds) / 1e18
        }

        let veri: Data
        let http: HTTPURLResponse
        do {
            (veri, http) = try await tasi(r, sinir: istek.zamanAsimi)
        } catch is CancellationError {
            throw CancellationError()
        } catch let hata as URLError {
            throw Self.esle(hata.code)
        } catch {
            throw YZHatasi.baglantiYok
        }

        switch http.statusCode {
        case 200..<300: break
        case 401, 403: throw YZHatasi.yetkisiz
        case 429: throw YZHatasi.kotaDoldu
        default: throw YZHatasi.sunucu(http.statusCode)
        }

        guard let y = try? JSONDecoder().decode(Yanit.self, from: veri) else { throw YZHatasi.bicim }
        switch y.stop_reason {
        case "end_turn": break
        case "max_tokens": throw YZHatasi.kesildi
        case "refusal": throw YZHatasi.reddedildi
        default: throw YZHatasi.bicim
        }
        let metin = y.content.filter { $0.type == "text" }.compactMap(\.text).joined()
        return MesajYaniti(metin: metin, girdiToken: y.usage?.input_tokens ?? 0, ciktiToken: y.usage?.output_tokens ?? 0)
    }
}
