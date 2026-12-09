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
        try await withCheckedThrowingContinuation { devam in
            let gorev = oturum.dataTask(with: istek) { veri, yanit, hata in
                if let hata { devam.resume(throwing: hata) }
                else if let veri, let http = yanit as? HTTPURLResponse { devam.resume(returning: (veri, http)) }
                else { devam.resume(throwing: URLError(.badServerResponse)) }
            }
            gorev.resume()
        }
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

    public func gonder(_ istek: MesajIstegi) async throws -> MesajYaniti {
        var r = URLRequest(url: adres.appendingPathComponent("v1/messages"))
        r.httpMethod = "POST"
        r.setValue(anahtar, forHTTPHeaderField: "x-api-key")
        r.setValue("Bearer \(anahtar)", forHTTPHeaderField: "Authorization")
        r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        r.setValue("application/json", forHTTPHeaderField: "content-type")
        do { r.httpBody = try JSONEncoder().encode(istek) } catch { throw YZHatasi.bicim }

        let veri: Data
        let http: HTTPURLResponse
        do {
            (veri, http) = try await tasiyici.gonder(r)
        } catch let hata as URLError {
            switch hata.code {
            case .notConnectedToInternet, .cannotConnectToHost, .timedOut, .networkConnectionLost, .cannotFindHost:
                throw YZHatasi.baglantiYok
            case .cancelled:
                throw CancellationError()
            default:
                // badURL, unsupportedURL, ATS, TLS vb. kalıcı ayar hataları; yeniden denemekle düzelmez.
                throw YZHatasi.ayarYok
            }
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
