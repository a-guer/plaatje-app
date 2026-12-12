import Foundation
import Testing
@testable import PlaatjeCore

private func kelimeSirasi(_ b: [Belirtec], _ sozcuk: String) -> Int {
    b.firstIndex { $0.kelimeMi && $0.metin == sozcuk }!
}

/// `harita.metin` içinde `sozcuk`un UTF-16 aralığı.
private func aralik(_ harita: KonusmaHaritasi, _ sozcuk: String) -> (konum: Int, uzunluk: Int) {
    let r = harita.metin.range(of: sozcuk)!
    let konum = harita.metin.utf16.distance(from: harita.metin.utf16.startIndex, to: r.lowerBound)
    return (konum, sozcuk.utf16.count)
}

@Suite struct KonusmaTests {
    @Test func utf16KaymasiDogru() {
        let b = belirtecle("🚲 één coördinaat, zo’n auto’s „ja”.")
        let h = KonusmaHaritasi(belirtecler: b)
        #expect(h.metin == b.map(\.metin).joined())
        var konum = 0
        var kelimeSayisi = 0
        for (sira, t) in b.enumerated() {
            if t.kelimeMi {
                kelimeSayisi += 1
                #expect(h.belirtec(utf16Konum: konum, uzunluk: t.metin.utf16.count) == sira)
                #expect(h.belirtec(utf16Konum: konum + t.metin.utf16.count - 1, uzunluk: 1) == sira)
            }
            konum += t.metin.utf16.count
        }
        #expect(kelimeSayisi == 5)
        // Emoji 2 birim: "één" Character konumu 2, UTF-16 konumu 3.
        let een = b.firstIndex { $0.metin == "één" }!
        let karakterKonumu = b[..<een].reduce(0) { $0 + $1.metin.count }
        let utf16Konumu = b[..<een].reduce(0) { $0 + $1.metin.utf16.count }
        #expect(karakterKonumu != utf16Konumu)
        #expect(h.belirtec(utf16Konum: utf16Konumu, uzunluk: 3) == een)
    }

    @Test func noktalamaAraligiSozcugeGitmez() {
        let b = belirtecle("Ja, nee")
        let h = KonusmaHaritasi(belirtecler: b)
        let virgul = aralik(h, ",")
        #expect(h.belirtec(utf16Konum: virgul.konum, uzunluk: 1) == nil)
        #expect(h.belirtec(utf16Konum: 100, uzunluk: 2) == nil)
        #expect(h.belirtec(utf16Konum: -3, uzunluk: 1) == nil)
        let nee = aralik(h, "nee")
        #expect(h.belirtec(utf16Konum: nee.konum + 1, uzunluk: 0) == kelimeSirasi(b, "nee"))
        // Noktalama + sözcük kapsayan aralık ilk sözcüğü verir.
        #expect(h.belirtec(utf16Konum: virgul.konum, uzunluk: 3) == kelimeSirasi(b, "nee"))
    }

    @Test func cumledenBaslamaKaymasi() {
        let b = belirtecle("Het regent. Ayşe fietst naar school.")
        let i = kelimeSirasi(b, "fietst")
        let bas = cumleBaslangici(iceren: i, belirtecler: b)
        var d = Dinleme()
        let istek = d.basla(belirtecler: b, baslangic: bas)
        #expect(istek?.metin == "Ayşe fietst naar school.")
        let h = KonusmaHaritasi(belirtecler: b, baslangic: bas)
        let a = aralik(h, "fietst")
        d.aralik(oturum: istek!.oturum, utf16Konum: a.konum, uzunluk: a.uzunluk)
        #expect(d.okunan == i)
    }

