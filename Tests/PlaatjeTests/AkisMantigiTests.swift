#if os(macOS)
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
import PlaatjeCore
import Testing
@testable import Plaatje

@Suite struct AkisOgeleriTests {
    private func ogeler(_ metin: String, baslik: String? = nil) -> [AkisOgesi] {
        akisOgeleri(resimliMetin(belirtecler: belirtecle(metin), cozum: nil, kelimeler: [:]), baslik: baslik)
    }

    private func ozet(_ o: [AkisOgesi]) -> [String] {
        o.map { o in
            switch o.tur {
            case .sozcuk: return o.metin
            case .noktalama: return "[\(o.metin)]"
            case .bosluk: return "_"
            case .yapisikBosluk: return "~"
            case .paragraf: return "¶"
            }
        }
    }

    @Test func sozcukVeBoslukAyrilir() {
        #expect(ozet(ogeler("Het regent. Tim pakt")) == ["Het", "_", "regent", "[.]", "_", "Tim", "_", "pakt"])
    }

    @Test func sozcukOgesiParcaSirasiniTasir() {
        let o = ogeler("Het regent")
        #expect(o[0].parca == 0)
        #expect(o[2].parca == 2)
        #expect(o[1].parca == nil)
    }

    @Test func acilanTirnakSonrakiSozcugeYapisir() {
        // „ ile Wie arasında boşluk yok: kırılma fırsatı yalnız noktadan sonraki boşlukta.
        #expect(ozet(ogeler("toe. „Wie durft?\" vraagt hij.")) ==
                ["toe", "[.]", "_", "[„]", "Wie", "_", "durft", "[?\"]", "_", "vraagt", "_", "hij", "[.]"])
    }

    @Test func tekBasinaNoktalamaOncekineYapisir() {
        // Boşluklar arasındaki tire satır başlatamaz: önündeki boşluk kırılmaz olur.
        #expect(ozet(ogeler("hij — en zij")) == ["hij", "~", "[—]", "_", "en", "_", "zij"])
    }

    @Test func paragrafVeTekSatirSonu() {
        #expect(ozet(ogeler("droog.\n\nIn de\nklas")) == ["droog", "[.]", "¶", "In", "_", "de", "_", "klas"])
        #expect(ozet(ogeler("a\n \n\nb")) == ["a", "¶", "b"])
    }

    @Test func sayiKutudur() {
        let o = ogeler("in 3 stappen")
        #expect(ozet(o) == ["in", "_", "3", "_", "stappen"])
        #expect(o[2].tur == .sozcuk && o[2].parca == 2)
    }

    @Test func basliktakiIlkParagrafAtlanir() {
        let metin = "Een natte maandag\n\nHet regent."
        #expect(ozet(ogeler(metin, baslik: "Een natte maandag")) == ["Het", "_", "regent", "[.]"])
        // Başlık ilk paragrafa eşit değilse hiçbir şey atlanmaz.
        #expect(ozet(ogeler(metin, baslik: "Iets anders")).first == "Een")
        #expect(ozet(ogeler("Het regent.", baslik: "Het regent.")) == ["Het", "_", "regent", "[.]"])
        // Atlanan öğelerden sonra gelen parça sıraları korunur.
        #expect(ogeler(metin, baslik: "Een natte maandag")[0].parca == 6)
    }

    /// `akisOgeleri`nin başlık atlaması ile çekirdeğin `govdeBaslangici`si aynı kararı verir (R3-16).
    @Test func baslikAtlamasiGovdeBaslangiciyleUyumlu() {
        let durumlar: [(String, String?)] = [
            ("Waarom?\n\nTekst volgt.", "Waarom?"), ("Klaar.\n\nTekst volgt.", "Klaar."),
            ("\n\nTitel\n\nTekst volgt.", "Titel"), ("Titel\r\n\r\nTekst volgt.", "Titel"),
            ("Titel\n \nTekst volgt.", "Titel"), ("Titel\nTekst volgt.", "Titel"),
            ("Titel\n\n„Wie” zei hij.", "Titel"), ("Titel\n\nTekst", "Iets anders"),
            ("Titel\n\n", "Titel"), ("Titel", "Titel"), ("Titel\n\nTekst", nil),
        ]
        for (metin, baslik) in durumlar {
            let b = belirtecle(metin)
            let parcalar = resimliMetin(belirtecler: b, cozum: nil, kelimeler: [:])
            let atlandi = akisOgeleri(parcalar, baslik: baslik).count < akisOgeleri(parcalar).count
            #expect(atlandi == (govdeBaslangici(belirtecler: b, baslik: baslik) > 0), "\(metin.debugDescription)")
        }
        #expect(ozet(ogeler("Waarom?\n\nTekst volgt.", baslik: "Waarom?")) == ["Tekst", "_", "volgt", "[.]"])
    }
}

