import Foundation

/// Yedekteki tek dosya: veri kökünden `/` ayraçlı göreli yol, bayt sayısı, FNV-1a 64 özeti
/// (16 onaltılık hane) ve verinin kendisi (JSON'da base64) (K2).
public struct YedekDosyasi: Codable, Equatable, Sendable {
    public var yol: String
    public var boyut: Int
    public var ozet: String
    public var veri: Data

    /// Boyutu ve özeti veriden hesaplar.
    public init(yol: String, veri: Data) {
        self.yol = yol
        self.boyut = veri.count
        self.ozet = ozetMetni(kararliOzet(veri))
        self.veri = veri
    }
}

/// Yedeğe giren gizli olmayan ayarlar (R3-26). Bağlantı anahtarı için alan **yoktur**.
/// `nil` alan JSON'a yazılmaz; geri yüklemede `nil`, o ayarın silinmesi demektir.
public struct YedekAyarlari: Codable, Equatable, Sendable {
    public var adres: String?
    public var eszamanli: Int?
    public var gunlukSinir: Int?
    public var taramaDurumu: TaramaDurumu?
    public var okumaYaziBoyutu: Double?
    public var sesKimligi: String?
    public var konusmaHizi: KonusmaHizi?

    public init(adres: String? = nil, eszamanli: Int? = nil, gunlukSinir: Int? = nil,
                taramaDurumu: TaramaDurumu? = nil, okumaYaziBoyutu: Double? = nil,
                sesKimligi: String? = nil, konusmaHizi: KonusmaHizi? = nil) {
        self.adres = adres; self.eszamanli = eszamanli; self.gunlukSinir = gunlukSinir
        self.taramaDurumu = taramaDurumu; self.okumaYaziBoyutu = okumaYaziBoyutu
        self.sesKimligi = sesKimligi; self.konusmaHizi = konusmaHizi
    }
}

/// Bir `.plaatje` dosyasının içeriği (K2).
public struct Yedek: Codable, Equatable, Sendable {
    public var bicim: String
    public var surum: Int
    public var uygulamaSurumu: String
    public var tarih: Date
    public var ayarlar: YedekAyarlari
    public var dosyalar: [YedekDosyasi]

    public init(bicim: String, surum: Int, uygulamaSurumu: String, tarih: Date,
                ayarlar: YedekAyarlari, dosyalar: [YedekDosyasi]) {
        self.bicim = bicim; self.surum = surum; self.uygulamaSurumu = uygulamaSurumu
        self.tarih = tarih; self.ayarlar = ayarlar; self.dosyalar = dosyalar
    }
}

public enum YedekHatasi: Error, Equatable, Sendable {
    case bozuk, yeniSurum(Int), guvensizYol(String), ozetTutmuyor(String), cokBuyuk, yazilamadi, okunamadi
    /// Açılış takasında hazırlık klasörü işaretin özetini tutmuyor (eksik ya da değişmiş): neden disk
    /// değil, hazırlıktır (N5).
    case hazirlikTutmuyor
    /// Kökün yanında, hiçbir geri yükleme işaretinin göstermediği `<kök>-eski` ya da `<kök>-geri-yukleme`
    /// klasörü var (kullanıcının elle aldığı kopya olabilir): silinmez, yükleme başlamaz (I2). Klasörün adı.
    case klasorAdiDolu(String)
}

/// Yedek hatalarının sakin notu.
public func yedekNotu(_ h: YedekHatasi) -> String {
    switch h {
    case .bozuk: "Bu dosya bir Plaatje yedeği değil ya da bozulmuş."
    case .yeniSurum: "Bu yedek Plaatje'nin daha yeni bir sürümüyle alınmış. Önce Plaatje'yi güncelle."
    case .guvensizYol, .ozetTutmuyor: "Yedek dosyası bozulmuş; içindeki bir dosya tutmuyor."
    case .cokBuyuk: "Yedek 512 MB'tan büyük; bu kadar büyük yedek desteklenmiyor."
    case .yazilamadi: "Yedek yazılamadı. Diskte yer olduğundan emin ol."
    case .okunamadi: "Dosya okunamadı."
    case .hazirlikTutmuyor: "Hazırlanan kopya eksik ya da değişmiş. Yedeği yeniden seçip yükleyebilirsin."
    case .klasorAdiDolu(let ad):
        "Veri klasörünün yanında \"\(ad)\" adlı bir klasör var. Plaatje onu silmez; adını değiştirip yeniden dene."
    }
}

public enum YedekBicimi {
    public static let bicimAdi = "plaatje-yedek"
    public static let surum = 1
    public static let uzanti = "plaatje"
    /// Yedek dosyasının üst sınırı (R3-19).
    public static let enBuyukBayt = 512 * 1024 * 1024

    /// Yalnız biçim ve sürüm: bütün dosya çözülmeden önce okunur (R3-19).
    private struct Baslik: Decodable {
        var bicim: String
        var surum: Int
    }

    /// `.iso8601` tarih, `.sortedKeys` (Depo'nun JSON biçimi).
    static func kodlayici() -> JSONEncoder { Depo.kodlayici() }
    static func cozucu() -> JSONDecoder { Depo.cozucu() }

    public static func kodla(_ y: Yedek) throws(YedekHatasi) -> Data { try kodla(y, sinir: enBuyukBayt) }

