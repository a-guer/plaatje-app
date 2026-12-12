#if os(macOS)
import Foundation
import PlaatjeCore

/// Açık kelime kartının isteği.
struct KartIstegi: Equatable, Sendable {
    let anahtar: KelimeAnahtari
    let tur: SozcukTuru
    let cumle: String
    /// Tür çözümlenmiş sayfadan geldi mi (K14).
    let cozumlu: Bool
}

/// Bağlantı geri gelince (ağ yolu açıldı, kuyrukta bir çizim başardı ya da geri çekilen bekleme doldu)
/// bağlantı yüzünden yarım kalan işlerin kendiliğinden yeniden denenmesi (tasarım §5.4).
enum BaglantiDonusu {
    /// Açık kart bağlantı yüzünden boş kaldıysa aynı istekle yeniden denenir.
    static func kartYenilenir(acikKart: KelimeAnahtari?, istek: KartIstegi?, hata: KartHatasi?) -> Bool {
        guard let acikKart, let istek, istek.anahtar == acikKart else { return false }
        return hata == .baglanti
    }

    /// Kart hatasından sonra kendiliğinden yeniden denemeye kadar bekleme (kuyruğun yoklamasıyla aynı
    /// geri çekilme: 15 sn → 60 sn → 5 dk). Yalnız bağlantı hatasında; diğerlerinde nil.
    static func kartBeklemesi(_ hata: KartHatasi, adim: Int) -> Duration? {
        hata == .baglanti ? GeriCekilme.aralik(adim) : nil
    }
}
#endif
