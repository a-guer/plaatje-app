import Foundation
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import PlaatjeCore

private let sahteAnahtar = "test-anahtar-123"
private let adres = URL(string: "http://example.invalid:8318")!

private final class SahteTasiyici: HTTPTasiyici, @unchecked Sendable {
    private let kilit = NSLock()
    private var _istek: URLRequest?
    let yanit: @Sendable (URLRequest) throws -> (Data, Int)

    init(_ yanit: @escaping @Sendable (URLRequest) throws -> (Data, Int)) { self.yanit = yanit }

    var sonIstek: URLRequest? { kilit.withLock { _istek } }

    func gonder(_ istek: URLRequest) async throws -> (Data, HTTPURLResponse) {
        kilit.withLock { _istek = istek }
        let (veri, kod) = try yanit(istek)
        let r = HTTPURLResponse(url: istek.url!, statusCode: kod, httpVersion: nil, headerFields: nil)!
        return (veri, r)
    }
}

/// Hiç yanıt vermeyen taşıyıcı; iptal edilince bunu kaydeder.
private actor YavasTasiyici: HTTPTasiyici {
    private var iptal = false
    func iptalEdildi() -> Bool { iptal }
    private func isaretle() { iptal = true }

    nonisolated func gonder(_ istek: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            try await Task.sleep(for: .seconds(60))
        } catch {
            await isaretle()
            throw URLError(.cancelled)
        }
        throw URLError(.timedOut)
    }
}

