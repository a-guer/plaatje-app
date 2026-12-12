import Foundation
import Testing
@testable import PlaatjeCore

/// Beklenen değerler K9 formüllerinden (R2-15); başvuru sahnesi W = 1190, H = 900.
@Suite struct KoyDuzeniTests {
    private static let W = 1190.0
    private static let H = 900.0
    private static let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func yakin(_ a: Double, _ b: Double, _ tol: Double = 0.01) -> Bool { abs(a - b) <= tol }

    private static func k(_ lemma: String) -> KelimeAnahtari { KelimeAnahtari(lemma: lemma, anlamNo: 1) }

    /// `sira` 0 en yeni: eklenme `sira` saat geriye gider.
    private static func kelime(_ lemma: String, _ yer: KoyYeri, sira: Int, sonuk: Bool = false) -> KoyKelimesi {
        KoyKelimesi(anahtar: k(lemma), lemma: lemma,
                    artikel: yer == .hetYakasi ? .het : (yer == .deYakasi ? .de : nil), yer: yer,
                    eklenme: t0.addingTimeInterval(-3600 * Double(sira)), resim: "\(lemma).svg", sonuk: sonuk)
    }

    private static func kelimeler(_ onEk: String, _ yer: KoyYeri, _ n: Int, ilkSira: Int = 0) -> [KoyKelimesi] {
        (0..<n).map { kelime("\(onEk)\($0)", yer, sira: ilkSira + $0) }
    }

    private func gorunenler(_ d: KoyDuzeni, _ yuruyus: Double = 0) -> [KoyOgesi] {
        d.gorunenler(yuruyus: yuruyus, genislik: Self.W, yukseklik: Self.H)
    }

    private func oge(_ l: [KoyOgesi], _ lemma: String) -> KoyOgesi? { l.first { $0.id == Self.k(lemma) } }

    // MARK: Ölçüler

    @Test func tuvalOlculeri() throws {
        let d = KoyDuzeni(kelimeler: Self.kelimeler("e", .deYakasi, 5))
        let l = gorunenler(d)
        let ilk = try #require(oge(l, "e0"))
        #expect(ilk.tur == .ev && !ilk.sagYaka)
        #expect(yakin(ilk.k, 1))
        #expect(yakin(ilk.x, 14))
        #expect(yakin(ilk.y, 570))
        #expect(yakin(ilk.yukseklik, 280))
        #expect(yakin(ilk.genislik, 162.4))
        #expect(yakin(ilk.resimCapi, 81.2))
        #expect(yakin(ilk.resimMerkezX, 95.2))
        #expect(yakin(ilk.resimMerkezY, 672.2))
        #expect(ilk.etiketHepGorunur)
        #expect(yakin(ilk.saydamlik, 1))

        let ikinci = try #require(oge(l, "e1"))
        #expect(yakin(ikinci.k, 0.72))
        #expect(yakin(ikinci.yukseklik, 201.6))
        #expect(yakin(ikinci.x, 176.68))

        let dorduncu = try #require(oge(l, "e3"))
        #expect(yakin(dorduncu.k, 0.373248, 0.0001))
        #expect(dorduncu.etiketHepGorunur)
        let besinci = try #require(oge(l, "e4"))
        #expect(yakin(besinci.k, 0.268739, 0.0001))
        #expect(!besinci.etiketHepGorunur)
    }

    @Test func hetSagYakaAynalanir() throws {
        let d = KoyDuzeni(kelimeler: [Self.kelime("huis", .hetYakasi, sira: 0)])
        let o = try #require(oge(gorunenler(d), "huis"))
        #expect(o.sagYaka && o.tur == .ev)
        #expect(yakin(o.x + o.genislik, 1176))
        #expect(yakin(o.y, 570))
        #expect(yakin(o.resimMerkezX, 1094.8))
        #expect(yakin(o.resimMerkezY, 672.2))
    }

