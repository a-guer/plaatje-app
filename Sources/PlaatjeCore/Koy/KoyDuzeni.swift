import Foundation

// MARK: Öğeler

public enum KoyOgesiTuru: Equatable, Sendable { case ev, tekne, tezgah }

/// Sahnede çizilecek bir öğe. Ölçüler görünüm noktasıdır; çerçeve sol-üst köşeden verilir.
public struct KoyOgesi: Identifiable, Equatable, Sendable {
    public let id: KelimeAnahtari
    public let kelime: KoyKelimesi
    public let tur: KoyOgesiTuru
    public let x: Double
    public let y: Double
    public let genislik: Double
    public let yukseklik: Double
    public let resimMerkezX: Double
    public let resimMerkezY: Double
    public let resimCapi: Double
    /// Perspektif ölçeği `0,72^d`.
    public let k: Double
    /// Çizim sırası: büyük olan önde (yakın). İsabet testinde en büyük `z` kazanır.
    public let z: Int
    public let saydamlik: Double
    /// `k ≥ 0,3`: etiket hep görünür; uzaktakinde yalnız fareyle üstüne gelince.
    public let etiketHepGorunur: Bool
    /// Çatı biçimi (0 trap, 1 hals, 2 tuit, 3 lijst).
    public let cati: Int
    /// Cephe rengi (tuvaldeki 9 renkten biri).
    public let renk: Int
    /// het yakasındaki ev (sağda, aynalı).
    public let sagYaka: Bool

    /// Nokta çerçevenin ya da resim dairesinin içinde mi.
    public func icerir(x px: Double, y py: Double) -> Bool {
        if px >= x, px <= x + genislik, py >= y, py <= y + yukseklik { return true }
        let dx = px - resimMerkezX, dy = py - resimMerkezY, r = resimCapi / 2
        return dx * dx + dy * dy <= r * r
    }
}

public struct KoySayilari: Equatable, Sendable {
    public let de: Int
    public let het: Int
    public let tekne: Int
    public let tezgah: Int

    public init(de: Int, het: Int, tekne: Int, tezgah: Int) {
        self.de = de; self.het = het; self.tekne = tekne; self.tezgah = tezgah
    }
}

// MARK: Yerleşim (K9, R2-15)

/// Perspektif kanal yerleşimi. Her yaka, kanal ve pazar kendi dizisidir; en yeni kelime en yakındır.
/// Derinlik `d = i − yürüyüş` (tekne `1,4·(j+1)`, pazar `p0 + sıra`), ölçek `k = 0,72^d`. Yalnız görünür
/// penceredeki öğeler hesaplanır: binlerce evde de iş, görünen öğe sayısıyla orantılıdır.
public struct KoyDuzeni: Sendable {
    /// Bir derinlik adımının kaydırma karşılığı (pt).
    public static let adimYuksekligi = 140.0

    static let perspektif = 0.72
    static let pencereOn = -0.7
    static let pencereArka = 9.8
    static let tezgahPencereArka = 6.0
    static let tekneAdimi = 1.4
    static let pazarAraligi = 1.5
    static let siraBasinaTezgah = 4
    static let etiketEsigi = 0.3
    static let sahneGenisligi = 1190.0
    static let sahneYuksekligi = 900.0

    private let de: [KoyKelimesi]
    private let het: [KoyKelimesi]
    private let tekneler: [KoyKelimesi]
    private let tezgahlar: [KoyKelimesi]

    /// Her dizi `eklenme` azalan (en yeni önce), eşitlikte `description` artan.
    public init(kelimeler: [KoyKelimesi]) {
        let sirali = kelimeler.sorted(by: koyKelimesiSirasi)
        de = sirali.filter { $0.yer == .deYakasi }
        het = sirali.filter { $0.yer == .hetYakasi }
        tekneler = sirali.filter { $0.yer == .kanal }
        tezgahlar = sirali.filter { $0.yer == .pazar }
    }

    public var sayilar: KoySayilari {
        KoySayilari(de: de.count, het: het.count, tekne: tekneler.count, tezgah: tezgahlar.count)
    }

    /// Pazarın başlangıç derinliği `p0`.
    var pazarBaslangici: Double {
        max(Double(de.count), Double(het.count), Double(tekneler.count) * Self.tekneAdimi) + Self.pazarAraligi
    }

    private var tezgahSiraSayisi: Int {
        (tezgahlar.count + Self.siraBasinaTezgah - 1) / Self.siraBasinaTezgah
    }

    /// Yürünebilecek en büyük derinlik: son öğe en öne gelince durulur.
    public var yuruyusSiniri: Double {
        if !tezgahlar.isEmpty { return pazarBaslangici + Double(tezgahSiraSayisi - 1) }
        return max(0, Double(de.count - 1), Double(het.count - 1), Double(tekneler.count) * Self.tekneAdimi)
    }

