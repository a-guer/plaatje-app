import Testing
import Foundation
@testable import PlaatjeCore

// MARK: Yardımcılar

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let islevler: Set<String> = ["de", "het", "een"]

private func a(_ l: String) -> KelimeAnahtari { KelimeAnahtari(lemma: l, anlamNo: 1) }

/// Sahte çözümleme: her sözcük küçük harfli lemma; "ayşe" özel ad, `islevler` işlev, gerisi isim.
private func sahteCozum(_ metin: String) -> SayfaCozumu {
    let kelimeler = belirtecle(metin).filter(\.kelimeMi)
    return SayfaCozumu(sozcukler: kelimeler.enumerated().map { i, b in
        let l = b.metin.lowercased()
        let tur: SozcukTuru = l == "ayşe" ? .ozelAd : islevler.contains(l) ? .islev : .isim
        return SozcukCozumu(i: i, lemma: l, tur: tur, artikel: nil, anlamNo: 1, bagli: nil)
    })
}

/// `bekend` kez "kat" (bilinen), `vreemd` kez `yabanci` (bilinmeyen): tek paragraf, tek cümle.
private func zin(_ bekend: Int, _ vreemd: Int, yabanci: String = "vreemd") -> String {
    (Array(repeating: "kat", count: bekend) + Array(repeating: yabanci, count: vreemd)).joined(separator: " ") + "."
}

private func yanit(_ metin: String) -> String {
    String(decoding: try! JSONEncoder().encode(["metin": metin]), as: UTF8.self)
}

private func anlik(_ bilinenler: [String] = ["kat"], tarama: TaramaSonucu? = nil) -> OgrenmeAnligi {
    OgrenmeAnligi(kayitlar: Dictionary(uniqueKeysWithValues: bilinenler.map { (a($0), OgrenmeKaydi(anahtar: a($0), bilinen: .tarama)) }),
                  tarama: tarama, bugun: "", sonukler: [])
}

private final class Sayac: @unchecked Sendable {
    private let kilit = NSLock()
    private var n = 0
    var deger: Int { kilit.withLock { n } }
    func artir() { kilit.withLock { n += 1 } }
}

/// `Kolaylastirma.kolaylastir`, sahte çözümlemeyle.
private func kolaylastir(_ sayfa: String, baslik: String? = nil, anlik an: OgrenmeAnligi = anlik(),
                         siklik: SiklikListesi? = nil, gonderici g: SahteGonderici?) async throws -> KolaySayfa {
    try await Kolaylastirma.kolaylastir(
        sayfa: sayfa, baslik: baslik, asilCozum: sahteCozum(sayfa), anlik: an, siklik: siklik,
        gonderici: { g }, cozumle: { m, _ in sahteCozum(m) }, simdi: t0)
}

// MARK: Döngü

@Test func birTurdaYeter() async throws {
    let asil = zin(15, 15)
    let g = SahteGonderici([.success(yanit(zin(29, 1)))])
    let k = try await kolaylastir(asil, gonderici: g)
    #expect(g.cagri == 1)
    #expect(k.metin == zin(29, 1))
    #expect(k.cozum == sahteCozum(zin(29, 1)))
    #expect(k.ayni == false)
    #expect(k.asilOzet == ozetMetni(kararliOzet(asil)))
    #expect(k.istemSurumu == KolayIstemi.surum)
    #expect(k.tarih == t0)
    // İstek: yalnız sayfanın bilinmeyenleri ve kayıtlardan bilinenler.
    let istek = try #require(g.istekler.first)
    #expect(istek.kullanici.contains("Okurun bilmediği kelimeler: vreemd\n"))
    #expect(istek.kullanici.contains("Okurun bildiği kelimelerden bazıları: kat\n"))
    #expect(istek.kullanici.hasSuffix("Sayfa:\n" + asil))
}

