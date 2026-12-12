#if os(macOS)
import Foundation
import Testing
import PlaatjeCore
@testable import Plaatje

@Suite struct BaslatmaTests {
    @Test func bayraklarOkunur() {
        let b = Baslatma(argumanlar: ["Plaatje", "-ApplePersistenceIgnoreState", "YES",
                                      "--veri", "/tmp/veri", "--ekran", "ayarlar", "--cikti", "/tmp/a.png", "--ornek"])
        #expect(b.veriKoku?.path == "/tmp/veri")
        #expect(b.ekran == .ayarlar)
        #expect(b.cikti?.path == "/tmp/a.png")
        #expect(b.ornek)
        #expect(b.ekranModu)
    }

    /// `--ornek` kendi geçici klasörünü kullanır ve her açılışta onu yeniden kurar; `--veri` ile
    /// verilen (belki gerçek) bir klasör asla silinmez ya da üstüne yazılmaz.
    @Test func ornekKendiKlasorunuKullanir() {
        let gecici = URL(fileURLWithPath: "/tmp/gecici", isDirectory: true)
        let ornek = Baslatma(argumanlar: ["Plaatje", "--veri", "/tmp/veri", "--ornek"])
        #expect(ornek.etkinVeriKoku(gecici: gecici).path == "/tmp/gecici/Plaatje-ornek")
        let duz = Baslatma(argumanlar: ["Plaatje", "--veri", "/tmp/veri"])
        #expect(duz.etkinVeriKoku(gecici: gecici).path == "/tmp/veri")
        #expect(Baslatma(argumanlar: ["Plaatje"]).etkinVeriKoku(gecici: gecici) == Baslatma.varsayilanVeriKoku())
    }