@Suite struct AkisYerlesimiTests {
    private let L: CGFloat = 74

    /// Sözcükler (genişlik) ve aralarında 6 pt'lik kırılabilir boşluklar.
    private func duz(_ gen: [CGFloat]) -> ([CGFloat], [AkisTuru]) {
        var g: [CGFloat] = [], t: [AkisTuru] = []
        for (i, w) in gen.enumerated() {
            if i > 0 { g.append(6); t.append(.bosluk) }
            g.append(w); t.append(.sozcuk)
        }
        return (g, t)
    }

    private func yerlestir(_ g: [CGFloat], _ t: [AkisTuru], _ enGenis: CGFloat, paragraf: CGFloat = 8)
        -> AkisYerlesimi {
        akisYerlestir(genislikler: g, turler: t, enGenis: enGenis, satirYuksekligi: L, paragrafAraligi: paragraf)
    }

    @Test func satirYuksekligiSabit() {
        let (g, t) = duz([50, 50, 50, 50, 50, 50])
        let y = yerlestir(g, t, 170)  // satıra üç sözcük: 50+6+50+6+50 = 162
        #expect(y.satirUstleri == [0, 74])
        #expect(y.yukseklik == 148)
        #expect(y.konumlar[6].satir == 1)
    }

    @Test func satirBasindakiBoslukGenislikAlmaz() {
        let (g, t) = duz([50, 50, 50, 50])
        let y = yerlestir(g, t, 110)  // satıra iki sözcük
        // Üçüncü sözcük (öğe 4) yeni satırın başında, x = 0; önündeki boşluk görünmez.
        #expect(y.konumlar[4].x == 0 && y.konumlar[4].satir == 1)
        #expect(y.konumlar[3].gorunur == false)
        #expect(y.konumlar[1].gorunur == true && y.konumlar[1].x == 50)
        #expect(y.konumlar[2].x == 56)
    }

    @Test func noktalamaOncekiSozcukleGider() {
        // "aaa bbb," : virgül satıra sığmıyor, "bbb" ile birlikte alt satıra iner.
        let g: [CGFloat] = [50, 6, 50, 5]
        let t: [AkisTuru] = [.sozcuk, .bosluk, .sozcuk, .noktalama]
        let y = yerlestir(g, t, 108)
        #expect(y.konumlar[2].satir == 1 && y.konumlar[2].x == 0)
        #expect(y.konumlar[3].satir == 1 && y.konumlar[3].x == 50)
    }

    @Test func yapisikBoslukKirilmaz() {
        let g: [CGFloat] = [50, 6, 10, 6, 50]
        let t: [AkisTuru] = [.sozcuk, .yapisikBosluk, .noktalama, .bosluk, .sozcuk]
        let y = yerlestir(g, t, 60)
        #expect(y.konumlar[2].satir == 0 && y.konumlar[2].x == 56)  // tire satır başına inmez
        #expect(y.konumlar[4].satir == 1)
    }

    @Test func dulSatirOnlenir() {
        // Açgözlü: [40 40 40] [40] → son satırda tek sözcük. Önceki satırın sonu aşağı iner.
        let (g, t) = duz([40, 40, 40, 40])
        let y = yerlestir(g, t, 135)
        #expect(y.konumlar[4].satir == 1 && y.konumlar[4].x == 0)
        #expect(y.konumlar[6].satir == 1 && y.konumlar[6].x == 46)
        #expect(y.satirUstleri.count == 2)
    }

    @Test func dulOnlemeIkiSozcukluSatiriBozmaz() {
        // Önceki satırda yalnız iki sözcük varsa çekilmez (o satır tek sözcüğe düşerdi).
        let (g, t) = duz([60, 60, 60])
        let y = yerlestir(g, t, 130)
        #expect(y.konumlar[4].satir == 1 && y.konumlar[2].satir == 0)
    }

