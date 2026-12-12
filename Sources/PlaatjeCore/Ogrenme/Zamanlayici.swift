import Foundation

public enum Not: Int, Codable, Sendable {
    case unuttu = 1, zor = 2, iyi = 3
}

public struct FSRSDurumu: Codable, Equatable, Sendable {
    /// Bozuk (sıfır, negatif ya da sonlu olmayan) kararlılığın yerine geçen değer: ilk bakışın
    /// kararlılığı (`w[0]`); kelime yarın yeniden sıraya girer.
    public static let varsayilanStabilite = 0.212
    /// Kararlılığın alt sınırı (FSRS `S_MIN`).
    public static let enKucukStabilite = 0.001

    public var stabilite: Double
    public var zorluk: Double
    public var sonTekrar: Date
    public var siradaki: Date

    public init(stabilite: Double, zorluk: Double, sonTekrar: Date, siradaki: Date) {
        self.stabilite = stabilite
        self.zorluk = zorluk
        self.sonTekrar = sonTekrar
        self.siradaki = siradaki
    }

    private enum CodingKeys: String, CodingKey { case stabilite, zorluk, sonTekrar, siradaki }

    /// `ogrenme.json`'daki bozuk değerler okunurken güvenli aralığa çekilir (`Zamanlayici.temizStabilite`,
    /// `temizZorluk`): elle düzenlenmiş ya da bozulmuş bir dosya zamanlayıcıyı çökertmez.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stabilite = Zamanlayici.temizStabilite(try c.decode(Double.self, forKey: .stabilite))
        zorluk = Zamanlayici.temizZorluk(try c.decode(Double.self, forKey: .zorluk))
        sonTekrar = try c.decode(Date.self, forKey: .sonTekrar)
        siradaki = try c.decode(Date.self, forKey: .siradaki)
    }
}

/// FSRS-6 (py-fsrs varsayılan parametreleri), 04:00 gün sınırı. Notlar: unuttu, zor, iyi.
public enum Zamanlayici {
    public static let parametreler: [Double] = [
        0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001, 1.8722, 0.1666,
        0.796, 1.4835, 0.0614, 0.2629, 1.6483, 0.6014, 1.8729, 0.5425, 0.0912, 0.0658, 0.1542,
    ]
    public static let hedefHatirlama = 0.9
    public static let gunBaslangicSaati = 4
    public static let enUzunAralik = 36_500

    private static var w: [Double] { parametreler }
    private static var decay: Double { -w[20] }
    private static var factor: Double { pow(hedefHatirlama, 1 / decay) - 1 }

    // MARK: Gün sınırı

    public static func gunBaslangici(_ t: Date, takvim: Calendar) -> Date {
        let saat = takvim.component(.hour, from: t)
        var gun = t
        if saat < gunBaslangicSaati {
            gun = takvim.date(byAdding: .day, value: -1, to: t) ?? t
        }
        var bilesen = takvim.dateComponents([.year, .month, .day], from: gun)
        bilesen.hour = gunBaslangicSaati
        bilesen.minute = 0
        bilesen.second = 0
        return takvim.date(from: bilesen) ?? t
    }

    /// `t`'den sonraki ilk gün sınırı (yerel 04:00; tam 04:00'te bir sonraki gününki). Açık kalan
    /// uygulama bu anda akşamı yeniler. Gün öğle saati üzerinden eklenir: yaz saati geçişi (02:00–03:00
    /// atlanır ya da iki kez yaşanır) sınırı kaydırmaz.
    public static func sonrakiGunBaslangici(_ t: Date, takvim: Calendar) -> Date {
        var bugun = takvim.dateComponents([.year, .month, .day], from: gunBaslangici(t, takvim: takvim))
        bugun.hour = 12
        if let ogle = takvim.date(from: bugun),
           let yarinOgle = takvim.date(byAdding: .day, value: 1, to: ogle) {
            var yarin = takvim.dateComponents([.year, .month, .day], from: yarinOgle)
            yarin.hour = gunBaslangicSaati
            yarin.minute = 0
            yarin.second = 0
            if let sinir = takvim.date(from: yarin), sinir > t { return sinir }
        }
        // Takvim bir tarih kuramadıysa: bir gün sonra (yeniden hesaplanır).
        return t.addingTimeInterval(24 * 3600)
    }

    public static func gun(_ t: Date, takvim: Calendar) -> String {
        let b = takvim.dateComponents([.year, .month, .day], from: gunBaslangici(t, takvim: takvim))
        return String(format: "%04d-%02d-%02d", b.year ?? 0, b.month ?? 0, b.day ?? 0)
    }

