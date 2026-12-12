#if os(macOS)
import Foundation
import PlaatjeCore

// Kitaplık'ın arayüzsüz mantığı: kapak seçimi, dosya ve bağlantı bırakma ve kaynak satırı.
// SwiftUI'ye bağlı değildir; Linux'ta ayrı bir paketle de sınanır.

/// Kapak resimleri: metnin ilk sayfasında çizimi olan ilk `enFazla` kelimenin güncel çizimi.
/// Okuma ekranıyla aynı kuralı izler (`resimliMetin`): işlev sözcükleri, özel adlar ve ayrık
/// parçacıklar resim taşımaz. Aynı kelime tekrar ederse bir kez sayılır.
func kapakResimleri(belirtecler: [Belirtec], cozum: SayfaCozumu?,
                    kelimeler: [KelimeAnahtari: KelimeKaydi], enFazla: Int = 3) -> [String] {
    guard cozum != nil, enFazla > 0 else { return [] }
    var gorulen = Set<String>()
    var sonuc: [String] = []
    for parca in resimliMetin(belirtecler: belirtecler, cozum: cozum, kelimeler: kelimeler) {
        guard let resim = parca.resim, gorulen.insert(resim).inserted else { continue }
        sonuc.append(resim)
        if sonuc.count == enFazla { break }
    }
    return sonuc
}

/// Kapak pastelinin sırası: metnin eklenme sırasındaki yeri (en eski 0). Liste indeksine
/// bağlı değildir; başa yeni metin eklenince eski kapaklar renk değiştirmez. Kitaplık
/// eklenmeye göre sıralı olduğundan komşu kartların sırası 1 farklıdır (renkler ayrı).
/// Aynı anda eklenenler kimliğe göre sıralanır, sonuç liste düzeninden bağımsızdır.
func kapakRenkSiralari(_ metinler: [Metin]) -> [UUID: Int] {
    let sirali = metinler.sorted {
        $0.eklenme != $1.eklenme ? $0.eklenme < $1.eklenme : $0.id.uuidString < $1.id.uuidString
    }
    var sonuc: [UUID: Int] = [:]
    for (i, m) in sirali.enumerated() { sonuc[m.id] = i }
    return sonuc
}

/// Depodaki ham sayfa çözümü; yoksa ya da çözülemezse nil.
func sayfaCozumu(_ veri: Data?) -> SayfaCozumu? {
    guard let veri else { return nil }
    return try? JSONDecoder().decode(SayfaCozumu.self, from: veri)
}

/// Bırakılan metin dosyasının içeriği. Sıra: UTF-8 (BOM atılır), BOM'lu UTF-16,
/// Windows-1252, Latin-1. Boş ya da NUL baytı içeren (ikili) veri nil döner.
func dosyaMetni(_ veri: Data) -> String? {
    guard !veri.isEmpty else { return nil }
    let bas = Array(veri.prefix(3))
    if bas.count >= 2, (bas[0] == 0xFF && bas[1] == 0xFE) || (bas[0] == 0xFE && bas[1] == 0xFF) {
        return String(data: veri, encoding: .utf16)
    }
    if bas == [0xEF, 0xBB, 0xBF] {
        return String(data: veri.dropFirst(3), encoding: .utf8)
    }
    if veri.contains(0) { return nil }
    if let metin = String(data: veri, encoding: .utf8) { return metin }
    if let metin = String(data: veri, encoding: .windowsCP1252) { return metin }
    return String(data: veri, encoding: .isoLatin1)
}

/// Markdown'ı okunur düz metne indirir: başlık işaretleri (`# `…`###### `) ve
/// `**`/`__` vurguları atılır. Geri kalanı olduğu gibi kalır.
func markdownSadelestir(_ md: String) -> String {
    md.components(separatedBy: "\n").map { satir -> String in
        var s = Substring(satir)
        let kare = s.prefix { $0 == "#" }.count
        if (1...6).contains(kare), s.dropFirst(kare).first == " " {
            s = s.dropFirst(kare).drop { $0 == " " }
        }
        return String(s).replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
    }.joined(separator: "\n")
}

/// Dosya bırakma kuralları: düz metin (`.txt`, `.md`) ve e-kitap (`.epub`; R4-3).
enum DosyaBirakma {
    static let uzantilar: Set<String> = ["txt", "text", "md", "markdown", "epub"]
    /// Bir okuma metni için fazlasıyla yeterli; daha büyüğü büyük olasılıkla metin değildir.
    static let enBuyukBayt = 2_000_000