    /// Görünür penceredeki öğeler, çizim sırasıyla (uzaktan yakına, `z` artan).
    public func gorunenler(yuruyus: Double, genislik W: Double, yukseklik H: Double) -> [KoyOgesi] {
        guard yuruyus.isFinite, W.isFinite, H.isFinite, W > 0, H > 0 else { return [] }
        let o = Olcek(W: W, H: H)
        var sonuc: [KoyOgesi] = []

        for (dizi, sag) in [(de, false), (het, true)] {
            for i in Self.gorunurSiralar(sayi: dizi.count, adim: 1, baslangic: 0, yuruyus: yuruyus,
                                         arka: Self.pencereArka) {
                sonuc.append(ev(dizi[i], d: Double(i) - yuruyus, sag: sag, o))
            }
        }
        // Kanal bir tekne adımı geriden başlar: yürümeden en yakın tekne bile alt kartın (yürüyüş çağrısı,
        // altta ortada) üstünde kalır.
        for j in Self.gorunurSiralar(sayi: tekneler.count, adim: Self.tekneAdimi, baslangic: Self.tekneAdimi,
                                     yuruyus: yuruyus, arka: Self.pencereArka) {
            sonuc.append(tekne(tekneler[j], j: j, d: Self.tekneAdimi * Double(j + 1) - yuruyus, o))
        }
        let p0 = pazarBaslangici
        for r in Self.gorunurSiralar(sayi: tezgahSiraSayisi, adim: 1, baslangic: p0, yuruyus: yuruyus,
                                     arka: Self.tezgahPencereArka) {
            let ilk = r * Self.siraBasinaTezgah
            let son = min(tezgahlar.count, ilk + Self.siraBasinaTezgah)
            for i in ilk..<son {
                sonuc.append(tezgah(tezgahlar[i], sutun: i - ilk, n: son - ilk, d: p0 + Double(r) - yuruyus, o))
            }
        }
        return sonuc.sorted { $0.z < $1.z }
    }

    /// Çerçevesi ya da resim dairesi noktayı içeren en öndeki öğe.
    public func oge(x: Double, y: Double, yuruyus: Double, genislik: Double, yukseklik: Double) -> KoyOgesi? {
        gorunenler(yuruyus: yuruyus, genislik: genislik, yukseklik: yukseklik)
            .filter { $0.icerir(x: x, y: y) }
            .max { $0.z < $1.z }
    }

    // MARK: Pencere

    /// `d = baslangic + adim·i − yuruyus` için `pencereOn ≤ d ≤ arka` olan sıralar. Aralık önce
    /// kapalı biçimde bulunur (binlerce öğe taranmaz), sonra kesin koşulla süzülür.
    static func gorunurSiralar(sayi: Int, adim: Double, baslangic: Double, yuruyus: Double,
                               arka: Double) -> [Int] {
        guard sayi > 0 else { return [] }
        let enAz = ((pencereOn + yuruyus - baslangic) / adim).rounded(.down) - 1
        let enCok = ((arka + yuruyus - baslangic) / adim).rounded(.up) + 1
        let alt = Int(max(0, min(Double(sayi), enAz)))
        let ust = Int(max(-1, min(Double(sayi - 1), enCok)))
        guard alt <= ust else { return [] }
        return (alt...ust).filter { i in
            let d = baslangic + adim * Double(i) - yuruyus
            return d >= pencereOn && d <= arka
        }
    }

    // MARK: Geometri

    private struct Olcek {
        let W: Double
        let H: Double
        var sx: Double { W / KoyDuzeni.sahneGenisligi }
        var sy: Double { H / KoyDuzeni.sahneYuksekligi }

        func taban(_ k: Double) -> Double { sy * (470 + 380 * k) }
    }

    private func ev(_ kelime: KoyKelimesi, d: Double, sag: Bool, _ o: Olcek) -> KoyOgesi {
        let k = pow(Self.perspektif, d)
        let h = o.sy * 280 * k
        let g = 0.58 * h
        let kenar = o.sx * (14 + 581 * (1 - k))
        let x = sag ? o.W - kenar - g : kenar
        let y = o.taban(k) - h
        let c = 0.5 * g
        return oge(kelime, .ev, d: d, k: k, x: x, y: y, g: g, h: h,
                   resim: (x + g / 2, y + 0.22 * h + c / 2, c), sag: sag)
    }