@Test func enIyiDenemeSaklanir() async throws {
    let asil = zin(15, 15)
    let tur1 = zin(27, 3, yabanci: "raar")   // %90
    // Tur 2 daha kötü (%88): tur 1 saklanır.
    let g1 = SahteGonderici([.success(yanit(tur1)), .success(yanit(zin(22, 3)))])
    let k1 = try await kolaylastir(asil, gonderici: g1)
    #expect(g1.cagri == 2)
    #expect(k1.metin == tur1)
    #expect(k1.cozum == sahteCozum(tur1))
    // Tur 2: önceki deneme ve onda hâlâ bilinmeyenler; sayfa yine asıl gövde.
    let istek2 = g1.istekler[1]
    #expect(istek2.kullanici.contains("Okurun bilmediği kelimeler: raar\n"))
    #expect(istek2.kullanici.contains("Önceki deneme (içindeki bilinmeyen kelimeleri de değiştir):\n\(tur1)\n\nSayfa:\n\(asil)"))

    // Tur 2 daha iyi (%96): tur 2 saklanır.
    let g2 = SahteGonderici([.success(yanit(tur1)), .success(yanit(zin(24, 1)))])
    let k2 = try await kolaylastir(asil, gonderici: g2)
    #expect(g2.cagri == 2)
    #expect(k2.metin == zin(24, 1))

    // Eşitlikte tur 1.
    let g3 = SahteGonderici([.success(yanit(tur1)), .success(yanit(zin(27, 3, yabanci: "gek")))])
    #expect(try await kolaylastir(asil, gonderici: g3).metin == tur1)
}

@Test func ikinciTurHatasiIlkiniKorur() async throws {
    let asil = zin(15, 15)
    let tur1 = zin(27, 3)
    let g = SahteGonderici([.success(yanit(tur1)), .failure(YZHatasi.baglantiYok)])
    let k = try await kolaylastir(asil, gonderici: g)
    #expect(g.cagri == 2)
    #expect(k.metin == tur1)
    // Tur 2'nin bozuk çıktısı da (iki kez) tur 1'i yitirmez.
    let b = SahteGonderici([.success(yanit(tur1)), .success("bozuk"), .success("bozuk")])
    #expect(try await kolaylastir(asil, gonderici: b).metin == tur1)
    #expect(b.cagri == 3)
}

@Test func bozukCiktiBirKezYenidenDenenir() async throws {
    let asil = zin(15, 15)
    let g = SahteGonderici([.success("bozuk"), .success(yanit(zin(29, 1)))])
    #expect(try await kolaylastir(asil, gonderici: g).metin == zin(29, 1))
    #expect(g.cagri == 2)

    let iki = SahteGonderici([.success("bozuk"), .success("bozuk")])
    await #expect(throws: YZHatasi.bicim) { try await kolaylastir(asil, gonderici: iki) }
    #expect(iki.cagri == 2)

    // Paragraf düşürülmüş yanıt da biçim hatasıdır.
    let paragrafli = zin(8, 8) + "\n\n" + zin(8, 8) + "\n\n" + zin(8, 8)
    let dusuk = SahteGonderici([.success(yanit(zin(48, 0))), .success(yanit(zin(48, 0)))])
    await #expect(throws: YZHatasi.bicim) { try await kolaylastir(paragrafli, gonderici: dusuk) }

    // Tur 1'in öteki hataları olduğu gibi yayılır.
    let yok = SahteGonderici([.failure(YZHatasi.baglantiYok)])
    await #expect(throws: YZHatasi.baglantiYok) { try await kolaylastir(asil, gonderici: yok) }
    await #expect(throws: YZHatasi.ayarYok) { try await kolaylastir(asil, gonderici: nil) }
}

@Test func atlanmisTaramaSifirDemez() async throws {
    let tarama = Tarama.atlandi(tarih: t0)
    let an = anlik([], tarama: tarama)
    let liste = SiklikListesi(metin: "kat\nvreemd")
    // Bilinen yalnız işlev sözcükleri: asıl %30, tur 1 %60.
    let asil = (Array(repeating: "de", count: 3) + Array(repeating: "vreemd", count: 7)).joined(separator: " ") + "."
    let tur1 = (Array(repeating: "de", count: 6) + Array(repeating: "vreemd", count: 4)).joined(separator: " ") + "."
    #expect(kolayHazirlik(govdeCozumu: sahteCozum(asil), anlik: an, siklik: liste).esik == nil)
    let g = SahteGonderici([.success(yanit(tur1))], varsayilan: .success(yanit(tur1)))
    let k = try await kolaylastir(asil, anlik: an, siklik: liste, gonderici: g)
    #expect(k.metin == tur1)
    // Hedef ölçülemez: ikinci tur yok; istem "en sık" demez.
    #expect(g.cagri == 1)
    #expect(!(g.istekler.first?.kullanici.contains("en sık") ?? true))
    #expect(!(g.istekler.first?.kullanici.contains(" 0 ") ?? true))
}