private func govde(_ stop: String, _ content: String) -> Data {
    Data(#"{"id":"x","content":\#(content),"stop_reason":"\#(stop)","usage":{"input_tokens":12,"output_tokens":34,"extra":1},"yeni":true}"#.utf8)
}

private func istemci(_ t: any HTTPTasiyici) -> CLIProxyIstemcisi {
    CLIProxyIstemcisi(adres: adres, anahtar: sahteAnahtar, tasiyici: t)
}

private func istek(dusunme: Bool = false, sema: JSONDegeri? = nil) -> MesajIstegi {
    MesajIstegi(model: "claude-haiku-5-5", maxTokens: 8000, system: "sys", kullanici: "merhaba",
                dusunme: dusunme, efor: "low", jsonSema: sema)
}

@Suite struct CLIProxyIstemcisiTests {
    @Test func istekBasliklariVeGovdesi() async throws {
        let t = SahteTasiyici { _ in (govde("end_turn", #"[{"type":"text","text":"a"}]"#), 200) }
        let sema: JSONDegeri = .nesne(["type": .yazi("object"), "x": .dizi([.sayi(1), .mantik(true), .bos])])
        _ = try await istemci(t).gonder(istek(sema: sema))
        let r = try #require(t.sonIstek)
        #expect(r.url?.absoluteString == "http://example.invalid:8318/v1/messages")
        #expect(r.httpMethod == "POST")
        #expect(r.value(forHTTPHeaderField: "x-api-key") == sahteAnahtar)
        #expect(r.value(forHTTPHeaderField: "Authorization") == "Bearer \(sahteAnahtar)")
        #expect(r.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")
        #expect(r.value(forHTTPHeaderField: "content-type") == "application/json")
        let b = try #require(r.httpBody)
        let j = try #require(JSONSerialization.jsonObject(with: b) as? [String: Any])
        #expect(j["model"] as? String == "claude-haiku-5-5")
        #expect(j["max_tokens"] as? Int == 8000)
        #expect(j["system"] as? String == "sys")
        let m = try #require(j["messages"] as? [[String: Any]])
        #expect(m.first?["role"] as? String == "user")
        #expect(m.first?["content"] as? String == "merhaba")
        let oc = try #require(j["output_config"] as? [String: Any])
        #expect(oc["effort"] as? String == "low")
        let f = try #require(oc["format"] as? [String: Any])
        #expect(f["type"] as? String == "json_schema")
        let s = try #require(f["schema"] as? [String: Any])
        #expect(s["type"] as? String == "object")
        #expect((s["x"] as? [Any])?.count == 3)
        #expect(j["thinking"] == nil)
    }

    @Test func dusunmeVeSemasizGovde() async throws {
        let t = SahteTasiyici { _ in (govde("end_turn", #"[{"type":"text","text":"a"}]"#), 200) }
        _ = try await istemci(t).gonder(istek(dusunme: true))
        let b = try #require(t.sonIstek?.httpBody)
        let j = try #require(JSONSerialization.jsonObject(with: b) as? [String: Any])
        #expect((j["thinking"] as? [String: Any])?["type"] as? String == "adaptive")
        let oc = try #require(j["output_config"] as? [String: Any])
        #expect(oc["format"] == nil)
    }

    @Test func metinBloklariBirlesir() async throws {
        let c = #"[{"type":"thinking","thinking":"hm","signature":"s"},{"type":"text","text":"a"},{"type":"text","text":"b"}]"#
        let t = SahteTasiyici { _ in (govde("end_turn", c), 200) }
        let y = try await istemci(t).gonder(istek())
        #expect(y.metin == "ab")
        #expect(y.girdiToken == 12)
        #expect(y.ciktiToken == 34)
    }

    @Test func stopNedenleri() async {
        for (neden, beklenen) in [("max_tokens", YZHatasi.kesildi), ("refusal", .reddedildi), ("tool_use", .bicim)] {
            let t = SahteTasiyici { _ in (govde(neden, #"[{"type":"text","text":"a"}]"#), 200) }
            await #expect(throws: beklenen) { try await istemci(t).gonder(istek()) }
        }
    }

    @Test func httpHatalari() async {
        for (kod, beklenen) in [(401, YZHatasi.yetkisiz), (403, .yetkisiz), (429, .kotaDoldu), (502, .sunucu(502)), (400, .sunucu(400))] {
            let t = SahteTasiyici { _ in (Data("{}".utf8), kod) }
            await #expect(throws: beklenen) { try await istemci(t).gonder(istek()) }
        }
        let t = SahteTasiyici { _ in throw URLError(.cannotConnectToHost) }
        await #expect(throws: YZHatasi.baglantiYok) { try await istemci(t).gonder(istek()) }
    }

    @Test func bozukGovdeBicimHatasi() async {
        let t = SahteTasiyici { _ in (Data("yok".utf8), 200) }
        await #expect(throws: YZHatasi.bicim) { try await istemci(t).gonder(istek()) }
    }

    @Test func anahtarHataMesajinaSizmaz() async {
        let hatalar: [YZHatasi] = [.ayarYok, .baglantiYok, .yetkisiz, .kotaDoldu, .sunucu(500), .kesildi, .reddedildi, .bicim]
        for h in hatalar {
            #expect(!String(describing: h).contains(sahteAnahtar))
            #expect(!h.localizedDescription.contains(sahteAnahtar))
        }
        for kod in [401, 429, 502] {
            // Sunucu anahtarı geri yankılasa bile hata onu taşımaz.
            let t = SahteTasiyici { _ in (Data(sahteAnahtar.utf8), kod) }
            do { _ = try await istemci(t).gonder(istek()); Issue.record("hata bekleniyordu") }
            catch { #expect(!String(describing: error).contains(sahteAnahtar)) }
        }
    }

    @Test func urlHatasiEslemesi() async {
        let t = SahteTasiyici { _ in throw URLError(.cancelled) }
        await #expect(throws: CancellationError.self) { try await istemci(t).gonder(istek()) }
        // Yalnız gerçekten ayardan kaynaklanan, yeniden denemeyle düzelmeyen hatalar `.ayarYok`.
        let ayar: [URLError.Code] = [.badURL, .unsupportedURL, .appTransportSecurityRequiresSecureConnection,
                                     .serverCertificateUntrusted, .serverCertificateHasBadDate,
                                     .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid,
                                     .clientCertificateRejected, .clientCertificateRequired]
        for kod in ayar {
            let t = SahteTasiyici { _ in throw URLError(kod) }
            await #expect(throws: YZHatasi.ayarYok, "\(kod)") { try await istemci(t).gonder(istek()) }
        }
        // Geri kalan her şey geçicidir: bağlantı gelince düzelebilir.
        let gecici: [URLError.Code] = [.notConnectedToInternet, .cannotConnectToHost, .timedOut,
                                       .networkConnectionLost, .cannotFindHost, .dnsLookupFailed, .dataNotAllowed,
                                       .badServerResponse, .cannotParseResponse, .secureConnectionFailed,
                                       .internationalRoamingOff, .callIsActive, .resourceUnavailable, .unknown]
        for kod in gecici {
            let t = SahteTasiyici { _ in throw URLError(kod) }
            await #expect(throws: YZHatasi.baglantiYok, "\(kod)") { try await istemci(t).gonder(istek()) }
        }
        // URLError olmayan taşıyıcı hatası da geçici sayılır.
        struct Baska: Error {}
        let b = SahteTasiyici { _ in throw Baska() }
        await #expect(throws: YZHatasi.baglantiYok) { try await istemci(b).gonder(istek()) }
    }

    @Test func zamanAsimiBaglantiYokOlur() async {
        // Soket açık ama yanıt hiç gelmiyor (Tailscale, Wi-Fi düştü): istek sınırında kesilir.
        let t = YavasTasiyici()
        var i = istek()
        i.zamanAsimi = .milliseconds(50)
        let bas = ContinuousClock.now
        await #expect(throws: YZHatasi.baglantiYok) { try await istemci(t).gonder(i) }
        // Taşıyıcı 60 sn uyur: sınır yalnız "beklemedi" der. Paylaşılan CI'da 50 ms'lik kesme 11,7 sn ölçüldü (`tas-3b`).
        #expect(ContinuousClock.now - bas < .seconds(30))
        #expect(await t.iptalEdildi())
    }

    @Test func zamanAsimiYoksaBeklenir() async throws {
        let t = SahteTasiyici { _ in (govde("end_turn", #"[{"type":"text","text":"a"}]"#), 200) }
        var i = istek()
        i.zamanAsimi = .seconds(30)
        #expect(try await istemci(t).gonder(i).metin == "a")
    }

    @Test func haikuCagrilariKisaSinirli() {
        let k = KelimeAnahtari(lemma: "huis", anlamNo: 1)
        #expect(KartIstemi.istek(anahtar: k, tur: .isim, cumle: "x").zamanAsimi == .seconds(45))
        #expect(Cozumleme.istek(belirtecler: belirtecle("Het huis.")).zamanAsimi == .seconds(45))
        // Çizim uzun sınırı (taşıyıcınınki) kullanır.
        #expect(CizimIstemi.kelimeIstegi(anahtar: k, anlam: "ev").zamanAsimi == nil)
    }

    @Test func istemciAnahtariYansitmaIleSizdirmaz() {
        let c = istemci(SahteTasiyici { _ in (Data(), 200) })
        var d = ""
        dump(c, to: &d)
        #expect(!String(describing: c).contains(sahteAnahtar))
        #expect(!String(reflecting: c).contains(sahteAnahtar))
        #expect(!d.contains(sahteAnahtar))
    }
}
