import Foundation
import Testing
@testable import PlaatjeCore

private func a(_ l: String) -> KelimeAnahtari { KelimeAnahtari(lemma: l, anlamNo: 1) }

private func once(gun: Int = 0, saat: Int = 0) -> Date {
    hikayeSimdi.addingTimeInterval(-Double(gun) * 86_400 - Double(saat) * 3_600)
}

/// Kartlı, çizimli, türü belli bir isim (köyde evi olur).
private func kelime(_ lemma: String, eklenme: Date) -> KelimeKaydi {
    KelimeKaydi(id: a(lemma), tur: .isim, kart: KartIcerigi(anlam: "anlam-\(lemma)", aha: "", artikel: .de),
                cizimler: [CizimKaydi(dosya: "resimler/\(lemma)-1-1.svg", teknik: "", sahne: "", tarih: eklenme)],
                eklenme: eklenme, turBelli: true)
}

/// Plan 2'nin ilk bakışı: `Zamanlayici.ilk(.unuttu, …)` ve bir `.ilkBakis` tekrarı.
private func bakilmis(_ lemma: String, ilkBakis: Date) -> OgrenmeKaydi {
    var k = OgrenmeKaydi(anahtar: a(lemma), fsrs: Zamanlayici.ilk(.unuttu, simdi: ilkBakis, takvim: hikayeTakvimi))
    k.tekrarEkle(Tekrar(tarih: ilkBakis, not: .unuttu, kaynak: .ilkBakis))
    return k
}

/// (lemma, ilk bakış = eklenme) çiftlerinden seçim.
private func sec(_ adaylar: [(String, Date)], ekKelimeler: [KelimeKaydi] = [], ekKayitlar: [OgrenmeKaydi] = [],
                 oncekiler: Set<KelimeAnahtari> = []) -> HikayeSecimi? {
    var kelimeler: [KelimeAnahtari: KelimeKaydi] = [:]
    var kayitlar: [KelimeAnahtari: OgrenmeKaydi] = [:]
    for (l, t) in adaylar {
        kelimeler[a(l)] = kelime(l, eklenme: t)
        kayitlar[a(l)] = bakilmis(l, ilkBakis: t)
    }
    for k in ekKelimeler { kelimeler[k.id] = k }
    for k in ekKayitlar { kayitlar[k.anahtar] = k }
    let anlik = OgrenmeAnligi(kayitlar: kayitlar, tarama: nil, bugun: "2026-12-11", sonukler: [])
    return hikayeKelimeleri(koy: koyKelimeleri(kelimeler, sonukler: []), kelimeler: kelimeler, anlik: anlik,
                            oncekiler: oncekiler, simdi: hikayeSimdi, takvim: hikayeTakvimi)
}

private func lemmalar(_ s: HikayeSecimi?) -> [String] { s?.kelimeler.map(\.anahtar.lemma) ?? [] }

@Suite struct HikayeSecimiTests {
    // MARK: Kelime seçimi (K2)