@Test func zatenKolaysaBaglantisizCalisir() async throws {
    let asil = zin(24, 1)   // %96
    let sayac = Sayac()
    let k = try await Kolaylastirma.kolaylastir(
        sayfa: asil, baslik: nil, asilCozum: sahteCozum(asil), anlik: anlik(), siklik: nil,
        gonderici: { sayac.artir(); return nil }, cozumle: { m, _ in sayac.artir(); return sahteCozum(m) }, simdi: t0)
    #expect(k.ayni == true)
    #expect(k.metin == asil)
    #expect(k.cozum == sahteCozum(asil))
    #expect(k.asilOzet == ozetMetni(kararliOzet(asil)))
    #expect(sayac.deger == 0)
    // Sayılan sözcüğü olmayan sayfa (yüzde yok) da gönderilmez.
    let adlar = "Ayşe."
    let k2 = try await Kolaylastirma.kolaylastir(
        sayfa: adlar, baslik: nil, asilCozum: sahteCozum(adlar), anlik: anlik(), siklik: nil,
        gonderici: { sayac.artir(); return nil }, cozumle: { m, _ in sayac.artir(); return sahteCozum(m) }, simdi: t0)
    #expect(k2.ayni == true)
    #expect(sayac.deger == 0)
}

@Test func baslikKorunur() async throws {
    let govde = zin(10, 10)
    let sayfa = "Een natte maandag\n\n" + govde
    let yeni = zin(20, 0)
    let g = SahteGonderici([.success(yanit(yeni))], varsayilan: .success(yanit(yeni)))
    let k = try await kolaylastir(sayfa, baslik: "Een natte maandag", gonderici: g)
    let istek = try #require(g.istekler.first)
    #expect(istek.kullanici.hasSuffix("Sayfa:\n" + govde))
    // Başlık ne gövdede ne bilinmeyenler listesinde.
    #expect(!istek.kullanici.contains("maandag"))
    #expect(!istek.kullanici.contains("natte"))
    #expect(k.metin == "Een natte maandag\n\n" + yeni)
    #expect(k.metin.hasPrefix("Een natte maandag\n\n"))
    // Çözüm bütün metnin: başlık sözcükleri de sayılır (%91). Gövdede bilinmeyen kalmadı: tur 2 yok.
    #expect(k.cozum == sahteCozum(k.metin))
    #expect(anlayis(k.cozum, anlik: anlik(), siklik: nil).yuzde == 91)
    #expect(g.cagri == 1)
}

// MARK: Öğrenmeye sayılma (R3-20)

