import Testing
import Foundation
@testable import PlaatjeCore

private func a(_ l: String) -> KelimeAnahtari { KelimeAnahtari(lemma: l, anlamNo: 1) }

private func soz(_ i: Int, _ lemma: String, _ tur: SozcukTuru, bagli: Int? = nil) -> SozcukCozumu {
    SozcukCozumu(i: i, lemma: lemma, tur: tur, artikel: nil, anlamNo: 1, bagli: bagli)
}

private let t0 = Date(timeIntervalSince1970: 0)

private func fsrs(_ s: Double) -> FSRSDurumu {
    FSRSDurumu(stabilite: s, zorluk: 5, sonTekrar: t0, siradaki: t0)
}

private func kayit(_ l: String, durum: OgrenmeDurumu) -> OgrenmeKaydi {
    switch durum {
    case .yeni: OgrenmeKaydi(anahtar: a(l), fsrs: fsrs(1), ardisikBasari: 0)
    case .tanidik: OgrenmeKaydi(anahtar: a(l), fsrs: fsrs(5), ardisikBasari: 2)
    case .oturdu: OgrenmeKaydi(anahtar: a(l), fsrs: fsrs(30), ardisikBasari: 2)
    case .bilinen: OgrenmeKaydi(anahtar: a(l), fsrs: fsrs(100), ardisikBasari: 2)
    }
}

private func anlik(_ kayitlar: [OgrenmeKaydi], tarama: TaramaSonucu? = nil) -> OgrenmeAnligi {
    OgrenmeAnligi(kayitlar: Dictionary(uniqueKeysWithValues: kayitlar.map { ($0.anahtar, $0) }),
                  tarama: tarama, bugun: "", sonukler: [])
}

/// 11 sözcük: özel ad, sayı, ayrık parçacık (sayılmaz), işlev, 7 içerik.
private let onBir = SayfaCozumu(sozcukler: [
    soz(0, "ayşe", .ozelAd), soz(1, "drie", .sayi), soz(2, "opbellen", .fiil, bagli: 3), soz(3, "opbellen", .fiil),
    soz(4, "de", .islev),
    soz(5, "a1", .isim), soz(6, "a2", .isim), soz(7, "a3", .isim),
    soz(8, "b1", .isim), soz(9, "c1", .isim), soz(10, "c2", .isim),
])

@Test func yuzdeKurallari() {
    // Sayılan: opbellen(i=2) + de + a1..a3 + b1 + c1 + c2 = 8; ayrık parçacık i=3 hariç.
    let an = anlik([kayit("a1", durum: .tanidik), kayit("a2", durum: .oturdu), kayit("a3", durum: .bilinen),
                    kayit("b1", durum: .yeni)])
    let r = anlayis(onBir, anlik: an, siklik: nil)
    #expect(r.toplam == 8)
    #expect(r.bilinen == 4)
    #expect(r.yuzde == 50)
}

@Test func yuzdeYuvarlama() {
    #expect(Anlayis(bilinen: 5, toplam: 8).yuzde == 63)
    #expect(Anlayis(bilinen: 199, toplam: 200).yuzde == 99)
    #expect(Anlayis(bilinen: 200, toplam: 200).yuzde == 100)
    #expect(Anlayis(bilinen: 0, toplam: 0).yuzde == nil)
    let t = Anlayis(bilinen: 1, toplam: 2) + Anlayis(bilinen: 2, toplam: 3)
    #expect(t == Anlayis(bilinen: 3, toplam: 5))
}

@Test func listeYoksaYuzdeKayitlarla() {
    let tarama = TaramaSonucu(tarih: t0, tahmin: 1000, esik: 1000, bilinenler: [], atlandi: false)
    let an = anlik([kayit("a1", durum: .tanidik)], tarama: tarama)
    let r = anlayis(onBir, anlik: an, siklik: nil)
    #expect(r.bilinen == 2)   // a1 + işlev sözcüğü
    #expect(r.toplam == 8)
    // Liste varsa eşiğin altındaki kayıtsız lemma da bilinen sayılır.
    let liste = SiklikListesi(metin: "b1\nc1")
    #expect(anlayis(onBir, anlik: an, siklik: liste).bilinen == 4)
}

