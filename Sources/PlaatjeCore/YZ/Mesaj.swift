import Foundation

/// Şema kurmak için düz JSON değeri.
public indirect enum JSONDegeri: Codable, Equatable, Sendable {
    case yazi(String)
    case sayi(Double)
    case mantik(Bool)
    case dizi([JSONDegeri])
    case nesne([String: JSONDegeri])
    case bos

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .bos }
        else if let b = try? c.decode(Bool.self) { self = .mantik(b) }
        else if let d = try? c.decode(Double.self) { self = .sayi(d) }
        else if let s = try? c.decode(String.self) { self = .yazi(s) }
        else if let a = try? c.decode([JSONDegeri].self) { self = .dizi(a) }
        else { self = .nesne(try c.decode([String: JSONDegeri].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .yazi(let s): try c.encode(s)
        case .sayi(let d): try c.encode(d)
        case .mantik(let b): try c.encode(b)
        case .dizi(let a): try c.encode(a)
        case .nesne(let o): try c.encode(o)
        case .bos: try c.encodeNil()
        }
    }
}

/// Anthropic Messages API isteği (tek kullanıcı iletisi).
public struct MesajIstegi: Encodable, Sendable {
    public var model: String
    public var maxTokens: Int
    public var system: String
    public var kullanici: String
    public var dusunme: Bool
    public var efor: String
    public var jsonSema: JSONDegeri?
    /// İstemcinin bu çağrı için uyguladığı duvar saati sınırı (gövdeye yazılmaz). nil: taşıyıcının
    /// kendi (uzun) sınırı.
    public var zamanAsimi: Duration?

    public init(model: String, maxTokens: Int, system: String, kullanici: String,
                dusunme: Bool, efor: String, jsonSema: JSONDegeri?, zamanAsimi: Duration? = nil) {
        self.model = model
        self.maxTokens = maxTokens
        self.system = system
        self.kullanici = kullanici
        self.dusunme = dusunme
        self.efor = efor
        self.jsonSema = jsonSema
        self.zamanAsimi = zamanAsimi
    }

    private enum Anahtar: String, CodingKey {
        case model, system, messages, thinking
        case maxTokens = "max_tokens"
        case outputConfig = "output_config"
    }
    private struct Ileti: Encodable { let role: String; let content: String }
    private struct Dusunme: Encodable { let type = "adaptive" }
    private struct Bicim: Encodable { let type = "json_schema"; let schema: JSONDegeri }
    private struct CiktiAyari: Encodable { let effort: String; let format: Bicim? }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Anahtar.self)
        try c.encode(model, forKey: .model)
        try c.encode(maxTokens, forKey: .maxTokens)
        try c.encode(system, forKey: .system)
        try c.encode([Ileti(role: "user", content: kullanici)], forKey: .messages)
        if dusunme { try c.encode(Dusunme(), forKey: .thinking) }
        try c.encode(CiktiAyari(effort: efor, format: jsonSema.map { Bicim(schema: $0) }), forKey: .outputConfig)
    }
}

public struct MesajYaniti: Sendable {
    public let metin: String
    public let girdiToken: Int
    public let ciktiToken: Int

    public init(metin: String, girdiToken: Int, ciktiToken: Int) {
        self.metin = metin
        self.girdiToken = girdiToken
        self.ciktiToken = ciktiToken
    }
}

/// Hata değerleri hiçbir gizli bilgi (anahtar, gövde) taşımaz.
public enum YZHatasi: Error, Equatable, Sendable {
    case ayarYok, baglantiYok, yetkisiz, kotaDoldu, sunucu(Int), kesildi, reddedildi, bicim
}

public protocol MesajGonderici: Sendable {
    func gonder(_ istek: MesajIstegi) async throws -> MesajYaniti
}
