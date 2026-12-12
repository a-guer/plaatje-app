import Foundation
@testable import PlaatjeCore

/// Ayarlanabilir sahte `MesajGonderici`: sıralı yanıt/hata, gecikme, çağrı sayacı,
/// eşzamanlı çağrı izleyici. Tüm durum kilitle korunur.
final class SahteGonderici: MesajGonderici, @unchecked Sendable {
    private let kilit = NSLock()
    private var yanitlar: [Result<String, Error>]
    private var varsayilan: Result<String, Error>
    private var gecikme: Duration
    private let kapiEsigi: Int
    private var _cagri = 0
    private var _simdi = 0
    private var _enCok = 0
    private var _istekler: [MesajIstegi] = []

    /// `yanitlar` sırayla tüketilir; bitince `varsayilan` döner.
    init(_ yanitlar: [Result<String, Error>] = [],
         varsayilan: Result<String, Error> = .success(""),
         gecikme: Duration = .zero,
         kapiEsigi: Int = 0) {
        self.kapiEsigi = kapiEsigi
        self.yanitlar = yanitlar
        self.varsayilan = varsayilan
        self.gecikme = gecikme
    }

    var cagri: Int { kilit.withLock { _cagri } }
    var enCokEsZamanli: Int { kilit.withLock { _enCok } }
    /// Gelen istekler, sırayla.
    var istekler: [MesajIstegi] { kilit.withLock { _istekler } }

    func yanitlariDegistir(_ y: [Result<String, Error>], varsayilan v: Result<String, Error>? = nil) {
        kilit.withLock { yanitlar = y; if let v { varsayilan = v } }
    }

    func gonder(_ istek: MesajIstegi) async throws -> MesajYaniti {
        let (gec, r): (Duration, Result<String, Error>) = kilit.withLock {
            _cagri += 1
            _istekler.append(istek)
            _simdi += 1
            _enCok = max(_enCok, _simdi)
            return (gecikme, yanitlar.isEmpty ? varsayilan : yanitlar.removeFirst())
        }
        defer { kilit.withLock { _simdi -= 1 } }
        // Mandal: en az `kapiEsigi` çağrı başlayana dek hiçbir çağrı dönmez (en çok 5 sn).
        if kapiEsigi > 0 {
            let son = ContinuousClock.now + .seconds(5)
            while cagri < kapiEsigi && ContinuousClock.now < son { try await Task.sleep(for: .milliseconds(1)) }
        }
        if gec > .zero { try await Task.sleep(for: gec) }
        return MesajYaniti(metin: try r.get(), girdiToken: 1, ciktiToken: 1)
    }
}
