import Foundation
import Testing
@testable import PlaatjeCore

/// `KartNotu` ve `KartEylemi` çekirdekte (R4-15): `KartMantigiTests`'teki beklentiler aynen, Linux'ta da koşar.
@Suite struct KartNotuTests {
    @Test func notMetinleriTasarimdakiGibi() {
        #expect(KartNotu.baglantiYok.metin == "Bağlantı yok, gelince çizerim")
        #expect(KartNotu.anahtarHatali.metin == "Ayarlar'daki anahtarı kontrol et")
        #expect(KartNotu.yarin.metin == "Bugünlük çizim hakkı doldu, yarın çizerim")
        #expect(KartNotu.cizilemedi.metin == "Bu sefer çizemedim")
        #expect(KartNotu.anahtarHatali.eylem == .ayarlariAc)
        #expect(KartNotu.cizilemedi.eylem == .yenidenDene)
        #expect(KartNotu.baglantiYok.eylem == nil && KartNotu.yarin.eylem == nil)
        // Adres sorunu anahtar sorunu değildir: kendi sakin notu.
        #expect(KartNotu.ayarHatali.metin == "Ayarlar'daki sunucu adresini kontrol et")
        #expect(KartNotu.ayarHatali.eylem == .ayarlariAc)
        #expect(!KartNotu.ayarHatali.metin.contains("anahtar"))
        // 429: bağlantı yok değil, sunucu meşgul.
        #expect(KartNotu.yogun.metin == "Sunucu şu an yoğun, biraz sonra çizerim")
        #expect(KartNotu.yogun.eylem == nil)
        #expect(KartEylemi.ayarlariAc.metin == "Ayarlar'ı aç")
        #expect(KartEylemi.yenidenDene.metin == "Yeniden dene")
    }

    @Test func turBekleniyorNotu() {
        #expect(KartNotu.turBekleniyor.metin == "Tür belli olunca çizerim")
        #expect(KartNotu.turBekleniyor.simge == "ellipsis.circle")
        #expect(KartNotu.turBekleniyor.eylem == nil)
    }
}
