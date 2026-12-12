import Foundation

// MARK: Uzak şehir (K9)

/// Ufuk siluetinde bir pencere yeri: pencerenin tamamına göre oran (0…1), pencere merkezi.
public struct SehirPenceresi: Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

/// İlk taramada bilinen kelimeler ufuktaki şehrin yanan pencereleridir. Yerler sabittir ve hep aynı
/// sırayla yanar; pencere hiç sönmez.
public enum Sehir {
    public static let pencereSayisi = 288
    /// Kaç bilinen kelime bir pencere yakar.
    static let pencereBasinaKelime = 12
    static let tohum: UInt64 = 0x504C41

    /// Tuvaldeki siluet (`viewBox 0 0 1440 120`, pencerede `top: 352`, `height: 120`, tam genişlik).
    static let siluetGenisligi = 1440.0
    static let siluetUstu = 352.0
    static let siluetYuksekligi = 120.0
    static let pencereYuksekligi = 900.0
    /// Siluet yolunun bina dikdörtgenleri: (sol, sağ, üst). Çatı üçgenleri ve kule ucu dışarıda kalır;
    /// hepsinin tabanı 120.
    static let binalar: [(Double, Double, Double)] = [
        (0, 60, 92), (60, 100, 78), (100, 150, 96), (150, 170, 70), (170, 190, 58), (190, 210, 70),
        (210, 280, 100), (280, 320, 84), (320, 420, 104), (420, 440, 88), (440, 464, 76), (464, 520, 92),
        (520, 600, 96), (600, 612, 60), (612, 628, 30), (628, 640, 60), (640, 700, 96), (700, 740, 80),
        (740, 820, 98), (820, 840, 86), (840, 860, 74), (860, 880, 86), (880, 980, 102), (980, 1020, 82),
        (1020, 1100, 100), (1100, 1116, 74), (1116, 1132, 62), (1132, 1148, 74), (1148, 1240, 98),
        (1240, 1280, 86), (1280, 1360, 104), (1360, 1440, 90),
    ]
    /// Pencere ızgarası (siluet birimi): sütun aralığı 7, kat aralığı 8.
    static let sutunAraligi = 7.0
    static let katAraligi = 8.0

    private static let yerler: [SehirPenceresi] = {
        var hucreler: [SehirPenceresi] = []
        for (sol, sag, ust) in binalar {
            let sutun = Int(((sag - sol - 4) / sutunAraligi).rounded(.down))
            let kat = Int(((siluetYuksekligi - ust - 6) / katAraligi).rounded(.down))
            guard sutun > 0, kat > 0 else { continue }
            let bosluk = (sag - sol - Double(sutun) * sutunAraligi) / 2
            for s in 0..<sutun {
                for k in 0..<kat {
                    let x = sol + bosluk + sutunAraligi * (Double(s) + 0.5)
                    let y = ust + 7 + katAraligi * Double(k)
                    hucreler.append(SehirPenceresi(x: x / siluetGenisligi,
                                                   y: (siluetUstu + y) / pencereYuksekligi))
                }
            }
        }
        // Fisher–Yates, kendi üretecimizle: standart kütüphanenin karıştırması sürümler arası sabit değil.
        var u = SabitUretec(tohum: tohum)
        for i in stride(from: hucreler.count - 1, to: 0, by: -1) {
            let j = Int(u.next() % UInt64(i + 1))
            hucreler.swapAt(i, j)
        }
        return Array(hucreler.prefix(pencereSayisi))
    }()

    /// Yanma sırasıyla 288 pencere yeri.
    public static func pencereler() -> [SehirPenceresi] { yerler }

    /// `min(288, ⌈bilinen / 12⌉)`.
    public static func yananSayi(bilinen: Int) -> Int {
        guard bilinen > 0 else { return 0 }
        return min(pencereSayisi, (bilinen + pencereBasinaKelime - 1) / pencereBasinaKelime)
    }
}

// MARK: Köy karanlığı (K6, R2-14)

/// Köy kelimelerinden FSRS kaydı olup sırası gelmiş olanların oranı; boş köyde 0.
public func sirasiGecmisOrani(anlik: OgrenmeAnligi, koy: [KoyKelimesi], simdi: Date, takvim: Calendar) -> Double {
    guard !koy.isEmpty else { return 0 }
    let gecmis = koy.count(where: { k in
        guard let fsrs = anlik.kayitlar[k.anahtar]?.fsrs else { return false }
        return Zamanlayici.siradaMi(fsrs, simdi: simdi, takvim: takvim)
    })
    return Double(gecmis) / Double(koy.count)
}

/// Köyün üstündeki gece örtüsünün koyuluğu: en çok %25. Sayı olarak hiçbir yerde gösterilmez.
public func koyKaranligi(sirasiGecmisOrani: Double) -> Double {
    min(0.25, 0.25 * max(0, sirasiGecmisOrani))
}

// MARK: Şehir sayısı ve toplam

/// Uzak şehirdeki kelime sayısı: tarama tahmini, artı tahminin dışında kalan bilinenler (okumada
/// bakılmadan bilinen; taramada işaretlenip eşiğin üstünde ya da listede olmayan), eksi tahminde
/// zaten sayılmış köy kelimeleri (sırası ≤ eşik). Köydeki kelime iki kez sayılmaz. En az 0.
public func sehirSayisi(anlik: OgrenmeAnligi, siklik: SiklikListesi?, koy: [KoyKelimesi]) -> Int {
    let esik = anlik.tarama?.esik ?? 0
    func esikAltinda(_ a: KelimeAnahtari) -> Bool {
        guard let sira = siklik?.sira(a.lemma) else { return false }
        return sira <= esik
    }
    let koydekiler = Set(koy.map(\.anahtar))
    let ekBilinen = anlik.kayitlar.values.count(where: { kayit in
        guard !koydekiler.contains(kayit.anahtar) else { return false }
        switch kayit.bilinen {
        case .okuma?: return true
        case .tarama?: return !esikAltinda(kayit.anahtar)
        case nil: return false
        }
    })
    let tahmindekiKoy = koy.count(where: { esikAltinda($0.anahtar) })
    return max(0, (anlik.tarama?.tahmin ?? 0) + ekBilinen - tahmindekiKoy)
}

/// Kenar çubuğundaki "kelime köyünde yaşıyor" toplamı.
public func koyToplami(koy: [KoyKelimesi], sehir: Int) -> Int {
    koy.count + sehir
}
