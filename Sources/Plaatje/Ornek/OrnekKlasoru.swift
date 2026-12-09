#if os(macOS)
import Foundation

/// `--ornek`: örnek kitaplığın çizimlerinin yeri. Paketlenmiş uygulamada `Contents/Resources/Ornek`
/// (`scripts/paketle.sh` `docs/tasarim/ornek-svg/`'yi oraya kopyalar); `swift run` ile geliştirirken
/// kaynak ağacındaki `docs/tasarim/ornek-svg/`.
enum OrnekKlasoru {
    static func svgAdaylari(kaynaklar: URL?, kaynakDosyasi: String = #filePath) -> [URL] {
        var adaylar: [URL] = []
        if let kaynaklar { adaylar.append(kaynaklar.appendingPathComponent("Ornek", isDirectory: true)) }
        // …/Sources/Plaatje/Ornek/<dosya>.swift → depo kökü
        let kok = URL(fileURLWithPath: kaynakDosyasi)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        adaylar.append(kok.appendingPathComponent("docs/tasarim/ornek-svg", isDirectory: true))
        return adaylar
    }

    /// İlk var olan aday; hiçbiri yoksa nil.
    static func svgKlasoru() -> URL? {
        svgAdaylari(kaynaklar: Bundle.main.resourceURL).first {
            var klasor: ObjCBool = false
            return FileManager.default.fileExists(atPath: $0.path, isDirectory: &klasor) && klasor.boolValue
        }
    }
}
#endif
