#if os(macOS)
import Foundation
import PlaatjeCore

// Kelime kartının saf mantığı (KartMantigiTests). Görünüm yalnız buradaki kararları çizer: resim
// alanının hâli ve sakin Türkçe metinleri, yaka satırı, Lego tuğlaları, aile çiplerinin simgesi,
// "Daha fazla" başlığı, aha satırındaki vurgular ve kart hataları.

/// Bir notun yanındaki tek eylem.
enum KartEylemi: Equatable, Sendable {
    case ayarlariAc, yenidenDene

    var metin: String {
        switch self {
        case .ayarlariAc: "Ayarlar'ı aç"
        case .yenidenDene: "Yeniden dene"
        }
    }
}

/// Resim çizilemediğinde resim alanındaki sakin not (tasarım belgesindeki tablo).
enum KartNotu: Equatable, Sendable {
    case baglantiYok, anahtarHatali, yarin, cizilemedi

    var metin: String {
        switch self {
        case .baglantiYok: "Bağlantı yok, gelince çizerim"
        case .anahtarHatali: "Ayarlar'daki anahtarı kontrol et"
        case .yarin: "Bugünlük çizim hakkı doldu, yarın çizerim"
        case .cizilemedi: "Bu sefer çizemedim"
        }
    }

    /// SF Symbol.
    var simge: String {
        switch self {
        case .baglantiYok: "wifi.slash"
        case .anahtarHatali: "key"
        case .yarin: "moon.zzz"
        case .cizilemedi: "scribble"
        }
    }

    var eylem: KartEylemi? {
        switch self {
        case .anahtarHatali: .ayarlariAc
        case .cizilemedi: .yenidenDene
        case .baglantiYok, .yarin: nil
        }
    }
}

/// Kartın 280 pt resim alanında ne görünür.
enum KartResmi: Equatable, Sendable {
    /// Kart içeriği gelmedi: iskelet daire.
    case iskelet
    /// Sırada ya da çiziliyor: kâğıt dairede nefes alan kalem çizgisi.
    case ciziliyor
    /// Resim (göreli yol); yeni çizim başarısızsa eski resim kalır ve not yanında durur.
    case resim(String, not: KartNotu?)
    /// Resim yok ve çizilemedi: dairede sakin not.
    case not(KartNotu)
    /// Çizilmeyen sözcük (işlev sözcüğü, özel ad) ya da kart hatası: sessiz boş daire.
    case resimsiz
}

/// Lego tuğlası: bir biçimbirim, simgesi ve pastel tonu.
struct Tugla: Equatable, Identifiable, Sendable {
    let id: Int
    let anahtar: String
    let metin: String
    let anlam: String
    /// Parça simgesinin göreli yolu (`parcalar/<güvenli ad>.svg`).
    let simge: String
    /// `0..<KartMantigi.tonSayisi`: Tema'daki pastel zeminlerden biri.
    let ton: Int
}

/// Aha satırının bir parçası: tırnak içindeki kısım vurgulanır (tuvaldeki kalın "hastalar evi").
struct AhaParcasi: Equatable, Sendable {
    let metin: String
    let vurgu: Bool
}

/// Kart içeriği alınamadığında gösterilen sakin dil; uyarı penceresi açılmaz.
enum KartHatasi: Equatable, Sendable {
    case ayarYok, anahtar, baglanti, yogun, genel

    init(_ h: YZHatasi) {
        switch h {
        case .ayarYok: self = .ayarYok
        case .yetkisiz: self = .anahtar
        case .baglantiYok: self = .baglanti
        case .kotaDoldu: self = .yogun
        case .sunucu, .kesildi, .reddedildi, .bicim: self = .genel
        }
    }

    /// Anlam satırının yerinde duran kısa başlık.
    var baslik: String {
        switch self {
        case .ayarYok: "Bağlantı henüz kurulmadı"
        case .anahtar: "Anahtar kabul edilmedi"
        case .baglanti: "Şu an bağlantı yok"
        case .yogun: "Sunucu şu an yoğun"
        case .genel: "Bu sefer anlamı getiremedim"
        }
    }

