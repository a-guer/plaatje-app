#if os(macOS)
import Foundation

/// Sıklık listesinin (`nl-siklik.txt`, CC BY-SA 4.0) yeri. Paketlenmiş uygulamada
/// `Contents/Resources/Siklik` (`scripts/paketle.sh` `veri/siklik/`'i oraya kopyalar); `swift run` ile
/// geliştirirken kaynak ağacındaki `veri/siklik/` (`OrnekKlasoru` düzeni).
enum SiklikKlasoru {
    static let dosyaAdi = "nl-siklik.txt"

    static func adaylar(kaynaklar: URL?, kaynakDosyasi: String = #filePath) -> [URL] {
        var adaylar: [URL] = []
        if let kaynaklar {
            adaylar.append(kaynaklar.appendingPathComponent("Siklik", isDirectory: true)
                .appendingPathComponent(dosyaAdi))
        }
        // …/Sources/Plaatje/Ortak/<dosya>.swift → depo kökü
        let kok = URL(fileURLWithPath: kaynakDosyasi)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        adaylar.append(kok.appendingPathComponent("veri/siklik", isDirectory: true).appendingPathComponent(dosyaAdi))
        return adaylar
    }

    /// İlk var olan dosya; hiçbiri yoksa nil (uygulama listesiz açılır: tarama gösterilmez, yüzde
    /// yalnız kayıtlarla hesaplanır).
    static func url() -> URL? {
        adaylar(kaynaklar: Bundle.main.resourceURL).first {
            var klasor: ObjCBool = false
            return FileManager.default.fileExists(atPath: $0.path, isDirectory: &klasor) && !klasor.boolValue
        }
    }
}
#endif
