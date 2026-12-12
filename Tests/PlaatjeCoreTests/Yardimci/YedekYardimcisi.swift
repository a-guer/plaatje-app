import Foundation
@testable import PlaatjeCore

/// Yedek testleri için boş bir üst klasör; kök (`Plaatje`) ve kardeşleri bunun içinde durur.
func yedekTestUstu() -> URL {
    let ust = FileManager.default.temporaryDirectory
        .appendingPathComponent("yedek-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: ust, withIntermediateDirectories: true)
    return ust
}

/// Klasördeki bütün düzenli dosyalar (gizliler dahil), `/` ayraçlı göreli yolla. Test edilen
/// `klasorDosyalari`'ndan bağımsızdır: karşılaştırmalar kodun kendi gezintisine güvenmez.
func yedekTestAgaci(_ kok: URL) -> [String: Data] {
    let fm = FileManager.default
    var sonuc: [String: Data] = [:]
    func gez(_ url: URL, _ onek: String) {
        for ad in (try? fm.contentsOfDirectory(atPath: url.path)) ?? [] {
            let alt = url.appendingPathComponent(ad)
            var dizin: ObjCBool = false
            guard fm.fileExists(atPath: alt.path, isDirectory: &dizin) else { continue }
            if dizin.boolValue { gez(alt, onek + ad + "/") }
            else { sonuc[onek + ad] = (try? Data(contentsOf: alt)) ?? Data("OKUNAMADI".utf8) }
        }
    }
    gez(kok, "")
    return sonuc
}

/// Ağacı diske yazar (ara klasörler dahil).
func yedekTestAgaciYaz(_ agac: [String: Data], _ kok: URL) throws {
    for (yol, veri) in agac {
        let url = kok.appendingPathComponent(yol)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try veri.write(to: url)
    }
}

/// Ağaçtan bir yedek (doğrulanmış biçimde: yollar sıralı).
func yedekTestYedegi(_ agac: [String: Data], ayarlar: YedekAyarlari = YedekAyarlari(),
                     tarih: Date = Date(timeIntervalSince1970: 1_796_000_000)) -> Yedek {
    Yedek(bicim: YedekBicimi.bicimAdi, surum: YedekBicimi.surum, uygulamaSurumu: "test",
          tarih: tarih, ayarlar: ayarlar,
          dosyalar: agac.keys.sorted().map { YedekDosyasi(yol: $0, veri: agac[$0]!) })
}

let yedekTestAyarlari = YedekAyarlari(
    adres: "http://127.0.0.1:8317", eszamanli: 2, gunlukSinir: 30, taramaDurumu: .atlandi,
    okumaYaziBoyutu: 20, sesKimligi: "com.apple.voice.premium.nl-NL.Xander", konusmaHizi: .yavas)

func yedekTestUTC() -> Calendar {
    var t = Calendar(identifier: .gregorian)
    t.timeZone = TimeZone(identifier: "UTC")!
    return t
}

/// İşaret dosyasını testte elle yazar (kodun kodlayıcısıyla). Hazırlık özeti verilmezse var olan
/// işaretinki korunur (`hazirla`'nın yazdığı işaretin aşaması değiştirilir).
func yedekTestIsaretiYaz(_ asama: GeriYukleme.Isaret.Asama, kok: URL, guvenlikYedegi: String? = nil,
                         ayarlar: YedekAyarlari = yedekTestAyarlari, hazirlikOzeti: String? = nil) throws {
    let m = GeriYukleme.Isaret(asama: asama, tarih: Date(timeIntervalSince1970: 1_796_000_000),
                               ayarlar: ayarlar, guvenlikYedegi: guvenlikYedegi,
                               hazirlikOzeti: hazirlikOzeti ?? yedekTestIsareti(kok: kok)?.hazirlikOzeti)
    try YedekBicimi.kodlayici().encode(m).write(to: GeriYukleme.isaret(kok: kok))
}

func yedekTestIsareti(kok: URL) -> GeriYukleme.Isaret? {
    guard let veri = try? Data(contentsOf: GeriYukleme.isaret(kok: kok)) else { return nil }
    return try? YedekBicimi.cozucu().decode(GeriYukleme.Isaret.self, from: veri)
}

func yedekTestVarMi(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

/// Güvenlik klasöründeki yedek dosyalarının çözülmüş ağaçları.
func yedekTestGuvenlikAgaclari(kok: URL) -> [[String: Data]] {
    let klasor = GeriYukleme.guvenlikKlasoru(kok: kok)
    let adlar = ((try? FileManager.default.contentsOfDirectory(atPath: klasor.path)) ?? []).sorted()
    return adlar.compactMap { ad in
        guard let veri = try? Data(contentsOf: klasor.appendingPathComponent(ad)),
              let y = try? YedekBicimi.coz(veri) else { return nil }
        return Dictionary(uniqueKeysWithValues: y.dosyalar.map { ($0.yol, $0.veri) })
    }
}

struct YedekTestDiskDolu: Error {}