    @Test func yediGunlukPencere() throws {
        let s = try #require(sec([("bord", once(gun: 5)), ("kat", once(gun: 9)), ("fiets", once(gun: 2)),
                                  ("krijt", once(gun: 6)), ("regenjas", once(gun: 3))]))
        #expect(s.pencere == 7)
        #expect(lemmalar(s) == ["fiets", "regenjas", "bord", "krijt"])
        let ilk = s.kelimeler[0]
        #expect(ilk.tur == .isim && ilk.artikel == .de && ilk.anlam == "anlam-fiets")
        #expect(ilk.ilkBakis == once(gun: 2))
    }

    @Test func pencereOtuzGuneGenisler() throws {
        let s = try #require(sec([("fiets", once(gun: 2)), ("bord", once(gun: 20)),
                                  ("krijt", once(gun: 25)), ("kat", once(gun: 25))]))
        #expect(s.pencere == 30)
        // Eşit ilk bakışta `description` artan.
        #expect(lemmalar(s) == ["fiets", "bord", "kat", "krijt"])
    }

    @Test func azsaSecimYok() {
        #expect(sec([("fiets", once(gun: 1)), ("bord", once(gun: 2)), ("kat", once(gun: 3))]) == nil)
        // 30 günün dışındakiler sayılmaz.
        #expect(sec([("fiets", once(gun: 1)), ("bord", once(gun: 2)), ("kat", once(gun: 3)),
                     ("krijt", once(gun: 31))]) == nil)
    }

    @Test func bilinenVeBakilmamisAtlanir() throws {
        let t = once(gun: 0, saat: 1)
        var bilinen = bakilmis("leraar", ilkBakis: t)
        bilinen.fsrs?.stabilite = 120
        #expect(bilinen.durum == .bilinen)
        let bakilmamis = OgrenmeKaydi(anahtar: a("durven"))
        let s = try #require(sec([("fiets", once(gun: 1)), ("bord", once(gun: 2)), ("kat", once(gun: 3)),
                                  ("krijt", once(gun: 4))],
                                 ekKelimeler: [kelime("leraar", eklenme: t), kelime("durven", eklenme: t),
                                               kelime("oma", eklenme: t)],
                                 ekKayitlar: [bilinen, bakilmamis]))
        #expect(lemmalar(s) == ["fiets", "bord", "kat", "krijt"])
        // Üçü de en yeni olduğu hâlde: bilinen, bakılmamış ve öğrenme kaydı hiç olmayan seçilmez.
        #expect(sec([("fiets", once(gun: 1)), ("bord", once(gun: 2)), ("kat", once(gun: 3))],
                    ekKelimeler: [kelime("leraar", eklenme: t), kelime("durven", eklenme: t)],
                    ekKayitlar: [bilinen, bakilmamis]) == nil)
    }

    @Test func oncekilerSonaKalir() throws {
        // 12 aday, hepsi son 7 günde; k0 en yeni, k11 en eski. k0, k1, k2 önceki hikâyelerde kullanıldı.
        let adaylar = (0..<12).map { ("k\(String(format: "%02d", $0))", once(saat: $0)) }
        let s = try #require(sec(adaylar, oncekiler: [a("k00"), a("k01"), a("k02")]))
        #expect(s.kelimeler.count == HikayeKurali.enCokKelime)
        #expect(lemmalar(s) == ["k03", "k04", "k05", "k06", "k07", "k08", "k09", "k10", "k11", "k00"])
    }

    @Test func ilkBakisGecmistenGelir() throws {
        // Kart 40 gün önce açılmış ama kelimeye ilk kez 3 gün önce bakılmış: ilk bakış geçmişten gelir.
        let s = try #require(sec([("fiets", once(gun: 1)), ("bord", once(gun: 2)), ("kat", once(gun: 4))],
                                 ekKelimeler: [kelime("krijt", eklenme: once(gun: 40))],
                                 ekKayitlar: [bakilmis("krijt", ilkBakis: once(gun: 3))]))
        #expect(s.pencere == 7)
        #expect(lemmalar(s) == ["fiets", "bord", "krijt", "kat"])
        #expect(s.kelimeler.first { $0.anahtar == a("krijt") }?.ilkBakis == once(gun: 3))
    }

    @Test func ilkBakisYoksaEklenme() throws {
        // `.ilkBakis` tekrarı geçmişten düşmüşse `KoyKelimesi.eklenme` kullanılır.
        var k = OgrenmeKaydi(anahtar: a("krijt"),
                             fsrs: Zamanlayici.ilk(.unuttu, simdi: once(gun: 1), takvim: hikayeTakvimi))
        k.tekrarEkle(Tekrar(tarih: once(gun: 1), not: .zor, kaynak: .bakti))
        let s = try #require(sec([("fiets", once(gun: 1)), ("bord", once(gun: 2)), ("kat", once(gun: 3))],
                                 ekKelimeler: [kelime("krijt", eklenme: once(gun: 20))], ekKayitlar: [k]))
        #expect(s.pencere == 30)
        #expect(s.kelimeler.first { $0.anahtar == a("krijt") }?.ilkBakis == once(gun: 20))
    }

    // MARK: Başlatma kararı (K1)

    private var secim: HikayeSecimi {
        sec([("fiets", once(gun: 1)), ("bord", once(gun: 2)), ("kat", once(gun: 3)), ("krijt", once(gun: 4))])!
    }

    private func karar(_ dosya: HikayeDosyasi = HikayeDosyasi(), secim: HikayeSecimi?? = .none,
                       ayarlarTamam: Bool = true, kareHakki: Int = 40, basarisizlar: [Date] = [],
                       araligiAtla: Bool = false, simdi: Date = hikayeSimdi) -> HikayeKarari {
        hikayeKarari(dosya: dosya, secim: secim ?? self.secim, ayarlarTamam: ayarlarTamam, kareHakki: kareHakki,
                     basarisizlar: basarisizlar, araligiAtla: araligiAtla, simdi: simdi, takvim: hikayeTakvimi)
    }

    private func dosya(okundu: Date?, olusturma: Date = once(gun: 1)) -> HikayeDosyasi {
        HikayeDosyasi(gecerli: testHikayesi(olusturma: olusturma, okundu: okundu))
    }

    @Test func kararSirasi() {
        let s = secim
        let okunmamis = dosya(okundu: nil)
        let tablo: [(HikayeKarari, HikayeKarari, String)] = [
            (karar(ayarlarTamam: false), .bekle(.ayarYok), "ayar yok"),
            (karar(okunmamis), .bekle(.bekleyenVar), "okunmamış geçerli"),
            (karar(dosya(okundu: once(saat: 1))), .bekle(.bugunOkundu), "bugün okunmuş"),
            (karar(dosya(okundu: once(gun: 1))), .baslat(s), "dün okunmuş"),
            (karar(secim: .some(nil)), .bekle(.azKelime), "seçim yok"),
            (karar(kareHakki: 3), .bekle(.cizimHakkiAz), "hak az"),
            (karar(), .baslat(s), "hiç hikâye yok"),
            // Öncelik: ilk tutan kural kazanır.
            (karar(okunmamis, ayarlarTamam: false), .bekle(.ayarYok), "ayar > bekleyen"),
            (karar(okunmamis, secim: .some(nil), kareHakki: 0), .bekle(.bekleyenVar), "bekleyen > az kelime"),
            (karar(dosya(okundu: once(saat: 1)), basarisizlar: [once(saat: 0)]), .bekle(.bugunOkundu),
             "okundu > deneme"),
            (karar(secim: .some(nil), basarisizlar: [once(saat: 0)]), .bekle(.yakinZamandaDenendi),
             "deneme > az kelime"),
            (karar(secim: .some(nil), kareHakki: 0), .bekle(.azKelime), "az kelime > hak"),
        ]
        for (gelen, beklenen, ad) in tablo { #expect(gelen == beklenen, "\(ad)") }
    }

    @Test func okunmamisVarkenYeniYok() {
        // On gün gelinmese de tek hikâye bekler; yenisi doğmaz.
        let d = dosya(okundu: nil, olusturma: once(gun: 10))
        #expect(karar(d, simdi: hikayeSimdi.addingTimeInterval(10 * 86_400)) == .bekle(.bekleyenVar))
    }

    @Test func gecYarisiOkunanOncekiGune() {
        let d = dosya(okundu: hikayeAni(2026, 12, 12, 0, 30))
        #expect(karar(d, simdi: hikayeAni(2026, 12, 12, 1, 0)) == .bekle(.bugunOkundu))
        #expect(karar(d, simdi: hikayeAni(2026, 12, 12, 9, 0)) == .baslat(secim))
        // Saat geri alınmışsa da (okunma "gelecekte") bugün okunmuş sayılır.
        #expect(karar(d, simdi: hikayeAni(2026, 12, 11, 9, 0)) == .bekle(.bugunOkundu))
    }

    @Test func gundeUcDenemeSiniri() {
        let uc = [hikayeAni(2026, 12, 11, 9), hikayeAni(2026, 12, 11, 10), hikayeAni(2026, 12, 11, 11)]
        #expect(karar(basarisizlar: uc) == .bekle(.yakinZamandaDenendi))
        #expect(karar(basarisizlar: uc, araligiAtla: true) == .bekle(.yakinZamandaDenendi))
        #expect(karar(basarisizlar: uc, simdi: hikayeAni(2026, 12, 11, 23)) == .bekle(.yakinZamandaDenendi))

        let bir = [hikayeAni(2026, 12, 11, 11, 50)]
        #expect(karar(basarisizlar: bir) == .bekle(.yakinZamandaDenendi))
        #expect(karar(basarisizlar: bir, simdi: hikayeAni(2026, 12, 11, 12, 6)) == .baslat(secim))

        let dun = [hikayeAni(2026, 12, 10, 9), hikayeAni(2026, 12, 10, 10), hikayeAni(2026, 12, 10, 11)]
        #expect(karar(basarisizlar: dun) == .baslat(secim))
    }

    @Test func baglantiDonusuAraligiAtlar() {
        #expect(karar(basarisizlar: [hikayeAni(2026, 12, 11, 11, 50)], araligiAtla: true) == .baslat(secim))
    }

    @Test func yenidenDenemeZamani() {
        func zaman(_ b: [Date]) -> Date? {
            hikayeYenidenDenemeZamani(basarisizlar: b, simdi: hikayeSimdi, takvim: hikayeTakvimi)
        }
        #expect(zaman([hikayeAni(2026, 12, 11, 11, 50)]) == hikayeAni(2026, 12, 11, 12, 5))
        #expect(zaman([hikayeAni(2026, 12, 11, 9), hikayeAni(2026, 12, 11, 10), hikayeAni(2026, 12, 11, 11, 50)])
                == nil)
        #expect(zaman([]) == nil)
        // Bekleme bitmişse yeniden deneme zamanı yok.
        #expect(zaman([hikayeAni(2026, 12, 11, 11, 40)]) == nil)
    }

    @Test func hakAzsaBaslamaz() {
        #expect(karar(kareHakki: 3) == .bekle(.cizimHakkiAz))
        #expect(karar(kareHakki: 4) == .baslat(secim))
        #expect(HikayeKurali.kelimeRezervi(gunlukSinir: 60) == 10)
        #expect(HikayeKurali.kelimeRezervi(gunlukSinir: 10) == 2)
        #expect(HikayeKurali.kelimeRezervi(gunlukSinir: 200) == 33)
    }
}