    private func tekne(_ kelime: KoyKelimesi, j: Int, d: Double, _ o: Olcek) -> KoyOgesi {
        let k = pow(Self.perspektif, d)
        let taban = o.taban(k)
        let c = 0.114 * o.H * k
        // Yan, en eskiden sayılan sıradan: yeni fiil (j = 0'a girer) var olan teknelerin yanını değiştirmez.
        let eskidenSira = tekneler.count - 1 - j
        let s: Double = eskidenSira.isMultiple(of: 2) ? -1 : 1
        let cx = o.W / 2 + s * 0.05 * o.W * k
        let govdeG = 1.5 * c
        let govdeH = 0.31 * c
        let cy = taban - govdeH - c / 2
        // Çerçeve = resim dairesi ∪ gövde; gövde daireden geniştir.
        let y = cy - c / 2
        return oge(kelime, .tekne, d: d, k: k, x: cx - govdeG / 2, y: y, g: govdeG, h: taban - y,
                   resim: (cx, cy, c), sag: false)
    }

    private func tezgah(_ kelime: KoyKelimesi, sutun: Int, n: Int, d: Double, _ o: Olcek) -> KoyOgesi {
        let k = pow(Self.perspektif, d)
        let taban = o.taban(k)
        let g = 0.12 * o.W * k
        let h = 0.9 * g
        let cx = o.W / 2 + (Double(sutun) - Double(n - 1) / 2) * 1.3 * g
        return oge(kelime, .tezgah, d: d, k: k, x: cx - g / 2, y: taban - h, g: g, h: h,
                   resim: (cx, taban - 0.55 * h, 0.5 * g), sag: false)
    }

    private func oge(_ kelime: KoyKelimesi, _ tur: KoyOgesiTuru, d: Double, k: Double, x: Double, y: Double,
                     g: Double, h: Double, resim: (x: Double, y: Double, cap: Double), sag: Bool) -> KoyOgesi {
        let ozet = kararliOzet(kelime.anahtar.description)
        return KoyOgesi(
            id: kelime.anahtar, kelime: kelime, tur: tur, x: x, y: y, genislik: g, yukseklik: h,
            resimMerkezX: resim.x, resimMerkezY: resim.y, resimCapi: resim.cap, k: k,
            z: Self.z(d: d, tur: tur),
            saydamlik: d < 0 ? max(0, 1 + d / -Self.pencereOn) : 1,
            etiketHepGorunur: k >= Self.etiketEsigi,
            cati: Int(ozet % 4), renk: Int((ozet >> 8) % 9), sagYaka: sag)
    }

    /// Yakın olan önde; aynı derinlikte tekne tezgâhın, tezgâh evin önünde.
    static func z(d: Double, tur: KoyOgesiTuru) -> Int {
        let sira = switch tur {
        case .ev: 0
        case .tezgah: 1
        case .tekne: 2
        }
        return Int(((pencereArka - d) * 1000).rounded()) * 3 + sira
    }
}

// MARK: Köy metinleri (R2-16)

public enum KoyAltDugmesi: Equatable, Sendable { case yuruyus, okumayaGit }

public struct KoyAltKarti: Equatable, Sendable {
    public let baslik: String
    public let aciklama: String
    public let dugme: KoyAltDugmesi?

    public init(baslik: String, aciklama: String, dugme: KoyAltDugmesi?) {
        self.baslik = baslik; self.aciklama = aciklama; self.dugme = dugme
    }
}

/// Köyün altındaki cam kart: boş köy, bu akşamın sönük lambaları ya da hepsi yanık.
public func koyAltKarti(sonuk: Int, evSayisi: Int) -> KoyAltKarti {
    if evSayisi == 0 {
        return KoyAltKarti(baslik: "Köyün seni bekliyor.",
                           aciklama: "Bir metinde bir kelimeye tıkladığında ilk ev buraya yerleşir.",
                           dugme: .okumayaGit)
    }
    if sonuk > 0 {
        return KoyAltKarti(baslik: "Bu akşam \(sonuk) evin ışığı söndü.",
                           aciklama: "Kısa bir yürüyüşle yakarsın. \(yuruyusSuresiMetni(sonuk)).",
                           dugme: .yuruyus)
    }
    return KoyAltKarti(baslik: "Bu akşam bütün ışıklar yanıyor.",
                       aciklama: "Kanal boyunca yürümek için kaydır.", dugme: nil)
}

/// Üstteki sayı çipleri; pazar yalnız tezgâh varken.
public func koyCipleri(_ s: KoySayilari) -> [String] {
    var c = ["de yakası · \(s.de) ev", "kanalda \(s.tekne) tekne · fiiller", "het yakası · \(s.het) ev"]
    if s.tezgah > 0 { c.append("pazarda \(s.tezgah) tezgâh") }
    return c
}

/// VoiceOver etiketi.
public func ogeErisimMetni(_ o: KoyOgesi) -> String {
    let yer = switch o.tur {
    case .ev: o.kelime.yer == .hetYakasi ? "het yakasında ev" : "de yakasında ev"
    case .tekne: "kanalda tekne"
    case .tezgah: "pazarda tezgâh"
    }
    return "\(o.kelime.lemma), \(yer), \(o.kelime.sonuk ? "ışığı sönük" : "ışığı yanıyor")"
}
