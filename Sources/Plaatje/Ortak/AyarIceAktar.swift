#if os(macOS)
import Foundation
import PlaatjeCore

/// Ayar dosyasını okur, çözer ve uygular. Arayüz de komut satırı da bunu kullanır.
/// Anahtar yalnız Anahtar Zinciri'ne yazılır; hiçbir yere günlüklenmez.
enum AyarIceAktar {
    /// Dosya içeriği hatası ya da G/Ç hatası; iletiler sakindir ve anahtarı içermez.
    enum Hata: Error, Equatable, LocalizedError {
        case dosya(AyarDosyasi.Hata)
        case okunamadi
        case anahtarZinciri

        var errorDescription: String? {
            switch self {
            case .dosya(let h): h.errorDescription
            case .okunamadi: "Dosya açılamadı."
            case .anahtarZinciri: "Anahtar Zinciri'ne yazılamadı."
            }
        }
    }

    /// Başarıda uygulanan değerleri döndürür. Anahtar yazılamazsa adres ve sınırlar da yazılmaz.
    /// Dosya silinmez.
    static func iceAktar(_ url: URL) -> Result<AyarDosyasi, Hata> {
        let veri: Data
        switch oku(url) {
        case .success(let d): veri = d
        case .failure(let h): return .failure(h)
        }
        let dosya: AyarDosyasi
        do { dosya = try AyarDosyasi.coz(veri) } catch let h as AyarDosyasi.Hata {
            return .failure(.dosya(h))
        } catch { return .failure(.dosya(.bozuk)) }

        if let anahtar = dosya.anahtar {
            do { try AnahtarZinciri.yaz(anahtar) } catch { return .failure(.anahtarZinciri) }
        }
        var ayar = Ayarlar.oku()
        if let adres = dosya.adres { ayar.adres = adres }
        if let e = dosya.eszamanli { ayar.eszamanli = e }
        if let s = dosya.gunlukSinir { ayar.gunlukSinir = s }
        ayar.yaz()
        return .success(dosya)
    }

    /// İçe aktarılan ayar dosyasını siler (yalnız kullanıcı "Dosyayı sil"e basınca): anahtar düz metin olarak
    /// diskte kalmasın. Yalnız verilen normal dosya silinir; klasör, eksik dosya ya da dosya olmayan adres false.
    static func dosyayiSil(_ url: URL) -> Bool {
        guard url.isFileURL else { return false }
        let erisim = url.startAccessingSecurityScopedResource()
        defer { if erisim { url.stopAccessingSecurityScopedResource() } }
        var klasor: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &klasor), !klasor.boolValue else {
            return false
        }
        do {
            try FileManager.default.removeItem(at: url)
            return true
        } catch {
            return false
        }
    }

    /// En çok sınır + 1 bayt okunur; büyük dosya belleğe tümüyle alınmaz.
    private static func oku(_ url: URL) -> Result<Data, Hata> {
        let erisim = url.startAccessingSecurityScopedResource()
        defer { if erisim { url.stopAccessingSecurityScopedResource() } }
        guard let tutamak = try? FileHandle(forReadingFrom: url) else { return .failure(.okunamadi) }
        defer { try? tutamak.close() }
        guard let veri = try? tutamak.read(upToCount: AyarDosyasi.enBuyukBoyut + 1) else {
            return .failure(.okunamadi)
        }
        return .success(veri)
    }
}
#endif
