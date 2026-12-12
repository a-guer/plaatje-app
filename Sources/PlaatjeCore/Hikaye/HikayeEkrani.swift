import Foundation

// Hikâye ekranının bütün kararları ve metinleri (R2-16, R3-25): görünüm yalnız bunları çizer.
// Türkçe varsayılan olarak görünmez; sahne tarifi hiç gösterilmez. Kaçırılan hikâye için sayı ya da
// "kaçırdın" metni yoktur.

/// Hikâye yokken gösterilen sakin durum.
public enum HikayeBos: Equatable, Sendable {
    case kapali, ayarYok, azKelime, gecikti, hakYok
}

public struct BosMetni: Equatable, Sendable {
    /// SF Symbol.
    public let simge: String
    public let baslik: String
    public let aciklama: String
    /// "Oku'ya git" düğmesi görünür mü.
    public let okumayaGit: Bool
    /// "Ayarları aç" düğmesi görünür mü (yalnız bağlantı eksikken).
    public let ayarlariAc: Bool

    public init(simge: String, baslik: String, aciklama: String, okumayaGit: Bool, ayarlariAc: Bool = false) {
        self.simge = simge; self.baslik = baslik; self.aciklama = aciklama; self.okumayaGit = okumayaGit
        self.ayarlariAc = ayarlariAc
    }
}

public func hikayeBosMetni(_ b: HikayeBos) -> BosMetni {
    switch b {
    case .kapali:
        BosMetni(simge: "externaldrive.badge.exclamationmark", baslik: "Hikâyeler şu an açılamıyor",
                 aciklama: "Hikâye dosyası okunamadı; dosyaya dokunmadım. Uygulama yeniden açılınca yine denerim.",
                 okumayaGit: false)
    case .ayarYok:
        BosMetni(simge: "gearshape", baslik: "Hikâye için bağlantı gerekiyor",
                 aciklama: "Ayarlar'dan sunucu adresini ve anahtarı girince Ayşe'nin hikâyeleri başlar.",
                 okumayaGit: false, ayarlariAc: true)
    case .azKelime:
        BosMetni(simge: "book.pages", baslik: "Ayşe seni bekliyor",
                 aciklama: "Birkaç kelimenin kartını açınca Ayşe'nin ilk hikâyesi gelir.", okumayaGit: true)
    case .gecikti:
        BosMetni(simge: "wifi.slash", baslik: "Ayşe'nin hikâyesi biraz gecikecek",
                 aciklama: "Bağlantı gelince yazarım.", okumayaGit: false)
    case .hakYok:
        BosMetni(simge: "moon.zzz", baslik: "Bugünün çizimleri kelimelerine ayrıldı",
                 aciklama: "Ayşe'nin hikâyesi yarın gelir.", okumayaGit: false)
    }
}

/// Hikâye bölümünde ne görünür.
public enum HikayeEkrani: Equatable, Sendable {
    case hikaye(Hikaye)
    case hazirlaniyor
    case bos(HikayeBos)
}

/// Sırasıyla: geçerli hikâye; hazırlanıyor (sürüyor ya da başlamak üzere); bekleme nedeninin boş durumu.
/// `bekleyenVar` ve `bugunOkundu` geçerli hikâye varken doğar, burada yalnız güvenlik için `azKelime`'dir.
public func hikayeEkrani(dosya: HikayeDosyasi, hazirlaniyor: Bool, karar: HikayeKarari) -> HikayeEkrani {
    if let h = dosya.gecerli { return .hikaye(h) }
    switch karar {
    case .baslat:
        return .hazirlaniyor
    case .bekle(let neden):
        if hazirlaniyor { return .hazirlaniyor }
        switch neden {
        case .yuklenmedi: return .bos(.kapali)
        case .ayarYok: return .bos(.ayarYok)
        case .yakinZamandaDenendi: return .bos(.gecikti)
        case .cizimHakkiAz: return .bos(.hakYok)
        case .azKelime, .bekleyenVar, .bugunOkundu: return .bos(.azKelime)
        }
    }
}

/// Hikâye ekranının sabit metinleri (tuvalden, birebir).
public enum HikayeMetni {
    public static let hazirlaniyorBaslik = "Ayşe'nin bugünkü hikâyesi yazılıyor"
    public static let hazirlaniyorAciklama = "Kareler sonra tek tek çizilir."
    public static let kenarBaslik = "Bu hikâye senin kelimelerinle"
    public static let bittiDugmesi = "Bitti, köye bak"
    public static let yarinNotu = "Yarın yeni bir hikâye gelir. Kaçırırsan biri bekler, birikmez."
    public static let turkceGoster = "Türkçesini göster"
    public static let ayarlariAc = "Ayarları aç"
    public static let turkceGizle = "Türkçesini gizle"
    /// Kenar çubuğundaki noktanın VoiceOver etiketi.
    public static let kenarErisim = "Hikâye, yeni hikâye hazır"
    public static let siradaMetni = "Sırada"
    public static let ciziliyorMetni = "Çiziliyor"
    /// "Ayşe seni bekliyor" boş durumunun düğmesi (`BosMetni.okumayaGit`).
    public static let okumayaGit = "Okumaya git"
    /// Hazırlanıyor durumunun SF Symbol'ü (altında kalem çizgisi).
    public static let hazirlaniyorSimge = "pencil.and.scribble"
}

