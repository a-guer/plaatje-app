import Foundation
import Testing
@testable import PlaatjeCore

@Suite struct OgrenmeKaydiTests {
    private let takvim: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return c
    }()

    private func an(_ y: Int, _ ay: Int, _ g: Int, _ sa: Int = 12) -> Date {
        takvim.date(from: DateComponents(year: y, month: ay, day: g, hour: sa))!
    }

    private let anahtar = KelimeAnahtari(lemma: "fiets", anlamNo: 1)

    private func kayit(ardisik: Int = 0, s: Double?, bilinen: BilinenKaynagi? = nil) -> OgrenmeKaydi {
        let t = an(2026, 12, 1)
        return OgrenmeKaydi(
            anahtar: anahtar,
            fsrs: s.map { FSRSDurumu(stabilite: $0, zorluk: 5, sonTekrar: t, siradaki: t) },
            ardisikBasari: ardisik, bilinen: bilinen)
    }

    @Test func durumKurallari() {
        let tablo: [(OgrenmeKaydi, OgrenmeDurumu?)] = [
            (kayit(s: nil, bilinen: .tarama), .bilinen),
            (kayit(s: nil, bilinen: .okuma), .bilinen),
            (kayit(s: nil, bilinen: nil), nil),
            (kayit(ardisik: 1, s: 50), .yeni),
            (kayit(ardisik: 2, s: 6.26), .tanidik),
            (kayit(ardisik: 3, s: 21), .oturdu),
            (kayit(ardisik: 3, s: 89.9), .oturdu),
            (kayit(ardisik: 3, s: 90), .bilinen),
        ]
        for (k, beklenen) in tablo {
            #expect(k.durum == beklenen, "ardisik \(k.ardisikBasari), S \(String(describing: k.fsrs?.stabilite))")
        }
    }

    @Test func durumSiralamasi() {
        #expect(OgrenmeDurumu.yeni < .tanidik)
        #expect(OgrenmeDurumu.oturdu < .bilinen)
        #expect(!(OgrenmeDurumu.bilinen < .yeni))
        #expect([OgrenmeDurumu.bilinen, .yeni, .oturdu].sorted() == [.yeni, .oturdu, .bilinen])
        #expect([OgrenmeDurumu.yeni, .tanidik, .oturdu, .bilinen].map(\.sira) == [0, 1, 2, 3])
    }

    @Test func resimDestegi() {
        #expect(ResimDestegi.durum(nil) == .yeni)
        #expect(ResimDestegi.durum(.yeni) == .yeni)
        #expect(ResimDestegi.durum(.yeni)?.boyut == 44)
        #expect(ResimDestegi.durum(.yeni)?.saydamlik == 1)
        #expect(ResimDestegi.durum(.tanidik)?.boyut == 30)
        #expect(ResimDestegi.durum(.tanidik)?.saydamlik == 1)
        #expect(ResimDestegi.durum(.oturdu)?.boyut == 20)
        #expect(ResimDestegi.durum(.oturdu)?.saydamlik == 0.55)
        #expect(ResimDestegi.durum(.bilinen) == nil)
    }

    @Test func gecmisOtuzIkiyleSinirli() {
        var k = OgrenmeKaydi(anahtar: anahtar)
        for i in 0..<40 {
            k.tekrarEkle(Tekrar(tarih: Date(timeIntervalSince1970: Double(i) * 86_400), not: .iyi, kaynak: .gecti))
        }
        #expect(k.gecmis.count == OgrenmeEsikleri.enFazlaGecmis)
        #expect(k.gecmis.count == 32)
        // Eskiler atılır: ilk 8 gitti, en yeni sonda.
        #expect(k.gecmis.first?.tarih == Date(timeIntervalSince1970: 8 * 86_400))
        #expect(k.gecmis.last?.tarih == Date(timeIntervalSince1970: 39 * 86_400))
    }

    @Test func esikler() {
        #expect(OgrenmeEsikleri.tanidikBasari == 2)
        #expect(OgrenmeEsikleri.oturduGun == 21.0)
        #expect(OgrenmeEsikleri.bilinenGun == 90.0)
        #expect(OgrenmeEsikleri.bakilmadanGun == 3)
    }

    @Test func bugunNotlandiDortSiniriyla() {
        var k = OgrenmeKaydi(anahtar: anahtar)
        #expect(!k.bugunNotlandi(simdi: an(2026, 12, 11, 10), takvim: takvim))
        k.tekrarEkle(Tekrar(tarih: an(2026, 12, 11, 23), not: .zor, kaynak: .bakti))
        // 00:30 hâlâ aynı akşamdır (K3); 04:00'ten sonra yeni gün.
        #expect(k.bugunNotlandi(simdi: an(2026, 12, 12, 0), takvim: takvim))
        #expect(k.bugunNotlandi(simdi: an(2026, 12, 11, 5), takvim: takvim))
        #expect(!k.bugunNotlandi(simdi: an(2026, 12, 12, 5), takvim: takvim))
    }

    @Test func cozmeToleransli() throws {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let k = try d.decode(OgrenmeKaydi.self, from: Data(#"{"anahtar":{"lemma":"Huis","anlamNo":1}}"#.utf8))
        #expect(k.anahtar == KelimeAnahtari(lemma: "huis", anlamNo: 1))
        #expect(k.fsrs == nil)
        #expect(k.ardisikBasari == 0)
        #expect(k.bilinen == nil)
        #expect(k.gecisGunleri.isEmpty)
        #expect(k.gecmis.isEmpty)
        #expect(k.durum == nil)
    }

    @Test func kodlaCozGidipGelir() throws {
        var k = kayit(ardisik: 2, s: 6.26)
        k.gecisGunleri = ["2026-12-01"]
        k.tekrarEkle(Tekrar(tarih: an(2026, 12, 1), not: .unuttu, kaynak: .ilkBakis))
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        #expect(try d.decode(OgrenmeKaydi.self, from: e.encode(k)) == k)
    }
}