    static func kabulEdilir(_ url: URL) -> Bool {
        url.isFileURL && uzantilar.contains(url.pathExtension.lowercased())
    }

    static func markdownMu(_ url: URL) -> Bool {
        ["md", "markdown"].contains(url.pathExtension.lowercased())
    }

    /// E-kitap mı: düz metin yoluna (2 MB sınırı) hiç girmez, `EpubOkuyucu`'ya gider.
    static func epubMu(_ url: URL) -> Bool {
        url.isFileURL && url.pathExtension.lowercased() == "epub"
    }

    /// Bırakılan şey dosya değil bir web bağlantısıysa (Safari'den sürüklenen adres) onun adresi; `file:` ve
    /// `http`/`https` dışındaki şemalarda nil. Adres `baglantiAdresi` kuralından geçer.
    static func webBaglantisi(_ url: URL) -> URL? {
        guard !url.isFileURL, let sema = url.scheme?.lowercased(), sema == "http" || sema == "https" else {
            return nil
        }
        return baglantiAdresi(url.absoluteString)
    }
}

/// Bırakılan e-kitabı okur ve `Metin`'e çevirir (ana aktör dışında çağrılır; K8): boyut önce denetlenir, 100 MB'tan
/// büyük dosya belleğe hiç alınmaz; veri bellekte `EpubOkuyucu`'dan geçer. Başlık OPF'den, yoksa dosya adından,
/// `metinBasligi`'nin 60 karakter kuralıyla (R4-19). Okunamayan dosya `.bozuk`, sayfasız kitap `.metinYok` olur.
func epubDosyasiniOku(_ url: URL, tarih: Date = Date()) -> Result<Metin, EpubHatasi> {
    guard let boyut = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return .failure(.bozuk) }
    guard boyut <= EpubOkuyucu.enBuyukDosya else { return .failure(.cokBuyuk) }
    guard let veri = try? Data(contentsOf: url) else { return .failure(.bozuk) }
    do throws(EpubHatasi) {
        let kitap = try EpubOkuyucu.oku(veri)
        let opf = kitap.baslik?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let ad = opf.isEmpty ? url.deletingPathExtension().lastPathComponent : opf
        guard let metin = epubMetni(kitap, baslik: metinBasligi(ad, enFazla: 60), tarih: tarih) else {
            return .failure(.metinYok)
        }
        return .success(metin)
    } catch {
        return .failure(error)
    }
}

/// Web bağlantısından gelen metnin kaynağı ("Kaynağı aç"): yalnız `http`/`https` adres; yoksa nil.
func kaynakAdresi(_ metin: Metin) -> URL? {
    guard let adres = metin.adres, let url = URL(string: adres), let sema = url.scheme?.lowercased(),
          sema == "http" || sema == "https", let sunucu = url.host(), !sunucu.isEmpty else { return nil }
    return url
}

/// Kart altındaki kaynak satırı: "Dosya · 9 Ara · 2 sayfa"; e-kitapta bölüm sayısıyla
/// "E-kitap · 9 Ara · 3 bölüm · 12 sayfa" (bölümsüz kayıtta bölüm parçası yok). Tarih bu yıldansa yılsız yazılır.
func kaynakSatiri(_ metin: Metin, simdi: Date = Date(), takvim: Calendar = .current) -> String {
    let kaynak: String
    switch metin.kaynak {
    case .yapistirma: kaynak = "Yapıştırılan metin"
    case .dosya: kaynak = "Dosya"
    case .baglanti: kaynak = "Web bağlantısı"
    case .epub: kaynak = kitapErisimMetni
    }
    let bicim = DateFormatter()
    bicim.locale = Locale(identifier: "tr_TR")
    bicim.calendar = takvim
    bicim.timeZone = takvim.timeZone
    let ayniYil = takvim.component(.year, from: metin.eklenme) == takvim.component(.year, from: simdi)
    bicim.setLocalizedDateFormatFromTemplate(ayniYil ? "dMMM" : "dMMMy")
    let bolum = metin.bolumler.map { " · \($0.count) bölüm" } ?? ""
    return "\(kaynak) · \(bicim.string(from: metin.eklenme))\(bolum) · \(metin.sayfalar.count) sayfa"
}
#endif