@Test func kolayMetindeGecilenlerSayilir() async throws {
    let depo = try Depo(kok: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    let defter = OgrenmeDefteri(depo: depo)
    try await defter.yukle(kelimeler: [:])
    let metin = "Ayşe pakt de fiets."
    let cozum = SayfaCozumu(sozcukler: [
        SozcukCozumu(i: 0, lemma: "ayşe", tur: .ozelAd, artikel: nil, anlamNo: 1, bagli: nil),
        SozcukCozumu(i: 1, lemma: "pakken", tur: .fiil, artikel: nil, anlamNo: 1, bagli: nil),
        SozcukCozumu(i: 2, lemma: "de", tur: .islev, artikel: nil, anlamNo: 1, bagli: nil),
        SozcukCozumu(i: 3, lemma: "fiets", tur: .isim, artikel: .de, anlamNo: 1, bagli: nil),
    ])
    let parcalar = resimliMetin(belirtecler: belirtecle(metin), cozum: cozum, kelimeler: [:])
    let bas = Date()
    var z = SayfaZiyareti(baslangic: bas)
    z.gorundu(1)
    let gecilenler = z.gecilenler(parcalar, bitis: bas.addingTimeInterval(10))
    #expect(gecilenler.map(\.anahtar).contains(a("fiets")))
    try await defter.sayfaGecildi(gecilenler, siklik: nil)
    #expect(await defter.anlik().kayitlar[a("fiets")]?.gecisGunleri.count == 1)
}

// MARK: Servis

/// Modele göre yanıt veren sahte: Sonnet sıradaki kolay metni, Haiku istekteki sözcüklerin çözümünü döndürür.
private final class KolayGonderici: MesajGonderici, @unchecked Sendable {
    private let kilit = NSLock()
    private var sonnetYanitlari: [String]
    private let varsayilan: String
    private let gecikme: Duration
    private var _sonnet = 0
    private var _haiku = 0

    init(_ sonnet: [String], varsayilan: String = "", gecikme: Duration = .zero) {
        self.sonnetYanitlari = sonnet
        self.varsayilan = varsayilan
        self.gecikme = gecikme
    }

    var sonnet: Int { kilit.withLock { _sonnet } }
    var haiku: Int { kilit.withLock { _haiku } }

    func gonder(_ istek: MesajIstegi) async throws -> MesajYaniti {
        if istek.model == "claude-sonnet-5-5" {
            let y: String = kilit.withLock {
                _sonnet += 1
                return sonnetYanitlari.isEmpty ? varsayilan : sonnetYanitlari.removeFirst()
            }
            if gecikme > .zero { try await Task.sleep(for: gecikme) }
            return MesajYaniti(metin: y, girdiToken: 1, ciktiToken: 1)
        }
        kilit.withLock { _haiku += 1 }
        let satir = istek.kullanici.split(separator: "\n", omittingEmptySubsequences: false)[1]
        let sozcukler = satir.split(separator: " ").map { oge -> SozcukCozumu in
            let p = oge.split(separator: ":", maxSplits: 1)
            let l = p[1].lowercased()
            return SozcukCozumu(i: Int(p[0])!, lemma: l, tur: islevler.contains(l) ? .islev : .isim,
                                artikel: islevler.contains(l) ? nil : .de, anlamNo: 1, bagli: nil)
        }
        return MesajYaniti(metin: Cozumleme.yanitMetni(sozcukler), girdiToken: 1, ciktiToken: 1)
    }
}

private func servisKur(_ g: KolayGonderici, depo: Depo? = nil, anlayis: AnlayisOnbellegi? = nil)
    throws -> (KolayServisi, Depo) {
    let depo = try depo ?? Depo(kok: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    let kelime = KelimeServisi(depo: depo, gonderici: { g }, kuyruk: CizimKuyrugu(depo: depo, gonderici: { nil }))
    return (KolayServisi(depo: depo, gonderici: { g }, kelimeServisi: kelime, anlayis: anlayis), depo)
}

/// Asıl çözümü önbellekte olan tek sayfalık metin.
private func cozumluMetin(_ depo: Depo, _ sayfalar: [String] = [zin(15, 15)]) async throws -> Metin {
    let m = Metin(baslik: "Metin", kaynak: .yapistirma, sayfalar: sayfalar)
    for (i, s) in sayfalar.enumerated() {
        try await depo.cozumKaydet(try JSONEncoder().encode(sahteCozum(s)), metin: m.id, sayfa: i)
    }
    return m
}

@Test func ayniSayfaTekIs() async throws {
    let g = KolayGonderici([yanit(zin(29, 1))], gecikme: .milliseconds(200))
    let (s, depo) = try servisKur(g)
    let m = try await cozumluMetin(depo)
    async let x = s.kolaylastir(metin: m, sayfa: 0, anlik: anlik(), siklik: nil)
    async let y = s.kolaylastir(metin: m, sayfa: 0, anlik: anlik(), siklik: nil)
    let (kx, ky) = try await (x, y)
    #expect(g.sonnet == 1)
    #expect(g.haiku == 1)
    #expect(kx == ky)
    #expect(kx.metin == zin(29, 1))
}

@Test func onbellektenGelir() async throws {
    let g = KolayGonderici([yanit(zin(29, 1))])
    let depo = try Depo(kok: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    let onbellek = AnlayisOnbellegi(depo: depo)
    let (s, _) = try servisKur(g, depo: depo, anlayis: onbellek)
    let m = try await cozumluMetin(depo)
    #expect(await s.onbellekte(metin: m, sayfa: 0) == nil)
    #expect(await onbellek.kolayHesapla([m], anlik: anlik(), siklik: nil)[m.id] == nil)
    let okuma = await onbellek.dosyaOkumasi

    let ilk = try await s.kolaylastir(metin: m, sayfa: 0, anlik: anlik(), siklik: nil)
    // Servis sonucu yüzde önbelleğine verir: dosya okunmadan kolay yüzde gelir.
    let r = await onbellek.kolayHesapla([m], anlik: anlik(), siklik: nil)
    #expect(r[m.id]?.anlayis.yuzde == 97)
    #expect(await onbellek.dosyaOkumasi == okuma)

    let ikinci = try await s.kolaylastir(metin: m, sayfa: 0, anlik: anlik(), siklik: nil)
    #expect(ikinci == ilk)
    #expect(g.sonnet == 1 && g.haiku == 1)
    // Yeni süreç (yeni servis) diskten okur.
    let (s2, _) = try servisKur(KolayGonderici([]), depo: depo)
    #expect(await s2.onbellekte(metin: m, sayfa: 0) == ilk)
    // Asıl sayfa değişti (aynı id): kayıt yok sayılır.
    var degisen = m
    degisen.sayfalar[0] = zin(16, 14)
    #expect(await s2.onbellekte(metin: degisen, sayfa: 0) == nil)
    #expect(await s2.onbellekte(metin: m, sayfa: 5) == nil)
}

@Test func servisZatenKolayKaydeder() async throws {
    let g = KolayGonderici([])
    let (s, depo) = try servisKur(g)
    let m = try await cozumluMetin(depo, [zin(24, 1)])
    let k = try await s.kolaylastir(metin: m, sayfa: 0, anlik: anlik(), siklik: nil)
    #expect(k.ayni == true)
    #expect(g.sonnet == 0 && g.haiku == 0)
    #expect(await s.onbellekte(metin: m, sayfa: 0) == k)
}

// MARK: Kolay yüzde

private func kolayKaydet(_ depo: Depo, _ m: Metin, sayfa: Int, metin: String,
                         asilOzet: String? = nil, surum: Int = KolayIstemi.surum) async throws {
    let k = KolaySayfa(asilOzet: asilOzet ?? ozetMetni(kararliOzet(m.sayfalar[sayfa])), istemSurumu: surum,
                       metin: metin, cozum: sahteCozum(metin), ayni: false, tarih: t0)
    try await depo.kolayKaydet(try Depo.kodlayici().encode(k), metin: m.id, sayfa: sayfa)
}

@Test func kolayAnlayisKarisik() async throws {
    let depo = try Depo(kok: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    let m = try await cozumluMetin(depo, ["kat vreemd", "kat vreemd"])
    let an = anlik()
    // Kolay sayfası yok: nil.
    #expect(await kolayMetinAnlayisi(m, depo: depo, anlik: an, siklik: nil) == nil)
    // Geçersiz kolay kayıtlar (eski asıl, eski istem) yok sayılır.
    try await kolayKaydet(depo, m, sayfa: 0, metin: "kat kat", asilOzet: "0000000000000000")
    try await kolayKaydet(depo, m, sayfa: 1, metin: "kat kat", surum: KolayIstemi.surum + 1)
    #expect(await kolayMetinAnlayisi(m, depo: depo, anlik: an, siklik: nil) == nil)
    // Sayfa 0 kolay (%100), sayfa 1 yalnız asıl (%50).
    try await kolayKaydet(depo, m, sayfa: 0, metin: "kat kat")
    let r = await kolayMetinAnlayisi(m, depo: depo, anlik: an, siklik: nil)
    #expect(r == MetinAnlayisi(anlayis: Anlayis(bilinen: 3, toplam: 4), cozulenSayfa: 2, toplamSayfa: 2))
}

// MARK: Etiketler

@Test func surumEtiketleri() {
    #expect(surumEtiketi(kolay: false, yuzde: 71) == ("Asıl · %71", "Asıl metin, yüzde 71"))
    #expect(surumEtiketi(kolay: true, yuzde: 88) == ("Kolay · %88", "Kolay metin, yüzde 88"))
    #expect(surumEtiketi(kolay: false, yuzde: nil) == ("Asıl", "Asıl metin"))
    #expect(surumEtiketi(kolay: true, yuzde: nil) == ("Kolay", "Kolay metin"))
}