    @Test func olcekPencereyeGore() throws {
        // sx = 2, sy = 0,5: kenar ve tekne x'i W'ye, yükseklik ve taban H'ye göre ölçeklenir.
        let d = KoyDuzeni(kelimeler: [Self.kelime("tafel", .deYakasi, sira: 0)])
        let o = try #require(d.gorunenler(yuruyus: 0, genislik: 2380, yukseklik: 450).first)
        #expect(yakin(o.x, 28))
        #expect(yakin(o.yukseklik, 140))
        #expect(yakin(o.y, 285))
    }

    @Test func tekneOlculeri() throws {
        let d = KoyDuzeni(kelimeler: Self.kelimeler("f", .kanal, 2))
        // Kanal bir tekne adımı geriden başlar: bir adım yürüyünce en yeni tekne en önde (d = 0).
        let l = gorunenler(d, 1.4)
        // En yeni tekne (j = 0) iki teknenin eskiden 1. sırasında: sağda (s = +1).
        let ilk = try #require(oge(l, "f0"))
        #expect(ilk.tur == .tekne)
        #expect(yakin(ilk.resimCapi, 102.6))
        #expect(yakin(ilk.resimMerkezX, 654.5))
        #expect(yakin(ilk.resimMerkezY, 766.894))
        // Çerçeve = resim dairesi ∪ gövde (1,5c × 0,31c, tabanı 850'de).
        #expect(yakin(ilk.genislik, 153.9))
        #expect(yakin(ilk.x, 654.5 - 76.95))
        #expect(yakin(ilk.y + ilk.yukseklik, 850))
        #expect(yakin(ilk.y, 766.894 - 51.3))

        // En eski tekne (j = 1, eskiden 0. sıra): solda.
        let ikinci = try #require(oge(l, "f1"))
        #expect(yakin(ikinci.k, pow(0.72, 1.4), 0.0001))
        #expect(ikinci.resimMerkezX < 595)

        // Tek tekne en eskidir: solda (595 − 0,05·1190).
        let tek = try #require(oge(gorunenler(KoyDuzeni(kelimeler: Self.kelimeler("f", .kanal, 1)), 1.4), "f0"))
        #expect(yakin(tek.resimMerkezX, 535.5))
    }

    /// Köyün alt kartı (yürüyüş çağrısı) ekranın altında ortadadır: yürümeden en yakın tekne bile
    /// tabanı kartın üstünde kalacak kadar geride durur (etiketi kartın altında kalmaz).
    @Test func enYakinTekneAltKartinUstunde() throws {
        let d = KoyDuzeni(kelimeler: Self.kelimeler("f", .kanal, 3))
        let ilk = try #require(oge(gorunenler(d), "f0"))
        #expect(yakin(ilk.k, pow(0.72, 1.4), 0.0001))
        // 900 yüksek sahnede kart üstü ≈ 900 − 24 − 92 = 784; taban + etiket (~24) bunun üstünde.
        #expect(ilk.y + ilk.yukseklik + 24 < 784)
    }

