import Foundation
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import PlaatjeCore

/// Canlı sayfa çözümleme ölçüm düzeneği. Ağa çıkmaz; isteği dosyaya yazar,
/// dışarıda (vekil üstünden) alınan ham yanıtı gerçek ayrıştırıcıdan geçirir.
///   PLAATJE_CANLI_YAZ=1 swift test --filter CanliOlcum   → canli/cozumleme-istek.json
///   PLAATJE_CANLI_OKU=1 swift test --filter CanliOlcum   ← canli/cozumleme-yanit.json
@Suite struct CanliOlcum {
    /// Sayfalamanın izin verdiği en büyük sayfaya yakın (≤ 1,2 × 220 = 264 kelime) gerçek düzyazı.
    static let ornekMetin = """
    Op een koude ochtend in november stapt Sanne om half acht uit haar bed. Buiten regent het al sinds middernacht, en de straat voor haar huis in Utrecht glimt van het water. Haar kat miauwt boos bij de deur. Ze zet koffie, snijdt twee boterhammen en kijkt ondertussen naar de berichten op haar telefoon. Haar broer Daan belt haar meestal op zondag op, maar vandaag heeft hij al drie keer gebeld. Dat is vreemd, denkt ze. Ze trekt haar jas aan, pakt haar tas en fietst door de regen naar het station. Op het perron wachten honderden mensen, want de trein van tien over acht heeft vertraging. Een oude man naast haar vertelt dat er een storing is bij Amersfoort. Sanne zucht en belt haar broer terug.

    Daan neemt meteen op. Hij heeft gisteren een oud huis aan de rand van het dorp gekocht, vlak bij de rivier, en hij wil dat zijn zus het zaterdag komt bekijken. Het dak lekt, de keuken is klein en in de tuin staat een scheve schuur, maar volgens hem is het precies wat hij zocht. Sanne lacht en vraagt hoeveel hij ervoor heeft betaald. Hij noemt een bedrag dat haar laat schrikken, en toch hoort ze hoe gelukkig hij is. Ze belooft dat ze zaterdag met de bus naar hem toe komt. Dan komt de trein binnen. Terwijl de natte weilanden voorbij schuiven, denkt ze aan hun opa, die vroeger ook bij een rivier woonde en hun leerde vissen. Ze glimlacht, sluit haar ogen en luistert naar het tikken van de regen op het glas.
    """

    static var kok: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
    static var klasor: URL { kok.appendingPathComponent("canli") }
    static var istekDosyasi: URL { klasor.appendingPathComponent("cozumleme-istek.json") }
    static var yanitDosyasi: URL { klasor.appendingPathComponent("cozumleme-yanit.json") }

    static var sayfa: String {
        let sayfalar = sayfalaraBol(ornekMetin)
        precondition(sayfalar.count == 1, "örnek metin tek sayfa olmalı")
        return sayfalar[0]
    }
    static var belirtecler: [Belirtec] { belirtecle(sayfa) }
    static var kelimeSayisi: Int { belirtecler.filter(\.kelimeMi).count }

    static func ortam(_ ad: String) -> Bool { ProcessInfo.processInfo.environment[ad] == "1" }

    /// Gövdeyi yakalar, sonra iptal eder: ağ yok, yeniden deneme yok.
    final class Yakalayici: HTTPTasiyici, @unchecked Sendable {
        private let kilit = NSLock()
        private var _govde: Data?
        var govde: Data? { kilit.withLock { _govde } }
        func gonder(_ istek: URLRequest) async throws -> (Data, HTTPURLResponse) {
            kilit.withLock { _govde = istek.httpBody }
            throw CancellationError()
        }
    }

