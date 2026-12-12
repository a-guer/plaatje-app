#if os(macOS)
import Foundation
import PlaatjeCore

/// Ayarlar penceresindeki kalıcı değerler (anahtar hariç; o Anahtar Zinciri'ndedir).
struct Ayarlar: Equatable, Sendable {
    static let adresAnahtari = "cliproxyAdres"
    static let eszamanliAnahtari = "eszamanliCizim"
    static let sinirAnahtari = "gunlukCizimSiniri"
    /// İlk açılış taramasının durumu (R2-18). Yoksa (Plan 1 kullanıcısı) `tarama.json`'dan türetilir.
    static let taramaAnahtari = "taramaDurumu"

    static let eszamanliAraligi = AyarDosyasi.eszamanliAraligi
    static let sinirAraligi = AyarDosyasi.sinirAraligi
    static let sinirAdimi = 10
    static let varsayilanEszamanli = 2
    static let varsayilanSinir = 60

    var adres: String
    var eszamanli: Int
    var gunlukSinir: Int
    var taramaDurumu: TaramaDurumu? = nil

    static func oku(_ d: UserDefaults = .standard) -> Ayarlar {
        func tam(_ anahtar: String, _ varsayilan: Int, _ aralik: ClosedRange<Int>) -> Int {
            guard d.object(forKey: anahtar) != nil else { return varsayilan }
            return min(max(d.integer(forKey: anahtar), aralik.lowerBound), aralik.upperBound)
        }
        return Ayarlar(adres: d.string(forKey: adresAnahtari) ?? "",
                       eszamanli: tam(eszamanliAnahtari, varsayilanEszamanli, eszamanliAraligi),
                       gunlukSinir: tam(sinirAnahtari, varsayilanSinir, sinirAraligi),
                       taramaDurumu: d.string(forKey: taramaAnahtari).flatMap(TaramaDurumu.init(rawValue:)))
    }

    func yaz(_ d: UserDefaults = .standard) {
        d.set(adres.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Self.adresAnahtari)
        d.set(eszamanli, forKey: Self.eszamanliAnahtari)
        d.set(gunlukSinir, forKey: Self.sinirAnahtari)
        // Yalnız değer varsa yazılır: taramayı bilmeyen bir çağıran (ör. sayaçlar) kayıtlı durumu silmesin.
        if let taramaDurumu { d.set(taramaDurumu.rawValue, forKey: Self.taramaAnahtari) }
    }

    /// Okuma yazısı boyutu (Oku'nun `@AppStorage`'ı).
    static let yaziBoyutuAnahtari = "okumaYaziBoyutu"
    /// Ses ve hız (`Seslendirici`'nin anahtarlarıyla aynı; burada ana aktörsüz okunur).
    static let sesAnahtari = "sesKimligi"
    static let hizAnahtari = "konusmaHizi"

    // MARK: Yedek (R3-26)

    /// Yedeğe giren gizli olmayan ayarlar; kayıtlı olmayan her alan `nil`. Anahtar Zinciri'ne dokunulmaz.
    static func yedekAyarlari(_ d: UserDefaults = .standard) -> YedekAyarlari {
        func tam(_ anahtar: String, _ aralik: ClosedRange<Int>) -> Int? {
            guard d.object(forKey: anahtar) != nil else { return nil }
            return min(max(d.integer(forKey: anahtar), aralik.lowerBound), aralik.upperBound)
        }
        let adres = d.string(forKey: adresAnahtari)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return YedekAyarlari(
            adres: adres?.isEmpty == false ? adres : nil,
            eszamanli: tam(eszamanliAnahtari, eszamanliAraligi),
            gunlukSinir: tam(sinirAnahtari, sinirAraligi),
            taramaDurumu: d.string(forKey: taramaAnahtari).flatMap(TaramaDurumu.init(rawValue:)),
            okumaYaziBoyutu: d.object(forKey: yaziBoyutuAnahtari) != nil
                ? Double(yaziBoyutu(d.double(forKey: yaziBoyutuAnahtari)) ?? OkumaOlculeri.varsayilan) : nil,
            sesKimligi: d.string(forKey: sesAnahtari).flatMap { $0.isEmpty ? nil : $0 },
            konusmaHizi: d.string(forKey: hizAnahtari).flatMap(KonusmaHizi.init(rawValue:)))
    }

    /// Geri yüklenen yedeğin ayarları (açılışta, Depo ve `UygulamaDurumu` kurulmadan önce). `nil` olan her
    /// alanın anahtarı **silinir**: yedekte olmayan tarama durumu, geri yüklenen `tarama.json`'dan türetilir;
    /// ses ve hız varsayılana döner. Aralık dışı değerler sınırlara kırpılır. Anahtar Zinciri'ne dokunulmaz.
    static func uygula(_ y: YedekAyarlari, _ d: UserDefaults = .standard) {
        func yaz(_ deger: Any?, _ anahtar: String) {
            if let deger { d.set(deger, forKey: anahtar) } else { d.removeObject(forKey: anahtar) }
        }
        let adres = y.adres?.trimmingCharacters(in: .whitespacesAndNewlines)
        yaz(adres?.isEmpty == false ? adres : nil, adresAnahtari)
        yaz(y.eszamanli.map { min(max($0, eszamanliAraligi.lowerBound), eszamanliAraligi.upperBound) },
            eszamanliAnahtari)
        yaz(y.gunlukSinir.map { min(max($0, sinirAraligi.lowerBound), sinirAraligi.upperBound) }, sinirAnahtari)
        yaz(y.taramaDurumu?.rawValue, taramaAnahtari)
        yaz(y.okumaYaziBoyutu.flatMap { yaziBoyutu($0) }.map { Double($0) }, yaziBoyutuAnahtari)
        yaz(y.sesKimligi.flatMap { $0.isEmpty ? nil : $0 }, sesAnahtari)
        yaz(y.konusmaHizi?.rawValue, hizAnahtari)
    }

    /// Okuyucunun boyutlarından en yakını (19/21/23/26); sonlu olmayan değer `nil`.
    private static func yaziBoyutu(_ x: Double) -> CGFloat? {
        guard x.isFinite else { return nil }
        return OkumaOlculeri.boyutlar.min { abs(Double($0) - x) < abs(Double($1) - x) }
    }

    /// Yalnız `http`/`https` ve bir sunucu adı taşıyan adresler geçerlidir (kural PlaatjeCore'dadır).
    static func adresURL(_ metin: String) -> URL? { AyarDosyasi.adresURL(metin) }
}
#endif