    /// Aha satırının yerinde duran açıklama.
    var metin: String {
        switch self {
        case .ayarYok: "Anlamı ve resmi getirmek için Ayarlar'dan bağlantıyı kur"
        case .anahtar: "Ayarlar'daki anahtarı kontrol et"
        case .baglanti: "Bağlantı gelince yeniden dene, kelime burada bekler"
        case .yogun: "Biraz sonra yeniden dene"
        case .genel: "Bir daha denersen büyük ihtimalle gelir"
        }
    }

    var simge: String {
        switch self {
        case .ayarYok: "paintbrush.pointed"
        case .anahtar: "key"
        case .baglanti: "wifi.slash"
        case .yogun: "hourglass"
        case .genel: "exclamationmark.circle"
        }
    }

    var eylem: KartEylemi {
        switch self {
        case .ayarYok, .anahtar: .ayarlariAc
        case .baglanti, .yogun, .genel: .yenidenDene
        }
    }
}

/// Kartın ölçüleri. `normal` tuvaldeki değerlerdir (280 pt resim, 64 pt parça simgesi, Fraunces 58);
/// `sikisik` aynı düzeni orantılı küçültür. Hangisinin sığdığına `ViewThatFits` karar verir.
struct KartOlcu: Equatable, Sendable {
    /// En çok genişlik (tuval).
    static let enGenis: CGFloat = 900
    /// Bu genişliğin altında resim ve yazı alt alta durur (tuvaldeki flex-wrap).
    static let darGenislik: CGFloat = 720
    /// Düğme satırının yüksekliği (sistem `.extraLarge` kapsül).
    static let dugmeYuksekligi: CGFloat = 44
    /// Tuğla çıkıntılarının yüksekliği.
    static let cikinti: CGFloat = 7
    /// Kartın üstünde ve altında en az bırakılan pay.
    static let disPay: CGFloat = 16

    var icPay: CGFloat
    var resim: CGFloat
    var halka: CGFloat
    var bolumAraligi: CGFloat
    var ustAralik: CGFloat
    var baslik: CGFloat
    var artikel: CGFloat
    var anlam: CGFloat
    var aha: CGFloat
    var ahaSatirAraligi: CGFloat
    var panelUst: CGFloat
    var panelAlt: CGFloat
    var panelYatay: CGFloat
    var panelAraligi: CGFloat
    var tuglaGenisligi: CGFloat
    var tuglaUst: CGFloat
    var tuglaAlt: CGFloat
    var tuglaAraligi: CGFloat
    var parcaSimgesi: CGFloat
    var tuglaMetin: CGFloat
    var isaret: CGFloat
    var sonuc: CGFloat
    var cipYuksekligi: CGFloat
    var cipUstPay: CGFloat

    var resimAlani: CGFloat { resim + 2 * halka }

    static let normal = KartOlcu(
        icPay: 32, resim: 280, halka: 6, bolumAraligi: 26, ustAralik: 32,
        baslik: 58, artikel: 30, anlam: 22, aha: 19, ahaSatirAraligi: 7,
        panelUst: 22, panelAlt: 20, panelYatay: 24, panelAraligi: 18,
        tuglaGenisligi: 140, tuglaUst: 14, tuglaAlt: 12, tuglaAraligi: 6, parcaSimgesi: 64, tuglaMetin: 21,
        isaret: 36, sonuc: 30, cipYuksekligi: 40, cipUstPay: 14)

    static let sikisik = KartOlcu(
        icPay: 24, resim: 216, halka: 6, bolumAraligi: 18, ustAralik: 28,
        baslik: 48, artikel: 26, anlam: 20, aha: 17, ahaSatirAraligi: 5,
        panelUst: 16, panelAlt: 14, panelYatay: 20, panelAraligi: 12,
        tuglaGenisligi: 128, tuglaUst: 10, tuglaAlt: 10, tuglaAraligi: 4, parcaSimgesi: 52, tuglaMetin: 19,
        isaret: 30, sonuc: 26, cipYuksekligi: 36, cipUstPay: 12)