@Test func metinYuzdesiCozulenSayfalarla() async throws {
    let depo = try Depo(kok: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    let m = Metin(baslik: "b", kaynak: .yapistirma, sayfalar: ["a1 a2", "a3 b1", "c1 c2"])
    let c0 = SayfaCozumu(sozcukler: [soz(0, "a1", .isim), soz(1, "a2", .isim)])
    let c2 = SayfaCozumu(sozcukler: [soz(0, "c1", .isim), soz(1, "c2", .isim)])
    try await depo.cozumKaydet(try JSONEncoder().encode(c0), metin: m.id, sayfa: 0)
    try await depo.cozumKaydet(try JSONEncoder().encode(c2), metin: m.id, sayfa: 2)
    let an = anlik([kayit("a1", durum: .bilinen)])
    let r = await metinAnlayisi(m, depo: depo, anlik: an, siklik: nil)
    #expect(r.cozulenSayfa == 2)
    #expect(r.toplamSayfa == 3)
    #expect(r.anlayis == Anlayis(bilinen: 1, toplam: 4))
}

// MARK: Önbellek (I3): sayfa sayımları bir kez okunur, yüzde bellekten yeniden hesaplanır.

private func geciciDepo() throws -> Depo {
    try Depo(kok: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
}

@Test func sayimlaAyniSonuc() {
    let liste = SiklikListesi(metin: "b1\nc1")
    let tarama = TaramaSonucu(tarih: t0, tahmin: 1000, esik: 1000, bilinenler: [], atlandi: false)
    let anliklar = [
        anlik([]),
        anlik([kayit("a1", durum: .tanidik), kayit("a2", durum: .oturdu), kayit("b1", durum: .yeni)]),
        anlik([kayit("a1", durum: .bilinen), kayit("opbellen", durum: .tanidik)], tarama: tarama),
    ]
    let sayim = SayfaSayimi(onBir)
    #expect(sayim.islev == 1)
    #expect(sayim.icerik[a("a1")] == 1 && sayim.icerik[a("opbellen")] == 1 && sayim.icerik.count == 7)
    for an in anliklar {
        for s in [nil, liste] {
            #expect(anlayis(sayim, anlik: an, siklik: s) == anlayis(onBir, anlik: an, siklik: s))
        }
    }
    // Aynı anahtar bir sayfada iki kez geçerse iki kez sayılır.
    let iki = SayfaCozumu(sozcukler: [soz(0, "a1", .isim), soz(1, "a1", .isim), soz(2, "drie", .sayi)])
    #expect(SayfaSayimi(iki).icerik[a("a1")] == 2)
    #expect(anlayis(SayfaSayimi(iki), anlik: anliklar[1], siklik: nil) == anlayis(iki, anlik: anliklar[1], siklik: nil))
}

@Test func onbellekDosyalariBirKezOkur() async throws {
    let depo = try geciciDepo()
    let m = Metin(baslik: "b", kaynak: .yapistirma, sayfalar: ["a1 a2", "a3 b1", "c1 c2"])
    let c0 = SayfaCozumu(sozcukler: [soz(0, "a1", .isim), soz(1, "a2", .isim)])
    let c1 = SayfaCozumu(sozcukler: [soz(0, "a3", .isim), soz(1, "b1", .isim)])
    let c2 = SayfaCozumu(sozcukler: [soz(0, "c1", .isim), soz(1, "c2", .isim)])
    try await depo.cozumKaydet(try JSONEncoder().encode(c0), metin: m.id, sayfa: 0)
    try await depo.cozumKaydet(try JSONEncoder().encode(c2), metin: m.id, sayfa: 2)
    let onbellek = AnlayisOnbellegi(depo: depo)

    let an1 = anlik([kayit("a1", durum: .bilinen)])
    let r1 = await onbellek.hesapla([m], anlik: an1, siklik: nil)
    #expect(r1[m.id] == (await metinAnlayisi(m, depo: depo, anlik: an1, siklik: nil)))
    #expect(await onbellek.dosyaOkumasi == 3)

    // Her sinyalde: yalnız bellek. Sonuç tam yeniden okumayla aynı, dosya okuması artmaz.
    let an2 = anlik([kayit("a1", durum: .bilinen), kayit("c2", durum: .tanidik), kayit("a2", durum: .yeni)])
    for _ in 0..<5 {
        let r = await onbellek.hesapla([m], anlik: an2, siklik: nil)
        #expect(r[m.id] == (await metinAnlayisi(m, depo: depo, anlik: an2, siklik: nil)))
    }
    #expect(await onbellek.dosyaOkumasi == 3)

    // Yeni çözülen sayfa servisten bellekte gelir: diske yeniden gidilmez.
    try await depo.cozumKaydet(try JSONEncoder().encode(c1), metin: m.id, sayfa: 1)
    await onbellek.sayfaEkle(c1, metin: m.id, sayfa: 1)
    await onbellek.sayfaEkle(c1, metin: m.id, sayfa: 1)   // ikinci kez: sayılmaz
    let r3 = await onbellek.hesapla([m], anlik: an2, siklik: nil)
    #expect(r3[m.id] == (await metinAnlayisi(m, depo: depo, anlik: an2, siklik: nil)))
    #expect(r3[m.id]?.cozulenSayfa == 3)
    #expect(await onbellek.dosyaOkumasi == 3)

    // Silinen metin unutulur; yeniden istenirse bir kez daha okunur.
    await onbellek.unut(m.id)
    _ = await onbellek.hesapla([m], anlik: an2, siklik: nil)
    #expect(await onbellek.dosyaOkumasi == 6)
}

@Test func esZamanliHesapIkiKezSaymaz() async throws {
    let depo = try geciciDepo()
    let m = Metin(baslik: "b", kaynak: .yapistirma, sayfalar: ["a1 a2", "c1 c2"])
    try await depo.cozumKaydet(try JSONEncoder().encode(SayfaCozumu(sozcukler: [soz(0, "a1", .isim), soz(1, "a2", .isim)])),
                               metin: m.id, sayfa: 0)
    try await depo.cozumKaydet(try JSONEncoder().encode(SayfaCozumu(sozcukler: [soz(0, "c1", .isim), soz(1, "c2", .isim)])),
                               metin: m.id, sayfa: 1)
    let onbellek = AnlayisOnbellegi(depo: depo)
    let an = anlik([kayit("a1", durum: .bilinen)])
    async let x = onbellek.hesapla([m], anlik: an, siklik: nil)
    async let y = onbellek.hesapla([m], anlik: an, siklik: nil)
    let (rx, ry) = await (x, y)
    let beklenen = await metinAnlayisi(m, depo: depo, anlik: an, siklik: nil)
    #expect(rx[m.id] == beklenen && ry[m.id] == beklenen)
    #expect(await onbellek.hesapla([m], anlik: an, siklik: nil)[m.id] == beklenen)
}

@Test func servisCozdugunuOnbellegeVerir() async throws {
    let depo = try geciciDepo()
    let m = Metin(baslik: "b", kaynak: .yapistirma, sayfalar: ["a1 a2", "c1 c2"])
    let onbellek = AnlayisOnbellegi(depo: depo)
    let servis = KelimeServisi(depo: depo, gonderici: { nil }, kuyruk: CizimKuyrugu(depo: depo, gonderici: { nil }),
                               anlayis: onbellek)
    let an = anlik([kayit("c1", durum: .bilinen)])
    // İlk tarama: hiçbir sayfa çözülmemiş (iki okuma, sıfır sayfa).
    #expect(await onbellek.hesapla([m], anlik: an, siklik: nil)[m.id]?.cozulenSayfa == 0)
    #expect(await onbellek.dosyaOkumasi == 2)
    // Sayfa sonradan (ör. önceki oturumun yazdığı dosyadan) servisle açılır: önbellek servisten alır.
    let c1 = SayfaCozumu(sozcukler: [soz(0, "c1", .isim), soz(1, "c2", .isim)])
    try await depo.cozumKaydet(try JSONEncoder().encode(c1), metin: m.id, sayfa: 1)
    _ = try await servis.sayfaCozumu(metin: m, sayfa: 1)
    let r = await onbellek.hesapla([m], anlik: an, siklik: nil)
    #expect(r[m.id] == MetinAnlayisi(anlayis: Anlayis(bilinen: 1, toplam: 2), cozulenSayfa: 1, toplamSayfa: 2))
    #expect(await onbellek.dosyaOkumasi == 2)
}

// MARK: Kolay yüzde (R3-5): kolay sayfaların sayımı asılınkinin yerine geçer, bellekte tutulur.

private func kolaySayfa(_ m: Metin, sayfa: Int, _ cozum: SayfaCozumu) -> KolaySayfa {
    KolaySayfa(asilOzet: ozetMetni(kararliOzet(m.sayfalar[sayfa])), istemSurumu: KolayIstemi.surum,
               metin: m.sayfalar[sayfa], cozum: cozum, ayni: false, tarih: t0)
}

@Test func kolayOnbellekBasvuruylaAyni() async throws {
    let depo = try geciciDepo()
    let m = Metin(baslik: "b", kaynak: .yapistirma, sayfalar: ["a1 a2", "a3 b1", "c1 c2"])
    let asilsiz = Metin(baslik: "c", kaynak: .yapistirma, sayfalar: ["a1 a2"])
    let c0 = SayfaCozumu(sozcukler: [soz(0, "a1", .isim), soz(1, "a2", .isim)])
    let c1 = SayfaCozumu(sozcukler: [soz(0, "a3", .isim), soz(1, "b1", .isim)])
    let c2 = SayfaCozumu(sozcukler: [soz(0, "c1", .isim), soz(1, "c2", .isim)])
    for (i, c) in [c0, c1, c2].enumerated() {
        try await depo.cozumKaydet(try JSONEncoder().encode(c), metin: m.id, sayfa: i)
    }
    try await depo.cozumKaydet(try JSONEncoder().encode(c0), metin: asilsiz.id, sayfa: 0)
    // Sayfa 1'in kolayı: a1 a1 de.
    let k1 = SayfaCozumu(sozcukler: [soz(0, "a1", .isim), soz(1, "a1", .isim), soz(2, "de", .islev)])
    try await depo.kolayKaydet(try Depo.kodlayici().encode(kolaySayfa(m, sayfa: 1, k1)), metin: m.id, sayfa: 1)
    // Eski asıl özetli kolay sayfa yok sayılır.
    var eski = kolaySayfa(m, sayfa: 2, c0)
    eski.asilOzet = "0000000000000000"
    try await depo.kolayKaydet(try Depo.kodlayici().encode(eski), metin: m.id, sayfa: 2)

    let onbellek = AnlayisOnbellegi(depo: depo)
    let an1 = anlik([kayit("a1", durum: .bilinen)])
    let r1 = await onbellek.kolayHesapla([m, asilsiz], anlik: an1, siklik: nil)
    let b1 = await kolayMetinAnlayisi(m, depo: depo, anlik: an1, siklik: nil)
    #expect(b1 == MetinAnlayisi(anlayis: Anlayis(bilinen: 4, toplam: 7), cozulenSayfa: 3, toplamSayfa: 3))
    #expect(r1[m.id] == b1)
    #expect(r1[asilsiz.id] == nil)
    #expect(r1.count == 1)
    let okuma = await onbellek.dosyaOkumasi

    // Her sinyalde yalnız bellek.
    let an2 = anlik([kayit("a1", durum: .bilinen), kayit("c2", durum: .tanidik), kayit("a2", durum: .yeni)])
    for _ in 0..<3 {
        let r = await onbellek.kolayHesapla([m, asilsiz], anlik: an2, siklik: nil)
        #expect(r[m.id] == (await kolayMetinAnlayisi(m, depo: depo, anlik: an2, siklik: nil)))
    }
    #expect(await onbellek.dosyaOkumasi == okuma)
    // Asıl yüzde kolaydan etkilenmez.
    #expect(await onbellek.hesapla([m], anlik: an2, siklik: nil)[m.id]
            == (await metinAnlayisi(m, depo: depo, anlik: an2, siklik: nil)))

    // Yeni kolay sayfa servisten bellekte gelir (var olanın üstüne yazar).
    let k0 = SayfaCozumu(sozcukler: [soz(0, "a1", .isim)])
    try await depo.kolayKaydet(try Depo.kodlayici().encode(kolaySayfa(m, sayfa: 0, k0)), metin: m.id, sayfa: 0)
    await onbellek.kolaySayfaEkle(k0, metin: m.id, sayfa: 0)
    let k1b = SayfaCozumu(sozcukler: [soz(0, "b1", .isim)])
    try await depo.kolayKaydet(try Depo.kodlayici().encode(kolaySayfa(m, sayfa: 1, k1b)), metin: m.id, sayfa: 1)
    await onbellek.kolaySayfaEkle(k1b, metin: m.id, sayfa: 1)
    let r3 = await onbellek.kolayHesapla([m], anlik: an2, siklik: nil)
    #expect(r3[m.id] == (await kolayMetinAnlayisi(m, depo: depo, anlik: an2, siklik: nil)))
    #expect(r3[m.id]?.anlayis == Anlayis(bilinen: 2, toplam: 4))
    #expect(await onbellek.dosyaOkumasi == okuma)

    // Silinen metin unutulur.
    try await depo.sil(metin: m.id)
    await onbellek.unut(m.id)
    #expect(await onbellek.kolayHesapla([m], anlik: an2, siklik: nil)[m.id] == nil)
}
