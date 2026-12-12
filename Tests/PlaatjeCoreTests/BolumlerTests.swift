import Testing
import Foundation
@testable import PlaatjeCore

/// 9 sayfa, bölümler 0, 3 ve 7. sayfalarda başlar.
private func kitapMetni() -> Metin {
    Metin(baslik: "Ayşes week", kaynak: .epub, sayfalar: (0..<9).map { "Sayfa \($0)." },
          eklenme: Date(timeIntervalSince1970: 1_800_000_000),
          bolumler: [MetinBolumu(baslik: "Maandag", ilkSayfa: 0),
                     MetinBolumu(baslik: "Thuis", ilkSayfa: 3),
                     MetinBolumu(baslik: "School", ilkSayfa: 7)])
}

private func duzMetin() -> Metin {
    Metin(baslik: "b", kaynak: .yapistirma, sayfalar: ["Een.", "Twee.", "Drie."])
}

private func anlayis(_ cozulen: Int, _ toplam: Int) -> MetinAnlayisi {
    MetinAnlayisi(anlayis: Anlayis(bilinen: 0, toplam: 0), cozulenSayfa: cozulen, toplamSayfa: toplam)
}

@Suite struct BolumlerTests {
    @Test func bolumBulma() throws {
        let m = kitapMetni()
        let b = try #require(bolumBul(m, sayfa: 5))
        #expect(b.no == 2)
        #expect(b.bolum.baslik == "Thuis")
        #expect(bolumBul(m, sayfa: 0)?.no == 1)
        #expect(bolumBul(m, sayfa: 3)?.no == 2)
        #expect(bolumBul(m, sayfa: 8)?.no == 3)
        #expect(bolumBul(duzMetin(), sayfa: 1) == nil)
        var bos = kitapMetni()
        bos.bolumler = []
        #expect(bolumBul(bos, sayfa: 1) == nil)
    }

    @Test func bolumKonumuMetni() {
        #expect(bolumKonumu(kitapMetni(), sayfa: 5) == "Bölüm 2 / 3 · Thuis")
        #expect(bolumKonumu(kitapMetni(), sayfa: 7) == "Bölüm 3 / 3 · School")
        var tek = kitapMetni()
        tek.bolumler = [MetinBolumu(baslik: "Alles", ilkSayfa: 0)]
        #expect(bolumKonumu(tek, sayfa: 5) == nil)
        #expect(bolumKonumu(duzMetin(), sayfa: 0) == nil)
    }

