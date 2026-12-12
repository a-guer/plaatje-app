#if os(macOS)
import Foundation

/// SVG'den üretilen PNG'lerin disk önbelleği adları.
///
/// Anahtar göreli yoldur: yeniden çizim yeni bir dosya adı (`-1-2.svg`) ürettiği için
/// yol tabanlı anahtar hiç bayatlamaz. Varsayılan dışındaki veri kökleri (`--veri`) kendi
/// alt klasörünü alır; aynı göreli yol başka bir kökte başka bir resim olabilir.
enum SVGOnbellek {
    /// `resimler/fiets-1-2.svg`, 44, 2 → `resimler_fiets-1-2-44@2.png`
    static func dosyaAdi(goreliYol: String, nokta: CGFloat, olcek: CGFloat) -> String {
        var yol = goreliYol
        if yol.lowercased().hasSuffix(".svg") { yol.removeLast(4) }
        let guvenli = String(yol.unicodeScalars.map { c -> Character in
            switch c {
            case "a"..."z", "A"..."Z", "0"..."9", "-", "%": return Character(c)
            default: return "_"
            }
        })
        return "\(guvenli)-\(sayi(nokta))@\(sayi(olcek)).png"
    }

    /// `~/Library/Caches/Plaatje/`; başka veri kökü için altında `veri-<özet>/`.
    static func klasor(temel: URL, veriKoku: URL, varsayilanKok: URL) -> URL {
        let kok = veriKoku.standardizedFileURL.path
        guard kok != varsayilanKok.standardizedFileURL.path else { return temel }
        return temel.appendingPathComponent("veri-\(ozet(kok))", isDirectory: true)
    }

    /// Bir kökün PNG'lerini siler (R3-4: geri yüklemeden sonra eski kitaplığın resimleri görünmesin).
    /// Yalnız klasörün kendi `.png` dosyaları: varsayılan kökün klasörü öbür köklerin `veri-*` alt
    /// klasörlerini de taşır, onlara dokunulmaz. Açılışta, rasterleştirici bağlanmadan önce çağrılır.
    static func temizle(_ klasor: URL) {
        let fm = FileManager.default
        for ad in (try? fm.contentsOfDirectory(atPath: klasor.path)) ?? [] where ad.lowercased().hasSuffix(".png") {
            try? fm.removeItem(at: klasor.appendingPathComponent(ad))
        }
    }

    static func temelKlasor() -> URL {
        let onbellek = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Caches")
        return onbellek.appendingPathComponent("Plaatje", isDirectory: true)
    }

    /// Tam sayıysa ondalıksız ("44"), değilse en kısa biçimde ("44.5").
    static func sayi(_ x: CGFloat) -> String {
        let d = Double(x)
        if d == d.rounded(), abs(d) < 1e9 { return String(Int(d)) }
        return String(d)
    }

    /// Kararlı 64 bit FNV-1a özeti (Swift `hashValue` her açılışta değişir).
    private static func ozet(_ s: String) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in s.utf8 {
            h ^= UInt64(b)
            h = h &* 0x0000_0100_0000_01B3
        }
        let onaltilik = String(h, radix: 16)
        return String(repeating: "0", count: 16 - onaltilik.count) + onaltilik
    }

    /// Doğal boyutu en-boy oranını koruyarak `piksel` kareye sığdırır (en az 1 piksel).
    static func sigdir(_ genislik: CGFloat, _ yukseklik: CGFloat, piksel: Int) -> (Int, Int) {
        guard genislik > 0, yukseklik > 0, genislik.isFinite, yukseklik.isFinite else { return (piksel, piksel) }
        let oran = genislik / yukseklik
        if abs(oran - 1) < 0.001 { return (piksel, piksel) }
        if oran > 1 { return (piksel, max(1, Int((CGFloat(piksel) / oran).rounded()))) }
        return (max(1, Int((CGFloat(piksel) * oran).rounded())), piksel)
    }
}
#endif