/// Denetimin sırası (R4-5, R4-14): aynı anda tek tur; tur sürerken gelen tetikler kaybolmaz, bir tur daha
/// ister ve bağlantı dönüşünün "aralığı atla"sı birleşir. Olaylar sırayla işlenir, her olayın sonucu yazılır
/// (`#expect` değiştiren üyeyi doğrudan çağıramaz).
@Suite struct HikayeDenetimSirasiTests {
    enum Olay { case tetik(Bool), bitti }
    enum Sonuc: Equatable { case basla, katildi, tekrar(Bool), son }

    private func isle(_ olaylar: [Olay]) -> (sonuclar: [Sonuc], suruyor: Bool) {
        var s = HikayeDenetimSirasi()
        let sonuclar = olaylar.map { o -> Sonuc in
            switch o {
            case .tetik(let atla): return s.tetik(araligiAtla: atla) ? .basla : .katildi
            case .bitti: return s.turBitti().map(Sonuc.tekrar) ?? .son
            }
        }
        return (sonuclar, s.suruyor)
    }

    @Test func bostaTetikHemenBaslar() {
        #expect(isle([.tetik(false)]) == ([.basla], true))
        // Biten denetimden sonra yeni tetik yeniden başlar.
        #expect(isle([.tetik(false), .bitti, .tetik(true)]) == ([.basla, .son, .basla], true))
        #expect(isle([.tetik(false), .bitti]).suruyor == false)
    }