    @Test func bolumListesiSecili() {
        let l = bolumListesi(kitapMetni(), acikSayfa: 4)
        #expect(l == [
            BolumSatiri(no: 1, baslik: "Maandag", sayfa: 1, secili: false),
            BolumSatiri(no: 2, baslik: "Thuis", sayfa: 4, secili: true),
            BolumSatiri(no: 3, baslik: "School", sayfa: 8, secili: false),
        ])
        #expect(l.map(\.id) == [1, 2, 3])
        #expect(bolumListesi(duzMetin(), acikSayfa: 0).isEmpty)
    }

    @Test func cozulecekAralik() {
        let m = kitapMetni()
        #expect(cozulecekSayfalar(m, acikSayfa: 5) == 3..<7)
        #expect(cozulecekSayfalar(m, acikSayfa: 0) == 0..<3)
        #expect(cozulecekSayfalar(m, acikSayfa: 8) == 7..<9)
        #expect(cozulecekSayfalar(duzMetin(), acikSayfa: 1) == 0..<3)
        // Sayfa aralığının dışındaki bölüm sınırları kırpılır.
        var tasan = m
        tasan.bolumler?.append(MetinBolumu(baslik: "Leeg", ilkSayfa: 20))
        #expect(cozulecekSayfalar(tasan, acikSayfa: 8) == 7..<9)
    }

    @Test func kitapYuzdeNotuKurallari() {
        #expect(kitapYuzdeNotu(kitapMetni(), anlayis(4, 9)) == "çözülen bölümlere göre")
        #expect(kitapYuzdeNotu(kitapMetni(), anlayis(9, 9)) == nil)
        #expect(kitapYuzdeNotu(kitapMetni(), nil) == nil)
        #expect(kitapYuzdeNotu(duzMetin(), anlayis(1, 3)) == nil)
        #expect(kitapErisimMetni == "E-kitap")
    }

    /// Görev 9 m8: ekran modunda kitap "son bölüm çözülmemiş" gösterilir, R4-19 notu çekime girer.
    @Test func ekranKismiAnlayisNotuGosterir() {
        let kismi = ekranKismiAnlayis(kitapMetni(), anlayis(9, 9))
        #expect(kismi.cozulenSayfa == 7 && kismi.toplamSayfa == 9)
        #expect(kitapYuzdeNotu(kitapMetni(), kismi) == "çözülen bölümlere göre")
        // Zaten daha azı çözülmüşse dokunulmaz; bölümsüz ya da tek bölümlü metin değişmez.
        #expect(ekranKismiAnlayis(kitapMetni(), anlayis(2, 9)) == anlayis(2, 9))
        #expect(ekranKismiAnlayis(duzMetin(), anlayis(3, 3)) == anlayis(3, 3))
        var tek = kitapMetni()
        tek.bolumler = [MetinBolumu(baslik: "Maandag", ilkSayfa: 0)]
        #expect(ekranKismiAnlayis(tek, anlayis(9, 9)) == anlayis(9, 9))
    }

    /// Örnek kitapla: çekimlerin açtığı "Ayşes week"te de not görünür.
    @Test func ornekKitapKismiAnlayis() throws {
        let o = try #require(OrnekVeri.metinler.first { $0.id == OrnekVeri.kitapKimligi })
        let kitap = Metin(baslik: o.baslik, kaynak: o.kaynak, sayfalar: o.sayfalar, eklenme: Date(),
                          bolumler: o.bolumler)
        let n = kitap.sayfalar.count
        #expect(kitapYuzdeNotu(kitap, ekranKismiAnlayis(kitap, anlayis(n, n))) == "çözülen bölümlere göre")
    }

    @Test func eskiMetinOkunur() throws {
        let eski = #"{"id":"7D3F1C2A-0001-4000-8000-000000000001","baslik":"b","kaynak":"dosya","#
            + #""sayfalar":["Een."],"eklenme":"2026-12-01T10:00:00Z","sonSayfa":0}"#
        let m = try Depo.cozucu().decode(Metin.self, from: Data(eski.utf8))
        #expect(m.bolumler == nil)
        #expect(m.kaynak == .dosya)
        let kitap = eski.replacingOccurrences(of: #""kaynak":"dosya""#, with: #""kaynak":"epub""#)
        #expect(try Depo.cozucu().decode(Metin.self, from: Data(kitap.utf8)).kaynak == .epub)
        // Gidiş-dönüş bölümleri korur.
        let k = kitapMetni()
        #expect(try Depo.cozucu().decode(Metin.self, from: Depo.kodlayici().encode(k)) == k)
    }

    /// Kitaplık'ın bırakma notu, VoiceOver ipucu ve e-kitap açılış satırı (R4-3): PDF yok, `.epub` var.
    @Test func kitaplikMetinleri() {
        #expect(KitaplikMetni.yalnizBunlar == "Yalnız .txt, .md ve .epub dosyaları ya da web bağlantıları eklenebilir.")
        #expect(KitaplikMetni.erisimIpucu
                == "Metin yapıştırabilir, .txt, .md ya da .epub dosyası bırakabilir ya da bir web bağlantısı verebilirsin.")
        #expect(KitaplikMetni.epubAciliyor == "E-kitap açılıyor…")
        for m in [KitaplikMetni.yalnizBunlar, KitaplikMetni.erisimIpucu, KitaplikMetni.epubAciliyor] {
            #expect(!m.lowercased().contains("pdf"))
        }
    }
}
