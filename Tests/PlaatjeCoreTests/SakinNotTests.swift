import Testing
@testable import PlaatjeCore

@Suite struct SakinNotTests {
    /// Kolaylaştırma hatalarının sakin notları (Görev 4 tablosu): metin, simge, eylem ve kendiliğinden
    /// yeniden deneme birebir; `ayarYok` ayarların durumuna göre iki biçimde.
    @Test func kolaylastirmaNotlari() {
        func not(_ h: YZHatasi, _ tamam: Bool = false) -> SakinNot { SakinNotlar.kolaylastirma(h, ayarlarTamam: tamam) }

        let baglanti = SakinNot(simge: "wifi.slash", metin: "Bağlantı yok, gelince kolaylaştırırım",
                                eylem: .yenidenDene, kendiligindenYeniden: true)
        #expect(not(.baglantiYok) == baglanti)
        #expect(not(.baglantiYok, true) == baglanti)
        #expect(not(.sunucu(502)) == baglanti)
        #expect(not(.sunucu(500), true) == baglanti)

        #expect(not(.kotaDoldu) == SakinNot(simge: "hourglass", metin: "Şu an yoğun, biraz sonra yeniden denerim",
                                             eylem: .yenidenDene, kendiligindenYeniden: true))

        #expect(not(.ayarYok, false) == SakinNot(simge: "gearshape", metin: "Kolaylaştırmak için bağlantıyı kur",
                                                  eylem: .ayarlar, kendiligindenYeniden: false))
        #expect(not(.ayarYok, true) == SakinNot(simge: "gearshape", metin: "Sunucu adresini kontrol et",
                                                 eylem: .ayarlar, kendiligindenYeniden: false))

        #expect(not(.yetkisiz) == SakinNot(simge: "key", metin: "Bağlantı anahtarı kabul edilmedi",
                                            eylem: .ayarlar, kendiligindenYeniden: false))
        #expect(not(.yetkisiz, true) == not(.yetkisiz))

        let olmadi = SakinNot(simge: "exclamationmark.circle", metin: "Bu sayfayı şu an kolaylaştıramadım",
                              eylem: .yenidenDene, kendiligindenYeniden: false)
        for h in [YZHatasi.kesildi, .bicim, .reddedildi] {
            #expect(not(h) == olmadi, "\(h)")
            #expect(not(h, true) == olmadi, "\(h)")
        }

        #expect(SakinNotlar.zatenKolay == "Bu sayfa zaten kolay; asıl metni okuyorsun")
        #expect(SakinNotlar.yenidenDenemeSuresi == .seconds(60))
    }

    /// Notun düğmesi (R3-25: görünüm metin seçmez): kendiliğinden yeniden denenen not "şimdi dene",
    /// öbür yeniden deneme "tekrar dene", ayar notu "Ayarlar'ı aç"; eylemsiz notta düğme yok.
    @Test func dugmeEtiketleri() {
        #expect(SakinNotlar.kolaylastirma(.baglantiYok, ayarlarTamam: true).dugme == "şimdi dene")
        #expect(SakinNotlar.kolaylastirma(.kotaDoldu, ayarlarTamam: true).dugme == "şimdi dene")
        #expect(SakinNotlar.kolaylastirma(.bicim, ayarlarTamam: true).dugme == "tekrar dene")
        #expect(SakinNotlar.kolaylastirma(.ayarYok, ayarlarTamam: false).dugme == "Ayarlar'ı aç")
        #expect(SakinNotlar.kolaylastirma(.yetkisiz, ayarlarTamam: true).dugme == "Ayarlar'ı aç")
        #expect(SakinNot(simge: "info.circle", metin: "x", eylem: .yok, kendiligindenYeniden: false).dugme == nil)
    }

    /// Örnek kitaplıkta kolaylaştırma ağa çıkamaz: not Ayarlar'a (salt okunur) götürmez, düğmesizdir.
    @Test func ornekteKapali() {
        #expect(SakinNotlar.ornekteKapali == SakinNot(simge: "lock", metin: "Örnek kitaplıkta kapalı",
                                                      eylem: .yok, kendiligindenYeniden: false))
        #expect(SakinNotlar.ornekteKapali.dugme == nil)
    }

    /// Çeviri notları (Görev 5): Görev 4 tablosunun aynısı, çeviriye özgü metinlerle.
    @Test func notMetinleri() {
        func not(_ h: YZHatasi, _ tamam: Bool = false) -> SakinNot { SakinNotlar.ceviri(h, ayarlarTamam: tamam) }

        let baglanti = SakinNot(simge: "wifi.slash", metin: "Bağlantı yok, gelince çeviririm",
                                eylem: .yenidenDene, kendiligindenYeniden: true)
        #expect(not(.baglantiYok) == baglanti)
        #expect(not(.baglantiYok, true) == baglanti)
        #expect(not(.sunucu(502)) == baglanti)
        #expect(not(.kotaDoldu) == SakinNot(simge: "hourglass", metin: "Şu an yoğun, biraz sonra yeniden denerim",
                                             eylem: .yenidenDene, kendiligindenYeniden: true))
        #expect(not(.ayarYok, false) == SakinNot(simge: "gearshape", metin: "Çeviri için bağlantıyı kur",
                                                  eylem: .ayarlar, kendiligindenYeniden: false))
        #expect(not(.ayarYok, true) == SakinNot(simge: "gearshape", metin: "Sunucu adresini kontrol et",
                                                 eylem: .ayarlar, kendiligindenYeniden: false))
        #expect(not(.yetkisiz) == SakinNot(simge: "key", metin: "Bağlantı anahtarı kabul edilmedi",
                                            eylem: .ayarlar, kendiligindenYeniden: false))
        let olmadi = SakinNot(simge: "exclamationmark.circle", metin: "Bu cümleyi şu an çeviremedim",
                              eylem: .yenidenDene, kendiligindenYeniden: false)
        for h in [YZHatasi.kesildi, .bicim, .reddedildi] {
            #expect(not(h) == olmadi, "\(h)")
            #expect(not(h, true) == olmadi, "\(h)")
        }
    }

    /// Örnek kitaplık ağsızdır: bağlantı kurulmamış hatası "Örnek kitaplıkta kapalı" olur (Ayarlar orada salt
    /// okunur); öbür hatalar olağan nottur. Kolaylaştırma ve çeviri aynı kuralı izler.
    @Test func ornekteAyarYokKapali() {
        #expect(SakinNotlar.ceviri(.ayarYok, ayarlarTamam: false, ornek: true) == SakinNotlar.ornekteKapali)
        #expect(SakinNotlar.kolaylastirma(.ayarYok, ayarlarTamam: false, ornek: true) == SakinNotlar.ornekteKapali)
        #expect(SakinNotlar.ceviri(.ayarYok, ayarlarTamam: false, ornek: false)
                == SakinNotlar.ceviri(.ayarYok, ayarlarTamam: false))
        #expect(SakinNotlar.ceviri(.baglantiYok, ayarlarTamam: false, ornek: true)
                == SakinNotlar.ceviri(.baglantiYok, ayarlarTamam: false))
        #expect(SakinNotlar.kolaylastirma(.bicim, ayarlarTamam: true, ornek: true)
                == SakinNotlar.kolaylastirma(.bicim, ayarlarTamam: true))
    }
}
