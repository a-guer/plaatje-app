import Foundation

// Günün hikâyesinin verisi (Plan 4, K4): `hikaye.json` ve `hikayeler/<id>/kare-<n>.svg`.

/// Hikâyenin bir karesi: Hollandaca altyazı, Türkçesi ve çizer için sahne tarifi (Türkçe, gösterilmez).
public struct HikayeKaresi: Codable, Equatable, Sendable {
    public var nl: String
    public var tr: String
    public var sahne: String

    public init(nl: String, tr: String, sahne: String) {
        self.nl = nl; self.tr = tr; self.sahne = sahne
    }
}

/// Bir günün dört karelik hikâyesi.
public struct Hikaye: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    /// Doğduğu gün (`Zamanlayici.gun`, 04:00 sınırı).
    public var gun: String
    public var olusturma: Date
    public var baslik: String
    public var baslikTr: String
    /// `HikayeKurali.kareSayisi` kare.
    public var kareler: [HikayeKaresi]
    /// Hikâyede kullanılan kelimeler, seçim listesindeki sırayla.
    public var kelimeler: [KelimeAnahtari]
    /// Seçim penceresi: `HikayeKurali.yakinGun` ya da `genisGun`.
    public var pencere: Int
    /// Dört altyazının (`altyaziMetni`) Haiku çözümü; gelene dek altyazı düz görünür (K6).
    public var altyaziCozumu: SayfaCozumu?
    /// İlk okunduğu an (K7); bir kez yazılır.
    public var okundu: Date?
    /// Kuyruğun "çizilemedi" dediği kare numaraları (R4-13); kendiliğinden yeniden istenmez.
    public var cizilemeyenler: Set<Int>

    public init(id: UUID, gun: String, olusturma: Date, baslik: String, baslikTr: String,
                kareler: [HikayeKaresi], kelimeler: [KelimeAnahtari], pencere: Int,
                altyaziCozumu: SayfaCozumu? = nil, okundu: Date? = nil, cizilemeyenler: Set<Int> = []) {
        self.id = id; self.gun = gun; self.olusturma = olusturma
        self.baslik = baslik; self.baslikTr = baslikTr
        self.kareler = kareler; self.kelimeler = kelimeler; self.pencere = pencere
        self.altyaziCozumu = altyaziCozumu; self.okundu = okundu; self.cizilemeyenler = cizilemeyenler
    }

    private enum CodingKeys: String, CodingKey {
        case id, gun, olusturma, baslik, baslikTr, kareler, kelimeler, pencere, altyaziCozumu, okundu, cizilemeyenler
    }

    /// `cizilemeyenler` anahtarı olmayan (eski) kayıt boş küme okur; diğer alanlar zorunludur.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(UUID.self, forKey: .id),
            gun: try c.decode(String.self, forKey: .gun),
            olusturma: try c.decode(Date.self, forKey: .olusturma),
            baslik: try c.decode(String.self, forKey: .baslik),
            baslikTr: try c.decode(String.self, forKey: .baslikTr),
            kareler: try c.decode([HikayeKaresi].self, forKey: .kareler),
            kelimeler: try c.decode([KelimeAnahtari].self, forKey: .kelimeler),
            pencere: try c.decode(Int.self, forKey: .pencere),
            altyaziCozumu: try c.decodeIfPresent(SayfaCozumu.self, forKey: .altyaziCozumu),
            okundu: try c.decodeIfPresent(Date.self, forKey: .okundu),
            cizilemeyenler: try c.decodeIfPresent(Set<Int>.self, forKey: .cizilemeyenler) ?? [])
    }

    /// Küme sıralı yazılır: aynı hikâye hep aynı baytlarla diske gider.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(gun, forKey: .gun)
        try c.encode(olusturma, forKey: .olusturma)
        try c.encode(baslik, forKey: .baslik)
        try c.encode(baslikTr, forKey: .baslikTr)
        try c.encode(kareler, forKey: .kareler)
        try c.encode(kelimeler, forKey: .kelimeler)
        try c.encode(pencere, forKey: .pencere)
        try c.encodeIfPresent(altyaziCozumu, forKey: .altyaziCozumu)
        try c.encodeIfPresent(okundu, forKey: .okundu)
        try c.encode(cizilemeyenler.sorted(), forKey: .cizilemeyenler)
    }
}

/// Geçmiş bir hikâyenin izi: yalnız günü ve kelimeleri (K2'nin "önceki hikâyede kullanılmamış" kuralı).
public struct HikayeIzi: Codable, Equatable, Sendable {
    public var gun: String
    public var kelimeler: [KelimeAnahtari]

    public init(gun: String, kelimeler: [KelimeAnahtari]) {
        self.gun = gun; self.kelimeler = kelimeler
    }
}

/// `hikaye.json`: `{"surum":1,"gecerli":Hikaye?,"gecmis":[HikayeIzi]}` (K4).
public struct HikayeDosyasi: Codable, Equatable, Sendable {
    public static let surum = 1

    public var surum: Int
    /// Diskte duran tek hikâye: bekleyen ya da son okunan.
    public var gecerli: Hikaye?
    /// Eskiden yeniye, en çok `HikayeKurali.enCokIz`.
    public var gecmis: [HikayeIzi]

    public init(gecerli: Hikaye? = nil, gecmis: [HikayeIzi] = []) {
        self.surum = Self.surum
        self.gecerli = gecerli
        self.gecmis = gecmis
    }

    private enum CodingKeys: String, CodingKey { case surum, gecerli, gecmis }

    /// Eksik alan varsayılanla gelir; var ama türü yanlış alan hata atar (dosya kenara alınır).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        surum = try c.decodeIfPresent(Int.self, forKey: .surum) ?? Self.surum
        gecerli = try c.decodeIfPresent(Hikaye.self, forKey: .gecerli)
        gecmis = try c.decodeIfPresent([HikayeIzi].self, forKey: .gecmis) ?? []
    }

    /// Önceki hikâyelerin kelimeleri: geçerlinin ve son izin.
    public var oncekiKelimeler: Set<KelimeAnahtari> {
        Set((gecerli?.kelimeler ?? []) + (gecmis.last?.kelimeler ?? []))
    }
}

/// Hikâyenin sabitleri (K1–K4).
public enum HikayeKurali {
    public static let kareSayisi = 4
    public static let enAzKelime = 4
    public static let enCokKelime = 10
    /// Önce bakılan pencere (gün).
    public static let yakinGun = 7
    /// Yakın pencerede `enAzKelime`'den az aday varsa bakılan pencere (gün).
    public static let genisGun = 30
    public static let gundeEnCokDeneme = 3
    /// Başarısız denemeden sonra beklenen süre (sn); bağlantı dönüşü atlar.
    public static let denemeAraligi: TimeInterval = 900
    /// `HikayeDosyasi.gecmis`'teki en çok iz.
    public static let enCokIz = 14

    /// Kelime çizimlerine ayrılan günlük pay (K3): kareler buna dokunmaz.
    public static func kelimeRezervi(gunlukSinir: Int) -> Int { max(2, gunlukSinir / 6) }
}

/// Hikâyenin kare klasörü, veri köküne göreli.
public func hikayeKlasoru(_ id: UUID) -> String { "hikayeler/\(id.uuidString)" }

/// Bir karenin SVG yolu, veri köküne göreli (`no` 1…4).
public func hikayeKaresiYolu(hikaye: UUID, no: Int) -> String { "\(hikayeKlasoru(hikaye))/kare-\(no).svg" }
