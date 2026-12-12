import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import PlaatjeCore

/// Ağsız `WebTasiyici`: durum kodu, başlıklar, gövde (parça parça), son adres ya da hata.
/// Gerçek taşıyıcı gibi `enFazla`'ya `BoyutSayaci` ile uyar: önce `Content-Length`, sonra parçalar.
final class SahteWebTasiyici: WebTasiyici, @unchecked Sendable {
    private let kilit = NSLock()
    private let kod: Int
    private let basliklar: [String: String]
    private let govde: Data
    private let parcaBoyutu: Int
    private let sonAdres: URL?
    private let hata: Error?
    private var _okunan = 0
    private var _istekler: [URLRequest] = []

    init(kod: Int = 200, basliklar: [String: String] = ["Content-Type": "text/html; charset=utf-8"],
         govde: Data = Data(), parcaBoyutu: Int = 64 * 1024, sonAdres: URL? = nil, hata: Error? = nil) {
        self.kod = kod; self.basliklar = basliklar; self.govde = govde
        self.parcaBoyutu = parcaBoyutu; self.sonAdres = sonAdres; self.hata = hata
    }

    convenience init(html: String, kod: Int = 200) {
        self.init(kod: kod, govde: Data(html.utf8))
    }

    /// Taşıyıcının "ağdan" okuduğu toplam bayt.
    var okunan: Int { kilit.withLock { _okunan } }
    var istekler: [URLRequest] { kilit.withLock { _istekler } }

    func indir(_ istek: URLRequest, enFazla: Int) async throws -> (Data, HTTPURLResponse) {
        kilit.withLock { _istekler.append(istek) }
        if let hata { throw hata }
        let yanit = HTTPURLResponse(url: sonAdres ?? istek.url!, statusCode: kod, httpVersion: "HTTP/1.1",
                                    headerFields: basliklar)!
        var sayac = BoyutSayaci(enFazla: enFazla)
        let beklenen = basliklar.first { $0.key.lowercased() == "content-length" }.flatMap { Int64($0.value) }
        guard sayac.basliktaKabul(beklenen) else { throw WebTasiyiciHatasi.cokBuyuk }
        var veri = Data()
        var bas = 0
        while bas < govde.count {
            let parca = govde[bas..<min(bas + parcaBoyutu, govde.count)]
            bas += parca.count
            kilit.withLock { _okunan += parca.count }
            guard sayac.ekle(parca.count) else { throw WebTasiyiciHatasi.cokBuyuk }
            veri.append(parca)
        }
        return (veri, yanit)
    }
}