    @Test func tekneYeniFiilGelinceYakaDegistirmez() {
        // f0 en eski, f7 en yeni. Fiiller birer birer gelir: her teknenin yanı ilk göründüğü gibi kalır,
        // yanlar en eskiden başlayarak sol, sağ, sol… sırasını izler.
        let hepsi = (0..<8).map { Self.kelime("f\($0)", .kanal, sira: 100 - $0) }
        var yan: [String: Bool] = [:]
        for n in 1...hepsi.count {
            let d = KoyDuzeni(kelimeler: Array(hepsi.prefix(n)))
            for yuruyus in stride(from: 0.0, through: 10, by: 1.4) {
                for o in gorunenler(d, yuruyus) {
                    let sagda = o.resimMerkezX > Self.W / 2
                    if let onceki = yan[o.kelime.lemma] {
                        #expect(onceki == sagda, "\(o.kelime.lemma) \(n) tekneyle yan değiştirdi")
                    } else {
                        yan[o.kelime.lemma] = sagda
                    }
                }
            }
        }
        #expect(yan.count == hepsi.count)
        for i in 0..<hepsi.count { #expect(yan["f\(i)"] == !i.isMultiple(of: 2)) }
    }

    @Test func enYeniEnYakin() {
        let d = KoyDuzeni(kelimeler: Self.kelimeler("e", .deYakasi, 3).reversed())
        let l = gorunenler(d)
        let enYeni = l.first { $0.k == 1 }
        #expect(enYeni?.id == Self.k("e0"))
        #expect(oge(l, "e1")!.z > oge(l, "e2")!.z)
        #expect(oge(l, "e0")!.z > oge(l, "e1")!.z)
    }

    @Test func esitEklenmedeAciklamaSirasi() {
        let a = KoyKelimesi(anahtar: Self.k("b"), lemma: "b", artikel: .de, yer: .deYakasi, eklenme: Self.t0,
                            resim: "b.svg", sonuk: false)
        let b = KoyKelimesi(anahtar: Self.k("a"), lemma: "a", artikel: .de, yer: .deYakasi, eklenme: Self.t0,
                            resim: "a.svg", sonuk: false)
        let l = gorunenler(KoyDuzeni(kelimeler: [a, b]))
        #expect(oge(l, "a")?.k == 1)
    }

    @Test func yurumeKaydirir() throws {
        let d = KoyDuzeni(kelimeler: Self.kelimeler("e", .deYakasi, 3))
        let bir = gorunenler(d, 1)
        #expect(oge(bir, "e0") == nil)
        #expect(oge(bir, "e1")?.k == 1)
        let yarim = gorunenler(d, 0.35)
        let enYeni = try #require(oge(yarim, "e0"))
        #expect(yakin(enYeni.saydamlik, 0.5, 0.000001))
        #expect(enYeni.k > 1)
        #expect(yakin(try #require(oge(yarim, "e1")).saydamlik, 1))
    }

    @Test func pazarSonda() throws {
        let d = KoyDuzeni(kelimeler: Self.kelimeler("e", .deYakasi, 2) + Self.kelimeler("s", .pazar, 7))
        let l = gorunenler(d)
        let ilkSira = try (0..<4).map { try #require(oge(l, "s\($0)")) }
        for (o, x) in zip(ilkSira, [506.809, 565.603, 624.397, 683.191]) {
            #expect(o.tur == .tezgah)
            #expect(yakin(o.k, 0.31671, 0.0001))
            #expect(yakin(o.genislik, 45.226))
            #expect(yakin(o.yukseklik, 0.9 * 45.226))
            #expect(yakin(o.resimMerkezX, x))
            #expect(yakin(o.x + o.genislik / 2, x))
            #expect(yakin(o.y + o.yukseklik, 590.350))
            #expect(yakin(o.resimCapi, 22.613))
            #expect(yakin(o.resimMerkezY, 567.963))
        }
        let ikinciSira = try (4..<7).map { try #require(oge(l, "s\($0)")) }
        for (o, x) in zip(ikinciSira, [552.668, 595.0, 637.332]) {
            #expect(yakin(o.k, 0.22803, 0.0001))
            #expect(yakin(o.genislik, 32.563))
            #expect(yakin(o.resimMerkezX, x))
            #expect(yakin(o.resimMerkezY, 540.534))
        }
        #expect(yakin(d.yuruyusSiniri, 4.5))
    }

    @Test func tezgahPenceresiAltiyaKadar() {
        // p0 = 1 + 1,5 = 2,5; sıralar d = 2,5 … 9,5. d ≤ 6 olan ilk dört sıra görünür.
        let d = KoyDuzeni(kelimeler: [Self.kelime("e", .deYakasi, sira: 0)] + Self.kelimeler("s", .pazar, 32))
        let tezgahlar = gorunenler(d).filter { $0.tur == .tezgah }
        #expect(tezgahlar.count == 16)
        #expect(tezgahlar.allSatisfy { $0.k >= pow(0.72, 6) - 1e-9 })
    }

    // MARK: Yürüme sınırı ve sayılar

    @Test func yuruyusSiniriVeSayilar() {
        #expect(KoyDuzeni(kelimeler: []).yuruyusSiniri == 0)
        #expect(KoyDuzeni(kelimeler: []).sayilar == KoySayilari(de: 0, het: 0, tekne: 0, tezgah: 0))
        #expect(KoyDuzeni(kelimeler: [Self.kelime("e", .deYakasi, sira: 0)]).yuruyusSiniri == 0)
        let d = KoyDuzeni(kelimeler: Self.kelimeler("e", .deYakasi, 3) + Self.kelimeler("h", .hetYakasi, 1)
                          + Self.kelimeler("f", .kanal, 2))
        #expect(yakin(d.yuruyusSiniri, 2.8))
        #expect(d.sayilar == KoySayilari(de: 3, het: 1, tekne: 2, tezgah: 0))
        let teknece = KoyDuzeni(kelimeler: Self.kelimeler("e", .deYakasi, 2) + Self.kelimeler("f", .kanal, 4))
        #expect(yakin(teknece.yuruyusSiniri, 5.6))
        #expect(KoyDuzeni.adimYuksekligi == 140)
    }

    @Test func binlerceEvdeGorunenSinirli() {
        let d = KoyDuzeni(kelimeler: Self.kelimeler("d", .deYakasi, 1000) + Self.kelimeler("h", .hetYakasi, 1000)
                          + Self.kelimeler("f", .kanal, 300) + Self.kelimeler("s", .pazar, 400))
        #expect(d.sayilar == KoySayilari(de: 1000, het: 1000, tekne: 300, tezgah: 400))
        #expect(yakin(d.yuruyusSiniri, 1001.5 + 99, 1e-9))
        for y in [0, 500, 999.5, d.yuruyusSiniri] {
            let l = gorunenler(d, y)
            #expect(l.count <= 70, "yürüyüş \(y): \(l.count)")
            #expect(!l.isEmpty, "yürüyüş \(y)")
        }
        var y = 0.0
        while y <= d.yuruyusSiniri {
            #expect(gorunenler(d, y).count <= 70, "yürüyüş \(y)")
            y += 3.7
        }
        // Yürüme sınırında son tezgâh sırası en önde ve tam ölçekte.
        let son = gorunenler(d, d.yuruyusSiniri).filter { $0.tur == .tezgah }
        #expect(son.count == 4)
        #expect(son.allSatisfy { yakin($0.k, 1) })
    }

    // MARK: İsabet

    @Test func isabetEnOndeki() throws {
        // 2 de + 7 sıfat: ilk sıranın 3. tezgâhı (x 601,78…647,01, y 549,65…590,35) ile
        // ikinci sıranın 3. tezgâhı (x 621,05…653,61, y 527,35…556,65) (630, 553)'te üst üste biner.
        let d = KoyDuzeni(kelimeler: Self.kelimeler("e", .deYakasi, 2) + Self.kelimeler("s", .pazar, 7))
        let l = gorunenler(d)
        let on = try #require(oge(l, "s2"))
        let arka = try #require(oge(l, "s6"))
        for o in [on, arka] {
            #expect(o.x <= 630 && 630 <= o.x + o.genislik && o.y <= 553 && 553 <= o.y + o.yukseklik)
        }
        #expect(on.z > arka.z)
        #expect(d.oge(x: 630, y: 553, yuruyus: 0, genislik: Self.W, yukseklik: Self.H)?.id == Self.k("s2"))
        #expect(d.oge(x: 595, y: 100, yuruyus: 0, genislik: Self.W, yukseklik: Self.H) == nil)
        #expect(d.oge(x: 95, y: 700, yuruyus: 0, genislik: Self.W, yukseklik: Self.H)?.id == Self.k("e0"))
    }

    @Test func catiRenkKararli() {
        let kelimeler = Self.kelimeler("d", .deYakasi, 6) + Self.kelimeler("h", .hetYakasi, 6)
        let d = KoyDuzeni(kelimeler: kelimeler)
        let a = gorunenler(d)
        let b = gorunenler(KoyDuzeni(kelimeler: kelimeler.reversed()))
        #expect(a.count == 12)
        for o in a {
            let ozet = kararliOzet(o.id.description)
            #expect(o.cati == Int(ozet % 4))
            #expect(o.renk == Int((ozet >> 8) % 9))
            #expect((0...3).contains(o.cati) && (0...8).contains(o.renk))
            let diger = b.first { $0.id == o.id }
            #expect(diger?.cati == o.cati && diger?.renk == o.renk)
        }
        #expect(Set(a.map(\.cati)).count > 1)
    }

    // MARK: Metinler

    @Test func koyMetinleri() {
        #expect(koyAltKarti(sonuk: 6, evSayisi: 20) == KoyAltKarti(
            baslik: "Bu akşam 6 evin ışığı söndü.",
            aciklama: "Kısa bir yürüyüşle yakarsın. Yaklaşık 2 dakika.", dugme: .yuruyus))
        #expect(koyAltKarti(sonuk: 0, evSayisi: 20) == KoyAltKarti(
            baslik: "Bu akşam bütün ışıklar yanıyor.", aciklama: "Kanal boyunca yürümek için kaydır.", dugme: nil))
        #expect(koyAltKarti(sonuk: 0, evSayisi: 0) == KoyAltKarti(
            baslik: "Köyün seni bekliyor.",
            aciklama: "Bir metinde bir kelimeye tıkladığında ilk ev buraya yerleşir.", dugme: .okumayaGit))

        #expect(koyCipleri(KoySayilari(de: 96, het: 81, tekne: 37, tezgah: 0))
            == ["de yakası · 96 ev", "kanalda 37 tekne · fiiller", "het yakası · 81 ev"])
        #expect(koyCipleri(KoySayilari(de: 1, het: 2, tekne: 3, tezgah: 4)).last == "pazarda 4 tezgâh")

        let d = KoyDuzeni(kelimeler: [
            Self.kelime("tafel", .deYakasi, sira: 0), Self.kelime("huis", .hetYakasi, sira: 0, sonuk: true),
            Self.kelime("lopen", .kanal, sira: 0), Self.kelime("snel", .pazar, sira: 0, sonuk: true),
        ])
        let l = gorunenler(d)
        #expect(ogeErisimMetni(oge(l, "tafel")!) == "tafel, de yakasında ev, ışığı yanıyor")
        #expect(ogeErisimMetni(oge(l, "huis")!) == "huis, het yakasında ev, ışığı sönük")
        #expect(ogeErisimMetni(oge(l, "lopen")!) == "lopen, kanalda tekne, ışığı yanıyor")
        #expect(ogeErisimMetni(oge(l, "snel")!) == "snel, pazarda tezgâh, ışığı sönük")
    }

    // MARK: Uzak şehir

    @Test func sehirPencereleri() {
        #expect(Sehir.pencereSayisi == 288)
        #expect(Sehir.yananSayi(bilinen: 0) == 0)
        #expect(Sehir.yananSayi(bilinen: 1) == 1)
        #expect(Sehir.yananSayi(bilinen: 3200) == 267)
        #expect(Sehir.yananSayi(bilinen: 10_000) == 288)
        let p = Sehir.pencereler()
        #expect(p == Sehir.pencereler())
        #expect(p.count == 288)
        #expect(Set(p.map { "\($0.x),\($0.y)" }).count == 288)
        #expect(p.allSatisfy { $0.y >= 352.0 / 900 && $0.y <= 472.0 / 900 && $0.x > 0 && $0.x < 1 })
    }

    private let takvim: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return c
    }()

    private func an(_ g: Int, _ sa: Int = 12) -> Date {
        takvim.date(from: DateComponents(year: 2026, month: 12, day: g, hour: sa))!
    }

    private func fsrs(siradaki: Date) -> FSRSDurumu {
        FSRSDurumu(stabilite: 3, zorluk: 5, sonTekrar: an(1), siradaki: siradaki)
    }

    @Test func sirasiGecmisOrani() {
        let koy = ["a", "b", "c", "d"].map { Self.kelime($0, .deYakasi, sira: 0) }
        let anlik = OgrenmeAnligi(kayitlar: [
            Self.k("a"): OgrenmeKaydi(anahtar: Self.k("a"), fsrs: fsrs(siradaki: an(10, 4))),
            Self.k("b"): OgrenmeKaydi(anahtar: Self.k("b"), fsrs: fsrs(siradaki: an(14, 4))),
            Self.k("c"): OgrenmeKaydi(anahtar: Self.k("c"), bilinen: .okuma),
            // Köyde olmayan, sırası gelmiş kayıt sayılmaz.
            Self.k("z"): OgrenmeKaydi(anahtar: Self.k("z"), fsrs: fsrs(siradaki: an(10, 4))),
        ], tarama: nil, bugun: "2026-12-11", sonukler: [])
        #expect(PlaatjeCore.sirasiGecmisOrani(anlik: anlik, koy: koy, simdi: an(11), takvim: takvim) == 0.25)
        #expect(PlaatjeCore.sirasiGecmisOrani(anlik: anlik, koy: [], simdi: an(11), takvim: takvim) == 0)
        #expect(koyKaranligi(sirasiGecmisOrani: 1) == 0.25)
        #expect(yakin(koyKaranligi(sirasiGecmisOrani: 0.2), 0.05, 1e-12))
        #expect(koyKaranligi(sirasiGecmisOrani: 0) == 0)
    }

    @Test func toplamCiftSaymaz() {
        // Liste: 140 dolgu kelimesi, sonra huis (141.).
        let liste = SiklikListesi(metin: ((1...140).map { "dolgu\($0)" } + ["huis", "zeldzaam"]).joined(separator: "\n"))
        #expect(liste.sira("huis") == 141)
        let tarama = TaramaSonucu(tarih: an(1), tahmin: 3000, esik: 2000, bilinenler: [], atlandi: false)
        let koy = [Self.kelime("huis", .hetYakasi, sira: 0)]
        var kayitlar: [KelimeAnahtari: OgrenmeKaydi] = [
            Self.k("huis"): OgrenmeKaydi(anahtar: Self.k("huis"), fsrs: fsrs(siradaki: an(14))),
            Self.k("lopen"): OgrenmeKaydi(anahtar: Self.k("lopen"), bilinen: .okuma),
        ]
        let anlik = OgrenmeAnligi(kayitlar: kayitlar, tarama: tarama, bugun: "2026-12-11", sonukler: [])
        let sehir = sehirSayisi(anlik: anlik, siklik: liste, koy: koy)
        #expect(sehir == 3000 + 1 - 1)
        #expect(koyToplami(koy: koy, sehir: sehir) == 3001)

        // Tarama kaynaklı bilinen: eşiğin altındaki zaten tahminde, üstündeki ya da listede olmayan eklenir.
        kayitlar[Self.k("dolgu5")] = OgrenmeKaydi(anahtar: Self.k("dolgu5"), bilinen: .tarama)
        kayitlar[Self.k("onbekend")] = OgrenmeKaydi(anahtar: Self.k("onbekend"), bilinen: .tarama)
        let ikinci = OgrenmeAnligi(kayitlar: kayitlar, tarama: TaramaSonucu(
            tarih: an(1), tahmin: 3000, esik: 100, bilinenler: [], atlandi: false), bugun: "2026-12-11", sonukler: [])
        // huis eşiğin (100) üstünde: düşülmez. dolgu5 ≤ 100: eklenmez. onbekend listede yok: eklenir.
        #expect(sehirSayisi(anlik: ikinci, siklik: liste, koy: koy) == 3000 + 1 + 1)

        #expect(sehirSayisi(anlik: .bos, siklik: nil, koy: koy) == 0)
    }
}
