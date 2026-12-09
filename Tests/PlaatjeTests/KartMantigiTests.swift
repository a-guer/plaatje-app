#if os(macOS)
import Foundation
import Testing
import PlaatjeCore
@testable import Plaatje

/// Kelime kartının saf mantığı: resim alanının durumu ve sakin Türkçe metinleri, yaka satırı,
/// Lego tuğlaları, aile çiplerinin simgesi, "Daha fazla" başlığı, aha vurguları ve kart hataları.
@Suite struct KartMantigiTests {
    private let kart = KartIcerigi(
        anlam: "hastane", aha: "Düz Türkçeyle \"hastalar evi\" der.", artikel: .het, cogul: "ziekenhuizen",
        parcalar: [Parca(anahtar: "ziek", metin: "zieken", anlam: "hastalar"),
                   Parca(anahtar: "huis", metin: "huis", anlam: "ev")],
        aile: ["huiswerk", "ziekenwagen", "fiets"],
        ornek: Ornek(nl: "Oma ligt in het ziekenhuis.", tr: "Büyükanne hastanede yatıyor."))

    // MARK: Resim alanı

    @Test func hazirDurumuResmiGosterir() {
        #expect(KartMantigi.resim(kart: kart, tur: .isim, durum: .hazir("resimler/a.svg"), guncel: nil)
                == .resim("resimler/a.svg", not: nil))
        // Yeni çizim hazırsa eskisi değil yenisi.
        #expect(KartMantigi.resim(kart: kart, tur: .isim, durum: .hazir("resimler/b.svg"), guncel: "resimler/a.svg")
                == .resim("resimler/b.svg", not: nil))
    }

    @Test func siradaVeCiziliyorKalemGosterir() {
        #expect(KartMantigi.resim(kart: kart, tur: .isim, durum: .sirada, guncel: nil) == .ciziliyor)
        #expect(KartMantigi.resim(kart: kart, tur: .isim, durum: .ciziliyor, guncel: "resimler/a.svg") == .ciziliyor)
    }

    @Test func durumYokkenEskiResimYaDaBekleyenCizim() {
        #expect(KartMantigi.resim(kart: kart, tur: .isim, durum: .yok, guncel: "resimler/a.svg")
                == .resim("resimler/a.svg", not: nil))
        // Kart geldi, iş sıraya giriyor: kalem.
        #expect(KartMantigi.resim(kart: kart, tur: .isim, durum: .yok, guncel: nil) == .ciziliyor)
        // Kart henüz yok: iskelet.
        #expect(KartMantigi.resim(kart: nil, tur: .isim, durum: .yok, guncel: nil) == .iskelet)
        // Kart hatası: sessiz, animasyonsuz.
        #expect(KartMantigi.resim(kart: nil, tur: .isim, durum: .yok, guncel: nil, kartHatasi: true) == .resimsiz)
    }

    @Test func islevSozcuguCizilmez() {
        #expect(KartMantigi.resim(kart: kart, tur: .islev, durum: .yok, guncel: nil) == .resimsiz)
        #expect(KartMantigi.resim(kart: kart, tur: .ozelAd, durum: .yok, guncel: nil) == .resimsiz)
        #expect(!KartMantigi.cizilir(.islev) && !KartMantigi.cizilir(.ozelAd) && KartMantigi.cizilir(.fiil))
    }

    @Test func hatalarSakinNotOlur() {
        #expect(KartMantigi.resim(kart: kart, tur: .isim, durum: .baglantiYok, guncel: nil) == .not(.baglantiYok))
        #expect(KartMantigi.resim(kart: kart, tur: .isim, durum: .anahtarHatali, guncel: nil) == .not(.anahtarHatali))
        #expect(KartMantigi.resim(kart: kart, tur: .isim, durum: .yarin, guncel: nil) == .not(.yarin))
        #expect(KartMantigi.resim(kart: kart, tur: .isim, durum: .cizilemedi, guncel: nil) == .not(.cizilemedi))
        // Eski resim varsa resim kalır, not yanında durur.
        #expect(KartMantigi.resim(kart: kart, tur: .isim, durum: .yarin, guncel: "resimler/a.svg")
                == .resim("resimler/a.svg", not: .yarin))
    }

    @Test func notMetinleriTasarimdakiGibi() {
        #expect(KartMantigi.ciziliyorMetni == "Çiziliyor, yarım dakika kadar")
        #expect(KartNotu.baglantiYok.metin == "Bağlantı yok, gelince çizerim")
        #expect(KartNotu.anahtarHatali.metin == "Ayarlar'daki anahtarı kontrol et")
        #expect(KartNotu.yarin.metin == "Bugünlük çizim hakkı doldu, yarın çizerim")
        #expect(KartNotu.cizilemedi.metin == "Bu sefer çizemedim")
        #expect(KartNotu.anahtarHatali.eylem == .ayarlariAc)
        #expect(KartNotu.cizilemedi.eylem == .yenidenDene)
        #expect(KartNotu.baglantiYok.eylem == nil && KartNotu.yarin.eylem == nil)
        #expect(KartEylemi.ayarlariAc.metin == "Ayarlar'ı aç")
        #expect(KartEylemi.yenidenDene.metin == "Yeniden dene")
    }

    @Test func yenidenCizYalnizCizimSurmezken() {
        #expect(KartMantigi.yenidenCizilebilir(kart: kart, tur: .isim, durum: .hazir("x")))
        #expect(KartMantigi.yenidenCizilebilir(kart: kart, tur: .isim, durum: .cizilemedi))
        #expect(!KartMantigi.yenidenCizilebilir(kart: kart, tur: .isim, durum: .ciziliyor))
        #expect(!KartMantigi.yenidenCizilebilir(kart: kart, tur: .isim, durum: .sirada))
        #expect(!KartMantigi.yenidenCizilebilir(kart: nil, tur: .isim, durum: .yok))
        #expect(!KartMantigi.yenidenCizilebilir(kart: kart, tur: .islev, durum: .yok))
    }

    // MARK: Yaka

    @Test func yakaSatiriYalnizArtikelliIsimde() {
        #expect(KartMantigi.yaka(.de)?.metin == "de yakasında")
        #expect(KartMantigi.yaka(.het)?.metin == "het yakasında")
        #expect(KartMantigi.yaka(.de)?.simge == "house")
        #expect(KartMantigi.yaka(.het)?.simge == "building.2")
        #expect(KartMantigi.yaka(nil) == nil)
    }

    // MARK: Tuğlalar

    @Test func tuglalarParcalardanKurulur() {
        let t = KartMantigi.tuglalar(kart.parcalar)
        #expect(t.map(\.metin) == ["zieken", "huis"])
        #expect(t.map(\.anlam) == ["hastalar", "ev"])
        #expect(t.map(\.simge) == ["parcalar/ziek.svg", "parcalar/huis.svg"])
        #expect(t.map(\.id) == [0, 1])
        #expect(KartMantigi.tuglalar([]).isEmpty)
    }

    @Test func tuglaTonuKararliVeKomsulardanFarkli() {
        // Aynı parça her kelimede aynı tonu taşır (süreçten bağımsız karma).
        #expect(KartMantigi.ton("huis") == KartMantigi.ton("huis"))
        #expect((0..<KartMantigi.tonSayisi).contains(KartMantigi.ton("huis")))
        #expect(KartMantigi.ton("huis") == 4)   // FNV-1a 32: sabit değer, süreç başına değişmez
        // Aynı tonlu iki komşu: ikincisi bir sonraki tona kayar.
        let ayni = [Parca(anahtar: "huis", metin: "huis", anlam: "ev"),
                    Parca(anahtar: "huis", metin: "huis", anlam: "ev"),
                    Parca(anahtar: "huis", metin: "huis", anlam: "ev")]
        let tonlar = KartMantigi.tuglalar(ayni).map(\.ton)
        for i in 1..<tonlar.count { #expect(tonlar[i] != tonlar[i - 1]) }
    }

    @Test func sonucSatiriParcaAnlamlarindanAnlama() {
        let s = KartMantigi.sonucSatiri(kart)
        #expect(s.sol == "hastalar + ev")
        #expect(s.anlam == "hastane")
    }

    // MARK: Aile çipleri

    @Test func aileSimgesiEnUzunParcadan() {
        #expect(KartMantigi.aileSimgesi("huiswerk", parcalar: kart.parcalar) == "parcalar/huis.svg")
        #expect(KartMantigi.aileSimgesi("Ziekenwagen", parcalar: kart.parcalar) == "parcalar/ziek.svg")
        #expect(KartMantigi.aileSimgesi("fiets", parcalar: kart.parcalar) == nil)
        // Çok kısa parçalar (ör. "-e") rastgele eşleşmesin.
        #expect(KartMantigi.aileSimgesi("werken", parcalar: [Parca(anahtar: "en", metin: "en", anlam: "")]) == nil)
        // Metin eşleşmezse anahtar denenir.
        #expect(KartMantigi.aileSimgesi("ziekte", parcalar: kart.parcalar) == "parcalar/ziek.svg")
    }

    /// Kısa parça (ör. ayrılabilen fiil öneki "op") yalnız kelimenin başında ya da kelimenin
    /// kendisi olarak eşleşir: opstaan simgesiz kalmaz, "kop" ya da "werken" rastgele eşleşmez.
    @Test func aileSimgesiKisaParcaYalnizBasta() {
        let p = [Parca(anahtar: "op", metin: "op", anlam: "yukarı"),
                 Parca(anahtar: "bellen", metin: "bellen", anlam: "zil çalmak")]
        #expect(KartMantigi.aileSimgesi("opstaan", parcalar: p) == "parcalar/op.svg")
        #expect(KartMantigi.aileSimgesi("Op", parcalar: p) == "parcalar/op.svg")
        #expect(KartMantigi.aileSimgesi("aanbellen", parcalar: p) == "parcalar/bellen.svg")
        #expect(KartMantigi.aileSimgesi("kop", parcalar: p) == nil)
        #expect(KartMantigi.aileSimgesi("stoppen", parcalar: p) == nil)
        // Uzun parça kısa önekten önce gelir.
        #expect(KartMantigi.aileSimgesi("opbellen", parcalar: p) == "parcalar/bellen.svg")
    }

    // MARK: Daha fazla

    @Test func dahaFazlaBasligiVarOlanlardan() {
        #expect(KartMantigi.dahaFazla(kart) == "Daha fazla: çoğulu, örnek cümle")
        var k = kart
        k.ayrilabilir = ["belt op", "opgebeld"]
        #expect(KartMantigi.dahaFazla(k) == "Daha fazla: çoğulu, örnek cümle, ayrılabilir biçimler")
        #expect(KartMantigi.dahaFazla(KartIcerigi(anlam: "x", aha: "y")) == nil)
        #expect(KartMantigi.dahaFazla(KartIcerigi(anlam: "x", aha: "y", cogul: "  ")) == nil)
    }

    // MARK: Aha

    @Test func ahaTirnakliKisimVurgulanir() {
        #expect(KartMantigi.ahaParcalari("Düz Türkçeyle \"hastalar evi\" der.") == [
            AhaParcasi(metin: "Düz Türkçeyle ", vurgu: false),
            AhaParcasi(metin: "\"hastalar evi\"", vurgu: true),
            AhaParcasi(metin: " der.", vurgu: false),
        ])
        #expect(KartMantigi.ahaParcalari("“ev işi” → ödev") == [
            AhaParcasi(metin: "“ev işi”", vurgu: true),
            AhaParcasi(metin: " → ödev", vurgu: false),
        ])
        // Kapanmayan tırnak: düz metin.
        #expect(KartMantigi.ahaParcalari("bir \"yarım") == [AhaParcasi(metin: "bir \"yarım", vurgu: false)])
        #expect(KartMantigi.ahaParcalari("") == [])
    }

    // MARK: Kart hatası

    @Test func kartHatasiSakinDil() {
        #expect(KartHatasi(.ayarYok).eylem == .ayarlariAc)
        #expect(KartHatasi(.yetkisiz) == .anahtar)
        #expect(KartHatasi(.yetkisiz).metin == "Ayarlar'daki anahtarı kontrol et")
        #expect(KartHatasi(.baglantiYok) == .baglanti)
        #expect(KartHatasi(.baglantiYok).eylem == .yenidenDene)
        #expect(KartHatasi(.kotaDoldu) == .yogun)
        #expect(KartHatasi(.sunucu(500)) == .genel)
        #expect(KartHatasi(.bicim) == .genel)
        for h in [KartHatasi.ayarYok, .anahtar, .baglanti, .yogun, .genel] {
            #expect(!h.baslik.isEmpty && !h.metin.isEmpty)
            #expect(!h.baslik.contains("Hata") && !h.metin.contains("!"))
        }
    }

    // MARK: Ölçü

    @Test func olcuTakimlari() {
        // Tuvaldeki ölçüler; sıkışık takım her boyutta daha küçük, halka aynı.
        let n = KartOlcu.normal, k = KartOlcu.sikisik
        #expect(n.resim == 280 && n.parcaSimgesi == 64 && n.baslik == 58 && n.halka == 6)
        #expect(k.halka == 6)
        let ciftler: [(CGFloat, CGFloat)] = [(n.resim, k.resim), (n.parcaSimgesi, k.parcaSimgesi),
                                             (n.baslik, k.baslik), (n.icPay, k.icPay),
                                             (n.bolumAraligi, k.bolumAraligi), (n.tuglaGenisligi, k.tuglaGenisligi),
                                             (n.panelUst, k.panelUst), (n.cipYuksekligi, k.cipYuksekligi)]
        for (a, b) in ciftler { #expect(b < a) }
    }

    @Test func sabitUstKaydirmasi() {
        // Kart, üstü dış payda (16) duran alanın içinde üste hizalı; kaydırma ust − disPay.
        #expect(KartOlcu.ustKaydirmasi(ust: nil) == 0)
        #expect(KartOlcu.ustKaydirmasi(ust: KartOlcu.disPay) == 0)
        #expect(KartOlcu.ustKaydirmasi(ust: 120) == 104)
    }

    @Test func ustKonumIlkYukseklikleOrtalanirSonraSabit() {
        // İlk ölçülen yükseklikle ortalanır; içerik gelince kart aşağı uzar, üst kenar yerinde kalır.
        #expect(KartOlcu.ustKonum(alan: 900, kart: 500) == 200)
        #expect(KartOlcu.ustKonum(alan: 677, kart: 601) == 38)
        // Alan yetmezse en az dikey pay.
        #expect(KartOlcu.ustKonum(alan: 400, kart: 600) == KartOlcu.disPay)
        #expect(KartOlcu.ustKonum(alan: 640, kart: 620) == KartOlcu.disPay)
        // İskeletten tam karta: üst yerinde, kart aşağı uzar.
        #expect(KartOlcu.ustKonum(onceki: 200, alan: 900, kart: 600) == 200)
        // Alt kenar taşacaksa yalnız gerektiği kadar yukarı.
        #expect(KartOlcu.ustKonum(onceki: 200, alan: 900, kart: 750) == 134)
        // Kısalınca üst inmez; çok uzunsa en az pay.
        #expect(KartOlcu.ustKonum(onceki: 200, alan: 900, kart: 300) == 200)
        #expect(KartOlcu.ustKonum(onceki: 200, alan: 900, kart: 1000) == KartOlcu.disPay)
    }

    @Test func resimEtiketi() {
        #expect(KartMantigi.resimEtiketi("ziekenhuis") == "ziekenhuis resmi")
    }
}
#endif
