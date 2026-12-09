#if os(macOS)
import Foundation
import PlaatjeCore

// Kitaplık'ın arayüzsüz mantığı: kapak seçimi, dosya bırakma ve kaynak satırı.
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

/// Dosya bırakma kuralları.
enum DosyaBirakma {
    static let uzantilar: Set<String> = ["txt", "text", "md", "markdown"]
    /// Bir okuma metni için fazlasıyla yeterli; daha büyüğü büyük olasılıkla metin değildir.
    static let enBuyukBayt = 2_000_000

    static func kabulEdilir(_ url: URL) -> Bool {
        url.isFileURL && uzantilar.contains(url.pathExtension.lowercased())
    }

    static func markdownMu(_ url: URL) -> Bool {
        ["md", "markdown"].contains(url.pathExtension.lowercased())
    }
}

/// Kart altındaki kaynak satırı: "Dosya · 9 Ara · 2 sayfa". Tarih bu yıldansa yılsız yazılır.
func kaynakSatiri(_ metin: Metin, simdi: Date = Date(), takvim: Calendar = .current) -> String {
    let kaynak: String
    switch metin.kaynak {
    case .yapistirma: kaynak = "Yapıştırılan metin"
    case .dosya: kaynak = "Dosya"
    case .baglanti: kaynak = "Web bağlantısı"
    }
    let bicim = DateFormatter()
    bicim.locale = Locale(identifier: "tr_TR")
    bicim.calendar = takvim
    bicim.timeZone = takvim.timeZone
    let ayniYil = takvim.component(.year, from: metin.eklenme) == takvim.component(.year, from: simdi)
    bicim.setLocalizedDateFormatFromTemplate(ayniYil ? "dMMM" : "dMMMy")
    return "\(kaynak) · \(bicim.string(from: metin.eklenme)) · \(metin.sayfalar.count) sayfa"
}
#endif