    static func kodla(_ y: Yedek, sinir: Int) throws(YedekHatasi) -> Data {
        let veri: Data
        do { veri = try kodlayici().encode(y) } catch { throw .yazilamadi }
        guard veri.count <= sinir else { throw .cokBuyuk }
        return veri
    }

    public static func coz(_ veri: Data) throws(YedekHatasi) -> Yedek { try coz(veri, sinir: enBuyukBayt) }

    static func coz(_ veri: Data, sinir: Int) throws(YedekHatasi) -> Yedek {
        // 1. Boyut.
        guard veri.count <= sinir else { throw .cokBuyuk }
        // 2. Başlık.
        guard let baslik = try? cozucu().decode(Baslik.self, from: veri), baslik.bicim == bicimAdi
        else { throw .bozuk }
        // 3. Sürüm: daha yeni yedek hiç çözülmez (yapısı değişmiş olabilir).
        if baslik.surum > surum { throw .yeniSurum(baslik.surum) }
        guard baslik.surum >= 1 else { throw .bozuk }
        // 4. Bütün dosya.
        guard let y = try? cozucu().decode(Yedek.self, from: veri) else { throw .bozuk }
        // 5–7.
        try dogrula(y.dosyalar)
        return y
    }

    /// Yol güvenliği, boyut/özet ve yinelenen yol denetimi (`coz`'un 5–7. adımları); `hazirla` da
    /// diske yazmadan önce aynı denetimi yapar.
    static func dogrula(_ dosyalar: [YedekDosyasi]) throws(YedekHatasi) {
        for d in dosyalar where !guvenliYol(d.yol) { throw .guvensizYol(d.yol) }
        for d in dosyalar where d.boyut != d.veri.count || d.ozet != ozetMetni(kararliOzet(d.veri)) {
            throw .ozetTutmuyor(d.yol)
        }
        // macOS'un dosya sistemi büyük/küçük harfe ve Unicode biçimine duyarsızdır: orada aynı dosyaya
        // düşecek iki yol da yinelenmiş sayılır. Bir dosyanın yolu başka bir dosyanın klasörüyse
        // (`a` ve `a/b`) ikisi birden yazılamaz.
        func katla(_ s: String) -> String { s.precomposedStringWithCanonicalMapping.lowercased() }
        var dosyaYollari = Set<String>(), klasorYollari = Set<String>()
        for d in dosyalar {
            let yol = katla(d.yol)
            guard dosyaYollari.insert(yol).inserted else { throw .bozuk }
            var bilesenler = yol.split(separator: "/", omittingEmptySubsequences: false).dropLast()
            while !bilesenler.isEmpty {
                klasorYollari.insert(bilesenler.joined(separator: "/"))
                bilesenler = bilesenler.dropLast()
            }
        }
        guard dosyaYollari.isDisjoint(with: klasorYollari) else { throw .bozuk }
    }

    /// Kökün altında kalan, gizli bileşensiz göreli yol.
    public static func guvenliYol(_ s: String) -> Bool {
        guard !s.isEmpty, !s.hasPrefix("/"), !s.contains("\\"), !s.contains("\u{0}") else { return false }
        return s.split(separator: "/", omittingEmptySubsequences: false).allSatisfy { b in
            !b.isEmpty && b != "." && b != ".." && !b.hasPrefix(".")
        }
    }
}

/// Geri yükleme onayında gösterilen özet.
public struct YedekOzeti: Equatable, Sendable {
    public var tarih: Date
    /// `metinler/*.json` sayısı.
    public var metin: Int
    /// `kelimeler.json` dizisinin öğe sayısı; okunamazsa 0.
    public var kelime: Int
    /// `resimler/*.svg` sayısı.
    public var resim: Int
    /// Dosyaların toplam bayt sayısı.
    public var bayt: Int

    public init(_ y: Yedek) {
        func sayi(_ klasor: String, _ uzanti: String) -> Int {
            y.dosyalar.filter { d in
                d.yol.hasPrefix(klasor + "/") && d.yol.hasSuffix(uzanti)
                    && !d.yol.dropFirst(klasor.count + 1).contains("/")
            }.count
        }
        tarih = y.tarih
        metin = sayi("metinler", ".json")
        resim = sayi("resimler", ".svg")
        let kelimeler = y.dosyalar.first { $0.yol == "kelimeler.json" }.map(\.veri)
        kelime = kelimeler.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [Any] }?.count ?? 0
        bayt = y.dosyalar.reduce(0) { $0 + $1.boyut }
    }
}

private let kisaAylar = ["Oca", "Şub", "Mar", "Nis", "May", "Haz", "Tem", "Ağu", "Eyl", "Eki", "Kas", "Ara"]

/// `"9 Ara 2026 tarihli yedek · 7 metin · 412 kelime · 389 resim"`: sayılar binlik noktalı; sayıya
/// ek gerektirmeyen biçim.
public func yedekOzetiMetni(_ o: YedekOzeti, takvim: Calendar) -> String {
    let g = takvim.dateComponents([.year, .month, .day], from: o.tarih)
    let ay = kisaAylar[max(0, min(11, (g.month ?? 1) - 1))]
    return "\(g.day ?? 1) \(ay) \(g.year ?? 0) tarihli yedek · \(binlik(o.metin)) metin · "
        + "\(binlik(o.kelime)) kelime · \(binlik(o.resim)) resim"
}
