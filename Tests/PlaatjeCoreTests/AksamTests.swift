import Foundation
import Testing
@testable import PlaatjeCore

private final class AksamSaati: @unchecked Sendable {
    private let kilit = NSLock()
    private var t: Date
    init(_ t: Date) { self.t = t }
    var simdi: Date {
        get { kilit.withLock { t } }
        set { kilit.withLock { t = newValue } }
    }
}

@Suite struct AksamTests {
    private let takvim: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return c
    }()

    private func an(_ g: Int, _ sa: Int = 12) -> Date {
        takvim.date(from: DateComponents(year: 2026, month: 12, day: g, hour: sa))!
    }

    private static func k(_ lemma: String) -> KelimeAnahtari { KelimeAnahtari(lemma: lemma, anlamNo: 1) }

    /// Sırası bugün (11 Aralık) gelmiş kayıt; `s` küçüldükçe hatırlama olasılığı düşer.
    private func sirali(_ a: KelimeAnahtari, s: Double = 2, notlar: [Tekrar] = []) -> OgrenmeKaydi {
        let fsrs = FSRSDurumu(stabilite: s, zorluk: 5, sonTekrar: an(5), siradaki: an(10, 4))
        return OgrenmeKaydi(anahtar: a, fsrs: fsrs, ardisikBasari: 2, gecmis: notlar)
    }

    private func kur(_ kayitlar: [OgrenmeKaydi], gun: Int = 11, aksam: AksamOzeti? = nil)
        async throws -> (OgrenmeDefteri, AksamSaati, Depo, URL) {
        let kok = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let depo = try Depo(kok: kok)
        try await depo.dosyaKaydet(try Depo.kodlayici().encode(OgrenmeDosyasi(kayitlar: kayitlar)), .ogrenme)
        if let aksam { try await depo.dosyaKaydet(try Depo.kodlayici().encode(aksam), .aksam) }
        let saat = AksamSaati(an(gun))
        let d = OgrenmeDefteri(depo: depo, saat: { saat.simdi }, takvim: takvim)
        try await d.yukle(kelimeler: [:])
        return (d, saat, depo, kok)
    }

    private func yirmi() -> [OgrenmeKaydi] {
        (0..<20).map { i in sirali(Self.k(String(format: "k%02d", i)), s: 1 + Double(i) * 0.5) }
    }

    private func hepsi(_ kayitlar: [OgrenmeKaydi]) -> Set<KelimeAnahtari> { Set(kayitlar.map(\.anahtar)) }

    // MARK: Seçim

    @Test func enCokOnIkiVeDusukHatirlamaOnce() async throws {
        let kayitlar = yirmi()
        let (d, _, _, _) = try await kur(kayitlar)
        let l = try await d.aksamLambalari(koydekiler: hepsi(kayitlar))
        #expect(l.count == 12)
        #expect(l.first == Self.k("k00"))
        #expect(Set(l) == Set((0..<12).map { Self.k(String(format: "k%02d", $0)) }))
    }

    @Test func secimGunBoyuSabit() async throws {
        var kayitlar = yirmi()
        let (d, saat, _, _) = try await kur(kayitlar)
        let ilk = try await d.aksamLambalari(koydekiler: hepsi(kayitlar))
        // Yeni 5 kelimenin sırası gelir (en düşük olasılıklı): seçim değişmez.
        let yeniler = (0..<5).map { sirali(Self.k("y\($0)"), s: 0.1) }
        kayitlar += yeniler
        try await d.degistir { v in for y in yeniler { v.kayitlar[y.anahtar] = y } }
        #expect(try await d.aksamLambalari(koydekiler: hepsi(kayitlar)) == ilk)
        saat.simdi = an(12)
        let ertesi = try await d.aksamLambalari(koydekiler: hepsi(kayitlar))
        #expect(ertesi.count == 12)
        #expect(ertesi != ilk)
        #expect(await d.anlik().bugun == "2026-12-12")
    }

    @Test func birAySonraEnCokOnIki() async throws {
        let kayitlar = (0..<300).map { sirali(Self.k("w\($0)"), s: 1 + Double($0) * 0.01) }
        let (d, saat, _, _) = try await kur(kayitlar)
        saat.simdi = takvim.date(byAdding: .day, value: 30, to: an(11))!
        let l = try await d.aksamLambalari(koydekiler: hepsi(kayitlar))
        #expect(l.count == 12)
        #expect(await d.anlik().sonukler.count == 12)
    }

    @Test func koyDisiSecilmez() async throws {
        let kayitlar = yirmi()
        let (d, _, _, _) = try await kur(kayitlar)
        var koy = hepsi(kayitlar)
        koy.remove(Self.k("k00"))
        let l = try await d.aksamLambalari(koydekiler: koy)
        #expect(!l.contains(Self.k("k00")))
        #expect(l.count == 12)
    }

    @Test func bugunNotlananSecilmez() async throws {
        let a = Self.k("a"), b = Self.k("b")
        let (d, _, _, _) = try await kur([
            sirali(a, s: 1, notlar: [Tekrar(tarih: an(11, 9), not: .zor, kaynak: .bakti)]),
            sirali(b, s: 2),
        ])
        #expect(try await d.aksamLambalari(koydekiler: [a, b]) == [b])
    }

    // MARK: Cevaplar

    @Test func hatirladimYakar() async throws {
        let kayitlar = yirmi()
        let (d, _, _, _) = try await kur(kayitlar)
        let a = try await d.aksamLambalari(koydekiler: hepsi(kayitlar))[0]
        try await d.yuruyusCevabi(YuruyusCevabi(anahtar: a, hatirladi: true, ilkCevap: true))
        let kalan = try await d.aksamLambalari(koydekiler: hepsi(kayitlar))
        #expect(kalan.count == 11)
        #expect(!kalan.contains(a))
        let kayit = try #require(await d.anlik().kayitlar[a])
        #expect(kayit.gecmis.last?.not == .iyi)
        #expect(kayit.gecmis.last?.kaynak == .yuruyus)
        #expect(await d.anlik().sonukler.count == 11)
    }

    @Test func azSonraYakmaz() async throws {
        let kayitlar = yirmi()
        let (d, _, _, _) = try await kur(kayitlar)
        let a = try await d.aksamLambalari(koydekiler: hepsi(kayitlar))[0]
        try await d.yuruyusCevabi(YuruyusCevabi(anahtar: a, hatirladi: false, ilkCevap: true))
        #expect(try await d.aksamLambalari(koydekiler: hepsi(kayitlar)).count == 12)
        let kayit = try #require(await d.anlik().kayitlar[a])
        #expect(kayit.gecmis.last?.not == .unuttu)
        #expect(kayit.ardisikBasari == 0)
    }

    @Test func tekrarlananKartLambasiKaydedilir() async throws {
        let kayitlar = yirmi()
        let (d, _, _, _) = try await kur(kayitlar)
        let secim = try await d.aksamLambalari(koydekiler: hepsi(kayitlar))
        let a = secim[0]
        func karti(_ x: KelimeAnahtari) -> YuruyusKarti {
            YuruyusKarti(id: x, lemma: x.lemma, artikel: nil, anlam: "-", resim: "r.svg",
                         yer: .deYakasi, yon: .resimden)
        }
        var y = AksamYuruyusu(kartlar: secim.prefix(3).map(karti))
        y.goster()
        let ilk = y.azSonra()
        try await d.yuruyusCevabi(#require(ilk))
        for _ in 0..<2 { try await d.yuruyusCevabi(y.hatirladim()) }
        let tekrar = y.hatirladim()
        #expect(tekrar.anahtar == a)
        #expect(tekrar.ilkCevap == false)
        try await d.yuruyusCevabi(tekrar)
        let kalan = try await d.aksamLambalari(koydekiler: hepsi(kayitlar))
        #expect(!kalan.contains(a))
        let kayit = try #require(await d.anlik().kayitlar[a])
        let bugunkuler = kayit.gecmis.filter { Zamanlayici.gun($0.tarih, takvim: takvim) == "2026-12-11" }
        #expect(bugunkuler.map(\.not) == [.unuttu])
    }

    @Test func okumadaGecilenYanar() async throws {
        let kayitlar = yirmi()
        let (d, _, _, _) = try await kur(kayitlar)
        let a = try await d.aksamLambalari(koydekiler: hepsi(kayitlar))[0]
        try await d.sayfaGecildi([SinyalSozcugu(anahtar: a, tur: .isim)], siklik: nil)
        #expect(await d.anlik().kayitlar[a]?.gecmis.last?.not == .iyi)
        let kalan = try await d.aksamLambalari(koydekiler: hepsi(kayitlar))
        #expect(kalan.count == 11)
        #expect(!kalan.contains(a))
    }

    @Test func aksamOzetiGecmistenOnarilir() async throws {
        let a = Self.k("a"), b = Self.k("b")
        let notlu = sirali(a, s: 1, notlar: [Tekrar(tarih: an(11, 9), not: .iyi, kaynak: .yuruyus)])
        let (_, _, depo, kok) = try await kur(
            [notlu, sirali(b, s: 2)],
            aksam: AksamOzeti(gun: "2026-12-11", secilenler: [a, b], yakilanlar: []))
        // Yeni defter: çökme sonrası açılış.
        let d2 = OgrenmeDefteri(depo: depo, saat: { self.an(11) }, takvim: takvim)
        try await d2.yukle(kelimeler: [:])
        #expect(try await d2.aksamLambalari(koydekiler: [a, b]) == [b])
        _ = kok
    }

    // MARK: Durum makinesi

    private func kartlar(_ n: Int) -> [YuruyusKarti] {
        (0..<n).map { i in
            let a = Self.k("c\(i)")
            return YuruyusKarti(id: a, lemma: a.lemma, artikel: nil, anlam: "-", resim: "r.svg",
                                yer: .kanal, yon: .resimden)
        }
    }

    @Test func yuruyusDurumMakinesi() {
        let k = kartlar(3)
        var y = AksamYuruyusu(kartlar: k)
        #expect(y.simdiki == k[0])
        #expect(!y.gosterildi)
        y.goster()
        #expect(y.gosterildi)
        #expect(y.kalanMetni == "3 lamba kaldı")
        #expect(y.azSonra() == YuruyusCevabi(anahtar: k[0].id, hatirladi: false, ilkCevap: true))
        #expect(!y.gosterildi)
        #expect(y.simdiki == k[1])
        #expect(y.hatirladim() == YuruyusCevabi(anahtar: k[1].id, hatirladi: true, ilkCevap: true))
        #expect(y.hatirladim() == YuruyusCevabi(anahtar: k[2].id, hatirladi: true, ilkCevap: true))
        #expect(y.simdiki == k[0])
        #expect(y.kalanMetni == "1 lamba kaldı")
        #expect(y.hatirladim() == YuruyusCevabi(anahtar: k[0].id, hatirladi: true, ilkCevap: false))
        #expect(y.bitti)
        #expect(y.lambalar == [true, true, true])
        #expect(y.kalanMetni == "Hepsi yandı. Köyün aydınlık.")
    }

    /// Arayüzün cevap kapısı: kart gösterilmeden gelen cevap (ör. "Göster"e çift tıklamanın ikincisi
    /// yerine gelen "Hatırladım"a düşer) yok sayılır; durum değişmez, olay yok.
    @Test func gostermedenCevapYokSayilir() {
        let k = kartlar(2)
        var y = AksamYuruyusu(kartlar: k)
        #expect(!y.cevaplanabilir)
        #expect(y.cevapla(hatirladi: true) == nil)
        #expect(y.cevapla(hatirladi: false) == nil)
        #expect(y == AksamYuruyusu(kartlar: k))
        #expect(y.lambalar == [false, false])

        y.goster()
        #expect(y.cevaplanabilir)
        #expect(y.cevapla(hatirladi: true) == YuruyusCevabi(anahtar: k[0].id, hatirladi: true, ilkCevap: true))
        // Sonraki kart henüz gösterilmedi: art arda ikinci cevap da yok sayılır.
        #expect(!y.cevaplanabilir)
        #expect(y.cevapla(hatirladi: true) == nil)
        #expect(y.simdiki == k[1])
        #expect(y.lambalar == [true, false])

        y.goster()
        #expect(y.cevapla(hatirladi: false) == YuruyusCevabi(anahtar: k[1].id, hatirladi: false, ilkCevap: true))
        // Yeniden gelen kart: "Az sonra" olay vermez ama kart ilerler; "Hatırladım" lambayı yakar (R2-4).
        y.goster()
        #expect(y.cevapla(hatirladi: true) == YuruyusCevabi(anahtar: k[1].id, hatirladi: true, ilkCevap: false))
        #expect(y.bitti)
        // Kart kalmadı: gösterilemez, cevap yok (etkisiz olay hiç doğmaz).
        y.goster()
        #expect(!y.cevaplanabilir)
        #expect(y.cevapla(hatirladi: true) == nil)
        #expect(y.lambalar == [true, true])
    }

    @Test func ikiKezDonduktenSonraCikar() {
        var y = AksamYuruyusu(kartlar: kartlar(1))
        #expect(y.azSonra() != nil)
        #expect(y.azSonra() == nil)
        #expect(!y.bitti)
        #expect(y.azSonra() == nil)
        #expect(y.bitti)
        #expect(y.lambalar == [false])
        #expect(y.kalanMetni == "Kalanlar yarına kalır, sorun değil.")
    }

    // MARK: Yön ve metinler

    @Test func yonKararli() {
        let a = Self.k("fiets")
        #expect(YuruyusYonu.yon(a, gun: "2026-12-11") == YuruyusYonu.yon(a, gun: "2026-12-11"))
        let kelimeden = (0..<300).filter {
            YuruyusYonu.yon(Self.k("kelime\($0)"), gun: "2026-12-11") == .kelimeden
        }.count
        let oran = Double(kelimeden) / 300
        #expect(oran >= 0.25 && oran <= 0.42)
    }

    @Test func sureMetni() {
        #expect(yuruyusSuresiMetni(6) == "Yaklaşık 2 dakika")
        #expect(yuruyusSuresiMetni(1) == "Yaklaşık 1 dakika")
        #expect(yuruyusSuresiMetni(12) == "Yaklaşık 3 dakika")
    }

    @Test func sorular() {
        let s = yuruyusSorusu(yer: .hetYakasi, artikel: .het, yon: .resimden)
        #expect(s.yerSatiri == "het yakasında bir ev")
        #expect(s.yerSimgesi == "house.fill")
        #expect(s.yerVurgusu == .het)
        #expect(s.soru == "Bu evde kim oturuyor?")
        #expect(s.ipucu == "Kelimeyi içinden söyle, sonra bak.")
        let t = yuruyusSorusu(yer: .kanal, artikel: nil, yon: .kelimeden)
        #expect(t.yerSatiri == "kanalda bir tekne")
        #expect(t.soru == "Teknesini gözünün önüne getir.")
        #expect(t.ipucu == "Resmi düşün, sonra bak.")
        #expect(yuruyusSorusu(yer: .pazar, artikel: nil, yon: .resimden).soru == "Bu tezgâhın sahibi kim?")
        #expect(lambaErisimMetni(yanan: 2, toplam: 6) == "Yanan lamba: 2 / 6")
    }

    @Test func kartlarEksikleriAtlar() {
        let tarih = an(11)
        let kart = KartIcerigi(anlam: "bisiklet", aha: "-", artikel: .de)
        let cizim = CizimKaydi(dosya: "f.svg", teknik: "t", sahne: "s", tarih: tarih)
        let iyi = KelimeKaydi(id: Self.k("fiets"), tur: .isim, kart: kart, cizimler: [cizim], eklenme: tarih)
        let cizimsiz = KelimeKaydi(id: Self.k("huis"), tur: .isim, kart: kart, eklenme: tarih)
        let turSiz = KelimeKaydi(id: Self.k("xx"), tur: .diger, kart: kart, cizimler: [cizim], eklenme: tarih)
        let islev = KelimeKaydi(id: Self.k("de"), tur: .islev, kart: kart, cizimler: [cizim], eklenme: tarih)
        let kelimeler = Dictionary(uniqueKeysWithValues: [iyi, cizimsiz, turSiz, islev].map { ($0.id, $0.self) })
        let sonuc = yuruyusKartlari([iyi.id, cizimsiz.id, turSiz.id, islev.id, Self.k("yok")],
                                    kelimeler: kelimeler, gun: "2026-12-11")
        #expect(sonuc.map(\.id) == [iyi.id])
        #expect(sonuc[0].yer == .deYakasi)
        #expect(sonuc[0].resim == "f.svg")
        #expect(sonuc[0].anlam == "bisiklet")
    }
}