/// Görünüm ne zaman çizilir (Görev 5): "Hikâyeler şu an açılamıyor" (`.kapali`) yalnız görünümün ilk denetimi
/// bittikten sonra görünür. Denetimden önce karar henüz "yüklenmedi"dir ve açık defter bir an kapalı gibi
/// görünürdü. Öbür her durum (hikâye, hazırlanıyor, öbür boş durumlar) hemen görünür; denetim Sonnet'i
/// beklese de "hazırlanıyor" gizlenmez.
public func hikayeEkraniGosterilir(_ e: HikayeEkrani, ilkDenetimBitti: Bool) -> Bool {
    e != .bos(.kapali) || ilkDenetimBitti
}

/// Hikâye ekranının yerleşimi (tuval, R4-29). `icerikGenisligi` kenar çubuğunun sağındaki içerik alanıdır, iç boşluk
/// (iki yanda 28) dahil. ≥ 1000 pt ise kareler ve kelime kartı yan yana: ızgara en çok 700, kart en az 260 ve kalan
/// genişlik (1280 pencerede ızgara 684, kart 260; 1440'ta 700 ve 404). Değilse kart ızgaranın altında, ikisi de en
/// çok 700 ve iç genişlik.
public struct HikayeDuzeni: Equatable, Sendable {
    public static let esik = 1000.0
    public static let yanPay = 28.0
    public static let izgaraEnFazla = 700.0
    public static let kartEnAz = 260.0
    /// Izgara ile kart arası (tuvaldeki `gap: 24px`).
    public static let ara = 24.0

    public let yanYana: Bool
    public let izgara: Double
    public let kart: Double

    public init(yanYana: Bool, izgara: Double, kart: Double) {
        self.yanYana = yanYana; self.izgara = izgara; self.kart = kart
    }

    public init(icerikGenisligi: Double) {
        let ic = max(0, icerikGenisligi - 2 * Self.yanPay)
        if icerikGenisligi >= Self.esik {
            let izgara = min(Self.izgaraEnFazla, ic - Self.ara - Self.kartEnAz)
            self.init(yanYana: true, izgara: izgara, kart: ic - Self.ara - izgara)
        } else {
            let w = min(Self.izgaraEnFazla, ic)
            self.init(yanYana: false, izgara: w, kart: w)
        }
    }
}

/// Ekran görüntüsü günlüğündeki durum adı (R4-6): `hikaye`, `hazirlaniyor`, `bos(<neden>)`.
public func hikayeEkranAdi(_ e: HikayeEkrani) -> String {
    switch e {
    case .hikaye: return "hikaye"
    case .hazirlaniyor: return "hazirlaniyor"
    case .bos(let b):
        let neden: String
        switch b {
        case .kapali: neden = "kapali"
        case .ayarYok: neden = "ayarYok"
        case .azKelime: neden = "azKelime"
        case .gecikti: neden = "gecikti"
        case .hakYok: neden = "hakYok"
        }
        return "bos(\(neden))"
    }
}

/// Karenin VoiceOver etiketi: kare ve altyazısı tek öğedir. Varsayılan olarak yalnız Hollandaca; Türkçe yalnız
/// "Türkçesini göster" açıkken eklenir. Sahne tarifi hiç okunmaz.
public func kareErisimEtiketi(no: Int, kare: HikayeKaresi, turkce: Bool) -> String {
    let nl = "Kare \(no). \(kare.nl)"
    return turkce ? "\(nl) Türkçesi: \(kare.tr)" : nl
}

/// Başlığın üstündeki satır: bugünün hikâyesi "Günün hikâyesi · 9 Aralık", bekleyen eski hikâye
/// "Ayşe'nin hikâyesi · 7 Aralık" (sayı ya da "kaçırdın" yok). Tarih `olusturma`'dan, Türkçe.
public func hikayeUstSatiri(_ h: Hikaye, bugun: String, takvim: Calendar) -> String {
    let bicim = DateFormatter()
    bicim.locale = Locale(identifier: "tr_TR")
    bicim.calendar = takvim
    bicim.timeZone = takvim.timeZone
    bicim.setLocalizedDateFormatFromTemplate("dMMMM")
    let tarih = bicim.string(from: h.olusturma)
    return h.gun == bugun ? "Günün hikâyesi · \(tarih)" : "Ayşe'nin hikâyesi · \(tarih)"
}

/// Kenar sütunundaki kelime listesinin açıklaması.
public func hikayeKelimeMetni(sayi: Int, pencere: Int) -> String {
    let ne = pencere <= HikayeKurali.yakinGun ? "Son bir haftada" : "Son günlerde"
    return "\(ne) tanıştığın \(sayi) kelime. Hepsini zaten resimlerinden tanıyorsun."
}