    /// Örnek çizimler önce uygulama paketinde (`Contents/Resources/Ornek`), sonra kaynak ağacında aranır.
    @Test func ornekCizimAdaylari() {
        let a = OrnekKlasoru.svgAdaylari(
            kaynaklar: URL(fileURLWithPath: "/A/Plaatje.app/Contents/Resources"),
            kaynakDosyasi: "/depo/Sources/Plaatje/Ornek/OrnekKlasoru.swift")
        #expect(a.map(\.path) == ["/A/Plaatje.app/Contents/Resources/Ornek", "/depo/docs/tasarim/ornek-svg"])
        #expect(OrnekKlasoru.svgAdaylari(kaynaklar: nil, kaynakDosyasi: "/depo/Sources/Plaatje/Ornek/X.swift")
            .map(\.path) == ["/depo/docs/tasarim/ornek-svg"])
    }

    @Test func ayarIceAktarBayragi() {
        let b = Baslatma(argumanlar: ["Plaatje", "--ayar-ice-aktar", "/tmp/plaatje-ayarlar.json"])
        #expect(b.ayarDosyasi?.path == "/tmp/plaatje-ayarlar.json")
        #expect(!b.ekranModu)
        #expect(Baslatma(argumanlar: ["Plaatje", "--ayar-ice-aktar"]).ayarDosyasi == nil)
    }

    @Test func eksikDegerVeBilinmeyenBolum() {
        let b = Baslatma(argumanlar: ["Plaatje", "--ekran", "boyle-bolum-yok", "--veri"])
        #expect(b.ekran == nil)
        #expect(b.veriKoku == nil)
        #expect(!b.ekranModu)
    }

    @Test func ciktisizEkranModuYok() {
        #expect(!Baslatma(argumanlar: ["Plaatje", "--ekran", "kitaplik"]).ekranModu)
    }

    @Test func okuEkranlari() {
        func b(_ ad: String, _ ek: [String] = []) -> Baslatma {
            Baslatma(argumanlar: ["Plaatje", "--ekran", ad, "--cikti", "/tmp/a.png"] + ek)
        }
        #expect(b("oku").ekran == .oku)
        #expect(b("oku").ekran?.okuMu == true)
        #expect(b("kitaplik").ekran?.okuMu == false)
        #expect(b("oku").okuZorlamasi == nil)
        #expect(b("oku-cozumsuz").okuZorlamasi == .cozuluyor)
        #expect(b("oku-hata").okuZorlamasi == .hata)
        #expect(b("oku-ayarsiz").okuZorlamasi == .ayarYok)
        #expect(b("oku-baloncuk").ekran == .okuBaloncuk)
        #expect(b("oku-baloncuk").ekran?.okuMu == true)
        // Yazı boyutu yalnız listedeki değerlerden biri olabilir.
        #expect(b("oku", ["--yazi", "19"]).yazi == 19)
        #expect(b("oku", ["--yazi", "20"]).yazi == nil)
        #expect(b("oku").yazi == nil)
        // Ekran görüntüsünde açılacak sayfa (1'den başlar; içeride 0 tabanlı).
        #expect(b("oku", ["--sayfa", "2"]).sayfa == 1)
        #expect(b("oku", ["--sayfa", "0"]).sayfa == nil)
        #expect(b("oku").sayfa == nil)
        // Ekran modu dışında zorlama yok.
        #expect(Baslatma(argumanlar: ["Plaatje", "--ekran", "oku-hata"]).okuZorlamasi == nil)
    }

    /// Dinle ekranları okuyucuyu açar; Ayarlar'a giden tek durum `ayarlar` (K11).
    @Test func dinleVeAyarEkranlari() {
        func b(_ ad: String, _ ek: [String] = []) -> Baslatma {
            Baslatma(argumanlar: ["Plaatje", "--ekran", ad, "--cikti", "/tmp/a.png"] + ek)
        }
        #expect(b("oku-dinle").ekran == .okuDinle)
        #expect(b("oku-ses-yok").ekran == .okuSesYok)
        for ad in ["oku-dinle", "oku-ses-yok"] {
            #expect(b(ad).ekran?.okuMu == true)
            #expect(b(ad).ekran?.kartMi == false)
            #expect(b(ad).ekran?.ayarlarMi == false)
            #expect(b(ad).okuZorlamasi == nil)
        }
        #expect(b("ayarlar").ekran?.ayarlarMi == true)
        for ad in ["oku", "kart", "kitaplik", "koy", "yuruyus", "ilk-tarama"] {
            #expect(b(ad).ekran?.ayarlarMi == false)
        }
        // Sekme ve sesler.
        #expect(b("ayarlar", ["--ayar-bolumu", "ses"]).ayarBolumu == .ses)
        #expect(b("ayarlar", ["--ayar-bolumu", "veri"]).ayarBolumu == .veri)
        #expect(b("ayarlar", ["--ayar-bolumu", "baglanti"]).ayarBolumu == .baglanti)
        #expect(b("ayarlar", ["--ayar-bolumu", "ogrenme"]).ayarBolumu == .ogrenme)
        #expect(b("ayarlar", ["--ayar-bolumu", "hikaye"]).ayarBolumu == nil)
        #expect(b("ayarlar").ayarBolumu == nil)
        #expect(b("oku-dinle", ["--sesler", "premium"]).sesler == .premium)
        #expect(b("oku-ses-yok", ["--sesler", "yok"]).sesler == .yok)
        #expect(b("ayarlar", ["--sesler", "basit", "--ayar-bolumu", "ses"]).sesler == .basit)
        #expect(b("ayarlar", ["--sesler", "basit", "--ayar-bolumu", "ses"]).ayarBolumu == .ses)
        #expect(b("oku", ["--sesler", "cok"]).sesler == nil)
        #expect(b("oku").sesler == nil)
    }

    /// Kolaylaştır ekranları okuyucuyu kolay sürümlü örnek metinle açar; hazırlanma ve bağlantısızlık
    /// bellekte zorlanır (yalnız ekran modunda).
    @Test func kolayEkranlari() {
        func b(_ ad: String) -> Baslatma {
            Baslatma(argumanlar: ["Plaatje", "--ekran", ad, "--cikti", "/tmp/a.png", "--ornek"])
        }
        #expect(b("oku-kolay").ekran == .okuKolay)
        #expect(b("oku-kolaylastiriliyor").ekran == .okuKolaylastiriliyor)
        #expect(b("oku-kolay-baglantisiz").ekran == .okuKolayBaglantisiz)
        for ad in ["oku-kolay", "oku-kolaylastiriliyor", "oku-kolay-baglantisiz"] {
            #expect(b(ad).ekran?.okuMu == true)
            #expect(b(ad).ekran?.kolayMetinMi == true)
            #expect(b(ad).ekran?.kartMi == false)
            #expect(b(ad).okuZorlamasi == nil)
        }
        #expect(b("oku-kolay").kolayZorlamasi == nil)
        #expect(b("oku-kolaylastiriliyor").kolayZorlamasi == .hazirlaniyor)
        #expect(b("oku-kolay-baglantisiz").kolayZorlamasi == .baglantisiz)
        for ad in ["oku", "oku-dinle", "kitaplik", "kart"] { #expect(b(ad).ekran?.kolayMetinMi == false) }
        // Ekran modu dışında zorlama yok.
        #expect(Baslatma(argumanlar: ["Plaatje", "--ekran", "oku-kolaylastiriliyor"]).kolayZorlamasi == nil)
    }

    /// Web bağlantısı durumları Kitaplık'ta açılır (R3-7: bölüm açıkça listelenir).
    @Test func baglantiEkranlari() {
        func b(_ ad: String) -> Baslatma {
            Baslatma(argumanlar: ["Plaatje", "--ekran", ad, "--cikti", "/tmp/a.png", "--ornek"])
        }
        #expect(b("kitaplik-baglanti").ekran == .kitaplikBaglanti)
        #expect(b("kitaplik-baglanti-hata").ekran == .kitaplikBaglantiHata)
        for ad in ["kitaplik-baglanti", "kitaplik-baglanti-hata"] {
            #expect(b(ad).ekran?.okuMu == false)
            #expect(b(ad).ekran?.kartMi == false)
            #expect(b(ad).ekran?.kolayMetinMi == false)
            #expect(b(ad).ekran?.ceviriMi == false)
        }
        #expect(b("kitaplik-baglanti").baglantiZorlamasi == .indiriliyor)
        #expect(b("kitaplik-baglanti-hata").baglantiZorlamasi == .hata)
        #expect(b("kitaplik").baglantiZorlamasi == nil)
        // Ekran modu dışında zorlama yok.
        #expect(Baslatma(argumanlar: ["Plaatje", "--ekran", "kitaplik-baglanti"]).baglantiZorlamasi == nil)
    }

    /// Yedek ekranları (R3-7): onay Ayarlar'ın Veri sekmesinde açılır, açılış notu Kitaplık'ta. `ayarlarMi`
    /// yalnız iki Ayarlar durumunda doğrudur. `--geri-yukle-bekle` yalnız pozitif bir pid alır.
    @Test func yedekEkranlariVeBekleme() {
        func b(_ ad: String, _ ek: [String] = []) -> Baslatma {
            Baslatma(argumanlar: ["Plaatje", "--ekran", ad, "--cikti", "/tmp/a.png", "--ornek"] + ek)
        }
        #expect(b("ayarlar-geri-yukle-onay").ekran == .ayarlarGeriYukleOnay)
        #expect(b("kitaplik-yedek-yuklendi").ekran == .kitaplikYedekYuklendi)
        for ad in ["ayarlar-geri-yukle-onay", "kitaplik-yedek-yuklendi"] {
            #expect(b(ad).ekran?.okuMu == false)
            #expect(b(ad).ekran?.kartMi == false)
        }
        #expect(b("ayarlar-geri-yukle-onay").ekran?.ayarlarMi == true)
        #expect(b("kitaplik-yedek-yuklendi").ekran?.ayarlarMi == false)
        let ayarlar = Baslatma.EkranBolumu.allCases.filter(\.ayarlarMi)
        #expect(ayarlar == [.ayarlar, .ayarlarGeriYukleOnay])
        // Onay kendi sekmesini seçer; `--ayar-bolumu` her zaman önce gelir.
        #expect(b("ayarlar-geri-yukle-onay").ayarSekmesi == .veri)
        #expect(b("ayarlar", ["--ayar-bolumu", "veri"]).ayarSekmesi == .veri)
        #expect(b("ayarlar").ayarSekmesi == nil)
        #expect(Baslatma(argumanlar: ["Plaatje", "--ekran", "ayarlar-geri-yukle-onay"]).ayarSekmesi == nil)

        #expect(Baslatma(argumanlar: ["Plaatje", "--geri-yukle-bekle", "4242"]).geriYukleBekle == 4242)
        #expect(Baslatma(argumanlar: ["Plaatje", "--geri-yukle-bekle", "0"]).geriYukleBekle == nil)
        #expect(Baslatma(argumanlar: ["Plaatje", "--geri-yukle-bekle", "x", "--ornek"]).ornek)
        #expect(Baslatma(argumanlar: ["Plaatje", "--geri-yukle-bekle"]).geriYukleBekle == nil)
        #expect(Baslatma(argumanlar: ["Plaatje"]).geriYukleBekle == nil)
    }

    /// R3-26: yedekteki `nil` ayar silinir, aralık dışı değer kırpılır; okunan değerler geri yazılabilir.
    @Test @MainActor func yedekAyarlariGidipGelir() throws {
        #expect(Ayarlar.sesAnahtari == Seslendirici.sesAnahtari)
        #expect(Ayarlar.hizAnahtari == Seslendirici.hizAnahtari)
        let ad = "plaatje-test-\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: ad))
        defer { d.removePersistentDomain(forName: ad) }
        #expect(Ayarlar.yedekAyarlari(d) == YedekAyarlari())

        let tam = YedekAyarlari(adres: "http://127.0.0.1:8317", eszamanli: 3, gunlukSinir: 90,
                                taramaDurumu: .tamamlandi, okumaYaziBoyutu: 21,
                                sesKimligi: "com.apple.voice.premium.nl-NL.Xander", konusmaHizi: .normal)
        Ayarlar.uygula(tam, d)
        #expect(Ayarlar.yedekAyarlari(d) == tam)
        #expect(Ayarlar.oku(d).adres == "http://127.0.0.1:8317")
        #expect(d.string(forKey: Ayarlar.sesAnahtari) == "com.apple.voice.premium.nl-NL.Xander")

        Ayarlar.uygula(YedekAyarlari(adres: "  ", eszamanli: 99, gunlukSinir: 1, okumaYaziBoyutu: 40), d)
        let kirpilmis = Ayarlar.yedekAyarlari(d)
        #expect(kirpilmis.adres == nil)
        #expect(kirpilmis.eszamanli == Ayarlar.eszamanliAraligi.upperBound)
        #expect(kirpilmis.gunlukSinir == Ayarlar.sinirAraligi.lowerBound)
        #expect(kirpilmis.okumaYaziBoyutu == 26)
        // Yedekte olmayan ayarlar silinir: tarama durumu `tarama.json`'dan türetilir, ses ve hız varsayılan.
        for anahtar in [Ayarlar.adresAnahtari, Ayarlar.taramaAnahtari, Ayarlar.sesAnahtari, Ayarlar.hizAnahtari] {
            #expect(d.object(forKey: anahtar) == nil, "\(anahtar)")
        }
    }

    @Test func koyEkranlari() {
        func b(_ ek: [String]) -> Baslatma {
            Baslatma(argumanlar: ["Plaatje", "--ekran", "koy", "--cikti", "/tmp/a.png", "--ornek"] + ek)
        }
        #expect(b([]).ekran == .koy)
        #expect(b([]).ekran?.okuMu == false)
        #expect(b([]).ekran?.kartMi == false)
        #expect(b([]).ekran?.pencereBoyutu == CGSize(width: 1280, height: 800))
        #expect(b(["--yuruyus", "3"]).koyYuruyus == 3)
        #expect(b(["--yuruyus", "-1"]).koyYuruyus == nil)
        #expect(b([]).koyYuruyus == nil)
        #expect(b(["--koy-fare", "ontbijt"]).koyFare == "ontbijt")
        #expect(b(["--ornek-kalabalik", "320", "--yuruyus", "40"]).ornekKalabalik == 320)
        #expect(b(["--ornek-kalabalik", "320", "--yuruyus", "40"]).koyYuruyus == 40)
        #expect(b(["--ornek-kalabalik", "0"]).ornekKalabalik == nil)
    }

    @Test func yuruyusEkranlari() {
        func b(_ ek: [String]) -> Baslatma {
            Baslatma(argumanlar: ["Plaatje", "--ekran", "yuruyus", "--cikti", "/tmp/a.png", "--ornek"] + ek)
        }
        #expect(b([]).ekran == .yuruyus)
        // Yürüyüş Oku değildir: okuyucu açılmaz.
        #expect(b([]).ekran?.okuMu == false)
        #expect(b([]).ekran?.kartMi == false)
        #expect(b([]).yuruyusYonu == nil)
        #expect(!b([]).yuruyusCevap && !b([]).yuruyusBitti)
        #expect(b(["--yuruyus-yon", "kelimeden"]).yuruyusYonu == .kelimeden)
        #expect(b(["--yuruyus-yon", "resimden"]).yuruyusYonu == .resimden)
        #expect(b(["--yuruyus-yon", "yukaridan"]).yuruyusYonu == nil)
        #expect(b(["--yuruyus-cevap"]).yuruyusCevap)
        #expect(b(["--yuruyus-bitti"]).yuruyusBitti)
        // Köyün `--yuruyus <adım>` bayrağı yürüyüş bayraklarıyla karışmaz.
        #expect(b(["--yuruyus-cevap"]).koyYuruyus == nil)
    }

    @Test func ilkEkranlari() {
        func b(_ ad: String) -> Baslatma {
            Baslatma(argumanlar: ["Plaatje", "--ekran", ad, "--cikti", "/tmp/a.png"])
        }
        #expect(b("ilk-tarama").ekran == .ilkTarama)
        #expect(b("ilk-sonuc").ekran == .ilkSonuc)
        // İlk açılış Oku değildir: okuyucu ve kart açılmaz.
        for ad in ["ilk-tarama", "ilk-sonuc"] {
            #expect(b(ad).ekran?.ilkMi == true)
            #expect(b(ad).ekran?.okuMu == false)
            #expect(b(ad).ekran?.kartMi == false)
            #expect(b(ad).ekran?.pencereBoyutu == CGSize(width: 1280, height: 800))
        }
        #expect(b("koy").ekran?.ilkMi == false)
    }

    /// Hikâye ekranları (Plan 4): okuyucu açılmaz (R4-25); zorlama yalnız ekran modunda, `hikaye` ve
    /// `hikaye-ayarsiz` zorlamasız.
    @Test func hikayeEkranlari() {
        func b(_ ad: String, _ ek: [String] = []) -> Baslatma {
            Baslatma(argumanlar: ["Plaatje", "--ekran", ad, "--cikti", "/tmp/a.png"] + ek)
        }
        let tablo: [(String, Baslatma.EkranBolumu, Baslatma.HikayeZorlamasi?)] = [
            ("hikaye", .hikaye, nil), ("hikaye-turkce", .hikayeTurkce, .turkce),
            ("hikaye-ciziliyor", .hikayeCiziliyor, .ciziliyor), ("hikaye-hazirlaniyor", .hikayeHazirlaniyor, .hazirlaniyor),
            ("hikaye-bos", .hikayeBos, .bos), ("hikaye-ayarsiz", .hikayeAyarsiz, nil),
            ("hikaye-ses-yok", .hikayeSesYok, .sesYok),
        ]
        for (ad, bolum, zorlama) in tablo {
            #expect(b(ad).ekran == bolum, "\(ad)")
            #expect(b(ad).ekran?.hikayeMi == true, "\(ad)")
            #expect(b(ad).ekran?.okuMu == false, "\(ad)")
            #expect(b(ad).ekran?.kartMi == false, "\(ad)")
            #expect(b(ad).ekran?.ayarlarMi == false, "\(ad)")
            #expect(b(ad).ekran?.pencereBoyutu == CGSize(width: 1280, height: 800), "\(ad)")
            #expect(b(ad).hikayeZorlamasi == zorlama, "\(ad)")
            #expect(b(ad).kartZorlamasi == nil && b(ad).okuZorlamasi == nil, "\(ad)")
        }
        #expect(b("hikaye-ses-yok", ["--sesler", "yok"]).sesler == .yok)
        for ad in ["oku", "kart", "kitaplik", "koy", "ayarlar"] { #expect(b(ad).ekran?.hikayeMi == false) }
        #expect(b("oku").hikayeZorlamasi == nil)
        // Ekran modu değilse zorlama yok.
        #expect(Baslatma(argumanlar: ["Plaatje", "--ekran", "hikaye-bos"]).hikayeZorlamasi == nil)
    }

    @Test func kartEkranlari() {
        func b(_ ad: String) -> Baslatma {
            Baslatma(argumanlar: ["Plaatje", "--ekran", ad, "--cikti", "/tmp/a.png"])
        }
        // Kart okuyucunun üstünde açılır: hepsi Oku ekranıdır.
        for ad in ["kart", "kart-iskelet", "kart-ciziliyor", "kart-cizilemedi", "kart-yarin",
                   "kart-parcasiz", "kart-fazla", "kart-hata", "kart-uzun"] {
            #expect(b(ad).ekran?.okuMu == true)
            #expect(b(ad).ekran?.kartMi == true)
            #expect(b(ad).okuZorlamasi == nil)
        }
        #expect(b("oku").ekran?.kartMi == false)
        #expect(b("kart").kartZorlamasi == nil)
        #expect(b("kart-iskelet").kartZorlamasi == .iskelet)
        #expect(b("kart-ciziliyor").kartZorlamasi == .ciziliyor)
        #expect(b("kart-cizilemedi").kartZorlamasi == .cizilemedi)
        #expect(b("kart-yarin").kartZorlamasi == .yarin)
        #expect(b("kart-hata").kartZorlamasi == .hata)
        // Parçasız kart başka kelimeyle açılır; "Daha fazla" açık başlar.
        #expect(b("kart-parcasiz").ekran?.kartKelimesi == "fiets")
        #expect(b("kart").ekran?.kartKelimesi == "ziekenhuis")
        #expect(b("kart-fazla").ekran?.kartFazlaAcik == true)
        #expect(b("kart").ekran?.kartFazlaAcik == false)
        // Uzun pencere: tuvaldeki tam ölçüler (280 / 58 / 64) için kart, 900 pt yüksek pencerede.
        #expect(b("kart-uzun").ekran?.uzunPencere == true)
        #expect(b("kart-uzun").ekran?.kartKelimesi == "ziekenhuis")
        #expect(b("kart-uzun").kartZorlamasi == nil)
        #expect(b("kart").ekran?.uzunPencere == false)
        // Üstten sabitlenme çiftleri: aynı kelime önce iskelet, sonra içerik gecikmeli gelir.
        for ad in ["kart-iskelet-yalin", "kart-yalin", "kart-iskelet-fiil", "kart-fiil"] {
            #expect(b(ad).ekran?.kartMi == true)
            #expect(b(ad).ekran?.pencereBoyutu == CGSize(width: 1280, height: 800))
        }
        #expect(b("kart-iskelet-yalin").ekran?.kartKelimesi == "fiets")
        #expect(b("kart-yalin").ekran?.kartKelimesi == "fiets")
        #expect(b("kart-iskelet-fiil").ekran?.kartKelimesi == "opbellen")
        #expect(b("kart-fiil").ekran?.kartKelimesi == "opbellen")
        #expect(b("kart-iskelet-yalin").kartZorlamasi == .iskelet)
        #expect(b("kart-iskelet-fiil").kartZorlamasi == .iskelet)
        #expect(b("kart-yalin").kartZorlamasi == .gecikmeli)
        #expect(b("kart-fiil").kartZorlamasi == .gecikmeli)
        // Pencere boyutu: uzun 1280×900; "Daha fazla" kaydırmalı düzeni (üst solma) görünsün diye kısa.
        #expect(b("kart-uzun").ekran?.pencereBoyutu == CGSize(width: 1280, height: 900))
        #expect(b("kart-fazla").ekran?.pencereBoyutu == CGSize(width: 1280, height: 640))
        #expect(b("kart").ekran?.pencereBoyutu == CGSize(width: 1280, height: 800))
        #expect(b("oku").ekran?.pencereBoyutu == CGSize(width: 1280, height: 800))
        #expect(Baslatma(argumanlar: ["Plaatje", "--ekran", "kart-yarin"]).kartZorlamasi == nil)
    }
}

@Suite struct AyarlarTests {
    private func gecici() -> UserDefaults {
        let ad = "plaatje-test-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: ad)!
        d.removePersistentDomain(forName: ad)
        return d
    }

    @Test func varsayilanlar() {
        let a = Ayarlar.oku(gecici())
        #expect(a == Ayarlar(adres: "", eszamanli: 2, gunlukSinir: 60))
    }

    @Test func yazOkuVeSinirlar() {
        let d = gecici()
        Ayarlar(adres: "  http://100.64.0.10:8318 \n", eszamanli: 9, gunlukSinir: 5).yaz(d)
        let a = Ayarlar.oku(d)
        #expect(a.adres == "http://100.64.0.10:8318")
        #expect(a.eszamanli == 4)
        #expect(a.gunlukSinir == 10)
    }

    @Test func adresDogrulama() {
        #expect(Ayarlar.adresURL("http://100.64.0.10:8318")?.port == 8318)
        #expect(Ayarlar.adresURL(" https://ornek.local ") != nil)
        #expect(Ayarlar.adresURL("100.64.0.10:8318") == nil)
        #expect(Ayarlar.adresURL("ftp://x") == nil)
        #expect(Ayarlar.adresURL("") == nil)
    }
}

private struct SabitGonderici: MesajGonderici {
    let hata: YZHatasi?
    func gonder(_ istek: MesajIstegi) async throws -> MesajYaniti {
        if let hata { throw hata }
        return MesajYaniti(metin: "tamam", girdiToken: 1, ciktiToken: 1)
    }
}

@Suite struct AyarDosyasiSilmeTests {
    @Test func yalnizVerilenDosyaSilinir() throws {
        let klasor = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: klasor, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: klasor) }
        let dosya = klasor.appendingPathComponent("plaatje-ayarlar.json")
        let komsu = klasor.appendingPathComponent("baska.json")
        try Data("{}".utf8).write(to: dosya)
        try Data("{}".utf8).write(to: komsu)
        #expect(AyarIceAktar.dosyayiSil(dosya))
        #expect(!FileManager.default.fileExists(atPath: dosya.path))
        #expect(FileManager.default.fileExists(atPath: komsu.path))
        // Yok olan dosya ve klasör: hiçbir şey silinmez.
        #expect(!AyarIceAktar.dosyayiSil(dosya))
        #expect(!AyarIceAktar.dosyayiSil(klasor))
        #expect(FileManager.default.fileExists(atPath: klasor.path))
        #expect(!AyarIceAktar.dosyayiSil(URL(string: "https://example.invalid/a.json")!))
    }
}

