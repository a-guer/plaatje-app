import Foundation

public struct KonusmaIstegi: Equatable, Sendable {
    public let metin: String
    public let oturum: UInt64
}

/// Dinle düğmesinin ad ve simgesi (R3-25, R3-30).
public func dinleDugmesi(_ d: Dinleme.Durum) -> (ad: String, simge: String) {
    switch d {
    case .durgun: ("Dinle", "speaker.wave.2")
    case .okunuyor: ("Duraklat", "pause.fill")
    case .duraklatildi: ("Devam et", "play.fill")
    }
}

/// Oturumlu dinleme durum makinesi. Konuşma motorunun geri çağrıları oturum numarası taşır; eski
/// (durdurulmuş, duraklatılmış ya da yenisiyle değiştirilmiş) oturumun geç gelen çağrıları yok sayılır.
public struct Dinleme: Equatable, Sendable {
    public enum Durum: Equatable, Sendable { case durgun, okunuyor, duraklatildi }

    public private(set) var durum: Durum = .durgun
    /// Okunan sözcüğün belirteç sırası.
    public private(set) var okunan: Int?

    private var sayac: UInt64 = 0
    private var guncel: UInt64?
    private var harita = KonusmaHaritasi(belirtecler: [])
    private var baslangic = 0

    public init() {}

    private mutating func yeniOturum(_ belirtecler: [Belirtec], _ bas: Int) -> KonusmaIstegi? {
        let h = KonusmaHaritasi(belirtecler: belirtecler, baslangic: bas)
        guard h.sozcukVar else { return nil }
        sayac += 1
        guncel = sayac
        harita = h
        baslangic = min(max(bas, 0), belirtecler.count)
        durum = .okunuyor
        return KonusmaIstegi(metin: h.metin, oturum: sayac)
    }

    /// `baslangic` belirtecinden yeni oturum başlatır. Sözcük yoksa `nil` döner, durum değişmez.
    public mutating func basla(belirtecler: [Belirtec], baslangic: Int) -> KonusmaIstegi? {
        guard let istek = yeniOturum(belirtecler, baslangic) else { return nil }
        okunan = nil
        return istek
    }

    public mutating func aralik(oturum: UInt64, utf16Konum: Int, uzunluk: Int) {
        guard durum == .okunuyor, oturum == guncel,
              let sira = harita.belirtec(utf16Konum: utf16Konum, uzunluk: uzunluk) else { return }
        okunan = sira
    }

    public mutating func bitti(oturum: UInt64) {
        guard oturum == guncel else { return }
        durum = .durgun
        okunan = nil
        guncel = nil
    }

    /// Okunan korunur; duraklatılan oturumun sonraki geri çağrıları yok sayılır.
    public mutating func duraklat() {
        guard durum == .okunuyor else { return }
        durum = .duraklatildi
        guncel = nil
    }

    /// Yalnız duraklatılmışken: okunan sözcükten (yoksa önceki başlangıçtan) yeni oturum. Okunacak
    /// sözcük kalmadıysa `nil` döner ve dinleme durgun olur.
    public mutating func devam(belirtecler: [Belirtec]) -> KonusmaIstegi? {
        guard durum == .duraklatildi else { return nil }
        let bas = okunan ?? baslangic
        guard let istek = yeniOturum(belirtecler, bas) else {
            durdur()
            return nil
        }
        return istek
    }

    public mutating func durdur() {
        durum = .durgun
        okunan = nil
        guncel = nil
    }
}