@Test func gosterimdenHemenSonraDugmeCevabiYokSayilir() {
    // Çift tıklama süresi 0,5 sn: gösterimden sonraki 0,5 sn içinde düğme cevabı yok sayılır.
    let kabul = AksamYuruyusu.dugmeCevabiKabul
    #expect(kabul(nil, 100, 0.5))
    #expect(!kabul(100, 100, 0.5))
    #expect(!kabul(100, 100.49, 0.5))
    #expect(kabul(100, 100.5, 0.5))
    #expect(kabul(100, 130, 0.5))
    // Saat geri gitmiş gibi görünürse (olmamalı) cevap kaybolmaz.
    #expect(kabul(100, 99, 0.5))
}

@Test func yavasCiftTiklamaAyariCevabiYutmaz() {
    // Plan 2 NB2: erişilebilirlik için çift tıklama süresi saniyelerce olabilir; bekleme 0,5 sn ile sınırlı.
    let kabul = AksamYuruyusu.dugmeCevabiKabul
    #expect(AksamYuruyusu.cevapBeklemesiSiniri == 0.5)
    #expect(!kabul(100, 100.4, 3))
    #expect(kabul(100, 100.5, 3))
    #expect(kabul(100, 101, 5))
    // Daha kısa sistem süresi olduğu gibi kullanılır.
    #expect(kabul(100, 100.3, 0.25))
}