    /// Kartın açılıştaki üst kenarı: ilk ölçülen yükseklikle ortalanır, en az `disPay`.
    static func ustKonum(alan: CGFloat, kart: CGFloat) -> CGFloat {
        max(disPay, ((alan - kart) / 2).rounded())
    }

    /// Kart, üstü `disPay`'de duran (alan − 2·disPay) yüksek kutunun içinde üste hizalanır; sabit üst
    /// kenara (`ust`) varmak için gereken dikey kaydırma. Henüz ölçülmediyse (nil) kart ortada, 0.
    static func ustKaydirmasi(ust: CGFloat?) -> CGFloat {
        guard let ust else { return 0 }
        return ust - disPay
    }

    /// İçerik değişince üst kenar yerinde kalır, kart aşağı uzar; yalnız alt kenar alanı aşacaksa
    /// gerektiği kadar yukarı çıkar. Kart kısalınca üst kenar inmez.
    static func ustKonum(onceki: CGFloat, alan: CGFloat, kart: CGFloat) -> CGFloat {
        max(disPay, min(onceki, alan - disPay - kart))
    }
}

enum KartMantigi {
    static let ciziliyorMetni = "Çiziliyor, yarım dakika kadar"
    /// Tuğla tonlarının sayısı (Tema.Renk.kapak'taki altı pastel).
    static let tonSayisi = 6

    /// İşlev sözcükleri ve özel adlar resim almaz (`KelimeServisi.ac` onlar için çizim istemez).
    static func cizilir(_ tur: SozcukTuru?) -> Bool {
        tur != .islev && tur != .ozelAd
    }

    /// Kelimenin çizim işinin durumu ve diskteki son çizimden resim alanının hâli.
    static func resim(kart: KartIcerigi?, tur: SozcukTuru?, durum: CizimDurumu, guncel: String?,
                      kartHatasi: Bool = false) -> KartResmi {
        switch durum {
        case .hazir(let yol):
            return .resim(yol, not: nil)
        case .sirada, .ciziliyor:
            return .ciziliyor
        case .baglantiYok, .anahtarHatali, .yarin, .cizilemedi:
            let not = notu(durum)!
            if let guncel { return .resim(guncel, not: not) }
            return .not(not)
        case .yok:
            if let guncel { return .resim(guncel, not: nil) }
            guard let _ = kart else { return kartHatasi ? .resimsiz : .iskelet }
            // Kart geldi, kelimenin çizimi sıraya giriyor (durum birazdan gelir).
            return cizilir(tur) ? .ciziliyor : .resimsiz
        }
    }

    private static func notu(_ durum: CizimDurumu) -> KartNotu? {
        switch durum {
        case .baglantiYok: .baglantiYok
        case .anahtarHatali: .anahtarHatali
        case .yarin: .yarin
        case .cizilemedi: .cizilemedi
        default: nil
        }
    }

    /// "Resmi yeniden çiz" görünür mü (kart var, sözcük çizilir).
    static func yenidenCizGorunur(kart: KartIcerigi?, tur: SozcukTuru?) -> Bool {
        kart != nil && cizilir(tur)
    }

    /// "Resmi yeniden çiz" basılabilir mi: çizim sürerken (sırada / çiziliyor) kapalı.
    static func yenidenCizilebilir(kart: KartIcerigi?, tur: SozcukTuru?, durum: CizimDurumu) -> Bool {
        guard yenidenCizGorunur(kart: kart, tur: tur) else { return false }
        switch durum {
        case .sirada, .ciziliyor: return false
        default: return true
        }
    }

    /// Plan 2'deki köye kadar yalnız yaka adı: artikelli isimlerde "de/het yakasında" ve SF Symbol.
    static func yaka(_ artikel: Artikel?) -> (metin: String, simge: String)? {
        switch artikel {
        case .de: ("de yakasında", "house")
        case .het: ("het yakasında", "building.2")
        case nil: nil
        }
    }

    // MARK: Tuğlalar