@Suite struct BaglantiTestiTests {
    @Test func istekKucukHaiku() {
        let i = BaglantiTesti.istek
        #expect(i.model == "claude-haiku-5-5")
        #expect(i.maxTokens <= 32)
        #expect(i.jsonSema == nil)
        #expect(!i.dusunme)
    }

    @Test func sonuclarTurkce() async {
        #expect(await BaglantiTesti.dene(SabitGonderici(hata: nil)).metin == "Bağlandı")
        #expect(await BaglantiTesti.dene(SabitGonderici(hata: .yetkisiz)).metin == "Anahtar hatalı")
        #expect(await BaglantiTesti.dene(SabitGonderici(hata: .ayarYok)).metin == "Adres hatalı")
        #expect(await BaglantiTesti.dene(SabitGonderici(hata: .baglantiYok)).metin == "Sunucuya ulaşılamadı")
        #expect(await BaglantiTesti.dene(SabitGonderici(hata: .kesildi)) == .basarili)
        #expect(await BaglantiTesti.dene(SabitGonderici(hata: .sunucu(502))).metin == "Sunucu hatası · 502")
    }

    @Test func genelHataMetinleri() {
        #expect(HataMetni.genel(.ayarYok) == "Adres ya da ayar hatalı")
        #expect(HataMetni.genel(.yetkisiz) == "Anahtar hatalı")
        #expect(HataMetni.genel(.baglantiYok) == "Sunucuya ulaşılamadı")
    }
}