// MARK: Kareler

/// Bir karenin alanında ne görünür. Notlar kelime kartınınkiyle aynıdır (R4-15).
public enum KareHali: Equatable, Sendable {
    /// Göreli SVG yolu.
    case resim(String)
    case sirada
    case ciziliyor
    case not(KartNotu)
}

public func kareHali(_ d: CizimDurumu) -> KareHali {
    switch d {
    case .hazir(let yol): .resim(yol)
    case .yok, .sirada: .sirada
    case .ciziliyor: .ciziliyor
    case .yarin: .not(.yarin)
    case .baglantiYok: .not(.baglantiYok)
    case .yogun: .not(.yogun)
    case .anahtarHatali: .not(.anahtarHatali)
    case .ayarHatali: .not(.ayarHatali)
    case .cizilemedi: .not(.cizilemedi)
    }
}

/// Hikâye "okundu" sayılabilir mi (K7): dört karenin her biri çizilmiş ya da çizilemedi.
public func kareOkunabilir(_ durumlar: [CizimDurumu]) -> Bool {
    durumlar.count == HikayeKurali.kareSayisi && durumlar.allSatisfy {
        switch $0 {
        case .hazir, .cizilemedi: true
        default: false
        }
    }
}

/// Kenar çubuğundaki nokta: hikâye hazır ve okunmamış. "Hazır", `kareOkunabilir` ile aynı kuraldır (K7,
/// R4-33): dört karenin her biri diskte ya da çizilemedi (`cizilemeyenler`). Yoksa tek bozuk kare noktayı
/// hiç yakmaz, hikâye okunmamış kalır ve K1 kural 2 sonraki hikâyeleri de durdurur.
public func hikayeBekliyor(dosya: HikayeDosyasi, hazirKareler: Set<Int>) -> Bool {
    guard let g = dosya.gecerli, g.okundu == nil else { return false }
    return Set(1...HikayeKurali.kareSayisi).isSubset(of: hazirKareler.union(g.cizilemeyenler))
}

// MARK: Altyazı

extension ResimDestegi {
    /// Altyazıdaki kelime resminin tek boyu (K6): 18 pt altyazıda 28 pt.
    public static let hikaye = ResimDestegi(boyut: 36, saydamlik: 1)
}

/// Altyazıda bilinen kelime resim taşımaz; diğerleri hep aynı boyda.
public func hikayeDestegi(_ d: OgrenmeDurumu?) -> ResimDestegi? {
    d == .bilinen ? nil : .hikaye
}

/// Dört altyazı, aralarında boş satırla: Haiku'ya giden, seslendirilen ve parçalanan tek metin.
public func altyaziMetni(_ h: Hikaye) -> String {
    h.kareler.map(\.nl).joined(separator: "\n\n")
}

private let kareAyiricisi = "\n\n"

/// `altyaziMetni`'nin okuma parçaları, karelere bölünmüş; her zaman `kareSayisi` grup.
/// Kimlikler belirteç sırasıdır (`dinleme.okunan` ile aynı). Kareler arasındaki ayırıcı belirteç bölünür:
/// `"\n\n"` öncesi önceki kareye, sonrası (boş değilse) sonrakine girer; iki parça da aynı kimliği taşır.
public func altyaziParcalari(_ h: Hikaye, kelimeler: [KelimeAnahtari: KelimeKaydi],
                             destek: (KelimeKaydi) -> ResimDestegi?) -> [[OkumaParcasi]] {
    let parcalar = resimliMetin(belirtecler: belirtecle(altyaziMetni(h)), cozum: h.altyaziCozumu,
                                kelimeler: kelimeler, destek: destek)
    let son = HikayeKurali.kareSayisi - 1
    var gruplar = Array(repeating: [OkumaParcasi](), count: HikayeKurali.kareSayisi)
    var kare = 0
    for p in parcalar {
        guard !p.kelimeMi, p.metin.contains(kareAyiricisi) else {
            gruplar[kare].append(p)
            continue
        }
        let bolumler = p.metin.components(separatedBy: kareAyiricisi)
        for (i, b) in bolumler.enumerated() {
            if i > 0 { kare = min(kare + 1, son) }
            if !b.isEmpty { gruplar[kare].append(OkumaParcasi(id: p.id, metin: b, kelimeMi: false)) }
        }
    }
    return gruplar
}

/// Belirteç sırasının düştüğü kare, 1…`kareSayisi`; aralık dışıysa `nil`. Ayırıcı belirteç önceki
/// kareye sayılır (Dinle'de okunan karenin halkası).
public func altyaziKaresi(_ h: Hikaye, belirtec: Int) -> Int? {
    let belirtecler = belirtecle(altyaziMetni(h))
    guard belirtecler.indices.contains(belirtec) else { return nil }
    let ayiricilar = belirtecler[..<belirtec].reduce(0) { toplam, b in
        b.kelimeMi ? toplam : toplam + b.metin.components(separatedBy: kareAyiricisi).count - 1
    }
    return min(ayiricilar, HikayeKurali.kareSayisi - 1) + 1
}