    static func tuglalar(_ parcalar: [Parca]) -> [Tugla] {
        var sonuc: [Tugla] = []
        for (i, p) in parcalar.enumerated() {
            var t = ton(p.anahtar)
            // Yan yana iki tuğla aynı renkte durmasın.
            if let onceki = sonuc.last?.ton, onceki == t { t = (t + 1) % tonSayisi }
            sonuc.append(Tugla(id: i, anahtar: p.anahtar, metin: p.metin, anlam: p.anlam,
                               simge: parcaSimgesiYolu(p.anahtar), ton: t))
        }
        return sonuc
    }

    /// Parçanın pastel tonu: FNV-1a 32 karması (Swift'in `hashValue`'su süreç başına değişir; bu
    /// değişmez), aynı parça her kelimede aynı renktedir.
    static func ton(_ anahtar: String) -> Int {
        var h: UInt32 = 0x811C_9DC5
        for b in anahtar.utf8 {
            h ^= UInt32(b)
            h = h &* 0x0100_0193
        }
        return Int(h % UInt32(tonSayisi))
    }

    /// "= kelime" altındaki satır: parça anlamları "+" ile, ardından kelimenin anlamı.
    static func sonucSatiri(_ kart: KartIcerigi) -> (sol: String, anlam: String) {
        (kart.parcalar.map(\.anlam).joined(separator: " + "), kart.anlam)
    }

    // MARK: Aile

    /// Aile kelimesinin içinde geçen en uzun parçanın simgesi (metni ya da anahtarı). En az 3 harfli
    /// parça her yerde eşleşir; daha kısası (ör. ayrılabilen fiil öneki "op") yalnız kelimenin başında.
    static func aileSimgesi(_ kelime: String, parcalar: [Parca]) -> String? {
        let k = kelime.lowercased()
        var enIyi: (uzunluk: Int, yol: String)?
        for p in parcalar {
            for aday in [p.metin.lowercased(), p.anahtar.lowercased()]
            where !aday.isEmpty && (aday.count >= 3 ? k.contains(aday) : k.hasPrefix(aday)) {
                if aday.count > (enIyi?.uzunluk ?? 0) { enIyi = (aday.count, parcaSimgesiYolu(p.anahtar)) }
            }
        }
        return enIyi?.yol
    }

    // MARK: Daha fazla

    /// Açılır bölümün düğme başlığı; gösterilecek bir şey yoksa nil (düğme görünmez).
    static func dahaFazla(_ kart: KartIcerigi) -> String? {
        var ogeler: [String] = []
        if let c = kart.cogul, !c.trimmingCharacters(in: .whitespaces).isEmpty { ogeler.append("çoğulu") }
        if kart.ornek != nil { ogeler.append("örnek cümle") }
        if !kart.ayrilabilir.isEmpty { ogeler.append("ayrılabilir biçimler") }
        return ogeler.isEmpty ? nil : "Daha fazla: " + ogeler.joined(separator: ", ")
    }

    // MARK: Aha

    /// Tırnak içindeki kısımlar ("…", “…”, „…”) vurgulanır; tırnaklar vurgunun içinde kalır.
    static func ahaParcalari(_ aha: String) -> [AhaParcasi] {
        let kapanislar: [Character: Set<Character>] = ["\"": ["\""], "“": ["”"], "„": ["”", "“"]]
        var sonuc: [AhaParcasi] = []
        var duz = ""
        var i = aha.startIndex
        while i < aha.endIndex {
            let c = aha[i]
            if let kapanis = kapanislar[c],
               let son = aha[aha.index(after: i)...].firstIndex(where: { kapanis.contains($0) }) {
                if !duz.isEmpty { sonuc.append(AhaParcasi(metin: duz, vurgu: false)); duz = "" }
                sonuc.append(AhaParcasi(metin: String(aha[i...son]), vurgu: true))
                i = aha.index(after: son)
            } else {
                duz.append(c)
                i = aha.index(after: i)
            }
        }
        if !duz.isEmpty { sonuc.append(AhaParcasi(metin: duz, vurgu: false)) }
        return sonuc
    }

    // MARK: Erişilebilirlik

    static func resimEtiketi(_ kelime: String) -> String { "\(kelime) resmi" }
}
#endif