@Suite struct MetinOlusturTests {
    @Test func bosMetinYokSayilir() {
        #expect(metinOlustur("  \n\t ", kaynak: .yapistirma) == nil)
    }

    @Test func baslikIlkDoluSatir() {
        let m = metinOlustur("\n\n  Brief van school  \nBeste ouders, ...", kaynak: .yapistirma)
        #expect(m?.baslik == "Brief van school")
        #expect(m?.kaynak == .yapistirma)
        #expect((m?.sayfalar.count ?? 0) >= 1)
    }

    /// Web sayfasının başlığı ilk satırın yerine geçer (60 karakter kuralıyla); adres metne yazılır.
    @Test func verilenBaslikVeAdres() {
        let m = metinOlustur("Eerste regel van de tekst\nTweede regel", kaynak: .baglanti,
                             baslik: "  Meer kinderen fietsen naar school ", adres: "https://nos.nl/artikel/2563412")
        #expect(m?.baslik == "Meer kinderen fietsen naar school")
        #expect(m?.adres == "https://nos.nl/artikel/2563412")
        #expect(m?.kaynak == .baglanti)
        let uzun = String(repeating: "woord ", count: 20)
        let kisa = metinOlustur("Tekst", kaynak: .baglanti, baslik: uzun)?.baslik
        #expect(kisa == metinBasligi(uzun))
        #expect(kisa?.hasSuffix("…") == true)
        #expect((kisa?.count ?? 99) <= 61)
        // Boş başlık yok sayılır: ilk dolu satır kalır. Adressiz metnin adresi yok.
        let bos = metinOlustur("Brief van school\nBeste ouders", kaynak: .yapistirma, baslik: " \n ")
        #expect(bos?.baslik == "Brief van school")
        #expect(bos?.adres == nil)
        // Metin boşsa başlık onu kurtarmaz.
        #expect(metinOlustur("  ", kaynak: .baglanti, baslik: "Titel") == nil)
    }

    @Test func uzunBaslikSozcukSinirindaKisalir() {
        let b = metinBasligi(String(repeating: "woord ", count: 30), enFazla: 30)
        #expect(b.hasSuffix("…"))
        #expect(b.count <= 31)
        #expect(!b.contains("wo…"))
    }
}
#endif
