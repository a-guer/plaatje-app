import Foundation
import Testing
@testable import PlaatjeCore

@Suite struct CizimIstemiTests {
    @Test func ayristirmaAlanlari() throws {
        let c = try CizimIstemi.ayristir("TEKNIK: parcalar\nSAHNE: hasta yatağı olan ev\nKOPRU: yok\n<svg viewBox=\"0 0 512 512\"><rect width=\"1\" height=\"1\"/></svg>")
        #expect(c.teknik == "parcalar")
        #expect(c.sahne == "hasta yatağı olan ev")
        #expect(c.kopru == nil)
        #expect(c.svg.contains("<rect"))
    }

    @Test func kopruOkunur() throws {
        let c = try CizimIstemi.ayristir("TEKNIK: nesne\nSAHNE: s\nKOPRU: kaçak\n```svg\n<svg viewBox=\"0 0 1 1\"><g/></svg>\n```")
        #expect(c.kopru == "kaçak")
    }

    @Test func kopruBosNil() throws {
        let c = try CizimIstemi.ayristir("TEKNIK: nesne\nSAHNE: s\nKOPRU:\n<svg viewBox=\"0 0 1 1\"><g/></svg>")
        #expect(c.kopru == nil)
    }

    @Test func svgIcindekiKopruYazisiSayilmaz() throws {
        let c = try CizimIstemi.ayristir("TEKNIK: nesne\nSAHNE: s\n<svg viewBox=\"0 0 1 1\"><g id=\"KOPRU: x\"/></svg>")
        #expect(c.kopru == nil)
    }

