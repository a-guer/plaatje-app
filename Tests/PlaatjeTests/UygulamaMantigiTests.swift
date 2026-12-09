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
        let b = Baslatma(argumanlar: ["Plaatje", "--ekran", "koy", "--veri"])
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
        #expect(HataMetni.genel(.ayarYok) == "Anahtar hatalı")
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

    @Test func uzunBaslikSozcukSinirindaKisalir() {
        let b = metinBasligi(String(repeating: "woord ", count: 30), enFazla: 30)
        #expect(b.hasSuffix("…"))
        #expect(b.count <= 31)
        #expect(!b.contains("wo…"))
    }
}
#endif
