import Testing
import Foundation
@testable import PlaatjeCore

private func sozcukler(_ n: Int) -> String {
    (0..<n).map { _ in "kat" }.joined(separator: " ") + "."
}

private func yanit(_ metin: String) -> String {
    String(decoding: try! JSONEncoder().encode(["metin": metin]), as: UTF8.self)
}

private func a(_ l: String) -> KelimeAnahtari { KelimeAnahtari(lemma: l, anlamNo: 1) }

private func soz(_ i: Int, _ lemma: String, _ tur: SozcukTuru, bagli: Int? = nil) -> SozcukCozumu {
    SozcukCozumu(i: i, lemma: lemma, tur: tur, artikel: nil, anlamNo: 1, bagli: bagli)
}

@Suite struct KolayIstemiTests {
    @Test func istekBicimi() throws {
        let h = KolayHazirlik(bilinmeyenler: ["vergelijking", "krijt"], bilinenler: ["kat", "huis"], esik: 1500)
        let istek = KolayIstemi.istek(govde: "De kat slaapt.", hazirlik: h)
        #expect(istek.model == "claude-sonnet-5-5")
        #expect(istek.dusunme == true)
        #expect(istek.efor == "medium")
        #expect(istek.maxTokens == 16000)
        #expect(istek.zamanAsimi == .seconds(90))
        #expect(KolayIstemi.zamanAsimi == .seconds(90))
        #expect(KolayIstemi.surum == 1)
        #expect(KolayIstemi.hedef == 95)
        guard case .nesne(let sema)? = istek.jsonSema else { Issue.record("şema yok"); return }
        #expect(sema["required"] == .dizi([.yazi("metin")]))
        #expect(sema["additionalProperties"] == .mantik(false))
        #expect(sema["properties"] == .nesne(["metin": .nesne(["type": .yazi("string")])]))

        for cumle in [
            "Sen Hollandaca öğrenen bir okur için metinleri sadeleştiren bir editörsün.",
            "Sayfayı, sözcüklerin en az %95'i okurun bildiği kelimeler olacak biçimde yeniden yaz.",
            "Anlamı koru; yeni bilgi ekleme, bilgi atlama.",
            "Özel adları, sayıları ve paragraf düzenini olduğu gibi bırak.",
            "Bilinmeyen bir kelimenin basit karşılığı yoksa ve anlam için şartsa kelimeyi bırak.",
            "Yalnızca Hollandaca yaz; çeviri, açıklama ya da not ekleme.",
            "Yalnızca şemaya uyan JSON döndür.",
        ] {
            #expect(istek.system.contains(cumle), "\(cumle)")
        }

        #expect(istek.kullanici == """
        Okurun bilmediği kelimeler: vergelijking, krijt
        Okurun bildiği kelimelerden bazıları: kat, huis
        Okur Hollandacanın en sık yaklaşık 1500 kelimesini biliyor.

        Sayfa:
        De kat slaapt.
        """)
        #expect(istek.kullanici.contains("Okurun bilmediği kelimeler: vergelijking, krijt"))
        #expect(istek.kullanici.contains("Sayfa:\n"))
        #expect(!istek.kullanici.contains("Önceki deneme"))

        // Eşik yoksa "en sık" satırı yok; boş listelerin satırı yok; önceki deneme varsa eklenir.
        let yalin = KolayIstemi.istek(govde: "De kat slaapt.",
                                      hazirlik: KolayHazirlik(bilinmeyenler: ["krijt"], bilinenler: [], esik: nil),
                                      onceki: "De poes slaapt.")
        #expect(!yalin.kullanici.contains("en sık"))
        #expect(!yalin.kullanici.contains("bildiği"))
        #expect(yalin.kullanici == """
        Okurun bilmediği kelimeler: krijt
        Önceki deneme (içindeki bilinmeyen kelimeleri de değiştir):
        De poes slaapt.

        Sayfa:
        De kat slaapt.
        """)

        // Gövde JSON'a doğru gider.
        let veri = try JSONEncoder().encode(istek)
        let nesne = try #require(try JSONSerialization.jsonObject(with: veri) as? [String: Any])
        #expect((nesne["thinking"] as? [String: Any])?["type"] as? String == "adaptive")
        #expect((nesne["output_config"] as? [String: Any])?["effort"] as? String == "medium")
        #expect(nesne["temperature"] == nil)
    }

    @Test func uzunlukVeParagrafSinirlari() throws {
        let asil = sozcukler(100)
        #expect(throws: YZHatasi.bicim) { try KolayIstemi.ayristir(yanit(sozcukler(40)), asil: asil) }
        #expect(throws: YZHatasi.bicim) { try KolayIstemi.ayristir(yanit(sozcukler(170)), asil: asil) }
        #expect(try KolayIstemi.ayristir(yanit(sozcukler(80)), asil: asil) == sozcukler(80))
        // Asıl 10 sözcükten kısaysa uzunluk sınırı yok.
        #expect(try KolayIstemi.ayristir(yanit(sozcukler(20)), asil: sozcukler(9)) == sozcukler(20))

        // Bozuk biçim.
        #expect(throws: YZHatasi.bicim) { try KolayIstemi.ayristir(#"{"metin":"  "}"#, asil: asil) }
        #expect(throws: YZHatasi.bicim) { try KolayIstemi.ayristir("düz metin", asil: asil) }
        #expect(throws: YZHatasi.bicim) { try KolayIstemi.ayristir(#"{"tekst":"kat"}"#, asil: asil) }

        // Paragraf: 4 paragraflık asıla 2 paragraf → bicim; 3 → geçer; 5 → geçer; 6 → bicim.
        func paragraflar(_ n: Int) -> String { (0..<n).map { _ in sozcukler(10) }.joined(separator: "\n\n") }
        let dort = paragraflar(4)
        #expect(throws: YZHatasi.bicim) { try KolayIstemi.ayristir(yanit(paragraflar(2)), asil: dort) }
        #expect(try KolayIstemi.ayristir(yanit(paragraflar(3)), asil: dort) == paragraflar(3))
        #expect(try KolayIstemi.ayristir(yanit(paragraflar(5)), asil: dort) == paragraflar(5))
        #expect(throws: YZHatasi.bicim) { try KolayIstemi.ayristir(yanit(paragraflar(6)), asil: dort) }

        // Satır sonları: \r\n → \n, üç ve daha çok satır sonu → iki.
        let ham = sozcukler(10) + "\r\n\r\n\r\n" + sozcukler(10) + "\n\n\n\n" + sozcukler(10) + "\r\n" + sozcukler(10)
        let beklenen = sozcukler(10) + "\n\n" + sozcukler(10) + "\n\n" + sozcukler(10) + "\n" + sozcukler(10)
        #expect(try KolayIstemi.ayristir(yanit(ham), asil: paragraflar(3)) == beklenen)
    }

    @Test func hazirlikSuzgeci() {
        // ayşe(özel ad) 3(sayı) de(işlev) opbellen(fiil, >4) bekend(tanıdık) nieuw(yeni kayıt) vreemd(kayıtsız)
        // op(ayrık parçacık) vreemd(tekrar) nieuw(tekrar) zon(bilinen)
        let cozum = SayfaCozumu(sozcukler: [
            soz(0, "ayşe", .ozelAd), soz(1, "3", .sayi), soz(2, "de", .islev), soz(3, "opbellen", .fiil, bagli: 7),
            soz(4, "bekend", .sifat), soz(5, "nieuw", .isim), soz(6, "vreemd", .sifat), soz(7, "op", .fiil),
            soz(8, "vreemd", .sifat), soz(9, "nieuw", .isim), soz(10, "zon", .isim),
        ])
        let kayitlar: [OgrenmeKaydi] = [
            OgrenmeKaydi(anahtar: a("bekend"), fsrs: FSRSDurumu(stabilite: 5, zorluk: 5, sonTekrar: Date(), siradaki: Date()),
                         ardisikBasari: 2),
            OgrenmeKaydi(anahtar: a("nieuw"), fsrs: FSRSDurumu(stabilite: 1, zorluk: 5, sonTekrar: Date(), siradaki: Date())),
            OgrenmeKaydi(anahtar: a("zon"), bilinen: .tarama),
            OgrenmeKaydi(anahtar: a("appel"), bilinen: .tarama),
        ]
        let anlik = OgrenmeAnligi(kayitlar: Dictionary(uniqueKeysWithValues: kayitlar.map { ($0.anahtar, $0) }),
                                  tarama: nil, bugun: "", sonukler: [])
        let h = kolayHazirlik(govdeCozumu: cozum, anlik: anlik, siklik: nil)
        #expect(h.bilinmeyenler == ["opbellen", "nieuw", "vreemd"])
        #expect(h.bilinenler == ["appel", "bekend", "zon"])
        #expect(h.esik == nil)
        // Sınırlar.
        let kisa = kolayHazirlik(govdeCozumu: cozum, anlik: anlik, siklik: nil, enFazlaBilinmeyen: 2, enFazlaBilinen: 1)
        #expect(kisa.bilinmeyenler == ["opbellen", "nieuw"])
        #expect(kisa.bilinenler == ["appel"])
        // Eşik: liste ve geçerli tarama varsa.
        let tarama = TaramaSonucu(tarih: Date(), tahmin: 1200, esik: 1200, bilinenler: [], atlandi: false)
        var taramali = anlik
        taramali.tarama = tarama
        let liste = SiklikListesi(metin: "de\nkat")
        #expect(kolayHazirlik(govdeCozumu: cozum, anlik: taramali, siklik: liste).esik == 1200)
        #expect(kolayHazirlik(govdeCozumu: cozum, anlik: taramali, siklik: nil).esik == nil)
        taramali.tarama?.esik = 0
        #expect(kolayHazirlik(govdeCozumu: cozum, anlik: taramali, siklik: liste).esik == nil)
    }
}
