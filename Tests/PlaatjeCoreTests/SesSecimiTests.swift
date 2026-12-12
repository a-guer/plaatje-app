import Testing
@testable import PlaatjeCore

private func ses(_ id: String, _ dil: String, _ k: SesKalitesi) -> SesBilgisi {
    SesBilgisi(id: id, ad: id, dil: dil, kalite: k)
}

@Suite struct SesSecimiTests {
    @Test func siralama() {
        let s = [ses("a", "nl-BE", .premium), ses("b", "nl-NL", .varsayilan),
                 ses("c", "en-US", .premium), ses("d", "nl-NL", .premium)]
        #expect(SesSecimi.hollandacaSesler(s).map(\.id) == ["d", "b", "a"])
    }

    @Test func tercihKorunur() {
        let s = [ses("a", "nl-NL", .premium), ses("b", "nl-NL", .varsayilan), ses("c", "en-US", .premium)]
        #expect(SesSecimi.sec(s, tercih: "b")?.id == "b")
        #expect(SesSecimi.sec(s, tercih: "c")?.id == "a")
        #expect(SesSecimi.sec(s, tercih: nil)?.id == "a")
        #expect(SesSecimi.sec([ses("c", "en-US", .premium)], tercih: nil) == nil)
    }

    @Test func sesYoksaRehber() {
        #expect(SesSecimi.rehber([ses("c", "en-US", .premium)]) == .sesYok)
        #expect(SesSecimi.rehber([]) == .sesYok)
        #expect(SesSecimi.rehber([ses("a", "nl-NL", .varsayilan)]) == .dahaIyisiVar)
        #expect(SesSecimi.rehber([ses("a", "nl-NL", .gelismis)]) == nil)
        #expect(SesSecimi.rehber([ses("a", "nl-NL", .varsayilan), ses("b", "nl-BE", .premium)]) == nil)

        #expect(SesRehberi.sesYok.baslik == "Hollandaca ses yüklü değil")
        #expect(SesRehberi.sesYok.metin == "Dinlemek için Mac'ine bir Hollandaca ses indir. Bir kez yapılır, birkaç dakika sürer.")
        #expect(SesRehberi.dahaIyisiVar.baslik == "Daha doğal bir ses var")
        #expect(SesRehberi.dahaIyisiVar.metin == "Şu anki Hollandaca ses basit kalitede. Geliştirilmiş ya da Premium bir ses çok daha doğal okur.")
        let adimlar = ["Sistem Ayarları'nı aç", "Erişilebilirlik › Seslendirilen İçerik",
                       "Sistem sesi › Sesleri Yönet…", "Nederlands (Nederland) altından bir ses indir; Premium en doğalıdır"]
        #expect(SesRehberi.sesYok.adimlar == adimlar)
        #expect(SesRehberi.dahaIyisiVar.adimlar == adimlar)
        // Rehber başlığının simgesi (görünüm karar vermez).
        #expect(SesRehberi.sesYok.simge == "speaker.slash")
        #expect(SesRehberi.dahaIyisiVar.simge == "waveform")
        #expect(SesKalitesi.varsayilan.ad == "Basit")
        #expect(SesKalitesi.gelismis.ad == "Geliştirilmiş")
        #expect(SesKalitesi.premium.ad == "Premium")
        #expect(SesKalitesi.varsayilan < SesKalitesi.premium)
    }

    @Test func hizlar() {
        #expect(KonusmaHizi.yavas.oran == 0.42)
        #expect(KonusmaHizi.normal.oran == 0.5)
        #expect(KonusmaHizi.varsayilan == .yavas)
        #expect(KonusmaHizi.yavas.ad == "Yavaş")
        #expect(KonusmaHizi.normal.ad == "Normal")
    }
}