    @Test func cumleAraligiSinirlari() {
        let b = belirtecle("Het regent. Ayşe fietst naar school.")
        let ayse = kelimeSirasi(b, "Ayşe")
        let okul = kelimeSirasi(b, "school")
        let r = cumleAraligi(iceren: kelimeSirasi(b, "fietst"), belirtecler: b)
        #expect(r?.lowerBound == ayse)
        #expect(r?.upperBound == b.count - 1)
        #expect(okul < b.count - 1)
        // İlk cümle: sonda ". " boşluğu belirteçle birlikte gelir, baştaki boşluk yok.
        let ilk = cumleAraligi(iceren: 0, belirtecler: b)
        #expect(ilk?.lowerBound == 0)
        #expect(b[ilk!.upperBound].metin.contains("."))
        #expect(cumleAraligi(iceren: -1, belirtecler: b) == nil)
        #expect(cumleAraligi(iceren: b.count, belirtecler: b) == nil)
        #expect(cumleBaslangici(iceren: 99, belirtecler: b) == 0)
        // Son cümle metnin sonuna kadar (noktasız).
        let c = belirtecle("Een. Twee drie")
        #expect(cumleAraligi(iceren: kelimeSirasi(c, "drie"), belirtecler: c)?.upperBound == c.count - 1)
        // Baştaki boşluk belirteci aralığa girmez.
        let e = belirtecle("A.  \nB c.")
        let r2 = cumleAraligi(iceren: kelimeSirasi(e, "c"), belirtecler: e)
        #expect(r2?.lowerBound == kelimeSirasi(e, "B"))
    }

    @Test func basliksizGovde() {
        let b = belirtecle("Een natte maandag\n\nOp maandagochtend fietst Ayşe.")
        let op = kelimeSirasi(b, "Op")
        #expect(govdeBaslangici(belirtecler: b, baslik: "Een natte maandag") == op)
        #expect(govdeBaslangici(belirtecler: b, baslik: "  Een natte maandag \n") == op)
        #expect(govdeBaslangici(belirtecler: b, baslik: "Iets anders") == 0)
        #expect(govdeBaslangici(belirtecler: b, baslik: nil) == 0)
        #expect(govdeBaslangici(belirtecler: b, baslik: "  ") == 0)
        let tek = belirtecle("Een natte maandag")
        #expect(govdeBaslangici(belirtecler: tek, baslik: "Een natte maandag") == 0)
    }

    @Test func govdeBasiNoktalamaVeBosSatirlar() {
        func gb(_ metin: String, _ baslik: String?) -> (Int, [Belirtec]) {
            let b = belirtecle(metin)
            return (govdeBaslangici(belirtecler: b, baslik: baslik), b)
        }
        // Başlık .?! ile biter: "?\n\n" tek belirteçtir.
        for (metin, baslik) in [("Waarom?\n\nTekst", "Waarom?"), ("Klaar.\n\nTekst", "Klaar."),
                                ("Wow!\n\nTekst", "Wow!"), ("Zei hij „ja”.\n\nTekst", "Zei hij „ja”.")] {
            let (i, b) = gb(metin, baslik)
            #expect(i == kelimeSirasi(b, "Tekst"))
        }
        // Baştaki boş paragraf.
        let (i1, b1) = gb("\n\nTitel\n\nTekst", "Titel")
        #expect(i1 == kelimeSirasi(b1, "Tekst"))
        let (i2, b2) = gb(" \n \n\n Titel\n \n Tekst", "Titel")
        #expect(i2 == kelimeSirasi(b2, "Tekst"))
        // CRLF ve boşluklu ayraçlar.
        let (i3, b3) = gb("Titel\r\n\r\nTekst", "Titel")
        #expect(i3 == kelimeSirasi(b3, "Tekst"))
        let (i4, b4) = gb("Titel\n \nTekst", "Titel")
        #expect(i4 == kelimeSirasi(b4, "Tekst"))
        // Tek satır sonu paragraf sayılmaz; başlık eşleşmezse, gövde yoksa 0.
        #expect(gb("Titel\nTekst", "Titel").0 == 0)
        #expect(gb("Titel\r\nTekst", "Titel").0 == 0)
        #expect(gb("Waarom?\n\nTekst", "Waarom").0 == 0)
        #expect(gb("Titel\n\n", "Titel").0 == 0)
        #expect(gb("Titel", "Titel").0 == 0)
        // Başlıktan sonraki açılış tırnağı gövdede kalır (belirteç sırası sınırdan sonraki ilk belirteç).
        let (i5, b5) = gb("Titel\n\n„Wie” zei hij.", "Titel")
        #expect(i5 == kelimeSirasi(b5, "Wie"))
        // Sayı başlık olabilir.
        let (i6, b6) = gb("1984\n\nTekst", "1984")
        #expect(i6 == kelimeSirasi(b6, "Tekst"))
    }

    @Test func devamSozcuksuzDurgunOlur() {
        let b = belirtecle("Ayşe fietst.")
        var d = Dinleme()
        _ = d.basla(belirtecler: b, baslangic: 0)
        d.duraklat()
        #expect(d.devam(belirtecler: []) == nil)
        #expect(d.durum == .durgun)
        #expect(d.okunan == nil)
    }