    /// Birden çok tetik tek bir ek tura iner; ek tur bitince denetim biter.
    @Test func surerkenGelenTetikBirTurDahaIster() {
        let r = isle([.tetik(false), .tetik(false), .tetik(false), .bitti, .bitti])
        #expect(r.sonuclar == [.basla, .katildi, .katildi, .tekrar(false), .son])
        #expect(r.suruyor == false)
        #expect(isle([.tetik(false), .tetik(false), .bitti]).suruyor == true)
    }

    /// İlk tur "aralığı atlama" ile sürerken bağlantı dönüşü gelir: atlama kaybolmaz (R4-14).
    @Test func baglantiDonusununAtlamasiKaybolmaz() {
        let r = isle([.tetik(false), .tetik(true), .tetik(false), .bitti, .bitti])
        #expect(r.sonuclar == [.basla, .katildi, .katildi, .tekrar(true), .son])
    }

    /// Ek tur sürerken gelen yeni tetik bir tur daha ister; önceki turun atlaması ona taşınmaz.
    @Test func ekTurSurerkenGelenTetik() {
        let r = isle([.tetik(true), .tetik(true), .bitti, .tetik(false), .bitti, .bitti])
        #expect(r.sonuclar == [.basla, .katildi, .tekrar(true), .katildi, .tekrar(false), .son])
        #expect(r.suruyor == false)
    }
}