    @Test func paragrafDikeyBoslukOlur() {
        let g: [CGFloat] = [50, 0, 50]
        let t: [AkisTuru] = [.sozcuk, .paragraf, .sozcuk]
        let y = yerlestir(g, t, 500, paragraf: 8)
        #expect(y.satirUstleri == [0, 82])
        #expect(y.konumlar[2].satir == 1 && y.konumlar[2].x == 0)
        #expect(y.yukseklik == 156)
        // Boş paragraflar ve sondaki paragraf satır ya da boşluk eklemez.
        let y2 = yerlestir([0, 50, 0, 0, 50, 0], [.paragraf, .sozcuk, .paragraf, .paragraf, .sozcuk, .paragraf], 500)
        #expect(y2.satirUstleri == [0, 82])
    }

    @Test func sigmayanTekKutuKendiSatirinda() {
        let (g, t) = duz([30, 300, 30])
        let y = yerlestir(g, t, 100)
        #expect(y.konumlar[2].satir == 1 && y.konumlar[2].x == 0)
        #expect(y.konumlar[4].satir == 2)
        #expect(y.genislik == 300)
    }

    @Test func bosGirdi() {
        let y = yerlestir([], [], 100)
        #expect(y.yukseklik == 0 && y.satirUstleri.isEmpty)
    }
}

@Suite struct ResimYerlesimiTests {
    private let L: CGFloat = 74

    /// Aynı satırdaki resim istekleri (merkez, boyut).
    private func satir(_ r: [(CGFloat, CGFloat)], satir: Int = 0) -> [ResimIstegi] {
        r.map { ResimIstegi(satir: satir, merkez: $0.0, boyut: $0.1) }
    }

    private func cakismaz(_ i: [ResimIstegi], _ y: [ResimYeri], aralik: CGFloat = 4) -> Bool {
        let gorunen = i.indices.filter { y[$0].gorunur }.sorted { i[$0].merkez < i[$1].merkez }
        for (a, b) in zip(gorunen, gorunen.dropFirst()) where i[a].satir == i[b].satir {
            let ara = (i[b].merkez + y[b].kayma) - (i[a].merkez + y[a].kayma)
            if ara < (y[a].boyut + y[b].boyut) / 2 + aralik - 0.5 { return false }
        }
        return true
    }

    @Test func kelimeKonumlariResimdenBagimsiz() {
        // "de kat bijt": resimli de resimsiz de sözcükler aynı yerde (resimler kelime itmez).
        let g: [CGFloat] = [20, 6, 30, 6, 34, 6, 40]
        let t: [AkisTuru] = [.sozcuk, .bosluk, .sozcuk, .bosluk, .sozcuk, .bosluk, .sozcuk]
        let olcu = OkumaOlculeri(yazi: 23)
        let resimsiz = okumaYerlestir(genislikler: g, turler: t, resimler: Array(repeating: 0, count: 7),
                                      enGenis: 110, olcu: olcu)
        let resimli = okumaYerlestir(genislikler: g, turler: t, resimler: [0, 0, 44, 0, 44, 0, 44],
                                     enGenis: 110, olcu: olcu)
        #expect(resimsiz.akis == resimli.akis)
        #expect(resimsiz.resimler.isEmpty)
        #expect(Set(resimli.resimler.keys) == [2, 4, 6])
    }

    @Test func cakismayanResimlerKipirdamaz() {
        let i = satir([(100, 44), (200, 44)])
        let y = resimleriYerlestir(i)
        #expect(y.map(\.kayma) == [0, 0])
        #expect(y.map(\.boyut) == [44, 44])
        #expect(y.allSatisfy { $0.gorunur })
    }

    @Test func komsuKisaSozcuklerIkiyeAyrilir() {
        // Merkezler 30 pt arada, 48 gerekiyor: açık 18, ikisine 9'ar bölünür; kelimeler yerinde.
        let i = satir([(100, 44), (130, 44)])
        let y = resimleriYerlestir(i)
        #expect(abs(y[0].kayma + 9) < 0.01 && abs(y[1].kayma - 9) < 0.01)
        #expect(y.map(\.boyut) == [44, 44])
        #expect(cakismaz(i, y))
    }

    @Test func kaymaCeyregiAsmaz() {
        // Üç resim zincirde: ortadaki yerinde, kenardakiler dışa; hiçbiri ¼ resmi aşmaz.
        let i = satir([(100, 44), (140, 44), (180, 44)])
        let y = resimleriYerlestir(i)
        #expect(cakismaz(i, y))
        #expect(y.allSatisfy { abs($0.kayma) <= 11 + 0.01 })
        #expect(abs(y[1].kayma) < 0.6)
        #expect(y.allSatisfy { $0.gorunur })
    }