    public static func gunFarki(_ once: Date, _ sonra: Date, takvim: Calendar) -> Int {
        let fark = takvim.dateComponents(
            [.day],
            from: gunBaslangici(once, takvim: takvim),
            to: gunBaslangici(sonra, takvim: takvim)
        ).day ?? 0
        return max(0, fark)
    }

    // MARK: FSRS

    public static func hatirlama(_ d: FSRSDurumu, simdi: Date, takvim: Calendar) -> Double {
        let t = Double(gunFarki(d.sonTekrar, simdi, takvim: takvim))
        return hatirlama(t: t, stabilite: temizStabilite(d.stabilite))
    }

    private static func hatirlama(t: Double, stabilite: Double) -> Double {
        pow(1 + factor * t / stabilite, decay)
    }

    /// Gün cinsinden aralık, 1…`enUzunAralik`. NaN ya da sonlu olmayan değer `Int`'e çevrilmeden
    /// kırpılır (NaN → 1, +∞ → en uzun).
    public static func aralik(stabilite: Double) -> Int {
        if stabilite.isNaN { return 1 }
        let gun = min(Double(enUzunAralik), max(1, stabilite.rounded()))
        return Int(gun)
    }

    public static func kirp(_ zorluk: Double) -> Double {
        min(10, max(1, zorluk))
    }

    /// Sıfır, negatif ya da sonlu olmayan kararlılık → `FSRSDurumu.varsayilanStabilite`; aksi hâlde
    /// `enKucukStabilite`…`enUzunAralik`.
    public static func temizStabilite(_ s: Double) -> Double {
        guard s.isFinite, s > 0 else { return FSRSDurumu.varsayilanStabilite }
        return min(Double(enUzunAralik), max(FSRSDurumu.enKucukStabilite, s))
    }

    /// Sonlu olmayan zorluk → ilk bakışın zorluğu; aksi hâlde 1…10.
    public static func temizZorluk(_ z: Double) -> Double {
        guard z.isFinite else { return ilkZorluk(Not.unuttu.rawValue) }
        return kirp(z)
    }

    public static func ilkZorluk(_ notDegeri: Int) -> Double {
        kirp(w[4] - exp(w[5] * Double(notDegeri - 1)) + 1)
    }

    public static func ilk(_ not: Not, simdi: Date, takvim: Calendar) -> FSRSDurumu {
        let s = w[not.rawValue - 1]
        return durum(stabilite: s, zorluk: ilkZorluk(not.rawValue), simdi: simdi, takvim: takvim)
    }

    public static func sonraki(_ d: FSRSDurumu, not: Not, simdi: Date, takvim: Calendar) -> FSRSDurumu {
        // Bellekteki bozuk değer de (ör. elle kurulmuş durum) hesaba girmeden temizlenir.
        let s = temizStabilite(d.stabilite)
        let zorluk = temizZorluk(d.zorluk)
        let r = hatirlama(t: Double(gunFarki(d.sonTekrar, simdi, takvim: takvim)), stabilite: s)

        let yeniZorluk = kirp(
            w[7] * ilkZorluk(4) + (1 - w[7]) * (zorluk + (-w[6] * Double(not.rawValue - 3)) * (10 - zorluk) / 9)
        )

        let yeniS: Double
        if not == .unuttu {
            let unutma = w[11] * pow(zorluk, -w[12]) * (pow(s + 1, w[13]) - 1) * exp((1 - r) * w[14])
            yeniS = min(unutma, s / exp(w[17] * w[18]))
        } else {
            let zorCarpani = not == .zor ? w[15] : 1
            let artis = exp(w[8]) * (11 - zorluk) * pow(s, -w[9]) * (exp((1 - r) * w[10]) - 1) * zorCarpani
            yeniS = s * (1 + artis)
        }
        return durum(stabilite: temizStabilite(yeniS), zorluk: yeniZorluk, simdi: simdi, takvim: takvim)
    }

    public static func siradaMi(_ d: FSRSDurumu, simdi: Date, takvim: Calendar) -> Bool {
        gun(d.siradaki, takvim: takvim) <= gun(simdi, takvim: takvim)
    }

    public static func yaklastiMi(_ d: FSRSDurumu, simdi: Date, takvim: Calendar) -> Bool {
        let esik = max(1, Int((0.7 * Double(aralik(stabilite: d.stabilite))).rounded(.up)))
        return gunFarki(d.sonTekrar, simdi, takvim: takvim) >= esik
    }

    private static func durum(stabilite: Double, zorluk: Double, simdi: Date, takvim: Calendar) -> FSRSDurumu {
        let bugun = gunBaslangici(simdi, takvim: takvim)
        let siradaki = takvim.date(byAdding: .day, value: aralik(stabilite: stabilite), to: bugun) ?? bugun
        return FSRSDurumu(stabilite: stabilite, zorluk: zorluk, sonTekrar: simdi, siradaki: siradaki)
    }
}
