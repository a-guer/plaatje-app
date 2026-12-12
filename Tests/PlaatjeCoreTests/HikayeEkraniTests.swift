import Foundation
import Testing
@testable import PlaatjeCore

private func a(_ l: String) -> KelimeAnahtari { KelimeAnahtari(lemma: l, anlamNo: 1) }

@Suite struct HikayeEkraniTests {
    // MARK: Boş durumlar ve metinler

    @Test func bosMetinleriBirebir() {
        #expect(hikayeBosMetni(.kapali) == BosMetni(
            simge: "externaldrive.badge.exclamationmark", baslik: "Hikâyeler şu an açılamıyor",
            aciklama: "Hikâye dosyası okunamadı; dosyaya dokunmadım. Uygulama yeniden açılınca yine denerim.",
            okumayaGit: false))
        #expect(hikayeBosMetni(.ayarYok) == BosMetni(
            simge: "gearshape", baslik: "Hikâye için bağlantı gerekiyor",
            aciklama: "Ayarlar'dan sunucu adresini ve anahtarı girince Ayşe'nin hikâyeleri başlar.",
            okumayaGit: false, ayarlariAc: true))
        #expect(hikayeBosMetni(.azKelime) == BosMetni(
            simge: "book.pages", baslik: "Ayşe seni bekliyor",
            aciklama: "Birkaç kelimenin kartını açınca Ayşe'nin ilk hikâyesi gelir.", okumayaGit: true))
        #expect(hikayeBosMetni(.gecikti) == BosMetni(
            simge: "wifi.slash", baslik: "Ayşe'nin hikâyesi biraz gecikecek",
            aciklama: "Bağlantı gelince yazarım.", okumayaGit: false))
        #expect(hikayeBosMetni(.hakYok) == BosMetni(
            simge: "moon.zzz", baslik: "Bugünün çizimleri kelimelerine ayrıldı",
            aciklama: "Ayşe'nin hikâyesi yarın gelir.", okumayaGit: false))
    }

    /// Yalnız bağlantı eksikken "Ayarları aç" düğmesi görünür (kenar çubuğundaki gibi).
    @Test func ayarlariAcYalnizAyarYokta() {
        #expect(hikayeBosMetni(.ayarYok).ayarlariAc)
        for b in [HikayeBos.kapali, .azKelime, .gecikti, .hakYok] {
            #expect(!hikayeBosMetni(b).ayarlariAc)
        }
        #expect(HikayeMetni.ayarlariAc == "Ayarları aç")
    }

    @Test func ekranMetinleriBirebir() {
        #expect(HikayeMetni.hazirlaniyorBaslik == "Ayşe'nin bugünkü hikâyesi yazılıyor")
        #expect(HikayeMetni.hazirlaniyorAciklama == "Kareler sonra tek tek çizilir.")
        #expect(HikayeMetni.kenarBaslik == "Bu hikâye senin kelimelerinle")
        #expect(HikayeMetni.bittiDugmesi == "Bitti, köye bak")
        #expect(HikayeMetni.yarinNotu == "Yarın yeni bir hikâye gelir. Kaçırırsan biri bekler, birikmez.")
        #expect(HikayeMetni.turkceGoster == "Türkçesini göster")
        #expect(HikayeMetni.turkceGizle == "Türkçesini gizle")
        #expect(HikayeMetni.kenarErisim == "Hikâye, yeni hikâye hazır")
        #expect(HikayeMetni.siradaMetni == "Sırada")
        #expect(HikayeMetni.ciziliyorMetni == "Çiziliyor")
        #expect(HikayeMetni.okumayaGit == "Okumaya git")
        #expect(HikayeMetni.hazirlaniyorSimge == "pencil.and.scribble")
    }

    // MARK: Görünüm (Görev 5)

    /// "Hikâyeler şu an açılamıyor" ilk denetimden önce görünmez (karar henüz "yüklenmedi"); öbür her durum hemen.
    @Test func kapaliYalnizIlkDenetimdenSonra() {
        let h = testHikayesi()
        #expect(!hikayeEkraniGosterilir(.bos(.kapali), ilkDenetimBitti: false))
        #expect(hikayeEkraniGosterilir(.bos(.kapali), ilkDenetimBitti: true))
        for e: HikayeEkrani in [.hikaye(h), .hazirlaniyor, .bos(.ayarYok), .bos(.azKelime), .bos(.gecikti),
                                .bos(.hakYok)] {
            #expect(hikayeEkraniGosterilir(e, ilkDenetimBitti: false), "\(e)")
        }
    }

    /// Yerleşim (R4-29): içerik alanı (iç boşluk dahil) ≥ 1000 pt ise kareler ve kart yan yana; ızgara en çok 700,
    /// kart en az 260 ve kalan. Değilse kart ızgaranın altında, ikisi de en çok 700.
    @Test func yerlesim() {
        // 1280 pencere: içerik 1024 → yan yana, ızgara daralır, kart 260.
        let d1280 = HikayeDuzeni(icerikGenisligi: 1024)
        #expect(d1280 == HikayeDuzeni(yanYana: true, izgara: 684, kart: 260))
        // 1440 pencere (tuval): ızgara 700, kart kalan 404.
        #expect(HikayeDuzeni(icerikGenisligi: 1184) == HikayeDuzeni(yanYana: true, izgara: 700, kart: 404))
        #expect(HikayeDuzeni(icerikGenisligi: 1000).yanYana)
        // Eşiğin altında alt alta.
        #expect(HikayeDuzeni(icerikGenisligi: 999.5) == HikayeDuzeni(yanYana: false, izgara: 700, kart: 700))
        #expect(HikayeDuzeni(icerikGenisligi: 644) == HikayeDuzeni(yanYana: false, izgara: 588, kart: 588))
        #expect(HikayeDuzeni(icerikGenisligi: 0) == HikayeDuzeni(yanYana: false, izgara: 0, kart: 0))
    }

    /// Ekran görüntüsü günlüğündeki durum adı (`ekran: hikâye <durum> kareler <n>`, R4-6).
    @Test func ekranAdlari() {
        #expect(hikayeEkranAdi(.hikaye(testHikayesi())) == "hikaye")
        #expect(hikayeEkranAdi(.hazirlaniyor) == "hazirlaniyor")
        let tablo: [(HikayeBos, String)] = [(.kapali, "bos(kapali)"), (.ayarYok, "bos(ayarYok)"),
                                            (.azKelime, "bos(azKelime)"), (.gecikti, "bos(gecikti)"),
                                            (.hakYok, "bos(hakYok)")]
        for (b, ad) in tablo { #expect(hikayeEkranAdi(.bos(b)) == ad) }
    }

    /// VoiceOver kareyi tek öğe okur: yalnız Hollandaca; Türkçe yalnız "Türkçesini göster" açıkken eklenir.
    @Test func kareErisimEtiketleri() {
        let k = HikayeKaresi(nl: "Het regent.", tr: "Yağmur yağıyor.", sahne: "gösterilmez")
        #expect(kareErisimEtiketi(no: 1, kare: k, turkce: false) == "Kare 1. Het regent.")
        #expect(kareErisimEtiketi(no: 3, kare: k, turkce: true) == "Kare 3. Het regent. Türkçesi: Yağmur yağıyor.")
        #expect(!kareErisimEtiketi(no: 1, kare: k, turkce: true).contains("gösterilmez"))
    }

    @Test func ekranDurumlari() {
        let h = testHikayesi()
        let dolu = HikayeDosyasi(gecerli: h)
        let bos = HikayeDosyasi()
        let secim = HikayeSecimi(kelimeler: [], pencere: 7)
        // Geçerli hikâye her şeyden önce gelir.
        #expect(hikayeEkrani(dosya: dolu, hazirlaniyor: true, karar: .baslat(secim)) == .hikaye(h))
        #expect(hikayeEkrani(dosya: dolu, hazirlaniyor: false, karar: .bekle(.yuklenmedi)) == .hikaye(h))
        // Hazırlanıyor, bekleme nedeninden önce gelir.
        #expect(hikayeEkrani(dosya: bos, hazirlaniyor: true, karar: .bekle(.ayarYok)) == .hazirlaniyor)
        #expect(hikayeEkrani(dosya: bos, hazirlaniyor: false, karar: .baslat(secim)) == .hazirlaniyor)
        let tablo: [(HikayeBeklemeNedeni, HikayeBos)] = [
            (.yuklenmedi, .kapali), (.ayarYok, .ayarYok), (.yakinZamandaDenendi, .gecikti),
            (.cizimHakkiAz, .hakYok), (.azKelime, .azKelime), (.bekleyenVar, .azKelime), (.bugunOkundu, .azKelime),
        ]
        for (n, b) in tablo {
            #expect(hikayeEkrani(dosya: bos, hazirlaniyor: false, karar: .bekle(n)) == .bos(b), "\(n)")
        }
    }

    // MARK: Kareler

    @Test func kareHalleri() {
        let tablo: [(CizimDurumu, KareHali)] = [
            (.hazir("hikayeler/x/kare-1.svg"), .resim("hikayeler/x/kare-1.svg")),
            (.yok, .sirada), (.sirada, .sirada), (.ciziliyor, .ciziliyor),
            (.yarin, .not(.yarin)), (.baglantiYok, .not(.baglantiYok)), (.yogun, .not(.yogun)),
            (.anahtarHatali, .not(.anahtarHatali)), (.ayarHatali, .not(.ayarHatali)),
            (.cizilemedi, .not(.cizilemedi)),
        ]
        for (d, h) in tablo { #expect(kareHali(d) == h, "\(d)") }
        // Notlar kartınkiyle aynı metin, simge ve eylemi taşır (R4-15).
        #expect(KartNotu.yogun.eylem == nil)
        #expect(KartNotu.anahtarHatali.eylem == .ayarlariAc)
        #expect(KartNotu.ayarHatali.eylem == .ayarlariAc)
        #expect(KartNotu.cizilemedi.eylem == .yenidenDene)
    }

    @Test func kareOkunabilirlik() {
        #expect(kareOkunabilir([.hazir("1"), .hazir("2"), .hazir("3"), .cizilemedi]))
        #expect(kareOkunabilir([.hazir("1"), .hazir("2"), .hazir("3"), .hazir("4")]))
        #expect(!kareOkunabilir([.hazir("1"), .hazir("2"), .hazir("3"), .yarin]))
        #expect(!kareOkunabilir([.hazir("1"), .ciziliyor, .hazir("3"), .hazir("4")]))
        #expect(!kareOkunabilir([.hazir("1"), .hazir("2"), .hazir("3")]))
    }

    @Test func bekliyorNoktasi() {
        let okunmamis = HikayeDosyasi(gecerli: testHikayesi())
        #expect(!hikayeBekliyor(dosya: okunmamis, hazirKareler: [1, 2, 3]))
        #expect(hikayeBekliyor(dosya: okunmamis, hazirKareler: [1, 2, 3, 4]))
        #expect(!hikayeBekliyor(dosya: HikayeDosyasi(gecerli: testHikayesi(okundu: hikayeSimdi)),
                                hazirKareler: [1, 2, 3, 4]))
        #expect(!hikayeBekliyor(dosya: HikayeDosyasi(), hazirKareler: [1, 2, 3, 4]))
    }

    /// R4-33: çizilemeyen kare nokta için de "tamam" sayılır (`kareOkunabilir` ile aynı kural); yoksa
    /// tek bozuk kare hikâyeyi hiç göstermez ve okunmamış kalan hikâye sonrakileri de durdurur.
    @Test func bekliyorNoktasiCizilemeyenKareyiTamamSayar() {
        var h = testHikayesi()
        h.cizilemeyenler = [4]
        let dosya = HikayeDosyasi(gecerli: h)
        #expect(hikayeBekliyor(dosya: dosya, hazirKareler: [1, 2, 3]))
        #expect(!hikayeBekliyor(dosya: dosya, hazirKareler: [1, 2]))
        h.cizilemeyenler = [1, 2, 3, 4]
        #expect(hikayeBekliyor(dosya: HikayeDosyasi(gecerli: h), hazirKareler: []))
        h.okundu = hikayeSimdi
        #expect(!hikayeBekliyor(dosya: HikayeDosyasi(gecerli: h), hazirKareler: [1, 2, 3]))
    }

    /// Nokta ile "okundu" aynı kuralı izler: `kareOkunabilir` tutan her durumda nokta da yanar.
    @Test func noktaVeOkunduAyniKural() {
        let durumlar: [CizimDurumu] = [.hazir("k"), .cizilemedi, .sirada, .ciziliyor, .yarin]
        for a in durumlar { for b in durumlar { for c in durumlar { for d in durumlar {
            let dort = [a, b, c, d]
            var h = testHikayesi()
            h.cizilemeyenler = Set(dort.indices.filter { dort[$0] == .cizilemedi }.map { $0 + 1 })
            let hazir = Set(dort.indices.filter { if case .hazir = dort[$0] { true } else { false } }.map { $0 + 1 })
            #expect(hikayeBekliyor(dosya: HikayeDosyasi(gecerli: h), hazirKareler: hazir) == kareOkunabilir(dort))
        }}}}
    }

    // MARK: Başlık satırları

    @Test func ustSatir() {
        let h = testHikayesi(gun: "2026-12-09", olusturma: hikayeAni(2026, 12, 9, 10))
        #expect(hikayeUstSatiri(h, bugun: "2026-12-09", takvim: hikayeTakvimi) == "Günün hikâyesi · 9 Aralık")
        #expect(hikayeUstSatiri(h, bugun: "2026-12-11", takvim: hikayeTakvimi) == "Ayşe'nin hikâyesi · 9 Aralık")
    }

    @Test func kelimeMetni() {
        #expect(hikayeKelimeMetni(sayi: 10, pencere: 7)
                == "Son bir haftada tanıştığın 10 kelime. Hepsini zaten resimlerinden tanıyorsun.")
        #expect(hikayeKelimeMetni(sayi: 5, pencere: 30)
                == "Son günlerde tanıştığın 5 kelime. Hepsini zaten resimlerinden tanıyorsun.")
    }

    // MARK: Altyazı

    @Test func altyaziDortKareyeBolunur() {
        let h = testHikayesi()
        #expect(altyaziMetni(h)
                == "Het regent.\n\nOp het bord staat een vergelijking.\n\nAyşe pakt het krijt.\n\nOpgelost!")
        let gruplar = altyaziParcalari(h, kelimeler: [:], destek: { _ in .hikaye })
        #expect(gruplar.count == 4)
        #expect(gruplar[0].map(\.metin).joined() == "Het regent.")
        #expect(gruplar[1].map(\.metin).joined() == "Op het bord staat een vergelijking.")
        #expect(gruplar[2].map(\.metin).joined() == "Ayşe pakt het krijt.")
        #expect(gruplar[3].map(\.metin).joined() == "Opgelost!")
        #expect(gruplar.joined().allSatisfy { !$0.metin.contains("\n") })
        // Kimlikler belirteç sırasıdır: bölünen ayırıcının parçası aynı kimliği taşır.
        let belirtecler = belirtecle(altyaziMetni(h))
        let ayiricilar = belirtecler.indices.filter { belirtecler[$0].metin.contains("\n\n") }
        #expect(ayiricilar.count == 3)
        #expect(gruplar[0].last?.id == ayiricilar[0] && gruplar[0].last?.metin == ".")
        #expect(gruplar[3].last?.id == belirtecler.count - 1)
    }

    @Test func altyaziHepDortGrup() {
        // Ayırıcının sonrası boş değilse sonraki kareye girer; kare eksikse grup boş kalır.
        let h = testHikayesi(kareler: ["Hoi.", " Dag.", "Ja"])
        let gruplar = altyaziParcalari(h, kelimeler: [:], destek: { _ in .hikaye })
        #expect(gruplar.count == 4)
        #expect(gruplar.map { $0.map(\.metin).joined() } == ["Hoi.", " Dag.", "Ja", ""])
    }

    @Test func altyaziKaresiBulunur() throws {
        let h = testHikayesi()
        let belirtecler = belirtecle(altyaziMetni(h))
        let opgelost = try #require(belirtecler.firstIndex { $0.metin == "Opgelost" })
        let bord = try #require(belirtecler.firstIndex { $0.metin == "bord" })
        let ilkAyirici = try #require(belirtecler.firstIndex { $0.metin.contains("\n\n") })
        #expect(altyaziKaresi(h, belirtec: 0) == 1)
        #expect(altyaziKaresi(h, belirtec: ilkAyirici) == 1)
        #expect(altyaziKaresi(h, belirtec: bord) == 2)
        #expect(altyaziKaresi(h, belirtec: opgelost) == 4)
        #expect(altyaziKaresi(h, belirtec: -1) == nil)
        #expect(altyaziKaresi(h, belirtec: belirtecler.count) == nil)
    }

    @Test func altyaziResimleri() {
        let cozum = SayfaCozumu(sozcukler: [
            SozcukCozumu(i: 0, lemma: "de", tur: .islev, artikel: nil, anlamNo: 1, bagli: nil),
            SozcukCozumu(i: 1, lemma: "kat", tur: .isim, artikel: .de, anlamNo: 1, bagli: nil),
            SozcukCozumu(i: 2, lemma: "slapen", tur: .fiil, artikel: nil, anlamNo: 1, bagli: nil),
        ])
        let h = testHikayesi(kareler: ["De kat slaapt.", "Ayşe lacht.", "Het regent.", "Klaar!"], cozum: cozum)
        let t = hikayeSimdi
        let kelimeler = [a("kat"): KelimeKaydi(
            id: a("kat"), tur: .isim, kart: KartIcerigi(anlam: "kedi", aha: "", artikel: .de),
            cizimler: [CizimKaydi(dosya: "resimler/kat-1-1.svg", teknik: "", sahne: "", tarih: t)],
            eklenme: t, turBelli: true)]

        let yeni = altyaziParcalari(h, kelimeler: kelimeler, destek: { _ in hikayeDestegi(.yeni) })
        let kat = yeni[0].first { $0.metin == "kat" }
        #expect(kat?.resim == "resimler/kat-1-1.svg")
        #expect(kat?.resimBoyutu == 36)
        #expect(kat?.anahtar == a("kat"))

        let bilinen = altyaziParcalari(h, kelimeler: kelimeler, destek: { _ in hikayeDestegi(.bilinen) })
        #expect(bilinen[0].first { $0.metin == "kat" }?.resim == nil)

        #expect(hikayeDestegi(.bilinen) == nil)
        for d in [nil, OgrenmeDurumu.yeni, .tanidik, .oturdu] { #expect(hikayeDestegi(d) == .hikaye) }
        #expect(ResimDestegi.hikaye == ResimDestegi(boyut: 36, saydamlik: 1))
    }
}