    /// Kaydedilmiş ham yanıtı 200 ile döndürür.
    struct Kayittan: HTTPTasiyici {
        let veri: Data
        func gonder(_ istek: URLRequest) async throws -> (Data, HTTPURLResponse) {
            (veri, HTTPURLResponse(url: istek.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
    }

    static let sahteAdres = URL(string: "http://olcum.invalid")!

    @Test(.enabled(if: ortam("PLAATJE_CANLI_YAZ")))
    func istegiYaz() async throws {
        let sayfaKelime = Self.sayfa.split(whereSeparator: \.isWhitespace).count
        #expect(sayfaKelime >= 255 && sayfaKelime <= 264)
        let y = Yakalayici()
        let istemci = CLIProxyIstemcisi(adres: Self.sahteAdres, anahtar: "olcum", tasiyici: y)
        await #expect(throws: CancellationError.self) {
            _ = try await Cozumleme.coz(belirtecler: Self.belirtecler, gonderici: istemci)
        }
        let govde = try #require(y.govde)
        try FileManager.default.createDirectory(at: Self.klasor, withIntermediateDirectories: true)
        try govde.write(to: Self.istekDosyasi)
        let istek = Cozumleme.istek(belirtecler: Self.belirtecler)
        print("""
        [canlı] istek yazıldı: \(Self.istekDosyasi.path)
        [canlı] sayfa kelimesi (boşluk): \(sayfaKelime), çözülecek sözcük: \(Self.kelimeSayisi)
        [canlı] model: \(istek.model), max_tokens: \(istek.maxTokens), düşünme: \(istek.dusunme), efor: \(istek.efor)
        [canlı] gövde: \(govde.count) bayt
        """)
    }

    private struct HamYanit: Decodable {
        struct Blok: Decodable { let type: String; let text: String?; let thinking: String? }
        struct Kullanim: Decodable { let input_tokens: Int?; let output_tokens: Int? }
        let content: [Blok]?
        let stop_reason: String?
        let usage: Kullanim?
    }

    /// Ayrıştırıcının tek "bicim" hatasını ayrıntılandırır (yalnız tanı için; sıkı biçim "i:lemma|kod…").
    static func dogrulamaAyrintisi(_ metin: String, kelimeSayisi n: Int) -> [String] {
        guard let kok = try? JSONSerialization.jsonObject(with: Data(metin.utf8)) as? [String: Any],
              let dizi = kok["s"] as? [String]
        else {
            let kaba = metin.components(separatedBy: "|").count - 1
            return ["JSON çözülemedi (kesik olabilir); metinde ~\(kaba) kayıt var"]
        }
        var sorunlar: [String] = []
        if dizi.count != n { sorunlar.append("kayıt sayısı \(dizi.count), beklenen \(n)") }
        var iler: [Int] = []
        let kodlar: Set<String> = ["de", "het", "i", "f", "s", "z", "w", "o", "n", "x"]
        for d in dizi {
            let iki = d.split(separator: ":", maxSplits: 1)
            guard iki.count == 2, let i = Int(iki[0]) else { sorunlar.append("numarasız kayıt: \(d)"); continue }
            iler.append(i)
            let alan = iki[1].split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            if alan.count < 2 || alan[0].isEmpty || !kodlar.contains(alan[1]) { sorunlar.append("i=\(i) bozuk: \(d)") }
            for ek in alan.dropFirst(2) where ek.hasPrefix(">") {
                if let b = Int(ek.dropFirst()), (0..<n).contains(b), b != i { continue }
                sorunlar.append("i=\(i) geçersiz bağ \(ek) (atılır, sayfa düşmez)")
            }
        }
        let eksik = Set(0..<n).subtracting(iler).sorted()
        if !eksik.isEmpty { sorunlar.append("eksik numaralar: \(eksik)") }
        let fazla = Set(iler).subtracting(0..<n).sorted()
        if !fazla.isEmpty { sorunlar.append("aralık dışı numaralar: \(fazla)") }
        let yinelenen = Dictionary(grouping: iler, by: { $0 }).filter { $0.value.count > 1 }.keys.sorted()
        if !yinelenen.isEmpty { sorunlar.append("yinelenen numaralar: \(yinelenen)") }
        return sorunlar
    }

    @Test(.enabled(if: ortam("PLAATJE_CANLI_OKU")))
    func yanitiOku() async throws {
        let veri = try Data(contentsOf: Self.yanitDosyasi)
        let n = Self.kelimeSayisi
        var satirlar: [String] = ["[canlı] yanıt: \(Self.yanitDosyasi.path) (\(veri.count) bayt), beklenen sözcük: \(n)"]
        let ham = try? JSONDecoder().decode(HamYanit.self, from: veri)
        satirlar.append("[canlı] stop_reason: \(ham?.stop_reason ?? "—")")
        satirlar.append("[canlı] usage: input_tokens=\(ham?.usage?.input_tokens.map(String.init) ?? "—") output_tokens=\(ham?.usage?.output_tokens.map(String.init) ?? "—")")
        for b in ham?.content ?? [] {
            let uzunluk = (b.text ?? b.thinking)?.count ?? 0
            satirlar.append("[canlı] blok: \(b.type), \(uzunluk) karakter")
        }
        if ham == nil {
            satirlar.append("[canlı] ham yanıt Messages API biçiminde değil: \(String(decoding: veri.prefix(300), as: UTF8.self))")
        }

        let istemci = CLIProxyIstemcisi(adres: Self.sahteAdres, anahtar: "olcum", tasiyici: Kayittan(veri: veri))
        var basarili = false
        do {
            let yanit = try await istemci.gonder(Cozumleme.istek(belirtecler: Self.belirtecler))
            do {
                let cozum = try Cozumleme.ayristir(yanit.metin, kelimeSayisi: n)
                basarili = true
                satirlar.append("[canlı] ayrıştırma: BAŞARILI, kapsanan sözcük \(cozum.sozcukler.count)/\(n)")
                let bagli = cozum.sozcukler.filter { $0.bagli != nil }.map { "\($0.i)→\($0.bagli!) \($0.lemma)" }
                satirlar.append("[canlı] ayrılabilir bağlar: \(bagli)")
                let ozet = cozum.sozcukler.prefix(12).map { "\($0.i):\($0.lemma)/\($0.tur.rawValue)\($0.artikel.map { "/" + $0.rawValue } ?? "")" }
                satirlar.append("[canlı] ilk kayıtlar: \(ozet.joined(separator: " "))")
                satirlar += Self.dogrulamaAyrintisi(yanit.metin, kelimeSayisi: n).map { "[canlı]   - \($0)" }
                satirlar.append("[canlı] çıktı token/sözcük: \(String(format: "%.1f", Double(ham?.usage?.output_tokens ?? 0) / Double(n))) (düşünme dahil)")
            } catch {
                satirlar.append("[canlı] ayrıştırma: BAŞARISIZ (\(error))")
                satirlar += Self.dogrulamaAyrintisi(yanit.metin, kelimeSayisi: n).map { "[canlı]   - \($0)" }
            }
        } catch {
            satirlar.append("[canlı] istemci hatası: \(error)")
            let metin = (ham?.content ?? []).filter { $0.type == "text" }.compactMap(\.text).joined()
            satirlar += Self.dogrulamaAyrintisi(metin, kelimeSayisi: n).map { "[canlı]   - \($0)" }
        }
        let rapor = satirlar.joined(separator: "\n")
        print(rapor)
        try? Data((rapor + "\n").utf8).write(to: Self.klasor.appendingPathComponent("cozumleme-olcum.txt"))
        #expect(basarili, "çözümleme başarısız; ayrıntı canli/cozumleme-olcum.txt")
    }
}