    @Test func eskiOturumYokSayilir() {
        let b = belirtecle("Ayşe fietst naar school.")
        var d = Dinleme()
        let a = d.basla(belirtecler: b, baslangic: 0)!
        let bb = d.basla(belirtecler: b, baslangic: 0)!
        #expect(a.oturum != bb.oturum)
        d.aralik(oturum: a.oturum, utf16Konum: 0, uzunluk: 4)
        d.bitti(oturum: a.oturum)
        #expect(d.okunan == nil)
        #expect(d.durum == .okunuyor)
        d.aralik(oturum: bb.oturum, utf16Konum: 5, uzunluk: 6)
        #expect(d.okunan == kelimeSirasi(b, "fietst"))
        // nil dönen aralık okunan'ı değiştirmez.
        d.aralik(oturum: bb.oturum, utf16Konum: 4, uzunluk: 1)
        #expect(d.okunan == kelimeSirasi(b, "fietst"))
    }

    @Test func kartSesiSayfayiDuraklatir() {
        let b = belirtecle("Ayşe fietst naar school.")
        var d = Dinleme()
        let ilk = d.basla(belirtecler: b, baslangic: 0)!
        let h = KonusmaHaritasi(belirtecler: b)
        let a = aralik(h, "fietst")
        d.aralik(oturum: ilk.oturum, utf16Konum: a.konum, uzunluk: a.uzunluk)
        d.duraklat()
        #expect(d.durum == .duraklatildi)
        #expect(d.okunan == kelimeSirasi(b, "fietst"))
        d.bitti(oturum: ilk.oturum)
        d.aralik(oturum: ilk.oturum, utf16Konum: 0, uzunluk: 4)
        #expect(d.durum == .duraklatildi)
        #expect(d.okunan == kelimeSirasi(b, "fietst"))
        let yeni = d.devam(belirtecler: b)
        #expect(yeni?.metin == "fietst naar school.")
        #expect(yeni?.oturum != ilk.oturum)
        #expect(d.durum == .okunuyor)
        #expect(dinleDugmesi(.duraklatildi) == (ad: "Devam et", simge: "play.fill"))
    }

    @Test func devamYalnizDuraklatilmisken() {
        let b = belirtecle("Ayşe fietst.")
        var d = Dinleme()
        #expect(d.devam(belirtecler: b) == nil)
        _ = d.basla(belirtecler: b, baslangic: 0)
        #expect(d.devam(belirtecler: b) == nil)
        #expect(d.durum == .okunuyor)
        // Okunan yoksa önceki başlangıçtan devam eder.
        d.duraklat()
        #expect(d.devam(belirtecler: b)?.metin == "Ayşe fietst.")
    }

    @Test func sayfaDegisinceDurur() {
        let b = belirtecle("Ayşe fietst naar school.")
        var d = Dinleme()
        let i = d.basla(belirtecler: b, baslangic: 0)!
        d.aralik(oturum: i.oturum, utf16Konum: 5, uzunluk: 6)
        #expect(d.okunan != nil)
        d.durdur()
        #expect(d.durum == .durgun)
        #expect(d.okunan == nil)
        d.aralik(oturum: i.oturum, utf16Konum: 5, uzunluk: 6)
        #expect(d.okunan == nil)
    }

    @Test func sozcuksuzSayfa() {
        var d = Dinleme()
        #expect(d.basla(belirtecler: belirtecle("123 … !"), baslangic: 0) == nil)
        #expect(d.durum == .durgun)
        // Sözcük yoksa durum değişmez: okunurken sözcüksüz başlatma okumayı bozmaz.
        let b = belirtecle("Ayşe fietst.")
        _ = d.basla(belirtecler: b, baslangic: 0)
        #expect(d.basla(belirtecler: b, baslangic: b.count) == nil)
        #expect(d.durum == .okunuyor)
    }

    @Test func dugmeEtiketleri() {
        #expect(dinleDugmesi(.durgun) == (ad: "Dinle", simge: "speaker.wave.2"))
        #expect(dinleDugmesi(.okunuyor) == (ad: "Duraklat", simge: "pause.fill"))
        #expect(dinleDugmesi(.duraklatildi) == (ad: "Devam et", simge: "play.fill"))
    }
}