    @Test func svgYoksaBicim() {
        #expect(throws: YZHatasi.bicim) {
            try CizimIstemi.ayristir("TEKNIK: nesne\nSAHNE: s\nKOPRU: yok\n<svg viewBox=\"0 0 512 512\"><rect width=\"1\"")
        }
    }

    @Test func svgTemizlenerekGelir() throws {
        let c = try CizimIstemi.ayristir("TEKNIK: nesne\nSAHNE: s\nKOPRU: yok\n<svg viewBox=\"0 0 1 1\"><script>x()</script><rect width=\"1\"/></svg>")
        #expect(!c.svg.contains("script"))
    }

    @Test func temizlenemezseBicim() {
        #expect(throws: YZHatasi.bicim) {
            try CizimIstemi.ayristir("TEKNIK: nesne\nSAHNE: s\n<svg><rect/></svg>")
        }
    }

    @Test func tarzMetniBirebir() {
        #expect(CizimTarzi.kelime.hasPrefix("Sen bir dil öğrenme uygulaması için görsel hafıza illüstrasyonları çizen bir illüstratörsün."))
        #expect(CizimTarzi.kelime.contains(#"viewBox="0 0 512 512""#))
        #expect(CizimTarzi.kelime.hasSuffix("<svg ...>...</svg>"))
        #expect(CizimTarzi.parca.hasPrefix("Sen bir dil öğrenme"))
        #expect(CizimTarzi.parca.contains("PARÇASININ"))
        #expect(!CizimTarzi.parca.contains("Önce kelimeye"))
        #expect(CizimTarzi.parca.contains("Çizim kuralları (hepsi zorunlu):"))
    }

    private func fnv1a(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return h
    }

    @Test func tarzMetniParmakIzi() {
        // ciz-deneme.py'deki STYLE/PARCA'dan hesaplanan UTF-8 bayt sayısı ve FNV-1a 64.
        #expect(CizimTarzi.kelime.utf8.count == 1722)
        #expect(fnv1a(CizimTarzi.kelime) == 0xda2726aafce5a75b)
        #expect(CizimTarzi.parca.utf8.count == 1318)
        #expect(fnv1a(CizimTarzi.parca) == 0xc421718ae570667f)
    }

    @Test func kelimeIstegi() {
        let i = CizimIstemi.kelimeIstegi(anahtar: KelimeAnahtari(lemma: "ziekenhuis", anlamNo: 0), anlam: "hastane")
        #expect(i.model == "claude-opus-5-5")
        #expect(i.maxTokens == 16000)
        #expect(i.efor == "medium")
        #expect(i.dusunme == false)
        #expect(i.jsonSema == nil)
        #expect(i.system == CizimTarzi.kelime)
        #expect(i.kullanici == #"Kelime: "ziekenhuis" (anlamı: hastane)"#)
    }

    @Test func kareTarziParmakIzi() {
        // ciz-deneme.py'deki PANEL (STYLE'dan ast ile okunup betiğin iki replace'i uygulanarak).
        #expect(CizimTarzi.kare.utf8.count == 1310)
        #expect(fnv1a(CizimTarzi.kare) == 0xe8b3c5ee42c9bc2e)
        #expect(CizimTarzi.kare.contains(#"viewBox="0 0 512 384""#))
        #expect(!CizimTarzi.kare.contains(#"viewBox="0 0 512 512""#))
        #expect(!CizimTarzi.kare.contains("Zeminde yumuşak"))
        #expect(CizimTarzi.kare.contains("Ana karakter Ayşe"))
        #expect(CizimTarzi.kare.hasSuffix("<svg ...>...</svg>"))
    }

    @Test func kareIstegi() {
        let sahneler = ["Ayşe bisiklete biniyor.", "Yağmur başlıyor.", "Ayşe yağmurluğunu giyiyor.", "Ayşe ıslak ama gülüyor."]
        let i = CizimIstemi.kareIstegi(sahneler: sahneler, no: 2)
        #expect(i.model == "claude-opus-5-5")
        #expect(i.maxTokens == 16000)
        #expect(i.efor == "medium")
        #expect(i.dusunme == false)
        #expect(i.jsonSema == nil)
        #expect(i.system == CizimTarzi.kare)
        #expect(i.kullanici == """
            Kare: Yağmur başlıyor.

            Hikâyenin dört karesi (yalnız süreklilik için; yalnız yukarıdaki kareyi çiz):
            1. Ayşe bisiklete biniyor.
            2. Yağmur başlıyor.
            3. Ayşe yağmurluğunu giyiyor.
            4. Ayşe ıslak ama gülüyor.
            """)
    }

    @Test func kareOrani() throws {
        let oran = try #require(CizimIstemi.viewBoxOrani(#"<svg viewBox="0 0 512 384">"#))
        #expect(abs(oran - 512.0 / 384.0) < 0.0001)
        #expect(CizimIstemi.viewBoxOrani(#"<svg viewBox="0,0,512,384">"#) == oran)
        #expect(CizimIstemi.viewBoxOrani(#"<svg xmlns="http://www.w3.org/2000/svg" viewBox=' 0  0 512 384 '><g/></svg>"#) == oran)
        #expect(CizimIstemi.viewBoxOrani(#"<svg width="10"><g/></svg>"#) == nil)
        #expect(CizimIstemi.viewBoxOrani(#"<svg viewBox="0 0 512 0">"#) == nil)
        #expect(CizimIstemi.viewBoxOrani(#"<svg viewBox="0 0 512">"#) == nil)
        #expect(CizimIstemi.viewBoxOrani(#"<svg viewBox="0 0 a 384">"#) == nil)
        // Yalnız kök öğe sayılır.
        #expect(CizimIstemi.viewBoxOrani(#"<svg><svg viewBox="0 0 512 384"/></svg>"#) == nil)

        let ust = "TEKNIK: nesne\nSAHNE: s\nKOPRU: yok\n"
        #expect(throws: YZHatasi.bicim) {
            try CizimIstemi.kareAyristir(ust + #"<svg viewBox="0 0 512 512"><rect width="1" height="1"/></svg>"#)
        }
        let c = try CizimIstemi.kareAyristir(ust + #"<svg viewBox="0 0 512 384"><rect width="1" height="1"/></svg>"#)
        #expect(c.svg.contains("<rect"))
        #expect(c.sahne == "s")
    }

    @Test func parcaIstegi() {
        let i = CizimIstemi.parcaIstegi(anahtar: "ziek", anlam: "hasta")
        #expect(i.model == "claude-opus-5-5")
        #expect(i.system == CizimTarzi.parca)
        #expect(i.kullanici == #"Parça: "ziek" (anlamı: hasta)"#)
    }
}
