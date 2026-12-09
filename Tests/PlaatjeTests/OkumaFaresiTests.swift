#if os(macOS)
import Testing
@testable import Plaatje

/// Okuma ekranındaki fare: 0,6 sn bekleyince baloncuk, tıklayınca iptal, sözcük ile resmi arası
/// geçişte kopuş yok. Süreler sınamada kısaltılır.
@MainActor
@Suite struct OkumaFaresiTests {
    private func fare() -> OkumaFaresi { OkumaFaresi(bekleme: .milliseconds(60), ayrilis: .milliseconds(30)) }
    private func bekle(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
    /// Olması gereken bir şeyi en çok 2 sn bekler: yüklü CI makinesinde ana aktör geç kalabilir
    /// (sabit 150 ms beklemeler Intel koşucuda ara sıra yetmiyordu). Olmaması gerekenler sabit bekler.
    private func gelene(_ kosul: () -> Bool) async {
        for _ in 0..<200 where !kosul() { await bekle(10) }
    }

    @Test func resimliSozcukteBekleyinceBaloncukAcilir() async {
        let f = fare()
        f.sozcuk(3, true, resimli: true)
        #expect(f.ustunde == 3 && f.baloncuk == nil)
        await gelene { f.baloncuk == 3 }
        #expect(f.baloncuk == 3)
    }

    @Test func kartAcilincaBaloncukKapanirVeYenidenAcilmaz() async {
        let f = fare()
        f.sozcuk(3, true, resimli: true)
        await gelene { f.baloncuk == 3 }
        #expect(f.baloncuk == 3)
        // Kart açıldı: fare sözcükte kalsa da baloncuk kapanır, bekleyen açılış da iptal.
        f.kapat()
        #expect(f.baloncuk == nil)
        await bekle(150)
        #expect(f.baloncuk == nil)
        // Fare ayrılıp yeniden gelince normal davranış.
        f.sozcuk(3, false, resimli: true)
        await bekle(80)
        f.sozcuk(3, true, resimli: true)
        await gelene { f.baloncuk == 3 }
        #expect(f.baloncuk == 3)
    }

    @Test func resimsizSozcukteBaloncukYok() async {
        let f = fare()
        f.sozcuk(4, true, resimli: false)
        await bekle(150)
        #expect(f.ustunde == 4 && f.baloncuk == nil)
    }

    @Test func tiklamaBekleyenBaloncuguIptalEder() async {
        let f = fare()
        f.sozcuk(3, true, resimli: true)
        await bekle(20)
        f.tiklandi(3)
        await bekle(150)
        #expect(f.baloncuk == nil)
        // Ayrılıp yeniden gelince yine açılır.
        f.sozcuk(3, false, resimli: true)
        await bekle(80)
        f.sozcuk(3, true, resimli: true)
        await gelene { f.baloncuk == 3 }
        #expect(f.baloncuk == 3)
    }

    @Test func sozcuktenResmeGecisKopmaz() async {
        let f = fare()
        f.sozcuk(3, true, resimli: true)
        await gelene { f.baloncuk == 3 }
        #expect(f.baloncuk == 3)
        f.sozcuk(3, false, resimli: true)
        f.resim(3, true)
        await bekle(80)
        #expect(f.ustunde == 3 && f.baloncuk == 3)
        f.resim(3, false)
        await gelene { f.ustunde == nil && f.baloncuk == nil }
        #expect(f.ustunde == nil && f.baloncuk == nil)
    }

    @Test func degisiklikSayfayaBildirilir() async {
        // Görünümler fare nesnesini değil, sayfanın durumunu okur: her değişiklik bildirilmeli.
        let f = fare()
        var son: (Int?, Int?) = (nil, nil)
        var sayi = 0
        f.degisti = { son = ($0, $1); sayi += 1 }
        f.sozcuk(3, true, resimli: true)
        #expect(son.0 == 3 && son.1 == nil)
        await gelene { son.1 == 3 }
        #expect(son.0 == 3 && son.1 == 3)
        f.tiklandi(3)
        #expect(son.1 == nil)
        let once = sayi
        f.sozcuk(3, true, resimli: true)   // aynı durum: yeni bildirim yok
        #expect(sayi == once)
        f.sabitle(8)
        #expect(son.1 == 8)
    }

    @Test func sabitBaloncukFareyleKapanmaz() async {
        // Ekran görüntüsü: baloncuk sabit; imleç pencerede bir sözcüğe girip çıksa da açık kalır.
        let f = fare()
        f.sabitle(5)
        #expect(f.baloncuk == 5)
        f.sozcuk(9, true, resimli: true)
        await bekle(150)
        f.sozcuk(9, false, resimli: true)
        await bekle(80)
        f.tiklandi(9)
        #expect(f.baloncuk == 5)
    }

    @Test func baskaSozcugeGecinceBaloncukKapanir() async {
        let f = fare()
        f.sozcuk(3, true, resimli: true)
        await gelene { f.baloncuk == 3 }
        f.sozcuk(3, false, resimli: true)
        f.sozcuk(7, true, resimli: true)
        #expect(f.ustunde == 7 && f.baloncuk == nil)
        await gelene { f.baloncuk == 7 }
        #expect(f.baloncuk == 7)
    }
}
#endif
