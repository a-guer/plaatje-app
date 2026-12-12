import Foundation

public enum WebSonucu: Equatable, Sendable {
    case metin(baslik: String?, metin: String, adres: URL)
}

/// İndir → ayıkla → (güven düşükse Haiku blok seçimi) → sonuç. Metin her zaman yerel bloklardan, başlık her
/// zaman sayfanın kendisinden (`WebAyiklama.baslik`) kurulur; model hiçbir cümle ya da başlık yazamaz.
public enum WebIceAlma {
    /// Bundan kısa metin okunacak metin sayılmaz.
    static let enAzSozcuk = 30

    public static func al(_ url: URL, tasiyici: WebTasiyici, gonderici: MesajGonderici?) async throws(IceAlmaHatasi)
        -> WebSonucu {
        let (icerik, son) = try await WebIndirici.indir(url, tasiyici: tasiyici)
        let baslik: String?
        let metin: String
        switch icerik {
        case .duz(let duz):
            baslik = nil
            metin = duz.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        case .html(let html):
            let a = HTMLAyiklayici.ayikla(html)
            baslik = a.baslik
            if !a.guvenli, !a.bloklar.isEmpty, let gonderici, let secilen = await haikuSecimi(a.bloklar, gonderici) {
                let haikuMetni = HTMLAyiklayici.metin(bloklar: a.bloklar, secilen: secilen, baslik: a.baslik)
                // Haiku'nun seçimi okunacak kadar değilse sezgisel seçim kalır.
                metin = sozcukSayisi(haikuMetni) >= enAzSozcuk ? haikuMetni : a.metin
            } else {
                metin = a.metin
            }
        }
        guard sozcukSayisi(metin) >= enAzSozcuk else { throw .metinYok }
        return .metin(baslik: baslik, metin: metin, adres: son)
    }

    /// Haiku'nun seçtiği blok numaraları; her hatada (bağlantı, biçim, iptal…) sessizce `nil`.
    private static func haikuSecimi(_ bloklar: [MetinBlogu], _ gonderici: MesajGonderici) async -> [Int]? {
        let gosterilen = min(bloklar.count, WebTemizlemeIstemi.enFazlaBlok)
        return try? await bicimdeBirKezDene(gonderici: gonderici, istek: WebTemizlemeIstemi.istek(bloklar: bloklar)) {
            (m: String) throws(YZHatasi) -> [Int] in
            try WebTemizlemeIstemi.ayristir(m, blokSayisi: gosterilen)
        }
    }
}