    @Test func kaymaYetmezseIkinciKuculur() {
        // 25 pt arada: kaymalarla 47'ye çıkar, 48 gerekir; ikinci resim 42'ye iner.
        let i = satir([(100, 44), (125, 44)])
        let y = resimleriYerlestir(i, enKucuk: 30)
        #expect(y[0].boyut == 44)
        #expect(y[1].boyut < 44 && y[1].boyut >= 30)
        #expect(y.allSatisfy { $0.gorunur })
        #expect(y.allSatisfy { abs($0.kayma) <= 11 + 0.01 })
        #expect(cakismaz(i, y))
    }

    @Test func kuculmeYetmezseIkinciGizlenir() {
        // 10 pt arada: en küçük boyutta da sığmaz; ikinci gizlenir, ilki yerine döner.
        let i = satir([(100, 44), (110, 44)])
        let y = resimleriYerlestir(i, enKucuk: 30)
        #expect(y[0].gorunur && !y[1].gorunur)
        #expect(y[0].boyut == 44 && y[0].kayma == 0)
    }

    @Test func gizlenenSonrakiniEngellemez() {
        // Gizlenen resimden sonraki, görünen son resimle karşılaştırılır.
        let i = satir([(100, 44), (110, 44), (160, 44)])
        let y = resimleriYerlestir(i, enKucuk: 30)
        #expect(!y[1].gorunur && y[2].gorunur)
        #expect(cakismaz(i, y))
    }

    @Test func satirlarBirbirindenBagimsiz() {
        let i = satir([(100, 44)], satir: 0) + satir([(110, 44)], satir: 1)
        let y = resimleriYerlestir(i)
        #expect(y.map(\.kayma) == [0, 0] && y.allSatisfy { $0.gorunur })
    }
}

@Suite struct ErisimEtiketiTests {
    @Test func sondakiNoktalamaSozcugeKatilir() {
        let o = akisOgeleri(resimliMetin(belirtecler: belirtecle("„Wie durft?\" vraagt hij."), cozum: nil, kelimeler: [:]))
        let e = erisimEtiketleri(o)
        let metinler = o.indices.filter { o[$0].tur == .sozcuk }.map { e[$0] ?? o[$0].metin }
        #expect(metinler == ["Wie", "durft?\"", "vraagt", "hij."])
    }
}

@Suite struct OkumaOlculeriTests {
    @Test func varsayilanBoyut() {
        let o = OkumaOlculeri(yazi: 23)
        #expect(o.satirYuksekligi == 74)
        #expect(o.resim() == 44)
    }

    @Test func resimUstSatiraHicDegmez() {
        // Newsreader'ın yazı kutusu (çıkıntı + iniş) 1 em. Her boyutta 44 pt tabanlı resim,
        // üst satırın yazı kutusuyla arasında en az 5 pt bırakır.
        for boyut in OkumaOlculeri.boyutlar {
            let o = OkumaOlculeri(yazi: boyut, kutu: boyut)
            let p = o.resim()
            #expect(o.ustSatiraPay(resim: p) >= 5, "boyut \(boyut)")
            #expect(p > 0 && p <= o.satirYuksekligi - o.kutu)
        }
        #expect(OkumaOlculeri.boyutlar.map { OkumaOlculeri(yazi: $0).resim() } == [36, 40, 44, 50])
        #expect(OkumaOlculeri.boyutlar.map { OkumaOlculeri(yazi: $0).satirYuksekligi } == [61, 67, 74, 83])
    }

    @Test func resimSozcukKutusunaDortPuntoBiner() {
        let o = OkumaOlculeri(yazi: 23)
        // Sözcük kutusu (vurgu) yazının 4 pt üstünden başlar; resmin alt kenarı ona 4 pt biner.
        #expect(o.resimAltKenari == -OkumaOlculeri.vurguUstPayi + OkumaOlculeri.bindirme)
        #expect(OkumaOlculeri.bindirme == 4)
    }

    /// Hikâye altyazısı: tuvaldeki 48 pt satır (yazı × 3,2 olsa 58). 28 pt resim üst satırın yazısına değmez.
    @Test func altyaziSatiriTuvaldeki48() {
        let o = OkumaOlculeri(yazi: 18, kutu: 18, satir: 48)
        #expect(o.satirYuksekligi == 48)
        #expect(o.ustPay == 15)
        #expect(o.resim(36) == 28)
        #expect(o.ustSatiraPay(resim: o.resim(36)) >= 0)
        #expect(OkumaOlculeri(yazi: 18).satirYuksekligi == 58)
        #expect(OkumaOlculeri(yazi: 18, kutu: 18) != o)
    }

}
#endif
