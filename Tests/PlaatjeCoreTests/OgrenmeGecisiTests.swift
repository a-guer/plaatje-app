import Foundation
import Testing
@testable import PlaatjeCore

/// Depo kökü: bu dosya Tests/PlaatjeCoreTests/ altındadır.
private let depoKoku = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private func gercekListe() throws -> SiklikListesi {
    try SiklikListesi.yukle(depoKoku.appendingPathComponent("veri/siklik/nl-siklik.txt"))
}

@Suite struct OgrenmeGecisiTests {
    private let takvim: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return c
    }()

    private func an(_ y: Int, _ ay: Int, _ g: Int, _ sa: Int = 12) -> Date {
        takvim.date(from: DateComponents(year: y, month: ay, day: g, hour: sa))!
    }

    private var simdi: Date { an(2026, 12, 11, 12) }

    private func geciciKok() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    private func defter(_ depo: Depo, _ t: Date? = nil) -> OgrenmeDefteri {
        let t = t ?? simdi
        return OgrenmeDefteri(depo: depo, saat: { t }, takvim: takvim)
    }

    private func adlar(_ kok: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: kok.path)
    }

    private func oku(_ kok: URL, _ ad: String) throws -> Data {
        try Data(contentsOf: kok.appendingPathComponent(ad))
    }

    private func yaz(_ metin: String, _ kok: URL, _ ad: String) throws {
        try Data(metin.utf8).write(to: kok.appendingPathComponent(ad))
    }

    private static func k(_ lemma: String) -> KelimeAnahtari { KelimeAnahtari(lemma: lemma, anlamNo: 1) }

    private func kart(_ anlam: String) -> KartIcerigi { KartIcerigi(anlam: anlam, aha: "") }

    private func cizim(_ dosya: String) -> CizimKaydi {
        CizimKaydi(dosya: dosya, teknik: "t", sahne: "s", tarih: an(2026, 12, 1))
    }

    /// Plan 1 biçiminde bir kitaplık: `Depo.kaydet` ile, `turBelli` alanı olmadan.
    @discardableResult
    private func planBirKitapligi(_ depo: Depo) async throws -> UUID {
        for (ad, svg) in [("ziekenhuis-1-1", "<svg id='z'/>"), ("fietst-1-1", "<svg id='f'/>"),
                          ("huis-1-1", "<svg id='h'/>")] {
            _ = try await depo.svgYaz(svg, ad: ad)
        }
        try await depo.kaydet(KelimeKaydi(
            id: Self.k("ziekenhuis"), tur: .isim, kart: kart("hastane"),
            cizimler: [cizim("resimler/ziekenhuis-1-1.svg")], eklenme: an(2026, 12, 5, 10)))
        try await depo.kaydet(KelimeKaydi(
            id: Self.k("fietst"), tur: .diger, kart: kart("bisiklet sürüyor"),
            cizimler: [cizim("resimler/fietst-1-1.svg")], eklenme: an(2026, 12, 6, 10)))
        try await depo.kaydet(KelimeKaydi(
            id: Self.k("huis"), tur: .diger, cizimler: [cizim("resimler/huis-1-1.svg")],
            eklenme: an(2026, 12, 7, 10)))
        try await depo.kaydet(KelimeKaydi(
            id: Self.k("tafel"), tur: .isim, eklenme: an(2026, 12, 7, 11)))
        try await depo.kaydet(KelimeKaydi(
            id: Self.k("ayşe"), tur: .ozelAd, kart: kart("Ayşe"), eklenme: an(2026, 12, 8, 10)))
        let metin = Metin(baslik: "Het ziekenhuis", kaynak: .yapistirma,
                          sayfalar: ["Ik ga naar het ziekenhuis."], eklenme: an(2026, 12, 5, 9))
        try await depo.kaydet(metin)
        try await depo.kuyrukKaydet(Data(#"[{"anahtar":"huis#1"}]"#.utf8))
        return metin.id
    }

    private func planBirDosyalari(_ kok: URL, metin: UUID) -> [String] {
        ["kelimeler.json", "metinler/\(metin.uuidString).json", "kuyruk.json",
         "resimler/ziekenhuis-1-1.svg", "resimler/fietst-1-1.svg", "resimler/huis-1-1.svg"]
    }

    private func ogrenmeDosyasi(_ kok: URL) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: oku(kok, "ogrenme.json")) as? [String: Any])
    }

    // MARK: Geçiş

    @Test func planBirVerisiKayipsizGecer() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let metin = try await planBirKitapligi(depo)
        #expect(!(try oku(kok, "kelimeler.json")).contains(Data("turBelli".utf8)))
        let dosyalar = planBirDosyalari(kok, metin: metin)
        let once = try dosyalar.map { try oku(kok, $0) }

        let kelimeler = await depo.kelimeler()
        let d = defter(depo)
        try await d.yukle(kelimeler: kelimeler)

        // Plan 1 dosyaları bayt bayt aynı.
        for (ad, veri) in zip(dosyalar, once) {
            #expect(try oku(kok, ad) == veri, "\(ad) değişti")
        }
        // Türü belli olmayan, kartsız ve özel ad kayıtları yerinde bekler.
        let sonra = await depo.kelimeler()
        #expect(sonra == kelimeler)
        for a in ["fietst", "huis", "tafel", "ayşe"] { #expect(sonra[Self.k(a)] != nil) }

        // ogrenme.json kuruldu; tek kayıt ziekenhuis#1.
        #expect(try adlar(kok).contains("ogrenme.json"))
        let anlik = await d.anlik()
        #expect(Array(anlik.kayitlar.keys) == [Self.k("ziekenhuis")])
        let z = try #require(anlik.kayitlar[Self.k("ziekenhuis")])
        let fsrs = try #require(z.fsrs)
        #expect(fsrs.stabilite == 0.212)
        #expect(fsrs.sonTekrar == an(2026, 12, 5, 10))
        #expect(fsrs.siradaki == an(2026, 12, 6, 4))
        #expect(z.gecmis.count == 1)
        #expect(z.gecmis.first?.kaynak == .ilkBakis)
        #expect(z.gecmis.first?.not == .unuttu)
        #expect(z.gecmis.first?.tarih == an(2026, 12, 5, 10))
        #expect(z.ardisikBasari == 0)
        #expect(z.durum == .yeni)
        #expect(anlik.bugun == "2026-12-11")
        #expect(anlik.tarama == nil)
        #expect(anlik.sonukler.isEmpty)
        #expect(try ogrenmeDosyasi(kok)["surum"] as? Int == 1)

        // İkinci açılış: geçiş tekrarlanmaz (yeni kartlı kelime kayıt almaz), dosya değişmez.
        let ogrenmeOnce = try oku(kok, "ogrenme.json")
        var yeniKelimeler = kelimeler
        yeniKelimeler[Self.k("boek")] = KelimeKaydi(id: Self.k("boek"), tur: .isim, kart: kart("kitap"),
                                                    eklenme: an(2026, 12, 12, 10))
        let d2 = defter(depo, an(2026, 12, 13, 12))
        try await d2.yukle(kelimeler: yeniKelimeler)
        #expect(await d2.anlik().kayitlar == anlik.kayitlar)
        #expect(try oku(kok, "ogrenme.json") == ogrenmeOnce)
        #expect(!(try adlar(kok)).contains { $0.contains(".bozuk-") })
    }

    @Test func ogrenmeDosyasiSiraliYazilir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        var kelimeler: [KelimeAnahtari: KelimeKaydi] = [:]
        for (lemma, tur) in [("zon", SozcukTuru.isim), ("appel", .isim), ("lopen", .fiil),
                             ("mooi", .sifat), ("snel", .zarf), ("echter", .diger),
                             ("de", .islev), ("twee", .sayi)] {
            kelimeler[Self.k(lemma)] = KelimeKaydi(id: Self.k(lemma), tur: tur, kart: kart(lemma),
                                                   eklenme: an(2026, 12, 2), turBelli: true)
        }
        try await defter(depo).yukle(kelimeler: kelimeler)
        let dizi = try #require(try ogrenmeDosyasi(kok)["kayitlar"] as? [[String: Any]])
        let sira = dizi.compactMap { ($0["anahtar"] as? [String: Any])?["lemma"] as? String }
        // Gerçek `diger` (turBelli) içerik kelimesidir; işlev ve sayı kayıt almaz.
        #expect(sira == ["appel", "echter", "lopen", "mooi", "snel", "zon"])
    }

    @Test func bozukOgrenmeYenidenKurulur() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try await planBirKitapligi(depo)
        try yaz("{bozuk", kok, "ogrenme.json")
        let d = defter(depo)
        try await d.yukle(kelimeler: await depo.kelimeler())
        let yedek = try #require(try adlar(kok).first { $0.hasPrefix("ogrenme.json.bozuk-") })
        #expect(try oku(kok, yedek) == Data("{bozuk".utf8))
        #expect(Array(await d.anlik().kayitlar.keys) == [Self.k("ziekenhuis")])
        #expect(try ogrenmeDosyasi(kok)["surum"] as? Int == 1)
    }

    @Test func yanlisBicimKenaraAlinir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try await planBirKitapligi(depo)
        let yanlis = #"{"surum":1,"kayitlar":5}"#
        try yaz(yanlis, kok, "ogrenme.json")
        try yaz(#"{"gun":3}"#, kok, "aksam.json")
        try yaz(#"{"tahmin":"çok"}"#, kok, "tarama.json")
        let d = defter(depo)
        try await d.yukle(kelimeler: await depo.kelimeler())
        let liste = try adlar(kok)

        let ogrenmeYedek = try #require(liste.first { $0.hasPrefix("ogrenme.json.bozuk-") })
        #expect(try oku(kok, ogrenmeYedek) == Data(yanlis.utf8))
        #expect(Array(await d.anlik().kayitlar.keys) == [Self.k("ziekenhuis")])
        #expect(try ogrenmeDosyasi(kok)["kayitlar"] is [Any])

        let aksamYedek = try #require(liste.first { $0.hasPrefix("aksam.json.bozuk-") })
        #expect(try oku(kok, aksamYedek) == Data(#"{"gun":3}"#.utf8))
        #expect(!liste.contains("aksam.json"))
        #expect(await d.anlik().sonukler.isEmpty)

        let taramaYedek = try #require(liste.first { $0.hasPrefix("tarama.json.bozuk-") })
        #expect(try oku(kok, taramaYedek) == Data(#"{"tahmin":"çok"}"#.utf8))
        #expect(await d.anlik().tarama == nil)
    }

    @Test func taninmayanGirdiAtlanir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try yaz(#"""
        {"surum":1,"kayitlar":[
          {"anahtar":{"lemma":"appel","anlamNo":1},"ardisikBasari":2,"bilinen":"okuma"},
          {"anahtar":{"lemma":"bozuk","anlamNo":1},"fsrs":"yok"},
          {"anahtar":7},
          {"anahtar":{"lemma":"zon","anlamNo":2},"bilinen":"tarama","gelecekAlani":true}
        ]}
        """#, kok, "ogrenme.json")
        let ilk = try oku(kok, "ogrenme.json")
        let d = defter(depo)
        // Kartlı bir kelime verilir: geçiş çalışsaydı kaydı açılırdı.
        try await d.yukle(kelimeler: [Self.k("boek"): KelimeKaydi(
            id: Self.k("boek"), tur: .isim, kart: kart("kitap"), eklenme: an(2026, 12, 2))])
        let kayitlar = await d.anlik().kayitlar
        #expect(Set(kayitlar.keys) == [Self.k("appel"), KelimeAnahtari(lemma: "zon", anlamNo: 2)])
        #expect(kayitlar[Self.k("appel")]?.ardisikBasari == 2)
        #expect(kayitlar[Self.k("appel")]?.durum == .bilinen)
        // Atlanan girdi sonraki yazmada silinecek: önce dosyanın kopyası alınır; asıl dosya yerinde.
        try yedekAsliylaAyni(kok, ilk)
    }

    /// `ogrenme.json.bozuk-*` tam bir tane ve içeriği `ilk`; `ogrenme.json` değişmemiş.
    private func yedekAsliylaAyni(_ kok: URL, _ ilk: Data) throws {
        let yedekler = try adlar(kok).filter { $0.hasPrefix("ogrenme.json.bozuk-") }
        #expect(yedekler.count == 1)
        for y in yedekler { #expect(try oku(kok, y) == ilk) }
        #expect(try oku(kok, "ogrenme.json") == ilk)
    }

    @Test func bozukTekrarKaydiDusurmez() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try yaz(#"""
        {"surum":1,"kayitlar":[{"anahtar":{"lemma":"appel","anlamNo":1},"ardisikBasari":3,
          "fsrs":{"stabilite":30,"zorluk":5,"sonTekrar":"2026-12-01T10:00:00Z","siradaki":"2026-12-31T03:00:00Z"},
          "gecmis":[{"tarih":"2026-11-01T10:00:00Z","not":1,"kaynak":"ilkBakis"},
                    {"tarih":"2026-11-02T10:00:00Z","not":9,"kaynak":"gelecekKaynagi"},
                    {"tarih":"2026-12-01T10:00:00Z","not":3,"kaynak":"yuruyus"}]}]}
        """#, kok, "ogrenme.json")
        let ilk = try oku(kok, "ogrenme.json")
        let d = defter(depo)
        try await d.yukle(kelimeler: [:])
        let appel = try #require(await d.anlik().kayitlar[Self.k("appel")])
        #expect(appel.fsrs?.stabilite == 30)
        #expect(appel.ardisikBasari == 3)
        #expect(appel.gecmis.map(\.not) == [.unuttu, .iyi])
        #expect(appel.durum == .oturdu)
        try yedekAsliylaAyni(kok, ilk)
    }

    @Test func bilinmeyenAlanYedeklenir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try yaz(#"{"surum":1,"kayitlar":[{"anahtar":{"lemma":"appel","anlamNo":1},"yeniAlan":[1,2]}]}"#,
                kok, "ogrenme.json")
        let ilk = try oku(kok, "ogrenme.json")
        let d = defter(depo)
        try await d.yukle(kelimeler: [:])
        #expect(await d.anlik().kayitlar[Self.k("appel")] != nil)
        try yedekAsliylaAyni(kok, ilk)
        // Yeniden açılış aynı içerik için ikinci kopya almaz.
        try await defter(depo).yukle(kelimeler: [:])
        try yedekAsliylaAyni(kok, ilk)
    }

    @Test func yeniSurumUstuneYazilmaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try await planBirKitapligi(depo)
        try yaz(#"{"surum":2,"kayitlar":[{"anahtar":{"lemma":"appel","anlamNo":1}}],"yeni":{}}"#,
                kok, "ogrenme.json")
        let ilk = try oku(kok, "ogrenme.json")
        let d = defter(depo)
        await #expect(throws: OgrenmeDefteriHatasi.yeniSurum(2)) {
            try await d.yukle(kelimeler: await depo.kelimeler())
        }
        #expect(await d.anlik().kayitlar.isEmpty)
        await #expect(throws: OgrenmeDefteriHatasi.yuklenmedi) {
            try await d.degistir { $0.kayitlar[Self.k("boek")] = OgrenmeKaydi(anahtar: Self.k("boek")) }
        }
        try yedekAsliylaAyni(kok, ilk)
    }

    @Test(.enabled(if: getuid() != 0, "root'ta chmod etkisiz"))
    func okunamayanOgrenmeUstuneYazilmaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try await planBirKitapligi(depo)
        let url = kok.appendingPathComponent("ogrenme.json")
        let icerik = #"{"surum":1,"kayitlar":[]}"#
        try yaz(icerik, kok, "ogrenme.json")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path) }
        let d = defter(depo)
        await #expect(throws: DepoHatasi.self) { try await d.yukle(kelimeler: await depo.kelimeler()) }
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
        #expect(try oku(kok, "ogrenme.json") == Data(icerik.utf8))
        #expect(!(try adlar(kok)).contains { $0.contains(".bozuk-") })
        #expect(await d.anlik().kayitlar.isEmpty)
    }

    // MARK: Açılış (R2-31)

    /// `kelimeler.json` geçersiz JSON ya da biçimi yanlışsa açılış defteri yüklemez: boş bir listeyle
    /// geçiş yazılmaz, dosyaya dokunulmaz. Dosya düzelince sonraki açılış geçişi yapar.
    @Test(arguments: ["{bozuk", #"{"kelimeler":1}"#])
    func bozukKelimelerleGecisYazilmaz(_ bozuk: String) async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try await planBirKitapligi(depo)
        let iyi = try oku(kok, "kelimeler.json")
        try yaz(bozuk, kok, "kelimeler.json")

        let acilis = await defter(depo).ac()
        #expect(!acilis.acik && acilis.hata != nil)
        #expect(acilis.kelimeler.isEmpty)
        #expect(!(try adlar(kok)).contains("ogrenme.json"))
        #expect(try oku(kok, "kelimeler.json") == Data(bozuk.utf8))
        #expect(!(try adlar(kok)).contains { $0.contains(".bozuk-") })

        try iyi.write(to: kok.appendingPathComponent("kelimeler.json"))
        let sonraki = await defter(depo).ac()
        #expect(sonraki.acik && sonraki.hata == nil)
        #expect(sonraki.kelimeler.count == 5)
        let d = defter(depo)
        _ = await d.ac()
        #expect(await d.anlik().kayitlar[Self.k("ziekenhuis")]?.fsrs != nil)
    }

    /// Okunamayan `kelimeler.json` (aynı yolda klasör; root'ta da okunamaz): geçiş yazılmaz.
    @Test func okunamayanKelimelerleGecisYazilmaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try await planBirKitapligi(depo)
        let iyi = try oku(kok, "kelimeler.json")
        let url = kok.appendingPathComponent("kelimeler.json")
        try FileManager.default.removeItem(at: url)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        await #expect(throws: DepoHatasi.self) { try await depo.kelimelerAtar() }

        let acilis = await defter(depo).ac()
        #expect(!acilis.acik && acilis.kelimeler.isEmpty)
        #expect(!(try adlar(kok)).contains("ogrenme.json"))

        try FileManager.default.removeItem(at: url)
        try iyi.write(to: url)
        let d = defter(depo)
        let sonraki = await d.ac()
        #expect(sonraki.acik)
        #expect(await d.anlik().kayitlar[Self.k("ziekenhuis")]?.fsrs != nil)
    }

    /// Kelimeler okundu ama defter yüklenemedi (yeni sürüm): kelimeler gösterilir, defter kapalı.
    @Test func defterAcilamazsaKelimelerYineGelir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try await planBirKitapligi(depo)
        try yaz(#"{"surum":2,"kayitlar":[]}"#, kok, "ogrenme.json")
        let acilis = await defter(depo).ac()
        #expect(!acilis.acik && acilis.hata != nil)
        #expect(acilis.kelimeler.count == 5)
        // Kelimesiz yeni bir depo: dosya yok, boş liste, defter açık.
        let bosKok = geciciKok(); defer { try? FileManager.default.removeItem(at: bosKok) }
        let bos = try Depo(kok: bosKok)
        #expect(try await bos.kelimelerAtar().isEmpty)
        #expect(await defter(bos).ac().acik)
    }

    // MARK: Anlık görüntü

    @Test func anlikTaramaEsigi() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let liste = try gercekListe()
        // Planın denemesinde 141.; işlenmiş listede 125. Test yalnız eşiğin altında olmasına dayanır.
        #expect(try #require(liste.sira("huis")) <= 2000)
        let tarama = TaramaSonucu(tarih: an(2026, 12, 10), tahmin: 3000, esik: 2000,
                                  bilinenler: ["huis"], atlandi: false)
        try await depo.dosyaKaydet(Depo.kodlayici().encode(tarama), .tarama)
        let d = defter(depo)
        try await d.yukle(kelimeler: [:])
        let anlik = await d.anlik()
        #expect(anlik.tarama == tarama)
        #expect(anlik.kayitlar[Self.k("huis")] == nil)
        #expect(anlik.durum(Self.k("huis"), siklik: liste) == .bilinen)
        let seyrek = KelimeAnahtari(lemma: try #require(liste.kelime(sira: 2500)), anlamNo: 1)
        #expect(anlik.durum(seyrek, siklik: liste) == nil)
        #expect(anlik.durum(Self.k("huis"), siklik: nil) == nil)
        #expect(OgrenmeAnligi.bos.durum(Self.k("huis"), siklik: liste) == nil)
    }

    @Test func anlikKayitTaramadanOnceGelir() throws {
        let liste = try gercekListe()
        let t = an(2026, 12, 10)
        let huis = OgrenmeKaydi(anahtar: Self.k("huis"),
                                fsrs: FSRSDurumu(stabilite: 0.212, zorluk: 6.4, sonTekrar: t, siradaki: t))
        let anlik = OgrenmeAnligi(
            kayitlar: [huis.anahtar: huis],
            tarama: TaramaSonucu(tarih: t, tahmin: 3000, esik: 2000, bilinenler: [], atlandi: false),
            bugun: "2026-12-11", sonukler: [])
        // Taramada bilinen sayılsa da tıklanan kelime "yeni"dir.
        #expect(anlik.durum(Self.k("huis"), siklik: liste) == .yeni)
        // Yalnız geçilmiş (durumu olmayan) kayıt eşiğin altındaysa taramadan bilinendir (K2).
        let gecilmis = OgrenmeKaydi(anahtar: Self.k("huis"), gecisGunleri: ["2026-12-10"])
        var anlik2 = anlik
        anlik2.kayitlar = [gecilmis.anahtar: gecilmis]
        #expect(gecilmis.durum == nil)
        #expect(anlik2.durum(Self.k("huis"), siklik: liste) == .bilinen)
        anlik2.tarama = nil
        #expect(anlik2.durum(Self.k("huis"), siklik: liste) == nil)
    }

    // MARK: R2-19 onarımı

    @Test func aksamOzetiGecmistenOnarilir() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let a = Self.k("appel"), b = Self.k("boek"), c = Self.k("zon")
        func kayit(_ k: KelimeAnahtari, _ not: Not, _ tarih: Date) -> OgrenmeKaydi {
            var r = OgrenmeKaydi(anahtar: k, fsrs: FSRSDurumu(stabilite: 3, zorluk: 5, sonTekrar: tarih,
                                                              siradaki: tarih))
            r.tekrarEkle(Tekrar(tarih: tarih, not: not, kaynak: .yuruyus))
            return r
        }
        // a bugün iyi aldı ama aksam.json yazılamadan çökülmüş; b bugün unuttu; c dün iyi aldı.
        let kayitlar = [kayit(a, .iyi, an(2026, 12, 11, 20)), kayit(b, .unuttu, an(2026, 12, 11, 20)),
                        kayit(c, .iyi, an(2026, 12, 10, 20))]
        try await depo.dosyaKaydet(Depo.kodlayici().encode(OgrenmeDosyasi(kayitlar: kayitlar)), .ogrenme)
        try await depo.dosyaKaydet(Depo.kodlayici().encode(
            AksamOzeti(gun: "2026-12-11", secilenler: [c, a, b], yakilanlar: [])), .aksam)
        let ogrenmeOnce = try oku(kok, "ogrenme.json")

        let d = defter(depo, an(2026, 12, 11, 22))
        try await d.yukle(kelimeler: [:])
        #expect(await d.anlik().sonukler == [c, b])
        #expect(try oku(kok, "ogrenme.json") == ogrenmeOnce)

        // Ertesi akşam dünkü seçim bayattır: sönük lamba yok (Görev 6 yeniden seçer).
        let ertesi = defter(depo, an(2026, 12, 12, 20))
        try await ertesi.yukle(kelimeler: [:])
        #expect(await ertesi.anlik().sonukler.isEmpty)
        #expect(await ertesi.anlik().bugun == "2026-12-12")
    }

    // MARK: Depo dosyaları

    @Test func depoDosyalari() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        #expect(DepoDosyasi.ogrenme.rawValue == "ogrenme.json")
        #expect(DepoDosyasi.tarama.rawValue == "tarama.json")
        #expect(DepoDosyasi.aksam.rawValue == "aksam.json")
        #expect(await depo.dosya(.aksam) == nil)
        try await depo.dosyaKaydet(Data(#"{"gun":"2026-12-11"}"#.utf8), .aksam)
        #expect(await depo.dosya(.aksam) == Data(#"{"gun":"2026-12-11"}"#.utf8))
        try yaz("{bozuk", kok, "tarama.json")
        #expect(await depo.dosya(.tarama) == nil)
        #expect(try adlar(kok).contains { $0.hasPrefix("tarama.json.bozuk-") })
        #expect(!(try adlar(kok)).contains("tarama.json"))
        try await depo.kenaraAl(.ogrenme) // yoksa sessizce hiçbir şey yapmaz
        #expect(!(try adlar(kok)).contains { $0.hasPrefix("ogrenme.json") })
    }

    @Test func ayniSaniyedeIkiYedekKorunur() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        // Bu ve sonraki saniyenin yedek adları önceden dolu: `-2` dalı her koşuda sınanır.
        let t = Int(Date().timeIntervalSince1970)
        for s in [t, t + 1] { try yaz("eski", kok, "ogrenme.json.bozuk-\(s)") }
        try yaz("bir", kok, "ogrenme.json")
        try await depo.kenaraAl(.ogrenme)
        try yaz("iki", kok, "ogrenme.json")
        try await depo.kenaraAl(.ogrenme)
        let yedekler = try adlar(kok).filter { $0.hasPrefix("ogrenme.json.bozuk-") }
        #expect(yedekler.count == 4)
        let icerikler = try yedekler.map { String(decoding: try oku(kok, $0), as: UTF8.self) }
        #expect(icerikler.sorted() == ["bir", "eski", "eski", "iki"])
        #expect(yedekler.contains { $0.hasSuffix("-2") })
    }

    // MARK: Yükleme kapısı ve sıralı değişiklik

    @Test func yuklemedenYazilmaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        try yaz(#"{"surum":1,"kayitlar":[{"anahtar":{"lemma":"appel","anlamNo":1}}]}"#, kok, "ogrenme.json")
        let ilk = try oku(kok, "ogrenme.json")
        let d = defter(depo)
        await #expect(throws: OgrenmeDefteriHatasi.yuklenmedi) {
            try await d.degistir { $0.kayitlar[Self.k("boek")] = OgrenmeKaydi(anahtar: Self.k("boek")) }
        }
        #expect(try oku(kok, "ogrenme.json") == ilk)
    }

    @Test func yuklemeyleEszamanliDegisiklikVeriSilmez() async throws {
        for _ in 0..<20 {
            let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
            let depo = try Depo(kok: kok)
            try await planBirKitapligi(depo)
            let kelimeler = await depo.kelimeler()
            let d = defter(depo)
            async let yukleme: Void = d.yukle(kelimeler: kelimeler)
            async let degisiklik: Bool = {
                do {
                    try await d.degistir { $0.kayitlar[Self.k("boek")] = OgrenmeKaydi(anahtar: Self.k("boek")) }
                    return true
                } catch OgrenmeDefteriHatasi.yuklenmedi { return false }
            }()
            try await yukleme
            let yazildi = try await degisiklik
            // Hangi sıra gelirse gelsin: geçiş kaydı diskte, bellek diskle aynı.
            let diskten = defter(depo)
            try await diskten.yukle(kelimeler: kelimeler)
            let kayitlar = await diskten.anlik().kayitlar
            #expect(kayitlar[Self.k("ziekenhuis")] != nil)
            #expect((kayitlar[Self.k("boek")] != nil) == yazildi)
            #expect(await d.anlik().kayitlar == kayitlar)
        }
    }

    @Test func eszamanliDegisikliklerKaybolmaz() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let d = defter(depo)
        try await d.yukle(kelimeler: [:])
        let anahtarlar = (0..<40).map { KelimeAnahtari(lemma: "woord\($0)", anlamNo: 1) }
        try await withThrowingTaskGroup(of: Void.self) { grup in
            for a in anahtarlar {
                grup.addTask {
                    try await d.degistir { v in
                        v.kayitlar[a] = OgrenmeKaydi(anahtar: a, ardisikBasari: 1)
                        var aksam = v.aksam ?? AksamOzeti(gun: "2026-12-11", secilenler: [], yakilanlar: [])
                        aksam.secilenler.append(a)
                        v.aksam = aksam
                    }
                }
            }
            try await grup.waitForAll()
        }
        let bellek = await d.anlik()
        #expect(Set(bellek.kayitlar.keys) == Set(anahtarlar))
        #expect(Set(bellek.sonukler) == Set(anahtarlar))
        // Diskteki iki dosya birbiriyle ve bellekle aynı.
        let diskten = defter(depo)
        try await diskten.yukle(kelimeler: [:])
        let disk = await diskten.anlik()
        #expect(disk.kayitlar == bellek.kayitlar)
        #expect(disk.sonukler == bellek.sonukler)
    }

    @Test func ikinciDosyaYazilamazsaBellekDiskleAyni() async throws {
        let kok = geciciKok(); defer { try? FileManager.default.removeItem(at: kok) }
        let depo = try Depo(kok: kok)
        let d = defter(depo)
        try await d.yukle(kelimeler: [:])
        // aksam.json yazılamaz: yerinde bir klasör var.
        try FileManager.default.createDirectory(at: kok.appendingPathComponent("aksam.json"),
                                                withIntermediateDirectories: false)
        let a = Self.k("appel")
        await #expect(throws: DepoHatasi.self) {
            try await d.degistir { v in
                v.kayitlar[a] = OgrenmeKaydi(anahtar: a)
                v.aksam = AksamOzeti(gun: "2026-12-11", secilenler: [a], yakilanlar: [])
            }
        }
        // R2-19: ogrenme.json önce yazıldı; bellek onu yansıtır, yazılamayan özeti yansıtmaz.
        let bellek = await d.anlik()
        #expect(bellek.kayitlar[a] != nil)
        #expect(bellek.sonukler.isEmpty)
        let ogrenme = try #require(try JSONSerialization.jsonObject(with: oku(kok, "ogrenme.json")) as? [String: Any])
        #expect((ogrenme["kayitlar"] as? [Any])?.count == 1)
    }
}
