import Foundation

/// Kelimenin öğrenme durumu (K2). Sıra: yeni < tanıdık < oturdu < bilinen.
public enum OgrenmeDurumu: String, Codable, Sendable, Comparable {
    case yeni, tanidik, oturdu, bilinen

    public var sira: Int {
        switch self {
        case .yeni: 0
        case .tanidik: 1
        case .oturdu: 2
        case .bilinen: 3
        }
    }

    public static func < (a: OgrenmeDurumu, b: OgrenmeDurumu) -> Bool { a.sira < b.sira }
}

public enum SinyalKaynagi: String, Codable, Sendable { case ilkBakis, bakti, gecti, yuruyus }

public enum BilinenKaynagi: String, Codable, Sendable { case tarama, okuma }

public struct Tekrar: Codable, Equatable, Sendable {
    public var tarih: Date
    public var not: Not
    public var kaynak: SinyalKaynagi

    public init(tarih: Date, not: Not, kaynak: SinyalKaynagi) {
        self.tarih = tarih; self.not = not; self.kaynak = kaynak
    }
}

public enum OgrenmeEsikleri {
    public static let tanidikBasari = 2
    public static let oturduGun = 21.0
    public static let bilinenGun = 90.0
    public static let bakilmadanGun = 3
    public static let enFazlaGecmis = 32
}

public struct OgrenmeKaydi: Codable, Equatable, Sendable {
    public var anahtar: KelimeAnahtari
    /// nil: hiç bakılmadı.
    public var fsrs: FSRSDurumu?
    public var ardisikBasari: Int
    public var bilinen: BilinenKaynagi?
    /// Bakılmamış kelimenin geçildiği farklı günler (en çok `bakilmadanGun`).
    public var gecisGunleri: [String]
    /// En çok `enFazlaGecmis` tekrar; eskiler atılır.
    public var gecmis: [Tekrar]

    public init(anahtar: KelimeAnahtari, fsrs: FSRSDurumu? = nil, ardisikBasari: Int = 0,
                bilinen: BilinenKaynagi? = nil, gecisGunleri: [String] = [], gecmis: [Tekrar] = []) {
        self.anahtar = anahtar; self.fsrs = fsrs; self.ardisikBasari = ardisikBasari
        self.bilinen = bilinen; self.gecisGunleri = gecisGunleri; self.gecmis = gecmis
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case anahtar, fsrs, ardisikBasari, bilinen, gecisGunleri, gecmis
    }

    /// Bu sürümün tanıdığı alan adları (tanınmayan alan yazılınca kaybolur).
    static var alanAdlari: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }

    /// Eksik alanlar varsayılanla gelir; var ama türü yanlış alan hata atar (girdi atlanır).
    /// Geçmişte çözülemeyen tek bir tekrar yalnız kendisi atlanır; kayıt korunur.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        var gecmis: [Tekrar] = []
        if c.contains(.gecmis) {
            var dizi = try c.nestedUnkeyedContainer(forKey: .gecmis)
            while !dizi.isAtEnd {
                if let t = try? dizi.decode(Tekrar.self) { gecmis.append(t) }
                else { _ = try dizi.decode(AtlananGirdi.self) }
            }
        }
        self.init(
            anahtar: try c.decode(KelimeAnahtari.self, forKey: .anahtar),
            fsrs: try c.decodeIfPresent(FSRSDurumu.self, forKey: .fsrs),
            ardisikBasari: try c.decodeIfPresent(Int.self, forKey: .ardisikBasari) ?? 0,
            bilinen: try c.decodeIfPresent(BilinenKaynagi.self, forKey: .bilinen),
            gecisGunleri: try c.decodeIfPresent([String].self, forKey: .gecisGunleri) ?? [],
            gecmis: gecmis)
    }

    /// K2, sırayla: S ≥ 90 → bilinen; ardışık < 2 → yeni; S < 21 → tanıdık; değilse oturdu.
    /// Hiç bakılmamış kelime yalnız `bilinen` kaynağı varsa bilinendir.
    public var durum: OgrenmeDurumu? {
        guard let fsrs else { return bilinen == nil ? nil : .bilinen }
        if fsrs.stabilite >= OgrenmeEsikleri.bilinenGun { return .bilinen }
        if ardisikBasari < OgrenmeEsikleri.tanidikBasari { return .yeni }
        if fsrs.stabilite < OgrenmeEsikleri.oturduGun { return .tanidik }
        return .oturdu
    }

    /// Bugün (04:00 sınırıyla, K3) notlu bir tekrar var mı.
    public func bugunNotlandi(simdi: Date, takvim: Calendar) -> Bool {
        let bugun = Zamanlayici.gun(simdi, takvim: takvim)
        return gecmis.contains { Zamanlayici.gun($0.tarih, takvim: takvim) == bugun }
    }

    /// Tekrarı sona ekler; geçmiş `enFazlaGecmis`'i aşarsa en eskiler atılır.
    public mutating func tekrarEkle(_ t: Tekrar) {
        gecmis.append(t)
        if gecmis.count > OgrenmeEsikleri.enFazlaGecmis {
            gecmis.removeFirst(gecmis.count - OgrenmeEsikleri.enFazlaGecmis)
        }
    }
}

/// Duruma göre resmin boyutu ve saydamlığı (K2).
public struct ResimDestegi: Equatable, Sendable {
    public let boyut: Double
    public let saydamlik: Double

    public static let yeni = ResimDestegi(boyut: 44, saydamlik: 1)
    public static let tanidik = ResimDestegi(boyut: 30, saydamlik: 1)
    public static let oturdu = ResimDestegi(boyut: 20, saydamlik: 0.55)

    /// Kaydı olmayan (`nil`) kelime de büyük resimle görünür; bilinen kelimede resim yok.
    public static func durum(_ d: OgrenmeDurumu?) -> ResimDestegi? {
        switch d {
        case nil, .yeni?: .yeni
        case .tanidik?: .tanidik
        case .oturdu?: .oturdu
        case .bilinen?: nil
        }
    }
}

/// Çözülemeyen dizi öğesini geçmek için: her değeri kabul eder, hiçbir şey okumaz.
struct AtlananGirdi: Decodable {
    init(from decoder: Decoder) throws {}
}

/// Adı serbest kodlama anahtarı (tanınmayan alanları saymak için).
struct SerbestAnahtar: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}
